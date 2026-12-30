#define _WIN32_WINNT 0x0a00
#include <windows.h>
#include <stdio.h>

static MONITORINFO secondary;

static BOOL CALLBACK find_secondary(HMONITOR monitor, HDC dc, LPRECT rect, LPARAM data)
{
    MONITORINFO info = {.cbSize = sizeof(info)};
    if (!GetMonitorInfoW(monitor, &info)) return FALSE;
    if (!(info.dwFlags & MONITORINFOF_PRIMARY)) secondary = info;
    return TRUE;
}

int main(void)
{
    if (!SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2) ||
        !EnumDisplayMonitors(NULL, NULL, find_secondary, 0)) {
        fprintf(stderr, "Cannot enumerate monitors: %lu\n", GetLastError());
        return 1;
    }
    if (!secondary.cbSize) {
        fputs("Connect an extended display before testing document dialogs.\n", stderr);
        return 2;
    }

    // A maximized document must still resolve to its own work area after Qt loads WineMetalGL.
    RECT document = secondary.rcWork;
    if (!LoadLibraryW(L"winemetalgl.dll")) {
        fprintf(stderr, "Cannot load WineMetalGL: %lu\n", GetLastError());
        return 3;
    }
    HMONITOR owner = MonitorFromRect(&document, MONITOR_DEFAULTTONULL);
    MONITORINFO actual = {.cbSize = sizeof(actual)};
    if (!owner || !GetMonitorInfoW(owner, &actual) || !EqualRect(&actual.rcWork, &document)) {
        fputs("Document lost its secondary work area after loading WineMetalGL.\n", stderr);
        return 4;
    }
    puts("PASS document retains its secondary work area");
    return 0;
}
