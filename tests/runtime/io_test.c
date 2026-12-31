/* Operations that wait, by their interface alone (runtime/io_ops.h): what a
   backend has to answer, run on the one that --backend names, or the first
   that the system gives. Every address is the loopback's or a file's in the
   directory it runs in, which it leaves as it was (on Windows, one of its own
   on Windows' disk).

     io_test [--backend NAME] [--old] [--only TEST] [--list]
     io_test [--backend NAME] --count WHAT N     one thing so many times, for a measure from outside: timer,
                                                 read, helped-read, echo, wake, serve:C, serve-tried:C, serve-lazy:C
     io_test --ask PORT C N                      the client of --count serve:C
     io_test [--backend NAME] --late NS N        how late N sleeps of NS nanoseconds end: a report
     io_test --child                             a child that ends once its standard input does
     io_test [--backend NAME] --echo             one that says what it hears there, by operations
     io_test [--backend NAME] --terminal         one whose standard descriptors are a terminal

   --old: on Linux, without the calls of the system that not every version of
   it has, or lets a program make. `uring` on a system that gives no ring
   passes, and says so.

   A backend that makes its calls in place has nothing in flight but what a
   helper has, and is not asked what needs more. Nor is any asked whether an
   operation is over as it is submitted, or later, where the interface leaves
   that to it. */
#define _XOPEN_SOURCE 700   /* setitimer */
#define _DEFAULT_SOURCE     /* syscall */
#include "io_ops.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if defined(__linux__)
#include <stddef.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#endif
#if defined(_WIN32)
#include <windows.h>
#include <fcntl.h>
#include <io.h>
#endif
#if !defined(_WIN32) && !defined(NO_SIGNALS)
#define UNIX 1
#include <pthread.h>
#include <signal.h>
#include <spawn.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>
#else
#define UNIX 0
#endif

static int fails;   /* atomic */
#define FAIL(...) do { printf("FAIL "); printf(__VA_ARGS__); printf(" (%s:%d)\n", __FILE__, __LINE__); fflush(stdout); \
                       __atomic_add_fetch(&fails, 1, __ATOMIC_SEQ_CST); } while (0)
#define CHECK(what, cond) do { if (!(cond)) FAIL("%s: %s", running, what); } while (0)
#define SAME(what, got, want) do { int64_t g_ = (got), w_ = (want); \
    if (g_ != w_) FAIL("%s: %s: %lld, not %lld", running, what, (long long)g_, (long long)w_); } while (0)
#define MS INT64_C(1000000)

static const char *running = "", *backend, *self;
static IoHub *hub;
static Io *io;

/* io_submit, for all that follows: a record that is under way is not begun
   again. Where a check before it has failed (a mutant's, say) it may be, and
   then the queue of a ring goes round in a circle: 256 requests a call for the
   ten seconds that a test waits, each with memory of the kernel's, which no
   limit of the process counts, until the machine has none left */
static int begins(Io *c, IoOp *op, int line) {
    if (op->state != 0) { FAIL("%s: a record that is under way is begun again, at line %d", running, line); exit(1); }
    return io_submit(c, op);
}
#define io_submit(c, op) begins(c, op, __LINE__)

/* a context, once the system gives one: the memory of a ring that is gone
   counts against its user's limit for a while yet */
static Io *context(IoHub *h) {
    Io *c;
    for (int i = 0; !(c = io_new(h, NULL)) && errno == ENOMEM && i < 3000; i++) sys_time_sleep(10000);
    if (!c) { FAIL("no context: %s", strerror(errno)); exit(1); }
    return c;
}

static int flies(void) { return strcmp(io_backend(io), "place") != 0; }
/* who asked first is served first, which these do and nobody is promised; the
   ring does where nothing has come yet when the last of them asks */
static int orderly(void) { return strcmp(io_backend(io), "epoll") == 0 || strcmp(io_backend(io), "port") == 0; }

/* ---- what the tests are written with */
static IoOp *op_on(int kind, int h, int64_t room) {
    IoOp *op = io_op(io, kind, room);
    if (!op) { FAIL("no memory"); exit(1); }
    op->h = h;
    return op;
}
/* what was over while another of io's was waited for (whole) */
static IoOp *aside[64];
static int asides;
/* the next that is over, waiting for ten seconds at most */
static IoOp *next_on(Io *c) {
    int64_t until = io_now(c) + 10000 * MS;
    if (c == io && asides > 0) {
        IoOp *op = aside[0];
        memmove(aside, aside + 1, (size_t)--asides * sizeof *aside);
        return op;
    }
    for (;;) {
        IoOp *op = io_take(c);
        if (op) return op;
        if (io_wait(c, until) & IO_ELAPSED) { FAIL("%s: nothing is over after ten seconds", running); exit(1); }
    }
}
static IoOp *next(void) { return next_on(io); }
/* op, in flight, until it is over; what is over before it is kept for next */
static IoOp *until_over(IoOp *op) {
    int n = asides;
    for (int i = 0; i < n; i++) { IoOp *got = next(); if (got == op) return op; aside[asides++] = got; }
    for (asides = 0;;) {
        IoOp *got = next();
        if (got == op) { asides = n; return op; }
        if (n == (int)(sizeof aside / sizeof *aside)) { FAIL("%s: too much is over", running); exit(1); }
        aside[n++] = got;
    }
}
/* op, submitted, until it is over */
static int64_t whole(IoOp *op) {
    if (!io_submit(io, op)) until_over(op);
    return op->result;
}
/* a receive of n bytes at most that has no buffer until something comes */
static IoOp *lazy_on(int h, int64_t n, int how) {
    IoOp *op = op_on(IO_RECV, h, 0);
    op->n = op->room = n;
    op->how = IO_LAZY | how;
    return op;
}
static int64_t whole_free(IoOp *op) { int64_t r = whole(op); io_op_free(op); return r; }
/* nothing is over, and nothing comes for so many milliseconds */
static void quiet(int ms) {
    int64_t until = io_now(io) + ms * MS;
    while (!(io_wait(io, until) & IO_ELAPSED)) { }
    CHECK("nothing is over", asides == 0 && io_take(io) == NULL);
}
static void pair(int kind, int s[2]) {
#if defined(_WIN32)
    if (kind == NET_DGRAM) {   /* the Unix domain has none there */
        static const char any[7] = { 4, 0, 0, 127, 0, 0, 1 };
        char a[2][NET_ADDR_MAX];
        for (int i = 0; i < 2; i++) {
            s[i] = sys_net_socket(NET_INET, NET_DGRAM, 0, 0);
            SAME("bind", sys_net_bind(s[i], any, 7), 0);
            SAME("its address", sys_net_local(s[i], a[i], NET_ADDR_MAX), 7);
        }
        for (int i = 0; i < 2; i++) SAME("a pair of sockets", sys_net_connect(s[i], a[1 - i], 7), 0);
        return;
    }
#endif
    SAME("a pair of sockets", sys_net_socketpair(NET_UNIX, kind, 0, s), 0);
}
static int64_t shut(int h) { return whole_free(op_on(IO_CLOSE, h, 0)); }
static void put(int h, const char *text) {
    IoOp *op = op_on(IO_SEND, h, (int64_t)strlen(text));
    memcpy(op->data, text, strlen(text));
    SAME("a send", whole_free(op), (int64_t)strlen(text));
}
/* the same by the system's call, so that nothing else of io's is looked at */
static void put_past(int h, const char *text) {
    SAME("a send past the interface", sys_net_send(h, text, (int64_t)strlen(text), 0), (int64_t)strlen(text));
}
static IoOp *path_op(int kind, const char *a, const char *b) {
    size_t n = strlen(a) + 1, m = b ? strlen(b) + 1 : 0;
    IoOp *op = op_on(kind, -1, (int64_t)(n + m < 256 ? 256 : n + m));
    memcpy(op->data, a, n);
    if (b) memcpy(op->data + n, b, m);
    return op;
}
/* a listener on the loopback, and its address */
static int listener(char *addr, int *an, int backlog) {
    static const char any[7] = { 4, 0, 0, 127, 0, 0, 1 };
    int l = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
    SAME("bind", sys_net_bind(l, any, 7), 0);
    SAME("listen", sys_net_listen(l, backlog), 0);
    *an = sys_net_local(l, addr, NET_ADDR_MAX);
    CHECK("the listener's address", *an == 7);
    return l;
}
static IoOp *connecting(int s, const char *addr, int an) {
    IoOp *op = op_on(IO_CONNECT, s, 0);
    memcpy(op->addr, addr, (size_t)an);
    op->alen = an;
    return op;
}
static void settled(void) { SAME("nothing is left in flight", io_in_flight(io), 0); }

/* ---- sockets */
/* a send on h, whose peer has gone, says so. (Windows, whose pair is a
   connection of the loopback, hears of it later, as a reset) */
static int to_nobody(int h) {
    IoOp *w = op_on(IO_SEND, h, 1);
    for (int i = 0; whole(w) > 0 && !UNIX && i < 100; i++) sys_time_sleep(1000);
    int64_t r = w->result;
    io_op_free(w);
    return r == -EPIPE || (!UNIX && (r == -ECONNRESET || r == -ECONNABORTED));
}
static void sockets(void) {
    int s[2];
    pair(NET_STREAM, s);
    put(s[0], "hello");
    IoOp *r = op_on(IO_RECV, s[1], 64);
    SAME("a receive of what is there", whole(r), 5);
    CHECK("its bytes", memcmp(r->data, "hello", 5) == 0 && r->moved == 5 && r->ended == IO_RAN);
    if (flies()) {
        SAME("a receive of what is not", io_submit(io, r), 0);
        SAME("is in flight", io_in_flight(io), 1);
        quiet(5);
        put(s[0], "later");
        CHECK("it comes", next() == r && r->result == 5 && memcmp(r->data, "later", 5) == 0);
        /* told that it has been tried, it is not tried again */
        put(s[0], "tried");
        r->how = IO_TRIED;
        SAME("not tried", io_submit(io, r), 0);
        CHECK("but found", next() == r && r->result == 5);
        r->how = 0;
    }
    SAME("shut", sys_net_shutdown(s[0], 1), 0);
    SAME("the end", whole(r), 0);
    io_op_free(r);
    SAME("the close of an end", shut(s[0]), 0);
    CHECK("a send to nobody", to_nobody(s[1]));
    SAME("the close of the other", shut(s[1]), 0);
    SAME("a receive of no socket", whole_free(op_on(IO_RECV, -1, 1)), -EBADF);
    settled();
}
/* all the bytes, however they come; more than the system holds at once */
static void all_bytes(void) {
    enum { N = 1 << 20 };
    int s[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *w = op_on(IO_SEND, s[0], N), *r = op_on(IO_RECV, s[1], N);
    for (int i = 0; i < N; i++) w->data[i] = (char)(i * 7 + (i >> 9));
    w->how = r->how = IO_ALL;
    int over = io_submit(io, w);
    /* (Windows takes a send whole, of any size, where nothing waits to go) */
    if (UNIX) SAME("a send that does not fit", over, 0);
    if (!io_submit(io, r)) until_over(r);
    if (!over) until_over(w);
    SAME("all went", w->result, N);
    SAME("all came", r->result, N);
    CHECK("the same", memcmp(w->data, r->data, N) == 0);
    /* cut short by the end */
    SAME("shut", sys_net_shutdown(s[0], 1), 0);
    whole(r);
    CHECK("the end cuts it short", r->result == 0 && r->moved == 0);
    io_op_free(w);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* no buffer while nothing is there */
static void lazy(void) {
    int s[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *r = lazy_on(s[1], 100, 0);
    for (int i = 0; i < 3; i++) {
        SAME("in flight", io_submit(io, r), 0);
        CHECK("with no buffer", r->data == NULL);
        put(s[0], "data");
        CHECK("it comes with one", next() == r && r->result == 4 && r->data && memcmp(r->data, "data", 4) == 0);
    }
    put(s[0], "now");
    CHECK("there already", whole(r) == 3 && memcmp(r->data, "now", 3) == 0);
    io_submit(io, r);
    io_cancel(io, r);
    CHECK("cancelled without one", next() == r && r->result == -ECANCELED && !r->data);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
}
/* what comes by a receive whose caller has a place for it: the operation is
   over with it in a buffer of the backend's, or, where that has none, with the
   word that it is there, and nobody has made a buffer */
static int64_t placed(IoOp *r, char *to, int64_t n) {
    for (;;) {
        whole(r);
        if (!io_only_ready(r)) {
            if (r->moved > 0) memcpy(to, r->data, (size_t)r->moved);
            return r->result;
        }
        CHECK("no buffer for it", r->data == NULL);
        SAME("nobody has closed it", io_gone(r), 0);
        int64_t k = sys_net_recv(r->h, to, n, NET_MSG_DONTWAIT);
        if (k != -EAGAIN) return k;
    }
}
static void or_ready(void) {
    static char text[40000], got[40000];
    int s[2], t[2];
    if (!flies()) return;
    for (int i = 0; i < (int)sizeof text; i++) text[i] = (char)('a' + i * i % 23);
    pair(NET_STREAM, s);
    for (int64_t n = 100; n <= 100000; n *= 1000) {   /* (more than a buffer of the ring's holds) */
        IoOp *r = lazy_on(s[1], n, IO_OR_READY);
        for (int i = 0; i < 3; i++) {
            SAME("in flight", io_submit(io, r), 0);
            CHECK("with no buffer", r->data == NULL);
            io_cancel(io, r);
            CHECK("cancelled", next() == r && r->result == -ECANCELED && !r->data);
            CHECK("which is nothing that is there", !io_only_ready(r));
            put(s[0], "data");
            r->how ^= i & 1 ? IO_TRIED : 0;
            SAME("it comes", placed(r, got, sizeof got), 4);
            CHECK("as it was sent", memcmp(got, "data", 4) == 0);
        }
        /* a long one in pieces, each byte once */
        IoOp *w = op_on(IO_SEND, s[0], sizeof text);
        int64_t at = 0, k;
        memcpy(w->data, text, sizeof text);
        w->how = IO_ALL;
        int sent = io_submit(io, w);
        while (at < (int64_t)sizeof text && (k = placed(r, got + at, (int64_t)sizeof got - at < n ? (int64_t)sizeof got - at : n)) > 0) at += k;
        CHECK("a long one", at == (int64_t)sizeof text && memcmp(got, text, sizeof text) == 0);
        if (!sent) until_over(w);
        io_op_free(w);
        io_op_free(r);
    }
    /* two on one socket: what the first leaves is the other's */
    IoOp *two[2] = { lazy_on(s[1], 1, IO_OR_READY), lazy_on(s[1], 1, IO_OR_READY) };
    for (int i = 0; i < 2; i++) SAME("in flight", io_submit(io, two[i]), 0);
    put(s[0], "xy");
    char c[2] = { 0, 0 };
    for (int i = 0; i < 2; i++) {
        IoOp *r = next();
        c[i] = r->data ? r->data[0] : 0;
        if (io_only_ready(r)) SAME("a byte", sys_net_recv(r->h, &c[i], 1, NET_MSG_DONTWAIT), 1);
    }
    CHECK("each has one", (c[0] == 'x' && c[1] == 'y') || (c[0] == 'y' && c[1] == 'x'));
    /* the end, which is there too */
    SAME("in flight", io_submit(io, two[0]), 0);
    SAME("the other end closed", shut(s[0]), 0);
    until_over(two[0]);
    SAME("the end", io_only_ready(two[0]) ? sys_net_recv(s[1], got, 1, NET_MSG_DONTWAIT) : two[0]->result, 0);
    /* closed after it was ready, and its number another's */
    IoOp *p = op_on(IO_POLL, s[1], 0);
    p->events = NET_EV_READ;
    CHECK("ready", whole(p) > 0 && io_only_ready(p));
    pair(NET_STREAM, t);
    SAME("another closed", shut(t[0]), 0);
    SAME("this is still what it was", io_gone(p), 0);
    SAME("closed", shut(s[1]), 0);
    SAME("which it knows", io_gone(p), 1);
    pair(NET_STREAM, s);
    int same = s[0] == p->h || s[1] == p->h;
    CHECK("the number given again", same);
    SAME("is not the one it was", io_gone(p), 1);
    put(s[0], "new");
    p->h = s[1];
    CHECK("the new one is ready", whole(p) > 0);
    SAME("and is itself", io_gone(p), 0);
    SAME("a new one that no context knows", (shut(s[1]), io_gone(p)), 1);
    io_op_free(p);
    for (int i = 0; i < 2; i++) io_op_free(two[i]);
    shut(s[0]); shut(t[1]);
    settled();
}
/* records that a context was given back are as new ones, however many */
static void kept(void) {
    enum { N = 100 };
    static IoOp *op[N];
    int s[2];
    pair(NET_STREAM, s);
    for (int round = 0; round < 3; round++) {
        for (int i = 0; i < N; i++) {
            op[i] = op_on(i % 7 == 0 ? IO_CONNECT : IO_RECV, s[1], i % 3 == 0 ? 0 : 1000);
            CHECK("nothing of an old one", !op[i]->how && !op[i]->who && !op[i]->flags && !op[i]->drop && !op[i]->pin && op[i]->deadline == TIME_NEVER && !op[i]->moved && !op[i]->result);
            CHECK("its room", i % 3 == 0 ? op[i]->room == 0 : op[i]->room == 1000 && op[i]->data);
            for (int k = 0; k < i; k++) if (op[k] == op[i]) FAIL("%s: a record given twice", running);
            if (op[i]->data) memset(op[i]->data, 1, 1000);
            op[i]->how = IO_ALL; op[i]->who = 7; op[i]->flags = 3; op[i]->deadline = 5; op[i]->moved = op[i]->result = 9;
        }
        for (int i = 0; i < N; i++) io_op_keep(io, op[i]);
    }
    io_op_keep(io, NULL);
    IoOp *r = op_on(IO_RECV, s[1], 10);
    put(s[0], "works");
    CHECK("and one of them works", whole(r) == 5 && memcmp(r->data, "works", 5) == 0);
    io_op_keep(NULL, r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* what repeats is kept ready by some backends, and what comes while the record
   is not there waits for it: each byte once, in order, whoever asks */
static void heard(IoOp *op, const char *text) {
    char got[2000];
    int64_t n = (int64_t)strlen(text), at = 0;
    while (at < n && whole(op) > 0) { memcpy(got + at, op->data, (size_t)op->result); at += op->result; }
    CHECK(text, at == n && memcmp(got, text, (size_t)n) == 0);
}
static void repeats(void) {
    char long_text[1001];
    int s[2];
    if (!flies()) return;
    for (int i = 0; i < 1000; i++) long_text[i] = (char)('a' + i * i % 23);
    long_text[1000] = 0;
    pair(NET_STREAM, s);
    IoOp *r = lazy_on(s[1], 100, IO_REPEATS), *q = op_on(IO_RECV, s[1], 1000);
    SAME("in flight", io_submit(io, r), 0);
    put(s[0], "one");
    CHECK("it comes", next() == r && r->result == 3 && memcmp(r->data, "one", 3) == 0);
    /* while it is not there */
    put_past(s[0], "two");
    quiet(2);
    CHECK("it keeps what it had", memcmp(r->data, "one", 3) == 0);
    put_past(s[0], " and three");
    quiet(2);
    heard(r, "two and three");
    put(s[0], "in pieces, of which it wants a few bytes each");
    r->n = 7;
    heard(r, "in pieces, of which it wants a few bytes each");
    r->n = 100;
    /* by another, and by one that wants all of so many */
    put(s[0], "for the other");
    quiet(1);
    heard(q, "for the other");
    put(s[0], long_text + 400);
    q->how = IO_ALL;
    SAME("not all of them", io_submit(io, q), 0);
    quiet(2);
    long_text[400] = 0;
    put(s[0], long_text);
    CHECK("all of them", next() == q && q->result == 1000);
    CHECK("as they came", memcmp(q->data + 600, long_text, 400) == 0 && q->data[0] == (char)('a' + 400 * 400 % 23));
    q->how = 0;
    /* given up, what comes then is there for the next */
    SAME("nothing", io_submit(io, r), 0);
    quiet(1);
    io_cancel(io, r);
    CHECK("given up", next() == r && r->ended == IO_CANCELLED && !r->data);
    put(s[0], "after the end");
    quiet(1);
    heard(r, "after the end");
    r->deadline = io_now(io) + 3 * MS;
    SAME("late", whole(r), -ETIMEDOUT);
    r->deadline = TIME_NEVER;
    put(s[0], "in time");
    heard(r, "in time");
    /* two at once, in turn */
    SAME("the first", io_submit(io, r), 0);
    SAME("and the second", io_submit(io, q), 0);
    put(s[0], "first");
    CHECK("the first is first", until_over(r)->result == 5);
    put(s[0], "second");
    CHECK("then the second", until_over(q)->result == 6 && memcmp(q->data, "second", 6) == 0);
    /* the end comes after what was before it, and stays */
    put(s[0], "last");
    SAME("shut", sys_net_shutdown(s[0], 1), 0);
    quiet(2);
    heard(r, "last");
    SAME("the end", whole(r), 0);
    SAME("and still", whole(r), 0);
    SAME("for all", whole(q), 0);
    shut(s[0]); shut(s[1]);
    /* closed while it is ready for more: at once, and for good */
    for (int left = 0; left < 2; left++) {
        pair(NET_STREAM, s);
        r->h = s[1];
        put(s[0], "x");
        heard(r, "x");
        quiet(1);
        if (left) { put_past(s[0], "nobody asks for it"); quiet(1); }
        SAME("closed", shut(s[1]), 0);
        int64_t told = sys_net_send(s[0], "y", 1, 0);
#if defined(_WIN32)   /* which may take a byte more, and has another word for it */
        for (int i = 0; i < 1000 && told > 0; i++) { sys_time_sleep(1000); told = sys_net_send(s[0], "y", 1, 0); }
        if (told == -ECONNRESET) told = -EPIPE;
#endif
        SAME("the peer hears so", told, -EPIPE);
        shut(s[0]);
    }
    io_op_free(r);
    io_op_free(q);
    /* datagrams stay apart */
    pair(NET_DGRAM, s);
    r = lazy_on(s[1], 4, IO_REPEATS);
    put(s[0], "a long one");
    SAME("cut", whole(r), 4);
    put_past(s[0], "one");
    put_past(s[0], "two");
    quiet(1);
    CHECK("each is one", whole(r) == 3 && memcmp(r->data, "one", 3) == 0 && whole(r) == 3 && memcmp(r->data, "two", 3) == 0);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* more, and faster, than who receives takes: all of it, in order */
static void torrent(void) {
    enum { N = 1 << 22, AT_ONCE = 50000 };
    int s[2];
    int64_t came = 0, wrong = 0;
    if (!flies()) return;
    for (int how = 0; how <= IO_REPEATS; how += IO_REPEATS) {
        pair(NET_STREAM, s);
        IoOp *w = op_on(IO_SEND, s[0], AT_ONCE), *r[3];
        int64_t sent = 0;
        int flying = 0;
        came = 0;
        w->how = IO_ALL;
        for (int i = 0; i < 3; i++) r[i] = lazy_on(s[1], i == 2 ? 5000 : 16384, how);
        r[0]->who = r[1]->who = 1;
        for (int at = 0; came < N;) {
            while (!flying && sent < N) {
                w->n = N - sent < AT_ONCE ? N - sent : AT_ONCE;
                for (int64_t i = 0; i < w->n; i++) w->data[i] = (char)((sent + i) * 31 >> 7);
                flying = !io_submit(io, w);
                sent += w->n;
            }
            IoOp *op = r[at];
            at = (at + 1) % 3;
            if (!io_submit(io, op)) for (IoOp *o; (o = next()) != op;) { CHECK("the send", o == w && w->result == w->n); flying = 0; }
            if (op->result <= 0) { SAME("some", op->result, 1); break; }
            for (int64_t i = 0; i < op->result; i++) wrong += op->data[i] != (char)((came + i) * 31 >> 7);
            came += op->result;
        }
        if (flying) CHECK("the last send", next() == w);
        SAME("all of it", came, N);
        SAME("in order", wrong, 0);
        for (int i = 0; i < 3; i++) io_op_free(r[i]);
        io_op_free(w);
        shut(s[0]); shut(s[1]);
    }
    settled();
}
/* more that hold what came to them than a backend has buffers of its own */
static void hoard(void) {
    enum { N = 300 };
    static int s[N][2];
    static IoOp *r[N];
    int n = 0;
    if (!flies()) return;
    for (int round = 0; round < 4; round++) {
        for (n = 0; n < N && sys_net_socketpair(NET_UNIX, NET_STREAM, 0, s[n]) == 0; n++) {
            r[n] = lazy_on(s[n][1], 200, round == 1 ? IO_REPEATS : round == 3 ? IO_OR_READY : 0);
            r[n]->who = (uint64_t)n;
            SAME("in flight", io_submit(io, r[n]), 0);
        }
        for (int i = 0; i < n; i++) { char t[4] = { (char)i, (char)(i >> 8), 'x', 0 }; sys_net_send(s[i][0], t, 3, 0); }
        for (int i = 0; i < n; i++) { IoOp *o = next(); CHECK("each comes", o->result == 3 || (round == 3 && io_only_ready(o))); }
        for (int i = 0; i < n; i++) {
            char t[4], *p = r[i]->data;
            if (io_only_ready(r[i])) { CHECK("in no buffer", !p); SAME("there", sys_net_recv(r[i]->h, p = t, 4, NET_MSG_DONTWAIT), 3); }
            CHECK("each its own", p && p[0] == (char)i && p[1] == (char)(i >> 8) && p[2] == 'x');
        }
        for (int i = 0; i < n; i++) { io_op_free(r[i]); shut(s[i][0]); shut(s[i][1]); }
    }
    settled();
}
/* a record goes to another thread, which reads what it brought and frees it */
typedef struct { IoOp *op; int64_t sum; } Freer;   /* op: atomic */
static void freer(SysThread *self, void *arg) {
    Freer *a = arg;
    (void)self;
    for (;;) {
        IoOp *op = __atomic_exchange_n(&a->op, NULL, __ATOMIC_SEQ_CST);
        if (!op) { sys_time_sleep(20); continue; }
        if (op->who == 2) { io_op_free(op); return; }
        for (int64_t i = 0; i < op->result; i++) a->sum += op->data[i];
        io_op_free(op);
    }
}
static void freed_elsewhere(void) {
    int s[2];
    Freer a = { NULL, 0 };
    int n = strcmp(io_backend(io), "port") == 0 ? 100 : 2000;   /* where the least sleep is a tick */
    if (!flies()) return;
    pair(NET_STREAM, s);
    SysThread *t = sys_thread_start(freer, &a, 1 << 17);
    if (!t) return;
    int64_t sum = 0;
    for (int i = 0; i <= n; i++) {
        IoOp *r = i < n ? lazy_on(s[1], 1000, i % 3 ? 0 : IO_REPEATS) : op_on(IO_POLL, s[1], 0);
        if (i == n) r->who = 2;
        else {
            char some[9] = "12345678";
            some[i % 8] = (char)(i % 100 + 1);
            for (int k = 0; k < 8; k++) sum += some[k];
            put_past(s[0], some);
            SAME("eight bytes", whole(r), 8);
        }
        while (__atomic_load_n(&a.op, __ATOMIC_SEQ_CST)) sys_time_sleep(20);
        __atomic_store_n(&a.op, r, __ATOMIC_SEQ_CST);
    }
    sys_thread_join(t);
    SAME("what the other thread read", a.sum, sum);
    shut(s[0]); shut(s[1]);
    settled();
}
/* two receives on one socket are served in turn */
static void in_turn(void) {
    int s[2];
    if (!flies()) return;
    pair(NET_DGRAM, s);
    IoOp *r[4];
    for (int i = 0; i < 4; i++) { r[i] = op_on(IO_RECV, s[1], 8); SAME("in flight", io_submit(io, r[i]), 0); }
    for (int i = 0; i < 4; i++) { char t[2] = { (char)('a' + i), 0 }; put(s[0], t); }
    for (int i = 0; i < 4; i++) {
        IoOp *op = next();
        int at = 0;
        while (at < 4 && r[at] != op) at++;
        CHECK("one of the four", at < 4 && op->result == 1);
        if (orderly() || strcmp(io_backend(io), "uring") == 0) CHECK("the first first", at == i && op->data[0] == 'a' + i);
        io_op_free(op);
    }
    /* also where something has come when the second asks, and nobody has said
       so to the first */
    if (orderly()) for (int k = 0; k < 2; k++) {
        r[0] = op_on(k ? IO_RECVFROM : IO_RECV, s[1], 8);
        r[1] = op_on(k ? IO_RECVFROM : IO_RECV, s[1], 8);
        SAME("the first waits", io_submit(io, r[0]), 0);
        put(s[0], "a");
        int over = io_submit(io, r[1]);
        put(s[0], "b");
        SAME("the second does as well", over, 0);
        for (int i = 0; i < 2 && !over; i++) CHECK("each its own", next() == r[i] && r[i]->result == 1 && r[i]->data[0] == 'a' + i);
        if (over) next();
        for (int i = 0; i < 2; i++) io_op_free(r[i]);
    }
    shut(s[0]); shut(s[1]);
    /* the first has some of its bytes and goes on, and finds that there are
       no more: the second hears of that too */
    pair(NET_STREAM, s);
    for (int i = 0; i < 2; i++) { r[i] = op_on(IO_RECV, s[1], 8); r[i]->how = i ? 0 : IO_ALL; SAME("in flight", io_submit(io, r[i]), 0); }
    put(s[0], "ab");
    sys_net_shutdown(s[1], 0);
    for (int i = 0; i < 2; i++) { IoOp *op = next(); SAME("so many", op->result, op == r[0] ? 2 : 0); }
    for (int i = 0; i < 2; i++) io_op_free(r[i]);
    shut(s[0]); shut(s[1]);
}
/* what waits on a socket for one thing and what waits for another are each
   told of theirs, whichever asked first, and also where one is given up */
static void both_ways(void) {
    int s[2];
    if (!flies()) return;
    for (int first = 0; first < 2; first++) {
        pair(NET_STREAM, s);
        IoOp *w = op_on(IO_SEND, s[0], 1 << 22), *r = op_on(IO_RECV, s[0], 8), *e[2] = { op_on(IO_POLL, s[0], 0), op_on(IO_POLL, s[0], 0) };
        char *sink = malloc(1 << 20);
        int64_t went = 0, came = 0;
        memset(w->data, 'w', 1 << 22);
        w->how = IO_ALL;
        r->how = IO_LAZY;
        while (io_submit(io, w)) went += w->result;   /* Windows takes one whole that has no room for it */
        went += 1 << 22;
        for (int i = 0; i < 3; i++) {
            if (first && i == 0) {   /* the sender behind the receiver */
                io_cancel(io, w);
                until_over(w);
                went += w->moved - (1 << 22);
                SAME("nothing to receive", io_submit(io, r), 0);
                SAME("no room", io_submit(io, w), 0);
                went += 1 << 22;
            } else SAME("nothing to receive", io_submit(io, r), 0);
            put(s[1], "x");
            CHECK("a byte", next() == r && r->result == 1);
        }
        /* two that wait for one thing, the first of all given up */
        SAME("nothing to receive", io_submit(io, r), 0);
        for (int i = 0; i < 2; i++) { e[i]->events = NET_EV_READ; SAME("nor to wait for", io_submit(io, e[i]), 0); }
        io_cancel(io, r);
        CHECK("given up", until_over(r)->ended == IO_CANCELLED);
        put(s[1], "x");
        for (int i = 0; i < 2; i++) SAME("both hear of it", until_over(e[i])->result, NET_EV_READ);
        SAME("and it is there", whole(r), 1);
        /* and at the end, room */
        SAME("nothing to receive", io_submit(io, r), 0);
        sys_net_nonblocking(s[1], 1);
        for (int64_t until = io_now(io) + 10000 * MS; came < went && io_now(io) < until;) {
            int64_t n = sys_net_recv(s[1], sink, 1 << 20, 0);
            if (n > 0) came += n; else io_wait(io, io_now(io) + MS);
        }
        SAME("all of it", came, went);
        CHECK("is said to have gone", until_over(w)->result == 1 << 22);
        put(s[1], "x");
        CHECK("a byte", next() == r && r->result == 1);
        io_op_free(w); io_op_free(r); io_op_free(e[0]); io_op_free(e[1]);
        free(sink);
        shut(s[0]); shut(s[1]);
    }
    settled();
}
static void datagrams(void) {
    static const char any[7] = { 4, 0, 0, 127, 0, 0, 1 };
    char a[NET_ADDR_MAX], b[NET_ADDR_MAX], meta[600];
    int s = sys_net_socket(NET_INET, NET_DGRAM, 0, 0), t = sys_net_socket(NET_INET, NET_DGRAM, 0, 0);
    SAME("bind", sys_net_bind(s, any, 7), 0);
    SAME("bind", sys_net_bind(t, any, 7), 0);
    sys_net_local(s, a, sizeof a);
    sys_net_local(t, b, sizeof b);
    IoOp *w = op_on(IO_SENDTO, s, 3), *r = op_on(IO_RECVFROM, t, 100);
    memcpy(w->data, "one", 3);
    memcpy(w->addr, b, 7);
    w->alen = 7;
    int now = flies() ? io_submit(io, r) : 1;
    if (flies()) SAME("nothing yet", now, 0);
    SAME("a datagram", whole(w), 3);
    if (flies()) CHECK("comes", next() == r); else whole(r);
    CHECK("from where it was sent", r->result == 3 && memcmp(r->data, "one", 3) == 0 && r->alen == 7 && memcmp(r->addr, a, 7) == 0);
    io_op_free(w);
    io_op_free(r);
    w = op_on(IO_SENDMSG, s, 3);
    r = op_on(IO_RECVMSG, t, 100);
    memcpy(w->data, "two", 3);
    w->meta = b;
    w->mlen = 7;
    r->meta = meta;
    r->mroom = sizeof meta;
    SAME("a message", whole(w), 3);
    SAME("comes", whole(r), 3);
    CHECK("with its address", r->mlen >= 9 && memcmp(meta + 2, a, 7) == 0 && memcmp(r->data, "two", 3) == 0);
    io_op_free(w);
    io_op_free(r);
    SAME("closed", shut(s) | shut(t), 0);
}
static void connections(void) {
    char addr[NET_ADDR_MAX], me[NET_ADDR_MAX];
    int an, l = listener(addr, &an, 16), c = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
    IoOp *a = op_on(IO_ACCEPT, l, 0);
    a->flags = 1;
    if (flies()) SAME("nobody yet", io_submit(io, a), 0);
    IoOp *o = connecting(c, addr, an);
    if (flies()) {
        int left = 2 - io_submit(io, o);
        while (left--) next();
        SAME("connected", o->result, 0);
    } else {
        SAME("connected", whole(o), 0);
        whole(a);
    }
    CHECK("accepted", a->result >= 0 && a->alen >= 0);
    CHECK("the peer is the one that connected", sys_net_local(c, me, sizeof me) == 7 && memcmp(me, a->addr, 7) == 0);
    int s = (int)a->result;
    SAME("it does not wait, as asked", sys_net_nonblocking(s, -1), 1);
    put(c, "over there");
    IoOp *r = op_on(IO_RECV, s, 100);
    SAME("heard", whole_free(r), 10);
    SAME("closed", shut(s) | shut(c) | shut(l), 0);
    /* nobody listens there any more */
    c = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
    o->h = c;
    memcpy(o->addr, addr, 7);
    SAME("refused", whole(o), -ECONNREFUSED);
    CHECK("by the system", o->ended == IO_RAN);
    shut(c);
    io_op_free(a);
    io_op_free(o);
    settled();
}
/* a listener of the Unix domain whose queue is full: what connects waits */
static void full_queue(void) {
    enum { N = 6 };
    char addr[64] = { 1, 0, 9, 'i', 'o', '_', 't', 'e', 's', 't', '.', 's' };
    int c[N], l = sys_net_socket(NET_UNIX, NET_STREAM, 0, 0), up = 0;
    IoOp *o[N];
    if (!flies() || !UNIX) { sys_net_close(l); return; }
    sys_remove("io_test.s");
    SAME("bind", sys_net_bind(l, addr, 12), 0);
    SAME("listen", sys_net_listen(l, 1), 0);
    for (int i = 0; i < N; i++) {
        c[i] = sys_net_socket(NET_UNIX, NET_STREAM, 0, 0);
        if (i % 2) sys_net_nonblocking(c[i], 1);
        o[i] = connecting(c[i], addr, 12);
        if (i == N - 1) o[i]->deadline = io_now(io) + 100 * MS;
        up += io_submit(io, o[i]);
    }
    CHECK("some wait", up < N - 1);
    SAME("the last until its deadline", until_over(o[N - 1])->result, -ETIMEDOUT);
    io_cancel(io, o[N - 2]);
    SAME("the last but one until it is cancelled", until_over(o[N - 2])->result, -ECANCELED);
    for (int i = 0; i < N - 2; i++) {
        IoOp *a = op_on(IO_ACCEPT, l, 0);
        int64_t s = -1;
        for (int over = io_submit(io, a); s < 0;) {
            if (!over) { IoOp *op = next(); if (op != a) { SAME("connected", op->result, 0); up++; continue; } }
            s = a->result;
            CHECK("accepted", s >= 0);
        }
        io_op_free(a);
        shut((int)s);
    }
    while (up < N - 2) { SAME("connected at last", next()->result, 0); up++; }
    for (int i = 0; i < N; i++) { io_op_free(o[i]); shut(c[i]); }
    shut(l);
    sys_remove("io_test.s");
    settled();
}
static void readiness(void) {
    int s[2];
    pair(NET_STREAM, s);
    IoOp *p = op_on(IO_POLL, s[1], 0);
    p->events = NET_EV_WRITE;
    SAME("ready to be written to", whole(p), NET_EV_WRITE);
    p->events = NET_EV_READ;
    if (flies()) {
        IoOp *r = op_on(IO_RECV, s[1], 8);
        SAME("nothing to read", io_submit(io, p), 0);
        put(s[0], "x");
        CHECK("ready", next() == p && p->result == NET_EV_READ);
        SAME("which took nothing", whole_free(r), 1);
        SAME("nothing again", io_submit(io, p), 0);
        sys_net_shutdown(s[0], 1);
        CHECK("the end is something to read", next() == p && (p->result & NET_EV_READ));
    } else {
        p->deadline = io_now(io) + 5 * MS;
        SAME("nothing to read in time", whole(p), -ETIMEDOUT);
        CHECK("said so", p->ended == IO_TIMED_OUT);
        p->deadline = TIME_NEVER;
        put(s[0], "x");
        SAME("ready", whole(p), NET_EV_READ);
    }
    shut(s[0]);
    CHECK("the peer is gone", whole(p) & NET_EV_READ);
    shut(s[1]);
    io_op_free(p);
}

/* ---- descriptors, files and paths */
/* a pipe whose reading end (1), writing end (2) or both are this process's to
   keep, or that is as every other */
static void pipe_of(int p[2], int kept) { SAME("a pipe", kept ? sys_pipe_kept(p, kept) : sys_pipe(p), 0); }
/* what a process writes as it ends (sys_last_fd): as much as there is room
   for, how full it was before and whether somebody waits for it or not */
static int64_t last(int h, const char *b, int64_t n) {
    int64_t at = 0, k = 0;
    while (at < n && (k = sys_last_fd(h, b + at, n - at)) > 0) at += k;
    CHECK("nothing else stops it", at == n || (k == -1 && errno == EAGAIN));
    return at;
}
static void lasts(int p[2], int h) {
    enum { N = 300000 };
    char *b = malloc(N), *got = malloc(N);
    for (int i = 0; i < N; i++) b[i] = (char)(i % 251);
    SAME("one byte", last(h, b, 1), 1);
    int64_t n = 1 + last(h, b + 1, N - 1), had = 0;
    CHECK("as much as it holds", n >= 4096 && n < N);
    SAME("full", last(h, b + n, 1), 0);
    while (had < 10000) { int64_t k = sys_read_fd(p[0], got + had, 10000 - had, NULL); if (k <= 0) break; had += k; }
    SAME("some of it read", had, 10000);
    int64_t more = last(h, b + n, N - n);
    CHECK("has room again", more >= 4096 && more <= 20000);   /* (Linux counts its pages) */
    n += more;
    while (had < n) { int64_t k = sys_read_fd(p[0], got + had, N - had, NULL); if (k <= 0) break; had += k; }
    CHECK("all that went", had == n && memcmp(got, b, (size_t)n) == 0);
    if (flies()) {
        IoOp *r = op_on(IO_READ, p[0], h > 2 ? N : 1000);
        SAME("somebody waits", io_submit(io, r), 0);
        quiet(2);
        SAME("and it goes", last(h, b, 1000), 1000);
        CHECK("to who waits", next() == r && r->result == 1000 && memcmp(r->data, b, 1000) == 0);
        io_op_free(r);
    }
    free(b);
    free(got);
}
/* the same of a standard descriptor, of which other processes may have the
   same end (as a rule they have), so that its mode stays as it is */
static void lasts_standard(int p[2]) {
    int before = sys_dup(0);
    if (before < 0) return;
    SAME("the standard input for once", sys_dup2(p[1], 0), 0);
    lasts(p, 0);
    SAME("as it was", sys_dup2(before, 0), 0);
    shut(before);
}
/* (and the pipe waits as it did, for all that comes next) */
static void pipes_as(int kept) {
    enum { N = 200000 };
    int p[2];
    pipe_of(p, kept);
    lasts(p, p[1]);
    lasts_standard(p);
    IoOp *r = op_on(IO_READ, p[0], N), *w = op_on(IO_WRITE, p[1], N);
    memcpy(w->data, "pipe", 4);
    w->n = 4;
    if (flies()) SAME("nothing to read", io_submit(io, r), 0);
    SAME("written", whole(w), 4);
    if (flies()) CHECK("read", next() == r); else whole(r);
    CHECK("the same", r->result == 4 && memcmp(r->data, "pipe", 4) == 0);
    if (flies()) {
        for (int i = 0; i < N; i++) w->data[i] = (char)(i % 251);
        w->n = N;
        w->how = r->how = IO_ALL;
        SAME("more than a pipe holds", io_submit(io, w), 0);
        for (int left = 2 - io_submit(io, r); left--;) next();
        CHECK("all of it", w->result == N && r->result == N && memcmp(r->data, w->data, N) == 0);
    }
    SAME("the writer goes", shut(p[1]), 0);
    SAME("the end", whole(r), 0);
    io_op_free(r);
    SAME("the reader goes", shut(p[0]), 0);
    pipe_of(p, kept);
    shut(p[0]);
    w->h = p[1];
    w->n = 1;
    SAME("a write to nobody", whole(w), -EPIPE);
    CHECK("the last too", sys_last_fd(p[1], "x", 1) == -1 && errno == EPIPE);
    io_op_free(w);
    shut(p[1]);
    settled();
}
static void pipes(void) { for (int kept = 0; kept < 4; kept++) pipes_as(kept); }
/* what is in flight on a pipe and ends otherwise than by what comes */
static void pipe_ends_as(int kept) {
    enum { N = 300000 };
    int p[2], q;
    char few[8];
    pipe_of(p, kept);
    IoOp *r = op_on(IO_READ, p[0], 8), *s = op_on(IO_READ, p[0], 8), *w = op_on(IO_WRITE, p[1], N), *e = op_on(IO_POLL, p[0], 0);
    for (int i = 0; i < 20; i++) {
        SAME("nothing there", io_submit(io, r), 0);
        if (i % 4 == 3) quiet(1);
        io_cancel(io, r);
        CHECK("cancelled", next() == r && r->ended == IO_CANCELLED && r->moved == 0);
    }
    r->deadline = io_now(io) + 5 * MS;
    SAME("in time", whole(r), -ETIMEDOUT);
    r->deadline = TIME_NEVER;
    /* the present calls on an end that something waits on */
    SAME("nothing there", io_submit(io, r), 0);
    quiet(3);
    q = NET_EV_READ;
    SAME("nor for who looks past the interface", sys_poll(&p[0], &q, 1, 0, NULL), 0);
    /* in turn, though the first says that it waits longer */
    SAME("nothing there", io_submit(io, s), 0);
    e->events = NET_EV_READ;
    SAME("nor for a wait", io_submit(io, e), 0);
    memcpy(w->data, "one", 3);
    w->n = 3;
    SAME("written", whole(w), 3);
    CHECK("the first of them has it", until_over(r)->result == 3 && memcmp(r->data, "one", 3) == 0);
    SAME("written", whole(w), 3);
    SAME("then the second", until_over(s)->result, 3);
    SAME("and again", whole(w), 3);
    CHECK("which the wait sees", until_over(e)->result == NET_EV_READ);
    SAME("and takes nothing of", whole(r), 3);
    /* one that is given up between two that are not */
    io_submit(io, r);
    io_submit(io, s);
    io_cancel(io, r);
    SAME("the first goes", until_over(r)->result, -ECANCELED);
    SAME("written", whole(w), 3);
    SAME("the second has it", until_over(s)->result, 3);
    /* a write that waits for room: what is said to have gone is there */
    memset(w->data, 'w', N);
    w->n = N;
    w->how = IO_ALL;
    SAME("more than it holds", io_submit(io, w), 0);
    quiet(5);
    io_cancel(io, w);
    CHECK("cancelled", next() == w && w->ended == IO_CANCELLED && w->moved < N);
    IoOp *all = op_on(IO_READ, p[0], N);
    all->how = IO_ALL;
    all->deadline = io_now(io) + 100 * MS;
    whole(all);
    SAME("all that went", all->moved, w->moved);
    /* and one that is given up as it is read: of its last part alone, 64 KiB
       at most, a system may not say how much of it went */
    SAME("more than it holds", io_submit(io, w), 0);
    all->n = 100000;
    all->deadline = TIME_NEVER;
    SAME("some of it", io_submit(io, all) ? all->result : until_over(all)->result, 100000);
    io_cancel(io, w);
    until_over(w);
    all->n = N;
    all->deadline = io_now(io) + 100 * MS;
    whole(all);
    int64_t came = 100000 + all->moved;
    CHECK("no more went than comes, nor much less", w->moved <= came && came <= w->moved + 65536);
    io_op_free(all);
    /* closed under them */
    IoOp *c = op_on(IO_CLOSE, p[0], 0);
    io_submit(io, r);
    io_submit(io, s);
    io_submit(io, e);
    quiet(2);
    int over = io_submit(io, c);
    for (int left = 4 - over; left--;) { IoOp *op = next(); if (op != c) CHECK("under it", op->ended == IO_CLOSED); }
    SAME("closed", c->result, 0);
    io_op_free(c);
    shut(p[1]);
    /* the present calls beside the operations, on ends of either sort */
    pipe_of(p, kept);
    SAME("written past the interface", sys_write_fd(p[1], "past", 4), 4);
    r->h = p[0];
    SAME("read by it", whole(r), 4);
    w->h = p[1];
    w->n = 3;
    w->how = 0;
    SAME("written by it", whole(w), 3);
    q = NET_EV_READ;
    CHECK("seen past it", sys_poll(&p[0], &q, 1, 0, NULL) == 1 && q == NET_EV_READ);
    SAME("and read", sys_read_fd(p[0], few, sizeof few, NULL), 3);
    int nonblock = (int)sys_const("O_NONBLOCK");
    CHECK("not to wait", sys_fcntl(p[0], (int)sys_const("F_SETFL"), nonblock) == 0);
    CHECK("it does not", sys_read_fd(p[0], few, sizeof few, NULL) == -1 && errno == EAGAIN);
    SAME("an operation does", io_submit(io, r), 0);
    SAME("written past it", sys_write_fd(p[1], "x", 1), 1);
    CHECK("and comes", next() == r && r->result == 1);
    if (sys_fcntl(p[1], (int)sys_const("F_SETFL"), nonblock) == 0) {
        /* full, and a write that waits all the same */
        memset(w->data, 'w', N);
        w->n = N;
        w->how = IO_ALL;
        SAME("more than it holds", io_submit(io, w), 0);
        all = op_on(IO_READ, p[0], N);
        all->how = IO_ALL;
        for (int left = 2 - io_submit(io, all); left--;) next();
        CHECK("all of it", w->result == N && all->result == N);
        io_op_free(all);
    }
    /* full, and then nobody reads it: each that waits to write hears of it */
    int t[2];
    pipe_of(t, kept);
    IoOp *two[2] = { op_on(IO_WRITE, t[1], N), op_on(IO_WRITE, t[1], N) };
    if (sys_fcntl(t[1], (int)sys_const("F_SETFL"), nonblock) < 0) errno = 0;
    for (int i = 0; i < 2; i++) { memset(two[i]->data, 'w', N); two[i]->how = IO_ALL; SAME("waits", io_submit(io, two[i]), 0); }
    quiet(5);
    shut(t[0]);
    for (int i = 0; i < 2; i++) { IoOp *op = next(); CHECK("ends", op->moved < N && (op->result == -EPIPE || op->result == op->moved)); }
    for (int i = 0; i < 2; i++) io_op_free(two[i]);
    shut(t[1]);
    int copy = sys_dup(p[1]);
    SAME("the writer goes", shut(p[1]), 0);
    SAME("a copy writes", sys_write_fd(copy, "y", 1), 1);
    SAME("the reader hears it", whole(r), 1);
    sys_close_fd(copy);
    SAME("the end past the interface", sys_read_fd(p[0], few, sizeof few, NULL), 0);
    shut(p[0]);
    io_op_free(r); io_op_free(s); io_op_free(w); io_op_free(e);
    settled();
}
static void pipe_ends(void) { if (flies()) for (int kept = 0; kept < 4; kept++) pipe_ends_as(kept); }
/* reads by the descriptor's own position, several at once: each has bytes of
   its own that follow each other, and the position is behind them all */
enum { WORDS = 100000, PIECE = 1000 };
typedef struct { int h; unsigned char *mine; int64_t bytes; SysThread *thread; } Reader;
static void place_of(unsigned char *seen_, const IoOp *op) {
    uint32_t first = 0, v;
    if (op->result <= 0) return;
    memcpy(&first, op->data, 4);
    for (int64_t i = 0; i + 4 <= op->result; i += 4) {
        memcpy(&v, op->data + i, 4);
        if (v != first + i / 4 || v >= WORDS) { FAIL("a read of bytes that do not follow each other"); return; }
        if (__atomic_exchange_n(&seen_[v], 1, __ATOMIC_SEQ_CST)) { FAIL("a piece read twice, at %u", v); return; }
    }
}
static void reader(SysThread *self, void *arg) {
    Reader *a = arg;
    (void)self;
    Io *mine = context(hub);
    IoOp *r = io_op(mine, IO_READ, PIECE * 4);
    r->h = a->h;
    do {
        if (!io_submit(mine, r)) next_on(mine);
        if (r->result < 0) FAIL("positions: a read: %lld", (long long)r->result);
        place_of(a->mine, r);
        a->bytes += r->result;
    } while (r->result > 0);
    io_op_free(r);
    io_free(mine);
}
static void writer(SysThread *self, void *arg) {
    Reader *a = arg;
    (void)self;
    Io *mine = context(hub);
    IoOp *w = io_op(mine, IO_WRITE, PIECE * 4);
    w->h = a->h;
    memset(w->data, 'w', PIECE * 4);
    for (int i = 0; i < 100; i++) {
        if (!io_submit(mine, w)) next_on(mine);
        a->bytes += w->result;
    }
    io_op_free(w);
    io_free(mine);
}
static int file_of(const char *name) {
    IoOp *o = path_op(IO_OPEN, name, NULL);
    o->flags = (int)(sys_const("O_RDWR") | sys_const("O_CREAT"));
    o->mode = 0666;
    return (int)whole_free(o);
}
static void positions(void) {
    enum { N = 12, THREADS = 3 };
    IoOp *r[N];
    int fd = file_of("io_test.p"), left = 0;
    unsigned char *seen = calloc(1, WORDS);
    uint32_t *words = malloc(WORDS * 4);
    for (uint32_t i = 0; i < WORDS; i++) words[i] = i;
    SAME("a file", sys_write_fd(fd, (char *)words, WORDS * 4), WORDS * 4);
    for (int how = 0; how <= IO_SLOW; how += IO_SLOW) {
        SAME("from the front", sys_lseek_fd(fd, 0, 0), 0);
        memset(seen, 0, WORDS);
        for (int i = 0; i < N; i++) {
            r[i] = op_on(IO_READ, fd, PIECE * 4);
            r[i]->how = how;
            if (!io_submit(io, r[i])) left++;
        }
        while (left) { next(); left--; }
        for (int i = 0; i < N; i++) { SAME("a piece", r[i]->result, PIECE * 4); place_of(seen, r[i]); io_op_free(r[i]); }
        for (int i = 0; i < N * PIECE; i++) if (!seen[i]) { FAIL("%s: a piece is nobody's, at %d", running, i); break; }
        SAME("and the position is behind them", sys_lseek_fd(fd, 0, 1), N * PIECE * 4);
        uint32_t v = 0;
        SAME("which a read past the interface takes", sys_read_fd(fd, (char *)&v, 4, NULL), 4);
        SAME("up", v, N * PIECE);
        SAME("near the end", sys_lseek_fd(fd, -8, 2), WORDS * 4 - 8);
        IoOp *last = op_on(IO_READ, fd, PIECE * 4);
        last->how = how;
        SAME("is what is left", whole(last), 8);
        SAME("and then nothing", whole(last), 0);
        SAME("and the position is the end", sys_lseek_fd(fd, 0, 1), WORDS * 4);
        io_op_free(last);
    }
    Reader a[THREADS];
    int64_t bytes = 0;
    memset(seen, 0, WORDS);
    sys_lseek_fd(fd, 0, 0);
    for (int i = 0; i < THREADS; i++) { a[i].h = fd; a[i].mine = seen; a[i].bytes = 0; a[i].thread = sys_thread_start(reader, &a[i], 1 << 18); }
    for (int i = 0; i < THREADS; i++) if (a[i].thread) { sys_thread_join(a[i].thread); bytes += a[i].bytes; }
    if (a[0].thread) SAME("every byte once, in several contexts", bytes, WORDS * 4);
    /* and written so, none over another's */
    sys_lseek_fd(fd, 0, 0);
    SAME("empty", sys_ftruncate(fd, 0), 0);
    bytes = 0;
    for (int i = 0; i < THREADS; i++) { a[i].bytes = 0; a[i].thread = sys_thread_start(writer, &a[i], 1 << 18); }
    for (int i = 0; i < THREADS; i++) if (a[i].thread) { sys_thread_join(a[i].thread); bytes += a[i].bytes; }
    SAME("as long as what was written", sys_lseek_fd(fd, 0, 2), bytes);
    /* closed past the interface, and its number another file's: that is read */
    SAME("closed", sys_close_fd(fd), 0);
    SAME("gone", whole_free(path_op(IO_UNLINK, "io_test.p", NULL)), 0);
    fd = file_of("io_test.p");
    SAME("another", sys_write_fd(fd, "another", 7), 7);
    r[0] = op_on(IO_READ, fd, 8);
    r[0]->offset = 0;
    r[0]->how = IO_SLOW;
    CHECK("is what is read", whole(r[0]) == 7 && memcmp(r[0]->data, "another", 7) == 0);
    /* a lock of this process's keeps none of its own reads out */
    int64_t lock[5];
    int set = (int)sys_const("F_SETLK");
    SAME("locked", sys_lock(fd, set, (int)sys_const("F_WRLCK"), 0, 0, 1000, lock, NULL), 0);
    SAME("read all the same", whole(r[0]), 7);
    SAME("unlocked", sys_lock(fd, set, (int)sys_const("F_UNLCK"), 0, 0, 1000, lock, NULL), 0);
    io_op_free(r[0]);
    SAME("closed", shut(fd), 0);
    SAME("gone", whole_free(path_op(IO_UNLINK, "io_test.p", NULL)), 0);
    free(words);
    free(seen);
    settled();
}
static void files_as(int how) {
    char *big = malloc(100000);
    IoOp *o = path_op(IO_MKDIR, "io_test.d", NULL);
    o->mode = 0777;
    o->how = how;
    SAME("a directory", whole(o), 0);
    SAME("which is there now", whole_free(o) < 0, 1);
    o = path_op(IO_OPEN, "io_test.d/a", NULL);
    o->flags = (int)(sys_const("O_RDWR") | sys_const("O_CREAT"));
    o->mode = 0666;
    o->how = how;
    int fd = (int)whole_free(o);
    CHECK("a file", fd >= 0);
    IoOp *w = op_on(IO_WRITE, fd, 100000), *r = op_on(IO_READ, fd, 100000);
    for (int i = 0; i < 100000; i++) w->data[i] = big[i] = (char)(i * 13 + i / 251);
    w->how = r->how = how | IO_ALL;
    SAME("written", whole(w), 100000);
    SAME("the end is where it stands", whole(r), 0);
    r->offset = 0;
    SAME("read from the front", whole(r), 100000);
    CHECK("the same", memcmp(r->data, big, 100000) == 0);
    r->offset = 99990;
    SAME("cut short by the end", whole(r), 10);
    CHECK("the last ten", memcmp(r->data, big + 99990, 10) == 0);
    w->offset = 5;
    w->n = 3;
    memcpy(w->data, "XYZ", 3);
    SAME("in the middle", whole(w), 3);
    r->offset = 4;
    r->n = 5;
    SAME("read there", whole(r), 5);
    CHECK("changed in the middle", r->data[0] == big[4] && memcmp(r->data + 1, "XYZ", 3) == 0 && r->data[4] == big[8]);
    r->offset = -1;
    r->n = 100000;
    SAME("the descriptor stands where it stood", whole(r), 0);
    o = op_on(IO_SYNC, fd, 0);
    o->how = how;
    SAME("synced", whole_free(o), 0);
    o = op_on(IO_TRUNCATE, fd, 0);
    o->n = 1234;
    o->how = how;
    SAME("cut", whole_free(o), 0);
    o = op_on(IO_STAT, fd, IO_STAT_ROOM);
    o->how = how;
    SAME("asked", whole(o), 0);
    int64_t facts[11];
    memcpy(facts, o->data, sizeof facts);
    CHECK("a file of so many bytes", facts[0] == 0 && facts[7] == 1234);
    io_op_free(o);
    io_op_free(r);
    io_op_free(w);
    SAME("closed", shut(fd), 0);
    o = path_op(IO_RENAME, "io_test.d/a", "io_test.d/b");
    o->how = how;
    SAME("renamed", whole_free(o), 0);
    o = path_op(IO_STAT, "io_test.d/b", NULL);
    o->flags = 1;
    o->how = how;
    SAME("found by its name", whole(o), 0);
    memcpy(facts, o->data, sizeof facts);
    CHECK("the same file", facts[0] == 0 && facts[7] == 1234);
    memcpy(o->data, "io_test.d/a", 12);
    SAME("and not by the old one", whole_free(o), -ENOENT);
    if (UNIX) {
        o = path_op(IO_LINK, "io_test.d/b", "io_test.d/c");
        SAME("linked", whole_free(o), 0);
        o = path_op(IO_SYMLINK, "b", "io_test.d/d");
        SAME("linked by name", whole_free(o), 0);
        o = path_op(IO_STAT, "io_test.d/d", NULL);
        SAME("a link", whole(o), 0);
        memcpy(facts, o->data, sizeof facts);
        CHECK("itself", facts[0] == 2);
        io_op_free(o);
        SAME("gone", whole_free(path_op(IO_UNLINK, "io_test.d/c", NULL)) | whole_free(path_op(IO_UNLINK, "io_test.d/d", NULL)), 0);
    }
    o = path_op(IO_UNLINK, "io_test.d/b", NULL);
    o->how = how;
    SAME("gone", whole_free(o), 0);
    o = path_op(IO_RMDIR, "io_test.d", NULL);
    o->how = how;
    SAME("the directory too", whole_free(o), 0);
    free(big);
    settled();
}
static void files(void) { files_as(0); }
static void files_by_helpers(void) { files_as(IO_SLOW); }
/* a device that has no readiness */
static void devices(void) {
    int fd = sys_openf("/dev/null", (int)sys_const("O_RDWR"), 0);
    IoOp *op = op_on(IO_READ, fd, 10);
    SAME("the end", whole(op), 0);
    op->how = IO_TRIED;
    SAME("tried or not", whole_free(op), 0);
    op = op_on(IO_WRITE, fd, 10);
    SAME("written", whole_free(op), 10);
    op = op_on(IO_POLL, fd, 0);
    op->events = NET_EV_READ | NET_EV_WRITE;
    op->how = IO_TRIED;
    SAME("always ready", whole_free(op), NET_EV_READ | NET_EV_WRITE);
    shut(fd);
}
/* a child that runs until *end is closed */
static int child_until(int *end) {
    char *argv[3];
    int p[2], fds[3] = { -1, -1, -1 };
    SAME("a pipe", sys_pipe(p), 0);
    SAME("not the child's", sys_fcntl(p[1], (int)sys_const("F_SETFD"), (int)sys_const("FD_CLOEXEC")), 0);
    fds[0] = p[0];
    argv[0] = (char *)self; argv[1] = (char *)"--child"; argv[2] = NULL;
    int64_t pid = sys_spawn(self, argv, NULL, 0, fds);
    CHECK("a child", pid > 0);
    sys_close_fd(p[0]);
    *end = p[1];
    return (int)pid;
}
static void children(void) {
    int64_t out[3];
    int end, pid = child_until(&end);
    IoOp *op = op_on(IO_CHILD, pid, 0);
    if (flies()) {
        SAME("it runs", io_submit(io, op), 0);
        quiet(20);
        sys_close_fd(end);
        CHECK("until it ends", next() == op);
    } else {
        sys_close_fd(end);
        whole(op);
    }
    SAME("as it does", op->result, 0);
    SAME("and again, as it has ended before", whole(op), 0);
    SAME("it is there to be waited for", sys_waitpid(pid, 1, out), 0);
    CHECK("with its status", out[0] == pid && out[1] == 0 && out[2] == 7);
    SAME("and once only", whole(op), -ECHILD);
    pid = child_until(&end);
    op->h = pid;
    op->deadline = io_now(io) + 10 * MS;
    SAME("one that runs on", whole(op), -ETIMEDOUT);
    op->deadline = TIME_NEVER;
    if (flies()) {
        SAME("still", io_submit(io, op), 0);
        io_cancel(io, op);
        CHECK("cancelled", next() == op && op->result == -ECANCELED);
    }
    sys_kill(pid, 9);
    SAME("killed", whole(op), 0);
    sys_waitpid(pid, 0, out);
    sys_close_fd(end);
    io_op_free(op);
    settled();
}

/* a child that waits by operations for what it was given, which is a pipe that
   is as every other; the other ends are kept here */
static void inherited(void) {
    enum { N = 300000 };
    char *argv[5];
    int in[2], out[2], fds[3], n = 0;
    int64_t how[3];
    pipe_of(in, 2);
    pipe_of(out, 1);
    fds[0] = in[0]; fds[1] = out[1]; fds[2] = -1;
    for (int i = 0; i < 2; i++) SAME("not the child's", sys_fcntl(i ? out[0] : in[1], (int)sys_const("F_SETFD"), (int)sys_const("FD_CLOEXEC")), 0);
    argv[n++] = (char *)self;
    argv[n++] = (char *)"--backend";
    argv[n++] = (char *)io_backend(io);
    argv[n++] = (char *)"--echo";
    argv[n] = NULL;
    fflush(stdout);
    int64_t pid = sys_spawn(self, argv, NULL, 0, fds);
    CHECK("a child", pid > 0);
    sys_close_fd(in[0]);
    sys_close_fd(out[1]);
    IoOp *w = op_on(IO_WRITE, in[1], N), *r = op_on(IO_READ, out[0], N), *c = op_on(IO_CHILD, (int)pid, 0);
    if (flies()) {
        for (int i = 0; i < N; i++) w->data[i] = (char)(i * 11 + (i >> 8));
        w->how = r->how = IO_ALL;
        int over = io_submit(io, w);
        if (!io_submit(io, r)) until_over(r);
        if (!over) until_over(w);
        CHECK("all of it", w->result == N && r->result == N);
    } else {
        w->n = r->n = 6;
        memcpy(w->data, "hello\n", 6);
        r->how = IO_ALL;
        SAME("said", whole(w), 6);
        SAME("heard", whole(r), 6);
    }
    CHECK("the same", memcmp(w->data, r->data, (size_t)r->n) == 0);
    SAME("its input ends", shut(in[1]), 0);
    SAME("and so does its output", whole(r), 0);
    SAME("and it", whole(c), 0);
    SAME("which is waited for", sys_waitpid(pid, 0, how), 0);
    CHECK("and found nothing wrong", how[1] == 0 && how[2] == 7);
    shut(out[0]);
    io_op_free(w); io_op_free(r); io_op_free(c);
    settled();
}
static int echo(void) {
    IoOp *r = op_on(IO_READ, 0, 5000), *w = op_on(IO_WRITE, 1, 5000);
    w->how = IO_ALL;
    for (;;) {
        /* now and then it is given up, and what comes is not lost by it */
        if (!io_submit(io, r)) { if (flies() && w->n % 3 == 0) io_cancel(io, r); until_over(r); }
        if (r->result == -ECANCELED) { w->n = 1; continue; }
        if (r->result <= 0) break;
        memcpy(w->data, r->data, (size_t)r->result);
        w->n = r->result;
        if (whole(w) != w->n) return 1;
    }
    int64_t end = r->result;
    io_op_free(r);
    io_op_free(w);
    return end == 0 && fails == 0 ? 7 : 2;
}
/* a child on a terminal, which it waits for by operations */
static void terminals(void) {
    char *argv[5], heard[8192];
    int64_t how[3];
    int out[3], n = 0, got = 0;
    argv[n++] = (char *)self;
    argv[n++] = (char *)"--backend";
    argv[n++] = (char *)io_backend(io);
    argv[n++] = (char *)"--terminal";
    argv[n] = NULL;
    fflush(stdout);
    int64_t pid = sys_pty_spawn(self, argv, NULL, NULL, 80, 25, out);
    if (pid < 0) { CHECK("no terminals here", errno == ENOSYS); return; }
    IoOp *r = op_on(IO_READ, out[0], 500), *w = op_on(IO_WRITE, out[1], 6), *c = op_on(IO_CHILD, (int)pid, 0);
    memcpy(w->data, UNIX ? "typed\n" : "typed\r", 6);
    /* what it writes is read until it has said `ready`, and then on, so that
       it can end */
    int typed = 0;
    r->deadline = io_now(io) + 60000 * MS;
    for (;;) {
        if (!io_submit(io, r)) until_over(r);
        if (r->result <= 0) break;
        if (got + r->result >= (int64_t)sizeof heard) got = 0;
        memcpy(heard + got, r->data, (size_t)r->result);
        got += (int)r->result;
        heard[got] = 0;
        if (!typed && strstr(heard, "ready")) { typed = 1; SAME("typed", whole(w), 6); }
        if (typed && strstr(heard, "bye")) break;
    }
    if (!typed || !strstr(heard, "bye")) FAIL("terminals: %lld, after %s", (long long)r->result, heard);
    c->deadline = r->deadline;
    SAME("it ends", whole(c), 0);
    if (c->ended != IO_RAN) sys_kill(pid, 9);
    SAME("which is waited for", sys_waitpid(pid, 0, how), 0);
    CHECK("and found nothing wrong", how[1] == 0 && how[2] == 7);
    SAME("the terminal goes", sys_pty_close(out[2]), 0);
    io_op_free(r); io_op_free(w); io_op_free(c);
    settled();
}
static int on_terminal(void) {
    int bad = sys_desc_kind(0) != 3, q = NET_EV_READ;
    IoOp *r = op_on(IO_READ, 0, 100), *w = op_on(IO_WRITE, 1, 100), *e = op_on(IO_POLL, 0, 0);
    if (flies()) {
        for (int i = 0; i < 5; i++) {
            bad |= (io_submit(io, r) != 0) << 1;
            if (i & 1) quiet(2);
            io_cancel(io, r);
            bad |= (next() != r || r->ended != IO_CANCELLED) << 2;
        }
        r->deadline = io_now(io) + 20 * MS;
        bad |= (whole(r) != -ETIMEDOUT) << 3;
        r->deadline = TIME_NEVER;
        /* a write goes on while a read waits, and so does a look */
        e->events = NET_EV_READ;
        io_submit(io, r);
        io_submit(io, e);
        quiet(2);
        bad |= (sys_poll(&(int){ 0 }, &q, 1, 0, NULL) != 0) << 4;
    }
    memcpy(w->data, "ready\r\n", w->n = 7);
    bad |= (whole(w) != 7) << 5;
    if (flies()) until_over(r); else whole(r);
    int64_t n = r->result;
    bad |= (n < 6 || memcmp(r->data, "typed", 5) != 0) << 6;
    if (flies()) { io_cancel(io, e); until_over(e); }
    memcpy(w->data, "bye\r\n", w->n = 5);
    whole(w);
    io_op_free(r); io_op_free(w); io_op_free(e);
    return bad ? 100 + bad : 7;
}

/* ---- calls on helpers */
typedef struct {
    int open, began;   /* atomic */
    int pipe;          /* not 0: opened by a byte, and the helper is still until then */
} Gate;
static int64_t through_gate(void *data, int64_t room) {
    Gate *g;
    memcpy(&g, data, sizeof g);
    __atomic_add_fetch(&g->began, 1, __ATOMIC_SEQ_CST);
    if (g->pipe) sys_read_fd(g->pipe, data, 1, NULL);
    else while (!__atomic_load_n(&g->open, __ATOMIC_SEQ_CST)) sys_time_sleep(200);
    ((char *)data)[room - 1] = 'z';
    return 42;
}
static int64_t doubled(void *data, int64_t room) {
    int64_t n;
    (void)room;
    memcpy(&n, data, sizeof n);
    n *= 2;
    memcpy(data, &n, sizeof n);
    return n;
}
static int dropped;   /* atomic */
static void count_drop(int64_t result, void *data, int64_t room) {
    (void)data; (void)room;
    __atomic_add_fetch(&dropped, (int)result, __ATOMIC_SEQ_CST);
}
static IoOp *gated(Gate *g) {
    IoOp *op = op_on(IO_CALL, -1, 64);
    memcpy(op->data, &g, sizeof g);
    op->call = through_gate;
    return op;
}
static void until_began(Gate *g, int n) {
    int64_t until = sys_clock_ns() + 10000 * MS;
    while (__atomic_load_n(&g->began, __ATOMIC_SEQ_CST) < n) {
        if (sys_clock_ns() > until) { FAIL("%s: no helper began", running); exit(1); }
        sys_time_sleep(200);
    }
}
static void calls(void) {
    for (int64_t i = 0; i < 50; i++) {
        IoOp *op = op_on(IO_CALL, -1, 8);
        memcpy(op->data, &i, 8);
        op->call = doubled;
        SAME("a call's result", whole(op), 2 * i);
        int64_t n;
        memcpy(&n, op->data, 8);
        SAME("and what it wrote", n, 2 * i);
        io_op_free(op);
    }
    settled();
}
static void full_pool(void) {
    enum { N = 7, HELPERS = 2 };
    IoHubOptions options = { .backend = backend, .helpers = HELPERS };
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    if (!flies()) { io_hub_free(h); return; }
    io = context(h);
    Gate g = { 0, 0, 0 };
    IoOp *op[N];
    for (int i = 0; i < N; i++) { op[i] = gated(&g); SAME("a call that waits", io_submit(io, op[i]), 0); }
    until_began(&g, HELPERS);
    quiet(5);
    SAME("no more than there are helpers", __atomic_load_n(&g.began, __ATOMIC_SEQ_CST), HELPERS);
    /* one in the queue ends at once, and never begins */
    io_cancel(io, op[4]);
    CHECK("cancelled in the queue", io_take(io) == op[4] && op[4]->result == -ECANCELED && op[4]->ended == IO_CANCELLED);
    op[N - 1]->deadline = io_now(io);   /* (too late: it is submitted) */
    /* one that a helper is in ends when it ends, unless nobody needs to know */
    io_cancel(io, op[0]);
    quiet(5);
    /* sockets go on while every helper is taken */
    int s[2];
    pair(NET_STREAM, s);
    put(s[0], "on");
    SAME("what needs no helper goes on", whole_free(op_on(IO_RECV, s[1], 8)), 2);
    shut(s[0]); shut(s[1]);
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    for (int i = 0; i < N - 1; i++) {
        IoOp *o = next();
        SAME("each ends, the cancelled one that ran too", o->result, 42);
        CHECK("as it ran", o->ended == IO_RAN && o->data[63] == 'z');
    }
    SAME("all but the one", __atomic_load_n(&g.began, __ATOMIC_SEQ_CST), N - 1);
    for (int i = 0; i < N; i++) io_op_free(op[i]);
    settled();
    io_free(io);
    io_hub_free(h);
    io = was;
}
/* a call that nobody needs to know the end of, and one nobody waits for */
static void left_calls(void) {
    if (!flies()) return;
    static Gate g;
    g.open = g.began = 0;
    __atomic_store_n(&dropped, 0, __ATOMIC_SEQ_CST);
    IoOp *a = gated(&g), *b = gated(&g), *c = gated(&g);
    a->how = b->how = IO_MAY_LEAVE;
    a->drop = b->drop = c->drop = count_drop;
    io_submit(io, a);
    io_submit(io, c);
    until_began(&g, 2);
    b->deadline = io_now(io) + 100 * MS;
    SAME("submitted in time", io_submit(io, b), 0);
    until_began(&g, 3);
    io_cancel(io, a);
    CHECK("over at once", io_take(io) == a && a->result == -ECANCELED && a->data == NULL);
    CHECK("at its deadline", next() == b && b->result == -ETIMEDOUT && b->ended == IO_TIMED_OUT && b->data == NULL);
    io_abandon(io, c);
    settled();
    io_op_free(a);
    io_op_free(b);
    SAME("nothing dropped yet", __atomic_load_n(&dropped, __ATOMIC_SEQ_CST), 0);
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    for (int i = 0; i < 20000 && __atomic_load_n(&dropped, __ATOMIC_SEQ_CST) < 3 * 42; i++) sys_time_sleep(200);
    SAME("each result is given back once", __atomic_load_n(&dropped, __ATOMIC_SEQ_CST), 3 * 42);
    /* on memory of the caller's, which no helper may keep: the record, and
       what waits for it, stay until the helper is done */
    char mine[64];
    Gate *own = &g;
    g.open = g.began = 0;
    IoOp *d = op_on(IO_CALL, -1, 0);
    memcpy(mine, &own, sizeof own);
    d->data = mine;
    d->room = sizeof mine;
    d->call = through_gate;
    d->how = IO_MAY_LEAVE;
    io_submit(io, d);
    until_began(&g, 1);
    io_cancel(io, d);
    quiet(2);
    SAME("in flight still", io_in_flight(io), 1);
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    CHECK("until it is done", next() == d && d->result == 42 && mine[63] == 'z');
    io_op_free(d);
    quiet(1);
}

/* ---- opens, and calls that are cut short */
#if defined(SIGRTMAX)
static int64_t who_helps(void *data, int64_t room) {
    uint64_t me = sys_thread_me();
    memcpy(data, &me, (size_t)room);
    return 1;
}
#endif
/* until h's helpers are at rest */
static void helpers_rest(IoHub *h) {
    for (int i = 0; io_hub_busy(h) && i < 10000; i++) sys_time_sleep(1000);
    SAME("no helper is in a call", io_hub_busy(h), 0);
}
#if UNIX
static IoOp *opening(const char *name, const char *flags) {
    IoOp *op = path_op(IO_OPEN, name, NULL);
    op->flags = (int)sys_const(flags);
    return op;
}
/* the other end of a pipe that somebody's open waits at, or -1 */
static int writer_now(const char *name) { return sys_openf(name, (int)(sys_const("O_WRONLY") | sys_const("O_NONBLOCK")), 0); }
static void nobody_reads(const char *what, const char *name) {
    errno = 0;
    int fd = writer_now(name);
    if (fd >= 0 || errno != ENXIO) FAIL("%s: %s: somebody has the pipe open to read", running, what);
    if (fd >= 0) sys_close_fd(fd);
}
static void not_ours(int sig) { (void)sig; }
#endif
/* whether the system has the signal that ends a helper's call: qemu, which gives
   the program two signals fewer than it says, refuses to send it, and there the
   calls are left */
static int can_cut(void) {
#if UNIX && defined(SIGRTMAX)
    struct sigaction none, before;
    memset(&none, 0, sizeof none);
    none.sa_handler = SIG_IGN;
    sigaction(SIGRTMAX - 2, &none, &before);
    int can = pthread_kill(pthread_self(), SIGRTMAX - 2) == 0;
    sigaction(SIGRTMAX - 2, &before, NULL);
    return can;
#else
    return !UNIX;
#endif
}
/* the open of a pipe waits for who opens the other end. Many wait at once, for
   each other too, whatever the number of the calls that helpers make else,
   and those are made meanwhile */
static void opens(void) {
#if UNIX
    enum { N = 40 };
    char name[N][32];
    IoOp *r[N], *w[N];
    IoHubOptions options = { .backend = backend, .helpers = 1 };
    if (!flies()) return;
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    io = context(h);
    for (int i = 0; i < N; i++) {
        snprintf(name[i], sizeof name[i], "io_test.q%d", i);
        SAME("a pipe with a name", sys_mkfifo(name[i], 0600), 0);
        r[i] = opening(name[i], "O_RDONLY");
        SAME("its open waits", io_submit(io, r[i]), 0);
    }
    quiet(20);
    int64_t v = 21;
    IoOp *c = op_on(IO_CALL, -1, 8);
    memcpy(c->data, &v, 8);
    c->call = doubled;
    SAME("a call beside them", whole_free(c), 42);
    for (int i = 0; i < N; i++) io_submit(io, w[i] = opening(name[i], "O_WRONLY"));
    for (int i = 0; i < 2 * N; i++) { IoOp *o = next(); CHECK("each is open", o->ended == IO_RAN && o->result >= 0); }
    for (int i = 0; i < N; i++) {
        char b = (char)i, got = -1;
        SAME("written", sys_write_fd((int)w[i]->result, &b, 1), 1);
        CHECK("to its own reader", sys_read_fd((int)r[i]->result, &got, 1, NULL) == 1 && got == b);
        sys_close_fd((int)w[i]->result); sys_close_fd((int)r[i]->result);
        io_op_free(w[i]); io_op_free(r[i]);
        if (i > 0) SAME("gone", sys_remove(name[i]), 0);
    }
    /* one that is given up leaves nobody at the pipe */
    for (int i = 0; can_cut() && i < 20; i++) {
        IoOp *o = opening(name[0], "O_RDONLY");
        int64_t t = io_now(io);
        if (i % 2) o->deadline = t + 10 * MS;
        SAME("it waits", io_submit(io, o), 0);
        if (i % 4 == 0) quiet(10);
        if (i % 2 == 0) io_cancel(io, o);
        CHECK("given up", next() == o);
        SAME("for what", o->ended, i % 2 ? IO_TIMED_OUT : IO_CANCELLED);
        SAME("so it says", o->result, i % 2 ? -ETIMEDOUT : -ECANCELED);
        CHECK("soon", io_now(io) - t < 5000 * MS);
        nobody_reads("given up", name[0]);
        io_op_free(o);
    }
    IoOp *o;
    if (can_cut()) {
        o = opening(name[0], "O_RDONLY");
        io_submit(io, o);
        quiet(10);
        io_abandon(io, o);
        for (int i = 0; io_in_flight(io) && i < 1000; i++) io_wait(io, io_now(io) + 10 * MS);
        settled();
        nobody_reads("abandoned", name[0]);
    }
    /* one that was open first is the caller's */
    o = opening(name[0], "O_RDONLY");
    io_submit(io, o);
    quiet(10);
    int fd = writer_now(name[0]);
    CHECK("the pipe has a reader", fd >= 0);
    helpers_rest(h);
    io_cancel(io, o);
    CHECK("it was open before", next() == o && o->ended == IO_RAN && o->result >= 0);
    sys_close_fd(fd); sys_close_fd((int)o->result);
#if defined(SIGRTMAX)
    /* a signal that was meant for the helper's call before is none of an open's */
    uint64_t helper;
    c = op_on(IO_CALL, -1, sizeof helper);
    c->call = who_helps;
    SAME("who helps", whole(c), 1);
    memcpy(&helper, c->data, sizeof helper);
    io_op_free(c);
    helpers_rest(h);
    SAME("it waits", io_submit(io, o), 0);
    for (int i = 0; i < 5; i++) { quiet(4); pthread_kill((pthread_t)(uintptr_t)helper, SIGRTMAX - 2); }
    quiet(4);
    fd = writer_now(name[0]);
    CHECK("it waits all the same", fd >= 0);
    CHECK("and comes to its end", next() == o && o->ended == IO_RAN && o->result >= 0);
    sys_close_fd(fd); sys_close_fd((int)o->result);
    /* where the program has that signal for itself the open is left to the
       helper, which closes what it gets */
    struct sigaction mine, before;
    memset(&mine, 0, sizeof mine);
    mine.sa_handler = not_ours;
    sigaction(SIGRTMAX - 2, &mine, &before);
    io_submit(io, o);
    quiet(10);
    io_cancel(io, o);
    CHECK("left, and over at once", io_take(io) == o && o->result == -ECANCELED && o->data == NULL);
    fd = writer_now(name[0]);
    CHECK("the helper is at the pipe still", fd >= 0);
    int64_t n = 1;
    for (int i = 0; i < 10000 && (n = sys_write_fd(fd, "x", 1)) == 1; i++) sys_time_sleep(1000);
    CHECK("and lets go of it", n < 0 && errno == EPIPE);
    sys_close_fd(fd);
    sigaction(SIGRTMAX - 2, &before, NULL);
#endif
    io_op_free(o);
    SAME("gone", sys_remove(name[0]), 0);
    settled();
    io_free(io);
    io_hub_free(h);
    io = was;
#endif
}

/* a read of one byte from a pipe, as a call that can be cut short is made */
typedef struct {
    int fd, began;   /* began: atomic */
    int heeds;       /* it asks its word; not 0 and not 1: so many milliseconds before the read, and not again */
    int cuts;        /* how often the read was ended for it */
} Reads;
static int64_t reads(void *data, int64_t room) {
    Reads *r;
    const volatile int *cut = io_cut();
    (void)room;
    memcpy(&r, data, sizeof r);
    __atomic_store_n(&r->began, 1, __ATOMIC_SEQ_CST);
    if (r->heeds > 1) {
        while (!__atomic_load_n(cut, __ATOMIC_SEQ_CST)) sys_time_sleep(100);
        for (int64_t until = sys_clock_ns() + r->heeds * MS; sys_clock_ns() < until;) sys_time_sleep(100);
    }
    while (r->heeds != 1 || !__atomic_load_n(cut, __ATOMIC_SEQ_CST)) {
        char c = 0;
        int ended;
#if defined(_WIN32)
        DWORD n = 0;
        if (ReadFile((HANDLE)_get_osfhandle(r->fd), &c, 1, &n, NULL)) return c;
        ended = GetLastError() == ERROR_OPERATION_ABORTED;
        if (r->heeds == 0) sys_time_sleep(1000);   /* (who ends a call waits for one that follows at once: sys_thread_cut) */
#elif UNIX
        if (read(r->fd, &c, 1) >= 0) return c;
        ended = errno == EINTR;
#else
        ended = 0;
#endif
        if (!ended) return -EIO;
        r->cuts++;
        if (r->heeds > 1) break;
    }
    return -EINTR;
}
static IoOp *reading(Io *c, Reads *r) {
    IoOp *op = io_op(c, IO_CALL, 64);
    memcpy(op->data, &r, sizeof r);
    op->call = reads;
    op->how = IO_CUT;
    r->began = r->cuts = 0;
    SAME("a call that reads", io_submit(c, op), 0);
    for (int i = 0; i < 10000 && !__atomic_load_n(&r->began, __ATOMIC_SEQ_CST); i++) sys_time_sleep(1000);
    return op;
}
static void cuts(void) {
    int p[2];
    if (!flies() || (!UNIX && strcmp(io_backend(io), "port") != 0)) return;
    SAME("a pipe", sys_pipe(p), 0);
    Reads r = { p[0], 0, 1, 0 };
    if (!can_cut()) {
        IoOp *op = reading(io, &r);
        io_cancel(io, op);
        CHECK("left, and over at once", io_take(io) == op && op->result == -ECANCELED && op->data == NULL);
        io_op_free(op);
        SAME("a byte", sys_write_fd(p[1], "-", 1), 1);
        helpers_rest(hub);
        sys_close_fd(p[0]); sys_close_fd(p[1]);
        settled();
        return;
    }
    /* it is over once the call is, which is soon */
    for (int i = 0; i < 20; i++) {
        int64_t t = io_now(io);
        IoOp *op = reading(io, &r);
        if (i & 1) quiet(3);
        io_cancel(io, op);
        CHECK("cut short", next() == op && op->result == -ECANCELED && op->ended == IO_CANCELLED && op->data);
        CHECK("soon", io_now(io) - t < 5000 * MS);
        io_op_free(op);
    }
    /* told between its look at the word and the call of the system's */
    r.heeds = 20;
    IoOp *op = reading(io, &r);
    io_cancel(io, op);
    CHECK("cut short all the same", next() == op && op->ended == IO_CANCELLED);
    SAME("by one that came later", r.cuts, 1);
    io_op_free(op);
    /* one that no signal ends has its own result, and is told seldom meanwhile */
    r.heeds = 0;
    op = reading(io, &r);
    io_cancel(io, op);
    quiet(400);
    SAME("it is in it still", io_in_flight(io), 1);
    SAME("a byte", sys_write_fd(p[1], "*", 1), 1);
    CHECK("it came to its end", next() == op && op->result == '*' && op->ended == IO_RAN);
    if (r.cuts < 4 || r.cuts > 12) FAIL("%s: told %d times in 400 ms", running, r.cuts);
    io_op_free(op);
#if defined(SIGRTMAX)
    /* and one that cannot be cut short hears nothing of what was sent late to
       the helper it has */
    IoHubOptions options = { .backend = backend, .helpers = 1 };
    IoHub *h = io_hub_new(&options);
    Io *one = context(h);
    uint64_t helper;
    r.heeds = 1;
    op = reading(one, &r);
    io_cancel(one, op);
    CHECK("cut short", next_on(one) == op && op->ended == IO_CANCELLED);
    op->call = who_helps;
    op->room = sizeof helper;
    helpers_rest(h);
    if (!io_submit(one, op)) next_on(one);
    memcpy(&helper, op->data, sizeof helper);
    io_op_free(op);
    helpers_rest(h);
    r.heeds = 0;
    op = io_op(one, IO_CALL, 64);
    Reads *at = &r;
    memcpy(op->data, &at, sizeof at);
    op->call = reads;
    r.began = r.cuts = 0;
    io_submit(one, op);
    for (int i = 0; i < 10000 && !__atomic_load_n(&r.began, __ATOMIC_SEQ_CST); i++) sys_time_sleep(1000);
    for (int i = 0; i < 5; i++) { pthread_kill((pthread_t)(uintptr_t)helper, SIGRTMAX - 2); sys_time_sleep(2000); }
    SAME("a byte", sys_write_fd(p[1], "/", 1), 1);
    CHECK("not cut", next_on(one) == op && op->result == '/');
    SAME("nor ended for it", r.cuts, 0);
    io_op_free(op);
    io_free(one);
    io_hub_free(h);
#endif
    /* a context that goes waits for the one, and not for the other */
    Io *mine = context(hub);
    r.heeds = 1;
    __atomic_store_n(&dropped, 0, __ATOMIC_SEQ_CST);
    reading(mine, &r)->drop = count_drop;
    io_free(mine);
    helpers_rest(hub);
    mine = context(hub);
    r.heeds = 0;
    op = reading(mine, &r);
    io_free(mine);
    SAME("in the call still", io_hub_busy(hub), 1);
    SAME("a byte", sys_write_fd(p[1], "+", 1), 1);
    helpers_rest(hub);
    SAME("nothing to give back", __atomic_load_n(&dropped, __ATOMIC_SEQ_CST), 0);
    settled();
    sys_close_fd(p[0]); sys_close_fd(p[1]);
}
/* a descriptor that a call is about is closed once the call is over, which its
   close brings about */
static void closed_calls(void) {
    if (!flies() || (!UNIX && strcmp(io_backend(io), "port") != 0)) return;
    for (int way = 0; way < 2; way++) {
        int p[2];
        SAME("a pipe", sys_pipe(p), 0);
        Reads r = { p[0], 0, 1, 0 }, *at = &r;
        IoOp *op = op_on(IO_CALL, p[0], 64);
        memcpy(op->data, &at, sizeof at);
        op->call = reads;
        op->how = IO_CUT;
        SAME("a call about it", io_submit(io, op), 0);
        for (int i = 0; i < 10000 && !__atomic_load_n(&r.began, __ATOMIC_SEQ_CST); i++) sys_time_sleep(1000);
        int64_t closed = -1;
        if (way == 0) closed = shut(p[0]);
        else CHECK("known", io_close_now(io, p[0], -1, &closed));
        SAME("closed", closed, 0);
        CHECK("and the call over", next() == op && op->result == -EBADF && op->ended == IO_CLOSED);
        SAME("it was cut short", __atomic_load_n(&r.began, __ATOMIC_SEQ_CST), 1);
        io_op_free(op);
        sys_close_fd(p[1]);
        settled();
    }
}
/* a command that a helper begins holds back the signals that the program does,
   and not all of them, as the helper. (posix_spawn is this one: not every
   shell tells, since some let go of them all) */
#if UNIX
static sigset_t begins_with;
static char begins_as[40];
int posix_spawn(pid_t *pid, const char *path, const posix_spawn_file_actions_t *files, const posix_spawnattr_t *how,
                char *const argv[], char *const envp[]) {
    (void)pid; (void)path; (void)files; (void)envp;
    begins_as[0] = 0;
    for (int i = 0; argv[i]; i++) strcat(strcat(begins_as, argv[i]), "|");
    sigfillset(&begins_with);
    posix_spawnattr_getsigmask(how, &begins_with);
    return ENOENT;
}
static int64_t command(void *data, int64_t room) { (void)room; return sys_system(data); }
#endif
static void commands(void) {
#if UNIX
    if (!flies()) return;
    IoHubOptions options = { .backend = backend, .helpers = 1 };
    sigset_t held, was_held;
    sigemptyset(&held);
    sigaddset(&held, SIGUSR1);
    pthread_sigmask(SIG_BLOCK, &held, &was_held);
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    io = context(h);
    for (int helped = 0; helped < 2; helped++) {
        IoOp *op = op_on(IO_CALL, -1, 8);
        memcpy(op->data, "-x", 3);
        op->call = command;
        SAME("no shell", helped ? whole(op) : command(op->data, 0), 127);
        CHECK("a command, not an option", strcmp(begins_as, "sh|-c|--|-x|") == 0);
        CHECK("what the program holds back", sigismember(&begins_with, SIGUSR1) == 1);
        CHECK("and nothing else", !sigismember(&begins_with, SIGTERM) && !sigismember(&begins_with, SIGPIPE) && !sigismember(&begins_with, SIGCHLD));
        io_op_free(op);
    }
    settled();
    io_free(io);
    io_hub_free(h);
    io = was;
    pthread_sigmask(SIG_SETMASK, &was_held, NULL);
#endif
}
/* calls that may wait for each other are counted apart */
static void long_calls(void) {
    enum { N = 5 };
    IoHubOptions options = { .backend = backend, .helpers = 1, .longs = 3 };
    if (!flies()) return;
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    io = context(h);
    Gate g = { 0, 0, 0 }, b = { 0, 0, 0 };
    IoOp *op[N], *c[2];
    for (int i = 0; i < N; i++) { op[i] = gated(&g); op[i]->how = IO_LONG; SAME("a long one", io_submit(io, op[i]), 0); }
    until_began(&g, 3);
    for (int i = 0; i < 2; i++) { c[i] = gated(&b); SAME("one that is not", io_submit(io, c[i]), 0); }
    until_began(&b, 1);
    quiet(5);
    SAME("as many of the one", __atomic_load_n(&g.began, __ATOMIC_SEQ_CST), 3);
    SAME("and of the other", __atomic_load_n(&b.began, __ATOMIC_SEQ_CST), 1);
    __atomic_store_n(&b.open, 1, __ATOMIC_SEQ_CST);
    for (int i = 0; i < 2; i++) SAME("those are over", next()->result, 42);
    quiet(5);
    SAME("which makes no room", __atomic_load_n(&g.began, __ATOMIC_SEQ_CST), 3);
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    for (int i = 0; i < N; i++) SAME("and those", next()->result, 42);
    for (int i = 0; i < N; i++) io_op_free(op[i]);
    for (int i = 0; i < 2; i++) io_op_free(c[i]);
    settled();
    io_free(io);
    io_hub_free(h);
    io = was;
}

/* no thread is to be had for one more helper: a call that may wait is refused
   while every helper is in one, and one that ends by itself is made here */
#if UNIX && defined(RLIMIT_NPROC)
static void *nothing(void *x) { return x; }
#endif
static void no_threads(void) {
#if UNIX && defined(RLIMIT_NPROC)
    IoHubOptions options = { .backend = backend, .helpers = 2, .longs = 3 };
    if (!flies()) return;
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    io = context(h);
    Gate g = { 0, 0, 0 };
    IoOp *first = gated(&g), *second = gated(&g), *brief = op_on(IO_CALL, -1, 8);
    first->how = second->how = IO_LONG;
    SAME("a long one", io_submit(io, first), 0);
    until_began(&g, 1);
    struct rlimit limit, none;
    getrlimit(RLIMIT_NPROC, &limit);
    none = limit;
    none.rlim_cur = 0;
    pthread_t t;
    if (setrlimit(RLIMIT_NPROC, &none) == 0) {
        if (pthread_create(&t, NULL, nothing, NULL) == 0) pthread_join(t, NULL);   /* (who may do all has threads all the same) */
        else {
            int64_t n = 21;
            SAME("no second", io_submit(io, second), 1);
            SAME("which it is told", second->result, -ENOMEM);
            SAME("and did not begin", __atomic_load_n(&g.began, __ATOMIC_SEQ_CST), 1);
            memcpy(brief->data, &n, 8);
            brief->call = doubled;
            SAME("one that ends is made here", io_submit(io, brief), 1);
            SAME("as anywhere", brief->result, 42);
        }
        setrlimit(RLIMIT_NPROC, &limit);
    }
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    CHECK("the first is over", next() == first && first->result == 42);
    io_op_free(first);
    io_op_free(second);
    io_op_free(brief);
    settled();
    io_free(io);
    io_hub_free(h);
    io = was;
#endif
}

/* ---- ends that are asked for */
static void cancels(void) {
    int s[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 8);
    /* before anything is looked at */
    io_submit(io, r);
    io_cancel(io, r);
    CHECK("before", next() == r && r->result == -ECANCELED && r->ended == IO_CANCELLED);
    /* while the owner has slept on it */
    io_submit(io, r);
    quiet(3);
    io_cancel(io, r);
    io_cancel(io, r);
    CHECK("during", next() == r && r->ended == IO_CANCELLED);
    quiet(1);
    /* the data is there and the end is known, but not taken */
    io_submit(io, r);
    put_past(s[0], "first");
    int64_t until = io_now(io) + 10000 * MS;
    while (!(io_wait(io, until) & (IO_OVER | IO_ELAPSED))) { }
    io_cancel(io, r);
    CHECK("after: it stays as it ended", next() == r && r->result == 5 && r->ended == IO_RAN);
    io_cancel(io, r);
    quiet(1);
    /* the data has come and nobody has looked: one of the two, and no byte
       lost */
    io_submit(io, r);
    put(s[0], "second");
    io_cancel(io, r);
    CHECK("between", next() == r);
    if (r->ended == IO_CANCELLED) SAME("the bytes are there still", whole(r), 6);
    else SAME("the bytes came", r->result, 6);
    /* the other operations of the socket go on */
    IoOp *q = op_on(IO_RECV, s[1], 8);
    io_submit(io, r);
    io_submit(io, q);
    io_cancel(io, r);
    CHECK("the one", next() == r);
    put(s[0], "third");
    CHECK("and not the other", next() == q && q->result == 5);
    io_op_free(r);
    io_op_free(q);
    shut(s[0]); shut(s[1]);
    settled();
}
static void deadlines(void) {
    int s[2];
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 100);
    /* one that has passed fails what would not have waited */
    put(s[0], "ready");
    r->deadline = io_now(io) - 1;
    SAME("past already", io_submit(io, r), 1);
    CHECK("not tried", r->result == -ETIMEDOUT && r->ended == IO_TIMED_OUT);
    r->deadline = io_now(io) + 10000 * MS;
    SAME("the bytes are there still", whole(r), 5);
    int64_t t = io_now(io);
    r->deadline = t + 20 * MS;
    SAME("in time", whole(r), -ETIMEDOUT);
    t = io_now(io) - t;
    CHECK("not before its time", t >= 20 * MS);
    CHECK("nor long after", t < 5000 * MS);
    /* some of what was asked for has come: it is not lost */
    if (flies()) {
        r->how = IO_ALL;
        r->deadline = io_now(io) + 100 * MS;
        SAME("not all", io_submit(io, r), 0);
        put(s[0], "some");
        CHECK("late", next() == r && r->result == -ETIMEDOUT);
        CHECK("with what had come", r->moved == 4 && memcmp(r->data, "some", 4) == 0);
        r->how = 0;
        /* a deadline that is not met is taken back */
        r->deadline = io_now(io) + 2000 * MS;
        io_submit(io, r);
        put(s[0], "early");
        CHECK("in time", next() == r && r->result == 5);
        quiet(5);
    }
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* a completion against a deadline and a cancel, again and again: an
   operation ends once, and every byte sent is received once */
static void races(void) {
    int s[2];
    int64_t sent = 0, came = 0;
    uint32_t seed = 7;
    int timed = 0, ran = 0;
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 100);
    for (int i = 0; i < 3000; i++) {
        seed = seed * 1664525u + 1013904223u;
        uint32_t k = seed >> 16;
        r->deadline = io_now(io) + k % 40 * 1000;
        int over = io_submit(io, r);
        if (k & 64) { put(s[0], "x"); sent++; }
        if (!over && (k & 128) && (k & 1)) io_cancel(io, r);
        if (!over) CHECK("one end", next() == r);
        CHECK("and no other", io_take(io) == NULL);
        if (r->ended == IO_RAN) { came += r->result; ran++; } else { SAME("nothing with it", r->moved, 0); timed++; }
    }
    r->deadline = TIME_NEVER;
    if (came < sent) came += whole(r);
    SAME("every byte once", came, sent);
    CHECK("both ways", timed > 10 && ran > 10);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* who asked has gone: the record stays until the system lets go of it */
static void abandoned(void) {
    int s[2], an;
    char addr[NET_ADDR_MAX];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *r;
    for (int slept = 0; slept < 2; slept++) {   /* before the system may have it, and after */
        r = op_on(IO_RECV, s[1], 1000);
        io_submit(io, r);
        if (slept) quiet(1);
        io_abandon(io, r);
        quiet(2);
        put(s[0], "for the next");
        SAME("the next one gets it", whole_free(op_on(IO_RECV, s[1], 100)), 12);
    }
    /* over, and not taken */
    r = op_on(IO_RECV, s[1], 1000);
    io_submit(io, r);
    put_past(s[0], "x");
    while (!(io_wait(io, TIME_NEVER) & IO_OVER)) { }
    io_abandon(io, r);
    CHECK("not given", io_take(io) == NULL);
    shut(s[0]); shut(s[1]);
    /* a socket that was accepted for nobody is closed */
    int l = listener(addr, &an, 4), c = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
    IoOp *a = op_on(IO_ACCEPT, l, 0), *o = connecting(c, addr, an);
    io_submit(io, a);
    io_submit(io, o);
    /* both are over, and only the connection is taken */
    while (io_in_flight(io) > 0) if (io_wait(io, io_now(io) + 10000 * MS) & IO_ELAPSED) { FAIL("no connection"); exit(1); }
    io_abandon(io, a);
    IoOp *left = io_take(io);
    CHECK("only the connection is left", left == NULL || left == o);
    SAME("connected", o->result, 0);
    io_op_free(o);
    r = op_on(IO_RECV, c, 1);
    shut(l);
    int64_t got = whole_free(r);
    CHECK("its peer hears so", got == 0 || got == -ECONNRESET);
    shut(c);
    settled();
}

/* ---- the closing of a descriptor that something waits for */
static void closes(void) {
    int s[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 8), *p = op_on(IO_POLL, s[1], 0), *c = op_on(IO_CLOSE, s[1], 0);
    p->events = NET_EV_READ;
    io_submit(io, r);
    io_submit(io, p);
    int over = io_submit(io, c), n = 0;
    for (int left = 3 - over; left--;) {
        IoOp *op = next();
        if (op == c) { SAME("closed last", n, 2); continue; }
        CHECK("under it", op->result == -EBADF && op->ended == IO_CLOSED);
        n++;
    }
    SAME("closed", c->result, 0);
    CHECK("the peer finds it gone", to_nobody(s[0]));
    /* the number is another socket's now, and its operations are its own */
    int t[2];
    pair(NET_STREAM, t);
    int again = t[0] == s[1] ? 0 : t[1] == s[1] ? 1 : -1;
    if (again >= 0) {
        r->h = t[again];
        io_submit(io, r);
        put(t[1 - again], "new");
        CHECK("the new one's", next() == r && r->result == 3);
    }
    shut(t[0]); shut(t[1]); shut(s[0]);
    /* what is not open */
    c->h = 1000000;
    CHECK("no descriptor", whole(c) < 0);
    io_op_free(r); io_op_free(p); io_op_free(c);
    settled();
}
/* a copy keeps what was closed open, and the number is given again: what the
   system still says of the old one is nobody's */
static void copies(void) {
    int p[2], q[2];
    if (!flies() || !UNIX) return;
    SAME("a pipe", sys_pipe(p), 0);
    IoOp *r = op_on(IO_READ, p[0], 8), *w;
    io_submit(io, r);
    int copy = sys_dup(p[0]);
    SAME("closed", shut(p[0]), 0);
    CHECK("under it", next() == r && r->ended == IO_CLOSED);
    SAME("a pipe", sys_pipe(q), 0);
    CHECK("the number again", q[0] == p[0]);
    r->h = q[0];
    SAME("nothing there", io_submit(io, r), 0);
    w = op_on(IO_WRITE, p[1], 1);
    IoOp *q0 = op_on(IO_POLL, q[0], 0);
    q0->events = NET_EV_READ;
    SAME("nor for a wait", io_submit(io, q0), 0);
    SAME("to the old one", whole(w), 1);
    quiet(5);
    io_cancel(io, q0);
    CHECK("which waits on", next() == q0 && q0->ended == IO_CANCELLED);
    io_op_free(q0);
    w->h = q[1];
    SAME("to the new one", whole(w), 1);
    CHECK("comes", next() == r && r->result == 1);
    shut(copy); shut(p[1]);
    /* closed by who does not know better: what waits is told once the number
       is used again, and the new one is served */
    IoOp *old = op_on(IO_READ, q[0], 8);
    io_submit(io, old);
    sys_close_fd(q[0]);
    SAME("a pipe", sys_pipe(p), 0);
    CHECK("the number again", p[0] == q[0]);
    r->h = p[0];
    r->how = IO_TRIED;
    if (strcmp(io_backend(io), "epoll") == 0) {
        SAME("nothing there", io_submit(io, r), 0);
        CHECK("the old one is told", next() == old && old->result == -EBADF);
        w->h = p[1];
        SAME("to the new one", whole(w), 1);
        CHECK("comes", next() == r && r->result == 1);
    } else { io_cancel(io, old); next(); }
    io_op_free(old); io_op_free(r); io_op_free(w);
    shut(p[0]); shut(p[1]); shut(q[1]);
    settled();
}
/* a helper is at work on it: the close waits for that, and for what is in the
   queue only until it has been taken out */
static void close_waits(void) {
    if (!flies()) return;
    IoHubOptions options = { .backend = backend, .helpers = 1 };
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    int p[2];
    SAME("a pipe", sys_pipe(p), 0);
    io = context(h);
    Gate g = { 0, 0, 0 };
    IoOp *in = gated(&g), *sync[3];
    io_submit(io, in);
    until_began(&g, 1);
    for (int i = 0; i < 3; i++) { sync[i] = op_on(IO_SYNC, p[0], 0); sync[i]->how = IO_SLOW; SAME("queued", io_submit(io, sync[i]), 0); }
    IoOp *shuts = op_on(IO_CLOSE, p[0], 0);
    SAME("the queue is given up", io_submit(io, shuts), 1);
    SAME("and it is closed", shuts->result, 0);
    io_op_free(shuts);
    for (int i = 0; i < 3; i++) {
        CHECK("in the order they were asked", io_take(io) == sync[i] && sync[i]->ended == IO_CLOSED);
        io_op_free(sync[i]);
    }
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    CHECK("the helper goes on", next() == in && in->result == 42);
    io_op_free(in);
    shut(p[1]);
    io_free(io);
    io_hub_free(h);
    io = was;

    int fd = file_of("io_test.f"), n = 0;
    enum { N = 40 };
    IoOp *w[N], *c = op_on(IO_CLOSE, fd, 0);
    for (int i = 0; i < N; i++) {
        w[i] = op_on(IO_WRITE, fd, 50000);
        memset(w[i]->data, 'a', 50000);
        w[i]->offset = i * 50000;
        w[i]->how = IO_SLOW;
        SAME("a helper's", io_submit(io, w[i]), 0);
    }
    int over = io_submit(io, c), late = 0;
    for (int left = N + 1 - over; left--;) {
        IoOp *op = next();
        if (op == c) { SAME("the close is last", n, N); continue; }
        n++;
        if (op->ended == IO_CLOSED) late++; else SAME("written before it was closed", op->result, 50000);
    }
    SAME("closed", c->result, 0);
    CHECK("some of each, or all of one", late >= 0 && late <= N);
    for (int i = 0; i < N; i++) io_op_free(w[i]);
    io_op_free(c);
    SAME("gone", whole_free(path_op(IO_UNLINK, "io_test.f", NULL)), 0);
    settled();
}

/* ---- timers and wakes */
static void timers(void) {
    Timer t[6] = { { 0 } };
    int64_t begin = io_now(io);
    static const int after[6] = { 30, 10, 20, 10, 5, 40 };   /* (the last two are not waited for) */
    static const int order[4] = { 1, 3, 2, 0 };
    for (int i = 0; i < 6; i++) SAME("set", io_timer_set(io, &t[i], begin + after[i] * MS), 0);
    io_timer_clear(io, &t[4]);
    io_timer_set(io, &t[5], begin + 10000 * MS);   /* (not due, however late the last of them is) */
    for (int i = 0; i < 4;) {
        int got = io_wait(io, TIME_NEVER);
        Timer *d = io_due(io);
        CHECK("due", (got & IO_DUE) && d);
        for (; d; d = io_due(io), i++) {
            CHECK("in order", i < 4 && d == &t[order[i]]);
            CHECK("not before its time", io_now(io) >= d->at);
        }
    }
    io_timer_clear(io, &t[5]);
    SAME("until", io_wait(io, io_now(io) + 2 * MS), IO_ELAPSED);
    SAME("only to look", io_wait(io, 0), IO_ELAPSED);
    /* due, and taken back before it is given; and set again */
    io_timer_set(io, &t[0], io_now(io));
    io_timer_set(io, &t[1], io_now(io));
    CHECK("due", io_wait(io, 0) & IO_DUE);
    io_timer_clear(io, &t[0]);
    io_timer_set(io, &t[1], io_now(io) + 3 * MS);
    CHECK("neither", io_due(io) == NULL);
    CHECK("the one that was set again", (io_wait(io, TIME_NEVER) & IO_DUE) && io_due(io) == &t[1] && !io_due(io));
}
typedef struct { Io *io; int n, done, said, heard, asks; } Caller;   /* said, heard: atomic; asks: by io_ask */
static void caller(SysThread *self, void *arg) {
    Caller *c = arg;
    (void)self;
    for (int i = 1; i <= c->n; i++) {
        __atomic_store_n(&c->said, i, __ATOMIC_SEQ_CST);
        (c->asks ? io_ask : io_wake)(c->io, NULL);
        /* now and then once the owner is asleep, else as it goes to sleep */
        if (i % 64 == 0) sys_time_sleep(300);
        while (__atomic_load_n(&c->heard, __ATOMIC_SEQ_CST) < i) { }
    }
}
/* no wake is lost: each is said once the one before has been heard, and who
   waits, waits for that alone */
static void wakes(void) {
    io_wake(io, NULL);
    io_wake(io, NULL);
    SAME("before the wait", io_wait(io, TIME_NEVER), IO_WOKEN);
    SAME("and heard once", io_wait(io, 0), IO_ELAPSED);
    Caller c = { io, 20000, 0, 0, 0, 0 };
    SysThread *t = sys_thread_start(caller, &c, 1 << 16);
    if (!t) return;
    while (c.done < c.n) {
        int got = io_wait(io, io_now(io) + 20000 * MS);
        if (got & IO_ELAPSED) { FAIL("wakes: lost, after %d", c.done); exit(1); }
        int said = __atomic_load_n(&c.said, __ATOMIC_SEQ_CST);
        if (said > c.done) { c.done = said; __atomic_store_n(&c.heard, said, __ATOMIC_SEQ_CST); }
    }
    sys_thread_join(t);
    io_wait(io, 0);
}
/* many threads at once, each with a word of its own */
enum { CALLERS = 6 };
static void many(int asks) {   /* so many of them ask for the thread, and the others wake it: what is said is said by the one word */
    static Caller c[CALLERS];
    SysThread *t[CALLERS];
    int left = CALLERS;
    memset(c, 0, sizeof c);
    for (int i = 0; i < CALLERS; i++) {
        c[i].io = io;
        c[i].n = 2000;
        c[i].asks = i < asks;
        t[i] = sys_thread_start(caller, &c[i], 1 << 16);
        if (!t[i]) return;
    }
    while (left) {
        int got = io_wait(io, io_now(io) + 20000 * MS);
        if (got & IO_ELAPSED) { FAIL("many wakes: lost"); exit(1); }
        left = 0;
        for (int i = 0; i < CALLERS; i++) {
            int said = __atomic_load_n(&c[i].said, __ATOMIC_SEQ_CST);
            if (said > c[i].done && got & (c[i].asks ? IO_ASKED : IO_WOKEN)) { c[i].done = said; __atomic_store_n(&c[i].heard, said, __ATOMIC_SEQ_CST); }
            left += c[i].done < c[i].n;
        }
    }
    for (int i = 0; i < CALLERS; i++) sys_thread_join(t[i]);
    io_wait(io, 0);
}
static void many_wakes(void) { many(0); }
static void many_asks(void) {
    io_ask(io, NULL);
    SAME("asked before the wait", io_wait(io, TIME_NEVER), IO_ASKED);
    SAME("and heard once", io_wait(io, 0), IO_ELAPSED);
    io_ask(io, NULL);
    io_wake(io, NULL);
    SAME("asked and woken", io_wait(io, TIME_NEVER), IO_ASKED | IO_WOKEN);
    io_ask(io, NULL);
    io_unasked(io);
    SAME("asked, and taken back", io_wait(io, 0), IO_ELAPSED);
    for (int i = 0; i < 3; i++) {
        many(CALLERS);
        many(CALLERS / 2);
    }
}
/* two contexts wake each other, each by its own */
typedef struct { Io *mine, *other; int rounds, lost; } Player;
static int rally(Player *a, int first) {
    for (int i = 0; i < a->rounds; i++) {
        if (first || i > 0) io_wake(a->other, a->mine);
        if (io_wait(a->mine, io_now(a->mine) + 20000 * MS) != IO_WOKEN) { a->lost = i + 1; return 0; }
    }
    if (!first) io_wake(a->other, a->mine);
    return 1;
}
static void plays(SysThread *self, void *arg) {
    Player *a = arg;
    (void)self;
    Io *mine = context(hub);
    __atomic_store_n(&a->mine, mine, __ATOMIC_SEQ_CST);
    while (!__atomic_load_n(&a->other, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
    rally(a, 0);
}
static void wakes_each_other(void) {
    Player a = { NULL, NULL, 5000, 0 }, b = { NULL, NULL, 5000, 0 };
    SysThread *t = sys_thread_start(plays, &b, 1 << 17);
    if (!t) return;
    while (!(a.other = __atomic_load_n(&b.mine, __ATOMIC_SEQ_CST))) sys_time_sleep(50);
    /* what this one has gathered meanwhile is not in the way */
    int s[2];
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 8);
    if (flies()) io_submit(io, r);
    a.mine = io;
    __atomic_store_n(&b.other, io, __ATOMIC_SEQ_CST);
    rally(&a, 1);
    SAME("no wake lost here", a.lost, 0);
    sys_thread_join(t);
    SAME("nor there", b.lost, 0);
    put(s[0], "still");
    if (flies()) CHECK("what was in flight is", until_over(r) == r);
    io_op_free(r);
    io_free(b.mine);
    shut(s[0]); shut(s[1]);
}
/* A context whose owner is elsewhere: another thread looks there in its place,
   and a signal calls io_alerted in the owner's thread where the system brings
   nothing without. What the owner gave last has not reached the system when
   it goes */
#if UNIX
static Io *left_alone;
static void on_alert(void) { io_alerted(left_alone); }
typedef struct { int came[2], never[2], away[2]; uint64_t thread; int gone; IoOp *comes, *stays; Timer timer; } Absent;
static void goes_away(SysThread *self, void *arg) {
    Absent *a = arg;
    char byte;
    sys_thread_hears(self);
    a->thread = sys_thread_me();
    left_alone = context(hub);
    a->comes = io_op(left_alone, IO_RECV, 8);
    a->comes->h = a->came[1];
    a->stays = io_op(left_alone, IO_RECV, 8);
    a->stays->h = a->never[1];
    io_submit(left_alone, a->stays);
    (void)io_wait(left_alone, 0);
    io_submit(left_alone, a->comes);
    memset(&a->timer, 0, sizeof a->timer);
    io_timer_set(left_alone, &a->timer, io_now(left_alone) + 30 * MS);
    __atomic_store_n(&a->gone, 1, __ATOMIC_SEQ_CST);
    while (sys_net_recv(a->away[1], &byte, 1, NET_MSG_DONTWAIT) != 1) sys_time_sleep(20000);   /* (the thread sanitizer keeps a signal back in most calls, not in a sleep) */
    io_free(left_alone);
}
/* looks there until op is over, or the timer for NULL */
static void looks_for(const Absent *a, const IoOp *op) {
    int64_t until = sys_clock_ns() + 10000 * MS, next = 0;
    for (int looks = 0;; looks++) {
        int c = io_comes(left_alone);
        if (c & IO_WOKEN) CHECK("a signal is to be had", sys_alert(a->thread, on_alert));
        /* (it is said when there is something to look for) */
        if (looks == 0 || c || sys_clock_ns() >= next) {
            next = io_look_for(left_alone);
            if (op ? io_take(left_alone) == op : io_due(left_alone) == &a->timer) return;
        }
        if (sys_clock_ns() > until) { FAIL("%s: nothing is over after ten seconds", running); exit(1); }
        sys_time_sleep(1000);
    }
}
/* one that closes in its place has its answer, though another thread has
   looked in its context meanwhile and took there what was over */
typedef struct { IoHub *hub; Io *closes; int shared, known, at_rest, looked; } Shutter;   /* the last three: atomic */
static void at_rest(void *with, Io *mine) {
    Shutter *s = with;
    (void)mine;
    __atomic_store_n(&s->at_rest, 1, __ATOMIC_SEQ_CST);
    while (!__atomic_load_n(&s->looked, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
}
static void looks_at_who_closes(SysThread *self, void *arg) {
    Shutter *s = arg;
    (void)self;
    Io *mine = context(s->hub);
    IoOp *r = io_op(mine, IO_RECV, 8);
    r->h = s->shared;
    SAME("one that waits", io_submit(mine, r), 0);
    (void)io_wait(mine, 0);
    __atomic_store_n(&s->known, 1, __ATOMIC_SEQ_CST);
    while (!__atomic_load_n(&s->at_rest, __ATOMIC_SEQ_CST)) { io_wake(s->closes, NULL); sys_time_sleep(50); }
    while (!(io_wait(mine, TIME_NEVER) & IO_OVER)) { }
    CHECK("it hears of the close", io_take(mine) == r && r->ended == IO_CLOSED);
    (void)io_look_for(s->closes);
    CHECK("the close is not another's to take", io_take(s->closes) == NULL);
    SAME("though it is over", io_in_flight(s->closes), 0);
    __atomic_store_n(&s->looked, 1, __ATOMIC_SEQ_CST);
    io_op_free(r);
    io_free(mine);
}
static void closes_looked_for(void) {
    Shutter s = { NULL, NULL, 0, 0, 0, 0 };
    IoHubOptions options = { .backend = io_backend(io), .waits = at_rest, .with = &s };
    int ends[2];
    int64_t r = 77;
    pair(NET_STREAM, ends);
    s.hub = io_hub_new(&options);
    s.closes = context(s.hub);
    s.shared = ends[1];
    SysThread *t = sys_thread_start(looks_at_who_closes, &s, 1 << 17);
    if (t) {
        while (!__atomic_load_n(&s.known, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
        SAME("known", io_close_now(s.closes, ends[1], -1, &r), 1);
        SAME("closed", r, 0);
        sys_thread_join(t);
    }
    shut(ends[0]);
    io_free(s.closes);
    io_hub_free(s.hub);
}
static void looked_for(void) {
    Absent a;
    if (!flies() || strcmp(io_backend(io), "late") == 0) return;
    memset(&a, 0, sizeof a);
    pair(NET_STREAM, a.came); pair(NET_STREAM, a.never); pair(NET_STREAM, a.away);
    SysThread *t = sys_thread_start(goes_away, &a, 1 << 17);
    if (!t) return;
    while (!__atomic_load_n(&a.gone, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
    looks_for(&a, NULL);
    put_past(a.came[0], "hello");
    looks_for(&a, a.comes);
    CHECK("what came to one who is away", a.comes->result == 5 && memcmp(a.comes->data, "hello", 5) == 0);
    io_cancel(left_alone, a.stays);
    looks_for(&a, a.stays);
    SAME("and what was given up there", a.stays->ended, IO_CANCELLED);
    SAME("nothing is left there", io_in_flight(left_alone), 0);
    io_op_free(a.comes);
    io_op_free(a.stays);
    put_past(a.away[0], "x");
    sys_thread_join(t);
    for (int i = 0; i < 2; i++) { shut(a.came[i]); shut(a.never[i]); shut(a.away[i]); }
    closes_looked_for();
}
#else
static void looked_for(void) { }
#endif
/* One that has looked in another's context, and has only its own work to do
   since, keeps nothing from that one: what comes there wakes it (a port of
   Windows counts who looked at it last among the threads that it lets run) */
typedef struct { Io *mine; int looked, woken; } Rested;   /* atomic, all */
static void is_looked_for(SysThread *self, void *arg) {
    Rested *r = arg;
    (void)self;
    Io *mine = context(hub);
    (void)io_wait(mine, 0);
    __atomic_store_n(&r->mine, mine, __ATOMIC_SEQ_CST);
    while (!__atomic_load_n(&r->looked, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
    while (!(io_wait(mine, TIME_NEVER) & IO_WOKEN)) { }
    __atomic_store_n(&r->woken, 1, __ATOMIC_SEQ_CST);
}
/* until a time has passed, or something is so, and without a wait */
static void computes(int64_t ns, const int *until) {
    int64_t end = sys_clock_ns() + ns;
    while (sys_clock_ns() < end && !(until && __atomic_load_n(until, __ATOMIC_SEQ_CST))) { }
}
static void looked_and_busy(void) {
    Rested r = { NULL, 0, 0 };
    if (!flies()) return;
    SysThread *t = sys_thread_start(is_looked_for, &r, 1 << 17);
    if (!t) return;
    while (!__atomic_load_n(&r.mine, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
    (void)io_look_for(r.mine);
    __atomic_store_n(&r.looked, 1, __ATOMIC_SEQ_CST);
    computes(200 * MS, NULL);   /* (by when the owner waits, which what comes sooner would not show) */
    io_wake(r.mine, NULL);
    computes(5000 * MS, &r.woken);
    CHECK("the owner is woken while who looked for it computes", __atomic_load_n(&r.woken, __ATOMIC_SEQ_CST));
    sys_thread_join(t);
    io_free(r.mine);
}
#if UNIX
static Io *signalled;
static volatile sig_atomic_t signals;
static void on_signal(int n) { (void)n; signals++; if (signalled) io_wake(signalled, NULL); }
/* (a thread of the runtime's hears of no signal until it says so) */
static void send_signal(SysThread *self, void *arg) { (void)arg; sys_thread_hears(self); sys_time_sleep(20000); raise(SIGUSR1); }
#endif
/* a signal ends the wait it comes to; and one that another thread takes
   ends it too, where its handler wakes the context */
static void signals_wake(void) {
#if UNIX
    struct sigaction a, old;
    memset(&a, 0, sizeof a);
    a.sa_handler = on_signal;
    a.sa_flags = SA_RESTART;
    sigaction(SIGALRM, &a, &old);
    sigaction(SIGUSR1, &a, NULL);
    signals = 0;
    signalled = NULL;
    /* (again and again, so that one finds the wait) */
    struct itimerval in = { { 0, 20000 }, { 0, 20000 } }, none = { { 0, 0 }, { 0, 0 } };
    SysBell *b = sys_bell_new();
    if (sys_bell_wait(b, 0) != -ENOSYS) {   /* else a nap at a time, which tells of none */
        setitimer(ITIMER_REAL, &in, NULL);
        CHECK("the wait's own", io_wait(io, io_now(io) + 10000 * MS) == IO_SIGNAL && signals > 0);
        setitimer(ITIMER_REAL, &none, NULL);
        /* and one that has something to hand over first; each time a single
           signal, which may come too early */
        int s[2], heard = !flies();
        pair(NET_STREAM, s);
        for (int i = 0; i < 10 && !heard; i++) {
            struct itimerval once = { { 0, 0 }, { 0, 20000 } };
            IoOp *r = op_on(IO_RECV, s[1], 8);
            io_submit(io, r);
            setitimer(ITIMER_REAL, &once, NULL);
            heard = io_wait(io, io_now(io) + 300 * MS) == IO_SIGNAL;
            io_cancel(io, r);
            io_op_free(until_over(r));
        }
        CHECK("with a receive", heard);
        shut(s[0]); shut(s[1]);
    }
    sys_bell_free(b);
    signals = 1;
    signalled = io;
    SysThread *t = sys_thread_start(send_signal, NULL, 1 << 16);   /* raise: that thread takes it */
    if (t) {
        CHECK("another thread's", io_wait(io, io_now(io) + 10000 * MS) == IO_WOKEN && signals == 2);
        sys_thread_join(t);
    }
    sigaction(SIGALRM, &old, NULL);
    signal(SIGUSR1, SIG_DFL);
#endif
}

/* ---- a hundred connections, both ends of each here */
static void hundred(void) {
    enum { N = 100, ROUNDS = 20 };
    char addr[NET_ADDR_MAX];
    int an, l, c[N], s[N], up = 0, in = 0, rounds[2 * N];
    if (!flies()) return;
    l = listener(addr, &an, N);
    IoOp *a = op_on(IO_ACCEPT, l, 0), *o[N], *r[2 * N], *w[2 * N];
    a->how = IO_REPEATS;
    for (int i = 0; i < N; i++) {
        c[i] = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
        o[i] = connecting(c[i], addr, an);
        if (io_submit(io, o[i])) { SAME("connected", o[i]->result, 0); up++; }
    }
    int over = io_submit(io, a);
    while (up < N || in < N) {
        IoOp *op = over ? a : next();
        over = 0;
        if (op == a) {
            CHECK("accepted", a->result >= 0);
            s[in++] = (int)a->result;
            if (in < N) over = io_submit(io, a);
        } else { SAME("connected", op->result, 0); up++; }
    }
    /* what one end hears it says back, until each has heard so often; the
       ends at c speak first. What it says may be heard before it is known to
       have gone, and what it hears then stays until that is known (held) */
    int64_t total = 0, want = 0;
    int sending[2 * N] = { 0 }, held[2 * N] = { 0 };
    int left = 0, ndone = 0;
    static IoOp *done[4 * N];   /* over as they were submitted */
#define SUBMIT(op) do { if (io_submit(io, (op))) done[ndone++] = (op); left++; } while (0)
    for (int i = 0; i < 2 * N; i++) {
        int h = i < N ? c[i] : s[i - N];
        r[i] = i % 2 ? op_on(IO_RECV, h, 64) : lazy_on(h, 64, IO_REPEATS);
        w[i] = op_on(IO_SEND, h, 64);
        r[i]->who = w[i]->who = (uint64_t)i;
        r[i]->deadline = i % 3 ? TIME_NEVER : io_now(io) + 60000 * MS;
        rounds[i] = 0;
        want += ROUNDS;
    }
    for (int i = 0; i < 2 * N; i++) {
        if (i < N) { w[i]->n = 1 + i % 64; sending[i] = 1; SUBMIT(w[i]); }
        SUBMIT(r[i]);
    }
    while (left > 0) {
        IoOp *op = ndone ? done[--ndone] : next();
        int i = (int)op->who;
        left--;
        if (op == w[i]) {
            SAME("all of a message", op->result, op->n);
            sending[i] = 0;
            if (!held[i]) continue;
            held[i] = 0;
            op = r[i];
        } else if (sending[i]) { held[i] = 1; continue; }
        if (op->result <= 0) { SAME("a message", op->result, 1); continue; }
        total++;
        rounds[i]++;
        if (i >= N || rounds[i] < ROUNDS) {
            w[i]->n = op->result;
            memcpy(w[i]->data, op->data, (size_t)op->result);
            sending[i] = 1;
            SUBMIT(w[i]);
        }
        if (rounds[i] < ROUNDS) SUBMIT(op);
    }
#undef SUBMIT
    SAME("every message", total, want);
    for (int i = 0; i < 2 * N; i++) { SAME("each its own", rounds[i], ROUNDS); io_op_free(r[i]); io_op_free(w[i]); }
    for (int i = 0; i < N; i++) { io_op_free(o[i]); shut(c[i]); shut(s[i]); }
    io_op_free(a);
    shut(l);
    settled();
}

/* ---- several contexts */
typedef struct { int h, state; SysThread *thread; int64_t result; int ended; } Waiter;   /* state: atomic */
static void waiter(SysThread *self, void *arg) {
    Waiter *w = arg;
    (void)self;
    Io *mine = context(hub);
    IoOp *op = io_op(mine, IO_RECV, 8);
    op->h = w->h;
    int over = io_submit(mine, op);
    __atomic_store_n(&w->state, 1, __ATOMIC_SEQ_CST);
    if (!over) next_on(mine);
    w->result = op->result;
    w->ended = op->ended;
    io_op_free(op);
    io_free(mine);
    __atomic_store_n(&w->state, 2, __ATOMIC_SEQ_CST);
}
/* a socket that other contexts wait on is closed: they are told first */
static void closed_elsewhere(void) {
    enum { N = 3 };
    if (!flies()) return;
    for (int round = 0; round < 20; round++) {
        int s[2];
        Waiter w[N];
        pair(NET_STREAM, s);
        for (int i = 0; i < N; i++) {
            w[i].h = s[1];
            w[i].state = 0;
            w[i].thread = sys_thread_start(waiter, &w[i], 1 << 17);
        }
        for (int i = 0; i < N; i++) while (!__atomic_load_n(&w[i].state, __ATOMIC_SEQ_CST)) sys_time_sleep(50);
        IoOp *r = op_on(IO_RECV, s[1], 8), *c = op_on(IO_CLOSE, s[1], 0);
        if (round % 2) io_submit(io, r);
        int over = io_submit(io, c);
        if (round % 2) CHECK("its own first", next() == r && r->ended == IO_CLOSED);
        if (!over) CHECK("then the close", next() == c);
        SAME("closed", c->result, 0);
        io_op_free(r);
        io_op_free(c);
        for (int i = 0; i < N; i++) {
            sys_thread_join(w[i].thread);
            CHECK("its operation ended for that", w[i].ended == IO_CLOSED && w[i].result == -EBADF);
        }
        shut(s[0]);
    }
    settled();
}
/* from when it is to be closed on, a descriptor is closed for everybody, and
   the close waits for every context that has used it to hear so, or to go.
   (Both contexts are this thread's, so that each step is seen.) */
static void closing(void) {
    if (!flies()) return;
    for (int goes = 0; goes < 2; goes++) {
        int s[2];
        pair(NET_STREAM, s);
        Io *mine = io, *other = context(hub), *third = context(hub);
        IoOp *r = op_on(IO_RECV, s[1], 8), *c = op_on(IO_CLOSE, s[1], 0), *c2 = op_on(IO_CLOSE, s[1], 0);
        io = other;
        IoOp *theirs = op_on(IO_RECV, s[1], 8);
        SAME("in flight in the other context", io_submit(other, theirs), 0);
        io = mine;
        SAME("and in this one", io_submit(io, r), 0);   /* so that it has used it, and lets go of it first */
        io_cancel(io, r);
        CHECK("cancelled", next() == r && r->ended == IO_CANCELLED);
        SAME("a close that waits", io_submit(io, c), 0);
        io_cancel(io, c);
        SAME("a second one", io_submit(io, c2), 1);
        CHECK("finds it closed", c2->result == -EBADF && c2->ended == IO_CLOSED);
        SAME("an operation", io_submit(io, r), 1);
        CHECK("finds it closed", r->result == -EBADF && r->ended == IO_CLOSED);
        SAME("in a context new to it", io_submit(third, r), 1);
        CHECK("as well", r->result == -EBADF && r->ended == IO_CLOSED);
        quiet(2);
        if (goes) io_free(other);
        else {
            CHECK("the other's ends", next_on(other) == theirs && theirs->ended == IO_CLOSED && theirs->moved == 0);
            io_op_free(theirs);
        }
        CHECK("then it is closed", next() == c && c->result == 0 && c->ended == IO_RAN);
        if (!goes) io_free(other);
        io_free(third);
        io_op_free(r); io_op_free(c); io_op_free(c2);
        shut(s[0]);
    }
    settled();
}
/* a listener that two contexts wait on: a connection is one's, whichever */
static void listeners(void) {
    enum { N = 12 };
    char addr[NET_ADDR_MAX];
    int an, l, c[N], up = 0, in = 0;
    if (!flies()) return;
    l = listener(addr, &an, N);
    Io *mine = io, *other = context(hub), *at[2] = { mine, other };
    IoOp *a[2], *o[N];
    for (int i = 0; i < 2; i++) { io = at[i]; a[i] = op_on(IO_ACCEPT, l, 0); SAME("nobody yet", io_submit(io, a[i]), 0); }
    io = mine;
    for (int i = 0; i < N; i++) {
        c[i] = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
        o[i] = connecting(c[i], addr, an);
        if (io_submit(io, o[i])) { SAME("connected", o[i]->result, 0); up++; }
    }
    for (int turn = 0; up < N || in < N; turn++) {
        int i = turn & 1;
        io_wait(at[i], io_now(at[i]) + MS);
        for (IoOp *op; (op = io_take(at[i]));) {
            if (op != a[i]) { SAME("connected", op->result, 0); up++; continue; }
            do {
                CHECK("accepted", op->result >= 0);
                sys_net_close((int)op->result);
                in++;
            } while (io_submit(at[i], op));
        }
        if (turn == 20000) { FAIL("listeners: %d connected, %d accepted", up, in); exit(1); }
    }
    SAME("each once", in, N);
    /* one more, which both may be told of: who comes second waits on, and has
       the next, since the first asks for none */
    int more[2];
    for (int i = 0; i < 2; i++) {
        more[i] = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
        IoOp *m = connecting(more[i], addr, an);
        if (!io_submit(io, m)) until_over(m);
        SAME("connected", m->result, 0);
        io_op_free(m);
        if (i == 0) until_over(a[0]); else CHECK("the other's", next_on(other) == a[1]);
        CHECK("accepted", a[i]->result >= 0);
        sys_net_close((int)a[i]->result);
        if (i == 0) { io = other; quiet(5); io = mine; }
    }
    for (int i = 0; i < 2; i++) { shut(more[i]); SAME("and again", io_submit(at[i], a[i]), 0); }
    IoOp *shuts = op_on(IO_CLOSE, l, 0);
    SAME("a close that waits", io_submit(io, shuts), 0);
    CHECK("the other's ends", next_on(other) == a[1] && a[1]->ended == IO_CLOSED);
    for (int i = 0; i < 2; i++) { IoOp *op = next(); CHECK("and this one's, and it is closed", op == (i ? shuts : a[0])); }
    io_op_free(shuts);
    for (int i = 0; i < N; i++) { io_op_free(o[i]); shut(c[i]); }
    for (int i = 0; i < 2; i++) io_op_free(a[i]);
    io_free(other);
    settled();
}
/* two that send all of theirs on one socket: one after the other, where who
   asked first is served first */
static void two_senders(void) {
    enum { N = 1 << 20 };
    int s[2], over[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    IoOp *w[2], *r = op_on(IO_RECV, s[1], 2 * N);
    for (int i = 0; i < 2; i++) { w[i] = op_on(IO_SEND, s[0], N); memset(w[i]->data, 'a' + i, N); w[i]->how = IO_ALL; over[i] = io_submit(io, w[i]); }
    r->how = IO_ALL;
    r->deadline = io_now(io) + 10000 * MS;
    if (!io_submit(io, r)) until_over(r);
    for (int i = 0; i < 2; i++) { if (!over[i]) until_over(w[i]); SAME("all went", w[i]->result, N); io_op_free(w[i]); }
    SAME("all came", r->result, 2 * N);
    if (orderly()) CHECK("the first's first", !memchr(r->data, 'b', N) && !memchr(r->data + N, 'a', N));
    /* what one that is given up says to have sent is what comes */
    IoOp *big = op_on(IO_SEND, s[0], 8 * N);
    big->how = IO_ALL;
    int64_t sent = 0;
    for (int i = 0; i < 4; i++) {
        if (!io_submit(io, big)) { quiet(1); io_cancel(io, big); until_over(big); }
        sent += big->moved;
    }
    CHECK("some of it waited", big->ended == IO_CANCELLED);
    sys_net_shutdown(s[0], 1);
    r->deadline = TIME_NEVER;
    int64_t came = 0;
    do { whole(r); came += r->moved; } while (r->result > 0);
    SAME("what it said it sent", came, sent);
    io_op_free(big);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    settled();
}
/* threads that open and close at once, so that a number one has closed is
   another's at once: what is new is never taken for what was closed */
enum { OPENERS = 4 };
static void opener(SysThread *self, void *arg) {
    (void)self; (void)arg;
    Io *mine = context(hub);
    IoOp *r = io_op(mine, IO_RECV, 8), *w = io_op(mine, IO_SEND, 1), *c = io_op(mine, IO_CLOSE, 0);
    for (int i = 0; i < 1000; i++) {
        int s[2];
        if (sys_net_socketpair(NET_UNIX, NET_STREAM, 0, s) != 0) { FAIL("numbers: no pair"); break; }
        r->h = s[1];
        w->h = s[0];
        int over = i % 2 && io_submit(mine, r);
        if (!io_submit(mine, w)) next_on(mine);
        SAME("sent on a new one", w->result, 1);
        if (i % 2 == 0) over = io_submit(mine, r);
        if (!over) next_on(mine);
        SAME("received on a new one", r->result, 1);
        for (int k = 0; k < 2; k++) {
            c->h = s[k];
            if (!io_submit(mine, c)) next_on(mine);
            SAME("closed", c->result, 0);
        }
    }
    io_op_free(r); io_op_free(w); io_op_free(c);
    io_free(mine);
}
static void numbers(void) {
    SysThread *t[OPENERS];
    if (!flies()) return;
    for (int i = 0; i < OPENERS; i++) t[i] = sys_thread_start(opener, NULL, 1 << 17);
    for (int i = 0; i < OPENERS; i++) sys_thread_join(t[i]);
}
/* a record goes with who holds it, from one context to another */
static void moves(void) {
    int s[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    Io *other = context(hub), *at[2];
    at[0] = io;
    at[1] = other;
    for (int lazy_ = 0; lazy_ < 2; lazy_++) {
        IoOp *r = op_on(IO_RECV, s[1], 8);
        r->how = lazy_ ? IO_LAZY : 0;
        for (int i = 0; i < 10; i++) {
            SAME("in flight", io_submit(at[i % 2], r), 0);
            put(s[0], i % 3 ? "to" : "fro");
            CHECK("over where it was submitted", next_on(at[i % 2]) == r && r->result == (i % 3 ? 2 : 3));
        }
        io_op_free(r);
    }
    io_free(other);
    shut(s[0]); shut(s[1]);
    settled();
}
/* each thread with a context of its own, all on the same sockets: some send,
   some receive, some cancel, and whoever is last closes */
enum { SHARERS = 4, SHARED = 8 };
typedef struct { int (*s)[2]; int me; int64_t sent, came; int *barrier; } Sharer;
static void sharer(SysThread *self, void *arg) {
    Sharer *a = arg;
    (void)self;
    Io *mine = context(hub);
    uint32_t seed = (uint32_t)a->me * 77 + 5;
    IoOp *r[SHARED];
    int flying = 0;
    for (int i = 0; i < SHARED; i++) { r[i] = io_op(mine, IO_RECV, 16); r[i]->h = a->s[i][1]; r[i]->who = 0; }
    for (int step = 0; step < 1500; step++) {
        seed = seed * 1664525u + 1013904223u;
        uint32_t k = seed >> 12;
        int i = (int)(k % SHARED);
        switch (k >> 8 & 3) {
        case 0: case 1: {
            IoOp *w = io_op(mine, IO_SEND, 1);
            w->h = a->s[i][0];
            if (io_submit(mine, w)) { a->sent += w->result > 0; io_op_free(w); }
            else { w->who = 2; flying++; }
            break;
        }
        case 2:
            if (r[i]->who) { io_cancel(mine, r[i]); break; }
            r[i]->deadline = k & 4096 ? TIME_NEVER : io_now(mine) + (k >> 16) * 100;
            if (io_submit(mine, r[i])) a->came += r[i]->result > 0 ? r[i]->result : 0;
            else { r[i]->who = 1; flying++; }
            break;
        default:
            io_wait(mine, 0);
        }
        for (IoOp *op; (op = io_take(mine));) {
            flying--;
            if (op->result > 0) *(op->who == 2 ? &a->sent : &a->came) += op->result;
            if (op->who == 2) io_op_free(op); else op->who = 0;
        }
    }
    for (int i = 0; i < SHARED; i++) if (r[i]->who) io_cancel(mine, r[i]);
    while (flying) {
        IoOp *op = next_on(mine);
        flying--;
        if (op->result > 0) *(op->who == 2 ? &a->sent : &a->came) += op->result;
        if (op->who == 2) io_op_free(op);
    }
    /* everybody closes what is his to close while the others still wait on
       it, or have done with it */
    for (int i = 0; i < SHARED; i++) { r[i]->deadline = TIME_NEVER; r[i]->who = 0; }
    __atomic_add_fetch(a->barrier, 1, __ATOMIC_SEQ_CST);
    while (__atomic_load_n(a->barrier, __ATOMIC_SEQ_CST) < SHARERS) sys_time_sleep(50);
    int open = 0;
    for (int i = 0; i < SHARED; i++)
        if (i % SHARERS != a->me) {
            /* (nobody closes it before it is submitted: the barrier below) */
            if (io_submit(mine, r[i])) a->came += r[i]->result > 0 ? r[i]->result : 0; else open++;
        }
    __atomic_add_fetch(a->barrier, 1, __ATOMIC_SEQ_CST);
    while (__atomic_load_n(a->barrier, __ATOMIC_SEQ_CST) < 2 * SHARERS) {
        io_wait(mine, io_now(mine) + MS / 10);
    }
    for (int i = 0; i < SHARED; i++)
        if (i % SHARERS == a->me) {
            /* what is left in it is counted */
            for (;;) {
                char some[64];
                int64_t n = sys_net_recv(a->s[i][1], some, sizeof some, NET_MSG_DONTWAIT);
                if (n <= 0) break;
                a->came += n;
            }
            IoOp *c = io_op(mine, IO_CLOSE, 0);
            c->h = a->s[i][1];
            c->who = 3;
            if (io_submit(mine, c)) io_op_free(c); else open++;
        }
    while (open) {
        IoOp *op = next_on(mine);
        open--;
        if (op->who == 3) { SAME("closed", op->result, 0); io_op_free(op); }
        else if (op->ended == IO_RAN) a->came += op->result;
        else CHECK("under it", op->ended == IO_CLOSED);
    }
    for (int i = 0; i < SHARED; i++) io_op_free(r[i]);
    io_free(mine);
}
static void shared(void) {
    if (!flies()) return;
    for (int round = 0; round < 4; round++) {
        int s[SHARED][2], barrier = 0;
        int64_t sent = 0, came = 0;
        Sharer a[SHARERS];
        SysThread *t[SHARERS];
        for (int i = 0; i < SHARED; i++) pair(NET_STREAM, s[i]);
        for (int i = 0; i < SHARERS; i++) {
            a[i].s = s; a[i].me = i; a[i].sent = a[i].came = 0; a[i].barrier = &barrier;
            t[i] = sys_thread_start(sharer, &a[i], 1 << 18);
        }
        for (int i = 0; i < SHARERS; i++) { sys_thread_join(t[i]); sent += a[i].sent; came += a[i].came; }
        SAME("every byte once", came, sent);
        for (int i = 0; i < SHARED; i++) shut(s[i][0]);
    }
}
/* Windows lets one call at a time at a pipe's end that is not overlapped
   (sys_win.c, End): while a context waits there, whatever another asks of it
   comes back, by a duplicate too, and what is open for both ways can be
   written. (Both contexts are this thread's: where it does not come back, the
   alarm ends the test) */
#if defined(_WIN32)
typedef struct { int h, stop, n; } Asker;   /* stop, n: atomic */
static void asker(SysThread *self, void *arg) {
    Asker *a = arg;
    (void)self;
    while (!__atomic_load_n(&a->stop, __ATOMIC_SEQ_CST)) {
        int events = NET_EV_READ;
        (void)sys_poll(&a->h, &events, 1, 0, NULL);
        __atomic_add_fetch(&a->n, 1, __ATOMIC_SEQ_CST);
    }
}
/* closed for both, of which the other has to hear */
static void shut_there(Io *other, int h) {
    IoOp *c = op_on(IO_CLOSE, h, 0);
    if (!io_submit(io, c))
        do { io_wait(other, 0); io_wait(io, io_now(io) + MS); } while (io_take(io) != c);
    SAME("closed", c->result, 0);
    io_op_free(c);
}
/* a pipe with both ends open for both ways: the descriptor of the one, and the handle of the other */
static int both_open(HANDLE *server) {
    static int n;
    char name[80];
    snprintf(name, sizeof name, "\\\\.\\pipe\\rune-io-test-%lld-%d", (long long)sys_getpid(), n++);
    *server = CreateNamedPipeA(name, PIPE_ACCESS_DUPLEX, PIPE_TYPE_BYTE, 1, 65536, 65536, 0, NULL);
    HANDLE client = CreateFileA(name, GENERIC_READ | GENERIC_WRITE, 0, NULL, OPEN_EXISTING, 0, NULL);
    int d = _open_osfhandle((intptr_t)client, _O_BINARY);
    CHECK("a pipe that is both", d >= 0);
    return d;
}
static void one_end(void) {
    enum { N = 300000 };
    int nonblock = (int)sys_const("O_NONBLOCK"), get = (int)sys_const("F_GETFL"), set = (int)sys_const("F_SETFL");
    int p[2], copy, events;
    static char block[N];
    if (!flies()) return;
    sys_alarm(60);
    Io *other = context(hub);
    IoOp *r = io_op(other, IO_READ, 8), *v = io_op(other, IO_WRITE, 8), *s = op_on(IO_READ, -1, 8), *w = op_on(IO_WRITE, -1, N);
    /* one that is read */
    pipe_of(p, 0);
    copy = sys_dup(p[0]);
    r->h = p[0];
    SAME("nothing there", io_submit(other, r), 0);
    sys_time_sleep(20000);
    for (int i = 0; i < 2; i++) {
        s->h = i ? copy : p[0];
        events = NET_EV_READ;
        SAME("not ready", sys_poll(&s->h, &events, 1, 0, NULL), 0);
        SAME("a pipe", sys_desc_kind(s->h), 4);
        SAME("to be read", sys_fcntl(s->h, get, 0) & 3, 0);
        CHECK("nothing to be written through", sys_fsync(s->h) == -1 && errno == EINVAL);
        SAME("nothing for another", io_submit(io, s), 0);
        quiet(30);
        io_cancel(io, s);
        SAME("who goes again", until_over(s)->result, -ECANCELED);
    }
    SAME("one that is not to wait", sys_fcntl(copy, set, nonblock), 0);
    CHECK("does not", sys_read_fd(copy, block, 8, NULL) == -1 && errno == EAGAIN);
    SAME("written", sys_write_fd(p[1], "one", 3), 3);
    CHECK("who waited has it", next_on(other) == r && r->result == 3);
    CHECK("and then nobody", sys_read_fd(copy, block, 8, NULL) == -1 && errno == EAGAIN);
    SAME("written", sys_write_fd(p[1], "two!", 4), 4);
    events = NET_EV_READ;
    SAME("ready", sys_poll(&copy, &events, 1, 0, NULL), 1);
    SAME("read", whole(s), 4);
    /* one that is looked into as another begins to read it, again and again */
    Asker a = { copy, 0, 0 };
    SysThread *t = sys_thread_start(asker, &a, 1 << 17);
    for (int i = 0; i < 100 && !fails; i++) {
        SAME("nothing there", io_submit(other, r), 0);
        int n = __atomic_load_n(&a.n, __ATOMIC_SEQ_CST);
        int64_t until = io_now(io) + 5000 * MS;
        while (__atomic_load_n(&a.n, __ATOMIC_SEQ_CST) < n + 3 && io_now(io) < until) sys_time_sleep(200);
        CHECK("who looks goes on", __atomic_load_n(&a.n, __ATOMIC_SEQ_CST) >= n + 3);
        SAME("written", sys_write_fd(p[1], "x", 1), 1);
        CHECK("and it comes", next_on(other) == r && r->result == 1);
    }
    __atomic_store_n(&a.stop, 1, __ATOMIC_SEQ_CST);
    sys_thread_join(t);
    sys_close_fd(copy);
    /* one that is written, and full */
    copy = sys_dup(p[1]);
    w->h = p[1];
    w->how = IO_ALL;
    memset(w->data, 'w', N);
    SAME("more than it holds", io_submit(io, w), 0);
    quiet(50);
    events = NET_EV_WRITE;
    SAME("not ready", sys_poll(&copy, &events, 1, 0, NULL), 0);
    CHECK("its mode is not changed", sys_fcntl(copy, set, nonblock) == -1);
    CHECK("no room at the end", sys_last_fd(copy, "x", 1) == -1 && errno == EAGAIN);
    CHECK("nothing to be written through", sys_fsync(copy) == -1 && errno == EINVAL);
    v->h = copy;
    v->data[0] = 'v';
    v->n = 1;
    SAME("another waits", io_submit(other, v), 0);
    IoOp *all = op_on(IO_READ, p[0], N);
    all->how = IO_ALL;
    SAME("all of it", whole(all), N);
    SAME("is written", until_over(w)->result, N);
    CHECK("then the other's", next_on(other) == v && v->result == 1);
    SAME("comes", sys_read_fd(p[0], block, 8, NULL), 1);
    SAME("empty, it is", sys_fcntl(copy, set, nonblock), 0);
    int64_t k = 1;
    for (int i = 0; i < 100 && k > 0; i++) k = sys_write_fd(copy, block, 4096);
    CHECK("and full, does not wait", k == -1 && errno == EAGAIN);
    sys_close_fd(copy);
    shut_there(other, p[0]);
    shut(p[1]);
    /* one that is both */
    DWORD went;
    HANDLE server;
    int d = both_open(&server);
    r->h = d;
    SAME("nothing there", io_submit(other, r), 0);
    quiet(30);
    w->h = d;
    memcpy(w->data, "ask", 3);
    w->n = 3;
    SAME("written meanwhile", whole(w), 3);
    CHECK("there", ReadFile(server, block, 8, &went, NULL) && went == 3 && WriteFile(server, "told", 4, &went, NULL));
    CHECK("and answered", next_on(other) == r && r->result == 4 && memcmp(r->data, "told", 4) == 0);
    SAME("past the interface too", sys_write_fd(d, "ask", 3), 3);
    CHECK("there", ReadFile(server, block, 8, &went, NULL) && went == 3 && WriteFile(server, "told", 4, &went, NULL));
    SAME("answered", sys_read_fd(d, block, 8, NULL), 4);
    CloseHandle(server);
    SAME("the end", sys_read_fd(d, block, 8, NULL), 0);
    shut_there(other, d);
    /* as the standard input and the standard error */
    int was = sys_dup(0), error = sys_dup(2);
    d = both_open(&server);
    SAME("the standard input", sys_dup2(d, 0), 0);
    SAME("and the standard error", sys_dup2(d, 2), 2);
    sys_close_fd(d);
    r->h = 0;
    w->h = 2;
    SAME("nothing there", io_submit(other, r), 0);
    quiet(30);
    SAME("written meanwhile", whole(w), 3);
    CHECK("there", ReadFile(server, block, 8, &went, NULL) && went == 3);
    CloseHandle(server);
    SAME("the end", next_on(other)->result, 0);
    SAME("the standard error again", sys_dup2(error, 2), 2);
    sys_close_fd(error);
    /* as the standard input alone, which is taken to be read until it is
       written: the write comes after the read that is under way, and before
       the next */
    d = both_open(&server);
    SAME("the standard input", sys_dup2(d, 0), 0);
    sys_close_fd(d);
    r->h = w->h = 0;
    SAME("nothing there", io_submit(other, r), 0);
    SAME("nor room beside it", io_submit(io, w), 0);
    quiet(30);
    CHECK("something", WriteFile(server, "told", 4, &went, NULL));
    CHECK("comes", next_on(other) == r && r->result == 4);
    SAME("nothing there", io_submit(other, r), 0);
    SAME("and it is written", until_over(w)->result, 3);
    CHECK("there", ReadFile(server, block, 8, &went, NULL) && went == 3);
    CloseHandle(server);
    SAME("the end", next_on(other)->result, 0);
    SAME("the standard input again", sys_dup2(was, 0), 0);
    sys_close_fd(was);
    io_op_free(r); io_op_free(v); io_op_free(s); io_op_free(w); io_op_free(all);
    io_free(other);
    settled();
}
#else
static void one_end(void) { }
#endif
/* a context goes with things in flight, of every sort */
static void ends(void) {
    if (!flies()) return;
    static Gate g;
    g.open = g.began = 0;
    __atomic_store_n(&dropped, 0, __ATOMIC_SEQ_CST);
    int s[2], end, pid = child_until(&end);
    int64_t out[3];
    pair(NET_STREAM, s);
    Io *was = io;
    io = context(hub);
    Timer t = { 0 };
    io_timer_set(io, &t, io_now(io) + 10000 * MS);
    for (int i = 0; i < 5; i++) { IoOp *r = op_on(IO_RECV, s[1], 100); r->deadline = io_now(io) + 10000 * MS; io_submit(io, r); }
    IoOp *op = gated(&g);
    op->drop = count_drop;
    io_submit(io, op);
    until_began(&g, 1);
    io_submit(io, op_on(IO_CHILD, pid, 0));
    op = op_on(IO_RECV, s[1], 100);
    io_submit(io, op);
    io_cancel(io, op);
    io_free(io);
    io = was;
    SAME("the call is still in it", __atomic_load_n(&dropped, __ATOMIC_SEQ_CST), 0);
    __atomic_store_n(&g.open, 1, __ATOMIC_SEQ_CST);
    for (int i = 0; i < 20000 && !__atomic_load_n(&dropped, __ATOMIC_SEQ_CST); i++) sys_time_sleep(200);
    SAME("and gives back what it had", __atomic_load_n(&dropped, __ATOMIC_SEQ_CST), 42);
    put(s[0], "still open");
    SAME("the socket is not closed", whole_free(op_on(IO_RECV, s[1], 100)), 10);
    shut(s[0]); shut(s[1]);
    sys_close_fd(end);
    sys_waitpid(pid, 0, out);
}
/* a context may go as soon as it has heard of the last thing it waited for,
   while who told it is still about to ring. (Several threads do so at once,
   whose helpers then wait for the hub's lock when they have rung: nothing but
   the context's own count puts the ring before its end) */
static void brief(SysThread *self, void *arg) {
    (void)self; (void)arg;
    for (int64_t i = 0; i < 1000; i++) {
        Io *mine = context(hub);
        IoOp *op = io_op(mine, IO_CALL, 8);
        memcpy(op->data, &i, 8);
        op->call = doubled;
        if (!io_submit(mine, op)) while (!io_take(mine)) io_wait(mine, 0);
        SAME("a call's result", op->result, 2 * i);
        io_op_free(op);
        io_free(mine);
    }
}
static void short_lived(void) {
    SysThread *t[OPENERS];
    if (!flies()) return;
    for (int i = 0; i < OPENERS; i++) t[i] = sys_thread_start(brief, NULL, 1 << 17);
    for (int i = 0; i < OPENERS; i++) sys_thread_join(t[i]);
}
/* the child of a fork has what the calling thread has, and nothing is in
   flight there; what the parent waits for comes to the parent */
static void forks(void) {
#if UNIX
    int s[2], t[2], gate[2];
    if (!flies()) return;
    pair(NET_STREAM, s);
    pair(NET_STREAM, t);
    /* the helper is in the middle of a call, and at rest: a thread that runs
       while the process forks may leave a lock of its emulator's (qemu's)
       taken in the child */
    static Gate g;
    SAME("a pipe", sys_pipe(gate), 0);
    g.began = 0;
    g.pipe = gate[0];
    Io *other = context(hub);
    IoOp *theirs = io_op(other, IO_RECV, 8), *r = op_on(IO_RECV, s[1], 8), *slow = gated(&g);
    theirs->h = s[1];
    io_submit(other, theirs);
    io_submit(io, r);
    io_submit(io, slow);
    until_began(&g, 1);
    IoOp *held = lazy_on(t[1], 100, 0);
    put_past(t[0], "held");
    if (!io_submit(io, held)) until_over(held);
    fflush(stdout);
    int before = fails;
    quiet(5);
    io_fork_begin(hub);
    int pid = sys_fork();
    if (pid == 0) {
        int r0 = io_fork_child(hub, io);
        int64_t v = 21;
        SAME("the child begins again", r0, 0);
        settled();
        CHECK("nothing is over there", !(io_wait(io, 0) & IO_OVER));
        IoOp *m = op_on(IO_RECV, t[1], 8), *c = op_on(IO_CALL, -1, 8);
        SAME("it waits for what is its own", io_submit(io, m), 0);
        put(t[0], "child");
        CHECK("which comes", next() == m && m->result == 5);
        CHECK("what it held it has", held->result == 4 && memcmp(held->data, "held", 4) == 0);
        put_past(t[0], "again");
        CHECK("and the record serves again", whole(held) == 5 && memcmp(held->data, "again", 5) == 0);
        io_op_free(held);
        memcpy(c->data, &v, 8);
        c->call = doubled;
        SAME("a helper of its own", whole(c), 42);
        io_op_free(m);
        io_op_free(c);
        shut(s[1]);   /* its copy */
        fflush(stdout);
        _exit(fails != before);
    }
    io_fork_parent(hub);
    int64_t out[3];
    SAME("waited for", sys_waitpid(pid, 0, out), 0);
    CHECK("the child found it so", out[1] == 0 && out[2] == 0);
    quiet(2);
    CHECK("the parent has what it held", held->result == 4 && memcmp(held->data, "held", 4) == 0);
    io_op_free(held);
    put(s[0], "mine");
    CHECK("the parent's", next() == r && r->result == 4);
    put(s[0], "yours");
    CHECK("the other context's", next_on(other) == theirs && theirs->result == 5);
    sys_write_fd(gate[1], "o", 1);
    CHECK("the helper's", next() == slow && slow->result == 42);
    io_op_free(theirs);
    io_free(other);
    io_op_free(r);
    io_op_free(slow);
    shut(s[0]); shut(s[1]); shut(t[0]); shut(t[1]);
    sys_close_fd(gate[0]); sys_close_fd(gate[1]);
    settled();
#endif
}
/* ---- the ring of Linux, and a system that does not give it */
/* calls of the system that fail with e from now on, for this process */
#if defined(__linux__)
static void without(const int *calls, int n, int e) {
    struct sock_filter f[16];
    int k = 0;
    f[k++] = (struct sock_filter)BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, nr));
    for (int i = 0; i < n; i++, k++)
        f[k] = (struct sock_filter)BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, (unsigned)calls[i], (unsigned char)(n - i), 0);
    f[k++] = (struct sock_filter)BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW);
    f[k++] = (struct sock_filter)BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | (unsigned)e);
    struct sock_fprog p = { (unsigned short)k, f };
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0 || prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &p) != 0)
        FAIL("no filter: %s", strerror(errno));
}
#endif
#if defined(__linux__) && defined(SYS_io_uring_setup)
/* the kernel makes a ring of the sort that the backend wants (a single
   issuer, its work deferred), asked without the backend */
static int makes_ring(void) {
    uint32_t params[30] = { 0 };
    params[2] = 1u << 12 | 1u << 13;
    int fd = (int)syscall(SYS_io_uring_setup, 256, params);
    if (fd >= 0) sys_close_fd(fd);
    return fd >= 0;
}
/* the first backend that the system gives is the one of the name, and it does
   what one does. In a process of its own */
static int serves(const char *name) {
    int s[2], before = fails;
    hub = io_hub_new(NULL);
    io = hub ? io_new(hub, NULL) : NULL;
    if (!io) { FAIL("%s: no context: %s", running, strerror(errno)); return 1; }
    if (strcmp(io_backend(io), name) != 0) FAIL("%s: on %s, not %s", running, io_backend(io), name);
    pair(NET_STREAM, s);
    IoOp *r = op_on(IO_RECV, s[1], 8);
    io_submit(io, r);
    put(s[0], "on");
    CHECK("it serves", next() == r && r->result == 2);
    io_op_free(r);
    shut(s[0]); shut(s[1]);
    io_free(io);
    io_hub_free(hub);
    return fails != before;
}
static void in_a_child(int call, int e, int64_t locked) {
    int64_t out[3];
    fflush(stdout);
    int pid = sys_fork();
    if (pid == 0) {
        struct rlimit l;
        asides = 0;
        if (call >= 0) without(&call, 1, e);
        if (locked >= 0 && getrlimit(RLIMIT_MEMLOCK, &l) == 0) { l.rlim_cur = (rlim_t)locked; setrlimit(RLIMIT_MEMLOCK, &l); }
        int r = serves(call < 0 && makes_ring() ? "uring" : "epoll");
        fflush(stdout);
        _exit(r);
    }
    sys_waitpid(pid, 0, out);
    if (out[1] != 0 || out[2] != 0) FAIL("%s: call %d refused with %d, %lld bytes locked: exit %d", running, call, e, (long long)locked, (int)out[2]);
}
/* the ring where the kernel makes one; and where it is refused, at whatever
   step and for whatever reason, epoll */
static void which(void) {
    static const int calls[] = { SYS_io_uring_setup, SYS_io_uring_register, SYS_io_uring_enter };
    static const int reasons[] = { ENOSYS, EPERM, EACCES, ENOMEM };
    if (!flies() || (backend && strcmp(backend, "uring") != 0) || !makes_ring()) return;
    in_a_child(-1, 0, -1);
    for (int i = 0; i < 3; i++) for (int k = 0; k < 4; k++) in_a_child(calls[i], reasons[k], -1);
    in_a_child(-1, 0, 0);   /* which some kernels hold a ring to, and others do not */
}
/* processes one after the other, under a limit on locked memory that lets a
   few have a ring: a ring counts against it for a while after its process has
   ended, so later ones find it full. Each runs */
static void back_to_back(void) {
    enum { N = 100 };
    struct rlimit was, low;
    if (!flies() || (backend && strcmp(backend, "uring") != 0) || !makes_ring() || getrlimit(RLIMIT_MEMLOCK, &was) != 0) return;
    low = was;
    low.rlim_cur = low.rlim_max < 200000 ? low.rlim_max : 200000;
    int null = sys_openf("/dev/null", (int)sys_const("O_WRONLY"), 0), fds[3] = { -1, -1, -1 }, ran = 0;
    fds[1] = null;
    setrlimit(RLIMIT_MEMLOCK, &low);
    for (int i = 0; i < N; i++) {
        char *argv[] = { (char *)self, (char *)"--only", (char *)"sockets", NULL };
        int64_t out[3] = { 0, 1, 1 }, pid = sys_spawn(self, argv, NULL, 0, fds);
        if (pid > 0) sys_waitpid(pid, 0, out);
        ran += out[1] == 0 && out[2] == 0;
    }
    setrlimit(RLIMIT_MEMLOCK, &was);
    SAME("processes that ran", ran, N);
    sys_close_fd(null);
}
#else
static int makes_ring(void) { return 0; }
static void which(void) { }
static void back_to_back(void) { }
#endif

/* ---- for a caller that has nobody to wait in its place */
static int entered, leaves;   /* atomic: a call has begun, and may end */
static int64_t held_call(void *data, int64_t room) {
    (void)data; (void)room;
    __atomic_store_n(&entered, 1, __ATOMIC_SEQ_CST);
    while (!__atomic_load_n(&leaves, __ATOMIC_SEQ_CST)) sys_time_sleep(1000);
    return 1;
}
static void in_its_place(void) {
    int s[2], t[2];
    int64_t r = 77;
    /* the names: those there are, and the first is what a context without one has, or where that is refused another */
    int found = 0, n = 0;
    while (io_name(n)) found += strcmp(io_name(n++), io_backend(io)) == 0;
    CHECK("the names", n > 0 && (found == 1 || !flies()) && io_name(n) == NULL);

    /* a close: of what no context has used, nothing is done */
    pair(NET_STREAM, s);
    SAME("not known", io_close_now(io, s[0], -1, &r), 0);
    CHECK("nothing done", r == 77 && sys_net_nonblocking(s[0], -1) == 0);
    /* of what has an operation in flight, which ends by it; and what was over and not taken stays, in its order */
    pair(NET_STREAM, t);
    if (flies()) {
        IoOp *a = op_on(IO_RECV, t[1], 8), *b = op_on(IO_RECV, s[1], 8), *c = op_on(IO_RECV, t[0], 8);
        io_submit(io, a);
        io_submit(io, b);
        io_submit(io, c);
        put_past(t[0], "first");
        while (io_in_flight(io) > 2) io_wait(io, TIME_NEVER);
        SAME("known", io_close_now(io, s[1], -1, &r), 1);
        SAME("closed", r, 0);
        CHECK("the descriptor is gone", sys_net_nonblocking(s[1], -1) < 0);
        put_past(t[1], "last");
        IoOp *got[3] = { next(), next(), next() };
        CHECK("in their order", got[0] == a && got[1] == b && got[2] == c);
        CHECK("each as it ended", a->result == 5 && b->ended == IO_CLOSED && c->result == 4);
        io_op_free(a); io_op_free(b); io_op_free(c);
        r = 77;
        SAME("not known any more", io_close_now(io, s[1], -1, &r), 0);
        CHECK("and nothing done", r == 77);
        /* and in its place at once a copy of another: here of a pipe's end */
        int ends[2], other[2];
        char byte = 0;
        CHECK("two pipes", sys_pipe(ends) == 0 && sys_pipe(other) == 0);
        IoOp *d = op_on(IO_READ, ends[0], 8);
        io_submit(io, d);
        SAME("known too", io_close_now(io, ends[0], other[1], &r), 1);
        SAME("the copy's number", r, ends[0]);
        CHECK("what waited ended", next() == d && d->ended == IO_CLOSED);
        CHECK("it is the other's", sys_write_fd(ends[0], "x", 1) == 1 && sys_read_fd(other[0], &byte, 1, NULL) == 1 && byte == 'x');
        sys_close_fd(ends[0]); sys_close_fd(ends[1]); sys_close_fd(other[0]); sys_close_fd(other[1]);
        io_op_free(d);
    } else sys_net_close(s[1]);
    sys_net_close(s[0]);

    /* whether an operation waits: as the program has set it, whatever the interface did */
    SAME("it waits", io_waits(io, t[0]), 1);
    SAME("asked not to", io_mode(io, t[0], 1), 0);
    SAME("it does not", io_waits(io, t[0]), 0);
    SAME("asked to again", io_mode(io, t[0], 0), 1);
    SAME("it does", io_waits(io, t[0]), 1);
    CHECK("no socket", io_waits(io, -1) < 0);
    char addr[NET_ADDR_MAX];
    int an, l = listener(addr, &an, 4);
    if (flies()) {
        IoOp *a = op_on(IO_ACCEPT, l, 0);
        io_submit(io, a);
        SAME("a listener waits", io_waits(io, l), 1);
        SAME("for the program too", io_mode(io, l, -1), 0);
        int c = sys_net_socket(NET_INET, NET_STREAM, 0, 0);
        SAME("connected", sys_net_connect(c, addr, an), 0);
        CHECK("accepted", next() == a && a->result >= 0);
        SAME("it waits still", io_waits(io, l), 1);
        SAME("asked not to, it was not", io_mode(io, l, 1), 0);
        SAME("it does not", io_waits(io, l), 0);
        SAME("the system's mode", sys_net_nonblocking(l, -1), 1);
        SAME("asked to again", io_mode(io, l, 0), 1);
        SAME("the system's mode again", sys_net_nonblocking(l, -1), 0);
        shut((int)a->result);
        sys_net_close(c);
        io_op_free(a);
    }
    shut(l);

    /* whether a helper is in a call */
    if (flies()) {
        for (int i = 0; io_hub_busy(hub) && i < 10000; i++) sys_time_sleep(1000);
        SAME("no helper is", io_hub_busy(hub), 0);
        IoOp *op = op_on(IO_CALL, -1, 8);
        op->call = held_call;
        leaves = entered = 0;
        SAME("a call", io_submit(io, op), 0);
        SAME("one is, or is about to be", io_hub_busy(hub), 1);
        while (!__atomic_load_n(&entered, __ATOMIC_SEQ_CST)) sys_time_sleep(1000);
        SAME("one is", io_hub_busy(hub), 1);
        __atomic_store_n(&leaves, 1, __ATOMIC_SEQ_CST);
        CHECK("it ends", next() == op && op->result == 1);
        for (int i = 0; io_hub_busy(hub) && i < 10000; i++) sys_time_sleep(1000);
        SAME("none is", io_hub_busy(hub), 0);
        io_op_free(op);
    }
    shut(t[0]); shut(t[1]);
    settled();
}

/* what is asked wrongly, or cannot be had */
static void refusals(void) {
    IoHubOptions options = { .backend = "no such" };
    errno = 0;
    CHECK("no backend of the name", io_hub_new(&options) == NULL && errno == EINVAL);
    errno = 0;
    CHECK("no kind of the number", io_op(io, IO_KINDS, 0) == NULL && errno == EINVAL);
    IoOp *op = op_on(IO_STAT, 0, 8);
    SAME("no room for the answer", whole_free(op), -EINVAL);
    /* no helpers: a call is made where it stands */
    options.backend = backend;
    options.helpers = -1;
    IoHub *h = io_hub_new(&options);
    Io *was = io;
    io = context(h);
    int64_t v = 4;
    op = op_on(IO_CALL, -1, 8);
    memcpy(op->data, &v, 8);
    op->call = doubled;
    SAME("at once", io_submit(io, op), 1);
    SAME("here", op->result, 8);
    io_op_free(op);
    io_free(io);
    io_hub_free(h);
    io = was;
}

typedef struct { const char *name; void (*run)(void); } Test;
static const Test tests[] = {
    { "sockets", sockets }, { "all", all_bytes }, { "lazy", lazy }, { "or-ready", or_ready }, { "kept", kept },
    { "repeats", repeats }, { "torrent", torrent },
    { "hoard", hoard }, { "freed-elsewhere", freed_elsewhere }, { "in-turn", in_turn }, { "both-ways", both_ways },
    { "datagrams", datagrams },
    { "connections", connections }, { "full-queue", full_queue }, { "readiness", readiness }, { "pipes", pipes },
    { "pipe-ends", pipe_ends }, { "files", files }, { "files-by-helpers", files_by_helpers }, { "positions", positions },
    { "devices", devices }, { "children", children }, { "inherited", inherited }, { "terminals", terminals },
    { "calls", calls }, { "full-pool", full_pool }, { "left-calls", left_calls },
    { "opens", opens }, { "cuts", cuts }, { "closed-calls", closed_calls }, { "long-calls", long_calls }, { "no-threads", no_threads }, { "commands", commands }, { "cancels", cancels },
    { "deadlines", deadlines }, { "races", races }, { "abandoned", abandoned }, { "closes", closes }, { "copies", copies },
    { "close-waits", close_waits }, { "timers", timers }, { "wakes", wakes }, { "many-wakes", many_wakes }, { "many-asks", many_asks },
    { "wakes-each-other", wakes_each_other }, { "looked-for", looked_for }, { "looked-and-busy", looked_and_busy }, { "signals", signals_wake }, { "hundred", hundred },
    { "closed-elsewhere", closed_elsewhere }, { "closing", closing }, { "listeners", listeners }, { "two-senders", two_senders },
    { "numbers", numbers }, { "moves", moves }, { "shared", shared }, { "one-end", one_end }, { "ends", ends },
    { "short-lived", short_lived },
    { "forks", forks }, { "which", which }, { "back-to-back", back_to_back }, { "in-its-place", in_its_place },
    { "refusals", refusals }
};

/* ---- measures: N times one thing, and what the process does for it is
   counted from outside, less what 0 times costs */
static int partner_goes;   /* atomic */
static Io *partners;       /* atomic: its context, which it makes itself */
static void partner(SysThread *self, void *arg) {
    Io *mine = context(hub);
    (void)self;
    __atomic_store_n(&partners, mine, __ATOMIC_SEQ_CST);
    io_wake(arg, mine);
    while (__atomic_load_n(&partner_goes, __ATOMIC_SEQ_CST)) if (io_wait(mine, TIME_NEVER) & IO_WOKEN) io_wake(arg, mine);
}
/* a server that echoes n messages of 64 bytes on so many connections, and its
   client, a process of its own that is not to be counted with it (strace
   without -f, perf stat --no-inherit); each connection has one message under
   way. serve-tried: a receive says that it would wait; serve-lazy: it has no
   buffer of its own and is asked for again as it is */
static void more_files(void) {
#if UNIX
    struct rlimit l;
    if (getrlimit(RLIMIT_NOFILE, &l) == 0 && l.rlim_cur < l.rlim_max) { l.rlim_cur = l.rlim_max; setrlimit(RLIMIT_NOFILE, &l); }
#endif
}
static int ask(int port, int conns, int64_t n) {
    char addr[7] = { 4, (char)(port >> 8), (char)port, 127, 0, 0, 1 };
    int64_t sent = 0;
    IoOp **all = malloc(sizeof *all * (size_t)conns);
    more_files();
    for (int i = 0; i < conns; i++) {
        IoOp *r = all[i] = op_on(IO_RECV, sys_net_socket(NET_INET, NET_STREAM, 0, 0), 64), *w = op_on(IO_SEND, r->h, 64);
        r->how = w->how = IO_ALL;
        r->who = (uint64_t)(uintptr_t)w;
        SAME("connected", whole_free(connecting(r->h, addr, 7)), 0);
    }
    for (int i = 0; i < conns; i++) {
        io_submit(io, all[i]);
        if (sent < n) { io_submit(io, (IoOp *)(uintptr_t)all[i]->who); sent++; }
    }
    for (int64_t came = 0; came < n;) {
        IoOp *r = next();
        if (!r->who) continue;
        if (r->result != 64) { SAME("answered", r->result, 64); break; }
        came++;
        io_submit(io, r);
        if (sent < n) { io_submit(io, (IoOp *)(uintptr_t)r->who); sent++; }
    }
    exit(fails != 0);   /* which closes them all */
}
static int serve(const char *what, int64_t n) {
    char addr[NET_ADDR_MAX], port[12], many[12], times[24];
    int an = 0, conns = atoi(strchr(what, ':') + 1), lazily = strstr(what, "lazy") != NULL, fds[3] = { -1, -1, -1 };
    more_files();
    int l = listener(addr, &an, 1024);
    snprintf(port, sizeof port, "%d", (addr[1] & 255) << 8 | (addr[2] & 255));
    snprintf(many, sizeof many, "%d", conns);
    snprintf(times, sizeof times, "%lld", (long long)n);
    char *argv[] = { (char *)self, (char *)"--ask", port, many, times, NULL };
    int64_t pid = sys_spawn(self, argv, NULL, 0, fds), out[3] = { 0, 1, 1 }, echoed = 0;
    if (pid <= 0) { FAIL("no client"); return 1; }
    IoOp *a = op_on(IO_ACCEPT, l, 0);
    int came = io_submit(io, a);
    for (int open = 0; echoed < n || open < conns;) {
        IoOp *op = came ? a : next(), *w = (IoOp *)(uintptr_t)op->who;
        if (op == a) {
            int s = (int)a->result;
            IoOp *r = lazily ? lazy_on(s, 64, IO_REPEATS) : op_on(IO_RECV, s, 64);
            w = op_on(IO_SEND, s, 64);
            r->who = (uint64_t)(uintptr_t)w;
            came = ++open < conns ? io_submit(io, a) : 0;
            op = r;
            if (!io_submit(io, op)) continue;
            if (strstr(what, "tried")) r->how |= IO_TRIED;
        } else if (!w) { echoed++; continue; }
        do {
            if (op->result == 0) break;   /* the client has all it wanted */
            if (op->result != 64) { SAME("a message", op->result, 64); return 1; }
            memcpy(w->data, op->data, 64);
            echoed += io_submit(io, w);
        } while (io_submit(io, op));
    }
    sys_waitpid(pid, 0, out);
    return out[2] != 0;
}
static int count(const char *what, int64_t n) {
    char block[4096] = { 0 };
    Timer t = { 0 };
    if (strncmp(what, "serve", 5) == 0 && strchr(what, ':')) return serve(what, n);
    if (strcmp(what, "timer") == 0) {
        for (int64_t i = 0; i < n; i++) {
            io_timer_set(io, &t, io_now(io) + 1);
            while (io_due(io) != &t) io_wait(io, TIME_NEVER);
        }
    } else if (strcmp(what, "read") == 0 || strcmp(what, "helped-read") == 0) {
        int fd = file_of("io_test.f");
        SAME("written", sys_write_fd(fd, block, sizeof block), sizeof block);
        IoOp *o = op_on(IO_READ, fd, sizeof block);
        o->offset = 0;
        o->how = what[0] == 'h' ? IO_SLOW : 0;
        for (int64_t i = 0; i < n; i++) SAME("read", whole(o), sizeof block);
        io_op_free(o);
        shut(fd);
        whole_free(path_op(IO_UNLINK, "io_test.f", NULL));
    } else if (strcmp(what, "echo") == 0) {
        int s[2];
        pair(NET_STREAM, s);
        IoOp *r[2] = { op_on(IO_RECV, s[0], 64), op_on(IO_RECV, s[1], 64) }, *w = op_on(IO_SEND, s[0], 64);
        for (int64_t i = 0; i < n; i++) {
            int to = (int)(i & 1);
            if (io_submit(io, r[1 - to])) FAIL("nothing was sent");
            w->h = s[to];
            SAME("sent", whole(w), 64);
            CHECK("received", next() == r[1 - to] && r[1 - to]->result == 64);
        }
        for (int i = 0; i < 2; i++) { io_op_free(r[i]); shut(s[i]); }
        io_op_free(w);
    } else if (strcmp(what, "wake") == 0) {
        partner_goes = 1;
        SysThread *p = sys_thread_start(partner, io, 1 << 18);
        while (!(io_wait(io, TIME_NEVER) & IO_WOKEN)) { }
        for (int64_t i = 0; i < n; i++) { io_wake(partners, io); while (!(io_wait(io, TIME_NEVER) & IO_WOKEN)) { } }
        __atomic_store_n(&partner_goes, 0, __ATOMIC_SEQ_CST);
        io_wake(partners, io);
        sys_thread_join(p);
        io_free(partners);
    } else return 2;
    return 0;
}

/* how long after its time a sleep ends, in microseconds */
static int lateness(int64_t ns, int64_t n) {
    int64_t sum = 0, most = 0, least = INT64_MAX;
    for (int64_t i = 0; i < n; i++) {
        int64_t at = io_now(io) + ns, late;
        while (!(io_wait(io, at) & IO_ELAPSED)) { }
        late = io_now(io) - at;
        sum += late;
        if (late > most) most = late;
        if (late < least) least = late;
    }
    printf("%lld sleeps of %lld ns on %s: %.1f us late, from %.1f to %.1f\n", (long long)n, (long long)ns, io_backend(io),
           (double)sum / (double)n / 1000, (double)least / 1000, (double)most / 1000);
    return 0;
}

/* the calls that came late to Linux, or that a sandbox forbids: as if this
   were a system without them */
static void old_system(void) {
#if defined(__linux__)
    static const int late[] = { SYS_epoll_pwait2, SYS_pidfd_open, SYS_preadv2, SYS_pwritev2 };
    without(late, 4, ENOSYS);
#endif
}

/* a program, on a system that refuses it a ring: for the tests of runevm's
   --io (tests/runner/fibers.sml) */
static int ringless(char **argv) {
#if defined(__linux__) && defined(SYS_io_uring_setup)
    static const int calls[] = { SYS_io_uring_setup };
    without(calls, 1, EPERM);
    execv(argv[0], argv);
#endif
    printf("FAIL io_test: %s: %s\n", argv[0], strerror(errno));
    return 1;
}

/* On Windows the tests run in a directory of their own on Windows' disk: what
   the program was started in may be another system's, whose files are no
   files of Windows' to an operation. It goes at the end, also where a test
   gave up in the middle; what a test that was through left keeps it there. */
#if defined(_WIN32)
static char directory[600];
static void leave(void) {
    static const char *const made[] = { "io_test.s", "io_test.p", "io_test.f", "io_test.d/a", "io_test.d/b", "io_test.d/c", "io_test.d/d" };
    char up[600];
    if (fails) {
        for (int fd = 3; fd < 2048; fd++) if (sys_desc_kind(fd) == 0) sys_close_fd(fd);
        for (size_t i = 0; i < sizeof made / sizeof *made; i++) sys_remove(made[i]);
        sys_rmdir("io_test.d");
    }
    snprintf(up, sizeof up, "%s\\..", directory);
    if (sys_chdir(up) != 0 || sys_rmdir(directory) != 0) FAIL("something is left in %s", directory);
}
#endif
static void own_directory(void) {
#if defined(_WIN32)
    /* (a run that was killed left its own there, and the system gives a
       process's number again: then the next name) */
    char *temp = sys_getenv("TEMP");
    int made = 0;
    for (int i = 0; !made && i < 100; i++) {
        snprintf(directory, sizeof directory, "%s\\rune-io-%lld-%d", temp ? temp : ".", (long long)sys_getpid(), i);
        made = sys_mkdir(directory) == 0;
        if (!made && sys_errno() != EEXIST) break;
    }
    free(temp);
    if (!made || sys_chdir(directory) != 0) FAIL("no directory %s", directory);
    else atexit(leave);
#endif
}

int main(int argc, char **argv) {
    const char *only = NULL, *what = NULL;
    int64_t n = 0, late = 0;
    int old = 0, asks = 0, (*child)(void) = NULL;
    self = argv[0];
#if defined(_WIN32)
    self = _pgmptr;   /* argv[0] is no path there */
#endif
#if UNIX
    signal(SIGPIPE, SIG_IGN);   /* which ends a program that writes to a pipe nobody reads */
#endif
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--child") == 0) { while (getchar() != EOF) { } return 7; }
        if (strcmp(argv[i], "--list") == 0) {
            for (size_t k = 0; k < sizeof tests / sizeof *tests; k++) printf("%s\n", tests[k].name);
            return 0;
        }
        if (strcmp(argv[i], "--ringless") == 0 && i + 1 < argc) return ringless(argv + i + 1);
        if (strcmp(argv[i], "--backend") == 0 && i + 1 < argc) backend = argv[++i];
        else if (strcmp(argv[i], "--only") == 0 && i + 1 < argc) only = argv[++i];
        else if (strcmp(argv[i], "--old") == 0) old = 1;
        else if (strcmp(argv[i], "--ask") == 0 && i + 3 < argc) { asks = i; i += 3; }
        else if (strcmp(argv[i], "--echo") == 0) child = echo;
        else if (strcmp(argv[i], "--terminal") == 0) child = on_terminal;
        else if (strcmp(argv[i], "--late") == 0 && i + 2 < argc) { late = atoll(argv[i + 1]); n = atoll(argv[i + 2]); i += 2; }
        else if (strcmp(argv[i], "--count") == 0 && i + 2 < argc) { what = argv[i + 1]; n = atoll(argv[i + 2]); i += 2; }
        else { printf("FAIL io_test: %s?\n", argv[i]); return 2; }
    }
    if (old) old_system();
    IoHubOptions options = { .backend = backend };
    hub = io_hub_new(&options);
    io = hub ? io_new(hub, NULL) : NULL;
    if (!io && backend && strcmp(backend, "uring") == 0 && !makes_ring()) { printf("no ring here: %s\n", strerror(errno)); return 0; }
    if (!io) { printf("FAIL io_test: no backend %s: %s\n", backend ? backend : "", strerror(errno)); return 1; }
    if (asks) return ask(atoi(argv[asks + 1]), atoi(argv[asks + 2]), atoll(argv[asks + 3]));
    if (child) return child();
    if (late > 0) return lateness(late, n);
    own_directory();
    if (what) return count(what, n) || fails;
    for (size_t k = 0; k < sizeof tests / sizeof *tests; k++)
        if (!only || strcmp(only, tests[k].name) == 0) {
            running = tests[k].name;
#if defined(_WIN32)
            sys_alarm(240);   /* who stops the run from the other system does not stop it there */
#endif
            tests[k].run();
        }
    running = "at the end";
    settled();
    printf("%s io on %s%s\n", fails ? "FAIL" : "PASS", io_backend(io), old ? ", an old system" : "");
    io_free(io);
    io_hub_free(hub);
    return fails != 0;
}
