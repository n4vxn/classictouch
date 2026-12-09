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
//   sub_3FC68  fade engine: "DisplayBrightnessFadePeriod" then
//              "DisplayBrightnessFactorWithFade" (this is the real screen off)

extern NSString *const IPCHIDTouchNotification;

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
// Stock SpringBoard changes the backlight through these two properties: the
// period arms a fade, then the factor-with-fade value drives the transition.
- (void)setDisplayBrightnessFadePeriod:(float)seconds;
- (void)setDisplayBrightnessFactorWithFade:(float)level;
@end
