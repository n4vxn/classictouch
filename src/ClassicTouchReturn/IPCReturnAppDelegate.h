#import <UIKit/UIKit.h>

// Minimal return switcher shown on stock SpringBoard when the ClassicTouch
// shell is installed but not running. It has one job: write the supervisor's
// request-resume file. The root supervisor does the privileged switch.
@interface IPCReturnAppDelegate : NSObject <UIApplicationDelegate> {
    UIWindow *_window;
    UIButton *_button;
    UILabel *_status;
}
@end
