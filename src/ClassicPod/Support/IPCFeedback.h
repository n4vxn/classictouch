#import <Foundation/Foundation.h>

@protocol IPCHapticDriver;

// Thin facade over the per-device haptic driver. The click wheel and screens
// only call these methods; audio routing/throttling lives in Platform.
@interface IPCFeedback : NSObject {
    BOOL _enabled;
    BOOL _vibrateEnabled;
    id<IPCHapticDriver> _driver;
}

+ (IPCFeedback *)shared;

- (void)playClick;
- (void)playTick;
- (void)playWheelTick;
- (void)playButtonDown;
- (void)playButtonUp;
- (void)playBoundaryBump;
- (void)vibrate;

- (void)setEnabled:(BOOL)enabled;
- (BOOL)isEnabled;
- (void)setVibrateEnabled:(BOOL)enabled;
- (BOOL)isVibrateEnabled;

@end
