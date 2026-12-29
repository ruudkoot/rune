------------------------------- MODULE Park -------------------------------
(* Parking and waking of workers with throttled searching (D18 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv, docs/testing.md, The protocol
   models). The rule of the runtime (runtime/scheduler.c) is Proto = "allcheck"
   with Lifo = "go", Later = "seen", Batch = TRUE and Watch = TRUE.

   The protocol is Tokio's (tokio/src/runtime/scheduler/multi_thread/idle.rs and worker.rs) which is
   Go's (runtime/proc.go:59-120, "Worker thread parking/unparking") with the counters in one atomic word:

     submit:   push the task;  THEN  if nsearch = 0 and somebody sleeps: wake one (it wakes as a searcher)
     searcher: looks at every queue; finds a task: leaves the searching state, and if it was the LAST
               searcher wakes another worker (the hand-on); finds none: registers as a sleeper, leaves
               the searching state, and looks at every queue ONCE MORE (the final look; who makes it is
               Proto's question). Where one is not empty and nobody searches it takes itself off the
               sleepers and searches again; else it sleeps on its own token.
     throttle: a worker becomes a searcher only while the searchers are fewer than half of the workers
               that do not sleep.

   What is atomic here and why: every step below is one atomic read-modify-write of the counter word
   (nsearch and nsleep, SeqCst), one write of the bitmap of the sleepers, or one operation on one queue
   (a push, a pop, one steal attempt on ONE victim). The word's nsleep and the bitmap change under one
   lock, but both are read without it, so the steps between which one has changed and the other has not
   are here (Locked). A task that is moved from one queue to another is in none of them in between: the
   labels SOld, YPush, BPush, HPush. A scan over the victims is NOT atomic: one victim per step, in any
   order. The interleaving semantics is sequential consistency: the store-buffer question (push; read
   nsearch against decrement nsearch; read queues) is ../litmus/SB-park.*, and GenMC asks it of the C.

   What wakes a worker beside a message of another's, a completion in its own ring or a time, and a time
   that another worker arms for it, is Ring.tla's.

   THE WATCH (Watch = TRUE; D18, Changed on 2026-12-29). A task in a slot is mostly run by its own worker before
   another has woken, so a fill of an empty slot tells nobody while one of the sleepers WATCHES: that one
   sleeps for a time at most (Timeout, which is fair: that is the bound), and is then a searcher, in the same
   step in which the word says that nobody watches. The last look before a sleep passes over what is in a slot
   for as long as somebody watches. A search passes a slot's task by at its first look and takes it at its
   second if it is the same (seen: `young` of the runtime). And the last searcher that finds a task looks, after
   it has left the searchers, whether there is anything for another before it wakes one. Whether a worker
   that goes to sleep watches, where none does, is left open here: the runtime has one give up after some looks
   at which nothing was done, and whatever is chosen may strand no task.

   A task may run forever: Finish is not fair. That is what makes "stranded" meaningful: a task in the
   queue of a worker that never comes back for it must be taken by somebody else if anybody sleeps. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Workers,   \* the worker threads
          Ext,       \* a thread that is no worker (the blocking pool, a foreign thread): submits to the inject queue
          MaxTasks,  \* tasks ever created (bounds the model)
          ExtTasks,  \* how many of those the external thread submits
          Proto,     \* "tokio": as Tokio 1.54.1 has it: only the last SEARCHER makes the final look.
                     \* "allcheck": every worker that registers as a sleeper makes the final look.
                     \* "go": Go's needspinning (proc.go:3625-3629, :3647-3672, :7476-7495): a notify that finds
                     \*       nobody to wake leaves a flag, and a worker about to register as a sleeper that
                     \*       finds the flag becomes a searcher instead.
          Lifo,      \* "off": no LIFO slot.  "tokio": a slot that is not stealable and whose fill wakes nobody
                     \* (worker.rs:1380-1397).  "go": a slot that is stealable and whose fill wakes (runnext, ready())
          Later,     \* the first-in first-out queue of a worker, for its tasks that gave up their turn. "off": no
                     \* task yields. "seen": thieves and the final look see it. "hidden": its owner alone does
          Batch,     \* BOOLEAN: more than one task is taken from the inject queue and from a victim with several
          Watch,     \* BOOLEAN: a sleeper may watch, a searcher looks at a slot twice, and the hand-on looks first
          Bug        \* "none" | "no_final_check" | "no_handoff" | "check_before_push" | "no_permit" | "quiet_batch"
                     \* | "quiet_yield" | "early_look" | "blind_rest" | "kept_watch" | "always_young"

ASSUME Proto \in {"tokio", "allcheck", "go"}
ASSUME Lifo \in {"off", "tokio", "go"}
ASSUME Later \in {"off", "seen", "hidden"}
ASSUME Batch \in BOOLEAN /\ Watch \in BOOLEAN /\ (Watch => Proto = "allcheck" /\ Lifo = "go" /\ Later # "hidden")
ASSUME Bug \in {"none", "no_final_check", "no_handoff", "check_before_push", "no_permit", "quiet_batch", "quiet_yield",
               "early_look", "blind_rest", "kept_watch", "always_young"}

N == Cardinality(Workers)
Procs == Workers \cup {Ext}
None == "none"

VARIABLES
  local,     \* [Workers -> Nat]: tasks in the worker's deque
  slot,      \* [Workers -> 0..1]: the LIFO slot
  later,     \* [Workers -> Nat]: tasks of the worker that gave up their turn
  inject,    \* Nat: the global queue
  nsearch,   \* the counter word's searching half
  nsleep,    \* and its sleeping half
  sleepers,  \* workers registered as sleeping: the bitmap
  permit,    \* [Workers -> BOOLEAN]: the parker's token: an unpark before the park is not lost
  pc,        \* [Procs -> STRING]
  srch,      \* [Workers -> BOOLEAN]: the worker's own is_searching
  scan,      \* [Workers -> SUBSET Workers]: victims not yet looked at in this scan; at Half: the victim
  ret,       \* [Procs -> STRING]: where the notify in progress returns to
  target,    \* [Procs -> Workers \cup {None}]: the sleeper a notify took off the list and will unpark
  chk,       \* [Procs -> BOOLEAN]: (Bug = check_before_push) the answer read before the push
  watcher,   \* the sleeper that watches, or None: under the lock, and whether there is one in the counter word too
  timed,     \* the workers whose present sleep, or the one they are about to begin, ends by itself
  tells,     \* [Procs -> {"slot", "more"}]: what the notify in progress is about; at Hands: what was found so far
  round,     \* [Workers -> 1..2]: which look of its search a worker is at
  seen,      \* [Workers -> SUBSET Workers]: who has seen this task in the worker's slot at the first look of its search
  needspin,  \* BOOLEAN: (Proto = go) a notify found work and nobody to wake
  created    \* tasks created so far

queues == <<local, slot, later, inject>>
word == <<nsearch, nsleep>>
watch == <<watcher, timed, tells, round, seen>>
vars == <<queues, word, sleepers, permit, pc, srch, scan, ret, target, chk, watch, needspin, created>>

Init ==
  /\ local = [w \in Workers |-> 0]
  /\ slot = [w \in Workers |-> 0]
  /\ later = [w \in Workers |-> 0]
  /\ inject = 0
  /\ nsearch = 0
  /\ nsleep = 0
  /\ sleepers = {}
  /\ permit = [w \in Workers |-> FALSE]
  /\ pc = [p \in Procs |-> IF p = Ext THEN "E0" ELSE "Top"]
  /\ srch = [w \in Workers |-> FALSE]
  /\ scan = [w \in Workers |-> {}]
  /\ ret = [p \in Procs |-> None]
  /\ target = [p \in Procs |-> None]
  /\ chk = [p \in Procs |-> FALSE]
  /\ watcher = None
  /\ timed = {}
  /\ tells = [p \in Procs |-> "more"]
  /\ round = [w \in Workers |-> 1]
  /\ seen = [w \in Workers |-> {}]
  /\ needspin = FALSE
  /\ created = 0

ShouldWake == nsearch = 0 /\ nsleep > 0       \* notify_should_wakeup, idle.rs:155-161

Goto(p, l) == pc' = [pc EXCEPT ![p] = l]
Call(p, back) == /\ pc' = [pc EXCEPT ![p] = "N1"]
                 /\ ret' = [ret EXCEPT ![p] = back]
Told(p, what) == tells' = [tells EXCEPT ![p] = what]       \* "more" wherever nothing else is said
Return(p) == Goto(p, ret[p]) /\ Told(p, "more")
\* who is told of what p has put: not one more where a sleeper watches and it is in a slot
Wakes(p) == ShouldWake /\ ~(watcher # None /\ tells[p] = "slot")

\* who is between the two writes of the idle lock's
Locked == \E p \in Procs: pc[p] \in {"N2b", "Park2"}

-----------------------------------------------------------------------------
(* notify_parked_local / worker_to_notify (idle.rs:52-84), any thread p *)

N1(p) ==  \* the unlocked look at the counter word
  /\ pc[p] = "N1"
  /\ IF Wakes(p) \/ (Proto = "go" /\ nsearch = 0) THEN Goto(p, "N2") /\ UNCHANGED tells ELSE Return(p)
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, watcher, timed, round, seen, needspin, created>>

N2(p) ==  \* under the lock: look again, count one sleeper as a searcher, who is the watcher no more if it was
  /\ pc[p] = "N2"
  /\ ~Locked
  /\ IF Wakes(p)
       THEN \E s \in sleepers:
            /\ target' = [target EXCEPT ![p] = s]
            /\ watcher' = IF s # watcher THEN watcher ELSE IF Bug = "kept_watch" THEN "nobody" ELSE None
            /\ nsearch' = 1
            /\ nsleep' = nsleep - 1
            /\ Goto(p, "N2b")
            /\ UNCHANGED <<needspin, tells>>
       ELSE /\ Return(p)
            /\ needspin' = (needspin \/ (Proto = "go" /\ nsearch = 0))   \* pidlegetSpinning found no idle P
            /\ UNCHANGED <<word, target, watcher>>
  /\ UNCHANGED <<queues, sleepers, permit, srch, scan, ret, chk, timed, round, seen, created>>

N2b(p) ==  \* take it off the bitmap, and leave the lock
  /\ pc[p] = "N2b"
  /\ sleepers' = sleepers \ {target[p]}
  /\ Goto(p, "N3")
  /\ UNCHANGED <<queues, word, permit, srch, scan, ret, target, chk, watch, needspin, created>>

N3(p) ==  \* unpark it: its token is set whether or not it sleeps yet
  /\ pc[p] = "N3"
  /\ LET s == target[p] IN
       permit' = [permit EXCEPT ![s] =
                    IF Bug = "no_permit" THEN (permit[s] \/ pc[s] = "Sleep") ELSE TRUE]
       \* no_permit: a bare signal, lost unless the sleeper already waits
  /\ target' = [target EXCEPT ![p] = None]
  /\ Return(p)
  /\ UNCHANGED <<queues, word, sleepers, srch, scan, ret, chk, watcher, timed, round, seen, needspin, created>>

-----------------------------------------------------------------------------
(* the external submitter: push_remote_task; notify_parked_remote (worker.rs:1341-1361) *)

ExtSubmit ==
  /\ pc[Ext] = "E0"
  /\ created < ExtTasks
  /\ created' = created + 1
  /\ IF Bug = "check_before_push"
       THEN /\ chk' = [chk EXCEPT ![Ext] = ShouldWake]     \* the look first ...
            /\ Goto(Ext, "EPush")
            /\ UNCHANGED <<inject, ret>>
       ELSE /\ inject' = inject + 1
            /\ Call(Ext, "E0")
            /\ UNCHANGED chk
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, target, watch, needspin>>

ExtPush ==  \* ... the push after it
  /\ pc[Ext] = "EPush"
  /\ inject' = inject + 1
  /\ IF chk[Ext] THEN /\ Goto(Ext, "N2") /\ ret' = [ret EXCEPT ![Ext] = "E0"]
                 ELSE /\ Goto(Ext, "E0") /\ UNCHANGED ret
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, target, chk, watch, needspin, created>>

-----------------------------------------------------------------------------
(* a worker *)

\* the next task of the worker's own queues and the inject queue, in ANY order, since the turns of justice and the
\* bound of the slot change it (next_task: worker.rs:1078-1143); a worker looks at the inject queue whether or not
\* it may become a searcher (Go: findRunnable, the same). `one`: where it goes on, with the task in hand
TakeOwn(w, one) ==
  \/ /\ slot[w] = 1 /\ slot' = [slot EXCEPT ![w] = 0] /\ seen' = [seen EXCEPT ![w] = {}]
     /\ UNCHANGED <<local, later, inject>> /\ Goto(w, one)
  \/ /\ local[w] > 0 /\ local' = [local EXCEPT ![w] = @ - 1] /\ UNCHANGED <<slot, later, inject, seen>> /\ Goto(w, one)
  \/ /\ later[w] > 0 /\ later' = [later EXCEPT ![w] = @ - 1] /\ UNCHANGED <<slot, local, inject, seen>> /\ Goto(w, one)
  \/ /\ inject > 0
     /\ UNCHANGED <<slot, local, later, seen>>
     /\ IF Batch /\ inject > 1 /\ one = "StartRun"
          THEN inject' = inject - 2 /\ Goto(w, "BPush")         \* one to run and one for the own queue
          ELSE inject' = inject - 1 /\ Goto(w, one)
NoOwn(w) == slot[w] = 0 /\ local[w] = 0 /\ later[w] = 0 /\ inject = 0

Top(w) ==
  /\ pc[w] = "Top"
  /\ \/ TakeOwn(w, "StartRun")
     \/ NoOwn(w) /\ UNCHANGED <<queues, seen>> /\ Goto(w, "TrySearch")
  /\ UNCHANGED <<word, sleepers, permit, srch, scan, ret, target, chk, watcher, timed, tells, round, needspin, created>>

BPush(w) ==  \* the rest of a batch of the inject queue: it was seen by nobody on its way, so it notifies
  /\ pc[w] = "BPush"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ IF Bug = "quiet_batch" THEN /\ Goto(w, "StartRun") /\ UNCHANGED ret ELSE Call(w, "StartRun")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, target, chk, watch, needspin, created>>

StartRun(w) ==  \* run_task: transition_from_searching; the last searcher hands on (worker.rs:672-676, :1488-1497)
  /\ pc[w] = "StartRun"
  /\ IF ~srch[w] THEN Goto(w, "Run") /\ UNCHANGED <<srch, nsearch, scan, ret>>
     ELSE IF Bug = "early_look" /\ nsearch = 1
       THEN Goto(w, "Hands") /\ scan' = [scan EXCEPT ![w] = Workers] /\ UNCHANGED <<srch, nsearch, ret>>
     ELSE /\ srch' = [srch EXCEPT ![w] = FALSE]
          /\ nsearch' = nsearch - 1
          /\ IF nsearch # 1 \/ Bug = "no_handoff" THEN Goto(w, "Run") /\ UNCHANGED <<scan, ret>>
             ELSE IF ~Watch THEN Call(w, "Run") /\ UNCHANGED scan
             ELSE /\ IF nsleep = 0 THEN Goto(w, "Run") /\ UNCHANGED scan
                                   ELSE Goto(w, "Hands") /\ scan' = [scan EXCEPT ![w] = Workers]
                  /\ UNCHANGED ret
  /\ UNCHANGED <<queues, nsleep, sleepers, permit, target, chk, watch, needspin, created>>

\* what is in v's queues for another, but the slot
Behind(v) == local[v] > 0 \/ (Later = "seen" /\ later[v] > 0)

Hands(w) ==  \* it was the last: whether there is anything for one more, a worker per step, its own queues too
  /\ pc[w] = "Hands"
  /\ \E v \in scan[w]:
       IF v \notin sleepers /\ Behind(v)
         THEN scan' = [scan EXCEPT ![w] = {}] /\ Told(w, "more") /\ Goto(w, "HandsN")
         ELSE /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
              /\ Told(w, IF v \notin sleepers /\ slot[v] = 1 THEN "slot" ELSE IF scan[w] = Workers THEN "none" ELSE tells[w])
              /\ Goto(w, IF scan[w] = {v} THEN "HandsInj" ELSE "Hands")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, ret, target, chk, watcher, timed, round, seen, needspin, created>>

HandsInj(w) ==
  /\ pc[w] = "HandsInj"
  /\ IF inject > 0 THEN Told(w, "more") /\ Goto(w, "HandsN") ELSE UNCHANGED tells /\ Goto(w, "HandsN")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, watcher, timed, round, seen, needspin, created>>

HandsN(w) ==
  /\ pc[w] = "HandsN"
  /\ srch' = [srch EXCEPT ![w] = FALSE]                    \* early_look: only now does it leave the searchers
  /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
  /\ IF tells[w] = "none" THEN Told(w, "more") /\ Goto(w, "Run") /\ UNCHANGED ret
                          ELSE UNCHANGED tells /\ Call(w, "Run")
  /\ UNCHANGED <<queues, nsleep, sleepers, permit, scan, target, chk, watcher, timed, round, seen, needspin, created>>

\* the push of a spawned task and whether it notifies (schedule_local, worker.rs:1373-1405); the task that the
\* slot held goes to the deque, a step later
PushNotifies(w) == Lifo # "tokio" \/ slot[w] = 1
PushLocal(w, wake, back) ==
  IF Lifo = "off"
    THEN /\ local' = [local EXCEPT ![w] = @ + 1] /\ UNCHANGED <<slot, tells, seen>>
         /\ pc' = [pc EXCEPT ![w] = wake] /\ ret' = [ret EXCEPT ![w] = back]
    ELSE /\ slot' = [slot EXCEPT ![w] = 1] /\ UNCHANGED local
         /\ seen' = [seen EXCEPT ![w] = {}]                 \* another task: nobody has seen it there
         /\ Told(w, IF Watch /\ slot[w] = 0 THEN "slot" ELSE "more")
         /\ pc' = [pc EXCEPT ![w] = IF slot[w] = 1 THEN "SOld" ELSE IF PushNotifies(w) THEN wake ELSE back]
         /\ ret' = [ret EXCEPT ![w] = back]

Spawn(w) ==  \* the running task makes another runnable
  /\ pc[w] = "Run"
  /\ created < MaxTasks
  /\ created' = created + 1
  /\ IF Bug = "check_before_push"
       THEN /\ chk' = [chk EXCEPT ![w] = ShouldWake /\ PushNotifies(w)]
            /\ Goto(w, "SPush")
            /\ UNCHANGED <<local, slot, ret, tells, seen>>
       ELSE /\ PushLocal(w, "N1", "Run")
            /\ UNCHANGED chk
  /\ UNCHANGED <<later, inject, word, sleepers, permit, srch, scan, target, watcher, timed, round, needspin>>

SpawnPush(w) ==
  /\ pc[w] = "SPush"
  /\ PushLocal(w, IF chk[w] THEN "N2" ELSE "Run", "Run")
  /\ UNCHANGED <<later, inject, word, sleepers, permit, srch, scan, target, chk, watcher, timed, round, needspin, created>>

SOld(w) ==
  /\ pc[w] = "SOld"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ Goto(w, IF Bug # "check_before_push" THEN "N1" ELSE IF chk[w] THEN "N2" ELSE "Run")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

Finish(w) ==  \* the task ends or parks; NOT fair: it may run forever
  /\ pc[w] = "Run"
  /\ Goto(w, "Top")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

Yield(w) ==  \* the task gives up its turn: the worker takes another, if it has one, and puts it behind. Not fair
  /\ pc[w] = "Run"
  /\ Later # "off"
  /\ TakeOwn(w, "YPush")
  /\ UNCHANGED <<word, sleepers, permit, srch, scan, ret, target, chk, watcher, timed, tells, round, needspin, created>>

YPush(w) ==
  /\ pc[w] = "YPush"
  /\ later' = [later EXCEPT ![w] = @ + 1]
  /\ IF Bug = "quiet_yield" THEN /\ Goto(w, "Run") /\ UNCHANGED ret ELSE Call(w, "Run")
  /\ UNCHANGED <<slot, local, inject, word, sleepers, permit, srch, scan, target, chk, watch, needspin, created>>

Throttled == 2 * nsearch >= N - nsleep

TrySearch(w) ==  \* transition_to_searching, throttled to half of those that do not sleep (idle.rs:109-120; proc.go:3408)
  /\ pc[w] = "TrySearch"
  /\ IF srch[w]
       THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Steal") /\ UNCHANGED <<nsearch, srch>>
       ELSE IF Throttled
         THEN /\ Goto(w, "Park") /\ UNCHANGED <<nsearch, srch, scan>>
         ELSE /\ nsearch' = nsearch + 1
              /\ srch' = [srch EXCEPT ![w] = TRUE]
              /\ scan' = [scan EXCEPT ![w] = Workers \ {w}]
              /\ Goto(w, "Steal")
  /\ needspin' = (needspin /\ ~srch[w] /\ Throttled)   \* becomeSpinning clears it (proc.go:1089)
  /\ UNCHANGED <<queues, nsleep, sleepers, permit, ret, target, chk, watch, created>>

\* what another worker sees of v's queues
Seen(v) == \/ local[v] > 0
           \/ Lifo = "go" /\ slot[v] = 1
           \/ Later = "seen" /\ later[v] > 0

Steal(w) ==  \* one victim per step, in any order (worker.rs:1155-1183); a sleeper's queues are not looked at
  /\ pc[w] = "Steal"
  /\ \E v \in scan[w]:
       LET young == Watch /\ ~(round[w] = 2 /\ w \in seen[v] /\ Bug # "always_young")
           passed == IF round[w] = 1 /\ v \notin sleepers /\ slot[v] = 1 THEN [seen EXCEPT ![v] = @ \cup {w}] ELSE seen
           last == scan[w] = {v}
           again == Watch /\ round[w] = 1 /\ \E x \in Workers: w \in passed[x]
           ends == round' = [round EXCEPT ![w] = 1] /\ seen' = [x \in Workers |-> seen[x] \ {w}] IN
       IF v \in sleepers \/ ~Seen(v) \/ (~Behind(v) /\ young)
         THEN /\ UNCHANGED <<local, slot, later>>
              /\ IF ~last THEN /\ scan' = [scan EXCEPT ![w] = @ \ {v}] /\ Goto(w, "Steal")
                              /\ seen' = (IF Watch THEN passed ELSE seen) /\ UNCHANGED round
                 ELSE IF again THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Steal")
                                    /\ seen' = passed /\ round' = [round EXCEPT ![w] = 2]
                 ELSE scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "ChkInject") /\ ends
         ELSE IF local[v] > 0
           THEN /\ local' = [local EXCEPT ![v] = @ - 1] /\ UNCHANGED <<slot, later>> /\ ends
                /\ IF Batch /\ local[v] > 1
                     THEN scan' = [scan EXCEPT ![w] = {v}] /\ Goto(w, "Half")
                     ELSE scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun")
           ELSE /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun") /\ UNCHANGED local
                /\ IF Later = "seen" /\ later[v] > 0
                     THEN later' = [later EXCEPT ![v] = @ - 1] /\ UNCHANGED slot /\ ends
                     ELSE /\ slot' = [slot EXCEPT ![v] = 0] /\ UNCHANGED later
                          /\ round' = [round EXCEPT ![w] = 1]
                          /\ seen' = [x \in Workers |-> IF x = v THEN {} ELSE seen[x] \ {w}]
  /\ UNCHANGED <<inject, word, sleepers, permit, srch, ret, target, chk, watcher, timed, tells, needspin, created>>

Half(w) ==  \* a second task of the same victim, if it is still there ...
  /\ pc[w] = "Half"
  /\ LET v == CHOOSE v \in scan[w]: TRUE IN
       IF local[v] > 0 THEN local' = [local EXCEPT ![v] = @ - 1] /\ Goto(w, "HPush")
                       ELSE UNCHANGED local /\ Goto(w, "StartRun")
  /\ scan' = [scan EXCEPT ![w] = {}]
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, ret, target, chk, watch, needspin, created>>

HPush(w) ==  \* ... goes to the thief's own queue. It notifies nobody: the thief is still counted as a searcher
  /\ pc[w] = "HPush"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ Goto(w, "StartRun")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

ChkInject(w) ==
  /\ pc[w] = "ChkInject"
  /\ IF inject > 0 THEN /\ inject' = inject - 1 /\ Goto(w, "StartRun")
                   ELSE /\ UNCHANGED inject /\ Goto(w, "Park")
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

Park(w) ==  \* transition_worker_to_parked, under the lock (idle.rs:86-107; worker.rs:1218-1242): the bitmap ...
  /\ pc[w] = "Park"
  /\ ~Locked
  /\ IF Proto = "go" /\ ~srch[w] /\ needspin
       THEN \* a notify found nobody: search on its behalf instead of sleeping (proc.go:3625-3629)
            /\ needspin' = FALSE
            /\ nsearch' = nsearch + 1
            /\ srch' = [srch EXCEPT ![w] = TRUE]
            /\ Goto(w, "TrySearch")
            /\ UNCHANGED sleepers
       ELSE /\ sleepers' = sleepers \cup {w}
            /\ Goto(w, "Park2")
            /\ UNCHANGED <<needspin, nsearch, srch>>
  /\ UNCHANGED <<queues, nsleep, scan, permit, ret, target, chk, watch, created>>

Park2(w) ==  \* ... and the word, in one write of it; with it, that the worker watches, where no other does and one is at work
  /\ pc[w] = "Park2"
  /\ nsleep' = nsleep + 1
  /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
  /\ srch' = [srch EXCEPT ![w] = FALSE]
  /\ \/ UNCHANGED <<watcher, timed>>
     \/ Watch /\ watcher = None /\ nsleep + 1 < N /\ watcher' = w /\ timed' = timed \cup {w}
  /\ IF /\ Bug # "no_final_check"
        /\ \/ srch[w] /\ nsearch = 1                  \* the last searcher
           \/ srch[w] /\ Proto = "go"                  \* Go: every searcher (golang.org/issue/43997)
           \/ Proto = "allcheck"                       \* every worker
       THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Final")
            /\ Told(w, IF watcher' # None \/ Bug = "blind_rest" THEN "more" ELSE "slot")   \* what the look is for
       ELSE /\ UNCHANGED <<scan, tells>> /\ Goto(w, "Sleep")
  /\ UNCHANGED <<queues, sleepers, permit, ret, target, chk, round, seen, needspin, created>>

Final(w) ==  \* notify_if_work_pending: every queue once more, one per step (worker.rs:1471-1483)
  /\ pc[w] = "Final"
  /\ \E v \in scan[w]:
       IF v \notin sleepers /\ (Behind(v) \/ (tells[w] = "slot" /\ Seen(v)))
         THEN /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "Found") /\ Told(w, "more")
         ELSE /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
              /\ Goto(w, IF scan[w] = {v} THEN "FinalInj" ELSE "Final")
              /\ Told(w, IF scan[w] = {v} THEN "more" ELSE tells[w])
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, ret, target, chk, watcher, timed, round, seen, needspin, created>>

FinalInj(w) ==
  /\ pc[w] = "FinalInj"
  /\ Goto(w, IF inject > 0 THEN "Found" ELSE "Sleep")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

\* under the lock, by the sleeper itself: it is off the bitmap and out of nsleep, and a searcher if `as`
Leave(w, as) ==
  /\ sleepers' = sleepers \ {w}
  /\ nsleep' = nsleep - 1
  /\ srch' = [srch EXCEPT ![w] = as]
  /\ nsearch' = IF as THEN nsearch + 1 ELSE nsearch
  /\ watcher' = IF watcher = w THEN None ELSE watcher
  /\ timed' = timed \ {w}
  /\ Goto(w, "Top")

Found(w) ==  \* the final look found a task. Somebody who searches will too, or look for a last time after this one;
             \* where nobody does the worker wakes: itself, which needs no message
  /\ pc[w] = "Found"
  /\ ~Locked
  /\ IF w \notin sleepers
       THEN /\ srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "Top") /\ timed' = timed \ {w} /\ UNCHANGED <<sleepers, word, watcher>>
       ELSE IF nsearch = 0 THEN Leave(w, TRUE)
       ELSE Goto(w, "Sleep") /\ UNCHANGED <<sleepers, word, srch, watcher, timed>>
  /\ UNCHANGED <<queues, permit, scan, ret, target, chk, tells, round, seen, needspin, created>>

Sleep(w) ==  \* park: returns when the token is set, and takes it
  /\ pc[w] = "Sleep"
  /\ permit[w]
  /\ permit' = [permit EXCEPT ![w] = FALSE]
  /\ Goto(w, "Woke")
  /\ UNCHANGED <<queues, word, sleepers, srch, scan, ret, target, chk, watch, needspin, created>>

Timeout(w) ==  \* the sleep of one that watches is over, whether or not another has taken it off meanwhile
  /\ pc[w] = "Sleep"
  /\ w \in timed
  /\ Goto(w, "Woke")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, watch, needspin, created>>

Woke(w) ==  \* transition_from_parked: who was taken off the bitmap is a searcher, counted by who took it off. The
            \* token may be an old one (Found): then the worker takes itself off, and is none
  /\ pc[w] = "Woke"
  /\ ~Locked
  /\ IF w \in sleepers
       THEN Leave(w, watcher = w)              \* the watcher searches, whatever woke it
       ELSE /\ srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "Top") /\ timed' = timed \ {w} /\ UNCHANGED <<sleepers, word, watcher>>
  /\ UNCHANGED <<queues, permit, scan, ret, target, chk, tells, round, seen, needspin, created>>

\* what a worker does by itself, the running task's own steps (Spawn, Finish, Yield) apart
Sched(w) == \/ Top(w) \/ BPush(w) \/ StartRun(w) \/ SpawnPush(w) \/ SOld(w) \/ YPush(w)
            \/ TrySearch(w) \/ Steal(w) \/ Half(w) \/ HPush(w) \/ ChkInject(w)
            \/ Hands(w) \/ HandsInj(w) \/ HandsN(w) \/ Timeout(w)
            \/ Park(w) \/ Park2(w) \/ Final(w) \/ FinalInj(w) \/ Found(w) \/ Sleep(w) \/ Woke(w)
            \/ N1(w) \/ N2(w) \/ N2b(w) \/ N3(w)
ExtNotify == ExtPush \/ N1(Ext) \/ N2(Ext) \/ N2b(Ext) \/ N3(Ext)

Next == \/ \E w \in Workers: Sched(w) \/ Spawn(w) \/ Finish(w) \/ Yield(w)
        \/ ExtSubmit \/ ExtNotify

Spec == Init /\ [][Next]_vars
FairSpec == Spec /\ (\A w \in Workers: WF_vars(Sched(w))) /\ WF_vars(ExtNotify)

-----------------------------------------------------------------------------
(* properties *)

PcW == {"Top", "BPush", "StartRun", "Run", "SPush", "SOld", "YPush", "TrySearch", "Steal", "Half", "HPush", "ChkInject",
        "Hands", "HandsInj", "HandsN", "Park", "Park2", "Final", "FinalInj", "Found", "Sleep", "Woke", "N1", "N2", "N2b", "N3"}
TypeOK ==
  /\ local \in [Workers -> 0..MaxTasks] /\ slot \in [Workers -> 0..1] /\ later \in [Workers -> 0..MaxTasks]
  /\ inject \in 0..MaxTasks
  /\ nsearch \in 0..N /\ nsleep \in 0..N /\ sleepers \subseteq Workers /\ permit \in [Workers -> BOOLEAN]
  /\ \A w \in Workers: pc[w] \in PcW
  /\ pc[Ext] \in {"E0", "EPush", "N1", "N2", "N2b", "N3"}
  /\ srch \in [Workers -> BOOLEAN] /\ scan \in [Workers -> SUBSET Workers]
  /\ created \in 0..MaxTasks /\ needspin \in BOOLEAN
  /\ watcher \in Workers \cup {None, "nobody"} /\ timed \subseteq Workers /\ tells \in [Procs -> {"slot", "more", "none"}]
  /\ round \in [Workers -> 1..2] /\ seen \in [Workers -> SUBSET Workers]

\* the counter word agrees with what it counts: the searchers, and the sleepers taken off the bitmap by a notify and
\* not yet running again; and those on the bitmap, but between the two writes of the lock's
OnParkPath(w) == pc[w] \in {"Final", "FinalInj", "Found", "Sleep", "Woke"}
CountsOK ==
  /\ nsearch = Cardinality({w \in Workers: srch[w]})
             + Cardinality({w \in Workers: OnParkPath(w) /\ w \notin sleepers})
             + Cardinality({p \in Procs: pc[p] = "N2b"})
  /\ nsleep = Cardinality(sleepers) - Cardinality({p \in Procs: pc[p] \in {"N2b", "Park2"}})

\* what lets a searcher pass over a sleeper without a look at its memory: its queues are empty
SleepersEmpty == \A w \in sleepers: slot[w] = 0 /\ local[w] = 0 /\ later[w] = 0

\* one that watches is asleep, or about to be, and will wake by itself
WatchOK == watcher \in Workers => watcher \in sleepers /\ watcher \in timed

\* no task is made up
Tasks == inject + Cardinality({w \in Workers: slot[w] = 1})
TasksOK == \A w \in Workers: local[w] + later[w] <= created /\ Tasks <= created

\* asleep, not for a time, without a token, and no notify in progress has it as its target: nothing will wake it
\* (whether or not it is still on the bitmap: a sleeper taken off it whose unpark was
\* lost is asleep for good too)
Asleep(w) == pc[w] = "Sleep" /\ w \notin timed /\ ~permit[w] /\ ~\E p \in Procs: target[p] = w
Busy(w) == pc[w] = "Run"                                           \* in a task that may never end
Work == inject > 0 \/ \E v \in Workers: local[v] > 0 \/ slot[v] = 1 \/ later[v] > 0

(* THE PROPERTY (safety form). No state where a task waits, a worker sleeps, and every thread is either
   asleep for good or inside a task: nothing is on its way to wake the sleeper, so if the busy workers
   never finish the task is stranded while a worker sleeps. *)
NoStranding ==
  ~ ( /\ Work
      /\ \E w \in Workers: Asleep(w)
      /\ \A w \in Workers: Asleep(w) \/ Busy(w)
      /\ pc[Ext] = "E0" )

(* THE PROPERTY (liveness form), under weak fairness of every scheduler step and no fairness of a task's
   end: it is not the case that from some point on a task waits while a worker is in its sleep. *)
SomeSleeps == \E w \in Workers: pc[w] = "Sleep"
NeverStrandedForever == []<>(~(Work /\ SomeSleeps))

(* THE BOUND, as liveness: the same of a worker that has nothing to do, whether it sleeps or looks around. A task
   that waits is taken in a step of a worker that searches, which one that watches becomes when its time is over;
   so one that searches and searches and passes over the task is as bad here as one that sleeps. In the runtime
   the time is SchedRule's `most` and `young`, and what the system takes to end a sleep. *)
Free(w) == \/ pc[w] = "Top" /\ NoOwn(w)
           \/ pc[w] \in {"TrySearch", "Steal", "ChkInject", "Park", "Park2", "Final", "FinalInj", "Found", "Sleep", "Woke"}
NeverPassedForever == []<>(~(Work /\ \E w \in Workers: Free(w)))

\* a sanity target that must be REACHABLE (checked by asking TLC to refute its negation): every task
\* created was taken and every worker sleeps again
AllIdleAgain == created = MaxTasks /\ ~Work /\ \A w \in Workers: Asleep(w)
NotAllIdleAgain == ~AllIdleAgain
\* and another: a task waits in the slot of a worker that is at something long, told to nobody, and all others sleep
NotLeftToOne == ~(/\ created = MaxTasks /\ watcher # None
                  /\ \E v \in Workers: Busy(v) /\ slot[v] = 1 /\ \A w \in Workers \ {v}: pc[w] = "Sleep")

Sym == Permutations(Workers)
=============================================================================
