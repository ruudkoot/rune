------------------------------- MODULE Thunk -------------------------------
(* A suspension forced by several workers while a snapshot marker runs (D41 of
   docs/plans/concurrent-runtime/concurrent-runtime.md; the configurations and
   their verdicts are in configurations.tsv, where "today" is the tree before
   it has a claim).

   The heap, all of it old (not young) when the model starts:
       G --f--> T (the suspension) --f1--> A (what it captured) --f--> B
   T's header is one word: UNEVAL (K_THUNK, THUNK_UNEVALUATED), CLAIMED (a new state: somebody runs it,
   its captures are still the collector's to follow), BH (K_THUNK, THUNK_BLACKHOLE: its captures are let
   go) or IND (K_IND).
   T.f0 is "code" (the function's index, no pointer). The value goes over it (ValueSlot = "f0", the tree
   today) or into a word of its own, fv (ValueSlot = "sep", as GHC's thunk header has one).
   The collector's view of T (obj_scanned_fields, runtime/value.h): UNEVAL and CLAIMED: every
   field; BH: nothing; IND: the value word alone.

   A forcer reads the header. IND: reads the value word, done. CLAIMED or BH: registers as a waiter, looks
   at the header AGAIN, and parks on its token unless it is IND by then. UNEVAL:
     Claim = "entry":  compare-and-swap before the body runs: to BH at once (ClaimState = "bh") or to
                       CLAIMED (ClaimState = "claimed"), the body's BLACKHOLE then being the plain store
                       CLAIMED -> BH it is today, after the captures are read.
     Claim = "update": the body runs unclaimed; compare-and-swap UNEVAL -> BH before the update, the loser
                       dropping its result (GHC's shape; the body may run more than once).
     Claim = "none":   no claim at all, every forcer updates (the tree today under two threads; lazy ML's
                       suspension that says UPDATE and never BLACKHOLE).
   ENTER takes field 0 for the function's index and reads the capture into the frame ("caps"). The body's
   value is A, B or a fresh object. The update is two stores: Order = "value_kind" or "kind_value" (the
   latter is obj_become_ind today, runtime/value.h). The owner then takes the waiters and sets
   their tokens.

   The marker (the low-pause collector's cycle, runtime/gc/cycle.c): begins from the roots (G and every
   forcer's frame) with a snapshot of what is reachable; takes a gray object, reads its header, then its
   fields one step at a time; ends when nothing is gray, and what is not marked is freed. While it marks,
   a suspension that goes BH has its capture shaded (vm_blackhole, runtime/vm.h; BhOrder says
   whether before or after the header's store) and a fresh object is allocated marked.

   Handshake = TRUE: a cycle begins and ends only where no forcer is inside a no-safepoint window: a stop
   or a handshake with every worker, as "in the pause of a minor collection" is today (cycle.c).
   Handshake = FALSE: the marker flips the flag by itself.
   The windows are: a barrier's test to its store (always), and, where CapsWindow = TRUE, the header's
   test (or the claim) to the read of the captures: no poll between FORCE/ENTER and the body's ENV reads.

   OnDeath: the forcer that runs the body may die (an exception out of the body, a cancellation), once:
   "never": it does not. "nothing": it leaves the suspension as it is. "poison": it updates the
   suspension with the exception ("EXN"), as a value, and wakes the waiters. "release": while the header
   is still CLAIMED (the captures are intact) it puts UNEVAL back and wakes the waiters, who claim in
   their turn; once it is BH the captures are let go and it can only poison.

   Sequential consistency. Value-then-kind against a reader under weak memory: the litmus tests
   ../litmus/THUNK-upd-*. The three-state protocol with the owner in field 0 is Owner.tla. *)
EXTENDS Naturals, FiniteSets, TLC

CONSTANTS Forcers,
          Claim,      \* "entry" | "update" | "none"
          ClaimState, \* "bh" | "claimed"   (Claim = entry only)
          CapsWindow, \* TRUE | FALSE
          Order,      \* "value_kind" | "kind_value"
          BhOrder,    \* "shade_cas" | "cas_shade": the capture shaded before or after the header goes BH
          Handshake,  \* TRUE | FALSE
          ValueSlot,  \* "f0" | "sep"
          OnDeath,    \* "never" | "nothing" | "poison" | "release"
          Bug         \* "none" | "no_recheck" | "no_shade" | "recheck_ind_only" (the waiter's second look tests
                      \* for IND alone: what the model had until a dead owner's release showed it wrong)

ASSUME Claim \in {"entry", "update", "none"} /\ ClaimState \in {"bh", "claimed"} /\ CapsWindow \in BOOLEAN
ASSUME Order \in {"value_kind", "kind_value"} /\ BhOrder \in {"shade_cas", "cas_shade"}
ASSUME Handshake \in BOOLEAN /\ ValueSlot \in {"f0", "sep"}
ASSUME Bug \in {"none", "no_recheck", "no_shade", "recheck_ind_only"}
ASSUME OnDeath \in {"never", "nothing", "poison", "release"}

None == "none"
\* the object forcer w would allocate: named by the forcer itself (a model value, which TLC can compare with
\* the strings that name everything else)
Fresh == [w \in Forcers |-> w]
FreshObjs == Forcers
Objs == {"G", "T", "A", "B"} \cup FreshObjs
HasFields(o) == o \in {"G", "T", "A"}
TwoPhase == Claim = "entry" /\ ClaimState = "claimed"

VARIABLES
  hdr, f0,            \* T's header word and first field
  fv,                 \* T's value word where it has one of its own (ValueSlot = sep); "unit" until then
  waiters, permit,    \* who waits for T; each forcer's token
  pc, reg, res, h,    \* per forcer: control, frame (roots), the value it got, the header it read
  code,               \* per forcer: what it took for the function's index when it entered (ghost)
  evals,              \* ghost: how often the body ran
  allocd,             \* objects that exist
  mphase,             \* "idle" | "mark" | "swept"
  marked, gray,       \* the marker's marks and its gray set
  mscan, mleft,       \* the object it is scanning and the fields of it still to read
  snapshot,           \* ghost: what was reachable when the cycle began
  freed               \* what the cycle's end freed

tvars == <<hdr, f0, fv>>
fvars == <<pc, reg, res, h, code>>
mvars == <<mphase, marked, gray, mscan, mleft, snapshot, freed>>
vars == <<hdr, f0, fv, waiters, permit, pc, reg, res, h, code, evals, allocd, mphase, marked, gray, mscan,
          mleft, snapshot, freed>>

Init ==
  /\ hdr = "UNEVAL" /\ f0 = "code" /\ fv = "unit"
  /\ waiters = {} /\ permit = [w \in Forcers |-> FALSE]
  /\ pc = [w \in Forcers |-> "read"]
  /\ reg = [w \in Forcers |-> {"T"}]
  /\ res = [w \in Forcers |-> None]
  /\ h = [w \in Forcers |-> None]
  /\ code = [w \in Forcers |-> None]
  /\ evals = 0
  /\ allocd = {"G", "T", "A", "B"}
  /\ mphase = "idle" /\ marked = {} /\ gray = {}
  /\ mscan = None /\ mleft = {}
  /\ snapshot = {} /\ freed = {}

Marking == mphase = "mark"

ValNow == IF ValueSlot = "f0" THEN f0 ELSE fv        \* the word an indirection's value is in
PtrSet(x) == IF x \in Objs THEN {x} ELSE {}
\* the fields the collector follows, as pointers, in the heap as it is now
TFields == IF hdr \in {"UNEVAL", "CLAIMED"} THEN {"A"} \cup PtrSet(f0) \cup PtrSet(fv)
           ELSE IF hdr = "IND" THEN PtrSet(ValNow)
           ELSE {}
Succ(o) == IF o = "G" THEN {"T"} ELSE IF o = "T" THEN TFields ELSE IF o = "A" THEN {"B"} ELSE {}
RECURSIVE ReachN(_, _)
ReachN(S, n) == IF n = 0 THEN S ELSE ReachN(S \cup UNION {Succ(o) : o \in S}, n - 1)
Reach(S) == ReachN(S, Cardinality(Objs))
Roots == {"G"} \cup UNION {reg[w] : w \in Forcers}

\* shade a set of objects: marked, and gray where they have fields and were not marked
ShadeM(S) == marked \cup S
ShadeG(S) == gray \cup {o \in S : o \notin marked /\ HasFields(o)}

Goto(w, l) == pc' = [pc EXCEPT ![w] = l]

\* inside a no-safepoint window
InWindow(w) == \/ pc[w] \in {"cas", "shade2", "upd0", "upd1", "upd2"}
               \/ CapsWindow /\ pc[w] \in {"shade", "ccas", "caps"}
AtSafepoints == \A w \in Forcers: ~InWindow(w)

-----------------------------------------------------------------------------
(* a forcer *)

Read(w) ==
  /\ pc[w] = "read"
  /\ h' = [h EXCEPT ![w] = hdr]
  /\ Goto(w, CASE hdr = "IND" -> "ind"
               [] hdr \in {"BH", "CLAIMED"} -> "wait1"
               [] hdr = "UNEVAL" -> IF Claim # "entry" THEN "caps"
                                    ELSE IF ClaimState = "bh" THEN "shade" ELSE "ccas")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, code, evals, allocd, mvars>>

Ind(w) ==  \* the header said IND: the value is in the value word; the forcer is done and keeps the value alone
  /\ pc[w] = "ind"
  /\ res' = [res EXCEPT ![w] = ValNow]
  /\ reg' = [reg EXCEPT ![w] = PtrSet(ValNow)]
  /\ Goto(w, "done")
  /\ UNCHANGED <<tvars, waiters, permit, h, code, evals, allocd, mvars>>

CCas(w) ==  \* two-phase claim: UNEVAL -> CLAIMED; the captures stay the collector's
  /\ pc[w] = "ccas"
  /\ IF hdr = "UNEVAL" THEN /\ hdr' = "CLAIMED" /\ Goto(w, "caps")
                       ELSE /\ UNCHANGED hdr /\ Goto(w, "read")
  /\ UNCHANGED <<f0, fv, waiters, permit, reg, res, h, code, evals, allocd, mvars>>

Caps(w) ==  \* ENTER: field 0 taken for the function's index, the capture read into the frame
  /\ pc[w] = "caps"
  /\ code' = [code EXCEPT ![w] = f0]
  /\ reg' = [reg EXCEPT ![w] = @ \cup {"A"}]
  /\ Goto(w, IF TwoPhase THEN "shade" ELSE "eval")
  /\ UNCHANGED <<tvars, waiters, permit, res, h, evals, allocd, mvars>>

\* going BH: the capture shaded (if a cycle marks) and the header's store, in the order BhOrder says
ShadeCapture == IF Marking /\ Bug # "no_shade"
                  THEN /\ marked' = ShadeM({"A"}) /\ gray' = ShadeG({"A"})
                  ELSE UNCHANGED <<marked, gray>>

Shade(w) ==  \* before the header's store (BhOrder = shade_cas), or skipped
  /\ pc[w] = "shade"
  /\ IF BhOrder = "shade_cas" THEN ShadeCapture ELSE UNCHANGED <<marked, gray>>
  /\ Goto(w, "cas")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, h, code, evals, allocd, mphase, mscan, mleft, snapshot, freed>>

AfterBH(w) == IF BhOrder = "cas_shade" THEN "shade2" ELSE
              IF TwoPhase THEN "eval" ELSE IF Claim = "entry" THEN "caps" ELSE "upd1"

Cas(w) ==  \* the header goes BH: the owner's plain store (two-phase) or the claim's compare-and-swap
  /\ pc[w] = "cas"
  /\ IF TwoPhase
       THEN /\ hdr' = "BH" /\ Goto(w, AfterBH(w))
       ELSE IF hdr = "UNEVAL"
              THEN /\ hdr' = "BH" /\ Goto(w, AfterBH(w))
              ELSE /\ UNCHANGED hdr /\ Goto(w, "read")       \* lost: somebody else has it; start again
  /\ UNCHANGED <<f0, fv, waiters, permit, reg, res, h, code, evals, allocd, mvars>>

Shade2(w) ==  \* after the header's store (BhOrder = cas_shade)
  /\ pc[w] = "shade2"
  /\ ShadeCapture
  /\ Goto(w, IF TwoPhase THEN "eval" ELSE IF Claim = "entry" THEN "caps" ELSE "upd1")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, h, code, evals, allocd, mphase, mscan, mleft, snapshot, freed>>

EvalPoisoned(w) ==  \* (it died while CLAIMED and poisons: no body, straight to the update)
  /\ pc[w] = "eval" /\ res[w] = "EXN"
  /\ Goto(w, "upd1")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, h, code, evals, allocd, mvars>>

Eval(w) ==  \* the body: its value is the capture, something the capture reaches, or a fresh object
  /\ pc[w] = "eval" /\ res[w] # "EXN"
  /\ evals' = evals + 1
  /\ \/ /\ res' = [res EXCEPT ![w] = "A"]
        /\ UNCHANGED <<reg, allocd, marked>>
     \/ /\ res' = [res EXCEPT ![w] = "B"]
        /\ reg' = [reg EXCEPT ![w] = @ \cup {"B"}]
        /\ UNCHANGED <<allocd, marked>>
     \/ /\ Fresh[w] \notin allocd
        /\ res' = [res EXCEPT ![w] = Fresh[w]]
        /\ reg' = [reg EXCEPT ![w] = @ \cup {Fresh[w]}]
        /\ allocd' = allocd \cup {Fresh[w]}
        /\ marked' = IF Marking THEN marked \cup {Fresh[w]} ELSE marked    \* allocated black
  /\ Goto(w, CASE Claim = "entry" -> "upd1"
               [] Claim = "update" -> "shade"
               [] Claim = "none" -> "upd0")
  /\ UNCHANGED <<tvars, waiters, permit, h, code, mphase, gray, mscan, mleft, snapshot, freed>>

Upd0(w) ==  \* Claim = none: the update's barrier (obj_become_ind): what the collector followed is let go
  /\ pc[w] = "upd0"
  /\ IF Marking /\ Bug # "no_shade"
       THEN /\ marked' = ShadeM(TFields) /\ gray' = ShadeG(TFields)
       ELSE UNCHANGED <<marked, gray>>
  /\ Goto(w, "upd1")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, h, code, evals, allocd, mphase, mscan, mleft, snapshot, freed>>

StoreValue(w) == IF ValueSlot = "f0" THEN /\ f0' = res[w] /\ UNCHANGED fv
                                     ELSE /\ fv' = res[w] /\ UNCHANGED f0

Upd1(w) ==  \* the first of the update's two stores
  /\ pc[w] = "upd1"
  /\ IF Order = "value_kind" THEN /\ StoreValue(w) /\ UNCHANGED hdr
                             ELSE /\ hdr' = "IND" /\ UNCHANGED <<f0, fv>>
  /\ Goto(w, "upd2")
  /\ UNCHANGED <<waiters, permit, reg, res, h, code, evals, allocd, mvars>>

Upd2(w) ==  \* the second
  /\ pc[w] = "upd2"
  /\ IF Order = "value_kind" THEN /\ hdr' = "IND" /\ UNCHANGED <<f0, fv>>
                             ELSE /\ StoreValue(w) /\ UNCHANGED hdr
  /\ Goto(w, "wake")
  /\ UNCHANGED <<waiters, permit, reg, res, h, code, evals, allocd, mvars>>

Wake(w) ==  \* take the waiters and set their tokens; the body's frame is popped: the forcer keeps its value alone
  /\ pc[w] = "wake"
  /\ permit' = [x \in Forcers |-> permit[x] \/ x \in waiters]
  /\ waiters' = {}
  /\ reg' = [reg EXCEPT ![w] = PtrSet(res[w])]
  /\ Goto(w, "done")
  /\ UNCHANGED <<tvars, res, h, code, evals, allocd, mvars>>

Wait1(w) ==  \* T is under evaluation by another: register
  /\ pc[w] = "wait1"
  /\ waiters' = waiters \cup {w}
  /\ Goto(w, IF Bug = "no_recheck" THEN "park" ELSE "wait2")
  /\ UNCHANGED <<tvars, permit, reg, res, h, code, evals, allocd, mvars>>

Wait2(w) ==  \* look again: the update, or a dead owner's release, may have come between the first look and the
             \* registration: anything but "still under evaluation" is a reason not to sleep
  /\ pc[w] = "wait2"
  /\ Goto(w, IF hdr = "IND" THEN "ind"
             ELSE IF hdr = "UNEVAL" /\ Bug # "recheck_ind_only" THEN "read"
             ELSE "park")
  /\ UNCHANGED <<tvars, waiters, permit, reg, res, h, code, evals, allocd, mvars>>

ParkW(w) ==
  /\ pc[w] = "park"
  /\ permit[w]
  /\ permit' = [permit EXCEPT ![w] = FALSE]
  /\ Goto(w, "read")
  /\ UNCHANGED <<tvars, waiters, reg, res, h, code, evals, allocd, mvars>>

NobodyDied == \A x \in Forcers: pc[x] # "dead" /\ res[x] # "EXN"

DieInBody(w) ==  \* the body fails or its fiber is cancelled, the header being BH (or UNEVAL where nobody claims)
  /\ pc[w] = "eval" /\ OnDeath # "never" /\ NobodyDied
  /\ evals' = evals + 1
  /\ IF OnDeath = "nothing" \/ Claim = "none"
       THEN /\ Goto(w, "dead") /\ UNCHANGED res             \* no claim: there is nothing to undo
            /\ reg' = [reg EXCEPT ![w] = {}]                \* its frames are gone
       ELSE /\ res' = [res EXCEPT ![w] = "EXN"]             \* the exception is the suspension's value
            /\ Goto(w, IF Claim = "entry" THEN "upd1" ELSE "shade")
            /\ UNCHANGED reg
  /\ UNCHANGED <<tvars, waiters, permit, h, code, allocd, mvars>>

DieClaimed(w) ==  \* two-phase claim: it dies between the claim and its BLACKHOLE, the captures still followed
  /\ pc[w] = "caps" /\ TwoPhase /\ OnDeath # "never" /\ NobodyDied
  /\ CASE OnDeath = "nothing" -> /\ Goto(w, "dead") /\ UNCHANGED <<hdr, res, permit, waiters>>
                                 /\ reg' = [reg EXCEPT ![w] = {}]
       [] OnDeath = "release" -> /\ hdr' = "UNEVAL"
                                 /\ permit' = [x \in Forcers |-> permit[x] \/ x \in waiters]
                                 /\ waiters' = {}
                                 /\ reg' = [reg EXCEPT ![w] = {}]
                                 /\ Goto(w, "dead") /\ UNCHANGED res
       [] OnDeath = "poison" -> /\ res' = [res EXCEPT ![w] = "EXN"]
                                /\ Goto(w, "shade") /\ UNCHANGED <<hdr, permit, waiters, reg>>
  /\ UNCHANGED <<f0, fv, h, code, evals, allocd, mvars>>

ForcerStep(w) == \/ Read(w) \/ Ind(w) \/ CCas(w) \/ Caps(w) \/ Shade(w) \/ Cas(w) \/ Shade2(w) \/ Eval(w)
                 \/ Upd0(w) \/ Upd1(w) \/ Upd2(w) \/ Wake(w) \/ Wait1(w) \/ Wait2(w) \/ ParkW(w)
                 \/ EvalPoisoned(w)
Dies(w) == DieInBody(w) \/ DieClaimed(w)

-----------------------------------------------------------------------------
(* the marker *)

MStart ==
  /\ mphase = "idle"
  /\ Handshake => AtSafepoints
  /\ mphase' = "mark"
  /\ marked' = Roots
  /\ gray' = {o \in Roots : HasFields(o)}
  /\ snapshot' = Reach(Roots)
  /\ UNCHANGED <<tvars, waiters, permit, fvars, evals, allocd, mscan, mleft, freed>>

MTake ==  \* a gray object: its header read, which says which fields to read
  /\ Marking /\ mscan = None /\ gray # {}
  /\ \E o \in gray:
       /\ gray' = gray \ {o}
       /\ mscan' = o
       /\ mleft' = IF o = "T" THEN (CASE hdr \in {"UNEVAL", "CLAIMED"} -> {"f0", "f1", "fv"}
                                      [] hdr = "IND" -> {IF ValueSlot = "f0" THEN "f0" ELSE "fv"}
                                      [] hdr = "BH" -> {})
                   ELSE {"f"}
  /\ UNCHANGED <<tvars, waiters, permit, fvars, evals, allocd, mphase, marked, snapshot, freed>>

FieldVal(o, fl) == IF o = "G" THEN "T" ELSE IF o = "A" THEN "B"
                   ELSE IF fl = "f1" THEN "A" ELSE IF fl = "fv" THEN fv ELSE f0

MField ==  \* one field read, and what it points to shaded (a slot says itself whether it is a pointer)
  /\ Marking /\ mscan # None
  /\ IF mleft = {}
       THEN /\ mscan' = None /\ UNCHANGED <<mleft, marked, gray>>
       ELSE \E fl \in mleft:
              LET x == FieldVal(mscan, fl) IN
              /\ mleft' = mleft \ {fl}
              /\ IF x \in Objs THEN /\ marked' = ShadeM({x}) /\ gray' = ShadeG({x})
                               ELSE UNCHANGED <<marked, gray>>
              /\ UNCHANGED mscan
  /\ UNCHANGED <<tvars, waiters, permit, fvars, evals, allocd, mphase, snapshot, freed>>

MEnd ==  \* nothing is gray: what is not marked is freed
  /\ Marking /\ mscan = None /\ gray = {}
  /\ Handshake => AtSafepoints
  /\ mphase' = "swept"
  /\ freed' = allocd \ marked
  /\ UNCHANGED <<tvars, waiters, permit, fvars, evals, allocd, marked, gray, mscan, mleft, snapshot>>

MarkerStep == MStart \/ MTake \/ MField \/ MEnd

Next == (\E w \in Forcers: ForcerStep(w) \/ Dies(w)) \/ MarkerStep
Spec == Init /\ [][Next]_vars
FairSpec == Spec /\ (\A w \in Forcers: WF_vars(ForcerStep(w))) /\ WF_vars(MarkerStep)

-----------------------------------------------------------------------------
(* properties *)

TypeOK ==
  /\ hdr \in {"UNEVAL", "CLAIMED", "BH", "IND"} /\ f0 \in {"code", "EXN"} \cup Objs /\ fv \in {"unit", "EXN"} \cup Objs
  /\ waiters \subseteq Forcers /\ permit \in [Forcers -> BOOLEAN]
  /\ \A w \in Forcers: /\ pc[w] \in {"read", "ind", "ccas", "caps", "shade", "cas", "shade2", "eval", "upd0", "upd1",
                                     "upd2", "wake", "wait1", "wait2", "park", "done", "dead"}
                       /\ reg[w] \subseteq Objs /\ res[w] \in {None, "code", "unit", "EXN"} \cup Objs
                       /\ code[w] \in {None, "code"} \cup Objs
  /\ evals \in 0..(Cardinality(Forcers) + 1) /\ allocd \subseteq Objs
  /\ mphase \in {"idle", "mark", "swept"} /\ marked \subseteq Objs /\ gray \subseteq marked
  /\ mscan \in {None} \cup Objs /\ freed \subseteq Objs

\* a forcer never takes the function's index (or an empty value word) for the value
ReadOK == \A w \in Forcers: res[w] \notin {"code", "unit"}

\* a forcer that enters never takes a value for the function's index
EnterOK == \A w \in Forcers: code[w] \in {None, "code"}

\* the body runs at most once (what a suspension with effects needs)
AtMostOnce == evals <= 1

\* every forcer that is done has the same value
Agree == \A v, w \in Forcers: (pc[v] = "done" /\ pc[w] = "done") => res[v] = res[w]

\* the snapshot is marked when the cycle ends
SnapshotOK == mphase = "swept" => snapshot \subseteq marked

\* nothing a forcer holds or the heap reaches is freed
NoDangling == mphase = "swept" =>
  /\ \A w \in Forcers: reg[w] \cap freed = {} /\ res[w] \notin freed
  /\ Reach({"G"}) \cap freed = {}

\* no forcer sleeps for ever: no state where every forcer is done or asleep without a token, and one is asleep
NoLostWake == ~ ( /\ \E w \in Forcers: pc[w] = "park" /\ ~permit[w]
                  /\ \A w \in Forcers: pc[w] \in {"done", "dead"} \/ (pc[w] = "park" /\ ~permit[w]) )
AllDone == <>(\A w \in Forcers: pc[w] \in {"done", "dead"})

\* a reachability target for the runs with OnDeath: a forcer died while another waited
NeverDiedWithWaiter == ~(\E v, w \in Forcers: (pc[v] = "dead" \/ res[v] = "EXN") /\ pc[w] \in {"wait2", "park"})

\* reachability targets (TLC must report each negation violated)
NeverWaited == ~(\E w \in Forcers: pc[w] = "park")
NeverSweptWhileRunning == ~(mphase = "swept" /\ \E w \in Forcers: pc[w] \in {"caps", "eval"})
NeverFreedSomething == freed = {}
NeverMarkerSawBH == ~(Marking /\ mscan = "T" /\ mleft = {} /\ hdr = "BH")     \* the marker found T under evaluation
=============================================================================
