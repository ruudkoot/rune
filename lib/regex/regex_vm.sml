(* Hybrid bytecode compiler and execution engines for lib/regex:
   - Linear-time Thompson NFA (boolean isMatch) and Pike VM (leftmost-first
     captures) for all backreference-free / lookaround-free / atomic-free /
     possessive-free patterns (ReDoS-immune).
   - Step-bounded memoized backtracking VM for patterns containing
     backreferences, lookarounds, atomic groups, or possessive quantifiers. *)
structure RegexVm =
struct
  exception StepLimitExceeded

  structure MemoTable = HashTableFn (
  struct
    type hash_key = int * int * int vector
    fun hash (pc, pos, rk) = Hash.triple (Hash.int, Hash.int, Hash.vector Hash.int) (pc, pos, rk)
    fun same ((p1, pos1, rk1), (p2, pos2, rk2)) =
      p1 = p2 andalso pos1 = pos2 andalso
      let
        val len = Vector.length rk1
        fun go i = i >= len orelse (Vector.sub (rk1, i) = Vector.sub (rk2, i) andalso go (i + 1))
      in len = Vector.length rk2 andalso go 0 end
  end)

  datatype inst =
      IChar of int
    | ICharCI of int
    | IClass of RegexClass.t
    | IAnchorStart of bool
    | IAnchorEnd of bool
    | IInputStart
    | IInputEnd
    | IInputEndOptNL
    | IWordBoundary of bool
    | ISplit of int * int
    | IJmp of int
    | ISave of int
    | IBackref of int * bool
    | IAtomic of int * int
    | ILookahead of bool * int * int
    | ILookbehind of bool * int * int * int
    | IMatch
    | ISubMatch

  type span = {start : int, length : int}

  type raw_match = {
    whole : span,
    groups : span option vector,
    startCp : int,
    endCp : int
  }

  type program = {
    insts : inst vector,
    numGroups : int,
    numSlots : int,
    usesBacktrackVm : bool,
    unmatchedBackrefEmpty : bool,
    refGroups : int vector,
    anchored : bool,
    maxSteps : int
  }

  val maxCompiledInsts = 200000
  val maxCompileWork = 400000
  val maxGen = 1000000000
  val noCycle = 1000000000

  fun numGroups (p : program) : int = #numGroups p

  fun isAsciiStr (s : string) : bool =
    let
      val len = size s
      fun go i = i >= len orelse (Char.ord (String.sub (s, i)) < 128 andalso go (i + 1))
    in
      go 0
    end

  fun decodeCodePoints (s : string) : int vector =
    let val len = size s
    in
      if isAsciiStr s then
        Vector.tabulate (len, fn i => Char.ord (String.sub (s, i)))
      else
        let
          fun go (i, acc) =
            if i >= len then Vector.fromList (List.rev acc)
            else
              let val b = Char.ord (String.sub (s, i))
              in
                if b < 128 then go (i + 1, b :: acc)
                else
                  let val (cp, step) = Utf8.next (s, i)
                  in go (i + step, cp :: acc) end
              end
        in
          go (0, [])
        end
    end

  fun decodeInput (s : string) : int vector * int vector =
    let val len = size s
    in
      if isAsciiStr s then
        (Vector.tabulate (len, fn i => Char.ord (String.sub (s, i))),
         Vector.tabulate (len + 1, fn i => i))
      else
        let
          fun go (i, cpsAcc, offsAcc) =
            if i >= len then
              (Vector.fromList (List.rev cpsAcc), Vector.fromList (List.rev (len :: offsAcc)))
            else
              let val b = Char.ord (String.sub (s, i))
              in
                if b < 128 then
                  go (i + 1, b :: cpsAcc, i :: offsAcc)
                else
                  let val (cp, step) = Utf8.next (s, i)
                  in go (i + step, cp :: cpsAcc, i :: offsAcc) end
              end
        in
          go (0, [], [])
        end
    end

  fun findByteBoundary (offs : int vector, byteOff : int) : int option =
    BinarySearch.find Int.compare (offs, byteOff)

  (* ---- Bytecode compiler ---- *)

  fun compile {dialect : RegexAst.dialect, flags : RegexAst.flags,
               expr : RegexAst.expr, numGroups : int, usesBacktrackVm : bool,
               maxSteps : int} : program =
    let
      val _ = flags
      val errCode = RegexAst.errCodeOf dialect
      val buf : inst DynArray.t = DynArray.new (64, IMatch)
      val refGroupList : int list ref = ref []
      val compileWork = ref 0

      fun failSize () =
        raise RegexAst.SyntaxError {
          code = errCode,
          offset = 0,
          message = "compiled regular expression exceeds size limit"
        }

      fun tickWork () : unit =
        let val w = !compileWork + 1
        in
          if w > maxCompileWork then failSize ()
          else compileWork := w
        end

      fun emit (ins : inst) : int =
        let val pc = DynArray.length buf
        in
          if pc >= maxCompiledInsts then failSize ()
          else (DynArray.push (buf, ins); pc)
        end

      fun patch (pc : int, ins : inst) : unit =
        DynArray.update (buf, pc, ins)

      fun addRefGroup g =
        if List.exists (fn x => x = g) (!refGroupList) then ()
        else refGroupList := g :: !refGroupList

      fun compileExpr (e : RegexAst.expr) : unit =
        (tickWork ();
         case e of
           RegexAst.Empty => ()
         | RegexAst.Char c => ignore (emit (IChar c))
         | RegexAst.CharCI fc => ignore (emit (ICharCI fc))
         | RegexAst.Class cls => ignore (emit (IClass cls))
         | RegexAst.StartAnchor ml => ignore (emit (IAnchorStart ml))
         | RegexAst.EndAnchor ml => ignore (emit (IAnchorEnd ml))
         | RegexAst.InputStart => ignore (emit IInputStart)
         | RegexAst.InputEnd => ignore (emit IInputEnd)
         | RegexAst.InputEndOptNL => ignore (emit IInputEndOptNL)
         | RegexAst.WordBoundary pos => ignore (emit (IWordBoundary pos))
         | RegexAst.Backref (g, ci) => (addRefGroup g; ignore (emit (IBackref (g, ci))))
         | RegexAst.Capture (g, inner) =>
             (ignore (emit (ISave (2 * g)));
              compileExpr inner;
              ignore (emit (ISave (2 * g + 1))))
         | RegexAst.Seq es => List.app compileExpr es
         | RegexAst.Alt [] => ()
         | RegexAst.Alt [single] => compileExpr single
         | RegexAst.Alt es =>
             let
               val vec = Vector.fromList es
               val total = Vector.length vec
               val jmps : int list ref = ref []
               fun emitRange (lo : int, hi : int) : unit =
                 if lo + 1 = hi then
                   (compileExpr (Vector.sub (vec, lo));
                    if hi < total then
                      jmps := emit (IJmp 0) :: !jmps
                    else ())
                 else
                   let
                     val () = tickWork ()
                     val mid = lo + (hi - lo) div 2
                     val splitPc = emit (ISplit (0, 0))
                     val l1 = DynArray.length buf
                     val () = emitRange (lo, mid)
                     val l2 = DynArray.length buf
                     val () = emitRange (mid, hi)
                   in
                     patch (splitPc, ISplit (l1, l2))
                   end
               val () = emitRange (0, total)
               val lEnd = DynArray.length buf
             in
               List.app (fn jpc => patch (jpc, IJmp lEnd)) (!jmps)
             end
         | RegexAst.Repeat {body, min, max, mode} =>
             (case mode of
                RegexAst.Greedy => compileRepeat (body, min, max, true)
              | RegexAst.Reluctant => compileRepeat (body, min, max, false)
              | RegexAst.Possessive =>
                  compileExpr (RegexAst.Atomic (RegexAst.Repeat {
                    body = body, min = min, max = max, mode = RegexAst.Greedy
                  })))
         | RegexAst.Atomic inner =>
             let
               val insPc = emit (IAtomic (0, 0))
               val bodyPc = DynArray.length buf
               val () = compileExpr inner
               val _ = emit ISubMatch
               val afterPc = DynArray.length buf
             in
               patch (insPc, IAtomic (bodyPc, afterPc))
             end
         | RegexAst.Lookahead (positive, inner) =>
             let
               val insPc = emit (ILookahead (positive, 0, 0))
               val bodyPc = DynArray.length buf
               val () = compileExpr inner
               val _ = emit ISubMatch
               val afterPc = DynArray.length buf
             in
               patch (insPc, ILookahead (positive, bodyPc, afterPc))
             end
         | RegexAst.Lookbehind (positive, width, inner) =>
             let
               val insPc = emit (ILookbehind (positive, width, 0, 0))
               val bodyPc = DynArray.length buf
               val () = compileExpr inner
               val _ = emit ISubMatch
               val afterPc = DynArray.length buf
             in
               patch (insPc, ILookbehind (positive, width, bodyPc, afterPc))
             end)

      and compileRepeat (body, min, maxOpt, greedy) =
        case body of
          RegexAst.Empty => ()
        | _ =>
            (case (min, maxOpt) of
               (0, SOME 0) => ()
             | (0, SOME 1) =>
                 let
                   val splitPc = emit (ISplit (0, 0))
                   val lBody = DynArray.length buf
                   val () = compileExpr body
                   val lAfter = DynArray.length buf
                 in
                   if greedy then patch (splitPc, ISplit (lBody, lAfter))
                   else patch (splitPc, ISplit (lAfter, lBody))
                 end
             | (0, NONE) =>
                 let
                   val splitPc = emit (ISplit (0, 0))
                   val lBody = DynArray.length buf
                   val () = compileExpr body
                   val _ = emit (IJmp splitPc)
                   val lAfter = DynArray.length buf
                 in
                   if greedy then patch (splitPc, ISplit (lBody, lAfter))
                   else patch (splitPc, ISplit (lAfter, lBody))
                 end
             | (1, NONE) =>
                 let
                   val lBody = DynArray.length buf
                   val () = compileExpr body
                   val splitPc = emit (ISplit (0, 0))
                   val lAfter = DynArray.length buf
                 in
                   if greedy then patch (splitPc, ISplit (lBody, lAfter))
                   else patch (splitPc, ISplit (lAfter, lBody))
                 end
             | (k, NONE) =>
                 let
                   fun emitReq 0 = ()
                     | emitReq r = (tickWork (); compileExpr body; emitReq (r - 1))
                 in
                   emitReq k;
                   compileRepeat (body, 0, NONE, greedy)
                 end
             | (k, SOME m) =>
                 let
                   fun emitReq 0 = ()
                     | emitReq r = (tickWork (); compileExpr body; emitReq (r - 1))
                   val () = emitReq k
                   val optCount = m - k
                   fun emitOpt (0, splits) = splits
                     | emitOpt (r, splits) =
                         let
                           val () = tickWork ()
                           val sp = emit (ISplit (0, 0))
                           val lBody = DynArray.length buf
                           val () = compileExpr body
                         in
                           emitOpt (r - 1, (sp, lBody) :: splits)
                         end
                   val splits = emitOpt (optCount, [])
                   val lAfter = DynArray.length buf
                 in
                   List.app (fn (sp, lBody) =>
                     if greedy then patch (sp, ISplit (lBody, lAfter))
                     else patch (sp, ISplit (lAfter, lBody))) splits
                 end)

      val anchored = (dialect = RegexAst.Xsd1_1 orelse dialect = RegexAst.IRegexp)
      val _ = emit (ISave 0)
      val () = if anchored then ignore (emit IInputStart) else ()
      val () = compileExpr expr
      val () = if anchored then ignore (emit IInputEnd) else ()
      val _ = emit (ISave 1)
      val _ = emit IMatch
      val insts = DynArray.toVector buf
      val refGroups = Vector.fromList (ListSort.sort Int.compare (!refGroupList))
    in
      {insts = insts,
       numGroups = numGroups,
       numSlots = 2 * (numGroups + 1),
       usesBacktrackVm = usesBacktrackVm,
       unmatchedBackrefEmpty = (dialect <> RegexAst.PcreLite),
       refGroups = refGroups,
       anchored = anchored,
       maxSteps = maxSteps}
    end

  fun checkAnchorStart (multiLine : bool, cps : int vector, n : int, pos : int) : bool =
    pos = 0 orelse (multiLine andalso pos > 0 andalso pos < n andalso Vector.sub (cps, pos - 1) = 0x0A)

  fun checkAnchorEnd (multiLine : bool, cps : int vector, n : int, pos : int) : bool =
    pos = n orelse (multiLine andalso pos < n andalso Vector.sub (cps, pos) = 0x0A)

  fun checkInputEndOptNL (cps : int vector, n : int, pos : int) : bool =
    pos = n orelse (pos = n - 1 andalso Vector.sub (cps, pos) = 0x0A)

  fun checkWordBoundary (positive : bool, cps : int vector, n : int, pos : int) : bool =
    let
      val prevW = pos > 0 andalso RegexClass.isPcreWordChar (Vector.sub (cps, pos - 1))
      val currW = pos < n andalso RegexClass.isPcreWordChar (Vector.sub (cps, pos))
    in
      if positive then prevW <> currW else prevW = currW
    end

  fun slotsToMatch (numGroups : int, offs : int vector, slots : int vector) : raw_match =
    let
      val s0 = Vector.sub (slots, 0)
      val e0 = Vector.sub (slots, 1)
      val bStart = Vector.sub (offs, s0)
      val bEnd = Vector.sub (offs, e0)
      val groups =
        Vector.tabulate (numGroups, fn i =>
          let
            val g = i + 1
            val gs = Vector.sub (slots, 2 * g)
            val ge = Vector.sub (slots, 2 * g + 1)
          in
            if gs >= 0 andalso ge >= 0 then
              let
                val bs = Vector.sub (offs, gs)
                val be = Vector.sub (offs, ge)
              in
                SOME {start = bs, length = be - bs}
              end
            else NONE
          end)
    in
      {whole = {start = bStart, length = bEnd - bStart},
       groups = groups,
       startCp = s0,
       endCp = e0}
    end

  fun capsToMatch (numGroups : int, offs : int vector, s0 : int, e0 : int, caps : int vector) : raw_match =
    let
      val bStart = Vector.sub (offs, s0)
      val bEnd = Vector.sub (offs, e0)
      val groups =
        Vector.tabulate (numGroups, fn i =>
          let
            val gs = Vector.sub (caps, 2 * i)
            val ge = Vector.sub (caps, 2 * i + 1)
          in
            if gs >= 0 andalso ge >= 0 then
              let
                val bs = Vector.sub (offs, gs)
                val be = Vector.sub (offs, ge)
              in
                SOME {start = bs, length = be - bs}
              end
            else NONE
          end)
    in
      {whole = {start = bStart, length = bEnd - bStart},
       groups = groups,
       startCp = s0,
       endCp = e0}
    end

  fun nextGen (seen : int array, gen : int ref) : int =
    let val g = !gen
    in
      if g >= maxGen then
        (Array.modify (fn _ => ~1) seen;
         gen := 1;
         0)
      else
        (gen := g + 1;
         g)
    end

  (* ---- Engine 1: Linear-time Thompson NFA (boolean isMatch) ---- *)

  fun thompsonIsMatch (prog : program, cps : int vector) : bool =
    let
      val insts = #insts prog
      val numInsts = Vector.length insts
      val anchored = #anchored prog
      val n = Vector.length cps
      val seen = Array.array (numInsts, ~1)
      val gen = ref 0

      fun addPc (startPc : int, pos : int, g : int, outRef : int list ref) : bool =
        let
          fun go [] = false
            | go (pc :: stk) =
                if Array.sub (seen, pc) = g then go stk
                else
                  (Array.update (seen, pc, g);
                   case Vector.sub (insts, pc) of
                     IJmp target => go (target :: stk)
                   | ISplit (p1, p2) => go (p1 :: p2 :: stk)
                   | ISave _ => go ((pc + 1) :: stk)
                   | IAnchorStart ml =>
                       if checkAnchorStart (ml, cps, n, pos) then go ((pc + 1) :: stk)
                       else go stk
                   | IAnchorEnd ml =>
                       if checkAnchorEnd (ml, cps, n, pos) then go ((pc + 1) :: stk)
                       else go stk
                   | IInputStart =>
                       if pos = 0 then go ((pc + 1) :: stk) else go stk
                   | IInputEnd =>
                       if pos = n then go ((pc + 1) :: stk) else go stk
                   | IInputEndOptNL =>
                       if checkInputEndOptNL (cps, n, pos) then go ((pc + 1) :: stk)
                       else go stk
                   | IWordBoundary positive =>
                       if checkWordBoundary (positive, cps, n, pos) then go ((pc + 1) :: stk)
                       else go stk
                   | IMatch => true
                   | _ => (outRef := pc :: !outRef; go stk))
        in
          go [startPc]
        end

      val clistRef = ref []
      val g0 = nextGen (seen, gen)
    in
      if addPc (0, 0, g0, clistRef) then true
      else
        let
          fun loop (pos, clist) =
            if pos >= n then false
            else if null clist andalso anchored then false
            else
              let
                val cp = Vector.sub (cps, pos)
                val g = nextGen (seen, gen)
                val nlistRef = ref []
                fun step [] = false
                  | step (pc :: rest) =
                      let
                        val ok =
                          case Vector.sub (insts, pc) of
                            IChar c => cp = c
                          | ICharCI fc => RegexClass.foldCodePoint cp = fc
                          | IClass cls => RegexClass.matches (cls, cp)
                          | _ => false
                      in
                        if ok andalso addPc (pc + 1, pos + 1, g, nlistRef) then true
                        else step rest
                      end
              in
                if step clist then true
                else if (not anchored) andalso addPc (0, pos + 1, g, nlistRef) then true
                else loop (pos + 1, List.rev (!nlistRef))
              end
        in
          loop (0, List.rev (!clistRef))
        end
    end

  (* ---- Engine 2: Linear-time Pike VM (leftmost-first captures) ---- *)

  fun pikeFindFirstWithState (prog : program, cps : int vector, offs : int vector,
                              startIdx : int, seen : int array, gen : int ref) : raw_match option =
    let
      val insts = #insts prog
      val numGroups = #numGroups prog
      val numCapSlots = 2 * numGroups
      val anchored = #anchored prog
      val n = Vector.length cps
      val bestMatch : (int * int * int vector) option ref = ref NONE
      val emptyCaps = Vector.tabulate (numCapSlots, fn _ => ~1)

      fun setCapSlot (caps : int vector, k : int, v : int) : int vector =
        Vector.tabulate (numCapSlots, fn i => if i = k then v else Vector.sub (caps, i))

      (* Priority-ordered iterative epsilon closure; returns true iff IMatch was hit
         so caller immediately stops exploring lower-priority branches or threads. *)
      fun addThread (initPc : int, initStart : int, initCaps : int vector,
                     pos : int, g : int,
                     outRef : (int * int * int vector) list ref) : bool =
        let
          fun go [] = false
            | go ((pc, s0, caps) :: stk) =
                if Array.sub (seen, pc) = g then go stk
                else
                  (Array.update (seen, pc, g);
                   case Vector.sub (insts, pc) of
                     IJmp target => go ((target, s0, caps) :: stk)
                   | ISplit (p1, p2) =>
                       go ((p1, s0, caps) :: (p2, s0, caps) :: stk)
                   | ISave 0 =>
                       go ((pc + 1, pos, caps) :: stk)
                   | ISave 1 =>
                       go ((pc + 1, s0, caps) :: stk)
                   | ISave k =>
                       go ((pc + 1, s0, setCapSlot (caps, k - 2, pos)) :: stk)
                   | IAnchorStart ml =>
                       if checkAnchorStart (ml, cps, n, pos) then go ((pc + 1, s0, caps) :: stk)
                       else go stk
                   | IAnchorEnd ml =>
                       if checkAnchorEnd (ml, cps, n, pos) then go ((pc + 1, s0, caps) :: stk)
                       else go stk
                   | IInputStart =>
                       if pos = 0 then go ((pc + 1, s0, caps) :: stk) else go stk
                   | IInputEnd =>
                       if pos = n then go ((pc + 1, s0, caps) :: stk) else go stk
                   | IInputEndOptNL =>
                       if checkInputEndOptNL (cps, n, pos) then go ((pc + 1, s0, caps) :: stk)
                       else go stk
                   | IWordBoundary positive =>
                       if checkWordBoundary (positive, cps, n, pos) then go ((pc + 1, s0, caps) :: stk)
                       else go stk
                   | IMatch =>
                       (bestMatch := SOME (s0, pos, caps); true)
                   | _ =>
                       (outRef := (pc, s0, caps) :: !outRef; go stk))
        in
          go [(initPc, initStart, initCaps)]
        end

      val clistRef = ref []
      val g0 = nextGen (seen, gen)
      val _ = addThread (0, ~1, emptyCaps, startIdx, g0, clistRef)

      fun loop (pos, clist) =
        if pos >= n then !bestMatch
        else if null clist andalso Option.isSome (!bestMatch) then !bestMatch
        else if null clist andalso anchored then !bestMatch
        else
          let
            val cp = Vector.sub (cps, pos)
            val g = nextGen (seen, gen)
            val nlistRef = ref []
            fun stepThreads [] = false
              | stepThreads ((pc, s0, caps) :: rest) =
                  let
                    val ok =
                      case Vector.sub (insts, pc) of
                        IChar c => cp = c
                      | ICharCI fc => RegexClass.foldCodePoint cp = fc
                      | IClass cls => RegexClass.matches (cls, cp)
                      | _ => false
                  in
                    if ok then
                      if addThread (pc + 1, s0, caps, pos + 1, g, nlistRef) then true
                      else stepThreads rest
                    else stepThreads rest
                  end
            val matchedNow = stepThreads clist
            val _ =
              if (not anchored) andalso (not matchedNow) andalso (not (Option.isSome (!bestMatch))) then
                addThread (0, ~1, emptyCaps, pos + 1, g, nlistRef)
              else false
          in
            loop (pos + 1, List.rev (!nlistRef))
          end
    in
      case loop (startIdx, List.rev (!clistRef)) of
        NONE => NONE
      | SOME (s0, e0, caps) => SOME (capsToMatch (numGroups, offs, s0, e0, caps))
    end

  fun pikeFindFirstAt (prog : program, cps : int vector, offs : int vector, startIdx : int) : raw_match option =
    let
      val seen = Array.array (Vector.length (#insts prog), ~1)
      val gen = ref 0
    in
      pikeFindFirstWithState (prog, cps, offs, startIdx, seen, gen)
    end

  (* ---- Engine 3: Step-bounded memoized iterative backtracking VM ---- *)

  datatype bt_frame =
      BtUndoSlot of int * int
    | BtRestoreSlots of int vector
    | BtBranch of {
        splitPc : int,
        p2 : int,
        pos : int,
        eps : (int * int) list,
        epsDepth : int,
        rk : int vector
      }
    | BtMemoClose of {
        splitPc : int,
        pos : int,
        rk : int vector,
        myDepth : int,
        firstMinCycle : int
      }

  datatype bt_res =
      BtMatched of int * int vector
    | BtFailed of int

  fun vmFindFirstWithState (prog : program, cps : int vector, offs : int vector,
                            startIdx : int, slots : int array,
                            memoRef : unit MemoTable.table option ref,
                            stepsRef : int ref, maxStepsLimit : int) : raw_match option =
    let
      val insts = #insts prog
      val numGroups = #numGroups prog
      val hasGroups = numGroups > 0
      val numSlots = #numSlots prog
      val anchored = #anchored prog
      val unmatchedEmpty = #unmatchedBackrefEmpty prog
      val refGroups = #refGroups prog
      val numRefGroups = Vector.length refGroups
      val n = Vector.length cps
      val memoCap = 65536
      val emptySlotsVec : int vector = Vector.fromList []

      fun captureRefKey () : int vector =
        if numRefGroups = 0 then emptySlotsVec
        else
          Vector.tabulate (2 * numRefGroups, fn idx =>
            let
              val g = Vector.sub (refGroups, idx div 2)
              val slotIdx = 2 * g + (idx mod 2)
            in Array.sub (slots, slotIdx) end)

      fun memoHasFailed key : bool =
        case !memoRef of
          NONE => false
        | SOME tbl => MemoTable.member (tbl, key)

      fun memoRecordFailed key : unit =
        let
          val tbl =
            case !memoRef of
              SOME t => t
            | NONE =>
                let val t = MemoTable.new 64
                in memoRef := SOME t; t end
        in
          if MemoTable.size tbl >= memoCap then ()
          else MemoTable.insert (tbl, key, ())
        end

      fun snapshotSlots () : int vector =
        Vector.tabulate (numSlots, fn i => Array.sub (slots, i))

      fun restoreSlots (saved : int vector) : unit =
        let
          fun go i =
            if i >= numSlots then ()
            else (Array.update (slots, i, Vector.sub (saved, i)); go (i + 1))
        in go 0 end

      fun findEpsDepth (target : int, eps : (int * int) list) : int option =
        case eps of
          [] => NONE
        | (p, d) :: rest =>
            if p = target then SOME d else findEpsDepth (target, rest)

      fun matchBackref (g : int, ci : bool, pos : int) : int option =
        let
          val gs = Array.sub (slots, 2 * g)
          val ge = Array.sub (slots, 2 * g + 1)
        in
          if gs < 0 orelse ge < 0 then
            if unmatchedEmpty then SOME pos else NONE
          else
            let val len = ge - gs
            in
              if len = 0 then SOME pos
              else if pos + len > n then NONE
              else
                let
                  fun cmp k =
                    if k >= len then SOME (pos + len)
                    else
                      let
                        val c1 = Vector.sub (cps, gs + k)
                        val c2 = Vector.sub (cps, pos + k)
                        val eq = if ci then RegexClass.sameFolded (c1, c2) else c1 = c2
                      in
                        if eq then cmp (k + 1) else NONE
                      end
                in cmp 0 end
            end
        end

      fun runLoop (startPc : int, startPos : int, subMode : bool) : bt_res =
        let
          fun step (pc : int, pos : int, eps : (int * int) list, epsDepth : int,
                    stk : bt_frame list) : bt_res =
            let
              val st = !stepsRef + 1
              val () = stepsRef := st
              val () = if st > maxStepsLimit then raise StepLimitExceeded else ()
            in
              case Vector.sub (insts, pc) of
                IChar c =>
                  if pos < n andalso Vector.sub (cps, pos) = c then
                    step (pc + 1, pos + 1, [], 0, stk)
                  else backtrack (stk, noCycle)
              | ICharCI fc =>
                  if pos < n andalso RegexClass.foldCodePoint (Vector.sub (cps, pos)) = fc then
                    step (pc + 1, pos + 1, [], 0, stk)
                  else backtrack (stk, noCycle)
              | IClass cls =>
                  if pos < n andalso RegexClass.matches (cls, Vector.sub (cps, pos)) then
                    step (pc + 1, pos + 1, [], 0, stk)
                  else backtrack (stk, noCycle)
              | IAnchorStart ml =>
                  if checkAnchorStart (ml, cps, n, pos) then
                    step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IAnchorEnd ml =>
                  if checkAnchorEnd (ml, cps, n, pos) then
                    step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IInputStart =>
                  if pos = 0 then step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IInputEnd =>
                  if pos = n then step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IInputEndOptNL =>
                  if checkInputEndOptNL (cps, n, pos) then
                    step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IWordBoundary positive =>
                  if checkWordBoundary (positive, cps, n, pos) then
                    step (pc + 1, pos, eps, epsDepth, stk)
                  else backtrack (stk, noCycle)
              | IJmp target =>
                  if target > pc then
                    step (target, pos, eps, epsDepth, stk)
                  else
                    (case findEpsDepth (pc, eps) of
                       SOME d => backtrack (stk, d)
                     | NONE => step (target, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk))
              | ISplit (p1, p2) =>
                  (case findEpsDepth (pc, eps) of
                     SOME d => backtrack (stk, d)
                   | NONE =>
                       let val rk = captureRefKey ()
                       in
                         if memoHasFailed (pc, pos, rk) then
                           backtrack (stk, noCycle)
                         else
                           let
                             val frame = BtBranch {
                               splitPc = pc, p2 = p2, pos = pos,
                               eps = eps, epsDepth = epsDepth, rk = rk
                             }
                           in
                             step (p1, pos, (pc, epsDepth) :: eps, epsDepth + 1, frame :: stk)
                           end
                       end)
              | ISave k =>
                  let
                    val old = Array.sub (slots, k)
                    val () = Array.update (slots, k, pos)
                  in
                    step (pc + 1, pos, eps, epsDepth, BtUndoSlot (k, old) :: stk)
                  end
              | IBackref (g, ci) =>
                  (case matchBackref (g, ci, pos) of
                     NONE => backtrack (stk, noCycle)
                   | SOME pos' =>
                       if pos' > pos then step (pc + 1, pos', [], 0, stk)
                       else step (pc + 1, pos', eps, epsDepth, stk))
              | IAtomic (bodyPc, afterPc) =>
                  (case findEpsDepth (pc, eps) of
                     SOME d => backtrack (stk, d)
                   | NONE =>
                       let val savedOpt = if hasGroups then SOME (snapshotSlots ()) else NONE
                       in
                         case runLoop (bodyPc, pos, true) of
                           BtFailed _ =>
                             (case savedOpt of SOME s => restoreSlots s | NONE => ();
                              backtrack (stk, noCycle))
                         | BtMatched (pos', _) =>
                             let
                               val stk' =
                                 case savedOpt of
                                   SOME s => BtRestoreSlots s :: stk
                                 | NONE => stk
                             in
                               if pos' > pos then step (afterPc, pos', [], 0, stk')
                               else step (afterPc, pos', (pc, epsDepth) :: eps, epsDepth + 1, stk')
                             end
                       end)
              | ILookahead (positive, bodyPc, afterPc) =>
                  (case findEpsDepth (pc, eps) of
                     SOME d => backtrack (stk, d)
                   | NONE =>
                       let val savedOpt = if hasGroups then SOME (snapshotSlots ()) else NONE
                       in
                         case runLoop (bodyPc, pos, true) of
                           BtFailed _ =>
                             (case savedOpt of SOME s => restoreSlots s | NONE => ();
                              if positive then backtrack (stk, noCycle)
                              else step (afterPc, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk))
                         | BtMatched _ =>
                             if positive then
                               let
                                 val stk' =
                                   case savedOpt of
                                     SOME s => BtRestoreSlots s :: stk
                                   | NONE => stk
                               in
                                 step (afterPc, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk')
                               end
                             else
                               (case savedOpt of SOME s => restoreSlots s | NONE => ();
                                backtrack (stk, noCycle))
                       end)
              | ILookbehind (positive, width, bodyPc, afterPc) =>
                  (case findEpsDepth (pc, eps) of
                     SOME d => backtrack (stk, d)
                   | NONE =>
                       if pos < width then
                         if positive then backtrack (stk, noCycle)
                         else step (afterPc, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk)
                       else
                         let val savedOpt = if hasGroups then SOME (snapshotSlots ()) else NONE
                         in
                           case runLoop (bodyPc, pos - width, true) of
                             BtFailed _ =>
                               (case savedOpt of SOME s => restoreSlots s | NONE => ();
                                if positive then backtrack (stk, noCycle)
                                else step (afterPc, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk))
                           | BtMatched _ =>
                               if positive then
                                 let
                                   val stk' =
                                     case savedOpt of
                                       SOME s => BtRestoreSlots s :: stk
                                     | NONE => stk
                                 in
                                   step (afterPc, pos, (pc, epsDepth) :: eps, epsDepth + 1, stk')
                                 end
                               else
                                 (case savedOpt of SOME s => restoreSlots s | NONE => ();
                                  backtrack (stk, noCycle))
                         end)
              | IMatch =>
                  if subMode then backtrack (stk, noCycle)
                  else BtMatched (pos, snapshotSlots ())
              | ISubMatch =>
                  if subMode then BtMatched (pos, emptySlotsVec)
                  else backtrack (stk, noCycle)
            end

          and backtrack ([], curMinD) = BtFailed curMinD
            | backtrack (BtUndoSlot (k, old) :: rest, curMinD) =
                (Array.update (slots, k, old);
                 backtrack (rest, curMinD))
            | backtrack (BtRestoreSlots saved :: rest, curMinD) =
                (restoreSlots saved;
                 backtrack (rest, curMinD))
            | backtrack (BtBranch {splitPc, p2, pos, eps, epsDepth, rk} :: rest, curMinD) =
                let
                  val closeFrame = BtMemoClose {
                    splitPc = splitPc, pos = pos, rk = rk,
                    myDepth = epsDepth, firstMinCycle = curMinD
                  }
                in
                  step (p2, pos, (splitPc, epsDepth) :: eps, epsDepth + 1, closeFrame :: rest)
                end
            | backtrack (BtMemoClose {splitPc, pos, rk, myDepth, firstMinCycle} :: rest, curMinD) =
                let
                  val combined = Int.min (firstMinCycle, curMinD)
                  val () =
                    if combined >= myDepth then
                      memoRecordFailed (splitPc, pos, rk)
                    else ()
                  val propD = if combined >= myDepth then noCycle else combined
                in
                  backtrack (rest, propD)
                end
        in
          step (startPc, startPos, [], 0, [])
        end

      fun resetSlots () =
        let
          fun go i =
            if i >= numSlots then ()
            else (Array.update (slots, i, ~1); go (i + 1))
        in go 0 end

      val maxStart = if anchored then startIdx else n

      fun tryFrom sIdx =
        if sIdx > maxStart then NONE
        else
          (resetSlots ();
           case runLoop (0, sIdx, false) of
             BtMatched (_, res) => SOME (slotsToMatch (numGroups, offs, res))
           | BtFailed _ => tryFrom (sIdx + 1))
    in
      if anchored andalso startIdx > 0 then NONE
      else tryFrom startIdx
    end

  fun vmFindFirstAt (prog : program, cps : int vector, offs : int vector, startIdx : int) : raw_match option =
    let
      val slots = Array.array (#numSlots prog, ~1)
      val memoRef = ref NONE
      val stepsRef = ref 0
    in
      vmFindFirstWithState (prog, cps, offs, startIdx, slots, memoRef, stepsRef, #maxSteps prog)
    end

  (* ---- Public dispatchers ---- *)

  fun isMatch (prog : program, input : string) : bool =
    if #usesBacktrackVm prog then
      let val (cps, offs) = decodeInput input
      in Option.isSome (vmFindFirstAt (prog, cps, offs, 0)) end
    else
      thompsonIsMatch (prog, decodeCodePoints input)

  fun isMatchEmpty (prog : program, maxStepsOverride : int) : bool =
    let
      val emptyCps = Vector.fromList []
    in
      if #usesBacktrackVm prog then
        let
          val emptyOffs = Vector.fromList [0]
          val slots = Array.array (#numSlots prog, ~1)
          val memoRef = ref NONE
          val stepsRef = ref 0
        in
          Option.isSome
            (vmFindFirstWithState (prog, emptyCps, emptyOffs, 0, slots, memoRef, stepsRef, maxStepsOverride))
        end
      else
        thompsonIsMatch (prog, emptyCps)
    end

  fun findFirstAt (prog : program, cps : int vector, offs : int vector, startIdx : int) : raw_match option =
    if #usesBacktrackVm prog then
      vmFindFirstAt (prog, cps, offs, startIdx)
    else
      pikeFindFirstAt (prog, cps, offs, startIdx)

  fun findFirst (prog : program, input : string) : raw_match option =
    let val (cps, offs) = decodeInput input
    in findFirstAt (prog, cps, offs, 0) end

  fun findAll (prog : program, input : string) : raw_match list =
    let
      val (cps, offs) = decodeInput input
      val n = Vector.length cps
      val anchored = #anchored prog
      val useVm = #usesBacktrackVm prog
      val slots = if useVm then Array.array (#numSlots prog, ~1) else Array.array (0, ~1)
      val memoRef = ref NONE
      val stepsRef = ref 0
      val maxSteps = #maxSteps prog
      val seen = if useVm then Array.array (0, ~1) else Array.array (Vector.length (#insts prog), ~1)
      val gen = ref 0
      fun findNext sIdx =
        if useVm then
          vmFindFirstWithState (prog, cps, offs, sIdx, slots, memoRef, stepsRef, maxSteps)
        else
          pikeFindFirstWithState (prog, cps, offs, sIdx, seen, gen)
      fun loop (startIdx, acc) =
        if startIdx > n then List.rev acc
        else
          case findNext startIdx of
            NONE => List.rev acc
          | SOME m =>
              let val acc' = m :: acc
              in
                if anchored then List.rev acc'
                else if #endCp m > #startCp m then loop (#endCp m, acc')
                else if #endCp m >= n then List.rev acc'
                else loop (#endCp m + 1, acc')
              end
    in
      loop (0, [])
    end
end
