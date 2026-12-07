#import "IPCShellRecovery.h"

#define IPC_SHELL_DIR      @"/var/mobile/Library/ClassicTouch"
#define IPC_SHELL_CRASHES  @"/var/mobile/Library/ClassicTouch/shell-crashes"
#define IPC_SHELL_DISABLE  @"/var/mobile/Library/ClassicTouch/disable"

@implementation IPCShellRecovery

+ (void)ensureDirectory {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:IPC_SHELL_DIR])
        [fm createDirectoryAtPath:IPC_SHELL_DIR attributes:nil];
}

+ (BOOL)recoveryRequested {
    return [[NSFileManager defaultManager] fileExistsAtPath:IPC_SHELL_DISABLE];
}

+ (BOOL)recordStartup {
    [self ensureDirectory];
    if ([self recoveryRequested]) return NO;

    NSString *text = [NSString stringWithContentsOfFile:IPC_SHELL_CRASHES
                                               encoding:NSUTF8StringEncoding
                                                  error:NULL];
    NSInteger count = [text integerValue];
    count++;
    [[NSString stringWithFormat:@"%d", (int)count]
        writeToFile:IPC_SHELL_CRASHES atomically:YES
           encoding:NSUTF8StringEncoding error:NULL];

    if (count >= 2) {
        [@"1" writeToFile:IPC_SHELL_DISABLE atomically:YES
                 encoding:NSUTF8StringEncoding error:NULL];
        return NO;
    }
    return YES;
}

+ (void)recordHealthy {
    [[NSFileManager defaultManager] removeItemAtPath:IPC_SHELL_CRASHES error:NULL];
}

+ (void)markCleanExit {
    [self recordHealthy];
}

// Write the disable flag so the wrapper (and any future boot) selects the
// stock SpringBoard binary.
+ (void)requestStockFallback {
    [self ensureDirectory];
    [@"1" writeToFile:IPC_SHELL_DISABLE atomically:YES
             encoding:NSUTF8StringEncoding error:NULL];
}

@end
