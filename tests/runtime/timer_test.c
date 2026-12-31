/* The heap of timers (runtime/timer.h): what comes out is what is in, the
   earliest first, two of one time in the order they were set, whatever was
   set again or taken out before. Held to a list that is searched. With
   --count N, that many are set and taken with as many in the heap as the
   second number says, for a count of instructions. */
#include "timer.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int fails;
#define CHECK(what, cond) do { if (!(cond)) { printf("FAIL %s (%s:%d)\n", what, __FILE__, __LINE__); fails++; } } while (0)

enum { N = 500 };
static Timer t[N];
static int64_t at[N];
static uint32_t when_set[N], sets;
static int in[N];

static uint32_t draw(uint32_t *seed) { *seed = *seed * 1664525u + 1013904223u; return *seed >> 8; }

/* the timer that must come first, or -1 */
static int first(void) {
    int f = -1;
    for (int i = 0; i < N; i++)
        if (in[i] && (f < 0 || at[i] < at[f] || (at[i] == at[f] && when_set[i] < when_set[f]))) f = i;
    return f;
}

int main(int argc, char **argv) {
    TimerHeap h = { 0 };
    if (argc == 4 && strcmp(argv[1], "--count") == 0) {
        long n = atol(argv[2]), size = atol(argv[3]);
        Timer *many = calloc((size_t)size + 1, sizeof *many);
        for (long i = 0; i < size; i++) timer_set(&h, &many[i], 1000000000 + i * 7919 % 1000003);
        for (long i = 0; i < n; i++) {
            timer_set(&h, &many[size], 1000 + i);
            if (timer_take(&h, 1000 + i) != &many[size]) return 1;
        }
        timer_heap_free(&h);
        free(many);
        return 0;
    }
    CHECK("an empty heap has no first", timer_first(&h) == TIME_NEVER && !timer_take(&h, TIME_NEVER - 1));
    for (uint32_t round = 0, seed = 1; round < 200; round++) {
        for (int step = 0; step < 400; step++) {
            int i = (int)(draw(&seed) % N);
            switch (draw(&seed) % 4) {
            case 0: case 1:
                at[i] = (int64_t)(draw(&seed) % 97);
                if (timer_set(&h, &t[i], at[i]) != 0) return 2;
                in[i] = 1;
                when_set[i] = sets++;
                break;
            case 2:
                timer_clear(&h, &t[i]);
                in[i] = 0;
                break;
            default: {
                int f = first();
                int64_t now = (int64_t)(draw(&seed) % 97);
                Timer *got = timer_take(&h, now);
                if (f >= 0 && at[f] <= now) {
                    CHECK("the earliest is taken", got == &t[f]);
                    in[f] = 0;
                } else CHECK("none before its time", !got);
            }
            }
            int f = first();
            CHECK("the earliest time", timer_first(&h) == (f < 0 ? TIME_NEVER : at[f]));
            if (fails) return 1;
        }
        for (int f; (f = first()) >= 0; in[f] = 0) CHECK("all come out in order", timer_take(&h, at[f]) == &t[f]);
        CHECK("and none is left", h.n == 0);
    }
    /* the count of the sets goes round, and the order holds across it */
    h.turn = UINT32_MAX - 1;
    for (int i = 0; i < 4; i++) timer_set(&h, &t[i], 5);
    for (int i = 0; i < 4; i++) CHECK("one time, in the order they were set", timer_take(&h, 5) == &t[i]);
    timer_heap_free(&h);
    if (!fails) printf("PASS timer\n");
    return fails != 0;
}
