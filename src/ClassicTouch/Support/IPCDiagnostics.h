#import <Foundation/Foundation.h>

// Lightweight, gated diagnostics.
//
// Release builds are silent by default. Create
// /var/mobile/Library/ClassicTouch/debug (or /Library/ClassicTouch/debug) and
// relaunch to write /tmp/classictouch.log. The log is capped so it cannot grow
// without bound if someone leaves the flag in place.
//
// Keep IPCLog calls to lifecycle events and one-shot warnings. Do not log
// per-touch or per-audio-sample work; the logger opens a file handle.
BOOL IPCDebugEnabled(void);
void IPCLog(NSString *message);
