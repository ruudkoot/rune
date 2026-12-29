/* The monitor (fiber.h, preemption; docs/runtime.md, Fibers;
   docs/plans/concurrent-runtime/concurrent-runtime.md, D10): a thread of the
   runtime's that asks the worker for a turn each quantum, so that a fiber
   that computes does not keep the others from running. It runs no code of
   the program's and reads nothing of the VM: whether anyone waits for a turn
   the worker sees when it is asked (fiber_asked). What it writes is the
   request (vm_ask_turn).

   There is one from the program's first spawn on, where neither a slice is
   counted (--slice=N) nor --quantum=0 says otherwise. Where the system has
   no thread to give, fibers give way only where they do so themselves. While
   the worker sleeps for what comes from outside, a monitor that finds it so
   sleeps too, and the worker wakes it.

   Several workers do not say that they sleep, which would be a word that all
   of them write: the monitor asks their scheduler (sched_asleep), and each of
   them looks whether the monitor sleeps; so does one that is there for a
   fiber alone, of which the world has a count. One that takes no turn since it is
   in a call of foreign code is looked after (world_watch). */
#include "fiber.h"
#include "world.h"
#include "sys/sys.h"
#include <errno.h>
#include <stdlib.h>

struct Monitor {
    VM *vm;
    SysThread *thread;
    SysBell *bell;           /* that the thread is to look again: it is to end, or the worker is awake */
    int64_t quantum;         /* in nanoseconds */
    int over;                /* it is to end */
    const Sched *queues;     /* of several workers; NULL: there is one */
    int asleep;              /* that one sleeps: nobody to ask */
    int rests;               /* the monitor is about to sleep until the bell */
};
#define MONITOR_STACK ((size_t)256 << 10)
#define SEEN(place) __atomic_load_n(&(place), __ATOMIC_SEQ_CST)
#define TELL(place, v) __atomic_store_n(&(place), (v), __ATOMIC_SEQ_CST)

static int all_sleep(const Monitor *m) {
    return m->queues ? !SEEN(m->vm->shared->world->awake) && sched_asleep(m->queues) : SEEN(m->asleep);
}
static void watch(SysThread *self, void *arg) {
    Monitor *m = arg;
    (void)self;
    while (!SEEN(m->over)) {
        int64_t ns = m->quantum;
        if (all_sleep(m)) {
            /* said before it is asked again: either the worker finds that
               the bell is to be rung, or its waking is found here */
            TELL(m->rests, 1);
            if (all_sleep(m)) ns = -1;
        }
        int r = sys_bell_wait(m->bell, ns);
        TELL(m->rests, 0);
        if (r == -ENOSYS) return;
        /* a quantum went by. One request more is none where the last was not
           taken yet, as in a primitive that runs for long */
        if (r == 0) { if (m->queues) world_watch(m->vm); else vm_ask_turn(m->vm); }
    }
}

void fiber_monitor_start(VM *vm) {
    Fibers *s = &vm->shared->sched;
    TELL(s->monitored, 1);   /* (or it could not be, which is not tried at every spawn) */
    if (vm->shared->sliced || vm->shared->quantum <= 0) return;
    Monitor *m = calloc(1, sizeof *m);
    if (!m) return;
    m->vm = vm;
    m->quantum = 1000 * vm->shared->quantum;
    m->queues = worlds(vm) ? vm->shared->world->queues : NULL;
    m->bell = sys_bell_new();
    if (m->bell) m->thread = sys_thread_start(watch, m, MONITOR_STACK);
    if (m->thread) { TELL(s->monitor, m); return; }   /* (once it is whole: fiber_monitor) */
    sys_bell_free(m->bell);
    free(m);
}
void fiber_monitor_stop(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Monitor *m = s->monitor;
    s->monitor = NULL;
    s->monitored = 0;
    if (!m) return;
    TELL(m->over, 1);
    sys_bell_ring(m->bell);
    sys_thread_join(m->thread);
    sys_bell_free(m->bell);
    free(m);
}
void fiber_monitor_forked(VM *vm) {
    Fibers *s = &vm->shared->sched;
    Monitor *m = s->monitor;
    s->monitor = NULL;
    s->monitored = 0;
    if (!m) return;
    sys_thread_forget(m->thread);
    sys_bell_free(m->bell);   /* (this process's descriptors of it) */
    free(m);
}
void fiber_monitor_asleep(Monitor *m) { TELL(m->asleep, 1); }
void fiber_monitor_awake(Monitor *m) {
    TELL(m->asleep, 0);
    fiber_monitor_looks(m);
}
void fiber_monitor_looks(Monitor *m) { if (SEEN(m->rests)) sys_bell_ring(m->bell); }
