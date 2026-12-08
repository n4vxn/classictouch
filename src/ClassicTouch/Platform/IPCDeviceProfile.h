// Per-model layout metrics and asset scale. To add a model, add a row in
// IPCDeviceProfile.m with its product type, scale, wheel metrics and
// cover-flow cache limit; unknown hardware falls back to the 1G profile.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// The iPod touch generations this build knows about. Unknown hardware falls
// back to the 1G layout so the Classic 6G design space never collapses.
typedef enum {
    IPCDeviceModelTouch1G = 0,
    IPCDeviceModelTouch2G,
    IPCDeviceModelTouch3G,
    IPCDeviceModelTouch4G,
    IPCDeviceModelTouch5G,
    IPCDeviceModelUnknown
} IPCDeviceModel;

// All values are in points. The wheel metrics are relative to deckFrame, whose
// origin is already at the bottom of the screen.
typedef struct {
    CGSize screenSize;
    CGFloat screenScale;
    CGRect statusBarFrame;
    CGRect viewportFrame;
    CGRect deckFrame;
    CGPoint wheelCenter;
    CGFloat wheelOuterRadius;
    CGFloat centerCapRadius;
    CGFloat centerHitRadius;
    CGFloat glyphRadialMid;
    NSUInteger coverFlowCacheLimit;
    CGFloat deckOverlap;
} IPCLayoutMetrics;

@interface IPCDeviceProfile : NSObject {
    IPCDeviceModel _model;
    IPCLayoutMetrics _metrics;
    BOOL _hasInternalPiezo;
}

// Process-wide profile. The first call snapshots UIScreen's current bounds.
+ (IPCDeviceProfile *)current;

- (IPCDeviceModel)model;
- (IPCLayoutMetrics)metrics;
- (BOOL)hasInternalPiezo;
- (NSString *)modelIdentifier;

// Convenience mirrors of the metrics struct.
- (CGFloat)screenScale;
- (CGRect)viewportFrame;
- (CGRect)deckFrame;
- (CGPoint)wheelCenter;

@end
