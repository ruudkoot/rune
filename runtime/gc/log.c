/* --gc-log FILE (docs/runtime.md, *The collector's log*): a line for every
   pass of the collector, in the columns its header names, and lines at
   exit that agree with --count and --stats. */
#include "gc/gc.h"
#include "events.h"
#include "sys/sys.h"
#include <string.h>

/* What a pass began with: the allocation clock (deterministic: bytes and
   objects the program allocated, instructions executed, the boxes apart),
   the bytes in the heap and the clocks. The thread's processor time is
   read where there is a log alone. */
void log_pass_begin(VM *vm, PassMark *m) {
    Totals made = vm_totals(vm);
    m->bytes = made.bytes;
    m->objects = made.objects;
    m->instrs = made.instructions;
    m->boxes = made.boxes;
    m->box_bytes = made.box_bytes;
    m->used_before = USED_STOCK(vm);
    m->cpu0 = vm->shared->gc_log ? sys_thread_time_ns() : 0;
    m->t0 = sys_clock_ns();
    EVENT_AT(vm, EV_COLLECTS, m->t0, 0, 0);
}

void log_pass_end(VM *vm, const PassMark *m, const char *kind, int64_t pause) {
    EVENT_AT(vm, EV_COLLECTED, m->t0 + pause, kind[0] == 'f' ? EVENT_FULL : kind[1] == 'i' ? EVENT_MINOR : EVENT_MARK, USED_STOCK(vm));
    if (!vm->shared->gc_log) return;
    int64_t cpu = sys_thread_time_ns() - m->cpu0;
    uint64_t resident, peak_resident, peak_virtual;
    sys_mem_usage(&resident, &peak_resident, &peak_virtual);
    /* seq kind vmgc bytes objects instrs boxes box_bytes used_before copied
       copied_objs promoted slots live_slots frames other_roots cards_dirty
       cards_scanned remembered live_after heap_size pause_ns cpu_ns
       rss_bytes t_ns cards_young fields_scanned */
    /* copied: a minor's promotion, a full's whole copy (or what it marked
       in place), a pass of the low-pause collector's cycle what it marked */
    int minor = strcmp(kind, "minor") == 0;
#ifdef RUNE_CENSUS
    uint64_t copied = minor ? vm->gc_counts.promoted : (uint64_t)vm->gc.to_used_stock;
#else
    uint64_t copied = minor ? vm->gc_counts.promoted : (uint64_t)vm->gc.to_used;
#endif
    fprintf(vm->shared->gc_log, "%llu %s %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %llu %lld %lld %llu %lld %llu %llu\n",
            (unsigned long long)vm->shared->gc_count, kind, (unsigned long long)vm->gc_calls,
            (unsigned long long)m->bytes, (unsigned long long)m->objects, (unsigned long long)m->instrs,
            (unsigned long long)m->boxes, (unsigned long long)m->box_bytes, (unsigned long long)m->used_before,
            (unsigned long long)copied, (unsigned long long)vm->gc_counts.objects,
            (unsigned long long)vm->gc_counts.promoted,
            (unsigned long long)vm->gc_counts.slots, (unsigned long long)vm->gc_counts.live_slots,
            (unsigned long long)vm->gc_counts.frames, (unsigned long long)vm->gc_counts.other_roots,
            (unsigned long long)vm->gc_counts.cards_dirty, (unsigned long long)vm->gc_counts.cards_scanned,
            (unsigned long long)vm->gc_counts.remembered,
            (unsigned long long)USED_STOCK(vm), (unsigned long long)vm->gc.size,
            (long long)pause, (long long)cpu, (unsigned long long)resident, (long long)(m->t0 - vm->gc_log_t0),
            (unsigned long long)vm->gc_counts.cards_young, (unsigned long long)vm->gc_counts.fields);
}

void heap_log_open(VM *vm, const char *path) {
    vm->shared->gc_log = fopen(path, "w");
    if (!vm->shared->gc_log) { fprintf(stderr, "runevm: --gc-log %s: cannot open\n", path); vm_stop(vm, 2); }
    fprintf(vm->shared->gc_log, "# rune-gc-log 1 nursery=%zu heap=%zu fill=%u limit=%zu\n", vm->gc.nursery_size, vm->gc.size, vm->shared->heap_fill, vm->shared->heap_limit);
    fprintf(vm->shared->gc_log, "# seq kind vmgc bytes objects instrs boxes box_bytes used_before copied copied_objs promoted "
            "slots live_slots frames other_roots cards_dirty cards_scanned remembered live_after heap_size "
            "pause_ns cpu_ns rss_bytes t_ns cards_young fields_scanned\n");
    vm->gc_log_t0 = sys_clock_ns();
}

/* the end of the run: the clock where it stopped, and the peaks */
void heap_log_close(VM *vm) {
    if (!vm->shared->gc_log) return;
    uint64_t resident, peak_resident, peak_virtual;
    sys_mem_usage(&resident, &peak_resident, &peak_virtual);
    Totals made = vm_totals(vm);
    fprintf(vm->shared->gc_log, "# end bytes %llu objects %llu instrs %llu boxes %llu box_bytes %llu collections %llu gc_ns %llu "
            "vmpeak_kb %llu vmhwm_kb %llu\n",
            (unsigned long long)made.bytes, (unsigned long long)made.objects,
            (unsigned long long)made.instructions, (unsigned long long)made.boxes,
            (unsigned long long)made.box_bytes, (unsigned long long)vm->shared->gc_count,
            (unsigned long long)vm->gc_ns, (unsigned long long)(peak_virtual / 1024),
            (unsigned long long)(peak_resident / 1024));
    fprintf(vm->shared->gc_log, "# wall_ns %lld\n", (long long)(sys_clock_ns() - vm->gc_log_t0));
    fclose(vm->shared->gc_log);
    vm->shared->gc_log = NULL;
}
