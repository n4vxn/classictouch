#import <UIKit/UIKit.h>

@class IPCMediaItem;

// Full-bleed album art for the split-pane preview. The art is zoomed 1.5x and
// pans slowly for 7 seconds, then crossfades to another album and repeats.
@interface IPCPreviewArtView : UIView {
    NSArray *_items;
    UIImageView *_imageA;
    UIImageView *_imageB;
    UIImageView *_frontView;
    UIImageView *_backView;
    NSTimer *_cycleTimer;
    BOOL _active;
    BOOL _displayed;
    NSInteger _itemIndex;
    NSInteger _directionIndex;
    CGPoint _panStart;
    CGPoint _panEnd;
    unsigned long long _currentPersistentID;
    CGSize _lastLayoutSize;
}

// One IPCMediaItem per album. Restores the last shown album when its
// persistent ID is still present in the new array.
- (void)setItems:(NSArray *)items;

// YES starts the 7s pan/crossfade cycle, NO stops the timer.
- (void)setActive:(BOOL)active;

// Selects the album with this persistent ID (if present) and remembers it in
// NSUserDefaults under "ipc.previewArtPID".
- (void)setCurrentPersistentID:(unsigned long long)pid;
- (unsigned long long)currentPersistentID;

@end
