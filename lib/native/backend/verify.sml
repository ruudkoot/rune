(* The native back end's verifier (docs/plans/performance/
   ir-and-optimization.md, M14, D9 A): at lint level 2, each function's code
   checked against what the allocation made of it, and the image against
   its layout, where the slice's defects were (E13: the collector's masks,
   handlers' labels, the code's layout, the loader) and which the
   allocation's checker (NativeAlloc.check) does not see.

   The masks against the slots' liveness: which slots of the frame are live
   is worked out again, on the allocation's items and from the slots they
   read and write alone (a reload reads its slot, a spill writes it, a copy
   both, an operand read in memory reads it), not from the vregs whose
   liveness made the masks; every operation may raise into the innermost
   handler of the function installed there, so what is live into that
   handler is live into each, as the allocation has it. Every slot live
   where the code tells the collector (a landing, after the item's call or
   where that raises; a sync, before the item) is in the mask it tells, and
   none is read before it is written (live at the entry), nor a raw slot,
   which no mask has: the collector never reads one. Every label an item
   jumps to and every handler's is bound. A switch's tables (one of a match
   on a datatype may have two, of its constants and of its objects): after
   the code, and each entry where a block starts that the item jumps to,
   none a handler's; and each block the item names but its default in one of
   its tables, or jumped to by an instruction of it. The frame: the spill slots and
   the raw ones within it, the masks of its slots, within the most the
   sync's word has; the landings at odd offsets within the code, each pc
   once; the functions in the image in order, aligned, within the code,
   each once. A failure is a bug of the back end (Error.Bug), never a
   function left to the JIT. *)
structure NativeVerify =
struct
  structure A = NativeAlloc
  open NativeItems

  fun fail (what, m) = raise Error.Bug ("native verifier: " ^ what ^ ": " ^ m)

  fun bitsOf (m : IntInf.int) : int list =
    let fun go (k, m, acc) = if IntInf.<= (m, 0) then List.rev acc
                             else go (k + 1, IntInf.~>> (m, 0w1), if IntInf.andb (m, 1) = 1 then k :: acc else acc)
    in go (0, m, []) end
  fun slotsOf (mask, set : NativeImage.set) =
    bitsOf mask
    @ List.concat (Vector.foldri (fn (k, n, acc) => List.map (fn b => 64 + 16 * k + b) (bitsOf (IntInf.fromInt n)) :: acc) [] set)
  fun showSlot s = if isRaw s then "raw " ^ Int.toString (rawIndex s) else Int.toString s
  fun showSlots ss = "slots " ^ String.concatWith ", " (List.map showSlot ss)

  (* the slots an item reads and writes *)
  fun effects (Lab _) = ([], [])
    | effects (Op {kind, usub, ...}) =
        let
          val mem = List.mapPartial (fn (_, w) => if w <= ~2 then SOME (~2 - w) else NONE) usub
          val (r, w) = case kind of
                         Load s => ([s], [])
                       | Store (s, _) => ([], [s])
                       | Copy (from, s, _) => ([from], [s])
                       | _ => ([], [])
        in (A.sortU (r @ mem), A.sortU w) end

  (* one function: its name for the messages, the allocation's items and
     slots, its handlers' labels, its parameters, the bytecode's range of
     pcs, the most slots the target's frames have, whether its return words
     are the landings' addresses (x86-64), which are odd then, and what the
     emission made of it *)
  fun func {name : string, items = its : 'env item vector, nslots : int, nraw : int, handlers : int list, nparams : int,
            codeRange = (cstart : int, _ : int), maxFrame : int, oddLandings : bool, out : 'fixup fnOut} : unit =
    let
      val {frame, need, code, regEntry, lands, sets, told, size, tables, blocks, ...} = out
      val total = Word8Vector.length code
      val n = Vector.length its
      fun bad m = fail (name, m)

      (* ---- the frame ---- *)
      val () = if frame < 1 orelse frame > maxFrame then bad ("a frame of " ^ Int.toString frame ^ " slots") else ()
      val () = if nslots > frame then bad ("spill slots to " ^ Int.toString nslots ^ " past the frame's " ^ Int.toString frame) else ()
      val () = if nraw > frame then bad ("raw slots to " ^ Int.toString nraw ^ " past the frame's " ^ Int.toString frame) else ()
      val () = if need < frame then bad "less room than the frame" else ()
      val () = if regEntry < 0 orelse regEntry >= size then bad "an entry outside the code" else ()
      val () = if nparams > nslots then bad "parameters past the spill slots' base" else ()
      val effs = Vector.map effects its
      val () =
        Vector.appi (fn (i, (r, w)) =>
                       List.app (fn s => if (if isRaw s then rawIndex s >= nraw else s < nparams orelse s >= nslots)
                                         then bad ("item " ^ Int.toString i ^ " names slot " ^ showSlot s
                                                   ^ ", not a spill slot (" ^ Int.toString nparams ^ " to "
                                                   ^ Int.toString nslots ^ ")")
                                         else ()) (r @ w)) effs

      (* ---- the landings ---- *)
      val setVec = Vector.fromList sets
      fun landings ([], _, _) = ()
        | landings ({offset, pc, mask, set} :: rest, offs, pcs) =
            (if (offset mod 2 = 1) <> oddLandings orelse offset <= 0 orelse offset >= size
             then bad ("a landing at offset " ^ Int.toString offset ^ " of " ^ Int.toString size) else ();
             if IntMap.member (offs, offset) then bad ("two landings at offset " ^ Int.toString offset) else ();
             if pc <= cstart then bad ("a landing's pc " ^ Int.toString pc ^ " before the function's code") else ();
             if IntMap.member (pcs, pc) then bad ("two landings with pc " ^ Int.toString pc) else ();
             let val slots = slotsOf (mask, if Vector.length setVec = 0 then noSet
                                            else Vector.sub (setVec, set) handle Subscript => bad "a landing of no set")
             in if List.exists (fn s => s >= frame) slots then bad ("a landing's mask past the frame: " ^ showSlots slots) else () end;
             landings (rest, IntMap.insert (offs, offset, ()), IntMap.insert (pcs, pc, ())))
      val () = landings (lands, IntMap.empty, IntMap.empty)

      (* ---- the labels ---- *)
      val labIx = A.labelIndex its
      fun bound what l = if isSome (IntMap.find (labIx, l)) then () else bad (what ^ " " ^ Int.toString l ^ " never bound")
      val () = Vector.app (fn Op {targets, ...} => List.app (bound "a jump to label") targets | Lab _ => ()) its
      val () = List.app (bound "a handler's label") handlers

      (* ---- the tables, each after the one before ---- *)
      val handlerSet = List.foldl (fn (h, m) => IntMap.insert (m, h, ())) IntMap.empty handlers
      fun table ({item, at, entries, jumps}, (from, items)) =
        let
          fun wrong m = bad ("the table of item " ^ Int.toString item ^ " " ^ m)
          val targets = case Vector.sub (its, item) of Op {targets, ...} => targets | Lab _ => wrong "of no jump"
          val () = if at < from orelse at > total orelse at mod 4 <> 0 orelse entries < 1 orelse entries > (total - at) div 4
                   then wrong ("at offset " ^ Int.toString at ^ " of " ^ Int.toString total) else ()
          val () = List.app (fn l => if IntMap.member (handlerSet, l) then wrong "of a handler's block" else ()) targets
          val targetSet = List.foldl (fn (t, m) => IntMap.insert (m, t, ())) IntMap.empty targets
          (* where the blocks start that it may name *)
          val starts = List.foldl (fn ((l, k), m) => if IntMap.member (targetSet, l) then IntMap.insert (m, k, ()) else m)
                                  IntMap.empty blocks
          fun entry (k, seen) =
            if k = entries then seen
            else
              let
                val toInf = IntInf.+ (IntInf.fromInt at, Word32.toLargeIntX (Binary.getU32LE (code, at + 4 * k)))
                val found =
                  if IntInf.>= (toInf, 0) andalso IntInf.<= (toInf, IntInf.fromInt total)
                  then IntMap.find (starts, IntInf.toInt toInf)
                  else NONE
              in case found of
                   SOME () => if IntInf.toInt toInf >= size then wrong "of a block after the code"
                              else entry (k + 1, IntMap.insert (seen, IntInf.toInt toInf, ()))
                 | NONE => wrong ("has its entry " ^ Int.toString k ^ " at offset " ^ IntInf.toString toInf ^ ", no block of its item's")
              end
          (* where the entries of the item's tables go, so far *)
          val earlier = case IntMap.find (items, item) of SOME (seen, _, _) => seen | NONE => IntMap.empty
        in (at + 4 * entries, IntMap.insert (items, item, (entry (0, earlier), targets, jumps))) end
      val (tablesEnd, switches) = List.foldl table (size, IntMap.empty) tables
      val () = if tablesEnd <> total then bad "bytes after its tables" else ()
      val places = if IntMap.isEmpty switches then IntMap.empty
                   else List.foldl (fn ((l, k), m) => IntMap.insert (m, l, k)) IntMap.empty blocks
      val () =
        IntMap.appi (fn (item, (seen, targets, jumps)) =>
                       let
                         val jumped = List.foldl (fn (l, m) => IntMap.insert (m, l, ())) IntMap.empty jumps
                         fun wrong m = bad ("the table of item " ^ Int.toString item ^ " without its case " ^ m)
                         fun case' l =
                           if IntMap.member (jumped, l) then ()
                           else case IntMap.find (places, l) of
                                  NONE => wrong ("of block " ^ Int.toString l)
                                | SOME k => if IntMap.member (seen, k) then () else wrong ("at offset " ^ Int.toString k)
                       in case targets of _ :: cases => List.app case' cases | [] => () end) switches

      (* ---- the slots' liveness ---- *)
      val bl as {first, last, blockOf, nb} = A.blocksOf its
      val succs = A.succsOf (its, bl, labIx)
      fun labBlock l = Array.sub (blockOf, valOf (IntMap.find (labIx, l)))
      val inner = if n = 0 then NONE else A.innermost (its, handlers, bl, succs, labBlock)
      val liveIn = Array.array (nb, [] : int list)
      (* what the handler of a raise in item i needs *)
      fun needs i =
        case (inner, Vector.sub (its, i)) of
          (SOME inner, Op _) => let val h = Array.sub (inner, i) in if h < 0 then [] else Array.sub (liveIn, labBlock h) end
        | _ => []
      (* back through block b from what is live out of it; f told each
         item's live out, with what its handler needs, and live in *)
      fun through (b, out, f) =
        let
          fun back (i, live) =
            if i < Array.sub (first, b) then live
            else
              let
                val (r, w) = Vector.sub (effs, i)
                val needs = needs i
                val inn = A.sunion (needs, A.sunion (r, A.sdiff (live, w)))
              in f (i, A.sunion (live, needs), inn); back (i - 1, inn) end
        in back (Array.sub (last, b), out) end
      fun outOf b = List.foldl (fn (s, a) => A.sunion (Array.sub (liveIn, s), a)) [] (Array.sub (succs, b))
      fun pass () =
        let
          val ch = ref false
          fun step b =
            if b < 0 then ()
            else
              let val inn = through (b, outOf b, fn _ => ())
              in if A.same (inn, Array.sub (liveIn, b)) then () else (Array.update (liveIn, b, inn); ch := true);
                 step (b - 1)
              end
          val () = step (nb - 1)
        in !ch end
      fun loop () = if pass () then loop () else ()
      val () = if n = 0 then () else loop ()

      (* what the code tells against what is live *)
      val byItem = List.foldl (fn ((i, k, m), acc) => IntMap.insert (acc, i, (k, m) :: (case IntMap.find (acc, i) of
                                                                                          SOME l => l | NONE => [])))
                              IntMap.empty told
      fun checkItem (i, out, inn) =
        case IntMap.find (byItem, i) of
          NONE => ()
        | SOME ts =>
            List.app (fn (k, m) =>
                        let
                          val (what, live) =
                            case k of
                              Landing => ("a landing", out)
                            | Sync => ("a sync", inn)
                            | Entry => ("the entry's sync", inn)
                          val missing = List.filter (fn s => not (isRaw s orelse isLive (m, s))) live
                        in
                          if List.null missing then ()
                          else bad (what ^ " in item " ^ Int.toString i ^ " leaves out live " ^ showSlots missing);
                          if List.exists (fn s => s >= frame) (slotsOf m) then bad (what ^ "'s mask past the frame") else ()
                        end) ts
      val () = Array.appi (fn (b, _) => ignore (through (b, outOf b, checkItem))) first
      val () =
        if n = 0 then ()
        else case Array.sub (liveIn, 0) of
               [] => ()
             | ss => bad ("read before written: " ^ showSlots ss)
    in () end

  (* the image: its functions in order, aligned, within its code, each
     once and of the program; its helpers' and reals' slots after them *)
  fun image ({nprog, funcs, code, helpers, reals, ...} : NativeImage.image) : unit =
    let
      val size = Word8Vector.length code
      fun bad m = fail ("the image", m)
      fun go ([], _, _) = ()
        | go (({id, start, size = s, ...} : NativeImage.func) :: rest, at, ids) =
            (if id < 0 orelse id >= nprog then bad ("function " ^ Int.toString id ^ " of " ^ Int.toString nprog) else ();
             if IntMap.member (ids, id) then bad ("function " ^ Int.toString id ^ " twice") else ();
             if start < at orelse start mod 16 <> 0 orelse s <= 0 orelse start > size orelse s > size - start
             then bad ("function " ^ Int.toString id ^ " at " ^ Int.toString start ^ ", size " ^ Int.toString s) else ();
             go (rest, start + s, IntMap.insert (ids, id, ())))
      val () = go (funcs, 0, IntMap.empty)
      val codeEnd = List.foldl (fn ({start, size = s, ...} : NativeImage.func, e) => Int.max (e, start + s)) 0 funcs
      val () = List.app (fn (at, h) => if at < codeEnd orelse at mod 8 <> 0 orelse size < 8 orelse at > size - 8
                                       then bad ("helper " ^ h ^ "'s slot at " ^ Int.toString at) else ()) helpers
      val () = List.app (fn (at, r) => if at < codeEnd orelse at mod 8 <> 0 orelse size < 8 orelse at > size - 8
                                       then bad ("real " ^ Int.toString r ^ "'s slot at " ^ Int.toString at) else ()) reals
    in () end
end
