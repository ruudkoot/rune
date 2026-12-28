/* Operations that wait (io_backend.h) on Linux, by io_uring: a ring in memory
   that a context and the kernel share takes what is asked, and another gives
   what is over, so that one call of the system hands over any number of
   operations and waits for the first of all that are in flight.

   A context has a ring of its own, which its owner alone enters
   (IORING_SETUP_SINGLE_ISSUER), and what the kernel has to do for an operation
   that goes on is done when the owner next waits (IORING_SETUP_DEFER_TASKRUN):
   nothing interrupts what it runs meanwhile. An operation that was submitted
   is on a list here (Ask) until the owner waits, or says io_flush: then it is
   written into the ring and the kernel is called. One that is given up before
   that has never been there.

   The kernel makes the operation itself where it has one of the kind (WHOLE);
   else it waits until the descriptor is ready and the call is made here
   (TRIES). Two that would take the same bytes, or write to the same stream,
   go one after the other: the ring would begin both.

   The interface is the kernel's, and its headers name what they knew when
   they were made, so what is used of it is written down here. All of it is in
   Linux 6.1; where it is not, or the system lets the process have no ring --
   a filter (seccomp), kernel.io_uring_disabled, the limit on locked memory --
   uring_open says so and the context has epoll (io_posix.c). */
#if defined(__linux__)
#define _GNU_SOURCE
#endif
#define _FILE_OFFSET_BITS 64
#include "io_backend.h"

#if defined(__linux__)
#include "io_posix.h"
#include "posix.h"

#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/eventfd.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#include <unistd.h>

/* an older C library does not know them; the same on these machines */
#if !defined(SYS_io_uring_setup) && ((defined(__x86_64__) && defined(__LP64__)) || defined(__i386__) || defined(__aarch64__) || \
                                     defined(__arm__) || defined(__powerpc64__) || defined(__riscv))
#define SYS_io_uring_setup 425
#define SYS_io_uring_enter 426
#define SYS_io_uring_register 427
#endif
#if defined(SYS_io_uring_setup)

/* ---------------------------------------------------------------- the kernel's interface (linux/io_uring.h) */
typedef struct {
    uint8_t op, flags;
    uint16_t how;                /* ioprio: how a receive, a send or an accept is made */
    int32_t fd;
    uint64_t offset;             /* or a second address */
    uint64_t address;
    uint32_t length, with;       /* with: the flags of the operation's own */
    uint64_t user_data;
    uint16_t buffers, personality;
    uint32_t file;
    uint64_t rest[2];
} Sqe;
typedef struct { uint64_t user_data; int32_t result; uint32_t flags; } Cqe;
typedef struct {
    uint32_t sq_size, cq_size, flags, cpu, idle, features, wq, rest[3];
    struct { uint32_t head, tail, mask, size, flags, dropped, array, rest; uint64_t user; } sq;
    struct { uint32_t head, tail, mask, size, overflow, cqes, flags, rest; uint64_t user; } cq;
} Params;
typedef struct {
    uint8_t last, n;
    uint16_t rest1;
    uint32_t rest2[3];
    struct { uint8_t op, rest1; uint16_t flags; uint32_t rest2; } ops[64];
} Probe;
enum {
    OP_FSYNC = 3, OP_POLL_ADD = 6, OP_SENDMSG = 9, OP_RECVMSG = 10, OP_ACCEPT = 13, OP_ASYNC_CANCEL = 14, OP_CONNECT = 16,
    OP_OPENAT = 18, OP_STATX = 21, OP_READ = 22, OP_WRITE = 23, OP_SEND = 26, OP_RECV = 27, OP_RENAMEAT = 35,
    OP_UNLINKAT = 36, OP_MKDIRAT = 37, OP_SYMLINKAT = 38, OP_LINKAT = 39, OP_MSG_RING = 40,
    OP_WAITID = 50,        /* Linux 6.7 */
    OP_FTRUNCATE = 55      /* 6.9 */
};
enum {
    SETUP_SUBMIT_ALL = 1 << 7, SETUP_TASKRUN_FLAG = 1 << 9, SETUP_SINGLE_ISSUER = 1 << 12, SETUP_DEFER_TASKRUN = 1 << 13,
    FEATURE_SINGLE_MMAP = 1 << 0, FEATURE_NODROP = 1 << 1, FEATURE_SUBMIT_STABLE = 1 << 2, FEATURE_RW_CUR_POS = 1 << 3,
    FEATURE_FAST_POLL = 1 << 5, FEATURE_POLL_32BITS = 1 << 6, FEATURE_EXT_ARG = 1 << 8, FEATURE_NATIVE_WORKERS = 1 << 9,
    FEATURE_CQE_SKIP = 1 << 11,
    ENTER_GETEVENTS = 1 << 0, ENTER_EXT_ARG = 1 << 3, ENTER_REGISTERED_RING = 1 << 4,
    REGISTER_PROBE = 8, REGISTER_RING_FDS = 20, UNREGISTER_RING_FDS = 21,
    SQ_CQ_OVERFLOW = 1 << 1, SQ_TASKRUN = 1 << 2,        /* (what the kernel says in the ring) */
    REGISTER_PBUF_RING = 22,
    SQE_BUFFER_SELECT = 1 << 5, SQE_CQE_SKIP_SUCCESS = 1 << 6,
    CQE_BUFFER = 1 << 0, CQE_MORE = 1 << 1, CQE_BUFFER_AT = 16,
    POLL_ADD_MULTI = 1, RECVSEND_POLL_FIRST = 1, RECV_MULTISHOT = 1 << 1
};
/* a buffer for the kernel to choose; the first one's `tail` is the ring's */
typedef struct { uint64_t address; uint32_t length; uint16_t number, tail; } BufferEntry;
typedef struct { uint64_t address; uint32_t n; uint16_t group, flags; uint64_t rest[3]; } BufferRing;
_Static_assert(sizeof(Sqe) == 64 && sizeof(Cqe) == 16 && sizeof(Params) == 120 && sizeof(Probe) == 16 + 64 * 8 &&
               sizeof(BufferEntry) == 16 && sizeof(BufferRing) == 40,
               "the kernel's structures");
#define MAP_AT_SQES INT64_C(0x10000000)
typedef struct {
    uint32_t mask, block;
    uint64_t attributes;
    uint32_t links, uid, gid;
    uint16_t mode, rest1;
    uint64_t inode, size, blocks, attributes_mask;
    struct { int64_t s; uint32_t ns, rest; } accessed, born, changed, modified;
    uint32_t to_major, to_minor, major, minor;
    uint64_t rest2[14];
} Statx;
_Static_assert(sizeof(Statx) == 256, "the kernel's structure");
enum { STAT_BASIC = 0x7ff, STAT_NO_MOUNT = 0x800 };         /* (what stat asks for) */

/* what the ring has to know to be used, all in Linux 6.1. (A test's build has
   no more than these: -DURING_FLOOR) */
static const uint8_t needed[] = {
    OP_FSYNC, OP_POLL_ADD, OP_SENDMSG, OP_RECVMSG, OP_ACCEPT, OP_ASYNC_CANCEL, OP_CONNECT, OP_OPENAT, OP_STATX, OP_READ,
    OP_WRITE, OP_SEND, OP_RECV, OP_RENAMEAT, OP_UNLINKAT, OP_MKDIRAT, OP_SYMLINKAT, OP_LINKAT, OP_MSG_RING
};
enum {
    FEATURES = FEATURE_SINGLE_MMAP | FEATURE_NODROP | FEATURE_SUBMIT_STABLE | FEATURE_RW_CUR_POS | FEATURE_FAST_POLL |
               FEATURE_POLL_32BITS | FEATURE_EXT_ARG | FEATURE_NATIVE_WORKERS | FEATURE_CQE_SKIP
};

/* ---------------------------------------------------------------- a context's and a record's */
/* how many the ring takes at once; twice as many may be over before the
   kernel puts them aside. (A test's build has 4) */
#if !defined(URING_ENTRIES)
#define URING_ENTRIES 256
#endif
/* the buffers for IO_LAZY: how many, and how long each is. They take address
   space until they are used. (A test's build has 2) */
#if !defined(URING_BUFFERS)
#define URING_BUFFERS 256
#endif
enum { BUFFER = 16384 };
/* how many of them the kernel may fill on one descriptor before anybody asks
   for them: then it is told to stop (Many) */
enum { AHEAD = 4 };

/* something for the kernel that is not in the ring yet */
typedef struct Ask {
    struct Ask *next, **link;    /* link: NULL where it is not on the list */
    IoOp *op;                    /* it, or its end; NULL: the bell, or a Many, whose first field this is */
} Ask;
/* what the kernel reads or writes beside the bytes of an operation, while it
   is in flight */
typedef struct Block {
    struct Block *next;
    union {
        PosixMessage message;
        struct { struct sockaddr_storage name; uint32_t length; } peer;
        SysAddr to;
        Statx stat;
    } is;
} Block;
/* a buffer that is out: with a record, on its way back, or in a Many */
typedef struct {
    int32_t after;               /* the next that has come back, or that waits in the Many; -1: none */
    int32_t at, n;               /* in a Many: the bytes that wait */
} Lent;
/* a receive that the kernel goes on with by itself: what comes on a stream is
   put into one buffer after another, for a record that is submitted again and
   again (IO_LAZY and IO_REPEATS), and waits here where that is not back yet.
   Whoever receives from the descriptor by this context is served from it */
typedef struct Many {
    Ask ask;
    struct Many *next, **link;   /* the context's */
    IoDesc *desc;                /* NULL: let go of, and the kernel not done yet */
    int at;                      /* as a record's (UringOp): NOT_HERE, ASKED, GIVEN or GIVEN_UP */
    int32_t first, last, n;      /* the buffers that wait, by number; first -1: none */
    int32_t end;                 /* NOT_HERE: how it ended. 0: the stream's end; -errno: a failure; STOPPED: more may come */
} Many;
enum { STOPPED = -ECANCELED };
typedef struct {
    int fd, bell;                /* the ring; what wakes, which the ring reads */
    int entered;                 /* what io_uring_enter is given: a number for fd that the thread has registered */
    uint32_t enter_flags;
    void *rings, *sqe_map;
    size_t rings_size, sqes_size;
    /* the ring's two halves: the kernel's words are read and written by
       atomic operations, the others are ours alone */
    uint32_t *sq_head, *sq_tail, *sq_flags, *cq_head, *cq_tail;
    uint32_t sq_mask, cq_mask;
    uint32_t tail, head;         /* as far as we have written, and read */
    Sqe *sqes;
    Cqe *cqes;
    Ask *asks, **asks_last, bell_ask;
    Block *blocks;               /* for the next to use */
    int waits_for_children, truncates;
    int lends;                   /* 1: it has buffers; 0: nobody wanted one yet; -1: it cannot have them */
    char *buffers;
    BufferEntry *lending;        /* the ring of those that the kernel may take */
    uint16_t lending_tail;
    Lent *lent;
    int32_t back;                /* atomic: those that came back, put there by any thread; -1: none */
    Many *manys;
} Uring;
typedef struct {
    Ask ask;
    Block *block;
    enum {
        NOT_HERE,                /* nothing of the backend's */
        BEHIND,                  /* another has the descriptor, for the same (op->wants), and it is not begun */
        AWAITS,                  /* a Many's bytes */
        LATER,                   /* io_later will start it again */
        ASKED,                   /* on the list */
        GIVEN,                   /* the kernel's */
        GIVEN_UP                 /* the kernel's, which is told to give it up, or will be: then ask is on the list */
    } at;
    enum { WHOLE, TRIES } by;
    int borrows;                 /* WHOLE: the kernel chooses the buffer */
    int process;                 /* an IO_CHILD's that TRIES */
} UringOp;
static UringOp *own(const IoOp *op) { return op->own; }

/* what comes back with a completion: a record, a Many (with its lowest bits
   set), or one of these, which no address is */
enum { NOBODYS = 1, THE_BELL = 2, A_MANY = 3, A_MESSAGE = 5 };
static uint64_t of_op(const IoOp *op) { return (uint64_t)(uintptr_t)op; }
static uint64_t address(const void *p) { return (uint64_t)(uintptr_t)p; }

static void ask(Uring *p, Ask *a) {
    a->next = NULL;
    a->link = p->asks_last;
    *a->link = a;
    p->asks_last = &a->next;
}
static void unask(Uring *p, Ask *a) {
    if (!a->link) return;
    *a->link = a->next;
    if (a->next) a->next->link = a->link; else p->asks_last = a->link;
    a->link = NULL;
}
static void ask_op(Uring *p, IoOp *op) {
    own(op)->at = ASKED;
    ask(p, &own(op)->ask);
}

static Block *block_new(Uring *p) {
    Block *b = p->blocks;
    if (b) p->blocks = b->next; else b = malloc(sizeof *b);
    return b;
}
/* what op has beside its bytes, back */
static void let_go(Uring *p, UringOp *o) {
    if (o->block) {
        o->block->next = p->blocks;
        p->blocks = o->block;
        o->block = NULL;
    }
    if (o->process >= 0) { close(o->process); o->process = -1; }
}

/* ---------------------------------------------------------------- buffers for who has none yet */
/* the kernel may take buffer i (again) */
static void lend(Uring *p, int32_t i) {
    BufferEntry *e = &p->lending[p->lending_tail++ & (URING_BUFFERS - 1)];
    e->address = address(p->buffers + (size_t)i * BUFFER);
    e->length = BUFFER;
    e->number = (uint16_t)i;
    /* release: the entry is written before the tail says that it is */
    __atomic_store_n(&p->lending[0].tail, p->lending_tail, __ATOMIC_RELEASE);
}
static int lends(Uring *p) {
    if (p->lends) return p->lends > 0;
    BufferRing r;
    /* shared: after a fork the page that the kernel knows is still the
       parent's, whoever writes first. The kernel writes the buffers by their
       addresses */
    void *ring = mmap(NULL, URING_BUFFERS * sizeof(BufferEntry), PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    void *all = mmap(NULL, (size_t)URING_BUFFERS * BUFFER, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    p->lent = malloc(URING_BUFFERS * sizeof *p->lent);
    memset(&r, 0, sizeof r);
    r.address = address(ring);
    r.n = URING_BUFFERS;
    p->lends = -1;
    if (ring != MAP_FAILED && all != MAP_FAILED && p->lent && syscall(SYS_io_uring_register, p->fd, REGISTER_PBUF_RING, &r, 1) == 0) {
        p->lends = 1;
        p->lending = ring;
        p->buffers = all;
        for (int32_t i = 0; i < URING_BUFFERS; i++) lend(p, i);
        return 1;
    }
    if (ring != MAP_FAILED) munmap(ring, URING_BUFFERS * sizeof(BufferEntry));
    if (all != MAP_FAILED) munmap(all, (size_t)URING_BUFFERS * BUFFER);
    return 0;
}
/* by any thread. release: what it read of the buffer, it read before the
   owner has it again */
static void uring_release(Io *io, IoOp *op) {
    Uring *p = io->own;
    uint64_t i = (address(op->data) - address(p->buffers)) / BUFFER;
    if (i >= URING_BUFFERS) return;   /* of the ring that a fork has left behind */
    int32_t was = __atomic_load_n(&p->back, __ATOMIC_RELAXED);
    do p->lent[i].after = was;
    while (!__atomic_compare_exchange_n(&p->back, &was, (int32_t)i, 0, __ATOMIC_RELEASE, __ATOMIC_RELAXED));
}
static void take_back(Uring *p) {
    if (__atomic_load_n(&p->back, __ATOMIC_RELAXED) < 0) return;
    int32_t i = __atomic_exchange_n(&p->back, -1, __ATOMIC_ACQUIRE);
    while (i >= 0) { int32_t next = p->lent[i].after; lend(p, i); i = next; }
}

/* ---- a receive that goes on */
static Many *many_of(const IoDesc *d) { return (Many *)(intptr_t)d->mark; }
static int is_stream(IoDesc *d) {
    enum { STREAM = 1, OTHER };
    if (!d->state) {
        int type = 0;
        socklen_t n = sizeof type;
        d->state = getsockopt(d->h, SOL_SOCKET, SO_TYPE, &type, &n) == 0 && type == SOCK_STREAM ? STREAM : OTHER;
    }
    return d->state == STREAM;
}
static void many_ask(Uring *p, Many *m) {
    m->at = ASKED;
    ask(p, &m->ask);
}
static void many_stop(Uring *p, Many *m) {
    m->at = GIVEN_UP;
    ask(p, &m->ask);
}
/* 0, or -1 for want of memory */
static int many_new(Uring *p, IoDesc *d) {
    Many *m = calloc(1, sizeof *m);
    if (!m) return -1;
    m->desc = d;
    m->first = -1;
    m->next = p->manys;
    m->link = &p->manys;
    if (m->next) m->next->link = &m->next;
    p->manys = m;
    d->mark = (int64_t)(intptr_t)m;
    many_ask(p, m);
    return 0;
}
static void many_free(Many *m) {
    if (m->desc) m->desc->mark = 0;
    *m->link = m->next;
    if (m->next) m->next->link = m->link;
    free(m);
}
/* some of what waits in m, for op: how much, or -ENOMEM */
static int64_t many_take(Uring *p, Many *m, IoOp *op) {
    int32_t i = m->first;
    Lent *l = &p->lent[i];
    char *from = p->buffers + (size_t)i * BUFFER + l->at;
    int64_t n = io_left(op) < l->n ? io_left(op) : l->n;
    int whole = n == l->n && (op->how & IO_LAZY) && !(op->how & IO_ALL);
    if (whole) op->data = from;
    else {
        if (io_give_room(op) != 0) return -ENOMEM;
        memcpy(io_at(op), from, (size_t)n);
        l->at += (int32_t)n;
        l->n -= (int32_t)n;
        if (l->n > 0) return n;
    }
    m->first = l->after;
    m->n--;
    if (!whole) lend(p, i);
    return n;
}
/* what op, whose turn it is, asks for may be there, or come by a Many: 1
   where it is over, as op->result says; 0 where it waits for that; -1 where
   it has to ask for itself */
static int many_serves(Uring *p, IoOp *op) {
    UringOp *o = own(op);
    Many *m;
    if (!(op->kind == IO_RECV || op->kind == IO_READ) || op->desc->what != 5 ||
        (op->kind == IO_RECV && (op->flags & ~(NET_MSG_WAITALL | NET_MSG_DONTWAIT)))) return -1;
    m = many_of(op->desc);
    if (!m) {
        if (!o->borrows || !(op->how & IO_REPEATS) || !is_stream(op->desc) || many_new(p, op->desc) != 0) return -1;
        o->at = AWAITS;
        return 0;
    }
    while (m->first >= 0) if (io_moved(op, many_take(p, m, op))) return 1;
    if (m->at == NOT_HERE) {
        int32_t end = m->end;
        if (end == STOPPED && o->borrows && (op->how & IO_REPEATS)) many_ask(p, m);
        else {
            many_free(m);
            /* every buffer is out: it gets one of its own when there is
               something */
            if (end == -ENOBUFS && o->borrows) { o->borrows = 0; o->by = TRIES; }
            if (end == STOPPED || end == -ENOBUFS) return -1;
            return io_moved(op, end);
        }
    } else if (m->at == GIVEN_UP && m->ask.link) {   /* not told yet that it is to stop */
        unask(p, &m->ask);
        m->at = GIVEN;
    }
    o->at = AWAITS;
    return 0;
}

/* ---------------------------------------------------------------- into the ring */
/* the events of a poll, which the kernel reads as two halves */
static uint32_t poll_events(int events) {
    uint32_t e = (uint32_t)(((events & NET_EV_READ) ? POLLIN : 0) | ((events & NET_EV_WRITE) ? POLLOUT : 0) |
                            ((events & NET_EV_PRI) ? POLLPRI : 0));
#if defined(__BYTE_ORDER__) && __BYTE_ORDER__ == __ORDER_BIG_ENDIAN__
    e = e << 16 | e >> 16;
#endif
    return e;
}
static void write_many(const Many *m, Sqe *s) {
    if (m->at == GIVEN_UP) {
        s->op = OP_ASYNC_CANCEL;
        s->fd = -1;
        s->address = address(m) | A_MANY;
        s->flags = SQE_CQE_SKIP_SUCCESS;
        s->user_data = NOBODYS;
        return;
    }
    s->op = OP_RECV;
    s->fd = m->desc->h;
    s->how = RECV_MULTISHOT;
    s->flags = SQE_BUFFER_SELECT;
    s->user_data = address(m) | A_MANY;
}
static void write_op(const IoOp *op, Sqe *s) {
    const UringOp *o = own(op);
    const char *second;
    int all = 0;
    s->user_data = of_op(op);
    s->fd = op->h;
    if (op->kind == IO_POLL || o->by == TRIES) {
        s->op = OP_POLL_ADD;
        if (o->process >= 0) s->fd = o->process;
        s->with = poll_events(op->kind == IO_POLL ? op->events
                              : op->kind == IO_WRITE || op->kind == IO_SEND || op->kind == IO_SENDTO || op->kind == IO_SENDMSG ||
                                op->kind == IO_CONNECT ? NET_EV_WRITE : NET_EV_READ);
        return;
    }
    switch (op->kind) {
    case IO_READ: case IO_WRITE: case IO_RECV: case IO_SEND:
        s->length = (uint32_t)(io_left(op) < 0x7ffff000 ? io_left(op) : 0x7ffff000);
        if (o->borrows) s->flags = SQE_BUFFER_SELECT; else s->address = address(io_at(op));
        if (op->desc->what != 5) {
            s->op = op->kind == IO_READ ? OP_READ : OP_WRITE;
            s->offset = op->offset < 0 ? ~(uint64_t)0 : (uint64_t)(op->offset + op->moved);
            return;
        }
        all = op->how & IO_ALL;
        /* fall through */
    case IO_RECVFROM: case IO_SENDTO: case IO_RECVMSG: case IO_SENDMSG: {
        int in = op->kind == IO_READ || op->kind == IO_RECV || op->kind == IO_RECVFROM || op->kind == IO_RECVMSG;
        /* a descriptor's kinds have no flags */
        int flags = op->kind == IO_READ || op->kind == IO_WRITE ? 0 : op->flags & ~(NET_MSG_WAITALL | NET_MSG_DONTWAIT);
        s->with = (uint32_t)(in ? posix_recv_flags(flags) : posix_send_flags(flags));
        /* the kernel goes on until all have gone; not where it would read the
           same again */
        if (all && !(flags & NET_MSG_PEEK)) s->with |= MSG_WAITALL;
        if (op->how & IO_TRIED) s->how = RECVSEND_POLL_FIRST;
        s->op = in ? OP_RECV : OP_SEND;
        if (o->block) {
            s->op = in ? OP_RECVMSG : OP_SENDMSG;
            s->address = address(&o->block->is.message.m);
            s->length = 1;
        }
        return;
    }
    case IO_ACCEPT:
        s->op = OP_ACCEPT;
        s->address = address(&o->block->is.peer.name);
        s->offset = address(&o->block->is.peer.length);
        s->with = SOCK_CLOEXEC | (op->flags & 1 ? SOCK_NONBLOCK : 0);
        return;
    case IO_CONNECT:
        s->op = OP_CONNECT;
        s->address = address(o->block->is.to.bytes);
        s->offset = (uint64_t)o->block->is.to.length;
        return;
    case IO_CHILD:
        s->op = OP_WAITID;
        s->length = 1;                    /* P_PID */
        s->file = 0x01000000 | 4;         /* WNOWAIT | WEXITED */
        return;
    case IO_SYNC: s->op = OP_FSYNC; return;
    case IO_TRUNCATE: s->op = OP_FTRUNCATE; s->offset = (uint64_t)op->n; return;
    default: break;
    }
    /* what is asked of a path */
    s->fd = AT_FDCWD;
    s->address = address(op->data);
    switch (op->kind) {
    case IO_STAT:
        s->op = OP_STATX;
        s->length = STAT_BASIC;
        s->with = STAT_NO_MOUNT | (op->flags & 1 ? 0 : AT_SYMLINK_NOFOLLOW);
        s->offset = address(&o->block->is.stat);
        return;
    case IO_OPEN: s->op = OP_OPENAT; s->length = (uint32_t)op->mode; s->with = (uint32_t)op->flags | O_LARGEFILE; return;
    case IO_UNLINK: s->op = OP_UNLINKAT; return;
    case IO_RMDIR: s->op = OP_UNLINKAT; s->with = AT_REMOVEDIR; return;
    case IO_MKDIR: s->op = OP_MKDIRAT; s->length = 0777; return;
    default:
        second = op->data + strlen(op->data) + 1;
        s->op = op->kind == IO_RENAME ? OP_RENAMEAT : op->kind == IO_LINK ? OP_LINKAT : OP_SYMLINKAT;
        s->offset = address(second);
        if (op->kind != IO_SYMLINK) s->length = (uint32_t)AT_FDCWD;
    }
}
/* the list, as far as there is room, into the ring: how many the kernel has
   not taken yet */
static uint32_t fill(Uring *p) {
    /* acquire: what it has read of the entries before its head is read */
    uint32_t head = __atomic_load_n(p->sq_head, __ATOMIC_ACQUIRE);
    while (p->asks && p->tail - head <= p->sq_mask) {
        Ask *a = p->asks;
        Sqe *s = &p->sqes[p->tail++ & p->sq_mask];
        unask(p, a);
        memset(s, 0, sizeof *s);
        if (!a->op && a != &p->bell_ask) {
            Many *m = (Many *)(void *)a;
            write_many(m, s);
            if (m->at == ASKED) m->at = GIVEN;
        } else if (!a->op) {
            s->op = OP_POLL_ADD;
            s->fd = p->bell;
            s->with = poll_events(NET_EV_READ);
            s->length = POLL_ADD_MULTI;
            s->user_data = THE_BELL;
        } else if (own(a->op)->at == GIVEN_UP) {
            s->op = OP_ASYNC_CANCEL;
            s->fd = -1;
            s->address = of_op(a->op);
            s->flags = SQE_CQE_SKIP_SUCCESS;
            s->user_data = NOBODYS;
        } else {
            write_op(a->op, s);
            own(a->op)->at = GIVEN;
        }
    }
    /* release: the entries are written before the tail says that they are */
    __atomic_store_n(p->sq_tail, p->tail, __ATOMIC_RELEASE);
    return p->tail - head;
}
/* n of the ring's to the kernel; with ENTER_GETEVENTS it also does what is to
   be done for others, and waits until `least` are over, for ns at most if
   that is positive. How many it took, or -1 and errno, which is of the wait
   only where n is 0 */
static long enter(Uring *p, uint32_t n, uint32_t least, uint32_t flags, int64_t ns) {
    struct { int64_t s, ns; } t;
    struct { uint64_t mask; uint32_t mask_size, rest; uint64_t time; } a = { 0, 0, 0, 0 };
    if (ns > 0) {
        t.s = ns / 1000000000;
        t.ns = ns % 1000000000;
        a.time = address(&t);
    }
#if UNDER_TSAN
    /* a signal comes before this, or while the call sleeps, which it ends */
    sigset_t all, was;
    sigfillset(&all);
    pthread_sigmask(SIG_SETMASK, &all, &was);
    a.mask = address(&was);
    a.mask_size = 8;   /* the kernel's own size of one */
    long r = syscall(SYS_io_uring_enter, p->entered, n, least, flags | ENTER_EXT_ARG | p->enter_flags, &a, sizeof a);
    int e = errno;
    pthread_sigmask(SIG_SETMASK, &was, NULL);
    errno = e;
    return r;
#else
    return syscall(SYS_io_uring_enter, p->entered, n, least, flags | ENTER_EXT_ARG | p->enter_flags, &a, sizeof a);
#endif
}

/* ---------------------------------------------------------------- an operation, from its start to its end */
/* one before op has their descriptor for the same */
static int behind(const IoOp *op) {
    if (op->wants) for (const IoOp *o = op->desc->ops; o != op; o = o->next) if (o->wants & op->wants) return 1;
    return 0;
}
static void over(Io *io, IoOp *op, int64_t r, int said);
/* op has its turn: 1 where it is over at once, as op->result says */
static int begin(Uring *p, IoOp *op) {
    int served = many_serves(p, op);
    if (served < 0) ask_op(p, op);
    return served > 0;
}
/* who was behind one that is over, from `next` on, may have a turn now */
static void turns(Io *io, IoOp *next) {
    for (; next; next = next->next)
        if (own(next)->at == BEHIND && !behind(next) && begin(io->own, next)) { over(io, next, 0, 1); return; }
}
/* op is over, with r, or as op->result says (said) -- or goes on, for the
   rest of an IO_ALL, and then still has its turn */
static void over(Io *io, IoOp *op, int64_t r, int said) {
    IoOp *next = op->wants ? op->next : NULL;
    while (next && own(next)->at != BEHIND) next = next->next;
    unask(io->own, &own(op)->ask);
    let_go(io->own, own(op));
    own(op)->at = NOT_HERE;
    if (said) io_ended(io, op); else io_finish(io, op, r);
    turns(io, next);
}
/* op is asked again, if nobody wants its end */
static void again(Io *io, IoOp *op) {
    if (op->why) over(io, op, -ECANCELED, 0); else ask_op(io->own, op);
}
/* op's descriptor is ready */
static void try_now(Io *io, IoOp *op) {
    if (op->kind == IO_CHILD) {
        int r = sys_child_ended(op->h, 0);
        if (r != 0) { over(io, op, r < 0 ? -errno : 0, 0); return; }
    } else {
        if (io_posix_try(op)) { over(io, op, 0, 1); return; }
        if (op->kind == IO_CONNECT && !op->begun && !op->why) {
            /* a listener of the Unix domain whose queue is full, which
               nothing says when it no longer is */
            own(op)->at = LATER;
            if (io_later(io, op, 1000000) != 0) over(io, op, -ENOMEM, 0);
            return;
        }
    }
    again(io, op);
}
static int events_seen(int32_t events) {
    int seen = 0;
    if (events & POLLIN) seen |= NET_EV_READ;
    if (events & POLLOUT) seen |= NET_EV_WRITE;
    if (events & POLLPRI) seen |= NET_EV_PRI;
    if (events & POLLHUP) seen |= NET_EV_HUP | NET_EV_READ;
    if (events & POLLERR) seen |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    return seen;
}
/* what the kernel wrote beside the bytes, in the record's form: r, or an
   error of that */
static int64_t with_the_rest(IoOp *op, int64_t r) {
    Block *b = own(op)->block;
    int k = 0;
    switch (op->kind) {
    case IO_RECVFROM:
        k = sys_net_addr_encoded((const char *)&b->is.message.name, (int)b->is.message.m.msg_namelen, op->addr, NET_ADDR_MAX);
        op->alen = k;
        break;
    case IO_RECVMSG:
        k = posix_message_heard(&b->is.message, op->meta, op->mroom);
        op->mlen = k;
        break;
    case IO_ACCEPT:
        memset(op->addr, 0, NET_ADDR_MAX);
        k = sys_net_addr_encoded((const char *)&b->is.peer.name, (int)b->is.peer.length, op->addr, NET_ADDR_MAX);
        if (k < 0) close((int)r);
        break;
    case IO_STAT: {
        const Statx *s = &b->is.stat;
        int64_t out[11] = {
            posix_kind(s->mode), s->mode & 07777, (int64_t)s->inode, (int64_t)makedev(s->major, s->minor), s->links, s->uid,
            s->gid, (int64_t)s->size, s->accessed.s, s->modified.s, s->changed.s
        };
        memcpy(op->data, out, sizeof out);
        break;
    }
    default: break;
    }
    return k < 0 ? k : r;
}
/* the kernel is done with op: r is what it gave, and in which buffer, where
   that was its to choose */
static void done(Io *io, IoOp *op, int64_t r, uint32_t flags) {
    UringOp *o = own(op);
    Uring *p = io->own;
    if (flags & CQE_BUFFER) {
        int32_t i = (int32_t)(flags >> CQE_BUFFER_AT);
        if (r > 0) op->data = p->buffers + (size_t)i * BUFFER; else lend(p, i);
    }
    if (op->kind == IO_POLL) { over(io, op, r < 0 ? r : events_seen((int32_t)r), 0); return; }
    if (r >= 0) {
        if (o->by == TRIES && io_ready(op, events_seen((int32_t)r))) over(io, op, 0, 1);
        else if (o->by == TRIES) try_now(io, op);
        else over(io, op, o->block ? with_the_rest(op, r) : r, 0);
        return;
    }
    if (r == -EAGAIN && (op->wants == NET_EV_READ || op->wants == NET_EV_WRITE) && o->by == WHOLE) {
        /* a stream that is not to wait, and says so instead */
        o->by = TRIES;
        let_go(p, o);
        if (op->kind == IO_ACCEPT || op->kind == IO_CONNECT) r = io_nonblocking(io, op->desc);
        if (r == -EAGAIN) r = 0;
        if (r < 0) over(io, op, r, 0); else again(io, op);
        return;
    }
    if (r == -ENOBUFS && o->borrows) {   /* every buffer is out: it gets one of its own when there is something */
        o->borrows = 0;
        o->by = TRIES;
        again(io, op);
        return;
    }
    /* a signal of nobody's; a peer that was gone before it was accepted */
    if (r == -EINTR || (op->kind == IO_ACCEPT && r == -ECONNABORTED)) again(io, op);
    else over(io, op, r, 0);
}

/* something came by a Many, or its end */
static void many_done(Io *io, Many *m, int32_t r, uint32_t flags) {
    Uring *p = io->own;
    IoDesc *d = m->desc;
    if (flags & CQE_BUFFER) {
        int32_t i = (int32_t)(flags >> CQE_BUFFER_AT);
        if (r > 0 && d) {
            p->lent[i].after = -1;
            p->lent[i].at = 0;
            p->lent[i].n = r;
            if (m->first < 0) m->first = i; else p->lent[m->last].after = i;
            m->last = i;
            m->n++;
        } else lend(p, i);
    }
    if (!(flags & CQE_MORE)) {
        unask(p, &m->ask);
        m->at = NOT_HERE;
        m->end = r > 0 ? STOPPED : r;
    }
    if (!d) {
        if (m->at == NOT_HERE) many_free(m);
        return;
    }
    IoOp *op = d->ops;
    while (op && own(op)->at != AWAITS) op = op->next;
    if (op && begin(p, op)) over(io, op, 0, 1);
    m = many_of(d);
    if (m && m->at == GIVEN && m->n > AHEAD) many_stop(p, m);
}
static void uring_forget(Io *io, IoDesc *d) {
    Uring *p = io->own;
    Many *m = many_of(d);
    if (!m) return;
    while (m->first >= 0) { int32_t i = m->first; m->first = p->lent[i].after; lend(p, i); }
    if (m->at == ASKED) { unask(p, &m->ask); m->at = NOT_HERE; }
    if (m->at == NOT_HERE) { many_free(m); return; }
    d->mark = 0;
    m->desc = NULL;
    if (m->at == GIVEN) many_stop(p, m);
    /* the kernel keeps what it receives from open, and the descriptor is
       about to be closed: it is done with it when this has returned, though
       it is heard of later */
    do {
        uint32_t n = fill(p);
        if (io->others) break;   /* (soon, then: as the owner's thread is alerted) */
        if (enter(p, n, 0, ENTER_GETEVENTS, 0) < (long)n) break;
    } while (m->ask.link);
}

/* op gets its buffer when there is something to put into it: the kernel's
   choice, or its own */
static void borrow(Uring *p, IoOp *op) {
    if (!(op->how & IO_ALL) && op->n > 0 && op->n <= BUFFER && lends(p)) own(op)->borrows = 1; else own(op)->by = TRIES;
}
static int start(Io *io, IoOp *op) {
    Uring *p = io->own;
    UringOp *o = own(op);
    int64_t r = 0;
    o->ask.op = op;
    o->ask.link = NULL;
    o->block = NULL;
    o->process = -1;
    o->at = NOT_HERE;
    o->by = WHOLE;
    o->borrows = 0;
    op->wants = 0;
    if (op->kind <= IO_SENDMSG && op->kind != IO_POLL && io_left(op) < 0) { op->result = -EINVAL; return IO_ENDED; }
    switch (op->kind) {
    case IO_READ: case IO_WRITE:
        r = io_what(op->desc);
        if (r < 0) { op->result = -errno; return IO_ENDED; }
        if (op->offset >= 0) break;
        /* read and write take the place where a file's descriptor stands
           under a lock of its own, and a ring takes it without: two would
           read the same bytes, or write over each other's */
        if (r == 0 || r == 1) return IO_HERE;
        op->wants = op->kind == IO_READ ? NET_EV_READ : NET_EV_WRITE;
        /* a terminal or a device that waits would have a thread of the
           kernel's wait for it */
        if (r != 4 && r != 5) o->by = TRIES;
        else if ((op->how & IO_LAZY) && op->kind == IO_READ) borrow(p, op);
        break;
    case IO_RECV: op->wants = NET_EV_READ; if (op->how & IO_LAZY) borrow(p, op); break;
    case IO_SEND: op->wants = NET_EV_WRITE; break;
    case IO_RECVFROM: case IO_RECVMSG: case IO_ACCEPT: op->wants = NET_EV_READ; break;
    case IO_SENDTO: case IO_SENDMSG: case IO_CONNECT: op->wants = NET_EV_WRITE; break;
    case IO_TRUNCATE: if (!p->truncates) return IO_HERE; break;
    case IO_STAT:
        if (op->h >= 0) return IO_HERE;   /* nothing waits for a disk there */
        if (op->room < IO_STAT_ROOM) { op->result = -EINVAL; return IO_ENDED; }
        break;
    case IO_CHILD:
        if (p->waits_for_children) break;
        r = sys_child_ended(op->h, 0);
        if (r != 0) { op->result = r < 0 ? -errno : 0; return IO_ENDED; }
        o->by = TRIES;
        o->process = io_posix_process(op->h);
        if (o->process >= 0) break;
        o->at = LATER;
        r = io_later(io, op, IO_POSIX_ASKS);
        if (r == 0) return IO_BEGUN;
        op->result = r;
        return IO_ENDED;
    default: break;
    }
    if (op->begun) o->by = TRIES;         /* a connection that is under way */
    if (o->by == WHOLE) {
        if (!o->borrows && io_give_room(op) != 0) { op->result = -ENOMEM; return IO_ENDED; }
        int needs = op->kind >= IO_RECVFROM && op->kind <= IO_CONNECT;
        if (needs || op->kind == IO_STAT) {
            o->block = block_new(p);
            if (!o->block) { op->result = -ENOMEM; return IO_ENDED; }
        }
        PosixMessage *m = needs ? &o->block->is.message : NULL;
        switch (op->kind) {
        case IO_RECVMSG: if (op->mroom < 3) r = -EINVAL;
            /* fall through */
        case IO_RECVFROM:
            posix_message_in(m, op->data, op->n);
            if (op->kind == IO_RECVFROM) { m->m.msg_control = NULL; m->m.msg_controllen = 0; }
            break;
        case IO_SENDTO: case IO_SENDMSG:
            if (op->kind == IO_SENDMSG) r = posix_message_out(m, op->h, op->meta, op->mlen);
            else {
                SysAddr to;
                r = sys_net_addr_system(op->addr, op->alen, &to);
                if (r < 0) break;
                memset(&m->m, 0, sizeof m->m);
                memcpy(&m->name, to.bytes, (size_t)to.length);
                m->m.msg_name = &m->name;
                m->m.msg_namelen = (socklen_t)to.length;
            }
            m->iov.iov_base = op->data;
            m->iov.iov_len = (size_t)op->n;
            m->m.msg_iov = &m->iov;
            m->m.msg_iovlen = 1;
            break;
        case IO_ACCEPT: o->block->is.peer.length = sizeof o->block->is.peer.name; break;
        case IO_CONNECT: r = sys_net_addr_system(op->addr, op->alen, &o->block->is.to); break;
        default: break;
        }
        if (r < 0) { let_go(p, o); op->result = r; return IO_ENDED; }
    }
    if (behind(op)) o->at = BEHIND; else if (begin(p, op)) return IO_ENDED;
    return IO_BEGUN;
}
static int uring_start(Io *io, IoOp *op) {
    int s = start(io, op);
    /* one that is started again may have others behind it */
    if (s == IO_ENDED && op->next) { op->wants = 0; turns(io, op->next); }
    return s;
}
static void uring_cancel(Io *io, IoOp *op) {
    UringOp *o = own(op);
    if (o->at != GIVEN) { over(io, op, -ECANCELED, 0); return; }
    o->at = GIVEN_UP;
    ask(io->own, &o->ask);
}

/* ---------------------------------------------------------------- waiting */
static int some_over(const Uring *p) {
    /* acquire: an entry is written before the tail says that it is */
    return __atomic_load_n(p->cq_tail, __ATOMIC_ACQUIRE) != p->head;
}
static void reap(Io *io) {
    Uring *p = io->own;
    while (some_over(p)) {
        Cqe c = p->cqes[p->head & p->cq_mask];
        /* release: the entry is the kernel's again once it has been read */
        __atomic_store_n(p->cq_head, ++p->head, __ATOMIC_RELEASE);
        if (c.user_data == NOBODYS || c.user_data == A_MESSAGE) continue;
        if (c.user_data == THE_BELL) {
            if (!(c.flags & CQE_MORE)) ask(p, &p->bell_ask);
            continue;
        }
        if ((c.user_data & A_MANY) == A_MANY) many_done(io, (Many *)(uintptr_t)(c.user_data & ~(uint64_t)A_MANY), c.result, c.flags);
        else done(io, (IoOp *)(uintptr_t)c.user_data, c.result, c.flags);
    }
}
static int uring_wait(Io *io, int64_t ns) {
    Uring *p = io->own;
    int signal = 0;
    take_back(p);
    if (io->others) {
        /* the kernel takes what is given from the owner's thread alone, and
           brings what is over there: this looks at what lies in the ring, and
           puts there what is to be given (uring_alert) */
        reap(io);
        (void)fill(p);
        return 0;
    }
    /* what did not fit into the ring has not waited in vain, but not for ever */
    for (int rounds = 0; rounds < 16; rounds++, ns = 0) {
        uint32_t n = fill(p), flags = __atomic_load_n(p->sq_flags, __ATOMIC_RELAXED);
        int more = p->asks != NULL;
        if (more || some_over(p)) ns = 0;
        if (n > 0 || ns != 0 || (flags & (SQ_CQ_OVERFLOW | SQ_TASKRUN))) {
            int64_t began = n > 0 && ns > 0 ? sys_clock_ns() : 0;
            long r = enter(p, n, ns != 0, ENTER_GETEVENTS, ns);
            int e = r < 0 ? errno : 0;
            if (ns != 0 && !some_over(p)) {
                /* the kernel hides why it did not wait to the end behind the
                   number of those it took */
                if (n > 0 && r == (long)n) signal = ns < 0 || sys_clock_ns() - began < ns;
                else if (e == EINTR) signal = 1;
                else if (e == EAGAIN || e == EBUSY || e == ENOMEM) sys_time_sleep(1000);   /* it has no memory for them now */
                else if (e != 0 && e != ETIME) {
                    /* it never will: nothing that is in flight would ever be
                       over */
                    fprintf(stderr, "io_uring_enter: %s (a context is used by the thread that made it alone)\n", strerror(e));
                    abort();
                }
            }
        }
        reap(io);
        if (!more && !(__atomic_load_n(p->sq_flags, __ATOMIC_RELAXED) & SQ_CQ_OVERFLOW)) break;
    }
    return signal;
}
static int uring_comes(const Io *io) {
    const Uring *p = io->own;
    uint32_t to = __atomic_load_n(p->sq_tail, __ATOMIC_ACQUIRE), flags = __atomic_load_n(p->sq_flags, __ATOMIC_RELAXED);
    int r = 0;
    if (__atomic_load_n(p->cq_tail, __ATOMIC_ACQUIRE) != __atomic_load_n(p->cq_head, __ATOMIC_RELAXED)) r |= IO_OVER;
    if (__atomic_load_n(p->sq_head, __ATOMIC_ACQUIRE) != to || (flags & (SQ_CQ_OVERFLOW | SQ_TASKRUN))) r |= IO_WOKEN;
    return r;
}
static void uring_alert(Io *io) {
    Uring *p = io->own;
    uint32_t to = __atomic_load_n(p->sq_tail, __ATOMIC_ACQUIRE);
    (void)enter(p, to - __atomic_load_n(p->sq_head, __ATOMIC_ACQUIRE), 0, ENTER_GETEVENTS, 0);
}
static void uring_flush(Io *io) {
    Uring *p = io->own;
    take_back(p);
    do {
        uint32_t n = fill(p);
        if (n == 0 || enter(p, n, 0, 0, 0) <= 0) return;
    } while (p->asks);
}
/* p, which the caller owns, puts a completion into another ring, which ends
   its wait: 1, or 0 where the kernel did not */
static int message(Uring *p, const Uring *to) {
    uint32_t head = __atomic_load_n(p->sq_head, __ATOMIC_ACQUIRE), at = __atomic_load_n(p->cq_tail, __ATOMIC_ACQUIRE);
    if (p->tail - head > p->sq_mask) return 0;
    Sqe *s = &p->sqes[p->tail & p->sq_mask];
    memset(s, 0, sizeof *s);
    s->op = OP_MSG_RING;
    s->fd = to->fd;
    s->offset = NOBODYS;             /* what it is there */
    s->flags = SQE_CQE_SKIP_SUCCESS;
    s->user_data = A_MESSAGE;        /* and here, where it fails */
    __atomic_store_n(p->sq_tail, ++p->tail, __ATOMIC_RELEASE);
    uint32_t n = p->tail - head;
    if (enter(p, n, 0, 0, 0) < (long)n) {
        /* taken out again, if the kernel has not got so far */
        if (__atomic_load_n(p->sq_head, __ATOMIC_ACQUIRE) != p->tail) __atomic_store_n(p->sq_tail, --p->tail, __ATOMIC_RELEASE);
        return 0;
    }
    if (__atomic_load_n(p->sq_flags, __ATOMIC_RELAXED) & SQ_CQ_OVERFLOW) return 0;   /* it may say so where we do not see it */
    for (uint32_t end = __atomic_load_n(p->cq_tail, __ATOMIC_ACQUIRE); at != end; at++)
        if (p->cqes[at & p->cq_mask].user_data == A_MESSAGE) return 0;
    return 1;
}
static void uring_wake(Io *io, Io *from) {
    static const uint64_t one = 1;
    int e = errno;
    if (!from || from == io || from->others || from->backend != &io_uring || !message(from->own, io->own))
        while (write(((Uring *)io->own)->bell, &one, sizeof one) < 0 && errno == EINTR) { }
    errno = e;
}

/* ---------------------------------------------------------------- a ring, made and given back */
/* (The buffers stay in a fork's child, where a record may still have one) */
static void uring_forked(Io *io) {
    Uring *p = io->own;
    if (p->rings) munmap(p->rings, p->rings_size);
    if (p->sqe_map) munmap(p->sqe_map, p->sqes_size);
    if (p->fd >= 0) close(p->fd);
    if (p->bell >= 0) close(p->bell);
    for (Block *b = p->blocks, *next; b; b = next) { next = b->next; free(b); }
    for (Many *m = p->manys, *next; m; m = next) { next = m->next; free(m); }
    if (p->lending) munmap(p->lending, URING_BUFFERS * sizeof(BufferEntry));
    free(p->lent);
}
typedef struct { uint32_t at, rest; uint64_t fd; } RingFd;
static void uring_close(Io *io) {
    Uring *p = io->own;
    if (p->enter_flags & ENTER_REGISTERED_RING) {
        /* the thread's registration would keep the ring for as long as the
           thread is there */
        RingFd r = { 0, 0, 0 };
        r.at = (uint32_t)p->entered;
        syscall(SYS_io_uring_register, p->fd, UNREGISTER_RING_FDS, &r, 1);
    }
    uring_forked(io);
    if (p->buffers) munmap(p->buffers, (size_t)URING_BUFFERS * BUFFER);
}
static void *ring_map(const Uring *p, size_t size, int64_t at) {
    void *m = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_POPULATE, p->fd, (off_t)at);
    return m == MAP_FAILED ? NULL : m;
}
/* p's ring is all that is needed, and its bell is in it: 0, or -errno */
static int make(Uring *p) {
    Params q;
    Probe has;
    memset(&q, 0, sizeof q);
    memset(&has, 0, sizeof has);
    q.flags = SETUP_SUBMIT_ALL | SETUP_TASKRUN_FLAG | SETUP_SINGLE_ISSUER | SETUP_DEFER_TASKRUN;
    p->fd = (int)syscall(SYS_io_uring_setup, URING_ENTRIES, &q);
    if (p->fd < 0) return -errno;
    if ((q.features & FEATURES) != FEATURES) return -ENOSYS;
    if (syscall(SYS_io_uring_register, p->fd, REGISTER_PROBE, &has, 64) != 0) return -errno;
    for (size_t i = 0; i < sizeof needed; i++) if (!(has.ops[needed[i]].flags & 1)) return -ENOSYS;
#if !defined(URING_FLOOR)
    p->waits_for_children = has.ops[OP_WAITID].flags & 1;
    p->truncates = has.ops[OP_FTRUNCATE].flags & 1;
#endif
    p->rings_size = q.sq.array + q.sq_size * sizeof(uint32_t);
    if (p->rings_size < q.cq.cqes + q.cq_size * sizeof(Cqe)) p->rings_size = q.cq.cqes + q.cq_size * sizeof(Cqe);
    p->sqes_size = q.sq_size * sizeof(Sqe);
    p->rings = ring_map(p, p->rings_size, 0);
    p->sqe_map = p->rings ? ring_map(p, p->sqes_size, MAP_AT_SQES) : NULL;
    if (!p->sqe_map) return -errno;
    char *r = p->rings;
    p->sq_head = (uint32_t *)(void *)(r + q.sq.head);
    p->sq_tail = (uint32_t *)(void *)(r + q.sq.tail);
    p->sq_flags = (uint32_t *)(void *)(r + q.sq.flags);
    p->cq_head = (uint32_t *)(void *)(r + q.cq.head);
    p->cq_tail = (uint32_t *)(void *)(r + q.cq.tail);
    p->sq_mask = q.sq_size - 1;
    p->cq_mask = q.cq_size - 1;
    p->sqes = p->sqe_map;
    p->cqes = (Cqe *)(void *)(r + q.cq.cqes);
    /* the entries are always handed over in the order they lie in */
    uint32_t *array = (uint32_t *)(void *)(r + q.sq.array);
    for (uint32_t i = 0; i < q.sq_size; i++) array[i] = i;
    /* a number of the thread's for the ring saves a look-up in each call. It
       has 16, and none of them has to be free */
    RingFd fd = { ~(uint32_t)0, 0, 0 };
    fd.fd = (uint64_t)p->fd;
    p->entered = p->fd;
    if (syscall(SYS_io_uring_register, p->fd, REGISTER_RING_FDS, &fd, 1) == 1) {
        p->entered = (int)fd.at;
        p->enter_flags = ENTER_REGISTERED_RING;
    }
    /* the first thing it is given: from here on it has been shown to work */
    p->bell = eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
    if (p->bell < 0) return -errno;
    ask(p, &p->bell_ask);
    long k = enter(p, fill(p), 0, ENTER_GETEVENTS, 0);
    if (k != 1) return k < 0 ? -errno : -ENOMEM;
    if (some_over(p) && p->cqes[0].result < 0) return p->cqes[0].result;
    return 0;
}
static int uring_open(Io *io) {
    Uring *p = io->own;
    p->fd = p->bell = -1;
    p->asks_last = &p->asks;
    p->back = -1;
    int r = make(p);
    if (r != 0) uring_close(io);
    return r;
}

const IoBackend io_uring = {
    "uring", sizeof(Uring), sizeof(UringOp), uring_open, uring_close, uring_forked, uring_start, uring_cancel, uring_wait,
    uring_wake, uring_flush, uring_release, uring_forget, uring_comes, uring_alert
};
#else
static int uring_open(Io *io) { (void)io; return -ENOSYS; }
const IoBackend io_uring = { "uring", 0, 0, uring_open, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL };
#endif
#else
typedef int NoRing;
#endif
