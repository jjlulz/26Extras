// STAND-IN for your own LGSupport. Replace this file and LGSupport.m with yours if you have them;
// only these symbols are used by the renderer and the modules.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

#ifdef __cplusplus
extern "C" {
#endif

BOOL    LGPrefBool(NSString *key, BOOL fallback);
CGFloat LGPrefFloat(NSString *key, CGFloat fallback);
BOOL    LGActive(void);                    // master switch ("Enabled")
BOOL    LGHostEnabled(NSString *prefix);   // per-module switch ("<Prefix>.Enabled")
BOOL    LGMetalAllowed(void);
void    LGMetalMarkerSet(void);
void    LGMetalMarkerClear(void);
void    LGLogImpl(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

#ifdef __cplusplus
}
#endif

#define LGLog(...) LGLogImpl(__VA_ARGS__)
