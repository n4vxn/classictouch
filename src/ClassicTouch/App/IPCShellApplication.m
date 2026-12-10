#import "IPCShellApplication.h"
#import "IPCShellHost.h"
#import "IPCMediaLibrary.h"
#import "IPCCommon.h"
#import <dlfcn.h>

// UIKit dispatches hardware GSEvents onto the principal UIApplication instance.
// On 3.1.3 these methods are no-ops in UIKit and exist only as override points,
// so the shell supplies the behaviour. The HID path in IPCHIDSystem drives the
// same runtime directly; these selectors cover events that arrive as GSEvents
// from other processes (for example GSEventLockDevice / GSEventSetBacklight*).
@implementation IPCShellApplication

static BOOL IPCIsShellMode(void) {
    return [[[NSProcessInfo processInfo] arguments] containsObject:@"--shell"];
}

// Every UIApplication registers PurpleSystemEventPort when this returns YES.
// That is correct only for the system app replacing SpringBoard; a normal
// standalone app must leave the port to SpringBoard or UIKit aborts on launch.
+ (BOOL)registerForSystemEvents { return IPCIsShellMode(); }
+ (BOOL)rendersLocally { return IPCIsShellMode(); }

- (void)menuButtonUp:(id)event {
    (void)event;
    [[IPCShellRuntime shared] menuButtonTap];
}

- (void)_menuButtonWasHeld {
    [[IPCShellRuntime shared] menuButtonHeld];
}

- (void)lockButtonDown:(id)event {
    (void)event;
    [[IPCShellRuntime shared] lockButtonDown];
}

- (void)lockButtonUp:(id)event {
    (void)event;
    [[IPCShellRuntime shared] lockButton];
}

- (void)lockButtonWasHeld {
    [[IPCShellRuntime shared] lockButtonHeld];
}

- (void)lockDevice:(id)event {
    (void)event;
    // This is UIKit's auto-lock notification, not the hardware lock button.
    // While the panel is already blank (possibly system-asleep) it must be a
    // no-op: treating it as a press would wake the device on its own idle
    // timer and defeat idle sleep. A real button press arrives via the HID
    // lockButtonDown/Up path.
    if ([[IPCShellRuntime shared] isScreenOn])
        [[IPCShellRuntime shared] lockButton];
}

- (void)volumeChanged:(id)event {
    // The 1G has no hardware volume buttons. On later iPods the event carries
    // the direction; the HID path normalises it.
    (void)event;
    [[IPCShellRuntime shared] volumeChanged:1];
}

- (void)setBacklightLevel:(float)level {
    [[[IPCShellRuntime shared] powerDisplayDriver] setBacklightLevel:level];
}

- (void)setBacklightFactor:(float)level {
    [[[IPCShellRuntime shared] powerDisplayDriver] setBacklightLevel:level];
}

- (void)resetIdleTimer {
    [[[IPCShellRuntime shared] powerDisplayDriver] resetIdleTimer];
}

- (void)powerDown {
    [[[IPCShellRuntime shared] powerDisplayDriver] halt];
}

- (void)reboot {
    [[[IPCShellRuntime shared] powerDisplayDriver] reboot];
}

@end
