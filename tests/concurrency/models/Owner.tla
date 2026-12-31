------------------------------- MODULE Owner -------------------------------
(* The prototype's protocol, which the runtime's was made from: what is built is in Claim.tla.

   The claim of Thunk.tla in the form that keeps a suspension at its present size (D41 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and their verdicts are in
   configurations.tsv): one evaluation, claimed by a compare-and-swap on contag alone; field 0 is the
   function's index, then the OWNER (so that a waiter finds whom to wait for), then the value.

     kind:   THUNK -> IND                      (a byte; UPDATE's store, last, with a release)
     contag: UNEVAL -> BH -> UPD               (16 bits; the claim is CAS UNEVAL -> BH; UPD is the third state)
     f0:     the function's index -> the owner -> the value

   The winner: CAS contag; reads f0 as the function's index; stores itself into f0; runs the body;
   contag := UPD; f0 := value; kind := IND; wakes the fibers on its own waiting list.
   A waiter (its claim failed): reads contag; BH: reads f0 for the owner; VALIDATES (contag still BH:
   so f0 was not yet the value) and checks that what it read is an owner at all (TagCheck: the function
   index is an immediate, an owner a pointer: in the window between the claim and the owner's store f0
   is still the index); if the owner is itself: Loop; else puts itself on the owner's list, LOOKS AGAIN
   (contag still BH and f0 still that owner) and parks unless that failed. contag UPD or UNEVAL: tries
   again from the top.
   Today = TRUE is the tree before it has fibers: whoever finds BH raises Loop (ENTER in
   runtime/register/jit/emit.c), which is wrong as soon as two fibers of one thread force one suspension.
   The body may force the suspension itself (MaySelfForce): the owner then runs the waiter's path.
   The owner may die in the body (OnDeath): "nothing", "poison" (update with the exception) or
   "release" (f0 := the function's index, contag := UNEVAL, wake the list; ReleaseOrder says which of
   the two stores is first).

   OneWorker = FALSE: every forcer is its own worker; any interleaving of their steps.
   OneWorker = TRUE:  the forcers are fibers on ONE worker. One runs at a time; it leaves the worker
   only when it parks, ends, or (MayYield) yields once inside its body: "the owner is a parked fiber".
   No step of the protocol is interrupted by another fiber.

   The collector is not in this model (Thunk.tla has it). Sequential consistency; the waiter's
   validation under weak memory is ../litmus/THUNK-owner.*.late-*. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Forcers,
          OneWorker,     \* TRUE | FALSE
          MayYield,      \* TRUE | FALSE: (one worker) the owner may leave the worker inside its body
          Today,         \* TRUE | FALSE: BH means Loop for whoever finds it
          TagCheck,      \* TRUE | FALSE: a waiter tells the function's index from an owner
          Validate,      \* TRUE | FALSE: a waiter re-reads contag after reading f0
          Recheck,       \* TRUE | FALSE: a waiter looks again after putting itself on the owner's list
          SelfCheck,     \* TRUE | FALSE: a waiter that finds itself the owner raises Loop
          MaySelfForce,  \* TRUE | FALSE: the body may force its own suspension
          OnDeath,       \* "never" | "nothing" | "poison" | "release"
          ReleaseOrder   \* "code_ct" | "ct_code"

ASSUME OneWorker \in BOOLEAN /\ MayYield \in BOOLEAN /\ Today \in BOOLEAN
ASSUME TagCheck \in BOOLEAN /\ Validate \in BOOLEAN /\ Recheck \in BOOLEAN /\ SelfCheck \in BOOLEAN
ASSUME MaySelfForce \in BOOLEAN /\ OnDeath \in {"never", "nothing", "poison", "release"}
ASSUME ReleaseOrder \in {"code_ct", "ct_code"}

\* what a word can hold, all of one shape so that any two can be compared
NoVal == <<"none">>
Code == <<"code">>
ValV == <<"val">>
ValE == <<"exn">>
Own(w) == <<"own", w>>
Owners == {Own(w) : w \in Forcers}
Nobody == "nobody"

VARIABLES
  kind, ct, f0,      \* the suspension
  pc,                \* [Forcers -> STRING]
  code,              \* what a forcer took for the function's index
  own,               \* what a waiter read in f0 for the owner
  res,               \* the value a forcer got
  waitq,             \* [Forcers -> SUBSET Forcers]: the fibers waiting on each owner
  permit,
  nested,            \* [Forcers -> BOOLEAN]: the owner is forcing its own suspension
  starts,            \* how often a body started
  died,              \* a forcer died (bounds the model to one death)
  running,           \* (one worker) the fiber that has the worker, or Nobody
  yielded            \* (one worker) [Forcers -> BOOLEAN]: it has yielded in its body already

pvars == <<kind, ct, f0, pc, code, own, res, waitq, permit, nested, starts, died>>
vars == <<kind, ct, f0, pc, code, own, res, waitq, permit, nested, starts, died, running, yielded>>

Init ==
  /\ kind = "THUNK" /\ ct = "UNEVAL" /\ f0 = Code
  /\ pc = [w \in Forcers |-> "f1"]
  /\ code = [w \in Forcers |-> NoVal]
  /\ own = [w \in Forcers |-> NoVal]
  /\ res = [w \in Forcers |-> NoVal]
  /\ waitq = [w \in Forcers |-> {}]
  /\ permit = [w \in Forcers |-> FALSE]
  /\ nested = [w \in Forcers |-> FALSE]
  /\ starts = 0 /\ died = FALSE
  /\ running = Nobody
  /\ yielded = [w \in Forcers |-> FALSE]

Goto(w, l) == pc' = [pc EXCEPT ![w] = l]

F1(w) ==  \* FORCE: the kind
  /\ pc[w] = "f1"
  /\ Goto(w, IF kind = "IND" THEN "val" ELSE "f2")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, nested, starts, died>>

Val(w) ==  \* K_IND: the value is field 0
  /\ pc[w] = "val"
  /\ res' = [res EXCEPT ![w] = f0]
  /\ Goto(w, "done")
  /\ UNCHANGED <<kind, ct, f0, code, own, waitq, permit, nested, starts, died>>

F2(w) ==  \* ENTER: the claim
  /\ pc[w] = "f2"
  /\ IF ct = "UNEVAL" THEN /\ ct' = "BH" /\ Goto(w, "f3")
                      ELSE /\ UNCHANGED ct /\ Goto(w, "w1")
  /\ UNCHANGED <<kind, f0, code, own, res, waitq, permit, nested, starts, died>>

F3(w) ==  \* the winner alone reads field 0 as the function's index
  /\ pc[w] = "f3"
  /\ code' = [code EXCEPT ![w] = f0]
  /\ Goto(w, "f4")
  /\ UNCHANGED <<kind, ct, f0, own, res, waitq, permit, nested, starts, died>>

F4(w) ==  \* and puts itself there
  /\ pc[w] = "f4"
  /\ f0' = Own(w)
  /\ starts' = starts + 1
  /\ Goto(w, "body")
  /\ UNCHANGED <<kind, ct, code, own, res, waitq, permit, nested, died>>

Finish(w) ==
  /\ pc[w] = "body"
  /\ res' = [res EXCEPT ![w] = ValV]
  /\ Goto(w, "u1")
  /\ UNCHANGED <<kind, ct, f0, code, own, waitq, permit, nested, starts, died>>

SelfForce(w) ==  \* the body forces the suspension it is the body of
  /\ pc[w] = "body" /\ MaySelfForce /\ ~nested[w]
  /\ nested' = [nested EXCEPT ![w] = TRUE]
  /\ Goto(w, "f1")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, starts, died>>

U1(w) == /\ pc[w] = "u1" /\ ct' = "UPD" /\ Goto(w, "u2")
         /\ UNCHANGED <<kind, f0, code, own, res, waitq, permit, nested, starts, died>>
U2(w) == /\ pc[w] = "u2" /\ f0' = res[w] /\ Goto(w, "u3")
         /\ UNCHANGED <<kind, ct, code, own, res, waitq, permit, nested, starts, died>>
U3(w) == /\ pc[w] = "u3" /\ kind' = "IND" /\ Goto(w, "u4")
         /\ UNCHANGED <<ct, f0, code, own, res, waitq, permit, nested, starts, died>>
U4(w) ==  \* wake its list
  /\ pc[w] = "u4"
  /\ permit' = [x \in Forcers |-> permit[x] \/ x \in waitq[w]]
  /\ waitq' = [waitq EXCEPT ![w] = {}]
  /\ Goto(w, "done")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, nested, starts, died>>

W1(w) ==  \* the claim failed: what state is it in?
  /\ pc[w] = "w1"
  /\ Goto(w, IF ct = "BH" THEN (IF Today THEN "loop" ELSE "w2")
             ELSE "f1")                                \* UPD (the value is on its way) or UNEVAL (released): again
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, nested, starts, died>>

W2(w) ==  \* field 0, for the owner
  /\ pc[w] = "w2"
  /\ own' = [own EXCEPT ![w] = f0]
  /\ Goto(w, "w3")
  /\ UNCHANGED <<kind, ct, f0, code, res, waitq, permit, nested, starts, died>>

W3(w) ==  \* validate: contag still BH, and an owner at all
  /\ pc[w] = "w3"
  /\ Goto(w, IF (Validate /\ ct # "BH") \/ (TagCheck /\ own[w] = Code) THEN "f1" ELSE "w4")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, nested, starts, died>>

W4(w) ==  \* itself: Loop. Another: on its list (what is no owner has no list: the waiter is lost, see OwnerOK)
  /\ pc[w] = "w4"
  /\ IF SelfCheck /\ own[w] = Own(w)
       THEN /\ Goto(w, "loop") /\ UNCHANGED waitq
       ELSE /\ waitq' = IF own[w] \in Owners THEN [waitq EXCEPT ![own[w][2]] = @ \cup {w}] ELSE waitq
            /\ Goto(w, IF Recheck THEN "w5" ELSE "park")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, permit, nested, starts, died>>

W5(w) ==  \* look again: still under evaluation ...
  /\ pc[w] = "w5"
  /\ Goto(w, IF ct = "BH" THEN "w6" ELSE "f1")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, nested, starts, died>>

W6(w) ==  \* ... by that same owner
  /\ pc[w] = "w6"
  /\ Goto(w, IF f0 = own[w] THEN "park" ELSE "f1")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, permit, nested, starts, died>>

ParkW(w) ==
  /\ pc[w] = "park"
  /\ permit[w]
  /\ permit' = [permit EXCEPT ![w] = FALSE]
  /\ Goto(w, "f1")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, waitq, nested, starts, died>>

\* a forcer dies: the owner in its body, or whoever raised Loop
Die(w) ==
  /\ \/ pc[w] = "body" /\ OnDeath # "never" /\ ~died
     \/ pc[w] = "loop"
  /\ died' = TRUE
  /\ IF pc[w] = "loop" /\ f0 # Own(w)
       THEN /\ Goto(w, "dead") /\ UNCHANGED res            \* (Today) it is not the owner: nothing of its to undo
       ELSE CASE OnDeath \in {"never", "nothing"} -> /\ Goto(w, "dead") /\ UNCHANGED res
              [] OnDeath = "poison" -> /\ res' = [res EXCEPT ![w] = ValE] /\ Goto(w, "u1")
              [] OnDeath = "release" -> /\ Goto(w, "r1") /\ UNCHANGED res
  /\ UNCHANGED <<kind, ct, f0, code, own, waitq, permit, nested, starts>>

R1(w) ==  \* release, first store
  /\ pc[w] = "r1"
  /\ IF ReleaseOrder = "code_ct" THEN /\ f0' = Code /\ UNCHANGED ct
                                 ELSE /\ ct' = "UNEVAL" /\ UNCHANGED f0
  /\ Goto(w, "r2")
  /\ UNCHANGED <<kind, code, own, res, waitq, permit, nested, starts, died>>

R2(w) ==  \* second store
  /\ pc[w] = "r2"
  /\ IF ReleaseOrder = "code_ct" THEN /\ ct' = "UNEVAL" /\ UNCHANGED f0
                                 ELSE /\ f0' = Code /\ UNCHANGED ct
  /\ Goto(w, "r3")
  /\ UNCHANGED <<kind, code, own, res, waitq, permit, nested, starts, died>>

R3(w) ==  \* wake its list
  /\ pc[w] = "r3"
  /\ permit' = [x \in Forcers |-> permit[x] \/ x \in waitq[w]]
  /\ waitq' = [waitq EXCEPT ![w] = {}]
  /\ Goto(w, "dead")
  /\ UNCHANGED <<kind, ct, f0, code, own, res, nested, starts, died>>

\* the protocol's own steps (what must happen), and all a forcer may do
Must(w) == \/ F1(w) \/ Val(w) \/ F2(w) \/ F3(w) \/ F4(w) \/ Finish(w) \/ U1(w) \/ U2(w) \/ U3(w) \/ U4(w)
           \/ W1(w) \/ W2(w) \/ W3(w) \/ W4(w) \/ W5(w) \/ W6(w) \/ ParkW(w) \/ R1(w) \/ R2(w) \/ R3(w)
           \/ (pc[w] = "loop" /\ Die(w))
May(w) == Must(w) \/ SelfForce(w) \/ Die(w)

-----------------------------------------------------------------------------
(* who has the worker *)

Runs(w) == ~OneWorker \/ running = w
Off(w) == pc[w] \in {"done", "dead"} \/ (pc[w] = "park" /\ ~permit[w])     \* it cannot go on now

Schedule(w) ==  \* the worker is free: a fiber that can go on gets it
  /\ OneWorker /\ running = Nobody /\ ~Off(w)
  /\ running' = w
  /\ UNCHANGED <<pvars, yielded>>

Leave(w) ==  \* the running fiber parked or ended
  /\ OneWorker /\ running = w /\ Off(w)
  /\ running' = Nobody
  /\ UNCHANGED <<pvars, yielded>>

BodyYield(w) ==  \* the owner leaves the worker inside its body (it parks on something else, or is preempted)
  /\ OneWorker /\ MayYield /\ running = w /\ pc[w] = "body" /\ ~yielded[w]
  /\ running' = Nobody
  /\ yielded' = [yielded EXCEPT ![w] = TRUE]
  /\ UNCHANGED pvars

MustStep(w) == Runs(w) /\ Must(w) /\ UNCHANGED <<running, yielded>>
Sched == \E w \in Forcers: Schedule(w) \/ Leave(w)
Next == \/ \E w \in Forcers: (Runs(w) /\ May(w) /\ UNCHANGED <<running, yielded>>) \/ BodyYield(w)
        \/ Sched

Spec == Init /\ [][Next]_vars
FairSpec == Spec /\ (\A w \in Forcers: WF_vars(MustStep(w))) /\ WF_vars(Sched)

-----------------------------------------------------------------------------
TypeOK ==
  /\ kind \in {"THUNK", "IND"} /\ ct \in {"UNEVAL", "BH", "UPD"} /\ f0 \in {Code, ValV, ValE} \cup Owners
  /\ \A w \in Forcers: pc[w] \in {"f1", "val", "f2", "f3", "f4", "body", "u1", "u2", "u3", "u4", "w1", "w2", "w3", "w4",
                                  "w5", "w6", "park", "loop", "r1", "r2", "r3", "done", "dead"}
  /\ starts \in 0..(Cardinality(Forcers) + 1)
  /\ running \in Forcers \cup {Nobody}

\* only a function's index is ever taken for one
EnterOK == \A w \in Forcers: code[w] \in {NoVal, Code}

\* what a waiter acts on as the owner is an owner: not the function's index, not the value
OwnerOK == \A w \in Forcers: pc[w] = "w4" => own[w] \in Owners

\* what a forcer takes for the value is a value
ReadOK == \A w \in Forcers: res[w] \in {NoVal, ValV, ValE}

\* Loop is raised only by the owner forcing its own suspension
LoopOnlySelf == \A w \in Forcers: pc[w] = "loop" => nested[w]

\* the body starts once (not asked where a dead owner releases)
AtMostOnce == starts <= 1

\* nobody sleeps for ever: no state where a forcer sleeps without a token and all the others are done, dead or asleep
Settled(w) == pc[w] \in {"done", "dead"}
Asleep(w) == pc[w] = "park" /\ ~permit[w]
NoStuck == ~((\E w \in Forcers: Asleep(w)) /\ (\A w \in Forcers: Settled(w) \/ Asleep(w)))
AllSettled == <>(\A w \in Forcers: Settled(w))

\* reachability targets (TLC must report each negation violated)
NeverParked == ~(\E w \in Forcers: pc[w] = "park")
NeverParkedOnOffOwner ==   \* (one worker) a fiber waits on an owner that is off the worker inside its body
  ~(\E v, w \in Forcers: pc[v] = "body" /\ yielded[v] /\ running # v /\ pc[w] = "park")
NeverLoop == ~(\E w \in Forcers: pc[w] = "loop")
NeverSecondStart == starts <= 1
=============================================================================
