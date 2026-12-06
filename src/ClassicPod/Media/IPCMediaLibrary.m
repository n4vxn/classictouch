#import "IPCMediaLibrary.h"
#import "IPCMenuModels.h"
#import "IPCCommon.h"
#import <MediaPlayer/MediaPlayer.h>

@implementation IPCMediaLibrary

+ (BOOL)isSupported {
    return NSClassFromString(@"MPMediaQuery") != nil;
}

+ (IPCMediaItem *)wrap:(MPMediaItem *)mi {
    if (!mi) return nil;
    IPCMediaItem *it = [[[IPCMediaItem alloc] init] autorelease];
    id v = [mi valueForProperty:MPMediaItemPropertyTitle];
    it.title = ([v isKindOfClass:[NSString class]] ? v : @"Unknown");
    v = [mi valueForProperty:MPMediaItemPropertyArtist];
    if ([v isKindOfClass:[NSString class]]) it.artist = v;
    v = [mi valueForProperty:MPMediaItemPropertyAlbumTitle];
    if ([v isKindOfClass:[NSString class]]) it.album = v;
    v = [mi valueForProperty:MPMediaItemPropertyAlbumArtist];
    if ([v isKindOfClass:[NSString class]]) it.albumArtist = v;
    v = [mi valueForProperty:MPMediaItemPropertyPlaybackDuration];
    if (v) it.duration = [v doubleValue];
    v = [mi valueForProperty:MPMediaItemPropertyPersistentID];
    if (v) it.persistentID = [v unsignedLongLongValue];
    it.nativeItem = mi;
    return it;
}

+ (NSArray *)wrapArray:(NSArray *)native {
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:[native count]];
    NSUInteger i;
    for (i = 0; i < [native count]; i++) {
        IPCMediaItem *it = [self wrap:[native objectAtIndex:i]];
        if (it) [out addObject:it];
    }
    return out;
}

+ (NSArray *)songs {
    if (![self isSupported]) return [NSArray array];
    return [self wrapArray:[[MPMediaQuery songsQuery] items]];
}

+ (NSArray *)group:(NSArray *)songs by:(NSString *)key {
    NSMutableDictionary *groups = [NSMutableDictionary dictionary];
    NSUInteger i;
    for (i = 0; i < [songs count]; i++) {
        IPCMediaItem *it = [songs objectAtIndex:i];
        NSString *value = [key isEqualToString:@"artist"]
            ? [it displayArtist]
            : ([it.album length] ? it.album : @"Unknown Album");
        NSMutableArray *arr = [groups objectForKey:value];
        if (!arr) { arr = [NSMutableArray array]; [groups setObject:arr forKey:value]; }
        [arr addObject:it];
    }
    NSMutableArray *out = [NSMutableArray array];
    NSArray *keys = [[groups allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for (i = 0; i < [keys count]; i++) {
        NSString *k = [keys objectAtIndex:i];
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        k, @"title", [groups objectForKey:k], @"items", nil]];
    }
    return out;
}

+ (NSArray *)artists { return [self group:[self songs] by:@"artist"]; }
+ (NSArray *)albums { return [self group:[self songs] by:@"album"]; }

+ (NSArray *)playlists {
    if (![self isSupported]) return [NSArray array];
    NSMutableArray *out = [NSMutableArray array];
    NSArray *cols = [[MPMediaQuery playlistsQuery] collections];
    NSUInteger i;
    for (i = 0; i < [cols count]; i++) {
        id col = [cols objectAtIndex:i];
        NSString *name = nil;
        @try {
            if ([col respondsToSelector:@selector(valueForProperty:)])
                name = [col valueForProperty:MPMediaPlaylistPropertyName];
        } @catch (NSException *e) { name = nil; }
        if (![name length]) name = @"Playlist";
        NSArray *items = [self wrapArray:[col items]];
        // Keep empty playlists so the UI can show No Songs.
        [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                        name, @"title", items, @"items", nil]];
    }
    return out;
}

@end
