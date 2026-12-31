/* The system layer where there is no POSIX (`make vm SYS=none`): every call
   fails with ENOSYS, which the library turns into OS.SysErr. */
#include "sys.h"

#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <stdio.h>
#include <time.h>

static int fail(void) { errno = ENOSYS; return -1; }

int sys_errno(void) { return errno; }
int sys_init_args(int *argc, char ***argv) { (void)argc; (void)argv; return 0; }
void sys_set_errno(int e) { errno = e; }
void sys_error_msg(int e, char *out, size_t n) { snprintf(out, n, "%s", strerror(e)); }
const char *sys_error_name(int e) { return e == ENOSYS ? "ENOSYS" : ""; }
int sys_error_of_name(const char *name) { return strcmp(name, "ENOSYS") == 0 ? ENOSYS : -1; }

/* time() is ISO C, so the clock works even here; the rest does not. */
int64_t sys_time_now(void) { return (int64_t)time(NULL) * 1000000; }
int64_t sys_time_user(void) { return (int64_t)clock() * 1000000 / CLOCKS_PER_SEC; }
int64_t sys_time_sys(void) { return 0; }
void sys_time_sleep(int64_t microseconds) { (void)microseconds; }
int64_t sys_clock_ns(void) { return (int64_t)((double)clock() * 1e9 / CLOCKS_PER_SEC); }
int64_t sys_thread_time_ns(void) { return sys_clock_ns(); }
void sys_mem_usage(uint64_t *resident, uint64_t *peak_resident, uint64_t *peak_virtual) {
    *resident = *peak_resident = *peak_virtual = 0;
}

int sys_date_parts(int64_t seconds, int local, int32_t parts[9]) {
    time_t t = (time_t)seconds;
    if ((int64_t)t != seconds) { errno = ERANGE; return -1; }
    struct tm *tm = local ? localtime(&t) : gmtime(&t);
    if (tm == NULL) return -1;
    parts[0] = tm->tm_sec;  parts[1] = tm->tm_min;   parts[2] = tm->tm_hour;
    parts[3] = tm->tm_mday; parts[4] = tm->tm_mon;   parts[5] = tm->tm_year;
    parts[6] = tm->tm_wday; parts[7] = tm->tm_yday;  parts[8] = tm->tm_isdst;
    return 0;
}
int64_t sys_date_seconds(int32_t parts[9], int local) { (void)parts; (void)local; fail(); return INT64_MIN; }
int sys_date_offset(int64_t seconds, int32_t *offset) { (void)seconds; (void)offset; return fail(); }
int sys_date_format(const char *format, const int32_t parts[9], int local, char *out, size_t n) {
    (void)format; (void)parts; (void)local;
    if (n > 0) out[0] = 0;
    return fail();
}

int sys_system(const char *command) { (void)command; return fail(); }
char *sys_getenv(const char *name) { (void)name; errno = 0; return NULL; }
void sys_unsetenv(const char *name) { (void)name; }

int sys_mkdir(const char *path) { (void)path; return fail(); }
int sys_mkdir_mode(const char *path, int mode) { (void)path; (void)mode; return fail(); }
int sys_rmdir(const char *path) { (void)path; return fail(); }
int sys_chdir(const char *path) { (void)path; return fail(); }
char *sys_getcwd(void) { fail(); return NULL; }
/* ISO C has these two; it need not say in errno why one fails. */
int sys_remove(const char *path) { errno = 0; return remove(path) == 0 ? 0 : errno != 0 ? -1 : fail(); }
int sys_rename(const char *from, const char *to) { errno = 0; return rename(from, to) == 0 ? 0 : errno != 0 ? -1 : fail(); }
int sys_access(const char *path, int read, int write, int exec) {
    (void)path; (void)read; (void)write; (void)exec; return fail();
}
int sys_file_kind(const char *path) { (void)path; return fail(); }
int sys_link_kind(const char *path) { (void)path; return fail(); }
int64_t sys_file_size(const char *path) { (void)path; return fail(); }
int64_t sys_left(FILE *f) {
    long at = ftell(f), end = -1;
    if (at < 0) return -1;
    if (fseek(f, 0, SEEK_END) == 0) end = ftell(f);
    return fseek(f, at, SEEK_SET) != 0 || end < at ? -1 : (int64_t)(end - at);
}
int64_t sys_mod_time(const char *path) { (void)path; fail(); return INT64_MIN; }
int sys_set_time(const char *path, int64_t seconds, int now) {
    (void)path; (void)seconds; (void)now; return fail();
}
char *sys_read_link(const char *path) { (void)path; fail(); return NULL; }
char *sys_real_path(const char *path) { (void)path; fail(); return NULL; }
char *sys_tmp_name(void) {
    char *name = malloc(L_tmpnam);
    if (name && !tmpnam(name)) { free(name); name = NULL; }
    return name;
}
int sys_file_id(const char *path, int64_t *device, int64_t *inode) {
    (void)path; (void)device; (void)inode; return fail();
}
int sys_open_dir(const char *path) { (void)path; return fail(); }
char *sys_read_dir(int dir) { (void)dir; fail(); return NULL; }
int sys_rewind_dir(int dir) { (void)dir; return fail(); }
int sys_close_dir(int dir) { (void)dir; return fail(); }

/* ISO C opens files */
FILE *sys_fopen(const char *path, const char *mode) { return fopen(path, mode); }
/* No system to open a file with: the descriptors of the VM's table are C's
   streams, which buffer nothing here, by numbers of this file's own. */
#define FILES 256
static FILE *files[FILES];
static FILE *file_of(int fd) {
    FILE *f = fd == 0 ? stdin : fd == 1 ? stdout : fd == 2 ? stderr : fd > 2 && fd < FILES ? files[fd] : NULL;
    if (!f) errno = EBADF;
    return f;
}
int sys_open_file(const char *path, int mode) {
    static const char *const modes[] = {"rb", "wb", "ab", "r+b", "r+b", "r+b"};
    int fd = 3;
    while (fd < FILES && files[fd]) fd++;
    if (fd == FILES) { errno = EMFILE; return -1; }
    FILE *f = fopen(path, modes[mode]);
    if (!f && mode == SYS_OPEN_BOTH) f = fopen(path, "w+b");
    if (!f) return -1;
    setvbuf(f, NULL, _IONBF, 0);
    if (mode == SYS_OPEN_APPEND) (void)fseek(f, 0, SEEK_END);
    files[fd] = f;
    return fd;
}
/* C wants a seek between a read and a write of one stream (C17 7.21.5.3) */
int64_t sys_write_file(int fd, const char *buf, int64_t n) {
    FILE *f = file_of(fd);
    if (!f) return -1;
    if (fd > 2) (void)fseek(f, 0, SEEK_CUR);
    size_t k = fwrite(buf, 1, (size_t)n, f);
    return fflush(f) != 0 || k == 0 ? -1 : (int64_t)k;
}
int sys_out_mode(int fd) { (void)fd; return SYS_OUT_LINES; }
void sys_stdin_back(void) {}   /* descriptor 0 is C's stdin itself */
int sys_fileno(FILE *file) { (void)file; return fail(); }
int sys_desc_kind(int fd) { (void)fd; return fail(); }
int sys_poll(const int *fds, int *events, int n, int64_t microseconds, const volatile int *interrupt) {
    (void)fds; (void)events; (void)n; (void)microseconds; (void)interrupt; return fail();
}

int64_t sys_const(const char *name) { (void)name; return -1; }
int sys_fork(void) { return fail(); }
int sys_has_fork(void) { return 0; }
FILE *sys_fork_start(SysFork *f) { (void)f; fail(); return NULL; }
int64_t sys_fork_finish(const SysFork *f, FILE *image) { (void)f; (void)image; return fail(); }
FILE *sys_resume(const char *token) { (void)token; fail(); return NULL; }
int sys_exec(const char *path, char *const argv[], char *const envp[], int search) {
    (void)path; (void)argv; (void)envp; (void)search; return fail();
}
int64_t sys_spawn(const char *path, char *const argv[], char *const envp[], int search, const int fds[3]) {
    (void)path; (void)argv; (void)envp; (void)search; (void)fds; return fail();
}
int sys_waitpid(int64_t pid, int flags, int64_t out[3]) { (void)pid; (void)flags; (void)out; return fail(); }
int sys_child_ended(int64_t pid, int wait) { (void)pid; (void)wait; return fail(); }
int sys_kill(int64_t pid, int signal) { (void)pid; (void)signal; return fail(); }
int64_t sys_spawn_with(const char *path, char *const argv[], char *const envp[], int search, const int fds[3],
                       const char *dir, int group, int defaults, const int64_t limits[4]) {
    (void)path; (void)argv; (void)envp; (void)search; (void)fds; (void)dir; (void)group; (void)defaults; (void)limits;
    return fail();
}
int sys_wait_usage(int64_t pid, int flags, int64_t out[6]) { (void)pid; (void)flags; (void)out; return fail(); }
int sys_kill_group(int64_t pid, int signal) { (void)pid; (void)signal; return fail(); }
int sys_topology(struct Topology *t, int what) { (void)t; (void)what; return fail(); }
char *sys_topology_file(const char *root, const char *path) { (void)root; (void)path; fail(); return NULL; }
int sys_thread_stays(const uint64_t *set, size_t words) { (void)set; (void)words; return fail(); }
int sys_alarm(int seconds) { (void)seconds; return fail(); }
void sys_alarm_rings(void) { }
void sys_interrupt_rings(void) { }
int sys_pause(const volatile int *interrupt) { (void)interrupt; return fail(); }
void sys_exit_now(int status) { _Exit(status); }
int64_t sys_getpid(void) { return fail(); }
int64_t sys_getppid(void) { return fail(); }
int64_t sys_getuid(void) { return fail(); }
int64_t sys_geteuid(void) { return fail(); }
int64_t sys_getgid(void) { return fail(); }
int64_t sys_getegid(void) { return fail(); }
int sys_setuid(int64_t uid) { (void)uid; return fail(); }
int sys_setgid(int64_t gid) { (void)gid; return fail(); }
int sys_getgroups(int64_t *out, int n) { (void)out; (void)n; return fail(); }
char *sys_getlogin(void) { fail(); return NULL; }
int64_t sys_getpgrp(void) { return fail(); }
int64_t sys_setsid(void) { return fail(); }
int sys_setpgid(int64_t pid, int64_t pgid) { (void)pid; (void)pgid; return fail(); }
char *sys_uname(void) { fail(); return NULL; }
int sys_times(int64_t out[5]) { (void)out; return fail(); }
char *sys_environ(void) { fail(); return NULL; }
char *sys_ctermid(void) { fail(); return NULL; }
char *sys_ttyname(int fd) { (void)fd; fail(); return NULL; }
int sys_isatty(int fd) { (void)fd; return fail(); }
int64_t sys_sysconf(const char *name) { (void)name; return fail(); }

int sys_openf(const char *path, int flags, int mode) { (void)path; (void)flags; (void)mode; return fail(); }
int sys_openf_now(const char *path, int flags, int mode) { return sys_openf(path, flags, mode); }
int sys_open_file_now(const char *path, int mode) { return sys_open_file(path, mode); }
int sys_open_flags(int mode) { return mode; }
int sys_close_fd(int fd) {
    FILE *f = fd > 2 ? file_of(fd) : NULL;
    if (!f) return fail();
    files[fd] = NULL;
    return fclose(f) == 0 ? 0 : -1;
}
int sys_dup(int fd) { (void)fd; return fail(); }
int sys_dup2(int fd, int to) { (void)fd; (void)to; return fail(); }
int sys_pipe(int out[2]) { (void)out; return fail(); }
int sys_pipe_kept(int out[2], int kept) { (void)out; (void)kept; return fail(); }
int64_t sys_read_fd(int fd, char *buf, int64_t n, const volatile int *interrupt) {
    FILE *f = file_of(fd);
    (void)interrupt;
    if (!f) return -1;
    if (fd > 2) (void)fseek(f, 0, SEEK_CUR);
    errno = 0;
    size_t k = fread(buf, 1, (size_t)n, f);
    return k == 0 && ferror(f) ? -1 : (int64_t)k;
}
int64_t sys_write_fd(int fd, const char *buf, int64_t n) { (void)fd; (void)buf; (void)n; return fail(); }
int64_t sys_pread_fd(int fd, char *buf, int64_t n, int64_t offset) {
    (void)fd; (void)buf; (void)n; (void)offset; return fail();
}
int64_t sys_pwrite_fd(int fd, const char *buf, int64_t n, int64_t offset) {
    (void)fd; (void)buf; (void)n; (void)offset; return fail();
}
int64_t sys_try_fd(int fd, char *buf, int64_t n, int write) { (void)fd; (void)buf; (void)n; (void)write; return fail(); }
int64_t sys_last_fd(int fd, const char *buf, int64_t n) { return sys_write_fd(fd, buf, n); }
int sys_fd_tells(int fd) { (void)fd; return 0; }
/* ISO C has only the positions a long can hold. */
int64_t sys_lseek_fd(int fd, int64_t offset, int whence) {
    FILE *f = file_of(fd);
    if (!f) return -1;
    if (offset > LONG_MAX || offset < LONG_MIN) { errno = ERANGE; return -1; }
    if ((offset != 0 || whence != SEEK_CUR) && fseek(f, (long)offset, whence) != 0) return -1;
    return (int64_t)ftell(f);
}
int sys_fsync(int fd) { (void)fd; return fail(); }
int sys_fcntl(int fd, int command, int argument) { (void)fd; (void)command; (void)argument; return fail(); }
int sys_lock(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5], const volatile int *cut) {
    (void)fd; (void)command; (void)type; (void)whence; (void)start; (void)length; (void)out; (void)cut; return fail();
}
int sys_lock_now(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5]) {
    return sys_lock(fd, command, type, whence, start, length, out, NULL);
}
int sys_pathconf(const char *path, int fd, const char *name, int64_t *out) {
    (void)path; (void)fd; (void)name; (void)out; return fail();
}
int sys_tcgetattr(int fd, int64_t *out) { (void)fd; (void)out; return fail(); }
int sys_tcsetattr(int fd, int action, const int64_t *in, int drained) { (void)fd; (void)action; (void)in; (void)drained; return fail(); }
int64_t sys_tcop(int op, int fd, int64_t argument, const volatile int *cut) { (void)op; (void)fd; (void)argument; (void)cut; return fail(); }
int sys_tty_waits(int fd) { (void)fd; return 0; }
int sys_nccs(void) { return 0; }
int sys_linger(int fd, int set, int *seconds) { (void)fd; (void)set; (void)seconds; return fail(); }
int sys_socket_query(int fd, int what) { (void)fd; (void)what; return fail(); }
int sys_utime(const char *path, int64_t access, int64_t modification) {
    (void)path; (void)access; (void)modification; return fail();
}
int sys_ftruncate(int fd, int64_t length) { (void)fd; (void)length; return fail(); }
int sys_stat_of(const char *path, int follow, int fd, int64_t out[11]) {
    (void)path; (void)follow; (void)fd; (void)out; return fail();
}
int sys_chmod(const char *path, int fd, int mode) { (void)path; (void)fd; (void)mode; return fail(); }
int sys_chown(const char *path, int fd, int64_t uid, int64_t gid) {
    (void)path; (void)fd; (void)uid; (void)gid; return fail();
}
int sys_link(const char *from, const char *to) { (void)from; (void)to; return fail(); }
int sys_symlink(const char *from, const char *to) { (void)from; (void)to; return fail(); }
int sys_mkfifo(const char *path, int mode) { (void)path; (void)mode; return fail(); }
int sys_umask(int mask) { (void)mask; return fail(); }
char *sys_getpw(const char *name, int64_t uid, int64_t out[2]) {
    (void)name; (void)uid; (void)out; fail(); return NULL;
}
char *sys_getgr(const char *name, int64_t gid, int64_t *id) {
    (void)name; (void)gid; (void)id; fail(); return NULL;
}

int sys_socket(int d, int t, int p) { (void)d; (void)t; (void)p; return fail(); }
int sys_socketpair(int d, int t, int p, int out[2]) { (void)d; (void)t; (void)p; (void)out; return fail(); }
int sys_bind(int fd, const char *a, int n) { (void)fd; (void)a; (void)n; return fail(); }
int sys_connect(int fd, const char *a, int n) { (void)fd; (void)a; (void)n; return fail(); }
int sys_listen(int fd, int b) { (void)fd; (void)b; return fail(); }
int sys_accept(int fd) { (void)fd; return fail(); }
int64_t sys_send(int fd, const char *b, int64_t n, int f) { (void)fd; (void)b; (void)n; (void)f; return fail(); }
int64_t sys_sendto(int fd, const char *b, int64_t n, int f, const char *a, int al) {
    (void)fd; (void)b; (void)n; (void)f; (void)a; (void)al; return fail();
}
int64_t sys_recv(int fd, char *b, int64_t n, int f) { (void)fd; (void)b; (void)n; (void)f; return fail(); }
int64_t sys_recvfrom(int fd, char *b, int64_t n, int f, SysAddr *from) {
    (void)fd; (void)b; (void)n; (void)f; (void)from; return fail();
}
int sys_shutdown(int fd, int how) { (void)fd; (void)how; return fail(); }
int sys_sock_name(int fd, SysAddr *a) { (void)fd; (void)a; return fail(); }
int sys_sock_peer(int fd, SysAddr *a) { (void)fd; (void)a; return fail(); }
int sys_getsockopt(int fd, int l, int n) { (void)fd; (void)l; (void)n; return fail(); }
int sys_setsockopt(int fd, int l, int n, int v) { (void)fd; (void)l; (void)n; (void)v; return fail(); }
int sys_inet_addr(const char *h, int p, SysAddr *a) { (void)h; (void)p; (void)a; return fail(); }
int sys_inet6_addr(const char *h, int p, SysAddr *a) { (void)h; (void)p; (void)a; return fail(); }
int sys_unix_addr(const char *p, SysAddr *a) { (void)p; (void)a; return fail(); }
int sys_addr_family(const char *a, int n) { (void)a; (void)n; return fail(); }
char *sys_inet_parts(const char *a, int n, int *p) { (void)a; (void)n; (void)p; fail(); return NULL; }
char *sys_inet6_parts(const char *a, int n, int *p) { (void)a; (void)n; (void)p; fail(); return NULL; }
char *sys_unix_path(const char *a, int n) { (void)a; (void)n; fail(); return NULL; }
char *sys_host_byname(const char *n) { (void)n; fail(); return NULL; }
char *sys_host_byaddr(const char *d) { (void)d; fail(); return NULL; }
char *sys_hostname(void) { fail(); return NULL; }
char *sys_proto_byname(const char *n) { (void)n; fail(); return NULL; }
char *sys_proto_bynumber(int n) { (void)n; fail(); return NULL; }
char *sys_serv_byname(const char *n, const char *p) { (void)n; (void)p; fail(); return NULL; }
char *sys_serv_byport(int p, const char *pr) { (void)p; (void)pr; fail(); return NULL; }

#define NOSYS_INT fail()
/* The structure Windows: Windows' own. */
int sys_win_reg_open(int key, const char *name, int access, int create, int64_t out[2]) {
    (void)key; (void)name; (void)access; (void)create; (void)out; return NOSYS_INT;
}
int sys_win_reg_close(int key) { (void)key; return NOSYS_INT; }
int sys_win_reg_delete(int key, const char *name, int value) { (void)key; (void)name; (void)value; return NOSYS_INT; }
char *sys_win_reg_enum(int key, int index, int value) { (void)key; (void)index; (void)value; NOSYS_INT; return NULL; }
char *sys_win_reg_query(int key, const char *name, int *type, int64_t *length) {
    (void)key; (void)name; (void)type; (void)length; NOSYS_INT; return NULL;
}
int sys_win_reg_set(int key, const char *name, int type, const char *data, int64_t length) {
    (void)key; (void)name; (void)type; (void)data; (void)length; return NOSYS_INT;
}
char *sys_win_config(int what) { (void)what; NOSYS_INT; return NULL; }
char *sys_win_version(int64_t out[4]) { (void)out; NOSYS_INT; return NULL; }
char *sys_win_volume(const char *root, int64_t out[2]) { (void)root; (void)out; NOSYS_INT; return NULL; }
char *sys_win_find_executable(const char *name) { (void)name; NOSYS_INT; return NULL; }
int sys_win_shell_execute(const char *file, const char *arg, int document) { (void)file; (void)arg; (void)document; return NOSYS_INT; }
int64_t sys_win_spawn(const char *command, const char *arg, const int fds[3]) { (void)command; (void)arg; (void)fds; return NOSYS_INT; }
int sys_win_wait(int64_t pid, int nohang, int64_t *code) { (void)pid; (void)nohang; (void)code; return NOSYS_INT; }
int sys_win_dde_start(const char *service, const char *topic) { (void)service; (void)topic; return NOSYS_INT; }
int sys_win_dde_execute(int info, const char *command, int retries, int64_t delay_ms) {
    (void)info; (void)command; (void)retries; (void)delay_ms; return NOSYS_INT;
}
int sys_win_dde_stop(int info) { (void)info; return NOSYS_INT; }

/* executable memory: none */
void *sys_code_alloc(size_t size) { (void)size; fail(); return NULL; }
void *sys_code_twice(size_t size, void *at, void **write) { (void)size; (void)at; (void)write; fail(); return NULL; }
int sys_code_twice_again(void *code, void *write, size_t size, size_t low, size_t high) {
    (void)code; (void)write; (void)size; (void)low; (void)high;
    fail();
    return 0;
}
void sys_code_twice_free(void *code, void *write, size_t size) { (void)code; (void)write; (void)size; }
size_t sys_code_page(void) { return 4096; }
int sys_code_protect(void *code, size_t size, int executable) { (void)code; (void)size; (void)executable; fail(); return 0; }
void sys_code_flush(void *code, size_t size) { (void)code; (void)size; }
void sys_code_free(void *code, size_t size) { (void)code; (void)size; }
int sys_code_marker(const char *path) { (void)path; errno = ENOSYS; return -1; }
int sys_interrupt_catch(volatile int *flag, volatile uintptr_t *limit, volatile uintptr_t *alloc, void (*tell)(void *), void *who) {
    (void)flag; (void)limit; (void)alloc; (void)tell; (void)who; return fail();
}
void sys_interrupt_leave(volatile int *flag) { (void)flag; }
int64_t sys_event_new(void) { errno = ENOSYS; return -1; }
int sys_event_set(int64_t handle) { (void)handle; errno = ENOSYS; return -1; }
int64_t sys_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *dir,
                      int columns, int rows, int out[3]) {
    (void)path; (void)argv; (void)envp; (void)dir; (void)columns; (void)rows; (void)out;
    errno = ENOSYS; return -1;
}
int sys_pty_resize(int token, int columns, int rows) {
    (void)token; (void)columns; (void)rows; errno = ENOSYS; return -1;
}
int sys_pty_close(int token) { (void)token; errno = ENOSYS; return -1; }
int sys_random(void *out, size_t n) { (void)out; (void)n; errno = ENOSYS; return -1; }
int sys_term_size(int fd, int *cols, int *rows) { (void)fd; (void)cols; (void)rows; errno = ENOSYS; return -1; }
int64_t sys_term_resizes(void) { errno = ENOSYS; return -1; }
int sys_term_enter(int in, int out, const char *undo, int64_t n, int quiet, int drained) { (void)in; (void)out; (void)undo; (void)n; (void)quiet; (void)drained; errno = ENOSYS; return -1; }
int sys_term_leaving(int *in, int *out, char undo[TERM_UNDO], int64_t *n) { (void)in; (void)out; (void)undo; (void)n; return 0; }
int sys_term_undo(int in, int out, const char *undo, int64_t n, const volatile int *cut) { (void)in; (void)out; (void)undo; (void)n; (void)cut; return -1; }
int sys_term_leave(int how) { (void)how; return 0; }
int sys_term_resize_fd(void) { return -1; }
int64_t sys_term_read(int in, char *buf, int64_t n, int64_t ms, const volatile int *interrupt) { (void)in; (void)buf; (void)n; (void)ms; (void)interrupt; errno = ENOSYS; return -1; }

/* the heap's memory from malloc, aligned by hand: the block malloc gave is
   kept in the word before the aligned one, for sys_mem_release */
void *sys_mem_reserve(size_t size, size_t align, void *hint) {
    (void)hint;
    if (size + align + sizeof(void *) < size) return NULL;
    char *p = calloc(1, size + align + sizeof(void *));      /* zeroed, as the system's pages are */
    if (!p) return NULL;
    char *at = (char *)(((uintptr_t)(p + sizeof(void *)) + align - 1) & ~(uintptr_t)(align - 1));
    memcpy(at - sizeof(void *), &p, sizeof p);
    return at;
}
void sys_mem_release(void *p, size_t size) {
    (void)size;
    if (!p) return;
    void *block;
    memcpy(&block, (char *)p - sizeof(void *), sizeof block);
    free(block);
}
/* no address space but what malloc gives: each chunk a block of its own */
void *sys_range_reserve(size_t size, size_t align) { (void)size; (void)align; return NULL; }
int sys_range_commit(void *p, size_t size) { (void)p; (void)size; return 0; }
int sys_range_decommit(void *p, size_t size) { (void)p; (void)size; return 0; }
void sys_range_release(void *p, size_t size) { (void)p; (void)size; }
void sys_mem_huge(void *p, size_t size) { (void)p; (void)size; }

void *sys_library_open(const char *p,size_t n) { (void)p;(void)n;fail();return NULL; }
void *sys_library_program(void) { fail();return NULL; }
void *sys_library_symbol(void *l,const char *p,size_t n) { (void)l;(void)p;(void)n;fail();return NULL; }
int sys_library_close(void *l) { (void)l;return fail(); }
void sys_library_error(int *e,uint32_t *n,char *p,size_t c) { *e=ENOSYS;*n=0;if(c)p[0]=0; }
void sys_foreign_capture(int *e,uint32_t *n) { *e=ENOSYS;*n=0; }

int sys_shm_map(SysShm **shm, int fd, int64_t offset, int64_t length, int writable) {
    (void)shm; (void)fd; (void)offset; (void)length; (void)writable; return fail();
}
int sys_shm_unmap(SysShm *shm, int token) { (void)shm; (void)token; return fail(); }
int64_t sys_shm_read(SysShm *shm, int token, int64_t offset, char *buf, int64_t length) {
    (void)shm; (void)token; (void)offset; (void)buf; (void)length; return (int64_t)fail();
}
int sys_shm_write(SysShm *shm, int token, int64_t offset, const char *buf, int64_t length) {
    (void)shm; (void)token; (void)offset; (void)buf; (void)length; return fail();
}
int sys_shm_load32(SysShm *shm, int token, int64_t offset, uint32_t *out) {
    (void)shm; (void)token; (void)offset; (void)out; return fail();
}
int sys_shm_store32(SysShm *shm, int token, int64_t offset, uint32_t val) {
    (void)shm; (void)token; (void)offset; (void)val; return fail();
}
void sys_shm_fence(void) {}
void sys_shm_free(SysShm **shm) { (void)shm; }

/* Networking (NetSys): there is none. */
static char *status_only(int *n) {
    char *out = malloc(4);
    if (!out) return NULL;
    out[0] = (char)0xff; out[1] = (char)0xff; out[2] = (char)0xff; out[3] = (char)(-ENOSYS & 0xff);
    *n = 4;
    return out;
}
int sys_net_socket(int domain, int kind, int protocol, int flags) {
    (void)domain; (void)kind; (void)protocol; (void)flags; return -ENOSYS;
}
int sys_net_socketpair(int domain, int kind, int flags, int out[2]) {
    (void)domain; (void)kind; (void)flags; (void)out; return -ENOSYS;
}
int sys_net_nonblocking(int h, int on) { (void)h; (void)on; return -ENOSYS; }
int sys_net_bind(int h, const char *addr, int n) { (void)h; (void)addr; (void)n; return -ENOSYS; }
int sys_net_listen(int h, int backlog) { (void)h; (void)backlog; return -ENOSYS; }
int sys_net_dontwait(void) { return 1; }
int sys_net_addr_system(const char *addr, int n, SysAddr *out) { (void)addr; (void)n; (void)out; return -ENOSYS; }
int sys_net_addr_encoded(const char *sockaddr, int n, char *addr, int cap) {
    (void)sockaddr; (void)n; (void)addr; (void)cap; return -ENOSYS;
}
int sys_net_connect(int h, const char *addr, int n) { (void)h; (void)addr; (void)n; return -ENOSYS; }
int sys_net_connect_result(int h) { (void)h; return -ENOSYS; }
int sys_net_accept(int h, int flags, char *addr, int cap) { (void)h; (void)flags; (void)addr; (void)cap; return -ENOSYS; }
int64_t sys_net_recv(int h, char *buf, int64_t n, int flags) { (void)h; (void)buf; (void)n; (void)flags; return -ENOSYS; }
int64_t sys_net_send(int h, const char *buf, int64_t n, int flags) { (void)h; (void)buf; (void)n; (void)flags; return -ENOSYS; }
int64_t sys_net_sendv(int h, const char *const *bufs, const int64_t *lens, int count, int flags) {
    (void)h; (void)bufs; (void)lens; (void)count; (void)flags; return -ENOSYS;
}
int64_t sys_net_recvfrom(int h, char *buf, int64_t n, int flags, char *addr, int cap, int *alen) {
    (void)h; (void)buf; (void)n; (void)flags; (void)addr; (void)cap; (void)alen; return -ENOSYS;
}
int64_t sys_net_sendto(int h, const char *buf, int64_t n, int flags, const char *addr, int an) {
    (void)h; (void)buf; (void)n; (void)flags; (void)addr; (void)an; return -ENOSYS;
}
int64_t sys_net_recvmsg(int h, char *buf, int64_t n, int flags, char *meta, int cap, int *mlen) {
    (void)h; (void)buf; (void)n; (void)flags; (void)meta; (void)cap; (void)mlen; return -ENOSYS;
}
int64_t sys_net_sendmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                        const char *meta, int mn) {
    (void)h; (void)bufs; (void)lens; (void)count; (void)flags; (void)meta; (void)mn; return -ENOSYS;
}
int sys_net_recvmmsg(int h, char *buf, const int64_t *offs, const int64_t *lens, int count, int flags,
                     char *meta, int cap) {
    (void)h; (void)buf; (void)offs; (void)lens; (void)count; (void)flags; (void)meta; (void)cap; return -ENOSYS;
}
int sys_net_sendmmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                     const char *const *addrs, const int *alens) {
    (void)h; (void)bufs; (void)lens; (void)count; (void)flags; (void)addrs; (void)alens; return -ENOSYS;
}
int sys_net_shutdown(int h, int how) { (void)h; (void)how; return -ENOSYS; }
int sys_net_close(int h) { (void)h; return -ENOSYS; }
int sys_net_local(int h, char *addr, int cap) { (void)h; (void)addr; (void)cap; return -ENOSYS; }
int sys_net_peer(int h, char *addr, int cap) { (void)h; (void)addr; (void)cap; return -ENOSYS; }
int64_t sys_net_getopt(int h, int opt) { (void)h; (void)opt; return -ENOSYS; }
int sys_net_setopt(int h, int opt, int64_t value) { (void)h; (void)opt; (void)value; return -ENOSYS; }
int sys_net_setopt_bytes(int h, int opt, const char *value, int n) { (void)h; (void)opt; (void)value; (void)n; return -ENOSYS; }
int sys_net_getopt_bytes(int h, int opt, char *out, int cap) { (void)h; (void)opt; (void)out; (void)cap; return -ENOSYS; }
int sys_net_wait(int h, int events, int64_t microseconds, const volatile int *interrupt) {
    (void)h; (void)events; (void)microseconds; (void)interrupt; return -ENOSYS;
}
int sys_net_poller_new(int portable) { (void)portable; return -ENOSYS; }
int sys_net_poller_ctl(int p, int h, int events, int token) { (void)p; (void)h; (void)events; (void)token; return -ENOSYS; }
int sys_net_poller_wait(int p, char *out, int cap, int64_t microseconds, const volatile int *interrupt) {
    (void)p; (void)out; (void)cap; (void)microseconds; (void)interrupt; return -ENOSYS;
}
int sys_net_poller_waits_for(int p, int *h, int *events, int cap) { (void)p; (void)h; (void)events; (void)cap; return -ENOSYS; }
int sys_net_poller_close(int p, int *fd) { (void)p; *fd = -1; return -ENOSYS; }
int sys_net_poller_backend(int p) { (void)p; return -ENOSYS; }
char *sys_net_resolve(const char *host, const char *service, int family, int kind, int flags, int *n) {
    (void)host; (void)service; (void)family; (void)kind; (void)flags; return status_only(n);
}
char *sys_net_nameinfo(const char *addr, int an, int flags, int *n) { (void)addr; (void)an; (void)flags; return status_only(n); }
char *sys_net_interfaces(int *n) { return status_only(n); }
int sys_net_if_index(const char *name) { (void)name; return -ENOSYS; }
char *sys_net_if_name(int index) { (void)index; return NULL; }
int64_t sys_net_sendfile(int h, int fd, int64_t offset, int64_t n) { (void)h; (void)fd; (void)offset; (void)n; return -ENOSYS; }
int sys_net_icmp_echo(const char *addr, int an, const char *payload, int pn, int64_t microseconds,
                      char *out, int cap) {
    (void)addr; (void)an; (void)payload; (void)pn; (void)microseconds; (void)out; (void)cap; return -ENOSYS;
}
