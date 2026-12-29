/* Apply the r6 software compositing flags before Chromium reads its command line. */
#include <windows.h>
__declspec(dllexport) void PenglabCompatMarker(void) {}
static BOOL remove_switch(WCHAR *cmd, const WCHAR *flag)
{
    SIZE_T n = lstrlenW(flag);
    for (WCHAR *p = cmd; *p; ++p) {
        if (p != cmd && p[-1] != L' ') continue;
        SIZE_T i = 0;
        while (i < n && p[i] == flag[i]) ++i;
        if (i != n || (p[n] != L' ' && p[n] != 0)) continue;
        WCHAR *source = p+n;
        if (*source == L' ') ++source;
        do { *p++ = *source; } while (*source++);
        return TRUE;
    }
    return FALSE;
}
BOOL WINAPI DllMain(HINSTANCE module, DWORD reason, LPVOID reserved)
{
    (void)reserved;
    if (reason != DLL_PROCESS_ATTACH) return TRUE;
    DisableThreadLibraryCalls(module);
    WCHAR *cmd = GetCommandLineW();
    const WCHAR child[] = L"--type=";
    for (WCHAR *p = cmd; *p; ++p) {
        SIZE_T i = 0;
        while (i < sizeof(child)/sizeof(WCHAR)-1 && p[i] == child[i]) ++i;
        if (i == sizeof(child)/sizeof(WCHAR)-1) return TRUE;
    }
    SIZE_T original_length = lstrlenW(cmd);
    WCHAR *copy = HeapAlloc(GetProcessHeap(), 0, (original_length+1)*sizeof(WCHAR));
    if (!copy) return TRUE;
    lstrcpyW(copy, cmd);
    BOOL removed = remove_switch(copy,L"--enable-console-log") && remove_switch(copy,L"--log-level=0") && remove_switch(copy,L"--enable-chrome-inspector");
    const WCHAR extra[] = L" --disable-gpu --disable-gpu-compositing --in-process-gpu";
    if (removed && (SIZE_T)lstrlenW(copy)+lstrlenW(extra) <= original_length) {
        lstrcatW(copy, extra);
        char *ansi = GetCommandLineA();
        int capacity = lstrlenA(ansi)+1;
        int required = WideCharToMultiByte(CP_ACP,0,copy,-1,NULL,0,NULL,NULL);
        if (required > 0 && required <= capacity) {
            WideCharToMultiByte(CP_ACP,0,copy,-1,ansi,capacity,NULL,NULL);
            lstrcpyW(cmd,copy);
        }
    }
    HeapFree(GetProcessHeap(),0,copy);
    return TRUE;
}
