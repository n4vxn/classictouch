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
    // standardUserDefaults is a different domain than the Stage 1 tweak. Read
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

- (void)resetSettings {
    _wheelSize = IPCWheelSizeMedium;
    _wheelSensitivity = IPCWheelSensitivityMedium;
    _coverFlowAppearance = IPCCoverFlowOriginal;
    _clickSoundEnabled = YES;
    _vibrateEnabled = YES;
    _splitScreenEnabled = YES;
    _touchScreenEnabled = NO;
    [self save];
}

@end
