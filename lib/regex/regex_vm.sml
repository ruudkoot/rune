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

  fun numGroups (p : program) : int = #numGroups p

  fun decodeInput (s : string) : int vector * int vector =
    let
      val len = size s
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

      fun emit (ins : inst) : int =
        let
          val pc = DynArray.length buf
        in
          if pc >= maxCompiledInsts then
            raise RegexAst.SyntaxError {
              code = errCode,
              offset = 0,
              message = "compiled regular expression exceeds size limit"
            }
          else
            (DynArray.push (buf, ins);
             pc)
        end

      fun patch (pc : int, ins : inst) : unit =
        DynArray.update (buf, pc, ins)

      fun addRefGroup g =
        if List.exists (fn x => x = g) (!refGroupList) then ()
        else refGroupList := g :: !refGroupList

      fun compileExpr (e : RegexAst.expr) : unit =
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
        | RegexAst.Alt (first :: rest) =>
            let
              val splitPc = emit (ISplit (0, 0))
              val l1 = DynArray.length buf
              val () = compileExpr first
              val jmpPc = emit (IJmp 0)
              val l2 = DynArray.length buf
              val () = compileExpr (RegexAst.Alt rest)
              val lEnd = DynArray.length buf
            in
              patch (splitPc, ISplit (l1, l2));
              patch (jmpPc, IJmp lEnd)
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
            end

      and compileRepeat (body, min, maxOpt, greedy) =
        case (min, maxOpt) of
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
                | emitReq r = (compileExpr body; emitReq (r - 1))
            in
              emitReq k;
              compileRepeat (body, 0, NONE, greedy)
            end
        | (k, SOME m) =>
            let
              fun emitReq 0 = ()
                | emitReq r = (compileExpr body; emitReq (r - 1))
              val () = emitReq k
              val optCount = m - k
              fun emitOpt (0, splits) = splits
                | emitOpt (r, splits) =
                    let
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
            end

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

  (* ---- Engine 1: Linear-time Thompson NFA (boolean isMatch) ---- *)

  fun thompsonIsMatch (prog : program, cps : int vector) : bool =
    let
      val insts = #insts prog
      val numInsts = Vector.length insts
      val anchored = #anchored prog
      val n = Vector.length cps
      val seen = Array.array (numInsts, ~1)
      val gen = ref 0

      fun addPc (pc : int, pos : int, g : int, outRef : int list ref) : bool =
        if Array.sub (seen, pc) = g then false
        else
          (Array.update (seen, pc, g);
           case Vector.sub (insts, pc) of
             IJmp target => addPc (target, pos, g, outRef)
           | ISplit (p1, p2) =>
               addPc (p1, pos, g, outRef) orelse addPc (p2, pos, g, outRef)
           | ISave _ => addPc (pc + 1, pos, g, outRef)
           | IAnchorStart ml =>
               if checkAnchorStart (ml, cps, n, pos) then addPc (pc + 1, pos, g, outRef)
               else false
           | IAnchorEnd ml =>
               if checkAnchorEnd (ml, cps, n, pos) then addPc (pc + 1, pos, g, outRef)
               else false
           | IInputStart =>
               if pos = 0 then addPc (pc + 1, pos, g, outRef) else false
           | IInputEnd =>
               if pos = n then addPc (pc + 1, pos, g, outRef) else false
           | IInputEndOptNL =>
               if checkInputEndOptNL (cps, n, pos) then addPc (pc + 1, pos, g, outRef) else false
           | IWordBoundary positive =>
               if checkWordBoundary (positive, cps, n, pos) then addPc (pc + 1, pos, g, outRef)
               else false
           | IMatch => true
           | _ => (outRef := pc :: !outRef; false))

      val clistRef = ref []
      val g0 = !gen
      val () = gen := g0 + 1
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
                val g = !gen
                val () = gen := g + 1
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

  fun pikeFindFirstAt (prog : program, cps : int vector, offs : int vector, startIdx : int) : raw_match option =
    let
      val insts = #insts prog
      val numInsts = Vector.length insts
      val numSlots = #numSlots prog
      val anchored = #anchored prog
      val n = Vector.length cps
      val seen = Array.array (numInsts, ~1)
      val gen = ref 0
      val bestMatch : int vector option ref = ref NONE
      val emptySlots = Vector.tabulate (numSlots, fn _ => ~1)

      fun setSlot (slots : int vector, k : int, v : int) : int vector =
        Vector.tabulate (numSlots, fn i => if i = k then v else Vector.sub (slots, i))

      (* Priority-ordered epsilon closure; returns true iff IMatch was hit so caller
         immediately stops exploring any lower-priority branches or threads. *)
      fun addThread (pc : int, slots : int vector, pos : int, g : int,
                     outRef : (int * int vector) list ref) : bool =
        if Array.sub (seen, pc) = g then false
        else
          (Array.update (seen, pc, g);
           case Vector.sub (insts, pc) of
             IJmp target => addThread (target, slots, pos, g, outRef)
           | ISplit (p1, p2) =>
               if addThread (p1, slots, pos, g, outRef) then true
               else addThread (p2, slots, pos, g, outRef)
           | ISave k =>
               addThread (pc + 1, setSlot (slots, k, pos), pos, g, outRef)
           | IAnchorStart ml =>
               if checkAnchorStart (ml, cps, n, pos) then
                 addThread (pc + 1, slots, pos, g, outRef)
               else false
           | IAnchorEnd ml =>
               if checkAnchorEnd (ml, cps, n, pos) then
                 addThread (pc + 1, slots, pos, g, outRef)
               else false
           | IInputStart =>
               if pos = 0 then addThread (pc + 1, slots, pos, g, outRef) else false
           | IInputEnd =>
               if pos = n then addThread (pc + 1, slots, pos, g, outRef) else false
           | IInputEndOptNL =>
               if checkInputEndOptNL (cps, n, pos) then
                 addThread (pc + 1, slots, pos, g, outRef)
               else false
           | IWordBoundary positive =>
               if checkWordBoundary (positive, cps, n, pos) then
                 addThread (pc + 1, slots, pos, g, outRef)
               else false
           | IMatch =>
               (bestMatch := SOME slots; true)
           | _ =>
               (outRef := (pc, slots) :: !outRef; false))

      val clistRef = ref []
      val g0 = !gen
      val () = gen := g0 + 1
      val _ = addThread (0, emptySlots, startIdx, g0, clistRef)

      fun loop (pos, clist) =
        if pos >= n then !bestMatch
        else if null clist andalso Option.isSome (!bestMatch) then !bestMatch
        else if null clist andalso anchored then !bestMatch
        else
          let
            val cp = Vector.sub (cps, pos)
            val g = !gen
            val () = gen := g + 1
            val nlistRef = ref []
            fun stepThreads [] = false
              | stepThreads ((pc, slots) :: rest) =
                  let
                    val ok =
                      case Vector.sub (insts, pc) of
                        IChar c => cp = c
                      | ICharCI fc => RegexClass.foldCodePoint cp = fc
                      | IClass cls => RegexClass.matches (cls, cp)
                      | _ => false
                  in
                    if ok then
                      if addThread (pc + 1, slots, pos + 1, g, nlistRef) then true
                      else stepThreads rest
                    else stepThreads rest
                  end
            val matchedNow = stepThreads clist
            val _ =
              if (not anchored) andalso (not matchedNow) andalso (not (Option.isSome (!bestMatch))) then
                addThread (0, emptySlots, pos + 1, g, nlistRef)
              else false
          in
            loop (pos + 1, List.rev (!nlistRef))
          end
    in
      case loop (startIdx, List.rev (!clistRef)) of
        NONE => NONE
      | SOME slots => SOME (slotsToMatch (#numGroups prog, offs, slots))
    end

  (* ---- Engine 3: Step-bounded memoized backtracking VM ---- *)

  fun vmFindFirstWithState (prog : program, cps : int vector, offs : int vector,
                            startIdx : int, slots : int array,
                            memoRef : unit MemoTable.table option ref) : raw_match option =
    let
      val insts = #insts prog
      val numSlots = #numSlots prog
      val anchored = #anchored prog
      val unmatchedEmpty = #unmatchedBackrefEmpty prog
      val maxSteps = #maxSteps prog
      val refGroups = #refGroups prog
      val numRefGroups = Vector.length refGroups
      val n = Vector.length cps
      val steps = ref 0
      val memoCap = 65536
      val emptySlotsVec = Vector.fromList []

      fun captureRefKey () : int vector =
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

      fun memInt (x : int, xs : int list) : bool =
        List.exists (fn y => y = x) xs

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

      fun run (pc : int, pos : int, epsVisited : int list, subMode : bool) : (int * int vector) option =
        let
          val st = !steps + 1
          val () = steps := st
          val () = if st > maxSteps then raise StepLimitExceeded else ()
        in
          case Vector.sub (insts, pc) of
            IChar c =>
              if pos < n andalso Vector.sub (cps, pos) = c then run (pc + 1, pos + 1, [], subMode)
              else NONE
          | ICharCI fc =>
              if pos < n andalso RegexClass.foldCodePoint (Vector.sub (cps, pos)) = fc then
                run (pc + 1, pos + 1, [], subMode)
              else NONE
          | IClass cls =>
              if pos < n andalso RegexClass.matches (cls, Vector.sub (cps, pos)) then
                run (pc + 1, pos + 1, [], subMode)
              else NONE
          | IAnchorStart ml =>
              if checkAnchorStart (ml, cps, n, pos) then run (pc + 1, pos, epsVisited, subMode)
              else NONE
          | IAnchorEnd ml =>
              if checkAnchorEnd (ml, cps, n, pos) then run (pc + 1, pos, epsVisited, subMode)
              else NONE
          | IInputStart =>
              if pos = 0 then run (pc + 1, pos, epsVisited, subMode) else NONE
          | IInputEnd =>
              if pos = n then run (pc + 1, pos, epsVisited, subMode) else NONE
          | IInputEndOptNL =>
              if checkInputEndOptNL (cps, n, pos) then run (pc + 1, pos, epsVisited, subMode)
              else NONE
          | IWordBoundary positive =>
              if checkWordBoundary (positive, cps, n, pos) then run (pc + 1, pos, epsVisited, subMode)
              else NONE
          | IJmp target =>
              if memInt (pc, epsVisited) then NONE
              else run (target, pos, pc :: epsVisited, subMode)
          | ISplit (p1, p2) =>
              if memInt (pc, epsVisited) then NONE
              else if null epsVisited then
                let val rk = captureRefKey ()
                in
                  if memoHasFailed (pc, pos, rk) then NONE
                  else
                    case run (p1, pos, [pc], subMode) of
                      SOME res => SOME res
                    | NONE =>
                        (case run (p2, pos, [pc], subMode) of
                           SOME res => SOME res
                         | NONE => (memoRecordFailed (pc, pos, rk); NONE))
                end
              else
                let val eps' = pc :: epsVisited
                in
                  case run (p1, pos, eps', subMode) of
                    SOME res => SOME res
                  | NONE => run (p2, pos, eps', subMode)
                end
          | ISave k =>
              let
                val old = Array.sub (slots, k)
                val () = Array.update (slots, k, pos)
              in
                case run (pc + 1, pos, epsVisited, subMode) of
                  SOME res => SOME res
                | NONE => (Array.update (slots, k, old); NONE)
              end
          | IBackref (g, ci) =>
              (case matchBackref (g, ci, pos) of
                 NONE => NONE
               | SOME pos' =>
                   run (pc + 1, pos', if pos' > pos then [] else epsVisited, subMode))
          | IAtomic (bodyPc, afterPc) =>
              if memInt (pc, epsVisited) then NONE
              else
                let val saved = snapshotSlots ()
                in
                  case run (bodyPc, pos, [], true) of
                    NONE => (restoreSlots saved; NONE)
                  | SOME (pos', _) =>
                      let
                        val nextEps = if pos' > pos then [] else pc :: epsVisited
                      in
                        case run (afterPc, pos', nextEps, subMode) of
                          SOME res => SOME res
                        | NONE => (restoreSlots saved; NONE)
                      end
                end
          | ILookahead (positive, bodyPc, afterPc) =>
              if memInt (pc, epsVisited) then NONE
              else
                let val saved = snapshotSlots ()
                in
                  case run (bodyPc, pos, [], true) of
                    NONE =>
                      (restoreSlots saved;
                       if positive then NONE
                       else run (afterPc, pos, pc :: epsVisited, subMode))
                  | SOME _ =>
                      if positive then
                        case run (afterPc, pos, pc :: epsVisited, subMode) of
                          SOME res => SOME res
                        | NONE => (restoreSlots saved; NONE)
                      else
                        (restoreSlots saved; NONE)
                end
          | ILookbehind (positive, width, bodyPc, afterPc) =>
              if memInt (pc, epsVisited) then NONE
              else if pos < width then
                if positive then NONE
                else run (afterPc, pos, pc :: epsVisited, subMode)
              else
                let val saved = snapshotSlots ()
                in
                  case run (bodyPc, pos - width, [], true) of
                    NONE =>
                      (restoreSlots saved;
                       if positive then NONE
                       else run (afterPc, pos, pc :: epsVisited, subMode))
                  | SOME _ =>
                      if positive then
                        case run (afterPc, pos, pc :: epsVisited, subMode) of
                          SOME res => SOME res
                        | NONE => (restoreSlots saved; NONE)
                      else
                        (restoreSlots saved; NONE)
                end
          | IMatch =>
              if subMode then NONE
              else SOME (pos, snapshotSlots ())
          | ISubMatch =>
              if subMode then SOME (pos, emptySlotsVec)
              else NONE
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
           case run (0, sIdx, [], false) of
             SOME (_, res) => SOME (slotsToMatch (#numGroups prog, offs, res))
           | NONE => tryFrom (sIdx + 1))
    in
      if anchored andalso startIdx > 0 then NONE
      else tryFrom startIdx
    end

  fun vmFindFirstAt (prog : program, cps : int vector, offs : int vector, startIdx : int) : raw_match option =
    let
      val slots = Array.array (#numSlots prog, ~1)
      val memoRef = ref NONE
    in
      vmFindFirstWithState (prog, cps, offs, startIdx, slots, memoRef)
    end

  (* ---- Public dispatchers ---- *)

  fun isMatch (prog : program, input : string) : bool =
    let val (cps, offs) = decodeInput input
    in
      if #usesBacktrackVm prog then
        Option.isSome (vmFindFirstAt (prog, cps, offs, 0))
      else
        thompsonIsMatch (prog, cps)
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
      fun findNext sIdx =
        if useVm then vmFindFirstWithState (prog, cps, offs, sIdx, slots, memoRef)
        else pikeFindFirstAt (prog, cps, offs, sIdx)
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
