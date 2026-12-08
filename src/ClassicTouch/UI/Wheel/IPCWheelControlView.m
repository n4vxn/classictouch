#import "IPCWheelControlView.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

extern void IPCLibraryLog(NSString *message);

// Wheel sensitivity (medium): a small rotation fires after the 75 ms
// throttle, a large one fires immediately.
static const CGFloat kIPCWheelSmallThreshold = 4.0f;
static const CGFloat kIPCWheelBigThreshold = 50.0f;
static const NSTimeInterval kIPCWheelThrottle = 0.075;
static const NSTimeInterval kIPCMenuLongPress = 1.0;
static const CGFloat kIPCWheelDragSlop = 8.0f;

static UIColor *IPCWheelColor(CGFloat r, CGFloat g, CGFloat b) {
    return [UIColor colorWithRed:r / 255.0f green:g / 255.0f blue:b / 255.0f alpha:1.0f];
}

static void IPCCopyRGBA(CGColorRef color, CGFloat out[4]) {
    if (!color) {
        out[0] = out[1] = out[2] = 0.0f;
        out[3] = 1.0f;
        return;
    }
    size_t n = CGColorGetNumberOfComponents(color);
    const CGFloat *c = CGColorGetComponents(color);
    if (n >= 4) {
        out[0] = c[0]; out[1] = c[1]; out[2] = c[2]; out[3] = c[3];
    } else if (n == 2) {
        out[0] = out[1] = out[2] = c[0];
        out[3] = c[1];
    } else {
        out[0] = out[1] = out[2] = 0.0f;
        out[3] = 1.0f;
    }
}

static void IPCDrawVerticalGradient(CGContextRef ctx,
                                    CGRect rect,
                                    UIColor *top,
                                    UIColor *bottom) {
    if (rect.size.width <= 0 || rect.size.height <= 0) return;

    CGFloat tc[4], bc[4];
    IPCCopyRGBA([top CGColor], tc);
    IPCCopyRGBA([bottom CGColor], bc);
    CGFloat components[8] = {tc[0], tc[1], tc[2], tc[3],
                             bc[0], bc[1], bc[2], bc[3]};
    CGFloat locations[2] = {0.0f, 1.0f};

    CGContextSaveGState(ctx);
    CGContextAddRect(ctx, rect);
    CGContextClip(ctx);

    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColorComponents(space, components,
                                                                locations, 2);
    if (gradient) {
        CGContextDrawLinearGradient(ctx, gradient,
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                    CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)),
                                    0);
        CGGradientRelease(gradient);
    }
    CGColorSpaceRelease(space);
    CGContextRestoreGState(ctx);
}

static void IPCDrawVerticalGradient3(CGContextRef ctx, CGRect rect,
                                     UIColor *top, UIColor *mid, UIColor *bot,
                                     CGFloat midStop) {
    if (rect.size.width <= 0 || rect.size.height <= 0) return;
    CGFloat tc[4], mc[4], bc[4];
    IPCCopyRGBA([top CGColor], tc);
    IPCCopyRGBA([mid CGColor], mc);
    IPCCopyRGBA([bot CGColor], bc);
    CGFloat comps[12] = {tc[0],tc[1],tc[2],tc[3],
                         mc[0],mc[1],mc[2],mc[3],
                         bc[0],bc[1],bc[2],bc[3]};
    CGFloat locs[3] = {0.0f, midStop, 1.0f};
    CGContextSaveGState(ctx);
    CGContextAddRect(ctx, rect);
    CGContextClip(ctx);
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef g = CGGradientCreateWithColorComponents(space, comps, locs, 3);
    if (g) {
        CGContextDrawLinearGradient(ctx, g,
            CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
            CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)), 0);
        CGGradientRelease(g);
    }
    CGColorSpaceRelease(space);
    CGContextRestoreGState(ctx);
}

static void IPCFillTriangle(CGContextRef ctx, CGPoint a, CGPoint b, CGPoint c) {
    CGContextMoveToPoint(ctx, a.x, a.y);
    CGContextAddLineToPoint(ctx, b.x, b.y);
    CGContextAddLineToPoint(ctx, c.x, c.y);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
}

static void IPCDrawPreviousIcon(CGContextRef ctx, CGRect rect) {
    CGFloat x = rect.origin.x, y = rect.origin.y;
    CGFloat w = rect.size.width, h = rect.size.height;
    CGFloat bar = MAX(1.0f, w * 0.03f);
    CGFloat mid = y + h * 0.5f;
    CGFloat half = w * 0.5f;

    CGContextFillRect(ctx, CGRectMake(x, y, bar, h));
    IPCFillTriangle(ctx, CGPointMake(x + bar, mid),
                    CGPointMake(x + half, y), CGPointMake(x + half, y + h));
    IPCFillTriangle(ctx, CGPointMake(x + half, mid),
                    CGPointMake(x + w, y), CGPointMake(x + w, y + h));
}

static void IPCDrawNextIcon(CGContextRef ctx, CGRect rect) {
    CGFloat x = rect.origin.x, y = rect.origin.y;
    CGFloat w = rect.size.width, h = rect.size.height;
    CGFloat bar = MAX(1.0f, w * 0.03f);
    CGFloat mid = y + h * 0.5f;
    CGFloat half = w * 0.5f;

    CGContextFillRect(ctx, CGRectMake(x + w - bar, y, bar, h));
    IPCFillTriangle(ctx, CGPointMake(x + half, mid),
                    CGPointMake(x, y), CGPointMake(x, y + h));
    IPCFillTriangle(ctx, CGPointMake(x + w - bar, mid),
                    CGPointMake(x + half, y), CGPointMake(x + half, y + h));
}

static void IPCDrawPlayPauseIcon(CGContextRef ctx, CGRect rect) {
    CGFloat x = rect.origin.x, y = rect.origin.y;
    CGFloat w = rect.size.width, h = rect.size.height;
    CGFloat mid = y + h * 0.5f;
    CGFloat barW = MAX(1.0f, w * 0.077f);
    CGFloat barY = y + h * 0.083f;
    CGFloat barH = h * 0.834f;

    IPCFillTriangle(ctx, CGPointMake(x, mid),
                    CGPointMake(x + w * 0.4615f, y),
                    CGPointMake(x + w * 0.4615f, y + h));
    CGContextFillRect(ctx, CGRectMake(x + w * 0.6923f, barY, barW, barH));
    CGContextFillRect(ctx, CGRectMake(x + w * 0.9230f, barY, barW, barH));
}

@implementation IPCWheelControlView

@synthesize delegate = _delegate;
@synthesize sensitivity = _sensitivity;
@synthesize continuous = _continuous;

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.multipleTouchEnabled = NO;
        self.userInteractionEnabled = YES;
        self.layer.contentsGravity = kCAGravityResize;
        _wheelSize = 1;
        _centerButtonRatio = 0.3617f;
        _sensitivity = 2;
        _darkTheme = NO;
        _activePressZone = IPCWheelZoneNone;
        [self updateDeckImage];
        [self setupPressOverlayLayers];
    }
    return self;
}

- (id)initWithCoder:(NSCoder *)coder {
    self = [super initWithCoder:coder];
    if (self) {
        _wheelSize = 1;
        _centerButtonRatio = 0.3617f;
        _sensitivity = 2;
        _activePressZone = IPCWheelZoneNone;
        [self updateDeckImage];
        [self setupPressOverlayLayers];
    }
    return self;
}

- (void)dealloc {
    [_menuLongTimer invalidate];
    _menuLongTimer = nil;
    [_centerPressLayer release];
    [_cardinalPressLayer release];
    [super dealloc];
}

#pragma mark - Properties

- (void)setDarkTheme:(BOOL)darkTheme {
    // The white deck is the only supported finish.
    (void)darkTheme;
    if (_darkTheme == NO) return;
    _darkTheme = NO;
    [self updateDeckImage];
}

- (void)setWheelSize:(NSInteger)wheelSize {
    if (wheelSize < 0) wheelSize = 0;
    if (wheelSize > 2) wheelSize = 2;
    _wheelSize = wheelSize;

    // The baked deck has small / medium / large wheel variants.
    _centerButtonRatio = 0.3617f;
    [self updateDeckImage];
    [self updatePressLayerGeometry];
}

- (void)setCenterButtonRatio:(CGFloat)ratio {
    if (ratio < 0.05f) ratio = 0.05f;
    if (ratio > 0.45f) ratio = 0.45f;
    _centerButtonRatio = ratio;
    [self updatePressLayerGeometry];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updatePressLayerGeometry];
}

#pragma mark - Deck + press layers

- (void)updateDeckImage {
    // The deck is rendered procedurally in drawRect:. This is reliable on the
    // MBX GPU; UIImage/CALayer.contents blits render black on this 3.1.3 build.
    [self setNeedsDisplay];
}

- (CGImageRef)createRadialPressGlowImage {
    const int sz = 56;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, sz, sz, 8, sz * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CGColorSpaceRelease(cs); return NULL; }

    CGFloat comps[8] = {
        0.18f, 0.21f, 0.28f, 0.24f,
        0.18f, 0.21f, 0.28f, 0.00f
    };
    CGFloat locs[2] = { 0.0f, 1.0f };
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
    CGPoint c = CGPointMake(sz * 0.5f, sz * 0.5f);
    if (grad) {
        CGContextDrawRadialGradient(ctx, grad, c, 2.0f, c, sz * 0.5f, 0);
        CGGradientRelease(grad);
    }
    CGImageRef img = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    return img;
}

- (void)setupPressOverlayLayers {
    if (_centerPressLayer) return;

    _centerPressLayer = [[CALayer layer] retain];
    _centerPressLayer.backgroundColor =
        [UIColor colorWithRed:0.12f green:0.15f blue:0.22f alpha:0.16f].CGColor;
    _centerPressLayer.borderWidth = 1.0f;
    _centerPressLayer.borderColor = [UIColor colorWithWhite:0.0f alpha:0.20f].CGColor;
    _centerPressLayer.opacity = 0.0f;
    [self.layer addSublayer:_centerPressLayer];

    CGImageRef glow = [self createRadialPressGlowImage];
    _cardinalPressLayer = [[CALayer layer] retain];
    _cardinalPressLayer.contents = (id)glow;
    _cardinalPressLayer.opacity = 0.0f;
    [self.layer addSublayer:_cardinalPressLayer];
    if (glow) CGImageRelease(glow);

    [self updatePressLayerGeometry];
}

- (void)updatePressLayerGeometry {
    if (!_centerPressLayer) return;
    CGRect wr = [self wheelRect];
    CGPoint c = CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr));
    CGFloat cd = [self centerDiameter];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _centerPressLayer.bounds = CGRectMake(0, 0, cd, cd);
    _centerPressLayer.cornerRadius = cd * 0.5f;
    _centerPressLayer.masksToBounds = YES;
    if (_activePressZone == IPCWheelZoneSelect)
        _centerPressLayer.position = CGPointMake(c.x, c.y + 1.0f);
    else
        _centerPressLayer.position = c;

    CGFloat glow = 56.0f * (wr.size.width / 188.0f);
    _cardinalPressLayer.bounds = CGRectMake(0, 0, glow, glow);
    [CATransaction commit];
}

- (void)showPressEffectForZone:(IPCWheelZone)zone {
    _activePressZone = zone;
    if (!_centerPressLayer) return;

    CGRect wr = [self wheelRect];
    CGPoint c = CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr));
    CGFloat radial = (wr.size.width * 0.5f) * (65.25f / 94.0f);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (zone == IPCWheelZoneSelect) {
        _centerPressLayer.position = CGPointMake(c.x, c.y + 1.0f);
        _centerPressLayer.opacity = 1.0f;
        _cardinalPressLayer.opacity = 0.0f;
    } else if (zone != IPCWheelZoneNone) {
        CGPoint pos = c;
        switch (zone) {
            case IPCWheelZoneMenu:      pos = CGPointMake(c.x, c.y - radial); break;
            case IPCWheelZonePrevious:  pos = CGPointMake(c.x - radial, c.y); break;
            case IPCWheelZoneNext:      pos = CGPointMake(c.x + radial, c.y); break;
            case IPCWheelZonePlayPause: pos = CGPointMake(c.x, c.y + radial); break;
            default: break;
        }
        _cardinalPressLayer.position = pos;
        _cardinalPressLayer.opacity = 1.0f;
        _centerPressLayer.opacity = 0.0f;
    } else {
        _centerPressLayer.opacity = 0.0f;
        _cardinalPressLayer.opacity = 0.0f;
    }
    [CATransaction commit];
}

- (void)clearPressEffectAnimated:(BOOL)animated {
    if (_activePressZone == IPCWheelZoneNone) return;
    _activePressZone = IPCWheelZoneNone;
    if (!_centerPressLayer) return;

    CGRect wr = [self wheelRect];
    CGPoint c = CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr));

    [CATransaction begin];
    if (animated) {
        [CATransaction setAnimationDuration:0.12];
        [CATransaction setAnimationTimingFunction:
            [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
    } else {
        [CATransaction setDisableActions:YES];
    }
    _centerPressLayer.position = c;
    _centerPressLayer.opacity = 0.0f;
    _cardinalPressLayer.opacity = 0.0f;
    [CATransaction commit];
}

#pragma mark - Geometry

- (CGFloat)wheelDiameter {
    // One fixed, slightly larger wheel. The 216 px control area leaves 4 px
    // top/bottom around this 208 px disc.
    CGFloat d;
    switch (_wheelSize) {
        case 0:  d = 180.0f; break;
        case 2:  d = 200.0f; break;
        default: d = 190.0f; break;
    }
    CGFloat maxD = MIN(self.bounds.size.width, self.bounds.size.height) - 4.0f;
    if (d > maxD) d = maxD;
    if (d < 24.0f) d = 24.0f;
    return floorf(d);
}

- (CGRect)wheelRect {
    CGFloat d = [self wheelDiameter];
    // Nudge the wheel down a few px so there is clear breathing room between
    // the page content and the top of the wheel.
    CGFloat top = floorf((self.bounds.size.height - d) * 0.5f) + 2.0f;
    return CGRectMake(floorf((self.bounds.size.width - d) * 0.5f),
                      top, d, d);
}

- (CGFloat)centerDiameter {
    // 68 / 188 in the source art.
    CGFloat d = [self wheelDiameter];
    return floorf(d * 0.3617f);
}

- (BOOL)pointIsOnWheel:(CGPoint)point {
    CGRect wr = [self wheelRect];
    CGFloat r = wr.size.width * 0.5f;
    CGFloat dx = point.x - CGRectGetMidX(wr);
    CGFloat dy = point.y - CGRectGetMidY(wr);
    // Accept a little extra slop so edge presses still register.
    return (dx * dx + dy * dy) <= (r * r * 1.10f * 1.10f);
}

- (IPCWheelZone)zoneForPoint:(CGPoint)point {
    CGRect wr = [self wheelRect];
    CGFloat r = wr.size.width * 0.5f;
    CGFloat dx = point.x - CGRectGetMidX(wr);
    CGFloat dy = point.y - CGRectGetMidY(wr);
    CGFloat distance = sqrtf(dx * dx + dy * dy);
    if (distance > r * 1.10f) return IPCWheelZoneNone;

    if (distance <= [self centerDiameter] * 0.5f * 1.10f) {
        return IPCWheelZoneSelect;
    }

    // atan2 in screen coordinates: -90 = top, 90 = bottom, 180 = left.
    CGFloat angle = atan2f(dy, dx) * 180.0f / (CGFloat)M_PI;
    if (angle >= -135.0f && angle < -45.0f) return IPCWheelZoneMenu;
    if (angle >= -45.0f && angle < 45.0f)  return IPCWheelZoneNext;
    if (angle >= 45.0f && angle < 135.0f)  return IPCWheelZonePlayPause;
    return IPCWheelZonePrevious;
}

#pragma mark - Drawing

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    // No deck: the wheel floats directly on the page background.
    BOOL dark = _darkTheme;

    CGRect wr = [self wheelRect];
    CGFloat d = wr.size.width;
    CGFloat r = d * 0.5f;
    CGPoint c = CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr));
    CGFloat scale = d / 195.0f;   // 195pt is the medium wheel on a 320pt face
    if (scale < 0.55f) scale = 0.55f;
    if (scale > 1.6f) scale = 1.6f;

    UIColor *border      = dark ? [UIColor blackColor] : IPCWheelColor(0xB8, 0xBD, 0xC7);
    UIColor *innerTop    = dark ? IPCWheelColor(0x38, 0x38, 0x3A) : IPCWheelColor(0xEC, 0xEE, 0xF2);
    UIColor *innerBottom = dark ? IPCWheelColor(0x5A, 0x58, 0x5A) : IPCWheelColor(0xD6, 0xD9, 0xE0);
    UIColor *accent      = dark ? [UIColor whiteColor] : IPCWheelColor(0x7C, 0x81, 0x8C);

    // Faint cast shadow under the wheel.
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:0.0f alpha:0.14f] CGColor]);
    CGContextFillEllipseInRect(ctx, CGRectOffset(wr, 0, MAX(2.0f, 3.0f * scale)));
    CGContextRestoreGState(ctx);

    // Outer wheel: brushed aluminum. Clip to the disc, lay down a soft metal
    // gradient, then add fine radial brushing lines.
    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx, wr);
    CGContextClip(ctx);
    if (dark) {
        IPCDrawVerticalGradient(ctx, wr,
                                IPCWheelColor(0x3A, 0x3A, 0x3C),
                                IPCWheelColor(0x1B, 0x1B, 0x1D));
    } else {
        IPCDrawVerticalGradient3(ctx, wr,
                                 IPCWheelColor(0xFF, 0xFF, 0xFF),
                                 IPCWheelColor(0xF2, 0xF3, 0xF5),
                                 IPCWheelColor(0xE2, 0xE4, 0xE9), 0.55f);
    }
    NSInteger brushCount = dark ? 112 : 0;
    NSInteger bi;
    for (bi = 0; bi < brushCount; bi++) {
        CGFloat ang = (CGFloat)bi * (CGFloat)M_PI * 2.0f / (CGFloat)brushCount;
        CGFloat shade = (CGFloat)((bi * 37) % 100) / 100.0f;
        CGFloat alpha = dark ? (0.030f + 0.040f * shade)
                             : (0.018f + 0.034f * shade);
        UIColor *line = (bi % 2)
            ? [UIColor colorWithWhite:1.0f alpha:alpha]
            : [UIColor colorWithWhite:0.0f alpha:alpha * 0.65f];
        CGContextSetStrokeColorWithColor(ctx, [line CGColor]);
        CGContextSetLineWidth(ctx, 0.6f);
        CGContextMoveToPoint(ctx, c.x, c.y);
        CGContextAddLineToPoint(ctx, c.x + cosf(ang) * r, c.y + sinf(ang) * r);
        CGContextStrokePath(ctx);
    }
    CGContextRestoreGState(ctx);

    // Beveled rim, matching the SVG.
    if (dark) {
        CGContextSetStrokeColorWithColor(ctx, [border colorWithAlphaComponent:0.55f].CGColor);
        CGContextSetLineWidth(ctx, 0.8f);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(wr, 0.5f, 0.5f));
    } else {
        CGContextSetStrokeColorWithColor(ctx, border.CGColor);
        CGContextSetLineWidth(ctx, 2.0f);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(wr, 1.0f, 1.0f));
        CGContextSetStrokeColorWithColor(ctx, [[UIColor colorWithWhite:1.0f alpha:0.85f] CGColor]);
        CGContextSetLineWidth(ctx, 1.0f);
        CGContextStrokeEllipseInRect(ctx, CGRectInset(wr, 2.5f, 2.5f));
    }

    // Recessed groove behind the center cap.
    CGFloat cd = [self centerDiameter];
    CGFloat recess = cd + 5.0f * scale;
    CGRect recessRect = CGRectMake(c.x - recess * 0.5f, c.y - recess * 0.5f,
                                   recess, recess);
    if (!dark) {
        CGContextSetFillColorWithColor(ctx, IPCWheelColor(0xC2, 0xC6, 0xD0).CGColor);
        CGContextFillEllipseInRect(ctx, recessRect);
    }
    CGRect centerRect = CGRectMake(c.x - cd * 0.5f, c.y - cd * 0.5f, cd, cd);
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:0.0f alpha:0.13f] CGColor]);
    CGContextFillEllipseInRect(ctx, CGRectOffset(centerRect, 0, MAX(1.0f, 2.0f * scale)));
    CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx);
    CGContextAddEllipseInRect(ctx, centerRect);
    CGContextClip(ctx);
    IPCDrawVerticalGradient(ctx, centerRect, innerTop, innerBottom);
    CGContextRestoreGState(ctx);
    CGContextSetStrokeColorWithColor(ctx,
        (dark ? border : IPCWheelColor(0xB4, 0xB9, 0xC4)).CGColor);
    CGContextSetLineWidth(ctx, MAX(1.0f, 1.5f * scale));
    CGContextStrokeEllipseInRect(ctx, centerRect);

    // MENU label.
    UIFont *menuFont = [UIFont boldSystemFontOfSize:MAX(8.0f, 13.0f * scale)];
    [accent set];
    CGSize menuSize = [@"MENU" sizeWithFont:menuFont];
    CGRect menuRect = CGRectMake(c.x - menuSize.width * 0.5f,
                                 c.y - r * 0.694f - menuSize.height * 0.5f,
                                 menuSize.width, menuSize.height);
    [@"MENU" drawInRect:menuRect
               withFont:menuFont
          lineBreakMode:UILineBreakModeClip
              alignment:UITextAlignmentCenter];

    // Previous / next icons.
    CGFloat iconW = 18.0f * scale;
    CGFloat iconH = 11.0f * scale;
    CGRect prevRect = CGRectMake(c.x - r * 0.694f - iconW * 0.5f,
                                 c.y - iconH * 0.5f, iconW, iconH);
    CGRect nextRect = CGRectMake(c.x + r * 0.694f - iconW * 0.5f,
                                 c.y - iconH * 0.5f, iconW, iconH);
    CGContextSetFillColorWithColor(ctx, [accent CGColor]);
    IPCDrawPreviousIcon(ctx, prevRect);
    IPCDrawNextIcon(ctx, nextRect);

    // Play / pause icon.
    CGFloat playW = 21.0f * scale;
    CGFloat playH = 12.0f * scale;
    CGRect playRect = CGRectMake(c.x - playW * 0.5f,
                                 c.y + r * 0.694f - playH * 0.5f,
                                 playW, playH);
    CGContextSetFillColorWithColor(ctx, [accent CGColor]);
    IPCDrawPlayPauseIcon(ctx, playRect);
}

#pragma mark - Touch handling

- (NSTimeInterval)timestampForEvent:(UIEvent *)event {
    NSTimeInterval t = event ? [event timestamp] : 0.0;
    if (t <= 0.0) t = CFAbsoluteTimeGetCurrent();
    return t;
}

- (void)cancelMenuLongPress {
    [_menuLongTimer invalidate];
    _menuLongTimer = nil;
}

- (void)longPressFired:(NSTimer *)timer {
    _menuLongTimer = nil;
    if (!_trackingWheel || _didDrag) return;

    _longPressFired = YES;

    switch (_activePressZone) {
        case IPCWheelZoneMenu:
            if ([_delegate respondsToSelector:@selector(wheelDidLongPressMenu:)]) {
                [_delegate wheelDidLongPressMenu:self];
            } else if ([_delegate respondsToSelector:@selector(wheelDidTapMenu:)]) {
                [_delegate wheelDidTapMenu:self];
            }
            break;
        case IPCWheelZoneSelect:
            if ([_delegate respondsToSelector:@selector(wheelDidLongPressSelect:)])
                [_delegate wheelDidLongPressSelect:self];
            break;
        case IPCWheelZonePrevious:
            if ([_delegate respondsToSelector:@selector(wheelDidLongPressPrevious:)])
                [_delegate wheelDidLongPressPrevious:self];
            break;
        case IPCWheelZoneNext:
            if ([_delegate respondsToSelector:@selector(wheelDidLongPressNext:)])
                [_delegate wheelDidLongPressNext:self];
            break;
        default:
            break;
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    IPCLibraryLog([NSString stringWithFormat:@"touch: Wheel began n=%d main=%d t=%.4f",
                   (int)[touches count], (int)[NSThread isMainThread], CFAbsoluteTimeGetCurrent()]);
    UITouch *touch = [touches anyObject];
    if (!touch) return;

    [self cancelMenuLongPress];

    CGPoint p = [touch locationInView:self];
    _touchStart = p;
    _touchLast = p;
    _hidLastPoint = p;
    _touchStartTime = [self timestampForEvent:event];
    _lastRotationTime = 0.0;         // let the first small move through
    _trackingWheel = [self pointIsOnWheel:p];
    _didDrag = NO;
    _longPressFired = NO;
    _continuousMoved = NO;

    IPCWheelZone zone = _trackingWheel ? [self zoneForPoint:p] : IPCWheelZoneNone;
    IPCLibraryLog([NSString stringWithFormat:@"touch: Wheel zone p=%.0f,%.0f tracking=%d zone=%d",
                   p.x, p.y, _trackingWheel, zone]);
    [self showPressEffectForZone:zone];
    if (zone != IPCWheelZoneNone)
        [[IPCFeedback shared] playButtonDown];

    // Only Menu keeps a hold action in the shell. Select/Previous/Next must
    // respond as taps even when the GSEvent up arrives late under load.
    if (_trackingWheel && zone == IPCWheelZoneMenu) {
        _menuLongTimer = [NSTimer timerWithTimeInterval:kIPCMenuLongPress
                                                 target:self
                                               selector:@selector(longPressFired:)
                                               userInfo:nil
                                                repeats:NO];
        // Touch tracking runs in UITrackingRunLoopMode; common modes covers it.
        [[NSRunLoop mainRunLoop] addTimer:_menuLongTimer forMode:NSRunLoopCommonModes];
    }
}

- (IPCWheelZone)zoneForHIDPoint:(CGPoint)windowPoint {
    CGPoint p = [self convertPoint:windowPoint fromView:nil];
    if (![self pointIsOnWheel:p]) return IPCWheelZoneNone;
    return [self zoneForPoint:p];
}

- (void)showHIDPressAtPoint:(CGPoint)windowPoint {
    IPCWheelZone zone = [self zoneForHIDPoint:windowPoint];
    [self showPressEffectForZone:zone];
    if (zone != IPCWheelZoneNone) [[IPCFeedback shared] playButtonDown];
}

- (void)clearHIDPress {
    [self clearPressEffectAnimated:NO];
    [CATransaction flush];
}

- (void)tapHIDAtPoint:(CGPoint)windowPoint {
    IPCWheelZone zone = [self zoneForHIDPoint:windowPoint];
    [self clearHIDPress];
    if (zone == IPCWheelZoneNone) return;

    [[IPCFeedback shared] playButtonUp];
    switch (zone) {
        case IPCWheelZoneMenu:
            if ([_delegate respondsToSelector:@selector(wheelDidTapMenu:)])
                [_delegate wheelDidTapMenu:self];
            break;
        case IPCWheelZoneSelect:
            if ([_delegate respondsToSelector:@selector(wheelDidTapSelect:)])
                [_delegate wheelDidTapSelect:self];
            break;
        case IPCWheelZonePrevious:
            if ([_delegate respondsToSelector:@selector(wheelDidTapPrevious:)])
                [_delegate wheelDidTapPrevious:self];
            break;
        case IPCWheelZoneNext:
            if ([_delegate respondsToSelector:@selector(wheelDidTapNext:)])
                [_delegate wheelDidTapNext:self];
            break;
        case IPCWheelZonePlayPause:
            if ([_delegate respondsToSelector:@selector(wheelDidTapPlayPause:)])
                [_delegate wheelDidTapPlayPause:self];
            break;
        default:
            break;
    }
}

- (void)markHIDDrag {
    _didDrag = YES;
    [self cancelMenuLongPress];
    [self clearPressEffectAnimated:NO];
    [CATransaction flush];
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    IPCLibraryLog([NSString stringWithFormat:@"touch: Wheel moved n=%d", (int)[touches count]]);
    if (!_trackingWheel) return;
    UITouch *touch = [touches anyObject];
    if (!touch) return;
    [self handleMoveToPoint:[touch locationInView:self]
                  timestamp:[self timestampForEvent:event]];
}

- (void)moveHIDTouchToPoint:(CGPoint)windowPoint {
    if (!_trackingWheel) return;
    CGPoint p = [self convertPoint:windowPoint fromView:nil];
    CGFloat dx = p.x - _hidLastPoint.x;
    CGFloat dy = p.y - _hidLastPoint.y;
    // Raw HID moves arrive ~1 px apart, which never crosses the wheel's
    // rotation threshold. Coalesce them into ~8 px steps like UIKit does.
    if (sqrtf(dx * dx + dy * dy) < 8.0f) return;
    _hidLastPoint = p;
    IPCLibraryLog([NSString stringWithFormat:@"hidwheel: move %.0f,%.0f", p.x, p.y]);
    [self handleMoveToPoint:p timestamp:CFAbsoluteTimeGetCurrent()];
}

- (void)handleMoveToPoint:(CGPoint)p timestamp:(NSTimeInterval)now {
    CGFloat dx = p.x - _touchLast.x;
    CGFloat dy = p.y - _touchLast.y;
    CGFloat distance = sqrtf(dx * dx + dy * dy);
    _touchLast = p;

    CGFloat totalX = p.x - _touchStart.x;
    CGFloat totalY = p.y - _touchStart.y;
    if (!_didDrag && sqrtf(totalX * totalX + totalY * totalY) > kIPCWheelDragSlop) {
        _didDrag = YES;
        [self cancelMenuLongPress];
        [self clearPressEffectAnimated:NO];
    }

    CGRect wr = [self wheelRect];
    CGFloat radius = wr.size.width * 0.5f;
    CGPoint local = CGPointMake(p.x - wr.origin.x, p.y - wr.origin.y);

    BOOL onTop = local.y <= radius;
    BOOL onLeft = local.x <= radius;
    BOOL onRight = !onLeft;
    BOOL onBottom = !onTop;

    BOOL panUp = dy <= 0.0f;
    BOOL panLeft = dx <= 0.0f;
    BOOL panRight = !panLeft;
    BOOL panDown = !panUp;

    CGFloat yChange = fabsf(dy);
    CGFloat xChange = fabsf(dx);

    CGFloat verticalRotation =
        ((onRight && panDown) || (onLeft && panUp)) ? yChange : -yChange;
    CGFloat horizontalRotation =
        ((onTop && panRight) || (onBottom && panLeft)) ? xChange : -xChange;

    CGFloat rotationalChange =
        (verticalRotation + horizontalRotation) * (distance * 0.8f);

    if (_continuous) {
        if (fabsf(rotationalChange) < 2.0f) return;
        if (!_continuousMoved) {
            _continuousMoved = YES;
            [self cancelMenuLongPress];
            [self clearPressEffectAnimated:NO];
        }
        if ([_delegate respondsToSelector:@selector(wheelDidRotateByFraction:)]) {
            [_delegate wheelDidRotateByFraction:rotationalChange];
        }
        return;
    }

    NSTimeInterval elapsed = now - _lastRotationTime;
    CGFloat magnitude = fabsf(rotationalChange);
    CGFloat smallThreshold = kIPCWheelSmallThreshold;
    CGFloat bigThreshold = kIPCWheelBigThreshold;
    switch (_sensitivity) {
        case 0: smallThreshold = 64.0f; bigThreshold = 800.0f; break;
        case 1: smallThreshold = 16.0f; bigThreshold = 200.0f; break;
        case 3: smallThreshold = 0.2f; bigThreshold = 10.0f; break;
        default: break;
    }
    BOOL big = magnitude > bigThreshold;
    BOOL small = magnitude > smallThreshold && elapsed > kIPCWheelThrottle;
    IPCLibraryLog([NSString stringWithFormat:@"hidwheel: rot=%.1f big=%d small=%d elapsed=%.3f",
                   rotationalChange, big, small, elapsed]);

    if (!big && !small) return;

    // Once the ring is rotating, the button press glow must not stick.
    [self cancelMenuLongPress];
    [self clearPressEffectAnimated:NO];

    _lastRotationTime = now;
    [[IPCFeedback shared] playWheelTick];
    if (rotationalChange > 0.0f) {
        if ([_delegate respondsToSelector:@selector(wheelDidRotateForward:)]) {
            [_delegate wheelDidRotateForward:self];
        }
    } else if (rotationalChange < 0.0f) {
        if ([_delegate respondsToSelector:@selector(wheelDidRotateBackward:)]) {
            [_delegate wheelDidRotateBackward:self];
        }
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    // The HID thread sets this synchronously; the main-thread bridge may arrive
    // after the up, so trust this flag for the release-tap decision.
    if (IPCHIDDragActive) _didDrag = YES;
    IPCLibraryLog([NSString stringWithFormat:
                   @"touch: Wheel ended n=%d tracking=%d didDrag=%d long=%d cont=%d moved=%d zone=%d main=%d t=%.4f",
                   (int)[touches count], _trackingWheel, _didDrag, _longPressFired,
                   _continuous, _continuousMoved, _activePressZone,
                   (int)[NSThread isMainThread], CFAbsoluteTimeGetCurrent()]);
    [self cancelMenuLongPress];

    IPCWheelZone zone = _activePressZone;
    [self clearPressEffectAnimated:IPCClassicOSMode() ? NO : YES];
    [CATransaction flush];

    if (_longPressFired) {
        _longPressFired = NO;
        [[IPCFeedback shared] playButtonUp];
        if ([_delegate respondsToSelector:@selector(wheelDidEndLongPress:)])
            [_delegate wheelDidEndLongPress:self];
        _continuousMoved = NO;
        _trackingWheel = NO;
        _didDrag = NO;
        return;
    }

    if (_continuous && _continuousMoved) {
        if ([_delegate respondsToSelector:@selector(wheelDidEndRotation)])
            [_delegate wheelDidEndRotation];
        _continuousMoved = NO;
        _trackingWheel = NO;
        _didDrag = NO;
        return;
    }

    if (_trackingWheel && !_didDrag) {
        NSTimeInterval duration = [self timestampForEvent:event] - _touchStartTime;
        if (zone != IPCWheelZoneNone) {
            [[IPCFeedback shared] playButtonUp];
            IPCLibraryLog([NSString stringWithFormat:@"hidwheel: tap zone=%d didDrag=%d",
                           zone, _didDrag]);
            switch (zone) {
                case IPCWheelZoneMenu:
                    if ([_delegate respondsToSelector:@selector(wheelDidTapMenu:)])
                        [_delegate wheelDidTapMenu:self];
                    break;
                case IPCWheelZoneSelect:
                    if ([_delegate respondsToSelector:@selector(wheelDidTapSelect:)])
                        [_delegate wheelDidTapSelect:self];
                    break;
                case IPCWheelZonePrevious:
                    if ([_delegate respondsToSelector:@selector(wheelDidTapPrevious:)])
                        [_delegate wheelDidTapPrevious:self];
                    break;
                case IPCWheelZoneNext:
                    if ([_delegate respondsToSelector:@selector(wheelDidTapNext:)])
                        [_delegate wheelDidTapNext:self];
                    break;
                case IPCWheelZonePlayPause:
                    if ([_delegate respondsToSelector:@selector(wheelDidTapPlayPause:)])
                        [_delegate wheelDidTapPlayPause:self];
                    break;
                default:
                    break;
            }
        }
    }

    _trackingWheel = NO;
    _didDrag = NO;
    _continuousMoved = NO;
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self cancelMenuLongPress];
    BOOL hadPress = (_activePressZone != IPCWheelZoneNone);
    [self clearPressEffectAnimated:NO];
    if (hadPress) [[IPCFeedback shared] playButtonUp];
    _trackingWheel = NO;
    _didDrag = NO;
    _longPressFired = NO;
    _continuousMoved = NO;
}

@end
