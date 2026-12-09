#import "IPCMenuBuilder.h"
#import "IPCAudioController.h"
#import "IPCMediaLibrary.h"
#import "IPCSettings.h"
#import "IPCShellHost.h"
#import "IPCCommon.h"

static NSString *IPCSongCountString(NSInteger count) {
    if (count <= 0) return @"No Songs";
    if (count == 1) return @"1 Song";
    return [NSString stringWithFormat:@"%d Songs", (int)count];
}

@implementation IPCMenuBuilder

- (id)initWithAudio:(IPCAudioController *)audio {
    self = [super init];
    if (self) _audio = audio;
    return self;
}

- (IPCMenuScreen *)rootScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"iPod"];
    s.kind = IPCMenuScreenKindRoot;

    IPCMenuRow *r = [IPCMenuRow row:@"Music" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self musicScreen]; [s add:r];

    r = [IPCMenuRow row:@"Settings" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self settingsScreen]; [s add:r];

    [s add:[IPCMenuRow row:@"Shuffle Songs" action:IPCMenuActionShuffleAll]];
    [s add:[IPCMenuRow row:@"Now Playing" action:IPCMenuActionNowPlaying]];
    return s;
}

- (IPCMenuScreen *)musicScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Music"];
    s.kind = IPCMenuScreenKindMusic;
    [s add:[IPCMenuRow row:@"Cover Flow" action:IPCMenuActionCoverFlow]];

    IPCMenuRow *r = [IPCMenuRow row:@"Playlists" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self playlistsScreen]; [s add:r];

    r = [IPCMenuRow row:@"Artists" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self artistsScreen]; [s add:r];

    r = [IPCMenuRow row:@"Albums" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self albumsScreen]; [s add:r];

    r = [IPCMenuRow row:@"Songs" action:IPCMenuActionPush];
    r.chevron = YES;
    r.nextScreen = [self songsScreenWithTitle:@"Songs"
                                        items:_audio.songs
                                         kind:IPCMenuScreenKindSongs];
    [s add:r];
    return s;
}

- (IPCMenuScreen *)songsScreenWithTitle:(NSString *)title
                                  items:(NSArray *)items
                                   kind:(IPCMenuScreenKind)kind {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.kind = kind;
    s.payload = items;
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    if (![items count]) {
        [s add:[IPCMenuRow row:@"No Music" subtitle:@"Sync with iTunes"
                       action:IPCMenuActionNone chevron:NO]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        IPCMediaItem *item = [items objectAtIndex:i];
        IPCMenuRow *row = [IPCMenuRow row:[item displayTitle]
                                 subtitle:[item displayArtist]
                                   action:IPCMenuActionPlayItem chevron:NO];
        row.payload = item;
        row.style = IPCMenuRowStyleSong;
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)playlistsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Playlists"];
    s.kind = IPCMenuScreenKindPlaylists;
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    NSArray *groups = _audio.playlists ? _audio.playlists : [NSArray array];
    if (![groups count]) {
        [s add:[IPCMenuRow row:@"No Playlists" action:IPCMenuActionNone]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *group = [groups objectAtIndex:i];
        NSArray *items = [group objectForKey:@"items"];
        NSString *name = [group objectForKey:@"title"];
        IPCMenuRow *row = [IPCMenuRow row:name
                                 subtitle:IPCSongCountString((NSInteger)[items count])
                                   action:IPCMenuActionPush chevron:YES];
        row.payload = items;
        row.style = IPCMenuRowStylePlaylist;
        row.nextScreen = [self playlistSongsScreenWithTitle:name items:items];
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)playlistSongsScreenWithTitle:(NSString *)title items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.kind = IPCMenuScreenKindPlaylistSongs;
    s.payload = items;
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;
    if (![items count]) {
        [s add:[IPCMenuRow row:@"No Songs" action:IPCMenuActionNone]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        IPCMediaItem *item = [items objectAtIndex:i];
        IPCMenuRow *row = [IPCMenuRow row:[item displayTitle]
                                 subtitle:[item displayArtist]
                                   action:IPCMenuActionPlayItem chevron:NO];
        row.payload = item;
        row.style = IPCMenuRowStyleAlbum; // 44 px artwork tile + title/artist
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)artistsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Artists"];
    s.kind = IPCMenuScreenKindArtists;
    s.fullWidth = YES;
    s.rowHeight = IPC_ROW_H;
    s.showsSeparators = NO;

    IPCMenuRow *all = [IPCMenuRow row:@"All Albums"
                               action:IPCMenuActionPush chevron:YES];
    all.nextScreen = [self albumsScreen];
    all.style = IPCMenuRowStyleMenu;
    [s add:all];

    NSArray *groups = _audio.artists ? _audio.artists : [NSArray array];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *group = [groups objectAtIndex:i];
        NSArray *items = [group objectForKey:@"items"];
        NSString *name = [group objectForKey:@"title"];
        IPCMenuRow *row = [IPCMenuRow row:name action:IPCMenuActionPush chevron:YES];
        row.payload = items;
        row.style = IPCMenuRowStyleMenu;
        row.nextScreen = [self artistAlbumsScreenWithTitle:name items:items];
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)artistAlbumsScreenWithTitle:(NSString *)artist items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:artist];
    s.kind = IPCMenuScreenKindArtistAlbums;
    s.payload = items;
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    IPCMenuRow *all = [IPCMenuRow row:@"All Songs"
                             subtitle:IPCSongCountString((NSInteger)[items count])
                               action:IPCMenuActionPush chevron:YES];
    all.style = IPCMenuRowStyleMusicNote;
    all.nextScreen = [self songsScreenWithTitle:artist
                                          items:items
                                           kind:IPCMenuScreenKindSongs];
    [s add:all];

    NSArray *groups = [IPCMediaLibrary group:items by:@"album"];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *group = [groups objectAtIndex:i];
        NSArray *albumItems = [group objectForKey:@"items"];
        NSString *album = [group objectForKey:@"title"];
        IPCMenuRow *row = [IPCMenuRow row:album
                                 subtitle:IPCSongCountString((NSInteger)[albumItems count])
                                   action:IPCMenuActionPush chevron:YES];
        row.payload = albumItems;
        row.style = IPCMenuRowStyleAlbum;
        row.nextScreen = [self albumSongsScreenWithTitle:album items:albumItems];
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)albumsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Albums"];
    s.kind = IPCMenuScreenKindAlbums;
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    IPCMenuRow *all = [IPCMenuRow row:@"All Songs"
                             subtitle:IPCSongCountString((NSInteger)[[_audio songs] count])
                               action:IPCMenuActionPush chevron:YES];
    all.style = IPCMenuRowStyleMusicNote;
    all.nextScreen = [self songsScreenWithTitle:@"All Songs"
                                          items:_audio.songs
                                           kind:IPCMenuScreenKindSongs];
    [s add:all];

    NSArray *groups = _audio.albums ? _audio.albums : [NSArray array];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *group = [groups objectAtIndex:i];
        NSArray *items = [group objectForKey:@"items"];
        NSString *album = [group objectForKey:@"title"];
        IPCMediaItem *first = [items count] ? [items objectAtIndex:0] : nil;
        NSString *subtitle = [first.albumArtist length]
            ? first.albumArtist : (first ? [first displayArtist] : @"");
        IPCMenuRow *row = [IPCMenuRow row:album
                                 subtitle:subtitle
                                   action:IPCMenuActionPush chevron:YES];
        row.payload = items;
        row.style = IPCMenuRowStyleAlbum;
        row.nextScreen = [self albumSongsScreenWithTitle:album items:items];
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)albumSongsScreenWithTitle:(NSString *)title items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.kind = IPCMenuScreenKindAlbumSongs;
    s.payload = items;
    s.fullWidth = YES;
    s.rowHeight = IPC_ROW_H;
    s.showsSeparators = NO;
    if (![items count]) {
        [s add:[IPCMenuRow row:@"No Songs" action:IPCMenuActionNone]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        IPCMediaItem *item = [items objectAtIndex:i];
        IPCMenuRow *row = [IPCMenuRow row:[item displayTitle]
                                   action:IPCMenuActionPlayItem chevron:NO];
        row.payload = item;
        row.style = IPCMenuRowStyleSongCompact;
        [s add:row];
    }
    return s;
}

- (IPCMenuScreen *)settingsScreen {
    IPCSettings *settings = [IPCSettings shared];
    BOOL shell = [[IPCShellRuntime shared] isShellMode];
    BOOL shellInstalled = [[NSFileManager defaultManager]
        fileExistsAtPath:@"/Library/ClassicTouch/SpringBoard-shell.plist"];
    BOOL stockAvailable = [[NSFileManager defaultManager]
        fileExistsAtPath:@"/System/Library/CoreServices/SpringBoard.app/SpringBoard"];

    IPCMenuScreen *s = [IPCMenuScreen screen:@"Settings"];
    s.kind = IPCMenuScreenKindSettings;
    s.fullWidth = YES;
    IPCMenuRow *r;

    r = [IPCMenuRow row:@"About" action:IPCMenuActionAbout]; r.chevron = YES; [s add:r];
    r = [IPCMenuRow row:@"Cover Flow" subtitle:[settings coverFlowTitle] action:IPCMenuActionCycleCoverFlow chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Size" subtitle:[settings wheelSizeTitle] action:IPCMenuActionWheelSize chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Sensitivity" subtitle:[settings wheelSensitivityTitle] action:IPCMenuActionWheelSensitivity chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Sound" subtitle:(settings.clickSoundEnabled ? @"On" : @"Off") action:IPCMenuActionToggleClick chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Vibrate" subtitle:(settings.vibrateEnabled ? @"On" : @"Off") action:IPCMenuActionToggleVibrate chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Split Screen Mode" subtitle:(settings.splitScreenEnabled ? @"On" : @"Off") action:IPCMenuActionToggleSplit chevron:YES]; [s add:r];
    if (shell) {
        r = [IPCMenuRow row:@"Brightness" subtitle:[settings brightnessTitle] action:IPCMenuActionBrightness chevron:YES];
        [s add:r];
        r = [IPCMenuRow row:@"Standby" subtitle:[settings standbyTitle] action:IPCMenuActionCycleStandby chevron:YES];
        [s add:r];
    }
    r = [IPCMenuRow row:@"Rescan Library" action:IPCMenuActionRescan chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Reset Settings" action:IPCMenuActionResetSettings chevron:YES]; [s add:r];

    if (shell) {
        r = [IPCMenuRow row:@"Restart Shell" action:IPCMenuActionRestartShell chevron:YES];
        [s add:r];
        if (stockAvailable) {
            r = [IPCMenuRow row:@"Exit to Stock iOS" subtitle:@"Restore apps" action:IPCMenuActionExitToStock chevron:YES];
            [s add:r];
        }
        r = [IPCMenuRow row:@"Restart Device" action:IPCMenuActionRebootDevice chevron:YES];
        [s add:r];
        r = [IPCMenuRow row:@"Power Off" action:IPCMenuActionPowerOffDevice chevron:YES];
        [s add:r];
    } else {
        r = [IPCMenuRow row:@"Exit to SpringBoard" action:IPCMenuActionExit chevron:YES];
        [s add:r];
        if (shellInstalled) {
            r = [IPCMenuRow row:@"Return to Shell" subtitle:@"Re-strip apps" action:IPCMenuActionReturnToShell chevron:YES];
            [s add:r];
        }
    }
    return s;
}

- (IPCMenuScreen *)brightnessScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Brightness"];
    s.kind = IPCMenuScreenKindBrightness;
    s.fullWidth = YES;
    return s;
}

- (IPCMenuScreen *)aboutScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"About"];
    s.kind = IPCMenuScreenKindAbout;
    s.fullWidth = YES;
    [s add:[IPCMenuRow row:@"ClassicTouch" subtitle:@"iPod Classic UI v1" action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Target" subtitle:@"iPhone OS 3.1.3 / armv6" action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Audio" subtitle:[_audio engineName] action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Songs"
                  subtitle:[NSString stringWithFormat:@"%d", (int)[[_audio songs] count]]
                    action:IPCMenuActionNone chevron:NO]];
    return s;
}

@end
