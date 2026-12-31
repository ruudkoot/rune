-------------------------------- MODULE Mark --------------------------------
(* The marking cycle of the old space that never moves an object, among several workers
   that run and several markers, as M18 of docs/plans/concurrent-runtime/concurrent-runtime.md
   is to build it (D36 to D40). Thunk.tla has one marker that takes the roots in one step;
   Claim.tla has the suspensions as built, and no collector. The configurations and their
   verdicts are in configurations.tsv.

   A stop is a minor collection: the logs are emptied, what is young and reached becomes
   old, marked where a cycle marks, and the rest of the nurseries is free. A cycle begins in
   one, every nursery empty, and ends in one that finds nothing gray, nothing in a marker's
   hands and no stack flagged; what is not marked is free then. Nothing else of a cycle asks
   for a stop: a marker that runs out of work waits for the next, and so nobody has to find
   out, while others run, that all are done.

   A marker takes a gray object, reads its field, and marks what that points to: a bit of a
   word that others write, set by an atomic or. It stops for a minor collection where it has
   an object in its hand or a stack half walked, never between the find of an object and its
   mark.

   A stack is flagged ("due") at the cycle's start where its fiber runs or is ready, and a
   parked one where its name is marked. It is walked once, by whoever claims it: a marker, or
   the worker that is about to run its fiber, which waits where a marker walks it. A fiber runs
   with its stack taken alone. The stack of the fiber that a worker runs is taken by that
   worker, when it goes on after the stop that began the cycle (Own = "each"), or all of them
   in that stop ("stop"). Making a parked fiber ready flags nothing where who does has its
   name: the start reached that too, so that it is marked before the end. A fiber that waits for
   a suspension is named by the suspension alone, and the update writes over that: it flags the
   fibers that it wakes. A parked fiber that nothing reached is freed at the end.

   A store into an old object puts the value that it overwrites into the worker's log and
   marks the card of an old object given a young one: the log first, and no stop between the
   log and the store. BLACKHOLE puts the captures in it and says the state after that. A log
   that is full is handed to the markers. What is young is told by its address, so an entry is
   good until the next minor collection alone, which empties them all, those handed over too.

   Sequential consistency: every mark, claim and hand-over is an instruction that waits for
   the store buffer, a stop empties the buffers, and a marker reads one word of an object;
   what a buffered store does to it is what the store does later. (Of a large object made
   while a cycle marks, that is not so where stores may pass each other: its mark before the
   pointer to it.)

   Not here: the objects' sizes and counts; an object scanned in parts; the free cells that
   promotion takes; the CAF tables, whose codes go into the log as captures do; the word by which
   a waiter's name takes the place of the owner's in a suspension (all who wait for it are taken
   to be named there); a fiber made while a cycle marks, whose stack counts as taken; the pace; a
   full collection asked for while a cycle marks. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Workers, Markers,
          Shape,      \* the heap: "cells", "young", "thunk", "names", "waits"
          Own,        \* "each" | "stop": who takes the stacks of the fibers that run
          Batch,      \* TRUE | FALSE: markers take stacks (the knob that keeps them from it)
          Hands,      \* TRUE | FALSE: a log may be full and go to the markers
          Between,    \* TRUE | FALSE: a stop may come between a BLACKHOLE's log and its state
          Cycles,     \* how many begin
          Steps,      \* how many steps the program takes: loads, stores, and so on
          Room,       \* the most that a stack holds
          Bug         \* "none", or the rule left out

ASSUME Shape \in {"cells", "young", "thunk", "names", "waits"} /\ Own \in {"each", "stop"}
ASSUME Batch \in BOOLEAN /\ Hands \in BOOLEAN /\ Between \in BOOLEAN

Sym == Permutations(Workers) \cup Permutations(Markers)
nil == "nil"

\* a -> b, and c that a stack alone has; y, of the nursery, not made yet; s, a suspension that captured d; n, the name of
\* the fiber p, and c, which only p's stack has; or s under evaluation by f1 while p waits for it
Cells == CASE Shape = "cells" -> {"a", "b", "c"} [] Shape = "young" -> {"a", "b"} [] Shape = "thunk" -> {"d"}
           [] Shape \in {"names", "waits"} -> {"c"}
Thunks == IF Shape \in {"thunk", "waits"} THEN {"s"} ELSE {}
Names == IF Shape = "names" THEN {"n"} ELSE {}
Young == IF Shape \in {"young", "thunk"} THEN {"y"} ELSE {}
Obj == Cells \cup Thunks \cup Names \cup Young
Cap(s) == "d"
Fibers == {"f1", "f2", "p"}
\* the fiber that a name names
Of(o) == "p"

VARIABLES
  age,     \* [Obj -> "old", "young", "free"]
  fld,     \* [Obj -> Obj or nil]: the field; of a suspension its value
  st,      \* [Thunks -> "U", "B", "I"]: not evaluated or claimed, under evaluation, a value
  runner,  \* [Thunks -> the fiber that evaluates it, or nil]
  stk,     \* [Fibers -> SUBSET Obj]
  place,   \* [Fibers -> a worker, "ready", "parked", "gone"]
  flag,    \* [Fibers -> "no", "due", "taking", "done"]
  log, handed, card,
  marking, marks, gray, begun,
  hand,    \* [Markers -> an object about to be read, or nil]
  walk,    \* [takers -> the fiber whose stack it walks, or nil]
  left,    \* [takers -> what is left of that]
  mk,      \* [takers -> what it is about to mark, or nil]
  word,    \* [takers -> the word it read for that (plain_or), or {nil}]
  wpc,     \* [Workers -> "go", "store", "bh1", "bh2"]
  arg,     \* [Workers -> <<object, value>>], of "store" and "bh1", "bh2"
  snap,    \* what the cycle's start reached
  steps,   \* those that the program has left
  bad

vars == <<age, fld, st, runner, stk, place, flag, log, handed, card, marking, marks, gray, begun, hand, walk, left, mk, word, wpc, arg, snap, steps, bad>>
heap == <<age, fld, st, runner>>
fibers == <<stk, place>>
logs == <<log, handed, card>>
cycle == <<marking, begun, snap>>
takers == <<walk, left>>
worker == <<wpc, arg, steps>>

Takers == Workers \cup Markers

Init ==
  /\ age = [o \in Obj |-> IF o \in Young THEN "free" ELSE "old"]
  /\ fld = [o \in Obj |-> IF o = "a" THEN "b" ELSE nil]
  /\ st = [s \in Thunks |-> IF Shape = "waits" THEN "B" ELSE "U"]
  /\ runner = [s \in Thunks |-> IF Shape = "waits" THEN "f1" ELSE nil]
  /\ stk = [f \in Fibers |-> IF f = "p" THEN (Cells \cap {"c"}) \cup (IF Shape = "waits" THEN Thunks ELSE {})
                             ELSE (Cells \cap {"a"}) \cup Thunks \cup Names]
  /\ \E at \in [{"f1", "f2"} -> Workers] :
       /\ Cardinality(Workers) = 2 => at["f1"] # at["f2"]
       /\ place = [f \in Fibers |-> IF f = "p" THEN (IF Shape \in {"names", "waits"} THEN "parked" ELSE "ready")
                                    ELSE IF f = "f2" /\ Cardinality(Workers) = 1 THEN "ready" ELSE at[f]]
  /\ flag = [f \in Fibers |-> "no"]
  /\ log = [w \in Workers |-> {}] /\ handed = {} /\ card = {}
  /\ marking = FALSE /\ marks = {} /\ gray = {} /\ begun = 0
  /\ hand = [m \in Markers |-> nil]
  /\ walk = [t \in Takers |-> nil] /\ left = [t \in Takers |-> {}]
  /\ mk = [t \in Takers |-> nil] /\ word = [t \in Takers |-> {nil}]
  /\ wpc = [w \in Workers |-> "go"] /\ arg = [w \in Workers |-> <<nil, nil>>]
  /\ snap = {} /\ steps = Steps /\ bad = "no"

---- \* what reaches what

\* the parked fibers that o names: a name's, and those that wait for a suspension under evaluation
Named(o, s, pl) == {f \in Fibers : pl[f] = "parked" /\ (o \in Names \/ (Shape = "waits" /\ o \in Thunks /\ s[o] = "B"))}
\* the objects that the fields of o reach, and the stacks of the fibers that it names
Next1(o, a, f, s, k, pl) ==
  IF a[o] = "free" THEN {}
  ELSE IF o \in Thunks THEN (CASE s[o] = "U" -> {Cap(o)} [] s[o] = "I" -> {f[o]} \ {nil}
                               [] s[o] = "B" -> UNION {k[g] : g \in Named(o, s, pl)})
  ELSE IF o \in Names THEN UNION {k[g] : g \in Named(o, s, pl)}
  ELSE {f[o]} \ {nil}
RECURSIVE Close(_, _, _, _, _, _)
Close(S, a, f, s, k, pl) ==
  LET T == S \cup UNION {Next1(o, a, f, s, k, pl) : o \in S} IN IF T = S THEN S ELSE Close(T, a, f, s, k, pl)
Roots(k, pl) == UNION {k[f] : f \in {g \in Fibers : pl[g] \notin {"parked", "gone"}}}
Live == Close(Roots(stk, place), age, fld, st, stk, place)

---- \* a mark, and the walk of a stack, by a marker or a worker

Mark(t) ==
  /\ mk[t] # nil
  /\ IF Bug = "plain_or" /\ word[t] = {nil}
     THEN word' = [word EXCEPT ![t] = marks] /\ UNCHANGED <<marks, gray, mk, bad>>
     ELSE /\ marks' = (IF Bug = "plain_or" THEN word[t] ELSE marks) \cup {mk[t]}
          /\ gray' = IF mk[t] \in marks THEN gray ELSE gray \cup {mk[t]}
          /\ bad' = IF age[mk[t]] = "free" THEN "stale" ELSE bad
          /\ mk' = [mk EXCEPT ![t] = nil]
          /\ word' = [word EXCEPT ![t] = {nil}]
  /\ UNCHANGED <<heap, fibers, flag, logs, cycle, hand, takers, worker>>

\* what t is to mark, of what it found: an old object not marked yet. (What is young is told by its address: of
\* one that is free, who knows)
Finds(t, o) == mk' = [mk EXCEPT ![t] = IF o # nil /\ age[o] # "young" /\ o \notin marks THEN o ELSE nil]

\* the stacks of the fibers fs flagged, where a cycle has not
Flags(fs) == [f \in Fibers |-> IF f \in fs /\ flag[f] = "no" THEN "due" ELSE flag[f]]

Idle(m) == hand[m] = nil /\ walk[m] = nil /\ mk[m] = nil

Walks(t, f) ==  \* the stack claimed
  /\ flag[f] = "due" \/ (t \in Workers /\ flag[f] = "no")
  /\ flag' = [flag EXCEPT ![f] = IF Bug = "no_claim" /\ t \in Markers THEN "due" ELSE "taking"]
  /\ walk' = [walk EXCEPT ![t] = f]
  /\ left' = [left EXCEPT ![t] = stk[f]]
  /\ UNCHANGED <<heap, fibers, logs, cycle, marks, gray, hand, mk, word, worker, bad>>
Slot(t) ==
  /\ walk[t] # nil /\ mk[t] = nil
  /\ IF left[t] # {}
     THEN LET o == CHOOSE x \in left[t] : TRUE IN
          left' = [left EXCEPT ![t] = @ \ {o}] /\ Finds(t, o) /\ UNCHANGED <<walk, flag>>
     ELSE flag' = [flag EXCEPT ![walk[t]] = "done"] /\ walk' = [walk EXCEPT ![t] = nil] /\ UNCHANGED <<left, mk>>
  /\ UNCHANGED <<heap, fibers, logs, cycle, marks, gray, hand, word, worker, bad>>

Marker(m) ==
  \/ Mark(m)
  \/ Slot(m)
  \/ /\ marking /\ Idle(m)
     /\ \/ \E o \in gray : hand' = [hand EXCEPT ![m] = o] /\ gray' = gray \ {o} /\ UNCHANGED <<handed, mk>>
        \/ \E o \in handed : handed' = handed \ {o} /\ Finds(m, o) /\ UNCHANGED <<hand, gray>>
     /\ UNCHANGED <<heap, fibers, flag, log, card, cycle, marks, takers, word, worker, bad>>
  \/ /\ marking /\ Idle(m) /\ Batch
     /\ \E f \in Fibers : place[f] \notin Workers /\ Walks(m, f)
  \/ /\ hand[m] # nil /\ mk[m] = nil
     /\ LET o == hand[m] IN
        /\ hand' = [hand EXCEPT ![m] = nil]
        /\ IF o \in Names
           THEN flag' = [flag EXCEPT ![Of(o)] = IF @ = "no" /\ Bug # "name_alone" THEN "due" ELSE @] /\ UNCHANGED mk
           ELSE Finds(m, IF o \notin Thunks THEN fld[o] ELSE CASE st[o] = "U" -> Cap(o) [] st[o] = "B" -> nil [] st[o] = "I" -> fld[o])
                /\ flag' = Flags(Named(o, st, place))
     /\ UNCHANGED <<heap, fibers, logs, cycle, marks, gray, takers, word, worker, bad>>

---- \* a worker

Cur(w) == CHOOSE f \in Fibers : place[f] = w
Goes(w) == wpc[w] = "go" /\ walk[w] = nil /\ (marking => flag[Cur(w)] = "done")
Step(w) == Goes(w) /\ steps > 0 /\ steps' = steps - 1
Holds(w, o) == o \in stk[Cur(w)]
Gets(w, o) == /\ Cardinality(stk[Cur(w)] \cup {o}) <= Room
              /\ stk' = [stk EXCEPT ![Cur(w)] = @ \cup {o}]
Logs(w, o, v) == log' = IF v # nil /\ age[o] # "young" /\ Bug # "no_log" THEN [log EXCEPT ![w] = @ \cup {v}] ELSE log
Cards(o, v) == card' = IF v # nil /\ age[v] = "young" /\ age[o] = "old" /\ Bug # "no_card" THEN card \cup {o} ELSE card

rest == <<marking, begun, snap, marks, gray, hand, walk, left, mk, word>>
Load(w) ==
  /\ Step(w)
  /\ \E o \in stk[Cur(w)] : /\ o \in Cells \cup Young \/ (o \in Thunks /\ st[o] = "I")
                            /\ fld[o] # nil /\ ~Holds(w, fld[o]) /\ Gets(w, fld[o])
  /\ UNCHANGED <<heap, place, flag, logs, rest, wpc, arg, bad>>
Drop(w) ==
  /\ Step(w)
  /\ \E o \in stk[Cur(w)] : /\ \A s \in Thunks : ~(s = o /\ runner[s] = Cur(w))
                            /\ stk' = [stk EXCEPT ![Cur(w)] = @ \ {o}]
  /\ UNCHANGED <<heap, place, flag, logs, rest, wpc, arg, bad>>
Make(w) ==
  /\ Step(w)
  /\ \E y \in Young, v \in stk[Cur(w)] \cup {nil} :
       /\ age[y] = "free" /\ Gets(w, y)
       /\ age' = [age EXCEPT ![y] = "young"] /\ fld' = [fld EXCEPT ![y] = v]
  /\ UNCHANGED <<st, runner, place, flag, logs, rest, wpc, arg, bad>>
\* the barrier: what is there into the log; then the store and the card. No stop comes between
Store1(w) ==
  /\ Step(w)
  /\ \E o \in stk[Cur(w)] \cap (Cells \cup Young), v \in stk[Cur(w)] \cup {nil} :
       /\ v # fld[o]
       /\ Logs(w, o, fld[o])
       /\ arg' = [arg EXCEPT ![w] = <<o, v>>]
  /\ wpc' = [wpc EXCEPT ![w] = "store"]
  /\ UNCHANGED <<heap, fibers, flag, handed, card, rest, bad>>
Store2(w) ==
  /\ wpc[w] = "store"
  /\ fld' = [fld EXCEPT ![arg[w][1]] = arg[w][2]]
  /\ Cards(arg[w][1], arg[w][2])
  /\ wpc' = [wpc EXCEPT ![w] = "go"] /\ arg' = [arg EXCEPT ![w] = <<nil, nil>>]
  /\ UNCHANGED <<age, st, runner, fibers, flag, log, handed, rest, steps, bad>>

\* a suspension: the claim, with its captures read; BLACKHOLE, in two steps; UPDATE
Enter(w) ==
  /\ Step(w)
  /\ \E s \in stk[Cur(w)] \cap Thunks :
       /\ st[s] = "U" /\ runner[s] = nil
       /\ Gets(w, Cap(s))
       /\ runner' = [runner EXCEPT ![s] = Cur(w)]
       /\ arg' = [arg EXCEPT ![w] = <<s, nil>>]
  /\ wpc' = [wpc EXCEPT ![w] = "bh1"]
  /\ UNCHANGED <<age, fld, st, place, flag, logs, rest, bad>>
Late == Bug = "captures_late"
Black(w) ==
  /\ wpc[w] \in {"bh1", "bh2"}
  /\ LET s == arg[w][1] first == wpc[w] = "bh1" IN
     /\ IF first # Late THEN Logs(w, s, Cap(s)) /\ UNCHANGED st ELSE st' = [st EXCEPT ![s] = "B"] /\ UNCHANGED log
     /\ wpc' = [wpc EXCEPT ![w] = IF first THEN "bh2" ELSE "go"]
     /\ arg' = IF first THEN arg ELSE [arg EXCEPT ![w] = <<nil, nil>>]
  /\ UNCHANGED <<age, fld, runner, fibers, flag, handed, card, rest, steps, bad>>
Update(w) ==
  /\ Step(w)
  /\ \E s \in stk[Cur(w)] \cap Thunks, v \in stk[Cur(w)] \cup {nil} :
       /\ st[s] = "B" /\ runner[s] = Cur(w) /\ v # s
       /\ st' = [st EXCEPT ![s] = "I"] /\ runner' = [runner EXCEPT ![s] = nil]
       /\ fld' = [fld EXCEPT ![s] = v]
       /\ Cards(s, v)
       /\ LET ws == Named(s, st, place) IN   \* those that wait for it
          /\ place' = [f \in Fibers |-> IF f \in ws THEN "ready" ELSE place[f]]
          /\ flag' = IF marking /\ Bug # "wake_unflagged" THEN Flags(ws) ELSE flag
  /\ UNCHANGED <<age, stk, log, handed, rest, wpc, arg, bad>>

\* another fiber, which is ready, runs here: this one is ready, or parks where it has a name or waits for a
\* suspension
Parks(f) == \/ Names # {} /\ f = "p"
            \/ Shape = "waits" /\ \E s \in stk[f] \cap Thunks : st[s] = "B" /\ runner[s] # f
Switch(w) ==
  /\ Step(w)
  /\ LET f == Cur(w) IN
     \E g \in Fibers, how \in (IF Parks(f) THEN {"ready", "parked"} ELSE {"ready"}) :
       /\ place[g] = "ready"
       /\ place' = [place EXCEPT ![f] = how, ![g] = w]
       /\ flag' = IF Bug = "no_shade" /\ flag[g] = "due" THEN [flag EXCEPT ![g] = "done"] ELSE flag
  /\ UNCHANGED <<heap, stk, logs, rest, wpc, arg, bad>>
\* it takes its fiber's stack before it goes on, where nobody has
Takes(w) == wpc[w] = "go" /\ walk[w] = nil /\ marking /\ Walks(w, Cur(w))
\* a parked fiber is given a value and made ready
Wake(w) ==
  /\ Step(w)
  /\ \E n \in stk[Cur(w)] \cap Names, v \in stk[Cur(w)] :
       /\ place[Of(n)] = "parked"
       /\ Cardinality(stk[Of(n)] \cup {v}) <= Room
       /\ stk' = [stk EXCEPT ![Of(n)] = @ \cup {v}]
       /\ place' = [place EXCEPT ![Of(n)] = "ready"]
  /\ UNCHANGED <<heap, flag, logs, rest, wpc, arg, bad>>
Full(w) ==
  /\ Hands /\ marking /\ Goes(w) /\ log[w] # {}
  /\ handed' = handed \cup log[w] /\ log' = [log EXCEPT ![w] = {}]
  /\ UNCHANGED <<heap, fibers, flag, card, rest, worker, bad>>

Worker(w) ==
  \/ Load(w) \/ Drop(w) \/ Make(w) \/ Store1(w) \/ Store2(w) \/ Enter(w) \/ Black(w) \/ Update(w)
  \/ Switch(w) \/ Wake(w) \/ Full(w)
Own1(w) == Takes(w) \/ Slot(w) \/ Mark(w)

---- \* the stop

Stands ==
  /\ \A w \in Workers : wpc[w] \in {"go", "bh1"} \cup (IF Between THEN {"bh2"} ELSE {})
  /\ \A t \in Takers : mk[t] = nil

\* the minor collection: what of the nurseries is reached, by any stack or by an old object with its card marked
YoungNext(o) == IF age[o] = "young" /\ fld[o] # nil THEN {fld[o]} ELSE {}
RECURSIVE YoungClose(_)
YoungClose(S) == LET T == S \cup UNION {YoungNext(o) : o \in S} IN IF T = S THEN S ELSE YoungClose(T)
Kept == {o \in YoungClose(UNION {stk[f] : f \in Fibers} \cup ({fld[o] : o \in card} \ {nil})) : age[o] = "young"}

Stop(what) ==
  /\ Stands
  /\ what = "begin" => ~marking /\ begun < Cycles
  /\ LET stays == what = "begin" /\ Bug = "begin_young"   \* the nurseries left as they are
         kept == IF stays THEN {} ELSE Kept
         age1 == IF stays THEN age ELSE [o \in Obj |-> IF age[o] # "young" THEN age[o] ELSE IF o \in kept THEN "old" ELSE "free"]
         fld1 == [o \in Obj |-> IF age1[o] = "free" THEN nil ELSE fld[o]]
         said == (UNION {log[w] : w \in Workers} \cup (IF Bug = "log_kept" THEN {} ELSE handed))
         \* what the logs have, told young or not before anything moves
         found == IF marking /\ Bug # "end_log" THEN {o \in said : age[o] # "young"} \ marks ELSE {}
         marks1 == IF marking THEN marks \cup found \cup (IF Bug = "white_promotion" THEN {} ELSE kept) ELSE {}
         gray1 == gray \cup found
         free == {o \in Obj : age1[o] = "old" /\ o \notin marks1}
         \* the parked fibers that nothing reached
         gone == {f \in Fibers : place[f] = "parked" /\ flag[f] = "no"}
         ready == {f \in Fibers : place[f] \notin {"parked", "gone"}}
         atonce == IF Own = "stop" THEN {f \in Fibers : place[f] \in Workers} ELSE {}
         rooted == UNION {stk[f] : f \in atonce} IN
     /\ log' = [w \in Workers |-> {}]
     /\ handed' = IF Bug = "log_kept" THEN handed ELSE {}
     /\ card' = IF stays THEN card ELSE {}
     /\ CASE what = "minor" ->
             /\ age' = age1 /\ fld' = fld1 /\ marks' = marks1 /\ gray' = gray1
             /\ UNCHANGED <<stk, place, flag, marking, begun, snap, bad>>
          [] what = "begin" ->
             /\ age' = age1 /\ fld' = fld1
             /\ marking' = TRUE /\ begun' = begun + 1
             /\ marks' = {o \in rooted : age1[o] = "old"} /\ gray' = marks'
             /\ flag' = [f \in Fibers |-> IF f \in atonce THEN "done" ELSE IF f \in ready THEN "due" ELSE "no"]
             /\ snap' = Close(Roots(stk, place), age1, fld1, st, stk, place)
             /\ UNCHANGED <<stk, place, bad>>
          [] what = "end" ->
             /\ marking /\ gray1 = {}
             /\ Bug # "end_hand" => /\ \A m \in Markers : hand[m] = nil
                                    /\ \A t \in Takers : walk[t] = nil
             /\ Bug # "end_flag" => \A f \in Fibers : flag[f] \notin {"due", "taking"}
             /\ Bug = "log_kept" => handed = {}
             /\ age' = [o \in Obj |-> IF o \in free THEN "free" ELSE age1[o]]
             /\ fld' = [o \in Obj |-> IF o \in free THEN nil ELSE fld1[o]]
             /\ stk' = [f \in Fibers |-> IF f \in gone THEN {} ELSE stk[f]]
             /\ place' = [f \in Fibers |-> IF f \in gone THEN "gone" ELSE place[f]]
             /\ marking' = FALSE /\ marks' = {} /\ gray' = {} /\ flag' = [f \in Fibers |-> "no"]
             /\ bad' = IF snap \subseteq marks1 THEN bad ELSE "snapshot"
             /\ snap' = {} /\ UNCHANGED begun
  /\ IF what = "end"
     THEN hand' = [m \in Markers |-> nil] /\ walk' = [t \in Takers |-> nil] /\ left' = [t \in Takers |-> {}]
     ELSE UNCHANGED <<hand, walk, left>>
  /\ UNCHANGED <<st, runner, mk, word, worker>>

---- \* the whole

Next ==
  \/ \E w \in Workers : Worker(w) \/ Own1(w)
  \/ \E m \in Markers : Marker(m)
  \/ \E what \in {"minor", "begin", "end"} : Stop(what)
Spec == Init /\ [][Next]_vars
\* workers take their own stacks and end their stores; markers go on; the world is stopped again and again
FairSpec == Spec
        /\ WF_vars(\E w \in Workers : Own1(w) \/ Store2(w) \/ Black(w))
        /\ WF_vars(\E m \in Markers : Marker(m))
        /\ WF_vars(Stop("end")) /\ WF_vars(Stop("minor"))

---- \* what is to hold

TypeOK ==
  /\ \A o \in Obj : age[o] \in {"old", "young", "free"} /\ fld[o] \in Obj \cup {nil}
  /\ \A f \in Fibers : stk[f] \subseteq Obj /\ flag[f] \in {"no", "due", "taking", "done"}
  /\ \A w \in Workers : Cardinality({f \in Fibers : place[f] = w}) = 1
\* all that the cycle's start reached is marked at its end
SnapshotOK == bad # "snapshot"
\* what is reached is there, and so are the fibers that it names
NoDangling == \A o \in Live : /\ age[o] # "free"
                              /\ o \in Names \/ (Shape = "waits" /\ o \in Thunks) => \A f \in Fibers : place[f] # "gone"
\* nothing is marked but what is there
MarksOK == bad # "stale"
\* nobody walks the stack of a fiber that runs
WalkOK == \A m \in Markers : walk[m] # nil /\ place[walk[m]] \in Workers => ~Goes(place[walk[m]])
CycleEnds == marking ~> ~marking

\* states that must be there, or the model says nothing
NeverFreed == \A o \in Obj \ Young : age[o] # "free"
NeverBoth == Cardinality(Markers) < 2 \/ \E m \in Markers : mk[m] = nil
NeverWaits == \A w \in Workers : ~(marking /\ flag[Cur(w)] = "taking" /\ walk[w] = nil)
NeverHalf == ~(Stands /\ marking /\ \E m \in Markers : walk[m] # nil /\ left[m] # {})
NeverGone == \A f \in Fibers : place[f] # "gone"
NeverLogged == ~(/\ marking /\ gray = {} /\ \A m \in Markers : Idle(m)
                 /\ \E w \in Workers : \E o \in log[w] \cap snap : age[o] = "old" /\ o \notin marks)
=============================================================================
