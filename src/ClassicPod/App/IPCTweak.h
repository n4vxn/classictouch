#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "IPCClassicRootViewController.h"

@interface IPCTweak : NSObject <IPCClassicRootDelegate> {
    UIWindow *_overlay;
    IPCClassicRootViewController *_root;
    BOOL _installed;
    BOOL _hooked;
    BOOL _statusBarCloaked;
}
+ (IPCTweak *)shared;
- (void)installHooks;
- (void)scheduleOverlay;
- (void)installOverlay;
- (void)teardownOverlay;
@end
