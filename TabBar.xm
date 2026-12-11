// TabBar for iOS 12: floating glass capsule + a selection highlight.
// Lean on purpose for A8 devices. Compared with the iOS 16 file this drops:
//  - the CADisplayLink spring/lens animator, luma sampling timer, blue overlay, vibrance backdrop
//  - the UITabBar sizeThatFits / hitTest / pointInside overrides (the capsule stays inside the
//    bar's own bounds, so UIKit's normal layout and touch handling keep working)
// The selection highlight moves with one short UIView spring, no per-frame work of ours.
#import "LGPortUtil.h"

static const void *kLGTBHost      = &kLGTBHost;
static const void *kLGTBHighlight = &kLGTBHighlight;
static const void *kLGTBHidden    = &kLGTBHidden;
static const void *kLGTBBusy      = &kLGTBBusy;
static const void *kLGTBLast      = &kLGTBLast;

static BOOL LGTBAllowed(void) {
    return LGActive() && LGHostEnabled(@"TabBar");
}

static NSArray<UIView *> *LGTBButtons(UITabBar *bar) {
    Class buttonClass = NSClassFromString(@"UITabBarButton");
    NSMutableArray<UIView *> *buttons = [NSMutableArray array];
    if (!buttonClass) return buttons;
    for (UIView *view in bar.subviews)
        if ([view isKindOfClass:buttonClass]) [buttons addObject:view];
    BOOL rtl = bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    [buttons sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        CGFloat ax = a.center.x, bx = b.center.x;
        if (ax == bx) return NSOrderedSame;
        return (ax < bx) == !rtl ? NSOrderedAscending : NSOrderedDescending;
    }];
    return buttons;
}

static CGRect LGTBPillFrame(UITabBar *bar) {
    CGFloat width = CGRectGetWidth(bar.bounds);
    CGFloat contentHeight = CGRectGetHeight(bar.bounds) - bar.safeAreaInsets.bottom;
    CGSize windowSize = bar.window ? bar.window.bounds.size : UIScreen.mainScreen.bounds.size;
    BOOL landscape = windowSize.width > windowSize.height;

    CGFloat inset = 3.0;
    CGFloat height = MIN(contentHeight, MAX(26.0, contentHeight - inset * 2.0));
    CGFloat sideInset = landscape ? 24.0 : 12.0;
    CGFloat slot = landscape ? 110.0 : 67.0;
    CGFloat edge = landscape ? 12.0 : 16.0;
    NSUInteger count = bar.items.count;
    CGFloat available = MAX(0.0, width - sideInset * 2.0);
    CGFloat intrinsic = count ? slot * count + edge * 2.0 : available;
    CGFloat pillWidth = MIN(available, intrinsic);
    CGFloat top = (contentHeight - height) * 0.5;
    // fit the capsule to where the stock buttons really are, so icons and labels stay inside it
    NSArray<UIView *> *buttons = LGTBButtons(bar);
    if (buttons.count) {
        CGRect united = CGRectNull;
        for (UIView *button in buttons) united = CGRectUnion(united, button.frame);
        CGFloat y = MAX(0.0, CGRectGetMinY(united));
        CGFloat h = MIN(contentHeight - y, CGRectGetHeight(united));
        if (h >= 26.0) { top = y; height = h; }
    }
    CGRect rect = CGRectMake((width - pillWidth) * 0.5, top, pillWidth, height);
    return CGRectMake(LGPortPixel(bar, rect.origin.x), LGPortPixel(bar, rect.origin.y),
                      LGPortPixel(bar, rect.size.width), LGPortPixel(bar, rect.size.height));
}

static void LGTBTeardown(UITabBar *bar) {
    UIView *host = objc_getAssociatedObject(bar, kLGTBHost);
    if (host) {
        LGRemoveGlass(host);
        [host removeFromSuperview];
        objc_setAssociatedObject(bar, kLGTBHost, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIView *highlight = objc_getAssociatedObject(bar, kLGTBHighlight);
    [highlight removeFromSuperview];
    objc_setAssociatedObject(bar, kLGTBHighlight, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, kLGTBLast, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    LGPortRestore(bar, kLGTBHidden);
}

static void LGTBUpdateHighlight(UITabBar *bar, UIView *host, CGRect pill) {
    UIView *highlight = objc_getAssociatedObject(bar, kLGTBHighlight);
    NSUInteger index = bar.selectedItem ? [bar.items indexOfObjectIdenticalTo:bar.selectedItem] : NSNotFound;
    NSArray<UIView *> *buttons = LGTBButtons(bar);
    if (index == NSNotFound || index >= buttons.count) { highlight.hidden = YES; return; }

    if (!highlight) {
        highlight = [[UIView alloc] initWithFrame:CGRectZero];
        highlight.userInteractionEnabled = NO;
        highlight.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.20];
        highlight.layer.borderWidth = 0.5;
        highlight.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.30].CGColor;
        highlight.layer.masksToBounds = YES;
        [bar insertSubview:highlight aboveSubview:host];
        objc_setAssociatedObject(bar, kLGTBHighlight, highlight, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    highlight.hidden = NO;

    UIView *button = buttons[index];
    CGFloat h = CGRectGetHeight(pill) - 6.0;
    CGFloat w = MIN(CGRectGetWidth(button.frame), 94.0);
    CGRect target = CGRectMake(LGPortPixel(bar, CGRectGetMidX(button.frame) - w * 0.5),
                               LGPortPixel(bar, CGRectGetMinY(pill) + 3.0),
                               LGPortPixel(bar, w), LGPortPixel(bar, h));
    CGRect limit = CGRectInset(pill, 1.0, 1.0);
    if (!CGRectIsNull(CGRectIntersection(target, limit))) target = CGRectIntersection(target, limit);
    highlight.layer.cornerRadius = CGRectGetHeight(target) * 0.5;
    if (CGRectEqualToRect(highlight.frame, target)) return;

    NSNumber *last = objc_getAssociatedObject(bar, kLGTBLast);
    objc_setAssociatedObject(bar, kLGTBLast, @(index), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL animate = last && last.unsignedIntegerValue != index && bar.window && !CGRectIsEmpty(highlight.frame);
    if (animate) {
        [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ highlight.frame = target; } completion:nil];
    } else {
        highlight.frame = target;
    }
}

static void LGTBStyle(UITabBar *bar) {
    if (!bar || !bar.window || CGRectIsEmpty(bar.bounds)) return;
    if ([objc_getAssociatedObject(bar, kLGTBBusy) boolValue]) return;
    if (!LGTBAllowed()) { LGTBTeardown(bar); return; }
    objc_setAssociatedObject(bar, kLGTBBusy, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (LGPrefBool(@"Debug.Dump", NO)) LGDumpOnce(bar, @"TabBar12");

    // iOS 12: stock backdrop + shadow live in _UIBarBackground
    Class backgroundClass = NSClassFromString(@"_UIBarBackground");
    for (UIView *view in bar.subviews)
        if (backgroundClass && [view isKindOfClass:backgroundClass]) LGPortHide(bar, kLGTBHidden, view);

    CGRect pill = LGTBPillFrame(bar);
    UIView *host = objc_getAssociatedObject(bar, kLGTBHost);
    if (!host) {
        host = [[UIView alloc] initWithFrame:pill];
        host.userInteractionEnabled = NO;
        [bar insertSubview:host atIndex:0];
        objc_setAssociatedObject(bar, kLGTBHost, host, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(host.frame, pill)) host.frame = pill;

    if (LGInstallGlass(host, @"TabBar", CGRectGetHeight(pill) * 0.5)) {
        LGTBUpdateHighlight(bar, host, pill);
    } else {
        LGTBTeardown(bar);   // glass unavailable: fall back to the stock bar
    }
    objc_setAssociatedObject(bar, kLGTBBusy, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook UITabBar
- (void)didMoveToWindow          { %orig; if (self.window) LGTBStyle(self); }
- (void)layoutSubviews           { %orig; LGTBStyle(self); }
- (void)setSelectedItem:(UITabBarItem *)item { %orig(item); if (self.window) LGTBStyle(self); }
%end

%ctor {
    if (LGPortIsSpringBoard() || !NSClassFromString(@"UITabBar")) return;
    %init;
}
