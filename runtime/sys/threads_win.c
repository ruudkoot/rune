/* The system's threads (sys.h) on Windows, made and ended as msvcrt has them:
   _endthreadex gives back what msvcrt keeps for the thread, and unwinds no
   frame. */
#include "sys/sys.h"

#include <errno.h>
#include <process.h>
#include <stdlib.h>
#include <windows.h>

struct SysThread {
    HANDLE thread;
    void (*run)(SysThread *self, void *arg);
    void *arg;
};

/* the system's threads begin with a stack of four bytes' alignment on a
   32-bit x86, and SSE wants sixteen */
__attribute__((force_align_arg_pointer))
static unsigned __stdcall begin(void *arg) {
    SysThread *t = arg;
    t->run(t, t->arg);
    return 0;
}

SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack) {
    SysThread *t = malloc(sizeof *t);
    if (!t) { errno = ENOMEM; return NULL; }
    t->run = run;
    t->arg = arg;
    t->thread = (HANDLE)_beginthreadex(NULL, (unsigned)stack, begin, t, STACK_SIZE_PARAM_IS_A_RESERVATION, NULL);
    if (t->thread) return t;
    int e = errno;
    free(t);
    errno = e;
    return NULL;
}

void sys_thread_exit(SysThread *self) {
    (void)self;
    _endthreadex(0);
}

void sys_thread_ends(SysThread *self) {
    CloseHandle(self->thread);
    free(self);
    _endthreadex(0);
}

int sys_thread_join(SysThread *t) {
    if (WaitForSingleObject(t->thread, INFINITE) != WAIT_OBJECT_0) { errno = EINVAL; return -1; }
    CloseHandle(t->thread);
    free(t);
    return 0;
}

void sys_thread_forget(SysThread *t) { free(t); }
void sys_thread_hears(SysThread *self) { (void)self; }   /* (the user's interrupt has a thread of its own) */
uint64_t sys_thread_me(void) { return 0; }
int sys_alert(uint64_t thread, void (*f)(void)) { (void)thread; (void)f; return 0; }   /* (a completion port is anybody's to look at) */
/* In no such call, it is told again. It waits here until the call has ended, and
   where the thread makes another at once until that has: one that has been
   told makes none */
int sys_thread_cut(SysThread *t) { CancelSynchronousIo(t->thread); return 1; }
void sys_thread_cuttable(int on) { (void)on; }
int sys_thread_began_with(void *mask, size_t n) { (void)mask; (void)n; return 0; }

struct SysLock { SRWLOCK l; };
struct SysCond { CONDITION_VARIABLE c; };

SysLock *sys_lock_new(void) {
    SysLock *l = malloc(sizeof *l);
    if (l) InitializeSRWLock(&l->l);
    return l;
}
void sys_lock_free(SysLock *l) { free(l); }
void sys_lock_take(SysLock *l) { AcquireSRWLockExclusive(&l->l); }
void sys_lock_give(SysLock *l) { ReleaseSRWLockExclusive(&l->l); }
void sys_thread_rests(void) { (void)SwitchToThread(); }
void sys_fence_others_asked(void) { }
int sys_fence_others(void) { FlushProcessWriteBuffers(); return 1; }

SysCond *sys_cond_new(void) {
    SysCond *c = malloc(sizeof *c);
    if (c) InitializeConditionVariable(&c->c);
    return c;
}
void sys_cond_free(SysCond *c) { free(c); }
void sys_cond_wait(SysCond *c, SysLock *l) { SleepConditionVariableSRW(&c->c, &l->l, INFINITE, 0); }
void sys_cond_signal(SysCond *c, int all) { if (all) WakeAllConditionVariable(&c->c); else WakeConditionVariable(&c->c); }

/* an event that is unset as its wait ends; the wait is by the system's tick */
struct SysBell { HANDLE event; };

SysBell *sys_bell_new(void) {
    SysBell *b = malloc(sizeof *b);
    if (!b) return NULL;
    b->event = CreateEventW(NULL, FALSE, FALSE, NULL);
    if (!b->event) { free(b); return NULL; }
    return b;
}
void sys_bell_free(SysBell *b) { if (b) { CloseHandle(b->event); free(b); } }
void sys_bell_ring(SysBell *b) {
    DWORD e = GetLastError();
    SetEvent(b->event);
    SetLastError(e);
}
int sys_bell_wait(SysBell *b, int64_t ns) {
    DWORD ms = ns < 0 ? INFINITE : ns / 1000000 >= 1000000000 ? 1000000000 : (DWORD)((ns + 999999) / 1000000);
    return WaitForSingleObject(b->event, ms) == WAIT_OBJECT_0;
}
