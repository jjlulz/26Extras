# 26Extras (Theos project)

Build locally: make package  (needs Theos + an iOS SDK; arm64, iOS 12.0 target)
Build on GitHub: push this folder to a repo; Actions builds it, grab the .deb from the run's Artifacts.
Install:    make package install    (set THEOS_DEVICE_IP first)

NOT compiled or tested on a device yet. Verify on-device with the Debug.Dump pref (below).

## Layout
- LGGlass.m           your renderer (patched: TabBar style added, kMaxLiveGlasses 28 -> 16 for A8)
- LGGlass.h           declarations for LGInstallGlass & co
- LGSupport.h/.m      STAND-IN prefs/log/Metal-marker helpers. Replace with yours if you have them.
- LGPortUtil.h        shared helpers
- VolumeHUD.xm        volume + ringer HUD (SBHUDView)
- ControlCenter.xm    CC modules / sliders / expanded panels
- TabBar.xm           floating capsule + selection highlight (runs inside apps)
- Clock.xm            lock-screen time font + date format
- Core.m              starts the optional Metal renderer in SpringBoard

The filter is com.apple.UIKit (SpringBoard + apps); each SpringBoard-only module exits early elsewhere.

## Prefs
Plist: /var/mobile/Library/Preferences/com.26extras.prefs.plist, cached, reloaded on the Darwin
notification com.26extras.prefs/reload. Keys: Enabled, <Module>.Enabled (VolumeHUD, ControlCenter,
TabBar, Clock), Quality, Blur, Rim, Metal.Enabled, Clock.Weight, Clock.DateFormat,
Debug.Log, Debug.Dump.
Set Debug.Log + Debug.Dump to YES once and the logs show each module's view tree; use that to
confirm the iOS 12 class names the hooks assume.

## Metal
Optional. Needs LGKCore.dylib in /Library/PreferenceBundles/26ExtrasPrefs.bundle/LGK/.
Without it everything runs on the stock-blur renderer.
