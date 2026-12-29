#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <stdio.h>

static BOOL CALLBACK bounds(HMONITOR screen, HDC dc, LPRECT rect, LPARAM data)
{
    MONITORINFO info = { .cbSize = sizeof(info) };
    if (!GetMonitorInfoW(screen, &info)) return FALSE;
    printf("%d %ld %ld %ld %ld\n", !!(info.dwFlags & MONITORINFOF_PRIMARY),
           info.rcMonitor.left, info.rcMonitor.top, info.rcMonitor.right, info.rcMonitor.bottom);
    return TRUE;
}

int main(void)
{
    if (!SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)) return 1;
    if (GetDpiForSystem() != 192) return 2;
    return EnumDisplayMonitors(NULL, NULL, bounds, 0) ? 0 : 3;
}
