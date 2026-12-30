(* Representations of symmetric and alternating groups (`H101`): partitions,
   standard Young tableaux, Young's natural, seminormal, and orthogonal forms
   for Specht modules `S^lambda`, Murnaghan-Nakayama characters, branching,
   Littlewood-Richardson and Kronecker coefficients, and exact splitting of
   self-conjugate partitions to `A_n`.

   Pure SML '97 with zero primitives, zero FFI, zero top-level open, and zero
   module-level mutable state.

   Implements: SYM_REP *)

structure SymRep :> SYM_REP =
struct
  (* ---- Types ---- *)

  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  type partition = int list
  type tableau = int list list

  datatype young_form =
      NaturalForm
    | SeminormalForm
    | OrthogonalForm

  type 'k specht_rep = {
    n : int,
    partition : partition,
    form : young_form,
    dim : int,
    tableaux : tableau vector,
    adjacentTranspositions : 'k MatCtx.mat vector,
    evalPerm : Perm.t -> 'k MatCtx.mat
  }

  type quad_val = {
    radicand : IntInf.int,
    ratPart : Rational.t,
    sqrtPart : Rational.t
  }

  type alt_rep_result = {
    n : int,
    partition : partition,
    isSplit : bool,
    closure : Rational.t AlgClosure.closure,
    reps : {dim : int, evalPerm : Perm.t -> Rational.t AlgClosure.elt MatCtx.mat} list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small internal helpers ---- *)

  fun sortDescInt (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x >= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun sortAscInt (xs : int list) : int list =
    let
      fun ins (x, []) = [x]
        | ins (x, y :: ys) = if x <= y then x :: y :: ys else y :: ins (x, ys)
    in
      List.foldl ins [] xs
    end

  fun listCompare (cmp : 'a * 'a -> order) (xs : 'a list, ys : 'a list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _ :: _) => LESS
    | (_ :: _, []) => GREATER
    | (x :: xt, y :: yt) =>
        (case cmp (x, y) of
           EQUAL => listCompare cmp (xt, yt)
         | ord => ord)

  (* ---- Partitions and hook lengths ---- *)

  fun isPartition (lambda : partition) : bool =
    let
      fun check ([], _) = true
        | check (x :: xs, prevOpt) =
            x > 0 andalso
            (case prevOpt of
               NONE => true
             | SOME p => x <= p) andalso
            check (xs, SOME x)
    in
      check (lambda, NONE)
    end

  fun checkPartition (oper : string, lambda : partition) : unit =
    if isPartition lambda then ()
    else MathError.raiseError (MathError.Domain, oper,
      "partition must be weakly decreasing with strictly positive parts")

  fun partitionWeight (lambda : partition) : int =
    List.foldl op+ 0 lambda

  fun conjugatePartition (lambda : partition) : partition =
    let
      val () = checkPartition ("SymRep.conjugatePartition", lambda)
    in
      case lambda of
        [] => []
      | p1 :: _ =>
          let
            fun countAt (col : int) : int =
              List.foldl (fn (r, acc) => if r >= col then acc + 1 else acc) 0 lambda
            fun build (col, acc) =
              if col > p1 then List.rev acc
              else build (col + 1, countAt col :: acc)
          in
            build (1, [])
          end
    end

  fun isSelfConjugate (lambda : partition) : bool =
    isPartition lambda andalso lambda = conjugatePartition lambda

  fun partitions (n : int) : partition list =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "SymRep.partitions",
        "partition weight must be >= 0")
    else
      let
        fun gen (rem : int, maxPart : int) : partition list =
          if rem = 0 then [[]]
          else
            let
              val top = Int.min (rem, maxPart)
              fun loop (k, accRev) =
                if k < 1 then List.concat (List.rev accRev)
                else
                  let val sub = List.map (fn p => k :: p) (gen (rem - k, k))
                  in loop (k - 1, sub :: accRev) end
            in
              loop (top, [])
            end
      in
        gen (n, n)
      end

  fun hookLengths (lambda : partition) : int list list =
    let
      val () = checkPartition ("SymRep.hookLengths", lambda)
      val colLens = Vector.fromList (conjugatePartition lambda)
      fun buildRow (r : int, len : int) : int list =
        List.tabulate (len, fn c => (len - c) + (Vector.sub (colLens, c) - r) - 1)
      fun go ([], _, acc) = List.rev acc
        | go (len :: rest, r, acc) = go (rest, r + 1, buildRow (r, len) :: acc)
    in
      go (lambda, 0, [])
    end

  fun hookLengthDimension (lambda : partition) : IntInf.int =
    let
      val () = checkPartition ("SymRep.hookLengthDimension", lambda)
      val n = partitionWeight lambda
      val hooks = hookLengths lambda
      val prodHooks =
        List.foldl (fn (row, acc) =>
          List.foldl (fn (h, a) => IntInf.* (a, IntInf.fromInt h)) acc row) oneI hooks
    in
      IntInf.quot (Comb.factorial n, prodHooks)
    end

  (* ---- Standard Young tableaux in last-letter order ---- *)

  (* Build all SYTs of shape `lambda` in last-letter order:
     for the largest differing letter `k`, `T < U` iff `k` lies in a lower row
     (larger row index) in `T` than in `U`. Placing `n` at removable corners
     from bottom row up to top row produces exact last-letter order directly. *)
  fun standardTableaux (bdg : budget) (lambda : partition) : tableau vector =
    let
      val () = checkPartition ("SymRep.standardTableaux", lambda)
      val dimInf = hookLengthDimension lambda
      val maxDimInf = IntInf.fromInt (#maxAlgDim bdg)
      val () =
        if IntInf.> (dimInf, maxDimInf) then
          MathError.raiseError (MathError.Budget, "SymRep.standardTableaux",
            "Specht module dimension exceeds budget maxAlgDim")
        else ()
      val n = partitionWeight lambda
      val numRows = List.length lambda
      val shapeArr = Vector.fromList lambda

      fun removableRows (sh : int vector) : int list =
        let
          val m = Vector.length sh
          fun go (r, acc) =
            if r < 0 then List.rev acc
            else
              let
                val lenR = Vector.sub (sh, r)
                val lenNext = if r + 1 < m then Vector.sub (sh, r + 1) else 0
              in
                if lenR > 0 andalso lenR > lenNext then go (r - 1, r :: acc)
                else go (r - 1, acc)
              end
        in
          go (m - 1, [])
        end

      fun decRow (sh : int vector, row : int) : int vector =
        Vector.tabulate (Vector.length sh, fn r =>
          if r = row then Vector.sub (sh, r) - 1 else Vector.sub (sh, r))

      fun appendToRow (tab : int list vector, row : int, v : int) : int list vector =
        Vector.tabulate (Vector.length tab, fn r =>
          if r = row then Vector.sub (tab, r) @ [v] else Vector.sub (tab, r))

      fun gen (k : int, sh : int vector) : int list vector list =
        if k = 0 then [Vector.tabulate (numRows, fn _ => [])]
        else
          let
            (* removableRows already lists rows from bottom (largest) to top (smallest) *)
            val corners = removableRows sh
          in
            List.concat (List.map (fn r =>
              let
                val subTabs = gen (k - 1, decRow (sh, r))
              in
                List.map (fn t => appendToRow (t, r, k)) subTabs
              end) corners)
          end
    in
      if n = 0 then Vector.fromList [[]]
      else
        let
          val raw = gen (n, shapeArr)
          fun toTableau (tv : int list vector) : tableau =
            List.tabulate (numRows, fn r => Vector.sub (tv, r))
        in
          Vector.fromList (List.map toTableau raw)
        end
    end

  fun findPosInTableau (tab : tableau, x : int) : (int * int) option =
    let
      fun searchRow ([], _, _) = NONE
        | searchRow (v :: vs, r, c) =
            if v = x then SOME (r, c) else searchRow (vs, r, c + 1)
      fun searchRows ([], _) = NONE
        | searchRows (row :: rs, r) =
            (case searchRow (row, r, 0) of
               SOME pos => SOME pos
             | NONE => searchRows (rs, r + 1))
    in
      searchRows (tab, 0)
    end

  fun axialDistance (tab : tableau, a : int, b : int) : int =
    case (findPosInTableau (tab, a), findPosInTableau (tab, b)) of
      (SOME (ra, ca), SOME (rb, cb)) => (cb - rb) - (ca - ra)
    | _ =>
        MathError.raiseError (MathError.Domain, "SymRep.axialDistance",
          "requested entries not found in tableau")

  (* Build 1-based position lookup `(row, col)` array for entries `1..n` of `tab`. *)
  fun tableauPosVec (n : int, tab : tableau) : (int * int) vector =
    let
      val arr = Array.array (n + 1, (~1, ~1))
      fun fillRows ([], _) = ()
        | fillRows (row :: rs, r) =
            let
              fun fillCols ([], _) = ()
                | fillCols (v :: vs, c) =
                    (if v >= 1 andalso v <= n then Array.update (arr, v, (r, c)) else ();
                     fillCols (vs, c + 1))
            in
              fillCols (row, 0);
              fillRows (rs, r + 1)
            end
      val () = fillRows (tab, 0)
    in
      Vector.tabulate (n + 1, fn i => Array.sub (arr, i))
    end

  fun swapInTableau (tab : tableau, a : int, b : int) : tableau =
    List.map (fn row =>
      List.map (fn v => if v = a then b else if v = b then a else v) row) tab

  fun transposeTableau (tab : tableau) : tableau =
    case tab of
      [] => []
    | firstRow :: _ =>
        let
          val numCols = List.length firstRow
          val rowVecs = Vector.fromList (List.map Vector.fromList tab)
          val numRows = Vector.length rowVecs
          fun colAt c =
            let
              fun go (r, acc) =
                if r >= numRows then List.rev acc
                else
                  let val rv = Vector.sub (rowVecs, r)
                  in if c < Vector.length rv then go (r + 1, Vector.sub (rv, c) :: acc)
                     else List.rev acc
                  end
            in
              go (0, [])
            end
        in
          List.tabulate (numCols, colAt)
        end

  fun compareTableau (t1 : tableau, t2 : tableau) : order =
    listCompare (listCompare Int.compare) (t1, t2)

  (* ---- Balanced BST map (pure immutable) for memoization and tableau indexing ---- *)

  datatype ('k, 'v) bst =
      Empty
    | Node of int * ('k, 'v) bst * 'k * 'v * ('k, 'v) bst

  fun bstHeight Empty = 0
    | bstHeight (Node (h, _, _, _, _)) = h

  fun bstNode (l, k, v, r) =
    Node (1 + Int.max (bstHeight l, bstHeight r), l, k, v, r)

  fun bstBalance (l, k, v, r) =
    let
      val hl = bstHeight l
      val hr = bstHeight r
    in
      if hl > hr + 1 then
        (case l of
           Node (_, ll, lk, lv, lr) =>
             if bstHeight ll >= bstHeight lr then
               bstNode (ll, lk, lv, bstNode (lr, k, v, r))
             else
               (case lr of
                  Node (_, lrl, lrk, lrv, lrr) =>
                    bstNode (bstNode (ll, lk, lv, lrl), lrk, lrv, bstNode (lrr, k, v, r))
                | Empty => bstNode (l, k, v, r))
         | Empty => bstNode (l, k, v, r))
      else if hr > hl + 1 then
        (case r of
           Node (_, rl, rk, rv, rr) =>
             if bstHeight rr >= bstHeight rl then
               bstNode (bstNode (l, k, v, rl), rk, rv, rr)
             else
               (case rl of
                  Node (_, rll, rlk, rlv, rlr) =>
                    bstNode (bstNode (l, k, v, rll), rlk, rlv, bstNode (rlr, rk, rv, rr))
                | Empty => bstNode (l, k, v, r))
         | Empty => bstNode (l, k, v, r))
      else bstNode (l, k, v, r)
    end

  fun bstLookup (_ : 'k * 'k -> order) (Empty, _ : 'k) : 'v option = NONE
    | bstLookup cmp (Node (_, l, k, v, r), key) =
        (case cmp (key, k) of
           EQUAL => SOME v
         | LESS => bstLookup cmp (l, key)
         | GREATER => bstLookup cmp (r, key))

  fun bstInsert (cmp : 'k * 'k -> order) (Empty, key, v) = bstNode (Empty, key, v, Empty)
    | bstInsert cmp (Node (_, l, k, ov, r), key, v) =
        (case cmp (key, k) of
           EQUAL => bstNode (l, key, v, r)
         | LESS => bstBalance (bstInsert cmp (l, key, v), k, ov, r)
         | GREATER => bstBalance (l, k, ov, bstInsert cmp (r, key, v)))

  fun bstDeleteMin (Node (_, Empty, k, v, r)) = (k, v, r)
    | bstDeleteMin (Node (_, l, k, v, r)) =
        let val (mk, mv, l') = bstDeleteMin l
        in (mk, mv, bstBalance (l', k, v, r)) end
    | bstDeleteMin Empty =
        MathError.raiseError (MathError.Domain, "SymRep.bstDeleteMin", "empty tree")

  fun bstDelete (cmp : 'k * 'k -> order) (Empty, _) = Empty
    | bstDelete cmp (Node (_, l, k, v, r), key) =
        (case cmp (key, k) of
           LESS => bstBalance (bstDelete cmp (l, key), k, v, r)
         | GREATER => bstBalance (l, k, v, bstDelete cmp (r, key))
         | EQUAL =>
             (case (l, r) of
                (Empty, _) => r
              | (_, Empty) => l
              | _ =>
                  let val (mk, mv, r') = bstDeleteMin r
                  in bstBalance (l, mk, mv, r') end))

  fun bstFoldl (f : 'k * 'v * 'a -> 'a) (acc : 'a) (Empty) = acc
    | bstFoldl f acc (Node (_, l, k, v, r)) =
        bstFoldl f (f (k, v, bstFoldl f acc l)) r

  fun buildTableauIndex (tabs : tableau vector) : (tableau, int) bst =
    let
      val len = Vector.length tabs
      fun go (i, t) =
        if i >= len then t
        else go (i + 1, bstInsert compareTableau (t, Vector.sub (tabs, i), i))
    in
      go (0, Empty)
    end

  (* ---- Murnaghan-Nakayama via beta-numbers (with pure immutable memo tree) ---- *)

  fun partitionToBeta (lambda : partition) : int list =
    let
      val m = List.length lambda
      fun go ([], _, acc) = List.rev acc
        | go (p :: ps, i, acc) = go (ps, i + 1, (p + m - 1 - i) :: acc)
    in
      go (lambda, 0, [])
    end

  fun betaToPartition (beta : int list) : partition =
    let
      val m = List.length beta
      fun go ([], _, acc) = List.rev acc
        | go (b :: bs, i, acc) =
            let val p = b - (m - 1 - i)
            in if p > 0 then go (bs, i + 1, p :: acc) else go (bs, i + 1, acc) end
    in
      go (beta, 0, [])
    end

  (* Remove all rim hooks of length `r` from `lambda`, returning `(sign, reducedLambda)` pairs. *)
  fun removeRimHooks (lambda : partition, r : int) : (int * partition) list =
    let
      val beta = partitionToBeta lambda
      fun contains (x, []) = false
        | contains (x, y :: ys) = x = y orelse contains (x, ys)
      fun removeOne (x, []) = []
        | removeOne (x, y :: ys) = if x = y then ys else y :: removeOne (x, ys)
      fun insertDesc (x, []) = [x]
        | insertDesc (x, y :: ys) = if x > y then x :: y :: ys else y :: insertDesc (x, ys)
      fun countBetween (hi, lo, xs) =
        List.foldl (fn (y, acc) => if y < hi andalso y > lo then acc + 1 else acc) 0 xs
      fun tryEach ([], acc) = List.rev acc
        | tryEach (b :: rest, acc) =
            let val nb = b - r
            in
              if nb >= 0 andalso not (contains (nb, beta)) then
                let
                  val legs = countBetween (b, nb, beta)
                  val sgn = if legs mod 2 = 0 then 1 else ~1
                  val newBeta = insertDesc (nb, removeOne (b, beta))
                  val redLam = betaToPartition newBeta
                in
                  tryEach (rest, (sgn, redLam) :: acc)
                end
              else tryEach (rest, acc)
            end
    in
      tryEach (beta, [])
    end

  fun comparePartPair ((a1, b1) : partition * partition, (a2, b2) : partition * partition) : order =
    case listCompare Int.compare (a1, a2) of
      EQUAL => listCompare Int.compare (b1, b2)
    | ord => ord

  fun murnaghanNakayamaMemo (memo0 : (partition * partition, IntInf.int) bst,
                             lambda : partition, mu : partition)
      : (partition * partition, IntInf.int) bst * IntInf.int =
    case mu of
      [] => (memo0, if List.null lambda then oneI else zeroI)
    | [r] =>
        (* Single hook: nonzero iff lambda is a hook [a, 1, ..., 1] of weight r *)
        (case lambda of
           [] => (memo0, zeroI)
         | a :: rest =>
             if List.all (fn x => x = 1) rest then
               let val legs = List.length rest
               in (memo0, if legs mod 2 = 0 then oneI else IntInf.~ oneI) end
             else (memo0, zeroI))
    | r :: restMu =>
        (case bstLookup comparePartPair (memo0, (lambda, mu)) of
           SOME v => (memo0, v)
         | NONE =>
             let
               val hooks = removeRimHooks (lambda, r)
               fun sumHooks ([], mAcc, total) = (mAcc, total)
                 | sumHooks ((sgn, redLam) :: hs, mAcc, total) =
                     let
                       val (mNext, subVal) = murnaghanNakayamaMemo (mAcc, redLam, restMu)
                       val contrib = if sgn = 1 then subVal else IntInf.~ subVal
                     in
                       sumHooks (hs, mNext, IntInf.+ (total, contrib))
                     end
               val (memo1, ans) = sumHooks (hooks, memo0, zeroI)
             in
               (bstInsert comparePartPair (memo1, (lambda, mu), ans), ans)
             end)

  fun murnaghanNakayama (lambda : partition, mu : partition) : IntInf.int =
    let
      val () = checkPartition ("SymRep.murnaghanNakayama", lambda)
      val () = checkPartition ("SymRep.murnaghanNakayama", mu)
      val () =
        if partitionWeight lambda <> partitionWeight mu then
          MathError.raiseError (MathError.Domain, "SymRep.murnaghanNakayama",
            "partitions must have the same weight")
        else ()
    in
      #2 (murnaghanNakayamaMemo (Empty, lambda, mu))
    end

  fun cycleTypeOfPerm (p : Perm.t) : partition =
    sortDescInt (List.map List.length (Perm.cycles p))

  fun characterOfPerm (lambda : partition, p : Perm.t) : IntInf.int =
    let
      val () = checkPartition ("SymRep.characterOfPerm", lambda)
      val n = partitionWeight lambda
      val () =
        if Perm.degree p <> n then
          MathError.raiseError (MathError.DimensionMismatch, "SymRep.characterOfPerm",
            "permutation degree does not match partition weight")
        else ()
    in
      murnaghanNakayama (lambda, cycleTypeOfPerm p)
    end

  fun symmetricCharacterTable (bdg : budget) (n : int) : {partitions : partition vector, table : IntMat.t} =
    let
      val () =
        if n < 0 then
          MathError.raiseError (MathError.Domain, "SymRep.symmetricCharacterTable",
            "symmetric group degree must be >= 0")
        else ()
      val parts = partitions n
      val numParts = List.length parts
      val () =
        if numParts > #maxAlgDim bdg orelse numParts > #maxMatrixDim (#math bdg) then
          MathError.raiseError (MathError.Budget, "SymRep.symmetricCharacterTable",
            "partition count exceeds budget")
        else ()
      val partVec = Vector.fromList parts
      fun fillRows (i, memo, rowsRev) =
        if i >= numParts then IntMat.fromRows (Vector.fromList (List.rev rowsRev))
        else
          let
            val lam = Vector.sub (partVec, i)
            fun fillCols (j, mAcc, colsRev) =
              if j >= numParts then (mAcc, Vector.fromList (List.rev colsRev))
              else
                let
                  val mu = Vector.sub (partVec, j)
                  val (mNext, v) = murnaghanNakayamaMemo (mAcc, lam, mu)
                in
                  fillCols (j + 1, mNext, v :: colsRev)
                end
            val (memoNext, rowVec) = fillCols (0, memo, [])
          in
            fillRows (i + 1, memoNext, rowVec :: rowsRev)
          end
      val tbl = fillRows (0, Empty, [])
    in
      {partitions = partVec, table = tbl}
    end

  (* ---- Branching rules ---- *)

  fun branchingDown (lambda : partition) : partition list =
    let
      val () = checkPartition ("SymRep.branchingDown", lambda)
      val vec = Vector.fromList lambda
      val m = Vector.length vec
      fun decAt idx =
        let
          fun build (i, acc) =
            if i < 0 then acc
            else
              let val v = if i = idx then Vector.sub (vec, i) - 1 else Vector.sub (vec, i)
              in if v > 0 then build (i - 1, v :: acc) else build (i - 1, acc) end
        in
          build (m - 1, [])
        end
      (* Decrement from bottom-most removable corner upward to emit reverse-lex order *)
      fun collect (i, acc) =
        if i < 0 then List.rev acc
        else
          let
            val cur = Vector.sub (vec, i)
            val next = if i + 1 < m then Vector.sub (vec, i + 1) else 0
          in
            if cur > next then collect (i - 1, decAt i :: acc)
            else collect (i - 1, acc)
          end
    in
      collect (m - 1, [])
    end

  fun branchingUp (lambda : partition) : partition list =
    let
      val () = checkPartition ("SymRep.branchingUp", lambda)
      val vec = Vector.fromList lambda
      val m = Vector.length vec
      fun incAt idx =
        List.tabulate (m, fn i => if i = idx then Vector.sub (vec, i) + 1 else Vector.sub (vec, i))
      fun collect (i, acc) =
        if i >= m then List.rev ((lambda @ [1]) :: acc)
        else
          let
            val cur = Vector.sub (vec, i)
            val canInc = (i = 0) orelse (cur < Vector.sub (vec, i - 1))
          in
            if canInc then collect (i + 1, incAt i :: acc)
            else collect (i + 1, acc)
          end
    in
      collect (0, [])
    end

  (* ---- Littlewood-Richardson coefficients via Yamanouchi skew tableaux ---- *)

  fun littlewoodRichardson (bdg : budget) (lambda : partition, mu : partition, nu : partition) : IntInf.int =
    let
      val () = checkPartition ("SymRep.littlewoodRichardson", lambda)
      val () = checkPartition ("SymRep.littlewoodRichardson", mu)
      val () = checkPartition ("SymRep.littlewoodRichardson", nu)
      val wLam = partitionWeight lambda
      val wMu = partitionWeight mu
      val wNu = partitionWeight nu
    in
      if wLam + wMu <> wNu then zeroI
      else if wNu = 0 then oneI
      else
        let
          (* Use symmetry c^nu_{lambda, mu} = c^nu_{mu, lambda}: place smaller content *)
          val (innerP, contentP) = if wMu <= wLam then (lambda, mu) else (mu, lambda)
          val nuV = Vector.fromList nu
          val numRows = Vector.length nuV
          val innerLen = List.length innerP
          val innerV = Vector.fromList innerP
          fun innerAt r = if r < innerLen then Vector.sub (innerV, r) else 0
          fun fits r =
            if r >= numRows then innerLen <= numRows
            else innerAt r <= Vector.sub (nuV, r) andalso fits (r + 1)
        in
          if not (fits 0) then zeroI
          else
            let
              (* Enumerate skew cells (r, c) in reverse reading order: row 0 right-to-left, etc. *)
              fun collectCells (r, acc) =
                if r >= numRows then List.rev acc
                else
                  let
                    val lo = innerAt r
                    val hi = Vector.sub (nuV, r)
                    fun rowCells (c, rAcc) =
                      if c < lo then rAcc
                      else rowCells (c - 1, (r, c) :: rAcc)
                  in
                    collectCells (r + 1, rowCells (hi - 1, acc))
                  end
              val cells = Vector.fromList (collectCells (0, []))
              val numCells = Vector.length cells
              val numCols = if numRows = 0 then 0 else Vector.sub (nuV, 0)
              val k = List.length contentP
              val grid = Array.array (numRows * numCols, 0)
              val rem = Array.fromList contentP
              val used = Array.array (k, 0)
              val maxSteps = Int.max (1000, #maxIters (#math bdg) * 16)

              fun gridAt (r, c) = Array.sub (grid, r * numCols + c)
              fun gridSet (r, c, v) = Array.update (grid, r * numCols + c, v)

              fun search (idx : int, stepsLeft : int, count : IntInf.int) : int * IntInf.int =
                if stepsLeft <= 0 then
                  MathError.raiseError (MathError.Budget, "SymRep.littlewoodRichardson",
                    "Littlewood-Richardson search exceeded iteration budget")
                else if idx >= numCells then
                  (stepsLeft - 1, IntInf.+ (count, oneI))
                else
                  let
                    val (r, c) = Vector.sub (cells, idx)
                    (* Upper neighbor in skew shape must have strictly smaller value *)
                    val minV =
                      if r > 0 andalso c >= innerAt (r - 1) then
                        gridAt (r - 1, c) + 1
                      else 1
                    (* Right neighbor in skew shape must have >= value *)
                    val maxV =
                      if c + 1 < Vector.sub (nuV, r) then
                        gridAt (r, c + 1)
                      else k
                    fun tryVal (v, st, cnt) =
                      if v > maxV then (st, cnt)
                      else
                        let
                          val vi = v - 1
                          val rAvail = Array.sub (rem, vi)
                          val okLattice =
                            (vi = 0) orelse (Array.sub (used, vi) < Array.sub (used, vi - 1))
                        in
                          if rAvail > 0 andalso okLattice then
                            let
                              val () = Array.update (rem, vi, rAvail - 1)
                              val () = Array.update (used, vi, Array.sub (used, vi) + 1)
                              val () = gridSet (r, c, v)
                              val (st1, cnt1) = search (idx + 1, st - 1, cnt)
                              val () = gridSet (r, c, 0)
                              val () = Array.update (used, vi, Array.sub (used, vi) - 1)
                              val () = Array.update (rem, vi, rAvail)
                            in
                              tryVal (v + 1, st1, cnt1)
                            end
                          else tryVal (v + 1, st, cnt)
                        end
                  in
                    tryVal (minV, stepsLeft, count)
                  end
            in
              #2 (search (0, maxSteps, zeroI))
            end
        end
    end

  (* ---- Kronecker coefficients via exact character inner product ---- *)

  fun centralizerSize (rho : partition) : IntInf.int =
    let
      fun go ([], cur, mult, acc) =
            if mult = 0 then acc
            else
              let
                fun powI (b, e, a) = if e <= 0 then a else powI (b, e - 1, IntInf.* (a, b))
                val factor = IntInf.* (powI (IntInf.fromInt cur, mult, oneI), Comb.factorial mult)
              in
                IntInf.* (acc, factor)
              end
        | go (x :: xs, cur, mult, acc) =
            if x = cur then go (xs, cur, mult + 1, acc)
            else
              let
                val acc' =
                  if mult = 0 then acc
                  else
                    let
                      fun powI (b, e, a) = if e <= 0 then a else powI (b, e - 1, IntInf.* (a, b))
                      val factor = IntInf.* (powI (IntInf.fromInt cur, mult, oneI), Comb.factorial mult)
                    in
                      IntInf.* (acc, factor)
                    end
              in
                go (xs, x, 1, acc')
              end
    in
      go (rho, ~1, 0, oneI)
    end

  fun kroneckerCoeff (bdg : budget) (lambda : partition, mu : partition, nu : partition) : IntInf.int =
    let
      val () = checkPartition ("SymRep.kroneckerCoeff", lambda)
      val () = checkPartition ("SymRep.kroneckerCoeff", mu)
      val () = checkPartition ("SymRep.kroneckerCoeff", nu)
      val n = partitionWeight lambda
      val () =
        if partitionWeight mu <> n orelse partitionWeight nu <> n then
          MathError.raiseError (MathError.Domain, "SymRep.kroneckerCoeff",
            "all three partitions must have the same weight")
        else ()
      val classes = partitions n
      val () =
        if List.length classes > #maxAlgDim bdg then
          MathError.raiseError (MathError.Budget, "SymRep.kroneckerCoeff",
            "conjugacy class count exceeds budget")
        else ()
      val nFact = Comb.factorial n
      fun sumClasses ([], _, acc) = acc
        | sumClasses (rho :: rs, memo, acc) =
            let
              val (m1, c1) = murnaghanNakayamaMemo (memo, lambda, rho)
            in
              if c1 = zeroI then sumClasses (rs, m1, acc)
              else
                let val (m2, c2) = murnaghanNakayamaMemo (m1, mu, rho)
                in
                  if c2 = zeroI then sumClasses (rs, m2, acc)
                  else
                    let
                      val (m3, c3) = murnaghanNakayamaMemo (m2, nu, rho)
                      val classSz = IntInf.quot (nFact, centralizerSize rho)
                      val term = IntInf.* (classSz, IntInf.* (c1, IntInf.* (c2, c3)))
                    in
                      sumClasses (rs, m3, IntInf.+ (acc, term))
                    end
                end
            end
    in
      IntInf.quot (sumClasses (classes, Empty, zeroI), nFact)
    end

  (* ---- Permutation decomposition into adjacent transpositions (right-action) ---- *)

  (* Decompose `p in S_n` into a list `[i_1, ..., i_k]` (0-based indices in `0..n-2`
     representing `s_{i+1} = (i+1, i+2)`) such that under Rune's right-action
     `Perm.compose`, `p = s_{i_1+1} * s_{i_2+1} * ... * s_{i_k+1}`.
     Left-multiplying `p` by `s_r` swaps positions `r` and `r+1` in the image
     vector `[1^p, ..., n^p]`; bubble-sorting `[1^p, ..., n^p]` to `[1, ..., n]`
     applies `s_{r_k} * ... * s_{r_1} * p = id`, hence `p = s_{r_1} * ... * s_{r_k}`. *)
  fun permToAdjacentWord (p : Perm.t) : int list =
    let
      val imgs = Perm.toImages p
      val n = Vector.length imgs
      val arr = Array.tabulate (n, fn i => Vector.sub (imgs, i))
      fun bubble (pass : int, accRev : int list) : int list =
        if pass >= n then List.rev accRev
        else
          let
            fun sweep (j : int, aRev : int list, swapped : bool) : int list * bool =
              if j >= n - 1 - pass then (aRev, swapped)
              else
                let
                  val x = Array.sub (arr, j)
                  val y = Array.sub (arr, j + 1)
                in
                  if x > y then
                    (Array.update (arr, j, y);
                     Array.update (arr, j + 1, x);
                     sweep (j + 1, j :: aRev, true))
                  else sweep (j + 1, aRev, swapped)
                end
            val (aRev', swapped) = sweep (0, accRev, false)
          in
            if swapped then bubble (pass + 1, aRev') else List.rev aRev'
          end
    in
      bubble (0, [])
    end

  (* ---- Generic matrix helpers over any RingCtx.ring_ctx ---- *)

  fun matIdentity (rCtx : 'k RingCtx.ring_ctx) (d : int) : 'k MatCtx.mat =
    let
      val z = #zero rCtx
      val o1 = #one rCtx
    in
      Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j => if i = j then o1 else z))
    end

  fun matMul (rCtx : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : 'k MatCtx.mat =
    let
      val m = Vector.length a
    in
      if m = 0 then a
      else
        let
          val k = Vector.length (Vector.sub (a, 0))
          val n = if Vector.length b = 0 then 0 else Vector.length (Vector.sub (b, 0))
          val z = #zero rCtx
          val add = #add rCtx
          val mul = #mul rCtx
          val isZero = #isZero rCtx
        in
          Vector.tabulate (m, fn i =>
            let val rowA = Vector.sub (a, i)
            in
              Vector.tabulate (n, fn j =>
                let
                  fun dot (t, acc) =
                    if t >= k then acc
                    else
                      let val aij = Vector.sub (rowA, t)
                      in
                        if isZero aij then dot (t + 1, acc)
                        else
                          let val btj = Vector.sub (Vector.sub (b, t), j)
                          in
                            if isZero btj then dot (t + 1, acc)
                            else dot (t + 1, add (acc, mul (aij, btj)))
                          end
                      end
                in
                  dot (0, z)
                end)
            end)
        end
    end

  fun matEqual (rCtx : 'k RingCtx.ring_ctx) (a : 'k MatCtx.mat, b : 'k MatCtx.mat) : bool =
    let
      val eq = #equal rCtx
      val m = Vector.length a
    in
      m = Vector.length b andalso
      let
        fun checkRow i =
          if i >= m then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val n = Vector.length ra
              fun checkCol j =
                if j >= n then true
                else eq (Vector.sub (ra, j), Vector.sub (rb, j)) andalso checkCol (j + 1)
            in
              n = Vector.length rb andalso checkCol 0 andalso checkRow (i + 1)
            end
      in
        checkRow 0
      end
    end

  fun makeEvalPerm (rCtx : 'k RingCtx.ring_ctx, n : int, dim : int,
                    gens : 'k MatCtx.mat vector) : Perm.t -> 'k MatCtx.mat =
    let
      val idMat = matIdentity rCtx dim
    in
      fn p =>
        let
          val () =
            if Perm.degree p <> n then
              MathError.raiseError (MathError.DimensionMismatch, "SymRep.evalPerm",
                "permutation degree does not match representation degree")
            else ()
          val word = permToAdjacentWord p
        in
          List.foldl (fn (idx, acc) => matMul rCtx (acc, Vector.sub (gens, idx))) idMat word
        end
    end

  (* ---- Young's Natural Form over Z via Garnir Straightening ---- *)

  fun countInversions (xs : int list) : int =
    let
      fun countPair (_, [], acc) = acc
        | countPair (x, y :: ys, acc) =
            countPair (x, ys, if x > y then acc + 1 else acc)
      fun go ([], acc) = acc
        | go (x :: xs, acc) = go (xs, countPair (x, xs, acc))
    in
      go (xs, 0)
    end

  fun paritySign (invs : int) : int = if invs mod 2 = 0 then 1 else ~1

  (* Sort every column of `tab` strictly ascending, returning `(colSign, colSortedTab)`. *)
  fun sortColumnsWithSign (tab : tableau) : int * tableau =
    case tab of
      [] => (1, [])
    | firstRow :: _ =>
        let
          val numRows = List.length tab
          val numCols = List.length firstRow
          val rowLens = Vector.fromList (List.map List.length tab)
          val cols = transposeTableau tab
          fun processCols ([], sgnAcc, sortedRev) = (sgnAcc, List.rev sortedRev)
            | processCols (col :: cs, sgnAcc, sortedRev) =
                let
                  val invs = countInversions col
                  val sgn' = if invs mod 2 = 0 then sgnAcc else ~sgnAcc
                in
                  processCols (cs, sgn', sortAscInt col :: sortedRev)
                end
          val (totalSgn, sortedCols) = processCols (cols, 1, [])
          val colVecs = Vector.fromList (List.map Vector.fromList sortedCols)
          val outTab =
            List.tabulate (numRows, fn r =>
              List.tabulate (Vector.sub (rowLens, r), fn c =>
                Vector.sub (Vector.sub (colVecs, c), r)))
          val _ = numCols
        in
          (totalSgn, outTab)
        end

  (* Find first row descent `(r, c)` with `tab(r, c) > tab(r, c+1)`, or `NONE` if row-standard. *)
  fun findRowDescent (tab : tableau) : (int * int) option =
    let
      fun scanRow (r, c, x :: y :: rest) =
            if x > y then SOME (r, c) else scanRow (r, c + 1, y :: rest)
        | scanRow (_, _, _) = NONE
      fun scanRows (_, []) = NONE
        | scanRows (r, row :: rs) =
            (case scanRow (r, 0, row) of
               SOME pos => SOME pos
             | NONE => scanRows (r + 1, rs))
    in
      scanRows (0, tab)
    end

  (* Column-index weight `W(T) = sum_{r, c} c * T(r, c)`: invariant under column
     sorting and strictly increases under every Garnir replacement step. *)
  fun columnWeight (tab : tableau) : int =
    let
      fun sumRow (c, [], acc) = acc
        | sumRow (c, x :: xs, acc) = sumRow (c + 1, xs, acc + c * x)
    in
      List.foldl (fn (row, acc) => sumRow (0, row, acc)) 0 tab
    end

  (* Enumerate all `(A', B')` partitions of sorted list `u` where `|A'| = pSize`. *)
  fun splitSubsets (u : int list, pSize : int) : (int list * int list) list =
    if pSize = 0 then [([], u)]
    else
      case u of
        [] => []
      | x :: xs =>
          let
            val withX =
              List.map (fn (a, b) => (x :: a, b)) (splitSubsets (xs, pSize - 1))
            val withoutX =
              if List.length xs >= pSize then
                List.map (fn (a, b) => (a, x :: b)) (splitSubsets (xs, pSize))
              else []
          in
            withX @ withoutX
          end

  (* Apply one Garnir relation at descent `(r, c)` of column-sorted `tab`, returning
     `[(coeffSign, colSortedNewTab)]` summing to `e_tab`. *)
  fun garnirExpand (tab : tableau, r : int, c : int) : (int * tableau) list =
    let
      val rowVecs = Vector.fromList (List.map Vector.fromList tab)
      val numRows = Vector.length rowVecs
      fun cellAt (ri, ci) = Vector.sub (Vector.sub (rowVecs, ri), ci)
      fun colLen ci =
        let
          fun go ri =
            if ri >= numRows then numRows
            else if ci < Vector.length (Vector.sub (rowVecs, ri)) then go (ri + 1)
            else ri
        in
          go 0
        end
      val lenC = colLen c
      (* A = col c from row r down to lenC - 1 *)
      val aList = List.tabulate (lenC - r, fn k => cellAt (r + k, c))
      (* B = col c+1 from row 0 down to row r *)
      val bList = List.tabulate (r + 1, fn k => cellAt (k, c + 1))
      val pSize = List.length aList
      val uSorted = sortAscInt (aList @ bList)
      val sgn0 = paritySign (countInversions (aList @ bList))

      fun buildReplaced (aNew : int list, bNew : int list) : tableau =
        let
          val aV = Vector.fromList aNew
          val bV = Vector.fromList bNew
        in
          List.tabulate (numRows, fn ri =>
            let val rv = Vector.sub (rowVecs, ri)
            in
              List.tabulate (Vector.length rv, fn ci =>
                if ci = c andalso ri >= r then Vector.sub (aV, ri - r)
                else if ci = c + 1 andalso ri <= r then Vector.sub (bV, ri)
                else Vector.sub (rv, ci))
            end)
        end

      val allParts = splitSubsets (uSorted, pSize)
      fun collect ([], acc) = acc
        | collect ((a', b') :: rest, acc) =
            if a' = aList andalso b' = bList then collect (rest, acc)
            else
              let
                val sgn1 = paritySign (countInversions (a' @ b'))
                val piSgn = sgn0 * sgn1
                val rawTab = buildReplaced (a', b')
                val (colSgn, sortedTab) = sortColumnsWithSign rawTab
                (* e_T = - sum_{(A',B') <> (A,B)} sgn(pi) * e_{T . pi} *)
                val totalSgn = ~(piSgn * colSgn)
              in
                collect (rest, (totalSgn, sortedTab) :: acc)
              end
    in
      collect (allParts, [])
    end

  fun compareWeightedTableau ((w1, t1) : int * tableau, (w2, t2) : int * tableau) : order =
    case Int.compare (w1, w2) of
      EQUAL => compareTableau (t1, t2)
    | ord => ord

  (* Straighten `e_rawTab` into an exact integer coordinate vector over `SYT(lambda)`
     using minimum-weight coalescing Garnir straightening (guaranteed termination). *)
  fun straightenPolytabloid (dim : int, tabIdx : (tableau, int) bst, rawTab : tableau)
      : IntInf.int vector =
    let
      val (initSgn, initTab) = sortColumnsWithSign rawTab
      val outArr = Array.array (dim, zeroI)

      fun addToStd (t : tableau, c : IntInf.int) : unit =
        case bstLookup compareTableau (tabIdx, t) of
          SOME idx => Array.update (outArr, idx, IntInf.+ (Array.sub (outArr, idx), c))
        | NONE =>
            MathError.raiseError (MathError.Domain, "SymRep.straightenPolytabloid",
              "standard tableau missing from index")

      fun addTerm (pq : (int * tableau, IntInf.int) bst, t : tableau, c : IntInf.int)
          : (int * tableau, IntInf.int) bst =
        if c = zeroI then pq
        else
          case findRowDescent t of
            NONE => (addToStd (t, c); pq)
          | SOME _ =>
              let
                val key = (columnWeight t, t)
                val nextC =
                  case bstLookup compareWeightedTableau (pq, key) of
                    NONE => c
                  | SOME oldC => IntInf.+ (oldC, c)
              in
                if nextC = zeroI then bstDelete compareWeightedTableau (pq, key)
                else bstInsert compareWeightedTableau (pq, key, nextC)
              end

      fun drain Empty = ()
        | drain pq =
            let
              val ((_, t), c, pqRest) = bstDeleteMin pq
            in
              case findRowDescent t of
                NONE => (addToStd (t, c); drain pqRest)
              | SOME (r, col) =>
                  let
                    val terms = garnirExpand (t, r, col)
                    val pqNext =
                      List.foldl (fn ((sgn, t'), acc) =>
                        let val sc = if sgn = 1 then c else IntInf.~ c
                        in addTerm (acc, t', sc) end) pqRest terms
                  in
                    drain pqNext
                  end
            end

      val initPq = addTerm (Empty, initTab, IntInf.fromInt initSgn)
      val () = drain initPq
    in
      Vector.tabulate (dim, fn i => Array.sub (outArr, i))
    end

  fun youngNatural (bdg : budget) (lambda : partition) : IntInf.int specht_rep =
    let
      val tabs = standardTableaux bdg lambda
      val n = partitionWeight lambda
      val dim = Vector.length tabs
      val tabIdx = buildTableauIndex tabs
      val numGens = Int.max (0, n - 1)

      fun buildGen (idx : int) : IntInf.int MatCtx.mat =
        let
          val a = idx + 1
          val b = idx + 2
        in
          Vector.tabulate (dim, fn r =>
            let
              val t = Vector.sub (tabs, r)
              val swapped = swapInTableau (t, a, b)
            in
              straightenPolytabloid (dim, tabIdx, swapped)
            end)
        end

      val gens = Vector.tabulate (numGens, buildGen)
    in
      {
        n = n,
        partition = lambda,
        form = NaturalForm,
        dim = dim,
        tableaux = tabs,
        adjacentTranspositions = gens,
        evalPerm = makeEvalPerm (RingCtx.intRingCtx, n, dim, gens)
      }
    end

  fun spechtOverField (bdg : budget) (ctx : 'k RingCtx.field_ctx, lambda : partition) : 'k specht_rep =
    let
      val natRep = youngNatural bdg lambda
      val rCtx = #ring ctx
      val mapInt = #fromInt rCtx
      val gens =
        Vector.map (fn mat =>
          Vector.map (fn row => Vector.map mapInt row) mat) (#adjacentTranspositions natRep)
    in
      {
        n = #n natRep,
        partition = lambda,
        form = NaturalForm,
        dim = #dim natRep,
        tableaux = #tableaux natRep,
        adjacentTranspositions = gens,
        evalPerm = makeEvalPerm (rCtx, #n natRep, #dim natRep, gens)
      }
    end

  (* ---- Young's Seminormal Form over Q ---- *)

  fun youngSeminormal (bdg : budget) (lambda : partition) : Rational.t specht_rep =
    let
      val tabs = standardTableaux bdg lambda
      val n = partitionWeight lambda
      val dim = Vector.length tabs
      val tabIdx = buildTableauIndex tabs
      val posVecs = Vector.map (fn t => tableauPosVec (n, t)) tabs
      val numGens = Int.max (0, n - 1)
      val qRing = #ring RingCtx.ratFieldCtx

      fun buildGen (idx : int) : Rational.t MatCtx.mat =
        let
          val a = idx + 1
          val b = idx + 2
          val rows = Array.tabulate (dim, fn _ => Array.array (dim, Rational.zero))
          fun fill r =
            if r >= dim then ()
            else
              let
                val pv = Vector.sub (posVecs, r)
                val (ra, ca) = Vector.sub (pv, a)
                val (rb, cb) = Vector.sub (pv, b)
                val dist = (cb - rb) - (ca - ra)
              in
                if dist = 1 then
                  Array.update (Array.sub (rows, r), r, Rational.one)
                else if dist = ~1 then
                  Array.update (Array.sub (rows, r), r, Rational.fromInt (~1))
                else
                  let
                    val rho = Rational.make (oneI, IntInf.fromInt dist)
                    val tSwapped = swapInTableau (Vector.sub (tabs, r), a, b)
                    val r2 =
                      case bstLookup compareTableau (tabIdx, tSwapped) of
                        SOME j => j
                      | NONE =>
                          MathError.raiseError (MathError.Domain, "SymRep.youngSeminormal",
                            "swapped standard tableau not found")
                    val offDiag =
                      if ra < rb then Rational.- (Rational.one, Rational.* (rho, rho))
                      else Rational.one
                  in
                    Array.update (Array.sub (rows, r), r, rho);
                    Array.update (Array.sub (rows, r), r2, offDiag)
                  end;
                fill (r + 1)
              end
          val () = fill 0
        in
          Vector.tabulate (dim, fn r =>
            let val rowArr = Array.sub (rows, r)
            in Vector.tabulate (dim, fn c => Array.sub (rowArr, c)) end)
        end

      val gens = Vector.tabulate (numGens, buildGen)
    in
      {
        n = n,
        partition = lambda,
        form = SeminormalForm,
        dim = dim,
        tableaux = tabs,
        adjacentTranspositions = gens,
        evalPerm = makeEvalPerm (qRing, n, dim, gens)
      }
    end

  (* ---- Young's Orthogonal Form over AlgClosure ---- *)

  (* Factor positive integer `m >= 1` into `(squareRootPart, distinctOddOrTwoPrimes)`
     so `m = squareRootPart^2 * prod(primes)`. *)
  fun squareFreeFactorInt (m : int) : int * int list =
    let
      fun peel (rem, p, sqAcc, primesRev) =
        if p * p > rem then
          let val ps = if rem > 1 then rem :: primesRev else primesRev
          in (sqAcc, List.rev ps) end
        else if rem mod p = 0 then
          let
            fun divPow (x, e) =
              if x mod p = 0 then divPow (x div p, e + 1) else (x, e)
            val (rem', e) = divPow (rem, 0)
            fun powI (b, k, a) = if k <= 0 then a else powI (b, k - 1, a * b)
            val sq' = sqAcc * powI (p, e div 2, 1)
            val ps' = if e mod 2 = 1 then p :: primesRev else primesRev
          in
            peel (rem', if p = 2 then 3 else p + 2, sq', ps')
          end
        else peel (rem, if p = 2 then 3 else p + 2, sqAcc, primesRev)
    in
      peel (m, 2, 1, [])
    end

  fun algClosureRingCtx (ac : Rational.t AlgClosure.closure)
      : Rational.t AlgClosure.elt RingCtx.ring_ctx =
    {
      name = "AlgClosure(Q)",
      isCommutative = true,
      characteristic = zeroI,
      zero = AlgClosure.zero ac,
      one = AlgClosure.one ac,
      isZero = fn x => #2 (AlgClosure.isZero (ac, x)),
      equal = fn (a, b) => #2 (AlgClosure.equal (ac, a, b)),
      compare = fn (a, b) =>
        if #2 (AlgClosure.equal (ac, a, b)) then EQUAL
        else String.compare (AlgClosure.toString (ac, a), AlgClosure.toString (ac, b)),
      toString = fn x => AlgClosure.toString (ac, x),
      add = fn (a, b) => AlgClosure.add (ac, a, b),
      sub = fn (a, b) => AlgClosure.sub (ac, a, b),
      neg = fn a => AlgClosure.neg (ac, a),
      mul = fn (a, b) => AlgClosure.mul (ac, a, b),
      fromInt = fn k => AlgClosure.fromBase (ac, Rational.fromIntInf k),
      invOpt = fn x =>
        if #2 (AlgClosure.isZero (ac, x)) then NONE
        else
          (case AlgClosure.inv (ac, x) of
             AlgClosure.Resolved (_, y) => SOME y
           | AlgClosure.Split ((_, y) :: _) => SOME y
           | AlgClosure.Split [] => NONE)
    }

  (* Ensure `sqrt(p)` exists in `(ac, primeMap)` for prime `p > 0`, adjoining `x^2 - p`
     at most once per distinct prime to keep tower degree minimal and irreducible. *)
  fun ensureSqrtPrime (ac : Rational.t AlgClosure.closure,
                       pMap : (int, Rational.t AlgClosure.elt) bst,
                       p : int)
      : Rational.t AlgClosure.closure * (int, Rational.t AlgClosure.elt) bst * Rational.t AlgClosure.elt =
    case bstLookup Int.compare (pMap, p) of
      SOME rt => (ac, pMap, rt)
    | NONE =>
        let
          val poly = Vector.fromList [
            AlgClosure.fromBase (ac, Rational.fromInt (~p)),
            AlgClosure.zero ac,
            AlgClosure.one ac
          ]
          val (ac', rt) = AlgClosure.adjoinRoot (ac, poly)
        in
          (ac', bstInsert Int.compare (pMap, p, rt), rt)
        end

  (* Compute `sqrt(1 - 1/dist^2) = (sqPart / |dist|) * prod sqrt(p_i)` in `AlgClosure`. *)
  fun sqrtOneMinusInvSq (ac : Rational.t AlgClosure.closure,
                         pMap : (int, Rational.t AlgClosure.elt) bst,
                         dist : int)
      : Rational.t AlgClosure.closure * (int, Rational.t AlgClosure.elt) bst * Rational.t AlgClosure.elt =
    let
      val ad = Int.abs dist
      val num = ad * ad - 1
      val (sqPart, primes) = squareFreeFactorInt num
      val ratFactor = Rational.make (IntInf.fromInt sqPart, IntInf.fromInt ad)
      fun mulPrimes ([], curAc, curMap, acc) = (curAc, curMap, acc)
        | mulPrimes (p :: ps, curAc, curMap, acc) =
            let val (ac1, map1, rtp) = ensureSqrtPrime (curAc, curMap, p)
            in mulPrimes (ps, ac1, map1, AlgClosure.mul (ac1, acc, rtp)) end
    in
      mulPrimes (primes, ac, pMap, AlgClosure.fromBase (ac, ratFactor))
    end

  fun youngOrthogonal (bdg : budget) (ac0 : Rational.t AlgClosure.closure, lambda : partition)
      : Rational.t AlgClosure.closure * Rational.t AlgClosure.elt specht_rep =
    let
      val tabs = standardTableaux bdg lambda
      val n = partitionWeight lambda
      val dim = Vector.length tabs
      val tabIdx = buildTableauIndex tabs
      val posVecs = Vector.map (fn t => tableauPosVec (n, t)) tabs
      val numGens = Int.max (0, n - 1)

      (* Pre-collect all distinct `|dist| >= 2` values so every generator shares one final `ac`. *)
      fun collectDists (idx, curAc, curMap, dMap) =
        if idx >= numGens then (curAc, dMap)
        else
          let
            val a = idx + 1
            val b = idx + 2
            fun scanRow (r, cAc, cMap, cDMap) =
              if r >= dim then (cAc, cMap, cDMap)
              else
                let
                  val pv = Vector.sub (posVecs, r)
                  val (ra, ca) = Vector.sub (pv, a)
                  val (rb, cb) = Vector.sub (pv, b)
                  val dist = Int.abs ((cb - rb) - (ca - ra))
                in
                  if dist <= 1 then scanRow (r + 1, cAc, cMap, cDMap)
                  else
                    case bstLookup Int.compare (cDMap, dist) of
                      SOME _ => scanRow (r + 1, cAc, cMap, cDMap)
                    | NONE =>
                        let
                          val (ac1, map1, sVal) = sqrtOneMinusInvSq (cAc, cMap, dist)
                          val dMap1 = bstInsert Int.compare (cDMap, dist, sVal)
                        in
                          scanRow (r + 1, ac1, map1, dMap1)
                        end
                end
            val (acNext, mapNext, dMapNext) = scanRow (0, curAc, curMap, dMap)
          in
            collectDists (idx + 1, acNext, mapNext, dMapNext)
          end

      val (acFinal, distMap) = collectDists (0, ac0, Empty, Empty)
      val zAc = AlgClosure.zero acFinal
      val oneAc = AlgClosure.one acFinal
      val negOneAc = AlgClosure.fromBase (acFinal, Rational.fromInt (~1))
      val acRing = algClosureRingCtx acFinal

      fun buildGen (idx : int) : Rational.t AlgClosure.elt MatCtx.mat =
        let
          val a = idx + 1
          val b = idx + 2
          val rows = Array.tabulate (dim, fn _ => Array.array (dim, zAc))
          fun fill r =
            if r >= dim then ()
            else
              let
                val pv = Vector.sub (posVecs, r)
                val (ra, ca) = Vector.sub (pv, a)
                val (rb, cb) = Vector.sub (pv, b)
                val dist = (cb - rb) - (ca - ra)
              in
                if dist = 1 then
                  Array.update (Array.sub (rows, r), r, oneAc)
                else if dist = ~1 then
                  Array.update (Array.sub (rows, r), r, negOneAc)
                else
                  let
                    val rho = AlgClosure.fromBase (acFinal, Rational.make (oneI, IntInf.fromInt dist))
                    val tSwapped = swapInTableau (Vector.sub (tabs, r), a, b)
                    val r2 =
                      case bstLookup compareTableau (tabIdx, tSwapped) of
                        SOME j => j
                      | NONE =>
                          MathError.raiseError (MathError.Domain, "SymRep.youngOrthogonal",
                            "swapped standard tableau not found")
                    val offVal =
                      case bstLookup Int.compare (distMap, Int.abs dist) of
                        SOME v => v
                      | NONE => zAc
                  in
                    Array.update (Array.sub (rows, r), r, rho);
                    Array.update (Array.sub (rows, r), r2, offVal)
                  end;
                fill (r + 1)
              end
          val () = fill 0
        in
          Vector.tabulate (dim, fn r =>
            let val rowArr = Array.sub (rows, r)
            in Vector.tabulate (dim, fn c => Array.sub (rowArr, c)) end)
        end

      val gens = Vector.tabulate (numGens, buildGen)
    in
      (acFinal, {
        n = n,
        partition = lambda,
        form = OrthogonalForm,
        dim = dim,
        tableaux = tabs,
        adjacentTranspositions = gens,
        evalPerm = makeEvalPerm (acRing, n, dim, gens)
      })
    end

  (* ---- Coxeter relation verifier ---- *)

  fun verifySymmetricRelations (rCtx : 'k RingCtx.ring_ctx) (rep : 'k specht_rep) : bool =
    let
      val n = #n rep
      val dim = #dim rep
      val gens = #adjacentTranspositions rep
      val m = Vector.length gens
      val expectedM = Int.max (0, n - 1)
    in
      m = expectedM andalso dim >= 0 andalso
      let
        val idMat = matIdentity rCtx dim
        fun validShape mat =
          Vector.length mat = dim andalso
          Vector.all (fn row => Vector.length row = dim) mat

        fun checkShapes i =
          if i >= m then true
          else validShape (Vector.sub (gens, i)) andalso checkShapes (i + 1)

        fun checkInvolution i =
          if i >= m then true
          else
            let val gi = Vector.sub (gens, i)
            in matEqual rCtx (matMul rCtx (gi, gi), idMat) andalso checkInvolution (i + 1) end

        fun checkBraid i =
          if i >= m - 1 then true
          else
            let
              val gi = Vector.sub (gens, i)
              val gj = Vector.sub (gens, i + 1)
              val lhs = matMul rCtx (matMul rCtx (gi, gj), gi)
              val rhs = matMul rCtx (matMul rCtx (gj, gi), gj)
            in
              matEqual rCtx (lhs, rhs) andalso checkBraid (i + 1)
            end

        fun checkCommute (i, j) =
          if i >= m then true
          else if j >= m then checkCommute (i + 1, i + 3)
          else
            let
              val gi = Vector.sub (gens, i)
              val gj = Vector.sub (gens, j)
            in
              matEqual rCtx (matMul rCtx (gi, gj), matMul rCtx (gj, gi)) andalso
              checkCommute (i, j + 1)
            end
      in
        checkShapes 0 andalso checkInvolution 0 andalso checkBraid 0 andalso checkCommute (0, 2)
      end
    end

  (* ---- Alternating group splitting ---- *)

  fun principalDiagonalHooks (lambda : partition) : int list =
    let
      val hooks = hookLengths lambda
      fun go ([], _, acc) = List.rev acc
        | go (row :: rs, i, acc) =
            if i < List.length row then go (rs, i + 1, List.nth (row, i) :: acc)
            else List.rev acc
    in
      go (hooks, 0, [])
    end

  (* Sign of a permutation conjugating canonical `p_0 = (1..d_1)(d_1+1..)` to `p`
     where `p` has distinct odd cycle lengths `d_1 > d_2 > ... > d_k`. *)
  fun splitClassParity (p : Perm.t) : int =
    let
      val cycs = Perm.cycles p
      fun insertByLen (c, []) = [c]
        | insertByLen (c, d :: ds) =
            if List.length c >= List.length d then c :: d :: ds
            else d :: insertByLen (c, ds)
      val sortedCycs = List.foldl insertByLen [] cycs
      val flat = List.concat sortedCycs
      val g = Perm.fromImages (Vector.fromList flat)
    in
      Perm.sign g
    end

  fun altCharacterSplit (lambda : partition, p : Perm.t)
      : {isSplit : bool, plusVal : quad_val, minusVal : quad_val} =
    let
      val () = checkPartition ("SymRep.altCharacterSplit", lambda)
      val n = partitionWeight lambda
      val () =
        if Perm.degree p <> n then
          MathError.raiseError (MathError.Domain, "SymRep.altCharacterSplit",
            "permutation degree does not match partition weight")
        else if Perm.sign p <> 1 then
          MathError.raiseError (MathError.Domain, "SymRep.altCharacterSplit",
            "permutation must be even (element of A_n)")
        else ()
      val splits = isSelfConjugate lambda andalso n >= 2
    in
      if not splits then
        let
          val v = characterOfPerm (lambda, p)
          val qv = {radicand = oneI, ratPart = Rational.fromIntInf v, sqrtPart = Rational.zero}
        in
          {isSplit = false, plusVal = qv, minusVal = qv}
        end
      else
        let
          val diagHooks = principalDiagonalHooks lambda
          val ctype = cycleTypeOfPerm p
        in
          if ctype <> diagHooks then
            let
              val v = characterOfPerm (lambda, p)
              val halfV = Rational.make (v, twoI)
              val qv = {radicand = oneI, ratPart = halfV, sqrtPart = Rational.zero}
            in
              {isSplit = true, plusVal = qv, minusVal = qv}
            end
          else
            let
              val k = List.length diagHooks
              val halfDiff = (n - k) div 2
              val eps = if halfDiff mod 2 = 0 then oneI else IntInf.~ oneI
              val hookProd =
                List.foldl (fn (h, acc) => IntInf.* (acc, IntInf.fromInt h)) oneI diagHooks
              val radicand = IntInf.* (eps, hookProd)
              val s = splitClassParity p
              val ratP = Rational.make (eps, twoI)
              val plusSqrt = Rational.make (IntInf.fromInt s, twoI)
              val minusSqrt = Rational.make (IntInf.fromInt (~s), twoI)
            in
              {
                isSplit = true,
                plusVal = {radicand = radicand, ratPart = ratP, sqrtPart = plusSqrt},
                minusVal = {radicand = radicand, ratPart = ratP, sqrtPart = minusSqrt}
              }
            end
        end
    end

  (* Sign of the permutation mapping row-reading of canonical tableau `T_0` to `T`. *)
  fun tableauPermSign (tab : tableau) : int =
    let
      val flat = List.concat tab
      val p = Perm.fromImages (Vector.fromList flat)
    in
      Perm.sign p
    end

  fun altRepresentation (bdg : budget) (ac0 : Rational.t AlgClosure.closure, lambda : partition)
      : alt_rep_result =
    let
      val () = checkPartition ("SymRep.altRepresentation", lambda)
      val n = partitionWeight lambda
      val (ac1, orthRep) = youngOrthogonal bdg (ac0, lambda)
      val splits = isSelfConjugate lambda andalso n >= 2

      fun checkEvenPerm (p : Perm.t) : unit =
        if Perm.degree p <> n then
          MathError.raiseError (MathError.DimensionMismatch, "SymRep.altRepresentation",
            "permutation degree does not match representation degree")
        else if Perm.sign p <> 1 then
          MathError.raiseError (MathError.Domain, "SymRep.altRepresentation",
            "permutation must be even (element of A_n)")
        else ()
    in
      if not splits then
        {
          n = n,
          partition = lambda,
          isSplit = false,
          closure = ac1,
          reps = [{
            dim = #dim orthRep,
            evalPerm = fn p => (checkEvenPerm p; #evalPerm orthRep p)
          }]
        }
      else
        let
          (* Self-conjugate `lambda = lambda'` (`n >= 2`):
             Let `J(v_T) = sigma(T) * v_{T'}` where `sigma(T) = sgn(pi_T)`.
             Then `J * M_orth(s_i) = -M_orth(s_i) * J` for all `i`, so `J` commutes
             with `M_orth(A_n)` and `J^2 = eps * I` where `eps = (-1)^((n - k)/2)`
             with `k` = Durfee square size. Projecting onto the `+alpha` and `-alpha`
             eigenspaces of `J` (`alpha^2 = eps`) decomposes `S^lambda|_{A_n}` into
             two non-isomorphic irreps of dimension `dim / 2`. *)
          val tabs = #tableaux orthRep
          val dim = #dim orthRep
          val halfDim = dim div 2
          val tabIdx = buildTableauIndex tabs
          val diagHooks = principalDiagonalHooks lambda
          val durfeeK = List.length diagHooks
          val epsPos = ((n - durfeeK) div 2) mod 2 = 0

          (* Adjoin `i = sqrt(-1)` when `eps = -1`, else `alpha = 1`. *)
          val (ac2, alpha, alphaInv) =
            if epsPos then
              (ac1, AlgClosure.one ac1, AlgClosure.one ac1)
            else
              let
                val poly = Vector.fromList [AlgClosure.one ac1, AlgClosure.zero ac1, AlgClosure.one ac1]
                val (acNext, iElt) = AlgClosure.adjoinRoot (ac1, poly)
              in
                (acNext, iElt, AlgClosure.neg (acNext, iElt))
              end

          val acRing = algClosureRingCtx ac2
          val evalOrth = makeEvalPerm (acRing, n, dim, #adjacentTranspositions orthRep)

          (* Collect the `dim / 2` canonical pairs `(idxT, idxT', sigma(T))` with `idxT < idxT'`. *)
          fun collectPairs (i, acc) =
            if i >= dim then Vector.fromList (List.rev acc)
            else
              let
                val t = Vector.sub (tabs, i)
                val tConj = transposeTableau t
                val j =
                  case bstLookup compareTableau (tabIdx, tConj) of
                    SOME idx => idx
                  | NONE =>
                      MathError.raiseError (MathError.Domain, "SymRep.altRepresentation",
                        "conjugate tableau missing from self-conjugate basis")
              in
                if i < j then collectPairs (i + 1, (i, j, tableauPermSign t) :: acc)
                else collectPairs (i + 1, acc)
              end
          val pairs = collectPairs (0, [])

          val zAc = AlgClosure.zero ac2
          val oneAc = AlgClosure.one ac2
          val halfAc = AlgClosure.fromBase (ac2, Rational.make (oneI, twoI))
          fun scaleSign (sgn : int, x : Rational.t AlgClosure.elt) =
            if sgn = 1 then x else AlgClosure.neg (ac2, x)

          (* Build `(halfDim x dim)` projection `B` and `(dim x halfDim)` right-inverse `B*`
             for eigenspace `signChoice * alpha` (`signChoice in {+1, -1}`). *)
          fun makeBranchEval (signChoice : int) : Perm.t -> Rational.t AlgClosure.elt MatCtx.mat =
            let
              val aInvSigned = scaleSign (signChoice, alphaInv)
              val aSigned = scaleSign (signChoice, alpha)
              val bMat =
                Vector.tabulate (halfDim, fn a =>
                  let val (i, j, sigT) = Vector.sub (pairs, a)
                  in
                    Vector.tabulate (dim, fn c =>
                      if c = i then oneAc
                      else if c = j then scaleSign (sigT, aInvSigned)
                      else zAc)
                  end)
              val bStarArr = Array.tabulate (dim, fn _ => Array.array (halfDim, zAc))
              fun fillStar a =
                if a >= halfDim then ()
                else
                  let
                    val (i, j, sigT) = Vector.sub (pairs, a)
                    val jVal = AlgClosure.mul (ac2, halfAc, scaleSign (sigT, aSigned))
                  in
                    Array.update (Array.sub (bStarArr, i), a, halfAc);
                    Array.update (Array.sub (bStarArr, j), a, jVal);
                    fillStar (a + 1)
                  end
              val () = fillStar 0
              val bStar =
                Vector.tabulate (dim, fn r =>
                  let val rowArr = Array.sub (bStarArr, r)
                  in Vector.tabulate (halfDim, fn c => Array.sub (rowArr, c)) end)
            in
              fn p =>
                let
                  val () = checkEvenPerm p
                  val mP = evalOrth p
                in
                  matMul acRing (matMul acRing (bMat, mP), bStar)
                end
            end
        in
          {
            n = n,
            partition = lambda,
            isSplit = true,
            closure = ac2,
            reps = [
              {dim = halfDim, evalPerm = makeBranchEval 1},
              {dim = halfDim, evalPerm = makeBranchEval (~1)}
            ]
          }
        end
    end
end
