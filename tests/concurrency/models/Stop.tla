------------------------------- MODULE Stop -------------------------------
(* The stop and the per-worker handshake (D35 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv). The runtime takes Mech = "dekker" for the
   stop; work done on a worker's behalf needs the claim of Mech = "claim".

   A worker is IN ML (running compiled or interpreted code, touching the heap) or OUT of it: inside a
   blocking C call, parked with nothing to run, or waiting at a safepoint. The three ways of being OUT
   are one state here on purpose: the question the protocol answers is the same for each, "may this
   worker be treated as stopped, and what keeps it from starting ML code again".

   A coordinator (any worker: the one whose allocation failed) takes the stop lock by compare-and-swap,
   sets every other worker's poll flag (Rune: VM.stack_room zeroed, VM.interrupt) and
   then needs each worker either stopped (op "stop") or to have run a handler once (op "hs", a
   handshake: scan your own stack, switch your barrier on).

   Mech = "claim" (Go: the scan bit on a goroutine in _Gsyscall, proc.go:6801-6843, and the compare-and-
   swap in exitsyscall, proc.go:4952): the worker's state is one word, OUT -> ML is a compare-and-swap
   by the worker, and the coordinator claims an OUT worker by OUT -> HELD, which makes that compare-
   and-swap fail until the release. A worker in ML is not touched: it polls and goes OUT by itself.
   Mech = "dekker" (HotSpot's thread state with a fence, safepoint.cpp; OCaml 5 uses a lock,
   domain.c:1163-1215): the worker stores ML and THEN reads its poll flag; the coordinator stores the
   poll flag and THEN reads the worker's state. Correct under interleaving; under store buffers both
   sides need a full fence between the store and the load: ../litmus/SB-stop.*. Only "stop" is
   modelled for dekker (a handshake on behalf of a worker needs a claim of some kind anyway).

   A blocking C call may never return and a parked worker may never be woken: CReturns is not fair.
   The stop must not wait for them. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Workers,
          MaxRounds,   \* stops and handshakes ever requested (bounds the model)
          Mech,        \* "claim" | "dekker"
          Bug          \* "none" | "exit_no_cas" (claim) | "exit_no_poll" (claim) | "check_then_set" (dekker)
                       \* | "safe_no_recheck" (dekker) | "loser_spins" | "hs_no_claim" (claim) | "ack_before_clear" (claim)

ASSUME Mech \in {"claim", "dekker"}
ASSUME Bug \in {"none", "exit_no_cas", "exit_no_poll", "check_then_set", "safe_no_recheck", "loser_spins",
                "hs_no_claim", "ack_before_clear"}

None == "none"
Ops == IF Mech = "claim" THEN {"stop", "hs"} ELSE {"stop"}

VARIABLES
  st,        \* [Workers -> {"ML", "OUT", "HELD"}]: the worker's state word
  poll,      \* [Workers -> BOOLEAN]: the flag a worker in ML tests at its poll points
  hsreq,     \* [Workers -> BOOLEAN]: a handshake is asked of this worker and not yet acknowledged
  leader,    \* the stop lock: a worker or None
  op,        \* what the leader is doing: "stop", "hs" or None
  pc,        \* [Workers -> STRING]
  todo,      \* the leader's: workers not yet stopped / acknowledged
  cur,       \* the leader's: the worker it handles a handshake for
  lp,        \* [Workers -> BOOLEAN]: (Bug = check_then_set) the poll flag as read before the store
  stopped,   \* ghost: the leader is inside the stop
  onbehalf,  \* ghost: the worker whose handler the leader is running, or None
  hsrun,     \* ghost: [Workers -> Nat]: handler runs for this worker in the current round
  rounds

vars == <<st, poll, hsreq, leader, op, pc, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

Init ==
  /\ st = [w \in Workers |-> "ML"]
  /\ poll = [w \in Workers |-> FALSE]
  /\ hsreq = [w \in Workers |-> FALSE]
  /\ leader = None /\ op = None
  /\ pc = [w \in Workers |-> "ml"]
  /\ todo = {} /\ cur = None
  /\ lp = [w \in Workers |-> FALSE]
  /\ stopped = FALSE /\ onbehalf = None
  /\ hsrun = [w \in Workers |-> 0]
  /\ rounds = 0

Goto(w, l) == pc' = [pc EXCEPT ![w] = l]
Set(f, w, x) == [f EXCEPT ![w] = x]

-----------------------------------------------------------------------------
(* a worker *)

EnterC(w) ==  \* a blocking C call begins, or the worker parks: OUT by a plain store (only the owner leaves ML)
  /\ pc[w] = "ml"
  /\ st' = Set(st, w, "OUT")
  /\ Goto(w, "inC")
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

CReturns(w) ==  \* the call returns, the parked worker is woken. NOT fair.
  /\ pc[w] = "inC"
  /\ Goto(w, "exitC")
  /\ UNCHANGED <<st, poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

ExitC(w) ==  \* back into ML
  /\ pc[w] = "exitC"
  /\ IF Mech = "claim"
       THEN IF Bug = "exit_no_cas"
              THEN /\ st' = Set(st, w, "ML") /\ Goto(w, "ml") /\ UNCHANGED lp       \* a plain store
              ELSE /\ st[w] = "OUT"                                                  \* the compare-and-swap; fails while HELD
                   /\ st' = Set(st, w, "ML") /\ UNCHANGED lp
                   /\ Goto(w, IF Bug = "exit_no_poll" THEN "ml" ELSE "exitC2")         \* then the poll flag
       ELSE IF Bug = "check_then_set"
              THEN /\ lp' = Set(lp, w, poll[w]) /\ Goto(w, "exitC2") /\ UNCHANGED st   \* the load first
              ELSE /\ st' = Set(st, w, "ML") /\ Goto(w, "exitC2") /\ UNCHANGED lp      \* the store first
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, stopped, onbehalf, hsrun, rounds>>

ExitC2(w) ==  \* the return path looks at the poll flag (dekker: the other half of store-then-load; claim: so that
              \* a worker that makes C calls back to back cannot keep ahead of the coordinator's claim)
  /\ pc[w] = "exitC2"
  /\ IF Bug = "check_then_set"
       THEN IF lp[w] THEN /\ Goto(w, "safe") /\ UNCHANGED st
                     ELSE /\ st' = Set(st, w, "ML") /\ Goto(w, "ml")
       ELSE IF poll[w]
              THEN IF hsreq[w] THEN /\ Goto(w, "hs1") /\ UNCHANGED st           \* a handshake: it runs it itself
                               ELSE /\ st' = Set(st, w, "OUT") /\ Goto(w, "safe")
              ELSE /\ Goto(w, "ml") /\ UNCHANGED st
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

Poll(w) ==  \* a poll point in ML finds the flag set: a handshake it runs itself, or a stop it goes OUT for
  /\ pc[w] = "ml"
  /\ poll[w]
  /\ IF hsreq[w] THEN /\ Goto(w, "hs1") /\ UNCHANGED st
                 ELSE /\ st' = Set(st, w, "OUT") /\ Goto(w, "safe")
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

\* the worker runs its own handler, clears its poll flag and acknowledges. The order of the last two
\* is the point: the flag has two writers (the leader sets it, the worker clears it).
HsSelf1(w) ==
  /\ pc[w] = "hs1"
  /\ hsrun' = Set(hsrun, w, hsrun[w] + 1)
  /\ IF Bug = "ack_before_clear" THEN /\ hsreq' = Set(hsreq, w, FALSE) /\ UNCHANGED poll
                                 ELSE /\ poll' = Set(poll, w, FALSE) /\ UNCHANGED hsreq
  /\ Goto(w, "hs2")
  /\ UNCHANGED <<st, leader, op, todo, cur, lp, stopped, onbehalf, rounds>>

HsSelf2(w) ==
  /\ pc[w] = "hs2"
  /\ IF Bug = "ack_before_clear" THEN /\ poll' = Set(poll, w, FALSE) /\ UNCHANGED hsreq
                                 ELSE /\ hsreq' = Set(hsreq, w, FALSE) /\ UNCHANGED poll
  /\ Goto(w, "ml")
  /\ UNCHANGED <<st, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

Safe(w) ==  \* waiting at a safepoint until the flag is clear, then back as from C
  /\ pc[w] = "safe"
  /\ ~poll[w]
  /\ IF Mech = "claim"
       THEN /\ st[w] = "OUT" /\ st' = Set(st, w, "ML") /\ Goto(w, "ml")
       ELSE IF Bug = "safe_no_recheck"
              THEN /\ Goto(w, "safe2") /\ UNCHANGED st      \* saw the flag clear; the store of ML is its next step
              ELSE /\ Goto(w, "exitC") /\ UNCHANGED st
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

Safe2(w) ==  \* (Bug = safe_no_recheck) ML stored without looking at the flag again
  /\ pc[w] = "safe2"
  /\ st' = Set(st, w, "ML") /\ Goto(w, "ml")
  /\ UNCHANGED <<poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

-----------------------------------------------------------------------------
(* a coordinator *)

Request(w) ==  \* an allocation fails, a cycle wants to begin
  /\ pc[w] = "ml"
  /\ rounds < MaxRounds
  /\ Goto(w, "req")
  /\ UNCHANGED <<st, poll, hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

Req(w) ==  \* the stop lock, by compare-and-swap. The loser goes OUT, as if it had polled.
  /\ pc[w] = "req"
  /\ IF leader = None
       THEN /\ leader' = w
            /\ rounds' = rounds + 1
            /\ \E o \in Ops: op' = o
            /\ Goto(w, "L_arm")
            /\ UNCHANGED st
       ELSE /\ Bug # "loser_spins"            \* loser_spins: it waits for the lock in ML and never polls
            /\ st' = Set(st, w, "OUT")
            /\ Goto(w, "safe")
            /\ UNCHANGED <<leader, rounds, op>>
  /\ UNCHANGED <<poll, hsreq, todo, cur, lp, stopped, onbehalf, hsrun>>

LArm(w) ==
  /\ pc[w] = "L_arm"
  /\ poll' = [v \in Workers |-> IF v = w THEN poll[v] ELSE TRUE]
  /\ hsreq' = [v \in Workers |-> op = "hs" /\ v # w]
  /\ hsrun' = [v \in Workers |-> 0]
  /\ todo' = Workers \ {w}
  /\ Goto(w, "L_wait")
  /\ UNCHANGED <<st, leader, op, cur, lp, stopped, onbehalf, rounds>>

LWaitStop(w) ==  \* one worker at a time: an OUT worker is claimed (claim) or counted (dekker); an ML worker is waited for
  /\ pc[w] = "L_wait" /\ op = "stop"
  /\ \E v \in todo:
       /\ st[v] = "OUT"
       /\ st' = IF Mech = "claim" THEN Set(st, v, "HELD") ELSE st
       /\ todo' = todo \ {v}
  /\ UNCHANGED <<poll, hsreq, leader, op, pc, cur, lp, stopped, onbehalf, hsrun, rounds>>

LWaitHs(w) ==  \* a worker that acknowledged is done; an OUT worker is claimed, to run its handler for it
  /\ pc[w] = "L_wait" /\ op = "hs"
  /\ \E v \in todo:
       \/ /\ ~hsreq[v]
          /\ todo' = todo \ {v}
          /\ UNCHANGED <<st, pc, cur>>
       \/ /\ hsreq[v]
          /\ st[v] = "OUT"
          /\ st' = IF Bug = "hs_no_claim" THEN st ELSE Set(st, v, "HELD")
          /\ cur' = v
          /\ Goto(w, "L_behalf1")
          /\ UNCHANGED todo
  /\ UNCHANGED <<poll, hsreq, leader, op, lp, stopped, onbehalf, hsrun, rounds>>

LBehalf1(w) ==  \* holding it: is the handshake still wanted? (it may have run it itself and gone OUT since)
  /\ pc[w] = "L_behalf1"
  /\ IF hsreq[cur]
       THEN /\ onbehalf' = cur /\ Goto(w, "L_behalf2") /\ UNCHANGED <<st, todo, cur>>
       ELSE /\ st' = IF Bug = "hs_no_claim" THEN st ELSE Set(st, cur, "OUT")
            /\ todo' = todo \ {cur} /\ cur' = None /\ Goto(w, "L_wait") /\ UNCHANGED onbehalf
  /\ UNCHANGED <<poll, hsreq, leader, op, lp, stopped, hsrun, rounds>>

LBehalf2(w) ==  \* the handler has run on the worker's state; clear, acknowledge, release
  /\ pc[w] = "L_behalf2"
  /\ hsrun' = Set(hsrun, cur, hsrun[cur] + 1)
  /\ hsreq' = Set(hsreq, cur, FALSE)
  /\ poll' = Set(poll, cur, FALSE)
  /\ st' = IF Bug = "hs_no_claim" THEN st ELSE Set(st, cur, "OUT")
  /\ onbehalf' = None
  /\ todo' = todo \ {cur} /\ cur' = None
  /\ Goto(w, "L_wait")
  /\ UNCHANGED <<leader, op, lp, stopped, rounds>>

LAll(w) ==  \* everybody is in
  /\ pc[w] = "L_wait" /\ todo = {}
  /\ IF op = "stop" THEN /\ stopped' = TRUE /\ Goto(w, "L_gc")
                    ELSE /\ UNCHANGED stopped /\ Goto(w, "L_rel")
  /\ UNCHANGED <<st, poll, hsreq, leader, op, todo, cur, lp, onbehalf, hsrun, rounds>>

LGc(w) ==  \* the collection, inside the stop
  /\ pc[w] = "L_gc"
  /\ stopped' = FALSE
  /\ Goto(w, "L_rel")
  /\ UNCHANGED <<st, poll, hsreq, leader, op, todo, cur, lp, onbehalf, hsrun, rounds>>

LRel(w) ==  \* release: flags cleared, claims dropped
  /\ pc[w] = "L_rel"
  /\ poll' = IF op = "stop" THEN [v \in Workers |-> FALSE] ELSE poll
  /\ st' = [v \in Workers |-> IF st[v] = "HELD" THEN "OUT" ELSE st[v]]
  /\ Goto(w, "L_unlock")
  /\ UNCHANGED <<hsreq, leader, op, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

LUnlock(w) ==
  /\ pc[w] = "L_unlock"
  /\ leader' = None /\ op' = None
  /\ Goto(w, "ml")
  /\ UNCHANGED <<st, poll, hsreq, todo, cur, lp, stopped, onbehalf, hsrun, rounds>>

-----------------------------------------------------------------------------
Fair(w) == \/ ExitC(w) \/ ExitC2(w) \/ Poll(w) \/ HsSelf1(w) \/ HsSelf2(w) \/ Safe(w) \/ Safe2(w) \/ Req(w)
           \/ LArm(w) \/ LWaitStop(w) \/ LWaitHs(w) \/ LBehalf1(w) \/ LBehalf2(w) \/ LAll(w) \/ LGc(w)
           \/ LRel(w) \/ LUnlock(w)
Next == \E w \in Workers: Fair(w) \/ EnterC(w) \/ CReturns(w) \/ Request(w)

Spec == Init /\ [][Next]_vars
FairSpec == Spec /\ \A w \in Workers: WF_vars(Fair(w))

-----------------------------------------------------------------------------
(* properties *)

TypeOK ==
  /\ st \in [Workers -> {"ML", "OUT", "HELD"}] /\ poll \in [Workers -> BOOLEAN] /\ hsreq \in [Workers -> BOOLEAN]
  /\ leader \in Workers \cup {None} /\ op \in {"stop", "hs", None}
  /\ \A w \in Workers: pc[w] \in {"ml", "inC", "exitC", "exitC2", "safe", "safe2", "hs1", "hs2", "req", "L_arm", "L_wait",
                                  "L_behalf1", "L_behalf2", "L_gc", "L_rel", "L_unlock"}
  /\ todo \subseteq Workers /\ cur \in Workers \cup {None}
  /\ stopped \in BOOLEAN /\ onbehalf \in Workers \cup {None}
  /\ hsrun \in [Workers -> 0..3] /\ rounds \in 0..MaxRounds

\* its own code runs: ML, or the runtime on its own stack; under "claim" also the return path once the state word
\* says ML (the compare-and-swap succeeded). Under "dekker" the worker on the return path has stored ML and not
\* yet read the flag: it has run no ML code and will not before it has looked, so it does not count.
InML(w) == pc[w] \in {"ml", "hs1", "hs2", "req"} \/ (Mech = "claim" /\ pc[w] = "exitC2" /\ st[w] = "ML")

\* no worker runs ML code inside the stop
StopSafe == stopped => \A v \in Workers: ~InML(v)

\* the leader runs a worker's handler only while that worker is out of ML
HsExclusive == onbehalf # None => ~InML(onbehalf)

\* a handler runs at most once per worker per round, and exactly once by the time the round ends
HsOnce ==
  /\ \A v \in Workers: hsrun[v] <= 1
  /\ \A w \in Workers: (pc[w] = "L_rel" /\ op = "hs") => \A v \in Workers \ {w}: hsrun[v] = 1

\* one coordinator at a time
OneLeader == Cardinality({w \in Workers: pc[w] \in {"L_arm", "L_wait", "L_behalf1", "L_behalf2", "L_gc", "L_rel", "L_unlock"}}) <= 1

\* every round ends: the stop is reached and left, whatever the workers in C do
RoundEnds == [](leader # None => <>(leader = None))
\* every worker is released: no claim and no safepoint wait lasts for ever
Released == \A v \in Workers: /\ [](st[v] = "HELD" => <>(st[v] # "HELD"))
                              /\ [](pc[v] = "safe" => <>(pc[v] # "safe"))

\* reachability targets (TLC must report each negation violated)
NeverStopped == ~stopped
NeverTwoRounds == ~(rounds = MaxRounds /\ leader = None /\ \A w \in Workers: pc[w] = "ml")
NeverBehalf == onbehalf = None

Sym == Permutations(Workers)
=============================================================================
