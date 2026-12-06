#import "IPCAppDelegate.h"
#import "IPCCommon.h"

@implementation IPCAppDelegate

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    if ([application respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [application setStatusBarHidden:YES animated:NO];

    _window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = [UIColor blackColor];
    _root = [[IPCClassicRootViewController alloc] initWithExitDelegate:self];
    _root.standalone = YES;
    _root.view.frame = _window.bounds;
    [_window addSubview:_root.view];
    [_window makeKeyAndVisible];
    [_root refreshFromAudio];
}

- (void)classicRootDidRequestExit:(id)controller {
    exit(0);
}

- (void)dealloc {
    [_root release];
    [_window release];
    [super dealloc];
}

@end
