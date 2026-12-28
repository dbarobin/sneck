// Private macOS interfaces, looked up at run time.
//
// Nothing here is linked: a framework, class or function that is gone, or a method whose
// signature has changed, makes the call report "unavailable" instead of crashing.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// On, off, or not available on this Mac.
typedef NS_CLOSED_ENUM(NSInteger, SNKState) {
    SNKStateUnavailable = -1,
    SNKStateOff = 0,
    SNKStateOn = 1,
};

// Appearance (SkyLight)
SNKState SNKDarkModeGet(void);
BOOL SNKDarkModeSet(BOOL on);
SNKState SNKMenuBarAutohideGet(void);
BOOL SNKMenuBarAutohideSet(BOOL on);

// Dock (ApplicationServices)
SNKState SNKDockAutohideGet(void);
BOOL SNKDockAutohideSet(BOOL on);

// Displays (CoreBrightness)
SNKState SNKTrueToneGet(void);
BOOL SNKTrueToneSet(BOOL on);
SNKState SNKNightShiftGet(void);
BOOL SNKNightShiftSet(BOOL on);
void SNKNightShiftObserve(void (^NS_SWIFT_SENDABLE handler)(void));

// Scroll direction (PreferencePanesSupport)
BOOL SNKNaturalScrollingSet(BOOL on);

// Session (login)
BOOL SNKLockScreen(void);

// macOS's own charge limit (PowerUI, macOS 26.4+, Apple silicon). These calls block.
BOOL SNKChargeLimitSupported(void);
NSArray<NSNumber *> *SNKChargeLimitChoices(void);
/// The active limit, 0 when there is none, -1 when it cannot be read.
NSInteger SNKChargeLimitGet(void);
/// 0 or 100 turns the limit off.
BOOL SNKChargeLimitSet(NSInteger percent);

/// Whether the app may control all apps. macOS 27.3 can also grant access to chosen apps only,
/// which `AXIsProcessTrusted` reports as trusted although event taps then receive nothing.
BOOL SNKTrustedForAllApps(void);

NS_ASSUME_NONNULL_END
