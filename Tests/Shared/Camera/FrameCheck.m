// Test real frame conversion with a known padded, top-down pattern.
#import "../../../Engines/Shared/Camera/Camera.m"
#include <assert.h>

static void check(size_t w, size_t h, size_t margin)
{
    @autoreleasepool {
        CVPixelBufferRef pixel;
        NSDictionary *settings = @{(NSString *)kCVPixelBufferBytesPerRowAlignmentKey: @512};
        assert(CVPixelBufferCreate(NULL, w, h, kCVPixelFormatType_32BGRA,
            (__bridge CFDictionaryRef)settings, &pixel) == kCVReturnSuccess);
        assert(CVPixelBufferLockBaseAddress(pixel, 0) == kCVReturnSuccess);
        for (size_t y = 0; y < h; ++y) {
            uint32_t *row = (uint32_t *)((char *)CVPixelBufferGetBaseAddress(pixel)
                                        + y * CVPixelBufferGetBytesPerRow(pixel));
            for (size_t x = 0; x < w; ++x) {
                if (x < margin || x >= w-margin) row[x] = 0xff00ff00; // green margins
                else row[x] = (y < h/2) ? 0xffff0000 : 0xff0000ff;  // red above blue
            }
        }
        NSMutableData *tmp = [NSMutableData dataWithLength:640 * 480 * 4];
        NSMutableData *out = [NSMutableData dataWithLength:921600];
        assert(convert(pixel, tmp.mutableBytes, out.mutableBytes));
        CVPixelBufferUnlockBaseAddress(pixel, 0);
        CVPixelBufferRelease(pixel);
        const uint8_t *bottom = out.bytes;
        const uint8_t *top = bottom + 921597;
        assert(bottom[0] == 255 && bottom[1] == 0 && bottom[2] == 0);
        assert(top[0] == 0 && top[1] == 0 && top[2] == 255);
        printf("PASS %zux%zu crop/scale, BGR, bottom-up, size\n",w,h);
    }
}
int main(void) {
    check(1920,1080,240);
    check(640,480,0);
    check(1280,720,160);
    return 0;
}
