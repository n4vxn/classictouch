// iobl — development-only PMU backlight reader/writer for the 1G.
//
//   iobl get
//   iobl set <0-127>
//
// Finds the ApplePCF50635PMUBacklight service and reads/writes the
// IODisplayParameters -> brightness -> value parameter. Used to determine
// whether the PMU backlight is actually at 0 when the shell blanks.

#include <stdio.h>
#include <stdlib.h>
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
extern kern_return_t IORegistryEntryCreateCFProperties(io_registry_entry_t entry,
                                                       CFMutableDictionaryRef *properties,
                                                       CFAllocatorRef allocator,
                                                       uint32_t options);
extern kern_return_t IORegistryEntrySetCFProperty(io_registry_entry_t entry,
                                                  CFStringRef key,
                                                  CFTypeRef value);
extern const mach_port_t kIOMasterPortDefault;

static io_service_t findBacklight(void) {
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMasterPortDefault,
                                     IOServiceMatching("ApplePCF50635PMUBacklight"),
                                     &it) != KERN_SUCCESS)
        return 0;
    io_service_t s = IOIteratorNext(it);
    IOObjectRelease(it);
    return s;
}

static int readValue(io_service_t s) {
    CFMutableDictionaryRef props = NULL;
    int value = -1;
    if (IORegistryEntryCreateCFProperties(s, &props, kCFAllocatorDefault, 0) != KERN_SUCCESS || !props)
        return -1;
    CFTypeRef params = CFDictionaryGetValue(props, CFSTR("IODisplayParameters"));
    if (params && CFGetTypeID(params) == CFDictionaryGetTypeID()) {
        CFTypeRef brightness = CFDictionaryGetValue((CFDictionaryRef)params, CFSTR("brightness"));
        if (brightness && CFGetTypeID(brightness) == CFDictionaryGetTypeID()) {
            CFTypeRef v = CFDictionaryGetValue((CFDictionaryRef)brightness, CFSTR("value"));
            if (v && CFGetTypeID(v) == CFNumberGetTypeID())
                CFNumberGetValue((CFNumberRef)v, kCFNumberIntType, &value);
        }
    }
    CFRelease(props);
    return value;
}

static int writeValue(io_service_t s, int value) {
    CFMutableDictionaryRef brightness = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0, &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks);
    CFMutableDictionaryRef params = CFDictionaryCreateMutable(
        kCFAllocatorDefault, 0, &kCFTypeDictionaryKeyCallBacks,
        &kCFTypeDictionaryValueCallBacks);
    CFNumberRef n = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &value);
    CFDictionarySetValue(brightness, CFSTR("value"), n);
    CFDictionarySetValue(params, CFSTR("brightness"), brightness);
    kern_return_t rc = IORegistryEntrySetCFProperty(s, CFSTR("IODisplayParameters"), params);
    CFRelease(n);
    CFRelease(brightness);
    CFRelease(params);
    printf("set rc=%d\n", (int)rc);
    return rc == KERN_SUCCESS ? 0 : 1;
}

int main(int argc, char **argv) {
    io_service_t s = findBacklight();
    if (!s) {
        printf("backlight service not found\n");
        return 1;
    }
    if (argc >= 2 && strcmp(argv[1], "set") == 0 && argc >= 3) {
        int v = atoi(argv[2]);
        if (v < 0) v = 0;
        if (v > 127) v = 127;
        writeValue(s, v);
    }
    printf("brightness=%d\n", readValue(s));
    IOObjectRelease(s);
    return 0;
}
