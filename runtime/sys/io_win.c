/* Operations that wait (io_backend.h) on Windows of 64 bits, by a completion
   port. A context has one, and everything it waits for comes there as a
   packet: an operation that is over, its earliest timer, a wake. How an
   operation gets there differs, since Windows ties a socket or a file to one
   port for good and has some that no port can be told of:

   - A receive into a buffer (IO_RECV) on a socket that is tied to this port
     is overlapped: the system fills the buffer and posts.
   - All else that waits on a socket -- on one tied to another context's port
     too, a listener that several of them share -- is made by a call that
     does not wait, and where it would, AFD, the driver under Winsock, is
     asked to say when the socket is ready (`ask`), and the call is made
     again. That is no loss to an accept or a connection, which bring no
     bytes, and what a send needs: one that is overlapped and given up says
     that nothing went, and all of it goes.
   - A file is read by a second handle of this context's, which is overlapped
     and tied to its port, while the descriptor stays what it was for every
     other call; its position is taken from there. The first reads of a
     descriptor are made in place, and so are its writes.
   - A pipe whose end is overlapped (sys_pipe_kept) says that it is over by an
     event, and a packet waits for the event: so it may be any context's.
   - A pipe whose end is not, as one that was inherited is, and a console
     block who asks: a thread of the system's pool, which posts when it is
     through and is called off by CancelSynchronousIo. There is one at a time
     for each end, since whoever else asks that handle anything waits for it, and
     cannot be called off then: another context tries again every 10 ms. One
     that is read and written is looked into as often, and no thread waits in
     a read of it (sys_win.c, End).
   - A child is waited for by the system's pool.
   - What waits for a pipe or a console to be ready looks every 10 ms, as
     sys_poll does.

   The timeout of a port's wait is rounded up to the system's tick, 15.6 ms.
   So a time is a timer of high resolution, for which a packet waits. */
#include "io_backend.h"

#if defined(_WIN64)
#include "sys_win.h"

#include <io.h>
#include <winternl.h>
#include <stdlib.h>
#include <string.h>

/* ---- what Windows has and its headers do not */
typedef LONG (NTAPI *PacketNew)(HANDLE *, ACCESS_MASK, void *);
typedef LONG (NTAPI *PacketWaits)(HANDLE packet, HANDLE port, HANDLE object, void *key, void *overlapped, LONG status, ULONG_PTR bytes,
                                  BOOLEAN *already);
typedef LONG (NTAPI *PacketStops)(HANDLE packet, BOOLEAN also_if_posted);
typedef LONG (NTAPI *Control)(HANDLE, HANDLE, void *, void *, IO_STATUS_BLOCK *, ULONG, void *, ULONG, void *, ULONG);
typedef LONG (NTAPI *Create)(HANDLE *, ACCESS_MASK, OBJECT_ATTRIBUTES *, IO_STATUS_BLOCK *, LARGE_INTEGER *, ULONG, ULONG, ULONG, ULONG,
                             void *, ULONG);
typedef LONG (NTAPI *Query)(HANDLE, IO_STATUS_BLOCK *, void *, ULONG, int);
typedef ULONG (NTAPI *ToError)(LONG);
#ifndef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION
#define CREATE_WAITABLE_TIMER_HIGH_RESOLUTION 2
#endif
#ifndef SIO_BASE_HANDLE
#define SIO_BASE_HANDLE 0x48000022
#endif
enum { PENDING = 0x103, CANCELLED = (LONG)0xc0000120, MODE_OF_FILE = 16, MODE_WAITS = 0x30 };
/* AFD's poll, as wepoll, mio and libuv ask it */
enum { AFD_POLL = 0x00012024 };
enum { AFD_RECEIVE = 1, AFD_URGENT = 2, AFD_SEND = 4, AFD_DISCONNECT = 8, AFD_ABORT = 16, AFD_CLOSED = 32, AFD_ACCEPT = 128,
       AFD_REFUSED = 256 };
typedef struct {
    LARGE_INTEGER timeout;
    ULONG n, exclusive;
    HANDLE s;
    ULONG events;
    LONG status;
} AfdPoll;

/* ---- a context's, a descriptor's and an operation's */
/* a packet's key: an operation, by its OVERLAPPED; the timer; a wake */
enum { OF_OP, OF_TIMER, OF_WAKE };
/* A handle of AFD's, for 32 polls at most: to call one off, the system looks
   through all of the handle's */
enum { GROUP_ROOM = 32 };
typedef struct { HANDLE afd; int polls; } Group;
typedef struct {
    HANDLE port, timer, packet;
    int64_t due;               /* what the timer is set to, where a packet waits for it (armed) */
    int armed;
    Group *groups;
    int ngroups, group;        /* the one that had room last */
    PacketNew packet_new;
    PacketWaits packet_waits;
    PacketStops packet_stops;
    Control control;
    Create create;
    Query query;
    ToError to_error;
} Port;

typedef struct {
    unsigned given;            /* sys_win_given, when this was found out */
    int nonblocking;
    SOCKET tied, base;         /* a socket's: the one tied to this port, and the handle AFD is asked by */
    int untied, copied;        /* it is another port's; base is a copy, this context's own */
    IoOp *asks;                /* who has the poll that is under way, for all that wait (`ask`), */
    int asked;                 /* and its events */
    int reads;                 /* a file's: how many were made in place */
    HANDLE second;             /* its handle that is overlapped; a console's, to be read */
    int refused;               /* which Windows does not give, or does not let be read */
    int overlapped;            /* a pipe's: 1, or -1 where its end is not */
    struct { HANDLE event, packet; } way[2];   /* and what says that a read, a write of it is over */
} PortDesc;

/* PortOp.how: nothing of it is under way -- it is to be started again later,
   or waits for its turn; it waits for its socket, or has the poll itself; or
   what else is under way */
enum { NOTHING, TURN, WAITS, POLLS, RECEIVES, READS, PIPES, THREAD, CHILD, OVER, TOLD };
/* PortOp.at, of a thread */
enum { ASKED, INSIDE, PAST, CALLED_OFF };
typedef struct {
    OVERLAPPED o;              /* first: what a packet brings */
    IoOp *op;
    int how;
    int group;                 /* of a poll */
    int taken;                 /* of a thread: the end that was taken for it (sys_win_takes) */
    HANDLE h, port;            /* the handle that is read or written, a child's process; and where a thread posts */
    union {
        AfdPoll poll;
        struct { DWORD n; int placed; } read;                 /* how much was asked for, from the descriptor's position on */
        struct { SRWLOCK lock; DWORD thread; int at, leaves; DWORD n, went, error; } call;
        struct { HANDLE wait; int posted; } child;            /* posted: atomic */
        int64_t told;                                         /* TOLD: over with this, or 0: as op->result says */
    } u;
} PortOp;
static PortOp *own(const IoOp *op) { return op->own; }

/* the ways of a descriptor: who asked first to read is served first, and so
   for what writes. 0: whenever */
enum { TO_READ = 1, TO_WRITE = 2 };
static int way_of(const IoOp *op) {
    switch (op->kind) {
    case IO_RECV: case IO_RECVFROM: case IO_RECVMSG: case IO_ACCEPT: return TO_READ;
    case IO_SEND: case IO_SENDTO: case IO_SENDMSG: case IO_CONNECT: return TO_WRITE;
    case IO_READ: return op->desc->what > 1 ? TO_READ : 0;
    case IO_WRITE: return op->desc->what > 1 ? TO_WRITE : 0;
    default: return 0;
    }
}
/* what op waits for, on a socket */
static int wanted(const IoOp *op) { return op->kind == IO_POLL ? op->events : way_of(op) == TO_READ ? NET_EV_READ : NET_EV_WRITE; }
static int ended(IoOp *op, int64_t r) { op->result = r; return IO_ENDED; }

/* ---------------------------------------------------------------- contexts */
static void port_close(Io *io) {
    Port *p = io->own;
    if (p->packet) CloseHandle(p->packet);
    if (p->timer) CloseHandle(p->timer);
    for (int i = 0; i < p->ngroups; i++) CloseHandle(p->groups[i].afd);
    free(p->groups);
    if (p->port) CloseHandle(p->port);
}
static int port_open(Io *io) {
    Port *p = io->own;
    HMODULE nt = GetModuleHandleA("ntdll.dll");
#define FIND(field, type, name) p->field = (type)(void (*)(void))GetProcAddress(nt, name)
    FIND(packet_new, PacketNew, "NtCreateWaitCompletionPacket");
    FIND(packet_waits, PacketWaits, "NtAssociateWaitCompletionPacket");
    FIND(packet_stops, PacketStops, "NtCancelWaitCompletionPacket");
    FIND(control, Control, "NtDeviceIoControlFile");
    FIND(create, Create, "NtCreateFile");
    FIND(query, Query, "NtQueryInformationFile");
    FIND(to_error, ToError, "RtlNtStatusToDosError");
#undef FIND
    if (!p->packet_new || !p->packet_waits || !p->packet_stops || !p->control || !p->create || !p->query || !p->to_error) return -ENOSYS;
    /* The last: how many threads the port lets run at once. It counts each that
       looked at it last and has not waited since, so also one that looked for
       the owner (io_look_for) and computes: made for one, the port would keep
       the owner waiting for as long as that takes, whatever comes. */
    p->port = CreateIoCompletionPort(INVALID_HANDLE_VALUE, NULL, 0, 1 << 16);
    /* (before Windows 10 1803 no timer is better than the tick) */
    p->timer = CreateWaitableTimerExW(NULL, NULL, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
    if (!p->timer) p->timer = CreateWaitableTimerExW(NULL, NULL, 0, TIMER_ALL_ACCESS);
    if (p->port && p->timer && p->packet_new(&p->packet, MAXIMUM_ALLOWED, NULL) >= 0) return 0;
    p->packet = NULL;
    port_close(io);
    return -ENOMEM;
}
static void port_wake(Io *io, Io *from) {
    int e = errno;
    DWORD last = GetLastError();
    (void)from;
    PostQueuedCompletionStatus(((Port *)io->own)->port, 0, OF_WAKE, NULL);
    SetLastError(last);
    errno = e;
}

/* ---------------------------------------------------------------- descriptors */
static void port_forget(Io *io, IoDesc *d) {
    PortDesc *k = (PortDesc *)(intptr_t)d->mark;
    (void)io;
    if (!k) return;
    if (k->second) CloseHandle(k->second);
    if (k->copied) CloseHandle((HANDLE)k->base);
    for (int i = 0; i < 2; i++) {
        if (k->way[i].packet) CloseHandle(k->way[i].packet);
        if (k->way[i].event) CloseHandle(k->way[i].event);
    }
    free(k);
    d->mark = 0;
}
/* what the context knows of d, or NULL where there is no memory (*later 0),
   or where the number was closed past the interface and given again, and
   something still waits for what it was: that ends by itself */
static PortDesc *known(Io *io, IoDesc *d, int *later) {
    PortDesc *k = (PortDesc *)(intptr_t)d->mark;
    unsigned given = sys_win_given(d->h);
    *later = 0;
    if (k && k->given == given) return k;
    if (k) {
        for (IoOp *o = d->ops; o; o = o->next) *later |= own(o)->how > TURN;
        if (*later) return NULL;
        port_forget(io, d);
        d->what = -1;
    }
    k = calloc(1, sizeof *k);
    if (!k) return NULL;
    k->given = given;
    k->tied = k->base = INVALID_SOCKET;
    d->mark = (intptr_t)k;
    return k;
}

/* ---------------------------------------------------------------- sockets */
static HANDLE afd_open(Port *p) {
    static const WCHAR name[] = L"\\Device\\Afd\\Rune";
    UNICODE_STRING u;
    OBJECT_ATTRIBUTES a;
    IO_STATUS_BLOCK s;
    HANDLE h = NULL;
    u.Buffer = (WCHAR *)(uintptr_t)name;
    u.Length = sizeof name - sizeof *name;
    u.MaximumLength = sizeof name;
    InitializeObjectAttributes(&a, &u, 0, NULL, NULL);
    if (p->create(&h, SYNCHRONIZE, &a, &s, NULL, 0, FILE_SHARE_READ | FILE_SHARE_WRITE, FILE_OPEN, 0, NULL, 0) < 0) return NULL;
    if (CreateIoCompletionPort(h, p->port, OF_OP, 0)) return h;
    CloseHandle(h);
    return NULL;
}
/* a group with room for one more poll, or -1 */
static int group_of(Port *p) {
    if (p->group < p->ngroups && p->groups[p->group].polls < GROUP_ROOM) return p->group;
    for (int i = 0; i < p->ngroups; i++) if (p->groups[i].polls < GROUP_ROOM) return p->group = i;
    if (p->ngroups % 16 == 0) {
        Group *more = realloc(p->groups, (size_t)(p->ngroups + 16) * sizeof *more);
        if (!more) return -1;
        p->groups = more;
    }
    HANDLE h = afd_open(p);
    if (!h) return -1;
    p->groups[p->ngroups].afd = h;
    p->groups[p->ngroups].polls = 0;
    return p->group = p->ngroups++;
}
/* A packet comes once the socket is ready for something that op or another of
   those that wait on it wants. One poll for all of them, since of two that a
   thread has on one handle the system tells the first of what either asked
   for, and the second of nothing, ever. So a context beside the first, which
   may be the same thread's, asks by a copy of the handle. */
static int ask(Io *io, IoOp *op, PortDesc *k) {
    Port *p = io->own;
    PortOp *q = own(op);
    int events = 0;
    if (k->base == INVALID_SOCKET) {
        SOCKET s = sys_win_socket(op->h);
        HANDLE copy;
        DWORD n;
        if (WSAIoctl(s, SIO_BASE_HANDLE, NULL, 0, &k->base, sizeof k->base, &n, NULL, NULL) != 0) k->base = s;
        if (!op->desc->first && DuplicateHandle(GetCurrentProcess(), (HANDLE)k->base, GetCurrentProcess(), &copy, 0, FALSE,
                                                DUPLICATE_SAME_ACCESS)) {
            k->base = (SOCKET)copy;
            k->copied = 1;
        }
    }
    for (IoOp *o = op->desc->ops; o; o = o->next) if (own(o)->how == WAITS) events |= wanted(o);
    q->group = group_of(p);
    if (q->group < 0) return ended(op, -ENOMEM);
    AfdPoll *a = &q->u.poll;
    a->timeout.QuadPart = INT64_MAX;
    a->n = 1;
    a->exclusive = 0;
    a->s = (HANDLE)k->base;
    a->status = 0;
    a->events = AFD_ABORT | AFD_CLOSED | ((events & NET_EV_READ) ? AFD_RECEIVE | AFD_DISCONNECT | AFD_ACCEPT : 0) |
                ((events & NET_EV_WRITE) ? AFD_SEND | AFD_REFUSED : 0) | ((events & NET_EV_PRI) ? AFD_URGENT : 0);
    memset(&q->o, 0, sizeof q->o);
    q->o.Internal = PENDING;
    LONG r = p->control(p->groups[q->group].afd, NULL, NULL, &q->o, (IO_STATUS_BLOCK *)(void *)&q->o, AFD_POLL,
                        a, sizeof *a, a, sizeof *a);
    if (r < 0) return ended(op, -sys_win_errno(p->to_error(r)));
    q->how = POLLS;
    k->asks = op;
    k->asked = events;
    p->groups[q->group].polls++;
    return IO_BEGUN;
}
static void call_back(Io *io, IoOp *op) { CancelIoEx(((Port *)io->own)->groups[own(op)->group].afd, &own(op)->o); }
/* op waits until its socket is ready. A poll that does not ask for what it
   wants is called back, and they ask again when it has come (`polled`) */
static int await(Io *io, IoOp *op, PortDesc *k) {
    own(op)->how = WAITS;
    if (!k->asks) return ask(io, op, k);
    if (wanted(op) & ~k->asked) call_back(io, k->asks);
    return IO_BEGUN;
}
/* what a poll found, as sys_net_wait says it */
static int seen(ULONG events) {
    int e = 0;
    if (events & (AFD_RECEIVE | AFD_ACCEPT)) e |= NET_EV_READ;
    if (events & AFD_URGENT) e |= NET_EV_PRI;
    if (events & AFD_SEND) e |= NET_EV_WRITE;
    if (events & AFD_DISCONNECT) e |= NET_EV_HUP | NET_EV_READ;
    if (events & (AFD_ABORT | AFD_REFUSED)) e |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    return e;
}
/* one try, by a call that does not wait: 1 where op is over */
static int try_once(IoOp *op) {
    int64_t r;
    if (op->kind == IO_POLL) r = sys_net_wait(op->h, op->events, 0, NULL);
    else if (op->kind == IO_READ || op->kind == IO_WRITE) {
        if (io_give_room(op) != 0) return io_moved(op, -ENOMEM);
        r = op->kind == IO_READ ? sys_net_recv(op->h, io_at(op), io_left(op), NET_MSG_DONTWAIT)
                                : sys_net_send(op->h, io_at(op), io_left(op), NET_MSG_DONTWAIT);
        if (r != -EAGAIN && r != -EWOULDBLOCK) return io_moved(op, r);
        if (op->moved == 0) io_take_room(op);
        return 0;
    } else return io_try(op);
    return r != 0 && io_moved(op, r);
}
/* whether s is this port's: it is whose first asks */
static int tie(Port *p, PortDesc *k, SOCKET s) {
    if (k->tied == s) return 1;
    if (k->untied) return 0;
    if (CreateIoCompletionPort((HANDLE)s, p->port, OF_OP, 0)) k->tied = s; else k->untied = 1;
    return !k->untied;
}
static int socket_start(Io *io, IoOp *op, PortDesc *k) {
    PortOp *q = own(op);
    if ((op->kind == IO_READ || (op->kind == IO_RECV && !(op->flags & (NET_MSG_PEEK | NET_MSG_OOB)))) && !(op->how & IO_LAZY) &&
        io_left(op) > 0) {
        SOCKET s = sys_win_socket(op->h);
        if (s != INVALID_SOCKET && tie(io->own, k, s)) {
            WSABUF b;
            DWORD n, flags = 0;
            b.buf = io_at(op);
            b.len = (ULONG)(io_left(op) > 1 << 30 ? 1 << 30 : io_left(op));
            memset(&q->o, 0, sizeof q->o);
            /* a packet comes also where there was something at once */
            if (WSARecv(s, &b, 1, &n, &flags, &q->o, NULL) == 0 || WSAGetLastError() == WSA_IO_PENDING) {
                q->how = RECEIVES;
                return IO_BEGUN;
            }
            io_moved(op, sys_win_received(op->h, SOCKET_ERROR, WSAGetLastError(), b.len));
            return IO_ENDED;
        }
    }
    if (op->kind != IO_POLL && !k->nonblocking) {
        int r = io_nonblocking(io, op->desc);
        if (r < 0) return ended(op, r);
        k->nonblocking = 1;
    }
    if (!(op->how & IO_TRIED) && try_once(op)) return IO_ENDED;
    return await(io, op, k);
}

/* ---------------------------------------------------------------- files */
/* The second handle costs what opening the file did, and most files are read
   whole by one read and one that finds the end: those are made in place. A
   write is as well, a copy into the system's cache, or, where the file grows
   by it, done before Windows returns from it however it is asked. */
enum { IN_PLACE = 2 };
static int read_start(Io *io, IoOp *op, PortDesc *k) {
    Port *p = io->own;
    PortOp *q = own(op);
    int64_t at = op->offset + op->moved;
    if (op->kind == IO_WRITE || io_left(op) <= 0 || (!(op->how & IO_SLOW) && k->reads++ < IN_PLACE)) return IO_HERE;
    if (!k->second && !k->refused) {
        HANDLE h = INVALID_HANDLE_VALUE;
        if ((sys_fcntl(op->h, 3, 0) & 3) != 1)   /* open for reading */
            h = ReOpenFile((HANDLE)_get_osfhandle(op->h), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE,
                           FILE_FLAG_OVERLAPPED);
        if (h != INVALID_HANDLE_VALUE) k->second = h;
        k->refused = h == INVALID_HANDLE_VALUE || !CreateIoCompletionPort(h, p->port, OF_OP, 0);
    }
    if (k->refused) return IO_HERE;
    if (io_give_room(op) != 0) return ended(op, -ENOMEM);
    q->u.read.n = (DWORD)(io_left(op) > 1 << 30 ? 1 << 30 : io_left(op));
    q->u.read.placed = op->offset < 0;
    /* The position is moved past what is asked for at once, by a call that
       takes turns with the others on the descriptor, and back by what does
       not come: two that read at once, in two contexts, read different
       bytes. */
    if (op->offset < 0) {
        at = sys_lseek_fd(op->h, q->u.read.n, 1);
        if (at < 0) return IO_HERE;
        at -= q->u.read.n;
    }
    q->h = k->second;
    memset(&q->o, 0, sizeof q->o);
    q->o.Offset = (DWORD)at;
    q->o.OffsetHigh = (DWORD)(at >> 32);
    if (ReadFile(k->second, io_at(op), q->u.read.n, NULL, &q->o) || GetLastError() == ERROR_IO_PENDING) {
        q->how = READS;
        return IO_BEGUN;
    }
    DWORD e = GetLastError();
    if (op->offset < 0) sys_lseek_fd(op->h, -(int64_t)q->u.read.n, 1);
    if (e == ERROR_HANDLE_EOF) { io_moved(op, 0); return IO_ENDED; }
    /* a lock of the process's own stops this handle and not the other */
    return IO_HERE;
}

/* ---------------------------------------------------------------- pipes and consoles */
/* a read or a write that a thread or an event was over with: its bytes, or
   -errno. A pipe whose writer has gone is at its end */
static int64_t transferred(const IoOp *op, int ok, DWORD went, DWORD error) {
    if (ok) return went;
    if (error == ERROR_BROKEN_PIPE && op->kind == IO_READ) return 0;
    if (error == ERROR_ACCESS_DENIED) return -EBADF;   /* the wrong end of a pipe, as msvcrt says it */
    return error == ERROR_OPERATION_ABORTED ? -ECANCELED : -sys_win_errno(error);
}
/* What a write that is given up had written is not known, so one asks for no
   more than a pipe's buffer at a time, and the parts before are counted. */
static DWORD part(const IoOp *op) {
    int64_t most = op->kind == IO_WRITE ? 65536 : 1 << 30;
    return (DWORD)(io_left(op) < most ? io_left(op) : most);
}
static DWORD WINAPI blocks(void *arg) {
    PortOp *q = arg;
    IoOp *op = q->op;
    HANDLE port = q->port;
    int write = op->kind == IO_WRITE;
    AcquireSRWLockExclusive(&q->u.call.lock);
    int off = q->u.call.at == CALLED_OFF;
    if (!off) { q->u.call.at = INSIDE; q->u.call.thread = GetCurrentThreadId(); }
    ReleaseSRWLockExclusive(&q->u.call.lock);
    DWORD went = 0, e = ERROR_OPERATION_ABORTED;
    while (!off) {
        SetLastError(0);
        BOOL ok = write ? WriteFile(q->h, io_at(op), q->u.call.n, &went, NULL) : ReadFile(q->h, io_at(op), q->u.call.n, &went, NULL);
        e = GetLastError();
        if (ok && !(went == 0 && (write || e == ERROR_OPERATION_ABORTED))) e = 0;
        /* a console's read that Ctrl-C ended */
        else if (ok && !write) e = ERROR_CANCELLED;
        /* a full pipe that is not to wait (O_NONBLOCK) */
        else if (ok) {
            Sleep(10);
            e = ERROR_OPERATION_ABORTED;
            if (!__atomic_load_n(&q->u.call.leaves, __ATOMIC_SEQ_CST)) continue;
        }
        break;
    }
    q->u.call.went = went;
    q->u.call.error = e;
    sys_win_lets(q->taken);
    AcquireSRWLockExclusive(&q->u.call.lock);
    q->u.call.at = PAST;
    ReleaseSRWLockExclusive(&q->u.call.lock);
    PostQueuedCompletionStatus(port, 0, OF_OP, &q->o);
    return 0;
}
/* the thread at q is made to leave. It may be about to begin its call, which
   is then not there to be ended: so again until it is past it */
static void call_off(PortOp *q) {
    for (int i = 0;; i++) {
        AcquireSRWLockExclusive(&q->u.call.lock);
        int at = q->u.call.at;
        if (at == ASKED) q->u.call.at = CALLED_OFF;
        if (at == INSIDE) {
            HANDLE t = OpenThread(THREAD_TERMINATE, FALSE, q->u.call.thread);
            __atomic_store_n(&q->u.call.leaves, 1, __ATOMIC_SEQ_CST);
            if (t) { CancelSynchronousIo(t); CloseHandle(t); }
        }
        ReleaseSRWLockExclusive(&q->u.call.lock);
        if (at != INSIDE) return;
        if (i < 32) SwitchToThread(); else Sleep(1);
    }
}
/* op is begun again in 10 ms */
static int again(Io *io, IoOp *op) {
    int r = io_later(io, op, 10000000);
    return r == 0 ? IO_BEGUN : ended(op, r);
}
static int pipe_start(Io *io, IoOp *op, PortDesc *k) {
    Port *p = io->own;
    PortOp *q = own(op);
    HANDLE h = q->h = (HANDLE)_get_osfhandle(op->h);
    int write = op->kind == IO_WRITE;
    DWORD n = part(op);
    if (n == 0) { io_moved(op, 0); return IO_ENDED; }
    if (io_give_room(op) != 0) return ended(op, -ENOMEM);
    while (!write && op->desc->what == 4 && sys_win_looks(op->h)) {
        int64_t got = sys_win_there(op->h, io_at(op), io_left(op));
        if (got < 0 && errno == EAGAIN) return again(io, op);
        if (io_moved(op, got < 0 ? -errno : got)) return IO_ENDED;
    }
    int taken = -1;   /* (a console's reads have a handle of their own) */
    if (k->overlapped <= 0 && (write || op->desc->what != 3) && !(taken = sys_win_takes(op->h, write))) return again(io, op);
    if (!k->overlapped) {
        IO_STATUS_BLOCK s;
        ULONG mode = MODE_WAITS;
        DCB line;
        k->overlapped = p->query(h, &s, &mode, sizeof mode, MODE_OF_FILE) >= 0 && !(mode & MODE_WAITS) ? 1 : -1;
        /* what neither blocks nor can be overlapped: NUL */
        if (op->desc->what == 6 && !GetCommState(h, &line)) k->overlapped = -2;
    }
    if (k->overlapped != -1) { sys_win_lets(taken); taken = -1; }
    if (k->overlapped == -2) return IO_HERE;
    if (k->overlapped > 0) {
        HANDLE *event = &k->way[write].event, *packet = &k->way[write].packet;
        if (!*event) *event = CreateEventW(NULL, FALSE, FALSE, NULL);
        if (!*packet && p->packet_new(packet, MAXIMUM_ALLOWED, NULL) < 0) *packet = NULL;
        if (!*event || !*packet) return ended(op, -ENOMEM);
        memset(&q->o, 0, sizeof q->o);
        q->o.hEvent = *event;
        BOOL ok = write ? WriteFile(h, io_at(op), n, NULL, &q->o) : ReadFile(h, io_at(op), n, NULL, &q->o);
        if (!ok && GetLastError() != ERROR_IO_PENDING) {
            io_moved(op, transferred(op, 0, 0, GetLastError()));
            return IO_ENDED;
        }
        q->how = PIPES;
        if (p->packet_waits(*packet, p->port, *event, (void *)(uintptr_t)OF_OP, &q->o, 0, 0, NULL) >= 0) return IO_BEGUN;
        CancelIoEx(h, &q->o);
        GetOverlappedResult(h, &q->o, &n, TRUE);
        q->how = NOTHING;
        return ended(op, -ENOMEM);
    }
    /* The console goes on with a read that its reader was made to leave, and
       gives it the next line that is typed, until the handle is closed: so
       reads have a handle of their own, which goes with one that is given up
       (`came`). */
    if (op->desc->what == 3 && !write) {
        if (!k->second)
            k->second = CreateFileW(L"CONIN$", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, 0, NULL);
        if (k->second == INVALID_HANDLE_VALUE) k->second = NULL; else q->h = k->second;
    }
    q->port = p->port;
    memset(&q->u.call, 0, sizeof q->u.call);
    q->u.call.n = n;
    q->taken = taken;
    q->how = THREAD;
    if (QueueUserWorkItem(blocks, q, WT_EXECUTELONGFUNCTION)) return IO_BEGUN;
    q->how = NOTHING;
    sys_win_lets(taken);
    return ended(op, -ENOMEM);
}
/* what has no other word for its being ready is looked at now and then */
static int look(Io *io, IoOp *op) {
    int now = op->events, n = sys_poll(&op->h, &now, 1, 0, NULL);
    return n != 0 ? ended(op, n < 0 ? -errno : now) : again(io, op);
}

/* ---------------------------------------------------------------- children */
static void CALLBACK child_over(void *arg, BOOLEAN timed_out) {
    PortOp *q = arg;
    HANDLE port = q->port;
    (void)timed_out;
    __atomic_store_n(&q->u.child.posted, 1, __ATOMIC_SEQ_CST);
    PostQueuedCompletionStatus(port, 0, OF_OP, &q->o);
}
static int child_start(Io *io, IoOp *op) {
    PortOp *q = own(op);
    int r = sys_child_ended(op->h, 0);
    if (r != 0) return ended(op, r < 0 ? -errno : 0);
    q->h = sys_win_child(op->h);
    if (!q->h) return ended(op, -errno);
    q->port = ((Port *)io->own)->port;
    q->u.child.posted = 0;
    q->how = CHILD;
    if (RegisterWaitForSingleObject(&q->u.child.wait, q->h, child_over, q, INFINITE, WT_EXECUTEONLYONCE)) return IO_BEGUN;
    q->how = NOTHING;
    CloseHandle(q->h);
    return ended(op, -ENOMEM);
}

/* ---------------------------------------------------------------- operations */
/* op, whose turn it is */
static int begin(Io *io, IoOp *op) {
    IoDesc *d = op->desc;
    int later, r;
    own(op)->how = NOTHING;
    if (op->kind == IO_CHILD) return child_start(io, op);
    if (op->kind == IO_STAT && d) return IO_HERE;
    if (op->kind != IO_POLL && op->kind != IO_READ && op->kind != IO_WRITE && !(op->kind >= IO_RECV && op->kind <= IO_CONNECT))
        return IO_TO_HELPER;
    PortDesc *k = known(io, d, &later);
    if (!k) {
        r = later ? io_later(io, op, 1000000) : -ENOMEM;
        return r == 0 ? IO_BEGUN : ended(op, r);
    }
    if (io_what(d) < 0) return ended(op, -errno);
    if (d->what == 5) return socket_start(io, op, k);
    if (op->kind >= IO_RECV && op->kind <= IO_CONNECT) return ended(op, -ENOTSOCK);
    if (op->kind == IO_POLL) return look(io, op);
    return d->what == 0 ? read_start(io, op, k) : d->what == 1 ? IO_HERE : pipe_start(io, op, k);
}
static int port_start(Io *io, IoOp *op) {
    IoDesc *d = op->desc;
    int way = 0;
    own(op)->op = op;
    own(op)->how = NOTHING;
    if (d) {
        if (io_what(d) < 0) return ended(op, -errno);
        way = way_of(op);
    }
    if (way) for (IoOp *o = d->ops; o != op; o = o->next) if (way_of(o) == way) { own(op)->how = TURN; return IO_BEGUN; }
    int s = begin(io, op);
    if (s != IO_ENDED || !way) return s;
    /* who waits for this one's end hears of it by a packet */
    IoOp *o = op->next;
    while (o && way_of(o) != way) o = o->next;
    if (o && PostQueuedCompletionStatus(((Port *)io->own)->port, 0, OF_OP, &own(op)->o)) { own(op)->how = OVER; return IO_BEGUN; }
    return s;
}
/* the first in the way of d is begun, if that is what it waits for */
static void next_turn(Io *io, IoDesc *d, int way) {
    for (;;) {
        IoOp *op = d->ops;
        while (op && way_of(op) != way) op = op->next;
        if (!op || own(op)->how != TURN) return;
        int s = begin(io, op);
        /* what is io.c's to do is done when it starts it itself */
        if (s == IO_BEGUN || (s != IO_ENDED && io_later(io, op, 0) == 0)) return;
        if (s != IO_ENDED) ended(op, -ENOMEM);
        io_ended(io, op);
    }
}
/* op is over with r, or, where `r` is NULL, as op->result says. (Where the
   descriptor is being closed, each is told so, and none is begun; nor is d
   there after the last.) */
static void finish(Io *io, IoOp *op, const int64_t *r) {
    IoDesc *d = op->desc;
    int way = d && !d->closing ? way_of(op) : 0;
    own(op)->how = NOTHING;
    if (r) io_finish(io, op, *r); else io_ended(io, op);
    if (way) next_turn(io, d, way);
}
static void port_cancel(Io *io, IoOp *op) {
    static const int64_t given_up = -ECANCELED;
    PortOp *q = own(op);
    PortDesc *k = op->desc ? (PortDesc *)(intptr_t)op->desc->mark : NULL;
    switch (q->how) {
    case NOTHING: case TURN: case WAITS: finish(io, op, &given_up); break;
    /* the rest is over when its packet comes, whatever these say */
    case RECEIVES: CancelIoEx((HANDLE)k->tied, &q->o); break;
    case POLLS: call_back(io, op); break;
    case READS: case PIPES: CancelIoEx(q->h, &q->o); break;
    case THREAD: call_off(q); break;
    case CHILD:
        /* waits for the callback, if it is at it, and there is none after */
        UnregisterWaitEx(q->u.child.wait, INVALID_HANDLE_VALUE);
        q->u.child.wait = NULL;
        if (__atomic_load_n(&q->u.child.posted, __ATOMIC_SEQ_CST)) break;
        CloseHandle(q->h);
        finish(io, op, &given_up);
        break;
    default: break;
    }
}
/* the poll that op had for all who wait on its socket has come: who can go on
   does, and is over or not, and the rest ask again */
static void polled(Io *io, IoOp *op, PortDesc *k) {
    Port *p = io->own;
    PortOp *q = own(op);
    IoDesc *d = op->desc;
    LONG status = (LONG)q->o.Internal;
    ULONG events = status < 0 ? 0 : q->u.poll.events;
    int64_t r = status == CANCELLED ? 0 : status < 0 ? -sys_win_errno(p->to_error(status)) : (events & AFD_CLOSED) ? -EBADF : 0;
    p->groups[q->group].polls--;
    k->asks = NULL;
    q->how = WAITS;
    for (IoOp *o = d->ops; o; o = o->next) {
        int told = seen(events) & (wanted(o) | NET_EV_ERR | NET_EV_HUP);
        if (own(o)->how != WAITS) continue;
        if (o->why) own(o)->u.told = -ECANCELED;
        else if (r != 0) own(o)->u.told = r;
        else if (told && ((o->kind == IO_RECV && io_ready(o, told)) || try_once(o))) own(o)->u.told = 0;   /* (of no IO_READ: nothing reads one without waiting, sys_try_fd) */
        /* somebody else has taken what there was, but it was there */
        else if (told && o->kind == IO_POLL) { o->result = told; own(o)->u.told = 0; }
        else continue;
        own(o)->how = TOLD;
    }
    for (IoOp *o = d->ops; o && !k->asks; o = o->next)
        if (own(o)->how == WAITS && ask(io, o, k) == IO_ENDED) { own(o)->how = TOLD; own(o)->u.told = 0; }
    /* with the last, d may go */
    for (IoOp *o = d->ops, *next; o; o = next) {
        int64_t told = own(o)->u.told;
        for (next = o->next; next && own(next)->how != TOLD; next = next->next) { }
        if (own(o)->how == TOLD) finish(io, o, told ? &told : NULL);
    }
}
/* q's packet has come */
static void came(Io *io, PortOp *q) {
    IoOp *op = q->op;
    IoDesc *d = op->desc;
    PortDesc *k = d ? (PortDesc *)(intptr_t)d->mark : NULL;
    int64_t r = 0;
    int how = q->how;
    DWORD n = 0, flags;
    q->how = NOTHING;
    switch (how) {
    case OVER: finish(io, op, NULL); return;
    case RECEIVES:
        r = WSAGetOverlappedResult(k->tied, &q->o, &n, FALSE, &flags) ? 0 : WSAGetLastError();
        r = r == WSA_OPERATION_ABORTED ? -ECANCELED : sys_win_received(op->h, r ? SOCKET_ERROR : (int)n, (int)r, io_left(op));
        break;
    case POLLS: polled(io, op, k); return;
    case READS: {
        int ok = GetOverlappedResult(q->h, &q->o, &n, FALSE);
        DWORD e = ok ? 0 : GetLastError();
        if (q->u.read.placed && n < q->u.read.n) sys_lseek_fd(op->h, (int64_t)n - q->u.read.n, 1);
        if (!ok && e != ERROR_HANDLE_EOF && e != ERROR_OPERATION_ABORTED && !op->why) {
            /* the descriptor itself is asked from now on (read_start) */
            k->refused = 1;
            if (io_later(io, op, 0) == 0) return;
        }
        r = ok ? (int64_t)n : e == ERROR_HANDLE_EOF ? 0 : e == ERROR_OPERATION_ABORTED ? -ECANCELED : -sys_win_errno(e);
        break;
    }
    case PIPES: {
        int ok = GetOverlappedResult(q->h, &q->o, &n, FALSE);
        r = transferred(op, ok, n, ok ? 0 : GetLastError());
        /* a full one that is not to wait (O_NONBLOCK), as in `blocks` */
        if (r == 0 && op->kind == IO_WRITE && !op->why && io_later(io, op, 10000000) == 0) return;
        break;
    }
    case THREAD:
        if (q->h == k->second && q->u.call.error == ERROR_OPERATION_ABORTED) { CloseHandle(q->h); k->second = NULL; }
        r = q->u.call.error == ERROR_CANCELLED ? -EINTR : transferred(op, q->u.call.error == 0, q->u.call.went, q->u.call.error);
        break;
    case CHILD:
        if (q->u.child.wait) UnregisterWaitEx(q->u.child.wait, NULL);
        CloseHandle(q->h);
        break;
    default: return;
    }
    finish(io, op, &r);
}

/* ---------------------------------------------------------------- waiting */
/* the timer is set to ns from now, and its packet waits: the timeout that
   the port's wait has beside it */
static DWORD timed(Port *p, int64_t ns) {
    int64_t at = sys_clock_ns() + ns;
    if (p->armed) {
        /* a sleep that something else ended, and that goes on: too early is
           no harm */
        if (p->due <= at + 20000 && p->due >= at - 100000) return INFINITE;
        p->packet_stops(p->packet, TRUE);
        p->armed = 0;
    }
    LARGE_INTEGER due;
    due.QuadPart = -((ns - 1) / 100 + 1);
    if (SetWaitableTimer(p->timer, &due, 0, NULL, NULL, FALSE) &&
        p->packet_waits(p->packet, p->port, p->timer, (void *)(uintptr_t)OF_TIMER, NULL, 0, 0, NULL) >= 0) {
        p->armed = 1;
        p->due = at;
        return INFINITE;
    }
    return ns > INT64_C(1000000000000) ? 1000000 : (DWORD)((ns - 1) / 1000000 + 1);
}
static int port_wait(Io *io, int64_t ns) {
    Port *p = io->own;
    OVERLAPPED_ENTRY e[64];
    ULONG n = 64;
    DWORD ms = ns == 0 ? 0 : ns < 0 ? INFINITE : timed(p, ns);
    /* a full table may have left something, but not for ever */
    for (int rounds = 0; n == 64 && rounds < 16; rounds++, ms = 0) {
        if (!GetQueuedCompletionStatusEx(p->port, e, 64, &n, ms, FALSE)) break;
        for (ULONG i = 0; i < n; i++) {
            if (e[i].lpCompletionKey == OF_OP) came(io, (PortOp *)(void *)e[i].lpOverlapped);
            else if (e[i].lpCompletionKey == OF_TIMER) p->armed = 0;
        }
    }
    return 0;
}

/* a port says what it has only to who takes it */
static int port_comes(const Io *io) { (void)io; return IO_OVER; }
static const IoBackend port = {
    "port", sizeof(Port), sizeof(PortOp), port_open, port_close, port_close, port_start, port_cancel, port_wait, port_wake,
    NULL, NULL, port_forget, port_comes, NULL, 0
};
const IoBackend *const io_backends[] = { &port, NULL };
#else
const IoBackend *const io_backends[] = { NULL };
#endif
