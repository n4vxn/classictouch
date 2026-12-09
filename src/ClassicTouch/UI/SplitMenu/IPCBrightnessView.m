#import "IPCBrightnessView.h"
#import "IPCClassicTheme.h"

// The pane below the Classic status bar. The parent canvas already draws the
// header ("Brightness"), so this view only shows the value and the slider.

@implementation IPCBrightnessView

@synthesize brightness = _brightness;

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.opaque = YES;
        self.userInteractionEnabled = NO;
        _brightness = 1.0f;
    }
    return self;
}

- (void)setBrightness:(CGFloat)value {
    if (value < 0.0f) value = 0.0f;
    if (value > 1.0f) value = 1.0f;
    if (value == _brightness) return;
    _brightness = value;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    CGRect b = self.bounds;
    [[UIColor whiteColor] setFill];
    UIRectFill(b);

    // Percentage, like the Classic volume/brightness screens.
    UIFont *valueFont = [UIFont boldSystemFontOfSize:30.0f];
    [[IPCClassicTheme textDark] set];
    NSString *value = [NSString stringWithFormat:@"%d%%",
                       (int)(_brightness * 100.0f + 0.5f)];
    [value drawInRect:CGRectMake(0.0f, b.size.height * 0.16f, b.size.width, 38.0f)
             withFont:valueFont
        lineBreakMode:UILineBreakModeTailTruncation
            alignment:UITextAlignmentCenter];

    // Track.
    CGFloat trackW = b.size.width - 72.0f;
    CGFloat trackX = 36.0f;
    CGFloat trackH = 10.0f;
    CGFloat trackY = b.size.height * 0.50f;
    CGRect track = CGRectMake(trackX, trackY, trackW, trackH);

    [IPCClassicTheme roundedRectInContext:ctx rect:track radius:5.0f
                                    color:[IPCClassicTheme rgb:196 g:199 b:203]];
    CGContextSetStrokeColorWithColor(ctx, [IPCClassicTheme headerLine].CGColor);
    CGContextSetLineWidth(ctx, 1.0f);
    CGContextStrokeRect(ctx, track);

    // Filled portion uses the Classic selection gradient.
    CGFloat filled = trackW * _brightness;
    if (filled > 0.5f) {
        CGRect fill = CGRectMake(trackX, trackY, filled, trackH);
        CGContextSaveGState(ctx);
        CGContextAddRect(ctx, fill);
        CGContextClip(ctx);
        [IPCClassicTheme gradient3InContext:ctx rect:fill
                                        top:[IPCClassicTheme selectionTop]
                                     middle:[IPCClassicTheme rgb:51 g:156 b:221]
                                     bottom:[IPCClassicTheme selectionBottom]
                                 middleStop:0.4f];
        CGContextRestoreGState(ctx);
    }

    // Knob.
    CGFloat knobD = 22.0f;
    CGFloat knobX = trackX + filled - knobD * 0.5f;
    if (knobX < trackX - knobD * 0.5f) knobX = trackX - knobD * 0.5f;
    if (knobX > trackX + trackW - knobD * 0.5f)
        knobX = trackX + trackW - knobD * 0.5f;
    CGRect knob = CGRectMake(knobX, trackY + trackH * 0.5f - knobD * 0.5f,
                             knobD, knobD);
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(ctx, knob);
    CGContextSetStrokeColorWithColor(ctx, [IPCClassicTheme panelBorder].CGColor);
    CGContextSetLineWidth(ctx, 1.5f);
    CGContextStrokeEllipseInRect(ctx, knob);

    // Hints.
    UIFont *hintFont = [IPCClassicTheme rowSmallFont];
    [[IPCClassicTheme dim] set];
    [@"Turn the click wheel to adjust" drawInRect:
        CGRectMake(0.0f, b.size.height * 0.68f, b.size.width, 18.0f)
             withFont:hintFont
        lineBreakMode:UILineBreakModeTailTruncation
            alignment:UITextAlignmentCenter];
    [@"Press MENU or SELECT to go back" drawInRect:
        CGRectMake(0.0f, b.size.height * 0.74f, b.size.width, 18.0f)
             withFont:hintFont
        lineBreakMode:UILineBreakModeTailTruncation
            alignment:UITextAlignmentCenter];
}

@end
