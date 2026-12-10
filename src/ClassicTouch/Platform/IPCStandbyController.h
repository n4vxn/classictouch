#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "IPCShellHost.h"

// Posted when the standby blank/wake paths change the UI visibility. The root
// controller uses these to stop its tick timer while the screen is off.
extern NSString *const IPCStandbyDidBlankNotification;
extern NSString *const IPCStandbyDidWakeNotification;

// Owns display standby: idle timing, dim, blank, wake and the black cover.
//
// All methods are called on the main thread (button dispatch, wheel input and
// settings changes). The platform-specific part is the IPCPowerDisplayDriver;
// a future backboardd backend can supply its own driver without touching this
// class. On the 1G the panel can clamp brightness 0 while the device is awake,
// so blanking also covers the key window with an opaque black view.
@interface IPCStandbyController : NSObject {
    id<IPCPowerDisplayDriver> _power;   // owned by the shell host
    NSTimer *_idleTimer;
    NSTimer *_offTimer;
    BOOL _screenOn;
    BOOL _dimmed;
    NSTimeInterval _lastActivity;
    UIView *_cover;
}

- (id)initWithPowerDriver:(id<IPCPowerDisplayDriver>)power;
- (void)start;
- (void)stop;

- (BOOL)isScreenOn;
// Returns YES when the event only woke the screen and should be swallowed.
- (BOOL)noteUserActivity;
// Power-button short press.
- (void)toggle;
- (void)blank;
- (void)wake;
// Re-read the Standby setting after the user changes it.
- (void)reloadSettings;

@end
