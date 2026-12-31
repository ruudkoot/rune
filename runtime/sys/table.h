/* The tables of the system layers (sys_posix.c, sys_win.c): what the
   library names by a small number, a directory stream or a poller. A new
   entry takes the lowest number that is free. The entries are pointers, so
   what one points to stays where it is when the table grows; the tables
   are the process's, and behind the lock of the layer that includes this,
   which says how it is held:

     TABLE_HOLD()     take it
     TABLE_LET_GO()   and give it back

   The lock is held for the table, not for what an entry points to: a
   thread that closes a stream another one reads is the program's fault. */
#ifndef RUNE_SYS_TABLE_H
#define RUNE_SYS_TABLE_H

#include <errno.h>
#include <limits.h>
#include <stdlib.h>

typedef struct { void **at; int length; } Table;

/* v at i, or at the lowest free number where i is -1: the number, or -1 */
static inline int table_put(Table *t, int i, void *v) {
    TABLE_HOLD();
    if (i < 0) for (i = 0; i < t->length && t->at[i]; i++) { }
    if (i >= t->length) {
        int length = i < 8 ? 8 : i < INT_MAX / 2 ? 2 * i : INT_MAX;
        void **grown = i < length ? realloc(t->at, (size_t)length * sizeof *grown) : NULL;
        if (!grown) { TABLE_LET_GO(); errno = ENOMEM; return -1; }
        for (int k = t->length; k < length; k++) grown[k] = NULL;
        t->at = grown;
        t->length = length;
    }
    t->at[i] = v;
    TABLE_LET_GO();
    return i;
}

/* what i names, or NULL; with take it names it no longer */
static inline void *table_look(Table *t, int i, int take) {
    TABLE_HOLD();
    void *v = i >= 0 && i < t->length ? t->at[i] : NULL;
    if (v && take) t->at[i] = NULL;
    TABLE_LET_GO();
    return v;
}

/* the same, where nothing is EBADF */
static inline void *table_entry(Table *t, int i, int take) {
    void *v = table_look(t, i, take);
    if (!v) errno = EBADF;
    return v;
}

#endif
