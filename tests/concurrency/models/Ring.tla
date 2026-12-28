------------------------------- MODULE Ring -------------------------------
(* A worker asleep in its own ring (D19 and D24 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv, docs/testing.md, The protocol
   models). Park.tla has the search for work and one way out of a sleep, the
   token of who takes the sleeper off the bitmap. Here are the others, and the
   search is one step:

     a message    of who took it off the bitmap: it is a searcher, counted before it was sent;
                  of a thread that gave it something due before the time it sleeps until;
                  of who ends the program;
     a completion of an operation in its ring;
     the time     it sleeps until.

   Where the worker is still on the bitmap when it wakes it takes itself off, under the lock, BEFORE it hears what
   came: what it hears becomes tasks in its own queue, and the queues of who is on the bitmap are empty. It may
   have been taken off in the meantime: then it is a searcher, whatever woke it, and the message is still to come.

   What a worker hears between two tasks it pushes without a notify. When it has taken its next task and something is
   left in its queue it notifies, once: so one completion wakes one worker, the one whose ring has it.

   A queue has Room places. One that is full gives its older half to the injection queue: for a moment the half is in
   neither, and then the worker notifies, at once, since by the time it has its next task its own queue may be empty and say
   nothing of it. This is modelled where a worker hears; a running task's push that finds the queue full notifies anyway.

   A thread that gives a worker a time puts it in the worker's inbox and then, under the lock, looks whether the
   worker sleeps: until a later time, it gets a message; until an earlier one, nothing; not at all, it is told
   (`told`), and hears its inbox once more before it registers.

   There is no clock: a worker may wake "by the time" whenever it sleeps until one, and what is checked is that it
   never sleeps until a later time than the first it was given. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Workers,
          Ext,       \* a thread that is no worker: arms a time and, if Ends, ends the program
          MaxTasks,  \* tasks the running tasks make
          MaxIo,     \* operations they begin; each completion is a task
          MaxArms,   \* times that are given to a worker by another thread
          Room,      \* places in a worker's queue; more than there are tasks: none is ever full
          Ends,      \* BOOLEAN: the program is ended at some point
          Bug        \* "none" | "late_leave" | "not_counted" | "quiet_rest" | "quiet_spill" | "no_told" | "quiet_arm" |
                     \* "over_unseen"

ASSUME Ends \in BOOLEAN
ASSUME Bug \in {"none", "late_leave", "not_counted", "quiet_rest", "quiet_spill", "no_told", "quiet_arm", "over_unseen"}
ASSUME Room > 1

N == Cardinality(Workers)
Procs == Workers \cup {Ext}
None == "none"
Never == 3
Times == {1, 2}
Half == Room \div 2

VARIABLES
  queue,     \* [Workers -> Nat]
  inj,       \* Nat: the injection queue
  nsearch, sleepers, srch,        \* as in Park.tla; the word's sleeping half is the number of sleepers
  pc, target,
  msg,       \* [Workers -> BOOLEAN]: a message in its ring; it is kept until the worker sleeps
  io,        \* [Workers -> Nat]: operations begun
  comp,      \* [Workers -> Nat]: completions in its ring, not heard
  inbox,     \* [Workers -> SUBSET Times]: times given to it, not heard
  heap,      \* [Workers -> SUBSET Times]: times it knows of
  told,      \* [Workers -> BOOLEAN]
  until,     \* [Workers -> 1..Never]: under the lock: what it sleeps until, or a message was sent for
  slept,     \* [Workers -> 1..Never]: what its ring was given
  arm,       \* [Procs -> Times]: the time this thread gives to `target`
  over, tell,\* the program has ended; who is still to get a message of it
  ntasks, nio, narms

lockd == <<nsearch, sleepers, srch>>
ring == <<msg, io, comp>>
times == <<inbox, heap, told, until, slept, arm>>
ends == <<over, tell>>
counts == <<ntasks, nio, narms>>
vars == <<queue, inj, lockd, pc, target, ring, times, ends, counts>>

Init ==
  /\ queue = [w \in Workers |-> 0] /\ inj = 0
  /\ nsearch = 0 /\ sleepers = {} /\ srch = [w \in Workers |-> FALSE]
  /\ pc = [p \in Procs |-> IF p = Ext THEN "E0" ELSE "Run"]
  /\ target = [p \in Procs |-> None]
  /\ msg = [w \in Workers |-> FALSE] /\ io = [w \in Workers |-> 0] /\ comp = [w \in Workers |-> 0]
  /\ inbox = [w \in Workers |-> {}] /\ heap = [w \in Workers |-> {}] /\ told = [w \in Workers |-> FALSE]
  /\ until = [w \in Workers |-> Never] /\ slept = [w \in Workers |-> Never] /\ arm = [p \in Procs |-> 1]
  /\ over = FALSE /\ tell = {}
  /\ ntasks = 0 /\ nio = 0 /\ narms = 0

Resting(p) == IF p = Ext THEN "E0" ELSE "Run"      \* where a notify and an arming begin and end ...
After(p) == IF pc[p] \in {"SpillN", "SpillMsg"} THEN "Hear" ELSE Resting(p)      \* ... but for that of a spill
Goto(p, l) == pc' = [pc EXCEPT ![p] = l]
First(S) == IF S = {} THEN Never ELSE CHOOSE t \in S: \A u \in S: t <= u

-----------------------------------------------------------------------------
(* a notify, and a message; what of it is two steps without the lock is Park.tla's *)
Notify(p) ==
  /\ pc[p] \in {"N", "SpillN"}
  /\ IF nsearch = 0 /\ sleepers # {}
       THEN \E s \in sleepers:
              /\ sleepers' = sleepers \ {s} /\ nsearch' = 1
              /\ target' = [target EXCEPT ![p] = s] /\ Goto(p, IF pc[p] = "N" THEN "Msg" ELSE "SpillMsg")
       ELSE Goto(p, After(p)) /\ UNCHANGED <<sleepers, nsearch, target>>
  /\ UNCHANGED <<queue, inj, srch, ring, times, ends, counts>>

Msg(p) ==
  /\ pc[p] \in {"Msg", "SpillMsg"}
  /\ msg' = [msg EXCEPT ![target[p]] = TRUE]
  /\ target' = [target EXCEPT ![p] = None]
  /\ arm' = [arm EXCEPT ![p] = 1]
  /\ Goto(p, After(p))
  /\ UNCHANGED <<queue, inj, lockd, io, comp, inbox, heap, told, until, slept, ends, counts>>

-----------------------------------------------------------------------------
(* what a task does, none of it fair, and a thread that is no worker *)
Spawn(w) ==
  /\ pc[w] = "Run" /\ ntasks < MaxTasks /\ queue[w] < Room
  /\ ntasks' = ntasks + 1 /\ queue' = [queue EXCEPT ![w] = @ + 1]
  /\ Goto(w, "N")
  /\ UNCHANGED <<inj, lockd, target, ring, times, ends, nio, narms>>

Begin(w) ==
  /\ pc[w] = "Run" /\ nio < MaxIo
  /\ nio' = nio + 1 /\ io' = [io EXCEPT ![w] = @ + 1]
  /\ UNCHANGED <<queue, inj, lockd, pc, target, msg, comp, times, ends, ntasks, narms>>

Finish(w) == pc[w] = "Run" /\ Goto(w, "Top") /\ UNCHANGED <<queue, inj, lockd, target, ring, times, ends, counts>>

Complete(w) ==  \* the kernel
  /\ io[w] > 0
  /\ io' = [io EXCEPT ![w] = @ - 1] /\ comp' = [comp EXCEPT ![w] = @ + 1]
  /\ UNCHANGED <<queue, inj, lockd, pc, target, msg, times, ends, counts>>

Arm(p) ==  \* into the inbox ...
  /\ pc[p] = Resting(p) /\ narms < MaxArms
  /\ narms' = narms + 1
  /\ \E w \in Workers \ {p}, t \in Times:
       /\ inbox' = [inbox EXCEPT ![w] = @ \cup {t}]
       /\ target' = [target EXCEPT ![p] = w] /\ arm' = [arm EXCEPT ![p] = t]
  /\ Goto(p, "Arm")
  /\ UNCHANGED <<queue, inj, lockd, ring, heap, told, until, slept, ends, ntasks, nio>>

ArmLook(p) ==  \* ... and then the look at the worker, under the lock
  /\ pc[p] = "Arm"
  /\ LET w == target[p] IN
       IF w \in sleepers /\ arm[p] < until[w] /\ Bug # "quiet_arm"
         THEN until' = [until EXCEPT ![w] = arm[p]] /\ Goto(p, "Msg") /\ UNCHANGED <<target, told, arm>>
         ELSE /\ told' = [told EXCEPT ![w] = w \notin sleepers /\ Bug # "no_told"]
              /\ target' = [target EXCEPT ![p] = None] /\ arm' = [arm EXCEPT ![p] = 1]
              /\ Goto(p, Resting(p)) /\ UNCHANGED until
  /\ UNCHANGED <<queue, inj, lockd, ring, inbox, heap, slept, ends, counts>>

Over ==
  /\ Ends /\ ~over /\ pc[Ext] = "E0"
  /\ over' = TRUE /\ tell' = sleepers
  /\ UNCHANGED <<queue, inj, lockd, pc, target, ring, times, counts>>
Tell ==
  /\ \E w \in tell: msg' = [msg EXCEPT ![w] = TRUE] /\ tell' = tell \ {w}
  /\ UNCHANGED <<queue, inj, lockd, pc, target, io, comp, times, over, counts>>

-----------------------------------------------------------------------------
(* a worker *)
Top(w) ==  \* its own queue, or the injection queue, which has its turn before the other too
  /\ pc[w] = "Top"
  /\ IF over THEN Goto(w, "End") /\ UNCHANGED <<queue, inj>>
     ELSE \/ queue[w] > 0 /\ queue' = [queue EXCEPT ![w] = @ - 1] /\ Goto(w, "Took") /\ UNCHANGED inj
          \/ inj > 0 /\ inj' = inj - 1 /\ Goto(w, "Took") /\ UNCHANGED queue
          \/ queue[w] = 0 /\ inj = 0 /\ Goto(w, "Search") /\ UNCHANGED <<queue, inj>>
  /\ UNCHANGED <<lockd, target, ring, times, ends, counts>>

Took(w) ==  \* the last searcher hands on; who is none notifies for what it leaves behind
  /\ pc[w] = "Took"
  /\ srch' = [srch EXCEPT ![w] = FALSE]
  /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
  /\ Goto(w, IF (srch[w] /\ nsearch = 1) \/ (~srch[w] /\ queue[w] > 0 /\ Bug # "quiet_rest") THEN "N" ELSE "Run")
  /\ UNCHANGED <<queue, inj, sleepers, target, ring, times, ends, counts>>

Search(w) ==
  /\ pc[w] = "Search"
  /\ LET full == {v \in Workers \ sleepers: queue[v] > 0} IN
       IF ~srch[w] /\ 2 * nsearch >= N - Cardinality(sleepers)
         THEN Goto(w, "Park") /\ UNCHANGED <<queue, inj, srch, nsearch>>
         ELSE /\ srch' = [srch EXCEPT ![w] = TRUE]
              /\ nsearch' = IF srch[w] THEN nsearch ELSE nsearch + 1
              /\ \/ full = {} /\ inj = 0 /\ Goto(w, "Park") /\ UNCHANGED <<queue, inj>>
                 \/ \E v \in full: queue' = [queue EXCEPT ![v] = @ - 1] /\ Goto(w, "Took") /\ UNCHANGED inj
                 \/ inj > 0 /\ inj' = inj - 1 /\ Goto(w, "Took") /\ UNCHANGED queue
  /\ UNCHANGED <<sleepers, target, ring, times, ends, counts>>

Park(w) ==  \* under the lock
  /\ pc[w] = "Park"
  /\ IF over /\ Bug # "over_unseen" THEN Goto(w, "End") /\ UNCHANGED <<lockd, told, until, slept>>
     ELSE IF told[w] THEN told' = [told EXCEPT ![w] = FALSE] /\ Goto(w, "Hear") /\ UNCHANGED <<lockd, until, slept>>
     ELSE /\ sleepers' = sleepers \cup {w}
          /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
          /\ srch' = [srch EXCEPT ![w] = FALSE]
          /\ until' = [until EXCEPT ![w] = First(heap[w])]
          /\ slept' = [slept EXCEPT ![w] = First(heap[w])]
          /\ Goto(w, "Final") /\ UNCHANGED told
  /\ UNCHANGED <<queue, inj, target, ring, inbox, heap, arm, ends, counts>>

Awake(w) == until' = [until EXCEPT ![w] = Never] /\ slept' = [slept EXCEPT ![w] = Never]     \* they say nothing any more
Leave(w, as) ==
  /\ sleepers' = sleepers \ {w} /\ srch' = [srch EXCEPT ![w] = as]
  /\ nsearch' = IF as THEN nsearch + 1 ELSE nsearch

Final(w) ==
  /\ pc[w] = "Final"
  /\ IF w \notin sleepers THEN srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "Top") /\ UNCHANGED <<sleepers, nsearch>>
     ELSE IF nsearch = 0 /\ (inj > 0 \/ \E v \in Workers \ sleepers: queue[v] > 0) THEN Leave(w, TRUE) /\ Goto(w, "Top")
     ELSE Goto(w, "Sleep") /\ UNCHANGED lockd
  /\ IF pc'[w] = "Sleep" THEN UNCHANGED <<until, slept>> ELSE Awake(w)
  /\ UNCHANGED <<queue, inj, target, ring, inbox, heap, told, arm, ends, counts>>

Sleep(w) ==
  /\ pc[w] = "Sleep"
  /\ msg[w] \/ comp[w] > 0 \/ slept[w] # Never
  /\ msg' = [msg EXCEPT ![w] = FALSE]
  /\ Goto(w, IF Bug = "late_leave" THEN "Hear" ELSE "Woke")
  /\ UNCHANGED <<queue, inj, lockd, target, io, comp, times, ends, counts>>

Woke(w) ==  \* under the lock
  /\ pc[w] = "Woke"
  /\ told' = [told EXCEPT ![w] = FALSE]
  /\ Awake(w)
  /\ IF w \in sleepers THEN Leave(w, FALSE)
     ELSE srch' = [srch EXCEPT ![w] = Bug # "not_counted"] /\ UNCHANGED <<sleepers, nsearch>>
  /\ Goto(w, IF Bug = "late_leave" THEN "Top" ELSE "Hear")
  /\ UNCHANGED <<queue, inj, target, ring, inbox, heap, arm, ends, counts>>

Hear(w) ==  \* one thing at a time; what it hears of is due or not: there is no clock
  /\ pc[w] = "Hear"
  /\ \/ /\ comp[w] > 0 /\ queue[w] < Room
        /\ comp' = [comp EXCEPT ![w] = @ - 1] /\ queue' = [queue EXCEPT ![w] = @ + 1]
        /\ UNCHANGED <<pc, inbox, heap>>
     \/ /\ inbox[w] # {}
        /\ heap' = [heap EXCEPT ![w] = @ \cup inbox[w]] /\ inbox' = [inbox EXCEPT ![w] = {}]
        /\ UNCHANGED <<pc, comp, queue>>
     \/ /\ inbox[w] = {} /\ heap[w] # {} /\ queue[w] < Room
        /\ heap' = [heap EXCEPT ![w] = @ \ {First(@)}] /\ queue' = [queue EXCEPT ![w] = @ + 1]
        /\ UNCHANGED <<pc, comp, inbox>>
     \/ /\ queue[w] = Room /\ (comp[w] > 0 \/ heap[w] # {})
        /\ queue' = [queue EXCEPT ![w] = @ - Half] /\ Goto(w, "Spill")
        /\ UNCHANGED <<comp, inbox, heap>>
     \/ /\ comp[w] = 0 /\ inbox[w] = {}
        /\ Goto(w, IF Bug = "late_leave" /\ w \in sleepers THEN "Woke" ELSE "Top")
        /\ UNCHANGED <<queue, comp, inbox, heap>>
  /\ UNCHANGED <<inj, lockd, target, msg, io, told, until, slept, arm, ends, counts>>

Spill(w) ==  \* the half was in neither queue until now
  /\ pc[w] = "Spill"
  /\ inj' = inj + Half
  /\ Goto(w, IF Bug = "quiet_spill" THEN "Hear" ELSE "SpillN")
  /\ UNCHANGED <<queue, lockd, target, ring, times, ends, counts>>

Sched(w) == Top(w) \/ Took(w) \/ Search(w) \/ Park(w) \/ Final(w) \/ Sleep(w) \/ Woke(w) \/ Hear(w) \/ Spill(w)
Next == \/ \E w \in Workers: Sched(w) \/ Spawn(w) \/ Begin(w) \/ Finish(w) \/ Complete(w)
        \/ \E p \in Procs: Notify(p) \/ Msg(p) \/ Arm(p) \/ ArmLook(p)
        \/ Over \/ Tell
Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------
(* properties *)
TypeOK ==
  /\ queue \in [Workers -> 0..Room] /\ inj \in 0..(MaxTasks + MaxIo + MaxArms)
  /\ nsearch \in 0..N /\ sleepers \subseteq Workers /\ srch \in [Workers -> BOOLEAN]
  /\ \A p \in Procs: pc[p] \in {"E0", "N", "Msg", "Arm", "Run", "Top", "Took", "Search", "Park", "Final", "Sleep",
                                "Woke", "Hear", "Spill", "SpillN", "SpillMsg", "End"}
  /\ msg \in [Workers -> BOOLEAN] /\ told \in [Workers -> BOOLEAN] /\ tell \subseteq Workers
  /\ \A w \in Workers: inbox[w] \subseteq Times /\ heap[w] \subseteq Times /\ until[w] \in 1..Never

OnParkPath(w) == pc[w] \in {"Final", "Sleep", "Woke"}
CountsOK == nsearch = Cardinality({w \in Workers: srch[w]}) + Cardinality({w \in Workers: OnParkPath(w) /\ w \notin sleepers})
SleepersEmpty == \A w \in sleepers: queue[w] = 0

\* asleep, with nothing in its ring and nothing on its way to it
Asleep(w) == /\ pc[w] = "Sleep" /\ ~msg[w] /\ comp[w] = 0 /\ w \notin tell
             /\ ~\E p \in Procs: target[p] = w

\* no state where a task waits and every worker sleeps or is in a task that may never end
NoStranding ==
  ~ ( /\ inj > 0 \/ \E w \in Workers: queue[w] > 0
      /\ \E w \in Workers: Asleep(w)
      /\ \A w \in Workers: Asleep(w) \/ pc[w] = "Run"
      /\ pc[Ext] = "E0" )

\* no worker sleeps until a later time than the first it was given
TimesKept == \A w \in Workers: Asleep(w) => slept[w] <= First(inbox[w] \cup heap[w])

\* who sleeps when the program has ended sleeps for good
EndsAll == over /\ tell = {} => \A w \in Workers: ~Asleep(w)

\* targets that must be REACHABLE (checked by asking TLC to refute their negations): a worker that its own completion
\* woke has been taken off the bitmap in the meantime; a worker is given an earlier time while it sleeps; every
\* worker sleeps with an operation begun, a time to come and nothing to do; all have ended; half of a queue is on its way
\* to the injection queue, the queue it comes from is empty, and the other workers sleep
NoBoth == ~\E w \in Workers: pc[w] = "Woke" /\ w \notin sleepers /\ comp[w] > 0 /\ \E p \in Procs: pc[p] = "Msg" /\ target[p] = w
NoSooner == ~\E w \in Workers: pc[w] = "Sleep" /\ until[w] < slept[w] /\ slept[w] # Never
NoRest == ~(\A w \in Workers: Asleep(w) /\ queue[w] = 0) \/ ~(\E w \in Workers: io[w] > 0) \/ ~(\E w \in Workers: slept[w] = 1)
NoEnd == \E w \in Workers: pc[w] # "End"
NoHalf == ~\E w \in Workers: pc[w] = "Spill" /\ queue[w] = 0 /\ \A v \in Workers \ {w}: Asleep(v)

Sym == Permutations(Workers)
=============================================================================
