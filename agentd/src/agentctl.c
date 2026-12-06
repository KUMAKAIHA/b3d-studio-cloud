// Tiny test client for agentd's unix socket line protocol.
// usage: agentctl <sock> <command> [payload...]
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <poll.h>

static int send_line(int fd, const char* s) {
    size_t n = strlen(s), off = 0;
    while (off < n) { ssize_t w = write(fd, s + off, n - off); if (w <= 0) return -1; off += (size_t)w; }
    return 0;
}

int main(int argc, char** argv) {
    if (argc < 3) { fprintf(stderr, "usage: %s <sock> <cmd> [payload]\n", argv[0]); return 2; }
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd < 0) { perror("socket"); return 1; }
    struct sockaddr_un a; memset(&a, 0, sizeof a);
    a.sun_family = AF_UNIX;
    snprintf(a.sun_path, sizeof a.sun_path, "%s", argv[1]);
    if (connect(fd, (struct sockaddr*)&a, sizeof a) < 0) { perror("connect"); return 1; }

    char line[65536];
    snprintf(line, sizeof line, "1\t%s\t%s\n", argv[2], argc > 3 ? argv[3] : "");
    send_line(fd, line);

    // Optional 4th arg = seconds to keep listening after our reply landed.
    int linger = (argc > 4) ? atoi(argv[4]) : 0;
    // Events (lines starting with "-\t") arrive interleaved with our reply.
    // Print everything, then exit once the line for id "1" has been seen.
    char buf[65536];
    char acc[262144];
    size_t used = 0;
    int seen = 0;
    time_t deadline = time(NULL) + (linger > 0 ? linger + 15 : 15);
    for (;;) {
        if (linger > 0 && seen) {
            if (time(NULL) >= deadline) break;
        } else if (time(NULL) >= deadline) break;
        struct pollfd pf; pf.fd = fd; pf.events = POLLIN; pf.revents = 0;
        int pr = poll(&pf, 1, 400);
        if (pr == 0) continue;          // idle tick: loop re-checks the deadline
        if (pr < 0) break;
        ssize_t n = read(fd, buf, sizeof buf - 1);
        if (n <= 0) break;
        buf[n] = 0;
        if (used + (size_t)n < sizeof acc - 1) { memcpy(acc + used, buf, (size_t)n); used += (size_t)n; acc[used] = 0; }
        fputs(buf, stdout);
        if (strstr(acc, "\n1\tok\t") || strstr(acc, "\n1\terr\t") ||
            strncmp(acc, "1\tok\t", 5) == 0 || strncmp(acc, "1\terr\t", 6) == 0)
            { seen = 1; if (linger <= 0) break; deadline = time(NULL) + linger; }
    }
    return 0;
}
