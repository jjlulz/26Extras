// STAND-IN for your own LGSupport (see LGSupport.h).
// Prefs live in /var/mobile/Library/Preferences/com.26extras.prefs.plist and are cached;
// post the Darwin notification "com.26extras.prefs/reload" to refresh after a change.
#import "LGSupport.h"
#import <unistd.h>
#import <stdarg.h>

static NSString *const kPrefsPath   = @"/var/mobile/Library/Preferences/com.26extras.prefs.plist";
static NSString *const kNoMetalPath = @"/var/mobile/26extras-nometal";
static NSString *const kMarkerPath  = @"/var/mobile/26extras-metal-marker";
static NSDictionary *sPrefs;

static void LGPrefsReload(void) {
    sPrefs = [NSDictionary dictionaryWithContentsOfFile:kPrefsPath] ?: @{};
}

static void LGPrefsChanged(CFNotificationCenterRef c, void *o, CFNotificationName n, const void *obj, CFDictionaryRef u) {
    dispatch_async(dispatch_get_main_queue(), ^{ LGPrefsReload(); });
}

static id LGPrefValue(NSString *key) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        LGPrefsReload();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, LGPrefsChanged,
            CFSTR("com.26extras.prefs/reload"), NULL, CFNotificationSuspensionBehaviorCoalesce);
    });
    return sPrefs[key];
}

BOOL LGPrefBool(NSString *key, BOOL fallback) {
    id v = LGPrefValue(key);
    return [v isKindOfClass:NSNumber.class] ? [v boolValue] : fallback;
}

CGFloat LGPrefFloat(NSString *key, CGFloat fallback) {
    id v = LGPrefValue(key);
    return [v isKindOfClass:NSNumber.class] ? (CGFloat)[v doubleValue] : fallback;
}

BOOL LGActive(void) { return LGPrefBool(@"Enabled", YES); }

BOOL LGHostEnabled(NSString *prefix) {
    return LGPrefBool([prefix stringByAppendingString:@".Enabled"], YES);
}

BOOL LGMetalAllowed(void) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm fileExistsAtPath:kNoMetalPath]) return NO;
    // a marker still present at SpringBoard launch means the last Metal start never finished: it crashed
    if ([NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"] &&
        [fm fileExistsAtPath:kMarkerPath]) {
        [fm removeItemAtPath:kMarkerPath error:nil];
        [@"crash" writeToFile:kNoMetalPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
        return NO;
    }
    return YES;
}

void LGMetalMarkerSet(void)   { [@"1" writeToFile:kMarkerPath atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
void LGMetalMarkerClear(void) { [NSFileManager.defaultManager removeItemAtPath:kMarkerPath error:nil]; }

void LGLogImpl(NSString *format, ...) {
    if (!LGPrefBool(@"Debug.Log", NO)) return;
    va_list args; va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSLog(@"[26Extras] %@", message);
}
