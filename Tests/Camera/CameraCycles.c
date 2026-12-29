#define COBJMACROS
#include <windows.h>
#include <dshow.h>
#include <qedit.h>
#include <stdio.h>
#include <string.h>

extern const CLSID CLSID_NullRenderer; /* Exported by MinGW's libstrmiids. */
static const WCHAR target[] = L"P11 macOS Camera";

#define CHECK(call) do { hr = (call); if (FAILED(hr)) { \
    fprintf(stderr, "line %d: HRESULT %08lx\n", __LINE__, (unsigned long)hr); \
    goto done; } } while (0)

static HRESULT matches(IMoniker *item, BOOL *match) {
    IPropertyBag *bag = NULL;
    VARIANT name;
    HRESULT hr;
    VariantInit(&name);
    CHECK(IMoniker_BindToStorage(item, NULL, NULL, &IID_IPropertyBag, (void **)&bag));
    CHECK(IPropertyBag_Read(bag, L"FriendlyName", &name, NULL));
    if (V_VT(&name) != VT_BSTR) { hr = DISP_E_TYPEMISMATCH; goto done; }
    *match = SysStringLen(V_BSTR(&name)) == ARRAYSIZE(target) - 1 &&
             !memcmp(V_BSTR(&name), target, sizeof(target) - sizeof(WCHAR));
done:
    VariantClear(&name);
    if (bag) IPropertyBag_Release(bag);
    return hr;
}

static HRESULT find_camera(IMoniker **result) {
    ICreateDevEnum *devices = NULL;
    IEnumMoniker *items = NULL;
    IMoniker *item = NULL;
    unsigned total = 0, found = 0;
    HRESULT hr;
    CHECK(CoCreateInstance(&CLSID_SystemDeviceEnum, NULL, CLSCTX_INPROC_SERVER,
                           &IID_ICreateDevEnum, (void **)&devices));
    CHECK(ICreateDevEnum_CreateClassEnumerator(devices, &CLSID_VideoInputDeviceCategory, &items, 0));
    while (items) {
        CHECK(IEnumMoniker_Next(items, 1, &item, NULL));
        if (hr == S_FALSE) break;
        BOOL match = FALSE;
        CHECK(matches(item, &match));
        ++total;
        if (match && ++found == 1) {
            *result = item;
            IMoniker_AddRef(item);
        }
        IMoniker_Release(item);
        item = NULL;
    }
    printf("devices=%u matches=%u\n", total, found);
    if (found > 1) hr = HRESULT_FROM_WIN32(ERROR_DUP_NAME);
    else hr = found ? S_OK : S_FALSE;
done:
    if (item) IMoniker_Release(item);
    if (items) IEnumMoniker_Release(items);
    if (devices) ICreateDevEnum_Release(devices);
    return hr;
}

static HRESULT pin_for(IBaseFilter *filter, PIN_DIRECTION wanted, IPin **out) {
    IEnumPins *pins = NULL;
    IPin *pin = NULL;
    HRESULT hr;
    CHECK(IBaseFilter_EnumPins(filter, &pins));
    for (;;) {
        CHECK(IEnumPins_Next(pins, 1, &pin, NULL));
        if (hr == S_FALSE) { hr = VFW_E_NOT_FOUND; break; }
        PIN_DIRECTION direction;
        CHECK(IPin_QueryDirection(pin, &direction));
        if (direction == wanted) { *out = pin; pin = NULL; break; }
        IPin_Release(pin);
        pin = NULL;
    }
done:
    if (pin) IPin_Release(pin);
    if (pins) IEnumPins_Release(pins);
    return hr;
}

/* Only the streaming thread updates these counters. Stop joins it before inspection. */
static struct Run {
    HANDLE ready;
    DWORD duration, start, first, last, max_gap;
    unsigned frames, after31;
    BOOL wrong_size;
} run;

static ULONG WINAPI retain(ISampleGrabberCB *self) { (void)self; return 2; }
static ULONG WINAPI release(ISampleGrabberCB *self) { (void)self; return 1; }
static HRESULT WINAPI query(ISampleGrabberCB *self, REFIID iid, void **out) {
    if (!out) return E_POINTER;
    *out = NULL;
    if (!IsEqualIID(iid, &IID_IUnknown) && !IsEqualIID(iid, &IID_ISampleGrabberCB)) return E_NOINTERFACE;
    *out = self;
    retain(self);
    return S_OK;
}
static HRESULT WINAPI sample(ISampleGrabberCB *self, double time, IMediaSample *s) {
    (void)self; (void)time;
    DWORD now = GetTickCount() - run.start;
    LONG length = IMediaSample_GetActualDataLength(s);
    if (length != 921600) {
        run.wrong_size = TRUE;
        fprintf(stderr, "unexpected_sample_bytes=%ld\n", length);
        SetEvent(run.ready);
        return E_INVALIDARG;
    }
    if (!run.frames) {
        run.first = now;
        printf("first_ms=%lu sample_bytes=%ld\n", now, length);
    } else if (now - run.last > run.max_gap) {
        run.max_gap = now - run.last;
    }
    run.last = now;
    ++run.frames;
    DWORD elapsed = now - run.first;
    if (elapsed >= 31000 && ++run.after31 == 1)
        printf("passed_31s_at_ms=%lu frames=%u\n", now, run.frames);
    if (elapsed >= run.duration) SetEvent(run.ready);
    return S_OK;
}

static HRESULT WINAPI buffer(ISampleGrabberCB *self, double time, BYTE *p, LONG length) {
    (void)self; (void)time; (void)p; (void)length;
    return E_NOTIMPL;
}
static ISampleGrabberCBVtbl methods = {query, retain, release, sample, buffer};
static ISampleGrabberCB callback = {&methods};

static HRESULT cycle(unsigned round, DWORD duration) {
    IMoniker *camera = NULL;
    IBaseFilter *source = NULL;
    IPin *out = NULL;
    IGraphBuilder *graph = NULL;
    IBaseFilter *tap = NULL, *sink = NULL;
    IPin *tap_in = NULL, *tap_out = NULL, *sink_in = NULL;
    ISampleGrabber *grabber = NULL;
    IMediaControl *control = NULL;
    HRESULT hr;
    printf("round=%u target_ms=%lu\n", round, duration);
    run = (struct Run){.duration = duration, .ready = CreateEventW(NULL, TRUE, FALSE, NULL)};
    if (!run.ready) return HRESULT_FROM_WIN32(GetLastError());
    CHECK(find_camera(&camera));
    if (!camera) { hr = VFW_E_NOT_FOUND; goto done; }
    CHECK(IMoniker_BindToObject(camera, NULL, NULL, &IID_IBaseFilter, (void **)&source));
    CHECK(pin_for(source, PINDIR_OUTPUT, &out));
    CHECK(CoCreateInstance(&CLSID_FilterGraph, NULL, CLSCTX_INPROC_SERVER, &IID_IGraphBuilder, (void **)&graph));
    CHECK(CoCreateInstance(&CLSID_SampleGrabber, NULL, CLSCTX_INPROC_SERVER, &IID_IBaseFilter, (void **)&tap));
    CHECK(CoCreateInstance(&CLSID_NullRenderer, NULL, CLSCTX_INPROC_SERVER, &IID_IBaseFilter, (void **)&sink));
    CHECK(IGraphBuilder_AddFilter(graph, source, L"Source"));
    CHECK(IGraphBuilder_AddFilter(graph, tap, L"Counter"));
    CHECK(IGraphBuilder_AddFilter(graph, sink, L"Discard"));
    CHECK(IBaseFilter_QueryInterface(tap, &IID_ISampleGrabber, (void **)&grabber));
    CHECK(ISampleGrabber_SetCallback(grabber, &callback, 0));
    CHECK(pin_for(tap, PINDIR_INPUT, &tap_in));
    CHECK(pin_for(tap, PINDIR_OUTPUT, &tap_out));
    CHECK(pin_for(sink, PINDIR_INPUT, &sink_in));
    CHECK(IGraphBuilder_ConnectDirect(graph, out, tap_in, NULL));
    CHECK(IGraphBuilder_ConnectDirect(graph, tap_out, sink_in, NULL));
    CHECK(IGraphBuilder_QueryInterface(graph, &IID_IMediaControl, (void **)&control));
    run.start = GetTickCount();
    CHECK(IMediaControl_Run(control));
    DWORD status = WaitForSingleObject(run.ready, duration + 10000);
    if (status != WAIT_OBJECT_0)
        hr = HRESULT_FROM_WIN32(status == WAIT_TIMEOUT ? ERROR_TIMEOUT : GetLastError());
done:
    if (control) {
        DWORD before = GetTickCount();
        HRESULT stop = IMediaControl_Stop(control);
        printf("round=%u stop_ms=%lu stop_hr=%08lx\n", round,
               GetTickCount() - before, (unsigned long)stop);
        if (FAILED(stop) && SUCCEEDED(hr)) hr = stop;
        IMediaControl_Release(control);
    }
    if (tap_in) IPin_Release(tap_in);
    if (tap_out) IPin_Release(tap_out);
    if (sink_in) IPin_Release(sink_in);
    if (grabber) ISampleGrabber_Release(grabber);
    if (sink) IBaseFilter_Release(sink);
    if (tap) IBaseFilter_Release(tap);
    if (graph) IGraphBuilder_Release(graph);
    if (out) IPin_Release(out);
    if (source) IBaseFilter_Release(source);
    if (camera) IMoniker_Release(camera);
    CloseHandle(run.ready);
    printf("round=%u frames=%u first_ms=%lu last_ms=%lu span_ms=%lu "
           "after_31s=%u max_gap_ms=%lu wrong_size=%d\n", round, run.frames, run.first,
           run.last, run.last - run.first, run.after31, run.max_gap, run.wrong_size);
    if (FAILED(hr)) return hr;
    if (run.wrong_size || run.last - run.first < duration || run.max_gap > 1000 ||
        (round == 1 && run.after31 < 2)) return E_FAIL;
    return S_OK;
}

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--frames")) {
        fprintf(stderr, "Usage: CameraCycles64.exe --frames\n");
        return 2;
    }
    setvbuf(stdout, NULL, _IONBF, 0);
    HRESULT hr = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (FAILED(hr)) { fprintf(stderr, "COM initialization failed %08lx\n", (unsigned long)hr); return 1; }
    printf("pid=%lu\n", GetCurrentProcessId());
    hr = cycle(1, 35000);
    if (SUCCEEDED(hr)) {
        DWORD before = GetTickCount();
        puts("graph_released idle_ms=3000");
        Sleep(3000);
        printf("observed_idle_ms=%lu\n", GetTickCount() - before);
        hr = cycle(2, 2000);
    }
    CoUninitialize();
    if (FAILED(hr)) { fprintf(stderr, "FAIL HRESULT=%08lx\n", (unsigned long)hr); return 1; }
    puts("PASS cycles=2");
    return 0;
}
