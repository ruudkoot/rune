/* The system's threads (sys.h) on POSIX. A thread that ends itself goes back
   to where it began by a long jump, which unwinds nothing: pthread_exit
   would walk the frames of compiled code, which no unwinder knows. */
#if defined(__linux__)
#define _GNU_SOURCE   /* ppoll */
#endif
#define _POSIX_C_SOURCE 200809L
#include "sys/sys.h"

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <sched.h>
#include <setjmp.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/eventfd.h>
#include <sys/syscall.h>
#endif

struct SysThread {
    pthread_t thread;
    void (*run)(SysThread *self, void *arg);
    void *arg;
    jmp_buf begun;
    sigset_t before;   /* the signals held back where it was started */
    int alone;         /* nobody joins it: sys_thread_ends */
};

static __thread const SysThread *me;
int sys_thread_began_with(void *mask, size_t n) {
    if (!me || n != sizeof me->before) return 0;
    memcpy(mask, &me->before, n);
    return 1;
}

static void *begin(void *arg) {
    SysThread *t = arg;
    me = t;
    (void)sys_thread_stays(NULL, 0);
    if (setjmp(t->begun) == 0) t->run(t, t->arg);
    if (t->alone) free(t);
    return NULL;
}

SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack) {
    pthread_attr_t a;
    SysThread *t = malloc(sizeof *t);
    if (!t) { errno = ENOMEM; return NULL; }
    t->run = run;
    t->arg = arg;
    t->alone = 0;
    int e = pthread_attr_init(&a);
    if (e == 0) {
        e = pthread_attr_setstacksize(&a, stack);
        if (e == 0) {
            /* it begins with what this thread holds back: all of them, so
               that none comes to it before it could say so itself */
            sigset_t all;
            sigfillset(&all);
            pthread_sigmask(SIG_SETMASK, &all, &t->before);
            e = pthread_create(&t->thread, &a, begin, t);
            pthread_sigmask(SIG_SETMASK, &t->before, NULL);
        }
        pthread_attr_destroy(&a);
    }
    if (e == 0) return t;
    free(t);
    errno = e;
    return NULL;
}

void sys_thread_exit(SysThread *self) { longjmp(self->begun, 1); }
void sys_thread_ends(SysThread *self) {
    self->alone = 1;
    pthread_detach(pthread_self());
    longjmp(self->begun, 1);
}

int sys_thread_join(SysThread *t) {
    int e = pthread_join(t->thread, NULL);
    if (e != 0) { errno = e; return -1; }
    free(t);
    return 0;
}

void sys_thread_forget(SysThread *t) { free(t); }
void sys_thread_hears(SysThread *self) { pthread_sigmask(SIG_SETMASK, &self->before, NULL); }

/* SIGURG, which nobody misses: it is ignored where nobody asks for it, and
   is there for a socket's urgent data, which few programs want to hear of by a
   signal. One that does keeps it, and so do those that this one starts: a
   handler of ours is none of theirs */
uint64_t sys_thread_me(void) { return (uint64_t)(uintptr_t)pthread_self(); }
static void (*alerts)(void);   /* atomic */
static void alerted(int sig) {
    int e = errno;
    (void)sig;
    sys_alerted();
    __atomic_load_n(&alerts, __ATOMIC_SEQ_CST)();
    errno = e;
}
int sys_alert(uint64_t thread, void (*f)(void)) {
    struct sigaction a;
    if (sigaction(SIGURG, NULL, &a) != 0 || (a.sa_flags & SA_SIGINFO)) return 0;
    if (a.sa_handler == SIG_DFL) {
        __atomic_store_n(&alerts, f, __ATOMIC_SEQ_CST);
        a.sa_handler = alerted;
        a.sa_flags = SA_RESTART | SA_ONSTACK;   /* (foreign code may be on a small stack of its own, and have given the thread one for this) */
        sigemptyset(&a.sa_mask);
        if (sigaction(SIGURG, &a, NULL) != 0) return 0;
    } else if (a.sa_handler != alerted) return 0;
    return pthread_kill((pthread_t)(uintptr_t)thread, SIGURG) == 0;
}

/* The signal that ends a helper's call: its handler does nothing, and does not
   have the call made again. One that has no use of its own. A program that is
   executed has it back as it was, and foreign code that has set it for itself
   keeps it */
#if defined(SIGRTMAX)
#define CUTS (SIGRTMAX - 2)
static void cuts(int sig) { (void)sig; }
/* whether it is ours, or nobody's and is ours from now on */
static int cuts_ours(void) {
    struct sigaction a;
    if (sigaction(CUTS, NULL, &a) != 0 || (a.sa_flags & SA_SIGINFO)) return 0;
    if (a.sa_handler != SIG_DFL) return a.sa_handler == cuts;
    a.sa_handler = cuts;
    a.sa_flags = SA_ONSTACK;
    sigemptyset(&a.sa_mask);
    return sigaction(CUTS, &a, NULL) == 0;
}
int sys_thread_cut(SysThread *t) { return cuts_ours() && pthread_kill(t->thread, CUTS) == 0; }
void sys_thread_cuttable(int on) {
    sigset_t it;
    if (on && !cuts_ours()) return;
    sigemptyset(&it);
    sigaddset(&it, CUTS);
    pthread_sigmask(on ? SIG_UNBLOCK : SIG_BLOCK, &it, NULL);
}
#else
int sys_thread_cut(SysThread *t) { (void)t; return 0; }
void sys_thread_cuttable(int on) { (void)on; }
#endif

struct SysLock { pthread_mutex_t m; };
struct SysCond { pthread_cond_t c; };

SysLock *sys_lock_new(void) {
    SysLock *l = malloc(sizeof *l);
    if (l && pthread_mutex_init(&l->m, NULL) != 0) { free(l); l = NULL; }
    return l;
}
void sys_lock_free(SysLock *l) { if (l) { pthread_mutex_destroy(&l->m); free(l); } }
void sys_lock_take(SysLock *l) { pthread_mutex_lock(&l->m); }
void sys_lock_give(SysLock *l) { pthread_mutex_unlock(&l->m); }
void sys_thread_rests(void) { (void)sched_yield(); }

/* membarrier(2), of this process's threads alone (Linux 4.14), which costs an
   interrupt of each processor that runs one of them */
#if defined(__linux__) && defined(SYS_membarrier)
enum { FENCE_EXPEDITED = 1 << 3, FENCE_EXPEDITED_ASKED = 1 << 4 };
static int fences;   /* atomic: whether the system lets the process do it, the same whoever asks */
void sys_fence_others_asked(void) {
    int e = errno;
    __atomic_store_n(&fences, syscall(SYS_membarrier, FENCE_EXPEDITED_ASKED, 0, 0) == 0, __ATOMIC_RELAXED);
    errno = e;
}
int sys_fence_others(void) {
    int e = errno, done = __atomic_load_n(&fences, __ATOMIC_RELAXED) && syscall(SYS_membarrier, FENCE_EXPEDITED, 0, 0) == 0;
    errno = e;
    return done;
}
#else
void sys_fence_others_asked(void) { }
int sys_fence_others(void) { return 0; }
#endif

SysCond *sys_cond_new(void) {
    SysCond *c = malloc(sizeof *c);
    if (c && pthread_cond_init(&c->c, NULL) != 0) { free(c); c = NULL; }
    return c;
}
void sys_cond_free(SysCond *c) { if (c) { pthread_cond_destroy(&c->c); free(c); } }
void sys_cond_wait(SysCond *c, SysLock *l) { pthread_cond_wait(&c->c, &l->m); }
void sys_cond_signal(SysCond *c, int all) { if (all) pthread_cond_broadcast(&c->c); else pthread_cond_signal(&c->c); }

/* a descriptor to be read once the bell has rung: write is what a signal's
   handler may call, and poll what waits for a time */
struct SysBell { int in, out; };

SysBell *sys_bell_new(void) {
    SysBell *b = malloc(sizeof *b);
    if (!b) return NULL;
#if defined(__linux__)
    b->in = b->out = eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK);
    if (b->in < 0) { free(b); return NULL; }
#else
    int p[2];
    if (pipe(p) != 0) { free(b); return NULL; }
    for (int i = 0; i < 2; i++) {
        fcntl(p[i], F_SETFD, FD_CLOEXEC);
        fcntl(p[i], F_SETFL, O_NONBLOCK);
    }
    b->in = p[0];
    b->out = p[1];
#endif
    return b;
}
void sys_bell_free(SysBell *b) {
    if (!b) return;
    close(b->in);
    if (b->out != b->in) close(b->out);
    free(b);
}
void sys_bell_ring(SysBell *b) {
    static const uint64_t one = 1;
    int e = errno;
    /* a full pipe has rung already */
    while (write(b->out, &one, sizeof one) < 0 && errno == EINTR) { }
    errno = e;
}
int sys_bell_wait(SysBell *b, int64_t ns) {
    struct pollfd q;
    q.fd = b->in; q.events = POLLIN; q.revents = 0;
#if defined(__linux__)
    struct timespec t;
    t.tv_sec = (time_t)(ns / 1000000000);
    t.tv_nsec = (long)(ns % 1000000000);
    if (ns >= 0 && ns / 1000000000 > 1000000000) t.tv_sec = 1000000000;
    int k = ppoll(&q, 1, ns < 0 ? NULL : &t, NULL);
#else
    int k = poll(&q, 1, ns < 0 ? -1 : ns / 1000000 >= 1000000000 ? 1000000000 : (int)((ns + 999999) / 1000000));
#endif
    if (k < 0) return -errno;
    if (k == 0) return 0;
    char heard[64];
    while (read(b->in, heard, sizeof heard) == (ssize_t)sizeof heard) { }
    return 1;
}
