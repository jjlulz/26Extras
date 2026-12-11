#import <UIKit/UIKit.h>

#ifdef __cplusplus
extern "C" {
#endif

BOOL LGGlassSupported(void);
BOOL LGMetalPrepare(void);
void LGRemoveGlass(UIView *stock);
UIView *LGInstallGlass(UIView *stock, NSString *prefix, CGFloat radius);
void LGDumpOnce(UIView *view, NSString *tag);

#ifdef __cplusplus
}
#endif
