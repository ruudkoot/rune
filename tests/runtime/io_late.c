/* A backend for the tests alone (runtime/io_backend.h), which answers as a
   ring or a completion port does where epoll cannot show it: nothing is over
   as it is submitted; what is cancelled is in flight until its completion
   comes, which is some looks later, and may be its own result all the same;
   the system may touch the operation's buffer until then; a device's
   operation is in flight like any other; a completion may come to another
   context than its operation's, as to the port that a handle belongs to; and
   an IO_LAZY record gets a buffer of the backend's, which has to come back.
   With it tests/runtime/io_test.c asks of io.c what those two will need:
   above all, that a record that nobody waits for keeps its buffer until its
   completion has come.

   It is epoll's, whose word that an operation is over is kept back here. In
   place of runtime/sys/io_posix.c, whose own backend it gives as well. */
#define _GNU_SOURCE
#include "io_backend.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#if !defined(__linux__)
#include "sys/io_posix.c"
#else
static void kept_finish(Io *io, IoOp *op, int64_t r);
static void kept_ended(Io *io, IoOp *op);
#define io_finish kept_finish
#define io_ended kept_ended
#define io_backends epoll_backends
extern const IoBackend *const io_backends[];
#include "sys/io_posix.c"
#undef io_finish
#undef io_ended
#undef io_backends

/* where a record is */
enum { SUBMITTED = 1, HANDED, DONE };
typedef struct {
    EpollOp epoll;
    int where, cancelled;
    int whole;        /* it is over as op->result says, or with r */
    int looks;        /* how many its completion is still kept back */
    int strays;       /* it is for whichever context looks first */
    int64_t r;
    IoOp *next;
} LateOp;
typedef struct {
    Epoll epoll;      /* the first, since epoll's calls take io->own for theirs */
    IoOp *submitted, **submitted_last, *done, **done_last;
    uint32_t seed;
    int lent;         /* atomic: the buffers that are out */
} LateIo;
static const IoBackend late;
static LateOp *late_op(IoOp *op) { return op->own; }
static IoOp *strays;  /* atomic */
enum { HEAD = 16 };
static const char mark[HEAD] = "late's own";

static int late_open(Io *io) {
    LateIo *l = io->own;
    l->submitted_last = &l->submitted;
    l->done_last = &l->done;
    l->seed = 1;
    return epoll_open(io);
}
static void late_close(Io *io) {
    LateIo *l = io->own;
    if (l->submitted || l->done) { printf("FAIL late: a context is closed with something in flight\n"); exit(1); }
    if (__atomic_load_n(&l->lent, __ATOMIC_SEQ_CST)) { printf("FAIL late: a context is closed, and %d buffers have not come back\n", l->lent); exit(1); }
    epoll_close(io);
}
static void late_forked(Io *io) { strays = NULL; epoll_close(io); }

static void done(Io *io, IoOp *op, int whole, int64_t r) {
    LateIo *l = io->own;
    LateOp *o = late_op(op);
    l->seed = l->seed * 1664525u + 1013904223u;
    o->where = DONE;
    o->whole = whole;
    o->r = r;
    o->looks = (int)(l->seed >> 16 & 3);
    o->strays = (l->seed >> 20 & 3) == 0;
    o->next = NULL;
    *l->done_last = op;
    l->done_last = &o->next;
}
static void kept_finish(Io *io, IoOp *op, int64_t r) {
    if (io->backend == &late) done(io, op, 0, r); else io_finish(io, op, r);
}
static void kept_ended(Io *io, IoOp *op) {
    if (io->backend == &late) done(io, op, 1, 0); else io_ended(io, op);
}

static int late_start(Io *io, IoOp *op) {
    LateIo *l = io->own;
    LateOp *o = late_op(op);
    if (op->kind == IO_READ || op->kind == IO_WRITE) {
        int what = io_what(op->desc);
        if (what == 0 || what == 1 || op->offset >= 0) return IO_TO_HELPER;
    } else if (op->kind > IO_CONNECT && op->kind != IO_CHILD) return IO_TO_HELPER;
    o->where = SUBMITTED;
    o->cancelled = 0;
    o->next = NULL;
    *l->submitted_last = op;
    l->submitted_last = &o->next;
    return IO_BEGUN;
}
/* what was gathered reaches the system */
static void late_flush(Io *io) {
    LateIo *l = io->own;
    IoOp *op = l->submitted;
    l->submitted = NULL;
    l->submitted_last = &l->submitted;
    for (IoOp *next; op; op = next) {
        next = late_op(op)->next;
        late_op(op)->where = HANDED;
        if (late_op(op)->cancelled) { done(io, op, 0, -ECANCELED); continue; }
        int s = epoll_start(io, op);
        if (s == IO_ENDED) done(io, op, 1, 0);
        else if (s == IO_HERE) {   /* a device that is always ready */
            int64_t r = op->kind == IO_READ ? sys_read_fd(op->h, io_at(op), io_left(op), NULL) : sys_write_fd(op->h, io_at(op), io_left(op));
            done(io, op, 0, r < 0 ? -errno : r);
        }
    }
}
static void late_cancel(Io *io, IoOp *op) {
    LateOp *o = late_op(op);
    if (o->where == SUBMITTED) o->cancelled = 1;
    else if (o->where == HANDED) epoll_cancel(io, op);
}
static void lend(Io *io, IoOp *op) {
    int64_t room = op->room > 0 ? op->room : 1;
    if (!(op->how & IO_LAZY) || !op->own_data) return;
    char *b = malloc(HEAD + (size_t)room);
    if (!b) { printf("FAIL late: no memory\n"); exit(1); }
    memcpy(b, mark, HEAD);
    memcpy(b + HEAD, op->own_data, (size_t)op->moved);
    io_take_room(op);
    op->data = b + HEAD;
    __atomic_add_fetch(&((LateIo *)io->own)->lent, 1, __ATOMIC_SEQ_CST);
}
static void late_release(Io *io, IoOp *op) {
    if (memcmp(op->data - HEAD, mark, HEAD) != 0) { printf("FAIL late: a buffer that is not its own comes back\n"); exit(1); }
    free(op->data - HEAD);
    __atomic_sub_fetch(&((LateIo *)io->own)->lent, 1, __ATOMIC_SEQ_CST);
}
/* the system has had the buffers until now */
static void touch(IoOp *op) {
    volatile char *data = op->data, *meta = op->meta;
    if (data && op->n > 0) data[0] = data[0];
    if (meta && (op->kind == IO_RECVMSG ? op->mroom : op->mlen) > 0) meta[0] = meta[0];
}
/* op, over as op->result says, as what one call gave */
static int64_t as_given(IoOp *op) {
    if (op->result > 0 && op->moved == op->result) op->moved = 0;
    return op->result;
}
static void leave_astray(IoOp *op) {
    LateOp *o = late_op(op);
    if (o->whole) o->r = as_given(op);
    o->next = __atomic_load_n(&strays, __ATOMIC_RELAXED);
    while (!__atomic_compare_exchange_n(&strays, &o->next, op, 0, __ATOMIC_SEQ_CST, __ATOMIC_RELAXED)) { }
}
static int late_wait(Io *io, int64_t ns) {
    LateIo *l = io->own;
    late_flush(io);
    IoOp *found = __atomic_exchange_n(&strays, NULL, __ATOMIC_SEQ_CST);
    int signal = epoll_sleep(io, l->done || found ? 0 : ns);
    for (IoOp *next; found; found = next) {
        next = late_op(found)->next;
        io_finish(io, found, late_op(found)->r);
    }
    IoOp *op = l->done;
    l->done = NULL;
    l->done_last = &l->done;
    for (IoOp *next; op; op = next) {
        LateOp *o = late_op(op);
        next = o->next;
        if (o->looks-- > 0) {
            o->next = NULL;
            *l->done_last = op;
            l->done_last = &o->next;
            continue;
        }
        touch(op);
        lend(io, op);
        /* (that something is there no other context hears: a system tells it
           to who asked) */
        if (o->strays && !(op->how & IO_OR_READY && io_only_ready(op))) leave_astray(op); else if (o->whole) io_ended(io, op); else io_finish(io, op, o->r);
    }
    return signal;
}

static const IoBackend late = {
    "late", sizeof(LateIo), sizeof(LateOp), late_open, late_close, late_forked, late_start, late_cancel, late_wait,
    epoll_wake, late_flush, late_release, NULL, NULL, NULL, 0
};
const IoBackend *const io_backends[] = { &io_uring, &epoll, &late, NULL };
#endif
