#include <windows.h>
#include <wchar.h>
#include <tlhelp32.h>
#include <string.h>
#include <stdio.h>
#include "WindowQuit.h"

static const WCHAR *client_name;
static HWND best;

static BOOL is_client_window(HWND window)
{
    DWORD pid;
    GetWindowThreadProcessId(window, &pid);
    HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!process) return FALSE;
    WCHAR path[1024];
    DWORD size = ARRAYSIZE(path);
    BOOL main_client = QueryFullProcessImageName(process, 0, path, &size) &&
        wcsrchr(path, L'\\') && !_wcsicmp(wcsrchr(path, L'\\') + 1, client_name);
    CloseHandle(process);
    return main_client;
}

static BOOL CALLBACK find_window(HWND window, LPARAM unused)
{
    // The login and network settings windows share a title. Only show-hidden
    // may restore a hidden window, using the exact handle saved by the watcher.
    if (!IsWindowVisible(window) || !GetWindowTextLengthW(window) ||
        (GetWindowLongW(window, GWL_EXSTYLE) & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE)) ||
        !is_client_window(window)) return TRUE;
    best = window;
    return FALSE;
}

static BOOL CALLBACK refresh_document(HWND window, LPARAM unused)
{
    WCHAR cls[80];
    if (!GetClassNameW(window, cls, ARRAYSIZE(cls)) || wcscmp(cls, L"Chrome_WidgetWin_0")) return TRUE;
    if (!(GetWindowLongW(window, GWL_STYLE) & WS_VISIBLE)) return TRUE;
    // MetalSharp updates the hosted layer when the child gets a position change.
    // Hiding its Qt ancestor alone leaves the old document above the chat.
    if (!SetWindowPos(window, NULL, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE |
                      SWP_NOZORDER | SWP_NOOWNERZORDER | SWP_FRAMECHANGED) && IsWindow(window))
        fputs("Could not refresh the document layer\n", stderr);
    return TRUE;
}

// The client uses native Qt top-level windows for its login and business UI.
static BOOL is_main_window(HWND window)
{
    WCHAR cls[80];
    return GetAncestor(window, GA_ROOT) == window &&
        !(GetWindowLongW(window, GWL_EXSTYLE) & (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE)) &&
        GetClassNameW(window, cls, ARRAYSIZE(cls)) && !wcscmp(cls, L"Qt51518QWindowIcon") &&
        GetWindowTextLengthW(window) > 0;
}

static DWORD watched_pid;
static HWND last_visible;
static BOOL reported_hidden;
static BOOL reported_quit;
static HMODULE quit_library;
static HOOKPROC quit_callback;
static HHOOK quit_hook;

static LRESULT CALLBACK quit_window(HWND window, UINT message, WPARAM wparam, LPARAM lparam)
{
    if (message == P11_QUIT_MESSAGE) {
        if (watched_pid && (DWORD)wparam == watched_pid && !reported_quit) {
            puts("quit");
            fflush(stdout);
            reported_quit = TRUE;
        }
        return 0;
    }
    return DefWindowProcW(window, message, wparam, lparam);
}

static BOOL CALLBACK find_visible_main(HWND window, LPARAM unused)
{
    DWORD pid;
    GetWindowThreadProcessId(window, &pid);
    if (pid != watched_pid || !IsWindowVisible(window) || !is_main_window(window)) return TRUE;
    best = window;
    return FALSE;
}

static void update_main_windows(HWND window)
{
    DWORD pid;
    DWORD thread = GetWindowThreadProcessId(window, &pid);
    if (!watched_pid) {
        if (!IsWindowVisible(window) || !is_main_window(window) || !is_client_window(window)) return;
        watched_pid = pid;
        // Mac Quit sends WM_ENDSESSION to the client thread; closing a window does not.
        quit_hook = SetWindowsHookExW(WH_CALLWNDPROC, quit_callback, quit_library, thread);
        if (!quit_hook) {
            fprintf(stderr, "Could not observe client Quit: %lu\n", GetLastError());
            puts("error quit observer");
            fflush(stdout);
            PostQuitMessage(2);
            return;
        }
    }
    if (window != last_visible && (pid != watched_pid || !is_main_window(window))) return;
    best = NULL;
    EnumWindows(find_visible_main, 0);
    if (best) {
        last_visible = best;
        if (reported_hidden) {
            puts("visible");
            fflush(stdout);
        }
        reported_hidden = FALSE;
    } else if (last_visible && !reported_hidden && IsWindow(last_visible) && is_main_window(last_visible)) {
        // Restore the actual last window, even if a larger login window still exists hidden.
        printf("hidden %lu %llu\n", watched_pid, (unsigned long long)(UINT_PTR)last_visible);
        fflush(stdout);
        reported_hidden = TRUE;
    }
}

static void CALLBACK visibility_changed(HWINEVENTHOOK hook, DWORD event, HWND window, LONG object,
                                        LONG child, DWORD thread, DWORD time)
{
    WCHAR cls[80];
    if (object != OBJID_WINDOW || child != CHILDID_SELF || !window) return;
    if (event == EVENT_OBJECT_DESTROY || event == EVENT_OBJECT_SHOW || event == EVENT_OBJECT_HIDE ||
        event == EVENT_OBJECT_NAMECHANGE) update_main_windows(window);
    if (event != EVENT_OBJECT_SHOW && event != EVENT_OBJECT_HIDE) return;
    if (!GetClassNameW(window, cls, ARRAYSIZE(cls)) || wcscmp(cls, L"Qt51518QWindowIcon")) return;
    if (is_client_window(window)) EnumChildWindows(window, refresh_document, 0);
}

static int watch_documents(void)
{
    WCHAR library_path[1024];
    DWORD length = GetModuleFileNameW(NULL, library_path, ARRAYSIZE(library_path));
    if (!length || length >= ARRAYSIZE(library_path)) return 2;
    WCHAR *name = wcsrchr(library_path, L'\\');
    if (!name) return 2;
    ++name;
    if (library_path + ARRAYSIZE(library_path) - name < ARRAYSIZE(L"WindowQuit.dll")) return 2;
    wcscpy(name, L"WindowQuit.dll");
    quit_library = LoadLibraryW(library_path);
    if (!quit_library) return 2;
    quit_callback = (HOOKPROC)GetProcAddress(quit_library, "P11ObserveQuit");
    if (!quit_callback) return 2;
    WNDCLASSW cls = { .lpfnWndProc = quit_window, .hInstance = GetModuleHandleW(NULL),
                      .lpszClassName = P11_QUIT_WINDOW_CLASS };
    if (!RegisterClassW(&cls)) return 2;
    HWND monitor = CreateWindowExW(0, cls.lpszClassName, L"", 0, 0, 0, 0, 0, HWND_MESSAGE, NULL,
                                   cls.hInstance, NULL);
    if (!monitor) return 2;
    HWINEVENTHOOK hook = SetWinEventHook(EVENT_OBJECT_DESTROY, EVENT_OBJECT_NAMECHANGE, NULL, visibility_changed,
                                         0, 0, WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    if (!hook) return 2;
    // The launcher waits for this byte before starting the client.
    fputc('1', stdout);
    fflush(stdout);
    MSG message;
    int status;
    while ((status = GetMessageW(&message, NULL, 0, 0)) > 0) {
        TranslateMessage(&message);
        DispatchMessageW(&message);
    }
    if (quit_hook) UnhookWindowsHookEx(quit_hook);
    UnhookWinEvent(hook);
    DestroyWindow(monitor);
    FreeLibrary(quit_library);
    return status < 0 ? 2 : (int)message.wParam;
}

int wmain(int argc, WCHAR **argv)
{
    if (argc != 3 && argc != 5) return 2;
    client_name = argv[2];
    if (argc == 5) {
        if (wcscmp(argv[1], L"show-hidden")) return 2;
        watched_pid = wcstoul(argv[3], NULL, 10);
        HWND target = (HWND)(UINT_PTR)wcstoull(argv[4], NULL, 10);
        DWORD pid = 0;
        GetWindowThreadProcessId(target, &pid);
        if (pid != watched_pid || !is_main_window(target) || !is_client_window(target)) return 0;
        EnumWindows(find_visible_main, 0);
        if (best) return 0;
        if (!ShowWindowAsync(target, SW_SHOW)) return 1;
        SetForegroundWindow(target);
        return 0;
    }
    if (!wcscmp(argv[1], L"watch")) return watch_documents();
    if (wcscmp(argv[1], L"show")) return 2;
    EnumWindows(find_window, 0);
    // A reopen can arrive while the client is still creating its first window.
    if (!best) return 0;
    if (IsIconic(best) && !ShowWindowAsync(best, SW_RESTORE)) return 1;
    SetForegroundWindow(best);
    return 0;
}
