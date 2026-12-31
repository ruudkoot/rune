/* Operations that wait (io_ops.h): what is the same whatever the system does
   them with (io_backend.h). docs/runtime.md, Operations that wait.

   A record in flight is on the list of its descriptor, or of the context's
   loose ones, until it is over; then it is on the list io_take empties, or,
   abandoned, freed. What another thread has for a context -- a helper's
   call that is done, a descriptor to be given up, a completion that came to
   another context's port -- is put into its inbox as a note, by one atomic
   exchange, and rings it where it sleeps. The hub's lock guards the queue of
   the helpers and the list of who uses which descriptor, and is not held
   while a call is made. */
#include "io_ops.h"
#include "io_backend.h"

#include <errno.h>
#include <stdlib.h>
#include <string.h>

/* op->state */
enum {
    HELD,        /* the caller's */
    STARTS,      /* in io_submit, or started again */
    BEGUN,       /* the backend's */
    HELPED,      /* op->job is the helpers' */
    CLOSES,      /* an IO_CLOSE that waits for other contexts */
    ENDED        /* over, for io_take */
};
/* a Timer's `what`, beside 0, a caller's: a record's, for its deadline or for
   when it is to be started again; a caller's that io_due will give */
enum { RECORD = 1, DUE = 2 };
/* what a note is */
enum { NOTE_JOB, NOTE_DROP, NOTE_OP };

typedef struct IoNote IoNote;
typedef struct IoJob IoJob;
typedef struct IoUse IoUse;
typedef struct HubDesc HubDesc;

/* the calls that helpers make, by whether each ends by itself (after a time, or
   with the disk) or may wait for what another of them is to do: so many of
   either at once, or those that wait would keep out the one they wait for */
enum { BRIEF, LONG, SORTS };
/* a call for a helper. Once nobody waits for it any more (op NULL) it owns
   itself, and the helper frees it */
struct IoJob {
    IoNote note;
    IoJob *next, **link;       /* in the queue */
    IoOp *op;
    enum { QUEUED, RUNNING, MADE } state;
    int sort, kind, flags, mode;
    int64_t (*call)(void *data, int64_t room);
    void (*drop)(int64_t result, void *data, int64_t room);
    char *data;                /* a call's, an open's */
    int64_t room, result;
    SysThread *by;             /* the helper that is in it */
    int cuttable;
    int cut;                   /* atomic: it is to end (io_cut) */
    int rest;                  /* so many milliseconds after it was told so last it is told again */
};

/* that a context has used a descriptor */
struct IoUse {
    IoNote note;
    Io *io;
    IoDesc *desc;
    HubDesc *of;
    IoUse *next;
    int sent, heard, gone;     /* the note is in the inbox, has been taken out; the use ended before it was */
};
struct HubDesc {
    int h, nonblocking;
    uint64_t id;               /* no other's, before or after */
    IoOp *closing;             /* the IO_CLOSE that waits for the uses to end */
    int ending;                /* the system is closing it */
    IoUse *uses;
    HubDesc *next;
};

struct IoHub {
    SysLock *lock;
    SysCond *work;             /* a job is queued, or the helpers are to end */
    SysCond *closed;           /* the system has closed a descriptor */
    const char *backend;
    void (*asks)(void *with, Io *io);   /* (IoHubOptions) */
    void (*waits)(void *with, Io *io);
    void *with;
    size_t op_size;            /* a backend's bytes in a record, room for each it may be */
    int most[SORTS];           /* how many calls of each sort are made at once */
    int nhelpers, idle, ending;
    SysThread **helpers;       /* room for the sum of those */
    IoJob *queue[SORTS], **queue_last[SORTS];
    int queued[SORTS], running[SORTS];
    HubDesc **descs;
    uint32_t ndescs, desc_size;
    uint64_t ids, closed_ever; /* the last id that was given; atomic: how many descriptors were closed */
    Io *contexts;
};

/* ---------------------------------------------------------------- notes */
/* ends the sleep the owner is in or about to begin. The owner says that it
   is asleep and then looks at what it was sent; the others send and then
   look whether it sleeps: one of the two sees the other. `rung` is unset
   before each sleep, so that one ring does for all who find it asleep */
static void ring(Io *io, Io *from) {
    if (__atomic_load_n(&io->asleep, __ATOMIC_SEQ_CST) && !__atomic_exchange_n(&io->rung, 1, __ATOMIC_SEQ_CST))
        io->backend->wake(io, from);
}
void io_wake(Io *io, Io *from) {
    if (!__atomic_exchange_n(&io->called, 1, __ATOMIC_SEQ_CST)) ring(io, from);
}
void io_ask(Io *io, Io *from) {
    __atomic_store_n(&io->asked, 1, __ATOMIC_SEQ_CST);
    ring(io, from);
}
void io_unasked(Io *io) { __atomic_store_n(&io->asked, 0, __ATOMIC_SEQ_CST); }
/* something the owner waits for, or is made to hear of under the hub's lock,
   so that io is there until it has heard; and io_free waits for `ringing`,
   so that it is there until it has been rung */
static void send(Io *io, IoNote *note, int what, Io *from) {
    __atomic_add_fetch(&io->ringing, 1, __ATOMIC_SEQ_CST);
    note->what = what;
    IoNote *was = __atomic_load_n(&io->inbox, __ATOMIC_RELAXED);
    do note->next = was;
    while (!__atomic_compare_exchange_n(&io->inbox, &was, note, 0, __ATOMIC_SEQ_CST, __ATOMIC_RELAXED));
    ring(io, from);
    __atomic_sub_fetch(&io->ringing, 1, __ATOMIC_SEQ_CST);
}
/* what the inbox holds, the oldest first */
static IoNote *notes(Io *io) {
    if (!__atomic_load_n(&io->inbox, __ATOMIC_RELAXED)) return NULL;
    IoNote *n = __atomic_exchange_n(&io->inbox, NULL, __ATOMIC_SEQ_CST), *first = NULL;
    while (n) { IoNote *next = n->next; n->next = first; first = n; n = next; }
    return first;
}

/* ---------------------------------------------------------------- records */
static int64_t or_error(int64_t r) { return r < 0 ? -(int64_t)errno : r; }

/* A fiber that waits for a socket makes a record and frees it at every
   message, and one of a few hundred bytes is dear to C's allocator where many
   were freed before it. So a context keeps some, for its owner. More than
   these are free at once only where many waits end and few begin.
   AddressSanitizer is told that nobody is to touch them (KEEPS_OUT) */
enum { KEPT = 32 };
#if defined(__SANITIZE_ADDRESS__)
void __asan_poison_memory_region(void const volatile *p, size_t n);
void __asan_unpoison_memory_region(void const volatile *p, size_t n);
#define KEEPS_OUT(p, n) __asan_poison_memory_region(p, n)
#define LETS_IN(p, n) __asan_unpoison_memory_region(p, n)
#else
#define KEEPS_OUT(p, n) ((void)0)
#define LETS_IN(p, n) ((void)0)
#endif
/* the bytes of a record without an address, the backend's behind its own */
#define RECORD_HEAD ((sizeof(IoOp) + 15) & ~(size_t)15)
static IoOp *kept_op(Io *io) {
    IoOp *op = io->kept;
    LETS_IN(op, RECORD_HEAD + io->hub->op_size);
    io->kept = op->after;
    io->nkept--;
    return op;
}

IoOp *io_op(Io *io, int kind, int64_t room) {
    int address = kind == IO_RECVFROM || kind == IO_SENDTO || kind == IO_ACCEPT || kind == IO_CONNECT;
    size_t own = io->hub->op_size, head = RECORD_HEAD;
    if (kind < 0 || kind >= IO_KINDS || room < 0 || (uint64_t)room > SIZE_MAX / 2) { errno = EINVAL; return NULL; }
    IoOp *op;
    if (!address && io->kept) memset(op = kept_op(io), 0, head + own);
    else if (!(op = calloc(1, head + own + (address ? NET_ADDR_MAX : 0)))) return NULL;
    op->kind = kind;
    op->h = -1;
    op->offset = -1;
    op->deadline = TIME_NEVER;
    op->n = op->room = room;
    op->io = io;
    op->own = (char *)op + head;
    if (address) op->addr = (char *)op + head + own;
    if (room > 0) {
        op->data = op->own_data = malloc((size_t)room);
        if (!op->data) { free(op); errno = ENOMEM; return NULL; }
    }
    return op;
}
/* a lazy record's buffer, once there is something to put in it, and back */
int io_give_room(IoOp *op) {
    if (op->data || !(op->how & IO_LAZY)) return 0;
    op->data = op->own_data = malloc(op->room > 0 ? (size_t)op->room : 1);
    return op->data ? 0 : -ENOMEM;
}
void io_take_room(IoOp *op) {
    if (!(op->how & IO_LAZY)) return;
    free(op->own_data);
    op->data = op->own_data = NULL;
}
static void room_back(IoOp *op) {
    if (!(op->how & IO_LAZY) || !op->data) return;
    if (!op->own_data && op->io->backend->release) { op->io->backend->release(op->io, op); op->data = NULL; }
    else io_take_room(op);
}
void io_op_free(IoOp *op) {
    if (!op) return;
    room_back(op);
    free(op->own_data);
    free(op);
}
void io_op_keep(Io *io, IoOp *op) {
    if (!op || !io || op->addr || io->nkept >= KEPT) { io_op_free(op); return; }
    room_back(op);
    free(op->own_data);
    op->after = io->kept;
    io->kept = op;
    io->nkept++;
    KEEPS_OUT(op, RECORD_HEAD + io->hub->op_size);
}

/* a record that is over and nobody will take, and what the system gave */
static void nobody(IoOp *op) {
    if (op->result >= 0 && op->ended == IO_RAN) {
        if (op->kind == IO_ACCEPT) sys_net_close((int)op->result);
        if (op->kind == IO_OPEN) sys_close_fd((int)op->result);
        if (op->kind == IO_CALL && op->drop) op->drop(op->result, op->data, op->room);
    }
    op->state = HELD;
    io_op_free(op);
}

/* ---- in flight */
static void list(IoOp *op, IoOp **at) {
    op->link = at;
    op->next = *at;
    if (op->next) op->next->link = &op->next;
    *at = op;
}
static void enter(Io *io, IoOp *op) {
    io->in_flight++;
    if (op->desc) {
        list(op, op->desc->last);
        op->desc->last = &op->next;
    } else list(op, &io->loose);
}
static void leave(Io *io, IoOp *op) {
    if (op->desc && op->desc->last == &op->next) op->desc->last = op->link;
    *op->link = op->next;
    if (op->next) op->next->link = op->link;
    op->next = NULL;
    op->link = NULL;
    io->in_flight--;
}

int io_moved(IoOp *op, int64_t r) {
    int transfer = op->kind == IO_READ || op->kind == IO_WRITE || op->kind == IO_RECV || op->kind == IO_SEND;
    op->result = r;
    if (r < 0) return 1;
    if (op->kind == IO_RECVFROM || op->kind == IO_SENDTO || op->kind == IO_RECVMSG || op->kind == IO_SENDMSG) op->moved = r;
    if (!transfer) return 1;
    op->moved += r;
    op->result = op->moved;
    return r == 0 || !(op->how & IO_ALL) || op->moved >= op->n;
}
/* the result of one that was given up for op->why */
static void given_up(IoOp *op) {
    op->ended = op->why;
    op->result = op->why == IO_TIMED_OUT ? -ETIMEDOUT : op->why == IO_CLOSED ? -EBADF : -ECANCELED;
}
static void let_go(Io *io, IoDesc *d);
static void over(Io *io, IoOp *op) {
    IoDesc *d = op->desc;
    leave(io, op);
    timer_clear(&io->timers, &op->timer);
    if (d && (op->kind == IO_POLL || op->how & IO_OR_READY)) {
        /* (the system closes it after this, and counts it before) */
        op->of = d->use->of->id;
        op->closed = __atomic_load_n(&io->hub->closed_ever, __ATOMIC_SEQ_CST);
    }
    op->desc = NULL;
    if (op->how & IO_LAZY && op->result < 0 && op->moved == 0) room_back(op);
    if (op->orphan) nobody(op);
    else if (op == io->submitted) {
        io->submitted = NULL;
        op->state = HELD;
    } else {
        op->state = ENDED;
        op->after = NULL;
        *io->over_last = op;
        io->over_last = &op->after;
    }
    if (d && d->closing == 1 && !d->ops) let_go(io, d);
}
int io_has(const Io *io) { return (io->over ? IO_OVER : 0) | (io->due ? IO_DUE : 0); }
IoOp *io_take(Io *io) {
    IoOp *op = io->over;
    if (!op) return NULL;
    io->over = op->after;
    if (!io->over) io->over_last = &io->over;
    op->after = NULL;
    op->state = HELD;
    return op;
}
int64_t io_in_flight(const Io *io) { return io->in_flight; }

/* ---------------------------------------------------------------- calls that do not wait for another end */
/* the kinds of files and of paths, and a read or a write of a file: the
   system's answer. On the owner's thread, or a helper's, which reads the
   record while its owner leaves it alone */
static int64_t call_here(const IoOp *op) {
    const char *second;
    switch (op->kind) {
    case IO_READ:
        return or_error(op->offset < 0 ? sys_read_fd(op->h, io_at(op), io_left(op), NULL)
                                       : sys_pread_fd(op->h, io_at(op), io_left(op), op->offset + op->moved));
    case IO_WRITE:
        return or_error(op->offset < 0 ? sys_write_fd(op->h, io_at(op), io_left(op))
                                       : sys_pwrite_fd(op->h, io_at(op), io_left(op), op->offset + op->moved));
    case IO_SYNC: return or_error(sys_fsync(op->h));
    case IO_TRUNCATE: return or_error(sys_ftruncate(op->h, op->n));
    case IO_STAT: {
        int64_t out[11];
        if (op->room < IO_STAT_ROOM) return -EINVAL;
        int64_t r = or_error(sys_stat_of(op->h < 0 ? op->data : NULL, op->flags & 1, op->h, out));
        if (r >= 0) memcpy(op->data, out, sizeof out);
        return r;
    }
    case IO_OPEN: return or_error(sys_openf(op->data, op->flags, op->mode));
    case IO_UNLINK: return or_error(sys_remove(op->data));
    case IO_RMDIR: return or_error(sys_rmdir(op->data));
    case IO_MKDIR: return or_error(sys_mkdir(op->data));
    case IO_RENAME: case IO_LINK: case IO_SYMLINK:
        second = op->data + strlen(op->data) + 1;
        return or_error(op->kind == IO_RENAME ? sys_rename(op->data, second)
                        : op->kind == IO_LINK ? sys_link(op->data, second) : sys_symlink(op->data, second));
    default: return -EINVAL;
    }
}

/* ---------------------------------------------------------------- one try of a socket's */
int io_try(IoOp *op) {
    int64_t r;
    int flags = (op->flags & ~NET_MSG_WAITALL) | NET_MSG_DONTWAIT;
    if (io_give_room(op) < 0) return io_moved(op, -ENOMEM);
    switch (op->kind) {
    case IO_RECV: r = sys_net_recv(op->h, io_at(op), io_left(op), flags); break;
    case IO_SEND: r = sys_net_send(op->h, io_at(op), io_left(op), flags); break;
    case IO_RECVFROM: r = sys_net_recvfrom(op->h, op->data, op->n, flags, op->addr, NET_ADDR_MAX, &op->alen); break;
    case IO_SENDTO: r = sys_net_sendto(op->h, op->data, op->n, flags, op->addr, op->alen); break;
    case IO_RECVMSG: r = sys_net_recvmsg(op->h, op->data, op->n, flags, op->meta, op->mroom, &op->mlen); break;
    case IO_SENDMSG: {
        const char *bufs[1];
        int64_t lens[1];
        bufs[0] = op->data;
        lens[0] = op->n;
        r = sys_net_sendmsg(op->h, bufs, lens, 1, flags, op->meta, op->mlen);
        break;
    }
    case IO_ACCEPT:
        memset(op->addr, 0, NET_ADDR_MAX);
        r = sys_net_accept(op->h, op->flags & 1, op->addr, NET_ADDR_MAX);
        /* the peer was gone before it was accepted: the next one, then */
        if (r == -ECONNABORTED) r = -EAGAIN;
        break;
    case IO_CONNECT:
        r = op->begun ? sys_net_connect_result(op->h) : sys_net_connect(op->h, op->addr, op->alen);
        if (r == -EINPROGRESS || r == -EALREADY || r == -EWOULDBLOCK) {
            op->begun = r != -EWOULDBLOCK;
            r = -EAGAIN;
        }
        break;
    default: r = -EINVAL;
    }
    if (r == -EAGAIN || r == -EWOULDBLOCK) {
        if (op->moved == 0) io_take_room(op);
        return 0;
    }
    return io_moved(op, r);
}

/* ---------------------------------------------------------------- helpers */
/* what the calling thread, a helper, is in the middle of */
static __thread IoJob *my_job;
const volatile int *io_cut(void) { return my_job ? &my_job->cut : NULL; }
static inline int cut_short(const IoJob *job) { return __atomic_load_n(&job->cut, __ATOMIC_SEQ_CST); }
/* whether a call's own data is the job's: it goes on with them though its
   record is gone */
static inline int own_data(int kind) { return kind == IO_CALL || kind == IO_OPEN; }
/* a call of its own, or the record's. An open may wait for whoever has the
   other end of a pipe, until it is cut short (tells); any other signal,
   one that was for the call before it too, it goes on after */
static int64_t make(IoJob *job) {
    if (job->kind == IO_CALL) return job->call(job->data, job->room);
    if (job->kind != IO_OPEN) return call_here(job->op);
    while (!cut_short(job)) {
        int64_t r = or_error(sys_openf(job->data, job->flags, job->mode));
        if (r != -EINTR) return r;
    }
    return -EINTR;
}
static void job_free(IoJob *job) {
    if (own_data(job->kind)) {
        if (job->result >= 0 && job->state == MADE) {
            if (job->kind == IO_OPEN) sys_close_fd((int)job->result);
            else if (job->drop) job->drop(job->result, job->data, job->room);
        }
        free(job->data);
    }
    free(job);
}
/* how many of the jobs that wait could be made now, were there threads */
static int ready(const IoHub *hub) {
    int n = 0;
    for (int s = 0; s < SORTS; s++) {
        int room = hub->most[s] - hub->running[s];
        n += hub->queued[s] < room ? hub->queued[s] : room;
    }
    return n;
}
static void unqueued(IoHub *hub, IoJob *job) {
    *job->link = job->next;
    if (job->next) job->next->link = job->link; else hub->queue_last[job->sort] = job->link;
    hub->queued[job->sort]--;
}
static IoJob *next_job(IoHub *hub) {
    for (int s = 0; s < SORTS; s++) {
        IoJob *job = hub->running[s] < hub->most[s] ? hub->queue[s] : NULL;
        if (job) { unqueued(hub, job); return job; }
    }
    return NULL;
}
static void helper(SysThread *self, void *arg) {
    IoHub *hub = arg;
    sys_lock_take(hub->lock);
    for (;;) {
        IoJob *job;
        while (!(job = next_job(hub))) {
            if (hub->ending) { sys_lock_give(hub->lock); return; }
            if (hub->idle >= hub->most[BRIEF]) {
                /* more than those are for the calls that wait for each other, and go with them */
                int i = 0;
                while (hub->helpers[i] != self) i++;
                hub->helpers[i] = hub->helpers[--hub->nhelpers];
                sys_lock_give(hub->lock);
                sys_thread_ends(self);
            }
            hub->idle++;
            sys_cond_wait(hub->work, hub->lock);
            hub->idle--;
        }
        job->state = RUNNING;
        job->by = self;
        hub->running[job->sort]++;
        sys_lock_give(hub->lock);
        my_job = job;
        if (job->cuttable) sys_thread_cuttable(1);   /* (what a call of the program's own is in ends for no signal of this) */
        int64_t r = make(job);
        if (job->cuttable) sys_thread_cuttable(0);
        my_job = NULL;
        sys_lock_take(hub->lock);
        hub->running[job->sort]--;
        job->result = r;
        job->state = MADE;   /* and what job->op is, it stays */
        sys_lock_give(hub->lock);
        if (job->op) send(job->op->io, &job->note, NOTE_JOB, NULL); else job_free(job);
        sys_lock_take(hub->lock);
    }
}
static inline int cuttable(const IoOp *op) { return op->kind == IO_OPEN || (op->how & IO_CUT); }
/* foreign code may want as much stack as the main thread has: address space,
   of which a thread uses what it touches */
#define HELPER_STACK ((size_t)(sizeof(void *) > 4 ? 8 : 1) << 20)

/* op's call to the helpers: 1, or 0 where no thread is to be had, and it is
   to be made here. -ENOMEM: where that is so of a call that may wait (LONG)
   while every helper there is has one of those to make. Nothing says that any
   of them ends, so it might wait in line for good, and here as well */
static int to_helper(Io *io, IoOp *op) {
    IoHub *hub = io->hub;
    IoJob *job = calloc(1, sizeof *job);
    int sort = op->kind == IO_OPEN || (op->how & IO_LONG) ? LONG : BRIEF, all_wait = 0;
    if (!job) return sort == LONG ? -ENOMEM : 0;
    job->op = op;
    job->kind = op->kind;
    job->flags = op->flags;
    job->mode = op->mode;
    job->cuttable = cuttable(op);
    job->sort = sort;
    if (own_data(op->kind)) {
        job->call = op->call;
        job->drop = op->drop;
        job->data = op->data;
        job->room = op->room;
    }
    sys_lock_take(hub->lock);
    if (hub->queued[job->sort] < hub->most[job->sort] - hub->running[job->sort] && ready(hub) >= hub->idle &&
        hub->nhelpers < hub->most[BRIEF] + hub->most[LONG]) {
        SysThread *t = sys_thread_start(helper, hub, HELPER_STACK);
        if (t) hub->helpers[hub->nhelpers++] = t;
        else all_wait = hub->nhelpers <= hub->running[LONG] + hub->queued[LONG];
    }
    if (!hub->nhelpers || all_wait) {
        int refused = hub->nhelpers && sort == LONG;
        sys_lock_give(hub->lock);
        free(job);
        return refused ? -ENOMEM : 0;
    }
    job->link = hub->queue_last[job->sort];
    *job->link = job;
    hub->queue_last[job->sort] = &job->next;
    hub->queued[job->sort]++;
    op->job = job;
    op->state = HELPED;
    int idle = hub->idle;
    sys_lock_give(hub->lock);
    if (idle) sys_cond_signal(hub->work, 0);   /* the one that wakes finds the lock free */
    return 1;
}
/* job, which a helper is in, is to end: its word says so, which the helper asks
   before each call of the system's, and the call that it is in is ended. It may
   have asked and be about to begin that call, so it is told again after a
   millisecond, after two more, and so on up to a tenth of a second (job->rest),
   for as long as it takes. 0: it cannot be told. Under the lock */
static int tells(IoJob *job) {
    __atomic_store_n(&job->cut, 1, __ATOMIC_SEQ_CST);
    job->rest = !job->rest ? 1 : job->rest < 50 ? 2 * job->rest : 100;
    return sys_thread_cut(job->by);
}
/* op, HELPED, is given up: taken out of the queue; its call told to end; left
   to the helper, where that may be or nobody waits for it; or it ends as it
   ends. 1 where it is op's no more. all: nobody waits for it (LEAVES), nor for
   the end of what was told to end (LEAVES_ALL) */
enum { LEAVES = 1, LEAVES_ALL = 2 };
static int from_helper(Io *io, IoOp *op, int all) {
    IoHub *hub = io->hub;
    IoJob *job = op->job;
    int gone = 1, rest = 0;
    sys_lock_take(hub->lock);
    if (job->state == QUEUED) {
        unqueued(hub, job);
        sys_lock_give(hub->lock);
        free(job);
    } else if (job->state == RUNNING && cuttable(op) && timer_room(&io->timers) == 0 && tells(job) && all != LEAVES_ALL) {
        gone = 0;
        rest = job->rest;
        sys_lock_give(hub->lock);
    } else if (job->state == RUNNING && own_data(job->kind) && (all || cuttable(op) || (op->how & IO_MAY_LEAVE)) &&
               op->data == op->own_data) {   /* memory of the caller's is not the helper's to keep */
        job->op = NULL;
        sys_lock_give(hub->lock);
        op->data = op->own_data = NULL;
    } else {
        gone = 0;
        sys_lock_give(hub->lock);
    }
    if (gone) op->job = NULL;
    if (rest) {
        op->timer.what = RECORD;
        timer_set(&io->timers, &op->timer, io_now(io) + (int64_t)rest * 1000000);
    }
    return gone;
}

/* ---------------------------------------------------------------- descriptors */
static uint32_t bucket(int h, uint32_t size) { return ((uint32_t)h * 2654435769u >> 7) & (size - 1); }

/* the hub's entry of h, or NULL; under the lock. While the system closes a
   descriptor nobody can say whether its number is still that one's or
   already another's, so that is waited for */
static HubDesc *hub_desc(IoHub *hub, int h) {
    for (;;) {
        HubDesc *e = hub->desc_size ? hub->descs[bucket(h, hub->desc_size)] : NULL;
        while (e && e->h != h) e = e->next;
        if (!e || !e->ending) return e;
        sys_cond_wait(hub->closed, hub->lock);
    }
}
/* a table of twice the size where it is full, or as it was where there is
   no memory; the entries begin with h and end their first words with next */
#define TABLE_GROW(T, table, n, size)                                                          \
    do {                                                                                       \
        uint32_t more = (size) ? (size) * 2 : 64;                                              \
        T **grown = (n) < (size) ? NULL : calloc(more, sizeof *grown);                         \
        for (uint32_t i = 0; grown && i < (size); i++)                                         \
            for (T *e_ = (table)[i], *next_; e_; e_ = next_) {                                 \
                next_ = e_->next;                                                              \
                T **to = &grown[bucket(e_->h, more)];                                          \
                e_->next = *to;                                                                \
                *to = e_;                                                                      \
            }                                                                                  \
        if (grown) { free(table); (table) = grown; (size) = more; }                            \
    } while (0)

/* a new entry of h, or NULL */
static HubDesc *hub_desc_new(IoHub *hub, int h) {
    TABLE_GROW(HubDesc, hub->descs, hub->ndescs, hub->desc_size);
    HubDesc *e = hub->desc_size ? calloc(1, sizeof *e) : NULL;
    if (!e) return NULL;
    HubDesc **at = &hub->descs[bucket(h, hub->desc_size)];
    e->h = h;
    e->id = ++hub->ids;
    e->next = *at;
    *at = e;
    hub->ndescs++;
    return e;
}
static void hub_desc_free(IoHub *hub, HubDesc *e) {
    HubDesc **at = &hub->descs[bucket(e->h, hub->desc_size)];
    while (*at != e) at = &(*at)->next;
    *at = e->next;
    hub->ndescs--;
    free(e);
}

IoDesc *io_known(Io *io, int h) {
    IoDesc *d = io->desc_size ? io->descs[bucket(h, io->desc_size)] : NULL;
    while (d && d->h != h) d = d->next;
    return d;
}
/* what the context knows of h, from now on if it knew nothing. NULL and the
   reason where h is being closed, or there is no memory */
static IoDesc *desc_of(Io *io, int h, int *why) {
    IoHub *hub = io->hub;
    IoDesc *d = io_known(io, h);
    *why = -EBADF;
    if (d) return d->closing ? NULL : d;
    if (h < 0) return NULL;
    *why = -ENOMEM;
    TABLE_GROW(IoDesc, io->descs, io->ndescs, io->desc_size);
    d = io->desc_size ? calloc(1, sizeof *d) : NULL;
    IoUse *u = calloc(1, sizeof *u);
    if (!d || !u) { free(d); free(u); return NULL; }
    sys_lock_take(hub->lock);
    HubDesc *e = hub_desc(hub, h);
    if (!e) {
        e = hub_desc_new(hub, h);
        d->first = 1;
    } else if (e->closing) { e = NULL; *why = -EBADF; }
    if (e) {
        u->io = io;
        u->desc = d;
        u->of = e;
        u->next = e->uses;
        e->uses = u;
    }
    sys_lock_give(hub->lock);
    if (!e) { free(d); free(u); return NULL; }
    IoDesc **at = &io->descs[bucket(h, io->desc_size)];
    d->h = h;
    d->what = -1;
    d->last = &d->ops;
    d->use = u;
    d->next = *at;
    *at = d;
    io->ndescs++;
    return d;
}
int io_what(IoDesc *d) {
    if (d->what < 0) d->what = sys_desc_kind(d->h);
    return d->what;
}
int io_nonblocking(Io *io, IoDesc *d) {
    int r = 0;
    sys_lock_take(io->hub->lock);
    HubDesc *e = d->use->of;
    if (!e->nonblocking) {
        r = sys_net_nonblocking(d->h, 1);
        if (r >= 0) e->nonblocking = 1;
    }
    sys_lock_give(io->hub->lock);
    return r < 0 ? r : 0;
}

/* op, another context's, is over with r: its owner is told */
static void far(Io *from, IoOp *op, int64_t r) {
    op->far = r;
    send(op->io, &op->note, NOTE_OP, from);
}
/* e, which nobody uses any more, is closed for the IO_CLOSE that waits for
   it. Under the lock, which is let go of meanwhile and at the end. (A signal
   does not keep a descriptor open.) */
static void close_now(Io *io, HubDesc *e) {
    IoHub *hub = io->hub;
    IoOp *op = e->closing;
    int h = e->h;
    e->ending = 1;
    __atomic_add_fetch(&hub->closed_ever, 1, __ATOMIC_SEQ_CST);
    sys_lock_give(hub->lock);
    int64_t r = or_error(op->flags ? sys_dup2(op->flags - 1, h) : sys_close_fd(h));
    if (r == -EINTR && !op->flags) r = 0;
    sys_lock_take(hub->lock);
    hub_desc_free(hub, e);
    sys_lock_give(hub->lock);
    sys_cond_signal(hub->closed, 1);
    if (op->io == io) { op->result = r; over(io, op); } else far(io, op, r);
}
/* the context uses d no more, on which nothing is in flight. The last use of
   a descriptor that waits to be closed closes it */
static void let_go(Io *io, IoDesc *d) {
    IoHub *hub = io->hub;
    IoUse *u = d->use, **at;
    IoDesc **in = &io->descs[bucket(d->h, io->desc_size)];
    if (io->backend->forget) io->backend->forget(io, d);
    while (*in != d) in = &(*in)->next;
    *in = d->next;
    io->ndescs--;
    free(d);
    sys_lock_take(hub->lock);
    HubDesc *e = u->of;
    for (at = &e->uses; *at != u; at = &(*at)->next) { }
    *at = u->next;
    if (u->sent && !u->heard) u->gone = 1; else free(u);
    if (!e->uses && e->closing) { close_now(io, e); return; }
    if (!e->uses) hub_desc_free(hub, e);
    sys_lock_give(hub->lock);
}

/* ---------------------------------------------------------------- the end that is asked for */
/* op, whose end is asked for, is at a helper: for the first time, or once more */
static void leave_helper(Io *io, IoOp *op, int all) {
    if (!from_helper(io, op, all)) return;
    given_up(op);
    over(io, op);
}
/* op is to end, for why; all: nobody waits for it, so that its call is left to
   the helper that is in it (from_helper), also where an earlier end was not to
   do that */
static void give_up(Io *io, IoOp *op, int why, int all) {
    if (op->state != BEGUN && op->state != HELPED) return;
    if (op->why && !(all && op->state == HELPED)) return;
    if (!op->why) op->why = why;
    if (op->state == BEGUN) io->backend->cancel(io, op); else leave_helper(io, op, all);
}
void io_cancel(Io *io, IoOp *op) { give_up(io, op, IO_CANCELLED, 0); }
void io_abandon(Io *io, IoOp *op) {
    if (op->state == HELD) return;
    if (op->state != ENDED) {
        op->orphan = 1;
        give_up(io, op, IO_CANCELLED, LEAVES);
        return;
    }
    IoOp **at = &io->over;
    while (*at != op) at = &(*at)->after;
    *at = op->after;
    if (io->over_last == &op->after) io->over_last = at;
    nobody(op);
}
/* each of a list of operations in flight is to end, for why; all: nobody
   waits for them (give_up). The end of one takes that one alone off the list */
static void end_each(Io *io, IoOp *op, int why, int all) {
    for (IoOp *next; op; op = next) {
        next = op->next;
        op->orphan |= all != 0;
        give_up(io, op, why, all);
    }
}
/* the same for what is in flight on d, whose use ends with the last if the
   descriptor is being closed */
static void end_on(Io *io, IoDesc *d, int why, int all) {
    int closing = d->closing || why == IO_CLOSED;
    d->closing = 2;   /* not to be let go of while its list is walked */
    end_each(io, d->ops, why, all);
    d->closing = closing;
    if (closing && !d->ops) let_go(io, d);
}

/* ---------------------------------------------------------------- submitting */
/* op, or the rest of it, is begun: over at once, or in flight */
static void start(Io *io, IoOp *op) {
    for (;;) {
        op->state = STARTS;
        int64_t r = 0;
        int s = own_data(op->kind) ? IO_TO_HELPER : io->backend->start(io, op);
        if (s == IO_BEGUN) { op->state = BEGUN; return; }
        if (s == IO_HERE && (op->how & IO_SLOW)) s = IO_TO_HELPER;
        if (s != IO_ENDED) {
            r = io_give_room(op);
            if (r == 0 && s == IO_TO_HELPER) {
                r = to_helper(io, op);
                if (r > 0) return;
            }
            if (r == 0) r = op->kind == IO_CALL ? op->call(op->data, op->room) : call_here(op);
            if (!io_moved(op, r)) continue;
        }
        over(io, op);
        return;
    }
}
void io_ended(Io *io, IoOp *op) { over(io, op); }
void io_finish(Io *io, IoOp *op, int64_t r) {
    if (op->io != io) { far(io, op, r); return; }
    /* a call that was cut short to give it up may say so as a signal does */
    if (op->why && (r == -ECANCELED || r == -EINTR)) given_up(op);
    else if (!io_moved(op, r)) {
        if (!op->why) { start(io, op); return; }
        given_up(op);
    }
    over(io, op);
}
int io_later(Io *io, IoOp *op, int64_t ns) {
    int64_t at = io_now(io) + ns;
    op->timer.what = RECORD;
    if (timer_set(&io->timers, &op->timer, at < op->deadline ? at : op->deadline) != 0) return -ENOMEM;
    op->again = 1;
    return 0;
}
/* what is known of an IO_CLOSE's descriptor ends in every context that has
   used it, and then it is closed (let_go) */
static void close_all(Io *io, IoOp *op) {
    IoHub *hub = io->hub;
    IoDesc *d = io_known(io, op->h);
    op->state = CLOSES;
    sys_lock_take(hub->lock);
    HubDesc *e = hub_desc(hub, op->h);
    if (!e) e = hub_desc_new(hub, op->h);
    if (!e || e->closing) {
        sys_lock_give(hub->lock);
        if (e) { op->why = IO_CLOSED; given_up(op); } else op->result = -ENOMEM;
        over(io, op);
        return;
    }
    e->closing = op;
    if (!e->uses) { close_now(io, e); return; }
    for (IoUse *u = e->uses; u; u = u->next)
        if (u->io != io) {
            u->sent = 1;
            send(u->io, &u->note, NOTE_DROP, io);
            if (hub->asks) hub->asks(hub->with, u->io);
        }
    sys_lock_give(hub->lock);
    if (d) end_on(io, d, IO_CLOSED, 0);
}
int io_submit(Io *io, IoOp *op) {
    int r = 0;
    room_back(op);
    if (op->io != io) {
        if (op->io->backend != io->backend) memset(op->own, 0, io->hub->op_size);
        op->io = io;
    }
    op->result = op->moved = 0;
    op->ended = IO_RAN;
    op->why = op->orphan = op->again = 0;
    op->begun = op->kind == IO_CONNECT && (op->how & IO_TRIED);
    op->wants = 0;
    op->desc = NULL;
    op->job = NULL;
    if (op->kind != IO_CLOSE && op->deadline != TIME_NEVER) {
        if (op->deadline <= io_now(io)) { op->why = IO_TIMED_OUT; given_up(op); return 1; }
        if (timer_room(&io->timers) != 0) { op->result = -ENOMEM; return 1; }
    }
    if (op->kind <= IO_CONNECT || op->kind == IO_SYNC || op->kind == IO_TRUNCATE || ((op->kind == IO_STAT || op->kind == IO_CALL) && op->h >= 0)) {
        op->desc = desc_of(io, op->h, &r);
        if (!op->desc) {
            op->result = r;
            if (r == -EBADF && op->h >= 0) op->ended = IO_CLOSED;
            return 1;
        }
        if (op->kind >= IO_RECV && op->kind <= IO_CONNECT) op->desc->what = 5;
    }
    enter(io, op);
    io->submitted = op;
    if (op->kind == IO_CLOSE) close_all(io, op); else start(io, op);
    if (!io->submitted) return 1;
    io->submitted = NULL;
    if (op->kind != IO_CLOSE && op->deadline != TIME_NEVER && !op->again) {
        op->timer.what = RECORD;
        timer_set(&io->timers, &op->timer, op->deadline);
    }
    return 0;
}
void io_flush(Io *io) { if (io->backend->flush) io->backend->flush(io); }

/* ---------------------------------------------------------------- waiting */
int64_t io_now(Io *io) { (void)io; return sys_clock_ns(); }

static void hear(Io *io) {
    for (IoNote *n = notes(io), *next; n; n = next) {
        next = n->next;
        switch (n->what) {
        case NOTE_JOB: {
            IoJob *job = (IoJob *)(void *)((char *)n - offsetof(IoJob, note));
            IoOp *op = job->op;
            int64_t r = job->result;
            op->job = NULL;
            free(job);
            io_finish(io, op, r);
            break;
        }
        case NOTE_OP: {
            IoOp *op = (IoOp *)(void *)((char *)n - offsetof(IoOp, note));
            if (op->kind == IO_CLOSE) { op->result = op->far; over(io, op); }
            else io_finish(io, op, op->far);
            break;
        }
        default: {
            IoUse *u = (IoUse *)(void *)((char *)n - offsetof(IoUse, note));
            u->heard = 1;
            if (u->gone) free(u); else end_on(io, u->desc, IO_CLOSED, 0);
        }
        }
    }
}
/* what the system has, or will have within ns: its ends and the others' */
static int look(Io *io, int64_t ns) {
    int signal;
    if (ns != 0) {
        __atomic_store_n(&io->rung, 0, __ATOMIC_SEQ_CST);
        __atomic_store_n(&io->asleep, 1, __ATOMIC_SEQ_CST);
        if (__atomic_load_n(&io->called, __ATOMIC_SEQ_CST) || __atomic_load_n(&io->inbox, __ATOMIC_SEQ_CST)) ns = 0;
        if (__atomic_load_n(&io->asked, __ATOMIC_SEQ_CST)) ns = 0;
    }
    signal = io->backend->wait(io, ns);
    __atomic_store_n(&io->asleep, 0, __ATOMIC_SEQ_CST);
    hear(io);
    return signal;
}
static void expire(Io *io, int64_t now) {
    Timer *t;
    while ((t = timer_take(&io->timers, now))) {
        if (t->what != RECORD) {
            t->what = DUE;
            t->next = NULL;
            *io->due_last = t;
            io->due_last = &t->next;
            continue;
        }
        IoOp *op = (IoOp *)(void *)((char *)t - offsetof(IoOp, timer));
        if (op->state == HELPED && op->why) leave_helper(io, op, op->orphan);   /* (told once more) */
        else if (op->deadline <= now) give_up(io, op, IO_TIMED_OUT, 0);
        else {
            op->again = 0;
            if (op->deadline != TIME_NEVER) timer_set(&io->timers, t, op->deadline);
            start(io, op);
        }
    }
}
/* a look that sleeps for as long as it takes, but for what the timers have to do */
static void looks_on(Io *io) {
    int64_t first = timer_first(&io->timers), ns = first == TIME_NEVER ? -1 : first - io_now(io);
    look(io, first != TIME_NEVER && ns < 0 ? 0 : ns);
    if (timer_first(&io->timers) != TIME_NEVER) expire(io, io_now(io));
}
int io_wait(Io *io, int64_t until) {
    for (int looked = 0, got = 0;; looked = 1) {
        if (io->over) got |= IO_OVER;
        if (io->due) got |= IO_DUE;
        if (__atomic_load_n(&io->called, __ATOMIC_SEQ_CST)) got |= IO_WOKEN;
        if (__atomic_load_n(&io->asked, __ATOMIC_SEQ_CST)) got |= IO_ASKED;
        if (looked && got) {
            if (got & IO_ASKED) io_unasked(io);
            /* an exchange, so that what the last to call wrote before it is seen */
            if (got & IO_WOKEN) __atomic_exchange_n(&io->called, 0, __ATOMIC_SEQ_CST);
            return got;
        }
        int64_t ns = 0;
        if (!got && until > 0) {
            int64_t first = timer_first(&io->timers);
            if (first > until) first = until;
            ns = -1;
            if (first != TIME_NEVER) {
                ns = first - io_now(io);
                if (ns < 0) ns = 0;
            }
        }
        if (look(io, ns)) got |= IO_SIGNAL;
        if (timer_first(&io->timers) != TIME_NEVER || until != TIME_NEVER) {
            int64_t now = until > 0 || timer_first(&io->timers) != TIME_NEVER ? io_now(io) : 0;
            expire(io, now);
            if (now >= until) got |= IO_ELAPSED;
        }
    }
}

int64_t io_look_for(Io *io) {
    io->others = 1;
    (void)io->backend->wait(io, 0);
    hear(io);
    if (timer_first(&io->timers) != TIME_NEVER) expire(io, io_now(io));
    (void)io->backend->wait(io, 0);   /* (which is given what those two begin again or give up) */
    io->others = 0;
    return timer_first(&io->timers);
}
int io_comes(const Io *io) {
    int r = io->backend->comes ? io->backend->comes(io) : 0;
    return __atomic_load_n(&io->inbox, __ATOMIC_SEQ_CST) ? r | IO_OVER : r;
}
void io_alerted(Io *io) { if (io->backend->alert) io->backend->alert(io); }

int io_timer_set(Io *io, Timer *t, int64_t at) {
    if (t->what == DUE) io_timer_clear(io, t);
    t->what = 0;
    return timer_set(&io->timers, t, at);
}
void io_timer_clear(Io *io, Timer *t) {
    if (t->what != DUE) { timer_clear(&io->timers, t); return; }
    Timer **at = &io->due;
    while (*at != t) at = &(*at)->next;
    *at = t->next;
    if (io->due_last == &t->next) io->due_last = at;
    t->what = 0;
}
Timer *io_due(Io *io) {
    Timer *t = io->due;
    if (t) io_timer_clear(io, t);
    return t;
}

/* ---------------------------------------------------------------- for a caller that waits in place */
/* what the hub knows of h, under its lock */
static HubDesc *known_to_hub(IoHub *hub, int h) {
    sys_lock_take(hub->lock);
    return hub_desc(hub, h);
}
int io_gone(const IoOp *op) {
    IoHub *hub = op->io->hub;
    if (__atomic_load_n(&hub->closed_ever, __ATOMIC_SEQ_CST) == op->closed) return 0;
    HubDesc *e = known_to_hub(hub, op->h);
    int gone = !e || e->closing || e->id != op->of;
    sys_lock_give(hub->lock);
    return gone;
}
int io_close_now(Io *io, int h, int with, int64_t *result) {
    HubDesc *e = known_to_hub(io->hub, h);
    sys_lock_give(io->hub->lock);
    if (!e) return 0;
    IoOp *op = io_op(io, IO_CLOSE, 0);
    *result = -ENOMEM;
    if (!op) return 1;
    op->h = h;
    op->flags = with + 1;
    if (!io_submit(io, op)) {
        int called = 0;
        io->submitted = op;   /* (so its end is seen there and not on the list, which another may take meanwhile: io_look_for) */
        while (op->state != HELD) {
            looks_on(io);
            if (op->state == HELD || !io->hub->waits) continue;
            called |= __atomic_exchange_n(&io->called, 0, __ATOMIC_SEQ_CST);   /* (or it would not sleep again) */
            io->hub->waits(io->hub->with, io);
        }
        if (called) __atomic_store_n(&io->called, 1, __ATOMIC_SEQ_CST);
    }
    *result = op->result;
    io_op_free(op);
    return 1;
}
int io_waits(Io *io, int h) {
    HubDesc *e = known_to_hub(io->hub, h);
    int ours = e && e->nonblocking;
    sys_lock_give(io->hub->lock);
    if (ours) return 1;
    int r = sys_net_nonblocking(h, -1);
    return r < 0 ? r : !r;
}
int io_own_mode(Io *io, int h) {
    int why;
    IoDesc *d = desc_of(io, h, &why);
    return d ? io_nonblocking(io, d) : why;
}
int io_mode(Io *io, int h, int on) {
    HubDesc *e = known_to_hub(io->hub, h);
    int ours = e && e->nonblocking, r = 0;
    if (ours && on > 0) e->nonblocking = 0;   /* the program's from here on */
    if (!ours) r = sys_net_nonblocking(h, on);
    sys_lock_give(io->hub->lock);
    return r;
}

/* ---------------------------------------------------------------- in place
   The backend every system has: io_submit makes the call and waits as the
   call does, until the deadline or the user's interrupt, and io_wait has
   timers, wakes and helpers to wait for. One operation is under way at a time,
   so what one waits for no other can bring. */
typedef struct { SysBell *bell; } Place;

static int place_open(Io *io) {
    Place *p = io->own;
    p->bell = sys_bell_new();
    return p->bell ? 0 : -ENOMEM;
}
static void place_close(Io *io) { sys_bell_free(((Place *)io->own)->bell); }
static void place_wake(Io *io, Io *from) { (void)from; sys_bell_ring(((Place *)io->own)->bell); }
static int place_wait(Io *io, int64_t ns) {
    if (ns == 0) return 0;
    int r = sys_bell_wait(((Place *)io->own)->bell, ns);
    /* no bell, so no thread to ring it: only a signal's handler may have
       called, which a short sleep finds */
    if (r == -ENOSYS) sys_time_sleep(ns < 0 || ns > 10000000 ? 10000 : (ns + 999) / 1000);
    return r == -EINTR;
}
/* until one of the events is so: what is so, 0 where the deadline came
   first, or -errno */
static int wait_here(Io *io, IoOp *op, int events) {
    int64_t us = -1;
    if (op->deadline != TIME_NEVER) {
        int64_t left = op->deadline - io_now(io);
        us = left <= 0 ? 0 : (left + 999) / 1000;
    }
    if (io_what(op->desc) == 5) return sys_net_wait(op->h, events, us, io->interrupt);
    int seen = events, n = sys_poll(&op->h, &seen, 1, us, io->interrupt);
    return n < 0 ? -errno : n == 0 ? 0 : seen ? seen : NET_EV_ERR;
}
static int late(IoOp *op) {
    op->why = IO_TIMED_OUT;
    given_up(op);
    return IO_ENDED;
}
static int place_start(Io *io, IoOp *op) {
    int r, stream;
    switch (op->kind) {
    case IO_RECV: case IO_SEND: case IO_RECVFROM: case IO_SENDTO: case IO_RECVMSG: case IO_SENDMSG:
    case IO_ACCEPT: case IO_CONNECT:
        if (op->kind == IO_ACCEPT || op->kind == IO_CONNECT || !sys_net_dontwait()) {
            r = io_nonblocking(io, op->desc);
            if (r < 0) { op->result = r; return IO_ENDED; }
        }
        for (int first = 1;; first = 0) {
            if (!(first && (op->how & IO_TRIED)) && io_try(op)) return IO_ENDED;
            if (op->kind == IO_CONNECT && !op->begun) {   /* a full queue of the Unix domain, which says nothing */
                if (op->deadline <= io_now(io)) return late(op);
                sys_time_sleep(1000);
                continue;
            }
            r = wait_here(io, op, op->kind == IO_CONNECT || op->kind == IO_SEND || op->kind == IO_SENDTO ||
                                  op->kind == IO_SENDMSG ? NET_EV_WRITE : NET_EV_READ);
            if (r == 0) return late(op);
            if (r < 0) { op->result = r; return IO_ENDED; }
        }
    case IO_POLL:
        r = wait_here(io, op, op->events);
        if (r == 0) return late(op);
        op->result = r;
        return IO_ENDED;
    case IO_READ:
        r = io_what(op->desc);
        if (r < 0) { op->result = -errno; return IO_ENDED; }
        stream = r != 0 && r != 1;
        if (!stream) return IO_HERE;
        if (io_give_room(op) != 0) { op->result = -ENOMEM; return IO_ENDED; }
        do {
            if (op->deadline != TIME_NEVER) {
                r = wait_here(io, op, NET_EV_READ);
                if (r == 0) return late(op);
                if (r < 0) { op->result = r; return IO_ENDED; }
            }
        } while (!io_moved(op, or_error(sys_read_fd(op->h, io_at(op), io_left(op), io->interrupt))));
        return IO_ENDED;
    case IO_CHILD:
        for (;;) {
            r = sys_child_ended(op->h, op->deadline == TIME_NEVER && !io->interrupt);
            if (r != 0) { op->result = r < 0 ? -errno : 0; return IO_ENDED; }
            if (op->deadline <= io_now(io)) return late(op);
            if (io->interrupt && (__atomic_load_n(io->interrupt, __ATOMIC_SEQ_CST) & 1)) { op->result = -EINTR; return IO_ENDED; }
            sys_time_sleep(2000);
        }
    default: return IO_HERE;
    }
}
static void place_cancel(Io *io, IoOp *op) { io_finish(io, op, -ECANCELED); }
static const IoBackend place = {
    "place", sizeof(Place), 0, place_open, place_close, place_close, place_start, place_cancel, place_wait, place_wake,
    NULL, NULL, NULL, NULL, NULL, 0
};

/* ---------------------------------------------------------------- hubs and contexts */
const char *io_name(int i) {
    int n = 0;
    while (io_backends[n]) n++;
    return i < n ? io_backends[i]->name : i == 0 ? place.name : NULL;
}
IoHub *io_hub_new(const IoHubOptions *options) {
    const char *name = options ? options->backend : NULL;
    int most = options && options->helpers ? options->helpers : IO_HELPERS, longs = options && options->longs ? options->longs : IO_LONGS;
    if (name && strcmp(name, place.name) != 0) {
        const IoBackend *const *b = io_backends;
        while (*b && strcmp((*b)->name, name) != 0) b++;
        if (!*b) { errno = EINVAL; return NULL; }
    }
    if (most < 0) most = longs = 0;
    IoHub *hub = calloc(1, sizeof *hub);
    if (!hub) return NULL;
    for (const IoBackend *const *b = io_backends; *b; b++)
        if ((!name || strcmp((*b)->name, name) == 0) && (*b)->op_size > hub->op_size) hub->op_size = (*b)->op_size;
    hub->op_size = (hub->op_size + 15) & ~(size_t)15;
    hub->backend = name;
    if (options) { hub->asks = options->asks; hub->waits = options->waits; hub->with = options->with; }
    hub->most[BRIEF] = most;
    hub->most[LONG] = longs;
    for (int s = 0; s < SORTS; s++) hub->queue_last[s] = &hub->queue[s];
    hub->lock = sys_lock_new();
    hub->work = sys_cond_new();
    hub->closed = sys_cond_new();
    hub->helpers = calloc((size_t)most + (size_t)longs + 1, sizeof *hub->helpers);
    if (hub->lock && hub->work && hub->closed && hub->helpers) return hub;
    sys_lock_free(hub->lock);
    sys_cond_free(hub->work);
    sys_cond_free(hub->closed);
    free(hub->helpers);
    free(hub);
    errno = ENOMEM;
    return NULL;
}
void io_hub_free(IoHub *hub) {
    if (!hub) return;
    sys_lock_take(hub->lock);
    hub->ending = 1;
    sys_cond_signal(hub->work, 1);
    sys_lock_give(hub->lock);
    for (int i = 0; i < hub->nhelpers; i++) sys_thread_join(hub->helpers[i]);
    free(hub->helpers);
    free(hub->descs);
    sys_cond_free(hub->work);
    sys_cond_free(hub->closed);
    sys_lock_free(hub->lock);
    free(hub);
}

int io_hub_busy(IoHub *hub) {
    sys_lock_take(hub->lock);
    int busy = hub->queue[BRIEF] || hub->queue[LONG] || hub->idle < hub->nhelpers;
    sys_lock_give(hub->lock);
    return busy;
}

/* the first backend, of the hub's name if it has one, that the system lets
   the context have: 0, or -errno of the last one asked */
static int open_backend(Io *io) {
    int r = -EINVAL;
    for (const IoBackend *const *b = io_backends;; b++) {
        io->backend = *b ? *b : &place;
        if (!io->hub->backend || strcmp(io->hub->backend, io->backend->name) == 0) {
            io->own = calloc(1, io->backend->io_size ? io->backend->io_size : 1);
            r = io->own ? io->backend->open(io) : -ENOMEM;
            if (r == 0) return 0;
            free(io->own);
            io->own = NULL;
        }
        if (!*b) return r;
    }
}
Io *io_new(IoHub *hub, const volatile int *interrupt) {
    Io *io = calloc(1, sizeof *io);
    if (!io) return NULL;
    io->hub = hub;
    io->interrupt = interrupt;
    io->over_last = &io->over;
    io->due_last = &io->due;
    int r = open_backend(io);
    if (r != 0) { free(io); errno = -r; return NULL; }
    sys_lock_take(hub->lock);
    io->link = &hub->contexts;
    io->next = hub->contexts;
    if (io->next) io->next->link = &io->next;
    hub->contexts = io;
    sys_lock_give(hub->lock);
    return io;
}
const char *io_backend(const Io *io) { return io->backend->name; }
int io_fetches(const Io *io) { return io->backend->fetches; }
void io_belongs(Io *io, void *owner) { io->owner = owner; }
void *io_owner(const Io *io) { return io->owner; }

static void forget_context(Io *io) {
    *io->link = io->next;
    if (io->next) io->next->link = io->link;
}
static void free_context(Io *io) {
    while (io->kept) free(kept_op(io));
    timer_heap_free(&io->timers);
    free(io->descs);
    free(io->own);
    free(io);
}
/* the same for all that is in flight, for which nobody waits */
static void end_all(Io *io, int all) {
    for (uint32_t i = 0; i < io->desc_size; i++)
        for (IoDesc *d = io->descs[i], *next; d; d = next) { next = d->next; end_on(io, d, IO_CANCELLED, all); }
    end_each(io, io->loose, IO_CANCELLED, all);
}
#define TOLD_NS INT64_C(100000000)   /* how long a call that was told to end is waited for */
void io_free(Io *io) {
    if (!io) return;
    while (io->over) nobody(io_take(io));
    end_all(io, LEAVES);
    /* a call that was told to end does so at once, or never: the first is waited
       for, so that nothing is made for nobody once this is over */
    for (int64_t until = io_now(io) + TOLD_NS; io->in_flight; ) {
        looks_on(io);
        if (io_now(io) >= until) end_all(io, LEAVES_ALL);
    }
    for (uint32_t i = 0; i < io->desc_size; i++) while (io->descs[i]) let_go(io, io->descs[i]);
    sys_lock_take(io->hub->lock);
    forget_context(io);
    sys_lock_give(io->hub->lock);
    /* nobody has anything for it any more, but who sent it the last may not
       have rung yet */
    while (__atomic_load_n(&io->ringing, __ATOMIC_SEQ_CST)) sys_time_sleep(20);
    hear(io);
    io->backend->close(io);
    free_context(io);
}

/* ---------------------------------------------------------------- fork */
void io_fork_begin(IoHub *hub) { sys_lock_take(hub->lock); }
void io_fork_parent(IoHub *hub) { sys_lock_give(hub->lock); }
/* a list of records, in the child, where none of them is in flight */
static void free_records(Io *io, IoOp *op) {
    for (IoOp *next; op; op = next) {
        next = op->next;
        timer_clear(&io->timers, &op->timer);
        free(op->job);   /* no helper is at it here */
        op->result = -ECANCELED;
        nobody(op);
    }
}
int io_fork_child(IoHub *hub, Io *mine) {
    int r = 0;
    for (int s = 0; s < SORTS; s++) {
        for (IoJob *job = hub->queue[s], *next; job; job = next) {
            next = job->next;
            if (job->op) job->op->job = NULL;
            free(job);
        }
        hub->queue[s] = NULL;
        hub->queue_last[s] = &hub->queue[s];
        hub->queued[s] = hub->running[s] = 0;
    }
    hub->idle = hub->nhelpers = 0;
    hub->work = sys_cond_new();   /* the old ones have waiters that are not here */
    hub->closed = sys_cond_new();
    for (Io *io = hub->contexts, *next; io; io = next) {
        next = io->next;
        for (IoNote *n = notes(io), *after; n; n = after) {
            IoUse *u = n->what == NOTE_DROP ? (IoUse *)(void *)((char *)n - offsetof(IoUse, note)) : NULL;
            after = n->next;
            if (u && u->gone) free(u);
        }
        for (uint32_t i = 0; i < io->desc_size; i++) {
            for (IoDesc *d = io->descs[i], *after; d; d = after) {
                after = d->next;
                free_records(io, d->ops);
                free(d->use);
                free(d);
            }
            io->descs[i] = NULL;
        }
        free_records(io, io->loose);
        while (io->over) nobody(io_take(io));
        io->loose = NULL;
        io->ndescs = 0;
        io->in_flight = 0;
        io->called = io->asked = io->rung = io->asleep = io->ringing = 0;
        io->backend->forked(io);
        if (io != mine) { forget_context(io); free_context(io); }
    }
    for (uint32_t i = 0; i < hub->desc_size; i++) {
        for (HubDesc *e = hub->descs[i], *next; e; e = next) { next = e->next; free(e); }
        hub->descs[i] = NULL;
    }
    hub->ndescs = 0;
    if (!hub->work || !hub->closed) r = -ENOMEM;
    sys_lock_give(hub->lock);
    if (mine && r == 0) {
        free(mine->own);
        mine->own = NULL;
        r = open_backend(mine);
    }
    return r;
}
