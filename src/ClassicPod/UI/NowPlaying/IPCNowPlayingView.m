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
#define IPC_NP_PAGE_COUNT 5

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
            star.font = [UIFont boldSystemFontOfSize:14];
            star.textColor = [IPCClassicTheme accent];
            star.backgroundColor = [UIColor clearColor];
            star.hidden = YES;
            [self addSubview:star];
            [_stars addObject:star];
            [star release];
        }

        // Bottom pager.
        _pager = [[UIView alloc] initWithFrame:CGRectZero];
        _pager.clipsToBounds = YES;
        _pager.backgroundColor = [UIColor clearColor];
        [self addSubview:_pager];

        _pagesContainer = [[UIView alloc] initWithFrame:
            CGRectMake(0, 0, IPC_NP_PAGE_W * IPC_NP_PAGE_COUNT, IPC_NP_BAR_H)];
        _pagesContainer.backgroundColor = [UIColor clearColor];
        [_pager addSubview:_pagesContainer];

        [self buildSeekPage];
        [self buildScrubberPage];
        [self buildRatingPage];
        [self buildShufflePage];
        [self buildVolumePage];

        _page = IPCNowPageSeek;
        _audio = [IPCAudioController shared];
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
    [_seekTrack release];
    [_seekFill release];
    [_seekRefl release];
    [_scrubThumb release];
    [_scrubRefl release];
    [_volFill release];
    [_volRefl release];
    [_stars release];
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
        [[_stars objectAtIndex:i] setFrame:CGRectMake(IPC_NP_META_X + i * 16, 101, 14, 14)];
    _queueLabel.frame = CGRectMake(IPC_NP_META_X, 128, IPC_NP_META_W, 16);

    _pager.frame = CGRectMake(IPC_NP_BAR_X, IPC_NP_BAR_Y, IPC_NP_BAR_W, IPC_NP_BAR_H);
    _pagesContainer.frame = CGRectMake(0, 0,
        IPC_NP_PAGE_W * IPC_NP_PAGE_COUNT, IPC_NP_BAR_H);
    [self layoutPages];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _pagesContainer.transform = CGAffineTransformMakeTranslation(-_page * IPC_NP_PAGE_W, 0);
    [CATransaction commit];
}

- (void)layoutPages {
    // Page 0 - seek
    _elapsedLabel.frame = CGRectMake(0, 2, 38, 20);
    _remainingLabel.frame = CGRectMake(250, 2, 50, 20);
    _seekTrack.frame = CGRectMake(42, 2, 206, 20);
    _seekFill.frame = CGRectMake(0, 0, 0, 20);
    _seekRefl.frame = CGRectMake(42, 22, 0, 11);

    // Page 1 - scrubber
    _scrubThumb.position = CGPointMake(10, 12);
    _scrubRefl.position = CGPointMake(10, 26);

    // Page 2 - stars
    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        star.frame = CGRectMake(90 + i * 24, 4, 24, 24);
    }

    // Page 3 - shuffle
    _shufflePill.frame = CGRectMake(86, 5, 54, 24);
    _shuffleOff.frame = CGRectMake(86, 5, 54, 24);
    _shuffleSongs.frame = CGRectMake(140, 5, 54, 24);
    _shuffleAlbums.frame = CGRectMake(194, 5, 54, 24);

    // Page 4 - volume
    _volFill.frame = CGRectMake(0, 0, 0, 20);
    _volRefl.frame = CGRectMake(22, 22, 0, 11);

    [self updateProgressLayers];
    [self updateScrubberUI];
    [self updateVolumeUI];
    [self updateRatingUI];
    [self updateShuffleUIAnimated:NO];
}

#pragma mark - Pages

- (void)buildSeekPage {
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(0, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    page.backgroundColor = [UIColor clearColor];

    _elapsedLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _elapsedLabel.font = [UIFont boldSystemFontOfSize:12];
    _elapsedLabel.textColor = [IPCClassicTheme textDark];
    _elapsedLabel.textAlignment = UITextAlignmentLeft;
    _elapsedLabel.text = @"0:00";
    [page addSubview:_elapsedLabel];

    _remainingLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _remainingLabel.font = [UIFont boldSystemFontOfSize:12];
    _remainingLabel.textColor = [IPCClassicTheme textDark];
    _remainingLabel.textAlignment = UITextAlignmentRight;
    _remainingLabel.text = @"- 0:00";
    [page addSubview:_remainingLabel];

    _seekTrack = [[UIView alloc] initWithFrame:CGRectZero];
    _seekTrack.backgroundColor = [IPCClassicTheme rgb:231 g:231 b:231];
    _seekTrack.layer.borderWidth = 1.0f;
    _seekTrack.layer.borderColor = [IPCClassicTheme rgb:189 g:189 b:189].CGColor;
    [page addSubview:_seekTrack];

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
    [page.layer addSublayer:_seekRefl];

    [_pagesContainer addSubview:page];
    [page release];
}

- (void)buildScrubberPage {
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(IPC_NP_PAGE_W, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    page.backgroundColor = [UIColor clearColor];
    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(10, 2, 280, 20)];
    track.backgroundColor = [IPCClassicTheme rgb:231 g:231 b:231];
    track.layer.borderWidth = 1.0f;
    track.layer.borderColor = [IPCClassicTheme rgb:189 g:189 b:189].CGColor;
    [page addSubview:track];

    _scrubThumb = [[CALayer alloc] init];
    _scrubThumb.bounds = CGRectMake(0, 0, 14, 14);
    _scrubThumb.backgroundColor = [IPCClassicTheme rgb:50 g:163 b:255].CGColor;
    _scrubThumb.transform = CATransform3DMakeRotation(M_PI_4, 0, 0, 1);
    [page.layer addSublayer:_scrubThumb];

    _scrubRefl = [[CALayer alloc] init];
    _scrubRefl.bounds = CGRectMake(0, 0, 14, 14);
    _scrubRefl.backgroundColor = [IPCClassicTheme rgb:50 g:163 b:255].CGColor;
    _scrubRefl.opacity = 0.22f;
    _scrubRefl.transform = CATransform3DMakeRotation(M_PI_4, 0, 0, 1);
    [page.layer addSublayer:_scrubRefl];

    [_pagesContainer addSubview:page];
    [page release];
}

- (void)buildRatingPage {
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(IPC_NP_PAGE_W * 2, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    page.backgroundColor = [UIColor clearColor];
    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        [star removeFromSuperview];
        [page addSubview:star];
    }
    [_pagesContainer addSubview:page];
    [page release];
}

- (void)buildShufflePage {
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(IPC_NP_PAGE_W * 3, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    page.backgroundColor = [UIColor clearColor];

    UILabel *icon = [[UILabel alloc] initWithFrame:CGRectMake(52, 5, 22, 24)];
    icon.text = @"⇄";
    icon.font = [UIFont boldSystemFontOfSize:20];
    icon.textColor = [IPCClassicTheme textDark];
    [page addSubview:icon];
    [icon release];

    UIView *pill = [[UIView alloc] initWithFrame:CGRectZero];
    pill.backgroundColor = [IPCClassicTheme rgb:230 g:230 b:230];
    pill.layer.cornerRadius = 5.0f;
    [page addSubview:pill];

    _shufflePill = [[UIView alloc] initWithFrame:CGRectZero];
    _shufflePill.backgroundColor = [UIColor whiteColor];
    _shufflePill.layer.cornerRadius = 4.0f;
    _shufflePill.layer.borderWidth = 0.5f;
    _shufflePill.layer.borderColor = [IPCClassicTheme rgb:180 g:180 b:180].CGColor;
    [page addSubview:_shufflePill];

    _shuffleOff = [self newSegmentLabel:@"Off"];
    _shuffleSongs = [self newSegmentLabel:@"Songs"];
    _shuffleAlbums = [self newSegmentLabel:@"Albums"];
    [page addSubview:_shuffleOff];
    [page addSubview:_shuffleSongs];
    [page addSubview:_shuffleAlbums];

    [_pagesContainer addSubview:page];
    [page release];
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

- (void)buildVolumePage {
    UIView *page = [[UIView alloc] initWithFrame:CGRectMake(IPC_NP_PAGE_W * 4, 0, IPC_NP_PAGE_W, IPC_NP_BAR_H)];
    page.backgroundColor = [UIColor clearColor];

    UILabel *minus = [[UILabel alloc] initWithFrame:CGRectMake(0, 2, 18, 20)];
    minus.text = @"−";
    minus.font = [UIFont boldSystemFontOfSize:18];
    minus.textColor = [IPCClassicTheme textDark];
    [page addSubview:minus];
    [minus release];

    UILabel *plus = [[UILabel alloc] initWithFrame:CGRectMake(282, 2, 18, 20)];
    plus.text = @"+";
    plus.font = [UIFont boldSystemFontOfSize:18];
    plus.textColor = [IPCClassicTheme textDark];
    plus.textAlignment = UITextAlignmentRight;
    [page addSubview:plus];
    [plus release];

    UIView *track = [[UIView alloc] initWithFrame:CGRectMake(22, 2, 256, 20)];
    track.backgroundColor = [IPCClassicTheme rgb:231 g:231 b:231];
    track.layer.borderWidth = 1.0f;
    track.layer.borderColor = [IPCClassicTheme rgb:189 g:189 b:189].CGColor;
    [page addSubview:track];
    [_pagesContainer addSubview:page];
    [page release];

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
    [page.layer addSublayer:_volRefl];
}

#pragma mark - Data

- (void)setItem:(IPCMediaItem *)item {
    if (_item == item) return;
    [_item release];
    _item = [item retain];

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
    [self updateRatingUI];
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

- (void)updateTime:(NSTimeInterval)currentTime duration:(NSTimeInterval)duration {
    _duration = duration;
    if (!(_page == IPCNowPageScrubber && _scrubDirty))
        _currentTime = currentTime;
    [self updateProgressLayers];
    [self updateStateIcons];
}

- (void)updateProgressLayers {
    CGFloat frac = _duration > 0.1 ? (CGFloat)(_currentTime / _duration) : 0;
    frac = IPCClamp(frac, 0, 1);
    CGFloat w = 206.0f * frac;
    _seekFill.frame = CGRectMake(0, 0, w, 20);
    _seekRefl.frame = CGRectMake(42, 22, w, 11);

    NSInteger cur = (NSInteger)_currentTime;
    NSInteger dur = (NSInteger)_duration;
    _elapsedLabel.text = [NSString stringWithFormat:@"%d:%02d",
        (int)(cur / 60), (int)(cur % 60)];
    _remainingLabel.text = [NSString stringWithFormat:@"- %d:%02d",
        (int)((dur - cur) / 60), (int)((dur - cur) % 60)];
}

- (void)updateScrubberUI {
    CGFloat frac = _duration > 0.1 ? (CGFloat)(_scrubSeconds / _duration) : 0;
    frac = IPCClamp(frac, 0, 1);
    CGFloat x = 10 + 280 * frac;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _scrubThumb.position = CGPointMake(x, 12);
    _scrubRefl.position = CGPointMake(x, 26);
    [CATransaction commit];
}

- (void)updateVolumeUI {
    float v = [_audio volume];
    CGFloat w = 256.0f * IPCClamp(v, 0, 1);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _volFill.frame = CGRectMake(0, 0, w, 20);
    _volRefl.frame = CGRectMake(22, 22, w, 11);
    [CATransaction commit];
}

- (void)updateRatingUI {
    NSInteger i;
    for (i = 0; i < 5; i++) {
        UILabel *star = [_stars objectAtIndex:i];
        star.hidden = (_rating == 0);
        star.textColor = (i < _rating) ? [IPCClassicTheme accent]
                                      : [IPCClassicTheme rgb:210 g:210 b:210];
    }
}

- (void)updateStateIcons {
    // Show the state glyphs only while the mode is active.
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

#pragma mark - Pages

- (void)goToPage:(IPCNowPage)page animated:(BOOL)animated {
    _page = page;
    CGAffineTransform t = CGAffineTransformMakeTranslation(-page * IPC_NP_PAGE_W, 0);
    if (animated) {
        [UIView beginAnimations:nil context:NULL];
        [UIView setAnimationDuration:0.30];
        [UIView setAnimationCurve:UIViewAnimationCurveEaseInOut];
        [UIView setAnimationBeginsFromCurrentState:YES];
        _pagesContainer.transform = t;
        [UIView commitAnimations];
    } else {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _pagesContainer.transform = t;
        [CATransaction commit];
    }
    [self restartInactivityTimer];
}

- (void)returnToSeekBar {
    if (_page == IPCNowPageShuffle) [self updateShuffleUIAnimated:YES];
    [self goToPage:IPCNowPageSeek animated:YES];
}

- (void)restartInactivityTimer {
    [_inactivityTimer invalidate];
    _inactivityTimer = nil;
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

- (void)handleWheelStep:(NSInteger)dir {
    [self restartInactivityTimer];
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
        case IPCNowPageVolume: {
            float old = [_audio volume];
            float v = (float)IPCClamp(old + dir * 0.05f, 0, 1);
            if (fabsf(v - old) < 0.001f) [[IPCFeedback shared] playBoundaryBump];
            else [_audio setVolume:v];
            [self updateVolumeUI];
            break;
        }
        case IPCNowPageSeek:
        default: {
            [self goToPage:IPCNowPageVolume animated:YES];
            float old = [_audio volume];
            float v = (float)IPCClamp(old + dir * 0.05f, 0, 1);
            if (fabsf(v - old) < 0.001f) [[IPCFeedback shared] playBoundaryBump];
            else [_audio setVolume:v];
            [self updateVolumeUI];
            break;
        }
    }
}

- (void)handleSelectTap {
    [self restartInactivityTimer];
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
        // Advance a local cursor: the 0.5 s audio tick is too coarse to
        // otherwise move during a 50 ms repeat.
        _longSeekTime = IPCClamp(_longSeekTime + _longDir * 2.0, 0, _duration);
        [_audio seekToFraction:(CGFloat)(_longSeekTime / _duration)];
    }
}

- (void)handleLongPressEnd {
    [_longSeekTimer invalidate];
    _longSeekTimer = nil;
}

- (void)handlePlayPauseTap {
    // The bottom wheel button must
    // still pause/resume here or there is no way to stop playback from the
    // primary screen.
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
    if ([self commitScrubberIfDirty]) [self returnToSeekBar];
}

- (void)stopTimers {
    [_scrubCommitTimer invalidate]; _scrubCommitTimer = nil;
    [_inactivityTimer invalidate]; _inactivityTimer = nil;
    [_longSeekTimer invalidate]; _longSeekTimer = nil;
    [_titleLabel.layer removeAllAnimations];
}

@end
