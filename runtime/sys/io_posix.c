/* Operations that wait (io_backend.h) on Linux, by epoll, where the ring
   (io_uring.c) is not to be had, and the list of the two. The system says
   when a descriptor is ready and not when an operation is done, so an
   operation here is: try, wait until the descriptor is ready, try again.

   A context has a set of its own. A descriptor is put into it the first time
   something waits for it and stays, armed for one event at a time: what it
   says once, it says no more until it is armed for what still waits. It is
   not taken out when it is closed, which the system does with the last copy
   of it: where there is another (a fork's child has one), what the set may
   still say of it has a mark that no longer is the descriptor's, and is said
   once.

   On other systems of POSIX a context makes its calls in place. */
#if defined(__linux__)
#define _GNU_SOURCE
#endif
#include "io_backend.h"

#if defined(__linux__)
#include "io_posix.h"

#include <poll.h>
#include <sys/epoll.h>
#include <sys/eventfd.h>
#include <sys/syscall.h>
#include <unistd.h>

typedef struct {
    int set, bell;          /* the epoll set, and the descriptor in it that wakes */
    int by_ms;              /* no epoll_pwait2, whose time is in nanoseconds: Linux 5.11 */
    uint32_t marks;
} Epoll;
typedef struct { int process; } EpollOp;   /* an IO_CHILD's: the descriptor of its process */

/* op->wants, beside the events */
enum { WAITS = 256 };
/* the events (NET_EV_) that the set is armed for */
enum { EVENTS = 7 };

/* what the set is to give with an event: a descriptor and its mark, a child,
   or the bell */
#define OF_CHILD ((uint64_t)1 << 62)
#define THE_BELL (~(uint64_t)0)
/* (d->state is 1 once d is in the set) */
static uint64_t of_desc(const IoDesc *d) { return (uint64_t)d->mark << 32 | (uint32_t)d->h; }

static void epoll_close(Io *io) {
    Epoll *p = io->own;
    if (p->set >= 0) close(p->set);
    if (p->bell >= 0) close(p->bell);
}
static int epoll_open(Io *io) {
    Epoll *p = io->own;
    struct epoll_event e;
    p->set = epoll_create1(EPOLL_CLOEXEC);
    p->by_ms = UNDER_TSAN;   /* (which knows epoll_wait) */
    p->bell = p->set < 0 ? -1 : eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
    /* each ring is an event of its own, so the bell is never read */
    e.events = EPOLLIN | EPOLLET;
    e.data.u64 = THE_BELL;
    if (p->bell >= 0 && epoll_ctl(p->set, EPOLL_CTL_ADD, p->bell, &e) == 0) return 0;
    int r = -errno;
    epoll_close(io);
    return r;
}
static void epoll_wake(Io *io, Io *from) {
    static const uint64_t one = 1;
    int e = errno;
    (void)from;
    while (write(((Epoll *)io->own)->bell, &one, sizeof one) < 0 && errno == EINTR) { }
    errno = e;
}

/* d is armed for all that waits for it, or -errno. 1 where the set no longer
   knew it: it was closed, not by an IO_CLOSE, and its number given again */
static int arm(Io *io, IoDesc *d) {
    Epoll *p = io->own;
    int wants = 0;
    for (IoOp *op = d->ops; op; op = op->next) wants |= op->wants & EVENTS;
    struct epoll_event e;
    e.events = (uint32_t)(((wants & NET_EV_READ) ? EPOLLIN : 0) | ((wants & NET_EV_WRITE) ? EPOLLOUT : 0) |
                          ((wants & NET_EV_PRI) ? EPOLLPRI : 0)) | EPOLLONESHOT;
    int adds = !d->state;
    for (int tries = 0;; tries++) {
        if (adds) d->mark = ++p->marks & 0x3fffffff;
        e.data.u64 = of_desc(d);
        if (epoll_ctl(p->set, adds ? EPOLL_CTL_ADD : EPOLL_CTL_MOD, d->h, &e) == 0) break;
        if (tries > 0 || errno != (adds ? EEXIST : ENOENT)) return -errno;
        adds = !adds;
    }
    int gone = d->state && adds;
    d->state = 1;
    return gone;
}

int io_posix_try(IoOp *op) {
    int64_t r;
    switch (op->kind) {
    case IO_POLL:
        r = sys_net_wait(op->h, op->events, 0, NULL);
        return r != 0 && io_moved(op, r);
    case IO_READ: case IO_WRITE:
        if (io_give_room(op) != 0) return io_moved(op, -ENOMEM);
        r = sys_try_fd(op->h, io_at(op), io_left(op), op->kind == IO_WRITE);
        if (r >= 0 || errno != EAGAIN) return io_moved(op, r < 0 ? -errno : r);
        if (op->moved == 0) io_take_room(op);
        return 0;
    default: return io_try(op);
    }
}

static int child_arm(Io *io, int fd, int how) {
    struct epoll_event e;
    e.events = EPOLLIN | EPOLLONESHOT;
    e.data.u64 = OF_CHILD | (uint32_t)fd;
    return epoll_ctl(((Epoll *)io->own)->set, how, fd, &e);
}
int io_posix_process(int pid) {
#if defined(SYS_pidfd_open)
    return (int)syscall(SYS_pidfd_open, pid, 0);
#else
    (void)pid;
    return -1;
#endif
}
/* the child has ended, or a descriptor of its process says when it has */
static int child_start(Io *io, IoOp *op) {
    int r = sys_child_ended(op->h, 0);
    if (r != 0) { op->result = r < 0 ? -errno : 0; return IO_ENDED; }
    int fd = io_posix_process(op->h);
    if (fd >= 0 && child_arm(io, fd, EPOLL_CTL_ADD) != 0) { close(fd); fd = -1; }
    ((EpollOp *)op->own)->process = fd;
    if (fd >= 0) return IO_BEGUN;
    r = io_later(io, op, IO_POSIX_ASKS);
    if (r == 0) return IO_BEGUN;
    op->result = r;
    return IO_ENDED;
}
static void child_forget(IoOp *op) {
    int fd = ((EpollOp *)op->own)->process;
    if (fd >= 0) close(fd);
}
/* what the set says of a process: also, where a fork's child has a copy of a
   descriptor that was closed here, of one that nobody waits for */
static void child_ready(Io *io, int fd) {
    IoOp *op = io->loose;
    while (op && !(op->kind == IO_CHILD && ((EpollOp *)op->own)->process == fd)) op = op->next;
    if (!op) return;
    int r = sys_child_ended(op->h, 0);
    if (r == 0) { child_arm(io, fd, EPOLL_CTL_MOD); return; }
    r = r < 0 ? -errno : 0;
    child_forget(op);
    io_finish(io, op, r);
}

static int epoll_start(Io *io, IoOp *op) {
    IoDesc *d = op->desc;
    int wants, r, before = 0;
    switch (op->kind) {
    case IO_RECV: case IO_RECVFROM: case IO_RECVMSG: case IO_ACCEPT: wants = NET_EV_READ; break;
    case IO_SEND: case IO_SENDTO: case IO_SENDMSG: case IO_CONNECT: wants = NET_EV_WRITE; break;
    case IO_POLL: wants = op->events & EVENTS; break;
    case IO_READ: case IO_WRITE:
        r = io_what(d);
        if (r < 0) { op->result = -errno; return IO_ENDED; }
        if (r == 0 || r == 1 || op->offset >= 0) return IO_HERE;   /* always ready, for epoll: D30 */
        wants = op->kind == IO_READ ? NET_EV_READ : NET_EV_WRITE;
        break;
    case IO_CHILD: return child_start(io, op);
    default: return IO_HERE;
    }
    if (op->kind == IO_ACCEPT || op->kind == IO_CONNECT) {
        r = io_nonblocking(io, d);
        if (r < 0) { op->result = r; return IO_ENDED; }
    }
    /* who waits already for the same comes first */
    if (op->kind != IO_POLL)
        for (IoOp *o = d->ops; o != op; o = o->next) before |= o->kind != IO_POLL && (o->wants & wants);
    if (!before && !(op->how & (IO_TRIED | IO_OR_READY)) && io_posix_try(op)) return IO_ENDED;
    if (op->kind == IO_CONNECT && !op->begun) {
        /* a listener of the Unix domain whose queue is full, which nothing
           says when it no longer is */
        r = io_later(io, op, 1000000);
        if (r == 0) return IO_BEGUN;
        op->result = r;
        return IO_ENDED;
    }
    op->wants = wants | WAITS;
    r = arm(io, d);
    if (r == 1)   /* the others wait for what is gone */
        for (IoOp *o = d->ops, *next; o; o = next) {
            next = o->next;
            if (o != op && (o->wants & WAITS)) { o->wants = 0; io_finish(io, o, -EBADF); }
        }
    if (r >= 0) return IO_BEGUN;
    op->wants = 0;
    if (r == -EPERM) {   /* what has no readiness: some devices */
        if (op->kind != IO_POLL) return IO_HERE;
        r = op->events & (NET_EV_READ | NET_EV_WRITE);
    }
    op->result = r;
    return IO_ENDED;
}

static void epoll_cancel(Io *io, IoOp *op) {
    if (op->kind == IO_CHILD) child_forget(op);
    op->wants = 0;   /* it may still be armed, once, for nobody */
    io_finish(io, op, -ECANCELED);
}

/* d is ready for something: who waits for that tries, in turn, until one
   would have to wait on */
static void ready(Io *io, IoDesc *d, uint32_t events) {
    int waits = 0, full = 0, seen = 0, r;
    if (events & EPOLLIN) seen |= NET_EV_READ;
    if (events & EPOLLOUT) seen |= NET_EV_WRITE;
    if (events & EPOLLPRI) seen |= NET_EV_PRI;
    if (events & EPOLLHUP) seen |= NET_EV_HUP | NET_EV_READ;
    if (events & EPOLLERR) seen |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    /* what waits to write or to connect meets the end too */
    int goes = seen | ((seen & NET_EV_HUP) ? NET_EV_WRITE : 0);
    if (d->closing) return;
    for (IoOp *op = d->ops, *next; op; op = next) {
        int over = 0, wants = op->wants;
        next = op->next;
        if (!(wants & WAITS)) continue;
        if (op->kind == IO_POLL) {
            over = (seen & (wants | NET_EV_HUP | NET_EV_ERR)) != 0;
            op->result = seen;
        } else if ((wants & goes) && !(wants & full)) {
            /* (what there is, is its caller's then, and the next one's what is
               left of it) */
            int asks = io_ready(op, seen);
            over = asks || io_posix_try(op);
            if (asks || !over) full |= wants & EVENTS;
        }
        if (over) { op->wants = 0; io_ended(io, op); } else waits = 1;
    }
    if (!waits || (r = arm(io, d)) >= 0) return;
    for (IoOp *op = d->ops, *next; op; op = next) {
        next = op->next;
        if (op->wants & WAITS) { op->wants = 0; io_finish(io, op, r); }
    }
}

static int epoll_look(Io *io, struct epoll_event *events, int n, int64_t ns) {
    Epoll *p = io->own;
#if defined(SYS_epoll_pwait2)
    if (!p->by_ms && ns != 0) {
        struct { int64_t s, ns; } t;   /* the kernel's own, on every machine */
        t.s = ns / 1000000000;
        t.ns = ns % 1000000000;
        long k = syscall(SYS_epoll_pwait2, p->set, events, n, ns < 0 ? NULL : &t, NULL, (size_t)0);
        if (k >= 0 || errno == EINTR) return (int)k;
        p->by_ms = 1;
    }
#endif
    return epoll_wait(p->set, events, n, ns < 0 ? -1 : ns / 1000000 >= 1000000000 ? 1000000000 : (int)((ns + 999999) / 1000000));
}
static int epoll_sleep(Io *io, int64_t ns) {
    struct epoll_event events[64];
    int k = 64;
    /* a full table may have left something, but not for ever */
    for (int rounds = 0; k == 64 && rounds < 16; rounds++, ns = 0) {
        k = epoll_look(io, events, 64, ns);
        if (k < 0) return errno == EINTR;
        for (int i = 0; i < k; i++) {
            uint64_t of = events[i].data.u64;
            if (of == THE_BELL) continue;
            if (of & OF_CHILD) child_ready(io, (int)(uint32_t)of);
            else {
                IoDesc *d = io_known(io, (int)(uint32_t)of);
                if (d && of_desc(d) == of) ready(io, d, events[i].events);
            }
        }
    }
    return 0;
}

static int epoll_comes(const Io *io) {
    struct pollfd q = { .fd = ((const Epoll *)io->own)->set, .events = POLLIN, .revents = 0 };
    return poll(&q, 1, 0) > 0 ? IO_OVER : 0;   /* (the set is ready while something in it is, and tells of it once more) */
}
static const IoBackend epoll = {
    "epoll", sizeof(Epoll), sizeof(EpollOp), epoll_open, epoll_close, epoll_close, epoll_start, epoll_cancel, epoll_sleep,
    epoll_wake, NULL, NULL, NULL, epoll_comes, NULL, 0
};
const IoBackend *const io_backends[] = { &io_uring, &epoll, NULL };
#else
const IoBackend *const io_backends[] = { NULL };
#endif
