// SPDX-License-Identifier: LGPL-2.1-or-later
#import <AVFoundation/AVFoundation.h>
#import <Accelerate/Accelerate.h>
#import <os/log.h>
#include "Camera.h"

// AVFoundation can deliver 1080p even when the session requests 640 x 480.
static BOOL convert(CVPixelBufferRef image, uint8_t *scaled, uint8_t *frame)
{
    if (CVPixelBufferGetPixelFormatType(image) != kCVPixelFormatType_32BGRA) return NO;
    size_t w = CVPixelBufferGetWidth(image), h = CVPixelBufferGetHeight(image);
    size_t stride = CVPixelBufferGetBytesPerRow(image);
    const uint8_t *base = CVPixelBufferGetBaseAddress(image);
    // The session preset is advisory. Keep the frame's centre and avoid stretching 16:9 to 4:3.
    if (w != width || h != height) {
        size_t cropW = MIN(w, h * width / height);
        size_t cropH = MIN(h, w * height / width);
        vImage_Buffer src = {CVPixelBufferGetBaseAddress(image) + (h-cropH)/2*stride + (w-cropW)/2*4,
                             cropH, cropW, stride};
        vImage_Buffer dst = {scaled, height, width, width * 4};
        vImage_Error error = vImageScale_ARGB8888(&src, &dst, NULL, kvImageNoFlags);
        if (error != kvImageNoError) { os_log_error(OS_LOG_DEFAULT, "P11 camera resize failed %ld", (long)error); return NO; }
        base = dst.data;
        stride = dst.rowBytes;
    }
    // DirectShow RGB24 expects bottom-up BGR, the camera delivers top-down BGRA.
    for (int y = 0; y < height; y++) {
        const uint8_t *src = base + stride * y;
        uint8_t *dst = frame + (height - 1 - y) * width * 3;
        for (int x = 0; x < width; x++) memcpy(dst + x * 3, src + x * 4, 3);
    }
    return YES;
}

@interface P11Camera : NSObject <AVCaptureVideoDataOutputSampleBufferDelegate>
- (BOOL)start;
- (void)stop;
- (enum frame_result)read:(void *)buffer;
@end

@implementation P11Camera {
    dispatch_queue_t _queue;
    AVCaptureSession *_session;
    AVCaptureVideoDataOutput *_output;
    NSMutableData *_scaled;
    NSMutableData *_frame;
    NSCondition *_available;
    BOOL _ready, _stopped, _failed;
    unsigned _delivered;
}

- (instancetype)init
{
    if ((self = [super init])) {
        _queue = dispatch_queue_create("org.p11.camera", DISPATCH_QUEUE_SERIAL);
        _available = [NSCondition new];
        _stopped = YES;
    }
    return self;
}

// The helper may receive a disconnect while the permission dialog is open.
- (BOOL)start
{
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (status == AVAuthorizationStatusDenied || status == AVAuthorizationStatusRestricted) {
        os_log_error(OS_LOG_DEFAULT, "P11 camera access denied");
        return NO;
    }
    dispatch_sync(_queue, ^{
        if (self->_session) return;
        AVCaptureSession *session = [AVCaptureSession new];
        self->_session = session;
        [self->_available lock];
        self->_stopped = self->_failed = self->_ready = NO;
        self->_delivered = 0;
        [self->_available unlock];
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(self->_queue, ^{
                if (self->_session != session) return;
                if (!granted || ![self connect]) [self finish:YES];
            });
        }];
    });
    return YES;
}

- (BOOL)connect
{
    AVCaptureDevice *camera = [AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera
                                                                mediaType:AVMediaTypeVideo
                                                                 position:AVCaptureDevicePositionUnspecified];
    if (!camera) return NO;
    NSError *error;
    AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:camera error:&error];
    if (!input) {
        os_log_error(OS_LOG_DEFAULT, "P11 camera input failed %ld", (long)error.code);
        return NO;
    }
    if (![_session canAddInput:input]) return NO;
    [_session addInput:input];
    if (![_session canSetSessionPreset:AVCaptureSessionPreset640x480]) return NO;
    _session.sessionPreset = AVCaptureSessionPreset640x480;
    _output = [AVCaptureVideoDataOutput new];
    _output.videoSettings = @{(NSString *)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)};
    _output.alwaysDiscardsLateVideoFrames = YES;
    if (![_session canAddOutput:_output]) return NO;
    [_session addOutput:_output];
    _frame = [NSMutableData dataWithLength:bytes];
    _scaled = [NSMutableData dataWithLength:width * height * 4];
    [_output setSampleBufferDelegate:self queue:_queue];
    [_session startRunning];
    return _session.running;
}

- (void)captureOutput:(AVCaptureOutput *)output didOutputSampleBuffer:(CMSampleBufferRef)sample
       fromConnection:(AVCaptureConnection *)connection
{
    if (output != _output) return;
    CVPixelBufferRef image = CMSampleBufferGetImageBuffer(sample);
    if (!image || CVPixelBufferLockBaseAddress(image, kCVPixelBufferLock_ReadOnly) != kCVReturnSuccess) {
        [self finish:YES];
        return;
    }
    [_available lock];
    BOOL converted = convert(image, _scaled.mutableBytes, _frame.mutableBytes);
    _ready = converted;
    CVPixelBufferUnlockBaseAddress(image, kCVPixelBufferLock_ReadOnly);
    if (_ready) [_available signal];
    [_available unlock];
    if (!converted) [self finish:YES];
}

- (enum frame_result)read:(void *)buffer
{
    [_available lock];
    while (!_ready && !_stopped) [_available wait];
    enum frame_result result = _failed ? frame_failed : frame_cancelled;
    if (_ready) {
        memcpy(buffer, _frame.bytes, bytes);
        _ready = NO;
        _delivered++;
        if (_delivered == 1) os_log(OS_LOG_DEFAULT, "P11 camera first frame ready");
        result = frame_ready;
    }
    [_available unlock];
    return result;
}

- (void)finish:(BOOL)failed
{
    if (!_session) return;
    [_available lock];
    _ready = NO;
    _failed = failed;
    _stopped = YES;
    [_available signal];
    [_available unlock];
    [_output setSampleBufferDelegate:nil queue:NULL];
    [_session stopRunning];
    if (failed) os_log_error(OS_LOG_DEFAULT, "P11 camera capture failed");
    os_log(OS_LOG_DEFAULT, "P11 camera stopped, frames=%{public}u running=%{public}d", _delivered, _session.running);
    _session = nil;
    _output = nil;
    _frame = nil;
    _scaled = nil;
}

- (void)stop
{
    dispatch_sync(_queue, ^{ [self finish:NO]; });
}
@end

void *camera_create(void)
{
    return (__bridge_retained void *)[P11Camera new];
}

int camera_start(void *device)
{
    @autoreleasepool { return [(__bridge P11Camera *)device start]; }
}

void camera_stop(void *device)
{
    @autoreleasepool { [(__bridge P11Camera *)device stop]; }
}

enum frame_result camera_read(void *device, void *data)
{
    @autoreleasepool { return [(__bridge P11Camera *)device read:data]; }
}

void camera_destroy(void *device)
{
    @autoreleasepool { [(__bridge_transfer P11Camera *)device stop]; }
}
