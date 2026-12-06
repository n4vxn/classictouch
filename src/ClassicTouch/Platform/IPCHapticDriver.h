#import <Foundation/Foundation.h>
#import <AudioToolbox/AudioToolbox.h>

// Low-latency click-wheel feedback. Drivers own their SystemSoundIDs and
// throttle detents so a fast spin cannot queue dozens of transients.
@protocol IPCHapticDriver <NSObject>
- (void)playWheelTick;
- (void)playButtonDown;
- (void)playButtonUp;
- (void)playBoundaryBump;
- (void)setVibrateEnabled:(BOOL)enabled;
@end

// iPod touch 1G: the internal piezo is the only feedback transducer, so the
// driver leans on the short, high-frequency CAF transients.
@interface IPCPiezoHapticDriver : NSObject <IPCHapticDriver> {
    BOOL _vibrateEnabled;
    SystemSoundID _tickID;
    SystemSoundID _buttonDownID;
    SystemSoundID _buttonUpID;
    SystemSoundID _bumpID;
    NSTimeInterval _lastTickTime;
    NSTimeInterval _lastBumpTime;
}
@end

// iPod touch 2G and later: no internal piezo. Uses the same CAF assets through
// the speaker with a slightly slower detent throttle.
@interface IPCSpeakerHapticDriver : NSObject <IPCHapticDriver> {
    BOOL _vibrateEnabled;
    SystemSoundID _tickID;
    SystemSoundID _buttonDownID;
    SystemSoundID _buttonUpID;
    SystemSoundID _bumpID;
    NSTimeInterval _lastTickTime;
    NSTimeInterval _lastBumpTime;
}
@end

@interface IPCHapticDriverFactory : NSObject
// Piezo on the Touch 1G, speaker driver everywhere else. The returned object is
// cached and owned by the factory; callers must not release it.
+ (id<IPCHapticDriver>)driverForCurrentDevice;
@end
