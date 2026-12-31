/* The system layer: what the primitives need from the operating system.
   The core VM is ISO C99; everything that is not lives behind this header,
   in sys_posix.c or, where POSIX is not available, in sys_none.c
   (`make vm SYS=none`), which fails every call with ENOSYS.

   A function that can fail returns a negative value, or NULL, and leaves the
   reason in sys_errno(), which is the calling thread's. A string a function
   returns as `char *` is malloc'd for the caller, who frees it; several come
   as one, each ended by a NUL, and a NUL after the last. No answer is left
   in a buffer of the layer's, so threads that call it do not disturb each
   other. What the layer keeps is the process's -- the tables behind the
   numbers it gives out, the terminal, who catches the interrupt -- and
   behind locks of its own (docs/runtime.md, The process's state). */
#ifndef RUNE_SYS_H
#define RUNE_SYS_H

#include <stdint.h>
#include <stddef.h>
#include <stdio.h>

/* Recover the operating system's arguments before option parsing. The layer
   owns any replacement storage until exit; 0, or -1 with sys_errno(). */
int sys_init_args(int *argc, char ***argv);

/* The last failure, as an errno value, and its text and name. */
int sys_errno(void);
void sys_set_errno(int e);
void sys_error_msg(int e, char *out, size_t n);
enum { SYS_ERROR_MSG = 1024 };          /* room for any of them */
const char *sys_error_name(int e);      /* a literal: "ENOENT"; "" when it has no name here */
int sys_error_of_name(const char *name); /* the number, or -1 */

/* Generic dynamic libraries. Names are length-delimited and contain no
   embedded NUL. Windows paths/text use the layer's WTF-8 conversions.
   Native call errors are captured separately before cleanup or conversion. */
void *sys_library_open(const char *path, size_t length);
/* The running program's own namespace, as a library sys_library_symbol and
   sys_library_close take: on POSIX dlopen(NULL), the executable and the
   libraries of global scope, which those sys_library_open opened are not;
   on Windows the executable and then every module loaded when a name is
   resolved, those included, none of them held; ENOSYS where there is no
   dynamic loader. */
void *sys_library_program(void);
void *sys_library_symbol(void *library, const char *name, size_t length);
int sys_library_close(void *library);
/* the thread's last failure of these four, asked for before another call; one
   that succeeds leaves C's errno as it was */
void sys_library_error(int *number, uint32_t *native, char *message, size_t capacity);
void sys_foreign_capture(int *number, uint32_t *native);

/* Time. Wall clock and processor time in microseconds. */
int64_t sys_time_now(void);
int64_t sys_time_user(void);
int64_t sys_time_sys(void);
void sys_time_sleep(int64_t microseconds);
/* Clocks for measuring the runtime itself (runevm --gc-log): a monotonic
   clock and the calling thread's processor time, in nanoseconds; 0 where
   the system has none. */
int64_t sys_clock_ns(void);
int64_t sys_thread_time_ns(void);
/* The process's memory in bytes: what is resident now, the most that has
   been resident, and the most address space it has held (Linux's VmPeak,
   Windows's peak commit); 0 for what the system does not say. */
void sys_mem_usage(uint64_t *resident, uint64_t *peak_resident, uint64_t *peak_virtual);

/* Broken-down time. parts[] is
   [second, minute, hour, day of month, month (0-11), year - 1900,
    day of week (0-6), day of year (0-365), daylight saving (-1, 0, 1)].
   sys_date_parts fills it from a time, and returns -1 on failure;
   sys_date_seconds does the reverse and normalises parts[] on the way, and
   returns INT64_MIN on failure, since -1 is the last second of 1969. */
int sys_date_parts(int64_t seconds, int local, int32_t parts[9]);
int64_t sys_date_seconds(int32_t parts[9], int local);
/* The offset of the local time zone from UTC in seconds, east of Greenwich. */
int sys_date_offset(int64_t seconds, int32_t *offset);
/* strftime; returns the length written, or -1. */
int sys_date_format(const char *format, const int32_t parts[9], int local, char *out, size_t n);

/* Files and directories. A function that returns int gives 0 or -1. */
int sys_mkdir(const char *path);
/* with the permissions of mode that the umask leaves; Windows has none */
int sys_mkdir_mode(const char *path, int mode);
int sys_rmdir(const char *path);
int sys_chdir(const char *path);
char *sys_getcwd(void);                 /* NULL on failure */
int sys_remove(const char *path);
int sys_rename(const char *from, const char *to);
int sys_access(const char *path, int read, int write, int exec);   /* 1, 0, or -1 */
/* The kind of a file: 0 regular, 1 directory, 2 symbolic link, 4 a named pipe,
   5 a socket, 6 a character device, 7 a block device, 3 any other; -1 on
   failure. sys_file_kind follows links, sys_link_kind does not. */
int sys_file_kind(const char *path);
int sys_link_kind(const char *path);
int64_t sys_file_size(const char *path);      /* -1 on failure */
/* how many bytes a file has from where it is read; -1 where there is no
   saying, as of a pipe */
int64_t sys_left(FILE *f);
int64_t sys_mod_time(const char *path);       /* seconds since the epoch, below 0 before it; INT64_MIN on failure */
int sys_set_time(const char *path, int64_t seconds, int now);
char *sys_read_link(const char *path);  /* NULL on failure */
char *sys_real_path(const char *path);  /* NULL on failure */
char *sys_tmp_name(void);               /* NULL on failure */
/* The device and inode of a file, which identify it. */
int sys_file_id(const char *path, int64_t *device, int64_t *inode);

/* Directories. A stream is an int; -1 means the call failed. */
int sys_open_dir(const char *path);
char *sys_read_dir(int dir);            /* NULL at the end and on failure */
int sys_rewind_dir(int dir);
int sys_close_dir(int dir);

/* fopen, for the files the core opens (TextIO and BinIO, the bytecode): a
   system whose paths are not those of the library translates them here.
   NULL on failure, with the reason in errno, as fopen leaves it. */
FILE *sys_fopen(const char *path, const char *mode);
/* The descriptor of a file for the VM's table (runtime/files.c), or -1 with
   the reason in errno. The first four are file_open's modes: to read; to
   write, made or emptied; to write at its end, where it is left; to read and
   to write, made where it is not there and kept as it is where it is
   (Haskell's ReadWriteMode). The last two are of a file that must be there
   and is kept as it is: to read and to write, and to write alone. */
enum { SYS_OPEN_READ = 0, SYS_OPEN_WRITE = 1, SYS_OPEN_APPEND = 2, SYS_OPEN_BOTH = 3, SYS_OPEN_UPDATE = 4, SYS_OPEN_REWRITE = 5 };
int sys_open_file(const char *path, int mode);
/* the flags of sys_openf that such a mode is made of, its permissions being
   0666 */
int sys_open_flags(int mode);
/* Write to a descriptor of that table; the number of bytes, or -1. A reader
   that has gone ends the program by SIGPIPE, as it does one that writes
   through C's streams, where sys_write_fd says EPIPE for a socket. */
int64_t sys_write_file(int fd, const char *buf, int64_t n);
/* When what a program writes to the standard output is to be written: in
   blocks, at every newline, or at once, as the system's C library has it */
enum { SYS_OUT_BLOCKS = 0, SYS_OUT_LINES = 1, SYS_OUT_WRITES = 2 };
int sys_out_mode(int fd);
/* What C's stdin read ahead of who read it is given back to its descriptor,
   where that is a file that seeks, and C reads on from there the next time.
   What it read of a pipe or a terminal stays C's. */
void sys_stdin_back(void);

/* I/O descriptors. The descriptor of an open file, which is what the two
   calls below take; -1 when there is none. */
int sys_fileno(FILE *file);
/* The kind of a descriptor: 0 file, 1 directory, 2 symbolic link,
   3 terminal, 4 pipe, 5 socket, 6 device; -1 on failure. */
int sys_desc_kind(int fd);
/* Wait until one of n descriptors is ready, for at most `microseconds` (a
   negative time waits without a limit). fds[] holds the descriptors and
   events[] their events, as bits: 1 read, 2 write, 4 urgent. On return
   events[] holds what happened of what was asked. A descriptor at its end, or
   that has failed, is ready to be read and to be written to; where neither was
   asked it ends no wait, and events[] says SYS_POLL_OVER. One that is not open
   is ready, for nothing. The number of ready descriptors, or -1:
   EINTR where the user's interrupt ended the wait, which the caller catches
   at *interrupt (sys_interrupt_catch; NULL: it does not); a wait another
   signal ends goes on with the time that is left. */
enum { SYS_POLL_OVER = 8 };
int sys_poll(const int *fds, int *events, int n, int64_t microseconds, const volatile int *interrupt);

/* The named constants of POSIX: errno values, signals, the flags of open,
   the bits of a file mode, and the rest. -1 when the name is not known. */
int64_t sys_const(const char *name);

/* Processes and their environment. A call that fails gives -1. */
int sys_fork(void);
/* fork where the system has none (Windows), or where runevm is given
   --emulate-fork: a second VM is started as `runevm --resume TOKEN` and
   handed this one's state (runtime/image.c). sys_has_fork says whether sys_fork
   is the system's own. sys_fork_start starts the child, gives it the
   descriptors and sockets and writes it this layer's own state (directory
   streams, close-on-exec), and returns the stream the core writes its
   image to, or NULL; sys_fork_finish closes that stream and returns the
   child's process, or -1, and the SysFork is the caller's, from the one
   call to the other on the same thread. In the child, sys_resume takes the TOKEN,
   rebuilds this layer's state and returns the stream the core's image is
   read from, or NULL. */
int sys_has_fork(void);
typedef struct { int64_t child; int pipe_held; } SysFork;
FILE *sys_fork_start(SysFork *f);
int64_t sys_fork_finish(const SysFork *f, FILE *image);
FILE *sys_resume(const char *token);
int sys_exec(const char *path, char *const argv[], char *const envp[], int search);
/* Wait for a child: out[] gets the process, then 0 exited, 1 signalled or
   2 stopped, then the status or the signal. */
int sys_waitpid(int64_t pid, int flags, int64_t out[3]);
/* Whether a child has ended, which stays to be waited for: 1, or 0 where it
   runs on; -1 where there is no such child. With wait, once it has. */
int sys_child_ended(int64_t pid, int wait);
/* Start a program as fork, dup2 and exec would, without the fork, which not
   every system has: fds[] are the descriptors that become its standard
   input, output and error (-1: this process's own), and search looks for
   the program on PATH. The process, or -1. A program that cannot be run is
   a child that exits with 126 where the child is forked first (POSIX), and
   -1 where the system knows at once (Windows). */
int64_t sys_spawn(const char *path, char *const argv[], char *const envp[], int search, const int fds[3]);
int sys_kill(int64_t pid, int signal);
/* What a test runner needs of its children (docs/plans/unit-testing.md,
   M2): sys_spawn with a directory to start in (NULL: this process's), a
   process group of its own (POSIX) or a job (Windows) when group is 1, the
   signals at their default actions when defaults is 1, and limits[] -- the
   bytes of address space, the seconds of processor time, the bytes of a
   file written and of a core dump, -1 leaving one as it is. Windows has a
   job's limits of memory and processor time and no others. */
int64_t sys_spawn_with(const char *path, char *const argv[], char *const envp[], int search, const int fds[3],
                       const char *dir, int group, int defaults, const int64_t limits[4]);
/* sys_waitpid (flags: bit 0 does not wait, and says 0 when nothing ended)
   that also says what the child cost: out[3] and out[4] its user and
   system processor time in microseconds, out[5] the most memory it held
   resident, in kilobytes (0 where the system does not say). */
int sys_wait_usage(int64_t pid, int flags, int64_t out[6]);
/* A signal to the child's process group (POSIX), or the end of its job
   (Windows, for a child sys_spawn_with started in a group; otherwise
   sys_kill). */
int sys_kill_group(int64_t pid, int signal);
/* What the system says of the machine and of what the process may use of it,
   for topo_read (topology.h), in one of two ways. Windows answers a call:
   it makes t with as much as what (TOPO_USABLE and the rest) asks for. The
   others fail with ENOSYS there and are asked for files, by the names and
   in the forms of Linux (TopoFiles): the text of one, malloc'd, or NULL.
   root is a directory they are beneath, "" the system's own. */
struct Topology;
int sys_topology(struct Topology *t, int what);
char *sys_topology_file(const char *root, const char *path);
/* The calling thread runs on the hardware threads of a set alone from here on
   (Topology.words words, by the system's numbers), or, where set is NULL, on
   those that the process had before any of its threads was held to a set. A
   thread that begins and a program that is started have those too, whichever
   thread starts them. 0, or -1: ENOSYS, no thread of this system's can be
   held so */
int sys_thread_stays(const uint64_t *set, size_t words);
int sys_alarm(int seconds);
/* what sys_alarm does once its time has come, now: the process ends as by
   SIGALRM, unless it was started to ignore that */
void sys_alarm_rings(void);
/* Until a signal has come that the program catches: not one of the runtime's
   own (sys_alert). interrupt is as in sys_poll. */
int sys_pause(const volatile int *interrupt);
/* End the process at once with the status, flushing nothing and running
   nothing registered to run at exit (Posix.Process.exit). */
void sys_exit_now(int status);
#ifdef RUNE_PCCOV
/* The coverage guard's VM (runtime/census/census.h): the map of a program
   of code_len bytes, and its positions, a line "pc\tfile\tline\tcol" for
   each entry of its line table; at exit, the map ORed into RUNE_PCCOV/map
   under a lock and the positions written into RUNE_PCCOV/positions, once */
void pccov_start(size_t code_len, char *positions, size_t positions_len);
void pccov_flush(void);
#endif
int64_t sys_getpid(void);
int64_t sys_getppid(void);
int64_t sys_getuid(void);
int64_t sys_geteuid(void);
int64_t sys_getgid(void);
int64_t sys_getegid(void);
int sys_setuid(int64_t uid);
int sys_setgid(int64_t gid);
int sys_getgroups(int64_t *out, int n);        /* how many, which n = 0 asks for alone, or -1: EINVAL where there are more than n */
char *sys_getlogin(void);
int64_t sys_getpgrp(void);
int64_t sys_setsid(void);
int sys_setpgid(int64_t pid, int64_t pgid);
/* the five strings of uname */
char *sys_uname(void);
int sys_times(int64_t out[5]);                 /* elapsed, user, system, child user, child system */
char *sys_environ(void);                 /* the variables */
char *sys_ctermid(void);
char *sys_ttyname(int fd);
int sys_isatty(int fd);
int64_t sys_sysconf(const char *name);

/* Descriptors, as the numbers the system gives them rather than the handles
   of the VM's table. A call that fails gives -1. */
int sys_openf(const char *path, int flags, int mode);
/* The same and sys_open_file, for a thread that is not to wait for who opens
   the other end of a pipe, nor for a device: -2 where they might, and nothing is
   done then. Of a file, a directory and what is not there they are those two, and
   everywhere on a system whose opens wait for nobody. */
int sys_openf_now(const char *path, int flags, int mode);
int sys_open_file_now(const char *path, int mode);
int sys_close_fd(int fd);
int sys_dup(int fd);
int sys_dup2(int fd, int to);
int sys_pipe(int out[2]);
/* The same, where the reading end (kept & 1), the writing end (2) or both
   are for this process alone and never given to a child: on Windows an
   operation that waits (io_ops.h) on such an end takes no thread. */
int sys_pipe_kept(int out[2], int kept);
/* Read into buf, or write from it; the number of bytes, or -1. A read of a
   terminal is ended by the user's interrupt, EINTR, where the caller
   catches it at *interrupt (sys_poll). */
int64_t sys_read_fd(int fd, char *buf, int64_t n, const volatile int *interrupt);
int64_t sys_write_fd(int fd, const char *buf, int64_t n);
/* the same at an offset in a file, which leaves the descriptor's own
   position where it is */
int64_t sys_pread_fd(int fd, char *buf, int64_t n, int64_t offset);
int64_t sys_pwrite_fd(int fd, const char *buf, int64_t n, int64_t offset);
/* One read or write of a pipe, a terminal or a device that does not wait,
   whatever the descriptor's mode, which others may share: EAGAIN where it
   would. ENOSYS where the system has no such call (Windows). */
int64_t sys_try_fd(int fd, char *buf, int64_t n, int write);
/* The same for a write as the process ends: Windows has a way for that, which
   changes the mode of a pipe's end for as long as the write takes, though
   another process may have that end too, but never of descriptors 0 to 2,
   which are asked for their room alone. No other thread may be in a call for
   the descriptor. As sys_write_fd where nothing can be told. */
int64_t sys_last_fd(int fd, const char *buf, int64_t n);
/* What can be told of a descriptor without a wait: 0 nothing, 1 whether it
   can be read, by sys_poll, 3 that and whether it can be written to. No call
   of the system where it can tell of all. */
int sys_fd_tells(int fd);
int64_t sys_lseek_fd(int fd, int64_t offset, int whence);
int sys_fsync(int fd);
int sys_fcntl(int fd, int command, int argument);
/* fcntl with a struct flock, and what that is afterwards. While *cut (NULL: for
   good) is 0 it goes on after a signal (io_ops.h, io_cut). And the same for a
   thread that is not to wait for another process: -2 where that holds some of
   the range, which out then has from the file's start on, where F_SETLKW is to
   wait for it whatever becomes of the descriptor's place and the file's end. */
int sys_lock(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5], const volatile int *cut);
int sys_lock_now(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5]);
int sys_pathconf(const char *path, int fd, const char *name, int64_t *out);
int sys_utime(const char *path, int64_t access, int64_t modification);
/* the terminal: sys_nccs () control characters; the arrays hold 6 + that */
int sys_nccs(void);
int sys_tcgetattr(int fd, int64_t *out);
/* sys_tcsetattr: with `drained` the caller has waited until what was written
   to the terminal is out (sys_tcop's 0), and nothing waits here. sys_tcop: a
   helper's `cut` (io_cut) ends it, EINTR; else NULL. sys_tty_waits: whether a
   call on the terminal may wait for its output or for another's write to it,
   and may be made by another thread: 0 where it cannot wait, or fails, or stops
   the process, which is not of the terminal's foreground. The last is done by
   then: a thread that holds the signal back would go on in it */
int sys_tcsetattr(int fd, int action, const int64_t *in, int drained);
int64_t sys_tcop(int op, int fd, int64_t argument, const volatile int *cut);
int sys_tty_waits(int fd);
/* sockets: SO_LINGER, FIONREAD and sockatmark */
int sys_linger(int fd, int set, int *seconds);
int sys_socket_query(int fd, int what);
int sys_ftruncate(int fd, int64_t length);
/* The fields of stat: kind, mode, inode, device, links, user, group, size,
   access time, modification time, change time. */
int sys_stat_of(const char *path, int follow, int fd, int64_t out[11]);
int sys_chmod(const char *path, int fd, int mode);
int sys_chown(const char *path, int fd, int64_t uid, int64_t gid);
int sys_link(const char *from, const char *to);
int sys_symlink(const char *from, const char *to);
int sys_mkfifo(const char *path, int mode);
int sys_umask(int mask);
/* A user: the name, the home and the shell, the ids in out[]; and a group:
   the name, then its members, the number in *id. NULL with the error
   cleared where there is none. */
char *sys_getpw(const char *name, int64_t uid, int64_t out[2]);
char *sys_getgr(const char *name, int64_t gid, int64_t *id);

/* Sockets. An address is the bytes of a sockaddr, which the library keeps
   as a string, and which a call that gives one writes into the caller's
   SysAddr; a call that fails gives -1. */
typedef struct { int length; char bytes[128]; } SysAddr;
int sys_socket(int domain, int type, int protocol);
int sys_socketpair(int domain, int type, int protocol, int out[2]);
int sys_bind(int fd, const char *addr, int n);
int sys_connect(int fd, const char *addr, int n);
int sys_listen(int fd, int backlog);
int sys_accept(int fd);
int64_t sys_send(int fd, const char *buf, int64_t n, int flags);
int64_t sys_sendto(int fd, const char *buf, int64_t n, int flags, const char *addr, int addrlen);
int64_t sys_recv(int fd, char *buf, int64_t n, int flags);
int64_t sys_recvfrom(int fd, char *buf, int64_t n, int flags, SysAddr *from);
int sys_shutdown(int fd, int how);
int sys_sock_name(int fd, SysAddr *addr);       /* getsockname */
int sys_sock_peer(int fd, SysAddr *addr);       /* getpeername */
int sys_getsockopt(int fd, int level, int name);
int sys_setsockopt(int fd, int level, int name, int value);
/* Building and taking apart the addresses. */
int sys_inet_addr(const char *host, int port, SysAddr *addr);
int sys_inet6_addr(const char *host, int port, SysAddr *addr);
int sys_unix_addr(const char *path, SysAddr *addr);
int sys_addr_family(const char *addr, int n);
/* The host of an INET address, dotted, and its port; NULL when it is not one. */
char *sys_inet_parts(const char *addr, int n, int *port);
char *sys_inet6_parts(const char *addr, int n, int *port);
char *sys_unix_path(const char *addr, int n);
/* The databases: an entry's strings, nothing cut short, and NULL when there
   is none. */
char *sys_host_byname(const char *name);
char *sys_host_byaddr(const char *dotted);
char *sys_hostname(void);
char *sys_proto_byname(const char *name);
char *sys_proto_bynumber(int number);
char *sys_serv_byname(const char *name, const char *protocol);
char *sys_serv_byport(int port, const char *protocol);

/* The structure Windows (lib/basis/windows.sml): Windows' own, which every
   other system fails with ENOSYS. A key of the registry is a number, the
   seven at its roots 0 to 6; a failure is -1 or NULL, and a lookup that
   finds nothing is NULL with the error cleared. */
int sys_win_reg_open(int key, const char *name, int access, int create, int64_t out[2]);
int sys_win_reg_close(int key);
int sys_win_reg_delete(int key, const char *name, int value);
char *sys_win_reg_enum(int key, int index, int value);
/* a value's bytes, its type in *type and its length in *length (-1: none) */
char *sys_win_reg_query(int key, const char *name, int *type, int64_t *length);
int sys_win_reg_set(int key, const char *name, int type, const char *data, int64_t length);
char *sys_win_config(int what);
/* major, minor, build and platform in out[], and the service pack */
char *sys_win_version(int64_t out[4]);
/* the name of the volume and of its file system, one after the other; the
   serial and the longest name in out[] */
char *sys_win_volume(const char *root, int64_t out[2]);
char *sys_win_find_executable(const char *name);
int sys_win_shell_execute(const char *file, const char *arg, int document);
int64_t sys_win_spawn(const char *command, const char *arg, const int fds[3]);
/* 1, and the code the child ended with; 0: it has not, where nohang; -1 */
int sys_win_wait(int64_t pid, int nohang, int64_t *code);
int sys_win_dde_start(const char *service, const char *topic);
int sys_win_dde_execute(int info, const char *command, int retries, int64_t delay_ms);
int sys_win_dde_stop(int info);

/* Processes. */
int sys_system(const char *command);            /* the exit status, or -1 */
/* NULL with sys_errno() cleared when absent, NULL with an error on failure. */
char *sys_getenv(const char *name);
/* a variable taken out of what the program and its children see */
void sys_unsetenv(const char *name);

/* Executable memory, for the code a JIT makes (runtime/register; docs/plans/jit.md).
   sys_code_alloc gives size bytes, page-aligned, readable and writable, or
   NULL; sys_code_protect makes them executable and no longer writable
   (executable 1), or writable again (0), and gives 0 on failure;
   sys_code_flush is what a machine needs between writing code and running
   it (its instruction cache), and nothing on x86; sys_code_free gives the
   memory back; sys_code_page is the page, the unit sys_code_protect works
   in, so that a caller can protect the pages it wrote alone. sys_none
   fails the first with ENOSYS.

   sys_code_twice gives the memory two addresses in place of a protection
   that changes: what it returns is readable and executable, and *write is
   the same memory readable and writable, each so from the first to the
   last, so that code is added while other code there runs. at, where it is
   not NULL, is where the first is to be: size bytes of this process's at a
   page, whose place it takes. NULL where the system refuses it -- a
   sandbox, an at that can be nothing else (Windows) -- or has no such thing
   (sys_none, a POSIX system other than Linux), at as it was.
   The memory is a child's of sys_fork too, which would write the parent's
   code: sys_code_twice_again, called in the child before it writes, gives
   it a copy of its own at both addresses, of the bytes below low and from
   high on, and 0 where it cannot, after which the child is to write
   nothing there. sys_code_twice_free gives both mappings back. */
void *sys_code_twice(size_t size, void *at, void **write);
int sys_code_twice_again(void *code, void *write, size_t size, size_t low, size_t high);
void sys_code_twice_free(void *code, void *write, size_t size);
void *sys_code_alloc(size_t size);
size_t sys_code_page(void);
int sys_code_protect(void *code, size_t size, int executable);
void sys_code_flush(void *code, size_t size);
void sys_code_free(void *code, size_t size);
/* A profiler's marker (runevm --jit-dump; perf's jitdump): the first page
   of the file at path mapped executable and left so, which a profiler
   that watches the process's mappings (perf record) sees, and so learns
   of the file. 0, or -1 and the error (ENOSYS where there are no such
   mappings to watch: Windows and sys_none). */
int sys_code_marker(const char *path);

/* Interrupts (docs/runtime.md, Interrupts; the incremental roadmap's D11):
   from now on, the user's interrupt -- SIGINT, Ctrl-C at a console -- sets
   bit 1 of *flag instead of ending the process, and the VM raises an
   exception where it next polls the flag; a wait it comes during ends,
   EINTR, where the caller gives the wait the flag (sys_poll). It also makes
   *limit and *alloc 0, after the flag (NULL: nothing): words that code
   compares with on its way, which then finds the interrupt where it would
   otherwise poll for it (runtime/register's compiled code: the limit of its
   room checks, VM.stack_room, performance M6; and of its allocations,
   VM.alloc_limit, which native code's loops that allocate take for their
   poll, ir-and-optimization D30 B). Then it calls tell(who), which wakes a
   thread that sleeps with nothing to run (io_wake), and does nothing that a
   signal's handler may not. Every flag that catches it is told, from
   whichever thread the interrupt comes on, so the words are changed as
   atomics. 0, or -1 and the error (ENOSYS in sys_none, which has no
   interrupt).
   sys_interrupt_leave: *flag catches it no more, and nothing writes the
   three words or calls tell once the call is back; the interrupt ends the process again
   when no flag catches it. */
int sys_interrupt_catch(volatile int *flag, volatile uintptr_t *limit, volatile uintptr_t *alloc, void (*tell)(void *), void *who);
void sys_interrupt_leave(volatile int *flag);
/* what the interrupt is where nothing catches it, now: the end of the
   process, unless that was started to ignore it */
void sys_interrupt_rings(void);
/* An interrupt from another process on Windows, which has no SIGINT to
   send one (docs/repl.md; the REPL roadmap's M13): sys_event_new makes an
   event a child inherits, by its handle's number, and sys_event_set sets
   it; a process that catches the interrupt watches the events the
   variables RUNE_INTERRUPT_EVENT and JPY_INTERRUPT_EVENT (Jupyter's) name
   by number, and each that is set is the user's interrupt. -1 and ENOSYS
   where there are none (POSIX has SIGINT). */
int64_t sys_event_new(void);
int sys_event_set(int64_t handle);
/* A child attached to a fresh controlling pseudo-terminal (POSIX) or
   pseudoconsole (Windows). Dimensions are 1..32767. On success return its
   pid and out = {read descriptor, write descriptor, opaque session token}.
   The descriptors belong to the session; close it with sys_pty_close.
   Resize preserves the child and notifies its terminal. Close discards
   unread bytes and disconnects the terminal; wait/reap the child separately.
   No environment is inherited when envp is an explicit empty array.
   sys_none and Windows without ConPTY return -1/ENOSYS. */
int64_t sys_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *dir,
                      int columns, int rows, int out[3]);
int sys_pty_resize(int token, int columns, int rows);
int sys_pty_close(int token);
/* n bytes of the system's randomness at out: 0, or -1 and the error */
int sys_random(void *out, size_t n);

/* The terminal of a program that edits what is typed (Terminal;
   docs/plans/repl.md, D4 and D5), named by descriptors: in, where keys are
   read, and out, where the program draws.
   sys_term_size: the columns and rows of the window, 0 or -1.
   sys_term_resizes: how many times the window has changed its size since
   the first call, which starts the count (SIGWINCH; a console's size
   records, which sys_term_read reads); -1 where it cannot be counted.
   sys_term_enter: in's terminal in raw mode -- every byte as it is typed,
   no echo, no signal from a key, output still translated (\n is \r\n);
   on Windows, the console's records with VT input. What the terminal was
   is saved by the first call, by the first after it was put back, and by one
   for another terminal, which puts the one before it back. undo (n bytes) is
   what to write to out to take back what the program turned on itself
   (bracketed paste, a hidden cursor), written when the terminal is put back:
   by sys_term_leave, at exit, at a fatal error, and at the signals that end
   the process (SIGTERM, SIGHUP, SIGQUIT), all safe in a signal handler, which
   waits for nothing. A stop
   (SIGTSTP) puts it back and a continue (SIGCONT) raw again, counted as a
   resize, since the screen may have changed meanwhile. With quiet, the
   terminal is not raw but quiet: nothing echoed and keys kept for the next
   read, while keys still make their signals (Ctrl-C) and lines are not
   edited -- what a REPL wants while the code it runs may be interrupted --
   and put back in all the same ways. 0, or -1 and the error (ENOTTY;
   ENOTSUP from a console that has no VT input).
   sys_term_leave: the terminal as it was, and undo written; 0 or -1.
   Both wait until what was written to the terminal is out, and to write undo.
   For a caller that has another thread do that, sys_term_enter has `drained`,
   as sys_tcsetattr has it; and sys_term_leaving says of a terminal that is to
   be put back which it is and what is to be written where (1; 0: there is
   none, or nothing waits), sys_term_undo writes it and waits, and `how` of
   sys_term_leave is then TERM_WRITTEN. TERM_AT_ONCE waits for nothing: undo is
   written if there is room for it (sys_term_undo was ended before its time).
   sys_term_read: at most n bytes typed, as UTF-8, waiting at most ms
   milliseconds (-1: as long as it takes); 0 when the time is up or a
   resize or the user's interrupt ended the wait, -2 at the end of the
   input, -1 and the error. interrupt is as in sys_poll. With ms 0 a resize
   is told from nothing: TERM_RESIZED.
   sys_term_resize_fd: what can be read once the window has another size, for
   who waits by itself for that and for in; -1 where no resizes are counted, -2
   where only sys_term_read finds them. */
int sys_term_size(int fd, int *cols, int *rows);
int64_t sys_term_resizes(void);
enum { TERM_UNDO = 256, TERM_WAITS = 0, TERM_WRITTEN = 1, TERM_AT_ONCE = 2, TERM_RESIZED = -3 };
int sys_term_enter(int in, int out, const char *undo, int64_t n, int quiet, int drained);
int sys_term_leaving(int *in, int *out, char undo[TERM_UNDO], int64_t *n);
int sys_term_undo(int in, int out, const char *undo, int64_t n, const volatile int *cut);
int sys_term_leave(int how);
int sys_term_resize_fd(void);
int64_t sys_term_read(int in, char *buf, int64_t n, int64_t ms, const volatile int *interrupt);

/* Memory for the heap (runtime/gc/chunk.c): sys_mem_reserve gives size
   bytes at an address aligned to align (a power of two, a multiple of the
   page), readable and writable, or NULL; size is a multiple of align. It
   asks for the bytes at hint first, where they are aligned when hint is
   (the end of the last block: a heap's blocks come out side by side, as
   GHC's do), and makes room for the alignment only when they come back
   elsewhere (docs/plans/garbage-collector-v2.md, D10). sys_mem_release
   gives them back. */
void *sys_mem_reserve(size_t size, size_t align, void *hint);
void sys_mem_release(void *p, size_t size);
/* A range of address space of size bytes, aligned to align, that is no
   memory until a part of it is committed, whole pages of it, which are then
   readable, writable and zero; decommitted, a part is given back and stays
   the range's (runtime/gc/nursery.c). sys_range_reserve gives NULL where the
   system has no such range, or not one so large; sys_range_commit 0 where it
   will not give the memory; sys_range_decommit 0 where the system would not
   take it back, and what is there is not known: that part is not to be
   committed again. sys_range_release gives the range back whole. */
void *sys_range_reserve(size_t size, size_t align);
int sys_range_commit(void *p, size_t size);
int sys_range_decommit(void *p, size_t size);
void sys_range_release(void *p, size_t size);
/* Memory the heap has: the system asked to use its huge pages for it, where
   it takes such advice; what it does not is as it was. */
void sys_mem_huge(void *p, size_t size);

/* Shared memory-mapped file regions (M1 of docs/plans/lib/sqlite.md).
   Handles are small non-negative ints indexing a bounded table, which is
   the caller's (VMShared.shm): NULL before its first region, and given back with
   what is still mapped by sys_shm_free. Negative return values report
   failure with sys_errno() set. A region lies within its file, else EINVAL:
   what is mapped past the end of a file can be named and not touched
   (SIGBUS on POSIX). */
typedef struct SysShm SysShm;
int sys_shm_map(SysShm **shm, int fd, int64_t offset, int64_t length, int writable);
int sys_shm_unmap(SysShm *shm, int token);
int64_t sys_shm_read(SysShm *shm, int token, int64_t offset, char *buf, int64_t length);
int sys_shm_write(SysShm *shm, int token, int64_t offset, const char *buf, int64_t length);
int sys_shm_load32(SysShm *shm, int token, int64_t offset, uint32_t *out);
int sys_shm_store32(SysShm *shm, int token, int64_t offset, uint32_t val);
void sys_shm_fence(void);
void sys_shm_free(SysShm **shm);

/* Networking for NetSys (docs/plans/lib/net.md, Part A). A call returns
   r >= 0, or -e where e is the error as sys_errno numbers it (EWOULDBLOCK
   given as EAGAIN), so that a result carries its own error: none of these
   reads or sets sys_errno.
   Handles are those of the sockets above: a descriptor on POSIX, a number
   of the socket table on Windows.

   An address is the layer's encoding of it (D2 of the roadmap), the same
   on every system: a family byte -- 0 none, 4 IPv4, 6 IPv6, 1 a Unix path,
   2 a Linux abstract name -- then big-endian fields: for IPv4 the port (2)
   and the address (4); for IPv6 the port (2), the flow information (4), the
   scope id (4) and the address (16); for Unix the length (2) and the bytes
   of the name. A call that writes one is given a buffer of cap bytes, of
   which NET_ADDR_MAX are enough, and gives its length.

   The blocking calls -- the waits, the name lookups and getifaddrs -- hold
   no pointer into the VM's heap: a caller copies what they read first. */
#define NET_ADDR_MAX 112
/* domains, kinds and the bits of a call's flags, as NetSys numbers them */
enum { NET_INET = 0, NET_INET6 = 1, NET_UNIX = 2 };
enum { NET_STREAM = 0, NET_DGRAM = 1, NET_RAW = 2, NET_SEQPACKET = 3 };
enum { NET_MSG_PEEK = 1, NET_MSG_OOB = 2, NET_MSG_DONTROUTE = 4, NET_MSG_WAITALL = 8, NET_MSG_DONTWAIT = 16 };
/* the events of a wait and a poller: asked for (the first three) and seen */
enum { NET_EV_READ = 1, NET_EV_WRITE = 2, NET_EV_PRI = 4, NET_EV_HUP = 8, NET_EV_ERR = 16 };
/* the options, by NetSys's numbers (lib/basis/netsys_sig.sml, NetSys.Opt) */
enum {
    NET_OPT_REUSEADDR = 1, NET_OPT_REUSEPORT, NET_OPT_KEEPALIVE, NET_OPT_KEEPIDLE, NET_OPT_KEEPINTVL,
    NET_OPT_KEEPCNT, NET_OPT_SNDBUF, NET_OPT_RCVBUF, NET_OPT_BROADCAST, NET_OPT_LINGER, NET_OPT_ERROR,
    NET_OPT_TYPE, NET_OPT_BINDTODEVICE, NET_OPT_NODELAY, NET_OPT_USER_TIMEOUT, NET_OPT_NOTSENT_LOWAT,
    NET_OPT_CORK, NET_OPT_FASTOPEN, NET_OPT_V6ONLY, NET_OPT_TTL, NET_OPT_TCLASS, NET_OPT_DONTFRAG,
    NET_OPT_MTU, NET_OPT_MCAST_TTL, NET_OPT_MCAST_LOOP, NET_OPT_MCAST_IF, NET_OPT_JOIN, NET_OPT_LEAVE,
    NET_OPT_RECV_PKTINFO, NET_OPT_RECV_TCLASS, NET_OPT_RECV_HOPLIMIT, NET_OPT_UDP_SEGMENT,
    NET_OPT_UDP_GRO, NET_OPT_TCP_INFO, NET_OPT_RCVLOWAT, NET_OPT_OOBINLINE, NET_OPT_DONTROUTE,
    NET_OPT_DEBUG, NET_OPT_NREAD, NET_OPT_ATMARK, NET_OPT_DOMAIN, NET_OPT_EXCLUSIVEADDRUSE,
    NET_OPT_PEERCRED, NET_OPT_ACCEPTCONN
};
/* flags: 1 non-blocking; close-on-exec (not inherited) always */
int sys_net_socket(int domain, int kind, int protocol, int flags);
int sys_net_socketpair(int domain, int kind, int flags, int out[2]);
/* 1 or 0: put a socket in non-blocking mode or take it out; -1: ask, of any
   descriptor. The mode before, or -e. */
int sys_net_nonblocking(int h, int on);
/* 1 where NET_MSG_DONTWAIT is a flag of the system's own call. 0 where a
   call with it takes a socket that waits out of that mode and puts it back
   (Windows), so that two threads that use one socket disturb each other: who
   shares sockets between threads has each never wait instead. */
int sys_net_dontwait(void);
/* An address in the system's own form, the bytes of a sockaddr, from the
   layer's encoding, and back: 0 and the encoding's length, or -e. */
int sys_net_addr_system(const char *addr, int n, SysAddr *out);
int sys_net_addr_encoded(const char *sockaddr, int n, char *addr, int cap);
int sys_net_bind(int h, const char *addr, int n);
int sys_net_listen(int h, int backlog);
/* -EINPROGRESS: begun; sys_net_connect_result says how it ended */
int sys_net_connect(int h, const char *addr, int n);
int sys_net_connect_result(int h);
/* the socket accepted (flags as for sys_net_socket); the peer's address at addr */
int sys_net_accept(int h, int flags, char *addr, int cap);
int64_t sys_net_recv(int h, char *buf, int64_t n, int flags);                 /* 0: the end */
int64_t sys_net_send(int h, const char *buf, int64_t n, int flags);
int64_t sys_net_sendv(int h, const char *const *bufs, const int64_t *lens, int count, int flags);
/* the source's address at addr, its length in *alen */
int64_t sys_net_recvfrom(int h, char *buf, int64_t n, int flags, char *addr, int cap, int *alen);
int64_t sys_net_sendto(int h, const char *buf, int64_t n, int flags, const char *addr, int an);
/* meta: the source address, then control records (a type, a length, the
   value; docs/bytecode.md, net_recvmsg), of *mlen bytes in all */
int64_t sys_net_recvmsg(int h, char *buf, int64_t n, int flags, char *meta, int cap, int *mlen);
/* meta: the destination address (or none), then control records */
int64_t sys_net_sendmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                        const char *meta, int mn);
/* up to count datagrams into buf at offs[i], at most lens[i] bytes each;
   meta gets, for each one received, its length (4), whether it was cut (1)
   and its source address. How many came, or -e. */
int sys_net_recvmmsg(int h, char *buf, const int64_t *offs, const int64_t *lens, int count, int flags,
                     char *meta, int cap);
/* count datagrams, each to its address: how many went, or -e */
int sys_net_sendmmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                     const char *const *addrs, const int *alens);
int sys_net_shutdown(int h, int how);                                        /* 0 read, 1 write, 2 both */
int sys_net_close(int h);
int sys_net_local(int h, char *addr, int cap);
int sys_net_peer(int h, char *addr, int cap);
int64_t sys_net_getopt(int h, int opt);
int sys_net_setopt(int h, int opt, int64_t value);
int sys_net_setopt_bytes(int h, int opt, const char *value, int n);
int sys_net_getopt_bytes(int h, int opt, char *out, int cap);
/* the events seen, 0 when the time is up (microseconds < 0: no limit);
   -EINTR when the user's interrupt, which the caller catches at *interrupt
   (sys_poll), ended the wait */
int sys_net_wait(int h, int events, int64_t microseconds, const volatile int *interrupt);
/* A poller: a set of sockets waited on together (epoll on Linux, poll
   elsewhere, WSAPoll on Windows; portable: poll and WSAPoll). Its records
   are 8 bytes each, the token then the events, big-endian. A poller made
   before a fork is the parent's: the child's calls give -EBADF. */
int sys_net_poller_new(int portable);
int sys_net_poller_ctl(int p, int h, int events, int token);                  /* events 0: forget h */
int sys_net_poller_wait(int p, char *out, int cap, int64_t microseconds, const volatile int *interrupt);   /* how many records */
/* what somebody else's wait for the poller is to wait for: h[i] until one of
   events[i], for each i below what is given, cap at most: of an epoll set
   the set itself, which is ready when one of its sockets is, elsewhere its
   sockets. -e */
int sys_net_poller_waits_for(int p, int *h, int *events, int cap);
/* freed. *fd: the descriptor that it waited by, the caller's to close, or -1 */
int sys_net_poller_close(int p, int *fd);
int sys_net_poller_backend(int p);                                            /* 0 epoll, 1 poll, 2 WSAPoll */
/* The name lookups: malloc'd answers of *n bytes, which begin with a
   status (4 bytes, signed): 0, a code of the resolver's (1 no such name,
   2 try again, 3 failure, 4 family, 5 service, 6 memory, 7 flags, 8 kind,
   9 other), or -e. NULL where there is no memory. */
char *sys_net_resolve(const char *host, const char *service, int family, int kind, int flags, int *n);
char *sys_net_nameinfo(const char *addr, int an, int flags, int *n);
char *sys_net_interfaces(int *n);
int sys_net_if_index(const char *name);                                      /* 0: none */
char *sys_net_if_name(int index);                                            /* malloc'd; NULL: none */
/* up to n bytes of the file fd from offset, by the system's copy: how many
   went, or -e (ENOSYS where there is no such copy) */
int64_t sys_net_sendfile(int h, int fd, int64_t offset, int64_t n);
/* An echo of ICMP where a program cannot make the socket (Windows: IcmpSendEcho2):
   out gets the round trip in microseconds (4), the hop limit (1) and the
   address that answered; its length, or -e (ENOSYS: use a socket) */
int sys_net_icmp_echo(const char *addr, int an, const char *payload, int pn, int64_t microseconds,
                      char *out, int cap);

/* --- threads ---

   In files of their own beside the layer (threads_posix.c, threads_win.c,
   threads_none.c), which a native executable's runtime leaves out: it
   starts no thread, and imports nothing of the system for one. */
typedef struct SysThread SysThread;

/* a thread that calls run(self, arg), on a stack of so many bytes: NULL
   where the system gives none, as sys_errno says. It ends when run returns
   or at sys_thread_exit. No signal is delivered to it, whose handler is to
   end a wait of the thread that runs the program. */
SysThread *sys_thread_start(void (*run)(SysThread *self, void *arg), void *arg, size_t stack);
/* ends the calling thread, which self is, where it stands: no frame of it
   is unwound */
void sys_thread_exit(SysThread *self);
/* the same of a thread that nobody joins, which gives back what it was itself:
   for a thread whose maker has come back from sys_thread_start */
void sys_thread_ends(SysThread *self);
/* waits for the thread to end and gives back what it was: 0, or -1 */
int sys_thread_join(SysThread *t);
/* the same in the child of a fork, where the thread is not */
void sys_thread_forget(SysThread *t);
/* the calling thread, which self is and which runs a program: signals are
   delivered to it as to the one that started it */
void sys_thread_hears(SysThread *self);
/* the calling thread, for sys_alert */
uint64_t sys_thread_me(void);
/* f called in that thread, wherever it is, by a signal's handler; a call of
   the system's that it is in goes on after that where the signal lets it, and
   else ends as signals end it. 0: the program has said for itself what that
   signal is to do, or the system has none */
int sys_alert(uint64_t thread, void (*f)(void));
/* what that handler says of itself, for the calls of this layer that any
   signal ends (POSIX): the calling thread was in it */
void sys_alerted(void);
/* the signals that were held back where the calling thread was started, a
   sigset_t of n bytes, put into mask; 0, and mask as it was, of the first thread
   (POSIX) */
int sys_thread_began_with(void *mask, size_t n);
/* The system's call that the thread is in ends, as a signal ends one: -1 and
   EINTR, or with what it had done. It may come too early, before that call, and
   too late, in the next one. The thread has said that it may be done to it, on,
   and says again when it may not: what comes from then on it has at the next
   time that it may. 0: the program uses that signal itself, or the system has no
   such thing */
int sys_thread_cut(SysThread *t);
void sys_thread_cuttable(int on);

/* What threads wait for each other by. NULL where there is no memory. A
   lock is held by one thread at a time, which does not take it twice. */
typedef struct SysLock SysLock;
SysLock *sys_lock_new(void);
void sys_lock_free(SysLock *l);
void sys_lock_take(SysLock *l);
void sys_lock_give(SysLock *l);
/* The caller's processor given to another thread, if one is to run: for a wait
   of so few instructions of that one's that a lock is not worth it */
void sys_thread_rests(void);
/* Every other thread of the process has done, before this returns, a full
   fence of its own, where it stood: whatever each had written before that is
   seen by the caller now, and whatever each reads after it is of a memory
   that has all the caller wrote before the call. So that the one side of a
   pair of threads which each write a word and then look at the other's, the
   one that does so often, needs no fence. 0: the system has no such thing, or
   it was not asked for before there was another thread */
int sys_fence_others(void);
void sys_fence_others_asked(void);
/* A condition: sys_cond_wait lets go of the lock, sleeps until another
   thread signals, or for no reason, and takes the lock again. */
typedef struct SysCond SysCond;
SysCond *sys_cond_new(void);
void sys_cond_free(SysCond *c);
void sys_cond_wait(SysCond *c, SysLock *l);
void sys_cond_signal(SysCond *c, int all);
/* A bell, which one thread waits for and any may ring, a signal's handler
   too: a ring is kept until it is heard, several are heard as one.
   sys_bell_wait sleeps for ns at most, without end where ns is negative: 1
   where the bell rang, 0 where the time is up, -EINTR where a signal ended
   the wait, -ENOSYS where there are no bells. */
typedef struct SysBell SysBell;
SysBell *sys_bell_new(void);
void sys_bell_free(SysBell *b);
void sys_bell_ring(SysBell *b);
int sys_bell_wait(SysBell *b, int64_t ns);

#endif
