#import <Foundation/Foundation.h>

// Safety net for the Stage 2 shell. The launcher wrapper checks the "disable"
// flag and execs stock SpringBoard instead of ClassicTouch. The app increments
// a crash counter at startup and marks itself healthy after a short run; two
// early exits in a row create the disable flag.
@interface IPCShellRecovery : NSObject
+ (BOOL)recordStartup;
+ (void)recordHealthy;
+ (void)markCleanExit;
+ (void)requestStockFallback;
+ (BOOL)recoveryRequested;
@end
