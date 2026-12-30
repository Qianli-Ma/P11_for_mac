#include <windows.h>
#include <stdio.h>

static int queries, cancellations;

static LRESULT CALLBACK respond(HWND window, UINT message, WPARAM wparam, LPARAM lparam)
{
    switch (message) {
    case WM_CLOSE:
        ShowWindow(window, SW_HIDE);
        return 0;
    case WM_QUERYENDSESSION:
        queries++;
        return FALSE;
    case WM_ENDSESSION:
        if (!wparam) cancellations++;
        return 0;
    }
    return DefWindowProcW(window, message, wparam, lparam);
}

// Dispatch real window messages while the helper waits for the hide event.
static DWORD run(WCHAR *command)
{
    STARTUPINFOW startup = { .cb = sizeof(startup) };
    PROCESS_INFORMATION process;
    if (!CreateProcessW(NULL, command, NULL, NULL, FALSE, 0, NULL, NULL, &startup, &process)) {
        fwprintf(stderr, L"Cannot start %ls: %lu\n", command, GetLastError());
        exit(2);
    }
    for (;;) {
        DWORD result = MsgWaitForMultipleObjects(1, &process.hProcess, FALSE, 15000, QS_ALLINPUT);
        if (result == WAIT_OBJECT_0) break;
        if (result != WAIT_OBJECT_0 + 1) {
            fprintf(stderr, "Window message wait failed: %lu\n", result);
            exit(3);
        }
        MSG msg;
        while (PeekMessageW(&msg, NULL, 0, 0, PM_REMOVE)) DispatchMessageW(&msg);
    }
    DWORD code;
    if (!GetExitCodeProcess(process.hProcess, &code)) exit(4);
    CloseHandle(process.hProcess);
    CloseHandle(process.hThread);
    return code;
}

static void check(HWND chat, HWND document, BOOL expect_visible, WCHAR *command)
{
    DWORD code = run(command);
    if (code || !!IsWindowVisible(chat) != expect_visible || (document && !IsWindowVisible(document))) {
        fprintf(stderr, "helper=%lu chat=%d expected=%d document=%d\n",
                code, IsWindowVisible(chat), expect_visible, IsWindowVisible(document));
        exit(5);
    }
}

int main(void)
{
    WNDCLASSW cls = { .lpfnWndProc = respond, .hInstance = GetModuleHandleW(NULL),
                      .lpszClassName = L"Qt51518QWindowIcon" };
    if (!RegisterClassW(&cls)) return 1;
    DWORD style = WS_OVERLAPPEDWINDOW | WS_VISIBLE;
    HWND chat = CreateWindowW(cls.lpszClassName, L"鹏实e", style, 0, 0, 400, 300, NULL, NULL, cls.hInstance, NULL);
    if (!chat) return 1;
    WCHAR prepare[] = L"Window.exe prepare-quit-with-documents check.exe";
    check(chat, NULL, FALSE, prepare);
    ShowWindow(chat, SW_SHOW);

    HWND doc = CreateWindowW(cls.lpszClassName, L"Document", style, 100, 100, 400, 300, NULL, NULL, cls.hInstance, NULL);
    if (!doc) return 1;
    WCHAR lone[] = L"Window.exe prepare-quit check.exe";
    check(chat, doc, TRUE, lone);
    EnableWindow(doc, FALSE);
    check(chat, doc, TRUE, prepare);
    EnableWindow(doc, TRUE);
    check(chat, doc, FALSE, prepare);

    // The document has a separate layered Qt window extending 28 pixels on every side.
    ShowWindow(chat, SW_SHOW);
    cls.lpszClassName = L"Qt51518QWindowToolSaveBits";
    if (!RegisterClassW(&cls)) return 1;
    HWND frame = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_LAYERED, cls.lpszClassName, L"",
                                 WS_POPUP | WS_VISIBLE, 72, 72, 456, 356, NULL, NULL, cls.hInstance, NULL);
    if (!frame || !IsWindowVisible(frame)) return 1;
    check(chat, doc, TRUE, lone);
    EnableWindow(doc, FALSE);
    check(chat, doc, TRUE, prepare);
    EnableWindow(doc, TRUE);
    check(chat, doc, FALSE, prepare);
    if (!IsWindowVisible(frame)) return 1;

    ShowWindow(chat, SW_SHOW);
    if (!SetWindowPos(frame, doc, 73, 72, 456, 356, SWP_NOACTIVATE)) return 1;
    check(chat, doc, TRUE, prepare);
    if (!SetWindowPos(frame, doc, 72, 72, 456, 356, SWP_NOACTIVATE)) return 1;
    check(chat, doc, FALSE, prepare);
    if (!IsWindowVisible(frame)) return 1;
    DestroyWindow(frame);
    DestroyWindow(chat);

    WCHAR shutdown[] = L"wineboot.exe --end-session --shutdown";
    DWORD code = run(shutdown);
    printf("wineboot=%lu queries=%d cancellations=%d document=%d\n", code, queries, cancellations, IsWindowVisible(doc));
    return code == 1 && queries == 1 && cancellations == 1 && IsWindowVisible(doc) ? 0 : 6;
}
