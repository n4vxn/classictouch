#import <Foundation/Foundation.h>

// Safety net for the Stage 2 shell. The launcher wrapper checks the "disable"
// flag and execs stock SpringBoard instead of ClassicTouch. The app increments
// a crash counter at startup and marks itself healthy after a short run; two
// early exits in a row create the disable flag.
//
// It also publishes two files for the root supervisor daemon:
//   shell-healthy    epoch when the UI finished starting (once per launch)
//   shell-heartbeat  epoch rewritten every few seconds from the main run loop
// A stale heartbeat means the main thread is hung, even though the process is
// still alive, which is something the crash counter alone cannot detect.
@interface IPCShellRecovery : NSObject
+ (BOOL)recordStartup;
+ (void)recordHealthy;
+ (void)markCleanExit;
+ (void)requestStockFallback;
+ (BOOL)recoveryRequested;
+ (void)startHeartbeat;
+ (void)stopHeartbeat;
@end
