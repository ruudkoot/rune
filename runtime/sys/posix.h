/* The system's forms of what sys.h says in its own, for the two files of the
   POSIX layer that need them: sys_posix.c, which has them and makes the
   calls, and io_uring.c, which gives the kernel the same structures. */
#ifndef RUNE_POSIX_H
#define RUNE_POSIX_H

#include "sys.h"

#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/uio.h>

/* sys_file_kind's number of what has this mode */
int posix_kind(mode_t mode);
/* MSG_* for NET_MSG_*, of a receive and of a send */
int posix_recv_flags(int flags);
int posix_send_flags(int flags);

/* one message of sys_net_recvmsg's or sys_net_sendmsg's: m, and what it
   points to beside the bytes */
typedef struct {
    struct msghdr m;
    struct iovec iov;
    struct sockaddr_storage name;
    union { size_t align; char bytes[512]; } control;
} PosixMessage;
/* made ready to receive n bytes at most into buf; again before each call */
void posix_message_in(PosixMessage *x, char *buf, int64_t n);
/* what was received beside the bytes, in meta: its length, or -e. cap is 3 at
   least */
int posix_message_heard(PosixMessage *x, char *meta, int cap);
/* made ready to be sent from the socket h, but for the bytes (m.msg_iov), to
   the address and with the control records of meta: 0, or -e */
int posix_message_out(PosixMessage *x, int h, const char *meta, int mn);

#endif
