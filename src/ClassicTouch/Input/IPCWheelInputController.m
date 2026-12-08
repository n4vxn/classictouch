#import "IPCWheelInputController.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import "IPCHIDSystem.h"
#import "IPCSettings.h"
#import <math.h>

// A tap may wander a little; beyond this it is a drag, even if it never
// crosses a detent.
static const float kIPCTapSlop = 12.0f;
// Mid-ring radius as a fraction of the wheel radius. Used to make the same
// finger travel scroll the same amount near the inner and outer edge.
static const float kIPCMidRingFactor = 0.68f;
static const float kIPCRadiusMin = 0.75f;
static const float kIPCRadiusMax = 1.25f;

static float IPCDetentForSensitivity(NSInteger sensitivity) {
    switch (sensitivity) {
        case IPCWheelSensitivityVeryLow: return 0.72f;
        case IPCWheelSensitivityLow:     return 0.64f;
        case IPCWheelSensitivityHigh:    return 0.48f;
        default:                         return 0.56f;
    }
}

@implementation IPCWheelInputController

- (id)initWithWheel:(IPCWheelControlView *)wheel
           delegate:(id<IPCWheelInputDelegate>)delegate {
    self = [super init];
    if (self) {
        _wheel = wheel;             // owned by the root view
        _delegate = delegate;       // root view; not retained
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(hidTouch:)
                                                     name:IPCHIDTouchNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (void)stop {
    [[NSNotificationCenter defaultCenter] removeObserver:self
                                                    name:IPCHIDTouchNotification
                                                  object:nil];
}

- (void)setEnabled:(BOOL)enabled { _enabled = enabled; }
- (BOOL)enabled { return _enabled; }

- (void)resetState {
    _valid = NO;
    _ring = NO;
    _hadMove = NO;
    _dragMarked = NO;
    _accum = 0.0f;
}

- (void)hidTouch:(NSNotification *)note {
    if (!_enabled || !_wheel) return;

    NSDictionary *info = [note userInfo];
    float x = [[info objectForKey:@"x"] floatValue];
    float y = [[info objectForKey:@"y"] floatValue];
    int phase = [[info objectForKey:@"phase"] intValue];
    CGPoint p = CGPointMake(x, y);

    // A touch on a blanked/dimmed screen only wakes it; the waking sample is
    // swallowed so it cannot trigger a wheel zone.
    if ([_delegate wheelInputShouldConsumeForWake]) return;

    if (phase == 0) {
        [self beginAtPoint:p];
    } else if (phase == 1) {
        [self endAtPoint:p];
    } else if (phase == 6) {
        [self moveToPoint:p];
    }
}

- (void)beginAtPoint:(CGPoint)p {
    _down = p;
    _last = p;
    _hadMove = NO;
    _dragMarked = NO;
    _accum = 0.0f;

    // Only a touch that starts on the wheel can tap/scroll. A centre-button
    // touch may tap Select but must not rotate the wheel.
    IPCWheelZone zone = [_wheel zoneForHIDPoint:p];
    _valid = (zone != IPCWheelZoneNone);
    _ring = (zone != IPCWheelZoneNone && zone != IPCWheelZoneSelect);

    CGRect wr = [_wheel wheelRect];
    _center = [_wheel convertPoint:
        CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr)) toView:nil];
    _wheelRadius = wr.size.width * 0.5f;

    [_wheel showHIDPressAtPoint:p];
}

- (void)endAtPoint:(CGPoint)p {
    IPCWheelZone zone = [_wheel zoneForHIDPoint:p];
    BOOL tap = (_valid && !_hadMove && zone != IPCWheelZoneNone);

    [_wheel clearHIDPress];
    if (tap) {
        [[IPCFeedback shared] playButtonUp];
        [_delegate wheelInputDidTapZone:zone];
    }
    [self resetState];
}

- (void)moveToPoint:(CGPoint)p {
    if (!_ring) return;

    // The centre button is not a scroll surface. Once a ring drag starts,
    // drifting slightly outside the ring continues to scroll instead of
    // sticking at the edge.
    IPCWheelZone zone = [_wheel zoneForHIDPoint:p];
    if (zone == IPCWheelZoneSelect) {
        _last = p;
        return;
    }

    if (!_hadMove && hypotf(p.x - _down.x, p.y - _down.y) > kIPCTapSlop)
        _hadMove = YES;
    if (!_dragMarked) {
        _dragMarked = YES;
        [_wheel clearHIDPress];
    }

    float a1 = atan2f(_last.y - _center.y, _last.x - _center.x);
    float a2 = atan2f(p.y - _center.y, p.x - _center.x);
    float delta = a2 - a1;
    if (delta > (float)M_PI) delta -= 2.0f * (float)M_PI;
    if (delta < -(float)M_PI) delta += 2.0f * (float)M_PI;
    _last = p;

    // Normalise by the radius the finger is tracing. Without this the same
    // movement is fast near the centre and slow near the rim, which feels like
    // "sometimes it goes too much, sometimes not".
    float ref = _wheelRadius * kIPCMidRingFactor;
    if (ref < 1.0f) ref = 1.0f;
    float radius = hypotf(p.x - _center.x, p.y - _center.y);
    float norm = radius / ref;
    if (norm < kIPCRadiusMin) norm = kIPCRadiusMin;
    if (norm > kIPCRadiusMax) norm = kIPCRadiusMax;
    _accum += delta * norm;

    float detent = IPCDetentForSensitivity(_wheel.sensitivity);
    while (_accum >= detent) {
        _hadMove = YES;
        [_delegate wheelInputDidScrollForward];
        _accum -= detent;
    }
    while (_accum <= -detent) {
        _hadMove = YES;
        [_delegate wheelInputDidScrollBackward];
        _accum += detent;
    }
}

@end
