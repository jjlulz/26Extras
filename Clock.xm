// Lock screen clock for iOS 12 (SBFLockScreenDateView).
// What is ported: heavier time font (your variable font if installed, else SF at a chosen
// weight) and the "EEE MMM d" date format.
// What is NOT ported: the glass-through-the-digits effect. It needs a mask published to backboardd
// (iOS 14+ render server internals), which your iOS 12 renderer deliberately never touches.
// Also dropped: the notification-list shifting and per-frame obstacle tracking (A8 cost).
#import "LGPortUtil.h"
#import <CoreText/CoreText.h>
#include <ctype.h>

@interface SBFLockScreenDateView : UIView
@end
@interface SBFLockScreenDateSubtitleDateView : UIView
@end

static NSString *const kLGClockFontPath =
    @"/Library/PreferenceBundles/26ExtrasPrefs.bundle/SFAdaptiveSoftNumeric-VF.otf";
static const void *kLGClockApplying = &kLGClockApplying;

static NSString *LGClockCustomFontName(void) {
    static NSString *name;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *data = [NSData dataWithContentsOfFile:kLGClockFontPath];
        if (!data.length) return;
        CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
        CGFontRef font = provider ? CGFontCreateWithDataProvider(provider) : NULL;
        if (provider) CGDataProviderRelease(provider);
        if (!font) return;
        name = CFBridgingRelease(CGFontCopyPostScriptName(font));
        CFErrorRef error = NULL;
        if (!CTFontManagerRegisterGraphicsFont(font, &error) && error &&
            CFErrorGetCode(error) != kCTFontManagerErrorAlreadyRegistered)
            name = nil;
        if (error) CFRelease(error);
        CGFontRelease(font);
    });
    return name;
}

static UIFont *LGClockFont(CGFloat size) {
    NSString *custom = LGClockCustomFontName();
    UIFont *font = custom ? [UIFont fontWithName:custom size:size] : nil;
    return font ?: [UIFont systemFontOfSize:size weight:LGPrefFloat(@"Clock.Weight", UIFontWeightSemibold)];
}

static BOOL LGClockLooksLikeTime(NSString *text) {
    if (text.length < 3 || text.length > 8) return NO;
    if ([text rangeOfString:@":"].location == NSNotFound) return NO;
    return isdigit([text characterAtIndex:0]);
}

static BOOL LGClockInSubtitle(UIView *view) {
    return LGPortHasAncestorNamed(view, @"SBFLockScreenDateSubtitleDateView");
}

static NSString *LGClockDateString(void) {
    static NSDateFormatter *formatter;
    if (!formatter) formatter = [NSDateFormatter new];
    formatter.locale = NSLocale.autoupdatingCurrentLocale;
    formatter.timeZone = NSTimeZone.localTimeZone;
    formatter.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEE MMM d" options:0 locale:formatter.locale];
    NSString *text = [formatter stringFromDate:NSDate.date] ?: @"";
    return [text stringByReplacingOccurrencesOfString:@"," withString:@""];
}

static void LGClockApplyLabel(UILabel *label) {
    if ([objc_getAssociatedObject(label, kLGClockApplying) boolValue]) return;
    objc_setAssociatedObject(label, kLGClockApplying, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (LGClockInSubtitle(label)) {
        if (LGPrefBool(@"Clock.DateFormat", YES)) {
            NSString *desired = LGClockDateString();
            if (label.text.length && ![label.text isEqualToString:desired]) label.text = desired;
        }
    } else {
        NSString *text = label.text.length ? label.text : label.attributedText.string;
        if (LGClockLooksLikeTime(text)) {
            CGFloat size = label.font.pointSize;
            UIFont *desired = LGClockFont(size);
            if (desired && ![label.font.fontName isEqualToString:desired.fontName]) {
                if (label.attributedText.length) {
                    NSMutableAttributedString *attributed = [label.attributedText mutableCopy];
                    [attributed addAttribute:NSFontAttributeName value:desired
                                       range:NSMakeRange(0, attributed.length)];
                    label.attributedText = attributed;
                } else {
                    label.font = desired;
                }
            }
        }
    }
    objc_setAssociatedObject(label, kLGClockApplying, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void LGClockWalk(UIView *root, NSUInteger depth) {
    if ([root isKindOfClass:UILabel.class]) LGClockApplyLabel((UILabel *)root);
    if (depth > 5) return;
    for (UIView *child in root.subviews) LGClockWalk(child, depth + 1);
}

static void LGClockApply(UIView *host) {
    if (!LGActive() || !LGHostEnabled(@"Clock")) return;
    if (LGPrefBool(@"Debug.Dump", NO)) LGDumpOnce(host, @"Clock12");
    LGClockWalk(host, 0);
}

%group LGClock12
%hook SBFLockScreenDateView
- (void)didMoveToWindow { %orig; if (self.window) LGClockApply((UIView *)self); }
- (void)layoutSubviews  { %orig; LGClockApply((UIView *)self); }
%end

%hook SBFLockScreenDateSubtitleDateView
- (void)layoutSubviews  { %orig; LGClockApply((UIView *)self); }
%end
%end

%ctor {
    if (!LGPortIsSpringBoard() || !NSClassFromString(@"SBFLockScreenDateView")) return;
    %init(LGClock12);
}
