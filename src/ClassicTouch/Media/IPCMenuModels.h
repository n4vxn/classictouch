// Data models for the menu: IPCMediaItem = one track, IPCMenuRow = one
// action, IPCMenuScreen = a list plus its kind/payload (used by the root to
// rebuild after a library change). No UI or playback logic lives here.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class IPCMenuScreen;

// Scales an embedded artwork image to a maximum dimension (points).
UIImage *IPCDownscaleImage(UIImage *src, CGFloat maxDim);

typedef enum {
    IPCMenuRowStyleMenu = 0,    // 24 px: title + optional right value + chevron
    IPCMenuRowStylePlaylist,    // 44 px: title + count, no artwork
    IPCMenuRowStyleAlbum,       // 44 px: 44x44 artwork + title + subtitle
    IPCMenuRowStyleMusicNote,   // 44 px: black note tile + title + subtitle
    IPCMenuRowStyleSong,        // 44 px: title + artist + now-playing icon
    IPCMenuRowStyleSongCompact  // 24 px: title + now-playing icon
} IPCMenuRowStyle;

typedef enum {
    IPCMenuActionNone = 0,
    IPCMenuActionPush,
    IPCMenuActionPlayItem,
    IPCMenuActionPlaySongs,
    IPCMenuActionShuffleAll,
    IPCMenuActionBack,
    IPCMenuActionNowPlaying,
    IPCMenuActionTogglePlay,
    IPCMenuActionNext,
    IPCMenuActionPrevious,
    IPCMenuActionRescan,
    IPCMenuActionExit,
    IPCMenuActionAbout,
    IPCMenuActionToggleClick,
    IPCMenuActionCoverFlow,
    IPCMenuActionWheelSize,
    IPCMenuActionWheelSensitivity,
    IPCMenuActionToggleVibrate,
    IPCMenuActionToggleSplit,
    IPCMenuActionCycleCoverFlow,
    IPCMenuActionResetSettings,
    IPCMenuActionRestartShell,
    IPCMenuActionExitToStock,
    IPCMenuActionCycleStandby,
    IPCMenuActionBrightness,
    IPCMenuActionRebootDevice,
    IPCMenuActionPowerOffDevice,
    IPCMenuActionReturnToShell
} IPCMenuAction;

@interface IPCMediaItem : NSObject {
    NSString *_title;
    NSString *_artist;
    NSString *_album;
    NSString *_albumArtist;
    NSTimeInterval _duration;
    unsigned long long _persistentID;
    id _nativeItem;
    NSURL *_fileURL;
    BOOL _hasArtwork;
    UIImage *_artwork;
    BOOL _artworkTried;
    UIImage *_thumbArtwork;
    BOOL _thumbTried;
    UIImage *_mediumArtwork;
    BOOL _mediumTried;
}

@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *albumArtist;
@property (nonatomic, assign) NSTimeInterval duration;
@property (nonatomic, assign) unsigned long long persistentID;
@property (nonatomic, retain) id nativeItem;
@property (nonatomic, retain) NSURL *fileURL;
@property (nonatomic, assign) BOOL hasArtwork;
@property (nonatomic, retain) UIImage *artwork;

- (NSString *)displayTitle;
- (NSString *)displayArtist;
- (NSComparisonResult)compareByTitle:(IPCMediaItem *)other;
- (UIImage *)artworkWithSize:(CGSize)size;

@end

@interface IPCMenuRow : NSObject {
    NSString *_title;
    NSString *_subtitle;
    IPCMenuAction _action;
    id _payload;
    IPCMenuScreen *_nextScreen;
    BOOL _chevron;
    IPCMenuRowStyle _style;
    BOOL _showDuration;
}
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, assign) IPCMenuAction action;
@property (nonatomic, retain) id payload;
@property (nonatomic, retain) IPCMenuScreen *nextScreen;
@property (nonatomic, assign) BOOL chevron;
@property (nonatomic, assign) IPCMenuRowStyle style;
@property (nonatomic, assign) BOOL showDuration;

+ (IPCMenuRow *)row:(NSString *)title action:(IPCMenuAction)action;
+ (IPCMenuRow *)row:(NSString *)title subtitle:(NSString *)subtitle
             action:(IPCMenuAction)action chevron:(BOOL)chevron;
+ (IPCMenuRow *)row:(NSString *)title action:(IPCMenuAction)action chevron:(BOOL)chevron;
@end

// Identifies the screen for rebuilds after the library/settings change.
// Navigation and refresh code switch on this instead of comparing titles.
typedef enum {
    IPCMenuScreenKindRoot = 0,
    IPCMenuScreenKindMusic,
    IPCMenuScreenKindPlaylists,
    IPCMenuScreenKindPlaylistSongs,
    IPCMenuScreenKindArtists,
    IPCMenuScreenKindArtistAlbums,
    IPCMenuScreenKindAlbums,
    IPCMenuScreenKindAlbumSongs,
    IPCMenuScreenKindSongs,
    IPCMenuScreenKindSettings,
    IPCMenuScreenKindBrightness,
    IPCMenuScreenKindAbout
} IPCMenuScreenKind;

@interface IPCMenuScreen : NSObject {
    NSString *_title;
    NSMutableArray *_rows;
    NSInteger _selectedIndex;
    BOOL _fullWidth;
    CGFloat _rowHeight;
    BOOL _showsSeparators;
    IPCMenuScreenKind _kind;
    id _payload;
}
@property (nonatomic, copy) NSString *title;
@property (nonatomic, retain) NSMutableArray *rows;
@property (nonatomic, assign) NSInteger selectedIndex;
@property (nonatomic, assign) BOOL fullWidth;
@property (nonatomic, assign) CGFloat rowHeight;
@property (nonatomic, assign) BOOL showsSeparators;
@property (nonatomic, assign) IPCMenuScreenKind kind;
// Context for a rebuild: the song array for Songs/playlist/album screens.
@property (nonatomic, retain) id payload;

+ (IPCMenuScreen *)screen:(NSString *)title;
- (void)add:(IPCMenuRow *)row;
- (NSUInteger)count;
- (IPCMenuRow *)rowAt:(NSUInteger)index;
@end
