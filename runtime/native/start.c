/* start.c: what a native executable (rune --native -o PROG;
   runtime/register/README.md, Native executables) has of its own in place
   of the C compiler's files, so that lib/link links it with the runtime's
   archive (build/librunevm.a) and the table of its imports
   (build/native-link.txt) alone and reads no C development file: the entry
   point of Scrt1.o, atexit of libc_nonshared.a and the one function of
   libgcc the runtime's C may call. For Linux with glibc on x86-64
   (docs/plans/performance/ir-and-optimization.md, M16, D32 C). */
#include <stdint.h>

#if defined(__linux__) && defined(__x86_64__)

extern int main(int argc, char **argv);
/* glibc's: runs main and exits with what it gives. Its fourth and fifth
   arguments are the executable's initialisers and finalisers, which the
   runtime has none of: glibc 2.34 and later take a null fourth argument as
   the word to run .init_array themselves, older ones run nothing. */
extern int __libc_start_main(int (*main_fn)(int, char **), int argc, char **argv, void (*init)(void), void (*fini)(void),
                             void (*rtld_fini)(void), void *stack_end) __attribute__((noreturn));
extern int __cxa_atexit(void (*f)(void *), void *arg, void *dso);

/* The entry the kernel (or the dynamic loader) jumps to: argc at the
   stack's top, argv after it, the loader's finaliser in rdx; no return
   address, so the outermost frame. */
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

__attribute__((used, noreturn)) void rune_start(void **sp, void (*rtld_fini)(void)) {
    __libc_start_main(main, (int)(intptr_t)sp[0], (char **)(sp + 1), 0, 0, rtld_fini, sp);
}

/* The program's own handler, not a shared object's: no handle. */
int atexit(void (*f)(void)) {
    return __cxa_atexit((void (*)(void *))(uintptr_t)f, 0, 0);
}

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
