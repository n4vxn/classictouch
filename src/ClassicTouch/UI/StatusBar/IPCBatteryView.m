#import "IPCBatteryView.h"

#define IPC_BATTERY_W 26.0f
#define IPC_BATTERY_H 12.0f
#define IPC_BATTERY_FILL_W 21.0f
#define IPC_BATTERY_FILL_H 10.0f

static UIColor *IPCBatteryRGB(CGFloat r, CGFloat g, CGFloat b) {
    return [UIColor colorWithRed:(r / 255.0f)
                           green:(g / 255.0f)
                            blue:(b / 255.0f)
                           alpha:1.0f];
}

@implementation IPCBatteryView

- (id)initWithFrame:(CGRect)frame {
    CGRect fixed = frame;
    fixed.size.width = IPC_BATTERY_W;
    fixed.size.height = IPC_BATTERY_H;
    self = [super initWithFrame:fixed];
    if (self) [self commonInit];
    return self;
}

- (id)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) [self commonInit];
    return self;
}

- (void)commonInit {
    _level = 1.0f;
    _charging = NO;

    self.backgroundColor = [UIColor clearColor];
    self.opaque = NO;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = NO;


    _fillLayer = [[CAGradientLayer alloc] init];
    _fillLayer.anchorPoint = CGPointMake(0.0f, 0.0f);
    _fillLayer.position = CGPointMake(1.0f, 1.0f);
    _fillLayer.bounds = CGRectMake(0.0f, 0.0f, IPC_BATTERY_FILL_W, IPC_BATTERY_FILL_H);
    _fillLayer.startPoint = CGPointMake(0.5f, 0.0f);
    _fillLayer.endPoint = CGPointMake(0.5f, 1.0f);
    _fillLayer.locations = [NSArray arrayWithObjects:
                            [NSNumber numberWithFloat:0.0f],
                            [NSNumber numberWithFloat:0.55f],
                            [NSNumber numberWithFloat:1.0f], nil];
    [self.layer addSublayer:_fillLayer];

    // Simple lightning bolt: white face with a dark hairline so it reads on
    // both green and red fills.
    _boltLayer = [[CAShapeLayer alloc] init];
    _boltLayer.frame = CGRectMake(8.0f, 1.5f, 8.0f, 9.0f);
    _boltLayer.fillColor = [UIColor whiteColor].CGColor;
    _boltLayer.strokeColor = [[UIColor colorWithWhite:0.10f alpha:0.9f] CGColor];
    _boltLayer.lineWidth = 0.8f;
    _boltLayer.lineJoin = kCALineJoinMiter;
    _boltLayer.hidden = YES;
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, 4.8f, 0.0f);
    CGPathAddLineToPoint(path, NULL, 1.2f, 5.1f);
    CGPathAddLineToPoint(path, NULL, 3.7f, 5.1f);
    CGPathAddLineToPoint(path, NULL, 2.2f, 9.0f);
    CGPathAddLineToPoint(path, NULL, 7.4f, 3.7f);
    CGPathAddLineToPoint(path, NULL, 4.4f, 3.7f);
    CGPathCloseSubpath(path);
    _boltLayer.path = path;
    CGPathRelease(path);
    [self.layer addSublayer:_boltLayer];

    [self setBatteryLevel:1.0f charging:NO];
}

- (void)dealloc {
    [_fillLayer release];
    [_boltLayer release];
    [super dealloc];
}

- (void)setBatteryLevel:(float)level charging:(BOOL)charging {
    if (level != level) level = 0.0f; // NaN guard
    if (level < 0.0f) level = 0.0f;
    if (level > 1.0f) level = 1.0f;

    _level = level;
    _charging = charging;

    CGFloat fillW = roundf(IPC_BATTERY_FILL_W * level);
    if (level > 0.01f && fillW < 2.0f) fillW = 2.0f;

    NSArray *colors = nil;
    if (level <= 0.20f && !charging) {
        colors = [NSArray arrayWithObjects:
                  (id)IPCBatteryRGB(249, 122, 112).CGColor,
                  (id)IPCBatteryRGB(214, 46, 36).CGColor,
                  (id)IPCBatteryRGB(158, 20, 15).CGColor, nil];
    } else {
        colors = [NSArray arrayWithObjects:
                  (id)IPCBatteryRGB(180, 240, 132).CGColor,
                  (id)IPCBatteryRGB(82, 184, 40).CGColor,
                  (id)IPCBatteryRGB(45, 125, 14).CGColor, nil];
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fillLayer.bounds = CGRectMake(0.0f, 0.0f, fillW, IPC_BATTERY_FILL_H);
    _fillLayer.colors = colors;
    _boltLayer.hidden = !charging;
    [CATransaction commit];
}

- (float)batteryLevel {
    return _level;
}

- (BOOL)isCharging {
    return _charging;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    // Gray recessed cavity, sharp border and terminal nub.
    CGContextSetFillColorWithColor(ctx,
        [UIColor colorWithRed:0.46f green:0.48f blue:0.50f alpha:1.0f].CGColor);
    CGContextFillRect(ctx, CGRectMake(1.0f, 1.0f, 21.0f, 10.0f));

    CGContextSetStrokeColorWithColor(ctx,
        [UIColor colorWithRed:0.33f green:0.35f blue:0.37f alpha:1.0f].CGColor);
    CGContextSetLineWidth(ctx, 1.0f);
    CGContextStrokeRect(ctx, CGRectMake(0.5f, 0.5f, 22.5f, 11.0f));

    CGContextSetFillColorWithColor(ctx,
        [UIColor colorWithRed:0.33f green:0.35f blue:0.37f alpha:1.0f].CGColor);
    CGContextFillRect(ctx, CGRectMake(23.5f, 3.5f, 2.2f, 5.0f));
}

@end
