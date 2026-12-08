#import <Foundation/Foundation.h>
#import <mach/mach.h>

// Synthetic touch injection for iOS 3.1.3.
//
// On 3.x SpringBoard is the HID server: an app that owns the HID event system
// (IPCHIDSystem) may also inject GSEvents back into the UI. This class emits the
// same bytes stock SpringBoard builds in sub_411CC and hands them to
// GSSendEvent/GSSendSystemEvent, so touches can be replayed or synthesized
// without IOHIDEventSystemSetProperty hacks.
//
// The record layout is the one already validated by tools/sendtouch.c:
//
//   record (52 bytes / 0x34)
//     +0x00  u32   type            0xBB9 (touch)
//     +0x04  u32   subtype         0
//     +0x08  float start x
//     +0x0C  float start y
//     +0x10  float x
//     +0x14  float y
//     +0x18  u32   touch state    6 for up, 0 otherwise
//     +0x20  u32   window context 0 = frontmost (captured value 0x167)
//     +0x24  u32   hand info      0x2b7020 on iPod1,1
//     +0x2C  u32   display id     0x2a3 on iPod1,1
//     +0x30  u32   payload length  0x24 + 24 * fingerCount
//     +0x34  payload
//              +0x00 u8  phase
//              +0x06 u16 finger count (little endian)
//              +0x04 u32 0x10001 down/up, 0x1 moved
//              +0x20 u8  event mask
//              +0x21 u8  finger count
//              +0x24 ... fingerCount * 24-byte finger records
//                        +0x00 u8  path index
//                        +0x01 u8  identity
//                        +0x02 u8  flags (1 down, 2 move, 3 up)
//                        +0x0C float x
//                        +0x10 float y
//                        +0x14 u32  hand info
//
// GraphicsServices is loaded with dlopen/dlsym; the private framework is never
// linked, so the binary still runs if the framework is absent.

// Phase values are the working hypothesis taken from SpringBoard 3.1.3
// sub_411CC. They may need per-device/per-OS tuning: Down/Up are confirmed by
// tools/sendtouch.c producing real taps on 3.1.3, Moved and Cancelled are
// inferred and are the first thing to re-check on hardware.
typedef enum {
    IPCTouchPhaseDown = 0,
    IPCTouchPhaseUp = 1,
    IPCTouchPhaseMoved = 6,
    IPCTouchPhaseCancelled = 2
} IPCTouchPhase;

@interface IPCGSEventPump : NSObject {
    mach_port_t _systemEventPort;

    // Pending tap state. tapAtX:y: stages the sequence on the run loop instead
    // of blocking the caller with usleep.
    float _tapX;
    float _tapY;
    NSInteger _tapFinger;
    BOOL _tapPending;
}

+ (IPCGSEventPump *)shared;

// Send one finger's phase. finger is the path index/identity written into the
// finger record; 0 is the primary finger and matches tools/sendtouch.c.
@property (nonatomic, assign) unsigned int handInfo;

- (void)sendTouchAtX:(float)x y:(float)y phase:(IPCTouchPhase)phase
              finger:(NSInteger)finger;

// Multi-touch hook: count fingers, xs/ys indexed [0, count). Currently the
// shell only needs one, but the record and payload are built for N.
- (void)sendTouchesAtX:(const float *)xs y:(const float *)ys
                 count:(NSUInteger)count phase:(IPCTouchPhase)phase;

// Down, a 1 px move, then up, mirroring the "full tap" branch of sendtouch.c.
// The move and up are scheduled on the main run loop (~30 ms apart).
- (void)tapAtX:(float)x y:(float)y;

// PurpleSystemEventPort, resolved lazily. MACH_PORT_NULL when GraphicsServices
// or the name is unavailable.
- (mach_port_t)systemEventPort;

@end
