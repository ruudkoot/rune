/* The system's threads (sys.h) on POSIX. A thread that ends itself goes back
   to where it began by a long jump, which unwinds nothing: pthread_exit
   would walk the frames of compiled code, which no unwinder knows. */
#include "sys/sys.h"

#include <errno.h>
#include <pthread.h>
#include <setjmp.h>
#include <stdlib.h>

struct SysThread {
    pthread_t thread;
    void (*run)(SysThread *self, void *arg);
    void *arg;
    jmp_buf begun;
};

static void *begin(void *arg) {
    SysThread *t = arg;
    if (setjmp(t->begun) == 0) t->run(t, t->arg);
    return NULL;
}

SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack) {
    pthread_attr_t a;
    SysThread *t = malloc(sizeof *t);
    if (!t) { errno = ENOMEM; return NULL; }
    t->run = run;
    t->arg = arg;
    int e = pthread_attr_init(&a);
    if (e == 0) {
        e = pthread_attr_setstacksize(&a, stack);
        if (e == 0) e = pthread_create(&t->thread, &a, begin, t);
        pthread_attr_destroy(&a);
    }
    if (e == 0) return t;
    free(t);
    errno = e;
    return NULL;
}

void sys_thread_exit(SysThread *self) { longjmp(self->begun, 1); }

int sys_thread_join(SysThread *t) {
    int e = pthread_join(t->thread, NULL);
    if (e != 0) { errno = e; return -1; }
    free(t);
    return 0;
}
