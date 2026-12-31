/* A resize already delivered before a blocking terminal read must wake it.
   No timing race: raise returns only after the resize handler has run. Then
   what a terminal is put back to, and reads that are not to wait. */
#define _GNU_SOURCE
/* Only the system layer's poll and ppoll are redirected by the compile command. */
#undef poll
#undef ppoll
#include "sys/sys.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static volatile sig_atomic_t expired;
static int resize_at_poll;
int rune_test_poll(struct pollfd *fds, nfds_t n, int ms) {
    if (resize_at_poll) { resize_at_poll = 0; raise(SIGWINCH); }
    return poll(fds, n, ms);
}
/* The layer holds every signal back until it is in this call, so what is raised
   here comes in it. */
int rune_test_ppoll(struct pollfd *fds, nfds_t n, const struct timespec *left, const sigset_t *during) {
    if (resize_at_poll) { resize_at_poll = 0; raise(SIGWINCH); }
    return ppoll(fds, n, left, during);
}
static void timeout(int sig) { (void)sig; expired = 1; }
static void need(int ok, const char *why) {
    if (!ok) { fprintf(stderr, "FAIL resize read: %s\n", why); exit(1); }
}
static void wake(int fd) {
    char buf[16];
    expired = 0;
    alarm(2);
    int64_t got = sys_term_read(fd, buf, sizeof buf, -1, NULL);
    alarm(0);
    need(!expired && got == 0, "resize did not wake a read without keys");
}
static int opened(int *master) {
    *master = posix_openpt(O_RDWR | O_NOCTTY);
    need(*master >= 0 && grantpt(*master) == 0 && unlockpt(*master) == 0, "open PTY");
    return open(ptsname(*master), O_RDWR | O_NOCTTY);
}
static int echoes(int fd) {
    struct termios t;
    need(tcgetattr(fd, &t) == 0, "settings");
    return (t.c_lflag & ECHO) != 0;
}
static void echo(int fd, int on) {
    struct termios t;
    need(tcgetattr(fd, &t) == 0, "settings");
    t.c_lflag = on ? t.c_lflag | ECHO : t.c_lflag & ~(tcflag_t)ECHO;
    need(tcsetattr(fd, TCSANOW, &t) == 0, "set echo");
}
/* Each terminal goes back to what it was itself before it was entered. */
static void put_back(void) {
    int master[2], a = opened(&master[0]), b = opened(&master[1]);
    echo(a, 1);
    echo(b, 0);
    need(sys_term_enter(a, a, "", 0, 0, 0) == 0 && !echoes(a) && sys_term_leave(TERM_WAITS) == 0 && echoes(a), "put back");
    need(sys_term_enter(b, b, "", 0, 0, 0) == 0 && sys_term_leave(TERM_WAITS) == 0 && !echoes(b), "put back the second as it was");
    need(sys_term_enter(a, a, "", 0, 1, 0) == 0 && sys_term_enter(a, a, "", 0, 0, 0) == 0 &&
         sys_term_enter(b, b, "", 0, 0, 0) == 0 && echoes(a), "put back what another follows");
    need(sys_term_leave(TERM_WAITS) == 0 && !echoes(b), "put back the last");
    echo(a, 0);
    need(sys_term_enter(a, a, "", 0, 0, 0) == 0 && sys_term_leave(TERM_WAITS) == 0 && !echoes(a), "put back to what it is now");
    for (int i = 0; i < 2; i++) close(master[i]);
    close(a);
    close(b);
}
/* A signal ends the process though the terminal takes nothing (Ctrl-S). */
static void ends(void) {
    int master, fd = opened(&master), status = 0, over = 0;
    pid_t child = fork();
    need(child >= 0, "fork");
    if (child == 0) {
        if (sys_term_enter(fd, fd, "undo", 4, 0, 0) != 0 || tcflow(fd, TCOOFF) != 0) _exit(1);
        raise(SIGTERM);
        _exit(2);
    }
    for (int i = 0; i < 500 && !over; i++) { over = waitpid(child, &status, WNOHANG); if (!over) usleep(10000); }
    if (!over) kill(child, SIGKILL);
    need(over == child && WIFSIGNALED(status) && WTERMSIG(status) == SIGTERM, "end by a signal while the terminal is stopped");
    close(master);
    close(fd);
}
/* Neither an interrupt that came before the wait nor a descriptor whose reads
   do not wait keeps a read of a terminal. */
static void reads(void) {
    int master, fd = opened(&master);
    char buf[16];
    volatile int flag = 1;
    need(sys_read_fd(fd, buf, sizeof buf, &flag) == -1 && errno == EINTR, "interrupt before a read");
    flag = 0;
    need(fcntl(fd, F_SETFL, O_NONBLOCK) == 0 && sys_read_fd(fd, buf, sizeof buf, &flag) == -1 && errno == EAGAIN,
         "read that is not to wait");
    close(master);
    close(fd);
}
int main(void) {
    int master, fd = opened(&master);
    need(fd >= 0 && sys_term_enter(fd, fd, "", 0, 0, 0) == 0, "enter terminal");
    struct sigaction sa = {0};
    sa.sa_handler = timeout;
    sigemptyset(&sa.sa_mask);
    need(sigaction(SIGALRM, &sa, NULL) == 0, "catch timeout");
    int64_t before = sys_term_resizes();
    need(before >= 0, "start resize count");
    errno = EDOM;
    need(raise(SIGWINCH) == 0 && errno == EDOM, "resize handler changed errno");
    need(sys_term_resizes() != before, "resize was not counted before read");
    wake(fd);

    /* Inject at the actual wait boundary too: checking the counter just
       before poll would pass the first check but still lose this resize. */
    resize_at_poll = 1;
    wake(fd);
    need(!resize_at_poll, "wait boundary was not exercised");

    /* A burst must not block the handler even when its notification fills. */
    alarm(5);
    for (int i = 0; i < 100000; i++) raise(SIGWINCH);
    alarm(0);
    need(!expired, "resize burst blocked");
    wake(fd);

    /* A fork must not let its child consume the parent's notification. The
       child receives its own signal before its first terminal operation. */
    raise(SIGWINCH);
    pid_t child = fork();
    need(child >= 0, "fork");
    if (child == 0) { raise(SIGWINCH); wake(fd); _exit(0); }
    int status;
    need(waitpid(child, &status, 0) == child && WIFEXITED(status) && WEXITSTATUS(status) == 0, "child wake");
    wake(fd);

    /* Notifications are drained; ordinary input remains readable. */
    need(write(master, "x", 1) == 1, "write key");
    raise(SIGWINCH);
    wake(fd);
    char buf[16];
    need(sys_term_read(fd, buf, sizeof buf, 2000, NULL) == 1 && buf[0] == 'x', "key after resize");
    need(sys_term_read(fd, buf, sizeof buf, 0, NULL) == 0, "empty nonblocking read");
    need(sys_term_leave(TERM_WAITS) == 0, "leave terminal");
    close(fd); close(master);
    ends();
    reads();
    put_back();
    puts("PASS pending resize, burst, fork and input; terminals put back; reads that do not wait");
    return 0;
}
