/* The system's threads (sys.h) where there is no system: none. */
#include "sys/sys.h"

#include <errno.h>

SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack) {
    (void)run; (void)arg; (void)stack;
    errno = ENOSYS;
    return NULL;
}
void sys_thread_exit(SysThread *self) { (void)self; }
int sys_thread_join(SysThread *t) { (void)t; errno = ENOSYS; return -1; }
