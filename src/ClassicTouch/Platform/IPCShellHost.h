#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// ClassicTouch Shell abstraction. The UI layer never talks to GraphicsServices or
// IOKit directly; it receives semantic events from these protocols.

@protocol IPCShellHostDelegate <NSObject>
- (void)shellMenuButtonTap;
- (void)shellMenuButtonHeld;
- (void)shellLockButtonDown;
- (void)shellLockButton;
- (void)shellLockButtonHeld;
- (void)shellVolumeChanged:(NSInteger)direction;
@end

@protocol IPCEventHost <NSObject>
- (BOOL)startWithDelegate:(id<IPCShellHostDelegate>)delegate;
- (void)stop;
@end

@protocol IPCPowerDisplayDriver <NSObject>
- (BOOL)start;
- (void)stop;
- (void)setBacklightLevel:(float)level;
- (void)dim;
- (void)undim;
- (void)screenOff;
- (void)screenOn;
// Allow/forbid system idle sleep. Releasing the NoIdleSleepAssertion when the
// panel is blank and nothing is playing lets iOS enter low-power sleep.
- (void)setIdleSleepAllowed:(BOOL)allowed;
- (BOOL)isScreenOn;
- (void)resetIdleTimer;
- (float)batteryLevel;
- (BOOL)isCharging;
- (void)reboot;
- (void)halt;
@end

typedef NSUInteger IPCBackendCapabilities;
enum {
    IPCBackendOwnsHIDServer = 1 << 0,
    IPCBackendOwnsRenderServer = 1 << 1,
    IPCBackendOwnsDisplayPower = 1 << 2,
    IPCBackendOwnsSystemSleep = 1 << 3,
    IPCBackendObservesBackboardd = 1 << 4,
    IPCBackendHasSpringBoardServicesABI = 1 << 5
};

@protocol IPCShellHost <NSObject>
- (BOOL)startWithDelegate:(id<IPCShellHostDelegate>)delegate;
- (void)stop;
- (IPCBackendCapabilities)capabilities;
- (id<IPCEventHost>)eventHost;
- (id<IPCPowerDisplayDriver>)powerDisplayDriver;
@end

@interface IPCShellHostFactory : NSObject
+ (id<IPCShellHost>)hostForCurrentDevice;
@end

@class IPCStandbyController;

@interface IPCShellRuntime : NSObject <IPCShellHostDelegate, UIAlertViewDelegate> {
    id<IPCShellHost> _host;
    id _root;
    IPCStandbyController *_standby;
    BOOL _running;
    NSTimeInterval _lastMenuTap;
    NSTimeInterval _lastMenuHold;
    NSTimeInterval _lastLockToggle;
    NSTimeInterval _lastLockHold;
    BOOL _lockWokeOnDown;
}
+ (IPCShellRuntime *)shared;
- (BOOL)isShellMode;
- (BOOL)startWithRoot:(id)root;
- (void)stop;
- (id<IPCEventHost>)eventHost;
- (id<IPCPowerDisplayDriver>)powerDisplayDriver;
- (void)menuButtonTap;
- (void)menuButtonHeld;
- (void)lockButtonDown;
- (void)lockButton;
- (void)lockButtonHeld;
- (void)volumeChanged:(NSInteger)direction;

// Resets the standby timer on user input. Returns YES when the event woke the
// screen and should therefore be swallowed by the caller.
- (BOOL)noteUserActivity;
// Re-reads the Standby setting (call after the user cycles it).
- (void)reloadStandby;
// Applies a user backlight level (0.0-1.0) and resets the idle timer.
- (void)setBrightness:(float)value;
- (BOOL)isScreenOn;
@end
