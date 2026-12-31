/* The files of a VM: the table that a handle of TextIO, BinIO and Haskell's
   I/O is an index of, the descriptors behind it, and what waits to be
   written to them (docs/runtime.md, The files).

   What a program writes waits in one of two places. What goes through a
   handle -- print, file_write, file_write_char: the standard streams, and a
   file of a program that buffers nothing itself -- waits here, in the
   file's own buffer, so that print and a stream on the standard output keep
   their order. A stream of the Basis Library on a file it opened buffers in
   an array of its own, in the heap, and tells the VM of it (file_buffer):
   the VM writes it wherever a run ends or its files must be whole, by an
   exit, an uncaught exception, a limit, a fork by image or Runtime.save,
   and no code of the program has to run for it.

   C of the program's own (RuneForeign, Haskell's foreign imports) reads and
   prints through C's stdin and stdout, which are buffers of their own. A
   program that never asks for a library pays nothing for them; the others
   share them from the first one on (files_share). */
#include "vm.h"
#include "fiber.h"
#include "world.h"
#include "io_ops.h"
#include "sys/sys.h"
#include <errno.h>

/* as much as a block of a file system, and what C's stdio took */
#define FILE_BUFFER 4096
/* what a pipe that is ready to be written to takes: POSIX's least PIPE_BUF */
#define PIPE_ROOM 512

/* The block of a handle, and its place there: block k has 8 * 2^k files,
   those from 8 * (2^k - 1) on. */
static int file_block(uint64_t handle, size_t *at) {
    int k = 0;
    while (handle >= (uint64_t)8 << k) handle -= (uint64_t)8 << k++;
    *at = (size_t)handle;
    return k;
}
OpenFile *vm_file(const VM *vm, uint64_t handle) {
    if (handle >= __atomic_load_n(&vm->shared->nfiles, __ATOMIC_ACQUIRE)) return NULL;
    size_t at;
    OpenFile *b = __atomic_load_n(&vm->shared->files[file_block(handle, &at)], __ATOMIC_ACQUIRE);
    return b ? &b[at] : NULL;
}
OpenFile *vm_file_new(VM *vm, size_t *handle) {
    size_t at, n = *handle = __atomic_fetch_add(&vm->shared->nfiles, 1, __ATOMIC_ACQ_REL);
    int k = file_block(n, &at);
    OpenFile **block = &vm->shared->files[k], *b = __atomic_load_n(block, __ATOMIC_ACQUIRE);
    if (!b) {
        /* two workers may both make it: the first's is taken */
        OpenFile *made = calloc((size_t)8 << k, sizeof *made);
        if (!made) return NULL;
        for (size_t i = 0; i < (size_t)8 << k; i++) made[i].fd = -1;
        if (__atomic_compare_exchange_n(block, &b, made, 0, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) b = made;
        else free(made);
    }
    return &b[at];
}
int files_make(VM *vm) {
    for (int i = 0; i < 3; i++) {
        size_t handle;
        OpenFile *f = vm_file_new(vm, &handle);
        if (!f) return 0;
        f->fd = i;
        f->mode = i != 0;
    }
    return 1;
}

/* ---- a file that is read or written in C ----
   Among several workers who reads or writes a file gives the scheduler's lock
   back for as long (world_outside): the disk may take its time, and so may who
   has the other end of a pipe, who may be another worker's fiber and need the
   lock. The file is that worker's until it is back (OpenFile.busy): who comes to
   it meanwhile waits (rests), before he looks at anything of it. So what
   one does to a file is done as if he had kept the lock, whatever others do to other files
   meanwhile. But each of these is a place where the world may be stopped and a file that
   was not busy may have become another's, or have been closed: here, where a file is waited for, and
   where the thread waits for what is under way (fiber_hears), everything is asked
   for again after it. */
#define IN_FILE(vm, f, writing, e) do { \
        if (!worlds(vm) || world_mine(vm)) { e; } \
        else if ((vm)->own->keeps) IN_C(vm, e); \
        else { file_goes(vm, f, writing); e; file_is_back(vm, f); } \
    } while (0)
static void file_goes(VM *vm, OpenFile *f, int writing) {
    f->busy = vm;
    f->writes = writing;
    f->left = 0;   /* (so that a write to it looks: file_put) */
    world_outside(vm);
}
static void left_again(OpenFile *f) { if (f->out && f->each == SYS_OUT_BLOCKS) f->left = FILE_BUFFER - f->nout; }
static void file_is_back(VM *vm, OpenFile *f) {
    int e = errno;
    world_file_back(vm);
    f->busy = NULL;
    left_again(f);
    world_file_over(vm);
    errno = e;
}
/* (within a stop of one's own nobody comes back from C, and nobody is waited for) */
static inline int taken(const VM *vm, const OpenFile *f) { return f->busy && f->busy != vm && !world_mine(vm); }
static inline void rests(VM *vm, const OpenFile *f) { while (taken(vm, f)) world_file_waits(vm); }
void file_rests(VM *vm, OpenFile *f) { rests(vm, f); }

/* n bytes to the file's descriptor, or to C's stdout where the file shares
   it: how many went, all of them or errno says why not */
static size_t write_out(const OpenFile *f, const char *p, size_t n) {
    if (f->c == stdout) return fwrite(p, 1, n, stdout);
    size_t at = 0;
    while (at < n) {
        int64_t k = sys_write_file(f->fd, p + at, (int64_t)(n - at));
        if (k <= 0) { if (k == 0) errno = EIO; break; }
        at += (size_t)k;
    }
    return at;
}
/* Bytes that lie in the heap, of the object `of`, for as long as they are
   written and what goes before them is: that is waited for (fiber_hears, rests) or
   done in C (IN_FILE), where another worker's collection moves them. So among
   several workers a large object is held where it lies, and what any other
   holds is copied. Every function here that takes both an address and
   `of` is given one that is kept so; `of` is then the object that is held, for
   an operation to hold it on, or NULL. */
typedef struct Kept { const char *p; Obj *of; size_t pin; char *copy; } Kept;
static Kept keep_copy(VM *vm, const char *p, size_t n) {
    char *copy = malloc(n ? n : 1);
    if (!copy) vm_no_memory(vm, "bytes to write");
    return (Kept){memcpy(copy, p, n), NULL, 0, copy};
}
static Kept keep(VM *vm, const char *p, size_t n, Obj *of) {
    size_t pin = 0;
    if (worlds(vm) && of && !(pin = vm_hold(vm, of))) return keep_copy(vm, p, n);
    return (Kept){p, of, pin, NULL};
}
static void keep_no_more(VM *vm, Kept k) {
    int e = errno;
    vm_let_go(vm, k.pin);
    free(k.copy);
    errno = e;
}
/* What could not be written stays where it waits, for the next try. */
static int write_waiting(VM *vm, OpenFile *f) {
    if (!f->nout) return 0;
    size_t k;
    IN_FILE(vm, f, 1, k = write_out(f, f->out, f->nout));
    if (k < f->nout) memmove(f->out, f->out + k, f->nout - k);
    f->nout -= k;
    if (f->each == SYS_OUT_BLOCKS) f->left = FILE_BUFFER - f->nout;
    return f->nout ? -1 : 0;
}
/* and n bytes after it, of which *took went */
static int write_there(VM *vm, OpenFile *f, const char *p, size_t n, size_t *took) {
    *took = 0;
    if (write_waiting(vm, f) < 0) return -1;
    if (n) IN_FILE(vm, f, 1, *took = write_out(f, p, n));
    return *took == n ? 0 : -1;
}

/* ---- writes that wait as their fiber alone ----
   Once a program has fibers, a write that a pipe, a terminal or a socket has
   no room for is an operation (io_ops.h), and it is the file's, not the
   fiber's: the file takes the bytes, and they go in the order they were given,
   whoever gave them and whatever becomes of him. The first operation is with
   the worker's context; the others come behind it, and what is in f->out
   behind them all. Who gave the bytes then waits until all he gave has gone
   (file_waits), and the worker runs other fibers meanwhile; where he may not
   wait so (fiber_may_wait), the thread does, until nothing is under way. */
struct FileOps {
    IoOp *first, *last;      /* in order, by IoOp.behind; the first is with the context where `flies` says so */
    int flies;
    uint64_t given, gone;    /* the bytes that were put here, and those of them that went */
    FiberLine line;          /* the fibers that wait, each until so many have gone */
    FiberLine readers;       /* those that wait for more to read, and in readers.op the read under way */
};
static struct FileOps *ops_of(VM *vm, OpenFile *f) {
    if (!f->ops && !(f->ops = calloc(1, sizeof *f->ops))) vm_no_memory(vm, "operations that wait");
    return f->ops;
}

/* the standard error comes after what waits for the standard output */
static int behind_output(const VM *vm, const OpenFile *f) {
    const struct FileOps *o = file_standard(vm, 1)->ops;
    return f == file_standard(vm, 2) && o && o->flies;
}
static int under_way(const VM *vm, const OpenFile *f) {
    return f->ops && f->ops->first && (f->ops->flies || behind_output(vm, f));
}
/* as much of n bytes as goes without a wait: where that is not all of them,
   errno says why, and would_wait whether it is because it would */
static size_t write_tried(const OpenFile *f, const char *p, size_t n, int last) {
    size_t at = 0;
    while (at < n) {
        int64_t k = last ? sys_last_fd(f->fd, p + at, (int64_t)(n - at))
                         : sys_try_fd(f->fd, (char *)(uintptr_t)(p + at), (int64_t)(n - at), 1);
        if (k <= 0) { if (k == 0) errno = EIO; break; }
        at += (size_t)k;
    }
    /* (nobody reads it any more: a signal, as from any write to a file) */
    return at < n && errno == EPIPE ? at + write_out(f, p + at, n - at) : at;
}
static size_t write_now(const OpenFile *f, const char *p, size_t n) { return write_tried(f, p, n, 0); }
/* the same as the run ends, which Windows can do too */
static size_t write_last(const OpenFile *f, const char *p, size_t n) { return write_tried(f, p, n, 1); }
static int would_wait(int e) { return e == EAGAIN || e == ENOSYS; }
/* what waits in f->out is written so: the errno, where f->nout says that not
   all of it went */
static int own_now(OpenFile *f) {
    size_t k = write_now(f, f->out, f->nout);
    int e = errno;
    if (k < f->nout) memmove(f->out, f->out + k, f->nout - k);
    f->nout -= k;
    if (f->each == SYS_OUT_BLOCKS) f->left = FILE_BUFFER - f->nout;
    return e;
}

/* n bytes behind what waits already. A large object that they are of stays
   where it is until they have gone, and is not copied (D28 and D43 of the
   concurrent-runtime roadmap) */
static void put_behind(VM *vm, OpenFile *f, const char *p, size_t n, int how, Obj *of) {
    if (!n) return;
    struct FileOps *o = ops_of(vm, f);
    size_t pin = of ? vm_hold(vm, of) : 0;
    IoOp *op = fiber_op(vm, IO_WRITE, pin ? 0 : (int64_t)n);
    if ((op->pin = pin)) { op->data = (char *)(uintptr_t)p; op->n = (int64_t)n; }
    else memcpy(op->data, p, n);
    op->h = f->fd;
    op->how = IO_ALL | how;
    if (o->last) o->last->behind = op; else o->first = op;
    o->last = op;
    o->given += n;
}
static void out_behind(VM *vm, OpenFile *f, int how) {
    if (!f->nout) return;
    put_behind(vm, f, f->out, f->nout, how, NULL);
    f->nout = 0;
    if (f->each == SYS_OUT_BLOCKS) f->left = FILE_BUFFER;
}
/* k bytes of the first operation have gone: 0 where that is all it had, else
   -1, and what is left of it waits, the first still */
static int first_wrote(VM *vm, struct FileOps *o, size_t k) {
    IoOp *op = o->first;
    o->gone += k;
    if (k < (size_t)op->n) {
        op->n -= (int64_t)k;
        if (op->pin) op->data += k; else memmove(op->data, op->data + k, (size_t)op->n);
        return -1;
    }
    o->first = op->behind;
    if (!o->first) o->last = NULL;
    fiber_op_free(vm, op);
    return 0;
}
/* the first operation, over in the context: 0, or -1 with the reason in errno */
static int first_over(VM *vm, OpenFile *f) {
    struct FileOps *o = f->ops;
    IoOp *op = o->first;
    size_t k = (size_t)op->moved, n = (size_t)op->n;
    int e = op->result < 0 ? (int)-op->result : EIO;
    op->how &= ~IO_TRIED;
    if (k < n && e == EPIPE) { k += write_out(f, op->data + k, n - k); e = errno; }
    if (first_wrote(vm, o, k) == 0) return 0;
    errno = e;
    return -1;
}
/* What waits behind is given to the context, one operation after the other:
   1 while one is under way, 0 where all has gone, -1 and errno where one
   failed, which stays for the next try. */
static int begin(VM *vm, OpenFile *f) {
    struct FileOps *o = f->ops;
    while (o->first && !under_way(vm, f)) {
        o->flies = 1;
        if (!fiber_file_submits(vm, f, o->first)) return 1;
        o->flies = 0;
        if (first_over(vm, f) < 0) return -1;
    }
    return o->first != NULL;
}
/* and who waits for what has gone waits no more, nor, where one failed, does
   anybody */
static void goes_on(VM *vm, OpenFile *f, int r) {
    int e = errno;
    fiber_line_over(vm, &f->ops->line, f->ops->gone, 0);
    if (r < 0) fiber_line_over(vm, &f->ops->line, UINT64_MAX, e);
}
static int read_over(VM *vm, OpenFile *f);
void file_heard(VM *vm, OpenFile *f, const IoOp *op) {
    if (op == f->ops->readers.op) { fiber_line_over(vm, &f->ops->readers, 0, read_over(vm, f)); return; }
    f->ops->flies = 0;
    int r = first_over(vm, f);
    goes_on(vm, f, r < 0 ? r : begin(vm, f));
    OpenFile *err = file_standard(vm, 2);
    /* (one that writes it in C writes all there is) */
    if (f == file_standard(vm, 1) && !f->ops->flies && err->ops && err->ops->first && !err->ops->flies && !err->busy) goes_on(vm, err, begin(vm, err));
}

/* What waits for the descriptor and then n more bytes are written: 0. Where
   they would have to wait, and the fiber may: 1, the file has taken them and
   writes them as they go. -1, errno saying why, where the write fails: what
   had to go first waits on, and *took says how many of the n went. */
static int write_on(VM *vm, OpenFile *f, const char *p, size_t n, int may, size_t *took, Obj *of) {
    size_t k;
    *took = n;
    if (f->c == stdout) may = 0;   /* (C's buffer is written by a call of C's) */
    if (!may) while (under_way(vm, f)) { fiber_hears(vm); rests(vm, f); }
    else if (under_way(vm, f)) {
        out_behind(vm, f, 0);
        put_behind(vm, f, p, n, 0, of);
        return 1;
    } else may = fiber_fd_waits(vm, f->fd);
    struct FileOps *o = f->ops;   /* (that is, after the wait, in which another's close may have freed them) */
    while (o && o->first) {
        if (may) k = write_now(f, o->first->data, (size_t)o->first->n);
        else IN_FILE(vm, f, 1, k = write_out(f, o->first->data, (size_t)o->first->n));
        if (first_wrote(vm, o, k) == 0) continue;
        if (!may || !would_wait(errno)) { *took = 0; return -1; }
        out_behind(vm, f, 0);
        put_behind(vm, f, p, n, 0, of);
        return begin(vm, f);
    }
    if (!may) return write_there(vm, f, p, n, took);
    if (f->nout) {
        int e = own_now(f);
        if (f->nout) {
            errno = e;
            if (!would_wait(e)) { *took = 0; return -1; }
            out_behind(vm, f, e == EAGAIN ? IO_TRIED : 0);
            put_behind(vm, f, p, n, 0, of);
            return begin(vm, f);
        }
    }
    k = write_now(f, p, n);
    if (k == n) return 0;
    if (!would_wait(errno)) { *took = k; return -1; }
    put_behind(vm, f, p + k, n - k, errno == EAGAIN ? IO_TRIED : 0, of);
    return begin(vm, f);
}
/* a program without fibers has none of that */
static inline int write_all(VM *vm, OpenFile *f, const char *p, size_t n, int may, size_t *took, Obj *of) {
    rests(vm, f);
    return may || f->ops ? write_on(vm, f, p, n, may, took, of) : write_there(vm, f, p, n, took);
}
static int flush_own(VM *vm, OpenFile *f, int may) {
    size_t took;
    /* (who reads it may do so for ever, and there is nothing to write) */
    if (taken(vm, f) && !f->writes && !f->nout && !(f->ops && f->ops->first)) return 0;
    int r = write_all(vm, f, NULL, 0, may, &took, NULL);
    if (r != 0 || f->c != stdout) return r;
    IN_FILE(vm, f, 1, r = fflush(stdout));
    return r != 0 ? -1 : 0;
}

int file_waits(VM *vm, OpenFile *f, int prim) {
    rests(vm, f);
    struct FileOps *o = f->ops;
    if (!o || !o->first) return 0;
    int may = f->c != stdout && fiber_may_wait(vm), r = under_way(vm, f);
    if (!may) { size_t took; return write_on(vm, f, NULL, 0, 0, &took, NULL); }
    if (!r && (r = begin(vm, f)) <= 0) return r;
    return fiber_waits_in(vm, prim, &o->line, o->given);
}

FiberLine *file_behind(const VM *vm, OpenFile *f, uint64_t *mark) {
    if (!under_way(vm, f) || f->ops->given - f->ops->gone <= FILE_BUFFER) return NULL;
    *mark = f->ops->given - FILE_BUFFER;
    return &f->ops->line;
}
/* until the file is no more than a buffer behind: by the thread */
void file_room(VM *vm, OpenFile *f) {
    uint64_t mark;
    while (file_behind(vm, f, &mark)) fiber_hears(vm);
}
void file_room_soon(VM *vm, OpenFile *f) {
    uint64_t mark;
    if (file_behind(vm, f, &mark)) fiber_waits_soon(vm);
}

/* what the file's stream keeps in the heap: how many bytes, and where; and
   the ref that says so */
static size_t stream_keeps(VM *vm, const OpenFile *f, char **p, Obj **count) {
    if (!f->buffer) return 0;
    Value b = vm_handle_get(vm, f->buffer - 1), c = vm_handle_get(vm, f->waiting - 1);
    if (!val_is_ptr(b) || !val_is_ptr(c) || obj_kind(val_ptr(b)) != K_BYTES || obj_kind(val_ptr(c)) != K_REF) return 0;
    int64_t n = val_imm(obj_field(val_ptr(c), 0));
    if (n <= 0 || (uint64_t)n > obj_length(val_ptr(b))) return 0;
    *p = obj_bytes(val_ptr(b));
    *count = val_ptr(c);
    return (size_t)n;
}
/* the first k of them are not kept any more */
static void stream_gave(VM *vm, const OpenFile *f, size_t k) {
    char *p;
    Obj *count;
    size_t n = stream_keeps(vm, f, &p, &count);   /* (where they are by now) */
    if (k > n) k = n;
    if (k < n) memmove(p, p + k, n - k);
    if (n) obj_set_field(vm, count, 0, mk_imm((int64_t)(n - k)));
}
/* ... written by the fiber that has the stream (`mine`), or by one that ends
   the program or forks, while another fiber may add to them. That is done
   with no poll in between (streamio_fn.sml), so among several workers they
   are taken under a stop. Whoever takes them there copies them, since they are to be
   written once, though the program ends or forks while he does; and what of them
   cannot be written then waits with what the file was given. */
static int flush_stream(VM *vm, OpenFile *f, int may, int mine) {
    char *p;
    Obj *count;
    size_t n = stream_keeps(vm, f, &p, &count), took;
    if (!n) return 0;
    if (!worlds(vm)) {
        int r = write_all(vm, f, p, n, may, &took, NULL);
        stream_gave(vm, f, took);
        return r;
    }
    if (!mine) world_stopped(vm);
    n = stream_keeps(vm, f, &p, &count);
    Kept k = keep_copy(vm, p, n);
    stream_gave(vm, f, n);
    if (!mine) world_go(vm);
    int r = n ? write_all(vm, f, k.p, n, may, &took, NULL) : 0;
    if (n && took < n) put_behind(vm, f, k.p + took, n - took, 0, NULL);
    keep_no_more(vm, k);
    return r;
}
static int flush(VM *vm, OpenFile *f, int may, int mine) {
    if (f->fd < 0) return 0;
    int own = flush_own(vm, f, may), e = errno, stream = flush_stream(vm, f, may, mine);
    if (own < 0) errno = e;
    return own < 0 || stream < 0 ? -1 : own | stream;
}
int file_flush(VM *vm, OpenFile *f) { return flush(vm, f, 0, 1); }
int file_send(VM *vm, OpenFile *f) { return flush(vm, f, fiber_may_wait(vm), 1); }

/* A write that the buffer has no room for, or that the file does not
   buffer. The first one finds out which: a standard output that is a
   terminal is written at every newline, or at once (sys_out_mode); the
   standard error at once, what waits for the standard output before it. */
static int put_kept(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of) {
    int may = fiber_may_wait(vm), r = 0;
    size_t took;
    rests(vm, f);
    if (f->fd < 0) { errno = EBADF; return -1; }   /* (closed meanwhile) */
    if (f == file_standard(vm, 2)) {
        (void)flush_own(vm, file_standard(vm, 1), may);
        return write_all(vm, f, p, n, may, &took, of);
    }
    if (f->c == stdout) return write_all(vm, f, p, n, 0, &took, NULL);
    if (!f->out) {
        f->out = malloc(FILE_BUFFER);
        if (!f->out) return write_all(vm, f, p, n, may, &took, of);
        f->each = f == file_standard(vm, 1) ? (uint8_t)sys_out_mode(f->fd) : SYS_OUT_BLOCKS;
        f->left = f->each == SYS_OUT_BLOCKS ? FILE_BUFFER : 0;
    }
    if (n >= FILE_BUFFER) return write_all(vm, f, p, n, may, &took, of);
    if (f->nout + n > FILE_BUFFER && (r = flush_own(vm, f, may)) < 0) return -1;
    if (!f->out) { errno = EBADF; return -1; }   /* (another worker's fiber has closed it while this one waited) */
    memcpy(f->out + f->nout, p, n);
    f->nout += n;
    if (f->each == SYS_OUT_BLOCKS) f->left -= n;
    if (f->each == SYS_OUT_WRITES || (f->each == SYS_OUT_LINES && memchr(p, '\n', n))) return flush_own(vm, f, may);
    return r;
}
/* C's errno is of a write that failed alone: one that is only to go on later
   leaves what a primitive before it left there */
int file_put_slowly(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of) {
    if (n == 0) return 0;
    int e = errno;
    Kept k = keep(vm, p, n, of);
    int r = put_kept(vm, f, k.p, n, k.of);
    keep_no_more(vm, k);
    if (r >= 0) errno = e;
    return r;
}

/* The program is about to have C of its own (the two operations of
   foreign_prim.h that open a library, whose initialisers run at once): what
   C prints by stdio and what the program prints keep their order from here
   on, and so does what each reads of a file, at no cost to a call. The
   standard output goes through C's stdout, what waits for it first, and is
   written when that is; the standard input stays the descriptor's, C's
   stdin giving back what it read ahead before the program reads on
   (settle). Neither is done where the file is another descriptor than C's,
   as one of several VMs may have it (runtime/copies.c), and nothing undoes
   it. It writes the file as file_put does, and wants what that wants: no
   other thread at the same file. What fibers wait to have written goes first,
   by the descriptor, and this thread waits for it. */
void files_share(VM *vm) {
    OpenFile *in = file_standard(vm, 0), *out = file_standard(vm, 1);
    rests(vm, in);
    if (!in->c && in->fd == 0) {
        file_read_back(in);
        in->c = stdin;
    }
    rests(vm, out);
    if (!out->c && out->fd == 1) {
        if (out->ops) (void)flush_own(vm, out, 0);
        out->c = stdout;
        out->each = SYS_OUT_WRITES;   /* each write goes on, to C's buffer: */
        out->left = 0;                /* file_put_slowly has them all */
        (void)write_waiting(vm, out);     /* what C will not take waits on, and the next write or flush tells */
    }
}
/* The descriptor of a file shared with C is where C and the program are:
   what C holds of the output is written, and what it read ahead of the
   input given back. -1 where the write fails. */
static int settle(VM *vm, OpenFile *f) {
    int r = 0;
    if (f->c == stdout) IN_FILE(vm, f, 1, r = fflush(stdout));
    if (f->c == stdin) sys_stdin_back();
    return r == 0 ? 0 : -1;
}

/* The bytes read ahead of the program are given back to a file that seeks,
   before a write to it, a seek, or another process that reads on from it. */
void file_read_back(OpenFile *f) {
    if (f->nin > f->in_at) (void)sys_lseek_fd(f->fd, -(int64_t)(f->nin - f->in_at), SEEK_CUR);
    f->in_at = f->nin = 0;
    f->turn++;
}
int64_t file_tell(VM *vm, OpenFile *f) {
    rests(vm, f);
    if (settle(vm, f) < 0) return -1;
    int64_t here = f->fd < 0 ? -1 : sys_lseek_fd(f->fd, 0, SEEK_CUR);
    return here < 0 ? -1 : here - (int64_t)(f->nin - f->in_at) + (int64_t)f->nout;
}
int file_seek(VM *vm, OpenFile *f, int64_t to) {
    if (f->fd < 0) { errno = EBADF; return -1; }
    if (to < 0) { errno = EINVAL; return -1; }
    if (file_flush(vm, f) < 0 || settle(vm, f) < 0) return -1;
    if (sys_lseek_fd(f->fd, to, SEEK_SET) < 0) return -1;
    f->in_at = f->nin = 0;
    f->turn++;
    return 0;
}
int64_t file_left(VM *vm, OpenFile *f) {
    rests(vm, f);
    if (f->fd < 0) return 0;
    if (settle(vm, f) < 0) return -1;
    int64_t here = sys_lseek_fd(f->fd, 0, SEEK_CUR);
    if (here < 0) return -1;
    int64_t end = sys_lseek_fd(f->fd, 0, SEEK_END);
    if (sys_lseek_fd(f->fd, here, SEEK_SET) != here || end < 0) return -1;
    return end - here + (int64_t)(f->nin - f->in_at);
}

/* what never could be written; the records that are under way are the context's */
static void ops_end(VM *vm, OpenFile *f) {
    if (!f->ops) return;
    IoOp *op = f->ops->first;
    if (op && f->ops->flies) { vm_let_go(vm, op->pin); op = op->behind; }
    for (IoOp *n; op; op = n) { n = op->behind; fiber_op_free(vm, op); }
    free(f->ops);
    f->ops = NULL;
}
void files_ops_end(VM *vm) {
    OpenFile *f;
    for (size_t i = 0; i < vm->shared->nfiles; i++) if ((f = vm_file(vm, i))) ops_end(vm, f);
}
static void file_freed(VM *vm, OpenFile *f) {
    ops_end(vm, f);
    free(f->path);
    free(f->out);
    free(f->in);
}
int file_close(VM *vm, OpenFile *f) {
    rests(vm, f);
    if (f->fd < 0) return 0;
    int r = file_flush(vm, f), e = errno;
    int fd = f->fd;
    if (fd < 0) return 0;   /* (another worker's fiber has closed it while this one waited for what was under way) */
    f->fd = -1;   /* closed to whoever comes while this waits: another worker's */
    if (fiber_close_fd(vm, fd) != 0 && r == 0) { r = -1; e = errno; }
    while (f->ops && f->ops->readers.op) fiber_hears(vm);   /* (which is over by that) */
    if (f->buffer) { vm_handle_free(vm, f->buffer - 1); vm_handle_free(vm, f->waiting - 1); vm_handle_free(vm, f->room - 1); }
    file_freed(vm, f);
    *f = (OpenFile){.fd = -1, .mode = f->mode, .turn = f->turn + 1};
    errno = e;
    return r;
}
void file_buffer(VM *vm, OpenFile *f, Value buffer, Value waiting, Value room) {
    if (f->fd < 0 || f->buffer) return;
    f->buffer = vm_handle_new(vm, buffer) + 1;
    f->waiting = vm_handle_new(vm, waiting) + 1;
    f->room = vm_handle_new(vm, room) + 1;
}
void files_shared(VM *vm) {
    OpenFile *f;
    for (size_t i = 3; i < vm->shared->nfiles; i++) {
        if (!(f = vm_file(vm, i)) || !f->buffer) continue;
        Value r = vm_handle_get(vm, f->room - 1);
        if (val_is_ptr(r) && obj_kind(val_ptr(r)) == K_REF) obj_set_field(vm, val_ptr(r), 0, mk_int(-1));
    }
}

/* What the VM and C's library hold for the standard output and error is
   written: before a message of the VM's, and before a process of the
   system's that shares them */
void files_flush_standard(VM *vm) {
    if (vm->shared->files[0]) { flush_own(vm, file_standard(vm, 1), 0); flush_own(vm, file_standard(vm, 2), 0); }
    fflush(stdout);
    fflush(stderr);
}
/* the ith file, where files_first has something to do with it: */
static OpenFile *concerned(VM *vm, size_t i, int how) {
    OpenFile *f = vm_file(vm, i);
    return f && f->fd >= 0 && (i < 3 || f->ops || how & FILES_STREAMS) ? f : NULL;
}
static int written(VM *vm, OpenFile *f, int how, int may) { return how & FILES_STREAMS ? flush(vm, f, may, 0) : flush_own(vm, f, may); }
/* The same among several workers once more, and with the scheduler's lock
   from here to the caller's end: what others gave while it was given back. Nothing is waited for but who writes
   a file in C, or reads one that is no pipe, terminal or socket, whose end may
   not come: and then all are looked at again. */
static void written_still(VM *vm, size_t n, int how) {
    OpenFile *f;
    for (size_t i = 1; i < n; i++) {
        if (!(f = concerned(vm, i, how))) continue;
        if (taken(vm, f) && (f->writes || sys_desc_kind(f->fd) < 2)) { rests(vm, f); i = 0; continue; }
        vm->own->keeps = 1;
        (void)written(vm, f, how, 1);
        vm->own->keeps = 0;
    }
}
int files_first(VM *vm, int prim, int how) {
    Fiber *me = vm->fiber;
    OpenFile *f;
    size_t n = how & FILES_STANDARD ? 3 : vm->shared->nfiles;
    int may = fiber_may_wait(vm), r;
    for (size_t i = fiber_came(vm) && !(how & FILES_ALL) ? me->settled : 1; may && i < n; i++) {
        me->settled = (uint32_t)i + 1;
        if ((f = concerned(vm, i, how)) && written(vm, f, how, 1) == 1 && (r = file_waits(vm, f, prim)) > 0) return r;
    }
    /* what others gave meanwhile goes behind what they gave before, and is no
       buffer's, which a child would write too; and where the fiber may not
       wait, the thread has not yet */
    for (size_t i = 1; i < n; i++) if ((f = concerned(vm, i, how))) (void)written(vm, f, how, may);
    if (worlds(vm)) written_still(vm, n, how);
    fflush(stdout);
    fflush(stderr);
    return 0;
}
void files_flush(VM *vm) {
    files_flush_standard(vm);
    OpenFile *f;
    for (size_t i = 3; i < vm->shared->nfiles; i++) if ((f = vm_file(vm, i))) (void)flush(vm, f, 0, 0);
}
/* What waits for f is written as far as that goes without a wait, and given
   up from there on */
static void file_last(VM *vm, OpenFile *f) {
    char *p = NULL;
    Obj *count = NULL;
    size_t n = stream_keeps(vm, f, &p, &count);
    int goes = !under_way(vm, f) && !(taken(vm, f) && f->writes);   /* (which goes on until the process is gone) */
    while (goes && f->ops && f->ops->first) goes = first_wrote(vm, f->ops, write_last(f, f->ops->first->data, (size_t)f->ops->first->n)) == 0;
    if (goes) goes = write_last(f, f->out, f->nout) == f->nout;
    if (goes && n) (void)write_last(f, p, n);
    f->nout = 0;
    if (n) obj_set_field(vm, count, 0, mk_imm(0));
}
/* The run ends, and no fiber runs any more. Where there are others than the
   one that ends it, one of them may be who reads what a file writes, so none
   is waited for: but the standard output and error, whose reader is another
   process as good as always, and a message cut short is worse than a slow
   one. After an end in order (files_end) not they either: what they had been
   given by then has gone. A file that is no pipe, socket or device waits for
   nobody, and is written whole. Nothing would raise the user's interrupt any
   more, which ends the process from here on. */
void files_last(VM *vm) {
    const Fibers *s = &vm->shared->sched;
    OpenFile *f;
    if (vm->fiber == s->first && !fibers_counted(vm).live) { files_flush(vm); return; }
    if (s->catches) sys_interrupt_leave(&vm->shared->workers->interrupt);
    if (!s->over) files_flush_standard(vm);
    fiber_hears_over(vm);
    for (size_t i = 1; i < vm->shared->nfiles; i++) {
        if (!(f = vm_file(vm, i)) || f->fd < 0) continue;
        if (f->c || sys_desc_kind(f->fd) < 2) (void)flush(vm, f, 0, 0); else file_last(vm, f);
    }
    fflush(stdout);
    fflush(stderr);
}
/* Where the run ends because C had no memory, which may be in the middle of
   a collection: what waits in the heap cannot be told from what lies there. */
void files_forget_heap(VM *vm) {
    OpenFile *f;
    for (size_t i = 0; i < vm->shared->nfiles; i++) if ((f = vm_file(vm, i))) f->buffer = 0;
}
void files_give_back(VM *vm) {
    OpenFile *f;
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        if (!(f = vm_file(vm, i)) || f->fd < 0) continue;
        (void)settle(vm, f);
        if (f->nin) file_read_back(f);
    }
}
/* The table of a VM that ends: its files closed, the standard ones left to
   the process. What waits in the heap was written by who ended the run. */
void files_release(VM *vm) {
    files_forget_heap(vm);
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        OpenFile *f = vm_file(vm, i);
        if (!f) continue;
        if (i < 3) { if (f->fd >= 0) flush_own(vm, f, 0); file_freed(vm, f); }
        else (void)file_close(vm, f);
    }
    for (int k = 0; k < FILE_BLOCKS; k++) { free(vm->shared->files[k]); vm->shared->files[k] = NULL; }
    vm->shared->nfiles = 0;
}

/* what was read ahead, at most n bytes of it */
static int64_t from_ahead(OpenFile *f, char *buf, int64_t n) {
    size_t k = f->nin - f->in_at;
    if (k > (size_t)n) k = (size_t)n;
    memcpy(buf, f->in + f->in_at, k);
    file_took(f, k);
    return (int64_t)k;
}
/* n bytes of what was read ahead are taken */
void file_took(OpenFile *f, size_t n) {
    f->turn++;
    f->in_at += n;
    if (f->in_at < f->nin) return;
    f->in_at = f->nin = 0;
    if (f->in_room > FILE_BUFFER) { free(f->in); f->in = NULL; f->in_room = 0; }
}
/* The standard input read while something waits to be written to the
   standard output: that is a question, for all the runtime knows, and has to
   be seen before its answer is waited for. A read that finds bytes waits for
   nobody, so it is tried first; a file is read for as long as the disk
   takes, and nobody types it. */
static int asked(const VM *vm, const OpenFile *f) {
    const OpenFile *out = file_standard(vm, 1);
    return f == file_standard(vm, 0) && (out->nout || out->c == stdout);   /* (C's buffer is not looked into) */
}
/* another worker reads it in C, or fibers wait for a read that is under way */
static inline int others_at(const VM *vm, const OpenFile *f) { return taken(vm, f) || (f->ops && f->ops->readers.op); }
/* the thread waits until neither is so: 0, or -1 where the user's interrupt
   came first */
static int others_read(VM *vm, const OpenFile *f, const volatile int *interrupt) {
    while (others_at(vm, f)) {
        if (interrupt && *interrupt) { errno = EINTR; return -1; }
        if (taken(vm, f)) rests(vm, f); else fiber_hears(vm);
    }
    return 0;
}
/* A read of the descriptor is one of the bytes behind those that were read ahead. So a reader who
   finds some takes them; and one who wants more than there are (file_more),
   which stay where they are, has nothing to read once others were at them: as
   *turn says, which is OpenFile.turn as he saw them. */
static inline int is_ahead(const OpenFile *f, const uint32_t *turn) { return turn ? f->turn != *turn : f->nin > f->in_at; }
static int64_t take_ahead(OpenFile *f, char *buf, int64_t n, const uint32_t *turn) { return turn ? FILE_AGAIN : from_ahead(f, buf, n); }
/* The next bytes of the file, at most n: from what was read ahead, else
   from the descriptor. The answer of sys_read_fd. */
static int64_t read_here(VM *vm, OpenFile *f, char *buf, int64_t n, const volatile int *interrupt, const uint32_t *turn) {
    for (;;) {
        rests(vm, f);
        if (!is_ahead(f, turn) && others_read(vm, f, interrupt) < 0) return -1;
        if (is_ahead(f, turn)) return take_ahead(f, buf, n, turn);
        if (f->nout) (void)file_flush(vm, f);   /* a file read and written */
        (void)settle(vm, f);
        if (others_at(vm, f) || is_ahead(f, turn)) continue;
        if (!asked(vm, f)) break;
        int64_t k = sys_try_fd(f->fd, buf, n, 0);
        if (k >= 0) { errno = 0; return k; }
        if (would_wait(errno) && sys_desc_kind(f->fd) > 1) (void)file_flush(vm, file_standard(vm, 1));
        if (!others_at(vm, f) && !is_ahead(f, turn)) break;
    }
    int64_t got;
    IN_FILE(vm, f, 0, got = sys_read_fd(f->fd, buf, n, interrupt));
    return got;
}
int64_t file_read(VM *vm, OpenFile *f, char *buf, int64_t n, const volatile int *interrupt) { return read_here(vm, f, buf, n, interrupt, NULL); }
/* the same by a fiber (fiber_may_wait), but FILE_WAITS where it has to wait
   for bytes, which it does by file_reads: also where another waits already,
   which was first. (Where the lock was given back to write a question, it looks
   once more: another may have read the answer.) */
static int64_t read_now(VM *vm, OpenFile *f, char *buf, int64_t n, const uint32_t *turn) {
    for (int told = 0;;) {
        rests(vm, f);
        if (is_ahead(f, turn)) return take_ahead(f, buf, n, turn);
        if (!f->ops || !f->ops->readers.op) {
            if (f->nout) (void)file_send(vm, f);
            (void)settle(vm, f);
            if (others_at(vm, f) || is_ahead(f, turn)) continue;
            if (vm->shared->sliced && sys_desc_kind(f->fd) == 0) return read_here(vm, f, buf, n, NULL, turn);
            int64_t k = sys_try_fd(f->fd, buf, n, 0);
            if (k >= 0) { errno = 0; return k; }
            int e = errno, kind = would_wait(e) ? sys_desc_kind(f->fd) : -1;
            if (kind == 0 && e == EAGAIN && fiber_fetches(vm)) {
                int64_t at = sys_lseek_fd(f->fd, 0, SEEK_CUR) + 1;
                if (at > 0 && at != f->fetched) { f->fetched = -at; return FILE_WAITS; }
            }
            if (kind < 2 || io_waits(fiber_io(vm), f->fd) != 1) return read_here(vm, f, buf, n, NULL, turn);
        }
        if (told || !asked(vm, f)) return FILE_WAITS;
        (void)file_send(vm, file_standard(vm, 1));
        if (!worlds(vm)) return FILE_WAITS;
        told = 1;
    }
}
int64_t file_read_now(VM *vm, OpenFile *f, char *buf, int64_t n) { return read_now(vm, f, buf, n, NULL); }
/* Room for n bytes more behind what was read ahead; NULL where there is no
   memory */
static char *ahead_room(OpenFile *f, size_t n) {
    if (f->in_at) { memmove(f->in, f->in + f->in_at, f->nin - f->in_at); f->nin -= f->in_at; f->in_at = 0; }
    if (!f->in || f->in_room - f->nin < n) {
        size_t room = f->in ? 2 * f->in_room : FILE_BUFFER;
        while (room - f->nin < n) room *= 2;
        char *in = realloc(f->in, room);
        if (!in) return NULL;
        f->in = in;
        f->in_room = room;
    }
    return f->in + f->nin;
}
/* the read that was under way is over, and what it brought is read ahead: 0,
   as where it only says that there is something to read, or has fetched it,
   which who waited for it reads; or, where that is nothing, FILE_ENDS, or FILE_FAILED of the
   errno where the read failed, but for a read that was taken back when nobody waited for it any more */
static int read_over(VM *vm, OpenFile *f) {
    IoOp *op = f->ops->readers.op;
    int fetched = op->offset >= 0;
    size_t k = fetched ? 0 : (size_t)op->moved;
    char *to = k ? ahead_room(f, k) : NULL;
    if (to) { memcpy(to, op->data, k); f->nin += k; }
    f->turn++;
    int r = to || fetched || op->ended == IO_CANCELLED || io_only_ready(op) ? 0
          : op->ended == IO_RAN && op->result < 0 ? FILE_FAILED((int)-op->result) : FILE_ENDS;
    f->ops->readers.op = NULL;
    fiber_op_free(vm, op);
    return r;
}
int file_reads(VM *vm, OpenFile *f, int prim, int64_t n) {
    struct FileOps *o = ops_of(vm, f);   /* (nobody else is at it: file_read_now, file_more) */
    if (!o->readers.op) {
        IoOp *op;
        if (f->fetched < 0) {
            f->fetched = -f->fetched;
            op = fiber_fetch(vm, f->fd, f->fetched - 1, n);
        } else {
            op = fiber_op(vm, IO_READ, 0);
            op->h = f->fd;
            op->room = op->n = n;
            op->how = IO_LAZY | IO_OR_READY;
        }
        o->readers.op = op;
        if (fiber_file_submits(vm, f, op)) return read_over(vm, f);
    }
    return fiber_waits_in(vm, prim, &o->readers, 0);
}
int file_ended(VM *vm) {
    int r = fiber_came(vm) ? vm->fiber->io_errno : 0;
    if (r >= 0) return 0;
    vm->fiber->io_errno = 0;
    return r;
}
/* More of the file read ahead: how much, 0 at the end, -1 and errno;
   FILE_WAITS as file_read_now gives it, where `may` lets it; FILE_AGAIN where
   others were at what is there, which is to be looked at again */
int64_t file_more(VM *vm, OpenFile *f, int may) {
    uint32_t turn = f->turn;
    if (!may) (void)others_read(vm, f, NULL);
    if (f->turn != turn) return FILE_AGAIN;
    /* (what is there was not enough, and it stays where it is: but among several
       workers others may take it, and give up its room, until the bytes are here) */
    char chunk[FILE_BUFFER], *to = worlds(vm) ? chunk : ahead_room(f, FILE_BUFFER);
    if (!to) return -1;
    int64_t k = may ? read_now(vm, f, to, FILE_BUFFER, &turn) : read_here(vm, f, to, FILE_BUFFER, NULL, &turn);
    if (k <= 0) return k;
    if (to == chunk) {
        if (!(to = ahead_room(f, (size_t)k))) return -1;
        memcpy(to, chunk, (size_t)k);
    }
    f->nin += (size_t)k;
    return k;
}

/* ---- PrimIO's entries that do not wait ---- */
int file_ready(VM *vm, OpenFile *f, int what) {
    rests(vm, f);
    if (!what) return sys_fd_tells(f->fd);
    if (what == 1) {
        if (f->nin > f->in_at) return 1;
        if (f->ops && f->ops->readers.op) return 0;   /* what comes is another's */
    } else if ((f->ops && f->ops->first) || behind_output(vm, f)) return 0;
    int events = what, r = sys_poll(&f->fd, &events, 1, 0, NULL);
    return r > 0 ? 1 : r;   /* (a descriptor in error is ready: the call says which) */
}
void file_asks(VM *vm, int fd) {
    const OpenFile *f = file_standard(vm, 0);
    if (f->fd == fd && asked(vm, f)) (void)file_send(vm, file_standard(vm, 1));
}
static int64_t try_write_kept(VM *vm, OpenFile *f, const char *p, size_t n) {
    OpenFile *before = f == file_standard(vm, 2) ? file_standard(vm, 1) : f;
    while (taken(vm, f) || taken(vm, before)) { rests(vm, f); rests(vm, before); }
    int ready = file_ready(vm, f, 2);
    if (ready < 0) return -1;
    if (!ready || (before->ops && before->ops->first)) { errno = EAGAIN; return -1; }
    if (before->c == stdout) {
        /* C's buffer is written by the thread, whatever is in it */
        if (flush_own(vm, before, 0) < 0) return -1;
        if (before == f) {
            size_t k;
            int r = 0;
            IN_FILE(vm, f, 1, { k = write_out(f, p, n < PIPE_ROOM ? n : PIPE_ROOM); if (k) r = fflush(stdout); });
            return k && r == 0 ? (int64_t)k : -1;
        }
    } else if (before->nout) {
        int e = own_now(before);
        if (before->nout && e == ENOSYS) (void)write_waiting(vm, before);
        if (before->nout) { errno = e == ENOSYS ? EIO : e; return -1; }
    }
    rests(vm, f);
    size_t k = write_now(f, p, n);
    int e = errno;
    /* a file on a disk makes nobody wait, though the system says it would */
    if (k < n && (e == ENOSYS || (e == EAGAIN && sys_desc_kind(f->fd) <= 1))) {
        size_t rest;
        IN_FILE(vm, f, 1, rest = write_out(f, p + k, n - k));
        k += rest;
        e = errno;
    }
    errno = e;
    return k || !n ? (int64_t)k : -1;
}
int64_t file_try_write(VM *vm, OpenFile *f, const char *p, size_t n, Obj *of) {
    Kept k = keep(vm, p, n, of);
    int64_t r = try_write_kept(vm, f, k.p, n);
    keep_no_more(vm, k);
    return r;
}

/* In the child of a fork, before which was written what the program had given
   by then (files_first): what others gave since is the parent's to go on
   with, and so is a write that failed, to try again. */
void files_alone(VM *vm) {
    OpenFile *f;
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        if (!(f = vm_file(vm, i)) || !f->busy) continue;
        f->busy = NULL;
        if (f->writes) f->nout = 0;
        left_again(f);
    }
}
size_t files_forked(VM *vm) {
    size_t n = 0;
    OpenFile *f;
    for (size_t i = 0; i < vm->shared->nfiles; i++) {
        if (!(f = vm_file(vm, i)) || !f->ops) continue;
        n += (size_t)f->ops->flies + (f->ops->readers.op != NULL);
        fiber_line_lost(vm, &f->ops->line);
        fiber_line_lost(vm, &f->ops->readers);
        ops_end(vm, f);
    }
    return n;
}
/* n bytes just read are given back, where the file seeks */
void file_unread(OpenFile *f, size_t n) {
    file_read_back(f);
    if (n) (void)sys_lseek_fd(f->fd, -(int64_t)n, SEEK_CUR);
}
