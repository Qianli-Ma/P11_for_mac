// SPDX-License-Identifier: LGPL-2.1-or-later
#import <Foundation/Foundation.h>
#import <os/log.h>
#include <errno.h>
#include <sys/socket.h>
#include <unistd.h>
#include "Camera.h"

static ssize_t receiveCommand(char *command)
{
    ssize_t n;
    do { n = recv(STDIN_FILENO, command, 1, 0); } while (n < 0 && errno == EINTR);
    return n;
}

static BOOL startRequested(void)
{
    struct sockaddr_storage peer;
    int type, enabled = 1;
    socklen_t size = sizeof(peer), typeSize = sizeof(type);
    char command;
    return getpeername(STDIN_FILENO, (struct sockaddr *)&peer, &size) == 0 &&
           peer.ss_family == AF_UNIX &&
           getsockopt(STDIN_FILENO, SOL_SOCKET, SO_TYPE, &type, &typeSize) == 0 && type == SOCK_STREAM &&
           setsockopt(STDIN_FILENO, SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled)) == 0 &&
           receiveCommand(&command) == 1 && command == 'S';
}

static int stream(void *camera)
{
    NSMutableData *frame = [NSMutableData dataWithLength:bytes];
    for (;;) {
        switch (camera_read(camera, frame.mutableBytes)) {
            case frame_cancelled: return 0;
            case frame_failed: return 1;
            case frame_ready: break;
        }
        for (size_t offset = 0; offset < bytes;) {
            ssize_t n = send(STDIN_FILENO, (const uint8_t *)frame.bytes + offset, bytes - offset, 0);
            if (n < 0 && errno == EINTR) continue;
            if (n < 0 && (errno == EPIPE || errno == ECONNRESET || errno == ENOTCONN)) return 0;
            if (n <= 0) {
                os_log_error(OS_LOG_DEFAULT, "P11 camera frame write failed %{public}d", errno);
                return 1;
            }
            offset += n;
        }
    }
}

static int run(void)
{
    void *camera = camera_create();
    if (!camera) return 1;
    if (!camera_start(camera)) {
        camera_destroy(camera);
        return 1;
    }

    // Watch the parent independently of frame delivery, including during the permission prompt.
    __block int result;
    dispatch_group_t writer = dispatch_group_create();
    dispatch_group_async(writer, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool { result = stream(camera); }
        shutdown(STDIN_FILENO, SHUT_RDWR);
    });
    char command;
    ssize_t n = receiveCommand(&command);
    BOOL failed = n > 0 || (n < 0 && errno != ECONNRESET && errno != ENOTCONN);
    if (failed) os_log_error(OS_LOG_DEFAULT, "P11 camera unexpected control input");
    shutdown(STDIN_FILENO, SHUT_RDWR);
    camera_stop(camera);
    dispatch_group_wait(writer, DISPATCH_TIME_FOREVER);
    camera_destroy(camera);
    return failed ? 1 : result;
}

int main(void)
{
    if (!startRequested()) {
        os_log_error(OS_LOG_DEFAULT, "P11 camera missing local start request");
        return 2;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool { exit(run()); }
    });
    dispatch_main();
}
