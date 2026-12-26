/* macfiledlg.dll — replaces Wine's IFileOpenDialog / IFileSaveDialog with the
 * native macOS open/save panel (via the `macpicker` helper next to the prefix).
 *
 * Registered as the InprocServer32 of CLSID_FileOpenDialog / CLSID_FileSaveDialog
 * in the Wine prefix.  Results are handed back as minimal IShellItem /
 * IShellItemArray objects of our own, so Wine's shell32 is never involved.
 */
#define CONST_VTABLE
#define COBJMACROS
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shobjidl.h>
#include <stdio.h>
#include <wchar.h>

static HINSTANCE g_inst;

/* ---- Wine path helpers ---------------------------------------------------- */

typedef char  *(CDECL *unix_name_fn)(LPCWSTR);
typedef WCHAR *(CDECL *dos_name_fn)(LPCSTR);

static char *to_unix(const WCHAR *dos)  /* HeapFree() the result */
{
    static unix_name_fn fn;
    if (!fn) fn = (unix_name_fn)GetProcAddress(GetModuleHandleW(L"kernel32.dll"), "wine_get_unix_file_name");
    return fn ? fn(dos) : NULL;
}

static WCHAR *to_dos(const char *unix_path)  /* HeapFree() the result */
{
    static dos_name_fn fn;
    if (!fn) fn = (dos_name_fn)GetProcAddress(GetModuleHandleW(L"kernel32.dll"), "wine_get_dos_file_name");
    return fn ? fn(unix_path) : NULL;
}

static WCHAR *wdup(const WCHAR *s)
{
    if (!s) return NULL;
    size_t n = (wcslen(s) + 1) * sizeof(WCHAR);
    WCHAR *d = HeapAlloc(GetProcessHeap(), 0, n);
    memcpy(d, s, n);
    return d;
}

static void wfree(WCHAR *s) { if (s) HeapFree(GetProcessHeap(), 0, s); }

static HRESULT co_str(const WCHAR *s, LPWSTR *out)
{
    size_t n = (wcslen(s) + 1) * sizeof(WCHAR);
    if (!(*out = CoTaskMemAlloc(n))) return E_OUTOFMEMORY;
    memcpy(*out, s, n);
    return S_OK;
}

static const WCHAR *basename_w(const WCHAR *p)
{
    const WCHAR *b = wcsrchr(p, L'\\');
    return b && b[1] ? b + 1 : p;
}

/* ---- IShellItem ------------------------------------------------------------ */

typedef struct {
    IShellItem IShellItem_iface;
    LONG ref;
    WCHAR *path;  /* DOS path */
} item_t;

static inline item_t *impl_item(IShellItem *i) { return CONTAINING_RECORD(i, item_t, IShellItem_iface); }
static IShellItem *item_new(const WCHAR *path);

static HRESULT WINAPI item_QueryInterface(IShellItem *iface, REFIID riid, void **out)
{
    if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IShellItem)) {
        *out = iface; IShellItem_AddRef(iface); return S_OK;
    }

    *out = NULL; return E_NOINTERFACE;
}
static ULONG WINAPI item_AddRef(IShellItem *iface) { return InterlockedIncrement(&impl_item(iface)->ref); }
static ULONG WINAPI item_Release(IShellItem *iface)
{
    item_t *it = impl_item(iface);
    ULONG r = InterlockedDecrement(&it->ref);
    if (!r) { wfree(it->path); HeapFree(GetProcessHeap(), 0, it); }
    return r;
}
static HRESULT WINAPI item_BindToHandler(IShellItem *iface, IBindCtx *bc, REFGUID bhid, REFIID riid, void **out)
{

    *out = NULL; return E_NOTIMPL;
}
static HRESULT WINAPI item_GetParent(IShellItem *iface, IShellItem **out)
{
    item_t *it = impl_item(iface);
    WCHAR *p = wdup(it->path), *slash = wcsrchr(p, L'\\');
    *out = NULL;
    if (!slash || slash - p < 2 || (slash - p == 2 && p[1] == L':' && !slash[1])) { wfree(p); return MK_E_NOOBJECT; }
    if (slash - p == 2) slash[1] = 0; else *slash = 0;  /* keep "C:\" for drive roots */
    *out = item_new(p);
    wfree(p);
    return S_OK;
}
static HRESULT WINAPI item_GetDisplayName(IShellItem *iface, SIGDN sigdn, LPWSTR *out)
{
    item_t *it = impl_item(iface);

    switch (sigdn) {
    case SIGDN_NORMALDISPLAY:
    case SIGDN_PARENTRELATIVEPARSING:
    case SIGDN_PARENTRELATIVEEDITING:
    case SIGDN_PARENTRELATIVEFORADDRESSBAR:
    case SIGDN_PARENTRELATIVE:
        return co_str(basename_w(it->path), out);
    case SIGDN_URL: {
        WCHAR url[MAX_PATH * 2 + 16];
        swprintf(url, sizeof(url) / sizeof(url[0]), L"file:///%ls", it->path);
        for (WCHAR *c = url; *c; c++) if (*c == L'\\') *c = L'/';
        return co_str(url, out);
    }
    default:
        return co_str(it->path, out);
    }
}
static HRESULT WINAPI item_GetAttributes(IShellItem *iface, SFGAOF mask, SFGAOF *attrs)
{
    item_t *it = impl_item(iface);
    DWORD fa = GetFileAttributesW(it->path);
    SFGAOF a = SFGAO_FILESYSTEM | SFGAO_CANCOPY | SFGAO_CANMOVE | SFGAO_CANRENAME | SFGAO_CANDELETE;
    if (fa != INVALID_FILE_ATTRIBUTES && (fa & FILE_ATTRIBUTE_DIRECTORY))
        a |= SFGAO_FOLDER | SFGAO_FILESYSANCESTOR | SFGAO_HASSUBFOLDER | SFGAO_STORAGE | SFGAO_BROWSABLE;
    else
        a |= SFGAO_STREAM;
    *attrs = a & mask;
    return *attrs == mask ? S_OK : S_FALSE;
}
static HRESULT WINAPI item_Compare(IShellItem *iface, IShellItem *other, SICHINTF hint, int *order)
{
    LPWSTR o = NULL;
    if (FAILED(IShellItem_GetDisplayName(other, SIGDN_FILESYSPATH, &o))) return E_FAIL;
    *order = _wcsicmp(impl_item(iface)->path, o);
    CoTaskMemFree(o);
    return *order ? S_FALSE : S_OK;
}

static const IShellItemVtbl item_vtbl = {
    item_QueryInterface, item_AddRef, item_Release, item_BindToHandler,
    item_GetParent, item_GetDisplayName, item_GetAttributes, item_Compare,
};

static IShellItem *item_new(const WCHAR *path)
{
    item_t *it = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(*it));
    it->IShellItem_iface.lpVtbl = &item_vtbl;
    it->ref = 1;
    it->path = wdup(path);
    return &it->IShellItem_iface;
}

/* ---- IShellItemArray ------------------------------------------------------- */

typedef struct {
    IShellItemArray IShellItemArray_iface;
    LONG ref;
    UINT count;
    IShellItem **items;
} array_t;

static inline array_t *impl_array(IShellItemArray *i) { return CONTAINING_RECORD(i, array_t, IShellItemArray_iface); }

static HRESULT WINAPI array_QueryInterface(IShellItemArray *iface, REFIID riid, void **out)
{
    if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IShellItemArray)) {
        *out = iface; IShellItemArray_AddRef(iface); return S_OK;
    }

    *out = NULL; return E_NOINTERFACE;
}
static ULONG WINAPI array_AddRef(IShellItemArray *iface) { return InterlockedIncrement(&impl_array(iface)->ref); }
static ULONG WINAPI array_Release(IShellItemArray *iface)
{
    array_t *a = impl_array(iface);
    ULONG r = InterlockedDecrement(&a->ref);
    if (!r) {
        for (UINT i = 0; i < a->count; i++) IShellItem_Release(a->items[i]);
        HeapFree(GetProcessHeap(), 0, a->items);
        HeapFree(GetProcessHeap(), 0, a);
    }
    return r;
}
static HRESULT WINAPI array_BindToHandler(IShellItemArray *iface, IBindCtx *bc, REFGUID bhid, REFIID riid, void **out)
{

    *out = NULL; return E_NOTIMPL;
}
static HRESULT WINAPI array_GetPropertyStore(IShellItemArray *iface, GETPROPERTYSTOREFLAGS f, REFIID riid, void **out)
{
    *out = NULL; return E_NOTIMPL;
}
static HRESULT WINAPI array_GetPropertyDescriptionList(IShellItemArray *iface, REFPROPERTYKEY key, REFIID riid, void **out)
{
    *out = NULL; return E_NOTIMPL;
}
static HRESULT WINAPI array_GetAttributes(IShellItemArray *iface, SIATTRIBFLAGS flags, SFGAOF mask, SFGAOF *attrs)
{
    array_t *a = impl_array(iface);
    SFGAOF all = mask, any = 0;
    for (UINT i = 0; i < a->count; i++) {
        SFGAOF one = 0;
        IShellItem_GetAttributes(a->items[i], mask, &one);
        all &= one; any |= one;
    }
    *attrs = (flags & SIATTRIBFLAGS_OR) ? any : all;
    return *attrs == mask ? S_OK : S_FALSE;
}
static HRESULT WINAPI array_GetCount(IShellItemArray *iface, DWORD *n) { *n = impl_array(iface)->count; return S_OK; }
static HRESULT WINAPI array_GetItemAt(IShellItemArray *iface, DWORD i, IShellItem **out)
{
    array_t *a = impl_array(iface);
    if (i >= a->count) { *out = NULL; return E_INVALIDARG; }
    *out = a->items[i]; IShellItem_AddRef(*out);
    return S_OK;
}
static HRESULT WINAPI array_EnumItems(IShellItemArray *iface, IEnumShellItems **out)
{

    *out = NULL; return E_NOTIMPL;
}

static const IShellItemArrayVtbl array_vtbl = {
    array_QueryInterface, array_AddRef, array_Release, array_BindToHandler,
    array_GetPropertyStore, array_GetPropertyDescriptionList, array_GetAttributes,
    array_GetCount, array_GetItemAt, array_EnumItems,
};

static IShellItemArray *array_new(IShellItem **items, UINT count)
{
    array_t *a = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(*a));
    a->IShellItemArray_iface.lpVtbl = &array_vtbl;
    a->ref = 1;
    a->count = count;
    a->items = HeapAlloc(GetProcessHeap(), 0, sizeof(IShellItem *) * (count ? count : 1));
    for (UINT i = 0; i < count; i++) { a->items[i] = items[i]; IShellItem_AddRef(items[i]); }
    return &a->IShellItemArray_iface;
}

/* ---- the dialog ------------------------------------------------------------ */

#define MAX_EVENTS 8
#define MAX_RESULTS 256

typedef struct {
    IFileDialog IFileDialog_iface;  /* lpVtbl is the open or the save vtable */
    LONG ref;
    BOOL save;
    FILEOPENDIALOGOPTIONS options;
    WCHAR *title, *filename, *defext, *folder, *default_folder;
    UINT ntypes, type_index;        /* type_index is 1-based */
    WCHAR **type_specs;
    IFileDialogEvents *events[MAX_EVENTS];
    UINT nresults;
    IShellItem *results[MAX_RESULTS];
    IOleWindow IOleWindow_iface;    /* WeCom asks for the dialog window before it reads selections */
    HWND hwnd;                      /* hidden stand-in window, alive while Show() runs */
    /* WeCom reads the selection through IServiceProvider -> IShellBrowser ->
     * IShellView/IFolderView2::GetSelection when Open is clicked.  Each field
     * holds a vtable pointer, so its address is the interface pointer. */
    void **sp_vt, **sb_vt, **sv_vt, **fv_vt;
} dialog_t;

static inline dialog_t *impl_dlg(IFileDialog *i) { return CONTAINING_RECORD(i, dialog_t, IFileDialog_iface); }

static void clear_results(dialog_t *d)
{
    for (UINT i = 0; i < d->nresults; i++) IShellItem_Release(d->results[i]);
    d->nresults = 0;
}

static HRESULT WINAPI dlg_QueryInterface(IFileDialog *iface, REFIID riid, void **out)
{
    dialog_t *d = impl_dlg(iface);
    if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IModalWindow) ||
        IsEqualIID(riid, &IID_IFileDialog) ||
        (!d->save && IsEqualIID(riid, &IID_IFileOpenDialog)) ||
        (d->save && IsEqualIID(riid, &IID_IFileSaveDialog))) {
        *out = iface; IFileDialog_AddRef(iface); return S_OK;
    }
    if (IsEqualIID(riid, &IID_IOleWindow)) {
        *out = &d->IOleWindow_iface; IFileDialog_AddRef(iface); return S_OK;
    }
    if (IsEqualIID(riid, &IID_IServiceProvider)) {
        *out = &d->sp_vt; IFileDialog_AddRef(iface); return S_OK;
    }

    *out = NULL; return E_NOINTERFACE;
}
static ULONG WINAPI dlg_AddRef(IFileDialog *iface) { return InterlockedIncrement(&impl_dlg(iface)->ref); }
static ULONG WINAPI dlg_Release(IFileDialog *iface)
{
    dialog_t *d = impl_dlg(iface);
    ULONG r = InterlockedDecrement(&d->ref);
    if (!r) {
        clear_results(d);
        for (UINT i = 0; i < MAX_EVENTS; i++) if (d->events[i]) IFileDialogEvents_Release(d->events[i]);
        for (UINT i = 0; i < d->ntypes; i++) wfree(d->type_specs[i]);
        HeapFree(GetProcessHeap(), 0, d->type_specs);
        wfree(d->title); wfree(d->filename); wfree(d->defext); wfree(d->folder); wfree(d->default_folder);
        if (d->hwnd) DestroyWindow(d->hwnd);
        HeapFree(GetProcessHeap(), 0, d);
    }
    return r;
}

/* IOleWindow: hands out the hidden stand-in window. */
static inline dialog_t *impl_olewin(IOleWindow *i) { return CONTAINING_RECORD(i, dialog_t, IOleWindow_iface); }
static HRESULT WINAPI olewin_QueryInterface(IOleWindow *iface, REFIID riid, void **out)
{ return dlg_QueryInterface(&impl_olewin(iface)->IFileDialog_iface, riid, out); }
static ULONG WINAPI olewin_AddRef(IOleWindow *iface) { return dlg_AddRef(&impl_olewin(iface)->IFileDialog_iface); }
static ULONG WINAPI olewin_Release(IOleWindow *iface) { return dlg_Release(&impl_olewin(iface)->IFileDialog_iface); }
static HRESULT WINAPI olewin_GetWindow(IOleWindow *iface, HWND *out)
{
    dialog_t *d = impl_olewin(iface);

    *out = d->hwnd;
    return d->hwnd ? S_OK : E_FAIL;
}
static HRESULT WINAPI olewin_ContextSensitiveHelp(IOleWindow *iface, BOOL enter) { return E_NOTIMPL; }
static const IOleWindowVtbl olewin_vtbl = {
    olewin_QueryInterface, olewin_AddRef, olewin_Release, olewin_GetWindow, olewin_ContextSensitiveHelp,
};

/* ---- IServiceProvider / IShellBrowser / IShellView / IFolderView2 ---------- */
/* Only what WeCom uses is implemented; every other slot returns E_NOTIMPL
 * (safe on x64, where the callee doesn't pop arguments). */

static const GUID SID_TopLevelBrowser_ = {0x4c96be40,0x915c,0x11cf,{0x99,0xd3,0x00,0xaa,0x00,0x4a,0xe8,0x37}};
static const GUID IID_IShellBrowser_   = {0x000214e2,0x0000,0x0000,{0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID IID_IShellView_      = {0x000214e3,0x0000,0x0000,{0xc0,0x00,0x00,0x00,0x00,0x00,0x00,0x46}};
static const GUID IID_IFolderView_     = {0xcde725b0,0xccc9,0x4519,{0x91,0x7e,0x32,0x5d,0x72,0xfa,0xb4,0xce}};
static const GUID IID_IFolderView2_    = {0x1af3a467,0x214f,0x4298,{0x90,0x8e,0x06,0xb0,0x3e,0x0b,0x39,0xf9}};

#define VT_SLOTS 64
static void *sp_vtbl[VT_SLOTS], *sb_vtbl[VT_SLOTS], *sv_vtbl[VT_SLOTS], *fv_vtbl[VT_SLOTS];

static HRESULT WINAPI stub_notimpl(void) { return E_NOTIMPL; }

static dialog_t *from_sp(void *i) { return CONTAINING_RECORD(i, dialog_t, sp_vt); }
static dialog_t *from_sb(void *i) { return CONTAINING_RECORD(i, dialog_t, sb_vt); }
static dialog_t *from_sv(void *i) { return CONTAINING_RECORD(i, dialog_t, sv_vt); }
static dialog_t *from_fv(void *i) { return CONTAINING_RECORD(i, dialog_t, fv_vt); }

/* QueryInterface shared by the browser, view and folder-view faces. */
static HRESULT view_qi(dialog_t *d, REFIID riid, void **out)
{
    if (IsEqualIID(riid, &IID_IShellBrowser_)) *out = &d->sb_vt;
    else if (IsEqualIID(riid, &IID_IShellView_)) *out = &d->sv_vt;
    else if (IsEqualIID(riid, &IID_IFolderView_) || IsEqualIID(riid, &IID_IFolderView2_)) *out = &d->fv_vt;
    else if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IOleWindow)) *out = &d->sb_vt;
    else {  *out = NULL; return E_NOINTERFACE; }
    dlg_AddRef(&d->IFileDialog_iface);
    return S_OK;
}

static HRESULT WINAPI sp_QueryInterface(void *i, REFIID riid, void **out) { return dlg_QueryInterface(&from_sp(i)->IFileDialog_iface, riid, out); }
static ULONG WINAPI sp_AddRef(void *i) { return dlg_AddRef(&from_sp(i)->IFileDialog_iface); }
static ULONG WINAPI sp_Release(void *i) { return dlg_Release(&from_sp(i)->IFileDialog_iface); }
static HRESULT WINAPI sp_QueryService(void *i, REFGUID service, REFIID riid, void **out)
{
    dialog_t *d = from_sp(i);

    if (IsEqualGUID(service, &SID_TopLevelBrowser_) || IsEqualGUID(service, &IID_IShellBrowser_))
        return view_qi(d, riid, out);
    *out = NULL;
    return E_NOINTERFACE;
}

static HRESULT WINAPI sb_QueryInterface(void *i, REFIID riid, void **out) { return view_qi(from_sb(i), riid, out); }
static ULONG WINAPI sb_AddRef(void *i) { return dlg_AddRef(&from_sb(i)->IFileDialog_iface); }
static ULONG WINAPI sb_Release(void *i) { return dlg_Release(&from_sb(i)->IFileDialog_iface); }
static HRESULT WINAPI sb_GetWindow(void *i, HWND *out) { *out = from_sb(i)->hwnd; return *out ? S_OK : E_FAIL; }
static HRESULT WINAPI sb_QueryActiveShellView(void *i, void **out)
{

    return view_qi(from_sb(i), &IID_IShellView_, out);
}

static HRESULT WINAPI sv_QueryInterface(void *i, REFIID riid, void **out) { return view_qi(from_sv(i), riid, out); }
static ULONG WINAPI sv_AddRef(void *i) { return dlg_AddRef(&from_sv(i)->IFileDialog_iface); }
static ULONG WINAPI sv_Release(void *i) { return dlg_Release(&from_sv(i)->IFileDialog_iface); }
static HRESULT WINAPI sv_GetWindow(void *i, HWND *out) { *out = from_sv(i)->hwnd; return *out ? S_OK : E_FAIL; }

static HRESULT WINAPI fv_QueryInterface(void *i, REFIID riid, void **out) { return view_qi(from_fv(i), riid, out); }
static ULONG WINAPI fv_AddRef(void *i) { return dlg_AddRef(&from_fv(i)->IFileDialog_iface); }
static ULONG WINAPI fv_Release(void *i) { return dlg_Release(&from_fv(i)->IFileDialog_iface); }
static HRESULT WINAPI fv_ItemCount(void *i, UINT flags, int *count)
{
    *count = from_fv(i)->nresults;

    return S_OK;
}
static HRESULT WINAPI fv_Items(void *i, UINT flags, REFIID riid, void **out)
{
    dialog_t *d = from_fv(i);

    if (!IsEqualIID(riid, &IID_IShellItemArray)) { *out = NULL; return E_NOINTERFACE; }
    *out = array_new(d->results, d->nresults);
    return S_OK;
}
static HRESULT WINAPI fv_GetSelectedItem(void *i, int start, int *item)
{
    dialog_t *d = from_fv(i);

    if (start + 1 < (int)d->nresults) { *item = start + 1; return S_OK; }
    *item = -1; return S_FALSE;
}
static HRESULT WINAPI fv_GetSelection(void *i, BOOL none_implies_folder, IShellItemArray **out)
{
    dialog_t *d = from_fv(i);

    if (!d->nresults) { *out = NULL; return S_FALSE; }
    *out = array_new(d->results, d->nresults);
    return S_OK;
}

static void init_view_vtables(void)
{
    if (sp_vtbl[0]) return;
    for (int k = 0; k < VT_SLOTS; k++) sp_vtbl[k] = sb_vtbl[k] = sv_vtbl[k] = fv_vtbl[k] = (void *)stub_notimpl;
    sp_vtbl[0] = sp_QueryInterface; sp_vtbl[1] = sp_AddRef; sp_vtbl[2] = sp_Release; sp_vtbl[3] = sp_QueryService;
    sb_vtbl[0] = sb_QueryInterface; sb_vtbl[1] = sb_AddRef; sb_vtbl[2] = sb_Release; sb_vtbl[3] = sb_GetWindow;
    sb_vtbl[15] = sb_QueryActiveShellView;
    sv_vtbl[0] = sv_QueryInterface; sv_vtbl[1] = sv_AddRef; sv_vtbl[2] = sv_Release; sv_vtbl[3] = sv_GetWindow;
    fv_vtbl[0] = fv_QueryInterface; fv_vtbl[1] = fv_AddRef; fv_vtbl[2] = fv_Release;
    fv_vtbl[7] = fv_ItemCount; fv_vtbl[8] = fv_Items; fv_vtbl[31] = fv_GetSelectedItem; fv_vtbl[32] = fv_GetSelection;
}

/* Send the folder/type notifications a real dialog sends once its window is up. */
static void notify_opened(dialog_t *d, const WCHAR *dir)
{
    IShellItem *folder = dir ? item_new(dir) : NULL;
    for (UINT i = 0; i < MAX_EVENTS; i++) {
        if (!d->events[i]) continue;
        if (folder) IFileDialogEvents_OnFolderChanging(d->events[i], &d->IFileDialog_iface, folder);
        IFileDialogEvents_OnFolderChange(d->events[i], &d->IFileDialog_iface);
        IFileDialogEvents_OnTypeChange(d->events[i], &d->IFileDialog_iface);
    }
    if (folder) IShellItem_Release(folder);

}

/* Turn a filter spec like "*.png;*.JPG" into "png,jpg"; empty when it allows everything. */
static void spec_to_types(const WCHAR *spec, WCHAR *out, size_t outlen)
{
    out[0] = 0;
    WCHAR buf[1024];
    wcsncpy(buf, spec, 1023); buf[1023] = 0;
    WCHAR *ctx = NULL;
    for (WCHAR *tok = wcstok(buf, L";", &ctx); tok; tok = wcstok(NULL, L";", &ctx)) {
        while (*tok == L' ') tok++;
        if (!wcscmp(tok, L"*") || !wcscmp(tok, L"*.*")) { out[0] = 0; return; }
        if (tok[0] == L'*' && tok[1] == L'.') tok += 2;
        if (!*tok || wcschr(tok, L'*') || wcschr(tok, L'?')) continue;
        if (out[0]) wcsncat(out, L",", outlen - wcslen(out) - 1);
        wcsncat(out, tok, outlen - wcslen(out) - 1);
    }
    for (WCHAR *c = out; *c; c++) *c = towlower(*c);
}

/* Resolve the native helper next to this Wine prefix. */
static BOOL find_helper(char *out, size_t outlen)
{
    WCHAR self[MAX_PATH];
    GetModuleFileNameW(g_inst, self, MAX_PATH);
    char *u = to_unix(self);
    if (!u) return FALSE;
    char *cut = strstr(u, "/prefix/");
    if (!cut) { HeapFree(GetProcessHeap(), 0, u); return FALSE; }
    *cut = 0;
    snprintf(out, outlen, "%s/macpicker", u);
    HeapFree(GetProcessHeap(), 0, u);
    return TRUE;
}

static void append_arg(WCHAR *cmd, size_t cap, const WCHAR *arg)
{
    size_t n = wcslen(cmd);
    if (n + wcslen(arg) + 4 >= cap) return;
    cmd[n++] = L' '; cmd[n++] = L'"';
    for (const WCHAR *c = arg; *c && n + 3 < cap; c++) { if (*c == L'"') continue; cmd[n++] = *c; }
    cmd[n++] = L'"'; cmd[n] = 0;
}

static void append_unix_arg(WCHAR *cmd, size_t cap, const WCHAR *flag, const WCHAR *dos)
{
    char *u = to_unix(dos);
    if (!u) return;
    WCHAR w[MAX_PATH * 3];
    MultiByteToWideChar(CP_UTF8, 0, u, -1, w, MAX_PATH * 3);
    HeapFree(GetProcessHeap(), 0, u);
    append_arg(cmd, cap, flag);
    append_arg(cmd, cap, w);
}

/* Wait for the helper's (atomically written) result file, servicing this thread's
 * messages so the app stays responsive.  Gives up after 30 minutes. */
static BOOL wait_for_file(const WCHAR *path)
{
    DWORD start = GetTickCount();
    while (GetFileAttributesW(path) == INVALID_FILE_ATTRIBUTES) {
        if (GetTickCount() - start > 30 * 60 * 1000) return FALSE;
        MsgWaitForMultipleObjects(0, NULL, FALSE, 100, QS_ALLINPUT);
        MSG msg;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) {
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
    }
    return TRUE;
}

static HRESULT WINAPI dlg_Show(IFileDialog *iface, HWND owner)
{
    dialog_t *d = impl_dlg(iface);

    clear_results(d);

    char helper_unix[MAX_PATH * 3];
    if (!find_helper(helper_unix, sizeof(helper_unix))) {  return E_FAIL; }
    WCHAR *helper_dos = to_dos(helper_unix);
    if (!helper_dos) {  return E_FAIL; }

    WCHAR tmpdir[MAX_PATH], result[MAX_PATH];
    GetTempPathW(MAX_PATH, tmpdir);
    GetTempFileNameW(tmpdir, L"mfd", 0, result);
    DeleteFileW(result);  /* the helper creates it when done */

    WCHAR cmd[16384];
    swprintf(cmd, 16384, L"\"%ls\"", helper_dos);
    append_arg(cmd, 16384, L"--mode");
    append_arg(cmd, 16384, d->save ? L"save" : (d->options & FOS_PICKFOLDERS) ? L"folder" : L"open");
    if (!d->save && (d->options & FOS_ALLOWMULTISELECT)) append_arg(cmd, 16384, L"--multi");
    if (d->title) { append_arg(cmd, 16384, L"--title"); append_arg(cmd, 16384, d->title); }
    const WCHAR *dir = d->folder ? d->folder : d->default_folder;
    if (dir) append_unix_arg(cmd, 16384, L"--dir", dir);
    if (d->filename && *d->filename) { append_arg(cmd, 16384, L"--name"); append_arg(cmd, 16384, basename_w(d->filename)); }
    if (d->ntypes && !(d->options & FOS_PICKFOLDERS)) {
        UINT idx = d->type_index >= 1 && d->type_index <= d->ntypes ? d->type_index - 1 : 0;
        WCHAR types[1024];
        spec_to_types(d->type_specs[idx], types, 1024);
        if (types[0]) { append_arg(cmd, 16384, L"--types"); append_arg(cmd, 16384, types); }
    }
    append_unix_arg(cmd, 16384, L"--out", result);


    if (!d->hwnd)
        d->hwnd = CreateWindowExW(0, L"STATIC", L"", WS_POPUP, 0, 0, 0, 0, owner, NULL, NULL, NULL);
    notify_opened(d, dir);

    STARTUPINFOW si = { sizeof(si) };
    PROCESS_INFORMATION pi;
    BOOL ok = CreateProcessW(helper_dos, cmd, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi);
    wfree(helper_dos);
    if (!ok) {  return E_FAIL; }
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);

    if (owner) EnableWindow(owner, FALSE);
    BOOL done = wait_for_file(result);
    if (owner) { EnableWindow(owner, TRUE); SetForegroundWindow(owner); }
    if (!done) {  return HRESULT_FROM_WIN32(ERROR_CANCELLED); }

    char buf[65536]; DWORD got = 0;
    HANDLE f = CreateFileW(result, GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_DELETE, NULL, OPEN_EXISTING, 0, NULL);
    if (f != INVALID_HANDLE_VALUE) { ReadFile(f, buf, sizeof(buf) - 1, &got, NULL); CloseHandle(f); }
    buf[got] = 0;
    DeleteFileW(result);

    char *line = strtok(buf, "\n");
    if (!line || strcmp(line, "OK")) {  return HRESULT_FROM_WIN32(ERROR_CANCELLED); }
    for (line = strtok(NULL, "\n"); line && d->nresults < MAX_RESULTS; line = strtok(NULL, "\n")) {
        WCHAR *dos = to_dos(line);
        if (!dos) {  continue; }
        if (d->save && d->defext && *d->defext && !wcschr(basename_w(dos), L'.')) {
            WCHAR with_ext[MAX_PATH * 2];
            swprintf(with_ext, MAX_PATH * 2, L"%ls.%ls", dos, d->defext);
            d->results[d->nresults++] = item_new(with_ext);
        } else {
            d->results[d->nresults++] = item_new(dos);
        }

        HeapFree(GetProcessHeap(), 0, dos);
    }
    if (!d->nresults) return HRESULT_FROM_WIN32(ERROR_CANCELLED);

    for (UINT i = 0; i < MAX_EVENTS; i++)
        if (d->events[i]) IFileDialogEvents_OnSelectionChange(d->events[i], iface);
    /* WeCom hooks the dialog window and reads the selection when the Open button
     * is clicked, so deliver that click to the stand-in window. */
    if (d->hwnd) {

        SendMessageW(d->hwnd, WM_COMMAND, MAKEWPARAM(IDOK, BN_CLICKED), 0);
    }
    for (UINT i = 0; i < MAX_EVENTS; i++) {
        if (!d->events[i]) continue;
        HRESULT hr = IFileDialogEvents_OnFileOk(d->events[i], iface);
        if (hr != S_OK) return hr;

    }
    if (d->hwnd) { DestroyWindow(d->hwnd); d->hwnd = NULL; }
    return S_OK;
}

static HRESULT WINAPI dlg_SetFileTypes(IFileDialog *iface, UINT n, const COMDLG_FILTERSPEC *specs)
{
    dialog_t *d = impl_dlg(iface);
    for (UINT i = 0; i < d->ntypes; i++) wfree(d->type_specs[i]);
    HeapFree(GetProcessHeap(), 0, d->type_specs);
    d->type_specs = HeapAlloc(GetProcessHeap(), 0, sizeof(WCHAR *) * (n ? n : 1));
    d->ntypes = n;
    for (UINT i = 0; i < n; i++) {
        d->type_specs[i] = wdup(specs[i].pszSpec ? specs[i].pszSpec : L"*");

    }
    return S_OK;
}
static HRESULT WINAPI dlg_SetFileTypeIndex(IFileDialog *iface, UINT i) { impl_dlg(iface)->type_index = i; return S_OK; }
static HRESULT WINAPI dlg_GetFileTypeIndex(IFileDialog *iface, UINT *i) { *i = impl_dlg(iface)->type_index ? impl_dlg(iface)->type_index : 1; return S_OK; }
static HRESULT WINAPI dlg_Advise(IFileDialog *iface, IFileDialogEvents *ev, DWORD *cookie)
{
    dialog_t *d = impl_dlg(iface);
    for (UINT i = 0; i < MAX_EVENTS; i++) {
        if (d->events[i]) continue;
        d->events[i] = ev; IFileDialogEvents_AddRef(ev);
        *cookie = i + 1;
        return S_OK;
    }
    return E_OUTOFMEMORY;
}
static HRESULT WINAPI dlg_Unadvise(IFileDialog *iface, DWORD cookie)
{
    dialog_t *d = impl_dlg(iface);
    if (!cookie || cookie > MAX_EVENTS || !d->events[cookie - 1]) return E_INVALIDARG;
    IFileDialogEvents_Release(d->events[cookie - 1]);
    d->events[cookie - 1] = NULL;
    return S_OK;
}
static HRESULT WINAPI dlg_SetOptions(IFileDialog *iface, FILEOPENDIALOGOPTIONS o) { impl_dlg(iface)->options = o;  return S_OK; }
static HRESULT WINAPI dlg_GetOptions(IFileDialog *iface, FILEOPENDIALOGOPTIONS *o) { *o = impl_dlg(iface)->options; return S_OK; }

static WCHAR *item_path(IShellItem *si)
{
    LPWSTR p = NULL;
    if (!si || FAILED(IShellItem_GetDisplayName(si, SIGDN_FILESYSPATH, &p)) || !p) return NULL;
    WCHAR *r = wdup(p);
    CoTaskMemFree(p);
    return r;
}
static HRESULT WINAPI dlg_SetDefaultFolder(IFileDialog *iface, IShellItem *si)
{
    dialog_t *d = impl_dlg(iface);
    wfree(d->default_folder); d->default_folder = item_path(si);

    return S_OK;
}
static HRESULT WINAPI dlg_SetFolder(IFileDialog *iface, IShellItem *si)
{
    dialog_t *d = impl_dlg(iface);
    wfree(d->folder); d->folder = item_path(si);

    return S_OK;
}
static HRESULT WINAPI dlg_GetFolder(IFileDialog *iface, IShellItem **out)
{
    dialog_t *d = impl_dlg(iface);
    if (d->nresults) return IShellItem_GetParent(d->results[0], out);
    const WCHAR *f = d->folder ? d->folder : d->default_folder;
    if (!f) { *out = NULL; return E_FAIL; }
    *out = item_new(f);
    return S_OK;
}
static HRESULT WINAPI dlg_GetCurrentSelection(IFileDialog *iface, IShellItem **out)
{
    dialog_t *d = impl_dlg(iface);
    if (!d->nresults) { *out = NULL; return E_FAIL; }
    *out = d->results[0]; IShellItem_AddRef(*out);
    return S_OK;
}
static HRESULT WINAPI dlg_SetFileName(IFileDialog *iface, LPCWSTR name)
{
    dialog_t *d = impl_dlg(iface);
    wfree(d->filename); d->filename = wdup(name);

    return S_OK;
}
static HRESULT WINAPI dlg_GetFileName(IFileDialog *iface, LPWSTR *out)
{
    dialog_t *d = impl_dlg(iface);
    if (d->nresults) return co_str(basename_w(impl_item(d->results[0])->path), out);
    return co_str(d->filename ? d->filename : L"", out);
}
static HRESULT WINAPI dlg_SetTitle(IFileDialog *iface, LPCWSTR t) { dialog_t *d = impl_dlg(iface); wfree(d->title); d->title = wdup(t); return S_OK; }
static HRESULT WINAPI dlg_SetOkButtonLabel(IFileDialog *iface, LPCWSTR t) { return S_OK; }
static HRESULT WINAPI dlg_SetFileNameLabel(IFileDialog *iface, LPCWSTR t) { return S_OK; }
static HRESULT WINAPI dlg_GetResult(IFileDialog *iface, IShellItem **out)
{
    dialog_t *d = impl_dlg(iface);

    if (!d->nresults) { *out = NULL; return E_UNEXPECTED; }
    *out = d->results[0]; IShellItem_AddRef(*out);
    return S_OK;
}
static HRESULT WINAPI dlg_AddPlace(IFileDialog *iface, IShellItem *si, FDAP fdap) { return S_OK; }
static HRESULT WINAPI dlg_SetDefaultExtension(IFileDialog *iface, LPCWSTR ext)
{
    dialog_t *d = impl_dlg(iface);
    wfree(d->defext); d->defext = wdup(ext && *ext == L'.' ? ext + 1 : ext);
    return S_OK;
}
static HRESULT WINAPI dlg_Close(IFileDialog *iface, HRESULT hr) { return S_OK; }
static HRESULT WINAPI dlg_SetClientGuid(IFileDialog *iface, REFGUID g) { return S_OK; }
static HRESULT WINAPI dlg_ClearClientData(IFileDialog *iface) { return S_OK; }
static HRESULT WINAPI dlg_SetFilter(IFileDialog *iface, IShellItemFilter *f) { return S_OK; }

/* IFileOpenDialog */
static HRESULT WINAPI dlg_GetResults(IFileDialog *iface, IShellItemArray **out)
{
    dialog_t *d = impl_dlg(iface);

    if (!d->nresults) { *out = NULL; return E_UNEXPECTED; }
    *out = array_new(d->results, d->nresults);
    return S_OK;
}
static HRESULT WINAPI dlg_GetSelectedItems(IFileDialog *iface, IShellItemArray **out)
{
    dialog_t *d = impl_dlg(iface);
    *out = array_new(d->results, d->nresults);
    return S_OK;
}

/* IFileSaveDialog */
static HRESULT WINAPI dlg_SetSaveAsItem(IFileDialog *iface, IShellItem *si)
{
    dialog_t *d = impl_dlg(iface);
    WCHAR *p = item_path(si);

    if (!p) return S_OK;
    wfree(d->filename); d->filename = wdup(basename_w(p));
    WCHAR *slash = wcsrchr(p, L'\\');
    if (slash) { *slash = 0; wfree(d->folder); d->folder = wdup(p); }
    wfree(p);
    return S_OK;
}
static HRESULT WINAPI dlg_SetProperties(IFileDialog *iface, IPropertyStore *ps) { return S_OK; }
static HRESULT WINAPI dlg_SetCollectedProperties(IFileDialog *iface, IPropertyDescriptionList *l, BOOL a) { return S_OK; }
static HRESULT WINAPI dlg_GetProperties(IFileDialog *iface, IPropertyStore **ps) { *ps = NULL; return E_NOTIMPL; }
static HRESULT WINAPI dlg_ApplyProperties(IFileDialog *iface, IShellItem *si, IPropertyStore *ps, HWND h, IFileOperationProgressSink *s) { return S_OK; }

#define COMMON_DIALOG_METHODS \
    .QueryInterface = (void *)dlg_QueryInterface, .AddRef = (void *)dlg_AddRef, .Release = (void *)dlg_Release, \
    .Show = (void *)dlg_Show, .SetFileTypes = (void *)dlg_SetFileTypes, .SetFileTypeIndex = (void *)dlg_SetFileTypeIndex, \
    .GetFileTypeIndex = (void *)dlg_GetFileTypeIndex, .Advise = (void *)dlg_Advise, .Unadvise = (void *)dlg_Unadvise, \
    .SetOptions = (void *)dlg_SetOptions, .GetOptions = (void *)dlg_GetOptions, .SetDefaultFolder = (void *)dlg_SetDefaultFolder, \
    .SetFolder = (void *)dlg_SetFolder, .GetFolder = (void *)dlg_GetFolder, .GetCurrentSelection = (void *)dlg_GetCurrentSelection, \
    .SetFileName = (void *)dlg_SetFileName, .GetFileName = (void *)dlg_GetFileName, .SetTitle = (void *)dlg_SetTitle, \
    .SetOkButtonLabel = (void *)dlg_SetOkButtonLabel, .SetFileNameLabel = (void *)dlg_SetFileNameLabel, \
    .GetResult = (void *)dlg_GetResult, .AddPlace = (void *)dlg_AddPlace, .SetDefaultExtension = (void *)dlg_SetDefaultExtension, \
    .Close = (void *)dlg_Close, .SetClientGuid = (void *)dlg_SetClientGuid, .ClearClientData = (void *)dlg_ClearClientData, \
    .SetFilter = (void *)dlg_SetFilter

static const IFileOpenDialogVtbl open_vtbl = {
    COMMON_DIALOG_METHODS,
    .GetResults = (void *)dlg_GetResults, .GetSelectedItems = (void *)dlg_GetSelectedItems,
};
static const IFileSaveDialogVtbl save_vtbl = {
    COMMON_DIALOG_METHODS,
    .SetSaveAsItem = (void *)dlg_SetSaveAsItem, .SetProperties = (void *)dlg_SetProperties,
    .SetCollectedProperties = (void *)dlg_SetCollectedProperties, .GetProperties = (void *)dlg_GetProperties,
    .ApplyProperties = (void *)dlg_ApplyProperties,
};

static HRESULT dialog_create(BOOL save, REFIID riid, void **out)
{
    dialog_t *d = HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(*d));
    d->IFileDialog_iface.lpVtbl = save ? (void *)&save_vtbl : (void *)&open_vtbl;
    d->IOleWindow_iface.lpVtbl = &olewin_vtbl;
    init_view_vtables();
    d->sp_vt = sp_vtbl; d->sb_vt = sb_vtbl; d->sv_vt = sv_vtbl; d->fv_vt = fv_vtbl;
    d->ref = 1;
    d->save = save;
    d->options = save ? FOS_OVERWRITEPROMPT | FOS_NOREADONLYRETURN | FOS_PATHMUSTEXIST
                      : FOS_PATHMUSTEXIST | FOS_FILEMUSTEXIST;
    HRESULT hr = IFileDialog_QueryInterface(&d->IFileDialog_iface, riid, out);
    IFileDialog_Release(&d->IFileDialog_iface);
    return hr;
}

/* ---- class factory & exports ---------------------------------------------- */

typedef struct { IClassFactory IClassFactory_iface; BOOL save; } factory_t;

static HRESULT WINAPI cf_QueryInterface(IClassFactory *iface, REFIID riid, void **out)
{
    if (IsEqualIID(riid, &IID_IUnknown) || IsEqualIID(riid, &IID_IClassFactory)) { *out = iface; return S_OK; }
    *out = NULL; return E_NOINTERFACE;
}
static ULONG WINAPI cf_AddRef(IClassFactory *iface) { return 2; }
static ULONG WINAPI cf_Release(IClassFactory *iface) { return 1; }
static HRESULT WINAPI cf_CreateInstance(IClassFactory *iface, IUnknown *outer, REFIID riid, void **out)
{
    factory_t *f = CONTAINING_RECORD(iface, factory_t, IClassFactory_iface);
    if (outer) { *out = NULL; return CLASS_E_NOAGGREGATION; }

    return dialog_create(f->save, riid, out);
}
static HRESULT WINAPI cf_LockServer(IClassFactory *iface, BOOL lock) { return S_OK; }

static const IClassFactoryVtbl cf_vtbl = { cf_QueryInterface, cf_AddRef, cf_Release, cf_CreateInstance, cf_LockServer };
static factory_t open_factory = { { &cf_vtbl }, FALSE };
static factory_t save_factory = { { &cf_vtbl }, TRUE };

HRESULT WINAPI DllGetClassObject(REFCLSID clsid, REFIID riid, void **out)
{

    if (IsEqualCLSID(clsid, &CLSID_FileOpenDialog)) return cf_QueryInterface(&open_factory.IClassFactory_iface, riid, out);
    if (IsEqualCLSID(clsid, &CLSID_FileSaveDialog)) return cf_QueryInterface(&save_factory.IClassFactory_iface, riid, out);
    *out = NULL;
    return CLASS_E_CLASSNOTAVAILABLE;
}

HRESULT WINAPI DllCanUnloadNow(void) { return S_FALSE; }

BOOL WINAPI DllMain(HINSTANCE inst, DWORD reason, void *reserved)
{
    if (reason == DLL_PROCESS_ATTACH) { g_inst = inst; DisableThreadLibraryCalls(inst); }
    return TRUE;
}
