// Small helpers shared by the iOS 12 module ports. Header-only, no extra dependencies beyond
// LGGlass.h / LGSupport.h (the renderer API: LGInstallGlass, LGRemoveGlass, LGActive,
// LGHostEnabled, LGPrefBool, LGPrefFloat, LGLog, LGDumpOnce).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "LGGlass.h"
#import "LGSupport.h"

static inline BOOL LGPortIsSpringBoard(void) {
    return [NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"];
}

static inline BOOL LGPortClassIs(id object, NSString *name) {
    return [NSStringFromClass([object class]) isEqualToString:name];
}

static inline BOOL LGPortHasAncestorNamed(UIView *view, NSString *name) {
    for (UIView *a = view.superview; a; a = a.superview)
        if (LGPortClassIs(a, name)) return YES;
    return NO;
}

// views that draw a blur by themselves (the thing the glass replaces)
static inline BOOL LGPortBackdropLike(UIView *view) {
    Class backdrop = NSClassFromString(@"CABackdropLayer");
    if (backdrop && [view.layer isKindOfClass:backdrop]) return YES;
    NSString *name = NSStringFromClass(view.class);
    return [view isKindOfClass:UIVisualEffectView.class] ||
           [name isEqualToString:@"_UIBackdropView"] ||
           [name isEqualToString:@"MTMaterialView"];
}

// hide a stock view and remember it so it can be restored when the tweak turns off
static inline void LGPortHide(UIView *owner, const void *key, UIView *view) {
    NSHashTable<UIView *> *table = objc_getAssociatedObject(owner, key);
    if (!table) {
        table = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(owner, key, table, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (view.hidden) return;          // stock already hid it: not ours to restore
    view.hidden = YES;
    [table addObject:view];
}

static inline void LGPortRestore(UIView *owner, const void *key) {
    NSHashTable<UIView *> *table = objc_getAssociatedObject(owner, key);
    for (UIView *view in table.allObjects) view.hidden = NO;
    objc_setAssociatedObject(owner, key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static inline CGFloat LGPortPixel(UIView *view, CGFloat value) {
    CGFloat scale = view.window.screen.scale ?: UIScreen.mainScreen.scale ?: 2.0;
    return round(value * scale) / scale;
}
