#import "IPCClassicRootViewController.h"
#import "IPCClassicView.h"
#import "IPCClassicTheme.h"
#import "IPCWheelControlView.h"
#import "IPCWheelInputController.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>
#import "IPCFeedback.h"
#import "IPCSettings.h"
#import "IPCMenuModels.h"
#import "IPCAudioController.h"
#import "IPCCommon.h"
#import "IPCDeviceProfile.h"
#import "IPCShellHost.h"
#import "IPCMenuBuilder.h"
#import "IPCBrightnessView.h"
#import "IPCStandbyController.h"



@implementation IPCClassicRootViewController

@synthesize exitDelegate = _exitDelegate, standalone = _standalone;

- (id)initWithExitDelegate:(id<IPCClassicRootDelegate>)delegate {
    self = [super init];
    if (self) {
        _exitDelegate = delegate;
        _audio = [IPCAudioController shared];
        _menuBuilder = [[IPCMenuBuilder alloc] initWithAudio:_audio];
        _screens = [[NSMutableArray alloc] init];
        [[IPCSettings shared] load];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_timer invalidate];
    [_rootScreen release];
    [_menuBuilder release];
    [_screens release];
    [_viewport release];
    [_brightnessView release];
    [_wheelInput stop];
    [_wheelInput release];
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
    [super viewDidLoad];

    _viewport = [[IPCClassicView alloc] initWithFrame:CGRectZero];
    _viewport.userInteractionEnabled = NO;
    _viewport.tapDelegate = self;
    _wheel = [[IPCWheelControlView alloc] initWithFrame:CGRectZero];
    _wheel.delegate = self;
    if (IPCShellMode()) _wheel.userInteractionEnabled = NO;
    _wheelInput = [[IPCWheelInputController alloc] initWithWheel:_wheel delegate:self];
    _wheelInput.enabled = [[IPCShellRuntime shared] isShellMode];
    [self.view addSubview:_viewport];
    [self.view addSubview:_wheel];

    _brightnessView = [[IPCBrightnessView alloc] initWithFrame:CGRectZero];
    _brightnessView.hidden = YES;
    [_viewport addSubview:_brightnessView];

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
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(batteryChanged:)
                                                 name:UIDeviceBatteryStateDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(batteryChanged:)
                                                 name:UIDeviceBatteryLevelDidChangeNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(standbyBlanked:)
                                                 name:IPCStandbyDidBlankNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(standbyWoke:)
                                                 name:IPCStandbyDidWakeNotification
                                               object:nil];

    // The controller's view is attached to a window directly (not through a
    // navigation controller), so do not rely on appearance callbacks having
    // fired before the first frame.
    [self layoutViews];
    [self startTickTimer];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if ([[UIApplication sharedApplication] respondsToSelector:@selector(setStatusBarHidden:animated:)])
        [[UIApplication sharedApplication] setStatusBarHidden:YES animated:NO];
    [self startTickTimer];
    [self applySettings];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_timer invalidate]; _timer = nil;
}

- (void)startTickTimer {
    if (_timer) return;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self
                                            selector:@selector(tick:)
                                            userInfo:nil repeats:YES];
}

- (void)standbyBlanked:(NSNotification *)note {
    (void)note;
    [_timer invalidate];
    _timer = nil;
    _viewport.suspended = YES;
}

- (void)standbyWoke:(NSNotification *)note {
    (void)note;
    _viewport.suspended = NO;
    [self startTickTimer];
    [_viewport refreshBattery];
    [self refreshFromAudio];
}

- (void)stop {
    [_wheelInput stop];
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
    CGFloat scale = IPCScaleForRect(_viewport.bounds);
    CGFloat statusH = IPC_STATUS_H * scale;
    if (statusH > _viewport.bounds.size.height) statusH = 0.0f;
    _brightnessView.frame = CGRectMake(0, statusH, _viewport.bounds.size.width,
                                       _viewport.bounds.size.height - statusH);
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
    if ([[IPCShellRuntime shared] isShellMode])
        [[IPCShellRuntime shared] setBrightness:s.brightness];
    if (_brightnessView) _brightnessView.brightness = s.brightness;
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

- (NSArray *)itemsForScreen:(IPCMenuScreen *)screen {
    NSString *title = screen.title;
    NSUInteger i;

    // A library reload can invalidate the array captured when the screen was
    // built. Re-derive group screens from the current library by title.
    if (screen.kind == IPCMenuScreenKindPlaylistSongs) {
        for (i = 0; i < [_audio.playlists count]; i++) {
            NSDictionary *g = [_audio.playlists objectAtIndex:i];
            if ([[g objectForKey:@"title"] isEqualToString:title])
                return [g objectForKey:@"items"];
        }
    } else if (screen.kind == IPCMenuScreenKindArtistAlbums ||
               screen.kind == IPCMenuScreenKindSongs) {
        if (screen.kind == IPCMenuScreenKindSongs &&
            ([title isEqualToString:@"Songs"] || [title isEqualToString:@"All Songs"]))
            return _audio.songs;
        for (i = 0; i < [_audio.artists count]; i++) {
            NSDictionary *g = [_audio.artists objectAtIndex:i];
            if ([[g objectForKey:@"title"] isEqualToString:title])
                return [g objectForKey:@"items"];
        }
        if (screen.kind == IPCMenuScreenKindSongs) return _audio.songs;
    } else if (screen.kind == IPCMenuScreenKindAlbumSongs) {
        for (i = 0; i < [_audio.albums count]; i++) {
            NSDictionary *g = [_audio.albums objectAtIndex:i];
            if ([[g objectForKey:@"title"] isEqualToString:title])
                return [g objectForKey:@"items"];
        }
    }
    return screen.payload;
}

- (IPCMenuScreen *)freshScreenForScreen:(IPCMenuScreen *)cur {
    if (!cur) return nil;
    IPCMenuScreen *fresh = nil;
    switch (cur.kind) {
    case IPCMenuScreenKindRoot:
        fresh = [_menuBuilder rootScreen];
        [_rootScreen release];
        _rootScreen = [fresh retain];
        break;
    case IPCMenuScreenKindMusic:
        fresh = [_menuBuilder musicScreen];
        break;
    case IPCMenuScreenKindPlaylists:
        fresh = [_menuBuilder playlistsScreen];
        break;
    case IPCMenuScreenKindPlaylistSongs:
        fresh = [_menuBuilder playlistSongsScreenWithTitle:cur.title
                                                     items:[self itemsForScreen:cur]];
        break;
    case IPCMenuScreenKindArtists:
        fresh = [_menuBuilder artistsScreen];
        break;
    case IPCMenuScreenKindArtistAlbums:
        fresh = [_menuBuilder artistAlbumsScreenWithTitle:cur.title
                                                    items:[self itemsForScreen:cur]];
        break;
    case IPCMenuScreenKindAlbums:
        fresh = [_menuBuilder albumsScreen];
        break;
    case IPCMenuScreenKindAlbumSongs:
        fresh = [_menuBuilder albumSongsScreenWithTitle:cur.title
                                                  items:[self itemsForScreen:cur]];
        break;
    case IPCMenuScreenKindSongs:
        fresh = [_menuBuilder songsScreenWithTitle:cur.title
                                            items:[self itemsForScreen:cur]
                                             kind:IPCMenuScreenKindSongs];
        break;
    case IPCMenuScreenKindSettings:
        fresh = [_menuBuilder settingsScreen];
        break;
    case IPCMenuScreenKindBrightness:
        return nil;
    case IPCMenuScreenKindAbout:
        fresh = [_menuBuilder aboutScreen];
        break;
    }

    if (!fresh) return nil;
    NSInteger count = (NSInteger)[fresh count];
    if (count > 0)
        fresh.selectedIndex = (NSInteger)IPCClamp(cur.selectedIndex, 0, count - 1);
    return fresh;
}

// A library payload can arrive while the user is several screens deep, or while
// Cover Flow is open. Rebuild every library screen in the stack, not just the
// visible one, so returning from Cover Flow can never reveal a stale
// "No Songs"/"Sync with iTunes" screen.
- (void)refreshAllLibraryScreens {
    NSUInteger i;
    for (i = 0; i < [_screens count]; i++) {
        IPCMenuScreen *cur = [_screens objectAtIndex:i];
        if (cur.kind == IPCMenuScreenKindSettings ||
            cur.kind == IPCMenuScreenKindBrightness ||
            cur.kind == IPCMenuScreenKindAbout)
            continue;
        IPCMenuScreen *fresh = [self freshScreenForScreen:cur];
        if (!fresh) continue;
        if (i == 0) {
            [_rootScreen release];
            _rootScreen = [fresh retain];
        }
        [_screens replaceObjectAtIndex:i withObject:fresh];
    }
    [_viewport setScreen:[self currentScreen] resetScroll:NO];
    [_viewport setPreviewArtItems:[self libraryCoverItems]];
    [self updateBrightnessViewVisibility];
    [self refreshPreview];
}

- (void)refreshCurrentLibraryScreen {
    IPCMenuScreen *cur = [self currentScreen];
    if (!cur) return;
    IPCMenuScreen *fresh = [self freshScreenForScreen:cur];
    if (!fresh) return;
    if ([_screens count]) [_screens removeLastObject];
    [_screens addObject:fresh];
    if ([_screens count] == 1) {
        [_rootScreen release];
        _rootScreen = [fresh retain];
    }
    [_viewport setScreen:fresh resetScroll:NO];
    [_viewport setPreviewArtItems:[self libraryCoverItems]];
    [self updateBrightnessViewVisibility];
    [self refreshPreview];
}

- (void)rebuildScreens {
    [_rootScreen release];
    _rootScreen = [[_menuBuilder rootScreen] retain];
    [_screens removeAllObjects];
    [_screens addObject:_rootScreen];
    [self setCoverFlowActive:NO];
    _viewport.nowPlaying = NO;
    [_viewport setScreen:_rootScreen resetScroll:YES];
    [_viewport setPreviewArtItems:[self libraryCoverItems]];
    [self updateBrightnessViewVisibility];
    [self refreshPreview];
}

#pragma mark - Navigation / actions

- (void)pushScreen:(IPCMenuScreen *)screen {
    if (!screen) return;
    [_screens addObject:screen];
    [self setCoverFlowActive:NO];
    _viewport.nowPlaying = NO;
    [_viewport transitionToScreen:screen resetScroll:YES direction:1];
    [self updateBrightnessViewVisibility];
    [self refreshPreview];
}

- (void)popScreen {
    if ([_screens count] > 1) {
        [_screens removeLastObject];
        [self setCoverFlowActive:NO];
        _viewport.nowPlaying = NO;
        [_viewport transitionToScreen:[_screens lastObject] resetScroll:NO direction:-1];
        [self updateBrightnessViewVisibility];
        [self refreshPreview];
    }
}

- (void)activateRow:(IPCMenuRow *)row {
    if (!row) return;
    IPCSettings *st = [IPCSettings shared];
    switch (row.action) {
        case IPCMenuActionPush:
            if (row.nextScreen) [self pushScreen:row.nextScreen];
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
        case IPCMenuActionAbout: [self pushScreen:[_menuBuilder aboutScreen]]; break;
        case IPCMenuActionWheelSize:
            [st cycleWheelSize]; [self applySettings];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionWheelSensitivity:
            [st cycleWheelSensitivity]; [self applySettings];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionToggleVibrate:
            st.vibrateEnabled = !st.vibrateEnabled; [st save]; [self applySettings];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionToggleClick:
            st.clickSoundEnabled = !st.clickSoundEnabled; [st save]; [self applySettings];
            if (st.clickSoundEnabled) [[IPCFeedback shared] playButtonDown];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionToggleSplit:
            st.splitScreenEnabled = !st.splitScreenEnabled; [st save];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionCycleCoverFlow:
            [st cycleCoverFlow]; [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionResetSettings:
            [st resetSettings]; [self applySettings];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionTogglePlay: [_audio togglePlayPause]; break;
        case IPCMenuActionNext: [_audio next]; break;
        case IPCMenuActionPrevious: [_audio previous]; break;
        case IPCMenuActionBrightness:
            [self pushScreen:[_menuBuilder brightnessScreen]]; break;
        case IPCMenuActionCycleStandby:
            [st cycleStandby];
            [[IPCShellRuntime shared] reloadStandby];
            [self replaceCurrentScreen:[_menuBuilder settingsScreen]]; break;
        case IPCMenuActionRestartShell: [self requestRestartShell]; break;
        case IPCMenuActionExitToStock: [self requestExitToStock]; break;
        case IPCMenuActionRebootDevice: [self requestRebootDevice]; break;
        case IPCMenuActionPowerOffDevice: [self requestPowerOffDevice]; break;
        case IPCMenuActionReturnToShell: [self requestReturnToShell]; break;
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
    [self updateBrightnessViewVisibility];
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

- (void)requestRestartShell {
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

- (void)requestReturnToShell {
    if (_exitDelegate && [_exitDelegate respondsToSelector:@selector(classicRootDidRequestReturnToShell:)])
        [_exitDelegate classicRootDidRequestReturnToShell:self];
}

#pragma mark - Audio / UI

- (void)audioChanged:(NSNotification *)n { [self refreshFromAudio]; }

- (void)libraryChanged:(NSNotification *)n {
    // The library often finishes loading after the first screen(s) were built.
    // Rebuild the whole stack before handling Cover Flow/Now Playing, otherwise
    // those screens can keep a stale empty "Syncing..." state.
    [self refreshAllLibraryScreens];
    if (_viewport.coverFlow) {
        [self refreshCoverFlowContentsPreservingSelection:YES];
        [_viewport setPreviewArtItems:[self libraryCoverItems]];
        return;
    }
    if (_viewport.nowPlaying) {
        [self refreshFromAudio];
        return;
    }
}

- (void)batteryChanged:(NSNotification *)note {
    (void)note;
    // Battery notifications are the primary source; polling is only a slow
    // safety net. Redraw only when the level/state actually changed.
    [_viewport refreshBattery];
}

- (void)tick:(NSTimer *)t {
    (void)t;
    _batteryTick++;
    if (_batteryTick % 60 == 0) {
        [_viewport refreshBattery];
        if (_viewport.playing) [_audio savePlaybackState];
    }
    // Do not touch AVAudioPlayer on the UI thread while paused/idle. USB and
    // charger route changes can stall the audio server, and querying it from
    // this 0.5 s timer used to hang SpringBoard until the watchdog reset.
    if (_viewport.playing) [self refreshFromAudio];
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
    // Now Playing and Cover Flow update their own layers. Re-rasterizing the
    // whole Classic canvas from the 0.5 s timer makes Cover Flow stutter.
    if (!_viewport.nowPlaying && !_viewport.coverFlow) [_viewport setNeedsDisplay];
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

- (void)updateBrightnessViewVisibility {
    BOOL show = ([[self currentScreen] kind] == IPCMenuScreenKindBrightness);
    if (!_brightnessView) return;
    _brightnessView.hidden = !show;
    if (show) {
        _brightnessView.brightness = [[IPCSettings shared] brightness];
        [_brightnessView setNeedsDisplay];
    }
}

- (void)adjustBrightnessBy:(CGFloat)delta {
    IPCSettings *st = [IPCSettings shared];
    CGFloat value = IPCClamp(st.brightness + delta, 0.05f, 1.0f);
    if (value == st.brightness) return;

    st.brightness = value;
    [st save];
    [[IPCShellRuntime shared] setBrightness:value];
    _brightnessView.brightness = value;

    // Keep the Settings row subtitle current for when MENU returns.
    NSUInteger i;
    for (i = 0; i < [_screens count]; i++) {
        IPCMenuScreen *screen = [_screens objectAtIndex:i];
        if (screen.kind != IPCMenuScreenKindSettings) continue;
        NSUInteger j;
        for (j = 0; j < [screen count]; j++) {
            IPCMenuRow *row = [screen rowAt:j];
            if (row.action == IPCMenuActionBrightness)
                row.subtitle = [st brightnessTitle];
        }
    }
    [_viewport setNeedsDisplay];
}

#pragma mark - IPCWheelInputDelegate

- (BOOL)wheelInputShouldConsumeForWake {
    return [[IPCShellRuntime shared] noteUserActivity];
}

- (void)wheelInputDidScrollForward {
    [self wheelDidRotateForward:_wheel];
}

- (void)wheelInputDidScrollBackward {
    [self wheelDidRotateBackward:_wheel];
}

- (void)wheelInputDidTapZone:(IPCWheelZone)zone {
    switch (zone) {
        case IPCWheelZoneMenu:
            [self wheelDidTapMenu:_wheel];
            break;
        case IPCWheelZoneSelect:
            [self wheelDidTapSelect:_wheel];
            break;
        case IPCWheelZonePrevious:
            [self wheelDidTapPrevious:_wheel];
            break;
        case IPCWheelZoneNext:
            [self wheelDidTapNext:_wheel];
            break;
        case IPCWheelZonePlayPause:
            [self wheelDidTapPlayPause:_wheel];
            break;
        default:
            break;
    }
}

#pragma mark - IPCWheelControlDelegate

- (void)wheelDidRotateForward:(IPCWheelControlView *)wheel {
    if ([[self currentScreen] kind] == IPCMenuScreenKindBrightness) {
        [self adjustBrightnessBy:0.05f];
        return;
    }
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
    if ([[self currentScreen] kind] == IPCMenuScreenKindBrightness) {
        [self adjustBrightnessBy:-0.05f];
        return;
    }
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
    [self updateBrightnessViewVisibility];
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
    if (s && s.kind == IPCMenuScreenKindBrightness) { [self popScreen]; return; }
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
