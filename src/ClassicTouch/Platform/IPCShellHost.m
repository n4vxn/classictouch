#import "IPCShellHost.h"
#import "IPCAudioController.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import "IPCSettings.h"
#import "IPCShellRecovery.h"
#import "IPCMediaLibrary.h"
#import <QuartzCore/QuartzCore.h>

@implementation IPCShellRuntime

+ (IPCShellRuntime *)shared {
    static IPCShellRuntime *runtime = nil;
    if (!runtime) runtime = [[IPCShellRuntime alloc] init];
    return runtime;
}

- (BOOL)isShellMode {
    NSArray *args = [[NSProcessInfo processInfo] arguments];
    return [args containsObject:@"--shell"];
}

- (BOOL)startWithRoot:(id)root {
    if (_running) return YES;
    _root = root;
    _host = [[IPCShellHostFactory hostForCurrentDevice] retain];
    if (!_host) return NO;
    if (![_host startWithDelegate:self]) {
        [_host release];
        _host = nil;
        return NO;
    }
    _running = YES;
    _screenOn = YES;
    _dimmed = NO;
    [self reloadStandby];
    return YES;
}

- (void)stop {
    [self hideStandbyOverlay];
    [_standbyOverlay release];
    _standbyOverlay = nil;
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    [_host stop];
    [_host release];
    _host = nil;
    _root = nil;
    _running = NO;
}

- (id<IPCEventHost>)eventHost { return [_host eventHost]; }
- (id<IPCPowerDisplayDriver>)powerDisplayDriver { return [_host powerDisplayDriver]; }

- (void)menuButtonTap {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastMenuTap < 0.15) return;   // HID and GSEvent can both fire
    _lastMenuTap = now;
    if ([self noteUserActivity]) return;     // the press only woke the screen
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuButton)])
        [_root performSelector:@selector(handleHardwareMenuButton)];
}

- (void)menuButtonHeld {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastMenuHold < 0.50) return;
    _lastMenuHold = now;
    if ([self noteUserActivity]) return;
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuLongPress)])
        [_root performSelector:@selector(handleHardwareMenuLongPress)];
}

- (void)lockButton {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastLockToggle < 0.20) return;  // debounce duplicate paths
    _lastLockToggle = now;
    if (_screenOn) [self standbyNow];
    else [self wakeScreen];
}

- (void)lockButtonHeld {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastLockHold < 0.50) return;
    _lastLockHold = now;
    // A hold while asleep should just wake the device; do not show the menu.
    if (!_screenOn) { [self wakeScreen]; return; }
    // Stock SpringBoard shows a power slider after a 2.5 s hold. Do not halt
    // immediately; confirm first.
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"Power"
                                                    message:nil
                                                   delegate:self
                                          cancelButtonTitle:@"Cancel"
                                          otherButtonTitles:@"Power Off", @"Reboot", nil];
    [alert show];
    [alert release];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex {
    (void)alertView;
    if (buttonIndex == 1) [IPCShellRecovery requestPowerOff];
    else if (buttonIndex == 2) [IPCShellRecovery requestReboot];
}

- (void)volumeChanged:(NSInteger)direction {
    if (_screenOn) [self noteUserActivity];
    IPCAudioController *audio = [IPCAudioController shared];
    float old = [audio volume];
    float value = IPCClamp(old + direction * 0.05f, 0.0f, 1.0f);
    if (value == old) {
        [[IPCFeedback shared] playBoundaryBump];
    } else {
        [audio setVolume:value];
    }
}

#pragma mark - Standby

- (BOOL)isScreenOn { return _screenOn; }

- (BOOL)noteUserActivity {
    if (!_running) return NO;
    if (!_screenOn) {
        [self wakeScreen];
        return YES;
    }
    if (_dimmed) {
        id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
        [power undim];
        _dimmed = NO;
    }
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastActivity >= 1.0) {
        _lastActivity = now;
        [self restartIdleTimer];
    }
    return NO;
}

- (void)reloadStandby {
    if (!_running) return;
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
        [[self powerDisplayDriver] undim];
        _dimmed = NO;
    }
    NSInteger seconds = [[IPCSettings shared] standbySeconds];
    if (seconds <= 0 || !_running || !_screenOn) return;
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
    if (!_running || !_screenOn) return;
    if (IPCDebugEnabled()) IPCLibraryLog(@"standby: idle dim");
    [[self powerDisplayDriver] dim];
    _dimmed = YES;
    // Blank the display a few seconds after dimming, like stock iOS.
    _offTimer = [[NSTimer timerWithTimeInterval:8.0
                                         target:self
                                       selector:@selector(standbyTimerFired:)
                                       userInfo:nil
                                        repeats:NO] retain];
    [[NSRunLoop mainRunLoop] addTimer:_offTimer forMode:NSRunLoopCommonModes];
}

- (void)standbyTimerFired:(NSTimer *)timer {
    (void)timer;
    _offTimer = nil;
    [self standbyNow];
}

- (void)showStandbyOverlay {
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    if (!window) return;
    if (!_standbyOverlay) {
        _standbyOverlay = [[UIView alloc] initWithFrame:window.bounds];
        _standbyOverlay.backgroundColor = [UIColor blackColor];
        _standbyOverlay.opaque = YES;
        _standbyOverlay.userInteractionEnabled = NO;
        _standbyOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                           UIViewAutoresizingFlexibleHeight;
    }
    _standbyOverlay.frame = window.bounds;
    [window addSubview:_standbyOverlay];
    [window bringSubviewToFront:_standbyOverlay];
    _standbyOverlay.hidden = NO;
    [CATransaction flush];
}

- (void)hideStandbyOverlay {
    if (_standbyOverlay)
        [_standbyOverlay removeFromSuperview];
}

- (void)standbyNow {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    _dimmed = NO;
    if (!_screenOn) return;
    _screenOn = NO;
    if (IPCDebugEnabled()) IPCLibraryLog(@"standby: screen blank");
    // The 1G panel can clamp a pure brightness-0 request while the device is
    // awake, so cover the window with black as well as dropping the backlight.
    [self showStandbyOverlay];
    [[self powerDisplayDriver] screenOff];
}

- (void)wakeScreen {
    [_idleTimer invalidate];
    [_idleTimer release];
    _idleTimer = nil;
    [_offTimer invalidate];
    [_offTimer release];
    _offTimer = nil;
    _dimmed = NO;
    if (IPCDebugEnabled()) IPCLibraryLog(@"standby: wake");
    [self hideStandbyOverlay];
    _screenOn = YES;
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    [power screenOn];
    [power undim];
    _lastActivity = CFAbsoluteTimeGetCurrent();
    [self restartIdleTimer];
}

- (void)shellMenuButtonTap { [self menuButtonTap]; }
- (void)shellMenuButtonHeld { [self menuButtonHeld]; }
- (void)shellLockButton { [self lockButton]; }
- (void)shellLockButtonHeld { [self lockButtonHeld]; }
- (void)shellVolumeChanged:(NSInteger)direction { [self volumeChanged:direction]; }

@end
