#import <Foundation/Foundation.h>

// Owns the IOHIDEventSystem on iOS 3-5. SpringBoard is the HID server on these
// versions, so the shell must create and open the event system itself or it
// receives no touch/button input at all.
//
// Usage fields and event types come from SpringBoard 3.1.3:
//   sub_4277C  IOHIDEventSystemCreate/Open
//   sub_42380  event type switch (keyboard=3, digitizer=11)
//   sub_41DAC  keyboard usage decode (Consumer page 0x0C)
//   sub_411CC  digitizer -> GSEvent
//   sub_3FA2C  IOHIDEventSystemSetProperty("DisplayBrightness", ...)

extern NSString *const IPCHIDTouchNotification;

// Hot-path logging is off by default. Create this file to trace raw HID
// events while diagnosing input; remove it to return to normal.
//   /var/mobile/Library/ClassicTouch/hid-debug
BOOL IPCHIDDebugEnabled(void);
// Raw digitizer tracing is much heavier (two log writes per HID sample) and is
// only enabled by a separate hid-trace file, so normal button debugging does
// not make the wheel lag.
BOOL IPCHIDTraceEnabled(void);

typedef enum {
    IPCHIDButtonMenuDown = 0,
    IPCHIDButtonMenuUp,
    IPCHIDButtonLockDown,
    IPCHIDButtonLockUp,
    IPCHIDButtonVolumeUp,
    IPCHIDButtonVolumeDown,
    IPCHIDButtonHeadset,
    IPCHIDButtonRinger
} IPCHIDButton;

@class IPCHIDSystem;

@protocol IPCHIDSystemDelegate <NSObject>
- (void)hidSystem:(IPCHIDSystem *)system button:(IPCHIDButton)button down:(BOOL)down;
- (void)hidSystem:(IPCHIDSystem *)system digitizerTouches:(NSInteger)count
                x:(float)x y:(float)y phase:(int)phase handInfo:(unsigned int)handInfo;
@end

@interface IPCHIDSystem : NSObject {
@public
    void *_system;
@protected
    id<IPCHIDSystemDelegate> _delegate;
    BOOL _running;
    BOOL _fingerDown;
}
+ (IPCHIDSystem *)shared;

- (BOOL)startWithDelegate:(id<IPCHIDSystemDelegate>)delegate;
- (void)stop;
- (BOOL)isRunning;

// Backlight is a HID system property, not a GraphicsServices call.
- (void)setDisplayBrightness:(float)level;
- (void)setDisplayBrightnessFactor:(float)level;
@end
