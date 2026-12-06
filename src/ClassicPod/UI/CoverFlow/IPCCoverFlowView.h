#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

@class IPCMediaItem;
@class IPCCoverFlowView;

@protocol IPCCoverFlowViewDelegate <NSObject>
@optional
- (void)coverFlowView:(IPCCoverFlowView *)view centeredOnIndex:(NSInteger)index;
@end

// A portrait cover flow using a critical-damped spring.
// (mass 1, stiffness 225, damping 30), one integer target per wheel step,
// and pre-composited cover+reflection bitmaps so the GPU only scans one
// layer per cover instead of a separate masked reflection layer.
@interface IPCCoverFlowView : UIView {
    NSArray *_items;
    NSInteger _targetIndex;
    CGFloat _pos;
    CGFloat _vel;
    CADisplayLink *_link;
    CFTimeInterval _lastTimestamp;
    CALayer *_slots[9];
    NSInteger _slotIndex[9];
    NSMutableDictionary *_imageCache;
    NSMutableArray *_cacheOrder;
    NSOperationQueue *_decodeQueue;
    NSMutableSet *_pendingDecodes;
    UIImage *_placeholder;
    NSInteger _placeholderSize;
    NSInteger _coverSize;
    NSInteger _reflSize;
    CFTimeInterval _lastCaptionTime;
    CGImageRef _reflectionMask;
    NSInteger _maskSize;
    NSInteger _maskRefl;
    UILabel *_titleLabel;
    UILabel *_artistLabel;
    BOOL _big;
    NSInteger _lastCentered;
    CFTimeInterval _lastTickTime;
    BOOL _suppressTick;
    id<IPCCoverFlowViewDelegate> _delegate;
}

@property (nonatomic, assign) id<IPCCoverFlowViewDelegate> delegate;
@property (nonatomic, assign) BOOL big;
@property (nonatomic, readonly) NSInteger selectedIndex;

- (void)setItems:(NSArray *)items selectedIndex:(NSInteger)index;
- (void)stepBy:(NSInteger)steps fast:(BOOL)fast;
- (void)stop;
- (void)setPlaceholderText:(NSString *)text;

@end
