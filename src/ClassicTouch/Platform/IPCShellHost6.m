// iOS 6/backboardd backend (stub).
//
// On iOS 6, backboardd owns HID, the render server and display power. The shell
// is a client/observer and must not advertise those Mach names. To enable this
// backend, implement startWithDelegate:, eventHost and powerDisplayDriver,
// then add a compatibility gate in classictouch-shell-enable and update the job plist.
#import "IPCShellHost6.h"

@implementation IPCShellHost6

- (BOOL)startWithDelegate:(id<IPCShellHostDelegate>)delegate {
    (void)delegate;
    // TODO(iOS6): register the SpringBoard UI job while leaving backboardd
    // responsible for HID, display and backlight. Until this backend has been
    // verified on a 4G, the launcher wrapper must fall back to stock
    // SpringBoard.
    return NO;
}

- (void)stop { }
- (IPCBackendCapabilities)capabilities {
    // iOS 6: backboardd owns HID, the render server and display power. The
    // shell is a client/observer for those and must never advertise them.
    return IPCBackendObservesBackboardd | IPCBackendHasSpringBoardServicesABI;
}
- (id<IPCEventHost>)eventHost { return nil; }
- (id<IPCPowerDisplayDriver>)powerDisplayDriver { return nil; }

@end
