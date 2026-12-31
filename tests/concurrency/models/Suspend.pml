/* A fiber waits by PARK and is woken by UNPARK, which leaves a permit (D8 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv). The permit of the runtime
   carries a value as well, which the model leaves out.

   One fiber F does ROUNDS receives with a timeout on a one-place cell. A Sender sends NSEND values, a
   Timer may cancel any wait. Two workers run whatever is on the run queue.

   The primitives (the runtime's):
     park():    if CAS(fs, NOTIFIED -> RUNNING) return                      -- a permit: no switch
                switch to the worker's own stack (the context is saved)
                THEN, on the worker: CAS(fs, RUNNING -> PARKED), or if that fails (NOTIFIED):
                                     fs := RUNNING and the fiber goes back on the run queue
     unpark(f): CAS(fs, RUNNING -> NOTIFIED)  or  CAS(fs, PARKED -> RUNNING) and enqueue  or nothing (NOTIFIED)
   The library (SML over them, with compare-and-swap on its own cells):
     recv:   CAS(cell, VAL -> EMPTY) and return; or a fresh waiter record w (state WAITING) and
             CAS(cell, EMPTY -> w); then  WHILE w.state = WAITING DO park();  then help clear the cell.
     send:   CAS(cell, EMPTY -> VAL); or the cell holds w: CAS(w.state, WAITING -> DONE), clear the cell,
             unpark(F); if that CAS fails (cancelled) wait for the record to leave the cell and retry.
     timer:  the cell holds w: CAS(w.state, WAITING -> CANCELLED), clear the cell, unpark(F).

   Properties: (1) F's stack is never used by two workers at once, nor run before its context is saved
   (assert onstack == 1 at every resume); (2) no lost wake-up: when nothing can move, F has finished
   (the Watch process); (3) every round ends once, by a value or by the timer, and no value is lost or
   duplicated (the Watch process); (4) no execution is infinite (pan -l with -DNP, no progress label).

   BUG: 0 none. 1 parked_before_switch: fs := PARKED on the fiber's own stack, before the context is
   saved. 2 no_permit: unpark of a RUNNING fiber does nothing. 3 if_not_while: the library parks under
   IF instead of WHILE and takes the return of park for the wake-up. */
#ifndef BUG
#define BUG 0
#endif
#define ROUNDS 2
#define NSEND 2

#define RUNNING 0
#define PARKED 1
#define NOTIFIED 2
#define EMPTY 0
#define VAL 1
#define WAITER 2
#define WAITING 0
#define DONE 1
#define CANCELLED 2

byte fs = RUNNING;        /* the fiber's state word */
byte cell = EMPTY;        /* the channel: EMPTY, VAL, or WAITER with the record of round cellr */
byte cellr = 0;
byte wst[ROUNDS];         /* the waiter record of each round (a fresh object each time) */
byte fpc = 0;             /* where F goes on: 0 at a round's start, 1 after a park */
byte rnd = 0;
byte onstack = 0;         /* contexts on F's stack */
byte delivered = 0;       /* values handed to F */
byte timeouts = 0;        /* rounds ended by the timer */
byte sent = 0;            /* sends completed */
bool fdone = false;
chan runq = [4] of { bit };

inline unpark() {
  if
#if BUG == 2
  :: atomic { fs == RUNNING -> skip }
#else
  :: atomic { fs == RUNNING -> fs = NOTIFIED }
#endif
  :: atomic { fs == PARKED -> fs = RUNNING; runq!1 }
  :: atomic { fs == NOTIFIED -> skip }
  fi
}

inline clear_cell(r) {
  atomic { if :: (cell == WAITER && cellr == r) -> cell = EMPTY :: else -> skip fi }
}

proctype Worker() {
end_idle:
  runq?1;
  atomic { onstack++; assert(onstack == 1) };
  if
  :: fpc == 0 -> goto round
  :: fpc == 1 -> goto after_park
  fi;
round:
  if
  :: rnd == ROUNDS -> atomic { fdone = true; onstack-- }; goto end_idle
  :: else -> skip
  fi;
  /* recv */
  if
  :: atomic { cell == VAL -> cell = EMPTY; delivered++ }; goto next
  :: atomic { cell == EMPTY -> wst[rnd] = WAITING; cell = WAITER; cellr = rnd }
  fi;
wait_loop:
  if
  :: wst[rnd] != WAITING -> goto woke
  :: else -> skip
  fi;
  /* park() */
  if
  :: atomic { fs == NOTIFIED -> fs = RUNNING }; goto after_park      /* a permit: no switch */
  :: else -> skip
  fi;
#if BUG == 1
  if                                                                  /* PARKED before the switch */
  :: atomic { fs == RUNNING -> fs = PARKED }
  :: atomic { fs == NOTIFIED -> fs = RUNNING }; goto after_park
  fi;
  d_step { fpc = 1; onstack-- };
  goto end_idle;
#else
  d_step { fpc = 1; onstack-- };                                      /* the switch: context saved */
  if                                                                  /* on the worker's own stack */
  :: atomic { fs == RUNNING -> fs = PARKED }
  :: atomic { fs == NOTIFIED -> fs = RUNNING; runq!1 }
  fi;
  goto end_idle;
#endif
after_park:
#if BUG == 3
  goto woke;
#else
  goto wait_loop;
#endif
woke:
  assert(wst[rnd] != WAITING);
  clear_cell(rnd);
  if
  :: wst[rnd] == CANCELLED -> timeouts++
  :: else -> skip
  fi;
next:
  atomic { rnd++; fpc = 0 };
  goto round
}

proctype Sender() {
  byte r; byte n = 0;
s0:
  if
  :: n == NSEND -> goto fin
  :: else -> skip
  fi;
end_s1:
  if
  :: atomic { cell == EMPTY -> cell = VAL; sent++; n++ }; goto s0
  :: atomic { cell == WAITER -> r = cellr };
     if
     :: atomic { wst[r] == WAITING -> wst[r] = DONE; delivered++; sent++; n++ };
        clear_cell(r);
        unpark();
        goto s0
     :: atomic { wst[r] != WAITING -> skip };
        (cell != WAITER || cellr != r);
        goto end_s1
     fi
  fi;
fin:
  skip
}

proctype Timer() {
  byte r;
end_t:
  do
  :: atomic { cell == WAITER -> r = cellr };
     if
     :: atomic { wst[r] == WAITING -> wst[r] = CANCELLED };
        clear_cell(r);
        unpark()
     :: atomic { wst[r] != WAITING -> skip };
        (cell != WAITER || cellr != r)
     fi
  :: break
  od
}

active proctype Watch() {
end_w:
  timeout ->
    assert(fdone);                                        /* no lost wake-up */
    assert(delivered + timeouts == ROUNDS);               /* each round ended once */
    assert(sent == delivered + (cell == VAL -> 1 : 0))    /* no value lost or made up */
}

init {
  atomic {
    runq!1;
    run Worker(); run Worker(); run Sender(); run Timer()
  }
}
