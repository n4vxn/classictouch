#import "IPCHIDSystem.h"
#import "IPCMediaLibrary.h"
#import <pthread.h>
#import <CoreFoundation/CoreFoundation.h>
#include <unistd.h>

typedef struct __IOHIDEventSystem *IOHIDEventSystemRef;
typedef struct __IOHIDEvent *IOHIDEventRef;

typedef void (*IPCHIDCallback)(void *target, void *refcon,
                               IOHIDEventSystemRef sender, IOHIDEventRef event);

// IOKit ships these symbols on 3.1.3 but not the headers.
extern IOHIDEventSystemRef IOHIDEventSystemCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemOpen(IOHIDEventSystemRef system, IPCHIDCallback callback,
                                void *refcon, void *sysCallback, CFDictionaryRef props);
extern int IOHIDEventSystemSetProperty(IOHIDEventSystemRef system, CFStringRef key,
                                       CFTypeRef value);
extern int IOHIDEventGetType(IOHIDEventRef event);
extern long IOHIDEventGetIntegerValue(IOHIDEventRef event, unsigned int field);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, unsigned int field);
extern CFArrayRef IOHIDEventGetChildren(IOHIDEventRef event);

// Event types (IOHIDEventTypes.h).
#define kIPCHIDEventKeyboard    3
#define kIPCHIDEventDigitizer  11

// Keyboard/digitizer field selectors observed in SpringBoard.
// Empirically on 3.1.3, 0x30000 carries the usage page (0x0C) and 0x30001
// carries the usage (0x40 menu / 0x30 power / 0xE9/0xEA volume). The earlier
// layout had these reversed, which made every hardware button look like a
// non-consumer event and get dropped.
#define kIPCHIDFieldKeyboardUsagePage  0x30000
#define kIPCHIDFieldKeyboardUsage      0x30001
#define kIPCHIDFieldKeyboardDown       0x30002
#define kIPCHIDFieldDigitizerX         0xB0000
#define kIPCHIDFieldDigitizerY         0xB0001
#define kIPCHIDFieldDigitizerTouch     0xB0009
#define kIPCHIDFieldHandInfo           0xB0007

// HID usage page / usages (Consumer page 0x0C).
#define kIPCHIDPageConsumer     0x0C
#define kIPCHIDUsagePower       0x30
#define kIPCHIDUsageMenu        0x40
#define kIPCHIDUsageVolumeUp    0xE9
#define kIPCHIDUsageVolumeDown  0xEA
#define kIPCHIDUsageHeadset     0x21
#define kIPCHIDUsageRinger      0x2E

NSString *const IPCHIDTouchNotification = @"IPCHIDTouchNotification";
volatile BOOL IPCHIDDragActive = NO;

// The single debug flag lives in IPCMediaLibrary (it also gates IPCLibraryLog).
extern BOOL IPCDebugEnabled(void);

BOOL IPCHIDDebugEnabled(void) {
    return IPCDebugEnabled();
}

BOOL IPCHIDTraceEnabled(void) {
    static int enabled = -1;
    if (enabled < 0) {
        NSFileManager *fm = [NSFileManager defaultManager];
        enabled = ([fm fileExistsAtPath:@"/var/mobile/Library/ClassicTouch/hid-trace"] ||
                   [fm fileExistsAtPath:@"/Library/ClassicTouch/hid-trace"]);
    }
    return enabled != 0;
}

static IPCHIDSystem *gHIDSystem = nil;
static IPCHIDSystem *gActiveHIDSystem = nil;

static void *IPCHIDThreadMain(void *ctx);

static void IPCHIDEventCallback(void *target, void *refcon,
                                IOHIDEventSystemRef sender, IOHIDEventRef event) {
    (void)target; (void)refcon; (void)sender;
    // Every callback creates autoreleased strings/numbers; without a pool they
    // leak and spam _NSAutoreleaseNoPool on the HID thread.
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    IPCHIDSystem *system = gActiveHIDSystem;
    if (system && event) {
        [system handleRawEvent:(id)event];
    }
    [pool release];
}

@interface IPCHIDSystem (Private)
- (void)handleRawEvent:(id)event;
@end

static void *IPCHIDThreadMain(void *ctx) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    IPCHIDSystem *self = (IPCHIDSystem *)ctx;

    IPCLibraryLog(@"hid: thread start");
    self->_system = IOHIDEventSystemCreate(kCFAllocatorDefault);
    IPCLibraryLog([NSString stringWithFormat:@"hid: create=%p", self->_system]);
    if (self->_system) {
        int openResult = IOHIDEventSystemOpen((IOHIDEventSystemRef)self->_system,
                                              IPCHIDEventCallback, self, NULL, NULL);
        IPCLibraryLog([NSString stringWithFormat:@"hid: open rc=%d", openResult]);
    } else {
        NSLog(@"ClassicTouch: could not create HID event system");
    }

    // Keep this thread's run loop alive for the HID callback.
    CFRunLoopSourceContext sc = {0};
    CFRunLoopSourceRef keep = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sc);
    if (keep) {
        CFRunLoopAddSource(CFRunLoopGetCurrent(), keep, kCFRunLoopDefaultMode);
        CFRelease(keep);
    }
    CFRunLoopRun();
    [pool release];
    return NULL;
}

@implementation IPCHIDSystem

+ (IPCHIDSystem *)shared {
    if (!gHIDSystem) gHIDSystem = [[IPCHIDSystem alloc] init];
    return gHIDSystem;
}

- (BOOL)startWithDelegate:(id<IPCHIDSystemDelegate>)delegate {
    if (_running) { _delegate = delegate; return YES; }
    _delegate = delegate;
    gActiveHIDSystem = self;

    _running = YES;
    pthread_t tid;
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setdetachstate(&attr, PTHREAD_CREATE_DETACHED);
    int rc = pthread_create(&tid, &attr, IPCHIDThreadMain, self);
    pthread_attr_destroy(&attr);
    IPCLibraryLog([NSString stringWithFormat:@"hid: pthread_create rc=%d", rc]);
    return (rc == 0);
}

- (void)stop {
    if (_system) {
        CFRelease((CFTypeRef)_system);
        _system = NULL;
    }
    _running = NO;
    _delegate = nil;
}

- (BOOL)isRunning { return _running; }

- (void)setDisplayBrightness:(float)level {
    if (!_system) return;
    NSNumber *value = [NSNumber numberWithFloat:level];
    IOHIDEventSystemSetProperty((IOHIDEventSystemRef)_system,
                                CFSTR("DisplayBrightness"), (CFTypeRef)value);
}

- (void)setDisplayBrightnessFactor:(float)level {
    if (!_system) return;
    NSNumber *value = [NSNumber numberWithFloat:level];
    IOHIDEventSystemSetProperty((IOHIDEventSystemRef)_system,
                                CFSTR("DisplayBrightnessFactor"), (CFTypeRef)value);
}

- (void)handleRawEvent:(id)eventObject {
    IOHIDEventRef event = (IOHIDEventRef)eventObject;
    int type = IOHIDEventGetType(event);

    if (type == kIPCHIDEventKeyboard) {
        long page = IOHIDEventGetIntegerValue(event, kIPCHIDFieldKeyboardUsagePage);
        long usage = IOHIDEventGetIntegerValue(event, kIPCHIDFieldKeyboardUsage);
        long down = IOHIDEventGetIntegerValue(event, kIPCHIDFieldKeyboardDown);
        if (IPCHIDDebugEnabled()) {
            IPCLibraryLog([NSString stringWithFormat:
                           @"hid: keyboard page=%ld usage=%ld down=%ld",
                           page, usage, down]);
        }
        if (page != kIPCHIDPageConsumer) return;

        IPCHIDButton button;
        switch (usage) {
        case kIPCHIDUsageMenu:       button = down ? IPCHIDButtonMenuDown : IPCHIDButtonMenuUp; break;
        case kIPCHIDUsagePower:      button = down ? IPCHIDButtonLockDown : IPCHIDButtonLockUp; break;
        case kIPCHIDUsageVolumeUp:   button = IPCHIDButtonVolumeUp; break;
        case kIPCHIDUsageVolumeDown: button = IPCHIDButtonVolumeDown; break;
        case kIPCHIDUsageHeadset:    button = IPCHIDButtonHeadset; break;
        case kIPCHIDUsageRinger:     button = IPCHIDButtonRinger; break;
        default: return;
        }
        if (_delegate) [_delegate hidSystem:self button:button down:(down != 0)];
        return;
    }

    if (type == kIPCHIDEventDigitizer) {
        CFArrayRef children = IOHIDEventGetChildren(event);
        NSInteger count = children ? (NSInteger)CFArrayGetCount(children) : 0;
        // Digitizer x/y are INTEGER fields on 3.1.3; GetFloatValue returns 0.
        double px = (double)IOHIDEventGetIntegerValue(event, kIPCHIDFieldDigitizerX);
        double py = (double)IOHIDEventGetIntegerValue(event, kIPCHIDFieldDigitizerY);
        float x = 0.0f, y = 0.0f;
        if (count > 0) {
            IOHIDEventRef finger = (IOHIDEventRef)CFArrayGetValueAtIndex(children, 0);
            x = (float)IOHIDEventGetIntegerValue(finger, kIPCHIDFieldDigitizerX);
            y = (float)IOHIDEventGetIntegerValue(finger, kIPCHIDFieldDigitizerY);
        }
        if (IPCHIDTraceEnabled()) {
            IPCLibraryLog([NSString stringWithFormat:@"hid: coords parent=%.4f,%.4f child=%.4f,%.4f",
                           px, py, x, y]);
        }
        static BOOL dumped = NO;
        if (!dumped && count > 0 && IPCHIDTraceEnabled()) {
            dumped = YES;
            NSMutableString *pf = [NSMutableString string];
            NSMutableString *cf = [NSMutableString string];
            unsigned f;
            for (f = 0xB0000; f <= 0xB0010; f++) {
                [pf appendFormat:@"%X:i%ld/f%.4f ", f,
                 IOHIDEventGetIntegerValue(event, f),
                 IOHIDEventGetFloatValue(event, f)];
                if (f == 0xB0000 || f == 0xB0001 || f == 0xB0005 || f == 0xB0006 ||
                    f == 0xB0007 || f == 0xB0009 || f == 0xB000A)
                    [cf appendFormat:@"%X:i%ld/f%.4f ", f,
                     IOHIDEventGetIntegerValue((IOHIDEventRef)CFArrayGetValueAtIndex(children, 0), f),
                     IOHIDEventGetFloatValue((IOHIDEventRef)CFArrayGetValueAtIndex(children, 0), f)];
            }
            IPCLibraryLog([NSString stringWithFormat:@"hid: parent fields %@", pf]);
            IPCLibraryLog([NSString stringWithFormat:@"hid: child fields %@", cf]);
        }
        if (x == 0.0f && y == 0.0f) {
            x = (float)px;
            y = (float)py;
        }
        long handInfo = IOHIDEventGetIntegerValue(event, kIPCHIDFieldHandInfo);
        long touching = 0;
        if (count > 0) {
            IOHIDEventRef finger = (IOHIDEventRef)CFArrayGetValueAtIndex(children, 0);
            touching = IOHIDEventGetIntegerValue(finger, kIPCHIDFieldDigitizerTouch);
        }
        int phase;
        if (touching) {
            phase = _fingerDown ? 6 : 0; // moved : down
            _fingerDown = YES;
        } else {
            // The digitizer can emit several "not touching" events after one
            // lift. Sending each as an up confuses UIKit's touch tracker and
            // defers touchesEnded to the next event. Only send the real up.
            if (!_fingerDown) return;
            phase = 1;
            _fingerDown = NO;
        }
        if (IPCHIDTraceEnabled()) {
            IPCLibraryLog([NSString stringWithFormat:@"hid: digitizer n=%d x=%.1f y=%.1f phase=%d",
                           (int)count, x, y, phase]);
        }
        if (phase == 0) IPCHIDDragActive = NO;
        else if (phase == 6) IPCHIDDragActive = YES;
        if (_delegate)
            [_delegate hidSystem:self digitizerTouches:count x:x y:y
                            phase:phase handInfo:(unsigned int)handInfo];
        return;
    }
}

@end
