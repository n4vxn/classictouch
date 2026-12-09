#import "IPCSettings.h"

@implementation IPCSettings

+ (IPCSettings *)shared {
    static IPCSettings *shared = nil;
    if (!shared) {
        shared = [[IPCSettings alloc] init];
        [shared load];
    }
    return shared;
}

- (void)load {
    // The shell runs under the com.apple.springboard bundle id, so its
    // standardUserDefaults is a different domain than the overlay tweak. Read
    // the tweak's explicit plist first so wheel size/sensitivity carry over.
    NSDictionary *file = [NSDictionary dictionaryWithContentsOfFile:
                          @"/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist"];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    id v = [file objectForKey:@"ipc.wheelSize"];
    if (!v) v = [defaults objectForKey:@"ipc.wheelSize"];
    _wheelSize = v ? (IPCWheelSize)[v integerValue] : IPCWheelSizeMedium;

    v = [file objectForKey:@"ipc.wheelSensitivity"];
    if (!v) v = [defaults objectForKey:@"ipc.wheelSensitivity"];
    // Default high in the shell: raw HID moves are small and need a low
    // threshold to produce a wheel tick.
    _wheelSensitivity = v ? (IPCWheelSensitivity)[v integerValue]
                          : IPCWheelSensitivityHigh;

    v = [file objectForKey:@"ipc.coverFlow"];
    if (!v) v = [defaults objectForKey:@"ipc.coverFlow"];
    _coverFlowAppearance = v ? (IPCCoverFlowAppearance)[v integerValue]
                             : IPCCoverFlowOriginal;

    v = [file objectForKey:@"ipc.clickSound"];
    if (!v) v = [defaults objectForKey:@"ipc.clickSound"];
    _clickSoundEnabled = v ? [v boolValue] : YES;

    v = [file objectForKey:@"ipc.vibrate"];
    if (!v) v = [defaults objectForKey:@"ipc.vibrate"];
    _vibrateEnabled = v ? [v boolValue] : YES;

    v = [file objectForKey:@"ipc.split"];
    if (!v) v = [defaults objectForKey:@"ipc.split"];
    _splitScreenEnabled = v ? [v boolValue] : YES;

    v = [file objectForKey:@"ipc.standby"];
    if (!v) v = [defaults objectForKey:@"ipc.standby"];
    _standbySeconds = v ? [v integerValue] : 120;
    if (_standbySeconds < 0) _standbySeconds = 0;

    v = [file objectForKey:@"ipc.brightness"];
    if (!v) v = [defaults objectForKey:@"ipc.brightness"];
    _brightness = v ? [v floatValue] : 1.0f;
    if (_brightness < 0.05f) _brightness = 0.05f;
    if (_brightness > 1.0f) _brightness = 1.0f;

    _touchScreenEnabled = NO;
    if (_wheelSize > IPCWheelSizeLarge) _wheelSize = IPCWheelSizeMedium;
    if (_wheelSensitivity > IPCWheelSensitivityHigh) _wheelSensitivity = IPCWheelSensitivityMedium;
}

- (void)save {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:_wheelSize forKey:@"ipc.wheelSize"];
    [defaults setInteger:_wheelSensitivity forKey:@"ipc.wheelSensitivity"];
    [defaults setInteger:_coverFlowAppearance forKey:@"ipc.coverFlow"];
    [defaults setBool:_clickSoundEnabled forKey:@"ipc.clickSound"];
    [defaults setBool:_vibrateEnabled forKey:@"ipc.vibrate"];
    [defaults setBool:_splitScreenEnabled forKey:@"ipc.split"];
    [defaults setInteger:_standbySeconds forKey:@"ipc.standby"];
    [defaults setFloat:_brightness forKey:@"ipc.brightness"];
    [defaults synchronize];
}

- (NSString *)wheelSizeTitle {
    static NSString *names[] = {@"Small", @"Medium", @"Large"};
    return names[_wheelSize];
}

- (NSString *)wheelSensitivityTitle {
    static NSString *names[] = {@"Very Low", @"Low", @"Medium", @"High"};
    return names[_wheelSensitivity];
}

- (NSString *)coverFlowTitle {
    return _coverFlowAppearance == IPCCoverFlowBig ? @"Big" : @"Original";
}

- (NSString *)brightnessTitle {
    return [NSString stringWithFormat:@"%d%%",
            (int)(_brightness * 100.0f + 0.5f)];
}

- (NSString *)standbyTitle {
    switch (_standbySeconds) {
        case 0:   return @"Off";
        case 30:  return @"30 Seconds";
        case 60:  return @"1 Minute";
        case 120: return @"2 Minutes";
        case 300: return @"5 Minutes";
        case 600: return @"10 Minutes";
        default:  return [NSString stringWithFormat:@"%d Seconds", (int)_standbySeconds];
    }
}

- (void)cycleWheelSize {
    _wheelSize = (IPCWheelSize)(((NSInteger)_wheelSize + 1) % 3);
    [self save];
}

- (void)cycleWheelSensitivity {
    _wheelSensitivity = (IPCWheelSensitivity)(((NSInteger)_wheelSensitivity + 1) % 4);
    [self save];
}

- (void)cycleCoverFlow {
    _coverFlowAppearance = (_coverFlowAppearance == IPCCoverFlowBig)
        ? IPCCoverFlowOriginal : IPCCoverFlowBig;
    [self save];
}

- (void)cycleStandby {
    static const NSInteger values[] = {0, 30, 60, 120, 300, 600};
    int count = (int)(sizeof(values) / sizeof(values[0]));
    int index = 0, i;
    for (i = 0; i < count; i++) {
        if (values[i] == _standbySeconds) { index = i; break; }
    }
    _standbySeconds = values[(index + 1) % count];
    [self save];
}

- (void)resetSettings {
    _wheelSize = IPCWheelSizeMedium;
    _wheelSensitivity = IPCWheelSensitivityMedium;
    _coverFlowAppearance = IPCCoverFlowOriginal;
    _clickSoundEnabled = YES;
    _vibrateEnabled = YES;
    _splitScreenEnabled = YES;
    _touchScreenEnabled = NO;
    _standbySeconds = 120;
    _brightness = 1.0f;
    [self save];
}

@end
