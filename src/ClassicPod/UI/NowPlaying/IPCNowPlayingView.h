#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>

@class IPCMediaItem;
@class IPCNowPlayingView;
@class IPCAudioController;

@protocol IPCNowPlayingViewDelegate <NSObject>
@optional
- (void)nowPlayingDidRequestPop;
- (void)nowPlayingDidRequestMoreOptions;
@end

// Canonical slot order. Volume shares the progress row only while the wheel is
// being turned, exactly like the reference player's temporary volume page.
typedef enum {
    IPCNowPageSeek = 0,
    IPCNowPageScrubber = 1,
    IPCNowPageVolume = 2,
    IPCNowPageRating = 3,
    IPCNowPageShuffle = 4
} IPCNowPage;

@interface IPCNowPlayingView : UIView {
    IPCMediaItem *_item;
    BOOL _playing;
    NSTimeInterval _currentTime;
    NSTimeInterval _duration;
    NSInteger _queueIndex;
    NSInteger _queueCount;
    NSInteger _rating;

    CALayer *_artLayer;
    UIImage *_compositedArt;

    UIView *_titleClip;
    UILabel *_titleLabel;
    UILabel *_artistLabel;
    UILabel *_albumLabel;
    UILabel *_queueLabel;
    UILabel *_shuffleIcon;
    UILabel *_repeatIcon;

    UIView *_pager;
    UIView *_pagesContainer;
    UIView *_seekPage;
    UIView *_scrubberPage;
    UIView *_volumePage;
    UIView *_ratingPage;
    UIView *_shufflePage;
    NSInteger _page;
    NSInteger _transitionDest;
    BOOL _transitioning;
    NSUInteger _transitionToken;

    UILabel *_elapsedLabel;
    UILabel *_remainingLabel;
    UIView *_seekTrack;
    CAGradientLayer *_seekFill;
    CAGradientLayer *_seekRefl;

    UILabel *_scrubElapsedLabel;
    UILabel *_scrubRemainingLabel;
    UIView *_scrubTrack;
    CALayer *_scrubThumb;
    CALayer *_scrubRefl;
    CAGradientLayer *_volFill;
    CAGradientLayer *_volRefl;
    NSMutableArray *_stars;
    UIView *_shuffleBG;
    UIView *_shufflePill;
    UILabel *_shuffleOff;
    UILabel *_shuffleSongs;
    UILabel *_shuffleAlbums;

    BOOL _scrubDirty;
    NSInteger _scrubSeconds;
    NSTimer *_scrubCommitTimer;
    NSTimer *_inactivityTimer;
    NSInteger _ratingAtOpen;
    NSInteger _shuffleMode;
    NSInteger _longDir;
    NSTimeInterval _longSeekTime;
    NSTimer *_longSeekTimer;

    IPCAudioController *_audio;
    id<IPCNowPlayingViewDelegate> _delegate;
}

@property (nonatomic, assign) id<IPCNowPlayingViewDelegate> delegate;

- (void)prepareForDisplay;
- (void)setItem:(IPCMediaItem *)item;
- (void)setPlaying:(BOOL)playing;
- (void)updateTime:(NSTimeInterval)currentTime duration:(NSTimeInterval)duration;
- (void)setQueueIndex:(NSInteger)index count:(NSInteger)count;

- (void)handleWheelStep:(NSInteger)dir;
- (void)handleSelectTap;
- (void)handleSelectLongPress;
- (void)handleMenuTap;
- (void)handlePrevNextTap:(NSInteger)dir;
- (void)handlePrevNextLongPressStart:(NSInteger)dir;
- (void)handleLongPressEnd;
- (void)handlePlayPauseTap;

- (void)stopTimers;

@end
