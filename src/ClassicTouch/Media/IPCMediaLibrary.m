#import "IPCMediaLibrary.h"
#import "IPCMenuModels.h"
#import "IPCCommon.h"
#import <MediaPlayer/MediaPlayer.h>
#import <AudioToolbox/AudioToolbox.h>

// ImageIO is a private framework on iPhone OS 3.1.3 and its headers are not in
// the SDK. These are the two functions/keys used for background-safe decoding.
typedef struct __CGImageSource *CGImageSourceRef;
extern CGImageSourceRef CGImageSourceCreateWithData(CFDataRef data,
                                                    CFDictionaryRef options);
extern CGImageRef CGImageSourceCreateThumbnailAtIndex(CGImageSourceRef source,
                                                      size_t index,
                                                      CFDictionaryRef options);
extern const CFStringRef kCGImageSourceCreateThumbnailFromImageAlways;
extern const CFStringRef kCGImageSourceThumbnailMaxPixelSize;
extern const CFStringRef kCGImageSourceCreateThumbnailWithTransform;

@interface IPCMediaLibrary (Private)
+ (NSArray *)songsFromFiles;
+ (NSData *)artworkDataForFileAtPath:(NSString *)path;
+ (UIImage *)artworkForFileAtPath:(NSString *)path;
+ (BOOL)assetURLSupported;
@end

@implementation IPCMediaLibrary

static unsigned int IPCID3Synchsafe(const unsigned char *p) {
    return ((unsigned int)(p[0] & 0x7f) << 21) |
           ((unsigned int)(p[1] & 0x7f) << 14) |
           ((unsigned int)(p[2] & 0x7f) << 7) |
           (unsigned int)(p[3] & 0x7f);
}

static unsigned int IPCID3BE32(const unsigned char *p) {
    return ((unsigned int)p[0] << 24) | ((unsigned int)p[1] << 16) |
           ((unsigned int)p[2] << 8) | (unsigned int)p[3];
}

+ (NSData *)artworkDataForFileAtPath:(NSString *)path {
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:path];
    if (!fh) return nil;
    NSData *head = [fh readDataOfLength:10];
    if ([head length] < 10) { [fh closeFile]; return nil; }
    const unsigned char *h = [head bytes];
    if (h[0] != 'I' || h[1] != 'D' || h[2] != '3') { [fh closeFile]; return nil; }

    int version = h[3];
    unsigned int tagSize = IPCID3Synchsafe(h + 6);
    if (tagSize == 0 || tagSize > 8u * 1024u * 1024u) { [fh closeFile]; return nil; }
    NSData *tag = [fh readDataOfLength:tagSize];
    [fh closeFile];
    if (!tag) return nil;

    const unsigned char *d = [tag bytes];
    NSUInteger len = [tag length];
    NSUInteger pos = 0;
    while (pos + 10 <= len) {
        if (!((d[pos] >= 'A' && d[pos] <= 'Z') || (d[pos] >= '0' && d[pos] <= '9')))
            break;
        unsigned int frameSize = (version >= 4) ? IPCID3Synchsafe(d + pos + 4)
                                                : IPCID3BE32(d + pos + 4);
        if (frameSize == 0 || pos + 10 + frameSize > len) break;

        if (d[pos] == 'A' && d[pos+1] == 'P' && d[pos+2] == 'I' && d[pos+3] == 'C') {
            const unsigned char *p = d + pos + 10;
            NSUInteger n = frameSize;
            unsigned char encoding = p[0];
            NSUInteger i = 1;

            // MIME type is ISO-8859-1, NUL terminated.
            while (i < n && p[i] != 0) i++;
            i++;
            if (i < n) i++; // picture type

            // Description is NUL terminated; UTF-16 uses a two-byte NUL.
            if (encoding == 1 || encoding == 2) {
                while (i + 1 < n && !(p[i] == 0 && p[i+1] == 0)) i += 2;
                i += 2;
            } else {
                while (i < n && p[i] != 0) i++;
                i++;
            }

            if (i < n)
                return [NSData dataWithBytes:p + i length:n - i];
        }
        pos += 10 + frameSize;
    }
    return nil;
}

+ (UIImage *)artworkForFileAtPath:(NSString *)path {
    NSData *imgData = [self artworkDataForFileAtPath:path];
    if (!imgData) return nil;

    // ImageIO is safe from Cover Flow's background decode queue; UIImage's
    // lazy data decode is not.
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)imgData, NULL);
    if (!source) return nil;
    NSDictionary *opts = [NSDictionary dictionaryWithObjectsAndKeys:
        (id)kCFBooleanTrue, (id)kCGImageSourceCreateThumbnailFromImageAlways,
        [NSNumber numberWithInt:640], (id)kCGImageSourceThumbnailMaxPixelSize,
        (id)kCFBooleanTrue, (id)kCGImageSourceCreateThumbnailWithTransform,
        nil];
    CGImageRef cg = CGImageSourceCreateThumbnailAtIndex(source, 0, (CFDictionaryRef)opts);
    CFRelease(source);
    if (!cg) return nil;
    UIImage *img = [UIImage imageWithCGImage:cg];
    CGImageRelease(cg);
    return img;
}

static id IPCValue(id obj, NSString *key) {
    @try {
        return [obj valueForProperty:key];
    } @catch (NSException *e) {
        return nil;
    }
}

+ (BOOL)assetURLSupported {
    NSString *v = [[UIDevice currentDevice] systemVersion];
    NSArray *p = [v componentsSeparatedByString:@"."];
    NSInteger major = [p count] ? [[p objectAtIndex:0] integerValue] : 3;
    return major >= 4;
}

+ (BOOL)isSupported {
    return NSClassFromString(@"MPMediaQuery") != nil;
}

+ (IPCMediaItem *)wrap:(MPMediaItem *)mi {
    if (!mi) return nil;
    IPCMediaItem *it = [[[IPCMediaItem alloc] init] autorelease];
    id v = IPCValue(mi, MPMediaItemPropertyTitle);
    it.title = ([v isKindOfClass:[NSString class]] ? v : @"Unknown");
    v = IPCValue(mi, MPMediaItemPropertyArtist);
    if ([v isKindOfClass:[NSString class]]) it.artist = v;
    v = IPCValue(mi, MPMediaItemPropertyAlbumTitle);
    if ([v isKindOfClass:[NSString class]]) it.album = v;
    v = IPCValue(mi, MPMediaItemPropertyAlbumArtist);
    if ([v isKindOfClass:[NSString class]]) it.albumArtist = v;
    v = IPCValue(mi, MPMediaItemPropertyPlaybackDuration);
    if (v) it.duration = [v doubleValue];
    v = IPCValue(mi, MPMediaItemPropertyPersistentID);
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
        IPCLog(@"scan enumerator");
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

    // Asking MPMediaItem for assetURL/private path keys on iPhone OS 3 can
    // hang or abort inside MediaLibrary. Only iOS 4+ has the real asset URL.
    if ([self assetURLSupported]) {
        id v = IPCValue(mi, @"assetURL");
        if ([v isKindOfClass:[NSURL class]]) {
            return v;
        }
    }

    id title = IPCValue(mi, MPMediaItemPropertyTitle);
    id artist = IPCValue(mi, MPMediaItemPropertyArtist);
    id album = IPCValue(mi, MPMediaItemPropertyAlbumTitle);
    NSArray *lookup = [self indexKeysForTitle:title artist:artist album:album];
    NSDictionary *index = [self musicFileIndex];

    NSUInteger i;
    for (i = 0; i < [lookup count]; i++) {
        NSString *path = [index objectForKey:[lookup objectAtIndex:i]];
        if ([path length]) {
            return [NSURL fileURLWithPath:path];
        }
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

+ (NSArray *)songsFromFiles {
    static NSArray *cached = nil;
    @synchronized (self) {
        if (cached) return cached;

        NSMutableArray *out = [NSMutableArray array];
        NSString *root = @"/var/mobile/Media/iTunes_Control/Music";
        NSFileManager *fm = [NSFileManager defaultManager];
        NSInteger seen = 0, openFail = 0, infoFail = 0;
        IPCLog([NSString stringWithFormat:@"scan root=%@ exists=%d readable=%d",
                   root, [fm fileExistsAtPath:root], [fm isReadableFileAtPath:root]]);
        NSDirectoryEnumerator *e = [fm enumeratorAtPath:root];
        NSString *rel;
        while ((rel = [e nextObject])) {
            NSString *ext = [[rel pathExtension] lowercaseString];
            if (!([ext isEqualToString:@"mp3"] || [ext isEqualToString:@"m4a"] ||
                  [ext isEqualToString:@"aac"] || [ext isEqualToString:@"wav"] ||
                  [ext isEqualToString:@"aif"] || [ext isEqualToString:@"aiff"] ||
                  [ext isEqualToString:@"alac"] || [ext isEqualToString:@"m4b"]))
                continue;
            seen++;

            NSString *path = [root stringByAppendingPathComponent:rel];
            NSURL *url = [NSURL fileURLWithPath:path];
            AudioFileID af = NULL;
            if (AudioFileOpenURL((CFURLRef)url, kAudioFileReadPermission, 0, &af) != noErr) {
                openFail++;
                continue;
            }

            CFDictionaryRef info = NULL;
            UInt32 size = sizeof(info);
            if (AudioFileGetProperty(af, kAudioFilePropertyInfoDictionary, &size, &info) == noErr && info) {
                NSDictionary *d = (NSDictionary *)info;
                IPCMediaItem *it = [[[IPCMediaItem alloc] init] autorelease];

                id title = [d objectForKey:@"title"];
                id artist = [d objectForKey:@"artist"];
                id album = [d objectForKey:@"album"];
                id duration = [d objectForKey:@"approximate duration in seconds"];

                it.title = ([title isKindOfClass:[NSString class]] && [title length])
                    ? title : [[path lastPathComponent] stringByDeletingPathExtension];
                if ([artist isKindOfClass:[NSString class]]) it.artist = artist;
                if ([album isKindOfClass:[NSString class]]) it.album = album;
                if (duration) it.duration = [duration doubleValue];
                it.fileURL = url;
                it.persistentID = (unsigned long long)[path hash];
                // Never touch UIKit here: this runs on a background thread in
                // SpringBoard. Just record whether embedded art exists; the UI
                // decodes it lazily on the main thread.
                it.hasArtwork = ([self artworkDataForFileAtPath:path] != nil);
                [out addObject:it];

                CFRelease(info);
            } else {
                infoFail++;
            }
            AudioFileClose(af);
        }

        [out sortUsingSelector:@selector(compareByTitle:)];
        IPCLog([NSString stringWithFormat:@"scan done seen=%d openFail=%d infoFail=%d added=%d",
                   (int)seen, (int)openFail, (int)infoFail, (int)[out count]]);
        // Do not cache an empty scan. On a cold boot the Music directory can
        // be unreadable/not mounted yet; caching empty makes the five retry
        // attempts in IPCAudioController all return the same empty array.
        if ([out count] > 0) {
            cached = [out copy];
            return cached;
        }
        return out;
    }
}

+ (NSArray *)songs {
    // iOS 3 has no MediaLibrary server once SpringBoard is replaced; asking
    // MPMediaQuery blocks for seconds. Use the file/tag library directly.
    if (![self assetURLSupported]) return [self songsFromFiles];

    NSArray *native = nil;
    if ([self isSupported] && [MPMediaQuery respondsToSelector:@selector(songsQuery)]) {
        @try {
            native = [[MPMediaQuery songsQuery] items];
        } @catch (NSException *e) {
            native = nil;
        }
    }
    if ([native count]) {
        IPCLog([NSString stringWithFormat:@"songs: MPMediaQuery count=%d", (int)[native count]]);
        NSArray *wrapped = [self wrapArray:native];
        IPCLog([NSString stringWithFormat:@"songs: wrapped=%d", (int)[wrapped count]]);
        return wrapped;
    }

    // iPhone OS 3.1.3 ships an empty iTunesDB after some restores. The files
    // are still present under iTunes_Control/Music, so build the list from
    // their AudioFile tags instead of showing an empty library.
    IPCLog([NSString stringWithFormat:@"songs: MPMediaQuery empty, using files (supported=%d)",
               (int)[self isSupported]]);
    NSArray *fallback = [self songsFromFiles];
    IPCLog([NSString stringWithFormat:@"songs: file fallback count=%d", (int)[fallback count]]);
    return fallback;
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
    NSMutableArray *out = [NSMutableArray array];
    // Never touch MPMediaQuery on iPhone OS 3.x: SpringBoard (and therefore the
    // MediaLibrary server) is not running in shell mode, and the query blocks
    // waiting for a daemon that will never answer. Use the file library only.
    if ([self assetURLSupported] &&
        [self isSupported] && [MPMediaQuery respondsToSelector:@selector(playlistsQuery)]) {
        NSArray *cols = nil;
        @try {
            cols = [[MPMediaQuery playlistsQuery] collections];
        } @catch (NSException *e) {
            cols = nil;
        }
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
    }

    // 3.1.3 file-based fallback: expose the whole library as one playlist.
    if ([out count] == 0) {
        NSArray *all = [self songs];
        if ([all count])
            [out addObject:[NSDictionary dictionaryWithObjectsAndKeys:
                            @"All Songs", @"title", all, @"items", nil]];
    }
    return out;
}

@end
