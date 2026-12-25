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

int sys_thread_join(SysThread *t) {
    if (WaitForSingleObject(t->thread, INFINITE) != WAIT_OBJECT_0) { errno = EINVAL; return -1; }
    CloseHandle(t->thread);
    free(t);
    return 0;
}
