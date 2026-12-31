/* The system's threads (sys.h) where there is no system: none. */
#include "sys/sys.h"

#include <errno.h>
#include <stdlib.h>

SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack) {
    (void)run; (void)arg; (void)stack;
    errno = ENOSYS;
    return NULL;
}
void sys_thread_exit(SysThread *self) { (void)self; }
void sys_thread_ends(SysThread *self) { (void)self; }
int sys_thread_join(SysThread *t) { (void)t; errno = ENOSYS; return -1; }

void sys_thread_forget(SysThread *t) { (void)t; }
void sys_thread_hears(SysThread *self) { (void)self; }
uint64_t sys_thread_me(void) { return 0; }
int sys_alert(uint64_t thread, void (*f)(void)) { (void)thread; (void)f; return 0; }
int sys_thread_cut(SysThread *t) { (void)t; return 0; }
void sys_thread_cuttable(int on) { (void)on; }
int sys_thread_began_with(void *mask, size_t n) { (void)mask; (void)n; return 0; }

/* one thread, which waits for no other */
SysLock *sys_lock_new(void) { return malloc(1); }
void sys_lock_free(SysLock *l) { free(l); }
void sys_lock_take(SysLock *l) { (void)l; }
void sys_lock_give(SysLock *l) { (void)l; }
void sys_thread_rests(void) { }
void sys_fence_others_asked(void) { }
int sys_fence_others(void) { return 1; }   /* (there is no other) */
SysCond *sys_cond_new(void) { return malloc(1); }
void sys_cond_free(SysCond *c) { free(c); }
void sys_cond_wait(SysCond *c, SysLock *l) { (void)c; (void)l; }
void sys_cond_signal(SysCond *c, int all) { (void)c; (void)all; }
SysBell *sys_bell_new(void) { return malloc(1); }
void sys_bell_free(SysBell *b) { free(b); }
void sys_bell_ring(SysBell *b) { (void)b; }
int sys_bell_wait(SysBell *b, int64_t ns) { (void)b; (void)ns; return -ENOSYS; }
