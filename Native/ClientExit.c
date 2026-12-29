#include <windows.h>
#include <string.h>

extern BOOL shutdown_close_windows(BOOL force);

int main(int argc, char **argv)
{
    if (argc != 3 || strcmp(argv[1], "--end-session") || strcmp(argv[2], "--shutdown")) return 2;
    return shutdown_close_windows(FALSE) ? 0 : 1;
}
