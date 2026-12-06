#import "IPCFeedback.h"
#import "IPCHapticDriver.h"
#import <AudioToolbox/AudioToolbox.h>

@implementation IPCFeedback

+ (IPCFeedback *)shared {
    static IPCFeedback *shared = nil;
    if (!shared) shared = [[IPCFeedback alloc] init];
    return shared;
}

- (id)init {
    self = [super init];
    if (self) {
        _enabled = YES;
        _vibrateEnabled = YES;
        _driver = [IPCHapticDriverFactory driverForCurrentDevice];
    }
    return self;
}

- (BOOL)isEnabled { return _enabled; }
- (void)setEnabled:(BOOL)enabled { _enabled = enabled ? YES : NO; }
- (void)setVibrateEnabled:(BOOL)enabled {
    _vibrateEnabled = enabled ? YES : NO;
    [_driver setVibrateEnabled:_vibrateEnabled];
}
- (BOOL)isVibrateEnabled { return _vibrateEnabled; }

- (void)playWheelTick {
    if (_enabled) [_driver playWheelTick];
}
- (void)playTick { [self playWheelTick]; }

- (void)playButtonDown {
    if (!_enabled) return;
    [_driver playButtonDown];
    [self vibrate];
}
- (void)playButtonUp {
    if (_enabled) [_driver playButtonUp];
}
- (void)playClick { [self playButtonDown]; }

- (void)playBoundaryBump {
    if (_enabled) [_driver playBoundaryBump];
}

- (void)vibrate {
    if (!_vibrateEnabled) return;
    @try {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
    } @catch (NSException *exception) {
        // Feedback must never break the UI.
    }
}

@end
