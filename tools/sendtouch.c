// sendtouch — development-only GSEvent/HID validation utility.
//
// This tool is not installed by either deb. Build it with the 3.1.3 SDK, copy
// it to /tmp on the device and run it over SSH while validating input plumbing.
// It sends synthetic system events; never ship it in a package.
//
// Modes:
//   sendtouch tap <bundle> <x> <y>
//   sendtouch phase <bundle> <x> <y> <phase>
//   sendtouch button <type>            // simple GSEvent via GSSendSystemEvent
//   sendtouch systemphase <x> <y> <phase>
//
// Record layout from SpringBoard 3.1.3 sub_411CC + GraphicsServices __GSSendEvent:
//   +0x00 type (0xBB9 touch), +0x10 x, +0x14 y,
//   +0x30 payload length (0x24 + 24 per finger),
//   +0x34 payload: phase at +0x00, finger count +0x06/+0x21,
//                  24-byte finger at +0x24 (x +0x0C, y +0x10).

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <dlfcn.h>
#include <mach/mach.h>
#include <sys/time.h>

typedef struct __GSEvent *GSEventRef;
typedef mach_port_t (*CopyPortFn)(const char *);
typedef mach_port_t (*SystemPortFn)(void);
typedef int (*SendEventFn)(GSEventRef, mach_port_t);
typedef int (*SendSystemFn)(GSEventRef);

typedef struct {
    unsigned int type;        // +0x00
    unsigned int subtype;     // +0x04
    float startX;             // +0x08
    float startY;             // +0x0C
    float x;                  // +0x10
    float y;                  // +0x14
    unsigned int state;       // +0x18
    unsigned int timestamp;   // +0x1C
    unsigned int context;     // +0x20
    unsigned int handInfo;    // +0x24
    unsigned int field28;     // +0x28
    unsigned int field2C;     // +0x2C
    unsigned int payloadLength;// +0x30
    unsigned char payload[0x24 + 24]; // +0x34
} TouchRecord;

static void fillTouch(TouchRecord *r, mach_port_t port, unsigned ctx, float x, float y, int phase, unsigned p4, unsigned p6, unsigned flags, unsigned handInfo) {
    (void)port;
    memset(r, 0, sizeof(*r));
    r->type = 0xBB9;
    r->startX = x;
    r->startY = y;
    r->x = x;
    r->y = y;
    r->state = (phase == 1) ? 6 : 0;
    struct timeval tv; gettimeofday(&tv, NULL);
    r->timestamp = (unsigned)(tv.tv_sec * 1000000ULL + tv.tv_usec);
    r->context = ctx;
    r->handInfo = handInfo;
    r->field2C = 0x2a3;
    r->payloadLength = 0x3C;
    r->payload[0x00] = (unsigned char)phase;
    *(unsigned int *)(r->payload + 0x04) = p4;
    *(unsigned short *)(r->payload + 0x06) = p6;
    r->payload[0x21] = 1;
    unsigned char *f = r->payload + 0x24;
    f[0x00] = 2;   // path index
    f[0x01] = 2;   // identity
    f[0x02] = flags; // flags
    *(float *)(f + 0x0C) = x;
    *(float *)(f + 0x10) = y;
    *(unsigned int *)(f + 0x14) = handInfo;
}

int main(int argc, char **argv) {
    void *h = dlopen("/System/Library/PrivateFrameworks/GraphicsServices.framework/GraphicsServices", RTLD_LAZY);
    if (!h) { fprintf(stderr, "no GraphicsServices\n"); return 1; }
    CopyPortFn copyPort = (CopyPortFn)dlsym(h, "GSCopyPurpleNamedPort");
    SystemPortFn systemPort = (SystemPortFn)dlsym(h, "GSGetPurpleSystemEventPort");
    SendEventFn sendEvent = (SendEventFn)dlsym(h, "GSSendEvent");
    SendSystemFn sendSystem = (SendSystemFn)dlsym(h, "GSSendSystemEvent");
    if (!copyPort || !systemPort || !sendEvent || !sendSystem) {
        fprintf(stderr, "missing symbols\n"); return 1;
    }

    const char *mode = argc > 1 ? argv[1] : "tap";

    if (strcmp(mode, "button") == 0) {
        unsigned type = argc > 2 ? (unsigned)strtoul(argv[2], NULL, 0) : 1000;
        TouchRecord r;
        memset(&r, 0, sizeof(r));
        r.type = type;
        r.payloadLength = 0;
        if (sendSystem((GSEventRef)&r) != 0) fprintf(stderr, "send failed\n");
        printf("sent system button type=%u\n", type);
        return 0;
    }

    if (strcmp(mode, "systemphase") == 0) {
        float x = argc > 2 ? (float)atof(argv[2]) : 160.0f;
        float y = argc > 3 ? (float)atof(argv[3]) : 240.0f;
        int phase = argc > 4 ? atoi(argv[4]) : 1;
        TouchRecord r;
        fillTouch(&r, systemPort(), argc > 5 ? (unsigned)strtoul(argv[5], NULL, 0) : 1, x, y, phase,
                  argc > 6 ? (unsigned)strtoul(argv[6], NULL, 0) : ((phase == 6) ? 1 : 0x10001),
                  argc > 7 ? (unsigned)strtoul(argv[7], NULL, 0) : ((phase == 6) ? 0 : 1),
                  argc > 8 ? (unsigned)strtoul(argv[8], NULL, 0) : ((phase == 1) ? 3 : ((phase == 6) ? 0 : 1)),
                  argc > 9 ? (unsigned)strtoul(argv[9], NULL, 0) : 0x2b7020);
        if (sendSystem((GSEventRef)&r) != 0) fprintf(stderr, "send failed\n");
        printf("sent system phase=%d at %.0f,%.0f ctx=%u\n", phase, x, y, r.context);
        return 0;
    }

    const char *bundle = argc > 2 ? argv[2] : "com.n4vxn.classictouch";
    float x = argc > 3 ? (float)atof(argv[3]) : 160.0f;
    float y = argc > 4 ? (float)atof(argv[4]) : 240.0f;
    mach_port_t port = copyPort(bundle);
    if (!port) { fprintf(stderr, "no event port for %s\n", bundle); return 1; }

    if (strcmp(mode, "phase") == 0) {
        int phase = argc > 5 ? atoi(argv[5]) : 1;
        TouchRecord r;
        fillTouch(&r, port, 1, x, y, phase, 1, 0, 1, 0x2b7020);
        if (sendEvent((GSEventRef)&r, port) != 0) fprintf(stderr, "send failed\n");
        printf("sent phase=%d at %.0f,%.0f port=%u\n", phase, x, y, (unsigned)port);
        return 0;
    }

    TouchRecord r;
    fillTouch(&r, port, 1, x, y, 0, 0x10001, 1, 1, 0x2b7020);
    sendEvent((GSEventRef)&r, port);
    usleep(30000);
    fillTouch(&r, port, 1, x, y + 1.0f, 6, 1, 0, 0, 0x2b7020);
    sendEvent((GSEventRef)&r, port);
    usleep(30000);
    fillTouch(&r, port, 1, x, y, 1, 0x10001, 1, 3, 0x2b7020);
    sendEvent((GSEventRef)&r, port);
    printf("sent tap at %.0f,%.0f\n", x, y);
    return 0;
}
