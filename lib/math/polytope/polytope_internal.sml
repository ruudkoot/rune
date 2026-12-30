(* Private shared exact computational geometry engine for `lib/math/polytope`:
   exact Z/Q vectors, RREF, SNF integer affine hulls, `RationalSimplex`
   redundancy elimination, Fukuda-Prodon double description, face lattices,
   and pulling triangulations. *)

structure PolytopeInternal =
struct
  structure R = Rational
  structure RS = RationalSimplex

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1

  (* ---- Integer and rational vector primitives ---- *)

  fun ivecZero (d : int) : IntInf.int vector =
    Vector.tabulate (d, fn _ => z0)

  fun ivecIsZero (v : IntInf.int vector) : bool =
    Vector.all (fn x => IntInf.compare (x, z0) = EQUAL) v

  fun ivecDot (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i = n then acc
        else go (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, z0)
    end

  fun ivecAdd (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun ivecSub (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i => IntInf.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun ivecNeg (v : IntInf.int vector) : IntInf.int vector =
    Vector.map IntInf.~ v

  fun ivecScale (c : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    Vector.map (fn x => IntInf.* (c, x)) v

  fun ivecCombine (a : IntInf.int, u : IntInf.int vector, b : IntInf.int, v : IntInf.int vector) : IntInf.int vector =
    Vector.tabulate (Vector.length u, fn i =>
      IntInf.+ (IntInf.* (a, Vector.sub (u, i)), IntInf.* (b, Vector.sub (v, i))))

  fun ivecGcd (v : IntInf.int vector) : IntInf.int =
    Vector.foldl (fn (x, g) => R.gcd (g, x)) z0 v

  fun ivecPrimitive (v : IntInf.int vector) : IntInf.int vector =
    let val g = ivecGcd v
    in
      if IntInf.compare (g, z0) = EQUAL orelse IntInf.compare (g, z1) = EQUAL then v
      else Vector.map (fn x => IntInf.quot (x, g)) v
    end

  fun ivecSignCanon (v : IntInf.int vector) : IntInf.int vector =
    let
      val n = Vector.length v
      fun findSign i =
        if i = n then 0
        else
          let val s = IntInf.sign (Vector.sub (v, i))
          in if s <> 0 then s else findSign (i + 1) end
    in
      if findSign 0 < 0 then ivecNeg v else v
    end

  fun ivecCompare (u : IntInf.int vector, v : IntInf.int vector) : order =
    let
      val nu = Vector.length u
      val nv = Vector.length v
      fun go i =
        if i = nu then EQUAL
        else
          case IntInf.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (nu, nv) of
        EQUAL => go 0
      | ord => ord
    end

  fun ivecDedup (vs : IntInf.int vector list) : IntInf.int vector list =
    let
      val sorted = ListSort.sort ivecCompare vs
      fun uniq ([], acc) = List.rev acc
        | uniq (x :: xs, []) = uniq (xs, [x])
        | uniq (x :: xs, y :: ys) =
            if ivecCompare (x, y) = EQUAL then uniq (xs, y :: ys)
            else uniq (xs, x :: y :: ys)
    in
      uniq (sorted, [])
    end

  fun ivecNonzeros (v : IntInf.int vector) : int =
    Vector.foldl (fn (x, c) => if IntInf.compare (x, z0) = EQUAL then c else c + 1) 0 v

  fun qvecZero (d : int) : R.t vector =
    Vector.tabulate (d, fn _ => R.zero)

  fun qvecIsZero (v : R.t vector) : bool =
    Vector.all R.isZero v

  fun qvecFromInt (v : IntInf.int vector) : R.t vector =
    Vector.map R.fromIntInf v

  fun qvecIsInt (v : R.t vector) : bool =
    Vector.all R.isInt v

  fun qvecToIntOpt (v : R.t vector) : IntInf.int vector option =
    if qvecIsInt v then SOME (Vector.map R.num v) else NONE

  fun qvecDot (u : R.t vector, v : R.t vector) : R.t =
    let
      val n = Vector.length u
      fun go (i, acc) =
        if i = n then acc
        else go (i + 1, R.+ (acc, R.* (Vector.sub (u, i), Vector.sub (v, i))))
    in
      go (0, R.zero)
    end

  fun qvecAdd (u : R.t vector, v : R.t vector) : R.t vector =
    Vector.tabulate (Vector.length u, fn i => R.+ (Vector.sub (u, i), Vector.sub (v, i)))

  fun qvecSub (u : R.t vector, v : R.t vector) : R.t vector =
    Vector.tabulate (Vector.length u, fn i => R.- (Vector.sub (u, i), Vector.sub (v, i)))

  fun qvecNeg (v : R.t vector) : R.t vector =
    Vector.map R.~ v

  fun qvecScale (c : R.t, v : R.t vector) : R.t vector =
    Vector.map (fn x => R.* (c, x)) v

  fun qvecClearDenom (v : R.t vector) : IntInf.int vector * IntInf.int =
    let
      val d = Vector.foldl (fn (x, l) => R.lcm (l, R.den x)) z1 v
      val iv = Vector.map (fn x => IntInf.* (R.num x, IntInf.quot (d, R.den x))) v
    in
      (iv, d)
    end

  fun qvecToPrimitiveInt (v : R.t vector) : IntInf.int vector =
    ivecPrimitive (#1 (qvecClearDenom v))

  fun qvecCompare (u : R.t vector, v : R.t vector) : order =
    let
      val nu = Vector.length u
      val nv = Vector.length v
      fun go i =
        if i = nu then EQUAL
        else
          case R.compare (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      case Int.compare (nu, nv) of
        EQUAL => go 0
      | ord => ord
    end

  fun qvecDedup (vs : R.t vector list) : R.t vector list =
    let
      val sorted = ListSort.sort qvecCompare vs
      fun uniq ([], acc) = List.rev acc
        | uniq (x :: xs, []) = uniq (xs, [x])
        | uniq (x :: xs, y :: ys) =
            if qvecCompare (x, y) = EQUAL then uniq (xs, y :: ys)
            else uniq (xs, x :: y :: ys)
    in
      uniq (sorted, [])
    end

  fun checkDim (oper : string, d : int, vLen : int) : unit =
    if d < 0 then
      MathError.raiseError (MathError.Domain, oper, "dimension must be non-negative")
    else if vLen <> d then
      MathError.raiseError
        (MathError.DimensionMismatch, oper,
         "expected vector of length " ^ Int.toString d ^ ", got " ^ Int.toString vLen)
    else ()

  fun checkQVecsDim (oper : string, d : int, vs : R.t vector list) : unit =
    (if d < 0 then MathError.raiseError (MathError.Domain, oper, "dimension must be non-negative") else ();
     List.app (fn v => checkDim (oper, d, Vector.length v)) vs)

  fun checkIVecsDim (oper : string, d : int, vs : IntInf.int vector list) : unit =
    (if d < 0 then MathError.raiseError (MathError.Domain, oper, "dimension must be non-negative") else ();
     List.app (fn v => checkDim (oper, d, Vector.length v)) vs)

  (* ---- Exact RREF and nullspace over Q ---- *)

  type rref_result = {
    rows : R.t vector list,
    pivots : int list
  }

  fun rrefQ (d : int, inputRows : R.t vector list) : rref_result =
    if d = 0 orelse List.null inputRows then {rows = [], pivots = []}
    else
      let
        val m = List.length inputRows
        val mat = Array.tabulate (m, fn i =>
          let val row = List.nth (inputRows, i)
          in Array.tabulate (d, fn j => Vector.sub (row, j)) end)

        fun swapRows (r1, r2) =
          if r1 = r2 then ()
          else
            let val tmp = Array.sub (mat, r1)
            in
              Array.update (mat, r1, Array.sub (mat, r2));
              Array.update (mat, r2, tmp)
            end

        fun findPivot (startRow, col) =
          if startRow >= m then NONE
          else if not (R.isZero (Array.sub (Array.sub (mat, startRow), col))) then SOME startRow
          else findPivot (startRow + 1, col)

        fun elim (rowIdx, col, pivAcc) =
          if rowIdx >= m orelse col >= d then (rowIdx, List.rev pivAcc)
          else
            case findPivot (rowIdx, col) of
              NONE => elim (rowIdx, col + 1, pivAcc)
            | SOME pr =>
                let
                  val () = swapRows (rowIdx, pr)
                  val prow = Array.sub (mat, rowIdx)
                  val pval = Array.sub (prow, col)
                  val invP = R.inv pval
                  fun scaleCol j =
                    if j = d then ()
                    else (Array.update (prow, j, R.* (Array.sub (prow, j), invP)); scaleCol (j + 1))
                  val () = scaleCol col
                  fun clearRow r =
                    if r = m then ()
                    else if r = rowIdx then clearRow (r + 1)
                    else
                      let
                        val cur = Array.sub (mat, r)
                        val factor = Array.sub (cur, col)
                      in
                        if R.isZero factor then clearRow (r + 1)
                        else
                          let
                            fun subCols j =
                              if j = d then ()
                              else
                                (Array.update (cur, j,
                                   R.- (Array.sub (cur, j), R.* (factor, Array.sub (prow, j))));
                                 subCols (j + 1))
                          in
                            subCols col;
                            clearRow (r + 1)
                          end
                      end
                  val () = clearRow 0
                in
                  elim (rowIdx + 1, col + 1, col :: pivAcc)
                end

        val (rank, pivs) = elim (0, 0, [])
        val outRows =
          List.tabulate (rank, fn i =>
            let val arr = Array.sub (mat, i)
            in Vector.tabulate (d, fn j => Array.sub (arr, j)) end)
      in
        {rows = outRows, pivots = pivs}
      end

  fun rrefInt (d : int, inputRows : IntInf.int vector list) : rref_result =
    rrefQ (d, List.map qvecFromInt inputRows)

  fun rrefBasisPrimitive (d : int, inputRows : IntInf.int vector list) : IntInf.int vector list =
    let val {rows, ...} = rrefInt (d, inputRows)
    in List.map (fn r => ivecSignCanon (qvecToPrimitiveInt r)) rows end

  fun nullspacePrimitive (d : int, eqRows : IntInf.int vector list) : IntInf.int vector list =
    if d = 0 then []
    else
      let
        val {rows, pivots} = rrefInt (d, eqRows)
        val isPivot = Array.array (d, false)
        val () = List.app (fn p => Array.update (isPivot, p, true)) pivots
        val pivRows = ListPair.zip (pivots, rows)
        fun freeCols (j, acc) =
          if j = d then List.rev acc
          else if Array.sub (isPivot, j) then freeCols (j + 1, acc)
          else freeCols (j + 1, j :: acc)
        val frees = freeCols (0, [])
        fun mkVec f =
          let
            val arr = Array.array (d, R.zero)
            val () = Array.update (arr, f, R.one)
            val () = List.app (fn (p, row) =>
              Array.update (arr, p, R.~ (Vector.sub (row, f)))) pivRows
          in
            ivecSignCanon (qvecToPrimitiveInt (Vector.tabulate (d, fn j => Array.sub (arr, j))))
          end
      in
        List.map mkVec frees
      end

  fun reduceModRref (rref : rref_result, v : R.t vector) : R.t vector =
    let
      val pairs = ListPair.zip (#pivots rref, #rows rref)
    in
      List.foldl
        (fn ((p, row), cur) =>
          let val coeff = Vector.sub (cur, p)
          in
            if R.isZero coeff then cur
            else Vector.tabulate (Vector.length cur, fn j =>
              R.- (Vector.sub (cur, j), R.* (coeff, Vector.sub (row, j))))
          end)
        v
        pairs
    end

  fun reduceIntModRref (rref : rref_result, v : IntInf.int vector) : IntInf.int vector =
    qvecToPrimitiveInt (reduceModRref (rref, qvecFromInt v))

  (* Solve X * A = B for a single row vector: find c in Q^m with sum c_i * rows[i] = target. *)
  fun expressInBasisQ (d : int, basis : R.t vector list, target : R.t vector) : R.t vector option =
    let
      val k = List.length basis
    in
      if k = 0 then
        if qvecIsZero target then SOME (Vector.fromList []) else NONE
      else if d = 0 then
        SOME (qvecZero k)
      else
        let
          (* Build augmented matrix [basis^T | target^T] of shape d x (k+1) *)
          val augRows =
            List.tabulate (d, fn j =>
              Vector.tabulate (k + 1, fn i =>
                if i < k then Vector.sub (List.nth (basis, i), j)
                else Vector.sub (target, j)))
          val {rows, pivots} = rrefQ (k + 1, augRows)
          val inconsistent = List.exists (fn p => p = k) pivots
        in
          if inconsistent then NONE
          else
            let
              val sol = Array.array (k, R.zero)
              val () =
                ListPair.app (fn (p, row) => Array.update (sol, p, Vector.sub (row, k))) (pivots, rows)
            in
              SOME (Vector.tabulate (k, fn i => Array.sub (sol, i)))
            end
        end
    end

  (* ---- Integer sublattice and affine hull via Smith Normal Form ---- *)

  (* Exact Z-basis for {x in Z^d : e . x = 0 for all e in eqs}. *)
  fun intKernelBasis (d : int, eqs : IntInf.int vector list) : IntInf.int vector list =
    if d = 0 then []
    else
      let
        val cleanEqs = List.filter (fn v => not (ivecIsZero v)) eqs
      in
        if List.null cleanEqs then
          List.tabulate (d, fn i =>
            Vector.tabulate (d, fn j => if i = j then z1 else z0))
        else
          let
            val mat = IntMat.fromRows (Vector.fromList cleanEqs)
            val {v = vMat, d = diag, ...} = IntMat.snfWithTransforms mat
            val r = Vector.foldl (fn (x, c) => if IntInf.compare (x, z0) = EQUAL then c else c + 1) 0 diag
            val cols = IntMat.toCols vMat
          in
            List.tabulate (d - r, fn i => Vector.sub (cols, r + i))
          end
      end

  (* Exact integer affine parametrization {x0 + sum t_j b_j : t in Z^k} of
     {x in Z^d : a_i . x = b_i}, or NONE if no integer solution exists. *)
  fun intAffineHull (d : int, eqs : (R.t vector * R.t) list)
      : {origin : IntInf.int vector, basis : IntInf.int vector list} option =
    if d = 0 then
      if List.all (fn (_, rhs) => R.isZero rhs) eqs then SOME {origin = ivecZero 0, basis = []}
      else NONE
    else
      let
        fun clearEq (a, b) =
          let
            val aug = Vector.tabulate (d + 1, fn i => if i < d then Vector.sub (a, i) else b)
            val iv = qvecToPrimitiveInt aug
            val aInt = Vector.tabulate (d, fn i => Vector.sub (iv, i))
            val bInt = Vector.sub (iv, d)
          in
            (aInt, bInt)
          end
        val intEqs = List.map clearEq eqs
        val badZero = List.exists (fn (a, b) => ivecIsZero a andalso IntInf.compare (b, z0) <> EQUAL) intEqs
        val nonZero = List.filter (fn (a, _) => not (ivecIsZero a)) intEqs
      in
        if badZero then NONE
        else if List.null nonZero then
          SOME {
            origin = ivecZero d,
            basis = List.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then z1 else z0))
          }
        else
          let
            val m = List.length nonZero
            val aMat = IntMat.fromRows (Vector.fromList (List.map #1 nonZero))
            val bVec = Vector.fromList (List.map #2 nonZero)
            val {u = uMat, v = vMat, d = diag} = IntMat.snfWithTransforms aMat
            (* c = uMat * bVec *)
            val cVec = Vector.tabulate (m, fn i =>
              let
                fun dot (j, acc) =
                  if j = m then acc
                  else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, i, j), Vector.sub (bVec, j))))
              in
                dot (0, z0)
              end)
            val diagLen = Vector.length diag
            val rank = Vector.foldl (fn (x, cnt) => if IntInf.compare (x, z0) = EQUAL then cnt else cnt + 1) 0 diag
            fun checkAndSolve (i, acc) =
              if i = m then SOME (List.rev acc)
              else
                let val ci = Vector.sub (cVec, i)
                in
                  if i < rank andalso i < diagLen then
                    let val di = Vector.sub (diag, i)
                    in
                      if IntInf.compare (IntInf.rem (ci, di), z0) <> EQUAL then NONE
                      else checkAndSolve (i + 1, IntInf.quot (ci, di) :: acc)
                    end
                  else
                    if IntInf.compare (ci, z0) <> EQUAL then NONE
                    else checkAndSolve (i + 1, acc)
                end
          in
            case checkAndSolve (0, []) of
              NONE => NONE
            | SOME zs =>
                let
                  val vCols = IntMat.toCols vMat
                  val x0 =
                    ListPair.foldl
                      (fn (zi, colIdx, acc) => ivecAdd (acc, ivecScale (zi, Vector.sub (vCols, colIdx))))
                      (ivecZero d)
                      (zs, List.tabulate (rank, fn i => i))
                  val basis = List.tabulate (d - rank, fn i => Vector.sub (vCols, rank + i))
                in
                  SOME {origin = x0, basis = basis}
                end
          end
      end

  (* ---- Bitsets (Word32.word vector, portable 32-bit chunks) ---- *)

  type bitset = Word32.word vector

  val w0 : Word32.word = 0w0
  val w1 : Word32.word = 0w1

  fun bsEmpty (nWords : int) : bitset =
    Vector.tabulate (nWords, fn _ => w0)

  fun bsAllPrefix (nWords : int, count : int) : bitset =
    Vector.tabulate (nWords, fn w =>
      let
        val lo = w * 32
        val hi = Int.min (count, lo + 32)
      in
        if lo >= count then w0
        else if hi - lo >= 32 then Word32.notb w0
        else Word32.- (Word32.<< (w1, Word.fromInt (hi - lo)), w1)
      end)

  fun bsSingleton (nWords : int, bit : int) : bitset =
    let
      val wIdx = bit div 32
      val bOff = Word.fromInt (bit mod 32)
      val mask = Word32.<< (w1, bOff)
    in
      Vector.tabulate (nWords, fn w => if w = wIdx then mask else w0)
    end

  fun bsSet (bs : bitset, bit : int) : bitset =
    let
      val wIdx = bit div 32
      val mask = Word32.<< (w1, Word.fromInt (bit mod 32))
    in
      Vector.tabulate (Vector.length bs, fn w =>
        if w = wIdx then Word32.orb (Vector.sub (bs, w), mask)
        else Vector.sub (bs, w))
    end

  fun bsTest (bs : bitset, bit : int) : bool =
    let
      val wIdx = bit div 32
      val mask = Word32.<< (w1, Word.fromInt (bit mod 32))
    in
      Word32.andb (Vector.sub (bs, wIdx), mask) <> w0
    end

  fun bsAnd (a : bitset, b : bitset) : bitset =
    Vector.tabulate (Vector.length a, fn w => Word32.andb (Vector.sub (a, w), Vector.sub (b, w)))

  fun bsOr (a : bitset, b : bitset) : bitset =
    Vector.tabulate (Vector.length a, fn w => Word32.orb (Vector.sub (a, w), Vector.sub (b, w)))

  fun bsIsSubset (sub : bitset, sup : bitset) : bool =
    let
      val n = Vector.length sub
      fun go i =
        if i = n then true
        else
          let val sw = Vector.sub (sub, i)
          in
            if Word32.andb (sw, Vector.sub (sup, i)) = sw then go (i + 1)
            else false
          end
    in
      go 0
    end

  fun bsEqual (a : bitset, b : bitset) : bool =
    let
      val n = Vector.length a
      fun go i =
        if i = n then true
        else if Vector.sub (a, i) = Vector.sub (b, i) then go (i + 1)
        else false
    in
      go 0
    end

  fun bsCompare (a : bitset, b : bitset) : order =
    let
      val n = Vector.length a
      fun go i =
        if i = n then EQUAL
        else
          case Word32.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun popcount32 (x0 : Word32.word) : int =
    let
      val x1 = Word32.- (x0, Word32.andb (Word32.>> (x0, 0w1), 0wx55555555))
      val x2 = Word32.+ (Word32.andb (x1, 0wx33333333),
                         Word32.andb (Word32.>> (x1, 0w2), 0wx33333333))
      val x3 = Word32.andb (Word32.+ (x2, Word32.>> (x2, 0w4)), 0wx0f0f0f0f)
      val x4 = Word32.+ (x3, Word32.>> (x3, 0w8))
      val x5 = Word32.+ (x4, Word32.>> (x4, 0w16))
    in
      Word32.toInt (Word32.andb (x5, 0wx3f))
    end

  fun bsPopcount (bs : bitset) : int =
    Vector.foldl (fn (w, c) => c + popcount32 w) 0 bs

  fun bsToList (bs : bitset, maxBits : int) : int list =
    let
      fun go (i, acc) =
        if i >= maxBits then List.rev acc
        else if bsTest (bs, i) then go (i + 1, i :: acc)
        else go (i + 1, acc)
    in
      go (0, [])
    end

  fun bsFromList (nWords : int, xs : int list) : bitset =
    List.foldl (fn (i, b) => bsSet (b, i)) (bsEmpty nWords) xs

  (* ---- RationalSimplex bridge and H-rep redundancy elimination ---- *)

  fun simplexBudgetOf (b : PolytopeBudget.t) : RS.budget = {
    maxPivots = Int.max (1000, #maxIters (#math b)),
    maxNodes = Int.max (100, #maxBranchNodes b),
    maxIneqs = Int.max (1000, #maxFacets b * 8)
  }

  fun vecToLin (v : R.t vector, const : R.t) : RS.lin =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then (acc, const)
        else
          let val c = Vector.sub (v, i)
          in if R.isZero c then go (i - 1, acc) else go (i - 1, (c, i) :: acc) end
    in
      go (n - 1, [])
    end

  fun ivecToLin (v : IntInf.int vector, const : R.t) : RS.lin =
    let
      val n = Vector.length v
      fun go (i, acc) =
        if i < 0 then (acc, const)
        else
          let val c = Vector.sub (v, i)
          in if IntInf.compare (c, z0) = EQUAL then go (i - 1, acc)
             else go (i - 1, (R.fromIntInf c, i) :: acc) end
    in
      go (n - 1, [])
    end

  fun makeSimplexVars (d : int) : RS.state =
    let
      val st = RS.create ()
      fun mk 0 = st
        | mk k = (ignore (RS.freshVar st); mk (k - 1))
    in
      mk d
    end

  fun wrapSimplex (oper : string) (f : unit -> 'a) : 'a =
    f ()
    handle RS.BudgetExceeded msg => MathError.raiseError (MathError.Budget, oper, msg)

  (* Prune a cone's H-representation `{x in Q^d : a . x >= 0, e . x = 0}` using
     `RationalSimplex`: extracts all implicit equations, canonicalizes modulo
     the linear hull, and eliminates every redundant inequality in O(m log m)
     LP entailment checks. *)
  fun conePruneH (budget : PolytopeBudget.t, oper : string, d : int,
                  rawIneqs : IntInf.int vector list, rawEqs : IntInf.int vector list)
      : IntInf.int vector list * IntInf.int vector list =
    if d = 0 then ([], [])
    else
      wrapSimplex oper (fn () =>
        let
          val sb = simplexBudgetOf budget
          val eqs0 = List.filter (fn v => not (ivecIsZero v)) (List.map ivecPrimitive rawEqs)
          val ineqs0 = ivecDedup (List.filter (fn v => not (ivecIsZero v)) (List.map ivecPrimitive rawIneqs))
          val st = makeSimplexVars d
          val () = List.app (fn e => ignore (RS.addConstraintWithBudget sb (st, ivecToLin (e, R.zero), RS.Eq))) eqs0
          val () = List.app (fn a => ignore (RS.addConstraintWithBudget sb (st, ivecToLin (a, R.zero), RS.Ge))) ineqs0

          (* Step 1: Detect implicit equations: a . x >= 0 is implicit eq iff a . x >= 1 is infeasible. *)
          val (impEqs, remIneqs) =
            List.foldr
              (fn (a, (es, is)) =>
                let
                  val m = RS.checkpoint st
                  val sat = RS.addConstraintWithBudget sb (st, ivecToLin (a, R.~ R.one), RS.Ge)
                    handle e => (RS.restore (st, m); raise e)
                  val () = RS.restore (st, m)
                in
                  if sat then (es, a :: is) else (a :: es, is)
                end)
              ([], [])
              ineqs0

          val allEqsRref = rrefInt (d, impEqs @ eqs0)
          val eqOut = List.map (fn r => ivecSignCanon (qvecToPrimitiveInt r)) (#rows allEqsRref)
          val canonIneqs =
            ivecDedup
              (List.filter (fn v => not (ivecIsZero v))
                (List.map (fn a => reduceIntModRref (allEqsRref, a)) remIneqs))
        in
          if List.null canonIneqs then ([], eqOut)
          else
            let
              (* Step 2: Divide-and-conquer exact redundancy elimination via RationalSimplex. *)
              val rSt = makeSimplexVars d
              val () = List.app (fn e => ignore (RS.addConstraintWithBudget sb (rSt, ivecToLin (e, R.zero), RS.Eq))) eqOut

              fun filterRed (cs : IntInf.int vector list) : IntInf.int vector list =
                case cs of
                  [] => []
                | [a] =>
                    let
                      val m = RS.checkpoint rSt
                      (* a . x >= 0 is redundant iff a . x <= -1 is infeasible *)
                      val satNeg = RS.addConstraintWithBudget sb (rSt, ivecToLin (a, R.one), RS.Le)
                        handle e => (RS.restore (rSt, m); raise e)
                      val () = RS.restore (rSt, m)
                    in
                      if satNeg then [a] else []
                    end
                | _ =>
                    let
                      val mid = List.length cs div 2
                      val left = List.take (cs, mid)
                      val right = List.drop (cs, mid)
                      val m1 = RS.checkpoint rSt
                      val () = List.app (fn a => ignore (RS.addConstraintWithBudget sb (rSt, ivecToLin (a, R.zero), RS.Ge))) left
                      val keptRight = filterRed right
                      val () = RS.restore (rSt, m1)
                      val m2 = RS.checkpoint rSt
                      val () = List.app (fn a => ignore (RS.addConstraintWithBudget sb (rSt, ivecToLin (a, R.zero), RS.Ge))) keptRight
                      val keptLeft = filterRed left
                      val () = RS.restore (rSt, m2)
                    in
                      keptLeft @ keptRight
                    end

              val minIneqs = filterRed canonIneqs
            in
              (minIneqs, eqOut)
            end
        end)

  (* ---- Fukuda-Prodon Double Description (DD) for Rational Cones ---- *)

  type cone_dd = {
    ambientDim : int,
    rays : IntInf.int vector list,
    lineality : IntInf.int vector list,
    inequalities : IntInf.int vector list,
    equations : IntInf.int vector list
  }

  (* Given cone H-rep `{x in Q^d : a . x >= 0, e . x = 0}`, computes minimal
     canonical V-rep `(rays, lineality)` and minimal canonical H-rep
     `(inequalities, equations)`. *)
  fun ddFromH (budget : PolytopeBudget.t, oper : string, d : int,
               rawIneqs : IntInf.int vector list, rawEqs : IntInf.int vector list) : cone_dd =
    let
      val () = PolytopeBudget.validate (budget, oper)
      val () = checkIVecsDim (oper, d, rawIneqs)
      val () = checkIVecsDim (oper, d, rawEqs)
    in
      if d = 0 then
        {ambientDim = 0, rays = [], lineality = [], inequalities = [], equations = []}
      else
        let
          val (minIneqs0, minEqs) = conePruneH (budget, oper, d, rawIneqs, rawEqs)
          val () = PolytopeBudget.checkFacets (budget, oper, List.length minIneqs0)
          (* Order inequalities sparsest-first for minimal intermediate ray growth. *)
          val orderedIneqs =
            ListSort.sort
              (fn (a, b) =>
                case Int.compare (ivecNonzeros a, ivecNonzeros b) of
                  EQUAL => ivecCompare (a, b)
                | ord => ord)
              minIneqs0
          val m = List.length orderedIneqs
          val nWords = Int.max (1, (m + 31) div 32)
          val initLin = nullspacePrimitive (d, minEqs)

          (* Step through inequalities maintaining exact DD pair (L, R, kEff). *)
          fun stepAll (idx : int, ineqsLeft : IntInf.int vector list,
                       lin : IntInf.int vector list,
                       rays : {vec : IntInf.int vector, zs : bitset} list,
                       kEff : int) =
            case ineqsLeft of
              [] => (lin, rays)
            | a :: rest =>
                let
                  fun splitLin ([], skipped) = NONE
                    | splitLin (l :: ls, skipped) =
                        let val dot = ivecDot (a, l)
                        in
                          if IntInf.compare (dot, z0) <> EQUAL then
                            SOME (l, dot, List.revAppend (skipped, ls))
                          else splitLin (ls, l :: skipped)
                        end
                in
                  case splitLin (lin, []) of
                    SOME (l0, dot0, otherLin) =>
                      (* Case A: reduce lineality dimension by 1 and add new extreme ray *)
                      let
                        val (lPos, s) =
                          if IntInf.sign dot0 > 0 then (l0, dot0)
                          else (ivecNeg l0, IntInf.~ dot0)
                        val lin' =
                          List.map (fn l =>
                            let val dl = ivecDot (a, l)
                            in
                              if IntInf.compare (dl, z0) = EQUAL then l
                              else ivecPrimitive (ivecCombine (s, l, IntInf.~ dl, lPos))
                            end) otherLin
                        val raysUpdated =
                          List.map (fn {vec, zs} =>
                            let
                              val dv = ivecDot (a, vec)
                              val vec' =
                                if IntInf.compare (dv, z0) = EQUAL then vec
                                else ivecPrimitive (ivecCombine (s, vec, IntInf.~ dv, lPos))
                            in
                              {vec = vec', zs = bsSet (zs, idx)}
                            end) rays
                        val newRay = {vec = ivecPrimitive lPos, zs = bsAllPrefix (nWords, idx)}
                        val rays' = newRay :: raysUpdated
                        val () = PolytopeBudget.checkVertices (budget, oper, List.length rays')
                      in
                        stepAll (idx + 1, rest, lin', rays', kEff + 1)
                      end
                  | NONE =>
                      (* Case B: inequality acts purely on pointed cone R *)
                      let
                        val rVec = Vector.fromList rays
                        val nR = Vector.length rVec
                        val zsVec = Vector.tabulate (nR, fn i => #zs (Vector.sub (rVec, i)))

                        fun classify (i, posAcc, zeroAcc, negAcc) =
                          if i = nR then (List.rev posAcc, List.rev zeroAcc, List.rev negAcc)
                          else
                            let
                              val r = Vector.sub (rVec, i)
                              val dv = ivecDot (a, #vec r)
                              val s = IntInf.sign dv
                            in
                              if s > 0 then classify (i + 1, (i, r, dv) :: posAcc, zeroAcc, negAcc)
                              else if s = 0 then classify (i + 1, posAcc, {vec = #vec r, zs = bsSet (#zs r, idx)} :: zeroAcc, negAcc)
                              else classify (i + 1, posAcc, zeroAcc, (i, r, dv) :: negAcc)
                            end
                        val (rPos, rZero, rNeg) = classify (0, [], [], [])
                      in
                        if List.null rNeg then
                          let val rays' = List.map #2 rPos @ rZero
                          in stepAll (idx + 1, rest, lin, rays', kEff) end
                        else
                          let
                            val minCommon = Int.max (0, kEff - 2)
                            val baseCount = List.length rPos + List.length rZero

                            fun isAdjacent (ip, ineg, inter) =
                              if bsPopcount inter < minCommon then false
                              else
                                let
                                  fun scan k =
                                    if k = nR then true
                                    else if k = ip orelse k = ineg then scan (k + 1)
                                    else if bsIsSubset (inter, Vector.sub (zsVec, k)) then false
                                    else scan (k + 1)
                                in
                                  scan 0
                                end

                            val (created, _) =
                              List.foldl
                                (fn ((ip, rp, dp), accPair) =>
                                  List.foldl
                                    (fn ((ineg, rn, dn), (acc, cnt)) =>
                                      let val inter = bsAnd (#zs rp, #zs rn)
                                      in
                                        if not (isAdjacent (ip, ineg, inter)) then (acc, cnt)
                                        else
                                          let
                                            val cnt' = cnt + 1
                                            val () = PolytopeBudget.checkVertices (budget, oper, baseCount + cnt')
                                            val newVec = ivecPrimitive (ivecCombine (dp, #vec rn, IntInf.~ dn, #vec rp))
                                            val newZs = bsSet (inter, idx)
                                          in
                                            ({vec = newVec, zs = newZs} :: acc, cnt')
                                          end
                                      end)
                                    accPair
                                    rNeg)
                                ([], 0)
                                rPos

                            val rays' = List.map #2 rPos @ rZero @ created
                          in
                            stepAll (idx + 1, rest, lin, rays', kEff)
                          end
                      end
                end

          val (rawLinOut, rawRaysOut) = stepAll (0, orderedIneqs, initLin, [], 0)
          val linRref = rrefInt (d, rawLinOut)
          val linOut =
            ListSort.sort ivecCompare
              (List.map (fn r => ivecSignCanon (qvecToPrimitiveInt r)) (#rows linRref))
          val raysOut =
            ivecDedup
              (List.filter (fn v => not (ivecIsZero v))
                (List.map (fn r => reduceIntModRref (linRref, #vec r)) rawRaysOut))
          val ineqsOut =
            if List.null raysOut then []
            else ListSort.sort ivecCompare minIneqs0
          val eqsOut = ListSort.sort ivecCompare minEqs
        in
          {
            ambientDim = d,
            rays = raysOut,
            lineality = linOut,
            inequalities = ineqsOut,
            equations = eqsOut
          }
        end
    end

  (* Construct canonical cone from V-representation `(rawRays, rawLin)` via exact
     polar duality: runs `ddFromH` on the dual cone `C^*`. *)
  fun ddFromV (budget : PolytopeBudget.t, oper : string, d : int,
               rawRays : IntInf.int vector list, rawLin : IntInf.int vector list) : cone_dd =
    let
      val () = PolytopeBudget.validate (budget, oper)
      val () = checkIVecsDim (oper, d, rawRays)
      val () = checkIVecsDim (oper, d, rawLin)
      val dualBudget : PolytopeBudget.t = {
        math = #math budget,
        maxVertices = #maxFacets budget,
        maxFacets = #maxVertices budget,
        maxLatticePoints = #maxLatticePoints budget,
        maxHilbertBasis = #maxHilbertBasis budget,
        maxBranchNodes = #maxBranchNodes budget
      }
      val dualCone = ddFromH (dualBudget, oper, d, rawRays, rawLin)
    in
      {
        ambientDim = d,
        rays = #inequalities dualCone,
        lineality = #equations dualCone,
        inequalities = #rays dualCone,
        equations = #lineality dualCone
      }
    end

  (* ---- Graded Face Lattice & Pulling Triangulation ---- *)

  (* Face lattice node: atom bitset (rays for cone, vertices for polytope),
     active-facet bitset, and indices of covered subfaces in the previous level. *)
  type lattice_face = {
    atoms : bitset,
    facets : bitset,
    children : int list
  }

  type face_lattice = {
    numAtoms : int,
    numFacets : int,
    atomWords : int,
    facetWords : int,
    levels : lattice_face vector vector
  }

  (* Compute the graded face lattice from exact atom-facet incidences.
     `facetAtomSets` has length `m` (one bitset per facet over `0..n-1`).
     Level 0 = empty set (dim 0 for cone, dim -1 for polytope),
     Level 1 = atoms (singletons), ..., top level = all atoms. *)
  fun computeFaceLattice (budget : PolytopeBudget.t, oper : string,
                          nAtoms : int, facetAtomSets : bitset vector) : face_lattice =
    let
      val mFacets = Vector.length facetAtomSets
      val aWords = Int.max (1, (nAtoms + 31) div 32)
      val fWords = Int.max (1, (mFacets + 31) div 32)
      val allAtoms = bsAllPrefix (aWords, nAtoms)
      val allFacets = bsAllPrefix (fWords, mFacets)
      val maxFaces = Int.max (2048, Int.max (#maxVertices budget, #maxFacets budget) * 16)

      fun closure (s : bitset) : bitset * bitset =
        let
          fun go (j, curAtoms, curFacets) =
            if j = mFacets then (curAtoms, curFacets)
            else
              let val fj = Vector.sub (facetAtomSets, j)
              in
                if bsIsSubset (s, fj) then
                  go (j + 1, bsAnd (curAtoms, fj), bsSet (curFacets, j))
                else
                  go (j + 1, curAtoms, curFacets)
              end
        in
          go (0, allAtoms, bsEmpty fWords)
        end
    in
      if nAtoms = 0 then
        {
          numAtoms = 0,
          numFacets = mFacets,
          atomWords = aWords,
          facetWords = fWords,
          levels = Vector.fromList [
            Vector.fromList [{atoms = bsEmpty aWords, facets = allFacets, children = []}]
          ]
        }
      else if nAtoms = 1 then
        let
          val (_, f0) = closure (bsSingleton (aWords, 0))
        in
          {
            numAtoms = 1,
            numFacets = mFacets,
            atomWords = aWords,
            facetWords = fWords,
            levels = Vector.fromList [
              Vector.fromList [{atoms = bsEmpty aWords, facets = allFacets, children = []}],
              Vector.fromList [{atoms = bsSingleton (aWords, 0), facets = f0, children = [0]}]
            ]
          }
        end
      else
        let
          val lvl0 = Vector.fromList [{atoms = bsEmpty aWords, facets = allFacets, children = []}]
          val lvl1 =
            Vector.tabulate (nAtoms, fn a =>
              let val (clA, clF) = closure (bsSingleton (aWords, a))
              in {atoms = clA, facets = clF, children = [0]} end)

          fun buildNext (prevLvl : lattice_face vector, totalSoFar : int, accLvls : lattice_face vector list) =
            let
              val nPrev = Vector.length prevLvl
              val doneAlready =
                nPrev = 1 andalso bsEqual (#atoms (Vector.sub (prevLvl, 0)), allAtoms)
            in
              if doneAlready then Vector.fromList (List.rev accLvls)
              else
                let
                  (* For each face F in prevLvl, find inclusion-minimal closures cl(F U {a}). *)
                  fun coversOf (fIdx : int) : (bitset * bitset * int) list =
                    let
                      val fAtoms = #atoms (Vector.sub (prevLvl, fIdx))
                      fun genCands (a, acc) =
                        if a = nAtoms then acc
                        else if bsTest (fAtoms, a) then genCands (a + 1, acc)
                        else
                          let val (gA, gF) = closure (bsSet (fAtoms, a))
                          in genCands (a + 1, (gA, gF) :: acc) end
                      val rawCands = genCands (0, [])
                      val sortedCands = ListSort.sort (fn ((a1, _), (a2, _)) => bsCompare (a1, a2)) rawCands
                      fun dedupCands ([], acc) = List.rev acc
                        | dedupCands (x :: xs, []) = dedupCands (xs, [x])
                        | dedupCands ((a, f) :: xs, (pa, pf) :: ys) =
                            if bsEqual (a, pa) then dedupCands (xs, (pa, pf) :: ys)
                            else dedupCands (xs, (a, f) :: (pa, pf) :: ys)
                      val uniqCands = dedupCands (sortedCands, [])
                      fun isMinimal (gA, _) =
                        not (List.exists (fn (hA, _) =>
                          not (bsEqual (hA, gA)) andalso bsIsSubset (hA, gA)) uniqCands)
                    in
                      List.map (fn (gA, gF) => (gA, gF, fIdx)) (List.filter isMinimal uniqCands)
                    end

                  fun gather (i, acc) =
                    if i = nPrev then acc
                    else gather (i + 1, coversOf i @ acc)
                  val pairs = gather (0, [])
                  val sortedPairs =
                    ListSort.sort (fn ((a1, _, i1), (a2, _, i2)) =>
                      case bsCompare (a1, a2) of
                        EQUAL => Int.compare (i1, i2)
                      | ord => ord) pairs

                  fun group ([], acc) = List.rev acc
                    | group ((a, f, c) :: xs, []) = group (xs, [(a, f, [c])])
                    | group ((a, f, c) :: xs, (pa, pf, cs) :: ys) =
                        if bsEqual (a, pa) then
                          let val cs' = case cs of c0 :: _ => if c0 = c then cs else c :: cs | [] => [c]
                          in group (xs, (pa, pf, cs') :: ys) end
                        else group (xs, (a, f, [c]) :: (pa, pf, cs) :: ys)

                  val grouped = group (sortedPairs, [])
                  val nextCnt = List.length grouped
                  val total' = totalSoFar + nextCnt
                  val () =
                    if total' > maxFaces then
                      MathError.raiseError
                        (MathError.Budget, oper,
                         "face lattice size " ^ Int.toString total' ^ " exceeds budget " ^ Int.toString maxFaces)
                    else ()
                  val nextLvl =
                    Vector.fromList
                      (List.map (fn (a, f, cs) => {atoms = a, facets = f, children = List.rev cs}) grouped)
                in
                  buildNext (nextLvl, total', nextLvl :: accLvls)
                end
            end
        in
          {
            numAtoms = nAtoms,
            numFacets = mFacets,
            atomWords = aWords,
            facetWords = fWords,
            levels = buildNext (lvl1, 1 + nAtoms, [lvl1, lvl0])
          }
        end
    end

  (* Canonical lexicographic pulling triangulation using the graded face lattice.
     Returns a list of simplices, each a sorted list of `topLevel` atom indices. *)
  fun pullingTriangulate (fl : face_lattice) : int list list =
    let
      val levels = #levels fl
      val topLvl = Vector.length levels - 1
      val nAtoms = #numAtoms fl

      fun tri (lvl : int, fIdx : int) : int list list =
        let
          val face = Vector.sub (Vector.sub (levels, lvl), fIdx)
          val atoms = bsToList (#atoms face, nAtoms)
        in
          if lvl = 0 then [[]]
          else if lvl = 1 orelse List.length atoms = lvl then [atoms]
          else
            let
              val a0 = List.hd atoms
              val oppChildren =
                List.filter (fn cIdx =>
                  let val cFace = Vector.sub (Vector.sub (levels, lvl - 1), cIdx)
                  in not (bsTest (#atoms cFace, a0)) end)
                  (#children face)
              fun addA0 simp = ListSort.sort Int.compare (a0 :: simp)
            in
              List.concat (List.map (fn cIdx => List.map addA0 (tri (lvl - 1, cIdx))) oppChildren)
            end
        end
    in
      if topLvl <= 0 then []
      else tri (topLvl, 0)
    end

  (* Build facet-atom incidence bitsets from primal atoms and dual facet normals. *)
  fun incidenceBitsets (atoms : IntInf.int vector list, facets : IntInf.int vector list) : bitset vector =
    let
      val aVec = Vector.fromList atoms
      val nA = Vector.length aVec
      val aWords = Int.max (1, (nA + 31) div 32)
    in
      Vector.fromList
        (List.map (fn f =>
          let
            fun build (i, bs) =
              if i = nA then bs
              else if IntInf.compare (ivecDot (f, Vector.sub (aVec, i)), z0) = EQUAL then
                build (i + 1, bsSet (bs, i))
              else build (i + 1, bs)
          in
            build (0, bsEmpty aWords)
          end)
          facets)
    end

  (* Compute exact `Rational.t` simplex determinant `|det([v_1 - v_0; ...; v_k - v_0])|`
     for `k + 1` points in `Q^k`. *)
  fun simplexAbsDetQ (pts : R.t vector list) : R.t =
    case pts of
      [] => R.zero
    | [_] => R.one
    | v0 :: rest =>
        let
          val mat = RatMat.fromRows (Vector.fromList (List.map (fn v => qvecSub (v, v0)) rest))
        in
          R.abs (RatMat.det mat)
        end

  (* Exact Lagrange / Vandermonde rational polynomial interpolation given
     `(x_i, y_i)` pairs with distinct `x_i`; returns ascending coefficients `[c_0, ..., c_{n-1}]`. *)
  fun interpolateRatPoly (points : (R.t * R.t) list) : R.t vector =
    let
      val n = List.length points
      fun polyAdd (a : R.t list, b : R.t list) : R.t list =
        case (a, b) of
          ([], ys) => ys
        | (xs, []) => xs
        | (x :: xs, y :: ys) => R.+ (x, y) :: polyAdd (xs, ys)
      fun polyScale (s : R.t, p : R.t list) : R.t list =
        List.map (fn c => R.* (s, c)) p
      fun polyMulLinear (p : R.t list, root : R.t) : R.t list =
        (* Multiply p(t) by (t - root) *)
        let
          val negR = R.~ root
          val shifted = R.zero :: p
          val scaled = polyScale (negR, p)
        in
          polyAdd (shifted, scaled)
        end
      val ptsVec = Vector.fromList points
      fun basisPoly i =
        let
          val (xi, yi) = Vector.sub (ptsVec, i)
          fun build (j, numPoly, denom) =
            if j = n then polyScale (R./ (yi, denom), numPoly)
            else if j = i then build (j + 1, numPoly, denom)
            else
              let val (xj, _) = Vector.sub (ptsVec, j)
              in build (j + 1, polyMulLinear (numPoly, xj), R.* (denom, R.- (xi, xj))) end
        in
          build (0, [R.one], R.one)
        end
      fun sumAll (i, acc) =
        if i = n then acc
        else sumAll (i + 1, polyAdd (acc, basisPoly i))
      val raw = sumAll (0, [])
      fun padTo k xs =
        if k <= 0 then []
        else
          case xs of
            [] => R.zero :: padTo (k - 1) []
          | y :: ys => y :: padTo (k - 1) ys
    in
      Vector.fromList (padTo n raw)
    end
end
