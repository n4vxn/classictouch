// Playback state and queue. Wraps IPCMediaPlayerEngine, persists position and
// exposes grouped artists/albums/playlists used by IPCMenuBuilder.
#import <Foundation/Foundation.h>
#import "IPCMenuModels.h"

@class IPCMediaPlayerEngine;

@interface IPCAudioController : NSObject {
    IPCMediaPlayerEngine *_engine;
    NSArray *_songs;
    NSArray *_artists;
    NSArray *_albums;
    NSArray *_playlists;
    NSArray *_queue;
    BOOL _shuffled;
    BOOL _loadingLibrary;
    NSTimer *_playRetryTimer;
    NSInteger _playRetryCount;
    BOOL _libraryReady;
    NSInteger _libraryRetryCount;
    BOOL _restoreAttempted;
    BOOL _audioSessionActive;
    NSMutableDictionary *_itemsByPersistentID;
}

+ (IPCAudioController *)shared;

@property (nonatomic, readonly) NSArray *songs;
@property (nonatomic, readonly) NSArray *artists;
@property (nonatomic, readonly) NSArray *albums;
@property (nonatomic, readonly) NSArray *playlists;
@property (nonatomic, readonly) NSArray *queue;
@property (nonatomic, readonly) BOOL shuffled;
@property (nonatomic, readonly) NSString *engineName;

- (void)reloadLibrary;
- (BOOL)isLibraryReady;
- (BOOL)isLibraryLoading;
- (void)playSongs:(NSArray *)songs startIndex:(NSInteger)index;
- (void)playItem:(IPCMediaItem *)item inList:(NSArray *)list;
- (void)shuffleAll;
- (void)togglePlayPause;
- (void)next;
- (void)previous;
- (void)seekToFraction:(CGFloat)fraction;
- (float)volume;
- (void)setVolume:(float)volume;
- (NSInteger)shuffleMode;
- (void)setShuffleMode:(NSInteger)mode;
- (NSInteger)repeatMode;
- (void)setRepeatMode:(NSInteger)mode;

- (IPCMediaItem *)currentItem;
- (BOOL)isPlaying;
// YES while the audio route is powered. Sleep is blocked while this is YES.
- (BOOL)isAudioSessionActive;
- (NSTimeInterval)currentTime;
- (NSTimeInterval)duration;
- (NSInteger)queueIndex;
- (NSInteger)queueCount;

// Playback history persistence (NSUserDefaults keys ipc.last.*).
- (void)savePlaybackState;
- (void)restoreLastPlaybackStateIfNeeded;
- (IPCMediaItem *)itemForPersistentID:(unsigned long long)pid;
- (NSArray *)itemsForPersistentIDs:(NSArray *)pids;

// One IPCMediaItem per album (first song with artwork, or first song).
// Stable album order; items without artwork are still included.
- (NSArray *)albumArtItems;


@end
