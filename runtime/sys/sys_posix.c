/* The system layer on POSIX. */
/* Linux: accept4, recvmmsg and sendmmsg, struct in6_pktinfo, struct ucred
   and the options of sockets beyond POSIX, which the networking of NetSys
   uses (docs/plans/lib/net.md), are glibc's under _GNU_SOURCE only. */
#if defined(__linux__)
#define _GNU_SOURCE
#endif
#define _POSIX_C_SOURCE 200809L
/* `realpath` is POSIX.1-2008, and a glibc new enough declares it for the line
   above; an older one wants this as well, which a cross compiler's headers
   showed (make test-portability). */
#define _XOPEN_SOURCE 700
/* off_t of 64 bits on a 32-bit system as well: file positions, sizes */
#define _FILE_OFFSET_BITS 64
/* and time_t, where glibc has both (2.34, on a 32-bit system) */
#define _TIME_BITS 64
#include "sys.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#include <sys/mman.h>
#if defined(__linux__)
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#else
#include <sys/select.h>
#endif
#include "glibc_floor.h"   /* (strtol, sscanf, fscanf: _GNU_SOURCE) */

/* POSIX declares it, but only under _GNU_SOURCE in some libraries. */
extern char **environ;
#include <dirent.h>
#include <poll.h>
#include <arpa/inet.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#if defined(__linux__)
#include <netinet/udp.h>
/* segmentation and its reverse for UDP (Linux 4.18 and 5.0), which an
   older C library's header does not name */
#ifndef UDP_SEGMENT
#define UDP_SEGMENT 103
#endif
#ifndef UDP_GRO
#define UDP_GRO 104
#endif
#endif
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/uio.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <pthread.h>
#include <sys/times.h>
#include <sys/utsname.h>
#include <sys/wait.h>
#include <pwd.h>
#include <grp.h>
#include <limits.h>
#include <stddef.h>
#include <sys/stat.h>
#include "posix.h"
#include <utime.h>
#include <termios.h>
#include <sys/ioctl.h>
#include <net/if.h>
#include <ifaddrs.h>
#if defined(__linux__)
#include <sched.h>
#include <sys/epoll.h>
#include <sys/sendfile.h>
#include <netpacket/packet.h>
#endif

/* ---------------------------------------------------------------- what the
   layer keeps between calls. A process has one of each of these, whichever
   VM of it asks, and each is behind the one of three locks named here
   (docs/runtime.md, The process's state):
   - table_lock: the tables of directory streams, pseudo-terminals and
     pollers, held for a look-up or a change and across no call that waits.
     What a table's entry points to is its maker's: two threads do not use
     one stream or one poller at once;
   - signal_lock (signals_hold): what a signal's handler reads, who catches
     the interrupt and the state the terminal is put back to;
   - term_lock: a line editor's calls, one at a time. */
static pthread_mutex_t table_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t term_lock = PTHREAD_MUTEX_INITIALIZER;

/* the signals whose handlers take signal_lock */
static const int handled_signals[] = {SIGINT, SIGTERM, SIGHUP, SIGQUIT, SIGTSTP};
static int signal_lock;

/* A handler takes the lock too, so the thread that holds it holds back the
   signals: a handler then never waits for the thread it stopped, but for
   another that is a few stores from done. Never held across a call that
   waits. Safe in a handler, as poll and the masking are. */
static void signals_hold(sigset_t *before) {
    int saved = errno;
    sigset_t s;
    sigemptyset(&s);
    for (size_t i = 0; i < sizeof handled_signals / sizeof handled_signals[0]; i++) sigaddset(&s, handled_signals[i]);
    pthread_sigmask(SIG_BLOCK, &s, before);
    while (__atomic_exchange_n(&signal_lock, 1, __ATOMIC_ACQUIRE)) poll(NULL, 0, 0);
    errno = saved;
}
static void signals_let_go(const sigset_t *before) {
    int saved = errno;
    __atomic_store_n(&signal_lock, 0, __ATOMIC_RELEASE);
    pthread_sigmask(SIG_SETMASK, before, NULL);
    errno = saved;
}

#define TABLE_HOLD() pthread_mutex_lock(&table_lock)
#define TABLE_LET_GO() pthread_mutex_unlock(&table_lock)
#include "sys/table.h"

/* a string for the caller to free; NULL with ENOMEM */
static char *text(const char *s) {
    size_t n = strlen(s) + 1;
    char *r = malloc(n);
    if (!r) { errno = ENOMEM; return NULL; }
    return memcpy(r, s, n);
}

/* Strings one after another, each ended by a NUL, and a NUL after the
   last; malloc'd for the caller (F6 and F7 of docs/plans/lib/net.md), and
   nothing cut short, for an environment, the members of a group or the
   names of a host have no bound. NULL where there is no memory. */
typedef struct { char *p; size_t n, cap; int bad; } Entry;
static void entry_add(Entry *b, const char *part, size_t k) {
    if (b->bad) return;
    if (b->n + k + 2 > b->cap) {
        size_t cap = b->cap ? b->cap : 256;
        while (cap < b->n + k + 2) cap *= 2;
        char *q = realloc(b->p, cap);
        if (!q) { b->bad = 1; return; }
        b->p = q;
        b->cap = cap;
    }
    memcpy(b->p + b->n, part, k);
    b->n += k;
    b->p[b->n++] = 0;
}
static void entry_text(Entry *b, const char *part) { entry_add(b, part, strlen(part)); }
static char *entry_done(Entry *b) {
    if (!b->bad && !b->p) entry_add(b, "", 0), b->n = 0;
    if (b->bad) { free(b->p); errno = ENOMEM; return NULL; }
    b->p[b->n] = 0;
    return b->p;
}

int sys_errno(void) { return errno; }
int sys_init_args(int *argc, char ***argv) { (void)argc; (void)argv; return 0; }
void sys_set_errno(int e) { errno = e; }
/* glibc gives a _GNU_SOURCE file the strerror_r that returns the text */
void sys_error_msg(int e, char *out, size_t n) {
    int saved = errno;
#if defined(__GLIBC__) && defined(_GNU_SOURCE)
    const char *said = strerror_r(e, out, n);
    if (said != out) snprintf(out, n, "%s", said);
#else
    if (strerror_r(e, out, n) != 0) snprintf(out, n, "error %d", e);
#endif
    errno = saved;
}

/* The errno values of POSIX.1 that OS.errorName and OS.syserror know. */
static const struct { int value; const char *name; } error_names[] = {
#define E(n) { n, #n },
    E(E2BIG) E(EACCES) E(EADDRINUSE) E(EADDRNOTAVAIL) E(EAFNOSUPPORT) E(EAGAIN)
    E(EALREADY) E(EBADF) E(EBADMSG) E(EBUSY) E(ECANCELED) E(ECHILD) E(ECONNABORTED)
    E(ECONNREFUSED) E(ECONNRESET) E(EDEADLK) E(EDESTADDRREQ) E(EDOM) E(EDQUOT)
    E(EEXIST) E(EFAULT) E(EFBIG) E(EHOSTUNREACH) E(EIDRM) E(EILSEQ) E(EINPROGRESS)
    E(EINTR) E(EINVAL) E(EIO) E(EISCONN) E(EISDIR) E(ELOOP) E(EMFILE) E(EMLINK)
    E(EMSGSIZE) E(EMULTIHOP) E(ENAMETOOLONG) E(ENETDOWN) E(ENETRESET) E(ENETUNREACH)
    E(ENFILE) E(ENOBUFS) E(ENODEV) E(ENOENT) E(ENOEXEC) E(ENOLCK) E(ENOLINK) E(ENOMEM)
    E(ENOMSG) E(ENOPROTOOPT) E(ENOSPC) E(ENOSYS) E(ENOTCONN) E(ENOTDIR) E(ENOTEMPTY)
    E(ENOTSOCK) E(ENOTSUP) E(ENOTTY) E(ENXIO) E(EOVERFLOW) E(EPERM) E(EPIPE)
    E(EPROTO) E(EPROTONOSUPPORT) E(EPROTOTYPE) E(ERANGE) E(EROFS) E(ESPIPE) E(ESRCH)
    E(ESTALE) E(ETIMEDOUT) E(ETXTBSY) E(EXDEV)
#undef E
};
static const size_t n_error_names = sizeof error_names / sizeof error_names[0];

const char *sys_error_name(int e) {
    for (size_t i = 0; i < n_error_names; i++)
        if (error_names[i].value == e) return error_names[i].name;
    return "";
}

int sys_error_of_name(const char *name) {
    for (size_t i = 0; i < n_error_names; i++)
        if (strcmp(error_names[i].name, name) == 0) return error_names[i].value;
    return -1;
}

int64_t sys_time_now(void) {
    struct timeval tv;
    if (gettimeofday(&tv, NULL) != 0) return 0;
    return (int64_t)tv.tv_sec * 1000000 + tv.tv_usec;
}

static int64_t microseconds(const struct timeval *tv) {
    return (int64_t)tv->tv_sec * 1000000 + tv->tv_usec;
}

int64_t sys_time_user(void) {
    struct rusage ru;
    if (getrusage(RUSAGE_SELF, &ru) != 0) return 0;
    return microseconds(&ru.ru_utime);
}

int64_t sys_time_sys(void) {
    struct rusage ru;
    if (getrusage(RUSAGE_SELF, &ru) != 0) return 0;
    return microseconds(&ru.ru_stime);
}

static int64_t nanoseconds(const struct timespec *t) {
    return (int64_t)t->tv_sec * 1000000000 + t->tv_nsec;
}

int64_t sys_clock_ns(void) {
    struct timespec t;
    return clock_gettime(CLOCK_MONOTONIC, &t) == 0 ? nanoseconds(&t) : 0;
}

int64_t sys_thread_time_ns(void) {
#ifdef CLOCK_THREAD_CPUTIME_ID
    struct timespec t;
    if (clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t) == 0) return nanoseconds(&t);
#endif
    return (sys_time_user() + sys_time_sys()) * 1000;
}

/* Linux says it in /proc: the resident pages in statm, the peaks in status
   (in kB); elsewhere getrusage has the peak resident set alone. */
void sys_mem_usage(uint64_t *resident, uint64_t *peak_resident, uint64_t *peak_virtual) {
    *resident = *peak_resident = *peak_virtual = 0;
    FILE *f = fopen("/proc/self/statm", "r");
    if (f) {
        unsigned long long size, pages;
        long page = sysconf(_SC_PAGESIZE);
        if (fscanf(f, "%llu %llu", &size, &pages) == 2 && page > 0) *resident = (uint64_t)pages * (uint64_t)page;
        fclose(f);
    }
    f = fopen("/proc/self/status", "r");
    if (f) {
        char line[256];
        unsigned long long kb;
        while (fgets(line, sizeof line, f)) {
            if (sscanf(line, "VmHWM: %llu", &kb) == 1) *peak_resident = (uint64_t)kb * 1024;
            else if (sscanf(line, "VmPeak: %llu", &kb) == 1) *peak_virtual = (uint64_t)kb * 1024;
        }
        fclose(f);
        return;
    }
    struct rusage ru;
    if (getrusage(RUSAGE_SELF, &ru) == 0) {
#if defined(__APPLE__)
        *peak_resident = (uint64_t)ru.ru_maxrss;          /* bytes there, kilobytes elsewhere */
#else
        *peak_resident = (uint64_t)ru.ru_maxrss * 1024;
#endif
    }
}

void sys_time_sleep(int64_t microseconds) {
    if (microseconds <= 0) return;
    struct timespec ts;
    ts.tv_sec = (time_t)(microseconds / 1000000);
    ts.tv_nsec = (long)(microseconds % 1000000) * 1000;
    while (nanosleep(&ts, &ts) != 0 && errno == EINTR) { }
}

static void from_tm(const struct tm *tm, int32_t parts[9]) {
    parts[0] = tm->tm_sec;  parts[1] = tm->tm_min;   parts[2] = tm->tm_hour;
    parts[3] = tm->tm_mday; parts[4] = tm->tm_mon;   parts[5] = tm->tm_year;
    parts[6] = tm->tm_wday; parts[7] = tm->tm_yday;  parts[8] = tm->tm_isdst;
}

static void to_tm(const int32_t parts[9], struct tm *tm) {
    memset(tm, 0, sizeof *tm);
    tm->tm_sec = parts[0];  tm->tm_min = parts[1];   tm->tm_hour = parts[2];
    tm->tm_mday = parts[3]; tm->tm_mon = parts[4];   tm->tm_year = parts[5];
    tm->tm_isdst = parts[8];
}

/* seconds as the system's time, which has 32 bits where the C library has no
   other: 0, or -1 (EOVERFLOW) where it cannot say them */
static int as_time(int64_t seconds, time_t *t) {
    *t = (time_t)seconds;
    if ((int64_t)*t == seconds) return 0;
    errno = EOVERFLOW;
    return -1;
}

int sys_date_parts(int64_t seconds, int local, int32_t parts[9]) {
    time_t t;
    struct tm tm;
    if (as_time(seconds, &t) != 0) return -1;
    if ((local ? localtime_r(&t, &tm) : gmtime_r(&t, &tm)) == NULL) return -1;
    from_tm(&tm, parts);
    return 0;
}

/* Days from 1970-01-01 to y-m-d of the proleptic Gregorian calendar, for
   m in 1..12 and any d (Howard Hinnant's days_from_civil). */
static int64_t days_from_civil(int64_t y, int64_t m, int64_t d) {
    y -= m <= 2;
    int64_t era = (y >= 0 ? y : y - 399) / 400;
    int64_t yoe = y - era * 400;
    int64_t doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146097 + doe - 719468;
}

int64_t sys_date_seconds(int32_t parts[9], int local) {
    struct tm tm;
    time_t t;
    if (local) {
        to_tm(parts, &tm);
        tm.tm_wday = -1;       /* mktime sets it, but where it fails */
        t = mktime(&tm);       /* which knows the time zone and its daylight saving */
        if (t == (time_t)-1 && tm.tm_wday == -1) return INT64_MIN;
    } else {
        /* timegm is not in POSIX.1-2008, and mktime cannot be made to work
           without a time zone, so the calendar arithmetic is done here. The
           fields may be out of range and are carried. */
        int64_t months = (int64_t)parts[5] + 1900;
        months = months * 12 + parts[4];
        int64_t year = months >= 0 ? months / 12 : -((-months + 11) / 12);
        int64_t month = months - year * 12;      /* 0..11 */
        int64_t days = days_from_civil(year, month + 1, parts[3]);
        int64_t seconds = days * 86400 + (int64_t)parts[2] * 3600 + (int64_t)parts[1] * 60 + parts[0];
        t = (time_t)seconds;
        if ((int64_t)t != seconds) return INT64_MIN;
    }
    if (gmtime_r(&t, &tm) == NULL) return INT64_MIN;
    if (local && localtime_r(&t, &tm) == NULL) return INT64_MIN;
    from_tm(&tm, parts);
    return (int64_t)t;
}

int sys_date_offset(int64_t seconds, int32_t *offset) {
    time_t t;
    struct tm local;
    if (as_time(seconds, &t) != 0 || localtime_r(&t, &local) == NULL) return -1;
    /* what the clock shows, read as UTC, less the time itself */
    *offset = (int32_t)(days_from_civil((int64_t)local.tm_year + 1900, local.tm_mon + 1, local.tm_mday) * 86400
                        + local.tm_hour * 3600 + local.tm_min * 60 + local.tm_sec - seconds);
    return 0;
}

int sys_date_format(const char *format, const int32_t parts[9], int local, char *out, size_t n) {
    struct tm tm;
    to_tm(parts, &tm);
    tm.tm_wday = parts[6];
    tm.tm_yday = parts[7];
    if (!local) tm.tm_isdst = 0;
    size_t k = strftime(out, n, format, &tm);
    if (k == 0 && format[0] != 0) { out[0] = 0; return 0; }
    return (int)k;
}

/* An OS.Process.status: what the command exited with, or 256 plus the
   signal that ended it (Posix.Process.fromStatus tells them apart). */
static void *set_free(size_t *words);
static void set_again(void *set, size_t words);
/* What system does (the C library's of today: a command that begins with "-" is
   no option of the shell's), but that the command begins with the signals held back that
   the program holds back. A helper's thread holds back all of them, system hands
   that on, and not every shell lets go of them: its command would not end for a
   signal. While any runs the process ignores the user's interrupt, as with
   system */
static int commands;                          /* how many do: table_lock's, and as long as it is not 0 the next too */
static struct sigaction commands_before[2];   /* what the two signals did before the first of them */
static int shell(const char *command) {
    static const int ignored[2] = {SIGINT, SIGQUIT};
    char *argv[] = {(char *)"sh", (char *)"-c", (char *)"--", (char *)command, NULL};
    struct sigaction ignore;
    sigset_t child, before, mask, defaults;
    posix_spawnattr_t how;
    pid_t pid;
    int status = -1;
    if (posix_spawnattr_init(&how) != 0) return -1;
    memset(&ignore, 0, sizeof ignore);
    ignore.sa_handler = SIG_IGN;
    TABLE_HOLD();
    if (commands++ == 0) for (int i = 0; i < 2; i++) sigaction(ignored[i], &ignore, &commands_before[i]);
    TABLE_LET_GO();
    sigemptyset(&child);
    sigaddset(&child, SIGCHLD);
    pthread_sigmask(SIG_BLOCK, &child, &before);
    mask = before;
    (void)sys_thread_began_with(&mask, sizeof mask);
    sigemptyset(&defaults);
    for (int i = 0; i < 2; i++) if (commands_before[i].sa_handler != SIG_IGN) sigaddset(&defaults, ignored[i]);
    posix_spawnattr_setsigmask(&how, &mask);
    posix_spawnattr_setsigdefault(&how, &defaults);
    posix_spawnattr_setflags(&how, POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF);
    if (posix_spawn(&pid, "/bin/sh", NULL, &how, argv, environ) != 0) status = 127 << 8;   /* (as a shell that finds nothing) */
    else while (waitpid(pid, &status, 0) < 0) if (errno != EINTR) { status = -1; break; }
    int e = errno;
    TABLE_HOLD();
    if (--commands == 0) for (int i = 0; i < 2; i++) sigaction(ignored[i], &commands_before[i], NULL);
    TABLE_LET_GO();
    pthread_sigmask(SIG_SETMASK, &before, NULL);
    posix_spawnattr_destroy(&how);
    errno = e;
    return status;
}
int sys_system(const char *command) {
    size_t words = 0;
    void *set = set_free(&words);   /* (which the program would have too: sys_thread_stays) */
    int status = shell(command);
    set_again(set, words);
    if (status == -1) return -1;
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 256 + WTERMSIG(status);
    return status;
}

char *sys_getenv(const char *name) {
    const char *value = getenv(name);
    errno = 0;
    return value ? text(value) : NULL;
}
void sys_unsetenv(const char *name) { unsetenv(name); }

/* ---------------------------------------------------------------- files */
int sys_mkdir(const char *path) { return mkdir(path, 0777); }
int sys_mkdir_mode(const char *path, int mode) { return mkdir(path, (mode_t)mode); }
int sys_rmdir(const char *path) { return rmdir(path); }
int sys_chdir(const char *path) { return chdir(path); }

char *sys_getcwd(void) {
    for (size_t size = 4096;; size *= 2) {
        char *path = malloc(size);
        if (!path) { errno = ENOMEM; return NULL; }
        if (getcwd(path, size)) return path;
        int e = errno;
        free(path);
        errno = e;
        if (e != ERANGE) return NULL;
    }
}

int sys_remove(const char *path) { return unlink(path); }
int sys_rename(const char *from, const char *to) { return rename(from, to); }

int sys_access(const char *path, int read, int write, int exec) {
    int mode = 0;
    if (read) mode |= R_OK;
    if (write) mode |= W_OK;
    if (exec) mode |= X_OK;
    if (mode == 0) mode = F_OK;
    return access(path, mode) == 0 ? 1 : 0;
}

/* 0 regular file, 1 directory, 2 symbolic link, 4 FIFO, 5 socket,
   6 character device, 7 block device, 3 anything else */
static int kind_of(mode_t mode) {
    if (S_ISREG(mode)) return 0;
    if (S_ISDIR(mode)) return 1;
    if (S_ISLNK(mode)) return 2;
    if (S_ISFIFO(mode)) return 4;
    if (S_ISSOCK(mode)) return 5;
    if (S_ISCHR(mode)) return 6;
    if (S_ISBLK(mode)) return 7;
    return 3;
}
int posix_kind(mode_t mode) { return kind_of(mode); }

int sys_file_kind(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    return kind_of(st.st_mode);
}

int sys_link_kind(const char *path) {
    struct stat st;
    if (lstat(path, &st) != 0) return -1;
    return kind_of(st.st_mode);
}

int64_t sys_file_size(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    return (int64_t)st.st_size;
}
int64_t sys_left(FILE *f) {
    struct stat st;
    off_t at = ftello(f);
    if (at < 0 || fstat(fileno(f), &st) != 0 || !S_ISREG(st.st_mode) || st.st_size < at) return -1;
    return (int64_t)(st.st_size - at);
}

int64_t sys_mod_time(const char *path) {
    struct stat st;
    if (stat(path, &st) != 0) return INT64_MIN;
    return (int64_t)st.st_mtime;
}

int sys_set_time(const char *path, int64_t seconds, int now) {
    if (now) return utime(path, NULL);
    struct utimbuf times;
    if (as_time(seconds, &times.actime) != 0) return -1;
    times.modtime = times.actime;
    return utime(path, &times);
}

int sys_utime(const char *path, int64_t access, int64_t modification) {
    struct utimbuf times;
    if (as_time(access, &times.actime) != 0 || as_time(modification, &times.modtime) != 0) return -1;
    return utime(path, &times);
}

char *sys_read_link(const char *path) {
    for (size_t size = 4096;; size *= 2) {
        char *to = malloc(size);
        if (!to) { errno = ENOMEM; return NULL; }
        ssize_t n = readlink(path, to, size);
        if (n >= 0 && (size_t)n < size) { to[n] = 0; return to; }
        int e = errno;
        free(to);
        errno = e;
        if (n < 0) return NULL;   /* else it may have been cut short */
    }
}

char *sys_real_path(const char *path) { return realpath(path, NULL); }

char *sys_tmp_name(void) {
    static const char name[] = "/runeXXXXXX";
    const char *dir = getenv("TMPDIR");
    if (!dir || !*dir) dir = "/tmp";
    size_t n = strlen(dir);
    char *path = malloc(n + sizeof name);
    if (!path) { errno = ENOMEM; return NULL; }
    memcpy(path, dir, n);
    memcpy(path + n, name, sizeof name);
    int fd = mkstemp(path);
    if (fd < 0) { int e = errno; free(path); errno = e; return NULL; }
    close(fd);
    return path;
}

int sys_file_id(const char *path, int64_t *device, int64_t *inode) {
    struct stat st;
    if (stat(path, &st) != 0) return -1;
    *device = (int64_t)st.st_dev;
    *inode = (int64_t)st.st_ino;
    return 0;
}

/* The open directory streams, and how many entries each has read, which a
   fork by a second VM reads again (sys_resume). */
typedef struct { DIR *stream; long reads; } Dir;
static Table dirs;

/* the stream d in the table, as i or the lowest free number: its number;
   -1, and d closed, where it cannot be */
static int add_dir(DIR *d, int i, long reads) {
    Dir *dir = malloc(sizeof *dir);
    if (dir) { dir->stream = d; dir->reads = reads; i = table_put(&dirs, i, dir); }
    if (!dir || i < 0) { free(dir); closedir(d); errno = ENOMEM; return -1; }
    return i;
}

int sys_open_dir(const char *path) {
    DIR *d = opendir(path);
    return d ? add_dir(d, -1, 0) : -1;
}

/* The entries "." and ".." are left out, as OS.FileSys.readDir prescribes. */
char *sys_read_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 0);
    if (!d) return NULL;
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(d->stream);
        if (!entry) return NULL;
        d->reads++;
        if (strcmp(entry->d_name, ".") != 0 && strcmp(entry->d_name, "..") != 0) return text(entry->d_name);
    }
}

int sys_rewind_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 0);
    if (!d) return -1;
    rewinddir(d->stream);
    d->reads = 0;
    return 0;
}

int sys_close_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 1);
    if (!d) return -1;
    DIR *stream = d->stream;
    free(d);
    return closedir(stream);
}

/* ---------------------------------------------------------------- descriptors */
FILE *sys_fopen(const char *path, const char *mode) { return fopen(path, mode); }
int sys_open_flags(int mode) {
    static const int flags[] = {O_RDONLY, O_WRONLY | O_CREAT | O_TRUNC, O_WRONLY | O_CREAT | O_APPEND, O_RDWR | O_CREAT, O_RDWR, O_WRONLY};
    return flags[mode];
}
static int opened_file(int fd, int mode) {
    if (fd >= 0 && mode == SYS_OPEN_APPEND) { int e = errno; (void)lseek(fd, 0, SEEK_END); errno = e; }
    return fd;
}
int sys_open_file(const char *path, int mode) { return opened_file(open(path, sys_open_flags(mode), 0666), mode); }
int sys_open_file_now(const char *path, int mode) { return opened_file(sys_openf_now(path, sys_open_flags(mode), 0666), mode); }
int sys_out_mode(int fd) { return isatty(fd) ? SYS_OUT_LINES : SYS_OUT_BLOCKS; }
void sys_stdin_back(void) { int e = errno; (void)fflush(stdin); errno = e; }   /* POSIX.1-2008, fflush: an input stream that seeks */
int sys_fileno(FILE *file) { return file ? fileno(file) : -1; }

int sys_desc_kind(int fd) {
    struct stat st;
    if (fstat(fd, &st) != 0) return -1;
    if (S_ISCHR(st.st_mode) && isatty(fd)) return 3;
    if (S_ISREG(st.st_mode)) return 0;
    if (S_ISDIR(st.st_mode)) return 1;
    if (S_ISLNK(st.st_mode)) return 2;
    if (S_ISFIFO(st.st_mode)) return 4;
    if (S_ISSOCK(st.st_mode)) return 5;
    return 6;
}

/* whether the user's interrupt, which the caller catches at flag (NULL: it
   does not), has come (sys_interrupt_catch); bit 2 is the debugger's */
static int interrupted(const volatile int *flag) {
    return flag && (__atomic_load_n(flag, __ATOMIC_ACQUIRE) & 1);
}

/* SIGURG calls a thread to what has come for it (sys_alert), and is none that
   the program waits for: a wait that every signal ends goes on after it. */
static __thread volatile sig_atomic_t called;
void sys_alerted(void) { called = 1; }
/* poll, and while it waits the signals of `during` held back and no others, in
   one step */
static int poll_letting(struct pollfd *q, nfds_t n, const struct timespec *left, const sigset_t *during) {
#if defined(__linux__)
    return ppoll(q, n, left, during);
#else
    fd_set in;
    int most = -1;
    FD_ZERO(&in);
    for (nfds_t i = 0; i < n; i++) {   /* (its callers want to read alone) */
        if (q[i].fd < 0) continue;     /* (and it is none, for poll) */
        if (q[i].fd >= FD_SETSIZE) { errno = EINVAL; return -1; }
        FD_SET(q[i].fd, &in);
        if (q[i].fd > most) most = q[i].fd;
    }
    int r = pselect(most + 1, &in, NULL, NULL, left, during);
    for (nfds_t i = 0; i < n; i++) q[i].revents = r > 0 && q[i].fd >= 0 && FD_ISSET(q[i].fd, &in) ? POLLIN : 0;
    return r;
#endif
}
/* until something can be read, for so many milliseconds or below 0 for as long
   as it takes, and no longer than until another signal than this one. What is
   left of the time follows this one, unless that was sent for the user's
   interrupt, which another thread had. The thread takes signals while it waits
   and at no other time, so that none comes between the look at *interrupt and
   the wait, and it is known which wait this one ended. (Another that comes with
   it, in the same wait, is taken for it: the system does not say) */
static int poll_on(struct pollfd *q, nfds_t n, int64_t ms, const volatile int *interrupt) {
    int64_t until = ms < 0 ? 0 : sys_clock_ns() + 1000000 * ms;
    sigset_t all, was;
    sigfillset(&all);
    pthread_sigmask(SIG_BLOCK, &all, &was);
    int r = -1, e = EINTR;
    while (!interrupted(interrupt)) {
        int64_t ns = ms < 0 ? 0 : until - sys_clock_ns();
        if (ns < 0) ns = 0;
        struct timespec left = { (time_t)(ns / 1000000000), (long)(ns % 1000000000) };
        called = 0;
        r = poll_letting(q, n, ms < 0 ? NULL : &left, &was);
        e = errno;
        if (r >= 0 || e != EINTR || !called) break;
    }
    pthread_sigmask(SIG_SETMASK, &was, NULL);
    errno = e;
    return r;
}

/* what has come of what was asked of q. One that is over or has failed is ready
   for reading and for writing, neither of which waits, whatever else is said
   of it */
static int poll_says(const struct pollfd *q) {
    int r = q->revents;
    if (r & (POLLHUP | POLLERR)) r |= POLLIN | POLLOUT;
    r &= q->events;
    return ((r & POLLIN) ? 1 : 0) | ((r & POLLOUT) ? 2 : 0) | ((r & POLLPRI) ? 4 : 0);
}
int sys_poll(const int *fds, int *events, int n, int64_t microseconds, const volatile int *interrupt) {
    if (n < 0) { errno = EINVAL; return -1; }
    struct pollfd *items = malloc((size_t)(n > 0 ? n : 1) * sizeof *items);
    if (!items) { errno = ENOMEM; return -1; }
    for (int i = 0; i < n; i++) {
        items[i].fd = fds[i];
        items[i].events = (short)(((events[i] & 1) ? POLLIN : 0) |
                                  ((events[i] & 2) ? POLLOUT : 0) |
                                  ((events[i] & 4) ? POLLPRI : 0));
        items[i].revents = 0;
    }
    /* in waits of at most about eleven days, so that the milliseconds fit
       an int; a signal ends one whatever SA_RESTART says, and it is begun
       again with the time that is left unless the signal was the user's
       interrupt, caught, which the primitive raises (docs/runtime.md,
       Interrupts) */
    int64_t deadline = microseconds < 0 || microseconds > ((int64_t)1 << 62) ? -1 : sys_clock_ns() / 1000 + microseconds;
    int ready;
    for (;;) {
        int timeout = -1;
        if (deadline >= 0) {
            int64_t left = deadline - sys_clock_ns() / 1000;
            left = left <= 0 ? 0 : (left + 999) / 1000;
            timeout = left > 1000000000 ? 1000000000 : (int)left;
        }
#if defined(__linux__)
        if (interrupt && timeout != 0) ready = poll_on(items, (nfds_t)n, timeout, interrupt);
        else
#endif
        ready = poll(items, (nfds_t)n, timeout);
        if (ready > 0) {
            ready = 0;
            for (int i = 0; i < n; i++) {
                if (poll_says(&items[i]) || (items[i].revents & POLLNVAL)) ready++;
                else if (items[i].revents) items[i].fd = -1;   /* over, and asked for neither: the others are waited for */
            }
            if (ready > 0) break;
            continue;
        }
        if (ready == 0) {
            if (deadline < 0 || sys_clock_ns() / 1000 >= deadline) break;
            continue;
        }
        if (errno != EINTR || interrupted(interrupt)) break;
    }
    if (ready >= 0) for (int i = 0; i < n; i++) events[i] = items[i].fd < 0 ? SYS_POLL_OVER : poll_says(&items[i]);
    free(items);
    return ready;
}

/* ---------------------------------------------------------------- constants */
static const struct { const char *name; int64_t value; } constants[] = {
#define C(n) { #n, (int64_t)n },
    /* the errors of POSIX.1 */
    C(E2BIG) C(EACCES) C(EADDRINUSE) C(EADDRNOTAVAIL) C(EAFNOSUPPORT) C(EAGAIN) C(EWOULDBLOCK)
    C(EALREADY) C(EBADF) C(EBADMSG) C(EBUSY) C(ECANCELED) C(ECHILD) C(ECONNABORTED)
    C(ECONNREFUSED) C(ECONNRESET) C(EDEADLK) C(EDESTADDRREQ) C(EDOM) C(EDQUOT)
    C(EEXIST) C(EFAULT) C(EFBIG) C(EHOSTUNREACH) C(EIDRM) C(EILSEQ) C(EINPROGRESS)
    C(EINTR) C(EINVAL) C(EIO) C(EISCONN) C(EISDIR) C(ELOOP) C(EMFILE) C(EMLINK)
    C(EMSGSIZE) C(EMULTIHOP) C(ENAMETOOLONG) C(ENETDOWN) C(ENETRESET) C(ENETUNREACH)
    C(ENFILE) C(ENOBUFS) C(ENODEV) C(ENOENT) C(ENOEXEC) C(ENOLCK) C(ENOLINK) C(ENOMEM)
    C(ENOMSG) C(ENOPROTOOPT) C(ENOSPC) C(ENOSYS) C(ENOTCONN) C(ENOTDIR) C(ENOTEMPTY)
    C(ENOTSOCK) C(ENOTSUP) C(ENOTTY) C(ENXIO) C(EOVERFLOW) C(EPERM) C(EPIPE)
    C(EPROTO) C(EPROTONOSUPPORT) C(EPROTOTYPE) C(ERANGE) C(EROFS) C(ESPIPE) C(ESRCH)
    C(ESTALE) C(ETIMEDOUT) C(ETXTBSY) C(EXDEV)
    /* signals */
    C(SIGABRT) C(SIGALRM) C(SIGBUS) C(SIGCHLD) C(SIGCONT) C(SIGFPE) C(SIGHUP)
    C(SIGILL) C(SIGINT) C(SIGKILL) C(SIGPIPE) C(SIGQUIT) C(SIGSEGV) C(SIGSTOP)
    C(SIGTERM) C(SIGTSTP) C(SIGTTIN) C(SIGTTOU) C(SIGUSR1) C(SIGUSR2)
    /* opening a file */
    C(O_RDONLY) C(O_WRONLY) C(O_RDWR) C(O_APPEND) C(O_CREAT) C(O_EXCL) C(O_NOCTTY)
    C(O_NONBLOCK) C(O_SYNC) C(O_TRUNC)
    /* the bits of a file mode */
    C(S_IRUSR) C(S_IWUSR) C(S_IXUSR) C(S_IRWXU) C(S_IRGRP) C(S_IWGRP) C(S_IXGRP)
    C(S_IRWXG) C(S_IROTH) C(S_IWOTH) C(S_IXOTH) C(S_IRWXO) C(S_ISUID) C(S_ISGID)
    /* where a seek starts, what fcntl does, how to wait */
    C(SEEK_SET) C(SEEK_CUR) C(SEEK_END)
    C(F_DUPFD) C(F_GETFD) C(F_SETFD) C(F_GETFL) C(F_SETFL) C(FD_CLOEXEC)
    C(F_GETLK) C(F_SETLK) C(F_SETLKW) C(F_RDLCK) C(F_WRLCK) C(F_UNLCK)
    /* the terminal (Posix.TTY) */
    C(BRKINT) C(ICRNL) C(IGNBRK) C(IGNCR) C(IGNPAR) C(INLCR) C(INPCK) C(ISTRIP)
    C(IXOFF) C(IXON) C(PARMRK) C(OPOST) C(CLOCAL) C(CREAD) C(CS5) C(CS6) C(CS7)
    C(CS8) C(CSIZE) C(CSTOPB) C(HUPCL) C(PARENB) C(PARODD) C(ECHO) C(ECHOE)
    C(ECHOK) C(ECHONL) C(ICANON) C(IEXTEN) C(ISIG) C(NOFLSH) C(TOSTOP)
    C(VEOF) C(VEOL) C(VERASE) C(VINTR) C(VKILL) C(VMIN) C(VQUIT) C(VSUSP)
    C(VTIME) C(VSTART) C(VSTOP) C(NCCS)
    C(B0) C(B50) C(B75) C(B110) C(B134) C(B150) C(B200) C(B300) C(B600) C(B1200)
    C(B1800) C(B2400) C(B4800) C(B9600) C(B19200) C(B38400)
    C(TCSANOW) C(TCSADRAIN) C(TCSAFLUSH) C(TCOOFF) C(TCOON) C(TCIOFF) C(TCION)
    C(TCIFLUSH) C(TCOFLUSH) C(TCIOFLUSH)
    /* the limits of pathconf */
    C(_PC_LINK_MAX) C(_PC_MAX_CANON) C(_PC_MAX_INPUT) C(_PC_NAME_MAX) C(_PC_PATH_MAX)
    C(_PC_PIPE_BUF) C(_PC_CHOWN_RESTRICTED) C(_PC_NO_TRUNC) C(_PC_VDISABLE)
    C(_PC_SYNC_IO) C(_PC_ASYNC_IO) C(_PC_PRIO_IO) C(_PC_FILESIZEBITS)
    C(WNOHANG) C(WUNTRACED)
    /* sockets */
    C(AF_INET) C(AF_INET6) C(AF_UNIX) C(SOCK_STREAM) C(SOCK_DGRAM) C(SOL_SOCKET)
    C(SO_DEBUG) C(SO_REUSEADDR) C(SO_KEEPALIVE) C(SO_DONTROUTE) C(SO_LINGER)
    C(SO_BROADCAST) C(SO_OOBINLINE) C(SO_SNDBUF) C(SO_RCVBUF) C(SO_TYPE) C(SO_ERROR)
    C(MSG_OOB) C(MSG_PEEK) C(MSG_DONTROUTE)
    C(SHUT_RD) C(SHUT_WR) C(SHUT_RDWR)
    C(IPPROTO_TCP) C(TCP_NODELAY)
#undef C
};
static const size_t n_constants = sizeof constants / sizeof constants[0];

int64_t sys_const(const char *name) {
    for (size_t i = 0; i < n_constants; i++)
        if (strcmp(constants[i].name, name) == 0) return constants[i].value;
    return -1;
}

/* ---------------------------------------------------------------- processes */
/* The child has the thread that forked and no other, so the locks are taken
   first: one another thread held would be held in the child for ever. */
int sys_fork(void) {
    sigset_t before;
    pthread_mutex_lock(&term_lock);
    pthread_mutex_lock(&table_lock);
    signals_hold(&before);
    pid_t pid = fork();
    signals_let_go(&before);
    pthread_mutex_unlock(&table_lock);
    pthread_mutex_unlock(&term_lock);
    return (int)pid;
}

/* fork by a second VM (runtime/image.c): POSIX has fork, and this is only taken
   under runevm --emulate-fork, to test on POSIX what Windows has to do.
   The child is this process forked and made runevm again from
   /proc/self/exe (so Linux alone), which keeps the descriptors, the
   working directory and the umask. What exec loses is carried: each
   descriptor's close-on-exec is cleared before it and set again in the
   child, and each directory stream is opened anew there and read on to
   where the parent's stood. */
int sys_has_fork(void) { return 1; }
static void pipe_hold(sigset_t *old);
static void pipe_release(int fd, int epipe, const sigset_t *old);
static void pipe_let_go(void);
FILE *sys_fork_start(SysFork *f) {
    long limit = sysconf(_SC_OPEN_MAX);
    if (limit < 0 || limit > 65536) limit = 65536;
    int *cloexec = malloc((size_t)limit * sizeof(int));
    if (!cloexec) { errno = ENOMEM; return NULL; }
    uint32_t n = 0;
    for (int fd = 0; fd < limit; fd++) {
        int flags = fcntl(fd, F_GETFD);
        if (flags >= 0 && (flags & FD_CLOEXEC)) cloexec[n++] = fd;
    }
    int p[2];
    if (pipe(p) != 0) { free(cloexec); return NULL; }
    fcntl(p[1], F_SETFD, FD_CLOEXEC);
    char token[32];
    snprintf(token, sizeof token, "%d", p[0]);
    pid_t pid = fork();
    if (pid < 0) { int e = errno; close(p[0]); close(p[1]); free(cloexec); errno = e; return NULL; }
    if (pid == 0) {
        for (uint32_t i = 0; i < n; i++) fcntl(cloexec[i], F_SETFD, 0);
        (void)sys_thread_stays(NULL, 0);
        execl("/proc/self/exe", "runevm", "--resume", token, (char *)NULL);
        _exit(127);
    }
    close(p[0]);
    /* a child that is gone before it has read everything must not end
       this process by SIGPIPE, which this thread holds back until
       sys_fork_finish takes what came of it */
    sigset_t old;
    pipe_hold(&old);
    FILE *out = fdopen(p[1], "wb");
    if (!out) {
        int e = errno;
        close(p[1]);
        waitpid(pid, NULL, 0);
        pipe_release(-1, 0, &old);
        free(cloexec);
        errno = e;
        return NULL;
    }
    f->child = pid;
    f->pipe_held = !sigismember(&old, SIGPIPE);
    setvbuf(out, NULL, _IOFBF, 1 << 20);   /* the image is the whole heap */
    fwrite(&n, sizeof n, 1, out);
    fwrite(cloexec, sizeof(int), n, out);
    free(cloexec);
    pthread_mutex_lock(&table_lock);
    uint32_t ndirs = 0;
    for (int i = 0; i < dirs.length; i++) if (dirs.at[i]) ndirs++;
    fwrite(&ndirs, sizeof ndirs, 1, out);
    for (int i = 0; i < dirs.length; i++) {
        Dir *d = dirs.at[i];
        if (!d) continue;
        int fd = dirfd(d->stream);
        fwrite(&i, sizeof i, 1, out);
        fwrite(&fd, sizeof fd, 1, out);
        fwrite(&d->reads, sizeof d->reads, 1, out);
    }
    pthread_mutex_unlock(&table_lock);
    return out;
}
int64_t sys_fork_finish(const SysFork *f, FILE *image) {
    fclose(image);
    if (f->pipe_held) pipe_let_go();
    return f->child;
}
FILE *sys_resume(const char *token) {
    char *end;
    errno = 0;
    long fd = strtol(token, &end, 10);
    if (errno != 0 || end == token || *end != 0 || fd < 0 || fd > INT_MAX) { errno = EINVAL; return NULL; }
    FILE *in = fdopen((int)fd, "rb");
    if (!in) return NULL;
    setvbuf(in, NULL, _IOFBF, 1 << 20);
    uint32_t n = 0;
    if (fread(&n, sizeof n, 1, in) != 1) { fclose(in); errno = EIO; return NULL; }
    for (uint32_t i = 0; i < n; i++) {
        int cloexec;
        if (fread(&cloexec, sizeof cloexec, 1, in) != 1) { fclose(in); errno = EIO; return NULL; }
        fcntl(cloexec, F_SETFD, FD_CLOEXEC);
    }
    uint32_t ndirs = 0;
    if (fread(&ndirs, sizeof ndirs, 1, in) != 1) { fclose(in); errno = EIO; return NULL; }
    for (uint32_t k = 0; k < ndirs; k++) {
        int i, dfd;
        long reads;
        if (fread(&i, sizeof i, 1, in) != 1 || fread(&dfd, sizeof dfd, 1, in) != 1 ||
            fread(&reads, sizeof reads, 1, in) != 1 || i < 0) { fclose(in); errno = EIO; return NULL; }
        char proc[64];
        snprintf(proc, sizeof proc, "/proc/self/fd/%d", dfd);
        int again = open(proc, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
        DIR *d = again >= 0 ? fdopendir(again) : NULL;
        if (!d && again >= 0) close(again);
        close(dfd);
        if (!d) continue;
        long r = 0;
        while (r < reads && readdir(d)) r++;
        add_dir(d, i, r);
    }
    return in;
}

int sys_exec(const char *path, char *const argv[], char *const envp[], int search) {
    (void)sys_thread_stays(NULL, 0);
    if (search) {
        /* execvp takes this process's environment, which is its own again
           where the program cannot be run */
        char **own = environ;
        if (envp) environ = (char **)envp;
        execvp(path, argv);
        environ = own;
    } else {
        execve(path, argv, envp ? envp : environ);
    }
    return -1;
}

/* In the child of a fork: fds are its descriptors 0, 1 and 2, which the
   program it becomes keeps, and are closed where they were others; -1 leaves
   one as it is. One of 0 to 2 that is to be another of them is moved out of
   the way first: {0, 2, 1} exchanges two. */
static void child_takes(const int fds[3]) {
    int from[3];
    for (int i = 0; i < 3; i++) {
        from[i] = fds[i];
        if (fds[i] >= 0 && fds[i] < 3 && fds[i] != i && (from[i] = fcntl(fds[i], F_DUPFD_CLOEXEC, 3)) < 0) _exit(126);
    }
    for (int i = 0; i < 3; i++)
        if (from[i] == i) (void)fcntl(i, F_SETFD, 0);
        else if (from[i] >= 0 && dup2(from[i], i) < 0) _exit(126);
    for (int i = 0; i < 3; i++) if (fds[i] > 2) close(fds[i]);
}
/* fork, then the descriptors of the child (child_takes), then exec, and 126
   if that fails, as a shell has it. */
int64_t sys_spawn(const char *path, char *const argv[], char *const envp[], int search, const int fds[3]) {
    pid_t pid = fork();
    if (pid != 0) return pid < 0 ? -1 : (int64_t)pid;
    child_takes(fds);
    sys_exec(path, argv, envp, search);
    _exit(126);
}

int sys_child_ended(int64_t pid, int wait) {
    siginfo_t s;
    int r;
    do {
        s.si_pid = 0;
        r = waitid(P_PID, (id_t)pid, &s, WEXITED | WNOWAIT | (wait ? 0 : WNOHANG));
    } while (r != 0 && errno == EINTR);
    return r != 0 ? -1 : s.si_pid != 0;
}
int sys_waitpid(int64_t pid, int flags, int64_t out[3]) {
    int status = 0;
    pid_t got = waitpid((pid_t)pid, &status, flags);
    if (got < 0) return -1;
    out[0] = (int64_t)got;
    if (WIFEXITED(status)) { out[1] = 0; out[2] = WEXITSTATUS(status); }
    else if (WIFSIGNALED(status)) { out[1] = 1; out[2] = WTERMSIG(status); }
    else if (WIFSTOPPED(status)) { out[1] = 2; out[2] = WSTOPSIG(status); }
    else { out[1] = 0; out[2] = 0; }
    return 0;
}

int sys_kill(int64_t pid, int signal) { return kill((pid_t)pid, signal); }

/* What a test runner needs of its children (sys.h). wait4 is BSD's, which
   glibc and the BSDs give and the strict POSIX of this file's macros does
   not declare. */
extern pid_t wait4(pid_t pid, int *status, int options, struct rusage *usage);

static void limit(int resource, int64_t value) {
    if (value < 0) return;
    struct rlimit r;
    if (getrlimit(resource, &r) != 0) return;
    rlim_t v = (rlim_t)value;
    r.rlim_cur = r.rlim_max != RLIM_INFINITY && v > r.rlim_max ? r.rlim_max : v;
    setrlimit(resource, &r);
}

int64_t sys_spawn_with(const char *path, char *const argv[], char *const envp[], int search, const int fds[3],
                       const char *dir, int group, int defaults, const int64_t limits[4]) {
    pid_t pid = fork();
    if (pid > 0) {
        /* in the parent too, so that a signal to the group reaches the child
           however soon it is sent */
        if (group) setpgid(pid, pid);
        return (int64_t)pid;
    }
    if (pid < 0) return -1;
    if (group && setpgid(0, 0) != 0) _exit(126);
    if (defaults) {
        sigset_t none;
        sigemptyset(&none);
        sigprocmask(SIG_SETMASK, &none, NULL);
        for (int sig = 1; sig < 65; sig++) signal(sig, SIG_DFL);
    }
    limit(RLIMIT_AS, limits[0]);
    limit(RLIMIT_CPU, limits[1]);
    limit(RLIMIT_FSIZE, limits[2]);
    limit(RLIMIT_CORE, limits[3]);
    if (dir && chdir(dir) != 0) _exit(126);
    child_takes(fds);
    sys_exec(path, argv, envp, search);
    _exit(126);
}

/* Pseudo-terminals: the master is owned by an entry of the table, never by
   a borrowed SML descriptor. The child owns a fresh session and controlling
   terminal. */
static Table ptys;
#if !defined(__linux__)
/* a copy of what ptsname answers in the C library's own buffer */
static int ptsname_r(int fd, char *out, size_t n) {
    pthread_mutex_lock(&table_lock);
    const char *name = ptsname(fd);
    int e = !name ? (errno ? errno : ENOTTY) : strlen(name) >= n ? ERANGE : 0;
    if (e == 0) memcpy(out, name, strlen(name) + 1);
    pthread_mutex_unlock(&table_lock);
    return e;
}
#endif
int64_t sys_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *dir,
                      int columns, int rows, int out[3]) {
    if (columns < 1 || columns > 32767 || rows < 1 || rows > 32767) { errno = EINVAL; return -1; }
    int master = posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC);
    if (master < 0) return -1;
    int *session = malloc(sizeof *session);
    int slot = -1, e = ENOMEM;
    pid_t pid = -1;
    char name[PATH_MAX];
    struct winsize size = { (unsigned short)rows, (unsigned short)columns, 0, 0 };
    if (!session) goto failed;
    *session = master;
    if (grantpt(master) != 0 || unlockpt(master) != 0) { e = errno; goto failed; }
    if ((e = ptsname_r(master, name, sizeof name)) != 0) goto failed;
    if (ioctl(master, TIOCSWINSZ, &size) != 0 || (slot = table_put(&ptys, -1, session)) < 0) { e = errno; goto failed; }
    fflush(stdout); fflush(stderr);
    pid = fork();
    if (pid < 0) { e = errno; goto failed; }
    if (pid == 0) {
        if (setsid() < 0) _exit(126);
        int slave = open(name, O_RDWR);
        if (slave < 0 || ioctl(slave, TIOCSCTTY, 0) < 0) _exit(126);
        if (dir && chdir(dir) < 0) _exit(126);
        sigset_t empty;
        sigemptyset(&empty); sigprocmask(SIG_SETMASK, &empty, NULL);
        for (int sig = 1; sig < 65; sig++) signal(sig, SIG_DFL);
        /* (either may be one of 0 to 2 where this process has that closed) */
        child_takes((const int[3]){ slave, slave, slave });
        if (master > 2) close(master);
        sys_exec(path, argv, envp, 0);
        _exit(126);
    }
    out[0] = out[1] = master; out[2] = slot;
    return pid;
failed:
    if (slot >= 0) table_entry(&ptys, slot, 1);
    free(session);
    close(master);
    errno = e;
    return -1;
}
int sys_pty_resize(int token, int columns, int rows) {
    int *session = table_entry(&ptys, token, 0);
    if (!session) return -1;
    if (columns < 1 || columns > 32767 || rows < 1 || rows > 32767) { errno = EINVAL; return -1; }
    struct winsize size = { (unsigned short)rows, (unsigned short)columns, 0, 0 };
    return ioctl(*session, TIOCSWINSZ, &size);
}
int sys_pty_close(int token) {
    int *session = table_entry(&ptys, token, 1);
    if (!session) return -1;
    int fd = *session;
    free(session);
    return close(fd);
}

int sys_wait_usage(int64_t pid, int flags, int64_t out[6]) {
    int status = 0;
    struct rusage u;
    memset(&u, 0, sizeof u);
    pid_t got = wait4((pid_t)pid, &status, (flags & 1) ? WNOHANG : 0, &u);
    if (got < 0) return -1;
    out[0] = (int64_t)got;
    out[1] = out[2] = out[3] = out[4] = out[5] = 0;
    if (got == 0) return 0;
    if (WIFEXITED(status)) { out[1] = 0; out[2] = WEXITSTATUS(status); }
    else if (WIFSIGNALED(status)) { out[1] = 1; out[2] = WTERMSIG(status); }
    else if (WIFSTOPPED(status)) { out[1] = 2; out[2] = WSTOPSIG(status); }
    out[3] = (int64_t)u.ru_utime.tv_sec * 1000000 + u.ru_utime.tv_usec;
    out[4] = (int64_t)u.ru_stime.tv_sec * 1000000 + u.ru_stime.tv_usec;
#if defined(__APPLE__)
    out[5] = (int64_t)u.ru_maxrss / 1024;   /* bytes there, kilobytes elsewhere */
#else
    out[5] = (int64_t)u.ru_maxrss;
#endif
    return 0;
}

int sys_kill_group(int64_t pid, int signal) {
    if (pid <= 0) { errno = EINVAL; return -1; }
    return kill(-(pid_t)pid, signal);
}

/* ---- the machine (topology.h) */
#if defined(__linux__)
/* the numbers N of a directory's names that begin so and go on with nothing
   else, as a list */
static char *numbered_names(const char *directory, const char *prefix) {
    DIR *d = opendir(directory);
    if (!d) return NULL;
    size_t begin = strlen(prefix), n = 0, room = 64;
    char *list = malloc(room);
    if (list) *list = 0;
    for (struct dirent *entry; list && (entry = readdir(d)); ) {
        const char *digits = entry->d_name + begin;
        size_t more = 0;
        if (strncmp(entry->d_name, prefix, begin) != 0) continue;
        while (digits[more] >= '0' && digits[more] <= '9') more++;
        if (!more || digits[more]) continue;
        if (n + more + 2 > room) {
            char *wider = realloc(list, room = (n + more + 2) * 2);
            if (!wider) { free(list); list = NULL; break; }
            list = wider;
        }
        if (n) list[n++] = ',';
        memcpy(list + n, digits, more + 1);
        n += more;
    }
    closedir(d);
    return list;
}
/* the processors the thread may run on, in so many words: the kernel says
   EINVAL to a mask shorter than its own */
static unsigned long *affinity(size_t *words) {
    for (size_t n = 16; n <= 1 << 14; n *= 2) {     /* up to 2^20 processors */
        unsigned long *mask = calloc(n, sizeof *mask);
        if (!mask) return NULL;
        *words = n;
        if (sched_getaffinity(0, n * sizeof *mask, (cpu_set_t *)(void *)mask) == 0) return mask;
        int short_ = errno == EINVAL;
        free(mask);
        if (!short_) return NULL;
    }
    return NULL;
}
static char *affinity_list(void) {
    size_t n;
    unsigned long *mask = affinity(&n);
    if (!mask) return NULL;
    const size_t width = 8 * sizeof *mask;
    size_t room = n * width * 9 + 1, at = 0;    /* (a comma, 7 digits and to spare for each) */
    char *list = malloc(room);
    if (list) {
        *list = 0;
        for (size_t i = 0; i < n * width; i++)
            if (mask[i / width] >> i % width & 1) {
                int put = snprintf(list + at, room - at, "%s%lu", at ? "," : "", (unsigned long)i);
                if (put < 0 || (size_t)put >= room - at) break;    /* (never: the room is for all) */
                at += (size_t)put;
            }
    }
    free(mask);
    return list;
}
/* what the process had as the first of its threads was held to a set, which
   is before there are others. A thread has its maker's mask, and a program
   that of the thread that starts it, so both are given this one back
   (threads_posix.c, sys_exec) */
static unsigned long *whole;
static size_t whole_words;
int sys_thread_stays(const uint64_t *set, size_t words) {
    if (!set) return whole ? sched_setaffinity(0, whole_words * sizeof *whole, (const cpu_set_t *)(const void *)whole) : 0;
    if (!whole && !(whole = affinity(&whole_words))) return -1;
    return sched_setaffinity(0, words * sizeof *set, (const cpu_set_t *)(const void *)set);
}
/* the calling thread held to no set, and to the one it had again: NULL where
   no thread is held to any */
static void *set_free(size_t *words) {
    unsigned long *set = whole ? affinity(words) : NULL;
    if (set) (void)sys_thread_stays(NULL, 0);
    return set;
}
static void set_again(void *set, size_t words) {
    int e = errno;
    if (set) (void)sched_setaffinity(0, words * sizeof(unsigned long), (const cpu_set_t *)set);
    free(set);
    errno = e;
}
char *sys_topology_file(const char *root, const char *path) {
    if (strcmp(path, "affinity") == 0) {
        if (!*root) return affinity_list();
        errno = ENOENT;
        return NULL;
    }
    size_t base = strlen(root) + 1, n = base + strlen(path);
    char *name = malloc(n + 1);
    if (!name) return NULL;
    snprintf(name, n + 1, "%s/%s", root, path);
    char *text = NULL;
    if (n > base && name[n - 1] == '*') {
        name[n - 1] = 0;
        size_t last = n - 1;
        while (name[last - 1] != '/') last--;
        name[last - 1] = 0;
        text = numbered_names(name, name + last);
    } else {
        int fd = open(name, O_RDONLY | O_CLOEXEC);
        size_t room = 512, have = 0;
        ssize_t got = 1;
        if (fd >= 0) text = malloc(room);
        while (text && got > 0) {
            if (have + 1 == room) {
                char *wider = realloc(text, room *= 2);
                if (!wider) { got = -1; break; }
                text = wider;
            }
            do got = read(fd, text + have, room - have - 1); while (got < 0 && errno == EINTR);
            if (got > 0) have += (size_t)got;
        }
        if (text && got < 0) { free(text); text = NULL; }
        if (text) text[have] = 0;
        if (fd >= 0) close(fd);
    }
    free(name);
    return text;
}
#else
/* another system says how many processors there are, as the list of them */
int sys_thread_stays(const uint64_t *set, size_t words) { (void)set; (void)words; errno = ENOSYS; return -1; }
static void *set_free(size_t *words) { (void)words; return NULL; }
static void set_again(void *set, size_t words) { (void)set; (void)words; }
char *sys_topology_file(const char *root, const char *path) {
    long n = sysconf(_SC_NPROCESSORS_ONLN);
    if (*root || strcmp(path, "sys/devices/system/cpu/online") != 0 || n < 1) { errno = ENOENT; return NULL; }
    char *list = malloc(32);
    if (list) snprintf(list, 32, "0-%ld", n - 1);
    return list;
}
#endif
int sys_topology(struct Topology *t, int what) { (void)t; (void)what; errno = ENOSYS; return -1; }
int sys_alarm(int seconds) { return (int)alarm((unsigned)seconds); }
void sys_alarm_rings(void) { raise(SIGALRM); }
void sys_interrupt_rings(void) { raise(SIGINT); }
int sys_pause(const volatile int *interrupt) { (void)poll_on(NULL, 0, -1, interrupt); return 0; }
static void term_restore(void);
#ifdef RUNE_COV
/* the coverage guard's gcov builds of the VMs (make guard-vms): their
   counters, which _exit would lose */
extern void __gcov_dump(void);
#endif
#ifdef RUNE_PCCOV
unsigned char *pccov_map;
static size_t pccov_len;
static char *pccov_text;
static size_t pccov_text_len;
void pccov_start(size_t code_len, char *positions, size_t positions_len) {
    pccov_map = calloc(code_len ? code_len : 1, 1);
    pccov_len = code_len;
    pccov_text = positions;
    pccov_text_len = positions_len;
}
static void pccov_write(int fd, const unsigned char *b, size_t n) {
    off_t at = 0;
    while (n > 0) {
        ssize_t k = pwrite(fd, b, n, at);
        if (k <= 0) return;
        b += k; n -= (size_t)k; at += k;
    }
}
void pccov_flush(void) {
    const char *dir = getenv("RUNE_PCCOV");
    if (!pccov_map || !dir) return;
    char path[PATH_MAX];
    snprintf(path, sizeof path, "%s/positions", dir);
    int fd = open(path, O_WRONLY | O_CREAT | O_EXCL, 0644);
    if (fd >= 0) { pccov_write(fd, (const unsigned char *)pccov_text, pccov_text_len); close(fd); }
    snprintf(path, sizeof path, "%s/map", dir);
    fd = open(path, O_RDWR | O_CREAT, 0644);
    struct flock lock = {0};
    lock.l_type = F_WRLCK;
    lock.l_whence = SEEK_SET;
    if (fd >= 0 && fcntl(fd, F_SETLKW, &lock) == 0) {
        unsigned char *old = calloc(pccov_len ? pccov_len : 1, 1);
        if (old) {
            size_t have = 0;
            while (have < pccov_len) {
                ssize_t k = pread(fd, old + have, pccov_len - have, (off_t)have);
                if (k <= 0) break;
                have += (size_t)k;
            }
            for (size_t i = 0; i < have; i++) pccov_map[i] |= old[i];
            pccov_write(fd, pccov_map, pccov_len);
            free(old);
        }
    }
    if (fd >= 0) close(fd);   /* and the lock with it */
    free(pccov_map);
    pccov_map = NULL;
}
#endif
void sys_exit_now(int status) {
    term_restore();
#ifdef RUNE_PCCOV
    pccov_flush();
#endif
#ifdef RUNE_COV
    __gcov_dump();
#endif
    _exit(status);
}
int64_t sys_getpid(void) { return (int64_t)getpid(); }
int64_t sys_getppid(void) { return (int64_t)getppid(); }
int64_t sys_getuid(void) { return (int64_t)getuid(); }
int64_t sys_geteuid(void) { return (int64_t)geteuid(); }
int64_t sys_getgid(void) { return (int64_t)getgid(); }
int64_t sys_getegid(void) { return (int64_t)getegid(); }
int sys_setuid(int64_t uid) { return setuid((uid_t)uid); }
int sys_setgid(int64_t gid) { return setgid((gid_t)gid); }

int sys_getgroups(int64_t *out, int n) {
    if (n <= 0) return getgroups(0, NULL);
    gid_t *buffer = malloc((size_t)n * sizeof *buffer);
    if (!buffer) { errno = ENOMEM; return -1; }
    int k = getgroups(n, buffer);
    for (int i = 0; i < k; i++) out[i] = (int64_t)buffer[i];
    free(buffer);
    return k;
}

char *sys_getlogin(void) {
    char name[1024];
    int e = getlogin_r(name, sizeof name);
    if (e != 0) { errno = e; return NULL; }
    return text(name);
}
int64_t sys_getpgrp(void) { return (int64_t)getpgrp(); }
int64_t sys_setsid(void) { return (int64_t)setsid(); }
int sys_setpgid(int64_t pid, int64_t pgid) { return setpgid((pid_t)pid, (pid_t)pgid); }

char *sys_uname(void) {
    struct utsname u;
    if (uname(&u) != 0) return NULL;
    Entry b = { NULL, 0, 0, 0 };
    entry_text(&b, u.sysname);
    entry_text(&b, u.nodename);
    entry_text(&b, u.release);
    entry_text(&b, u.version);
    entry_text(&b, u.machine);
    return entry_done(&b);
}

int sys_times(int64_t out[5]) {
    struct tms t;
    clock_t elapsed = times(&t);
    if (elapsed == (clock_t)-1) return -1;
    long per = sysconf(_SC_CLK_TCK);
    if (per <= 0) per = 100;
    int64_t micros = 1000000 / per;
    out[0] = (int64_t)elapsed * micros;
    out[1] = (int64_t)t.tms_utime * micros;
    out[2] = (int64_t)t.tms_stime * micros;
    out[3] = (int64_t)t.tms_cutime * micros;
    out[4] = (int64_t)t.tms_cstime * micros;
    return 0;
}

char *sys_environ(void) {
    Entry b = { NULL, 0, 0, 0 };
    for (char **e = environ; *e; e++) entry_text(&b, *e);
    return entry_done(&b);
}

char *sys_ctermid(void) {
    char name[L_ctermid];
    return text(ctermid(name));
}
char *sys_ttyname(int fd) {
    char name[PATH_MAX];
    int e = ttyname_r(fd, name, sizeof name);
    if (e != 0) { errno = e; return NULL; }
    return text(name);
}
int sys_isatty(int fd) { return isatty(fd) ? 1 : 0; }

int64_t sys_sysconf(const char *name) {
    int which;
    if (strcmp(name, "ARG_MAX") == 0) which = _SC_ARG_MAX;
    else if (strcmp(name, "CHILD_MAX") == 0) which = _SC_CHILD_MAX;
    else if (strcmp(name, "CLK_TCK") == 0) which = _SC_CLK_TCK;
    else if (strcmp(name, "NGROUPS_MAX") == 0) which = _SC_NGROUPS_MAX;
    else if (strcmp(name, "OPEN_MAX") == 0) which = _SC_OPEN_MAX;
    else if (strcmp(name, "STREAM_MAX") == 0) which = _SC_STREAM_MAX;
    else if (strcmp(name, "TZNAME_MAX") == 0) which = _SC_TZNAME_MAX;
    else if (strcmp(name, "JOB_CONTROL") == 0) which = _SC_JOB_CONTROL;
    else if (strcmp(name, "SAVED_IDS") == 0) which = _SC_SAVED_IDS;
    else if (strcmp(name, "VERSION") == 0) which = _SC_VERSION;
    else if (strcmp(name, "PAGESIZE") == 0) which = _SC_PAGESIZE;
    else { errno = EINVAL; return -1; }
    errno = 0;
    return (int64_t)sysconf(which);
}

/* ---------------------------------------------------------------- descriptors */
int sys_openf(const char *path, int flags, int mode) { return open(path, flags, (mode_t)mode); }
/* what an open need not wait for, whoever has it open: a file, a directory, and
   on Linux the devices of memory, /dev/null among them */
static int opens_at_once(const struct stat *st) {
#if defined(__linux__)
    if (S_ISCHR(st->st_mode) && major(st->st_rdev) == 1) return 1;
#endif
    return S_ISREG(st->st_mode) || S_ISDIR(st->st_mode);
}
/* A look comes first: with O_NONBLOCK alone the open would make a reader of this
   thread for a moment, and a writer that waits for one would write to nobody. It
   is asked for all the same, and taken off again, since the name may be
   another's by the time of the open, or be one that somebody has a lease on */
int sys_openf_now(const char *path, int flags, int mode) {
    struct stat st;
    if (flags & O_NONBLOCK) return sys_openf(path, flags, mode);
    if (stat(path, &st) == 0 && !opens_at_once(&st)) return -2;
    int fd = open(path, flags | O_NONBLOCK, (mode_t)mode);
    if (fd < 0) return errno == ENXIO || errno == EAGAIN ? -2 : -1;
    if (fstat(fd, &st) == 0 && opens_at_once(&st) && fcntl(fd, F_SETFL, flags) == 0) return fd;
    close(fd);
    return -2;
}
int sys_close_fd(int fd) { return close(fd); }
int sys_dup(int fd) { return dup(fd); }
int sys_dup2(int fd, int to) { return dup2(fd, to); }
int sys_pipe(int out[2]) { return pipe(out); }
int sys_pipe_kept(int out[2], int kept) { (void)kept; return pipe(out); }

/* errno is cleared first, as for sys_recv: nothing read is the end of the
   file when it is still 0 afterwards. Where the interrupt is caught, a
   terminal's read waits in poll first, which a signal ends whatever
   SA_RESTART says, so that the user's interrupt ends the wait, EINTR, and
   the VM raises it there (the REPL's prompt; docs/runtime.md, Interrupts). A
   descriptor whose reads do not wait is not waited for either */
int64_t sys_read_fd(int fd, char *buf, int64_t n, const volatile int *interrupt) {
    ssize_t k;
    if (interrupt && isatty(fd)) {
        int flags = fcntl(fd, F_GETFL);
        struct pollfd q = {fd, POLLIN, 0};
        while (!(flags >= 0 && (flags & O_NONBLOCK)) && poll_on(&q, 1, -1, interrupt) < 0 && errno == EINTR)
            if (interrupted(interrupt)) return -1;
    }
    do { errno = 0; k = read(fd, buf, (size_t)n); } while (k < 0 && errno == EINTR);
    return (int64_t)k;
}

/* A write to a socket whose peer has gone fails with EPIPE, as a send does
   (MSG_NOSIGNAL), instead of ending the program; a pipe's SIGPIPE is as it
   was (pipe_hold, below; docs/plans/lib/net.md, F4). */
int64_t sys_write_fd(int fd, const char *buf, int64_t n) {
    ssize_t k;
    sigset_t old;
    pipe_hold(&old);
    do { k = write(fd, buf, (size_t)n); } while (k < 0 && errno == EINTR);
    pipe_release(fd, k < 0 && errno == EPIPE, &old);
    return (int64_t)k;
}
/* Linux says it in a flag of the call, for a pipe since 6.5. Elsewhere, and
   for a terminal, by a look first: another process that reads the same pipe
   between the two makes the read wait. A pipe said to be ready to be written
   to takes PIPE_BUF bytes. */
int64_t sys_try_fd(int fd, char *buf, int64_t n, int write) {
    ssize_t k;
#if defined(RWF_NOWAIT)
    struct iovec v;
    v.iov_base = buf;
    v.iov_len = (size_t)n;
    if (write) {
        sigset_t old;
        pipe_hold(&old);
        do k = pwritev2(fd, &v, 1, -1, RWF_NOWAIT); while (k < 0 && errno == EINTR);
        pipe_release(fd, k < 0 && errno == EPIPE, &old);
    } else do k = preadv2(fd, &v, 1, -1, RWF_NOWAIT); while (k < 0 && errno == EINTR);
    if (k >= 0 || (errno != EOPNOTSUPP && errno != ENOSYS)) return (int64_t)k;
#endif
    struct pollfd q;
    q.fd = fd; q.events = write ? POLLOUT : POLLIN; q.revents = 0;
    do k = poll(&q, 1, 0); while (k < 0 && errno == EINTR);
    if (k < 0) return -1;
    if (k == 0) {
        /* the wrong end of a pipe is never ready, and would be waited for */
        int how = fcntl(fd, F_GETFL) & O_ACCMODE;
        errno = how == (write ? O_RDONLY : O_WRONLY) ? EBADF : EAGAIN;
        return -1;
    }
    return write ? sys_write_fd(fd, buf, n < PIPE_BUF ? n : PIPE_BUF) : sys_read_fd(fd, buf, n, NULL);
}
int64_t sys_last_fd(int fd, const char *buf, int64_t n) { return sys_try_fd(fd, (char *)(uintptr_t)buf, n, 1); }
int sys_fd_tells(int fd) { (void)fd; return 3; }
int64_t sys_pread_fd(int fd, char *buf, int64_t n, int64_t offset) {
    ssize_t k;
    do k = pread(fd, buf, (size_t)n, (off_t)offset); while (k < 0 && errno == EINTR);
    return (int64_t)k;
}
int64_t sys_pwrite_fd(int fd, const char *buf, int64_t n, int64_t offset) {
    ssize_t k;
    do k = pwrite(fd, buf, (size_t)n, (off_t)offset); while (k < 0 && errno == EINTR);
    return (int64_t)k;
}

int64_t sys_write_file(int fd, const char *buf, int64_t n) {
    ssize_t k;
    do { k = write(fd, buf, (size_t)n); } while (k < 0 && errno == EINTR);
    return (int64_t)k;
}

int64_t sys_lseek_fd(int fd, int64_t offset, int whence) {
    return (int64_t)lseek(fd, (off_t)offset, whence);
}

int sys_fsync(int fd) { return fsync(fd); }
int sys_fcntl(int fd, int command, int argument) { return fcntl(fd, command, argument); }

/* The terminal settings of fd as numbers: iflag, oflag, cflag, lflag, input
   speed, output speed, then the NCCS control characters. -1 on failure. */
int sys_tcgetattr(int fd, int64_t *out) {
    struct termios t;
    if (tcgetattr(fd, &t) != 0) return -1;
    out[0] = t.c_iflag; out[1] = t.c_oflag; out[2] = t.c_cflag; out[3] = t.c_lflag;
    out[4] = (int64_t)cfgetispeed(&t); out[5] = (int64_t)cfgetospeed(&t);
    for (int i = 0; i < NCCS; i++) out[6 + i] = t.c_cc[i];
    return 0;
}

/* The inverse, with the action TCSANOW, TCSADRAIN or TCSAFLUSH; in holds
   6 + NCCS numbers. The fields the numbers do not describe stay as they are.
   Linux waits for the output, then discards the input, then sets: so does who
   has waited for it already */
int sys_tcsetattr(int fd, int action, const int64_t *in, int drained) {
    struct termios t;
    if (tcgetattr(fd, &t) != 0) return -1;
    t.c_iflag = (tcflag_t)in[0]; t.c_oflag = (tcflag_t)in[1];
    t.c_cflag = (tcflag_t)in[2]; t.c_lflag = (tcflag_t)in[3];
    if (cfsetispeed(&t, (speed_t)in[4]) != 0 || cfsetospeed(&t, (speed_t)in[5]) != 0) return -1;
    for (int i = 0; i < NCCS; i++) t.c_cc[i] = (cc_t)in[6 + i];
    if (drained && action == TCSAFLUSH && tcflush(fd, TCIFLUSH) != 0) return -1;
    return tcsetattr(fd, drained ? TCSANOW : action, &t);
}

/* whether a call on a terminal that a signal has ended is made again: where the
   signal was the runtime's own (called), or, by a helper, until it is told */
static int once_more(int r, const volatile int *cut) {
    return r != 0 && errno == EINTR && (cut ? !interrupted(cut) : called);
}
/* The other calls on a terminal: 0 tcdrain, 1 tcflush (argument: the queue),
   2 tcflow (the action), 3 tcsendbreak (the duration), 4 tcgetpgrp (gives
   the group), 5 tcsetpgrp (the group). -1 on failure. */
int64_t sys_tcop(int op, int fd, int64_t argument, const volatile int *cut) {
    int r;
    switch (op) {
    case 0: do { called = 0; r = tcdrain(fd); } while (once_more(r, cut)); return r;
    case 1: return tcflush(fd, (int)argument);
    case 2: do { called = 0; r = tcflow(fd, (int)argument); } while (once_more(r, cut)); return r;   /* (it writes a character) */
    case 3: do { called = 0; r = tcsendbreak(fd, (int)argument); } while (once_more(r, cut)); return r;   /* (one that was cut short is sent again) */
    case 4: return (int64_t)tcgetpgrp(fd);
    case 5: return tcsetpgrp(fd, (pid_t)argument);
    default: errno = EINVAL; return -1;
    }
}

/* A flush of no queue does nothing, and does it as every call that changes a
   terminal: from a process of the background it sends SIGTTOU first */
int sys_tty_waits(int fd) {
    int r;
    do { called = 0; r = tcflush(fd, -1); } while (r != 0 && errno == EINTR && called);
    return r == 0 || errno == EINVAL;
}

int sys_nccs(void) { return NCCS; }

/* fcntl with a struct flock: F_GETLK, F_SETLK or F_SETLKW. out is the lock
   afterwards: type, whence, start, length, pid. */
int sys_lock(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5], const volatile int *cut) {
    struct flock lock;
    memset(&lock, 0, sizeof lock);
    lock.l_type = (short)type;
    lock.l_whence = (short)whence;
    lock.l_start = (off_t)start;
    lock.l_len = (off_t)length;
    int r = -1;
    errno = EINTR;
    while (r < 0 && errno == EINTR && !interrupted(cut)) r = fcntl(fd, command, &lock);
    if (r < 0) return -1;
    out[0] = lock.l_type;
    out[1] = lock.l_whence;
    out[2] = (int64_t)lock.l_start;
    out[3] = (int64_t)lock.l_len;
    out[4] = (int64_t)lock.l_pid;
    return 0;
}
int sys_lock_now(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5]) {
    if (command != F_SETLKW || type == F_UNLCK) return sys_lock(fd, command, type, whence, start, length, out, NULL);
    if (sys_lock(fd, F_SETLK, type, whence, start, length, out, NULL) == 0) return 0;
    if (errno != EAGAIN && errno != EACCES) return -1;
    struct stat st;
    int64_t from = 0;
    if (whence == SEEK_CUR) from = (int64_t)lseek(fd, 0, SEEK_CUR);
    else if (whence == SEEK_END) from = fstat(fd, &st) == 0 ? (int64_t)st.st_size : -1;
    if (from < 0) return -1;
    out[0] = type; out[1] = SEEK_SET; out[2] = from + start; out[3] = length; out[4] = 0;
    return -2;
}

/* pathconf of the path, or fpathconf of fd when path is NULL, for the name
   of a limit without its prefix ("LINK_MAX" is _PC_LINK_MAX). 0 and the value
   in *out, -1 in *out when there is no limit; -1 on failure. */
int sys_pathconf(const char *path, int fd, const char *name, int64_t *out) {
    char full[64];
    if (strlen(name) + 5 > sizeof full) { errno = EINVAL; return -1; }
    strcpy(full, "_PC_");
    strcat(full, name);
    int64_t which = sys_const(full);
    if (which < 0) { errno = EINVAL; return -1; }
    errno = 0;
    long v = path ? pathconf(path, (int)which) : fpathconf(fd, (int)which);
    if (v < 0 && errno != 0) return -1;
    *out = v < 0 ? -1 : (int64_t)v;
    return 0;
}
int sys_ftruncate(int fd, int64_t length) { return ftruncate(fd, (off_t)length); }

int sys_stat_of(const char *path, int follow, int fd, int64_t out[11]) {
    struct stat st;
    int ok = path ? (follow ? stat(path, &st) : lstat(path, &st)) : fstat(fd, &st);
    if (ok != 0) return -1;
    out[0] = kind_of(st.st_mode);
    out[1] = (int64_t)(st.st_mode & 07777);
    out[2] = (int64_t)st.st_ino;
    out[3] = (int64_t)st.st_dev;
    out[4] = (int64_t)st.st_nlink;
    out[5] = (int64_t)st.st_uid;
    out[6] = (int64_t)st.st_gid;
    out[7] = (int64_t)st.st_size;
    out[8] = (int64_t)st.st_atime;
    out[9] = (int64_t)st.st_mtime;
    out[10] = (int64_t)st.st_ctime;
    return 0;
}

int sys_chmod(const char *path, int fd, int mode) {
    return path ? chmod(path, (mode_t)mode) : fchmod(fd, (mode_t)mode);
}

int sys_chown(const char *path, int fd, int64_t uid, int64_t gid) {
    return path ? chown(path, (uid_t)uid, (gid_t)gid) : fchown(fd, (uid_t)uid, (gid_t)gid);
}

int sys_link(const char *from, const char *to) { return link(from, to); }
int sys_symlink(const char *from, const char *to) { return symlink(from, to); }
int sys_mkfifo(const char *path, int mode) { return mkfifo(path, (mode_t)mode); }
int sys_umask(int mask) { return (int)umask((mode_t)mask); }

/* The databases of users and groups, by their reentrant look-ups, whose
   strings go in a buffer that grows until they fit (larger). NULL with
   errno 0: there is no such entry. */
static char *larger(char *buf, size_t *n) { free(buf); return malloc(*n *= 2); }

char *sys_getpw(const char *name, int64_t uid, int64_t out[2]) {
    struct passwd e, *pw = NULL;
    size_t n = 1024;
    char *buf = malloc(n), *r = NULL;
    int k = 0;
    while (buf && (k = name ? getpwnam_r(name, &e, buf, n, &pw) : getpwuid_r((uid_t)uid, &e, buf, n, &pw)) == ERANGE)
        buf = larger(buf, &n);
    if (!buf) k = ENOMEM;
    if (k == 0 && pw) {
        out[0] = (int64_t)pw->pw_uid;
        out[1] = (int64_t)pw->pw_gid;
        Entry b = { NULL, 0, 0, 0 };
        entry_text(&b, pw->pw_name);
        entry_text(&b, pw->pw_dir);
        entry_text(&b, pw->pw_shell);
        if (!(r = entry_done(&b))) k = ENOMEM;
    }
    free(buf);
    errno = k;
    return r;
}

char *sys_getgr(const char *name, int64_t gid, int64_t *id) {
    struct group e, *gr = NULL;
    size_t n = 1024;
    char *buf = malloc(n), *r = NULL;
    int k = 0;
    while (buf && (k = name ? getgrnam_r(name, &e, buf, n, &gr) : getgrgid_r((gid_t)gid, &e, buf, n, &gr)) == ERANGE)
        buf = larger(buf, &n);
    if (!buf) k = ENOMEM;
    if (k == 0 && gr) {
        *id = (int64_t)gr->gr_gid;
        Entry b = { NULL, 0, 0, 0 };
        entry_text(&b, gr->gr_name);
        for (char **m = gr->gr_mem; m && *m; m++) entry_text(&b, *m);
        if (!(r = entry_done(&b))) k = ENOMEM;
    }
    free(buf);
    errno = k;
    return r;
}

/* ---------------------------------------------------------------- sockets */
/* the socket address sa of n bytes, for the caller (sys.h, SysAddr) */
static int addr_out(SysAddr *addr, const void *sa, size_t n) {
    if (n > sizeof addr->bytes) n = sizeof addr->bytes;
    memcpy(addr->bytes, sa, n);
    addr->length = (int)n;
    return 0;
}

int sys_socket(int domain, int type, int protocol) { return socket(domain, type, protocol); }

int sys_socketpair(int domain, int type, int protocol, int out[2]) {
    return socketpair(domain, type, protocol, out);
}

int sys_bind(int fd, const char *addr, int n) {
    return bind(fd, (const struct sockaddr *)addr, (socklen_t)n);
}

int sys_connect(int fd, const char *addr, int n) {
    return connect(fd, (const struct sockaddr *)addr, (socklen_t)n);
}

int sys_listen(int fd, int backlog) { return listen(fd, backlog); }
int sys_accept(int fd) { return accept(fd, NULL, NULL); }

/* A send to a peer that has gone fails with EPIPE (MSG_NOSIGNAL) instead of
   ending the program with SIGPIPE. */
#ifndef MSG_NOSIGNAL
#define MSG_NOSIGNAL 0
#endif
int64_t sys_send(int fd, const char *buf, int64_t n, int flags) {
    return (int64_t)send(fd, buf, (size_t)n, flags | MSG_NOSIGNAL);
}

int64_t sys_sendto(int fd, const char *buf, int64_t n, int flags, const char *addr, int addrlen) {
    return (int64_t)sendto(fd, buf, (size_t)n, flags | MSG_NOSIGNAL, (const struct sockaddr *)addr, (socklen_t)addrlen);
}

/* errno is cleared first: nothing received is the end of the stream when it
   is still 0 afterwards, a failure otherwise. */
int64_t sys_recv(int fd, char *buf, int64_t n, int flags) {
    errno = 0;
    return (int64_t)recv(fd, buf, (size_t)n, flags);
}

int64_t sys_recvfrom(int fd, char *buf, int64_t n, int flags, SysAddr *from) {
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    errno = 0;
    ssize_t got = recvfrom(fd, buf, (size_t)n, flags, (struct sockaddr *)&ss, &len);
    addr_out(from, &ss, got < 0 ? 0 : len < sizeof ss ? len : sizeof ss);
    return (int64_t)got;
}

int sys_shutdown(int fd, int how) { return shutdown(fd, how); }

int sys_sock_name(int fd, SysAddr *addr) {
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    if (getsockname(fd, (struct sockaddr *)&ss, &len) != 0) return -1;
    return addr_out(addr, &ss, len < sizeof ss ? len : sizeof ss);
}

int sys_sock_peer(int fd, SysAddr *addr) {
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    if (getpeername(fd, (struct sockaddr *)&ss, &len) != 0) return -1;
    return addr_out(addr, &ss, len < sizeof ss ? len : sizeof ss);
}

int sys_getsockopt(int fd, int level, int name) {
    int value = 0;
    socklen_t len = sizeof value;
    if (getsockopt(fd, level, name, &value, &len) != 0) return -1;
    return value;
}

int sys_setsockopt(int fd, int level, int name, int value) {
    return setsockopt(fd, level, name, &value, sizeof value);
}

/* SO_LINGER, a struct linger: set it when set is 1 (seconds < 0 turns
   lingering off); *seconds is what it is afterwards, -1 when off. */
int sys_linger(int fd, int set, int *seconds) {
    struct linger l;
    socklen_t len = sizeof l;
    if (set) {
        l.l_onoff = *seconds >= 0;
        l.l_linger = *seconds >= 0 ? *seconds : 0;
        if (setsockopt(fd, SOL_SOCKET, SO_LINGER, &l, sizeof l) != 0) return -1;
    }
    if (getsockopt(fd, SOL_SOCKET, SO_LINGER, &l, &len) != 0) return -1;
    *seconds = l.l_onoff ? l.l_linger : -1;
    return 0;
}

/* 0: the bytes that can be read at once (FIONREAD); 1: whether the socket
   is at the out-of-band mark. -1 on failure. */
int sys_socket_query(int fd, int what) {
    if (what == 0) {
        int n = 0;
        return ioctl(fd, FIONREAD, &n) == 0 ? n : -1;
    }
    if (what == 1) return sockatmark(fd);
    errno = EINVAL;
    return -1;
}

int sys_inet_addr(const char *host, int port, SysAddr *addr) {
    struct sockaddr_in in;
    memset(&in, 0, sizeof in);
    in.sin_family = AF_INET;
    in.sin_port = htons((unsigned short)port);
    if (!host || !*host) in.sin_addr.s_addr = htonl(INADDR_ANY);
    else if (inet_pton(AF_INET, host, &in.sin_addr) != 1) { errno = EINVAL; return -1; }
    return addr_out(addr, &in, sizeof in);
}

/* An IPv6 address, in the text form of inet_pton: "::1", "fe80::1%eth0" is
   not taken (no scope id). An empty host is the address of no interface. */
int sys_inet6_addr(const char *host, int port, SysAddr *addr) {
    struct sockaddr_in6 in6;
    memset(&in6, 0, sizeof in6);
    in6.sin6_family = AF_INET6;
    in6.sin6_port = htons((unsigned short)port);
    if (!host || !*host) in6.sin6_addr = in6addr_any;
    else if (inet_pton(AF_INET6, host, &in6.sin6_addr) != 1) { errno = EINVAL; return -1; }
    return addr_out(addr, &in6, sizeof in6);
}

int sys_unix_addr(const char *path, SysAddr *addr) {
    struct sockaddr_un un;
    memset(&un, 0, sizeof un);
    un.sun_family = AF_UNIX;
    if (strlen(path) >= sizeof un.sun_path) { errno = ENAMETOOLONG; return -1; }
    strcpy(un.sun_path, path);
    return addr_out(addr, &un, offsetof(struct sockaddr_un, sun_path) + strlen(path) + 1);
}

int sys_addr_family(const char *addr, int n) {
    if (n < (int)sizeof(sa_family_t)) return -1;
    struct sockaddr sa;
    memcpy(&sa, addr, sizeof sa < (size_t)n ? sizeof sa : (size_t)n);
    return sa.sa_family;
}

char *sys_inet_parts(const char *addr, int n, int *port) {
    if (n < (int)sizeof(struct sockaddr_in)) return NULL;
    struct sockaddr_in in;
    memcpy(&in, addr, sizeof in);
    if (in.sin_family != AF_INET) return NULL;
    char host[INET_ADDRSTRLEN];
    if (!inet_ntop(AF_INET, &in.sin_addr, host, sizeof host)) return NULL;
    *port = ntohs(in.sin_port);
    return text(host);
}

char *sys_inet6_parts(const char *addr, int n, int *port) {
    if (n < (int)sizeof(struct sockaddr_in6)) return NULL;
    struct sockaddr_in6 in6;
    memcpy(&in6, addr, sizeof in6);
    if (in6.sin6_family != AF_INET6) return NULL;
    char host[INET6_ADDRSTRLEN];
    if (!inet_ntop(AF_INET6, &in6.sin6_addr, host, sizeof host)) return NULL;
    *port = ntohs(in6.sin6_port);
    return text(host);
}

char *sys_unix_path(const char *addr, int n) {
    if (n < (int)offsetof(struct sockaddr_un, sun_path)) return NULL;
    struct sockaddr_un un;
    memset(&un, 0, sizeof un);
    memcpy(&un, addr, (size_t)n < sizeof un ? (size_t)n : sizeof un);
    if (un.sun_family != AF_UNIX) return NULL;
    char path[sizeof un.sun_path + 1];   /* a name may fill it, with no NUL */
    memcpy(path, un.sun_path, sizeof un.sun_path);
    path[sizeof un.sun_path] = 0;
    return text(path);
}

/* name, then the addresses or numbers, then the other names */
static char *pack(const char *first, char **rest, const char *second) {
    Entry b = { NULL, 0, 0, 0 };
    if (first) entry_text(&b, first);
    if (second) entry_text(&b, second);
    for (char **p = rest; p && *p; p++) entry_text(&b, *p);
    return entry_done(&b);
}

/* The addresses of a host go in one part, separated by spaces, all of them. */
static char *pack_host(struct hostent *h) {
    if (!h) return NULL;
    size_t cap = 64, at = 0;
    char *dotted = malloc(cap);
    if (!dotted) { errno = ENOMEM; return NULL; }
    dotted[0] = 0;
    if (h->h_addrtype == AF_INET && h->h_addr_list)
        for (char **a = h->h_addr_list; *a; a++) {
            char one[INET_ADDRSTRLEN];
            if (!inet_ntop(AF_INET, *a, one, sizeof one)) continue;
            size_t n = strlen(one);
            if (at + n + 2 > cap) {
                char *bigger = realloc(dotted, cap = 2 * (at + n + 2));
                if (!bigger) { free(dotted); errno = ENOMEM; return NULL; }
                dotted = bigger;
            }
            if (at > 0) dotted[at++] = ' ';
            memcpy(dotted + at, one, n + 1);
            at += n;
        }
    char *r = pack(h->h_name, h->h_aliases, dotted);
    free(dotted);
    return r;
}


char *sys_hostname(void) {
    char name[1025];
    if (gethostname(name, sizeof name - 1) != 0) return NULL;
    name[sizeof name - 1] = 0;
    Entry b = { NULL, 0, 0, 0 };
    entry_text(&b, name);
    return entry_done(&b);
}

static char *pack_proto(struct protoent *p) {
    if (!p) return NULL;
    char number[32];
    snprintf(number, sizeof number, "%d", p->p_proto);
    return pack(p->p_name, p->p_aliases, number);
}

/* the name, the port, the protocol, then the other names */
static char *pack_serv(struct servent *s) {
    if (!s) return NULL;
    char number[32];
    snprintf(number, sizeof number, "%d", ntohs((unsigned short)s->s_port));
    Entry b = { NULL, 0, 0, 0 };
    entry_text(&b, s->s_name);
    entry_text(&b, number);
    entry_text(&b, s->s_proto);
    for (char **p = s->s_aliases; p && *p; p++) entry_text(&b, *p);
    return entry_done(&b);
}

/* The C library's own entry is one for all the threads of a program: so
   glibc's reentrant forms where it has them, and elsewhere a lock around
   the look-up and the copy. */
#if defined(__GLIBC__)
static char *host_entry(const char *name, const struct in_addr *in) {
    struct hostent e, *found = NULL;
    size_t n = 4096;
    char *buf = malloc(n), *r = NULL;
    int h = 0, k = 0;
    while (buf && (k = name ? gethostbyname_r(name, &e, buf, n, &found, &h)
                            : gethostbyaddr_r(in, sizeof *in, AF_INET, &e, buf, n, &found, &h)) == ERANGE)
        buf = larger(buf, &n);
    if (buf && k == 0) r = pack_host(found);
    int saved = buf ? errno : ENOMEM;
    free(buf);
    errno = saved;
    return r;
}
char *sys_proto_byname(const char *name) {
    struct protoent e, *r = NULL;
    char buf[4096];
    return getprotobyname_r(name, &e, buf, sizeof buf, &r) == 0 ? pack_proto(r) : NULL;
}
char *sys_proto_bynumber(int number) {
    struct protoent e, *r = NULL;
    char buf[4096];
    return getprotobynumber_r(number, &e, buf, sizeof buf, &r) == 0 ? pack_proto(r) : NULL;
}
char *sys_serv_byname(const char *name, const char *protocol) {
    struct servent e, *r = NULL;
    char buf[4096];
    return getservbyname_r(name, protocol && *protocol ? protocol : NULL, &e, buf, sizeof buf, &r) == 0 ? pack_serv(r) : NULL;
}
char *sys_serv_byport(int port, const char *protocol) {
    struct servent e, *r = NULL;
    char buf[4096];
    return getservbyport_r(htons((unsigned short)port), protocol && *protocol ? protocol : NULL, &e, buf, sizeof buf, &r) == 0
           ? pack_serv(r) : NULL;
}
#else
static pthread_mutex_t netdb_lock = PTHREAD_MUTEX_INITIALIZER;
#define NETDB_LOCKED(entry)                                          \
    pthread_mutex_lock(&netdb_lock);                                 \
    char *r = entry;                                                 \
    pthread_mutex_unlock(&netdb_lock);                               \
    return r
static char *host_entry(const char *name, const struct in_addr *in) {
    NETDB_LOCKED(pack_host(name ? gethostbyname(name) : gethostbyaddr(in, sizeof *in, AF_INET)));
}
char *sys_proto_byname(const char *name) { NETDB_LOCKED(pack_proto(getprotobyname(name))); }
char *sys_proto_bynumber(int number) { NETDB_LOCKED(pack_proto(getprotobynumber(number))); }
char *sys_serv_byname(const char *name, const char *protocol) {
    NETDB_LOCKED(pack_serv(getservbyname(name, protocol && *protocol ? protocol : NULL)));
}
char *sys_serv_byport(int port, const char *protocol) {
    NETDB_LOCKED(pack_serv(getservbyport(htons((unsigned short)port), protocol && *protocol ? protocol : NULL)));
}
#endif

char *sys_host_byname(const char *name) { return host_entry(name, NULL); }
char *sys_host_byaddr(const char *dotted) {
    struct in_addr in;
    if (inet_pton(AF_INET, dotted, &in) != 1) { errno = EINVAL; return NULL; }
    return host_entry(NULL, &in);
}

/* ------------------------------------------------- networking (NetSys) */
/* sys.h, Networking; docs/plans/lib/net.md, Part A. Every call gives
   r >= 0 or -e and keeps nothing between calls: no address or string is
   left in a buffer of the layer's. */
static int net_fail(int e) {
    if (e == EWOULDBLOCK) e = EAGAIN;
    return -(e ? e : EIO);
}
#define NET_ERR() net_fail(errno)

static void net_put16(unsigned char *p, unsigned v) { p[0] = (unsigned char)(v >> 8); p[1] = (unsigned char)v; }
static void net_put32(unsigned char *p, uint32_t v) {
    p[0] = (unsigned char)(v >> 24); p[1] = (unsigned char)(v >> 16); p[2] = (unsigned char)(v >> 8); p[3] = (unsigned char)v;
}
static unsigned net_get16(const unsigned char *p) { return (unsigned)p[0] << 8 | p[1]; }
static uint32_t net_get32(const unsigned char *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

/* the layer's encoding of the sockaddr sa of len bytes, at out: its length,
   or -e. No address at all (len 0) is the family 0. */
static int net_addr_out(const struct sockaddr *sa, socklen_t len, char *out, int cap) {
    unsigned char *o = (unsigned char *)out;
    if (cap < 1) return -EINVAL;
    if (!sa || len < (socklen_t)sizeof(sa_family_t)) { o[0] = 0; return 1; }
    switch (sa->sa_family) {
    case AF_INET: {
        struct sockaddr_in in;
        if (cap < 7 || len < (socklen_t)sizeof in) return -EINVAL;
        memcpy(&in, sa, sizeof in);
        o[0] = 4;
        net_put16(o + 1, ntohs(in.sin_port));
        memcpy(o + 3, &in.sin_addr, 4);
        return 7;
    }
    case AF_INET6: {
        struct sockaddr_in6 in6;
        if (cap < 27 || len < (socklen_t)sizeof in6) return -EINVAL;
        memcpy(&in6, sa, sizeof in6);
        o[0] = 6;
        net_put16(o + 1, ntohs(in6.sin6_port));
        net_put32(o + 3, ntohl(in6.sin6_flowinfo));
        net_put32(o + 7, (uint32_t)in6.sin6_scope_id);
        memcpy(o + 11, &in6.sin6_addr, 16);
        return 27;
    }
    case AF_UNIX: {
        struct sockaddr_un un;
        size_t off = offsetof(struct sockaddr_un, sun_path);
        size_t n = (size_t)len > off ? (size_t)len - off : 0;
        int kind = 1;
        memset(&un, 0, sizeof un);
        memcpy(&un, sa, (size_t)len < sizeof un ? (size_t)len : sizeof un);
        if (n > sizeof un.sun_path) n = sizeof un.sun_path;
        const char *name = un.sun_path;
        if (n > 0 && name[0] == 0) { kind = 2; name++; n--; }   /* Linux's abstract names */
        else n = strnlen(name, n);
        if ((size_t)cap < 3 + n) return -EINVAL;
        o[0] = (unsigned char)kind;
        net_put16(o + 1, (unsigned)n);
        memcpy(o + 3, name, n);
        return (int)(3 + n);
    }
    default:
        return -EAFNOSUPPORT;
    }
}

/* the sockaddr of the layer's encoding a, of n bytes: 0, or -e */
static int net_addr_in(const char *a, int n, struct sockaddr_storage *ss, socklen_t *len) {
    const unsigned char *p = (const unsigned char *)a;
    memset(ss, 0, sizeof *ss);
    if (n < 1) return -EINVAL;
    switch (p[0]) {
    case 4: {
        struct sockaddr_in in;
        if (n != 7) return -EINVAL;
        memset(&in, 0, sizeof in);
        in.sin_family = AF_INET;
        in.sin_port = htons((unsigned short)net_get16(p + 1));
        memcpy(&in.sin_addr, p + 3, 4);
        memcpy(ss, &in, sizeof in);
        *len = (socklen_t)sizeof in;
        return 0;
    }
    case 6: {
        struct sockaddr_in6 in6;
        if (n != 27) return -EINVAL;
        memset(&in6, 0, sizeof in6);
        in6.sin6_family = AF_INET6;
        in6.sin6_port = htons((unsigned short)net_get16(p + 1));
        in6.sin6_flowinfo = htonl(net_get32(p + 3));
        in6.sin6_scope_id = net_get32(p + 7);
        memcpy(&in6.sin6_addr, p + 11, 16);
        memcpy(ss, &in6, sizeof in6);
        *len = (socklen_t)sizeof in6;
        return 0;
    }
    case 1: case 2: {
        struct sockaddr_un un;
        size_t k, off = offsetof(struct sockaddr_un, sun_path);
        if (n < 3) return -EINVAL;
        k = net_get16(p + 1);
        if ((size_t)n != 3 + k) return -EINVAL;
        memset(&un, 0, sizeof un);
        un.sun_family = AF_UNIX;
        if (p[0] == 1) {
            if (k >= sizeof un.sun_path) return -ENAMETOOLONG;
            if (memchr(p + 3, 0, k)) return -EINVAL;
            memcpy(un.sun_path, p + 3, k);
            *len = (socklen_t)(k == 0 ? off : off + k + 1);
        } else {
#if defined(__linux__)
            if (k + 1 > sizeof un.sun_path) return -ENAMETOOLONG;
            memcpy(un.sun_path + 1, p + 3, k);
            *len = (socklen_t)(off + 1 + k);
#else
            return -EAFNOSUPPORT;
#endif
        }
        memcpy(ss, &un, sizeof un);
        return 0;
    }
    default:
        return -EAFNOSUPPORT;
    }
}

static int net_domain(int d) { return d == NET_INET ? AF_INET : d == NET_INET6 ? AF_INET6 : d == NET_UNIX ? AF_UNIX : -1; }
static int net_kind(int k) {
    return k == NET_STREAM ? SOCK_STREAM : k == NET_DGRAM ? SOCK_DGRAM : k == NET_RAW ? SOCK_RAW
         : k == NET_SEQPACKET ? SOCK_SEQPACKET : -1;
}
static int net_kind_of(int t) {
    return t == SOCK_STREAM ? NET_STREAM : t == SOCK_DGRAM ? NET_DGRAM : t == SOCK_RAW ? NET_RAW
         : t == SOCK_SEQPACKET ? NET_SEQPACKET : -1;
}
/* the socket's family, AF_*, or -1 */
static int net_family(int h) {
#ifdef SO_DOMAIN
    int d = 0;
    socklen_t dl = sizeof d;
    if (getsockopt(h, SOL_SOCKET, SO_DOMAIN, &d, &dl) == 0) return d;
#endif
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    if (getsockname(h, (struct sockaddr *)&ss, &len) == 0) return ss.ss_family;
    return -1;
}
#if !defined(__linux__) || !defined(SOCK_NONBLOCK) || !defined(SOCK_CLOEXEC)
/* close-on-exec, and non-blocking as asked: 0, or -1 with errno */
static int net_mode(int fd, int nonblocking) {
    int fl = fcntl(fd, F_GETFL), fd_fl = fcntl(fd, F_GETFD);
    if (fl < 0 || fd_fl < 0) return -1;
    fl = nonblocking ? (fl | O_NONBLOCK) : (fl & ~O_NONBLOCK);
    if (fcntl(fd, F_SETFL, fl) != 0 || fcntl(fd, F_SETFD, fd_fl | FD_CLOEXEC) != 0) return -1;
    return 0;
}
#endif

int posix_recv_flags(int f) {
    int r = 0;
    if (f & NET_MSG_PEEK) r |= MSG_PEEK;
    if (f & NET_MSG_OOB) r |= MSG_OOB;
    if (f & NET_MSG_WAITALL) r |= MSG_WAITALL;
#ifdef MSG_DONTWAIT
    if (f & NET_MSG_DONTWAIT) r |= MSG_DONTWAIT;
#endif
    return r;
}
int posix_send_flags(int f) {
    int r = MSG_NOSIGNAL;
    if (f & NET_MSG_OOB) r |= MSG_OOB;
    if (f & NET_MSG_DONTROUTE) r |= MSG_DONTROUTE;
#ifdef MSG_DONTWAIT
    if (f & NET_MSG_DONTWAIT) r |= MSG_DONTWAIT;
#endif
    return r;
}
/* NET_MSG_DONTWAIT where the system has no MSG_DONTWAIT: the socket put in
   non-blocking mode for the one call, and back */
#ifdef MSG_DONTWAIT
#define NET_DONTWAIT_BEGIN(h, flags) do { (void)(h); (void)(flags); } while (0)
#define NET_DONTWAIT_END(h) do { (void)(h); } while (0)
#else
#define NET_DONTWAIT_BEGIN(h, flags)                                                  \
    int net_old_fl = -1;                                                              \
    if ((flags) & NET_MSG_DONTWAIT) {                                                 \
        int fl = fcntl((h), F_GETFL);                                                 \
        if (fl >= 0 && !(fl & O_NONBLOCK) && fcntl((h), F_SETFL, fl | O_NONBLOCK) == 0) net_old_fl = fl; \
    }
#define NET_DONTWAIT_END(h)                                                           \
    if (net_old_fl >= 0) { int e = errno; fcntl((h), F_SETFL, net_old_fl); errno = e; }
#endif

/* SIGPIPE held back around a call that writes to what may be a socket and
   cannot say MSG_NOSIGNAL (sendfile, write): where the call failed with
   EPIPE on a socket, the signal it raised is taken, and the error is what
   the program sees; a pipe's signal is let through, as before
   (docs/plans/lib/net.md, F4). */
static void pipe_hold(sigset_t *old) {
    sigset_t s;
    sigemptyset(&s);
    sigaddset(&s, SIGPIPE);
    pthread_sigmask(SIG_BLOCK, &s, old);
}
/* the SIGPIPE that this thread held back, if there is one, taken */
static void pipe_take(const sigset_t *pipe_alone) {
    sigset_t pending;
    int sig;
    if (sigpending(&pending) == 0 && sigismember(&pending, SIGPIPE)) sigwait(pipe_alone, &sig);
}
static void pipe_release(int fd, int epipe, const sigset_t *old) {
    int e = errno;
    if (epipe && !sigismember(old, SIGPIPE)) {
        struct stat st;
        sigset_t s;
        sigemptyset(&s);
        sigaddset(&s, SIGPIPE);
        if (fstat(fd, &st) == 0 && S_ISSOCK(st.st_mode)) pipe_take(&s);
    }
    pthread_sigmask(SIG_SETMASK, old, NULL);
    errno = e;
}
/* held no longer, what came of it taken (sys_fork_finish) */
static void pipe_let_go(void) {
    int e = errno;
    sigset_t s;
    sigemptyset(&s);
    sigaddset(&s, SIGPIPE);
    pipe_take(&s);
    pthread_sigmask(SIG_UNBLOCK, &s, NULL);
    errno = e;
}

int sys_net_socket(int domain, int kind, int protocol, int flags) {
    int d = net_domain(domain), t = net_kind(kind), fd;
    if (d < 0 || t < 0) return -EINVAL;
#if defined(SOCK_NONBLOCK) && defined(SOCK_CLOEXEC)
    fd = socket(d, t | SOCK_CLOEXEC | ((flags & 1) ? SOCK_NONBLOCK : 0), protocol);
    if (fd < 0) return NET_ERR();
#else
    fd = socket(d, t, protocol);
    if (fd < 0) return NET_ERR();
    if (net_mode(fd, flags & 1) != 0) { int e = errno; close(fd); return net_fail(e); }
#endif
#ifdef SO_NOSIGPIPE
    { int one = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one); }
#endif
    return fd;
}

int sys_net_socketpair(int domain, int kind, int flags, int out[2]) {
    int d = net_domain(domain), t = net_kind(kind);
    if (d < 0 || t < 0) return -EINVAL;
#if defined(SOCK_NONBLOCK) && defined(SOCK_CLOEXEC)
    if (socketpair(d, t | SOCK_CLOEXEC | ((flags & 1) ? SOCK_NONBLOCK : 0), 0, out) != 0) return NET_ERR();
#else
    if (socketpair(d, t, 0, out) != 0) return NET_ERR();
    if (net_mode(out[0], flags & 1) != 0 || net_mode(out[1], flags & 1) != 0) {
        int e = errno; close(out[0]); close(out[1]); return net_fail(e);
    }
#endif
    return 0;
}

int sys_net_nonblocking(int h, int on) {
    int fl = fcntl(h, F_GETFL);
    if (fl < 0) return NET_ERR();
    int was = (fl & O_NONBLOCK) != 0;
    if (on >= 0 && (on != 0) != was && fcntl(h, F_SETFL, on ? (fl | O_NONBLOCK) : (fl & ~O_NONBLOCK)) != 0)
        return NET_ERR();
    return was;
}

int sys_net_bind(int h, const char *addr, int n) {
    struct sockaddr_storage ss;
    socklen_t len;
    int r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    return bind(h, (struct sockaddr *)&ss, len) == 0 ? 0 : NET_ERR();
}

int sys_net_listen(int h, int backlog) { return listen(h, backlog) == 0 ? 0 : NET_ERR(); }

int sys_net_dontwait(void) { return MSG_DONTWAIT != 0; }
int sys_net_addr_system(const char *addr, int n, SysAddr *out) {
    struct sockaddr_storage ss;
    socklen_t len;
    int r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    addr_out(out, &ss, len);
    return 0;
}
int sys_net_addr_encoded(const char *sockaddr, int n, char *addr, int cap) {
    struct sockaddr_storage ss;
    if (n < 0 || (size_t)n > sizeof ss) return -EINVAL;
    memset(&ss, 0, sizeof ss);
    memcpy(&ss, sockaddr, (size_t)n);
    return net_addr_out((struct sockaddr *)&ss, (socklen_t)n, addr, cap);
}
/* A connect that a signal cuts short goes on by itself: it is in progress. */
int sys_net_connect(int h, const char *addr, int n) {
    struct sockaddr_storage ss;
    socklen_t len;
    int r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    if (connect(h, (struct sockaddr *)&ss, len) == 0) return 0;
    return errno == EINTR ? -EINPROGRESS : NET_ERR();
}

int sys_net_connect_result(int h) {
    int e = 0;
    socklen_t len = sizeof e;
    if (getsockopt(h, SOL_SOCKET, SO_ERROR, &e, &len) != 0) return NET_ERR();
    return e ? net_fail(e) : 0;
}

int sys_net_accept(int h, int flags, char *addr, int cap) {
    struct sockaddr_storage ss;
    socklen_t len;
    int fd;
    do {
        len = sizeof ss;
#if defined(__linux__)
        fd = accept4(h, (struct sockaddr *)&ss, &len, SOCK_CLOEXEC | ((flags & 1) ? SOCK_NONBLOCK : 0));
#else
        fd = accept(h, (struct sockaddr *)&ss, &len);
#endif
    } while (fd < 0 && errno == EINTR);
    if (fd < 0) return NET_ERR();
#if !defined(__linux__)
    /* accepted sockets inherit the listener's mode on the BSDs */
    if (net_mode(fd, flags & 1) != 0) { int e = errno; close(fd); return net_fail(e); }
#endif
    int k = net_addr_out((struct sockaddr *)&ss, len, addr, cap);
    if (k < 0) { close(fd); return k; }
    return fd;
}

int64_t sys_net_recv(int h, char *buf, int64_t n, int flags) {
    ssize_t k;
    if (n < 0) return -EINVAL;
    NET_DONTWAIT_BEGIN(h, flags);
    do k = recv(h, buf, (size_t)n, posix_recv_flags(flags)); while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    return k < 0 ? NET_ERR() : (int64_t)k;
}

int64_t sys_net_send(int h, const char *buf, int64_t n, int flags) {
    ssize_t k;
    if (n < 0) return -EINVAL;
    NET_DONTWAIT_BEGIN(h, flags);
    do k = send(h, buf, (size_t)n, posix_send_flags(flags)); while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    return k < 0 ? NET_ERR() : (int64_t)k;
}

#ifndef IOV_MAX
#define IOV_MAX 1024
#endif
#define NET_IOV 64
/* the pieces as iovecs: v, or a malloc'd array where there are more than
   NET_IOV of them; count is cut to IOV_MAX */
static struct iovec *net_iovecs(const char *const *bufs, const int64_t *lens, int *count, struct iovec *v) {
    if (*count > IOV_MAX) *count = IOV_MAX;
    struct iovec *iov = *count > NET_IOV ? malloc((size_t)*count * sizeof *iov) : v;
    if (!iov) return NULL;
    for (int i = 0; i < *count; i++) {
        iov[i].iov_base = (void *)(uintptr_t)bufs[i];
        iov[i].iov_len = (size_t)lens[i];
    }
    return iov;
}

int64_t sys_net_sendv(int h, const char *const *bufs, const int64_t *lens, int count, int flags) {
    struct iovec small[NET_IOV], *iov;
    struct msghdr m;
    ssize_t k;
    if (count < 0) return -EINVAL;
    iov = net_iovecs(bufs, lens, &count, small);
    if (!iov) return -ENOMEM;
    memset(&m, 0, sizeof m);
    m.msg_iov = iov;
    m.msg_iovlen = (size_t)count;
    NET_DONTWAIT_BEGIN(h, flags);
    do k = sendmsg(h, &m, posix_send_flags(flags)); while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    int e = errno;
    if (iov != small) free(iov);
    return k < 0 ? net_fail(e) : (int64_t)k;
}

int64_t sys_net_recvfrom(int h, char *buf, int64_t n, int flags, char *addr, int cap, int *alen) {
    struct sockaddr_storage ss;
    socklen_t len;
    ssize_t k;
    if (n < 0) return -EINVAL;
    NET_DONTWAIT_BEGIN(h, flags);
    do {
        len = sizeof ss;
        k = recvfrom(h, buf, (size_t)n, posix_recv_flags(flags), (struct sockaddr *)&ss, &len);
    } while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    if (k < 0) return NET_ERR();
    int a = net_addr_out((struct sockaddr *)&ss, len, addr, cap);
    if (a < 0) return a;
    *alen = a;
    return (int64_t)k;
}

int64_t sys_net_sendto(int h, const char *buf, int64_t n, int flags, const char *addr, int an) {
    struct sockaddr_storage ss;
    socklen_t len;
    ssize_t k;
    int r = net_addr_in(addr, an, &ss, &len);
    if (r < 0) return r;
    if (n < 0) return -EINVAL;
    NET_DONTWAIT_BEGIN(h, flags);
    do k = sendto(h, buf, (size_t)n, posix_send_flags(flags), (struct sockaddr *)&ss, len); while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    return k < 0 ? NET_ERR() : (int64_t)k;
}

/* the control records of a message (docs/bytecode.md, net_recvmsg): a type,
   a length of at most 255 and the value */
enum { NET_CM_PKTINFO = 1, NET_CM_TCLASS = 2, NET_CM_HOPLIMIT = 3, NET_CM_SEGMENT = 4,
       NET_CM_TRUNC = 5, NET_CM_CTRUNC = 6 };
typedef struct { unsigned char *p; int at, cap; } NetOut;
static int net_tlv(NetOut *o, int type, const void *v, int n) {
    if (n < 0 || n > 255 || o->at + 2 + n > o->cap) return -1;
    o->p[o->at++] = (unsigned char)type;
    o->p[o->at++] = (unsigned char)n;
    if (n) memcpy(o->p + o->at, v, (size_t)n);
    o->at += n;
    return 0;
}
/* a PKTINFO record: the interface (4), then the address, port 0 */
static void net_tlv_pktinfo(NetOut *o, const struct sockaddr *sa, socklen_t len, unsigned ifindex) {
    unsigned char v[4 + NET_ADDR_MAX];
    net_put32(v, ifindex);
    int k = net_addr_out(sa, len, (char *)v + 4, NET_ADDR_MAX);
    if (k > 0) net_tlv(o, NET_CM_PKTINFO, v, 4 + k);
}
static void net_tlv_int(NetOut *o, int type, int value) {
    unsigned char b = (unsigned char)value;
    net_tlv(o, type, &b, 1);
}

void posix_message_in(PosixMessage *x, char *buf, int64_t n) {
    memset(&x->m, 0, sizeof x->m);
    x->iov.iov_base = buf;
    x->iov.iov_len = (size_t)n;
    x->m.msg_name = &x->name;
    x->m.msg_namelen = sizeof x->name;
    x->m.msg_iov = &x->iov;
    x->m.msg_iovlen = 1;
    x->m.msg_control = x->control.bytes;
    x->m.msg_controllen = sizeof x->control.bytes;
}
int posix_message_heard(PosixMessage *x, char *meta, int cap) {
    NetOut o = { (unsigned char *)meta, 2, cap };
    int a = net_addr_out((struct sockaddr *)&x->name, x->m.msg_namelen, meta + 2, cap - 2);
    if (a < 0) return a;
    o.at += a;
    for (struct cmsghdr *c = CMSG_FIRSTHDR(&x->m); c; c = CMSG_NXTHDR(&x->m, c)) {
        const unsigned char *d = CMSG_DATA(c);
        int value;
        if (c->cmsg_level == IPPROTO_IP && c->cmsg_type == IP_PKTINFO) {
#if defined(__linux__)
            struct in_pktinfo pi;
            struct sockaddr_in in;
            memcpy(&pi, d, sizeof pi);
            memset(&in, 0, sizeof in);
            in.sin_family = AF_INET;
            in.sin_addr = pi.ipi_addr;
            net_tlv_pktinfo(&o, (struct sockaddr *)&in, sizeof in, (unsigned)pi.ipi_ifindex);
#endif
        } else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_PKTINFO) {
            struct in6_pktinfo pi;
            struct sockaddr_in6 in6;
            memcpy(&pi, d, sizeof pi);
            memset(&in6, 0, sizeof in6);
            in6.sin6_family = AF_INET6;
            in6.sin6_addr = pi.ipi6_addr;
            net_tlv_pktinfo(&o, (struct sockaddr *)&in6, sizeof in6, pi.ipi6_ifindex);
        } else if (c->cmsg_level == IPPROTO_IP && (c->cmsg_type == IP_TOS
#ifdef IP_RECVTOS
                                                   || c->cmsg_type == IP_RECVTOS
#endif
                   )) {
            net_tlv_int(&o, NET_CM_TCLASS, d[0]);
        } else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_TCLASS) {
            memcpy(&value, d, sizeof value);
            net_tlv_int(&o, NET_CM_TCLASS, value);
        } else if (c->cmsg_level == IPPROTO_IP && (c->cmsg_type == IP_TTL
#ifdef IP_RECVTTL
                                                   || c->cmsg_type == IP_RECVTTL
#endif
                   )) {
            if (c->cmsg_len >= CMSG_LEN(sizeof value)) memcpy(&value, d, sizeof value); else value = d[0];
            net_tlv_int(&o, NET_CM_HOPLIMIT, value);
        } else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_HOPLIMIT) {
            memcpy(&value, d, sizeof value);
            net_tlv_int(&o, NET_CM_HOPLIMIT, value);
        }
#ifdef UDP_GRO
        else if (c->cmsg_level == IPPROTO_UDP && c->cmsg_type == UDP_GRO) {
            unsigned char v[2];
            memcpy(&value, d, sizeof value);
            net_put16(v, (unsigned)value);
            net_tlv(&o, NET_CM_SEGMENT, v, 2);
        }
#endif
    }
    if (x->m.msg_flags & MSG_TRUNC) net_tlv(&o, NET_CM_TRUNC, NULL, 0);
    if (x->m.msg_flags & MSG_CTRUNC) net_tlv(&o, NET_CM_CTRUNC, NULL, 0);
    net_put16((unsigned char *)meta, (unsigned)o.at);
    return o.at;
}
int64_t sys_net_recvmsg(int h, char *buf, int64_t n, int flags, char *meta, int cap, int *mlen) {
    PosixMessage x;
    ssize_t k;
    if (n < 0 || cap < 3) return -EINVAL;
    NET_DONTWAIT_BEGIN(h, flags);
    do {
        posix_message_in(&x, buf, n);
        k = recvmsg(h, &x.m, posix_recv_flags(flags));
    } while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    if (k < 0) return NET_ERR();
    int r = posix_message_heard(&x, meta, cap);
    if (r < 0) return r;
    *mlen = r;
    return (int64_t)k;
}

int posix_message_out(PosixMessage *x, int h, const char *meta, int mn) {
    enum { ROOM = 256 };   /* of its control records */
    socklen_t len = 0;
    const unsigned char *p = (const unsigned char *)meta;
    int at, alen, family = -1;
    if (mn < 1) return -EINVAL;
    /* the destination: an address of the layer's encoding, or the family 0 */
    alen = p[0] == 4 ? 7 : p[0] == 6 ? 27 : (p[0] == 1 || p[0] == 2) && mn >= 3 ? 3 + (int)net_get16(p + 1) : 1;
    if (alen > mn) return -EINVAL;
    if (p[0] != 0) {
        int r = net_addr_in(meta, alen, &x->name, &len);
        if (r < 0) return r;
        family = x->name.ss_family;
    }
    memset(&x->m, 0, sizeof x->m);
    memset(x->control.bytes, 0, ROOM);
    x->m.msg_name = p[0] != 0 ? &x->name : NULL;
    x->m.msg_namelen = len;
    size_t used = 0;
    for (at = alen; at + 2 <= mn; ) {
        int type = p[at], vn = p[at + 1];
        const unsigned char *v = p + at + 2;
        if (at + 2 + vn > mn) return -EINVAL;
        if (family < 0) family = net_family(h);
        struct cmsghdr *c = (struct cmsghdr *)(void *)(x->control.bytes + used);
        if (type == NET_CM_PKTINFO && vn >= 5) {
            struct sockaddr_storage src;
            socklen_t sl;
            int r = net_addr_in((const char *)v + 4, vn - 4, &src, &sl);
            if (r < 0) return r;
            if (src.ss_family == AF_INET6) {
                struct in6_pktinfo pi;
                memset(&pi, 0, sizeof pi);
                pi.ipi6_addr = ((struct sockaddr_in6 *)(void *)&src)->sin6_addr;
                pi.ipi6_ifindex = net_get32(v);
                if (used + CMSG_SPACE(sizeof pi) > ROOM) return -EINVAL;
                c->cmsg_level = IPPROTO_IPV6; c->cmsg_type = IPV6_PKTINFO; c->cmsg_len = CMSG_LEN(sizeof pi);
                memcpy(CMSG_DATA(c), &pi, sizeof pi);
                used += CMSG_SPACE(sizeof pi);
            } else if (src.ss_family != AF_INET) {
                return -EINVAL;
            } else {
#if defined(__linux__)
                struct in_pktinfo pi;
                memset(&pi, 0, sizeof pi);
                pi.ipi_spec_dst = ((struct sockaddr_in *)(void *)&src)->sin_addr;
                pi.ipi_ifindex = (int)net_get32(v);
                if (used + CMSG_SPACE(sizeof pi) > ROOM) return -EINVAL;
                c->cmsg_level = IPPROTO_IP; c->cmsg_type = IP_PKTINFO; c->cmsg_len = CMSG_LEN(sizeof pi);
                memcpy(CMSG_DATA(c), &pi, sizeof pi);
                used += CMSG_SPACE(sizeof pi);
#else
                return -ENOPROTOOPT;
#endif
            }
        } else if (type == NET_CM_TCLASS && vn == 1) {
            int value = v[0];
            if (used + CMSG_SPACE(sizeof value) > ROOM) return -EINVAL;
            if (family == AF_INET6) { c->cmsg_level = IPPROTO_IPV6; c->cmsg_type = IPV6_TCLASS; }
            else { c->cmsg_level = IPPROTO_IP; c->cmsg_type = IP_TOS; }
            c->cmsg_len = CMSG_LEN(sizeof value);
            memcpy(CMSG_DATA(c), &value, sizeof value);
            used += CMSG_SPACE(sizeof value);
        } else if (type == NET_CM_SEGMENT && vn == 2) {
#ifdef UDP_SEGMENT
            uint16_t size = (uint16_t)net_get16(v);
            if (used + CMSG_SPACE(sizeof size) > ROOM) return -EINVAL;
            c->cmsg_level = IPPROTO_UDP; c->cmsg_type = UDP_SEGMENT; c->cmsg_len = CMSG_LEN(sizeof size);
            memcpy(CMSG_DATA(c), &size, sizeof size);
            used += CMSG_SPACE(sizeof size);
#else
            return -ENOPROTOOPT;
#endif
        } else return -EINVAL;
        at += 2 + vn;
    }
    x->m.msg_controllen = used;
    x->m.msg_control = used == 0 ? NULL : x->control.bytes;
    return 0;
}
int64_t sys_net_sendmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                        const char *meta, int mn) {
    struct iovec small[NET_IOV], *iov;
    PosixMessage x;
    ssize_t k;
    if (count < 0) return -EINVAL;
    int r = posix_message_out(&x, h, meta, mn);
    if (r < 0) return r;
    iov = net_iovecs(bufs, lens, &count, small);
    if (!iov) return -ENOMEM;
    x.m.msg_iov = iov;
    x.m.msg_iovlen = (size_t)count;
    NET_DONTWAIT_BEGIN(h, flags);
    do k = sendmsg(h, &x.m, posix_send_flags(flags)); while (k < 0 && errno == EINTR);
    NET_DONTWAIT_END(h);
    int e = errno;
    if (iov != small) free(iov);
    return k < 0 ? net_fail(e) : (int64_t)k;
}

#define NET_BATCH 64
/* a batch's record of one datagram: its length (4), whether it was cut (1),
   its source; false where meta is full */
static int net_batch_record(NetOut *o, int64_t got, int cut, const struct sockaddr *sa, socklen_t len) {
    if (o->at + 5 + NET_ADDR_MAX > o->cap) return 0;
    net_put32(o->p + o->at, (uint32_t)got);
    o->p[o->at + 4] = (unsigned char)(cut != 0);
    int a = net_addr_out(sa, len, (char *)o->p + o->at + 5, NET_ADDR_MAX);
    if (a < 0) return 0;
    o->at += 5 + a;
    return 1;
}

int sys_net_recvmmsg(int h, char *buf, const int64_t *offs, const int64_t *lens, int count, int flags,
                     char *meta, int cap) {
    NetOut o = { (unsigned char *)meta, 0, cap };
    if (count <= 0) return -EINVAL;
    if (count > NET_BATCH) count = NET_BATCH;
#if defined(__linux__)
    struct mmsghdr mm[NET_BATCH];
    struct iovec iov[NET_BATCH];
    struct sockaddr_storage ss[NET_BATCH];
    int k;
    memset(mm, 0, sizeof mm);
    for (int i = 0; i < count; i++) {
        iov[i].iov_base = buf + offs[i];
        iov[i].iov_len = (size_t)lens[i];
        mm[i].msg_hdr.msg_iov = &iov[i];
        mm[i].msg_hdr.msg_iovlen = 1;
        mm[i].msg_hdr.msg_name = &ss[i];
        mm[i].msg_hdr.msg_namelen = sizeof ss[i];
    }
    do k = recvmmsg(h, mm, (unsigned)count, posix_recv_flags(flags), NULL); while (k < 0 && errno == EINTR);
    if (k < 0) return NET_ERR();
    for (int i = 0; i < k; i++)
        if (!net_batch_record(&o, mm[i].msg_len, mm[i].msg_hdr.msg_flags & MSG_TRUNC,
                              (struct sockaddr *)&ss[i], mm[i].msg_hdr.msg_namelen)) return i > 0 ? i : -EINVAL;
    return k;
#else
    /* one at a time, the second and later without waiting */
    int i;
    for (i = 0; i < count; i++) {
        char addr[NET_ADDR_MAX];
        int alen = 0;
        struct sockaddr_storage ss;
        socklen_t sl;
        int64_t got = sys_net_recvfrom(h, buf + offs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0), addr, sizeof addr, &alen);
        if (got < 0) return i > 0 ? i : (int)got;
        if (net_addr_in(addr, alen, &ss, &sl) != 0) sl = 0;
        if (!net_batch_record(&o, got, 0, (struct sockaddr *)&ss, sl)) return i > 0 ? i : -EINVAL;
    }
    return i;
#endif
}

int sys_net_sendmmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                     const char *const *addrs, const int *alens) {
    if (count <= 0) return -EINVAL;
    if (count > NET_BATCH) count = NET_BATCH;
#if defined(__linux__)
    struct mmsghdr mm[NET_BATCH];
    struct iovec iov[NET_BATCH];
    struct sockaddr_storage ss[NET_BATCH];
    int k;
    memset(mm, 0, sizeof mm);
    for (int i = 0; i < count; i++) {
        socklen_t sl = 0;
        if (alens[i] > 1) {
            int r = net_addr_in(addrs[i], alens[i], &ss[i], &sl);
            if (r < 0) return r;
            mm[i].msg_hdr.msg_name = &ss[i];
            mm[i].msg_hdr.msg_namelen = sl;
        }
        iov[i].iov_base = (void *)(uintptr_t)bufs[i];
        iov[i].iov_len = (size_t)lens[i];
        mm[i].msg_hdr.msg_iov = &iov[i];
        mm[i].msg_hdr.msg_iovlen = 1;
    }
    do k = sendmmsg(h, mm, (unsigned)count, posix_send_flags(flags)); while (k < 0 && errno == EINTR);
    return k < 0 ? NET_ERR() : k;
#else
    int i;
    for (i = 0; i < count; i++) {
        int64_t r = alens[i] > 1 ? sys_net_sendto(h, bufs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0), addrs[i], alens[i])
                                 : sys_net_send(h, bufs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0));
        if (r < 0) return i > 0 ? i : (int)r;
    }
    return i;
#endif
}

int sys_net_shutdown(int h, int how) {
    int w = how == 0 ? SHUT_RD : how == 1 ? SHUT_WR : how == 2 ? SHUT_RDWR : -1;
    if (w < 0) return -EINVAL;
    return shutdown(h, w) == 0 ? 0 : NET_ERR();
}

/* A close that a signal cuts short has closed the descriptor all the same
   (Linux): it is not begun again, which could close another's. */
int sys_net_close(int h) {
    if (close(h) == 0 || errno == EINTR) return 0;
    return NET_ERR();
}

int sys_net_local(int h, char *addr, int cap) {
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    if (getsockname(h, (struct sockaddr *)&ss, &len) != 0) return NET_ERR();
    return net_addr_out((struct sockaddr *)&ss, len, addr, cap);
}

int sys_net_peer(int h, char *addr, int cap) {
    struct sockaddr_storage ss;
    socklen_t len = sizeof ss;
    if (getpeername(h, (struct sockaddr *)&ss, &len) != 0) return NET_ERR();
    return net_addr_out((struct sockaddr *)&ss, len, addr, cap);
}

/* an option's level and name on a socket of the family af: 0, or -e */
static int net_opt_name(int opt, int af, int *level, int *name) {
    int v6 = af == AF_INET6;
    switch (opt) {
    case NET_OPT_REUSEADDR: *level = SOL_SOCKET; *name = SO_REUSEADDR; return 0;
#ifdef SO_REUSEPORT
    case NET_OPT_REUSEPORT: *level = SOL_SOCKET; *name = SO_REUSEPORT; return 0;
#endif
    case NET_OPT_KEEPALIVE: *level = SOL_SOCKET; *name = SO_KEEPALIVE; return 0;
#ifdef TCP_KEEPIDLE
    case NET_OPT_KEEPIDLE: *level = IPPROTO_TCP; *name = TCP_KEEPIDLE; return 0;
#endif
#ifdef TCP_KEEPINTVL
    case NET_OPT_KEEPINTVL: *level = IPPROTO_TCP; *name = TCP_KEEPINTVL; return 0;
#endif
#ifdef TCP_KEEPCNT
    case NET_OPT_KEEPCNT: *level = IPPROTO_TCP; *name = TCP_KEEPCNT; return 0;
#endif
    case NET_OPT_SNDBUF: *level = SOL_SOCKET; *name = SO_SNDBUF; return 0;
    case NET_OPT_RCVBUF: *level = SOL_SOCKET; *name = SO_RCVBUF; return 0;
    case NET_OPT_BROADCAST: *level = SOL_SOCKET; *name = SO_BROADCAST; return 0;
    case NET_OPT_ERROR: *level = SOL_SOCKET; *name = SO_ERROR; return 0;
    case NET_OPT_TYPE: *level = SOL_SOCKET; *name = SO_TYPE; return 0;
    case NET_OPT_RCVLOWAT: *level = SOL_SOCKET; *name = SO_RCVLOWAT; return 0;
    case NET_OPT_OOBINLINE: *level = SOL_SOCKET; *name = SO_OOBINLINE; return 0;
    case NET_OPT_DONTROUTE: *level = SOL_SOCKET; *name = SO_DONTROUTE; return 0;
    case NET_OPT_DEBUG: *level = SOL_SOCKET; *name = SO_DEBUG; return 0;
#ifdef SO_ACCEPTCONN
    case NET_OPT_ACCEPTCONN: *level = SOL_SOCKET; *name = SO_ACCEPTCONN; return 0;
#endif
    case NET_OPT_NODELAY: *level = IPPROTO_TCP; *name = TCP_NODELAY; return 0;
#ifdef TCP_USER_TIMEOUT
    case NET_OPT_USER_TIMEOUT: *level = IPPROTO_TCP; *name = TCP_USER_TIMEOUT; return 0;
#endif
#ifdef TCP_NOTSENT_LOWAT
    case NET_OPT_NOTSENT_LOWAT: *level = IPPROTO_TCP; *name = TCP_NOTSENT_LOWAT; return 0;
#endif
#if defined(TCP_CORK)
    case NET_OPT_CORK: *level = IPPROTO_TCP; *name = TCP_CORK; return 0;
#elif defined(TCP_NOPUSH)
    case NET_OPT_CORK: *level = IPPROTO_TCP; *name = TCP_NOPUSH; return 0;
#endif
#ifdef TCP_FASTOPEN
    case NET_OPT_FASTOPEN: *level = IPPROTO_TCP; *name = TCP_FASTOPEN; return 0;
#endif
    case NET_OPT_V6ONLY: *level = IPPROTO_IPV6; *name = IPV6_V6ONLY; return 0;
    case NET_OPT_TTL:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_UNICAST_HOPS; } else { *level = IPPROTO_IP; *name = IP_TTL; }
        return 0;
    case NET_OPT_TCLASS:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_TCLASS; } else { *level = IPPROTO_IP; *name = IP_TOS; }
        return 0;
#if defined(IP_MTU) && defined(IPV6_MTU)
    case NET_OPT_MTU:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MTU; } else { *level = IPPROTO_IP; *name = IP_MTU; }
        return 0;
#endif
    case NET_OPT_MCAST_TTL:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MULTICAST_HOPS; } else { *level = IPPROTO_IP; *name = IP_MULTICAST_TTL; }
        return 0;
    case NET_OPT_MCAST_LOOP:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MULTICAST_LOOP; } else { *level = IPPROTO_IP; *name = IP_MULTICAST_LOOP; }
        return 0;
    case NET_OPT_RECV_PKTINFO:
#if defined(IP_PKTINFO)
        if (!v6) { *level = IPPROTO_IP; *name = IP_PKTINFO; return 0; }
#endif
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_RECVPKTINFO; return 0; }
        return -ENOPROTOOPT;
    case NET_OPT_RECV_TCLASS:
#if defined(IP_RECVTOS)
        if (!v6) { *level = IPPROTO_IP; *name = IP_RECVTOS; return 0; }
#endif
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_RECVTCLASS; return 0; }
        return -ENOPROTOOPT;
    case NET_OPT_RECV_HOPLIMIT:
#if defined(IP_RECVTTL)
        if (!v6) { *level = IPPROTO_IP; *name = IP_RECVTTL; return 0; }
#endif
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_RECVHOPLIMIT; return 0; }
        return -ENOPROTOOPT;
#ifdef UDP_SEGMENT
    case NET_OPT_UDP_SEGMENT: *level = IPPROTO_UDP; *name = UDP_SEGMENT; return 0;
#endif
#ifdef UDP_GRO
    case NET_OPT_UDP_GRO: *level = IPPROTO_UDP; *name = UDP_GRO; return 0;
#endif
    default: return -ENOPROTOOPT;
    }
}

int64_t sys_net_getopt(int h, int opt) {
    int af, level, name, value = 0;
    socklen_t len = sizeof value;
    switch (opt) {
    case NET_OPT_LINGER: {
        struct linger l;
        len = sizeof l;
        if (getsockopt(h, SOL_SOCKET, SO_LINGER, &l, &len) != 0) return NET_ERR();
        return l.l_onoff ? (int64_t)l.l_linger + 1 : 0;
    }
    case NET_OPT_NREAD: {
        int n = 0;
        return ioctl(h, FIONREAD, &n) == 0 ? n : NET_ERR();
    }
    case NET_OPT_ATMARK: {
        int r = sockatmark(h);
        return r < 0 ? NET_ERR() : r;
    }
    case NET_OPT_DOMAIN:
        af = net_family(h);
        return af == AF_INET ? NET_INET : af == AF_INET6 ? NET_INET6 : af == AF_UNIX ? NET_UNIX : -EBADF;
    case NET_OPT_DONTFRAG:
        af = net_family(h);
        if (af == AF_INET6) {
            if (getsockopt(h, IPPROTO_IPV6, IPV6_DONTFRAG, &value, &len) != 0) return NET_ERR();
            return value != 0;
        }
#if defined(IP_MTU_DISCOVER)
        if (getsockopt(h, IPPROTO_IP, IP_MTU_DISCOVER, &value, &len) != 0) return NET_ERR();
        return value == IP_PMTUDISC_DO || value == IP_PMTUDISC_PROBE;
#elif defined(IP_DONTFRAG)
        if (getsockopt(h, IPPROTO_IP, IP_DONTFRAG, &value, &len) != 0) return NET_ERR();
        return value != 0;
#else
        return -ENOPROTOOPT;
#endif
    case NET_OPT_MCAST_IF:
        af = net_family(h);
        if (af == AF_INET6) {
            if (getsockopt(h, IPPROTO_IPV6, IPV6_MULTICAST_IF, &value, &len) != 0) return NET_ERR();
            return value;
        }
#if defined(__linux__)
        {
            struct ip_mreqn mr;
            len = sizeof mr;
            memset(&mr, 0, sizeof mr);
            if (getsockopt(h, IPPROTO_IP, IP_MULTICAST_IF, &mr, &len) != 0) return NET_ERR();
            return len >= (socklen_t)sizeof mr ? mr.imr_ifindex : 0;
        }
#else
        return -ENOPROTOOPT;
#endif
    case NET_OPT_MCAST_TTL: case NET_OPT_MCAST_LOOP:
        af = net_family(h);
        if (af != AF_INET6) {
            unsigned char b = 0;
            len = sizeof b;
            if (getsockopt(h, IPPROTO_IP, opt == NET_OPT_MCAST_TTL ? IP_MULTICAST_TTL : IP_MULTICAST_LOOP, &b, &len) != 0)
                return NET_ERR();
            return b;
        }
        break;
    case NET_OPT_EXCLUSIVEADDRUSE: case NET_OPT_BINDTODEVICE: case NET_OPT_JOIN: case NET_OPT_LEAVE:
    case NET_OPT_TCP_INFO: case NET_OPT_PEERCRED:
        return -ENOPROTOOPT;
    default:
        break;
    }
    af = net_family(h);
    int r = net_opt_name(opt, af, &level, &name);
    if (r < 0) return r;
    if (getsockopt(h, level, name, &value, &len) != 0) return NET_ERR();
    if (opt == NET_OPT_TYPE) return net_kind_of(value);
    return value;
}

int sys_net_setopt(int h, int opt, int64_t v) {
    int af, level, name, value = (int)v;
    switch (opt) {
    case NET_OPT_LINGER: {
        struct linger l;
        l.l_onoff = v >= 0;
        l.l_linger = v >= 0 ? (int)v : 0;
        return setsockopt(h, SOL_SOCKET, SO_LINGER, &l, sizeof l) == 0 ? 0 : NET_ERR();
    }
    case NET_OPT_DONTFRAG:
        af = net_family(h);
        if (af == AF_INET6) return setsockopt(h, IPPROTO_IPV6, IPV6_DONTFRAG, &value, sizeof value) == 0 ? 0 : NET_ERR();
#if defined(IP_MTU_DISCOVER)
        value = v ? IP_PMTUDISC_PROBE : IP_PMTUDISC_DONT;
        return setsockopt(h, IPPROTO_IP, IP_MTU_DISCOVER, &value, sizeof value) == 0 ? 0 : NET_ERR();
#elif defined(IP_DONTFRAG)
        return setsockopt(h, IPPROTO_IP, IP_DONTFRAG, &value, sizeof value) == 0 ? 0 : NET_ERR();
#else
        return -ENOPROTOOPT;
#endif
    case NET_OPT_MCAST_IF:
        af = net_family(h);
        if (af == AF_INET6) return setsockopt(h, IPPROTO_IPV6, IPV6_MULTICAST_IF, &value, sizeof value) == 0 ? 0 : NET_ERR();
#if defined(__linux__)
        {
            struct ip_mreqn mr;
            memset(&mr, 0, sizeof mr);
            mr.imr_ifindex = value;
            return setsockopt(h, IPPROTO_IP, IP_MULTICAST_IF, &mr, sizeof mr) == 0 ? 0 : NET_ERR();
        }
#else
        return -ENOPROTOOPT;
#endif
    case NET_OPT_MCAST_TTL: case NET_OPT_MCAST_LOOP:
        af = net_family(h);
        if (af != AF_INET6) {
            unsigned char b = (unsigned char)v;
            return setsockopt(h, IPPROTO_IP, opt == NET_OPT_MCAST_TTL ? IP_MULTICAST_TTL : IP_MULTICAST_LOOP, &b, sizeof b) == 0
                ? 0 : NET_ERR();
        }
        break;
    case NET_OPT_ERROR: case NET_OPT_TYPE: case NET_OPT_NREAD: case NET_OPT_ATMARK: case NET_OPT_DOMAIN:
    case NET_OPT_MTU: case NET_OPT_ACCEPTCONN:
        return -EINVAL;   /* read only */
    case NET_OPT_EXCLUSIVEADDRUSE: case NET_OPT_BINDTODEVICE: case NET_OPT_JOIN: case NET_OPT_LEAVE:
    case NET_OPT_TCP_INFO: case NET_OPT_PEERCRED:
        return -ENOPROTOOPT;
    default:
        break;
    }
    af = net_family(h);
    int r = net_opt_name(opt, af, &level, &name);
    if (r < 0) return r;
    return setsockopt(h, level, name, &value, sizeof value) == 0 ? 0 : NET_ERR();
}

/* a membership's value: the interface (4), the group, then the source or
   the family 0 */
int sys_net_setopt_bytes(int h, int opt, const char *value, int n) {
    const unsigned char *p = (const unsigned char *)value;
    switch (opt) {
    case NET_OPT_BINDTODEVICE:
#ifdef SO_BINDTODEVICE
        return setsockopt(h, SOL_SOCKET, SO_BINDTODEVICE, value, (socklen_t)n) == 0 ? 0 : NET_ERR();
#else
        return -ENOPROTOOPT;
#endif
    case NET_OPT_JOIN: case NET_OPT_LEAVE: {
        struct sockaddr_storage group, source;
        socklen_t gl, sl;
        int join = opt == NET_OPT_JOIN, glen, r;
        if (n < 6) return -EINVAL;
        unsigned ifindex = net_get32(p);
        glen = p[4] == 4 ? 7 : p[4] == 6 ? 27 : 0;
        if (glen == 0 || 4 + glen > n) return -EINVAL;
        if ((r = net_addr_in(value + 4, glen, &group, &gl)) < 0) return r;
        int has_source = 4 + glen < n && p[4 + glen] != 0;
        if (has_source) {
            if ((r = net_addr_in(value + 4 + glen, n - 4 - glen, &source, &sl)) < 0) return r;
            if (source.ss_family != group.ss_family) return -EINVAL;
#if defined(MCAST_JOIN_SOURCE_GROUP)
            struct group_source_req gsr;
            memset(&gsr, 0, sizeof gsr);
            gsr.gsr_interface = ifindex;
            memcpy(&gsr.gsr_group, &group, gl);
            memcpy(&gsr.gsr_source, &source, sl);
            return setsockopt(h, group.ss_family == AF_INET6 ? IPPROTO_IPV6 : IPPROTO_IP,
                              join ? MCAST_JOIN_SOURCE_GROUP : MCAST_LEAVE_SOURCE_GROUP, &gsr, sizeof gsr) == 0 ? 0 : NET_ERR();
#else
            return -ENOPROTOOPT;
#endif
        }
        if (group.ss_family == AF_INET6) {
            struct ipv6_mreq mr;
            mr.ipv6mr_multiaddr = ((struct sockaddr_in6 *)(void *)&group)->sin6_addr;
            mr.ipv6mr_interface = ifindex;
            return setsockopt(h, IPPROTO_IPV6, join ? IPV6_JOIN_GROUP : IPV6_LEAVE_GROUP, &mr, sizeof mr) == 0 ? 0 : NET_ERR();
        }
#if defined(__linux__)
        struct ip_mreqn mr;
        memset(&mr, 0, sizeof mr);
        mr.imr_multiaddr = ((struct sockaddr_in *)(void *)&group)->sin_addr;
        mr.imr_ifindex = (int)ifindex;
#else
        struct ip_mreq mr;
        memset(&mr, 0, sizeof mr);
        mr.imr_multiaddr = ((struct sockaddr_in *)(void *)&group)->sin_addr;
        mr.imr_interface.s_addr = htonl(INADDR_ANY);
#endif
        return setsockopt(h, IPPROTO_IP, join ? IP_ADD_MEMBERSHIP : IP_DROP_MEMBERSHIP, &mr, sizeof mr) == 0 ? 0 : NET_ERR();
    }
    default:
        return -ENOPROTOOPT;
    }
}

/* TCP_INFO: the round trip and its variance in microseconds (4 each), the
   congestion window in bytes (8), the segment's size (4), the segments sent
   again (4); SO_PEERCRED: the process, the user and the group (4 each) */
int sys_net_getopt_bytes(int h, int opt, char *out, int cap) {
    unsigned char *o = (unsigned char *)out;
    switch (opt) {
#if defined(__linux__)
    case NET_OPT_TCP_INFO: {
        struct tcp_info ti;
        socklen_t len = sizeof ti;
        if (cap < 24) return -EINVAL;
        memset(&ti, 0, sizeof ti);
        if (getsockopt(h, IPPROTO_TCP, TCP_INFO, &ti, &len) != 0) return NET_ERR();
        uint64_t cwnd = (uint64_t)ti.tcpi_snd_cwnd * ti.tcpi_snd_mss;
        net_put32(o, ti.tcpi_rtt);
        net_put32(o + 4, ti.tcpi_rttvar);
        net_put32(o + 8, (uint32_t)(cwnd >> 32));
        net_put32(o + 12, (uint32_t)cwnd);
        net_put32(o + 16, ti.tcpi_snd_mss);
        net_put32(o + 20, ti.tcpi_total_retrans);
        return 24;
    }
    case NET_OPT_PEERCRED: {
        struct ucred u;
        socklen_t len = sizeof u;
        if (cap < 12) return -EINVAL;
        if (getsockopt(h, SOL_SOCKET, SO_PEERCRED, &u, &len) != 0) return NET_ERR();
        net_put32(o, (uint32_t)u.pid);
        net_put32(o + 4, (uint32_t)u.uid);
        net_put32(o + 8, (uint32_t)u.gid);
        return 12;
    }
#endif
    default:
        (void)h; (void)o; (void)cap;
        return -ENOPROTOOPT;
    }
}

/* ---- waiting */
static int64_t net_now_us(void) { return sys_clock_ns() / 1000; }
/* the milliseconds of a wait until deadline (microseconds of net_now_us;
   -1: none), at most about eleven days a call, never short of it */
static int net_ms_left(int64_t deadline) {
    if (deadline < 0) return -1;
    int64_t left = deadline - net_now_us();
    if (left <= 0) return 0;
    left = (left + 999) / 1000;
    return left > 1000000000 ? 1000000000 : (int)left;
}
static int64_t net_deadline(int64_t microseconds) {
    int64_t now = net_now_us();
    return microseconds < 0 ? -1 : microseconds > INT64_MAX - now ? INT64_MAX : now + microseconds;
}
static int net_time_up(int64_t deadline) { return deadline >= 0 && net_now_us() >= deadline; }
static short net_poll_events(int events) {
    return (short)(((events & NET_EV_READ) ? POLLIN : 0) | ((events & NET_EV_WRITE) ? POLLOUT : 0) |
                   ((events & NET_EV_PRI) ? POLLPRI : 0));
}
/* what poll saw, as NetSys says it: the end of the stream can be read, and
   an error lets what waits go on to meet it */
static int net_poll_seen(short r) {
    int e = 0;
    if (r & POLLIN) e |= NET_EV_READ;
    if (r & POLLOUT) e |= NET_EV_WRITE;
    if (r & POLLPRI) e |= NET_EV_PRI;
    if (r & POLLHUP) e |= NET_EV_HUP | NET_EV_READ;
    if (r & POLLERR) e |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    if (r & POLLNVAL) e |= NET_EV_ERR;
    return e;
}

/* poll a signal ends, whatever SA_RESTART says: begun again with the time
   that is left, unless the signal was the user's interrupt, caught */
int sys_net_wait(int h, int events, int64_t microseconds, const volatile int *interrupt) {
    struct pollfd q;
    int64_t deadline = net_deadline(microseconds);
    if (h < 0) return -EBADF;
    q.fd = h;
    q.events = net_poll_events(events);
    for (;;) {
        q.revents = 0;
        int k = poll(&q, 1, net_ms_left(deadline));
        if (k > 0) return net_poll_seen(q.revents);
        if (k == 0) { if (deadline < 0 || net_time_up(deadline)) return 0; continue; }
        if (errno != EINTR) return NET_ERR();
        if (interrupted(interrupt)) return -EINTR;
    }
}

/* Pollers: a table of them, the slot's number the poller's. A poller is
   its process's: one inherited over fork answers EBADF (an epoll set the
   parent and the child both changed would be each one's surprise). */
typedef struct {
    int portable, epfd;
    int64_t pid;
    struct pollfd *fds;
    int *tokens;
    int n, cap;
} NetPoller;
static Table net_pollers;

static NetPoller *net_poller(int p) {
    NetPoller *q = table_entry(&net_pollers, p, 0);
    return q && q->pid == (int64_t)getpid() ? q : NULL;
}

static void net_poller_free(NetPoller *q) {
    free(q->fds);
    free(q->tokens);
    free(q);
}

int sys_net_poller_new(int portable) {
    NetPoller *q = calloc(1, sizeof *q);
    if (!q) return -ENOMEM;
    q->epfd = -1;
    q->portable = 1;
#if defined(__linux__)
    if (!portable) {
        q->epfd = epoll_create1(EPOLL_CLOEXEC);
        if (q->epfd < 0) { int e = NET_ERR(); free(q); return e; }
        q->portable = 0;
    }
#else
    (void)portable;
#endif
    q->pid = (int64_t)getpid();
    int i = table_put(&net_pollers, -1, q);
    if (i < 0) { if (q->epfd >= 0) close(q->epfd); net_poller_free(q); return -ENOMEM; }
    return i;
}

int sys_net_poller_ctl(int p, int h, int events, int token) {
    NetPoller *q = net_poller(p);
    if (!q) return -EBADF;
    if (h < 0 || token < 0) return -EINVAL;
#if defined(__linux__)
    if (!q->portable) {
        struct epoll_event ev;
        memset(&ev, 0, sizeof ev);
        ev.events = (uint32_t)(((events & NET_EV_READ) ? EPOLLIN | EPOLLRDHUP : 0) | ((events & NET_EV_WRITE) ? EPOLLOUT : 0) |
                               ((events & NET_EV_PRI) ? EPOLLPRI : 0));
        ev.data.u64 = (uint64_t)(uint32_t)token;
        if (events == 0) return epoll_ctl(q->epfd, EPOLL_CTL_DEL, h, &ev) == 0 || errno == ENOENT || errno == EBADF ? 0 : NET_ERR();
        if (epoll_ctl(q->epfd, EPOLL_CTL_MOD, h, &ev) == 0) return 0;
        if (errno != ENOENT) return NET_ERR();
        return epoll_ctl(q->epfd, EPOLL_CTL_ADD, h, &ev) == 0 ? 0 : NET_ERR();
    }
#endif
    int i;
    for (i = 0; i < q->n; i++) if (q->fds[i].fd == h) break;
    if (events == 0) {
        if (i < q->n) { q->n--; q->fds[i] = q->fds[q->n]; q->tokens[i] = q->tokens[q->n]; }
        return 0;
    }
    if (i == q->n) {
        if (q->n == q->cap) {
            int cap = q->cap ? q->cap * 2 : 16;
            struct pollfd *fds = realloc(q->fds, (size_t)cap * sizeof *fds);
            if (!fds) return -ENOMEM;
            q->fds = fds;
            int *tokens = realloc(q->tokens, (size_t)cap * sizeof *tokens);
            if (!tokens) return -ENOMEM;
            q->tokens = tokens;
            q->cap = cap;
        }
        q->n++;
        q->fds[i].fd = h;
    }
    q->fds[i].events = net_poll_events(events);
    q->tokens[i] = token;
    return 0;
}

#if defined(__linux__)
static int net_epoll_seen(uint32_t r) {
    int e = 0;
    if (r & EPOLLIN) e |= NET_EV_READ;
    if (r & EPOLLOUT) e |= NET_EV_WRITE;
    if (r & EPOLLPRI) e |= NET_EV_PRI;
    if (r & (EPOLLHUP | EPOLLRDHUP)) e |= NET_EV_HUP | NET_EV_READ;
    if (r & EPOLLERR) e |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    return e;
}
#endif

int sys_net_poller_wait(int p, char *out, int cap, int64_t microseconds, const volatile int *interrupt) {
    NetPoller *q = net_poller(p);
    unsigned char *o = (unsigned char *)out;
    int max = cap / 8;
    int64_t deadline = net_deadline(microseconds);
    if (!q) return -EBADF;
    if (max <= 0) return -EINVAL;
    for (;;) {
        int k;
#if defined(__linux__)
        if (!q->portable) {
            struct epoll_event evs[64];
            k = epoll_wait(q->epfd, evs, max < 64 ? max : 64, net_ms_left(deadline));
            if (k > 0) {
                for (int i = 0; i < k; i++) {
                    net_put32(o + 8 * i, (uint32_t)evs[i].data.u64);
                    net_put32(o + 8 * i + 4, (uint32_t)net_epoll_seen(evs[i].events));
                }
                return k;
            }
        } else
#endif
        {
            for (int i = 0; i < q->n; i++) q->fds[i].revents = 0;
            k = poll(q->fds, (nfds_t)q->n, net_ms_left(deadline));
            if (k > 0) {
                int got = 0;
                for (int i = 0; i < q->n && got < max; i++)
                    if (q->fds[i].revents) {
                        net_put32(o + 8 * got, (uint32_t)q->tokens[i]);
                        net_put32(o + 8 * got + 4, (uint32_t)net_poll_seen(q->fds[i].revents));
                        got++;
                    }
                return got;
            }
        }
        if (k == 0) { if (deadline < 0 || net_time_up(deadline)) return 0; continue; }
        if (errno != EINTR) return NET_ERR();
        if (interrupted(interrupt)) return -EINTR;
    }
}

int sys_net_poller_waits_for(int p, int *h, int *events, int cap) {
    NetPoller *q = net_poller(p);
    if (!q) return -EBADF;
    if (!q->portable) {
        if (cap > 0) { h[0] = q->epfd; events[0] = NET_EV_READ; }
        return 1;
    }
    for (int i = 0; i < q->n && i < cap; i++) {
        h[i] = q->fds[i].fd;
        events[i] = ((q->fds[i].events & POLLIN) ? NET_EV_READ : 0) | ((q->fds[i].events & POLLOUT) ? NET_EV_WRITE : 0) |
                    ((q->fds[i].events & POLLPRI) ? NET_EV_PRI : 0);
    }
    return q->n;
}

int sys_net_poller_close(int p, int *fd) {
    NetPoller *q = table_entry(&net_pollers, p, 1);
    *fd = -1;
    if (!q) return -EBADF;
    *fd = q->epfd;   /* (a child's is its inherited copy, and no more) */
    net_poller_free(q);
    return 0;
}

int sys_net_poller_backend(int p) {
    NetPoller *q = net_poller(p);
    if (!q) return -EBADF;
    return q->portable ? 1 : 0;
}

/* ---- names: answers built in a growing buffer */
typedef struct { unsigned char *p; size_t at, cap; int failed; } NetBuf;
static void nb_need(NetBuf *b, size_t n) {
    if (b->failed || b->at + n <= b->cap) return;
    size_t cap = b->cap ? b->cap : 256;
    while (cap < b->at + n) cap *= 2;
    unsigned char *q = realloc(b->p, cap);
    if (!q) { b->failed = 1; return; }
    b->p = q;
    b->cap = cap;
}
static void nb_bytes(NetBuf *b, const void *v, size_t n) {
    nb_need(b, n);
    if (b->failed) return;
    if (n) memcpy(b->p + b->at, v, n);
    b->at += n;
}
static void nb_u8(NetBuf *b, unsigned v) { unsigned char c = (unsigned char)v; nb_bytes(b, &c, 1); }
static void nb_u16(NetBuf *b, unsigned v) { unsigned char c[2]; net_put16(c, v); nb_bytes(b, c, 2); }
static void nb_u32(NetBuf *b, uint32_t v) { unsigned char c[4]; net_put32(c, v); nb_bytes(b, c, 4); }
static void nb_string(NetBuf *b, const char *s) {
    size_t n = s ? strlen(s) : 0;
    if (n > 65535) n = 65535;
    nb_u16(b, (unsigned)n);
    nb_bytes(b, s, n);
}
static void nb_addr(NetBuf *b, const struct sockaddr *sa, socklen_t len) {
    char a[NET_ADDR_MAX];
    int k = net_addr_out(sa, len, a, sizeof a);
    if (k < 0) { a[0] = 0; k = 1; }
    nb_bytes(b, a, (size_t)k);
}
static char *nb_done(NetBuf *b, int *n) {
    if (b->failed) { free(b->p); return NULL; }
    *n = (int)b->at;
    return (char *)b->p;
}
static int net_eai(int e) {
    switch (e) {
    case EAI_NONAME: return 1;
#ifdef EAI_NODATA
    case EAI_NODATA: return 1;
#endif
#ifdef EAI_ADDRFAMILY
    case EAI_ADDRFAMILY: return 1;
#endif
    case EAI_AGAIN: return 2;
    case EAI_FAIL: return 3;
    case EAI_FAMILY: return 4;
    case EAI_SERVICE: return 5;
    case EAI_MEMORY: return 6;
    case EAI_BADFLAGS: return 7;
    case EAI_SOCKTYPE: return 8;
    case EAI_SYSTEM: return net_fail(errno);
    default: return 9;
    }
}

/* the status (0), how many (2), and for each its kind (1), its protocol
   (1) and its address; then the canonical name (2 and its bytes) */
char *sys_net_resolve(const char *host, const char *service, int family, int kind, int flags, int *n) {
    struct addrinfo hints, *res = NULL, *ai;
    NetBuf b = { NULL, 0, 0, 0 };
    unsigned count = 0;
    memset(&hints, 0, sizeof hints);
    hints.ai_family = family == 1 ? AF_INET : family == 2 ? AF_INET6 : AF_UNSPEC;
    hints.ai_socktype = kind == 1 ? SOCK_STREAM : kind == 2 ? SOCK_DGRAM : 0;
    hints.ai_flags = ((flags & 1) ? AI_PASSIVE : 0) | ((flags & 2) ? AI_NUMERICHOST : 0) |
                     ((flags & 4) ? AI_NUMERICSERV : 0) | ((flags & 8) ? AI_ADDRCONFIG : 0) |
                     ((flags & 16) ? AI_CANONNAME : 0);
    int e = getaddrinfo(host && *host ? host : NULL, service && *service ? service : NULL, &hints, &res);
    if (e != 0) { nb_u32(&b, (uint32_t)net_eai(e)); return nb_done(&b, n); }
    for (ai = res; ai; ai = ai->ai_next)
        if ((ai->ai_family == AF_INET || ai->ai_family == AF_INET6) && count < 65535) count++;
    nb_u32(&b, 0);
    nb_u16(&b, count);
    count = 0;
    for (ai = res; ai && count < 65535; ai = ai->ai_next) {
        if (ai->ai_family != AF_INET && ai->ai_family != AF_INET6) continue;
        int k = net_kind_of(ai->ai_socktype);
        nb_u8(&b, k < 0 ? 255 : (unsigned)k);
        nb_u8(&b, (unsigned)ai->ai_protocol & 255);
        nb_addr(&b, ai->ai_addr, ai->ai_addrlen);
        count++;
    }
    nb_string(&b, res && (flags & 16) ? res->ai_canonname : NULL);
    freeaddrinfo(res);
    return nb_done(&b, n);
}

/* the status, then the host and the service (2 and the bytes each) */
char *sys_net_nameinfo(const char *addr, int an, int flags, int *n) {
    struct sockaddr_storage ss;
    socklen_t len;
    char host[NI_MAXHOST], serv[NI_MAXSERV];
    NetBuf b = { NULL, 0, 0, 0 };
    int r = net_addr_in(addr, an, &ss, &len);
    if (r < 0) { nb_u32(&b, (uint32_t)r); return nb_done(&b, n); }
    int f = ((flags & 1) ? NI_NUMERICHOST : 0) | ((flags & 2) ? NI_NUMERICSERV : 0) |
            ((flags & 4) ? NI_NAMEREQD : 0) | ((flags & 8) ? NI_DGRAM : 0) | ((flags & 16) ? NI_NOFQDN : 0);
    int e = getnameinfo((struct sockaddr *)&ss, len, host, sizeof host, serv, sizeof serv, f);
    if (e != 0) { nb_u32(&b, (uint32_t)net_eai(e)); return nb_done(&b, n); }
    nb_u32(&b, 0);
    nb_string(&b, host);
    nb_string(&b, serv);
    return nb_done(&b, n);
}

static int net_prefix_bits(const struct sockaddr *mask) {
    const unsigned char *p;
    int n, bits = 0;
    if (!mask) return 0;
    if (mask->sa_family == AF_INET) { p = (const unsigned char *)&((const struct sockaddr_in *)(const void *)mask)->sin_addr; n = 4; }
    else if (mask->sa_family == AF_INET6) { p = (const unsigned char *)&((const struct sockaddr_in6 *)(const void *)mask)->sin6_addr; n = 16; }
    else return 0;
    for (int i = 0; i < n; i++)
        for (int k = 7; k >= 0; k--) { if (p[i] & (1u << k)) bits++; else return bits; }
    return bits;
}
static unsigned net_if_flags(unsigned f) {
    return ((f & IFF_UP) ? 1u : 0) | ((f & IFF_RUNNING) ? 2u : 0) | ((f & IFF_LOOPBACK) ? 4u : 0) |
           ((f & IFF_MULTICAST) ? 8u : 0) | ((f & IFF_POINTOPOINT) ? 16u : 0) | ((f & IFF_BROADCAST) ? 32u : 0);
}

/* the status, how many (2), and for each: its name (2 and the bytes), its
   index (4), its flags (4: 1 up, 2 running, 4 loopback, 8 multicast,
   16 point-to-point, 32 broadcast), its MTU (4, 0 unknown), its hardware
   address (1 and the bytes), and its addresses (2, then for each the
   prefix's length (1) and the address) */
char *sys_net_interfaces(int *n) {
    struct ifaddrs *all = NULL, *a, *b2;
    NetBuf b = { NULL, 0, 0, 0 };
    if (getifaddrs(&all) != 0) { nb_u32(&b, (uint32_t)NET_ERR()); return nb_done(&b, n); }
    unsigned count = 0;
    for (a = all; a; a = a->ifa_next) {
        int first = 1;
        for (b2 = all; b2 != a; b2 = b2->ifa_next) if (strcmp(b2->ifa_name, a->ifa_name) == 0) { first = 0; break; }
        if (first && count < 65535) count++;
    }
    int probe = socket(AF_INET, SOCK_DGRAM, 0);
    nb_u32(&b, 0);
    nb_u16(&b, count);
    for (a = all; a; a = a->ifa_next) {
        int first = 1;
        for (b2 = all; b2 != a; b2 = b2->ifa_next) if (strcmp(b2->ifa_name, a->ifa_name) == 0) { first = 0; break; }
        if (!first) continue;
        unsigned mtu = 0, naddr = 0, hwlen = 0;
        unsigned char hw[32];
#if defined(__linux__) && defined(SIOCGIFMTU)
        if (probe >= 0) {
            struct ifreq ifr;
            memset(&ifr, 0, sizeof ifr);
            snprintf(ifr.ifr_name, sizeof ifr.ifr_name, "%s", a->ifa_name);
            if (ioctl(probe, SIOCGIFMTU, &ifr) == 0 && ifr.ifr_mtu > 0) mtu = (unsigned)ifr.ifr_mtu;
        }
#endif
        for (b2 = a; b2; b2 = b2->ifa_next) {
            if (strcmp(b2->ifa_name, a->ifa_name) != 0 || !b2->ifa_addr) continue;
            if (b2->ifa_addr->sa_family == AF_INET || b2->ifa_addr->sa_family == AF_INET6) naddr++;
#if defined(__linux__)
            else if (b2->ifa_addr->sa_family == AF_PACKET && hwlen == 0) {
                const struct sockaddr_ll *ll = (const struct sockaddr_ll *)(const void *)b2->ifa_addr;
                hwlen = ll->sll_halen <= sizeof hw ? ll->sll_halen : 0;
                memcpy(hw, ll->sll_addr, hwlen);
            }
#endif
        }
        nb_string(&b, a->ifa_name);
        nb_u32(&b, if_nametoindex(a->ifa_name));
        nb_u32(&b, net_if_flags(a->ifa_flags));
        nb_u32(&b, mtu);
        nb_u8(&b, hwlen);
        nb_bytes(&b, hw, hwlen);
        nb_u16(&b, naddr);
        for (b2 = a; b2; b2 = b2->ifa_next) {
            if (strcmp(b2->ifa_name, a->ifa_name) != 0 || !b2->ifa_addr) continue;
            int f = b2->ifa_addr->sa_family;
            if (f != AF_INET && f != AF_INET6) continue;
            nb_u8(&b, (unsigned)net_prefix_bits(b2->ifa_netmask));
            nb_addr(&b, b2->ifa_addr, f == AF_INET ? sizeof(struct sockaddr_in) : sizeof(struct sockaddr_in6));
        }
    }
    if (probe >= 0) close(probe);
    freeifaddrs(all);
    return nb_done(&b, n);
}

int sys_net_if_index(const char *name) { return (int)if_nametoindex(name); }

char *sys_net_if_name(int index) {
    char name[IF_NAMESIZE + 1];
    if (index <= 0 || !if_indextoname((unsigned)index, name)) return NULL;
    char *out = malloc(strlen(name) + 1);
    if (out) strcpy(out, name);
    return out;
}

/* sendfile cannot say MSG_NOSIGNAL: SIGPIPE is held back around it */
int64_t sys_net_sendfile(int h, int fd, int64_t offset, int64_t n) {
#if defined(__linux__)
    off_t off = (off_t)offset;
    ssize_t k;
    sigset_t old;
    if (offset < 0 || n < 0) return -EINVAL;
    pipe_hold(&old);
    do k = sendfile(h, fd, &off, (size_t)n); while (k < 0 && errno == EINTR);
    pipe_release(h, k < 0 && errno == EPIPE, &old);
    return k < 0 ? NET_ERR() : (int64_t)k;
#else
    (void)h; (void)fd; (void)offset; (void)n;
    return -ENOSYS;
#endif
}

/* POSIX makes the echo with a socket (lib/net's Icmp) */
int sys_net_icmp_echo(const char *addr, int an, const char *payload, int pn, int64_t microseconds,
                      char *out, int cap) {
    (void)addr; (void)an; (void)payload; (void)pn; (void)microseconds; (void)out; (void)cap;
    return -ENOSYS;
}

static int nosys(void) { errno = ENOSYS; return -1; }
#define NOSYS_INT nosys()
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

/* ---------------------------------------------------------- executable memory */
void *sys_code_alloc(size_t size) {
    void *p = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    return p == MAP_FAILED ? NULL : p;
}
size_t sys_code_page(void) {
    long n = sysconf(_SC_PAGESIZE);
    return n > 0 ? (size_t)n : 4096;
}
int sys_code_protect(void *code, size_t size, int executable) {
    return mprotect(code, size, executable ? PROT_READ | PROT_EXEC : PROT_READ | PROT_WRITE) == 0;
}
void sys_code_flush(void *code, size_t size) {
#if defined(__GNUC__)
    __builtin___clear_cache((char *)code, (char *)code + size);
#else
    (void)code; (void)size;
#endif
}
void sys_code_free(void *code, size_t size) { munmap(code, size); }
#if defined(__linux__)
/* The memory twice, wherever the system puts it. Shared memory of no file,
   executable from the first, and mapped again by an mremap of no bytes,
   the second mapping then made writable: it wants no file and makes no
   page executable that was not, which a sandbox may refuse (systemd's
   MemoryDenyWriteExecute), and a profiler takes its code for a JIT's by
   its name, /dev/zero, as it does not a file's (perf's /tmp/perf-PID.map).
   Where the mremap is refused -- qemu's of a program for another machine
   -- a file in memory, mapped twice. */
static void *twice(size_t size, void **write) {
    void *x = mmap(NULL, size, PROT_READ | PROT_EXEC, MAP_SHARED | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    if (x == MAP_FAILED) return NULL;
    void *w = mremap(x, 0, size, MREMAP_MAYMOVE);
    if (w != MAP_FAILED && mprotect(w, size, PROT_READ | PROT_WRITE) != 0) { munmap(w, size); w = MAP_FAILED; }
#ifdef SYS_memfd_create
    if (w == MAP_FAILED) {
        munmap(x, size);
        int fd = (int)syscall(SYS_memfd_create, "rune-jit", 1u);   /* 1: MFD_CLOEXEC */
        if (fd < 0) return NULL;
        x = MAP_FAILED;
        if (ftruncate(fd, (off_t)size) == 0) {
            x = mmap(NULL, size, PROT_READ | PROT_EXEC, MAP_SHARED, fd, 0);
            if (x != MAP_FAILED) w = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
        }
        int e = errno;
        close(fd);
        errno = e;
        if (x == MAP_FAILED) return NULL;
    }
#endif
    if (w == MAP_FAILED) { int e = errno; munmap(x, size); errno = e; return NULL; }
    *write = w;
    return x;
}
void *sys_code_twice(size_t size, void *at, void **write) {
    void *w, *x = twice(size, &w);
    if (!x) return NULL;
    if (at && mremap(x, size, size, MREMAP_MAYMOVE | MREMAP_FIXED, at) == MAP_FAILED) {
        int e = errno;
        munmap(x, size);
        munmap(w, size);
        errno = e;
        return NULL;
    }
    *write = w;
    return at ? at : x;
}
int sys_code_twice_again(void *code, void *write, size_t size, size_t low, size_t high) {
    void *w, *x = twice(size, &w);
    if (!x) return 0;
    memcpy(w, code, low);
    memcpy((char *)w + high, (char *)code + high, size - high);
    /* where one of the two does not move, the caller writes nothing more,
       and the code is the parent's or the copy, which are the same */
    if (mremap(x, size, size, MREMAP_MAYMOVE | MREMAP_FIXED, code) == MAP_FAILED) { munmap(x, size); munmap(w, size); return 0; }
    sys_code_flush(code, low);
    sys_code_flush((char *)code + high, size - high);
    if (mremap(w, size, size, MREMAP_MAYMOVE | MREMAP_FIXED, write) == MAP_FAILED) { munmap(w, size); return 0; }
    return 1;
}
void sys_code_twice_free(void *code, void *write, size_t size) { munmap(code, size); munmap(write, size); }
#else
void *sys_code_twice(size_t size, void *at, void **write) { (void)size; (void)at; (void)write; errno = ENOSYS; return NULL; }
int sys_code_twice_again(void *code, void *write, size_t size, size_t low, size_t high) {
    (void)code; (void)write; (void)size; (void)low; (void)high;
    errno = ENOSYS;
    return 0;
}
void sys_code_twice_free(void *code, void *write, size_t size) { (void)code; (void)write; (void)size; }
#endif
int sys_code_marker(const char *path) {
    int fd = open(path, O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    void *p = mmap(NULL, sys_code_page(), PROT_READ | PROT_EXEC, MAP_PRIVATE, fd, 0);
    int e = errno;
    close(fd);
    if (p == MAP_FAILED) { errno = e; return -1; }
    return 0;
}

/* ---------------------------------------------------------- interrupts:
   SIGINT, restarting what it interrupts but a terminal's read
   (sys_read_fd), caught even where the process was started with it
   ignored, since the program asked; what there was before is put back when
   nobody catches it any more. One handler tells everybody who catches it.
   All of it is signal_lock's. */
typedef struct Catcher {
    struct Catcher *next;
    volatile int *flag;
    volatile uintptr_t *limit, *alloc;
    void (*tell)(void *);
    void *who;
} Catcher;
static Catcher *catchers;
static struct sigaction interrupt_before;
static void on_interrupt(int sig) {
    (void)sig;
    sigset_t before;
    int kept = errno;   /* the code that is interrupted may be about to read it */
    signals_hold(&before);
    for (Catcher *c = catchers; c; c = c->next) {
        /* the other bits of the flag are the VM's own (VM.interrupt) */
        __atomic_fetch_or(c->flag, 1, __ATOMIC_SEQ_CST);
        if (c->limit) __atomic_store_n(c->limit, 0, __ATOMIC_SEQ_CST);
        if (c->alloc) __atomic_store_n(c->alloc, 0, __ATOMIC_SEQ_CST);
        if (c->tell) c->tell(c->who);
    }
    signals_let_go(&before);
    errno = kept;
}
int sys_interrupt_catch(volatile int *flag, volatile uintptr_t *limit, volatile uintptr_t *alloc, void (*tell)(void *), void *who) {
    Catcher *c = malloc(sizeof *c), *known;
    if (!c) { errno = ENOMEM; return -1; }
    c->flag = flag; c->limit = limit; c->alloc = alloc; c->tell = tell; c->who = who;
    int r = 0;
    sigset_t before;
    signals_hold(&before);
    for (known = catchers; known && known->flag != flag; known = known->next) { }
    if (known) { known->limit = limit; known->alloc = alloc; known->tell = tell; known->who = who; }
    else if (!catchers) {
        struct sigaction sa;
        memset(&sa, 0, sizeof sa);
        sa.sa_handler = on_interrupt;
        sigemptyset(&sa.sa_mask);
        sa.sa_flags = SA_RESTART;
        r = sigaction(SIGINT, &sa, &interrupt_before);
    }
    if (r == 0 && !known) { c->next = catchers; catchers = c; }
    signals_let_go(&before);
    if (r != 0 || known) { int e = errno; free(c); errno = e; }
    return r;
}
void sys_interrupt_leave(volatile int *flag) {
    Catcher *gone = NULL;
    sigset_t before;
    signals_hold(&before);
    for (Catcher **at = &catchers; *at; at = &(*at)->next)
        if ((*at)->flag == flag) { gone = *at; *at = gone->next; break; }
    if (gone && !catchers) sigaction(SIGINT, &interrupt_before, NULL);
    signals_let_go(&before);
    free(gone);
}
int64_t sys_event_new(void) { errno = ENOSYS; return -1; }
int sys_event_set(int64_t handle) { (void)handle; errno = ENOSYS; return -1; }

int sys_random(void *out, size_t n) {
    int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    if (fd < 0) return -1;
    size_t got = 0;
    while (got < n) {
        ssize_t k = read(fd, (char *)out + got, n - got);
        if (k < 0 && errno == EINTR) continue;
        if (k <= 0) { int e = k < 0 ? errno : EIO; close(fd); errno = e; return -1; }
        got += (size_t)k;
    }
    close(fd);
    return 0;
}

/* ---------------------------------------------------------- the terminal
   of a line editor (sys.h). What the terminal was is kept from the
   sys_term_enter that found it as it was; terminal.fd is the terminal from
   just before it is raw until it is put back, -1 otherwise. Put back from a
   signal handler too, by tcsetattr and write alone, which are
   async-signal-safe, and there without a wait: what a stopped terminal holds
   does not keep the signal from ending the process. A process has one, so the calls take term_lock, and
   what the handlers read, the Terminal, is signal_lock's; the count of
   resizes and the pipe that tells of them are atomic. */
typedef struct {
    struct termios before;
    int fd, out, quiet;        /* quiet: which mode it is put in again after a stop */
    size_t undo_n;
    char undo[TERM_UNDO];
} Terminal;
static Terminal terminal = { .fd = -1, .out = -1 };
static int term_exits;             /* it is put back at the exit */
static int term_resize_count;
static int term_resize_counting;
static int term_handlers;

/* A resize can arrive while the editor draws, before its next poll. Keep
   a notification readable until that read, rather than relying on EINTR.
   Each process owns its pipe: a fork must not drain its parent's wake-up. */
static int term_resize_reader = -1;
static int term_resize_writer = -1;
static int term_resize_owner;
static int term_resize_read_count;

static int term_resizes(void) { return __atomic_load_n(&term_resize_count, __ATOMIC_ACQUIRE); }

/* the pipe, made where this process has none yet; term_lock's */
static int term_resize_channel(void) {
    if (term_resize_reader >= 0 && term_resize_owner == getpid()) return 0;
    int writer = __atomic_exchange_n(&term_resize_writer, -1, __ATOMIC_SEQ_CST);
    if (writer >= 0) close(writer);
    if (term_resize_reader >= 0) close(term_resize_reader);
    term_resize_reader = -1;
    int p[2];
    if (pipe(p) != 0) return -1;
    for (int i = 0; i < 2; i++) {
        int flags = fcntl(p[i], F_GETFL);
        if (flags < 0 || fcntl(p[i], F_SETFL, flags | O_NONBLOCK) < 0 ||
            fcntl(p[i], F_SETFD, FD_CLOEXEC) < 0) {
            int saved = errno;
            close(p[0]); close(p[1]); errno = saved;
            return -1;
        }
    }
    term_resize_reader = p[0];
    __atomic_store_n(&term_resize_owner, (int)getpid(), __ATOMIC_SEQ_CST);
    __atomic_store_n(&term_resize_writer, p[1], __ATOMIC_SEQ_CST);
    return 0;
}

static void term_resized(void) {
    int saved = errno, n = term_resizes();
    while (!__atomic_compare_exchange_n(&term_resize_count, &n, n == INT_MAX ? 0 : n + 1, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST)) { }
    int writer = __atomic_load_n(&term_resize_writer, __ATOMIC_SEQ_CST);
    if (writer >= 0 && __atomic_load_n(&term_resize_owner, __ATOMIC_SEQ_CST) == (int)getpid()) {
        char byte = 0;
        /* A full pipe already wakes the reader. Retry only an interrupt. */
        ssize_t k;
        do { k = write(writer, &byte, 1); } while (k < 0 && errno == EINTR);
    }
    errno = saved;
}

static void term_resize_drain(void) {
    char buf[256];
    ssize_t n = 0;
    if (term_resize_reader >= 0)
    do { n = read(term_resize_reader, buf, sizeof buf); } while (n > 0 || (n < 0 && errno == EINTR));
    term_resize_read_count = term_resizes();
}

/* raw, or quiet (sys_term_enter), from what it was before; `action` as
   tcsetattr's */
static int term_raw(int fd, struct termios t, int quiet, int action) {
    if (quiet) {
        /* keys queued as they are typed, Enter a carriage return still,
           for the raw mode that reads them next */
        t.c_iflag &= ~(tcflag_t)(INLCR | IGNCR | ICRNL);
        t.c_lflag &= ~(tcflag_t)(ECHO | ECHONL | ICANON);
        t.c_cc[VMIN] = 1;
        t.c_cc[VTIME] = 0;
        return tcsetattr(fd, action, &t);
    }
    t.c_iflag &= ~(tcflag_t)(IGNBRK | BRKINT | PARMRK | ISTRIP | INLCR | IGNCR | ICRNL | IXON);
    t.c_lflag &= ~(tcflag_t)(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
    t.c_cflag &= ~(tcflag_t)(CSIZE | PARENB);
    t.c_cflag |= CS8;
    t.c_cc[VMIN] = 1;
    t.c_cc[VTIME] = 0;
    return tcsetattr(fd, action, &t);
}

/* What the terminal is put back to, taken: whoever takes it, a handler or a
   call, puts it back, and nobody else (its fd is -1 then). */
static Terminal term_take(void) {
    sigset_t before;
    signals_hold(&before);
    Terminal t = terminal;
    terminal.fd = -1;
    signals_let_go(&before);
    return t;
}
static void term_put_back(const Terminal *t, int how) {
    if (t->fd < 0) return;
    if (t->undo_n > 0 && t->out >= 0 && how != TERM_WRITTEN) {
        struct pollfd room = {t->out, POLLOUT, 0};
        if (how == TERM_WAITS || (poll(&room, 1, 0) == 1 && (room.revents & POLLOUT))) {
            ssize_t k = write(t->out, t->undo, t->undo_n);
            (void)k;
        }
    }
    tcsetattr(t->fd, how == TERM_WAITS ? TCSADRAIN : TCSANOW, &t->before);
}
static void term_give(const Terminal *t) {
    sigset_t before;
    signals_hold(&before);
    terminal = *t;
    signals_let_go(&before);
}
static void term_restore(void) {
    Terminal t = term_take();
    term_put_back(&t, TERM_WAITS);
}

/* SIGTERM, SIGHUP and SIGQUIT: the terminal put back, then the signal's
   own action, which ends the process. SIGTSTP: put back, stopped, and raw
   again when continued. */
static const int term_ending[] = {SIGTERM, SIGHUP, SIGQUIT};
static void on_term_signal(int sig);
static void term_catch(int sig) {
    struct sigaction sa;
    memset(&sa, 0, sizeof sa);
    sa.sa_handler = on_term_signal;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = SA_RESTART;
    sigaction(sig, &sa, NULL);
}
static void on_term_signal(int sig) {
    int saved = errno;
    Terminal t = term_take();
    term_put_back(&t, TERM_AT_ONCE);
    signal(sig, SIG_DFL);
    /* the signal is blocked while its handler runs; let it in at once */
    sigset_t set;
    sigemptyset(&set);
    sigaddset(&set, sig);
    sigprocmask(SIG_UNBLOCK, &set, NULL);
    raise(sig);
    /* only a stop comes back here, when the process is continued */
    term_catch(sig);
    if (t.fd >= 0 && term_raw(t.fd, t.before, t.quiet, TCSANOW) == 0) {
        term_give(&t);
        term_resized();
    }
    errno = saved;
}

#ifdef SIGWINCH
static void on_resize(int sig) { (void)sig; term_resized(); }
#endif

int sys_term_size(int fd, int *cols, int *rows) {
#ifdef TIOCGWINSZ
    struct winsize w;
    if (ioctl(fd, TIOCGWINSZ, &w) != 0) return -1;
    *cols = w.ws_col;
    *rows = w.ws_row;
    return 0;
#else
    (void)fd; (void)cols; (void)rows;
    errno = ENOSYS;
    return -1;
#endif
}

int64_t sys_term_resizes(void) {
#ifdef SIGWINCH
    pthread_mutex_lock(&term_lock);
    int r = term_resize_channel();
    if (r == 0 && !term_resize_counting) {
        struct sigaction sa;
        memset(&sa, 0, sizeof sa);
        sa.sa_handler = on_resize;
        sigemptyset(&sa.sa_mask);
        sa.sa_flags = SA_RESTART;   /* the pipe also wakes a later poll */
        r = sigaction(SIGWINCH, &sa, NULL);
        if (r == 0) term_resize_counting = 1;
    }
    pthread_mutex_unlock(&term_lock);
    return r == 0 ? (int64_t)term_resizes() : -1;
#else
    errno = ENOSYS;
    return -1;
#endif
}

int sys_term_enter(int in, int out, const char *undo, int64_t n, int quiet, int drained) {
    if (!isatty(in)) { errno = ENOTTY; return -1; }
    if (n < 0 || (size_t)n > sizeof terminal.undo) { errno = EINVAL; return -1; }
    pthread_mutex_lock(&term_lock);
    Terminal t = term_take();   /* not put back by a signal while it changes */
    int was = t.fd;
    if (was != in) {
        term_put_back(&t, drained ? TERM_AT_ONCE : TERM_WAITS);   /* (another terminal) */
        t.fd = -1;
        if (tcgetattr(in, &t.before) != 0) { int e = errno; pthread_mutex_unlock(&term_lock); errno = e; return -1; }
    }
    if (!term_exits) { term_exits = 1; atexit(term_restore); }
    if (!term_handlers) {
        /* only where the signal would end or stop the process as it is */
        for (size_t i = 0; i < sizeof term_ending / sizeof term_ending[0]; i++) {
            struct sigaction old;
            if (sigaction(term_ending[i], NULL, &old) == 0 && old.sa_handler == SIG_DFL) term_catch(term_ending[i]);
        }
        struct sigaction old;
        if (sigaction(SIGTSTP, NULL, &old) == 0 && old.sa_handler == SIG_DFL) term_catch(SIGTSTP);
        term_handlers = 1;
    }
    memcpy(t.undo, undo, (size_t)n);
    t.undo_n = (size_t)n;
    t.out = out;
    t.quiet = quiet;
    /* a signal finds what to put back from before there is anything to */
    t.fd = in;
    term_give(&t);
    int r = term_raw(in, t.before, quiet, drained ? TCSANOW : TCSADRAIN);
    int e = errno;
    if (r != 0 && was != in) term_take();
    pthread_mutex_unlock(&term_lock);
    errno = e;
    return r == 0 ? 0 : -1;
}

/* (Whoever puts it back meanwhile, a signal, writes the same bytes again,
   which take back what was taken back) */
int sys_term_leaving(int *in, int *out, char undo[TERM_UNDO], int64_t *n) {
    sigset_t before;
    signals_hold(&before);
    Terminal t = terminal;
    signals_let_go(&before);
    if (t.fd < 0) return 0;
    *in = t.fd;
    *out = t.out;
    *n = (int64_t)t.undo_n;
    memcpy(undo, t.undo, t.undo_n);
    return 1;
}
int sys_term_undo(int in, int out, const char *undo, int64_t n, const volatile int *cut) {
    while (n > 0 && out >= 0) {
        ssize_t k = write(out, undo, (size_t)n);
        if (k < 0 && errno == EINTR && !interrupted(cut)) continue;
        if (k < 0 && errno == EINTR) return -1;
        if (k < 0) break;   /* (as sys_term_leave has it) */
        undo += k;
        n -= (int64_t)k;
    }
    return (int)sys_tcop(0, in, 0, cut);
}
int sys_term_leave(int how) {
    pthread_mutex_lock(&term_lock);
    Terminal t = term_take();
    term_put_back(&t, how);
    pthread_mutex_unlock(&term_lock);
    return t.fd < 0 || isatty(t.fd) ? 0 : -1;
}

int sys_term_resize_fd(void) {
    pthread_mutex_lock(&term_lock);
    int r = term_resize_counting ? term_resize_reader : -1;
    pthread_mutex_unlock(&term_lock);
    return r;
}
int64_t sys_term_read(int in, char *buf, int64_t n, int64_t ms, const volatile int *interrupt) {
    if (!isatty(in)) { errno = ENOTTY; return -1; }
    /* Also covers a child's signal before it made a pipe of its own, and
       a stop/continue before resize counting was requested. */
    pthread_mutex_lock(&term_lock);
    int bad = term_resize_counting && term_resize_channel() != 0, e = errno;
    int resized = !bad && term_resizes() != term_resize_read_count, reader = term_resize_reader;
    if (resized) term_resize_drain();
    pthread_mutex_unlock(&term_lock);
    if (bad) { errno = e; return -1; }
    if (resized) return ms == 0 ? TERM_RESIZED : 0;
    struct pollfd q[2] = {{in, POLLIN, 0}, {reader, POLLIN, 0}};
    int r = poll_on(q, 2, ms > INT_MAX ? INT_MAX : ms, interrupt);
    if (r < 0 && errno != EINTR) return -1;
    if (r == 0) return 0;
    if (r < 0 || (q[1].revents & POLLIN)) {
        pthread_mutex_lock(&term_lock);
        term_resize_drain();
        pthread_mutex_unlock(&term_lock);
        return ms == 0 && r > 0 ? TERM_RESIZED : 0;
    }
    ssize_t k = read(in, buf, (size_t)n);
    if (k < 0) return errno == EINTR || errno == EAGAIN ? 0 : -1;
    if (k == 0) { errno = 0; return -2; }
    return (int64_t)k;
}

/* ---------------------------------------------------------- the heap's memory */
#ifndef MAP_NORESERVE
#define MAP_NORESERVE 0
#endif
static void *map_rw(void *at, size_t size) {
    void *p = mmap(at, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    return p == MAP_FAILED ? NULL : p;
}
void *sys_mem_reserve(size_t size, size_t align, void *hint) {
    char *p = map_rw(hint, size);
    if (p && ((uintptr_t)p & (align - 1)) == 0) return p;
    if (p) munmap(p, size);
    /* the sure way: room for the alignment, and the ends that are left over given back */
    if (size + align < size || !(p = map_rw(NULL, size + align))) return NULL;
    char *at = (char *)(((uintptr_t)p + align - 1) & ~(uintptr_t)(align - 1));
    if (at > p) munmap(p, (size_t)(at - p));
    if (at + size < p + size + align) munmap(at + size, (size_t)(p + size + align - (at + size)));
    return at;
}
void sys_mem_release(void *p, size_t size) { munmap(p, size); }
/* no access until it is committed, so that a system that counts what it has
   promised (vm.overcommit_memory 2) counts the committed part alone */
static void *map_none(void *at, size_t size, int fixed) {
    void *p = mmap(at, size, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | (fixed ? MAP_FIXED : 0), -1, 0);
    return p == MAP_FAILED ? NULL : p;
}
void *sys_range_reserve(size_t size, size_t align) {
    char *p = size + align < size ? NULL : map_none(NULL, size + align, 0);
    if (!p) return NULL;
    char *at = (char *)(((uintptr_t)p + align - 1) & ~(uintptr_t)(align - 1));
    if (at > p) munmap(p, (size_t)(at - p));
    if (at + size < p + size + align) munmap(at + size, (size_t)(p + size + align - (at + size)));
    return at;
}
int sys_range_commit(void *p, size_t size) { return mprotect(p, size, PROT_READ | PROT_WRITE) == 0; }
/* Fresh pages in place of the part. A process that has as many mappings as
   the system lets it have is refused them, and chunks given back in
   alternation make two of each: Linux then drops the pages where they are,
   which splits no mapping and leaves zeros too. (What MADV_DONTNEED leaves on
   another system is its own.) */
int sys_range_decommit(void *p, size_t size) {
    if (map_none(p, size, 1)) return 1;
#ifdef __linux__
    return madvise(p, size, MADV_DONTNEED) == 0;
#else
    return 0;
#endif
}
void sys_range_release(void *p, size_t size) { munmap(p, size); }
void sys_mem_huge(void *p, size_t size) {
#ifdef MADV_HUGEPAGE
    (void)madvise(p, size, MADV_HUGEPAGE);
#else
    (void)p; (void)size;
#endif
}

/* Dynamic loading is optional with the generic FFI. */
#ifndef RUNE_FFI
#define RUNE_FFI 0
#endif
#if RUNE_FFI
#include <dlfcn.h>
/* What a failed call says is the thread's, dlerror's, until sys_library_error
   asks for it: so each call clears what an earlier one left. One that
   succeeds puts errno back, which may be what the program looks up a name to
   read: C's own is a symbol like another. */
static int library_begin(void) { int before = errno; dlerror(); errno = 0; return before; }
static void library_failure(void) { if (!errno) errno = ENOENT; }
static char *library_name(const char *name, size_t n) {
    if (n == SIZE_MAX || memchr(name, 0, n)) { errno = EINVAL; return NULL; }
    char *out = malloc(n + 1);
    if (!out) { errno = ENOMEM; return NULL; }
    memcpy(out, name, n); out[n] = 0;
    return out;
}
void *sys_library_open(const char *path, size_t n) {
    int before = library_begin();
    char *name = library_name(path, n);
    if (!name) return NULL;
    void *library = dlopen(name, RTLD_NOW | RTLD_LOCAL);
    if (!library) library_failure();
    int saved = library ? before : errno; free(name); errno = saved;
    return library;
}
void *sys_library_program(void) {
    int before = library_begin();
    void *program = dlopen(NULL, RTLD_NOW | RTLD_LOCAL);
    if (program) errno = before; else library_failure();
    return program;
}
void *sys_library_symbol(void *library, const char *symbol, size_t n) {
    int before = library_begin();
    char *name = library_name(symbol, n);
    if (!name) return NULL;
    void *address = dlsym(library, name);
    if (!address) library_failure();
    int saved = address ? before : errno; free(name); errno = saved;
    return address;
}
int sys_library_close(void *library) {
    int before = library_begin();
    if (dlclose(library) == 0) { errno = before; return 0; }
    library_failure(); return -1;
}
void sys_library_error(int *number, uint32_t *native, char *message, size_t capacity) {
    *number = errno; *native = 0;
    const char *said = dlerror();
    if (capacity) snprintf(message, capacity, "%s", said ? said : "dynamic library operation failed");
}
#else
void *sys_library_open(const char *p,size_t n) { (void)p;(void)n;errno=ENOSYS;return NULL; }
void *sys_library_program(void) { errno=ENOSYS;return NULL; }
void *sys_library_symbol(void *l,const char *p,size_t n) { (void)l;(void)p;(void)n;errno=ENOSYS;return NULL; }
int sys_library_close(void *l) { (void)l;errno=ENOSYS;return -1; }
void sys_library_error(int *e,uint32_t *n,char *p,size_t c) { *e=ENOSYS;*n=0;if(c)p[0]=0; }
#endif
void sys_foreign_capture(int *number, uint32_t *native) { *number = errno; *native = 0; }

/* ---------------------------------------------------------- shared memory regions */
#define MAX_SHM_REGIONS 4096

typedef struct {
    int used;
    int writable;
    char *map_base;
    size_t map_len;
    char *base;
    int64_t length;
} ShmRegion;
struct SysShm { ShmRegion at[MAX_SHM_REGIONS]; };

static ShmRegion *shm_slot(SysShm *shm, int token) {
    if (!shm || token < 0 || token >= MAX_SHM_REGIONS || !shm->at[token].used) {
        errno = EBADF;
        return NULL;
    }
    return &shm->at[token];
}

static int shm_bounds_ok(const ShmRegion *r, int64_t offset, int64_t length) {
    return offset >= 0 && length >= 0 && offset <= r->length && length <= r->length - offset;
}

int sys_shm_map(SysShm **shm, int fd, int64_t offset, int64_t length, int writable) {
    if (fd < 0 || offset < 0 || length <= 0) { errno = EINVAL; return -1; }
    if (offset > INT64_MAX - length) { errno = EOVERFLOW; return -1; }
    struct stat s;
    if (fstat(fd, &s) != 0) return -1;
    if (S_ISREG(s.st_mode) && offset + length > (int64_t)s.st_size) { errno = EINVAL; return -1; }
    long pg = sysconf(_SC_PAGESIZE);
    size_t page_size = pg > 0 ? (size_t)pg : 4096;
    int64_t delta = offset % (int64_t)page_size;
    int64_t aligned_off = offset - delta;
    if ((uint64_t)length > (uint64_t)SIZE_MAX || (uint64_t)delta > (uint64_t)SIZE_MAX - (uint64_t)length) {
        errno = ENOMEM;
        return -1;
    }
    size_t map_len = (size_t)((uint64_t)length + (uint64_t)delta);
    if (!*shm && !(*shm = calloc(1, sizeof **shm))) { errno = ENOMEM; return -1; }
    int token = 0;
    while (token < MAX_SHM_REGIONS && (*shm)->at[token].used) token++;
    if (token == MAX_SHM_REGIONS) { errno = EMFILE; return -1; }
    void *p = mmap(NULL, map_len, PROT_READ | (writable ? PROT_WRITE : 0), MAP_SHARED, fd, (off_t)aligned_off);
    if (p == MAP_FAILED) return -1;
    ShmRegion *r = &(*shm)->at[token];
    r->used = 1;
    r->writable = writable ? 1 : 0;
    r->map_base = (char *)p;
    r->map_len = map_len;
    r->base = (char *)p + delta;
    r->length = length;
    return token;
}

int sys_shm_unmap(SysShm *shm, int token) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    char *mb = r->map_base;
    size_t ml = r->map_len;
    memset(r, 0, sizeof *r);
    return munmap(mb, ml) == 0 ? 0 : -1;
}

int64_t sys_shm_read(SysShm *shm, int token, int64_t offset, char *buf, int64_t length) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    if (!shm_bounds_ok(r, offset, length)) { errno = EINVAL; return -1; }
    if (length > 0) memcpy(buf, r->base + offset, (size_t)length);
    return length;
}

int sys_shm_write(SysShm *shm, int token, int64_t offset, const char *buf, int64_t length) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    if (!r->writable) { errno = EACCES; return -1; }
    if (!shm_bounds_ok(r, offset, length)) { errno = EINVAL; return -1; }
    if (length > 0) memcpy(r->base + offset, buf, (size_t)length);
    return 0;
}

int sys_shm_load32(SysShm *shm, int token, int64_t offset, uint32_t *out) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    if (offset < 0 || (offset & 3) != 0 || 4 > r->length || offset > r->length - 4 ||
        ((uintptr_t)(r->base + offset) & 3) != 0) {
        errno = EINVAL;
        return -1;
    }
    *out = __atomic_load_n((const uint32_t *)(const void *)(r->base + offset), __ATOMIC_ACQUIRE);
    return 0;
}

int sys_shm_store32(SysShm *shm, int token, int64_t offset, uint32_t val) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    if (!r->writable) { errno = EACCES; return -1; }
    if (offset < 0 || (offset & 3) != 0 || 4 > r->length || offset > r->length - 4 ||
        ((uintptr_t)(r->base + offset) & 3) != 0) {
        errno = EINVAL;
        return -1;
    }
    __atomic_store_n((uint32_t *)(void *)(r->base + offset), val, __ATOMIC_RELEASE);
    return 0;
}

void sys_shm_fence(void) {
    __atomic_thread_fence(__ATOMIC_SEQ_CST);
}

void sys_shm_free(SysShm **shm) {
    if (!*shm) return;
    for (int i = 0; i < MAX_SHM_REGIONS; i++)
        if ((*shm)->at[i].used) munmap((*shm)->at[i].map_base, (*shm)->at[i].map_len);
    free(*shm);
    *shm = NULL;
}
