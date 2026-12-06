#import "IPCNowPlayingView.h"
#import "IPCMenuModels.h"
#import "IPCClassicTheme.h"
#import "IPCAudioController.h"
#import "IPCFeedback.h"
#import "IPCCommon.h"
#import <math.h>
#import "IPCThemeManager.h"

#define IPC_NP_ART_X      10.0f
#define IPC_NP_ART_Y      5.0f
#define IPC_NP_ART_W      150.0f
#define IPC_NP_ART_H      150.0f
#define IPC_NP_REFL_H     50.0f
#define IPC_NP_META_X     168.0f
#define IPC_NP_META_W     142.0f
#define IPC_NP_BAR_X      10.0f
#define IPC_NP_BAR_Y      205.0f
#define IPC_NP_BAR_W      300.0f
#define IPC_NP_BAR_H      35.0f
#define IPC_NP_PAGE_W     300.0f
#define IPC_NP_SLOT_COUNT 6

#define IPC_NP_LABEL_W    40.0f
#define IPC_NP_TRACK_X    42.0f
#define IPC_NP_TRACK_W    206.0f
#define IPC_NP_TRACK_H    20.0f
#define IPC_NP_TRACK_Y    2.0f
#define IPC_NP_REM_X      250.0f
#define IPC_NP_REM_W      50.0f

@implementation IPCNowPlayingView

@synthesize delegate = _delegate;

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.clipsToBounds = YES;

        // Pre-composited art + reflection in one layer.
        _artLayer = [[CALayer alloc] init];
        _artLayer.contentsGravity = kCAGravityResize;
        _artLayer.edgeAntialiasingMask = 0;
        [self.layer addSublayer:_artLayer];

        // Top-right state icons.
        _shuffleIcon = [[UILabel alloc] initWithFrame:CGRectZero];
        _shuffleIcon.text = @"⇄";
        _shuffleIcon.font = [UIFont boldSystemFontOfSize:18];
        _shuffleIcon.textColor = [IPCClassicTheme textDark];
        _shuffleIcon.backgroundColor = [UIColor clearColor];
        _shuffleIcon.hidden = YES;
        [self addSubview:_shuffleIcon];
        _repeatIcon = [[UILabel alloc] initWithFrame:CGRectZero];
        _repeatIcon.text = @"↻";
        _repeatIcon.font = [UIFont boldSystemFontOfSize:18];
        _repeatIcon.textColor = [IPCClassicTheme textDark];
        _repeatIcon.backgroundColor = [UIColor clearColor];
        _repeatIcon.hidden = YES;
        [self addSubview:_repeatIcon];

        // Metadata.
        _titleClip = [[UIView alloc] initWithFrame:CGRectZero];
        _titleClip.clipsToBounds = YES;
        _titleClip.backgroundColor = [UIColor clearColor];
        [self addSubview:_titleClip];

        _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        _titleLabel.font = [UIFont boldSystemFontOfSize:18];
        _titleLabel.textColor = [IPCClassicTheme textDark];
        _titleLabel.backgroundColor = [UIColor clearColor];
        [_titleClip addSubview:_titleLabel];

        _artistLabel = [self newMetaLabel];
        _albumLabel = [self newMetaLabel];
        _queueLabel = [self newMetaLabel];
        _queueLabel.font = [UIFont boldSystemFontOfSize:12];
        _queueLabel.textColor = [IPCClassicTheme textDark];
        [self addSubview:_artistLabel];
        [self addSubview:_albumLabel];
        [self addSubview:_queueLabel];

        _stars = [[NSMutableArray alloc] init];
        NSInteger i;
        for (i = 0; i < 5; i++) {
            UILabel *star = [[UILabel alloc] initWithFrame:CGRectZero];
            star.text = @"★";
            star.font = [UIFont boldSystemFontOfSize:20];
            star.textColor = [IPCClassicTheme rgb:205 g:205 b:205];
            star.textAlignment = UITextAlignmentCenter;
            star.backgroundColor = [UIColor clearColor];
            star.hidden = NO;
            [_stars addObject:star];
            [star release];
        }

        // The pager is a single fixed-size strip. Pages live at canonical
        // slots; a transition temporarily moves the destination next to the
        // current page and slides exactly one page width. That keeps every
        // change smooth and makes the return-to-progress move a single page.
        _pager = [[UIView alloc] initWithFrame:
            CGRectMake(IPC_NP_BAR_X, IPC_NP_BAR_Y, IPC_NP_BAR_W, IPC_NP_BAR_H)];
        _pager.clipsToBounds = YES;
        _pager.backgroundColor = [UIColor clearColor];
        [self addSubview:_pager];

        _pagesContainer = [[UIView alloc] initWithFrame:
            CGRectMake(0, 0, IPC_NP_PAGE_W * IPC_NP_SLOT_COUNT, IPC_NP_BAR_H)];
        _pagesContainer.backgroundColor = [UIColor clearColor];
        [_pager addSubview:_pagesContainer];

        [self buildSeekPage];
        [self buildScrubberPage];
        [self buildVolumePage];
        [self buildRatingPage];
        [self buildShufflePage];

        [self canonicalizePageViews];
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _pagesContainer.transform = CGAffineTransformIdentity;
        [CATransaction commit];

        _page = IPCNowPageSeek;
        _transitionDest = -1;
        _transitioning = NO;
        _audio = [IPCAudioController shared];
        [self updateProgressLayers];
        [self updateScrubberUI];
        [self updateVolumeUI];
        [self updateRatingUI];
        [self updateShuffleUIAnimated:NO];
    }
    return self;
}

- (UILabel *)newMetaLabel {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.font = [UIFont boldSystemFontOfSize:14];
    l.textColor = [IPCClassicTheme dim];
    l.backgroundColor = [UIColor clearColor];
    return l;
}

- (void)dealloc {
    [self stopTimers];
    [_item release];
    [_compositedArt release];
    [_artLayer release];
    [_titleClip release];
    [_titleLabel release];
    [_artistLabel release];
    [_albumLabel release];
    [_queueLabel release];
    [_elapsedLabel release];
    [_remainingLabel release];
    [_shuffleIcon release];
    [_repeatIcon release];
    [_pager release];
    [_pagesContainer release];
    [_seekPage release];
    [_scrubberPage release];
    [_volumePage release];
    [_ratingPage release];
    [_shufflePage release];
    [_seekTrack release];
    [_seekFill release];
    [_seekRefl release];
    [_scrubElapsedLabel release];
    [_scrubRemainingLabel release];
    [_scrubTrack release];
    [_scrubThumb release];
    [_scrubRefl release];
    [_volFill release];
    [_volRefl release];
    [_stars release];
    [_shuffleBG release];
    [_shufflePill release];
    [_shuffleOff release];
    [_shuffleSongs release];
    [_shuffleAlbums release];
    [super dealloc];
}

- (void)layoutSubviews {
    [super layoutSubviews];

    _shuffleIcon.frame = CGRectMake(266, 2, 18, 18);
    _repeatIcon.frame = CGRectMake(292, 2, 18, 18);

    _artLayer.bounds = CGRectMake(0, 0, IPC_NP_ART_W + 2, IPC_NP_ART_H + IPC_NP_REFL_H + 2);
    _artLayer.position = CGPointMake(IPC_NP_ART_X + IPC_NP_ART_W * 0.5f,
                                     IPC_NP_ART_Y + (IPC_NP_ART_H + IPC_NP_REFL_H) * 0.5f);
    CATransform3D t = CATransform3DIdentity;
    t.m34 = 0.003f;
    t = CATransform3DRotate(t, -0.12f, 0, 1, 0);
    _artLayer.transform = t;

    _titleClip.frame = CGRectMake(IPC_NP_META_X, 28, IPC_NP_META_W, 22);
    _artistLabel.frame = CGRectMake(IPC_NP_META_X, 55, IPC_NP_META_W, 18);
    _albumLabel.frame = CGRectMake(IPC_NP_META_X, 78, IPC_NP_META_W, 18);
    NSInteger i;
    for (i = 0; i < 5; i++)
        [[_stars objectAtIndex:i] setFrame:CGRectMake(IPC_NP_META_X + i * 16, 101, 16, 16)];
    _queueLabel.frame = CGRectMake(IPC_NP_META_X, 128, IPC_NP_META_W, 16);

    _pager.frame = CGRectMake(IPC_NP_BAR_X, IPC_NP_BAR_Y, IPC_NP_BAR_W, IPC_NP_BAR_H);

    [self layoutPageContents];

    if (!_transitioning) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [self canonicalizePageViews];
        _pagesContainer.transform =
            CGAffineTransformMakeTranslation(-_page * IPC_NP_PAGE_W, 0);
        [CATransaction commit];
    }

    [self updateProgressLayers];
    [self updateScrubberUI];
    [self updateVolumeUI];
    [self updateRatingUI];
    [self updateShuffleUIAnimated:NO];
}

#pragma mark - Pager geometry

- (UIView *)viewForPage:(NSInteger)page {
    switch (page) {
        case IPCNowPageSeek:     return _seekPage;
        case IPCNowPageScrubber: return _scrubberPage;
        case IPCNowPageVolume:   return _volumePage;
        case IPCNowPageRating:   return _ratingPage;
        case IPCNowPageShuffle:  return _shufflePage;
    }
    return nil;
}

- (void)canonicalizePageViews {
    NSInteger i;
    for (i = IPCNowPageSeek; i <= IPCNowPageShuffle; i++) {
        UIView *v = [self viewForPage:i];
        v.frame = CGRectMake(i * IPC_NP_PAGE_W, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H);
    }
}

- (void)layoutPageContents {
    _elapsedLabel.frame = CGRectMake(0, IPC_NP_TRACK_Y, IPC_NP_LABEL_W, IPC_NP_TRACK_H);
    _remainingLabel.frame = CGRectMake(IPC_NP_REM_X, IPC_NP_TRACK_Y, IPC_NP_REM_W, IPC_NP_TRACK_H);
    _seekTrack.frame = CGRectMake(IPC_NP_TRACK_X, IPC_NP_TRACK_Y, IPC_NP_TRACK_W, IPC_NP_TRACK_H);

    _scrubElapsedLabel.frame = CGRectMake(0, IPC_NP_TRACK_Y, IPC_NP_LABEL_W, IPC_NP_TRACK_H);
    _scrubRemainingLabel.frame = CGRectMake(IPC_NP_REM_X, IPC_NP_TRACK_Y, IPC_NP_REM_W, IPC_NP_TRACK_H);
    _scrubTrack.frame = CGRectMake(IPC_NP_TRACK_X, IPC_NP_TRACK_Y, IPC_NP_TRACK_W, IPC_NP_TRACK_H);

    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        star.frame = CGRectMake(90 + i * 24, 3, 24, 24);
    }

    _shuffleBG.frame = CGRectMake(86, 5, 162, 24);
    _shufflePill.frame = CGRectMake(86, 5, 54, 24);
    _shuffleOff.frame = CGRectMake(86, 5, 54, 24);
    _shuffleSongs.frame = CGRectMake(140, 5, 54, 24);
    _shuffleAlbums.frame = CGRectMake(194, 5, 54, 24);
}

#pragma mark - Pages

- (void)addTrackGradientTo:(UIView *)track {
    CAGradientLayer *g = [[CAGradientLayer alloc] init];
    g.frame = track.bounds;
    g.colors = [NSArray arrayWithObjects:
        (id)[IPCClassicTheme rgb:255 g:255 b:255].CGColor,
        (id)[IPCClassicTheme rgb:227 g:227 b:227].CGColor,
        (id)[IPCClassicTheme rgb:237 g:237 b:237].CGColor, nil];
    g.locations = [NSArray arrayWithObjects:
        [NSNumber numberWithFloat:0.0f],
        [NSNumber numberWithFloat:0.6f],
        [NSNumber numberWithFloat:1.0f], nil];
    g.startPoint = CGPointMake(0.5, 0);
    g.endPoint = CGPointMake(0.5, 1);
    [track.layer insertSublayer:g atIndex:0];
    [g release];
}

- (UIView *)newTrackView {
    UIView *track = [[[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_TRACK_X, IPC_NP_TRACK_Y, IPC_NP_TRACK_W, IPC_NP_TRACK_H)] autorelease];
    track.backgroundColor = [IPCClassicTheme rgb:240 g:240 b:240];
    track.layer.borderWidth = 1.0f;
    track.layer.borderColor = [IPCClassicTheme rgb:184 g:184 b:184].CGColor;
    [self addTrackGradientTo:track];
    return track;
}

- (UILabel *)newTimeLabel {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.font = [UIFont boldSystemFontOfSize:12];
    l.textColor = [IPCClassicTheme textDark];
    l.backgroundColor = [UIColor clearColor];
    return l;
}

- (void)buildSeekPage {
    _seekPage = [[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_PAGE_W * IPCNowPageSeek, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    _seekPage.backgroundColor = [UIColor whiteColor];

    _elapsedLabel = [[self newTimeLabel] retain];
    _elapsedLabel.textAlignment = UITextAlignmentLeft;
    _elapsedLabel.text = @"0:00";
    [_seekPage addSubview:_elapsedLabel];

    _remainingLabel = [[self newTimeLabel] retain];
    _remainingLabel.textAlignment = UITextAlignmentRight;
    _remainingLabel.text = @"- 0:00";
    [_seekPage addSubview:_remainingLabel];

    _seekTrack = [[self newTrackView] retain];
    [_seekPage addSubview:_seekTrack];

    _seekFill = [[CAGradientLayer alloc] init];
    _seekFill.colors = [NSArray arrayWithObjects:
        (id)[IPCClassicTheme rgb:134 g:171 b:255].CGColor,
        (id)[IPCClassicTheme rgb:50 g:163 b:255].CGColor, nil];
    _seekFill.startPoint = CGPointMake(0.5, 0);
    _seekFill.endPoint = CGPointMake(0.5, 1);
    [_seekTrack.layer addSublayer:_seekFill];

    _seekRefl = [[CAGradientLayer alloc] init];
    _seekRefl.colors = [NSArray arrayWithObjects:
        (id)[UIColor colorWithRed:50/255.0f green:163/255.0f blue:255/255.0f alpha:0.26f].CGColor,
        (id)[UIColor colorWithRed:50/255.0f green:163/255.0f blue:255/255.0f alpha:0.0f].CGColor, nil];
    _seekRefl.startPoint = CGPointMake(0.5, 0);
    _seekRefl.endPoint = CGPointMake(0.5, 1);
    [_seekPage.layer addSublayer:_seekRefl];

    [_pagesContainer addSubview:_seekPage];
}

- (void)buildScrubberPage {
    _scrubberPage = [[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_PAGE_W * IPCNowPageScrubber, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    _scrubberPage.backgroundColor = [UIColor whiteColor];

    _scrubElapsedLabel = [[self newTimeLabel] retain];
    _scrubElapsedLabel.textAlignment = UITextAlignmentLeft;
    _scrubElapsedLabel.text = @"0:00";
    [_scrubberPage addSubview:_scrubElapsedLabel];

    _scrubRemainingLabel = [[self newTimeLabel] retain];
    _scrubRemainingLabel.textAlignment = UITextAlignmentRight;
    _scrubRemainingLabel.text = @"- 0:00";
    [_scrubberPage addSubview:_scrubRemainingLabel];

    _scrubTrack = [[self newTrackView] retain];
    [_scrubberPage addSubview:_scrubTrack];

    _scrubThumb = [[CALayer alloc] init];
    _scrubThumb.bounds = CGRectMake(0, 0, 13, 13);
    _scrubThumb.backgroundColor = [IPCClassicTheme rgb:50 g:163 b:255].CGColor;
    _scrubThumb.transform = CATransform3DMakeRotation(M_PI_4, 0, 0, 1);
    [_scrubberPage.layer addSublayer:_scrubThumb];

    _scrubRefl = [[CALayer alloc] init];
    _scrubRefl.bounds = CGRectMake(0, 0, 13, 13);
    _scrubRefl.backgroundColor = [IPCClassicTheme rgb:50 g:163 b:255].CGColor;
    _scrubRefl.opacity = 0.22f;
    _scrubRefl.transform = CATransform3DMakeRotation(M_PI_4, 0, 0, 1);
    [_scrubberPage.layer addSublayer:_scrubRefl];

    [_pagesContainer addSubview:_scrubberPage];
}

- (void)buildVolumePage {
    _volumePage = [[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_PAGE_W * IPCNowPageVolume, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    _volumePage.backgroundColor = [UIColor whiteColor];

    UILabel *minus = [[UILabel alloc] initWithFrame:CGRectMake(0, IPC_NP_TRACK_Y, 20, IPC_NP_TRACK_H)];
    minus.text = @"−";
    minus.font = [UIFont boldSystemFontOfSize:18];
    minus.textColor = [IPCClassicTheme textDark];
    minus.textAlignment = UITextAlignmentLeft;
    [_volumePage addSubview:minus];
    [minus release];

    UILabel *plus = [[UILabel alloc] initWithFrame:CGRectMake(280, IPC_NP_TRACK_Y, 20, IPC_NP_TRACK_H)];
    plus.text = @"+";
    plus.font = [UIFont boldSystemFontOfSize:18];
    plus.textColor = [IPCClassicTheme textDark];
    plus.textAlignment = UITextAlignmentRight;
    [_volumePage addSubview:plus];
    [plus release];

    UIView *track = [[[UIView alloc] initWithFrame:CGRectMake(22, IPC_NP_TRACK_Y, 256, IPC_NP_TRACK_H)] autorelease];
    track.backgroundColor = [IPCClassicTheme rgb:240 g:240 b:240];
    track.layer.borderWidth = 1.0f;
    track.layer.borderColor = [IPCClassicTheme rgb:184 g:184 b:184].CGColor;
    [self addTrackGradientTo:track];
    [_volumePage addSubview:track];

    _volFill = [[CAGradientLayer alloc] init];
    _volFill.colors = [NSArray arrayWithObjects:
        (id)[IPCClassicTheme rgb:134 g:171 b:255].CGColor,
        (id)[IPCClassicTheme rgb:50 g:163 b:255].CGColor, nil];
    _volFill.startPoint = CGPointMake(0.5, 0);
    _volFill.endPoint = CGPointMake(0.5, 1);
    [track.layer addSublayer:_volFill];

    _volRefl = [[CAGradientLayer alloc] init];
    _volRefl.colors = [NSArray arrayWithObjects:
        (id)[UIColor colorWithRed:50/255.0f green:163/255.0f blue:255/255.0f alpha:0.26f].CGColor,
        (id)[UIColor colorWithRed:50/255.0f green:163/255.0f blue:255/255.0f alpha:0.0f].CGColor, nil];
    _volRefl.startPoint = CGPointMake(0.5, 0);
    _volRefl.endPoint = CGPointMake(0.5, 1);
    [_volumePage.layer addSublayer:_volRefl];

    [_pagesContainer addSubview:_volumePage];
}

- (void)buildRatingPage {
    _ratingPage = [[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_PAGE_W * IPCNowPageRating, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    _ratingPage.backgroundColor = [UIColor whiteColor];
    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        [star removeFromSuperview];
        [_ratingPage addSubview:star];
    }
    [_pagesContainer addSubview:_ratingPage];
}

- (void)buildShufflePage {
    _shufflePage = [[UIView alloc] initWithFrame:
        CGRectMake(IPC_NP_PAGE_W * IPCNowPageShuffle, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    _shufflePage.backgroundColor = [UIColor whiteColor];

    UILabel *icon = [[UILabel alloc] initWithFrame:CGRectMake(52, 5, 22, 24)];
    icon.text = @"⇄";
    icon.font = [UIFont boldSystemFontOfSize:20];
    icon.textColor = [IPCClassicTheme textDark];
    icon.textAlignment = UITextAlignmentCenter;
    icon.backgroundColor = [UIColor clearColor];
    [_shufflePage addSubview:icon];
    [icon release];

    _shuffleBG = [[UIView alloc] initWithFrame:CGRectMake(86, 5, 162, 24)];
    _shuffleBG.backgroundColor = [IPCClassicTheme rgb:230 g:230 b:230];
    _shuffleBG.layer.cornerRadius = 5.0f;
    [_shufflePage addSubview:_shuffleBG];

    _shufflePill = [[UIView alloc] initWithFrame:CGRectMake(86, 5, 54, 24)];
    _shufflePill.backgroundColor = [UIColor whiteColor];
    _shufflePill.layer.cornerRadius = 4.0f;
    _shufflePill.layer.borderWidth = 0.5f;
    _shufflePill.layer.borderColor = [IPCClassicTheme rgb:180 g:180 b:180].CGColor;
    [_shufflePage addSubview:_shufflePill];

    _shuffleOff = [[self newSegmentLabel:@"Off"] retain];
    _shuffleSongs = [[self newSegmentLabel:@"Songs"] retain];
    _shuffleAlbums = [[self newSegmentLabel:@"Albums"] retain];
    [_shufflePage addSubview:_shuffleOff];
    [_shufflePage addSubview:_shuffleSongs];
    [_shufflePage addSubview:_shuffleAlbums];

    [_pagesContainer addSubview:_shufflePage];
}

- (UILabel *)newSegmentLabel:(NSString *)text {
    UILabel *l = [[[UILabel alloc] initWithFrame:CGRectZero] autorelease];
    l.text = text;
    l.font = [UIFont boldSystemFontOfSize:12];
    l.textColor = [IPCClassicTheme textDark];
    l.textAlignment = UITextAlignmentCenter;
    l.backgroundColor = [UIColor clearColor];
    return l;
}

#pragma mark - Data

- (void)setItem:(IPCMediaItem *)item {
    if (_item == item) return;
    [_item release];
    _item = [item retain];

    if (!item) {
        _artLayer.contents = nil;
        [_titleLabel.layer removeAllAnimations];
        _titleLabel.text = @"Not Playing";
        _titleLabel.frame = CGRectMake(0, 0, IPC_NP_META_W, 22);
        _artistLabel.text = @"";
        _albumLabel.text = @"";
        _queueLabel.text = @"";
        _rating = 0;
        [self updateRatingUI];
        return;
    }

    UIImage *art = [item artworkWithSize:CGSizeMake(300, 300)];
    if (!art) art = [[IPCThemeManager current] imageNamed:@"default_album_cover"];
    [_compositedArt release];
    _compositedArt = nil;
    if (art) {
        CGImageRef cg = [self createArtImage:art];
        if (cg) {
            _compositedArt = [[UIImage alloc] initWithCGImage:cg];
            CGImageRelease(cg);
        }
    }

    CATransition *fade = [CATransition animation];
    fade.type = kCATransitionFade;
    fade.duration = 0.30;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    [_artLayer addAnimation:fade forKey:@"trackFade"];
    _artLayer.contents = (id)_compositedArt.CGImage;

    _rating = 0;
    _titleLabel.text = [item displayTitle];
    _artistLabel.text = [item displayArtist];
    _albumLabel.text = [item album] ? [item album] : @"";
    [self setMarqueeTitle:_titleLabel.text];
    [self setQueueIndex:_queueIndex count:_queueCount];
    [self updateRatingUI];
}

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
}

- (void)setQueueIndex:(NSInteger)index count:(NSInteger)count {
    _queueIndex = index;
    _queueCount = count;
    if (count > 0)
        _queueLabel.text = [NSString stringWithFormat:@"%d of %d", (int)index + 1, (int)count];
    else
        _queueLabel.text = @"";
}

- (void)prepareForDisplay {
    [self transitionDidFinish];
    [self goToPage:IPCNowPageSeek animated:NO];
    [self updateProgressLayers];
    [self updateScrubberUI];
    [self updateVolumeUI];
    [self updateRatingUI];
    [self updateShuffleUIAnimated:NO];
    [self updateStateIcons];
    [self setNeedsLayout];
}

- (void)updateTime:(NSTimeInterval)currentTime duration:(NSTimeInterval)duration {
    _duration = duration;
    if (!(_page == IPCNowPageScrubber && _scrubDirty))
        _currentTime = currentTime;
    [self updateProgressLayers];
    [self updateScrubberUI];
    [self updateStateIcons];
}

- (void)updateProgressLayers {
    CGFloat frac = _duration > 0.1 ? (CGFloat)(_currentTime / _duration) : 0;
    frac = IPCClamp(frac, 0, 1);
    CGFloat w = floorf(IPC_NP_TRACK_W * frac);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _seekFill.frame = CGRectMake(0, 0, w, IPC_NP_TRACK_H);
    _seekRefl.frame = CGRectMake(IPC_NP_TRACK_X, 22, w, 11);
    [CATransaction commit];

    NSInteger cur = (NSInteger)_currentTime;
    NSInteger dur = (NSInteger)_duration;
    if (dur < cur) dur = cur;
    _elapsedLabel.text = [NSString stringWithFormat:@"%d:%02d",
        (int)(cur / 60), (int)(cur % 60)];
    _remainingLabel.text = [NSString stringWithFormat:@"- %d:%02d",
        (int)((dur - cur) / 60), (int)((dur - cur) % 60)];
}

- (void)updateScrubberUI {
    CGFloat frac = _duration > 0.1 ? (CGFloat)(_scrubSeconds / _duration) : 0;
    frac = IPCClamp(frac, 0, 1);
    CGFloat x = floorf(IPC_NP_TRACK_X + IPC_NP_TRACK_W * frac) + 0.5f;

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _scrubThumb.position = CGPointMake(x, 12);
    _scrubRefl.position = CGPointMake(x, 28);
    [CATransaction commit];

    NSInteger cur = _scrubDirty ? _scrubSeconds : (NSInteger)_currentTime;
    NSInteger dur = (NSInteger)_duration;
    if (dur < cur) dur = cur;
    _scrubElapsedLabel.text = [NSString stringWithFormat:@"%d:%02d",
        (int)(cur / 60), (int)(cur % 60)];
    _scrubRemainingLabel.text = [NSString stringWithFormat:@"- %d:%02d",
        (int)((dur - cur) / 60), (int)((dur - cur) % 60)];
}

- (void)updateVolumeUI {
    float v = [_audio volume];
    CGFloat w = floorf(256.0f * IPCClamp(v, 0, 1));

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _volFill.frame = CGRectMake(0, 0, w, IPC_NP_TRACK_H);
    _volRefl.frame = CGRectMake(22, 22, w, 11);
    [CATransaction commit];
}

- (void)updateRatingUI {
    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        star.hidden = NO;
        star.textColor = (i < _rating) ? [IPCClassicTheme accent]
                                      : [IPCClassicTheme rgb:205 g:205 b:205];
    }
}

- (void)updateStateIcons {
    _shuffleIcon.hidden = ([_audio shuffleMode] == 0);
    NSInteger rp = [_audio repeatMode];
    _repeatIcon.hidden = (rp == 0);
    _repeatIcon.text = (rp == 1) ? @"↻¹" : @"↻";
}

- (void)updateShuffleUIAnimated:(BOOL)animated {
    CGFloat x = 86 + 54 * _shuffleMode;
    if (animated) {
        [UIView beginAnimations:@"shufflePill" context:NULL];
        [UIView setAnimationDuration:0.18];
        [UIView setAnimationCurve:UIViewAnimationCurveEaseOut];
        _shufflePill.frame = CGRectMake(x, 5, 54, 24);
        [UIView commitAnimations];
    } else {
        _shufflePill.frame = CGRectMake(x, 5, 54, 24);
    }
    _shuffleOff.textColor = (_shuffleMode == 0) ? [IPCClassicTheme accent] : [IPCClassicTheme textDark];
    _shuffleSongs.textColor = (_shuffleMode == 1) ? [IPCClassicTheme accent] : [IPCClassicTheme textDark];
    _shuffleAlbums.textColor = (_shuffleMode == 2) ? [IPCClassicTheme accent] : [IPCClassicTheme textDark];
}

- (void)setMarqueeTitle:(NSString *)title {
    [_titleLabel.layer removeAllAnimations];
    _titleLabel.text = title;
    CGSize textSize = [title sizeWithFont:_titleLabel.font];
    CGFloat boxW = IPC_NP_META_W;
    _titleLabel.frame = CGRectMake(0, 0, MAX(textSize.width, boxW), 22);
    if (textSize.width <= boxW) return;

    CGFloat travel = textSize.width - boxW + 12;
    CFTimeInterval dur = (CFTimeInterval)(travel / 28.0f);
    CABasicAnimation *anim = [CABasicAnimation animationWithKeyPath:@"position.x"];
    anim.fromValue = [NSNumber numberWithFloat:_titleLabel.layer.position.x];
    anim.toValue = [NSNumber numberWithFloat:_titleLabel.layer.position.x - travel];
    anim.duration = dur;
    anim.beginTime = CACurrentMediaTime() + 1.2;
    anim.autoreverses = YES;
    anim.repeatCount = HUGE_VALF;
    anim.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [_titleLabel.layer addAnimation:anim forKey:@"marquee"];
}

#pragma mark - Artwork

- (CGImageRef)createArtImage:(UIImage *)img {
    const int pad = 1;
    const int artW = 150, artH = 150, reflH = 50;
    const int ctxW = artW + pad * 2;
    const int ctxH = artH + reflH + pad * 2;
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, ctxW, ctxH, 8, ctxW * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    if (!ctx) { CGColorSpaceRelease(cs); return NULL; }
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);

    CGSize sz = img.size;
    CGFloat scale = MIN((CGFloat)artW / MAX(sz.width, 1),
                        (CGFloat)artH / MAX(sz.height, 1));
    if (scale > 1.0f) scale = 1.0f;
    CGFloat dw = floorf(sz.width * scale);
    CGFloat dh = floorf(sz.height * scale);
    CGFloat dx = pad + floorf((artW - dw) * 0.5f);

    CGContextDrawImage(ctx, CGRectMake(dx, pad + reflH, dw, dh), img.CGImage);

    CGRect reflRect = CGRectMake(dx, pad, dw, reflH);
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, reflRect);
    CGContextTranslateCTM(ctx, 0, pad + reflH);
    CGContextScaleCTM(ctx, 1, -1);
    CGContextDrawImage(ctx, CGRectMake(dx, 0, dw, dh), img.CGImage);
    CGContextRestoreGState(ctx);

    CGFloat comps[8] = {1,1,1,0.40f, 1,1,1,1.0f};
    CGFloat locs[2] = {0,1};
    CGGradientRef grad = CGGradientCreateWithColorComponents(cs, comps, locs, 2);
    if (grad) {
        CGContextSaveGState(ctx);
        CGContextClipToRect(ctx, reflRect);
        CGContextDrawLinearGradient(ctx, grad,
            CGPointMake(0, pad + reflH), CGPointMake(0, pad), 0);
        CGContextRestoreGState(ctx);
        CGGradientRelease(grad);
    }

    CGImageRef out = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    CGColorSpaceRelease(cs);
    return out;
}

#pragma mark - Pager transitions

- (void)goToPage:(NSInteger)dest animated:(BOOL)animated {
    [self transitionDidFinish];
    if (![self viewForPage:dest] || dest == _page) {
        [self restartInactivityTimer];
        return;
    }

    // Forward carousel: the destination is parked one slot to the right, then
    // the strip slides exactly one page. Slots are reused and the page snaps
    // back to its canonical slot once the animation ends.
    NSInteger slot = _page + 1;
    if (slot >= IPC_NP_SLOT_COUNT) slot = 0;

    _transitionDest = dest;
    _transitioning = YES;

    UIView *fromView = [self viewForPage:_page];
    UIView *destView = [self viewForPage:dest];
    [_pagesContainer bringSubviewToFront:destView];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    fromView.frame = CGRectMake(_page * IPC_NP_PAGE_W, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H);
    destView.frame = CGRectMake(slot * IPC_NP_PAGE_W, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H);
    _pagesContainer.transform =
        CGAffineTransformMakeTranslation(-_page * IPC_NP_PAGE_W, 0);
    [CATransaction commit];

    CGAffineTransform end =
        CGAffineTransformMakeTranslation(-slot * IPC_NP_PAGE_W, 0);

    if (animated) {
        _transitionToken++;
        NSString *animID = [NSString stringWithFormat:@"ipcPage-%lu",
                            (unsigned long)_transitionToken];
        [UIView beginAnimations:animID context:NULL];
        [UIView setAnimationDuration:0.28];
        [UIView setAnimationCurve:UIViewAnimationCurveEaseInOut];
        [UIView setAnimationBeginsFromCurrentState:NO];
        [UIView setAnimationDelegate:self];
        [UIView setAnimationDidStopSelector:@selector(pageAnimationDidStop:finished:context:)];
        _pagesContainer.transform = end;
        [UIView commitAnimations];
    } else {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _pagesContainer.transform = end;
        [CATransaction commit];
        [self transitionDidFinish];
    }
}

- (void)transitionDidFinish {
    if (!_transitioning || _transitionDest < 0) return;

    NSInteger dest = _transitionDest;
    _transitioning = NO;
    _transitionDest = -1;

    [_pagesContainer.layer removeAllAnimations];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self canonicalizePageViews];
    _pagesContainer.transform =
        CGAffineTransformMakeTranslation(-dest * IPC_NP_PAGE_W, 0);
    [CATransaction commit];

    _page = dest;
    [self restartInactivityTimer];
}

- (void)pageAnimationDidStop:(NSString *)animationID
                    finished:(BOOL)finished
                     context:(void *)context {
    NSString *expected = [NSString stringWithFormat:@"ipcPage-%lu",
                          (unsigned long)_transitionToken];
    if (![animationID isEqualToString:expected]) return;
    [self transitionDidFinish];
}

- (void)returnToSeekBar {
    if (_page == IPCNowPageScrubber) [self commitScrubberIfDirty];
    if (_page == IPCNowPageShuffle) {
        [_audio setShuffleMode:_shuffleMode];
        [self updateStateIcons];
    }
    [self goToPage:IPCNowPageSeek animated:YES];
}

- (void)restartInactivityTimer {
    [_inactivityTimer invalidate];
    _inactivityTimer = nil;
    if (_transitioning) return;
    if (_page == IPCNowPageSeek) return;
    _inactivityTimer = [NSTimer scheduledTimerWithTimeInterval:4.0
                                                        target:self
                                                      selector:@selector(inactivityFired:)
                                                      userInfo:nil
                                                       repeats:NO];
}

- (void)inactivityFired:(NSTimer *)t {
    if (_page == IPCNowPageScrubber) [self commitScrubberIfDirty];
    [self returnToSeekBar];
}

#pragma mark - Actions

- (void)adjustVolumeBy:(NSInteger)dir {
    float old = [_audio volume];
    float v = (float)IPCClamp(old + dir * 0.05f, 0, 1);
    if (fabsf(v - old) < 0.001f) [[IPCFeedback shared] playBoundaryBump];
    else [_audio setVolume:v];
    [self updateVolumeUI];
}

- (void)handleWheelStep:(NSInteger)dir {
    [self transitionDidFinish];

    switch (_page) {
        case IPCNowPageScrubber:
            [self stepScrubberBy:dir];
            break;
        case IPCNowPageRating: {
            NSInteger old = _rating;
            _rating = (NSInteger)IPCClamp(_rating + dir, 0, 5);
            if (_rating == old) [[IPCFeedback shared] playBoundaryBump];
            [self updateRatingUI];
            break;
        }
        case IPCNowPageShuffle:
            _shuffleMode = (_shuffleMode + dir + 3) % 3;
            [self updateShuffleUIAnimated:YES];
            break;
        case IPCNowPageVolume:
            [self adjustVolumeBy:dir];
            break;
        case IPCNowPageSeek:
        default:
            [self goToPage:IPCNowPageVolume animated:YES];
            [self adjustVolumeBy:dir];
            break;
    }

    if (_page != IPCNowPageSeek) [self restartInactivityTimer];
}

- (void)handleSelectTap {
    [self transitionDidFinish];

    switch (_page) {
        case IPCNowPageSeek:
            _scrubSeconds = (NSInteger)_currentTime;
            _scrubDirty = NO;
            [self updateScrubberUI];
            [self goToPage:IPCNowPageScrubber animated:YES];
            break;
        case IPCNowPageScrubber:
            if ([self commitScrubberIfDirty]) {
                [self returnToSeekBar];
            } else {
                _ratingAtOpen = _rating;
                [self goToPage:IPCNowPageRating animated:YES];
            }
            break;
        case IPCNowPageRating:
            if (_rating != _ratingAtOpen) {
                [self returnToSeekBar];
            } else {
                _shuffleMode = [_audio shuffleMode];
                [self updateShuffleUIAnimated:NO];
                [self goToPage:IPCNowPageShuffle animated:YES];
            }
            break;
        case IPCNowPageShuffle:
            [_audio setShuffleMode:_shuffleMode];
            [self updateStateIcons];
            [self returnToSeekBar];
            break;
        case IPCNowPageVolume:
            [self returnToSeekBar];
            break;
    }
}

- (void)handleSelectLongPress {
    if ([_delegate respondsToSelector:@selector(nowPlayingDidRequestMoreOptions)])
        [_delegate nowPlayingDidRequestMoreOptions];
}

- (void)handleMenuTap {
    if ([_delegate respondsToSelector:@selector(nowPlayingDidRequestPop)])
        [_delegate nowPlayingDidRequestPop];
}

- (void)handlePrevNextTap:(NSInteger)dir {
    if (_page == IPCNowPageShuffle) {
        [self handleWheelStep:dir];
        [[IPCFeedback shared] playTick];
        return;
    }
    if (dir > 0) [_audio next];
    else [_audio previous];
}

- (void)handlePrevNextLongPressStart:(NSInteger)dir {
    _longDir = dir;
    _longSeekTime = _currentTime;
    [_longSeekTimer invalidate];
    _longSeekTimer = [NSTimer scheduledTimerWithTimeInterval:0.05
                                                      target:self
                                                    selector:@selector(longSeekTick:)
                                                    userInfo:nil
                                                     repeats:YES];
}

- (void)longSeekTick:(NSTimer *)t {
    [self restartInactivityTimer];
    if (_page == IPCNowPageScrubber) {
        [self stepScrubberBy:_longDir];
    } else if (_duration > 0.1) {
        _longSeekTime = IPCClamp(_longSeekTime + _longDir * 2.0, 0, _duration);
        [_audio seekToFraction:(CGFloat)(_longSeekTime / _duration)];
    }
}

- (void)handleLongPressEnd {
    [_longSeekTimer invalidate];
    _longSeekTimer = nil;
}

- (void)handlePlayPauseTap {
    [_audio togglePlayPause];
    [self updateStateIcons];
}

- (void)stepScrubberBy:(NSInteger)delta {
    NSInteger old = _scrubSeconds;
    _scrubSeconds = (NSInteger)IPCClamp(_scrubSeconds + delta, 0, (NSInteger)_duration);
    if (_scrubSeconds == old) {
        [[IPCFeedback shared] playBoundaryBump];
        return;
    }
    _scrubDirty = YES;
    [self updateScrubberUI];
    [_scrubCommitTimer invalidate];
    _scrubCommitTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                         target:self
                                                       selector:@selector(scrubberIdle:)
                                                       userInfo:nil
                                                        repeats:NO];
}

- (BOOL)commitScrubberIfDirty {
    [_scrubCommitTimer invalidate];
    _scrubCommitTimer = nil;
    if (!_scrubDirty) return NO;
    _scrubDirty = NO;
    if (_duration > 0.1)
        [_audio seekToFraction:(CGFloat)((CGFloat)_scrubSeconds / _duration)];
    return YES;
}

- (void)scrubberIdle:(NSTimer *)t {
    // Persist the new position but stay on the scrubber. The four-second
    // inactivity timer owns the return to the progress page, matching the
    // reference player instead of snapping back after one second.
    [self commitScrubberIfDirty];
}

- (void)stopTimers {
    [_scrubCommitTimer invalidate]; _scrubCommitTimer = nil;
    [_inactivityTimer invalidate]; _inactivityTimer = nil;
    [_longSeekTimer invalidate]; _longSeekTimer = nil;
    [_titleLabel.layer removeAllAnimations];
}

@end
