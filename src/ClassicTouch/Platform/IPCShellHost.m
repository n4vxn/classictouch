#import "IPCShellHost.h"
#import "IPCAudioController.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import "IPCShellRecovery.h"
#import "IPCStandbyController.h"
#import "IPCSettings.h"

// The runtime is the composition root for shell mode. It owns the platform host
// (input + display), the standby controller and the current root view, and
// converts hardware button semantics into navigation/audio/system actions.
//
// Input ownership:
//   IPCHIDSystem -> IPCShellEvent3 -> this runtime -> root view / standby
//   IPCWheelInputController observes the HID touch bridge directly.
//
// HID and GSEvent can both deliver the same menu/lock press, so every button
// entry point is debounced here rather than in the platform backends.
@implementation IPCShellRuntime

+ (IPCShellRuntime *)shared {
    static IPCShellRuntime *runtime = nil;
    if (!runtime) runtime = [[IPCShellRuntime alloc] init];
    return runtime;
}

- (BOOL)isShellMode {
    return [[[NSProcessInfo processInfo] arguments] containsObject:@"--shell"];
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

    _standby = [[IPCStandbyController alloc] initWithPowerDriver:[_host powerDisplayDriver]];
    [_standby start];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(standbyDidBlank:)
                                                 name:IPCStandbyDidBlankNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(standbyDidWake:)
                                                 name:IPCStandbyDidWakeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioStateDidChange:)
                                                 name:IPCAudioStateDidChangeNotification
                                               object:nil];
    // Unplugging while already blanked must re-evaluate sleep: the original
    // blank decision saw "charging" and kept the idle assertion.
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(powerStateDidChange:)
                                                 name:UIDeviceBatteryStateDidChangeNotification
                                               object:nil];
    [self setBrightness:[[IPCSettings shared] brightness]];

    _running = YES;
    return YES;
}

- (void)stop {
    [_standby stop];
    [_standby release];
    _standby = nil;
    [_host stop];
    [_host release];
    _host = nil;
    _root = nil;
    _running = NO;
}

- (id<IPCEventHost>)eventHost { return [_host eventHost]; }
- (id<IPCPowerDisplayDriver>)powerDisplayDriver { return [_host powerDisplayDriver]; }

#pragma mark - Buttons

- (void)menuButtonTap {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastMenuTap < 0.15) return;   // HID and GSEvent can both fire
    _lastMenuTap = now;
    if ([_standby noteUserActivity]) return; // the press only woke the screen
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuButton)])
        [_root performSelector:@selector(handleHardwareMenuButton)];
}

- (void)menuButtonHeld {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastMenuHold < 0.50) return;
    _lastMenuHold = now;
    if ([_standby noteUserActivity]) return;
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuLongPress)])
        [_root performSelector:@selector(handleHardwareMenuLongPress)];
}

- (void)lockButtonDown {
    if (!_standby) return;
    IPCLog([NSString stringWithFormat:@"power: button down screenOn=%d",
            (int)[_standby isScreenOn]]);
    // Wake on press-down while blanked. Defer it out of the HID callback: the
    // window-server unblank can wait on the display/render path and deadlock if
    // it runs inside the power-event callback itself.
    if (![_standby isScreenOn]) {
        _lockWokeOnDown = YES;
        [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                 selector:@selector(wakeFromPowerDown)
                                                   object:nil];
        [self performSelector:@selector(wakeFromPowerDown)
                   withObject:nil afterDelay:0.02];
    }
}

- (void)wakeFromPowerDown {
    if (_standby && ![_standby isScreenOn]) [_standby wake];
}

- (void)lockButton {
    if (!_standby) return;
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    IPCLog([NSString stringWithFormat:@"power: button up screenOn=%d",
            (int)[_standby isScreenOn]]);
    // The down event already woke the screen; swallow its matching up event.
    if (_lockWokeOnDown) {
        _lockWokeOnDown = NO;
        _lastLockToggle = now;
        return;
    }
    // HID and GSEvent can deliver the same physical press hundreds of
    // milliseconds apart; 0.75 s swallows the duplicate without making a
    // deliberate second press feel dead.
    if (now - _lastLockToggle < 0.75) return;
    _lastLockToggle = now;
    [_standby toggle];
}

- (void)lockButtonHeld {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (now - _lastLockHold < 0.75) return;
    _lastLockHold = now;

    // A hold while asleep should just wake the device.
    if (![_standby isScreenOn]) {
        [_standby wake];
        return;
    }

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
    if ([_standby isScreenOn]) [_standby noteUserActivity];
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

- (BOOL)isScreenOn { return [_standby isScreenOn]; }
- (BOOL)noteUserActivity { return [_standby noteUserActivity]; }
- (void)reloadStandby { [_standby reloadSettings]; }

- (void)setBrightness:(float)value {
    [_standby noteUserActivity];
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (power) [power setBacklightLevel:value];
}

- (BOOL)canIdleSleepNow {
    if (!_standby || [_standby isScreenOn]) return NO;
    // The audio session stays active for the whole playback queue, including
    // the short gap between tracks, so use it as the playback-intent gate.
    if ([[IPCAudioController shared] isAudioSessionActive]) return NO;
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    // Keep the system awake while charging for now: charger attach/detach and
    // the USB network path are the recovery route, and the drain being fixed
    // is the unplugged idle case.
    if (power && [power isCharging]) return NO;
    return YES;
}

- (void)standbyDidBlank:(NSNotification *)note {
    (void)note;
    [self scheduleIdleSleepCheck];
}

- (void)scheduleIdleSleepCheck {
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(applyIdleSleepIfAllowed)
                                               object:nil];
    // Let the backlight fade and the window-server blank settle before the
    // system is allowed to suspend.
    [self performSelector:@selector(applyIdleSleepIfAllowed)
               withObject:nil afterDelay:2.0];
}

- (void)applyIdleSleepIfAllowed {
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (!power) return;
    if ([self canIdleSleepNow]) {
        // Write the marker first: the supervisor must know a stale heartbeat
        // can be a legitimate suspend, not a hang.
        [IPCShellRecovery noteSleeping];
        [power setIdleSleepAllowed:YES];
    } else {
        [power setIdleSleepAllowed:NO];
        [IPCShellRecovery noteAwake];
    }
}

- (void)standbyDidWake:(NSNotification *)note {
    (void)note;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(applyIdleSleepIfAllowed)
                                               object:nil];
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (power) [power setIdleSleepAllowed:NO];
    [IPCShellRecovery noteAwake];
}

- (void)powerStateDidChange:(NSNotification *)note {
    (void)note;
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (!_standby || !power) return;
    if ([_standby isScreenOn]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                 selector:@selector(applyIdleSleepIfAllowed)
                                                   object:nil];
        [power setIdleSleepAllowed:NO];
        [IPCShellRecovery noteAwake];
    } else {
        [self scheduleIdleSleepCheck];
    }
}

- (void)audioStateDidChange:(NSNotification *)note {
    (void)note;
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (!_standby || !power) return;
    if ([_standby isScreenOn]) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self
                                                 selector:@selector(applyIdleSleepIfAllowed)
                                                   object:nil];
        [power setIdleSleepAllowed:NO];
        [IPCShellRecovery noteAwake];
    } else {
        // Playback stopped while blanked: sleep once the route has settled.
        [self scheduleIdleSleepCheck];
    }
}

#pragma mark - IPCShellHostDelegate

- (void)shellMenuButtonTap { [self menuButtonTap]; }
- (void)shellMenuButtonHeld { [self menuButtonHeld]; }
- (void)shellLockButtonDown { [self lockButtonDown]; }
- (void)shellLockButton { [self lockButton]; }
- (void)shellLockButtonHeld { [self lockButtonHeld]; }
- (void)shellVolumeChanged:(NSInteger)direction { [self volumeChanged:direction]; }

@end
