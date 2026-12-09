// iodisplay — development-only display power probe for the 1G.
//
//   iodisplay state
//   iodisplay off
//   iodisplay on
//
// Uses the same private calls as CA::WindowServer::IOMFBDisplay::set_enabled:
//   IOMobileFramebufferGetMainDisplay(&fb)
//   IOMobileFramebufferRequestPowerChange(fb, 0/1)
// and prints the AppleH1CLCD power-management state before/after so the
// change can be verified without looking at the panel.

#include <stdio.h>
#include <string.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <CoreFoundation/CoreFoundation.h>

typedef mach_port_t io_object_t;
typedef mach_port_t io_iterator_t;
typedef mach_port_t io_service_t;
typedef mach_port_t io_registry_entry_t;

extern CFMutableDictionaryRef IOServiceMatching(const char *name);
extern kern_return_t IOServiceGetMatchingServices(mach_port_t master,
                                                  CFDictionaryRef matching,
                                                  io_iterator_t *existing);
extern io_object_t IOIteratorNext(io_iterator_t iterator);
extern kern_return_t IOObjectRelease(io_object_t object);
extern kern_return_t IORegistryEntryCreateCFProperties(io_registry_entry_t entry,
                                                       CFMutableDictionaryRef *properties,
                                                       CFAllocatorRef allocator,
                                                       uint32_t options);
extern kern_return_t IORegistryEntryGetName(io_registry_entry_t entry, char *name);
extern const mach_port_t kIOMasterPortDefault;

typedef kern_return_t (*GetMainFn)(CFTypeRef *display);
typedef kern_return_t (*PowerFn)(CFTypeRef display, uint32_t state);

static void printState(void) {
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMasterPortDefault,
                                     IOServiceMatching("AppleH1CLCD"), &it) != KERN_SUCCESS)
        return;
    io_service_t s;
    while ((s = IOIteratorNext(it))) {
        CFMutableDictionaryRef props = NULL;
        if (IORegistryEntryCreateCFProperties(s, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
            CFTypeRef pm = CFDictionaryGetValue(props, CFSTR("IOPowerManagement"));
            if (pm && CFGetTypeID(pm) == CFDictionaryGetTypeID()) {
                CFTypeRef cur = CFDictionaryGetValue((CFDictionaryRef)pm, CFSTR("CurrentPowerState"));
                CFTypeRef drv = CFDictionaryGetValue((CFDictionaryRef)pm, CFSTR("DriverPowerState"));
                int c = -1, d = -1;
                if (cur) CFNumberGetValue((CFNumberRef)cur, kCFNumberIntType, &c);
                if (drv) CFNumberGetValue((CFNumberRef)drv, kCFNumberIntType, &d);
                printf("AppleH1CLCD power current=%d driver=%d\n", c, d);
            }
            CFRelease(props);
        }
        IOObjectRelease(s);
    }
    IOObjectRelease(it);
}

static void *resolve(const char *name) {
    void *p = dlsym(RTLD_DEFAULT, name);
    if (!p) {
        void *h = dlopen("/System/Library/PrivateFrameworks/IOMobileFramebuffer.framework/IOMobileFramebuffer",
                         RTLD_LAZY);
        if (h) p = dlsym(h, name);
    }
    return p;
}

int main(int argc, char **argv) {
    GetMainFn getMain = (GetMainFn)resolve("IOMobileFramebufferGetMainDisplay");
    PowerFn power = (PowerFn)resolve("IOMobileFramebufferRequestPowerChange");
    if (!getMain || !power) {
        printf("symbols missing: getMain=%p power=%p\n", getMain, power);
        return 1;
    }
    printf("before: ");
    printState();

    if (argc >= 2 && (strcmp(argv[1], "off") == 0 || strcmp(argv[1], "on") == 0)) {
        CFTypeRef fb = NULL;
        kern_return_t rc = getMain(&fb);
        printf("getMain rc=%d fb=%p\n", (int)rc, fb);
        if (rc == KERN_SUCCESS && fb) {
            uint32_t state = (strcmp(argv[1], "on") == 0) ? 1 : 0;
            rc = power(fb, state);
            printf("power(%u) rc=%d\n", state, (int)rc);
            CFRelease(fb);
        }
    }

    printf("after: ");
    printState();
    return 0;
}
