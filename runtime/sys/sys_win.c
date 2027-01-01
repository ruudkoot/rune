/* The system layer for Windows (`make windows`, built with mingw-w64). It is
   not part of any other build: `make check` never compiles this file, and
   nothing else in the tree depends on it.

   What Windows has, this gives: the clock, the calendar, files and
   directories with their links, descriptors, the environment, running a
   command, the named constants and errors of POSIX (numbered as Linux
   numbers them where this layer decodes them itself, as Winsock does where
   they go to Winsock), the sockets, which are Winsock's, the user and groups
   of the process, and the console as a terminal. Paths use native Windows
   drive and UNC syntax. What it does not
   do fails with ENOSYS, as in `make vm SYS=none`, and the library turns that
   into OS.SysErr; docs/basis-compat.md and the WINDOWS lines of
   tests/basis/deviations.txt say which calls those are and which checks of
   the suite fail, and docs/building.md (Windows) how this is built and
   tested. */
#include "sys.h"
#include "topology.h"

#include <errno.h>
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <limits.h>
#include <time.h>
#include <fcntl.h>
#include <io.h>
#include <direct.h>
#include <sys/stat.h>
#include <sys/utime.h>
/* Winsock before windows.h, which would bring in its first version */
#include <winsock2.h>
#include <ws2tcpip.h>
#include <afunix.h>
#include <mstcpip.h>
#include <mswsock.h>
#include <iphlpapi.h>
#include <icmpapi.h>
#include <tlhelp32.h>
#ifndef SIO_UDP_CONNRESET
#define SIO_UDP_CONNRESET _WSAIOW(IOC_VENDOR, 12)
#endif
#include <windows.h>
#include "sys_win.h"
#include <shellapi.h>
#include <psapi.h>
#include <ddeml.h>
#include <wchar.h>

/* What the layer keeps is the process's (docs/runtime.md, The process's state). What is
   set before main and read after is behind no lock (the arguments, the
   console's modes); a word on its own is an atomic; the rest is behind one
   of these, and none is held across a call that waits, but the starting of
   a fork's child:
   - table_lock: the tables of the numbers this layer gives out (table.h),
     the children, the locks of files and the alarm;
   - interrupt_lock: who catches the user's interrupt;
   - term_lock: a line editor's terminal. */
static SRWLOCK table_lock = SRWLOCK_INIT;
static SRWLOCK interrupt_lock = SRWLOCK_INIT;
static SRWLOCK term_lock = SRWLOCK_INIT;
#define TABLE_HOLD() AcquireSRWLockExclusive(&table_lock)
#define TABLE_LET_GO() ReleaseSRWLockExclusive(&table_lock)
#include "sys/table.h"

/* WTF-8 is UTF-8 with isolated surrogate code points. A pair is encoded as
   one scalar, never as two surrogate sequences (canonical WTF-8). These
   length-aware conversions also serve registry strings with embedded NULs.
   No replacement, best-fit mapping, locale or Unicode normalization occurs. */
static void *text_alloc(size_t n) {
    void *p = malloc(n ? n : 1);
    if (!p) { errno = ENOMEM; SetLastError(ERROR_NOT_ENOUGH_MEMORY); }
    return p;
}
static WCHAR *text16(const char *s, size_t n, size_t *length) {
    if (n > SIZE_MAX / sizeof(WCHAR) - 1) {
        errno = ENOMEM; SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL;
    }
    WCHAR *out = text_alloc((n + 1) * sizeof *out);
    if (!out) return NULL;
    size_t at = 0, used = 0;
    int high = 0;
    while (at < n) {
        unsigned char a = (unsigned char)s[at++];
        uint32_t c;
        unsigned more;
        if (a < 0x80) { c = a; more = 0; }
        else if (a >= 0xc2 && a <= 0xdf) { c = a & 31; more = 1; }
        else if (a >= 0xe0 && a <= 0xef) { c = a & 15; more = 2; }
        else if (a >= 0xf0 && a <= 0xf4) { c = a & 7; more = 3; }
        else goto invalid;
        if (more > n - at) goto invalid;
        for (unsigned i = 0; i < more; i++) {
            unsigned char b = (unsigned char)s[at++];
            if ((b & 0xc0) != 0x80) goto invalid;
            c = (c << 6) | (b & 63);
        }
        if ((more == 1 && c < 0x80) || (more == 2 && c < 0x800) ||
            (more == 3 && c < 0x10000) || c > 0x10ffff) goto invalid;
        if (high && c >= 0xdc00 && c <= 0xdfff) goto invalid;
        high = c >= 0xd800 && c <= 0xdbff;
        if (c >= 0x10000) {
            c -= 0x10000;
            out[used++] = (WCHAR)(0xd800 + (c >> 10));
            out[used++] = (WCHAR)(0xdc00 + (c & 1023));
        } else out[used++] = (WCHAR)c;
    }
    out[used] = 0;
    if (length) *length = used;
    return out;
invalid:
    free(out); errno = EILSEQ; SetLastError(ERROR_NO_UNICODE_TRANSLATION); return NULL;
}
static char *text8(const WCHAR *s, size_t n, size_t *length) {
    if (n > (SIZE_MAX - 1) / 3) {
        errno = ENOMEM; SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL;
    }
    char *out = text_alloc(n * 3 + 1);
    if (!out) return NULL;
    size_t used = 0;
    for (size_t i = 0; i < n; i++) {
        uint32_t c = s[i];
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < n && s[i + 1] >= 0xdc00 && s[i + 1] <= 0xdfff)
            c = 0x10000 + ((c - 0xd800) << 10) + (s[++i] - 0xdc00);
        if (c < 0x80) out[used++] = (char)c;
        else if (c < 0x800) {
            out[used++] = (char)(0xc0 | (c >> 6)); out[used++] = (char)(0x80 | (c & 63));
        } else if (c < 0x10000) {
            out[used++] = (char)(0xe0 | (c >> 12)); out[used++] = (char)(0x80 | ((c >> 6) & 63));
            out[used++] = (char)(0x80 | (c & 63));
        } else {
            out[used++] = (char)(0xf0 | (c >> 18)); out[used++] = (char)(0x80 | ((c >> 12) & 63));
            out[used++] = (char)(0x80 | ((c >> 6) & 63)); out[used++] = (char)(0x80 | (c & 63));
        }
    }
    out[used] = 0;
    if (length) *length = used;
    return out;
}
/* a string for the caller to free; NULL with ENOMEM */
static char *text(const char *s) {
    size_t n = strlen(s) + 1;
    char *r = text_alloc(n);
    return r ? memcpy(r, s, n) : NULL;
}
static char **wide_args;
static void free_args(void) {
    if (wide_args) {
        for (char **p = wide_args; *p; p++) free(*p);
        free(wide_args);
    }
}
int sys_init_args(int *argc, char ***argv) {
    int count;
    WCHAR **args = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!args) { errno = ENOMEM; return -1; }
    wide_args = calloc((size_t)count + 1, sizeof *wide_args);
    if (!wide_args) { LocalFree(args); errno = ENOMEM; return -1; }
    for (int i = 0; i < count; i++) {
        wide_args[i] = text8(args[i], wcslen(args[i]), NULL);
        if (!wide_args[i]) { LocalFree(args); free_args(); wide_args = NULL; return -1; }
    }
    LocalFree(args);
    atexit(free_args);
    *argc = count; *argv = wide_args;
    return 0;
}
/* Rune's strings are bytes, and a program that writes "\n" means one byte:
   the C runtime of Windows would turn it into two on a stream opened in text
   mode, so every standard stream is put in binary mode before main runs. The
   files the library opens are opened binary already (sys_openf). */
__attribute__((constructor))
static void rune_binary_streams(void) {
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
    _setmode(_fileno(stderr), _O_BINARY);
}

/* At the VM's start a console that is the standard output or error is made
   to interpret VT sequences and to take UTF-8, as a terminal of Unix does,
   and is put back at exit (docs/plans/repl.md, D4), so that the colours of
   the compiler's diagnostics and any program's UTF-8 show as they do
   elsewhere. A console that refuses (before Windows 10 1511, or the legacy
   console) is a terminal without escapes: TERM=dumb is set for the process
   where TERM was not set, which turns colour off (docs/diagnostics.md). */
static HANDLE vt_handles[2];
static DWORD vt_modes[2];
static UINT vt_code_page;
static int vt_code_page_set;
static void vt_restore(void) {
    for (int i = 0; i < 2; i++)
        if (vt_handles[i]) SetConsoleMode(vt_handles[i], vt_modes[i]);
    if (vt_code_page_set) SetConsoleOutputCP(vt_code_page);
}
__attribute__((constructor))
static void rune_console_vt(void) {
    HANDLE hs[2] = {GetStdHandle(STD_OUTPUT_HANDLE), GetStdHandle(STD_ERROR_HANDLE)};
    int any = 0, refused = 0;
    for (int i = 0; i < 2; i++) {
        DWORD mode;
        if (hs[i] == NULL || hs[i] == INVALID_HANDLE_VALUE || !GetConsoleMode(hs[i], &mode)) continue;
        any = 1;
        if (mode & ENABLE_VIRTUAL_TERMINAL_PROCESSING) continue;
        if (SetConsoleMode(hs[i], mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING)) {
            vt_handles[i] = hs[i];
            vt_modes[i] = mode;
        } else refused = 1;
    }
    if (!any) return;
    UINT cp = GetConsoleOutputCP();
    if (cp != CP_UTF8 && SetConsoleOutputCP(CP_UTF8)) {
        vt_code_page = cp;
        vt_code_page_set = 1;
    }
    if (refused) {
        char *term = sys_getenv("TERM");
        if (!term) SetEnvironmentVariableW(L"TERM", L"dumb");
        free(term);
    }
    atexit(vt_restore);
}

static int fail(void) { errno = ENOSYS; return -1; }
int sys_errno(void) { return errno; }
void sys_set_errno(int e) { errno = e; }
/* The errors of POSIX, as mingw numbers them: msvcrt's own below 100, the
   rest (the sockets' among them) from 100 as the later runtime of Microsoft
   has them. Three that mingw does not name get numbers of their own. The
   texts are glibc's, so that OS.errorMsg says the same as on Linux: msvcrt
   has none from 100 on. */
#ifndef EDQUOT
#define EDQUOT 150
#endif
#ifndef EMULTIHOP
#define EMULTIHOP 151
#endif
#ifndef ESTALE
#define ESTALE 152
#endif
static const struct { const char *name; int number; const char *text; } errors[] = {
#define E(n, t) { #n, n, t },
    E(E2BIG, "Argument list too long") E(EACCES, "Permission denied")
    E(EADDRINUSE, "Address already in use") E(EADDRNOTAVAIL, "Cannot assign requested address")
    E(EAFNOSUPPORT, "Address family not supported by protocol")
    E(EAGAIN, "Resource temporarily unavailable") E(EWOULDBLOCK, "Resource temporarily unavailable")
    E(EALREADY, "Operation already in progress") E(EBADF, "Bad file descriptor")
    E(EBADMSG, "Bad message") E(EBUSY, "Device or resource busy") E(ECANCELED, "Operation canceled")
    E(ECHILD, "No child processes") E(ECONNABORTED, "Software caused connection abort")
    E(ECONNREFUSED, "Connection refused") E(ECONNRESET, "Connection reset by peer")
    E(EDEADLK, "Resource deadlock avoided") E(EDESTADDRREQ, "Destination address required")
    E(EDOM, "Numerical argument out of domain") E(EDQUOT, "Disk quota exceeded")
    E(EEXIST, "File exists") E(EFAULT, "Bad address") E(EFBIG, "File too large")
    E(EHOSTUNREACH, "No route to host") E(EIDRM, "Identifier removed")
    E(EILSEQ, "Invalid or incomplete multibyte or wide character")
    E(EINPROGRESS, "Operation now in progress") E(EINTR, "Interrupted system call")
    E(EINVAL, "Invalid argument") E(EIO, "Input/output error")
    E(EISCONN, "Transport endpoint is already connected") E(EISDIR, "Is a directory")
    E(ELOOP, "Too many levels of symbolic links") E(EMFILE, "Too many open files")
    E(EMLINK, "Too many links") E(EMSGSIZE, "Message too long") E(EMULTIHOP, "Multihop attempted")
    E(ENAMETOOLONG, "File name too long") E(ENETDOWN, "Network is down")
    E(ENETRESET, "Network dropped connection on reset") E(ENETUNREACH, "Network is unreachable")
    E(ENFILE, "Too many open files in system") E(ENOBUFS, "No buffer space available")
    E(ENODEV, "No such device") E(ENOENT, "No such file or directory")
    E(ENOEXEC, "Exec format error") E(ENOLCK, "No locks available")
    E(ENOLINK, "Link has been severed") E(ENOMEM, "Cannot allocate memory")
    E(ENOMSG, "No message of desired type") E(ENOPROTOOPT, "Protocol not available")
    E(ENOSPC, "No space left on device") E(ENOSYS, "Function not implemented")
    E(ENOTCONN, "Transport endpoint is not connected") E(ENOTDIR, "Not a directory")
    E(ENOTEMPTY, "Directory not empty") E(ENOTSOCK, "Socket operation on non-socket")
    E(ENOTSUP, "Operation not supported") E(ENOTTY, "Inappropriate ioctl for device")
    E(ENXIO, "No such device or address") E(EOVERFLOW, "Value too large for defined data type")
    E(EPERM, "Operation not permitted") E(EPIPE, "Broken pipe") E(EPROTO, "Protocol error")
    E(EPROTONOSUPPORT, "Protocol not supported") E(EPROTOTYPE, "Protocol wrong type for socket")
    E(ERANGE, "Numerical result out of range") E(EROFS, "Read-only file system")
    E(ESPIPE, "Illegal seek") E(ESRCH, "No such process") E(ESTALE, "Stale file handle")
    E(ETIMEDOUT, "Connection timed out") E(ETXTBSY, "Text file busy")
    E(EXDEV, "Invalid cross-device link")
#undef E
};
#define N_ERRORS (sizeof errors / sizeof errors[0])

void sys_error_msg(int e, char *out, size_t n) {
    const char *said = NULL;
    for (size_t i = 0; i < N_ERRORS && !said; i++) if (errors[i].number == e) said = errors[i].text;
    /* msvcrt's strerror answers in a buffer of the thread's */
    snprintf(out, n, "%s", said ? said : strerror(e));
}
const char *sys_error_name(int e) {
    for (size_t i = 0; i < N_ERRORS; i++) if (errors[i].number == e) return errors[i].name;
    return "";
}
int sys_error_of_name(const char *name) {
    for (size_t i = 0; i < N_ERRORS; i++) if (strcmp(errors[i].name, name) == 0) return errors[i].number;
    return -1;
}

/* ---------------------------------------------------------------- sockets */
/* A socket of Winsock is a SOCKET, not a descriptor of the C runtime, while
   the library holds every descriptor as an int (lib/basis/socket.sml). So a
   socket gets a number of its own, SOCKET_BASE and its slot in this table,
   which no descriptor of the C runtime reaches, and every call that takes a
   descriptor looks here first. Winsock cannot say whether a socket blocks,
   so the table remembers it; close-on-exec is kept here too, for M7, and
   SO_REUSEADDR (sys_setsockopt). So are how the socket was made and the
   options set on it, for sys_connect to make it again. */
#define SOCKET_BASE 0x40000000
#define SOCK_OPTIONS 16
typedef struct { int level, name, value; } SockOption;
typedef struct {
    SOCKET s;
    int nonblocking, cloexec, reuseaddr;
    int domain, type, protocol, bound, noptions;
    int pair;                  /* made by sys_socketpair: its addresses are unnamed */
    int connected;             /* a datagram socket given a peer by sys_connect */
    unsigned given;            /* sys_win_given */
    SockOption options[SOCK_OPTIONS];
} Sock;
static Table socks;
/* how many numbers the layer has given out, sockets' and descriptors' */
static unsigned numbers_given;
static unsigned next_given(void) { return __atomic_add_fetch(&numbers_given, 1, __ATOMIC_RELAXED); }

static Sock *sock_of(int fd) { return fd < SOCKET_BASE ? NULL : table_look(&socks, fd - SOCKET_BASE, 0); }
/* the lowest free number, as POSIX gives descriptors */
static int new_sock(SOCKET s) {
    Sock *made = calloc(1, sizeof *made);
    int i = -1;
    if (made) {
        made->s = s;
        made->given = next_given();
        made->domain = made->type = made->protocol = -1;
        i = table_put(&socks, -1, made);
    }
    if (i < 0) { free(made); closesocket(s); errno = ENOMEM; return -1; }
    return SOCKET_BASE + i;
}

/* Winsock is started the first time something of it is used: runtime/sys/sys.h has
   no call for starting. */
static int winsock(void) {
    /* two threads that come first both start it, which Winsock counts */
    static int started = 0;
    if (!__atomic_load_n(&started, __ATOMIC_ACQUIRE)) {
        WSADATA data;
        if (WSAStartup(MAKEWORD(2, 2), &data) != 0) { errno = ENOSYS; return -1; }
        __atomic_store_n(&started, 1, __ATOMIC_RELEASE);
    }
    return 0;
}

/* The error of the last call of Winsock, as the errno of POSIX. */
static int errno_of_wsa(int e) {
    switch (e) {
    case WSAEINTR: return EINTR;              case WSAEBADF: return EBADF;
    case WSAEACCES: return EACCES;            case WSAEFAULT: return EFAULT;
    case WSAEINVAL: return EINVAL;            case WSAEMFILE: return EMFILE;
    case WSAEWOULDBLOCK: return EWOULDBLOCK;  case WSAEINPROGRESS: return EINPROGRESS;
    case WSAEALREADY: return EALREADY;        case WSAENOTSOCK: return ENOTSOCK;
    case WSAEDESTADDRREQ: return EDESTADDRREQ; case WSAEMSGSIZE: return EMSGSIZE;
    case WSAEPROTOTYPE: return EPROTOTYPE;    case WSAENOPROTOOPT: return ENOPROTOOPT;
    case WSAEPROTONOSUPPORT: return EPROTONOSUPPORT;
    case WSAESOCKTNOSUPPORT: return EPROTONOSUPPORT;
    case WSAEOPNOTSUPP: return ENOTSUP;       case WSAEPFNOSUPPORT: return EAFNOSUPPORT;
    case WSAEAFNOSUPPORT: return EAFNOSUPPORT; case WSAEADDRINUSE: return EADDRINUSE;
    case WSAEADDRNOTAVAIL: return EADDRNOTAVAIL; case WSAENETDOWN: return ENETDOWN;
    case WSAENETUNREACH: return ENETUNREACH;  case WSAENETRESET: return ENETRESET;
    case WSAECONNABORTED: return ECONNABORTED; case WSAECONNRESET: return ECONNRESET;
    case WSAENOBUFS: return ENOBUFS;          case WSAEISCONN: return EISCONN;
    case WSAENOTCONN: return ENOTCONN;        case WSAESHUTDOWN: return EPIPE;
    case WSAETIMEDOUT: return ETIMEDOUT;      case WSAECONNREFUSED: return ECONNREFUSED;
    case WSAELOOP: return ELOOP;              case WSAENAMETOOLONG: return ENAMETOOLONG;
    case WSAEHOSTDOWN: return EHOSTUNREACH;   case WSAEHOSTUNREACH: return EHOSTUNREACH;
    case WSAENOTEMPTY: return ENOTEMPTY;      case WSANOTINITIALISED: return ENOSYS;
    default: return EIO;
    }
}
static int wsa_failed(void) { errno = errno_of_wsa(WSAGetLastError()); return -1; }
/* the socket of fd, or ENOTSOCK */
#define SOCK_OR_FAIL(s, fd) Sock *s = sock_of(fd); if (!s) { errno = ENOTSOCK; return -1; }

int64_t sys_time_now(void) {
    FILETIME ft;
    GetSystemTimeAsFileTime(&ft);
    /* 100-nanosecond ticks since 1601; 11644473600 seconds to 1970 */
    uint64_t ticks = ((uint64_t)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
    return (int64_t)(ticks / 10) - 11644473600LL * 1000000;
}
static int64_t of_filetime(FILETIME ft) {
    uint64_t ticks = ((uint64_t)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
    return (int64_t)(ticks / 10);
}
int64_t sys_time_user(void) {
    FILETIME creation, exited, kernel, user;
    if (!GetProcessTimes(GetCurrentProcess(), &creation, &exited, &kernel, &user))
        return (int64_t)clock() * 1000000 / CLOCKS_PER_SEC;
    return of_filetime(user);
}
int64_t sys_time_sys(void) {
    FILETIME creation, exited, kernel, user;
    if (!GetProcessTimes(GetCurrentProcess(), &creation, &exited, &kernel, &user)) return 0;
    return of_filetime(kernel);
}
void sys_time_sleep(int64_t microseconds) {
    /* (a wait's milliseconds fit a DWORD, whose largest is for ever) */
    for (int64_t ms = microseconds <= 0 ? 0 : (microseconds - 1) / 1000 + 1; ms > 0; ms -= 1000000000)
        Sleep(ms > 1000000000 ? 1000000000 : (DWORD)ms);
}
int64_t sys_clock_ns(void) {
    LARGE_INTEGER now, freq;
    if (!QueryPerformanceFrequency(&freq) || freq.QuadPart <= 0 || !QueryPerformanceCounter(&now)) return 0;
    /* in two parts, so that nothing overflows for a fast counter */
    return now.QuadPart / freq.QuadPart * 1000000000 + now.QuadPart % freq.QuadPart * 1000000000 / freq.QuadPart;
}
int64_t sys_thread_time_ns(void) {
    FILETIME creation, exited, kernel, user;
    if (!GetThreadTimes(GetCurrentThread(), &creation, &exited, &kernel, &user)) return 0;
    return (of_filetime(kernel) + of_filetime(user)) * 1000;
}
void sys_mem_usage(uint64_t *resident, uint64_t *peak_resident, uint64_t *peak_virtual) {
    PROCESS_MEMORY_COUNTERS m;
    *resident = *peak_resident = *peak_virtual = 0;
    if (!GetProcessMemoryInfo(GetCurrentProcess(), &m, sizeof m)) return;
    *resident = m.WorkingSetSize;
    *peak_resident = m.PeakWorkingSetSize;
    *peak_virtual = m.PeakPagefileUsage;
}

/* The calendar goes through the functions of msvcrt that are 64 bits wide
   by name: time_t is 32 bits in the 32-bit msvcrt, and would end in 2038.
   Those know only the years 1970 to 3000. But msvcrt's rules for summer
   time are the same every year (TZ's, or those Windows has for its zone
   now), and the Gregorian calendar repeats itself every 400 years,
   weekdays included: so a time is moved by whole cycles into the years
   2370 to 2770, far from both ends, and its year moved back after. */
#define CYCLE_SECONDS 12622780800LL   /* 400 years: 146097 days */
#define CYCLE_BASE (1 * CYCLE_SECONDS) /* the start of 2370 */
static int64_t floor_div(int64_t a, int64_t b) { return a / b - (a % b != 0 && (a < 0) != (b < 0)); }
/* the number of cycles to add to a time to bring it into the window */
static int64_t cycles_for_time(int64_t seconds) {
    return -floor_div(seconds - CYCLE_BASE, CYCLE_SECONDS);
}
/* the number of cycles to add to a year (less 1900) to bring it there */
static int64_t cycles_for_year(int64_t tm_year) { return -floor_div(tm_year - 470, 400); }
static int to_parts(const struct tm *tm, int64_t cycles, int32_t parts[9]) {
    int64_t year = (int64_t)tm->tm_year - 400 * cycles;
    if (year > INT32_MAX || year < INT32_MIN) { errno = EOVERFLOW; return -1; }
    parts[0] = tm->tm_sec;  parts[1] = tm->tm_min;   parts[2] = tm->tm_hour;
    parts[3] = tm->tm_mday; parts[4] = tm->tm_mon;   parts[5] = (int32_t)year;
    parts[6] = tm->tm_wday; parts[7] = tm->tm_yday;  parts[8] = tm->tm_isdst;
    return 0;
}
int sys_date_parts(int64_t seconds, int local, int32_t parts[9]) {
    int64_t k = cycles_for_time(seconds);
    __time64_t t = (__time64_t)(seconds + k * CYCLE_SECONDS);
    struct tm tm;
    if ((local ? _localtime64_s(&tm, &t) : _gmtime64_s(&tm, &t)) != 0) return -1;
    return to_parts(&tm, k, parts);
}
int64_t sys_date_seconds(int32_t parts[9], int local) {
    struct tm tm;
    int64_t k = cycles_for_year(parts[5]);
    memset(&tm, 0, sizeof tm);
    tm.tm_sec = parts[0]; tm.tm_min = parts[1]; tm.tm_hour = parts[2];
    tm.tm_mday = parts[3]; tm.tm_mon = parts[4]; tm.tm_year = (int)(parts[5] + 400 * k);
    tm.tm_isdst = local ? parts[8] : 0;
    /* (in the window of the cycles -1 is no time) */
    __time64_t t = local ? _mktime64(&tm) : _mkgmtime64(&tm);
    if (t == (__time64_t)-1) return INT64_MIN;
    if (to_parts(&tm, k, parts) != 0) return INT64_MIN;
    return (int64_t)t - k * CYCLE_SECONDS;
}
int sys_date_offset(int64_t seconds, int32_t *offset) {
    __time64_t t = (__time64_t)(seconds + cycles_for_time(seconds) * CYCLE_SECONDS);
    struct tm local, utc;
    if (_localtime64_s(&local, &t) != 0 || _gmtime64_s(&utc, &t) != 0) return -1;
    local.tm_isdst = 0; utc.tm_isdst = 0;
    __time64_t a = _mktime64(&local), b = _mktime64(&utc);
    if (a == (__time64_t)-1 || b == (__time64_t)-1) return -1;
    *offset = (int32_t)(a - b);
    return 0;
}
int sys_date_format(const char *format, const int32_t parts[9], int local, char *out, size_t n) {
    (void)local;
    struct tm tm;
    memset(&tm, 0, sizeof tm);
    tm.tm_sec = parts[0];  tm.tm_min = parts[1];   tm.tm_hour = parts[2];
    tm.tm_mday = parts[3]; tm.tm_mon = parts[4];   tm.tm_year = parts[5];
    tm.tm_wday = parts[6]; tm.tm_yday = parts[7];  tm.tm_isdst = parts[8];
    size_t k = strftime(out, n, format, &tm);
    if (k == 0 && format[0] != 0) { out[0] = 0; return 0; }
    return (int)k;
}

int sys_system(const char *command);   /* with the processes, below */
char *sys_getenv(const char *name) {
    WCHAR *key = text16(name, strlen(name), NULL);
    if (!key) return NULL;
    SetLastError(ERROR_SUCCESS);
    DWORD cap = GetEnvironmentVariableW(key, NULL, 0);
    if (!cap) {
        DWORD error = GetLastError();
        free(key);
        if (error == ERROR_ENVVAR_NOT_FOUND) { errno = 0; return NULL; }
        if (error == ERROR_SUCCESS) { char *empty = text(""); if (empty) errno = 0; return empty; }
        errno = error == ERROR_NOT_ENOUGH_MEMORY ? ENOMEM : EINVAL;
        return NULL;
    }
    for (;;) {
        WCHAR *wide = text_alloc((size_t)cap * sizeof *wide);
        if (!wide) { free(key); return NULL; }
        SetLastError(ERROR_SUCCESS);
        DWORD n = GetEnvironmentVariableW(key, wide, cap), error = GetLastError();
        if (n >= cap) { free(wide); cap = n; continue; }
        if (!n && error != ERROR_SUCCESS) {
            free(key); free(wide);
            errno = error == ERROR_ENVVAR_NOT_FOUND ? 0 : EIO;
            return NULL;
        }
        char *bytes = text8(wide, n, NULL);
        free(key); free(wide);
        if (!bytes) return NULL;
        errno = 0;
        return bytes;
    }
}
/* both the process's, which its children have, and the C library's copy */
void sys_unsetenv(const char *name) {
    WCHAR *key = text16(name, strlen(name), NULL);
    if (!key) return;
    SetEnvironmentVariableW(key, NULL);
    _wputenv_s(key, L"");
    free(key);
}

/* ---------------------------------------------------------------- paths */
/* Paths returned to SML retain Windows drive/UNC syntax and separators.
   Device aliases used by portable clients remain accepted on input. */
static int is_drive(const char *p) {
    return ((p[0] >= 'A' && p[0] <= 'Z') || (p[0] >= 'a' && p[0] <= 'z')) && p[1] == ':';
}
static const char *native(const char *path) {
    if (path && strcmp(path, "/dev/null") == 0) return "NUL";
    if (path && strcmp(path, "/dev/tty") == 0) return "CON";
    return path;
}

/* Only filesystem paths gain an extended prefix. Relative link targets,
   command lines, registry names and other text use text16 directly. Short
   paths retain Windows' DOS-device and trailing-dot/space interpretation. */
static int errno_of_win(DWORD e);
static WCHAR *full_path16(const WCHAR *path) {
    DWORD cap = GetFullPathNameW(path, 0, NULL, NULL);
    if (!cap) { errno = errno_of_win(GetLastError()); return NULL; }
    for (;;) {
        WCHAR *out = text_alloc((size_t)cap * sizeof *out);
        if (!out) return NULL;
        DWORD n = GetFullPathNameW(path, cap, out, NULL);
        if (!n) { DWORD e = GetLastError(); free(out); errno = errno_of_win(e); SetLastError(e); return NULL; }
        if (n < cap) return out;
        free(out); cap = n;
    }
}
static WCHAR *path16(const char *path) {
    path = native(path);
    size_t n;
    WCHAR *w = text16(path, strlen(path), &n);
    if (!w) return NULL;
    if (_wcsicmp(w, L"NUL") == 0 || _wcsicmp(w, L"CON") == 0) return w;
    for (size_t i = 0; i < n; i++) if (w[i] == L'/') w[i] = L'\\';
    if (n >= 4 && w[0] == L'\\' && w[1] == L'\\' &&
        (w[2] == L'?' || w[2] == L'.') && w[3] == L'\\') return w;
    WCHAR *full = full_path16(w);
    if (!full) { free(w); return NULL; }
    n = wcslen(full);
    if (n < MAX_PATH - 12) { free(full); return w; }
    free(w);
    int unc = full[0] == L'\\' && full[1] == L'\\';
    size_t extra = unc ? 6 : 4;
    if (n + extra >= 32767) {
        free(full); errno = ENAMETOOLONG; SetLastError(ERROR_FILENAME_EXCED_RANGE); return NULL;
    }
    w = text_alloc((n + extra + 1) * sizeof *w);
    if (!w) { free(full); return NULL; }
    wcscpy(w, unc ? L"\\\\?\\UNC\\" : L"\\\\?\\");
    wcscat(w, full + (unc ? 2 : 0));
    free(full);
    return w;
}
/* a path of Windows for the library, without the extended prefix, for the
   caller to free */
static char *path8(const WCHAR *wide, size_t n) {
    const WCHAR *p = wide;
    int unc = n >= 8 && wcsncmp(p, L"\\\\?\\UNC\\", 8) == 0;
    if (unc) { p += 6; n -= 6; } /* replace UNC's last two letters by slashes below */
    else if (n >= 4 && wcsncmp(p, L"\\\\?\\", 4) == 0) { p += 4; n -= 4; }
    char *bytes = text8(p, n, NULL);
    if (!bytes) return NULL;
    if (unc) bytes[0] = bytes[1] = '\\';
    return bytes;
}
/* The narrow side of these small adapters is always WTF-8, never ACP. The
   owned wide arguments last through the call, including two-path calls. */
static DWORD path_attributes(const char *path) {
    WCHAR *w = path16(path);
    if (!w) return INVALID_FILE_ATTRIBUTES;
    DWORD r = GetFileAttributesW(w), e = GetLastError();
    free(w); SetLastError(e); return r;
}
#define PATH_BOOL(name, call) \
    static BOOL name(const char *path) { \
        WCHAR *w = path16(path); if (!w) return FALSE; \
        BOOL r = (call); DWORD e = GetLastError(); free(w); SetLastError(e); return r; \
    }
PATH_BOOL(path_mkdir, CreateDirectoryW(w, NULL))
PATH_BOOL(path_rmdir, RemoveDirectoryW(w))
PATH_BOOL(path_delete, DeleteFileW(w))
PATH_BOOL(path_chdir, SetCurrentDirectoryW(w))
#undef PATH_BOOL
static BOOL path_set_attributes(const char *path, DWORD attributes) {
    WCHAR *w = path16(path); if (!w) return FALSE;
    BOOL r = SetFileAttributesW(w, attributes); DWORD e = GetLastError();
    free(w); SetLastError(e); return r;
}
static HANDLE path_create_file(const char *path, DWORD access, DWORD share, LPSECURITY_ATTRIBUTES sa,
                               DWORD disposition, DWORD flags, HANDLE template) {
    WCHAR *w = path16(path); if (!w) return INVALID_HANDLE_VALUE;
    HANDLE r = CreateFileW(w, access, share, sa, disposition, flags, template);
    DWORD e = GetLastError(); free(w); SetLastError(e); return r;
}
static HANDLE path_find_first(const char *path, WIN32_FIND_DATAW *data) {
    WCHAR *w = path16(path); if (!w) return INVALID_HANDLE_VALUE;
    HANDLE r = FindFirstFileW(w, data); DWORD e = GetLastError();
    free(w); SetLastError(e); return r;
}
static BOOL path_move(const char *from, const char *to) {
    WCHAR *a = path16(from), *b = a ? path16(to) : NULL;
    if (!a || !b) { free(a); return FALSE; }
    BOOL r = MoveFileExW(a, b, MOVEFILE_REPLACE_EXISTING); DWORD e = GetLastError();
    free(a); free(b); SetLastError(e); return r;
}
static BOOL path_link(const char *from, const char *to) {
    WCHAR *a = path16(from), *b = a ? path16(to) : NULL;
    if (!a || !b) { free(a); return FALSE; }
    BOOL r = CreateHardLinkW(b, a, NULL); DWORD e = GetLastError();
    free(a); free(b); SetLastError(e); return r;
}
static WCHAR *final_path16(HANDLE h) {
    DWORD cap = 256;
    for (;;) {
        WCHAR *w = text_alloc((size_t)cap * sizeof *w);
        if (!w) return NULL;
        DWORD n = GetFinalPathNameByHandleW(h, w, cap, FILE_NAME_NORMALIZED | VOLUME_NAME_DOS);
        if (!n) { DWORD e = GetLastError(); free(w); SetLastError(e); return NULL; }
        if (n < cap) return w;
        free(w); cap = n + 1;
    }
}
static WCHAR *temp_path16(void) {
    DWORD cap = 256;
    for (;;) {
        WCHAR *w = text_alloc((size_t)cap * sizeof *w);
        if (!w) return NULL;
        DWORD n = GetTempPathW(cap, w);
        if (!n) { DWORD e = GetLastError(); free(w); SetLastError(e); return NULL; }
        if (n < cap) return w;
        free(w); cap = n + 1;
    }
}

/* The error of the last call of Windows as the errno of POSIX. */
static int errno_of_win(DWORD e) {
    switch (e) {
    case ERROR_FILE_NOT_FOUND: case ERROR_PATH_NOT_FOUND: case ERROR_INVALID_NAME:
    case ERROR_BAD_PATHNAME: case ERROR_INVALID_DRIVE: case ERROR_BAD_NETPATH: return ENOENT;
    case ERROR_ACCESS_DENIED: case ERROR_SHARING_VIOLATION: case ERROR_LOCK_VIOLATION: return EACCES;
    case ERROR_ALREADY_EXISTS: case ERROR_FILE_EXISTS: return EEXIST;
    case ERROR_DIR_NOT_EMPTY: return ENOTEMPTY;
    case ERROR_DIRECTORY: return ENOTDIR;
    case ERROR_FILENAME_EXCED_RANGE: return ENAMETOOLONG;
    case ERROR_CANT_RESOLVE_FILENAME: return ELOOP;
    case ERROR_NOT_SAME_DEVICE: return EXDEV;
    case ERROR_PRIVILEGE_NOT_HELD: return EPERM;
    case ERROR_INVALID_HANDLE: return EBADF;
    case ERROR_DISK_FULL: case ERROR_HANDLE_DISK_FULL: return ENOSPC;
    case ERROR_WRITE_PROTECT: return EROFS;
    case ERROR_NOT_SUPPORTED: return ENOTSUP;
    case ERROR_BROKEN_PIPE: case ERROR_NO_DATA: return EPIPE;
    case ERROR_TOO_MANY_OPEN_FILES: return EMFILE;
    case ERROR_NOT_ENOUGH_MEMORY: case ERROR_OUTOFMEMORY: return ENOMEM;
    case ERROR_NOT_A_REPARSE_POINT: case ERROR_INVALID_PARAMETER: return EINVAL;
    case ERROR_NEGATIVE_SEEK: return EINVAL;
    case ERROR_NO_UNICODE_TRANSLATION: return EILSEQ;
    default: return EIO;
    }
}
/* Windows says a path is not found where POSIX says why: that one of its
   directories is a file (ENOTDIR), or that it or a name in it is too long
   (ENAMETOOLONG). The path is the native one. */
static int path_error(const char *path, int e) {
    if (e != ENOENT) return e;
    WCHAR *wide = path16(path);
    if (!wide) return errno;
    size_t n = wcslen(wide), start = 0;
    for (size_t i = 0; i <= n; i++) {
        if (i < n && wide[i] != L'\\') continue;
        if (i - start > 255) { free(wide); return ENAMETOOLONG; }
        if (i < n && i > 0 && i > start) {
            WCHAR saved = wide[i]; wide[i] = 0;
            DWORD a = GetFileAttributesW(wide);
            wide[i] = saved;
            if (a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY)) { free(wide); return ENOTDIR; }
        }
        start = i + 1;
    }
    free(wide);
    return ENOENT;
}
static int win_failed(const char *path) {
    errno = errno_of_win(GetLastError());
    if (path) errno = path_error(path, errno);
    return -1;
}

/* ---------------------------------------------------------------- files */
/* A file is opened with FILE_SHARE_DELETE, so that it can be removed or
   renamed while it is open, as on POSIX, and with FILE_FLAG_BACKUP_SEMANTICS
   when it is a directory, which POSIX lets a program open for reading. */
#define SHARE_ALL (FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE)
static HANDLE open_existing(const char *path, DWORD access, int follow) {
    return path_create_file(path, access, SHARE_ALL, NULL, OPEN_EXISTING,
                       FILE_FLAG_BACKUP_SEMANTICS | (follow ? 0 : FILE_FLAG_OPEN_REPARSE_POINT), NULL);
}
static int is_directory(const char *path) {
    DWORD a = path_attributes(path);
    return a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY);
}

/* What stat says of a file, from a handle to it. */
typedef struct {
    int kind;                      /* as sys_stat_of numbers them */
    int64_t mode, ino, dev, nlink, size, atime, mtime, ctime;
} FileInfo;
static int info_of_path(const char *path, int follow, FileInfo *fi);
static int is_symlink(const char *path);
static DWORD reparse_tag(const char *path);

/* The mask of the modes of new files and directories, as umask sets it. A
   file is made read-only when its mode leaves out the owner's write. */
static int creation_mask = 022;
int sys_umask(int mask) { return __atomic_exchange_n(&creation_mask, mask & 0777, __ATOMIC_SEQ_CST); }

int sys_mkdir(const char *path) {
    path = native(path);
    return path_mkdir(path) ? 0 : win_failed(path);
}
int sys_mkdir_mode(const char *path, int mode) { (void)mode; return sys_mkdir(path); }
/* A symbolic link to a directory is not a directory to rmdir, as on POSIX. */
int sys_rmdir(const char *path) {
    path = native(path);
    DWORD a = path_attributes(path);
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_REPARSE_POINT)) { errno = ENOTDIR; return -1; }
    return path_rmdir(path) ? 0 : win_failed(path);
}
int sys_chdir(const char *path) {
    path = native(path);
    return path_chdir(path) ? 0 : win_failed(path);
}
/* The directory as POSIX's getcwd gives it, with the links on the way to
   it followed: Windows keeps the path it was changed to. */
char *sys_getcwd(void) {
    char *real = sys_real_path(".");
    if (real) return real;
    DWORD cap = GetCurrentDirectoryW(0, NULL);
    if (!cap) { win_failed(NULL); return NULL; }
    for (;;) {
        WCHAR *w = text_alloc((size_t)cap * sizeof *w);
        if (!w) return NULL;
        DWORD n = GetCurrentDirectoryW(cap, w);
        if (!n) { free(w); win_failed(NULL); return NULL; }
        if (n < cap) {
            char *out = path8(w, n); free(w); return out;
        }
        free(w); cap = n;
    }
}
/* unlink: POSIX removes a file whatever its mode, and a symbolic link to a
   directory as a link; a directory itself it will not. */
int sys_remove(const char *path) {
    path = native(path);
    DWORD a = path_attributes(path);
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY)) {
        if (a & FILE_ATTRIBUTE_REPARSE_POINT) return path_rmdir(path) ? 0 : win_failed(path);
        errno = EISDIR;
        return -1;
    }
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_READONLY))
        path_set_attributes(path, a & ~(DWORD)FILE_ATTRIBUTE_READONLY);
    if (path_delete(path)) return 0;
    int e = win_failed(path);
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_READONLY)) path_set_attributes(path, a);
    return e;
}
/* rename as POSIX has it: a file replaces a file, a directory an empty
   directory; not a directory into itself, and not across volumes. */
int sys_rename(const char *from, const char *to) {
    from = native(from);
    to = native(to);
    DWORD fa = path_attributes(from);
    if (fa == INVALID_FILE_ATTRIBUTES) return win_failed(from);
    DWORD ta = path_attributes(to);
    if (ta != INVALID_FILE_ATTRIBUTES) {
        /* two names of one file: POSIX leaves both */
        FileInfo a, b;
        if (info_of_path(from, 0, &a) == 0 && info_of_path(to, 0, &b) == 0 && a.dev == b.dev && a.ino == b.ino)
            return 0;
        int from_dir = (fa & FILE_ATTRIBUTE_DIRECTORY) != 0, to_dir = (ta & FILE_ATTRIBUTE_DIRECTORY) != 0;
        if (from_dir && !to_dir) { errno = ENOTDIR; return -1; }
        if (!from_dir && to_dir) { errno = EISDIR; return -1; }
        if (!to_dir && (ta & FILE_ATTRIBUTE_READONLY)) path_set_attributes(to, ta & ~(DWORD)FILE_ATTRIBUTE_READONLY);
    }
    if (fa & FILE_ATTRIBUTE_DIRECTORY) {
        WCHAR *fw = path16(from), *tw = fw ? path16(to) : NULL;
        WCHAR *a = fw ? full_path16(fw) : NULL, *b = tw ? full_path16(tw) : NULL;
        free(fw); free(tw);
        if (!a || !b) { free(a); free(b); return win_failed(NULL); }
        size_t n = wcslen(a);
        int inside = _wcsnicmp(a, b, n) == 0 && b[n] == L'\\';
        free(a); free(b);
        if (inside) { errno = EINVAL; return -1; }
    }
    /* an empty directory gives way to the one that takes its name, once
       nothing else is known against it, and is made again where the move
       fails all the same */
    int gives_way = ta != INVALID_FILE_ATTRIBUTES && (ta & FILE_ATTRIBUTE_DIRECTORY);
    if (gives_way && !path_rmdir(to)) return win_failed(to);
    if (path_move(from, to)) return 0;
    int failed = win_failed(to), error = errno;
    if (gives_way) path_mkdir(to);
    errno = error;
    return failed;
}

/* Windows has no execute permission: a file is executable when its
   extension is one of PATHEXT's, as the command line of Windows has it,
   and a directory can always be searched. */
static int executable(const char *path) {
    const char *dot = strrchr(path, '.'), *slash = strrchr(path, '/'), *back = strrchr(path, '\\');
    if (!dot || (slash && slash > dot) || (back && back > dot)) return 0;
    char *list = sys_getenv("PATHEXT");
    size_t n = strlen(dot);
    int found = 0;
    for (const char *p = list ? list : ".COM;.EXE;.BAT;.CMD"; *p && !found; ) {
        const char *end = strchr(p, ';');
        size_t k = end ? (size_t)(end - p) : strlen(p);
        found = k == n && _strnicmp(p, dot, n) == 0;
        if (!end) break;
        p = end + 1;
    }
    free(list);
    return found;
}
int sys_access(const char *path, int read, int write, int exec) {
    (void)read;
    path = native(path);
    DWORD a = path_attributes(path);
    if (a == INVALID_FILE_ATTRIBUTES) {
        win_failed(path);
        return errno == EILSEQ || errno == ENOMEM ? -1 : 0;
    }
    /* through a link to what it names, which may not be there */
    if ((a & FILE_ATTRIBUTE_REPARSE_POINT) && is_symlink(path)) {
        HANDLE h = open_existing(path, FILE_READ_ATTRIBUTES, 1);
        if (h == INVALID_HANDLE_VALUE) { win_failed(path); return 0; }
        BY_HANDLE_FILE_INFORMATION info;
        if (GetFileInformationByHandle(h, &info)) a = info.dwFileAttributes;
        CloseHandle(h);
    }
    int dir = (a & FILE_ATTRIBUTE_DIRECTORY) != 0;
    if (write && !dir && (a & FILE_ATTRIBUTE_READONLY)) { errno = EACCES; return 0; }
    if (exec && !dir && !executable(path)) { errno = EACCES; return 0; }
    return 1;
}

static int64_t filetime_seconds(FILETIME ft);
static int info_of(HANDLE h, const char *path, int link, FileInfo *fi) {
    memset(fi, 0, sizeof *fi);
    DWORD type = GetFileType(h);
    if (type == FILE_TYPE_PIPE) { fi->kind = 4; fi->mode = 0600; fi->nlink = 1; return 0; }
    if (type == FILE_TYPE_CHAR) {
        DWORD m;
        fi->kind = 6;
        fi->mode = GetConsoleMode(h, &m) ? 0620 : 0666;
        fi->nlink = 1;
        return 0;
    }
    BY_HANDLE_FILE_INFORMATION info;
    if (!GetFileInformationByHandle(h, &info)) return win_failed(NULL);
    int dir = (info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
    char *name = NULL;
    if (!path) {
        WCHAR *wide = final_path16(h);
        if (wide) { name = text8(wide, wcslen(wide), NULL); free(wide); path = name; }
    }
    if (link) { fi->kind = 2; fi->mode = 0777; }
    else if (dir) { fi->kind = 1; fi->mode = 0700; }
    else {
        fi->kind = 0;
        fi->mode = 0400 | ((info.dwFileAttributes & FILE_ATTRIBUTE_READONLY) ? 0 : 0200)
                 | (path && executable(path) ? 0100 : 0);
    }
    free(name);
    fi->ino = (int64_t)(((uint64_t)info.nFileIndexHigh << 32) | info.nFileIndexLow);
    fi->dev = (int64_t)info.dwVolumeSerialNumber;
    fi->nlink = (int64_t)info.nNumberOfLinks;
    fi->size = (int64_t)(((uint64_t)info.nFileSizeHigh << 32) | info.nFileSizeLow);
    fi->atime = filetime_seconds(info.ftLastAccessTime);
    fi->mtime = filetime_seconds(info.ftLastWriteTime);
    fi->ctime = filetime_seconds(info.ftCreationTime);
    return 0;
}
static int is_symlink(const char *path);
static int64_t link_text_length(const char *path);
/* stat of a path, following a link or not; any other reparse point is
   opened as itself (a socket's file cannot be opened through) */
static int info_of_path(const char *path, int follow, FileInfo *fi) {
    DWORD tag = reparse_tag(path);
    int symlink = tag == IO_REPARSE_TAG_SYMLINK || tag == IO_REPARSE_TAG_MOUNT_POINT;
    int link = !follow && symlink;
    HANDLE h = open_existing(path, FILE_READ_ATTRIBUTES, follow && symlink);
    if (h == INVALID_HANDLE_VALUE) return win_failed(path);
    int r = info_of(h, path, link, fi);
    CloseHandle(h);
    if (r == 0 && link) fi->size = link_text_length(path);
    /* a socket's file, as Linux makes it */
    if (r == 0 && tag == IO_REPARSE_TAG_AF_UNIX) { fi->kind = 5; fi->mode = 0755; }
    return r;
}

/* 0 regular, 1 directory, 2 symbolic link, 3 other. file_kind follows
   links, link_kind does not. */
int sys_file_kind(const char *path) {
    FileInfo fi;
    if (info_of_path(native(path), 1, &fi) != 0) return -1;
    return fi.kind <= 1 ? fi.kind : 3;
}
int sys_link_kind(const char *path) {
    FileInfo fi;
    if (info_of_path(native(path), 0, &fi) != 0) return -1;
    return fi.kind <= 2 ? fi.kind : 3;
}
int64_t sys_file_size(const char *path) {
    FileInfo fi;
    if (info_of_path(native(path), 1, &fi) != 0) return -1;
    return fi.size;
}
int64_t sys_left(FILE *f) {
    HANDLE h = (HANDLE)_get_osfhandle(_fileno(f));
    LARGE_INTEGER size;
    /* msvcrt tells a place in a pipe, and a pipe's size is what waits in it */
    if (GetFileType(h) != FILE_TYPE_DISK || !GetFileSizeEx(h, &size)) return -1;
    __int64 at = _ftelli64(f);
    return at < 0 || size.QuadPart < at ? -1 : (int64_t)size.QuadPart - at;
}

/* The times of a file are read and set as Windows keeps them, in UTC:
   msvcrt's _stat64 and _utime64 go through the local time of TZ, and when TZ
   names another zone than the system's the times they give are off by the
   difference. */
static int64_t filetime_seconds(FILETIME ft) {
    uint64_t ticks = ((uint64_t)ft.dwHighDateTime << 32) | ft.dwLowDateTime;
    return (int64_t)(ticks / 10000000) - 11644473600LL;
}
static FILETIME seconds_filetime(int64_t seconds) {
    uint64_t ticks = (uint64_t)(seconds + 11644473600LL) * 10000000;
    FILETIME ft;
    ft.dwLowDateTime = (DWORD)ticks;
    ft.dwHighDateTime = (DWORD)(ticks >> 32);
    return ft;
}
static int set_file_times(const char *path, int64_t access, int64_t modification) {
    HANDLE h = open_existing(path, FILE_WRITE_ATTRIBUTES, 1);
    if (h == INVALID_HANDLE_VALUE) return win_failed(path);
    FILETIME a = seconds_filetime(access), m = seconds_filetime(modification);
    int ok = SetFileTime(h, NULL, &a, &m);
    CloseHandle(h);
    return ok ? 0 : win_failed(NULL);
}
int64_t sys_mod_time(const char *path) {
    FileInfo fi;
    if (info_of_path(native(path), 1, &fi) != 0) return INT64_MIN;
    return fi.mtime;
}
int sys_set_time(const char *path, int64_t seconds, int now) {
    if (now) seconds = sys_time_now() / 1000000;
    return set_file_times(native(path), seconds, seconds);
}
int sys_utime(const char *path, int64_t access, int64_t modification) {
    return set_file_times(native(path), access, modification);
}

/* ---------------------------------------------------------------- links */
/* A symbolic link is a reparse point of the tag IO_REPARSE_TAG_SYMLINK (a
   junction, IO_REPARSE_TAG_MOUNT_POINT, is read as one too). Its target is
   kept as its native Windows print name, preserving relative targets. The layout of the reparse data
   is that of ntifs.h, which user programs do not get. */
typedef struct {
    ULONG tag;
    USHORT data_length, reserved;
    USHORT substitute_offset, substitute_length, print_offset, print_length;
    /* symbolic links only: ULONG flags, then the names */
    UCHAR rest[1];
} ReparseData;
/* The target of the link at the native path, as the library reads it, or
   NULL with EINVAL when the file is no link. */
static char *read_link_text(const char *path) {
    HANDLE h = open_existing(path, FILE_READ_ATTRIBUTES, 0);
    if (h == INVALID_HANDLE_VALUE) { win_failed(path); return NULL; }
    union { ReparseData data; char bytes[MAXIMUM_REPARSE_DATA_BUFFER_SIZE]; } buffer;   /* 16 KB */
    DWORD got = 0;
    BOOL ok = DeviceIoControl(h, FSCTL_GET_REPARSE_POINT, NULL, 0, &buffer, sizeof buffer, &got, NULL);
    DWORD e = GetLastError();
    CloseHandle(h);
    if (!ok) { errno = e == ERROR_NOT_A_REPARSE_POINT ? EINVAL : errno_of_win(e); return NULL; }
    const ReparseData *r = &buffer.data;
    const UCHAR *names;
    if (r->tag == IO_REPARSE_TAG_SYMLINK) names = r->rest + sizeof(ULONG);
    else if (r->tag == IO_REPARSE_TAG_MOUNT_POINT) names = r->rest;
    else { errno = EINVAL; return NULL; }
    USHORT offset = r->print_length ? r->print_offset : r->substitute_offset;
    USHORT length = r->print_length ? r->print_length : r->substitute_length;
    /* what a volume or a server of someone else's says of its own data */
    size_t before = (size_t)(names - (const UCHAR *)buffer.bytes) + offset;
    if (before + length > got) { errno = EIO; return NULL; }
    const WCHAR *w = (const WCHAR *)(names + offset);
    size_t n = length / sizeof(WCHAR);
    if (n >= 4 && wcsncmp(w, L"\\??\\", 4) == 0) {
        w += 4; n -= 4;
        if (n >= 4 && wcsncmp(w, L"UNC\\", 4) == 0) {
            /* path8 knows how to remove the extended UNC spelling. */
            WCHAR *u = text_alloc((n + 5) * sizeof *u);
            if (!u) return NULL;
            wcscpy(u, L"\\\\?\\"); memcpy(u + 4, w, n * sizeof *u); u[n + 4] = 0;
            char *out = path8(u, n + 4); free(u); return out;
        }
    }
    return path8(w, n);
}
/* The tag of a reparse point, 0 for a file that is none. A link is a
   symbolic link or a junction; a socket of the Unix domain is a reparse
   point too (IO_REPARSE_TAG_AF_UNIX), and names nothing. */
#ifndef IO_REPARSE_TAG_AF_UNIX
#define IO_REPARSE_TAG_AF_UNIX 0x80000023L
#endif
static DWORD reparse_tag(const char *path) {
    WIN32_FIND_DATAW d;
    HANDLE f = path_find_first(path, &d);
    if (f == INVALID_HANDLE_VALUE) return 0;
    FindClose(f);
    return (d.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) ? d.dwReserved0 : 0;
}
static int is_symlink(const char *path) {
    DWORD tag = reparse_tag(path);
    return tag == IO_REPARSE_TAG_SYMLINK || tag == IO_REPARSE_TAG_MOUNT_POINT;
}
/* lstat gives the length of the target as the size of a link */
static int64_t link_text_length(const char *path) {
    char *t = read_link_text(path);
    int64_t n = t ? (int64_t)strlen(t) : 0;
    free(t);
    return n;
}
char *sys_read_link(const char *path) { return read_link_text(native(path)); }

/* symlink: the link is made to a directory when its target is one now (a
   dangling link is made to a file); without the privilege it needs, which
   Developer Mode waives, Windows refuses it with EPERM. */
int sys_symlink(const char *from, const char *to) {
    const char *source = native(from), *dest = native(to);
    WCHAR *target = text16(source, strlen(source), NULL), *link = target ? path16(dest) : NULL;
    if (!target || !link) { free(target); return -1; }
    for (WCHAR *p = target; *p; p++) if (*p == L'/') *p = L'\\';
    /* Test a relative target from the link's directory without changing the
       target stored in the link. Absolute targets may use an extended path. */
    char *where = NULL;
    if (source[0] == '/' || source[0] == '\\' || is_drive(source)) {
        WCHAR *absolute = path16(source);
        if (!absolute) { free(target); free(link); return -1; }
        free(target); target = absolute;
        where = _strdup(source);
    } else {
        const char *sep = NULL;
        for (const char *p = dest; *p; p++) if (*p == '/' || *p == '\\') sep = p;
        size_t prefix = sep ? (size_t)(sep - dest + 1) : 0, n = strlen(source);
        where = text_alloc(prefix + n + 1);
        if (where) { memcpy(where, dest, prefix); memcpy(where + prefix, source, n + 1); }
    }
    if (!where) { free(target); free(link); errno = ENOMEM; return -1; }
    DWORD flags = 0x2;
    if (is_directory(where)) flags |= SYMBOLIC_LINK_FLAG_DIRECTORY;
    BOOL ok = CreateSymbolicLinkW(link, target, flags);
    if (!ok && GetLastError() == ERROR_INVALID_PARAMETER) ok = CreateSymbolicLinkW(link, target, flags & ~(DWORD)0x2);
    DWORD error = GetLastError();
    free(where); free(target); free(link); SetLastError(error);
    return ok ? 0 : win_failed(dest);
}
/* link: a hard link, which Windows makes to files only, as POSIX may */
int sys_link(const char *from, const char *to) {
    from = native(from);
    to = native(to);
    if (is_directory(from)) { errno = EPERM; return -1; }
    return path_link(from, to) ? 0 : win_failed(to);
}
int sys_mkfifo(const char *path, int mode) { (void)path; (void)mode; return fail(); }

/* realpath: the path Windows opens the file by, links followed, as
   GetFinalPathNameByHandle gives it (\\?\C:\... or \\?\UNC\server\...). */
char *sys_real_path(const char *path) {
    path = native(path);
    HANDLE h = open_existing(path, FILE_READ_ATTRIBUTES, 1);
    if (h == INVALID_HANDLE_VALUE) { win_failed(path); return NULL; }
    WCHAR *full = final_path16(h);
    DWORD error = GetLastError(); CloseHandle(h); SetLastError(error);
    if (!full) { win_failed(NULL); return NULL; }
    char *out = path8(full, wcslen(full));
    free(full); return out;
}
/* A number of the process's random sequence (xorshift), which begins where
   the clock and the process say. */
static uint32_t next_random(void) {
    static uint32_t drawn = 0;
    uint32_t was = __atomic_load_n(&drawn, __ATOMIC_RELAXED), next;
    do {
        next = was ? was : (uint32_t)GetTickCount64() ^ ((uint32_t)GetCurrentProcessId() << 12) ^ 0x2545f491u;
        next ^= next << 13; next ^= next >> 17; next ^= next << 5;
    } while (!__atomic_compare_exchange_n(&drawn, &was, next, 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED));
    return next;
}
/* As mkstemp does for POSIX: a name in the directory Windows keeps for
   temporary files, and the file made so that the name is taken. The name
   is random, as mkstemp's is: GetTempFileName gives names in turn, so when
   programs remove the file to make a directory of the name, as the Basis
   suite does, a program started at the same time is given it again. */
char *sys_tmp_name(void) {
    WCHAR *wide = temp_path16();
    if (!wide) { win_failed(NULL); return NULL; }
    char *dir = text8(wide, wcslen(wide), NULL); free(wide);
    if (!dir) return NULL;
    size_t cap = strlen(dir) + 32;
    char *name = text_alloc(cap);
    if (!name) { free(dir); return NULL; }
    for (int tries = 0; tries < 100; tries++) {
        snprintf(name, cap, "%srune%08lx.tmp", dir, (unsigned long)next_random());
        HANDLE h = path_create_file(name, GENERIC_WRITE, SHARE_ALL, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
        if (h != INVALID_HANDLE_VALUE) {
            CloseHandle(h); free(dir);
            return name;
        }
        if (GetLastError() != ERROR_FILE_EXISTS) { win_failed(dir); free(dir); free(name); return NULL; }
    }
    free(dir); free(name);
    errno = EEXIST;
    return NULL;
}
/* Windows has no inode: the volume and the file index of the handle name a
   file, which is what BY_HANDLE_FILE_INFORMATION gives. */
int sys_file_id(const char *path, int64_t *device, int64_t *inode) {
    FileInfo fi;
    if (info_of_path(native(path), 1, &fi) != 0) return -1;
    *device = fi.dev;
    *inode = fi.ino;
    return 0;
}
/* Directories, on FindFirstFile: a stream is a number of this table. "." and
   ".." are left out, as readdir's caller expects of OS.FileSys.readDir.
   reads counts the FindNextFile calls since the start, which a fork's
   child makes again. */
typedef struct { HANDLE find; WIN32_FIND_DATAW data; int pending; int64_t reads; char *pattern; } Dir;
static Table dirs;

static int dir_start(Dir *d) {
    d->find = path_find_first(d->pattern, &d->data);
    if (d->find == INVALID_HANDLE_VALUE) return win_failed(NULL);
    d->pending = 1;
    d->reads = 0;
    return 0;
}
static void dir_free(Dir *d) {
    if (d->find != INVALID_HANDLE_VALUE) FindClose(d->find);
    free(d->pattern);
    free(d);
}
/* the stream of a pattern, malloc'd, which becomes its own, started in the
   table as i or the lowest free number: its number, or -1 */
static int add_dir(char *pattern, int i) {
    Dir *d = pattern ? text_alloc(sizeof *d) : NULL;
    if (!d) { free(pattern); return -1; }
    d->pattern = pattern;
    if (dir_start(d) != 0 || (i = table_put(&dirs, i, d)) < 0) { int e = errno; dir_free(d); errno = e; return -1; }
    return i;
}
int sys_open_dir(const char *path) {
    path = native(path);
    DWORD a = path_attributes(path);
    if (a == INVALID_FILE_ATTRIBUTES) return win_failed(path);
    if (!(a & FILE_ATTRIBUTE_DIRECTORY)) { errno = ENOTDIR; return -1; }
    /* "C:" is where the drive's current directory is, and "C:\" its root */
    size_t n = strlen(path);
    int whole = n > 0 && (path[n - 1] == '\\' || path[n - 1] == '/' || (n == 2 && is_drive(path)));
    char *pattern = text_alloc(n + 3);
    if (pattern) sprintf(pattern, whole ? "%s*" : "%s\\*", path);
    return add_dir(pattern, -1);
}

/* The end of a directory is NULL with the error cleared, as POSIX's readdir
   leaves it: the library tells the end from a failure by it. */
char *sys_read_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 0);
    if (!d) return NULL;
    errno = 0;
    for (;;) {
        if (!d->pending) {
            if (!FindNextFileW(d->find, &d->data)) {
                if (GetLastError() != ERROR_NO_MORE_FILES) win_failed(NULL);
                return NULL;
            }
            d->reads++;
        }
        d->pending = 0;
        const WCHAR *name = d->data.cFileName;
        if (wcscmp(name, L".") != 0 && wcscmp(name, L"..") != 0) return text8(name, wcslen(name), NULL);
    }
}
int sys_rewind_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 0);
    if (!d) return -1;
    if (d->find != INVALID_HANDLE_VALUE) FindClose(d->find);
    return dir_start(d);
}
int sys_close_dir(int dir) {
    Dir *d = table_entry(&dirs, dir, 1);
    if (!d) return -1;
    dir_free(d);
    return 0;
}

int sys_fileno(FILE *file) { return _fileno(file); }
/* 0 file, 1 directory, 2 symbolic link, 3 terminal, 4 pipe, 5 socket, 6 device */
static HANDLE console_of(int fd);
int sys_desc_kind(int fd) {
    if (sock_of(fd)) return 5;
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    BY_HANDLE_FILE_INFORMATION info;
    switch (GetFileType(h)) {
        case FILE_TYPE_DISK:
            return GetFileInformationByHandle(h, &info) && (info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) ? 1 : 0;
        case FILE_TYPE_CHAR: return console_of(fd) ? 3 : 6;
        case FILE_TYPE_PIPE: return 4;
        default: return 6;
    }
}
/* poll. Windows can wait for sockets (WSAPoll) and nothing else in the same
   call, so each kind of descriptor is asked in its own way:
     a file on disk is always ready, for reading and for writing, as POSIX's
     poll says of a regular file, and so is a device such as NUL;
     the reading end of a pipe is ready when PeekNamedPipe finds bytes in it,
     or finds its writer gone (the end of the stream is ready to be read);
     the writing end of a pipe is ready for writing;
     a console is ready for reading when a key waits in its input, and for
     writing always;
     sockets are asked with WSAPoll.
   Nothing is urgent but a socket's out-of-band data. Where anything but
   sockets is asked for, the set is looked at again every 10 milliseconds
   until one is ready or the time is up; sockets alone wait in WSAPoll. No
   descriptors at all is a wait for the time given. */
static int access_of(HANDLE h);
typedef struct End End;
static int has_end(int fd, End **of);
static void lets_end(End *e);
/* A key that gives a character waits: a key-down, or the key-up of Alt
   that ends a character typed on the numeric keypad (and one pasted from
   outside the layout). Asked in UTF-16: in VT input mode an arrow is
   characters too, and a character outside the code page would be 0 in
   the ANSI records. */
static int console_key_waits(HANDLE h) {
    DWORD n = 0;
    if (!GetNumberOfConsoleInputEvents(h, &n) || n == 0) return 0;
    INPUT_RECORD records[64];
    DWORD got = 0;
    if (!PeekConsoleInputW(h, records, n < 64 ? n : 64, &got)) return 0;
    for (DWORD i = 0; i < got; i++) {
        KEY_EVENT_RECORD *k = &records[i].Event.KeyEvent;
        if (records[i].EventType == KEY_EVENT && k->uChar.UnicodeChar != 0 &&
            (k->bKeyDown || k->wVirtualKeyCode == VK_MENU))
            return 1;
    }
    return 0;
}
/* what a descriptor that is no socket is ready for now, of what is asked:
   nothing where a thread is in a call of it (has_end) */
static int ready_of(HANDLE h, int asked) {
    DWORD mode, avail = 0;
    switch (GetFileType(h)) {
    case FILE_TYPE_DISK: return asked & 3;
    case FILE_TYPE_PIPE: {
        int r = 0;
        if (asked & 1) {
            if (!PeekNamedPipe(h, NULL, 0, NULL, &avail, NULL)) {
                /* the writer is gone: the end can be read; a writing end
                   cannot be peeked into, and is not ready for reading */
                if (GetLastError() == ERROR_BROKEN_PIPE) r |= 1;
            } else if (avail > 0) r |= 1;
        }
        if ((asked & 2) && (access_of(h) != 0)) r |= 2;
        return r;
    }
    case FILE_TYPE_CHAR:
        if (GetConsoleMode(h, &mode)) {
            int r = asked & 2;
            if ((asked & 1) && access_of(h) != 1 && console_key_waits(h)) r |= 1;
            return r;
        }
        return asked & 3;
    default: return 0;
    }
}
static int ready_now(int fd, HANDLE h, int asked) {
    End *e;
    if (!has_end(fd, &e)) return 0;
    int r = ready_of(h, asked);
    lets_end(e);
    return r;
}
/* whether the user's interrupt has set the flag of a caller that catches it
   (sys_interrupt_catch) */
static int interrupted(const volatile int *flag) {
    return flag && (__atomic_load_n(flag, __ATOMIC_SEQ_CST) & 1);
}

int sys_poll(const int *fds, int *events, int n, int64_t microseconds, const volatile int *interrupt) {
    WSAPOLLFD *items = calloc((size_t)(n > 0 ? n : 1), sizeof *items);
    int *which = calloc((size_t)(n > 0 ? n : 1), sizeof *which);
    int *asked = calloc((size_t)(n > 0 ? n : 1), sizeof *asked);
    HANDLE *handles = calloc((size_t)(n > 0 ? n : 1), sizeof *handles);
    int nsock = 0, others = 0, result = -1;
    if (!items || !which || !asked || !handles) { errno = ENOMEM; goto done; }
    for (int i = 0; i < n; i++) {
        asked[i] = events[i];
        Sock *s = sock_of(fds[i]);
        if (s) {
            events[i] = 0;
            items[nsock].fd = s->s;
            items[nsock].events = (short)(((asked[i] & 1) ? POLLRDNORM : 0) | ((asked[i] & 2) ? POLLWRNORM : 0) |
                                          ((asked[i] & 4) ? POLLRDBAND : 0));
            which[nsock++] = i;
            handles[i] = NULL;
            continue;
        }
        handles[i] = (HANDLE)_get_osfhandle(fds[i]);
        if (handles[i] == INVALID_HANDLE_VALUE) { errno = EBADF; goto done; }
        others++;
    }
    ULONGLONG start = GetTickCount64();
    /* WSAPoll and Sleep, which nothing interrupts, wait in slices of 50 ms
       where the user's interrupt is caught, which ends the wait (EINTR), as a
       signal ends poll on POSIX */
    int was = interrupted(interrupt);
    for (;;) {
        int ready = 0;
        for (int i = 0; i < n; i++) {
            if (!handles[i]) continue;
            events[i] = ready_now(fds[i], handles[i], asked[i]);
            if (events[i]) ready++;
        }
        /* the milliseconds left, at most about eleven days a wait, so that
           a longer one is several (F2 of docs/plans/lib/net.md) */
        int64_t left = microseconds < 0 ? -1 : microseconds - (int64_t)(GetTickCount64() - start) * 1000;
        int timeout;
        if (ready > 0) timeout = 0;
        else if (others > 0) timeout = microseconds == 0 ? 0 : 10;
        else if (left < 0) timeout = microseconds < 0 ? -1 : 0;
        else timeout = (left + 999) / 1000 > 1000000000 ? 1000000000 : (int)((left + 999) / 1000);
        if (interrupt && timeout != 0 && (timeout < 0 || timeout > 50)) timeout = 50;
        if (nsock > 0) {
            for (int k = 0; k < nsock; k++) items[k].revents = 0;
            if (WSAPoll(items, (ULONG)nsock, timeout) == SOCKET_ERROR) { wsa_failed(); goto done; }
            for (int k = nsock; k-- > 0; ) {
                short r = items[k].revents;
                int i = which[k];
                /* one that is over or has failed is ready for both, as on POSIX */
                events[i] = (((r & POLLRDNORM) ? 1 : 0) | ((r & POLLWRNORM) ? 2 : 0) | ((r & POLLRDBAND) ? 4 : 0) |
                             ((r & (POLLHUP | POLLERR)) ? 3 : 0)) & asked[i];
                if (events[i] || (r & POLLNVAL)) ready++;
                else if (r) {   /* the others are waited for */
                    events[i] = SYS_POLL_OVER;
                    items[k] = items[--nsock];
                    which[k] = which[nsock];
                }
            }
        } else if (ready == 0 && timeout != 0) Sleep(timeout < 0 ? INFINITE : (DWORD)timeout);
        int64_t spent = (int64_t)(GetTickCount64() - start) * 1000;
        if (ready == 0 && !was && interrupted(interrupt)) { errno = EINTR; goto done; }
        if (ready > 0 || microseconds == 0 || (microseconds > 0 && spent >= microseconds)) {
            result = ready;
            goto done;
        }
    }
done:
    free(items);
    free(which);
    free(asked);
    free(handles);
    return result;
}

/* The named constants. What this layer decodes or emulates itself has the
   numbers of Linux: the flags of open (sys_openf), of fcntl, of waitpid,
   and the signals. What goes to Winsock unchanged has Winsock's numbers.
   The errors are the table above. */
static const struct { const char *name; int64_t value; } constants[] = {
    /* signals */
    { "SIGHUP", 1 }, { "SIGINT", 2 }, { "SIGQUIT", 3 }, { "SIGILL", 4 }, { "SIGABRT", 6 },
    { "SIGBUS", 7 }, { "SIGFPE", 8 }, { "SIGKILL", 9 }, { "SIGUSR1", 10 }, { "SIGSEGV", 11 },
    { "SIGUSR2", 12 }, { "SIGPIPE", 13 }, { "SIGALRM", 14 }, { "SIGTERM", 15 }, { "SIGCHLD", 17 },
    { "SIGCONT", 18 }, { "SIGSTOP", 19 }, { "SIGTSTP", 20 }, { "SIGTTIN", 21 }, { "SIGTTOU", 22 },
    /* opening a file */
    { "O_RDONLY", 0 }, { "O_WRONLY", 1 }, { "O_RDWR", 2 }, { "O_CREAT", 0100 }, { "O_EXCL", 0200 },
    { "O_NOCTTY", 0400 }, { "O_TRUNC", 01000 }, { "O_APPEND", 02000 }, { "O_NONBLOCK", 04000 },
    { "O_SYNC", 04010000 },
    /* the bits of a file mode */
    { "S_IRUSR", 0400 }, { "S_IWUSR", 0200 }, { "S_IXUSR", 0100 }, { "S_IRWXU", 0700 },
    { "S_IRGRP", 040 }, { "S_IWGRP", 020 }, { "S_IXGRP", 010 }, { "S_IRWXG", 070 },
    { "S_IROTH", 04 }, { "S_IWOTH", 02 }, { "S_IXOTH", 01 }, { "S_IRWXO", 07 },
    { "S_ISUID", 04000 }, { "S_ISGID", 02000 },
    /* where a seek starts, what fcntl does, how to wait */
    { "SEEK_SET", 0 }, { "SEEK_CUR", 1 }, { "SEEK_END", 2 },
    { "F_DUPFD", 0 }, { "F_GETFD", 1 }, { "F_SETFD", 2 }, { "F_GETFL", 3 }, { "F_SETFL", 4 },
    { "F_GETLK", 5 }, { "F_SETLK", 6 }, { "F_SETLKW", 7 }, { "FD_CLOEXEC", 1 },
    { "F_RDLCK", 0 }, { "F_WRLCK", 1 }, { "F_UNLCK", 2 },
    { "WNOHANG", 1 }, { "WUNTRACED", 2 },
    /* the terminal (Posix.TTY) */
    { "BRKINT", 2 }, { "ICRNL", 256 }, { "IGNBRK", 1 }, { "IGNCR", 128 }, { "IGNPAR", 4 },
    { "INLCR", 64 }, { "INPCK", 16 }, { "ISTRIP", 32 }, { "IXOFF", 4096 }, { "IXON", 1024 },
    { "PARMRK", 8 }, { "OPOST", 1 }, { "CLOCAL", 2048 }, { "CREAD", 128 }, { "CS5", 0 },
    { "CS6", 16 }, { "CS7", 32 }, { "CS8", 48 }, { "CSIZE", 48 }, { "CSTOPB", 64 },
    { "HUPCL", 1024 }, { "PARENB", 256 }, { "PARODD", 512 }, { "ECHO", 8 }, { "ECHOE", 16 },
    { "ECHOK", 32 }, { "ECHONL", 64 }, { "ICANON", 2 }, { "IEXTEN", 32768 }, { "ISIG", 1 },
    { "NOFLSH", 128 }, { "TOSTOP", 256 }, { "VEOF", 4 }, { "VEOL", 11 }, { "VERASE", 2 },
    { "VINTR", 0 }, { "VKILL", 3 }, { "VMIN", 6 }, { "VQUIT", 1 }, { "VSUSP", 10 },
    { "VTIME", 5 }, { "VSTART", 8 }, { "VSTOP", 9 }, { "NCCS", 32 },
    { "B0", 0 }, { "B50", 1 }, { "B75", 2 }, { "B110", 3 }, { "B134", 4 }, { "B150", 5 },
    { "B200", 6 }, { "B300", 7 }, { "B600", 8 }, { "B1200", 9 }, { "B1800", 10 }, { "B2400", 11 },
    { "B4800", 12 }, { "B9600", 13 }, { "B19200", 14 }, { "B38400", 15 },
    { "TCSANOW", 0 }, { "TCSADRAIN", 1 }, { "TCSAFLUSH", 2 }, { "TCOOFF", 0 }, { "TCOON", 1 },
    { "TCIOFF", 2 }, { "TCION", 3 }, { "TCIFLUSH", 0 }, { "TCOFLUSH", 1 }, { "TCIOFLUSH", 2 },
    /* sockets, as Winsock numbers them */
#define C(n) { #n, (int64_t)n },
    C(AF_INET) C(AF_INET6) C(AF_UNIX) C(SOCK_STREAM) C(SOCK_DGRAM) C(SOL_SOCKET)
    C(SO_DEBUG) C(SO_REUSEADDR) C(SO_KEEPALIVE) C(SO_DONTROUTE) C(SO_LINGER)
    C(SO_BROADCAST) C(SO_OOBINLINE) C(SO_SNDBUF) C(SO_RCVBUF) C(SO_TYPE) C(SO_ERROR)
    C(MSG_OOB) C(MSG_PEEK) C(MSG_DONTROUTE) C(IPPROTO_TCP) C(TCP_NODELAY)
#undef C
    { "SHUT_RD", SD_RECEIVE }, { "SHUT_WR", SD_SEND }, { "SHUT_RDWR", SD_BOTH },
};

int64_t sys_const(const char *name) {
    for (size_t i = 0; i < sizeof constants / sizeof constants[0]; i++)
        if (strcmp(constants[i].name, name) == 0) return constants[i].value;
    return sys_error_of_name(name);
}
/* ---------------------------------------------------------------- ids */
int64_t sys_getpid(void) { return (int64_t)GetCurrentProcessId(); }
/* the process that made this one, from a snapshot of all of them */
int64_t sys_getppid(void) {
    HANDLE all = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (all == INVALID_HANDLE_VALUE) { errno = EIO; return -1; }
    PROCESSENTRY32 e;
    e.dwSize = sizeof e;
    DWORD me = GetCurrentProcessId();
    int64_t parent = -1;
    for (BOOL ok = Process32First(all, &e); ok; ok = Process32Next(all, &e))
        if (e.th32ProcessID == me) { parent = (int64_t)e.th32ParentProcessID; break; }
    CloseHandle(all);
    if (parent < 0) errno = ESRCH;
    return parent;
}

/* Windows names users and groups by SIDs, not numbers. The number of a user
   or a group here is the last part of its SID, its relative identifier, as
   Cygwin shows it (1001 is the first user a machine is given). Only the user
   of the process and the groups of its token can be asked for. */
static void *token_info(TOKEN_INFORMATION_CLASS what) {
    HANDLE token;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) { errno = EACCES; return NULL; }
    DWORD size = 0;
    GetTokenInformation(token, what, NULL, 0, &size);
    void *info = size ? malloc(size) : NULL;
    if (!info || !GetTokenInformation(token, what, info, size, &size)) {
        free(info);
        CloseHandle(token);
        errno = EACCES;
        return NULL;
    }
    CloseHandle(token);
    return info;
}
static int64_t rid_of(PSID sid) {
    return (int64_t)*GetSidSubAuthority(sid, (DWORD)(*GetSidSubAuthorityCount(sid) - 1));
}
int64_t sys_getuid(void) {
    TOKEN_USER *u = token_info(TokenUser);
    if (!u) return -1;
    int64_t id = rid_of(u->User.Sid);
    free(u);
    return id;
}
int64_t sys_geteuid(void) { return sys_getuid(); }
int64_t sys_getgid(void) {
    TOKEN_PRIMARY_GROUP *g = token_info(TokenPrimaryGroup);
    if (!g) return -1;
    int64_t id = rid_of(g->PrimaryGroup);
    free(g);
    return id;
}
int64_t sys_getegid(void) { return sys_getgid(); }
/* A process may become the user and group it is, and no other. */
int sys_setuid(int64_t uid) {
    int64_t me = sys_getuid();
    if (me < 0) return -1;
    if (uid != me) { errno = EPERM; return -1; }
    return 0;
}
int sys_setgid(int64_t gid) {
    int64_t me = sys_getgid();
    if (me < 0) return -1;
    if (gid != me) { errno = EPERM; return -1; }
    return 0;
}
/* the groups of the token, those it uses (enabled) */
int sys_getgroups(int64_t *out, int n) {
    TOKEN_GROUPS *g = token_info(TokenGroups);
    if (!g) return -1;
    int k = 0;
    for (DWORD i = 0; i < g->GroupCount; i++) {
        if (!(g->Groups[i].Attributes & SE_GROUP_ENABLED)) continue;
        if (k < n) out[k] = rid_of(g->Groups[i].Sid);
        k++;
    }
    free(g);
    if (n > 0 && k > n) { errno = EINVAL; return -1; }
    return k;
}
/* 0/1 directories, 2 NetBIOS computer name, 3 user, 4 DNS hostname. */
static WCHAR *config16(int what) {
    DWORD cap = 256;
    for (;;) {
        WCHAR *w = text_alloc((size_t)cap * sizeof *w);
        if (!w) return NULL;
        DWORD n = cap;
        BOOL ok = FALSE;
        switch (what) {
        case 0: n = GetWindowsDirectoryW(w, cap); ok = n > 0 && n < cap; break;
        case 1: n = GetSystemDirectoryW(w, cap); ok = n > 0 && n < cap; break;
        case 2: ok = GetComputerNameW(w, &n); break;
        case 3: ok = GetUserNameW(w, &n); break;
        case 4: ok = GetComputerNameExW(ComputerNameDnsHostname, w, &n); break;
        default: free(w); errno = EINVAL; return NULL;
        }
        if (ok) return w;
        DWORD e = GetLastError(); free(w);
        if (n >= cap && (what < 2 || e == ERROR_MORE_DATA || e == ERROR_BUFFER_OVERFLOW || e == ERROR_INSUFFICIENT_BUFFER)) {
            cap = n + 1; continue;
        }
        SetLastError(e); win_failed(NULL); return NULL;
    }
}
/* one of them, for the caller to free */
static char *config8(int what) {
    WCHAR *w = config16(what);
    char *bytes = w ? text8(w, wcslen(w), NULL) : NULL;
    free(w);
    return bytes;
}
static char *current_user(void) { return config8(3); }
char *sys_getlogin(void) { return current_user(); }
int64_t sys_getpgrp(void) { return fail(); }
int64_t sys_setsid(void) { return fail(); }
int sys_setpgid(int64_t pid, int64_t pgid) { (void)pid; (void)pgid; return fail(); }
/* The name of the system is "Windows"; its release is the version of
   Windows, as RtlGetVersion gives it (GetVersionEx gives what the program's
   manifest asks for), its version the build, and the machine that of the
   processor, not of this process: a 32-bit VM on 64-bit Windows says x86_64,
   as a 32-bit program does on Linux. */
char *sys_uname(void) {
    char *node = config8(4);
    if (!node) return NULL;
    typedef LONG (WINAPI *RtlGetVersionFn)(PRTL_OSVERSIONINFOW);
    RtlGetVersionFn get = (RtlGetVersionFn)(void (*)(void))GetProcAddress(GetModuleHandleA("ntdll.dll"), "RtlGetVersion");
    RTL_OSVERSIONINFOW v;
    memset(&v, 0, sizeof v);
    v.dwOSVersionInfoSize = sizeof v;
    if (get) get(&v);
    char release[32], version[32];
    snprintf(release, sizeof release, "%lu.%lu", (unsigned long)v.dwMajorVersion, (unsigned long)v.dwMinorVersion);
    snprintf(version, sizeof version, "%lu", (unsigned long)v.dwBuildNumber);
    SYSTEM_INFO si;
    GetNativeSystemInfo(&si);
    const char *machine = si.wProcessorArchitecture == PROCESSOR_ARCHITECTURE_AMD64 ? "x86_64"
                        : si.wProcessorArchitecture == PROCESSOR_ARCHITECTURE_ARM64 ? "aarch64"
                        : si.wProcessorArchitecture == PROCESSOR_ARCHITECTURE_INTEL ? "i686" : "unknown";
    const char *parts[5] = { "Windows", node, release, version, machine };
    size_t size = 1;
    for (int i = 0; i < 5; i++) size += strlen(parts[i]) + 1;
    char *packed = text_alloc(size);
    if (!packed) { free(node); return NULL; }
    size_t at = 0;
    for (int i = 0; i < 5; i++) {
        size_t k = strlen(parts[i]);
        memcpy(packed + at, parts[i], k);
        at += k;
        packed[at++] = 0;
    }
    packed[at] = 0;
    free(node);
    return packed;
}
/* The processor time of the children the process has waited for, which
   sys_waitpid adds to, in microseconds; table_lock's. */
static int64_t children_user = 0, children_sys = 0;
int sys_times(int64_t out[5]) {
    FILETIME creation, exited, kernel, user;
    if (!GetProcessTimes(GetCurrentProcess(), &creation, &exited, &kernel, &user)) { errno = EIO; return -1; }
    out[0] = (int64_t)GetTickCount64() * 1000;
    out[1] = of_filetime(user);
    out[2] = of_filetime(kernel);
    TABLE_HOLD();
    out[3] = children_user;
    out[4] = children_sys;
    TABLE_LET_GO();
    return 0;
}
/* the variables, each NUL-terminated, then an empty one */
char *sys_environ(void) {
    WCHAR *block = GetEnvironmentStringsW();
    if (!block) { errno = ENOMEM; return NULL; }
    size_t units = 1;
    for (WCHAR *v = block; *v; v += wcslen(v) + 1) units += wcslen(v) + 1;
    char *out = units <= (SIZE_MAX - 2) / 3 ? text_alloc(units * 3 + 2) : NULL;
    if (!out) { FreeEnvironmentStringsW(block); errno = ENOMEM; return NULL; }
    size_t at = 0;
    for (WCHAR *v = block; *v; v += wcslen(v) + 1) {
        if (*v == L'=') continue;
        size_t n;
        char *part = text8(v, wcslen(v), &n);
        if (!part) { free(out); FreeEnvironmentStringsW(block); return NULL; }
        memcpy(out + at, part, n + 1); at += n + 1; free(part);
    }
    out[at] = out[at + 1] = 0;
    FreeEnvironmentStringsW(block);
    errno = 0;
    return out;
}
/* A terminal is a console of Windows: msvcrt's _isatty says so of NUL too,
   and of every other character device. */
static HANDLE console_of(int fd) {
    if (sock_of(fd)) return NULL;
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    DWORD mode;
    return h != INVALID_HANDLE_VALUE && GetConsoleMode(h, &mode) ? h : NULL;
}
/* the terminal is /dev/tty, which the layer opens as the console, CON */
char *sys_ctermid(void) { return text("/dev/tty"); }
char *sys_ttyname(int fd) {
    if (!console_of(fd)) { errno = ENOTTY; return NULL; }
    return text("/dev/tty");
}
int sys_isatty(int fd) { return console_of(fd) ? 1 : 0; }
/* The limits of sysconf, as Linux gives them where Windows has no answer of
   its own; -1 with the error cleared is "no limit", and an option Windows
   does not have (job control, saved ids) is -1 too. */
int64_t sys_sysconf(const char *name) {
    errno = 0;
    if (strcmp(name, "ARG_MAX") == 0) return 32767;   /* the command line of CreateProcess */
    if (strcmp(name, "CHILD_MAX") == 0) return -1;
    if (strcmp(name, "CLK_TCK") == 0) return 100;
    if (strcmp(name, "NGROUPS_MAX") == 0) return 65536;
    if (strcmp(name, "OPEN_MAX") == 0) return 2048;   /* the descriptors of msvcrt */
    if (strcmp(name, "STREAM_MAX") == 0) return _getmaxstdio();
    if (strcmp(name, "TZNAME_MAX") == 0) return -1;
    if (strcmp(name, "JOB_CONTROL") == 0) return -1;
    if (strcmp(name, "SAVED_IDS") == 0) return -1;
    if (strcmp(name, "VERSION") == 0) return 200809;
    if (strcmp(name, "PAGESIZE") == 0) {
        SYSTEM_INFO si;
        GetSystemInfo(&si);
        return (int64_t)si.dwPageSize;
    }
    errno = EINVAL;
    return -1;
}

/* What POSIX keeps of a descriptor of the C runtime and msvcrt does not:
   the status flags append, non-blocking and synchronous (which POSIX keeps
   with the open file, and which a duplicate gets a copy of here), and
   close-on-exec, which is the descriptor's own. The access mode is asked of
   Windows (access_of). crt_append is msvcrt's own append, which fopen's
   "a" asks for and msvcrt cannot be asked about: a fork's child opens the
   descriptor again with it. FD_OVERLAPPED is an end of a pipe that is
   overlapped (sys_pipe_kept). A descriptor's are one word, an atomic. */
#define FD_TABLE 2048
enum { FD_APPEND = 1, FD_NONBLOCKING = 2, FD_SYNC = 4, FD_CLOSE_ON_EXEC = 8, FD_CRT_APPEND = 16, FD_OVERLAPPED = 32 };
static int fd_flags[FD_TABLE];
/* an atomic too: which giving of its number a descriptor is (sys_win.h) */
static unsigned fd_given[FD_TABLE];
static int flags_of(int fd) { return fd >= 0 && fd < FD_TABLE ? __atomic_load_n(&fd_flags[fd], __ATOMIC_SEQ_CST) : 0; }
static void end_forgets(int fd);
static void set_flags(int fd, int flags) {
    if (fd < 0 || fd >= FD_TABLE) return;
    end_forgets(fd);
    __atomic_store_n(&fd_flags[fd], flags, __ATOMIC_SEQ_CST);
    __atomic_store_n(&fd_given[fd], next_given(), __ATOMIC_SEQ_CST);
}
SOCKET sys_win_socket(int fd) { Sock *s = sock_of(fd); return s ? s->s : INVALID_SOCKET; }
unsigned sys_win_given(int fd) {
    Sock *s = sock_of(fd);
    return s ? s->given : fd >= 0 && fd < FD_TABLE ? __atomic_load_n(&fd_given[fd], __ATOMIC_SEQ_CST) : 0;
}
int sys_win_errno(DWORD e) { return errno_of_win(e); }
/* of these flags of fd, exactly those set */
static void change_flags(int fd, int these, int set) {
    int was = flags_of(fd);
    if (fd < 0 || fd >= FD_TABLE) return;
    while (!__atomic_compare_exchange_n(&fd_flags[fd], &was, (was & ~these) | set, 0, __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST)) { }
}
/* NtQueryInformationFile: 0 where it answered */
static LONG handle_says(HANDLE h, void *what, ULONG size, int class) {
    typedef LONG (WINAPI *QueryFn)(HANDLE, void *, void *, ULONG, int);
    static QueryFn found = NULL;   /* the same whichever thread looks for it */
    QueryFn query = __atomic_load_n(&found, __ATOMIC_RELAXED);
    if (!query) {
        query = (QueryFn)(void (*)(void))GetProcAddress(GetModuleHandleA("ntdll.dll"), "NtQueryInformationFile");
        __atomic_store_n(&found, query, __ATOMIC_RELAXED);
    }
    struct { void *status; ULONG_PTR information; } io;
    return query ? query(h, &io, what, size, class) : -1;
}
/* the access of a handle, O_RDONLY, O_WRONLY or O_RDWR, from the rights it
   was opened with (FileAccessInformation) */
static int access_of(HANDLE h) {
    ACCESS_MASK mask = 0;
    if (handle_says(h, &mask, sizeof mask, 8) != 0) return 2;
    int r = (mask & FILE_READ_DATA) != 0, w = (mask & (FILE_WRITE_DATA | FILE_APPEND_DATA)) != 0;
    return r && w ? 2 : w ? 1 : 0;
}

/* The ends of pipes, consoles and lines. Windows lets one call at a time at a
   handle that is not overlapped. What else is asked of it waits until that
   call is over, which for a read of a pipe is when somebody writes, and who
   waits so cannot go on with anything else. So a thread has the end before it
   asks, and who finds it taken goes away and asks again later. That holds for

     a read, a write, PeekNamedPipe, a pipe's state and its room (GetNamed-,
     SetNamedPipeHandleState, FilePipeLocalInformation), the mode of the handle
     (FileModeInformation), a line's settings (GetCommState), and the calls of
     files -- a size, a position, FlushFileBuffers -- which are made for files
     on disk alone;

   and not for what waits for nobody: GetFileType, the access (access_of), a
   console's mode and its events, a duplicate, a comparison, ReOpenFile. To
   close the last handle waits as well: a fiber's call is called off before
   (IO_CLOSE).

   An End is what the system has one lock for, which is not a descriptor: a
   duplicate is the same, as the standard error often is of the standard
   output, and the two ways of an end that is open for both have one lock too.
   So where a program uses both, nobody waits in a read of it: it is looked
   into every 10 ms, and a write comes in between. A standard stream that is
   open for both, as some programs start their children, has the use of its
   name alone, unless another of the three is the same end, or until it is seen
   to have the other use. */
struct End {
    SRWLOCK lock;      /* held for as long as a question takes that waits for nobody */
    int taken;         /* a thread is in a call of it that may wait: set under the lock */
    int fds;           /* how many descriptors are it; ends_lock's, as fd_end is */
    int both, uses;    /* a pipe's that is open for both; what it is used for: 1 to be read, 2 to be written */
};
enum { ENDS = FD_TABLE + 256 };       /* (one that is closed is there until its call is over) */
static End ends[ENDS];
static int fd_end[FD_TABLE];          /* 0: not looked at yet; -1: none, a file on disk; else which, and 1 */
static SRWLOCK ends_lock = SRWLOCK_INIT;
static void end_forgets(int fd) {
    AcquireSRWLockExclusive(&ends_lock);
    if (fd_end[fd] > 0) ends[fd_end[fd] - 1].fds--;
    __atomic_store_n(&fd_end[fd], 0, __ATOMIC_SEQ_CST);
    ReleaseSRWLockExclusive(&ends_lock);
}
static BOOL same_object(HANDLE a, HANDLE b) {
    typedef BOOL (WINAPI *SameFn)(HANDLE, HANDLE);   /* (Windows 10) */
    static SameFn found = NULL;
    SameFn same = __atomic_load_n(&found, __ATOMIC_RELAXED);
    if (!same) {
        same = (SameFn)(void (*)(void))GetProcAddress(GetModuleHandleA("kernelbase.dll"), "CompareObjectHandles");
        if (!same) return FALSE;
        __atomic_store_n(&found, same, __ATOMIC_RELAXED);
    }
    return same(a, b);
}
/* the end that fd is, or NULL where none is taken for it */
static End *end_of(int fd) {
    if (fd < 0 || fd >= FD_TABLE || (flags_of(fd) & FD_OVERLAPPED)) return NULL;
    int at = __atomic_load_n(&fd_end[fd], __ATOMIC_SEQ_CST), kept = errno;
    if (at == 0) {
        HANDLE h = (HANDLE)_get_osfhandle(fd);
        DWORD type = h == INVALID_HANDLE_VALUE ? FILE_TYPE_UNKNOWN : GetFileType(h);
        if (h == INVALID_HANDLE_VALUE) { errno = kept; return NULL; }
        AcquireSRWLockExclusive(&ends_lock);
        at = type == FILE_TYPE_DISK ? -1 : fd_end[fd];
        int uses = fd > 2 ? 3 : 0;
        for (int o = 0; o < 3 && fd < 3; o++)
            if (same_object(h, (HANDLE)_get_osfhandle(o))) uses |= o ? 2 : 1;
        for (int o = 0; o < FD_TABLE && !at; o++)
            if (fd_end[o] > 0 && same_object(h, (HANDLE)_get_osfhandle(o))) at = fd_end[o];
        for (int i = 0; i < ENDS && !at; i++) {
            End *e = ends + i;
            if (e->fds || __atomic_load_n(&e->taken, __ATOMIC_SEQ_CST)) continue;
            e->uses = 0;
            e->both = type == FILE_TYPE_PIPE && access_of(h) == 2;
            at = i + 1;
        }
        if (at > 0 && !fd_end[fd]) {
            ends[at - 1].fds++;
            __atomic_or_fetch(&ends[at - 1].uses, uses, __ATOMIC_SEQ_CST);
        }
        __atomic_store_n(&fd_end[fd], at, __ATOMIC_SEQ_CST);
        ReleaseSRWLockExclusive(&ends_lock);
        errno = kept;
    }
    return at > 0 ? ends + at - 1 : NULL;
}
/* who found an end taken comes again, the i-th time: most calls are short */
static void comes_again(int i) { if (i < 64) SwitchToThread(); else Sleep(10); }
/* fd's end is the caller's for a question, until lets_end, with *of NULL where
   there is nothing to have; 0 where a thread is in a call of it */
static int has_end(int fd, End **of) {
    End *e = *of = end_of(fd);
    if (!e) return 1;
    AcquireSRWLockExclusive(&e->lock);
    if (!__atomic_load_n(&e->taken, __ATOMIC_SEQ_CST)) return 1;
    ReleaseSRWLockExclusive(&e->lock);
    return 0;
}
static void lets_end(End *e) { if (e) ReleaseSRWLockExclusive(&e->lock); }
int sys_win_takes(int fd, int write) {
    End *e;
    int has = has_end(fd, &e);
    if (!e) return -1;
    __atomic_or_fetch(&e->uses, write ? 2 : 1, __ATOMIC_SEQ_CST);
    if (!has) return 0;
    __atomic_store_n(&e->taken, 1, __ATOMIC_SEQ_CST);
    lets_end(e);
    return (int)(e - ends) + 1;
}
void sys_win_lets(int taken) { if (taken > 0) __atomic_store_n(&ends[taken - 1].taken, 0, __ATOMIC_SEQ_CST); }
int sys_win_looks(int fd) {
    End *e = end_of(fd);
    return e && e->both && __atomic_load_n(&e->uses, __ATOMIC_SEQ_CST) == 3;
}
/* a pipe's mode. Windows refuses one that is not to wait while the pipe holds
   something, and so where a thread is in a write to it */
static int pipe_mode(int fd, HANDLE h, DWORD mode) {
    End *e;
    if (!has_end(fd, &e)) { SetLastError(ERROR_PIPE_BUSY); return win_failed(NULL); }
    int r = SetNamedPipeHandleState(h, &mode, NULL, NULL) ? 0 : win_failed(NULL);
    lets_end(e);
    return r;
}

/* Whether a path is a device's: NUL, CON or a serial port, by whatever name
   (nul, a directory's NUL, \\.\NUL). Windows makes \\.\NAME of it, and so
   of a file of a drive given that way, \\.\C:\x, which is none. The
   errors of what was asked before are kept. */
static int is_device(const char *path) {
    int kept = errno;
    DWORD e = GetLastError();
    WCHAR *w = path16(path), *full = w ? full_path16(w) : NULL;
    int device = full && wcsncmp(full, L"\\\\.\\", 4) == 0 && full[4] && !(full[5] == L':' && full[6] == L'\\');
    free(w); free(full);
    errno = kept; SetLastError(e);
    return device;
}
/* open, with the flags of Linux (sys_const): the file is opened with
   CreateFile, shared for removal (open_existing), and given to msvcrt as a
   descriptor, in binary mode, because a stream of the library counts bytes.
   A new file is read-only when its mode, less the umask, does not let the
   owner write; the descriptor that makes it may still write, as on POSIX,
   and a file that exists keeps its mode. A directory opens for reading. */
static int open_fd(const char *path, int flags, int mode, int crt_append) {
    path = native(path);
    int access = flags & 3, create = (flags & 0100) != 0, exclusive = (flags & 0200) != 0;
    int truncate = (flags & 01000) != 0, append = (flags & 02000) != 0;
    DWORD a = path_attributes(path);
    HANDLE h;
    if (a != INVALID_FILE_ATTRIBUTES && (a & FILE_ATTRIBUTE_DIRECTORY)) {
        if (create && exclusive) { errno = EEXIST; return -1; }
        if (access != 0 || truncate) { errno = EISDIR; return -1; }
        h = open_existing(path, GENERIC_READ, 1);
    } else {
        DWORD want = access == 0 ? GENERIC_READ : access == 1 ? GENERIC_WRITE : GENERIC_READ | GENERIC_WRITE;
        DWORD disposition, attributes = FILE_ATTRIBUTE_NORMAL;
        /* a device is there, though \\.\NUL has no attributes, and has
           nothing to truncate, which Windows refuses, and no end to append
           at, which msvcrt seeks on the console in vain */
        int device = (a == INVALID_FILE_ATTRIBUTES || truncate || append) && is_device(path);
        if (device) append = crt_append = 0;
        if (device || a != INVALID_FILE_ATTRIBUTES) {
            if (create && exclusive) { errno = EEXIST; return -1; }
            disposition = truncate && !device ? TRUNCATE_EXISTING : OPEN_EXISTING;
        } else {
            if (!create) return win_failed(path);
            disposition = CREATE_NEW;
            if (!((mode & ~__atomic_load_n(&creation_mask, __ATOMIC_SEQ_CST)) & 0200)) attributes = FILE_ATTRIBUTE_READONLY;
        }
        h = path_create_file(path, want, SHARE_ALL, NULL, disposition, attributes, NULL);
    }
    if (h == INVALID_HANDLE_VALUE) return win_failed(path);
    int fd = _open_osfhandle((intptr_t)h, _O_BINARY | (crt_append ? _O_APPEND : 0) |
                             (access == 0 ? _O_RDONLY : access == 1 ? _O_WRONLY : _O_RDWR));
    if (fd < 0) { CloseHandle(h); return -1; }
    /* append is this layer's (sys_write_fd), so that fcntl can turn it off */
    set_flags(fd, (append && !crt_append ? FD_APPEND : 0) | ((flags & 04000) ? FD_NONBLOCKING : 0) |
                  ((flags & 04010000) == 04010000 ? FD_SYNC : 0) | (crt_append ? FD_CRT_APPEND : 0));
    return fd;
}
int sys_openf(const char *path, int flags, int mode) { return open_fd(path, flags, mode, 0); }
int sys_openf_now(const char *path, int flags, int mode) { return sys_openf(path, flags, mode); }   /* (a pipe of a name has its other end, or is not there) */
int sys_open_file_now(const char *path, int mode) { return sys_open_file(path, mode); }
/* fopen for the core (TextIO, BinIO, the loader): a descriptor of sys_openf
   and a stream on it, so that the paths and sharing are those above. The
   error is left in errno, where the core looks for it. */
FILE *sys_fopen(const char *path, const char *mode) {
    int flags = mode[0] == 'r' ? 0 : mode[0] == 'w' ? 1 | 0100 | 01000 : 1 | 0100 | 02000;
    if (strchr(mode, '+')) flags = (flags & ~3) | 2;
    int fd = open_fd(path, flags, 0666, mode[0] == 'a');
    if (fd < 0) return NULL;
    FILE *f = _fdopen(fd, mode);
    if (!f) { int e = errno; _close(fd); errno = e; }
    return f;
}
int sys_open_flags(int mode) {
    static const int flags[] = {0, 1 | 0100 | 01000, 1 | 0100 | 02000, 2 | 0100, 2, 1};
    return flags[mode];
}
int sys_open_file(const char *path, int mode) {
    int fd = open_fd(path, sys_open_flags(mode), 0666, mode == SYS_OPEN_APPEND);
    if (fd >= 0 && mode == SYS_OPEN_APPEND) { int e = errno; (void)sys_lseek_fd(fd, 0, SEEK_END); errno = e; }
    return fd;
}
int64_t sys_write_file(int fd, const char *buf, int64_t n) { return sys_write_fd(fd, buf, n); }
/* msvcrt buffers nothing for a console */
int sys_out_mode(int fd) { return sys_isatty(fd) ? SYS_OUT_WRITES : SYS_OUT_BLOCKS; }
/* fflush leaves an input stream as it is, or empties it (msvcrt), and seeks
   in neither. A seek to where the stream is empties nothing where its
   buffer holds that place (the UCRT), so it goes by the end. */
void sys_stdin_back(void) {
    int e = errno;
    if (sys_lseek_fd(0, 0, SEEK_CUR) >= 0) {
        __int64 at = _ftelli64(stdin);
        if (at >= 0 && _fseeki64(stdin, 0, SEEK_END) == 0) (void)_fseeki64(stdin, at, SEEK_SET);
    }
    errno = e;
}
static void drop_locks(int fd);
int sys_close_fd(int fd) {
    Sock *s = sock_of(fd);
    if (s) {
        table_look(&socks, fd - SOCKET_BASE, 1);
        int r = closesocket(s->s) == 0 ? 0 : wsa_failed();
        free(s);
        return r;
    }
    drop_locks(fd);
    if (fd >= 0 && fd < FD_TABLE) end_forgets(fd);
    return _close(fd) == 0 ? 0 : -1;
}
/* A socket is duplicated as Winsock hands a socket to another process,
   here to this one. */
int sys_dup(int fd) {
    Sock *s = sock_of(fd);
    if (s) {
        WSAPROTOCOL_INFOW info;
        int nonblocking = s->nonblocking;
        if (WSADuplicateSocketW(s->s, GetCurrentProcessId(), &info) != 0) return wsa_failed();
        SOCKET copy = WSASocketW(FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, &info, 0,
                                 WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
        if (copy == INVALID_SOCKET) return wsa_failed();
        int r = new_sock(copy);
        if (r >= 0) sock_of(r)->nonblocking = nonblocking;
        return r;
    }
    int r = _dup(fd);
    if (r < 0) return -1;
    set_flags(r, flags_of(fd) & ~FD_CLOSE_ON_EXEC);
    return r;
}
/* A socket cannot take the number of a descriptor of the C runtime, nor
   the other way round. */
int sys_dup2(int fd, int to) {
    if (sock_of(fd) || sock_of(to)) { errno = EBADF; return -1; }
    if (_dup2(fd, to) != 0) return -1;
    if (fd != to) drop_locks(to);      /* with the file that was there */
    if (fd != to) set_flags(to, flags_of(fd) & ~FD_CLOSE_ON_EXEC);
    return to;
}
/* A pipe's handles are not inherited by the programs this one starts
   unless it hands them on (M7). */
int sys_pipe(int out[2]) {
    if (_pipe(out, 65536, _O_BINARY | _O_NOINHERIT) != 0) return -1;
    set_flags(out[0], 0);
    set_flags(out[1], 0);
    return 0;
}
/* The ends kept are overlapped, so that a thread can ask for a read or a
   write and hear of its end later (io_win.c), which no end of _pipe's can
   be: it takes a pipe with a name. The others are as _pipe makes them, for a
   child, whose C library cannot use one that is overlapped. */
int sys_pipe_kept(int out[2], int kept) {
    HANDLE ends[2] = { INVALID_HANDLE_VALUE, INVALID_HANDLE_VALUE };
    WCHAR name[64];
    for (int tries = 0; ends[0] == INVALID_HANDLE_VALUE; tries++) {
        swprintf(name, sizeof name / sizeof *name, L"\\\\.\\pipe\\rune-%lu-%08lx", (unsigned long)GetCurrentProcessId(),
                 (unsigned long)next_random());
        ends[0] = CreateNamedPipeW(name, PIPE_ACCESS_INBOUND | FILE_FLAG_FIRST_PIPE_INSTANCE | ((kept & 1) ? FILE_FLAG_OVERLAPPED : 0),
                                   PIPE_TYPE_BYTE | PIPE_REJECT_REMOTE_CLIENTS, 1, 65536, 65536, 0, NULL);
        if (ends[0] == INVALID_HANDLE_VALUE && tries == 16) return win_failed(NULL);
    }
    ends[1] = CreateFileW(name, GENERIC_WRITE, 0, NULL, OPEN_EXISTING, (kept & 2) ? FILE_FLAG_OVERLAPPED : 0, NULL);
    if (ends[1] == INVALID_HANDLE_VALUE) { win_failed(NULL); CloseHandle(ends[0]); return -1; }
    for (int i = 0; i < 2; i++) {
        out[i] = _open_osfhandle((intptr_t)ends[i], _O_BINARY | _O_NOINHERIT | (i ? _O_WRONLY : _O_RDONLY));
        if (out[i] < 0) {
            CloseHandle(ends[1]);
            if (i) _close(out[0]); else CloseHandle(ends[0]);
            errno = EMFILE;
            return -1;
        }
        set_flags(out[i], (kept & (1 << i)) ? FD_OVERLAPPED : 0);
    }
    return 0;
}
/* a ReadFile or a WriteFile that waits until it is over, also on a handle
   that is overlapped */
static BOOL transfer(int fd, HANDLE h, char *buf, DWORD n, DWORD *went, int write) {
    OVERLAPPED o, *at = (flags_of(fd) & FD_OVERLAPPED) ? &o : NULL;
    memset(&o, 0, sizeof o);
    if (at && !(o.hEvent = CreateEventW(NULL, TRUE, FALSE, NULL))) return FALSE;
    BOOL ok = write ? WriteFile(h, buf, n, went, at) : ReadFile(h, buf, n, went, at);
    if (!at) return ok;
    if (ok || GetLastError() == ERROR_IO_PENDING) ok = GetOverlappedResult(h, at, went, TRUE);
    DWORD e = GetLastError();
    CloseHandle(o.hEvent);
    SetLastError(e);
    return ok;
}

/* what a pipe holds, at most n bytes: 0 at its end, EAGAIN where that is
   nothing, or where a thread is in a call of it */
int64_t sys_win_there(int fd, char *buf, int64_t n) {
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    DWORD avail = 0, got = 0;
    End *e;
    errno = EAGAIN;
    if (!has_end(fd, &e)) return -1;
    BOOL ok = PeekNamedPipe(h, NULL, 0, NULL, &avail, NULL);
    if (ok && avail) ok = transfer(fd, h, buf, (int64_t)avail < n ? avail : (DWORD)n, &got, 0);
    DWORD error = ok ? 0 : GetLastError();
    lets_end(e);
    if (ok && !avail) return -1;
    errno = ok || error == ERROR_BROKEN_PIPE ? 0 : errno_of_win(error);
    return errno ? -1 : (int64_t)got;
}
/* the end of a file is 0 bytes with the error cleared, as on POSIX */
/* A pipe that does not block and has nothing in it says EAGAIN; one whose
   writer has gone says the end. A console's read that Ctrl-C ended, where
   the interrupt is caught, says EINTR, so that the VM raises it there and
   does not take it for the end (docs/runtime.md, Interrupts). */
int64_t sys_read_fd(int fd, char *buf, int64_t n, const volatile int *interrupt) {
    errno = 0;
    if (sock_of(fd)) return sys_recv(fd, buf, n, 0);
    if ((flags_of(fd) & FD_NONBLOCKING) && n > 0) {
        HANDLE h = (HANDLE)_get_osfhandle(fd);
        if (h != INVALID_HANDLE_VALUE && GetFileType(h) == FILE_TYPE_PIPE) return sys_win_there(fd, buf, n);
    }
    int taken;
    while (sys_win_looks(fd) && n > 0) {
        int64_t r = sys_win_there(fd, buf, n);
        if (r >= 0 || errno != EAGAIN) return r;
        if (interrupted(interrupt)) { errno = EINTR; return -1; }
        Sleep(10);
    }
    for (int i = 0; (taken = sys_win_takes(fd, 0)) == 0; i++) {
        if (interrupted(interrupt)) { errno = EINTR; return -1; }
        comes_again(i);
    }
    if (flags_of(fd) & FD_OVERLAPPED) {
        DWORD got = 0;
        if (transfer(fd, (HANDLE)_get_osfhandle(fd), buf, (DWORD)(n > 0x7fffffff ? 0x7fffffff : n), &got, 0)) return got;
        return GetLastError() == ERROR_BROKEN_PIPE ? 0 : win_failed(NULL);
    }
    int r = _read(fd, buf, (unsigned)(n > 0x7fffffff ? 0x7fffffff : n));
    int e = r < 0 ? errno : 0;
    sys_win_lets(taken);
    if (r <= 0 && interrupt && sys_isatty(fd)) {
        /* the handler runs on a thread of its own, which may come after
           the read it ended */
        for (int i = 0; i < 20 && !interrupted(interrupt); i++) Sleep(5);
        if (interrupted(interrupt)) { errno = EINTR; return -1; }
    }
    errno = e;
    return r < 0 ? -1 : r;
}
/* A write at the end of a file, wherever that is by then: a seek and a write
   are two, and another process may write between them. */
static int append(HANDLE h, const char *buf, DWORD n) {
    OVERLAPPED at;
    DWORD written = 0;
    memset(&at, 0, sizeof at);
    at.Offset = at.OffsetHigh = 0xFFFFFFFF;
    return WriteFile(h, buf, n, &written, &at) ? (int)written : win_failed(NULL);
}
/* O_APPEND: every write goes to the end; O_SYNC: every write is on the
   disk before it returns. */
int64_t sys_write_fd(int fd, const char *buf, int64_t n) {
    if (sock_of(fd)) return sys_send(fd, buf, n, 0);
    int f = flags_of(fd);
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if ((f & (FD_NONBLOCKING | FD_OVERLAPPED)) && h != INVALID_HANDLE_VALUE && GetFileType(h) == FILE_TYPE_PIPE) {
        DWORD written = 0;
        End *e;
        if (!has_end(fd, &e)) { errno = EAGAIN; return -1; }
        BOOL ok = transfer(fd, h, (char *)(uintptr_t)buf, (DWORD)(n > 0x7fffffff ? 0x7fffffff : n), &written, 1);
        DWORD error = GetLastError();
        lets_end(e);
        if (!ok) {
            errno = error == ERROR_NO_DATA && (f & FD_NONBLOCKING) ? EAGAIN : errno_of_win(error);
            return -1;
        }
        /* PIPE_NOWAIT byte pipes may succeed with zero bytes when the
           requested write cannot fit. That is backpressure, not EOF. */
        if (n > 0 && written == 0) { errno = EAGAIN; return -1; }
        return written;
    }
    int taken;
    for (int i = 0; (taken = sys_win_takes(fd, 1)) == 0; i++) comes_again(i);
    int at_end = (f & FD_APPEND) && GetFileType(h) == FILE_TYPE_DISK;
    unsigned some = (unsigned)(n > 0x7fffffff ? 0x7fffffff : n);
    int r = at_end ? append(h, buf, some) : _write(fd, buf, some);
    /* msvcrt has no errno for a pipe whose reader is gone (ERROR_NO_DATA) */
    int e = r >= 0 ? 0 : at_end ? errno : _doserrno == ERROR_NO_DATA || _doserrno == ERROR_BROKEN_PIPE ? EPIPE : errno;
    sys_win_lets(taken);
    if (r < 0) { errno = e; return -1; }
    if ((f & FD_SYNC) && GetFileType(h) == FILE_TYPE_DISK) _commit(fd);
    return r;
}
/* ReadFile and WriteFile take an offset, and leave the handle's position
   after what went: it is put back. Another thread that reads or writes by
   the position meanwhile is not served right. */
static int64_t at_offset(int fd, char *buf, int64_t n, int64_t offset, int write) {
    if (sock_of(fd)) { errno = ESPIPE; return -1; }
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    if (GetFileType(h) != FILE_TYPE_DISK) { errno = ESPIPE; return -1; }
    if (offset < 0 || n < 0) { errno = EINVAL; return -1; }
    LARGE_INTEGER none, was;
    none.QuadPart = 0;
    if (!SetFilePointerEx(h, none, &was, FILE_CURRENT)) return win_failed(NULL);
    OVERLAPPED at;
    memset(&at, 0, sizeof at);
    at.Offset = (DWORD)(offset & 0xFFFFFFFF);
    at.OffsetHigh = (DWORD)(offset >> 32);
    DWORD went = 0, want = (DWORD)(n > 0x7fffffff ? 0x7fffffff : n);
    BOOL ok = write ? WriteFile(h, buf, want, &went, &at) : ReadFile(h, buf, want, &went, &at);
    DWORD error = ok ? 0 : GetLastError();
    SetFilePointerEx(h, was, NULL, FILE_BEGIN);
    if (!ok && error == ERROR_HANDLE_EOF) return 0;
    if (!ok) { errno = errno_of_win(error); return -1; }
    return went;
}
int64_t sys_try_fd(int fd, char *buf, int64_t n, int write) {
    (void)fd; (void)buf; (void)n; (void)write; errno = ENOSYS; return -1;
}
/* whether a pipe has room nothing says (ready_now) */
int sys_fd_tells(int fd) { return !sock_of(fd) && sys_desc_kind(fd) == 4 ? 1 : 3; }
int64_t sys_pread_fd(int fd, char *buf, int64_t n, int64_t offset) { return at_offset(fd, buf, n, offset, 0); }
int64_t sys_pwrite_fd(int fd, const char *buf, int64_t n, int64_t offset) {
    int64_t r = at_offset(fd, (char *)buf, n, offset, 1);
    if (r >= 0 && (flags_of(fd) & FD_SYNC)) _commit(fd);
    return r;
}
int64_t sys_lseek_fd(int fd, int64_t offset, int whence) {
    if (sock_of(fd)) { errno = ESPIPE; return -1; }
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    /* msvcrt seeks on a pipe or a device without complaint */
    if (GetFileType(h) != FILE_TYPE_DISK) { errno = ESPIPE; return -1; }
    __int64 r = _lseeki64(fd, offset, whence);
    return r < 0 ? -1 : (int64_t)r;
}
/* what is no file on disk has nothing to be written through: Windows would
   wait until a pipe is read */
static int on_disk(int fd) {
    HANDLE h = sock_of(fd) ? INVALID_HANDLE_VALUE : (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE && !sock_of(fd)) { errno = EBADF; return 0; }
    if (h != INVALID_HANDLE_VALUE && GetFileType(h) == FILE_TYPE_DISK) return 1;
    errno = EINVAL;
    return 0;
}
int sys_fsync(int fd) {
    if (!on_disk(fd)) return -1;
    return _commit(fd) == 0 ? 0 : -1;
}
/* The commands of fcntl, as Linux numbers them (sys_const). A socket is
   read and written (O_RDWR), and blocks or not as FIONBIO last said. */
static int fcntl_fd(int fd, int command, int argument) {
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    int f = flags_of(fd);
    if (h == INVALID_HANDLE_VALUE || fd >= FD_TABLE) { errno = EBADF; return -1; }
    switch (command) {
    case 0: {                                                    /* F_DUPFD */
        if (argument < 0 || argument >= FD_TABLE) { errno = EINVAL; return -1; }
        for (int to = argument; to < FD_TABLE; to++)
            if ((HANDLE)_get_osfhandle(to) == INVALID_HANDLE_VALUE) return sys_dup2(fd, to);
        errno = EMFILE;
        return -1;
    }
    case 1: return (f & FD_CLOSE_ON_EXEC) != 0;                  /* F_GETFD */
    case 2:                                                      /* F_SETFD */
        change_flags(fd, FD_CLOSE_ON_EXEC, (argument & 1) ? FD_CLOSE_ON_EXEC : 0);
        return 0;
    case 3:                                                      /* F_GETFL */
        return access_of(h) | ((f & FD_APPEND) ? 02000 : 0) | ((f & FD_NONBLOCKING) ? 04000 : 0) | ((f & FD_SYNC) ? 04010000 : 0);
    case 4:                                                      /* F_SETFL */
        if (GetFileType(h) == FILE_TYPE_PIPE && access_of(h) != 0) {
            if (pipe_mode(fd, h, (argument & 04000) ? PIPE_NOWAIT : PIPE_WAIT) < 0) return -1;
        }
        change_flags(fd, FD_APPEND | FD_NONBLOCKING,
                     ((argument & 02000) ? FD_APPEND : 0) | ((argument & 04000) ? FD_NONBLOCKING : 0));
        return 0;
    default: errno = EINVAL; return -1;
    }
}
int sys_fcntl(int fd, int command, int argument) {
    Sock *s = sock_of(fd);
    if (!s) return fcntl_fd(fd, command, argument);
    switch (command) {
    case 1: return s->cloexec;                                   /* F_GETFD */
    case 2: s->cloexec = argument & 1; return 0;                 /* F_SETFD */
    case 3: return 2 | (s->nonblocking ? 04000 : 0);             /* F_GETFL */
    case 4: {                                                    /* F_SETFL */
        u_long on = (argument & 04000) != 0;
        if (ioctlsocket(s->s, FIONBIO, &on) != 0) return wsa_failed();
        s->nonblocking = (int)on;
        return 0;
    }
    default: errno = EINVAL; return -1;
    }
}
/* Locks. Windows locks a range of a file for a handle, and holds it
   against every other handle, the process's own too; POSIX locks it for
   the process, which its own locks never stop. So the process's locks are
   kept here, a new lock of the process replaces its old ones where they
   meet, and F_GETLK looks here before it asks Windows, with a handle of
   its own, whether another process holds the range. A lock that is split
   by an unlock is taken again for what is left, and one that a new lock was
   to replace, where Windows refuses the new one. */
typedef struct { DWORD volume, high, low; } FileId;
typedef struct { int used, fd, type; int64_t start, end; FileId file; } Lock;   /* [start, end) */
#define LOCKS 256
static int file_id(HANDLE h, FileId *id) {
    BY_HANDLE_FILE_INFORMATION bi;
    if (!GetFileInformationByHandle(h, &bi)) return win_failed(NULL);
    *id = (FileId){ bi.dwVolumeSerialNumber, bi.nFileIndexHigh, bi.nFileIndexLow };
    return 0;
}
static Lock locks[LOCKS];   /* table_lock's */
static int lock_range(HANDLE h, int type, int64_t start, int64_t end, int wait) {
    OVERLAPPED o;
    memset(&o, 0, sizeof o);
    o.Offset = (DWORD)start;
    o.OffsetHigh = (DWORD)((uint64_t)start >> 32);
    uint64_t n = (uint64_t)(end - start);
    DWORD flags = (type == 1 ? LOCKFILE_EXCLUSIVE_LOCK : 0) | (wait ? 0 : LOCKFILE_FAIL_IMMEDIATELY);
    return LockFileEx(h, flags, 0, (DWORD)n, (DWORD)(n >> 32), &o) ? 0 : -1;
}
static void unlock_range(HANDLE h, int64_t start, int64_t end) {
    OVERLAPPED o;
    memset(&o, 0, sizeof o);
    o.Offset = (DWORD)start;
    o.OffsetHigh = (DWORD)((uint64_t)start >> 32);
    uint64_t n = (uint64_t)(end - start);
    UnlockFileEx(h, 0, (DWORD)n, (DWORD)(n >> 32), &o);
}
/* whether the table can hold what is left of fd's locks without
   [start, end), and one more where a lock is to come */
static int has_room(int fd, int64_t start, int64_t end, int more) {
    int room = -more;
    TABLE_HOLD();
    for (int i = 0; i < LOCKS; i++) {
        const Lock *l = &locks[i];
        if (!l->used) room++;
        else if (l->fd == fd && l->end > start && l->start < end) room += 1 - (l->start < start) - (l->end > end);
    }
    TABLE_LET_GO();
    return room >= 0;
}
/* take the process's locks of fd off [start, end), keeping what is left:
   how many there were, and in gone what each had of the range */
static int release(int fd, HANDLE h, int64_t start, int64_t end, Lock gone[LOCKS]) {
    int n = 0;
    TABLE_HOLD();
    for (int i = 0; i < LOCKS; i++) {
        Lock *l = &locks[i];
        if (!l->used || l->fd != fd || l->end <= start || l->start >= end) continue;
        unlock_range(h, l->start, l->end);
        Lock keep = *l;
        l->used = 0;
        gone[n] = keep;
        if (gone[n].start < start) gone[n].start = start;
        if (gone[n].end > end) gone[n].end = end;
        n++;
        for (int side = 0; side < 2; side++) {
            int64_t s0 = side == 0 ? keep.start : end, e0 = side == 0 ? start : keep.end;
            if (s0 >= e0 || lock_range(h, keep.type, s0, e0, 0) != 0) continue;
            for (int j = 0; j < LOCKS; j++)
                if (!locks[j].used) { locks[j] = keep; locks[j].start = s0; locks[j].end = e0; locks[j].used = 1; break; }
        }
    }
    TABLE_LET_GO();
    return n;
}
static void drop_locks(int fd) {
    TABLE_HOLD();
    for (int i = 0; i < LOCKS; i++) if (locks[i].used && locks[i].fd == fd) locks[i].used = 0;
    TABLE_LET_GO();
}
/* a lock written down; 0 where there is no room */
static int keep_lock(Lock l) {
    int i = 0;
    TABLE_HOLD();
    while (i < LOCKS && locks[i].used) i++;
    if (i < LOCKS) locks[i] = l;
    TABLE_LET_GO();
    return i < LOCKS;
}
/* whether the process holds a lock of the file that meets [start, end) */
static int locked_here(FileId id, int64_t start, int64_t end) {
    int held = 0;
    TABLE_HOLD();
    for (int i = 0; i < LOCKS; i++)
        held |= locks[i].used && locks[i].end > start && locks[i].start < end && locks[i].file.volume == id.volume &&
                locks[i].file.high == id.high && locks[i].file.low == id.low;
    TABLE_LET_GO();
    return held;
}
/* sys_lock, or for F_SETLKW -2 where that would wait and is not to, and out the
   range from the file's start on */
static int set_lock(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5], int waits,
                    const volatile int *cut) {
    if (!on_disk(fd)) return -1;
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    int64_t base = 0;
    if (whence == 1) base = _lseeki64(fd, 0, SEEK_CUR);
    else if (whence == 2) {
        LARGE_INTEGER size;
        if (!GetFileSizeEx(h, &size)) return win_failed(NULL);
        base = size.QuadPart;
    }
    int64_t from, to = INT64_MAX;
    if (__builtin_add_overflow(base, start, &from) || (length != 0 && __builtin_add_overflow(from, length, &to))) {
        errno = EOVERFLOW;
        return -1;
    }
    if (length < 0) { int64_t end = from; from = to; to = end; }
    FileId id;
    if (file_id(h, &id) != 0) return -1;
    if (from < 0 || to < from) { errno = EINVAL; return -1; }
    out[0] = type; out[1] = whence; out[2] = start; out[3] = length; out[4] = 0;
    if (command == 5) {                                          /* F_GETLK */
        out[0] = 2;                                              /* F_UNLCK */
        if (locked_here(id, from, to)) return 0;
        HANDLE probe = ReOpenFile(h, GENERIC_READ, SHARE_ALL, 0);
        if (probe == INVALID_HANDLE_VALUE) return win_failed(NULL);
        if (lock_range(probe, type, from, to, 0) == 0) unlock_range(probe, from, to);
        else out[0] = 1;                                         /* held by another process */
        CloseHandle(probe);
        return 0;
    }
    if (command != 6 && command != 7) { errno = EINVAL; return -1; }
    /* a read lock needs a descriptor open for reading, a write lock one open
       for writing, as POSIX has it; Windows locks for any handle */
    int access = access_of(h);
    if ((type == 0 && access == 1) || (type == 1 && access == 0)) { errno = EBADF; return -1; }
    if (!has_room(fd, from, to, type != 2)) { errno = ENOLCK; return -1; }
    if (type != 2 && cut && __atomic_load_n(cut, __ATOMIC_SEQ_CST)) { errno = EINTR; return -1; }
    Lock gone[LOCKS];
    int n = release(fd, h, from, to, gone);
    if (type == 2) return 0;                                     /* F_UNLCK */
    if (lock_range(h, type, from, to, command == 7 && waits) != 0) {
        DWORD e = GetLastError();
        for (int i = 0; i < n; i++)       /* as it was, unless another process was there first */
            if (lock_range(h, gone[i].type, gone[i].start, gone[i].end, 0) == 0) keep_lock(gone[i]);
        errno = e == ERROR_LOCK_VIOLATION || e == ERROR_IO_PENDING ? EAGAIN : e == ERROR_OPERATION_ABORTED ? EINTR : errno_of_win(e);
        if (command != 7 || waits || errno != EAGAIN) return -1;
        out[1] = 0; out[2] = from; out[3] = to == INT64_MAX ? 0 : to - from;
        return -2;
    }
    if (keep_lock((Lock){ 1, fd, type, from, to, id })) return 0;
    unlock_range(h, from, to);
    errno = ENOLCK;
    return -1;
}
int sys_lock(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5], const volatile int *cut) {
    return set_lock(fd, command, type, whence, start, length, out, 1, cut);
}
int sys_lock_now(int fd, int command, int type, int whence, int64_t start, int64_t length, int64_t out[5]) {
    return set_lock(fd, command, type, whence, start, length, out, 0, NULL);
}
/* The limits of pathconf, those of NTFS and of msvcrt; -1 is "no such
   property" (the options of synchronised, asynchronous and prioritised
   input and output, which Linux leaves undefined too). */
int sys_pathconf(const char *path, int fd, const char *name, int64_t *out) {
    errno = 0;
    path = native(path);
    if (path ? path_attributes(path) == INVALID_FILE_ATTRIBUTES
             : (!sock_of(fd) && (HANDLE)_get_osfhandle(fd) == INVALID_HANDLE_VALUE)) {
        if (path) return win_failed(path);
        errno = EBADF; return -1;
    }
    static const struct { const char *name; int64_t value; } limits[] = {
        { "LINK_MAX", 1024 }, { "MAX_CANON", 255 }, { "MAX_INPUT", 255 }, { "NAME_MAX", 255 },
        { "PATH_MAX", -1 }, { "PIPE_BUF", 4096 }, { "CHOWN_RESTRICTED", 1 }, { "NO_TRUNC", 1 },
        { "VDISABLE", 0 }, { "SYNC_IO", -1 }, { "ASYNC_IO", -1 }, { "PRIO_IO", -1 }, { "FILESIZEBITS", 64 },
    };
    for (size_t i = 0; i < sizeof limits / sizeof limits[0]; i++)
        if (strcmp(limits[i].name, name) == 0) { *out = limits[i].value; return 0; }
    errno = EINVAL;
    return -1;
}

/* The terminal: a console, of which the settings of POSIX that have a
   counterpart are its modes -- ECHO (echoing input), ICANON (reading by
   lines) and ISIG (^C ends the program) -- and the rest are what a
   terminal of Linux has. The control characters are Linux's, but for the
   end of the input, ^Z on Windows. Anything else is not a terminal. */
#define TERMINAL_NCCS 32
int sys_nccs(void) { return TERMINAL_NCCS; }
int sys_tcgetattr(int fd, int64_t *out) {
    HANDLE h = console_of(fd);
    DWORD mode;
    if (!h || !GetConsoleMode(h, &mode)) { errno = ENOTTY; return -1; }
    out[0] = 0400 | 02000;                                          /* ICRNL IXON */
    out[1] = 01;                                                    /* OPOST */
    out[2] = 060 | 0200;                                            /* CS8 CREAD */
    out[3] = ((mode & ENABLE_ECHO_INPUT) ? 010 | 020 | 040 : 0)     /* ECHO ECHOE ECHOK */
           | ((mode & ENABLE_LINE_INPUT) ? 02 : 0)                  /* ICANON */
           | ((mode & ENABLE_PROCESSED_INPUT) ? 01 : 0)             /* ISIG */
           | 0100000;                                               /* IEXTEN */
    out[4] = out[5] = 15;                                           /* B38400 */
    for (int i = 0; i < TERMINAL_NCCS; i++) out[6 + i] = 0;
    out[6 + 0] = 3;  out[6 + 1] = 28; out[6 + 2] = 127; out[6 + 3] = 21;   /* INTR QUIT ERASE KILL */
    out[6 + 4] = 26; out[6 + 5] = 0;  out[6 + 6] = 1;                      /* EOF TIME MIN */
    out[6 + 8] = 17; out[6 + 9] = 19; out[6 + 10] = 26;                    /* START STOP SUSP */
    return 0;
}
int sys_tcsetattr(int fd, int action, const int64_t *in, int drained) {
    (void)action; (void)drained;
    HANDLE h = console_of(fd);
    DWORD mode;
    if (!h || !GetConsoleMode(h, &mode)) { errno = ENOTTY; return -1; }
    mode &= ~(DWORD)(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT);
    if (in[3] & 010) mode |= ENABLE_ECHO_INPUT;
    /* a console echoes only by lines */
    if (in[3] & 02) mode |= ENABLE_LINE_INPUT; else mode &= ~(DWORD)ENABLE_ECHO_INPUT;
    if (in[3] & 01) mode |= ENABLE_PROCESSED_INPUT;
    return SetConsoleMode(h, mode) ? 0 : (errno = EIO, -1);
}
/* drain, flush, flow, break, get and set the group of the foreground */
int sys_tty_waits(int fd) { (void)fd; return 0; }   /* (what is written to a console is on it) */
int64_t sys_tcop(int op, int fd, int64_t argument, const volatile int *cut) {
    (void)cut;
    HANDLE h = console_of(fd);
    if (!h) { errno = ENOTTY; return -1; }
    switch (op) {
    case 0: return 0;
    case 1: if (argument != 1) FlushConsoleInputBuffer(h); return 0;   /* TCOFLUSH has nothing to flush */
    default: errno = ENOSYS; return -1;
    }
}
/* SO_LINGER, as sys_posix.c has it: *seconds is -1 when off. */
int sys_linger(int fd, int set, int *seconds) {
    struct linger l;
    int len = sizeof l;
    SOCK_OR_FAIL(s, fd);
    if (set) {
        l.l_onoff = *seconds >= 0;
        l.l_linger = (u_short)(*seconds >= 0 ? *seconds : 0);
        if (setsockopt(s->s, SOL_SOCKET, SO_LINGER, (const char *)&l, sizeof l) != 0) return wsa_failed();
    }
    if (getsockopt(s->s, SOL_SOCKET, SO_LINGER, (char *)&l, &len) != 0) return wsa_failed();
    *seconds = l.l_onoff ? l.l_linger : -1;
    return 0;
}
/* 0: the bytes that can be read at once; 1: whether the next byte is the
   out-of-band mark. Winsock's SIOCATMARK says whether no urgent byte is
   waiting at all, which is the other way round. */
int sys_socket_query(int fd, int what) {
    u_long v = 0;
    SOCK_OR_FAIL(s, fd);
    if (what == 0) return ioctlsocket(s->s, FIONREAD, &v) == 0 ? (int)v : wsa_failed();
    if (what == 1) return ioctlsocket(s->s, SIOCATMARK, &v) == 0 ? !v : wsa_failed();
    errno = EINVAL;
    return -1;
}
int sys_ftruncate(int fd, int64_t length) {
    if (!on_disk(fd)) return -1;
    return _chsize_s(fd, length) == 0 ? 0 : -1;
}
/* kind, mode, inode, device, links, user, group, size, access, modification,
   change: the handle's file information (FileInfo). The owner of every file
   is the user of the process, and its group the user's, as Cygwin says
   without ACLs; the change is the creation, as msvcrt has it. */
int sys_stat_of(const char *path, int follow, int fd, int64_t out[11]) {
    FileInfo fi;
    if (!path && sock_of(fd)) {
        /* a socket, readable and writable by all, as Linux has it */
        memset(&fi, 0, sizeof fi);
        fi.kind = 5;
        fi.mode = 0777;
        fi.ino = (int64_t)sock_of(fd)->s;
        fi.nlink = 1;
    } else if (path) {
        if (info_of_path(native(path), follow, &fi) != 0) return -1;
    } else {
        HANDLE h = (HANDLE)_get_osfhandle(fd);
        if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
        if (info_of(h, NULL, 0, &fi) != 0) return -1;
    }
    int64_t uid = sys_getuid(), gid = sys_getgid();
    out[0] = fi.kind;
    out[1] = fi.mode;
    out[2] = fi.ino;
    out[3] = fi.dev;
    out[4] = fi.nlink;
    out[5] = uid < 0 ? 0 : uid;
    out[6] = gid < 0 ? 0 : gid;
    out[7] = fi.size;
    out[8] = fi.atime;
    out[9] = fi.mtime;
    out[10] = fi.ctime;
    return 0;
}
/* A mode of Windows is only whether the owner may write: the read-only
   attribute, which a directory does not have. fchmod reopens the file for
   its attributes, which the descriptor may not have been opened for. */
int sys_chmod(const char *path, int fd, int mode) {
    HANDLE h;
    if (path) h = open_existing(native(path), FILE_READ_ATTRIBUTES | FILE_WRITE_ATTRIBUTES, 1);
    else {
        HANDLE own = sock_of(fd) ? INVALID_HANDLE_VALUE : (HANDLE)_get_osfhandle(fd);
        if (own == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
        h = ReOpenFile(own, FILE_READ_ATTRIBUTES | FILE_WRITE_ATTRIBUTES, SHARE_ALL, FILE_FLAG_BACKUP_SEMANTICS);
    }
    if (h == INVALID_HANDLE_VALUE) return win_failed(path ? native(path) : NULL);
    FILE_BASIC_INFO info;
    int ok = GetFileInformationByHandleEx(h, FileBasicInfo, &info, sizeof info);
    if (ok && !(info.FileAttributes & FILE_ATTRIBUTE_DIRECTORY)) {
        DWORD a = info.FileAttributes & ~(DWORD)FILE_ATTRIBUTE_READONLY;
        if (!(mode & 0200)) a |= FILE_ATTRIBUTE_READONLY;
        if (a == 0) a = FILE_ATTRIBUTE_NORMAL;
        memset(&info, 0, sizeof info);   /* zero times are left as they are */
        info.FileAttributes = a;
        ok = SetFileInformationByHandle(h, FileBasicInfo, &info, sizeof info);
    }
    if (!ok) win_failed(NULL);
    CloseHandle(h);
    return ok ? 0 : -1;
}
/* Every file is the user's, so it can be given to the user and a group of
   the user's (-1 leaves either as it is), and to no one else. */
int sys_chown(const char *path, int fd, int64_t uid, int64_t gid) {
    FileInfo fi;
    if (path) { if (info_of_path(native(path), 1, &fi) != 0) return -1; }
    else if (!sock_of(fd) && (HANDLE)_get_osfhandle(fd) == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    int64_t groups[256];
    int n = sys_getgroups(groups, 256);
    int group_ok = gid == -1 || gid == sys_getgid();
    for (int i = 0; i < n && !group_ok; i++) group_ok = groups[i] == gid;
    if ((uid != -1 && uid != sys_getuid()) || !group_ok) { errno = EPERM; return -1; }
    return 0;
}
/* The user of the process, and no other: its name, its home (USERPROFILE)
   and its shell (COMSPEC), with the numbers of sys_getuid and sys_getgid.
   Another user is not found, with the error cleared, as getpwnam leaves it. */
char *sys_getpw(const char *name, int64_t uid, int64_t out[2]) {
    int64_t my_uid = sys_getuid(), my_gid = sys_getgid();
    char *me = my_uid < 0 || my_gid < 0 ? NULL : current_user();
    if (!me) return NULL;
    int found = uid == my_uid;
    if (name) {
        WCHAR *wanted = text16(name, strlen(name), NULL), *actual = wanted ? text16(me, strlen(me), NULL) : NULL;
        if (!wanted || !actual) { free(wanted); free(me); return NULL; }
        found = _wcsicmp(wanted, actual) == 0;
        free(wanted); free(actual);
    }
    if (!found) { free(me); errno = 0; return NULL; }
    char *home = sys_getenv("USERPROFILE");
    if (!home && errno) { free(me); return NULL; }
    char *shell = sys_getenv("COMSPEC");
    if (!shell && errno) { free(me); free(home); return NULL; }
    const char *parts[3] = { me, home ? home : "", shell ? shell : "" };
    char *packed = text_alloc(strlen(parts[0]) + strlen(parts[1]) + strlen(parts[2]) + 4);
    if (packed) {
        size_t at = 0;
        for (int i = 0; i < 3; i++) {
            size_t k = strlen(parts[i]) + 1; memcpy(packed + at, parts[i], k); at += k;
        }
        packed[at] = 0;
        out[0] = my_uid; out[1] = my_gid; errno = 0;
    }
    free(me); free(home); free(shell);
    return packed;
}
/* A group of the process's token, by name or by number: its name, and as its
   members the user of the process, the one member this layer knows. Another group is not found, with the error cleared. */
char *sys_getgr(const char *name, int64_t gid, int64_t *id) {
    TOKEN_GROUPS *g = token_info(TokenGroups);
    TOKEN_PRIMARY_GROUP *primary = token_info(TokenPrimaryGroup);
    char *me = current_user();
    char *found = NULL;
    int e = 0;
    if (g && primary && me) {
        for (DWORD i = 0; i <= g->GroupCount && !found; i++) {
            PSID sid = i == 0 ? primary->PrimaryGroup : g->Groups[i - 1].Sid;
            DWORD an = 0, dn = 0;
            SID_NAME_USE use;
            LookupAccountSidW(NULL, sid, NULL, &an, NULL, &dn, &use);
            WCHAR *account = text_alloc((size_t)an * sizeof *account), *domain = text_alloc((size_t)dn * sizeof *domain);
            if (!account || !domain) { free(account); free(domain); e = ENOMEM; break; }
            if (!LookupAccountSidW(NULL, sid, account, &an, domain, &dn, &use)) { free(account); free(domain); continue; }
            free(domain);
            WCHAR *wanted = name ? text16(name, strlen(name), NULL) : NULL;
            if (name && !wanted) { e = errno; free(account); break; }
            int match = name ? _wcsicmp(wanted, account) == 0 : gid == rid_of(sid);
            free(wanted);
            char *bytes = match ? text8(account, wcslen(account), NULL) : NULL;
            free(account);
            if (!match) continue;
            if (!bytes) { e = ENOMEM; break; }
            size_t len = strlen(bytes), more = strlen(me);
            found = text_alloc(len + more + 3);
            if (!found) { free(bytes); e = ENOMEM; break; }
            memcpy(found, bytes, len + 1); free(bytes);
            memcpy(found + len + 1, me, more + 1);
            found[len + more + 2] = 0;
            *id = rid_of(sid);
        }
    }
    free(g);
    free(primary);
    free(me);
    errno = e;
    return found;
}

/* The addresses of sockets are the bytes of a sockaddr of Winsock, which has
   the layout of POSIX's (family, then port and address). */

/* Sockets are made as socket() makes them, but not to be inherited by the
   programs this one starts (M7 hands on what a program asks for). A UDP
   socket does not report, on its next receive, that an earlier datagram
   found no one listening: POSIX has no such failure. */
int sys_socket(int domain, int type, int protocol) {
    if (winsock() != 0) return -1;
    SOCKET s = WSASocketW(domain, type, protocol, NULL, 0, WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
    if (s == INVALID_SOCKET) return wsa_failed();
    if (type == SOCK_DGRAM && (domain == AF_INET || domain == AF_INET6)) {
        BOOL report = FALSE;
        DWORD bytes = 0;
        WSAIoctl(s, SIO_UDP_CONNRESET, &report, sizeof report, NULL, 0, &bytes, NULL, NULL);
    }
    int fd = new_sock(s);
    if (fd >= 0) {
        Sock *made = sock_of(fd);
        made->domain = domain;
        made->type = type;
        made->protocol = protocol;
    }
    return fd;
}

/* Windows has no socketpair. A pair of AF_UNIX stream sockets is made the
   long way: a socket listening on a name in the directory of temporary
   files, one that connects to it, and the one accepted; the listener and
   its name go again. Windows has no AF_UNIX datagrams, and POSIX no other
   families of pairs. */
int sys_socketpair(int domain, int type, int protocol, int out[2]) {
    static unsigned pairs = 0;
    unsigned serial = __atomic_fetch_add(&pairs, 1, __ATOMIC_RELAXED);
    if (domain != AF_UNIX) { errno = EOPNOTSUPP; return -1; }
    if (type != SOCK_STREAM) { errno = EPROTONOSUPPORT; return -1; }
    if (winsock() != 0) return -1;
    struct sockaddr_un name;
    memset(&name, 0, sizeof name);
    name.sun_family = AF_UNIX;
    WCHAR *temp = temp_path16();
    if (!temp) return win_failed(NULL);
    char *dir = text8(temp, wcslen(temp), NULL); free(temp);
    if (!dir) return -1;
    int length = snprintf(name.sun_path, sizeof name.sun_path, "%srune-pair-%lu-%u", dir,
                          (unsigned long)GetCurrentProcessId(), serial);
    free(dir);
    if (length < 0 || (size_t)length >= sizeof name.sun_path) { errno = ENAMETOOLONG; return -1; }
    SOCKET listener = WSASocketW(AF_UNIX, SOCK_STREAM, protocol, NULL, 0, WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
    if (listener == INVALID_SOCKET) return wsa_failed();
    SOCKET a = INVALID_SOCKET, b = INVALID_SOCKET;
    path_delete(name.sun_path);
    if (bind(listener, (struct sockaddr *)&name, sizeof name) != 0 || listen(listener, 1) != 0) goto failed;
    a = WSASocketW(AF_UNIX, SOCK_STREAM, protocol, NULL, 0, WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
    if (a == INVALID_SOCKET || connect(a, (struct sockaddr *)&name, sizeof name) != 0) goto failed;
    b = accept(listener, NULL, NULL);
    if (b == INVALID_SOCKET) goto failed;
    closesocket(listener);
    path_delete(name.sun_path);
    out[0] = new_sock(a);
    out[1] = new_sock(b);
    if (out[0] < 0 || out[1] < 0) {
        int e = errno;
        for (int k = 0; k < 2; k++) if (out[k] >= 0) sys_close_fd(out[k]);
        errno = e;
        return -1;
    }
    for (int k = 0; k < 2; k++) {
        Sock *made = sock_of(out[k]);
        made->domain = AF_UNIX;
        made->type = SOCK_STREAM;
        made->protocol = protocol;
        made->pair = 1;
    }
    return 0;
failed:
    wsa_failed();
    if (a != INVALID_SOCKET) closesocket(a);
    closesocket(listener);
    path_delete(name.sun_path);
    return -1;
}

/* The port a stream socket binds when it asks for any (port 0) is picked at
   random from the ephemeral ones, as Linux picks it. Windows gives the
   lowest free port every time: a listener that closes and is made again
   gets the same port, and its connections meet those of the last one,
   which wait out TIME_WAIT (see sys_connect). */
int sys_bind(int fd, const char *addr, int n) {
    SOCK_OR_FAIL(s, fd);
    unsigned short family = 0, port = 1;
    if (n >= (int)sizeof(struct sockaddr_in)) {
        memcpy(&family, addr, sizeof family);
        if (family == AF_INET || (family == AF_INET6 && n >= (int)sizeof(struct sockaddr_in6)))
            memcpy(&port, addr + offsetof(struct sockaddr_in, sin_port), sizeof port);
    }
    if (s->type == SOCK_STREAM && (family == AF_INET || family == AF_INET6) && port == 0) {
        char copy[sizeof(struct sockaddr_in6)];
        memcpy(copy, addr, (size_t)n < sizeof copy ? (size_t)n : sizeof copy);
        for (int tries = 0; tries < 32; tries++) {
            unsigned short random_port = htons((unsigned short)(49152 + next_random() % 16384));
            memcpy(copy + offsetof(struct sockaddr_in, sin_port), &random_port, sizeof random_port);
            if (bind(s->s, (const struct sockaddr *)copy, n) == 0) { s->bound = 1; return 0; }
            if (WSAGetLastError() != WSAEADDRINUSE && WSAGetLastError() != WSAEACCES) break;
        }
    }
    if (bind(s->s, (const struct sockaddr *)addr, n) != 0) return wsa_failed();
    s->bound = 1;
    return 0;
}
/* A connection that a non-blocking socket starts is EINPROGRESS, as on
   POSIX, where Winsock says WSAEWOULDBLOCK.

   Windows gives the ports of the loopback interface out in turn, so two
   programs that each listen and connect on it, one after the other, swap
   ports: the second one's connection has the ends of the first one's,
   which waits out TIME_WAIT, and connect fails with WSAEADDRINUSE. Linux
   picks ports at random and never meets this. A socket the program did not
   bind is then made again, with the options it was given, and connected
   from the next port. */
static SOCKET remake(Sock *s) {
    SOCKET fresh = WSASocketW(s->domain, s->type, s->protocol, NULL, 0, WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
    if (fresh == INVALID_SOCKET) return fresh;
    for (int i = 0; i < s->noptions; i++)
        setsockopt(fresh, s->options[i].level, s->options[i].name, (const char *)&s->options[i].value, sizeof(int));
    u_long on = (u_long)s->nonblocking;
    ioctlsocket(fresh, FIONBIO, &on);
    return fresh;
}
/* A connection on the loopback interface is made or refused at once. Some
   machines (a firewall that swallows the reset of a closed local port)
   never answer a closed one, and a blocking connect to it would wait for
   ever; so a blocking connect on the loopback interface is given four
   seconds -- Windows' own refusal takes two -- and after that the port is
   taken to refuse, and the socket, whose attempt is still pending, is made
   again. */
static int is_loopback(const char *addr, int n) {
    unsigned short family;
    if (n < (int)sizeof family) return 0;
    memcpy(&family, addr, sizeof family);
    if (family == AF_INET && n >= (int)sizeof(struct sockaddr_in))
        return ((const struct sockaddr_in *)(const void *)addr)->sin_addr.s_addr == htonl(INADDR_LOOPBACK)
            || (ntohl(((const struct sockaddr_in *)(const void *)addr)->sin_addr.s_addr) >> 24) == 127;
    if (family == AF_INET6 && n >= (int)sizeof(struct sockaddr_in6))
        return IN6_IS_ADDR_LOOPBACK(&((const struct sockaddr_in6 *)(const void *)addr)->sin6_addr);
    return 0;
}
/* one connect: 0, or the error of Winsock (WSAETIMEDOUT when a bounded
   one ran out of time) */
static int connect_once(Sock *s, const char *addr, int n, int bounded) {
    u_long on = 1, off = 0;
    if (bounded) ioctlsocket(s->s, FIONBIO, &on);
    int e = connect(s->s, (const struct sockaddr *)addr, n) == 0 ? 0 : WSAGetLastError();
    if (bounded && e == WSAEWOULDBLOCK) {
        WSAPOLLFD p;
        p.fd = s->s;
        p.events = POLLWRNORM;
        p.revents = 0;
        int k = WSAPoll(&p, 1, 4000);
        if (k == 0) e = WSAETIMEDOUT;
        else if (k < 0) e = WSAGetLastError();
        else if (p.revents & (POLLERR | POLLHUP)) {
            int err = 0, len = sizeof err;
            getsockopt(s->s, SOL_SOCKET, SO_ERROR, (char *)&err, &len);
            e = err ? err : WSAECONNREFUSED;
        } else e = 0;
    }
    if (bounded) ioctlsocket(s->s, FIONBIO, &off);
    return e;
}
int sys_connect(int fd, const char *addr, int n) {
    SOCK_OR_FAIL(s, fd);
    int bounded = !s->nonblocking && s->type == SOCK_STREAM && is_loopback(addr, n);
    for (int tries = 0; ; tries++) {
        int e = connect_once(s, addr, n, bounded);
        if (e == 0) {
            /* a connected datagram socket hears that its peer's port is
               unreachable, as on POSIX; an unconnected one does not */
            if (s->type == SOCK_DGRAM) {
                BOOL report = TRUE;
                DWORD bytes = 0;
                WSAIoctl(s->s, SIO_UDP_CONNRESET, &report, sizeof report, NULL, 0, &bytes, NULL, NULL);
                s->connected = 1;
            }
            return 0;
        }
        if (e == WSAEWOULDBLOCK) { errno = EINPROGRESS; return -1; }
        int again = e == WSAEADDRINUSE && !s->bound && s->domain >= 0 && tries < 16;
        if (e == WSAETIMEDOUT && bounded) e = WSAECONNREFUSED;
        if (again || (bounded && e == WSAECONNREFUSED)) {
            SOCKET fresh = remake(s);
            if (fresh != INVALID_SOCKET) { closesocket(s->s); s->s = fresh; s->given = next_given(); }
            if (again && fresh != INVALID_SOCKET) continue;
        }
        errno = errno_of_wsa(e);
        return -1;
    }
}
int sys_listen(int fd, int backlog) {
    SOCK_OR_FAIL(s, fd);
    return listen(s->s, backlog) == 0 ? 0 : wsa_failed();
}
/* The socket accepted blocks, as it does on Linux, whatever the listening
   one does: Winsock would have it inherit that. */
int sys_accept(int fd) {
    SOCK_OR_FAIL(s, fd);
    SOCKET a = accept(s->s, NULL, NULL);
    if (a == INVALID_SOCKET) return wsa_failed();
    u_long off = 0;
    ioctlsocket(a, FIONBIO, &off);
    return new_sock(a);
}
static int clamp(int64_t n) { return n > INT_MAX ? INT_MAX : n < 0 ? 0 : (int)n; }
int64_t sys_send(int fd, const char *buf, int64_t n, int flags) {
    SOCK_OR_FAIL(s, fd);
    int r = send(s->s, buf, clamp(n), flags);
    return r == SOCKET_ERROR ? wsa_failed() : r;
}
int64_t sys_sendto(int fd, const char *buf, int64_t n, int flags, const char *addr, int addrlen) {
    SOCK_OR_FAIL(s, fd);
    int r = sendto(s->s, buf, clamp(n), flags, (const struct sockaddr *)addr, addrlen);
    return r == SOCKET_ERROR ? wsa_failed() : r;
}
/* Nothing received, with the error cleared, is the end of the stream, as on
   POSIX: so is a socket shut down for receiving, which Winsock reports as
   WSAESHUTDOWN. A datagram longer than the buffer is cut to it, where
   Winsock also fails with WSAEMSGSIZE. */
static int64_t received(int r, int64_t n) {
    if (r != SOCKET_ERROR) return r;
    int e = WSAGetLastError();
    if (e == WSAESHUTDOWN) return 0;
    if (e == WSAEMSGSIZE) return clamp(n);
    errno = errno_of_wsa(e);
    return -1;
}
int64_t sys_recv(int fd, char *buf, int64_t n, int flags) {
    errno = 0;
    SOCK_OR_FAIL(s, fd);
    int64_t r = received(recv(s->s, buf, clamp(n), flags), n);
    /* the refusal a connected datagram socket hears, as POSIX names it */
    if (r < 0 && s->type == SOCK_DGRAM && errno == ECONNRESET) errno = ECONNREFUSED;
    return r;
}
int64_t sys_recvfrom(int fd, char *buf, int64_t n, int flags, SysAddr *from) {
    int len = sizeof from->bytes;
    from->length = 0;
    errno = 0;
    SOCK_OR_FAIL(s, fd);
    int64_t got = received(recvfrom(s->s, buf, clamp(n), flags, (struct sockaddr *)(void *)from->bytes, &len), n);
    from->length = got < 0 ? 0 : len;
    return got;
}
int sys_shutdown(int fd, int how) {
    SOCK_OR_FAIL(s, fd);
    return shutdown(s->s, how) == 0 ? 0 : wsa_failed();
}
/* the address of no name of the socket's family: what POSIX gives for a
   socket not yet bound, and for either end of a pair */
static void unnamed(const Sock *s, SysAddr *addr) {
    memset(addr, 0, sizeof *addr);
    unsigned short family = (unsigned short)s->domain;
    memcpy(addr->bytes, &family, sizeof family);
    addr->length = s->domain == AF_INET ? (int)sizeof(struct sockaddr_in)
                 : s->domain == AF_INET6 ? (int)sizeof(struct sockaddr_in6) : (int)sizeof family;
}
int sys_sock_name(int fd, SysAddr *addr) {
    addr->length = sizeof addr->bytes;
    SOCK_OR_FAIL(s, fd);
    if (s->pair) { unnamed(s, addr); return 0; }
    if (getsockname(s->s, (struct sockaddr *)(void *)addr->bytes, &addr->length) != 0) {
        if (WSAGetLastError() == WSAEINVAL && s->domain >= 0) { unnamed(s, addr); return 0; }
        return wsa_failed();
    }
    return 0;
}
int sys_sock_peer(int fd, SysAddr *addr) {
    addr->length = sizeof addr->bytes;
    SOCK_OR_FAIL(s, fd);
    if (s->pair) { unnamed(s, addr); return 0; }
    return getpeername(s->s, (struct sockaddr *)(void *)addr->bytes, &addr->length) == 0 ? 0 : wsa_failed();
}

/* SO_REUSEADDR of POSIX lets a socket bind an address that a connection
   just closed still holds; Winsock's lets it bind one that another socket
   is using, and connections then collide. What POSIX's allows, Winsock
   allows by default, so the option is only remembered. */
int sys_getsockopt(int fd, int level, int name) {
    int value = 0, len = sizeof value;
    SOCK_OR_FAIL(s, fd);
    if (level == SOL_SOCKET && name == SO_REUSEADDR) return s->reuseaddr;
    if (getsockopt(s->s, level, name, (char *)&value, &len) != 0) return wsa_failed();
    /* Winsock tells a connected datagram socket that its peer's port is
       unreachable on its next receive, and never in SO_ERROR, where POSIX
       keeps it until it is read: a receive that peeks finds it, and takes
       it, as reading SO_ERROR does. */
    if (level == SOL_SOCKET && name == SO_ERROR && value == 0 && s->type == SOCK_DGRAM && s->connected) {
        u_long on = 1, off = (u_long)s->nonblocking;
        char byte;
        ioctlsocket(s->s, FIONBIO, &on);
        if (recv(s->s, &byte, 1, MSG_PEEK) == SOCKET_ERROR && WSAGetLastError() == WSAECONNRESET)
            value = ECONNREFUSED;
        ioctlsocket(s->s, FIONBIO, &off);
    }
    return value;
}
int sys_setsockopt(int fd, int level, int name, int value) {
    SOCK_OR_FAIL(s, fd);
    if (level == SOL_SOCKET && name == SO_REUSEADDR) { s->reuseaddr = value != 0; return 0; }
    if (setsockopt(s->s, level, name, (const char *)&value, sizeof value) != 0) return wsa_failed();
    /* kept for remake: the last value of each option */
    int i;
    for (i = 0; i < s->noptions; i++) if (s->options[i].level == level && s->options[i].name == name) break;
    if (i < SOCK_OPTIONS) {
        s->options[i].level = level;
        s->options[i].name = name;
        s->options[i].value = value;
        if (i == s->noptions) s->noptions++;
    }
    return 0;
}
int sys_inet_addr(const char *host, int port, SysAddr *addr) {
    struct sockaddr_in in;
    if (winsock() != 0) return -1;
    memset(&in, 0, sizeof in);
    in.sin_family = AF_INET;
    in.sin_port = htons((unsigned short)port);
    if (!host || !*host) in.sin_addr.s_addr = htonl(INADDR_ANY);
    else if (inet_pton(AF_INET, host, &in.sin_addr) != 1) { errno = EINVAL; return -1; }
    memcpy(addr->bytes, &in, sizeof in);
    addr->length = (int)sizeof in;
    return 0;
}
/* no scope id is taken, as on POSIX */
int sys_inet6_addr(const char *host, int port, SysAddr *addr) {
    struct sockaddr_in6 in6;
    if (winsock() != 0) return -1;
    memset(&in6, 0, sizeof in6);
    in6.sin6_family = AF_INET6;
    in6.sin6_port = htons((unsigned short)port);
    if (!host || !*host) in6.sin6_addr = in6addr_any;
    else if (inet_pton(AF_INET6, host, &in6.sin6_addr) != 1) { errno = EINVAL; return -1; }
    memcpy(addr->bytes, &in6, sizeof in6);
    addr->length = (int)sizeof in6;
    return 0;
}
int sys_unix_addr(const char *path, SysAddr *addr) {
    struct sockaddr_un un;
    memset(&un, 0, sizeof un);
    un.sun_family = AF_UNIX;
    path = native(path);
    if (strlen(path) >= sizeof un.sun_path) { errno = ENAMETOOLONG; return -1; }
    strcpy(un.sun_path, path);
    size_t n = offsetof(struct sockaddr_un, sun_path) + strlen(path) + 1;
    memcpy(addr->bytes, &un, n);
    addr->length = (int)n;
    return 0;
}
int sys_addr_family(const char *addr, int n) {
    unsigned short family;
    if (n < (int)sizeof family) { errno = EINVAL; return -1; }
    memcpy(&family, addr, sizeof family);
    return family;
}
char *sys_inet_parts(const char *addr, int n, int *port) {
    char result[INET_ADDRSTRLEN];
    struct sockaddr_in in;
    if (n < (int)sizeof in || winsock() != 0) return NULL;
    memcpy(&in, addr, sizeof in);
    if (in.sin_family != AF_INET) return NULL;
    if (!inet_ntop(AF_INET, &in.sin_addr, result, sizeof result)) return NULL;
    *port = ntohs(in.sin_port);
    return text(result);
}
char *sys_inet6_parts(const char *addr, int n, int *port) {
    char result[INET6_ADDRSTRLEN];
    struct sockaddr_in6 in6;
    if (n < (int)sizeof in6 || winsock() != 0) return NULL;
    memcpy(&in6, addr, sizeof in6);
    if (in6.sin6_family != AF_INET6) return NULL;
    if (!inet_ntop(AF_INET6, &in6.sin6_addr, result, sizeof result)) return NULL;
    *port = ntohs(in6.sin6_port);
    return text(result);
}
char *sys_unix_path(const char *addr, int n) {
    struct sockaddr_un un;
    char result[sizeof un.sun_path + 4];
    if (n < (int)offsetof(struct sockaddr_un, sun_path)) return NULL;
    memset(&un, 0, sizeof un);
    memcpy(&un, addr, (size_t)n < sizeof un ? (size_t)n : sizeof un);
    if (un.sun_family != AF_UNIX) return NULL;
    snprintf(result, sizeof result, "%.*s", (int)sizeof un.sun_path, un.sun_path);      /* it may have no NUL */
    return text(result);
}
/* The databases of hosts, protocols and services are Winsock's, which reads
   the files POSIX has under %SystemRoot%\System32\drivers\etc. An entry is
   packed as sys_posix.c packs it: the name, the numbers, then the other
   names, one after another. */
typedef struct { char *p; size_t n, cap; int bad; } Packed;
static void packed_text(Packed *b, const char *part) {
    size_t k = strlen(part);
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
/* malloc'd for the caller (F6 and F7 of docs/plans/lib/net.md); NULL where
   there is no memory */
static char *packed_done(Packed *b) {
    if (!b->bad && !b->p) { packed_text(b, ""); b->n = 0; }
    if (b->bad) { free(b->p); errno = ENOMEM; return NULL; }
    b->p[b->n] = 0;
    return b->p;
}
static char *pack(const char *first, char **rest, const char *second) {
    Packed b = { NULL, 0, 0, 0 };
    if (first) packed_text(&b, first);
    if (second) packed_text(&b, second);
    for (char **p = rest; p && *p; p++) packed_text(&b, *p);
    return packed_done(&b);
}
/* the addresses of a host in one part, separated by spaces, all of them */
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
char *sys_host_byname(const char *name) {
    return winsock() != 0 ? NULL : pack_host(gethostbyname(name));
}
char *sys_host_byaddr(const char *dotted) {
    struct in_addr in;
    if (winsock() != 0) return NULL;
    if (inet_pton(AF_INET, dotted, &in) != 1) { errno = EINVAL; return NULL; }
    return pack_host(gethostbyaddr((const char *)&in, sizeof in, AF_INET));
}
char *sys_hostname(void) { return config8(4); }
static char *pack_proto(struct protoent *p) {
    if (!p) return NULL;
    char number[32];
    snprintf(number, sizeof number, "%d", p->p_proto);
    return pack(p->p_name, p->p_aliases, number);
}
char *sys_proto_byname(const char *name) {
    return winsock() != 0 ? NULL : pack_proto(getprotobyname(name));
}
char *sys_proto_bynumber(int number) {
    return winsock() != 0 ? NULL : pack_proto(getprotobynumber(number));
}
/* the name, the port, the protocol, then the other names */
static char *pack_serv(struct servent *s) {
    if (!s) return NULL;
    char number[32];
    snprintf(number, sizeof number, "%d", ntohs((unsigned short)s->s_port));
    Packed b = { NULL, 0, 0, 0 };
    packed_text(&b, s->s_name);
    packed_text(&b, number);
    packed_text(&b, s->s_proto);
    for (char **p = s->s_aliases; p && *p; p++) packed_text(&b, *p);
    return packed_done(&b);
}
char *sys_serv_byname(const char *name, const char *protocol) {
    if (winsock() != 0) return NULL;
    return pack_serv(getservbyname(name, protocol && *protocol ? protocol : NULL));
}
char *sys_serv_byport(int port, const char *protocol) {
    if (winsock() != 0) return NULL;
    return pack_serv(getservbyport(htons((unsigned short)port), protocol && *protocol ? protocol : NULL));
}

/* ------------------------------------------------- networking (NetSys) */
/* sys.h, Networking; docs/plans/lib/net.md, Part A. The calls of POSIX's
   layer, with Winsock's sockets in the table above and what Winsock makes
   of them: the quirks this layer already irons out for the Basis (a pair,
   a bound port, a connect on the loopback interface) are ironed out the
   same way, by going through sys_socket, sys_bind and sys_connect. Every
   call gives r >= 0 or -e and leaves errno alone where it can. */
/* The options of Winsock that mingw-w64's headers do not name, as ws2ipdef.h
   of the Windows SDK numbers them (IPPROTO_TCP; Windows 10 1709 and later
   for the counts and the interval) */
#ifndef TCP_KEEPALIVE
#define TCP_KEEPALIVE 3
#endif
#ifndef TCP_MAXRT
#define TCP_MAXRT 5
#endif
#ifndef TCP_FASTOPEN
#define TCP_FASTOPEN 15
#endif
#ifndef TCP_KEEPCNT
#define TCP_KEEPCNT 16
#endif
#ifndef TCP_KEEPINTVL
#define TCP_KEEPINTVL 17
#endif
static int net_fail(int e) {
    if (e == EWOULDBLOCK) e = EAGAIN;
    return -(e ? e : EIO);
}
static int net_wsa(int e) { return net_fail(errno_of_wsa(e)); }
#define NET_WSA() net_wsa(WSAGetLastError())
/* what a call of this layer's left in errno */
static int net_last(void) { return net_fail(errno); }
#define NET_SOCK(s, h) Sock *s = sock_of(h); if (!s) return -ENOTSOCK

static void net_put16(unsigned char *p, unsigned v) { p[0] = (unsigned char)(v >> 8); p[1] = (unsigned char)v; }
static void net_put32(unsigned char *p, uint32_t v) {
    p[0] = (unsigned char)(v >> 24); p[1] = (unsigned char)(v >> 16); p[2] = (unsigned char)(v >> 8); p[3] = (unsigned char)v;
}
static unsigned net_get16(const unsigned char *p) { return (unsigned)p[0] << 8 | p[1]; }
static uint32_t net_get32(const unsigned char *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}

/* the layer's encoding of a sockaddr (sys_posix.c's, with Winsock's
   layouts): its length, or -e */
static int net_addr_out(const struct sockaddr *sa, int len, char *out, int cap) {
    unsigned char *o = (unsigned char *)out;
    if (cap < 1) return -EINVAL;
    if (!sa || len < (int)sizeof(ADDRESS_FAMILY)) { o[0] = 0; return 1; }
    switch (sa->sa_family) {
    case AF_INET: {
        struct sockaddr_in in;
        if (cap < 7 || len < (int)sizeof in) return -EINVAL;
        memcpy(&in, sa, sizeof in);
        o[0] = 4;
        net_put16(o + 1, ntohs(in.sin_port));
        memcpy(o + 3, &in.sin_addr, 4);
        return 7;
    }
    case AF_INET6: {
        struct sockaddr_in6 in6;
        if (cap < 27 || len < (int)sizeof in6) return -EINVAL;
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
        memset(&un, 0, sizeof un);
        memcpy(&un, sa, (size_t)len < sizeof un ? (size_t)len : sizeof un);
        if (n > sizeof un.sun_path) n = sizeof un.sun_path;
        n = strnlen(un.sun_path, n);
        if ((size_t)cap < 3 + n) return -EINVAL;
        o[0] = 1;
        net_put16(o + 1, (unsigned)n);
        memcpy(o + 3, un.sun_path, n);
        return (int)(3 + n);
    }
    default:
        return -EAFNOSUPPORT;
    }
}
/* the sockaddr of an encoding: 0, or -e; Windows has no abstract names */
static int net_addr_in(const char *a, int n, struct sockaddr_storage *ss, int *len) {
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
        *len = (int)sizeof in;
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
        *len = (int)sizeof in6;
        return 0;
    }
    case 1: {
        struct sockaddr_un un;
        size_t k;
        if (n < 3) return -EINVAL;
        k = net_get16(p + 1);
        if ((size_t)n != 3 + k) return -EINVAL;
        memset(&un, 0, sizeof un);
        un.sun_family = AF_UNIX;
        if (k >= sizeof un.sun_path) return -ENAMETOOLONG;
        if (memchr(p + 3, 0, k)) return -EINVAL;
        memcpy(un.sun_path, p + 3, k);
        memcpy(ss, &un, sizeof un);
        *len = (int)(offsetof(struct sockaddr_un, sun_path) + k + 1);
        return 0;
    }
    default:
        return -EAFNOSUPPORT;
    }
}
/* the address of no name of a family: an unbound socket's, a pair's */
static int net_unnamed(int domain, char *out, int cap) {
    unsigned char *o = (unsigned char *)out;
    int n = domain == AF_INET ? 7 : domain == AF_INET6 ? 27 : domain == AF_UNIX ? 3 : 1;
    if (cap < n) return -EINVAL;
    memset(o, 0, (size_t)n);
    o[0] = (unsigned char)(domain == AF_INET ? 4 : domain == AF_INET6 ? 6 : domain == AF_UNIX ? 1 : 0);
    return n;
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
static int net_recv_flags(int f) {
    return ((f & NET_MSG_PEEK) ? MSG_PEEK : 0) | ((f & NET_MSG_OOB) ? MSG_OOB : 0) | ((f & NET_MSG_WAITALL) ? MSG_WAITALL : 0);
}
static int net_send_flags(int f) { return ((f & NET_MSG_OOB) ? MSG_OOB : 0) | ((f & NET_MSG_DONTROUTE) ? MSG_DONTROUTE : 0); }
/* NET_MSG_DONTWAIT: Winsock has no MSG_DONTWAIT, so a blocking socket is
   made non-blocking for the call. The calls that are made so come one after
   the other, which costs little since none of them waits: else the end of one
   would make another wait. A call that may wait and comes in between says
   WSAEWOULDBLOCK, and is made again once the socket is ready (net_again in
   prims.c); an operation of the interface's is overlapped, for which the mode
   is nothing. */
static SRWLOCK dontwait_lock = SRWLOCK_INIT;
static int net_dontwait(Sock *s, int flags) {
    u_long on = 1;
    if (!(flags & NET_MSG_DONTWAIT) || s->nonblocking) return 0;
    AcquireSRWLockExclusive(&dontwait_lock);
    if (ioctlsocket(s->s, FIONBIO, &on) == 0) return 1;
    ReleaseSRWLockExclusive(&dontwait_lock);
    return 0;
}
static void net_dontwait_end(Sock *s, int toggled) {
    if (toggled) {
        int e = WSAGetLastError();
        u_long off = 0;
        ioctlsocket(s->s, FIONBIO, &off);
        ReleaseSRWLockExclusive(&dontwait_lock);
        WSASetLastError(e);
    }
}

/* A pipe that is asked not to wait takes a write whole or nothing of it. It
   cannot be asked while it holds what nobody has read yet, but says then how
   much room it has (FilePipeLocalInformation), which it understates only
   where a reader waits, and so holds nothing. The mode is given back. That
   of a standard descriptor stays as it is, since other processes have that
   end as a rule: of those only the room is asked, and one whose reader waits
   for as much as the pipe holds has none. */
static int64_t pipe_last(int fd, HANDLE h, const char *buf, int64_t n) {
    struct { ULONG type, configuration, most, instances, in, readable, out, room, state, end; } pipe;
    int already = flags_of(fd) & FD_NONBLOCKING;
    DWORD mode = PIPE_NOWAIT, went = 0, piece = (DWORD)(n < 65536 ? n : 65536);
    End *e;
    if (!has_end(fd, &e)) { errno = EAGAIN; return -1; }
    int asked = already || (fd > 2 && SetNamedPipeHandleState(h, &mode, NULL, NULL));
    if (!asked) {
        if (handle_says(h, &pipe, sizeof pipe, 24) != 0 || !pipe.room) { lets_end(e); errno = EAGAIN; return -1; }
        if (piece > pipe.room) piece = pipe.room;
    }
    BOOL ok;
    do ok = transfer(fd, h, (char *)(uintptr_t)buf, piece, &went, 1); while (asked && ok && !went && (piece /= 2));
    DWORD error = ok ? 0 : GetLastError();
    mode = PIPE_WAIT;
    if (asked && !already) SetNamedPipeHandleState(h, &mode, NULL, NULL);
    lets_end(e);
    if (ok && went) return went;
    errno = ok ? EAGAIN : errno_of_win(error);
    return -1;
}
int64_t sys_last_fd(int fd, const char *buf, int64_t n) {
    Sock *s = sock_of(fd);
    if (s) {
        int toggled = net_dontwait(s, NET_MSG_DONTWAIT);
        int64_t r = sys_send(fd, buf, n, 0);
        int e = errno;
        net_dontwait_end(s, toggled);
        errno = e;
        return r;
    }
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    return n > 0 && h != INVALID_HANDLE_VALUE && GetFileType(h) == FILE_TYPE_PIPE ? pipe_last(fd, h, buf, n) : sys_write_fd(fd, buf, n);
}

int sys_net_socket(int domain, int kind, int protocol, int flags) {
    int d = net_domain(domain), t = net_kind(kind);
    if (d < 0 || t < 0) return -EINVAL;
    int fd = sys_socket(d, t, protocol);
    if (fd < 0) return net_last();
    Sock *s = sock_of(fd);
    s->cloexec = 1;
    if (flags & 1) {
        u_long on = 1;
        if (ioctlsocket(s->s, FIONBIO, &on) != 0) { int e = WSAGetLastError(); sys_close_fd(fd); return net_wsa(e); }
        s->nonblocking = 1;
    }
    return fd;
}

int sys_net_socketpair(int domain, int kind, int flags, int out[2]) {
    int d = net_domain(domain), t = net_kind(kind);
    if (d < 0 || t < 0) return -EINVAL;
    if (sys_socketpair(d, t, 0, out) != 0) return net_last();
    for (int k = 0; k < 2; k++) {
        Sock *s = sock_of(out[k]);
        s->cloexec = 1;
        if (flags & 1) { u_long on = 1; ioctlsocket(s->s, FIONBIO, &on); s->nonblocking = 1; }
    }
    return 0;
}

int sys_net_nonblocking(int h, int on) {
    if (on < 0 && !sock_of(h)) {
        int f = sys_fcntl(h, 3, 0);
        return f < 0 ? -errno : (f & 04000) != 0;
    }
    NET_SOCK(s, h);
    int was = s->nonblocking;
    if (on >= 0 && (on != 0) != was) {
        u_long v = on != 0;
        if (ioctlsocket(s->s, FIONBIO, &v) != 0) return NET_WSA();
        s->nonblocking = on != 0;
    }
    return was;
}

int sys_net_bind(int h, const char *addr, int n) {
    struct sockaddr_storage ss;
    int len, r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    return sys_bind(h, (const char *)&ss, len) == 0 ? 0 : net_last();
}

int sys_net_listen(int h, int backlog) { return sys_listen(h, backlog) == 0 ? 0 : net_last(); }

int sys_net_dontwait(void) { return 0; }
int sys_net_addr_system(const char *addr, int n, SysAddr *out) {
    struct sockaddr_storage ss;
    int len, r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    out->length = len;
    memcpy(out->bytes, &ss, (size_t)len);
    return 0;
}
int sys_net_addr_encoded(const char *sockaddr, int n, char *addr, int cap) {
    struct sockaddr_storage ss;
    if (n < 0 || (size_t)n > sizeof ss) return -EINVAL;
    memset(&ss, 0, sizeof ss);
    memcpy(&ss, sockaddr, (size_t)n);
    return net_addr_out((struct sockaddr *)&ss, n, addr, cap);
}
int sys_net_connect(int h, const char *addr, int n) {
    struct sockaddr_storage ss;
    int len, r = net_addr_in(addr, n, &ss, &len);
    if (r < 0) return r;
    return sys_connect(h, (const char *)&ss, len) == 0 ? 0 : net_last();
}

int sys_net_connect_result(int h) {
    int e = 0, len = sizeof e;
    NET_SOCK(s, h);
    if (getsockopt(s->s, SOL_SOCKET, SO_ERROR, (char *)&e, &len) != 0) return NET_WSA();
    return e ? net_wsa(e) : 0;
}

int sys_net_accept(int h, int flags, char *addr, int cap) {
    struct sockaddr_storage ss;
    int len = sizeof ss;
    NET_SOCK(s, h);
    int domain = s->domain, type = s->type, protocol = s->protocol;
    SOCKET a = accept(s->s, (struct sockaddr *)&ss, &len);
    if (a == INVALID_SOCKET) return NET_WSA();
    u_long on = (flags & 1) ? 1 : 0;
    ioctlsocket(a, FIONBIO, &on);
    SetHandleInformation((HANDLE)a, HANDLE_FLAG_INHERIT, 0);
    int fd = new_sock(a);
    if (fd < 0) return net_last();
    Sock *made = sock_of(fd);
    made->domain = domain;
    made->type = type;
    made->protocol = protocol;
    made->nonblocking = (int)on;
    made->cloexec = 1;
    int k = net_addr_out((struct sockaddr *)&ss, len, addr, cap);
    if (k < 0) { sys_close_fd(fd); return k; }
    return fd;
}

/* nothing received, a socket shut down for receiving, is the end; a
   datagram cut to the buffer is what fitted (sys_recv) */
static int64_t net_received(Sock *s, int r, int e, int64_t n) {
    if (r != SOCKET_ERROR) return r;
    if (e == WSAESHUTDOWN) return 0;
    if (e == WSAEMSGSIZE) return clamp(n);
    int x = errno_of_wsa(e);
    if (s->type == SOCK_DGRAM && x == ECONNRESET) x = ECONNREFUSED;
    return net_fail(x);
}

int64_t sys_win_received(int fd, int r, int e, int64_t n) {
    NET_SOCK(s, fd);
    return net_received(s, r, e, n);
}

int64_t sys_net_recv(int h, char *buf, int64_t n, int flags) {
    NET_SOCK(s, h);
    int t = net_dontwait(s, flags);
    int r = recv(s->s, buf, clamp(n), net_recv_flags(flags));
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    return net_received(s, r, e, n);
}

int64_t sys_net_send(int h, const char *buf, int64_t n, int flags) {
    NET_SOCK(s, h);
    int t = net_dontwait(s, flags);
    int r = send(s->s, buf, clamp(n), net_send_flags(flags));
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    return r == SOCKET_ERROR ? net_wsa(e) : r;
}

#define NET_BUFS 64
static WSABUF *net_wsabufs(const char *const *bufs, const int64_t *lens, int count, WSABUF *small) {
    WSABUF *b = count > NET_BUFS ? malloc((size_t)count * sizeof *b) : small;
    if (!b) return NULL;
    for (int i = 0; i < count; i++) {
        b[i].buf = (char *)(uintptr_t)bufs[i];
        b[i].len = (ULONG)clamp(lens[i]);
    }
    return b;
}

int64_t sys_net_sendv(int h, const char *const *bufs, const int64_t *lens, int count, int flags) {
    WSABUF small[NET_BUFS], *b;
    DWORD sent = 0;
    NET_SOCK(s, h);
    if (count < 0) return -EINVAL;
    if (!(b = net_wsabufs(bufs, lens, count, small))) return -ENOMEM;
    int t = net_dontwait(s, flags);
    int r = WSASend(s->s, b, (DWORD)count, &sent, (DWORD)net_send_flags(flags), NULL, NULL);
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    if (b != small) free(b);
    return r == SOCKET_ERROR ? net_wsa(e) : (int64_t)sent;
}

int64_t sys_net_recvfrom(int h, char *buf, int64_t n, int flags, char *addr, int cap, int *alen) {
    struct sockaddr_storage ss;
    int len = sizeof ss;
    NET_SOCK(s, h);
    memset(&ss, 0, sizeof ss);
    int t = net_dontwait(s, flags);
    int r = recvfrom(s->s, buf, clamp(n), net_recv_flags(flags), (struct sockaddr *)&ss, &len);
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    int64_t got = net_received(s, r, e, n);
    if (got < 0) return got;
    int a = r == SOCKET_ERROR && e != WSAEMSGSIZE ? net_unnamed(-1, addr, cap)
          : net_addr_out((struct sockaddr *)&ss, len, addr, cap);
    if (a < 0) return a;
    *alen = a;
    return got;
}

int64_t sys_net_sendto(int h, const char *buf, int64_t n, int flags, const char *addr, int an) {
    struct sockaddr_storage ss;
    int len, r = net_addr_in(addr, an, &ss, &len);
    NET_SOCK(s, h);
    if (r < 0) return r;
    int t = net_dontwait(s, flags);
    int k = sendto(s->s, buf, clamp(n), net_send_flags(flags), (struct sockaddr *)&ss, len);
    int e = k == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    return k == SOCKET_ERROR ? net_wsa(e) : k;
}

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
static void net_tlv_pktinfo(NetOut *o, const struct sockaddr *sa, int len, unsigned ifindex) {
    unsigned char v[4 + NET_ADDR_MAX];
    net_put32(v, ifindex);
    int k = net_addr_out(sa, len, (char *)v + 4, NET_ADDR_MAX);
    if (k > 0) net_tlv(o, NET_CM_PKTINFO, v, 4 + k);
}
static void net_tlv_int(NetOut *o, int type, int value) {
    unsigned char b = (unsigned char)value;
    net_tlv(o, type, &b, 1);
}
/* WSARecvMsg, an extension of Winsock's, through its pointer */
static LPFN_WSARECVMSG net_wsarecvmsg(SOCKET s) {
    static LPFN_WSARECVMSG found = NULL;   /* the same whichever thread asks for it */
    LPFN_WSARECVMSG f = __atomic_load_n(&found, __ATOMIC_RELAXED);
    if (!f) {
        GUID g = WSAID_WSARECVMSG;
        DWORD bytes = 0;
        if (WSAIoctl(s, SIO_GET_EXTENSION_FUNCTION_POINTER, &g, sizeof g, &f, sizeof f, &bytes, NULL, NULL) != 0) return NULL;
        __atomic_store_n(&found, f, __ATOMIC_RELAXED);
    }
    return f;
}

int64_t sys_net_recvmsg(int h, char *buf, int64_t n, int flags, char *meta, int cap, int *mlen) {
    struct sockaddr_storage ss;
    WSAMSG m;
    WSABUF b;
    union { WSACMSGHDR align; char bytes[512]; } control;
    DWORD got = 0;
    NET_SOCK(s, h);
    if (cap < 3) return -EINVAL;
    LPFN_WSARECVMSG recvmsg_ = net_wsarecvmsg(s->s);
    if (!recvmsg_) return -ENOSYS;
    memset(&m, 0, sizeof m);
    memset(&ss, 0, sizeof ss);
    b.buf = buf;
    b.len = (ULONG)clamp(n);
    m.name = (LPSOCKADDR)&ss;
    m.namelen = sizeof ss;
    m.lpBuffers = &b;
    m.dwBufferCount = 1;
    m.Control.buf = control.bytes;
    m.Control.len = sizeof control.bytes;
    m.dwFlags = (DWORD)net_recv_flags(flags);
    int t = net_dontwait(s, flags);
    int r = recvmsg_(s->s, &m, &got, NULL, NULL);
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    int truncated = (m.dwFlags & MSG_TRUNC) != 0;
    if (r == SOCKET_ERROR) {
        if (e == WSAEMSGSIZE) { got = b.len; truncated = 1; }
        else return net_received(s, r, e, n);
    }
    NetOut o = { (unsigned char *)meta, 2, cap };
    int a = net_addr_out((struct sockaddr *)&ss, m.namelen, meta + 2, cap - 2);
    if (a < 0) return a;
    o.at += a;
    for (WSACMSGHDR *c = WSA_CMSG_FIRSTHDR(&m); c; c = WSA_CMSG_NXTHDR(&m, c)) {
        const unsigned char *d = WSA_CMSG_DATA(c);
        int value;
        if (c->cmsg_level == IPPROTO_IP && c->cmsg_type == IP_PKTINFO) {
            IN_PKTINFO pi;
            struct sockaddr_in in;
            memcpy(&pi, d, sizeof pi);
            memset(&in, 0, sizeof in);
            in.sin_family = AF_INET;
            in.sin_addr = pi.ipi_addr;
            net_tlv_pktinfo(&o, (struct sockaddr *)&in, sizeof in, (unsigned)pi.ipi_ifindex);
        } else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_PKTINFO) {
            IN6_PKTINFO pi;
            struct sockaddr_in6 in6;
            memcpy(&pi, d, sizeof pi);
            memset(&in6, 0, sizeof in6);
            in6.sin6_family = AF_INET6;
            in6.sin6_addr = pi.ipi6_addr;
            net_tlv_pktinfo(&o, (struct sockaddr *)&in6, sizeof in6, (unsigned)pi.ipi6_ifindex);
        } else if (c->cmsg_level == IPPROTO_IP && (c->cmsg_type == IP_TOS || c->cmsg_type == IP_RECVTOS)) {
            net_tlv_int(&o, NET_CM_TCLASS, d[0]);
        } else if (c->cmsg_level == IPPROTO_IPV6 && (c->cmsg_type == IPV6_TCLASS || c->cmsg_type == IPV6_RECVTCLASS)) {
            memcpy(&value, d, sizeof value);
            net_tlv_int(&o, NET_CM_TCLASS, value);
        } else if (c->cmsg_level == IPPROTO_IP && (c->cmsg_type == IP_TTL || c->cmsg_type == IP_RECVTTL)) {
            memcpy(&value, d, sizeof value);
            net_tlv_int(&o, NET_CM_HOPLIMIT, value);
        } else if (c->cmsg_level == IPPROTO_IPV6 && c->cmsg_type == IPV6_HOPLIMIT) {
            memcpy(&value, d, sizeof value);
            net_tlv_int(&o, NET_CM_HOPLIMIT, value);
        }
    }
    if (truncated) net_tlv(&o, NET_CM_TRUNC, NULL, 0);
    if (m.dwFlags & MSG_CTRUNC) net_tlv(&o, NET_CM_CTRUNC, NULL, 0);
    net_put16((unsigned char *)meta, (unsigned)o.at);
    *mlen = o.at;
    return (int64_t)got;
}

/* the source (PKTINFO) alone is said: Winsock sets no traffic class or
   segment size this way that POSIX's records name */
int64_t sys_net_sendmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                        const char *meta, int mn) {
    struct sockaddr_storage ss;
    int len = 0, at, alen;
    WSABUF small[NET_BUFS], *b;
    WSAMSG m;
    union { WSACMSGHDR align; char bytes[256]; } control;
    const unsigned char *p = (const unsigned char *)meta;
    DWORD sent = 0;
    size_t used = 0;
    NET_SOCK(s, h);
    if (mn < 1 || count < 0) return -EINVAL;
    alen = p[0] == 4 ? 7 : p[0] == 6 ? 27 : p[0] == 1 && mn >= 3 ? 3 + (int)net_get16(p + 1) : 1;
    if (alen > mn) return -EINVAL;
    if (p[0] != 0) {
        int r = net_addr_in(meta, alen, &ss, &len);
        if (r < 0) return r;
    }
    memset(&m, 0, sizeof m);
    memset(&control, 0, sizeof control);
    m.name = p[0] != 0 ? (LPSOCKADDR)&ss : NULL;
    m.namelen = len;
    for (at = alen; at + 2 <= mn; ) {
        int type = p[at], vn = p[at + 1];
        const unsigned char *v = p + at + 2;
        if (at + 2 + vn > mn) return -EINVAL;
        WSACMSGHDR *c = (WSACMSGHDR *)(void *)(control.bytes + used);
        if (type == NET_CM_PKTINFO && vn >= 5) {
            struct sockaddr_storage src;
            int sl, r = net_addr_in((const char *)v + 4, vn - 4, &src, &sl);
            if (r < 0) return r;
            if (src.ss_family == AF_INET6) {
                IN6_PKTINFO pi;
                memset(&pi, 0, sizeof pi);
                pi.ipi6_addr = ((struct sockaddr_in6 *)(void *)&src)->sin6_addr;
                pi.ipi6_ifindex = net_get32(v);
                if (used + WSA_CMSG_SPACE(sizeof pi) > sizeof control.bytes) return -EINVAL;
                c->cmsg_level = IPPROTO_IPV6; c->cmsg_type = IPV6_PKTINFO; c->cmsg_len = WSA_CMSG_LEN(sizeof pi);
                memcpy(WSA_CMSG_DATA(c), &pi, sizeof pi);
                used += WSA_CMSG_SPACE(sizeof pi);
            } else {
                IN_PKTINFO pi;
                memset(&pi, 0, sizeof pi);
                pi.ipi_addr = ((struct sockaddr_in *)(void *)&src)->sin_addr;
                pi.ipi_ifindex = net_get32(v);
                if (used + WSA_CMSG_SPACE(sizeof pi) > sizeof control.bytes) return -EINVAL;
                c->cmsg_level = IPPROTO_IP; c->cmsg_type = IP_PKTINFO; c->cmsg_len = WSA_CMSG_LEN(sizeof pi);
                memcpy(WSA_CMSG_DATA(c), &pi, sizeof pi);
                used += WSA_CMSG_SPACE(sizeof pi);
            }
        } else if (type == NET_CM_TCLASS || type == NET_CM_SEGMENT) {
            return -ENOPROTOOPT;
        } else return -EINVAL;
        at += 2 + vn;
    }
    m.Control.buf = used ? control.bytes : NULL;
    m.Control.len = (ULONG)used;
    if (count < 0 || !(b = net_wsabufs(bufs, lens, count, small))) return -ENOMEM;
    m.lpBuffers = b;
    m.dwBufferCount = (DWORD)count;
    int t = net_dontwait(s, flags);
    int r = WSASendMsg(s->s, &m, (DWORD)net_send_flags(flags), &sent, NULL, NULL);
    int e = r == SOCKET_ERROR ? WSAGetLastError() : 0;
    net_dontwait_end(s, t);
    if (b != small) free(b);
    return r == SOCKET_ERROR ? net_wsa(e) : (int64_t)sent;
}

/* Winsock has no batches: one datagram at a time, the second and later
   without waiting */
#define NET_BATCH 64
int sys_net_recvmmsg(int h, char *buf, const int64_t *offs, const int64_t *lens, int count, int flags,
                     char *meta, int cap) {
    NetOut o = { (unsigned char *)meta, 0, cap };
    int i;
    if (count <= 0) return -EINVAL;
    if (count > NET_BATCH) count = NET_BATCH;
    for (i = 0; i < count; i++) {
        char addr[NET_ADDR_MAX];
        int alen = 0;
        if (o.at + 5 + NET_ADDR_MAX > o.cap) break;
        int64_t got = sys_net_recvfrom(h, buf + offs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0), addr, sizeof addr, &alen);
        if (got < 0) return i > 0 ? i : (int)got;
        net_put32(o.p + o.at, (uint32_t)got);
        o.p[o.at + 4] = 0;
        memcpy(o.p + o.at + 5, addr, (size_t)alen);
        o.at += 5 + alen;
    }
    return i;
}

int sys_net_sendmmsg(int h, const char *const *bufs, const int64_t *lens, int count, int flags,
                     const char *const *addrs, const int *alens) {
    int i;
    if (count <= 0) return -EINVAL;
    if (count > NET_BATCH) count = NET_BATCH;
    for (i = 0; i < count; i++) {
        int64_t r = alens[i] > 1 ? sys_net_sendto(h, bufs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0), addrs[i], alens[i])
                                 : sys_net_send(h, bufs[i], lens[i], flags | (i > 0 ? NET_MSG_DONTWAIT : 0));
        if (r < 0) return i > 0 ? i : (int)r;
    }
    return i;
}

int sys_net_shutdown(int h, int how) {
    if (how < 0 || how > 2) return -EINVAL;
    return sys_shutdown(h, how) == 0 ? 0 : net_last();
}

int sys_net_close(int h) {
    if (!sock_of(h)) return -ENOTSOCK;
    return sys_close_fd(h) == 0 ? 0 : net_last();
}

int sys_net_local(int h, char *addr, int cap) {
    struct sockaddr_storage ss;
    int len = sizeof ss;
    NET_SOCK(s, h);
    if (s->pair) return net_unnamed(AF_UNIX, addr, cap);
    if (getsockname(s->s, (struct sockaddr *)&ss, &len) != 0) {
        if (WSAGetLastError() == WSAEINVAL && s->domain >= 0) return net_unnamed(s->domain, addr, cap);
        return NET_WSA();
    }
    return net_addr_out((struct sockaddr *)&ss, len, addr, cap);
}

int sys_net_peer(int h, char *addr, int cap) {
    struct sockaddr_storage ss;
    int len = sizeof ss;
    NET_SOCK(s, h);
    if (s->pair) return net_unnamed(AF_UNIX, addr, cap);
    if (getpeername(s->s, (struct sockaddr *)&ss, &len) != 0) return NET_WSA();
    return net_addr_out((struct sockaddr *)&ss, len, addr, cap);
}

static int net_opt_name(int opt, int af, int *level, int *name) {
    int v6 = af == AF_INET6;
    switch (opt) {
    case NET_OPT_EXCLUSIVEADDRUSE: *level = SOL_SOCKET; *name = SO_EXCLUSIVEADDRUSE; return 0;
    case NET_OPT_KEEPALIVE: *level = SOL_SOCKET; *name = SO_KEEPALIVE; return 0;
    case NET_OPT_KEEPIDLE: *level = IPPROTO_TCP; *name = TCP_KEEPALIVE; return 0;
    case NET_OPT_KEEPINTVL: *level = IPPROTO_TCP; *name = TCP_KEEPINTVL; return 0;
    case NET_OPT_KEEPCNT: *level = IPPROTO_TCP; *name = TCP_KEEPCNT; return 0;
    case NET_OPT_SNDBUF: *level = SOL_SOCKET; *name = SO_SNDBUF; return 0;
    case NET_OPT_RCVBUF: *level = SOL_SOCKET; *name = SO_RCVBUF; return 0;
    case NET_OPT_BROADCAST: *level = SOL_SOCKET; *name = SO_BROADCAST; return 0;
    case NET_OPT_OOBINLINE: *level = SOL_SOCKET; *name = SO_OOBINLINE; return 0;
    case NET_OPT_DONTROUTE: *level = SOL_SOCKET; *name = SO_DONTROUTE; return 0;
    case NET_OPT_DEBUG: *level = SOL_SOCKET; *name = SO_DEBUG; return 0;
    case NET_OPT_ACCEPTCONN: *level = SOL_SOCKET; *name = SO_ACCEPTCONN; return 0;
    case NET_OPT_NODELAY: *level = IPPROTO_TCP; *name = TCP_NODELAY; return 0;
    case NET_OPT_FASTOPEN: *level = IPPROTO_TCP; *name = TCP_FASTOPEN; return 0;
    case NET_OPT_V6ONLY: *level = IPPROTO_IPV6; *name = IPV6_V6ONLY; return 0;
    case NET_OPT_TTL:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_UNICAST_HOPS; } else { *level = IPPROTO_IP; *name = IP_TTL; }
        return 0;
    case NET_OPT_TCLASS:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_TCLASS; } else { *level = IPPROTO_IP; *name = IP_TOS; }
        return 0;
    case NET_OPT_DONTFRAG:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_DONTFRAG; } else { *level = IPPROTO_IP; *name = IP_DONTFRAGMENT; }
        return 0;
    case NET_OPT_MTU:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MTU; } else { *level = IPPROTO_IP; *name = IP_MTU; }
        return 0;
    case NET_OPT_MCAST_TTL:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MULTICAST_HOPS; } else { *level = IPPROTO_IP; *name = IP_MULTICAST_TTL; }
        return 0;
    case NET_OPT_MCAST_LOOP:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_MULTICAST_LOOP; } else { *level = IPPROTO_IP; *name = IP_MULTICAST_LOOP; }
        return 0;
    case NET_OPT_RECV_PKTINFO:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_PKTINFO; } else { *level = IPPROTO_IP; *name = IP_PKTINFO; }
        return 0;
    case NET_OPT_RECV_TCLASS:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_RECVTCLASS; } else { *level = IPPROTO_IP; *name = IP_RECVTOS; }
        return 0;
    case NET_OPT_RECV_HOPLIMIT:
        if (v6) { *level = IPPROTO_IPV6; *name = IPV6_HOPLIMIT; } else { *level = IPPROTO_IP; *name = IP_RECVTTL; }
        return 0;
    default:
        return -ENOPROTOOPT;
    }
}
static int net_sock_family(Sock *s) {
    if (s->domain >= 0) return s->domain;
    struct sockaddr_storage ss;
    int len = sizeof ss;
    return getsockname(s->s, (struct sockaddr *)&ss, &len) == 0 ? ss.ss_family : -1;
}

/* SO_REUSEADDR is what POSIX's means, which is Winsock's own way: it is
   only remembered (sys_setsockopt) */
int64_t sys_net_getopt(int h, int opt) {
    int level, name, value = 0, len = sizeof value;
    NET_SOCK(s, h);
    int af = net_sock_family(s);
    switch (opt) {
    case NET_OPT_REUSEADDR: return s->reuseaddr;
    case NET_OPT_LINGER: {
        struct linger l;
        len = sizeof l;
        if (getsockopt(s->s, SOL_SOCKET, SO_LINGER, (char *)&l, &len) != 0) return NET_WSA();
        return l.l_onoff ? (int64_t)l.l_linger + 1 : 0;
    }
    case NET_OPT_ERROR: {
        if (getsockopt(s->s, SOL_SOCKET, SO_ERROR, (char *)&value, &len) != 0) return NET_WSA();
        if (value) return errno_of_wsa(value);
        /* a connected datagram socket hears that its peer's port is
           unreachable on its next receive, never in SO_ERROR, where POSIX
           keeps it until it is read: a receive that peeks finds it, and
           takes it, as reading SO_ERROR does (sys_getsockopt) */
        if (s->type == SOCK_DGRAM && s->connected) {
            u_long on = 1, off = (u_long)s->nonblocking;
            char byte;
            ioctlsocket(s->s, FIONBIO, &on);
            if (recv(s->s, &byte, 1, MSG_PEEK) == SOCKET_ERROR && WSAGetLastError() == WSAECONNRESET) value = ECONNREFUSED;
            ioctlsocket(s->s, FIONBIO, &off);
            return value;
        }
        return 0;
    }
    case NET_OPT_TYPE: return net_kind_of(s->type);
    case NET_OPT_NREAD: case NET_OPT_ATMARK: {
        int r = sys_socket_query(h, opt == NET_OPT_NREAD ? 0 : 1);
        return r < 0 ? net_last() : r;
    }
    case NET_OPT_DOMAIN:
        return af == AF_INET ? NET_INET : af == AF_INET6 ? NET_INET6 : af == AF_UNIX ? NET_UNIX : -EBADF;
    case NET_OPT_USER_TIMEOUT: {
        DWORD seconds = 0;
        len = sizeof seconds;
        if (getsockopt(s->s, IPPROTO_TCP, TCP_MAXRT, (char *)&seconds, &len) != 0) return NET_WSA();
        return (int64_t)seconds * 1000;
    }
    case NET_OPT_MCAST_IF: {
        DWORD v = 0;
        len = sizeof v;
        if (getsockopt(s->s, af == AF_INET6 ? IPPROTO_IPV6 : IPPROTO_IP, af == AF_INET6 ? IPV6_MULTICAST_IF : IP_MULTICAST_IF,
                       (char *)&v, &len) != 0) return NET_WSA();
        return af == AF_INET6 ? (int64_t)v : (int64_t)ntohl(v);
    }
    default: break;
    }
    int r = net_opt_name(opt, af, &level, &name);
    if (r < 0) return r;
    if (getsockopt(s->s, level, name, (char *)&value, &len) != 0) return NET_WSA();
    return value;
}

int sys_net_setopt(int h, int opt, int64_t v) {
    int level, name, value = (int)v;
    NET_SOCK(s, h);
    int af = net_sock_family(s);
    switch (opt) {
    case NET_OPT_REUSEADDR: return sys_setsockopt(h, SOL_SOCKET, SO_REUSEADDR, value) == 0 ? 0 : net_last();
    case NET_OPT_LINGER: {
        struct linger l;
        l.l_onoff = v >= 0;
        l.l_linger = (u_short)(v >= 0 ? v : 0);
        return setsockopt(s->s, SOL_SOCKET, SO_LINGER, (const char *)&l, sizeof l) == 0 ? 0 : NET_WSA();
    }
    case NET_OPT_USER_TIMEOUT: {
        DWORD seconds = v <= 0 ? 0 : (DWORD)((v + 999) / 1000);
        return setsockopt(s->s, IPPROTO_TCP, TCP_MAXRT, (const char *)&seconds, sizeof seconds) == 0 ? 0 : NET_WSA();
    }
    case NET_OPT_MCAST_IF: {
        DWORD d = af == AF_INET6 ? (DWORD)value : htonl((DWORD)value);
        return setsockopt(s->s, af == AF_INET6 ? IPPROTO_IPV6 : IPPROTO_IP, af == AF_INET6 ? IPV6_MULTICAST_IF : IP_MULTICAST_IF,
                          (const char *)&d, sizeof d) == 0 ? 0 : NET_WSA();
    }
    case NET_OPT_ERROR: case NET_OPT_TYPE: case NET_OPT_NREAD: case NET_OPT_ATMARK: case NET_OPT_DOMAIN:
    case NET_OPT_MTU: case NET_OPT_ACCEPTCONN:
        return -EINVAL;
    default: break;
    }
    int r = net_opt_name(opt, af, &level, &name);
    if (r < 0) return r;
    if (setsockopt(s->s, level, name, (const char *)&value, sizeof value) != 0) return NET_WSA();
    /* kept for remake (sys_setsockopt): a socket made again keeps it */
    if (s->noptions < SOCK_OPTIONS) {
        int i;
        for (i = 0; i < s->noptions; i++) if (s->options[i].level == level && s->options[i].name == name) break;
        s->options[i].level = level;
        s->options[i].name = name;
        s->options[i].value = value;
        if (i == s->noptions) s->noptions++;
    }
    return 0;
}

/* a membership: the interface (4), the group, a source or the family 0 */
int sys_net_setopt_bytes(int h, int opt, const char *value, int n) {
    const unsigned char *p = (const unsigned char *)value;
    NET_SOCK(s, h);
    if (opt != NET_OPT_JOIN && opt != NET_OPT_LEAVE) return -ENOPROTOOPT;
    struct sockaddr_storage group, source;
    int gl, sl, glen, r, join = opt == NET_OPT_JOIN;
    if (n < 6) return -EINVAL;
    unsigned ifindex = net_get32(p);
    glen = p[4] == 4 ? 7 : p[4] == 6 ? 27 : 0;
    if (glen == 0 || 4 + glen > n) return -EINVAL;
    if ((r = net_addr_in(value + 4, glen, &group, &gl)) < 0) return r;
    if (4 + glen < n && p[4 + glen] != 0) {
        if ((r = net_addr_in(value + 4 + glen, n - 4 - glen, &source, &sl)) < 0) return r;
        if (source.ss_family != group.ss_family) return -EINVAL;
        struct group_source_req gsr;
        memset(&gsr, 0, sizeof gsr);
        gsr.gsr_interface = ifindex;
        memcpy(&gsr.gsr_group, &group, (size_t)gl);
        memcpy(&gsr.gsr_source, &source, (size_t)sl);
        return setsockopt(s->s, group.ss_family == AF_INET6 ? IPPROTO_IPV6 : IPPROTO_IP,
                          join ? MCAST_JOIN_SOURCE_GROUP : MCAST_LEAVE_SOURCE_GROUP, (const char *)&gsr, sizeof gsr) == 0
            ? 0 : NET_WSA();
    }
    if (group.ss_family == AF_INET6) {
        struct ipv6_mreq mr;
        mr.ipv6mr_multiaddr = ((struct sockaddr_in6 *)(void *)&group)->sin6_addr;
        mr.ipv6mr_interface = ifindex;
        return setsockopt(s->s, IPPROTO_IPV6, join ? IPV6_ADD_MEMBERSHIP : IPV6_DROP_MEMBERSHIP, (const char *)&mr, sizeof mr) == 0
            ? 0 : NET_WSA();
    }
    struct ip_mreq mr;
    mr.imr_multiaddr = ((struct sockaddr_in *)(void *)&group)->sin_addr;
    mr.imr_interface.s_addr = htonl(ifindex);   /* 0.0.0.0/8: an interface's index */
    return setsockopt(s->s, IPPROTO_IP, join ? IP_ADD_MEMBERSHIP : IP_DROP_MEMBERSHIP, (const char *)&mr, sizeof mr) == 0
        ? 0 : NET_WSA();
}

int sys_net_getopt_bytes(int h, int opt, char *out, int cap) {
    (void)out; (void)cap;
    if (!sock_of(h)) return -ENOTSOCK;
    (void)opt;
    return -ENOPROTOOPT;
}

/* ---- waiting: WSAPoll, which nothing interrupts, in slices of 50 ms
   where the user's interrupt is caught */
static int64_t net_now_us(void) { return sys_clock_ns() / 1000; }
static int net_slice(int64_t deadline, const volatile int *interrupt) {
    int64_t left = deadline < 0 ? -1 : deadline - net_now_us();
    int ms = left < 0 && deadline < 0 ? -1 : left <= 0 ? 0 : left / 1000 >= INT_MAX ? INT_MAX : (int)((left + 999) / 1000);
    if (interrupt && (ms < 0 || ms > 50)) ms = 50;
    return ms;
}
static short net_wsapoll_events(int events) {
    return (short)(((events & NET_EV_READ) ? POLLRDNORM : 0) | ((events & NET_EV_WRITE) ? POLLWRNORM : 0) |
                   ((events & NET_EV_PRI) ? POLLRDBAND : 0));
}
static int net_wsapoll_seen(short r) {
    int e = 0;
    if (r & POLLRDNORM) e |= NET_EV_READ;
    if (r & POLLWRNORM) e |= NET_EV_WRITE;
    if (r & POLLRDBAND) e |= NET_EV_PRI;
    if (r & POLLHUP) e |= NET_EV_HUP | NET_EV_READ;
    if (r & POLLERR) e |= NET_EV_ERR | NET_EV_READ | NET_EV_WRITE;
    if (r & POLLNVAL) e |= NET_EV_ERR;
    return e;
}

int sys_net_wait(int h, int events, int64_t microseconds, const volatile int *interrupt) {
    WSAPOLLFD p;
    int64_t deadline = microseconds < 0 ? -1 : net_now_us() + microseconds;
    int was = interrupted(interrupt);
    NET_SOCK(s, h);
    for (;;) {
        p.fd = s->s;
        p.events = net_wsapoll_events(events);
        p.revents = 0;
        int k = WSAPoll(&p, 1, net_slice(deadline, interrupt));
        if (k == SOCKET_ERROR) return NET_WSA();
        if (k > 0) return net_wsapoll_seen(p.revents);
        if (!was && interrupted(interrupt)) return -EINTR;
        if (deadline >= 0 && net_now_us() >= deadline) return 0;
        s = sock_of(h);
        if (!s) return -EBADF;
    }
}

/* Pollers: the handles, their events and tokens, asked with WSAPoll at
   each wait (a socket may be made again under its handle: sys_connect) */
typedef struct { int n, cap; int *hs, *events, *tokens; } NetPoller;
static Table net_pollers;

int sys_net_poller_new(int portable) {
    (void)portable;
    NetPoller *q = calloc(1, sizeof *q);
    int i = q ? table_put(&net_pollers, -1, q) : -1;
    if (i < 0) { free(q); return -ENOMEM; }
    return i;
}

int sys_net_poller_ctl(int p, int h, int events, int token) {
    NetPoller *q = table_look(&net_pollers, p, 0);
    int i;
    if (!q) return -EBADF;
    if (token < 0) return -EINVAL;
    for (i = 0; i < q->n; i++) if (q->hs[i] == h) break;
    if (events == 0) {
        if (i < q->n) { q->n--; q->hs[i] = q->hs[q->n]; q->events[i] = q->events[q->n]; q->tokens[i] = q->tokens[q->n]; }
        return 0;
    }
    if (!sock_of(h)) return -ENOTSOCK;
    if (i == q->n) {
        if (q->n == q->cap) {
            int cap = q->cap ? q->cap * 2 : 16;
            int *hs = realloc(q->hs, (size_t)cap * sizeof *hs);
            if (!hs) return -ENOMEM;
            q->hs = hs;
            int *ev = realloc(q->events, (size_t)cap * sizeof *ev);
            if (!ev) return -ENOMEM;
            q->events = ev;
            int *tk = realloc(q->tokens, (size_t)cap * sizeof *tk);
            if (!tk) return -ENOMEM;
            q->tokens = tk;
            q->cap = cap;
        }
        q->n++;
        q->hs[i] = h;
    }
    q->events[i] = events;
    q->tokens[i] = token;
    return 0;
}

int sys_net_poller_wait(int p, char *out, int cap, int64_t microseconds, const volatile int *interrupt) {
    NetPoller *q = table_look(&net_pollers, p, 0);
    unsigned char *o = (unsigned char *)out;
    int max = cap / 8;
    int64_t deadline = microseconds < 0 ? -1 : net_now_us() + microseconds;
    int was = interrupted(interrupt);
    if (!q) return -EBADF;
    if (max <= 0) return -EINVAL;
    WSAPOLLFD *items = malloc((size_t)(q->n > 0 ? q->n : 1) * sizeof *items);
    int *which = malloc((size_t)(q->n > 0 ? q->n : 1) * sizeof *which);
    if (!items || !which) { free(items); free(which); return -ENOMEM; }
    for (;;) {
        int got = 0, m = 0;
        /* a handle that is no longer a socket is seen at once, as an error */
        for (int i = 0; i < q->n; i++) {
            Sock *s = sock_of(q->hs[i]);
            if (!s) {
                if (got < max) { net_put32(o + 8 * got, (uint32_t)q->tokens[i]); net_put32(o + 8 * got + 4, NET_EV_ERR); got++; }
                continue;
            }
            items[m].fd = s->s;
            items[m].events = net_wsapoll_events(q->events[i]);
            items[m].revents = 0;
            which[m++] = i;
        }
        if (got > 0) { free(items); free(which); return got; }
        int slice = net_slice(deadline, interrupt), k;
        if (m > 0) k = WSAPoll(items, (ULONG)m, slice);
        else { if (slice < 0) slice = 50; Sleep((DWORD)slice); k = 0; }
        if (k == SOCKET_ERROR) { int e = WSAGetLastError(); free(items); free(which); return net_wsa(e); }
        if (k > 0) {
            for (int j = 0; j < m && got < max; j++)
                if (items[j].revents) {
                    net_put32(o + 8 * got, (uint32_t)q->tokens[which[j]]);
                    net_put32(o + 8 * got + 4, (uint32_t)net_wsapoll_seen(items[j].revents));
                    got++;
                }
            free(items);
            free(which);
            return got;
        }
        int stopped = !was && interrupted(interrupt);
        if (stopped || (deadline >= 0 && net_now_us() >= deadline)) {
            free(items);
            free(which);
            return stopped ? -EINTR : 0;
        }
    }
}

int sys_net_poller_waits_for(int p, int *h, int *events, int cap) {
    NetPoller *q = table_look(&net_pollers, p, 0);
    if (!q) return -EBADF;
    for (int i = 0; i < q->n && i < cap; i++) { h[i] = q->hs[i]; events[i] = q->events[i]; }
    return q->n;
}

int sys_net_poller_close(int p, int *fd) {
    NetPoller *q = table_look(&net_pollers, p, 1);
    *fd = -1;
    if (!q) return -EBADF;
    free(q->hs);
    free(q->events);
    free(q->tokens);
    free(q);
    return 0;
}

int sys_net_poller_backend(int p) { return table_look(&net_pollers, p, 0) ? 2 : -EBADF; }

/* ---- names */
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
/* a string of Windows' UTF-16, as WTF-8 */
static void nb_wide(NetBuf *b, const WCHAR *w) {
    char *s = w ? text8(w, wcslen(w), NULL) : NULL;
    nb_string(b, s);
    free(s);
}
static void nb_addr(NetBuf *b, const struct sockaddr *sa, int len) {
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
    case WSAHOST_NOT_FOUND: case WSANO_DATA: return 1;
    case WSATRY_AGAIN: return 2;
    case WSANO_RECOVERY: return 3;
    case WSAEAFNOSUPPORT: return 4;
    case WSATYPE_NOT_FOUND: return 5;
    case WSA_NOT_ENOUGH_MEMORY: return 6;
    case WSAEINVAL: return 7;
    case WSAESOCKTNOSUPPORT: return 8;
    default: return 9;
    }
}
/* WTF-8 to UTF-16 for a name, NULL for none ("") */
static int net_wide(const char *s, WCHAR **out) {
    *out = NULL;
    if (!s || !*s) return 0;
    *out = text16(s, strlen(s), NULL);
    return *out ? 0 : -1;
}

char *sys_net_resolve(const char *host, const char *service, int family, int kind, int flags, int *n) {
    NetBuf b = { NULL, 0, 0, 0 };
    ADDRINFOW hints, *res = NULL, *ai;
    WCHAR *h16, *s16;
    unsigned count = 0;
    if (winsock() != 0) { nb_u32(&b, (uint32_t)-ENOSYS); return nb_done(&b, n); }
    if (net_wide(host, &h16) != 0) { nb_u32(&b, 1); return nb_done(&b, n); }
    if (net_wide(service, &s16) != 0) { free(h16); nb_u32(&b, 5); return nb_done(&b, n); }
    memset(&hints, 0, sizeof hints);
    hints.ai_family = family == 1 ? AF_INET : family == 2 ? AF_INET6 : AF_UNSPEC;
    hints.ai_socktype = kind == 1 ? SOCK_STREAM : kind == 2 ? SOCK_DGRAM : 0;
    hints.ai_flags = ((flags & 1) ? AI_PASSIVE : 0) | ((flags & 2) ? AI_NUMERICHOST : 0) |
                     ((flags & 4) ? AI_NUMERICSERV : 0) | ((flags & 8) ? AI_ADDRCONFIG : 0) |
                     ((flags & 16) ? AI_CANONNAME : 0);
    int e = GetAddrInfoW(h16, s16, &hints, &res);
    free(h16);
    free(s16);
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
        nb_addr(&b, ai->ai_addr, (int)ai->ai_addrlen);
        count++;
    }
    nb_wide(&b, res && (flags & 16) ? res->ai_canonname : NULL);
    FreeAddrInfoW(res);
    return nb_done(&b, n);
}

char *sys_net_nameinfo(const char *addr, int an, int flags, int *n) {
    NetBuf b = { NULL, 0, 0, 0 };
    struct sockaddr_storage ss;
    WCHAR host[NI_MAXHOST], serv[NI_MAXSERV];
    int len, r;
    if (winsock() != 0) { nb_u32(&b, (uint32_t)-ENOSYS); return nb_done(&b, n); }
    if ((r = net_addr_in(addr, an, &ss, &len)) < 0) { nb_u32(&b, (uint32_t)r); return nb_done(&b, n); }
    int f = ((flags & 1) ? NI_NUMERICHOST : 0) | ((flags & 2) ? NI_NUMERICSERV : 0) |
            ((flags & 4) ? NI_NAMEREQD : 0) | ((flags & 8) ? NI_DGRAM : 0) | ((flags & 16) ? NI_NOFQDN : 0);
    int e = GetNameInfoW((struct sockaddr *)&ss, len, host, NI_MAXHOST, serv, NI_MAXSERV, f);
    if (e != 0) { nb_u32(&b, (uint32_t)net_eai(e)); return nb_done(&b, n); }
    nb_u32(&b, 0);
    nb_wide(&b, host);
    nb_wide(&b, serv);
    return nb_done(&b, n);
}

/* the adapters, NULL with *e the error */
static IP_ADAPTER_ADDRESSES *net_adapters(int *e) {
    ULONG size = 16384, r = ERROR_BUFFER_OVERFLOW;
    IP_ADAPTER_ADDRESSES *aa = NULL;
    for (int tries = 0; tries < 4 && r == ERROR_BUFFER_OVERFLOW; tries++) {
        free(aa);
        aa = malloc(size);
        if (!aa) { *e = ENOMEM; return NULL; }
        r = GetAdaptersAddresses(AF_UNSPEC, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER,
                                 NULL, aa, &size);
    }
    if (r != NO_ERROR) { free(aa); *e = r == ERROR_NO_DATA ? 0 : errno_of_win(r); return NULL; }
    return aa;
}
static unsigned net_adapter_index(const IP_ADAPTER_ADDRESSES *a) { return a->IfIndex ? a->IfIndex : a->Ipv6IfIndex; }

char *sys_net_interfaces(int *n) {
    NetBuf b = { NULL, 0, 0, 0 };
    int e = 0;
    unsigned count = 0;
    IP_ADAPTER_ADDRESSES *all = net_adapters(&e), *a;
    if (!all && e) { nb_u32(&b, (uint32_t)net_fail(e)); return nb_done(&b, n); }
    for (a = all; a; a = a->Next) count++;
    nb_u32(&b, 0);
    nb_u16(&b, count);
    for (a = all; a; a = a->Next) {
        unsigned flags = 0, naddr = 0;
        if (a->OperStatus == IfOperStatusUp) flags |= 1 | 2;
        if (a->IfType == IF_TYPE_SOFTWARE_LOOPBACK) flags |= 4;
        if (!(a->Flags & IP_ADAPTER_NO_MULTICAST)) flags |= 8;
        if (a->IfType == IF_TYPE_PPP) flags |= 16;
        if (a->IfType == IF_TYPE_ETHERNET_CSMACD || a->IfType == IF_TYPE_IEEE80211) flags |= 32;
        nb_wide(&b, a->FriendlyName);
        nb_u32(&b, net_adapter_index(a));
        nb_u32(&b, flags);
        nb_u32(&b, a->Mtu == (ULONG)-1 ? 0 : a->Mtu);
        unsigned hw = a->PhysicalAddressLength <= 32 ? a->PhysicalAddressLength : 0;
        nb_u8(&b, hw);
        nb_bytes(&b, a->PhysicalAddress, hw);
        for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) naddr++;
        nb_u16(&b, naddr);
        for (IP_ADAPTER_UNICAST_ADDRESS *u = a->FirstUnicastAddress; u; u = u->Next) {
            nb_u8(&b, u->OnLinkPrefixLength);
            nb_addr(&b, u->Address.lpSockaddr, u->Address.iSockaddrLength);
        }
    }
    free(all);
    return nb_done(&b, n);
}

/* an interface by the name it shows (its friendly name) */
int sys_net_if_index(const char *name) {
    int e = 0, found = 0;
    IP_ADAPTER_ADDRESSES *all = net_adapters(&e), *a;
    for (a = all; a && !found; a = a->Next) {
        char *s = text8(a->FriendlyName, wcslen(a->FriendlyName), NULL);
        if (s && strcmp(s, name) == 0) found = (int)net_adapter_index(a);
        free(s);
    }
    free(all);
    return found;
}

char *sys_net_if_name(int index) {
    int e = 0;
    char *found = NULL;
    IP_ADAPTER_ADDRESSES *all = net_adapters(&e), *a;
    for (a = all; a && !found; a = a->Next)
        if ((int)net_adapter_index(a) == index && index > 0) found = text8(a->FriendlyName, wcslen(a->FriendlyName), NULL);
    free(all);
    return found;
}

/* TransmitFile wants an overlapped wait of its own; the library copies */
int64_t sys_net_sendfile(int h, int fd, int64_t offset, int64_t n) {
    (void)h; (void)fd; (void)offset; (void)n;
    return -ENOSYS;
}

/* IcmpSendEcho2 and Icmp6SendEcho2 (iphlpapi), which need no privilege */
static int net_icmp_status(ULONG status) {
    switch (status) {
    case IP_SUCCESS: return 0;
    case IP_REQ_TIMED_OUT: return ETIMEDOUT;
    case IP_DEST_NET_UNREACHABLE: return ENETUNREACH;
    case IP_DEST_HOST_UNREACHABLE: case IP_DEST_PROT_UNREACHABLE: case IP_DEST_PORT_UNREACHABLE:
    case IP_TTL_EXPIRED_TRANSIT: case IP_TTL_EXPIRED_REASSEM: return EHOSTUNREACH;
    case IP_NO_RESOURCES: case IP_BUF_TOO_SMALL: return ENOBUFS;
    default: return EIO;
    }
}
int sys_net_icmp_echo(const char *addr, int an, const char *payload, int pn, int64_t microseconds,
                      char *out, int cap) {
    struct sockaddr_storage ss;
    int len, r = net_addr_in(addr, an, &ss, &len);
    unsigned char *o = (unsigned char *)out;
    if (r < 0) return r;
    if (cap < 5 + NET_ADDR_MAX || pn < 0 || pn > 65500) return -EINVAL;
    DWORD ms = microseconds < 0 ? 4000 : microseconds / 1000 >= 0x7fffffff ? 0x7fffffff : (DWORD)((microseconds + 999) / 1000);
    if (ms == 0) ms = 1;
    DWORD size = (DWORD)(sizeof(ICMPV6_ECHO_REPLY) + sizeof(ICMP_ECHO_REPLY) + (size_t)pn + 64);
    void *reply = malloc(size);
    if (!reply) return -ENOMEM;
    int result;
    if (ss.ss_family == AF_INET) {
        HANDLE h = IcmpCreateFile();
        if (h == INVALID_HANDLE_VALUE) { free(reply); return net_fail(errno_of_win(GetLastError())); }
        DWORD k = IcmpSendEcho2(h, NULL, NULL, NULL, ((struct sockaddr_in *)(void *)&ss)->sin_addr.s_addr,
                                (LPVOID)(uintptr_t)payload, (WORD)pn, NULL, reply, size, ms);
        DWORD e = GetLastError();
        IcmpCloseHandle(h);
        if (k == 0) { free(reply); return net_fail(e == IP_REQ_TIMED_OUT ? ETIMEDOUT : net_icmp_status(e) ? net_icmp_status(e) : EIO); }
        ICMP_ECHO_REPLY *rep = reply;
        if (rep->Status != IP_SUCCESS) { int x = net_icmp_status(rep->Status); free(reply); return net_fail(x); }
        struct sockaddr_in from;
        memset(&from, 0, sizeof from);
        from.sin_family = AF_INET;
        from.sin_addr.s_addr = rep->Address;
        net_put32(o, rep->RoundTripTime * 1000u);
        o[4] = rep->Options.Ttl;
        int a = net_addr_out((struct sockaddr *)&from, sizeof from, out + 5, cap - 5);
        result = a < 0 ? a : 5 + a;
    } else if (ss.ss_family == AF_INET6) {
        HANDLE h = Icmp6CreateFile();
        struct sockaddr_in6 source;
        memset(&source, 0, sizeof source);
        source.sin6_family = AF_INET6;
        if (h == INVALID_HANDLE_VALUE) { free(reply); return net_fail(errno_of_win(GetLastError())); }
        DWORD k = Icmp6SendEcho2(h, NULL, NULL, NULL, &source, (struct sockaddr_in6 *)(void *)&ss,
                                 (LPVOID)(uintptr_t)payload, (WORD)pn, NULL, reply, size, ms);
        DWORD e = GetLastError();
        IcmpCloseHandle(h);
        if (k == 0) { free(reply); return net_fail(e == IP_REQ_TIMED_OUT ? ETIMEDOUT : net_icmp_status(e) ? net_icmp_status(e) : EIO); }
        ICMPV6_ECHO_REPLY *rep = reply;
        if (rep->Status != IP_SUCCESS) { int x = net_icmp_status(rep->Status); free(reply); return net_fail(x); }
        struct sockaddr_in6 from;
        memset(&from, 0, sizeof from);
        from.sin6_family = AF_INET6;
        memcpy(&from.sin6_addr, rep->Address.sin6_addr, 16);
        from.sin6_scope_id = rep->Address.sin6_scope_id;
        net_put32(o, rep->RoundTripTime * 1000u);
        o[4] = 0;
        int a = net_addr_out((struct sockaddr *)&from, sizeof from, out + 5, cap - 5);
        result = a < 0 ? a : 5 + a;
    } else result = -EAFNOSUPPORT;
    free(reply);
    return result;
}

/* ---------------------------------------------------------------- processes */
/* Windows has no fork: sys_fork fails, and the core forks by a second VM
   instead (runtime/image.c, and the section "fork" below). A program is started
   by CreateProcess (sys_spawn), which gives it only the three handles it is
   to have as its standard streams; exec without a fork is a program
   started so, waited for, and ended with; and the children are kept here,
   with the handles that waitpid waits on. A signal is not a thing of Windows: Rune has no
   handlers for them, so a program can only see a signal's default action,
   and that is the end of the process, which TerminateProcess gives, with an
   exit code no program gives (SIGNALLED_BY with the signal in its low bits)
   for waitpid to tell apart. */
#define SIGNALLED_BY 0xE0520000u
int sys_fork(void) { return fail(); }

typedef struct Child {
    struct Child *next;
    DWORD pid;
    HANDLE process, job;   /* job: sys_spawn_with's group, or NULL */
    int holds;             /* the list's, and one for each call that uses it now */
} Child;
static Child *children;    /* the latest first; table_lock's, with the holds */

/* the child of that number, held, or NULL */
static Child *child_find(int64_t pid) {
    TABLE_HOLD();
    Child *c = children;
    while (c && (int64_t)c->pid != pid) c = c->next;
    if (c) c->holds++;
    TABLE_LET_GO();
    return c;
}
static void child_drop(Child *c) {
    TABLE_HOLD();
    int holds = --c->holds;
    TABLE_LET_GO();
    if (holds > 0) return;
    CloseHandle(c->process);
    if (c->job) CloseHandle(c->job);
    free(c);
}
/* off the list, the hold its caller's as before; 0 where another thread
   was first */
static int child_take(Child *c) {
    int there = 0;
    TABLE_HOLD();
    for (Child **at = &children; *at; at = &(*at)->next)
        if (*at == c) { *at = c->next; c->holds--; there = 1; break; }
    TABLE_LET_GO();
    return there;
}

/* The command line of Windows, which the program splits into arguments
   again: an argument with a blank or a quote in it is quoted as msvcrt reads
   quotes, a run of backslashes doubled before a quote. */
static char *command_line(char *const argv[]) {
    size_t cap = 16;
    for (char *const *a = argv; *a; a++) {
        size_t n = strlen(*a);
        if (n > (SIZE_MAX - cap - 3) / 2) { errno = E2BIG; return NULL; }
        cap += 2 * n + 3;
    }
    char *line = text_alloc(cap), *o = line;
    if (!line) return NULL;
    for (char *const *a = argv; *a; a++) {
        const char *s = *a;
        if (a != argv) *o++ = ' ';
        if (*s && !strpbrk(s, " \t\n\v\"")) { strcpy(o, s); o += strlen(s); continue; }
        *o++ = '"';
        for (;; s++) {
            size_t slashes = 0;
            while (*s == '\\') { slashes++; s++; }
            if (!*s) { while (slashes--) { *o++ = '\\'; *o++ = '\\'; } break; }
            if (*s == '"') { for (size_t i = 0; i < 2 * slashes + 1; i++) *o++ = '\\'; }
            else while (slashes--) *o++ = '\\';
            *o++ = *s;
        }
        *o++ = '"';
    }
    *o = 0;
    return line;
}
/* the file a program is: the path, or with an extension of PATHEXT when it
   has none; searched for on PATH when search is set and it has no
   directory. out gets it; 0, or -1 with ENOENT. */
static char *env_copy(const char *key, const char *fallback) {
    char *v = sys_getenv(key);
    return v || errno || !fallback ? v : text(fallback);
}
static int find_program(const char *path, int search, char **out) {
    char *exts = env_copy("PATHEXT", ".COM;.EXE;.BAT;.CMD");
    if (!exts) return -1;
    const char *slash = NULL, *dot = strrchr(path, '.');      /* the last of either kind */
    for (const char *p = path; (p = strpbrk(p, "/\\")) != NULL; p++) slash = p;
    int has_ext = dot && (!slash || dot > slash);
    char *dirs = search && !slash && !is_drive(path) ? env_copy("PATH", "") : NULL;
    if (search && !slash && !is_drive(path) && !dirs) { free(exts); return -1; }
    const char *d = dirs ? dirs : "";
    int error = ENOENT;
    for (;;) {
        const char *end = dirs ? strchr(d, ';') : NULL;
        size_t k = dirs ? (end ? (size_t)(end - d) : strlen(d)) : 0;
        size_t cap = k + strlen(path) + strlen(exts) + 3;
        char *base = text_alloc(cap), *candidate = base ? text_alloc(cap) : NULL;
        if (!base || !candidate) { free(base); free(candidate); error = ENOMEM; break; }
        if (dirs && k) { memcpy(base, d, k); base[k] = '\\'; strcpy(base + k + 1, path); }
        else strcpy(base, path);
        DWORD a = path_attributes(base);
        if (a == INVALID_FILE_ATTRIBUTES && GetLastError() == ERROR_NO_UNICODE_TRANSLATION) {
            free(base); free(candidate); error = EILSEQ; break;
        }
        if (a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY) && (has_ext || !dirs)) {
            free(candidate); *out = base; free(exts); free(dirs); return 0;
        }
        if (!has_ext)
            for (const char *e = exts; *e; ) {
                const char *eend = strchr(e, ';');
                size_t ek = eend ? (size_t)(eend - e) : strlen(e);
                size_t len = strlen(base);
                memcpy(candidate, base, len); memcpy(candidate + len, e, ek); candidate[len + ek] = 0;
                a = path_attributes(candidate);
                if (a != INVALID_FILE_ATTRIBUTES && !(a & FILE_ATTRIBUTE_DIRECTORY)) {
                    free(base); *out = candidate; free(exts); free(dirs); return 0;
                }
                if (!eend) break;
                e = eend + 1;
            }
        free(base); free(candidate);
        if (!dirs || !end) break;
        d = end + 1;
    }
    free(exts); free(dirs); errno = error; return -1;
}
/* CreateProcessW expects names in case-insensitive ordinal UTF-16 order.
   Compare names, not values, and keep the caller's order for duplicate names.
   The =C: drive entries, when explicitly supplied, sort with their names. */
typedef struct { WCHAR *text; int name_units; size_t index; } EnvEntry;
__attribute__((force_align_arg_pointer))
static int environment_compare(const void *left, const void *right) {
    const EnvEntry *a = left, *b = right;
    int order = CompareStringOrdinal(a->text, a->name_units, b->text, b->name_units, TRUE);
    if (order != CSTR_EQUAL) return order == CSTR_LESS_THAN ? -1 : 1;
    return a->index < b->index ? -1 : a->index != b->index;
}
static WCHAR *environment_order(WCHAR *block, size_t units) {
    size_t count = 0;
    for (WCHAR *p = block; *p; p += wcslen(p) + 1) count++;
    if (count < 2) return block;
    if (count > SIZE_MAX / sizeof(EnvEntry)) {
        free(block); errno = ENOMEM; SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL;
    }
    EnvEntry *entries = text_alloc(count * sizeof *entries);
    WCHAR *out = entries ? text_alloc(units * sizeof *out) : NULL;
    if (!entries || !out) { free(block); free(entries); return NULL; }
    WCHAR *p = block;
    for (size_t i = 0; i < count; i++) {
        WCHAR *equals = wcschr(p + (*p == L'='), L'=');
        size_t n = equals ? (size_t)(equals - p) : wcslen(p);
        if (n > INT_MAX) { free(block); free(entries); free(out); errno = E2BIG; return NULL; }
        entries[i] = (EnvEntry){p, (int)n, i};
        p += wcslen(p) + 1;
    }
    qsort(entries, count, sizeof *entries, environment_compare);
    p = out;
    for (size_t i = 0; i < count; i++) {
        size_t n = wcslen(entries[i].text) + 1;
        memcpy(p, entries[i].text, n * sizeof *p); p += n;
    }
    *p = 0;
    free(entries); free(block); return out;
}

/* the handle a descriptor of the library stands for */
static HANDLE handle_of(int fd) {
    Sock *s = sock_of(fd);
    return s ? (HANDLE)s->s : (HANDLE)_get_osfhandle(fd);
}
/* Start the program; its process handle is kept as a child's, and a job,
   when one is given, gets it before it runs and is the child's from then
   on. extra, when given, is an inheritable handle the program inherits
   besides its standard ones. The child, held, or NULL. */
static Child *spawn(const char *path, char *const argv[], char *const envp[], int search,
                     const int fds[3], HANDLE job, const char *raw, HANDLE extra, const char *dir, DWORD more, HANDLE pseudoconsole) {
    /* raw: a command line given whole, for a program that reads it its own
       way (cmd.exe). Windows takes 32767 characters at most, which is
       E2BIG before the program is looked for, as execve counts the
       arguments before it opens the file. */
    char *line = raw ? text(raw) : command_line(argv);
    if (!line) return NULL;
    size_t units;
    WCHAR *wline = text16(line, strlen(line), &units);
    if (!wline) { free(line); return NULL; }
    if (units > 32766) { free(wline); free(line); errno = E2BIG; return NULL; }
    char *program = NULL;
    if (find_program(native(path), search, &program) != 0) { free(wline); free(line); return NULL; }
    const char *dot = strrchr(program, '.');
    int batch = !raw && dot && (_stricmp(dot, ".bat") == 0 || _stricmp(dot, ".cmd") == 0);
    char *comspec = NULL;
    if (batch) {
        comspec = env_copy("COMSPEC", "C:\\Windows\\System32\\cmd.exe");
        char *arguments = comspec ? command_line(argv[0] ? argv + 1 : argv) : NULL;
        char *wrapped = arguments ? text_alloc(strlen(arguments) + strlen(program) + 32) : NULL;
        if (!wrapped) { free(arguments); free(program); free(comspec); free(wline); free(line); return NULL; }
        sprintf(wrapped, "cmd /d /s /c \"\"%s\" %s\"", program, arguments);
        free(arguments);
        free(line); line = wrapped; free(wline);
        wline = text16(line, strlen(line), &units);
        if (!wline || units > 32766) {
            free(program); free(comspec); free(wline); free(line);
            if (wline) errno = E2BIG;
            return NULL;
        }
    }
    WCHAR *app = path16(comspec ? comspec : program);
    WCHAR *directory = app && dir ? path16(dir) : NULL;
    free(program); free(comspec); free(line);
    if (!app || (dir && !directory)) { free(app); free(directory); free(wline); return NULL; }
    WCHAR *block = NULL;
    if (envp) {
        size_t size = 2;
        for (char *const *e = envp; *e; e++) {
            size_t n = strlen(*e) + 1;
            if (n > SIZE_MAX - size) { free(app); free(directory); free(wline); errno = E2BIG; return NULL; }
            size += n;
        }
        char *bytes = text_alloc(size);
        if (!bytes) { free(app); free(directory); free(wline); return NULL; }
        char *o = bytes;
        for (char *const *e = envp; *e; e++) { strcpy(o, *e); o += strlen(*e) + 1; }
        *o++ = 0;
        if (o == bytes + 1) *o++ = 0;
        size_t block_units;
        block = text16(bytes, (size_t)(o - bytes), &block_units);
        if (block) block = environment_order(block, block_units);
        free(bytes);
        if (!block) { free(app); free(directory); free(wline); return NULL; }
    }
    /* the three handles, as inheritable copies, and only they inherited --
       with the interrupt's event the child's environment names (sys.h,
       sys_event_new), which it is to watch */
    HANDLE std[3], list[6];
    int nlist = 0;
    for (int i = 0; i < 3; i++) {
        HANDLE h = handle_of(fds[i] >= 0 ? fds[i] : i);
        std[i] = INVALID_HANDLE_VALUE;
        if (!pseudoconsole && h != INVALID_HANDLE_VALUE && h != NULL &&
            DuplicateHandle(GetCurrentProcess(), h, GetCurrentProcess(), &std[i], 0, TRUE, DUPLICATE_SAME_ACCESS))
            list[nlist++] = std[i];
    }
    if (extra) list[nlist++] = extra;
    if (envp)
        for (char *const *e = envp; *e; e++) {
            const char *value = NULL;
            if (strncmp(*e, "RUNE_INTERRUPT_EVENT=", 21) == 0) value = *e + 21;
            if (strncmp(*e, "JPY_INTERRUPT_EVENT=", 20) == 0) value = *e + 20;
            if (value) {
                char *end;
                unsigned long long h = strtoull(value, &end, 10);
                HANDLE event = (HANDLE)(uintptr_t)h;
                int duplicate = 0;
                DWORD kept = 0;     /* (one that is no handle to be inherited would fail the start) */
                for (int i = 0; i < nlist; i++) if (list[i] == event) duplicate = 1;
                if (!*end && h != 0 && !duplicate && nlist < 6 && GetHandleInformation(event, &kept) &&
                    (kept & HANDLE_FLAG_INHERIT)) list[nlist++] = event;
            }
        }
    SIZE_T size = 0;
    DWORD attribute_count = pseudoconsole ? 2 : 1;
    InitializeProcThreadAttributeList(NULL, attribute_count, 0, &size);
    LPPROC_THREAD_ATTRIBUTE_LIST attributes = malloc(size);
    Child *child = text_alloc(sizeof *child);
    STARTUPINFOEXW si;
    memset(&si, 0, sizeof si);
    si.StartupInfo.cb = sizeof si;
    /* ConPTY must explicitly suppress redirected parent standard handles.
       Leaving this flag clear duplicates those handles even when normal
       inheritance is disabled. NULL requests the new console's handles:
       microsoft/terminal discussion 15814 (Windows console maintainers). */
    si.StartupInfo.dwFlags = STARTF_USESTDHANDLES;
    si.StartupInfo.hStdInput = pseudoconsole ? NULL : std[0];
    si.StartupInfo.hStdOutput = pseudoconsole ? NULL : std[1];
    si.StartupInfo.hStdError = pseudoconsole ? NULL : std[2];
    int ok = child && attributes && InitializeProcThreadAttributeList(attributes, attribute_count, 0, &size);
    if (ok && nlist > 0)
        ok = UpdateProcThreadAttribute(attributes, 0, PROC_THREAD_ATTRIBUTE_HANDLE_LIST, list,
                                       (SIZE_T)nlist * sizeof(HANDLE), NULL, NULL);
    if (ok && pseudoconsole)
        ok = UpdateProcThreadAttribute(attributes, 0, 0x00020016 /* PSEUDOCONSOLE */,
                                       pseudoconsole, sizeof pseudoconsole, NULL, NULL);
    si.lpAttributeList = attributes;
    PROCESS_INFORMATION pi;
    DWORD flags = EXTENDED_STARTUPINFO_PRESENT | CREATE_UNICODE_ENVIRONMENT | (job ? CREATE_SUSPENDED : 0) | more;
    if (ok) ok = CreateProcessW(app, wline, NULL, NULL, nlist > 0, flags, block, directory,
                                &si.StartupInfo, &pi);
    DWORD error = GetLastError();
    for (int i = 0; i < 3; i++) if (std[i] != INVALID_HANDLE_VALUE) CloseHandle(std[i]);
    if (attributes) { DeleteProcThreadAttributeList(attributes); free(attributes); }
    free(app); free(directory); free(wline); free(block);
    if (!ok) {
        free(child);
        errno = error == ERROR_BAD_EXE_FORMAT ? ENOEXEC : errno_of_win(error);
        return NULL;
    }
    if (job) {
        /* one that is not in its job would outlive it, and its limits */
        if (!AssignProcessToJobObject(job, pi.hProcess)) {
            error = GetLastError();
            TerminateProcess(pi.hProcess, 1);
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
            free(child);
            errno = errno_of_win(error);
            return NULL;
        }
        ResumeThread(pi.hThread);
    }
    CloseHandle(pi.hThread);
    child->pid = pi.dwProcessId;
    child->process = pi.hProcess;
    child->job = job;
    child->holds = 2;
    TABLE_HOLD();
    child->next = children;
    children = child;
    TABLE_LET_GO();
    return child;
}
/* the number of a child just started, let go; -1 for none */
static int64_t started(Child *c) {
    if (!c) return -1;
    int64_t pid = (int64_t)c->pid;
    child_drop(c);
    return pid;
}
int64_t sys_spawn(const char *path, char *const argv[], char *const envp[], int search, const int fds[3]) {
    return started(spawn(path, argv, envp, search, fds, NULL, NULL, NULL, NULL, 0, NULL));
}

/* How a process ended, as waitpid tells it: 0 exited with a status, or 1
   ended by a signal. An exception of Windows that ends a program is the
   signal POSIX would have sent for it. */
static void status_of(DWORD code, int64_t out[2]) {
    if ((code & 0xFFFF0000u) == SIGNALLED_BY) { out[0] = 1; out[1] = (int64_t)(code & 0xFFFFu); return; }
    int signal = 0;
    switch (code) {
    case 0xC0000005: case 0xC00000FD: signal = 11; break;   /* access violation, stack overflow: SEGV */
    case 0xC000013A: signal = 2; break;                     /* ^C: INT */
    case 0xC0000094: case 0xC000008E: case 0xC0000091: signal = 8; break;   /* FPE */
    case 0xC000001D: case 0xC0000096: signal = 4; break;    /* ILL */
    case 0xC0000409: case 0x80000003: signal = 6; break;    /* fail fast, breakpoint: ABRT */
    }
    if (signal) { out[0] = 1; out[1] = signal; }
    else { out[0] = 0; out[1] = (int64_t)(code & 0xFF); }
}
/* a child that has ended and was taken: its status, all 32 bits of its code
   too, its processor time added to the children's, and the hold given up */
static DWORD reap_child(Child *it, int64_t out[3]) {
    DWORD code = 0;
    GetExitCodeProcess(it->process, &code);
    FILETIME c, e, k, u;
    if (GetProcessTimes(it->process, &c, &e, &k, &u)) {
        TABLE_HOLD();
        children_user += of_filetime(u);
        children_sys += of_filetime(k);
        TABLE_LET_GO();
    }
    out[0] = (int64_t)it->pid;
    status_of(code, out + 1);
    child_drop(it);
    return code;
}
/* waitpid: a child by its number, or any (-1; a group, which Windows does
   not have, is taken for all of them); WNOHANG (1) does not wait, and says
   0 when none has ended. */
/* one of these children has ended: its index; -2 when none has in the time,
   -1 on failure. WaitForMultipleObjects takes 64 at a time. */
static int any_ended(Child *const *list, int n, DWORD wait) {
    if (n > MAXIMUM_WAIT_OBJECTS) wait = 0;
    for (int from = 0; from < n; from += MAXIMUM_WAIT_OBJECTS) {
        int k = n - from < MAXIMUM_WAIT_OBJECTS ? n - from : MAXIMUM_WAIT_OBJECTS;
        HANDLE hs[MAXIMUM_WAIT_OBJECTS];
        for (int i = 0; i < k; i++) hs[i] = list[from + i]->process;
        DWORD r = WaitForMultipleObjects((DWORD)k, hs, FALSE, wait);
        if (r < WAIT_OBJECT_0 + (DWORD)k) return from + (int)(r - WAIT_OBJECT_0);
        if (r == WAIT_FAILED) return win_failed(NULL);
    }
    return -2;
}
/* the children there are now, held, malloc'd, and how many; the count is
   -1 on failure */
static Child **all_children(int *n) {
    TABLE_HOLD();
    int count = 0;
    for (Child *c = children; c; c = c->next) count++;
    Child **list = count > 0 ? malloc((size_t)count * sizeof *list) : NULL;
    *n = count > 0 && !list ? -1 : 0;
    if (list) for (Child *c = children; c; c = c->next) { c->holds++; list[(*n)++] = c; }
    TABLE_LET_GO();
    if (*n < 0) errno = ENOMEM;
    return list;
}
/* the child that has ended, taken off the list and held: the one of that
   number, or any (-1, or a group): 1; 0 when none has and nohang, -1 on
   failure */
static int ended(int64_t pid, int nohang, Child **out) {
    if (pid > 0) {
        Child *c = child_find(pid);
        if (!c) { errno = ECHILD; return -1; }
        DWORD r = WaitForSingleObject(c->process, nohang ? 0 : INFINITE);
        int e = r == WAIT_TIMEOUT ? 0 : r != WAIT_OBJECT_0 ? errno_of_win(GetLastError()) : child_take(c) ? -1 : ECHILD;
        if (e < 0) { *out = c; return 1; }
        child_drop(c);
        errno = e;
        return e == 0 ? 0 : -1;
    }
    for (;;) {
        /* the wait ends each second, to look for a child that another
           thread has started since */
        int n;
        Child **list = all_children(&n);
        if (n <= 0) { if (n == 0) errno = ECHILD; return -1; }
        int i = any_ended(list, n, nohang ? 0 : 1000);
        int mine = i >= 0 && child_take(list[i]);
        int e = errno;
        for (int k = 0; k < n; k++) if (mine && k == i) *out = list[k]; else child_drop(list[k]);
        int many = n > MAXIMUM_WAIT_OBJECTS;
        free(list);
        errno = e;
        if (mine) return 1;
        if (i == -1) return -1;
        if (i == -2 && nohang) return 0;
        if (i == -2 && many) Sleep(10);
    }
}
HANDLE sys_win_child(int64_t pid) {
    Child *c = child_find(pid);
    if (!c) { errno = ECHILD; return NULL; }
    HANDLE h = NULL;
    if (!DuplicateHandle(GetCurrentProcess(), c->process, GetCurrentProcess(), &h, SYNCHRONIZE, FALSE, 0)) {
        errno = errno_of_win(GetLastError());
        h = NULL;
    }
    int e = errno;
    child_drop(c);
    errno = e;
    return h;
}
int sys_child_ended(int64_t pid, int wait) {
    Child *c = child_find(pid);
    if (!c) { errno = ECHILD; return -1; }
    DWORD r = WaitForSingleObject(c->process, wait ? INFINITE : 0);
    int e = r == WAIT_FAILED ? errno_of_win(GetLastError()) : 0;
    child_drop(c);
    if (e) { errno = e; return -1; }
    return r == WAIT_OBJECT_0;
}
int sys_waitpid(int64_t pid, int flags, int64_t out[3]) {
    Child *c;
    out[0] = out[1] = out[2] = 0;
    int r = ended(pid, flags & 1, &c);
    if (r <= 0) return r;
    reap_child(c, out);
    return 0;
}

/* What a test runner needs of its children (sys.h): a directory, a job of
   its own with the limits Windows has (memory and processor time; a file's
   size and a core dump have none), the job ended as a group, and what the
   child cost. */
int64_t sys_spawn_with(const char *path, char *const argv[], char *const envp[], int search, const int fds[3],
                       const char *dir, int group, int defaults, const int64_t limits[4]) {
    (void)defaults;   /* a signal's action is always the default here */
    HANDLE job = NULL;
    if (group || limits[0] >= 0 || limits[1] >= 0) {
        job = CreateJobObjectA(NULL, NULL);
        if (!job) return win_failed(NULL);
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION l;
        memset(&l, 0, sizeof l);
        if (limits[0] >= 0) {
            l.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_MEMORY;
            l.ProcessMemoryLimit = (SIZE_T)limits[0];
        }
        if (limits[1] >= 0) {
            l.BasicLimitInformation.LimitFlags |= JOB_OBJECT_LIMIT_PROCESS_TIME;
            l.BasicLimitInformation.PerProcessUserTimeLimit.QuadPart = limits[1] * 10000000LL;
        }
        if (l.BasicLimitInformation.LimitFlags &&
            !SetInformationJobObject(job, JobObjectExtendedLimitInformation, &l, sizeof l)) {
            CloseHandle(job);
            return win_failed(NULL);
        }
    }
    Child *c = spawn(path, argv, envp, search, fds, job, NULL, NULL, dir, group ? CREATE_NEW_PROCESS_GROUP : 0, NULL);
    if (!c && job) CloseHandle(job);
    return started(c);
}

/* ConPTY is resolved dynamically, so Windows without it still starts Rune
   and reports ENOSYS for Pty. Communication descriptors are binary pipes.
   Close discards pending output by closing its reader before ConPTY teardown;
   this also prevents the final-frame deadlock documented by Microsoft. */
typedef HRESULT (WINAPI *PtyCreate)(COORD, HANDLE, HANDLE, DWORD, HANDLE *);
typedef HRESULT (WINAPI *PtyResize)(HANDLE, COORD);
typedef void (WINAPI *PtyClose)(HANDLE);
typedef struct { PtyCreate create; PtyResize resize; PtyClose close; } PtyCalls;
typedef struct { HANDLE console; int reader, writer; } PtySession;
static Table pty_sessions;
static int pty_functions(PtyCalls *pty) {
    HMODULE kernel = GetModuleHandleA("kernel32.dll");
    pty->create = (PtyCreate)(void *)GetProcAddress(kernel, "CreatePseudoConsole");
    pty->resize = (PtyResize)(void *)GetProcAddress(kernel, "ResizePseudoConsole");
    pty->close = (PtyClose)(void *)GetProcAddress(kernel, "ClosePseudoConsole");
    if (!pty->create || !pty->resize || !pty->close) { errno = ENOSYS; return -1; }
    return 0;
}
int64_t sys_pty_spawn(const char *path, char *const argv[], char *const envp[], const char *dir,
                      int columns, int rows, int out[3]) {
    if (columns < 1 || columns > 32767 || rows < 1 || rows > 32767) { errno = EINVAL; return -1; }
    PtyCalls pty;
    if (pty_functions(&pty) != 0) return -1;
    HANDLE input_read = NULL, input_write = NULL, output_read = NULL, output_write = NULL;
    if (!CreatePipe(&input_read, &input_write, NULL, 65536) ||
        !CreatePipe(&output_read, &output_write, NULL, 65536)) {
        DWORD error = GetLastError();
        if (input_read) CloseHandle(input_read);
        if (input_write) CloseHandle(input_write);
        if (output_read) CloseHandle(output_read);
        if (output_write) CloseHandle(output_write);
        errno = errno_of_win(error); return -1;
    }
    COORD size = { (SHORT)columns, (SHORT)rows };
    HANDLE console = NULL;
    HRESULT hr = pty.create(size, input_read, output_write, 0, &console);
    if (FAILED(hr)) {
        CloseHandle(input_read); CloseHandle(input_write); CloseHandle(output_read); CloseHandle(output_write);
        errno = EIO; return -1;
    }
    int reader = _open_osfhandle((intptr_t)output_read, _O_BINARY | _O_RDONLY);
    int writer = _open_osfhandle((intptr_t)input_write, _O_BINARY | _O_WRONLY);
    if (reader < 0 || writer < 0) {
        if (reader < 0) CloseHandle(output_read); else _close(reader);
        if (writer < 0) CloseHandle(input_write); else _close(writer);
        CloseHandle(input_read); CloseHandle(output_write); pty.close(console);
        errno = EMFILE; return -1;
    }
    set_flags(reader, 0);
    set_flags(writer, 0);
    int fds[3] = { -1, -1, -1 };
    /* the session has its number before the program starts, which could not
       be taken back */
    PtySession *session = text_alloc(sizeof *session);
    int slot = -1;
    if (session) {
        *session = (PtySession){ console, reader, writer };
        slot = table_put(&pty_sessions, -1, session);
    }
    int64_t pid = slot < 0 ? -1 : started(spawn(path, argv, envp, 0, fds, NULL, NULL, NULL, dir, 0, console));
    int e = errno;
    CloseHandle(input_read); CloseHandle(output_write);
    if (pid < 0) {
        if (slot >= 0) table_look(&pty_sessions, slot, 1);
        free(session);
        _close(reader); _close(writer); pty.close(console);
        errno = e;
        return -1;
    }
    out[0] = reader; out[1] = writer; out[2] = slot;
    return pid;
}
int sys_pty_resize(int token, int columns, int rows) {
    PtyCalls pty;
    PtySession *session = table_entry(&pty_sessions, token, 0);
    if (!session || pty_functions(&pty) != 0) return -1;
    if (columns < 1 || columns > 32767 || rows < 1 || rows > 32767) { errno = EINVAL; return -1; }
    COORD size = { (SHORT)columns, (SHORT)rows };
    if (FAILED(pty.resize(session->console, size))) { errno = EIO; return -1; }
    return 0;
}
int sys_pty_close(int token) {
    PtyCalls pty;
    if (pty_functions(&pty) != 0) return -1;
    PtySession *session = table_entry(&pty_sessions, token, 1);
    if (!session) return -1;
    _close(session->reader); _close(session->writer);
    pty.close(session->console);
    free(session);
    return 0;
}

int sys_wait_usage(int64_t pid, int flags, int64_t out[6]) {
    Child *child;
    out[0] = out[1] = out[2] = out[3] = out[4] = out[5] = 0;
    int r = ended(pid, flags & 1, &child);
    if (r <= 0) return r;
    FILETIME c, e, k, u;
    if (GetProcessTimes(child->process, &c, &e, &k, &u)) {
        out[3] = of_filetime(u);
        out[4] = of_filetime(k);
    }
    PROCESS_MEMORY_COUNTERS m;
    if (GetProcessMemoryInfo(child->process, &m, sizeof m)) out[5] = (int64_t)(m.PeakWorkingSetSize / 1024);
    int64_t status[3];
    reap_child(child, status);
    out[0] = status[0]; out[1] = status[1]; out[2] = status[2];
    return 0;
}

int sys_kill_group(int64_t pid, int signal) {
    Child *c = child_find(pid);
    if (!c || !c->job) { if (c) child_drop(c); return sys_kill(pid, signal); }
    int r = signal == 0 || signal == 17 || signal == 18 || TerminateJobObject(c->job, SIGNALLED_BY | (DWORD)signal)
            ? 0 : win_failed(NULL);
    child_drop(c);
    return r;
}

/* ---- the machine (topology.h) */

/* What GetLogicalProcessorInformationEx gives, a record after another: what
   it is about, its size, and one of these. They are written out here since
   an older header lacks the later fields. */
typedef struct { BYTE flags, class_, unused[20]; WORD masks; GROUP_AFFINITY mask[1]; } CoreRecord;     /* a package, a die, a module too */
typedef struct { DWORD number; BYTE unused[18]; WORD masks; GROUP_AFFINITY mask[1]; } NodeRecord;
typedef struct { BYTE level, ways; WORD line; DWORD bytes, type; BYTE unused[18]; WORD masks; GROUP_AFFINITY mask[1]; } CacheRecord;
enum { ABOUT_CORE, ABOUT_NODE, ABOUT_CACHE, ABOUT_PACKAGE, ABOUT_GROUP, ABOUT_DIE, ABOUT_NODE_WHOLE, ABOUT_MODULE, ABOUT_ALL = 0xffff };

/* A hardware thread's number is 64 times its group's and its own in it. */
static void add_mask(Topology *t, TopoSet set, int group, KAFFINITY mask) {
    for (int i = 0; i < 64; i++) if ((uint64_t)mask >> i & 1) topo_set_add(t, set, group * 64 + i);
}
/* (a system older than a record's count of masks leaves it zero, and has one) */
static TopoSet of_masks(Topology *t, const GROUP_AFFINITY *mask, int n) {
    TopoSet set = topo_set(t);
    for (int i = 0; i < (n ? n : 1); i++) add_mask(t, set, mask[i].Group, mask[i].Mask);
    topo_set_keep(t, set, t->online);
    return set;
}
static void read_record(Topology *t, int about, const void *record) {
    const CoreRecord *core = record;
    const NodeRecord *node = record;
    const CacheRecord *cache = record;
    switch (about) {
    case ABOUT_CORE: {
        TopoSet set = of_masks(t, core->mask, core->masks);
        topo_group(t, TOPO_CORE, set);
        for (int i = topo_set_next(t, set, 0); i >= 0; i = topo_set_next(t, set, i + 1)) t->capacity[i] = core->class_ + 1;
        break;
    }
    case ABOUT_PACKAGE: topo_group(t, TOPO_PACKAGE, of_masks(t, core->mask, core->masks)); break;
    case ABOUT_DIE: topo_group(t, TOPO_DIE, of_masks(t, core->mask, core->masks)); break;
    case ABOUT_MODULE: topo_group(t, TOPO_CLUSTER, of_masks(t, core->mask, core->masks)); break;
    case ABOUT_NODE: case ABOUT_NODE_WHOLE:
        topo_set_join(t, topo_node(t, (int)node->number)->threads, of_masks(t, node->mask, node->masks));
        break;
    case ABOUT_CACHE: {
        static const int kinds[4][2] = { { TOPO_L1D, TOPO_L1I }, { TOPO_L2, TOPO_L2I }, { TOPO_L3, TOPO_L3 }, { TOPO_L4, TOPO_L4 } };
        if (cache->level < 1 || cache->level > 4) break;
        TopoGroup *g = topo_group(t, kinds[cache->level - 1][cache->type == CacheInstruction], of_masks(t, cache->mask, cache->masks));
        if (g) { g->bytes = cache->bytes; g->line = cache->line; }
        break;
    }
    default: break;
    }
}
/* the records about something, malloc'd; NULL */
static BYTE *records(int about, DWORD *size) {
    BYTE *all = NULL;
    *size = 0;
    while (!GetLogicalProcessorInformationEx((LOGICAL_PROCESSOR_RELATIONSHIP)about, (PSYSTEM_LOGICAL_PROCESSOR_INFORMATION_EX)(void *)all, size)) {
        free(all);
        if (GetLastError() != ERROR_INSUFFICIENT_BUFFER || !(all = malloc(*size))) return NULL;
    }
    return all;
}

/* The CPU sets (Windows 10) the process is told to stay in, and those that
   are another process's alone. */
typedef BOOL (WINAPI *CpuSetsOf)(HANDLE process, ULONG *ids, ULONG room, ULONG *n);
typedef BOOL (WINAPI *CpuSets)(void *sets, ULONG room, ULONG *size, HANDLE process, ULONG flags);
typedef struct { DWORD size, type, id; WORD group; BYTE thread, core, cache, node, class_, flags; } CpuSet;    /* as far as it is read */
static void keep_cpu_sets(Topology *t) {
    HMODULE kernel = GetModuleHandleW(L"kernel32.dll");
    CpuSetsOf chosen = (CpuSetsOf)(void (*)(void))GetProcAddress(kernel, "GetProcessDefaultCpuSets");
    CpuSets sets = (CpuSets)(void (*)(void))GetProcAddress(kernel, "GetSystemCpuSetInformation");
    HANDLE self = GetCurrentProcess();
    ULONG n = 0, size = 0;
    if (!chosen || !sets) return;
    sets(NULL, 0, &size, self, 0);
    if (!size) return;
    BYTE *all = topo_room(t, size);
    if (!sets(all, size, &size, self, 0)) return;
    chosen(self, NULL, 0, &n);
    ULONG *ids = topo_room(t, (size_t)n * sizeof *ids);
    if (n && !chosen(self, ids, n, &n)) n = 0;
    TopoSet may = topo_set(t);
    for (ULONG at = 0; at + sizeof(CpuSet) <= size; ) {
        CpuSet s;
        memcpy(&s, all + at, sizeof s);
        int in = n == 0;
        for (ULONG i = 0; i < n && !in; i++) in = ids[i] == s.id;
        /* bit 1: given to one process alone; bit 2: to this one */
        if (in && (s.flags & 6) != 2) topo_set_add(t, may, s.group * 64 + s.thread);
        if (!s.size) break;
        at += s.size;
    }
    if (topo_set_next(t, may, 0) >= 0) topo_set_keep(t, t->usable, may);
}

/* The processors the process is given. Its affinity mask is one group's: on
   a machine of several its threads may go to every group, and the mask says
   nothing of the others, so it counts on a machine of one. */
static void read_limits(Topology *t, int groups) {
    DWORD_PTR mask = 0, all = 0;
    if (groups == 1 && GetProcessAffinityMask(GetCurrentProcess(), &mask, &all) && mask) {
        TopoSet set = topo_set(t);
        add_mask(t, set, 0, mask);
        topo_set_keep(t, t->usable, set);
    }
    keep_cpu_sets(t);
    /* a job's cap, in hundredths of a percent of the whole machine: its own
       or the greatest of a range. Of jobs in jobs the innermost is asked. */
    JOBOBJECT_CPU_RATE_CONTROL_INFORMATION job;
    memset(&job, 0, sizeof job);
    if (QueryInformationJobObject(NULL, JobObjectCpuRateControlInformation, &job, sizeof job, NULL) && (job.ControlFlags & 1)) {
        DWORD rate = job.ControlFlags & 0x10 ? job.CpuRate >> 16 : job.ControlFlags & 4 ? job.CpuRate : 0;
        if (rate > 0 && rate < 10000) {
            t->quota = (int64_t)rate * topo_set_count(t, t->online);
            t->period = 10000;
        }
    }
}

int sys_topology(Topology *t, int what) {
    int groups = GetActiveProcessorGroupCount();
    DWORD size = 0;
    BYTE *all = groups > 0 ? records(what == TOPO_USABLE ? ABOUT_GROUP : ABOUT_ALL, &size) : NULL;
    topo_init(t, (groups > 0 ? groups : 1) * 64 - 1);
    /* the threads there are first, which every other record is held to */
    for (int pass = 0; all && pass < 2; pass++) {
        DWORD head[2];      /* what it is about and its size */
        for (DWORD at = 0; at + sizeof head <= size; at += head[1]) {
            memcpy(head, all + at, sizeof head);
            if (!head[1]) break;
            const void *record = all + at + sizeof head;
            if (head[0] != ABOUT_GROUP) { if (pass) read_record(t, (int)head[0], record); continue; }
            const GROUP_RELATIONSHIP *g = record;
            for (int i = 0; !pass && i < g->ActiveGroupCount; i++) {
                add_mask(t, t->online, i, g->GroupInfo[i].ActiveProcessorMask);
                for (int k = 0; k < g->GroupInfo[i].MaximumProcessorCount; k++) topo_set_add(t, t->possible, i * 64 + k);
            }
        }
    }
    free(all);
    if (topo_set_next(t, t->online, 0) < 0) {
        SYSTEM_INFO si;
        GetSystemInfo(&si);
        topo_free(t);
        topo_plain(t, (int)si.dwNumberOfProcessors, what);
        read_limits(t, 1);
        return 0;
    }
    topo_set_join(t, t->usable, t->online);
    read_limits(t, groups);
    if (what != TOPO_ALL) return 0;
    MEMORYSTATUSEX memory;
    memory.dwLength = sizeof memory;
    if (t->nnodes == 0) topo_set_join(t, topo_node(t, 0)->threads, t->online);
    if (t->nnodes == 1 && GlobalMemoryStatusEx(&memory)) t->nodes[0].bytes = (int64_t)memory.ullTotalPhys;
    topo_build(t);
    return 0;
}
char *sys_topology_file(const char *root, const char *path) { (void)root; (void)path; errno = ENOSYS; return NULL; }
/* By CPU sets, since an affinity mask is one processor group's. They are the
   thread's alone: none that it starts has them */
typedef BOOL (WINAPI *ChooseCpuSets)(HANDLE thread, const ULONG *ids, ULONG n);
int sys_thread_stays(const uint64_t *set, size_t words) {
    HMODULE kernel = GetModuleHandleW(L"kernel32.dll");
    ChooseCpuSets choose = (ChooseCpuSets)(void (*)(void))GetProcAddress(kernel, "SetThreadSelectedCpuSets");
    CpuSets sets = (CpuSets)(void (*)(void))GetProcAddress(kernel, "GetSystemCpuSetInformation");
    ULONG size = 0, n = 0;
    if (!choose || !sets) { errno = ENOSYS; return -1; }
    if (!set) return choose(GetCurrentThread(), NULL, 0) ? 0 : win_failed(NULL);
    sets(NULL, 0, &size, GetCurrentProcess(), 0);
    BYTE *all = malloc(size ? size : 1);
    ULONG *ids = malloc((size / sizeof(CpuSet) + 1) * sizeof *ids);
    int r = -1;
    if (!all || !ids) errno = ENOMEM;
    else if (!sets(all, size, &size, GetCurrentProcess(), 0)) win_failed(NULL);
    else {
        for (ULONG at = 0; at + sizeof(CpuSet) <= size; ) {
            CpuSet s;
            memcpy(&s, all + at, sizeof s);
            size_t i = (size_t)s.group * 64 + s.thread;
            if (i / 64 < words && set[i / 64] >> i % 64 & 1) ids[n++] = s.id;
            if (!s.size) break;
            at += s.size;
        }
        r = choose(GetCurrentThread(), ids, n) ? 0 : win_failed(NULL);
    }
    free(all);
    free(ids);
    return r;
}

/* kill: the default action of the signal. 0 asks whether the process is
   there; CHLD and CONT do nothing to a process that runs; the signals that
   stop one (STOP, TSTP, TTIN, TTOU) Windows cannot give; every other ends
   it. A process group is not a thing of Windows. */
static int interrupt_now(void);   /* below: 0 where nobody catches it */
int sys_kill(int64_t pid, int signal) {
    if (signal < 0 || signal > 64) { errno = EINVAL; return -1; }
    if (pid <= 0) { errno = ENOSYS; return -1; }
    if (signal >= 19 && signal <= 22) { errno = ENOSYS; return -1; }
    HANDLE h = NULL;
    Child *own = NULL;
    if ((DWORD)pid == GetCurrentProcessId()) h = GetCurrentProcess();
    else if ((own = child_find(pid))) h = own->process;
    if (!h) {
        h = OpenProcess(PROCESS_TERMINATE | SYNCHRONIZE, FALSE, (DWORD)pid);
        if (!h) { errno = GetLastError() == ERROR_ACCESS_DENIED ? EPERM : ESRCH; return -1; }
    }
    /* (its exit code may be that of one that runs, 259) */
    int running = WaitForSingleObject(h, 0) == WAIT_TIMEOUT;
    int r = 0;
    if (!running && !own && h != GetCurrentProcess()) { errno = ESRCH; r = -1; }
    else if (signal == 2 && h == GetCurrentProcess() && interrupt_now()) { }   /* SIGINT to itself, caught: as Ctrl-C */
    else if (running && signal != 0 && signal != 17 && signal != 18) {
        /* nothing is flushed, as nothing is when a signal ends a process */
        if (!TerminateProcess(h, SIGNALLED_BY | (DWORD)signal)) r = win_failed(NULL);
    }
    if (own) { int e = errno; child_drop(own); errno = e; }
    else if (h != GetCurrentProcess()) CloseHandle(h);
    return r;
}

/* alarm: a timer that ends the process as SIGALRM would, there being no
   handler; the seconds that were left of the one before. */
static HANDLE alarm_timer = NULL;   /* table_lock's, both */
static ULONGLONG alarm_due = 0;
static VOID CALLBACK ring(PVOID data, BOOLEAN fired);
/* a timer until alarm_due, or for as long as one can run, some 49 days,
   after which ring sets the next; 0 where there is none */
static int alarm_set(void) {
    ULONGLONG now = GetTickCount64(), left = alarm_due > now ? alarm_due - now : 0;
    if (CreateTimerQueueTimer(&alarm_timer, NULL, ring, NULL, left > 0xF0000000u ? 0xF0000000u : (DWORD)left, 0, WT_EXECUTEONLYONCE)) return 1;
    alarm_timer = NULL;
    return 0;
}
__attribute__((force_align_arg_pointer))
static VOID CALLBACK ring(PVOID data, BOOLEAN fired) {
    (void)data; (void)fired;
    TABLE_HOLD();
    HANDLE rung = alarm_timer;       /* NULL: taken back as this one rang */
    int early = rung && GetTickCount64() + 1000 < alarm_due && alarm_set();
    if (early) DeleteTimerQueueTimer(NULL, rung, NULL);
    TABLE_LET_GO();
    if (rung && !early) TerminateProcess(GetCurrentProcess(), SIGNALLED_BY | 14);
}
void sys_alarm_rings(void) { TerminateProcess(GetCurrentProcess(), SIGNALLED_BY | 14); }
int sys_alarm(int seconds) {
    int left = 0;
    TABLE_HOLD();
    if (alarm_timer) {
        ULONGLONG now = GetTickCount64();
        if (alarm_due > now) left = (int)((alarm_due - now + 999) / 1000);
        DeleteTimerQueueTimer(NULL, alarm_timer, NULL);
        alarm_timer = NULL;
    }
    if (seconds > 0) {
        alarm_due = GetTickCount64() + (ULONGLONG)seconds * 1000;
        if (!alarm_set()) left = win_failed(NULL);
    }
    TABLE_LET_GO();
    return left;
}
/* _exit and _Exit end in ExitProcess, which lets msvcrt.dll flush every
   stream as it is unloaded; a process that ends itself does not unload
   anything. */
static void term_restore(void);
void sys_exit_now(int status) {
    term_restore();
    vt_restore();
    TerminateProcess(GetCurrentProcess(), (UINT)status);
    _exit(status);
}
/* pause: only a signal ends it, and every signal ends the process */
int sys_pause(const volatile int *interrupt) {
    (void)interrupt;
    for (;;) Sleep(INFINITE);
}

/* exec, without a fork: the program is started with this one's standard
   streams, in a job that ends it when this process ends (so that a kill of
   this one reaches it), and this process waits for it and ends with its
   status, which its parent then sees. The program gets nothing but its
   standard streams, so every other descriptor and socket is closed before
   the wait, or this process would hold, say, the writing end of a pipe
   whose reader then waits for its end as long as the program runs. */
int sys_exec(const char *path, char *const argv[], char *const envp[], int search) {
    HANDLE job = CreateJobObjectA(NULL, NULL);
    if (job) {
        JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits;
        memset(&limits, 0, sizeof limits);
        limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
        SetInformationJobObject(job, JobObjectExtendedLimitInformation, &limits, sizeof limits);
    }
    int fds[3] = { -1, -1, -1 };
    Child *program = spawn(path, argv, envp, search, fds, job, NULL, NULL, NULL, 0, NULL);
    if (!program) { if (job) CloseHandle(job); return -1; }
    HANDLE process = program->process;
    for (int fd = 3; fd < FD_TABLE; fd++) if (_get_osfhandle(fd) != -1) _close(fd);
    TABLE_HOLD();
    for (int i = 0; i < socks.length; i++) if (socks.at[i]) closesocket(((Sock *)socks.at[i])->s);
    TABLE_LET_GO();
    WaitForSingleObject(process, INFINITE);
    DWORD code = 0;
    GetExitCodeProcess(process, &code);
    sys_exit_now((int)code);
    return -1;   /* not reached */
}

/* system: the command interpreter of Windows (COMSPEC) runs the command,
   which it is given whole, as /s /c "command" keeps it; the status as the
   POSIX layer gives it, what the command exited with or 256 and the signal
   that ended it. msvcrt's own system would hand the command every
   descriptor of msvcrt this process has open. */
int sys_system(const char *command) {
    char *comspec = env_copy("COMSPEC", "C:\\Windows\\System32\\cmd.exe");
    if (!comspec) return -1;
    char *line = malloc(strlen(command) + 32);
    if (!line) { free(comspec); errno = ENOMEM; return -1; }
    sprintf(line, "cmd /d /s /c \"%s\"", command);
    char *argv[] = { (char *)comspec, NULL };
    int fds[3] = { -1, -1, -1 };
    int64_t pid = started(spawn(comspec, argv, NULL, 0, fds, NULL, line, NULL, NULL, 0, NULL));
    free(line); free(comspec);
    if (pid < 0) return -1;
    int64_t out[3];
    if (sys_waitpid(pid, 0, out) != 0) return -1;
    return out[1] == 0 ? (int)out[2] : 256 + (int)out[2];
}

/* ---------------------------------------------------------------- fork */
/* fork by a second VM (runtime/image.c), there being no fork. The child is this
   runevm, started as `runevm --resume HANDLE` with this one's standard
   handles and the reading end of a pipe, which is all it inherits. The
   rest it gets as Windows hands things to another process: each
   descriptor's handle by DuplicateHandle and each socket by
   WSADuplicateSocket, the close-on-exec ones as well, since close-on-exec
   matters only at exec. Through the pipe go first this layer's part --
   the handles by descriptor with the flags kept here, the sockets with
   what their table knows, each directory stream by its pattern and how
   far it has read, and the umask -- and then the core's image. The child
   gives each descriptor and socket its number again, which SML values
   hold. msvcrt's own way of handing on descriptors (lpReserved2) is not
   used: it names handles, which the kernel copies only if they are
   inheritable. */
int sys_has_fork(void) { return 0; }

typedef struct { int fd, flags; uint64_t handle; } ForkFd;
typedef struct { int slot; WSAPROTOCOL_INFOW info; Sock sock; } ForkSock;
typedef struct { int slot, pending; int64_t reads; uint32_t length; } ForkDir;

FILE *sys_fork_start(SysFork *f) {
    DWORD cap = 256;
    WCHAR *module;
    for (;;) {
        module = text_alloc((size_t)cap * sizeof *module);
        if (!module) return NULL;
        DWORD n = GetModuleFileNameW(NULL, module, cap);
        if (!n) { free(module); win_failed(NULL); return NULL; }
        if (n < cap) break;
        free(module);
        if (cap > 32768) { errno = ENAMETOOLONG; return NULL; }
        cap *= 2;
    }
    char *self = text8(module, wcslen(module), NULL); free(module);
    if (!self) return NULL;
    HANDLE rd, wr, inherited;
    if (!CreatePipe(&rd, &wr, NULL, 1 << 16)) { free(self); win_failed(NULL); return NULL; }
    int ok = DuplicateHandle(GetCurrentProcess(), rd, GetCurrentProcess(), &inherited, 0, TRUE, DUPLICATE_SAME_ACCESS);
    CloseHandle(rd);
    if (!ok) { free(self); win_failed(NULL); CloseHandle(wr); return NULL; }
    char token[32];
    snprintf(token, sizeof token, "%llu", (unsigned long long)(uintptr_t)inherited);
    /* (started as runevm, which a native executable knows its own child by: runtime/main.c) */
    char name[] = "runevm", resume[] = "--resume";
    char *argv[] = { name, resume, token, NULL };
    int fds[3] = { -1, -1, -1 };
    Child *started_vm = spawn(self, argv, NULL, 0, fds, NULL, NULL, inherited, NULL, 0, NULL);
    free(self);
    CloseHandle(inherited);
    if (!started_vm) { CloseHandle(wr); return NULL; }
    HANDLE child = started_vm->process;
    int image = _open_osfhandle((intptr_t)wr, _O_BINARY | _O_WRONLY);
    FILE *out = image >= 0 ? _fdopen(image, "wb") : NULL;
    ForkFd *given = out ? malloc(FD_TABLE * sizeof *given) : NULL;
    if (!given) {       /* the child finds no image, and ends */
        if (out) fclose(out); else if (image >= 0) _close(image); else CloseHandle(wr);
        child_take(started_vm);
        child_drop(started_vm);
        errno = ENOMEM;
        return NULL;
    }
    f->child = (int64_t)started_vm->pid;
    f->pipe_held = 0;
    setvbuf(out, NULL, _IOFBF, 1 << 20);   /* the image is the whole heap */

    uint32_t n = 0;
    for (int fd = 0; fd < FD_TABLE; fd++) {
        HANDLE h = (HANDLE)_get_osfhandle(fd);
        HANDLE copy;
        if (fd == image || h == INVALID_HANDLE_VALUE || h == NULL || h == (HANDLE)(intptr_t)-2) continue;
        if (!DuplicateHandle(GetCurrentProcess(), h, child, &copy, 0, FALSE, DUPLICATE_SAME_ACCESS)) continue;
        given[n].fd = fd;
        given[n].handle = (uint64_t)(uintptr_t)copy;
        given[n].flags = flags_of(fd);
        n++;
    }
    fwrite(&n, sizeof n, 1, out);
    if (n > 0) fwrite(given, sizeof *given, n, out);
    free(given);

    /* the tables as one: what another thread opens now is in the child
       whole, or not at all */
    TABLE_HOLD();
    uint32_t nsock = 0;
    for (int i = 0; i < socks.length; i++) if (socks.at[i]) nsock++;
    fwrite(&nsock, sizeof nsock, 1, out);
    for (int i = 0; i < socks.length; i++) {
        if (!socks.at[i]) continue;
        ForkSock s;
        memset(&s, 0, sizeof s);
        s.slot = i;
        s.sock = *(const Sock *)socks.at[i];
        /* one that cannot be handed on goes as a slot the child leaves closed */
        if (WSADuplicateSocketW(s.sock.s, started_vm->pid, &s.info) != 0) s.slot = -1;
        fwrite(&s, sizeof s, 1, out);
    }

    uint32_t ndirs = 0;
    for (int i = 0; i < dirs.length; i++) if (dirs.at[i]) ndirs++;
    fwrite(&ndirs, sizeof ndirs, 1, out);
    for (int i = 0; i < dirs.length; i++) {
        const Dir *stream = dirs.at[i];
        if (!stream) continue;
        ForkDir d = {0};
        d.slot = i;
        d.pending = stream->pending;
        d.reads = stream->reads;
        d.length = (uint32_t)strlen(stream->pattern);
        fwrite(&d, sizeof d, 1, out);
        fwrite(stream->pattern, 1, d.length, out);
    }
    TABLE_LET_GO();
    int mask = __atomic_load_n(&creation_mask, __ATOMIC_SEQ_CST);
    fwrite(&mask, sizeof mask, 1, out);
    child_drop(started_vm);
    return out;
}

int64_t sys_fork_finish(const SysFork *f, FILE *image) {
    fclose(image);
    return f->child;
}

/* This layer's part is read from the pipe's handle itself, before any
   descriptor is made for it, so that the descriptor cannot take a number
   that one of the parent's is to have. */
static int read_exactly(HANDLE h, void *p, DWORD n) {
    char *at = p;
    while (n > 0) {
        DWORD got = 0;
        if (!ReadFile(h, at, n, &got, NULL) || got == 0) return 0;
        at += got;
        n -= got;
    }
    return 1;
}
FILE *sys_resume(const char *token) {
    char *end;
    unsigned long long value = strtoull(token, &end, 10);
    if (end == token || *end != 0) { errno = EINVAL; return NULL; }
    HANDLE h = (HANDLE)(uintptr_t)value;

    uint32_t n = 0;
    if (!read_exactly(h, &n, sizeof n) || n > FD_TABLE) { errno = EIO; return NULL; }
    int have[3] = { 0, 0, 0 };
    for (uint32_t k = 0; k < n; k++) {
        ForkFd f;
        if (!read_exactly(h, &f, sizeof f)) { errno = EIO; return NULL; }
        if (f.fd < 0 || f.fd >= FD_TABLE) continue;
        HANDLE given = (HANDLE)(uintptr_t)f.handle;
        int fd = _open_osfhandle((intptr_t)given, _O_BINARY | ((f.flags & FD_CRT_APPEND) ? _O_APPEND : 0));
        if (fd < 0) { CloseHandle(given); continue; }
        if (fd != f.fd) {
            int moved = _dup2(fd, f.fd) == 0;
            _close(fd);
            if (!moved) continue;
        }
        set_flags(f.fd, f.flags);
        if (f.fd < 3) have[f.fd] = 1;
    }
    /* a standard descriptor the parent had closed */
    for (int fd = 0; fd < 3; fd++) if (!have[fd]) _close(fd);

    uint32_t nsock = 0;
    if (!read_exactly(h, &nsock, sizeof nsock)) { errno = EIO; return NULL; }
    for (uint32_t k = 0; k < nsock; k++) {
        ForkSock f;
        if (!read_exactly(h, &f, sizeof f)) { errno = EIO; return NULL; }
        if (f.slot < 0 || winsock() != 0) continue;
        SOCKET s = WSASocketW(FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, FROM_PROTOCOL_INFO, &f.info, 0,
                              WSA_FLAG_OVERLAPPED | WSA_FLAG_NO_HANDLE_INHERIT);
        if (s == INVALID_SOCKET) continue;
        Sock *made = malloc(sizeof *made);
        if (made) { *made = f.sock; made->s = s; }
        if (!made || table_put(&socks, f.slot, made) < 0) { free(made); closesocket(s); }
    }

    uint32_t ndirs = 0;
    if (!read_exactly(h, &ndirs, sizeof ndirs)) { errno = EIO; return NULL; }
    for (uint32_t k = 0; k < ndirs; k++) {
        ForkDir d;
        if (!read_exactly(h, &d, sizeof d)) { errno = EIO; return NULL; }
        if (d.slot < 0 || d.length > 3 * 32768u) { errno = EIO; return NULL; }
        char *pattern = text_alloc((size_t)d.length + 1);
        if (!pattern) return NULL;
        if (!read_exactly(h, pattern, d.length)) { free(pattern); errno = EIO; return NULL; }
        pattern[d.length] = 0;
        int i = add_dir(pattern, d.slot);
        if (i < 0) continue;
        Dir *stream = table_look(&dirs, i, 0);
        for (int64_t r = 0; r < d.reads && FindNextFileW(stream->find, &stream->data); r++) stream->reads++;
        stream->pending = d.pending;
    }
    int mask;
    if (!read_exactly(h, &mask, sizeof mask)) { errno = EIO; return NULL; }
    sys_umask(mask);

    int fd = _open_osfhandle((intptr_t)h, _O_BINARY | _O_RDONLY);
    if (fd < 0) { errno = EMFILE; return NULL; }
    FILE *in = _fdopen(fd, "rb");
    if (!in) { _close(fd); errno = ENOMEM; return NULL; }
    setvbuf(in, NULL, _IOFBF, 1 << 20);
    return in;
}

/* ---------------------------------------------------------------- Windows */
/* The structure Windows of the Basis Library (lib/basis/windows.sml).

   A key of the registry is a number of this table; the seven keys at the
   roots are 0 to 6, in the order of the specification (classesRoot,
   currentUser, localMachine, users, performanceData, currentConfig,
   dynData), and are never closed. Names and text values cross this boundary
   as WTF-8; binary and numeric values remain bytes. */
#define ROOT_KEYS 7
static Table win_keys;   /* the keys from ROOT_KEYS on */
static HKEY key_of(int k) {
    static const HKEY roots[ROOT_KEYS] = {
        HKEY_CLASSES_ROOT, HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE, HKEY_USERS,
        HKEY_PERFORMANCE_DATA, HKEY_CURRENT_CONFIG, HKEY_DYN_DATA
    };
    return k < 0 ? NULL : k < ROOT_KEYS ? roots[k] : table_look(&win_keys, k - ROOT_KEYS, 0);
}
/* the error of a call of the registry, which returns it */
static int reg_failed(LONG e) { errno = errno_of_win((DWORD)e); return -1; }

/* open or, when create is set, create: out[0] 1 made, 2 opened; out[1] the key */
int sys_win_reg_open(int key, const char *name, int access, int create, int64_t out[2]) {
    HKEY parent = key_of(key), made;
    if (!parent) { errno = EBADF; return -1; }
    DWORD disposition = REG_OPENED_EXISTING_KEY;
    WCHAR *wide = text16(name, strlen(name), NULL);
    if (!wide) return -1;
    LONG r = create ? RegCreateKeyExW(parent, wide, 0, NULL, REG_OPTION_NON_VOLATILE, (REGSAM)access, NULL, &made, &disposition)
                    : RegOpenKeyExW(parent, wide, 0, (REGSAM)access, &made);
    free(wide);
    if (r != ERROR_SUCCESS) return reg_failed(r);
    int k = table_put(&win_keys, -1, made);
    if (k < 0) { RegCloseKey(made); errno = ENOMEM; return -1; }
    out[0] = disposition == REG_CREATED_NEW_KEY ? 1 : 2;
    out[1] = ROOT_KEYS + k;
    return 0;
}
int sys_win_reg_close(int key) {
    if (key < ROOT_KEYS) return 0;
    HKEY h = table_entry(&win_keys, key - ROOT_KEYS, 1);
    if (!h) return -1;
    LONG r = RegCloseKey(h);
    return r == ERROR_SUCCESS ? 0 : reg_failed(r);
}
int sys_win_reg_delete(int key, const char *name, int value) {
    HKEY h = key_of(key);
    if (!h) { errno = EBADF; return -1; }
    WCHAR *wide = text16(name, strlen(name), NULL);
    if (!wide) return -1;
    LONG r = value ? RegDeleteValueW(h, wide) : RegDeleteKeyW(h, wide);
    free(wide);
    return r == ERROR_SUCCESS ? 0 : reg_failed(r);
}
/* The name of the index-th subkey (or value): NULL with the error cleared
   when there are no more, NULL with an error on failure. */
char *sys_win_reg_enum(int key, int index, int value) {
    HKEY h = key_of(key);
    if (!h) { errno = EBADF; return NULL; }
    DWORD cap = 256;
    for (;;) {
        WCHAR *wide = text_alloc((size_t)cap * sizeof *wide);
        if (!wide) return NULL;
        DWORD n = cap;
        LONG r = value ? RegEnumValueW(h, (DWORD)index, wide, &n, NULL, NULL, NULL, NULL)
                       : RegEnumKeyExW(h, (DWORD)index, wide, &n, NULL, NULL, NULL, NULL);
        if (r == ERROR_MORE_DATA && cap <= 32768) { free(wide); cap *= 2; continue; }
        if (r != ERROR_SUCCESS) {
            free(wide);
            if (r == ERROR_NO_MORE_ITEMS) errno = 0; else reg_failed(r);
            return NULL;
        }
        char *bytes = text8(wide, n, NULL); free(wide);
        if (!bytes) return NULL;
        errno = 0; return bytes;
    }
}
/* The value named: its type of the registry and its bytes, as the registry
   keeps them (a string with its NUL). NULL with the error cleared, and
   *length -1, when there is no such value. */
char *sys_win_reg_query(int key, const char *name, int *type, int64_t *length) {
    HKEY h = key_of(key);
    if (!h) { errno = EBADF; return NULL; }
    WCHAR *wide = text16(name, strlen(name), NULL);
    if (!wide) return NULL;
    DWORD t = 0, cap = 0;
    LONG r = RegQueryValueExW(h, wide, NULL, &t, NULL, &cap);
    for (;;) {
        if (r == ERROR_FILE_NOT_FOUND) { free(wide); errno = 0; *length = -1; return NULL; }
        if (r != ERROR_SUCCESS && r != ERROR_MORE_DATA) { free(wide); reg_failed(r); return NULL; }
        if ((uint64_t)cap + 2 > SIZE_MAX) { free(wide); errno = ENOMEM; return NULL; }
        char *data = text_alloc((size_t)cap + 2);
        if (!data) { free(wide); return NULL; }
        DWORD n = cap;
        r = RegQueryValueExW(h, wide, NULL, &t, (BYTE *)data, &n);
        if (r == ERROR_MORE_DATA) { free(data); cap = n > cap ? n : cap * 2 + 2; continue; }
        if (r != ERROR_SUCCESS) { free(data); continue; }
        free(wide);
        size_t bytes = n;
        if (t == REG_SZ || t == REG_EXPAND_SZ || t == REG_MULTI_SZ) {
            if (n % sizeof(WCHAR)) { free(data); errno = EILSEQ; return NULL; }
            char *converted = text8((const WCHAR *)data, n / sizeof(WCHAR), &bytes);
            free(data); data = converted;
            if (!data) return NULL;
        }
        *type = (int)t; *length = (int64_t)bytes; errno = 0; return data;
    }
}
int sys_win_reg_set(int key, const char *name, int type, const char *data, int64_t length) {
    HKEY h = key_of(key);
    if (!h) { errno = EBADF; return -1; }
    if (length < 0 || (uint64_t)length > UINT32_MAX) { errno = E2BIG; return -1; }
    WCHAR *wide = text16(name, strlen(name), NULL), *converted = NULL;
    if (!wide) return -1;
    size_t bytes = (size_t)length;
    if (type == REG_SZ || type == REG_EXPAND_SZ || type == REG_MULTI_SZ) {
        size_t units;
        converted = text16(data, bytes, &units);
        if (!converted) { free(wide); return -1; }
        if (units > UINT32_MAX / sizeof(WCHAR)) { free(wide); free(converted); errno = E2BIG; return -1; }
        bytes = units * sizeof(WCHAR); data = (const char *)converted;
    }
    LONG r = RegSetValueExW(h, wide, 0, (DWORD)type, (const BYTE *)data, (DWORD)bytes);
    free(wide); free(converted);
    return r == ERROR_SUCCESS ? 0 : reg_failed(r);
}

/* Config: 0 the directory of Windows, 1 its system directory, 2 the name of
   the computer, 3 the name of the user; written as Windows writes them
   (C:\Windows), as the specification has it. */
char *sys_win_config(int what) { return config8(what); }
/* the version, as RtlGetVersion gives it (GetVersionEx gives what the
   program's manifest asks for): major, minor, build, platform; and the
   service pack */
char *sys_win_version(int64_t out[4]) {
    typedef LONG (WINAPI *RtlGetVersionFn)(PRTL_OSVERSIONINFOW);
    RtlGetVersionFn get = (RtlGetVersionFn)(void (*)(void))GetProcAddress(GetModuleHandleA("ntdll.dll"), "RtlGetVersion");
    RTL_OSVERSIONINFOW v;
    memset(&v, 0, sizeof v);
    v.dwOSVersionInfoSize = sizeof v;
    if (!get || get(&v) != 0) { errno = ENOSYS; return NULL; }
    out[0] = v.dwMajorVersion; out[1] = v.dwMinorVersion; out[2] = v.dwBuildNumber; out[3] = v.dwPlatformId;
    return text8(v.szCSDVersion, wcslen(v.szCSDVersion), NULL);
}
/* the volume whose root is given: its name and the name of its file system,
   one after the other; out[0] the serial, out[1] the longest name */
char *sys_win_volume(const char *root, int64_t out[2]) {
    WCHAR *path = path16(root);
    if (!path) return NULL;
    size_t len = wcslen(path);
    WCHAR *with_slash = text_alloc((len + 2) * sizeof *with_slash);
    if (!with_slash) { free(path); return NULL; }
    wcscpy(with_slash, path); free(path);
    if (len && with_slash[len - 1] != L'\\') { with_slash[len++] = L'\\'; with_slash[len] = 0; }
    /* The API bounds volume labels and filesystem names to MAX_PATH units. */
    WCHAR name[MAX_PATH + 1], system[MAX_PATH + 1];
    DWORD serial = 0, longest = 0, flags = 0;
    BOOL ok = GetVolumeInformationW(with_slash, name, MAX_PATH + 1, &serial, &longest, &flags, system, MAX_PATH + 1);
    DWORD error = GetLastError(); free(with_slash); SetLastError(error);
    if (!ok) { win_failed(NULL); return NULL; }
    char *a = text8(name, wcslen(name), NULL), *b = a ? text8(system, wcslen(system), NULL) : NULL;
    if (!a || !b) { free(a); return NULL; }
    size_t an = strlen(a) + 1, bn = strlen(b) + 1;
    char *packed = text_alloc(an + bn + 1);
    if (!packed) { free(a); free(b); return NULL; }
    memcpy(packed, a, an); memcpy(packed + an, b, bn); packed[an + bn] = 0; free(a); free(b);
    out[0] = (int64_t)serial; out[1] = (int64_t)longest; return packed;
}
/* the program Windows would open the file with (FindExecutable); NULL with
   the error cleared when there is none */
char *sys_win_find_executable(const char *name) {
    WCHAR *path = path16(name);
    if (!path) return NULL;
    /* FindExecutable itself has a MAX_PATH output contract. */
    WCHAR executable[MAX_PATH];
    HINSTANCE r = FindExecutableW(path, NULL, executable); free(path);
    if ((INT_PTR)r > 32) return path8(executable, wcslen(executable));
    errno = (INT_PTR)r == SE_ERR_NOASSOC || (INT_PTR)r == ERROR_FILE_NOT_FOUND || (INT_PTR)r == ERROR_PATH_NOT_FOUND ? 0 : EIO;
    return NULL;
}
/* ShellExecute, "open": a program with its argument (launchApplication), or
   a document with the program that opens it (openDocument) */
int sys_win_shell_execute(const char *file, const char *arg, int document) {
    const char *f = native(file);
    WCHAR *path = path16(f), *arguments = path && !document ? text16(arg, strlen(arg), NULL) : NULL;
    if (!path || (!document && !arguments)) { free(path); return -1; }
    if (!document && !executable(f)) { free(path); free(arguments); errno = ENOEXEC; return -1; }
    HINSTANCE r = ShellExecuteW(NULL, L"open", path, arguments, NULL, SW_SHOWNORMAL);
    free(path); free(arguments);
    if ((INT_PTR)r > 32) return 0;
    switch ((INT_PTR)r) {
    case ERROR_FILE_NOT_FOUND: case ERROR_PATH_NOT_FOUND: errno = ENOENT; break;
    case SE_ERR_ACCESSDENIED: errno = EACCES; break;
    case ERROR_BAD_FORMAT: errno = ENOEXEC; break;
    case SE_ERR_NOASSOC: case SE_ERR_ASSOCINCOMPLETE: errno = ENOEXEC; break;
    default: errno = EIO;
    }
    return -1;
}
/* A program with its arguments as one string, as CreateProcess takes them
   (Windows.execute and simpleExecute), and fds[] its standard streams. */
int64_t sys_win_spawn(const char *command, const char *arg, const int fds[3]) {
    char *line = malloc(strlen(command) + strlen(arg) + 8);
    if (!line) { errno = ENOMEM; return -1; }
    sprintf(line, "\"%s\"%s%s", command, *arg ? " " : "", arg);
    char *argv[] = { (char *)command, NULL };
    int64_t pid = started(spawn(command, argv, NULL, 0, fds, NULL, line, NULL, NULL, 0, NULL));
    free(line);
    return pid;
}
/* wait for a child and give the code it ended with, all 32 bits of it,
   which is what Windows.reap gives */
int sys_win_wait(int64_t pid, int nohang, int64_t *code) {
    Child *c;
    int64_t out[3];
    if (pid <= 0) { errno = ECHILD; return -1; }
    int r = ended(pid, nohang, &c);
    if (r > 0) *code = (int64_t)reap_child(c, out);
    return r;
}

/* DDE, as a client: a conversation with a service on a topic, in which
   commands are executed. Each conversation has its own instance of DDEML,
   and is a number of this table. A transaction waits for as long as the
   delay, and a busy service is asked again as many times as the retries
   say. */
typedef struct { DWORD instance; HCONV conversation; } Dde;
static Table dde;
__attribute__((force_align_arg_pointer))
static HDDEDATA CALLBACK dde_callback(UINT type, UINT format, HCONV conversation, HSZ a, HSZ b,
                                      HDDEDATA data, ULONG_PTR x, ULONG_PTR y) {
    (void)type; (void)format; (void)conversation; (void)a; (void)b; (void)data; (void)x; (void)y;
    return NULL;
}
static int dde_failed(DWORD instance) {
    UINT e = DdeGetLastError(instance);
    errno = e == DMLERR_NO_CONV_ESTABLISHED ? ECONNREFUSED : e == DMLERR_BUSY ? EBUSY
         : e == DMLERR_EXECACKTIMEOUT ? ETIMEDOUT : e == DMLERR_NOTPROCESSED ? EIO : EIO;
    return -1;
}
int sys_win_dde_start(const char *service, const char *topic) {
    DWORD instance = 0;
    WCHAR *ws = text16(service, strlen(service), NULL), *wt = ws ? text16(topic, strlen(topic), NULL) : NULL;
    if (!ws || !wt) { free(ws); return -1; }
    if (DdeInitializeW(&instance, dde_callback, APPCMD_CLIENTONLY, 0) != DMLERR_NO_ERROR) {
        free(ws); free(wt); errno = EIO; return -1;
    }
    HSZ s = DdeCreateStringHandleW(instance, ws, CP_WINUNICODE);
    HSZ t = DdeCreateStringHandleW(instance, wt, CP_WINUNICODE);
    free(ws); free(wt);
    HCONV c = DdeConnect(instance, s, t, NULL);
    int r = c ? 0 : dde_failed(instance);
    DdeFreeStringHandle(instance, s);
    DdeFreeStringHandle(instance, t);
    if (!c) { DdeUninitialize(instance); return r; }
    Dde *made = text_alloc(sizeof *made);
    int i = -1;
    if (made) { *made = (Dde){ instance, c }; i = table_put(&dde, -1, made); }
    if (i < 0) { free(made); DdeDisconnect(c); DdeUninitialize(instance); errno = ENOMEM; }
    return i;
}
int sys_win_dde_execute(int info, const char *command, int retries, int64_t delay_ms) {
    Dde *talk = table_entry(&dde, info, 0);
    if (!talk) return -1;
    DWORD timeout = delay_ms <= 0 ? 1 : delay_ms > 0x7fffffff ? 0x7fffffff : (DWORD)delay_ms;
    size_t units;
    WCHAR *wide = text16(command, strlen(command), &units);
    if (!wide) return -1;
    if (units >= UINT32_MAX / sizeof(WCHAR)) { free(wide); errno = E2BIG; return -1; }
    for (int attempt = 0; ; attempt++) {
        DWORD result = 0;
        HDDEDATA r = DdeClientTransaction((LPBYTE)wide, (DWORD)((units + 1) * sizeof(WCHAR)), talk->conversation,
                                          NULL, 0, XTYP_EXECUTE, timeout, &result);
        if (r) { free(wide); return 0; }
        UINT e = DdeGetLastError(talk->instance);
        if ((e == DMLERR_BUSY || (result & DDE_FBUSY)) && attempt < retries) { Sleep(timeout); continue; }
        free(wide); return dde_failed(talk->instance);
    }
}
int sys_win_dde_stop(int info) {
    Dde *talk = table_entry(&dde, info, 1);
    if (!talk) return -1;
    DdeDisconnect(talk->conversation);
    DdeUninitialize(talk->instance);
    free(talk);
    return 0;
}

/* ---------------------------------------------------------- executable memory */
void *sys_code_alloc(size_t size) {
    void *p = VirtualAlloc(NULL, size, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE);
    if (!p) errno = errno_of_win(GetLastError());
    return p;
}
size_t sys_code_page(void) {
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    return si.dwPageSize ? si.dwPageSize : 4096;
}
int sys_code_protect(void *code, size_t size, int executable) {
    DWORD old;
    if (!VirtualProtect(code, size, executable ? PAGE_EXECUTE_READ : PAGE_READWRITE, &old)) { errno = errno_of_win(GetLastError()); return 0; }
    return 1;
}
void sys_code_flush(void *code, size_t size) { FlushInstructionCache(GetCurrentProcess(), code, size); }
void sys_code_free(void *code, size_t size) { (void)size; VirtualFree(code, 0, MEM_RELEASE); }
/* A section of the paging file and two views of it. Not in the place of an
   executable's own section (at), which no view can take: refused. There is
   no fork (sys_has_fork), so no copy for a child. */
void *sys_code_twice(size_t size, void *at, void **write) {
    if (at) { errno = ENOSYS; return NULL; }
    HANDLE h = CreateFileMappingW(INVALID_HANDLE_VALUE, NULL, PAGE_EXECUTE_READWRITE | SEC_COMMIT,
                                  (DWORD)((uint64_t)size >> 32), (DWORD)size, NULL);
    if (!h) { errno = errno_of_win(GetLastError()); return NULL; }
    void *x = MapViewOfFile(h, FILE_MAP_READ | FILE_MAP_EXECUTE, 0, 0, size);
    void *w = x ? MapViewOfFile(h, FILE_MAP_WRITE, 0, 0, size) : NULL;
    DWORD e = GetLastError();
    CloseHandle(h);   /* (the views keep the section) */
    if (!w) {
        if (x) UnmapViewOfFile(x);
        errno = errno_of_win(e);
        return NULL;
    }
    *write = w;
    return x;
}
int sys_code_twice_again(void *code, void *write, size_t size, size_t low, size_t high) {
    (void)code; (void)write; (void)size; (void)low; (void)high;
    errno = ENOSYS;
    return 0;
}
void sys_code_twice_free(void *code, void *write, size_t size) { (void)size; UnmapViewOfFile(code); UnmapViewOfFile(write); }
int sys_code_marker(const char *path) { (void)path; errno = ENOSYS; return -1; }

/* ---------------------------------------------------------- interrupts:
   Ctrl-C and Ctrl-Break at the console, by a handler that Windows runs on a
   thread of its own; the words of who catches it are all it touches. The
   handler stays once it is there, and where nobody catches the interrupt it
   leaves it to the console, which ends the process. */
typedef struct Catcher {
    struct Catcher *next;
    volatile int *flag;
    volatile uintptr_t *limit, *alloc;
    void (*tell)(void *);
    void *who;
} Catcher;
static Catcher *catchers;   /* interrupt_lock's */
/* the user's interrupt: for each who catches it the flag, then the limits,
   each seen by the program's threads in that order (the handlers' threads
   are others); 0 where nobody does */
static int interrupt_now(void) {
    AcquireSRWLockExclusive(&interrupt_lock);
    int caught = catchers != NULL;
    for (Catcher *c = catchers; c; c = c->next) {
        /* the other bits of the flag are the VM's own (VM.interrupt) */
        __atomic_fetch_or(c->flag, 1, __ATOMIC_SEQ_CST);
        if (c->limit) __atomic_store_n(c->limit, 0, __ATOMIC_SEQ_CST);
        if (c->alloc) __atomic_store_n(c->alloc, 0, __ATOMIC_SEQ_CST);
        if (c->tell) c->tell(c->who);
    }
    ReleaseSRWLockExclusive(&interrupt_lock);
    return caught;
}
/* whether it has come for one of them */
static int interrupted_any(void) {
    AcquireSRWLockExclusive(&interrupt_lock);
    int come = 0;
    for (Catcher *c = catchers; c; c = c->next) come |= interrupted(c->flag);
    ReleaseSRWLockExclusive(&interrupt_lock);
    return come;
}
__attribute__((force_align_arg_pointer))
static BOOL WINAPI on_interrupt(DWORD event) {
    return (event == CTRL_C_EVENT || event == CTRL_BREAK_EVENT) && interrupt_now();
}
/* the events of RUNE_INTERRUPT_EVENT and JPY_INTERRUPT_EVENT (sys.h),
   watched on a thread of their own from the first catch: each set is the
   user's interrupt, as the console's handler's Ctrl-C is, and is reset */
static HANDLE event_of(const char *name) {
    /* these names and values are Rune's own ASCII handle protocol */
    WCHAR key[32], value[32];
    size_t n = strlen(name);
    if (n >= sizeof key / sizeof *key) return NULL;
    for (size_t i = 0; i <= n; i++) key[i] = (WCHAR)(unsigned char)name[i];
    DWORD got = GetEnvironmentVariableW(key, value, 32);
    if (!got || got >= 32) return NULL;
    WCHAR *end;
    unsigned long long h = wcstoull(value, &end, 10);
    return *end || h == 0 ? NULL : (HANDLE)(uintptr_t)h;
}
static DWORD WINAPI watch_events(LPVOID unused) {
    (void)unused;
    HANDLE hs[2];
    DWORD n = 0;
    HANDLE a = event_of("RUNE_INTERRUPT_EVENT"), b = event_of("JPY_INTERRUPT_EVENT");
    DWORD flags;
    /* only a handle of this process: a variable a parent passed on without
       its handle would fail every wait, the other's too */
    if (a && GetHandleInformation(a, &flags)) hs[n++] = a;
    if (b && b != a && GetHandleInformation(b, &flags)) hs[n++] = b;
    if (n == 0) return 0;
    for (;;) {
        DWORD r = WaitForMultipleObjects(n, hs, FALSE, INFINITE);
        if (r >= WAIT_OBJECT_0 + n) return 0;   /* WAIT_OBJECT_0 is 0: a failure, or an abandoned wait */
        ResetEvent(hs[r - WAIT_OBJECT_0]);
        interrupt_now();
    }
}
/* once, at the first catch: the handler, and the watcher where there is an
   event */
__attribute__((force_align_arg_pointer))
static BOOL CALLBACK interrupt_begin(PINIT_ONCE once, PVOID unused, PVOID *result) {
    (void)once; (void)unused; (void)result;
    if (!SetConsoleCtrlHandler(on_interrupt, TRUE)) return FALSE;
    if (event_of("RUNE_INTERRUPT_EVENT") || event_of("JPY_INTERRUPT_EVENT")) {
        HANDLE t = CreateThread(NULL, 0, watch_events, NULL, 0, NULL);
        if (t) CloseHandle(t);
    }
    return TRUE;
}
int sys_interrupt_catch(volatile int *flag, volatile uintptr_t *limit, volatile uintptr_t *alloc, void (*tell)(void *), void *who) {
    static INIT_ONCE begun = INIT_ONCE_STATIC_INIT;
    Catcher *c = text_alloc(sizeof *c), *known;
    if (!c) return -1;
    if (!InitOnceExecuteOnce(&begun, interrupt_begin, NULL, NULL)) { free(c); errno = EINVAL; return -1; }
    AcquireSRWLockExclusive(&interrupt_lock);
    for (known = catchers; known && known->flag != flag; known = known->next) { }
    if (known) { known->limit = limit; known->alloc = alloc; known->tell = tell; known->who = who; }
    else { *c = (Catcher){ catchers, flag, limit, alloc, tell, who }; catchers = c; }
    ReleaseSRWLockExclusive(&interrupt_lock);
    if (known) free(c);
    return 0;
}
void sys_interrupt_leave(volatile int *flag) {
    Catcher *gone = NULL;
    AcquireSRWLockExclusive(&interrupt_lock);
    for (Catcher **at = &catchers; *at; at = &(*at)->next)
        if ((*at)->flag == flag) { gone = *at; *at = gone->next; break; }
    ReleaseSRWLockExclusive(&interrupt_lock);
    free(gone);
}

void sys_interrupt_rings(void) { if (!interrupt_now()) TerminateProcess(GetCurrentProcess(), SIGNALLED_BY | 2); }

int64_t sys_event_new(void) {
    SECURITY_ATTRIBUTES sa;
    sa.nLength = sizeof sa;
    sa.lpSecurityDescriptor = NULL;
    sa.bInheritHandle = TRUE;   /* a child started after has it, by the same number */
    HANDLE h = CreateEventA(&sa, TRUE, FALSE, NULL);
    if (!h) { errno = errno_of_win(GetLastError()); return -1; }
    return (int64_t)(uintptr_t)h;
}
int sys_event_set(int64_t handle) {
    if (!SetEvent((HANDLE)(uintptr_t)handle)) { errno = errno_of_win(GetLastError()); return -1; }
    return 0;
}

/* RtlGenRandom, advapi32's SystemFunction036 */
BOOLEAN WINAPI SystemFunction036(PVOID buffer, ULONG length);
int sys_random(void *out, size_t n) {
    while (n > 0) {
        ULONG k = n > 0x10000 ? 0x10000 : (ULONG)n;
        if (!SystemFunction036(out, k)) { errno = EIO; return -1; }
        out = (char *)out + k;
        n -= k;
    }
    return 0;
}

/* ---------------------------------------------------------- the terminal
   of a line editor (sys.h; docs/plans/repl.md, D5). Raw is the console's
   records with VT input on: the console turns each key into the bytes a
   terminal of Unix sends, as UTF-16 in the records, which are read here and
   given out as UTF-8: a key-down's character as many times as it repeats,
   the character of an Alt key-up (the keypad's, and one from outside the
   layout), a surrogate pair as one code point, and a size record as a
   resize. Ctrl-C is a character like any other while raw. */
static struct {
    HANDLE in, out;
    DWORD before;               /* the input's mode as it was; saved: it is known */
    int saved;
    char undo[256];
    DWORD undo_n;
    int cols, rows;
    /* bytes taken from records and not yet given out */
    char queue[16384];
    size_t head, tail;
    WCHAR high;
} term;                         /* term_lock's */
/* whether it is raw: who makes it 0 puts it back, by what term says, which
   changes only while it is 0; an exit puts it back without the lock, which
   the thread that holds it may never give */
static LONG term_raw_on;
static int64_t term_resize_count;
static void term_restore(void) {
    if (!InterlockedExchange(&term_raw_on, 0)) return;
    if (term.undo_n > 0 && term.out) {
        DWORD wrote;
        WriteFile(term.out, term.undo, term.undo_n, &wrote, NULL);
    }
    SetConsoleMode(term.in, term.before);
}

int sys_term_size(int fd, int *cols, int *rows) {
    CONSOLE_SCREEN_BUFFER_INFO info;
    HANDLE own = console_of(fd);
    HANDLE hs[3] = {own, GetStdHandle(STD_OUTPUT_HANDLE), GetStdHandle(STD_ERROR_HANDLE)};
    for (int i = 0; i < 3; i++)
        if (hs[i] && hs[i] != INVALID_HANDLE_VALUE && GetConsoleScreenBufferInfo(hs[i], &info)) {
            *cols = info.srWindow.Right - info.srWindow.Left + 1;
            *rows = info.srWindow.Bottom - info.srWindow.Top + 1;
            return 0;
        }
    /* the console of an input whose outputs go elsewhere */
    HANDLE conout = !own ? INVALID_HANDLE_VALUE
                  : CreateFileW(L"CONOUT$", GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE,
                                NULL, OPEN_EXISTING, 0, NULL);
    int known = conout != INVALID_HANDLE_VALUE && GetConsoleScreenBufferInfo(conout, &info);
    if (conout != INVALID_HANDLE_VALUE) CloseHandle(conout);
    if (known) {
        *cols = info.srWindow.Right - info.srWindow.Left + 1;
        *rows = info.srWindow.Bottom - info.srWindow.Top + 1;
        return 0;
    }
    errno = ENOTTY;
    return -1;
}

int64_t sys_term_resizes(void) { return __atomic_load_n(&term_resize_count, __ATOMIC_SEQ_CST); }

/* term_lock held: 0, or the error */
static int term_enter(int in, int out, const char *undo, int64_t n, int quiet) {
    HANDLE h = console_of(in);
    if (!h) return ENOTTY;
    if (n < 0 || (size_t)n > sizeof term.undo) return EINVAL;
    if (!term.saved) {
        if (!GetConsoleMode(h, &term.before)) return ENOTTY;
        term.saved = 1;
        atexit(term_restore);
        sys_term_size(in, &term.cols, &term.rows);
    }
    InterlockedExchange(&term_raw_on, 0);
    memcpy(term.undo, undo, (size_t)n);
    term.undo_n = (DWORD)n;
    term.in = h;
    term.out = console_of(out);
    /* quiet: Ctrl-C the console's control event, as the user's interrupt */
    DWORD mode = ENABLE_VIRTUAL_TERMINAL_INPUT | ENABLE_WINDOW_INPUT | ENABLE_EXTENDED_FLAGS |
                 (quiet ? ENABLE_PROCESSED_INPUT : 0) |
                 (term.before & (ENABLE_QUICK_EDIT_MODE | ENABLE_INSERT_MODE));
    if (!SetConsoleMode(h, mode)) return ENOTSUP;
    InterlockedExchange(&term_raw_on, 1);
    return 0;
}
int sys_term_enter(int in, int out, const char *undo, int64_t n, int quiet, int drained) {
    (void)drained;
    AcquireSRWLockExclusive(&term_lock);
    int e = term_enter(in, out, undo, n, quiet);
    ReleaseSRWLockExclusive(&term_lock);
    if (e == 0) return 0;
    errno = e;
    return -1;
}

int sys_term_leaving(int *in, int *out, char undo[TERM_UNDO], int64_t *n) { (void)in; (void)out; (void)undo; (void)n; return 0; }
int sys_term_undo(int in, int out, const char *undo, int64_t n, const volatile int *cut) { (void)in; (void)out; (void)undo; (void)n; (void)cut; return -1; }
int sys_term_resize_fd(void) { return -2; }
int sys_term_leave(int how) {
    (void)how;
    AcquireSRWLockExclusive(&term_lock);
    term_restore();
    ReleaseSRWLockExclusive(&term_lock);
    return 0;
}

/* term_lock held, in these two */
static void term_put(uint32_t c) {
    char *q = term.queue + term.tail;
    if (term.tail + 4 > sizeof term.queue) return;
    if (c < 0x80) { q[0] = (char)c; term.tail += 1; }
    else if (c < 0x800) { q[0] = (char)(0xC0 | c >> 6); q[1] = (char)(0x80 | (c & 0x3F)); term.tail += 2; }
    else if (c < 0x10000) {
        q[0] = (char)(0xE0 | c >> 12); q[1] = (char)(0x80 | (c >> 6 & 0x3F)); q[2] = (char)(0x80 | (c & 0x3F));
        term.tail += 3;
    } else {
        q[0] = (char)(0xF0 | c >> 18); q[1] = (char)(0x80 | (c >> 12 & 0x3F));
        q[2] = (char)(0x80 | (c >> 6 & 0x3F)); q[3] = (char)(0x80 | (c & 0x3F));
        term.tail += 4;
    }
}
/* a unit of UTF-16: a half of a pair waits for the other; a lone half is
   U+FFFD */
static void term_put_unit(WCHAR u) {
    if (u >= 0xD800 && u < 0xDC00) {
        if (term.high) term_put(0xFFFD);
        term.high = u;
    } else if (u >= 0xDC00 && u < 0xE000) {
        if (term.high) term_put(0x10000 + ((uint32_t)(term.high - 0xD800) << 10) + (uint32_t)(u - 0xDC00));
        else term_put(0xFFFD);
        term.high = 0;
    } else {
        if (term.high) term_put(0xFFFD);
        term.high = 0;
        term_put(u);
    }
}

int64_t sys_term_read(int in, char *buf, int64_t n, int64_t ms, const volatile int *interrupt) {
    HANDLE h = console_of(in);
    if (!h) { errno = ENOTTY; return -1; }
    ULONGLONG deadline = ms < 0 ? 0 : GetTickCount64() + (ULONGLONG)ms;
    for (;;) {
        AcquireSRWLockExclusive(&term_lock);
        size_t k = term.tail - term.head;
        if ((int64_t)k > n) k = (size_t)n;
        memcpy(buf, term.queue + term.head, k);
        term.head += k;
        if (term.head == term.tail) term.head = term.tail = 0;
        ReleaseSRWLockExclusive(&term_lock);
        if (k > 0) return (int64_t)k;
        DWORD wait = INFINITE;
        if (ms >= 0) {
            ULONGLONG now = GetTickCount64();
            wait = now >= deadline ? 0 : deadline - now > 1000000000 ? 1000000000 : (DWORD)(deadline - now);
        }
        /* the user's interrupt is no record of the console's: in slices, as sys_poll has it */
        DWORD slice = interrupt && wait > 50 ? 50 : wait;
        DWORD w = WaitForSingleObject(h, slice);
        if (w != WAIT_TIMEOUT && w != WAIT_OBJECT_0) { errno = errno_of_win(GetLastError()); return -1; }
        if (interrupted_any()) return 0;
        if (w == WAIT_TIMEOUT) {
            if (ms >= 0 && GetTickCount64() >= deadline) return 0;
            continue;
        }
        DWORD waiting = 0;
        if (!GetNumberOfConsoleInputEvents(h, &waiting)) { errno = errno_of_win(GetLastError()); return -1; }
        if (waiting == 0) continue;
        INPUT_RECORD records[64];
        DWORD got = 0;
        if (!ReadConsoleInputW(h, records, 64, &got)) { errno = errno_of_win(GetLastError()); return -1; }
        int resized = 0;
        AcquireSRWLockExclusive(&term_lock);
        for (DWORD i = 0; i < got; i++) {
            if (records[i].EventType == WINDOW_BUFFER_SIZE_EVENT) { resized = 1; continue; }
            if (records[i].EventType != KEY_EVENT) continue;
            KEY_EVENT_RECORD *k = &records[i].Event.KeyEvent;
            WCHAR c = k->uChar.UnicodeChar;
            if (c == 0 || !(k->bKeyDown || k->wVirtualKeyCode == VK_MENU)) continue;
            /* a held key's repeats, as many as fit (64 records of 32 at most) */
            int times = k->bKeyDown && k->wRepeatCount > 1 ? (k->wRepeatCount < 32 ? k->wRepeatCount : 32) : 1;
            for (int t = 0; t < times; t++) term_put_unit(c);
        }
        if (resized) {
            /* the console sends a size record for the buffer too: count a
               change of the window */
            int cols, rows;
            resized = sys_term_size(in, &cols, &rows) == 0 && (cols != term.cols || rows != term.rows);
            if (resized) {
                term.cols = cols;
                term.rows = rows;
                __atomic_fetch_add(&term_resize_count, 1, __ATOMIC_SEQ_CST);
            }
        }
        int empty = term.head == term.tail;
        ReleaseSRWLockExclusive(&term_lock);
        if (empty && resized) return ms == 0 ? TERM_RESIZED : 0;
        if (empty && ms >= 0 && GetTickCount64() >= deadline) return 0;
    }
}

/* The heap's memory, committed whole as it is reserved, a huge object's
   too (the lifting-limits roadmap's D10): it costs its size in commit
   charge at once, as its fill would. A commit the system refuses -- past
   the commit limit, the memory and the page file -- is a refused mapping,
   NULL at once, which a request raises as Size (runtime/heap.c,
   vm_try_alloc); only bytes that another mapping took are tried again. A
   reservation cannot be trimmed here: where the bytes at the hint are
   taken, the room for the alignment is reserved, given back and the
   aligned part of it reserved again, which something else may take
   meanwhile, so it is tried again (Go's sysReserveAligned). */
static int commit_refused(void) {
    DWORD e = GetLastError();
    return e == ERROR_COMMITMENT_LIMIT || e == ERROR_NOT_ENOUGH_MEMORY || e == ERROR_OUTOFMEMORY;
}
void *sys_mem_reserve(size_t size, size_t align, void *hint) {
    char *p = VirtualAlloc(hint, size, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
    if (p && ((uintptr_t)p & (align - 1)) == 0) return p;
    if (p) VirtualFree(p, 0, MEM_RELEASE);
    else if (commit_refused()) return NULL;
    if (size + align < size) return NULL;
    for (int tries = 0; tries < 100; tries++) {
        char *room = VirtualAlloc(NULL, size + align, MEM_RESERVE, PAGE_NOACCESS);
        if (!room) return NULL;
        char *at = (char *)(((uintptr_t)room + align - 1) & ~(uintptr_t)(align - 1));
        VirtualFree(room, 0, MEM_RELEASE);
        p = VirtualAlloc(at, size, MEM_RESERVE | MEM_COMMIT, PAGE_READWRITE);
        if (p == at) return p;
        if (p) VirtualFree(p, 0, MEM_RELEASE);
        else if (commit_refused()) return NULL;
    }
    return NULL;
}
void sys_mem_release(void *p, size_t size) { (void)size; VirtualFree(p, 0, MEM_RELEASE); }
/* (a reservation cannot be trimmed: above, sys_mem_reserve) */
void *sys_range_reserve(size_t size, size_t align) {
    if (size + align < size) return NULL;
    for (int tries = 0; tries < 100; tries++) {
        char *room = VirtualAlloc(NULL, size + align, MEM_RESERVE, PAGE_NOACCESS);
        if (!room) return NULL;
        char *at = (char *)(((uintptr_t)room + align - 1) & ~(uintptr_t)(align - 1));
        VirtualFree(room, 0, MEM_RELEASE);
        if (VirtualAlloc(at, size, MEM_RESERVE, PAGE_NOACCESS) == at) return at;
    }
    return NULL;
}
int sys_range_commit(void *p, size_t size) { return VirtualAlloc(p, size, MEM_COMMIT, PAGE_READWRITE) != NULL; }
int sys_range_decommit(void *p, size_t size) { return VirtualFree(p, size, MEM_DECOMMIT) != 0; }
void sys_range_release(void *p, size_t size) { (void)size; VirtualFree(p, 0, MEM_RELEASE); }
/* large pages are a privilege here, and a mapping's from its start */
void sys_mem_huge(void *p, size_t size) { (void)p; (void)size; }

/* Dynamic native libraries use the same text boundary as other wide APIs. */
void *sys_library_open(const char *path, size_t n) {
    if (memchr(path, 0, n)) { errno = EINVAL; SetLastError(ERROR_INVALID_NAME); return NULL; }
    WCHAR *name = text16(path, n, NULL);
    if (!name) return NULL;
    HMODULE library = LoadLibraryW(name);
    DWORD error = GetLastError();
    free(name);
    if (!library) { errno = errno_of_win(error); SetLastError(error); }
    return library;
}
/* The program's namespace is this marker, no module: a name is looked up in
   the executable, then in each module loaded at that moment, in load order. */
static const char program_namespace;
void *sys_library_program(void) { return (void *)(uintptr_t)&program_namespace; }
static FARPROC program_symbol(const char *name) {
    HMODULE local[256], *modules = local;
    DWORD size = sizeof local, needed = 0;
    FARPROC procedure = NULL;
    for (;;) {
        if (!EnumProcessModules(GetCurrentProcess(), modules, size, &needed)) {
            DWORD error = GetLastError();
            if (modules != local) free(modules);
            SetLastError(error); return NULL;
        }
        if (needed <= size) break;
        if (modules != local) free(modules);
        size = needed;
        modules = malloc(size);
        if (!modules) { SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL; }
    }
    for (DWORD i = 0; i < needed / sizeof *modules && !procedure; i++) procedure = GetProcAddress(modules[i], name);
    if (modules != local) free(modules);
    if (!procedure) SetLastError(ERROR_PROC_NOT_FOUND);
    return procedure;
}
void *sys_library_symbol(void *library, const char *symbol, size_t n) {
    if (n == SIZE_MAX || memchr(symbol, 0, n)) { errno = EINVAL; SetLastError(ERROR_INVALID_NAME); return NULL; }
    char *name = malloc(n + 1);
    if (!name) { errno = ENOMEM; SetLastError(ERROR_NOT_ENOUGH_MEMORY); return NULL; }
    memcpy(name, symbol, n); name[n] = 0;
    FARPROC procedure = library == &program_namespace ? program_symbol(name) : GetProcAddress((HMODULE)library, name);
    DWORD error = GetLastError();
    free(name);
    void *address = NULL;
    if (sizeof address != sizeof procedure) { errno = ENOSYS; SetLastError(ERROR_NOT_SUPPORTED); return NULL; }
    memcpy(&address, &procedure, sizeof address);
    if (!procedure) { errno = errno_of_win(error); SetLastError(error); }
    return address;
}
int sys_library_close(void *library) {
    if (library == &program_namespace || FreeLibrary((HMODULE)library)) return 0;
    DWORD error = GetLastError(); errno = errno_of_win(error); SetLastError(error); return -1;
}
void sys_library_error(int *number, uint32_t *native, char *message, size_t capacity) {
    DWORD error = GetLastError();
    *number = errno; *native = error;
    const char *text = "Windows dynamic library operation failed";
    if (capacity) { size_t n = strlen(text); if (n >= capacity) n = capacity - 1; memcpy(message, text, n); message[n] = 0; }
}
void sys_foreign_capture(int *number, uint32_t *native) {
    DWORD error = GetLastError();
    *number = errno; *native = error;
}

/* ---------------------------------------------------------- shared memory regions */
#define MAX_SHM_REGIONS 4096

typedef struct {
    int used;
    int writable;
    HANDLE mapping;
    char *map_base;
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
    if (fd < 0 || sock_of(fd)) { errno = EBADF; return -1; }
    HANDLE h = (HANDLE)_get_osfhandle(fd);
    if (h == INVALID_HANDLE_VALUE) { errno = EBADF; return -1; }
    if (offset < 0 || length <= 0) { errno = EINVAL; return -1; }
    if (offset > INT64_MAX - length) { errno = EOVERFLOW; return -1; }
    /* (a mapping that may be written to would make the file longer) */
    LARGE_INTEGER size;
    if (GetFileSizeEx(h, &size) && offset + length > (int64_t)size.QuadPart) { errno = EINVAL; return -1; }
    SYSTEM_INFO si;
    GetSystemInfo(&si);
    int64_t gran = si.dwAllocationGranularity > 0 ? (int64_t)si.dwAllocationGranularity : 65536;
    int64_t delta = offset % gran;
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
    uint64_t end_off = (uint64_t)offset + (uint64_t)length;
    HANDLE m = CreateFileMappingW(h, NULL, writable ? PAGE_READWRITE : PAGE_READONLY,
                                  (DWORD)(end_off >> 32), (DWORD)end_off, NULL);
    if (!m) { errno = errno_of_win(GetLastError()); return -1; }
    void *p = MapViewOfFile(m, writable ? FILE_MAP_ALL_ACCESS : FILE_MAP_READ,
                            (DWORD)((uint64_t)aligned_off >> 32), (DWORD)(uint64_t)aligned_off, map_len);
    if (!p) {
        DWORD error = GetLastError();
        CloseHandle(m);
        errno = errno_of_win(error);
        return -1;
    }
    ShmRegion *r = &(*shm)->at[token];
    r->used = 1;
    r->writable = writable ? 1 : 0;
    r->mapping = m;
    r->map_base = (char *)p;
    r->base = (char *)p + delta;
    r->length = length;
    return token;
}

int sys_shm_unmap(SysShm *shm, int token) {
    ShmRegion *r = shm_slot(shm, token);
    if (!r) return -1;
    char *mb = r->map_base;
    HANDLE m = r->mapping;
    memset(r, 0, sizeof *r);
    int ok = UnmapViewOfFile(mb) != 0;
    DWORD error = ok ? 0 : GetLastError();
    if (!CloseHandle(m) && ok) { ok = 0; error = GetLastError(); }
    if (!ok) { errno = errno_of_win(error); return -1; }
    return 0;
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
    /* A plain acquire load, as POSIX's: InterlockedCompareExchange (p, 0, 0)
       is a locked write, which a read-only view (FILE_MAP_READ) refuses
       with an access violation. */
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
    (void)InterlockedExchange((volatile LONG *)(void *)(r->base + offset), (LONG)val);
    return 0;
}

void sys_shm_fence(void) {
    MemoryBarrier();
}

void sys_shm_free(SysShm **shm) {
    if (!*shm) return;
    for (int i = 0; i < MAX_SHM_REGIONS; i++) {
        ShmRegion *r = &(*shm)->at[i];
        if (r->used) { UnmapViewOfFile(r->map_base); CloseHandle(r->mapping); }
    }
    free(*shm);
    *shm = NULL;
}
