#ifndef IPC_COMMON_H
#define IPC_COMMON_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreGraphics/CoreGraphics.h>
#import "IPCDiagnostics.h"

// The Classic 6G screen design space. Everything is laid out in these points and
// scaled to the actual viewport (1:1 on the Touch 1G, 1.5x/2x on larger devices).
#define IPC_CLASSIC_W 320.0f
#define IPC_CLASSIC_H 288.0f
#define IPC_STATUS_H 24.0f
#define IPC_ROW_H 24.0f
#define IPC_MENU_W 192.0f
#define IPC_PANE_X IPC_MENU_W
#define IPC_PANE_W (IPC_CLASSIC_W - IPC_MENU_W)
#define IPC_WHEEL_OVERLAP 24.0f
#define IPC_PANE_H (IPC_CLASSIC_H - IPC_WHEEL_OVERLAP)
#define IPC_VISIBLE_ROWS 10

// Reference 54 px artwork rows and 30 px menu rows at 0.8 scale.
#define IPC_LIST_ROW_H 44.0f
#define IPC_TILE_W 44.0f
#define IPC_TILE_GAP 8.0f
#define IPC_LIST_INSET 4.0f
#define IPC_LIST_RIGHT_INSET 6.0f
#define IPC_LIST_ICON_W 14.0f
#define IPC_DURATION_W 30.0f


extern NSString *const IPCAudioStateDidChangeNotification;
extern NSString *const IPCAudioLibraryDidChangeNotification;
extern NSString *const IPCTweakExitNotification;
extern NSString *const IPCTweakShowNotification;
extern NSString *const IPCTweakHideNotification;
extern volatile BOOL IPCHIDDragActive;

// Verbose diagnostics are off by default for release builds. Create this file
// on the device to enable library, event and rotation tracing:
//   /var/mobile/Library/ClassicTouch/debug
BOOL IPCDebugEnabled(void);

// A restored ClassicOS image drops this marker. It lets the SpringBoard host
// change exit behaviour without compiling a second tweak.
static inline BOOL IPCClassicOSMode(void) {
    return [[NSFileManager defaultManager] fileExistsAtPath:@"/Library/ClassicTouch/classicos"];
}

static inline CGFloat IPCClamp(CGFloat v, CGFloat lo, CGFloat hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline CGFloat IPCScaleForRect(CGRect rect) {
    CGFloat sx = rect.size.width / IPC_CLASSIC_W;
    CGFloat sy = rect.size.height / IPC_CLASSIC_H;
    return sx < sy ? sx : sy;
}

#endif
