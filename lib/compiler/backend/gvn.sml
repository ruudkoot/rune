(* A value numbering on Low (ir-and-optimization M4, D10 B; docs/ir.md,
   gvn): what Lower makes again where a value is used, and what Mid's CSE
   cannot see -- a constant, a captured value, the running closure, a field,
   a tag, an argument, a primitive whose effects are at most Raises
   (Prims.effectsOf), a global read again -- is the variable of the same
   operation on the same variables, at the same representation, that a
   block dominating it made, and its definition goes.

   How far each is shared:
   * a field, a tag, an exception's constructor and such a primitive, a captured
     value and the running closure: along dominators -- an object's fields
     that Lower reads never change once it runs (Low.fixedRead);
   * a constant that is a small number or a character, and unit: along
     dominators, but not past a call (constants), where tier 2 would keep
     it in a frame's slot and load it again, where it now folds it into the
     instruction that uses it (E10: fib 1.8% more instructions at tier 2
     across calls);
   * a global, or a result's slot: in a block, not past a call or a
     SetGlobal.
   Not a nullary constructor, which Low knows by its tag alone, nor an
   exception's payload, whose constructor's type Low does not say -- a
   match that falls through takes one's payload again, for another
   constructor -- nor a cast: two of other datatypes may be the same bits,
   but each variable keeps its type, which the shapes' lint holds its uses
   to (LowShapes). Nor a
   string, a real or a large number, a load from the constants' table,
   whose key would want the constant's text.
   The dominators are those of the blocks with a root above the entry and
   every handler's block (whose raises' edges Low does not draw: a handler
   starts with nothing known), worked out in the blocks' order (Cooper,
   Harvey and Kennedy), which is a topological order of the edges but the
   jumps back to a loop's head. Nothing is known at a loop's head either:
   only its parameters live across the jump back (Regs).

   Each key is integers (Cse.key): the operation with the representation of
   the variable it defines, its fields, and its variables as renamed so
   far. The known values are a table of keys, each to the variables that
   made it, innermost first, with the count at which each was made: one is
   seen where the count is past the start of its operation's scope -- the
   block's, the last call's, the last root's -- and is taken away as the
   walk leaves the dominator it was made in. *)
structure Gvn =
struct
  structure L = Low

  datatype key = datatype Cse.key
  val none = Cse.noAtom

  (* a function's: known is empty between two functions, and index, which
     holds a block's place by its label, is every function's, each writing
     its own blocks' before it reads them *)
  fun func (known : (L.var * int) Cse.table, index : int array) (f : L.func) : L.func =
    let
      val blocks = Vector.fromList (#blocks f)
      val n = Vector.length blocks
      (* the roots (the entry, and each handler's block), the loops' heads,
         and each block's children in the tree of dominators, n the root
         above the roots: of a block alone, itself the root's child *)
      fun dominance () : bool array * bool array * int list array =
        let
          fun number ([], _) = ()
            | number ((b : L.block) :: rest, i) = (Array.update (index, #label b, i); number (rest, i + 1))
          val () = number (#blocks f, 0)
          val roots = Array.array (n, false)
          val () = Array.update (roots, 0, true)
          fun pushed [] = ()
            | pushed (L.Push l :: rest) = (Array.update (roots, Array.sub (index, l), true); pushed rest)
            | pushed (_ :: rest) = pushed rest
          (* the predecessors, by index; a block one of whose predecessors
             does not come before it is a loop's head *)
          val preds = Array.array (n, [] : int list)
          val header = Array.array (n, false)
          val loops = ref false
          fun edge (i, l) =
            let val j = Array.sub (index, l)
            in
              Array.update (preds, j, i :: Array.sub (preds, j));
              if i >= j then (Array.update (header, j, true); loops := true) else ()
            end
          fun edges ([], _) = ()
            | edges ((b : L.block) :: rest, i) =
                (pushed (#instrs b);
                 case #transfer b of
                   L.Goto (l, _) => edge (i, l)
                 | L.If (_, l, m) => (edge (i, l); edge (i, m))
                 | L.Return _ => ()
                 | t => List.app (fn l => edge (i, l)) (L.succs t);
                 edges (rest, i + 1))
          val () = edges (#blocks f, 0)
          (* each block's immediate dominator, n for the root's children,
             ~1 where none is known yet *)
          val idom = Array.array (n, ~1)
          fun intersect (a, b) =
            if a = b then a
            else if a = n orelse b = n then n
            else if a > b then intersect (Array.sub (idom, a), b) else intersect (a, Array.sub (idom, b))
          (* of those of its predecessors whose own is known *)
          fun meet ([], d) = d
            | meet (p :: ps, d) =
                if Array.sub (idom, p) = ~1 then meet (ps, d) else meet (ps, if d = ~1 then p else intersect (p, d))
          fun round (i, changed) =
            if i = n then changed
            else
              let val new = if Array.sub (roots, i) then n else meet (Array.sub (preds, i), ~1)
              in if new <> Array.sub (idom, i) then (Array.update (idom, i, new); round (i + 1, true)) else round (i + 1, changed) end
          (* once where no edge goes back, since each block then comes after
             its predecessors *)
          fun rounds () = if round (0, false) andalso !loops then rounds () else ()
          val () = rounds ()
          val children = Array.array (n + 1, [] : int list)
          fun child i =
            if i < 0 then ()
            else
              let val d = Array.sub (idom, i)
              in if d >= 0 then Array.update (children, d, i :: Array.sub (children, d)) else (); child (i - 1) end
          val () = child (n - 1)
        in
          (roots, header, children)
        end
      val (roots, header, children) =
        if n = 1 then (Array.array (1, true), Array.array (1, false), Array.fromList [[], [0]]) else dominance ()
      (* the variable each is now, ~1 for itself: one whose definition goes
         is another *)
      val nvars = #nvars f
      val sub = Array.array (nvars, ~1)
      fun s v = let val w = Array.sub (sub, v) in if w >= 0 then w else v end
      val reps = #reps f
      val nreps = Vector.length reps
      (* an operation's number, below 16, with the representation of v *)
      fun oper (number : int, v : L.var) : int = if v < nreps then number + 16 * L.repCode (Vector.sub (reps, v)) else number
      (* whether any definition goes; the count of what is made, and where
         each scope starts: that of what is shared along dominators, that
         of a constant, not past a call, and that of a global, in a block
         and not past a call *)
      val any = ref false
      val count = ref 0
      val dominated = ref 0
      val constants = ref 0
      val block = ref 0
      (* a block, and those it dominates; made below is the hashes of what
         it made known, the last first *)
      fun walk (i : int) : unit =
        let
          val b = Vector.sub (blocks, i)
          val saved = (!dominated, !constants)
          val () = if Array.sub (header, i) orelse Array.sub (roots, i) then (dominated := !count; constants := !count) else ()
          val () = block := !count
          (* v, whose value has the key k: another variable's, where one
             made since the count start has it *)
          fun share (v, k, start, made) =
            let
              val h = Cse.hash k
              fun push () = (Cse.push (known, h, k, (v, !count)); count := !count + 1; h :: made)
            in
              case Cse.find (known, h, k) of
                SOME (w, c) => if c >= start andalso Pass.spend () then (Array.update (sub, v, w); any := true; made) else push ()
              | NONE => push ()
            end
          (* what is shared along dominators, where it reads nothing that
             changes *)
          fun fixed (v, p, k, made) = if L.fixedRead p then share (v, k, !dominated, made) else made
          (* a call, a SetGlobal, and a primitive that writes or is the
             system's end what a scope of a call knows *)
          fun kill made = (constants := !count; block := !count; made)
          fun def (v, p, made) =
            case p of
              L.Const c =>
                (case Cse.smallCode c of
                   SOME (kind, w) => share (v, Key (oper (1, v), kind, w, none, []), !constants, made)
                 | NONE => made)
            | L.Unit => share (v, Key (oper (2, v), 0, none, none, []), !constants, made)
            | L.Env i => fixed (v, p, Key (oper (4, v), i, none, none, []), made)
            | L.Self => share (v, Key (oper (5, v), 0, none, none, []), !dominated, made)
            | L.Select (i, x) => fixed (v, p, Key (oper (6, v), i, s x, none, []), made)
            | L.Field (t, i, x) => fixed (v, p, Key (oper (7, v), t, s x, i, []), made)
            | L.Decon (t, x) => fixed (v, p, Key (oper (8, v), t, s x, none, []), made)
            | L.ConTag x => fixed (v, p, Key (oper (9, v), 0, s x, none, []), made)
            | L.ExnCon x => fixed (v, p, Key (oper (10, v), 0, s x, none, []), made)
            | L.Prim (name, xs) =>
                (* its effects as Effects', for those of the VM; a primitive
                   of the compiler's own that Low still has has every one *)
                let val {id, vm, ...} = Effects.primFacts name
                in
                  if vm = 0 orelse vm = Effects.raises then
                    if name = "unsafe_cast" then made
                    else
                      share (v, case xs of
                                  [x] => Key (oper (12, v), id, s x, none, [])
                                | [x, y] => Key (oper (12, v), id, s x, s y, [])
                                | x :: y :: more => Key (oper (12, v), id, s x, s y, List.map s more)
                                | [] => Key (oper (12, v), id, none, none, []), !dominated, made)
                  else if Effects.has (vm, Effects.orb (Effects.writes, Effects.system)) then kill made
                  else made
                end
            | L.Global g => share (v, Key (oper (13, v), g, none, none, []), !block, made)
            | L.Slot g => share (v, Key (oper (14, v), g, none, none, []), !block, made)
            | L.Call _ => kill made
            | L.CallN _ => kill made
            | L.CallK _ => kill made
            | L.SetGlobal _ => kill made
            | _ => made
          fun defs ([], made) = made
            | defs (L.Def (v, p) :: rest, made) = defs (rest, def (v, p, made))
            | defs (_ :: rest, made) = defs (rest, made)
          val made = defs (#instrs b, [])
          val () = List.app walk (Array.sub (children, i))
          fun unmake [] = ()
            | unmake (h :: rest) = (Cse.pop (known, h); unmake rest)
        in
          unmake made;
          dominated := #1 saved;
          constants := #2 saved
        end
      val () = List.app walk (Array.sub (children, n))
      fun kept [] = []
        | kept (L.Def (v, p) :: rest) =
            if Array.sub (sub, v) >= 0 then kept rest else L.Def (v, L.mapOperation s p) :: kept rest
        | kept (i :: rest) = i :: kept rest
      fun blockOf ({label, params, instrs, transfer} : L.block) : L.block =
        {label = label, params = params, instrs = kept instrs, transfer = L.mapTransfer s transfer}
    in
      (* a function whose definitions all stay is as it was *)
      if not (!any) then f
      else
        {id = #id f, name = #name f, params = #params f, ncaptured = #ncaptured f, nvars = #nvars f,
         blocks = List.map blockOf (#blocks f), pos = #pos f,
         (* a variable whose definition went has no representation *)
         reps = Vector.mapi (fn (x, r) => if x < nvars andalso Array.sub (sub, x) >= 0 then L.RAny else r) reps,
         result = #result f, captures = #captures f}
    end

  fun program (p : L.program) : L.program =
    let
      fun most ([], m) = m
        | most ((b : L.block) :: rest, m) = most (rest, if #label b > m then #label b else m)
      val labels = List.foldl (fn (f : L.func, m) => most (#blocks f, m)) 0 p + 1
    in
      List.map (func (Cse.table 1024, Array.array (labels, 0))) p
    end
end
