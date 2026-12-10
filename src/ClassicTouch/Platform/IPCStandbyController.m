#import "IPCStandbyController.h"
#import "IPCSettings.h"
#import "IPCCommon.h"
#import <QuartzCore/QuartzCore.h>

NSString *const IPCStandbyDidBlankNotification = @"IPCStandbyDidBlankNotification";
NSString *const IPCStandbyDidWakeNotification = @"IPCStandbyDidWakeNotification";

// Blank the panel a few seconds after dimming, like stock iOS.
static const NSTimeInterval kIPCBlankDelay = 8.0;
// Do not rebuild the timer on every HID sample; once a second is plenty.
static const NSTimeInterval kIPCIdleRefreshInterval = 1.0;

@implementation IPCStandbyController

- (id)initWithPowerDriver:(id<IPCPowerDisplayDriver>)power {
    self = [super init];
    if (self) {
        _power = power;
        _screenOn = YES;
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (void)start {
    _screenOn = YES;
    _dimmed = NO;
    _lastActivity = CFAbsoluteTimeGetCurrent();
    [self reloadSettings];
}

- (void)stop {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    [self hideCover];
    [_cover release];
    _cover = nil;
}

- (BOOL)isScreenOn { return _screenOn; }

- (BOOL)noteUserActivity {
    if (!_screenOn) {
        [self wake];
        return YES;
    }
    if (_dimmed) {
        [_power undim];
        _dimmed = NO;
    }
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastActivity >= kIPCIdleRefreshInterval) {
        _lastActivity = now;
        [self restartIdleTimer];
    }
    return NO;
}

- (void)toggle {
    if (_screenOn) [self blank];
    else [self wake];
}

- (void)reloadSettings {
    [self restartIdleTimer];
}

- (void)restartIdleTimer {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;

    if (_dimmed) {
        [_power undim];
        _dimmed = NO;
    }

    NSInteger seconds = [[IPCSettings shared] standbySeconds];
    if (seconds <= 0 || !_screenOn) return;

    _idleTimer = [[NSTimer timerWithTimeInterval:(NSTimeInterval)seconds
                                           target:self
                                         selector:@selector(idleExpired:)
                                         userInfo:nil
                                          repeats:NO] retain];
    [[NSRunLoop mainRunLoop] addTimer:_idleTimer forMode:NSRunLoopCommonModes];
}

- (void)idleExpired:(NSTimer *)timer {
    (void)timer;
    _idleTimer = nil;
    if (!_screenOn) return;

    IPCLog(@"standby: dim");
    [_power dim];
    _dimmed = YES;

    _offTimer = [[NSTimer timerWithTimeInterval:kIPCBlankDelay
                                          target:self
                                        selector:@selector(offTimerFired:)
                                        userInfo:nil
                                         repeats:NO] retain];
    [[NSRunLoop mainRunLoop] addTimer:_offTimer forMode:NSRunLoopCommonModes];
}

- (void)offTimerFired:(NSTimer *)timer {
    (void)timer;
    _offTimer = nil;
    [self blank];
}

- (void)blank {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    _dimmed = NO;

    if (!_screenOn) return;
    _screenOn = NO;
    IPCLog(@"standby: blank begin");
    [self showCover];
    IPCLog(@"standby: cover shown");
    [_power screenOff];
    IPCLog(@"standby: power off done");
    // Observers stop the UI tick, artwork animation and idle-sleep gating.
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCStandbyDidBlankNotification
                                                        object:self];
}

- (void)wake {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    _dimmed = NO;

    IPCLog(@"standby: wake begin");
    [self hideCover];
    _screenOn = YES;
    [_power screenOn];
    [_power undim];
    IPCLog(@"standby: wake display done");

    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    [window setNeedsDisplay];
    [window.layer displayIfNeeded];
    [CATransaction flush];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCStandbyDidWakeNotification
                                                        object:self];

    // Give the window server one more pass after the display power state has
    // settled, so a blanked framebuffer is guaranteed to present a frame.
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(ensureScreenOn)
                                               object:nil];
    [self performSelector:@selector(ensureScreenOn) withObject:nil afterDelay:0.25];

    _lastActivity = CFAbsoluteTimeGetCurrent();
    [self restartIdleTimer];
}

- (void)ensureScreenOn {
    if (!_screenOn) return;
    [_power screenOn];
    [_power undim];
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    [window setNeedsDisplay];
    [window.layer displayIfNeeded];
    [CATransaction flush];
}

#pragma mark - Black cover

- (void)showCover {
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    if (!window) return;

    if (!_cover) {
        _cover = [[UIView alloc] initWithFrame:window.bounds];
        _cover.backgroundColor = [UIColor blackColor];
        _cover.opaque = YES;
        _cover.userInteractionEnabled = NO;
        _cover.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                  UIViewAutoresizingFlexibleHeight;
    }
    _cover.frame = window.bounds;
    [window addSubview:_cover];
    [window bringSubviewToFront:_cover];
    _cover.hidden = NO;
    [CATransaction flush];
}

- (void)hideCover {
    if (_cover) [_cover removeFromSuperview];
}

@end
