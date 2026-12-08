#import "IPCPreviewArtView.h"
#import "IPCCommon.h"
#import "IPCMenuModels.h"
#import <QuartzCore/QuartzCore.h>
#import <stdlib.h>
#import "IPCThemeManager.h"

static NSString *const kIPCPreviewArtPIDKey = @"ipc.previewArtPID";

// Eight pan directions. The pan only travels 35% of the way from
// begin to end, matching AnimatedAlbumArtScroller.
static const CGPoint kIPCPreviewDirections[8][2] = {
    { { -1.0f, -1.0f }, {  1.0f,  1.0f } }, // topLeft -> bottomRight
    { {  1.0f,  0.0f }, { -1.0f,  0.0f } }, // centerRight -> centerLeft
    { {  0.0f, -1.0f }, {  0.0f,  1.0f } }, // topCenter -> bottomCenter
    { {  0.0f,  1.0f }, {  0.0f, -1.0f } }, // bottomCenter -> topCenter
    { { -1.0f,  1.0f }, {  1.0f, -1.0f } }, // bottomLeft -> topRight
    { { -1.0f,  0.0f }, {  1.0f,  0.0f } }, // centerLeft -> centerRight
    { {  1.0f, -1.0f }, { -1.0f,  1.0f } }, // topRight -> bottomLeft
    { {  1.0f,  1.0f }, { -1.0f, -1.0f } }  // bottomRight -> topLeft
};

@implementation IPCPreviewArtView

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.opaque = YES;
        self.clipsToBounds = YES;
        self.userInteractionEnabled = NO;

        _imageA = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageA.backgroundColor = [UIColor blackColor];
        _imageA.contentMode = UIViewContentModeScaleAspectFill;
        _imageA.clipsToBounds = YES;
        _imageA.userInteractionEnabled = NO;
        _imageA.hidden = YES;
        [self addSubview:_imageA];

        _imageB = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageB.backgroundColor = [UIColor blackColor];
        _imageB.contentMode = UIViewContentModeScaleAspectFill;
        _imageB.clipsToBounds = YES;
        _imageB.userInteractionEnabled = NO;
        _imageB.hidden = YES;
        [self addSubview:_imageB];

        _frontView = _imageA;
        _backView = _imageB;
        _itemIndex = -1;
        _directionIndex = -1;
        _panStart = CGPointMake(0.0f, 0.0f);
        _panEnd = CGPointMake(0.0f, 0.0f);
        _currentPersistentID = 0;
        _lastLayoutSize = CGSizeZero;
    }
    return self;
}

- (void)dealloc {
    [self stopCycleTimer];
    [_items release];
    [_imageA release];
    [_imageB release];
    [super dealloc];
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    if (size.width < 1.0f || size.height < 1.0f) return;
    if (CGSizeEqualToSize(size, _lastLayoutSize)) return;
    _lastLayoutSize = size;

    // Keep both art views at the 1.5x size, at the beginning of the current
    // pan. This matters when the pane is resized; normal animation does not
    // call layout again.
    CGRect start = [self frameForAlignment:_panStart];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _imageA.frame = start;
    _imageB.frame = start;
    [CATransaction commit];
}

#pragma mark - Public API

- (void)setItems:(NSArray *)items {
    [_items release];
    _items = [items copy];

    [self stopCycleTimer];
    [_imageA.layer removeAllAnimations];
    [_imageB.layer removeAllAnimations];
    _itemIndex = -1;
    _displayed = NO;
    _imageA.hidden = YES;
    _imageB.hidden = YES;
    _imageA.image = nil;
    _imageB.image = nil;
    _frontView = _imageA;
    _backView = _imageB;

    if ([_items count] == 0) return;

    _imageA.hidden = NO;
    _imageB.hidden = YES;

    unsigned long long savedPID =
        [[[NSUserDefaults standardUserDefaults] objectForKey:kIPCPreviewArtPIDKey]
            unsignedLongLongValue];
    NSInteger index = [self indexForPersistentID:savedPID];
    if (index < 0) index = [self randomIndexAvoiding:-1];

    [self pickNewDirection];
    [self showItemAtIndex:index];
    if (_active) [self startCycleTimer];
}

- (void)setActive:(BOOL)active {
    if (_active == active) {
        if (active && _displayed && _cycleTimer == nil) {
            [self startPanOnView:_frontView];
            [self startCycleTimer];
        }
        return;
    }

    _active = active;
    if (!active) {
        [self stopCycleTimer];
        // Freeze at the current model end state instead of leaving CA
        // animations running behind a hidden split pane.
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        [_imageA.layer removeAllAnimations];
        [_imageB.layer removeAllAnimations];
        [CATransaction commit];
        return;
    }

    if ([_items count] == 0 || !_displayed) return;

    [self pickNewDirection];
    [self startPanOnView:_frontView];
    [self startCycleTimer];
}

- (void)setCurrentPersistentID:(unsigned long long)pid {
    if (pid == _currentPersistentID) return;

    _currentPersistentID = pid;
    [self persistPID];

    if ([_items count] == 0) return;
    NSInteger index = [self indexForPersistentID:pid];
    if (index < 0) return;
    if (index == _itemIndex && _displayed) return;

    if (_active && _displayed) {
        [self pickNewDirection];
        [self crossfadeToIndex:index];
        [self startCycleTimer];
    } else {
        [self showItemAtIndex:index];
    }
}

- (unsigned long long)currentPersistentID {
    return _currentPersistentID;
}

#pragma mark - Geometry

- (CGRect)frameForAlignment:(CGPoint)alignment {
    CGSize size = self.bounds.size;
    CGFloat w = size.width * 1.5f;
    CGFloat h = size.height * 1.5f;
    // The scaled image is centered, then shifted by the alignment. This is
    // Flutter's Alignment inside Transform.scale(1.5) reduced to a frame.
    CGFloat x = (size.width - w) * 0.5f - alignment.x * (w - size.width) * 0.5f;
    CGFloat y = (size.height - h) * 0.5f - alignment.y * (h - size.height) * 0.5f;
    return CGRectMake(x, y, w, h);
}

#pragma mark - Item handling

- (NSInteger)indexForPersistentID:(unsigned long long)pid {
    if (pid == 0) return -1;
    NSUInteger i;
    NSUInteger count = [_items count];
    for (i = 0; i < count; i++) {
        IPCMediaItem *item = [_items objectAtIndex:i];
        if (item.persistentID == pid) return (NSInteger)i;
    }
    return -1;
}

- (NSInteger)randomIndexAvoiding:(NSInteger)avoid {
    NSInteger count = (NSInteger)[_items count];
    if (count <= 0) return -1;
    if (count == 1) return 0;
    if (avoid < 0) return (NSInteger)(arc4random() % (unsigned)count);

    NSInteger index = (NSInteger)(arc4random() % (unsigned)(count - 1));
    if (index >= avoid) index++;
    return index;
}

- (UIImage *)artworkForItem:(IPCMediaItem *)item {
    UIImage *art = [item artworkWithSize:CGSizeMake(320.0f, 320.0f)];
    if (!art) art = [item artworkWithSize:CGSizeMake(640.0f, 640.0f)];
    if (!art) {
        art = [[IPCThemeManager current] imageNamed:@"default_album_cover"];
    }
    return art;
}

- (void)syncPersistentIDFromCurrentItem {
    if (_itemIndex < 0 || _itemIndex >= (NSInteger)[_items count]) return;
    IPCMediaItem *item = [_items objectAtIndex:_itemIndex];
    unsigned long long pid = item.persistentID;
    if (pid != _currentPersistentID) {
        _currentPersistentID = pid;
        [self persistPID];
    }
}

- (void)persistPID {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:[NSNumber numberWithUnsignedLongLong:_currentPersistentID]
                 forKey:kIPCPreviewArtPIDKey];
}

#pragma mark - Display and animation

- (void)showItemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[_items count]) return;

    _itemIndex = index;
    UIImage *art = [self artworkForItem:[_items objectAtIndex:index]];

    [_frontView.layer removeAllAnimations];
    _frontView.image = art;
    _frontView.alpha = 1.0f;
    _frontView.hidden = NO;
    _frontView.frame = [self frameForAlignment:_panStart];
    [self bringSubviewToFront:_frontView];

    _backView.alpha = 0.0f;
    _backView.hidden = YES;
    _displayed = YES;

    [self syncPersistentIDFromCurrentItem];

    if (_active) [self startPanOnView:_frontView];
}

- (void)crossfadeToIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[_items count]) return;

    UIImageView *oldView = _frontView;
    UIImageView *newView = _backView;
    UIImage *art = [self artworkForItem:[_items objectAtIndex:index]];

    [newView.layer removeAllAnimations];
    newView.image = art;
    newView.frame = [self frameForAlignment:_panStart];
    newView.alpha = 0.0f;
    newView.hidden = NO;
    [self bringSubviewToFront:newView];

    _frontView = newView;
    _backView = oldView;
    _itemIndex = index;
    _displayed = YES;

    if (IPCClassicOSMode()) {
        oldView.alpha = 0.0f;
        newView.alpha = 1.0f;
    } else {
        [UIView beginAnimations:@"ipcPreviewFade" context:NULL];
        [UIView setAnimationDuration:1.0];
        [UIView setAnimationCurve:UIViewAnimationCurveLinear];
        oldView.alpha = 0.0f;
        newView.alpha = 1.0f;
        [UIView commitAnimations];
    }

    [self syncPersistentIDFromCurrentItem];
    [self startPanOnView:newView];
}

- (void)startPanOnView:(UIImageView *)view {
    CGSize size = self.bounds.size;
    if (!view || size.width < 1.0f || size.height < 1.0f) return;

    CGRect start = [self frameForAlignment:_panStart];
    CGRect end = [self frameForAlignment:_panEnd];

    if (IPCClassicOSMode()) {
        view.frame = end;
        return;
    }
    view.frame = start;
    [UIView beginAnimations:@"ipcPreviewPan" context:NULL];
    [UIView setAnimationDuration:7.0];
    [UIView setAnimationCurve:UIViewAnimationCurveLinear];
    [UIView setAnimationBeginsFromCurrentState:YES];
    view.frame = end;
    [UIView commitAnimations];
}

- (void)pickNewDirection {
    NSInteger previous = _directionIndex;
    NSInteger next = (NSInteger)(arc4random() % 8);
    if (previous >= 0) {
        next = (NSInteger)(arc4random() % 7);
        if (next >= previous) next++;
    }
    _directionIndex = next;

    CGPoint begin = kIPCPreviewDirections[next][0];
    CGPoint end = kIPCPreviewDirections[next][1];
    _panStart = begin;
    _panEnd = CGPointMake(begin.x + (end.x - begin.x) * 0.35f,
                          begin.y + (end.y - begin.y) * 0.35f);
}

#pragma mark - 7s cycle

- (void)startCycleTimer {
    [self stopCycleTimer];
    NSTimer *timer = [NSTimer timerWithTimeInterval:7.0
                                             target:self
                                           selector:@selector(cycleTimerFired:)
                                           userInfo:nil
                                            repeats:NO];
    _cycleTimer = [timer retain];
    [[NSRunLoop mainRunLoop] addTimer:_cycleTimer forMode:NSRunLoopCommonModes];
}

- (void)stopCycleTimer {
    if (_cycleTimer) {
        [_cycleTimer invalidate];
        [_cycleTimer release];
        _cycleTimer = nil;
    }
}

- (void)cycleTimerFired:(NSTimer *)timer {
    [self stopCycleTimer];
    if (!_active || !_displayed || [_items count] == 0) return;

    NSInteger index = _itemIndex;
    BOOL changed = NO;
    if ([_items count] > 1) {
        index = [self randomIndexAvoiding:_itemIndex];
        changed = (index != _itemIndex);
    }

    [self pickNewDirection];
    if (changed) {
        [self crossfadeToIndex:index];
    } else {
        // A single album still gets a fresh pan pass.
        // AnimatedSwitcher reusing the same child key.
        [self startPanOnView:_frontView];
    }

    [self startCycleTimer];
}

@end
