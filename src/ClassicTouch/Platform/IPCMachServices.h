//
//  IPCMachServices.h
//  ClassicTouch
//
//  Stage 2 Mach service host for iOS 3.1.3. SpringBoard owns two small Mach
//  services that are not part of the GraphicsServices system-event path:
//
//    com.apple.springboard.watchdogserver
//        Raw Mach request/reply. Every request is answered with one payload
//        byte 0x01 (the reply header is built by hand; see IPCMachServices.m).
//
//    com.apple.SBUserNotification
//        Raw Mach receiver. The request body is an XML property list at
//        message offset 0x1C; parsed with CFPropertyListCreateFromXMLData and
//        handed to the delegate.
//
//  Both names are acquired with GSRegisterPurpleNamedPort(), resolved at
//  runtime with dlopen/dlsym on
//  /System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices.
//  The private framework is deliberately NOT linked.
//
//  IMPORTANT: this module does NOT check in or advertise
//  com.apple.springboard.services. That name is a MIG subsystem
//  (msgids 0x1E8480-0x1E84EE) and its schemas are unknown. Advertising a Mach
//  name without a matching reply path is worse than not advertising it: a
//  client's synchronous MIG call would block forever. A real handler is
//  required before the name is added back to the launchd job.
//
//  The launchd job must list the two service names above in its MachServices
//  dictionary; GSRegisterPurpleNamedPort() only checks in a name that launchd
//  already owns. If a name is absent, that single service is skipped and the
//  rest of the host still starts.
//

#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <mach/mach.h>

@class IPCMachServices;

@protocol IPCMachServicesDelegate <NSObject>
@optional

// notification is the parsed property list (normally an NSDictionary). It is
// owned by the Mach services host and is released as soon as this method
// returns; retain it if it is needed later.
- (void)machServices:(IPCMachServices *)services userNotification:(id)notification;

@end

@interface IPCMachServices : NSObject {
    id _delegate;                            // not retained
    BOOL _running;

    // Watchdog service. The raw names are kept so the receive rights can be
    // released in -stop; CFMachPortCreateWithPort() does not take ownership of
    // a pre-existing receive right.
    mach_port_t _watchdogMachPort;
    CFMachPortRef _watchdogPort;
    CFRunLoopSourceRef _watchdogSource;

    // com.apple.SBUserNotification.
    mach_port_t _userNotificationMachPort;
    CFMachPortRef _userNotificationPort;
    CFRunLoopSourceRef _userNotificationSource;
}

+ (IPCMachServices *)shared;

// Returns YES if at least one of the two services could be acquired and
// installed on the main run loop. A missing MachServices entry is logged and
// does not abort the other service.
- (BOOL)startWithDelegate:(id)delegate;

- (void)stop;

- (BOOL)isRunning;

@end
