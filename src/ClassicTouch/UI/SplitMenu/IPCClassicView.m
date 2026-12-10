#import "IPCClassicView.h"
#import "IPCClassicTheme.h"
#import "IPCCommon.h"
#import "IPCMenuModels.h"
#import "IPCCoverFlowAlbumView.h"
#import "IPCFeedback.h"
#import "IPCSettings.h"
#import "IPCBatteryView.h"
#import "IPCPreviewArtView.h"
#import "IPCThemeManager.h"

extern void IPCLog(NSString *message);

static void IPCDrawVolumeIcon(CGContextRef ctx, CGRect r, UIColor *color) {
    CGFloat x = CGRectGetMinX(r);
    CGFloat y = CGRectGetMidY(r);
    CGFloat s = CGRectGetHeight(r) / 14.0f;

    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, color.CGColor);

    // Speaker body.
    CGContextFillRect(ctx, CGRectMake(x + 1 * s, y - 2.5f * s, 2.6f * s, 5.0f * s));

    // Cone.
    CGContextMoveToPoint(ctx, x + 3.6f * s, y - 2.5f * s);
    CGContextAddLineToPoint(ctx, x + 8.4f * s, y - 6.0f * s);
    CGContextAddLineToPoint(ctx, x + 8.4f * s, y + 6.0f * s);
    CGContextAddLineToPoint(ctx, x + 3.6f * s, y + 2.5f * s);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);

    // Sound arcs.
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.2f * s);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextAddArc(ctx, x + 8.4f * s, y, 4.4f * s, -0.85f, 0.85f, 0);
    CGContextStrokePath(ctx);
    CGContextAddArc(ctx, x + 8.4f * s, y, 6.7f * s, -0.85f, 0.85f, 0);
    CGContextStrokePath(ctx);

    CGContextRestoreGState(ctx);
}

@interface IPCClassicView (IPCMenuRows)
- (CGFloat)currentRowHeight;
- (NSInteger)visibleRowCount;
- (void)drawMenuRow:(IPCMenuRow *)row inRect:(CGRect)r selected:(BOOL)sel width:(CGFloat)mw;
- (void)drawThumbnailForRow:(IPCMenuRow *)row inRect:(CGRect)r;
- (void)drawMusicNoteTileInRect:(CGRect)r;
- (IPCMediaItem *)primaryItemForRow:(IPCMenuRow *)row;
- (BOOL)rowIsCurrent:(IPCMenuRow *)row;
- (CGFloat)menuWidth;
- (void)layoutBatteryView;
- (void)updatePreviewArtVisibility;
@end

@implementation IPCClassicView

@synthesize scrollOffset = _scrollOffset;
@synthesize item = _item, playing = _playing, currentTime = _currentTime;
@synthesize duration = _duration, queueIndex = _queueIndex, queueCount = _queueCount;
@synthesize batteryLevel = _batteryLevel, charging = _charging;
@synthesize previewType = _previewType;

@synthesize tapDelegate = _tapDelegate;
@synthesize coverFlowItems = _coverFlowItems, coverFlowIndex = _coverFlowIndex;
@synthesize songCount = _songCount;
@synthesize darkTheme = _darkTheme;
@synthesize coverFlowBig = _coverFlowBig;
@synthesize splitScreen = _splitScreen;

- (IPCMenuScreen *)screen { return _screen; }

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor blackColor];
        self.opaque = YES;
        self.userInteractionEnabled = NO;
        _batteryLevel = 0.8f;
        _scrollOffset = 0;
        _previewType = IPCCPreviewAlbumArt;
        _splitScreen = YES;

        _previewArtView = [[IPCPreviewArtView alloc] initWithFrame:CGRectZero];
        _previewArtView.hidden = YES;
        _previewArtView.userInteractionEnabled = NO;
        [self addSubview:_previewArtView];

        _previewShadow = [[UIView alloc] initWithFrame:CGRectZero];
        _previewShadow.userInteractionEnabled = NO;
        CAGradientLayer *ps = [CAGradientLayer layer];
        _previewShadowLayer = [ps retain];
        ps.colors = [NSArray arrayWithObjects:
            (id)[UIColor colorWithWhite:0.0f alpha:0.32f].CGColor,
            (id)[UIColor colorWithWhite:0.0f alpha:0.12f].CGColor,
            (id)[UIColor clearColor].CGColor, nil];
        ps.locations = [NSArray arrayWithObjects:
            [NSNumber numberWithFloat:0.0f],
            [NSNumber numberWithFloat:0.4f],
            [NSNumber numberWithFloat:1.0f], nil];
        ps.startPoint = CGPointMake(0.0f, 0.5f);
        ps.endPoint = CGPointMake(1.0f, 0.5f);
        [_previewShadow.layer addSublayer:ps];
        _previewShadow.hidden = YES;
        [self addSubview:_previewShadow];

        _batteryView = [[IPCBatteryView alloc] initWithFrame:CGRectZero];
        _batteryView.userInteractionEnabled = NO;
        [self addSubview:_batteryView];

        _cfView = [[IPCCoverFlowView alloc] initWithFrame:CGRectZero];
        _cfView.delegate = self;
        _cfView.hidden = YES;
        [self addSubview:_cfView];

        _cfAlbumView = [[IPCCoverFlowAlbumView alloc] initWithFrame:CGRectZero];
        _cfAlbumView.hidden = YES;
        _cfAlbumView.userInteractionEnabled = NO;
        [self addSubview:_cfAlbumView];

        _npView = [[IPCNowPlayingView alloc] initWithFrame:CGRectZero];
        _npView.hidden = YES;
        // The click wheel owns all input; this overlay is display-only.
        _npView.userInteractionEnabled = NO;
        [self addSubview:_npView];
        [self refreshBattery];
    }
    return self;
}

- (void)dealloc {
    [_cfView release];
    [_cfAlbumView release];
    [_npView release];
    [_batteryView release];
    [_previewArtView release];
    [_previewShadow release];
    [_previewShadowLayer release];
    [_previewArtItems release];
    [_screen release]; [_item release];
    [_coverFlowItems release];
    [super dealloc];
}

- (BOOL)nowPlaying { return _nowPlaying; }

- (void)setNowPlaying:(BOOL)value {
    _nowPlaying = value;
    _npView.hidden = !value;
    if (value) {
        _npView.frame = [self viewRectFromDesign:
            CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
        // Every visit starts on the progress bar so the default bottom row is
        // never left on a transient scrubber/volume page.
        [_npView prepareForDisplay];
        [_npView setNeedsLayout];
    } else {
        [_npView stopTimers];
    }
    [self layoutBatteryView];
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (BOOL)coverFlow { return _coverFlow; }

- (void)setCoverFlow:(BOOL)value {
    _coverFlow = value;
    _cfView.hidden = !value;
    if (!value) {
        _cfAlbumView.hidden = YES;
        [_cfAlbumView setItems:nil];
        if (_coverFlowIndex >= 0 && _coverFlowIndex < (NSInteger)[_coverFlowItems count]) {
            IPCMediaItem *it = [_coverFlowItems objectAtIndex:_coverFlowIndex];
            [[NSUserDefaults standardUserDefaults] setObject:
                [NSNumber numberWithUnsignedLongLong:it.persistentID]
                forKey:@"ipc.coverFlowPID"];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
    }
    if (value) {
        _cfView.frame = [self viewRectFromDesign:
            CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
        [_cfView setNeedsLayout];
    }
    [self layoutBatteryView];
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (CGFloat)viewScale { return IPCScaleForRect(self.bounds); }

- (CGPoint)designPoint:(CGPoint)vp {
    CGFloat s = [self viewScale];
    CGFloat ox = (self.bounds.size.width - IPC_CLASSIC_W * s) * 0.5f;
    CGFloat oy = (self.bounds.size.height - IPC_CLASSIC_H * s) * 0.5f;
    return CGPointMake((vp.x - ox) / s, (vp.y - oy) / s);
}

- (CGRect)viewRectFromDesign:(CGRect)r {
    CGFloat s = [self viewScale];
    CGFloat ox = (self.bounds.size.width - IPC_CLASSIC_W * s) * 0.5f;
    CGFloat oy = (self.bounds.size.height - IPC_CLASSIC_H * s) * 0.5f;
    return CGRectMake(ox + r.origin.x * s, oy + r.origin.y * s,
                      r.size.width * s, r.size.height * s);
}

- (void)setScreen:(IPCMenuScreen *)screen resetScroll:(BOOL)reset {
    if (_screen != screen) { [_screen release]; _screen = [screen retain]; }
    if (reset) _scrollOffset = 0;
    if (_screen) {
        NSInteger count = (NSInteger)[_screen count];
        if (_screen.selectedIndex >= count) _screen.selectedIndex = count > 0 ? count - 1 : 0;
        if (_screen.selectedIndex < 0) _screen.selectedIndex = 0;
    }
    [self keepSelectionVisible];
    [self layoutBatteryView];
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (void)setScreen:(IPCMenuScreen *)screen { [self setScreen:screen resetScroll:YES]; }

- (void)setSelection:(NSInteger)index {
    if (!_screen) return;
    NSInteger count = (NSInteger)[_screen count];
    if (count <= 0) { _screen.selectedIndex = 0; return; }
    NSInteger clamped = (NSInteger)IPCClamp(index, 0, count - 1);
    if (clamped != index) [[IPCFeedback shared] playBoundaryBump];
    _screen.selectedIndex = clamped;
    [self keepSelectionVisible];
    [self setNeedsDisplay];
}

- (void)moveSelectionBy:(NSInteger)delta {
    if (_coverFlow) {
        if (![_coverFlowItems count]) return;
        NSInteger next = (NSInteger)IPCClamp(_coverFlowIndex + delta, 0, (NSInteger)[_coverFlowItems count] - 1);
        if (next == _coverFlowIndex) {
            [[IPCFeedback shared] playBoundaryBump];
            return;
        }
        _coverFlowIndex = next;
        [_cfView stepBy:delta fast:NO];
        _coverFlowIndex = [_cfView selectedIndex];
        // Cover Flow is a CALayer subview and animates itself. Repainting the
        // full 320x480 canvas here drops frames on armv6.
        return;
    }
    [self setSelection:(_screen ? _screen.selectedIndex : 0) + delta];
}

- (CGFloat)currentRowHeight {
    if (_screen && _screen.rowHeight > 1.0f) return _screen.rowHeight;
    return IPC_ROW_H;
}

- (NSInteger)visibleRowCount {
    CGFloat h = [self currentRowHeight];
    if (h < 1.0f) h = IPC_ROW_H;
    return (NSInteger)floorf((IPC_PANE_H - IPC_STATUS_H) / h);
}

- (void)keepSelectionVisible {
    if (!_screen) return;
    NSInteger count = (NSInteger)[_screen count];
    NSInteger visible = [self visibleRowCount];
    if (count <= visible) { _scrollOffset = 0; return; }
    NSInteger sel = _screen.selectedIndex;
    if (sel < _scrollOffset) _scrollOffset = sel;
    if (sel >= _scrollOffset + visible) _scrollOffset = sel - visible + 1;
    _scrollOffset = (NSInteger)IPCClamp(_scrollOffset, 0, count - visible);
}

- (NSInteger)rowAtViewPoint:(CGPoint)point {
    if (_nowPlaying || _coverFlow || !_screen) return -1;
    CGPoint p = [self designPoint:point];
    if (p.x < 0 || p.x >= [self menuWidth] || p.y < IPC_STATUS_H) return -1;
    CGFloat h = [self currentRowHeight];
    NSInteger vis = (NSInteger)((p.y - IPC_STATUS_H) / h);
    NSInteger idx = _scrollOffset + vis;
    if (idx < 0 || idx >= (NSInteger)[_screen count]) return -1;
    return idx;
}

- (IPCMediaItem *)primaryItemForRow:(IPCMenuRow *)row {
    if ([row.payload isKindOfClass:[IPCMediaItem class]]) return row.payload;
    if ([row.payload isKindOfClass:[NSArray class]] && [row.payload count])
        return [row.payload objectAtIndex:0];
    return nil;
}

- (BOOL)rowIsCurrent:(IPCMenuRow *)row {
    IPCMediaItem *it = [self primaryItemForRow:row];
    if (!it || !_item) return NO;
    if (it == _item) return YES;
    return (it.persistentID != 0 && it.persistentID == _item.persistentID);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _cfView.frame = [self viewRectFromDesign:
        CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
    _cfView.big = _coverFlowBig;
    _previewArtView.frame = [self viewRectFromDesign:
        CGRectMake(IPC_MENU_W, IPC_STATUS_H, IPC_PANE_W, IPC_PANE_H - IPC_STATUS_H)];
    _previewShadow.frame = [self viewRectFromDesign:
        CGRectMake(IPC_MENU_W, IPC_STATUS_H, 8, IPC_PANE_H - IPC_STATUS_H)];
    _previewShadowLayer.frame = _previewShadow.bounds;
    [self layoutBatteryView];
    _cfAlbumView.frame = [self viewRectFromDesign:
        CGRectMake(32, IPC_STATUS_H + 8, IPC_CLASSIC_W - 64, IPC_PANE_H - IPC_STATUS_H - 8)];
    _npView.frame = [self viewRectFromDesign:
        CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
}

- (void)updateNowPlayingWithItem:(id)item playing:(BOOL)playing
                      currentTime:(NSTimeInterval)time duration:(NSTimeInterval)duration
                       queueIndex:(NSInteger)qi queueCount:(NSInteger)qc {
    if (_item != item) { [_item release]; _item = [item retain]; }
    _playing = playing;
    _currentTime = time;
    _duration = duration;
    _queueIndex = qi;
    _queueCount = qc;
    [_npView setItem:item];
    [_npView setPlaying:playing];
    [_npView setQueueIndex:qi count:qc];
    [_npView updateTime:time duration:duration];
}

- (void)nowPlayingWheelStep:(NSInteger)dir { [_npView handleWheelStep:dir]; }
- (void)nowPlayingSelect { [_npView handleSelectTap]; }
- (void)nowPlayingPrevNext:(NSInteger)dir { [_npView handlePrevNextTap:dir]; }
- (void)nowPlayingPrevNextLongPressStart:(NSInteger)dir {
    [_npView handlePrevNextLongPressStart:dir];
}
- (void)nowPlayingPrevNextLongPressEnd { [_npView handleLongPressEnd]; }
- (void)nowPlayingSelectLongPress { [_npView handleSelectLongPress]; }
- (void)nowPlayingPlayPause { [_npView handlePlayPauseTap]; }

- (void)transitionToScreen:(IPCMenuScreen *)screen resetScroll:(BOOL)reset direction:(NSInteger)direction {
    if (!screen) return;
    if (!self.window || self.bounds.size.width < 1.0f) {
        [self setScreen:screen resetScroll:reset];
        return;
    }
    // Hardware-accelerated page push.
    CATransition *t = [CATransition animation];
    t.type = kCATransitionPush;
    t.subtype = (direction >= 0) ? kCATransitionFromRight : kCATransitionFromLeft;
    t.duration = 0.38;
    t.timingFunction = [CAMediaTimingFunction functionWithName:
                        kCAMediaTimingFunctionEaseInEaseOut];
    [self.layer addAnimation:t forKey:@"screenPush"];
    [self setScreen:screen resetScroll:reset];
}

- (void)showNowPlayingAnimated:(BOOL)animated {
    if (!animated || _nowPlaying) { self.nowPlaying = YES; return; }
    CATransition *fade = [CATransition animation];
    fade.type = kCATransitionFade;
    fade.duration = 0.30;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseIn];
    [self.layer addAnimation:fade forKey:@"showNowPlaying"];
    self.nowPlaying = YES;
}

- (void)hideNowPlayingAnimated:(BOOL)animated {
    if (!animated || !_nowPlaying) { self.nowPlaying = NO; return; }
    CATransition *fade = [CATransition animation];
    fade.type = kCATransitionFade;
    fade.duration = 0.25;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [self.layer addAnimation:fade forKey:@"hideNowPlaying"];
    self.nowPlaying = NO;
}

- (BOOL)coverFlowAlbumVisible {
    return (_coverFlow && _cfAlbumView && !_cfAlbumView.hidden);
}

- (void)openCoverFlowAlbum:(IPCMediaItem *)album items:(NSArray *)items {
    if (!_coverFlow || ![items count]) return;
    _cfAlbumView.albumTitle = (album.album ? album.album : album.displayTitle);
    _cfAlbumView.albumArtist = ([album.albumArtist length]
                                ? album.albumArtist : album.displayArtist);
    [_cfAlbumView setItems:items];
    [_cfAlbumView setCurrentItem:_item];

    [UIView beginAnimations:@"coverFlowAlbumIn" context:NULL];
    [UIView setAnimationDuration:0.50];
    [UIView setAnimationCurve:UIViewAnimationCurveEaseInOut];
    [UIView setAnimationTransition:UIViewAnimationTransitionFlipFromRight
                           forView:self cache:YES];
    _cfAlbumView.hidden = NO;
    [UIView commitAnimations];
    [CATransaction flush];
}

- (void)closeCoverFlowAlbum {
    if (!_cfAlbumView || _cfAlbumView.hidden) return;
    [UIView beginAnimations:@"coverFlowAlbumOut" context:NULL];
    [UIView setAnimationDuration:0.50];
    [UIView setAnimationCurve:UIViewAnimationCurveEaseInOut];
    [UIView setAnimationTransition:UIViewAnimationTransitionFlipFromLeft
                           forView:self cache:YES];
    _cfAlbumView.hidden = YES;
    [UIView commitAnimations];
    [CATransaction flush];
}

- (void)moveCoverFlowAlbumSelectionBy:(NSInteger)delta {
    [_cfAlbumView moveSelectionBy:delta];
    [_cfAlbumView setCurrentItem:_item];
}

- (IPCMediaItem *)coverFlowAlbumSelectedItem {
    return [_cfAlbumView selectedItem];
}

- (NSArray *)coverFlowAlbumItems {
    return [_cfAlbumView items];
}

- (BOOL)selectCoverFlowAlbumRowAtPoint:(CGPoint)point {
    if (![self coverFlowAlbumVisible]) return NO;
    CGPoint p = [self designPoint:point];
    CGRect f = _cfAlbumView.frame;
    if (!CGRectContainsPoint(f, p)) return NO;
    CGPoint local = CGPointMake(p.x - f.origin.x, p.y - f.origin.y);
    NSInteger row = [_cfAlbumView rowAtPoint:local];
    if (row < 0) return NO;
    // Move the selection to the tapped row.
    IPCMediaItem *cur = [_cfAlbumView selectedItem];
    NSArray *items = [_cfAlbumView items];
    NSInteger curIdx = cur ? (NSInteger)[items indexOfObject:cur] : -1;
    if (curIdx < 0) curIdx = 0;
    // rowAtPoint is absolute; the view exposes move by relative steps only.
    [_cfAlbumView moveSelectionBy:(row - curIdx)];
    [_cfAlbumView setCurrentItem:_item];
    return YES;
}

- (void)stepCoverFlowBy:(NSInteger)steps fast:(BOOL)fast {
    NSInteger old = _coverFlowIndex;
    [_cfView stepBy:steps fast:fast];
    _coverFlowIndex = [_cfView selectedIndex];
    if (_coverFlowIndex == old) [[IPCFeedback shared] playBoundaryBump];
}

- (void)coverFlowView:(IPCCoverFlowView *)view centeredOnIndex:(NSInteger)index {
    // The cover flow view updates its own labels/layers. Only the index is
    // needed by persistence and the album-open path; do not redraw the parent.
    _coverFlowIndex = index;
}

- (void)setCoverFlowItems:(NSArray *)items index:(NSInteger)index {
    if (_coverFlowItems != items) { [_coverFlowItems release]; _coverFlowItems = [items retain]; }
    _coverFlowIndex = index;
    _cfView.frame = [self viewRectFromDesign:
        CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
    _cfView.big = _coverFlowBig;
    _npView.frame = [self viewRectFromDesign:
        CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H)];
    [_cfView setItems:items selectedIndex:index];
    [_cfView setNeedsLayout];
    [self setNeedsDisplay];
}

- (void)refreshBattery {
    UIDevice *d = [UIDevice currentDevice];
    CGFloat level = _batteryLevel;
    BOOL charging = _charging;
    if ([d respondsToSelector:@selector(batteryLevel)]) {
        float l = d.batteryLevel;
        if (l >= 0.0f) level = l;
    }
    if ([d respondsToSelector:@selector(batteryState)]) {
        charging = (d.batteryState == UIDeviceBatteryStateCharging ||
                    d.batteryState == UIDeviceBatteryStateFull);
    }
    if (fabs(level - _batteryLevel) < 0.001f && charging == _charging) return;
    _batteryLevel = level;
    _charging = charging;
    [_batteryView setBatteryLevel:_batteryLevel charging:_charging];
    // While blanked the whole canvas is covered; do not force a redraw.
    if (!_suspended) [self setNeedsDisplay];
    IPCLog([NSString stringWithFormat:@"battery: refresh end state=%d level=%.2f",
            (int)[d batteryState], [d batteryLevel]]);
}

#pragma mark - Drawing helpers

- (void)text:(NSString *)s rect:(CGRect)r font:(UIFont *)f color:(UIColor *)c
   alignment:(UITextAlignment)a mode:(UILineBreakMode)m {
    if (![s length]) return;
    [c set];
    [s drawInRect:r withFont:f lineBreakMode:m alignment:a];
}

- (void)layoutBatteryView {
    if (!_batteryView) return;
    _batteryView.frame = [self viewRectFromDesign:
        CGRectMake(IPC_CLASSIC_W - 34.0f, 6.0f, 26.0f, 12.0f)];
}

- (void)updatePreviewArtVisibility {
    if (!_previewArtView) return;
    BOOL visible = (_previewType == IPCCPreviewAlbumArt) &&
                   [_previewArtItems count] > 0 &&
                   _splitScreen && !_nowPlaying && !_coverFlow && !_suspended &&
                   _screen && !_screen.fullWidth;
    _previewArtView.hidden = !visible;
    _previewShadow.hidden = !visible;
    [_previewArtView setActive:visible];
}

- (BOOL)suspended { return _suspended; }

- (void)setSuspended:(BOOL)value {
    if (_suspended == value) return;
    _suspended = value;
    if (value) {
        // A blanked panel must not keep the marquee or scrub timers alive.
        [_npView stopTimers];
        [_previewArtView setActive:NO];
    } else if (_nowPlaying) {
        [_npView prepareForDisplay];
        [_npView setNeedsLayout];
    }
    [self updatePreviewArtVisibility];
}

- (void)setPreviewArtItems:(NSArray *)items {
    if (_previewArtItems != items) {
        [_previewArtItems release];
        _previewArtItems = [items retain];
    }
    [_previewArtView setItems:items];
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (void)setCoverFlowPlaceholder:(NSString *)text {
    if (!_coverFlow) return;
    [_cfView setPlaceholderText:text];
}

- (void)setPreviewType:(IPCCPreviewType)type {
    // refreshPreview assigns this on every wheel detent. Only redraw when the
    // pane contents actually change, otherwise each tick forces a synchronous
    // full-canvas draw and the list falls behind the wheel.
    if (_previewType == type) return;
    _previewType = type;
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (void)setSplitScreen:(BOOL)value {
    _splitScreen = value ? YES : NO;
    [self updatePreviewArtVisibility];
    [self setNeedsDisplay];
    // The shell's run loop can sit in the event pump; draw now so a tap does
    // not appear only after the next event.
    [self.layer displayIfNeeded];
    [CATransaction flush];
}

- (CGFloat)menuWidth {
    if (_screen && _screen.fullWidth) return IPC_CLASSIC_W;
    return (_splitScreen && !_nowPlaying && !_coverFlow) ? IPC_MENU_W : IPC_CLASSIC_W;
}

- (void)drawHeaderInContext:(CGContextRef)ctx {
    // The status bar spans the full device width even in split mode, so the
    // battery stays at the far right and the preview pane begins below it.
    CGFloat headerW = IPC_CLASSIC_W;
    CGRect r = CGRectMake(0, 0, headerW, IPC_STATUS_H);
    if (_darkTheme) {
        [IPCClassicTheme gradient3InContext:ctx rect:r
                                        top:[IPCClassicTheme rgb:51 g:57 b:66]
                                     middle:[IPCClassicTheme rgb:42 g:48 b:56]
                                     bottom:[IPCClassicTheme rgb:34 g:39 b:46] middleStop:0.53f];
        CGContextSetFillColorWithColor(ctx, [IPCClassicTheme rgb:62 g:64 b:69].CGColor);
    } else {
        [IPCClassicTheme gradient3InContext:ctx rect:r
                                        top:[IPCClassicTheme headerTop]
                                     middle:[IPCClassicTheme rgb:209 g:209 b:209]
                                     bottom:[IPCClassicTheme headerBottom] middleStop:0.53f];
        CGContextSetFillColorWithColor(ctx, [IPCClassicTheme headerLine].CGColor);
    }
    CGContextFillRect(ctx, CGRectMake(0, IPC_STATUS_H - 1, headerW, 1));

    NSString *title = _coverFlow ? @"Cover Flow" : (_nowPlaying ? @"Now Playing" : (_screen ? _screen.title : @"iPod"));
    [self text:title rect:CGRectMake(5, 4, headerW - 52, 15) font:[IPCClassicTheme headerFont]
          color:(_darkTheme ? [IPCClassicTheme rgb:232 g:234 b:237] : [IPCClassicTheme textDark])
     alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];

    // Play/pause state icon.
    CGFloat ix = headerW - 44, iy = 6;
    CGContextSetFillColorWithColor(ctx, [IPCClassicTheme accent].CGColor);
    if (_playing) {
        CGContextFillRect(ctx, CGRectMake(ix, iy, 3, 11));
        CGContextFillRect(ctx, CGRectMake(ix + 5, iy, 3, 11));
    } else {
        CGContextMoveToPoint(ctx, ix, iy);
        CGContextAddLineToPoint(ctx, ix + 10, iy + 5.5f);
        CGContextAddLineToPoint(ctx, ix, iy + 11);
        CGContextClosePath(ctx);
        CGContextFillPath(ctx);
    }
}

- (UIImage *)defaultCover {
    return [[IPCThemeManager current] imageNamed:@"default_album_cover"];
}

#pragma mark - Split menu

- (void)drawSplitInContext:(CGContextRef)ctx {
    CGFloat mw = [self menuWidth];
    // Left menu / list background. End at the same y as the right pane so
    // both columns line up on the deck.
    CGContextSetFillColorWithColor(ctx, (_darkTheme ? [IPCClassicTheme rgb:18 g:20 b:24] : [UIColor whiteColor]).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, IPC_STATUS_H, mw, IPC_PANE_H - IPC_STATUS_H));

    NSInteger count = _screen ? (NSInteger)[_screen count] : 0;
    NSInteger visible = [self visibleRowCount];
    if (visible < 1) visible = 1;
    NSInteger first = _scrollOffset;
    if (first > count) first = 0;
    NSInteger last = MIN(count, first + visible);
    CGFloat rowH = [self currentRowHeight];
    NSInteger i;
    for (i = first; i < last; i++) {
        IPCMenuRow *row = [_screen rowAt:i];
        CGRect r = CGRectMake(0, IPC_STATUS_H + (i - first) * rowH, mw, rowH);
        [self drawMenuRow:row inRect:r selected:(i == _screen.selectedIndex) width:mw];
    }

    if (count > visible) {
        CGFloat trackY = IPC_STATUS_H + 2;
        CGFloat trackH = IPC_PANE_H - IPC_STATUS_H - 4;
        CGFloat thumbH = MAX(16.0f, trackH * visible / (CGFloat)count);
        CGFloat t = (CGFloat)first / (CGFloat)(count - visible);
        CGFloat y = trackY + (trackH - thumbH) * t;
        [IPCClassicTheme roundedRectInContext:ctx rect:CGRectMake(mw - 4, y, 2, thumbH)
                                      radius:1 color:[UIColor colorWithWhite:0.0f alpha:0.18f]];
    }

    if (_splitScreen && (!_screen || !_screen.fullWidth)) [self drawPreviewInContext:ctx];
}

- (void)drawMenuRow:(IPCMenuRow *)row inRect:(CGRect)r
           selected:(BOOL)sel width:(CGFloat)mw {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    BOOL dark = _darkTheme;
    BOOL compact = (row.style == IPCMenuRowStyleMenu ||
                    row.style == IPCMenuRowStyleSongCompact);

    UIColor *top = dark ? [IPCClassicTheme rgb:36 g:95 b:149] : [IPCClassicTheme selectionTop];
    UIColor *mid = dark ? [IPCClassicTheme rgb:31 g:82 b:127] : [IPCClassicTheme rgb:51 g:156 b:221];
    UIColor *bot = dark ? [IPCClassicTheme rgb:25 g:71 b:117] : [IPCClassicTheme selectionBottom];

    if (sel) {
        if (compact) {
            CGContextSetFillColorWithColor(ctx,
                (dark ? [IPCClassicTheme rgb:30 g:80 b:130]
                      : [IPCClassicTheme selectionTopLine]).CGColor);
            CGContextFillRect(ctx, CGRectMake(0, r.origin.y, mw, 1));
            [IPCClassicTheme gradient3InContext:ctx
                                           rect:CGRectMake(0, r.origin.y + 1, mw, r.size.height - 2)
                                            top:top middle:mid bottom:bot middleStop:0.4f];
            CGContextSetFillColorWithColor(ctx,
                (dark ? [IPCClassicTheme rgb:15 g:53 b:89]
                      : [IPCClassicTheme selectionBottomLine]).CGColor);
            CGContextFillRect(ctx, CGRectMake(0, CGRectGetMaxY(r) - 1, mw, 1));
        } else {
            // The 54 px reference tiles show the gradient only.
            [IPCClassicTheme gradient3InContext:ctx rect:r
                                            top:top middle:mid bottom:bot middleStop:0.4f];
        }
    } else if (_screen.showsSeparators &&
               (row.style == IPCMenuRowStylePlaylist ||
                row.style == IPCMenuRowStyleAlbum ||
                row.style == IPCMenuRowStyleMusicNote ||
                row.style == IPCMenuRowStyleSong)) {
        CGContextSetFillColorWithColor(ctx,
            (dark ? [IPCClassicTheme rgb:58 g:58 b:60] : [IPCClassicTheme listSeparator]).CGColor);
        CGContextFillRect(ctx, CGRectMake(0, CGRectGetMaxY(r) - 1, mw, 1));
    }

    UIColor *text = sel ? [UIColor whiteColor]
        : (dark ? [IPCClassicTheme rgb:232 g:234 b:237] : [IPCClassicTheme textDark]);
    UIColor *sub = sel ? [UIColor colorWithWhite:1.0f alpha:0.88f]
        : (dark ? [IPCClassicTheme rgb:160 g:166 b:176] : [IPCClassicTheme dim]);

    CGFloat x = IPC_LIST_INSET;

    if (row.style == IPCMenuRowStyleAlbum || row.style == IPCMenuRowStyleMusicNote) {
        CGRect tile = CGRectMake(0, r.origin.y, IPC_TILE_W, r.size.height);
        if (row.style == IPCMenuRowStyleMusicNote) [self drawMusicNoteTileInRect:tile];
        else [self drawThumbnailForRow:row inRect:tile];

        x = IPC_TILE_W + IPC_TILE_GAP;
        CGFloat reserve = (sel && row.chevron) ? 18.0f : 0.0f;
        CGFloat textW = mw - x - IPC_LIST_RIGHT_INSET - reserve;

        [self text:row.title rect:CGRectMake(x, r.origin.y + 5, textW, 18)
              font:[IPCClassicTheme listTitleFont] color:text
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];
        UIFont *f = (row.style == IPCMenuRowStyleMusicNote)
            ? [IPCClassicTheme listSubtitleFont] : [IPCClassicTheme listSubtitleFont];
        [self text:row.subtitle rect:CGRectMake(x, r.origin.y + 23, textW, 15)
              font:f color:sub
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];

    } else if (row.style == IPCMenuRowStylePlaylist || row.style == IPCMenuRowStyleSong) {
        BOOL current = (row.style == IPCMenuRowStyleSong) && [self rowIsCurrent:row];
        CGFloat reserve = 0.0f;
        if (current) reserve = IPC_LIST_ICON_W + 4.0f;
        else if (sel && row.chevron) reserve = 18.0f;

        CGFloat textW = mw - x - IPC_LIST_RIGHT_INSET - reserve;
        [self text:row.title rect:CGRectMake(x, r.origin.y + 5, textW, 18)
              font:[IPCClassicTheme listTitleFont] color:text
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];
        UIFont *f = (row.style == IPCMenuRowStylePlaylist)
            ? [IPCClassicTheme listSubtitleBoldFont] : [IPCClassicTheme listSubtitleFont];
        [self text:row.subtitle rect:CGRectMake(x, r.origin.y + 23, textW, 15)
              font:f color:sub
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];

        if (current) {
            IPCDrawVolumeIcon(ctx,
                CGRectMake(mw - IPC_LIST_RIGHT_INSET - IPC_LIST_ICON_W,
                           CGRectGetMidY(r) - IPC_LIST_ICON_W * 0.5f,
                           IPC_LIST_ICON_W, IPC_LIST_ICON_W), text);
        }

    } else if (row.style == IPCMenuRowStyleSongCompact) {
        CGFloat reserve = [self rowIsCurrent:row] ? (IPC_LIST_ICON_W + 4.0f) : 0.0f;
        CGFloat textW = mw - x - IPC_LIST_RIGHT_INSET - reserve;
        [self text:row.title rect:CGRectMake(x, r.origin.y + 3, textW, 18)
              font:[IPCClassicTheme rowFont] color:text
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];
        if ([self rowIsCurrent:row]) {
            IPCDrawVolumeIcon(ctx,
                CGRectMake(mw - IPC_LIST_RIGHT_INSET - IPC_LIST_ICON_W,
                           CGRectGetMidY(r) - IPC_LIST_ICON_W * 0.5f,
                           IPC_LIST_ICON_W, IPC_LIST_ICON_W), text);
        }

    } else {
        // 24 px menu / settings value row.
        CGFloat valueW = [row.subtitle length] ? 52.0f : 0.0f;
        [self text:row.title rect:CGRectMake(x, r.origin.y + 4, mw - x - 26.0f - valueW, 17)
              font:[IPCClassicTheme rowFont] color:text
         alignment:UITextAlignmentLeft mode:UILineBreakModeTailTruncation];
        if (valueW > 0.0f) {
            [self text:row.subtitle rect:CGRectMake(mw - valueW - 18, r.origin.y + 5, valueW, 15)
                  font:[UIFont systemFontOfSize:10] color:sub
             alignment:UITextAlignmentRight mode:UILineBreakModeTailTruncation];
        }
    }

    if (sel && row.chevron &&
        row.style != IPCMenuRowStyleSong &&
        row.style != IPCMenuRowStyleSongCompact) {
        [IPCClassicTheme chevronInContext:ctx at:CGPointMake(mw - 9, CGRectGetMidY(r))
                                    color:[UIColor whiteColor] scale:1.5f];
    }
}

- (void)drawThumbnailForRow:(IPCMenuRow *)row inRect:(CGRect)r {
    UIImage *img = [[self primaryItemForRow:row] artworkWithSize:r.size];
    if (!img) img = [self defaultCover];
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, r);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    if (img) {
        CGFloat iw = img.size.width, ih = img.size.height;
        CGFloat scale = MAX(r.size.width / MAX(iw, 1.0f),
                            r.size.height / MAX(ih, 1.0f));
        [img drawInRect:CGRectMake(r.origin.x + (r.size.width - iw * scale) * 0.5f,
                                   r.origin.y + (r.size.height - ih * scale) * 0.5f,
                                   iw * scale, ih * scale)];
    } else {
        [IPCClassicTheme gradientInContext:ctx rect:r top:[IPCClassicTheme rgb:70 g:80 b:90]
                                   bottom:[IPCClassicTheme rgb:20 g:24 b:28]];
    }
    CGContextRestoreGState(ctx);
}

- (void)drawMusicNoteTileInRect:(CGRect)r {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor blackColor].CGColor);
    CGContextFillRect(ctx, r);

    CGFloat cx = CGRectGetMidX(r), cy = CGRectGetMidY(r);
    CGFloat h = 28.0f;
    CGContextSetFillColorWithColor(ctx, [IPCClassicTheme musicNote].CGColor);

    // Left note head and stem.
    CGContextFillEllipseInRect(ctx, CGRectMake(cx - 10, cy + 6, 7.5f, 5.0f));
    CGContextFillRect(ctx, CGRectMake(cx - 4.0f, cy - h * 0.45f, 2.2f, h * 0.62f));

    // Beam.
    CGContextMoveToPoint(ctx, cx - 2, cy - h * 0.45f);
    CGContextAddLineToPoint(ctx, cx + 9, cy - h * 0.38f);
    CGContextAddLineToPoint(ctx, cx + 9, cy + 3);
    CGContextAddLineToPoint(ctx, cx - 2, cy - h * 0.05f);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);

    // Right note head.
    CGContextFillEllipseInRect(ctx, CGRectMake(cx + 6, cy + 6, 7.5f, 5.0f));
}

- (void)drawPreviewInContext:(CGContextRef)ctx {
    CGRect pane = CGRectMake(IPC_MENU_W, IPC_STATUS_H,
                             IPC_PANE_W, IPC_PANE_H - IPC_STATUS_H);
    if (_previewType == IPCCPreviewAlbumArt) {
        // The animated, aspect-filled album art is a subview on top of this
        // pane; draw the backing surface and the empty state only.
        [IPCClassicTheme gradientInContext:ctx rect:pane
                                       top:(_darkTheme ? [IPCClassicTheme rgb:48 g:55 b:65] : [IPCClassicTheme paneTop])
                                    bottom:(_darkTheme ? [IPCClassicTheme rgb:26 g:31 b:38] : [IPCClassicTheme paneBottom])];
        CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:0.0f alpha:0.35f] CGColor]);
        CGContextFillRect(ctx, CGRectMake(IPC_MENU_W, IPC_STATUS_H, 1,
                                         IPC_PANE_H - IPC_STATUS_H));
        if ([_previewArtItems count] == 0) {
            [self text:@"No Music Files Found"
                  rect:CGRectMake(pane.origin.x + 8, CGRectGetMidY(pane) - 12,
                                  pane.size.width - 16, 24)
                  font:[IPCClassicTheme nowArtistFont]
                 color:[IPCClassicTheme paneDim]
             alignment:UITextAlignmentCenter
                  mode:UILineBreakModeWordWrap];
        }
        return;
    }

    [IPCClassicTheme gradientInContext:ctx rect:pane
                                   top:(_darkTheme ? [IPCClassicTheme rgb:48 g:55 b:65] : [IPCClassicTheme paneTop])
                                bottom:(_darkTheme ? [IPCClassicTheme rgb:26 g:31 b:38] : [IPCClassicTheme paneBottom])];
    CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:0.0f alpha:0.35f] CGColor]);
    CGContextFillRect(ctx, CGRectMake(IPC_MENU_W, IPC_STATUS_H, 1,
                                     IPC_PANE_H - IPC_STATUS_H));

    CGFloat cx = CGRectGetMidX(pane), cy = CGRectGetMidY(pane) - 10;
    if (_previewType == IPCCPreviewSettings) {
        UIImage *icon = [[IPCThemeManager current] imageNamed:@"app_icon"];
        if (icon) [icon drawInRect:CGRectMake(cx - 32, cy - 32, 64, 64)];
        else {
            CGContextSetStrokeColorWithColor(ctx, [[UIColor whiteColor] CGColor]);
            CGContextSetLineWidth(ctx, 2);
            CGContextStrokeEllipseInRect(ctx, CGRectMake(cx - 26, cy - 26, 52, 52));
        }
        [self text:@"ClassicTouch" rect:CGRectMake(IPC_MENU_W + 8, pane.origin.y + 18,
                                               IPC_PANE_W - 16, 16)
              font:[IPCClassicTheme nowTitleFont] color:[UIColor whiteColor]
         alignment:UITextAlignmentCenter mode:UILineBreakModeClip];
    } else if (_previewType == IPCCPreviewShuffle) {
        UIImage *shuffle = [[IPCThemeManager current] imageNamed:@"icon_shuffle"];
        if (shuffle) {
            [shuffle drawInRect:CGRectMake(cx - 24, cy - 24, 48, 48)];
        } else {
            CGContextSetStrokeColorWithColor(ctx, [[UIColor whiteColor] CGColor]);
            CGContextSetLineWidth(ctx, 4);
            CGContextMoveToPoint(ctx, cx - 28, cy - 8);
            CGContextAddLineToPoint(ctx, cx + 18, cy + 12);
            CGContextStrokePath(ctx);
            CGContextMoveToPoint(ctx, cx - 28, cy + 12);
            CGContextAddLineToPoint(ctx, cx + 18, cy - 8);
            CGContextStrokePath(ctx);
        }
        [self text:[NSString stringWithFormat:@"%d Songs", (int)_songCount]
              rect:CGRectMake(IPC_MENU_W + 8, cy + 34, IPC_PANE_W - 16, 14)
              font:[IPCClassicTheme paneArtistFont] color:[UIColor whiteColor]
         alignment:UITextAlignmentCenter mode:UILineBreakModeClip];
        [self text:@"Shuffle Songs" rect:CGRectMake(IPC_MENU_W + 8, pane.origin.y + 18,
                                                    IPC_PANE_W - 16, 16)
              font:[IPCClassicTheme nowTitleFont] color:[UIColor whiteColor]
         alignment:UITextAlignmentCenter mode:UILineBreakModeClip];
    } else if (_previewType == IPCCPreviewNowPlaying) {
        UIImage *note = [[IPCThemeManager current] imageNamed:@"icon_music_note"];
        if (note) {
            [note drawInRect:CGRectMake(cx - 24, cy - 24, 48, 48)];
        } else {
            CGContextSetFillColorWithColor(ctx, [[UIColor colorWithWhite:1.0f alpha:0.85f] CGColor]);
            CGContextFillEllipseInRect(ctx, CGRectMake(cx - 20, cy + 10, 20, 14));
            CGContextFillRect(ctx, CGRectMake(cx + 2, cy - 26, 4, 40));
            CGContextMoveToPoint(ctx, cx + 6, cy - 26);
            CGContextAddQuadCurveToPoint(ctx, cx + 28, cy - 22, cx + 24, cy - 6);
            CGContextAddLineToPoint(ctx, cx + 6, cy - 12);
            CGContextClosePath(ctx);
            CGContextFillPath(ctx);
        }
        if (_item) {
            [self text:[_item displayTitle] rect:CGRectMake(IPC_MENU_W + 6, cy + 34, IPC_PANE_W - 12, 14)
                  font:[IPCClassicTheme paneTitleFont] color:[UIColor whiteColor]
             alignment:UITextAlignmentCenter mode:UILineBreakModeTailTruncation];
            [self text:[_item displayArtist] rect:CGRectMake(IPC_MENU_W + 6, cy + 48, IPC_PANE_W - 12, 12)
                  font:[IPCClassicTheme paneArtistFont] color:[IPCClassicTheme paneDim]
             alignment:UITextAlignmentCenter mode:UILineBreakModeTailTruncation];
        }
    }
}

#pragma mark - Cover Flow

- (void)drawCoverFlowInContext:(CGContextRef)ctx {
    CGContextSetFillColorWithColor(ctx, (_darkTheme ? [IPCClassicTheme rgb:18 g:20 b:24] : [UIColor whiteColor]).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, IPC_STATUS_H, IPC_CLASSIC_W, IPC_CLASSIC_H - IPC_STATUS_H));

    NSInteger cfCount = (NSInteger)[_coverFlowItems count];
    if (cfCount <= 0) {
        [self text:@"No Music" rect:CGRectMake(0, 120, 320, 20)
              font:[IPCClassicTheme nowTitleFont] color:[IPCClassicTheme dim]
         alignment:UITextAlignmentCenter mode:UILineBreakModeClip];
        return;
    }
    if (_coverFlowIndex < 0 || _coverFlowIndex >= cfCount)
        _coverFlowIndex = 0;
}


#pragma mark - Draw

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    IPCLog([NSString stringWithFormat:@"touch: ClassicView began n=%d", (int)[touches count]]);
    _touchStartedOnRow = NO;
    _touchPressActive = NO;
    if (![[IPCSettings shared] touchScreenEnabled]) return;

    // Now Playing and Cover Flow still need press feedback even though the
    // click wheel (not the row list) owns their actions.
    if (_nowPlaying || _coverFlow) {
        _touchPressActive = YES;
        [[IPCFeedback shared] playButtonDown];
        return;
    }
    if (!_screen) return;

    UITouch *t = [touches anyObject];
    if (!t) return;
    CGPoint p = [t locationInView:self];
    NSInteger row = [self rowAtViewPoint:p];
    if (row >= 0) {
        _touchStartedOnRow = YES;
        _touchPressActive = YES;
        [self setSelection:row];
        [[IPCFeedback shared] playButtonDown];
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    UITouch *t = [touches anyObject];
    CGPoint p = [t locationInView:self];
    if (_touchPressActive) {
        _touchPressActive = NO;
        _touchStartedOnRow = NO;
        [[IPCFeedback shared] playButtonUp];
    }
    if (_tapDelegate) [_tapDelegate classicView:self tappedAtPoint:p];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    // Page background. The band below the panes must be white too, otherwise
    // the transparent floating wheel reveals the old black canvas.
    CGContextSetFillColorWithColor(ctx, [[UIColor whiteColor] CGColor]);
    CGContextFillRect(ctx, self.bounds);

    CGFloat s = [self viewScale];
    CGFloat ox = (self.bounds.size.width - IPC_CLASSIC_W * s) * 0.5f;
    CGFloat oy = (self.bounds.size.height - IPC_CLASSIC_H * s) * 0.5f;
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, ox, oy);
    CGContextScaleCTM(ctx, s, s);
    CGContextClipToRect(ctx, CGRectMake(0, 0, IPC_CLASSIC_W, IPC_CLASSIC_H));

    [self drawHeaderInContext:ctx];
    if (_coverFlow) [self drawCoverFlowInContext:ctx];
    else if (_nowPlaying) {
        // The body is the persistent IPCNowPlayingView subview.
    }
    else [self drawSplitInContext:ctx];

    CGContextRestoreGState(ctx);
}

@end
