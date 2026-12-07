#import "IPCMediaLibrary.h"
#import "IPCMenuModels.h"
#import "IPCCommon.h"
#import <MediaPlayer/MediaPlayer.h>
#import <AudioToolbox/AudioToolbox.h>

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
    it.fileURL = [self fileURLForMediaItem:mi];
    return it;
}

#pragma mark - Audio file resolution

// iOS 4+ exposes MPMediaItemPropertyAssetURL. iPhone OS 3.1.3 does not, so
// first try the private MediaLibrary properties and then match the file tags
// under iTunes_Control/Music. AVAudioPlayer needs a real file URL.
+ (NSString *)indexKeyTitle:(NSString *)title artist:(NSString *)artist album:(NSString *)album {
    NSString *t = [[title lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *a = [[artist lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *b = [[album lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t) t = @"";
    if (!a) a = @"";
    if (!b) b = @"";
    return [NSString stringWithFormat:@"%@|%@|%@", t, a, b];
}

+ (NSArray *)indexKeysForTitle:(NSString *)title artist:(NSString *)artist album:(NSString *)album {
    NSString *t = [[title lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *a = [[artist lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *b = [[album lowercaseString] stringByTrimmingCharactersInSet:
                   [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!t) t = @"";
    if (!a) a = @"";
    if (!b) b = @"";
    NSMutableArray *keys = [NSMutableArray arrayWithObject:
        [NSString stringWithFormat:@"%@|%@|%@", t, a, b]];
    if ([t length]) {
        [keys addObject:[NSString stringWithFormat:@"%@|%@", t, b]];
        [keys addObject:[NSString stringWithFormat:@"%@|%@", t, a]];
        [keys addObject:t];
    }
    return keys;
}

+ (NSDictionary *)musicFileIndex {
    static NSDictionary *index = nil;
    @synchronized (self) {
        if (index) return index;
        NSMutableDictionary *map = [NSMutableDictionary dictionary];
        NSString *root = @"/var/mobile/Media/iTunes_Control/Music";
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDirectoryEnumerator *e = [fm enumeratorAtPath:root];
        NSString *rel;
        while ((rel = [e nextObject])) {
            NSString *ext = [[rel pathExtension] lowercaseString];
            if (!([ext isEqualToString:@"mp3"] || [ext isEqualToString:@"m4a"] ||
                  [ext isEqualToString:@"aac"] || [ext isEqualToString:@"wav"] ||
                  [ext isEqualToString:@"aif"] || [ext isEqualToString:@"aiff"] ||
                  [ext isEqualToString:@"alac"] || [ext isEqualToString:@"m4b"]))
                continue;
            NSString *path = [root stringByAppendingPathComponent:rel];
            NSURL *url = [NSURL fileURLWithPath:path];
            AudioFileID af = NULL;
            if (AudioFileOpenURL((CFURLRef)url, kAudioFileReadPermission, 0, &af) != noErr)
                continue;
            CFDictionaryRef info = NULL;
            UInt32 size = sizeof(info);
            if (AudioFileGetProperty(af, kAudioFilePropertyInfoDictionary, &size, &info) == noErr && info) {
                NSDictionary *d = (NSDictionary *)info;
                NSString *title = [d objectForKey:@"title"];
                NSString *artist = [d objectForKey:@"artist"];
                NSString *album = [d objectForKey:@"album"];
                NSArray *keys = [self indexKeysForTitle:title artist:artist album:album];
                NSUInteger i;
                for (i = 0; i < [keys count]; i++) {
                    NSString *key = [keys objectAtIndex:i];
                    if ([key length] > 2 && ![map objectForKey:key])
                        [map setObject:path forKey:key];
                }
                CFRelease(info);
            }
            AudioFileClose(af);
        }
        index = [map copy];
        return index;
    }
}

+ (NSURL *)fileURLForMediaItem:(id)mi {
    NSArray *keys = [NSArray arrayWithObjects:
                     @"assetURL", @"filePath", @"URL", @"path", @"location", nil];
    NSUInteger i;
    for (i = 0; i < [keys count]; i++) {
        id v = nil;
        @try {
            v = [mi valueForProperty:[keys objectAtIndex:i]];
        } @catch (NSException *e) {
            v = nil;
        }
        if ([v isKindOfClass:[NSURL class]]) return v;
        if ([v isKindOfClass:[NSString class]] && [v length]) {
            if ([v hasPrefix:@"file://"]) return [NSURL URLWithString:v];
            return [NSURL fileURLWithPath:v];
        }
    }

    id title = [mi valueForProperty:MPMediaItemPropertyTitle];
    id artist = [mi valueForProperty:MPMediaItemPropertyArtist];
    id album = [mi valueForProperty:MPMediaItemPropertyAlbumTitle];
    NSArray *lookup = [self indexKeysForTitle:title artist:artist album:album];
    NSDictionary *index = [self musicFileIndex];
    for (i = 0; i < [lookup count]; i++) {
        NSString *path = [index objectForKey:[lookup objectAtIndex:i]];
        if ([path length]) return [NSURL fileURLWithPath:path];
    }
    return nil;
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
