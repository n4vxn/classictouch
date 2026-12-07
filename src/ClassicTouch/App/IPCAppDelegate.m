#import "IPCAppDelegate.h"
#import "IPCCommon.h"
#import "IPCShellHost.h"
#import "IPCShellRecovery.h"
#include <unistd.h>

// In shell mode the launchd job's ProgramArguments is our wrapper, so simply
// exiting would let KeepAlive respawn the broken shell forever. Instead we
// exec the real SpringBoard binary in this same process: the job keeps its
// Mach service names and the user gets a working device.
static void IPCHandoffToStockSpringBoard(void) {
    [IPCShellRecovery requestStockFallback];
    const char *path = "/System/Library/CoreServices/SpringBoard.app/SpringBoard";
    char *const argv[] = { (char *)path, NULL };
    execv(path, argv);
    // If execv fails there is nothing safe left to do but leave the job.
    exit(0);
}

@implementation IPCAppDelegate

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    if ([application respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [application setStatusBarHidden:YES animated:NO];

    BOOL shell = [[IPCShellRuntime shared] isShellMode];
    if (shell && ![IPCShellRecovery recordStartup]) {
        IPCHandoffToStockSpringBoard();
        return;
    }

    _window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = [UIColor blackColor];
    _root = [[IPCClassicRootViewController alloc] initWithExitDelegate:self];
    _root.standalone = YES;
    _root.view.frame = _window.bounds;
    [_window addSubview:_root.view];
    [_window makeKeyAndVisible];
    [_root refreshFromAudio];

    if (shell) {
        if (![[IPCShellRuntime shared] startWithRoot:_root]) {
            IPCHandoffToStockSpringBoard();
            return;
        }
        [IPCShellRecovery performSelector:@selector(recordHealthy)
                              withObject:nil afterDelay:10.0];
    }
}

- (void)classicRootDidRequestExit:(id)controller {
    if ([[IPCShellRuntime shared] isShellMode]) {
        [[IPCShellRuntime shared] stop];
        IPCHandoffToStockSpringBoard();
        return;
    }
    exit(0);
}

- (void)dealloc {
    [_root release];
    [_window release];
    [super dealloc];
}

@end
