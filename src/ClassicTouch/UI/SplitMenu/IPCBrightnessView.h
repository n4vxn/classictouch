#import <UIKit/UIKit.h>

// Display-only brightness page. The root adjusts `brightness` from the click
// wheel; this view draws the same Classic light theme as the rest of Settings.
@interface IPCBrightnessView : UIView {
    CGFloat _brightness;
}
@property (nonatomic, assign) CGFloat brightness;
@end
