/* What a system answers to runtime/io_ops.h: a backend, a table of calls, beside
   which io.c keeps everything that is the same everywhere -- records,
   deadlines, helpers, the closing of a descriptor over all contexts, the
   order in which operations end. A backend is a file of runtime/sys:
   io_posix.c has epoll's. docs/runtime.md, Operations that wait, sets the
   ring's and the completion port's answers beside it.

   Its calls are made by the owner of the context, but `wake`. It hands every
   operation it has begun to io_finish once, from its own calls, and keeps no
   pointer to a record after that. */
#ifndef RUNE_IO_BACKEND_H
#define RUNE_IO_BACKEND_H

#include "io_ops.h"

#include <errno.h>

/* what `start` says of an operation */
enum {
    IO_BEGUN,        /* io_finish will be called with it */
    IO_ENDED,        /* it is over: io_moved or op->result says how */
    /* for files, paths, READ and WRITE: io.c is to make the call here, on
       the owner's thread, since it does not wait; or on a helper */
    IO_HERE, IO_TO_HELPER
};

typedef struct IoDesc IoDesc;
typedef struct {
    const char *name;
    size_t io_size, op_size;   /* the bytes of its own in a context (io->own) and in a record (op->own), zeros at first
                                  and then as the backend left them */
    /* makes what it needs of the system for the context: 0, or -errno where
       the system does not let it, and the next backend is asked. The calling
       thread is the context's owner for good */
    int (*open)(Io *io);
    /* gives it back. Nothing is in flight */
    void (*close)(Io *io);
    /* in the child of a fork: gives up the child's part of it, and changes
       nothing that is the parent's too */
    void (*forked)(Io *io);
    /* begins op, or says what else is to be done with it. op->desc is what
       the context knows of its descriptor, NULL for a kind without one; op is
       on its list already */
    int (*start)(Io *io, IoOp *op);
    /* asks the system to give op up. io_finish is called for it, here or
       later, with what the system answers: -ECANCELED where it did give it
       up, its own result where that came first. In a bounded time */
    void (*cancel)(Io *io, IoOp *op);
    /* gives the system what was gathered, takes what is over (io_finish), and
       sleeps until something is, for ns at most: 0 only looks, a negative
       number is without end. 1 where a signal ended the sleep, else 0; it may
       return early with nothing. io->asleep is set while it may sleep */
    int (*wait)(Io *io, int64_t ns);
    /* any thread, or a signal's handler: ends the sleep the owner is in, or
       is about to begin. Called once for a sleep; it leaves errno alone */
    void (*wake)(Io *io, Io *from);
    /* gives the system what was gathered. NULL: nothing is */
    void (*flush)(Io *io);
    /* op, of IO_LAZY, gives its buffer (data) back, which was io's, op->io.
       By whichever thread holds the record. NULL: the buffers are io.c's */
    void (*release)(Io *io, IoOp *op);
    /* nothing is in flight on d any more in this context, and its descriptor
       is about to be closed: forget it. NULL: nothing is known of it */
    void (*forget)(Io *io, IoDesc *d);
    /* any thread: IO_OVER where a wait of no length would find something, or
       may; IO_WOKEN where `alert` would have more come. NULL: nothing comes
       but what io.c knows of itself */
    int (*comes)(const Io *io);
    /* the owner, away from here, in a signal's handler: gives the system what
       was gathered, and lets it bring what is over. NULL: any thread's wait does */
    void (*alert)(Io *io);
    int fetches;         /* io_fetches */
} IoBackend;

/* the backends of the system, the one to be asked first at the front, NULL
   at the end: runtime/sys/io_posix.c, io_win.c, io_none.c. io.c has one more
   behind them, "place", which makes every call where it stands */
extern const IoBackend *const io_backends[];

/* ---- a descriptor, as one context knows it: from the first operation on it
   until it is closed by an IO_CLOSE */
struct IoDesc {
    int h;
    int what;            /* sys_desc_kind's: 0 a file, 1 a directory, 3 a terminal, 4 a pipe, 5 a socket, 6 a device */
    int first;           /* no context of the hub knew it before this one: where a system ties a descriptor to who
                            uses it first, that is this one */
    int state;           /* the backend's own */
    int64_t mark;        /* the same */
    int closing;
    IoOp *ops, **last;   /* what is in flight on it, the oldest first (op->next) */
    struct IoUse *use;
    IoDesc *next;
};

struct Io {
    IoHub *hub;
    const IoBackend *backend;
    void *own;                       /* the backend's bytes */
    const volatile int *interrupt;
    void *owner;                     /* the caller's (io_belongs) */
    int asleep;                      /* atomic: the owner sleeps in the system, or is about to */
    int others;                      /* the caller is not the owner (io_look_for) */
    /* the rest is io.c's */
    int rung, called, asked, ringing;   /* atomic */
    struct IoNote *inbox;            /* atomic */
    int64_t in_flight;
    TimerHeap timers;
    IoOp *over, **over_last;
    IoOp *submitted;                 /* the one io_submit is at, or io_close_now */
    Timer *due, **due_last;
    IoDesc **descs;
    uint32_t ndescs, desc_size;
    IoOp *loose;                     /* what is in flight on no descriptor */
    IoOp *kept;                      /* records for the next io_op (op->after), */
    int nkept;                       /* KEPT at most */
    Io *next, **link;                /* the hub's contexts */
};

/* ---- what io.c does for a backend */
/* op, begun by io's backend, is over with the result r, or r more of its
   bytes went: IO_ALL is seen to here, by a start of the rest. op may be
   another context's, where the system gives a completion to who used the
   descriptor first; its owner is then told and woken */
void io_finish(Io *io, IoOp *op, int64_t r);
/* the same for one that is over as op->result says, io_moved's or its own */
void io_ended(Io *io, IoOp *op);
/* one try of a socket's kind, by a call that does not wait: 1 where op is
   over, as op->result says, and 0 where it would have waited. An IO_CONNECT
   that is under way has op->begun */
int io_try(IoOp *op);
/* what the system has for op is there, `seen` (NET_EV_READ and the others): 1
   where op, of IO_OR_READY, is over with that, its caller's to take; 0 where it
   is to be tried */
static inline int io_ready(IoOp *op, int seen) {
    if (!(op->how & IO_OR_READY) || op->data || !seen) return 0;
    op->result = seen;
    return 1;
}
/* a call gave r of op's bytes, or -errno: 1 where op is over with that, and
   op->result says so, 0 where IO_ALL wants more */
int io_moved(IoOp *op, int64_t r);
/* where op's next bytes go or come from, and how many it wants */
static inline char *io_at(const IoOp *op) { return op->data + op->moved; }
static inline int64_t io_left(const IoOp *op) { return op->n - op->moved; }
/* the buffer of an IO_LAZY record, io.c's own, once there is something to put
   in it, 0 or -ENOMEM; and back again. A backend with buffers of its own
   sets data instead and has `release` */
int io_give_room(IoOp *op);
void io_take_room(IoOp *op);
/* what the context knows of a descriptor, or NULL */
IoDesc *io_known(Io *io, int h);
/* sys_desc_kind of d, asked once: -1, and errno, where it is none */
int io_what(IoDesc *d);
/* the socket does not wait from now on, set once in the process: accept and
   connect have no other way to be asked not to */
int io_nonblocking(Io *io, IoDesc *d);
/* op is to be started again in ns nanoseconds: what the system gives no
   word of */
int io_later(Io *io, IoOp *op, int64_t ns);

#endif
