#include <windows.h>
#include <wchar.h>
#include <tlhelp32.h>
#include <string.h>
#include <stdio.h>
#include "WindowQuit.h"

static const WCHAR *client_name;
static HWND best;

static LSTATUS prepare_network(void)
{
    static const WCHAR path[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings";
    static const WCHAR name[] = L"DefaultConnectionSettings";
    static const WCHAR *const explicit_settings[] = {L"ProxyServer", L"ProxyOverride", L"AutoConfigURL", L"AutoDetect"};
    HKEY settings, connections;
    LSTATUS status = RegOpenKeyExW(HKEY_CURRENT_USER, path, 0, KEY_READ | KEY_CREATE_SUB_KEY, &settings);
    if (status) return status;

    DWORD enabled, size = sizeof(enabled);
    status = RegGetValueW(settings, NULL, L"ProxyEnable", RRF_RT_REG_DWORD, NULL, &enabled, &size);
    if (status != ERROR_FILE_NOT_FOUND && (status || enabled)) goto done;
    for (size_t i = 0; i < ARRAYSIZE(explicit_settings); ++i) {
        status = RegQueryValueExW(settings, explicit_settings[i], NULL, NULL, NULL, NULL);
        if (status != ERROR_FILE_NOT_FOUND) goto done;
    }
    status = RegCreateKeyExW(settings, L"Connections", 0, NULL, 0, KEY_QUERY_VALUE | KEY_SET_VALUE,
                             NULL, &connections, NULL);
    if (status) goto done;
    status = RegQueryValueExW(connections, name, NULL, NULL, NULL, NULL);
    if (status == ERROR_FILE_NOT_FOUND) {
        // Wine defaults to WPAD without this value. Its PAC download blocks the
        // chat thread for 60 seconds. Use Wine's WinINet record with PROXY_TYPE_DIRECT.
        const DWORD defaults[16] = {0x46, 0, 1};
        status = RegSetValueExW(connections, name, 0, REG_BINARY, (const BYTE *)defaults, sizeof(defaults));
    }
    RegCloseKey(connections);
done:
    RegCloseKey(settings);
    return status;
}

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

// Qt draws a document frame in a separate layered window. Match its geometry
// independently of Z order and DPI, without exempting unrelated tool windows.
static BOOL is_document_frame(HWND frame, const RECT *outer)
{
    DWORD pid;
    if (!(GetWindowLongW(frame, GWL_EXSTYLE) & WS_EX_LAYERED) || GetWindow(frame, GW_OWNER) ||
        !IsWindowEnabled(frame) || !GetWindowThreadProcessId(frame, &pid)) return FALSE;

    HWND doc = NULL;
    while ((doc = FindWindowExW(NULL, doc, L"Qt51518QWindowIcon", NULL))) {
        DWORD owner_pid;
        RECT inner;
        WCHAR title[16];
        if (!GetWindowThreadProcessId(doc, &owner_pid) || owner_pid != pid || !IsWindowVisible(doc) ||
            !is_main_window(doc) || !GetWindowTextW(doc, title, ARRAYSIZE(title)) ||
            !wcscmp(title, L"鹏实e") || !GetWindowRect(doc, &inner)) continue;
        LONG margin = inner.left - outer->left;
        if (margin > 0 && InflateRect(&inner, margin, margin) && EqualRect(&inner, outer)) return TRUE;
    }
    return FALSE;
}

struct chat_search { BOOL allow_documents, blocked; };

// The login dialog shares the product title, but lacks both sizing buttons.
static BOOL CALLBACK find_chat_window(HWND window, LPARAM param)
{
    if (!IsWindowVisible(window) || !is_client_window(window)) return TRUE;
    struct chat_search *search = (struct chat_search *)param;
    RECT rect;
    WCHAR cls[80];
    if ((GetWindowLongW(window, GWL_EXSTYLE) & WS_EX_TOOLWINDOW) &&
        GetWindowRect(window, &rect) &&
        GetClassNameW(window, cls, ARRAYSIZE(cls)) && !wcscmp(cls, L"Qt51518QWindowToolSaveBits")) {
        // Qt's invisible 1x1 tray helper has WS_VISIBLE.
        if (rect.right - rect.left == 1 && rect.bottom - rect.top == 1) return TRUE;
        if (search->allow_documents && is_document_frame(window, &rect)) return TRUE;
    }

    WCHAR title[16];
    const DWORD buttons = WS_MINIMIZEBOX | WS_MAXIMIZEBOX;
    if (!is_main_window(window) || GetWindow(window, GW_OWNER) || !IsWindowEnabled(window) ||
        (GetWindowLongW(window, GWL_STYLE) & buttons) != buttons ||
        (GetClassLongW(window, GCL_STYLE) & CS_NOCLOSE) ||
        !GetWindowTextW(window, title, ARRAYSIZE(title))) {
        search->blocked = TRUE;
        return FALSE;
    }
    // Wine 11 can leave independent document windows to WM_QUERYENDSESSION.
    // Never send SC_CLOSE to a document or choose between duplicate chat windows.
    BOOL chat = !wcscmp(title, L"鹏实e");
    if (!chat && search->allow_documents) return TRUE;
    if (!chat || best) {
        search->blocked = TRUE;
        return FALSE;
    }
    best = window;
    return TRUE;
}

static void CALLBACK chat_closed(HWINEVENTHOOK hook, DWORD event, HWND window, LONG object,
                                 LONG child, DWORD thread, DWORD time)
{
    if (window == best && object == OBJID_WINDOW && child == CHILDID_SELF &&
        (event == EVENT_OBJECT_HIDE || event == EVENT_OBJECT_DESTROY)) PostQuitMessage(0);
}

static int prepare_quit(BOOL allow_documents)
{
    struct chat_search search = { .allow_documents = allow_documents };
    if (!EnumWindows(find_chat_window, (LPARAM)&search)) return search.blocked ? 0 : 1;
    if (!best) return 0;

    // Qt cancels WM_QUERYENDSESSION when closing the chat window to the tray.
    // Its normal close command returns before the window is actually hidden.
    DWORD pid;
    if (!GetWindowThreadProcessId(best, &pid)) return 1;
    // Wine rejects cross-process thread hooks. Filter by PID and the exact HWND.
    HWINEVENTHOOK hook = SetWinEventHook(EVENT_OBJECT_DESTROY, EVENT_OBJECT_HIDE, NULL,
                                        chat_closed, pid, 0, WINEVENT_OUTOFCONTEXT);
    if (!hook) return 1;
    // The GUI thread can be unavailable for about a minute immediately after login.
    UINT_PTR timer = SetTimer(NULL, 0, 90000, NULL);
    int result = 1;
    if (timer && PostMessageW(best, WM_SYSCOMMAND, SC_CLOSE, 0)) {
        MSG msg;
        int status;
        while ((status = GetMessageW(&msg, NULL, 0, 0)) > 0) {
            if (msg.message == WM_TIMER && msg.wParam == timer) break;
            DispatchMessageW(&msg);
        }
        if (status == 0 && !IsWindowVisible(best)) result = 0;
    }
    if (timer) KillTimer(NULL, timer);
    UnhookWinEvent(hook);
    return result;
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

static DWORD WINAPI wait_for_launcher(void *context)
{
    BYTE byte;
    DWORD count;
    // The launcher never writes data. EOF must wake even an idle window monitor.
    BOOL ok = ReadFile(GetStdHandle(STD_INPUT_HANDLE), &byte, 1, &count, NULL);
    BOOL closed = ok ? count == 0 : GetLastError() == ERROR_BROKEN_PIPE;
    PostThreadMessageW((DWORD)(UINT_PTR)context, WM_QUIT, closed ? 0 : 2, 0);
    return 0;
}

static int watch_documents(BOOL track_launcher)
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
    if (track_launcher) {
        HANDLE thread = CreateThread(NULL, 0, wait_for_launcher, (void *)(UINT_PTR)GetCurrentThreadId(), 0, NULL);
        if (!thread) return 2;
        CloseHandle(thread);
    }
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
    if (!wcscmp(argv[1], L"watch")) return watch_documents(FALSE);
    if (!wcscmp(argv[1], L"watch-launcher")) return watch_documents(TRUE);
    if (!wcscmp(argv[1], L"prepare-network")) return prepare_network();
    if (!wcscmp(argv[1], L"prepare-quit")) return prepare_quit(FALSE);
    if (!wcscmp(argv[1], L"prepare-quit-with-documents")) return prepare_quit(TRUE);
    if (wcscmp(argv[1], L"show")) return 2;
    EnumWindows(find_window, 0);
    // A reopen can arrive while the client is still creating its first window.
    if (!best) return 0;
    if (IsIconic(best) && !ShowWindowAsync(best, SW_RESTORE)) return 1;
    SetForegroundWindow(best);
    return 0;
}
