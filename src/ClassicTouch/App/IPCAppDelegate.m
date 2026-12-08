// App lifecycle and composition root.
//
// Shell mode: launchd runs this app as com.apple.SpringBoard. A fatal startup
// failure execs the stock SpringBoard binary in the same process so the job
// keeps its Mach services. UI system actions are mapped here to clean restart,
// real stock mode, reboot, power-off, or return-to-ClassicTouch Shell.
//
// Standalone/overlay mode: the same app runs as a normal application.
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

// Make sure QuartzCore's window/render server is up before the first UIWindow.
// Without it, layer-tree commits can sit until the next GSEvent wakes the loop.
static void IPCEnsureWindowServerStarted(UIApplication *app) {
    SEL startSel = NSSelectorFromString(@"_startWindowServerIfNecessary");
    if ([app respondsToSelector:startSel])
        [app performSelector:startSel];

    Class serverClass = NSClassFromString(@"CAWindowServer");
    if (!serverClass) {
        IPCLog(@"ws: no CAWindowServer");
        return;
    }

    id server = nil;
    SEL runningSel = NSSelectorFromString(@"serverIfRunning");
    SEL serverSel = NSSelectorFromString(@"server");
    if ([serverClass respondsToSelector:runningSel])
        server = [serverClass performSelector:runningSel];
    if (!server && [serverClass respondsToSelector:serverSel])
        server = [serverClass performSelector:serverSel];

    IPCLog([NSString stringWithFormat:@"ws: server=%@", server]);
    if (server && [server respondsToSelector:@selector(displays)]) {
        NSArray *displays = [server performSelector:@selector(displays)];
        IPCLog([NSString stringWithFormat:@"ws: displays=%d", (int)[displays count]]);
    }
}

@implementation IPCAppDelegate

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    if ([application respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [application setStatusBarHidden:YES animated:NO];

    IPCLog(@"shell: didFinishLaunching");
    BOOL shell = [[IPCShellRuntime shared] isShellMode];
    if (shell && ![IPCShellRecovery recordStartup]) {
        IPCHandoffToStockSpringBoard();
        return;
    }

    IPCEnsureWindowServerStarted(application);
    _window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = [UIColor blackColor];
    _root = [[IPCClassicRootViewController alloc] initWithExitDelegate:self];
    _root.standalone = YES;
    _root.view.frame = _window.bounds;
    [_window addSubview:_root.view];
    [_window makeKeyAndVisible];
    [_root refreshFromAudio];
    IPCLog(@"shell: window ready");

    if (shell) {
            if (![[IPCShellRuntime shared] startWithRoot:_root]) {
            IPCHandoffToStockSpringBoard();
            return;
        }
        IPCLog(@"shell: started");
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

- (void)classicRootDidRequestRestart:(id)controller {
    // A clean relaunch: tell the supervisor this is intentional, then let
    // launchd's KeepAlive respawn ClassicTouch.
    if ([[IPCShellRuntime shared] isShellMode]) {
        [IPCShellRecovery markCleanExit];
        [[IPCShellRuntime shared] stop];
        exit(0);
    }
    exit(0);
}

- (void)classicRootDidRequestExitToStock:(id)controller {
    (void)controller;
    // Keep the shell job on disk, but mark it disabled. When the supervisor
    // is installed, let it restore the real stock launchd job (with all of its
    // SpringBoard Mach services) rather than running stock inside our job.
    [[IPCShellRuntime shared] stop];
    BOOL supervisor = [[NSFileManager defaultManager]
        fileExistsAtPath:@"/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist"];
    if (supervisor) {
        [IPCShellRecovery requestStockMode];
        exit(0);
    }
    IPCHandoffToStockSpringBoard();
}

- (void)classicRootDidRequestReboot:(id)controller {
    (void)controller;
    if ([[IPCShellRuntime shared] isShellMode]) {
        UIAlertView *alert = [[[UIAlertView alloc] initWithTitle:@"Restarting..."
                                                         message:nil
                                                        delegate:nil
                                               cancelButtonTitle:nil
                                               otherButtonTitles:nil] autorelease];
        [alert show];
        [IPCShellRecovery requestReboot];   // root supervisor performs it
        return;
    }
    id<IPCPowerDisplayDriver> power = [[IPCShellRuntime shared] powerDisplayDriver];
    if (power) [power reboot];
}

- (void)classicRootDidRequestPowerOff:(id)controller {
    (void)controller;
    if ([[IPCShellRuntime shared] isShellMode]) {
        UIAlertView *alert = [[[UIAlertView alloc] initWithTitle:@"Powering Off..."
                                                         message:nil
                                                        delegate:nil
                                               cancelButtonTitle:nil
                                               otherButtonTitles:nil] autorelease];
        [alert show];
        [IPCShellRecovery requestPowerOff];
        return;
    }
    id<IPCPowerDisplayDriver> power = [[IPCShellRuntime shared] powerDisplayDriver];
    if (power) [power halt];
}

- (void)classicRootDidRequestReturnToShell:(id)controller {
    (void)controller;
    // The standalone app can be launched from stock SpringBoard; the root
    // supervisor picks this request up and runs classictouch-shell-enable.
    [IPCShellRecovery requestReturnToShell];
    exit(0);
}

- (void)dealloc {
    [_root release];
    [_window release];
    [super dealloc];
}

@end
