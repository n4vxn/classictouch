#import <UIKit/UIKit.h>

@class IPCMediaItem;

// The inset album-song panel shown when a cover is selected
// in Cover Flow: blue album header plus 24 px song rows with durations.
@interface IPCCoverFlowAlbumView : UIView {
    NSArray *_items;
    NSInteger _selectedIndex;
    NSInteger _scrollOffset;
    unsigned long long _currentPersistentID;
    NSString *_albumTitle;
    NSString *_albumArtist;
}

@property (nonatomic, copy) NSString *albumTitle;
@property (nonatomic, copy) NSString *albumArtist;

- (void)setItems:(NSArray *)items;
- (NSArray *)items;
- (void)setCurrentItem:(IPCMediaItem *)item;
- (void)moveSelectionBy:(NSInteger)delta;
- (IPCMediaItem *)selectedItem;
- (NSInteger)rowAtPoint:(CGPoint)point;

@end
