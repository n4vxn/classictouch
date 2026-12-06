#import "IPCCoverFlowAlbumView.h"
#import "IPCMenuModels.h"
#import "IPCClassicTheme.h"
#import "IPCCommon.h"
#import <QuartzCore/QuartzCore.h>

#define CF_PANEL_HEADER_H 40.0f
#define CF_PANEL_ROW_H 24.0f
#define CF_PANEL_INSET 6.0f

static void CFVolumeIcon(CGContextRef ctx, CGRect r, UIColor *color) {
    CGFloat x = CGRectGetMinX(r), y = CGRectGetMidY(r);
    CGFloat s = CGRectGetHeight(r) / 14.0f;
    CGContextSaveGState(ctx);
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextFillRect(ctx, CGRectMake(x + 1 * s, y - 2.5f * s, 2.6f * s, 5.0f * s));
    CGContextMoveToPoint(ctx, x + 3.6f * s, y - 2.5f * s);
    CGContextAddLineToPoint(ctx, x + 8.4f * s, y - 6.0f * s);
    CGContextAddLineToPoint(ctx, x + 8.4f * s, y + 6.0f * s);
    CGContextAddLineToPoint(ctx, x + 3.6f * s, y + 2.5f * s);
    CGContextClosePath(ctx);
    CGContextFillPath(ctx);
    CGContextSetStrokeColorWithColor(ctx, color.CGColor);
    CGContextSetLineWidth(ctx, 1.2f * s);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextAddArc(ctx, x + 8.4f * s, y, 4.4f * s, -0.85f, 0.85f, 0);
    CGContextStrokePath(ctx);
    CGContextAddArc(ctx, x + 8.4f * s, y, 6.7f * s, -0.85f, 0.85f, 0);
    CGContextStrokePath(ctx);
    CGContextRestoreGState(ctx);
}

@implementation IPCCoverFlowAlbumView

@synthesize albumTitle = _albumTitle, albumArtist = _albumArtist;

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor whiteColor];
        self.opaque = YES;
        _selectedIndex = 0;
        _scrollOffset = 0;
        _currentPersistentID = 0;
    }
    return self;
}

- (void)dealloc {
    [_items release];
    [_albumTitle release];
    [_albumArtist release];
    [super dealloc];
}

- (void)setItems:(NSArray *)items {
    [_items release];
    _items = [items copy];
    _selectedIndex = 0;
    _scrollOffset = 0;
    [self setNeedsDisplay];
}

- (NSArray *)items { return _items; }

- (void)setCurrentItem:(IPCMediaItem *)item {
    _currentPersistentID = item ? item.persistentID : 0;
    [self setNeedsDisplay];
}

- (IPCMediaItem *)selectedItem {
    if (!_items || _selectedIndex < 0 || _selectedIndex >= (NSInteger)[_items count])
        return nil;
    return [_items objectAtIndex:_selectedIndex];
}

- (NSInteger)visibleRows {
    CGFloat h = self.bounds.size.height - CF_PANEL_HEADER_H;
    NSInteger n = (NSInteger)floorf(h / CF_PANEL_ROW_H);
    return n > 0 ? n : 1;
}

- (void)moveSelectionBy:(NSInteger)delta {
    NSInteger count = (NSInteger)[_items count];
    if (count <= 0) return;
    NSInteger sel = _selectedIndex + delta;
    if (sel < 0) sel = 0;
    if (sel >= count) sel = count - 1;
    _selectedIndex = sel;

    NSInteger visible = [self visibleRows];
    if (_selectedIndex < _scrollOffset) _scrollOffset = _selectedIndex;
    if (_selectedIndex >= _scrollOffset + visible)
        _scrollOffset = _selectedIndex - visible + 1;
    NSInteger maxScroll = count - visible;
    if (maxScroll < 0) maxScroll = 0;
    if (_scrollOffset > maxScroll) _scrollOffset = maxScroll;
    if (_scrollOffset < 0) _scrollOffset = 0;
    [self setNeedsDisplay];
}

- (NSInteger)rowAtPoint:(CGPoint)point {
    if (point.y < CF_PANEL_HEADER_H) return -1;
    NSInteger row = _scrollOffset +
        (NSInteger)((point.y - CF_PANEL_HEADER_H) / CF_PANEL_ROW_H);
    if (row < 0 || row >= (NSInteger)[_items count]) return -1;
    return row;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, w, h));

    // Blue album header.
    CGRect header = CGRectMake(0, 0, w, CF_PANEL_HEADER_H);
    [IPCClassicTheme gradient3InContext:ctx rect:header
                                    top:[IPCClassicTheme selectionTop]
                                 middle:[IPCClassicTheme rgb:51 g:156 b:221]
                                 bottom:[IPCClassicTheme selectionBottom]
                             middleStop:0.4f];

    [[UIColor whiteColor] set];
    [_albumTitle drawInRect:CGRectMake(8, 4, w - 16, 18)
                   withFont:[IPCClassicTheme listTitleFont]
              lineBreakMode:UILineBreakModeTailTruncation
                  alignment:UITextAlignmentLeft];
    [_albumArtist drawInRect:CGRectMake(8, 21, w - 16, 14)
                    withFont:[IPCClassicTheme listSubtitleBoldFont]
               lineBreakMode:UILineBreakModeTailTruncation
                   alignment:UITextAlignmentLeft];

    // Song rows.
    NSInteger visible = [self visibleRows];
    NSInteger first = _scrollOffset;
    NSInteger last = MIN((NSInteger)[_items count], first + visible);
    NSInteger i;
    for (i = first; i < last; i++) {
        IPCMediaItem *it = [_items objectAtIndex:i];
        CGRect r = CGRectMake(0, CF_PANEL_HEADER_H + (i - first) * CF_PANEL_ROW_H,
                              w, CF_PANEL_ROW_H);
        BOOL sel = (i == _selectedIndex);

        if (sel) {
            [IPCClassicTheme gradient3InContext:ctx rect:r
                                            top:[IPCClassicTheme selectionTop]
                                         middle:[IPCClassicTheme rgb:51 g:156 b:221]
                                         bottom:[IPCClassicTheme selectionBottom]
                                     middleStop:0.4f];
        }

        UIColor *text = sel ? [UIColor whiteColor] : [IPCClassicTheme textDark];
        BOOL current = (it.persistentID != 0 && it.persistentID == _currentPersistentID);
        CGFloat rightW = 34.0f;
        CGFloat textW = w - CF_PANEL_INSET * 2 - rightW;
        [[text colorWithAlphaComponent:1.0f] set];
        [[it displayTitle] drawInRect:CGRectMake(CF_PANEL_INSET, r.origin.y + 4,
                                                 textW, 17)
                             withFont:[IPCClassicTheme rowFont]
                        lineBreakMode:UILineBreakModeTailTruncation
                            alignment:UITextAlignmentLeft];

        if (current) {
            CFVolumeIcon(ctx,
                CGRectMake(w - CF_PANEL_INSET - 14.0f,
                           CGRectGetMidY(r) - 7.0f, 14.0f, 14.0f), text);
        } else {
            NSInteger secs = (NSInteger)it.duration;
            if (secs < 0) secs = 0;
            NSString *dur = [NSString stringWithFormat:@"%d:%02d",
                             (int)(secs / 60), (int)(secs % 60)];
            [text set];
            [dur drawInRect:CGRectMake(w - CF_PANEL_INSET - rightW,
                                       r.origin.y + 4, rightW, 17)
                   withFont:[IPCClassicTheme durationFont]
              lineBreakMode:UILineBreakModeClip
                  alignment:UITextAlignmentRight];
        }
    }

    // 1 px panel outline.
    CGContextSetStrokeColorWithColor(ctx, [IPCClassicTheme panelBorder].CGColor);
    CGContextSetLineWidth(ctx, 1.0f);
    CGContextStrokeRect(ctx, CGRectMake(0.5f, 0.5f, w - 1.0f, h - 1.0f));
}

@end
