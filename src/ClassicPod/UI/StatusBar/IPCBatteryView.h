#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

// The 26x12 status-bar battery used by the Classic status header.
// The cap/terminal is part of the design, so the view is intentionally 26 pt
// wide while the gradient cavity is 21 pt wide at (1,1).
@interface IPCBatteryView : UIView {
    CAGradientLayer *_fillLayer;
    CAShapeLayer *_boltLayer;
    float _level;
    BOOL _charging;
}

// Clamps level to 0..1. Fills green normally, red at <= 20% while discharging.
// Shows the bolt overlay whenever charging is YES.
- (void)setBatteryLevel:(float)level charging:(BOOL)charging;
- (float)batteryLevel;
- (BOOL)isCharging;

@end
