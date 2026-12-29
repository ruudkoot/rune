/* Operations that wait: reads, writes, sockets, files, children, and calls
   that block, asked for and answered later, so that the thread that asks
   does something else meanwhile. docs/runtime.md, Operations that wait, says
   what each call here is on each system.

   An operation is a record (IoOp), which says what is asked and owns the
   buffer the system reads or writes. io_submit gives the record to the
   interface, and from then on it is the interface's, buffer and all, until
   the operation is over: at once, which io_submit says, or later, when
   io_take gives the record back, once for each time it was submitted.
   io_wait is where a thread with nothing else to do sleeps: until an
   operation is over, a timer is due, another thread wakes it, or a time.

   A context (Io) has one owner, the thread that made it, and only the owner
   calls the functions here with it, io_wake apart, which any thread may call
   and a signal's handler. The contexts of a process share an IoHub: the
   helper threads, on which what the system has no other way for blocks, and
   the list of who uses which descriptor, by which io_submit of an IO_CLOSE
   ends what other contexts have in flight on it.

   What went wrong is in the record's result. C's errno is not kept: any call
   here but io_wake may change it, whether it fails or not, so a caller that
   still needs it puts it by first.

   (Not io.h, which is a header of Windows' C library, and would be found in
   its place.) */
#ifndef RUNE_IO_OPS_H
#define RUNE_IO_OPS_H

#include "sys/sys.h"
#include "timer.h"

#include <stddef.h>
#include <stdint.h>

typedef struct Io Io;
typedef struct IoHub IoHub;
typedef struct IoOp IoOp;

/* ---- what is asked: op->kind, given to io_op */
enum {
    /* a descriptor (h): n bytes to or from data. At `offset` in the file,
       or where the descriptor stands if it is negative. 0 bytes read: the
       end */
    IO_READ, IO_WRITE,
    /* a descriptor or a socket (h): until one of `events` (NET_EV_READ,
       NET_EV_WRITE, NET_EV_PRI) is so; the result is what is so, NET_EV_HUP
       and NET_EV_ERR too. What has no operation here waits by it and then
       calls without waiting */
    IO_POLL,
    /* a socket (h), `flags` as sys_net_recv's and sys_net_send's, but that
       NET_MSG_DONTWAIT and NET_MSG_WAITALL are not looked at (IO_ALL) */
    IO_RECV, IO_SEND,
    IO_RECVFROM, IO_SENDTO,      /* the peer's address in addr, alen bytes */
    IO_RECVMSG, IO_SENDMSG,      /* meta, mlen bytes: sys_net_recvmsg's and sys_net_sendmsg's */
    IO_ACCEPT,                   /* the result is the new socket (flags: 1, not to wait), its peer in addr */
    IO_CONNECT,                  /* to the address in addr */
    /* a descriptor or a socket (h), closed once nothing is in flight on it
       in any context of the hub: what was ends as IO_CLOSED, in each context
       as it hears of it in io_wait. It cannot be cancelled, and has no
       deadline */
    IO_CLOSE,
    /* files. Of those that name a path a primitive asks for IO_OPEN alone, by decision (docs/runtime.md, Calls on a path) */
    IO_SYNC,                     /* h */
    IO_TRUNCATE,                 /* h, to n bytes */
    IO_STAT,                     /* h, or the path in data where h is negative (`flags`: 1 follows a link). sys_stat_of's
                                    11 numbers take the path's place in data, whose room is IO_STAT_ROOM at least */
    IO_OPEN,                     /* the path in data; `flags` and `mode` are sys_openf's; the result is the descriptor. It waits as
                                    that does, for who has the other end of a pipe, and so it is always a helper's, as an IO_CALL
                                    of IO_LONG and IO_CUT is */
    IO_UNLINK, IO_RMDIR,         /* the path in data */
    IO_MKDIR,
    IO_RENAME, IO_LINK, IO_SYMLINK,   /* two paths in data, one after the other, each with its zero */
    /* a child of the process (h), which has ended, or ended before: the
       result is 0, and sys_waitpid does not wait for it. Not one that has
       stopped */
    IO_CHILD,
    /* call(data, room) on a helper thread, whose result is the result. It
       touches nothing of the VM's: what it reads and what it gives are in
       data. With an h, where it is about a descriptor, which is then closed
       only once it is over */
    IO_CALL,
    IO_KINDS
};

enum { IO_STAT_ROOM = 11 * 8 };

/* ---- how it is asked: op->how */
enum {
    IO_ALL = 1,          /* READ, WRITE, RECV, SEND: over when all n bytes have gone, not when some have */
    IO_TRIED = 2,        /* the caller has just tried and it would have waited: do not try first. Of a CONNECT: the
                            connection is under way */
    IO_LAZY = 4,         /* READ, RECV: no buffer until there is something to put in it. data is NULL until the
                            operation is over, and then holds the bytes, if any came, until the record is submitted
                            again or freed: a connection that says nothing holds a record and no buffer */
    IO_REPEATS = 8,      /* the record will be submitted again as it is, to this context: the backend may stay ready
                            for that. With IO_LAZY, on a stream, it may receive meanwhile, and what came is then
                            for the READs and RECVs of this context alone: no other, no POLL, no NET_MSG_PEEK and
                            no call past the interface finds it */
    IO_SLOW = 16,        /* a file's or a path's: it may take long, so a helper's, where the thread itself would do it */
    IO_MAY_LEAVE = 32,   /* CALL: nobody needs to know how it ends. Cancelled, or past its deadline, it is over at
                            once, though the helper is still in it; data stays with the helper and is NULL here */
    IO_REST = 64,        /* the caller's own note, which nothing here reads: this is what was left of something
                            larger, some of which had gone before */
    IO_GROUP = 128,      /* the same: it is never submitted, and stands for several that are (runtime/fiber.c) */
    IO_OR_READY = 256,   /* with IO_LAZY, and not IO_ALL: where the system has no buffer of its own to put the bytes in,
                            it may also be over once there is something to take, as an IO_POLL is (io_only_ready), and its
                            caller, who has a place for the bytes, takes them. So nobody makes a buffer.
                            Without IO_LAZY: what is read is not what the caller takes (fiber_fetch), and it asks
                            io_gone before it does, as after a wait */
    IO_CUT = 512,        /* CALL: it can be ended while it is made, and answers -EINTR then (io_cut). It is over once that is so,
                            or with its own result where that came first, but where the system has no way to end it:
                            then it is as IO_MAY_LEAVE */
    IO_LONG = 1024       /* CALL: it may wait for what another call is to do, so it is none of the few that are made at once
                            (IoHubOptions) */
};

/* ---- how it ended: op->ended. The result says the same: -ETIMEDOUT,
   -ECANCELED, -EBADF for the last three, though a system says -ETIMEDOUT of
   its own of a connection, for one */
enum {
    IO_RAN,              /* the system's own answer, a failure or not; also where a cancel came too late */
    IO_TIMED_OUT,        /* its deadline came first */
    IO_CANCELLED,        /* io_cancel or io_abandon came first */
    IO_CLOSED            /* its descriptor was closed by an IO_CLOSE, or is being */
};

struct IoOp {
    /* what is asked: the caller's, set before io_submit. io_op has set the
       kind, data and room, an h and an offset of -1, no deadline and zeros */
    int kind;
    int how;
    int h;               /* the descriptor, the socket or the child */
    int flags, mode;
    int events;
    int64_t offset;
    int64_t n;           /* how many bytes; io_op makes it room */
    int64_t deadline;    /* on io_now's clock; TIME_NEVER: none. One that has passed ends the operation untried */
    char *data;          /* io_op's room bytes. A caller may put memory of its own here instead (room 0), which stays
                            where it is until the operation is over */
    int64_t room;
    char *addr;          /* NET_ADDR_MAX bytes, for the kinds that have an address, in the form of sys_net_connect's */
    int alen;
    char *meta;          /* the caller's, for RECVMSG and SENDMSG; it stays as data does */
    int mroom, mlen;
    int64_t (*call)(void *data, int64_t room);
    /* what gives back a result that nobody took: of an accepted socket and
       an opened file io.c knows, of a call's this, where the call has
       succeeded and its record was abandoned. On any thread */
    void (*drop)(int64_t result, void *data, int64_t room);
    uint64_t who;        /* the caller's: the fiber that waits, say */
    size_t pin;          /* the caller's: what keeps data where it is, in the heap (vm_hold); 0 for none */
    IoOp *behind;        /* the caller's: what is to be submitted after this one (runtime/files.c) */

    /* what became of it: from when it is over */
    int64_t result;      /* what the system's call gives, or -errno */
    int64_t moved;       /* the bytes that went, also where result is a failure: nothing that arrived is lost */
    int ended;
    uint64_t of, closed; /* io_gone's, of what is only ready: which descriptor it was, and how many had been closed */

    /* io.c's own (io_backend.h says which are a backend's to read) */
    int state, why, orphan;
    int begun, again;    /* a connection that is under way; started again when its timer comes */
    int wants;           /* the events it waits for */
    Io *io;
    struct IoDesc *desc;
    struct IoJob *job;
    IoOp *next, **link;  /* the others in flight on its descriptor */
    IoOp *after;         /* the others that are over */
    struct IoNote { struct IoNote *next; int what; } note;
    int64_t far;
    char *own_data;
    Timer timer;
    void *own;           /* the backend's bytes */
};

/* ---- the hub: what the contexts of a process share */
typedef struct {
    const char *backend;   /* its name, which stays where it is; NULL: the first that this system lets a context have */
    int helpers;           /* the most calls that helper threads make at once, but for those of IO_LONG; 0: IO_HELPERS; negative: none,
                              and all of them are made in place */
    /* called, where it is there, with a context whose owner is to look at it
       soon (io_wait), though it may be asleep or not: another closes a
       descriptor that it uses, and waits until it has let go of that. In the
       thread that closes */
    void (*asks)(void *with, Io *io);
    void *with;
    /* called, where it is there, by io_close_now each time that it has looked
       and has to wait on, with its own context, which is at rest: an owner that is
       to let go of the descriptor may be away for long (io_look_for) */
    void (*waits)(void *with, Io *io);
    int longs;             /* the most of IO_LONG at once, beside those; 0: IO_LONGS. What comes past that waits in line for the end of
                              one, though it be the one that they wait for */
} IoHubOptions;
enum { IO_HELPERS = 16, IO_LONGS = 256 };

/* the name of the ith backend that this system has, NULL past the last: the
   order in which a context without a name tries them */
const char *io_name(int i);

/* NULL where there is no memory, or no backend of that name */
IoHub *io_hub_new(const IoHubOptions *options);
/* the hub, whose contexts are freed: waits for the calls its helpers are in,
   which a process that ends does not */
void io_hub_free(IoHub *hub);
/* whether a helper is in a call, or has one to make, whose end io_hub_free
   would wait for */
int io_hub_busy(IoHub *hub);

/* ---- a context, whose owner is the thread that calls */
/* interrupt: where the caller catches the user's interrupt (sys_poll), for
   operations that block in place, or NULL. NULL, with errno, where there is
   no memory, or no backend can be had */
Io *io_new(IoHub *hub, const volatile int *interrupt);
/* cancels what is in flight, waits for what cannot be, and is gone. A call
   of a helper is left to it, one of IO_CUT where it does not end within a
   tenth of a second. Records the caller holds are to be freed first */
void io_free(Io *io);
/* which backend: "uring", "epoll", "place" */
const char *io_backend(const Io *io);
/* whether an IO_READ of a file at an offset leaves the thread free while the
   disk is waited for, with no thread of the process's own in between */
int io_fetches(const Io *io);
/* what the caller knows it by, for whoever is told of it (IoHubOptions,
   IoOp.io): NULL until it is said, before it is given anything to do */
void io_belongs(Io *io, void *owner);
void *io_owner(const Io *io);
/* the clock of deadlines, in nanoseconds: sys_clock_ns's */
int64_t io_now(Io *io);

/* ---- records */
/* a record of the kind, with room bytes of buffer; NULL: no memory */
IoOp *io_op(Io *io, int kind, int64_t room);
/* one the caller holds: never submitted, or over and taken. By whichever
   thread holds it, while the context it was submitted to last is there */
void io_op_free(IoOp *op);
/* the same by io's owner, who will soon ask for another: io keeps a few for
   it, and what they had beside them is given back */
void io_op_keep(Io *io, IoOp *op);
/* whether op, which is over and has not failed, only says that its descriptor
   is ready: an IO_POLL's, or an IO_OR_READY's. Nothing was taken from it */
static inline int io_only_ready(const IoOp *op) { return op->result > 0 && op->moved == 0 && op->ended == IO_RAN; }
/* for such a one, before the caller goes to the descriptor: whether that was
   closed since, by an IO_CLOSE, so that its number is nobody's or another's by
   now */
int io_gone(const IoOp *op);

/* 1: over already, and the caller's again: io_take will not give it. 0: in
   flight, the interface's until io_take gives it. A record that is over may
   be submitted again, to any context of the hub */
int io_submit(Io *io, IoOp *op);
/* what was submitted since the last io_wait reaches the system now, where a
   backend gathers it: for a thread that will run on for long */
void io_flush(Io *io);
/* asks for the operation's end. It still ends once, through io_take: as
   IO_CANCELLED, or as it would have, where that came first. Nothing where it
   is over already, taken or not */
void io_cancel(Io *io, IoOp *op);
/* the caller wants no more of it: io_cancel, but io_take will never give it.
   The record and its buffer stay until the system lets go of them and are
   freed then, what it brought with them. For a record that is in flight, or
   over and not taken */
void io_abandon(Io *io, IoOp *op);
/* closes h as an IO_CLOSE does and waits, which is a bounded time, until that
   is done: 1, and *result the system's answer or -errno. 0, with nothing
   done, where no context has used h, so that the caller closes it itself.
   with: -1, or the descriptor that h is a copy of from then on (dup2), so
   that nobody is given h in between */
int io_close_now(Io *io, int h, int with, int64_t *result);
/* whether an operation of h waits, as the program has set its mode: 1, 0
   where the program asked it not to, or -errno. The interface may have made
   a socket non-blocking for its own use, which says nothing of the program;
   io_mode is told where the program sets the mode itself, and answers what
   it was for the program (sys_net_nonblocking) */
int io_waits(Io *io, int h);
int io_mode(Io *io, int h, int on);
/* makes a socket non-blocking for the interface's own use, before a call of
   the system's that has no other way to be told not to wait: 0 or -errno */
int io_own_mode(Io *io, int h);
/* for a call of IO_CUT, on the helper's thread: its word, which is not 0 once
   the call is to end. It is asked before each call of the system's that may
   wait, and after each that a signal ended, which is made again where the word
   is 0: that signal was not for this one. NULL where the call is made in place,
   and nobody can end it */
const volatile int *io_cut(void);
/* the records in flight, those over and not taken left out */
int64_t io_in_flight(const Io *io);

/* ---- waiting */
enum {
    IO_OVER = 1,         /* io_take has something */
    IO_DUE = 2,          /* io_due has something */
    IO_WOKEN = 4,        /* io_wake was called since io_wait last said so */
    IO_ELAPSED = 8,      /* `until` has come */
    IO_ASKED = 32,       /* io_ask was called since io_wait last said so */
    IO_SIGNAL = 16       /* a signal ended the wait: look at what its handler left. Not in place without threads,
                            where only an io_wake of the handler's ends it */
};
/* looks at what the system has, and sleeps until there is at least one of
   these to say, which it returns; never 0. until: on io_now's clock, 0 only
   to look, TIME_NEVER without end */
int io_wait(Io *io, int64_t until);
/* A context whose owner is away, and will not call anything here for longer
   than the others can wait (docs/runtime.md, The watchdog).
   io_look_for: another thread looks in its place, as by io_wait(io, 0). It
   says when the first timer is due, or TIME_NEVER, and what it found is io_take's
   and io_due's to give, which this thread may call then as it may io_cancel
   and io_timer_clear. The owner is kept from the context meanwhile, and calls nothing here.
   io_comes: any thread, at any time: whether that is of use, IO_OVER, or may
   be; and IO_WOKEN where the owner's own thread is to call io_alerted for
   there to be more, be it in a signal's handler. */
int64_t io_look_for(Io *io);
int io_comes(const Io *io);
void io_alerted(Io *io);
/* what io_take and io_due have, without a look at the system: IO_OVER, IO_DUE */
int io_has(const Io *io);
/* a record that is over, in the order they ended, or NULL */
IoOp *io_take(Io *io);
/* any thread, or a signal's handler, but not once io_free has begun: the
   owner's io_wait returns, the one it is in or the next. from: the context
   the calling thread owns, or NULL, which it is for a signal's handler */
void io_wake(Io *io, Io *from);
/* the same for something of its owner's that is no matter of what it waits for:
   it sleeps again after it. A word of its own, so that nothing that is sent
   meanwhile is taken for this; io_unasked, the owner's, takes it back */
void io_ask(Io *io, Io *from);
void io_unasked(Io *io);

/* ---- timers of the caller's, in the heap of the deadlines */
/* sets it, or moves it: 0, or -1 for want of memory */
int io_timer_set(Io *io, Timer *t, int64_t at);
/* takes it back, due or not, if io_due has not given it */
void io_timer_clear(Io *io, Timer *t);
/* a timer whose time had come at the last io_wait, the earliest first, or NULL */
Timer *io_due(Io *io);

/* ---- fork. The child has the calling thread alone, so nothing that was in
   flight is in flight there, no helper runs, and what the contexts hold of
   the system is the parent's. The child goes through the lists of every
   context, which its owner changes without a lock: so who forks has the
   other owners stopped, outside the functions here, from io_fork_begin until
   the fork is made */
void io_fork_begin(IoHub *hub);
/* the parent, or a fork that failed */
void io_fork_parent(IoHub *hub);
/* the child: every context is given up without a word to the system, and
   mine (or NULL) begins again, empty: its records in flight and over are
   gone, its timers stay. 0, or -errno where it cannot begin */
int io_fork_child(IoHub *hub, Io *mine);

#endif
