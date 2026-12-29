------------------------------- MODULE Claim -------------------------------
(* The claim, the waiting and the update of suspensions among several workers as
   runtime/fiber.c has them (Suspensions among several workers), on a machine whose
   stores wait in a buffer before others see them, as an x86-64's do. Thunk.tla and
   Owner.tla are the protocols that this one was made from (D41 of
   docs/plans/concurrent-runtime/concurrent-runtime.md) with sequential consistency;
   what they leave out is why an UPDATE needs no fence: whoever waits has every other
   thread do one (world_fence). The configurations and their verdicts are in
   configurations.tsv.

     kind:   THUNK -> IND                              a byte
     state:  UNEVAL -> BH -> UPD (or BH again)         the contag's low byte
     flags:  {} -> {HELD} -> {} -> {WAITED}            its high byte
     f0:     the function's index -> the owner, or the fibers that wait -> the value

   A forcer reads the header and field 0, and claims by a compare-and-swap of the contag,
   the kind not looked at, that puts HELD in the flags. The word it read is an index only
   if the claim is had, for until then another may have claimed and gone on, and f0 may be a
   name or a value, which may look like an index or not. It reads its captures, and says
   BLACKHOLE: the owner into f0, then BH into the whole contag. Its UPDATE writes UPD into
   the state's byte and reads the flags' byte: without WAITED the value into f0, then the
   kind; with it BH back, and the rest under the lock S, with those woken that wait. A raise
   that leaves the code does the same with "nobody" for the value, and BH for the kind.

   A forcer that finds it neither a value nor free takes S. It puts WAITED beside BH by a
   compare-and-swap, fences the others, and looks again from the start; under evaluation,
   and waited for, field 0 is whose S is: nobody, itself or a circle: Loop; else it waits,
   on the list in f0. Or, in a foreign callback, where no fiber can, it begins again (InPlace).

   Reruns: a program with suspensions whose code never says BLACKHOLE (lazy ML's): held from
   the claim on; update and raise take S; whose a held one is, is asked of the stacks in a
   stop. One that nobody runs is let free; one's own and a circle's run again without a
   claim, and in a callback anybody's. Says: the other suspensions of such a program, whose
   code does say BLACKHOLE, with S, and wakes those that waited as it was held; one that it
   is about to say that of is asked for again in a callback.

   Calls: the code of a suspension calls C, which is one worker's at a time: it waits until
   whoever is in a callback is back from there, so that who is there waits for itself where it
   waits for that code.

   Two waits of a callback in place end with Loop outside this model: where the user's
   interrupt is held back until C returns (interrupt_waits of fiber.c; held by
   tests/fibers/lazystops.sml), and where the evaluator is parked for what this fiber is to
   give it and nobody else is left to go on (left_to_itself; by tests/fibers/lazycalls.sml).

   Needs[s] is the suspension that the code of s forces, or "none": two that need each
   other are a ring. A worker is one fiber here: what a worker does while its fiber waits
   is the scheduler's (Park.tla). The collector is in Thunk.tla; here only that no stop
   finds the state UPD (NoUpdAtStop). *)
EXTENDS Naturals, Sequences, FiniteSets, TLC

CONSTANTS Forcers,
          Shape,      \* the suspensions: "one"; "self", which needs itself; "line", one that needs another; "ring"
          Reruns,     \* TRUE | FALSE
          Says,       \* TRUE | FALSE: where Reruns, the code says BLACKHOLE all the same
          Calls,      \* TRUE | FALSE: where Callback, the code of a suspension calls C
          MayDie,     \* TRUE | FALSE: one body raises an exception of its own
          MayCut,     \* TRUE | FALSE: an interrupt ends one wait
          Callback,   \* TRUE | FALSE: one of the forcers is in a foreign callback
          Bug         \* "none", or the rule left out

ASSUME Shape \in {"one", "self", "line", "ring"}
ASSUME Reruns \in BOOLEAN /\ Says \in BOOLEAN /\ Calls \in BOOLEAN /\ MayDie \in BOOLEAN /\ MayCut \in BOOLEAN /\ Callback \in BOOLEAN

Suspensions == IF Shape \in {"one", "self"} THEN {"x"} ELSE {"x", "y"}
Needs == CASE Shape = "one" -> [s \in Suspensions |-> "none"]
           [] Shape = "self" -> [s \in Suspensions |-> "x"]
           [] Shape = "line" -> [s \in Suspensions |-> IF s = "x" THEN "y" ELSE "none"]
           [] Shape = "ring" -> [s \in Suspensions |-> IF s = "x" THEN "y" ELSE "x"]
First == CHOOSE w \in Forcers : TRUE
\* what each forces
Roots == [w \in Forcers |-> IF Shape \in {"one", "self"} \/ w = First THEN "x" ELSE "y"]
InPlace == IF Callback THEN {First} ELSE {}

Code == <<"code">>
Nobody == <<"nobody">>
ValOf(s) == <<"val", s>>
Own(w) == <<"own", w>>
\* those that wait, the first first, and the word before them
Wait(q, base) == <<"wait", q, base>>
IsWait(v) == v[1] = "wait"
Exn == <<"exn">>
None == <<"none">>
Free == "free"

VARIABLES
  mem,      \* [Suspensions -> [kind, st, fl, f0]]
  buf,      \* [Forcers -> Seq of [s, k, v]]: stores not yet seen; k: "kind", "st", "ct" (state and flags), "f0"
  lock,     \* who has S, or Free
  pc,
  tgt,      \* the suspension forced
  stk,      \* [Forcers -> Seq(Suspensions)]: those whose code its frames run, the innermost last
  code,     \* what a forcer took for the function's index
  given,    \* what a waiter was given: None, ValOf, or "again"
  fenced,   \* the workers that have fenced since the waiter asked
  exn,      \* [Forcers -> BOOLEAN]: it raises
  awaited, res, starts, died, cut, bad

vars == <<mem, buf, lock, pc, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

Init ==
  /\ mem = [s \in Suspensions |-> [kind |-> "THUNK", st |-> "UNEVAL", fl |-> {}, f0 |-> Code]]
  /\ buf = [w \in Forcers |-> <<>>]
  /\ lock = Free
  /\ pc = [w \in Forcers |-> "f1"]
  /\ tgt = Roots
  /\ stk = [w \in Forcers |-> <<>>]
  /\ code = [w \in Forcers |-> None]
  /\ given = [w \in Forcers |-> None]
  /\ fenced = [w \in Forcers |-> {}]
  /\ exn = [w \in Forcers |-> FALSE]
  /\ awaited = [w \in Forcers |-> FALSE]
  /\ res = [w \in Forcers |-> None]
  /\ starts = [s \in Suspensions |-> 0]
  /\ died = FALSE /\ cut = FALSE
  /\ bad = "no"

---- \* the memory

Apply(m, e) ==
  CASE e.k = "kind" -> [m EXCEPT ![e.s].kind = e.v]
    [] e.k = "st"   -> [m EXCEPT ![e.s].st = e.v]
    [] e.k = "ct"   -> [m EXCEPT ![e.s].st = e.v, ![e.s].fl = {}]
    [] e.k = "f0"   -> [m EXCEPT ![e.s].f0 = e.v]
RECURSIVE Over(_, _)
Over(m, b) == IF b = <<>> THEN m ELSE Over(Apply(m, Head(b)), Tail(b))
\* s as w sees it: what is there, under what w has written
Sees(w, s) == Over(mem, buf[w])[s]
Put(w, s, k, v) == buf' = [buf EXCEPT ![w] = Append(@, [s |-> s, k |-> k, v |-> v])]
Drained(w) == buf[w] = <<>>

Drain(w) ==
  /\ buf[w] # <<>>
  /\ mem' = Apply(mem, Head(buf[w]))
  /\ buf' = [buf EXCEPT ![w] = Tail(@)]
  /\ UNCHANGED <<lock, pc, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

Goto(w, l) == pc' = [pc EXCEPT ![w] = l]
Top(w) == stk[w][Len(stk[w])]
Pop(w) == stk' = [stk EXCEPT ![w] = SubSeq(@, 1, Len(@) - 1)]
Holds(w, s) == \E i \in 1..Len(stk[w]) : stk[w][i] = s

\* the force of tgt gives v: to the code that forced it, which goes on, or raises
Back(w, below, v) ==
  /\ exn' = [exn EXCEPT ![w] = v = Exn]
  /\ IF below = <<>> THEN res' = [res EXCEPT ![w] = v] /\ Goto(w, "done")
                     ELSE UNCHANGED res /\ Goto(w, IF v = Exn THEN "d1" ELSE "u1")

\* S given back, by an instruction that waits for the buffer
Give(w) == Drained(w) /\ lock' = Free

Waiting(f0) == IF IsWait(f0) THEN {f0[2][i] : i \in 1..Len(f0[2])} ELSE {}
Base(f0) == IF IsWait(f0) THEN f0[3] ELSE f0
Wake(ws, v) == given' = [x \in Forcers |-> IF x \in ws THEN v ELSE given[x]]

---- \* FORCE and ENTER

Force(w) ==
  /\ pc[w] = "f1"
  /\ Goto(w, IF Sees(w, tgt[w]).kind = "IND" THEN "val" ELSE "e1")
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

Value(w) ==
  /\ pc[w] = "val"
  /\ LET v == Sees(w, tgt[w]).f0 IN
     /\ bad' = IF v[1] # "val" THEN "read" ELSE bad
     /\ Back(w, stk[w], v)
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, awaited, starts, died, cut>>

Enter1(w) ==  \* the header's one word
  /\ pc[w] = "e1"
  /\ LET o == Sees(w, tgt[w]) IN
     Goto(w, IF o.kind = "THUNK" /\ o.st = "UNEVAL" /\ o.fl = {} THEN "e2" ELSE "acq")
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

Enter2(w) ==  \* field 0, read before the claim, which says whether it is an index
  /\ pc[w] = "e2"
  /\ LET v == Sees(w, tgt[w]).f0 IN
     /\ code' = [code EXCEPT ![w] = v]
     /\ IF Bug = "no_judge" /\ v[1] = "val"   \* what is no index is a bad one, the claim not asked
        THEN bad' = "enter" /\ UNCHANGED pc
        ELSE UNCHANGED bad /\ Goto(w, IF Bug = "no_judge" /\ v # Code THEN "e1" ELSE "e3")
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, given, fenced, exn, awaited, res, starts, died, cut>>

Runs(w, s) ==
  /\ stk' = [stk EXCEPT ![w] = Append(@, s)]
  /\ starts' = [starts EXCEPT ![s] = @ + 1]
  /\ bad' = IF code[w] # Code THEN "enter" ELSE bad
  /\ Goto(w, IF Reruns THEN (IF Says THEN "acqB" ELSE "body") ELSE IF Bug = "state_first" THEN "bh2" ELSE "bh1")

Claim(w) ==
  /\ pc[w] = "e3"
  /\ LET s == tgt[w] o == mem[s] free == o.st = "UNEVAL" /\ o.fl = {} IN
     IF Bug = "no_claim"   \* whoever found it free runs it
     THEN Runs(w, s) /\ UNCHANGED mem
     ELSE /\ Drained(w)
          /\ IF free THEN mem' = [mem EXCEPT ![s].fl = {"HELD"}] /\ Runs(w, s)
                     ELSE UNCHANGED <<mem, stk, starts, bad>> /\ Goto(w, "e1")
  /\ UNCHANGED <<buf, lock, tgt, code, given, fenced, exn, awaited, res, died, cut>>

Black1(w) ==
  /\ pc[w] = "bh1"
  /\ Put(w, Top(w), "f0", Own(w))
  /\ Goto(w, IF Bug = "state_first" THEN "body" ELSE "bh2")
  /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
Black2(w) ==
  /\ pc[w] = "bh2"
  /\ Put(w, Top(w), "ct", "BH")
  /\ Goto(w, IF Bug = "state_first" THEN "bh1" ELSE "body")
  /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

\* the same of a program that reruns, with S: "b1", "b2", "b3"
LockedBlackhole(w) ==
  \/ /\ pc[w] = "b1"
     /\ LET s == Top(w) o == Sees(w, s) IN
        /\ bad' = IF o.kind = "IND" THEN "blackhole" ELSE bad
        /\ Put(w, s, "f0", Own(w)) /\ Wake(Waiting(o.f0), <<"again">>)
     /\ Goto(w, "b2")
     /\ UNCHANGED <<mem, lock, tgt, stk, code, fenced, exn, awaited, res, starts, died, cut>>
  \/ /\ pc[w] = "b2"
     /\ Put(w, Top(w), "ct", "BH")
     /\ Goto(w, "b3")
     /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
  \/ /\ pc[w] = "b3"
     /\ Give(w)
     /\ Goto(w, "body")
     /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

Body(w) ==
  /\ pc[w] = "body"
  /\ \/ /\ IF Needs[Top(w)] = "none" THEN Goto(w, IF Calls /\ w \notin InPlace THEN "call" ELSE "u1") /\ UNCHANGED tgt
           ELSE Goto(w, "f1") /\ tgt' = [tgt EXCEPT ![w] = Needs[Top(w)]]
        /\ UNCHANGED <<exn, died>>
     \/ /\ MayDie /\ ~died /\ died' = TRUE
        /\ exn' = [exn EXCEPT ![w] = TRUE]
        /\ Goto(w, "d1") /\ UNCHANGED tgt
  /\ UNCHANGED <<mem, buf, lock, stk, code, given, fenced, awaited, res, starts, cut, bad>>

Call(w) ==  \* C, which nobody else is in; whoever is in a callback is until all that it does here is done
  /\ pc[w] = "call"
  /\ \A v \in InPlace : pc[v] = "done"
  /\ Goto(w, "u1")
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

---- \* UPDATE, and a raise that leaves the code

\* "u1", "u2" and "d1", "d2": UPD, and the look at the flags
Settle(w) ==
  /\ pc[w] \in {"u1", "d1"}
  /\ LET u == pc[w] = "u1" s == Top(w) IN
     IF Reruns \/ Bug = "always_locked" THEN Goto(w, IF u THEN "acqU" ELSE "acqD") /\ UNCHANGED buf
     ELSE /\ IF Bug = "no_state" THEN UNCHANGED buf ELSE Put(w, s, "st", "UPD")
          /\ Goto(w, IF u THEN "u2" ELSE "d2")
  /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
Look(w) ==
  /\ pc[w] \in {"u2", "d2"}
  /\ LET u == pc[w] = "u2" waited == "WAITED" \in Sees(w, Top(w)).fl /\ Bug # "no_look" IN
     IF waited THEN Put(w, Top(w), "st", "BH") /\ Goto(w, IF u THEN "acqU" ELSE "acqD")
               ELSE UNCHANGED buf /\ Goto(w, IF ~u THEN "d3" ELSE IF Bug = "kind_first" THEN "u4" ELSE "u3")
  /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

\* the update is over: what the code gives goes to whoever forced it
Over1(w, v) == Pop(w) /\ Back(w, SubSeq(stk[w], 1, Len(stk[w]) - 1), v)

Update3(w) ==
  /\ pc[w] = "u3"
  /\ Put(w, Top(w), "f0", ValOf(Top(w)))
  /\ IF Bug = "kind_first" THEN Over1(w, ValOf(Top(w))) ELSE Goto(w, "u4") /\ UNCHANGED <<stk, exn, res>>
  /\ UNCHANGED <<mem, lock, tgt, code, given, fenced, awaited, starts, died, cut, bad>>
Update4(w) ==
  /\ pc[w] = "u4"
  /\ Put(w, Top(w), "kind", "IND")
  /\ IF Bug = "kind_first" THEN Goto(w, "u3") /\ UNCHANGED <<stk, exn, res>> ELSE Over1(w, ValOf(Top(w)))
  /\ UNCHANGED <<mem, lock, tgt, code, given, fenced, awaited, starts, died, cut, bad>>

Left3(w) ==
  /\ pc[w] = "d3"
  /\ Put(w, Top(w), "f0", Nobody)
  /\ Goto(w, "d4")
  /\ UNCHANGED <<mem, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
Left4(w) ==
  /\ pc[w] = "d4"
  /\ Put(w, Top(w), "ct", "BH")
  /\ Over1(w, Exn)
  /\ UNCHANGED <<mem, lock, tgt, code, given, fenced, awaited, starts, died, cut, bad>>

\* a lock is taken, and given back, by an instruction that waits for the buffer
Take(w) ==
  /\ pc[w] \in {"acq", "acqU", "acqD", "acqB"}
  /\ lock = Free /\ Drained(w)
  /\ lock' = w
  /\ Goto(w, CASE pc[w] = "acq" -> "s1" [] pc[w] = "acqU" -> "x1" [] pc[w] = "acqD" -> "y1" [] pc[w] = "acqB" -> "b1")
  /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>

LockedUpdate(w) ==  \* the value, the kind, those that wait
  \/ /\ pc[w] = "x1"
     /\ LET s == Top(w) o == Sees(w, s) IN
        /\ code' = [code EXCEPT ![w] = IF o.kind = "THUNK" THEN o.f0 ELSE None]
        /\ Put(w, s, "f0", ValOf(s))
     /\ Goto(w, "x2")
     /\ UNCHANGED <<mem, lock, tgt, stk, given, fenced, exn, awaited, res, starts, died, cut, bad>>
  \/ /\ pc[w] = "x2"
     /\ Put(w, Top(w), "kind", "IND")
     /\ Wake(Waiting(code[w]), ValOf(Top(w)))
     /\ Goto(w, "x3")
     /\ UNCHANGED <<mem, lock, tgt, stk, code, fenced, exn, awaited, res, starts, died, cut, bad>>
  \/ /\ pc[w] = "x3"
     /\ Give(w)
     /\ Over1(w, ValOf(Top(w)))
     /\ UNCHANGED <<mem, buf, tgt, code, given, fenced, awaited, starts, died, cut, bad>>
LockedLeft(w) ==
  \/ /\ pc[w] = "y1"
     /\ LET s == Top(w) o == Sees(w, s) IN
        IF o.kind = "IND" THEN UNCHANGED <<buf, given>>   \* one that ran again inside this run
        ELSE /\ Put(w, s, "f0", IF o.st = "BH" THEN Nobody ELSE Base(o.f0))
             /\ IF Bug = "no_wake" THEN UNCHANGED given ELSE Wake(Waiting(o.f0), <<"again">>)
     /\ Goto(w, "y2")
     /\ UNCHANGED <<mem, lock, tgt, stk, code, fenced, exn, awaited, res, starts, died, cut, bad>>
  \/ /\ pc[w] = "y2"
     /\ Give(w)
     /\ Over1(w, Exn)
     /\ UNCHANGED <<mem, buf, tgt, code, given, fenced, awaited, starts, died, cut, bad>>

---- \* an ENTER that finds it neither a value nor free, with S

\* f, or whom it waits for, and so on, waits for w; `who` gives the owner of a suspension
RECURSIVE Reaches(_, _, _)
Reaches(w, f, n) ==
  IF f = w \/ (w \in InPlace /\ f \in Forcers /\ pc[f] = "call" /\ Bug # "no_calls") THEN TRUE
  ELSE IF n = 0 \/ f \notin Forcers \/ pc[f] # "waits" \/ given[f] # None THEN FALSE
  ELSE LET s == tgt[f] b == Base(mem[s].f0) IN
       IF b[1] = "own" THEN Reaches(w, b[2], n - 1)
                       ELSE Reruns /\ \E v \in Forcers : Holds(v, s) /\ Reaches(w, v, n - 1)
Circle(w, f) == Bug # "no_circle" /\ (awaited[w] \/ w \in InPlace) /\ Reaches(w, f, Cardinality(Forcers) + 1)

Again(w) == Give(w) /\ Goto(w, "e1") /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
Waits(w, f) ==
  /\ LET s == tgt[w] v == mem[s].f0 IN
     mem' = [mem EXCEPT ![s].f0 = IF IsWait(v) THEN Wait(Append(v[2], w), v[3]) ELSE Wait(<<w>>, v)]
  /\ awaited' = [awaited EXCEPT ![f] = TRUE]
  /\ given' = [given EXCEPT ![w] = None]
  /\ Give(w)
  /\ Goto(w, "waits")
  /\ UNCHANGED <<buf, tgt, stk, code, fenced, exn, res, starts, died, cut, bad>>

\* an interrupt that is there already as the fiber comes to wait
CutFirst(w) ==
  /\ MayCut /\ ~cut /\ cut' = TRUE
  /\ Give(w) /\ Back(w, stk[w], Exn)
  /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, awaited, starts, died, bad>>

Slow(w) ==
  /\ pc[w] = "s1"
  /\ Drained(w)
  /\ LET s == tgt[w] o == mem[s] IN
     IF o.kind = "IND" THEN
       /\ Give(w)
       /\ bad' = IF o.f0[1] # "val" THEN "read" ELSE bad
       /\ Back(w, stk[w], o.f0)
       /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, awaited, starts, died, cut>>
     ELSE IF Reruns THEN
       IF "HELD" \in o.fl
       THEN Goto(w, "r1") /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
       ELSE IF o.st = "BH"
       THEN Goto(w, "s2") /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
       ELSE Again(w)
     ELSE IF o.st = "BH" /\ "WAITED" \in o.fl THEN
       Goto(w, "s2") /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut, bad>>
     ELSE IF o.st = "BH" THEN   \* (the read and the compare-and-swap in one: that fails where the state is another by then)
       /\ mem' = [mem EXCEPT ![s].fl = {"WAITED"}]
       /\ fenced' = [fenced EXCEPT ![w] = IF Bug = "no_fence" THEN Forcers ELSE {w}]
       /\ Goto(w, "fence")
       /\ UNCHANGED <<buf, lock, tgt, stk, code, given, exn, awaited, res, starts, died, cut, bad>>
     ELSE Again(w)

\* each of the others, at some time after it was asked, has nothing in its buffer
Fence(w) ==
  /\ pc[w] = "fence"
  /\ \/ \E v \in Forcers \ fenced[w] : Drained(v) /\ fenced' = [fenced EXCEPT ![w] = @ \cup {v}] /\ UNCHANGED pc
     \/ fenced[w] = Forcers /\ Goto(w, IF Bug = "no_recheck" THEN "s2" ELSE "s1") /\ UNCHANGED fenced
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, given, exn, awaited, res, starts, died, cut, bad>>

\* where the world can stand: no worker there has anything half done
Places == {"f1", "e1", "body", "u1", "d1", "acq", "acqU", "acqD", "acqB", "call", "waits", "done"}
Stopped(w) == \A v \in Forcers \ {w} : pc[v] \in Places /\ Drained(v)
Found(w) ==  \* under evaluation, and waited for. (A walk that has to ask the stacks stops the world)
  /\ pc[w] = "s2"
  /\ Reruns => Stopped(w)
  /\ LET s == tgt[w] b == Base(mem[s].f0) IN
     IF b[1] \notin {"own", "nobody"} THEN
       /\ bad' = "owner" /\ Give(w) /\ Goto(w, "done")
       /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, exn, awaited, res, starts, died, cut>>
     ELSE IF b = Nobody \/ b = Own(w) \/ Circle(w, b[2]) THEN
       /\ Give(w) /\ Back(w, stk[w], Exn)
       /\ UNCHANGED <<mem, buf, tgt, stk, code, given, fenced, awaited, starts, died, cut, bad>>
     ELSE IF w \in InPlace THEN Again(w)
     ELSE Waits(w, b[2]) \/ CutFirst(w)

Rerun(w) ==  \* held: who runs it, as the stacks say in a stop
  /\ pc[w] = "r1"
  /\ Stopped(w)
  /\ LET s == tgt[w] o == mem[s]
         who == {v \in Forcers \ {w} : Holds(v, s)}
         mine == Holds(w, s)
         soon == Bug # "callback_runs" /\ \E v \in who : pc[v] = "acqB"
         rest == [mem EXCEPT ![s].f0 = Base(o.f0)] IN
     IF who = {} /\ ~mine THEN
       /\ mem' = [rest EXCEPT ![s].fl = {}] /\ Wake(Waiting(o.f0), <<"again">>)
       /\ Give(w) /\ Goto(w, "e1")
       /\ UNCHANGED <<buf, tgt, stk, code, fenced, exn, awaited, res, starts, died, cut, bad>>
     ELSE IF mine \/ (w \in InPlace /\ ~soon) \/ \E v \in who : Circle(w, v) THEN
       /\ mem' = rest /\ Wake(Waiting(o.f0), <<"again">>)
       /\ code' = [code EXCEPT ![w] = Base(o.f0)]
       /\ Give(w) /\ Goto(w, "r2")
       /\ UNCHANGED <<buf, tgt, stk, fenced, exn, awaited, res, starts, died, cut, bad>>
     ELSE IF w \in InPlace THEN Again(w)
     ELSE Waits(w, CHOOSE v \in who : TRUE) \/ CutFirst(w)
RunsAgain(w) ==  \* without a claim, by the function read in the stop. (Its code forces no more: a loop's would for ever)
  /\ pc[w] = "r2"
  /\ stk' = [stk EXCEPT ![w] = Append(@, tgt[w])]
  /\ bad' = IF code[w] # Code THEN "enter" ELSE bad
  /\ Goto(w, IF Says THEN "acqB" ELSE "u1")
  /\ UNCHANGED <<mem, buf, lock, tgt, code, given, fenced, exn, awaited, res, starts, died, cut>>

Woken(w) ==
  /\ pc[w] = "waits" /\ given[w] # None
  /\ given' = [given EXCEPT ![w] = None]
  /\ IF given[w] = <<"again">> THEN Goto(w, "e1") /\ UNCHANGED <<exn, res>> ELSE Back(w, stk[w], given[w])
  /\ UNCHANGED <<mem, buf, lock, tgt, stk, code, fenced, awaited, starts, died, cut, bad>>

Cut(w) ==  \* by whoever has S
  /\ MayCut /\ ~cut /\ pc[w] = "waits" /\ given[w] = None /\ lock = Free
  /\ cut' = TRUE
  /\ LET s == tgt[w] v == mem[s].f0
         q == SelectSeq(v[2], LAMBDA x : x # w) IN
     mem' = [mem EXCEPT ![s].f0 = IF q = <<>> THEN v[3] ELSE Wait(q, v[3])]
  /\ Back(w, stk[w], Exn)
  /\ UNCHANGED <<buf, lock, tgt, stk, code, given, fenced, awaited, starts, died, bad>>

---- \* the whole

Step(w) ==
  \/ Force(w) \/ Value(w) \/ Enter1(w) \/ Enter2(w) \/ Claim(w) \/ Black1(w) \/ Black2(w) \/ Body(w) \/ Call(w)
  \/ LockedBlackhole(w) \/ Settle(w) \/ Look(w) \/ Update3(w) \/ Update4(w) \/ Left3(w) \/ Left4(w) \/ LockedUpdate(w) \/ LockedLeft(w)
  \/ Slow(w) \/ Fence(w) \/ Found(w) \/ Rerun(w) \/ RunsAgain(w) \/ Woken(w)
Done == \A w \in Forcers : pc[w] = "done" /\ Drained(w)
Next ==
  \/ \E w \in Forcers : Step(w) \/ Take(w) \/ Drain(w) \/ Cut(w)
  \/ Done /\ UNCHANGED vars
Spec == Init /\ [][Next]_vars
FairSpec == Spec
        /\ \A w \in Forcers : WF_vars(Step(w)) /\ WF_vars(Drain(w)) /\ SF_vars(Take(w))

---- \* what is to hold

\* a forcer reads a value where the kind says one, the function where the claim is its, and an owner of one under evaluation
ReadOK == bad # "read"
EnterOK == bad # "enter"
OwnerOK == bad # "owner"
\* no BLACKHOLE of what is an indirection by then
BlackholeOK == bad # "blackhole"
AtMostOnce == (Reruns /\ ~Says) \/ \A s \in Suspensions : starts[s] <= 1
\* whoever waits waits for what some worker's frames run
NoLostWake == \A w \in Forcers : pc[w] = "waits" /\ given[w] = None => \E v \in Forcers : Holds(v, tgt[w])
\* an exception is a circle's, a raise's or an interrupt's
Ring == \E s \in Suspensions : Needs[s] # "none" /\ Needs[Needs[s]] = s
LoopOnlyIfDue == Ring \/ died \/ cut \/ Calls \/ \A w \in Forcers : ~exn[w] /\ res[w] # Exn
\* and else each gets the value
Agree == \A w \in Forcers : pc[w] = "done" /\ res[w] # Exn /\ bad = "no" => res[w] = ValOf(Roots[w])
NoUpdAtStop ==
  (\A w \in Forcers : pc[w] \in Places /\ Drained(w)) => \A s \in Suspensions : mem[s].kind = "IND" \/ mem[s].st # "UPD"
AllDone == <>(\A w \in Forcers : pc[w] = "done")

\* states that must be there, or the model says nothing
NeverWaited == \A w \in Forcers : pc[w] # "waits"
NeverLocked == \A w \in Forcers : pc[w] \notin {"x1", "y1"}
NeverUpdSeen == \A w \in Forcers : ~(pc[w] = "s1" /\ mem[tgt[w]].st = "UPD" /\ mem[tgt[w]].kind = "THUNK" /\ lock = w)
NeverLoop == \A w \in Forcers : res[w] # Exn
NeverTwoWait == Cardinality({w \in Forcers : pc[w] = "waits"}) < 2
=============================================================================
