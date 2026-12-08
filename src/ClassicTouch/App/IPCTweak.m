#import "IPCTweak.h"
#import "IPCCommon.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <stdlib.h>
#include <unistd.h>

extern void IPCLibraryLog(NSString *message);
typedef struct __GSEvent *GSEventRef;
extern int GSEventGetType(GSEventRef event);

@interface NSObject (IPCPrivateContext)
- (unsigned)contextIdAtPosition:(CGPoint)point;
@end

static IMP orig_appDidFinish = NULL;
static IMP orig_menuButtonUp = NULL;
static IMP orig_menuButtonHeld = NULL;
static IMP orig_handleEventWithNew = NULL;

static BOOL repl_isLocked(id self, SEL _cmd) { return NO; }
static BOOL repl_isDeviceLocked(id self, SEL _cmd) { return NO; }
static BOOL repl_isDeviceLockedOrBlocked(id self, SEL _cmd) { return NO; }
static void repl_frontLocked(id self, SEL _cmd, BOOL a, BOOL b, BOOL c) { }

static void IPCBoolMsg(id obj, SEL sel, BOOL value) {
    typedef void (*Fn)(id, SEL, BOOL);
    ((Fn)objc_msgSend)(obj, sel, value);
}

static BOOL IPCBoolGet(id obj, SEL sel) {
    typedef BOOL (*Fn)(id, SEL);
    return ((Fn)objc_msgSend)(obj, sel);
}

static IMP IPCReplace(Class cls, SEL sel, IMP imp, IMP *outOld) {
    if (!cls || !sel) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NULL;
    IMP old = method_setImplementation(m, imp);
    if (outOld) *outOld = old;
    return old;
}

static void repl_appDidFinishLaunching(id self, SEL _cmd, id app) {
    if (orig_appDidFinish) ((void (*)(id, SEL, id))orig_appDidFinish)(self, _cmd, app);
    // SpringBoard has finished its own launch. Install ClassicTouch in the
    // same call stack so its window covers the home screen immediately.
    [[IPCTweak shared] installOverlay];
}

static void repl_handleEventWithNew(id self, SEL _cmd, id event, id newEvent) {
    if (IPCDebugEnabled()) {
        int type = event ? GSEventGetType((GSEventRef)event) : -1;
        IPCLibraryLog([NSString stringWithFormat:@"tweak: event type=%d", type]);
        if (event && (type == 0 || type == 1 || type == 2)) {
            unsigned char *rec = (unsigned char *)event + 8;
            NSMutableString *hex = [NSMutableString string];
            int i;
            for (i = 0; i < 0x70; i++) [hex appendFormat:@"%02x", rec[i]];
            IPCLibraryLog([NSString stringWithFormat:@"tweak: raw type=%d %@", type, hex]);
        }
    }
    if (orig_handleEventWithNew) ((void (*)(id, SEL, id, id))orig_handleEventWithNew)(self, _cmd, event, newEvent);
}

static void repl_menuButtonUp(id self, SEL _cmd, id event) {
    if (IPCDebugEnabled())
        IPCLibraryLog([NSString stringWithFormat:@"tweak: menuButtonUp overlay=%d", [[IPCTweak shared] isOverlayInstalled]]);
    IPCTweak *tweak = [IPCTweak shared];
    if ([tweak isOverlayInstalled]) {
        if (![tweak menuHeld]) [tweak hardwareMenuTap];
        [tweak setMenuHeld:NO];
        return;
    }
    if (orig_menuButtonUp) ((void (*)(id, SEL, id))orig_menuButtonUp)(self, _cmd, event);
}

static void repl_menuButtonHeld(id self, SEL _cmd) {
    IPCTweak *tweak = [IPCTweak shared];
    if ([tweak isOverlayInstalled]) {
        [tweak setMenuHeld:YES];
        [tweak hardwareMenuLongPress];
        return;
    }
    if (orig_menuButtonHeld) ((void (*)(id, SEL))orig_menuButtonHeld)(self, _cmd);
}

@implementation IPCTweak

+ (IPCTweak *)shared {
    static IPCTweak *t = nil;
    if (!t) t = [[IPCTweak alloc] init];
    return t;
}

- (id)init {
    self = [super init];
    if (self) {
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(showRequested:)
                                                     name:IPCTweakShowNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(hideRequested:)
                                                     name:IPCTweakHideNotification object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(hideRequested:)
                                                     name:IPCTweakExitNotification object:nil];
    }
    return self;
}

- (void)installHooks {
    if (_hooked) return;
    _hooked = YES;

    Class sb = NSClassFromString(@"SpringBoard");
    if (sb) {
        IPCReplace(sb, @selector(applicationDidFinishLaunching:),
                   (IMP)repl_appDidFinishLaunching, &orig_appDidFinish);
        IPCReplace(sb, @selector(isLocked), (IMP)repl_isLocked, NULL);
        IPCReplace(sb, @selector(menuButtonUp:),
                   (IMP)repl_menuButtonUp, &orig_menuButtonUp);
        IPCReplace(sb, @selector(_menuButtonWasHeld),
                   (IMP)repl_menuButtonHeld, &orig_menuButtonHeld);
    }

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(didBecomeActive:)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];

    Class uiapp = NSClassFromString(@"UIApplication");
    if (uiapp) {
        IPCReplace(uiapp, sel_registerName("handleEvent:withNewEvent:"),
                   (IMP)repl_handleEventWithNew, &orig_handleEventWithNew);
    }

    Class away = NSClassFromString(@"SBAwayController");
    if (away) {
        IPCReplace(away, @selector(isLocked), (IMP)repl_isLocked, NULL);
        IPCReplace(away, @selector(isDeviceLocked), (IMP)repl_isDeviceLocked, NULL);
        IPCReplace(away, @selector(isDeviceLockedOrBlocked), (IMP)repl_isDeviceLockedOrBlocked, NULL);
        IPCReplace(away, @selector(frontLocked:animate:automatically:),
                   (IMP)repl_frontLocked, NULL);
    }

    // If SpringBoard is already up when the dylib loads, the launch hook will
    // not fire again. This short fallback covers that case without delaying
    // the normal boot path.
    [self performSelector:@selector(scheduleOverlay) withObject:nil afterDelay:0.5];
}

- (void)scheduleOverlay {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(installOverlay) object:nil];
    [self performSelector:@selector(installOverlay) withObject:nil afterDelay:0.0];
}

- (NSDictionary *)preferences {
    NSArray *paths = [NSArray arrayWithObjects:
                      @"/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist",
                      @"/Library/Preferences/com.n4vxn.classictouch.plist", nil];
    NSUInteger i;
    for (i = 0; i < [paths count]; i++) {
        NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:[paths objectAtIndex:i]];
        if (d) return d;
    }
    return nil;
}

- (void)installOverlay {
    if (_installed) {
        // A fallback may have installed the window before SpringBoard finished
        // launching. Re-assert it instead of letting the home screen win.
        [self dismissLockScreen];
        [self hideChrome];
        [_overlay makeKeyAndVisible];
        return;
    }
    NSDictionary *prefs = [self preferences];
    if (prefs && [[prefs objectForKey:@"Enabled"] respondsToSelector:@selector(boolValue)] &&
        ![[prefs objectForKey:@"Enabled"] boolValue]) {
        return;
    }

    Class appClass = NSClassFromString(@"UIApplication");
    id app = [appClass performSelector:@selector(sharedApplication)];
    if ([app respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [app setStatusBarHidden:YES animated:NO];

    // Clear the stock chrome and lock screen first so the home screen is never
    // painted between SpringBoard finishing launch and our window appearing.
    [self hideChrome];
    [self dismissLockScreen];

    _overlay = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _overlay.windowLevel = UIWindowLevelStatusBar + 1;
    _overlay.backgroundColor = [UIColor whiteColor];
    _root = [[IPCClassicRootViewController alloc] initWithExitDelegate:self];
    _root.standalone = NO;
    _root.view.frame = _overlay.bounds;
    [_overlay addSubview:_root.view];
    [_overlay makeKeyAndVisible];
    [_root refreshFromAudio];
    _installed = YES;

    @try {
        Class serverClass = NSClassFromString(@"CAWindowServer");
        id server = [serverClass performSelector:@selector(serverIfRunning)];
        NSArray *displays = [server performSelector:@selector(displays)];
        id display = [displays objectAtIndex:0];
        unsigned ctx = [display contextIdAtPosition:CGPointMake(160.0f, 240.0f)];
        IPCLibraryLog([NSString stringWithFormat:@"tweak: display contextIdAtPosition=%u", ctx]);
        unsigned ctx2 = [display contextIdAtPosition:CGPointMake(160.0f, 400.0f)];
        IPCLibraryLog([NSString stringWithFormat:@"tweak: display contextIdAtPosition2=%u", ctx2]);
    } @catch (NSException *e) {
        IPCLibraryLog([NSString stringWithFormat:@"tweak: contextId error %@", [e reason]]);
    }

    [self hideChrome];
    [self dismissLockScreen];
}

- (void)teardownOverlay {
    if (!_installed) return;
    [_root stop];
    [UIView beginAnimations:nil context:NULL];
    _overlay.alpha = 0.0f;
    [UIView commitAnimations];
    [_overlay setHidden:YES];
    [_root release]; _root = nil;
    [_overlay release]; _overlay = nil;
    _installed = NO;

    [self restoreChrome];
    Class appClass = NSClassFromString(@"UIApplication");
    id app = [appClass performSelector:@selector(sharedApplication)];
    if ([app respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [app setStatusBarHidden:NO animated:NO];
}

- (void)hideChrome {
    Class sbc = NSClassFromString(@"SBStatusBarController");
    if (sbc && [sbc respondsToSelector:@selector(sharedStatusBarController)]) {
        id c = [sbc performSelector:@selector(sharedStatusBarController)];
        if ([c respondsToSelector:@selector(cloakStatusBar)])
            _statusBarCloaked = IPCBoolGet(c, @selector(cloakStatusBar));
        if ([c respondsToSelector:@selector(setCloakStatusBar:)])
            IPCBoolMsg(c, @selector(setCloakStatusBar:), YES);
    }

    Class uic = NSClassFromString(@"SBUIController");
    if (uic && [uic respondsToSelector:@selector(sharedInstance)]) {
        id c = [uic performSelector:@selector(sharedInstance)];
        if ([c respondsToSelector:@selector(contentView)]) {
            UIView *v = [c performSelector:@selector(contentView)];
            v.alpha = 0.0f;
        }
    }

    NSArray *names = [NSArray arrayWithObjects:
                      @"SBIconList", @"SBIconListView", @"SBIconScrollView",
                      @"SBIconContentView", @"SBButtonBar", @"SBDockView",
                      @"SBStatusBar", @"SBStatusBarWindow", nil];
    NSArray *windows = [[UIApplication sharedApplication] windows];
    NSUInteger i, j;
    for (i = 0; i < [windows count]; i++) {
        [self hideViewsIn:[windows objectAtIndex:i] names:names depth:0];
    }
    (void)j;
}

- (void)hideViewsIn:(UIView *)view names:(NSArray *)names depth:(NSInteger)depth {
    if (!view || depth > 8) return;
    NSString *cn = NSStringFromClass([view class]);
    if ([names containsObject:cn]) {
        view.hidden = YES;
        view.alpha = 0.0f;
    }
    NSArray *subs = [view subviews];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++)
        [self hideViewsIn:[subs objectAtIndex:i] names:names depth:depth + 1];
}

- (void)restoreChrome {
    Class sbc = NSClassFromString(@"SBStatusBarController");
    if (sbc && [sbc respondsToSelector:@selector(sharedStatusBarController)]) {
        id c = [sbc performSelector:@selector(sharedStatusBarController)];
        if ([c respondsToSelector:@selector(setCloakStatusBar:)])
            IPCBoolMsg(c, @selector(setCloakStatusBar:), _statusBarCloaked);
    }
    Class uic = NSClassFromString(@"SBUIController");
    if (uic && [uic respondsToSelector:@selector(sharedInstance)]) {
        id c = [uic performSelector:@selector(sharedInstance)];
        if ([c respondsToSelector:@selector(contentView)]) {
            UIView *v = [c performSelector:@selector(contentView)];
            v.alpha = 1.0f;
        }
    }
    NSArray *windows = [[UIApplication sharedApplication] windows];
    NSUInteger i;
    for (i = 0; i < [windows count]; i++)
        [self restoreViewsIn:[windows objectAtIndex:i] names:
            [NSArray arrayWithObjects:@"SBIconList", @"SBIconListView", @"SBIconScrollView",
             @"SBIconContentView", @"SBButtonBar", @"SBDockView", @"SBStatusBar", nil] depth:0];
}

- (void)restoreViewsIn:(UIView *)view names:(NSArray *)names depth:(NSInteger)depth {
    if (!view || depth > 8) return;
    if ([names containsObject:NSStringFromClass([view class])]) {
        view.hidden = NO;
        view.alpha = 1.0f;
    }
    NSArray *subs = [view subviews];
    NSUInteger i;
    for (i = 0; i < [subs count]; i++)
        [self restoreViewsIn:[subs objectAtIndex:i] names:names depth:depth + 1];
}

- (void)dismissLockScreen {
    Class away = NSClassFromString(@"SBAwayController");
    if (!away) return;
    id c = nil;
    if ([away respondsToSelector:@selector(sharedAwayController)])
        c = [away performSelector:@selector(sharedAwayController)];
    else if ([away respondsToSelector:@selector(sharedInstance)])
        c = [away performSelector:@selector(sharedInstance)];
    if (c) {
        if ([c respondsToSelector:@selector(awayView)]) {
            UIView *v = [c performSelector:@selector(awayView)];
            v.hidden = YES;
        }
        if ([c respondsToSelector:@selector(dismiss)])
            [c performSelector:@selector(dismiss)];
    }
}

- (BOOL)isOverlayInstalled { return _installed; }
- (BOOL)menuHeld { return _menuHeld; }
- (void)setMenuHeld:(BOOL)held { _menuHeld = held; }

- (void)hardwareMenuTap {
    if (_installed && _root) [_root handleHardwareMenuButton];
}

- (void)hardwareMenuLongPress {
    if (_installed && _root) [_root handleHardwareMenuLongPress];
}

- (void)didBecomeActive:(NSNotification *)n {
    if (!_installed) return;
    // Coming back from sleep must not leave the stock lock screen or chrome
    // on top of the ClassicOS window.
    [self dismissLockScreen];
    [self hideChrome];
    [_overlay makeKeyAndVisible];
}

- (void)showRequested:(NSNotification *)n { [self installOverlay]; }
- (void)hideRequested:(NSNotification *)n { [self teardownOverlay]; }

- (void)classicRootDidRequestExit:(id)controller {
    if (IPCClassicOSMode()) {
        // There is no stock home screen to return to. Persist playback state
        // and let launchd relaunch SpringBoard, which brings ClassicOS back.
        [[NSNotificationCenter defaultCenter] postNotificationName:IPCTweakHideNotification
                                                            object:nil];
        sync();
        exit(0);
    }
    [self teardownOverlay];
}

@end

__attribute__((constructor)) static void IPCTweakLoad(void) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    [[IPCTweak shared] installHooks];
    [pool release];
}
