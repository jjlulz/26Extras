// Control Center for iOS 12 (CCUIModularControlCenterOverlayViewController era).
// Same module/slider logic as the iOS 16 file, rewritten on top of LGInstallGlass.
//
// Dropped on purpose (A8: 1 GB RAM, weak GPU):
//  - the global CALayer / CAFilter swizzles (blur cap, dim sync, corner-radius lock). Those run on
//    every setFilters/setValue/setCornerRadius in SpringBoard, which is far too hot for an A8.
//  - the fullscreen backdrop restyle and its display-link dim driver.
#import "LGPortUtil.h"

static CGFloat sCCSmallModuleRadius = 0.0;

static BOOL LGCCIsSlider(UIView *view) {
    return LGPortClassIs(view, @"CCUIContinuousSliderView") ||
           LGPortClassIs(view, @"MRUContinuousSliderView");
}

static UIView *LGCCSliderAncestor(UIView *view) {
    for (UIView *v = view; v; v = v.superview) if (LGCCIsSlider(v)) return v;
    return nil;
}

static UIView *LGCCModuleAncestor(UIView *view) {
    for (UIView *v = view.superview; v; v = v.superview)
        if (LGPortClassIs(v, @"CCUIContentModuleContainerView")) return v;
    return nil;
}

// the white "fill" of a slider is also a material: it must keep its stock look
static BOOL LGCCIsSliderFill(UIView *material, UIView *slider) {
    for (UIView *v = material.superview; v && v != slider; v = v.superview)
        if (LGPortClassIs(v, @"UIView") && v.layer.masksToBounds) return YES;
    return NO;
}

static CGFloat LGCCModuleRadius(UIView *module) {
    CGFloat h = CGRectGetHeight(module.bounds);
    if (h <= 0.0) return 0.0;
    CGFloat r = h * 0.5;
    if (h < 100.0) { sCCSmallModuleRadius = r; return r; }
    return sCCSmallModuleRadius > 0.0 ? sCCSmallModuleRadius : r;
}

static BOOL LGCCModuleCandidate(UIView *module) {
    CGSize s = module.bounds.size;
    CGFloat mn = MIN(s.width, s.height), mx = MAX(s.width, s.height);
    return mn >= 20.0 && mx <= mn * 1.25;
}

// -1 = leave this material alone
static CGFloat LGCCRadiusForMaterial(UIView *material) {
    if (!LGPortClassIs(material, @"MTMaterialView")) return -1.0;
    CGFloat w = CGRectGetWidth(material.bounds), h = CGRectGetHeight(material.bounds);
    if (w < 30.0 || h < 30.0) return -1.0;

    UIView *slider = LGCCSliderAncestor(material);
    if (slider) {
        if (LGCCIsSliderFill(material, slider)) return -1.0;
        CGFloat sw = CGRectGetWidth(slider.bounds), sh = CGRectGetHeight(slider.bounds);
        if (sw < 30.0 || sh < 30.0) return -1.0;
        return MIN(sw, sh) * 0.5;
    }

    UIView *module = LGCCModuleAncestor(material);
    if (!module) return -1.0;
    if (LGCCModuleCandidate(module)) return LGCCModuleRadius(module);
    if (w > 100.0 && h < 100.0) return h * 0.5;
    if (h > 100.0 && w < 100.0) return w * 0.5;
    return MIN(w, h) * 0.5;
}

static void LGCCWalk(UIView *root, NSUInteger depth) {
    for (UIView *view in root.subviews) {
        if (LGPortClassIs(view, @"MTMaterialView")) {
            CGFloat radius = LGCCRadiusForMaterial(view);
            if (radius >= 0.0) LGInstallGlass(view, @"ControlCenter", radius);
            continue;   // never descend into a material
        }
        if (depth < 6) LGCCWalk(view, depth + 1);
    }
}

static void LGCCRefreshModule(UIView *module) {
    if (!module.window && !module.superview) return;
    if (LGPrefBool(@"Debug.Dump", NO)) LGDumpOnce(module, @"CC12-module");
    if (LGCCModuleCandidate(module)) {
        CGFloat r = LGCCModuleRadius(module);
        if (fabs(module.layer.cornerRadius - r) > 0.01) module.layer.cornerRadius = r;
    }
    LGCCWalk(module, 0);
}

// expanded module panel: material is a direct child of the content container
static void LGCCRefreshExpanded(UIView *container) {
    for (UIView *view in container.subviews) {
        if (!LGPortClassIs(view, @"MTMaterialView")) continue;
        if (CGRectGetWidth(view.bounds) < 30.0 || CGRectGetHeight(view.bounds) < 30.0) continue;
        CGFloat radius = view.layer.cornerRadius > 0.0 ? view.layer.cornerRadius : 38.0;
        LGInstallGlass(view, @"ControlCenter", radius);
    }
}

%group LGCC12
%hook CCUIContentModuleContainerView
- (void)layoutSubviews  { %orig; if (LGActive()) LGCCRefreshModule((UIView *)self); }
- (void)didMoveToWindow { %orig; if (LGActive()) LGCCRefreshModule((UIView *)self); }
%end

%hook CCUIContentModuleContentContainerView
- (void)layoutSubviews { %orig; if (LGActive()) LGCCRefreshExpanded((UIView *)self); }
%end

%hook CCUIContinuousSliderView
- (void)layoutSubviews { %orig; if (LGActive()) LGCCWalk((UIView *)self, 0); }
%end
%end

%ctor {
    if (!LGPortIsSpringBoard() || !NSClassFromString(@"CCUIContentModuleContainerView")) return;
    %init(LGCC12);
}
