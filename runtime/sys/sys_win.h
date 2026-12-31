/* What runtime/sys/io_win.c, the completion port, asks of runtime/sys/sys_win.c beside
   what sys.h has for everybody: the sockets, processes and errors behind the
   numbers the layer gives out. For these two files alone. */
#ifndef RUNE_SYS_WIN_H
#define RUNE_SYS_WIN_H

#include "sys.h"

#include <winsock2.h>
#include <windows.h>

/* the socket of a number, or INVALID_SOCKET */
SOCKET sys_win_socket(int fd);
/* which giving of the number fd this is: another one once it was closed and
   given again */
unsigned sys_win_given(int fd);
/* A thread is to be in a call of fd that may wait, a read of it or a write to
   it: a number for sys_win_lets when it is through, or 0 where one is
   already. What is asked of a handle that is not overlapped waits until that
   is over: so whoever asks takes it, and nobody waits (sys_win.c, End). */
int sys_win_takes(int fd, int write);
void sys_win_lets(int taken);
/* fd is a pipe's end that a program reads and writes, and not overlapped: to
   read it no thread waits in the call, which would keep every write out, but
   takes what is there (sys_win_there: EAGAIN where that is nothing) now and
   then */
int sys_win_looks(int fd);
int64_t sys_win_there(int fd, char *buf, int64_t n);
/* a child's process, for the caller to close, or NULL and errno */
HANDLE sys_win_child(int64_t pid);
/* an error of Windows as an errno; and what a receive of at most n bytes on
   a socket gave, r bytes or SOCKET_ERROR and Winsock's error, as sys_net_recv
   says it */
int sys_win_errno(DWORD e);
int64_t sys_win_received(int fd, int r, int e, int64_t n);

#endif
