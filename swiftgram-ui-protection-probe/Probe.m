#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <fcntl.h>
#import <unistd.h>
#import <stdarg.h>

#define SWP_VERSION "1.0"
static NSString *gLogPath = nil;
static NSObject *gLogLock = nil;
static NSString *gLastWindows = nil;
static NSUInteger gSnapshotCount = 0;
static NSUInteger gTouchCount = 0;

static NSString *SWPClass(id object) {
    return object ? NSStringFromClass([object class]) : @"(nil)";
}

static void SWPLog(NSString *format, ...) {
    if (!gLogPath || !gLogLock) return;
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSString *line = [NSString stringWithFormat:@"[SWP] %.3f %@\n",
                      [NSDate date].timeIntervalSince1970, message];
    @synchronized (gLogLock) {
        int fd = open(gLogPath.fileSystemRepresentation, O_CREAT | O_WRONLY | O_APPEND, 0644);
        if (fd >= 0) {
            NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
            if (data.length) (void)write(fd, data.bytes, data.length);
            close(fd);
        }
    }
    NSLog(@"%@", [line stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet]);
}

static NSString *SWPStack(void) {
    NSArray<NSString *> *frames = [NSThread callStackSymbols];
    NSUInteger limit = MIN((NSUInteger)10, frames.count);
    if (limit < 3) return @"no stack";
    return [[frames subarrayWithRange:NSMakeRange(2, limit - 2)] componentsJoinedByString:@" | "];
}

static NSString *SWPWindowLine(UIWindow *window) {
    NSString *presented = SWPClass(window.rootViewController.presentedViewController);
    UIView *hit = [window hitTest:CGPointMake(CGRectGetMidX(window.bounds),
                                             CGRectGetMidY(window.bounds))
                       withEvent:nil];
    return [NSString stringWithFormat:
            @"window=%@ level=%.2f key=%d hidden=%d interaction=%d alpha=%.2f root=%@ modal=%@ hitCenter=%@",
            SWPClass(window), (double)window.windowLevel, window.isKeyWindow,
            window.hidden, window.userInteractionEnabled, (double)window.alpha,
            SWPClass(window.rootViewController), presented, SWPClass(hit)];
}

static NSArray<UIWindow *> *SWPWindows(void) {
    NSMutableArray<UIWindow *> *result = [NSMutableArray array];
    UIApplication *app = UIApplication.sharedApplication;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if (![result containsObject:window]) [result addObject:window];
            }
        }
    }
    if (!result.count) {
        for (UIWindow *window in app.windows) {
            if (![result containsObject:window]) [result addObject:window];
        }
    }
    return result;
}

static void SWPSnapshot(BOOL force) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ SWPSnapshot(force); });
        return;
    }
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (UIWindow *window in SWPWindows()) {
        [lines addObject:SWPWindowLine(window)];
    }
    NSString *current = [lines componentsJoinedByString:@" || "];
    if (force || ![current isEqualToString:gLastWindows] || gSnapshotCount % 10 == 0) {
        SWPLog(@"WINDOWS count=%lu %@", (unsigned long)lines.count, current);
    }
    gLastWindows = [current copy];
    gSnapshotCount++;
}

static void SWPSnapshotSoon(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ SWPSnapshot(YES); });
}

static BOOL SWPSwizzle(Class cls, SEL original, SEL replacement) {
    Method a = class_getInstanceMethod(cls, original);
    Method b = class_getInstanceMethod(cls, replacement);
    if (!a || !b) {
        SWPLog(@"HOOK_MISSING class=%@ method=%@", NSStringFromClass(cls),
               NSStringFromSelector(original));
        return NO;
    }
    method_exchangeImplementations(a, b);
    SWPLog(@"HOOK_OK class=%@ method=%@", NSStringFromClass(cls),
           NSStringFromSelector(original));
    return YES;
}

@interface UIWindow (SwiftgramUIProtectionProbe)
- (void)swp_makeKeyAndVisible;
- (void)swp_setHidden:(BOOL)value;
- (void)swp_setRootViewController:(UIViewController *)controller;
@end

@implementation UIWindow (SwiftgramUIProtectionProbe)
- (void)swp_makeKeyAndVisible {
    SWPLog(@"MAKE_KEY %@ stack=%@", SWPWindowLine(self), SWPStack());
    [self swp_makeKeyAndVisible];
    SWPSnapshotSoon();
}
- (void)swp_setHidden:(BOOL)value {
    SWPLog(@"SET_HIDDEN window=%@ value=%d stack=%@", SWPClass(self), value, SWPStack());
    [self swp_setHidden:value];
    SWPSnapshotSoon();
}
- (void)swp_setRootViewController:(UIViewController *)controller {
    SWPLog(@"SET_ROOT window=%@ new=%@ stack=%@", SWPClass(self), SWPClass(controller),
           SWPStack());
    [self swp_setRootViewController:controller];
    SWPSnapshotSoon();
}
@end

@interface UIViewController (SwiftgramUIProtectionProbe)
- (void)swp_presentViewController:(UIViewController *)controller
                        animated:(BOOL)animated
                      completion:(void (^)(void))completion;
- (void)swp_dismissViewControllerAnimated:(BOOL)animated
                              completion:(void (^)(void))completion;
@end

@implementation UIViewController (SwiftgramUIProtectionProbe)
- (void)swp_presentViewController:(UIViewController *)controller
                        animated:(BOOL)animated
                      completion:(void (^)(void))completion {
    SWPLog(@"PRESENT source=%@ target=%@ animated=%d stack=%@",
           SWPClass(self), SWPClass(controller), animated, SWPStack());
    [self swp_presentViewController:controller animated:animated completion:completion];
    SWPSnapshotSoon();
}
- (void)swp_dismissViewControllerAnimated:(BOOL)animated
                              completion:(void (^)(void))completion {
    SWPLog(@"DISMISS source=%@ animated=%d stack=%@", SWPClass(self), animated, SWPStack());
    [self swp_dismissViewControllerAnimated:animated completion:completion];
    SWPSnapshotSoon();
}
@end

@interface UIApplication (SwiftgramUIProtectionProbe)
- (void)swp_sendEvent:(UIEvent *)event;
@end

@implementation UIApplication (SwiftgramUIProtectionProbe)
- (void)swp_sendEvent:(UIEvent *)event {
    if (event.type == UIEventTypeTouches && gTouchCount < 30) {
        for (UITouch *touch in event.allTouches) {
            if (touch.phase == UITouchPhaseBegan) {
                gTouchCount++;
                SWPLog(@"TOUCH_BEGIN count=%lu window=%@ view=%@",
                       (unsigned long)gTouchCount, SWPClass(touch.window),
                       SWPClass(touch.view));
                SWPSnapshotSoon();
                break;
            }
        }
    }
    [self swp_sendEvent:event];
}
@end

static void SWPImages(void) {
    uint32_t count = _dyld_image_count();
    SWPLog(@"DYLD_TOTAL count=%u", count);
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (!name) continue;
        NSString *base = [[NSString stringWithUTF8String:name] lastPathComponent];
        if ([base containsString:@"Swiftgram"] ||
            [base containsString:@"Lead"] ||
            [base containsString:@"zxPlugins"] ||
            [base containsString:@"blatants"]) {
            SWPLog(@"DYLD_IMAGE %@", base);
        }
    }
}

__attribute__((constructor))
static void SWPInitialize(void) {
    @autoreleasepool {
        gLogLock = [NSObject new];
        NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil error:nil];
        gLogPath = [dir stringByAppendingPathComponent:@"SwiftgramUIProtectionProbe.log"];
        SWPLog(@"START version=%s pid=%d arch=arm64 log=Documents/SwiftgramUIProtectionProbe.log",
               SWP_VERSION, getpid());
        SWPLog(@"FILE_SHARING enabled=%d openInPlace=%d",
               [[NSBundle.mainBundle objectForInfoDictionaryKey:@"UIFileSharingEnabled"] boolValue],
               [[NSBundle.mainBundle objectForInfoDictionaryKey:@"LSSupportsOpeningDocumentsInPlace"] boolValue]);
        SWPImages();
        const char *names[] = {
            "t47jQuP592pPkj8gX9J0fRBg",
            "imRKxiwq3P0ks8mAo9Ab4c2C",
            "zrXzMkOsZhysXnziSTVf0Uk6"
        };
        for (NSUInteger i = 0; i < sizeof(names) / sizeof(names[0]); i++) {
            Class cls = objc_getClass(names[i]);
            SWPLog(@"CANDIDATE_CLASS name=%s present=%d superclass=%@",
                   names[i], cls != Nil, cls ? NSStringFromClass(class_getSuperclass(cls)) : @"?");
        }
        SWPSwizzle(UIWindow.class, @selector(makeKeyAndVisible),
                   @selector(swp_makeKeyAndVisible));
        SWPSwizzle(UIWindow.class, @selector(setHidden:),
                   @selector(swp_setHidden:));
        SWPSwizzle(UIWindow.class, @selector(setRootViewController:),
                   @selector(swp_setRootViewController:));
        SWPSwizzle(UIViewController.class, @selector(presentViewController:animated:completion:),
                   @selector(swp_presentViewController:animated:completion:));
        SWPSwizzle(UIViewController.class, @selector(dismissViewControllerAnimated:completion:),
                   @selector(swp_dismissViewControllerAnimated:completion:));
        SWPSwizzle(UIApplication.class, @selector(sendEvent:),
                   @selector(swp_sendEvent:));
        dispatch_async(dispatch_get_main_queue(), ^{
            SWPLog(@"MAIN_THREAD_READY");
            SWPSnapshot(YES);
            __block NSUInteger ticks = 0;
            [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) {
                SWPSnapshot(NO);
                if (++ticks >= 120) {
                    [timer invalidate];
                    SWPLog(@"TIMER_FINISHED");
                }
            }];
        });
    }
}
