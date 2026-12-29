/* The machine as the runtime knows it (docs/runtime.md, The machine;
   docs/plans/concurrent-runtime/concurrent-runtime.md, D20 and D21): which
   hardware threads there are and which of them the process may use, the sets
   they are grouped in -- cores, caches, dies, memory nodes, packages -- and
   the tree and the chain of levels those sets make.

   No order of the kinds is assumed: a node holds several L3 groups on one
   machine and lies inside one on the next. So a machine's levels are worked
   out from its sets, and a level's name is the kinds that are the same sets
   there. The hardware threads are numbered again in the order of the tree,
   so that every group of every level is a range of the new numbers.

   A Topology is filled by topo_read for the machine the program runs on, or
   by topo_read_linux for the files of a Linux system read some other way
   (tools/topology), and is its caller's: nothing here keeps anything in a
   variable of the file. */
#ifndef RUNE_TOPOLOGY_H
#define RUNE_TOPOLOGY_H

#include <stddef.h>
#include <stdint.h>

/* The kinds of group, finer first where two are of one size. */
enum {
    TOPO_THREAD, TOPO_CORE, TOPO_L1D, TOPO_L1I, TOPO_L2, TOPO_L2I, TOPO_CLUSTER, TOPO_L3, TOPO_L4, TOPO_DIE,
    TOPO_NODE, TOPO_PACKAGE, TOPO_BOOK, TOPO_DRAWER,
    TOPO_NGROUP,    /* memory nodes within one distance of each other */
    TOPO_MACHINE, TOPO_KINDS
};
const char *topo_kind_name(int kind);
int topo_kind(const char *name);    /* -1: none is called so */

/* A set of hardware threads (or of memory nodes) by the system's numbers:
   Topology.words words of 64 bits. */
typedef uint64_t *TopoSet;

typedef struct TopoGroup {
    TopoSet set;
    int64_t bytes;      /* a cache's size; 0 where it is not said */
    int line;           /* and its line's */
    int index;          /* which of a thread's caches it is, as the system numbers them */
} TopoGroup;

/* The groups of a kind; of the node groups, those of one distance. */
typedef struct TopoFamily {
    int kind, distance;
    int overlap;        /* two of them share a thread and are not the same: no level */
    TopoGroup *groups;
    int n, cap;
    int *of;            /* the place of each thread's group, by the system's number, from 1; 0: it is in none */
} TopoFamily;

typedef struct TopoNode {
    int os;             /* the system's number for it */
    TopoSet threads;    /* empty: a node of memory alone */
    TopoSet initiators; /* of such a node, the nodes the firmware says it is local to; NULL: it does not say */
    int near;           /* and the nearest node with threads, by its place in the table; -1 */
    int64_t bytes;      /* its memory; -1 where the system does not say */
} TopoNode;

/* A set of the tree: a distinct set of hardware threads that some kind
   names, covering the threads first .. first + count - 1 of the tree's order. */
typedef struct TopoBranch {
    TopoSet set;
    uint32_t kinds;     /* bit k: kind k has it */
    int parent, child, next, depth;     /* places in the table; -1 */
    int first, count;
} TopoBranch;

/* A level: the kinds whose groups are the same sets on this machine. Group
   g covers the threads start[g] .. start[g + 1] - 1 of the tree's order. */
typedef struct TopoLevel {
    uint32_t kinds;
    int groups;
    int *start;
    int filled;         /* the groups made up from the level below, for threads that are in none of the kind */
} TopoLevel;

typedef struct TopoThread {
    int os;             /* the system's number for it */
    int node;           /* its memory node's place in the table; -1 */
    int capacity;       /* how strong its core is, in the system's own measure; 0 where it does not say */
    int class_;         /* cores of one shape and strength have one number, from 0 */
} TopoThread;

/* What the building of the tree found that a machine should not be. */
enum {
    TOPO_ODD_DATA = 1,  /* the system contradicts itself */
    TOPO_ODD_CROSS = 2, /* two sets that share threads and lie neither inside the other */
    TOPO_ODD_MIXED = 4, /* a kind that lies inside another here and around it there */
    TOPO_ODD_HOLE = 8,  /* a kind that some threads are in no group of */
    TOPO_ODD_TWIN = 16, /* two memory nodes of the same threads */
    TOPO_ODD_CHAIN = 32 /* two nodes of a group that are farther apart than what groups them */
};

typedef struct Topology {
    int highest;                /* the sets hold 0 .. highest, */
    size_t words;               /* in so many words */
    TopoSet online;             /* the hardware threads there are, */
    TopoSet possible;           /* and those there may be (with TOPO_ALL) */
    TopoSet usable;             /* those the process may run on: online, in its cpuset and in its affinity mask */
    int64_t quota, period;      /* it may use quota / period processors at once; quota -1: no limit but usable */
    int *capacity;              /* by the system's number (TopoThread.capacity) */
    TopoFamily *families;
    int nfamilies;
    TopoNode *nodes;            /* by rising number */
    int nnodes;
    int *distance;              /* nnodes * nnodes, as the firmware gives them; NULL */
    /* topo_build's: */
    TopoBranch *tree;           /* the root, the whole machine, first */
    int nbranches;
    TopoThread *threads;        /* in the tree's order */
    int nthreads;
    TopoLevel *levels;          /* finest first: the hardware thread, ... the machine */
    int nlevels;
    unsigned odd;               /* TOPO_ODD_* */
    long opened;                /* the files and directories asked for, whether they were there or not */
    void *blocks;               /* what is allocated, for topo_free */
} Topology;

/* How much is read of a machine: what the process may use; that and the
   cores of it; everything, and the tree built. */
enum { TOPO_USABLE, TOPO_CORES, TOPO_ALL };

/* A topology whose sets hold the numbers 0 .. highest, with nothing in it. */
void topo_init(Topology *t, int highest);
void topo_free(Topology *t);
/* n bytes of zeros that topo_free frees; the program ends where there are none. */
void *topo_room(Topology *t, size_t n);

TopoSet topo_set(Topology *t);
void topo_set_add(const Topology *t, TopoSet s, int64_t member);    /* one past highest is left out */
int topo_set_has(const Topology *t, const uint64_t *s, int member);
int topo_set_count(const Topology *t, const uint64_t *s);
int topo_set_next(const Topology *t, const uint64_t *s, int from);  /* the first member at or after it; -1 */
int topo_set_equal(const Topology *t, const uint64_t *a, const uint64_t *b);
int topo_set_inside(const Topology *t, const uint64_t *a, const uint64_t *b);
int topo_set_meets(const Topology *t, const uint64_t *a, const uint64_t *b);
void topo_set_empty(const Topology *t, TopoSet s);
void topo_set_keep(const Topology *t, TopoSet a, const uint64_t *b);    /* a's members that are b's */
void topo_set_join(const Topology *t, TopoSet a, const uint64_t *b);    /* and b's to a's */

/* Adds a group, which is copied, to its kind's family, or finds it there;
   NULL for an empty one. The pointer is good until the next is added. */
TopoGroup *topo_group(Topology *t, int kind, const uint64_t *set);
/* The family of a kind; NULL where the machine has none. */
const TopoFamily *topo_family(const Topology *t, int kind);
/* Adds a memory node, or finds it; the same of the pointer. */
TopoNode *topo_node(Topology *t, int os);

/* The tree, the order and the levels, once everything read is in. */
void topo_build(Topology *t);
/* A machine of which only the number of hardware threads is known: each is a
   core, and there is one memory node. t is made here. */
void topo_plain(Topology *t, int threads, int what);

/* The processors the process may use at once (D20): the hardware threads of
   the usable set, or with cores the cores that have one, and no more than
   the quota rounded up; at least 1. */
int topo_processors(const Topology *t, int cores);
/* The same of the machine that the program runs on, as it is now. */
int topo_processors_now(int cores);
/* Where each of n workers is to stay, the usable threads of one group of a
   kind (D22). A worker has a hardware thread's group, and the threads are gone
   through in the tree's order, the first usable one of every core before any
   core's second, and from the beginning again where there are more workers. 0,
   or -1 where a usable thread is in no group of the kind. Of a topology that
   was read with TOPO_ALL. */
int topo_spread(Topology *t, int kind, int n, TopoSet *sets);

/* The machine the program runs on. t is made here, and has a hardware thread
   at least: a system that says nothing has one. */
void topo_read(Topology *t, int what);

/* ---- a Linux system, from its files (sys/sysfs.c) */

/* Where the files are read from. read gives the whole text of one, malloc'd,
   or NULL; its path has no slash in front. Two paths are no file's: one that
   ends in * is the numbers N of the names that go on so in that directory
   (cpu/cpu*: 0-15), and "affinity" the process's affinity mask, both in the
   kernel's own form of a list (0-3,8); a directory that is not there is NULL
   and one without such a name is empty. */
typedef struct TopoFiles TopoFiles;
struct TopoFiles {
    char *(*read)(TopoFiles *files, const char *path);
    const char *root;       /* read's own: the directory they are beneath, "" for the system's */
};
/* 0, or -1 where the files name no hardware thread at all. t is made here. */
int topo_read_linux(Topology *t, TopoFiles *files, int what);

#endif
