/* Operations that wait (io_backend.h), where the system has no backend of
   its own: io.c's calls in place, for each. */
#include "io_backend.h"

const IoBackend *const io_backends[] = { NULL };
