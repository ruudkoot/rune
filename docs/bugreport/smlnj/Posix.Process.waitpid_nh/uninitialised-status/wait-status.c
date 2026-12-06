/* Supply known stack contents before libc's nonblocking wait. When a child
 * is ready, waitpid still writes its real status over this value. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <stdlib.h>
#include <sys/wait.h>

pid_t waitpid(pid_t pid, int *status, int options)
{
    pid_t (*real_waitpid)(pid_t, int *, int) = dlsym(RTLD_NEXT, "waitpid");
    if (real_waitpid == NULL)
        abort();

    const char *initial_status = getenv("WAITPID_INITIAL_STATUS");
    if (initial_status != NULL && status != NULL && (options & WNOHANG))
        *status = (int)strtol(initial_status, NULL, 0);

    return real_waitpid(pid, status, options);
}
