#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Stage 2 shell abstraction. The UI layer never talks to GraphicsServices or
// IOKit directly; it receives semantic events from these protocols.

@protocol IPCShellHostDelegate <NSObject>
- (void)shellMenuButtonTap;
- (void)shellMenuButtonHeld;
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

@interface IPCShellRuntime : NSObject <IPCShellHostDelegate, UIAlertViewDelegate> {
    id<IPCShellHost> _host;
    id _root;
    BOOL _running;
    BOOL _screenOn;
}
+ (IPCShellRuntime *)shared;
- (BOOL)isShellMode;
- (BOOL)startWithRoot:(id)root;
- (void)stop;
- (id<IPCEventHost>)eventHost;
- (id<IPCPowerDisplayDriver>)powerDisplayDriver;
- (void)menuButtonTap;
- (void)menuButtonHeld;
- (void)lockButton;
- (void)lockButtonHeld;
- (void)volumeChanged:(NSInteger)direction;
@end
