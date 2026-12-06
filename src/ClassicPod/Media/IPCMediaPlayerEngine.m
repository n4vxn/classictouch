#import "IPCMediaPlayerEngine.h"
#import "IPCCommon.h"
#import <MediaPlayer/MediaPlayer.h>

@implementation IPCMediaPlayerEngine

+ (BOOL)isSupported {
    return NSClassFromString(@"MPMusicPlayerController") != nil &&
           NSClassFromString(@"MPMediaQuery") != nil;
}

- (id)init {
    self = [super init];
    if (self) {
        Class pc = NSClassFromString(@"MPMusicPlayerController");
        // applicationMusicPlayer is app-local and does not depend on the iPod
        // app's existing queue; on 3.1.3 iPodMusicPlayer often ignores play.
        if ([pc respondsToSelector:@selector(applicationMusicPlayer)]) {
            _player = [[pc performSelector:@selector(applicationMusicPlayer)] retain];
        } else if ([pc respondsToSelector:@selector(iPodMusicPlayer)]) {
            _player = [[pc performSelector:@selector(iPodMusicPlayer)] retain];
        }
        // Do not enable MPMusicPlayerController playback notifications on
        // iOS 3.1.3. The notification callbacks re-enter the player while it
        // is starting and leave it stopped. The UI polls state instead.
    }
    return self;
}

- (void)dealloc {
    if (_player && _observing) {
        [[NSNotificationCenter defaultCenter] removeObserver:self];
        [_player endGeneratingPlaybackNotifications];
    }
    [_player release];
    [_items release];
    [_nativeItems release];
    [_indexByPersistentID release];
    [super dealloc];
}

- (BOOL)isAvailable { return _player != nil; }
- (NSString *)name { return @"MediaPlayer"; }

- (void)changed:(NSNotification *)n {
    [self syncIndex];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)rebuildIndexMap {
    [_indexByPersistentID release];
    _indexByPersistentID = [[NSMutableDictionary alloc] init];
    NSInteger i;
    for (i = 0; i < (NSInteger)[_nativeItems count]; i++) {
        id item = [_nativeItems objectAtIndex:i];
        NSNumber *pid = [item valueForProperty:MPMediaItemPropertyPersistentID];
        if (pid)
            [_indexByPersistentID setObject:[NSNumber numberWithInteger:i]
                                     forKey:pid];
    }
}

// Returns the index of the player's real nowPlayingItem inside the local
// queue, or -1 when it is outside the queue. This is what keeps the title,
// artwork, duration and "N of M" in sync after automatic track changes.
- (NSInteger)resolveCurrentIndex {
    if (!_player) return _index;
    id now = [_player nowPlayingItem];
    if (!now) return _index;

    NSNumber *pid = [now valueForProperty:MPMediaItemPropertyPersistentID];
    if (pid && _indexByPersistentID) {
        NSNumber *idx = [_indexByPersistentID objectForKey:pid];
        if (idx) { _index = [idx integerValue]; return _index; }
    }

    NSInteger i;
    for (i = 0; i < (NSInteger)[_nativeItems count]; i++) {
        id cand = [_nativeItems objectAtIndex:i];
        if (cand == now) { _index = i; return _index; }
    }
    return -1;
}

- (void)syncIndex {
    [self resolveCurrentIndex];
}

- (void)setQueue:(NSArray *)items startIndex:(NSInteger)index {
    [_items release];
    _items = [items retain];
    [_nativeItems release];

    NSMutableArray *native = [NSMutableArray array];
    NSInteger i;
    for (i = 0; i < (NSInteger)[items count]; i++) {
        IPCMediaItem *it = [items objectAtIndex:i];
        if (it.nativeItem) [native addObject:it.nativeItem];
    }
    _nativeItems = [native copy];
    if (index < 0 || index >= (NSInteger)[_nativeItems count]) index = 0;
    _index = index;
    [self rebuildIndexMap];

    if (_player && [_nativeItems count]) {
        // Queue exactly the songs the user selected (album, artist, playlist
        // or song list). Using songsQuery here made next/previous walk the
        // whole library instead of the selected collection.
        MPMediaItemCollection *collection =
            [MPMediaItemCollection collectionWithItems:_nativeItems];
        [_player setQueueWithItemCollection:collection];
        [_player setShuffleMode:MPMusicShuffleModeOff];
        [_player setNowPlayingItem:[_nativeItems objectAtIndex:index]];
    } else {
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}


- (void)play {
    [_player play];
}
- (void)pause { [_player pause]; }
- (void)stop { [_player stop]; }

- (void)next {
    [_player skipToNextItem];
    [self syncIndex];
}
- (void)previous {
    [_player skipToPreviousItem];
    [self syncIndex];
}
- (void)seekToTime:(NSTimeInterval)time {
    [_player setCurrentPlaybackTime:time];
}

- (void)setVolume:(float)volume {
    [_player setVolume:IPCClamp(volume, 0.0f, 1.0f)];
}

- (float)volume {
    return [_player volume];
}

- (BOOL)isPlaying {
    NSInteger s = (NSInteger)[_player playbackState];
    return s == MPMusicPlaybackStatePlaying ||
           s == MPMusicPlaybackStateSeekingForward ||
           s == MPMusicPlaybackStateSeekingBackward;
}

- (NSTimeInterval)currentTime {
    return [_player currentPlaybackTime];
}

- (NSTimeInterval)duration {
    id now = [_player nowPlayingItem];
    if (now) {
        NSNumber *d = [now valueForProperty:MPMediaItemPropertyPlaybackDuration];
        if (d) return [d doubleValue];
    }
    NSInteger i = [self resolveCurrentIndex];
    if (i >= 0 && i < (NSInteger)[_items count])
        return [[_items objectAtIndex:i] duration];
    return 0;
}

- (NSInteger)currentIndex { return [self resolveCurrentIndex]; }

- (IPCMediaItem *)currentItem {
    NSInteger i = [self resolveCurrentIndex];
    if (i >= 0 && i < (NSInteger)[_items count])
        return [_items objectAtIndex:i];
    return nil;
}

- (void)setShuffleMode:(NSInteger)mode {
    // UI: 0 off, 1 songs, 2 albums. MediaPlayer: Off=1, Songs=2, Albums=3.
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 2;
    [_player setShuffleMode:(MPMusicShuffleMode)(mode + 1)];
}

- (NSInteger)shuffleMode {
    NSInteger m = (NSInteger)[_player shuffleMode];
    if (m <= MPMusicShuffleModeOff) return 0;
    if (m >= MPMusicShuffleModeAlbums) return 2;
    return m - 1;
}

- (void)setRepeatMode:(NSInteger)mode {
    // UI: 0 off, 1 one, 2 all. MediaPlayer: None=1, One=2, All=3.
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 2;
    [_player setRepeatMode:(MPMusicRepeatMode)(mode + 1)];
}

- (NSInteger)repeatMode {
    NSInteger m = (NSInteger)[_player repeatMode];
    if (m <= MPMusicRepeatModeNone) return 0;
    if (m >= MPMusicRepeatModeAll) return 2;
    return m - 1;
}

@end
