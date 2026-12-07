#import <UIKit/UIKit.h>

// UIApplication subclass used when ClassicTouch runs as the SpringBoard
// replacement. UIKit sends the hardware GSEvent selectors here; they are
// forwarded to IPCShellRuntime. In normal standalone/tweak mode the runtime
// is not running, so these methods are harmless no-ops.
@interface IPCShellApplication : UIApplication
@end
