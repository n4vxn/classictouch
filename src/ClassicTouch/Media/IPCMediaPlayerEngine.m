#import "IPCMediaPlayerEngine.h"

NSString *const IPCAudioDidStopNotification = @"IPCAudioDidStopNotification";
#import "IPCMediaLibrary.h"
#import "IPCCommon.h"
#include <stdlib.h>

@implementation IPCMediaPlayerEngine

+ (BOOL)isSupported {
    return NSClassFromString(@"AVAudioPlayer") != nil;
}

- (id)init {
    self = [super init];
    if (self) {
        _volume = 1.0f;
        _index = -1;
        _shuffleMode = 0;
        _repeatMode = 0;
    }
    return self;
}

- (void)dealloc {
    [_player stop];
    _player.delegate = nil;
    [_player release];
    [_items release];
    [super dealloc];
}

- (BOOL)isAvailable {
    return NSClassFromString(@"AVAudioPlayer") != nil;
}

- (NSString *)name {
    return @"AVAudioPlayer";
}

- (IPCMediaItem *)itemAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)[_items count]) return nil;
    return [_items objectAtIndex:index];
}

- (BOOL)loadCurrentAutoplay:(BOOL)autoplay {
    [_player stop];
    _player.delegate = nil;
    [_player release];
    _player = nil;

    IPCMediaItem *item = [self itemAtIndex:_index];
    if (!item) return NO;

    NSURL *url = item.fileURL;
    if (!url && item.nativeItem)
        url = [IPCMediaLibrary fileURLForMediaItem:item.nativeItem];
    if (!url) return NO;

    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:NULL];
    if (!p) return NO;
    p.delegate = self;
    p.volume = _volume;
    [p prepareToPlay];
    _player = p;
    if (autoplay) [p play];
    return YES;
}

- (void)postState {
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioStateDidChangeNotification
                                                        object:self];
}

- (void)setQueue:(NSArray *)items startIndex:(NSInteger)index {
    [_items release];
    _items = [items retain];
    if (index < 0 || index >= (NSInteger)[_items count]) index = 0;
    _index = ([_items count] ? index : -1);
    [self loadCurrentAutoplay:NO];
    [self postState];
}

- (void)play {
    if (!_player) {
        if (![self loadCurrentAutoplay:NO]) {
            [self postState];
            return;
        }
    }
    [_player play];
    [self postState];
}

- (void)pause {
    [_player pause];
    [self postState];
}

- (void)stop {
    [_player stop];
    [_player setCurrentTime:0];
    [self postState];
    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioDidStopNotification
                                                        object:self];
}

- (void)advance:(NSInteger)direction {
    NSInteger count = (NSInteger)[_items count];
    if (count == 0) return;
    BOOL wasPlaying = [_player isPlaying];
    NSInteger next = _index;

    if (_shuffleMode != 0 && count > 1) {
        NSInteger candidate = _index;
        while (candidate == _index)
            candidate = (NSInteger)(arc4random() % (unsigned)count);
        next = candidate;
    } else {
        next = _index + direction;
        if (next >= count) {
            if (_repeatMode == 2) next = 0;
            else {
                if (_repeatMode == 1) next = _index;
                else {
                    [_player stop];
                    [self postState];
                    [[NSNotificationCenter defaultCenter] postNotificationName:IPCAudioDidStopNotification
                                                                        object:self];
                    return;
                }
            }
        } else if (next < 0) {
            if (_repeatMode == 2) next = count - 1;
            else {
                if (_repeatMode == 1) next = _index;
                else next = 0;
            }
        }
    }

    _index = next;
    [self loadCurrentAutoplay:wasPlaying];
    [self postState];
}

- (void)next { [self advance:1]; }
- (void)previous { [self advance:-1]; }

- (void)seekToTime:(NSTimeInterval)time {
    if (!_player) return;
    NSTimeInterval duration = _player.duration;
    if (time < 0) time = 0;
    if (duration > 0 && time > duration) time = duration;
    _player.currentTime = time;
}

- (void)setVolume:(float)volume {
    _volume = IPCClamp(volume, 0.0f, 1.0f);
    _player.volume = _volume;
}

- (float)volume {
    return _volume;
}

- (BOOL)isPlaying {
    return _player.isPlaying;
}

- (NSTimeInterval)currentTime {
    return _player ? _player.currentTime : 0;
}

- (NSTimeInterval)duration {
    if (_player && _player.duration > 0.0) return _player.duration;
    IPCMediaItem *item = [self itemAtIndex:_index];
    return item ? item.duration : 0;
}

- (NSInteger)currentIndex {
    return _index;
}

- (IPCMediaItem *)currentItem {
    return [self itemAtIndex:_index];
}

- (void)setShuffleMode:(NSInteger)mode {
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 2;
    _shuffleMode = mode;
}

- (NSInteger)shuffleMode {
    return _shuffleMode;
}

- (void)setRepeatMode:(NSInteger)mode {
    if (mode < 0) mode = 0;
    if (mode > 2) mode = 2;
    _repeatMode = mode;
}

- (NSInteger)repeatMode {
    return _repeatMode;
}

#pragma mark - AVAudioPlayerDelegate

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (_repeatMode == 1) {
        player.currentTime = 0;
        [player play];
        [self postState];
        return;
    }
    [self next];
}

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    [self next];
}

@end
