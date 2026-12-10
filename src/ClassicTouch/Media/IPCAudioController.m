#import "IPCAudioController.h"
#import "IPCMediaPlayerEngine.h"
#import "IPCMediaLibrary.h"
#import "IPCCommon.h"
#import <AudioToolbox/AudioToolbox.h>
#import <MediaPlayer/MediaPlayer.h>

NSString *const IPCAudioStateDidChangeNotification = @"IPCAudioStateDidChangeNotification";
NSString *const IPCAudioLibraryDidChangeNotification = @"IPCAudioLibraryDidChangeNotification";
NSString *const IPCTweakExitNotification = @"IPCTweakExitNotification";
NSString *const IPCTweakShowNotification = @"IPCTweakShowNotification";
NSString *const IPCTweakHideNotification = @"IPCTweakHideNotification";

@implementation IPCAudioController

@synthesize songs = _songs, artists = _artists, albums = _albums, playlists = _playlists;
@synthesize queue = _queue, shuffled = _shuffled;

+ (IPCAudioController *)shared {
    static IPCAudioController *c = nil;
    if (!c) c = [[IPCAudioController alloc] init];
    return c;
}

// Keep the audio route powered only while playback is actually active. Leaving
// the session active while paused keeps the codec/audio server awake and is a
// measurable idle battery drain.
- (void)activateAudioSession {
    if (_audioSessionActive) return;
    UInt32 category = kAudioSessionCategory_MediaPlayback;
    AudioSessionSetProperty(kAudioSessionProperty_AudioCategory,
                            sizeof(category), &category);
    AudioSessionSetActive(true);
    _audioSessionActive = YES;
}

- (void)deactivateAudioSession {
    if (!_audioSessionActive) return;
    AudioSessionSetActive(false);
    _audioSessionActive = NO;
}

- (BOOL)isAudioSessionActive { return _audioSessionActive; }

- (void)engineDidStop:(NSNotification *)note {
    (void)note;
    [self stopPlayRetry];
    [self deactivateAudioSession];
}

- (id)init {
    self = [super init];
    if (self) {

        // Configure/activate the audio session *before* creating the
        // MPMusicPlayerController. On iOS 3.1.3 the player captures the
        // session state when it is instantiated; creating it first makes
        // -play a silent no-op.
        AudioSessionInitialize(NULL, NULL, NULL, NULL);
        UInt32 category = kAudioSessionCategory_MediaPlayback;
        AudioSessionSetProperty(kAudioSessionProperty_AudioCategory,
                                sizeof(category), &category);
        // Do NOT activate the session or touch MPMediaLibrary here. In the
        // shell there is no SpringBoardServices/MediaLibrary server, and both
        // calls can block startup. Activation happens in playSongs:, and the
        // library is built from files by IPCMediaLibrary.

        _engine = [[IPCMediaPlayerEngine alloc] init];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(engineDidStop:)
                                                     name:IPCAudioDidStopNotification
                                                   object:_engine];

        // Persist the playback queue/position when the app goes to the
        // background or is terminated. On 3.1.3 there is no automatic
        // MediaPlayer notification, so these are the reliable hooks.
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(applicationWillResignActive:)
                                                     name:UIApplicationWillResignActiveNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(applicationWillTerminate:)
                                                     name:UIApplicationWillTerminateNotification
                                                   object:nil];
        // The overlay lives in SpringBoard, so it may be hidden without an
        // application lifecycle callback. Save history when it goes away.
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(overlayWillHide:)
                                                     name:IPCTweakHideNotification
                                                   object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(overlayWillHide:)
                                                     name:IPCTweakExitNotification
                                                   object:nil];

        // Do not block app launch on a full media-library scan. The UI is
        // shown first, then the library loads on a background thread.
        [self performSelector:@selector(reloadLibrary) withObject:nil afterDelay:0.25];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_playRetryTimer invalidate];
    [_engine release];
    [_songs release]; [_artists release]; [_albums release]; [_playlists release]; [_queue release];
    [_itemsByPersistentID release];
    [super dealloc];
}

- (void)libraryDidChange:(NSNotification *)note {
    [self performSelectorOnMainThread:@selector(reloadLibrary)
                           withObject:nil
                        waitUntilDone:NO];
}

- (NSString *)engineName {
    return [_engine isAvailable] ? [_engine name] : @"MediaPlayer unavailable";
}

- (void)reloadLibrary {
    if (_loadingLibrary) return;
    _loadingLibrary = YES;
    _libraryRetryCount = 0;
    [self performSelectorInBackground:@selector(loadLibraryInBackground) withObject:nil];
}

- (BOOL)isLibraryReady { return _libraryReady; }
- (BOOL)isLibraryLoading { return _loadingLibrary; }

// Called on the background thread. MediaPlayer can return nil or an empty
// array for a moment right after boot, so retry the query a few times before
// accepting the result. Only one payload is posted (the final result), which
// keeps _loadingLibrary meaningful for the whole retry window.
- (void)loadLibraryInBackground {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    NSArray *songs = nil;
    NSInteger retryCount = 0;

    @try {
        NSInteger attempt;
        IPCLog(@"load: start");
        for (attempt = 0; attempt <= 4; attempt++) {
            NSAutoreleasePool *inner = [[NSAutoreleasePool alloc] init];
            NSArray *fetched = [IPCMediaLibrary songs];
            IPCLog([NSString stringWithFormat:@"load: attempt=%d fetched=%d",
                           (int)attempt, (int)[fetched count]]);
            if (fetched && [fetched count] > 0) {
                songs = [fetched retain];
                retryCount = attempt;
                [inner release];
                break;
            }
            retryCount = attempt;
            [inner release];
            if (attempt == 4) break;
            [NSThread sleepForTimeInterval:1.0];
        }
    } @catch (NSException *e) {
        [songs release];
        songs = nil;
    }

    IPCLog([NSString stringWithFormat:@"load: final songs=%d", (int)[songs count]]);
    if (!songs) songs = [[NSArray alloc] init];

    // Group the already-fetched songs instead of running the songs query again
    // for artists and albums (each query is a full library scan on 3.1.3).
    NSArray *artists = nil;
    NSArray *albums = nil;
    NSArray *playlists = nil;
    @try {
        artists = [[IPCMediaLibrary group:songs by:@"artist"] retain];
        albums = [[IPCMediaLibrary group:songs by:@"album"] retain];
        playlists = [[IPCMediaLibrary playlists] retain];
    } @catch (NSException *e) {
    }
    if (!artists) artists = [[NSArray alloc] init];
    if (!albums) albums = [[NSArray alloc] init];
    if (!playlists) playlists = [[NSArray alloc] init];

    NSArray *payload = [[NSArray alloc] initWithObjects:
                        songs, artists, albums, playlists,
                        [NSNumber numberWithInteger:retryCount], nil];
    [self performSelectorOnMainThread:@selector(applyLibraryPayload:)
                           withObject:payload
                        waitUntilDone:NO];
    [payload release];
    [songs release]; [artists release]; [albums release]; [playlists release];
    [pool release];
}

- (void)applyLibraryPayload:(NSArray *)payload {
    @try {
        if ([payload count] < 4) return;

        // Keep the extra fields optional so old payloads still apply.
        if ([payload count] > 4)
            _libraryRetryCount = [[payload objectAtIndex:4] integerValue];

        NSArray *songs = [payload objectAtIndex:0];
        NSArray *artists = [payload objectAtIndex:1];
        NSArray *albums = [payload objectAtIndex:2];
        NSArray *playlists = [payload objectAtIndex:3];
        // The UI treats nil arrays as empty; coerce for safety but keep the
        // nil-vs-empty knowledge in the log line below.
        if (![songs isKindOfClass:[NSArray class]]) songs = [NSArray array];
        if (![artists isKindOfClass:[NSArray class]]) artists = [NSArray array];
        if (![albums isKindOfClass:[NSArray class]]) albums = [NSArray array];
        if (![playlists isKindOfClass:[NSArray class]]) playlists = [NSArray array];

        [_songs release]; _songs = [songs retain];
        [_artists release]; _artists = [artists retain];
        [_albums release]; _albums = [albums retain];
        [_playlists release]; _playlists = [playlists retain];
        [self rebuildPersistentIDMap];
        _libraryReady = YES;
        _loadingLibrary = NO;
        IPCLog([NSString stringWithFormat:@"apply: songs=%d artists=%d albums=%d playlists=%d",
                       (int)[_songs count], (int)[_artists count],
                       (int)[_albums count], (int)[_playlists count]]);

        // Let the UI rebuild first (Cover Flow/Playlists may already be open),
        // then restore the previous queue so the rebuild is not skipped by the
        // UI's "playback queue is active" guard.
        BOOL restoreAlreadyAttempted = _restoreAttempted;
        [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioLibraryDidChangeNotification
                                                            object:self];
        if (restoreAlreadyAttempted) {
            // Restore (first payload only) posts the state change itself.
            [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                                object:self];
        } else {
            [self restoreLastPlaybackStateIfNeeded];
        }
    } @finally {
        // Every path, including an exception while applying the payload,
        // must leave the loader idle so reloadLibrary can run again.
        _loadingLibrary = NO;
    }
}

- (void)rebuildPersistentIDMap {
    [_itemsByPersistentID release];
    _itemsByPersistentID = [[NSMutableDictionary alloc] init];
    NSUInteger i;
    for (i = 0; i < [_songs count]; i++) {
        IPCMediaItem *it = [_songs objectAtIndex:i];
        unsigned long long pid = it.persistentID;
        if (pid == 0) continue;
        NSNumber *key = [NSNumber numberWithUnsignedLongLong:pid];
        // First occurrence wins for duplicate persistent IDs.
        if (![_itemsByPersistentID objectForKey:key])
            [_itemsByPersistentID setObject:it forKey:key];
    }
}

- (IPCMediaItem *)itemForPersistentID:(unsigned long long)pid {
    if (pid == 0 || !_itemsByPersistentID) return nil;
    return [_itemsByPersistentID objectForKey:
            [NSNumber numberWithUnsignedLongLong:pid]];
}

- (NSArray *)itemsForPersistentIDs:(NSArray *)pids {
    NSMutableArray *out = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [pids count]; i++) {
        id obj = [pids objectAtIndex:i];
        if (![obj respondsToSelector:@selector(unsignedLongLongValue)]) continue;
        IPCMediaItem *it = [self itemForPersistentID:[obj unsignedLongLongValue]];
        if (it) [out addObject:it];
    }
    return out;
}

- (void)playSongs:(NSArray *)songs startIndex:(NSInteger)index {
    if (![songs count]) return;
    if (index < 0 || index >= (NSInteger)[songs count]) index = 0;
    [_queue release];
    _queue = [songs retain];
    _shuffled = NO;
    float vol = [_engine volume];
    if (vol < 0.05f) {
        [_engine setVolume:0.65f];
    }
    // Configure/activate the audio session before the queue, because setQueue:
    // also selects the starting item and playback begins there.
    [self activateAudioSession];
    UInt32 other = 0; UInt32 otherSize = sizeof(other);
    AudioSessionGetProperty(kAudioSessionProperty_OtherAudioIsPlaying,
                            &otherSize, &other);
    [_engine setQueue:songs startIndex:index];
    [_engine play];
    [self startPlayRetry];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)playItem:(IPCMediaItem *)item inList:(NSArray *)list {
    if (!item) return;
    NSInteger idx = (NSInteger)[list indexOfObject:item];
    if (idx == (NSInteger)NSNotFound)
        [self playSongs:[NSArray arrayWithObject:item] startIndex:0];
    else
        [self playSongs:list startIndex:idx];
}

- (void)shuffleAll {
    NSMutableArray *copy = [NSMutableArray arrayWithArray:(_songs ? _songs : [NSArray array])];
    if (![copy count]) return;
    NSUInteger i;
    for (i = 0; i < [copy count]; i++) {
        NSUInteger j = arc4random() % [copy count];
        [copy exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    [_queue release];
    _queue = [copy copy];
    _shuffled = YES;
    [self activateAudioSession];
    [_engine setQueue:_queue startIndex:0];
    [_engine play];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)togglePlayPause {
    if ([_engine isPlaying]) {
        [self stopPlayRetry];
        [_engine pause];
        [self deactivateAudioSession];
    } else {
        [self activateAudioSession];
        if (![_engine currentItem] && [_queue count])
            [_engine setQueue:_queue startIndex:0];
        [_engine play];
        [self startPlayRetry];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)next {
    [_engine next];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)previous {
    if ([_engine currentTime] > 3.0) {
        [_engine seekToTime:0];
    } else if ([_engine currentIndex] > 0) {
        [_engine previous];
    } else {
        // First item: restart it instead of letting skipToPreviousItem end
        // playback (MediaPlayer stops when there is nothing before the item).
        [_engine seekToTime:0];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)seekToFraction:(CGFloat)fraction {
    NSTimeInterval d = [self duration];
    if (d > 0.1) [_engine seekToTime:d * IPCClamp(fraction, 0, 1)];
}

- (float)volume { return [_engine volume]; }
- (void)setVolume:(float)v { [_engine setVolume:v]; }
- (NSInteger)shuffleMode { return [_engine shuffleMode]; }
- (void)setShuffleMode:(NSInteger)mode { [_engine setShuffleMode:mode]; }
- (NSInteger)repeatMode { return [_engine repeatMode]; }
- (void)setRepeatMode:(NSInteger)mode { [_engine setRepeatMode:mode]; }

- (IPCMediaItem *)currentItem {
    IPCMediaItem *it = [_engine currentItem];
    if (it) return it;
    NSInteger idx = [_engine currentIndex];
    if (_queue && idx >= 0 && idx < (NSInteger)[_queue count]) return [_queue objectAtIndex:idx];
    return nil;
}

- (BOOL)isPlaying { return [_engine isPlaying]; }
- (NSTimeInterval)currentTime { return [_engine currentTime]; }
- (NSTimeInterval)duration {
    NSTimeInterval d = [_engine duration];
    if (d <= 0.1) {
        IPCMediaItem *it = [self currentItem];
        if (it) return it.duration;
    }
    return d;
}
- (NSInteger)queueIndex { return [_engine currentIndex]; }
- (NSInteger)queueCount { return (NSInteger)[_queue count]; }

- (void)stopPlayRetry {
    [_playRetryTimer invalidate];
    _playRetryTimer = nil;
    _playRetryCount = 0;
}

- (void)startPlayRetry {
    [self stopPlayRetry];
    _playRetryTimer = [NSTimer scheduledTimerWithTimeInterval:0.4
                                                       target:self
                                                     selector:@selector(playRetry:)
                                                     userInfo:nil
                                                      repeats:YES];
}

- (void)playRetry:(NSTimer *)timer {
    if ([_engine isPlaying]) {
        [self stopPlayRetry];
        return;
    }
    _playRetryCount++;
    if (_playRetryCount > 10) {
        [self stopPlayRetry];
        [self deactivateAudioSession];
        return;
    }
    [_engine play];
}



#pragma mark - Playback history

- (void)savePlaybackState {
    if ([_queue count] == 0) return;
    IPCMediaItem *cur = [self currentItem];
    if (!cur) return;

    NSMutableArray *pids = [NSMutableArray arrayWithCapacity:[_queue count]];
    NSUInteger i;
    for (i = 0; i < [_queue count] && i < 500; i++) {
        IPCMediaItem *it = [_queue objectAtIndex:i];
        [pids addObject:[NSNumber numberWithUnsignedLongLong:it.persistentID]];
    }
    if (![pids count]) return;

    NSInteger idx = [self queueIndex];
    if (idx < 0 || idx >= (NSInteger)[_queue count])
        idx = (NSInteger)[_queue indexOfObject:cur];
    if (idx == NSNotFound) idx = 0;
    // The persisted queue is capped; keep the index inside it.
    if (idx >= (NSInteger)[pids count]) idx = (NSInteger)[pids count] - 1;

    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    [d setObject:pids forKey:@"ipc.last.queue"];
    [d setInteger:idx forKey:@"ipc.last.index"];
    [d setDouble:[self currentTime] forKey:@"ipc.last.time"];
    if ([_engine isAvailable]) [d setFloat:[self volume] forKey:@"ipc.last.volume"];
    [d setInteger:[self shuffleMode] forKey:@"ipc.last.shuffle"];
    [d setInteger:[self repeatMode] forKey:@"ipc.last.repeat"];
    [d synchronize];
}

- (void)restoreLastPlaybackStateIfNeeded {
    if (_restoreAttempted) return;
    // If the library has not produced a payload yet, leave the attempt
    // unconsumed so a premature caller (e.g. a view in viewDidLoad) cannot
    // prevent the real restore from happening after the payload arrives.
    if (!_libraryReady && [_songs count] == 0) return;
    _restoreAttempted = YES;

    NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
    BOOL hasVolume = ([d objectForKey:@"ipc.last.volume"] != nil);
    BOOL hasShuffle = ([d objectForKey:@"ipc.last.shuffle"] != nil);
    BOOL hasRepeat = ([d objectForKey:@"ipc.last.repeat"] != nil);

    BOOL restoredQueue = NO;
    NSArray *pids = [d arrayForKey:@"ipc.last.queue"];
    // Only restore into an idle controller: never clobber playback the user
    // has already started (for example if the first payload arrives late).
    if ([pids count] && [_queue count] == 0 && [_songs count]) {
        NSArray *items = [self itemsForPersistentIDs:pids];
        if ([items count]) {
            NSInteger idx = [d integerForKey:@"ipc.last.index"];
            if (idx < 0 || idx >= (NSInteger)[items count]) idx = 0;

            [_queue release];
            _queue = [items retain];

            // Do not start playback. setQueue: selects the saved item, then the
            // player is paused and seeked. startPlayRetry is deliberately not
            // called so nothing resumes behind the UI's back.
            [self stopPlayRetry];
            [_engine setQueue:_queue startIndex:idx];
            [_engine pause];
            NSTimeInterval t = [d doubleForKey:@"ipc.last.time"];
            if (t > 0.0) [_engine seekToTime:t];
            restoredQueue = YES;
        }
    }

    if (hasVolume) [self setVolume:[d floatForKey:@"ipc.last.volume"]];
    if (hasShuffle) [self setShuffleMode:[d integerForKey:@"ipc.last.shuffle"]];
    if (hasRepeat) [self setRepeatMode:[d integerForKey:@"ipc.last.repeat"]];
    if (restoredQueue) _shuffled = ([self shuffleMode] != 0);

    if (!restoredQueue)

    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)applicationWillResignActive:(NSNotification *)note {
    [self savePlaybackState];
    if (![_engine isPlaying]) [self deactivateAudioSession];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [self savePlaybackState];
    if (![_engine isPlaying]) [self deactivateAudioSession];
}

- (void)overlayWillHide:(NSNotification *)note {
    [self savePlaybackState];
    if (![_engine isPlaying]) [self deactivateAudioSession];
}

#pragma mark - Album cover helpers

- (BOOL)itemHasArtwork:(IPCMediaItem *)item {
    if (!item) return NO;
    if (item.artwork || item.hasArtwork) return YES;
    id native = item.nativeItem;
    if (!native) return NO;
    @try {
        if ([native respondsToSelector:@selector(valueForProperty:)]) {
            id art = [native valueForProperty:MPMediaItemPropertyArtwork];
            return art != nil;
        }
    } @catch (NSException *e) {
    }
    return NO;
}

- (NSArray *)albumArtItems {
    NSMutableArray *out = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [_albums count]; i++) {
        NSDictionary *g = [_albums objectAtIndex:i];
        NSArray *items = [g objectForKey:@"items"];
        if (![items count]) continue;

        IPCMediaItem *chosen = nil;
        NSUInteger j;
        // Prefer the first track that actually has artwork so Cover Flow has a
        // real cover, but always fall back to the album's first item so the
        // caller can draw the default note tile / cover.
        for (j = 0; j < [items count]; j++) {
            IPCMediaItem *it = [items objectAtIndex:j];
            if ([self itemHasArtwork:it]) { chosen = it; break; }
        }
        if (!chosen) chosen = [items objectAtIndex:0];
        if (chosen) [out addObject:chosen];
    }
    return out;
}
@end
