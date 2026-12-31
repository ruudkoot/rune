/* start.c: what a native executable (rune --native -o PROG;
   runtime/register/README.md, Native executables) has of its own in place
   of the C compiler's files, so that lib/link links it with the runtime's
   archive (build/librunevm.a) and the table of its imports
   (build/native-link.txt) alone and reads no C development file: the entry
   point of Scrt1.o, atexit of libc_nonshared.a and the functions of
   libgcc the runtime's C may call. For Linux with glibc on x86-64 and
   AArch64 (docs/plans/performance/ir-and-optimization.md, M16, M21, D32 C). */
#include <stdint.h>

#if defined(__linux__) && (defined(__x86_64__) || defined(__aarch64__))

extern int main(int argc, char **argv);
/* glibc's: runs main and exits with what it gives. Its fourth and fifth
   arguments are the executable's initialisers and finalisers, which the
   runtime has none of: glibc 2.34 and later take a null fourth argument as
   the word to run .init_array themselves, older ones run nothing. */
extern int __libc_start_main(int (*main_fn)(int, char **), int argc, char **argv, void (*init)(void), void (*fini)(void),
                             void (*rtld_fini)(void), void *stack_end) __attribute__((noreturn));
extern int __cxa_atexit(void (*f)(void *), void *arg, void *dso);

/* The entry the kernel (or the dynamic loader) jumps to: argc at the
   stack's top, argv after it, the loader's finaliser in rdx (AArch64: x0);
   no return address, so the outermost frame. */
#if defined(__aarch64__)
__asm__(
    ".text\n"
    ".globl _start\n"
    ".hidden _start\n"
    ".type _start, %function\n"
    "_start:\n"
    "    .cfi_startproc\n"
    "    .cfi_undefined x30\n"
    "    mov x29, xzr\n"
    "    mov x30, xzr\n"
    "    mov x1, x0\n"
    "    mov x0, sp\n"
    "    bl rune_start\n"
    "    brk #0\n"
    "    .cfi_endproc\n"
    "    .size _start, .-_start\n");
#else
__asm__(
    ".text\n"
    ".globl _start\n"
    ".hidden _start\n"
    ".type _start, @function\n"
    "_start:\n"
    "    .cfi_startproc\n"
    "    .cfi_undefined rip\n"
    "    xorl %ebp, %ebp\n"
    "    movq %rsp, %rdi\n"
    "    movq %rdx, %rsi\n"
    "    andq $-16, %rsp\n"
    "    call rune_start\n"
    "    hlt\n"
    "    .cfi_endproc\n"
    "    .size _start, .-_start\n");
#endif

__attribute__((used, noreturn)) void rune_start(void **sp, void (*rtld_fini)(void)) {
    __libc_start_main(main, (int)(intptr_t)sp[0], (char **)(sp + 1), 0, 0, rtld_fini, sp);
}

/* The program's own handler, not a shared object's: no handle. */
int atexit(void (*f)(void)) {
    return __cxa_atexit((void (*)(void *))(uintptr_t)f, 0, 0);
}

#if defined(__aarch64__)
/* What __builtin___clear_cache calls on AArch64 (runtime/sys/sys_posix.c,
   sys_code_flush), so that code just written may run: its lines written
   back from the data cache to where the two caches meet, then taken out of
   the instruction cache, each only where the machine says it has to be
   (CTR_EL0: the lines' sizes, and bits 28 and 29). The runtime is compiled
   -mno-outline-atomics, and so needs nothing else of libgcc. */
void __clear_cache(void *from, void *to) {
    uint64_t ctr, start = (uint64_t)(uintptr_t)from, stop = (uint64_t)(uintptr_t)to;
    if (start == stop) return;
    __asm__ __volatile__("mrs %0, ctr_el0" : "=r"(ctr));
    if (!(ctr >> 28 & 1)) {
        uint64_t line = 4u << (ctr >> 16 & 15);
        for (uint64_t at = start & ~(line - 1); at < stop; at += line) __asm__ __volatile__("dc cvau, %0" : : "r"(at) : "memory");
    }
    __asm__ __volatile__("dsb ish" : : : "memory");
    if (!(ctr >> 29 & 1)) {
        uint64_t line = 4u << (ctr & 15);
        for (uint64_t at = start & ~(line - 1); at < stop; at += line) __asm__ __volatile__("ic ivau, %0" : : "r"(at) : "memory");
        __asm__ __volatile__("dsb ish" : : : "memory");
    }
    __asm__ __volatile__("isb" : : : "memory");
}
#endif

/* What __builtin_popcountll is where the machine is not said to have the
   instruction. */
int __popcountdi2(int64_t x) {
    uint64_t n = (uint64_t)x;
    n -= n >> 1 & 0x5555555555555555u;
    n = (n & 0x3333333333333333u) + (n >> 2 & 0x3333333333333333u);
    n = (n + (n >> 4)) & 0x0f0f0f0f0f0f0f0fu;
    return (int)(n * 0x0101010101010101u >> 56);
}

#endif
