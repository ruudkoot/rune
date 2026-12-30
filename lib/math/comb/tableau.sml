(* Standard, semistandard, and skew Young tableaux in English notation,
   hook-length dimensions, Robinson-Schensted-Knuth bijection, Jeu de Taquin,
   Schutzenberger evacuation, and the plactic monoid. *)

structure Tableau :> TABLEAU =
struct
  type partition = int list
  type word = int list

  (* Canonical representation:
     - outer: weakly decreasing list of positive row lengths
     - inner: weakly decreasing list of positive inner offsets (length <= length outer, inner_i <= outer_i)
     - rows: list of length (length outer), where length (rows_i) = outer_i - inner_i (with inner_i = 0 past inner) *)
  datatype t = T of {
    outer : partition,
    inner : partition,
    rows : int list list
  }

  val empty : t = T {outer = [], inner = [], rows = []}

  fun validatePartition (oper : string, p : partition) : int =
    let
      fun go ([], _, acc) = acc
        | go (x :: xs, prevOpt, acc) =
            if x <= 0 then
              MathError.raiseError (MathError.Domain, oper, "partition parts must be > 0")
            else
              case prevOpt of
                SOME prev =>
                  if x > prev then
                    MathError.raiseError (MathError.Domain, oper, "partition must be weakly decreasing")
                  else go (xs, SOME x, acc + x)
              | NONE => go (xs, SOME x, acc + x)
    in
      go (p, NONE, 0)
    end

  fun validatePosEntries (oper : string, xs : int list) : unit =
    List.app
      (fn x =>
        if x <= 0 then
          MathError.raiseError (MathError.Domain, oper, "entries must be positive integers")
        else ())
      xs

  fun innerAt (inner : partition, r : int) : int =
    let
      fun go ([], _) = 0
        | go (x :: _, 0) = x
        | go (_ :: xs, i) = go (xs, i - 1)
    in
      if r < 0 then 0 else go (inner, r)
    end

  fun stripTrailingZeros (xs : int list) : int list =
    let
      fun dropZeros [] = []
        | dropZeros (0 :: rest) = dropZeros rest
        | dropZeros ys = ys
    in
      List.rev (dropZeros (List.rev xs))
    end

  fun fromRows (rs : int list list) : t =
    case rs of
      [] => empty
    | _ =>
        let
          fun check ([], _, revOuter) = List.rev revOuter
            | check (row :: rest, prevOpt, revOuter) =
                let
                  val len = List.length row
                  val () =
                    if len <= 0 then
                      MathError.raiseError (MathError.Domain, "Tableau.fromRows", "rows must be non-empty")
                    else ()
                  val () = validatePosEntries ("Tableau.fromRows", row)
                  val () =
                    case prevOpt of
                      SOME prev =>
                        if len > prev then
                          MathError.raiseError
                            (MathError.Domain, "Tableau.fromRows", "row lengths must be weakly decreasing")
                        else ()
                    | NONE => ()
                in
                  check (rest, SOME len, len :: revOuter)
                end
          val outer = check (rs, NONE, [])
        in
          T {outer = outer, inner = [], rows = rs}
        end

  fun fromSkew ({inner, rows = rs} : {inner : partition, rows : int list list}) : t =
    let
      val _ = validatePartition ("Tableau.fromSkew", inner)
      val nRows = List.length rs
      val nInner = List.length inner
      val () =
        if nRows < nInner then
          MathError.raiseError
            (MathError.Domain, "Tableau.fromSkew", "rows length must be >= inner length")
        else ()
    in
      if nRows = 0 then empty
      else
        let
          fun build ([], _, _, revOuter) = List.rev revOuter
            | build (row :: rest, inRem, prevOuterOpt, revOuter) =
                let
                  val (off, inNext) =
                    case inRem of
                      [] => (0, [])
                    | x :: xs => (x, xs)
                  val () = validatePosEntries ("Tableau.fromSkew", row)
                  val outLen = off + List.length row
                  val () =
                    if outLen <= 0 then
                      MathError.raiseError
                        (MathError.Domain, "Tableau.fromSkew", "outer row lengths must be positive")
                    else ()
                  val () =
                    case prevOuterOpt of
                      SOME prev =>
                        if outLen > prev then
                          MathError.raiseError
                            (MathError.Domain, "Tableau.fromSkew", "outer shape must be weakly decreasing")
                        else ()
                    | NONE => ()
                in
                  build (rest, inNext, SOME outLen, outLen :: revOuter)
                end
          val outer = build (rs, inner, NONE, [])
        in
          T {outer = outer, inner = inner, rows = rs}
        end
    end

  fun rows (T {rows = rs, ...}) : int list list = rs
  fun shape (T {outer, ...}) : partition = outer
  fun innerShape (T {inner, ...}) : partition = inner
  fun isSkew (T {inner, ...}) : bool = not (List.null inner)
  fun isStraight (T {inner, ...}) : bool = List.null inner

  fun size (T {rows = rs, ...}) : int =
    List.foldl (fn (r, acc) => acc + List.length r) 0 rs

  fun entry (T {outer, inner, rows = rs}, r : int, c : int) : int option =
    if r < 0 orelse c < 0 then NONE
    else
      let
        fun walk ([], _, _, _) = NONE
          | walk (outLen :: _, inRem, row :: _, 0) =
              let
                val off = case inRem of [] => 0 | x :: _ => x
              in
                if c < off orelse c >= outLen then NONE
                else SOME (List.nth (row, c - off))
              end
          | walk (_ :: os, inRem, _ :: rrs, idx) =
              let
                val inNext = case inRem of [] => [] | _ :: xs => xs
              in
                walk (os, inNext, rrs, idx - 1)
              end
          | walk _ = NONE
      in
        walk (outer, inner, rs, r)
      end

  fun isRowWeaklyInc (row : int list) : bool =
    case row of
      [] => true
    | [_] => true
    | a :: (rest as b :: _) => a <= b andalso isRowWeaklyInc rest

  fun isSemistandard (T {outer, inner, rows = rs}) : bool =
    let
      val rowsOk = List.all isRowWeaklyInc rs
    in
      if not rowsOk then false
      else
        let
          val rowVecs = Vector.fromList (List.map Vector.fromList rs)
          val outVec = Vector.fromList outer
          val nRows = Vector.length outVec
          val inVec = Vector.tabulate (nRows, fn r => innerAt (inner, r))
          fun checkCols r =
            if r + 1 >= nRows then true
            else
              let
                val offTop = Vector.sub (inVec, r)
                val offBot = Vector.sub (inVec, r + 1)
                val outBot = Vector.sub (outVec, r + 1)
                val topRow = Vector.sub (rowVecs, r)
                val botRow = Vector.sub (rowVecs, r + 1)
                fun loopC c =
                  if c >= outBot then true
                  else
                    let
                      val vTop = Vector.sub (topRow, c - offTop)
                      val vBot = Vector.sub (botRow, c - offBot)
                    in
                      vTop < vBot andalso loopC (c + 1)
                    end
              in
                loopC offTop andalso checkCols (r + 1)
              end
        in
          checkCols 0
        end
    end

  fun isStandard (t : t) : bool =
    if not (isSemistandard t) then false
    else
      let
        val n = size t
        val seen = Array.array (n, false)
        fun checkRow [] = true
          | checkRow (x :: xs) =
              if x < 1 orelse x > n then false
              else if Array.sub (seen, x - 1) then false
              else (Array.update (seen, x - 1, true); checkRow xs)
      in
        List.all checkRow (rows t)
      end

  fun maxEntry (T {rows = rs, ...}) : int =
    List.foldl (fn (row, m) => List.foldl Int.max m row) 0 rs

  fun content (t as T {rows = rs, ...}) : int list =
    let
      val m = maxEntry t
    in
      if m = 0 then []
      else
        let
          val counts = Array.array (m, 0)
          val () =
            List.app
              (fn row =>
                List.app (fn x => Array.update (counts, x - 1, Array.sub (counts, x - 1) + 1)) row)
              rs
        in
          List.tabulate (m, fn i => Array.sub (counts, i))
        end
    end

  val weight = content

  fun readingWord (T {rows = rs, ...}) : word =
    List.concat (List.rev rs)

  fun columnWord (t as T {outer, ...}) : word =
    case outer of
      [] => []
    | maxCol :: _ =>
        let
          val nRows = List.length outer
          fun loopCol (c, acc) =
            if c >= maxCol then List.rev acc
            else
              let
                fun loopRow (r, a) =
                  if r < 0 then a
                  else
                    case entry (t, r, c) of
                      SOME v => loopRow (r - 1, v :: a)
                    | NONE => loopRow (r - 1, a)
              in
                loopCol (c + 1, loopRow (nRows - 1, acc))
              end
        in
          loopCol (0, [])
        end

  fun conjugate (t as T {outer, inner, ...}) : t =
    if List.null outer then empty
    else
      let
        val outer' = Comb.conjugatePartition outer
        val inner' = Comb.conjugatePartition inner
        val nRows' = List.length outer'
        val rows' =
          List.tabulate (nRows', fn c =>
            let
              val off = innerAt (inner', c)
              val out = List.nth (outer', c)
            in
              List.tabulate (out - off, fn idx =>
                case entry (t, off + idx, c) of
                  SOME v => v
                | NONE =>
                    MathError.raiseError (MathError.Domain, "Tableau.conjugate", "internal shape mismatch"))
            end)
      in
        T {outer = outer', inner = inner', rows = rows'}
      end

  fun toString (T {inner, rows = rs, ...}) : string =
    if List.null rs then "[]"
    else
      let
        fun formatRow (r, row) =
          let
            val off = innerAt (inner, r)
            val dots = List.tabulate (off, fn _ => ".")
            val nums = List.map Int.toString row
          in
            String.concatWith " " (dots @ nums)
          end
        fun go (_, [], acc) = String.concatWith "\n" (List.rev acc)
          | go (r, row :: rest, acc) = go (r + 1, rest, formatRow (r, row) :: acc)
      in
        go (0, rs, [])
      end

  (* ---- Hook lengths, dimensions, and enumeration ---- *)

  fun hookLength (lambda : partition, r : int, c : int) : int =
    let
      val _ = validatePartition ("Tableau.hookLength", lambda)
      val nRows = List.length lambda
    in
      if r < 0 orelse r >= nRows then
        MathError.raiseError (MathError.Domain, "Tableau.hookLength", "row out of bounds")
      else
        let
          val rowLen = List.nth (lambda, r)
        in
          if c < 0 orelse c >= rowLen then
            MathError.raiseError (MathError.Domain, "Tableau.hookLength", "col out of bounds")
          else
            let
              val conj = Comb.conjugatePartition lambda
              val colLen = List.nth (conj, c)
            in
              (rowLen - c) + (colLen - r) - 1
            end
        end
    end

  fun hookLengths (lambda : partition) : int list list =
    let
      val _ = validatePartition ("Tableau.hookLengths", lambda)
      val conj = Vector.fromList (Comb.conjugatePartition lambda)
      fun buildRow (r, rowLen) =
        List.tabulate (rowLen, fn c => (rowLen - c) + (Vector.sub (conj, c) - r) - 1)
      fun go (_, [], acc) = List.rev acc
        | go (r, l :: ls, acc) = go (r + 1, ls, buildRow (r, l) :: acc)
    in
      go (0, lambda, [])
    end

  fun dimension (lambda : partition) : IntInf.int =
    let
      val n = validatePartition ("Tableau.dimension", lambda)
    in
      if n = 0 then IntInf.fromInt 1
      else
        let
          val hooks = hookLengths lambda
          val prodHooks =
            List.foldl
              (fn (row, acc) =>
                List.foldl (fn (h, a) => IntInf.* (a, IntInf.fromInt h)) acc row)
              (IntInf.fromInt 1)
              hooks
        in
          IntInf.quot (Comb.factorial n, prodHooks)
        end
    end

  fun semistandardCount (lambda : partition, k : int) : IntInf.int =
    let
      val _ = validatePartition ("Tableau.semistandardCount", lambda)
    in
      if k < 0 then
        MathError.raiseError (MathError.Domain, "Tableau.semistandardCount", "k must be >= 0")
      else if List.null lambda then IntInf.fromInt 1
      else if k < List.length lambda then IntInf.fromInt 0
      else
        let
          val conj = Vector.fromList (Comb.conjugatePartition lambda)
          fun go (_, [], numAcc, denAcc) = IntInf.quot (numAcc, denAcc)
            | go (r, rowLen :: rest, numAcc, denAcc) =
                let
                  fun loopC (c, nA, dA) =
                    if c >= rowLen then (nA, dA)
                    else
                      let
                        val contentFactor = IntInf.fromInt (k + c - r)
                        val hook = IntInf.fromInt ((rowLen - c) + (Vector.sub (conj, c) - r) - 1)
                      in
                        loopC (c + 1, IntInf.* (nA, contentFactor), IntInf.* (dA, hook))
                      end
                  val (nA', dA') = loopC (0, numAcc, denAcc)
                in
                  go (r + 1, rest, nA', dA')
                end
        in
          go (0, lambda, IntInf.fromInt 1, IntInf.fromInt 1)
        end
    end

  fun standardTableaux (lambda : partition) : t list =
    let
      val n = validatePartition ("Tableau.standardTableaux", lambda)
      val cap = IntInf.fromInt (#maxIters MathBudget.default)
      val dim = dimension lambda
      val () =
        if IntInf.> (dim, cap) then
          MathError.raiseError
            (MathError.Budget, "Tableau.standardTableaux", "standard tableau count exceeds budget")
        else ()
    in
      if n = 0 then [empty]
      else
        let
          val lamVec = Vector.fromList lambda
          val nRows = Vector.length lamVec
          val curLen = Array.array (nRows, 0)
          val grid = Array.tabulate (nRows, fn r => Array.array (Vector.sub (lamVec, r), 0))
          fun snapshot () : t =
            let
              val rs =
                List.tabulate (nRows, fn r =>
                  let
                    val rowArr = Array.sub (grid, r)
                  in
                    List.tabulate (Array.length rowArr, fn c => Array.sub (rowArr, c))
                  end)
            in
              T {outer = lambda, inner = [], rows = rs}
            end
          fun dfs (v : int, acc : t list) : t list =
            if v > n then snapshot () :: acc
            else
              let
                fun tryRow (r, a) =
                  if r >= nRows then a
                  else
                    let
                      val lenR = Array.sub (curLen, r)
                      val maxR = Vector.sub (lamVec, r)
                      val canAdd =
                        lenR < maxR andalso (r = 0 orelse lenR < Array.sub (curLen, r - 1))
                    in
                      if canAdd then
                        let
                          val () = Array.update (Array.sub (grid, r), lenR, v)
                          val () = Array.update (curLen, r, lenR + 1)
                          val a' = dfs (v + 1, a)
                          val () = Array.update (curLen, r, lenR)
                        in
                          tryRow (r + 1, a')
                        end
                      else tryRow (r + 1, a)
                    end
              in
                tryRow (0, acc)
              end
        in
          List.rev (dfs (1, []))
        end
    end

  fun semistandardTableaux (lambda : partition, k : int) : t list =
    let
      val _ = validatePartition ("Tableau.semistandardTableaux", lambda)
      val () =
        if k < 0 then
          MathError.raiseError (MathError.Domain, "Tableau.semistandardTableaux", "k must be >= 0")
        else ()
      val cnt = semistandardCount (lambda, k)
      val cap = IntInf.fromInt (#maxIters MathBudget.default)
      val () =
        if IntInf.> (cnt, cap) then
          MathError.raiseError
            (MathError.Budget, "Tableau.semistandardTableaux", "SSYT count exceeds budget")
        else ()
    in
      if cnt = IntInf.fromInt 0 then []
      else if List.null lambda then [empty]
      else
        let
          val lamVec = Vector.fromList lambda
          val conjVec = Vector.fromList (Comb.conjugatePartition lambda)
          val nRows = Vector.length lamVec
          val grid = Array.tabulate (nRows, fn r => Array.array (Vector.sub (lamVec, r), 0))
          fun snapshot () : t =
            let
              val rs =
                List.tabulate (nRows, fn r =>
                  let
                    val rowArr = Array.sub (grid, r)
                  in
                    List.tabulate (Array.length rowArr, fn c => Array.sub (rowArr, c))
                  end)
            in
              T {outer = lambda, inner = [], rows = rs}
            end
          fun dfs (r : int, c : int, acc : t list) : t list =
            if r >= nRows then snapshot () :: acc
            else if c >= Vector.sub (lamVec, r) then dfs (r + 1, 0, acc)
            else
              let
                val loLeft = if c = 0 then 1 else Array.sub (Array.sub (grid, r), c - 1)
                val loTop = if r = 0 then 1 else Array.sub (Array.sub (grid, r - 1), c) + 1
                val lo = Int.max (loLeft, loTop)
                val colRemainingBelow = Vector.sub (conjVec, c) - 1 - r
                val hi = k - colRemainingBelow
                fun loopV (v, a) =
                  if v > hi then a
                  else
                    (Array.update (Array.sub (grid, r), c, v);
                     loopV (v + 1, dfs (r, c + 1, a)))
              in
                loopV (lo, acc)
              end
        in
          List.rev (dfs (0, 0, []))
        end
    end

  (* ---- Robinson-Schensted-Knuth correspondence ---- *)

  fun requireStraightSsy (oper : string, t : t) : unit =
    if isSkew t then
      MathError.raiseError (MathError.Domain, oper, "tableau must be straight (non-skew)")
    else if not (isSemistandard t) then
      MathError.raiseError (MathError.Domain, oper, "tableau must be semistandard")
    else ()

  fun rowInsertRaw (rs : int list list, x : int) : int list list * (int * int) =
    let
      (* Insert v into row: replace leftmost y > v, or append v at end. *)
      fun insertInRow ([], v, idx, revPrefix) =
            (List.rev (v :: revPrefix), NONE, idx)
        | insertInRow (y :: ys, v, idx, revPrefix) =
            if y > v then
              (List.revAppend (revPrefix, v :: ys), SOME y, idx)
            else
              insertInRow (ys, v, idx + 1, y :: revPrefix)

      fun go ([], v, r, revRows) =
            (List.rev ([v] :: revRows), (r, 0))
        | go (row :: rest, v, r, revRows) =
            let
              val (row', bumpedOpt, col) = insertInRow (row, v, 0, [])
            in
              case bumpedOpt of
                NONE => (List.revAppend (revRows, row' :: rest), (r, col))
              | SOME bumped => go (rest, bumped, r + 1, row' :: revRows)
            end
    in
      go (rs, x, 0, [])
    end

  fun rowInsert (t as T {rows = rs, ...}, x : int) : t * (int * int) =
    let
      val () = requireStraightSsy ("Tableau.rowInsert", t)
      val () =
        if x <= 0 then
          MathError.raiseError (MathError.Domain, "Tableau.rowInsert", "inserted entry must be > 0")
        else ()
      val (rs', pos) = rowInsertRaw (rs, x)
      val outer' = List.map List.length rs'
    in
      (T {outer = outer', inner = [], rows = rs'}, pos)
    end

  fun rowExtractRaw (rs : int list list, r : int, c : int) : int list list * int =
    let
      val rowArr = Array.fromList (List.map Vector.fromList rs)
      val nRows = Array.length rowArr
      val targetRow = Array.sub (rowArr, r)
      val startVal = Vector.sub (targetRow, c)
      (* Remove last element of row r *)
      val () = Array.update (rowArr, r, Vector.tabulate (c, fn i => Vector.sub (targetRow, i)))
      (* Bump upward from row r - 1 down to 0: replace rightmost entry strictly less than v *)
      fun bumpUp (rowIdx : int, v : int) : int =
        if rowIdx < 0 then v
        else
          let
            val rowV = Array.sub (rowArr, rowIdx)
            val len = Vector.length rowV
            fun findRight j =
              if j < 0 then
                MathError.raiseError (MathError.Domain, "Tableau.rowExtract", "invalid tableau structure")
              else if Vector.sub (rowV, j) < v then j
              else findRight (j - 1)
            val pos = findRight (len - 1)
            val bumped = Vector.sub (rowV, pos)
            val rowV' = Vector.tabulate (len, fn i => if i = pos then v else Vector.sub (rowV, i))
          in
            Array.update (rowArr, rowIdx, rowV');
            bumpUp (rowIdx - 1, bumped)
          end
      val extracted = bumpUp (r - 1, startVal)
      fun collect (i, acc) =
        if i < 0 then acc
        else
          let
            val v = Array.sub (rowArr, i)
          in
            if Vector.length v = 0 then collect (i - 1, acc)
            else collect (i - 1, List.tabulate (Vector.length v, fn j => Vector.sub (v, j)) :: acc)
          end
    in
      (collect (nRows - 1, []), extracted)
    end

  fun rowExtract (t as T {outer, rows = rs, ...}, (r, c) : int * int) : t * int =
    let
      val () = requireStraightSsy ("Tableau.rowExtract", t)
      val nRows = List.length outer
      val () =
        if r < 0 orelse r >= nRows then
          MathError.raiseError (MathError.Domain, "Tableau.rowExtract", "row out of bounds")
        else ()
      val rowLen = List.nth (outer, r)
      val nextLen = if r + 1 < nRows then List.nth (outer, r + 1) else 0
      val () =
        if c <> rowLen - 1 orelse rowLen <= nextLen then
          MathError.raiseError (MathError.Domain, "Tableau.rowExtract", "cell is not an outer corner")
        else ()
      val (rs', x) = rowExtractRaw (rs, r, c)
      val outer' = List.map List.length rs'
    in
      (T {outer = outer', inner = [], rows = rs'}, x)
    end

  fun appendAtRow (rs : int list list, targetRow : int, v : int) : int list list =
    let
      fun go ([], 0) = [[v]]
        | go (row :: rest, 0) = (row @ [v]) :: rest
        | go (row :: rest, r) = row :: go (rest, r - 1)
        | go ([], _) =
            MathError.raiseError (MathError.Domain, "Tableau.rsk", "internal recording row out of range")
    in
      go (rs, targetRow)
    end

  fun rsk (w : word) : t * t =
    let
      val () = validatePosEntries ("Tableau.rsk", w)
      fun go ([], _, pRows, qRows) =
            let
              val sh = List.map List.length pRows
            in
              (T {outer = sh, inner = [], rows = pRows},
               T {outer = sh, inner = [], rows = qRows})
            end
        | go (x :: xs, step, pRows, qRows) =
            let
              val (pRows', (r, _)) = rowInsertRaw (pRows, x)
              val qRows' = appendAtRow (qRows, r, step)
            in
              go (xs, step + 1, pRows', qRows')
            end
    in
      go (w, 1, [], [])
    end

  fun findLastInQ (qRows : int list list) : (int * int * int) option =
    (* Finds the largest entry u in straight SSYT Q, breaking ties by largest column index (rightmost). *)
    let
      fun scanRow (_, [], _, best) = best
        | scanRow (r, x :: xs, c, best) =
            let
              val best' =
                case best of
                  NONE => SOME (x, r, c)
                | SOME (bu, _, bc) =>
                    if x > bu orelse (x = bu andalso c > bc) then SOME (x, r, c)
                    else best
            in
              scanRow (r, xs, c + 1, best')
            end
      fun scanAll (_, [], best) = best
        | scanAll (r, row :: rest, best) = scanAll (r + 1, rest, scanRow (r, row, 0, best))
    in
      scanAll (0, qRows, NONE)
    end

  fun removeCornerFromRows (rs : int list list, targetR : int) : int list list =
    let
      fun dropLast [] = []
        | dropLast [_] = []
        | dropLast (x :: xs) = x :: dropLast xs
      fun go (_, []) = []
        | go (r, row :: rest) =
            if r = targetR then
              let
                val row' = dropLast row
              in
                if List.null row' then rest else row' :: rest
              end
            else row :: go (r + 1, rest)
    in
      go (0, rs)
    end

  fun rskInverse (p : t, q : t) : word =
    let
      val () = requireStraightSsy ("Tableau.rskInverse", p)
      val () =
        if isSkew q orelse not (isStandard q) then
          MathError.raiseError (MathError.Domain, "Tableau.rskInverse", "Q must be a straight standard tableau")
        else if shape p <> shape q then
          MathError.raiseError (MathError.Domain, "Tableau.rskInverse", "P and Q must have the same shape")
        else ()
      fun go (pRows, qRows, acc) =
        case findLastInQ qRows of
          NONE => acc
        | SOME (_, r, c) =>
            let
              val (pRows', x) = rowExtractRaw (pRows, r, c)
              val qRows' = removeCornerFromRows (qRows, r)
            in
              go (pRows', qRows', x :: acc)
            end
    in
      go (rows p, rows q, [])
    end

  fun rskBiword (pairs : (int * int) list) : t * t =
    let
      val () =
        List.app
          (fn (u, v) =>
            if u <= 0 orelse v <= 0 then
              MathError.raiseError (MathError.Domain, "Tableau.rskBiword", "biword entries must be > 0")
            else ())
          pairs
      fun cmpPair ((u1, v1), (u2, v2)) =
        case Int.compare (u1, u2) of
          EQUAL => Int.compare (v1, v2)
        | ord => ord
      val sorted = ListSort.sort cmpPair pairs
      fun go ([], pRows, qRows) =
            let
              val sh = List.map List.length pRows
            in
              (T {outer = sh, inner = [], rows = pRows},
               T {outer = sh, inner = [], rows = qRows})
            end
        | go ((u, v) :: rest, pRows, qRows) =
            let
              val (pRows', (r, _)) = rowInsertRaw (pRows, v)
              val qRows' = appendAtRow (qRows, r, u)
            in
              go (rest, pRows', qRows')
            end
    in
      go (sorted, [], [])
    end

  fun rskBiwordInverse (p : t, q : t) : (int * int) list =
    let
      val () = requireStraightSsy ("Tableau.rskBiwordInverse", p)
      val () = requireStraightSsy ("Tableau.rskBiwordInverse", q)
      val () =
        if shape p <> shape q then
          MathError.raiseError (MathError.Domain, "Tableau.rskBiwordInverse", "P and Q must have the same shape")
        else ()
      fun go (pRows, qRows, acc) =
        case findLastInQ qRows of
          NONE => acc
        | SOME (u, r, c) =>
            let
              val (pRows', v) = rowExtractRaw (pRows, r, c)
              val qRows' = removeCornerFromRows (qRows, r)
            in
              go (pRows', qRows', (u, v) :: acc)
            end
    in
      go (rows p, rows q, [])
    end

  (* ---- Jeu de Taquin, Schutzenberger evacuation, and plactic monoid ---- *)

  fun jeuDeTaquin (t as T {outer, inner, rows = rs}, (r0, c0) : int * int) : t =
    let
      val () =
        if not (isSemistandard t) then
          MathError.raiseError (MathError.Domain, "Tableau.jeuDeTaquin", "tableau must be semistandard")
        else ()
      val nInner = List.length inner
      val () =
        if r0 < 0 orelse r0 >= nInner then
          MathError.raiseError (MathError.Domain, "Tableau.jeuDeTaquin", "cell is not an inner corner")
        else ()
      val inR0 = List.nth (inner, r0)
      val inNext = if r0 + 1 < nInner then List.nth (inner, r0 + 1) else 0
      val () =
        if c0 <> inR0 - 1 orelse inNext > c0 then
          MathError.raiseError (MathError.Domain, "Tableau.jeuDeTaquin", "cell is not an inner corner")
        else ()
      val nRows = List.length outer
      val maxCols = case outer of [] => 0 | m :: _ => m
      val outArr = Array.fromList outer
      val inArr = Array.tabulate (nRows, fn r => innerAt (inner, r))
      val grid = Array.tabulate (nRows, fn _ => Array.array (maxCols, 0))
      val () =
        let
          fun fillRows (_, []) = ()
            | fillRows (r, row :: rest) =
                let
                  val off = Array.sub (inArr, r)
                  val gRow = Array.sub (grid, r)
                  fun fillCols (_, []) = ()
                    | fillCols (c, v :: vs) = (Array.update (gRow, c, v); fillCols (c + 1, vs))
                in
                  fillCols (off, row);
                  fillRows (r + 1, rest)
                end
        in
          fillRows (0, rs)
        end
      (* Remove (r0, c0) from inner shape *)
      val () = Array.update (inArr, r0, c0)
      fun slide (hr : int, hc : int) : unit =
        let
          val hasRight = hc + 1 < Array.sub (outArr, hr)
          val hasDown =
            hr + 1 < nRows andalso hc >= Array.sub (inArr, hr + 1) andalso hc < Array.sub (outArr, hr + 1)
        in
          case (hasRight, hasDown) of
            (false, false) =>
              Array.update (outArr, hr, Array.sub (outArr, hr) - 1)
          | (true, false) =>
              let
                val v = Array.sub (Array.sub (grid, hr), hc + 1)
              in
                Array.update (Array.sub (grid, hr), hc, v);
                slide (hr, hc + 1)
              end
          | (false, true) =>
              let
                val v = Array.sub (Array.sub (grid, hr + 1), hc)
              in
                Array.update (Array.sub (grid, hr), hc, v);
                slide (hr + 1, hc)
              end
          | (true, true) =>
              let
                val vRight = Array.sub (Array.sub (grid, hr), hc + 1)
                val vDown = Array.sub (Array.sub (grid, hr + 1), hc)
              in
                if vRight < vDown then
                  (Array.update (Array.sub (grid, hr), hc, vRight);
                   slide (hr, hc + 1))
                else
                  (Array.update (Array.sub (grid, hr), hc, vDown);
                   slide (hr + 1, hc))
              end
        end
      val () = slide (r0, c0)
      val outerRaw = List.tabulate (nRows, fn r => Array.sub (outArr, r))
      val outer' = stripTrailingZeros outerRaw
      val innerRaw = List.tabulate (nRows, fn r => Array.sub (inArr, r))
      val inner' = stripTrailingZeros innerRaw
      val nRows' = List.length outer'
      val rows' =
        List.tabulate (nRows', fn r =>
          let
            val off = Array.sub (inArr, r)
            val out = Array.sub (outArr, r)
            val gRow = Array.sub (grid, r)
          in
            List.tabulate (out - off, fn i => Array.sub (gRow, off + i))
          end)
    in
      T {outer = outer', inner = inner', rows = rows'}
    end

  fun rectify (t : t) : t =
    let
      val () =
        if not (isSemistandard t) then
          MathError.raiseError (MathError.Domain, "Tableau.rectify", "tableau must be semistandard")
        else ()
      fun go (cur as T {inner, ...}) =
        case inner of
          [] => cur
        | _ =>
            let
              (* Bottom-most inner row always has an inner corner at its right end! *)
              val r = List.length inner - 1
              val c = List.nth (inner, r) - 1
            in
              go (jeuDeTaquin (cur, (r, c)))
            end
    in
      go t
    end

  fun benderKnuth (k : int, t as T {outer, inner, rows = rs}) : t =
    if List.null outer then empty
    else
      let
        val nRows = List.length outer
        val maxCols = case outer of [] => 0 | m :: _ => m
        val outArr = Array.fromList outer
        val inArr = Array.tabulate (nRows, fn r => innerAt (inner, r))
        val grid = Array.tabulate (nRows, fn _ => Array.array (maxCols, 0))
        val () =
          let
            fun fillRows (_, []) = ()
              | fillRows (r, row :: rest) =
                  let
                    val off = Array.sub (inArr, r)
                    val gRow = Array.sub (grid, r)
                    fun fillCols (_, []) = ()
                      | fillCols (c, v :: vs) = (Array.update (gRow, c, v); fillCols (c + 1, vs))
                  in
                    fillCols (off, row);
                    fillRows (r + 1, rest)
                  end
          in
            fillRows (0, rs)
          end
        fun hasCell (r, c) =
          r >= 0 andalso r < nRows andalso c >= Array.sub (inArr, r) andalso c < Array.sub (outArr, r)
        fun isFrozen (r, c, v) =
          if v = k then
            hasCell (r + 1, c) andalso Array.sub (Array.sub (grid, r + 1), c) = k + 1
          else if v = k + 1 then
            hasCell (r - 1, c) andalso Array.sub (Array.sub (grid, r - 1), c) = k
          else false
        val newRows =
          List.tabulate (nRows, fn r =>
            let
              val off = Array.sub (inArr, r)
              val out = Array.sub (outArr, r)
              val gRow = Array.sub (grid, r)
              fun countFree (c, freeK, freeK1, firstFreeOpt) =
                if c >= out then (freeK, freeK1, firstFreeOpt)
                else
                  let
                    val v = Array.sub (gRow, c)
                  in
                    if v = k andalso not (isFrozen (r, c, v)) then
                      countFree (c + 1, freeK + 1, freeK1,
                        case firstFreeOpt of NONE => SOME c | s => s)
                    else if v = k + 1 andalso not (isFrozen (r, c, v)) then
                      countFree (c + 1, freeK, freeK1 + 1,
                        case firstFreeOpt of NONE => SOME c | s => s)
                    else countFree (c + 1, freeK, freeK1, firstFreeOpt)
                  end
              val (freeK, freeK1, firstOpt) = countFree (off, 0, 0, NONE)
            in
              case firstOpt of
                NONE => List.tabulate (out - off, fn i => Array.sub (gRow, off + i))
              | SOME startC =>
                  let
                    val total = freeK + freeK1
                  in
                    List.tabulate (out - off, fn i =>
                      let
                        val c = off + i
                      in
                        if c < startC orelse c >= startC + total then Array.sub (gRow, c)
                        else if c < startC + freeK1 then k
                        else k + 1
                      end)
                  end
            end)
      in
        T {outer = outer, inner = inner, rows = newRows}
      end

  fun minMaxEntry (T {rows = rs, ...}) : (int * int) option =
    List.foldl
      (fn (row, acc) =>
        List.foldl
          (fn (x, NONE) => SOME (x, x)
            | (x, SOME (lo, hi)) => SOME (Int.min (lo, x), Int.max (hi, x)))
          acc
          row)
      NONE
      rs

  fun promotion (t : t) : t =
    let
      val () =
        if not (isSemistandard t) then
          MathError.raiseError (MathError.Domain, "Tableau.promotion", "tableau must be semistandard")
        else ()
    in
      case minMaxEntry t of
        NONE => t
      | SOME (lo, hi) =>
          let
            fun loop (k, cur) =
              if k >= hi then cur
              else loop (k + 1, benderKnuth (k, cur))
          in
            if lo >= hi then t else loop (lo, t)
          end
    end

  fun evacuation (t : t) : t =
    let
      val () =
        if not (isSemistandard t) then
          MathError.raiseError (MathError.Domain, "Tableau.evacuation", "tableau must be semistandard")
        else ()
    in
      case minMaxEntry t of
        NONE => t
      | SOME (lo, hi) =>
          let
            fun applyPrefix (top, cur) =
              let
                fun innerLoop (k, acc) =
                  if k > top then acc
                  else innerLoop (k + 1, benderKnuth (k, acc))
              in
                innerLoop (lo, cur)
              end
            fun outerLoop (top, cur) =
              if top < lo then cur
              else outerLoop (top - 1, applyPrefix (top, cur))
          in
            if lo >= hi then t else outerLoop (hi - 1, t)
          end
    end

  fun dualEvacuation (t : t) : t =
    let
      val () =
        if not (isSemistandard t) then
          MathError.raiseError (MathError.Domain, "Tableau.dualEvacuation", "tableau must be semistandard")
        else ()
    in
      case minMaxEntry t of
        NONE => t
      | SOME (lo, hi) =>
          let
            fun applySuffix (bot, cur) =
              let
                fun innerLoop (k, acc) =
                  if k < bot then acc
                  else innerLoop (k - 1, benderKnuth (k, acc))
              in
                innerLoop (hi - 1, cur)
              end
            fun outerLoop (bot, cur) =
              if bot >= hi then cur
              else outerLoop (bot + 1, applySuffix (bot, cur))
          in
            if lo >= hi then t else outerLoop (lo, t)
          end
    end

  fun knuthEquivalent (u : word, v : word) : bool =
    let
      val () = validatePosEntries ("Tableau.knuthEquivalent", u)
      val () = validatePosEntries ("Tableau.knuthEquivalent", v)
    in
      #1 (rsk u) = #1 (rsk v)
    end

  fun placticProduct (t1 : t, t2 : t) : t =
    let
      val () = requireStraightSsy ("Tableau.placticProduct", t1)
      val () = requireStraightSsy ("Tableau.placticProduct", t2)
      val w2 = readingWord t2
      val rs' = List.foldl (fn (x, rs) => #1 (rowInsertRaw (rs, x))) (rows t1) w2
      val outer' = List.map List.length rs'
    in
      T {outer = outer', inner = [], rows = rs'}
    end
end
