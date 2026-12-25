/* A recording of a Linux system's files, as rune-topology --record writes it
   and --from reads it (recording.c). */
#ifndef RUNE_RECORDING_H
#define RUNE_RECORDING_H

#include "topology.h"

#include <stdio.h>

typedef struct Entry {
    char *path;     /* where numbers is not NULL, the path up to a number */
    char *numbers;  /* a list: the entry is of each of these */
    char *rest;     /* and the path after it */
    char *text;
} Entry;

/* files comes first: a Recording is the TopoFiles that reads it. */
typedef struct Recording {
    TopoFiles files;
    TopoFiles *from;        /* what is recorded, when this one records */
    Entry *entries;
    int n, cap;
} Recording;

/* A recording in a file: 0, or the number of the line that is not one. */
int recording_load(Recording *r, FILE *f);
/* One that keeps what is read of other files through it. */
void recording_of(Recording *r, TopoFiles *from);
void recording_write(const Recording *r, FILE *f);

#endif
