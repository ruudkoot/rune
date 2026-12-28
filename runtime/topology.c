/* The machine's sets, their tree and its levels (topology.h). It is made of
   what a system layer or a recording says and asks the system for nothing
   itself. */
#include "topology.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

const char *topo_kind_name(int kind) {
    static const char *const names[TOPO_KINDS] = {
        "pu", "core", "l1d", "l1i", "l2", "l2i", "cluster", "l3", "l4", "die", "node", "package", "book", "drawer",
        "ngroup", "machine"
    };
    return names[kind];
}
int topo_kind(const char *name) {
    for (int k = 0; k < TOPO_KINDS; k++) if (strcmp(name, topo_kind_name(k)) == 0) return k;
    return -1;
}

/* ---- the room of a topology */

typedef struct Block { struct Block *next; uint64_t bytes[]; } Block;

void *topo_room(Topology *t, size_t n) {
    Block *b = n < SIZE_MAX - sizeof *b ? calloc(1, sizeof *b + n) : NULL;
    if (!b) { fprintf(stderr, "runevm: out of memory\n"); exit(2); }
    b->next = t->blocks;
    t->blocks = b;
    return b->bytes;
}
/* a table of n entries with room for one more: the old one is left to topo_free */
static void *more_room(Topology *t, void *table, int n, int *cap, size_t size) {
    if (n < *cap) return table;
    int wider = *cap ? *cap * 2 : 8;
    void *room = topo_room(t, (size_t)wider * size);
    if (n) memcpy(room, table, (size_t)n * size);
    *cap = wider;
    return room;
}
void topo_free(Topology *t) {
    for (Block *b = t->blocks, *next; b; b = next) { next = b->next; free(b); }
    memset(t, 0, sizeof *t);
}
void topo_init(Topology *t, int highest) {
    memset(t, 0, sizeof *t);
    t->highest = highest < 0 ? 0 : highest;
    t->words = (size_t)t->highest / 64 + 1;
    t->quota = -1;
    t->online = topo_set(t);
    t->possible = topo_set(t);
    t->usable = topo_set(t);
    t->capacity = topo_room(t, ((size_t)t->highest + 1) * sizeof(int));
}

/* ---- sets */

static int bits_in(uint64_t w) { int n = 0; for (; w; w &= w - 1) n++; return n; }

TopoSet topo_set(Topology *t) { return topo_room(t, t->words * sizeof(uint64_t)); }
void topo_set_add(const Topology *t, TopoSet s, int64_t member) {
    if (member >= 0 && member <= t->highest) s[member >> 6] |= (uint64_t)1 << (member & 63);
}
int topo_set_has(const Topology *t, const uint64_t *s, int member) {
    return member >= 0 && member <= t->highest && (s[member >> 6] >> (member & 63) & 1);
}
int topo_set_count(const Topology *t, const uint64_t *s) {
    int n = 0;
    for (size_t i = 0; i < t->words; i++) n += bits_in(s[i]);
    return n;
}
int topo_set_next(const Topology *t, const uint64_t *s, int from) {
    for (int i = from; i <= t->highest; i++) {
        uint64_t w = s[i >> 6] >> (i & 63);
        if (w) { while (!(w & 1)) { w >>= 1; i++; } return i; }
        i |= 63;
    }
    return -1;
}
int topo_set_equal(const Topology *t, const uint64_t *a, const uint64_t *b) {
    return memcmp(a, b, t->words * sizeof *a) == 0;
}
int topo_set_inside(const Topology *t, const uint64_t *a, const uint64_t *b) {
    for (size_t i = 0; i < t->words; i++) if (a[i] & ~b[i]) return 0;
    return 1;
}
int topo_set_meets(const Topology *t, const uint64_t *a, const uint64_t *b) {
    for (size_t i = 0; i < t->words; i++) if (a[i] & b[i]) return 1;
    return 0;
}
void topo_set_empty(const Topology *t, TopoSet s) { memset(s, 0, t->words * sizeof *s); }
void topo_set_keep(const Topology *t, TopoSet a, const uint64_t *b) {
    for (size_t i = 0; i < t->words; i++) a[i] &= b[i];
}
void topo_set_join(const Topology *t, TopoSet a, const uint64_t *b) {
    for (size_t i = 0; i < t->words; i++) a[i] |= b[i];
}

/* ---- what a reader adds */

static TopoFamily *new_family(Topology *t, int kind, int distance) {
    /* (a machine has a family of each kind and a few of node groups) */
    TopoFamily *room = topo_room(t, ((size_t)t->nfamilies + 1) * sizeof *room);
    if (t->nfamilies) memcpy(room, t->families, (size_t)t->nfamilies * sizeof *room);
    t->families = room;
    TopoFamily *f = &room[t->nfamilies++];
    memset(f, 0, sizeof *f);
    f->kind = kind;
    f->distance = distance;
    f->of = topo_room(t, ((size_t)t->highest + 1) * sizeof *f->of);
    return f;
}
const TopoFamily *topo_family(const Topology *t, int kind) {
    for (int i = 0; i < t->nfamilies; i++) if (t->families[i].kind == kind) return &t->families[i];
    return NULL;
}
/* set is not empty */
static TopoGroup *add_group(Topology *t, TopoFamily *f, const uint64_t *set) {
    int first = topo_set_next(t, set, 0);
    if (f->of[first] && topo_set_equal(t, f->groups[f->of[first] - 1].set, set)) return &f->groups[f->of[first] - 1];
    /* a thread is in several groups only where two overlap */
    for (int i = 0; f->overlap && i < f->n; i++) if (topo_set_equal(t, f->groups[i].set, set)) return &f->groups[i];
    f->groups = more_room(t, f->groups, f->n, &f->cap, sizeof *f->groups);
    TopoGroup *g = &f->groups[f->n++];
    memset(g, 0, sizeof *g);
    g->set = topo_set(t);
    memcpy(g->set, set, t->words * sizeof *set);
    for (int i = first; i >= 0; i = topo_set_next(t, set, i + 1)) {
        if (f->of[i]) { f->overlap = 1; t->odd |= TOPO_ODD_DATA; }
        else f->of[i] = f->n;
    }
    return g;
}
TopoGroup *topo_group(Topology *t, int kind, const uint64_t *set) {
    if (topo_set_next(t, set, 0) < 0) return NULL;
    TopoFamily *f = (TopoFamily *)topo_family(t, kind);
    return add_group(t, f ? f : new_family(t, kind, 0), set);
}
TopoNode *topo_node(Topology *t, int os) {
    int at = 0;
    for (; at < t->nnodes && t->nodes[at].os <= os; at++) if (t->nodes[at].os == os) return &t->nodes[at];
    TopoNode *room = topo_room(t, ((size_t)t->nnodes + 1) * sizeof *room);
    if (t->nnodes) {
        memcpy(room, t->nodes, (size_t)at * sizeof *room);
        memcpy(room + at + 1, t->nodes + at, (size_t)(t->nnodes - at) * sizeof *room);
    }
    t->nodes = room;
    t->nnodes++;
    room[at].os = os;
    room[at].bytes = -1;
    room[at].near = -1;
    room[at].threads = topo_set(t);
    return &room[at];
}

/* ---- groups of memory nodes */

/* how far apart two nodes are: the longer way, where the two differ */
static int apart(const Topology *t, int a, int b) {
    int x = t->distance[a * t->nnodes + b], y = t->distance[b * t->nnodes + a];
    return x > y ? x : y;
}
/* The nodes with threads that steps of at most a distance join, for each
   distance of the firmware's table: a family where the groups are fewer than
   the nodes and more than one, as hwloc has them. Where the distances count
   links, such a group may be a chain of near nodes with far ends. */
static void group_nodes(Topology *t) {
    int *with = topo_room(t, (size_t)t->nnodes * sizeof *with), n = 0;
    for (int i = 0; i < t->nnodes; i++) if (topo_set_next(t, t->nodes[i].threads, 0) >= 0) with[n++] = i;
    if (!t->distance || n < 3) return;
    int *group = topo_room(t, (size_t)n * sizeof *group), groups = n;
    for (int i = 0; i < n; i++) group[i] = i;
    for (;;) {
        /* the next distance: the least that joins two groups */
        int d = INT32_MAX;
        for (int i = 0; i < n; i++) for (int j = 0; j < i; j++)
            if (group[i] != group[j] && apart(t, with[i], with[j]) < d) d = apart(t, with[i], with[j]);
        for (int i = 0; i < n; i++) for (int j = 0; j < i; j++) {
            if (group[i] == group[j] || apart(t, with[i], with[j]) > d) continue;
            for (int k = 0, gone = group[i]; k < n; k++) if (group[k] == gone) group[k] = group[j];
            groups--;
        }
        if (groups == 1) return;
        for (int i = 0; i < n; i++) for (int j = 0; j < i; j++)
            if (group[i] == group[j] && apart(t, with[i], with[j]) > d) t->odd |= TOPO_ODD_CHAIN;
        new_family(t, TOPO_NGROUP, d);
        int at = t->nfamilies - 1;
        for (int g = 0; g < n; g++) {
            TopoSet set = topo_set(t);
            for (int i = 0; i < n; i++) if (group[i] == g) topo_set_join(t, set, t->nodes[with[i]].threads);
            if (topo_set_next(t, set, 0) >= 0) add_group(t, &t->families[at], set);
        }
    }
}

/* The nearest node with threads to one of memory alone: of those the
   firmware names for it, or else of all, by the table of distances. */
static void place_nodes(Topology *t) {
    for (int i = 0; i < t->nnodes; i++) {
        TopoNode *m = &t->nodes[i];
        if (topo_set_next(t, m->threads, 0) >= 0) continue;
        for (int named = m->initiators != NULL; named >= 0 && m->near < 0; named--)
            for (int j = 0; j < t->nnodes; j++) {
                if (topo_set_next(t, t->nodes[j].threads, 0) < 0) continue;
                if (named ? !topo_set_has(t, m->initiators, t->nodes[j].os) : !t->distance) continue;
                if (m->near < 0 || (t->distance && t->distance[i * t->nnodes + j] < t->distance[i * t->nnodes + m->near]))
                    m->near = j;
            }
    }
}

/* ---- the tree */

typedef struct Candidate { const uint64_t *set; size_t words; uint32_t kinds; int count, first; } Candidate;

/* larger sets first, so that a set comes after every one it lies in; then by
   the first thread, then any order in which equal ones meet */
static int by_size(const void *x, const void *y) {
    const Candidate *a = x, *b = y;
    if (a->count != b->count) return a->count > b->count ? -1 : 1;
    if (a->first != b->first) return a->first < b->first ? -1 : 1;
    return memcmp(a->set, b->set, a->words * sizeof *a->set);
}

static void build_tree(Topology *t) {
    int most = 0, n = 0;
    for (int i = 0; i < t->nfamilies; i++) most += t->families[i].n;
    Candidate *c = topo_room(t, (size_t)most * sizeof *c);
    for (int i = 0; i < t->nfamilies; i++) for (int j = 0; j < t->families[i].n; j++) {
        const uint64_t *set = t->families[i].groups[j].set;
        c[n++] = (Candidate){ set, t->words, (uint32_t)1 << t->families[i].kind, topo_set_count(t, set), topo_set_next(t, set, 0) };
    }
    qsort(c, (size_t)n, sizeof *c, by_size);
    t->tree = topo_room(t, (size_t)most * sizeof *t->tree);
    int *deepest = topo_room(t, ((size_t)t->highest + 1) * sizeof *deepest);    /* the last set with a thread */
    for (int i = 0, j; i < n; i = j) {
        for (j = i + 1; j < n && by_size(&c[i], &c[j]) == 0; j++) c[i].kinds |= c[j].kinds;
        /* it lies in the last set with its first thread, unless one that is
           no smaller has only some of its threads */
        int parent = deepest[c[i].first], crossed = 0;
        for (int m = c[i].first; m >= 0 && !crossed; m = topo_set_next(t, c[i].set, m + 1)) crossed = deepest[m] != parent;
        if (crossed) { t->odd |= TOPO_ODD_CROSS; continue; }
        TopoBranch *b = &t->tree[t->nbranches];
        b->set = topo_set(t);
        memcpy(b->set, c[i].set, t->words * sizeof *b->set);
        b->kinds = c[i].kinds;
        b->count = c[i].count;
        b->first = c[i].first;      /* the system's number, until the order is known */
        b->parent = t->nbranches ? parent : -1;
        b->child = b->next = -1;
        b->depth = t->nbranches ? t->tree[parent].depth + 1 : 0;
        for (int m = c[i].first; m >= 0; m = topo_set_next(t, c[i].set, m + 1)) deepest[m] = t->nbranches;
        t->nbranches++;
    }
    /* a set's children by their first threads: from the last thread down,
       those that begin with it are put in front of their parents' */
    for (int m = t->highest; m >= 0; m--) {
        if (!topo_set_has(t, t->online, m)) continue;
        for (int b = deepest[m]; t->tree[b].parent >= 0 && t->tree[b].first == m; b = t->tree[b].parent) {
            TopoBranch *up = &t->tree[t->tree[b].parent];
            t->tree[b].next = up->child;
            up->child = b;
        }
    }
    /* the order: every hardware thread is a set, so the leaves are those */
    t->threads = topo_room(t, (size_t)t->tree[0].count * sizeof *t->threads);
    for (int at = 0, up = 0; at >= 0; ) {
        TopoBranch *b = &t->tree[at];
        if (!up) {
            if (b->child < 0) t->threads[t->nthreads].os = b->first;
            b->first = t->nthreads;
            if (b->child < 0) t->nthreads++;
        }
        if (!up && b->child >= 0) at = b->child;
        else if (b->next >= 0) at = b->next, up = 0;
        else at = b->parent, up = 1;
    }
}

/* ---- the levels */

/* Whether a family is a level above the last: every group of the last lies
   in one of its groups, or in none of them, and each of its groups is a
   range of the tree's order. Then it is added, or its name is where its
   groups are the last level's; a group is made up, from one of the last
   level, where the family has none. */
static void add_level(Topology *t, const TopoFamily *f) {
    const TopoLevel *last = &t->levels[t->nlevels - 1];
    char *seen = topo_room(t, (size_t)f->n + 1);
    int *start = topo_room(t, ((size_t)last->groups + 1) * sizeof *start), groups = 0, filled = 0, before = 0;
    for (int g = 0; g < last->groups; g++) {
        int from = last->start[g], in = f->of[t->threads[from].os];
        for (int i = from + 1; i < last->start[g + 1]; i++) {
            int other = f->of[t->threads[i].os];
            if (other == in) continue;
            /* finer than the last level here, or across it? */
            const uint64_t *set = f->groups[(in ? in : other) - 1].set;
            int inside = 0;
            for (int k = from; k < last->start[g + 1]; k++) inside += topo_set_has(t, set, t->threads[k].os);
            t->odd |= inside == topo_set_count(t, set) ? TOPO_ODD_MIXED : TOPO_ODD_CROSS;
            return;
        }
        if (in && in == before) continue;
        if (seen[in] && in) { t->odd |= TOPO_ODD_CROSS; return; }
        seen[in] = 1;
        filled += !in;
        start[groups++] = from;
        before = in;
    }
    start[groups] = t->nthreads;
    if (filled) t->odd |= TOPO_ODD_HOLE;
    TopoLevel *l = &t->levels[t->nlevels - (groups == last->groups)];
    if (groups != last->groups) {
        t->nlevels++;
        l->groups = groups;
        l->start = start;
    }
    l->kinds |= (uint32_t)1 << f->kind;
    l->filled += filled;
}

static void build_levels(Topology *t) {
    const TopoFamily **by = topo_room(t, (size_t)t->nfamilies * sizeof *by);
    int64_t *cover = topo_room(t, (size_t)t->nfamilies * sizeof *cover);
    int n = 0;
    for (int i = 0; i < t->nfamilies; i++) {
        const TopoFamily *f = &t->families[i];
        if (f->kind == TOPO_THREAD || f->overlap) continue;
        int64_t c = 0;
        for (int g = 0; g < f->n; g++) c += topo_set_count(t, f->groups[g].set);
        /* finest first: by the mean size of a group, then by the kind */
        int at = n++;
        for (; at > 0; at--) {
            int64_t x = c * by[at - 1]->n, y = cover[at - 1] * f->n;
            if (x > y || (x == y && f->kind >= by[at - 1]->kind)) break;
            by[at] = by[at - 1];
            cover[at] = cover[at - 1];
        }
        by[at] = f;
        cover[at] = c;
    }
    t->levels = topo_room(t, ((size_t)n + 1) * sizeof *t->levels);
    TopoLevel *l = &t->levels[t->nlevels++];
    l->kinds = (uint32_t)1 << TOPO_THREAD;
    l->groups = t->nthreads;
    l->start = topo_room(t, ((size_t)t->nthreads + 1) * sizeof *l->start);
    for (int i = 0; i <= t->nthreads; i++) l->start[i] = i;
    for (int i = 0; i < n; i++) add_level(t, by[i]);
}

/* ---- the hardware threads */

/* what makes two cores alike: their strength, their threads, and the size
   and the sharing of their first two caches */
typedef struct Shape { int64_t capacity, threads, size1, sharing1, size2, sharing2; } Shape;

static void describe_threads(Topology *t) {
    const TopoFamily *core = topo_family(t, TOPO_CORE), *first = topo_family(t, TOPO_L1D), *second = topo_family(t, TOPO_L2);
    Shape *classes = topo_room(t, (size_t)t->nthreads * sizeof *classes);
    int *node = topo_room(t, ((size_t)t->highest + 1) * sizeof *node), nclasses = 0;     /* from 1 */
    for (int n = t->nnodes - 1; n >= 0; n--)
        for (int i = topo_set_next(t, t->nodes[n].threads, 0); i >= 0; i = topo_set_next(t, t->nodes[n].threads, i + 1)) node[i] = n + 1;
    for (int i = 0; i < t->nthreads; i++) {
        TopoThread *h = &t->threads[i];
        h->capacity = t->capacity[h->os];
        h->node = node[h->os] - 1;
        Shape s = { h->capacity, 0, 0, 0, 0, 0 };
        if (core && core->of[h->os]) s.threads = topo_set_count(t, core->groups[core->of[h->os] - 1].set);
        if (first && first->of[h->os]) {
            const TopoGroup *g = &first->groups[first->of[h->os] - 1];
            s.size1 = g->bytes, s.sharing1 = topo_set_count(t, g->set);
        }
        if (second && second->of[h->os]) {
            const TopoGroup *g = &second->groups[second->of[h->os] - 1];
            s.size2 = g->bytes, s.sharing2 = topo_set_count(t, g->set);
        }
        while (h->class_ < nclasses && memcmp(&classes[h->class_], &s, sizeof s) != 0) h->class_++;
        if (h->class_ == nclasses) classes[nclasses++] = s;
    }
}

void topo_build(Topology *t) {
    for (int i = 0; i < t->nnodes; i++) {
        topo_set_keep(t, t->nodes[i].threads, t->online);
        const TopoFamily *f = topo_family(t, TOPO_NODE);
        int before = f ? f->n : 0;
        if (topo_group(t, TOPO_NODE, t->nodes[i].threads) && topo_family(t, TOPO_NODE)->n == before) t->odd |= TOPO_ODD_TWIN;
    }
    group_nodes(t);
    place_nodes(t);
    TopoSet one = topo_set(t);
    topo_group(t, TOPO_MACHINE, t->online);
    for (int i = topo_set_next(t, t->online, 0); i >= 0; i = topo_set_next(t, t->online, i + 1)) {
        topo_set_add(t, one, i);
        topo_group(t, TOPO_THREAD, one);
        topo_set_empty(t, one);
    }
    build_tree(t);
    build_levels(t);
    describe_threads(t);
}

void topo_plain(Topology *t, int threads, int what) {
    topo_init(t, threads < 1 ? 0 : threads - 1);
    TopoSet one = topo_set(t);
    for (int i = 0; i <= t->highest; i++) {
        topo_set_add(t, t->online, i);
        topo_set_add(t, one, i);
        if (what != TOPO_USABLE) topo_group(t, TOPO_CORE, one);
        topo_set_empty(t, one);
    }
    topo_set_join(t, t->usable, t->online);
    topo_set_join(t, t->possible, t->online);
    if (what != TOPO_ALL) return;
    topo_set_join(t, topo_node(t, 0)->threads, t->online);
    topo_build(t);
}

int topo_processors(const Topology *t, int cores) {
    int n = 0;
    if (cores) {
        const TopoFamily *f = topo_family(t, TOPO_CORE);
        for (int g = 0; f && g < f->n; g++) n += topo_set_meets(t, f->groups[g].set, t->usable);
    }
    if (n == 0) n = topo_set_count(t, t->usable);
    if (t->quota >= 0 && t->period > 0) {
        int64_t most = t->quota / t->period + (t->quota % t->period != 0);
        if (most < n) n = (int)most;
    }
    return n < 1 ? 1 : n;
}
int topo_processors_now(int cores) {
    Topology t;
    topo_read(&t, cores ? TOPO_CORES : TOPO_USABLE);
    int n = topo_processors(&t, cores);
    topo_free(&t);
    return n;
}
int topo_spread(Topology *t, int kind, int n, TopoSet *sets) {
    const TopoFamily *f = topo_family(t, kind), *cores = topo_family(t, TOPO_CORE);
    size_t ncores = cores ? (size_t)cores->n : 0;
    int *order = topo_room(t, (size_t)t->nthreads * sizeof *order), found = 0;
    int *had = topo_room(t, (ncores + 1) * sizeof *had);
    if (!f) return -1;
    /* round after round, one of each core's; a thread that is in no core comes with the first */
    for (int round = 0; round < t->nthreads; round++) {
        memset(had, 0, (ncores + 1) * sizeof *had);
        for (int i = 0; i < t->nthreads; i++) {
            int os = t->threads[i].os, core = cores ? cores->of[os] : 0;
            if (!topo_set_has(t, t->usable, os)) continue;
            if (core ? had[core]++ == round : round == 0) order[found++] = os;
        }
    }
    for (int i = 0; i < n; i++) {
        int of = found ? f->of[order[i % found]] : 0;
        if (!of) return -1;
        sets[i] = topo_set(t);
        topo_set_join(t, sets[i], f->groups[of - 1].set);
        topo_set_keep(t, sets[i], t->usable);
    }
    return 0;
}
