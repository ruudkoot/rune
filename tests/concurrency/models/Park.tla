------------------------------- MODULE Park -------------------------------
(* Parking and waking of workers with throttled searching (D18 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv, docs/testing.md, The protocol
   models). The rule of the runtime is Proto = "go" or Proto = "allcheck".

   The protocol is Tokio's (tokio/src/runtime/scheduler/multi_thread/idle.rs and worker.rs) which is
   Go's (runtime/proc.go:59-120, "Worker thread parking/unparking") with the counters in one atomic word:

     submit:   push the task;  THEN  if nsearch = 0 and somebody sleeps: wake one (it wakes as a searcher)
     searcher: looks at every queue; finds a task: leaves the searching state, and if it was the LAST
               searcher wakes another worker (the hand-on); finds none: registers as a sleeper, leaves
               the searching state, and if it was the LAST searcher looks at every queue ONCE MORE
               (the final check) and wakes a worker if one is not empty; then sleeps on its own token.
     throttle: a worker becomes a searcher only while fewer than half the workers are searching.

   What is atomic here and why: every step below is one atomic read-modify-write of the counter word
   (fetch_add / fetch_sub, SeqCst), one mutex-protected section (the sleeper list: idle.rs:60-84,
   :89-107), or one operation on one queue (a push, a pop, one steal attempt on ONE victim). A scan
   over the victims is NOT atomic: one victim per step, in any order. The interleaving semantics is
   sequential consistency: the store-buffer question (push; read nsearch against decrement nsearch;
   read queues) is ../litmus/SB-park.*.

   A task may run forever: Finish is not fair. That is what makes "stranded" meaningful: a task in the
   queue of a worker that never comes back for it must be taken by somebody else if anybody sleeps. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Workers,   \* the worker threads
          Ext,       \* a thread that is no worker (I/O completion, a foreign thread): submits to the inject queue
          MaxTasks,  \* tasks ever created (bounds the model)
          ExtTasks,  \* how many of those the external thread submits
          Proto,     \* "tokio": as Tokio 1.54.1 has it: only the last SEARCHER makes the final check.
                     \* "allcheck": every worker that registers as a sleeper makes the final check.
                     \* "go": Go's needspinning (proc.go:3625-3629, :3647-3672, :7476-7495): a notify that finds
                     \*       nobody to wake leaves a flag, and a worker about to register as a sleeper that
                     \*       finds the flag becomes a searcher instead.
          Lifo,      \* "off": no LIFO slot.  "tokio": a slot that is not stealable and whose fill wakes nobody
                     \* (worker.rs:1380-1397).  "go": a slot that is stealable and whose fill wakes (runnext, ready())
          Bug        \* "none" | "no_final_check" | "no_handoff" | "check_before_push" | "no_permit"

ASSUME Proto \in {"tokio", "allcheck", "go"}
ASSUME Lifo \in {"off", "tokio", "go"}
ASSUME Bug \in {"none", "no_final_check", "no_handoff", "check_before_push", "no_permit"}

N == Cardinality(Workers)
Procs == Workers \cup {Ext}
None == "none"

VARIABLES
  local,     \* [Workers -> Nat]: tasks in the worker's stealable queue
  slot,      \* [Workers -> 0..1]: the LIFO slot
  inject,    \* Nat: the global queue
  nsearch,   \* the counter word's searching half (num_unparked is N - |sleepers|, changed with it)
  sleepers,  \* workers registered as sleeping (the mutex-protected list)
  permit,    \* [Workers -> BOOLEAN]: the parker's token: an unpark before the park is not lost
  pc,        \* [Procs -> STRING]
  srch,      \* [Workers -> BOOLEAN]: the worker's own is_searching
  scan,      \* [Workers -> SUBSET Workers]: victims not yet looked at in this scan
  ret,       \* [Procs -> STRING]: where the notify in progress returns to
  target,    \* [Procs -> Workers \cup {None}]: the sleeper a notify took off the list and will unpark
  chk,       \* [Procs -> BOOLEAN]: (Bug = check_before_push) the answer read before the push
  needspin,  \* BOOLEAN: (Proto = go) a notify found work and nobody to wake
  created    \* tasks created so far

vars == <<local, slot, inject, nsearch, sleepers, permit, pc, srch, scan, ret, target, chk, needspin, created>>

Init ==
  /\ local = [w \in Workers |-> 0]
  /\ slot = [w \in Workers |-> 0]
  /\ inject = 0
  /\ nsearch = 0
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

ShouldWake == nsearch = 0 /\ sleepers # {}       \* notify_should_wakeup, idle.rs:155-161

Goto(p, l) == pc' = [pc EXCEPT ![p] = l]
Call(p, back) == /\ pc' = [pc EXCEPT ![p] = "N1"]
                 /\ ret' = [ret EXCEPT ![p] = back]

-----------------------------------------------------------------------------
(* notify_parked_local / worker_to_notify (idle.rs:52-84), any thread p *)

N1(p) ==  \* the unlocked look at the counter word
  /\ pc[p] = "N1"
  /\ IF ShouldWake \/ (Proto = "go" /\ nsearch = 0) THEN Goto(p, "N2") ELSE Goto(p, ret[p])
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

N2(p) ==  \* under the lock: look again, count the sleeper as an unparked searcher, take it off the list
  /\ pc[p] = "N2"
  /\ IF ShouldWake
       THEN \E s \in sleepers:
              /\ sleepers' = sleepers \ {s}
              /\ nsearch' = 1
              /\ target' = [target EXCEPT ![p] = s]
              /\ Goto(p, "N3")
              /\ UNCHANGED needspin
       ELSE /\ Goto(p, ret[p])
            /\ needspin' = (needspin \/ (Proto = "go" /\ nsearch = 0))   \* pidlegetSpinning found no idle P
            /\ UNCHANGED <<sleepers, nsearch, target>>
  /\ UNCHANGED <<local, slot, inject, permit, srch, scan, ret, chk, created>>

N3(p) ==  \* unpark it: its token is set whether or not it sleeps yet
  /\ pc[p] = "N3"
  /\ LET s == target[p] IN
       permit' = [permit EXCEPT ![s] =
                    IF Bug = "no_permit" THEN (permit[s] \/ pc[s] = "Sleep") ELSE TRUE]
       \* no_permit: a bare signal, lost unless the sleeper already waits
  /\ target' = [target EXCEPT ![p] = None]
  /\ Goto(p, ret[p])
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, srch, scan, ret, chk, needspin, created>>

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
  /\ UNCHANGED <<local, slot, nsearch, sleepers, permit, srch, scan, target, needspin>>

ExtPush ==  \* ... the push after it
  /\ pc[Ext] = "EPush"
  /\ inject' = inject + 1
  /\ IF chk[Ext] THEN /\ Goto(Ext, "N2") /\ ret' = [ret EXCEPT ![Ext] = "E0"]
                 ELSE /\ Goto(Ext, "E0") /\ UNCHANGED ret
  /\ UNCHANGED <<local, slot, nsearch, sleepers, permit, srch, scan, target, chk, needspin, created>>

-----------------------------------------------------------------------------
(* a worker *)

Top(w) ==  \* next_task: the slot, then the own queue, then the inject queue (worker.rs:1078-1143); a worker
           \* looks at the inject queue whether or not it may become a searcher (Go: findRunnable, the same)
  /\ pc[w] = "Top"
  /\ IF slot[w] = 1
       THEN /\ slot' = [slot EXCEPT ![w] = 0] /\ UNCHANGED <<local, inject>> /\ Goto(w, "StartRun")
       ELSE IF local[w] > 0
         THEN /\ local' = [local EXCEPT ![w] = @ - 1] /\ UNCHANGED <<slot, inject>> /\ Goto(w, "StartRun")
         ELSE IF inject > 0
           THEN /\ inject' = inject - 1 /\ UNCHANGED <<local, slot>> /\ Goto(w, "StartRun")
           ELSE /\ UNCHANGED <<local, slot, inject>> /\ Goto(w, "TrySearch")
  /\ UNCHANGED <<nsearch, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

StartRun(w) ==  \* run_task: transition_from_searching; the last searcher hands on (worker.rs:672-676, :1488-1497)
  /\ pc[w] = "StartRun"
  /\ IF srch[w]
       THEN /\ srch' = [srch EXCEPT ![w] = FALSE]
            /\ nsearch' = nsearch - 1
            /\ IF nsearch = 1 /\ Bug # "no_handoff"
                 THEN Call(w, "Run")
                 ELSE /\ Goto(w, "Run") /\ UNCHANGED ret
       ELSE /\ Goto(w, "Run") /\ UNCHANGED <<srch, nsearch, ret>>
  /\ UNCHANGED <<local, slot, inject, sleepers, permit, scan, target, chk, needspin, created>>

\* the push of a spawned task and whether it notifies (schedule_local, worker.rs:1373-1405)
PushLocal(w) ==
  IF Lifo = "off" \/ slot[w] = 1
    THEN /\ local' = [local EXCEPT ![w] = @ + 1] /\ UNCHANGED slot     \* the slot's old task goes to the queue
    ELSE /\ slot' = [slot EXCEPT ![w] = 1] /\ UNCHANGED local
PushNotifies(w) == Lifo # "tokio" \/ slot[w] = 1

Spawn(w) ==  \* the running task makes another runnable
  /\ pc[w] = "Run"
  /\ created < MaxTasks
  /\ created' = created + 1
  /\ IF Bug = "check_before_push"
       THEN /\ chk' = [chk EXCEPT ![w] = ShouldWake /\ PushNotifies(w)]
            /\ Goto(w, "SPush")
            /\ UNCHANGED <<local, slot, ret>>
       ELSE /\ PushLocal(w)
            /\ IF PushNotifies(w) THEN Call(w, "Run") ELSE /\ Goto(w, "Run") /\ UNCHANGED ret
            /\ UNCHANGED chk
  /\ UNCHANGED <<inject, nsearch, sleepers, permit, srch, scan, target, needspin>>

SpawnPush(w) ==
  /\ pc[w] = "SPush"
  /\ PushLocal(w)
  /\ IF chk[w] THEN /\ Goto(w, "N2") /\ ret' = [ret EXCEPT ![w] = "Run"]
               ELSE /\ Goto(w, "Run") /\ UNCHANGED ret
  /\ UNCHANGED <<inject, nsearch, sleepers, permit, srch, scan, target, chk, needspin, created>>

Finish(w) ==  \* the task ends or yields; NOT fair: it may run forever
  /\ pc[w] = "Run"
  /\ Goto(w, "Top")
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

TrySearch(w) ==  \* transition_to_searching, throttled to half the workers (idle.rs:109-120)
  /\ pc[w] = "TrySearch"
  /\ IF srch[w]
       THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Steal") /\ UNCHANGED <<nsearch, srch>>
       ELSE IF 2 * nsearch >= N
         THEN /\ Goto(w, "Park") /\ UNCHANGED <<nsearch, srch, scan>>
         ELSE /\ nsearch' = nsearch + 1
              /\ srch' = [srch EXCEPT ![w] = TRUE]
              /\ scan' = [scan EXCEPT ![w] = Workers \ {w}]
              /\ Goto(w, "Steal")
  /\ needspin' = (needspin /\ (srch[w] \/ 2 * nsearch >= N))   \* becomeSpinning clears it (proc.go:1089)
  /\ UNCHANGED <<local, slot, inject, sleepers, permit, ret, target, chk, created>>

Steal(w) ==  \* one victim per step, in any order (worker.rs:1155-1183)
  /\ pc[w] = "Steal"
  /\ \E v \in scan[w]:
       IF local[v] > 0
         THEN /\ local' = [local EXCEPT ![v] = @ - 1] /\ UNCHANGED slot
              /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun")
         ELSE IF Lifo = "go" /\ slot[v] = 1
           THEN /\ slot' = [slot EXCEPT ![v] = 0] /\ UNCHANGED local
                /\ scan' = [scan EXCEPT ![w] = {}] /\ Goto(w, "StartRun")
           ELSE /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
                /\ Goto(w, IF scan[w] = {v} THEN "ChkInject" ELSE "Steal")
                /\ UNCHANGED <<local, slot>>
  /\ UNCHANGED <<inject, nsearch, sleepers, permit, srch, ret, target, chk, needspin, created>>

ChkInject(w) ==
  /\ pc[w] = "ChkInject"
  /\ IF inject > 0 THEN /\ inject' = inject - 1 /\ Goto(w, "StartRun")
                   ELSE /\ UNCHANGED inject /\ Goto(w, "Park")
  /\ UNCHANGED <<local, slot, nsearch, sleepers, permit, srch, scan, ret, target, chk, needspin, created>>

Park(w) ==  \* transition_worker_to_parked, under the lock (idle.rs:86-107; worker.rs:1218-1242)
  /\ pc[w] = "Park"
  /\ IF Proto = "go" /\ ~srch[w] /\ needspin
       THEN \* a notify found nobody: search on its behalf instead of sleeping (proc.go:3625-3629)
            /\ needspin' = FALSE
            /\ nsearch' = nsearch + 1
            /\ srch' = [srch EXCEPT ![w] = TRUE]
            /\ Goto(w, "TrySearch")
            /\ UNCHANGED <<sleepers, scan>>
       ELSE /\ sleepers' = sleepers \cup {w}
            /\ nsearch' = IF srch[w] THEN nsearch - 1 ELSE nsearch
            /\ srch' = [srch EXCEPT ![w] = FALSE]
            /\ IF /\ Bug # "no_final_check"
                  /\ \/ srch[w] /\ nsearch = 1                  \* the last searcher
                     \/ srch[w] /\ Proto = "go"                  \* Go: every searcher (golang.org/issue/43997)
                     \/ Proto = "allcheck"                       \* every worker
                 THEN /\ scan' = [scan EXCEPT ![w] = Workers \ {w}] /\ Goto(w, "Final")
                 ELSE /\ UNCHANGED scan /\ Goto(w, "Sleep")
            /\ UNCHANGED needspin
  /\ UNCHANGED <<local, slot, inject, permit, ret, target, chk, created>>

Final(w) ==  \* notify_if_work_pending: every queue once more, one per step (worker.rs:1471-1483)
  /\ pc[w] = "Final"
  /\ \E v \in scan[w]:
       IF local[v] > 0 \/ (Lifo = "go" /\ slot[v] = 1)
         THEN /\ scan' = [scan EXCEPT ![w] = {}] /\ Call(w, "Sleep")
         ELSE /\ scan' = [scan EXCEPT ![w] = @ \ {v}]
              /\ Goto(w, IF scan[w] = {v} THEN "FinalInj" ELSE "Final")
              /\ UNCHANGED ret
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, permit, srch, target, chk, needspin, created>>

FinalInj(w) ==
  /\ pc[w] = "FinalInj"
  /\ IF inject > 0 THEN Call(w, "Sleep") ELSE /\ Goto(w, "Sleep") /\ UNCHANGED ret
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, permit, srch, scan, target, chk, needspin, created>>

Sleep(w) ==  \* park: returns when the token is set, and takes it
  /\ pc[w] = "Sleep"
  /\ permit[w]
  /\ permit' = [permit EXCEPT ![w] = FALSE]
  /\ Goto(w, "Woke")
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, srch, scan, ret, target, chk, needspin, created>>

Woke(w) ==  \* transition_from_parked: still on the list: not notified, sleep again; else a searcher
  /\ pc[w] = "Woke"
  /\ IF w \in sleepers
       THEN /\ Goto(w, "Sleep") /\ UNCHANGED srch
       ELSE /\ srch' = [srch EXCEPT ![w] = TRUE] /\ Goto(w, "TrySearch")
  /\ UNCHANGED <<local, slot, inject, nsearch, sleepers, permit, scan, ret, target, chk, needspin, created>>

\* what a worker does by itself, the running task's own steps (Spawn, Finish) apart
Sched(w) == \/ Top(w) \/ StartRun(w) \/ SpawnPush(w) \/ TrySearch(w) \/ Steal(w) \/ ChkInject(w)
            \/ Park(w) \/ Final(w) \/ FinalInj(w) \/ Sleep(w) \/ Woke(w)
            \/ N1(w) \/ N2(w) \/ N3(w)
ExtNotify == ExtPush \/ N1(Ext) \/ N2(Ext) \/ N3(Ext)

Next == \/ \E w \in Workers: Sched(w) \/ Spawn(w) \/ Finish(w)
        \/ ExtSubmit \/ ExtNotify

Spec == Init /\ [][Next]_vars
FairSpec == Spec /\ (\A w \in Workers: WF_vars(Sched(w))) /\ WF_vars(ExtNotify)

-----------------------------------------------------------------------------
(* properties *)

PcW == {"Top", "StartRun", "Run", "SPush", "TrySearch", "Steal", "ChkInject", "Park", "Final", "FinalInj",
        "Sleep", "Woke", "N1", "N2", "N3"}
TypeOK ==
  /\ local \in [Workers -> 0..MaxTasks] /\ slot \in [Workers -> 0..1] /\ inject \in 0..MaxTasks
  /\ nsearch \in 0..N /\ sleepers \subseteq Workers /\ permit \in [Workers -> BOOLEAN]
  /\ \A w \in Workers: pc[w] \in PcW
  /\ pc[Ext] \in {"E0", "EPush", "N1", "N2", "N3"}
  /\ srch \in [Workers -> BOOLEAN] /\ scan \in [Workers -> SUBSET Workers]
  /\ created \in 0..MaxTasks /\ needspin \in BOOLEAN

\* the counter word agrees with what it counts: the searchers, and the sleepers taken off the list
\* by a notify and not yet running again
OnParkPath(w) == pc[w] \in {"Final", "FinalInj", "Sleep", "Woke"} \/ (pc[w] \in {"N1", "N2", "N3"} /\ ret[w] = "Sleep")
CountsOK == nsearch = Cardinality({w \in Workers: srch[w]})
                    + Cardinality({w \in Workers: OnParkPath(w) /\ w \notin sleepers})

\* no task is made up
Tasks == inject + Cardinality({w \in Workers: slot[w] = 1})
TasksOK == \A w \in Workers: local[w] <= created /\ Tasks <= created

\* asleep, without a token, and no notify in progress has it as its target: nothing will wake it
\* (whether or not it is still on the sleeper list: a sleeper taken off the list whose unpark was
\* lost is asleep for good too)
Asleep(w) == pc[w] = "Sleep" /\ ~permit[w] /\ ~\E p \in Procs: target[p] = w
Busy(w) == pc[w] = "Run"                                           \* in a task that may never end
Work == inject > 0 \/ \E v \in Workers: local[v] > 0 \/ slot[v] = 1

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
