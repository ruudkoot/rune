/* What a Linux system says of its machine and of what a process may use of
   it, from the files of sysfs, procfs and the control groups (topology.h,
   topo_read_linux). The files come through a TopoFiles, so this is portable
   C: a recorded machine is read on any system, and the live one through
   sys_topology_file.

   Nothing is bounded but by HIGHEST: the sets are as wide as the greatest
   number the system names, and a path is as long as it is.

   A native executable binds every function of the C library it names when it
   starts, at some 2,400 instructions each, whether the machine is asked of
   or not. So what the VM does not name elsewhere (strstr, strrchr, vsnprintf)
   is not named here. */
#include "topology.h"
#include "sys/sys.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define CPU "sys/devices/system/cpu"
#define NODE "sys/devices/system/node"

/* a number past this is no hardware thread's or node's: Linux's own limit is
   8192, and a set is made for every number up to the greatest */
#define HIGHEST ((1 << 20) - 1)

typedef struct Reader {
    Topology *t;
    TopoFiles *files;
    long opened;
    int64_t quota, period;      /* the tightest so far; quota -1: none */
    char *mounts;               /* the mount table once it was asked for */
    char *path;                 /* that of the file asked for last, */
    size_t room;                /* in so many bytes */
} Reader;

static void *no_memory(void) { fprintf(stderr, "runevm: out of memory\n"); exit(2); }

static char *copy_of(const char *s) {
    char *copy = malloc(strlen(s) + 1);
    if (!copy) return no_memory();
    return strcpy(copy, s);
}

/* A file's text, malloc'd, without the end of its last line; NULL. The path
   is a format and its arguments, which are worked out twice. */
#define ask(r, ...) \
    (path_room(r, snprintf(NULL, 0, __VA_ARGS__)), snprintf((r)->path, (r)->room, __VA_ARGS__), ask_path(r))
static void path_room(Reader *r, int length) {
    if ((size_t)length < r->room) return;
    free(r->path);
    r->room = (size_t)length + 256;
    if (!(r->path = malloc(r->room))) no_memory();
}
static char *ask_path(Reader *r) {
    char *s = r->files->read(r->files, r->path);
    r->opened++;
    if (s) for (size_t n = strlen(s); n > 0 && (s[n - 1] == '\n' || s[n - 1] == ' '); ) s[--n] = 0;
    return s;
}

/* ---- the forms of the texts */

static int is_digit(char c) { return c >= '0' && c <= '9'; }

/* the number at *p, which moves past it, or -1; one too great for an int64_t
   is the greatest */
static int64_t number_at(const char **p) {
    int64_t n = 0;
    if (!is_digit(**p)) return -1;
    for (; is_digit(**p); (*p)++) n = n > (INT64_MAX - 9) / 10 ? INT64_MAX : n * 10 + (**p - '0');
    return n;
}
/* the number a text begins with, and other where it begins with none or is
   not there; the text is freed */
static int64_t number_of(char *s, int64_t other) {
    const char *p = s;
    int64_t n = s ? number_at(&p) : -1;
    free(s);
    return n < 0 ? other : n;
}

/* the next range of a list, 0-3,8: 1, or 0 at its end */
static int next_range(const char **p, int64_t *from, int64_t *to) {
    while (**p && !is_digit(**p)) (*p)++;
    if (!**p) return 0;
    *from = *to = number_at(p);
    if (**p == '-') { (*p)++; *to = number_at(p); }
    return 1;
}
static void widen(int *highest, const char *list) {
    int64_t from, to;
    for (const char *p = list ? list : ""; next_range(&p, &from, &to); ) {
        if (to > *highest) *highest = to > HIGHEST ? HIGHEST : (int)to;
    }
}
/* the set of a list, which is freed; NULL for a list that is not there */
static TopoSet set_of_list(Reader *r, char *list) {
    if (!list) return NULL;
    TopoSet s = topo_set(r->t);
    int64_t from, to;
    for (const char *p = list; next_range(&p, &from, &to); )
        for (int64_t i = from; i <= to && i <= r->t->highest; i++) topo_set_add(r->t, s, i);
    free(list);
    return s;
}
/* and of a mask: words of 32 bits in hexadecimal, the last the lowest,
   00000001,ffffffff, or one long number */
static TopoSet set_of_mask(Reader *r, char *mask) {
    if (!mask) return NULL;
    TopoSet s = topo_set(r->t);
    int64_t bit = 0;
    for (size_t i = strlen(mask); i-- > 0; ) {
        char c = mask[i];
        if (c == ',') { bit = (bit + 31) / 32 * 32; continue; }
        int digit = is_digit(c) ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : 0;
        for (int k = 0; k < 4; k++) if (digit >> k & 1) topo_set_add(r->t, s, bit + k);
        bit += 4;
    }
    free(mask);
    return s;
}

/* a cache's size, 32K */
static int64_t bytes_of(char *s) {
    const char *p = s;
    int64_t n = s ? number_at(&p) : -1;
    int shift = n < 0 ? 0 : *p == 'K' || *p == 'k' ? 10 : *p == 'M' ? 20 : *p == 'G' ? 30 : 0;
    free(s);
    return n < 0 || n > INT64_MAX >> shift ? 0 : n << shift;
}
/* the memory in the text of a meminfo; -1 */
static int64_t memory_of(char *s) {
    static const char name[] = "MemTotal:";
    int64_t n = -1;
    for (const char *p = s ? s : ""; *p && n < 0; p++) {
        if (strncmp(p, name, sizeof name - 1) != 0) continue;
        for (p += sizeof name - 1; *p == ' ' || *p == '\t'; ) p++;
        n = number_at(&p);
        break;
    }
    free(s);
    return n < 0 || n > INT64_MAX >> 10 ? -1 : n << 10;
}

/* ---- what the process may use: its control groups */

/* the part of a line up to a character, or to its end; *next is what comes after */
static char *part(char *s, char end, char **next) {
    char *p = strchr(s, end);
    if (p) *p++ = 0;
    *next = p ? p : s + strlen(s);
    return s;
}
static int among(const char *list, const char *name) {
    size_t n = strlen(name);
    for (const char *p = list; p; p = strchr(p, ',') ? strchr(p, ',') + 1 : NULL)
        if (strncmp(p, name, n) == 0 && (p[n] == ',' || !p[n])) return 1;
    return 0;
}

/* The process's group in the hierarchy that has a controller, or with "" in
   that of version 2, from /proc/self/cgroup: malloc'd, or NULL. A group
   outside what the process sees of the hierarchy begins with .., and is
   nowhere beneath the mount but at its root. */
static char *group_of(const char *groups, const char *controller) {
    char *copy = copy_of(groups), *found = NULL;
    for (char *line = copy, *next; *line && !found; line = next) {
        char *rest, *list, *path;
        part(line, '\n', &next);
        part(line, ':', &rest);
        list = part(rest, ':', &path);
        if (*controller ? among(list, controller) : !*list && *path) found = path;
    }
    int outside = found && strncmp(found, "/..", 3) == 0 && (found[3] == '/' || !found[3]);
    char *group = found ? copy_of(outside ? "/" : found) : NULL;
    free(copy);
    return group;
}

/* Where a hierarchy is mounted, from the mount table, when it is not where
   it is on every system: the mount of a type with the controller among its
   options, malloc'd without the slash in front; NULL. */
static char *mount_of(Reader *r, const char *type, const char *controller) {
    if (!r->mounts) r->mounts = ask(r, "proc/self/mounts");
    if (!r->mounts) r->mounts = ask(r, "proc/mounts");
    if (!r->mounts) r->mounts = copy_of("");
    char *table = copy_of(r->mounts), *found = NULL;
    for (char *line = table, *next; *line && !found; line = next) {
        char *rest, *of, *options;
        part(line, '\n', &next);
        part(line, ' ', &rest);
        char *at = part(rest, ' ', &rest);
        of = part(rest, ' ', &rest);
        options = part(rest, ' ', &rest);
        if (strcmp(of, type) == 0 && (!*controller || among(options, controller))) found = at;
    }
    if (found) {
        /* a space and the like is written \040 there */
        char *to = table;
        for (const char *p = found + (*found == '/'); *p; ) {
            if (p[0] == '\\' && is_digit(p[1]) && is_digit(p[2]) && is_digit(p[3])) {
                *to++ = (char)((p[1] - '0') * 64 + (p[2] - '0') * 8 + (p[3] - '0'));
                p += 4;
            } else *to++ = *p++;
        }
        *to = 0;
    } else { free(table); table = NULL; }
    return table;
}

/* up from a group to the group around it; 0 at the root */
static int go_up(char *group) {
    size_t n = strlen(group);
    while (n > 0 && group[n - 1] != '/') n--;
    if (n == 0) return 0;
    group[n - 1] = 0;
    return 1;
}

static void tighten(Reader *r, int64_t quota, int64_t period) {
    if (quota <= 0 || period <= 0) return;
    if (r->quota < 0 || (double)quota * (double)r->period < (double)r->quota * (double)period) {
        r->quota = quota;
        r->period = period;
    }
}

/* A container sees its own group as the root of a hierarchy, or by a path
   that is not there beneath its mount, whose root is its group then. So a
   file that is not in the group's directory is asked of those around it. */

/* the set of processors nearest to a group, as a list, malloc'd: a group
   whose hierarchy or whose parent does not give it one has the parent's */
static char *cpuset_of(Reader *r, const char *mount, const char *group, int v2) {
    static const char *const names[] = { "cpuset.cpus.effective", "cpuset.effective_cpus", "cpuset.cpus", "cpus" };
    char *at = copy_of(strcmp(group, "/") == 0 ? "" : group), *set = NULL;
    do {
        for (int i = !v2; !set && i < (v2 ? 1 : 4); i++) {
            set = ask(r, "%s%s/%s", mount, at, names[i]);
            if (set && !*set) { free(set); set = NULL; }
        }
    } while (!set && go_up(at));
    free(at);
    return set;
}

/* The tightest quota over a group and those around it; whether any of them
   has the file, be it to say that there is none. */
static int quota_of(Reader *r, const char *mount, const char *group, int v2) {
    char *at = copy_of(strcmp(group, "/") == 0 ? "" : group);
    int any = 0;
    do {
        char *max = ask(r, v2 ? "%s%s/cpu.max" : "%s%s/cpu.cfs_quota_us", mount, at);
        if (!max) continue;
        const char *p = max;
        int64_t quota = number_at(&p), period = -1;     /* -1: version 2 says max, version 1 says -1 */
        if (v2) { while (*p == ' ') p++; period = number_at(&p); }
        else if (quota >= 0) period = number_of(ask(r, "%s%s/cpu.cfs_period_us", mount, at), -1);
        tighten(r, quota, period);
        free(max);
        any = 1;
    } while (go_up(at));
    free(at);
    return any;
}

/* The control groups of the process: its quota goes into the topology, the
   set of processors is given back as a list, NULL where there is none. Each
   controller is in one hierarchy, version 1's where a line names it and
   otherwise version 2's; a system may have both. */
static char *read_groups(Reader *r) {
    char *groups = ask(r, "proc/self/cgroup"), *set = NULL, *mount;
    char *v2 = groups ? group_of(groups, "") : NULL;
    char *cpu = groups ? group_of(groups, "cpu") : NULL;
    char *cpuset = groups ? group_of(groups, "cpuset") : ask(r, "proc/self/cpuset");
    if (cpuset) {
        set = cpuset_of(r, "sys/fs/cgroup/cpuset", cpuset, 0);
        if (!set && ((mount = mount_of(r, "cgroup", "cpuset")) != NULL || (mount = mount_of(r, "cpuset", "")) != NULL)) {
            set = cpuset_of(r, mount, cpuset, 0);
            free(mount);
        }
    }
    if (cpu && !quota_of(r, "sys/fs/cgroup/cpu", cpu, 0) && (mount = mount_of(r, "cgroup", "cpu")) != NULL) {
        quota_of(r, mount, cpu, 0);
        free(mount);
    }
    if (!groups && !set) { v2 = cpuset; cpuset = NULL; }
    if (v2 && (!cpu || !cpuset)) {
        static const char *const usual[] = { "sys/fs/cgroup", "sys/fs/cgroup/unified" };
        mount = NULL;
        for (int i = 0; i < 2 && !mount; i++) {
            /* (every group of version 2 has this file) */
            char *there = ask(r, "%s/cgroup.controllers", usual[i]);
            if (there) mount = copy_of(usual[i]);
            free(there);
        }
        if (!mount) mount = mount_of(r, "cgroup2", "");
        if (!mount) mount = copy_of(usual[0]);
        if (!cpuset) set = cpuset_of(r, mount, v2, 1);
        if (!cpu) quota_of(r, mount, v2, 1);
        free(mount);
    }
    free(groups); free(v2); free(cpu); free(cpuset);
    return set;
}

/* ---- the machine: sets, caches and memory nodes */

/* The kinds that have a file of their own for every hardware thread. A name
   is a mask's, and with _list a list's; which of them this system has is
   found with the first thread and not asked again. */
typedef struct Source { int kind; const char *names[2]; int which; } Source;
enum { NOT_ASKED = -1, NOT_THERE = 4 };

static TopoSet siblings(Reader *r, Source *s, int cpu) {
    int from = s->which == NOT_ASKED ? 0 : s->which, to = s->which == NOT_ASKED ? NOT_THERE : s->which + 1;
    if (s->which == NOT_THERE) return NULL;
    for (int i = from; i < to && s->names[i / 2]; i++) {
        char *text = ask(r, CPU "/cpu%d/topology/%s%s", cpu, s->names[i / 2], i % 2 ? "_list" : "");
        TopoSet set = i % 2 ? set_of_list(r, text) : set_of_mask(r, text);
        if (!set) continue;
        s->which = i;
        topo_set_keep(r->t, set, r->t->online);
        return set;
    }
    if (s->which == NOT_ASKED) s->which = NOT_THERE;
    return NULL;
}

/* the group of a kind that a thread is in, by what the system says; it is in
   it whether the system says so or not */
static TopoGroup *add_to(Reader *r, int kind, TopoSet set, int cpu) {
    if (!topo_set_has(r->t, set, cpu)) { topo_set_add(r->t, set, cpu); r->t->odd |= TOPO_ODD_DATA; }
    return topo_group(r->t, kind, set);
}

static const Source the_core = { TOPO_CORE, { "core_cpus", "thread_siblings" }, NOT_ASKED };

/* a thread's core, of which there is one if the system says nothing of it: the thread */
static TopoSet read_core(Reader *r, Source *core, int cpu) {
    TopoSet set = siblings(r, core, cpu);
    if (!set) { set = topo_set(r->t); topo_set_add(r->t, set, cpu); }
    add_to(r, TOPO_CORE, set, cpu);
    return set;
}

static int cache_kind(int64_t level, const char *type) {
    int code = type && type[0] == 'I';
    switch (level) {
    case 1: return code ? TOPO_L1I : TOPO_L1D;
    case 2: return code ? TOPO_L2I : TOPO_L2;
    case 3: return code ? -1 : TOPO_L3;
    case 4: return TOPO_L4;
    default: return -1;
    }
}

/* whether a cache is known already: one of the same number with the same threads */
static int cache_known(const Topology *t, int index, const uint64_t *set, int cpu) {
    static const int kinds[] = { TOPO_L1D, TOPO_L1I, TOPO_L2, TOPO_L2I, TOPO_L3, TOPO_L4 };
    for (size_t k = 0; k < sizeof kinds / sizeof *kinds; k++) {
        const TopoFamily *f = topo_family(t, kinds[k]);
        const TopoGroup *g = f && f->of[cpu] ? &f->groups[f->of[cpu] - 1] : NULL;
        if (g && g->index == index && topo_set_equal(t, g->set, set)) return 1;
    }
    return 0;
}

/* The caches of a thread. What a cache is like is asked once for all that share it. */
static void read_caches(Reader *r, int cpu, const uint64_t *core) {
    Topology *t = r->t;
    char *list = ask(r, CPU "/cpu%d/cache/index*", cpu);
    int64_t from, to;
    for (const char *p = list ? list : ""; next_range(&p, &from, &to); ) for (int64_t at = from; at <= to; at++) {
        int i = (int)at;
        TopoSet set = set_of_mask(r, ask(r, CPU "/cpu%d/cache/index%d/shared_cpu_map", cpu, i));
        if (!set) set = set_of_list(r, ask(r, CPU "/cpu%d/cache/index%d/shared_cpu_list", cpu, i));
        if (!set) continue;
        topo_set_keep(t, set, t->online);
        if (topo_set_next(t, set, 0) < 0) {
            /* some kernels leave the map empty (those of Itanium did): then it is the core's */
            topo_set_join(t, set, core);
            t->odd |= TOPO_ODD_DATA;
        }
        if (cache_known(t, i, set, cpu)) continue;
        char *type = ask(r, CPU "/cpu%d/cache/index%d/type", cpu, i);
        int kind = cache_kind(number_of(ask(r, CPU "/cpu%d/cache/index%d/level", cpu, i), 0), type);
        free(type);
        if (kind < 0) continue;
        TopoGroup *g = add_to(r, kind, set, cpu);
        g->index = i;
        g->bytes = bytes_of(ask(r, CPU "/cpu%d/cache/index%d/size", cpu, i));
        g->line = (int)number_of(ask(r, CPU "/cpu%d/cache/index%d/coherency_line_size", cpu, i), 0);
    }
    free(list);
}

static void read_threads(Reader *r) {
    Topology *t = r->t;
    Source core = the_core, others[] = {
        { TOPO_PACKAGE, { "package_cpus", "core_siblings" }, NOT_ASKED }, { TOPO_DIE, { "die_cpus", NULL }, NOT_ASKED },
        { TOPO_CLUSTER, { "cluster_cpus", NULL }, NOT_ASKED }, { TOPO_BOOK, { "book_siblings", NULL }, NOT_ASKED },
        { TOPO_DRAWER, { "drawer_siblings", NULL }, NOT_ASKED }
    };
    int strengths = 1;
    for (int cpu = topo_set_next(t, t->online, 0); cpu >= 0; cpu = topo_set_next(t, t->online, cpu + 1)) {
        TopoSet threads = read_core(r, &core, cpu);
        for (size_t k = 0; k < sizeof others / sizeof *others; k++) {
            TopoSet set = siblings(r, &others[k], cpu);
            /* where a machine has no dies or clusters the kernel shows the thread alone */
            if (set && (k == 0 || k > 2 || topo_set_count(t, set) != 1)) add_to(r, others[k].kind, set, cpu);
        }
        read_caches(r, cpu, threads);
        if (strengths) {
            int64_t strength = number_of(ask(r, CPU "/cpu%d/cpu_capacity", cpu), 0);
            t->capacity[cpu] = strength > INT32_MAX ? INT32_MAX : (int)strength;
            strengths = strength > 0;
        }
    }
}

/* The table of distances: a row of each node, a number for each of them. It
   is not used where that is not what is there. */
static void read_distances(Reader *r) {
    Topology *t = r->t;
    int n = t->nnodes, whole = n > 0;
    int *table = topo_room(t, (size_t)n * (size_t)n * sizeof *table);
    for (int i = 0; i < n && whole; i++) {
        char *row = ask(r, NODE "/node%d/distance", t->nodes[i].os);
        int k = 0;
        for (const char *p = row ? row : ""; *p; ) {
            if (!is_digit(*p)) { p++; continue; }
            int64_t d = number_at(&p);
            if (k < n) table[i * n + k] = d > INT32_MAX ? INT32_MAX : (int)d;
            k++;
        }
        free(row);
        whole = k == n;
    }
    if (whole) t->distance = table;
}

/* list is that of the nodes there are */
static void read_nodes(Reader *r, const char *list) {
    Topology *t = r->t;
    int64_t from, to;
    for (const char *p = list; next_range(&p, &from, &to); ) for (int64_t at = from; at <= to && at <= t->highest; at++) {
        int i = (int)at;
        TopoSet threads = set_of_mask(r, ask(r, NODE "/node%d/cpumap", i));
        if (!threads) threads = set_of_list(r, ask(r, NODE "/node%d/cpulist", i));
        TopoNode *node = topo_node(t, i);
        node->bytes = memory_of(ask(r, NODE "/node%d/meminfo", i));
        if (threads) node->threads = threads;
        topo_set_keep(t, node->threads, t->online);
        if (topo_set_next(t, node->threads, 0) >= 0) continue;
        /* the first class of access is by the processors themselves, the
           other by any device, which may be nearer */
        for (int class_ = 1; class_ >= 0 && !node->initiators; class_--)
            node->initiators = set_of_list(r, ask(r, NODE "/node%d/access%d/initiators/node*", i, class_));
    }
    if (t->nnodes > 1) read_distances(r);
    if (t->nnodes == 0) {
        /* a kernel that knows of no nodes: the machine is one */
        TopoNode *node = topo_node(t, 0);
        topo_set_join(t, node->threads, t->online);
        node->bytes = memory_of(ask(r, "proc/meminfo"));
    }
}

/* The threads there are, on kernels that had no list of them: one that says
   it is online, or that has a topology and says nothing. */
static void find_online(Reader *r, const char *list) {
    Topology *t = r->t;
    int64_t from, to;
    for (const char *p = list; next_range(&p, &from, &to); ) for (int64_t i = from; i <= to && i <= t->highest; i++) {
        int64_t on = number_of(ask(r, CPU "/cpu%d/online", (int)i), -1);
        char *topology = on < 0 ? ask(r, CPU "/cpu%d/topology/*", (int)i) : NULL;
        if (on > 0 || topology) topo_set_add(t, t->online, i);
        free(topology);
    }
    if (topo_set_next(t, t->online, 0) < 0) t->online = set_of_list(r, copy_of(list));
}

int topo_read_linux(Topology *t, TopoFiles *files, int what) {
    Reader reader = { t, files, 0, -1, 0, NULL, NULL, 0 }, *r = &reader;
    char *online = ask(r, CPU "/online"), *directories = NULL, *possible = NULL, *nodes = NULL;
    if (online && !is_digit(*online)) { free(online); online = NULL; }
    if (!online) directories = ask(r, CPU "/cpu*");
    if (what == TOPO_ALL) {
        possible = ask(r, CPU "/possible");
        nodes = ask(r, NODE "/online");
        if (!nodes) nodes = ask(r, NODE "/node*");
    }
    char *cpuset = read_groups(r), *affinity = ask(r, "affinity");
    /* without sysfs what the process may use is all there is to know */
    if (!online && !directories) online = copy_of(affinity ? affinity : cpuset ? cpuset : "");
    int highest = -1;
    widen(&highest, online);
    widen(&highest, directories);
    if (highest >= 0) { widen(&highest, possible); widen(&highest, nodes); }

    topo_init(t, highest);
    t->quota = r->quota;
    t->period = r->period;
    if (online) t->online = set_of_list(r, copy_of(online));
    else find_online(r, directories);
    topo_set_join(t, t->usable, t->online);
    TopoSet mask = set_of_list(r, cpuset);
    if (mask) topo_set_keep(t, t->usable, mask);
    mask = set_of_list(r, affinity);
    if (mask) topo_set_keep(t, t->usable, mask);
    if (highest >= 0 && what == TOPO_CORES) {
        Source core = the_core;
        for (int cpu = topo_set_next(t, t->usable, 0); cpu >= 0; cpu = topo_set_next(t, t->usable, cpu + 1)) read_core(r, &core, cpu);
    }
    if (highest >= 0 && what == TOPO_ALL) {
        t->possible = set_of_list(r, copy_of(possible ? possible : directories ? directories : online));
        read_threads(r);
        read_nodes(r, nodes ? nodes : "");
        topo_build(t);
    }
    t->opened = r->opened;
    free(online); free(directories); free(possible); free(nodes); free(r->mounts); free(r->path);
    return highest >= 0 ? 0 : -1;
}

static char *live_file(TopoFiles *files, const char *path) { return sys_topology_file(files->root, path); }
void topo_read(Topology *t, int what) {
    TopoFiles files = { live_file, "" };
    if (sys_topology(t, what) == 0 || topo_read_linux(t, &files, what) == 0) return;
    topo_free(t);
    topo_plain(t, 1, what);
}
