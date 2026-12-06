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
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:@"ipc.wheelSize"])
        _wheelSize = (IPCWheelSize)[defaults integerForKey:@"ipc.wheelSize"];
    else
        _wheelSize = IPCWheelSizeMedium;
    _wheelSensitivity = (IPCWheelSensitivity)[defaults integerForKey:@"ipc.wheelSensitivity"];
    _coverFlowAppearance = (IPCCoverFlowAppearance)[defaults integerForKey:@"ipc.coverFlow"];
    _clickSoundEnabled = [defaults objectForKey:@"ipc.clickSound"] ? [defaults boolForKey:@"ipc.clickSound"] : YES;
    _vibrateEnabled = [defaults objectForKey:@"ipc.vibrate"] ? [defaults boolForKey:@"ipc.vibrate"] : YES;
    _splitScreenEnabled = [defaults objectForKey:@"ipc.split"] ? [defaults boolForKey:@"ipc.split"] : YES;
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
