// TabBar for iOS 12: floating glass capsule + liquid lens selection.
// The lens is an Objective-C port of LiquidLensView.swift:
//   resting  = 30% white pill
//   touching = the pill morphs into a glass lens (your Metal glass if installed, else stock blur),
//              squashing/stretching with its own acceleration, and follows your finger
//   release  = snaps to the nearest tab and selects it
// A8 notes: the display link only runs while the lens is lifted, and the lens glass is removed
// again when it lowers. No sizeThatFits / hitTest overrides.
#import "LGPortUtil.h"
#import <QuartzCore/QuartzCore.h>

static const void *kLGTBHost      = &kLGTBHost;
static const void *kLGTBHighlight = &kLGTBHighlight;
static const void *kLGTBHidden    = &kLGTBHidden;
static const void *kLGTBBusy      = &kLGTBBusy;
static const void *kLGTBLast      = &kLGTBLast;
static const void *kLGTBTouch     = &kLGTBTouch;
static const void *kLGTBGesture   = &kLGTBGesture;
static const void *kLGTBShiftY    = &kLGTBShiftY;

// how far the whole bar (buttons + capsule) is raised, in points. Pref: TabBar.Lift
static CGFloat LGTBLift(void) {
    return MAX(0.0, MIN(40.0, LGPrefFloat(@"TabBar.Lift", 10.0)));
}

#pragma mark - lens view (port of LiquidLensView.swift)

@class LG26LensView;

@interface LG26WeakTarget : NSObject
- (instancetype)initWithLens:(LG26LensView *)lens;
- (void)tick:(CADisplayLink *)link;
@end

@interface LG26LensView : UIView
@property (nonatomic, readonly) BOOL lifted;
- (void)setLifted:(BOOL)lifted animated:(BOOL)animated completion:(void (^)(BOOL))completion;
- (void)lgTick;
@end

@implementation LG26WeakTarget {
    __weak LG26LensView *_lens;
}
- (instancetype)initWithLens:(LG26LensView *)lens {
    if ((self = [super init])) _lens = lens;
    return self;
}
- (void)tick:(CADisplayLink *)link {
    LG26LensView *lens = _lens;
    if (!lens) { [link invalidate]; return; }
    [lens lgTick];
}
@end

static const CFTimeInterval kLG26AccelWindow = 0.3;
static const CGFloat kLG26AccelCoefficient   = 0.00005;
static const CGFloat kLG26MaxScaleDeviation  = 0.3;

// samples: @[x, y, t]; returns avg(ax) - avg(ay) like the Swift original
static CGFloat LG26Acceleration(NSArray<NSArray<NSNumber *> *> *samples) {
    if (samples.count < 3) return 0.0;
    NSMutableArray<NSArray<NSNumber *> *> *velocities = [NSMutableArray array];
    for (NSUInteger i = 1; i < samples.count; i++) {
        NSArray<NSNumber *> *a = samples[i - 1], *b = samples[i];
        double dt = b[2].doubleValue - a[2].doubleValue;
        if (dt <= 0) continue;
        [velocities addObject:@[@((b[0].doubleValue - a[0].doubleValue) / dt),
                                @((b[1].doubleValue - a[1].doubleValue) / dt),
                                @((a[2].doubleValue + b[2].doubleValue) * 0.5)]];
    }
    if (velocities.count < 2) return 0.0;
    double ax = 0.0, ay = 0.0, n = 0.0;
    for (NSUInteger i = 1; i < velocities.count; i++) {
        NSArray<NSNumber *> *a = velocities[i - 1], *b = velocities[i];
        double dt = b[2].doubleValue - a[2].doubleValue;
        if (dt <= 0) continue;
        ax += (b[0].doubleValue - a[0].doubleValue) / dt;
        ay += (b[1].doubleValue - a[1].doubleValue) / dt;
        n += 1.0;
    }
    return n > 0.0 ? (CGFloat)(ax / n - ay / n) : 0.0;
}

@implementation LG26LensView {
    UIView *_resting;
    UIView *_glassHost;
    CADisplayLink *_link;
    NSMutableArray<NSArray<NSNumber *> *> *_samples;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = NO;
    self.userInteractionEnabled = NO;
    _samples = [NSMutableArray array];
    _resting = [[UIView alloc] initWithFrame:CGRectZero];
    _resting.userInteractionEnabled = NO;
    _resting.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.3];
    [self addSubview:_resting];
    _glassHost = [[UIView alloc] initWithFrame:CGRectZero];
    _glassHost.userInteractionEnabled = NO;
    _glassHost.alpha = 0.0;
    return self;
}

- (void)dealloc { [_link invalidate]; }

- (CGFloat)lgRadius { return MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds)) * 0.5; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _resting.frame = self.bounds;
    _resting.layer.cornerRadius = [self lgRadius];
    if (_glassHost.superview) {
        _glassHost.bounds = CGRectMake(0, 0, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
        _glassHost.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        LGInstallGlass(_glassHost, @"TabBarLens", [self lgRadius]);
    }
}

- (void)setLifted:(BOOL)lifted animated:(BOOL)animated completion:(void (^)(BOOL))completion {
    if (_lifted == lifted) { if (completion) completion(YES); return; }
    _lifted = lifted;
    lifted ? [self liftUp:animated completion:completion] : [self liftDown:animated completion:completion];
}

- (void)liftUp:(BOOL)animated completion:(void (^)(BOOL))completion {
    _glassHost.transform = CGAffineTransformIdentity;
    _glassHost.alpha = 0.0;
    _glassHost.bounds = CGRectMake(0, 0, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    _glassHost.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    [self addSubview:_glassHost];
    if (!LGInstallGlass(_glassHost, @"TabBarLens", [self lgRadius])) {
        // glass unavailable: keep the resting pill, nothing to morph into
        [_glassHost removeFromSuperview];
        if (completion) completion(YES);
        return;
    }
    [self startTracking];
    void (^changes)(void) = ^{ self->_resting.alpha = 0.0; self->_glassHost.alpha = 1.0; };
    if (animated) {
        [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:changes completion:^(BOOL f) { if (completion) completion(f); }];
    } else { changes(); if (completion) completion(YES); }
}

- (void)liftDown:(BOOL)animated completion:(void (^)(BOOL))completion {
    [self stopTracking];
    _resting.alpha = 0.0;
    void (^changes)(void) = ^{ self->_resting.alpha = 1.0; self->_glassHost.alpha = 0.0; };
    void (^done)(BOOL) = ^(BOOL finished) {
        if (finished) {
            LGRemoveGlass(self->_glassHost);
            [self->_glassHost removeFromSuperview];
        }
        if (completion) completion(finished);
    };
    if (animated) {
        [UIView animateWithDuration:0.5 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:changes completion:done];
    } else { changes(); done(YES); }
}

- (void)startTracking {
    [_samples removeAllObjects];
    [_link invalidate];
    _link = [CADisplayLink displayLinkWithTarget:[[LG26WeakTarget alloc] initWithLens:self]
                                        selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)stopTracking {
    [_link invalidate];
    _link = nil;
    [_samples removeAllObjects];
    _glassHost.transform = CGAffineTransformIdentity;
}

- (void)lgTick {
    CFTimeInterval now = CACurrentMediaTime();
    CALayer *layer = self.layer.presentationLayer ?: self.layer;
    CGPoint position = layer.position;
    [_samples addObject:@[@(position.x), @(position.y), @(now)]];
    while (_samples.count && _samples.firstObject[2].doubleValue < now - kLG26AccelWindow)
        [_samples removeObjectAtIndex:0];
    CGFloat scale = LG26Acceleration(_samples) * kLG26AccelCoefficient;
    scale = MAX(-kLG26MaxScaleDeviation, MIN(kLG26MaxScaleDeviation, scale));
    _glassHost.transform = CGAffineTransformMakeScale(1.0 + scale, 1.0 - scale);   // squash / stretch
}

@end

#pragma mark - touch handling (lift, drag between tabs, snap)

static BOOL LGTBAllowed(void);
static NSArray<UIView *> *LGTBButtons(UITabBar *bar);
static CGRect LGTBLensFrame(UITabBar *bar, UIView *button, CGRect pill);

// Select a tab after a drag. A bar owned by a UITabBarController must NEVER have selectedItem set
// directly (UIKit raises "directly modifying a tab bar managed by a tab bar controller"), so those
// go through the controller. Only a standalone bar is selected directly.
static void LGTBSelectIndex(UITabBar *bar, NSUInteger index) {
    UITabBarItem *item = index < bar.items.count ? bar.items[index] : nil;
    if (!item || bar.selectedItem == item) return;

    UITabBarController *controller = nil;
    for (UIResponder *r = bar; r; r = r.nextResponder)
        if ([r isKindOfClass:UITabBarController.class]) { controller = (UITabBarController *)r; break; }
    if (!controller && [bar.delegate isKindOfClass:UITabBarController.class])
        controller = (UITabBarController *)bar.delegate;

    @try {
        if (controller) {
            NSArray<UIViewController *> *controllers = controller.viewControllers;
            if (controllers.count != bar.items.count || index >= controllers.count) return;   // "More" tab etc.
            UIViewController *target = controllers[index];
            id<UITabBarControllerDelegate> delegate = controller.delegate;
            if ([delegate respondsToSelector:@selector(tabBarController:shouldSelectViewController:)] &&
                ![delegate tabBarController:controller shouldSelectViewController:target]) return;
            controller.selectedIndex = index;
            if ([delegate respondsToSelector:@selector(tabBarController:didSelectViewController:)])
                [delegate tabBarController:controller didSelectViewController:target];
            return;
        }
        bar.selectedItem = item;
        id<UITabBarDelegate> delegate = bar.delegate;
        if ([delegate respondsToSelector:@selector(tabBar:didSelectItem:)])
            [delegate tabBar:bar didSelectItem:item];
    } @catch (NSException *exception) {
        LGLog(@"TabBar select failed: %@", exception);
    }
}

@interface LG26TabTouch : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UITabBar *bar;
@property (nonatomic) BOOL active;
- (void)handle:(UILongPressGestureRecognizer *)gesture;
@end

@implementation LG26TabTouch

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b {
    return YES;
}

- (void)moveLens:(LG26LensView *)lens toX:(CGFloat)x pill:(CGRect)pill animated:(BOOL)animated {
    CGFloat half = CGRectGetWidth(lens.bounds) * 0.5;
    CGFloat cx = MAX(CGRectGetMinX(pill) + half, MIN(CGRectGetMaxX(pill) - half, x));
    void (^move)(void) = ^{ lens.center = CGPointMake(cx, lens.center.y); };
    if (animated) {
        [UIView animateWithDuration:0.18 delay:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:move completion:nil];
    } else move();
}

- (void)handle:(UILongPressGestureRecognizer *)gesture {
    UITabBar *bar = self.bar;
    LG26LensView *lens = bar ? objc_getAssociatedObject(bar, kLGTBHighlight) : nil;
    UIView *host = bar ? objc_getAssociatedObject(bar, kLGTBHost) : nil;
    if (!lens || lens.hidden || !host || !LGTBAllowed()) return;
    CGPoint point = [gesture locationInView:bar];
    CGRect pill = host.frame;

    switch (gesture.state) {
        case UIGestureRecognizerStateBegan:
            if (!CGRectContainsPoint(CGRectInset(pill, -6.0, -6.0), point)) return;
            self.active = YES;
            [lens setLifted:YES animated:YES completion:nil];
            [self moveLens:lens toX:point.x pill:pill animated:YES];
            break;
        case UIGestureRecognizerStateChanged:
            if (self.active) [self moveLens:lens toX:point.x pill:pill animated:NO];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: {
            if (!self.active) return;
            self.active = NO;
            NSArray<UIView *> *buttons = LGTBButtons(bar);
            if (!buttons.count) { [lens setLifted:NO animated:YES completion:nil]; return; }
            NSUInteger nearest = 0;
            CGFloat best = CGFLOAT_MAX;
            for (NSUInteger i = 0; i < buttons.count; i++) {
                CGFloat d = fabs(CGRectGetMidX(buttons[i].frame) - point.x);
                if (d < best) { best = d; nearest = i; }
            }
            CGRect target = LGTBLensFrame(bar, buttons[nearest], pill);
            [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3
                                options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                             animations:^{ lens.frame = target; } completion:nil];
            [lens setLifted:NO animated:YES completion:nil];
            // a plain tap is selected by the stock button; only a drag needs us to select it
            __weak UITabBar *weakBar = bar;
            dispatch_async(dispatch_get_main_queue(), ^{
                UITabBar *strong = weakBar;
                if (strong) LGTBSelectIndex(strong, nearest);
            });
            break;
        }
        default: break;
    }
}
@end

#pragma mark - bar styling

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
    CGFloat top = (contentHeight - height) * 0.5 - LGTBLift();
    // fit the capsule to where the stock buttons really are, so icons and labels stay inside it
    NSArray<UIView *> *buttons = LGTBButtons(bar);
    if (buttons.count) {
        CGRect united = CGRectNull;
        for (UIView *button in buttons) united = CGRectUnion(united, button.frame);
        CGFloat y = CGRectGetMinY(united);
        CGFloat h = CGRectGetHeight(united);
        if (h >= 26.0) { top = y; height = h; }
    }
    CGRect rect = CGRectMake((width - pillWidth) * 0.5, top, pillWidth, height);
    return CGRectMake(LGPortPixel(bar, rect.origin.x), LGPortPixel(bar, rect.origin.y),
                      LGPortPixel(bar, rect.size.width), LGPortPixel(bar, rect.size.height));
}

static CGRect LGTBLensFrame(UITabBar *bar, UIView *button, CGRect pill) {
    CGFloat h = CGRectGetHeight(pill) - 6.0;
    CGFloat w = MIN(CGRectGetWidth(button.frame), 94.0);
    CGRect target = CGRectMake(LGPortPixel(bar, CGRectGetMidX(button.frame) - w * 0.5),
                               LGPortPixel(bar, CGRectGetMinY(pill) + 3.0),
                               LGPortPixel(bar, w), LGPortPixel(bar, h));
    CGRect limit = CGRectInset(pill, 1.0, 1.0);
    CGRect clipped = CGRectIntersection(target, limit);
    return CGRectIsNull(clipped) ? target : clipped;
}

// raise the stock buttons. UIKit resets their frames every layout, so remember the y we set
// and only shift again when UIKit has put them back.
static void LGTBRaiseButtons(UITabBar *bar) {
    CGFloat lift = LGTBLift();
    if (lift <= 0.0) return;
    for (UIView *button in LGTBButtons(bar)) {
        NSNumber *applied = objc_getAssociatedObject(button, kLGTBShiftY);
        if (applied && fabs(applied.doubleValue - CGRectGetMinY(button.frame)) < 0.01) continue;
        CGRect frame = button.frame;
        frame.origin.y -= lift;
        button.frame = frame;
        objc_setAssociatedObject(button, kLGTBShiftY, @(CGRectGetMinY(frame)), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void LGTBTeardown(UITabBar *bar) {
    for (UIView *button in LGTBButtons(bar))
        objc_setAssociatedObject(button, kLGTBShiftY, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [bar setNeedsLayout];   // UIKit puts the buttons back where they belong
    UIView *host = objc_getAssociatedObject(bar, kLGTBHost);
    if (host) {
        LGRemoveGlass(host);
        [host removeFromSuperview];
        objc_setAssociatedObject(bar, kLGTBHost, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    LG26LensView *lens = objc_getAssociatedObject(bar, kLGTBHighlight);
    [lens setLifted:NO animated:NO completion:nil];
    [lens removeFromSuperview];
    objc_setAssociatedObject(bar, kLGTBHighlight, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIGestureRecognizer *gesture = objc_getAssociatedObject(bar, kLGTBGesture);
    if (gesture) [bar removeGestureRecognizer:gesture];
    objc_setAssociatedObject(bar, kLGTBGesture, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, kLGTBTouch, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, kLGTBLast, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    LGPortRestore(bar, kLGTBHidden);
}

static void LGTBInstallGesture(UITabBar *bar) {
    if (objc_getAssociatedObject(bar, kLGTBGesture)) return;
    LG26TabTouch *touch = [LG26TabTouch new];
    touch.bar = bar;
    UILongPressGestureRecognizer *gesture =
        [[UILongPressGestureRecognizer alloc] initWithTarget:touch action:@selector(handle:)];
    gesture.minimumPressDuration = 0.0;
    gesture.allowableMovement = CGFLOAT_MAX;   // keep tracking while dragging across tabs
    gesture.cancelsTouchesInView = NO;
    gesture.delaysTouchesBegan = NO;
    gesture.delaysTouchesEnded = NO;
    gesture.delegate = touch;
    [bar addGestureRecognizer:gesture];
    objc_setAssociatedObject(bar, kLGTBTouch, touch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(bar, kLGTBGesture, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LGTBUpdateLens(UITabBar *bar, UIView *host, CGRect pill) {
    LG26LensView *lens = objc_getAssociatedObject(bar, kLGTBHighlight);
    NSUInteger index = bar.selectedItem ? [bar.items indexOfObjectIdenticalTo:bar.selectedItem] : NSNotFound;
    NSArray<UIView *> *buttons = LGTBButtons(bar);
    if (index == NSNotFound || index >= buttons.count) { lens.hidden = YES; return; }

    if (!lens) {
        lens = [[LG26LensView alloc] initWithFrame:CGRectZero];
        [bar insertSubview:lens aboveSubview:host];
        objc_setAssociatedObject(bar, kLGTBHighlight, lens, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    lens.hidden = NO;
    LGTBInstallGesture(bar);

    LG26TabTouch *touch = objc_getAssociatedObject(bar, kLGTBTouch);
    if (touch.active) return;   // finger is driving the lens

    CGRect target = LGTBLensFrame(bar, buttons[index], pill);
    if (CGRectEqualToRect(lens.frame, target)) return;

    NSNumber *last = objc_getAssociatedObject(bar, kLGTBLast);
    objc_setAssociatedObject(bar, kLGTBLast, @(index), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL animate = last && last.unsignedIntegerValue != index && bar.window && !CGRectIsEmpty(lens.frame);
    if (animate) {
        [UIView animateWithDuration:0.30 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0.3
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ lens.frame = target; } completion:nil];
    } else {
        lens.frame = target;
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

    if (bar.clipsToBounds) bar.clipsToBounds = NO;
    if (bar.layer.masksToBounds) bar.layer.masksToBounds = NO;
    LGTBRaiseButtons(bar);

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
        LGTBUpdateLens(bar, host, pill);
    } else {
        LGTBTeardown(bar);   // glass unavailable: fall back to the stock bar
    }
    objc_setAssociatedObject(bar, kLGTBBusy, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook UITabBar
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    if (%orig) return YES;
    if (!LGTBAllowed() || !objc_getAssociatedObject(self, kLGTBHost)) return NO;
    return point.y < 0.0 && point.y >= -LGTBLift() &&
           point.x >= 0.0 && point.x <= CGRectGetWidth(self.bounds);
}
- (void)didMoveToWindow          { %orig; if (self.window) LGTBStyle(self); }
- (void)layoutSubviews           { %orig; LGTBStyle(self); }
- (void)setSelectedItem:(UITabBarItem *)item { %orig(item); if (self.window) LGTBStyle(self); }
%end

%ctor {
    if (LGPortIsSpringBoard() || !NSClassFromString(@"UITabBar")) return;
    %init;
}
