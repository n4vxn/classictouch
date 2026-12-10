#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import "IPCMenuModels.h"

// Posted when playback stops with no further item (end of queue, explicit stop).
extern NSString *const IPCAudioDidStopNotification;

// AVAudioPlayer engine. Unlike MPMusicPlayerController this talks to
// mediaserverd directly and never calls SpringBoardServices, so it is safe
// inside the SpringBoard overlay and remains safe when ClassicTouch Shell replaces
// SpringBoard in shell.
@interface IPCMediaPlayerEngine : NSObject <AVAudioPlayerDelegate> {
    AVAudioPlayer *_player;
    NSArray *_items;
    NSInteger _index;
    float _volume;
    NSInteger _shuffleMode;
    NSInteger _repeatMode;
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
