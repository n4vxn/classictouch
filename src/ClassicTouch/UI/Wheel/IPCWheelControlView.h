#import <UIKit/UIKit.h>

@class IPCWheelControlView;
@class CALayer;

typedef enum {
    IPCWheelZoneNone = 0,
    IPCWheelZoneMenu,
    IPCWheelZoneSelect,
    IPCWheelZonePrevious,
    IPCWheelZoneNext,
    IPCWheelZonePlayPause
} IPCWheelZone;

@protocol IPCWheelControlDelegate <NSObject>
- (void)wheelDidRotateForward:(IPCWheelControlView *)wheel;
- (void)wheelDidRotateBackward:(IPCWheelControlView *)wheel;
- (void)wheelDidTapMenu:(IPCWheelControlView *)wheel;
@optional
- (void)wheelDidLongPressMenu:(IPCWheelControlView *)wheel;
- (void)wheelDidLongPressSelect:(IPCWheelControlView *)wheel;
- (void)wheelDidLongPressPrevious:(IPCWheelControlView *)wheel;
- (void)wheelDidLongPressNext:(IPCWheelControlView *)wheel;
- (void)wheelDidEndLongPress:(IPCWheelControlView *)wheel;
- (void)wheelDidRotateByFraction:(CGFloat)fraction;
- (void)wheelDidEndRotation;
@required
- (void)wheelDidTapSelect:(IPCWheelControlView *)wheel;
- (void)wheelDidTapPlayPause:(IPCWheelControlView *)wheel;
- (void)wheelDidTapPrevious:(IPCWheelControlView *)wheel;
- (void)wheelDidTapNext:(IPCWheelControlView *)wheel;
@end

// A silver click wheel. It draws itself and owns all touch
// handling; the delegate only receives the resulting click-wheel actions.
@interface IPCWheelControlView : UIView {
    id<IPCWheelControlDelegate> _delegate;

    BOOL _darkTheme;
    NSInteger _wheelSize;          // 0 = small, 1 = medium, 2 = large
    NSInteger _sensitivity;        // 0 = very low, 1 = low, 2 = medium, 3 = high
    CGFloat _centerButtonRatio;    // center button diameter / view width

    CGPoint _touchStart;
    CGPoint _touchLast;
    CGPoint _hidLastPoint;
    NSTimeInterval _touchStartTime;
    NSTimeInterval _lastRotationTime;
    BOOL _trackingWheel;
    BOOL _didDrag;
    BOOL _longPressFired;
    BOOL _continuous;
    BOOL _continuousMoved;
    NSTimer *_menuLongTimer;
    IPCWheelZone _activePressZone;
    CALayer *_centerPressLayer;
    CALayer *_cardinalPressLayer;
}

@property (nonatomic, assign) id<IPCWheelControlDelegate> delegate;

// Continuous ring reporting for cover flow (fractional cover steps).
@property (nonatomic, assign) BOOL continuous;

// Light silver wheel by default; set YES for the black-device palette.
@property (nonatomic, assign) BOOL darkTheme;

// 0 small (0.45 of the view width), 1 medium (0.61), 2 large (0.80).
// Changing this also selects the matching default center-button ratio.
@property (nonatomic, assign) NSInteger wheelSize;

// 0 = very low, 1 = low, 2 = medium (default), 3 = high.
@property (nonatomic, assign) NSInteger sensitivity;

// Center button diameter as a fraction of the view width. Defaults to
// 0.15 / 0.2175 / 0.30 for small / medium / large wheels.
@property (nonatomic, assign) CGFloat centerButtonRatio;

// Direct HID drag feed for the shell replacement, where UIKit does not
// deliver touchesMoved for synthetic GSEvents. Point is in window coords.
- (void)moveHIDTouchToPoint:(CGPoint)windowPoint;

// The HID bridge uses this so a scroll does not end as a cardinal tap.
- (void)markHIDDrag;

// Direct HID input for the shell. These bypass UIKit's deferred touch queue.
- (IPCWheelZone)zoneForHIDPoint:(CGPoint)windowPoint;
- (void)showHIDPressAtPoint:(CGPoint)windowPoint;
// Wheel geometry in this view's coordinates. The shell uses the centre and
// radius to normalise rotation so the same finger travel scrolls the same
// amount near the inner or outer edge of the ring.
- (CGRect)wheelRect;
- (void)tapHIDAtPoint:(CGPoint)windowPoint;
- (void)clearHIDPress;

@end
