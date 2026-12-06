#import "IPCDeviceProfile.h"
#import <sys/utsname.h>
#import <string.h>

// UIScreen's scale accessor arrived after the 3.1 SDK, so declare it locally.
@interface UIScreen (IPCDeviceProfileScreenScale)
- (CGFloat)scale;
@end

static IPCDeviceModel IPCDeviceModelForMachine(const char *machine) {
    if (!machine) return IPCDeviceModelUnknown;
    if (strncmp(machine, "iPod", 4) != 0) return IPCDeviceModelUnknown;

    const char *generation = machine + 4;
    if (strcmp(generation, "1,1") == 0) return IPCDeviceModelTouch1G;
    if (strcmp(generation, "2,1") == 0) return IPCDeviceModelTouch2G;
    if (strcmp(generation, "3,1") == 0) return IPCDeviceModelTouch3G;
    if (strcmp(generation, "4,1") == 0) return IPCDeviceModelTouch4G;
    if (strcmp(generation, "5,1") == 0) return IPCDeviceModelTouch5G;
    return IPCDeviceModelUnknown;
}

static IPCDeviceModel IPCDeviceDetectModel(void) {
    struct utsname info;
    if (uname(&info) != 0) return IPCDeviceModelUnknown;
    return IPCDeviceModelForMachine(info.machine);
}

// The only place screen dimensions are allowed to be assumed. 320x480 is the
// portrait bounds every 3.1-era device reports, and keeps the profile usable
// if UIScreen is not ready yet (for example from a very early constructor).
static IPCLayoutMetrics IPCDeviceBuildMetrics(IPCDeviceModel model) {
    IPCLayoutMetrics metrics;
    memset(&metrics, 0, sizeof(metrics));

    CGRect screenBounds = [[UIScreen mainScreen] bounds];
    CGFloat screenWidth = screenBounds.size.width;
    CGFloat screenHeight = screenBounds.size.height;
    if (screenWidth < 1.0f || screenHeight < 1.0f) {
        screenWidth = 320.0f;
        screenHeight = 480.0f;
    }

    CGFloat scale = 1.0f;
    UIScreen *screen = [UIScreen mainScreen];
    if ([screen respondsToSelector:@selector(scale)]) {
        scale = [screen scale];
    }
    if (scale < 1.0f) scale = 1.0f;

    const CGFloat statusBarHeight = 24.0f;
    const CGFloat deckHeight = 216.0f;
    const CGFloat deckOverlap = 24.0f;
    const CGFloat wheelOuterRadius = 95.0f;

    metrics.screenSize = CGSizeMake(screenWidth, screenHeight);
    metrics.screenScale = scale;
    metrics.statusBarFrame = CGRectMake(0.0f, 0.0f, screenWidth, statusBarHeight);

    // The menu viewport runs from the top of the screen and tucks 24 pt under
    // the deck, matching the original 1G layout (288 pt on a 480 pt screen).
    metrics.viewportFrame = CGRectMake(0.0f, 0.0f, screenWidth,
                                       screenHeight - deckHeight + deckOverlap);
    metrics.deckFrame = CGRectMake(0.0f, screenHeight - deckHeight,
                                   screenWidth, deckHeight);

    // Wheel geometry is expressed in deck-local coordinates; the renderer
    // applies deckFrame.origin.y when compositing.
    metrics.wheelCenter = CGPointMake(screenWidth / 2.0f, deckHeight / 2.0f + 2.0f);
    metrics.wheelOuterRadius = wheelOuterRadius;
    metrics.centerCapRadius = 34.0f;
    metrics.centerHitRadius = 36.5f;
    metrics.glyphRadialMid = 65.25f;
    metrics.deckOverlap = deckOverlap;
    metrics.coverFlowCacheLimit =
        (model == IPCDeviceModelTouch1G || model == IPCDeviceModelTouch2G) ? 20 : 48;

    return metrics;
}

@implementation IPCDeviceProfile

+ (IPCDeviceProfile *)current {
    static IPCDeviceProfile *shared = nil;
    if (!shared) shared = [[IPCDeviceProfile alloc] init];
    return shared;
}

- (id)init {
    self = [super init];
    if (self) {
        IPCDeviceModel detected = IPCDeviceDetectModel();
        // Unknown hardware keeps the baseline 1G layout rather than inventing
        // a smaller viewport.
        if (detected == IPCDeviceModelUnknown) detected = IPCDeviceModelTouch1G;
        _model = detected;
        _metrics = IPCDeviceBuildMetrics(detected);
        _hasInternalPiezo = (detected == IPCDeviceModelTouch1G);
    }
    return self;
}

- (IPCDeviceModel)model { return _model; }
- (IPCLayoutMetrics)metrics { return _metrics; }
- (BOOL)hasInternalPiezo { return _hasInternalPiezo; }
- (CGFloat)screenScale { return _metrics.screenScale; }
- (CGRect)viewportFrame { return _metrics.viewportFrame; }
- (CGRect)deckFrame { return _metrics.deckFrame; }
- (CGPoint)wheelCenter { return _metrics.wheelCenter; }

- (NSString *)modelIdentifier {
    struct utsname info;
    if (uname(&info) != 0) return @"unknown";
    return [NSString stringWithUTF8String:info.machine];
}

@end
