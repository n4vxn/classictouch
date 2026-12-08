#import "IPCDiagnostics.h"

#include <unistd.h>
#include <sys/stat.h>

#define IPCLogPath "/tmp/classictouch.log"
#define IPCLogMaxBytes (256 * 1024)

// The class exists only to give @synchronized a stable lock object.
@interface IPCDiagnostics : NSObject
+ (void)append:(NSString *)message;
@end

@implementation IPCDiagnostics

+ (void)append:(NSString *)message {
    @synchronized(self) {
        struct stat st;
        if (stat(IPCLogPath, &st) == 0 && st.st_size > IPCLogMaxBytes)
            truncate(IPCLogPath, 0);

        NSString *path = [NSString stringWithUTF8String:IPCLogPath];
        NSString *line = [message stringByAppendingString:@"\n"];
        NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
        if (!handle) {
            [line writeToFile:path atomically:YES
                     encoding:NSUTF8StringEncoding error:NULL];
        } else {
            [handle seekToEndOfFile];
            [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
            [handle closeFile];
        }
    }
}

@end

BOOL IPCDebugEnabled(void) {
    static int enabled = -1;
    if (enabled < 0) {
        enabled = (access("/var/mobile/Library/ClassicTouch/debug", F_OK) == 0 ||
                   access("/Library/ClassicTouch/debug", F_OK) == 0);
    }
    return enabled != 0;
}

void IPCLog(NSString *message) {
    if (!IPCDebugEnabled() || ![message length]) return;
    [IPCDiagnostics append:message];
}
