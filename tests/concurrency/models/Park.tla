------------------------------- MODULE Park -------------------------------
(* Parking and waking of workers with throttled searching (D18 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv, docs/testing.md, The protocol
   models). The rule of the runtime (runtime/scheduler.c) is Proto = "allcheck"
   with Lifo = "go", Later = "seen" and Batch = TRUE.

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
          Bug        \* "none" | "no_final_check" | "no_handoff" | "check_before_push" | "no_permit" | "quiet_batch"
                     \* | "quiet_yield"

ASSUME Proto \in {"tokio", "allcheck", "go"}
ASSUME Lifo \in {"off", "tokio", "go"}
ASSUME Later \in {"off", "seen", "hidden"}
ASSUME Batch \in BOOLEAN
ASSUME Bug \in {"none", "no_final_check", "no_handoff", "check_before_push", "no_permit", "quiet_batch", "quiet_yield"}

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
  needspin,  \* BOOLEAN: (Proto = go) a notify found work and nobody to wake
  created    \* tasks created so far

queues == <<local, slot, later, inject>>
word == <<nsearch, nsleep>>
vars == <<queues, word, sleepers, permit, pc, srch, scan, ret, target, chk, needspin, created>>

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
  /\ needspin = FALSE
  /\ created = 0

ShouldWake == nsearch = 0 /\ nsleep > 0       \* notify_should_wakeup, idle.rs:155-161

Goto(p, l) == pc' = [pc EXCEPT ![p] = l]
Call(p, back) == /\ pc' = [pc EXCEPT ![p] = "N1"]
                 /\ ret' = [ret EXCEPT ![p] = back]

\* who is between the two writes of the idle lock's
Locked == \E p \in Procs: pc[p] \in {"N2b", "Park2"}

-----------------------------------------------------------------------------
(* notify_parked_local / worker_to_notify (idle.rs:52-84), any thread p *)

N1(p) ==  \* the unlocked look at the counter word
  /\ pc[p] = "N1"
  /\ IF ShouldWake \/ (Proto = "go" /\ nsearch = 0) THEN Goto(p, "N2") ELSE Goto(p, ret[p])
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

N2(p) ==  \* under the lock: look again, count one sleeper as a searcher; which one is seen next
  /\ pc[p] = "N2"
  /\ ~Locked
  /\ IF ShouldWake
       THEN /\ nsearch' = 1
            /\ nsleep' = nsleep - 1
            /\ Goto(p, "N2b")
            /\ UNCHANGED needspin
       ELSE /\ Goto(p, ret[p])
            /\ needspin' = (needspin \/ (Proto = "go" /\ nsearch = 0))   \* pidlegetSpinning found no idle P
            /\ UNCHANGED word
  /\ UNCHANGED <<queues, sleepers, permit, srch, scan, ret, target, chk, created>>

N2b(p) ==  \* take it off the bitmap, and leave the lock
  /\ pc[p] = "N2b"
  /\ \E s \in sleepers:
       /\ sleepers' = sleepers \ {s}
       /\ target' = [target EXCEPT ![p] = s]
  /\ Goto(p, "N3")
  /\ UNCHANGED <<queues, word, permit, srch, scan, ret, chk, needspin, created>>

N3(p) ==  \* unpark it: its token is set whether or not it sleeps yet
  /\ pc[p] = "N3"
  /\ LET s == target[p] IN
       permit' = [permit EXCEPT ![s] =
                    IF Bug = "no_permit" THEN (permit[s] \/ pc[s] = "Sleep") ELSE TRUE]
       \* no_permit: a bare signal, lost unless the sleeper already waits
  /\ target' = [target EXCEPT ![p] = None]
  /\ Goto(p, ret[p])
  /\ UNCHANGED <<queues, word, sleepers, srch, scan, ret, chk, needspin, created>>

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
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, target, needspin>>

ExtPush ==  \* ... the push after it
  /\ pc[Ext] = "EPush"
  /\ inject' = inject + 1
  /\ IF chk[Ext] THEN /\ Goto(Ext, "N2") /\ ret' = [ret EXCEPT ![Ext] = "E0"]
                 ELSE /\ Goto(Ext, "E0") /\ UNCHANGED ret
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, target, chk, needspin, created>>

-----------------------------------------------------------------------------
(* a worker *)

\* the next task of the worker's own queues and the inject queue, in ANY order, since the turns of justice and the
\* bound of the slot change it (next_task: worker.rs:1078-1143); a worker looks at the inject queue whether or not
\* it may become a searcher (Go: findRunnable, the same). `one`: where it goes on, with the task in hand
TakeOwn(w, one) ==
  \/ /\ slot[w] = 1 /\ slot' = [slot EXCEPT ![w] = 0] /\ UNCHANGED <<local, later, inject>> /\ Goto(w, one)
  \/ /\ local[w] > 0 /\ local' = [local EXCEPT ![w] = @ - 1] /\ UNCHANGED <<slot, later, inject>> /\ Goto(w, one)
  \/ /\ later[w] > 0 /\ later' = [later EXCEPT ![w] = @ - 1] /\ UNCHANGED <<slot, local, inject>> /\ Goto(w, one)
  \/ /\ inject > 0
     /\ UNCHANGED <<slot, local, later>>
     /\ IF Batch /\ inject > 1 /\ one = "StartRun"
          THEN inject' = inject - 2 /\ Goto(w, "BPush")         \* one to run and one for the own queue
          ELSE inject' = inject - 1 /\ Goto(w, one)
NoOwn(w) == slot[w] = 0 /\ local[w] = 0 /\ later[w] = 0 /\ inject = 0

Top(w) ==
  /\ pc[w] = "Top"
  /\ \/ TakeOwn(w, "StartRun")
     \/ NoOwn(w) /\ UNCHANGED queues /\ Goto(w, "TrySearch")
  /\ UNCHANGED <<word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

BPush(w) ==  \* the rest of a batch of the inject queue: it was seen by nobody on its way, so it notifies
  /\ pc[w] = "BPush"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ IF Bug = "quiet_batch" THEN /\ Goto(w, "StartRun") /\ UNCHANGED ret ELSE Call(w, "StartRun")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, target, chk, needspin, created>>

StartRun(w) ==  \* run_task: transition_from_searching; the last searcher hands on (worker.rs:672-676, :1488-1497)
  /\ pc[w] = "StartRun"
  /\ IF srch[w]
       THEN /\ srch' = [srch EXCEPT ![w] = FALSE]
            /\ nsearch' = nsearch - 1
            /\ IF nsearch = 1 /\ Bug # "no_handoff"
                 THEN Call(w, "Run")
                 ELSE /\ Goto(w, "Run") /\ UNCHANGED ret
       ELSE /\ Goto(w, "Run") /\ UNCHANGED <<srch, nsearch, ret>>
  /\ UNCHANGED <<queues, nsleep, sleepers, permit, scan, target, chk, needspin, created>>

\* the push of a spawned task and whether it notifies (schedule_local, worker.rs:1373-1405); the task that the
\* slot held goes to the deque, a step later
PushNotifies(w) == Lifo # "tokio" \/ slot[w] = 1
PushLocal(w, wake, back) ==
  IF Lifo = "off"
    THEN /\ local' = [local EXCEPT ![w] = @ + 1] /\ UNCHANGED slot
         /\ pc' = [pc EXCEPT ![w] = wake] /\ ret' = [ret EXCEPT ![w] = back]
    ELSE /\ slot' = [slot EXCEPT ![w] = 1] /\ UNCHANGED local
         /\ pc' = [pc EXCEPT ![w] = IF slot[w] = 1 THEN "SOld" ELSE IF PushNotifies(w) THEN wake ELSE back]
         /\ ret' = [ret EXCEPT ![w] = back]

Spawn(w) ==  \* the running task makes another runnable
  /\ pc[w] = "Run"
  /\ created < MaxTasks
  /\ created' = created + 1
  /\ IF Bug = "check_before_push"
       THEN /\ chk' = [chk EXCEPT ![w] = ShouldWake /\ PushNotifies(w)]
            /\ Goto(w, "SPush")
            /\ UNCHANGED <<local, slot, ret>>
       ELSE /\ PushLocal(w, "N1", "Run")
            /\ UNCHANGED chk
  /\ UNCHANGED <<later, inject, word, sleepers, permit, srch, scan, target, needspin>>

SpawnPush(w) ==
  /\ pc[w] = "SPush"
  /\ PushLocal(w, IF chk[w] THEN "N2" ELSE "Run", "Run")
  /\ UNCHANGED <<later, inject, word, sleepers, permit, srch, scan, target, chk, needspin, created>>

SOld(w) ==
  /\ pc[w] = "SOld"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ Goto(w, IF Bug # "check_before_push" THEN "N1" ELSE IF chk[w] THEN "N2" ELSE "Run")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

Finish(w) ==  \* the task ends or parks; NOT fair: it may run forever
  /\ pc[w] = "Run"
  /\ Goto(w, "Top")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

Yield(w) ==  \* the task gives up its turn: the worker takes another, if it has one, and puts it behind. Not fair
  /\ pc[w] = "Run"
  /\ Later # "off"
  /\ TakeOwn(w, "YPush")
  /\ UNCHANGED <<word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

YPush(w) ==
  /\ pc[w] = "YPush"
  /\ later' = [later EXCEPT ![w] = @ + 1]
  /\ IF Bug = "quiet_yield" THEN /\ Goto(w, "Run") /\ UNCHANGED ret ELSE Call(w, "Run")
  /\ UNCHANGED <<slot, local, inject, word, sleepers, permit, srch, scan, target, chk, needspin, created>>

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
  /\ UNCHANGED <<queues, nsleep, sleepers, permit, ret, target, chk, created>>

\* what another worker sees of v's queues
Seen(v) == \/ local[v] > 0
           \/ Lifo = "go" /\ slot[v] = 1
           \/ Later = "seen" /\ later[v] > 0

Steal(w) ==  \* one victim per step, in any order (worker.rs:1155-1183); a sleeper's queues are not looked at
  /\ pc[w] = "Steal"
  /\ \E v \in scan[w]:
       IF v \in sleepers \/ ~Seen(v)
         THEN /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
              /\ Goto(w, IF scan[w] = {v} THEN "ChkInject" ELSE "Steal")
              /\ UNCHANGED <<local, slot, later>>
         ELSE IF local[v] > 0
           THEN /\ local' = [local EXCEPT ![v] = @ - 1] /\ UNCHANGED <<slot, later>>
                /\ IF Batch /\ local[v] > 1
                     THEN scan' = [scan EXCEPT ![w] = {v}] /\ Goto(w, "Half")
                     ELSE scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun")
           ELSE /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun") /\ UNCHANGED local
                /\ IF Later = "seen" /\ later[v] > 0
                     THEN later' = [later EXCEPT ![v] = @ - 1] /\ UNCHANGED slot
                     ELSE slot' = [slot EXCEPT ![v] = 0] /\ UNCHANGED later
  /\ UNCHANGED <<inject, word, sleepers, permit, srch, ret, target, chk, needspin, created>>

Half(w) ==  \* a second task of the same victim, if it is still there ...
  /\ pc[w] = "Half"
  /\ LET v == CHOOSE v \in scan[w]: TRUE IN
       IF local[v] > 0 THEN local' = [local EXCEPT ![v] = @ - 1] /\ Goto(w, "HPush")
                       ELSE UNCHANGED local /\ Goto(w, "StartRun")
  /\ scan' = [scan EXCEPT ![w] = {}]
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, ret, target, chk, needspin, created>>

HPush(w) ==  \* ... goes to the thief's own queue. It notifies nobody: the thief is still counted as a searcher
  /\ pc[w] = "HPush"
  /\ local' = [local EXCEPT ![w] = @ + 1]
  /\ Goto(w, "StartRun")
  /\ UNCHANGED <<slot, later, inject, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

ChkInject(w) ==
  /\ pc[w] = "ChkInject"
  /\ IF inject > 0 THEN /\ inject' = inject - 1 /\ Goto(w, "StartRun")
                   ELSE /\ UNCHANGED inject /\ Goto(w, "Park")
  /\ UNCHANGED <<local, slot, later, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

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
  /\ UNCHANGED <<queues, nsleep, scan, permit, ret, target, chk, created>>

Park2(w) ==  \* ... and the word, in one write of it
  /\ pc[w] = "Park2"
  /\ nsleep' = nsleep + 1
  /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
  /\ srch' = [srch EXCEPT ![w] = FALSE]
  /\ IF /\ Bug # "no_final_check"
        /\ \/ srch[w] /\ nsearch = 1                  \* the last searcher
           \/ srch[w] /\ Proto = "go"                  \* Go: every searcher (golang.org/issue/43997)
           \/ Proto = "allcheck"                       \* every worker
       THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Final")
       ELSE /\ UNCHANGED scan /\ Goto(w, "Sleep")
  /\ UNCHANGED <<queues, sleepers, permit, ret, target, chk, needspin, created>>

Final(w) ==  \* notify_if_work_pending: every queue once more, one per step (worker.rs:1471-1483)
  /\ pc[w] = "Final"
  /\ \E v \in scan[w]:
       IF v \notin sleepers /\ Seen(v)
         THEN /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "Found")
         ELSE /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
              /\ Goto(w, IF scan[w] = {v} THEN "FinalInj" ELSE "Final")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, ret, target, chk, needspin, created>>

FinalInj(w) ==
  /\ pc[w] = "FinalInj"
  /\ Goto(w, IF inject > 0 THEN "Found" ELSE "Sleep")
  /\ UNCHANGED <<queues, word, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

\* under the lock, by the sleeper itself: it is off the bitmap and out of nsleep, and a searcher if `as`
Leave(w, as) ==
  /\ sleepers' = sleepers \ {w}
  /\ nsleep' = nsleep - 1
  /\ srch' = [srch EXCEPT ![w] = as]
  /\ nsearch' = IF as THEN nsearch + 1 ELSE nsearch
  /\ Goto(w, "Top")

Found(w) ==  \* the final look found a task. Somebody who searches will too, or look for a last time after this one;
             \* where nobody does the worker wakes: itself, which needs no message
  /\ pc[w] = "Found"
  /\ ~Locked
  /\ IF w \notin sleepers
       THEN /\ srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "Top") /\ UNCHANGED <<sleepers, word>>
       ELSE IF nsearch = 0 THEN Leave(w, TRUE)
       ELSE Goto(w, "Sleep") /\ UNCHANGED <<sleepers, word, srch>>
  /\ UNCHANGED <<queues, permit, scan, ret, target, chk, needspin, created>>

Sleep(w) ==  \* park: returns when the token is set, and takes it
  /\ pc[w] = "Sleep"
  /\ permit[w]
  /\ permit' = [permit EXCEPT ![w] = FALSE]
  /\ Goto(w, "Woke")
  /\ UNCHANGED <<queues, word, sleepers, srch, scan, ret, target, chk, needspin, created>>

Woke(w) ==  \* transition_from_parked: who was taken off the bitmap is a searcher, counted by who took it off. The
            \* token may be an old one (Found): then the worker takes itself off, and is none
  /\ pc[w] = "Woke"
  /\ ~Locked
  /\ IF w \in sleepers
       THEN Leave(w, FALSE)
       ELSE /\ srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "Top") /\ UNCHANGED <<sleepers, word>>
  /\ UNCHANGED <<queues, permit, scan, ret, target, chk, needspin, created>>

\* what a worker does by itself, the running task's own steps (Spawn, Finish, Yield) apart
Sched(w) == \/ Top(w) \/ BPush(w) \/ StartRun(w) \/ SpawnPush(w) \/ SOld(w) \/ YPush(w)
            \/ TrySearch(w) \/ Steal(w) \/ Half(w) \/ HPush(w) \/ ChkInject(w)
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
        "Park", "Park2", "Final", "FinalInj", "Found", "Sleep", "Woke", "N1", "N2", "N2b", "N3"}
TypeOK ==
  /\ local \in [Workers -> 0..MaxTasks] /\ slot \in [Workers -> 0..1] /\ later \in [Workers -> 0..MaxTasks]
  /\ inject \in 0..MaxTasks
  /\ nsearch \in 0..N /\ nsleep \in 0..N /\ sleepers \subseteq Workers /\ permit \in [Workers -> BOOLEAN]
  /\ \A w \in Workers: pc[w] \in PcW
  /\ pc[Ext] \in {"E0", "EPush", "N1", "N2", "N2b", "N3"}
  /\ srch \in [Workers -> BOOLEAN] /\ scan \in [Workers -> SUBSET Workers]
  /\ created \in 0..MaxTasks /\ needspin \in BOOLEAN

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

\* no task is made up
Tasks == inject + Cardinality({w \in Workers: slot[w] = 1})
TasksOK == \A w \in Workers: local[w] + later[w] <= created /\ Tasks <= created

\* asleep, without a token, and no notify in progress has it as its target: nothing will wake it
\* (whether or not it is still on the bitmap: a sleeper taken off it whose unpark was
\* lost is asleep for good too)
Asleep(w) == pc[w] = "Sleep" /\ ~permit[w] /\ ~\E p \in Procs: target[p] = w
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

\* a sanity target that must be REACHABLE (checked by asking TLC to refute its negation): every task
\* created was taken and every worker sleeps again
AllIdleAgain == created = MaxTasks /\ ~Work /\ \A w \in Workers: Asleep(w)
NotAllIdleAgain == ~AllIdleAgain

Sym == Permutations(Workers)
=============================================================================
