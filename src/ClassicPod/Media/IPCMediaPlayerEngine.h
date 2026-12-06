#import <Foundation/Foundation.h>
#import "IPCMenuModels.h"

@interface IPCMediaPlayerEngine : NSObject {
    id _player;
    NSArray *_items;
    NSArray *_nativeItems;
    NSMutableDictionary *_indexByPersistentID;
    NSInteger _index;
    BOOL _observing;
}

+ (BOOL)isSupported;
- (BOOL)isAvailable;
- (NSString *)name;

- (void)setQueue:(NSArray *)items startIndex:(NSInteger)index;
- (void)play;
- (void)pause;
- (void)stop;
- (void)next;
- (void)previous;
- (void)seekToTime:(NSTimeInterval)time;
- (void)setVolume:(float)volume;
- (float)volume;

- (void)setShuffleMode:(NSInteger)mode;
- (NSInteger)shuffleMode;
- (void)setRepeatMode:(NSInteger)mode;
- (NSInteger)repeatMode;

- (BOOL)isPlaying;
- (NSTimeInterval)currentTime;
- (NSTimeInterval)duration;
- (NSInteger)currentIndex;
- (IPCMediaItem *)currentItem;

@end
