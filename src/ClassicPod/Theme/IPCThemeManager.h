#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// Resolves the active Silver.ipctheme bundle. Theme lookups are intentionally
// independent of IPCClassicTheme so screens can migrate one asset at a time.
@interface IPCThemeManager : NSObject {
    NSString *_themePath;
    BOOL _themePathSearched;
    NSMutableDictionary *_imageCache;
    NSDictionary *_themeDictionary;
    NSMutableDictionary *_colorCache;
}

+ (IPCThemeManager *)current;

// Path to the active Silver.ipctheme directory, or nil when no theme is staged.
- (NSString *)themePath;

// baseName is an extension-less asset name such as @"wheel_deck". On Retina
// devices the @2x variant is preferred and the 1x file is the fallback.
- (UIImage *)imageNamed:(NSString *)baseName;

// Reads theme.plist. Accepts an NSNumber packed as 0xRRGGBB or a #RRGGBB /
// #RRGGBBAA string. Returns nil when the key or theme is absent.
- (UIColor *)colorForKey:(NSString *)key;

@end
