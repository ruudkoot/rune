/* What is live where in a function of the register bytecode (live.c). */
#ifndef RUNE_REGISTER_LIVE_H
#define RUNE_REGISTER_LIVE_H

#include "vm.h"

void reg_uses_defs(const Program *p, uint32_t pc, uint64_t *uses, uint64_t *def);
uint64_t *reg_liveness(const Program *p, uint32_t from, uint32_t to, const uint8_t *start, uint64_t *raised);
uint64_t reg_frame_live(VM *vm, uint32_t func, uint32_t ret_pc);
const uint64_t *reg_frame_more(VM *vm, uint32_t func, uint32_t ret_pc);
/* the table of a function whose code was made elsewhere (lib/native's, jit/aot.c), made now: the pcs its frames wait
   at and what is live at each. Of a frame of more than 64 slots those its code runs at as it calls into C too, and of
   each which of the NSETS sets it has for the slots past the 64th, 64 to a word */
void reg_frame_live_set(VM *vm, uint32_t func, uint32_t n, const uint32_t *pcs, const uint64_t *masks,
                        const uint32_t *rows, uint32_t nsets, const uint64_t *sets);

#endif
