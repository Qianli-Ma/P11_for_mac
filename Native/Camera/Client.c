// SPDX-License-Identifier: LGPL-2.1-or-later
#include "Camera.h"
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <libgen.h>
#include <limits.h>
#include <os/log.h>
#include <pthread.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <unistd.h>

struct camera {
    int fd;
    pid_t pid;
    pthread_mutex_t reader;
    atomic_bool stopping;
};

void *camera_create(void)
{
    struct camera *cam = calloc(1, sizeof(*cam));
    if (!cam) return NULL;
    if (pthread_mutex_init(&cam->reader, NULL)) {
        free(cam);
        return NULL;
    }
    cam->fd = -1;
    return cam;
}

// A private, unnamed channel per graph. EOF also tells the helper that Wine crashed.
static int launch(pid_t *pid, int fd)
{
    Dl_info info;
    char directory[PATH_MAX], path[PATH_MAX];
    if (!dladdr(camera_start, &info) || !dirname_r(info.dli_fname, directory)) return ENOENT;
    if (snprintf(path, sizeof(path), "%s/P11Camera", directory) >= sizeof(path)) return ENAMETOOLONG;
    char *argv[] = {path, NULL};
    char *env[] = {NULL};
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    int error = posix_spawn_file_actions_init(&actions);
    if (error) return error;
    error = posix_spawnattr_init(&attr);
    if (!error) {
        error = posix_spawnattr_setflags(&attr, POSIX_SPAWN_CLOEXEC_DEFAULT);
        if (!error) error = posix_spawn_file_actions_adddup2(&actions, fd, STDIN_FILENO);
        if (!error) error = posix_spawn(pid, path, &actions, &attr, argv, env);
        posix_spawnattr_destroy(&attr);
    }
    posix_spawn_file_actions_destroy(&actions);
    return error;
}

int camera_start(void *device)
{
    struct camera *cam = device;
    if (cam->fd >= 0) return 1;
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) return 0;
    int error = 0;
    if (fcntl(pair[0], F_SETFD, FD_CLOEXEC) < 0 || fcntl(pair[1], F_SETFD, FD_CLOEXEC) < 0 ||
        write(pair[0], "S", 1) != 1) error = errno;
    else error = launch(&cam->pid, pair[1]);
    close(pair[1]);
    if (error) {
        os_log_error(OS_LOG_DEFAULT, "P11 camera helper launch failed %{public}d", error);
        close(pair[0]);
        return 0;
    }
    cam->stopping = 0;
    cam->fd = pair[0];
    return 1;
}

enum frame_result camera_read(void *device, void *data)
{
    struct camera *cam = device;
    pthread_mutex_lock(&cam->reader);
    size_t offset = 0;
    while (cam->fd >= 0 && offset < bytes) {
        ssize_t n = read(cam->fd, (char *)data + offset, bytes - offset);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        offset += n;
    }
    enum frame_result result = cam->stopping ? frame_cancelled :
                               offset == bytes ? frame_ready : frame_failed;
    pthread_mutex_unlock(&cam->reader);
    return result;
}

void camera_stop(void *device)
{
    struct camera *cam = device;
    if (cam->fd < 0) return;
    // DirectShow serializes Run and Pause. Wake a concurrent read before closing its fd.
    cam->stopping = 1;
    shutdown(cam->fd, SHUT_RDWR);
    pthread_mutex_lock(&cam->reader);
    close(cam->fd);
    cam->fd = -1;
    pthread_mutex_unlock(&cam->reader);
    int status;
    pid_t ended;
    do { ended = waitpid(cam->pid, &status, 0); } while (ended < 0 && errno == EINTR);
    if (ended < 0) os_log_error(OS_LOG_DEFAULT, "P11 camera wait failed %{public}d", errno);
    else if (status) os_log_error(OS_LOG_DEFAULT, "P11 camera helper status %{public}d", status);
}

void camera_destroy(void *device)
{
    struct camera *cam = device;
    camera_stop(cam);
    pthread_mutex_destroy(&cam->reader);
    free(cam);
}
