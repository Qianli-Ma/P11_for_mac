#import <AVFoundation/AVFoundation.h>
#include <stdint.h>

// MetalSharp-Wine 4f465538, dlls/avicap32/unixlib.h. Neither target ABI has a pointer here.
typedef struct {
    uint16_t index, name[32], version[32];
} DeviceDescription;
_Static_assert(sizeof(DeviceDescription) == 130, "avicap32 ABI");

static int32_t describe(void *arg)
{
    DeviceDescription *device = arg;
    if (device->index != 0) return (int32_t)0xc0000034;
    @autoreleasepool {
        if (![AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera
                                               mediaType:AVMediaTypeVideo position:AVCaptureDevicePositionUnspecified])
            return (int32_t)0xc0000034;
        static const uint16_t name[] = u"P11 macOS Camera";
        static const uint16_t version[] = u"AVFoundation";
        memcpy(device->name, name, sizeof(name));
        memcpy(device->version, version, sizeof(version));
        return 0;
    }
}

typedef int32_t (*entry_t)(void *);
const entry_t __wine_unix_call_funcs[] = { describe };
const entry_t __wine_unix_call_wow64_funcs[] = { describe };
