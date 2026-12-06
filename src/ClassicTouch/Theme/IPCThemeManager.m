#import "IPCThemeManager.h"
#import "IPCDeviceProfile.h"
#import <string.h>
#import <stdlib.h>

static NSString *const kIPCThemeDirectoryName = @"Silver.ipctheme";
static NSString *const kIPCThemePlistName = @"theme.plist";

static UIColor *IPCThemeColorFromPacked(unsigned long packed) {
    CGFloat alpha = 1.0f;
    if (packed > 0xFFFFFFUL) {
        alpha = ((packed >> 24) & 0xFF) / 255.0f;
        packed &= 0xFFFFFFUL;
    }
    CGFloat red = ((packed >> 16) & 0xFF) / 255.0f;
    CGFloat green = ((packed >> 8) & 0xFF) / 255.0f;
    CGFloat blue = (packed & 0xFF) / 255.0f;
    return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
}

static UIColor *IPCThemeColorFromString(NSString *string) {
    if (![string isKindOfClass:[NSString class]]) return nil;
    const char *utf8 = [string UTF8String];
    if (!utf8) return nil;
    if (utf8[0] == '#') utf8++;
    size_t length = strlen(utf8);
    if (length != 6 && length != 8) return nil;

    char *end = NULL;
    unsigned long packed = strtoul(utf8, &end, 16);
    if (end == utf8) return nil;
    if (length == 6) {
        return IPCThemeColorFromPacked(packed & 0xFFFFFFUL);
    }
    // #RRGGBBAA
    CGFloat red = ((packed >> 24) & 0xFF) / 255.0f;
    CGFloat green = ((packed >> 16) & 0xFF) / 255.0f;
    CGFloat blue = ((packed >> 8) & 0xFF) / 255.0f;
    CGFloat alpha = (packed & 0xFF) / 255.0f;
    return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
}

@interface IPCThemeManager (Private)
- (NSArray *)themeRoots;
- (NSDictionary *)themeDictionary;
- (NSString *)pathForAssetStem:(NSString *)stem;
@end

@implementation IPCThemeManager

+ (IPCThemeManager *)current {
    static IPCThemeManager *shared = nil;
    if (!shared) shared = [[IPCThemeManager alloc] init];
    return shared;
}

- (id)init {
    self = [super init];
    if (self) {
        _themePath = nil;
        _themePathSearched = NO;
        _imageCache = [[NSMutableDictionary alloc] init];
        _themeDictionary = nil;
        _colorCache = [[NSMutableDictionary alloc] init];
    }
    return self;
}

- (void)dealloc {
    [_themePath release];
    [_imageCache release];
    [_themeDictionary release];
    [_colorCache release];
    [super dealloc];
}

- (NSArray *)themeRoots {
    return [NSArray arrayWithObjects:
            [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Classic/Themes"],
            @"/Library/ClassicTouch/Classic/Themes",
            @"/Applications/ClassicTouch.app/Classic/Themes",
            @"/System/Library/CoreServices/SpringBoard.app/Classic/Themes", nil];
}

- (NSString *)themePath {
    if (_themePathSearched) return _themePath;
    _themePathSearched = YES;

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSArray *roots = [self themeRoots];
    NSUInteger i;
    for (i = 0; i < [roots count]; i++) {
        NSString *candidate = [[roots objectAtIndex:i]
                               stringByAppendingPathComponent:kIPCThemeDirectoryName];
        BOOL isDirectory = NO;
        if ([fileManager fileExistsAtPath:candidate isDirectory:&isDirectory] && isDirectory) {
            _themePath = [candidate copy];
            break;
        }
    }
    return _themePath;
}

- (NSDictionary *)themeDictionary {
    if (_themeDictionary) return _themeDictionary;
    NSString *path = [self themePath];
    if (!path) return nil;
    NSString *plistPath = [path stringByAppendingPathComponent:kIPCThemePlistName];
    NSDictionary *dictionary = [NSDictionary dictionaryWithContentsOfFile:plistPath];
    if (dictionary) _themeDictionary = [dictionary retain];
    return _themeDictionary;
}

- (NSString *)pathForAssetStem:(NSString *)stem {
    NSString *theme = [self themePath];
    if (!theme) return nil;
    NSFileManager *fileManager = [NSFileManager defaultManager];

    if ([[IPCDeviceProfile current] metrics].screenScale >= 2.0f) {
        NSString *retinaName = [stem stringByAppendingString:@"@2x.png"];
        NSString *retinaPath = [theme stringByAppendingPathComponent:retinaName];
        if ([fileManager fileExistsAtPath:retinaPath]) return retinaPath;
    }

    NSString *normalPath = [theme stringByAppendingPathComponent:
                            [stem stringByAppendingString:@".png"]];
    if ([fileManager fileExistsAtPath:normalPath]) return normalPath;
    return nil;
}

- (UIImage *)imageNamed:(NSString *)baseName {
    if (!baseName) return nil;
    UIImage *cached = [_imageCache objectForKey:baseName];
    if (cached) return cached;

    NSString *stem = [baseName stringByDeletingPathExtension];
    NSString *path = [self pathForAssetStem:stem];
    if (!path) return nil;

    UIImage *image = [UIImage imageWithContentsOfFile:path];
    if (image) [_imageCache setObject:image forKey:baseName];
    return image;
}

- (UIColor *)colorForKey:(NSString *)key {
    if (!key) return nil;

    UIColor *cached = [_colorCache objectForKey:key];
    if (cached) return cached;

    NSDictionary *theme = [self themeDictionary];
    id value = [theme objectForKey:key];
    if (!value) return nil;

    UIColor *color = nil;
    if ([value isKindOfClass:[NSNumber class]]) {
        color = IPCThemeColorFromPacked([value unsignedLongValue]);
    } else if ([value isKindOfClass:[NSString class]]) {
        color = IPCThemeColorFromString(value);
    }

    if (color) [_colorCache setObject:color forKey:key];
    return color;
}

@end
