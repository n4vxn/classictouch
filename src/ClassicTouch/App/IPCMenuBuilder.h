#import <Foundation/Foundation.h>
#import "IPCMenuModels.h"

@class IPCAudioController;

// Builds the menu hierarchy from the current audio library and settings.
//
// This file owns screen *structure* only. The root view controller owns
// navigation and actions; rows carry semantic IPCMenuAction values and, where
// needed, a payload. Each screen records its kind so the root can rebuild it
// after a library refresh without matching display titles.
@interface IPCMenuBuilder : NSObject {
    IPCAudioController *_audio;   // owned by the app, not retained here
}

- (id)initWithAudio:(IPCAudioController *)audio;

- (IPCMenuScreen *)rootScreen;
- (IPCMenuScreen *)musicScreen;
- (IPCMenuScreen *)playlistsScreen;
- (IPCMenuScreen *)playlistSongsScreenWithTitle:(NSString *)title items:(NSArray *)items;
- (IPCMenuScreen *)artistsScreen;
- (IPCMenuScreen *)artistAlbumsScreenWithTitle:(NSString *)artist items:(NSArray *)items;
- (IPCMenuScreen *)albumsScreen;
- (IPCMenuScreen *)albumSongsScreenWithTitle:(NSString *)title items:(NSArray *)items;
- (IPCMenuScreen *)songsScreenWithTitle:(NSString *)title
                                  items:(NSArray *)items
                                   kind:(IPCMenuScreenKind)kind;
- (IPCMenuScreen *)settingsScreen;
- (IPCMenuScreen *)brightnessScreen;
- (IPCMenuScreen *)aboutScreen;

@end
