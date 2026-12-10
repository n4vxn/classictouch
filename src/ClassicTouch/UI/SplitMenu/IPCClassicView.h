// Renders the Classic split-menu/list/preview canvas and owns page, Now
// Playing and Cover Flow transitions. Display-only: input comes from the wheel
// input controller and actions are handled by the root view controller.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "IPCCoverFlowView.h"
#import "IPCNowPlayingView.h"

@class IPCMenuScreen;
@class IPCMediaItem;
@class IPCCoverFlowAlbumView;
@class IPCBatteryView;
@class IPCPreviewArtView;

@protocol IPCClassicViewTapDelegate <NSObject>
- (void)classicView:(id)view tappedAtPoint:(CGPoint)point;
@end

typedef enum {
    IPCCPreviewNone = 0,
    IPCCPreviewAlbumArt,
    IPCCPreviewSettings,
    IPCCPreviewShuffle,
    IPCCPreviewNowPlaying
} IPCCPreviewType;

@interface IPCClassicView : UIView <IPCCoverFlowViewDelegate> {
    IPCMenuScreen *_screen;
    NSInteger _scrollOffset;
    BOOL _nowPlaying;
    IPCMediaItem *_item;
    BOOL _playing;
    NSTimeInterval _currentTime;
    NSTimeInterval _duration;
    NSInteger _queueIndex;
    NSInteger _queueCount;
    CGFloat _batteryLevel;
    BOOL _charging;
    IPCCPreviewType _previewType;
    BOOL _coverFlow;
    NSArray *_coverFlowItems;
    NSInteger _coverFlowIndex;
    NSInteger _songCount;
    BOOL _darkTheme;
    BOOL _coverFlowBig;
    BOOL _splitScreen;
    id<IPCClassicViewTapDelegate> _tapDelegate;
    IPCCoverFlowView *_cfView;
    IPCCoverFlowAlbumView *_cfAlbumView;
    IPCNowPlayingView *_npView;
    IPCBatteryView *_batteryView;
    IPCPreviewArtView *_previewArtView;
    UIView *_previewShadow;
    CAGradientLayer *_previewShadowLayer;
    NSArray *_previewArtItems;
    BOOL _touchStartedOnRow;
    BOOL _touchPressActive;
    BOOL _suspended;
}

@property (nonatomic, retain) IPCMenuScreen *screen;
@property (nonatomic, readonly) NSInteger scrollOffset;
@property (nonatomic, assign) BOOL nowPlaying;
@property (nonatomic, retain) IPCMediaItem *item;
@property (nonatomic, assign) BOOL playing;
@property (nonatomic, assign) NSTimeInterval currentTime;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) NSInteger queueIndex;
@property (nonatomic, assign) NSInteger queueCount;
@property (nonatomic, assign) CGFloat batteryLevel;
@property (nonatomic, assign) BOOL charging;
@property (nonatomic, assign) IPCCPreviewType previewType;
@property (nonatomic, assign) id<IPCClassicViewTapDelegate> tapDelegate;
@property (nonatomic, assign) BOOL coverFlow;
@property (nonatomic, retain) NSArray *coverFlowItems;
@property (nonatomic, assign) NSInteger coverFlowIndex;
@property (nonatomic, assign) NSInteger songCount;
@property (nonatomic, assign) BOOL darkTheme;
@property (nonatomic, assign) BOOL coverFlowBig;
@property (nonatomic, assign) BOOL splitScreen;
// YES while the panel is blanked: stops the album-art pan cycle and marquee.
@property (nonatomic, assign) BOOL suspended;

- (void)setCoverFlowItems:(NSArray *)items index:(NSInteger)index;
- (void)stepCoverFlowBy:(NSInteger)steps fast:(BOOL)fast;
- (void)openCoverFlowAlbum:(IPCMediaItem *)album items:(NSArray *)items;
- (void)closeCoverFlowAlbum;
- (BOOL)coverFlowAlbumVisible;
- (void)moveCoverFlowAlbumSelectionBy:(NSInteger)delta;
- (IPCMediaItem *)coverFlowAlbumSelectedItem;
- (NSArray *)coverFlowAlbumItems;
- (BOOL)selectCoverFlowAlbumRowAtPoint:(CGPoint)point;
- (void)transitionToScreen:(IPCMenuScreen *)screen resetScroll:(BOOL)reset direction:(NSInteger)direction;
- (void)showNowPlayingAnimated:(BOOL)animated;
- (void)hideNowPlayingAnimated:(BOOL)animated;
- (void)setPreviewArtItems:(NSArray *)items;
- (void)setCoverFlowPlaceholder:(NSString *)text;
- (void)updateNowPlayingWithItem:(id)item playing:(BOOL)playing
                      currentTime:(NSTimeInterval)time duration:(NSTimeInterval)duration
                       queueIndex:(NSInteger)qi queueCount:(NSInteger)qc;
- (void)nowPlayingWheelStep:(NSInteger)dir;
- (void)nowPlayingSelect;
- (void)nowPlayingPrevNext:(NSInteger)dir;
- (void)nowPlayingPrevNextLongPressStart:(NSInteger)dir;
- (void)nowPlayingPrevNextLongPressEnd;
- (void)nowPlayingSelectLongPress;
- (void)nowPlayingPlayPause;

- (void)setScreen:(IPCMenuScreen *)screen;
- (void)setScreen:(IPCMenuScreen *)screen resetScroll:(BOOL)reset;
- (void)moveSelectionBy:(NSInteger)delta;
- (void)setSelection:(NSInteger)index;
- (NSInteger)rowAtViewPoint:(CGPoint)point;
- (void)refreshBattery;

@end
