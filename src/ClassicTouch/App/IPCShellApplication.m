#import "IPCShellApplication.h"
#import "IPCShellHost.h"

@implementation IPCShellApplication

- (void)menuButtonUp:(id)event {
    [[IPCShellRuntime shared] menuButtonTap];
}

- (void)_menuButtonWasHeld {
    [[IPCShellRuntime shared] menuButtonHeld];
}

- (void)lockButtonUp:(id)event {
    [[IPCShellRuntime shared] lockButton];
}

- (void)lockButtonWasHeld {
    [[IPCShellRuntime shared] lockButtonHeld];
}

- (void)volumeChanged:(id)event {
    // The 1G has no hardware volume buttons. On later iPods this event also
    // carries the direction; the shell host normalises it once the exact
    // GSEvent layout is confirmed.
    [[IPCShellRuntime shared] volumeChanged:1];
}

@end
