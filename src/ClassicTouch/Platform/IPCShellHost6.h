#import "IPCShellHost.h"

// iOS 6 moves HID/display/backlight ownership into backboardd. The Stage 2
// backend for that split is intentionally a stub: it must be implemented and
// tested on a 4G before it is allowed to replace SpringBoard.
@interface IPCShellHost6 : NSObject <IPCShellHost>
@end
