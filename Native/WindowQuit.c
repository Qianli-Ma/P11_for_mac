#include <windows.h>
#include "WindowQuit.h"

__declspec(dllexport) LRESULT CALLBACK P11ObserveQuit(int code, WPARAM wparam, LPARAM lparam)
{
    if (code >= 0) {
        const CWPSTRUCT *message = (const CWPSTRUCT *)lparam;
        if (message->message == WM_ENDSESSION && message->wParam) {
            HWND monitor = FindWindowExW(HWND_MESSAGE, NULL, P11_QUIT_WINDOW_CLASS, NULL);
            if (monitor) PostMessageW(monitor, P11_QUIT_MESSAGE, GetCurrentProcessId(), 0);
        }
    }
    return CallNextHookEx(NULL, code, wparam, lparam);
}
