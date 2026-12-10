// ipaddr — development helper: print non-loopback IPv4 interfaces.
#include <stdio.h>
#include <string.h>
#include <ifaddrs.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <sys/socket.h>

int main(void) {
    struct ifaddrs *list = NULL;
    if (getifaddrs(&list) != 0) {
        printf("getifaddrs failed\n");
        return 1;
    }
    struct ifaddrs *p;
    for (p = list; p; p = p->ifa_next) {
        if (!p->ifa_addr || p->ifa_addr->sa_family != AF_INET) continue;
        const char *n = p->ifa_name;
        if (strncmp(n, "lo", 2) == 0) continue;
        struct sockaddr_in *sin = (struct sockaddr_in *)p->ifa_addr;
        char buf[64];
        if (!inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf))) continue;
        printf("%s %s\n", n, buf);
    }
    freeifaddrs(list);
    return 0;
}
