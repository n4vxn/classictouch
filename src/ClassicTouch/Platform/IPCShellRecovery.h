#import <Foundation/Foundation.h>

// Safety net for the ClassicTouch Shell. The launcher wrapper checks the "disable"
// flag and execs stock SpringBoard instead of ClassicTouch. The app increments
// a crash counter at startup and marks itself healthy after a short run; three
// early starts in a row create the disable flag.
//
// It also publishes files for the root supervisor daemon:
//   shell-healthy    epoch when the UI finished starting (once per launch)
//   shell-heartbeat  epoch rewritten every few seconds from the main run loop
//   request-stock/resume/reboot/poweroff  privileged UI requests (see
//   docs/ARCHITECTURE.md)
// A stale heartbeat means the main thread is hung, even though the process is
// still alive, which is something the crash counter alone cannot detect.
@interface IPCShellRecovery : NSObject
+ (BOOL)recordStartup;
+ (void)recordHealthy;
+ (void)markCleanExit;
// Mark the shell as intentionally asleep (display blank, no audio). The
// supervisor ignores a stale heartbeat while this marker is current.
+ (void)noteSleeping;
+ (void)noteAwake;
+ (void)requestStockFallback;
+ (BOOL)recoveryRequested;
+ (void)startHeartbeat;
+ (void)stopHeartbeat;
// Ask the root supervisor to restart/power off the device, or to switch back
// to ClassicTouch Shell from stock SpringBoard. The app runs as mobile, so these are
// request files rather than privileged syscalls.
+ (void)requestReboot;
+ (void)requestPowerOff;
+ (void)requestReturnToShell;
// Exit to real stock SpringBoard (full stock launchd job, all its services).
+ (void)requestStockMode;
@end
