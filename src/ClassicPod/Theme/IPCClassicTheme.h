#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface IPCClassicTheme : NSObject

+ (UIColor *)rgb:(CGFloat)r g:(CGFloat)g b:(CGFloat)b;

+ (UIColor *)headerTop;
+ (UIColor *)headerBottom;
+ (UIColor *)headerLine;
+ (UIColor *)menuTop;
+ (UIColor *)menuBottom;
+ (UIColor *)menuSeparator;
+ (UIColor *)selectionTop;
+ (UIColor *)selectionBottom;
+ (UIColor *)selectionTopLine;
+ (UIColor *)selectionBottomLine;
+ (UIColor *)textDark;
+ (UIColor *)dim;
+ (UIColor *)paragraph;
+ (UIColor *)accentWash;
+ (UIColor *)selectionBorder;
+ (UIColor *)paneTop;
+ (UIColor *)paneBottom;
+ (UIColor *)paneText;
+ (UIColor *)paneDim;
+ (UIColor *)paneDimmer;
+ (UIColor *)accent;
+ (UIColor *)padTop;
+ (UIColor *)padBottom;
+ (UIColor *)listSeparator;
+ (UIColor *)musicNote;
+ (UIColor *)panelBorder;

+ (UIFont *)headerFont;
+ (UIFont *)headerSmallFont;
+ (UIFont *)rowFont;
+ (UIFont *)rowSmallFont;
+ (UIFont *)paneTitleFont;
+ (UIFont *)paneArtistFont;
+ (UIFont *)paneTinyFont;
+ (UIFont *)nowTitleFont;
+ (UIFont *)nowArtistFont;
+ (UIFont *)listTitleFont;
+ (UIFont *)listSubtitleFont;
+ (UIFont *)listSubtitleBoldFont;
+ (UIFont *)durationFont;

+ (void)gradientInContext:(CGContextRef)ctx
                     rect:(CGRect)rect
                      top:(UIColor *)top
                   bottom:(UIColor *)bottom;

+ (void)gradient3InContext:(CGContextRef)ctx
                      rect:(CGRect)rect
                       top:(UIColor *)top
                    middle:(UIColor *)middle
                    bottom:(UIColor *)bottom
                middleStop:(CGFloat)middleStop;

+ (void)roundedRectInContext:(CGContextRef)ctx
                        rect:(CGRect)rect
                      radius:(CGFloat)radius
                       color:(UIColor *)color;

+ (void)strokeRoundedRectInContext:(CGContextRef)ctx
                              rect:(CGRect)rect
                            radius:(CGFloat)radius
                             color:(UIColor *)color
                             width:(CGFloat)width;

+ (void)chevronInContext:(CGContextRef)ctx
                      at:(CGPoint)point
                   color:(UIColor *)color
                   scale:(CGFloat)scale;

@end
