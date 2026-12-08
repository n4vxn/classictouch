#import "IPCClassicRootViewController.h"
#import "IPCClassicView.h"
#import "IPCClassicTheme.h"
#import "IPCWheelControlView.h"
#import "IPCHIDSystem.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#import "IPCFeedback.h"
#import "IPCSettings.h"
#import "IPCMenuModels.h"
#import "IPCAudioController.h"
#import "IPCMediaLibrary.h"
#import "IPCCommon.h"
#import "IPCDeviceProfile.h"
#import "IPCShellHost.h"

static NSString *IPCSongCountString(NSInteger n) {
    if (n <= 0) return @"No Songs";
    if (n == 1) return @"1 Song";
    return [NSString stringWithFormat:@"%d Songs", (int)n];
}

@implementation IPCClassicRootViewController

@synthesize exitDelegate = _exitDelegate, standalone = _standalone;

- (id)initWithExitDelegate:(id<IPCClassicRootDelegate>)delegate {
    self = [super init];
    if (self) {
        _exitDelegate = delegate;
        _audio = [IPCAudioController shared];
        _screens = [[NSMutableArray alloc] init];
        [[IPCSettings shared] load];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_timer invalidate];
    [_rootScreen release];
    [_screens release];
    [_viewport release];
    [_wheel release];
    [super dealloc];
}

- (IPCMenuScreen *)currentScreen { return [_screens count] ? [_screens lastObject] : _rootScreen; }

- (void)loadView {
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 480)];
    v.backgroundColor = [UIColor whiteColor];
    v.opaque = YES;
    self.view = v;
    [v release];
}

- (void)viewDidLoad {
    IPCLibraryLog(@"root: viewDidLoad");
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(hidTouchMoved:)
                                                 name:IPCHIDTouchNotification
                                               object:nil];
    [super viewDidLoad];

    _viewport = [[IPCClassicView alloc] initWithFrame:CGRectZero];
    _viewport.userInteractionEnabled = NO;
    _viewport.tapDelegate = self;
    _wheel = [[IPCWheelControlView alloc] initWithFrame:CGRectZero];
    _wheel.delegate = self;
    if (IPCClassicOSMode()) _wheel.userInteractionEnabled = NO;
    [self.view addSubview:_viewport];
    [self.view addSubview:_wheel];

    [self applySettings];
    [self rebuildScreens];
    [self refreshFromAudio];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(audioChanged:)
                                                 name:IPCAudioStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(libraryChanged:)
                                                 name:IPCAudioLibraryDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(saveUiContext:)
                                                 name:UIApplicationWillResignActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(saveUiContext:)
                                                 name:UIApplicationWillTerminateNotification
                                               object:nil];

    // The controller's view is attached to a window directly (not through a
    // navigation controller), so do not rely on appearance callbacks having
    // fired before the first frame.
    [self layoutViews];
    if (!_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self
                                                selector:@selector(tick:)
                                                userInfo:nil repeats:YES];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    IPCLibraryLog(@"root: viewWillAppear");
    [super viewWillAppear:animated];
    if ([[UIApplication sharedApplication] respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [[UIApplication sharedApplication] setStatusBarHidden:YES animated:NO];
    if (!_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self
                                                selector:@selector(tick:)
                                                userInfo:nil repeats:YES];
    }
    [self applySettings];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate]; _timer = nil;
}

- (void)stop {
    [_timer invalidate]; _timer = nil;
    [self saveUiContext:nil];
    [_audio savePlaybackState];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)saveUiContext:(NSNotification *)note {
    if (_viewport.coverFlow) {
        NSArray *items = _viewport.coverFlowItems;
        NSInteger idx = _viewport.coverFlowIndex;
        if (idx >= 0 && idx < (NSInteger)[items count]) {
            IPCMediaItem *it = [items objectAtIndex:idx];
            [[NSUserDefaults standardUserDefaults] setObject:
                [NSNumber numberWithUnsignedLongLong:it.persistentID]
                forKey:@"ipc.coverFlowPID"];
        }
    }
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self layoutViews]; }

- (void)layoutViews {
    CGRect b = self.view.bounds;
    IPCLayoutMetrics metrics = [IPCDeviceProfile current].metrics;
    CGFloat vh = metrics.viewportFrame.size.height;
    if (vh < 1.0f) vh = floorf(b.size.height * 0.60f);
    if (vh > b.size.height) vh = b.size.height;
    CGFloat wheelTop = vh - metrics.deckOverlap;
    _viewport.frame = CGRectMake(0, 0, b.size.width, vh);
    _wheel.frame = CGRectMake(0, wheelTop, b.size.width, b.size.height - wheelTop);
    [_viewport setNeedsDisplay];
    [_wheel setNeedsDisplay];
}

- (void)applySettings {
    IPCSettings *s = [IPCSettings shared];
    // iPod Classic input: click wheel only. The upper screen is display-only.
    s.touchScreenEnabled = NO;
    _viewport.userInteractionEnabled = NO;
    _wheel.wheelSize = (NSInteger)s.wheelSize;
    _wheel.sensitivity = (NSInteger)s.wheelSensitivity;
    _wheel.darkTheme = NO;
    _viewport.darkTheme = NO;
    _viewport.splitScreen = s.splitScreenEnabled;
    [[IPCFeedback shared] setEnabled:s.clickSoundEnabled];
    [[IPCFeedback shared] setVibrateEnabled:s.vibrateEnabled];
    [[IPCShellRuntime shared] reloadStandby];
    [_wheel setNeedsDisplay];
    [_viewport setNeedsDisplay];
}

#pragma mark - Screens

- (NSArray *)libraryCoverItems {
    NSArray *covers = [_audio albumArtItems];
    if (![covers count]) covers = _audio.songs;
    return covers ? covers : [NSArray array];
}

- (void)refreshCoverFlowContentsPreservingSelection:(BOOL)preserve {
    unsigned long long pid = 0;
    NSArray *old = _viewport.coverFlowItems;
    NSInteger oldIdx = _viewport.coverFlowIndex;
    if (oldIdx >= 0 && oldIdx < (NSInteger)[old count]) {
        IPCMediaItem *it = [old objectAtIndex:oldIdx];
        pid = it.persistentID;
    }

    NSArray *covers = [self libraryCoverItems];
    NSInteger index = 0;
    if (preserve) {
        if (pid) {
            NSUInteger i;
            for (i = 0; i < [covers count]; i++) {
                IPCMediaItem *it = [covers objectAtIndex:i];
                if (it.persistentID == pid) { index = (NSInteger)i; break; }
            }
        } else if (oldIdx >= 0) {
            index = MIN(oldIdx, (NSInteger)[covers count] - 1);
        }
    } else {
        NSNumber *saved = [[NSUserDefaults standardUserDefaults] objectForKey:@"ipc.coverFlowPID"];
        unsigned long long savedPID = saved ? [saved unsignedLongLongValue] : 0;
        if (savedPID) {
            NSUInteger i;
            for (i = 0; i < [covers count]; i++) {
                IPCMediaItem *it = [covers objectAtIndex:i];
                if (it.persistentID == savedPID) { index = (NSInteger)i; break; }
            }
        }
    }
    if (index < 0) index = 0;
    _viewport.coverFlowBig = ([[IPCSettings shared] coverFlowAppearance] == IPCCoverFlowBig);
    [_viewport setCoverFlowItems:covers index:index];
    [_viewport setNeedsDisplay];
}

- (void)refreshCurrentLibraryScreen {
    IPCMenuScreen *cur = [self currentScreen];
    if (!cur) return;
    NSString *title = cur.title;
    NSInteger sel = cur.selectedIndex;
    IPCMenuScreen *fresh = nil;

    if ([title isEqualToString:@"iPod"]) {
        fresh = [self buildRootScreen];
        [_rootScreen release];
        _rootScreen = [fresh retain];
    } else if ([title isEqualToString:@"Music"]) {
        fresh = [self buildMusicScreen];
    } else if ([title isEqualToString:@"Playlists"]) {
        fresh = [self buildPlaylistsScreen];
    } else if ([title isEqualToString:@"Artists"]) {
        fresh = [self buildArtistsScreen];
    } else if ([title isEqualToString:@"Albums"]) {
        fresh = [self buildAlbumsScreen];
    } else if ([title isEqualToString:@"Songs"] || [title isEqualToString:@"All Songs"]) {
        fresh = [self buildSongsScreen:title items:_audio.songs];
    } else if ([title isEqualToString:@"Settings"]) {
        fresh = [self buildSettingsScreen];
    } else if ([title isEqualToString:@"About"]) {
        fresh = [self buildAboutScreen];
    } else if (cur.rowHeight >= IPC_LIST_ROW_H) {
        IPCMenuRow *first = [cur rowAt:0];
        if (first.style == IPCMenuRowStyleMusicNote) {
            NSUInteger i;
            for (i = 0; i < [_audio.artists count]; i++) {
                NSDictionary *g = [_audio.artists objectAtIndex:i];
                if ([[g objectForKey:@"title"] isEqualToString:title]) {
                    fresh = [self buildArtistAlbumsScreen:title
                                                    items:[g objectForKey:@"items"]];
                    break;
                }
            }
        } else if (first.style == IPCMenuRowStyleAlbum) {
            NSUInteger i;
            for (i = 0; i < [_audio.playlists count]; i++) {
                NSDictionary *g = [_audio.playlists objectAtIndex:i];
                if ([[g objectForKey:@"title"] isEqualToString:title]) {
                    fresh = [self buildPlaylistSongsScreen:title
                                                     items:[g objectForKey:@"items"]];
                    break;
                }
            }
        } else if (first.style == IPCMenuRowStyleSong) {
            // Artist -> All Songs uses the artist's name as the screen title.
            NSUInteger i;
            for (i = 0; i < [_audio.artists count]; i++) {
                NSDictionary *g = [_audio.artists objectAtIndex:i];
                if ([[g objectForKey:@"title"] isEqualToString:title]) {
                    fresh = [self buildSongsScreen:title
                                             items:[g objectForKey:@"items"]];
                    break;
                }
            }
        }
    } else {
        NSUInteger i;
        for (i = 0; i < [_audio.albums count]; i++) {
            NSDictionary *g = [_audio.albums objectAtIndex:i];
            if ([[g objectForKey:@"title"] isEqualToString:title]) {
                fresh = [self buildAlbumSongsScreen:title
                                              items:[g objectForKey:@"items"]];
                break;
            }
        }
    }

    if (!fresh) return;
    NSInteger n = (NSInteger)[fresh count];
    if (n > 0) fresh.selectedIndex = (NSInteger)IPCClamp(sel, 0, n - 1);
    if ([_screens count]) [_screens removeLastObject];
    [_screens addObject:fresh];
    [_viewport setScreen:fresh resetScroll:NO];
    [_viewport setPreviewArtItems:[self libraryCoverItems]];
    [self refreshPreview];
}

- (void)rebuildScreens {
    [_rootScreen release];
    _rootScreen = [[self buildRootScreen] retain];
    [_screens removeAllObjects];
    [_screens addObject:_rootScreen];
    [self setCoverFlowActive:NO];
    _viewport.nowPlaying = NO;
    [_viewport setScreen:_rootScreen resetScroll:YES];
    [_viewport setPreviewArtItems:[self libraryCoverItems]];
    [self refreshPreview];
}

- (IPCMenuScreen *)buildRootScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"iPod"];
    IPCMenuRow *r;
    r = [IPCMenuRow row:@"Music" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildMusicScreen]; [s add:r];
    r = [IPCMenuRow row:@"Settings" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildSettingsScreen]; [s add:r];
    [s add:[IPCMenuRow row:@"Shuffle Songs" action:IPCMenuActionShuffleAll]];
    [s add:[IPCMenuRow row:@"Now Playing" action:IPCMenuActionNowPlaying]];
    return s;
}

- (IPCMenuScreen *)buildMusicScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Music"];
    IPCMenuRow *r;
    [s add:[IPCMenuRow row:@"Cover Flow" action:IPCMenuActionCoverFlow]];
    r = [IPCMenuRow row:@"Playlists" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildPlaylistsScreen];
    [s add:r];
    r = [IPCMenuRow row:@"Artists" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildArtistsScreen];
    [s add:r];
    r = [IPCMenuRow row:@"Albums" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildAlbumsScreen];
    [s add:r];
    r = [IPCMenuRow row:@"Songs" action:IPCMenuActionPush];
    r.chevron = YES; r.nextScreen = [self buildSongsScreen:@"Songs" items:_audio.songs];
    [s add:r];
    return s;
}

- (IPCMenuScreen *)buildSongsScreen:(NSString *)title items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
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
        IPCMediaItem *it = [items objectAtIndex:i];
        IPCMenuRow *r = [IPCMenuRow row:[it displayTitle] subtitle:[it displayArtist]
                                 action:IPCMenuActionPlayItem chevron:NO];
        r.payload = it;
        r.style = IPCMenuRowStyleSong;
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildPlaylistsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Playlists"];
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
        NSDictionary *g = [groups objectAtIndex:i];
        NSArray *items = [g objectForKey:@"items"];
        NSString *name = [g objectForKey:@"title"];
        IPCMenuRow *r = [IPCMenuRow row:name
                                subtitle:IPCSongCountString((NSInteger)[items count])
                                  action:IPCMenuActionPush chevron:YES];
        r.payload = items;
        r.style = IPCMenuRowStylePlaylist;
        r.nextScreen = [self buildPlaylistSongsScreen:name items:items];
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildPlaylistSongsScreen:(NSString *)title items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;
    if (![items count]) {
        [s add:[IPCMenuRow row:@"No Songs" action:IPCMenuActionNone]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        IPCMediaItem *it = [items objectAtIndex:i];
        IPCMenuRow *r = [IPCMenuRow row:[it displayTitle]
                                subtitle:[it displayArtist]
                                  action:IPCMenuActionPlayItem chevron:NO];
        r.payload = it;
        r.style = IPCMenuRowStyleAlbum; // 44 px artwork tile + title/artist
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildArtistsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Artists"];
    s.fullWidth = YES;
    s.rowHeight = IPC_ROW_H;
    s.showsSeparators = NO;

    IPCMenuRow *all = [IPCMenuRow row:@"All Albums" action:IPCMenuActionPush chevron:YES];
    all.nextScreen = [self buildAlbumsScreen];
    all.style = IPCMenuRowStyleMenu;
    [s add:all];

    NSArray *groups = _audio.artists ? _audio.artists : [NSArray array];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *g = [groups objectAtIndex:i];
        NSArray *items = [g objectForKey:@"items"];
        NSString *name = [g objectForKey:@"title"];
        IPCMenuRow *r = [IPCMenuRow row:name action:IPCMenuActionPush chevron:YES];
        r.payload = items;
        r.style = IPCMenuRowStyleMenu;
        r.nextScreen = [self buildArtistAlbumsScreen:name items:items];
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildArtistAlbumsScreen:(NSString *)artist items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:artist];
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    IPCMenuRow *all = [IPCMenuRow row:@"All Songs"
                             subtitle:IPCSongCountString((NSInteger)[items count])
                               action:IPCMenuActionPush chevron:YES];
    all.style = IPCMenuRowStyleMusicNote;
    all.nextScreen = [self buildSongsScreen:artist items:items];
    [s add:all];

    NSArray *groups = [IPCMediaLibrary group:items by:@"album"];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *g = [groups objectAtIndex:i];
        NSArray *albumItems = [g objectForKey:@"items"];
        NSString *album = [g objectForKey:@"title"];
        IPCMenuRow *r = [IPCMenuRow row:album
                                subtitle:IPCSongCountString((NSInteger)[albumItems count])
                                  action:IPCMenuActionPush chevron:YES];
        r.payload = albumItems;
        r.style = IPCMenuRowStyleAlbum;
        r.nextScreen = [self buildAlbumSongsScreen:album items:albumItems];
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildAlbumsScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Albums"];
    s.fullWidth = YES;
    s.rowHeight = IPC_LIST_ROW_H;
    s.showsSeparators = YES;

    IPCMenuRow *all = [IPCMenuRow row:@"All Songs"
                             subtitle:IPCSongCountString((NSInteger)[[_audio songs] count])
                               action:IPCMenuActionPush chevron:YES];
    all.style = IPCMenuRowStyleMusicNote;
    all.nextScreen = [self buildSongsScreen:@"All Songs" items:_audio.songs];
    [s add:all];

    NSArray *groups = _audio.albums ? _audio.albums : [NSArray array];
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *g = [groups objectAtIndex:i];
        NSArray *items = [g objectForKey:@"items"];
        NSString *album = [g objectForKey:@"title"];
        IPCMediaItem *first = [items count] ? [items objectAtIndex:0] : nil;
        NSString *subtitle = [first.albumArtist length]
            ? first.albumArtist : (first ? [first displayArtist] : @"");
        IPCMenuRow *r = [IPCMenuRow row:album
                                subtitle:subtitle
                                  action:IPCMenuActionPush chevron:YES];
        r.payload = items;
        r.style = IPCMenuRowStyleAlbum;
        r.nextScreen = [self buildAlbumSongsScreen:album items:items];
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildAlbumSongsScreen:(NSString *)title items:(NSArray *)items {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.fullWidth = YES;
    s.rowHeight = IPC_ROW_H;
    s.showsSeparators = NO;
    if (![items count]) {
        [s add:[IPCMenuRow row:@"No Songs" action:IPCMenuActionNone]];
        return s;
    }
    NSUInteger i;
    for (i = 0; i < [items count]; i++) {
        IPCMediaItem *it = [items objectAtIndex:i];
        IPCMenuRow *r = [IPCMenuRow row:[it displayTitle]
                                  action:IPCMenuActionPlayItem chevron:NO];
        r.payload = it;
        r.style = IPCMenuRowStyleSongCompact;
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildGroupsScreen:(NSString *)title groups:(NSArray *)groups {
    IPCMenuScreen *s = [IPCMenuScreen screen:title];
    s.fullWidth = YES;
    if (![groups count]) { [s add:[IPCMenuRow row:@"No Music" subtitle:@"Sync with iTunes" action:IPCMenuActionNone chevron:NO]]; return s; }
    NSUInteger i;
    for (i = 0; i < [groups count]; i++) {
        NSDictionary *g = [groups objectAtIndex:i];
        NSArray *items = [g objectForKey:@"items"];
        IPCMenuRow *r = [IPCMenuRow row:[g objectForKey:@"title"]
                                subtitle:[NSString stringWithFormat:@"%d Songs", (int)[items count]]
                                 action:IPCMenuActionPush chevron:YES];
        r.payload = items;
        [s add:r];
    }
    return s;
}

- (IPCMenuScreen *)buildSettingsScreen {
    IPCSettings *st = [IPCSettings shared];
    BOOL shell = [[IPCShellRuntime shared] isShellMode];
    BOOL stage2Installed = [[NSFileManager defaultManager]
        fileExistsAtPath:@"/Library/ClassicTouch/SpringBoard-shell.plist"];
    BOOL stockAvailable = [[NSFileManager defaultManager]
        fileExistsAtPath:@"/System/Library/CoreServices/SpringBoard.app/SpringBoard"];
    IPCMenuScreen *s = [IPCMenuScreen screen:@"Settings"];
    s.fullWidth = YES;
    IPCMenuRow *r;
    r = [IPCMenuRow row:@"About" action:IPCMenuActionAbout]; r.chevron = YES; [s add:r];
    r = [IPCMenuRow row:@"Cover Flow" subtitle:[st coverFlowTitle] action:IPCMenuActionCycleCoverFlow chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Size" subtitle:[st wheelSizeTitle] action:IPCMenuActionWheelSize chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Sensitivity" subtitle:[st wheelSensitivityTitle] action:IPCMenuActionWheelSensitivity chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Click Wheel Sound" subtitle:(st.clickSoundEnabled ? @"On" : @"Off") action:IPCMenuActionToggleClick chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Vibrate" subtitle:(st.vibrateEnabled ? @"On" : @"Off") action:IPCMenuActionToggleVibrate chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Split Screen Mode" subtitle:(st.splitScreenEnabled ? @"On" : @"Off") action:IPCMenuActionToggleSplit chevron:YES]; [s add:r];
    if (shell) {
        r = [IPCMenuRow row:@"Standby" subtitle:[st standbyTitle] action:IPCMenuActionCycleStandby chevron:YES];
        [s add:r];
    }
    r = [IPCMenuRow row:@"Rescan Library" action:IPCMenuActionRescan chevron:YES]; [s add:r];
    r = [IPCMenuRow row:@"Reset Settings" action:IPCMenuActionResetSettings chevron:YES]; [s add:r];

    if (shell) {
        r = [IPCMenuRow row:@"Restart ClassicOS" action:IPCMenuActionRestartClassicOS chevron:YES];
        [s add:r];
        if (stockAvailable) {
            r = [IPCMenuRow row:@"Exit to Stock iOS" action:IPCMenuActionExitToStock chevron:YES];
            [s add:r];
        }
        r = [IPCMenuRow row:@"Restart Device" action:IPCMenuActionRebootDevice chevron:YES];
        [s add:r];
        r = [IPCMenuRow row:@"Power Off" action:IPCMenuActionPowerOffDevice chevron:YES];
        [s add:r];
    } else {
        r = [IPCMenuRow row:@"Exit to SpringBoard" action:IPCMenuActionExit chevron:YES];
        [s add:r];
        if (stage2Installed) {
            r = [IPCMenuRow row:@"Return to ClassicOS" action:IPCMenuActionReturnToClassicOS chevron:YES];
            [s add:r];
        }
    }
    return s;
}

- (IPCMenuScreen *)buildAboutScreen {
    IPCMenuScreen *s = [IPCMenuScreen screen:@"About"];
    s.fullWidth = YES;
    [s add:[IPCMenuRow row:@"ClassicTouch" subtitle:@"iPod Classic UI v1" action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Target" subtitle:@"iPhone OS 3.1.3 / armv6" action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Audio" subtitle:[_audio engineName] action:IPCMenuActionNone chevron:NO]];
    [s add:[IPCMenuRow row:@"Songs" subtitle:[NSString stringWithFormat:@"%d", (int)[[_audio songs] count]] action:IPCMenuActionNone chevron:NO]];
    return s;
}

#pragma mark - Navigation / actions

- (void)pushScreen:(IPCMenuScreen *)screen {
    if (!screen) return;
    [_screens addObject:screen];
    [self setCoverFlowActive:NO];
    _viewport.nowPlaying = NO;
    [_viewport transitionToScreen:screen resetScroll:YES direction:1];
    [self refreshPreview];
}

- (void)popScreen {
    if ([_screens count] > 1) {
        [_screens removeLastObject];
        [self setCoverFlowActive:NO];
        _viewport.nowPlaying = NO;
        [_viewport transitionToScreen:[_screens lastObject] resetScroll:NO direction:-1];
        [self refreshPreview];
    }
}

- (void)activateRow:(IPCMenuRow *)row {
    if (!row) return;
    IPCSettings *st = [IPCSettings shared];
    switch (row.action) {
        case IPCMenuActionPush:
            if (row.nextScreen) [self pushScreen:row.nextScreen];
            else if ([row.payload isKindOfClass:[NSDictionary class]]) {
                NSDictionary *g = row.payload;
                [self pushScreen:[self buildGroupsScreen:[g objectForKey:@"title"]
                                                  groups:[g objectForKey:@"groups"]]];
            } else if ([row.payload isKindOfClass:[NSArray class]]) {
                [self pushScreen:[self buildSongsScreen:row.title items:row.payload]];
            }
            break;
        case IPCMenuActionPlayItem: {
            NSMutableArray *items = [NSMutableArray array];
            IPCMenuScreen *s = [self currentScreen];
            NSUInteger i;
            for (i = 0; i < [s count]; i++) {
                IPCMenuRow *rr = [s rowAt:i];
                if (rr.action == IPCMenuActionPlayItem && rr.payload) [items addObject:rr.payload];
            }
            [_audio playItem:row.payload inList:items];
            _wheel.continuous = NO;
            [_viewport showNowPlayingAnimated:YES];
            break;
        }
        case IPCMenuActionPlaySongs: [_audio playSongs:row.payload startIndex:0]; break;
        case IPCMenuActionShuffleAll: [_audio shuffleAll]; break;
        case IPCMenuActionNowPlaying:
            _wheel.continuous = NO;
            [_viewport showNowPlayingAnimated:YES];
            break;
        case IPCMenuActionCoverFlow: [self openCoverFlow]; break;
        case IPCMenuActionRescan: [_audio reloadLibrary]; [self rebuildScreens]; break;
        case IPCMenuActionAbout: [self pushScreen:[self buildAboutScreen]]; break;
        case IPCMenuActionWheelSize:
            [st cycleWheelSize]; [self applySettings];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionWheelSensitivity:
            [st cycleWheelSensitivity]; [self applySettings];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionToggleVibrate:
            st.vibrateEnabled = !st.vibrateEnabled; [st save]; [self applySettings];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionToggleClick:
            st.clickSoundEnabled = !st.clickSoundEnabled; [st save]; [self applySettings];
            if (st.clickSoundEnabled) [[IPCFeedback shared] playButtonDown];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionToggleSplit:
            st.splitScreenEnabled = !st.splitScreenEnabled; [st save];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionCycleCoverFlow:
            [st cycleCoverFlow]; [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionResetSettings:
            [st resetSettings]; [self applySettings];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionTogglePlay: [_audio togglePlayPause]; break;
        case IPCMenuActionNext: [_audio next]; break;
        case IPCMenuActionPrevious: [_audio previous]; break;
        case IPCMenuActionCycleStandby:
            [st cycleStandby];
            [[IPCShellRuntime shared] reloadStandby];
            [self replaceCurrentScreen:[self buildSettingsScreen]]; break;
        case IPCMenuActionRestartClassicOS: [self requestRestartClassicOS]; break;
        case IPCMenuActionExitToStock: [self requestExitToStock]; break;
        case IPCMenuActionRebootDevice: [self requestRebootDevice]; break;
        case IPCMenuActionPowerOffDevice: [self requestPowerOffDevice]; break;
        case IPCMenuActionReturnToClassicOS: [self requestReturnToClassicOS]; break;
        case IPCMenuActionExit: [self requestExit]; break;
        default: break;
    }
    [self refreshFromAudio];
    [self refreshPreview];
    [_viewport setNeedsDisplay];
    [[_viewport layer] displayIfNeeded];
    [CATransaction flush];
}

- (void)replaceCurrentScreen:(IPCMenuScreen *)screen {
    if (!screen) return;
    NSInteger sel = [[self currentScreen] selectedIndex];
    if ([_screens count]) [_screens removeLastObject];
    [_screens addObject:screen];
    screen.selectedIndex = sel;
    [_viewport setScreen:screen resetScroll:NO];
}

- (void)setCoverFlowActive:(BOOL)active {
    _viewport.coverFlow = active;
    _wheel.continuous = active;
    _cfArcAccum = 0.0f;
    _cfLastStepTime = 0.0;
}

- (void)openCoverFlow {
    _viewport.coverFlowBig = ([[IPCSettings shared] coverFlowAppearance] == IPCCoverFlowBig);
    [self refreshCoverFlowContentsPreservingSelection:NO];
    [self setCoverFlowActive:YES];
    _viewport.nowPlaying = NO;
    if (![_viewport.coverFlowItems count])
        [_viewport setCoverFlowPlaceholder:@"Loading Music..."];
    [_viewport setNeedsDisplay];
}

- (void)requestExit { if (_exitDelegate) [_exitDelegate classicRootDidRequestExit:self]; else if (_standalone) exit(0); }

- (void)requestRestartClassicOS {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestRestart:)])
        [_exitDelegate classicRootDidRequestRestart:self];
    else if (_standalone) exit(0);
}

- (void)requestExitToStock {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestExitToStock:)])
        [_exitDelegate classicRootDidRequestExitToStock:self];
    else
        [self requestExit];
}

- (void)requestRebootDevice {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestReboot:)])
        [_exitDelegate classicRootDidRequestReboot:self];
}

- (void)requestPowerOffDevice {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestPowerOff:)])
        [_exitDelegate classicRootDidRequestPowerOff:self];
}

- (void)requestReturnToClassicOS {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestReturnToClassicOS:)])
        [_exitDelegate classicRootDidRequestReturnToClassicOS:self];
}

#pragma mark - Audio / UI

- (void)audioChanged:(NSNotification *)n { [self refreshFromAudio]; }

- (void)hidTouchMoved:(NSNotification *)n {
    NSDictionary *d = [n userInfo];
    float x = [[d objectForKey:@"x"] floatValue];
    float y = [[d objectForKey:@"y"] floatValue];
    int phase = [[d objectForKey:@"phase"] intValue];
    CGPoint p = CGPointMake(x, y);

    // Any touch wakes a blanked/dimmed screen. The waking touch is swallowed
    // so the user does not accidentally press a wheel zone.
    if ([[IPCShellRuntime shared] noteUserActivity]) return;

    if (phase == 0) {
        _hidDownPoint = p;
        _hidHadMove = NO;
        _hidScrollLast = p;
        // Only a touch that starts on the wheel can tap/scroll. A touch that
        // starts on the centre button may tap Select but must not rotate.
        IPCWheelZone downZone = [_wheel zoneForHIDPoint:p];
        _hidScrollValid = (downZone != IPCWheelZoneNone);
        _hidScrollRing = (downZone != IPCWheelZoneNone &&
                          downZone != IPCWheelZoneSelect);
        _hidScrollAccum = 0.0f;
        _hidDragMarked = NO;
        [_wheel showHIDPressAtPoint:p];
        return;
    }
    if (phase == 1) {
        if (_hidScrollValid && !_hidHadMove) [_wheel tapHIDAtPoint:p];
        else [_wheel clearHIDPress];
        _hidScrollValid = NO;
        _hidScrollRing = NO;
        _hidScrollAccum = 0.0f;
        return;
    }
    if (phase != 6 || !_hidScrollRing || !_wheel) return;

    CGRect wr = [_wheel wheelRect];
    CGPoint center = [_wheel convertPoint:
        CGPointMake(CGRectGetMidX(wr), CGRectGetMidY(wr)) toView:nil];
    float wheelRadius = wr.size.width * 0.5f;

    // The centre button is not a scroll surface. Once a ring drag has started,
    // drifting slightly outside the ring keeps scrolling instead of sticking.
    IPCWheelZone zone = [_wheel zoneForHIDPoint:p];
    if (zone == IPCWheelZoneSelect) {
        _hidScrollLast = p;
        return;
    }

    // Any ring movement beyond a tap slop is a drag, even if it does not
    // cross a detent. Without this the release is treated as a cardinal tap.
    if (!_hidHadMove && hypotf(p.x - _hidDownPoint.x, p.y - _hidDownPoint.y) > 12.0f)
        _hidHadMove = YES;
    if (!_hidDragMarked) {
        _hidDragMarked = YES;
        [_wheel clearHIDPress];
    }

    float a1 = atan2f(_hidScrollLast.y - center.y, _hidScrollLast.x - center.x);
    float a2 = atan2f(p.y - center.y, p.x - center.x);
    float delta = a2 - a1;
    if (delta > (float)M_PI) delta -= 2.0f * (float)M_PI;
    if (delta < -(float)M_PI) delta += 2.0f * (float)M_PI;
    _hidScrollLast = p;

    // Normalise by the radius the finger is tracing. Without this the same
    // movement is fast near the centre and slow near the rim, which users feel
    // as "sometimes it goes too much, sometimes not". Mid-ring = 0.68 * R.
    float ref = wheelRadius * 0.68f;
    if (ref < 1.0f) ref = 1.0f;
    float radius = hypotf(p.x - center.x, p.y - center.y);
    float norm = radius / ref;
    if (norm < 0.75f) norm = 0.75f;
    if (norm > 1.25f) norm = 1.25f;
    _hidScrollAccum += delta * norm;

    // Detent size follows the on-device Click Wheel Sensitivity setting. With
    // radius normalisation this is roughly 26-43 px of finger travel per row.
    float kDetent;
    switch (_wheel.sensitivity) {
        case IPCWheelSensitivityVeryLow: kDetent = 0.72f; break;
        case IPCWheelSensitivityLow:     kDetent = 0.64f; break;
        case IPCWheelSensitivityHigh:    kDetent = 0.48f; break;
        default:                         kDetent = 0.56f; break;
    }
    while (_hidScrollAccum >= kDetent) {
        _hidHadMove = YES;
        [self wheelDidRotateForward:_wheel];
        _hidScrollAccum -= kDetent;
    }
    while (_hidScrollAccum <= -kDetent) {
        _hidHadMove = YES;
        [self wheelDidRotateBackward:_wheel];
        _hidScrollAccum += kDetent;
    }
}

- (void)libraryChanged:(NSNotification *)n {
    // The library often finishes loading after the first screen was built.
    // Refresh in place instead of returning early or resetting navigation.
    if (_viewport.coverFlow) {
        [self refreshCoverFlowContentsPreservingSelection:YES];
        [_viewport setPreviewArtItems:[self libraryCoverItems]];
        return;
    }
    if (_viewport.nowPlaying) {
        [self refreshFromAudio];
        return;
    }
    [self refreshCurrentLibraryScreen];
}

- (void)tick:(NSTimer *)t {
    _batteryTick++;
    if (_batteryTick % 10 == 0) {
        [_viewport refreshBattery];
        [_audio savePlaybackState];
    }
    [self refreshFromAudio];
}

- (void)refreshFromAudio {
    IPCMediaItem *it = [_audio currentItem];
    _viewport.item = it;
    _viewport.playing = [_audio isPlaying];
    _viewport.currentTime = [_audio currentTime];
    _viewport.duration = [_audio duration];
    _viewport.queueIndex = [_audio queueIndex];
    _viewport.queueCount = [_audio queueCount];
    _viewport.songCount = (NSInteger)[[_audio songs] count];
    // One shared, high-quality cache entry keeps the menu preview and the
    // 150 pt Now Playing art sharp without a second decode.
    [_viewport updateNowPlayingWithItem:it
                               playing:[_audio isPlaying]
                           currentTime:[_audio currentTime]
                              duration:[_audio duration]
                            queueIndex:[_audio queueIndex]
                             queueCount:[_audio queueCount]];
    // When Now Playing is open its persistent layers update themselves; do not
    // re-rasterize the whole Classic canvas every 0.5 s.
    if (!_viewport.nowPlaying) [_viewport setNeedsDisplay];
}

- (void)refreshPreview {
    if (_viewport.coverFlow || _viewport.nowPlaying) return;
    IPCMenuScreen *s = [self currentScreen];
    if (!s) return;
    IPCMenuRow *row = [s rowAt:s.selectedIndex];
    if ([s.title isEqualToString:@"Settings"] || [s.title isEqualToString:@"About"]) {
        _viewport.previewType = IPCCPreviewSettings;
    } else if (row && row.action == IPCMenuActionShuffleAll) {
        _viewport.previewType = IPCCPreviewShuffle;
    } else if (row && row.action == IPCMenuActionNowPlaying) {
        _viewport.previewType = IPCCPreviewNowPlaying;
    } else {
        _viewport.previewType = IPCCPreviewAlbumArt;
    }
    [_viewport setNeedsDisplay];
}

#pragma mark - IPCWheelControlDelegate

- (void)wheelDidRotateForward:(IPCWheelControlView *)wheel {
    if (IPCHIDTraceEnabled()) IPCLibraryLog(@"root: rotate forward");
    if (_viewport.nowPlaying) { [_viewport nowPlayingWheelStep:1]; return; }
    if ([_viewport coverFlowAlbumVisible]) {
        IPCMediaItem *before = [_viewport coverFlowAlbumSelectedItem];
        [_viewport moveCoverFlowAlbumSelectionBy:1];
        if (before == [_viewport coverFlowAlbumSelectedItem])
            [[IPCFeedback shared] playBoundaryBump];
        return;
    }
    if (_viewport.coverFlow) { [_viewport stepCoverFlowBy:1 fast:NO]; return; }
    [_viewport moveSelectionBy:1];
    [self refreshPreview];
}

- (void)wheelDidRotateBackward:(IPCWheelControlView *)wheel {
    if (IPCHIDTraceEnabled()) IPCLibraryLog(@"root: rotate backward");
    if (_viewport.nowPlaying) { [_viewport nowPlayingWheelStep:-1]; return; }
    if ([_viewport coverFlowAlbumVisible]) {
        IPCMediaItem *before = [_viewport coverFlowAlbumSelectedItem];
        [_viewport moveCoverFlowAlbumSelectionBy:-1];
        if (before == [_viewport coverFlowAlbumSelectedItem])
            [[IPCFeedback shared] playBoundaryBump];
        return;
    }
    if (_viewport.coverFlow) { [_viewport stepCoverFlowBy:-1 fast:NO]; return; }
    [_viewport moveSelectionBy:-1];
    [self refreshPreview];
}

- (void)coverFlowSelectionChanged {
    NSArray *items = _viewport.coverFlowItems;
    NSInteger idx = _viewport.coverFlowIndex;
    if (idx >= 0 && idx < (NSInteger)[items count]) {
        IPCMediaItem *it = [items objectAtIndex:idx];
        [[NSUserDefaults standardUserDefaults] setObject:
            [NSNumber numberWithUnsignedLongLong:it.persistentID]
            forKey:@"ipc.coverFlowPID"];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
    [_viewport setNeedsDisplay];
}

- (void)wheelDidRotateByFraction:(CGFloat)fraction {
    if (_viewport.nowPlaying || !_viewport.coverFlow ||
        [_viewport coverFlowAlbumVisible]) return;
    if (fabsf(fraction) < 3.5f) return;

    if ((_cfArcAccum > 0.0f && fraction < 0.0f) ||
        (_cfArcAccum < 0.0f && fraction > 0.0f)) {
        _cfArcAccum = 0.0f;
    }
    _cfArcAccum += fraction;

    BOOL fast = (fabsf(fraction) > 55.0f);
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    if (!fast && (now - _cfLastStepTime) < 0.095) return;

    CGFloat stepArc = 32.0f;
    NSInteger steps = (NSInteger)(_cfArcAccum / stepArc);
    if (steps > 2) steps = 2;
    if (steps < -2) steps = -2;
    if (steps == 0) return;
    _cfArcAccum -= (CGFloat)steps * stepArc;
    _cfLastStepTime = now;
    [_viewport stepCoverFlowBy:steps fast:fast];
}

- (void)wheelDidEndRotation {
    _cfArcAccum = 0.0f;
    _cfLastStepTime = 0.0;
}

- (void)wheelDidTapMenu:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) {
        [_viewport hideNowPlayingAnimated:YES];
        _wheel.continuous = ([_viewport coverFlowAlbumVisible] ? NO : _viewport.coverFlow);
        [self refreshPreview];
        return;
    }
    if ([_viewport coverFlowAlbumVisible]) {
        [_viewport closeCoverFlowAlbum];
        _wheel.continuous = YES;   // still inside Cover Flow
        return;
    }
    if (_viewport.coverFlow) { [self setCoverFlowActive:NO]; [self refreshPreview]; return; }
    if ([_screens count] > 1) { [self popScreen]; return; }
    // At the root, MENU does nothing. Exit is in Settings.
}

- (void)wheelDidLongPressMenu:(IPCWheelControlView *)wheel {
    [self setCoverFlowActive:NO];
    _viewport.nowPlaying = NO;
    while ([_screens count] > 1) [_screens removeLastObject];
    [_viewport setScreen:_rootScreen resetScroll:NO];
    [self refreshPreview];
}

// Physical Home button on the iPod touch. The SpringBoard host calls these so
// the button behaves like MENU without showing the stock home screen.
- (void)handleHardwareMenuButton {
    if ([[IPCShellRuntime shared] noteUserActivity]) return;
    [self wheelDidTapMenu:nil];
}

- (void)handleHardwareMenuLongPress {
    if ([[IPCShellRuntime shared] noteUserActivity]) return;
    [self wheelDidLongPressMenu:nil];
}

- (void)wheelDidTapSelect:(IPCWheelControlView *)wheel {
    if (IPCHIDDebugEnabled()) IPCLibraryLog(@"root: tap select");
    if (_viewport.nowPlaying) { [_viewport nowPlayingSelect]; return; }
    if ([_viewport coverFlowAlbumVisible]) {
        [self playCoverFlowAlbumSelection];
        return;
    }
    if (_viewport.coverFlow) {
        [self openAlbumFromCoverFlow];
        return;
    }
    IPCMenuScreen *s = [self currentScreen];
    if (s) [self activateRow:[s rowAt:s.selectedIndex]];
}

- (void)playCoverFlowAlbumSelection {
    IPCMediaItem *it = [_viewport coverFlowAlbumSelectedItem];
    NSArray *items = [_viewport coverFlowAlbumItems];
    if (!it) return;
    if ([items count]) [_audio playItem:it inList:items];
    else [_audio playSongs:[NSArray arrayWithObject:it] startIndex:0];
    _wheel.continuous = NO;
    [_viewport showNowPlayingAnimated:YES];
}

- (void)openAlbumFromCoverFlow {
    NSArray *items = _viewport.coverFlowItems;
    NSInteger idx = _viewport.coverFlowIndex;
    if (idx < 0 || idx >= (NSInteger)[items count]) return;
    IPCMediaItem *it = [items objectAtIndex:idx];
    NSMutableArray *albumSongs = [NSMutableArray array];
    NSUInteger i;
    for (i = 0; i < [[_audio songs] count]; i++) {
        IPCMediaItem *s = [[_audio songs] objectAtIndex:i];
        if (it.album && [s.album isEqualToString:it.album])
            [albumSongs addObject:s];
    }
    if ([albumSongs count]) {
        [_viewport openCoverFlowAlbum:it items:albumSongs];
        // The panel is list-navigated; stop the cover-flow continuous stream
        // so wheel ticks move the album rows, not the covers behind it.
        _wheel.continuous = NO;
    } else {
        [_audio playSongs:[NSArray arrayWithObject:it] startIndex:0];
        _wheel.continuous = NO;
        [_viewport showNowPlayingAnimated:YES];
    }
}

- (void)wheelDidLongPressSelect:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) [_viewport nowPlayingSelectLongPress];
}

- (void)wheelDidLongPressPrevious:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) [_viewport nowPlayingPrevNextLongPressStart:-1];
}

- (void)wheelDidLongPressNext:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) [_viewport nowPlayingPrevNextLongPressStart:1];
}

- (void)wheelDidEndLongPress:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) [_viewport nowPlayingPrevNextLongPressEnd];
}

- (void)wheelDidTapPlayPause:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) { [_viewport nowPlayingPlayPause]; return; }
    [_audio togglePlayPause];
}
- (void)wheelDidTapPrevious:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) { [_viewport nowPlayingPrevNext:-1]; return; }
    if ([_viewport coverFlowAlbumVisible]) {
        IPCMediaItem *before = [_viewport coverFlowAlbumSelectedItem];
        [_viewport moveCoverFlowAlbumSelectionBy:-1];
        if (before == [_viewport coverFlowAlbumSelectedItem])
            [[IPCFeedback shared] playBoundaryBump];
        return;
    }
    if (_viewport.coverFlow) {
        NSInteger old = _viewport.coverFlowIndex;
        [_viewport moveSelectionBy:-1];
        if (_viewport.coverFlowIndex == old) [[IPCFeedback shared] playBoundaryBump];
        [self coverFlowSelectionChanged];
        return;
    }
    [_audio previous];
}
- (void)wheelDidTapNext:(IPCWheelControlView *)wheel {
    if (_viewport.nowPlaying) { [_viewport nowPlayingPrevNext:1]; return; }
    if ([_viewport coverFlowAlbumVisible]) {
        IPCMediaItem *before = [_viewport coverFlowAlbumSelectedItem];
        [_viewport moveCoverFlowAlbumSelectionBy:1];
        if (before == [_viewport coverFlowAlbumSelectedItem])
            [[IPCFeedback shared] playBoundaryBump];
        return;
    }
    if (_viewport.coverFlow) {
        NSInteger old = _viewport.coverFlowIndex;
        [_viewport moveSelectionBy:1];
        if (_viewport.coverFlowIndex == old) [[IPCFeedback shared] playBoundaryBump];
        [self coverFlowSelectionChanged];
        return;
    }
    [_audio next];
}

- (void)classicView:(id)view tappedAtPoint:(CGPoint)p {
    // Hidden recovery path: three quick taps in the top-left 32x32 of the
    // screen remove the overlay even if a menu is wedged.
    if (p.x < 32.0f && p.y < 32.0f) {
        static NSTimeInterval lastTap = 0;
        static NSInteger cornerTaps = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - lastTap < 1.0) cornerTaps++;
        else cornerTaps = 1;
        lastTap = now;
        if (cornerTaps >= 3) { cornerTaps = 0; [self requestExit]; }
        return;
    }

    if (![[IPCSettings shared] touchScreenEnabled]) return;
    if (_viewport.nowPlaying) {
        [_viewport nowPlayingSelect];
        return;
    }
    if ([_viewport coverFlowAlbumVisible]) {
        if ([_viewport selectCoverFlowAlbumRowAtPoint:p]) [self playCoverFlowAlbumSelection];
        return;
    }
    if (_viewport.coverFlow) {
        [self wheelDidTapSelect:_wheel];
        return;
    }
    NSInteger row = [_viewport rowAtViewPoint:p];
    if (row >= 0) {
        [_viewport setSelection:row];
        IPCMenuScreen *s = [self currentScreen];
        if (s) [self activateRow:[s rowAt:row]];
    }
}

@end
