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
#include "sys/sys.h"
#include <errno.h>

/* as much as a block of a file system, and what C's stdio took */
#define FILE_BUFFER 4096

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
/* What could not be written stays where it waits, for the next try. */
static int write_waiting(OpenFile *f) {
    if (!f->nout) return 0;
    size_t k = write_out(f, f->out, f->nout);
    if (k < f->nout) memmove(f->out, f->out + k, f->nout - k);
    f->nout -= k;
    if (f->each == SYS_OUT_BLOCKS) f->left = FILE_BUFFER - f->nout;
    return f->nout ? -1 : 0;
}
static int flush_own(OpenFile *f) {
    if (write_waiting(f) < 0) return -1;
    return f->c == stdout && fflush(stdout) != 0 ? -1 : 0;
}
static int flush_stream(VM *vm, OpenFile *f) {
    if (!f->buffer) return 0;
    Value b = vm_handle_get(vm, f->buffer - 1), c = vm_handle_get(vm, f->waiting - 1);
    if (!val_is_ptr(b) || !val_is_ptr(c) || obj_kind(val_ptr(b)) != K_BYTES || obj_kind(val_ptr(c)) != K_REF) return 0;
    char *p = obj_bytes(val_ptr(b));
    int64_t n = val_imm(obj_field(val_ptr(c), 0));
    if (n <= 0 || (uint64_t)n > obj_length(val_ptr(b))) return 0;
    size_t k = write_out(f, p, (size_t)n);
    if (k < (size_t)n) memmove(p, p + k, (size_t)n - k);
    obj_set_field(vm, val_ptr(c), 0, mk_imm(n - (int64_t)k));
    return k < (size_t)n ? -1 : 0;
}
int file_flush(VM *vm, OpenFile *f) {
    if (f->fd < 0) return 0;
    int own = flush_own(f), e = errno, stream = flush_stream(vm, f);
    if (own < 0) errno = e;
    return own < 0 || stream < 0 ? -1 : 0;
}

/* A write that the buffer has no room for, or that the file does not
   buffer. The first one finds out which: a standard output that is a
   terminal is written at every newline, or at once (sys_out_mode); the
   standard error at once, what waits for the standard output before it. */
int file_put_slowly(VM *vm, OpenFile *f, const char *p, size_t n) {
    if (n == 0) return 0;
    if (f == file_standard(vm, 2)) {
        flush_own(file_standard(vm, 1));
        return write_out(f, p, n) == n ? 0 : -1;
    }
    if (f->c == stdout) return write_waiting(f) == 0 && write_out(f, p, n) == n ? 0 : -1;
    if (!f->out) {
        f->out = malloc(FILE_BUFFER);
        if (!f->out) return write_out(f, p, n) == n ? 0 : -1;
        f->each = f == file_standard(vm, 1) ? (uint8_t)sys_out_mode(f->fd) : SYS_OUT_BLOCKS;
        f->left = f->each == SYS_OUT_BLOCKS ? FILE_BUFFER : 0;
    }
    if (f->nout + n > FILE_BUFFER && flush_own(f) < 0) return -1;
    if (n >= FILE_BUFFER) return write_out(f, p, n) == n ? 0 : -1;
    memcpy(f->out + f->nout, p, n);
    f->nout += n;
    if (f->each == SYS_OUT_BLOCKS) f->left -= n;
    if (f->each == SYS_OUT_WRITES || (f->each == SYS_OUT_LINES && memchr(p, '\n', n))) return flush_own(f);
    return 0;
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
   other thread at the same file. */
void files_share(VM *vm) {
    OpenFile *in = file_standard(vm, 0), *out = file_standard(vm, 1);
    if (!in->c && in->fd == 0) {
        file_read_back(in);
        in->c = stdin;
    }
    if (!out->c && out->fd == 1) {
        out->c = stdout;
        out->each = SYS_OUT_WRITES;   /* each write goes on, to C's buffer: */
        out->left = 0;                /* file_put_slowly has them all */
        (void)write_waiting(out);     /* what C will not take waits on, and the next write or flush tells */
    }
}
/* The descriptor of a file shared with C is where C and the program are:
   what C holds of the output is written, and what it read ahead of the
   input given back. -1 where the write fails. */
static int settle(const OpenFile *f) {
    if (f->c == stdout) return fflush(stdout) == 0 ? 0 : -1;
    if (f->c == stdin) sys_stdin_back();
    return 0;
}

/* The bytes read ahead of the program are given back to a file that seeks,
   before a write to it, a seek, or another process that reads on from it. */
void file_read_back(OpenFile *f) {
    if (f->nin > f->in_at) (void)sys_lseek_fd(f->fd, -(int64_t)(f->nin - f->in_at), SEEK_CUR);
    f->in_at = f->nin = 0;
}
int64_t file_tell(const OpenFile *f) {
    if (settle(f) < 0) return -1;
    int64_t here = f->fd < 0 ? -1 : sys_lseek_fd(f->fd, 0, SEEK_CUR);
    return here < 0 ? -1 : here - (int64_t)(f->nin - f->in_at) + (int64_t)f->nout;
}
int file_seek(VM *vm, OpenFile *f, int64_t to) {
    if (f->fd < 0) { errno = EBADF; return -1; }
    if (to < 0) { errno = EINVAL; return -1; }
    if (file_flush(vm, f) < 0 || settle(f) < 0) return -1;
    if (sys_lseek_fd(f->fd, to, SEEK_SET) < 0) return -1;
    f->in_at = f->nin = 0;
    return 0;
}
int64_t file_left(const OpenFile *f) {
    if (f->fd < 0) return 0;
    if (settle(f) < 0) return -1;
    int64_t here = sys_lseek_fd(f->fd, 0, SEEK_CUR);
    if (here < 0) return -1;
    int64_t end = sys_lseek_fd(f->fd, 0, SEEK_END);
    if (sys_lseek_fd(f->fd, here, SEEK_SET) != here || end < 0) return -1;
    return end - here + (int64_t)(f->nin - f->in_at);
}

int file_close(VM *vm, OpenFile *f) {
    if (f->fd < 0) return 0;
    int r = file_flush(vm, f), e = errno;
    if (fiber_close_fd(vm, f->fd) != 0 && r == 0) { r = -1; e = errno; }
    if (f->buffer) { vm_handle_free(vm, f->buffer - 1); vm_handle_free(vm, f->waiting - 1); }
    free(f->path);
    free(f->out);
    free(f->in);
    *f = (OpenFile){.fd = -1, .mode = f->mode};
    errno = e;
    return r;
}
void file_buffer(VM *vm, OpenFile *f, Value buffer, Value waiting) {
    if (f->fd < 0 || f->buffer) return;
    f->buffer = vm_handle_new(vm, buffer) + 1;
    f->waiting = vm_handle_new(vm, waiting) + 1;
}

/* What the VM and C's library hold for the standard output and error is
   written: before a message of the VM's, and before a process of the
   system's that shares them */
void files_flush_standard(VM *vm) {
    if (vm->shared->files[0]) { flush_own(file_standard(vm, 1)); flush_own(file_standard(vm, 2)); }
    fflush(stdout);
    fflush(stderr);
}
void files_flush(VM *vm) {
    files_flush_standard(vm);
    OpenFile *f;
    for (size_t i = 3; i < vm->shared->nfiles; i++) if ((f = vm_file(vm, i))) (void)file_flush(vm, f);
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
        (void)settle(f);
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
        if (i < 3) { if (f->fd >= 0) flush_own(f); free(f->out); free(f->in); free(f->path); }
        else (void)file_close(vm, f);
    }
    for (int k = 0; k < FILE_BLOCKS; k++) { free(vm->shared->files[k]); vm->shared->files[k] = NULL; }
    vm->shared->nfiles = 0;
}

/* The next bytes of the file, at most n: from what was read ahead, else
   from the descriptor. The answer of sys_read_fd. */
int64_t file_read(VM *vm, OpenFile *f, char *buf, int64_t n, const volatile int *interrupt) {
    if (f->nin > f->in_at) {
        size_t k = f->nin - f->in_at;
        if (k > (size_t)n) k = (size_t)n;
        memcpy(buf, f->in + f->in_at, k);
        f->in_at += k;
        return (int64_t)k;
    }
    if (f->nout) (void)file_flush(vm, f);   /* a file read and written */
    (void)settle(f);
    return sys_read_fd(f->fd, buf, n, interrupt);
}
/* One byte, or -1 at the end or an error: reads ahead, for a line. */
int file_read_byte(VM *vm, OpenFile *f) {
    if (f->in_at == f->nin) {
        if (!f->in && !(f->in = malloc(FILE_BUFFER))) return -1;
        f->in_at = f->nin = 0;
        int64_t k = file_read(vm, f, f->in, FILE_BUFFER, NULL);
        if (k <= 0) return -1;
        f->nin = (size_t)k;
    }
    return (unsigned char)f->in[f->in_at++];
}
/* n bytes just read are given back, where the file seeks */
void file_unread(OpenFile *f, size_t n) {
    file_read_back(f);
    if (n) (void)sys_lseek_fd(f->fd, -(int64_t)n, SEEK_CUR);
}
