(* Einstein summation notation parser, typed contraction combinators,
   `Naive`/`Greedy`/`Optimal` contraction path planner lowering binary
   contractions to `Blas.gemm`, plus `tensordot`/`kron`/`outer`/`inner`.

   Implements: EINSUM *)
structure Einsum :> EINSUM =
struct
  datatype strategy = Naive | Greedy | Optimal

  datatype term =
      Label of int
    | Ellipsis

  type spec = {
    inputs : term list list,
    output : term list option,
    hasEllipsis : bool
  }

  type step = {
    left : int,
    right : int,
    resultShape : int list,
    flops : IntInf.int
  }

  type plan = {
    steps : step list,
    totalFlops : IntInf.int,
    peakElements : IntInf.int
  }

  (* ---- Small Helpers ---- *)

  fun memInt (x : int, xs : int list) : bool =
    List.exists (fn y => y = x) xs

  fun uniqueInts (xs : int list) : int list =
    let
      fun go ([], acc) = List.rev acc
        | go (y :: ys, acc) =
            if memInt (y, acc) then go (ys, acc) else go (ys, y :: acc)
    in
      go (xs, [])
    end

  fun sortInts (xs : int list) : int list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if x <= y then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ys =
            let
              val mid = List.length ys div 2
            in
              merge (msort (List.take (ys, mid)), msort (List.drop (ys, mid)))
            end
    in
      msort xs
    end

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun prodInf (dims : int list) : IntInf.int =
    List.foldl (fn (d, acc) =>
      if d < 0 then
        TensorError.fail (TensorError.InvalidShape,
          "einsum: negative dimension " ^ Int.toString d)
      else IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) dims

  fun shapeWithinLimits (shp : int list) : bool =
    let
      val lim = TensorError.defaultLimits
      val rk = List.length shp
    in
      if rk > #maxRank lim then false
      else
        let val sz = prodInf shp
        in IntInf.<= (sz, #maxElements lim) andalso IntInf.<= (sz, maxIntInf) end
    end

  fun checkLimitsShape (opName : string, shp : int list) : unit =
    let
      val lim = TensorError.defaultLimits
      val rk = List.length shp
      val () =
        if rk > #maxRank lim then
          TensorError.fail (TensorError.LimitExceeded,
            opName ^ ": rank " ^ Int.toString rk ^ " exceeds maxRank " ^ Int.toString (#maxRank lim))
        else ()
      val sz = prodInf shp
      val () =
        if IntInf.> (sz, #maxElements lim) orelse IntInf.> (sz, maxIntInf) then
          TensorError.fail (TensorError.LimitExceeded,
            opName ^ ": element count " ^ IntInf.toString sz ^ " exceeds maxElements")
        else ()
    in
      ()
    end

  fun checkLimitsShapeForDtype (opName : string, dt : 'a TensorDtype.dtype, shp : int list) : unit =
    let
      val () = checkLimitsShape (opName, shp)
      val lim = TensorError.defaultLimits
      val sz = prodInf shp
    in
      case TensorDtype.itemSize (TensorDtype.id dt) of
        NONE => ()
      | SOME itemBytes =>
          let val bytes = IntInf.* (sz, IntInf.fromInt itemBytes)
          in
            if IntInf.> (bytes, #maxBytes lim) orelse IntInf.> (bytes, maxIntInf) then
              TensorError.fail (TensorError.LimitExceeded,
                opName ^ ": byte size " ^ IntInf.toString bytes ^ " exceeds maxBytes")
            else ()
          end
    end

  fun checkSameDtypeList (opName : string, ts : 'a Tensor.t list) : unit =
    case ts of
      [] => ()
    | t0 :: rest =>
        let
          val id0 = Tensor.dtypeId t0
        in
          List.app (fn t =>
            if Tensor.dtypeId t = id0 then ()
            else TensorError.fail (TensorError.DtypeMismatch,
                   opName ^ ": dtype mismatch (" ^ TensorDtype.idName id0 ^ " vs "
                   ^ TensorDtype.idName (Tensor.dtypeId t) ^ ")")) rest
        end

  (* ---- Subscript Parser ---- *)

  fun charToLabelId (c : char) : int option =
    let
      val k = Char.ord c
    in
      if (k >= Char.ord #"A" andalso k <= Char.ord #"Z") orelse
         (k >= Char.ord #"a" andalso k <= Char.ord #"z") then
        SOME k
      else
        NONE
    end

  fun parseOperandTerms (s : string) : term list * bool =
    let
      val n = String.size s
      fun loop (i, seenEll, acc) =
        if i >= n then (List.rev acc, seenEll)
        else
          let
            val c = String.sub (s, i)
          in
            if Char.isSpace c then loop (i + 1, seenEll, acc)
            else if c = #"." then
              if i + 2 < n andalso String.sub (s, i + 1) = #"." andalso String.sub (s, i + 2) = #"." then
                if seenEll then
                  TensorError.fail (TensorError.InvalidEinsum,
                    "parse: multiple ellipses in a single operand")
                else
                  loop (i + 3, true, Ellipsis :: acc)
              else
                TensorError.fail (TensorError.InvalidEinsum,
                  "parse: invalid '.' in subscript (expected '...')")
            else
              case charToLabelId c of
                SOME lid => loop (i + 1, seenEll, Label lid :: acc)
              | NONE =>
                  TensorError.fail (TensorError.InvalidEinsum,
                    "parse: invalid subscript character '" ^ String.str c ^ "'")
          end
    in
      loop (0, false, [])
    end

  fun splitOnArrow (s : string) : string * string option =
    let
      val n = String.size s
      fun findArrow (i, found) =
        if i >= n - 1 then found
        else if String.sub (s, i) = #"-" andalso String.sub (s, i + 1) = #">" then
          case found of
            NONE => findArrow (i + 2, SOME i)
          | SOME _ =>
              TensorError.fail (TensorError.InvalidEinsum,
                "parse: multiple '->' in einsum subscript")
        else
          findArrow (i + 1, found)
    in
      case findArrow (0, NONE) of
        NONE => (s, NONE)
      | SOME idx =>
          (String.substring (s, 0, idx),
           SOME (String.extract (s, idx + 2, NONE)))
    end

  fun splitCommas (s : string) : string list =
    let
      val n = String.size s
      fun go (start, i, acc) =
        if i >= n then List.rev (String.substring (s, start, i - start) :: acc)
        else if String.sub (s, i) = #"," then
          go (i + 1, i + 1, String.substring (s, start, i - start) :: acc)
        else
          go (start, i + 1, acc)
    in
      go (0, 0, [])
    end

  fun collectInputLabels (inTerms : term list list) : int list =
    List.concat (List.map (List.mapPartial (fn Label l => SOME l | Ellipsis => NONE)) inTerms)

  fun validateExplicitOutput (inLabels : int list, inHasEll : bool, outTerms : term list, outHasEll : bool) : unit =
    let
      val () =
        if outHasEll andalso not inHasEll then
          TensorError.fail (TensorError.InvalidEinsum,
            "parse: output contains '...' but no input operand has '...'")
        else ()
      fun checkDup ([], _) = ()
        | checkDup (Ellipsis :: rest, seen) = checkDup (rest, seen)
        | checkDup (Label l :: rest, seen) =
            if memInt (l, seen) then
              TensorError.fail (TensorError.InvalidEinsum,
                "parse: output subscript repeats label '" ^ String.str (Char.chr l) ^ "'")
            else if not (memInt (l, inLabels)) then
              TensorError.fail (TensorError.InvalidEinsum,
                "parse: output subscript label '" ^ String.str (Char.chr l) ^ "' does not appear in inputs")
            else
              checkDup (rest, l :: seen)
    in
      checkDup (outTerms, [])
    end

  fun parse (expr : string) : spec =
    let
      val (lhsStr, rhsOpt) = splitOnArrow expr
      val lhsParts = splitCommas lhsStr
      val parsedInputs = List.map parseOperandTerms lhsParts
      val inTerms = List.map #1 parsedInputs
      val inHasEll = List.exists #2 parsedInputs
      val inLabels = collectInputLabels inTerms
      val (outOpt, outHasEll) =
        case rhsOpt of
          NONE => (NONE, inHasEll)
        | SOME rhsStr =>
            let
              val (oTerms, oEll) = parseOperandTerms rhsStr
              val () = validateExplicitOutput (inLabels, inHasEll, oTerms, oEll)
            in
              (SOME oTerms, oEll)
            end
    in
      {inputs = inTerms, output = outOpt, hasEllipsis = inHasEll orelse outHasEll}
    end

  fun makeSpec {inputs : int list list, output : int list} : spec =
    let
      val () =
        if List.null inputs then
          TensorError.fail (TensorError.InvalidEinsum, "makeSpec: inputs list cannot be empty")
        else ()
      (* Map arbitrary user ints to >= 0 internal label IDs so negative IDs remain
         reserved for ellipsis expansion. *)
      val allUser = uniqueInts (List.concat inputs @ output)
      fun mapId x =
        let
          fun find (_, []) = 0
            | find (idx, y :: ys) = if x = y then idx else find (idx + 1, ys)
        in
          find (0, allUser)
        end
      val inTerms = List.map (List.map (fn l => Label (mapId l))) inputs
      val outMapped = List.map mapId output
      val inMapped = List.concat (List.map (List.map mapId) inputs)
      fun checkOut ([], _) = ()
        | checkOut (l :: rest, seen) =
            if memInt (l, seen) then
              TensorError.fail (TensorError.InvalidEinsum, "makeSpec: output contains duplicate label")
            else if not (memInt (l, inMapped)) then
              TensorError.fail (TensorError.InvalidEinsum, "makeSpec: output contains label absent from inputs")
            else
              checkOut (rest, l :: seen)
      val () = checkOut (outMapped, [])
    in
      {inputs = inTerms, output = SOME (List.map Label outMapped), hasEllipsis = false}
    end

  (* ---- Concrete Resolution Against Input Shapes ---- *)

  type resolved = {
    inputLabels : int list list,
    outputLabels : int list,
    extents : int -> int,
    inputBroadcastShapes : int list list
  }

  fun resolveSpec (sp : spec, shapes : int list list) : resolved =
    let
      val lim = TensorError.defaultLimits
      val k = List.length (#inputs sp)
      val () =
        if k > #maxEinsumOperands lim then
          TensorError.fail (TensorError.LimitExceeded,
            "einsum: operand count " ^ Int.toString k ^ " exceeds maxEinsumOperands "
            ^ Int.toString (#maxEinsumOperands lim))
        else ()
      val () =
        if List.length shapes <> k then
          TensorError.fail (TensorError.InvalidEinsum,
            "einsum: expected " ^ Int.toString k ^ " operands, got " ^ Int.toString (List.length shapes))
        else ()
      val () = List.app (fn shp => checkLimitsShape ("einsum", shp)) shapes

      (* Extract ellipsis slice of each input shape *)
      fun operandEllipsisShape (terms : term list, shp : int list) : int list =
        let
          val nNonEll = List.foldl (fn (Label _, c) => c + 1 | (Ellipsis, c) => c) 0 terms
          val rk = List.length shp
        in
          if List.exists (fn Ellipsis => true | _ => false) terms then
            if rk < nNonEll then
              TensorError.fail (TensorError.InvalidEinsum,
                "einsum: operand rank " ^ Int.toString rk ^ " too small for subscript")
            else
              let
                val ellLen = rk - nNonEll
                fun findEll ([], _) = []
                  | findEll (Ellipsis :: _, pos) = List.take (List.drop (shp, pos), ellLen)
                  | findEll (Label _ :: rest, pos) = findEll (rest, pos + 1)
              in
                findEll (terms, 0)
              end
          else if rk <> nNonEll then
            TensorError.fail (TensorError.InvalidEinsum,
              "einsum: operand rank " ^ Int.toString rk ^ " does not match subscript length " ^ Int.toString nNonEll)
          else
            []
        end

      val ellShapes = ListPair.map operandEllipsisShape (#inputs sp, shapes)
      val ellBcastShape =
        if #hasEllipsis sp then
          List.foldl (fn (s, acc) => Tensor.broadcastShapes (acc, s)) [] ellShapes
        else []
      val ellRank = List.length ellBcastShape
      val ellLabels = List.tabulate (ellRank, fn i => ~(i + 1))

      fun expandOperand (terms : term list, shp : int list) : int list * int list =
        let
          val nNonEll = List.foldl (fn (Label _, c) => c + 1 | (Ellipsis, c) => c) 0 terms
          val ellLen = List.length shp - nNonEll
          val padCount = ellRank - ellLen
          fun go ([], _) = ([], [])
            | go (Label l :: rest, s :: ss) =
                let val (ls, ds) = go (rest, ss)
                in (l :: ls, s :: ds) end
            | go (Ellipsis :: rest, ss) =
                let
                  val myEllDims = List.take (ss, ellLen)
                  val restShp = List.drop (ss, ellLen)
                  val (ls, ds) = go (rest, restShp)
                  val activeEllLabels = List.drop (ellLabels, padCount)
                in
                  (activeEllLabels @ ls, myEllDims @ ds)
                end
            | go _ = ([], [])
        in
          go (terms, shp)
        end

      val expandedPairs = ListPair.map expandOperand (#inputs sp, shapes)
      val inputLabels = List.map #1 expandedPairs

      (* Check label extents across all occurrences (allow 1 vs D broadcast,
         except repeated labels within the same operand must match). *)
      val allOccs : (int * int) list ref = ref []
      val () =
        List.app (fn (ls, ds) =>
          let
            fun checkSelf ([], []) = ()
              | checkSelf (l :: ls', d :: ds') =
                  let
                    val () =
                      ListPair.app (fn (l2, d2) =>
                        if l = l2 andalso d <> d2 then
                          TensorError.fail (TensorError.InvalidEinsum,
                            "einsum: repeated label in same operand has mismatched sizes "
                            ^ Int.toString d ^ " vs " ^ Int.toString d2)
                        else ()) (ls', ds')
                    val () = allOccs := (l, d) :: !allOccs
                  in
                    checkSelf (ls', ds')
                  end
              | checkSelf _ = ()
          in
            checkSelf (ls, ds)
          end) expandedPairs

      val extentMap : (int * int) list =
        let
          val raw = !allOccs
          fun insert ((l, d), []) = [(l, d)]
            | insert ((l, d), (k0, d0) :: rest) =
                if l = k0 then
                  if d = d0 then (k0, d0) :: rest
                  else if d0 = 1 then (k0, d) :: rest
                  else if d = 1 then (k0, d0) :: rest
                  else
                    TensorError.fail (TensorError.InvalidEinsum,
                      "einsum: operand dimension mismatch (" ^ Int.toString d0 ^ " vs " ^ Int.toString d ^ ")")
                else (k0, d0) :: insert ((l, d), rest)
        in
          List.foldl insert [] raw
        end

      fun getExtent (l : int) : int =
        case List.find (fn (k0, _) => k0 = l) extentMap of
          SOME (_, d) => d
        | NONE => 1

      (* Build concrete output label list *)
      val outputLabels =
        case #output sp of
          SOME outTerms =>
            let
              fun exp [] = []
                | exp (Label l :: rest) = l :: exp rest
                | exp (Ellipsis :: rest) = ellLabels @ exp rest
            in
              exp outTerms
            end
        | NONE =>
            let
              val flatNonEll =
                List.concat (List.map (List.filter (fn l => l >= 0)) inputLabels)
              fun countOcc l =
                List.foldl (fn (x, c) => if x = l then c + 1 else c) 0 flatNonEll
              val freeSorted =
                sortInts (List.filter (fn l => countOcc l = 1) (uniqueInts flatNonEll))
            in
              ellLabels @ freeSorted
            end

      val inputBroadcastShapes =
        List.map (List.map getExtent) inputLabels
    in
      {
        inputLabels = inputLabels,
        outputLabels = outputLabels,
        extents = getExtent,
        inputBroadcastShapes = inputBroadcastShapes
      }
    end

  (* ---- Path Planning (Naive, Greedy, Optimal DP) ---- *)

  fun neededByOthersOrOutput (label : int, usedByOtherInputs : int list, outLabels : int list) : bool =
    memInt (label, outLabels) orelse memInt (label, usedByOtherInputs)

  fun binaryResultLabels (la : int list, lb : int list, otherLabels : int list, outLabels : int list) : int list =
    let
      val unionAB = uniqueInts (la @ lb)
    in
      List.filter (fn l => neededByOthersOrOutput (l, otherLabels, outLabels)) unionAB
    end

  fun binaryStats (la : int list, lb : int list, lc : int list, extent : int -> int) : int list * IntInf.int =
    let
      val uA = uniqueInts la
      val uB = uniqueInts lb
      val batch = List.filter (fn l => memInt (l, uB) andalso memInt (l, lc)) uA
      val contract = List.filter (fn l => memInt (l, uB) andalso not (memInt (l, lc))) uA
      val freeA = List.filter (fn l => not (memInt (l, uB)) andalso memInt (l, lc)) uA
      val freeB = List.filter (fn l => not (memInt (l, uA)) andalso memInt (l, lc)) uB
      val bSz = prodInf (List.map extent batch)
      val mSz = prodInf (List.map extent freeA)
      val nSz = prodInf (List.map extent freeB)
      val kSz = prodInf (List.map extent contract)
      val outShp = List.map extent lc
      val flops =
        if IntInf.<= (bSz, IntInf.fromInt 0) orelse
           IntInf.<= (mSz, IntInf.fromInt 0) orelse
           IntInf.<= (nSz, IntInf.fromInt 0) orelse
           (not (List.null contract) andalso IntInf.<= (kSz, IntInf.fromInt 0)) then
          IntInf.fromInt 0
        else if List.null contract then
          IntInf.* (bSz, IntInf.* (mSz, nSz))
        else
          IntInf.* (IntInf.fromInt 2, IntInf.* (bSz, IntInf.* (mSz, IntInf.* (nSz, kSz))))
    in
      (outShp, flops)
    end

  fun planNaive (inLabels : int list list, outLabels : int list, extent : int -> int)
    : (int * int * int list * int list * IntInf.int) list =
    let
      val k = List.length inLabels
    in
      if k <= 1 then []
      else
        let
          fun loop (idx, leftId, leftLabels, acc) =
            if idx >= k then List.rev acc
            else
              let
                val rightId = idx
                val rightLabels = List.nth (inLabels, idx)
                val remLabels =
                  List.concat (List.tabulate (k - idx - 1, fn j => List.nth (inLabels, idx + 1 + j)))
                val lc =
                  if idx = k - 1 then outLabels
                  else binaryResultLabels (leftLabels, rightLabels, remLabels, outLabels)
                val (resShp, fl) = binaryStats (leftLabels, rightLabels, lc, extent)
                val () = checkLimitsShape ("einsum.plan", resShp)
                val nextId = k + idx - 1
              in
                loop (idx + 1, nextId, lc, (leftId, rightId, lc, resShp, fl) :: acc)
              end
        in
          loop (1, 0, List.nth (inLabels, 0), [])
        end
    end

  fun planGreedy (inLabels : int list list, outLabels : int list, extent : int -> int)
    : (int * int * int list * int list * IntInf.int) list =
    let
      val k = List.length inLabels
    in
      if k <= 1 then []
      else
        let
          (* Each active item is (ssaId, uniqueLabels, sizeInf) *)
          val initActive =
            List.tabulate (k, fn i =>
              let val ls = uniqueInts (List.nth (inLabels, i))
              in (i, ls, prodInf (List.map extent ls)) end)

          fun stepLoop (active, nextSsaId, acc) =
            case active of
              [_] => List.rev acc
            | [] => List.rev acc
            | _ =>
                let
                  val m = List.length active
                  val activeV = Vector.fromList active
                  val bestRef : (int * int * int * int * int list * int list * IntInf.int * IntInf.int) option ref = ref NONE
                  fun evalPair (i, j) =
                    let
                      val (idA, la, szA) = Vector.sub (activeV, i)
                      val (idB, lb, szB) = Vector.sub (activeV, j)
                      fun collectOthers (t, accO) =
                        if t >= m then accO
                        else if t = i orelse t = j then collectOthers (t + 1, accO)
                        else collectOthers (t + 1, (#2 (Vector.sub (activeV, t))) @ accO)
                      val others = collectOthers (0, [])
                      val lc =
                        if m = 2 then outLabels
                        else binaryResultLabels (la, lb, others, outLabels)
                      val (resShp, fl) = binaryStats (la, lb, lc, extent)
                      val outSz = prodInf resShp
                      val cost = IntInf.- (outSz, IntInf.+ (szA, szB))
                      val okLim = (m = 2) orelse shapeWithinLimits resShp
                      val better =
                        if not okLim then false
                        else
                          case !bestRef of
                            NONE => true
                          | SOME (_, _, _, _, _, _, bestCost, bestFl) =>
                              IntInf.< (cost, bestCost) orelse
                              (cost = bestCost andalso IntInf.< (fl, bestFl))
                    in
                      if better then bestRef := SOME (i, j, idA, idB, lc, resShp, cost, fl)
                      else ()
                    end
                  fun outerI i =
                    if i >= m then ()
                    else
                      let fun innerJ j = if j >= m then () else (evalPair (i, j); innerJ (j + 1))
                      in innerJ (i + 1); outerI (i + 1) end
                  val () = outerI 0
                in
                  case !bestRef of
                    NONE =>
                      TensorError.fail (TensorError.LimitExceeded,
                        "einsum.plan: every greedy contraction step exceeds intermediate tensor limits")
                  | SOME (bi, bj, idA, idB, lc, resShp, _, fl) =>
                      let
                        val () = checkLimitsShape ("einsum.plan", resShp)
                        val newSz = prodInf resShp
                        val filtered =
                          let
                            fun filterIdx (_, [], accF) = List.rev accF
                              | filterIdx (idx, item :: rest, accF) =
                                  if idx = bi orelse idx = bj then filterIdx (idx + 1, rest, accF)
                                  else filterIdx (idx + 1, rest, item :: accF)
                          in
                            filterIdx (0, active, [])
                          end
                        val nextActive = (nextSsaId, lc, newSz) :: filtered
                      in
                        stepLoop (nextActive, nextSsaId + 1, (idA, idB, lc, resShp, fl) :: acc)
                      end
                end
        in
          stepLoop (initActive, k, [])
        end
    end

  fun planOptimal (inLabels : int list list, outLabels : int list, extent : int -> int)
    : (int * int * int list * int list * IntInf.int) list =
    let
      val k = List.length inLabels
    in
      if k <= 1 then []
      else if k > 14 then planGreedy (inLabels, outLabels, extent)
      else
        let
          val nMasks = Word.toInt (Word.<< (0w1, Word.fromInt k))
          val inV = Vector.fromList (List.map uniqueInts inLabels)
          val labelsArr = Array.array (nMasks, ([] : int list))
          val costArr = Array.array (nMasks, (NONE : IntInf.int option))
          val splitArr = Array.array (nMasks, (0, 0))

          (* Precompute live labels for every non-empty mask *)
          fun initMask m =
            if m >= nMasks then ()
            else
              let
                fun gather (i, inM, outM) =
                  if i >= k then (uniqueInts inM, outM)
                  else
                    let
                      val bit = Word.toInt (Word.<< (0w1, Word.fromInt i))
                      val ls = Vector.sub (inV, i)
                    in
                      if Word.andb (Word.fromInt m, Word.fromInt bit) <> 0w0 then
                        gather (i + 1, ls @ inM, outM)
                      else
                        gather (i + 1, inM, ls @ outM)
                    end
                val (inM, outM) = gather (0, [], [])
                val live =
                  if m = nMasks - 1 then outLabels
                  else List.filter (fn l => neededByOthersOrOutput (l, outM, outLabels)) inM
              in
                Array.update (labelsArr, m, live);
                initMask (m + 1)
              end
          val () = initMask 1

          (* Base cases: singletons *)
          fun initSingle i =
            if i >= k then ()
            else
              let val m = Word.toInt (Word.<< (0w1, Word.fromInt i))
              in Array.update (costArr, m, SOME (IntInf.fromInt 0)); initSingle (i + 1) end
          val () = initSingle 0

          (* Bottom-up DP over subsets of size >= 2, skipping over-limit intermediates *)
          fun dpMask m =
            if m >= nMasks then ()
            else
              let
                val wm = Word.fromInt m
                val isSingle = Word.andb (wm, wm - 0w1) = 0w0
                val lc = Array.sub (labelsArr, m)
                val lcShp = List.map extent lc
                val okInter = (m = nMasks - 1) orelse shapeWithinLimits lcShp
              in
                if not isSingle andalso okInter then
                  let
                    (* Iterate proper non-empty submasks sub of m with sub < m - sub *)
                    fun iterSub subW =
                      if subW = 0w0 then ()
                      else
                        let
                          val otherW = Word.xorb (wm, subW)
                        in
                          if subW < otherW then
                            let
                              val s = Word.toInt subW
                              val o_ = Word.toInt otherW
                            in
                              case (Array.sub (costArr, s), Array.sub (costArr, o_)) of
                                (SOME cs, SOME co) =>
                                  let
                                    val la = Array.sub (labelsArr, s)
                                    val lb = Array.sub (labelsArr, o_)
                                    val (_, fl) = binaryStats (la, lb, lc, extent)
                                    val total = IntInf.+ (IntInf.+ (cs, co), fl)
                                    val better =
                                      case Array.sub (costArr, m) of
                                        NONE => true
                                      | SOME cur => IntInf.< (total, cur)
                                  in
                                    if better then
                                      (Array.update (costArr, m, SOME total);
                                       Array.update (splitArr, m, (s, o_)))
                                    else ()
                                  end
                              | _ => ()
                            end
                          else ();
                          iterSub (Word.andb (subW - 0w1, wm))
                        end
                  in
                    iterSub (Word.andb (wm - 0w1, wm))
                  end
                else ();
                dpMask (m + 1)
              end
          val () = dpMask 1
          val () =
            case Array.sub (costArr, nMasks - 1) of
              SOME _ => ()
            | NONE =>
                TensorError.fail (TensorError.LimitExceeded,
                  "einsum.plan: every contraction path exceeds intermediate tensor limits")

          val nextIdRef = ref k
          val stepsAcc = ref []
          fun emitPlan (m : int) : int =
            let
              val wm = Word.fromInt m
            in
              if Word.andb (wm, wm - 0w1) = 0w0 then
                let
                  fun bitPos (i, w) = if w = 0w1 then i else bitPos (i + 1, Word.>> (w, 0w1))
                in
                  bitPos (0, wm)
                end
              else
                let
                  val (s, o_) = Array.sub (splitArr, m)
                  val leftId = emitPlan s
                  val rightId = emitPlan o_
                  val la = Array.sub (labelsArr, s)
                  val lb = Array.sub (labelsArr, o_)
                  val lc = Array.sub (labelsArr, m)
                  val (resShp, fl) = binaryStats (la, lb, lc, extent)
                  val () = checkLimitsShape ("einsum.plan", resShp)
                  val myId = !nextIdRef
                  val () = nextIdRef := myId + 1
                  val () = stepsAcc := (leftId, rightId, lc, resShp, fl) :: !stepsAcc
                in
                  myId
                end
            end
          val _ = emitPlan (nMasks - 1)
        in
          List.rev (!stepsAcc)
        end
    end

  fun computePlan (strat : strategy, res : resolved)
    : (int * int * int list * int list * IntInf.int) list * plan =
    let
      val inLabels = #inputLabels res
      val outLabels = #outputLabels res
      val extent = #extents res
      val inShapes = #inputBroadcastShapes res
      val rawSteps =
        case strat of
          Naive => planNaive (inLabels, outLabels, extent)
        | Greedy => planGreedy (inLabels, outLabels, extent)
        | Optimal => planOptimal (inLabels, outLabels, extent)
      val k = List.length inShapes
      val initSizes = List.map prodInf inShapes
      val initLive = List.foldl IntInf.+ (IntInf.fromInt 0) initSizes
      val outShp = List.map extent outLabels
      val () = checkLimitsShape ("einsum", outShp)
      val outSz = prodInf outShp
      val peakRef = ref (if k = 1 then IntInf.max (initLive, outSz) else initLive)
      val liveRef = ref initLive
      val flSumRef = ref (IntInf.fromInt 0)
      val publicSteps =
        List.map (fn (l, r, _, resShp, fl) =>
          let
            val sz = prodInf resShp
            val () = flSumRef := IntInf.+ (!flSumRef, fl)
            val candPeak = IntInf.+ (!liveRef, sz)
            val () = if IntInf.> (candPeak, !peakRef) then peakRef := candPeak else ()
            val () = liveRef := candPeak
          in
            {left = l, right = r, resultShape = resShp, flops = fl}
          end) rawSteps
    in
      (rawSteps, {steps = publicSteps, totalFlops = !flSumRef, peakElements = !peakRef})
    end

  fun plan {strategy : strategy} (sp : spec, shapes : int list list) : plan =
    let
      val res = resolveSpec (sp, shapes)
      val (_, p) = computePlan (strategy, res)
    in
      p
    end

  (* ---- Execution Engine ---- *)

  fun permuteToLabels (t : 'a Tensor.t, curLabels : int list, targetLabels : int list) : 'a Tensor.t =
    if curLabels = targetLabels then t
    else
      let
        fun indexOf (x, [], _) = TensorError.fail (TensorError.InvalidEinsum, "einsum: internal label missing")
          | indexOf (x, y :: ys, i) = if x = y then i else indexOf (x, ys, i + 1)
        val axes = List.map (fn l => indexOf (l, curLabels, 0)) targetLabels
      in
        Tensor.permute (t, axes)
      end

  fun simplifySingle (t0 : 'a Tensor.t, labels0 : int list, bcastShp : int list,
                      neededByOthersOrOut : int list) : 'a Tensor.t * int list =
    let
      val tB =
        if Tensor.shape t0 = bcastShp then t0
        else Tensor.broadcastTo (t0, bcastShp)

      (* 1. Collapse repeated indices within this single operand via Tensor.diagonal *)
      fun collapseDups (t, ls) =
        let
          fun findDup ([], _) = NONE
            | findDup (x :: xs, i) =
                let
                  fun findSecond ([], _) = NONE
                    | findSecond (y :: ys, j) = if x = y then SOME j else findSecond (ys, j + 1)
                in
                  case findSecond (xs, i + 1) of
                    SOME j => SOME (i, j, x)
                  | NONE => findDup (xs, i + 1)
                end
        in
          case findDup (ls, 0) of
            NONE => (t, ls)
          | SOME (a1, a2, lbl) =>
              let
                val tDiag = Tensor.diagonal {offset = 0, axis1 = a1, axis2 = a2} t
                fun drop2 ([], _) = []
                  | drop2 (x :: xs, idx) =
                      if idx = a1 orelse idx = a2 then drop2 (xs, idx + 1)
                      else x :: drop2 (xs, idx + 1)
                val ls' = drop2 (ls, 0) @ [lbl]
              in
                collapseDups (tDiag, ls')
              end
        end

      val (tDiag, lsDiag) = collapseDups (tB, labels0)

      (* 2. Sum out axes in lsDiag not needed by any other operand or final output *)
      val (sumAxesAsc, lsKeep) =
        let
          fun splitAxes (_, [], accS, accK) = (List.rev accS, List.rev accK)
            | splitAxes (i, l :: rest, accS, accK) =
                if memInt (l, neededByOthersOrOut) then
                  splitAxes (i + 1, rest, accS, l :: accK)
                else
                  splitAxes (i + 1, rest, i :: accS, accK)
        in
          splitAxes (0, lsDiag, [], [])
        end
    in
      if List.null sumAxesAsc then (tDiag, lsDiag)
      else
        let
          val tSum =
            if TensorDtype.isBool (Tensor.dtypeId tDiag) then
              (* NumPy bool einsum sums with logical OR *)
              let
                val m = Tensor.cast TensorDtype.bool tDiag
                val red = Tensor.any {axes = SOME sumAxesAsc, keepdims = false} m
              in
                Tensor.cast (Tensor.dtype tDiag) red
              end
            else
              Tensor.sum {axes = SOME sumAxesAsc, keepdims = false} tDiag
        in
          (tSum, lsKeep)
        end
    end

  fun contractBinary (a : 'a Tensor.t, la : int list,
                      b : 'a Tensor.t, lb : int list,
                      lc : int list, extent : int -> int) : 'a Tensor.t =
    let
      val dt = Tensor.dtype a
      val outShp = List.map extent lc
      val () = checkLimitsShapeForDtype ("einsum", dt, outShp)
      val batch = List.filter (fn l => memInt (l, lb) andalso memInt (l, lc)) la
      val contract = List.filter (fn l => memInt (l, lb) andalso not (memInt (l, lc))) la
      val freeA = List.filter (fn l => not (memInt (l, lb)) andalso memInt (l, lc)) la
      val freeB = List.filter (fn l => not (memInt (l, la)) andalso memInt (l, lc)) lb
      val bDims = List.map extent batch
      val mDims = List.map extent freeA
      val nDims = List.map extent freeB
      val kDims = List.map extent contract
      val bSzInf = prodInf bDims
      val mSzInf = prodInf mDims
      val nSzInf = prodInf nDims
      val kSzInf = prodInf kDims
      val zeroInf = IntInf.fromInt 0
    in
      if bSzInf = zeroInf orelse mSzInf = zeroInf orelse nSzInf = zeroInf then
        Tensor.zeros dt outShp
      else if not (List.null contract) andalso kSzInf = zeroInf then
        Tensor.zeros dt outShp
      else if List.null contract then
        (* Pure outer / Hadamard product via broadcasting + Tensor.mul (or logicalAnd for Bool) *)
        let
          val aPerm = permuteToLabels (a, la, batch @ freeA)
          val bPerm = permuteToLabels (b, lb, batch @ freeB)
          val aExp = Tensor.reshape (aPerm, bDims @ mDims @ List.map (fn _ => 1) nDims)
          val bExp = Tensor.reshape (bPerm, bDims @ List.map (fn _ => 1) mDims @ nDims)
          val raw =
            if TensorDtype.isBool (TensorDtype.id dt) then
              let
                val ma = Tensor.cast TensorDtype.bool aExp
                val mb = Tensor.cast TensorDtype.bool bExp
              in
                Tensor.cast dt (Tensor.logicalAnd (ma, mb))
              end
            else
              Tensor.mul (aExp, bExp)
        in
          permuteToLabels (raw, batch @ freeA @ freeB, lc)
        end
      else
        let
          val bSz = IntInf.toInt bSzInf
          val mSz = IntInf.toInt mSzInf
          val nSz = IntInf.toInt nSzInf
          val kSz = IntInf.toInt kSzInf
          val aPerm = permuteToLabels (a, la, batch @ freeA @ contract)
          val bPerm = permuteToLabels (b, lb, batch @ contract @ freeB)
          val rawRes =
            if TensorDtype.isBool (TensorDtype.id dt) then
              let
                val a4 = Tensor.reshape (aPerm, [bSz, mSz, kSz, 1])
                val b4 = Tensor.reshape (bPerm, [bSz, 1, kSz, nSz])
                val ma = Tensor.cast TensorDtype.bool a4
                val mb = Tensor.cast TensorDtype.bool b4
                val prodM = Tensor.logicalAnd (ma, mb)
                val sumM = Tensor.any {axes = SOME [2], keepdims = false} prodM
              in
                Tensor.cast dt (Tensor.reshape (sumM, bDims @ mDims @ nDims))
              end
            else if bSz = 1 then
              let
                val a2 = Tensor.reshape (aPerm, [mSz, kSz])
                val b2 = Tensor.reshape (bPerm, [kSz, nSz])
                val c2 = Blas.matmul (a2, b2)
              in
                Tensor.reshape (c2, bDims @ mDims @ nDims)
              end
            else
              let
                val a3 = Tensor.reshape (aPerm, [bSz, mSz, kSz])
                val b3 = Tensor.reshape (bPerm, [bSz, kSz, nSz])
                val c3 = Blas.bmm (a3, b3)
              in
                Tensor.reshape (c3, bDims @ mDims @ nDims)
              end
        in
          permuteToLabels (rawRes, batch @ freeA @ freeB, lc)
        end
    end

  fun contract {strategy : strategy} (sp : spec, tensors : 'a Tensor.t list) : 'a Tensor.t =
    let
      val () = checkSameDtypeList ("einsum", tensors)
      val shapes = List.map Tensor.shape tensors
      val res = resolveSpec (sp, shapes)
      val inLabels = #inputLabels res
      val outLabels = #outputLabels res
      val extent = #extents res
      val bcastShapes = #inputBroadcastShapes res
      val k = List.length tensors

      (* Simplify every input operand individually first (diagonals, traces, private reductions) *)
      val simplified =
        List.tabulate (k, fn i =>
          let
            val t = List.nth (tensors, i)
            val ls = List.nth (inLabels, i)
            val bShp = List.nth (bcastShapes, i)
            fun collectOther (j, acc) =
              if j >= k then acc
              else if j = i then collectOther (j + 1, acc)
              else collectOther (j + 1, List.nth (inLabels, j) @ acc)
            val needed = outLabels @ collectOther (0, [])
          in
            simplifySingle (t, ls, bShp, needed)
          end)
    in
      if k = 1 then
        let
          val (t0, ls0) = List.nth (simplified, 0)
        in
          permuteToLabels (t0, ls0, outLabels)
        end
      else
        let
          val simpRes : resolved = {
            inputLabels = List.map #2 simplified,
            outputLabels = outLabels,
            extents = extent,
            inputBroadcastShapes = List.map (Tensor.shape o #1) simplified
          }
          val (rawSteps, _) = computePlan (strategy, simpRes)
          val totalSlots = k + List.length rawSteps
          val arr : ('a Tensor.t * int list) option array = Array.array (totalSlots, NONE)
          val () =
            let
              fun fillArr (_, []) = ()
                | fillArr (i, item :: rest) = (Array.update (arr, i, SOME item); fillArr (i + 1, rest))
            in
              fillArr (0, simplified)
            end
          fun execStep (stepIdx, []) = ()
            | execStep (stepIdx, (lId, rId, lc, _, _) :: more) =
                let
                  val (ta, la) = valOf (Array.sub (arr, lId))
                  val (tb, lb) = valOf (Array.sub (arr, rId))
                  val tc = contractBinary (ta, la, tb, lb, lc, extent)
                in
                  Array.update (arr, k + stepIdx, SOME (tc, lc));
                  execStep (stepIdx + 1, more)
                end
          val () = execStep (0, rawSteps)
          val (resT, resL) = valOf (Array.sub (arr, totalSlots - 1))
        in
          permuteToLabels (resT, resL, outLabels)
        end
    end

  fun einsumWith {strategy : strategy} (expr : string, tensors : 'a Tensor.t list) : 'a Tensor.t =
    contract {strategy = strategy} (parse expr, tensors)

  fun einsum (expr : string, tensors : 'a Tensor.t list) : 'a Tensor.t =
    contract {strategy = Greedy} (parse expr, tensors)

  (* ---- Tensor Products ---- *)

  fun tensordot {axesA : int list, axesB : int list} (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtypeList ("tensordot", [a, b])
      val ra = Tensor.rank a
      val rb = Tensor.rank b
      val () =
        if List.length axesA <> List.length axesB then
          TensorError.fail (TensorError.ShapeMismatch,
            "tensordot: axesA and axesB must have the same length")
        else ()
      fun normAxes (rk, axs, name) =
        let
          fun go ([], seen) = List.rev seen
            | go (ax :: rest, seen) =
                let
                  val na = if ax < 0 then rk + ax else ax
                  val () =
                    if na < 0 orelse na >= rk then
                      TensorError.fail (TensorError.InvalidAxis,
                        "tensordot: " ^ name ^ " axis " ^ Int.toString ax ^ " out of bounds for rank " ^ Int.toString rk)
                    else if memInt (na, seen) then
                      TensorError.fail (TensorError.InvalidAxis,
                        "tensordot: duplicate axis in " ^ name)
                    else ()
                in
                  go (rest, na :: seen)
                end
        in
          go (axs, [])
        end
      val nAxA = normAxes (ra, axesA, "axesA")
      val nAxB = normAxes (rb, axesB, "axesB")
      val () =
        ListPair.app (fn (axA, axB) =>
          let
            val da = Tensor.dim (a, axA)
            val db = Tensor.dim (b, axB)
          in
            if da <> db then
              TensorError.fail (TensorError.ShapeMismatch,
                "tensordot: contracted axis size mismatch (" ^ Int.toString da ^ " vs " ^ Int.toString db ^ ")")
            else ()
          end) (nAxA, nAxB)
      val freeA = List.filter (fn i => not (memInt (i, nAxA))) (List.tabulate (ra, fn i => i))
      val freeB = List.filter (fn i => not (memInt (i, nAxB))) (List.tabulate (rb, fn i => i))
      val freeADims = List.map (fn i => Tensor.dim (a, i)) freeA
      val freeBDims = List.map (fn i => Tensor.dim (b, i)) freeB
      val kDims = List.map (fn i => Tensor.dim (a, i)) nAxA
      val outShp = freeADims @ freeBDims
      val dt = Tensor.dtype a
      val () = checkLimitsShapeForDtype ("tensordot", dt, outShp)
      val mSzInf = prodInf freeADims
      val nSzInf = prodInf freeBDims
      val kSzInf = prodInf kDims
      val zeroInf = IntInf.fromInt 0
    in
      if mSzInf = zeroInf orelse nSzInf = zeroInf orelse kSzInf = zeroInf then
        Tensor.zeros dt outShp
      else
        let
          val mSz = IntInf.toInt mSzInf
          val nSz = IntInf.toInt nSzInf
          val kSz = IntInf.toInt kSzInf
          val aPerm = Tensor.permute (a, freeA @ nAxA)
          val bPerm = Tensor.permute (b, nAxB @ freeB)
          val res =
            if TensorDtype.isBool (TensorDtype.id dt) then
              let
                val a3 = Tensor.reshape (aPerm, [mSz, kSz, 1])
                val b3 = Tensor.reshape (bPerm, [1, kSz, nSz])
                val ma = Tensor.cast TensorDtype.bool a3
                val mb = Tensor.cast TensorDtype.bool b3
                val red = Tensor.any {axes = SOME [1], keepdims = false} (Tensor.logicalAnd (ma, mb))
              in
                Tensor.cast dt red
              end
            else
              let
                val a2 = Tensor.reshape (aPerm, [mSz, kSz])
                val b2 = Tensor.reshape (bPerm, [kSz, nSz])
              in
                Blas.matmul (a2, b2)
              end
        in
          Tensor.reshape (res, outShp)
        end
    end

  fun kron (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtypeList ("kron", [a, b])
      val ra = Tensor.rank a
      val rb = Tensor.rank b
      val r = Int.max (ra, rb)
      val dt = Tensor.dtype a
    in
      if r = 0 then
        if TensorDtype.isBool (TensorDtype.id dt) then
          Tensor.cast dt (Tensor.logicalAnd (Tensor.cast TensorDtype.bool a, Tensor.cast TensorDtype.bool b))
        else
          Tensor.mul (a, b)
      else
        let
          val sa = List.tabulate (r - ra, fn _ => 1) @ Tensor.shape a
          val sb = List.tabulate (r - rb, fn _ => 1) @ Tensor.shape b
          val outShp =
            ListPair.map (fn (da, db) =>
              let val p = IntInf.* (IntInf.fromInt da, IntInf.fromInt db)
              in
                if IntInf.> (p, maxIntInf) then
                  TensorError.fail (TensorError.LimitExceeded,
                    "kron: dimension product " ^ IntInf.toString p ^ " exceeds integer limit")
                else IntInf.toInt p
              end) (sa, sb)
          val () = checkLimitsShapeForDtype ("kron", dt, outShp)
        in
          if prodInf outShp = IntInf.fromInt 0 then
            Tensor.zeros dt outShp
          else if 2 * r <= #maxRank TensorError.defaultLimits then
            let
              fun interleaveA [] = []
                | interleaveA (d :: ds) = d :: 1 :: interleaveA ds
              fun interleaveB [] = []
                | interleaveB (d :: ds) = 1 :: d :: interleaveB ds
              val aInter = Tensor.reshape (a, interleaveA sa)
              val bInter = Tensor.reshape (b, interleaveB sb)
              val prodT =
                if TensorDtype.isBool (TensorDtype.id dt) then
                  Tensor.cast dt (Tensor.logicalAnd (Tensor.cast TensorDtype.bool aInter,
                                                     Tensor.cast TensorDtype.bool bInter))
                else
                  Tensor.mul (aInter, bInter)
            in
              Tensor.reshape (prodT, outShp)
            end
          else
            let
              val aPad = Tensor.reshape (a, sa)
              val bPad = Tensor.reshape (b, sb)
              val sbV = Vector.fromList sb
              val mulElem : 'a * 'a -> 'a =
                if TensorDtype.isBool (TensorDtype.id dt) then
                  (fn (x, y) =>
                    let
                      val ba = Tensor.item (Tensor.cast TensorDtype.bool (Tensor.scalar dt x))
                      val bb = Tensor.item (Tensor.cast TensorDtype.bool (Tensor.scalar dt y))
                    in
                      Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.bool (ba andalso bb)))
                    end)
                else
                  case TensorDtype.ringOps dt of
                    SOME rops => #mul rops
                  | NONE => TensorError.fail (TensorError.UnsupportedDtype, "kron: unsupported dtype")
            in
              Tensor.tabulate dt (outShp, fn coords =>
                let
                  fun splitC (_, [], accA, accB) = (List.rev accA, List.rev accB)
                    | splitC (i, c :: cs, accA, accB) =
                        let val db = Vector.sub (sbV, i)
                        in splitC (i + 1, cs, (c div db) :: accA, (c mod db) :: accB) end
                  val (ca, cb) = splitC (0, coords, [], [])
                in
                  mulElem (Tensor.get (aPad, ca), Tensor.get (bPad, cb))
                end)
            end
        end
    end

  fun outer (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtypeList ("outer", [a, b])
      val na = Tensor.size a
      val nb = Tensor.size b
      val dt = Tensor.dtype a
      val () = checkLimitsShapeForDtype ("outer", dt, [na, nb])
      val aCol = Tensor.reshape (Tensor.ravel a, [na, 1])
      val bRow = Tensor.reshape (Tensor.ravel b, [1, nb])
    in
      if na = 0 orelse nb = 0 then Tensor.zeros dt [na, nb]
      else if TensorDtype.isBool (TensorDtype.id dt) then
        Tensor.cast dt (Tensor.logicalAnd (Tensor.cast TensorDtype.bool aCol,
                                           Tensor.cast TensorDtype.bool bRow))
      else
        Tensor.mul (aCol, bRow)
    end

  fun inner (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val () = checkSameDtypeList ("inner", [a, b])
      val ra = Tensor.rank a
      val rb = Tensor.rank b
    in
      if ra = 0 orelse rb = 0 then
        let val dt = Tensor.dtype a
        in
          if TensorDtype.isBool (TensorDtype.id dt) then
            Tensor.cast dt
              (Tensor.logicalAnd (Tensor.cast TensorDtype.bool a, Tensor.cast TensorDtype.bool b))
          else
            Tensor.mul (a, b)
        end
      else
        tensordot {axesA = [ra - 1], axesB = [rb - 1]} (a, b)
    end
end
