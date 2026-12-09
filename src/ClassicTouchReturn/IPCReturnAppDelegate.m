#import "IPCReturnAppDelegate.h"

#define kIPCReturnRequest @"/var/mobile/Library/ClassicTouch/request-resume"
#define kIPCReturnShellJob @"/Library/ClassicTouch/SpringBoard-shell.plist"

@implementation IPCReturnAppDelegate

- (void)applicationDidFinishLaunching:(UIApplication *)application {
    (void)application;
    if ([application respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [application setStatusBarHidden:YES animated:NO];

    _window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    _window.backgroundColor = [UIColor colorWithRed:0.07f green:0.08f blue:0.10f alpha:1.0f];

    CGFloat width = _window.bounds.size.width;
    CGFloat center = width * 0.5f;

    UILabel *title = [[[UILabel alloc] initWithFrame:
        CGRectMake(20.0f, 64.0f, width - 40.0f, 36.0f)] autorelease];
    title.text = @"ClassicTouch";
    title.textColor = [UIColor whiteColor];
    title.font = [UIFont boldSystemFontOfSize:26.0f];
    title.textAlignment = UITextAlignmentCenter;
    title.backgroundColor = [UIColor clearColor];
    [_window addSubview:title];

    UILabel *subtitle = [[[UILabel alloc] initWithFrame:
        CGRectMake(28.0f, 104.0f, width - 56.0f, 72.0f)] autorelease];
    subtitle.text = @"The ClassicTouch shell is installed but not running.";
    subtitle.textColor = [UIColor colorWithWhite:0.72f alpha:1.0f];
    subtitle.font = [UIFont systemFontOfSize:15.0f];
    subtitle.textAlignment = UITextAlignmentCenter;
    subtitle.numberOfLines = 0;
    subtitle.backgroundColor = [UIColor clearColor];
    [_window addSubview:subtitle];

    _button = [UIButton buttonWithType:UIButtonTypeRoundedRect];
    _button.frame = CGRectMake(center - 120.0f, 208.0f, 240.0f, 52.0f);
    [_button setTitle:@"Return to Shell" forState:UIControlStateNormal];
    _button.titleLabel.font = [UIFont boldSystemFontOfSize:19.0f];
    [_button addTarget:self action:@selector(returnTapped:)
      forControlEvents:UIControlEventTouchUpInside];
    [_window addSubview:_button];

    _status = [[[UILabel alloc] initWithFrame:
        CGRectMake(28.0f, 278.0f, width - 56.0f, 64.0f)] autorelease];
    _status.text = @"Tap above to switch back. No SSH needed.";
    _status.textColor = [UIColor colorWithWhite:0.55f alpha:1.0f];
    _status.font = [UIFont systemFontOfSize:13.0f];
    _status.textAlignment = UITextAlignmentCenter;
    _status.numberOfLines = 0;
    _status.backgroundColor = [UIColor clearColor];
    [_window addSubview:_status];

    if (![[NSFileManager defaultManager] fileExistsAtPath:kIPCReturnShellJob]) {
        _button.enabled = NO;
        _status.text = @"ClassicTouch Shell is not installed.";
    }

    [_window makeKeyAndVisible];
}

- (void)returnTapped:(id)sender {
    (void)sender;
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:kIPCReturnShellJob]) {
        _status.text = @"ClassicTouch Shell is not installed.";
        return;
    }

    [fm createDirectoryAtPath:@"/var/mobile/Library/ClassicTouch"
  withIntermediateDirectories:YES attributes:nil error:NULL];

    NSString *stamp = [NSString stringWithFormat:@"%ld",
                       (long)[[NSDate date] timeIntervalSince1970]];
    NSError *error = nil;
    if (![stamp writeToFile:kIPCReturnRequest atomically:YES
                   encoding:NSUTF8StringEncoding error:&error]) {
        _status.text = @"Could not request the switch. Try again.";
        return;
    }

    _button.enabled = NO;
    _status.text = @"Switching back to ClassicTouch…";
}

- (void)dealloc {
    [_window release];
    [super dealloc];
}

@end
