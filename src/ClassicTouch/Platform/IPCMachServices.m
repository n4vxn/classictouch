//
//  IPCMachServices.m
//  ClassicTouch
//
//  iOS 3.1.3, armv6, manual retain/release. No ARC, no private-framework link.
//

#import "IPCMachServices.h"

#import <dlfcn.h>
#import <mach/mach_error.h>
#import <string.h>

#if defined(__has_feature)
# if __has_feature(objc_arc)
#  error "IPCMachServices must be compiled without ARC (iOS 3.1.3 target)"
# endif
#endif

// The launchd MachServices names. Do NOT add com.apple.springboard.services
// here: it is a MIG subsystem whose schemas are unknown, and a checked-in but
// silent server makes synchronous clients block forever.
static const char *const kIPCMachWatchdogServiceName =
    "com.apple.springboard.watchdogserver";
static const char *const kIPCMachUserNotificationServiceName =
    "com.apple.SBUserNotification";

// SBUserNotification request layout: the XML plist starts immediately after
// this offset from the start of the received Mach header.
#define kIPCMachUserNotificationPayloadOffset 0x1Cu

// One byte 0x01 in a four-byte, word-aligned Mach body.
typedef struct {
    mach_msg_header_t header;
    unsigned char body[4];
} IPCMachWatchdogReply;

// GSRegisterPurpleNamedPort lives in the private GraphicsServices framework.
// Resolving it with dlsym keeps the private framework out of the link line.
typedef mach_port_t (*IPCMachRegisterPurplePortFn)(const char *name);

static void *IPCMachGraphicsServicesHandle(void) {
    static void *handle = NULL;
    if (handle == NULL) {
        handle = dlopen("/System/Library/PrivateFrameworks/"
                        "GraphicsServices.framework/GraphicsServices",
                        RTLD_LAZY);
        if (handle == NULL)
            NSLog(@"ClassicTouch: cannot open GraphicsServices (%s)", dlerror());
    }
    return handle;
}

static mach_port_t IPCMachAcquireNamedPort(const char *name) {
    void *handle = IPCMachGraphicsServicesHandle();
    if (handle == NULL) return MACH_PORT_NULL;

    IPCMachRegisterPurplePortFn registerPort =
        (IPCMachRegisterPurplePortFn)dlsym(handle, "GSRegisterPurpleNamedPort");
    if (registerPort == NULL) {
        NSLog(@"ClassicTouch: GraphicsServices has no "
              @"GSRegisterPurpleNamedPort (%s)", dlerror());
        return MACH_PORT_NULL;
    }

    mach_port_t port = registerPort(name);
    if (port == MACH_PORT_NULL) {
        NSLog(@"ClassicTouch: %s is not in the launchd MachServices list", name);
        return MACH_PORT_NULL;
    }
    return port;
}

@interface IPCMachServices (Private)
- (BOOL)installPort:(mach_port_t)port
           callback:(CFMachPortCallBack)callback
            outPort:(CFMachPortRef *)outPort
          outSource:(CFRunLoopSourceRef *)outSource;
- (void)detachPort:(CFMachPortRef *)portRef
            source:(CFRunLoopSourceRef *)sourceRef
          machPort:(mach_port_t)machPort;
- (void)handleWatchdogMessage:(mach_msg_header_t *)request;
- (void)handleUserNotificationMessage:(mach_msg_header_t *)request
                                 size:(CFIndex)size;
@end

static void IPCMachWatchdogCallout(CFMachPortRef port, void *msg,
                                   CFIndex size, void *info) {
    (void)port;
    (void)size;
    IPCMachServices *services = (IPCMachServices *)info;
    [services handleWatchdogMessage:(mach_msg_header_t *)msg];
}

static void IPCMachUserNotificationCallout(CFMachPortRef port, void *msg,
                                           CFIndex size, void *info) {
    (void)port;
    IPCMachServices *services = (IPCMachServices *)info;
    [services handleUserNotificationMessage:(mach_msg_header_t *)msg size:size];
}

static IPCMachServices *gIPCMachServices = nil;

@implementation IPCMachServices

+ (IPCMachServices *)shared {
    if (gIPCMachServices == nil)
        gIPCMachServices = [[IPCMachServices alloc] init];
    return gIPCMachServices;
}

- (id)init {
    self = [super init];
    if (self) {
        _delegate = nil;
        _running = NO;

        _watchdogMachPort = MACH_PORT_NULL;
        _watchdogPort = NULL;
        _watchdogSource = NULL;

        _userNotificationMachPort = MACH_PORT_NULL;
        _userNotificationPort = NULL;
        _userNotificationSource = NULL;
    }
    return self;
}

- (void)dealloc {
    [self stop];
    [super dealloc];
}

- (BOOL)isRunning {
    return _running;
}

#pragma mark - Lifecycle

- (BOOL)startWithDelegate:(id)delegate {
    _delegate = delegate;
    if (_running) return YES;

    BOOL started = NO;

    // The watchdog service is a plain request/reply protocol; every message is
    // answered with 0x01 (see -handleWatchdogMessage:).
    mach_port_t watchdog = IPCMachAcquireNamedPort(kIPCMachWatchdogServiceName);
    if (watchdog != MACH_PORT_NULL) {
        if ([self installPort:watchdog
                     callback:IPCMachWatchdogCallout
                      outPort:&_watchdogPort
                    outSource:&_watchdogSource]) {
            _watchdogMachPort = watchdog;
            started = YES;
        } else {
            // installPort: did not take ownership on failure.
            mach_port_mod_refs(mach_task_self(), watchdog,
                               MACH_PORT_RIGHT_RECEIVE, -1);
        }
    }

    // Raw notification receiver. The plist is parsed and forwarded to the
    // delegate; this service has no reply.
    mach_port_t notification =
        IPCMachAcquireNamedPort(kIPCMachUserNotificationServiceName);
    if (notification != MACH_PORT_NULL) {
        if ([self installPort:notification
                     callback:IPCMachUserNotificationCallout
                      outPort:&_userNotificationPort
                    outSource:&_userNotificationSource]) {
            _userNotificationMachPort = notification;
            started = YES;
        } else {
            mach_port_mod_refs(mach_task_self(), notification,
                               MACH_PORT_RIGHT_RECEIVE, -1);
        }
    }

    _running = started;
    return started;
}

- (void)stop {
    [self detachPort:&_watchdogPort
              source:&_watchdogSource
            machPort:_watchdogMachPort];
    _watchdogMachPort = MACH_PORT_NULL;

    [self detachPort:&_userNotificationPort
              source:&_userNotificationSource
            machPort:_userNotificationMachPort];
    _userNotificationMachPort = MACH_PORT_NULL;

    _delegate = nil;
    _running = NO;
}

#pragma mark - CFMachPort plumbing

- (BOOL)installPort:(mach_port_t)port
           callback:(CFMachPortCallBack)callback
            outPort:(CFMachPortRef *)outPort
          outSource:(CFRunLoopSourceRef *)outSource {
    if (port == MACH_PORT_NULL) return NO;

    CFMachPortContext context;
    memset(&context, 0, sizeof(context));
    context.version = 0;
    context.info = self;
    // No retain/release callbacks: the singleton outlives the ports and -stop
    // tears them down explicitly.

    CFMachPortRef machPort = CFMachPortCreateWithPort(kCFAllocatorDefault,
                                                      port, callback,
                                                      &context, NULL);
    if (machPort == NULL) {
        NSLog(@"ClassicTouch: CFMachPortCreateWithPort(0x%x) failed",
              (unsigned)port);
        return NO;
    }

    CFRunLoopSourceRef source =
        CFMachPortCreateRunLoopSource(kCFAllocatorDefault, machPort, 0);
    if (source == NULL) {
        NSLog(@"ClassicTouch: CFMachPortCreateRunLoopSource(0x%x) failed",
              (unsigned)port);
        CFMachPortInvalidate(machPort);
        CFRelease(machPort);
        return NO;
    }

    // Always deliver on the main run loop: the delegate may touch UIKit.
    CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
    *outPort = machPort;
    *outSource = source;
    return YES;
}

- (void)detachPort:(CFMachPortRef *)portRef
            source:(CFRunLoopSourceRef *)sourceRef
          machPort:(mach_port_t)machPort {
    if (sourceRef != NULL && *sourceRef != NULL) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), *sourceRef,
                              kCFRunLoopCommonModes);
        CFRunLoopSourceInvalidate(*sourceRef);
        CFRelease(*sourceRef);
        *sourceRef = NULL;
    }

    if (portRef != NULL && *portRef != NULL) {
        CFMachPortInvalidate(*portRef);
        CFRelease(*portRef);
        *portRef = NULL;
    }

    // CFMachPortCreateWithPort() does not consume the receive right that
    // GSRegisterPurpleNamedPort() returned; drop it here. Releasing the last
    // receive ref also discards any queued requests.
    if (machPort != MACH_PORT_NULL) {
        kern_return_t kr = mach_port_mod_refs(mach_task_self(), machPort,
                                              MACH_PORT_RIGHT_RECEIVE, -1);
        if (kr != KERN_SUCCESS) {
            NSLog(@"ClassicTouch: release of receive right 0x%x failed: %s",
                  (unsigned)machPort, mach_error_string(kr));
        }
    }
}

#pragma mark - Watchdog server

- (void)handleWatchdogMessage:(mach_msg_header_t *)request {
    if (request == NULL) return;

    // The kernel rewrites the header before delivery: msgh_local_port is the
    // port the request arrived on (our service port), and msgh_remote_port is
    // the sender's reply port. A reply must therefore be addressed to
    // msgh_remote_port; addressing msgh_local_port would queue the reply on
    // our own service port and loop.
    mach_msg_type_name_t replyType = MACH_MSGH_BITS_REMOTE(request->msgh_bits);
    mach_port_t replyPort = request->msgh_remote_port;

    // One-way request: no reply port was supplied. Nothing to answer, and the
    // client is not waiting.
    if (replyType == MACH_MSGH_BITS_ZERO ||
        replyPort == MACH_PORT_NULL ||
        replyPort == MACH_PORT_DEAD) {
        return;
    }

    IPCMachWatchdogReply reply;
    memset(&reply, 0, sizeof(reply));
    reply.header.msgh_bits =
        MACH_MSGH_BITS(MACH_MSG_TYPE_COPY_SEND, MACH_MSG_TYPE_MAKE_SEND);
    reply.header.msgh_size =
        (mach_msg_size_t)(sizeof(mach_msg_header_t) + 4);
    reply.header.msgh_remote_port = replyPort;
    reply.header.msgh_local_port = MACH_PORT_NULL;
    reply.header.msgh_id = request->msgh_id + 100;
    reply.body[0] = 0x01;

    kern_return_t kr = mach_msg(&reply.header,
                                MACH_SEND_MSG,
                                reply.header.msgh_size,
                                0,
                                MACH_PORT_NULL,
                                MACH_MSG_TIMEOUT_NONE,
                                MACH_PORT_NULL);
    if (kr != KERN_SUCCESS) {
        NSLog(@"ClassicTouch: watchdog reply to 0x%x failed: %s (%d)",
              (unsigned)replyPort, mach_error_string(kr), kr);
    }

    // The reply-port right arrived with the request. COPY_SEND copied it, so
    // the original reference is still ours; drop it to avoid leaking a send
    // right per watchdog poll.
    mach_port_deallocate(mach_task_self(), replyPort);
}

#pragma mark - User notification receiver

- (void)handleUserNotificationMessage:(mach_msg_header_t *)request
                                 size:(CFIndex)size {
    if (request == NULL) return;

    mach_msg_size_t messageSize = request->msgh_size;
    // Defend against a truncated receive (the CFMachPort run-loop source uses
    // a bounded buffer): never read past the bytes actually delivered.
    if (size > 0 && (CFIndex)messageSize > size)
        messageSize = (mach_msg_size_t)size;

    if (messageSize <= kIPCMachUserNotificationPayloadOffset) {
        NSLog(@"ClassicTouch: SBUserNotification message too short (%u)",
              (unsigned)messageSize);
        return;
    }

    mach_msg_size_t payloadLength =
        messageSize - kIPCMachUserNotificationPayloadOffset;
    const UInt8 *payload =
        ((const UInt8 *)request) + kIPCMachUserNotificationPayloadOffset;

    // Mach rounds msgh_size up to a word, so the XML document can be followed
    // by up to three zero bytes. XML cannot contain NUL, so strip that padding
    // before handing the exact plist bytes to CF.
    while (payloadLength > 0 && payload[payloadLength - 1] == 0)
        payloadLength--;

    if (payloadLength == 0) return;

    CFDataRef data = CFDataCreate(kCFAllocatorDefault, payload,
                                  (CFIndex)payloadLength);
    if (data == NULL) return;

    CFStringRef error = NULL;
    CFPropertyListRef plist =
        CFPropertyListCreateFromXMLData(kCFAllocatorDefault, data,
                                        kCFPropertyListImmutable, &error);
    CFRelease(data);

    if (error != NULL) {
        NSLog(@"ClassicTouch: SBUserNotification plist error: %@",
              (NSString *)error);
        CFRelease(error);
    }

    if (plist != NULL) {
        id<IPCMachServicesDelegate> delegate =
            (id<IPCMachServicesDelegate>)_delegate;
        if (delegate != nil &&
            [delegate respondsToSelector:@selector(machServices:userNotification:)]) {
            [delegate machServices:self userNotification:(id)plist];
        }
        CFRelease(plist);
    }

    // The notification has no reply, but if the sender attached a reply-port
    // right, drop the copy that came with the message.
    mach_port_t replyPort = request->msgh_remote_port;
    if (replyPort != MACH_PORT_NULL && replyPort != MACH_PORT_DEAD)
        mach_port_deallocate(mach_task_self(), replyPort);
}

@end
