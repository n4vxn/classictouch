#import <UIKit/UIKit.h>
#import "IPCClassicRootViewController.h"

@interface IPCAppDelegate : NSObject <UIApplicationDelegate, IPCClassicRootDelegate> {
    UIWindow *_window;
    IPCClassicRootViewController *_root;
}
@end
