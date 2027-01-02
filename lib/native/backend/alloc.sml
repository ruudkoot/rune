(* The allocation of the native back end (docs/plans/performance/
   ir-and-optimization.md, M13, D25 A, D27 B): liveness once, on the items
   selection made; what lives across a call or into a handler spilled to its
   slot in the value-stack frame, or a real, its bits, to a raw slot beside
   it (NativeItems.rawSlot); the items rewritten with reloads and stores; a
   linear scan without splitting, with hints, a vreg the scan finds no
   register for spilled and the scan run again -- on the same liveness,
   which a spill does not change for the vregs left in registers, the
   temporaries' ranges read off the rewritten items. It ends for every
   function: with every vreg spilled that can be, no item wants more
   registers than a machine gives out (NativeItems.mostG). At lint level 2 a
   check of the result, regalloc2's in kind. The masks of the collector are
   the same liveness's: a spilled vreg's slot holds it wherever it lives. *)
structure NativeAlloc =
struct
  open NativeItems

  (* What the allocation knows of its target: the registers of each class
     it gives out, in the order the scan prefers, each below 31; and the
     code of a spill: a slot loaded into the
     register of a vreg, one stored from it (a real's, a raw slot). *)
  type 'env target = {gPool : int list, fPool : unit -> int list,
                      load : {slot : int, into : int} -> 'env -> unit, store : {from : int, slot : int} -> 'env -> unit}

  (* ---- sets of vregs as rising lists ---- *)
  fun sunion (a, b) =
    let
      fun go (a as x :: xs, b as y :: ys, acc) =
            if x < y then go (xs, b, x :: acc)
            else if y < x then go (a, ys, y :: acc)
            else go (xs, ys, x :: acc)
        | go ([], b, acc) = List.revAppend (acc, b)
        | go (a, [], acc) = List.revAppend (acc, a)
    in go (a, b, []) end
  fun sdiff (a, b) =
    let
      fun go (a as x :: xs, b as y :: ys, acc) =
            if x < y then go (xs, b, x :: acc)
            else if y < x then go (a, ys, acc)
            else go (xs, ys, acc)
        | go (a, [], acc) = List.revAppend (acc, a)
        | go ([], _, acc) = List.rev acc
    in go (a, b, []) end
  fun sortU l =
    let
      fun dedup (x :: (r as y :: _), acc) = if x = y then dedup (r, acc) else dedup (r, x :: acc)
        | dedup ([x], acc) = List.rev (x :: acc)
        | dedup ([], acc) = List.rev acc
    in dedup (msort (fn (a, b) => a < b) l, []) end
  fun same (x :: xs, y :: ys) = x = y andalso same (xs, ys) | same ([], []) = true | same _ = false

  (* ---- blocks: from item 0, a label or the item after an exit, to an exit
     or the item before the next block ---- *)
  type blocks = {first : int array, last : int array, blockOf : int array, nb : int}
  fun blocksOf (its : 'env item vector) : blocks =
    let
      val n = Vector.length its
      val blockOf = Array.array (n, 0)
      val firsts = ref [] val lasts = ref []
      fun go (i, b, startOfBlock) =
        if i >= n then (if startOfBlock then () else lasts := (n - 1) :: !lasts; b)
        else
          let
            val starts = i = 0 orelse (case Vector.sub (its, i) of Lab _ => true | _ => false) orelse startOfBlock
            val b = if starts then (if i > 0 andalso not startOfBlock then lasts := (i - 1) :: !lasts else ();
                                    firsts := i :: !firsts; b + 1) else b
            val () = Array.update (blockOf, i, b - 1)
            val ends = case Vector.sub (its, i) of Op {exit = true, ...} => true | _ => false
          in if ends then (lasts := i :: !lasts; go (i + 1, b, true)) else go (i + 1, b, false) end
      val nb = go (0, 0, true)
    in {first = Array.fromList (List.rev (!firsts)), last = Array.fromList (List.rev (!lasts)), blockOf = blockOf, nb = nb} end
  (* the item of each label, by its number: as an array from the lowest there
     is, the entry's own, ~1 where an item has none of that number *)
  val lowest = ~2
  type labels = int array
  fun labelIndex (its : 'env item vector) : labels =
    let
      fun most (l, m) = if l > m then l else m
      val top = Vector.foldl (fn (Lab l, m) => most (l, m) | (Op {targets = [], ...}, m) => m | (Op {targets, ...}, m) => List.foldl most m targets)
                             lowest its
      val at = Array.array (top - lowest + 1, ~1)
      val () = Vector.appi (fn (i, Lab l) => Array.update (at, l - lowest, i) | _ => ()) its
    in at end
  fun labelAt (at : labels, l) = if l < lowest orelse l - lowest >= Array.length at then ~1 else Array.sub (at, l - lowest)
  fun blockAt (labs, blockOf) l = case labelAt (labs, l) of ~1 => unsup ("label " ^ Int.toString l) | i => Array.sub (blockOf, i)
  fun succsOf (its : 'env item vector, {last, blockOf, nb, ...} : blocks, labs) =
    let
      val n = Vector.length its
      val labBlock = blockAt (labs, blockOf)
    in
      Array.tabulate (nb, fn b =>
        let val e = Array.sub (last, b)
        in case Vector.sub (its, e) of
             Op {exit = true, targets, ...} => List.map labBlock targets
           | _ => if e + 1 < n then [b + 1] else []
        end)
    end

  (* The innermost handler of the function's own that is installed at each
     item, its label: where a raise there lands, in the item or in what it
     calls; ~1 where there is none and a raise leaves the function. A walk
     forwards over the blocks: a push installs one over what was installed,
     which is what is left at the handler's own label and after its pop, as
     runtime/register/live.c has it of the bytecode (inner_handlers). NONE
     for a function that installs none. *)
  fun innermost (its : 'env item vector, handlerLabs : int list, {first, last, nb, ...} : blocks, succA : int list array,
                 labBlock : int -> int) : int array option =
    if List.null handlerLabs then NONE
    else
      let
        val inner = Array.array (Vector.length its, ~1)
        val state : int list option array = Array.array (nb, NONE)
        val work = ref [0]
        fun reach (b, s) =
          case Array.sub (state, b) of
            NONE => (Array.update (state, b, SOME s); work := b :: !work)
          | SOME t => if s = t then () else unsup "handlers installed one way and another"
        fun items (i, e, s) =
          if i > e then s
          else
            (Array.update (inner, i, case s of h :: _ => h | [] => ~1);
             items (i + 1, e, case Vector.sub (its, i) of
                                Op {kind = Push l, ...} => (reach (labBlock l, s); l :: s)
                              | Op {kind = Pop, ...} => (case s of _ :: s => s | [] => unsup "a handler taken away that is none")
                              | _ => s))
        fun go () =
          case !work of
            [] => ()
          | b :: rest =>
              (work := rest;
               let val s = items (Array.sub (first, b), Array.sub (last, b), valOf (Array.sub (state, b)))
               in List.app (fn j => reach (j, s)) (Array.sub (succA, b)) end;
               go ())
        val () = Array.update (state, 0, SOME [])
        val () = go ()
      in SOME inner end

  (* ---- liveness, once per function: per block, live in and out, each as a
     rising list. Every
     operation may raise, before it defines anything, so what the handler a
     raise there lands in needs is live into it, and that of no other: a
     function that what it calls is inlined into has many handlers, one after
     another, and what an earlier one needed keeps nothing once it is
     popped. Each vreg is followed back from the blocks that read it before
     they write it, through the blocks before those, to the ones that write
     it, so that the work is that of what it finds. ---- *)
  type live = {liveIn : int list array, liveOut : int list array, innerAt : int -> int, blocks : blocks, labels : labels, preds : int list array}
  fun liveness (its : 'env item vector, handlerLabs : int list) : live =
    let
      val nvr = !nv
      val bl as {first, last, blockOf, nb} = blocksOf its
      val labs = labelIndex its
      val labBlock = blockAt (labs, blockOf)
      val succA = succsOf (its, bl, labs)
      val preds = Array.array (nb, [] : int list)
      val () = Array.appi (fn (b, ss) => List.app (fn s => Array.update (preds, s, b :: Array.sub (preds, s))) ss) succA
      (* the block whose handler, its label's, a raise in an item lands in; ~1 for none *)
      val innerAt =
        case innermost (its, handlerLabs, bl, succA, labBlock) of
          NONE => (fn _ => ~1)
        | SOME inner =>
            let val inner = Array.tabulate (Array.length inner, fn i => case Array.sub (inner, i) of ~1 => ~1 | h => labBlock h)
            in fn i => case Vector.sub (its, i) of Op _ => Array.sub (inner, i) | Lab _ => ~1 end
      (* per handler's block, the blocks with an item that raises to it, each with the first such *)
      val raisers = Array.array (nb, [] : (int * int) list)
      val () =
        if List.null handlerLabs then ()
        else
          Array.appi (fn (b, s) =>
            let
              fun go (i, h) =
                if i > Array.sub (last, b) then ()
                else
                  let val j = innerAt i
                  in
                    if j < 0 orelse j = h then ()
                    else (case Array.sub (raisers, j) of
                            (b', _) :: _ => if b' = b then () else Array.update (raisers, j, (b, i) :: Array.sub (raisers, j))
                          | [] => Array.update (raisers, j, [(b, i)]));
                    go (i + 1, j)
                  end
            in go (s, ~1) end) first
      (* per vreg, the blocks that read it before they write it, and of each
         block that writes it the first item that does; met: 2b once block b
         has read it, 2b + 1 once it has written it *)
      val readIn = Array.array (nvr, [] : int list) val writtenIn = Array.array (nvr, [] : int list)
      val met = Array.array (nvr, ~1)
      val () =
        Array.appi (fn (b, s) =>
          let
            val e = Array.sub (last, b) val read = 2 * b val written = 2 * b + 1
            fun uses [] = ()
              | uses (u :: us) =
                  (if Array.sub (met, u) >= read then ()
                   else (Array.update (met, u, read); Array.update (readIn, u, b :: Array.sub (readIn, u)));
                   uses us)
            fun defs (_, []) = ()
              | defs (i, d :: ds) =
                  (if Array.sub (met, d) = written then ()
                   else (Array.update (met, d, written); Array.update (writtenIn, d, i :: Array.sub (writtenIn, d)));
                   defs (i, ds))
            fun go i =
              if i > e then ()
              else
                (case Vector.sub (its, i) of
                   Lab _ => ()
                 | Op {uses = us, defs = ds, temps = ts, ...} => (uses us; defs (i, ds); defs (i, ts));
                 go (i + 1))
          in go s end) first
      val liveIn = Array.array (nb, [] : int list) val liveOut = Array.array (nb, [] : int list)
      (* the last vreg found live into, out of and written in a block, and the first item there that writes it *)
      val into = Array.array (nb, ~1) val outOf = Array.array (nb, ~1)
      val writes = Array.array (nb, ~1) val writer = Array.array (nb, 0)
      fun up (v, b) =
        if Array.sub (into, b) = v then ()
        else
          (Array.update (into, b, v);
           Array.update (liveIn, b, v :: Array.sub (liveIn, b));
           (case Array.sub (raisers, b) of [] => () | rs => raised (v, rs));
           before' (v, Array.sub (preds, b)))
      and before' (_, []) = ()
        | before' (v, p :: ps) =
            (if Array.sub (outOf, p) = v then ()
             else (Array.update (outOf, p, v); Array.update (liveOut, p, v :: Array.sub (liveOut, p)));
             if Array.sub (writes, p) = v then () else up (v, p);
             before' (v, ps))
      and raised (_, []) = ()
        | raised (v, (b, i) :: rs) =
            (if Array.sub (writes, b) = v andalso Array.sub (writer, b) < i then () else up (v, b);
             raised (v, rs))
      fun each v =
        if v < 0 then ()
        else
          (case Array.sub (readIn, v) of
             [] => ()
           | bs => (List.app (fn i => let val b = Array.sub (blockOf, i) in Array.update (writes, b, v); Array.update (writer, b, i) end)
                             (Array.sub (writtenIn, v));
                    List.app (fn b => up (v, b)) bs);
           each (v - 1))
      val () = each (nvr - 1)
    in {liveIn = liveIn, liveOut = liveOut, innerAt = innerAt, blocks = bl, labels = labs, preds = preds} end

  (* ---- the result ---- *)
  (* origOf: the selection's item that an item serves; start and stop: each
     register vreg's range, in positions of the
     rewritten items (item i reads at 2i, writes at 2i + 1); order: those
     vregs, rising by where they start; maskAt (o,
     landing): the frame's slots that hold a value live at the
     selection's item o -- across it at a landing, at it at a sync; a raw
     slot is in none;
     liveAcross (o, vs): those of register vregs vs that hold a value
     across the selection's item o, whose registers a call into C there
     keeps -- the selection's vreg if o reads it or it is live out of o,
     which a range alone does not say where it spans a hole, a temporary
     always *)
  type 'env alloc = {regOf : int -> int, slotOf : int -> int option, nslots : int, nraw : int, items : 'env item vector, origOf : int -> int,
                start : int array, stop : int array, order : int list, maskAt : int * bool -> NativeItems.live,
                liveAcross : int * int list -> int list}

  fun mapSub (sub, v) = case List.find (fn (a, _) => a = v) sub of SOME (_, b) => b | NONE => v

  (* ---- the spills' loads and stores ---- *)
  fun mkLoad ({load, ...} : 'env target, t, slot) =
    Op {name = "reload", uses = [], defs = [t], temps = [], early = false, clobAll = false, suse = [], pairs = [],
        targets = [], exit = false, usub = [], dsub = [], kind = Load slot, emit = load {slot = slot, into = t}}
  fun mkStore ({store, ...} : 'env target, src, dv, slot) =
    Op {name = "spill", uses = [src], defs = [], temps = [], early = false, clobAll = false, suse = [], pairs = [],
        targets = [], exit = false, usub = [], dsub = [], kind = Store (slot, dv), emit = store {from = src, slot = slot}}

  (* the items again with the spilled vregs through temporaries: a load
     before a use, a store after each definition; but the moves of a jump
     have their spilled sources and destinations where they are, in their
     slots, however many there are. A load or a definition's
     temporary serves the uses after it in its extended block, up to a call
     -- and not into a block that a call lies before, which would leave its
     register what the call left in it there (a hole in its range, which a
     call into C would keep as a value).
     An item that names no spilled vreg is the selection's own. Of each item
     made, orig has the index of the selection's item it serves; of each of
     those, rpos has its index in the result, rfirst and rlast that of the
     first and the last item made for it. *)
  fun rewrite (target : 'env target, its : 'env item vector, labs : labels, handlerLabs : int list, slots : int array, reuse : bool) =
    let
      val n = Vector.length its
      val out = ref (Array.array (n + n div 2 + 16, Lab lowest)) val orig = ref (Array.array (n + n div 2 + 16, 0)) val count = ref 0
      fun emit (i, it) =
        let val k = !count
        in
          if k < Array.length (!out) then ()
          else
            let
              fun twice (a, x) = let val b = Array.array (2 * k, x) in Array.copy {src = a, dst = b, di = 0}; b end
            in out := twice (!out, Lab lowest); orig := twice (!orig, 0) end;
          Array.update (!out, k, it); Array.update (!orig, k, i); count := k + 1
        end
      (* the slot a vreg is spilled to, ~1 for none; and whether one of several is *)
      fun slotOf v = Array.sub (slots, v)
      fun anySpilled [] = false | anySpilled (v :: vs) = slotOf v >= 0 orelse anySpilled vs
      val rpos = Array.array (n, 0) val rfirst = Array.array (n, 0) val rlast = Array.array (n, 0)
      (* of each label how many come to it, and the first and the last item of those *)
      val nl = Array.length labs
      val preds = Array.array (nl, 0) val minPred = Array.array (nl, n) val maxPred = Array.array (nl, ~1)
      fun addPred (l, p) =
        let val k = l - lowest
        in
          Array.update (preds, k, Array.sub (preds, k) + 1);
          if p < Array.sub (minPred, k) then Array.update (minPred, k, p) else ();
          if p > Array.sub (maxPred, k) then Array.update (maxPred, k, p) else ()
        end
      (* handlers can be entered on any raise with registers clobbered *)
      val handler = Array.array (nl, false)
      val () = List.app (fn l => (Array.update (handler, l - lowest, true); addPred (l, ~1); addPred (l, ~1))) handlerLabs
      fun isExit i = case Vector.sub (its, i) of Op {exit = true, ...} => true | _ => false
      val () = Vector.appi (fn (i, Op {exit = true, targets, ...}) => List.app (fn l => addPred (l, i)) targets
                             | (i, Lab l) => if i > 0 andalso not (isExit (i - 1)) then addPred (l, i - 1) else ()
                             | _ => ()) its
      fun npreds l = Array.sub (preds, l - lowest)
      (* the first call at or after each item (n where none) *)
      val nextCall = Array.array (n + 1, n)
      val () = let fun go k = if k < 0 then ()
                              else (Array.update (nextCall, k, case Vector.sub (its, k) of
                                                                 Op {clobAll = true, ...} => k
                                                               | _ => Array.sub (nextCall, k + 1));
                                    go (k - 1))
               in go (n - 1) end
      fun callBetween (i, j) = Array.sub (nextCall, i + 1) < j
      (* Carrying a reload across (i, j) extends its temporary's linear range
         over every item in (i, j), and liveAcross keeps every rewrite temporary
         as a GC root at a sync. Only carry when no handler and no jump from
         outside [i, j) can enter an intervening block, so the register already
         holds the carried value on every path through (i, j). *)
      fun safeCarry (i, j) =
        j > i andalso j - i <= 256 andalso not (callBetween (i, j))
        andalso
        let
          fun ok m =
            if m >= j then true
            else
              case Vector.sub (its, m) of
                Lab l' =>
                  not (Array.sub (handler, l' - lowest))
                  andalso (npreds l' = 0
                           orelse (Array.sub (minPred, l' - lowest) >= i
                                   andalso Array.sub (maxPred, l' - lowest) < j))
                  andalso ok (m + 1)
              | _ => ok (m + 1)
        in ok (i + 1) end
      (* the spilled vregs that a temporary holds, by the vreg: where a jump to a label leads, and here *)
      val carried = Array.array (nl, IntMap.empty : int IntMap.map)
      val avail : int IntMap.map ref = ref IntMap.empty
      fun without (a, v) = if IntMap.member (a, v) then IntMap.remove (a, v) else a
      fun one (i, it) =
        case it of
          Lab l =>
            (same (i, it);
             avail := (if not reuse orelse npreds l <> 1 then IntMap.empty
                       else if i > 0 andalso not (isExit (i - 1)) then !avail
                       else Array.sub (carried, l - lowest)))
        | Op {exit, uses, defs, clobAll, ...} =>
            if exit orelse anySpilled uses orelse anySpilled defs then general (i, it)
            else (same (i, it); if clobAll then avail := IntMap.empty else ())
      and same (i, it) =
        let val k = !count in Array.update (rfirst, i, k); Array.update (rpos, i, k); Array.update (rlast, i, k); emit (i, it) end
      and general (_, Lab _) = ()
        | general (i, it as Op {name, uses, defs, temps, early, clobAll, suse, pairs, targets, exit, usub, dsub, kind, emit = em}) =
            let
              val () = Array.update (rfirst, i, !count)
              val usub' = ref usub val dsub' = ref dsub
              val uses' = List.mapPartial (fn u =>
                            case slotOf u of
                              ~1 => SOME u
                            | s =>
                                case List.find (fn (w, _) => w = u) (!usub') of
                                  SOME (_, t) => if t <= ~2 then NONE else SOME t
                                | NONE =>
                                case IntMap.find (!avail, u) of
                                  SOME t => (usub' := (u, t) :: !usub'; SOME t)
                                | NONE =>
                                    if List.exists (fn w => w = u) suse
                                    then (usub' := (u, ~2 - s) :: !usub'; NONE)   (* read from its slot *)
                                    else
                                      let val t = newV' (clsOf u, originOf u, true)
                                      in emit (i, mkLoad (target, t, s)); usub' := (u, t) :: !usub';
                                         if reuse then avail := IntMap.insert (!avail, u, t) else (); SOME t end) uses
              (* at a block's end, its moves' (moveItem): a spilled destination is written in its slot *)
              val defs' =
                if exit then
                  List.filter (fn d => case slotOf d of
                                         ~1 => true
                                       | s => (dsub' := (d, ~2 - s) :: !dsub'; false)) defs
                else defs
              val () =
                if exit then
                  let val a = if clobAll then IntMap.empty else List.foldl (fn (d, a) => without (a, d)) (!avail) defs
                  in if not (IntMap.isEmpty a) then
                       List.app (fn l => let val j = labelAt (labs, l)
                                         in if j >= 0 andalso npreds l = 1 andalso safeCarry (i, j)
                                            then Array.update (carried, l - lowest, a) else () end) targets
                     else ();
                     avail := IntMap.empty
                  end
                else if clobAll then avail := IntMap.empty
                else avail := List.foldl (fn (d, a) => without (a, d)) (!avail) defs
              val after = ref []
              val defs' =
                if exit then defs'
                else List.map (fn d =>
                       case slotOf d of
                         ~1 => d
                       | s => let val t = newV' (clsOf d, originOf d, true)
                                   in after := (t, d, s) :: !after; dsub' := (d, t) :: !dsub';
                                      if reuse then avail := IntMap.insert (!avail, d, t) else (); t end) defs'
            in
              Array.update (rpos, i, !count);
              emit (i, if List.null (!usub') andalso List.null (!dsub') then it
                       else Op {name = name, uses = uses', defs = defs', temps = temps, early = early, clobAll = clobAll,
                                suse = suse, pairs = pairs, targets = targets, exit = exit, usub = !usub', dsub = !dsub',
                                kind = kind, emit = em});
              List.app (fn (t, d, s) => emit (i, mkStore (target, t, d, s))) (List.rev (!after));
              Array.update (rlast, i, !count - 1)
            end
    in
      Vector.appi one its;
      {items = ArraySlice.vector (ArraySlice.slice (!out, 0, SOME (!count))), orig = !orig, rpos = rpos, rfirst = rfirst, rlast = rlast}
    end

  (* The vregs that live across a call which does not write them, each once with
     the first such call, those of an earlier call first and among one's the
     last that a walk back from its block's end met. A walk back through each
     block that has a call: a vreg lives across the last call passed if it was
     met before that call was. *)
  fun acrossCalls (its : 'env item vector, {liveIn, liveOut, innerAt, blocks = {first, last, blockOf, ...}, ...} : live) : (int * int) list =
    case Vector.foldli (fn (i, Op {clobAll = true, ...}, bs) =>
                             let val b = Array.sub (blockOf, i) in case bs of b' :: _ => if b' = b then bs else b :: bs | [] => [b] end
                         | (_, _, bs) => bs) [] its of
      [] => []
    | blocks =>
        let
          val nvr = !nv val none = Vector.length its
          (* the item before which each is live, 0 where it is not, and its rank among the live *)
          val upTo = Array.array (nvr, 0) val rank = Array.array (nvr, 0)
          val call = Array.array (nvr, ~1) val callRank = Array.array (nvr, 0)
          (* the handler whose needs a vreg is one of *)
          val needed = Array.array (nvr, ~1)
          fun add ([], _, r) = r
            | add (v :: vs, i, r) =
                if Array.sub (upTo, v) > 0 then add (vs, i, r)
                else (Array.update (upTo, v, i); Array.update (rank, v, r); add (vs, i, r - 1))
          fun gone (v, c) =
            let val i = Array.sub (upTo, v)
            in
              if i = 0 then ()
              else (if c < i then (Array.update (call, v, c); Array.update (callRank, v, Array.sub (rank, v))) else ();
                    Array.update (upTo, v, 0))
            end
          (* whether the handler h needs one of them too *)
          fun kill ([], _, _, again) = again
            | kill (v :: vs, c, h, again) = (gone (v, c); kill (vs, c, h, again orelse Array.sub (needed, v) = h andalso h >= 0))
          fun block b =
            let
              val s = Array.sub (first, b) val e = Array.sub (last, b)
              fun go (i, c, h, r) =
                if i < s then c
                else
                  case Vector.sub (its, i) of
                    Lab _ => go (i - 1, c, h, r)
                  | Op {uses, defs, temps, clobAll, ...} =>
                      let
                        val again = kill (temps, c, h, kill (defs, c, h, false))
                        val r = add (uses, i, r)
                        val j = innerAt i
                        val r = if j < 0 orelse (j = h andalso not again) then r
                                else (if j = h then () else List.app (fn v => Array.update (needed, v, j)) (Array.sub (liveIn, j));
                                      add (Array.sub (liveIn, j), i, r))
                      in go (i - 1, if clobAll then i else c, j, r) end
              val outs = Array.sub (liveOut, b)
              val c = (ignore (List.foldl (fn (v, k) => (Array.update (upTo, v, e + 1); Array.update (rank, v, k); k - 1)) ~1 (List.rev outs));
                       go (e, none, ~1, ~1 - List.length outs))
            in List.app (fn v => gone (v, c)) (Array.sub (liveIn, b)) end
          val () = List.app block blocks
          val found = Array.foldri (fn (v, c, vs) => if c < 0 then vs else (c, v) :: vs) [] call
        in msort (fn ((c, v), (d, w)) => c < d orelse (c = d andalso Array.sub (callRank, v) < Array.sub (callRank, w))) found end

  (* a scan that kept reloads for later uses and has no register for an item's own temporaries *)
  exception Crowded
  (* the scans after which what no register was found for yet is not spilled alone, but every vreg *)
  val patience = 20
  fun allocate (target as {gPool, fPool, ...} : 'env target, its0 : 'env item vector, handlerLabs : int list, slotBase : int)
      : 'env alloc =
    let
      val lo = liveness (its0, handlerLabs)
      val nv0 = !nv
      val n0 = Vector.length its0
      val {liveIn, liveOut, innerAt, ...} = lo
      val {first, last, blockOf, nb} = #blocks lo
      val slotA = Array.array (nv0, ~1)
      val nslots = ref slotBase val nraw = ref 0
      fun spill v = if Array.sub (slotA, v) >= 0 then ()
                    else case clsOf v of
                           G => (Array.update (slotA, v, !nslots); nslots := !nslots + 1)
                         | F => (Array.update (slotA, v, rawSlot (!nraw)); nraw := !nraw + 1)
      fun fits () = if frameSlots (!nslots, !nraw) >= mostSlots
                    then raise TooLarge ("a function's frame of more than " ^ Int.toString mostSlots ^ " slots") else ()
      fun spilledOrig v = if v < nv0 andalso Array.sub (slotA, v) >= 0 then SOME (Array.sub (slotA, v)) else NONE
      (* an item's own temporaries, which live within it and are never
         spilled: the rewrite reloads uses and stores definitions, not them *)
      val itemTemp = Array.array (nv0, false)
      val () = Vector.app (fn Op {temps, ...} => List.app (fn t => if t < nv0 then Array.update (itemTemp, t, true) else ()) temps
                            | Lab _ => ()) its0
      (* across a call, or into a handler: spilled before any scan *)
      val crossing = acrossCalls (its0, lo)
      val () =
        if List.null handlerLabs then List.app (fn (_, v) => spill v) crossing
        else
          let
            fun before' (i, (c, v) :: vs) = if c < i then (spill v; before' (i, vs)) else (c, v) :: vs
              | before' (_, []) = []
            fun handlers (l :: ls, vs) =
                  let val i = labelAt (#labels lo, l)
                      val vs = before' (i, vs)
                  in List.app spill (Array.sub (liveIn, Array.sub (blockOf, i))); handlers (ls, vs) end
              | handlers ([], vs) = ignore (before' (n0, vs))
          in handlers (msort (fn (a, b) => labelAt (#labels lo, a) < labelAt (#labels lo, b)) handlerLabs, crossing) end
      (* the variant of the -O0 allocator (D25 C, measured in M14 and not
         taken): every value live into a block spilled, the scan left with
         the blocks' own *)
      val () = fits ()
      (* what a scan that gives up starts again from, without reloads kept
         for later uses *)
      val slot0 = Array.tabulate (nv0, fn v => Array.sub (slotA, v))
      val nslots0 = !nslots val nraw0 = !nraw
      (* the ranges of the selection's vregs, in its own positions: their
         uses and definitions, a block's live in from its start, its live out
         to past its end *)
      val ostart = Array.array (nv0, ~1) val ostop = Array.array (nv0, ~1)
      fun touchO (v, p) =
        (if Array.sub (ostart, v) < 0 orelse p < Array.sub (ostart, v) then Array.update (ostart, v, p) else ();
         if p > Array.sub (ostop, v) then Array.update (ostop, v, p) else ())
      (* p in the selection's positions: 3 per item, (3o) its start (where a
         block's live in begins), (3o + 1) what it reads, (3o + 2) what it
         writes; a block's live out reaches (3e + 3) *)
      val () =
        Vector.appi (fn (i, Op {uses, defs, temps, early, ...}) =>
                          (List.app (fn u => touchO (u, 3 * i + 1)) uses;
                           List.app (fn d => touchO (d, if early then 3 * i + 1 else 3 * i + 2)) defs;
                           List.app (fn t => (touchO (t, 3 * i + 1); touchO (t, 3 * i + 2))) temps)
                      | _ => ()) its0
      val () =
        Array.appi (fn (b, s) =>
          let val e = Array.sub (last, b)
          in List.app (fn v => touchO (v, 3 * s)) (Array.sub (liveIn, b));
             List.app (fn v => touchO (v, 3 * e + 3)) (Array.sub (liveOut, b))
          end) first
      fun round (k, reuse) =
        let
          val () = if k <> patience then ()
                   else Array.appi (fn (v, s) => if s >= 0 andalso not (Array.sub (itemTemp, v)) then spill v else ()) ostart
          val () = nv := nv0
          val {items = its, orig, rpos, rfirst, rlast} =
            if !nslots = slotBase andalso !nraw = 0 then
              (* nothing is spilled *)
              let val each = Array.tabulate (n0, fn i => i) in {items = its0, orig = each, rpos = each, rfirst = each, rlast = each} end
            else rewrite (target, its0, #labels lo, handlerLabs, slotA, reuse)
          val nvr = !nv
          val n = Vector.length its
          val start = Array.array (nvr, ~1) val stop = Array.array (nvr, ~1)
          fun touch (v, p) =
            (if Array.sub (start, v) < 0 orelse p < Array.sub (start, v) then Array.update (start, v, p) else ();
             if p > Array.sub (stop, v) then Array.update (stop, v, p) else ())
          (* a position of the selection's in the rewritten items' *)
          fun mapPos p =
            let val o' = p div 3
            in case p mod 3 of
                 0 => if o' >= Vector.length its0 then 2 * n else 2 * Array.sub (rfirst, o')
               | 1 => 2 * Array.sub (rpos, o')
               | _ => 2 * Array.sub (rpos, o') + 1
            end
          fun mapStop p =
            let val o' = p div 3
            in if p mod 3 = 0 andalso o' > 0 then 2 * Array.sub (rlast, o' - 1) + 2 else mapPos p end
          val () = Array.appi (fn (v, s) => if s >= 0 andalso Array.sub (slotA, v) < 0
                                            then (Array.update (start, v, mapPos s); Array.update (stop, v, mapStop (Array.sub (ostop, v))))
                                            else ()) ostart
          (* the temporaries the rewrite made: their own ranges *)
          val () =
            if nvr = nv0 then ()
            else
            Vector.appi (fn (i, Op {uses, defs, temps, early, ...}) =>
                              (List.app (fn u => if u >= nv0 then touch (u, 2 * i) else ()) uses;
                               List.app (fn d => if d >= nv0 then touch (d, if early then 2 * i else 2 * i + 1) else ()) defs;
                               List.app (fn t => if t >= nv0 then (touch (t, 2 * i); touch (t, 2 * i + 1)) else ()) temps)
                          | _ => ()) its
          (* the vregs by where they start, those that start at one place by their numbers *)
          val order =
            let
              val at = Array.array (2 * n + 1, [] : int list)
              fun put v = if v < 0 then ()
                          else let val p = Array.sub (start, v)
                               in if p < 0 then () else Array.update (at, p, v :: Array.sub (at, p)); put (v - 1) end
              fun gather (p, vs) = if p < 0 then vs else gather (p - 1, Array.sub (at, p) @ vs)
            in put (nvr - 1); gather (2 * n, []) end
          val regA = Array.array (nvr, ~1)
          val more = ref []
          (* hints: a move's destination its source's register, a one-result
             operation its first operand's; and a move's source its
             destination's *)
          val hv = Array.array (nvr, ~1) val hb = Array.array (nvr, ~1)
          val () =
            Vector.app (fn Op {pairs, defs, uses, early, clobAll, dsub, usub, ...} =>
                             (List.app (fn (d0, s0) =>
                                          let val d = mapSub (dsub, d0) val s = mapSub (usub, s0)
                                          in if d >= 0 andalso s >= 0 andalso clsOf d = clsOf s
                                             then (if Array.sub (hv, d) < 0 then Array.update (hv, d, s) else ();
                                                   if Array.sub (hb, s) < 0 then Array.update (hb, s, d) else ())
                                             else ()
                                          end) pairs;
                              case (defs, uses) of
                                ([d], u :: _) => if not early andalso not clobAll andalso Array.sub (hv, d) < 0
                                                    andalso clsOf u = clsOf d then Array.update (hv, d, u) else ()
                              | _ => ())
                         | Lab _ => ()) its
          val freeNow = ref ([] : int list)
          fun choose v =
            let
              val byReg = case IntMap.find (!hintR, originOf v) of SOME r => [r] | NONE => []
              fun regOfV w = if w >= 0 andalso Array.sub (regA, w) >= 0 then [Array.sub (regA, w)] else []
              val free = !freeNow
            in case List.find (fn r => List.exists (fn x => x = r) free) (byReg @ regOfV (Array.sub (hv, v)) @ regOfV (Array.sub (hb, v))) of
                 SOME r => r
               | NONE => hd free
            end
          fun scan (cls, pool) =
            let
              val free = ref pool
              val active : int list ref = ref []   (* by stop, rising *)
              (* those whose ranges ended: a prefix of active, rising by stop *)
              fun expire p =
                let fun drop (v :: vs) = if Array.sub (stop, v) < p then (free := Array.sub (regA, v) :: !free; drop vs)
                                         else v :: vs
                      | drop [] = []
                in active := drop (!active) end
              fun insert v =
                let fun ins [] = [v]
                      | ins (w :: ws) = if Array.sub (stop, v) <= Array.sub (stop, w) then v :: w :: ws else w :: ins ws
                in active := ins (!active) end
              fun one v =
                if clsOf v <> cls then ()
                else
                  (expire (Array.sub (start, v));
                   case !free of
                     _ :: _ => let val () = freeNow := !free val r = choose v
                               in free := List.filter (fn x => x <> r) (!free); Array.update (regA, v, r); insert v end
                   | [] =>
                       let
                         val cands = List.filter (fn w => not (isTemp w) andalso not (w < nv0 andalso Array.sub (itemTemp, w)))
                                                 (v :: !active)
                         val victim =
                           case cands of
                             c :: _ => List.foldl (fn (w, b) => if Array.sub (stop, w) > Array.sub (stop, b) then w else b) c cands
                           | [] =>
                               if reuse then raise Crowded
                               else
                                 let val at = Int.max (Array.sub (start, v), Array.sub (stop, v)) div 2
                                 in Error.bug ("native allocation: out of registers for what one item wants: "
                                               ^ (case Vector.sub (its, at) of Op {name, ...} => name | Lab _ => "a label")
                                               ^ ", item " ^ Int.toString at)
                                 end
                       in
                         more := victim :: !more;
                         if victim = v then ()
                         else (Array.update (regA, v, Array.sub (regA, victim)); Array.update (regA, victim, ~1);
                               active := List.filter (fn w => w <> victim) (!active); insert v)
                       end)
            in List.app one order end
          val () = scan (G, gPool)
          val () = scan (F, fPool ())
        in
          if not (List.null (!more)) then
            (List.app spill (!more);
             fits ();
             round (k + 1, reuse))
          else
            let
              fun slotAt v = if v < nv0 then Array.sub (slotA, v) else ~1
              (* What is live out of each of the selection's items, found once the
                 places are settled by one walk of each block that is asked
                 about: of the frame's first 64 slots a bit each, in three words of
                 22 (a 31-bit word holds them), and of the registers in
                 a word a class. *)
              val frame = frameSlots (!nslots, !nraw)
              val far = frame > 64
              fun row' k = Array.array (k, 0w0 : word)
              fun row used = row' (if used then n0 else 0)
              val two = not far andalso !nslots > 22 val three = not far andalso !nslots > 44
              val s0A = row (not far) val s1A = row two val s2A = row three val gA = row true val fA = row true
              val s0 = ref (0w0 : word) val s1 = ref (0w0 : word) val s2 = ref (0w0 : word)
              val g = ref (0w0 : word) val f = ref (0w0 : word)
              fun bit k = Word.<< (0w1, Word.fromInt k)
              fun come v =
                let val s = Array.sub (slotA, v)
                in
                  if s < 0 then
                    let val r = Array.sub (regA, v)
                    in if r < 0 then () else case clsOf v of G => g := Word.orb (!g, bit r) | F => f := Word.orb (!f, bit r) end
                  else if s < 22 then s0 := Word.orb (!s0, bit s)
                  else if s < 44 then s1 := Word.orb (!s1, bit (s - 22))
                  else if s < 64 then s2 := Word.orb (!s2, bit (s - 44))
                  else ()
                end
              fun go v =
                let val s = Array.sub (slotA, v)
                in
                  if s < 0 then
                    let val r = Array.sub (regA, v)
                    in if r < 0 then () else case clsOf v of G => g := Word.andb (!g, Word.notb (bit r)) | F => f := Word.andb (!f, Word.notb (bit r)) end
                  else if s < 22 then s0 := Word.andb (!s0, Word.notb (bit s))
                  else if s < 44 then s1 := Word.andb (!s1, Word.notb (bit (s - 22)))
                  else if s < 64 then s2 := Word.andb (!s2, Word.notb (bit (s - 44)))
                  else ()
                end
              fun clear () = (s0 := 0w0; s1 := 0w0; s2 := 0w0; g := 0w0; f := 0w0)
              (* In a frame of more slots, where a word a slot for each item
                 would be too many: the slots live out of one item, at, a bit
                 each in wide -- the first 64 in three words as above, the
                 others 16 a word, as the image has them (NativeImage.set)
                 -- and of each item the slots in which those live out of it
                 and of the item before differ, moved: turned over in wide,
                 they take it from either to the other. The emission asks in
                 the items' order, so that few are turned between two
                 questions. *)
              val past = if far then NativeImage.setLength frame else 0
              val wide = row' (if far then 3 + past else 0) val wanted = row' (Array.length wide)
              val moved = Array.array (if far then n0 else 0, [] : int list)
              val at = ref ~1
              val turned = ref ([] : int list)
              fun wordOf s = if s < 64 then s div 22 else 3 + (s - 64) div 16
              fun bitOf s = bit (if s < 64 then s mod 22 else s mod 16)
              fun isIn (a, s) = Word.andb (Array.sub (a, wordOf s), bitOf s) <> 0w0
              fun turnIn a s = let val k = wordOf s in Array.update (a, k, Word.xorb (Array.sub (a, k), bitOf s)) end
              fun turn s = (turnIn wide s; turned := s :: !turned)
              (* v's slot among those of wide, or not; a raw slot is in no mask *)
              fun comeFar v = let val s = Array.sub (slotA, v) in if s < 0 then come v else if isRaw s orelse isIn (wide, s) then () else turn s end
              fun goFar v = let val s = Array.sub (slotA, v) in if s < 0 then go v else if not (isRaw s) andalso isIn (wide, s) then turn s else () end
              fun begin b = (Array.modify (fn _ => 0w0) wide; clear (); List.app comeFar (Array.sub (liveOut, b)); turned := [])
              fun walkFar b =
                let
                  val s = Array.sub (first, b)
                  fun want v = let val s = Array.sub (slotA, v) in if s < 0 orelse isRaw s orelse isIn (wanted, s) then () else turnIn wanted s end
                  fun again v = let val s = Array.sub (slotA, v) in if s >= 0 andalso not (isRaw s) andalso isIn (wanted, s) then comeFar v else () end
                  (* h: the handler of the item after, whose needs are in wanted *)
                  fun back (i, h) =
                    (Array.update (gA, i, !g); Array.update (fA, i, !f);
                     if i = s then at := i
                     else
                       (case Vector.sub (its0, i) of
                          Lab _ => back (i - 1, h)
                        | Op {uses, defs, temps, ...} =>
                            let val j = innerAt i
                            in
                              List.app goFar defs; List.app goFar temps; List.app comeFar uses;
                              if j = h then (if j < 0 then () else (List.app again defs; List.app again temps))
                              else
                                (if h < 0 then () else Array.modify (fn _ => 0w0) wanted;
                                 if j < 0 then () else (List.app want (Array.sub (liveIn, j)); List.app comeFar (Array.sub (liveIn, j))));
                              Array.update (moved, i, !turned); turned := [];
                              back (i - 1, j)
                            end))
                in begin b; Array.modify (fn _ => 0w0) wanted; back (Array.sub (last, b), ~1) end
              (* wide taken to what is live out of item o', in a block that was walked *)
              fun goTo o' =
                let
                  val b = Array.sub (blockOf, o')
                  val () = if !at >= 0 andalso Array.sub (blockOf, !at) = b then () else (begin b; at := Array.sub (last, b))
                  fun down i = if i = o' then () else (List.app (turnIn wide) (Array.sub (moved, i)); down (i - 1))
                  fun up i = if i = o' then () else (List.app (turnIn wide) (Array.sub (moved, i + 1)); up (i + 1))
                in if !at > o' then down (!at) else up (!at); at := o' end
              fun walk b =
                let
                  val s = Array.sub (first, b)
                  (* h: the handler of the item after, whose needs, each in a slot, are n0, n1, n2 *)
                  fun back (i, h, n0, n1, n2) =
                    if i < s then ()
                    else
                      (Array.update (gA, i, !g); Array.update (fA, i, !f);
                       Array.update (s0A, i, !s0);
                       if two then Array.update (s1A, i, !s1) else ();
                       if three then Array.update (s2A, i, !s2) else ();
                       case Vector.sub (its0, i) of
                         Lab _ => back (i - 1, h, n0, n1, n2)
                       | Op {uses, defs, temps, ...} =>
                           let val j = innerAt i
                           in
                             List.app go defs; List.app go temps; List.app come uses;
                             if j < 0 then back (i - 1, j, 0w0, 0w0, 0w0)
                             else if j = h then (s0 := Word.orb (!s0, n0); s1 := Word.orb (!s1, n1); s2 := Word.orb (!s2, n2); back (i - 1, j, n0, n1, n2))
                             else
                               let val (a0, a1, a2) = (!s0, !s1, !s2)
                                   val () = (s0 := 0w0; s1 := 0w0; s2 := 0w0; List.app come (Array.sub (liveIn, j)))
                                   val (n0, n1, n2) = (!s0, !s1, !s2)
                               in s0 := Word.orb (a0, n0); s1 := Word.orb (a1, n1); s2 := Word.orb (a2, n2); back (i - 1, j, n0, n1, n2) end
                           end)
                in clear (); List.app come (Array.sub (liveOut, b)); back (Array.sub (last, b), ~1, 0w0, 0w0, 0w0) end
              val walked = Array.array (nb, false)
              fun known o' =
                let val b = Array.sub (blockOf, o')
                in if Array.sub (walked, b) then () else (Array.update (walked, b, true); if far then walkFar b else walk b) end
              fun needs o' = case innerAt o' of ~1 => [] | h => Array.sub (liveIn, h)
              fun part w = IntInf.fromInt (Word.toInt w)
              fun join (a, b, c) =
                if b = 0w0 andalso c = 0w0 then part a
                else IntInf.orb (part a, IntInf.orb (IntInf.<< (part b, 0w22), IntInf.<< (part c, 0w44)))
              (* at a landing, what the frame keeps while it waits: what is
                 live after the call but what the call defines, and what the
                 handler it is in reads should the call raise -- a
                 definition's old value among it (the verifier found it, M14) *)
              fun maskAt (o', landing) =
                if far then
                  (known o'; goTo o';
                   case Vector.sub (its0, o') of
                     Op {uses, defs, ...} => (if landing then List.app goFar defs else List.app comeFar uses; List.app comeFar (needs o'))
                   | Lab _ => ();
                   (join (Array.sub (wide, 0), Array.sub (wide, 1), Array.sub (wide, 2)),
                    Vector.tabulate (past, fn k => Word.toInt (Array.sub (wide, 3 + k))))
                   before (List.app (turnIn wide) (!turned); turned := []))
                else
                  (known o';
                   s0 := Array.sub (s0A, o'); s1 := (if two then Array.sub (s1A, o') else 0w0); s2 := (if three then Array.sub (s2A, o') else 0w0);
                   case Vector.sub (its0, o') of
                     Op {uses, defs, ...} => (if landing then List.app go defs else List.app come uses; List.app come (needs o'))
                   | Lab _ => ();
                   (join (!s0, !s1, !s2), noSet))
            in
              {regOf = fn v =>
                         let val r = Array.sub (regA, v)
                         in if r >= 0 then r
                            else Error.bug ("native allocation: a vreg with no register: v" ^ Int.toString v ^ " (of v" ^ Int.toString (originOf v) ^ ")"
                                            ^ (case spilledOrig v of SOME s => ", spilled to slot " ^ Int.toString s | NONE => "")
                                            ^ (if Array.sub (start, v) < 0 then ", no range" else ""))
                         end,
               slotOf = spilledOrig, nslots = !nslots, nraw = !nraw, items = its, origOf = fn i => Array.sub (orig, i), start = start, stop = stop, order = order, maskAt = maskAt,
               liveAcross = fn (o', vs) =>
                              let
                                val () = known o'
                                val g = Array.sub (gA, o') val f = Array.sub (fA, o')
                                val uses = case Vector.sub (its0, o') of Op {uses, ...} => uses | Lab _ => []
                                fun live v =
                                  v >= nv0 orelse Word.andb (case clsOf v of G => g | F => f, bit (Array.sub (regA, v))) <> 0w0
                                  orelse List.exists (fn u => u = v) uses
                              in List.filter live vs end}
            end
        end
    in
      round (0, true)
      handle Crowded =>
        (Array.appi (fn (v, s) => Array.update (slotA, v, s)) slot0; nslots := nslots0; nraw := nraw0; round (0, false))
    end

  (* ---- the check (regalloc2's in kind): forward over the items, what each
     register and slot holds -- the origin vreg of its value -- met at
     labels; each use must find its value where the allocation says ---- *)
  exception CheckFailed of string
  (* each item within what it may want of the registers (NativeItems.mostG) *)
  fun bounded (its : 'env item vector) =
    Vector.appi (fn (_, Lab _) => ()
                  | (i, Op {name, uses, defs, temps, early, suse, exit, ...}) =>
                      let
                        fun has vs v = List.exists (fn w => w = v) vs
                        val reads = List.filter (fn v => not (has suse v)) (sortU uses)
                        (* (a jump writes its moves to the slots) *)
                        val writes = if exit then [] else sortU defs
                        fun count c = let fun n vs = List.length (List.filter (fn v => clsOf v = c) vs)
                                      in n temps + (if early then n reads + n writes else Int.max (n reads, n writes)) end
                      in
                        if count G <= mostG andalso count F <= mostF then ()
                        else raise CheckFailed ("item " ^ Int.toString i ^ ": " ^ name ^ " may want " ^ Int.toString (count G) ^ " general and "
                                                ^ Int.toString (count F) ^ " floating-point registers")
                      end) its
  fun check ({regOf, slotOf, nslots, nraw, items = its, ...} : 'env alloc, handlerLabs : int list) =
    let
      val n = Vector.length its
      (* the places: the general registers, the floating-point ones, the slots, the raw ones *)
      val slots = 64
      val nloc = slots + nslots + nraw
      fun locOfSlot s = if isRaw s then slots + nslots + rawIndex s else slots + s
      fun locOfReg v = if clsOf v = G then regOf v else 32 + regOf v
      val none = ~1
      val bl as {first, last, blockOf, nb} = blocksOf its
      val labs = labelIndex its
      val labBlock = blockAt (labs, blockOf)
      val succA = succsOf (its, bl, labs)
      val state : int array option array = Array.array (nb, NONE)
      fun meet (b, s) =
        case Array.sub (state, b) of
          NONE => (Array.update (state, b, SOME (Array.tabulate (nloc, fn k => Array.sub (s, k)))); true)
        | SOME t =>
            let val ch = ref false
            in Array.appi (fn (k, x) => if x <> Array.sub (s, k) andalso x <> none then (Array.update (t, k, none); ch := true) else ()) t;
               !ch end
      val work = ref [0]
      val () = Array.update (state, 0, SOME (Array.array (nloc, none)))
      (* a handler's block: entered from any raise, its registers none, each
         slot its vreg's (the spill's discipline trusted there) *)
      val trusted = Array.array (nloc, none)
      val () = List.app (fn v => case slotOf v of SOME s => Array.update (trusted, locOfSlot s, v) | NONE => ())
                        (List.tabulate (!nv, fn v => v))
      val () = List.app (fn h => let val j = labBlock h
                                 in Array.update (state, j, SOME (Array.tabulate (nloc, fn k => Array.sub (trusted, k))));
                                    work := j :: !work end)
                        handlerLabs
      fun fail (i, msg) = raise CheckFailed ("item " ^ Int.toString i ^ ": " ^ msg)
      fun holds (s, i, loc, v) =
        if Array.sub (s, loc) = originOf v then ()
        else fail (i, "v" ^ Int.toString v ^ " (of v" ^ Int.toString (originOf v) ^ ") not in its place " ^ Int.toString loc)
      fun transferI (i, s) =
        case Vector.sub (its, i) of
          Lab _ => ()
        | Op {uses, defs, temps, clobAll, kind, usub, dsub, ...} =>
            (case kind of
               Load slot => List.app (fn t => (holds (s, i, locOfSlot slot, t); Array.update (s, locOfReg t, originOf t))) defs
             | Store (slot, d) => (List.app (fn src => holds (s, i, locOfReg src, src)) uses; Array.update (s, locOfSlot slot, d))
             | _ =>
                 (List.app (fn u => holds (s, i, locOfReg u, u)) uses;
                  List.app (fn (v, w) => if w <= ~2 then holds (s, i, locOfSlot (~2 - w), v) else ()) usub;
                  List.app (fn t => Array.update (s, locOfReg t, none)) temps;
                  if clobAll then Array.modifyi (fn (k, x) => if k < slots then none else x) s else ();
                  List.app (fn d => Array.update (s, locOfReg d, originOf d)) defs;
                  List.app (fn (d, w) => if w <= ~2 then Array.update (s, locOfSlot (~2 - w), originOf d) else ()) dsub))
      fun go () =
        case !work of
          [] => ()
        | b :: rest =>
            (work := rest;
             let
               val s = Array.tabulate (nloc, fn k => Array.sub (valOf (Array.sub (state, b)), k))
               fun walk i = if i > Array.sub (last, b) then () else (transferI (i, s); walk (i + 1))
             in walk (Array.sub (first, b));
                List.app (fn j => if meet (j, s) then work := j :: !work else ()) (Array.sub (succA, b))
             end;
             go ())
    in ignore (n, nb); go () end
end
