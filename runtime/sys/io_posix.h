/* What the two backends of Linux share (io_backend.h): io_posix.c, which has
   epoll's and the list of both, and io_uring.c, the ring's, which waits for a
   descriptor to be ready where the ring has no operation of the kind. */
#ifndef RUNE_IO_POSIX_H
#define RUNE_IO_POSIX_H

#include "io_backend.h"

extern const IoBackend io_uring;
/* op, tried once by a call that does not wait: 1 where it is over, as
   op->result says */
int io_posix_try(IoOp *op);
/* a descriptor of the process, ready to be read once it has ended, or -1:
   before Linux 5.3, or where it is not allowed */
int io_posix_process(int pid);
/* how often one without is asked about, in ns */
enum { IO_POSIX_ASKS = 5000000 };
/* ThreadSanitizer runs a signal's handler once the thread comes to something
   that it knows, and of a call by its number (syscall) it knows nothing: one
   that comes just before the thread sleeps in such a call would not be run,
   nor end the sleep. So its build sleeps otherwise: 1 */
#if defined(__SANITIZE_THREAD__)
#define UNDER_TSAN 1
#elif defined(__has_feature)
#if __has_feature(thread_sanitizer)
#define UNDER_TSAN 1
#endif
#endif
#ifndef UNDER_TSAN
#define UNDER_TSAN 0
#endif

#endif
