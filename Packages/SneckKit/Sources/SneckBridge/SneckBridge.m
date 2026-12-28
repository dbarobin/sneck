#import "SneckBridge.h"
#import <ApplicationServices/ApplicationServices.h>
#import <dlfcn.h>
#import <objc/message.h>

#define PRIVATE(name) "/System/Library/PrivateFrameworks/" name ".framework/" name

static void *Symbol(const char *path, const char *name) {
    // dlopen returns the same handle for a library that is already loaded.
    void *handle = dlopen(path, RTLD_LAZY);
    return handle ? dlsym(handle, name) : NULL;
}

/// C functions carry no type information to check, so they are only used on the major versions
/// they are known to work on. Callers fall back to a documented route elsewhere.
static BOOL KnownSystem(void) {
    NSInteger major = NSProcessInfo.processInfo.operatingSystemVersion.majorVersion;
    return major >= 14 && major <= 27;
}

/// A method is only called when its argument and return types are the expected ones.
static BOOL Responds(id object, SEL selector, const char *returns, const char *argument) {
    NSMethodSignature *signature = object ? [object methodSignatureForSelector:selector] : nil;
    if (!signature || strcmp(signature.methodReturnType, returns) != 0) return NO;
    if (!argument) return signature.numberOfArguments == 2;
    return signature.numberOfArguments >= 3 && strcmp([signature getArgumentTypeAtIndex:2], argument) == 0;
}

static BOOL GetBool(id object, NSString *name) {
    SEL selector = NSSelectorFromString(name);
    if (!Responds(object, selector, @encode(BOOL), NULL)) return NO;
    return ((BOOL(*)(id, SEL))objc_msgSend)(object, selector);
}

static SNKState State(BOOL on) { return on ? SNKStateOn : SNKStateOff; }

#pragma mark - SkyLight and the Dock

static SNKState CallGetter(const char *path, const char *name) {
    int (*get)(void) = KnownSystem() ? Symbol(path, name) : NULL;
    // Declared as returning Boolean, so only the low byte is meaningful.
    return get ? State((get() & 0xFF) != 0) : SNKStateUnavailable;
}

static BOOL CallSetter(const char *path, const char *name, BOOL on) {
    void (*set)(int) = KnownSystem() ? Symbol(path, name) : NULL;
    if (!set) return NO;
    set(on ? 1 : 0);
    return YES;
}

#define APPLICATION_SERVICES "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"

SNKState SNKDarkModeGet(void) { return CallGetter(PRIVATE("SkyLight"), "SLSGetAppearanceThemeLegacy"); }
BOOL SNKDarkModeSet(BOOL on) { return CallSetter(PRIVATE("SkyLight"), "SLSSetAppearanceThemeLegacy", on); }
SNKState SNKDockAutohideGet(void) { return CallGetter(APPLICATION_SERVICES, "CoreDockGetAutoHideEnabled"); }
BOOL SNKDockAutohideSet(BOOL on) { return CallSetter(APPLICATION_SERVICES, "CoreDockSetAutoHideEnabled", on); }

SNKState SNKMenuBarAutohideGet(void) {
    int (*connection)(void) = KnownSystem() ? Symbol(PRIVATE("SkyLight"), "SLSMainConnectionID") : NULL;
    int32_t (*get)(int, int32_t *) = Symbol(PRIVATE("SkyLight"), "SLSGetMenuBarAutohideEnabled");
    if (!connection || !get) return SNKStateUnavailable;
    int32_t enabled = 0;
    return get(connection(), &enabled) == 0 ? State(enabled != 0) : SNKStateUnavailable;
}

BOOL SNKMenuBarAutohideSet(BOOL on) {
    int (*connection)(void) = KnownSystem() ? Symbol(PRIVATE("SkyLight"), "SLSMainConnectionID") : NULL;
    int32_t (*set)(int, int32_t) = Symbol(PRIVATE("SkyLight"), "SLSSetMenuBarAutohideEnabled");
    return connection && set && set(connection(), on ? 1 : 0) == 0;
}

#pragma mark - CoreBrightness

static id SharedClient(const char *path, NSString *className) {
    static NSMutableDictionary<NSString *, id> *clients;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ clients = [NSMutableDictionary dictionary]; });
    @synchronized(clients) {
        id client = clients[className];
        if (!client && dlopen(path, RTLD_LAZY)) {
            @try { client = [[NSClassFromString(className) alloc] init]; } @catch (NSException *e) { client = nil; }
            if (client) clients[className] = client;
        }
        return client;
    }
}

static id TrueTone(void) { return SharedClient(PRIVATE("CoreBrightness"), @"CBTrueToneClient"); }
static id NightShift(void) { return SharedClient(PRIVATE("CoreBrightness"), @"CBBlueLightClient"); }

static BOOL SetEnabled(id client, BOOL on) {
    SEL selector = NSSelectorFromString(@"setEnabled:");
    if (!Responds(client, selector, @encode(BOOL), @encode(BOOL))) return NO;
    @try {
        return ((BOOL(*)(id, SEL, BOOL))objc_msgSend)(client, selector, on);
    } @catch (NSException *e) { return NO; }
}

SNKState SNKTrueToneGet(void) {
    @try {
        id client = TrueTone();
        if (!GetBool(client, @"supported") || !GetBool(client, @"available")) return SNKStateUnavailable;
        return State(GetBool(client, @"enabled"));
    } @catch (NSException *e) { return SNKStateUnavailable; }
}

BOOL SNKTrueToneSet(BOOL on) { return SetEnabled(TrueTone(), on); }

typedef struct {
    BOOL active;
    BOOL enabled;
    BOOL sunSchedulePermitted;
    int mode;
    struct { struct { int hour, minute; } from, to; } schedule;
    unsigned long long disableFlags;
    BOOL available;
} NightShiftStatus;

SNKState SNKNightShiftGet(void) {
    @try {
        id client = NightShift();
        SEL selector = NSSelectorFromString(@"getBlueLightStatus:");
        NSMethodSignature *signature = client ? [client methodSignatureForSelector:selector] : nil;
        if (signature.numberOfArguments != 3) return SNKStateUnavailable;
        // The method fills in a struct, so its layout must match ours exactly.
        const char *argument = [signature getArgumentTypeAtIndex:2];
        NSUInteger size = 0;
        if (argument[0] != '^' || argument[1] != '{') return SNKStateUnavailable;
        NSGetSizeAndAlignment(argument + 1, &size, NULL);
        if (size != sizeof(NightShiftStatus)) return SNKStateUnavailable;
        Class class = [client class];
        SEL supported = NSSelectorFromString(@"supportsBlueLightReduction");
        if ([class respondsToSelector:supported] && !((BOOL(*)(id, SEL))objc_msgSend)(class, supported)) {
            return SNKStateUnavailable;
        }
        NightShiftStatus status = {0};
        if (!((BOOL(*)(id, SEL, void *))objc_msgSend)(client, selector, &status)) return SNKStateUnavailable;
        return State(status.enabled);
    } @catch (NSException *e) { return SNKStateUnavailable; }
}

BOOL SNKNightShiftSet(BOOL on) { return SetEnabled(NightShift(), on); }

void SNKNightShiftObserve(void (^handler)(void)) {
    @try {
        id client = NightShift();
        SEL selector = NSSelectorFromString(@"setStatusNotificationBlock:");
        if (!Responds(client, selector, @encode(void), "@?")) return;
        void (^block)(void *) = ^(void *status) { handler(); };
        ((void (*)(id, SEL, id))objc_msgSend)(client, selector, block);
    } @catch (NSException *e) {}
}

#pragma mark - Scrolling and session

BOOL SNKNaturalScrollingSet(BOOL on) {
    return CallSetter(PRIVATE("PreferencePanesSupport"), "setSwipeScrollDirection", on);
}

BOOL SNKLockScreen(void) {
    int (*lock)(void) = KnownSystem() ? Symbol(PRIVATE("login"), "SACLockScreenImmediate") : NULL;
    return lock && lock() == 0;
}

#pragma mark - Charge limit

static id ChargeClient(void) {
    static id client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!dlopen(PRIVATE("PowerUI"), RTLD_LAZY)) return;
        @try {
            id allocated = [NSClassFromString(@"PowerUISmartChargeClient") alloc];
            SEL init = NSSelectorFromString(@"initWithClientName:");
            if (Responds(allocated, init, "@", "@")) {
                client = ((id(*)(id, SEL, id))objc_msgSend)(allocated, init, @"io.github.dbarobin.sneck");
            }
        } @catch (NSException *e) {}
    });
    return client;
}

static const char *const kErrorPointer = "^@";

static BOOL ChargeCommand(NSString *name) {
    SEL selector = NSSelectorFromString(name);
    id client = ChargeClient();
    if (!Responds(client, selector, @encode(BOOL), kErrorPointer)) return NO;
    NSError *error = nil;
    return ((BOOL(*)(id, SEL, NSError **))objc_msgSend)(client, selector, &error) && !error;
}

BOOL SNKChargeLimitSupported(void) {
    @try { return GetBool(ChargeClient(), @"isMCLSupported"); } @catch (NSException *e) { return NO; }
}

NSArray<NSNumber *> *SNKChargeLimitChoices(void) {
    @try {
        id client = ChargeClient();
        SEL selector = NSSelectorFromString(@"availableChargeLimitsWithError:");
        if (!Responds(client, selector, "@", kErrorPointer)) return @[];
        NSError *error = nil;
        id limits = ((id(*)(id, SEL, NSError **))objc_msgSend)(client, selector, &error);
        if (error || ![limits isKindOfClass:NSArray.class]) return @[];
        NSPredicate *numbers = [NSPredicate predicateWithBlock:^BOOL(id value, NSDictionary *bindings) {
            return [value isKindOfClass:NSNumber.class];
        }];
        return [limits filteredArrayUsingPredicate:numbers];
    } @catch (NSException *e) { return @[]; }
}

NSInteger SNKChargeLimitGet(void) {
    @try {
        id client = ChargeClient();
        SEL enabled = NSSelectorFromString(@"isMCLCurrentlyEnabled:");
        SEL limit = NSSelectorFromString(@"getMCLLimitWithError:");
        if (!Responds(client, enabled, @encode(unsigned long long), kErrorPointer)) return -1;
        if (!Responds(client, limit, @encode(unsigned char), kErrorPointer)) return -1;
        NSError *error = nil;
        // 1 means enabled. Other values mean off or temporarily suspended.
        unsigned long long state = ((unsigned long long (*)(id, SEL, NSError **))objc_msgSend)(client, enabled, &error);
        if (error) return -1;
        if (state != 1) return 0;
        unsigned char percent = ((unsigned char (*)(id, SEL, NSError **))objc_msgSend)(client, limit, &error);
        if (error) return -1;
        return percent >= 100 ? 0 : percent;
    } @catch (NSException *e) { return -1; }
}

BOOL SNKChargeLimitSet(NSInteger percent) {
    @try {
        if (percent <= 0 || percent >= 100) return ChargeCommand(@"disableMCL:");
        if (![SNKChargeLimitChoices() containsObject:@(percent)]) return NO;
        id client = ChargeClient();
        SEL selector = NSSelectorFromString(@"setMCLLimit:error:");
        if (!Responds(client, selector, @encode(BOOL), @encode(unsigned char))) return NO;
        NSError *error = nil;
        BOOL set = ((BOOL(*)(id, SEL, unsigned char, NSError **))objc_msgSend)(client, selector, (unsigned char)percent, &error);
        return set && !error && ChargeCommand(@"enableMCL:");
    } @catch (NSException *e) { return NO; }
}

#pragma mark - Permission

BOOL SNKTrustedForAllApps(void) {
    // Both constants are new in 27.3; looking them up keeps older SDKs and systems working.
    const char *path = APPLICATION_SERVICES;
    CFStringRef *key = Symbol(path, "kAXTrustedCheckOptionTargetBundleIdentifier");
    CFStringRef *all = Symbol(path, "kAXTrustedCheckTargetAllApplications");
    if (!key || !all) return AXIsProcessTrusted();
    NSDictionary *options = @{(__bridge NSString *)*key : (__bridge NSString *)*all};
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}
