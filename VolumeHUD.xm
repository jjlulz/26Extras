// VolumeHUD + ringer HUD for iOS 12.
// iOS 16 uses SBElasticSliderMaterialWrapperView / SBRingerPillView. Neither exists on iOS 12:
// the volume and ringer HUDs are both SBHUDView subclasses (SBVolumeHUDView, SBRingerHUDView),
// so one hook on the base class covers volume and ringer ("PillHUD" is folded into this file).
//
// Only the stock blur view gets replaced. The glyph and the volume segments are never touched,
// because LGInstallGlass hides every subview of the view it is given.
#import "LGPortUtil.h"

@interface SBHUDView : UIView
@end

static const void *kLGHUDHost   = &kLGHUDHost;
static const void *kLGHUDHidden = &kLGHUDHidden;

static void LGHUDCollect(UIView *root, UIView *hud, UIView *host, NSMutableArray<UIView *> *out, NSUInteger depth) {
    for (UIView *view in root.subviews) {
        if (view == host) continue;
        if (LGPortBackdropLike(view) &&
            CGRectGetWidth(view.bounds)  >= CGRectGetWidth(hud.bounds)  * 0.9 &&
            CGRectGetHeight(view.bounds) >= CGRectGetHeight(hud.bounds) * 0.9) {
            [out addObject:view];
            continue;
        }
        if (depth < 2) LGHUDCollect(view, hud, host, out, depth + 1);
    }
}

static void LGHUDTeardown(UIView *hud) {
    UIView *host = objc_getAssociatedObject(hud, kLGHUDHost);
    if (host) {
        LGRemoveGlass(host);
        [host removeFromSuperview];
        objc_setAssociatedObject(hud, kLGHUDHost, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    LGPortRestore(hud, kLGHUDHidden);
}

static void LGHUDUpdate(UIView *hud) {
    if (!hud) return;
    if (!LGActive() || !LGHostEnabled(@"VolumeHUD")) { LGHUDTeardown(hud); return; }
    if (CGRectIsEmpty(hud.bounds)) return;
    if ([hud isKindOfClass:UIVisualEffectView.class]) return;   // would hide the HUD's own content

    if (LGPrefBool(@"Debug.Dump", NO)) LGDumpOnce(hud, @"HUD12");

    UIView *host = objc_getAssociatedObject(hud, kLGHUDHost);
    NSMutableArray<UIView *> *backgrounds = [NSMutableArray array];
    LGHUDCollect(hud, hud, host, backgrounds, 0);
    if (!backgrounds.count && !host) return;   // unknown layout: leave the stock HUD alone

    CGFloat radius = MIN(CGRectGetWidth(hud.bounds), CGRectGetHeight(hud.bounds)) * 0.22;

    if (!host) {
        // empty container so the glass never hides the glyph / segments
        host = [[UIView alloc] initWithFrame:hud.bounds];
        host.userInteractionEnabled = NO;
        host.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [hud insertSubview:host atIndex:0];
        objc_setAssociatedObject(hud, kLGHUDHost, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(host.frame, hud.bounds)) host.frame = hud.bounds;

    if (!LGInstallGlass(host, @"VolumeHUD", radius)) { LGHUDTeardown(hud); return; }

    for (UIView *background in backgrounds) LGPortHide(hud, kLGHUDHidden, background);
    if (fabs(hud.layer.cornerRadius - radius) > 0.01) hud.layer.cornerRadius = radius;
}

%group LGHUD12
%hook SBHUDView
- (void)didMoveToWindow { %orig; if (self.window) LGHUDUpdate((UIView *)self); }
- (void)layoutSubviews  { %orig; LGHUDUpdate((UIView *)self); }
%end
%end

%ctor {
    if (!LGPortIsSpringBoard() || !NSClassFromString(@"SBHUDView")) return;
    %init(LGHUD12);
}
