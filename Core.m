// Starts the optional Metal renderer in SpringBoard, a few seconds after launch.
// If LGKCore.dylib isn't installed this is a no-op and everything uses the stock-blur renderer.
#import "LGPortUtil.h"

__attribute__((constructor)) static void LGCoreInit(void) {
    if (!LGPortIsSpringBoard()) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{ LGMetalPrepare(); });
}
