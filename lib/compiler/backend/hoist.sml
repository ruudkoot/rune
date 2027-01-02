(* What a loop reads again each time round, read once before it
   (docs/ir.md, hoist): an optional pass on Low that no level runs
   (Pass.noLevel; ir-and-optimization M5 and R58).

   The loop is a function's own, of its calls of itself in tail position,
   which Lower makes jumps back to the block after the entry, whose
   parameters are the function's (docs/ir.md, Loops). A parameter that each
   jump back gives itself never changes: it is what the entry gave it. A
   field of it, and a field of such a field, is then read in the entry and
   is a parameter of the head in turn, which each jump back gives on: all
   that may live across a jump back (Regs; LowLint, loops). A parameter that
   nothing but the jumps back reads after that goes.

   What is read in the entry is read whatever the loop does first, so only
   what every value of the type has is: a tuple's field (Select), and a
   constructor's (Field, Decon) where its datatype has no other. A field of
   one of several constructors is read under the test that says the value
   has it: MLton's tyan read one above it, and died. Low does not say which
   datatype a value is of, but a value whose tag its function never asks
   has one constructor, or its fields would not be read (docs/ir.md, What a
   Low keeps: LowShapes).

   And only what the loop reads each time round, at a place that every way
   from the head to a jump back goes through. Where its first time round is
   sure to come, the entry reads no more than the loop did. From elsewhere
   -- after the test that ends the loop -- a loop that ends at once would
   not have read it: two reads at least move from there, and from where
   every way goes round again or raises. MLton's ratio-regions has loops of
   one such read, which go round seldom (1.0% more instructions at tier 2
   without the rule of two), and life's look for one element, may end after
   they read, and would keep the field in a register besides (4.0%). *)
structure Hoist =
struct
  structure L = Low

  (* index holds a block's place by its label: every function's, each
     writing its own blocks' before it reads them *)
  fun func (index : int array) (f : L.func) : L.func =
    case #blocks f of
      {transfer = L.Goto (head, entryArgs), ...} :: (first : L.block) :: _ =>
        if #label first <> head orelse L.suspensionCode f then f
        else
          let
            val blocks = Vector.fromList (#blocks f)
            val n = Vector.length blocks
            val () = Vector.appi (fn (i, b : L.block) => Array.update (index, #label b, i)) blocks
            fun place l = Array.sub (index, l)
            (* where a block goes on to, a handler it pushes too *)
            fun next (b : L.block) : int list =
              List.foldl (fn (L.Push l, js) => place l :: js | (_, js) => js) (List.map place (L.succs (#transfer b))) (#instrs b)
            (* the jumps back to the head, the last first; a block other
               than the entry and them goes to it by no other transfer, or
               the loop is left *)
            val (latches, plain) =
              Vector.foldl (fn (b : L.block, (ls, plain)) =>
                              case #transfer b of
                                L.Goto (l, xs) => (if l = head then xs :: ls else ls, plain)
                              | t => (ls, plain andalso not (List.exists (fn l => l = head) (L.succs t))))
                           ([], true) blocks
            val latches = List.take (latches, List.length latches - 1)
          in
            if null latches orelse not plain then f else loop (f, blocks, next, entryArgs, latches)
          end
    | _ => f

  (* f, whose loop's head is its second block: next where each block goes,
     entryArgs what the entry gives the head, latches what each jump back
     does *)
  and loop (f : L.func, blocks : L.block vector, next : L.block -> int list, entryArgs : L.var list, latches : L.var list list) : L.func =
    let
      val n = Vector.length blocks
      val head = 1
      fun block i : L.block = Vector.sub (blocks, i)
      val nvars = #nvars f
      val reps = #reps f
      fun repOf v = if v < Vector.length reps then Vector.sub (reps, v) else L.RAny
      (* what each parameter that never changes is in the entry, and then
         each field read there, ~1 of any other variable *)
      val atEntry = Array.array (nvars, ~1)
      fun still ([], _, _) = ()
        | still (p :: ps, x :: xs, ls) =
            (if List.all (fn l => hd l = p) ls then Array.update (atEntry, p, x) else ();
             still (ps, xs, List.map tl ls))
        | still _ = Error.bug "Hoist: a jump of other arguments than its block has parameters"
      val params = #params (block head)
      val () = still (params, entryArgs, latches)
      (* of each block of the loop, the last first: whether a way from it
         comes to a jump back, and whether every way does, or raises, with
         no loop inside this one on it; and the heads of those loops *)
      val leads = Array.array (n, false)
      val again = Array.array (n, false)
      val inner = Array.array (n, false)
      fun ways i =
        if i < head then ()
        else
          let
            val b = block i
            fun goes j = j = head orelse (j > i andalso Array.sub (leads, j))
            fun back j = j = head orelse (j > i andalso Array.sub (again, j))
            val js = next b
          in
            Array.update (leads, i, List.exists goes js);
            Array.update (again, i, case #transfer b of L.Raise _ => true | _ => not (null js) andalso List.all back js);
            List.app (fn j => if j <= i andalso j <> head then Array.update (inner, j, true) else ()) js;
            ways (i - 1)
          end
      (* the tag of the constructor each variable's fields are read as of,
         unasked where none is, and asked where the function asks which it
         has, of a primitive too, or reads those of two *)
      val unasked = ~1
      val asked = ~2
      val tags = Array.array (nvars, unasked)
      fun ask v = Array.update (tags, v, asked)
      fun readsOf (tag, v) =
        let val t = Array.sub (tags, v) in if t = tag then () else Array.update (tags, v, if t = unasked then tag else asked) end
      fun asks (b : L.block) =
        (List.app (fn L.Def (_, L.Field (tag, _, v)) => readsOf (tag, v)
                    | L.Def (_, L.Decon (tag, v)) => readsOf (tag, v)
                    | L.Def (_, L.ConTag v) => ask v
                    | L.Def (_, L.Prim (_, vs)) => List.app ask vs
                    | _ => ()) (#instrs b);
         case #transfer b of L.IfTag (v, _, _, _, _) => ask v | L.Switch (v, _, _, _) => ask v | _ => ())
      fun one v = Array.sub (tags, v) <> asked
      (* what a step reads a field of, where every value of its type has it *)
      fun source (oper : L.operation) : L.var option =
        let
          fun ptr (x, ok) = if ok andalso repOf x = L.RPtr then SOME x else NONE
        in
          case oper of
            L.Select (_, x) => ptr (x, true)
          | L.Field (_, _, x) => ptr (x, one x)
          | L.Decon (_, x) => ptr (x, one x)
          | _ => NONE
        end
      (* the reads that move, the last first: the variable each defines, the
         one it is in the entry, and how it is read there *)
      val moved : (L.var * L.var * L.operation) list ref = ref []
      val count = ref 0
      fun reads ([], kept) = List.rev kept
        | reads ((ins as L.Def (v, oper)) :: rest, kept) =
            let
              val y = case source oper of SOME x => Array.sub (atEntry, x) | NONE => ~1
            in
              if y >= 0 andalso Pass.spend () then
                let val w = nvars + !count
                in
                  count := !count + 1; Array.update (atEntry, v, w);
                  moved := (v, w, L.mapOperation (fn _ => y) oper) :: !moved; reads (rest, kept)
                end
              else reads (rest, ins :: kept)
            end
        | reads (ins :: rest, kept) = reads (rest, ins :: kept)
      val instrs = Vector.tabulate (n, fn i => ref (#instrs (block i)))
      (* the blocks reads move from, each with whether the loop's first time
         round is sure to come to it, found over the loop's blocks in their
         order: far is the furthest one that a way to a jump back goes to
         from a block before, so that one none goes past is on every way;
         and sure the next that the first time round is sure to come to
         before a loop inside this one *)
      fun walk (i, far, sure) : (int * bool) list =
        if i >= n orelse far >= n then []
        else
          let
            val js = next (block i)
            val here = Array.sub (leads, i) andalso far <= i andalso (i = sure orelse Array.sub (again, i))
            fun further (j, far) =
              if j = head then n else if j > i andalso Array.sub (leads, j) then Int.max (j, far) else far
            val rest = walk (i + 1, if Array.sub (leads, i) then List.foldl further far js else far,
                             if i <> sure then sure else case js of [j] => if Array.sub (inner, j) then ~1 else j | _ => ~1)
          in if here then (i, i = sure) :: rest else rest end
      (* how many reads would move from blocks not so sure *)
      fun late (places : (int * bool) list) : int =
        let
          val will = Array.array (nvars, false)
          fun step sure (L.Def (v, oper), k) =
                (case source oper of
                   SOME x => if Array.sub (atEntry, x) >= 0 orelse Array.sub (will, x)
                             then (Array.update (will, v, true); if sure then k else k + 1) else k
                 | NONE => k)
            | step _ (_, k) = k
        in List.foldl (fn ((i, sure), k) => List.foldl (step sure) k (#instrs (block i))) 0 places end
      fun move () =
        let
          val places = walk (head, head, head)
          val places = if late places = 1 then List.filter #2 places else places
        in List.app (fn (i, _) => let val r = Vector.sub (instrs, i) in r := reads (!r, []) end) places end
    in
      if List.all (fn p => Array.sub (atEntry, p) < 0) params then f
      else (Vector.app asks blocks; ways (n - 1); move ();
            if null (!moved) then f
            else
              let
                (* the variables the function still reads, but for what a
                   jump back gives a parameter that never changes *)
                val read = Array.array (nvars + !count, false)
                fun use x = Array.update (read, x, true)
                fun uses i =
                  if i >= n then ()
                  else
                    (List.app (fn L.Def (_, oper) => List.app use (L.uses oper) | _ => ()) (!(Vector.sub (instrs, i)));
                     (case #transfer (block i) of
                        L.Goto (l, xs) =>
                          if l = #label (block head) then ListPair.app (fn (p, x) => if x = p andalso i > 0 then () else use x) (params, xs)
                          else List.app use xs
                      | t => List.app use (L.transferUses t));
                     uses (i + 1))
                val () = uses 0
                val gone = Array.array (nvars, false)
                val moved = List.rev (!moved)
                val carried = List.filter (fn (v, _, _) => Array.sub (read, v)) moved
                fun keeps p = Array.sub (atEntry, p) < 0 orelse Array.sub (read, p)
                fun given (xs, more) = List.mapPartial (fn (p, x) => if keeps p then SOME x else NONE) (ListPair.zip (params, xs)) @ more
                val inside = List.map #1 carried
                (* a parameter gone, and a read whose field is not carried,
                   have no representation *)
                val () = List.app (fn p => if keeps p then () else Array.update (gone, p, true)) params
                val () = List.app (fn (v, _, _) => if Array.sub (read, v) then () else Array.update (gone, v, true)) moved
                fun made (i, {label, params = ps, transfer, ...} : L.block) : L.block =
                  {label = label, params = if i = head then given (ps, inside) else ps,
                   instrs = !(Vector.sub (instrs, i)) @ (if i = 0 then List.map (fn (_, w, oper) => L.Def (w, oper)) moved else []),
                   transfer = case transfer of
                                L.Goto (l, xs) =>
                                  if l = #label (block head) then L.Goto (l, given (xs, if i = 0 then List.map #2 carried else inside)) else transfer
                              | t => t}
              in
                {id = #id f, name = #name f, params = #params f, ncaptured = #ncaptured f, nvars = nvars + !count,
                 blocks = Vector.foldri (fn (i, b, bs) => made (i, b) :: bs) [] blocks, pos = #pos f,
                 reps = Vector.concat [Vector.tabulate (nvars, fn v => if Array.sub (gone, v) then L.RAny else repOf v),
                                       Vector.fromList (List.map (fn (v, _, _) => repOf v) moved)],
                 result = #result f, captures = #captures f}
              end)
    end

  fun program (p : L.program) : L.program =
    let
      val labels = List.foldl (fn (f : L.func, m) => List.foldl (fn (b : L.block, m) => Int.max (#label b, m)) m (#blocks f)) 0 p + 1
    in
      List.map (func (Array.array (labels, 0))) p
    end
end
