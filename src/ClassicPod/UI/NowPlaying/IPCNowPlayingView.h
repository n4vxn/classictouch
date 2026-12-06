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

typedef enum {
    IPCNowPageSeek = 0,
    IPCNowPageScrubber = 1,
    IPCNowPageRating = 2,
    IPCNowPageShuffle = 3,
    IPCNowPageVolume = 4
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
    UILabel *_elapsedLabel;
    UILabel *_remainingLabel;
    UILabel *_shuffleIcon;
    UILabel *_repeatIcon;

    UIView *_pager;
    UIView *_pagesContainer;
    NSInteger _page;

    UIView *_seekTrack;
    CAGradientLayer *_seekFill;
    CAGradientLayer *_seekRefl;
    CALayer *_scrubThumb;
    CALayer *_scrubRefl;
    CAGradientLayer *_volFill;
    CAGradientLayer *_volRefl;
    NSMutableArray *_stars;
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
