#import "IPCShellApplication.h"

// The shell must present a UIApplication subclass named "SpringBoard". UIKit's
// system-app path (EventPump / window-server bring-up) keys off this principal
// class; using a differently named class leaves the shell without the pump and
// makes animations/touch updates land only on the next event.
@interface SpringBoard : IPCShellApplication
@end

@implementation SpringBoard
@end
