#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <dispatch/dispatch.h>
#import <stdint.h>
#import <string.h>
#import <stdatomic.h>

// Version 1.0.1: native feature gates and configuration dictionary. No visual overrides.
static BOOL IsGlassKey(id key) {
    if (![key isKindOfClass:[NSString class]]) return NO;
    return [key isEqualToString:@"ttk_tabbar_liquid_glass_enabled"] ||
           [key isEqualToString:@"ttk_tabbar_liquid_glass_fix"] ||
           [key isEqualToString:@"ttk_tabbar_fold_screen_liquid_glass_enabled"] ||
           [key isEqualToString:@"ttk_tabbar_non_fullscreen_liquid_glass_enabled"];
}

static BOOL IsConfigKey(id key) {
    return [key isKindOfClass:[NSString class]] &&
           [key isEqualToString:@"ttk_tabbar_liquid_glass_config"];
}

static atomic_uint loggedFlags;
static void LogOverride(id key) {
    unsigned bit = IsConfigKey(key) ? 16u :
        [key isEqualToString:@"ttk_tabbar_liquid_glass_fix"] ? 1u :
        [key isEqualToString:@"ttk_tabbar_liquid_glass_enabled"] ? 2u :
        [key isEqualToString:@"ttk_tabbar_fold_screen_liquid_glass_enabled"] ? 4u : 8u;
    if (!(atomic_fetch_or_explicit(&loggedFlags, bit, memory_order_relaxed) & bit))
        NSLog(@"[TokGlass 1.0.1] Override %@", key);
}

static id OverrideConfig(id key, id original) {
    if (!IsConfigKey(key)) return original;
    NSMutableDictionary *config = [original isKindOfClass:[NSDictionary class]]
        ? [original mutableCopy] : [NSMutableDictionary dictionary];
    config[@"ttk_tabbar_liquid_glass_enabled"] = @YES;
    config[@"ttk_tabbar_fold_screen_liquid_glass_enabled"] = @YES;
    config[@"ttk_tabbar_non_fullscreen_liquid_glass_enabled"] = @YES;
    LogOverride(key);
    return config;
}

static const char *Unqualified(const char *t) {
    if (!t) return "";
    while (*t && strchr("rnNoORV", *t)) ++t;
    return t;
}

static BOOL ArgMatches(Method m, unsigned index, BOOL allowInteger) {
    char t[128] = {0};
    method_getArgumentType(m, index, t, sizeof(t));
    const char *p = Unqualified(t);
    return *p == '@' || (allowInteger && *p && strchr("cCsSiIlLqQB", *p));
}

static NSMutableDictionary<NSString *, NSValue *> *installed;
static NSMutableSet<NSString *> *reportedReplacements;
static void Install(Class cls, const char *name, unsigned arity) {
    if (!cls) return;
    SEL sel = sel_registerName(name);
    NSString *token = [NSString stringWithFormat:@"%p/%s", (__bridge void *)cls, name];
    Method m = class_getInstanceMethod(cls, sel);
    if (!m || method_getNumberOfArguments(m) != arity + 2) return;
    char ret[128] = {0};
    method_getReturnType(m, ret, sizeof(ret));
    if (*Unqualified(ret) != '@' || !ArgMatches(m, 2, NO)) return;
    if (arity >= 2 && !ArgMatches(m, 3, NO)) return;
    if (arity == 3 && !ArgMatches(m, 4, YES)) return;
    IMP original = method_getImplementation(m);
    NSValue *previous = installed[token];
    if (previous) {
        if ([previous pointerValue] != (void *)original &&
            ![reportedReplacements containsObject:token]) {
            [reportedReplacements addObject:token];
            NSLog(@"[TokGlass 1.0.1] Hook changed after installation: %s %s", class_getName(cls), name);
        }
        // Diagnose replacement rather than repeatedly wrapping unknown hooks.
        return;
    }
    IMP replacement = NULL;
    if (arity == 1) {
        replacement = imp_implementationWithBlock(^id(id self, id key) {
            if (IsGlassKey(key)) { LogOverride(key); return @YES; }
            return OverrideConfig(key, ((id(*)(id,SEL,id))original)(self,sel,key));
        });
    } else if (arity == 2) {
        replacement = imp_implementationWithBlock(^id(id self, id key, id value) {
            if (IsGlassKey(key)) { LogOverride(key); return @YES; }
            return OverrideConfig(key, ((id(*)(id,SEL,id,id))original)(self,sel,key,value));
        });
    } else if (arity == 3) {
        // Last argument is an integer or object pointer on ARM64; preserve its bits.
        replacement = imp_implementationWithBlock(^id(id self, id key, id value, uintptr_t abType) {
            if (IsGlassKey(key)) { LogOverride(key); return @YES; }
            return OverrideConfig(key, ((id(*)(id,SEL,id,id,uintptr_t))original)(self,sel,key,value,abType));
        });
    }
    if (!replacement) return;
    // Add a local override if inherited; never mutate the superclass method.
    if (!class_addMethod(cls, sel, replacement, method_getTypeEncoding(m)))
        class_replaceMethod(cls, sel, replacement, method_getTypeEncoding(m));
    installed[token] = [NSValue valueWithPointer:(void *)replacement];
    NSLog(@"[TokGlass 1.0.1] Installed %s %s", class_getName(cls), name);
}

static void InstallAll(void) {
    @synchronized ([NSObject class]) {
    if (!installed) installed = [NSMutableDictionary new];
    if (!reportedReplacements) reportedReplacements = [NSMutableSet new];
    Class ab = NSClassFromString(@"AWEABTestManager");
    Class live = NSClassFromString(@"IESLiveSettingsImpl");
    Class targets[] = {ab, ab ? object_getClass(ab) : Nil};
    for (unsigned i = 0; i < 2; i++) {
        Install(targets[i], "reversalValueWithKey:origABValue:", 2);
        Install(targets[i], "getStableValueWithKey:", 1);
    }
    Install(live, "valueForKey:defaultValue:abType:", 3);
    Install(live ? object_getClass(live) : Nil, "valueForKey:defaultValue:abType:", 3);
    }
}

__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        NSString *bundleID = [NSBundle mainBundle].bundleIdentifier;
        NSLog(@"[TokGlass 1.0.1] Loaded; bundle=%@", bundleID);
        if (@available(iOS 26.0, *)) { } else { NSLog(@"[TokGlass 1.0.1] Requires iOS 26+"); return; }
        if (![bundleID isEqualToString:@"com.zhiliaoapp.musically"]) {
            NSLog(@"[TokGlass 1.0.1] Unsupported bundle; skipping hooks");
            return;
        }
        InstallAll();
        dispatch_async(dispatch_get_main_queue(), ^{ InstallAll(); });
        for (NSNumber *delay in @[@1, @2, @5, @10, @20]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay.longLongValue * NSEC_PER_SEC),
                           dispatch_get_main_queue(), ^{ InstallAll(); });
        }
    }
}
