#import <UIKit/UIKit.h>
#include <string.h>

int main(int argc, char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    BOOL shell = NO;
    int i;
    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--shell") == 0) { shell = YES; break; }
    }

    // Shell mode must use the stock principal class name so UIKit takes its
    // system-app path (EventPump + window server). Normal app mode keeps the
    // ClassicTouch principal.
    NSString *principal = shell ? @"SpringBoard" : @"IPCShellApplication";
    int rc = UIApplicationMain(argc, argv, principal, @"IPCAppDelegate");
    [pool release];
    return rc;
}
