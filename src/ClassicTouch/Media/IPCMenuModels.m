#import "IPCMenuModels.h"
#import "IPCCommon.h"
#import "IPCMediaLibrary.h"
#import <MediaPlayer/MediaPlayer.h>
#include <math.h>

UIImage *IPCDownscaleImage(UIImage *src, CGFloat maxDim) {
    if (!src) return nil;
    CGSize s = src.size;
    CGFloat m = MAX(s.width, s.height);
    if (m <= maxDim || m < 1.0f) return src;
    CGFloat f = maxDim / m;
    CGSize t = CGSizeMake(floorf(s.width * f), floorf(s.height * f));
    if (t.width < 1.0f || t.height < 1.0f) return nil;

    // CoreGraphics instead of UIGraphics: Cover Flow's decode queue is a
    // background thread and UIKit context creation is not safe there.
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(NULL, (size_t)t.width, (size_t)t.height,
        8, (size_t)t.width * 4, cs,
        kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    if (!ctx) return nil;
    CGContextSetInterpolationQuality(ctx, kCGInterpolationHigh);
    CGContextDrawImage(ctx, CGRectMake(0.0f, 0.0f, t.width, t.height), src.CGImage);
    CGImageRef scaled = CGBitmapContextCreateImage(ctx);
    CGContextRelease(ctx);
    if (!scaled) return nil;
    UIImage *out = [UIImage imageWithCGImage:scaled];
    CGImageRelease(scaled);
    return out;
}

@implementation IPCMediaItem
@synthesize title = _title, artist = _artist, album = _album;
@synthesize albumArtist = _albumArtist, duration = _duration;
@synthesize persistentID = _persistentID, nativeItem = _nativeItem, artwork = _artwork;
@synthesize hasArtwork = _hasArtwork;
@synthesize fileURL = _fileURL;

- (void)dealloc {
    [_title release]; [_artist release]; [_album release]; [_albumArtist release];
    [_nativeItem release]; [_fileURL release]; [_artwork release]; [_thumbArtwork release];
    [_mediumArtwork release];
    [super dealloc];
}

- (NSString *)displayTitle {
    if ([_title length]) return _title;
    return @"Unknown";
}

- (NSString *)displayArtist {
    if ([_artist length]) return _artist;
    return @"Unknown Artist";
}

- (NSComparisonResult)compareByTitle:(IPCMediaItem *)other {
    return [[self displayTitle] caseInsensitiveCompare:[other displayTitle]];
}

- (UIImage *)artworkWithSize:(CGSize)size {
    // File-based items decode on first use, on the main thread. The background
    // library scan only records whether an APIC frame exists.
    if (!_nativeItem && !_artwork && _fileURL && !_artworkTried) {
        _artworkTried = YES;
        UIImage *art = [IPCMediaLibrary artworkForFileAtPath:[_fileURL path]];
        if (art) _artwork = [IPCDownscaleImage(art, 256.0f) retain];
    }

    BOOL small = (size.width <= 64.0f && size.height <= 64.0f);
    BOOL medium = (!small && size.width <= 320.0f && size.height <= 320.0f);

    if (small && _thumbArtwork) return _thumbArtwork;
    if (medium && _mediumArtwork) return _mediumArtwork;
    if (!small && !medium && _artwork) return _artwork;
    if (small && _thumbTried) return nil;
    if (medium && _mediumTried) return nil;
    if (!small && !medium && _artworkTried) return nil;
    if (!_nativeItem && _artwork) {
        // File-based library: the embedded ID3 image is already loaded.
        if (small) {
            if (!_thumbArtwork && !_thumbTried) {
                _thumbTried = YES;
                _thumbArtwork = [IPCDownscaleImage(_artwork, 88.0f) retain];
            }
            return _thumbArtwork;
        }
        if (medium) {
            if (!_mediumArtwork && !_mediumTried) {
                _mediumTried = YES;
                _mediumArtwork = [IPCDownscaleImage(_artwork, 256.0f) retain];
            }
            return _mediumArtwork;
        }
        return _artwork;
    }
    if (!_nativeItem) return nil;

    if (small) _thumbTried = YES;
    else if (medium) _mediumTried = YES;
    else _artworkTried = YES;

    @try {
        id art = nil;
        if ([_nativeItem respondsToSelector:@selector(valueForProperty:)])
            art = [_nativeItem valueForProperty:MPMediaItemPropertyArtwork];
        if (art && [art respondsToSelector:@selector(imageWithSize:)]) {
            CGSize request;
            if (small) {
                // List tiles are 44 px.
                request = CGSizeMake(88.0f, 88.0f);
            } else if (medium) {
                // Now Playing, Cover Flow and the split preview share a 256 px
                // cache. 256 is still >1.7x the 150 pt Now Playing artwork,
                // and stops a large library from retaining a 640 px cover per
                // album (the preview cycles through every album).
                request = CGSizeMake(256.0f, 256.0f);
            } else {
                request = size;
                if ([art respondsToSelector:@selector(bounds)]) {
                    CGRect b = [art bounds];
                    if (b.size.width > 1.0f && b.size.height > 1.0f)
                        request = b.size;
                }
                if (request.width < 1.0f || request.height < 1.0f)
                    request = CGSizeMake(640.0f, 640.0f);

                CGFloat maxDim = MAX(request.width, request.height);
                if (maxDim > 640.0f) {
                    CGFloat f = 640.0f / maxDim;
                    request.width *= f;
                    request.height *= f;
                }
                if (request.width < size.width || request.height < size.height) {
                    CGFloat f = MAX(size.width / request.width,
                                    size.height / request.height);
                    request.width *= f;
                    request.height *= f;
                }
            }
            UIImage *img = [art imageWithSize:request];
            if (img) {
                if (small) { _thumbArtwork = [img retain]; return _thumbArtwork; }
                if (medium) { _mediumArtwork = [img retain]; return _mediumArtwork; }
                _artwork = [img retain];
                return _artwork;
            }
        }
    } @catch (NSException *e) {
    }
    return nil;
}
@end

@implementation IPCMenuRow
@synthesize title = _title, subtitle = _subtitle, action = _action;
@synthesize payload = _payload, nextScreen = _nextScreen, chevron = _chevron;
@synthesize style = _style, showDuration = _showDuration;

- (void)dealloc {
    [_title release]; [_subtitle release]; [_payload release]; [_nextScreen release];
    [super dealloc];
}

+ (IPCMenuRow *)row:(NSString *)title action:(IPCMenuAction)action {
    return [self row:title subtitle:nil action:action chevron:NO];
}

+ (IPCMenuRow *)row:(NSString *)title action:(IPCMenuAction)action chevron:(BOOL)chevron {
    return [self row:title subtitle:nil action:action chevron:chevron];
}

+ (IPCMenuRow *)row:(NSString *)title subtitle:(NSString *)subtitle
             action:(IPCMenuAction)action chevron:(BOOL)chevron {
    IPCMenuRow *r = [[[IPCMenuRow alloc] init] autorelease];
    r.title = title;
    r.subtitle = subtitle;
    r.action = action;
    r.chevron = chevron;
    return r;
}
@end

@implementation IPCMenuScreen
@synthesize title = _title, rows = _rows, selectedIndex = _selectedIndex;
@synthesize fullWidth = _fullWidth, rowHeight = _rowHeight;
@synthesize showsSeparators = _showsSeparators;
@synthesize kind = _kind, payload = _payload;

- (id)init {
    self = [super init];
    if (self) { _rows = [[NSMutableArray alloc] init]; _selectedIndex = 0; }
    return self;
}
- (void)dealloc { [_title release]; [_rows release]; [_payload release]; [super dealloc]; }
+ (IPCMenuScreen *)screen:(NSString *)title {
    IPCMenuScreen *s = [[[IPCMenuScreen alloc] init] autorelease];
    s.title = title;
    return s;
}
- (void)add:(IPCMenuRow *)row { if (row) [_rows addObject:row]; }
- (NSUInteger)count { return [_rows count]; }
- (IPCMenuRow *)rowAt:(NSUInteger)index {
    if (index >= [_rows count]) return nil;
    return [_rows objectAtIndex:index];
}
@end
