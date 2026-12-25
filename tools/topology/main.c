/* rune-topology: the machine as the runtime knows it (runtime/topology.h;
   docs/runtime.md, The machine), printed: this one, a Linux system copied
   beneath a directory, or a recording of one (recording.c). */
#include "recording.h"
#include "sys/sys.h"

#include <stdlib.h>
#include <string.h>

static void put_set(const Topology *t, const uint64_t *set) {
    const char *between = "";
    if (topo_set_next(t, set, 0) < 0) printf("-");
    for (int from = topo_set_next(t, set, 0), to; from >= 0; from = topo_set_next(t, set, to + 1)) {
        for (to = from; topo_set_has(t, set, to + 1); ) to++;
        printf(from == to ? "%s%d" : "%s%d-%d", between, from, to);
        between = ",";
    }
}
static void put_kinds(uint32_t kinds) {
    const char *between = "";
    for (int k = 0; k < TOPO_KINDS; k++) if (kinds >> k & 1) { printf("%s%s", between, topo_kind_name(k)); between = "+"; }
}
static void put_levels(const Topology *t) {
    printf("levels    ");
    for (int i = 0; i < t->nlevels; i++) { putchar(' '); put_kinds(t->levels[i].kinds); printf("=%d", t->levels[i].groups); }
    putchar('\n');
}
static void put_odd(const Topology *t) {
    static const struct { unsigned bit; const char *says; } odd[] = {
        { TOPO_ODD_DATA, "data: the system contradicts itself" },
        { TOPO_ODD_CROSS, "cross: two sets share threads and neither is inside the other" },
        { TOPO_ODD_MIXED, "mixed: a kind is inside another here and around it there" },
        { TOPO_ODD_HOLE, "hole: a kind that some threads are in no group of" },
        { TOPO_ODD_TWIN, "twin: two memory nodes have the same threads" },
        { TOPO_ODD_CHAIN, "chain: nodes are grouped by steps between them and are farther apart" }
    };
    for (size_t i = 0; i < sizeof odd / sizeof *odd; i++) if (t->odd & odd[i].bit) printf("odd        %s\n", odd[i].says);
}
static void put_use(const Topology *t) {
    printf("threads    %d: ", topo_set_count(t, t->online));
    put_set(t, t->online);
    if (!topo_set_equal(t, t->online, t->possible)) { printf(" of "); put_set(t, t->possible); }
    printf("\nusable     %d: ", topo_set_count(t, t->usable));
    put_set(t, t->usable);
    printf("\nquota      ");
    if (t->quota < 0) printf("none\n");
    else printf("%lld/%lld\n", (long long)t->quota, (long long)t->period);
    printf("processors %d, by cores %d\n", topo_processors(t, 0), topo_processors(t, 1));
}
static void put_distances(const Topology *t) {
    for (int i = 0; t->distance && i < t->nnodes; i++) {
        printf("distance   %d:", t->nodes[i].os);
        for (int j = 0; j < t->nnodes; j++) printf(" %d", t->distance[i * t->nnodes + j]);
        putchar('\n');
    }
}

/* the caches of a kind: a line for those of one size, of one line and shared by as many */
static void put_caches(const Topology *t, const TopoFamily *f) {
    char *done = calloc((size_t)f->n + 1, 1);
    if (!done) exit(2);
    for (int i = 0; i < f->n; i++) {
        const TopoGroup *g = &f->groups[i];
        int alike = 0, sharing = topo_set_count(t, g->set);
        for (int j = i; j < f->n && !done[i]; j++) {
            const TopoGroup *o = &f->groups[j];
            if (o->bytes != g->bytes || o->line != g->line || topo_set_count(t, o->set) != sharing) continue;
            alike++;
            if (j > i) done[j] = 1;
        }
        if (alike) printf("cache      %s: %d of %lld KB, line %d, for %d\n", topo_kind_name(f->kind), alike, (long long)(g->bytes >> 10), g->line, sharing);
    }
    free(done);
}

static void print(const Topology *t) {
    put_use(t);
    put_levels(t);
    put_odd(t);
    static const int caches[] = { TOPO_L1D, TOPO_L1I, TOPO_L2, TOPO_L2I, TOPO_L3, TOPO_L4 };
    for (size_t i = 0; i < sizeof caches / sizeof *caches; i++) if (topo_family(t, caches[i])) put_caches(t, topo_family(t, caches[i]));
    for (int i = 0; i < t->nnodes; i++) {
        const TopoNode *n = &t->nodes[i];
        printf("node       %d: ", n->os);
        put_set(t, n->threads);
        if (n->bytes >= 0) printf(", %lld MB", (long long)(n->bytes >> 20));
        if (n->near >= 0) printf(", nearest %d", t->nodes[n->near].os);
        putchar('\n');
    }
    put_distances(t);
    printf("asked      %ld files\n", t->opened);
    /* the tree in its order; a hardware thread that is nothing else has no line */
    for (int at = 0, up = 0; at >= 0; ) {
        const TopoBranch *b = &t->tree[at];
        if (!up && b->kinds != 1u << TOPO_THREAD) {
            printf("%*s", 2 * b->depth, "");
            put_kinds(b->kinds);
            putchar(' ');
            put_set(t, b->set);
            putchar('\n');
        }
        if (!up && b->child >= 0) at = b->child;
        else if (b->next >= 0) at = b->next, up = 0;
        else at = b->parent, up = 1;
    }
}

/* The same for a program to read: a line for each kind with its sets, for
   each node, and the hardware threads in the order of the tree. */
static void print_sets(const Topology *t) {
    put_use(t);
    put_levels(t);
    put_odd(t);
    for (int k = 0; k < TOPO_KINDS; k++) for (int i = 0; i < t->nfamilies; i++) {
        const TopoFamily *f = &t->families[i];
        if (f->kind != k || k == TOPO_THREAD || k == TOPO_NODE || k == TOPO_MACHINE) continue;
        printf("%-10s", topo_kind_name(k));
        if (k == TOPO_NGROUP) printf(" (%d)", f->distance);
        for (int g = 0; g < f->n; g++) {
            putchar(' ');
            put_set(t, f->groups[g].set);
            if (f->groups[g].bytes || f->groups[g].line) printf("=%lld/%d", (long long)f->groups[g].bytes, f->groups[g].line);
        }
        putchar('\n');
    }
    for (int i = 0; i < t->nnodes; i++) {
        const TopoNode *n = &t->nodes[i];
        printf("node       %d: ", n->os);
        put_set(t, n->threads);
        printf(" %lld", (long long)n->bytes);
        if (n->near >= 0) printf(" near %d", t->nodes[n->near].os);
        putchar('\n');
    }
    put_distances(t);
    printf("order     ");
    for (int i = 0; i < t->nthreads; i++) printf(" %d", t->threads[i].os);
    printf("\nclass     ");
    for (int i = 0; i < t->nthreads; i++) printf(" %d", t->threads[i].class_);
    putchar('\n');
}

static char *beneath(TopoFiles *files, const char *path) { return sys_topology_file(files->root, path); }

static int usage(void) {
    fprintf(stderr,
        "usage: rune-topology [--sets | --record] [--root DIR | --from FILE]\n"
        "prints the machine it runs on, the Linux system whose files are copied\n"
        "beneath DIR, or the one recorded in FILE\n"
        "  --sets    for a program: a line for each kind of set\n"
        "  --record  what was read of it, for --from\n");
    return 2;
}

int main(int argc, char **argv) {
    const char *root = NULL, *from = NULL;
    int sets = 0, recording = 0;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--sets") == 0) sets = 1;
        else if (strcmp(argv[i], "--record") == 0) recording = 1;
        else if (strcmp(argv[i], "--root") == 0 && i + 1 < argc && argv[i + 1][0]) root = argv[++i];
        else if (strcmp(argv[i], "--from") == 0 && i + 1 < argc) from = argv[++i];
        else return usage();
    }
    if ((root && from) || (sets && recording)) return usage();

    Topology t;
    Recording recorded, made;
    TopoFiles system = { beneath, root ? root : "" }, *files = &system;
    if (from) {
        FILE *f = fopen(from, "rb");
        if (!f) { perror(from); return 1; }
        int line = recording_load(&recorded, f);
        fclose(f);
        if (line) { fprintf(stderr, "rune-topology: %s:%d: not a line of a recording\n", from, line); return 1; }
        files = &recorded.files;
    }
    if (recording) {
        recording_of(&made, files);
        files = &made.files;
    }
    if (!from && !root && !recording) topo_read(&t, TOPO_ALL);
    else if (topo_read_linux(&t, files, TOPO_ALL) != 0) {
        fprintf(stderr, "rune-topology: %s: no hardware thread of a Linux system\n", from ? from : root ? root : "this machine");
        return 1;
    }
    if (recording) recording_write(&made, stdout);
    else if (sets) print_sets(&t);
    else print(&t);
    topo_free(&t);
    return fflush(stdout) == 0 ? 0 : 1;
}
