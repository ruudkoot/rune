(* Pure, lightweight exact sparse linear algebra over `RingCtx`: immutable
   0-based CSR storage, Gustavson SpGEMM, Markowitz-pivoted exact sparse LU
   and RREF, structured Gaussian elimination, scalar and block Wiedemann
   (including 64-bit bit-packed GF(2) Block Wiedemann), exact Dixon p-adic
   lifting, and sparse exact integer row HNF, ascending SNF elementary
   divisors, and modular linear solvers.

   Implements: SPARSE_EXACT_CORE *)
structure SparseExactCore :> SPARSE_EXACT_CORE =
struct
  structure E = MathError
  structure RC = RingCtx
  structure Q = Rational

  (* ---- Types & Default Budget ---- *)

  type 'a csr = {
    nrows : int,
    ncols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : 'a vector
  }

  type 'a lu_result = {
    rowPerm : int vector,
    colPerm : int vector,
    l : 'a csr,
    u : 'a csr,
    pivSign : int,
    rank : int
  }

  type budget = {
    maxNnz : int,
    maxFillFactor : int,
    maxIters : int
  }

  val defaultBudget : budget = {
    maxNnz = 50000000,
    maxFillFactor = 256,
    maxIters = 1000000
  }

  val maxDimLimit : int = 100000000
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val two60 : IntInf.int = IntInf.<< (oneI, 0w60)

  val emptyIntVec : int vector = Vector.fromList []

  fun emptyCsr (m : int, n : int) : 'a csr = {
    nrows = m,
    ncols = n,
    rowPtr = Vector.tabulate (m + 1, fn _ => 0),
    colIdx = emptyIntVec,
    values = Vector.fromList []
  }

  (* ---- Budget & Precondition Helpers ---- *)

  fun validateBudget (oper : string, bdg : budget) : unit =
    if #maxNnz bdg < 0 then
      E.raiseError (E.Domain, oper,
        "maxNnz must be >= 0, got " ^ Int.toString (#maxNnz bdg))
    else if #maxFillFactor bdg < 0 then
      E.raiseError (E.Domain, oper,
        "maxFillFactor must be >= 0, got " ^ Int.toString (#maxFillFactor bdg))
    else if #maxIters bdg < 0 then
      E.raiseError (E.Domain, oper,
        "maxIters must be >= 0, got " ^ Int.toString (#maxIters bdg))
    else ()

  fun fillLimitOf (bdg : budget, initNnz : int) : IntInf.int =
    let
      val base = IntInf.fromInt (Int.max (1, initNnz))
      val byFactor = IntInf.* (IntInf.fromInt (#maxFillFactor bdg), base)
      val byMax = IntInf.fromInt (#maxNnz bdg)
    in
      IntInf.min (byMax, byFactor)
    end

  fun checkFill (oper : string, limit : IntInf.int, curNnz : int) : unit =
    if IntInf.> (IntInf.fromInt curNnz, limit) then
      E.raiseError (E.Budget, oper,
        "sparse fill " ^ Int.toString curNnz
        ^ " exceeded budget limit " ^ IntInf.toString limit)
    else ()

  fun checkMaxNnz (oper : string, maxNnz : int, curNnz : int) : unit =
    if curNnz > maxNnz then
      E.raiseError (E.Budget, oper,
        "nnz " ^ Int.toString curNnz
        ^ " exceeded maxNnz " ^ Int.toString maxNnz)
    else ()

  fun checkIters (oper : string, maxIters : int, steps : int) : unit =
    if steps > maxIters then
      E.raiseError (E.Budget, oper,
        "iterations exceeded maxIters " ^ Int.toString maxIters)
    else ()

  (* ---- Small Integer & Number-Theoretic Helpers ---- *)

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) =
        if y = zeroI then x
        else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int) : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
    let
      fun go (r0, r1, s0, s1, t0, t1) =
        if r1 = zeroI then {g = r0, u = s0, v = t0}
        else
          let
            val (q, r2) = IntInf.quotRem (r0, r1)
          in
            go (r1, r2, s1, IntInf.- (s0, IntInf.* (q, s1)),
                t1, IntInf.- (t0, IntInf.* (q, t1)))
          end
      val {g, u = u0, v = v0} = go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun powModInf (base : IntInf.int, exp : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun loop (b, e, acc) =
        if e = zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then
                IntInf.mod (IntInf.* (acc, b), m)
              else acc
            val b' = IntInf.mod (IntInf.* (b, b), m)
            val e' = IntInf.~>> (e, 0w1)
          in
            loop (b', e', acc')
          end
    in
      loop (IntInf.mod (base, m), exp, oneI)
    end

  val smallPrimes : IntInf.int list =
    List.map IntInf.fromInt
      [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37,
       41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97]

  val mrBases64 : IntInf.int list =
    List.map IntInf.fromInt [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37]

  val mrBasesLarge : IntInf.int list =
    List.map IntInf.fromInt
      [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37,
       41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89,
       97, 101, 103, 107, 109, 113, 127, 131]

  fun isPrimeInf (n : IntInf.int) : bool =
    if IntInf.< (n, twoI) then false
    else
      let
        fun checkSmall [] = NONE
          | checkSmall (q :: qs) =
              if n = q then SOME true
              else if IntInf.mod (n, q) = zeroI then SOME false
              else checkSmall qs
      in
        case checkSmall smallPrimes of
          SOME res => res
        | NONE =>
            let
              fun factorTwos (d, s) =
                if IntInf.andb (d, oneI) = zeroI then
                  factorTwos (IntInf.~>> (d, 0w1), s + 1)
                else (d, s)
              val nm1 = IntInf.- (n, oneI)
              val (d, s) = factorTwos (nm1, 0)
              fun mrWitness a =
                let
                  val aMod = IntInf.mod (a, n)
                in
                  if aMod = zeroI then true
                  else
                    let
                      val x0 = powModInf (aMod, d, n)
                    in
                      if x0 = oneI orelse x0 = nm1 then true
                      else
                        let
                          fun sqLoop (r, x) =
                            if r >= s then false
                            else
                              let
                                val x' = IntInf.mod (IntInf.* (x, x), n)
                              in
                                if x' = nm1 then true
                                else if x' = oneI then false
                                else sqLoop (r + 1, x')
                              end
                        in
                          sqLoop (1, x0)
                        end
                    end
                end
              val bases =
                if IntInf.log2 n < 64 then mrBases64 else mrBasesLarge
            in
              List.all mrWitness bases
            end
      end

  fun modInvInf (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val am = IntInf.mod (a, p)
    in
      if am = zeroI then
        E.raiseError (E.DivByZero, "SparseExactCore.modInvInf",
          "division by zero modulo " ^ IntInf.toString p)
      else
        let
          val {g, u, ...} = extGcdInf (am, p)
        in
          if g <> oneI then
            E.raiseError (E.DivByZero, "SparseExactCore.modInvInf",
              "element " ^ IntInf.toString am ^ " is not invertible modulo " ^ IntInf.toString p)
          else
            IntInf.mod (u, p)
        end
    end

  fun mkPrimeFieldCtx (p : IntInf.int) : IntInf.int RC.field_ctx =
    let
      fun norm x = IntInf.mod (x, p)
      fun invFn x = modInvInf (x, p)
      val rCtx : IntInf.int RC.ring_ctx = {
        name = "GF(" ^ IntInf.toString p ^ ")",
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => norm x = zeroI,
        equal = fn (a, b) => norm a = norm b,
        compare = fn (a, b) => IntInf.compare (norm a, norm b),
        toString = fn a => IntInf.toString (norm a),
        add = fn (a, b) => norm (IntInf.+ (a, b)),
        sub = fn (a, b) => norm (IntInf.- (a, b)),
        neg = fn a =>
          let val m = norm a
          in if m = zeroI then zeroI else IntInf.- (p, m) end,
        mul = fn (a, b) => norm (IntInf.* (a, b)),
        fromInt = norm,
        invOpt = fn a =>
          let val m = norm a
          in if m = zeroI then NONE else SOME (invFn m) end
      }
    in
      {
        ring = rCtx,
        inv = invFn,
        divF = fn (a, b) => norm (IntInf.* (a, invFn b)),
        fromRational = fn q =>
          norm (IntInf.* (norm (Q.num q), invFn (Q.den q)))
      }
    end

  (* ---- CSR Construction, Inspection & Arithmetic ---- *)

  fun sortColPairsAsc (xs : (int * 'a) list) : (int * 'a) list =
    ListSort.sort (fn ((a, _), (b, _)) => Int.compare (a, b)) xs

  fun rowsArrayToCsr (zeroV : 'a, m : int, n : int, rows : (int * 'a) list array) : 'a csr =
    let
      val rp = Array.array (m + 1, 0)
      fun countPass (i, acc) =
        if i >= m then (Array.update (rp, m, acc); acc)
        else
          (Array.update (rp, i, acc);
           countPass (i + 1, acc + List.length (Array.sub (rows, i))))
      val totalNnz = countPass (0, 0)
    in
      if totalNnz = 0 then
        {
          nrows = m,
          ncols = n,
          rowPtr = Array.vector rp,
          colIdx = emptyIntVec,
          values = Vector.fromList []
        }
      else
        let
          val ci = Array.array (totalNnz, 0)
          val vs = Array.array (totalNnz, zeroV)
          fun fillPass (i, pos) =
            if i >= m then ()
            else
              let
                fun emit ([], p) = p
                  | emit ((c, v) :: rest, p) =
                      (Array.update (ci, p, c);
                       Array.update (vs, p, v);
                       emit (rest, p + 1))
              in
                fillPass (i + 1, emit (Array.sub (rows, i), pos))
              end
          val () = fillPass (0, 0)
        in
          {
            nrows = m,
            ncols = n,
            rowPtr = Array.vector rp,
            colIdx = Array.vector ci,
            values = Array.vector vs
          }
        end
    end

  fun fromTriplets (ctx : 'a RC.ring_ctx)
      {rows = nrows : int, cols = ncols : int, entries : (int * int * 'a) list} : 'a csr =
    let
      val () =
        if nrows < 0 orelse ncols < 0 then
          E.raiseError (E.Domain, "SparseExactCore.fromTriplets",
            "negative matrix dimensions (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols ^ ")")
        else if nrows > maxDimLimit orelse ncols > maxDimLimit then
          E.raiseError (E.Budget, "SparseExactCore.fromTriplets",
            "matrix dimensions (" ^ Int.toString nrows ^ ", " ^ Int.toString ncols
            ^ ") exceed dimension limit")
        else ()
      val addF = #add ctx
      val isZero = #isZero ctx
      val zeroV = #zero ctx
      val maxN = #maxNnz defaultBudget
      val buckets : (int * 'a) list array = Array.array (nrows, [])
      fun scatter ([], cnt) = cnt
        | scatter ((r, c, v) :: rest, cnt) =
            if r < 0 orelse r >= nrows orelse c < 0 orelse c >= ncols then
              E.raiseError (E.Domain, "SparseExactCore.fromTriplets",
                "triplet index (" ^ Int.toString r ^ ", " ^ Int.toString c
                ^ ") out of bounds for " ^ Int.toString nrows ^ "x" ^ Int.toString ncols)
            else if cnt >= maxN then
              E.raiseError (E.Budget, "SparseExactCore.fromTriplets",
                "entry count exceeds maxNnz " ^ Int.toString maxN)
            else if isZero v then
              scatter (rest, cnt)
            else
              (Array.update (buckets, r, (c, v) :: Array.sub (buckets, r));
               scatter (rest, cnt + 1))
      val _ = scatter (entries, 0)
      fun coalesceSorted ([], accRev) = List.rev accRev
        | coalesceSorted ((c, v) :: rest, accRev) =
            let
              fun sumSame ([], acc) = ([], acc)
                | sumSame (xs as ((c2, v2) :: xs'), acc) =
                    if c2 = c then sumSame (xs', addF (acc, v2))
                    else (xs, acc)
              val (rem, totalV) = sumSame (rest, v)
            in
              if isZero totalV then coalesceSorted (rem, accRev)
              else coalesceSorted (rem, (c, totalV) :: accRev)
            end
      fun normalizeRow r =
        if r >= nrows then ()
        else
          let
            val raw = Array.sub (buckets, r)
          in
            if List.null raw then ()
            else Array.update (buckets, r, coalesceSorted (sortColPairsAsc raw, []));
            normalizeRow (r + 1)
          end
      val () = normalizeRow 0
    in
      rowsArrayToCsr (zeroV, nrows, ncols, buckets)
    end

  fun toTriplets (m : 'a csr) : (int * int * 'a) list =
    let
      val nr = #nrows m
      val rp = #rowPtr m
      val ci = #colIdx m
      val vs = #values m
      fun walkRow (r, acc) =
        if r < 0 then acc
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun walkCol (k, a) =
              if k < lo then a
              else walkCol (k - 1, (r, Vector.sub (ci, k), Vector.sub (vs, k)) :: a)
          in
            walkRow (r - 1, walkCol (hi - 1, acc))
          end
    in
      walkRow (nr - 1, [])
    end

  fun rows (m : 'a csr) : int = #nrows m
  fun cols (m : 'a csr) : int = #ncols m
  fun nnz (m : 'a csr) : int = Vector.length (#colIdx m)

  fun sub (ctx : 'a RC.ring_ctx) (m : 'a csr, i : int, j : int) : 'a =
    if i < 0 orelse i >= #nrows m orelse j < 0 orelse j >= #ncols m then
      E.raiseError (E.Domain, "SparseExactCore.sub",
        "index (" ^ Int.toString i ^ ", " ^ Int.toString j
        ^ ") out of bounds for " ^ Int.toString (#nrows m) ^ "x" ^ Int.toString (#ncols m))
    else
      let
        val rp = #rowPtr m
        val ci = #colIdx m
        val vs = #values m
        val lo = Vector.sub (rp, i)
        val hi = Vector.sub (rp, i + 1)
        fun bsearch (l, r) =
          if l >= r then #zero ctx
          else
            let
              val mid = l + (r - l) div 2
              val c = Vector.sub (ci, mid)
            in
              if c = j then Vector.sub (vs, mid)
              else if c < j then bsearch (mid + 1, r)
              else bsearch (l, mid)
            end
      in
        bsearch (lo, hi)
      end

  fun transpose (m : 'a csr) : 'a csr =
    let
      val nr = #nrows m
      val nc = #ncols m
      val nEntries = Vector.length (#colIdx m)
    in
      if nEntries = 0 then emptyCsr (nc, nr)
      else
        let
          val rp = #rowPtr m
          val ci = #colIdx m
          val vs = #values m
          val counts = Array.array (nc, 0)
          fun cntLoop k =
            if k >= nEntries then ()
            else
              let val c = Vector.sub (ci, k)
              in Array.update (counts, c, Array.sub (counts, c) + 1); cntLoop (k + 1) end
          val () = cntLoop 0
          val tRp = Array.array (nc + 1, 0)
          val cursor = Array.array (nc, 0)
          fun prefLoop (c, acc) =
            if c >= nc then Array.update (tRp, nc, acc)
            else
              (Array.update (tRp, c, acc);
               Array.update (cursor, c, acc);
               prefLoop (c + 1, acc + Array.sub (counts, c)))
          val () = prefLoop (0, 0)
          val tCi = Array.array (nEntries, 0)
          val tVs = Array.array (nEntries, Vector.sub (vs, 0))
          fun scatterRow r =
            if r >= nr then ()
            else
              let
                val lo = Vector.sub (rp, r)
                val hi = Vector.sub (rp, r + 1)
                fun scatterK k =
                  if k >= hi then ()
                  else
                    let
                      val c = Vector.sub (ci, k)
                      val dst = Array.sub (cursor, c)
                    in
                      Array.update (cursor, c, dst + 1);
                      Array.update (tCi, dst, r);
                      Array.update (tVs, dst, Vector.sub (vs, k));
                      scatterK (k + 1)
                    end
              in
                scatterK lo;
                scatterRow (r + 1)
              end
          val () = scatterRow 0
        in
          {
            nrows = nc,
            ncols = nr,
            rowPtr = Array.vector tRp,
            colIdx = Array.vector tCi,
            values = Array.vector tVs
          }
        end
    end

  fun addSubCore (oper : string, ctx : 'a RC.ring_ctx, isSub : bool, a : 'a csr, b : 'a csr) : 'a csr =
    if #nrows a <> #nrows b orelse #ncols a <> #ncols b then
      E.raiseError (E.DimensionMismatch, oper,
        "matrix shape mismatch (" ^ Int.toString (#nrows a) ^ "x" ^ Int.toString (#ncols a)
        ^ " vs " ^ Int.toString (#nrows b) ^ "x" ^ Int.toString (#ncols b) ^ ")")
    else
      let
        val m = #nrows a
        val n = #ncols a
        val addF = #add ctx
        val subF = #sub ctx
        val negF = #neg ctx
        val isZero = #isZero ctx
        val zeroV = #zero ctx
        val rpA = #rowPtr a
        val ciA = #colIdx a
        val vsA = #values a
        val rpB = #rowPtr b
        val ciB = #colIdx b
        val vsB = #values b
        val outRows : (int * 'a) list array = Array.array (m, [])
        fun mergeRow (r : int) : unit =
          if r >= m then ()
          else
            let
              val hiA = Vector.sub (rpA, r + 1)
              val hiB = Vector.sub (rpB, r + 1)
              fun go (ka, kb, accRev) =
                if ka >= hiA andalso kb >= hiB then List.rev accRev
                else if ka >= hiA then
                  let
                    val cb = Vector.sub (ciB, kb)
                    val vb = Vector.sub (vsB, kb)
                    val v = if isSub then negF vb else vb
                  in
                    if isZero v then go (ka, kb + 1, accRev)
                    else go (ka, kb + 1, (cb, v) :: accRev)
                  end
                else if kb >= hiB then
                  let
                    val ca = Vector.sub (ciA, ka)
                    val va = Vector.sub (vsA, ka)
                  in
                    if isZero va then go (ka + 1, kb, accRev)
                    else go (ka + 1, kb, (ca, va) :: accRev)
                  end
                else
                  let
                    val ca = Vector.sub (ciA, ka)
                    val cb = Vector.sub (ciB, kb)
                  in
                    if ca < cb then
                      let val va = Vector.sub (vsA, ka)
                      in
                        if isZero va then go (ka + 1, kb, accRev)
                        else go (ka + 1, kb, (ca, va) :: accRev)
                      end
                    else if cb < ca then
                      let
                        val vb = Vector.sub (vsB, kb)
                        val v = if isSub then negF vb else vb
                      in
                        if isZero v then go (ka, kb + 1, accRev)
                        else go (ka, kb + 1, (cb, v) :: accRev)
                      end
                    else
                      let
                        val va = Vector.sub (vsA, ka)
                        val vb = Vector.sub (vsB, kb)
                        val v = if isSub then subF (va, vb) else addF (va, vb)
                      in
                        if isZero v then go (ka + 1, kb + 1, accRev)
                        else go (ka + 1, kb + 1, (ca, v) :: accRev)
                      end
                  end
            in
              Array.update (outRows, r, go (Vector.sub (rpA, r), Vector.sub (rpB, r), []));
              mergeRow (r + 1)
            end
        val () = mergeRow 0
      in
        rowsArrayToCsr (zeroV, m, n, outRows)
      end

  fun add (ctx : 'a RC.ring_ctx) (a : 'a csr, b : 'a csr) : 'a csr =
    addSubCore ("SparseExactCore.add", ctx, false, a, b)

  fun subMat (ctx : 'a RC.ring_ctx) (a : 'a csr, b : 'a csr) : 'a csr =
    addSubCore ("SparseExactCore.subMat", ctx, true, a, b)

  fun scale (ctx : 'a RC.ring_ctx) (c : 'a, a : 'a csr) : 'a csr =
    let
      val m = #nrows a
      val n = #ncols a
    in
      if #isZero ctx c orelse nnz a = 0 then emptyCsr (m, n)
      else
        let
          val mulF = #mul ctx
          val isZero = #isZero ctx
          val zeroV = #zero ctx
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a
          val outRows = Array.array (m, [])
          fun loop r =
            if r >= m then ()
            else
              let
                val lo = Vector.sub (rp, r)
                val hi = Vector.sub (rp, r + 1)
                fun go (k, acc) =
                  if k < lo then acc
                  else
                    let val p = mulF (c, Vector.sub (vs, k))
                    in
                      if isZero p then go (k - 1, acc)
                      else go (k - 1, (Vector.sub (ci, k), p) :: acc)
                    end
              in
                Array.update (outRows, r, go (hi - 1, []));
                loop (r + 1)
              end
          val () = loop 0
        in
          rowsArrayToCsr (zeroV, m, n, outRows)
        end
    end

  (* Gustavson SpGEMM: A (m x k) * B (k x n) -> C (m x n) *)
  fun mul (ctx : 'a RC.ring_ctx) (a : 'a csr, b : 'a csr) : 'a csr =
    if #ncols a <> #nrows b then
      E.raiseError (E.DimensionMismatch, "SparseExactCore.mul",
        "incompatible matrix dimensions " ^ Int.toString (#nrows a) ^ "x" ^ Int.toString (#ncols a)
        ^ " and " ^ Int.toString (#nrows b) ^ "x" ^ Int.toString (#ncols b))
    else
      let
        val m = #nrows a
        val n = #ncols b
      in
        if m = 0 orelse n = 0 orelse nnz a = 0 orelse nnz b = 0 then
          emptyCsr (m, n)
        else
          let
            val addF = #add ctx
            val mulF = #mul ctx
            val isZero = #isZero ctx
            val zeroV = #zero ctx
            val maxN = #maxNnz defaultBudget
            val rpA = #rowPtr a
            val ciA = #colIdx a
            val vsA = #values a
            val rpB = #rowPtr b
            val ciB = #colIdx b
            val vsB = #values b
            val marker = Array.array (n, ~1)
            val accArr = Array.array (n, zeroV)
            val outRows : (int * 'a) list array = Array.array (m, [])
            fun rowLoop (i, totalNnz) =
              if i >= m then ()
              else
                let
                  val loA = Vector.sub (rpA, i)
                  val hiA = Vector.sub (rpA, i + 1)
                  fun scanA (pa, touched) =
                    if pa >= hiA then touched
                    else
                      let
                        val k = Vector.sub (ciA, pa)
                        val aik = Vector.sub (vsA, pa)
                        val loB = Vector.sub (rpB, k)
                        val hiB = Vector.sub (rpB, k + 1)
                        fun scanB (pb, tAcc) =
                          if pb >= hiB then tAcc
                          else
                            let
                              val j = Vector.sub (ciB, pb)
                              val prod = mulF (aik, Vector.sub (vsB, pb))
                            in
                              if Array.sub (marker, j) <> i then
                                (Array.update (marker, j, i);
                                 Array.update (accArr, j, prod);
                                 scanB (pb + 1, j :: tAcc))
                              else
                                (Array.update (accArr, j, addF (Array.sub (accArr, j), prod));
                                 scanB (pb + 1, tAcc))
                            end
                      in
                        scanA (pa + 1, scanB (loB, touched))
                      end
                  val touched = scanA (loA, [])
                  val sortedCols = ListSort.sort Int.compare touched
                  fun gather ([], accRev, cnt) = (List.rev accRev, cnt)
                    | gather (j :: js, accRev, cnt) =
                        let val v = Array.sub (accArr, j)
                        in
                          if isZero v then gather (js, accRev, cnt)
                          else gather (js, (j, v) :: accRev, cnt + 1)
                        end
                  val (rowPairs, rowCnt) = gather (sortedCols, [], 0)
                  val total' = totalNnz + rowCnt
                  val () = checkMaxNnz ("SparseExactCore.mul", maxN, total')
                in
                  Array.update (outRows, i, rowPairs);
                  rowLoop (i + 1, total')
                end
            val () = rowLoop (0, 0)
          in
            rowsArrayToCsr (zeroV, m, n, outRows)
          end
      end

  fun spmvLeft (ctx : 'a RC.ring_ctx) (v : 'a vector, a : 'a csr) : 'a vector =
    let
      val m = #nrows a
      val n = #ncols a
    in
      if Vector.length v <> m then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.spmvLeft",
          "row vector length " ^ Int.toString (Vector.length v)
          ^ " <> matrix rows " ^ Int.toString m)
      else
        let
          val zeroV = #zero ctx
          val addF = #add ctx
          val mulF = #mul ctx
          val isZero = #isZero ctx
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a
          val out = Array.array (n, zeroV)
          fun rowLoop i =
            if i >= m then ()
            else
              let
                val vi = Vector.sub (v, i)
              in
                if isZero vi then rowLoop (i + 1)
                else
                  let
                    val lo = Vector.sub (rp, i)
                    val hi = Vector.sub (rp, i + 1)
                    fun colLoop k =
                      if k >= hi then ()
                      else
                        let val j = Vector.sub (ci, k)
                        in
                          Array.update (out, j, addF (Array.sub (out, j), mulF (vi, Vector.sub (vs, k))));
                          colLoop (k + 1)
                        end
                  in
                    colLoop lo;
                    rowLoop (i + 1)
                  end
              end
          val () = rowLoop 0
        in
          Array.vector out
        end
    end

  fun spmvRight (ctx : 'a RC.ring_ctx) (a : 'a csr, x : 'a vector) : 'a vector =
    let
      val m = #nrows a
      val n = #ncols a
    in
      if Vector.length x <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.spmvRight",
          "column vector length " ^ Int.toString (Vector.length x)
          ^ " <> matrix cols " ^ Int.toString n)
      else
        let
          val zeroV = #zero ctx
          val addF = #add ctx
          val mulF = #mul ctx
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a
        in
          Vector.tabulate (m, fn i =>
            let
              val lo = Vector.sub (rp, i)
              val hi = Vector.sub (rp, i + 1)
              fun dot (k, acc) =
                if k >= hi then acc
                else
                  dot (k + 1, addF (acc, mulF (Vector.sub (vs, k), Vector.sub (x, Vector.sub (ci, k)))))
            in
              dot (lo, zeroV)
            end)
        end
    end

  (* ---- Internal CSR Row Extraction & Permutation Helpers ---- *)

  fun extractCleanRows (isZero : 'a -> bool, a : 'a csr) : int * int * (int * 'a) list array * int =
    let
      val m = #nrows a
      val n = #ncols a
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      val rowsArr = Array.array (m, [])
      fun buildRow (r, cnt) =
        if r >= m then cnt
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun gather (k, acc, c) =
              if k < lo then (acc, c)
              else
                let val v = Vector.sub (vs, k)
                in
                  if isZero v then gather (k - 1, acc, c)
                  else gather (k - 1, (Vector.sub (ci, k), v) :: acc, c + 1)
                end
            val (rList, cnt') = gather (hi - 1, [], cnt)
          in
            Array.update (rowsArr, r, rList);
            buildRow (r + 1, cnt')
          end
      val cleanNnz = buildRow (0, 0)
    in
      (m, n, rowsArr, cleanNnz)
    end

  fun permSign (p : int vector) : int =
    let
      val n = Vector.length p
      val vis = Array.array (n, false)
      fun traceCycle (i, len) =
        if Array.sub (vis, i) then len
        else (Array.update (vis, i, true); traceCycle (Vector.sub (p, i), len + 1))
      fun loop (i, parity) =
        if i >= n then parity
        else if Array.sub (vis, i) then loop (i + 1, parity)
        else
          let
            val len = traceCycle (i, 0)
            val p' = if (len - 1) mod 2 = 1 then ~parity else parity
          in
            loop (i + 1, p')
          end
    in
      loop (0, 1)
    end

  fun invertPermVec (p : int vector) : int vector =
    let
      val n = Vector.length p
      val inv = Array.array (n, 0)
      fun loop i =
        if i >= n then ()
        else (Array.update (inv, Vector.sub (p, i), i); loop (i + 1))
      val () = loop 0
    in
      Array.vector inv
    end

  fun identityCsr (oneV : 'a, zeroV : 'a, n : int) : 'a csr =
    if n = 0 then emptyCsr (0, 0)
    else
      let
        val rowsArr = Array.tabulate (n, fn i => [(i, oneV)])
      in
        rowsArrayToCsr (zeroV, n, n, rowsArr)
      end

  fun findColVal ([] : (int * 'a) list, _ : int) : 'a option = NONE
    | findColVal ((cc, vv) :: rest, targetC) =
        if cc = targetC then SOME vv
        else if cc > targetC then NONE
        else findColVal (rest, targetC)

  (* ---- Markowitz-Pivoted Exact Sparse LU ---- *)

  fun markowitzLu (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr) : 'a lu_result =
    let
      val () = validateBudget ("SparseExactCore.markowitzLu", bdg)
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val (m, n, rowsArr, initNnz) = extractCleanRows (isZero, a)
      val fillCap = fillLimitOf (bdg, initNnz)
      val maxN = #maxNnz bdg
      val maxIt = #maxIters bdg
    in
      if m = 0 orelse n = 0 then
        let
          val () = checkMaxNnz ("SparseExactCore.markowitzLu", maxN, m)
        in
          {
            rowPerm = Vector.tabulate (m, fn i => i),
            colPerm = Vector.tabulate (n, fn j => j),
            l = identityCsr (oneV, zeroV, m),
            u = emptyCsr (m, n),
            pivSign = 1,
            rank = 0
          }
        end
      else
        let
          val rowElim = Array.array (m, false)
          val colElim = Array.array (n, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rowsArr, r)))
          val colDeg = Array.array (n, 0)
          val colRows : int list array = Array.array (n, [])
          val () =
            let
              fun initCols r =
                if r >= m then ()
                else
                  (List.app (fn (c, _) =>
                     (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                      Array.update (colRows, c, r :: Array.sub (colRows, c))))
                     (Array.sub (rowsArr, r));
                   initCols (r + 1))
            in
              initCols 0
            end

          val rowBuckets : int list array = Array.array (n + 1, [])
          val deg1Rows : int list ref = ref []
          val deg1Cols : int list ref = ref []
          val minBucket = ref (n + 1)

          fun pushRowBucket (r, d) =
            if d <= 0 then ()
            else
              (if d = 1 then deg1Rows := r :: !deg1Rows else ();
               Array.update (rowBuckets, d, r :: Array.sub (rowBuckets, d));
               if d < !minBucket then minBucket := d else ())

          val () =
            let
              fun initR r =
                if r >= m then ()
                else (pushRowBucket (r, Array.sub (rowDeg, r)); initR (r + 1))
              fun initC c =
                if c >= n then ()
                else (if Array.sub (colDeg, c) = 1 then deg1Cols := c :: !deg1Cols else ();
                      initC (c + 1))
            in
              initR 0;
              initC 0
            end

          val activeNnz = ref initNnz
          val lOffNnz = ref 0
          val uNnz = ref 0
          val lEntries : (int * 'a) list array = Array.array (m, [])
          val uPivotRows : (int * 'a) list array = Array.array (Int.min (m, n), [])
          val pivRowsRev : int list ref = ref []
          val pivColsRev : int list ref = ref []
          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0

          fun listRowActiveCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              val raw = Array.sub (colRows, c)
              fun filterRows ([], acc) = acc
                | filterRows (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      filterRows (rs, acc)
                    else
                      let
                        fun hasC [] = false
                          | hasC ((cc, _) :: rest) =
                              if cc = c then true
                              else if cc > c then false
                              else hasC rest
                      in
                        if hasC (Array.sub (rowsArr, r)) then
                          (Array.update (scanStamp, r, st);
                           filterRows (rs, r :: acc))
                        else
                          filterRows (rs, acc)
                      end
              val clean = filterRows (raw, [])
            in
              if List.length raw > 2 * Array.sub (colDeg, c) + 8 then
                Array.update (colRows, c, clean)
              else ();
              clean
            end

          fun minActiveColDeg () : int =
            let
              fun loop (c, best) =
                if c >= n then best
                else if Array.sub (colElim, c) then loop (c + 1, best)
                else
                  let val cd = Array.sub (colDeg, c)
                  in
                    if cd > 0 andalso cd < best then loop (c + 1, cd)
                    else loop (c + 1, best)
                  end
            in
              loop (0, m + 1)
            end

          fun popDeg1Row () : (int * int * 'a) option =
            case !deg1Rows of
              [] => NONE
            | r :: rest =>
                (deg1Rows := rest;
                 if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 1 then
                   popDeg1Row ()
                 else
                   case Array.sub (rowsArr, r) of
                     [(c, v)] => SOME (r, c, v)
                   | _ => popDeg1Row ())

          fun popDeg1Col () : (int * int * 'a) option =
            case !deg1Cols of
              [] => NONE
            | c :: rest =>
                (deg1Cols := rest;
                 if Array.sub (colElim, c) orelse Array.sub (colDeg, c) <> 1 then
                   popDeg1Col ()
                 else
                   case listRowActiveCol c of
                     [r] =>
                       (case findColVal (Array.sub (rowsArr, r), c) of
                          SOME vv => SOME (r, c, vv)
                        | NONE => popDeg1Col ())
                   | _ => popDeg1Col ())

          fun betterCand (cost, sumDeg, r, c, v, bestOpt) =
            case bestOpt of
              NONE => SOME (cost, sumDeg, r, c, v)
            | SOME (bCost, bSum, br, bc, _) =>
                let
                  val isBetter =
                    if IntInf.< (cost, bCost) then true
                    else if IntInf.> (cost, bCost) then false
                    else if sumDeg < bSum then true
                    else if sumDeg > bSum then false
                    else r < br orelse (r = br andalso c < bc)
                in
                  if isBetter then SOME (cost, sumDeg, r, c, v) else bestOpt
                end

          fun pickPivot () : (int * int * 'a) option =
            case popDeg1Row () of
              SOME p => SOME p
            | NONE =>
                (case popDeg1Col () of
                   SOME p => SOME p
                 | NONE =>
                     let
                       val minCd = minActiveColDeg ()
                     in
                       if minCd > m then NONE
                       else
                         let
                           fun scanBuckets (d, bestOpt) =
                             if d > n then bestOpt
                             else
                               let
                                 val stopEarly =
                                   case bestOpt of
                                     NONE => false
                                   | SOME (bCost, _, _, _, _) =>
                                       IntInf.> (IntInf.* (IntInf.fromInt (d - 1), IntInf.fromInt (minCd - 1)), bCost)
                               in
                                 if stopEarly then bestOpt
                                 else
                                   let
                                     val rawList = Array.sub (rowBuckets, d)
                                     fun scanList ([], liveAcc, curBest) =
                                           (Array.update (rowBuckets, d, liveAcc);
                                            if List.null liveAcc andalso d = !minBucket then minBucket := d + 1 else ();
                                            scanBuckets (d + 1, curBest))
                                       | scanList (r :: rs, liveAcc, curBest) =
                                           if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> d then
                                             scanList (rs, liveAcc, curBest)
                                           else
                                             let
                                               val rowEntries = Array.sub (rowsArr, r)
                                               fun scanCols ([], b) = b
                                                 | scanCols ((c, v) :: cs, b) =
                                                     let
                                                       val cd = Array.sub (colDeg, c)
                                                       val cost = IntInf.* (IntInf.fromInt (d - 1), IntInf.fromInt (cd - 1))
                                                     in
                                                       scanCols (cs, betterCand (cost, d + cd, r, c, v, b))
                                                     end
                                               val b' = scanCols (rowEntries, curBest)
                                             in
                                               scanList (rs, r :: liveAcc, b')
                                             end
                                   in
                                     scanList (rawList, [], bestOpt)
                                   end
                               end
                         in
                           case scanBuckets (!minBucket, NONE) of
                             NONE => NONE
                           | SOME (_, _, r, c, v) => SOME (r, c, v)
                         end
                     end)

          fun mergeElimRow (rRow : (int * 'a) list, pivRow : (int * 'a) list,
                            pivCol : int, mult : 'a)
              : (int * 'a) list * int * int list * int list =
            let
              fun loop (xs, ys, accRev, dNnz, added, removed) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added, removed)
                | ((cx, vx) :: xs', []) =>
                    if cx = pivCol then
                      loop (xs', [], accRev, dNnz - 1, added, cx :: removed)
                    else
                      loop (xs', [], (cx, vx) :: accRev, dNnz, added, removed)
                | ([], (cy, vy) :: ys') =>
                    if cy = pivCol then
                      loop ([], ys', accRev, dNnz, added, removed)
                    else
                      let
                        val vNew = subF (zeroV, mulF (mult, vy))
                      in
                        if isZero vNew then loop ([], ys', accRev, dNnz, added, removed)
                        else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                      end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then
                      if cx = pivCol then
                        loop (xs', ys, accRev, dNnz - 1, added, cx :: removed)
                      else
                        loop (xs', ys, (cx, vx) :: accRev, dNnz, added, removed)
                    else if cy < cx then
                      if cy = pivCol then
                        loop (xs, ys', accRev, dNnz, added, removed)
                      else
                        let
                          val vNew = subF (zeroV, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs, ys', accRev, dNnz, added, removed)
                          else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                        end
                    else
                      if cx = pivCol then
                        loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                      else
                        let
                          val vNew = subF (vx, mulF (mult, vy))
                        in
                          if isZero vNew then
                            loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                          else
                            loop (xs', ys', (cx, vNew) :: accRev, dNnz, added, removed)
                        end
            in
              loop (rRow, pivRow, [], 0, [], [])
            end

          fun elimStep (k : int) : int =
            case pickPivot () of
              NONE => k
            | SOME (pivRow, pivCol, pivVal) =>
                let
                  val () = checkIters ("SparseExactCore.markowitzLu", maxIt, k + 1)
                  val pivRowList = Array.sub (rowsArr, pivRow)
                  val () = Array.update (uPivotRows, k, pivRowList)
                  val () = uNnz := !uNnz + List.length pivRowList
                  val () = activeNnz := !activeNnz - List.length pivRowList
                  val () = Array.update (rowElim, pivRow, true)
                  val () = Array.update (colElim, pivCol, true)
                  val () = Array.update (rowDeg, pivRow, 0)
                  val () = Array.update (rowsArr, pivRow, [])
                  val () = pivRowsRev := pivRow :: !pivRowsRev
                  val () = pivColsRev := pivCol :: !pivColsRev
                  val () = List.app (fn (c, _) =>
                    let val cd' = Array.sub (colDeg, c) - 1
                    in
                      Array.update (colDeg, c, cd');
                      if cd' = 1 andalso not (Array.sub (colElim, c)) then
                        deg1Cols := c :: !deg1Cols
                      else ()
                    end) pivRowList
                  val targets = listRowActiveCol pivCol
                  fun updateTarget r =
                    if Array.sub (rowElim, r) then ()
                    else
                      case findColVal (Array.sub (rowsArr, r), pivCol) of
                        NONE => ()
                      | SOME entryVal =>
                          let
                            val mult = divF (entryVal, pivVal)
                            val () = Array.update (lEntries, r, (k, mult) :: Array.sub (lEntries, r))
                            val () = lOffNnz := !lOffNnz + 1
                            val (newR, dNnz, added, removed) =
                              mergeElimRow (Array.sub (rowsArr, r), pivRowList, pivCol, mult)
                            val () = activeNnz := !activeNnz + dNnz
                            val () = checkFill ("SparseExactCore.markowitzLu", fillCap,
                                       !lOffNnz + !uNnz + !activeNnz)
                            val () = Array.update (rowsArr, r, newR)
                            val newDeg = List.length newR
                            val () = Array.update (rowDeg, r, newDeg)
                            val () = pushRowBucket (r, newDeg)
                            val () = List.app (fn c =>
                              (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                               Array.update (colRows, c, r :: Array.sub (colRows, c)))) added
                            val () = List.app (fn c =>
                              if c = pivCol then ()
                              else
                                let val cd' = Array.sub (colDeg, c) - 1
                                in
                                  Array.update (colDeg, c, cd');
                                  if cd' = 1 andalso not (Array.sub (colElim, c)) then
                                    deg1Cols := c :: !deg1Cols
                                  else ()
                                end) removed
                          in
                            ()
                          end
                  val () = List.app updateTarget targets
                in
                  elimStep (k + 1)
                end

          val rRank = elimStep 0
          val () = checkMaxNnz ("SparseExactCore.markowitzLu", maxN, m + !lOffNnz)
          val () = checkMaxNnz ("SparseExactCore.markowitzLu", maxN, !uNnz)

          fun appendRemaining (limit, elimArr, accRev) =
            let
              fun loop (i, acc) =
                if i >= limit then Vector.fromList (List.rev acc)
                else if Array.sub (elimArr, i) then loop (i + 1, acc)
                else loop (i + 1, i :: acc)
            in
              loop (0, accRev)
            end

          val rowPerm = appendRemaining (m, rowElim, !pivRowsRev)
          val colPerm = appendRemaining (n, colElim, !pivColsRev)
          val invColPerm = invertPermVec colPerm

          val lRowsArr : (int * 'a) list array = Array.array (m, [])
          val () =
            let
              fun buildL i =
                if i >= m then ()
                else
                  let
                    val origR = Vector.sub (rowPerm, i)
                    val multsRev = Array.sub (lEntries, origR)
                    val rowList = List.rev ((i, oneV) :: multsRev)
                  in
                    Array.update (lRowsArr, i, rowList);
                    buildL (i + 1)
                  end
            in
              buildL 0
            end
          val lMat = rowsArrayToCsr (zeroV, m, m, lRowsArr)

          val uRowsArr : (int * 'a) list array = Array.array (m, [])
          val () =
            let
              fun buildU k =
                if k >= rRank then ()
                else
                  let
                    val origEntries = Array.sub (uPivotRows, k)
                    val mapped = List.map (fn (c, v) => (Vector.sub (invColPerm, c), v)) origEntries
                  in
                    Array.update (uRowsArr, k, sortColPairsAsc mapped);
                    buildU (k + 1)
                  end
            in
              buildU 0
            end
          val uMat = rowsArrayToCsr (zeroV, m, n, uRowsArr)
          val pSign = permSign rowPerm * permSign colPerm
        in
          {rowPerm = rowPerm, colPerm = colPerm, l = lMat, u = uMat, pivSign = pSign, rank = rRank}
        end
    end

  (* ---- Reduced Row Echelon Form (RREF) ---- *)

  fun echelonForm (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr)
      : {echelon : 'a csr, pivots : int vector, rank : int} =
    let
      val () = validateBudget ("SparseExactCore.echelonForm", bdg)
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val (m, n, rowsArr, initNnz) = extractCleanRows (isZero, a)
      val fillCap = fillLimitOf (bdg, initNnz)
      val maxIt = #maxIters bdg
    in
      if m = 0 orelse n = 0 orelse initNnz = 0 then
        {echelon = emptyCsr (m, n), pivots = emptyIntVec, rank = 0}
      else
        let
          val rowElim = Array.array (m, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rowsArr, r)))
          val colRows : int list array = Array.array (n, [])
          val () =
            let
              fun initR r =
                if r >= m then ()
                else
                  (List.app (fn (c, _) =>
                     Array.update (colRows, c, r :: Array.sub (colRows, c)))
                     (Array.sub (rowsArr, r));
                   initR (r + 1))
            in
              initR 0
            end

          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0
          val activeNnz = ref initNnz
          val echNnz = ref 0
          val steps = ref 0

          fun listActiveAtCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              fun filter ([], acc) = acc
                | filter (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      filter (rs, acc)
                    else
                      (case Array.sub (rowsArr, r) of
                         (c0, _) :: _ =>
                           if c0 = c then
                             (Array.update (scanStamp, r, st);
                              filter (rs, r :: acc))
                           else filter (rs, acc)
                       | [] => filter (rs, acc))
            in
              filter (Array.sub (colRows, c), [])
            end

          fun sparseSubRow (rRow : (int * 'a) list, pivRow : (int * 'a) list, mult : 'a)
              : (int * 'a) list * int * int list =
            let
              fun loop (xs, ys, accRev, dNnz, added) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added)
                | (x :: xs', []) => loop (xs', [], x :: accRev, dNnz, added)
                | ([], (cy, vy) :: ys') =>
                    let val vNew = subF (zeroV, mulF (mult, vy))
                    in
                      if isZero vNew then loop ([], ys', accRev, dNnz, added)
                      else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added)
                    end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then loop (xs', ys, (cx, vx) :: accRev, dNnz, added)
                    else if cy < cx then
                      let val vNew = subF (zeroV, mulF (mult, vy))
                      in
                        if isZero vNew then loop (xs, ys', accRev, dNnz, added)
                        else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added)
                      end
                    else
                      let val vNew = subF (vx, mulF (mult, vy))
                      in
                        if isZero vNew then loop (xs', ys', accRev, dNnz - 1, added)
                        else loop (xs', ys', (cx, vNew) :: accRev, dNnz, added)
                      end
            in
              loop (rRow, pivRow, [], 0, [])
            end

          fun forward (c : int, pivAccRev : (int * (int * 'a) list) list)
              : (int * (int * 'a) list) list =
            if c >= n then List.rev pivAccRev
            else
              let
                val cands = listActiveAtCol c
              in
                case cands of
                  [] => forward (c + 1, pivAccRev)
                | _ =>
                    let
                      fun pickMin ([], bestR, _) = bestR
                        | pickMin (r :: rs, bestR, bestD) =
                            let val d = Array.sub (rowDeg, r)
                            in
                              if d < bestD orelse (d = bestD andalso r < bestR) then
                                pickMin (rs, r, d)
                              else pickMin (rs, bestR, bestD)
                            end
                      val pivRow =
                        case cands of
                          r0 :: rs0 => pickMin (rs0, r0, Array.sub (rowDeg, r0))
                        | [] => 0
                      val rawPiv = Array.sub (rowsArr, pivRow)
                      val pivVal =
                        case rawPiv of
                          (_, v) :: _ => v
                        | [] => oneV
                      val normPiv =
                        List.map (fn (cc, vv) =>
                          if cc = c then (cc, oneV) else (cc, divF (vv, pivVal))) rawPiv
                      val pivLen = List.length normPiv
                      val () = Array.update (rowElim, pivRow, true)
                      val () = Array.update (rowDeg, pivRow, 0)
                      val () = Array.update (rowsArr, pivRow, [])
                      val () = activeNnz := !activeNnz - pivLen
                      val () = echNnz := !echNnz + pivLen
                      val () = steps := !steps + 1
                      val () = checkIters ("SparseExactCore.echelonForm", maxIt, !steps)
                      val () = checkFill ("SparseExactCore.echelonForm", fillCap, !echNnz + !activeNnz)
                      fun elimTarget r =
                        if r = pivRow orelse Array.sub (rowElim, r) then ()
                        else
                          case Array.sub (rowsArr, r) of
                            (c0, ev) :: _ =>
                              if c0 <> c then ()
                              else
                                let
                                  val (newR, dNnz, added) = sparseSubRow (Array.sub (rowsArr, r), normPiv, ev)
                                  val () = activeNnz := !activeNnz + dNnz
                                  val () = steps := !steps + 1
                                  val () = checkIters ("SparseExactCore.echelonForm", maxIt, !steps)
                                  val () = checkFill ("SparseExactCore.echelonForm", fillCap, !echNnz + !activeNnz)
                                  val () = Array.update (rowsArr, r, newR)
                                  val () = Array.update (rowDeg, r, List.length newR)
                                  val () = List.app (fn cc =>
                                    Array.update (colRows, cc, r :: Array.sub (colRows, cc))) added
                                in
                                  ()
                                end
                          | [] => ()
                      val () = List.app elimTarget cands
                    in
                      forward (c + 1, (c, normPiv) :: pivAccRev)
                    end
              end

          val pivPairs = forward (0, [])
          val rRank = List.length pivPairs
          val pivColsArr = Array.array (rRank, 0)
          val echRows : (int * 'a) list array = Array.array (rRank, [])
          val pivIdxOfCol = Array.array (n, ~1)
          val () =
            let
              fun fill (_, []) = ()
                | fill (i, (pc, rList) :: rest) =
                    (Array.update (pivColsArr, i, pc);
                     Array.update (echRows, i, rList);
                     Array.update (pivIdxOfCol, pc, i);
                     fill (i + 1, rest))
            in
              fill (0, pivPairs)
            end

          (* Static index of earlier rows i < j containing pivot column pivCols[j] *)
          val rowsWithPiv : int list array = Array.array (rRank, [])
          val () =
            let
              fun indexRow i =
                if i >= rRank then ()
                else
                  let
                    val pi = Array.sub (pivColsArr, i)
                  in
                    List.app (fn (c, _) =>
                      if c > pi then
                        let val j = Array.sub (pivIdxOfCol, c)
                        in
                          if j >= 0 then
                            Array.update (rowsWithPiv, j, i :: Array.sub (rowsWithPiv, j))
                          else ()
                        end
                      else ()) (Array.sub (echRows, i));
                    indexRow (i + 1)
                  end
            in
              indexRow 0
            end

          (* Jordan backward elimination: bottom-up from j = rRank - 1 down to 1 *)
          val () =
            let
              fun backLoop j =
                if j < 1 then ()
                else
                  let
                    val pj = Array.sub (pivColsArr, j)
                    val rowJ = Array.sub (echRows, j)
                    fun elimRow i =
                      let
                        val rowI = Array.sub (echRows, i)
                      in
                        case findColVal (rowI, pj) of
                          NONE => ()
                        | SOME ev =>
                            let
                              val (newI, dNnz, _) = sparseSubRow (rowI, rowJ, ev)
                              val () = echNnz := !echNnz + dNnz
                              val () = steps := !steps + 1
                              val () = checkIters ("SparseExactCore.echelonForm", maxIt, !steps)
                              val () = checkFill ("SparseExactCore.echelonForm", fillCap, !echNnz)
                            in
                              Array.update (echRows, i, newI)
                            end
                      end
                  in
                    List.app elimRow (Array.sub (rowsWithPiv, j));
                    backLoop (j - 1)
                  end
            in
              backLoop (rRank - 1)
            end

          val finalRows : (int * 'a) list array = Array.tabulate (m, fn i =>
            if i < rRank then Array.sub (echRows, i) else [])
        in
          {
            echelon = rowsArrayToCsr (zeroV, m, n, finalRows),
            pivots = Array.vector pivColsArr,
            rank = rRank
          }
        end
    end

  (* ---- Triangular Solvers Over LU (Left & Right) ---- *)

  (* Solve y * L = z where L is m x m unit lower-triangular CSR.
     Row-wise backward scatter: no transpose needed. *)
  fun solveLeftL (ctx : 'a RC.field_ctx, lMat : 'a csr, z : 'a array, m : int) : 'a array =
    let
      val rCtx = #ring ctx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val isZero = #isZero rCtx
      val rp = #rowPtr lMat
      val ci = #colIdx lMat
      val vs = #values lMat
      val acc = Array.tabulate (m, fn i => Array.sub (z, i))
      fun rowLoop i =
        if i < 0 then ()
        else
          let
            val yi = Array.sub (acc, i)
          in
            if isZero yi then rowLoop (i - 1)
            else
              let
                val lo = Vector.sub (rp, i)
                val hi = Vector.sub (rp, i + 1)
                fun scatter k =
                  if k >= hi then ()
                  else
                    let val col = Vector.sub (ci, k)
                    in
                      if col < i then
                        (Array.update (acc, col, subF (Array.sub (acc, col), mulF (yi, Vector.sub (vs, k))));
                         scatter (k + 1))
                      else scatter (k + 1)
                    end
              in
                scatter lo;
                rowLoop (i - 1)
              end
          end
      val () = rowLoop (m - 1)
    in
      acc
    end

  (* Solve z * U = bQ for z[0..rRank-1] and check consistency on columns rRank..n-1.
     U is m x n upper-trapezoidal CSR (rows 0..rRank-1 nonzero with U[i, i] <> 0).
     Returns SOME zArr (length m, with z[rRank..m-1] = 0) if consistent, else NONE. *)
  fun solveLeftU (ctx : 'a RC.field_ctx, uMat : 'a csr, bQ : 'a array, m : int, n : int, rRank : int)
      : 'a array option =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val rp = #rowPtr uMat
      val ci = #colIdx uMat
      val vs = #values uMat
      val acc = Array.tabulate (n, fn j => Array.sub (bQ, j))
      val z = Array.array (m, zeroV)
      fun rowLoop i =
        if i >= rRank then true
        else
          let
            val lo = Vector.sub (rp, i)
            val hi = Vector.sub (rp, i + 1)
            fun findDiag k =
              if k >= hi then NONE
              else
                let val c = Vector.sub (ci, k)
                in
                  if c = i then SOME (k, Vector.sub (vs, k))
                  else if c > i then NONE
                  else findDiag (k + 1)
                end
          in
            case findDiag lo of
              NONE => false
            | SOME (diagK, diagV) =>
                let
                  val zi = divF (Array.sub (acc, i), diagV)
                  val () = Array.update (z, i, zi)
                  val () =
                    if isZero zi then ()
                    else
                      let
                        fun scatter k =
                          if k >= hi then ()
                          else
                            let val j = Vector.sub (ci, k)
                            in
                              if j > i then
                                Array.update (acc, j, subF (Array.sub (acc, j), mulF (zi, Vector.sub (vs, k))))
                              else ();
                              scatter (k + 1)
                            end
                      in
                        scatter (diagK + 1)
                      end
                in
                  rowLoop (i + 1)
                end
          end
      fun checkRem j =
        if j >= n then true
        else if isZero (Array.sub (acc, j)) then checkRem (j + 1)
        else false
    in
      if rowLoop 0 andalso checkRem rRank then SOME z
      else NONE
    end

  (* Back substitution U * w = z for w[0..rRank-1] given w[rRank..n-1] already set. *)
  fun backSubstU (ctx : 'a RC.field_ctx, uMat : 'a csr, z : 'a array, w : 'a array, rRank : int) : unit =
    let
      val rCtx = #ring ctx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val rp = #rowPtr uMat
      val ci = #colIdx uMat
      val vs = #values uMat
      fun rowLoop i =
        if i < 0 then ()
        else
          let
            val lo = Vector.sub (rp, i)
            val hi = Vector.sub (rp, i + 1)
            fun sumOff (k, diagOpt, acc) =
              if k >= hi then (diagOpt, acc)
              else
                let
                  val c = Vector.sub (ci, k)
                  val v = Vector.sub (vs, k)
                in
                  if c = i then sumOff (k + 1, SOME v, acc)
                  else if c > i then sumOff (k + 1, diagOpt, subF (acc, mulF (v, Array.sub (w, c))))
                  else sumOff (k + 1, diagOpt, acc)
                end
            val (diagOpt, rhsAcc) = sumOff (lo, NONE, Array.sub (z, i))
            val diagV =
              case diagOpt of
                SOME dv => dv
              | NONE => E.raiseError (E.Singular, "SparseExactCore.backSubstU", "zero diagonal pivot in U")
          in
            Array.update (w, i, divF (rhsAcc, diagV));
            rowLoop (i - 1)
          end
    in
      rowLoop (rRank - 1)
    end

  fun solveLuLeftVec (ctx : 'a RC.field_ctx, lu : 'a lu_result, bVec : 'a vector, m : int, n : int)
      : 'a vector option =
    let
      val zeroV = #zero (#ring ctx)
      val rp = #rowPerm lu
      val cp = #colPerm lu
      val bQ = Array.tabulate (n, fn j => Vector.sub (bVec, Vector.sub (cp, j)))
    in
      case solveLeftU (ctx, #u lu, bQ, m, n, #rank lu) of
        NONE => NONE
      | SOME z =>
          let
            val y = solveLeftL (ctx, #l lu, z, m)
            val x = Array.array (m, zeroV)
            fun unperm i =
              if i >= m then ()
              else (Array.update (x, Vector.sub (rp, i), Array.sub (y, i)); unperm (i + 1))
            val () = unperm 0
          in
            SOME (Array.vector x)
          end
    end

  fun extractLeftNullFromLu (ctx : 'a RC.field_ctx, lu : 'a lu_result, m : int) : 'a vector list =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val rRank = #rank lu
      val rp = #rowPerm lu
      fun buildFree (f, accRev) =
        if f >= m then List.rev accRev
        else
          let
            val z = Array.array (m, zeroV)
            val () = Array.update (z, f, oneV)
            val y = solveLeftL (ctx, #l lu, z, m)
            val x = Array.array (m, zeroV)
            fun unperm i =
              if i >= m then ()
              else (Array.update (x, Vector.sub (rp, i), Array.sub (y, i)); unperm (i + 1))
            val () = unperm 0
          in
            buildFree (f + 1, Array.vector x :: accRev)
          end
    in
      buildFree (rRank, [])
    end

  fun extractRightNullFromLu (ctx : 'a RC.field_ctx, lu : 'a lu_result, n : int) : 'a vector list =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val rRank = #rank lu
      val cp = #colPerm lu
      val zZero = Array.array (n, zeroV)
      fun buildFree (f, accRev) =
        if f >= n then List.rev accRev
        else
          let
            val w = Array.array (n, zeroV)
            val () = Array.update (w, f, oneV)
            val () = backSubstU (ctx, #u lu, zZero, w, rRank)
            val v = Array.array (n, zeroV)
            fun unperm j =
              if j >= n then ()
              else (Array.update (v, Vector.sub (cp, j), Array.sub (w, j)); unperm (j + 1))
            val () = unperm 0
          in
            buildFree (f + 1, Array.vector v :: accRev)
          end
    in
      buildFree (rRank, [])
    end

  (* ---- Rank, Det, Left/Right Nullspace, SolveLeft, SolveAllLeft ---- *)

  fun rank (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr) : int =
    let
      val () = validateBudget ("SparseExactCore.rank", bdg)
    in
      if #nrows a = 0 orelse #ncols a = 0 then 0
      else #rank (markowitzLu bdg ctx a)
    end

  fun det (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr) : 'a =
    let
      val () = validateBudget ("SparseExactCore.det", bdg)
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val m = #nrows a
      val n = #ncols a
    in
      if m <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.det",
          "expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
      else if n = 0 then oneV
      else
        let
          val lu = markowitzLu bdg ctx a
        in
          if #rank lu < n then zeroV
          else
            let
              val uMat = #u lu
              val rp = #rowPtr uMat
              val ci = #colIdx uMat
              val vs = #values uMat
              fun diagAt i =
                let
                  val lo = Vector.sub (rp, i)
                  val hi = Vector.sub (rp, i + 1)
                  fun loop k =
                    if k >= hi then zeroV
                    else if Vector.sub (ci, k) = i then Vector.sub (vs, k)
                    else loop (k + 1)
                in
                  loop lo
                end
              fun prodLoop (i, acc) =
                if i >= n then acc
                else prodLoop (i + 1, #mul rCtx (acc, diagAt i))
              val rawDet = prodLoop (0, oneV)
            in
              if #pivSign lu < 0 then #neg rCtx rawDet else rawDet
            end
        end
    end

  fun stdBasis (rCtx : 'a RC.ring_ctx, dim : int) : 'a vector list =
    let
      val zeroV = #zero rCtx
      val oneV = #one rCtx
    in
      List.tabulate (dim, fn i =>
        Vector.tabulate (dim, fn k => if k = i then oneV else zeroV))
    end

  fun leftNullspace (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr) : 'a vector list =
    let
      val () = validateBudget ("SparseExactCore.leftNullspace", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if m = 0 then []
      else if n = 0 then stdBasis (#ring ctx, m)
      else extractLeftNullFromLu (ctx, markowitzLu bdg ctx a, m)
    end

  fun rightNullspace (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr) : 'a vector list =
    let
      val () = validateBudget ("SparseExactCore.rightNullspace", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if n = 0 then []
      else if m = 0 then stdBasis (#ring ctx, n)
      else extractRightNullFromLu (ctx, markowitzLu bdg ctx a, n)
    end

  fun solveLeft (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr, b : 'a vector) : 'a vector option =
    let
      val () = validateBudget ("SparseExactCore.solveLeft", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if m <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.solveLeft",
          "expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
      else if Vector.length b <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.solveLeft",
          "rhs vector length " ^ Int.toString (Vector.length b) ^ " <> " ^ Int.toString n)
      else if n = 0 then
        SOME (Vector.fromList [])
      else
        let
          val lu = markowitzLu bdg ctx a
        in
          if #rank lu < n then NONE
          else solveLuLeftVec (ctx, lu, b, n, n)
        end
    end

  fun solveAllLeft (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr, b : 'a vector)
      : {particular : 'a vector, nullBasis : 'a vector list} option =
    let
      val () = validateBudget ("SparseExactCore.solveAllLeft", bdg)
      val rCtx = #ring ctx
      val m = #nrows a
      val n = #ncols a
    in
      if Vector.length b <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.solveAllLeft",
          "rhs vector length " ^ Int.toString (Vector.length b) ^ " <> cols " ^ Int.toString n)
      else if n = 0 then
        SOME {
          particular = Vector.tabulate (m, fn _ => #zero rCtx),
          nullBasis = stdBasis (rCtx, m)
        }
      else if m = 0 then
        let
          val allZero = Vector.foldl (fn (v, acc) => acc andalso #isZero rCtx v) true b
        in
          if allZero then SOME {particular = Vector.fromList [], nullBasis = []}
          else NONE
        end
      else
        let
          val lu = markowitzLu bdg ctx a
        in
          case solveLuLeftVec (ctx, lu, b, m, n) of
            NONE => NONE
          | SOME part =>
              SOME {particular = part, nullBasis = extractLeftNullFromLu (ctx, lu, m)}
        end
    end

  (* ---- Structured Gaussian Elimination ---- *)

  fun structuredGe (bdg : budget) (ctx : 'a RC.field_ctx) (a : 'a csr)
      : {reduced : 'a csr, elimOrder : int vector} =
    let
      val () = validateBudget ("SparseExactCore.structuredGe", bdg)
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val (m, n, rowsArr, initNnz) = extractCleanRows (isZero, a)
      val fillCap = fillLimitOf (bdg, initNnz)
      val maxIt = #maxIters bdg
    in
      if m = 0 orelse n = 0 then
        {reduced = emptyCsr (m, n), elimOrder = emptyIntVec}
      else
        let
          val rowElim = Array.array (m, false)
          val colElim = Array.array (n, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rowsArr, r)))
          val colDeg = Array.array (n, 0)
          val colRows : int list array = Array.array (n, [])
          val () =
            let
              fun initR r =
                if r >= m then ()
                else
                  (List.app (fn (c, _) =>
                     (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                      Array.update (colRows, c, r :: Array.sub (colRows, c))))
                     (Array.sub (rowsArr, r));
                   initR (r + 1))
            in
              initR 0
            end

          val deg1Rows : int list ref = ref []
          val deg1Cols : int list ref = ref []
          val deg2Rows : int list ref = ref []
          val () =
            let
              fun rLoop r =
                if r >= m then ()
                else
                  (case Array.sub (rowDeg, r) of
                     1 => deg1Rows := r :: !deg1Rows
                   | 2 => deg2Rows := r :: !deg2Rows
                   | _ => ();
                   rLoop (r + 1))
              fun cLoop c =
                if c >= n then ()
                else
                  (if Array.sub (colDeg, c) = 1 then deg1Cols := c :: !deg1Cols else ();
                   cLoop (c + 1))
            in
              rLoop 0;
              cLoop 0
            end

          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0
          val activeNnz = ref initNnz
          val elimRev : int list ref = ref []

          fun listRowActiveCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              val raw = Array.sub (colRows, c)
              fun loop ([], acc) = acc
                | loop (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      loop (rs, acc)
                    else
                      let
                        fun hasC [] = false
                          | hasC ((cc, _) :: rest) =
                              if cc = c then true else if cc > c then false else hasC rest
                      in
                        if hasC (Array.sub (rowsArr, r)) then
                          (Array.update (scanStamp, r, st); loop (rs, r :: acc))
                        else
                          loop (rs, acc)
                      end
              val clean = loop (raw, [])
            in
              if List.length raw > 2 * Array.sub (colDeg, c) + 8 then
                Array.update (colRows, c, clean)
              else ();
              clean
            end

          fun popLightPivot () : (int * int * 'a) option =
            let
              fun popR1 () =
                case !deg1Rows of
                  [] => NONE
                | r :: rs =>
                    (deg1Rows := rs;
                     if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 1 then popR1 ()
                     else
                       case Array.sub (rowsArr, r) of
                         [(c, v)] => SOME (r, c, v)
                       | _ => popR1 ())
              fun popC1 () =
                case !deg1Cols of
                  [] => NONE
                | c :: cs =>
                    (deg1Cols := cs;
                     if Array.sub (colElim, c) orelse Array.sub (colDeg, c) <> 1 then popC1 ()
                     else
                       case listRowActiveCol c of
                         [r] =>
                           (case findColVal (Array.sub (rowsArr, r), c) of
                              SOME vv => SOME (r, c, vv)
                            | NONE => popC1 ())
                       | _ => popC1 ())
              fun popR2 () =
                case !deg2Rows of
                  [] => NONE
                | r :: rs =>
                    (deg2Rows := rs;
                     if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 2 then popR2 ()
                     else
                       case Array.sub (rowsArr, r) of
                         [(c1, v1), (c2, v2)] =>
                           let
                             val cd1 = Array.sub (colDeg, c1)
                             val cd2 = Array.sub (colDeg, c2)
                           in
                             if cd1 <= 2 andalso cd1 <= cd2 then SOME (r, c1, v1)
                             else if cd2 <= 2 then SOME (r, c2, v2)
                             else popR2 ()
                           end
                       | _ => popR2 ())
            in
              case popR1 () of
                SOME p => SOME p
              | NONE =>
                  (case popC1 () of
                     SOME p => SOME p
                   | NONE => popR2 ())
            end

          fun mergeRow (rRow, pivRow, pivCol, mult) =
            let
              fun loop (xs, ys, accRev, dNnz, added, removed) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added, removed)
                | ((cx, vx) :: xs', []) =>
                    if cx = pivCol then loop (xs', [], accRev, dNnz - 1, added, cx :: removed)
                    else loop (xs', [], (cx, vx) :: accRev, dNnz, added, removed)
                | ([], (cy, vy) :: ys') =>
                    if cy = pivCol then loop ([], ys', accRev, dNnz, added, removed)
                    else
                      let val vNew = subF (zeroV, mulF (mult, vy))
                      in
                        if isZero vNew then loop ([], ys', accRev, dNnz, added, removed)
                        else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                      end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then
                      if cx = pivCol then loop (xs', ys, accRev, dNnz - 1, added, cx :: removed)
                      else loop (xs', ys, (cx, vx) :: accRev, dNnz, added, removed)
                    else if cy < cx then
                      if cy = pivCol then loop (xs, ys', accRev, dNnz, added, removed)
                      else
                        let val vNew = subF (zeroV, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs, ys', accRev, dNnz, added, removed)
                          else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                        end
                    else
                      if cx = pivCol then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                      else
                        let val vNew = subF (vx, mulF (mult, vy))
                        in
                          if isZero vNew then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                          else loop (xs', ys', (cx, vNew) :: accRev, dNnz, added, removed)
                        end
            in
              loop (rRow, pivRow, [], 0, [], [])
            end

          fun sgeLoop (stepCount : int) : unit =
            case popLightPivot () of
              NONE => ()
            | SOME (pivRow, pivCol, pivVal) =>
                let
                  val () = checkIters ("SparseExactCore.structuredGe", maxIt, stepCount + 1)
                  val pivRowList = Array.sub (rowsArr, pivRow)
                  val () = activeNnz := !activeNnz - List.length pivRowList
                  val () = Array.update (rowElim, pivRow, true)
                  val () = Array.update (colElim, pivCol, true)
                  val () = Array.update (rowDeg, pivRow, 0)
                  val () = Array.update (rowsArr, pivRow, [])
                  val () = elimRev := pivRow :: !elimRev
                  val () = List.app (fn (c, _) =>
                    let val cd' = Array.sub (colDeg, c) - 1
                    in
                      Array.update (colDeg, c, cd');
                      if cd' = 1 andalso not (Array.sub (colElim, c)) then
                        deg1Cols := c :: !deg1Cols
                      else ()
                    end) pivRowList
                  val targets = listRowActiveCol pivCol
                  fun upd r =
                    if Array.sub (rowElim, r) then ()
                    else
                      case findColVal (Array.sub (rowsArr, r), pivCol) of
                        NONE => ()
                      | SOME ev =>
                          let
                            val mult = divF (ev, pivVal)
                            val (newR, dNnz, added, removed) =
                              mergeRow (Array.sub (rowsArr, r), pivRowList, pivCol, mult)
                            val () = activeNnz := !activeNnz + dNnz
                            val () = checkFill ("SparseExactCore.structuredGe", fillCap, !activeNnz)
                            val () = Array.update (rowsArr, r, newR)
                            val nd = List.length newR
                            val () = Array.update (rowDeg, r, nd)
                            val () =
                              case nd of
                                1 => deg1Rows := r :: !deg1Rows
                              | 2 => deg2Rows := r :: !deg2Rows
                              | _ => ()
                            val () = List.app (fn c =>
                              (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                               Array.update (colRows, c, r :: Array.sub (colRows, c)))) added
                            val () = List.app (fn c =>
                              if c = pivCol then ()
                              else
                                let val cd' = Array.sub (colDeg, c) - 1
                                in
                                  Array.update (colDeg, c, cd');
                                  if cd' = 1 andalso not (Array.sub (colElim, c)) then
                                    deg1Cols := c :: !deg1Cols
                                  else ()
                                end) removed
                          in
                            ()
                          end
                  val () = List.app upd targets
                in
                  sgeLoop (stepCount + 1)
                end

          val () = sgeLoop 0

          val kElim = List.length (!elimRev)
          val mRem = m - kElim
          val nRem = n - kElim
          val colMap = Array.array (n, ~1)
          val () =
            let
              fun assignC (c, idx) =
                if c >= n then ()
                else if Array.sub (colElim, c) then assignC (c + 1, idx)
                else (Array.update (colMap, c, idx); assignC (c + 1, idx + 1))
            in
              assignC (0, 0)
            end
          val redRows : (int * 'a) list array = Array.array (mRem, [])
          val () =
            let
              fun assignR (r, rr) =
                if r >= m then ()
                else if Array.sub (rowElim, r) then assignR (r + 1, rr)
                else
                  let
                    val mapped =
                      List.mapPartial (fn (c, v) =>
                        let val c' = Array.sub (colMap, c)
                        in if c' >= 0 then SOME (c', v) else NONE end)
                        (Array.sub (rowsArr, r))
                  in
                    Array.update (redRows, rr, mapped);
                    assignR (r + 1, rr + 1)
                  end
            in
              assignR (0, 0)
            end
        in
          {
            reduced = rowsArrayToCsr (zeroV, mRem, nRem, redRows),
            elimOrder = Vector.fromList (List.rev (!elimRev))
          }
        end
    end

  (* ---- Field Vector, Random, Berlekamp-Massey & Sigma-Basis Helpers ---- *)

  fun randomFieldVal (ctx : 'a RC.field_ctx, nonzero : bool, st : Random.gen) : 'a * Random.gen =
    let
      val rCtx = #ring ctx
      val p = #characteristic rCtx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val isZero = #isZero rCtx
      val fromInt = #fromInt rCtx
      val (w, st1) = Random.word64 st
    in
      if p = twoI then
        let
          val b = if nonzero then true else (Word64.andb (w, 0w1) = 0w1)
        in
          (if b then oneV else zeroV, st1)
        end
      else if IntInf.> (p, twoI) then
        let
          val (w2, st2) = Random.word64 st1
          val combined = IntInf.+ (IntInf.<< (Word64.toLargeInt w, 0w64), Word64.toLargeInt w2)
          val v =
            if nonzero then
              let val pm1 = IntInf.- (p, oneI)
              in IntInf.+ (oneI, IntInf.mod (combined, pm1)) end
            else
              IntInf.mod (combined, p)
          val cand = fromInt v
        in
          (if nonzero andalso isZero cand then oneV else cand, st2)
        end
      else
        let
          val mag = Word64.toInt (Word64.mod (w, 0w97))
          val signNeg = Word64.andb (Word64.>> (w, 0w62), 0w1) = 0w1
          val k =
            if nonzero then
              let val m1 = mag + 1
              in if signNeg then ~m1 else m1 end
            else if signNeg then ~mag else mag
          val cand = fromInt (IntInf.fromInt k)
        in
          (if nonzero andalso isZero cand then oneV else cand, st1)
        end
    end

  fun randomFieldVec (ctx : 'a RC.field_ctx, n : int, nonzero : bool, st0 : Random.gen)
      : 'a array * Random.gen =
    let
      val arr = Array.array (n, #zero (#ring ctx))
      fun loop (i, st) =
        if i >= n then st
        else
          let val (v, st') = randomFieldVal (ctx, nonzero, st)
          in Array.update (arr, i, v); loop (i + 1, st') end
      val stEnd = loop (0, st0)
    in
      (arr, stEnd)
    end

  fun spmvLeftArr (rCtx : 'a RC.ring_ctx, m : int, n : int, rowsArr : (int * 'a) list array, v : 'a array)
      : 'a array =
    let
      val zeroV = #zero rCtx
      val addF = #add rCtx
      val mulF = #mul rCtx
      val isZero = #isZero rCtx
      val out = Array.array (n, zeroV)
      fun loop i =
        if i >= m then ()
        else
          let val vi = Array.sub (v, i)
          in
            if isZero vi then loop (i + 1)
            else
              (List.app (fn (c, aic) =>
                 Array.update (out, c, addF (Array.sub (out, c), mulF (vi, aic))))
                 (Array.sub (rowsArr, i));
               loop (i + 1))
          end
      val () = loop 0
    in
      out
    end

  fun spmvRightArr (rCtx : 'a RC.ring_ctx, m : int, rowsArr : (int * 'a) list array, x : 'a array)
      : 'a array =
    let
      val zeroV = #zero rCtx
      val addF = #add rCtx
      val mulF = #mul rCtx
      val out = Array.array (m, zeroV)
      fun loop i =
        if i >= m then ()
        else
          let
            fun dot ([], acc) = acc
              | dot ((c, v) :: rest, acc) = dot (rest, addF (acc, mulF (v, Array.sub (x, c))))
          in
            Array.update (out, i, dot (Array.sub (rowsArr, i), zeroV));
            loop (i + 1)
          end
      val () = loop 0
    in
      out
    end

  fun dotArr (rCtx : 'a RC.ring_ctx, n : int, u : 'a array, v : 'a array) : 'a =
    let
      val addF = #add rCtx
      val mulF = #mul rCtx
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, addF (acc, mulF (Array.sub (u, i), Array.sub (v, i))))
    in
      loop (0, #zero rCtx)
    end

  fun isAllZeroArr (rCtx : 'a RC.ring_ctx, arr : 'a array) : bool =
    let
      val isZero = #isZero rCtx
      val n = Array.length arr
      fun loop i =
        if i >= n then true
        else if isZero (Array.sub (arr, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun arrEqual (rCtx : 'a RC.ring_ctx, a : 'a array, b : 'a array) : bool =
    let
      val eq = #equal rCtx
      val n = Array.length a
      fun loop i =
        if i >= n then true
        else if eq (Array.sub (a, i), Array.sub (b, i)) then loop (i + 1)
        else false
    in
      Array.length b = n andalso loop 0
    end

  fun tryAddEchelon (ctx : 'a RC.field_ctx, n : int,
                     pivots : (int * 'a array) list ref, v : 'a array) : bool =
    let
      val rCtx = #ring ctx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val cur = Array.tabulate (n, fn i => Array.sub (v, i))
      fun reduce [] = ()
        | reduce ((pc, pRow) :: rest) =
            let val c = Array.sub (cur, pc)
            in
              if isZero c then reduce rest
              else
                let
                  val factor = divF (c, Array.sub (pRow, pc))
                  fun elim i =
                    if i >= n then ()
                    else
                      (Array.update (cur, i, subF (Array.sub (cur, i), mulF (factor, Array.sub (pRow, i))));
                       elim (i + 1))
                in
                  elim pc;
                  reduce rest
                end
            end
      val () = reduce (!pivots)
      fun firstNonZero i =
        if i >= n then NONE
        else if isZero (Array.sub (cur, i)) then firstNonZero (i + 1)
        else SOME i
      fun insertSorted (e as (pc, _), []) = [e]
        | insertSorted (e as (pc, _), (h as (hpc, _)) :: t) =
            if pc < hpc then e :: h :: t else h :: insertSorted (e, t)
    in
      case firstNonZero 0 of
        NONE => false
      | SOME pc => (pivots := insertSorted ((pc, cur), !pivots); true)
    end

  fun berlekampMassey (ctx : 'a RC.field_ctx, s : 'a vector) : 'a vector =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val addF = #add rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val nSeq = Vector.length s
      val cArr = Array.array (nSeq + 1, zeroV)
      val bArr = Array.array (nSeq + 1, zeroV)
      val () = Array.update (cArr, 0, oneV)
      val () = Array.update (bArr, 0, oneV)
      val cDeg = ref 0
      val bDeg = ref 0
      val lLen = ref 0
      val mStep = ref 1
      val bScale = ref oneV
      fun step k =
        if k >= nSeq then ()
        else
          let
            fun discLoop (i, acc) =
              if i > !lLen then acc
              else discLoop (i + 1, addF (acc, mulF (Array.sub (cArr, i), Vector.sub (s, k - i))))
            val d = discLoop (0, zeroV)
          in
            if isZero d then
              (mStep := !mStep + 1; step (k + 1))
            else
              let
                val coeff = divF (d, !bScale)
                val tCopy = Array.tabulate (!cDeg + 1, fn i => Array.sub (cArr, i))
                val tDeg = !cDeg
                val newCDeg = Int.max (!cDeg, !bDeg + !mStep)
                fun updC i =
                  if i > !bDeg then ()
                  else
                    let
                      val idx = i + !mStep
                      val cur = Array.sub (cArr, idx)
                      val bv = Array.sub (bArr, i)
                    in
                      Array.update (cArr, idx, subF (cur, mulF (coeff, bv)));
                      updC (i + 1)
                    end
                val () = updC 0
                val () = cDeg := newCDeg
              in
                if 2 * !lLen <= k then
                  (lLen := k + 1 - !lLen;
                   let
                     fun cpB i =
                       if i > tDeg then ()
                       else (Array.update (bArr, i, Array.sub (tCopy, i)); cpB (i + 1))
                     fun clrB i =
                       if i > !bDeg then ()
                       else (Array.update (bArr, i, zeroV); clrB (i + 1))
                   in
                     clrB (tDeg + 1);
                     cpB 0;
                     bDeg := tDeg
                   end;
                   bScale := d;
                   mStep := 1)
                else
                  mStep := !mStep + 1;
                step (k + 1)
              end
          end
      val () = step 0
      val l = !lLen
    in
      Vector.tabulate (l + 1, fn j => Array.sub (cArr, l - j))
    end

  fun polyTrim (rCtx : 'a RC.ring_ctx, p : 'a vector) : 'a vector =
    let
      val isZero = #isZero rCtx
      fun lastNz i =
        if i < 0 then ~1
        else if isZero (Vector.sub (p, i)) then lastNz (i - 1)
        else i
      val hi = lastNz (Vector.length p - 1)
    in
      if hi < 0 then Vector.fromList [#zero rCtx]
      else Vector.tabulate (hi + 1, fn i => Vector.sub (p, i))
    end

  fun polyMonic (ctx : 'a RC.field_ctx, p0 : 'a vector) : 'a vector =
    let
      val rCtx = #ring ctx
      val p = polyTrim (rCtx, p0)
      val d = Vector.length p - 1
      val lc = Vector.sub (p, d)
    in
      if #isZero rCtx lc then p
      else Vector.tabulate (d + 1, fn i => #divF ctx (Vector.sub (p, i), lc))
    end

  fun polyMul (rCtx : 'a RC.ring_ctx, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val zeroV = #zero rCtx
      val addF = #add rCtx
      val mulF = #mul rCtx
      val a = polyTrim (rCtx, a0)
      val b = polyTrim (rCtx, b0)
      val na = Vector.length a
      val nb = Vector.length b
      val out = Array.array (na + nb - 1, zeroV)
      fun loopI i =
        if i >= na then ()
        else
          let
            val ai = Vector.sub (a, i)
            fun loopJ j =
              if j >= nb then ()
              else
                (Array.update (out, i + j, addF (Array.sub (out, i + j), mulF (ai, Vector.sub (b, j))));
                 loopJ (j + 1))
          in
            loopJ 0;
            loopI (i + 1)
          end
      val () = loopI 0
    in
      polyTrim (rCtx, Array.vector out)
    end

  fun polyDivMod (ctx : 'a RC.field_ctx, a0 : 'a vector, b0 : 'a vector) : 'a vector * 'a vector =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val a = polyTrim (rCtx, a0)
      val b = polyTrim (rCtx, b0)
      val da = Vector.length a - 1
      val db = Vector.length b - 1
    in
      if db = 0 andalso isZero (Vector.sub (b, 0)) then
        E.raiseError (E.DivByZero, "SparseExactCore.polyDivMod", "polynomial division by zero")
      else if da < db then
        (Vector.fromList [zeroV], a)
      else
        let
          val rem = Array.tabulate (da + 1, fn i => Vector.sub (a, i))
          val quot = Array.array (da - db + 1, zeroV)
          val lcB = Vector.sub (b, db)
          fun loop i =
            if i < db then ()
            else
              let val c = Array.sub (rem, i)
              in
                if isZero c then loop (i - 1)
                else
                  let
                    val q = divF (c, lcB)
                    val shift = i - db
                    val () = Array.update (quot, shift, q)
                    fun subLoop j =
                      if j > db then ()
                      else
                        (Array.update (rem, shift + j, subF (Array.sub (rem, shift + j), mulF (q, Vector.sub (b, j))));
                         subLoop (j + 1))
                  in
                    subLoop 0;
                    loop (i - 1)
                  end
              end
          val () = loop da
        in
          (polyTrim (rCtx, Array.vector quot), polyTrim (rCtx, Array.vector rem))
        end
    end

  fun polyGcd (ctx : 'a RC.field_ctx, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val rCtx = #ring ctx
      val isZero = #isZero rCtx
      fun loop (x, y) =
        let val yt = polyTrim (rCtx, y)
        in
          if Vector.length yt = 1 andalso isZero (Vector.sub (yt, 0)) then
            polyMonic (ctx, x)
          else
            let val (_, rem) = polyDivMod (ctx, x, yt)
            in loop (yt, rem) end
        end
    in
      loop (polyTrim (rCtx, a0), polyTrim (rCtx, b0))
    end

  fun polyLcm (ctx : 'a RC.field_ctx, a0 : 'a vector, b0 : 'a vector) : 'a vector =
    let
      val rCtx = #ring ctx
      val a = polyTrim (rCtx, a0)
      val b = polyTrim (rCtx, b0)
      val isZero = #isZero rCtx
    in
      if (Vector.length a = 1 andalso isZero (Vector.sub (a, 0)))
         orelse (Vector.length b = 1 andalso isZero (Vector.sub (b, 0))) then
        Vector.fromList [#zero rCtx]
      else
        let
          val g = polyGcd (ctx, a, b)
          val (q, _) = polyDivMod (ctx, a, g)
        in
          polyMonic (ctx, polyMul (rCtx, q, b))
        end
    end

  (* ---- Las Vegas Scalar Wiedemann Left Solver (x * A = b) ---- *)

  fun wiedemannSolveLeft (bdg : budget) (ctx : 'a RC.field_ctx)
      (rng : Random.gen, a : 'a csr, b : 'a vector) : 'a vector option * Random.gen =
    let
      val () = validateBudget ("SparseExactCore.wiedemannSolveLeft", bdg)
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val addF = #add rCtx
      val mulF = #mul rCtx
      val negF = #neg rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val m = #nrows a
      val n = #ncols a
      val () =
        if m <> n then
          E.raiseError (E.DimensionMismatch, "SparseExactCore.wiedemannSolveLeft",
            "expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
        else if Vector.length b <> n then
          E.raiseError (E.DimensionMismatch, "SparseExactCore.wiedemannSolveLeft",
            "rhs length " ^ Int.toString (Vector.length b) ^ " <> " ^ Int.toString n)
        else ()
    in
      if n = 0 then (SOME (Vector.fromList []), rng)
      else
        let
          val maxIt = #maxIters bdg
          val (_, _, rowsArr, _) = extractCleanRows (isZero, a)
          val rhsArr = Array.tabulate (n, fn i => Vector.sub (b, i))
        in
          if isAllZeroArr (rCtx, rhsArr) then
            if rank bdg ctx a < n then (NONE, rng)
            else (SOME (Vector.tabulate (n, fn _ => zeroV)), rng)
          else
            let
              val seqLen = 2 * n + 2
              val () = checkIters ("SparseExactCore.wiedemannSolveLeft", maxIt, seqLen)
              val isChar2 = #characteristic rCtx = twoI
              val numProj = if isChar2 then 6 else 3
              val iterCount = ref 0

              fun tryRound (roundIdx : int, st : Random.gen) : 'a vector option * Random.gen =
                if roundIdx >= 4 then
                  (solveLeft bdg ctx (a, b), st)
                else
                  let
                    val (diagScale, st1) =
                      if roundIdx = 0 orelse isChar2 then
                        (Array.array (n, oneV), st)
                      else
                        randomFieldVec (ctx, n, true, st)
                    fun applyOp v =
                      let
                        val () = iterCount := !iterCount + 1
                        val () = checkIters ("SparseExactCore.wiedemannSolveLeft", maxIt, !iterCount)
                      in
                        if roundIdx = 0 orelse isChar2 then
                          spmvLeftArr (rCtx, n, n, rowsArr, v)
                        else
                          let
                            val vd = Array.tabulate (n, fn i => mulF (Array.sub (v, i), Array.sub (diagScale, i)))
                          in
                            spmvLeftArr (rCtx, n, n, rowsArr, vd)
                          end
                      end
                    fun mkProjs (p, stCur, accRev) =
                      if p >= numProj then (List.rev accRev, stCur)
                      else
                        let val (u, st') = randomFieldVec (ctx, n, false, stCur)
                        in mkProjs (p + 1, st', u :: accRev) end
                    val (projs, st2) = mkProjs (0, st1, [])
                    val seqArrs = List.map (fn _ => Array.array (seqLen, zeroV)) projs
                    fun krylovLoop (k, w) =
                      if k >= seqLen then ()
                      else
                        let
                          fun recProj ([], []) = ()
                            | recProj (u :: us, sArr :: sArrs) =
                                (Array.update (sArr, k, dotArr (rCtx, n, u, w));
                                 recProj (us, sArrs))
                            | recProj _ = ()
                          val () = recProj (projs, seqArrs)
                        in
                          if k + 1 < seqLen then krylovLoop (k + 1, applyOp w) else ()
                        end
                    val () = krylovLoop (0, rhsArr)
                    val polys = List.map (fn sArr => berlekampMassey (ctx, Array.vector sArr)) seqArrs
                    val minP =
                      case polys of
                        [] => Vector.fromList [oneV]
                      | p0 :: ps => List.foldl (fn (p, acc) => polyLcm (ctx, acc, p)) p0 ps
                    val deg = Vector.length minP - 1
                    val p0 = Vector.sub (minP, 0)
                  in
                    if deg <= 0 orelse isZero p0 then
                      tryRound (roundIdx + 1, st2)
                    else
                      let
                        val y = Array.tabulate (n, fn i => mulF (Vector.sub (minP, deg), Array.sub (rhsArr, i)))
                        fun horner j =
                          if j < 1 then ()
                          else
                            let
                              val my = applyOp y
                              val pj = Vector.sub (minP, j)
                              fun addScaled i =
                                if i >= n then ()
                                else
                                  (Array.update (y, i, addF (Array.sub (my, i), mulF (pj, Array.sub (rhsArr, i))));
                                   addScaled (i + 1))
                            in
                              addScaled 0;
                              horner (j - 1)
                            end
                        val () = horner (deg - 1)
                        val invNegP0 = divF (negF oneV, p0)
                        val xCand = Array.tabulate (n, fn i =>
                          let val yv = mulF (invNegP0, Array.sub (y, i))
                          in
                            if roundIdx = 0 orelse isChar2 then yv
                            else mulF (yv, Array.sub (diagScale, i))
                          end)
                        val checkB = spmvLeftArr (rCtx, n, n, rowsArr, xCand)
                      in
                        if arrEqual (rCtx, checkB, rhsArr) then
                          (SOME (Array.vector xCand), st2)
                        else
                          tryRound (roundIdx + 1, st2)
                      end
                  end
            in
              tryRound (0, rng)
            end
        end
    end

  (* ---- Generic Beckermann-Labahn Matrix Sigma-Basis ---- *)

  fun matrixSigmaBasis (ctx : 'a RC.field_ctx, mDim : int, nDim : int,
                        seqMats : 'a array array) : (int * 'a array vector) list =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val addF = #add rCtx
      val subF = #sub rCtx
      val mulF = #mul rCtx
      val divF = #divF ctx
      val isZero = #isZero rCtx
      val lLen = Array.length seqMats
      val totCols = mDim + nDim
      val fPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn deg =>
          let val arr = Array.array (nDim, zeroV)
          in if deg = 0 andalso j < nDim then Array.update (arr, j, oneV) else (); arr end))
      val rPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn deg =>
          let val arr = Array.array (mDim, zeroV)
          in if deg = 0 andalso j >= nDim then Array.update (arr, j - nDim, oneV) else (); arr end))
      val sdeg = Array.tabulate (totCols, fn j => if j < nDim then 0 else 1)
      val fDeg = Array.tabulate (totCols, fn j => if j < nDim then 0 else ~1)
      val rDeg = Array.tabulate (totCols, fn j => if j < nDim then ~1 else 0)
      val delta = Array.tabulate (totCols, fn _ => Array.array (mDim, zeroV))

      fun mulMatVec (mat : 'a array, vec : 'a array, acc : 'a array) : unit =
        let
          fun rLoop r =
            if r >= mDim then ()
            else
              let
                val base = r * nDim
                fun cLoop (c, s) =
                  if c >= nDim then s
                  else cLoop (c + 1, addF (s, mulF (Array.sub (mat, base + c), Array.sub (vec, c))))
              in
                Array.update (acc, r, cLoop (0, Array.sub (acc, r)));
                rLoop (r + 1)
              end
        in
          rLoop 0
        end

      fun stepSigma sigma =
        if sigma >= lLen then ()
        else
          let
            fun compDelta j =
              if j >= totCols then ()
              else
                let
                  val dj = Array.sub (delta, j)
                  fun zeroD r =
                    if r >= mDim then () else (Array.update (dj, r, zeroV); zeroD (r + 1))
                  val () = zeroD 0
                  val dMax = Int.min (Array.sub (fDeg, j), sigma)
                  val fj = Array.sub (fPoly, j)
                  fun sumT t =
                    if t > dMax then ()
                    else (mulMatVec (Array.sub (seqMats, sigma - t), Array.sub (fj, t), dj);
                          sumT (t + 1))
                  val () = sumT 0
                  val () =
                    if sigma <= Array.sub (rDeg, j) then
                      let
                        val rjs = Array.sub (Array.sub (rPoly, j), sigma)
                        fun subR r =
                          if r >= mDim then ()
                          else (Array.update (dj, r, subF (Array.sub (dj, r), Array.sub (rjs, r)));
                                subR (r + 1))
                      in
                        subR 0
                      end
                    else ()
                in
                  compDelta (j + 1)
                end
            val () = compDelta 0

            fun elimRow r =
              if r >= mDim then ()
              else
                let
                  fun findPivot (j, bestOpt) =
                    if j >= totCols then bestOpt
                    else
                      let
                        val dj = Array.sub (delta, j)
                        val v = Array.sub (dj, r)
                      in
                        if isZero v then findPivot (j + 1, bestOpt)
                        else
                          let val sd = Array.sub (sdeg, j)
                          in
                            case bestOpt of
                              NONE => findPivot (j + 1, SOME (j, sd, v))
                            | SOME (_, bsd, _) =>
                                if sd < bsd then findPivot (j + 1, SOME (j, sd, v))
                                else findPivot (j + 1, bestOpt)
                          end
                      end
                in
                  case findPivot (0, NONE) of
                    NONE => elimRow (r + 1)
                  | SOME (jStar, _, pivV) =>
                      let
                        val fjStar = Array.sub (fPoly, jStar)
                        val rjStar = Array.sub (rPoly, jStar)
                        val djStar = Array.sub (delta, jStar)
                        val fdStar = Array.sub (fDeg, jStar)
                        val rdStar = Array.sub (rDeg, jStar)
                        fun updCol j =
                          if j >= totCols then ()
                          else if j = jStar then updCol (j + 1)
                          else
                            let
                              val dj = Array.sub (delta, j)
                              val v = Array.sub (dj, r)
                            in
                              if isZero v then updCol (j + 1)
                              else
                                let
                                  val mult = divF (v, pivV)
                                  val fj = Array.sub (fPoly, j)
                                  val rj = Array.sub (rPoly, j)
                                  fun axpyArr (src, dst, len) =
                                    let
                                      fun kLoop k =
                                        if k >= len then ()
                                        else
                                          (Array.update (dst, k, subF (Array.sub (dst, k), mulF (mult, Array.sub (src, k))));
                                           kLoop (k + 1))
                                    in
                                      kLoop 0
                                    end
                                  fun updF t =
                                    if t > fdStar then ()
                                    else (axpyArr (Array.sub (fjStar, t), Array.sub (fj, t), nDim);
                                          updF (t + 1))
                                  fun updR t =
                                    if t > rdStar then ()
                                    else (axpyArr (Array.sub (rjStar, t), Array.sub (rj, t), mDim);
                                          updR (t + 1))
                                  val () = updF 0
                                  val () = updR 0
                                  val () =
                                    if fdStar > Array.sub (fDeg, j) then
                                      Array.update (fDeg, j, fdStar)
                                    else ()
                                  val () =
                                    if rdStar > Array.sub (rDeg, j) then
                                      Array.update (rDeg, j, rdStar)
                                    else ()
                                  val () = axpyArr (djStar, dj, mDim)
                                in
                                  updCol (j + 1)
                                end
                            end
                        val () = updCol 0
                        val () =
                          let
                            fun shiftArr (polyArr, curD, dim) =
                              let
                                fun sLoop t =
                                  if t < 1 then ()
                                  else
                                    (Array.copy {src = Array.sub (polyArr, t - 1),
                                                 dst = Array.sub (polyArr, t), di = 0};
                                     sLoop (t - 1))
                                val zArr = Array.sub (polyArr, 0)
                                fun clr k =
                                  if k >= dim then () else (Array.update (zArr, k, zeroV); clr (k + 1))
                              in
                                if curD >= 0 then
                                  (sLoop (Int.min (curD + 1, lLen)); clr 0)
                                else ()
                              end
                          in
                            shiftArr (fjStar, fdStar, nDim);
                            shiftArr (rjStar, rdStar, mDim);
                            if fdStar >= 0 then Array.update (fDeg, jStar, Int.min (fdStar + 1, lLen)) else ();
                            if rdStar >= 0 then Array.update (rDeg, jStar, Int.min (rdStar + 1, lLen)) else ();
                            Array.update (sdeg, jStar, Array.sub (sdeg, jStar) + 1);
                            let
                              fun clrD rr =
                                if rr >= mDim then ()
                                else (Array.update (djStar, rr, zeroV); clrD (rr + 1))
                            in
                              clrD 0
                            end
                          end
                      in
                        elimRow (r + 1)
                      end
                end
            val () = elimRow 0
          in
            stepSigma (sigma + 1)
          end

      val () = stepSigma 0
      val maxValidDeg = (lLen - 1) div 2 + 2
      fun collect (j, acc) =
        if j >= totCols then List.rev acc
        else
          let
            val sd = Array.sub (sdeg, j)
            val fd = Array.sub (fDeg, j)
          in
            if fd >= 0 andalso sd < lLen andalso sd <= maxValidDeg then
              let
                val fj = Array.sub (fPoly, j)
                val vecs = Vector.tabulate (sd + 1, fn t =>
                  if t <= fd then Array.tabulate (nDim, fn c => Array.sub (Array.sub (fj, t), c))
                  else Array.array (nDim, zeroV))
              in
                collect (j + 1, (sd, vecs) :: acc)
              end
            else
              collect (j + 1, acc)
          end
    in
      collect (0, [])
    end

  (* Build square m x m left operator for m x n matrix A (mapping v in K^m -> K^m):
     if n <= m -> pad v * A with zeros to length m;
     if n > m -> (v * A) * R where R is sparse random n x m. *)
  fun buildSquareLeftNullOp (ctx : 'a RC.field_ctx, m : int, n : int,
                             rowsArr : (int * 'a) list array, st0 : Random.gen)
      : ('a array -> 'a array) * Random.gen =
    let
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
    in
      if n <= m then
        (fn v =>
           let val yPart = spmvLeftArr (rCtx, m, n, rowsArr, v)
           in
             if n = m then yPart
             else Array.tabulate (m, fn i => if i < n then Array.sub (yPart, i) else zeroV)
           end,
         st0)
      else
        let
          (* Store R^T as m sparse rows of length n so ((v * A) * R)[j] = dot(rTRows[j], v * A) *)
          val rTRows : (int * 'a) list array = Array.array (m, [])
          val kPerRow = Int.min (5, n)
          fun mkR (i, st) =
            if i >= m then st
            else
              let
                fun pickCols (c, tries, stC, acc) =
                  if c >= kPerRow orelse tries >= 4 * kPerRow then (acc, stC)
                  else
                    let val (colIdx, st1) = Random.int (0, n - 1) stC
                    in
                      if List.exists (fn (cc, _) => cc = colIdx) acc then
                        pickCols (c, tries + 1, st1, acc)
                      else
                        let val (valF, st2) = randomFieldVal (ctx, true, st1)
                        in pickCols (c + 1, tries + 1, st2, (colIdx, valF) :: acc) end
                    end
                val (rList, st') = pickCols (0, 0, st, [])
              in
                Array.update (rTRows, i, rList);
                mkR (i + 1, st')
              end
          val stEnd = mkR (0, st0)
        in
          (fn v => spmvRightArr (rCtx, m, rTRows, spmvLeftArr (rCtx, m, n, rowsArr, v)), stEnd)
        end
    end

  (* ---- Block Wiedemann Left Nullspace ---- *)

  fun blockWiedemannNullspaceLeft (bdg : budget) (ctx : 'a RC.field_ctx)
      {blockSize : int, maxBasis : int} (rng : Random.gen, a : 'a csr)
      : 'a vector list * Random.gen =
    let
      val () = validateBudget ("SparseExactCore.blockWiedemannNullspaceLeft", bdg)
      val () =
        if blockSize < 1 then
          E.raiseError (E.Domain, "SparseExactCore.blockWiedemannNullspaceLeft",
            "blockSize must be >= 1, got " ^ Int.toString blockSize)
        else if maxBasis < 0 then
          E.raiseError (E.Domain, "SparseExactCore.blockWiedemannNullspaceLeft",
            "maxBasis must be >= 0, got " ^ Int.toString maxBasis)
        else ()
      val rCtx = #ring ctx
      val zeroV = #zero rCtx
      val oneV = #one rCtx
      val addF = #add rCtx
      val mulF = #mul rCtx
      val isZero = #isZero rCtx
      val m = #nrows a
      val n = #ncols a
    in
      if maxBasis = 0 orelse m = 0 then ([], rng)
      else if n = 0 then
        let
          val take = Int.min (maxBasis, m)
        in
          (List.tabulate (take, fn i =>
             Vector.tabulate (m, fn k => if k = i then oneV else zeroV)),
           rng)
        end
      else
        let
          val (_, _, rowsArr, _) = extractCleanRows (isZero, a)
          val effBlk = Int.min (blockSize, m)
          val mBlk = effBlk
          val nBlk = effBlk
          val lSeq = (m + mBlk - 1) div mBlk + (m + nBlk - 1) div nBlk + 6
          val workEntries = IntInf.* (IntInf.fromInt (2 * effBlk),
                                      IntInf.* (IntInf.fromInt effBlk, IntInf.fromInt (lSeq + 1)))
          val () =
            if IntInf.> (workEntries, IntInf.fromInt (#maxNnz bdg)) then
              E.raiseError (E.Budget, "SparseExactCore.blockWiedemannNullspaceLeft",
                "block Wiedemann workspace exceeds maxNnz")
            else ()
          val maxIt = #maxIters bdg
          val iterCount = ref 0
          val pivots : (int * 'a array) list ref = ref []
          val basisRev : 'a vector list ref = ref []
          val basisCount = ref 0

          fun checkAndRecord (w : 'a array) : bool =
            if !basisCount >= maxBasis then false
            else if isAllZeroArr (rCtx, w) then false
            else if not (isAllZeroArr (rCtx, spmvLeftArr (rCtx, m, n, rowsArr, w))) then false
            else if tryAddEchelon (ctx, m, pivots, w) then
              (basisRev := Array.vector w :: !basisRev;
               basisCount := !basisCount + 1;
               true)
            else false

          fun runRound (roundIdx, noProgressRounds, st) =
            if !basisCount >= maxBasis orelse noProgressRounds >= 2 orelse roundIdx >= 16 then
              st
            else
              let
                val countBefore = !basisCount
                val (opMulRaw, st1) = buildSquareLeftNullOp (ctx, m, n, rowsArr, st)
                fun opMul v =
                  (iterCount := !iterCount + 1;
                   checkIters ("SparseExactCore.blockWiedemannNullspaceLeft", maxIt, !iterCount);
                   opMulRaw v)
                fun mkBlock (numCols, stB) =
                  let
                    val colsArr = Array.array (numCols, Array.array (0, zeroV))
                    fun loop (c, stC) =
                      if c >= numCols then stC
                      else
                        let val (colArr, stC') = randomFieldVec (ctx, m, false, stC)
                        in Array.update (colsArr, c, colArr); loop (c + 1, stC') end
                    val stOut = loop (0, stB)
                  in
                    (colsArr, stOut)
                  end
                val (xCols, st2) = mkBlock (mBlk, st1)
                val (yCols, st3) = mkBlock (nBlk, st2)
                val () =
                  let
                    fun chkY c =
                      if c >= nBlk then ()
                      else (ignore (checkAndRecord (Array.sub (yCols, c))); chkY (c + 1))
                  in
                    chkY 0
                  end
                val zCols = Array.tabulate (nBlk, fn c => opMul (Array.sub (yCols, c)))
                val seqMats = Array.tabulate (lSeq, fn _ => Array.array (mBlk * nBlk, zeroV))
                fun genSeq k =
                  if k >= lSeq then ()
                  else
                    let
                      val sk = Array.sub (seqMats, k)
                      fun fillR r =
                        if r >= mBlk then ()
                        else
                          let
                            val xr = Array.sub (xCols, r)
                            val base = r * nBlk
                            fun fillC c =
                              if c >= nBlk then ()
                              else
                                (Array.update (sk, base + c, dotArr (rCtx, m, xr, Array.sub (zCols, c)));
                                 fillC (c + 1))
                          in
                            fillC 0;
                            fillR (r + 1)
                          end
                      val () = fillR 0
                    in
                      if k + 1 < lSeq then
                        let
                          fun advC c =
                            if c >= nBlk then ()
                            else (Array.update (zCols, c, opMul (Array.sub (zCols, c))); advC (c + 1))
                        in
                          advC 0;
                          genSeq (k + 1)
                        end
                      else ()
                    end
                val () = genSeq 0
                val polyCols = matrixSigmaBasis (ctx, mBlk, nBlk, seqMats)
                fun yLinComb (fVec : 'a array) : 'a array =
                  let
                    val out = Array.array (m, zeroV)
                    fun cLoop c =
                      if c >= nBlk then ()
                      else
                        let val fc = Array.sub (fVec, c)
                        in
                          if isZero fc then cLoop (c + 1)
                          else
                            let
                              val yc = Array.sub (yCols, c)
                              fun rLoop i =
                                if i >= m then ()
                                else
                                  (Array.update (out, i, addF (Array.sub (out, i), mulF (fc, Array.sub (yc, i))));
                                   rLoop (i + 1))
                            in
                              rLoop 0;
                              cLoop (c + 1)
                            end
                        end
                    val () = cLoop 0
                  in
                    out
                  end
                fun evalPoly (d, coeffs) =
                  if !basisCount >= maxBasis then ()
                  else
                    let
                      fun horner (j, w) =
                        if j > d then w
                        else
                          let
                            val bw = opMul w
                            val yfj = yLinComb (Vector.sub (coeffs, j))
                            val nextW = Array.tabulate (m, fn i => addF (Array.sub (bw, i), Array.sub (yfj, i)))
                          in
                            horner (j + 1, nextW)
                          end
                      val w0 = horner (1, yLinComb (Vector.sub (coeffs, 0)))
                      fun tryChain (steps, w) =
                        if steps > d + 1 orelse isAllZeroArr (rCtx, w) then ()
                        else if checkAndRecord w then ()
                        else tryChain (steps + 1, opMul w)
                    in
                      tryChain (0, w0)
                    end
                val () = List.app evalPoly polyCols
                val npr = if !basisCount > countBefore then 0 else noProgressRounds + 1
              in
                runRound (roundIdx + 1, npr, st3)
              end

          val stEnd = runRound (0, 0, rng)
          val () =
            if !basisCount < maxBasis andalso m <= 64 andalso n <= 64 then
              ((let
                  val lu = markowitzLu bdg ctx a
                  val trueNullity = m - #rank lu
                in
                  if !basisCount < Int.min (maxBasis, trueNullity) then
                    let
                      val extras = extractLeftNullFromLu (ctx, lu, m)
                      fun addExtras [] = ()
                        | addExtras (v :: vs) =
                            if !basisCount >= maxBasis then ()
                            else
                              (ignore (checkAndRecord (Array.tabulate (m, fn i => Vector.sub (v, i))));
                               addExtras vs)
                    in
                      addExtras extras
                    end
                  else ()
                end)
               handle E.Error {kind = E.Budget, ...} => ())
            else ()
        in
          (List.rev (!basisRev), stEnd)
        end
    end

  (* ---- 64-Bit Word64 Bit-Packed GF(2) Block Wiedemann Left Nullspace ---- *)

  fun gf2Bit64 (k : int) : Word64.word =
    Word64.<< (0w1, Word.fromInt k)

  fun parity64 (w : Word64.word) : Word64.word =
    let
      val w1 = Word64.xorb (w, Word64.>> (w, 0w32))
      val w2 = Word64.xorb (w1, Word64.>> (w1, 0w16))
      val w3 = Word64.xorb (w2, Word64.>> (w2, 0w8))
      val w4 = Word64.xorb (w3, Word64.>> (w3, 0w4))
      val w5 = Word64.xorb (w4, Word64.>> (w4, 0w2))
      val w6 = Word64.xorb (w5, Word64.>> (w5, 0w1))
    in
      Word64.andb (w6, 0w1)
    end

  fun gf2ExtractCleanRows (a : bool csr) : int * int * int list array =
    let
      val m = #nrows a
      val n = #ncols a
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      val rowsArr = Array.array (m, [])
      fun loopR r =
        if r >= m then ()
        else
          let
            val lo = Vector.sub (rp, r)
            val hi = Vector.sub (rp, r + 1)
            fun gather (k, acc) =
              if k < lo then acc
              else if Vector.sub (vs, k) then gather (k - 1, Vector.sub (ci, k) :: acc)
              else gather (k - 1, acc)
          in
            Array.update (rowsArr, r, gather (hi - 1, []));
            loopR (r + 1)
          end
      val () = loopR 0
    in
      (m, n, rowsArr)
    end

  (* Computes V * A where src[i] holds bit-packed row i of 64 row vectors (length m).
     Returns dst of length nCols where bit b of dst[c] is (v_b * A)[c]. *)
  fun gf2LeftBlockMul (rowsArr : int list array, m : int, nCols : int, src : Word64.word array)
      : Word64.word array =
    let
      val dst = Array.array (nCols, 0w0)
      fun loop i =
        if i >= m then ()
        else
          let val si = Array.sub (src, i)
          in
            if si = 0w0 then loop (i + 1)
            else
              (List.app (fn c =>
                 Array.update (dst, c, Word64.xorb (Array.sub (dst, c), si)))
                 (Array.sub (rowsArr, i));
               loop (i + 1))
          end
      val () = loop 0
    in
      dst
    end

  fun gf2CheckLeftZero (rowsArr : int list array, m : int, n : int, v : bool array) : bool =
    let
      val acc = Array.array (n, false)
      fun loop i =
        if i >= m then ()
        else
          (if Array.sub (v, i) then
             List.app (fn c => Array.update (acc, c, not (Array.sub (acc, c))))
               (Array.sub (rowsArr, i))
           else ();
           loop (i + 1))
      val () = loop 0
      fun allFalse j =
        if j >= n then true
        else if Array.sub (acc, j) then false
        else allFalse (j + 1)
    in
      allFalse 0
    end

  fun gf2TryAddEchelon (m : int, pivots : (int * Word64.word array) list ref, v : bool array) : bool =
    let
      val nWords = (m + 63) div 64
      val cur = Array.array (nWords, 0w0)
      val () =
        let
          fun pack i =
            if i >= m then ()
            else
              (if Array.sub (v, i) then
                 let val wIdx = i div 64 val bIdx = i mod 64
                 in Array.update (cur, wIdx, Word64.orb (Array.sub (cur, wIdx), gf2Bit64 bIdx)) end
               else ();
               pack (i + 1))
        in
          pack 0
        end
      fun getBit (arr, i) =
        Word64.andb (Array.sub (arr, i div 64), gf2Bit64 (i mod 64)) <> 0w0
      fun reduce [] = ()
        | reduce ((pc, pRow) :: rest) =
            if not (getBit (cur, pc)) then reduce rest
            else
              let
                val wStart = pc div 64
                fun xorW w =
                  if w >= nWords then ()
                  else (Array.update (cur, w, Word64.xorb (Array.sub (cur, w), Array.sub (pRow, w)));
                        xorW (w + 1))
              in
                xorW wStart;
                reduce rest
              end
      val () = reduce (!pivots)
      fun firstSetBit w =
        if w >= nWords then NONE
        else
          let val vW = Array.sub (cur, w)
          in
            if vW = 0w0 then firstSetBit (w + 1)
            else
              let
                fun scanB b =
                  if b >= 64 then firstSetBit (w + 1)
                  else if Word64.andb (vW, gf2Bit64 b) <> 0w0 then
                    let val idx = w * 64 + b
                    in if idx < m then SOME idx else NONE end
                  else scanB (b + 1)
              in
                scanB 0
              end
          end
      fun insertSorted (e as (pc, _), []) = [e]
        | insertSorted (e as (pc, _), (h as (hpc, _)) :: t) =
            if pc < hpc then e :: h :: t else h :: insertSorted (e, t)
    in
      case firstSetBit 0 of
        NONE => false
      | SOME pc => (pivots := insertSorted ((pc, cur), !pivots); true)
    end

  fun gf2SigmaBasis64 (seqMats : Word64.word array array) : (int * Word64.word array) list =
    let
      val lLen = Array.length seqMats
      val totCols = 128
      val fPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn t =>
          if t = 0 andalso j < 64 then gf2Bit64 j else 0w0))
      val rPoly = Array.tabulate (totCols, fn j =>
        Array.tabulate (lLen + 1, fn t =>
          if t = 0 andalso j >= 64 then gf2Bit64 (j - 64) else 0w0))
      val sdeg = Array.tabulate (totCols, fn j => if j < 64 then 0 else 1)
      val fDeg = Array.tabulate (totCols, fn j => if j < 64 then 0 else ~1)
      val rDeg = Array.tabulate (totCols, fn j => if j < 64 then ~1 else 0)
      val delta = Array.array (totCols, 0w0)

      fun matVec64 (sMat : Word64.word array, v : Word64.word) : Word64.word =
        if v = 0w0 then 0w0
        else
          let
            fun rLoop (r, acc) =
              if r >= 64 then acc
              else
                let val p = parity64 (Word64.andb (Array.sub (sMat, r), v))
                in rLoop (r + 1, Word64.orb (acc, Word64.<< (p, Word.fromInt r))) end
          in
            rLoop (0, 0w0)
          end

      fun stepSigma sigma =
        if sigma >= lLen then ()
        else
          let
            fun compD j =
              if j >= totCols then ()
              else
                let
                  val dMax = Int.min (Array.sub (fDeg, j), sigma)
                  val fj = Array.sub (fPoly, j)
                  fun sumT (t, acc) =
                    if t > dMax then acc
                    else sumT (t + 1, Word64.xorb (acc, matVec64 (Array.sub (seqMats, sigma - t), Array.sub (fj, t))))
                  val sAcc = sumT (0, 0w0)
                  val dVal =
                    if sigma <= Array.sub (rDeg, j) then
                      Word64.xorb (sAcc, Array.sub (Array.sub (rPoly, j), sigma))
                    else sAcc
                in
                  Array.update (delta, j, dVal);
                  compD (j + 1)
                end
            val () = compD 0

            fun elimRow r =
              if r >= 64 then ()
              else
                let
                  val mask = gf2Bit64 r
                  fun findPiv (j, bestOpt) =
                    if j >= totCols then bestOpt
                    else if Word64.andb (Array.sub (delta, j), mask) = 0w0 then findPiv (j + 1, bestOpt)
                    else
                      let val sd = Array.sub (sdeg, j)
                      in
                        case bestOpt of
                          NONE => findPiv (j + 1, SOME (j, sd))
                        | SOME (_, bsd) =>
                            if sd < bsd then findPiv (j + 1, SOME (j, sd))
                            else findPiv (j + 1, bestOpt)
                      end
                in
                  case findPiv (0, NONE) of
                    NONE => elimRow (r + 1)
                  | SOME (jStar, _) =>
                      let
                        val fjStar = Array.sub (fPoly, jStar)
                        val rjStar = Array.sub (rPoly, jStar)
                        val djStar = Array.sub (delta, jStar)
                        val fdStar = Array.sub (fDeg, jStar)
                        val rdStar = Array.sub (rDeg, jStar)
                        fun updCol j =
                          if j >= totCols then ()
                          else if j = jStar orelse Word64.andb (Array.sub (delta, j), mask) = 0w0 then
                            updCol (j + 1)
                          else
                            let
                              val fj = Array.sub (fPoly, j)
                              val rj = Array.sub (rPoly, j)
                              fun xorArr (src, dst, maxT) =
                                let
                                  fun tLoop t =
                                    if t > maxT then ()
                                    else (Array.update (dst, t, Word64.xorb (Array.sub (dst, t), Array.sub (src, t)));
                                          tLoop (t + 1))
                                in
                                  tLoop 0
                                end
                            in
                              xorArr (fjStar, fj, fdStar);
                              xorArr (rjStar, rj, rdStar);
                              if fdStar > Array.sub (fDeg, j) then Array.update (fDeg, j, fdStar) else ();
                              if rdStar > Array.sub (rDeg, j) then Array.update (rDeg, j, rdStar) else ();
                              Array.update (delta, j, Word64.xorb (Array.sub (delta, j), djStar));
                              updCol (j + 1)
                            end
                        val () = updCol 0
                        fun shiftZ (arr, curD) =
                          if curD < 0 then ()
                          else
                            let
                              fun sLoop t =
                                if t < 1 then ()
                                else (Array.update (arr, t, Array.sub (arr, t - 1)); sLoop (t - 1))
                            in
                              sLoop (Int.min (curD + 1, lLen));
                              Array.update (arr, 0, 0w0)
                            end
                      in
                        shiftZ (fjStar, fdStar);
                        shiftZ (rjStar, rdStar);
                        if fdStar >= 0 then Array.update (fDeg, jStar, Int.min (fdStar + 1, lLen)) else ();
                        if rdStar >= 0 then Array.update (rDeg, jStar, Int.min (rdStar + 1, lLen)) else ();
                        Array.update (sdeg, jStar, Array.sub (sdeg, jStar) + 1);
                        Array.update (delta, jStar, 0w0);
                        elimRow (r + 1)
                      end
                end
            val () = elimRow 0
          in
            stepSigma (sigma + 1)
          end

      val () = stepSigma 0
      val maxValid = (lLen - 1) div 2 + 2
      fun collect (j, acc) =
        if j >= totCols then List.rev acc
        else
          let
            val sd = Array.sub (sdeg, j)
            val fd = Array.sub (fDeg, j)
          in
            if fd >= 0 andalso sd < lLen andalso sd <= maxValid then
              let
                val fj = Array.sub (fPoly, j)
                val coeffWords = Array.tabulate (sd + 1, fn t =>
                  if t <= fd then Array.sub (fj, t) else 0w0)
              in
                collect (j + 1, (sd, coeffWords) :: acc)
              end
            else
              collect (j + 1, acc)
          end
    in
      collect (0, [])
    end

  fun blockWiedemannGf2Nullspace (bdg : budget) {maxBasis : int}
      (rng : Random.gen, a : bool csr) : bool vector list * Random.gen =
    let
      val () = validateBudget ("SparseExactCore.blockWiedemannGf2Nullspace", bdg)
      val () =
        if maxBasis < 0 then
          E.raiseError (E.Domain, "SparseExactCore.blockWiedemannGf2Nullspace",
            "maxBasis must be >= 0, got " ^ Int.toString maxBasis)
        else ()
      val (m, n, aRows) = gf2ExtractCleanRows a
    in
      if maxBasis = 0 orelse m = 0 then ([], rng)
      else if n = 0 then
        let val take = Int.min (maxBasis, m)
        in
          (List.tabulate (take, fn i => Vector.tabulate (m, fn k => k = i)), rng)
        end
      else
        let
          val lSeq = 2 * ((m + 63) div 64) + 6
          val maxIt = #maxIters bdg
          val iterCount = ref 0
          val pivots : (int * Word64.word array) list ref = ref []
          val basisRev : bool vector list ref = ref []
          val basisCount = ref 0

          fun checkAndRecordArr (vBool : bool array) : bool =
            if !basisCount >= maxBasis then false
            else
              let
                fun anyTrue i =
                  if i >= m then false else if Array.sub (vBool, i) then true else anyTrue (i + 1)
              in
                if not (anyTrue 0) then false
                else if not (gf2CheckLeftZero (aRows, m, n, vBool)) then false
                else if gf2TryAddEchelon (m, pivots, vBool) then
                  (basisRev := Array.vector vBool :: !basisRev;
                   basisCount := !basisCount + 1;
                   true)
                else false
              end

          fun mkGf2Op (st0 : Random.gen) : (Word64.word array -> Word64.word array) * Random.gen =
            if n <= m then
              (fn x =>
                 let
                   val () = iterCount := !iterCount + 1
                   val () = checkIters ("SparseExactCore.blockWiedemannGf2Nullspace", maxIt, !iterCount)
                   val yPart = gf2LeftBlockMul (aRows, m, n, x)
                 in
                   if n = m then yPart
                   else Array.tabulate (m, fn i => if i < n then Array.sub (yPart, i) else 0w0)
                 end,
               st0)
            else
              let
                val rRows : int list array = Array.array (n, [])
                val kPer = Int.min (6, m)
                fun mkR (i, st) =
                  if i >= n then st
                  else
                    let
                      fun pk (c, tries, stC, acc) =
                        if c >= kPer orelse tries >= 4 * kPer then (acc, stC)
                        else
                          let val (colIdx, st1) = Random.int (0, m - 1) stC
                          in
                            if List.exists (fn x => x = colIdx) acc then
                              pk (c, tries + 1, st1, acc)
                            else
                              pk (c + 1, tries + 1, st1, colIdx :: acc)
                          end
                      val (colsList, st') = pk (0, 0, st, [])
                    in
                      Array.update (rRows, i, colsList);
                      mkR (i + 1, st')
                    end
                val stEnd = mkR (0, st0)
              in
                (fn x =>
                   (iterCount := !iterCount + 1;
                    checkIters ("SparseExactCore.blockWiedemannGf2Nullspace", maxIt, !iterCount);
                    gf2LeftBlockMul (rRows, n, m, gf2LeftBlockMul (aRows, m, n, x))),
                 stEnd)
              end

          fun mkRandBlock64 (st0 : Random.gen) : Word64.word array * Random.gen =
            let
              val arr = Array.array (m, 0w0)
              fun loop (i, st) =
                if i >= m then st
                else
                  let val (w, st') = Random.word64 st
                  in Array.update (arr, i, w); loop (i + 1, st') end
              val stEnd = loop (0, st0)
            in
              (arr, stEnd)
            end

          fun extractColFromBlock64 (blk : Word64.word array, col : int) : bool array =
            let val mask = gf2Bit64 col
            in Array.tabulate (m, fn i => Word64.andb (Array.sub (blk, i), mask) <> 0w0) end

          fun mulBlockByMat64 (blk : Word64.word array, matCols : Word64.word array) : Word64.word array =
            let
              val out = Array.array (m, 0w0)
              fun iLoop i =
                if i >= m then ()
                else
                  let val xi = Array.sub (blk, i)
                  in
                    if xi = 0w0 then iLoop (i + 1)
                    else
                      let
                        fun cLoop (c, acc) =
                          if c >= 64 then acc
                          else
                            let val v = Word64.andb (xi, Array.sub (matCols, c))
                            in
                              if v = 0w0 then cLoop (c + 1, acc)
                              else
                                let val bit = parity64 v
                                in cLoop (c + 1, Word64.orb (acc, Word64.<< (bit, Word.fromInt c))) end
                            end
                      in
                        Array.update (out, i, cLoop (0, 0w0));
                        iLoop (i + 1)
                      end
                  end
              val () = iLoop 0
            in
              out
            end

          fun runRound (roundIdx, noProgressRounds, st) =
            if !basisCount >= maxBasis orelse noProgressRounds >= 2 orelse roundIdx >= 8 then st
            else
              let
                val countBefore = !basisCount
                val (opMul, st1) = mkGf2Op st
                val (xBlk, st2) = mkRandBlock64 st1
                val (yBlk, st3) = mkRandBlock64 st2
                val () =
                  let
                    fun chk c =
                      if c >= 64 orelse !basisCount >= maxBasis then ()
                      else (ignore (checkAndRecordArr (extractColFromBlock64 (yBlk, c))); chk (c + 1))
                  in
                    chk 0
                  end
                val seqMats = Array.tabulate (lSeq, fn _ => Array.array (64, 0w0))
                fun genSeq (k, zBlk) =
                  if k >= lSeq then ()
                  else
                    let
                      val sk = Array.sub (seqMats, k)
                      fun iLoop i =
                        if i >= m then ()
                        else
                          let
                            val xi = Array.sub (xBlk, i)
                            val zi = Array.sub (zBlk, i)
                            fun rLoop r =
                              if r >= 64 then ()
                              else
                                (if Word64.andb (xi, gf2Bit64 r) <> 0w0 then
                                   Array.update (sk, r, Word64.xorb (Array.sub (sk, r), zi))
                                 else ();
                                 rLoop (r + 1))
                          in
                            if xi <> 0w0 andalso zi <> 0w0 then rLoop 0 else ();
                            iLoop (i + 1)
                          end
                      val () = iLoop 0
                    in
                      if k + 1 < lSeq then genSeq (k + 1, opMul zBlk) else ()
                    end
                val () = genSeq (0, opMul yBlk)
                val polyCols = gf2SigmaBasis64 seqMats
                fun evalBatch [] = ()
                  | evalBatch batch =
                      let
                        fun evalColGroup [] = ()
                          | evalColGroup (grp as ((d0, _) :: _)) =
                              let
                                val gVec = Vector.fromList grp
                                val ng = Vector.length gVec
                                fun mkM t = Array.tabulate (64, fn c =>
                                  if c < ng then
                                    let val (_, cw) = Vector.sub (gVec, c)
                                    in Array.sub (cw, t) end
                                  else 0w0)
                                fun horner (t, wBlk) =
                                  if t > d0 then wBlk
                                  else
                                    let
                                      val bw = opMul wBlk
                                      val ym = mulBlockByMat64 (yBlk, mkM t)
                                      val nxt = Array.tabulate (m, fn i =>
                                        Word64.xorb (Array.sub (bw, i), Array.sub (ym, i)))
                                    in
                                      horner (t + 1, nxt)
                                    end
                                val wFin = horner (1, mulBlockByMat64 (yBlk, mkM 0))
                                fun recordCols (step, curBlk) =
                                  if step > d0 + 1 orelse !basisCount >= maxBasis then ()
                                  else
                                    let
                                      fun chk c =
                                        if c >= ng orelse !basisCount >= maxBasis then ()
                                        else (ignore (checkAndRecordArr (extractColFromBlock64 (curBlk, c)));
                                              chk (c + 1))
                                      val () = chk 0
                                    in
                                      if !basisCount < maxBasis andalso step <= d0 then
                                        recordCols (step + 1, opMul curBlk)
                                      else ()
                                    end
                              in
                                recordCols (0, wFin)
                              end
                        fun groupByDeg ([], grps) = grps
                          | groupByDeg ((p as (d, _)) :: rest, grps) =
                              let
                                val (same, diff) = List.partition (fn (dd, _) => dd = d) rest
                              in
                                groupByDeg (diff, (p :: same) :: grps)
                              end
                        fun takeUpTo64 [] = ()
                          | takeUpTo64 xs =
                              let
                                fun split64 (0, acc, r) = (List.rev acc, r)
                                  | split64 (_, acc, []) = (List.rev acc, [])
                                  | split64 (k, acc, y :: ys) = split64 (k - 1, y :: acc, ys)
                                val (chunk, rest) = split64 (64, [], xs)
                              in
                                evalColGroup chunk;
                                takeUpTo64 rest
                              end
                      in
                        List.app takeUpTo64 (groupByDeg (batch, []))
                      end
                val () = evalBatch polyCols
                val npr = if !basisCount > countBefore then 0 else noProgressRounds + 1
              in
                runRound (roundIdx + 1, npr, st3)
              end

          val stEnd = runRound (0, 0, rng)
          val () =
            if !basisCount < maxBasis andalso m <= 64 andalso n <= 64 then
              ((let
                  val gf2Ctx = #field RC.gf2FiniteFieldCtx
                  val lu = markowitzLu bdg gf2Ctx a
                  val trueNullity = m - #rank lu
                in
                  if !basisCount < Int.min (maxBasis, trueNullity) then
                    let
                      val extras = extractLeftNullFromLu (gf2Ctx, lu, m)
                      fun addE [] = ()
                        | addE (v :: vs) =
                            if !basisCount >= maxBasis then ()
                            else
                              (ignore (checkAndRecordArr (Array.tabulate (m, fn i => Vector.sub (v, i))));
                               addE vs)
                    in
                      addE extras
                    end
                  else ()
                end)
               handle E.Error {kind = E.Budget, ...} => ())
            else ()
        in
          (List.rev (!basisRev), stEnd)
        end
    end

  (* ---- Dixon p-adic Lifting (x * A = b over Z and Q) ---- *)

  fun rationalReconstruct (a : IntInf.int, mMod : IntInf.int, uBoundOpt : IntInf.int option)
      : Q.t option =
    let
      val aPos = IntInf.mod (a, mMod)
    in
      if aPos = zeroI then SOME Q.zero
      else
        let
          val useUnbal =
            case uBoundOpt of
              SOME ub => (fn r => IntInf.<= (r, ub))
            | NONE => (fn r => IntInf.< (IntInf.* (twoI, IntInf.* (r, r)), mMod))
          fun loop (r0, r1, t0, t1) =
            if useUnbal r1 then (r1, t1)
            else if r1 = zeroI then (r1, t1)
            else
              let val q = IntInf.div (r0, r1)
              in
                loop (r1, IntInf.- (r0, IntInf.* (q, r1)),
                      t1, IntInf.- (t0, IntInf.* (q, t1)))
              end
          val (rFin, tFin) = loop (mMod, aPos, zeroI, oneI)
        in
          if tFin = zeroI then NONE
          else
            let
              val (num, den) =
                if IntInf.< (tFin, zeroI) then (IntInf.~ rFin, IntInf.~ tFin)
                else (rFin, tFin)
            in
              if Q.gcd (IntInf.abs num, den) <> oneI then NONE
              else if IntInf.>= (IntInf.* (twoI, IntInf.* (IntInf.abs num, den)), mMod) then NONE
              else SOME (Q.make (num, den))
            end
        end
    end

  val dixonSeedPrimes : IntInf.int vector =
    Vector.fromList (List.map IntInf.fromInt
      [1073741789, 1073741783, 1073741741, 1073741723, 1073741719, 1073741717,
       1073741689, 1073741671, 1073741663, 1073741651])

  fun prevDixonPrime (prevP : IntInf.int) : IntInf.int =
    let
      val start0 = IntInf.- (prevP, twoI)
      val start = if IntInf.mod (start0, twoI) = zeroI then IntInf.- (start0, oneI) else start0
      fun search p =
        if IntInf.< (p, IntInf.fromInt 3) then
          E.raiseError (E.Budget, "SparseExactCore.dixonSolve",
            "exhausted candidate prime moduli")
        else if isPrimeInf p then p
        else search (IntInf.- (p, twoI))
    in
      search start
    end

  fun intCeilSqrt (x : IntInf.int) : IntInf.int =
    if IntInf.<= (x, zeroI) then oneI
    else
      let
        val k = IntInf.log2 x
        val s0 = IntInf.<< (oneI, Word.fromInt (k div 2 + 1))
        fun newton s =
          let val s' = IntInf.div (IntInf.+ (s, IntInf.div (x, s)), twoI)
          in if IntInf.>= (s', s) then s else newton s' end
        val root = newton s0
      in
        if IntInf.< (IntInf.* (root, root), x) then IntInf.+ (root, oneI) else root
      end

  (* Solves x * A = b over Q for square n x n integer matrix A given by CSR rows of A^T
     (i.e. columns of A: colRows[j] holds (i, A[i, j]) so (x * A)[j] = dot(colRows[j], x))! *)
  fun dixonSolveLeftCore (bdg : budget, n : int, colRows : (int * IntInf.int) list array,
                          bZ : IntInf.int vector) : Q.t vector option =
    let
      val maxIt = #maxIters bdg
      val colNormSqA = Array.tabulate (n, fn j =>
        List.foldl (fn ((_, v), acc) => IntInf.+ (acc, IntInf.* (v, v)))
          zeroI (Array.sub (colRows, j)))
      val bDenom = Array.foldl (fn (nsq, acc) =>
        IntInf.* (acc, intCeilSqrt (IntInf.max (oneI, nsq)))) oneI colNormSqA
      val bNum =
        let
          fun loop (j, acc) =
            if j >= n then acc
            else
              let
                val bj = Vector.sub (bZ, j)
                val nsq = IntInf.+ (Array.sub (colNormSqA, j), IntInf.* (bj, bj))
              in
                loop (j + 1, IntInf.* (acc, intCeilSqrt (IntInf.max (oneI, nsq))))
              end
        in
          loop (0, oneI)
        end

      (* Compute x * A using colRows (rows of A^T): out[j] = sum_{(i, v) in colRows[j]} x[i] * v *)
      fun zLeftMul (x : IntInf.int array) : IntInf.int array =
        Array.tabulate (n, fn j =>
          List.foldl (fn ((i, v), acc) => IntInf.+ (acc, IntInf.* (Array.sub (x, i), v)))
            zeroI (Array.sub (colRows, j)))

      fun verifySolution (xQ : Q.t vector) : bool =
        let
          val dCommon = Vector.foldl (fn (q, acc) => Q.lcm (acc, Q.den q)) oneI xQ
          val xScaled = Array.tabulate (n, fn i =>
            let val q = Vector.sub (xQ, i)
            in IntInf.* (Q.num q, IntInf.div (dCommon, Q.den q)) end)
          val xA = zLeftMul xScaled
          fun chk j =
            if j >= n then true
            else if Array.sub (xA, j) = IntInf.* (dCommon, Vector.sub (bZ, j)) then chk (j + 1)
            else false
        in
          chk 0
        end

      fun tryPrime (primeIdx : int, prevP : IntInf.int, verifiedNonsingular : bool, solveFailCount : int)
          : Q.t vector option =
        let
          val () = checkIters ("SparseExactCore.dixonSolve", maxIt, primeIdx + 1)
          val p =
            if primeIdx < Vector.length dixonSeedPrimes then
              Vector.sub (dixonSeedPrimes, primeIdx)
            else
              prevDixonPrime prevP
          val fpCtx = mkPrimeFieldCtx p
          (* Build A^T mod p in CSR, then solve (A^T) * d = c via LU of A^T:
             Actually build A mod p (transpose of colRows mod p) OR factor A^T mod p and use forward/back!
             Even cleaner: build A^T mod p and transpose once in O(nnz) to get A mod p,
             then call solveLuLeftVec directly! *)
          val modAtRows = Array.tabulate (n, fn j =>
            List.mapPartial (fn (i, v) =>
              let val mv = IntInf.mod (v, p)
              in if mv = zeroI then NONE else SOME (i, mv) end)
              (Array.sub (colRows, j)))
          val aMod = transpose (rowsArrayToCsr (zeroI, n, n, modAtRows))
          val lu = markowitzLu bdg fpCtx aMod
        in
          if #rank lu < n then
            if not verifiedNonsingular andalso primeIdx >= 3 then
              let
                val qAtRows = Array.tabulate (n, fn j =>
                  List.map (fn (i, v) => (i, Q.fromIntInf v)) (Array.sub (colRows, j)))
                val qMat = transpose (rowsArrayToCsr (Q.zero, n, n, qAtRows))
              in
                if rank bdg RC.ratFieldCtx qMat < n then NONE
                else tryPrime (primeIdx + 1, p, true, solveFailCount)
              end
            else
              tryPrime (primeIdx + 1, p, verifiedNonsingular, solveFailCount)
          else if Vector.foldl (fn (v, acc) => acc andalso v = zeroI) true bZ then
            SOME (Vector.tabulate (n, fn _ => Q.zero))
          else
            let
              val targetM = IntInf.* (twoI, IntInf.* (bNum, bDenom))
              fun countSteps (mAcc, k) =
                if IntInf.> (mAcc, targetM) then k
                else countSteps (IntInf.* (mAcc, p), k + 1)
              val kMax = Int.max (1, countSteps (oneI, 0))
              val xLift = Array.array (n, zeroI)
              val rVec = Array.tabulate (n, fn j => Vector.sub (bZ, j))

              fun tryReconstruct (mCur : IntInf.int, uBoundOpt : IntInf.int option) : Q.t vector option =
                let
                  val out = Array.array (n, Q.zero)
                  fun loop i =
                    if i >= n then SOME (Array.vector out)
                    else
                      case rationalReconstruct (Array.sub (xLift, i), mCur, uBoundOpt) of
                        NONE => NONE
                      | SOME q => (Array.update (out, i, q); loop (i + 1))
                in
                  case loop 0 of
                    NONE => NONE
                  | SOME xQ => if verifySolution xQ then SOME xQ else NONE
                end

              fun liftStep (step : int, pPow : IntInf.int, nextCheckpoint : int) : Q.t vector option =
                if step >= kMax then
                  tryReconstruct (pPow, SOME bNum)
                else
                  let
                    val () = checkIters ("SparseExactCore.dixonSolve", maxIt, step + 1)
                    val cVec = Vector.tabulate (n, fn j => IntInf.mod (Array.sub (rVec, j), p))
                    val dVec =
                      case solveLuLeftVec (fpCtx, lu, cVec, n, n) of
                        SOME dv => dv
                      | NONE => E.raiseError (E.Singular, "SparseExactCore.dixonSolve", "unexpected singular mod p")
                    val dArr = Array.tabulate (n, fn i => Vector.sub (dVec, i))
                    val () =
                      let
                        fun updX i =
                          if i >= n then ()
                          else (Array.update (xLift, i,
                                  IntInf.+ (Array.sub (xLift, i), IntInf.* (pPow, Array.sub (dArr, i))));
                                updX (i + 1))
                      in
                        updX 0
                      end
                    val pPow' = IntInf.* (pPow, p)
                    val dA = zLeftMul dArr
                    val allZeroR = ref true
                    val () =
                      let
                        fun updR j =
                          if j >= n then ()
                          else
                            let
                              val diff = IntInf.- (Array.sub (rVec, j), Array.sub (dA, j))
                              val nxt = IntInf.quot (diff, p)
                            in
                              if nxt <> zeroI then allZeroR := false else ();
                              Array.update (rVec, j, nxt);
                              updR (j + 1)
                            end
                      in
                        updR 0
                      end
                    val step' = step + 1
                  in
                    if !allZeroR then
                      let
                        val xQ = Vector.tabulate (n, fn i => Q.fromIntInf (Array.sub (xLift, i)))
                      in
                        if verifySolution xQ then SOME xQ
                        else tryReconstruct (pPow', SOME bNum)
                      end
                    else if step' = nextCheckpoint andalso step' < kMax then
                      (case tryReconstruct (pPow', NONE) of
                         SOME xQ => SOME xQ
                       | NONE => liftStep (step', pPow', Int.min (kMax, nextCheckpoint * 2)))
                    else
                      liftStep (step', pPow', nextCheckpoint)
                  end
            in
              case liftStep (0, oneI, Int.min (kMax, 4)) of
                SOME xQ => SOME xQ
              | NONE =>
                  if solveFailCount >= 8 then NONE
                  else tryPrime (primeIdx + 1, p, verifiedNonsingular, solveFailCount + 1)
            end
        end
    in
      if n = 0 then SOME (Vector.fromList [])
      else tryPrime (0, Vector.sub (dixonSeedPrimes, 0), false, 0)
    end

  fun dixonSolveInt (bdg : budget) (a : IntInf.int csr, b : IntInf.int vector) : Q.t vector option =
    let
      val () = validateBudget ("SparseExactCore.dixonSolveInt", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if m <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.dixonSolveInt",
          "expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
      else if Vector.length b <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.dixonSolveInt",
          "rhs length " ^ Int.toString (Vector.length b) ^ " <> " ^ Int.toString n)
      else if n = 0 then
        SOME (Vector.fromList [])
      else
        let
          val aT = transpose a
          val (_, _, colRows, _) = extractCleanRows (fn x => x = zeroI, aT)
        in
          dixonSolveLeftCore (bdg, n, colRows, b)
        end
    end

  fun dixonSolveRat (bdg : budget) (a : Q.t csr, b : Q.t vector) : Q.t vector option =
    let
      val () = validateBudget ("SparseExactCore.dixonSolveRat", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if m <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.dixonSolveRat",
          "expected square matrix, got " ^ Int.toString m ^ "x" ^ Int.toString n)
      else if Vector.length b <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.dixonSolveRat",
          "rhs length " ^ Int.toString (Vector.length b) ^ " <> " ^ Int.toString n)
      else if n = 0 then
        SOME (Vector.fromList [])
      else
        let
          (* Clear column denominators of A (row denominators of A^T) together with b[j] *)
          val aT = transpose a
          val (_, _, qColRows, _) = extractCleanRows (Q.isZero, aT)
          val zColRows : (int * IntInf.int) list array = Array.array (n, [])
          val zBArr = Array.array (n, zeroI)
          fun clearCol j =
            if j >= n then ()
            else
              let
                val colJ = Array.sub (qColRows, j)
                val bj = Vector.sub (b, j)
                val l1 = List.foldl (fn ((_, qv), acc) => Q.lcm (acc, Q.den qv)) (Q.den bj) colJ
                val scaledCol = List.map (fn (i, qv) =>
                  (i, IntInf.* (Q.num qv, IntInf.div (l1, Q.den qv)))) colJ
                val scaledB = IntInf.* (Q.num bj, IntInf.div (l1, Q.den bj))
              in
                Array.update (zColRows, j, scaledCol);
                Array.update (zBArr, j, scaledB);
                clearCol (j + 1)
              end
          val () = clearCol 0
        in
          dixonSolveLeftCore (bdg, n, zColRows, Array.vector zBArr)
        end
    end

  (* ---- Sparse Integer Row Hermite Normal Form (Sparse Kannan-Bachem) ---- *)

  fun sparseCombZ (xs : (int * IntInf.int) list, ys : (int * IntInf.int) list,
                   a : IntInf.int, b : IntInf.int) : (int * IntInf.int) list =
    let
      fun loop (l1, l2, accRev) =
        case (l1, l2) of
          ([], []) => List.rev accRev
        | ((c1, v1) :: r1, []) =>
            let val v = IntInf.* (a, v1)
            in
              if v = zeroI then loop (r1, [], accRev)
              else loop (r1, [], (c1, v) :: accRev)
            end
        | ([], (c2, v2) :: r2) =>
            let val v = IntInf.* (b, v2)
            in
              if v = zeroI then loop ([], r2, accRev)
              else loop ([], r2, (c2, v) :: accRev)
            end
        | ((c1, v1) :: r1, (c2, v2) :: r2) =>
            if c1 < c2 then
              let val v = IntInf.* (a, v1)
              in
                if v = zeroI then loop (r1, l2, accRev)
                else loop (r1, l2, (c1, v) :: accRev)
              end
            else if c2 < c1 then
              let val v = IntInf.* (b, v2)
              in
                if v = zeroI then loop (l1, r2, accRev)
                else loop (l1, r2, (c2, v) :: accRev)
              end
            else
              let val v = IntInf.+ (IntInf.* (a, v1), IntInf.* (b, v2))
              in
                if v = zeroI then loop (r1, r2, accRev)
                else loop (r1, r2, (c1, v) :: accRev)
              end
    in
      loop (xs, ys, [])
    end

  fun negateSparseZ (xs : (int * IntInf.int) list) : (int * IntInf.int) list =
    List.map (fn (c, v) => (c, IntInf.~ v)) xs

  fun sparseHnfInt (bdg : budget) (a : IntInf.int csr) : IntInf.int csr =
    let
      val () = validateBudget ("SparseExactCore.sparseHnfInt", bdg)
      val (m, n, rowsArr, initNnz) = extractCleanRows (fn x => x = zeroI, a)
      val fillCap = fillLimitOf (bdg, initNnz)
      val maxIt = #maxIters bdg
    in
      if m = 0 orelse n = 0 orelse initNnz = 0 then emptyCsr (m, n)
      else
        let
          (* Sort non-empty input rows by ascending (degree, firstCol) to preserve sparsity *)
          val nonEmptyRows =
            let
              fun collect (r, acc) =
                if r >= m then acc
                else
                  case Array.sub (rowsArr, r) of
                    [] => collect (r + 1, acc)
                  | row =>
                      let val firstC = case row of (c0, _) :: _ => c0 | [] => n
                      in collect (r + 1, (List.length row, firstC, row) :: acc) end
            in
              ListSort.sort
                (fn ((d1, c1, _), (d2, c2, _)) =>
                   case Int.compare (d1, d2) of
                     EQUAL => Int.compare (c1, c2)
                   | ord => ord)
                (collect (0, []))
            end

          val pivRows : (int * IntInf.int) list option array = Array.array (n, NONE)
          val storedNnz = ref 0
          val steps = ref 0

          fun setPivRow (c : int, newRow : (int * IntInf.int) list) : unit =
            let
              val oldLen =
                case Array.sub (pivRows, c) of
                  NONE => 0
                | SOME r => List.length r
              val newLen = List.length newRow
            in
              storedNnz := !storedNnz - oldLen + newLen;
              checkFill ("SparseExactCore.sparseHnfInt", fillCap, !storedNnz);
              Array.update (pivRows, c, SOME newRow)
            end

          (* Reduce tail of a pivot row (whose head is `leadPair`) against existing higher pivots. *)
          fun reduceTail (leadPair : int * IntInf.int, tail : (int * IntInf.int) list)
              : (int * IntInf.int) list =
            let
              fun loop ([], accRev) = leadPair :: List.rev accRev
                | loop ((c, v) :: xs, accRev) =
                    case Array.sub (pivRows, c) of
                      NONE => loop (xs, (c, v) :: accRev)
                    | SOME [] => loop (xs, (c, v) :: accRev)
                    | SOME (pRow as ((_, pv) :: _)) =>
                        let
                          val q = IntInf.div (v, pv)
                        in
                          if q = zeroI then loop (xs, (c, v) :: accRev)
                          else
                            let
                              val () = steps := !steps + 1
                              val () = checkIters ("SparseExactCore.sparseHnfInt", maxIt, !steps)
                              val next = sparseCombZ ((c, v) :: xs, pRow, oneI, IntInf.~ q)
                              val () = checkFill ("SparseExactCore.sparseHnfInt", fillCap,
                                         !storedNnz + List.length next + List.length accRev)
                            in
                              case next of
                                [] => loop ([], accRev)
                              | (c', v') :: xs' =>
                                  if c' = c then loop (xs', (c', v') :: accRev)
                                  else loop (next, accRev)
                            end
                        end
            in
              loop (tail, [])
            end

          fun insertRow ([] : (int * IntInf.int) list) : unit = ()
            | insertRow (w as ((c, v) :: _)) =
                (steps := !steps + 1;
                 checkIters ("SparseExactCore.sparseHnfInt", maxIt, !steps);
                 checkFill ("SparseExactCore.sparseHnfInt", fillCap, !storedNnz + List.length w);
                 case Array.sub (pivRows, c) of
                   NONE =>
                     let
                       val posW = if IntInf.< (v, zeroI) then negateSparseZ w else w
                       val reduced =
                         case posW of
                           hdP :: tlP => reduceTail (hdP, tlP)
                         | [] => []
                     in
                       setPivRow (c, reduced)
                     end
                 | SOME [] =>
                     let
                       val posW = if IntInf.< (v, zeroI) then negateSparseZ w else w
                     in
                       setPivRow (c, posW)
                     end
                 | SOME (pRow as ((_, pv) :: _)) =>
                     let
                       val (q, rem) = IntInf.quotRem (v, pv)
                     in
                       if rem = zeroI then
                         insertRow (sparseCombZ (w, pRow, oneI, IntInf.~ q))
                       else
                         let
                           val {g, u, v = vv} = extGcdInf (pv, v)
                           val aa = IntInf.quot (pv, g)
                           val bb = IntInf.quot (v, g)
                           val newPivRaw = sparseCombZ (pRow, w, u, vv)
                           val newPiv =
                             case newPivRaw of
                               hdP :: tlP => reduceTail (hdP, tlP)
                             | [] => []
                           val newW = sparseCombZ (pRow, w, IntInf.~ bb, aa)
                           val () = setPivRow (c, newPiv)
                         in
                           insertRow newW
                         end
                     end)

          val () = List.app (fn (_, _, row) => insertRow row) nonEmptyRows

          (* Final descending canonical cleanup pass so 0 <= H[k, p_i] < H[i, p_i] for all k < i *)
          val () =
            let
              fun cleanDown c =
                if c < 0 then ()
                else
                  (case Array.sub (pivRows, c) of
                     SOME (hdP :: tlP) => setPivRow (c, reduceTail (hdP, tlP))
                   | _ => ();
                   cleanDown (c - 1))
            in
              cleanDown (n - 1)
            end

          val outRows : (int * IntInf.int) list array = Array.array (m, [])
          val () =
            let
              fun gather (c, dst) =
                if c >= n then ()
                else
                  case Array.sub (pivRows, c) of
                    SOME (row as (_ :: _)) =>
                      (Array.update (outRows, dst, row);
                       gather (c + 1, dst + 1))
                  | _ => gather (c + 1, dst)
            in
              gather (0, 0)
            end
        in
          rowsArrayToCsr (zeroI, m, n, outRows)
        end
    end

  (* ---- Exact Sparse Integer Smith Normal Form (Ascending Elementary Divisors) ---- *)

  (* Given a in [0, M-1] and M > 0 with g = gcd(a, M), returns unit u mod M
     such that gcd(u, M) = 1 and u * a == g (mod M) (factor-free CRT stab). *)
  fun unitMultiplierMod (a : IntInf.int, mMod : IntInf.int) : IntInf.int =
    let
      val g = gcdInf (a, mMod)
      val mPrime = IntInf.quot (mMod, g)
    in
      if mPrime = oneI then oneI
      else
        let
          val aPrime = IntInf.quot (IntInf.mod (a, mMod), g)
          val u0 = modInvInf (aPrime, mPrime)
          fun splitCoprime x =
            let
              val rem = IntInf.quot (mMod, x)
              val y = gcdInf (rem, x)
            in
              if y = oneI then (x, rem)
              else splitCoprime (IntInf.* (x, y))
            end
          val (m1, m2) = splitCoprime mPrime
        in
          if m2 = oneI then u0
          else
            let
              (* Solve u == u0 (mod m1) and u == 1 (mod m2) *)
              val {u = s1, ...} = extGcdInf (m1, m2)
              val invM1 = IntInf.mod (s1, m2)
              val k = IntInf.mod (IntInf.* (IntInf.- (oneI, u0), invM1), m2)
            in
              IntInf.mod (IntInf.+ (u0, IntInf.* (m1, k)), mMod)
            end
        end
    end

  (* Iliopoulos modular SNF on nonsingular r x r integer matrix with determinant D > 0.
     Returns ascending elementary divisors [d_1, ..., d_r] (d_1 | ... | d_r). *)
  fun iliopoulosSnf (bdg : budget, r : int, hRows : (int * IntInf.int) list array, detD : IntInf.int)
      : IntInf.int list =
    if r = 0 then []
    else if detD = oneI then List.tabulate (r, fn _ => oneI)
    else
      let
        val maxIt = #maxIters bdg
        val w = Array.tabulate (r, fn _ => Array.array (r, zeroI))
        val () =
          let
            fun fill i =
              if i >= r then ()
              else
                (List.app (fn (c, v) =>
                   Array.update (Array.sub (w, i), c, IntInf.mod (v, detD)))
                   (Array.sub (hRows, i));
                 fill (i + 1))
          in
            fill 0
          end
        val steps = ref 0
        fun bumpStep () =
          (steps := !steps + 1;
           checkIters ("SparseExactCore.sparseSnfInt", maxIt, !steps))

        fun swapRows (r1, r2) =
          if r1 = r2 then ()
          else
            let val tmp = Array.sub (w, r1)
            in Array.update (w, r1, Array.sub (w, r2)); Array.update (w, r2, tmp) end

        fun swapCols (t, c1, c2) =
          if c1 = c2 then ()
          else
            let
              fun go i =
                if i >= r then ()
                else
                  let
                    val ri = Array.sub (w, i)
                    val tmp = Array.sub (ri, c1)
                  in
                    Array.update (ri, c1, Array.sub (ri, c2));
                    Array.update (ri, c2, tmp);
                    go (i + 1)
                  end
            in
              go t
            end

        fun scaleRowMod (rowIdx, startCol, factor, curM) =
          let
            val ri = Array.sub (w, rowIdx)
            fun go j =
              if j >= r then ()
              else
                (Array.update (ri, j, IntInf.mod (IntInf.* (factor, Array.sub (ri, j)), curM));
                 go (j + 1))
          in
            go startCol
          end

        fun addMulRowMod (dst, src, startCol, factor, curM) =
          let
            val rd = Array.sub (w, dst)
            val rs = Array.sub (w, src)
            fun go j =
              if j >= r then ()
              else
                (Array.update (rd, j, IntInf.mod (IntInf.+ (Array.sub (rd, j), IntInf.* (factor, Array.sub (rs, j))), curM));
                 go (j + 1))
          in
            go startCol
          end

        fun addMulColMod (dst, src, startRow, factor, curM) =
          let
            fun go i =
              if i >= r then ()
              else
                let val ri = Array.sub (w, i)
                in
                  Array.update (ri, dst, IntInf.mod (IntInf.+ (Array.sub (ri, dst), IntInf.* (factor, Array.sub (ri, src))), curM));
                  go (i + 1)
                end
          in
            go startRow
          end

        fun combineRowsMod (r1, r2, startCol, u, v, negB, aC, curM) =
          let
            val row1 = Array.sub (w, r1)
            val row2 = Array.sub (w, r2)
            fun go j =
              if j >= r then ()
              else
                let
                  val x = Array.sub (row1, j)
                  val y = Array.sub (row2, j)
                in
                  Array.update (row1, j, IntInf.mod (IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)), curM));
                  Array.update (row2, j, IntInf.mod (IntInf.+ (IntInf.* (negB, x), IntInf.* (aC, y)), curM));
                  go (j + 1)
                end
          in
            go startCol
          end

        fun combineColsMod (c1, c2, startRow, u, v, negB, aC, curM) =
          let
            fun go i =
              if i >= r then ()
              else
                let
                  val ri = Array.sub (w, i)
                  val x = Array.sub (ri, c1)
                  val y = Array.sub (ri, c2)
                in
                  Array.update (ri, c1, IntInf.mod (IntInf.+ (IntInf.* (u, x), IntInf.* (v, y)), curM));
                  Array.update (ri, c2, IntInf.mod (IntInf.+ (IntInf.* (negB, x), IntInf.* (aC, y)), curM));
                  go (i + 1)
                end
          in
            go startRow
          end

        fun reduceSubMod (startT, curM) =
          let
            fun goR i =
              if i >= r then ()
              else
                let
                  val ri = Array.sub (w, i)
                  fun goC j =
                    if j >= r then ()
                    else (Array.update (ri, j, IntInf.mod (Array.sub (ri, j), curM)); goC (j + 1))
                in
                  goC startT;
                  goR (i + 1)
                end
          in
            goR startT
          end

        fun diagStep (t : int, curM : IntInf.int, accRev : IntInf.int list) : IntInf.int list =
          if t >= r then List.rev accRev
          else if curM = oneI then
            diagStep (t + 1, oneI, oneI :: accRev)
          else if t = r - 1 then
            List.rev (curM :: accRev)
          else
            let
              (* Pick nonzero entry in W[t..r-1, t..r-1] minimizing gcd(v, curM) *)
              fun findBest (i, best) =
                if i >= r then best
                else
                  let
                    val ri = Array.sub (w, i)
                    fun scanC (j, b) =
                      if j >= r then b
                      else
                        let val v = Array.sub (ri, j)
                        in
                          if v = zeroI then scanC (j + 1, b)
                          else
                            let val g = gcdInf (v, curM)
                            in
                              case b of
                                NONE => scanC (j + 1, SOME (i, j, g, v))
                              | SOME (_, _, bg, bv) =>
                                  if IntInf.< (g, bg) orelse (g = bg andalso IntInf.< (v, bv)) then
                                    scanC (j + 1, SOME (i, j, g, v))
                                  else scanC (j + 1, b)
                            end
                        end
                  in
                    findBest (i + 1, scanC (t, best))
                  end
              val () =
                case findBest (t, NONE) of
                  NONE => ()
                | SOME (pi, pj, _, _) => (swapRows (t, pi); swapCols (t, t, pj))

              fun normalizePivot () =
                let
                  val p = Array.sub (Array.sub (w, t), t)
                  val g = gcdInf (p, curM)
                in
                  if p <> g then
                    let val u = unitMultiplierMod (p, curM)
                    in scaleRowMod (t, t, u, curM) end
                  else ()
                end

              fun clearCol i =
                if i >= r then false
                else
                  let
                    val p = Array.sub (Array.sub (w, t), t)
                    val x = Array.sub (Array.sub (w, i), t)
                  in
                    if x = zeroI then clearCol (i + 1)
                    else
                      let
                        val () = bumpStep ()
                        val (q, rem) = IntInf.quotRem (x, p)
                      in
                        if rem = zeroI then
                          (addMulRowMod (i, t, t, IntInf.mod (IntInf.~ q, curM), curM);
                           clearCol (i + 1))
                        else
                          let
                            val {g, u, v} = extGcdInf (p, x)
                            val aC = IntInf.quot (p, g)
                            val bC = IntInf.quot (x, g)
                          in
                            combineRowsMod (t, i, t, u, v, IntInf.~ bC, aC, curM);
                            ignore (clearCol (i + 1));
                            true
                          end
                      end
                  end

              fun clearRow j =
                if j >= r then false
                else
                  let
                    val p = Array.sub (Array.sub (w, t), t)
                    val x = Array.sub (Array.sub (w, t), j)
                  in
                    if x = zeroI then clearRow (j + 1)
                    else
                      let
                        val () = bumpStep ()
                        val (q, rem) = IntInf.quotRem (x, p)
                      in
                        if rem = zeroI then
                          (addMulColMod (j, t, t, IntInf.mod (IntInf.~ q, curM), curM);
                           clearRow (j + 1))
                        else
                          let
                            val {g, u, v} = extGcdInf (p, x)
                            val aC = IntInf.quot (p, g)
                            val bC = IntInf.quot (x, g)
                          in
                            combineColsMod (t, j, t, u, v, IntInf.~ bC, aC, curM);
                            ignore (clearRow (j + 1));
                            true
                          end
                      end
                  end

              fun isolatePivot () =
                let
                  val () = normalizePivot ()
                  val cChg = clearCol (t + 1)
                  val () = normalizePivot ()
                  val rChg = clearRow (t + 1)
                  fun colHasNz i =
                    if i >= r then false
                    else if Array.sub (Array.sub (w, i), t) <> zeroI then true
                    else colHasNz (i + 1)
                in
                  if cChg orelse rChg orelse colHasNz (t + 1) then
                    isolatePivot ()
                  else
                    let
                      val () = normalizePivot ()
                      val p = Array.sub (Array.sub (w, t), t)
                      fun findNonDiv i =
                        if i >= r then NONE
                        else
                          let
                            val ri = Array.sub (w, i)
                            fun scan j =
                              if j >= r then NONE
                              else if IntInf.rem (Array.sub (ri, j), p) <> zeroI then SOME i
                              else scan (j + 1)
                          in
                            case scan (t + 1) of
                              NONE => findNonDiv (i + 1)
                            | someI => someI
                          end
                    in
                      case findNonDiv (t + 1) of
                        NONE => p
                      | SOME i =>
                          (bumpStep ();
                           addMulRowMod (t, i, t, oneI, curM);
                           isolatePivot ())
                    end
                end

              val dt = isolatePivot ()
              val nextM = IntInf.quot (curM, dt)
              val () = if IntInf.> (nextM, oneI) then reduceSubMod (t + 1, nextM) else ()
            in
              diagStep (t + 1, nextM, dt :: accRev)
            end
      in
        diagStep (0, detD, [])
      end

  fun normalizeDiagDivisors (ds : IntInf.int list) : IntInf.int list =
    let
      val arr = Array.fromList ds
      val k = Array.length arr
      fun outer i =
        if i >= k - 1 then ()
        else
          let
            fun inner j =
              if j >= k then ()
              else
                let
                  val a = Array.sub (arr, i)
                  val b = Array.sub (arr, j)
                  val g = gcdInf (a, b)
                  val l = IntInf.* (IntInf.quot (a, g), b)
                in
                  Array.update (arr, i, g);
                  Array.update (arr, j, l);
                  inner (j + 1)
                end
          in
            inner (i + 1);
            outer (i + 1)
          end
      val () = outer 0
    in
      Array.foldr (op ::) [] arr
    end

  fun sparseSnfInt (bdg : budget) (a : IntInf.int csr) : IntInf.int list =
    let
      val () = validateBudget ("SparseExactCore.sparseSnfInt", bdg)
      val (m, n, rowsArr, initNnz) = extractCleanRows (fn x => x = zeroI, a)
      val fillCap = fillLimitOf (bdg, initNnz)
      val maxIt = #maxIters bdg
    in
      if m = 0 orelse n = 0 orelse initNnz = 0 then []
      else
        let
          (* Stage 1: Sparse unimodular elimination of isolated 1x1 blocks and cheap +-1 pivots *)
          val rowElim = Array.array (m, false)
          val colElim = Array.array (n, false)
          val rowDeg = Array.tabulate (m, fn r => List.length (Array.sub (rowsArr, r)))
          val colDeg = Array.array (n, 0)
          val colRows : int list array = Array.array (n, [])
          val () =
            let
              fun initR r =
                if r >= m then ()
                else
                  (List.app (fn (c, _) =>
                     (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                      Array.update (colRows, c, r :: Array.sub (colRows, c))))
                     (Array.sub (rowsArr, r));
                   initR (r + 1))
            in
              initR 0
            end

          val deg1Rows : int list ref = ref []
          val deg1Cols : int list ref = ref []
          val () =
            let
              fun rL r =
                if r >= m then ()
                else (if Array.sub (rowDeg, r) = 1 then deg1Rows := r :: !deg1Rows else (); rL (r + 1))
              fun cL c =
                if c >= n then ()
                else (if Array.sub (colDeg, c) = 1 then deg1Cols := c :: !deg1Cols else (); cL (c + 1))
            in
              rL 0;
              cL 0
            end

          val scanStamp = Array.array (m, 0)
          val stampCounter = ref 0
          val activeNnz = ref initNnz
          val unitCount = ref 0
          val isolatedRev : IntInf.int list ref = ref []
          val steps = ref 0

          fun listRowActiveCol (c : int) : int list =
            let
              val st = !stampCounter + 1
              val () = stampCounter := st
              val raw = Array.sub (colRows, c)
              fun loop ([], acc) = acc
                | loop (r :: rs, acc) =
                    if Array.sub (rowElim, r) orelse Array.sub (scanStamp, r) = st then
                      loop (rs, acc)
                    else
                      let
                        fun hasC [] = false
                          | hasC ((cc, _) :: rest) =
                              if cc = c then true else if cc > c then false else hasC rest
                      in
                        if hasC (Array.sub (rowsArr, r)) then
                          (Array.update (scanStamp, r, st); loop (rs, r :: acc))
                        else loop (rs, acc)
                      end
              val clean = loop (raw, [])
            in
              if List.length raw > 2 * Array.sub (colDeg, c) + 8 then
                Array.update (colRows, c, clean)
              else ();
              clean
            end

          fun removeColFromRow (rRow : (int * IntInf.int) list, targetC : int) : (int * IntInf.int) list =
            let
              fun loop ([], accRev) = List.rev accRev
                | loop ((c, v) :: rest, accRev) =
                    if c = targetC then List.revAppend (accRev, rest)
                    else if c > targetC then List.revAppend (accRev, (c, v) :: rest)
                    else loop (rest, (c, v) :: accRev)
            in
              loop (rRow, [])
            end

          fun mergeSubUnit (rRow : (int * IntInf.int) list, pivRow : (int * IntInf.int) list,
                            pivCol : int, mult : IntInf.int)
              : (int * IntInf.int) list * int * int list * int list =
            let
              fun loop (xs, ys, accRev, dNnz, added, removed) =
                case (xs, ys) of
                  ([], []) => (List.rev accRev, dNnz, added, removed)
                | ((cx, vx) :: xs', []) =>
                    if cx = pivCol then loop (xs', [], accRev, dNnz - 1, added, cx :: removed)
                    else loop (xs', [], (cx, vx) :: accRev, dNnz, added, removed)
                | ([], (cy, vy) :: ys') =>
                    if cy = pivCol then loop ([], ys', accRev, dNnz, added, removed)
                    else
                      let val vNew = IntInf.~ (IntInf.* (mult, vy))
                      in
                        if vNew = zeroI then loop ([], ys', accRev, dNnz, added, removed)
                        else loop ([], ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                      end
                | ((cx, vx) :: xs', (cy, vy) :: ys') =>
                    if cx < cy then
                      if cx = pivCol then loop (xs', ys, accRev, dNnz - 1, added, cx :: removed)
                      else loop (xs', ys, (cx, vx) :: accRev, dNnz, added, removed)
                    else if cy < cx then
                      if cy = pivCol then loop (xs, ys', accRev, dNnz, added, removed)
                      else
                        let val vNew = IntInf.~ (IntInf.* (mult, vy))
                        in
                          if vNew = zeroI then loop (xs, ys', accRev, dNnz, added, removed)
                          else loop (xs, ys', (cy, vNew) :: accRev, dNnz + 1, cy :: added, removed)
                        end
                    else
                      if cx = pivCol then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                      else
                        let val vNew = IntInf.- (vx, IntInf.* (mult, vy))
                        in
                          if vNew = zeroI then loop (xs', ys', accRev, dNnz - 1, added, cx :: removed)
                          else loop (xs', ys', (cx, vNew) :: accRev, dNnz, added, removed)
                        end
            in
              loop (rRow, pivRow, [], 0, [], [])
            end

          fun eliminateUnitPivot (pivRow : int, pivCol : int, pivVal : IntInf.int) : unit =
            let
              val () = steps := !steps + 1
              val () = checkIters ("SparseExactCore.sparseSnfInt", maxIt, !steps)
              val pivRowList = Array.sub (rowsArr, pivRow)
              val () = activeNnz := !activeNnz - List.length pivRowList
              val () = Array.update (rowElim, pivRow, true)
              val () = Array.update (colElim, pivCol, true)
              val () = Array.update (rowDeg, pivRow, 0)
              val () = Array.update (rowsArr, pivRow, [])
              val () = unitCount := !unitCount + 1
              val () = List.app (fn (c, _) =>
                let val cd' = Array.sub (colDeg, c) - 1
                in
                  Array.update (colDeg, c, cd');
                  if cd' = 1 andalso not (Array.sub (colElim, c)) then
                    deg1Cols := c :: !deg1Cols
                  else ()
                end) pivRowList
              val targets = listRowActiveCol pivCol
              fun updTarget r =
                if Array.sub (rowElim, r) then ()
                else
                  case findColVal (Array.sub (rowsArr, r), pivCol) of
                    NONE => ()
                  | SOME ev =>
                      let
                        val mult = if pivVal = oneI then ev else IntInf.~ ev
                        val (newR, dNnz, added, removed) =
                          mergeSubUnit (Array.sub (rowsArr, r), pivRowList, pivCol, mult)
                        val () = activeNnz := !activeNnz + dNnz
                        val () = checkFill ("SparseExactCore.sparseSnfInt", fillCap, !activeNnz)
                        val () = Array.update (rowsArr, r, newR)
                        val nd = List.length newR
                        val () = Array.update (rowDeg, r, nd)
                        val () = if nd = 1 then deg1Rows := r :: !deg1Rows else ()
                        val () = List.app (fn c =>
                          (Array.update (colDeg, c, Array.sub (colDeg, c) + 1);
                           Array.update (colRows, c, r :: Array.sub (colRows, c)))) added
                        val () = List.app (fn c =>
                          if c = pivCol then ()
                          else
                            let val cd' = Array.sub (colDeg, c) - 1
                            in
                              Array.update (colDeg, c, cd');
                              if cd' = 1 andalso not (Array.sub (colElim, c)) then
                                deg1Cols := c :: !deg1Cols
                              else ()
                            end) removed
                      in
                        ()
                      end
            in
              List.app updTarget targets
            end

          fun drainSingletons () : bool =
            let
              fun drainR1 progress =
                case !deg1Rows of
                  [] => progress
                | r :: rs =>
                    (deg1Rows := rs;
                     if Array.sub (rowElim, r) orelse Array.sub (rowDeg, r) <> 1 then
                       drainR1 progress
                     else
                       case Array.sub (rowsArr, r) of
                         [(c, v)] =>
                           let val av = IntInf.abs v
                           in
                             if av = oneI then
                               (steps := !steps + 1;
                                checkIters ("SparseExactCore.sparseSnfInt", maxIt, !steps);
                                Array.update (rowElim, r, true);
                                Array.update (colElim, c, true);
                                Array.update (rowDeg, r, 0);
                                Array.update (rowsArr, r, []);
                                activeNnz := !activeNnz - 1;
                                Array.update (colDeg, c, 0);
                                unitCount := !unitCount + 1;
                                List.app (fn rr =>
                                  if Array.sub (rowElim, rr) then ()
                                  else
                                    let
                                      val newR = removeColFromRow (Array.sub (rowsArr, rr), c)
                                      val nd = List.length newR
                                    in
                                      Array.update (rowsArr, rr, newR);
                                      Array.update (rowDeg, rr, nd);
                                      activeNnz := !activeNnz - 1;
                                      if nd = 1 then deg1Rows := rr :: !deg1Rows else ()
                                    end) (listRowActiveCol c);
                                drainR1 true)
                             else if Array.sub (colDeg, c) = 1 then
                               (steps := !steps + 1;
                                checkIters ("SparseExactCore.sparseSnfInt", maxIt, !steps);
                                Array.update (rowElim, r, true);
                                Array.update (colElim, c, true);
                                Array.update (rowDeg, r, 0);
                                Array.update (rowsArr, r, []);
                                activeNnz := !activeNnz - 1;
                                Array.update (colDeg, c, 0);
                                isolatedRev := av :: !isolatedRev;
                                drainR1 true)
                             else drainR1 progress
                           end
                       | _ => drainR1 progress)
              fun drainC1 progress =
                case !deg1Cols of
                  [] => progress
                | c :: cs =>
                    (deg1Cols := cs;
                     if Array.sub (colElim, c) orelse Array.sub (colDeg, c) <> 1 then
                       drainC1 progress
                     else
                       case listRowActiveCol c of
                         [r] =>
                           (case findColVal (Array.sub (rowsArr, r), c) of
                              SOME v =>
                                let val av = IntInf.abs v
                                in
                                  if av = oneI then
                                    (eliminateUnitPivot (r, c, v); drainC1 true)
                                  else if Array.sub (rowDeg, r) = 1 then
                                    (steps := !steps + 1;
                                     checkIters ("SparseExactCore.sparseSnfInt", maxIt, !steps);
                                     Array.update (rowElim, r, true);
                                     Array.update (colElim, c, true);
                                     Array.update (rowDeg, r, 0);
                                     Array.update (rowsArr, r, []);
                                     activeNnz := !activeNnz - 1;
                                     Array.update (colDeg, c, 0);
                                     isolatedRev := av :: !isolatedRev;
                                     drainC1 true)
                                  else drainC1 progress
                                end
                            | NONE => drainC1 progress)
                       | _ => drainC1 progress)
              val p1 = drainR1 false
              val p2 = drainC1 p1
            in
              if p2 then (ignore (drainSingletons ()); true) else false
            end

          fun pickCheapUnit () : (int * int * IntInf.int) option =
            let
              fun rowSmall r =
                List.all (fn (_, x) => IntInf.< (IntInf.abs x, two60)) (Array.sub (rowsArr, r))
              fun scanR (r, bestOpt) =
                if r >= m then bestOpt
                else if Array.sub (rowElim, r) then scanR (r + 1, bestOpt)
                else
                  let val rd = Array.sub (rowDeg, r)
                  in
                    if rd <= 0 orelse rd > 17 orelse not (rowSmall r) then scanR (r + 1, bestOpt)
                    else
                      let
                        fun scanC ([], b) = b
                          | scanC ((c, v) :: rest, b) =
                              if IntInf.abs v <> oneI then scanC (rest, b)
                              else
                                let
                                  val cd = Array.sub (colDeg, c)
                                  val cost = (rd - 1) * (cd - 1)
                                in
                                  if cost > 16 then scanC (rest, b)
                                  else
                                    case b of
                                      NONE => scanC (rest, SOME (cost, r, c, v))
                                    | SOME (bc, _, _, _) =>
                                        if cost < bc then scanC (rest, SOME (cost, r, c, v))
                                        else scanC (rest, b)
                                end
                      in
                        scanR (r + 1, scanC (Array.sub (rowsArr, r), bestOpt))
                      end
                  end
            in
              case scanR (0, NONE) of
                NONE => NONE
              | SOME (_, r, c, v) =>
                  (* Verify target column entries are also < 2^60 before Schur update *)
                  let
                    val targets = listRowActiveCol c
                    val colOk = List.all (fn rr =>
                      case findColVal (Array.sub (rowsArr, rr), c) of
                        SOME x => IntInf.< (IntInf.abs x, two60)
                      | NONE => true) targets
                  in
                    if colOk then SOME (r, c, v) else NONE
                  end
            end

          fun stage1Loop () =
            let
              val _ = drainSingletons ()
            in
              case pickCheapUnit () of
                NONE => ()
              | SOME (r, c, v) => (eliminateUnitPivot (r, c, v); stage1Loop ())
            end

          val () = stage1Loop ()

          (* Compact remaining active submatrix C *)
          val colMap = Array.array (n, ~1)
          val nRem =
            let
              fun assignC (c, idx) =
                if c >= n then idx
                else if Array.sub (colElim, c) orelse Array.sub (colDeg, c) = 0 then
                  assignC (c + 1, idx)
                else (Array.update (colMap, c, idx); assignC (c + 1, idx + 1))
            in
              assignC (0, 0)
            end
          val remRowsList =
            let
              fun gatherR (r, accRev) =
                if r >= m then List.rev accRev
                else if Array.sub (rowElim, r) then gatherR (r + 1, accRev)
                else
                  let
                    val mapped =
                      List.mapPartial (fn (c, v) =>
                        let val c' = Array.sub (colMap, c)
                        in if c' >= 0 then SOME (c', v) else NONE end)
                        (Array.sub (rowsArr, r))
                  in
                    if List.null mapped then gatherR (r + 1, accRev)
                    else gatherR (r + 1, mapped :: accRev)
                  end
            in
              gatherR (0, [])
            end
          val mRem = List.length remRowsList

          val coreDivs : IntInf.int list =
            if mRem = 0 orelse nRem = 0 then []
            else
              let
                val cMat = rowsArrayToCsr (zeroI, mRem, nRem, Array.fromList remRowsList)
                val h1 = sparseHnfInt bdg cMat
                (* Trim zero rows of h1 *)
                val (_, _, h1All, _) = extractCleanRows (fn x => x = zeroI, h1)
                val h1NzList =
                  let
                    fun go (i, accRev) =
                      if i >= #nrows h1 then List.rev accRev
                      else
                        case Array.sub (h1All, i) of
                          [] => go (i + 1, accRev)
                        | row => go (i + 1, row :: accRev)
                  in
                    go (0, [])
                  end
                val rCore = List.length h1NzList
              in
                if rCore = 0 then []
                else
                  let
                    val h1Trim = rowsArrayToCsr (zeroI, rCore, nRem, Array.fromList h1NzList)
                    (* Row HNF of h1Trim^T produces square rCore x rCore upper-triangular nonsingular H2 *)
                    val h2 = sparseHnfInt bdg (transpose h1Trim)
                    val (_, _, h2All, _) = extractCleanRows (fn x => x = zeroI, h2)
                    val h2Rows = Array.tabulate (rCore, fn i => Array.sub (h2All, i))
                    val detD =
                      let
                        fun prodDiag (i, acc) =
                          if i >= rCore then acc
                          else
                            let
                              val dVal =
                                case Array.sub (h2Rows, i) of
                                  (_, v) :: _ => IntInf.abs v
                                | [] => zeroI
                            in
                              prodDiag (i + 1, IntInf.* (acc, dVal))
                            end
                      in
                        prodDiag (0, oneI)
                      end
                    val () =
                      if IntInf.> (IntInf.* (IntInf.fromInt rCore, IntInf.fromInt rCore),
                                   IntInf.fromInt (#maxNnz bdg)) then
                        E.raiseError (E.Budget, "SparseExactCore.sparseSnfInt",
                          "SNF core dimension " ^ Int.toString rCore ^ " exceeds maxNnz budget")
                      else ()
                  in
                    iliopoulosSnf (bdg, rCore, h2Rows, detD)
                  end
              end

          val nonUnitCombined = normalizeDiagDivisors (!isolatedRev @ coreDivs)
          fun prependOnes (0, acc) = acc
            | prependOnes (k, acc) = prependOnes (k - 1, oneI :: acc)
        in
          prependOnes (!unitCount, nonUnitCombined)
        end
    end

  (* ---- Sparse Modular Solver: x * A = b (mod m) ---- *)

  fun sparseCombMod (xs : (int * IntInf.int) list, ys : (int * IntInf.int) list,
                     a : IntInf.int, b : IntInf.int, mMod : IntInf.int)
      : (int * IntInf.int) list =
    let
      fun loop (l1, l2, accRev) =
        case (l1, l2) of
          ([], []) => List.rev accRev
        | ((c1, v1) :: r1, []) =>
            let val v = IntInf.mod (IntInf.* (a, v1), mMod)
            in
              if v = zeroI then loop (r1, [], accRev)
              else loop (r1, [], (c1, v) :: accRev)
            end
        | ([], (c2, v2) :: r2) =>
            let val v = IntInf.mod (IntInf.* (b, v2), mMod)
            in
              if v = zeroI then loop ([], r2, accRev)
              else loop ([], r2, (c2, v) :: accRev)
            end
        | ((c1, v1) :: r1, (c2, v2) :: r2) =>
            if c1 < c2 then
              let val v = IntInf.mod (IntInf.* (a, v1), mMod)
              in
                if v = zeroI then loop (r1, l2, accRev)
                else loop (r1, l2, (c1, v) :: accRev)
              end
            else if c2 < c1 then
              let val v = IntInf.mod (IntInf.* (b, v2), mMod)
              in
                if v = zeroI then loop (l1, r2, accRev)
                else loop (l1, r2, (c2, v) :: accRev)
              end
            else
              let val v = IntInf.mod (IntInf.+ (IntInf.* (a, v1), IntInf.* (b, v2)), mMod)
              in
                if v = zeroI then loop (r1, r2, accRev)
                else loop (r1, r2, (c1, v) :: accRev)
              end
    in
      loop (xs, ys, [])
    end

  fun modularSolution (bdg : budget) (a : IntInf.int csr, b : IntInf.int vector, mMod : IntInf.int)
      : IntInf.int vector option =
    let
      val () = validateBudget ("SparseExactCore.modularSolution", bdg)
      val m = #nrows a
      val n = #ncols a
    in
      if IntInf.<= (mMod, zeroI) then
        E.raiseError (E.Domain, "SparseExactCore.modularSolution",
          "modulus must be >= 1, got " ^ IntInf.toString mMod)
      else if Vector.length b <> n then
        E.raiseError (E.DimensionMismatch, "SparseExactCore.modularSolution",
          "rhs length " ^ Int.toString (Vector.length b) ^ " <> cols " ^ Int.toString n)
      else if mMod = oneI then
        SOME (Vector.tabulate (m, fn _ => zeroI))
      else if n = 0 then
        SOME (Vector.tabulate (m, fn _ => zeroI))
      else if m = 0 then
        let
          val allZero = Vector.foldl (fn (v, acc) => acc andalso IntInf.mod (v, mMod) = zeroI) true b
        in
          if allZero then SOME (Vector.fromList []) else NONE
        end
      else if isPrimeInf mMod then
        (* Fast prime-modulus path via sparse Markowitz LU over GF(mMod) *)
        let
          val fpCtx = mkPrimeFieldCtx mMod
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a
          val modRows = Array.tabulate (m, fn r =>
            let
              val lo = Vector.sub (rp, r)
              val hi = Vector.sub (rp, r + 1)
              fun gather (k, acc) =
                if k < lo then acc
                else
                  let val mv = IntInf.mod (Vector.sub (vs, k), mMod)
                  in
                    if mv = zeroI then gather (k - 1, acc)
                    else gather (k - 1, (Vector.sub (ci, k), mv) :: acc)
                  end
            in
              gather (hi - 1, [])
            end)
          val aMod = rowsArrayToCsr (zeroI, m, n, modRows)
          val bMod = Vector.map (fn x => IntInf.mod (x, mMod)) b
        in
          case solveAllLeft bdg fpCtx (aMod, bMod) of
            NONE => NONE
          | SOME {particular, ...} => SOME (Vector.map (fn x => IntInf.mod (x, mMod)) particular)
        end
      else
        (* Exact factor-free sparse HNF mod mMod tracking row combination coefficients *)
        let
          val (_, _, rawRows, initNnz) = extractCleanRows (fn x => IntInf.mod (x, mMod) = zeroI, a)
          val fillCap = fillLimitOf (bdg, Int.max (initNnz, m + n))
          val maxIt = #maxIters bdg
          val pivRows : ((int * IntInf.int) list * (int * IntInf.int) list) array =
            Array.tabulate (n, fn j => ([(j, mMod)], []))
          val pivActive = Array.array (n, false)
          val storedNnz = ref 0
          val steps = ref 0

          fun setPiv (j : int, newRow : (int * IntInf.int) list, newCoeff : (int * IntInf.int) list) : unit =
            let
              val oldLen =
                if Array.sub (pivActive, j) then
                  let val (orow, ocoeff) = Array.sub (pivRows, j)
                  in List.length orow + List.length ocoeff end
                else 0
              val newLen = List.length newRow + List.length newCoeff
            in
              storedNnz := !storedNnz - oldLen + newLen;
              checkFill ("SparseExactCore.modularSolution", fillCap, !storedNnz);
              Array.update (pivActive, j, true);
              Array.update (pivRows, j, (newRow, newCoeff))
            end

          fun reduceTailMod (leadPair : int * IntInf.int, tail : (int * IntInf.int) list,
                             coeff0 : (int * IntInf.int) list)
              : (int * IntInf.int) list * (int * IntInf.int) list =
            let
              fun loop ([], accRev, cCur) = (leadPair :: List.rev accRev, cCur)
                | loop ((c, v) :: xs, accRev, cCur) =
                    if not (Array.sub (pivActive, c)) then
                      loop (xs, (c, v) :: accRev, cCur)
                    else
                      let val (qRow, qCoeff) = Array.sub (pivRows, c)
                      in
                        case qRow of
                          [] => loop (xs, (c, v) :: accRev, cCur)
                        | (_, qv) :: _ =>
                            let val q = IntInf.div (v, qv)
                            in
                              if q = zeroI then loop (xs, (c, v) :: accRev, cCur)
                              else
                                let
                                  val () = steps := !steps + 1
                                  val () = checkIters ("SparseExactCore.modularSolution", maxIt, !steps)
                                  val negQ = IntInf.mod (IntInf.~ q, mMod)
                                  val next = sparseCombMod ((c, v) :: xs, qRow, oneI, negQ, mMod)
                                  val nextCoeff = sparseCombMod (cCur, qCoeff, oneI, negQ, mMod)
                                  val () = checkFill ("SparseExactCore.modularSolution", fillCap,
                                             !storedNnz + List.length next + List.length nextCoeff)
                                in
                                  case next of
                                    [] => loop ([], accRev, nextCoeff)
                                  | (c', v') :: xs' =>
                                      if c' = c then loop (xs', (c', v') :: accRev, nextCoeff)
                                      else loop (next, accRev, nextCoeff)
                                end
                            end
                      end
            in
              loop (tail, [], coeff0)
            end

          fun insertRow ([] : (int * IntInf.int) list, _ : (int * IntInf.int) list) : unit = ()
            | insertRow (w as ((j, v) :: _), wCoeff) =
                let
                  val () = steps := !steps + 1
                  val () = checkIters ("SparseExactCore.modularSolution", maxIt, !steps)
                  val (pRow, pCoeff) = Array.sub (pivRows, j)
                  val pv =
                    case pRow of
                      (_, d) :: _ => d
                    | [] => mMod
                  val (q, rem) = IntInf.quotRem (v, pv)
                in
                  if rem = zeroI then
                    let
                      val negQ = IntInf.mod (IntInf.~ q, mMod)
                      val w' = sparseCombMod (w, pRow, oneI, negQ, mMod)
                      val wc' = sparseCombMod (wCoeff, pCoeff, oneI, negQ, mMod)
                    in
                      insertRow (w', wc')
                    end
                  else
                    let
                      val {g, u, v = vv} = extGcdInf (pv, v)
                      val aa = IntInf.quot (pv, g)
                      val bb = IntInf.quot (v, g)
                      val newPivRaw = sparseCombMod (pRow, w, u, vv, mMod)
                      val newPCoeffRaw = sparseCombMod (pCoeff, wCoeff, u, vv, mMod)
                      val (newPiv, newPCoeff) =
                        case newPivRaw of
                          hdP :: tlP => reduceTailMod (hdP, tlP, newPCoeffRaw)
                        | [] => ([], newPCoeffRaw)
                      val newW = sparseCombMod (pRow, w, IntInf.~ bb, aa, mMod)
                      val newWCoeff = sparseCombMod (pCoeff, wCoeff, IntInf.~ bb, aa, mMod)
                      val () = setPiv (j, newPiv, newPCoeff)
                    in
                      insertRow (newW, newWCoeff)
                    end
                end

          val () =
            let
              fun loopR r =
                if r >= m then ()
                else
                  let
                    val w = List.mapPartial (fn (c, v) =>
                      let val mv = IntInf.mod (v, mMod)
                      in if mv = zeroI then NONE else SOME (c, mv) end) (Array.sub (rawRows, r))
                  in
                    insertRow (w, [(r, oneI)]);
                    loopR (r + 1)
                  end
            in
              loopR 0
            end

          val bSparse =
            let
              fun build (j, acc) =
                if j < 0 then acc
                else
                  let val v = IntInf.mod (Vector.sub (b, j), mMod)
                  in
                    if v = zeroI then build (j - 1, acc)
                    else build (j - 1, (j, v) :: acc)
                  end
            in
              build (n - 1, [])
            end

          fun solveRem ([], xAcc) = SOME xAcc
            | solveRem (rem as ((j, v) :: _), xAcc) =
                let
                  val () = steps := !steps + 1
                  val () = checkIters ("SparseExactCore.modularSolution", maxIt, !steps)
                  val (pRow, pCoeff) = Array.sub (pivRows, j)
                  val pv =
                    case pRow of
                      (_, d) :: _ => d
                    | [] => mMod
                  val (q, rMod) = IntInf.quotRem (v, pv)
                in
                  if rMod <> zeroI then NONE
                  else
                    let
                      val negQ = IntInf.mod (IntInf.~ q, mMod)
                      val rem' = sparseCombMod (rem, pRow, oneI, negQ, mMod)
                      val xAcc' = sparseCombMod (xAcc, pCoeff, oneI, IntInf.mod (q, mMod), mMod)
                    in
                      solveRem (rem', xAcc')
                    end
                end
        in
          case solveRem (bSparse, []) of
            NONE => NONE
          | SOME xSparse =>
              let
                val xArr = Array.array (m, zeroI)
                val () = List.app (fn (i, v) => Array.update (xArr, i, IntInf.mod (v, mMod))) xSparse
              in
                SOME (Array.vector xArr)
              end
        end
    end
end
