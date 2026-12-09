// ioprobe — development-only IORegistry inspector for the 1G backlight path.
//
// Enumerates IOService instances, prints the class/name, and dumps properties
// for services whose class or name looks display/backlight/power related.
//
// Build with the 3.1.3 SDK (see tools/README.md) and run over SSH. Not shipped.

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
extern kern_return_t IOObjectGetClass(io_object_t object, char *className);
extern kern_return_t IORegistryEntryGetName(io_registry_entry_t entry, char *name);
extern kern_return_t IORegistryEntryCreateCFProperties(io_registry_entry_t entry,
                                                       CFMutableDictionaryRef *properties,
                                                       CFAllocatorRef allocator,
                                                       uint32_t options);
extern kern_return_t IORegistryEntrySetCFProperty(io_registry_entry_t entry,
                                                  CFStringRef key,
                                                  CFTypeRef value);
extern const mach_port_t kIOMasterPortDefault;

static int interesting(const char *s) {
    static const char *words[] = {
        "backlight", "brightness", "display", "lcd", "pmu", "power",
        "hid", "s5l", "framebuffer", "dock", "battery", NULL
    };
    char lower[256];
    size_t i;
    for (i = 0; s[i] && i < sizeof(lower) - 1; i++) {
        char c = s[i];
        lower[i] = (c >= 'A' && c <= 'Z') ? (char)(c - 'A' + 'a') : c;
    }
    lower[i] = 0;
    for (i = 0; words[i]; i++)
        if (strstr(lower, words[i])) return 1;
    return 0;
}

static void printProps(io_registry_entry_t service, const char *cls, const char *name) {
    CFMutableDictionaryRef props = NULL;
    if (IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0) != KERN_SUCCESS)
        return;
    if (!props) return;
    CFIndex count = CFDictionaryGetCount(props);
    printf("== %s / %s (%ld props) ==\n", cls, name, (long)count);
    CFStringRef desc = CFCopyDescription(props);
    if (desc) {
        char buf[8192];
        if (CFStringGetCString(desc, buf, sizeof(buf), kCFStringEncodingUTF8))
            printf("%s\n", buf);
        CFRelease(desc);
    }
    CFRelease(props);
}

int main(int argc, char **argv) {
    (void)argc; (void)argv;
    io_iterator_t it = 0;
    if (IOServiceGetMatchingServices(kIOMasterPortDefault,
                                     IOServiceMatching("IOService"), &it) != KERN_SUCCESS) {
        printf("matching failed\n");
        return 1;
    }
    io_object_t obj;
    int total = 0;
    while ((obj = IOIteratorNext(it))) {
        char cls[128] = {0}, name[128] = {0};
        IOObjectGetClass(obj, cls);
        IORegistryEntryGetName(obj, name);
        if (interesting(cls) || interesting(name)) {
            printProps(obj, cls, name);
            total++;
        }
        IOObjectRelease(obj);
    }
    IOObjectRelease(it);
    printf("printed %d services\n", total);
    return 0;
}
