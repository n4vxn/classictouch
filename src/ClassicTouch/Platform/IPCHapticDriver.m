#import "IPCHapticDriver.h"
#import "IPCDeviceProfile.h"

static const NSTimeInterval kIPCPiezoTickCooldown = 0.045;
static const NSTimeInterval kIPCPiezoBumpCooldown = 0.140;
static const NSTimeInterval kIPCSpeakerTickCooldown = 0.060;
static const NSTimeInterval kIPCSpeakerBumpCooldown = 0.140;

// Classic/<Sounds|sounds>/name.caf, searched in the same roots the rest of the
// app uses. The lowercase variant keeps older staged bundles working.
static SystemSoundID IPCLoadHapticSound(NSString *name, SystemSoundID fallback) {
    NSArray *roots = [NSArray arrayWithObjects:
                      [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Classic"],
                      @"/Library/ClassicTouch/Classic",
                      @"/Applications/ClassicTouch.app/Classic",
                      @"/System/Library/CoreServices/SpringBoard.app/Classic", nil];
    NSArray *directories = [NSArray arrayWithObjects:@"Sounds", @"sounds", nil];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *fileName = [name stringByAppendingPathExtension:@"caf"];

    NSUInteger r;
    for (r = 0; r < [roots count]; r++) {
        NSUInteger d;
        for (d = 0; d < [directories count]; d++) {
            NSString *path = [[[roots objectAtIndex:r]
                               stringByAppendingPathComponent:[directories objectAtIndex:d]]
                              stringByAppendingPathComponent:fileName];
            if (![fileManager fileExistsAtPath:path]) continue;

            NSURL *url = [NSURL fileURLWithPath:path];
            SystemSoundID soundID = 0;
            OSStatus status = AudioServicesCreateSystemSoundID((CFURLRef)url, &soundID);
            if (status == kAudioServicesNoError && soundID != 0) return soundID;
            if (soundID != 0) AudioServicesDisposeSystemSoundID(soundID);
        }
    }
    return fallback;
}

static void IPCDisposeOwnedSound(SystemSoundID soundID) {
    // 1xxx IDs are Apple's built-in sounds and must not be disposed.
    if (soundID > 2000) AudioServicesDisposeSystemSoundID(soundID);
}

static BOOL IPCShouldThrottle(NSTimeInterval *lastTime, NSTimeInterval cooldown) {
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (*lastTime > 0.0 && (now - *lastTime) < cooldown) return YES;
    *lastTime = now;
    return NO;
}

@implementation IPCPiezoHapticDriver

- (id)init {
    self = [super init];
    if (self) {
        _vibrateEnabled = YES;
        _lastTickTime = 0.0;
        _lastBumpTime = 0.0;
        _tickID       = IPCLoadHapticSound(@"wheel_tick", 1104);
        _buttonDownID = IPCLoadHapticSound(@"btn_down", 1104);
        _buttonUpID   = IPCLoadHapticSound(@"btn_up", 1105);
        _bumpID       = IPCLoadHapticSound(@"boundary_bump", 1103);
    }
    return self;
}

- (void)dealloc {
    IPCDisposeOwnedSound(_tickID);
    IPCDisposeOwnedSound(_buttonDownID);
    IPCDisposeOwnedSound(_buttonUpID);
    IPCDisposeOwnedSound(_bumpID);
    [super dealloc];
}

- (void)setVibrateEnabled:(BOOL)enabled { _vibrateEnabled = enabled ? YES : NO; }

- (void)vibrateIfEnabled {
    if (_vibrateEnabled) AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

- (void)playWheelTick {
    if (IPCShouldThrottle(&_lastTickTime, kIPCPiezoTickCooldown)) return;
    AudioServicesPlaySystemSound(_tickID);
    [self vibrateIfEnabled];
}

- (void)playButtonDown {
    AudioServicesPlaySystemSound(_buttonDownID);
}

- (void)playButtonUp {
    AudioServicesPlaySystemSound(_buttonUpID);
}

- (void)playBoundaryBump {
    if (IPCShouldThrottle(&_lastBumpTime, kIPCPiezoBumpCooldown)) return;
    AudioServicesPlaySystemSound(_bumpID);
    [self vibrateIfEnabled];
}

@end

@implementation IPCSpeakerHapticDriver

- (id)init {
    self = [super init];
    if (self) {
        _vibrateEnabled = YES;
        _lastTickTime = 0.0;
        _lastBumpTime = 0.0;
        _tickID       = IPCLoadHapticSound(@"wheel_tick", 1104);
        _buttonDownID = IPCLoadHapticSound(@"btn_down", 1104);
        _buttonUpID   = IPCLoadHapticSound(@"btn_up", 1105);
        _bumpID       = IPCLoadHapticSound(@"boundary_bump", 1103);
    }
    return self;
}

- (void)dealloc {
    IPCDisposeOwnedSound(_tickID);
    IPCDisposeOwnedSound(_buttonDownID);
    IPCDisposeOwnedSound(_buttonUpID);
    IPCDisposeOwnedSound(_bumpID);
    [super dealloc];
}

- (void)setVibrateEnabled:(BOOL)enabled { _vibrateEnabled = enabled ? YES : NO; }

- (void)vibrateIfEnabled {
    if (_vibrateEnabled) AudioServicesPlaySystemSound(kSystemSoundID_Vibrate);
}

- (void)playWheelTick {
    if (IPCShouldThrottle(&_lastTickTime, kIPCSpeakerTickCooldown)) return;
    AudioServicesPlaySystemSound(_tickID);
    [self vibrateIfEnabled];
}

- (void)playButtonDown {
    AudioServicesPlaySystemSound(_buttonDownID);
}

- (void)playButtonUp {
    AudioServicesPlaySystemSound(_buttonUpID);
}

- (void)playBoundaryBump {
    if (IPCShouldThrottle(&_lastBumpTime, kIPCSpeakerBumpCooldown)) return;
    AudioServicesPlaySystemSound(_bumpID);
    [self vibrateIfEnabled];
}

@end

@implementation IPCHapticDriverFactory

+ (id<IPCHapticDriver>)driverForCurrentDevice {
    static id<IPCHapticDriver> driver = nil;
    if (!driver) {
        if ([[IPCDeviceProfile current] hasInternalPiezo]) {
            driver = [[IPCPiezoHapticDriver alloc] init];
        } else {
            driver = [[IPCSpeakerHapticDriver alloc] init];
        }
    }
    return driver;
}

@end
