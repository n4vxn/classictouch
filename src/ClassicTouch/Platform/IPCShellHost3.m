// iPhone OS 3.x shell backend.
//
// Owns IOHIDEventSystem (buttons + digitizer), the main-thread HID bridge and
// the HID backlight/display driver. IPCShellEvent3 coalesces touch samples and
// posts IPCHIDTouchNotification; IPCShellPower3 drives brightness. Do not
// advertise Mach services here that the app does not implement.
#import "IPCShellHost.h"
#import "IPCShellHost6.h"
#import "IPCHIDSystem.h"
#import "IPCCommon.h"
#import <dlfcn.h>
#include <mach/mach.h>
#import <objc/message.h>
#include <unistd.h>
#include <math.h>
#include <pthread.h>
#import <QuartzCore/QuartzCore.h>

extern int reboot2(int howto);

// SpringBoard holds a NoIdleSleepAssertion ("prevent sleep timer fired, taking
// power assertion" in 3.1.3). The shell needs the same while it owns the UI,
// otherwise iOS can suspend it underneath the display blank and the wake
// handler never runs. IOKit's assertion types are strings on this OS.
typedef uint32_t IOPMAssertionID;
typedef uint32_t IOPMAssertionLevel;
extern int IOPMAssertionCreateWithName(CFStringRef type, IOPMAssertionLevel level,
                                       CFStringRef name, IOPMAssertionID *assertionID);
extern int IOPMAssertionRelease(IOPMAssertionID assertionID);
static IOPMAssertionID gShellPowerAssertion = 0;

static pthread_mutex_t gHIDBridgeLock = PTHREAD_MUTEX_INITIALIZER;
static float gHIDBridgeX, gHIDBridgeY;
static int gHIDBridgePhase;
static BOOL gHIDBridgePending;
static CFRunLoopSourceRef gHIDBridgeSource = NULL;

static void IPCHIDMainSourcePerform(void *info) {
    [(id)info performSelector:@selector(deliverPendingHIDTouch)];
}

#pragma mark - Event host

@interface IPCShellEvent3 : NSObject <IPCEventHost, IPCHIDSystemDelegate> {
    id<IPCShellHostDelegate> _delegate;
    NSTimer *_menuTimer;
    NSTimer *_lockTimer;
    BOOL _menuHeld;
    BOOL _lockHeld;
    CGPoint _lastHIDPost;
    BOOL _hidPostValid;
}
@end

@implementation IPCShellEvent3

- (id)init {
    self = [super init];
    if (self) {
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (BOOL)startWithDelegate:(id<IPCShellHostDelegate>)delegate {
    _delegate = delegate;

    // PurpleSystemEventPort is already checked in by UIKit/libGraphicsServices
    // because this app is the com.apple.SpringBoard job and returns YES from
    // +registerForSystemEvents. Calling GSRegisterPurpleNamedPort here aborts
    // the process ("Couldn't register PurpleSystemEventPort"). Do not touch it.

    [self startHIDBridge];

    // On iOS 3-5 SpringBoard is the HID server. Without this the shell gets no
    // touch and no hardware buttons at all.
    if (![[IPCHIDSystem shared] startWithDelegate:self])
        return NO;

    // Every other SpringBoard Mach name (springboard.services, SBUserNotification,
    // watchdogserver, ...) is advertised by the launchd job. Deliberately do not
    // check those in here: a checked-in but silent server makes a client's
    // synchronous MIG call block forever, which is worse than an unknown-service
    // error. Until a real MIG handler exists for a name, it stays out of the job
    // plist so callers fail fast (see SpringBoard-shell.plist).
    return YES;
}

- (void)stop {
    [_menuTimer invalidate];
    [_menuTimer release];
    _menuTimer = nil;
    [_lockTimer invalidate];
    [_lockTimer release];
    _lockTimer = nil;
    [[IPCHIDSystem shared] stop];
}

#pragma mark - Buttons

- (void)hidSystem:(IPCHIDSystem *)system button:(IPCHIDButton)button down:(BOOL)down {
    (void)system;
    // The HID callback runs on its own thread. UIKit, audio and the alert view
    // must be touched on the main thread, so hand the button over first.
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
                          [NSNumber numberWithInt:(int)button], @"button",
                          [NSNumber numberWithBool:down], @"down", nil];
    [self performSelectorOnMainThread:@selector(handleButtonEvent:)
                           withObject:info
                        waitUntilDone:NO];
}

- (void)handleButtonEvent:(NSDictionary *)info {
    IPCHIDButton button = (IPCHIDButton)[[info objectForKey:@"button"] intValue];
    BOOL down = [[info objectForKey:@"down"] boolValue];
    IPCLog([NSString stringWithFormat:@"input: button=%d down=%d",
                   (int)button, (int)down]);

    switch (button) {
    case IPCHIDButtonMenuDown:
        [_menuTimer invalidate];
        [_menuTimer release];
        _menuHeld = NO;
        _menuTimer = [[NSTimer timerWithTimeInterval:2.0
                                              target:self
                                            selector:@selector(menuHeld:)
                                            userInfo:nil
                                             repeats:NO] retain];
        [[NSRunLoop mainRunLoop] addTimer:_menuTimer forMode:NSRunLoopCommonModes];
        break;

    case IPCHIDButtonMenuUp:
        [_menuTimer invalidate];
        [_menuTimer release];
        _menuTimer = nil;
        if (!_menuHeld && _delegate) [_delegate shellMenuButtonTap];
        _menuHeld = NO;
        break;

    case IPCHIDButtonLockDown:
        if (_delegate) [_delegate shellLockButtonDown];
        [_lockTimer invalidate];
        [_lockTimer release];
        _lockHeld = NO;
        _lockTimer = [[NSTimer timerWithTimeInterval:2.5
                                              target:self
                                            selector:@selector(lockHeld:)
                                            userInfo:nil
                                             repeats:NO] retain];
        [[NSRunLoop mainRunLoop] addTimer:_lockTimer forMode:NSRunLoopCommonModes];
        break;

    case IPCHIDButtonLockUp:
        [_lockTimer invalidate];
        [_lockTimer release];
        _lockTimer = nil;
        if (!_lockHeld && _delegate) [_delegate shellLockButton];
        _lockHeld = NO;
        break;

    case IPCHIDButtonVolumeUp:
        // Volume usages arrive for down and up; only act once per press.
        if (down && _delegate) [_delegate shellVolumeChanged:1];
        break;

    case IPCHIDButtonVolumeDown:
        if (down && _delegate) [_delegate shellVolumeChanged:-1];
        break;

    default:
        break;
    }
}

- (void)menuHeld:(NSTimer *)timer {
    (void)timer;
    _menuHeld = YES;
    _menuTimer = nil;
    if (_delegate) [_delegate shellMenuButtonHeld];
}

- (void)lockHeld:(NSTimer *)timer {
    (void)timer;
    _lockHeld = YES;
    _lockTimer = nil;
    if (_delegate) [_delegate shellLockButtonHeld];
}

- (void)startHIDBridge {
    if (gHIDBridgeSource) return;
    CFRunLoopSourceContext ctx;
    memset(&ctx, 0, sizeof(ctx));
    ctx.info = self;
    ctx.perform = IPCHIDMainSourcePerform;
    gHIDBridgeSource = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &ctx);
    if (gHIDBridgeSource)
        CFRunLoopAddSource(CFRunLoopGetMain(), gHIDBridgeSource, kCFRunLoopCommonModes);
}

- (void)pushHIDTouchX:(float)x y:(float)y phase:(int)phase {
    pthread_mutex_lock(&gHIDBridgeLock);
    // Never let a move overwrite an undelivered down or up.
    if (gHIDBridgePending && (gHIDBridgePhase == 0 || gHIDBridgePhase == 1) && phase == 6) {
        pthread_mutex_unlock(&gHIDBridgeLock);
        return;
    }
    gHIDBridgeX = x;
    gHIDBridgeY = y;
    gHIDBridgePhase = phase;
    gHIDBridgePending = YES;
    pthread_mutex_unlock(&gHIDBridgeLock);

    if (gHIDBridgeSource) {
        CFRunLoopSourceSignal(gHIDBridgeSource);
        CFRunLoopWakeUp(CFRunLoopGetMain());
    }
}

- (void)deliverPendingHIDTouch {
    pthread_mutex_lock(&gHIDBridgeLock);
    if (!gHIDBridgePending) {
        pthread_mutex_unlock(&gHIDBridgeLock);
        return;
    }
    float x = gHIDBridgeX;
    float y = gHIDBridgeY;
    int phase = gHIDBridgePhase;
    gHIDBridgePending = NO;
    pthread_mutex_unlock(&gHIDBridgeLock);

    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
                          [NSNumber numberWithFloat:x], @"x",
                          [NSNumber numberWithFloat:y], @"y",
                          [NSNumber numberWithInt:phase], @"phase", nil];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCHIDTouchNotification
                                                        object:nil userInfo:info];
    // Down/up must appear immediately. Moves are throttled to ~30 fps: a fast
    // wheel spin otherwise forces a full Classic canvas redraw per HID sample
    // and the main thread falls behind the finger.
    static CFAbsoluteTime lastMoveFlush = 0.0;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (phase != 6 || (now - lastMoveFlush) >= 0.033) {
        [CATransaction flush];
        if (phase == 6) lastMoveFlush = now;
    }
}

- (void)hidSystem:(IPCHIDSystem *)system digitizerTouches:(NSInteger)count
                x:(float)x y:(float)y phase:(int)phase handInfo:(unsigned int)handInfo {
    (void)system;
    if (count <= 0) return;
    // Only down/up go through UIKit. Moves go straight to the wheel, and are
    // coalesced here on the HID thread so the main thread is never flooded.
    // Touch GSEvents are no longer sent to UIKit: its touch dispatch in the
    // shell defers every touch by one event. The HID bridge drives the wheel.
    if (phase == 0 || phase == 1) {
        if (phase == 0) {
            _lastHIDPost = CGPointMake(x, y);
            _hidPostValid = YES;
        } else {
            _hidPostValid = NO;
        }
        [self pushHIDTouchX:x y:y phase:phase];
    } else if (phase == 6) {
        if (_hidPostValid) {
            CGFloat dx = x - _lastHIDPost.x;
            CGFloat dy = y - _lastHIDPost.y;
            // A couple of pixels is enough to be a real move; the main loop
            // coalesces any that pile up. A large dead-zone made small turns
            // feel dead, especially right after the finger lands.
            if (sqrtf(dx * dx + dy * dy) < 2.0f) return;
        }
        _lastHIDPost = CGPointMake(x, y);
        _hidPostValid = YES;
        [self pushHIDTouchX:x y:y phase:6];
    }
}

@end

#pragma mark - Power/display host

// QuartzCore's CA::WindowServer::IOMFBDisplay::set_enabled: opens the main
// framebuffer and calls IOMobileFramebufferRequestPowerChange(fb, 1) when
// enabling, (fb, 0) when disabling. The PMU backlight can be 0 while the LCD
// bias still lights the panel, so this is the real "display off" control.
typedef kern_return_t (*IPCMFBGetMainFn)(CFTypeRef *display);
typedef kern_return_t (*IPCMFBPowerFn)(CFTypeRef display, uint32_t state);

static IPCMFBGetMainFn gMFBGetMain = NULL;
static IPCMFBPowerFn gMFBPower = NULL;
static BOOL gMFBResolved = NO;

static void IPCResolveMFB(void) {
    if (gMFBResolved) return;
    gMFBResolved = YES;
    void *h = dlopen("/System/Library/PrivateFrameworks/IOMobileFramebuffer.framework/IOMobileFramebuffer",
                     RTLD_LAZY);
    gMFBGetMain = (IPCMFBGetMainFn)dlsym(RTLD_DEFAULT, "IOMobileFramebufferGetMainDisplay");
    gMFBPower = (IPCMFBPowerFn)dlsym(RTLD_DEFAULT, "IOMobileFramebufferRequestPowerChange");
    if (!gMFBGetMain && h)
        gMFBGetMain = (IPCMFBGetMainFn)dlsym(h, "IOMobileFramebufferGetMainDisplay");
    if (!gMFBPower && h)
        gMFBPower = (IPCMFBPowerFn)dlsym(h, "IOMobileFramebufferRequestPowerChange");
}

@interface IPCShellPower3 : NSObject <IPCPowerDisplayDriver> {
    BOOL _screenOn;
    float _savedLevel;
    CFTypeRef _display;
    id _caDisplay;
}
@end

@implementation IPCShellPower3

- (id)init {
    self = [super init];
    if (self) {
        _screenOn = YES;
        _savedLevel = 1.0f;
    }
    return self;
}

- (BOOL)start {
    UIDevice *d = [UIDevice currentDevice];
    if ([d respondsToSelector:@selector(setBatteryMonitoringEnabled:)])
        [d setBatteryMonitoringEnabled:YES];
    // The shell owns standby. If iOS's idle timer is left enabled it can try
    // to lock/sleep the device while the shell is the entire system UI.
    [self setIdleSleepAllowed:NO];
    // A previous session may have left the panel blanked; unblank on launch.
    // Do not use the raw IOMobileFramebuffer power call here: it can block
    // uninterruptibly if the display driver is mid-sleep.
    [self setWindowServerBlanked:NO];
    [self setBacklightLevel:1.0f];
    return YES;
}

- (void)stop {
    if (gShellPowerAssertion) {
        IOPMAssertionRelease(gShellPowerAssertion);
        gShellPowerAssertion = 0;
    }
    if (_display) {
        CFRelease(_display);
        _display = NULL;
    }
    [_caDisplay release];
    _caDisplay = nil;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (void)setIdleSleepAllowed:(BOOL)allowed {
    UIApplication *app = [UIApplication sharedApplication];
    if (allowed) {
        if (gShellPowerAssertion) {
            IOPMAssertionRelease(gShellPowerAssertion);
            gShellPowerAssertion = 0;
            if (IPCDebugEnabled()) IPCLog(@"power: idle sleep allowed");
        }
        if ([app respondsToSelector:@selector(setIdleTimerDisabled:)])
            [app setIdleTimerDisabled:NO];
        return;
    }
    if ([app respondsToSelector:@selector(setIdleTimerDisabled:)])
        [app setIdleTimerDisabled:YES];
    if (!gShellPowerAssertion) {
        int arc = IOPMAssertionCreateWithName(CFSTR("NoIdleSleepAssertion"), 255,
                                              CFSTR("ClassicTouch Shell"),
                                              &gShellPowerAssertion);
        if (IPCDebugEnabled())
            IPCLog([NSString stringWithFormat:@"power: assertion rc=%d id=%u",
                    arc, (unsigned)gShellPowerAssertion]);
    }
}

- (BOOL)requestDisplayPower:(uint32_t)state {
    IPCResolveMFB();
    if (!gMFBGetMain || !gMFBPower) return NO;
    if (!_display) {
        CFTypeRef fb = NULL;
        kern_return_t rc = gMFBGetMain(&fb);
        if (rc != KERN_SUCCESS || !fb) {
            if (IPCDebugEnabled())
                IPCLog([NSString stringWithFormat:@"power: mfb get rc=%d", (int)rc]);
            return NO;
        }
        _display = fb;
    }
    kern_return_t rc = gMFBPower(_display, state);
    if (IPCDebugEnabled())
        IPCLog([NSString stringWithFormat:@"power: display %u rc=%d",
                (unsigned)state, (int)rc]);
    return rc == KERN_SUCCESS;
}

// Stock SpringBoard blanks through the window server display object:
//   [gMainDisplay setBlanked:YES/NO]
// (sub_3FB88 in SpringBoard 3.1.3). CAWindowServerDisplay::setBlanked: is a
// virtual call into the server, which swaps a black frame and drives the
// IOMobileFramebuffer power state.
- (id)windowServerDisplay {
    if (_caDisplay) return _caDisplay;
    Class ws = NSClassFromString(@"CAWindowServer");
    if (!ws) return nil;
    id server = nil;
    if ([ws respondsToSelector:@selector(serverIfRunning)])
        server = ((id (*)(id, SEL))objc_msgSend)(ws, @selector(serverIfRunning));
    if (!server && [ws respondsToSelector:@selector(server)])
        server = ((id (*)(id, SEL))objc_msgSend)(ws, @selector(server));
    if (!server) return nil;
    if (![server respondsToSelector:@selector(displays)]) return nil;
    NSArray *displays = ((id (*)(id, SEL))objc_msgSend)(server, @selector(displays));
    id fallback = nil;
    NSUInteger i;
    for (i = 0; i < [displays count]; i++) {
        id d = [displays objectAtIndex:i];
        NSString *name = nil, *device = nil;
        if ([d respondsToSelector:@selector(name)])
            name = ((id (*)(id, SEL))objc_msgSend)(d, @selector(name));
        if ([d respondsToSelector:@selector(deviceName)])
            device = ((id (*)(id, SEL))objc_msgSend)(d, @selector(deviceName));
        if (!fallback) fallback = d;
        if ([name isEqualToString:@"LCD"] ||
            [device rangeOfString:@"LCD"].location != NSNotFound) {
            fallback = d;
            break;
        }
    }
    if (fallback) _caDisplay = [fallback retain];
    return _caDisplay;
}

- (BOOL)setWindowServerBlanked:(BOOL)blanked {
    id d = [self windowServerDisplay];
    if (!d || ![d respondsToSelector:@selector(setBlanked:)]) {
        IPCLog([NSString stringWithFormat:@"power: ws blank=%d unavailable", (int)blanked]);
        return NO;
    }
    ((void (*)(id, SEL, BOOL))objc_msgSend)(d, @selector(setBlanked:), blanked);
    IPCLog([NSString stringWithFormat:@"power: ws blanked=%d", (int)blanked]);
    return YES;
}

// Stock turns the panel off by fading DisplayBrightnessFactor to 0; the level
// (DisplayBrightness) is kept so wake restores the user's slider position.
- (void)applyFactor:(float)factor fade:(float)seconds {
    [[IPCHIDSystem shared] setDisplayBrightnessFadePeriod:seconds];
    [[IPCHIDSystem shared] setDisplayBrightnessFactorWithFade:
        IPCClamp(factor, 0.0f, 1.0f)];
}

- (void)setBacklightLevel:(float)level {
    float value = IPCClamp(level, 0.0f, 1.0f);
    // Remember the user's chosen level, but never overwrite it with dim/off.
    if (value > 0.05f) _savedLevel = value;
    [[IPCHIDSystem shared] setDisplayBrightness:value];
}

- (void)dim { [[IPCHIDSystem shared] setDisplayBrightness:_savedLevel * 0.20f]; }
- (void)undim { [[IPCHIDSystem shared] setDisplayBrightness:_savedLevel]; }

- (void)screenOff {
    if (!_screenOn) return;
    _screenOn = NO;
    IPCLog(@"power: screenOff begin");
    [self applyFactor:0.0f fade:0.20f];
    // Backlight 0 alone still leaves the 1G panel visibly lit. Stock blanks
    // through [CAWindowServerDisplay setBlanked:]. Do not fall back to the raw
    // IOMobileFramebuffer power call: it can block uninterruptibly.
    [self setWindowServerBlanked:YES];
    IPCLog(@"power: screenOff done");
}

- (void)screenOn {
    _screenOn = YES;
    [self setIdleSleepAllowed:NO];
    // Use only the window-server blank path. The raw framebuffer power call
    // can block uninterruptibly while the display driver is asleep, which
    // leaves the shell unkillable; the NoIdleSleepAssertion keeps the system
    // awake so this unblank can complete.
    IPCLog(@"power: wake unblank begin");
    [self setWindowServerBlanked:NO];
    IPCLog(@"power: wake unblank done");
    [[IPCHIDSystem shared] setDisplayBrightness:_savedLevel];
    [self applyFactor:1.0f fade:0.20f];
}

- (BOOL)isScreenOn { return _screenOn; }

- (void)resetIdleTimer {
    // User activity cancels any pending idle sleep.
    [self setIdleSleepAllowed:NO];
}

- (float)batteryLevel {
    UIDevice *d = [UIDevice currentDevice];
    if ([d respondsToSelector:@selector(batteryLevel)]) return [d batteryLevel];
    return 1.0f;
}

- (BOOL)isCharging {
    UIDevice *d = [UIDevice currentDevice];
    if (![d respondsToSelector:@selector(batteryState)]) return NO;
    NSInteger s = (NSInteger)[d batteryState];
    return s == UIDeviceBatteryStateCharging || s == UIDeviceBatteryStateFull;
}

- (void)reboot {
    sync();
    reboot2(0);
}

- (void)halt {
    sync();
    reboot2((int)0x80000000);
}

@end

#pragma mark - Shell host

@interface IPCShellHost3 : NSObject <IPCShellHost> {
    IPCShellEvent3 *_eventHost;
    IPCShellPower3 *_powerHost;
}
@end

@implementation IPCShellHost3

- (id)init {
    self = [super init];
    if (self) {
        _eventHost = [[IPCShellEvent3 alloc] init];
        _powerHost = [[IPCShellPower3 alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_eventHost release];
    [_powerHost release];
    [super dealloc];
}

- (BOOL)startWithDelegate:(id<IPCShellHostDelegate>)delegate {
    // Event host starts the HID system first; the power host then uses its
    // brightness properties.
    if (![_eventHost startWithDelegate:delegate]) { IPCLog(@"host: event failed"); return NO; }
    IPCLog(@"host: event ok");
    if (![_powerHost start]) { IPCLog(@"host: power failed"); return NO; }
    IPCLog(@"host: power ok");
    return YES;
}

- (void)stop {
    [_eventHost stop];
    [_powerHost stop];
}

- (IPCBackendCapabilities)capabilities {
    // iOS 3.1.3: SpringBoard itself is the HID server, the render server, the
    // display/backlight owner and the IOPMrootDomain sleep client.
    return IPCBackendOwnsHIDServer | IPCBackendOwnsRenderServer |
           IPCBackendOwnsDisplayPower | IPCBackendOwnsSystemSleep |
           IPCBackendHasSpringBoardServicesABI;
}

- (id<IPCEventHost>)eventHost { return _eventHost; }
- (id<IPCPowerDisplayDriver>)powerDisplayDriver { return _powerHost; }

@end

// The factory lives here so the iOS3 backend is selected by default.
@implementation IPCShellHostFactory

+ (BOOL)backboarddPresent {
    // iOS 6 moved HID/display ownership into backboardd. Probe the artifact
    // and the framework rather than trusting a version string.
    if (access("/usr/libexec/backboardd", F_OK) == 0) return YES;
    void *h = dlopen("/System/Library/PrivateFrameworks/BackBoardServices.framework/BackBoardServices",
                     RTLD_LAZY);
    if (h) { dlclose(h); return YES; }
    return NO;
}

+ (id<IPCShellHost>)hostForCurrentDevice {
    NSString *version = [[UIDevice currentDevice] systemVersion];
    NSArray *parts = [version componentsSeparatedByString:@"."];
    NSInteger major = [parts count] ? [[parts objectAtIndex:0] integerValue] : 3;

    // backboardd wins even if the version string is unexpected. The reverse is
    // not true: an older device with a stray BackBoardServices framework must
    // still use the legacy host, so only trust backboardd's binary.
    if (major >= 6 || [self backboarddPresent])
        return [[[IPCShellHost6 alloc] init] autorelease];

    // iOS 3/4/5 share the SpringBoard-owned HID/display model. The legacy
    // backend is the only implemented one; capability bits gate risky calls.
    return [[[IPCShellHost3 alloc] init] autorelease];
}

@end
