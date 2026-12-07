#import "IPCShellHost.h"
#import "IPCAudioController.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"

@implementation IPCShellRuntime

+ (IPCShellRuntime *)shared {
    static IPCShellRuntime *runtime = nil;
    if (!runtime) runtime = [[IPCShellRuntime alloc] init];
    return runtime;
}

- (BOOL)isShellMode {
    NSArray *args = [[NSProcessInfo processInfo] arguments];
    return [args containsObject:@"--shell"];
}

- (BOOL)startWithRoot:(id)root {
    if (_running) return YES;
    _root = root;
    _host = [[IPCShellHostFactory hostForCurrentDevice] retain];
    if (!_host) return NO;
    if (![_host startWithDelegate:self]) {
        [_host release];
        _host = nil;
        return NO;
    }
    _running = YES;
    _screenOn = YES;
    return YES;
}

- (void)stop {
    [_host stop];
    [_host release];
    _host = nil;
    _root = nil;
    _running = NO;
}

- (id<IPCEventHost>)eventHost { return [_host eventHost]; }
- (id<IPCPowerDisplayDriver>)powerDisplayDriver { return [_host powerDisplayDriver]; }

- (void)menuButtonTap {
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuButton)])
        [_root performSelector:@selector(handleHardwareMenuButton)];
}

- (void)menuButtonHeld {
    if (_root && [_root respondsToSelector:@selector(handleHardwareMenuLongPress)])
        [_root performSelector:@selector(handleHardwareMenuLongPress)];
}

- (void)lockButton {
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (!power) return;
    if (_screenOn) {
        [power screenOff];
        _screenOn = NO;
    } else {
        [power screenOn];
        _screenOn = YES;
    }
}

- (void)lockButtonHeld {
    id<IPCPowerDisplayDriver> power = [self powerDisplayDriver];
    if (power) [power halt];
}

- (void)volumeChanged:(NSInteger)direction {
    IPCAudioController *audio = [IPCAudioController shared];
    float old = [audio volume];
    float value = IPCClamp(old + direction * 0.05f, 0.0f, 1.0f);
    if (value == old) {
        [[IPCFeedback shared] playBoundaryBump];
    } else {
        [audio setVolume:value];
    }
}

- (void)shellMenuButtonTap { [self menuButtonTap]; }
- (void)shellMenuButtonHeld { [self menuButtonHeld]; }
- (void)shellLockButton { [self lockButton]; }
- (void)shellLockButtonHeld { [self lockButtonHeld]; }
- (void)shellVolumeChanged:(NSInteger)direction { [self volumeChanged:direction]; }

@end
