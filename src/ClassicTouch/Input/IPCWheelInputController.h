#import <Foundation/Foundation.h>
#import "IPCWheelControlView.h"

// Translates the raw HID touch stream into wheel semantics:
//   down    -> show the press zone
//   move    -> accumulate rotation, normalise by finger radius, emit detents
//   up      -> tap the zone, or finish a drag/scroll
//
// The shell receives touch samples from IPCHIDSystem on the HID thread; the
// runtime bridge coalesces them and posts IPCHIDTouchNotification on the main
// run loop. This controller observes that notification, so all UI work happens
// on the main thread.
//
// A future model/OS backend only needs to deliver the same three phases
// (down/move/up with window coordinates) and can reuse this controller.
@class IPCWheelInputController;

@protocol IPCWheelInputDelegate <NSObject>
// Called before handling each sample. Return YES when the sample only woke a
// blanked screen and must be swallowed.
- (BOOL)wheelInputShouldConsumeForWake;
- (void)wheelInputDidScrollForward;
- (void)wheelInputDidScrollBackward;
- (void)wheelInputDidTapZone:(IPCWheelZone)zone;
@end

@interface IPCWheelInputController : NSObject {
    IPCWheelControlView *_wheel;
    id<IPCWheelInputDelegate> _delegate;
    BOOL _enabled;
    CGPoint _last;
    CGPoint _down;
    CGPoint _center;
    float _wheelRadius;
    BOOL _valid;
    BOOL _ring;
    BOOL _hadMove;
    BOOL _dragMarked;
    float _accum;
}

- (id)initWithWheel:(IPCWheelControlView *)wheel
           delegate:(id<IPCWheelInputDelegate>)delegate;
// Silent while the UIKit touch path owns the wheel (standalone/overlay mode).
@property (nonatomic, assign) BOOL enabled;
- (void)stop;

@end
