// SPDX-License-Identifier: LGPL-2.1-or-later
// DirectShow capture backend for the matching MetalSharp Wine 17 qcap.dll.
#include <limits.h>
#include <stdarg.h>
#include "Camera.h"
#include "ntstatus.h"
#include "initguid.h"
#include "qcap_private.h"

enum { interval = 333333 };

static NTSTATUS v4l_device_create(void *arg)
{
    const struct create_params *args = arg;
    if (args->index != 0) return E_INVALIDARG;
    *args->device = (uintptr_t)camera_create();
    return *args->device ? S_OK : E_OUTOFMEMORY;
}

static NTSTATUS v4l_device_start(void *arg)
{
    const struct start_params *args = arg;
    return camera_start((void *)(uintptr_t)args->device) ? S_OK : E_ACCESSDENIED;
}

static NTSTATUS v4l_device_stop(void *arg)
{
    const struct start_params *args = arg;
    camera_stop((void *)(uintptr_t)args->device);
    return S_OK;
}

static NTSTATUS v4l_device_destroy(void *arg)
{
    const struct destroy_params *args = arg;
    camera_destroy((void *)(uintptr_t)args->device);
    return S_OK;
}

static NTSTATUS v4l_device_read_frame(void *arg)
{
    const struct read_frame_params *args = arg;
    switch (camera_read((void *)(uintptr_t)args->device, args->data)) {
        case frame_ready: return S_OK;
        case frame_cancelled: return E_ABORT;
        case frame_failed: return E_FAIL;
    }
}
static void describe(AM_MEDIA_TYPE *type, VIDEOINFOHEADER *format)
{
    *type = (AM_MEDIA_TYPE){.majortype=MEDIATYPE_Video, .subtype=MEDIASUBTYPE_RGB24,
        .formattype=FORMAT_VideoInfo, .bFixedSizeSamples=TRUE, .lSampleSize=bytes};
    *format = (VIDEOINFOHEADER){.AvgTimePerFrame=interval, .dwBitRate=bytes*8*30,
        .bmiHeader={.biSize=sizeof(BITMAPINFOHEADER), .biWidth=width, .biHeight=height,
                    .biPlanes=1, .biBitCount=24, .biCompression=BI_RGB, .biSizeImage=bytes}};
}

static NTSTATUS accepts(const AM_MEDIA_TYPE *mt)
{
    if (!mt || !mt->pbFormat || mt->cbFormat < sizeof(VIDEOINFOHEADER) ||
        !IsEqualGUID(&mt->majortype, &MEDIATYPE_Video) ||
        !IsEqualGUID(&mt->formattype, &FORMAT_VideoInfo) ||
        !IsEqualGUID(&mt->subtype, &MEDIASUBTYPE_RGB24)) return VFW_E_TYPE_NOT_ACCEPTED;
    const BITMAPINFOHEADER *b = &((const VIDEOINFOHEADER *)mt->pbFormat)->bmiHeader;
    return (b->biWidth == width && b->biHeight == height && b->biBitCount == 24 &&
            b->biCompression == BI_RGB) ? S_OK : VFW_E_TYPE_NOT_ACCEPTED;
}

static NTSTATUS v4l_device_check_format(void *arg)
{
    return accepts(((struct check_format_params *)arg)->mt);
}

static NTSTATUS v4l_device_set_format(void *arg)
{
    return accepts(((struct set_format_params *)arg)->mt);
}

static NTSTATUS v4l_device_get_format(void *arg)
{
    const struct get_format_params *args = arg;
    describe(args->mt, args->format);
    return S_OK;
}

static NTSTATUS v4l_device_get_media_type(void *arg)
{
    const struct get_media_type_params *args = arg;
    if (args->index) return VFW_S_NO_MORE_ITEMS;
    describe(args->mt, args->format);
    return S_OK;
}

static NTSTATUS v4l_device_get_caps_count(void *arg)
{
    *((struct get_caps_count_params *)arg)->count = 1;
    return S_OK;
}

static NTSTATUS v4l_device_get_caps(void *arg)
{
    const struct get_caps_params *args = arg;
    if (args->index) return S_FALSE;
    describe(args->mt, args->format);
    *args->caps = (VIDEO_STREAM_CONFIG_CAPS){.guid=FORMAT_VideoInfo, .InputSize={width,height},
        .MinCroppingSize={width,height}, .MaxCroppingSize={width,height},
        .MinOutputSize={width,height}, .MaxOutputSize={width,height},
        .MinFrameInterval=interval, .MaxFrameInterval=interval,
        .MinBitsPerSecond=bytes*8*30, .MaxBitsPerSecond=bytes*8*30};
    return S_OK;
}

static NTSTATUS v4l_device_get_frame_intervals(void *arg)
{
    const struct get_frame_intervals_params *args = arg;
    *args->count = 0;
    if (args->caps_index || args->width != width || args->height != height) return E_INVALIDARG;
    *args->count = 1;
    if (args->intervals) args->intervals[0] = interval;
    return S_OK;
}

static NTSTATUS v4l_device_get_prop_range(void *arg) { return E_NOTIMPL; }
static NTSTATUS v4l_device_get_prop(void *arg) { return E_NOTIMPL; }
static NTSTATUS v4l_device_set_prop(void *arg) { return E_NOTIMPL; }

// Reuse Wine's native function order and its 32-bit marshalling.
#include "qcap_calls.inc"
