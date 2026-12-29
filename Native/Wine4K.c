#include <spawn.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv, char **envp)
{
    if (argc < 3) {
        fputs("Expected the Wine loader and the program and its arguments.\n", stderr);
        return 64;
    }

    // The embedded loader skips MetalSharp's outer wrapper. Keep its PID for shutdown.
    posix_spawnattr_t attr;
    int error = posix_spawnattr_init(&attr);
    if (!error) {
        error = posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETEXEC);
        if (!error) error = posix_spawnattr_set_4k_page_size_np(&attr);
        if (!error) error = posix_spawn(NULL, argv[1], NULL, &attr, argv + 1, envp);
        posix_spawnattr_destroy(&attr);
    }
    fprintf(stderr, "Cannot start Wine with 4 KB pages: %s\n", strerror(error));
    return 126;
}
