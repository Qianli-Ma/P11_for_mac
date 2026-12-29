// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once
#include <stdint.h>

enum { width = 640, height = 480, bytes = width * height * 3 };
enum frame_result { frame_ready, frame_cancelled, frame_failed };

void *camera_create(void);
int camera_start(void *device);
void camera_stop(void *device);
enum frame_result camera_read(void *device, void *data);
void camera_destroy(void *device);
