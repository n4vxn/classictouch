#import "IPCShellRecovery.h"

#define IPC_SHELL_DIR      @"/var/mobile/Library/ClassicTouch"
#define IPC_SHELL_CRASHES  @"/var/mobile/Library/ClassicTouch/shell-crashes"
#define IPC_SHELL_DISABLE  @"/var/mobile/Library/ClassicTouch/disable"
#define IPC_SHELL_HEALTHY  @"/var/mobile/Library/ClassicTouch/shell-healthy"
#define IPC_SHELL_HEARTBEAT @"/var/mobile/Library/ClassicTouch/shell-heartbeat"
#define IPC_SHELL_SLEEPING @"/var/mobile/Library/ClassicTouch/sleeping"
#define IPC_SHELL_RESTART  @"/var/mobile/Library/ClassicTouch/.restart-requested"
#define IPC_SHELL_REBOOT   @"/var/mobile/Library/ClassicTouch/request-reboot"
#define IPC_SHELL_POWEROFF @"/var/mobile/Library/ClassicTouch/request-poweroff"
#define IPC_SHELL_RESUME   @"/var/mobile/Library/ClassicTouch/request-resume"
#define IPC_SHELL_STOCKREQ @"/var/mobile/Library/ClassicTouch/request-stock"

// A legitimate enable/disable/package restart writes this window's epoch into
// .restart-requested. Starts inside the window are intentional and must not be
// counted as crashes (a deploy restarts the shell more than once in a row).
#define IPC_RESTART_GRACE  60.0
#define IPC_MAX_STARTS     3

// The heartbeat has to tick from the main run loop so it stops when the UI
// stops: a blocked main thread means UIKit is hung and the supervisor should
// take over. Twenty seconds is still four times faster than the supervisor's
// hang threshold while cutting flash writes by 75%.
static NSTimer *gHeartbeatTimer = nil;

@implementation IPCShellRecovery

+ (void)ensureDirectory {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:IPC_SHELL_DIR])
        [fm createDirectoryAtPath:IPC_SHELL_DIR attributes:nil];
}

+ (void)writeEpochToPath:(NSString *)path {
    NSString *text = [NSString stringWithFormat:@"%ld",
                      (long)[[NSDate date] timeIntervalSince1970]];
    [text writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

+ (BOOL)recoveryRequested {
    return [[NSFileManager defaultManager] fileExistsAtPath:IPC_SHELL_DISABLE];
}

+ (BOOL)restartWasRequested {
    NSString *text = [NSString stringWithContentsOfFile:IPC_SHELL_RESTART
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    if (![text length]) return NO;
    double when = (double)[text longLongValue];
    double now = [[NSDate date] timeIntervalSince1970];
    if (when <= 0.0) return NO;
    // Tolerate small clock adjustments while booting.
    return (now - when) >= -5.0 && (now - when) <= IPC_RESTART_GRACE;
}

+ (BOOL)recordStartup {
    [self ensureDirectory];
    // A marker left over from an earlier process (or an earlier boot) must not
    // make the supervisor believe this launch is already healthy.
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEALTHY error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEARTBEAT error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_SLEEPING error:NULL];

    BOOL intentional = [self restartWasRequested];
    if (intentional) {
        // classictouch-shell-enable/disable or the package postinst asked for this
        // restart. Reset the counter so a deploy is never mistaken for a loop.
        [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_CRASHES error:NULL];
    }

    if ([self recoveryRequested]) return NO;
    if (intentional) return YES;

    NSString *text = [NSString stringWithContentsOfFile:IPC_SHELL_CRASHES
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    NSInteger count = [text integerValue];
    count++;
    [[NSString stringWithFormat:@"%d", (int)count]
        writeToFile:IPC_SHELL_CRASHES atomically:YES
           encoding:NSUTF8StringEncoding error:NULL];

    if (count >= IPC_MAX_STARTS) {
        [@"1" writeToFile:IPC_SHELL_DISABLE atomically:YES
                 encoding:NSUTF8StringEncoding error:NULL];
        return NO;
    }
    return YES;
}

+ (void)recordHealthy {
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_CRASHES error:NULL];
    [self writeEpochToPath:IPC_SHELL_HEALTHY];
    [self writeEpochToPath:IPC_SHELL_HEARTBEAT];
    [self startHeartbeat];
}

+ (void)startHeartbeat {
    if (gHeartbeatTimer) return;
    gHeartbeatTimer = [[NSTimer timerWithTimeInterval:20.0
                                               target:self
                                             selector:@selector(heartbeatTick:)
                                             userInfo:nil
                                              repeats:YES] retain];
    // Common modes so the heartbeat keeps ticking while a scroll is being
    // tracked; it still stops if the main run loop itself is blocked.
    [[NSRunLoop currentRunLoop] addTimer:gHeartbeatTimer
                                 forMode:NSRunLoopCommonModes];
}

+ (void)heartbeatTick:(NSTimer *)timer {
    (void)timer;
    [self writeEpochToPath:IPC_SHELL_HEARTBEAT];
}

+ (void)stopHeartbeat {
    [gHeartbeatTimer invalidate];
    [gHeartbeatTimer release];
    gHeartbeatTimer = nil;
}

+ (void)noteSleeping {
    [self ensureDirectory];
    [self writeEpochToPath:IPC_SHELL_SLEEPING];
}

+ (void)noteAwake {
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_SLEEPING error:NULL];
    // Publish wake immediately. If the marker disappears but the last
    // heartbeat is hours old, the supervisor would read that as a hang.
    [self writeEpochToPath:IPC_SHELL_HEARTBEAT];
}

+ (void)markCleanExit {
    // A user-requested "Restart ClassicTouch Shell" must look like a clean relaunch to
    // both the app crash counter and the supervisor, not like a crash.
    [self ensureDirectory];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_CRASHES error:NULL];
    [self writeEpochToPath:IPC_SHELL_RESTART];
}

+ (void)requestReboot {
    [self ensureDirectory];
    [@"1" writeToFile:IPC_SHELL_REBOOT atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
}

+ (void)requestPowerOff {
    [self ensureDirectory];
    [@"1" writeToFile:IPC_SHELL_POWEROFF atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
}

+ (void)requestReturnToShell {
    [self ensureDirectory];
    [self writeEpochToPath:IPC_SHELL_RESUME];
}

+ (void)requestStockMode {
    [self ensureDirectory];
    [self stopHeartbeat];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEALTHY error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEARTBEAT error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_SLEEPING error:NULL];
    [@"1" writeToFile:IPC_SHELL_DISABLE atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
    [@"1" writeToFile:IPC_SHELL_STOCKREQ atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
}

// Write the disable flag so the wrapper (and any future boot) selects the
// stock SpringBoard binary.
+ (void)requestStockFallback {
    [self ensureDirectory];
    [self stopHeartbeat];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEALTHY error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_HEARTBEAT error:NULL];
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_SLEEPING error:NULL];
    [@"1" writeToFile:IPC_SHELL_DISABLE atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
}

@end
