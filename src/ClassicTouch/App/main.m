#import <UIKit/UIKit.h>
#include <string.h>
#include <signal.h>
#include <fcntl.h>
#include <unistd.h>
#include <time.h>

// iOS/launchd can restart SpringBoard on USB/charger/accessory transitions.
// That is an intentional system relaunch, not a shell crash. Mark it with the
// same .restart-requested marker the supervisor uses for enable/disable so a
// charger toggle does not accumulate crash-fallbacks.
static void IPCSigTerm(int sig) {
    (void)sig;
    char out[24];
    long now = (long)time(NULL);
    if (now <= 0) now = 1;
    char tmp[24];
    int n = 0;
    while (now > 0 && n < (int)sizeof(tmp)) {
        tmp[n++] = (char)('0' + (now % 10));
        now /= 10;
    }
    int i = 0;
    while (n > 0) out[i++] = tmp[--n];
    out[i++] = '\n';
    int fd = open("/var/mobile/Library/ClassicTouch/.restart-requested",
                  O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd >= 0) {
        ssize_t ignored = write(fd, out, (size_t)i);
        (void)ignored;
        close(fd);
    }
    _exit(0);
}

int main(int argc, char *argv[]) {
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];

    BOOL shell = NO;
    int i;
    for (i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--shell") == 0) { shell = YES; break; }
    }

    // Shell mode must use the stock principal class name so UIKit takes its
    // system-app path (EventPump + window server). Normal app mode keeps the
    // ClassicTouch principal.
    if (shell) {
        signal(SIGTERM, IPCSigTerm);
        signal(SIGINT, IPCSigTerm);
    }

    NSString *principal = shell ? @"SpringBoard" : @"IPCShellApplication";
    int rc = UIApplicationMain(argc, argv, principal, @"IPCAppDelegate");
    [pool release];
    return rc;
}
