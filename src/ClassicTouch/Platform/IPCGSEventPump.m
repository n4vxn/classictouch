#import "IPCGSEventPump.h"
#import "IPCMediaLibrary.h"
#import <dlfcn.h>
#include <string.h>
#include <mach/mach_time.h>

// __GSEvent record size. GSEventCreateWithEventRecord allocates
// payloadLength + 52 and copies this header before the payload.
#define kIPCGSEventHeaderSize          0x34u
#define kIPCGSEventPayloadHeaderSize   0x24u
#define kIPCGSEventFingerSize          0x18u
#define kIPCGSEventMaxFingers          10u
#define kIPCGSEventTouchType           0xBB9u

// Layout offsets inside the 52-byte record.
#define kIPCGSRecordType               0x00u
#define kIPCGSRecordStartX             0x08u
#define kIPCGSRecordStartY             0x0Cu
#define kIPCGSRecordX                  0x10u
#define kIPCGSRecordY                  0x14u
#define kIPCGSRecordState              0x18u
#define kIPCGSRecordTimestamp          0x1Cu
#define kIPCGSRecordContext            0x20u
#define kIPCGSRecordHandInfo           0x24u
#define kIPCGSRecordField2C            0x2Cu
#define kIPCGSRecordPayloadLength      0x30u
#define kIPCGSRecordPayload            0x34u

// Layout offsets inside the payload.
#define kIPCGSPayloadPhase             0x00u
#define kIPCGSPayloadField04           0x04u
#define kIPCGSPayloadFingerCount16     0x06u
#define kIPCGSPayloadEventMask         0x20u
#define kIPCGSPayloadFingerCount       0x21u
#define kIPCGSPayloadFingers           0x24u

// Pixel offsets inside a 24-byte finger record.
#define kIPCSFingerPathIndex           0x00u
#define kIPCSFingerIdentity            0x01u
#define kIPCSFingerFlags               0x02u
#define kIPCSFingerX                   0x0Cu
#define kIPCSFingerY                   0x10u
#define kIPCSFingerHandInfo            0x14u

typedef struct __GSEvent *GSEventRef;

typedef mach_port_t (*IPCGSCopyNamedPortFn)(const char *name);
typedef mach_port_t (*IPCGSGetSystemEventPortFn)(void);
// SpringBoard's copy imports this returning an event error; sendtouch.c
// declares it void. Either is ABI-compatible on armv6 (result in r0), so keep
// the return value for logging.
typedef int (*IPCGSSendEventFn)(GSEventRef event, mach_port_t port);

static IPCGSEventPump *gGSEventPump = nil;

static void *gGraphicsServices = NULL;
static BOOL gSymbolsResolved = NO;
static IPCGSCopyNamedPortFn gCopyNamedPort = NULL;
static IPCGSGetSystemEventPortFn gGetSystemEventPort = NULL;
static IPCGSSendEventFn gSendEvent = NULL;

static void IPCGSResolveSymbols(void) {
    if (gSymbolsResolved) return;
    gSymbolsResolved = YES;

    // Private framework: load by path so nothing is linked at build time.
    gGraphicsServices = dlopen("/System/Library/PrivateFrameworks/"
                               "GraphicsServices.framework/GraphicsServices",
                               RTLD_LAZY);
    if (!gGraphicsServices) {
        NSLog(@"ClassicTouch: no GraphicsServices (%s)", dlerror());
        return;
    }

    gCopyNamedPort = (IPCGSCopyNamedPortFn)dlsym(gGraphicsServices,
                                                 "GSCopyPurpleNamedPort");
    gGetSystemEventPort = (IPCGSGetSystemEventPortFn)dlsym(gGraphicsServices,
                                                           "GSGetPurpleSystemEventPort");
    gSendEvent = (IPCGSSendEventFn)dlsym(gGraphicsServices, "GSSendEvent");

    if (!gSendEvent || (!gGetSystemEventPort && !gCopyNamedPort))
        NSLog(@"ClassicTouch: GraphicsServices is missing GSEvent symbols");
}

static void IPCGSWriteU32(unsigned char *p, unsigned int value) {
    memcpy(p, &value, sizeof(value));
}

static void IPCGSWriteU16(unsigned char *p, unsigned short value) {
    memcpy(p, &value, sizeof(value));
}

static void IPCGSWriteFloat(unsigned char *p, float value) {
    memcpy(p, &value, sizeof(value));
}

// Captured real records store a 64-bit Mach nanosecond timestamp at +0x1C.
// A 32-bit/microsecond value leaves +0x20 as zero (a timestamp ~hours old), and
// UIKit then defers the touch end until the next event.
static unsigned long long IPCGSCurrentTimestamp(void) {
    static mach_timebase_info_data_t tb;
    if (tb.denom == 0) mach_timebase_info(&tb);
    unsigned long long t = mach_absolute_time();
    if (tb.denom) t = (t * tb.numer) / tb.denom;
    return t; // nanoseconds
}

@interface IPCGSEventPump (Private)
- (void)sendTouchesAtX:(const float *)xs y:(const float *)ys
                 count:(NSUInteger)count phase:(IPCTouchPhase)phase
            baseFinger:(NSInteger)baseFinger;
- (void)tapMove;
- (void)tapUp;
@end

@implementation IPCGSEventPump

+ (IPCGSEventPump *)shared {
    if (!gGSEventPump) gGSEventPump = [[IPCGSEventPump alloc] init];
    return gGSEventPump;
}

- (id)init {
    self = [super init];
    if (self) {
        _systemEventPort = MACH_PORT_NULL;
        _tapPending = NO;
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    // The Mach send right is owned by GraphicsServices; do not deallocate it.
    [super dealloc];
}

- (mach_port_t)systemEventPort {
    if (_systemEventPort != MACH_PORT_NULL) return _systemEventPort;
    IPCGSResolveSymbols();
    if (gGetSystemEventPort) _systemEventPort = gGetSystemEventPort();
    return _systemEventPort;
}

#pragma mark - Event construction

- (void)sendTouchAtX:(float)x y:(float)y phase:(IPCTouchPhase)phase
              finger:(NSInteger)finger {
    [self sendTouchesAtX:&x y:&y count:1 phase:phase baseFinger:finger];
}

- (void)sendTouchesAtX:(const float *)xs y:(const float *)ys
                 count:(NSUInteger)count phase:(IPCTouchPhase)phase {
    [self sendTouchesAtX:xs y:ys count:count phase:phase baseFinger:0];
}

// N finger records starting at baseFinger, so a replayed touch keeps its path
// index/identity. Index i is stamped into both path index and identity.
- (void)sendTouchesAtX:(const float *)xs y:(const float *)ys
                 count:(NSUInteger)count phase:(IPCTouchPhase)phase
            baseFinger:(NSInteger)baseFinger {
    if (!xs || !ys || count == 0) return;
    if (count > kIPCGSEventMaxFingers) count = kIPCGSEventMaxFingers;
    if (baseFinger < 0) baseFinger = 0;
    if (baseFinger > 255) baseFinger = 255;

    IPCGSResolveSymbols();
    if (!gSendEvent) return;

    mach_port_t port = [self systemEventPort];
    if (port == MACH_PORT_NULL) {
        NSLog(@"ClassicTouch: no PurpleSystemEventPort for GSEvent");
        return;
    }

    // Single stack buffer so the 52-byte header and the payload are contiguous,
    // exactly what GSSendEvent expects to copy as one Mach message body.
    unsigned char buffer[kIPCGSEventHeaderSize + kIPCGSEventPayloadHeaderSize +
                         kIPCGSEventFingerSize * kIPCGSEventMaxFingers];
    memset(buffer, 0, sizeof(buffer));

    unsigned int payloadLength = kIPCGSEventPayloadHeaderSize +
                                 (unsigned int)(kIPCGSEventFingerSize * count);
    unsigned char *record = buffer;
    unsigned char *payload = buffer + kIPCGSEventHeaderSize;

    IPCGSWriteU32(record + kIPCGSRecordType, kIPCGSEventTouchType);
    // The destination port is passed to GSSendEvent; record+0x18 is state.
    IPCGSWriteFloat(record + kIPCGSRecordStartX, xs[0]);
    IPCGSWriteFloat(record + kIPCGSRecordStartY, ys[0]);
    IPCGSWriteFloat(record + kIPCGSRecordX, xs[0]);
    IPCGSWriteFloat(record + kIPCGSRecordY, ys[0]);
    IPCGSWriteU32(record + kIPCGSRecordState,
                  (phase == IPCTouchPhaseUp) ? 6u : 0u);
    unsigned long long timestamp = IPCGSCurrentTimestamp();
    memcpy(record + kIPCGSRecordTimestamp, &timestamp, sizeof(timestamp));
    IPCGSWriteU32(record + kIPCGSRecordHandInfo, self.handInfo);
    IPCGSWriteU32(record + kIPCGSRecordField2C, 0x2a3u);
    IPCGSWriteU32(record + kIPCGSRecordPayloadLength, payloadLength);

    payload[kIPCGSPayloadPhase] = (unsigned char)phase;
    IPCGSWriteU32(payload + kIPCGSPayloadField04,
                  (phase == IPCTouchPhaseMoved) ? 0x1u : 0x10001u);
    // Captured move records have 0 here; down/up records have the finger count.
    IPCGSWriteU16(payload + kIPCGSPayloadFingerCount16,
                  (phase == IPCTouchPhaseMoved) ? 0 : (unsigned short)count);
    payload[kIPCGSPayloadEventMask] = 0u;
    payload[kIPCGSPayloadFingerCount] = (unsigned char)count;

    NSUInteger i;
    for (i = 0; i < count; i++) {
        NSInteger index = baseFinger + (NSInteger)i;
        if (index > 250) index = 250;
        unsigned char *finger = payload + kIPCGSPayloadFingers +
                                (kIPCGSEventFingerSize * i);
        finger[kIPCSFingerPathIndex] = (unsigned char)(1 + index);
        finger[kIPCSFingerIdentity] = (unsigned char)(2 + index);
        // Captured records: down=1, move=0, up=3.
        finger[kIPCSFingerFlags] = (phase == IPCTouchPhaseUp) ? 3
                                 : ((phase == IPCTouchPhaseMoved) ? 0 : 1);
        IPCGSWriteFloat(finger + kIPCSFingerX, xs[i]);
        IPCGSWriteFloat(finger + kIPCSFingerY, ys[i]);
        IPCGSWriteU32(finger + kIPCSFingerHandInfo, self.handInfo);
    }

    int result = gSendEvent((GSEventRef)record, port);
    IPCLibraryLog([NSString stringWithFormat:@"pump: send x=%.1f y=%.1f phase=%d port=%u rc=%d",
                   xs[0], ys[0], (int)phase, (unsigned)port, result]);
    if (result != 0)
        NSLog(@"ClassicTouch: GSSendEvent failed (%d)", result);
}

#pragma mark - Tap

- (void)tapAtX:(float)x y:(float)y {
    // A second tap supersedes an in-flight one so we never leave a dangling
    // "down" without an "up".
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    _tapPending = NO;

    _tapX = x;
    _tapY = y;
    _tapFinger = 0;
    _tapPending = YES;

    [self sendTouchAtX:x y:y phase:IPCTouchPhaseDown finger:_tapFinger];
    [self performSelector:@selector(tapMove) withObject:nil afterDelay:0.03];
}

- (void)tapMove {
    if (!_tapPending) return;
    [self sendTouchAtX:_tapX y:_tapY + 1.0f phase:IPCTouchPhaseMoved
                finger:_tapFinger];
    [self performSelector:@selector(tapUp) withObject:nil afterDelay:0.03];
}

- (void)tapUp {
    if (!_tapPending) return;
    _tapPending = NO;
    [self sendTouchAtX:_tapX y:_tapY phase:IPCTouchPhaseUp finger:_tapFinger];
}

@end
