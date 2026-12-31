/* runevm --copies N: a program run N times at once, in N VMs of this one
   process, each on a thread of the system's, sharing nothing the runtime
   knows of. It is a test of the runtime's state (docs/runtime.md, The
   process's state),
   not a way to run a program: what one VM keeps in a variable of the
   process another finds there, and then an output or a count is not what it
   was, or the thread sanitizer (make vm-tsan) reports the access.

   Each copy goes from the command line to the end of its run by itself, as
   the process of one VM does, with a heap, a stack and compiled code of its
   own, and with standard files of its own where the options say so. They
   wait for each other before the first instruction, so that they do run at
   once. At the end their statuses and counts, which the program decides and
   no thread, must be the same. What is the process's by nature stays so:
   descriptors, the directory it is in, the environment, a child waited for. */
#include "copies.h"
#include "foreign.h"
#include "intinf.h"
#include "sys/sys.h"

#include <errno.h>

enum { INSTRUCTIONS, BYTES, OBJECTS, COLLECTIONS, MINORS, FULLS, PROMOTED, COUNTS };
static const char *const count_names[COUNTS] = {
    "instructions", "bytes", "objects", "collections", "minor", "full", "promoted"
};

typedef struct Copy {
    VMHost host;                 /* first: the VM knows its copy by it */
    const Copies *o;
    size_t *arrived;             /* the copies ready to run, or never to; an atomic */
    size_t index;
    SysThread *thread, *self;    /* the one thread, as its starter and as it knows it */
    int in, out;                 /* descriptors; -1: none of its own */
    int status, waited, ended;   /* ended: in order, by vm_exit */
    uint64_t counts[COUNTS];
    struct JitProgram *jit;      /* what is left of the VM for the thread that joins (vm_isa_release) */
} Copy;

/* The stack of a process's first thread, as the systems give it */
#define COPY_STACK ((size_t)8 << 20)

static void wait_for_all(Copy *c) {
    if (c->waited) return;
    c->waited = 1;
    __atomic_add_fetch(c->arrived, 1, __ATOMIC_SEQ_CST);
    while (__atomic_load_n(c->arrived, __ATOMIC_SEQ_CST) < c->o->n) sys_time_sleep(100);
}

/* a file of the copy's for one of its standard files */
static int copy_file(Copy *c, const char *path, int mode) {
    int fd = sys_open_file(path, mode);
    if (fd < 0) {
        char said[SYS_ERROR_MSG];
        sys_error_msg(errno, said, sizeof said);
        fprintf(stderr, "runevm: --copies: copy %zu: %s: %s\n", c->index, path, said);
    }
    return fd;
}

/* The VM is made and has its program: its standard files, where they are
   the copy's own */
static void copy_ready(VMHost *host, VM *vm) {
    Copy *c = (Copy *)host;
    char path[4096];
    c->in = copy_file(c, c->o->in ? c->o->in : "/dev/null", SYS_OPEN_READ);
    if (c->in < 0) vm_stop(vm, 2);
    file_standard(vm, 0)->fd = c->in;
    if (c->o->out) {
        snprintf(path, sizeof path, "%s.%zu", c->o->out, c->index);
        c->out = copy_file(c, path, SYS_OPEN_WRITE);
        if (c->out < 0) vm_stop(vm, 2);
        file_standard(vm, 1)->fd = c->out;
    }
    wait_for_all(c);
}

/* The run is over, on the copy's thread, which ends here */
static void copy_over(VMHost *host, VM *vm, int status, int ended) {
    Copy *c = (Copy *)host;
    c->status = status;
    c->ended = ended;
    Totals made = vm_totals(vm);
    c->counts[INSTRUCTIONS] = made.instructions;
    c->counts[BYTES] = made.bytes;
    c->counts[OBJECTS] = made.objects;
    c->counts[COLLECTIONS] = vm->shared->gc_count;
    c->counts[MINORS] = vm->gc.minors;
    c->counts[FULLS] = vm->gc.fulls;
    c->counts[PROMOTED] = vm->gc.promoted;
    c->jit = vm->shared->jit_program;
    /* its standard files, written by who ended the run */
    if (c->in >= 0) (void)sys_close_fd(c->in);
    const OpenFile *out = file_standard(vm, 1);
    if (c->out >= 0 && ((out->fd == c->out && out->nout) || sys_close_fd(c->out) != 0)) c->status = 2;
    /* a VM that was stopped where it was is as the error found it: left */
    if (ended && vm_destroy(vm)) foreign_abandon(vm->shared->foreign);
    wait_for_all(c);
    sys_thread_exit(c->self);
}

static void copy_thread(SysThread *self, void *arg) {
    Copy *c = arg;
    c->self = self;
    sys_thread_hears(self);
    c->status = c->o->run(&c->host, c->o->launch);   /* back only where nothing ran */
    wait_for_all(c);
}

static void tell(const Copy *c) {
    fprintf(stderr, "status %d%s", c->status, c->ended ? "" : ", not at its end");
    for (int k = 0; k < COUNTS; k++) fprintf(stderr, ", %llu %s", (unsigned long long)c->counts[k], count_names[k]);
    fputc('\n', stderr);
}

int copies_run(const Copies *o) {
    size_t arrived = 0, started = 0;
    Copy *copies = calloc(o->n, sizeof *copies);
    if (!copies) { fprintf(stderr, "runevm: out of memory (copies)\n"); return 2; }
    vm_intinf_prepare();
    for (; started < o->n; started++) {
        Copy *c = &copies[started];
        c->host.ready = copy_ready;
        c->host.over = copy_over;
        c->o = o;
        c->arrived = &arrived;
        c->index = started;
        c->in = c->out = -1;
        c->thread = sys_thread_start(copy_thread, c, COPY_STACK);
        if (!c->thread) {
            char said[SYS_ERROR_MSG];
            sys_error_msg(sys_errno(), said, sizeof said);
            fprintf(stderr, "runevm: --copies: no thread for copy %zu: %s\n", started, said);
            break;
        }
    }
    /* those that did not start do not come */
    if (started < o->n) __atomic_add_fetch(&arrived, o->n - started, __ATOMIC_SEQ_CST);
    for (size_t i = 0; i < started; i++) {
        sys_thread_join(copies[i].thread);
        vm_isa_release(copies[i].jit);
    }
    int alike = started == o->n, status = copies[0].status;
    for (size_t i = 1; i < started && alike; i++)
        alike = copies[i].status == status && copies[i].ended == copies[0].ended
             && memcmp(copies[i].counts, copies[0].counts, sizeof copies[0].counts) == 0;
    if (alike) {
        fprintf(stderr, "runevm: %zu copies alike: ", o->n);
        tell(&copies[0]);
    } else {
        fprintf(stderr, "runevm: the copies differ\n");
        for (size_t i = 0; i < started; i++) { fprintf(stderr, "runevm: copy %zu: ", i); tell(&copies[i]); }
        status = 2;
    }
    free(copies);
    return status;
}
