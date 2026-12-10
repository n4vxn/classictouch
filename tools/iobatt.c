// iobatt — read ApplePCF50635PMUPowerSource battery properties.
// Development tool for the 1G. Build with the 3.1.3 SDK, run as root.

#include <stdio.h>
#include <string.h>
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
extern CFTypeRef IORegistryEntryCreateCFProperty(io_registry_entry_t entry,
                                                 CFStringRef key,
                                                 CFAllocatorRef allocator,
                                                 uint32_t options);
extern const mach_port_t kIOMasterPortDefault;

static const char *keys[] = {
    "CurrentCapacity", "MaxCapacity", "DesignCapacity", "AbsoluteCapacity",
    "Voltage", "Current", "InstantCurrent", "Amperage", "InstantAmperage",
    "Temperature", "CycleCount", "BatteryStatus", "Status", "FullyCharged",
    "IsCharging", "ExternalConnected", "TimeRemaining", "Capacity",
    "BatteryData", "PowerSourceState", "Type", "Name", NULL
};

int main(void) {
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMasterPortDefault,
                                     IOServiceMatching("ApplePCF50635PMUPowerSource"),
                                     &it) != KERN_SUCCESS) {
        printf("no service\n");
        return 1;
    }
    io_service_t s = IOIteratorNext(it);
    if (!s) { printf("no instance\n"); return 1; }
    int i;
    for (i = 0; keys[i]; i++) {
        CFStringRef key = CFStringCreateWithCString(kCFAllocatorDefault, keys[i],
                                                    kCFStringEncodingUTF8);
        CFTypeRef v = IORegistryEntryCreateCFProperty(s, key, kCFAllocatorDefault, 0);
        CFRelease(key);
        if (!v) continue;
        CFStringRef d = CFCopyDescription(v);
        char buf[2048];
        buf[0] = 0;
        if (d) {
            CFStringGetCString(d, buf, sizeof(buf), kCFStringEncodingUTF8);
            CFRelease(d);
        }
        printf("%s = %s\n", keys[i], buf);
        CFRelease(v);
    }
    IOObjectRelease(s);
    IOObjectRelease(it);
    return 0;
}
