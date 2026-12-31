/* The race planted in bin/runevm-tsan-race (make vm-tsan), the VM of
   bin/runevm-tsan but for this file: a second thread reads the count of
   bytes allocated, which the program's thread writes at its allocations,
   and nothing orders the two. ThreadSanitizer must report it for every
   program that allocates, with one side in the runtime's own C: a build
   whose runtime were not instrumented would print nothing here, and a clean
   run of the other build would then say nothing (docs/testing.md, Tests of
   the concurrent runtime). The linker gives main.c this vm_run for the
   runtime's (--wrap). */
#include "vm.h"

#include <pthread.h>

int __real_vm_run(VM *vm);
int __wrap_vm_run(VM *vm);

extern uint64_t planted_race_seen;   /* not static: the compiler would drop the load with the store */
uint64_t planted_race_seen;

static void *reader(void *vm) {
    planted_race_seen = ((const VM *)vm)->bytes_allocated;
    return NULL;
}

int __wrap_vm_run(VM *vm) {
    pthread_t thread;
    if (pthread_create(&thread, NULL, reader, vm) != 0) vm_fatal(vm, "no thread for the planted race");
    int status = __real_vm_run(vm);
    /* joined after the run: before it, the reader would be ordered with
       every access of the program's thread that follows */
    pthread_join(thread, NULL);
    return status;
}
