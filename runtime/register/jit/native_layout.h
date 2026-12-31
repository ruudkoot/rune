/* runtime/register/jit/native_layout.h -- what the native back end
   (lib/native; docs/plans/performance/ir-and-optimization.md, M13) knows
   of the register VM beyond the names of runtime/native/native_offsets.h:
   the frame's header, the room's slack, the layout of a closure, the
   collector's chunks and the real's encoding. One list (an X-macro), so
   that the generator of lib/native's layout (templates.c, built with
   -DRUNE_ASM_SML) and the loader of its images (aot.c) cannot disagree;
   native_layout_key folds both lists into the number an image carries,
   which the loader compares with its own, so that an image made for
   another build of the VM is refused, not run. */
#ifndef RUNE_NATIVE_LAYOUT_H
#define RUNE_NATIVE_LAYOUT_H
#include "native/native_offsets.h"
#include "register/regvm.h"
#include "gc/gc.h"
#include <stdint.h>

/* the builds whose values or barrier differ, which the sequences follow
   (value.h): 1 where the build is one of them */
#ifdef RUNE_INT64
#define NATIVE_INT64 1
#else
#define NATIVE_INT64 0
#endif
#ifdef RUNE_REAL_BOXED
#define NATIVE_REAL_BOXED 1
#else
#define NATIVE_REAL_BOXED 0
#endif
#ifdef RUNE_GC_BITS
#define NATIVE_GC_BITS 1
#else
#define NATIVE_GC_BITS 0
#endif
#ifdef RUNE_BARRIER_CARDS
#define NATIVE_BARRIER_CARDS 1
#else
#define NATIVE_BARRIER_CARDS 0
#endif

#define NATIVE_LAYOUT(X) \
    X("INT64", NATIVE_INT64) \
    X("REAL_BOXED", NATIVE_REAL_BOXED) \
    X("GC_BITS", NATIVE_GC_BITS) \
    X("BARRIER_CARDS", NATIVE_BARRIER_CARDS) \
    X("REG_HEADER", REG_HEADER) \
    X("REG_PAP", REG_PAP) \
    X("NATIVE_SLACK", NATIVE_SLACK) \
    X("NATIVE_FIBER_SLACK", NATIVE_FIBER_SLACK) \
    X("THUNKS_OWNED", THUNKS_OWNED) \
    X("CHUNK_SIZE", CHUNK_SIZE) \
    X("GC_CARD_SHIFT", GC_CARD_SHIFT) \
    X("GC_BLOCK_SHIFT", GC_BLOCK_SHIFT) \
    X("REAL_BOX_ZERO", REAL_BOX_ZERO) \
    X("REAL_ROT_SHIFT", 61) \
    X("PAYLOAD_ALIGN", PAYLOAD_ALIGN) \
    X("PAYLOAD_MIN", PAYLOAD_MIN) \
    X("CLOSURE_NARY0", CLOSURE_NARY(0)) \
    X("VM_RETS_N", VM_RETS) \
    X("PRIM_COUNT", PRIM__COUNT)

/* FNV-1a over the names and the values of both lists, its low 30 bits
   (NativeLayout.layoutKey, which a 31-bit int holds): what an image is
   made for */
static inline uint32_t native_layout_fold(uint32_t h, const char *name, int64_t v) {
    for (const char *c = name; *c; c++) h = (h ^ (uint8_t)*c) * 16777619u;
    for (int i = 0; i < 8; i++) h = (h ^ (uint8_t)((uint64_t)v >> (8 * i))) * 16777619u;
    return h;
}
static inline uint32_t native_layout_key(void) {
    uint32_t h = 2166136261u;
#define NATIVE_FOLD(name, value) h = native_layout_fold(h, name, (int64_t)(value));
    NATIVE_OFFSETS(NATIVE_FOLD)
    NATIVE_LAYOUT(NATIVE_FOLD)
#undef NATIVE_FOLD
    return h & 0x3fffffffu;
}
#endif
