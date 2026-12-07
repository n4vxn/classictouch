#import "IPCHIDSystem.h"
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
#define kIPCHIDFieldKeyboardUsage      0x30000
#define kIPCHIDFieldKeyboardUsagePage  0x30001
#define kIPCHIDFieldKeyboardDown       0x30002
#define kIPCHIDFieldDigitizerX         0xB0000
#define kIPCHIDFieldDigitizerY         0xB0001

// HID usage page / usages (Consumer page 0x0C).
#define kIPCHIDPageConsumer     0x0C
#define kIPCHIDUsagePower       0x30
#define kIPCHIDUsageMenu        0x40
#define kIPCHIDUsageVolumeUp    0xE9
#define kIPCHIDUsageVolumeDown  0xEA
#define kIPCHIDUsageHeadset     0x21
#define kIPCHIDUsageRinger      0x2E

static IPCHIDSystem *gHIDSystem = nil;

static void IPCHIDEventCallback(void *target, void *refcon,
                                IOHIDEventSystemRef sender, IOHIDEventRef event) {
    (void)target; (void)sender;
    IPCHIDSystem *system = (IPCHIDSystem *)refcon;
    if (system && event)
        [system performSelectorOnMainThread:@selector(handleRawEvent:)
                                 withObject:(id)event waitUntilDone:NO];
}

@interface IPCHIDSystem (Private)
- (void)handleRawEvent:(id)event;
@end

@implementation IPCHIDSystem

+ (IPCHIDSystem *)shared {
    if (!gHIDSystem) gHIDSystem = [[IPCHIDSystem alloc] init];
    return gHIDSystem;
}

- (BOOL)startWithDelegate:(id<IPCHIDSystemDelegate>)delegate {
    if (_running) { _delegate = delegate; return YES; }
    _delegate = delegate;

    _system = IOHIDEventSystemCreate(kCFAllocatorDefault);
    if (!_system) {
        NSLog(@"ClassicTouch: could not create HID event system");
        return NO;
    }
    // refcon must be self so the callback can find us. Stock passes 0.
    if (IOHIDEventSystemOpen((IOHIDEventSystemRef)_system, IPCHIDEventCallback,
                             self, NULL, NULL) == 0) {
        NSLog(@"ClassicTouch: could not open HID event system");
        CFRelease((CFTypeRef)_system);
        _system = NULL;
        return NO;
    }
    _running = YES;
    return YES;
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
        float x = 0.0f, y = 0.0f;
        if (count > 0) {
            IOHIDEventRef finger = (IOHIDEventRef)CFArrayGetValueAtIndex(children, 0);
            x = (float)IOHIDEventGetFloatValue(finger, kIPCHIDFieldDigitizerX);
            y = (float)IOHIDEventGetFloatValue(finger, kIPCHIDFieldDigitizerY);
        }
        if (_delegate) [_delegate hidSystem:self digitizerTouches:count x:x y:y];
        return;
    }
}

@end
