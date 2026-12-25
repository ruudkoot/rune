/* A machine in a file: what the reader of a Linux system asks for
   (runtime/sys/sysfs.c) and was given, and nothing else, as text.

   A line is a path, a tab and what is there, with \n, \t and \\ for a new
   line, a tab and a backslash; a line that begins with # says something to
   people and an empty one nothing. A path that ends in * is a directory's
   numbers (TopoFiles, runtime/topology.h) and "affinity" the affinity mask.
   Where the files of several hardware threads or nodes hold the same there
   is one line for them: cpu{0,16}/topology/core_cpus. What is not there was
   not on the machine. Two things are shortened that the reader makes nothing
   of: the words of zeros in front of a mask, and a meminfo but for its total. */
#include "recording.h"

#include <stdlib.h>
#include <string.h>

static void *room(void *p) {
    if (!p) { fprintf(stderr, "rune-topology: out of memory\n"); exit(2); }
    return p;
}
static char *copy(const char *s, size_t n) {
    char *c = room(malloc(n + 1));
    memcpy(c, s, n);
    c[n] = 0;
    return c;
}

static const char *const numbered[] = { "sys/devices/system/cpu/cpu", "sys/devices/system/node/node" };

/* the length of what comes before the number in a path that has one; 0 */
static size_t before_number(const char *path) {
    for (size_t i = 0; i < sizeof numbered / sizeof *numbered; i++)
        if (strncmp(path, numbered[i], strlen(numbered[i])) == 0) return strlen(numbered[i]);
    return 0;
}
/* whether a list, 0-3,8, has a number */
static int listed(const char *list, unsigned long number) {
    for (const char *p = list; *p; p += *p == ',') {
        char *end;
        unsigned long from = strtoul(p, &end, 10), to = from;
        if (*end == '-') to = strtoul(end + 1, &end, 10);
        if (from <= number && number <= to) return 1;
        if (end == p) return 0;
        p = end;
    }
    return 0;
}

static Entry *add(Recording *r) {
    if (r->n == r->cap) {
        r->cap = r->cap ? r->cap * 2 : 64;
        r->entries = room(realloc(r->entries, (size_t)r->cap * sizeof *r->entries));
    }
    Entry *e = &r->entries[r->n++];
    memset(e, 0, sizeof *e);
    return e;
}

static char *look_up(TopoFiles *files, const char *path) {
    Recording *r = (Recording *)files;
    size_t base = before_number(path);
    char *rest = NULL;
    unsigned long number = base ? strtoul(path + base, &rest, 10) : 0;
    for (int i = 0; i < r->n; i++) {
        const Entry *e = &r->entries[i];
        int is = !e->numbers ? strcmp(e->path, path) == 0
               : rest && rest > path + base && strlen(e->path) == base && strncmp(e->path, path, base) == 0
                 && strcmp(e->rest, rest) == 0 && listed(e->numbers, number);
        if (is) return copy(e->text, strlen(e->text));
    }
    return NULL;
}

int recording_load(Recording *r, FILE *f) {
    memset(r, 0, sizeof *r);
    r->files.read = look_up;
    char *text = NULL;
    size_t n = 0, cap = 0;
    do {
        if (n + 4096 > cap) text = room(realloc(text, cap = (n + 4096) * 2));
        n += fread(text + n, 1, 4096, f);
    } while (!feof(f) && !ferror(f));
    text[n] = 0;
    int number = 0;
    for (char *line = text, *next; *line; line = next) {
        next = line + strcspn(line, "\n");
        if (*next) *next++ = 0;
        number++;
        if (*line == '#' || !*line) continue;
        char *tab = strchr(line, '\t');
        if (!tab) { free(text); return number; }
        *tab = 0;
        Entry *e = add(r);
        size_t base = before_number(line);
        char *close = base && line[base] == '{' ? strchr(line + base, '}') : NULL;
        if (close) {
            e->numbers = copy(line + base + 1, (size_t)(close - line) - base - 1);
            e->rest = copy(close + 1, strlen(close + 1));
            e->path = copy(line, base);
        } else e->path = copy(line, strlen(line));
        char *to = e->text = copy(tab + 1, strlen(tab + 1));
        for (const char *p = to; *p; p++) *to++ = *p != '\\' || !p[1] ? *p : *++p == 'n' ? '\n' : *p == 't' ? '\t' : *p;
        *to = 0;
    }
    free(text);
    return 0;
}

/* ---- recording */

static char *record(TopoFiles *files, const char *path) {
    Recording *r = (Recording *)files;
    char *text = r->from->read(r->from, path);
    if (!text) return NULL;
    const char *kept = text;
    size_t n = strlen(text), end = strlen(path);
    while (strncmp(kept, "00000000,", 9) == 0) kept += 9, n -= 9;
    if (end >= 7 && strcmp(path + end - 7, "meminfo") == 0 && strstr(text, "MemTotal:")) {
        kept = strstr(text, "MemTotal:");
        n = strcspn(kept, "\n");
    }
    while (n > 0 && (kept[n - 1] == '\n' || kept[n - 1] == ' ')) n--;
    for (int i = 0; i < r->n; i++) if (strcmp(r->entries[i].path, path) == 0) return text;
    Entry *e = add(r);
    e->path = copy(path, end);
    e->text = copy(kept, n);
    return text;
}
void recording_of(Recording *r, TopoFiles *from) {
    memset(r, 0, sizeof *r);
    r->files.read = record;
    r->from = from;
}

static void put_escaped(const char *s, FILE *f) {
    for (; *s; s++) {
        if (*s == '\n') fputs("\\n", f);
        else if (*s == '\t') fputs("\\t", f);
        else if (*s == '\\') fputs("\\\\", f);
        else putc(*s, f);
    }
}
void recording_write(const Recording *r, FILE *f) {
    char *written = room(calloc((size_t)r->n + 1, 1));
    for (int i = 0; i < r->n; i++) {
        const Entry *e = &r->entries[i];
        if (written[i]) continue;
        size_t base = before_number(e->path);
        char *rest = NULL;
        unsigned long from = base ? strtoul(e->path + base, &rest, 10) : 0, to = from;
        if (!base || rest == e->path + base) fputs(e->path, f);
        else {
            /* the numbers that have the same come in rising order, as the reader asks */
            int several = 0;
            fprintf(f, "%.*s", (int)base, e->path);
            for (int j = i + 1; j < r->n; j++) {
                const Entry *o = &r->entries[j];
                char *after;
                if (written[j] || strncmp(o->path, e->path, base) != 0 || strcmp(o->text, e->text) != 0) continue;
                unsigned long number = strtoul(o->path + base, &after, 10);
                if (after == o->path + base || strcmp(after, rest) != 0) continue;
                written[j] = 1;
                if (number == from && number == to) continue;
                if (number == to + 1) { to = number; continue; }
                fprintf(f, from == to ? "%s%lu" : "%s%lu-%lu", several ? "," : "{", from, to);
                several = 1;
                from = to = number;
            }
            fprintf(f, from == to ? "%s%lu" : "%s%lu-%lu", several ? "," : from == to ? "" : "{", from, to);
            fprintf(f, "%s%s", several || from != to ? "}" : "", rest);
        }
        putc('\t', f);
        put_escaped(e->text, f);
        putc('\n', f);
    }
    free(written);
}
