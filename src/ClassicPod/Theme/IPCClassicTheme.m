#import "IPCClassicTheme.h"
#import "IPCCommon.h"

@implementation IPCClassicTheme

+ (UIColor *)rgb:(CGFloat)r g:(CGFloat)g b:(CGFloat)b {
    return [UIColor colorWithRed:r / 255.0f green:g / 255.0f blue:b / 255.0f alpha:1.0f];
}

+ (UIColor *)headerTop { return [self rgb:250 g:250 b:250]; }
+ (UIColor *)headerBottom { return [self rgb:171 g:171 b:171]; }
+ (UIColor *)headerLine { return [self rgb:106 g:106 b:106]; }
+ (UIColor *)menuTop { return [self rgb:255 g:255 b:255]; }
+ (UIColor *)menuBottom { return [self rgb:255 g:255 b:255]; }
+ (UIColor *)menuSeparator { return [self rgb:227 g:227 b:227]; }
+ (UIColor *)selectionTop { return [self rgb:62 g:171 b:227]; }
+ (UIColor *)selectionBottom { return [self rgb:21 g:132 b:211]; }
+ (UIColor *)selectionTopLine { return [self rgb:154 g:222 b:248]; }
+ (UIColor *)selectionBottomLine { return [self rgb:21 g:78 b:131]; }
+ (UIColor *)textDark { return [self rgb:0 g:0 b:0]; }
+ (UIColor *)dim { return [self rgb:109 g:109 b:109]; }
+ (UIColor *)paragraph { return [self rgb:71 g:71 b:71]; }
+ (UIColor *)accentWash { return [self rgb:220 g:232 b:246]; }
+ (UIColor *)selectionBorder { return [self rgb:21 g:78 b:131]; }
+ (UIColor *)paneTop { return [self rgb:155 g:167 b:180]; }
+ (UIColor *)paneBottom { return [self rgb:76 g:82 b:88]; }
+ (UIColor *)paneText { return [self rgb:255 g:255 b:255]; }
+ (UIColor *)paneDim { return [self rgb:232 g:234 b:237]; }
+ (UIColor *)paneDimmer { return [self rgb:200 g:204 b:210]; }
+ (UIColor *)accent { return [self rgb:61 g:196 b:241]; }
+ (UIColor *)padTop { return [self rgb:24 g:24 b:26]; }
+ (UIColor *)padBottom { return [self rgb:6 g:6 b:7]; }
+ (UIColor *)listSeparator { return [self rgb:242 g:242 b:242]; }
+ (UIColor *)musicNote { return [self rgb:21 g:132 b:211]; }
+ (UIColor *)panelBorder { return [self rgb:176 g:176 b:176]; }

+ (UIFont *)headerFont { return [UIFont boldSystemFontOfSize:12.0f]; }
+ (UIFont *)headerSmallFont { return [UIFont systemFontOfSize:9.0f]; }
+ (UIFont *)rowFont { return [UIFont boldSystemFontOfSize:14.0f]; }
+ (UIFont *)rowSmallFont { return [UIFont systemFontOfSize:10.0f]; }
+ (UIFont *)paneTitleFont { return [UIFont boldSystemFontOfSize:11.0f]; }
+ (UIFont *)paneArtistFont { return [UIFont systemFontOfSize:10.0f]; }
+ (UIFont *)paneTinyFont { return [UIFont systemFontOfSize:8.0f]; }
+ (UIFont *)nowTitleFont { return [UIFont boldSystemFontOfSize:15.0f]; }
+ (UIFont *)nowArtistFont { return [UIFont systemFontOfSize:12.0f]; }
+ (UIFont *)listTitleFont { return [UIFont boldSystemFontOfSize:15.0f]; }
+ (UIFont *)listSubtitleFont { return [UIFont systemFontOfSize:12.0f]; }
+ (UIFont *)listSubtitleBoldFont { return [UIFont boldSystemFontOfSize:12.0f]; }
+ (UIFont *)durationFont { return [UIFont boldSystemFontOfSize:13.0f]; }

+ (void)gradientInContext:(CGContextRef)ctx
                     rect:(CGRect)rect
                      top:(UIColor *)top
                   bottom:(UIColor *)bottom {
    if (!ctx || CGRectIsEmpty(rect)) return;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat c[8] = {0, 0, 0, 1, 0, 0, 0, 1};
    const CGFloat *tc = CGColorGetComponents(top.CGColor);
    const CGFloat *bc = CGColorGetComponents(bottom.CGColor);
    if (CGColorGetNumberOfComponents(top.CGColor) >= 4) {
        c[0] = tc[0]; c[1] = tc[1]; c[2] = tc[2]; c[3] = tc[3];
    } else {
        c[0] = c[1] = c[2] = tc[0]; c[3] = tc[1];
    }
    if (CGColorGetNumberOfComponents(bottom.CGColor) >= 4) {
        c[4] = bc[0]; c[5] = bc[1]; c[6] = bc[2]; c[7] = bc[3];
    } else {
        c[4] = c[5] = c[6] = bc[0]; c[7] = bc[1];
    }
    CGFloat locs[2] = {0.0f, 1.0f};
    CGGradientRef g = CGGradientCreateWithColorComponents(space, c, locs, 2);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, rect);
    CGContextDrawLinearGradient(ctx, g,
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)), 0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
    CGColorSpaceRelease(space);
}

+ (void)gradient3InContext:(CGContextRef)ctx
                      rect:(CGRect)rect
                       top:(UIColor *)top
                    middle:(UIColor *)middle
                    bottom:(UIColor *)bottom
                middleStop:(CGFloat)middleStop {
    if (!ctx || CGRectIsEmpty(rect)) return;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGFloat c[16] = {0};
    UIColor *colors[3] = {top, middle, bottom};
    int i;
    for (i = 0; i < 3; i++) {
        const CGFloat *p = CGColorGetComponents(colors[i].CGColor);
        if (CGColorGetNumberOfComponents(colors[i].CGColor) >= 4) {
            c[i * 4 + 0] = p[0]; c[i * 4 + 1] = p[1];
            c[i * 4 + 2] = p[2]; c[i * 4 + 3] = p[3];
        } else {
            c[i * 4 + 0] = c[i * 4 + 1] = c[i * 4 + 2] = p[0];
            c[i * 4 + 3] = p[1];
        }
    }
    CGFloat locs[3] = {0.0f, middleStop, 1.0f};
    CGGradientRef g = CGGradientCreateWithColorComponents(space, c, locs, 3);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, rect);
    CGContextDrawLinearGradient(ctx, g,
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMinY(rect)),
                                CGPointMake(CGRectGetMidX(rect), CGRectGetMaxY(rect)), 0);
    CGContextRestoreGState(ctx);
    CGGradientRelease(g);
    CGColorSpaceRelease(space);
}

+ (void)roundedRectInContext:(CGContextRef)ctx
                        rect:(CGRect)rect
                      radius:(CGFloat)radius
                       color:(UIColor *)color {
    if (!ctx) return;
    CGFloat r = radius;
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextMoveToPoint(ctx, CGRectGetMinX(rect) + r, CGRectGetMinY(rect));
    CGContextAddArcToPoint(ctx, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMaxY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMinY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect), r);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    CGContextRestoreGState(ctx);
}

+ (void)strokeRoundedRectInContext:(CGContextRef)ctx
                              rect:(CGRect)rect
                            radius:(CGFloat)radius
                             color:(UIColor *)color
                             width:(CGFloat)width {
    if (!ctx) return;
    CGFloat r = radius;
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, width);
    CGContextMoveToPoint(ctx, CGRectGetMinX(rect) + r, CGRectGetMinY(rect));
    CGContextAddArcToPoint(ctx, CGRectGetMaxX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMaxY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMaxX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMaxY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMinX(rect), CGRectGetMaxY(rect), CGRectGetMinX(rect), CGRectGetMinY(rect), r);
    CGContextAddArcToPoint(ctx, CGRectGetMinX(rect), CGRectGetMinY(rect), CGRectGetMaxX(rect), CGRectGetMinY(rect), r);
    CGContextClosePath(ctx);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

+ (void)chevronInContext:(CGContextRef)ctx
                      at:(CGPoint)p
                   color:(UIColor *)color
                   scale:(CGFloat)scale {
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.6f * scale);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextMoveToPoint(ctx, p.x - 2.0f * scale, p.y - 3.8f * scale);
    CGContextAddLineToPoint(ctx, p.x + 1.8f * scale, p.y);
    CGContextAddLineToPoint(ctx, p.x - 2.0f * scale, p.y + 3.8f * scale);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

@end
