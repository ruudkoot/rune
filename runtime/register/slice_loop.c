/* The register VM's loop under the deterministic schedule (runevm --slice=N;
   docs/runtime.md, Fibers), in a file of its own beside interp.c's: the same
   bodies (reg_loop.h) and words (loop_words.h), and at each poll the count of
   instructions compared with the end of the running fiber's slice. */
#define RUNE_ONE_WORKER   /* (value.h; the schedule is one worker's) */
#include "loop_words.h"

#define LOOP_NAME loop_sliced_body
#define TRACED 0
#define SLICED 1
#include "reg_loop.h"
#undef LOOP_NAME
#undef TRACED
#undef SLICED

int loop_sliced(VM *vm, JitProgram *jit) { return loop_sliced_body(vm, jit); }
