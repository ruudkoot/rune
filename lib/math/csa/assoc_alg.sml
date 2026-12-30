(* Finite-dimensional associative algebras over `Q` and `F_p` specified by
   left-multiplication tables: arithmetic, regular representations, group
   algebras and centers, Dickson/Ronyai Jacobson radical, Wedderburn-Malcev
   simple decomposition, central projections, subalgebras, quotients, tensor
   products, prime subalgebras, and isomorphism testing.

   Implements: ASSOC_ALG *)

structure AssocAlg :> ASSOC_ALG =
struct
  (* ---- Types ---- *)

  datatype alg_kind = TableAlg | CyclicAlg | QuatAlg

  datatype elt = Elt of Rational.t vector

  type t = {
    dim : int,
    char : IntInf.int,
    one : Rational.t vector,
    mulTable : RatMat.t vector,
    kind : alg_kind,
    traces : Rational.t vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3

  (* ---- Integer & modular arithmetic helpers ---- *)

  fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val r = IntInf.rem (a, p)
    in
      if IntInf.< (r, zeroI) then IntInf.+ (r, p) else r
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            if k = 1 then acc' else go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun extGcdInf (a : IntInf.int, b : IntInf.int)
        : {g : IntInf.int, u : IntInf.int, v : IntInf.int} =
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
      val {g, u = u0, v = v0} =
        go (IntInf.abs a, IntInf.abs b, oneI, zeroI, zeroI, oneI)
      val u = if IntInf.< (a, zeroI) then IntInf.~ u0 else u0
      val v = if IntInf.< (b, zeroI) then IntInf.~ v0 else v0
    in
      {g = g, u = u, v = v}
    end

  fun invModP (oper : string, a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val x = modPos (a, p)
    in
      if x = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "division by zero modulo prime")
      else
        let
          val {g, u, ...} = extGcdInf (x, p)
        in
          if g <> oneI then
            MathError.raiseError (MathError.DivByZero, oper, "non-invertible element modulo prime")
          else
            modPos (u, p)
        end
    end

  fun ratToFp (oper : string, p : IntInf.int, r : Rational.t) : IntInf.int =
    let
      val n = modPos (Rational.num r, p)
      val d = modPos (Rational.den r, p)
    in
      if d = zeroI then
        MathError.raiseError (MathError.DivByZero, oper, "rational denominator divisible by prime")
      else if d = oneI then n
      else modPos (IntInf.* (n, invModP (oper, d, p)), p)
    end

  fun fpToRat (v : IntInf.int) : Rational.t = Rational.fromIntInf v

  fun mkFpFieldCtx (p : IntInf.int) : IntInf.int RingCtx.field_ctx =
    let
      val ring : IntInf.int RingCtx.ring_ctx = {
        name = "F_" ^ IntInf.toString p,
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        isZero = fn x => modPos (x, p) = zeroI,
        equal = fn (a, b) => modPos (IntInf.- (a, b), p) = zeroI,
        compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
        toString = IntInf.toString,
        add = fn (a, b) => modPos (IntInf.+ (a, b), p),
        sub = fn (a, b) => modPos (IntInf.- (a, b), p),
        neg = fn a => modPos (IntInf.~ a, p),
        mul = fn (a, b) => modPos (IntInf.* (a, b), p),
        fromInt = fn a => modPos (a, p),
        invOpt = fn a =>
          let val x = modPos (a, p) in
            if x = zeroI then NONE else SOME (invModP ("FpFieldCtx.invOpt", x, p))
          end
      }
    in
      {
        ring = ring,
        inv = fn a => invModP ("FpFieldCtx.inv", a, p),
        divF = fn (a, b) => modPos (IntInf.* (a, invModP ("FpFieldCtx.divF", b, p)), p),
        fromRational = fn r => ratToFp ("FpFieldCtx.fromRational", p, r)
      }
    end

  (* ---- Field-polymorphic matrix & vector utilities ---- *)

  fun mkMatFromRows (r : int, c : int, rows : Rational.t vector vector) : RatMat.t =
    if r = 0 then
      RatMat.transpose (RatMat.fromRows (Vector.tabulate (c, fn _ => Vector.fromList [])))
    else if c = 0 then
      RatMat.fromRows (Vector.tabulate (r, fn _ => Vector.fromList []))
    else
      RatMat.fromRows rows

  fun mkMatFromCols (r : int, c : int, cols : Rational.t vector vector) : RatMat.t =
    if c = 0 then
      RatMat.fromRows (Vector.tabulate (r, fn _ => Vector.fromList []))
    else if r = 0 then
      RatMat.transpose (RatMat.fromRows (Vector.tabulate (c, fn _ => Vector.fromList [])))
    else
      RatMat.fromRows (Vector.tabulate (r, fn i =>
        Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i))))

  fun ratMatToQMat (m : RatMat.t) : Rational.t MatCtx.mat =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
    in
      if r = 0 then Vector.fromList []
      else Vector.tabulate (r, fn i => Vector.tabulate (c, fn j => RatMat.sub (m, i, j)))
    end

  fun qMatToRatMat (r : int, c : int, m : Rational.t MatCtx.mat) : RatMat.t =
    mkMatFromRows (r, c, m)

  fun ratMatToFpMat (oper : string, p : IntInf.int, m : RatMat.t) : IntInf.int MatCtx.mat =
    let
      val r = RatMat.rows m
      val c = RatMat.cols m
    in
      if r = 0 then Vector.fromList []
      else
        Vector.tabulate (r, fn i =>
          Vector.tabulate (c, fn j => ratToFp (oper, p, RatMat.sub (m, i, j))))
    end

  fun fpMatToRatMat (p : IntInf.int, r : int, c : int, m : IntInf.int MatCtx.mat) : RatMat.t =
    if r = 0 orelse c = 0 then mkMatFromRows (r, c, Vector.fromList [])
    else
      RatMat.fromRows (Vector.tabulate (r, fn i =>
        let val row = Vector.sub (m, i) in
          Vector.tabulate (c, fn j => fpToRat (modPos (Vector.sub (row, j), p)))
        end))

  fun vecToColMat (v : 'a vector) : 'a MatCtx.mat =
    Vector.tabulate (Vector.length v, fn i => Vector.fromList [Vector.sub (v, i)])

  fun colMatToVec (r : int, m : 'a MatCtx.mat) : 'a vector =
    Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), 0))

  fun matCols (r : int, m : 'a MatCtx.mat) : 'a vector vector =
    if r = 0 then Vector.fromList []
    else
      let
        val c = Vector.length (Vector.sub (m, 0))
      in
        Vector.tabulate (c, fn j =>
          Vector.tabulate (r, fn i => Vector.sub (Vector.sub (m, i), j)))
      end

  fun colsToMat (r : int, cols : 'a vector vector) : 'a MatCtx.mat =
    if r = 0 then Vector.fromList []
    else
      let
        val c = Vector.length cols
      in
        Vector.tabulate (r, fn i =>
          Vector.tabulate (c, fn j => Vector.sub (Vector.sub (cols, j), i)))
      end

  fun zeroMatCtx (fctx : 'a RingCtx.field_ctx) (r : int, c : int) : 'a MatCtx.mat =
    let
      val z = #zero (#ring fctx)
      val zRow = Vector.tabulate (c, fn _ => z)
    in
      Vector.tabulate (r, fn _ => zRow)
    end

  fun idMatCtx (fctx : 'a RingCtx.field_ctx) (n : int) : 'a MatCtx.mat =
    let
      val rCtx = #ring fctx
      val z = #zero rCtx
      val o1 = #one rCtx
    in
      Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then o1 else z))
    end

  fun subMatCtx (fctx : 'a RingCtx.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val rCtx = #ring fctx
      val r = Vector.length a
    in
      if r = 0 then Vector.fromList []
      else
        let val c = Vector.length (Vector.sub (a, 0)) in
          Vector.tabulate (r, fn i =>
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
            in
              Vector.tabulate (c, fn j => #sub rCtx (Vector.sub (ra, j), Vector.sub (rb, j)))
            end)
        end
    end

  fun scaleMatCtx (fctx : 'a RingCtx.field_ctx) (s : 'a, a : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val rCtx = #ring fctx
    in
      Vector.map (Vector.map (fn x => #mul rCtx (s, x))) a
    end

  fun matVecMulCtx (fctx : 'a RingCtx.field_ctx) (a : 'a MatCtx.mat, v : 'a vector) : 'a vector =
    let
      val rCtx = #ring fctx
      val r = Vector.length a
    in
      if r = 0 then Vector.fromList []
      else
        let val c = Vector.length v in
          Vector.tabulate (r, fn i =>
            let
              val row = Vector.sub (a, i)
              fun loop (j, acc) =
                if j >= c then acc
                else loop (j + 1, #add rCtx (acc, #mul rCtx (Vector.sub (row, j), Vector.sub (v, j))))
            in
              loop (0, #zero rCtx)
            end)
        end
    end

  fun matPowCtx (fctx : 'a RingCtx.field_ctx) (n : int, a : 'a MatCtx.mat, e : int) : 'a MatCtx.mat =
    let
      val rCtx = #ring fctx
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then MatCtx.mul rCtx (acc, base) else acc
          in
            if k = 1 then acc'
            else go (MatCtx.mul rCtx (base, base), k div 2, acc')
          end
    in
      go (a, e, idMatCtx fctx n)
    end

  fun kerSafe (fctx : 'a RingCtx.field_ctx) (r : int, c : int, a : 'a MatCtx.mat) : 'a MatCtx.mat * int =
    if c = 0 then (Vector.fromList [], 0)
    else if r = 0 then (idMatCtx fctx c, c)
    else if r <= 256 then
      let
        val k = MatCtx.ker fctx a
        val kCols = if Vector.length k = 0 then 0 else Vector.length (Vector.sub (k, 0))
      in
        (k, kCols)
      end
    else
      let
        val rCtx = #ring fctx
        fun processBatch (startIdx : int, curBasis : 'a MatCtx.mat, curDim : int) : 'a MatCtx.mat * int =
          if startIdx >= r orelse curDim = 0 then (curBasis, curDim)
          else
            let
              val take = Int.min (128, r - startIdx)
              val chunk = Vector.tabulate (take, fn i => Vector.sub (a, startIdx + i))
              val sys = MatCtx.mul rCtx (chunk, curBasis)
              val k = MatCtx.ker fctx sys
              val kCols = if Vector.length k = 0 then 0 else Vector.length (Vector.sub (k, 0))
              val nextBasis =
                if kCols = 0 then zeroMatCtx fctx (c, 0)
                else MatCtx.mul rCtx (curBasis, k)
            in
              processBatch (startIdx + take, nextBasis, kCols)
            end
      in
        processBatch (0, idMatCtx fctx c, c)
      end

  fun imageSafe (fctx : 'a RingCtx.field_ctx) (r : int, c : int, a : 'a MatCtx.mat) : 'a MatCtx.mat * int =
    if r = 0 orelse c = 0 then (zeroMatCtx fctx (r, 0), 0)
    else if c <= 256 then
      let
        val im = MatCtx.image fctx a
        val imCols = if Vector.length im = 0 then 0 else Vector.length (Vector.sub (im, 0))
      in
        (im, imCols)
      end
    else
      let
        val allCols = matCols (r, a)
        fun processBatch (startIdx : int, curMat : 'a MatCtx.mat, curCols : int) : 'a MatCtx.mat * int =
          if startIdx >= c orelse curCols >= r then (curMat, curCols)
          else
            let
              val maxBatch = Int.max (1, Int.min (256, 512 - curCols))
              val take = Int.min (maxBatch, c - startIdx)
              val curVecs = if curCols = 0 then Vector.fromList [] else matCols (r, curMat)
              val sliceVecs = Vector.tabulate (take, fn k => Vector.sub (allCols, startIdx + k))
              val combined = colsToMat (r, Vector.concat [curVecs, sliceVecs])
              val nextIm = MatCtx.image fctx combined
              val nextCols = if Vector.length nextIm = 0 then 0 else Vector.length (Vector.sub (nextIm, 0))
            in
              processBatch (startIdx + take, nextIm, nextCols)
            end
      in
        processBatch (0, zeroMatCtx fctx (r, 0), 0)
      end

  fun vecIsZeroCtx (fctx : 'a RingCtx.field_ctx) (v : 'a vector) : bool =
    let
      val rCtx = #ring fctx
      val n = Vector.length v
      fun go i =
        if i >= n then true
        else if #isZero rCtx (Vector.sub (v, i)) then go (i + 1)
        else false
    in
      go 0
    end

  fun matEqualCtx (fctx : 'a RingCtx.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val rCtx = #ring fctx
      val ra = Vector.length a
    in
      if ra <> Vector.length b then false
      else if ra = 0 then true
      else
        let
          val ca = Vector.length (Vector.sub (a, 0))
          fun go (i, j) =
            if i >= ra then true
            else if j >= ca then go (i + 1, 0)
            else if #equal rCtx (Vector.sub (Vector.sub (a, i), j), Vector.sub (Vector.sub (b, i), j)) then
              go (i, j + 1)
            else false
        in
          go (0, 0)
        end
    end

  (* Ensure basis has col 0 = firstCol (if firstCol is nonzero) and columns span {firstCol} U cols(rest) *)
  fun basisWithFirst (fctx : 'a RingCtx.field_ctx)
        (r : int, firstCol : 'a vector, rest : 'a MatCtx.mat, restCols : int) : 'a MatCtx.mat * int =
    if restCols = 0 then (vecToColMat firstCol, 1)
    else
      let
        val restVecs = matCols (r, rest)
        val allCols = Vector.concat [Vector.fromList [firstCol], restVecs]
        val mat = colsToMat (r, allCols)
      in
        imageSafe fctx (r, 1 + restCols, mat)
      end

  (* Incremental span filter: returns basis of cols with col 0 = firstCol preserved *)
  fun spanWithFirst (fctx : 'a RingCtx.field_ctx)
        (r : int, firstCol : 'a vector, candidates : 'a vector list) : 'a MatCtx.mat * int =
    let
      fun addIfIndep (curMat, curCols, v) =
        case MatCtx.inverseImage fctx (curMat, vecToColMat v) of
          SOME _ => (curMat, curCols)
        | NONE =>
            let
              val nextCols = Vector.concat [matCols (r, curMat), Vector.fromList [v]]
            in
              (colsToMat (r, nextCols), curCols + 1)
            end
      val initMat = vecToColMat firstCol
      val (finalMat, finalCols) =
        List.foldl (fn (v, (m, c)) => addIfIndep (m, c, v)) (initMat, 1) candidates
    in
      (finalMat, finalCols)
    end

  (* ---- Coordinate normalization & validation ---- *)

  fun validatePrimeOpt (oper : string, primeOpt : IntInf.int option) : IntInf.int =
    case primeOpt of
      NONE => zeroI
    | SOME p =>
        if IntInf.< (p, twoI) then
          MathError.raiseError (MathError.Domain, oper, "prime modulus must be >= 2")
        else if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, oper, "modulus is not prime")
        else p

  fun normalizeCoords (oper : string, al : t, Elt cs : elt) : Rational.t vector =
    if Vector.length cs <> #dim al then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "coordinate vector length mismatch: expected " ^ Int.toString (#dim al) ^
        ", got " ^ Int.toString (Vector.length cs))
    else if #char al = zeroI then cs
    else
      let val p = #char al in
        Vector.map (fn r => fpToRat (ratToFp (oper, p, r))) cs
      end

  fun coordsToFp (oper : string, p : IntInf.int, d : int, Elt cs : elt) : IntInf.int vector =
    if Vector.length cs <> d then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "coordinate vector length mismatch: expected " ^ Int.toString d ^
        ", got " ^ Int.toString (Vector.length cs))
    else
      Vector.map (fn r => ratToFp (oper, p, r)) cs

  fun coordsToQ (oper : string, d : int, Elt cs : elt) : Rational.t vector =
    if Vector.length cs <> d then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "coordinate vector length mismatch: expected " ^ Int.toString d ^
        ", got " ^ Int.toString (Vector.length cs))
    else cs

  (* ---- Construction and inspection ---- *)

  fun buildAlg (d : int, p : IntInf.int, one : Rational.t vector, tables : RatMat.t vector, kind : alg_kind) : t =
    let
      val traces =
        if p = zeroI then
          Vector.tabulate (d, fn i =>
            let
              val m = Vector.sub (tables, i)
              fun sumDiag (k, acc) =
                if k >= d then acc
                else sumDiag (k + 1, Rational.+ (acc, RatMat.sub (m, k, k)))
            in
              sumDiag (0, Rational.zero)
            end)
        else
          Vector.tabulate (d, fn i =>
            let
              val m = Vector.sub (tables, i)
              fun sumDiag (k, acc) =
                if k >= d then acc
                else sumDiag (k + 1, modPos (IntInf.+ (acc, ratToFp ("AssocAlg.buildAlg", p, RatMat.sub (m, k, k))), p))
            in
              fpToRat (sumDiag (0, zeroI))
            end)
    in
      {
        dim = d,
        char = p,
        one = one,
        mulTable = tables,
        kind = kind,
        traces = traces
      }
    end

  fun isStandardOne (fctx : 'a RingCtx.field_ctx) (d : int, tables : 'a MatCtx.mat vector) : bool =
    let
      val rCtx = #ring fctx
      val z = #zero rCtx
      val o1 = #one rCtx
      val m0 = Vector.sub (tables, 0)
      fun checkM0 (i, j) =
        if i >= d then true
        else if j >= d then checkM0 (i + 1, 0)
        else
          let val expected = if i = j then o1 else z in
            if #equal rCtx (Vector.sub (Vector.sub (m0, i), j), expected) then checkM0 (i, j + 1)
            else false
          end
      fun checkCol0 (i, k) =
        if i >= d then true
        else if k >= d then checkCol0 (i + 1, 0)
        else
          let
            val mi = Vector.sub (tables, i)
            val expected = if k = i then o1 else z
          in
            if #equal rCtx (Vector.sub (Vector.sub (mi, k), 0), expected) then checkCol0 (i, k + 1)
            else false
          end
    in
      checkM0 (0, 0) andalso checkCol0 (0, 0)
    end

  fun findIdentityCtx (fctx : 'a RingCtx.field_ctx) (d : int, tables : 'a MatCtx.mat vector) : 'a vector option =
    if isStandardOne fctx (d, tables) then
      let val rCtx = #ring fctx in
        SOME (Vector.tabulate (d, fn i => if i = 0 then #one rCtx else #zero rCtx))
      end
    else
      let
        val rCtx = #ring fctx
        val z = #zero rCtx
        val o1 = #one rCtx
        fun stepBlock (eqMat : 'a MatCtx.mat, rhsVec : 'a vector,
                       curX0 : 'a vector, curBasis : 'a MatCtx.mat, curDim : int)
              : ('a vector * 'a MatCtx.mat * int) option =
          let
            val prodX0 = matVecMulCtx fctx (eqMat, curX0)
            val effRhs = Vector.tabulate (d, fn k => #sub rCtx (Vector.sub (rhsVec, k), Vector.sub (prodX0, k)))
          in
            if curDim = 0 then
              if vecIsZeroCtx fctx effRhs then SOME (curX0, curBasis, 0) else NONE
            else
              let
                val sys = MatCtx.mul rCtx (eqMat, curBasis)
              in
                case MatCtx.inverseImage fctx (sys, vecToColMat effRhs) of
                  NONE => NONE
                | SOME z0Mat =>
                    let
                      val z0 = colMatToVec (curDim, z0Mat)
                      val delta = matVecMulCtx fctx (curBasis, z0)
                      val nextX0 = Vector.tabulate (d, fn i => #add rCtx (Vector.sub (curX0, i), Vector.sub (delta, i)))
                      val (kMat, kDim) = kerSafe fctx (d, curDim, sys)
                      val nextBasis =
                        if kDim = 0 then zeroMatCtx fctx (d, 0)
                        else MatCtx.mul rCtx (curBasis, kMat)
                    in
                      SOME (nextX0, nextBasis, kDim)
                    end
              end
          end
        fun solveLeft (j : int, curX0 : 'a vector, curBasis : 'a MatCtx.mat, curDim : int)
              : ('a vector * 'a MatCtx.mat * int) option =
          if j >= d then SOME (curX0, curBasis, curDim)
          else
            let
              val eqMat = Vector.tabulate (d, fn k =>
                Vector.tabulate (d, fn i => Vector.sub (Vector.sub (Vector.sub (tables, i), k), j)))
              val rhsVec = Vector.tabulate (d, fn k => if k = j then o1 else z)
            in
              case stepBlock (eqMat, rhsVec, curX0, curBasis, curDim) of
                NONE => NONE
              | SOME (x', b', d') => solveLeft (j + 1, x', b', d')
            end
        fun solveRight (j : int, curX0 : 'a vector, curBasis : 'a MatCtx.mat, curDim : int)
              : ('a vector * 'a MatCtx.mat * int) option =
          if j >= d then SOME (curX0, curBasis, curDim)
          else
            let
              val eqMat = Vector.sub (tables, j)
              val rhsVec = Vector.tabulate (d, fn k => if k = j then o1 else z)
            in
              case stepBlock (eqMat, rhsVec, curX0, curBasis, curDim) of
                NONE => NONE
              | SOME (x', b', d') => solveRight (j + 1, x', b', d')
            end
        val initX0 = Vector.tabulate (d, fn _ => z)
      in
        case solveLeft (0, initX0, idMatCtx fctx d, d) of
          NONE => NONE
        | SOME (x1, b1, d1) =>
            case solveRight (0, x1, b1, d1) of
              NONE => NONE
            | SOME (u, _, _) => SOME u
      end

  fun tableInit (mulTables : RatMat.t vector, primeOpt : IntInf.int option) : t =
    let
      val d = Vector.length mulTables
      val () =
        if d <= 0 then
          MathError.raiseError (MathError.Domain, "AssocAlg.tableInit", "algebra dimension must be >= 1")
        else ()
      val () = MathBudget.checkMatrixDim (MathBudget.default, "AssocAlg.tableInit", d, d)
      val p = validatePrimeOpt ("AssocAlg.tableInit", primeOpt)
      val () =
        Vector.app (fn m =>
          if RatMat.rows m <> d orelse RatMat.cols m <> d then
            MathError.raiseError (MathError.DimensionMismatch, "AssocAlg.tableInit",
              "multiplication matrix must be " ^ Int.toString d ^ "x" ^ Int.toString d)
          else ()) mulTables
    in
      if p = zeroI then
        let
          val tables = Vector.map ratMatToQMat mulTables
        in
          case findIdentityCtx RingCtx.ratFieldCtx (d, tables) of
            NONE =>
              MathError.raiseError (MathError.Domain, "AssocAlg.tableInit",
                "multiplication table does not define a unital algebra")
          | SOME oneVec =>
              buildAlg (d, zeroI, oneVec, mulTables, TableAlg)
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val tables = Vector.map (fn m => ratMatToFpMat ("AssocAlg.tableInit", p, m)) mulTables
          val normTables = Vector.map (fn m => fpMatToRatMat (p, d, d, m)) tables
        in
          case findIdentityCtx fctx (d, tables) of
            NONE =>
              MathError.raiseError (MathError.Domain, "AssocAlg.tableInit",
                "multiplication table does not define a unital algebra")
          | SOME oneVec =>
              buildAlg (d, p, Vector.map fpToRat oneVec, normTables, TableAlg)
        end
    end

  (* ---- Permutation group closure & indexing ---- *)

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let
      val n = Vector.length a
      fun go i =
        if i >= n then EQUAL
        else
          case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  datatype perm_map =
      PMLeaf
    | PMNode of int vector * int * perm_map * perm_map

  fun pmFind (m : perm_map, key : int vector) : int option =
    case m of
      PMLeaf => NONE
    | PMNode (k, v, l, r) =>
        case cmpIntVec (key, k) of
          EQUAL => SOME v
        | LESS => pmFind (l, key)
        | GREATER => pmFind (r, key)

  fun pmInsert (m : perm_map, key : int vector, v : int) : perm_map =
    case m of
      PMLeaf => PMNode (key, v, PMLeaf, PMLeaf)
    | PMNode (k, kv, l, r) =>
        case cmpIntVec (key, k) of
          EQUAL => PMNode (k, v, l, r)
        | LESS => PMNode (k, kv, pmInsert (l, key, v), r)
        | GREATER => PMNode (k, kv, l, pmInsert (r, key, v))

  fun buildBalancedPM (sorted : (int vector * int) vector, lo : int, hi : int) : perm_map =
    if lo >= hi then PMLeaf
    else
      let
        val mid = lo + (hi - lo) div 2
        val (k, v) = Vector.sub (sorted, mid)
      in
        PMNode (k, v, buildBalancedPM (sorted, lo, mid), buildBalancedPM (sorted, mid + 1, hi))
      end

  fun sortPairs (xs : (int vector * int) list) : (int vector * int) list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmpIntVec (#1 x, #1 y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val n = List.length ls div 2
              fun split (0, acc, rest) = (List.rev acc, rest)
                | split (k, acc, h :: t) = split (k - 1, h :: acc, t)
                | split (_, acc, []) = (List.rev acc, [])
              val (a, b) = split (n, [], ls)
            in
              merge (msort a, msort b)
            end
    in
      msort xs
    end

  fun closeGroup (oper : string, maxOrder : int, gens : Perm.t list) : Perm.t vector * perm_map =
    case gens of
      [] => MathError.raiseError (MathError.Domain, oper, "group cannot be empty")
    | g0 :: rest =>
        let
          val deg = Perm.degree g0
          val () =
            List.app (fn g =>
              if Perm.degree g <> deg then
                MathError.raiseError (MathError.DimensionMismatch, oper, "permutation degrees differ")
              else ()) rest
          val idP = Perm.identity deg
          fun seedLoop ([], idx, accRev, mp) = (idx, accRev, mp)
            | seedLoop (g :: gs, idx, accRev, mp) =
                let val img = Perm.toImages g in
                  case pmFind (mp, img) of
                    SOME _ => seedLoop (gs, idx, accRev, mp)
                  | NONE =>
                      if idx >= maxOrder then
                        MathError.raiseError (MathError.Budget, oper,
                          "group order exceeds budget (" ^ Int.toString maxOrder ^ ")")
                      else
                        seedLoop (gs, idx + 1, g :: accRev, pmInsert (mp, img, idx))
                end
          val (idx0, acc0, mp0) = seedLoop (idP :: gens, 0, [], PMLeaf)
          val initList = List.rev acc0
          val nonIdGens =
            case initList of
              _ :: tl => tl
            | [] => []
          fun bfs ([], [], _, accRev, mp) = (List.rev accRev, mp)
            | bfs ([], qBack, idx, accRev, mp) = bfs (List.rev qBack, [], idx, accRev, mp)
            | bfs (cur :: qFront, qBack, idx, accRev, mp) =
                let
                  fun mulEach ([], i, qb, aRev, m) = (i, qb, aRev, m)
                    | mulEach (s :: ss, i, qb, aRev, m) =
                        let
                          val p1 = Perm.compose (cur, s)
                          val img1 = Perm.toImages p1
                          val (i1, qb1, a1, m1) =
                            case pmFind (m, img1) of
                              SOME _ => (i, qb, aRev, m)
                            | NONE =>
                                if i >= maxOrder then
                                  MathError.raiseError (MathError.Budget, oper,
                                    "group order exceeds budget (" ^ Int.toString maxOrder ^ ")")
                                else
                                  (i + 1, p1 :: qb, p1 :: aRev, pmInsert (m, img1, i))
                        in
                          mulEach (ss, i1, qb1, a1, m1)
                        end
                  val (idx', qBack', accRev', mp') = mulEach (nonIdGens, idx, qBack, accRev, mp)
                in
                  bfs (qFront, qBack', idx', accRev', mp')
                end
          val (allList, _) = bfs (initList, [], idx0, acc0, mp0)
          val vec = Vector.fromList allList
          val sorted = Vector.fromList (sortPairs (List.tabulate (Vector.length vec, fn i => (Perm.toImages (Vector.sub (vec, i)), i))))
          val balanced = buildBalancedPM (sorted, 0, Vector.length sorted)
        in
          (vec, balanced)
        end

  fun groupAlg (group : Perm.t list, primeOpt : IntInf.int option) : t =
    let
      val p = validatePrimeOpt ("AssocAlg.groupAlg", primeOpt)
      val (elts, pm) = closeGroup ("AssocAlg.groupAlg", #maxMatrixDim MathBudget.default, group)
      val n = Vector.length elts
      fun idxOf g =
        case pmFind (pm, Perm.toImages g) of
          SOME k => k
        | NONE => MathError.raiseError (MathError.Domain, "AssocAlg.groupAlg", "internal group closure error")
      val tables = Vector.tabulate (n, fn i =>
        let
          val gi = Vector.sub (elts, i)
          val cols = Vector.tabulate (n, fn j => idxOf (Perm.compose (gi, Vector.sub (elts, j))))
        in
          RatMat.fromRows (Vector.tabulate (n, fn k =>
            Vector.tabulate (n, fn j =>
              if Vector.sub (cols, j) = k then Rational.one else Rational.zero)))
        end)
    in
      tableInit (tables, if p = zeroI then NONE else SOME p)
    end

  fun groupCenter (group : Perm.t list, primeOpt : IntInf.int option) : t =
    let
      val p = validatePrimeOpt ("AssocAlg.groupCenter", primeOpt)
      val (elts, pm) = closeGroup ("AssocAlg.groupCenter", 4096, group)
      val n = Vector.length elts
      fun idxOf g =
        case pmFind (pm, Perm.toImages g) of
          SOME k => k
        | NONE => MathError.raiseError (MathError.Domain, "AssocAlg.groupCenter", "internal group closure error")
      val invElts = Vector.tabulate (n, fn i => Perm.inv (Vector.sub (elts, i)))
      val mulTab = Vector.tabulate (n, fn i =>
        let val gi = Vector.sub (elts, i) in
          Vector.tabulate (n, fn j => idxOf (Perm.compose (gi, Vector.sub (elts, j))))
        end)
      val classOf = Array.array (n, ~1)
      fun collectClasses (i : int, cIdx : int, acc : int list list) : int list list =
        if i >= n then List.rev acc
        else if Array.sub (classOf, i) >= 0 then collectClasses (i + 1, cIdx, acc)
        else
          let
            val gi = Vector.sub (elts, i)
            fun addConj (gIdx, members) =
              if gIdx >= n then members
              else
                let
                  val g = Vector.sub (elts, gIdx)
                  val gInv = Vector.sub (invElts, gIdx)
                  val conj = idxOf (Perm.compose (g, Perm.compose (gi, gInv)))
                in
                  if Array.sub (classOf, conj) >= 0 then addConj (gIdx + 1, members)
                  else (Array.update (classOf, conj, cIdx); addConj (gIdx + 1, conj :: members))
                end
            val members = addConj (0, [])
          in
            collectClasses (i + 1, cIdx + 1, members :: acc)
          end
      val classes = Vector.fromList (List.map Vector.fromList (collectClasses (0, 0, [])))
      val r = Vector.length classes
      val classSizes = Vector.map Vector.length classes
      val tables = Vector.tabulate (r, fn i =>
        let
          val ci = Vector.sub (classes, i)
          val cols = Vector.tabulate (r, fn j =>
            let
              val cj = Vector.sub (classes, j)
              val counts = Array.array (r, zeroI)
              fun loopA ia =
                if ia >= Vector.length ci then ()
                else
                  let
                    val a = Vector.sub (ci, ia)
                    val rowA = Vector.sub (mulTab, a)
                    fun loopB ib =
                      if ib >= Vector.length cj then ()
                      else
                        let
                          val b = Vector.sub (cj, ib)
                          val ab = Vector.sub (rowA, b)
                          val k = Array.sub (classOf, ab)
                        in
                          Array.update (counts, k, IntInf.+ (Array.sub (counts, k), oneI));
                          loopB (ib + 1)
                        end
                  in
                    loopB 0;
                    loopA (ia + 1)
                  end
              val () = loopA 0
            in
              Vector.tabulate (r, fn k =>
                let
                  val sz = IntInf.fromInt (Vector.sub (classSizes, k))
                  val q = IntInf.quot (Array.sub (counts, k), sz)
                in
                  if p = zeroI then Rational.fromIntInf q else Rational.fromIntInf (modPos (q, p))
                end)
            end)
        in
          mkMatFromCols (r, r, cols)
        end)
    in
      tableInit (tables, if p = zeroI then NONE else SOME p)
    end

  fun dim (al : t) : int = #dim al
  fun char (al : t) : IntInf.int = #char al
  fun algType (al : t) : alg_kind = #kind al
  fun mulTable (al : t) : RatMat.t vector = #mulTable al

  (* ---- Element arithmetic and linear representation ---- *)

  fun fromCoords (cs : Rational.t vector) : elt = Elt cs
  fun toCoords (Elt cs : elt) : Rational.t vector = cs

  fun add (al : t, x : elt, y : elt) : elt =
    let
      val vx = normalizeCoords ("AssocAlg.add", al, x)
      val vy = normalizeCoords ("AssocAlg.add", al, y)
      val d = #dim al
      val p = #char al
    in
      if p = zeroI then
        Elt (Vector.tabulate (d, fn i => Rational.+ (Vector.sub (vx, i), Vector.sub (vy, i))))
      else
        Elt (Vector.tabulate (d, fn i =>
          fpToRat (modPos (IntInf.+ (Rational.num (Vector.sub (vx, i)), Rational.num (Vector.sub (vy, i))), p))))
    end

  fun sub (al : t, x : elt, y : elt) : elt =
    let
      val vx = normalizeCoords ("AssocAlg.sub", al, x)
      val vy = normalizeCoords ("AssocAlg.sub", al, y)
      val d = #dim al
      val p = #char al
    in
      if p = zeroI then
        Elt (Vector.tabulate (d, fn i => Rational.- (Vector.sub (vx, i), Vector.sub (vy, i))))
      else
        Elt (Vector.tabulate (d, fn i =>
          fpToRat (modPos (IntInf.- (Rational.num (Vector.sub (vx, i)), Rational.num (Vector.sub (vy, i))), p))))
    end

  fun neg (al : t, x : elt) : elt =
    let
      val vx = normalizeCoords ("AssocAlg.neg", al, x)
      val p = #char al
    in
      if p = zeroI then Elt (Vector.map Rational.~ vx)
      else Elt (Vector.map (fn r => fpToRat (modPos (IntInf.~ (Rational.num r), p))) vx)
    end

  fun scaleElt (al : t, c : Rational.t, x : elt) : elt =
    let
      val vx = normalizeCoords ("AssocAlg.scale", al, x)
      val p = #char al
    in
      if p = zeroI then Elt (Vector.map (fn v => Rational.* (c, v)) vx)
      else
        let val cf = ratToFp ("AssocAlg.scale", p, c) in
          Elt (Vector.map (fn v => fpToRat (modPos (IntInf.* (cf, Rational.num v), p))) vx)
        end
    end

  fun mul (al : t, x : elt, y : elt) : elt =
    let
      val d = #dim al
      val p = #char al
      val tables = #mulTable al
    in
      if p = zeroI then
        let
          val vx = coordsToQ ("AssocAlg.mul", d, x)
          val vy = coordsToQ ("AssocAlg.mul", d, y)
          val out = Array.array (d, Rational.zero)
          fun outer i =
            if i >= d then ()
            else
              let val xi = Vector.sub (vx, i) in
                if Rational.isZero xi then outer (i + 1)
                else
                  let
                    val mi = Vector.sub (tables, i)
                    fun rowLoop k =
                      if k >= d then ()
                      else
                        let
                          fun colLoop (j, acc) =
                            if j >= d then acc
                            else
                              let val yj = Vector.sub (vy, j) in
                                if Rational.isZero yj then colLoop (j + 1, acc)
                                else colLoop (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (mi, k, j), yj)))
                              end
                          val s = colLoop (0, Rational.zero)
                        in
                          if not (Rational.isZero s) then
                            Array.update (out, k, Rational.+ (Array.sub (out, k), Rational.* (xi, s)))
                          else ();
                          rowLoop (k + 1)
                        end
                  in
                    rowLoop 0;
                    outer (i + 1)
                  end
              end
          val () = outer 0
        in
          Elt (Array.vector out)
        end
      else
        let
          val vx = coordsToFp ("AssocAlg.mul", p, d, x)
          val vy = coordsToFp ("AssocAlg.mul", p, d, y)
          val out = Array.array (d, zeroI)
          fun outer i =
            if i >= d then ()
            else
              let val xi = Vector.sub (vx, i) in
                if xi = zeroI then outer (i + 1)
                else
                  let
                    val mi = Vector.sub (tables, i)
                    fun rowLoop k =
                      if k >= d then ()
                      else
                        let
                          fun colLoop (j, acc) =
                            if j >= d then acc
                            else
                              let val yj = Vector.sub (vy, j) in
                                if yj = zeroI then colLoop (j + 1, acc)
                                else colLoop (j + 1, IntInf.+ (acc, IntInf.* (Rational.num (RatMat.sub (mi, k, j)), yj)))
                              end
                          val s = modPos (colLoop (0, zeroI), p)
                        in
                          if s <> zeroI then
                            Array.update (out, k, modPos (IntInf.+ (Array.sub (out, k), IntInf.* (xi, s)), p))
                          else ();
                          rowLoop (k + 1)
                        end
                  in
                    rowLoop 0;
                    outer (i + 1)
                  end
              end
          val () = outer 0
        in
          Elt (Vector.map fpToRat (Array.vector out))
        end
    end

  fun sqr (al : t, x : elt) : elt = mul (al, x, x)

  fun toMatrix (al : t, x : elt, rightMul : bool) : RatMat.t =
    let
      val d = #dim al
      val p = #char al
      val tables = #mulTable al
    in
      if p = zeroI then
        let val vx = coordsToQ ("AssocAlg.toMatrix", d, x) in
          if not rightMul then
            RatMat.fromRows (Vector.tabulate (d, fn k =>
              Vector.tabulate (d, fn j =>
                let
                  fun sumI (i, acc) =
                    if i >= d then acc
                    else
                      let val xi = Vector.sub (vx, i) in
                        if Rational.isZero xi then sumI (i + 1, acc)
                        else sumI (i + 1, Rational.+ (acc, Rational.* (xi, RatMat.sub (Vector.sub (tables, i), k, j))))
                      end
                in
                  sumI (0, Rational.zero)
                end)))
          else
            RatMat.fromRows (Vector.tabulate (d, fn k =>
              Vector.tabulate (d, fn i =>
                let
                  val mi = Vector.sub (tables, i)
                  fun sumJ (j, acc) =
                    if j >= d then acc
                    else
                      let val xj = Vector.sub (vx, j) in
                        if Rational.isZero xj then sumJ (j + 1, acc)
                        else sumJ (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (mi, k, j), xj)))
                      end
                in
                  sumJ (0, Rational.zero)
                end)))
        end
      else
        let val vx = coordsToFp ("AssocAlg.toMatrix", p, d, x) in
          if not rightMul then
            RatMat.fromRows (Vector.tabulate (d, fn k =>
              Vector.tabulate (d, fn j =>
                let
                  fun sumI (i, acc) =
                    if i >= d then acc
                    else
                      let val xi = Vector.sub (vx, i) in
                        if xi = zeroI then sumI (i + 1, acc)
                        else sumI (i + 1, IntInf.+ (acc, IntInf.* (xi, Rational.num (RatMat.sub (Vector.sub (tables, i), k, j)))))
                      end
                in
                  fpToRat (modPos (sumI (0, zeroI), p))
                end)))
          else
            RatMat.fromRows (Vector.tabulate (d, fn k =>
              Vector.tabulate (d, fn i =>
                let
                  val mi = Vector.sub (tables, i)
                  fun sumJ (j, acc) =
                    if j >= d then acc
                    else
                      let val xj = Vector.sub (vx, j) in
                        if xj = zeroI then sumJ (j + 1, acc)
                        else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Rational.num (RatMat.sub (mi, k, j)), xj)))
                      end
                in
                  fpToRat (modPos (sumJ (0, zeroI), p))
                end)))
        end
    end

  fun isInv (al : t, x : elt) : elt option =
    let
      val d = #dim al
      val p = #char al
      val lx = toMatrix (al, x, false)
    in
      if p = zeroI then
        let
          val rhs = RatMat.fromRows (Vector.map (fn c => Vector.fromList [c]) (#one al))
        in
          case RatMat.solveOpt (lx, rhs) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.tabulate (d, fn i => RatMat.sub (sol, i, 0))))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val lxFp = ratMatToFpMat ("AssocAlg.isInv", p, lx)
          val rhsFp = vecToColMat (Vector.map Rational.num (#one al))
        in
          case MatCtx.solveOpt fctx (lxFp, rhsFp) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.map (fn v => fpToRat (modPos (v, p))) (colMatToVec (d, sol))))
        end
    end

  fun pow (al : t, x : elt, n : IntInf.int) : elt =
    let
      val _ = normalizeCoords ("AssocAlg.pow", al, x)
      val oneElt = Elt (#one al)
      fun binPow (base : elt, e : IntInf.int, acc : elt) : elt =
        if e = zeroI then acc
        else
          let
            val (q, r) = IntInf.quotRem (e, twoI)
            val acc' = if r = oneI then mul (al, acc, base) else acc
          in
            if q = zeroI then acc'
            else binPow (sqr (al, base), q, acc')
          end
    in
      if n = zeroI then oneElt
      else if IntInf.> (n, zeroI) then binPow (x, n, oneElt)
      else
        case isInv (al, x) of
          NONE => MathError.raiseError (MathError.DivByZero, "AssocAlg.pow", "element is not invertible")
        | SOME xInv => binPow (xInv, IntInf.~ n, oneElt)
    end

  fun isDivL (al : t, x : elt, y : elt) : elt option =
    let
      val d = #dim al
      val p = #char al
      val lx = toMatrix (al, x, false)
    in
      if p = zeroI then
        let
          val vy = coordsToQ ("AssocAlg.isDivL", d, y)
          val rhs = RatMat.fromRows (Vector.map (fn c => Vector.fromList [c]) vy)
        in
          case RatMat.inverseImage (lx, rhs) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.tabulate (d, fn i => RatMat.sub (sol, i, 0))))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val vy = coordsToFp ("AssocAlg.isDivL", p, d, y)
          val lxFp = ratMatToFpMat ("AssocAlg.isDivL", p, lx)
          val rhsFp = vecToColMat vy
        in
          case MatCtx.inverseImage fctx (lxFp, rhsFp) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.map (fn v => fpToRat (modPos (v, p))) (colMatToVec (d, sol))))
        end
    end

  fun divR (al : t, x : elt, y : elt) : elt option =
    let
      val d = #dim al
      val p = #char al
      val ry = toMatrix (al, y, true)
    in
      if p = zeroI then
        let
          val vx = coordsToQ ("AssocAlg.divR", d, x)
          val rhs = RatMat.fromRows (Vector.map (fn c => Vector.fromList [c]) vx)
        in
          case RatMat.inverseImage (ry, rhs) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.tabulate (d, fn i => RatMat.sub (sol, i, 0))))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val vx = coordsToFp ("AssocAlg.divR", p, d, x)
          val ryFp = ratMatToFpMat ("AssocAlg.divR", p, ry)
          val rhsFp = vecToColMat vx
        in
          case MatCtx.inverseImage fctx (ryFp, rhsFp) of
            NONE => NONE
          | SOME sol => SOME (Elt (Vector.map (fn v => fpToRat (modPos (v, p))) (colMatToVec (d, sol))))
        end
    end

  fun polEval (al : t, poly : RatPoly.t, x : elt) : elt =
    let
      val d = #dim al
      val p = #char al
      val vx = normalizeCoords ("AssocAlg.polEval", al, x)
      val xNorm = Elt vx
      val deg = RatPoly.degree poly
      val zeroElt = Elt (Vector.tabulate (d, fn _ => Rational.zero))
    in
      if deg < 0 then zeroElt
      else
        let
          fun horner (k : int, acc : elt) : elt =
            if k < 0 then acc
            else
              let
                val ck = RatPoly.coeff (poly, k)
                val ckNorm =
                  if p = zeroI then ck
                  else fpToRat (ratToFp ("AssocAlg.polEval", p, ck))
                val term = scaleElt (al, ckNorm, Elt (#one al))
                val nextAcc =
                  if k = deg then term
                  else add (al, mul (al, acc, xNorm), term)
              in
                horner (k - 1, nextAcc)
              end
        in
          horner (deg, zeroElt)
        end
    end

  fun charPoly (al : t, x : elt) : RatPoly.t =
    let
      val p = #char al
      val lx = toMatrix (al, x, false)
    in
      if p = zeroI then RatMat.charPoly lx
      else
        let
          val fctx = mkFpFieldCtx p
          val lxFp = ratMatToFpMat ("AssocAlg.charPoly", p, lx)
          val cp = MatCtx.charPoly fctx lxFp
        in
          RatPoly.fromCoeffs (Vector.map (fn c => fpToRat (modPos (c, p))) cp)
        end
    end

  fun minPolyElt (al : t, x : elt) : RatPoly.t =
    let
      val p = #char al
      val lx = toMatrix (al, x, false)
    in
      if p = zeroI then RatMat.minPoly lx
      else
        let
          val fctx = mkFpFieldCtx p
          val lxFp = ratMatToFpMat ("AssocAlg.minPoly", p, lx)
          val mp = MatCtx.minPoly fctx lxFp
        in
          RatPoly.fromCoeffs (Vector.map (fn c => fpToRat (modPos (c, p))) mp)
        end
    end

  fun norm (al : t, x : elt) : Rational.t =
    let
      val p = #char al
      val lx = toMatrix (al, x, false)
    in
      if p = zeroI then RatMat.det lx
      else
        let
          val fctx = mkFpFieldCtx p
          val lxFp = ratMatToFpMat ("AssocAlg.norm", p, lx)
        in
          fpToRat (modPos (MatCtx.det fctx lxFp, p))
        end
    end

  fun trace (al : t, x : elt) : Rational.t =
    let
      val d = #dim al
      val p = #char al
      val trVec = #traces al
    in
      if p = zeroI then
        let
          val vx = coordsToQ ("AssocAlg.trace", d, x)
          fun loop (i, acc) =
            if i >= d then acc
            else loop (i + 1, Rational.+ (acc, Rational.* (Vector.sub (vx, i), Vector.sub (trVec, i))))
        in
          loop (0, Rational.zero)
        end
      else
        let
          val vx = coordsToFp ("AssocAlg.trace", p, d, x)
          fun loop (i, acc) =
            if i >= d then modPos (acc, p)
            else loop (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (vx, i), Rational.num (Vector.sub (trVec, i)))))
        in
          fpToRat (loop (0, zeroI))
        end
    end

  fun random (rng : Random.gen, al : t, bound : IntInf.int) : elt * Random.gen =
    if IntInf.< (bound, zeroI) then
      MathError.raiseError (MathError.Domain, "AssocAlg.random", "bound must be >= 0")
    else
      let
        val d = #dim al
        val p = #char al
        val span = IntInf.+ (IntInf.* (twoI, bound), oneI)
        val w64Max = IntInf.pow (twoI, 64)
        fun drawBelow (lim : IntInf.int, g : Random.gen) : IntInf.int * Random.gen =
          if IntInf.< (lim, w64Max) then
            let
              val (w, g') = Random.below (Word64.fromLargeInt lim) g
            in
              (Word64.toLargeInt w, g')
            end
          else
            let
              fun bitLen (n, acc) =
                if n = zeroI then acc else bitLen (IntInf.div (n, twoI), acc + 1)
              val bits = bitLen (IntInf.- (lim, oneI), 0)
              val words = (bits + 63) div 64
              val topBits = bits - (words - 1) * 64
              val topMask =
                if topBits >= 64 then Word64.notb 0w0
                else Word64.<< (0w1, Word.fromInt topBits) - 0w1
              fun drawCandidate g0 =
                let
                  fun loop (k, acc, curG) =
                    if k >= words then (acc, curG)
                    else
                      let
                        val (w, nextG) = Random.word64 curG
                        val wMasked = if k = 0 andalso topBits < 64 then Word64.andb (w, topMask) else w
                        val acc' = IntInf.+ (IntInf.* (acc, w64Max), Word64.toLargeInt wMasked)
                      in
                        loop (k + 1, acc', nextG)
                      end
                  val (cand, g1) = loop (0, zeroI, g0)
                in
                  if IntInf.< (cand, lim) then (cand, g1) else drawCandidate g1
                end
            in
              drawCandidate g
            end
        fun drawLoop (i : int, accRev : Rational.t list, g : Random.gen) : Rational.t vector * Random.gen =
          if i >= d then (Vector.fromList (List.rev accRev), g)
          else
            let
              val (u, g') = drawBelow (span, g)
              val signed = IntInf.- (u, bound)
              val coord =
                if p = zeroI then Rational.fromIntInf signed
                else fpToRat (modPos (signed, p))
            in
              drawLoop (i + 1, coord :: accRev, g')
            end
        val (vec, rng') = drawLoop (0, [], rng)
      in
        (Elt vec, rng')
      end

  (* ---- Structural predicates ---- *)

  fun isAssociative (mulTables : RatMat.t vector, primeOpt : IntInf.int option) : bool =
    let
      val d = Vector.length mulTables
    in
      if d <= 0 then false
      else
        let
          val () = MathBudget.checkMatrixDim (MathBudget.default, "AssocAlg.isAssociative", d, d)
          val p = validatePrimeOpt ("AssocAlg.isAssociative", primeOpt)
          val badDims =
            Vector.exists (fn m => RatMat.rows m <> d orelse RatMat.cols m <> d) mulTables
        in
          if badDims then false
          else if p = zeroI then
            let
              val tables = Vector.map ratMatToQMat mulTables
              fun checkIJ (i, j) =
                if i >= d then true
                else if j >= d then checkIJ (i + 1, 0)
                else
                  let
                    val mi = Vector.sub (tables, i)
                    val mj = Vector.sub (tables, j)
                    fun checkKC (k, c) =
                      if k >= d then true
                      else if c >= d then checkKC (k + 1, 0)
                      else
                        let
                          val miRowK = Vector.sub (mi, k)
                          fun sumLhs (l, acc) =
                            if l >= d then acc
                            else
                              let val a = Vector.sub (miRowK, l) in
                                if Rational.isZero a then sumLhs (l + 1, acc)
                                else
                                  let val b = Vector.sub (Vector.sub (mj, l), c) in
                                    if Rational.isZero b then sumLhs (l + 1, acc)
                                    else sumLhs (l + 1, Rational.+ (acc, Rational.* (a, b)))
                                  end
                              end
                          fun sumRhs (l, acc) =
                            if l >= d then acc
                            else
                              let val coef = Vector.sub (Vector.sub (mi, l), j) in
                                if Rational.isZero coef then sumRhs (l + 1, acc)
                                else
                                  let val v = Vector.sub (Vector.sub (Vector.sub (tables, l), k), c) in
                                    if Rational.isZero v then sumRhs (l + 1, acc)
                                    else sumRhs (l + 1, Rational.+ (acc, Rational.* (coef, v)))
                                  end
                              end
                        in
                          if sumLhs (0, Rational.zero) = sumRhs (0, Rational.zero) then
                            checkKC (k, c + 1)
                          else false
                        end
                  in
                    if checkKC (0, 0) then checkIJ (i, j + 1) else false
                  end
            in
              checkIJ (0, 0)
            end
          else
            let
              val tables = Vector.map (fn m => ratMatToFpMat ("AssocAlg.isAssociative", p, m)) mulTables
              fun checkIJ (i, j) =
                if i >= d then true
                else if j >= d then checkIJ (i + 1, 0)
                else
                  let
                    val mi = Vector.sub (tables, i)
                    val mj = Vector.sub (tables, j)
                    fun checkKC (k, c) =
                      if k >= d then true
                      else if c >= d then checkKC (k + 1, 0)
                      else
                        let
                          val miRowK = Vector.sub (mi, k)
                          fun sumLhs (l, acc) =
                            if l >= d then acc
                            else
                              let val a = Vector.sub (miRowK, l) in
                                if a = zeroI then sumLhs (l + 1, acc)
                                else
                                  let val b = Vector.sub (Vector.sub (mj, l), c) in
                                    if b = zeroI then sumLhs (l + 1, acc)
                                    else sumLhs (l + 1, IntInf.+ (acc, IntInf.* (a, b)))
                                  end
                              end
                          fun sumRhs (l, acc) =
                            if l >= d then acc
                            else
                              let val coef = Vector.sub (Vector.sub (mi, l), j) in
                                if coef = zeroI then sumRhs (l + 1, acc)
                                else
                                  let val v = Vector.sub (Vector.sub (Vector.sub (tables, l), k), c) in
                                    if v = zeroI then sumRhs (l + 1, acc)
                                    else sumRhs (l + 1, IntInf.+ (acc, IntInf.* (coef, v)))
                                  end
                              end
                          val diff = IntInf.- (sumLhs (0, zeroI), sumRhs (0, zeroI))
                        in
                          if IntInf.rem (diff, p) = zeroI then checkKC (k, c + 1) else false
                        end
                  in
                    if checkKC (0, 0) then checkIJ (i, j + 1) else false
                  end
            in
              checkIJ (0, 0)
            end
        end
    end

  fun isCommutative (al : t) : bool =
    let
      val d = #dim al
      val p = #char al
      val tables = #mulTable al
      fun checkIJ (i, j) =
        if i >= d then true
        else if j >= d then checkIJ (i + 1, i + 2)
        else
          let
            val mi = Vector.sub (tables, i)
            val mj = Vector.sub (tables, j)
            fun checkK k =
              if k >= d then true
              else
                let
                  val a = RatMat.sub (mi, k, j)
                  val b = RatMat.sub (mj, k, i)
                  val eq =
                    if p = zeroI then a = b
                    else modPos (Rational.num a - Rational.num b, p) = zeroI
                in
                  if eq then checkK (k + 1) else false
                end
          in
            if checkK 0 then checkIJ (i, j + 1) else false
          end
    in
      checkIJ (0, 1)
    end

  (* ---- Jacobson radical (Dickson trace form & Ronyai characteristic-p criterion) ---- *)

  fun radical (al : t) : RatMat.t =
    let
      val d = #dim al
      val p = #char al
      val tables = #mulTable al
      val trVec = #traces al
    in
      if p = zeroI then
        let
          val fctx = RingCtx.ratFieldCtx
          val tMat = Vector.tabulate (d, fn i =>
            let val mi = Vector.sub (tables, i) in
              Vector.tabulate (d, fn j =>
                let
                  fun sumK (k, acc) =
                    if k >= d then acc
                    else sumK (k + 1, Rational.+ (acc, Rational.* (RatMat.sub (mi, k, j), Vector.sub (trVec, k))))
                in
                  sumK (0, Rational.zero)
                end)
            end)
          val (kMat, kCols) = kerSafe fctx (d, d, tMat)
        in
          qMatToRatMat (d, kCols, kMat)
        end
      else if IntInf.> (p, IntInf.fromInt d) then
        let
          val fctx = mkFpFieldCtx p
          val tMat = Vector.tabulate (d, fn i =>
            let val mi = Vector.sub (tables, i) in
              Vector.tabulate (d, fn j =>
                let
                  fun sumK (k, acc) =
                    if k >= d then modPos (acc, p)
                    else sumK (k + 1, IntInf.+ (acc, IntInf.* (Rational.num (RatMat.sub (mi, k, j)), Rational.num (Vector.sub (trVec, k)))))
                in
                  sumK (0, zeroI)
                end)
            end)
          val (kMat, kCols) = kerSafe fctx (d, d, tMat)
        in
          fpMatToRatMat (p, d, kCols, kMat)
        end
      else
        (* Ronyai's exact characteristic-p radical: ker_{x}(Phi_k(e_j * x) = 0 for all j) *)
        let
          val fctx = mkFpFieldCtx p
          val rCtx = #ring fctx
          val fpTables = Vector.map (fn m => ratMatToFpMat ("AssocAlg.radical", p, m)) tables
          (* Commutator subspace [A, A], incrementally reduced in batches <= 128 *)
          fun flushComms (curMat, curCols, []) = (curMat, curCols)
            | flushComms (curMat, curCols, batch) =
                if curCols >= d then (curMat, curCols)
                else
                  let
                    val curVecs = if curCols = 0 then Vector.fromList [] else matCols (d, curMat)
                    val combined = colsToMat (d, Vector.concat [curVecs, Vector.fromList batch])
                  in
                    imageSafe fctx (d, curCols + List.length batch, combined)
                  end
          fun collectComms (i, j, curMat, curCols, batch, batchLen) =
            if i >= d orelse curCols >= d then flushComms (curMat, curCols, batch)
            else if j >= d then collectComms (i + 1, i + 2, curMat, curCols, batch, batchLen)
            else
              let
                val mi = Vector.sub (fpTables, i)
                val mj = Vector.sub (fpTables, j)
                val v = Vector.tabulate (d, fn k =>
                  modPos (IntInf.- (Vector.sub (Vector.sub (mi, k), j), Vector.sub (Vector.sub (mj, k), i)), p))
              in
                if vecIsZeroCtx fctx v then
                  collectComms (i, j + 1, curMat, curCols, batch, batchLen)
                else if batchLen + 1 >= 128 then
                  let val (nextMat, nextCols) = flushComms (curMat, curCols, v :: batch) in
                    collectComms (i, j + 1, nextMat, nextCols, [], 0)
                  end
                else
                  collectComms (i, j + 1, curMat, curCols, v :: batch, batchLen + 1)
              end
          val (cMat, cCols) = collectComms (0, 1, zeroMatCtx fctx (d, 0), 0, [], 0)
          val m = d - cCols
        in
          if m = 0 then
            (* Degenerate safety fallback if A = [A, A] *)
            fpMatToRatMat (p, d, 0, zeroMatCtx fctx (d, 0))
          else
            let
              (* Complement basis S of [A, A] and projection P : A -> A/[A, A] *)
              val fullBasis =
                if cCols = 0 then idMatCtx fctx d
                else MatCtx.supplement fctx cMat
              val fullCols = matCols (d, fullBasis)
              val sCols = Vector.tabulate (m, fn j => Vector.sub (fullCols, cCols + j))
              val invFull =
                case MatCtx.invOpt fctx fullBasis of
                  SOME inv => inv
                | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.radical", "internal supplement failure")
              val pMat = Vector.tabulate (m, fn i => Vector.sub (invFull, cCols + i))
              (* Frobenius map F : A/[A, A] -> A/[A, A], v |-> v^p mod [A, A] *)
              val fCols = Vector.tabulate (m, fn j =>
                let
                  val sj = Elt (Vector.map fpToRat (Vector.sub (sCols, j)))
                  val sjp = pow (al, sj, p)
                  val sjpVec = coordsToFp ("AssocAlg.radical", p, d, sjp)
                in
                  matVecMulCtx fctx (pMat, sjpVec)
                end)
              val fMat = colsToMat (m, fCols)
              fun smallestK (pk, k) =
                if IntInf.>= (pk, IntInf.fromInt d) then k
                else smallestK (IntInf.* (pk, p), k + 1)
              val kExp = smallestK (p, 1)
              val fkMat = matPowCtx fctx (m, fMat, kExp)
              val phiMat = MatCtx.mul rCtx (fkMat, pMat)
              (* Incremental kernel intersection: B = cap_{j=0}^{d-1} ker(phiMat * M_j) *)
              fun intersectAll (j, bMat, bCols) =
                if j >= d orelse bCols = 0 then (bMat, bCols)
                else
                  let
                    val mj = Vector.sub (fpTables, j)
                    val sys = MatCtx.mul rCtx (MatCtx.mul rCtx (phiMat, mj), bMat)
                    val (kerB, kerCols) = kerSafe fctx (m, bCols, sys)
                  in
                    if kerCols = 0 then (zeroMatCtx fctx (d, 0), 0)
                    else intersectAll (j + 1, MatCtx.mul rCtx (bMat, kerB), kerCols)
                  end
              val (radMat, radCols) = intersectAll (0, idMatCtx fctx d, d)
            in
              fpMatToRatMat (p, d, radCols, radMat)
            end
        end
    end

  fun isSemisimple (al : t) : bool =
    RatMat.cols (radical al) = 0

  (* ---- Subalgebras, centers, quotients, central projections ---- *)

  fun subAlg (al : t, basisMat : RatMat.t) : t * RatMat.t =
    let
      val d = #dim al
      val p = #char al
      val mRows = RatMat.rows basisMat
      val mCols = RatMat.cols basisMat
      val () =
        if mRows <> d then
          MathError.raiseError (MathError.DimensionMismatch, "AssocAlg.subAlg",
            "basis matrix row count mismatch")
        else ()
    in
      if p = zeroI then
        let
          val fctx = RingCtx.ratFieldCtx
          val oneQ = #one al
          val initCols =
            List.tabulate (mCols, fn j => Vector.tabulate (d, fn i => RatMat.sub (basisMat, i, j)))
          val (b0, c0) = spanWithFirst fctx (d, oneQ, initCols)
          fun closeSpan (curMat, curCols, checkedPairs) =
            let
              val colsVec = matCols (d, curMat)
              fun genProds (i, j, newAcc) =
                if i >= curCols then List.rev newAcc
                else if j >= curCols then genProds (i + 1, 0, newAcc)
                else if i < checkedPairs andalso j < checkedPairs then
                  genProds (i, j + 1, newAcc)
                else
                  let
                    val Elt prod = mul (al, Elt (Vector.sub (colsVec, i)), Elt (Vector.sub (colsVec, j)))
                  in
                    genProds (i, j + 1, prod :: newAcc)
                  end
              val candidates = genProds (0, 0, [])
              val (nextMat, nextCols) =
                if List.null candidates then (curMat, curCols)
                else
                  let
                    val allCols = Vector.concat [colsVec, Vector.fromList candidates]
                  in
                    imageSafe fctx (d, Vector.length allCols, colsToMat (d, allCols))
                  end
            in
              if nextCols = curCols then (nextMat, nextCols)
              else closeSpan (nextMat, nextCols, curCols)
            end
          val (subB, subDim) = closeSpan (b0, c0, 0)
          val subBCols = matCols (d, subB)
          val subTables = Vector.tabulate (subDim, fn i =>
            let
              val bi = Elt (Vector.sub (subBCols, i))
              val prodCols = Vector.tabulate (subDim, fn j =>
                let val Elt prod = mul (al, bi, Elt (Vector.sub (subBCols, j))) in
                  prod
                end)
              val rhsMat = colsToMat (d, prodCols)
            in
              case MatCtx.inverseImage fctx (subB, rhsMat) of
                SOME sol => qMatToRatMat (subDim, subDim, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.subAlg", "subalgebra closure failure")
            end)
        in
          (tableInit (subTables, NONE), qMatToRatMat (d, subDim, subB))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val oneFp = Vector.map Rational.num (#one al)
          val fpMat = ratMatToFpMat ("AssocAlg.subAlg", p, basisMat)
          val initCols =
            List.tabulate (mCols, fn j => Vector.tabulate (d, fn i => Vector.sub (Vector.sub (fpMat, i), j)))
          val (b0, c0) = spanWithFirst fctx (d, oneFp, initCols)
          fun closeSpan (curMat, curCols, checkedPairs) =
            let
              val colsVec = matCols (d, curMat)
              fun genProds (i, j, newAcc) =
                if i >= curCols then List.rev newAcc
                else if j >= curCols then genProds (i + 1, 0, newAcc)
                else if i < checkedPairs andalso j < checkedPairs then
                  genProds (i, j + 1, newAcc)
                else
                  let
                    val Elt prodR = mul (al,
                      Elt (Vector.map fpToRat (Vector.sub (colsVec, i))),
                      Elt (Vector.map fpToRat (Vector.sub (colsVec, j))))
                    val prodFp = Vector.map Rational.num prodR
                  in
                    genProds (i, j + 1, prodFp :: newAcc)
                  end
              val candidates = genProds (0, 0, [])
              val (nextMat, nextCols) =
                if List.null candidates then (curMat, curCols)
                else
                  let
                    val allCols = Vector.concat [colsVec, Vector.fromList candidates]
                  in
                    imageSafe fctx (d, Vector.length allCols, colsToMat (d, allCols))
                  end
            in
              if nextCols = curCols then (nextMat, nextCols)
              else closeSpan (nextMat, nextCols, curCols)
            end
          val (subB, subDim) = closeSpan (b0, c0, 0)
          val subBCols = matCols (d, subB)
          val subTables = Vector.tabulate (subDim, fn i =>
            let
              val bi = Elt (Vector.map fpToRat (Vector.sub (subBCols, i)))
              val prodCols = Vector.tabulate (subDim, fn j =>
                let
                  val bj = Elt (Vector.map fpToRat (Vector.sub (subBCols, j)))
                  val Elt prodR = mul (al, bi, bj)
                in
                  Vector.map Rational.num prodR
                end)
              val rhsMat = colsToMat (d, prodCols)
            in
              case MatCtx.inverseImage fctx (subB, rhsMat) of
                SOME sol => fpMatToRatMat (p, subDim, subDim, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.subAlg", "subalgebra closure failure")
            end)
        in
          (tableInit (subTables, SOME p), fpMatToRatMat (p, d, subDim, subB))
        end
    end

  fun center (al : t) : t * RatMat.t =
    let
      val d = #dim al
      val p = #char al
    in
      if p = zeroI then
        let
          val fctx = RingCtx.ratFieldCtx
          val rCtx = #ring fctx
          val lMats = Vector.map ratMatToQMat (#mulTable al)
          val rMats = Vector.tabulate (d, fn i =>
            let val ei = Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)) in
              ratMatToQMat (toMatrix (al, ei, true))
            end)
          fun intersectI (i, curB, curCols) =
            if i >= d orelse curCols <= 1 then (curB, curCols)
            else
              let
                val diff = subMatCtx fctx (Vector.sub (lMats, i), Vector.sub (rMats, i))
                val sys = MatCtx.mul rCtx (diff, curB)
                val (kMat, kCols) = kerSafe fctx (d, curCols, sys)
              in
                intersectI (i + 1, MatCtx.mul rCtx (curB, kMat), kCols)
              end
          val (rawB, rawCols) = intersectI (0, idMatCtx fctx d, d)
          val (zB, zCols) = basisWithFirst fctx (d, #one al, rawB, rawCols)
          val zBCols = matCols (d, zB)
          val zTables = Vector.tabulate (zCols, fn i =>
            let
              val zi = Elt (Vector.sub (zBCols, i))
              val prodCols = Vector.tabulate (zCols, fn j =>
                let val Elt prod = mul (al, zi, Elt (Vector.sub (zBCols, j))) in
                  prod
                end)
              val rhsMat = colsToMat (d, prodCols)
            in
              case MatCtx.inverseImage fctx (zB, rhsMat) of
                SOME sol => qMatToRatMat (zCols, zCols, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.center", "internal center failure")
            end)
        in
          (tableInit (zTables, NONE), qMatToRatMat (d, zCols, zB))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val rCtx = #ring fctx
          val lMats = Vector.map (fn m => ratMatToFpMat ("AssocAlg.center", p, m)) (#mulTable al)
          val rMats = Vector.tabulate (d, fn i =>
            let val ei = Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)) in
              ratMatToFpMat ("AssocAlg.center", p, toMatrix (al, ei, true))
            end)
          fun intersectI (i, curB, curCols) =
            if i >= d orelse curCols <= 1 then (curB, curCols)
            else
              let
                val diff = subMatCtx fctx (Vector.sub (lMats, i), Vector.sub (rMats, i))
                val sys = MatCtx.mul rCtx (diff, curB)
                val (kMat, kCols) = kerSafe fctx (d, curCols, sys)
              in
                intersectI (i + 1, MatCtx.mul rCtx (curB, kMat), kCols)
              end
          val (rawB, rawCols) = intersectI (0, idMatCtx fctx d, d)
          val oneFp = Vector.map Rational.num (#one al)
          val (zB, zCols) = basisWithFirst fctx (d, oneFp, rawB, rawCols)
          val zBCols = matCols (d, zB)
          val zTables = Vector.tabulate (zCols, fn i =>
            let
              val zi = Elt (Vector.map fpToRat (Vector.sub (zBCols, i)))
              val prodCols = Vector.tabulate (zCols, fn j =>
                let
                  val zj = Elt (Vector.map fpToRat (Vector.sub (zBCols, j)))
                  val Elt prodR = mul (al, zi, zj)
                in
                  Vector.map Rational.num prodR
                end)
              val rhsMat = colsToMat (d, prodCols)
            in
              case MatCtx.inverseImage fctx (zB, rhsMat) of
                SOME sol => fpMatToRatMat (p, zCols, zCols, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.center", "internal center failure")
            end)
        in
          (tableInit (zTables, SOME p), fpMatToRatMat (p, d, zCols, zB))
        end
    end

  fun quotient (al : t, idealBasis : RatMat.t) : t * RatMat.t =
    let
      val d = #dim al
      val p = #char al
      val () =
        if RatMat.rows idealBasis <> d then
          MathError.raiseError (MathError.DimensionMismatch, "AssocAlg.quotient",
            "ideal basis row count mismatch")
        else ()
      val basisElts = Vector.tabulate (d, fn i =>
        Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)))
      fun quotientCtx (fctx : 'a RingCtx.field_ctx,
                       oneVec : 'a vector,
                       initIdeal : 'a MatCtx.mat,
                       initCols : int,
                       vecToElt : 'a vector -> elt,
                       eltToVec : elt -> 'a vector,
                       matToRat : int * int * 'a MatCtx.mat -> RatMat.t,
                       primeOpt : IntInf.int option) : t * RatMat.t =
        let
          val (i0, c0) = imageSafe fctx (d, initCols, initIdeal)
          fun closeIdeal (curMat, curCols, checkedCols) =
            if curCols = 0 then (curMat, 0)
            else if curCols >= d then (curMat, curCols)
            else
              let
                val colsVec = matCols (d, curMat)
                fun genNew (j, i, acc) =
                  if j >= curCols then List.rev acc
                  else if i >= d then genNew (j + 1, 0, acc)
                  else
                    let
                      val bj = vecToElt (Vector.sub (colsVec, j))
                      val ei = Vector.sub (basisElts, i)
                      val p1 = eltToVec (mul (al, ei, bj))
                      val p2 = eltToVec (mul (al, bj, ei))
                    in
                      genNew (j, i + 1, p2 :: p1 :: acc)
                    end
                val cands = genNew (checkedCols, 0, [])
                val (nextMat, nextCols) =
                  if List.null cands then (curMat, curCols)
                  else
                    let
                      val allCols = Vector.concat [colsVec, Vector.fromList cands]
                    in
                      imageSafe fctx (d, Vector.length allCols, colsToMat (d, allCols))
                    end
              in
                if nextCols = curCols then (nextMat, nextCols)
                else closeIdeal (nextMat, nextCols, curCols)
              end
          val (idealMat, idealDim) = closeIdeal (i0, c0, 0)
        in
          if idealDim >= d then
            MathError.raiseError (MathError.Domain, "AssocAlg.quotient",
              "quotient by whole algebra has dimension zero")
          else if idealDim = 0 then
            let
              val liftMat =
                let
                  val stdCols = matCols (d, idMatCtx fctx d)
                in
                  #1 (spanWithFirst fctx (d, oneVec, Vector.foldr op:: [] stdCols))
                end
              val invLift =
                case MatCtx.invOpt fctx liftMat of
                  SOME inv => inv
                | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.quotient", "internal invertibility failure")
              val liftCols = matCols (d, liftMat)
              val quoTables = Vector.tabulate (d, fn i =>
                let
                  val vi = vecToElt (Vector.sub (liftCols, i))
                  val prodCols = Vector.tabulate (d, fn j =>
                    matVecMulCtx fctx (invLift, eltToVec (mul (al, vi, vecToElt (Vector.sub (liftCols, j))))))
                in
                  matToRat (d, d, colsToMat (d, prodCols))
                end)
            in
              (tableInit (quoTables, primeOpt), matToRat (d, d, invLift))
            end
          else
            let
              val qDim = d - idealDim
              (* Supplement [idealMat | oneVec] so oneVec is first in complement *)
              val withOne = colsToMat (d, Vector.concat [matCols (d, idealMat), Vector.fromList [oneVec]])
              val rkWithOne = MatCtx.rank fctx withOne
              val () =
                if rkWithOne = idealDim then
                  MathError.raiseError (MathError.Domain, "AssocAlg.quotient",
                    "ideal contains identity element")
                else ()
              val fullMat = MatCtx.supplement fctx withOne
              val fullCols = matCols (d, fullMat)
              (* Reorder as [oneVec, comp_1, ..., comp_{q-1}, ideal_0, ..., ideal_{m-1}] *)
              val compCols = Vector.tabulate (qDim, fn j => Vector.sub (fullCols, idealDim + j))
              val idealCols = Vector.tabulate (idealDim, fn j => Vector.sub (fullCols, j))
              val reordered = colsToMat (d, Vector.concat [compCols, idealCols])
              val invReordered =
                case MatCtx.invOpt fctx reordered of
                  SOME inv => inv
                | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.quotient", "internal basis inversion failure")
              val projMat = Vector.tabulate (qDim, fn i => Vector.sub (invReordered, i))
              val quoTables = Vector.tabulate (qDim, fn i =>
                let
                  val vi = vecToElt (Vector.sub (compCols, i))
                  val prodCols = Vector.tabulate (qDim, fn j =>
                    matVecMulCtx fctx (projMat, eltToVec (mul (al, vi, vecToElt (Vector.sub (compCols, j))))))
                in
                  matToRat (qDim, qDim, colsToMat (qDim, prodCols))
                end)
            in
              (tableInit (quoTables, primeOpt), matToRat (qDim, d, projMat))
            end
        end
    in
      if p = zeroI then
        quotientCtx (RingCtx.ratFieldCtx, #one al, ratMatToQMat idealBasis, RatMat.cols idealBasis,
          Elt, fn Elt v => v, qMatToRatMat, NONE)
      else
        let val fctx = mkFpFieldCtx p in
          quotientCtx (fctx, Vector.map Rational.num (#one al),
            ratMatToFpMat ("AssocAlg.quotient", p, idealBasis), RatMat.cols idealBasis,
            fn v => Elt (Vector.map fpToRat v),
            fn Elt v => Vector.map (fn r => ratToFp ("AssocAlg.quotient", p, r)) v,
            fn (r, c, m) => fpMatToRatMat (p, r, c, m),
            SOME p)
        end
    end

  fun centralProjWithLifts (al : t, idempotents : elt list) : (t * RatMat.t * RatMat.t) list =
    let
      val d = #dim al
      val p = #char al
      val zeroElt = Elt (Vector.tabulate (d, fn _ => Rational.zero))
      fun isZeroElt (Elt v) =
        let
          fun go i =
            if i >= d then true
            else if p = zeroI then
              if Rational.isZero (Vector.sub (v, i)) then go (i + 1) else false
            else if ratToFp ("AssocAlg.centralProj", p, Vector.sub (v, i)) = zeroI then go (i + 1)
            else false
        in
          go 0
        end
      val normIdems = List.map (fn z => Elt (normalizeCoords ("AssocAlg.centralProj", al, z))) idempotents
      val basisElts = Vector.tabulate (d, fn i =>
        Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)))
      (* Validate central, idempotent, pairwise orthogonal *)
      val () =
        List.app (fn z =>
          let
            val () =
              if not (isZeroElt (sub (al, sqr (al, z), z))) then
                MathError.raiseError (MathError.Domain, "AssocAlg.centralProj", "element is not idempotent")
              else ()
            val () =
              Vector.app (fn ei =>
                if not (isZeroElt (sub (al, mul (al, z, ei), mul (al, ei, z)))) then
                  MathError.raiseError (MathError.Domain, "AssocAlg.centralProj", "idempotent is not central")
                else ()) basisElts
          in
            ()
          end) normIdems
      fun checkOrtho [] = ()
        | checkOrtho (z :: zs) =
            (List.app (fn w =>
               if not (isZeroElt (mul (al, z, w))) then
                 MathError.raiseError (MathError.Domain, "AssocAlg.centralProj", "idempotents are not orthogonal")
               else ()) zs;
             checkOrtho zs)
      val () = checkOrtho normIdems
      fun buildOne (z : elt) : (t * RatMat.t * RatMat.t) option =
        if isZeroElt z then NONE
        else if p = zeroI then
          let
            val fctx = RingCtx.ratFieldCtx
            val lz = ratMatToQMat (toMatrix (al, z, false))
            val (imRaw, imCols) = imageSafe fctx (d, d, lz)
            val Elt zVec = z
            val (vMat, vDim) = basisWithFirst fctx (d, zVec, imRaw, imCols)
            val pMat =
              case MatCtx.inverseImage fctx (vMat, lz) of
                SOME m => m
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.centralProj", "projection solve failed")
            val vCols = matCols (d, vMat)
            val tables = Vector.tabulate (vDim, fn i =>
              let
                val vi = Elt (Vector.sub (vCols, i))
                val prodCols = Vector.tabulate (vDim, fn j =>
                  let val Elt prod = mul (al, vi, Elt (Vector.sub (vCols, j))) in
                    matVecMulCtx fctx (pMat, prod)
                  end)
              in
                qMatToRatMat (vDim, vDim, colsToMat (vDim, prodCols))
              end)
          in
            SOME (tableInit (tables, NONE), qMatToRatMat (vDim, d, pMat), qMatToRatMat (d, vDim, vMat))
          end
        else
          let
            val fctx = mkFpFieldCtx p
            val lz = ratMatToFpMat ("AssocAlg.centralProj", p, toMatrix (al, z, false))
            val (imRaw, imCols) = imageSafe fctx (d, d, lz)
            val Elt zVecR = z
            val zVec = Vector.map Rational.num zVecR
            val (vMat, vDim) = basisWithFirst fctx (d, zVec, imRaw, imCols)
            val pMat =
              case MatCtx.inverseImage fctx (vMat, lz) of
                SOME m => m
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.centralProj", "projection solve failed")
            val vCols = matCols (d, vMat)
            val tables = Vector.tabulate (vDim, fn i =>
              let
                val vi = Elt (Vector.map fpToRat (Vector.sub (vCols, i)))
                val prodCols = Vector.tabulate (vDim, fn j =>
                  let
                    val vj = Elt (Vector.map fpToRat (Vector.sub (vCols, j)))
                    val Elt prodR = mul (al, vi, vj)
                    val prodFp = Vector.map Rational.num prodR
                  in
                    matVecMulCtx fctx (pMat, prodFp)
                  end)
              in
                fpMatToRatMat (p, vDim, vDim, colsToMat (vDim, prodCols))
              end)
          in
            SOME (tableInit (tables, SOME p), fpMatToRatMat (p, vDim, d, pMat), fpMatToRatMat (p, d, vDim, vMat))
          end
      val _ = zeroElt
    in
      List.mapPartial buildOne normIdems
    end

  fun centralProj (al : t, idempotents : elt list) : (t * RatMat.t) list =
    List.map (fn (f, proj, _) => (f, proj)) (centralProjWithLifts (al, idempotents))

  (* ---- Prime subalgebra ---- *)

  fun splitEtaleIdempotents (zAlg : t) : elt list =
    let
      val p = #char zAlg
      fun splitLoop ([], acc) = List.rev acc
        | splitLoop ((curAlg, liftToZ) :: rest, acc) =
            let
              val k = #dim curAlg
            in
              if k = 1 then
                let
                  val e =
                    if p = zeroI then
                      Elt (matVecMulCtx RingCtx.ratFieldCtx (ratMatToQMat liftToZ, #one curAlg))
                    else
                      let val fctx = mkFpFieldCtx p in
                        Elt (Vector.map fpToRat (matVecMulCtx fctx
                          (ratMatToFpMat ("AssocAlg.simpleDec", p, liftToZ),
                           Vector.map Rational.num (#one curAlg))))
                      end
                in
                  splitLoop (rest, e :: acc)
                end
              else if p <> zeroI then
                let
                  val fctx = mkFpFieldCtx p
                  (* Compute Frobenius fixed subspace {x in curAlg : x^p = x} *)
                  val frobMinusIdCols = Vector.tabulate (k, fn j =>
                    let
                      val ej = Elt (Vector.tabulate (k, fn i => if i = j then Rational.one else Rational.zero))
                      val Elt diffR = sub (curAlg, pow (curAlg, ej, p), ej)
                    in
                      Vector.map Rational.num diffR
                    end)
                  val frobMinusId = colsToMat (k, frobMinusIdCols)
                  val (pMat, pCols) = kerSafe fctx (k, k, frobMinusId)
                in
                  if pCols <= 1 then
                    let
                      val liftOne = matVecMulCtx fctx
                        (ratMatToFpMat ("AssocAlg.simpleDec", p, liftToZ),
                         Vector.map Rational.num (#one curAlg))
                    in
                      splitLoop (rest, Elt (Vector.map fpToRat liftOne) :: acc)
                    end
                  else
                    let
                      (* Find a vector v in pMat linearly independent of one_{curAlg} *)
                      val oneCur = Vector.map Rational.num (#one curAlg)
                      val pColVecs = matCols (k, pMat)
                      fun findNonScalar idx =
                        if idx >= pCols then
                          MathError.raiseError (MathError.Singular, "AssocAlg.simpleDec", "no non-scalar element in prime subalgebra")
                        else
                          let val cand = Vector.sub (pColVecs, idx) in
                            case MatCtx.inverseImage fctx (vecToColMat oneCur, vecToColMat cand) of
                              NONE => Elt (Vector.map fpToRat cand)
                            | SOME _ => findNonScalar (idx + 1)
                          end
                      val v = findNonScalar 0
                      val mv = minPolyElt (curAlg, v)
                      val intMv = IntPoly.fromCoeffs (Vector.map Rational.num (RatPoly.toCoeffs mv))
                      val roots = PolyCtx.rootsModPrime (p, intMv)
                      val rCtx = #ring fctx
                      val fpMv = Vector.map Rational.num (RatPoly.toCoeffs mv)
                      val idems = List.map (fn r =>
                        let
                          val factorR = Vector.fromList [modPos (IntInf.~ r, p), oneI]
                          val (qPoly, _) = PolyCtx.divRem fctx (fpMv, factorR)
                          val {g = _, u = _, v = invQ} = PolyCtx.gcdExt fctx (factorR, qPoly)
                          val idemPolyFp = PolyCtx.mul rCtx (invQ, qPoly)
                          val (_, idemRemFp) = PolyCtx.divRem fctx (idemPolyFp, fpMv)
                          val idemRatPoly = RatPoly.fromCoeffs (Vector.map fpToRat idemRemFp)
                        in
                          polEval (curAlg, idemRatPoly, v)
                        end) roots
                      val children = centralProjWithLifts (curAlg, idems)
                      val nextWork = List.map (fn (subA, _, subLift) =>
                        let
                          val m1 = ratMatToFpMat ("AssocAlg.simpleDec", p, liftToZ)
                          val m2 = ratMatToFpMat ("AssocAlg.simpleDec", p, subLift)
                        in
                          (subA, fpMatToRatMat (p, RatMat.rows liftToZ, RatMat.cols subLift, MatCtx.mul rCtx (m1, m2)))
                        end) children
                    in
                      splitLoop (nextWork @ rest, acc)
                    end
                end
              else
                (* Characteristic 0: deterministic primitive-element / minimal-polynomial splitter *)
                let
                  val fctx = RingCtx.ratFieldCtx
                  val oneCur = #one curAlg
                  fun firstNonScalar idx =
                    if idx >= k then
                      MathError.raiseError (MathError.Singular, "AssocAlg.simpleDec", "unexpected trivial center")
                    else
                      let val ei = Vector.tabulate (k, fn i => if i = idx then Rational.one else Rational.zero) in
                        case MatCtx.inverseImage fctx (vecToColMat oneCur, vecToColMat ei) of
                          NONE => Elt ei
                        | SOME _ => firstNonScalar (idx + 1)
                      end
                  fun splitByPoly (x : elt) =
                    let
                      val mx = minPolyElt (curAlg, x)
                      val (_, factors) = PolyFactor.factorRatPoly mx
                    in
                      case factors of
                        [] => MathError.raiseError (MathError.Singular, "AssocAlg.simpleDec", "zero minimal polynomial")
                      | [(f1, _)] =>
                          let val deg = RatPoly.degree f1 in
                            if deg = k then
                              (* curAlg = Q[x] is a field *)
                              let
                                val liftOne = matVecMulCtx fctx (ratMatToQMat liftToZ, #one curAlg)
                              in
                                splitLoop (rest, Elt liftOne :: acc)
                              end
                            else
                              (* Find a basis element outside Q[x] and refine x <- x + c * e_j *)
                              let
                                fun powCols (cur, j, colsRev) =
                                  if j >= deg then colsToMat (k, Vector.fromList (List.rev colsRev))
                                  else
                                    let val Elt cVec = cur in
                                      powCols (mul (curAlg, cur, x), j + 1, cVec :: colsRev)
                                    end
                                val spanMat = powCols (Elt oneCur, 0, [])
                                fun findOutside j =
                                  if j >= k then
                                    MathError.raiseError (MathError.Singular, "AssocAlg.simpleDec", "cannot extend subalgebra")
                                  else
                                    let val ej = Vector.tabulate (k, fn i => if i = j then Rational.one else Rational.zero) in
                                      case MatCtx.inverseImage fctx (spanMat, vecToColMat ej) of
                                        SOME _ => findOutside (j + 1)
                                      | NONE => Elt ej
                                    end
                                val ej = findOutside 0
                                fun tryC (c : int) =
                                  let
                                    val xc = add (curAlg, x, scaleElt (curAlg, Rational.fromInt c, ej))
                                    val mxc = minPolyElt (curAlg, xc)
                                    val (_, fcs) = PolyFactor.factorRatPoly mxc
                                  in
                                    if List.length fcs > 1 orelse RatPoly.degree mxc > deg then xc
                                    else tryC (c + 1)
                                  end
                              in
                                splitByPoly (tryC 1)
                              end
                          end
                      | _ =>
                          let
                            val idems = List.map (fn (fi, mult) =>
                              let
                                val fPow = RatPoly.pow (fi, mult)
                                val (qPoly, _) = RatPoly.divRem (mx, fPow)
                                val {v = invQ, ...} = RatPoly.gcdExt (fPow, qPoly)
                                val (_, idemPoly) = RatPoly.divRem (RatPoly.mul (invQ, qPoly), mx)
                              in
                                polEval (curAlg, idemPoly, x)
                              end) factors
                            val children = centralProjWithLifts (curAlg, idems)
                            val nextWork = List.map (fn (subA, _, subLift) =>
                              (subA, RatMat.mul (liftToZ, subLift))) children
                          in
                            splitLoop (nextWork @ rest, acc)
                          end
                    end
                in
                  splitByPoly (firstNonScalar 0)
                end
            end
    in
      splitLoop ([(zAlg, RatMat.identity (#dim zAlg))], [])
    end

  fun primeSubAlg (al : t) : t * RatMat.t =
    let
      val d = #dim al
      val p = #char al
    in
      if p <> zeroI then
        let
          val fctx = mkFpFieldCtx p
          val (zAlg, incZ) = center al
          val kz = #dim zAlg
          val frobMinusIdCols = Vector.tabulate (kz, fn j =>
            let
              val ej = Elt (Vector.tabulate (kz, fn i => if i = j then Rational.one else Rational.zero))
              val Elt diffR = sub (zAlg, pow (zAlg, ej, p), ej)
            in
              Vector.map Rational.num diffR
            end)
          val (pMat, pCols) = kerSafe fctx (kz, kz, colsToMat (kz, frobMinusIdCols))
          val incZCols = matCols (d, ratMatToFpMat ("AssocAlg.primeSubAlg", p, incZ))
          val incZMat = colsToMat (d, incZCols)
          val basisInAl = fpMatToRatMat (p, d, pCols, MatCtx.mul (#ring fctx) (incZMat, pMat))
        in
          subAlg (al, basisInAl)
        end
      else
        (* Over Q: subalgebra generated by the primitive central idempotents of Z(al)/rad(Z(al)) lifted to Z(al) *)
        let
          val (zAlg, incZ) = center al
          val radZ = radical zAlg
          val zQuot =
            if RatMat.cols radZ = 0 then (zAlg, RatMat.identity (#dim zAlg))
            else quotient (zAlg, radZ)
          val (zSemi, projZ) = zQuot
          val idemsSemi = splitEtaleIdempotents zSemi
          (* Lift idempotents from zSemi to zAlg via Newton iteration u <- 3u^2 - 2u^3 *)
          val zSemiDim = #dim zSemi
          val zDim = #dim zAlg
          val liftSection =
            case RatMat.inverseImage (projZ, RatMat.identity zSemiDim) of
              SOME s => s
            | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.primeSubAlg", "projection lift failure")
          fun liftIdem (Elt vSemi) : Rational.t vector =
            let
              val v0 = Vector.tabulate (zDim, fn i =>
                let
                  fun sumJ (j, acc) =
                    if j >= zSemiDim then acc
                    else sumJ (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (liftSection, i, j), Vector.sub (vSemi, j))))
                in
                  sumJ (0, Rational.zero)
                end)
              fun newton (u : elt, step : int) : Rational.t vector =
                if step >= zDim then let val Elt uv = u in uv end
                else
                  let
                    val u2 = sqr (zAlg, u)
                    val u3 = mul (zAlg, u2, u)
                    val uNext = sub (zAlg, scaleElt (zAlg, Rational.fromInt 3, u2), scaleElt (zAlg, Rational.fromInt 2, u3))
                  in
                    if uNext = u then let val Elt uv = u in uv end
                    else newton (uNext, step + 1)
                  end
            in
              newton (Elt v0, 0)
            end
          val zIdemVecs = List.map liftIdem idemsSemi
          val incZQ = ratMatToQMat incZ
          val alIdemCols = Vector.fromList (List.map (fn v => matVecMulCtx RingCtx.ratFieldCtx (incZQ, v)) zIdemVecs)
          val basisInAl = qMatToRatMat (d, List.length zIdemVecs, colsToMat (d, alIdemCols))
        in
          subAlg (al, basisInAl)
        end
    end

  (* ---- Wedderburn-Malcev simple decomposition ---- *)

  fun sortSimpleFactors (factors : (t * RatMat.t) list) : (t * RatMat.t) list =
    let
      fun keyOf (f, _) = (#dim f, #dim (#1 (center f)))
      fun cmp ((d1, c1), (d2, c2)) =
        case Int.compare (d1, d2) of
          EQUAL => Int.compare (c1, c2)
        | ord => ord
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs', y :: ys') =
            if cmp (keyOf x, keyOf y) <> GREATER then x :: merge (xs', y :: ys')
            else y :: merge (x :: xs', ys')
      fun msort [] = []
        | msort [x] = [x]
        | msort ls =
            let
              val n = List.length ls div 2
              fun split (0, acc, rest) = (List.rev acc, rest)
                | split (k, acc, h :: t) = split (k - 1, h :: acc, t)
                | split (_, acc, []) = (List.rev acc, [])
              val (a, b) = split (n, [], ls)
            in
              merge (msort a, msort b)
            end
    in
      msort factors
    end

  fun simpleDecWithLifts (al : t) : RatMat.t * (t * RatMat.t * RatMat.t) list =
    let
      val d = #dim al
      val p = #char al
      val rad = radical al
      val radCols = RatMat.cols rad
      val (semiAlg, projFromAl) =
        if radCols = 0 then (al, RatMat.identity d)
        else quotient (al, rad)
      val (zAlg, incZ) = center semiAlg
      val sDim = #dim semiAlg
      val zDim = #dim zAlg
    in
      if zDim = 1 then
        let
          val liftMat =
            if radCols = 0 then RatMat.identity d
            else if p = zeroI then
              case RatMat.inverseImage (projFromAl, RatMat.identity sDim) of
                SOME m => m
              | NONE => RatMat.identity d
            else
              let
                val fctx = mkFpFieldCtx p
                val pFp = ratMatToFpMat ("AssocAlg.simpleDec", p, projFromAl)
              in
                case MatCtx.inverseImage fctx (pFp, idMatCtx fctx sDim) of
                  SOME m => fpMatToRatMat (p, d, sDim, m)
                | NONE => RatMat.identity d
              end
        in
          (rad, [(semiAlg, projFromAl, liftMat)])
        end
      else
        let
          val zIdems = splitEtaleIdempotents zAlg
          val sIdems = List.map (fn Elt v =>
            let
              val sv =
                if p = zeroI then matVecMulCtx RingCtx.ratFieldCtx (ratMatToQMat incZ, v)
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val res = matVecMulCtx fctx (ratMatToFpMat ("AssocAlg.simpleDec", p, incZ), Vector.map Rational.num v)
                  in
                    Vector.map fpToRat res
                  end
            in
              Elt sv
            end) zIdems
          val pieces = centralProjWithLifts (semiAlg, sIdems)
          val liftSemiToAl =
            if radCols = 0 then RatMat.identity d
            else
              case (if p = zeroI then
                      RatMat.inverseImage (projFromAl, RatMat.identity sDim)
                    else
                      let
                        val fctx = mkFpFieldCtx p
                        val pFp = ratMatToFpMat ("AssocAlg.simpleDec", p, projFromAl)
                      in
                        Option.map (fn m => fpMatToRatMat (p, d, sDim, m))
                          (MatCtx.inverseImage fctx (pFp, idMatCtx fctx sDim))
                      end) of
                SOME m => m
              | NONE => RatMat.identity d
          val mapped = List.map (fn (fac, projPiece, liftPiece) =>
            let
              val fullProj =
                if radCols = 0 then projPiece
                else if p = zeroI then RatMat.mul (projPiece, projFromAl)
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val m1 = ratMatToFpMat ("AssocAlg.simpleDec", p, projPiece)
                    val m2 = ratMatToFpMat ("AssocAlg.simpleDec", p, projFromAl)
                  in
                    fpMatToRatMat (p, #dim fac, d, MatCtx.mul (#ring fctx) (m1, m2))
                  end
              val fullLift =
                if radCols = 0 then liftPiece
                else if p = zeroI then RatMat.mul (liftSemiToAl, liftPiece)
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val m1 = ratMatToFpMat ("AssocAlg.simpleDec", p, liftSemiToAl)
                    val m2 = ratMatToFpMat ("AssocAlg.simpleDec", p, liftPiece)
                  in
                    fpMatToRatMat (p, d, #dim fac, MatCtx.mul (#ring fctx) (m1, m2))
                  end
            in
              (fac, fullProj, fullLift)
            end) pieces
          fun keyOf (f, _, _) = (#dim f, #dim (#1 (center f)))
          fun cmp ((d1, c1), (d2, c2)) =
            case Int.compare (d1, d2) of
              EQUAL => Int.compare (c1, c2)
            | ord => ord
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (x :: xs', y :: ys') =
                if cmp (keyOf x, keyOf y) <> GREATER then x :: merge (xs', y :: ys')
                else y :: merge (x :: xs', ys')
          fun msort [] = []
            | msort [x] = [x]
            | msort ls =
                let
                  val n = List.length ls div 2
                  fun split (0, acc, rest) = (List.rev acc, rest)
                    | split (k, acc, h :: t) = split (k - 1, h :: acc, t)
                    | split (_, acc, []) = (List.rev acc, [])
                  val (a, b) = split (n, [], ls)
                in
                  merge (msort a, msort b)
                end
        in
          (rad, msort mapped)
        end
    end

  fun simpleDec (al : t) : RatMat.t * (t * RatMat.t) list =
    let
      val (rad, dec) = simpleDecWithLifts al
    in
      (rad, sortSimpleFactors (List.map (fn (f, proj, _) => (f, proj)) dec))
    end

  fun isSimple (al : t) : bool =
    if not (isSemisimple al) then false
    else
      let
        val (zAlg, _) = center al
      in
        if #dim zAlg = 1 then true
        else List.length (splitEtaleIdempotents zAlg) = 1
      end

  (* ---- Quaternion normal form, Hilbert symbols, and isDivision ---- *)

  fun hilbertSymbolQ (a : Rational.t, b : Rational.t) : int =
    if Rational.isZero a orelse Rational.isZero b then 1
    else
      let
        fun sqFree (r : Rational.t) : IntInf.int * IntInf.int list =
          let
            val n = Rational.num r
            val d = Rational.den r
            val sgn = if IntInf.< (n, zeroI) then ~1 else 1
            val prod = IntInf.* (IntInf.abs n, d)
            val {factors, ...} = FactorInt.factorInt prod
            fun collect ([], accInt, accPrimes) = (if sgn < 0 then IntInf.~ accInt else accInt, List.rev accPrimes)
              | collect ((pr, e) :: rest, accInt, accPrimes) =
                  if e mod 2 = 1 then collect (rest, IntInf.* (accInt, pr), pr :: accPrimes)
                  else collect (rest, accInt, pr :: accPrimes)
          in
            collect (factors, oneI, [])
          end
        val (sa, pa) = sqFree a
        val (sb, pb) = sqFree b
        val ooSign = if IntInf.< (sa, zeroI) andalso IntInf.< (sb, zeroI) then ~1 else 1
        fun mergePrimes ([], ys) = ys
          | mergePrimes (xs, []) = xs
          | mergePrimes (x :: xs, y :: ys) =
              case IntInf.compare (x, y) of
                LESS => x :: mergePrimes (xs, y :: ys)
              | EQUAL => x :: mergePrimes (xs, ys)
              | GREATER => y :: mergePrimes (x :: xs, ys)
        val allPrimes = mergePrimes (twoI :: [], mergePrimes (pa, pb))
        fun powModP (base, e, m) =
          let
            fun go (b, k, acc) =
              if k <= zeroI then acc
              else
                let
                  val (q, r) = IntInf.quotRem (k, twoI)
                  val acc' = if r = oneI then modPos (IntInf.* (acc, b), m) else acc
                in
                  if q = zeroI then acc' else go (modPos (IntInf.* (b, b), m), q, acc')
                end
          in
            go (modPos (base, m), e, oneI)
          end
        fun legendre (x, pr) =
          let val r = powModP (x, IntInf.quot (IntInf.- (pr, oneI), twoI), pr) in
            if r = zeroI then 0
            else if r = oneI then 1
            else ~1
          end
        fun hilbAtP (pr : IntInf.int) : int =
          let
            fun valAndUnit (n : IntInf.int) : int * IntInf.int =
              if IntInf.rem (n, pr) = zeroI then
                let val (v, u) = valAndUnit (IntInf.quot (n, pr)) in (v + 1, u) end
              else (0, n)
            val (va, ua) = valAndUnit sa
            val (vb, ub) = valAndUnit sb
          in
            if pr = twoI then
              let
                val epsU = if modPos (ua, IntInf.fromInt 4) = oneI then 0 else 1
                val epsV = if modPos (ub, IntInf.fromInt 4) = oneI then 0 else 1
                val omU = if modPos (ua, IntInf.fromInt 8) = oneI orelse modPos (ua, IntInf.fromInt 8) = IntInf.fromInt 7 then 0 else 1
                val omV = if modPos (ub, IntInf.fromInt 8) = oneI orelse modPos (ub, IntInf.fromInt 8) = IntInf.fromInt 7 then 0 else 1
                val exp2 = (epsU * epsV + va * omV + vb * omU) mod 2
              in
                if exp2 = 0 then 1 else ~1
              end
            else
              let
                val exp1 = if (va * vb) mod 2 = 1 andalso modPos (pr, IntInf.fromInt 4) = threeI then 1 else 0
                val l1 = if va mod 2 = 1 then (if legendre (ub, pr) < 0 then 1 else 0) else 0
                val l2 = if vb mod 2 = 1 then (if legendre (ua, pr) < 0 then 1 else 0) else 0
              in
                if (exp1 + l1 + l2) mod 2 = 0 then 1 else ~1
              end
          end
        fun checkAll [] = true
          | checkAll (pr :: ps) =
              if hilbAtP pr < 0 then false else checkAll ps
      in
        if ooSign < 0 then ~1
        else if checkAll allPrimes then 1
        else ~1
      end

  (* Put a 4-dim simple algebra over Q into quaternion basis (1, i, j, k) with i^2 = a, j^2 = b, ij = -ji = k *)
  fun quaternionNormalFormQ (al : t) : {a : Rational.t, b : Rational.t, basis : RatMat.t} option =
    if #dim al <> 4 orelse #char al <> zeroI then NONE
    else
      let
        val oneQ = #one al
        val fctx = RingCtx.ratFieldCtx
        (* Basis of the 3-dim trace-0 subspace V_0 = ker(trace) *)
        val trRow = Vector.tabulate (4, fn j =>
          trace (al, Elt (Vector.tabulate (4, fn k => if k = j then Rational.one else Rational.zero))))
        val (v0Mat, v0Cols) = kerSafe fctx (1, 4, Vector.fromList [trRow])
      in
        if v0Cols < 3 then NONE
        else
          let
            val pureBasis = matCols (4, v0Mat)
            val p0 = Elt (Vector.sub (pureBasis, 0))
            val p1 = Elt (Vector.sub (pureBasis, 1))
            val p2 = Elt (Vector.sub (pureBasis, 2))
            val pureCands = [
              p0, p1, p2,
              add (al, p0, p1), add (al, p0, p2), add (al, p1, p2)
            ]
            fun findNonZeroI [] = NONE
              | findNonZeroI (cand :: rest) =
                  let val Elt c2Vec = sqr (al, cand) in
                    case MatCtx.inverseImage fctx (vecToColMat oneQ, vecToColMat c2Vec) of
                      NONE => findNonZeroI rest
                    | SOME aMat =>
                        let val a = RatMat.sub (qMatToRatMat (1, 1, aMat), 0, 0) in
                          if Rational.isZero a then findNonZeroI rest
                          else SOME (cand, a)
                        end
                  end
          in
            case findNonZeroI pureCands of
              NONE => NONE
            | SOME (iElt, a) =>
                let
                  (* Find j anti-commuting with i: L_i + R_i kernel *)
                  val li = ratMatToQMat (toMatrix (al, iElt, false))
                  val ri = ratMatToQMat (toMatrix (al, iElt, true))
                  val antiSys = MatCtx.add (#ring fctx) (li, ri)
                  val (antiKer, antiCols) = kerSafe fctx (4, 4, antiSys)
                in
                  if antiCols < 2 then NONE
                  else
                    let
                      val kCols = matCols (4, antiKer)
                      val j0 = Elt (Vector.sub (kCols, 0))
                      val j1 = Elt (Vector.sub (kCols, 1))
                      val jCands = [
                        j0, j1,
                        add (al, j0, j1),
                        sub (al, j0, j1),
                        add (al, j0, scaleElt (al, Rational.fromInt 2, j1))
                      ]
                      fun findNonZeroJ [] = NONE
                        | findNonZeroJ (cand :: rest) =
                            let val Elt j2Vec = sqr (al, cand) in
                              case MatCtx.inverseImage fctx (vecToColMat oneQ, vecToColMat j2Vec) of
                                NONE => findNonZeroJ rest
                              | SOME bMat =>
                                  let val b = RatMat.sub (qMatToRatMat (1, 1, bMat), 0, 0) in
                                    if Rational.isZero b then findNonZeroJ rest
                                    else SOME (cand, b)
                                  end
                            end
                    in
                      case findNonZeroJ jCands of
                        NONE => NONE
                      | SOME (jElt, b) =>
                          let
                            val kElt = mul (al, iElt, jElt)
                            val Elt iV = iElt
                            val Elt jV = jElt
                            val Elt kV = kElt
                            val basis = mkMatFromCols (4, 4, Vector.fromList [oneQ, iV, jV, kV])
                          in
                            SOME {a = a, b = b, basis = basis}
                          end
                    end
                end
          end
      end

  (* ---- Involution ---- *)

  fun isGroupBasis (al : t) : int vector option =
    let
      val d = #dim al
      val p = #char al
      val tables = #mulTable al
      val oneVec = #one al
      val isStdOne =
        Vector.sub (oneVec, 0) = Rational.one andalso
        let
          fun chk i =
            if i >= d then true
            else if Rational.isZero (Vector.sub (oneVec, i)) then chk (i + 1)
            else false
        in chk 1 end
    in
      if not isStdOne then NONE
      else
        let
          fun isZeroV r =
            if p = zeroI then Rational.isZero r else ratToFp ("AssocAlg.invol", p, r) = zeroI
          fun isOneV r =
            if p = zeroI then r = Rational.one else ratToFp ("AssocAlg.invol", p, r) = oneI
          val invArr = Array.array (d, ~1)
          fun checkMat i =
            if i >= d then true
            else
              let
                val mi = Vector.sub (tables, i)
                fun checkCol j =
                  if j >= d then true
                  else
                    let
                      fun scanRow (k, found) =
                        if k >= d then found
                        else
                          let val v = RatMat.sub (mi, k, j) in
                            if isZeroV v then scanRow (k + 1, found)
                            else if isOneV v andalso found = ~1 then scanRow (k + 1, k)
                            else ~2
                          end
                      val rowHit = scanRow (0, ~1)
                    in
                      if rowHit < 0 then false
                      else
                        (if rowHit = 0 then Array.update (invArr, i, j) else ();
                         checkCol (j + 1))
                    end
              in
                if checkCol 0 andalso Array.sub (invArr, i) >= 0 then checkMat (i + 1)
                else false
              end
        in
          if checkMat 0 then SOME (Array.vector invArr) else NONE
        end
    end

  fun invol (al : t, x : elt) : elt =
    let
      val d = #dim al
      val p = #char al
      val vx = normalizeCoords ("AssocAlg.invol", al, x)
    in
      case isGroupBasis al of
        SOME invMap =>
          let
            val out = Array.array (d, Rational.zero)
            fun loop i =
              if i >= d then ()
              else
                let
                  val j = Vector.sub (invMap, i)
                  val cur = Array.sub (out, j)
                  val addV = Vector.sub (vx, i)
                  val nextV =
                    if p = zeroI then Rational.+ (cur, addV)
                    else fpToRat (modPos (IntInf.+ (Rational.num cur, Rational.num addV), p))
                in
                  Array.update (out, j, nextV);
                  loop (i + 1)
                end
            val () = loop 0
          in
            Elt (Array.vector out)
          end
      | NONE =>
          if isCommutative al then Elt vx
          else
            let
              val (zAlg, incZ) = center al
              val c = #dim zAlg
            in
              if d = 4 * c andalso isSimple al then
                if c = 1 andalso p <> twoI then
                  let
                    (* Symplectic involution on quaternion / M_2 algebra: Tr_red(x)*1 - x = (Tr(L_x)/2)*1 - x *)
                    val tr = trace (al, Elt vx)
                    val trRed =
                      if p = zeroI then Rational./ (tr, Rational.fromInt 2)
                      else fpToRat (modPos (IntInf.* (Rational.num tr, invModP ("AssocAlg.invol", twoI, p)), p))
                  in
                    sub (al, scaleElt (al, trRed, Elt (#one al)), Elt vx)
                  end
                else if p = zeroI then
                  let
                    val fctx = RingCtx.ratFieldCtx
                    val incZQ = ratMatToQMat incZ
                  in
                    case MatCtx.inverseImage fctx (incZQ, vecToColMat vx) of
                      SOME _ => Elt vx
                    | NONE =>
                        let
                          val zCols = matCols (d, incZQ)
                          val zxCols = Vector.tabulate (c, fn j =>
                            let val Elt prod = mul (al, Elt (Vector.sub (zCols, j)), Elt vx) in prod end)
                          val sysMat = colsToMat (d, Vector.concat [zCols, zxCols])
                          val Elt x2Vec = sqr (al, Elt vx)
                        in
                          case MatCtx.inverseImage fctx (sysMat, vecToColMat x2Vec) of
                            NONE =>
                              MathError.raiseError (MathError.Unsupported, "AssocAlg.invol",
                                "canonical involution not defined for this non-commutative table algebra")
                          | SOME sol =>
                              let
                                val solVec = colMatToVec (2 * c, sol)
                                val tCoords = Vector.tabulate (c, fn j => Vector.sub (solVec, c + j))
                                val tElt = Elt (matVecMulCtx fctx (incZQ, tCoords))
                              in
                                sub (al, tElt, Elt vx)
                              end
                        end
                  end
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val incZFp = ratMatToFpMat ("AssocAlg.invol", p, incZ)
                    val vxFp = Vector.map Rational.num vx
                  in
                    case MatCtx.inverseImage fctx (incZFp, vecToColMat vxFp) of
                      SOME _ => Elt vx
                    | NONE =>
                        let
                          val zCols = matCols (d, incZFp)
                          val zxCols = Vector.tabulate (c, fn j =>
                            let
                              val zj = Elt (Vector.map fpToRat (Vector.sub (zCols, j)))
                              val Elt prod = mul (al, zj, Elt vx)
                            in
                              Vector.map Rational.num prod
                            end)
                          val sysMat = colsToMat (d, Vector.concat [zCols, zxCols])
                          val Elt x2R = sqr (al, Elt vx)
                          val x2Fp = Vector.map Rational.num x2R
                        in
                          case MatCtx.inverseImage fctx (sysMat, vecToColMat x2Fp) of
                            NONE =>
                              MathError.raiseError (MathError.Unsupported, "AssocAlg.invol",
                                "canonical involution not defined for this non-commutative table algebra")
                          | SOME sol =>
                              let
                                val solVec = colMatToVec (2 * c, sol)
                                val tCoords = Vector.tabulate (c, fn j => Vector.sub (solVec, c + j))
                                val tElt = Elt (Vector.map fpToRat (matVecMulCtx fctx (incZFp, tCoords)))
                              in
                                sub (al, tElt, Elt vx)
                              end
                        end
                  end
              else
                MathError.raiseError (MathError.Unsupported, "AssocAlg.invol",
                  "canonical involution not defined for this non-commutative table algebra")
            end
    end

  (* ---- Tensor product ---- *)

  fun tensor (al1 : t, al2 : t) : t =
    let
      val p1 = #char al1
      val p2 = #char al2
      val () =
        if p1 <> p2 then
          MathError.raiseError (MathError.RingMismatch, "AssocAlg.tensor",
            "algebra characteristics differ")
        else ()
      val d1 = #dim al1
      val d2 = #dim al2
      val d = d1 * d2
      val _ = MathBudget.checkMatrixDim (MathBudget.default, "AssocAlg.tensor", d, d)
      val t1 = #mulTable al1
      val t2 = #mulTable al2
      val tables = Vector.tabulate (d, fn idx =>
        let
          val i = idx div d2
          val u = idx mod d2
          val mi = Vector.sub (t1, i)
          val mu = Vector.sub (t2, u)
        in
          RatMat.fromRows (Vector.tabulate (d, fn rowIdx =>
            let
              val k = rowIdx div d2
              val w = rowIdx mod d2
            in
              Vector.tabulate (d, fn colIdx =>
                let
                  val j = colIdx div d2
                  val v = colIdx mod d2
                  val prod = Rational.* (RatMat.sub (mi, k, j), RatMat.sub (mu, w, v))
                in
                  if p1 = zeroI then prod
                  else fpToRat (modPos (Rational.num prod, p1))
                end)
            end))
        end)
    in
      tableInit (tables, if p1 = zeroI then NONE else SOME p1)
    end

  (* ---- Algebra isomorphism testing & explicit maps ---- *)

  fun fieldFindGenQ (al : t) : elt * RatPoly.t =
    let
      val d = #dim al
      val oneQ = #one al
      fun tryElt (x : elt) : elt * RatPoly.t =
        let
          val mx = minPolyElt (al, x)
          val deg = RatPoly.degree mx
        in
          if deg = d then (x, mx)
          else
            let
              val fctx = RingCtx.ratFieldCtx
              fun powCols (cur, j, colsRev) =
                if j >= deg then colsToMat (d, Vector.fromList (List.rev colsRev))
                else
                  let val Elt cVec = cur in
                    powCols (mul (al, cur, x), j + 1, cVec :: colsRev)
                  end
              val spanMat = powCols (Elt oneQ, 0, [])
              fun findOutside j =
                if j >= d then
                  MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "field generator search failed")
                else
                  let val ej = Vector.tabulate (d, fn i => if i = j then Rational.one else Rational.zero) in
                    case MatCtx.inverseImage fctx (spanMat, vecToColMat ej) of
                      SOME _ => findOutside (j + 1)
                    | NONE => Elt ej
                  end
              val ej = findOutside 0
              fun tryC c =
                let
                  val xc = add (al, x, scaleElt (al, Rational.fromInt c, ej))
                  val mxc = minPolyElt (al, xc)
                in
                  if RatPoly.degree mxc > deg then tryElt xc else tryC (c + 1)
                end
            in
              tryC 1
            end
        end
    in
      tryElt (Elt oneQ)
    end

  fun fieldFindGenFp (al : t) : elt * IntInf.int vector =
    let
      val d = #dim al
      val p = #char al
      val fctx = mkFpFieldCtx p
      val oneFp = Vector.map Rational.num (#one al)
      fun tryElt (x : elt) : elt * IntInf.int vector =
        let
          val mx = minPolyElt (al, x)
          val deg = RatPoly.degree mx
        in
          if deg = d then
            (x, Vector.map Rational.num (RatPoly.toCoeffs mx))
          else
            let
              fun powCols (cur, j, colsRev) =
                if j >= deg then colsToMat (d, Vector.fromList (List.rev colsRev))
                else
                  let val Elt cVec = cur in
                    powCols (mul (al, cur, x), j + 1, Vector.map Rational.num cVec :: colsRev)
                  end
              val spanMat = powCols (Elt (Vector.map fpToRat oneFp), 0, [])
              fun findOutside j =
                if j >= d then
                  MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "finite field generator search failed")
                else
                  let val ej = Vector.tabulate (d, fn i => if i = j then oneI else zeroI) in
                    case MatCtx.inverseImage fctx (spanMat, vecToColMat ej) of
                      SOME _ => findOutside (j + 1)
                    | NONE => Elt (Vector.map fpToRat ej)
                  end
              val ej = findOutside 0
              fun tryRandom (rng, tries) =
                if tries <= 0 then
                  MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "finite field primitive element failed")
                else
                  let
                    val (cElt, rng') = random (rng, al, IntInf.- (p, oneI))
                    val mxc = minPolyElt (al, cElt)
                  in
                    if RatPoly.degree mxc = d then (cElt, Vector.map Rational.num (RatPoly.toCoeffs mxc))
                    else tryRandom (rng', tries - 1)
                  end
              val xc = add (al, x, ej)
              val mxc = minPolyElt (al, xc)
            in
              if RatPoly.degree mxc > deg then tryElt xc
              else tryRandom (Random.fromSeed 0w31, 64)
            end
        end
    in
      tryElt (Elt (Vector.map fpToRat oneFp))
    end

  fun isoDim1 (al1 : t, al2 : t) : RatMat.t =
    let
      val o1 = Vector.sub (#one al1, 0)
      val o2 = Vector.sub (#one al2, 0)
      val p = #char al1
      val ratio =
        if p = zeroI then Rational./ (o2, o1)
        else fpToRat (modPos (IntInf.* (Rational.num o2, invModP ("AssocAlg.isIsom", Rational.num o1, p)), p))
    in
      RatMat.fromRows (Vector.fromList [Vector.fromList [ratio]])
    end

  fun isoFieldQ (sAlg : t, tAlg : t) : RatMat.t option =
    let
      val d = #dim sAlg
    in
      if d <> #dim tAlg then NONE
      else if d = 1 then SOME (isoDim1 (sAlg, tAlg))
      else
        let
          val (aGen, fPoly) = fieldFindGenQ sAlg
          val (gGen, hPoly) = fieldFindGenQ tAlg
          (* Build field context for T = Q[s]/(h(s)) and find a root of f in T *)
          val tRingCtx = RingCtx.polyQuotientRing RingCtx.ratFieldCtx (RatPoly.toCoeffs hPoly, "s")
          val tFieldCtx : Rational.t vector RingCtx.field_ctx = {
            ring = tRingCtx,
            inv = fn v =>
              let
                val vp = RatPoly.fromCoeffs v
                val {u, ...} = RatPoly.gcdExt (vp, hPoly)
                val (_, rem) = RatPoly.divRem (u, hPoly)
                val rCoeffs = RatPoly.toCoeffs rem
              in
                Vector.tabulate (d, fn i => if i < Vector.length rCoeffs then Vector.sub (rCoeffs, i) else Rational.zero)
              end,
            divF = fn (a, b) =>
              let
                val bp = RatPoly.fromCoeffs b
                val {u, ...} = RatPoly.gcdExt (bp, hPoly)
                val ap = RatPoly.fromCoeffs a
                val (_, rem) = RatPoly.divRem (RatPoly.mul (ap, u), hPoly)
                val rCoeffs = RatPoly.toCoeffs rem
              in
                Vector.tabulate (d, fn i => if i < Vector.length rCoeffs then Vector.sub (rCoeffs, i) else Rational.zero)
              end,
            fromRational = fn r => Vector.tabulate (d, fn i => if i = 0 then r else Rational.zero)
          }
          (* Compute Trager norm N(t) = Res_s(h(s), f(t - c*s)) in Q(t) *)
          val rfCtx = RatFunc.fieldCtx RingCtx.ratFieldCtx
          val rfRing = #ring rfCtx
          val oneVec = RatPoly.toCoeffs RatPoly.one
          fun ratToRf c =
            let val numV = if Rational.isZero c then Vector.fromList [] else Vector.fromList [c] in
              RatFunc.make RingCtx.ratFieldCtx (numV, oneVec)
            end
          val hOverQt = Vector.map ratToRf (RatPoly.toCoeffs hPoly)
          val fCoeffs = RatPoly.toCoeffs fPoly
          val maxShift = d * d * d * d + 1
          fun tryShift (c : int) : elt option =
            if c > maxShift then NONE
            else
              let
                (* t - c * s in (Q(t))[s] *)
                val linS = Vector.fromList [
                  RatFunc.make RingCtx.ratFieldCtx (RatPoly.toCoeffs RatPoly.x, oneVec),
                  ratToRf (Rational.fromInt (~c))
                ]
                fun evalHorner (k, acc) =
                  if k < 0 then acc
                  else
                    let
                      val ck = ratToRf (Vector.sub (fCoeffs, k))
                      val term = if #isZero rfRing ck then Vector.fromList [] else Vector.fromList [ck]
                    in
                      if k = d then evalHorner (k - 1, term)
                      else evalHorner (k - 1, PolyCtx.add rfRing (PolyCtx.mul rfRing (acc, linS), term))
                    end
                val fShifted = evalHorner (d, Vector.fromList [])
                val resRf = PolyCtx.resultant rfCtx (hOverQt, fShifted)
                val resPoly = RatPoly.makeMonic (RatPoly.fromCoeffs (RatFunc.numerator resRf))
                val isSqf = RatPoly.degree (RatPoly.gcd (resPoly, RatPoly.deriv resPoly)) = 0
              in
                if not isSqf then tryShift (c + 1)
                else
                  let
                    val (_, fcs) = PolyFactor.factorRatPoly resPoly
                    val fOverT = Vector.map (fn coeff =>
                      Vector.tabulate (d, fn i => if i = 0 then coeff else Rational.zero)) fCoeffs
                    val csVec = Vector.tabulate (d, fn i => if i = 1 then Rational.fromInt c else Rational.zero)
                    val tPlusCs = Vector.fromList [csVec, Vector.tabulate (d, fn i => if i = 0 then Rational.one else Rational.zero)]
                    fun evalUOverT (uPoly : RatPoly.t) =
                      let
                        val uCs = RatPoly.toCoeffs uPoly
                        val degU = RatPoly.degree uPoly
                        fun loop (k, acc) =
                          if k < 0 then acc
                          else
                            let
                              val uk = Vector.sub (uCs, k)
                              val term = if Rational.isZero uk then Vector.fromList []
                                         else Vector.fromList [Vector.tabulate (d, fn i => if i = 0 then uk else Rational.zero)]
                            in
                              if k = degU then loop (k - 1, term)
                              else loop (k - 1, PolyCtx.add tRingCtx (PolyCtx.mul tRingCtx (acc, tPlusCs), term))
                            end
                      in
                        loop (degU, Vector.fromList [])
                      end
                    fun findRoot [] = NONE
                      | findRoot ((uPoly, _) :: rest) =
                          if RatPoly.degree uPoly <> d then findRoot rest
                          else
                            let
                              val gPoly = PolyCtx.gcd tFieldCtx (fOverT, evalUOverT uPoly)
                            in
                              if PolyCtx.degree gPoly = 1 then
                                let
                                  val c0 = Vector.sub (gPoly, 0)
                                  val c1 = Vector.sub (gPoly, 1)
                                  val rootCoeffs = #neg tRingCtx (#divF tFieldCtx (c0, c1))
                                  (* Convert rootCoeffs in Q[g]/(h(g)) to element of tAlg *)
                                  fun evalInT (k, acc) =
                                    if k < 0 then acc
                                    else
                                      let val term = scaleElt (tAlg, Vector.sub (rootCoeffs, k), Elt (#one tAlg)) in
                                        if k = d - 1 then evalInT (k - 1, term)
                                        else evalInT (k - 1, add (tAlg, mul (tAlg, acc, gGen), term))
                                      end
                                in
                                  SOME (evalInT (d - 1, Elt (Vector.tabulate (d, fn _ => Rational.zero))))
                                end
                              else findRoot rest
                            end
                  in
                    findRoot fcs
                  end
              end
          val bGenOpt = if fPoly = hPoly then SOME gGen else tryShift 1
        in
          case bGenOpt of
            NONE => NONE
          | SOME bGen =>
              let
                fun basisPowMat (alg : t, gen : elt) : RatMat.t =
                  let
                    fun go (cur, j, colsRev) =
                      if j >= d then mkMatFromCols (d, d, Vector.fromList (List.rev colsRev))
                      else
                        let val Elt cv = cur in
                          go (mul (alg, cur, gen), j + 1, cv :: colsRev)
                        end
                  in
                    go (Elt (#one alg), 0, [])
                  end
                val matA = basisPowMat (sAlg, aGen)
                val matB = basisPowMat (tAlg, bGen)
              in
                case RatMat.invOpt matA of
                  NONE => NONE
                | SOME invA => SOME (RatMat.mul (matB, invA))
              end
        end
    end

  fun isoFieldFp (sAlg : t, tAlg : t) : RatMat.t option =
    let
      val d = #dim sAlg
      val p = #char sAlg
    in
      if d <> #dim tAlg then NONE
      else if d = 1 then SOME (isoDim1 (sAlg, tAlg))
      else
        let
          val fctx = mkFpFieldCtx p
          val (aGen, fPoly) = fieldFindGenFp sAlg
          val (gGen, hPoly) = fieldFindGenFp tAlg
          val ff = FiniteField.fromPoly (p, hPoly)
          val ffCtx = FiniteField.finiteFieldCtx ff
          val fOverFf = Vector.map (fn c => FiniteField.ofInt (ff, c)) fPoly
          val roots = PolyCtx.rootsFiniteField ffCtx fOverFf
        in
          case roots of
            [] => NONE
          | (bFf, _) :: _ =>
              let
                val bCoeffs = FiniteField.toCoeffs (ff, bFf)
                fun evalInT (k, acc) =
                  if k < 0 then acc
                  else
                    let
                      val ck = if k < Vector.length bCoeffs then fpToRat (Vector.sub (bCoeffs, k)) else Rational.zero
                      val term = scaleElt (tAlg, ck, Elt (#one tAlg))
                    in
                      if k = Vector.length bCoeffs - 1 then evalInT (k - 1, term)
                      else evalInT (k - 1, add (tAlg, mul (tAlg, acc, gGen), term))
                    end
                val bGen = evalInT (Vector.length bCoeffs - 1, Elt (Vector.tabulate (d, fn _ => Rational.zero)))
                fun basisPowMat (alg : t, gen : elt) : IntInf.int MatCtx.mat =
                  let
                    fun go (cur, j, colsRev) =
                      if j >= d then colsToMat (d, Vector.fromList (List.rev colsRev))
                      else
                        let val Elt cv = cur in
                          go (mul (alg, cur, gen), j + 1, Vector.map Rational.num cv :: colsRev)
                        end
                  in
                    go (Elt (#one alg), 0, [])
                  end
                val matA = basisPowMat (sAlg, aGen)
                val matB = basisPowMat (tAlg, bGen)
              in
                case MatCtx.invOpt fctx matA of
                  NONE => NONE
                | SOME invA => SOME (fpMatToRatMat (p, d, d, MatCtx.mul (#ring fctx) (matB, invA)))
              end
        end
    end

  (* Split a simple F_p-algebra S of dimension d = c * k^2 (center Z of dim c)
     into an explicit isomorphism rho : S -> M_k(Z) represented as a d x d
     F_p-matrix mapping S to column-major k^2 blocks of Z-vectors of length c. *)
  fun splitSimpleFp (sAlg : t) : {zAlg : t, incZ : RatMat.t, k : int, rho : IntInf.int MatCtx.mat} =
    let
      val d = #dim sAlg
      val p = #char sAlg
      val fctx = mkFpFieldCtx p
      val rCtx = #ring fctx
      val (zAlg, incZ) = center sAlg
      val c = #dim zAlg
      fun isqrt (n : int) : int =
        let
          fun go r = if r * r >= n then r else go (r + 1)
        in go 1 end
      val k = isqrt (d div c)
      val targetDim = k * c
      val sTables = Vector.map (fn m => ratMatToFpMat ("AssocAlg.isIsom", p, m)) (#mulTable sAlg)
      val incZFp = ratMatToFpMat ("AssocAlg.isIsom", p, incZ)
      val zCols = matCols (d, incZFp)
      fun spinVec (v : IntInf.int vector) : IntInf.int MatCtx.mat * int =
        let
          val prodCols = Vector.tabulate (d, fn i => matVecMulCtx fctx (Vector.sub (sTables, i), v))
        in
          imageSafe fctx (d, d, colsToMat (d, prodCols))
        end
      (* Find a minimal left ideal W of dim = targetDim *)
      fun findMinIdeal (wMat : IntInf.int MatCtx.mat, wDim : int, rng : Random.gen, tries : int)
            : IntInf.int MatCtx.mat =
        if wDim = targetDim then wMat
        else
          let
            val wCols = matCols (d, wMat)
            (* Restrict L_x to W: solve wMat * X_W = L_x * wMat *)
            val (xElt, rng') =
              if tries = 0 then (Elt (Vector.tabulate (d, fn i => if i = 1 mod d then Rational.one else Rational.zero)), rng)
              else random (rng, sAlg, IntInf.- (p, oneI))
            val lx = ratMatToFpMat ("AssocAlg.isIsom", p, toMatrix (sAlg, xElt, false))
            val xOnW =
              case MatCtx.inverseImage fctx (wMat, MatCtx.mul rCtx (lx, wMat)) of
                SOME m => m
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "ideal restriction failed")
            val mp = MatCtx.minPoly fctx xOnW
            val intMp = IntPoly.fromCoeffs mp
            val (_, fcs) = PolyCtx.factorModPrime (p, intMp)
            fun tryFactors [] = NONE
              | tryFactors ((gPoly, _) :: rest) =
                  let
                    val gCoeffs = IntPoly.toCoeffs gPoly
                    val degG = IntPoly.degree gPoly
                    fun evalMat (j, acc) =
                      if j < 0 then acc
                      else
                        let
                          val cj = modPos (Vector.sub (gCoeffs, j), p)
                          val term = scaleMatCtx fctx (cj, idMatCtx fctx wDim)
                        in
                          if j = degG then evalMat (j - 1, term)
                          else evalMat (j - 1, MatCtx.add rCtx (MatCtx.mul rCtx (acc, xOnW), term))
                        end
                    val gMat = evalMat (degG, zeroMatCtx fctx (wDim, wDim))
                    val (kMat, kCols) = kerSafe fctx (wDim, wDim, gMat)
                    val kVecs = matCols (wDim, kMat)
                    fun tryK j =
                      if j >= kCols then tryFactors rest
                      else
                        let
                          val vInS = matVecMulCtx fctx (wMat, Vector.sub (kVecs, j))
                          val (spMat, spDim) = spinVec vInS
                        in
                          if spDim > 0 andalso spDim < wDim then SOME (spMat, spDim)
                          else tryK (j + 1)
                        end
                  in
                    tryK 0
                  end
          in
            case tryFactors fcs of
              SOME (nextW, nextDim) => findMinIdeal (nextW, nextDim, rng', tries + 1)
            | NONE =>
                if tries < 24 then findMinIdeal (wMat, wDim, rng', tries + 1)
                else
                  (* Fallback: compute End_S(W) via cyclic generator v in W *)
                  let
                    val v0 = Vector.sub (wCols, 0)
                    val (spMat, spDim) = spinVec v0
                  in
                    if spDim < wDim then findMinIdeal (spMat, spDim, rng', tries + 1)
                    else
                      (* Compute P in End_S(W) commuting with L_{e_i}|_W *)
                      let
                        val actW = List.tabulate (d, fn i =>
                          case MatCtx.inverseImage fctx (wMat, MatCtx.mul rCtx (Vector.sub (sTables, i), wMat)) of
                            SOME m => m
                          | NONE => zeroMatCtx fctx (wDim, wDim))
                        (* Linear equations for P (wDim*wDim unknowns): A_i * P - P * A_i = 0 *)
                        fun buildEqs ([], curBasis, curDim) = (curBasis, curDim)
                          | buildEqs (aMat :: restA, curBasis, curDim) =
                              if curDim <= 1 then (curBasis, curDim)
                              else
                                let
                                  val eqMat = Vector.tabulate (wDim * wDim, fn idx =>
                                    let
                                      val r = idx div wDim
                                      val cIdx = idx mod wDim
                                    in
                                      Vector.tabulate (wDim * wDim, fn varIdx =>
                                        let
                                          val vr = varIdx div wDim
                                          val vc = varIdx mod wDim
                                          val t1 = if vc = cIdx then Vector.sub (Vector.sub (aMat, r), vr) else zeroI
                                          val t2 = if vr = r then Vector.sub (Vector.sub (aMat, vc), cIdx) else zeroI
                                        in
                                          modPos (IntInf.- (t1, t2), p)
                                        end)
                                    end)
                                  val sys = MatCtx.mul rCtx (eqMat, curBasis)
                                  val (kMat, kCols) = kerSafe fctx (wDim * wDim, curDim, sys)
                                in
                                  buildEqs (restA, MatCtx.mul rCtx (curBasis, kMat), kCols)
                                end
                        val (endBasis, endDim) = buildEqs (actW, idMatCtx fctx (wDim * wDim), wDim * wDim)
                        val endCols = matCols (wDim * wDim, endBasis)
                        fun vecToMatEnd (pv : IntInf.int vector) : IntInf.int MatCtx.mat =
                          Vector.tabulate (wDim, fn r =>
                            Vector.tabulate (wDim, fn cIdx => Vector.sub (pv, r * wDim + cIdx)))
                        fun tryEndMat (pMat : IntInf.int MatCtx.mat) : (IntInf.int MatCtx.mat * int) option =
                          let val rk = MatCtx.rank fctx pMat in
                            if rk > 0 andalso rk < wDim then
                              let val (imP, imDim) = imageSafe fctx (wDim, wDim, pMat) in
                                SOME (MatCtx.mul rCtx (wMat, imP), imDim)
                              end
                            else
                              let
                                val cpP = MatCtx.charPoly fctx pMat
                                val (_, pfcs) = PolyCtx.factorModPrime (p, IntPoly.fromCoeffs cpP)
                                fun tryFcs [] = NONE
                                  | tryFcs ((gP, _) :: restF) =
                                      let
                                        val gCs = IntPoly.toCoeffs gP
                                        val dg = IntPoly.degree gP
                                        fun evalG (j, acc) =
                                          if j < 0 then acc
                                          else
                                            let val term = scaleMatCtx fctx (modPos (Vector.sub (gCs, j), p), idMatCtx fctx wDim) in
                                              if j = dg then evalG (j - 1, term)
                                              else evalG (j - 1, MatCtx.add rCtx (MatCtx.mul rCtx (acc, pMat), term))
                                            end
                                        val gpMat = evalG (dg, zeroMatCtx fctx (wDim, wDim))
                                        val rkg = MatCtx.rank fctx gpMat
                                      in
                                        if rkg > 0 andalso rkg < wDim then
                                          let val (imG, imDim) = imageSafe fctx (wDim, wDim, gpMat) in
                                            SOME (MatCtx.mul rCtx (wMat, imG), imDim)
                                          end
                                        else tryFcs restF
                                      end
                              in
                                tryFcs pfcs
                              end
                          end
                        fun pickRandomEnd (gRng : Random.gen, left : int) : IntInf.int MatCtx.mat =
                          if left <= 0 then
                            MathError.raiseError (MathError.Singular, "AssocAlg.isIsom",
                              "failed to split reducible F_p-module")
                          else
                            let
                              fun buildCombo (j, accMat, curRng) =
                                if j >= endDim then (accMat, curRng)
                                else
                                  let
                                    val w64Lim = IntInf.pow (twoI, 64)
                                    val (cj, nextRng) =
                                      if IntInf.< (p, w64Lim) then
                                        let val (w, nr) = Random.below (Word64.fromLargeInt p) curRng in
                                          (Word64.toLargeInt w, nr)
                                        end
                                      else
                                        let val (w, nr) = Random.word64 curRng in
                                          (modPos (Word64.toLargeInt w, p), nr)
                                        end
                                    val pj = scaleMatCtx fctx (cj, vecToMatEnd (Vector.sub (endCols, j)))
                                  in
                                    buildCombo (j + 1, MatCtx.add rCtx (accMat, pj), nextRng)
                                  end
                              val (combo, nextRng) = buildCombo (0, zeroMatCtx fctx (wDim, wDim), gRng)
                            in
                              case tryEndMat combo of
                                SOME (nextW, imDim) => findMinIdeal (nextW, imDim, nextRng, tries + 1)
                              | NONE => pickRandomEnd (nextRng, left - 1)
                            end
                        fun pickPairs (i, j) =
                          if i >= endDim then pickRandomEnd (Random.fromSeed 0w211, 64)
                          else if j >= endDim then pickPairs (i + 1, i + 2)
                          else
                            let
                              val pi = vecToMatEnd (Vector.sub (endCols, i))
                              val pj = vecToMatEnd (Vector.sub (endCols, j))
                              val sumM = MatCtx.add rCtx (pi, pj)
                              val commM = subMatCtx fctx (MatCtx.mul rCtx (pi, pj), MatCtx.mul rCtx (pj, pi))
                            in
                              case tryEndMat sumM of
                                SOME (nextW, imDim) => findMinIdeal (nextW, imDim, rng', tries + 1)
                              | NONE =>
                                  case tryEndMat commM of
                                    SOME (nextW, imDim) => findMinIdeal (nextW, imDim, rng', tries + 1)
                                  | NONE => pickPairs (i, j + 1)
                            end
                        fun pickSplit i =
                          if i >= endDim then pickPairs (0, 1)
                          else
                            case tryEndMat (vecToMatEnd (Vector.sub (endCols, i))) of
                              SOME (nextW, imDim) => findMinIdeal (nextW, imDim, rng', tries + 1)
                            | NONE => pickSplit (i + 1)
                      in
                        pickSplit 0
                      end
                  end
          end
      val minW = findMinIdeal (idMatCtx fctx d, d, Random.fromSeed 0w101, 0)
      val minWCols = matCols (d, minW)
      (* Pick a Z-basis [w_0, ..., w_{k-1}] of minW *)
      fun pickZBasis (idx : int, zBasisRev : IntInf.int vector list, spanMat : IntInf.int MatCtx.mat, spanCols : int)
            : IntInf.int vector list * IntInf.int MatCtx.mat =
        if List.length zBasisRev >= k then (List.rev zBasisRev, spanMat)
        else if idx >= targetDim then
          MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "Z-basis extraction failed")
        else
          let val cand = Vector.sub (minWCols, idx) in
            if spanCols > 0 andalso Option.isSome (MatCtx.inverseImage fctx (spanMat, vecToColMat cand)) then
              pickZBasis (idx + 1, zBasisRev, spanMat, spanCols)
            else
              let
                val newZCols = List.tabulate (c, fn a =>
                  let val za = Elt (Vector.map fpToRat (Vector.sub (zCols, a))) in
                    let val Elt prod = mul (sAlg, za, Elt (Vector.map fpToRat cand)) in
                      Vector.map Rational.num prod
                    end
                  end)
                val allCols =
                  if spanCols = 0 then Vector.fromList newZCols
                  else Vector.concat [matCols (d, spanMat), Vector.fromList newZCols]
              in
                pickZBasis (idx + 1, cand :: zBasisRev, colsToMat (d, allCols), spanCols + c)
              end
          end
      val (wBasis, wFullMat) = pickZBasis (0, [], zeroMatCtx fctx (d, 0), 0)
      val wBasisVec = Vector.fromList wBasis
      (* For each s_i = e_i, express s_i * w_b in wFullMat basis -> d x d matrix rho *)
      val rhoCols = Vector.tabulate (d, fn i =>
        let
          val si = Vector.sub (sTables, i)
          val rhs = colsToMat (d, Vector.tabulate (k, fn b => matVecMulCtx fctx (si, Vector.sub (wBasisVec, b))))
        in
          case MatCtx.inverseImage fctx (wFullMat, rhs) of
            NONE => MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "representation solve failed")
          | SOME m =>
              (* Flatten k columns (each of length k * c) into a single d-vector *)
              Vector.tabulate (d, fn idx =>
                let
                  val colIdx = idx div targetDim
                  val rowIdx = idx mod targetDim
                in
                  Vector.sub (Vector.sub (m, rowIdx), colIdx)
                end)
        end)
    in
      {zAlg = zAlg, incZ = incZ, k = k, rho = colsToMat (d, rhoCols)}
    end

  fun isoSimpleFp (sAlg : t, tAlg : t) : RatMat.t option =
    let
      val d = #dim sAlg
      val p = #char sAlg
    in
      if d <> #dim tAlg then NONE
      else if d = 1 then SOME (RatMat.identity 1)
      else
        let
          val (zs, _) = center sAlg
          val (zt, _) = center tAlg
          val c = #dim zs
        in
          if c <> #dim zt then NONE
          else if d = c then isoFieldFp (sAlg, tAlg)
          else
            let
              val fctx = mkFpFieldCtx p
              val rCtx = #ring fctx
              val {zAlg = z1, k = k1, rho = rho1, ...} = splitSimpleFp sAlg
              val {zAlg = z2, k = k2, rho = rho2, ...} = splitSimpleFp tAlg
            in
              if k1 <> k2 then NONE
              else
                case isoFieldFp (z1, z2) of
                  NONE => NONE
                | SOME phiZRat =>
                    let
                      val phiZ = ratMatToFpMat ("AssocAlg.isIsom", p, phiZRat)
                      (* Apply phiZ blockwise on each c-chunk of the d-vector *)
                      val blockPhi = Vector.tabulate (d, fn r =>
                        let
                          val blk = r div c
                          val rIn = r mod c
                          val phiRow = Vector.sub (phiZ, rIn)
                        in
                          Vector.tabulate (d, fn col =>
                            if col div c = blk then Vector.sub (phiRow, col mod c) else zeroI)
                        end)
                    in
                      case MatCtx.invOpt fctx rho2 of
                        NONE => NONE
                      | SOME invRho2 =>
                          let
                            val isoFp = MatCtx.mul rCtx (invRho2, MatCtx.mul rCtx (blockPhi, rho1))
                          in
                            SOME (fpMatToRatMat (p, d, d, isoFp))
                          end
                    end
            end
        end
    end

  fun ramifiedPrimesQ (a : Rational.t, b : Rational.t) : bool * IntInf.int list =
    if Rational.isZero a orelse Rational.isZero b then
      MathError.raiseError (MathError.Domain, "AssocAlg.ramifiedPrimesQ", "quaternion parameters must be nonzero")
    else
    let
      val ramInf = Rational.< (a, Rational.zero) andalso Rational.< (b, Rational.zero)
      fun sqFree (r : Rational.t) : IntInf.int list =
        let
          val prod = IntInf.* (IntInf.abs (Rational.num r), Rational.den r)
          val {factors, ...} = FactorInt.factorInt prod
        in
          List.map #1 factors
        end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case IntInf.compare (x, y) of
              LESS => x :: merge (xs, y :: ys)
            | EQUAL => x :: merge (xs, ys)
            | GREATER => y :: merge (x :: xs, ys)
      val cands = merge ([twoI], merge (sqFree a, sqFree b))
      fun hilbAtP (pr : IntInf.int) : int =
        let
          fun valUnit (r : Rational.t) : int * IntInf.int =
            let
              fun strip (n, acc) =
                if IntInf.rem (n, pr) = zeroI then strip (IntInf.quot (n, pr), acc + 1)
                else (acc, n)
              val (vn, un) = strip (Rational.num r, 0)
              val (vd, ud) = strip (Rational.den r, 0)
              val invUd = invModP ("AssocAlg.isIsom", ud, pr)
            in
              if pr = twoI then
                let
                  fun stripPow2 (n, acc) =
                    if IntInf.rem (n, twoI) = zeroI then stripPow2 (IntInf.quot (n, twoI), acc + 1)
                    else (acc, n)
                  val (vn2, un2) = stripPow2 (Rational.num r, 0)
                  val (vd2, ud2) = stripPow2 (Rational.den r, 0)
                  val invUd8 = invModP ("AssocAlg.isIsom", ud2, IntInf.fromInt 8)
                in
                  (vn2 - vd2, modPos (IntInf.* (un2, invUd8), IntInf.fromInt 8))
                end
              else
                (vn - vd, modPos (IntInf.* (un, invUd), pr))
            end
          val (va, ua) = valUnit a
          val (vb, ub) = valUnit b
        in
          if pr = twoI then
            let
              val epsU = if modPos (ua, IntInf.fromInt 4) = oneI then 0 else 1
              val epsV = if modPos (ub, IntInf.fromInt 4) = oneI then 0 else 1
              val omU = if ua = oneI orelse ua = IntInf.fromInt 7 then 0 else 1
              val omV = if ub = oneI orelse ub = IntInf.fromInt 7 then 0 else 1
            in
              if (epsU * epsV + va * omV + vb * omU) mod 2 = 0 then 1 else ~1
            end
          else
            let
              fun powM (base, e) =
                let
                  fun go (bs, k, acc) =
                    if k <= zeroI then acc
                    else
                      let
                        val (q, r) = IntInf.quotRem (k, twoI)
                        val acc' = if r = oneI then modPos (IntInf.* (acc, bs), pr) else acc
                      in
                        if q = zeroI then acc' else go (modPos (IntInf.* (bs, bs), pr), q, acc')
                      end
                in
                  go (modPos (base, pr), e, oneI)
                end
              fun leg x =
                let val r = powM (x, IntInf.quot (IntInf.- (pr, oneI), twoI)) in
                  if r = oneI then 0 else 1
                end
              val exp1 = if (va * vb) mod 2 = 1 andalso modPos (pr, IntInf.fromInt 4) = threeI then 1 else 0
              val l1 = if va mod 2 = 1 then leg ub else 0
              val l2 = if vb mod 2 = 1 then leg ua else 0
            in
              if (exp1 + l1 + l2) mod 2 = 0 then 1 else ~1
            end
        end
      val ramFin = List.filter (fn pr => hilbAtP pr < 0) cands
    in
      (ramInf, ramFin)
    end

  fun splitQuatM2Q (al : t, a : Rational.t, b : Rational.t, basis : RatMat.t) : RatMat.t =
    let
      val e1 = Elt (Vector.tabulate (4, fn r => RatMat.sub (basis, r, 0)))
      val ii = Elt (Vector.tabulate (4, fn r => RatMat.sub (basis, r, 1)))
      val jj = Elt (Vector.tabulate (4, fn r => RatMat.sub (basis, r, 2)))
      val (x, y, z) =
        let
          (* Solve a*x^2 + b*y^2 - z^2 = 0 *)
          val denLcm = Rational.lcm (Rational.den a, Rational.den b)
          val ca = Rational.num (Rational.* (a, Rational.fromIntInf denLcm))
          val cb = Rational.num (Rational.* (b, Rational.fromIntInf denLcm))
          val cz = IntInf.~ denLcm
          val gMat = IntMat.diagonal (Vector.fromList [ca, cb, cz])
        in
          case QuadForm.solve gMat of
            QuadForm.Isotropic vec =>
              (Rational.fromIntInf (Vector.sub (vec, 0)),
               Rational.fromIntInf (Vector.sub (vec, 1)),
               Rational.fromIntInf (Vector.sub (vec, 2)))
          | QuadForm.LocalObstruction _ =>
              MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "expected split quaternion algebra")
        end
      val zeroDiv = add (al, add (al, scaleElt (al, z, e1), scaleElt (al, x, ii)), scaleElt (al, y, jj))
      val lz = toMatrix (al, zeroDiv, false)
      val kMat = RatMat.ker lz
      val v0 = Elt (Vector.tabulate (4, fn r => RatMat.sub (kMat, r, 0)))
      (* Spin v0 under al to get 2-dim minimal left ideal *)
      val sElts = Vector.tabulate (4, fn i =>
        Elt (Vector.tabulate (4, fn r => if r = i then Rational.one else Rational.zero)))
      val colsMat = mkMatFromCols (4, 4, Vector.tabulate (4, fn i =>
        let val Elt prod = mul (al, Vector.sub (sElts, i), v0) in prod end))
      val minIdeal = RatMat.image colsMat
      val vA = Elt (Vector.tabulate (4, fn r => RatMat.sub (minIdeal, r, 0)))
      val vB = Elt (Vector.tabulate (4, fn r => RatMat.sub (minIdeal, r, 1)))
      val rhoCols = Vector.tabulate (4, fn i =>
        let
          val si = Vector.sub (sElts, i)
          val Elt pA = mul (al, si, vA)
          val Elt pB = mul (al, si, vB)
          val rhs = mkMatFromCols (4, 2, Vector.fromList [pA, pB])
        in
          case RatMat.inverseImage (minIdeal, rhs) of
            NONE => MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "split quaternion ideal solve failed")
          | SOME m =>
              Vector.fromList [RatMat.sub (m, 0, 0), RatMat.sub (m, 1, 0),
                               RatMat.sub (m, 0, 1), RatMat.sub (m, 1, 1)]
        end)
    in
      mkMatFromCols (4, 4, rhoCols)
    end

  fun isoQuatQ (sAlg : t, tAlg : t) : RatMat.t option =
    case (quaternionNormalFormQ sAlg, quaternionNormalFormQ tAlg) of
      (SOME {a = a1, b = b1, basis = bas1}, SOME {a = a2, b = b2, basis = bas2}) =>
        let
          val r1 = ramifiedPrimesQ (a1, b1)
          val r2 = ramifiedPrimesQ (a2, b2)
        in
          if r1 <> r2 then NONE
          else if #1 r1 = false andalso null (#2 r1) then
            let
              val rho1 = splitQuatM2Q (sAlg, a1, b1, bas1)
              val rho2 = splitQuatM2Q (tAlg, a2, b2, bas2)
            in
              case RatMat.invOpt rho2 of
                NONE => NONE
              | SOME inv2 => SOME (RatMat.mul (inv2, rho1))
            end
          else
            let
              (* Find x in tAlg with x^2 = a1: solve a2*u^2 + b2*v^2 - a2*b2*w^2 - a1*t^2 = 0 *)
              val tOne = Elt (#one tAlg)
              val tI = Elt (Vector.tabulate (4, fn r => RatMat.sub (bas2, r, 1)))
              val tJ = Elt (Vector.tabulate (4, fn r => RatMat.sub (bas2, r, 2)))
              val tK = Elt (Vector.tabulate (4, fn r => RatMat.sub (bas2, r, 3)))
              val denLcm = Rational.lcm (Rational.lcm (Rational.den a2, Rational.den b2),
                             Rational.lcm (Rational.den (Rational.* (a2, b2)), Rational.den a1))
              val c1 = Rational.num (Rational.* (a2, Rational.fromIntInf denLcm))
              val c2 = Rational.num (Rational.* (b2, Rational.fromIntInf denLcm))
              val c3 = Rational.num (Rational.* (Rational.~ (Rational.* (a2, b2)), Rational.fromIntInf denLcm))
              val c4 = Rational.num (Rational.* (Rational.~ a1, Rational.fromIntInf denLcm))
              val xOpt =
                case QuadForm.solve (IntMat.diagonal (Vector.fromList [c1, c2, c3, c4])) of
                  QuadForm.Isotropic vec =>
                    let
                      val tv = Vector.sub (vec, 3)
                    in
                      if tv = zeroI then NONE
                      else
                        let
                          val uq = Rational.make (Vector.sub (vec, 0), tv)
                          val vq = Rational.make (Vector.sub (vec, 1), tv)
                          val wq = Rational.make (Vector.sub (vec, 2), tv)
                        in
                          SOME (add (tAlg, add (tAlg, scaleElt (tAlg, uq, tI), scaleElt (tAlg, vq, tJ)),
                                  scaleElt (tAlg, wq, tK)))
                        end
                    end
                | QuadForm.LocalObstruction _ => NONE
            in
              case xOpt of
                NONE => NONE
              | SOME xElt =>
                  let
                    (* Find 2-dim anti-commuting space {y : x*y + y*x = 0} in tAlg *)
                    val lx = toMatrix (tAlg, xElt, false)
                    val rx = toMatrix (tAlg, xElt, true)
                    val antiK = RatMat.ker (RatMat.add (lx, rx))
                    val y0 = Elt (Vector.tabulate (4, fn r => RatMat.sub (antiK, r, 0)))
                    val y1Raw = Elt (Vector.tabulate (4, fn r => RatMat.sub (antiK, r, 1)))
                    fun extractScalar (Elt v) =
                      case RatMat.inverseImage (mkMatFromCols (4, 1, Vector.fromList [#one tAlg]),
                                                mkMatFromCols (4, 1, Vector.fromList [v])) of
                        SOME m => RatMat.sub (m, 0, 0)
                      | NONE => Rational.zero
                    val q0 = extractScalar (sqr (tAlg, y0))
                    val q01 = Rational./ (extractScalar (add (tAlg, mul (tAlg, y0, y1Raw), mul (tAlg, y1Raw, y0))), Rational.fromInt 2)
                    val y1 = sub (tAlg, y1Raw, scaleElt (tAlg, Rational./ (q01, q0), y0))
                    val q1 = extractScalar (sqr (tAlg, y1))
                    val dl2 = Rational.lcm (Rational.lcm (Rational.den q0, Rational.den q1), Rational.den b1)
                    val d0 = Rational.num (Rational.* (q0, Rational.fromIntInf dl2))
                    val d1 = Rational.num (Rational.* (q1, Rational.fromIntInf dl2))
                    val db = Rational.num (Rational.* (Rational.~ b1, Rational.fromIntInf dl2))
                  in
                    case QuadForm.solve (IntMat.diagonal (Vector.fromList [d0, d1, db])) of
                      QuadForm.Isotropic vec =>
                        let
                          val gm = Vector.sub (vec, 2)
                        in
                          if gm = zeroI then NONE
                          else
                            let
                              val alq = Rational.make (Vector.sub (vec, 0), gm)
                              val btq = Rational.make (Vector.sub (vec, 1), gm)
                              val yElt = add (tAlg, scaleElt (tAlg, alq, y0), scaleElt (tAlg, btq, y1))
                              val zElt = mul (tAlg, xElt, yElt)
                              val Elt xV = xElt
                              val Elt yV = yElt
                              val Elt zV = zElt
                              val _ = tOne
                              val bas2' = mkMatFromCols (4, 4, Vector.fromList [#one tAlg, xV, yV, zV])
                            in
                              case RatMat.invOpt bas1 of
                                NONE => NONE
                              | SOME invB1 => SOME (RatMat.mul (bas2', invB1))
                            end
                        end
                    | QuadForm.LocalObstruction _ => NONE
                  end
            end
        end
    | _ => NONE

  (* ---- Maximal orders, exact Q/Z-CSA splitting, and deterministic isDivision ---- *)

  fun intMatMulVec (m : IntMat.t, v : IntInf.int vector) : IntInf.int vector =
    let
      val r = IntMat.rows m
      val c = IntMat.cols m
    in
      Vector.tabulate (r, fn i =>
        let
          fun loop (j, acc) =
            if j >= c then acc
            else loop (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (m, i, j), Vector.sub (v, j))))
        in
          loop (0, zeroI)
        end)
    end

  fun maximalOrderQ (al : t) : {
        qBasis : RatMat.t,
        intTables : IntMat.t vector,
        disc : IntInf.int,
        ramCenters : (IntInf.int * int) list
      } =
    let
      val d = #dim al
      val cZ = #dim (#1 (center al))
      fun isqrt n = let fun go r = if r * r >= n then r else go (r + 1) in go 1 end
      val mDeg = Int.max (1, isqrt (d div cZ))
      fun localIdxOfDec (decList : (t * RatMat.t) list) : int =
        let
          fun gcdI (a, b) = if b = 0 then a else gcdI (b, a mod b)
          fun lcmI (a, b) = (a * b) div gcdI (a, b)
        in
          List.foldl (fn ((fac, _), acc) =>
            let
              val zDimF = #dim (#1 (center fac))
              val sP = Int.max (1, isqrt (#dim fac div zDimF))
              val eP = Int.max (1, mDeg div sP)
            in
              lcmI (acc, eP)
            end) 1 decList
        end
      val oneCol = mkMatFromCols (d, 1, Vector.fromList [#one al])
      val b0 = RatMat.supplement oneCol
      val invB0 =
        case RatMat.invOpt b0 of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.maximalOrderQ", "identity supplement failed")
      val b0Cols = matCols (d, ratMatToQMat b0)
      val rawTables = Vector.tabulate (d, fn i =>
        let
          val lx = toMatrix (al, Elt (Vector.sub (b0Cols, i)), false)
        in
          RatMat.mul (invB0, RatMat.mul (lx, b0))
        end)
      val scaleL =
        Vector.foldl (fn (m, acc) =>
          let
            val (_, den) = RatMat.clearDenom m
          in
            Rational.lcm (acc, den)
          end) oneI rawTables
      val scaleVec = Vector.tabulate (d, fn i => if i = 0 then Rational.one else Rational.fromIntInf scaleL)
      val initBasis = RatMat.fromRows (Vector.tabulate (d, fn i =>
        Vector.tabulate (d, fn j => Rational.* (RatMat.sub (b0, i, j), Vector.sub (scaleVec, j)))))
      fun tablesInSubBasis (curTables : IntMat.t vector, transMat : RatMat.t) : IntMat.t vector option =
        case RatMat.invOpt transMat of
          NONE => NONE
        | SOME invT =>
            let
              val ok = ref true
              val newMats = Vector.tabulate (d, fn j =>
                let
                  val cj = Vector.tabulate (d, fn i => RatMat.sub (transMat, i, j))
                  (* L_{new_j} = sum_i cj[i] * curTables[i] *)
                  val lMat = RatMat.fromRows (Vector.tabulate (d, fn r =>
                    Vector.tabulate (d, fn c =>
                      let
                        fun sumI (i, acc) =
                          if i >= d then acc
                          else sumI (i + 1, Rational.+ (acc, Rational.* (Vector.sub (cj, i),
                                 Rational.fromIntInf (IntMat.sub (Vector.sub (curTables, i), r, c)))))
                      in
                        sumI (0, Rational.zero)
                      end)))
                  val conj = RatMat.mul (invT, RatMat.mul (lMat, transMat))
                  val (im, den) = RatMat.clearDenom conj
                in
                  if den <> oneI then (ok := false; im) else im
                end)
            in
              if !ok then SOME newMats else NONE
            end
      val initIntTables =
        Vector.tabulate (d, fn j =>
          let
            val mj = Vector.sub (rawTables, j)
          in
            IntMat.fromRows (Vector.tabulate (d, fn r =>
              Vector.tabulate (d, fn c =>
                let
                  val mult =
                    if j = 0 then oneI
                    else if c = 0 then (if r = 0 then scaleL else oneI)
                    else if r = 0 then IntInf.* (scaleL, scaleL)
                    else scaleL
                  val entry = Rational.* (RatMat.sub (mj, r, c), Rational.fromIntInf mult)
                in
                  Rational.num entry
                end)))
          end)
      fun traceGramInt (tables : IntMat.t vector) : IntMat.t =
        let
          val trs = Vector.map IntMat.trace tables
        in
          IntMat.fromRows (Vector.tabulate (d, fn i =>
            let val mi = Vector.sub (tables, i) in
              Vector.tabulate (d, fn j =>
                let
                  fun sumK (k, acc) =
                    if k >= d then acc
                    else sumK (k + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (mi, k, j), Vector.sub (trs, k))))
                in
                  sumK (0, zeroI)
                end)
            end))
        end
      val initDisc = IntInf.abs (IntMat.det (traceGramInt initIntTables))
      val primeFactors =
        if initDisc <= oneI then []
        else List.map #1 (#factors (FactorInt.factorInt initDisc))
      fun enlargeAtP (p : IntInf.int, curBasis : RatMat.t, curTables : IntMat.t vector)
            : RatMat.t * IntMat.t vector * int =
        let
          val fctx = mkFpFieldCtx p
          val rCtx = #ring fctx
          val fpTables = Vector.tabulate (d, fn i =>
            let val mi = Vector.sub (curTables, i) in
              RatMat.fromRows (Vector.tabulate (d, fn r =>
                Vector.tabulate (d, fn c => fpToRat (modPos (IntMat.sub (mi, r, c), p)))))
            end)
          val ap = tableInit (fpTables, SOME p)
          val jp = radical ap
          val jCols = RatMat.cols jp
          fun tryEnlargeByIdeal (idealFpMat : RatMat.t) : (RatMat.t * IntMat.t vector) option =
            let
              val iCols = RatMat.cols idealFpMat
            in
              if iCols = 0 orelse iCols >= d then NONE
              else
                let
                  val pId = IntMat.scale (p, IntMat.identity d)
                  val augCols = Vector.concat [
                    Vector.tabulate (iCols, fn j =>
                      Vector.tabulate (d, fn i => modPos (Rational.num (RatMat.sub (idealFpMat, i, j)), p))),
                    Vector.tabulate (d, fn j =>
                      Vector.tabulate (d, fn i => IntMat.sub (pId, i, j)))
                  ]
                  val hFull = IntMat.hnf (IntMat.fromCols augCols)
                  val hI = IntMat.fromCols (Vector.tabulate (d, fn j =>
                    Vector.tabulate (d, fn i => IntMat.sub (hFull, i, j))))
                  val invHI =
                    case RatMat.invOpt (RatMat.fromIntMat hI) of
                      SOME m => m
                    | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.maximalOrderQ", "ideal HNF singular")
                  fun checkMultiplier (isRight : bool) : (RatMat.t * IntMat.t vector) option =
                    let
                      val wMats = Vector.tabulate (d, fn i =>
                        let
                          val opMat =
                            if not isRight then Vector.sub (curTables, i)
                            else IntMat.fromRows (Vector.tabulate (d, fn r =>
                              Vector.tabulate (d, fn c => IntMat.sub (Vector.sub (curTables, c), r, i))))
                          val prodRat = RatMat.mul (invHI, RatMat.fromIntMat (IntMat.mul (opMat, hI)))
                          val (im, den) = RatMat.clearDenom prodRat
                          val _ = den
                        in
                          im
                        end)
                      val sysFp = Vector.tabulate (d * d, fn idx =>
                        let
                          val r = idx div d
                          val c = idx mod d
                        in
                          Vector.tabulate (d, fn i => modPos (IntMat.sub (Vector.sub (wMats, i), r, c), p))
                        end)
                      val (kMat, kCols) = kerSafe fctx (d * d, d, sysFp)
                    in
                      if kCols = 0 then NONE
                      else
                        let
                          val kColsVec = matCols (d, kMat)
                          val augOrd = IntMat.fromCols (Vector.concat [
                            Vector.tabulate (d, fn j => Vector.tabulate (d, fn i => if i = j then p else zeroI)),
                            kColsVec
                          ])
                          val hOrdFull = IntMat.hnf augOrd
                          val hOrd = IntMat.fromCols (Vector.tabulate (d, fn j =>
                            Vector.tabulate (d, fn i => IntMat.sub (hOrdFull, i, j))))
                          val detOrd = IntInf.abs (IntMat.det hOrd)
                        in
                          if IntInf.>= (detOrd, powInf (p, d)) then NONE
                          else
                            let
                              val transRat = RatMat.scale (Rational.make (oneI, p), RatMat.fromIntMat hOrd)
                            in
                              case tablesInSubBasis (curTables, transRat) of
                                SOME newTabs => SOME (RatMat.mul (curBasis, transRat), newTabs)
                              | NONE => NONE
                            end
                        end
                    end
                in
                  case checkMultiplier false of
                    SOME res => SOME res
                  | NONE => checkMultiplier true
                end
            end
        in
          case (if jCols > 0 then tryEnlargeByIdeal jp else NONE) of
            SOME (nb, nt) => enlargeAtP (p, nb, nt)
          | NONE =>
              let
                val (qp, projQ) = if jCols = 0 then (ap, RatMat.identity d) else quotient (ap, jp)
                val (_, decQ) = simpleDec qp
              in
                case decQ of
                  [(_, _)] => (curBasis, curTables, localIdxOfDec decQ)
                | _ =>
                    let
                      val projQFp = ratMatToFpMat ("AssocAlg.maximalOrderQ", p, projQ)
                      fun tryPieces [] = (curBasis, curTables, localIdxOfDec decQ)
                        | tryPieces ((_, projF) :: restP) =
                            let
                              val pFFp = ratMatToFpMat ("AssocAlg.maximalOrderQ", p, projF)
                              val fullP = MatCtx.mul rCtx (pFFp, projQFp)
                              val (kIdeal, kCols) = kerSafe fctx (Vector.length fullP, d, fullP)
                              val kRat = fpMatToRatMat (p, d, kCols, kIdeal)
                            in
                              case tryEnlargeByIdeal kRat of
                                SOME (nb, nt) => enlargeAtP (p, nb, nt)
                              | NONE => tryPieces restP
                            end
                    in
                      tryPieces decQ
                    end
              end
        end
      fun loopPrimes ([], curB, curT, ramAcc) =
            let val finalDisc = IntInf.abs (IntMat.det (traceGramInt curT)) in
              {qBasis = curB, intTables = curT, disc = finalDisc, ramCenters = List.rev ramAcc}
            end
        | loopPrimes (p :: ps, curB, curT, ramAcc) =
            let
              val (nb, nt, ep) = enlargeAtP (p, curB, curT)
              val ramAcc' = if ep > 1 then (p, ep) :: ramAcc else ramAcc
            in
              loopPrimes (ps, nb, nt, ramAcc')
            end
    in
      loopPrimes (primeFactors, initBasis, initIntTables, [])
    end

  datatype q_split =
      QSplitMatrix of {zAlg : t, incZ : RatMat.t, k : int, rho : RatMat.t}
    | QSplitDivBlock of {n : int, divAlg : t, rhoDiv : RatMat.t}
    | QDivision

  fun splitSimpleQ (sAlg : t) : q_split =
    let
      val d = #dim sAlg
      val fctx = RingCtx.ratFieldCtx
      val rCtx = #ring fctx
      val (zAlg, incZ) = center sAlg
      val c = #dim zAlg
      fun isqrt n =
        let fun go r = if r * r >= n then r else go (r + 1) in go 1 end
      val m = isqrt (d div c)
    in
      if m = 1 then QDivision
      else
        let
          val sTables = Vector.map ratMatToQMat (#mulTable sAlg)
          val incZQ = ratMatToQMat incZ
          val zCols = matCols (d, incZQ)
          fun spinVecQ (v : Rational.t vector) : Rational.t MatCtx.mat * int =
            let
              val prodCols = Vector.tabulate (d, fn i => matVecMulCtx fctx (Vector.sub (sTables, i), v))
            in
              imageSafe fctx (d, d, colsToMat (d, prodCols))
            end
          fun checkZeroDivElt (x : elt) : Rational.t vector option =
            let
              val lx = ratMatToQMat (toMatrix (sAlg, x, false))
              val rk = MatCtx.rank fctx lx
            in
              if rk > 0 andalso rk < d then
                let val (kMat, kCols) = kerSafe fctx (d, d, lx) in
                  if kCols > 0 then SOME (Vector.tabulate (d, fn i => Vector.sub (Vector.sub (kMat, i), 0)))
                  else NONE
                end
              else if rk = 0 then NONE
              else
                let
                  val mp = minPolyElt (sAlg, x)
                  val (_, fcs) = PolyFactor.factorRatPoly mp
                in
                  case fcs of
                    [] => NONE
                  | [(f1, mult)] =>
                      if mult <= 1 then NONE
                      else
                        let
                          val z = polEval (sAlg, f1, x)
                          val lz = ratMatToQMat (toMatrix (sAlg, z, false))
                          val (kMat, kCols) = kerSafe fctx (d, d, lz)
                        in
                          if kCols > 0 then SOME (Vector.tabulate (d, fn i => Vector.sub (Vector.sub (kMat, i), 0)))
                          else NONE
                        end
                  | (f1, _) :: _ =>
                      let
                        val z = polEval (sAlg, f1, x)
                        val lz = ratMatToQMat (toMatrix (sAlg, z, false))
                        val (kMat, kCols) = kerSafe fctx (d, d, lz)
                      in
                        if kCols > 0 then SOME (Vector.tabulate (d, fn i => Vector.sub (Vector.sub (kMat, i), 0)))
                        else NONE
                      end
                end
            end
          fun scanList [] = NONE
            | scanList (x :: xs) =
                case checkZeroDivElt x of
                  SOME v => SOME v
                | NONE => scanList xs
          val basisVecs = List.tabulate (d, fn i =>
            Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)))
          val pairCands = List.concat (List.tabulate (d, fn i =>
            List.concat (List.tabulate (d - i - 1, fn jOff =>
              let
                val j = i + 1 + jOff
                val ei = List.nth (basisVecs, i)
                val ej = List.nth (basisVecs, j)
              in
                [add (sAlg, ei, ej), sub (sAlg, ei, ej)]
              end))))
          fun findKernelVectorViaOrder () : Rational.t vector option =
            let
              val {qBasis, intTables, disc, ramCenters} = maximalOrderQ sAlg
              fun lcmList [] = 1
                | lcmList ((_, ep) :: rs) =
                    let
                      fun gcdI (a, b) = if b = 0 then a else gcdI (b, a mod b)
                      val r = lcmList rs
                    in
                      (ep * r) div gcdI (ep, r)
                    end
            in
              if (c = 1 orelse m mod 2 = 1 orelse m mod 4 = 0) andalso lcmList ramCenters = m then NONE
              else
                let
                  val gramO = IntMat.fromRows (Vector.tabulate (d, fn i =>
                    let val mi = Vector.sub (intTables, i) in
                      Vector.tabulate (d, fn j =>
                        let
                          val mj = Vector.sub (intTables, j)
                          fun sumUV (u, v, acc) =
                            if u >= d then acc
                            else if v >= d then sumUV (u + 1, 0, acc)
                            else sumUV (u, v + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (mi, u, v), IntMat.sub (mj, u, v))))
                        in
                          sumUV (0, 0, zeroI)
                        end)
                    end))
                  val delta34 = Rational.make (threeI, IntInf.fromInt 4)
                  val uMat = Lattice.lllGram {delta = delta34} gramO
                  val uRat = RatMat.fromIntMat uMat
                  val lllQBasis = RatMat.mul (qBasis, uRat)
                  val lllCols = List.tabulate (d, fn j =>
                    Elt (Vector.tabulate (d, fn i => RatMat.sub (lllQBasis, i, j))))
                  val lllPairs = List.concat (List.tabulate (d, fn i =>
                    List.concat (List.tabulate (d - i - 1, fn jOff =>
                      let
                        val j = i + 1 + jOff
                        val bi = List.nth (lllCols, i)
                        val bj = List.nth (lllCols, j)
                      in
                        [add (sAlg, bi, bj), sub (sAlg, bi, bj)]
                      end))))
                in
                  case scanList (lllCols @ lllPairs) of
                    SOME v => SOME v
                  | NONE =>
                      (* Mod-p ideal lifting + LLL *)
                      let
                        val invU = valOf (RatMat.invOpt uRat)
                        val lllTables = Vector.tabulate (d, fn j =>
                          let
                            val cj = Vector.tabulate (d, fn i => RatMat.sub (uRat, i, j))
                            val lMat = RatMat.fromRows (Vector.tabulate (d, fn r =>
                              Vector.tabulate (d, fn col =>
                                let
                                  fun sI (i, acc) =
                                    if i >= d then acc
                                    else sI (i + 1, Rational.+ (acc, Rational.* (Vector.sub (cj, i),
                                           Rational.fromIntInf (IntMat.sub (Vector.sub (intTables, i), r, col)))))
                                in
                                  sI (0, Rational.zero)
                                end)))
                            val (im, _) = RatMat.clearDenom (RatMat.mul (invU, RatMat.mul (lMat, uRat)))
                          in
                            im
                          end)
                        val gramLll = IntMat.mul (IntMat.transpose uMat, IntMat.mul (gramO, uMat))
                        fun tryPrimeLoop (pCand : IntInf.int, triesLeft : int) : Rational.t vector option =
                          if triesLeft <= 0 then NONE
                          else if IntInf.rem (disc, pCand) = zeroI then
                            tryPrimeLoop (Prime.nextPrime (IntInf.+ (pCand, oneI)), triesLeft)
                          else
                            let
                              val ap = tableInit (Vector.map (fn mt =>
                                RatMat.fromRows (Vector.tabulate (d, fn r =>
                                  Vector.tabulate (d, fn col => fpToRat (modPos (IntMat.sub (mt, r, col), pCand)))))) lllTables,
                                SOME pCand)
                              val (_, decP) = simpleDecWithLifts ap
                              fun firstSplit [] = NONE
                                | firstSplit ((facP, _, liftP) :: restF) =
                                    let
                                      val fP = #dim (#1 (center facP))
                                      val kP = isqrt (#dim facP div fP)
                                    in
                                      if kP <= 1 then firstSplit restF
                                      else
                                        let
                                          val {rho, ...} = splitSimpleFp facP
                                          val fctxP = mkFpFieldCtx pCand
                                          val rCtxP = #ring fctxP
                                          val invRho = valOf (MatCtx.invOpt fctxP rho)
                                          val liftFp = ratMatToFpMat ("AssocAlg.splitSimpleQ", pCand, liftP)
                                          val targetDimP = kP * fP
                                          (* First column of M_k(F_q) has first targetDimP basis vectors *)
                                          val vColsFp = Vector.tabulate (targetDimP, fn j =>
                                            matVecMulCtx fctxP (liftFp, Vector.tabulate (#dim facP, fn i =>
                                              Vector.sub (Vector.sub (invRho, i), j))))
                                          val augL = IntMat.fromCols (Vector.concat [
                                            vColsFp,
                                            Vector.tabulate (d, fn j => Vector.tabulate (d, fn i => if i = j then pCand else zeroI))
                                          ])
                                          val lvFull = IntMat.hnf augL
                                          val lvMat = IntMat.fromCols (Vector.tabulate (d, fn j =>
                                            Vector.tabulate (d, fn i => IntMat.sub (lvFull, i, j))))
                                          val gV = IntMat.mul (IntMat.transpose lvMat, IntMat.mul (gramLll, lvMat))
                                          val uv = Lattice.lllGram {delta = delta34} gV
                                          val shortInLll = IntMat.mul (lvMat, uv)
                                          val shortRat = RatMat.mul (lllQBasis, RatMat.fromIntMat shortInLll)
                                          val shortElts = List.tabulate (d, fn j =>
                                            Elt (Vector.tabulate (d, fn i => RatMat.sub (shortRat, i, j))))
                                        in
                                          case scanList shortElts of
                                            SOME v => SOME v
                                          | NONE => firstSplit restF
                                        end
                                    end
                            in
                              case firstSplit decP of
                                SOME v => SOME v
                              | NONE => tryPrimeLoop (Prime.nextPrime (IntInf.* (pCand, twoI)), triesLeft - 1)
                            end
                      in
                        tryPrimeLoop (Prime.nextPrime (IntInf.fromInt (Int.max (m + 3, 1009))), 5)
                      end
                end
            end
          val firstKerOpt =
            case scanList (basisVecs @ pairCands) of
              SOME v => SOME v
            | NONE => findKernelVectorViaOrder ()
        in
          case firstKerOpt of
            NONE => QDivision
          | SOME v0 =>
              let
                (* Recursively split left sAlg-module W down to a minimal left ideal *)
                fun findMinIdealQ (wMat : Rational.t MatCtx.mat, wDim : int, rng : Random.gen, tries : int)
                      : Rational.t MatCtx.mat * int =
                  if wDim = m * c then (wMat, wDim)
                  else
                    let
                      val wCols = matCols (d, wMat)
                      val (xElt, rng') =
                        if tries < d then
                          (Elt (Vector.tabulate (d, fn i => if i = tries then Rational.one else Rational.zero)), rng)
                        else random (rng, sAlg, IntInf.fromInt 4)
                      val lx = ratMatToQMat (toMatrix (sAlg, xElt, false))
                      val xOnW =
                        case MatCtx.inverseImage fctx (wMat, MatCtx.mul rCtx (lx, wMat)) of
                          SOME mat => mat
                        | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "ideal restriction failed")
                      val mp = RatPoly.fromCoeffs (MatCtx.minPoly fctx xOnW)
                      val (_, fcs) = PolyFactor.factorRatPoly mp
                      fun tryFcs [] = NONE
                        | tryFcs ((gPoly, _) :: restF) =
                            let
                              val degG = RatPoly.degree gPoly
                              fun evalMat (j, acc) =
                                if j < 0 then acc
                                else
                                  let
                                    val cj = RatPoly.coeff (gPoly, j)
                                    val term = scaleMatCtx fctx (cj, idMatCtx fctx wDim)
                                  in
                                    if j = degG then evalMat (j - 1, term)
                                    else evalMat (j - 1, MatCtx.add rCtx (MatCtx.mul rCtx (acc, xOnW), term))
                                  end
                              val gMat = evalMat (degG, zeroMatCtx fctx (wDim, wDim))
                              val (kMat, kCols) = kerSafe fctx (wDim, wDim, gMat)
                              val kVecs = matCols (wDim, kMat)
                              fun tryK j =
                                if j >= kCols then tryFcs restF
                                else
                                  let
                                    val vInS = matVecMulCtx fctx (wMat, Vector.sub (kVecs, j))
                                    val (spMat, spDim) = spinVecQ vInS
                                  in
                                    if spDim > 0 andalso spDim < wDim then SOME (spMat, spDim)
                                    else tryK (j + 1)
                                  end
                            in
                              tryK 0
                            end
                    in
                      case tryFcs fcs of
                        SOME (nw, nd) => findMinIdealQ (nw, nd, rng', tries + 1)
                      | NONE =>
                          if tries < d + 8 then findMinIdealQ (wMat, wDim, rng', tries + 1)
                          else
                            (* Compute End_S(W) *)
                            let
                              val v0w = Vector.sub (wCols, 0)
                              val (spMat0, spDim0) = spinVecQ v0w
                            in
                              if spDim0 < wDim then findMinIdealQ (spMat0, spDim0, rng', tries + 1)
                              else
                                let
                                  val actW = List.tabulate (d, fn i =>
                                    case MatCtx.inverseImage fctx (wMat, MatCtx.mul rCtx (Vector.sub (sTables, i), wMat)) of
                                      SOME mat => mat
                                    | NONE => zeroMatCtx fctx (wDim, wDim))
                                  fun buildEqs ([], curBasis, curDim) = (curBasis, curDim)
                                    | buildEqs (aMat :: restA, curBasis, curDim) =
                                        if curDim <= c then (curBasis, curDim)
                                        else
                                          let
                                            val eqMat = Vector.tabulate (wDim * wDim, fn idx =>
                                              let
                                                val r = idx div wDim
                                                val cIdx = idx mod wDim
                                              in
                                                Vector.tabulate (wDim * wDim, fn varIdx =>
                                                  let
                                                    val vr = varIdx div wDim
                                                    val vc = varIdx mod wDim
                                                    val t1 = if vc = cIdx then Vector.sub (Vector.sub (aMat, r), vr) else Rational.zero
                                                    val t2 = if vr = r then Vector.sub (Vector.sub (aMat, vc), cIdx) else Rational.zero
                                                  in
                                                    Rational.- (t1, t2)
                                                  end)
                                              end)
                                            val sys = MatCtx.mul rCtx (eqMat, curBasis)
                                            val (kMat, kCols) = kerSafe fctx (wDim * wDim, curDim, sys)
                                          in
                                            buildEqs (restA, MatCtx.mul rCtx (curBasis, kMat), kCols)
                                          end
                                  val (endBasis, endDim) = buildEqs (actW, idMatCtx fctx (wDim * wDim), wDim * wDim)
                                  val endCols = matCols (wDim * wDim, endBasis)
                                  fun vecToEndMat pv =
                                    Vector.tabulate (wDim, fn r =>
                                      Vector.tabulate (wDim, fn cIdx => Vector.sub (pv, r * wDim + cIdx)))
                                  fun tryEndMat pMat =
                                    let val rk = MatCtx.rank fctx pMat in
                                      if rk > 0 andalso rk < wDim then
                                        let val (imP, imDim) = imageSafe fctx (wDim, wDim, pMat) in
                                          SOME (MatCtx.mul rCtx (wMat, imP), imDim)
                                        end
                                      else
                                        let
                                          val cpP = RatPoly.fromCoeffs (MatCtx.charPoly fctx pMat)
                                          val (_, pfcs) = PolyFactor.factorRatPoly cpP
                                          fun tryFcsEnd [] = NONE
                                            | tryFcsEnd ((gP, _) :: restF) =
                                                let
                                                  val dg = RatPoly.degree gP
                                                  fun evalG (j, acc) =
                                                    if j < 0 then acc
                                                    else
                                                      let val term = scaleMatCtx fctx (RatPoly.coeff (gP, j), idMatCtx fctx wDim) in
                                                        if j = dg then evalG (j - 1, term)
                                                        else evalG (j - 1, MatCtx.add rCtx (MatCtx.mul rCtx (acc, pMat), term))
                                                      end
                                                  val gpMat = evalG (dg, zeroMatCtx fctx (wDim, wDim))
                                                  val rkg = MatCtx.rank fctx gpMat
                                                in
                                                  if rkg > 0 andalso rkg < wDim then
                                                    let val (imG, imDim) = imageSafe fctx (wDim, wDim, gpMat) in
                                                      SOME (MatCtx.mul rCtx (wMat, imG), imDim)
                                                    end
                                                  else tryFcsEnd restF
                                                end
                                        in
                                          tryFcsEnd pfcs
                                        end
                                    end
                                  fun pickRandEndQ (gRng : Random.gen, left : int) =
                                    if left <= 0 then (wMat, wDim)
                                    else
                                      let
                                        fun buildCombo (j, accMat, curRng) =
                                          if j >= endDim then (accMat, curRng)
                                          else
                                            let
                                              val (cjInt, nextRng) = Random.int (~3, 3) curRng
                                              val pj = scaleMatCtx fctx (Rational.fromInt cjInt, vecToEndMat (Vector.sub (endCols, j)))
                                            in
                                              buildCombo (j + 1, MatCtx.add rCtx (accMat, pj), nextRng)
                                            end
                                        val (combo, nextRng) = buildCombo (0, zeroMatCtx fctx (wDim, wDim), gRng)
                                      in
                                        case tryEndMat combo of
                                          SOME (nw, nd) => findMinIdealQ (nw, nd, nextRng, tries + 1)
                                        | NONE => pickRandEndQ (nextRng, left - 1)
                                      end
                                  fun pickPairsQ (i, j) =
                                    if i >= endDim then pickRandEndQ (Random.fromSeed 0w211, 24)
                                    else if j >= endDim then pickPairsQ (i + 1, i + 2)
                                    else
                                      let
                                        val pi = vecToEndMat (Vector.sub (endCols, i))
                                        val pj = vecToEndMat (Vector.sub (endCols, j))
                                        val sumM = MatCtx.add rCtx (pi, pj)
                                        val commM = subMatCtx fctx (MatCtx.mul rCtx (pi, pj), MatCtx.mul rCtx (pj, pi))
                                      in
                                        case tryEndMat sumM of
                                          SOME (nw, nd) => findMinIdealQ (nw, nd, rng', tries + 1)
                                        | NONE =>
                                            case tryEndMat commM of
                                              SOME (nw, nd) => findMinIdealQ (nw, nd, rng', tries + 1)
                                            | NONE => pickPairsQ (i, j + 1)
                                      end
                                  fun scanEnd i =
                                    if i >= endDim then pickPairsQ (0, 1)
                                    else
                                      case tryEndMat (vecToEndMat (Vector.sub (endCols, i))) of
                                        SOME (nw, nd) => findMinIdealQ (nw, nd, rng', tries + 1)
                                      | NONE => scanEnd (i + 1)
                                in
                                  scanEnd 0
                                end
                            end
                    end
                val (initW, initWDim) = spinVecQ v0
                val (minW, minWDim) = findMinIdealQ (initW, initWDim, Random.fromSeed 0w313, 0)
              in
                if minWDim = m * c then
                  let
                    val minWCols = matCols (d, minW)
                    fun pickZBasis (idx, zBasisRev, spanMat, spanCols) =
                      if List.length zBasisRev >= m then (List.rev zBasisRev, spanMat)
                      else if idx >= minWDim then
                        MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "Z-basis extraction failed")
                      else
                        let val cand = Vector.sub (minWCols, idx) in
                          if spanCols > 0 andalso Option.isSome (MatCtx.inverseImage fctx (spanMat, vecToColMat cand)) then
                            pickZBasis (idx + 1, zBasisRev, spanMat, spanCols)
                          else
                            let
                              val newZCols = List.tabulate (c, fn a =>
                                let
                                  val za = Elt (Vector.sub (zCols, a))
                                  val Elt prod = mul (sAlg, za, Elt cand)
                                in
                                  prod
                                end)
                              val allCols =
                                if spanCols = 0 then Vector.fromList newZCols
                                else Vector.concat [matCols (d, spanMat), Vector.fromList newZCols]
                            in
                              pickZBasis (idx + 1, cand :: zBasisRev, colsToMat (d, allCols), spanCols + c)
                            end
                        end
                    val (wBasis, wFullMat) = pickZBasis (0, [], zeroMatCtx fctx (d, 0), 0)
                    val wBasisVec = Vector.fromList wBasis
                    val rhoCols = Vector.tabulate (d, fn i =>
                      let
                        val si = Vector.sub (sTables, i)
                        val rhs = colsToMat (d, Vector.tabulate (m, fn b => matVecMulCtx fctx (si, Vector.sub (wBasisVec, b))))
                      in
                        case MatCtx.inverseImage fctx (wFullMat, rhs) of
                          NONE => MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "matrix representation solve failed")
                        | SOME mat =>
                            Vector.tabulate (d, fn idx =>
                              let
                                val colIdx = idx div minWDim
                                val rowIdx = idx mod minWDim
                              in
                                Vector.sub (Vector.sub (mat, rowIdx), colIdx)
                              end)
                      end)
                  in
                    QSplitMatrix {zAlg = zAlg, incZ = incZ, k = m, rho = qMatToRatMat (d, d, colsToMat (d, rhoCols))}
                  end
                else
                  (* minWDim = r * m * c with n = (d div minWDim) >= 2: End_S(minW)^op is division algebra D *)
                  let
                    val nBlocks = d div minWDim
                    val actW = List.tabulate (d, fn i =>
                      case MatCtx.inverseImage fctx (minW, MatCtx.mul rCtx (Vector.sub (sTables, i), minW)) of
                        SOME mat => mat
                      | NONE => zeroMatCtx fctx (minWDim, minWDim))
                    fun buildEqs ([], curBasis, curDim) = (curBasis, curDim)
                      | buildEqs (aMat :: restA, curBasis, curDim) =
                          if curDim <= c then (curBasis, curDim)
                          else
                            let
                              val eqMat = Vector.tabulate (minWDim * minWDim, fn idx =>
                                let
                                  val r = idx div minWDim
                                  val cIdx = idx mod minWDim
                                in
                                  Vector.tabulate (minWDim * minWDim, fn varIdx =>
                                    let
                                      val vr = varIdx div minWDim
                                      val vc = varIdx mod minWDim
                                      val t1 = if vc = cIdx then Vector.sub (Vector.sub (aMat, r), vr) else Rational.zero
                                      val t2 = if vr = r then Vector.sub (Vector.sub (aMat, vc), cIdx) else Rational.zero
                                    in
                                      Rational.- (t1, t2)
                                    end)
                                end)
                              val sys = MatCtx.mul rCtx (eqMat, curBasis)
                              val (kMat, kCols) = kerSafe fctx (minWDim * minWDim, curDim, sys)
                            in
                              buildEqs (restA, MatCtx.mul rCtx (curBasis, kMat), kCols)
                            end
                    val (endBasis, endDim) = buildEqs (actW, idMatCtx fctx (minWDim * minWDim), minWDim * minWDim)
                    val endColsVec = matCols (minWDim * minWDim, endBasis)
                    val idEndVec = Vector.tabulate (minWDim * minWDim, fn idx =>
                      if idx div minWDim = idx mod minWDim then Rational.one else Rational.zero)
                    val (dBasisMat, dDim) = basisWithFirst fctx (minWDim * minWDim, idEndVec, endBasis, endDim)
                    val dCols = matCols (minWDim * minWDim, dBasisMat)
                    fun vecToM pv =
                      Vector.tabulate (minWDim, fn r =>
                        Vector.tabulate (minWDim, fn cIdx => Vector.sub (pv, r * minWDim + cIdx)))
                    fun mToVec mat =
                      Vector.tabulate (minWDim * minWDim, fn idx =>
                        Vector.sub (Vector.sub (mat, idx div minWDim), idx mod minWDim))
                    (* D = End_S(minW)^op: e_i * e_j in D is M_j * M_i *)
                    val dTables = Vector.tabulate (dDim, fn i =>
                      let
                        val mi = vecToM (Vector.sub (dCols, i))
                        val prodCols = Vector.tabulate (dDim, fn j =>
                          let
                            val mj = vecToM (Vector.sub (dCols, j))
                            val prod = mToVec (MatCtx.mul rCtx (mj, mi))
                          in
                            prod
                          end)
                      in
                        case MatCtx.inverseImage fctx (dBasisMat, colsToMat (minWDim * minWDim, prodCols)) of
                          SOME sol => qMatToRatMat (dDim, dDim, sol)
                        | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "endomorphism algebra table failed")
                      end)
                    val divAlg = tableInit (dTables, NONE)
                    val minWCols = matCols (d, minW)
                    fun pickDBasis (idx, dBasisRev, spanMat, spanCols) =
                      if List.length dBasisRev >= nBlocks then (List.rev dBasisRev, spanMat)
                      else if idx >= minWDim then
                        MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "D-basis extraction failed")
                      else
                        let val cand = Vector.sub (minWCols, idx) in
                          if spanCols > 0 andalso Option.isSome (MatCtx.inverseImage fctx (spanMat, vecToColMat cand)) then
                            pickDBasis (idx + 1, dBasisRev, spanMat, spanCols)
                          else
                            let
                              val candWCoords = colMatToVec (minWDim, valOf (MatCtx.inverseImage fctx (minW, vecToColMat cand)))
                              val newDCols = List.tabulate (dDim, fn u =>
                                let
                                  val dMat = vecToM (Vector.sub (dCols, u))
                                in
                                  matVecMulCtx fctx (minW, matVecMulCtx fctx (dMat, candWCoords))
                                end)
                              val allCols =
                                if spanCols = 0 then Vector.fromList newDCols
                                else Vector.concat [matCols (d, spanMat), Vector.fromList newDCols]
                            in
                              pickDBasis (idx + 1, cand :: dBasisRev, colsToMat (d, allCols), spanCols + dDim)
                            end
                        end
                    val (wBasis, wFullMat) = pickDBasis (0, [], zeroMatCtx fctx (d, 0), 0)
                    val wBasisVec = Vector.fromList wBasis
                    val rhoCols = Vector.tabulate (d, fn i =>
                      let
                        val si = Vector.sub (sTables, i)
                        val rhs = colsToMat (d, Vector.tabulate (nBlocks, fn b => matVecMulCtx fctx (si, Vector.sub (wBasisVec, b))))
                      in
                        case MatCtx.inverseImage fctx (wFullMat, rhs) of
                          NONE => MathError.raiseError (MathError.Singular, "AssocAlg.splitSimpleQ", "div-block matrix solve failed")
                        | SOME mat =>
                            Vector.tabulate (d, fn idx =>
                              let
                                val colIdx = idx div minWDim
                                val rowIdx = idx mod minWDim
                              in
                                Vector.sub (Vector.sub (mat, rowIdx), colIdx)
                              end)
                      end)
                    val _ = endColsVec
                  in
                    QSplitDivBlock {n = nBlocks, divAlg = divAlg, rhoDiv = qMatToRatMat (d, d, colsToMat (d, rhoCols))}
                  end
              end
        end
    end

  (* ---- Relative quaternion algebras over number field Z (c > 1, d = 4*c) ---- *)

  fun quaternionNormalFormZ (sAlg : t) : {
        zAlg : t,
        incZ : RatMat.t,
        zGen : elt,
        zPoly : RatPoly.t,
        nf : Nf.t,
        thetaScale : IntInf.int,
        a : Nf.elt,
        b : Nf.elt,
        aCoordsZ : Rational.t vector,
        bCoordsZ : Rational.t vector,
        iElt : elt,
        jElt : elt,
        kElt : elt
      } option =
    let
      val d = #dim sAlg
      val (zAlg, incZ) = center sAlg
      val c = #dim zAlg
    in
      if #char sAlg <> zeroI orelse d <> 4 * c orelse c <= 1 then NONE
      else
        let
          val fctx = RingCtx.ratFieldCtx
          val rCtx = #ring fctx
          val (zGenInZ, zPoly) = fieldFindGenQ zAlg
          val Elt zGenZVec = zGenInZ
          val zGenVec = matVecMulCtx fctx (ratMatToQMat incZ, zGenZVec)
          val zGen = Elt zGenVec
          (* Build monic integer polynomial for theta = D * zGen *)
          val zPolyCs = RatPoly.toCoeffs zPoly
          val denScale = Vector.foldl (fn (r, acc) => Rational.lcm (acc, Rational.den r)) oneI zPolyCs
          val intCoeffs = Vector.tabulate (c + 1, fn k =>
            let
              val ck = RatPoly.coeff (zPoly, k)
              val powD = powInf (denScale, c - k)
            in
              Rational.num (Rational.* (ck, Rational.fromIntInf powD))
            end)
          val intPoly = IntPoly.fromCoeffs intCoeffs
          val nf = Nf.init {poly = intPoly, prec = 128, partialMaxOrder = false}
          (* Pick Z-basis [1, b1, b2, b3] of sAlg *)
          val incZQ = ratMatToQMat incZ
          val zCols = matCols (d, incZQ)
          fun buildZBasis (idx, bsRev, spanMat, spanCols) =
            if List.length bsRev >= 4 then (List.rev bsRev, spanMat)
            else if idx >= d then
              MathError.raiseError (MathError.Singular, "AssocAlg.quaternionNormalFormZ", "Z-basis failed")
            else
              let val ei = Vector.tabulate (d, fn k => if k = idx then Rational.one else Rational.zero) in
                if Option.isSome (MatCtx.inverseImage fctx (spanMat, vecToColMat ei)) then
                  buildZBasis (idx + 1, bsRev, spanMat, spanCols)
                else
                  let
                    val newCols = List.tabulate (c, fn a =>
                      let val Elt prod = mul (sAlg, Elt (Vector.sub (zCols, a)), Elt ei) in prod end)
                    val allCols = Vector.concat [matCols (d, spanMat), Vector.fromList newCols]
                  in
                    buildZBasis (idx + 1, Elt ei :: bsRev, colsToMat (d, allCols), spanCols + c)
                  end
              end
          val (zBasisElts, zFullMat) = buildZBasis (0, [Elt (#one sAlg)], incZQ, c)
          (* Trace-0 elements in sAlg over Z: Tr(L_x) = 2 * Tr_{Z/Q}(Tr_{S/Z}(x)), or directly Z-trace *)
          val zRingCtx = RingCtx.polyQuotientRing RingCtx.ratFieldCtx (zPolyCs, "s")
          val zFieldCtx : Rational.t vector RingCtx.field_ctx = {
            ring = zRingCtx,
            inv = fn v =>
              let
                val {u, ...} = RatPoly.gcdExt (RatPoly.fromCoeffs v, zPoly)
                val (_, rem) = RatPoly.divRem (u, zPoly)
              in
                Vector.tabulate (c, fn i => RatPoly.coeff (rem, i))
              end,
            divF = fn (a, b) =>
              let
                val {u, ...} = RatPoly.gcdExt (RatPoly.fromCoeffs b, zPoly)
                val (_, rem) = RatPoly.divRem (RatPoly.mul (RatPoly.fromCoeffs a, u), zPoly)
              in
                Vector.tabulate (c, fn i => RatPoly.coeff (rem, i))
              end,
            fromRational = fn r => Vector.tabulate (c, fn i => if i = 0 then r else Rational.zero)
          }
          fun elemToZGenBasis (x : elt) : Rational.t vector =
            let
              fun go (cur, j, colsRev) =
                if j >= c then
                  let val mat = colsToMat (d, Vector.fromList (List.rev colsRev)) in
                    case MatCtx.inverseImage fctx (mat, vecToColMat (#1 (let val Elt v = x in (v, ()) end))) of
                      SOME sol => colMatToVec (c, sol)
                    | NONE => Vector.tabulate (c, fn _ => Rational.zero)
                  end
                else
                  let val Elt cv = cur in
                    go (mul (sAlg, cur, zGen), j + 1, cv :: colsRev)
                  end
            in
              go (Elt (#one sAlg), 0, [])
            end
          val zGenPowMat =
            let
              fun go (cur, j, colsRev) =
                if j >= c then colsToMat (d, Vector.fromList (List.rev colsRev))
                else
                  let val Elt cv = cur in
                    go (mul (sAlg, cur, zGen), j + 1, cv :: colsRev)
                  end
            in
              go (Elt (#one sAlg), 0, [])
            end
          fun inZToS (v : Rational.t vector) : elt =
            Elt (matVecMulCtx fctx (zGenPowMat, v))
          fun zBasisCoords (x : elt) : Rational.t vector vector =
            let
              val Elt xv = x
              val raw =
                case MatCtx.inverseImage fctx (zFullMat, vecToColMat xv) of
                  SOME sol => colMatToVec (d, sol)
                | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.quaternionNormalFormZ", "coord solve failed")
              (* Convert each c-chunk from incZ basis to zGen power basis *)
              val zToGenPow =
                case MatCtx.inverseImage fctx (zGenPowMat, incZQ) of
                  SOME mat => mat
                | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.quaternionNormalFormZ", "zGen map failed")
            in
              Vector.tabulate (4, fn blk =>
                let val chunk = Vector.tabulate (c, fn i => Vector.sub (raw, blk * c + i)) in
                  matVecMulCtx fctx (zToGenPow, chunk)
                end)
            end
          val _ = (zBasisElts, elemToZGenBasis, zFieldCtx)
          (* Pure trace-0 over Z: x in S has Tr_{S/Z}(x) = 0 iff Tr(L_{z_a * x}) = 0 for all a = 0..c-1 *)
          val basisS = List.tabulate (d, fn j =>
            Elt (Vector.tabulate (d, fn k => if k = j then Rational.one else Rational.zero)))
          val trEqs = Vector.tabulate (c, fn a =>
            let val za = Elt (Vector.sub (zCols, a)) in
              Vector.tabulate (d, fn j => trace (sAlg, mul (sAlg, za, List.nth (basisS, j))))
            end)
          val (v0Mat, v0Cols) = kerSafe fctx (c, d, trEqs)
        in
          if v0Cols < 3 * c then NONE
          else
            let
              val v0Vecs = matCols (d, v0Mat)
              fun extractZIfInZ (Elt xv) : Rational.t vector option =
                case MatCtx.inverseImage fctx (zGenPowMat, vecToColMat xv) of
                  SOME sol => SOME (colMatToVec (c, sol))
                | NONE => NONE
              val pCands =
                let
                  val singles = List.tabulate (v0Cols, fn idx => Elt (Vector.sub (v0Vecs, idx)))
                  val v0First = Elt (Vector.sub (v0Vecs, 0))
                  val sums = List.tabulate (v0Cols - 1, fn off =>
                    add (sAlg, v0First, Elt (Vector.sub (v0Vecs, off + 1))))
                in
                  singles @ sums
                end
              fun isZeroZ v =
                Vector.foldl (fn (r, ok) => ok andalso Rational.isZero r) true v
              fun findI [] = NONE
                | findI (cand :: rest) =
                    case extractZIfInZ (sqr (sAlg, cand)) of
                      NONE => findI rest
                    | SOME aZ =>
                        if isZeroZ aZ then findI rest else SOME (cand, aZ)
            in
              case findI pCands of
                NONE => NONE
              | SOME (iElt, aZ) =>
                  let
                    val li = ratMatToQMat (toMatrix (sAlg, iElt, false))
                    val ri = ratMatToQMat (toMatrix (sAlg, iElt, true))
                    val antiSys = MatCtx.add rCtx (li, ri)
                    val (antiKer, antiCols) = kerSafe fctx (d, d, antiSys)
                  in
                    if antiCols < 2 * c then NONE
                    else
                      let
                        val aCols = matCols (d, antiKer)
                        val jCands =
                          let
                            val singles = List.tabulate (antiCols, fn idx => Elt (Vector.sub (aCols, idx)))
                            val aFirst = Elt (Vector.sub (aCols, 0))
                            val sums = List.tabulate (antiCols - 1, fn off =>
                              add (sAlg, aFirst, Elt (Vector.sub (aCols, off + 1))))
                          in
                            singles @ sums
                          end
                        fun findJ [] = NONE
                          | findJ (cand :: rest) =
                              case extractZIfInZ (sqr (sAlg, cand)) of
                                NONE => findJ rest
                              | SOME bZ =>
                                  if isZeroZ bZ then findJ rest else SOME (cand, bZ)
                        val _ = (zBasisCoords, inZToS)
                      in
                        case findJ jCands of
                          NONE => NONE
                        | SOME (jElt, bZ) =>
                            let
                              val kElt = mul (sAlg, iElt, jElt)
                              fun zVecToNf (v : Rational.t vector) : Nf.elt =
                                let
                                  (* P(zGen) = 0, theta = denScale * zGen => zGen^k = (theta / denScale)^k *)
                                  val scaledPoly = RatPoly.fromCoeffs (Vector.tabulate (c, fn k =>
                                    Rational./ (Vector.sub (v, k), Rational.fromIntInf (powInf (denScale, k)))))
                                in
                                  Nf.algToBasis (nf, scaledPoly)
                                end
                            in
                              SOME {
                                zAlg = zAlg,
                                incZ = incZ,
                                zGen = zGen,
                                zPoly = zPoly,
                                nf = nf,
                                thetaScale = denScale,
                                a = zVecToNf aZ,
                                b = zVecToNf bZ,
                                aCoordsZ = aZ,
                                bCoordsZ = bZ,
                                iElt = iElt,
                                jElt = jElt,
                                kElt = kElt
                              }
                            end
                      end
                  end
            end
        end
    end

  fun ramifiedPlacesNf (nf : Nf.t, a : Nf.elt, b : Nf.elt) : int list * Nf.prime_ideal list =
    let
      val sa = Nf.eltSign (nf, a)
      val sb = Nf.eltSign (nf, b)
      val r1 = #1 (Nf.sign nf)
      fun collectReal (i, acc) =
        if i >= r1 then List.rev acc
        else if Vector.sub (sa, i) = ~1 andalso Vector.sub (sb, i) = ~1 then
          collectReal (i + 1, i :: acc)
        else collectReal (i + 1, acc)
      val realPlaces = collectReal (0, [])
      val na = Nf.eltNorm (nf, a)
      val nb = Nf.eltNorm (nf, b)
      val prodInt = IntInf.* (twoI,
        IntInf.* (IntInf.* (IntInf.abs (Rational.num na), Rational.den na),
                  IntInf.* (IntInf.abs (Rational.num nb), Rational.den nb)))
      val primes = List.map #1 (#factors (FactorInt.factorInt prodInt))
      val primeIdeals = List.concat (List.map (fn pr => Ideal.primeDec (nf, pr, NONE)) primes)
      val ramIdeals = List.filter (fn pr => Nf.hilbert (nf, a, b, SOME pr) < 0) primeIdeals
    in
      (realPlaces, ramIdeals)
    end

  fun isDivisionZ (sAlg : t) : bool =
    case quaternionNormalFormZ sAlg of
      NONE => false
    | SOME {nf, a, b, ...} =>
        let val (rPlaces, fPlaces) = ramifiedPlacesNf (nf, a, b) in
          not (null rPlaces andalso null fPlaces)
        end

  fun isDivision (al : t) : bool =
    if not (isSimple al) then false
    else
      let
        val d = #dim al
        val p = #char al
        val (zAlg, _) = center al
        val c = #dim zAlg
        fun isqrt n = let fun go r = if r * r >= n then r else go (r + 1) in go 1 end
        val m = isqrt (d div c)
      in
        if d = c then true
        else if p <> zeroI then false (* Wedderburn's little theorem: finite division ring is a field *)
        else if d = 4 andalso c = 1 then
          case quaternionNormalFormQ al of
            NONE => false
          | SOME {a, b, ...} =>
              if Rational.isZero a orelse Rational.isZero b then false
              else hilbertSymbolQ (a, b) < 0
        else if c > 1 andalso d = 4 * c then
          isDivisionZ al
        else if c = 1 orelse m mod 2 = 1 orelse m mod 4 = 0 then
          let
            val {ramCenters, ...} = maximalOrderQ al
            fun lcmList [] = 1
              | lcmList ((_, ep) :: rs) =
                  let
                    fun gcdI (a, b) = if b = 0 then a else gcdI (b, a mod b)
                    val r = lcmList rs
                  in
                    (ep * r) div gcdI (ep, r)
                  end
          in
            lcmList ramCenters = m
          end
        else
          case splitSimpleQ al of
            QDivision => true
          | _ => false
      end

  fun isoQuatZ (sAlg : t, tAlg : t) : RatMat.t option =
    case (quaternionNormalFormZ sAlg, quaternionNormalFormZ tAlg) of
      (SOME q1, SOME q2) =>
        let
          val isosZ = Nf.isIsom (#nf q1, #nf q2)
          val fctx = RingCtx.ratFieldCtx
          val rCtx = #ring fctx
          val d = #dim sAlg
          val c = #dim (#zAlg q1)
          fun evalPolyInAlg (al : t, gen : elt, poly : RatPoly.t) : elt =
            polEval (al, poly, gen)
          fun tryZIso [] = NONE
            | tryZIso (embPoly :: restIsos) =
                let
                  (* embPoly maps theta_1 -> theta_2 in K_2; zGen_1 = theta_1 / scale1 -> emb(zGen_1) in K_2 *)
                  val embZGen1InT =
                    let
                      val scaledEmb = RatPoly.scale (Rational.make (oneI, #thetaScale q1),
                        RatPoly.subst (embPoly, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x)))
                    in
                      evalPolyInAlg (tAlg, #zGen q2, scaledEmb)
                    end
                  (* Map aCoordsZ from K_1 into K_2 (both as Nf.elt and as element of tAlg) *)
                  val a1Poly = RatPoly.fromCoeffs (#aCoordsZ q1)
                  val b1Poly = RatPoly.fromCoeffs (#bCoordsZ q1)
                  val a1InTAlg = evalPolyInAlg (tAlg, embZGen1InT, a1Poly)
                  val b1InTAlg = evalPolyInAlg (tAlg, embZGen1InT, b1Poly)
                  val embZGen1NfPoly = RatPoly.scale (Rational.make (oneI, #thetaScale q1),
                    RatPoly.subst (embPoly, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x)))
                  val zGen1AsNf2 = Nf.algToBasis (#nf q2,
                    RatPoly.subst (embZGen1NfPoly, RatPoly.scale (Rational.make (oneI, #thetaScale q2), RatPoly.x)))
                  fun evalPolyNf (k : Nf.t, x : Nf.elt, p : RatPoly.t) : Nf.elt =
                    let
                      val deg = RatPoly.degree p
                      fun go (j, acc) =
                        if j < 0 then acc
                        else
                          let
                            val cj = Nf.algToBasis (k, RatPoly.const (RatPoly.coeff (p, j)))
                          in
                            if j = deg then go (j - 1, cj)
                            else go (j - 1, Nf.eltAdd (k, Nf.eltMul (k, acc, x), cj))
                          end
                    in
                      if deg < 0 then Nf.zero k else go (deg, Nf.zero k)
                    end
                  val a1Nf2 = evalPolyNf (#nf q2, zGen1AsNf2, a1Poly)
                  val b1Nf2 = evalPolyNf (#nf q2, zGen1AsNf2, b1Poly)
                  val (r1, f1) = ramifiedPlacesNf (#nf q2, a1Nf2, b1Nf2)
                  val (r2, f2) = ramifiedPlacesNf (#nf q2, #a q2, #b q2)
                  fun samePrimes (l1 : Nf.prime_ideal list, l2 : Nf.prime_ideal list) =
                    List.length l1 = List.length l2 andalso
                    List.all (fn p1 => List.exists (fn p2 =>
                      #p p1 = #p p2 andalso #e p1 = #e p2 andalso #f p1 = #f p2 andalso
                      Ideal.fromPrime (#nf q2, p1) = Ideal.fromPrime (#nf q2, p2)) l2) l1
                in
                  if r1 <> r2 orelse not (samePrimes (f1, f2)) then tryZIso restIsos
                  else
                    (* Check if split (M_2(Z)) *)
                    if null r2 andalso null f2 then
                      case (splitSimpleQ sAlg, splitSimpleQ tAlg) of
                        (QSplitMatrix {k = k1, rho = rho1, ...}, QSplitMatrix {k = k2, rho = rho2, ...}) =>
                          if k1 <> k2 then tryZIso restIsos
                          else
                            (* Build Z_1 -> Z_2 map in incZ coordinates *)
                            let
                              fun zGenPowMat (alg : t, gen : elt) =
                                let
                                  fun go (cur, j, colsRev) =
                                    if j >= c then colsToMat (d, Vector.fromList (List.rev colsRev))
                                    else
                                      let val Elt cv = cur in
                                        go (mul (alg, cur, gen), j + 1, cv :: colsRev)
                                      end
                                in
                                  go (Elt (#one alg), 0, [])
                                end
                              val incZ1 = ratMatToQMat (#incZ q1)
                              val incZ2 = ratMatToQMat (#incZ q2)
                              val zPow1 = zGenPowMat (sAlg, #zGen q1)
                              val zPow2 = zGenPowMat (tAlg, embZGen1InT)
                              val z1ToZPow = valOf (MatCtx.inverseImage fctx (zPow1, incZ1))
                              val zPow2InZ2 = valOf (MatCtx.inverseImage fctx (incZ2, zPow2))
                              val phiZ = MatCtx.mul rCtx (zPow2InZ2, z1ToZPow)
                              val r1Q = ratMatToQMat rho1
                              val r2Q = ratMatToQMat rho2
                              val blockPhi = Vector.tabulate (d, fn r =>
                                let
                                  val blk = r div c
                                  val rIn = r mod c
                                  val phiRow = Vector.sub (phiZ, rIn)
                                in
                                  Vector.tabulate (d, fn col =>
                                    if col div c = blk then Vector.sub (phiRow, col mod c) else Rational.zero)
                                end)
                            in
                              case MatCtx.invOpt fctx r2Q of
                                NONE => tryZIso restIsos
                              | SOME invR2 =>
                                  SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (invR2, MatCtx.mul rCtx (blockPhi, r1Q))))
                            end
                      | _ => tryZIso restIsos
                    else
                      (* Division quaternion algebra over Z: search x in span{i2, j2, k2} with x^2 = a1InTAlg *)
                      let
                        val nf2 = #nf q2
                        val zK2 = Nf.zero nf2
                        val oK2 = Nf.one nf2
                        fun nfEltToTAlg (e : Nf.elt) : elt =
                          let
                            val rp = Nf.basisToAlg (nf2, e)
                            val zGen2Poly = RatPoly.subst (rp, RatPoly.scale (Rational.fromIntInf (#thetaScale q2), RatPoly.x))
                          in
                            evalPolyInAlg (tAlg, #zGen q2, zGen2Poly)
                          end
                        fun asRatNf (e : Nf.elt) : Rational.t option =
                          let val rp = Nf.basisToAlg (nf2, e) in
                            if RatPoly.degree rp <= 0 then SOME (RatPoly.coeff (rp, 0))
                            else NONE
                          end
                        fun solveBinaryQuadNf (pCoef : Nf.elt, qCoef : Nf.elt, rCoef : Nf.elt)
                              : (Nf.elt * Nf.elt) option =
                          if rCoef = zK2 then SOME (zK2, zK2)
                          else
                            case Nf.eltIsSquare (nf2, Nf.eltDiv (nf2, rCoef, pCoef)) of
                              SOME u => SOME (u, zK2)
                            | NONE =>
                                case Nf.eltIsSquare (nf2, Nf.eltDiv (nf2, rCoef, qCoef)) of
                                  SOME v => SOME (zK2, v)
                                | NONE =>
                                    let
                                      val delta = Nf.eltDiv (nf2, Nf.eltSub (nf2, zK2, qCoef), pCoef)
                                      val rhs = Nf.eltDiv (nf2, rCoef, pCoef)
                                    in
                                      case Nf.eltIsSquare (nf2, delta) of
                                        SOME s =>
                                          let
                                            val twoK = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt 2))
                                            val u = Nf.eltDiv (nf2, Nf.eltAdd (nf2, rhs, oK2), twoK)
                                            val v = Nf.eltDiv (nf2, Nf.eltSub (nf2, rhs, oK2), Nf.eltMul (nf2, twoK, s))
                                          in
                                            SOME (u, v)
                                          end
                                      | NONE =>
                                          let
                                            val relP = Vector.fromList [Nf.eltSub (nf2, zK2, delta), zK2, oK2]
                                            val rnf = Rnf.init (nf2, relP)
                                            val nCtx = Rnf.isNormInit (nf2, relP, false)
                                            val (solRel, obs) = Rnf.isNorm (nCtx, rhs)
                                          in
                                            if obs <> oK2 then NONE
                                            else
                                              let
                                                val pSol = Rnf.basisToAlg (rnf, solRel)
                                                val u = if Vector.length pSol > 0 then Vector.sub (pSol, 0) else zK2
                                                val v = if Vector.length pSol > 1 then Vector.sub (pSol, 1) else zK2
                                              in
                                                SOME (u, v)
                                              end
                                          end
                                    end
                        fun findX () : elt option =
                          let
                            val ratio1 = Nf.eltDiv (nf2, a1Nf2, #a q2)
                            val ratio2 = Nf.eltDiv (nf2, a1Nf2, #b q2)
                            val ratio3 = Nf.eltDiv (nf2, a1Nf2, Nf.eltSub (nf2, zK2, Nf.eltMul (nf2, #a q2, #b q2)))
                            fun tryQuadQ () =
                              case (asRatNf a1Nf2, asRatNf (#a q2), asRatNf (#b q2)) of
                                (SOME a1Q, SOME a2Q, SOME b2Q) =>
                                  let
                                    val denLcm = Rational.lcm (Rational.lcm (Rational.den a2Q, Rational.den b2Q),
                                                   Rational.lcm (Rational.den (Rational.* (a2Q, b2Q)), Rational.den a1Q))
                                    val c1 = Rational.num (Rational.* (a2Q, Rational.fromIntInf denLcm))
                                    val c2 = Rational.num (Rational.* (b2Q, Rational.fromIntInf denLcm))
                                    val c3 = Rational.num (Rational.* (Rational.~ (Rational.* (a2Q, b2Q)), Rational.fromIntInf denLcm))
                                    val c4 = Rational.num (Rational.* (Rational.~ a1Q, Rational.fromIntInf denLcm))
                                  in
                                    case QuadForm.solve (IntMat.diagonal (Vector.fromList [c1, c2, c3, c4])) of
                                      QuadForm.Isotropic vec =>
                                        let val tv = Vector.sub (vec, 3) in
                                          if tv = zeroI then NONE
                                          else
                                            let
                                              val uq = Rational.make (Vector.sub (vec, 0), tv)
                                              val vq = Rational.make (Vector.sub (vec, 1), tv)
                                              val wq = Rational.make (Vector.sub (vec, 2), tv)
                                            in
                                              SOME (add (tAlg, add (tAlg,
                                                scaleElt (tAlg, uq, #iElt q2),
                                                scaleElt (tAlg, vq, #jElt q2)),
                                                scaleElt (tAlg, wq, #kElt q2)))
                                            end
                                        end
                                    | QuadForm.LocalObstruction _ => NONE
                                  end
                              | _ => NONE
                            fun trySmall (v : int, w : int) =
                              if v > 3 then NONE
                              else if w > 3 then trySmall (v + 1, ~3)
                              else
                                let
                                  val vNf = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt v))
                                  val wNf = Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt w))
                                  val rhsNf = Nf.eltAdd (nf2,
                                    Nf.eltSub (nf2, a1Nf2, Nf.eltMul (nf2, #b q2, Nf.eltMul (nf2, vNf, vNf))),
                                    Nf.eltMul (nf2, Nf.eltMul (nf2, #a q2, #b q2), Nf.eltMul (nf2, wNf, wNf)))
                                  val uSq = Nf.eltDiv (nf2, rhsNf, #a q2)
                                in
                                  case Nf.eltIsSquare (nf2, uSq) of
                                    SOME uNf =>
                                      SOME (add (tAlg, add (tAlg,
                                        mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                        scaleElt (tAlg, Rational.fromInt v, #jElt q2)),
                                        scaleElt (tAlg, Rational.fromInt w, #kElt q2)))
                                  | NONE => trySmall (v, w + 1)
                                end
                            fun tryNormW () =
                              let
                                val ab2 = Nf.eltMul (nf2, #a q2, #b q2)
                                val delta = Nf.eltDiv (nf2, Nf.eltSub (nf2, zK2, #b q2), #a q2)
                                val okBasis = List.tabulate (c, fn i =>
                                  Nf.fromCoords (Vector.tabulate (c, fn j => if i = j then Rational.one else Rational.zero)))
                                val intWs = List.map (fn wInt => Nf.algToBasis (nf2, RatPoly.const (Rational.fromInt wInt))) [0, 1, 2, 3, 4, 5]
                                val basisWs =
                                  okBasis @
                                  List.map (fn b => Nf.eltAdd (nf2, oK2, b)) okBasis @
                                  List.map (fn b => Nf.eltSub (nf2, oK2, b)) okBasis
                                val wCands = intWs @ basisWs
                              in
                                case Nf.eltIsSquare (nf2, delta) of
                                  SOME _ =>
                                    (case solveBinaryQuadNf (#a q2, #b q2, a1Nf2) of
                                       SOME (uNf, vNf) =>
                                         SOME (add (tAlg, mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                                          mul (tAlg, nfEltToTAlg vNf, #jElt q2)))
                                     | NONE => NONE)
                                | NONE =>
                                    let
                                      val relP = Vector.fromList [Nf.eltSub (nf2, zK2, delta), zK2, oK2]
                                      val rnf = Rnf.init (nf2, relP)
                                      val nCtx = Rnf.isNormInit (nf2, relP, false)
                                      fun scanW [] = NONE
                                        | scanW (wNf :: restW) =
                                            let
                                              val rTarget = Nf.eltAdd (nf2, a1Nf2, Nf.eltMul (nf2, ab2, Nf.eltMul (nf2, wNf, wNf)))
                                            in
                                              if rTarget = zK2 then
                                                SOME (mul (tAlg, nfEltToTAlg wNf, #kElt q2))
                                              else
                                                let
                                                  val rhs = Nf.eltDiv (nf2, rTarget, #a q2)
                                                  val (solRel, obs) = Rnf.isNorm (nCtx, rhs)
                                                in
                                                  if obs <> oK2 then scanW restW
                                                  else
                                                    let
                                                      val pSol = Rnf.basisToAlg (rnf, solRel)
                                                      val uNf = if Vector.length pSol > 0 then Vector.sub (pSol, 0) else zK2
                                                      val vNf = if Vector.length pSol > 1 then Vector.sub (pSol, 1) else zK2
                                                    in
                                                      SOME (add (tAlg, add (tAlg,
                                                        mul (tAlg, nfEltToTAlg uNf, #iElt q2),
                                                        mul (tAlg, nfEltToTAlg vNf, #jElt q2)),
                                                        mul (tAlg, nfEltToTAlg wNf, #kElt q2)))
                                                    end
                                                end
                                            end
                                    in
                                      scanW wCands
                                    end
                              end
                          in
                            case Nf.eltIsSquare (nf2, ratio1) of
                              SOME s => SOME (mul (tAlg, nfEltToTAlg s, #iElt q2))
                            | NONE =>
                                case Nf.eltIsSquare (nf2, ratio2) of
                                  SOME s => SOME (mul (tAlg, nfEltToTAlg s, #jElt q2))
                                | NONE =>
                                    case Nf.eltIsSquare (nf2, ratio3) of
                                      SOME s => SOME (mul (tAlg, nfEltToTAlg s, #kElt q2))
                                    | NONE =>
                                        (case tryQuadQ () of
                                           SOME x => SOME x
                                         | NONE =>
                                             case trySmall (0, ~3) of
                                               SOME x => SOME x
                                             | NONE => tryNormW ())
                          end
                      in
                        case findX () of
                          NONE => tryZIso restIsos
                        | SOME xElt =>
                            let
                              val lx = ratMatToQMat (toMatrix (tAlg, xElt, false))
                              val rx = ratMatToQMat (toMatrix (tAlg, xElt, true))
                              val (antiKer, antiCols) = kerSafe fctx (d, d, MatCtx.add rCtx (lx, rx))
                              val aCols = matCols (d, antiKer)
                              val y0 = Elt (Vector.sub (aCols, 0))
                              (* Check y in antiKer with y^2 = b1InTAlg *)
                              fun nfFromZInT (Elt y2Vec) : Nf.elt option =
                                let
                                  val zPow2 =
                                    let
                                      fun go (cur, j, colsRev) =
                                        if j >= c then colsToMat (d, Vector.fromList (List.rev colsRev))
                                        else
                                          let val Elt cv = cur in
                                            go (mul (tAlg, cur, #zGen q2), j + 1, cv :: colsRev)
                                          end
                                    in go (Elt (#one tAlg), 0, []) end
                                in
                                  case MatCtx.inverseImage fctx (zPow2, vecToColMat y2Vec) of
                                    NONE => NONE
                                  | SOME sol =>
                                      let
                                        val v = colMatToVec (c, sol)
                                        val scaledPoly = RatPoly.fromCoeffs (Vector.tabulate (c, fn k =>
                                          Rational./ (Vector.sub (v, k), Rational.fromIntInf (powInf (#thetaScale q2, k)))))
                                      in
                                        SOME (Nf.algToBasis (nf2, scaledPoly))
                                      end
                                end
                              fun findY () =
                                if antiCols < 2 then NONE
                                else
                                  case nfFromZInT (sqr (tAlg, y0)) of
                                    NONE => NONE
                                  | SOME y0Sq =>
                                      let
                                        (* Find y1 in antiKer orthogonal to y0: y0*y1 + y1*y0 = 0 *)
                                        val ly0 = ratMatToQMat (toMatrix (tAlg, y0, false))
                                        val ry0 = ratMatToQMat (toMatrix (tAlg, y0, true))
                                        val orthSys = MatCtx.mul rCtx (MatCtx.add rCtx (ly0, ry0), antiKer)
                                        val (oKer, oCols) = kerSafe fctx (d, antiCols, orthSys)
                                      in
                                        if oCols < 1 then NONE
                                        else
                                          let
                                            val y1Vec = matVecMulCtx fctx (antiKer, Vector.tabulate (antiCols, fn i => Vector.sub (Vector.sub (oKer, i), 0)))
                                            val y1 = Elt y1Vec
                                          in
                                            case nfFromZInT (sqr (tAlg, y1)) of
                                              NONE => NONE
                                            | SOME y1Sq =>
                                                case solveBinaryQuadNf (y0Sq, y1Sq, b1Nf2) of
                                                  SOME (aNf, bNf) =>
                                                    SOME (add (tAlg, mul (tAlg, nfEltToTAlg aNf, y0), mul (tAlg, nfEltToTAlg bNf, y1)))
                                                | NONE => NONE
                                          end
                                      end
                            in
                              case findY () of
                                NONE => tryZIso restIsos
                              | SOME yElt =>
                                  let
                                    val zElt = mul (tAlg, xElt, yElt)
                                    fun buildQBas (alg : t, zG : elt, iE : elt, jE : elt, kE : elt) =
                                      let
                                        val gens = [Elt (#one alg), iE, jE, kE]
                                        val cols = List.concat (List.map (fn g =>
                                          let
                                            fun powZ (curZ, a, accRev) =
                                              if a >= c then List.rev accRev
                                              else
                                                let val Elt pv = mul (alg, curZ, g) in
                                                  powZ (mul (alg, curZ, zG), a + 1, pv :: accRev)
                                                end
                                          in
                                            powZ (Elt (#one alg), 0, [])
                                          end) gens)
                                      in
                                        colsToMat (d, Vector.fromList cols)
                                      end
                                    val b1Mat = buildQBas (sAlg, #zGen q1, #iElt q1, #jElt q1, #kElt q1)
                                    val b2Mat = buildQBas (tAlg, embZGen1InT, xElt, yElt, zElt)
                                    val _ = (a1InTAlg, b1InTAlg)
                                  in
                                    case MatCtx.invOpt fctx b1Mat of
                                      NONE => tryZIso restIsos
                                    | SOME invB1 => SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (b2Mat, invB1)))
                                  end
                            end
                      end
                end
        in
          tryZIso isosZ
        end
    | _ => NONE

  fun isoSimple (sAlg : t, tAlg : t) : RatMat.t option =
    if #dim sAlg <> #dim tAlg orelse #char sAlg <> #char tAlg then NONE
    else if #dim sAlg = 1 then SOME (isoDim1 (sAlg, tAlg))
    else if #mulTable sAlg = #mulTable tAlg andalso #one sAlg = #one tAlg then
      SOME (RatMat.identity (#dim sAlg))
    else if #char sAlg <> zeroI then isoSimpleFp (sAlg, tAlg)
    else if isCommutative sAlg andalso isCommutative tAlg then isoFieldQ (sAlg, tAlg)
    else
      let
        val d = #dim sAlg
        val (zs, _) = center sAlg
        val (zt, _) = center tAlg
        val c = #dim zs
      in
        if c <> #dim zt then NONE
        else if d = 4 andalso c = 1 then isoQuatQ (sAlg, tAlg)
        else if d = 4 * c andalso c > 1 then isoQuatZ (sAlg, tAlg)
        else
          case (splitSimpleQ sAlg, splitSimpleQ tAlg) of
            (QSplitMatrix {zAlg = z1, incZ = iz1, k = k1, rho = rho1},
             QSplitMatrix {zAlg = z2, incZ = iz2, k = k2, rho = rho2}) =>
              if k1 <> k2 then NONE
              else if c = 1 then
                (case RatMat.invOpt rho2 of
                   NONE => NONE
                 | SOME inv2 => SOME (RatMat.mul (inv2, rho1)))
              else
                (case isoFieldQ (z1, z2) of
                   NONE => NONE
                 | SOME phiZRat =>
                     let
                       val fctx = RingCtx.ratFieldCtx
                       val rCtx = #ring fctx
                       val phiZ = ratMatToQMat phiZRat
                       val r1Q = ratMatToQMat rho1
                       val r2Q = ratMatToQMat rho2
                       val blockPhi = Vector.tabulate (d, fn r =>
                         let
                           val blk = r div c
                           val rIn = r mod c
                           val phiRow = Vector.sub (phiZ, rIn)
                         in
                           Vector.tabulate (d, fn col =>
                             if col div c = blk then Vector.sub (phiRow, col mod c) else Rational.zero)
                         end)
                       val _ = (iz1, iz2)
                     in
                       case MatCtx.invOpt fctx r2Q of
                         NONE => NONE
                       | SOME inv2 => SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (inv2, MatCtx.mul rCtx (blockPhi, r1Q))))
                     end)
          | (QSplitDivBlock {n = n1, divAlg = d1, rhoDiv = rho1},
             QSplitDivBlock {n = n2, divAlg = d2, rhoDiv = rho2}) =>
              if n1 <> n2 then NONE
              else
                (case isoSimple (d1, d2) of
                   NONE => NONE
                 | SOME phiDRat =>
                     let
                       val dDim = #dim d1
                       val fctx = RingCtx.ratFieldCtx
                       val rCtx = #ring fctx
                       val phiD = ratMatToQMat phiDRat
                       val r1Q = ratMatToQMat rho1
                       val r2Q = ratMatToQMat rho2
                       val blockPhi = Vector.tabulate (d, fn r =>
                         let
                           val blk = r div dDim
                           val rIn = r mod dDim
                           val phiRow = Vector.sub (phiD, rIn)
                         in
                           Vector.tabulate (d, fn col =>
                             if col div dDim = blk then Vector.sub (phiRow, col mod dDim) else Rational.zero)
                         end)
                     in
                       case MatCtx.invOpt fctx r2Q of
                         NONE => NONE
                       | SOME inv2 => SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (inv2, MatCtx.mul rCtx (blockPhi, r1Q))))
                     end)
          | _ => NONE
      end

  fun isMonogenic (al : t) : (elt * RatPoly.t) option =
    let
      val d = #dim al
    in
      if not (isCommutative al) then NONE
      else if d = 1 then SOME (Elt (#one al), RatPoly.sub (RatPoly.x, RatPoly.one))
      else
        let
          fun tryIdx i =
            if i >= d then NONE
            else
              let
                val ei = Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero))
                val mp = minPolyElt (al, ei)
              in
                if RatPoly.degree mp = d then SOME (ei, mp) else tryIdx (i + 1)
              end
        in
          case tryIdx 0 of
            SOME res => SOME res
          | NONE =>
              let
                fun tryRand (rng, tries) =
                  if tries <= 0 then NONE
                  else
                    let
                      val (r, rng') = random (rng, al, IntInf.fromInt 5)
                      val mp = minPolyElt (al, r)
                    in
                      if RatPoly.degree mp = d then SOME (r, mp)
                      else tryRand (rng', tries - 1)
                    end
              in
                tryRand (Random.fromSeed 0w77, 24)
              end
        end
    end

  (* ---- Wedderburn-Malcev complement lifting & general non-semisimple isomorphism ---- *)

  fun liftIdemNewton (al : t, start : elt) : elt =
    let
      val d = #dim al
      fun go (u, step) =
        if step >= d then u
        else
          let
            val u2 = sqr (al, u)
            val u3 = mul (al, u2, u)
            val uNext = sub (al, scaleElt (al, Rational.fromInt 3, u2), scaleElt (al, Rational.fromInt 2, u3))
          in
            if uNext = u then u else go (uNext, step + 1)
          end
    in
      go (start, 0)
    end

  fun cornerSubAlg (al : t, idem : elt) : t * RatMat.t =
    let
      val d = #dim al
      val p = #char al
      val Elt idemVec = idem
      val basisElts = Vector.tabulate (d, fn i =>
        Elt (Vector.tabulate (d, fn k => if k = i then Rational.one else Rational.zero)))
      val cornerCols = List.tabulate (d, fn i =>
        let val Elt cv = mul (al, mul (al, idem, Vector.sub (basisElts, i)), idem) in cv end)
    in
      if p = zeroI then
        let
          val fctx = RingCtx.ratFieldCtx
          val (bMat, bDim) = spanWithFirst fctx (d, idemVec, cornerCols)
          val bCols = matCols (d, bMat)
          val tables = Vector.tabulate (bDim, fn i =>
            let
              val bi = Elt (Vector.sub (bCols, i))
              val prodCols = Vector.tabulate (bDim, fn j =>
                let val Elt pv = mul (al, bi, Elt (Vector.sub (bCols, j))) in pv end)
            in
              case MatCtx.inverseImage fctx (bMat, colsToMat (d, prodCols)) of
                SOME sol => qMatToRatMat (bDim, bDim, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.cornerSubAlg", "corner solve failed")
            end)
        in
          (tableInit (tables, NONE), qMatToRatMat (d, bDim, bMat))
        end
      else
        let
          val fctx = mkFpFieldCtx p
          val idemFp = Vector.map (fn r => ratToFp ("AssocAlg.cornerSubAlg", p, r)) idemVec
          val cornerFp = List.map (Vector.map (fn r => ratToFp ("AssocAlg.cornerSubAlg", p, r))) cornerCols
          val (bMat, bDim) = spanWithFirst fctx (d, idemFp, cornerFp)
          val bCols = matCols (d, bMat)
          val tables = Vector.tabulate (bDim, fn i =>
            let
              val bi = Elt (Vector.map fpToRat (Vector.sub (bCols, i)))
              val prodCols = Vector.tabulate (bDim, fn j =>
                let
                  val bj = Elt (Vector.map fpToRat (Vector.sub (bCols, j)))
                  val Elt pv = mul (al, bi, bj)
                in
                  Vector.map (fn r => ratToFp ("AssocAlg.cornerSubAlg", p, r)) pv
                end)
            in
              case MatCtx.inverseImage fctx (bMat, colsToMat (d, prodCols)) of
                SOME sol => fpMatToRatMat (p, bDim, bDim, sol)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.cornerSubAlg", "corner solve failed")
            end)
        in
          (tableInit (tables, SOME p), fpMatToRatMat (p, d, bDim, bMat))
        end
    end

  fun complementColsCtx
        (fctx : 'a RingCtx.field_ctx,
         rows : int,
         subMat : 'a MatCtx.mat,
         subCols : int,
         supMat : 'a MatCtx.mat) : 'a vector list =
    let
      val supCols = matCols (rows, supMat)
      val nSup = Vector.length supCols
      fun go (j, curMat, curCols, accRev) =
        if j >= nSup then List.rev accRev
        else
          let
            val col = Vector.sub (supCols, j)
            val inSub =
              if curCols = 0 then false
              else Option.isSome (MatCtx.inverseImage fctx (curMat, vecToColMat col))
          in
            if inSub then go (j + 1, curMat, curCols, accRev)
            else
              let
                val nextCols = Vector.tabulate (curCols + 1, fn k =>
                  if k < curCols then Vector.sub (matCols (rows, curMat), k) else col)
              in
                go (j + 1, colsToMat (rows, nextCols), curCols + 1, col :: accRev)
              end
          end
    in
      go (0, subMat, subCols, [])
    end

  fun subVecCtx (fctx : 'a RingCtx.field_ctx, u : 'a vector, v : 'a vector) : 'a vector =
    let val rCtx = #ring fctx in
      Vector.tabulate (Vector.length u, fn i => #sub rCtx (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun addVecCtx (fctx : 'a RingCtx.field_ctx, u : 'a vector, v : 'a vector) : 'a vector =
    let val rCtx = #ring fctx in
      Vector.tabulate (Vector.length u, fn i => #add rCtx (Vector.sub (u, i), Vector.sub (v, i)))
    end

  fun matIsZeroCtx (fctx : 'a RingCtx.field_ctx, m : 'a MatCtx.mat) : bool =
    let val iz = #isZero (#ring fctx) in
      Vector.all (Vector.all iz) m
    end

  fun takeChunk (xs : 'a list, n : int, accRev : 'a list) : 'a list * 'a list =
    if n <= 0 then (List.rev accRev, xs)
    else
      case xs of
        [] => (List.rev accRev, [])
      | x :: rest => takeChunk (rest, n - 1, x :: accRev)

  fun solveKernelBatched (fctx : 'a RingCtx.field_ctx, nVars : int, rows : 'a vector list) : 'a MatCtx.mat * int =
    let
      val rCtx = #ring fctx
      fun go (rem, curBasis, curDim) =
        if curDim = 0 orelse List.null rem then (curBasis, curDim)
        else
          let
            val (chunk, rest) = takeChunk (rem, 128, [])
            val chunkMat = Vector.fromList chunk
            val k = Vector.length chunkMat
            val sys = MatCtx.mul rCtx (chunkMat, curBasis)
            val (kMat, kDim) = kerSafe fctx (k, curDim, sys)
            val nextBasis = if kDim = 0 then zeroMatCtx fctx (nVars, 0) else MatCtx.mul rCtx (curBasis, kMat)
          in
            go (rest, nextBasis, kDim)
          end
    in
      go (rows, idMatCtx fctx nVars, nVars)
    end

  fun solveAffineBatched
        (fctx : 'a RingCtx.field_ctx,
         nVars : int,
         rows : 'a vector list,
         rhs : 'a list) : ('a vector * 'a MatCtx.mat * int) option =
    let
      val rCtx = #ring fctx
      fun go (remRows, remRhs, curX0, curBasis, curDim) =
        if List.null remRows then SOME (curX0, curBasis, curDim)
        else
          let
            val (cRows, restRows) = takeChunk (remRows, 128, [])
            val (cRhs, restRhs) = takeChunk (remRhs, 128, [])
            val chunkMat = Vector.fromList cRows
            val chunkRhs = Vector.fromList cRhs
            val k = Vector.length chunkMat
            val effRhs = subVecCtx (fctx, chunkRhs, matVecMulCtx fctx (chunkMat, curX0))
          in
            if curDim = 0 then
              if vecIsZeroCtx fctx effRhs then go (restRows, restRhs, curX0, curBasis, 0)
              else NONE
            else
              let
                val sys = MatCtx.mul rCtx (chunkMat, curBasis)
              in
                case MatCtx.inverseImage fctx (sys, vecToColMat effRhs) of
                  NONE => NONE
                | SOME z0Mat =>
                    let
                      val z0 = colMatToVec (curDim, z0Mat)
                      val nextX0 = addVecCtx (fctx, curX0, matVecMulCtx fctx (curBasis, z0))
                      val (kMat, kDim) = kerSafe fctx (k, curDim, sys)
                      val nextBasis = if kDim = 0 then zeroMatCtx fctx (nVars, 0) else MatCtx.mul rCtx (curBasis, kMat)
                    in
                      go (restRows, restRhs, nextX0, nextBasis, kDim)
                    end
              end
          end
      val initX0 = Vector.tabulate (nVars, fn _ => #zero rCtx)
    in
      go (rows, rhs, initX0, idMatCtx fctx nVars, nVars)
    end

  fun radPowChainFor (al : t, rad : RatMat.t) : RatMat.t list =
    let
      val d = #dim al
      val p = #char al
      val rCols = RatMat.cols rad
      val r1Elts = List.tabulate (rCols, fn j => Elt (Vector.tabulate (d, fn i => RatMat.sub (rad, i, j))))
      fun go (curMat : RatMat.t, accRev : RatMat.t list) : RatMat.t list =
        let val curCols = RatMat.cols curMat in
          if curCols = 0 then List.rev accRev
          else
            let
              val cElts = List.tabulate (curCols, fn j => Elt (Vector.tabulate (d, fn i => RatMat.sub (curMat, i, j))))
              val prods = List.concat (List.map (fn a =>
                List.map (fn b => let val Elt pv = mul (al, a, b) in pv end) cElts) r1Elts)
              val nextMat =
                if p = zeroI then
                  let
                    val fctx = RingCtx.ratFieldCtx
                    val (im, imC) = imageSafe fctx (d, List.length prods, colsToMat (d, Vector.fromList prods))
                  in
                    qMatToRatMat (d, imC, im)
                  end
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val fpProds = List.map (Vector.map (fn r => ratToFp ("AssocAlg.radPow", p, r))) prods
                    val (im, imC) = imageSafe fctx (d, List.length prods, colsToMat (d, Vector.fromList fpProds))
                  in
                    fpMatToRatMat (p, d, imC, im)
                  end
            in
              if RatMat.cols nextMat >= curCols then List.rev (curMat :: accRev)
              else go (nextMat, curMat :: accRev)
            end
        end
    in
      go (rad, [])
    end

  fun wedderburnLiftCocycle (cAlg : t, fac : t, projSec : RatMat.t) : elt list =
    let
      val cDim = #dim cAlg
      val fDim = #dim fac
      val p = #char cAlg
      val radC = radical cAlg
      val rCols = RatMat.cols radC
      fun applyRatVec (m : RatMat.t, v : Rational.t vector) : Rational.t vector =
        let
          val rows = RatMat.rows m
          val cols = RatMat.cols m
        in
          Vector.tabulate (rows, fn i =>
            let
              fun s (j, acc) =
                if j >= cols then acc
                else s (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (m, i, j), Vector.sub (v, j))))
            in
              if p = zeroI then s (0, Rational.zero)
              else fpToRat (ratToFp ("AssocAlg.wedderburn", p, s (0, Rational.zero)))
            end)
        end
    in
      if rCols = 0 then
        List.tabulate (fDim, fn j =>
          Elt (applyRatVec (projSec, Vector.tabulate (fDim, fn i => if i = j then Rational.one else Rational.zero))))
      else if fDim = 1 then
        [Elt (#one cAlg)]
      else
        let
          val rp = radPowChainFor (cAlg, radC)
          val mPowers = List.length rp
          fun liftWithCtx (fctx : 'a RingCtx.field_ctx,
                           toElem : Rational.t -> 'a,
                           toRat : 'a -> Rational.t,
                           mulCF : 'a vector * 'a vector -> 'a vector,
                           mulFacF : 'a vector * 'a vector -> 'a vector) : elt list =
            let
              val rCtx = #ring fctx
              val rpF = List.map (fn rk =>
                let
                  val kc = RatMat.cols rk
                  val cols = Vector.tabulate (kc, fn j =>
                    Vector.tabulate (cDim, fn i => toElem (RatMat.sub (rk, i, j))))
                in
                  colsToMat (cDim, cols)
                end) rp
              val rpArr = Vector.fromList rpF
              val oneFacF = Vector.map toElem (#one fac)
              val (bMat, _) = basisWithFirst fctx (fDim, oneFacF, idMatCtx fctx fDim, fDim)
              val invB = valOf (MatCtx.invOpt fctx bMat)
              val bCols = matCols (fDim, bMat)
              val alpha = Vector.tabulate (fDim, fn i =>
                let val bi = Vector.sub (bCols, i) in
                  Vector.tabulate (fDim, fn j =>
                    let val prod = mulFacF (bi, Vector.sub (bCols, j)) in
                      colMatToVec (fDim, valOf (MatCtx.inverseImage fctx (bMat, vecToColMat prod)))
                    end)
                end)
              fun scaleVec (sc : 'a, v : 'a vector) : 'a vector =
                Vector.map (fn x => #mul rCtx (sc, x)) v
              fun addVec (u : 'a vector, v : 'a vector) : 'a vector =
                Vector.tabulate (Vector.length u, fn i => #add rCtx (Vector.sub (u, i), Vector.sub (v, i)))
              fun subVec (u : 'a vector, v : 'a vector) : 'a vector =
                Vector.tabulate (Vector.length u, fn i => #sub rCtx (Vector.sub (u, i), Vector.sub (v, i)))
              val sArr = Array.tabulate (fDim, fn j =>
                if j = 0 then Vector.map toElem (#one cAlg)
                else Vector.map toElem (applyRatVec (projSec, Vector.map toRat (Vector.sub (bCols, j)))))
              fun liftM m =
                if m >= mPowers then ()
                else
                  let
                    val rm = Vector.sub (rpArr, m)
                    val (vmCols, projP, qDim) =
                      if m = mPowers - 1 then
                        (matCols (cDim, rm), idMatCtx fctx cDim, cDim)
                      else
                        let
                          val rNext = Vector.sub (rpArr, m + 1)
                          val rnCols = if Vector.length rNext = 0 then 0 else Vector.length (Vector.sub (rNext, 0))
                          val comp = complementColsCtx (fctx, cDim, rNext, rnCols, rm)
                          val (perp, qd) = kerSafe fctx (rnCols, cDim, MatCtx.transpose rNext)
                        in
                          (Vector.fromList comp, MatCtx.transpose perp, qd)
                        end
                    val vDim = Vector.length vmCols
                  in
                    if vDim = 0 orelse qDim = 0 then liftM (m + 1)
                    else
                      let
                        val nVars = (fDim - 1) * vDim
                        val vProj = Vector.tabulate (vDim, fn u =>
                          matVecMulCtx fctx (projP, Vector.sub (vmCols, u)))
                        val vLeft = Vector.tabulate (fDim, fn i =>
                          let val si = Array.sub (sArr, i) in
                            Vector.tabulate (vDim, fn u =>
                              matVecMulCtx fctx (projP, mulCF (si, Vector.sub (vmCols, u))))
                          end)
                        val vRight = Vector.tabulate (fDim, fn j =>
                          let val sj = Array.sub (sArr, j) in
                            Vector.tabulate (vDim, fn u =>
                              matVecMulCtx fctx (projP, mulCF (Vector.sub (vmCols, u), sj)))
                          end)
                        val eqRowsRev = ref ([] : 'a vector list)
                        val rhsRev = ref ([] : 'a list)
                        fun loopI i =
                          if i >= fDim then ()
                          else
                            let
                              val si = Array.sub (sArr, i)
                              fun loopJ j =
                                if j >= fDim then ()
                                else
                                  let
                                    val sj = Array.sub (sArr, j)
                                    val aij = Vector.sub (Vector.sub (alpha, i), j)
                                    val sumAS =
                                      let
                                        fun go (k, acc) =
                                          if k >= fDim then acc
                                          else
                                            let val ak = Vector.sub (aij, k) in
                                              if #isZero rCtx ak then go (k + 1, acc)
                                              else go (k + 1, addVec (acc, scaleVec (ak, Array.sub (sArr, k))))
                                            end
                                      in
                                        go (0, Vector.tabulate (cDim, fn _ => #zero rCtx))
                                      end
                                    val rhsProj = matVecMulCtx fctx (projP, subVec (sumAS, mulCF (si, sj)))
                                    fun emitR qr =
                                      if qr >= qDim then ()
                                      else
                                        (rhsRev := Vector.sub (rhsProj, qr) :: !rhsRev;
                                         eqRowsRev := Vector.tabulate (nVars, fn varIdx =>
                                           let
                                             val t = (varIdx div vDim) + 1
                                             val u = varIdx mod vDim
                                             val t1 = if t = i then Vector.sub (Vector.sub (Vector.sub (vRight, j), u), qr) else #zero rCtx
                                             val t2 = if t = j then Vector.sub (Vector.sub (Vector.sub (vLeft, i), u), qr) else #zero rCtx
                                             val aijt = Vector.sub (aij, t)
                                             val t3 = if #isZero rCtx aijt then #zero rCtx else #mul rCtx (aijt, Vector.sub (Vector.sub (vProj, u), qr))
                                           in
                                             #sub rCtx (#add rCtx (t1, t2), t3)
                                           end) :: !eqRowsRev;
                                         emitR (qr + 1))
                                  in
                                    emitR 0;
                                    loopJ (j + 1)
                                  end
                            in
                              loopJ 1;
                              loopI (i + 1)
                            end
                        val () = loopI 1
                        val y0 =
                          case solveAffineBatched (fctx, nVars, List.rev (!eqRowsRev), List.rev (!rhsRev)) of
                            SOME (sol, _, _) => sol
                          | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.wedderburn", "cocycle lift solve failed")
                        fun updJ j =
                          if j >= fDim then ()
                          else
                            let
                              fun addU (u, acc) =
                                if u >= vDim then acc
                                else
                                  let val cu = Vector.sub (y0, (j - 1) * vDim + u) in
                                    if #isZero rCtx cu then addU (u + 1, acc)
                                    else addU (u + 1, addVec (acc, scaleVec (cu, Vector.sub (vmCols, u))))
                                  end
                            in
                              Array.update (sArr, j, addU (0, Array.sub (sArr, j)));
                              updJ (j + 1)
                            end
                      in
                        updJ 1;
                        liftM (m + 1)
                      end
                  end
              val () = liftM 0
            in
              List.tabulate (fDim, fn j =>
                let
                  fun sumK (k, acc) =
                    if k >= fDim then acc
                    else
                      let val ck = Vector.sub (Vector.sub (invB, k), j) in
                        if #isZero rCtx ck then sumK (k + 1, acc)
                        else sumK (k + 1, addVec (acc, scaleVec (ck, Array.sub (sArr, k))))
                      end
                  val stdVec = sumK (0, Vector.tabulate (cDim, fn _ => #zero rCtx))
                in
                  Elt (Vector.map toRat stdVec)
                end)
            end
        in
          if p = zeroI then
            liftWithCtx (RingCtx.ratFieldCtx, fn x => x, fn x => x,
              fn (u, v) => let val Elt w = mul (cAlg, Elt u, Elt v) in w end,
              fn (u, v) => let val Elt w = mul (fac, Elt u, Elt v) in w end)
          else
            let val fctx = mkFpFieldCtx p in
              liftWithCtx (fctx, fn r => ratToFp ("AssocAlg.wedderburn", p, r), fpToRat,
                fn (u, v) => let val Elt w = mul (cAlg, Elt (Vector.map fpToRat u), Elt (Vector.map fpToRat v)) in
                  Vector.map (fn r => ratToFp ("AssocAlg.wedderburn", p, r)) w end,
                fn (u, v) => let val Elt w = mul (fac, Elt (Vector.map fpToRat u), Elt (Vector.map fpToRat v)) in
                  Vector.map (fn r => ratToFp ("AssocAlg.wedderburn", p, r)) w end)
            end
        end
    end

  fun wedderburnComplement (al : t) : {
        rad : RatMat.t,
        radPowers : RatMat.t list,
        factors : {simpleAlg : t, idem : elt, basisInAl : elt list, toSimpleMat : RatMat.t} list
      } =
    let
      val d = #dim al
      val p = #char al
      val rad = radical al
      val rCols = RatMat.cols rad
      val (semi, proj) = quotient (al, rad)
      val (_, dec) = simpleDecWithLifts semi
      fun liftSec (m : RatMat.t) : RatMat.t =
        let val rows = RatMat.rows m in
          if p = zeroI then
            case RatMat.inverseImage (m, RatMat.identity rows) of
              SOME s => s
            | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.wedderburn", "section solve failed")
          else
            let
              val fctx = mkFpFieldCtx p
              val mFp = ratMatToFpMat ("AssocAlg.wedderburn", p, m)
            in
              case MatCtx.inverseImage fctx (mFp, idMatCtx fctx rows) of
                SOME s => fpMatToRatMat (p, RatMat.cols m, rows, s)
              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.wedderburn", "section solve failed")
            end
        end
      val projSec = liftSec proj
      fun applyMatVec (m : RatMat.t, Elt v : elt) : elt =
        let
          val rows = RatMat.rows m
          val cols = RatMat.cols m
          val out = Vector.tabulate (rows, fn i =>
            let
              fun s (j, acc) =
                if j >= cols then acc
                else s (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (m, i, j), Vector.sub (v, j))))
            in
              if p = zeroI then s (0, Rational.zero)
              else fpToRat (ratToFp ("AssocAlg.wedderburn", p, s (0, Rational.zero)))
            end)
        in
          Elt out
        end
      (* Peel-lift orthogonal idempotents of semi into al *)
      fun peelIdems ([], _, accRev) = List.rev accRev
        | peelIdems ([(_, _, _)], remOne, accRev) = List.rev (remOne :: accRev)
        | peelIdems ((fac, _, liftSemi) :: rest, remOne, accRev) =
            let
              val semiIdem = applyMatVec (liftSemi, Elt (#one fac))
              val rawLift = applyMatVec (projSec, semiIdem)
              val inCorner = mul (al, mul (al, remOne, rawLift), remOne)
              val eLift = liftIdemNewton (al, inCorner)
            in
              peelIdems (rest, sub (al, remOne, eLift), eLift :: accRev)
            end
      val idems = peelIdems (dec, Elt (#one al), [])
      fun liftFactor ((fac, projFac, liftFac), eIdem : elt) =
        let
          val fDim = #dim fac
          fun mkToSimpleMat (bElts : elt list) : RatMat.t =
            let
              val projCols = List.map (fn bel =>
                let val Elt res = applyMatVec (projFac, applyMatVec (proj, bel)) in res end) bElts
            in
              mkMatFromCols (fDim, fDim, Vector.fromList projCols)
            end
        in
          if fDim = 1 then
            let val bElts = [eIdem] in
              {simpleAlg = fac, idem = eIdem, basisInAl = bElts, toSimpleMat = mkToSimpleMat bElts}
            end
          else
            let
              val (cAlg, incC) = cornerSubAlg (al, eIdem)
              val cDim = #dim cAlg
              (* projC : cAlg -> fac is projFac * proj * incC *)
              val projC =
                if p = zeroI then RatMat.mul (projFac, RatMat.mul (proj, incC))
                else
                  let
                    val fctx = mkFpFieldCtx p
                    val rCtx = #ring fctx
                    val m1 = ratMatToFpMat ("AssocAlg.wedderburn", p, projFac)
                    val m2 = ratMatToFpMat ("AssocAlg.wedderburn", p, proj)
                    val m3 = ratMatToFpMat ("AssocAlg.wedderburn", p, incC)
                  in
                    fpMatToRatMat (p, fDim, cDim, MatCtx.mul rCtx (m1, MatCtx.mul rCtx (m2, m3)))
                  end
              val projCSec = liftSec projC
              fun mapCToAl (xC : elt) : elt = applyMatVec (incC, xC)
              fun henselGen (algSub : t, poly : RatPoly.t, g0 : elt) : elt =
                let
                  val dPoly = RatPoly.deriv poly
                  fun step (g, iter) =
                    if iter >= #dim algSub then g
                    else
                      let val fg = polEval (algSub, poly, g) in
                        if fg = Elt (Vector.tabulate (#dim algSub, fn _ => Rational.zero)) then g
                        else
                          let
                            val dfg = polEval (algSub, dPoly, g)
                            val invD = valOf (isInv (algSub, dfg))
                          in
                            step (sub (algSub, g, mul (algSub, fg, invD)), iter + 1)
                          end
                      end
                in
                  step (g0, 0)
                end
            in
              if isCommutative fac then
                let
                  val (gBar, mPoly) =
                    if p = zeroI then fieldFindGenQ fac
                    else
                      let val (g, cs) = fieldFindGenFp fac in
                        (g, RatPoly.fromCoeffs (Vector.map fpToRat cs))
                      end
                  val g0 = applyMatVec (projCSec, gBar)
                  val gLift = henselGen (cAlg, mPoly, g0)
                  fun powList (cur, j, accRev) =
                    if j >= fDim then List.rev accRev
                    else powList (mul (cAlg, cur, gLift), j + 1, mapCToAl cur :: accRev)
                  val bElts = powList (Elt (#one cAlg), 0, [])
                in
                  {simpleAlg = fac, idem = eIdem, basisInAl = bElts, toSimpleMat = mkToSimpleMat bElts}
                end
              else
                (* Non-commutative simple factor M_k(Z): split and lift matrix units *)
                let
                  fun splitMatInfo () =
                    if p <> zeroI then
                      let
                        val {zAlg, incZ, k, rho} = splitSimpleFp fac
                        val fctx = mkFpFieldCtx p
                        val r = fpMatToRatMat (p, fDim, fDim, rho)
                        val invR = fpMatToRatMat (p, fDim, fDim, valOf (MatCtx.invOpt fctx rho))
                      in
                        SOME (zAlg, incZ, k, r, invR)
                      end
                    else
                      case splitSimpleQ fac of
                        QSplitMatrix {zAlg, incZ, k, rho} =>
                          (case RatMat.invOpt rho of
                             SOME invR => SOME (zAlg, incZ, k, rho, invR)
                           | NONE => NONE)
                      | QSplitDivBlock {n, divAlg, rhoDiv} =>
                          (case RatMat.invOpt rhoDiv of
                             SOME invR => SOME (divAlg, RatMat.identity (#dim divAlg), n, rhoDiv, invR)
                           | NONE => NONE)
                      | QDivision => NONE
                in
                  case splitMatInfo () of
                    NONE =>
                      (* Non-split division factor: lift exact multiplicative subalgebra via Wedderburn-Malcev cocycle *)
                      let
                        val liftedC = wedderburnLiftCocycle (cAlg, fac, projCSec)
                        val fBasis = List.map mapCToAl liftedC
                      in
                        {simpleAlg = fac, idem = eIdem, basisInAl = fBasis, toSimpleMat = mkToSimpleMat fBasis}
                      end
                  | SOME (zAlg, _, k, rhoRat, invRhoRat) =>
                      let
                        val cZ = #dim zAlg
                        val targetDim = k * cZ
                        fun matUnitBar (a : int, b : int, zIdx : int) : elt =
                          let
                            val vec = Vector.tabulate (fDim, fn idx =>
                              if idx = b * targetDim + a * cZ + zIdx then Rational.one else Rational.zero)
                          in
                            applyMatVec (invRhoRat, Elt vec)
                          end
                        fun peelDiag (idx, rem, accRev) =
                          if idx >= k - 1 then List.rev (rem :: accRev)
                          else
                            let
                              val raw = applyMatVec (projCSec, matUnitBar (idx, idx, 0))
                              val inR = mul (cAlg, mul (cAlg, rem, raw), rem)
                              val ei = liftIdemNewton (cAlg, inR)
                            in
                              peelDiag (idx + 1, sub (cAlg, rem, ei), ei :: accRev)
                            end
                        val diagIdems = Vector.fromList (peelDiag (0, Elt (#one cAlg), []))
                        val e00 = Vector.sub (diagIdems, 0)
                        val (e00Alg, inc00) = cornerSubAlg (cAlg, e00)
                        (* Lift x_b in e00 * cAlg * e_bb and y_b in e_bb * cAlg * e00 *)
                        val xUnits = Array.array (k, e00)
                        val yUnits = Array.array (k, e00)
                        fun liftOffDiag b =
                          if b >= k then ()
                          else
                            let
                              val ebb = Vector.sub (diagIdems, b)
                              val xRaw = applyMatVec (projCSec, matUnitBar (0, b, 0))
                              val xC = mul (cAlg, mul (cAlg, e00, xRaw), ebb)
                              val yRaw = applyMatVec (projCSec, matUnitBar (b, 0, 0))
                              val yC = mul (cAlg, mul (cAlg, ebb, yRaw), e00)
                              val xy = mul (cAlg, xC, yC)
                              (* Solve inc00 * xy00 = xy *)
                              val Elt xyVec = xy
                              val xy00 =
                                if p = zeroI then
                                  let val m = valOf (RatMat.inverseImage (inc00, mkMatFromCols (cDim, 1, Vector.fromList [xyVec]))) in
                                    Elt (Vector.tabulate (#dim e00Alg, fn i => RatMat.sub (m, i, 0)))
                                  end
                                else
                                  let
                                    val fctx = mkFpFieldCtx p
                                    val m = valOf (MatCtx.inverseImage fctx (ratMatToFpMat ("AssocAlg.wedderburn", p, inc00),
                                      vecToColMat (Vector.map (fn r => ratToFp ("AssocAlg.wedderburn", p, r)) xyVec)))
                                  in
                                    Elt (Vector.map fpToRat (colMatToVec (#dim e00Alg, m)))
                                  end
                              val invXy00 = valOf (isInv (e00Alg, xy00))
                              val invXy = applyMatVec (inc00, invXy00)
                              val xNorm = mul (cAlg, invXy, xC)
                            in
                              Array.update (xUnits, b, xNorm);
                              Array.update (yUnits, b, yC);
                              liftOffDiag (b + 1)
                            end
                        val () = liftOffDiag 1
                        (* Note: fix |> above by direct binding below *)
                        val zGenElts =
                          if cZ = 1 then [e00]
                          else if isCommutative zAlg then
                            let
                              val (gBar, mPoly) =
                                if p = zeroI then fieldFindGenQ zAlg
                                else
                                  let val (g, cs) = fieldFindGenFp zAlg in
                                    (g, RatPoly.fromCoeffs (Vector.map fpToRat cs))
                                  end
                              val gInFac =
                                let val Elt gv = gBar in
                                  let
                                    val acc = ref (Elt (Vector.tabulate (fDim, fn _ => Rational.zero)))
                                    fun addZ zIdx =
                                      if zIdx >= cZ then !acc
                                      else
                                        let
                                          val term = scaleElt (fac, Vector.sub (gv, zIdx), matUnitBar (0, 0, zIdx))
                                        in
                                          acc := add (fac, !acc, term);
                                          addZ (zIdx + 1)
                                        end
                                  in
                                    addZ 0
                                  end
                                end
                              val gRaw = applyMatVec (projCSec, gInFac)
                              val gCorner = mul (cAlg, mul (cAlg, e00, gRaw), e00)
                              val Elt gCV = gCorner
                              val g00 =
                                if p = zeroI then
                                  let val m = valOf (RatMat.inverseImage (inc00, mkMatFromCols (cDim, 1, Vector.fromList [gCV]))) in
                                    Elt (Vector.tabulate (#dim e00Alg, fn i => RatMat.sub (m, i, 0)))
                                  end
                                else
                                  let
                                    val fctx = mkFpFieldCtx p
                                    val m = valOf (MatCtx.inverseImage fctx (ratMatToFpMat ("AssocAlg.wedderburn", p, inc00),
                                      vecToColMat (Vector.map (fn r => ratToFp ("AssocAlg.wedderburn", p, r)) gCV)))
                                  in
                                    Elt (Vector.map fpToRat (colMatToVec (#dim e00Alg, m)))
                                  end
                              val gLift00 = henselGen (e00Alg, mPoly, g00)
                              fun pow00 (cur, t, accRev) =
                                if t >= cZ then List.rev accRev
                                else pow00 (mul (e00Alg, cur, gLift00), t + 1, applyMatVec (inc00, cur) :: accRev)
                            in
                              pow00 (Elt (#one e00Alg), 0, [])
                            end
                          else
                            let
                              (* Non-commutative division ring zAlg inside e00Alg: project section and cocycle-lift *)
                              val zCols00 = Vector.tabulate (cZ, fn zIdx =>
                                let
                                  val raw = applyMatVec (projCSec, matUnitBar (0, 0, zIdx))
                                  val corn = mul (cAlg, mul (cAlg, e00, raw), e00)
                                  val Elt cornV = corn
                                in
                                  if p = zeroI then
                                    let val m = valOf (RatMat.inverseImage (inc00, mkMatFromCols (cDim, 1, Vector.fromList [cornV]))) in
                                      Vector.tabulate (#dim e00Alg, fn i => RatMat.sub (m, i, 0))
                                    end
                                  else
                                    let
                                      val fctx = mkFpFieldCtx p
                                      val m = valOf (MatCtx.inverseImage fctx (ratMatToFpMat ("AssocAlg.wedderburn", p, inc00),
                                        vecToColMat (Vector.map (fn r => ratToFp ("AssocAlg.wedderburn", p, r)) cornV)))
                                    in
                                      Vector.map fpToRat (colMatToVec (#dim e00Alg, m))
                                    end
                                end)
                              val proj00Sec = mkMatFromCols (#dim e00Alg, cZ, zCols00)
                              val lifted00 = wedderburnLiftCocycle (e00Alg, zAlg, proj00Sec)
                            in
                              List.map (fn x => applyMatVec (inc00, x)) lifted00
                            end
                        val matUnitBasis =
                          List.concat (List.tabulate (k, fn a =>
                            List.concat (List.tabulate (k, fn b =>
                              List.map (fn zg =>
                                let
                                  val ya = Array.sub (yUnits, a)
                                  val xb = Array.sub (xUnits, b)
                                in
                                  mapCToAl (mul (cAlg, mul (cAlg, ya, zg), xb))
                                end) zGenElts))))
                        val _ = rhoRat
                      in
                        {simpleAlg = fac, idem = eIdem, basisInAl = matUnitBasis, toSimpleMat = mkToSimpleMat matUnitBasis}
                      end
                end
            end
        end
      val liftedFactors = ListPair.map liftFactor (dec, idems)
      val rpChain = radPowChainFor (al, rad)
    in
      {rad = rad, radPowers = rpChain, factors = liftedFactors}
    end

  fun intPowLe (base : IntInf.int, exp : int, limit : IntInf.int) : bool =
    let
      fun go (k, acc) =
        if acc > limit then false
        else if k <= 0 then true
        else go (k - 1, IntInf.* (acc, base))
    in
      go (exp, oneI)
    end

  fun allTuplesCtx (fctx : 'a RingCtx.field_ctx, pPrime : IntInf.int, len : int) : 'a list list =
    if len <= 0 then [[]]
    else
      let
        val rCtx = #ring fctx
        val pInt = IntInf.toInt pPrime
        val vals = List.tabulate (pInt, fn i => #fromInt rCtx (IntInf.fromInt i))
        fun go n =
          if n <= 0 then [[]]
          else
            let val subT = go (n - 1) in
              List.concat (List.map (fn v => List.map (fn t => v :: t) subT) vals)
            end
      in
        go len
      end

  fun solveFilteredBimod
        (fctx : 'a RingCtx.field_ctx,
         d : int,
         rDim : int,
         r1F : 'a MatCtx.mat,
         r2F : 'a MatCtx.mat,
         rp1F : 'a MatCtx.mat list,
         rp2F : 'a MatCtx.mat list,
         mul1 : 'a vector * 'a vector -> 'a vector,
         mul2 : 'a vector * 'a vector -> 'a vector,
         homCols : 'a vector vector,
         homDim : int,
         buildFullPhi : 'a MatCtx.mat -> RatMat.t option,
         extraL0Fn : {
           h0Mats : 'a MatCtx.mat vector,
           vIndices : int list,
           projMod2 : 'a MatCtx.mat * int,
           projMod3 : 'a MatCtx.mat * int,
           mulR1 : 'a vector vector vector,
           mulR2 : 'a vector vector vector
         } -> 'a MatCtx.mat list) : RatMat.t option =
    if homDim = 0 then NONE
    else
      let
        val rCtx = #ring fctx
        val pPrime = #characteristic rCtx
        fun vecToL (pv : 'a vector) : 'a MatCtx.mat =
          Vector.tabulate (rDim, fn a =>
            Vector.tabulate (rDim, fn b => Vector.sub (pv, a * rDim + b)))
        val basisLs = List.tabulate (homDim, fn u => vecToL (Vector.sub (homCols, u)))
        val sumL = List.foldl (fn (a, b) => MatCtx.add rCtx (a, b)) (zeroMatCtx fctx (rDim, rDim)) basisLs
        val weightedL =
          let
            fun go ([], _, acc) = acc
              | go (l :: ls, w, acc) =
                  go (ls, w + 1, MatCtx.add rCtx (acc, scaleMatCtx fctx (#fromInt rCtx (IntInf.fromInt w), l)))
          in
            go (basisLs, 1, zeroMatCtx fctx (rDim, rDim))
          end
        fun scanPhi [] = NONE
          | scanPhi (cL :: restC) =
              case buildFullPhi cL of
                SOME res => SOME res
              | NONE => scanPhi restC
        val mPowers = List.length rp1F
      in
        if mPowers <= 1 then
          (* R^2 = 0: every invertible S-bimodule map is an isomorphism *)
          case scanPhi ([sumL, weightedL] @ basisLs) of
            SOME res => SOME res
          | NONE =>
              if pPrime > zeroI andalso intPowLe (pPrime, homDim, IntInf.fromInt 4096) then
                let
                  val tuples = allTuplesCtx (fctx, pPrime, homDim)
                  fun tryTup [] = NONE
                    | tryTup (cs :: rest) =
                        if List.all (#isZero rCtx) cs then tryTup rest
                        else
                          let
                            fun lin ([], [], acc) = acc
                              | lin (c :: cr, b :: br, acc) =
                                  if #isZero rCtx c then lin (cr, br, acc)
                                  else lin (cr, br, MatCtx.add rCtx (acc, scaleMatCtx fctx (c, b)))
                              | lin (_, _, acc) = acc
                            val mat = lin (cs, basisLs, zeroMatCtx fctx (rDim, rDim))
                          in
                            case buildFullPhi mat of
                              SOME res => SOME res
                            | NONE => tryTup rest
                          end
                in
                  tryTup tuples
                end
              else
                let
                  val w64Lim = IntInf.pow (twoI, 64)
                  fun tryRand (rng, tries) =
                    if tries <= 0 then NONE
                    else
                      let
                        fun mk ([], acc, g) = (acc, g)
                          | mk (b :: br, acc, g) =
                              let
                                val (c, g') =
                                  if pPrime = zeroI then
                                    let val (w, nr) = Random.int (~5, 5) g in
                                      (#fromInt rCtx (IntInf.fromInt w), nr)
                                    end
                                  else if IntInf.< (pPrime, w64Lim) then
                                    let val (w, nr) = Random.below (Word64.fromLargeInt pPrime) g in
                                      (#fromInt rCtx (Word64.toLargeInt w), nr)
                                    end
                                  else
                                    let val (w, nr) = Random.word64 g in
                                      (#fromInt rCtx (modPos (Word64.toLargeInt w, pPrime)), nr)
                                    end
                              in
                                mk (br, MatCtx.add rCtx (acc, scaleMatCtx fctx (c, b)), g')
                              end
                        val (cand, rng') = mk (basisLs, zeroMatCtx fctx (rDim, rDim), rng)
                      in
                        case buildFullPhi cand of
                          SOME res => SOME res
                        | NONE => tryRand (rng', tries - 1)
                      end
                in
                  tryRand (Random.fromSeed 0w403, 64)
                end
        else
          (* R^2 <> 0: filtration-layer lifting solver *)
          let
            val r1Cols = matCols (d, r1F)
            val r2Cols = matCols (d, r2F)
            val mulR1 = Vector.tabulate (rDim, fn i =>
              let val vi = Vector.sub (r1Cols, i) in
                Vector.tabulate (rDim, fn j =>
                  colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r1F, vecToColMat (mul1 (vi, Vector.sub (r1Cols, j)))))))
              end)
            val mulR2 = Vector.tabulate (rDim, fn a =>
              let val va = Vector.sub (r2Cols, a) in
                Vector.tabulate (rDim, fn b =>
                  colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r2F, vecToColMat (mul2 (va, Vector.sub (r2Cols, b)))))))
              end)
            fun mulR2Vec (u : 'a vector, v : 'a vector) : 'a vector =
              let
                val acc = Array.array (rDim, #zero rCtx)
                val iz = #isZero rCtx
                fun addScaled (sc, w) =
                  let
                    fun loop k =
                      if k >= rDim then ()
                      else
                        (Array.update (acc, k, #add rCtx (Array.sub (acc, k), #mul rCtx (sc, Vector.sub (w, k))));
                         loop (k + 1))
                  in
                    loop 0
                  end
                fun loopA a =
                  if a >= rDim then ()
                  else
                    let val ua = Vector.sub (u, a) in
                      if iz ua then loopA (a + 1)
                      else
                        let
                          val rowA = Vector.sub (mulR2, a)
                          fun loopB b =
                            if b >= rDim then ()
                            else
                              let val vb = Vector.sub (v, b) in
                                if iz vb then loopB (b + 1)
                                else (addScaled (#mul rCtx (ua, vb), Vector.sub (rowA, b)); loopB (b + 1))
                              end
                        in
                          loopB 0;
                          loopA (a + 1)
                        end
                    end
              in
                loopA 0;
                Vector.tabulate (rDim, fn k => Array.sub (acc, k))
              end
            val rp2Arr = Vector.fromList rp2F
            val projMods = Vector.tabulate (mPowers + 2, fn k =>
              if k = 0 orelse k > mPowers then (idMatCtx fctx rDim, rDim)
              else
                let
                  val rkMat = Vector.sub (rp2Arr, k - 1)
                  val kCols = if Vector.length rkMat = 0 then 0 else Vector.length (Vector.sub (rkMat, 0))
                in
                  if kCols = 0 then (idMatCtx fctx rDim, rDim)
                  else if kCols >= rDim then (zeroMatCtx fctx (0, rDim), 0)
                  else
                    let
                      val rkInR2 = valOf (MatCtx.inverseImage fctx (r2F, rkMat))
                      val (perp, qDim) = kerSafe fctx (kCols, rDim, MatCtx.transpose rkInR2)
                    in
                      (MatCtx.transpose perp, qDim)
                    end
                end)
            val r1SqInR1 = valOf (MatCtx.inverseImage fctx (r1F, List.nth (rp1F, 1)))
            val r1SqCols = if Vector.length r1SqInR1 = 0 then 0 else Vector.length (Vector.sub (r1SqInR1, 0))
            val vIndices =
              let
                fun go (i, curMat, curCols, accRev) =
                  if i >= rDim then List.rev accRev
                  else
                    let
                      val ei = Vector.tabulate (rDim, fn r => if r = i then #one rCtx else #zero rCtx)
                      val inSpan =
                        if curCols = 0 then false
                        else Option.isSome (MatCtx.inverseImage fctx (curMat, vecToColMat ei))
                    in
                      if inSpan then go (i + 1, curMat, curCols, accRev)
                      else
                        let
                          val nextCols = Vector.tabulate (curCols + 1, fn c =>
                            if c < curCols then Vector.sub (matCols (rDim, curMat), c) else ei)
                        in
                          go (i + 1, colsToMat (rDim, nextCols), curCols + 1, i :: accRev)
                        end
                    end
              in
                go (0, r1SqInR1, r1SqCols, [])
              end
            val kMats = Vector.tabulate (mPowers + 1, fn m =>
              if m = 0 then (idMatCtx fctx homDim, homDim)
              else if m >= mPowers then (zeroMatCtx fctx (homDim, 0), 0)
              else
                let
                  val (projP, qDim) = Vector.sub (projMods, m + 1)
                in
                  if qDim = 0 then (idMatCtx fctx homDim, homDim)
                  else
                    let
                      val pbArr = Vector.fromList (List.map (fn bu => MatCtx.mul rCtx (projP, bu)) basisLs)
                      val nEq = qDim * rDim
                      val eqRowsList = List.tabulate (nEq, fn eqIdx =>
                        let
                          val qr = eqIdx div rDim
                          val qc = eqIdx mod rDim
                        in
                          Vector.tabulate (homDim, fn u =>
                            Vector.sub (Vector.sub (Vector.sub (pbArr, u), qr), qc))
                        end)
                    in
                      solveKernelBatched (fctx, homDim, eqRowsList)
                    end
                end)
            val basisArr = Vector.fromList basisLs
            fun coeffsToMat (cs : 'a vector) : 'a MatCtx.mat =
              let
                fun loop (u, acc) =
                  if u >= homDim then acc
                  else
                    let val cu = Vector.sub (cs, u) in
                      if #isZero rCtx cu then loop (u + 1, acc)
                      else loop (u + 1, MatCtx.add rCtx (acc, scaleMatCtx fctx (cu, Vector.sub (basisArr, u))))
                    end
              in
                loop (0, zeroMatCtx fctx (rDim, rDim))
              end
            val hMats = Vector.tabulate (mPowers, fn m =>
              let
                val (kSup, _) = Vector.sub (kMats, m)
                val (kSub, subCols) = Vector.sub (kMats, m + 1)
                val comp = complementColsCtx (fctx, homDim, kSub, subCols, kSup)
              in
                Vector.fromList (List.map coeffsToMat comp)
              end)
            val h0Vec = Vector.sub (hMats, 0)
            val d0 = Vector.length h0Vec
            fun exactDepth (mat : 'a MatCtx.mat) : int =
              let
                fun chk k =
                  if k <= 2 then 2
                  else
                    let val (pk, _) = Vector.sub (projMods, k) in
                      if matIsZeroCtx (fctx, MatCtx.mul rCtx (pk, mat)) then k
                      else chk (k - 1)
                    end
              in
                chk mPowers
              end
            fun solveFromL0 (l0 : 'a MatCtx.mat) : RatMat.t option =
              let
                val (p2, gDim) = Vector.sub (projMods, 2)
              in
                if MatCtx.rank fctx (MatCtx.mul rCtx (p2, l0)) <> gDim then NONE
                else
                  let
                    fun liftStep (m : int, baseL : 'a MatCtx.mat, freeDirs : (int * 'a MatCtx.mat) list) : RatMat.t option =
                      if m >= mPowers then buildFullPhi baseL
                      else
                        let
                          val targetMod = m + 2
                          val (projP, qDim) = Vector.sub (projMods, targetMod)
                          fun solveLinear (curBase : 'a MatCtx.mat, linDirs : (int * 'a MatCtx.mat) list) : RatMat.t option =
                            let
                              val hm = Vector.sub (hMats, m)
                              val extraHm = List.tabulate (Vector.length hm, fn j => (m + 1, Vector.sub (hm, j)))
                              val allDirs = linDirs @ extraHm
                              val nVars = List.length allDirs
                              val dirArr = Vector.fromList (List.map #2 allDirs)
                              val baseCols = matCols (rDim, curBase)
                              val dirColsArr = Vector.map (fn mat => matCols (rDim, mat)) dirArr
                            in
                              if qDim = 0 then liftStep (m + 1, curBase, allDirs)
                              else
                                let
                                  val eqRowsRev = ref ([] : 'a vector list)
                                  val rhsRev = ref ([] : 'a list)
                                  val () = List.app (fn i =>
                                    let
                                      val bi = Vector.sub (baseCols, i)
                                      fun loopJ j =
                                        if j >= rDim then ()
                                        else
                                          let
                                            val bj = Vector.sub (baseCols, j)
                                            val r1ij = Vector.sub (Vector.sub (mulR1, i), j)
                                            val rhsRaw = subVecCtx (fctx, mulR2Vec (bi, bj), matVecMulCtx fctx (curBase, r1ij))
                                            val rhsProj = matVecMulCtx fctx (projP, rhsRaw)
                                            val colProjs = Vector.tabulate (nVars, fn v =>
                                              let
                                                val dv = Vector.sub (dirArr, v)
                                                val dvCols = Vector.sub (dirColsArr, v)
                                                val dvi = Vector.sub (dvCols, i)
                                                val dvj = Vector.sub (dvCols, j)
                                                val raw = subVecCtx (fctx,
                                                  subVecCtx (fctx, matVecMulCtx fctx (dv, r1ij), mulR2Vec (bi, dvj)),
                                                  mulR2Vec (dvi, bj))
                                              in
                                                matVecMulCtx fctx (projP, raw)
                                              end)
                                            fun emitR qr =
                                              if qr >= qDim then ()
                                              else
                                                (rhsRev := Vector.sub (rhsProj, qr) :: !rhsRev;
                                                 eqRowsRev := Vector.tabulate (nVars, fn v =>
                                                   Vector.sub (Vector.sub (colProjs, v), qr)) :: !eqRowsRev;
                                                 emitR (qr + 1))
                                          in
                                            emitR 0;
                                            loopJ (j + 1)
                                          end
                                    in
                                      loopJ 0
                                    end) vIndices
                                  val eqRowsList = List.rev (!eqRowsRev)
                                  val rhsList = List.rev (!rhsRev)
                                  val rhsVec = Vector.fromList rhsList
                                in
                                  if nVars = 0 then
                                    if vecIsZeroCtx fctx rhsVec then liftStep (m + 1, curBase, [])
                                    else NONE
                                  else
                                    case solveAffineBatched (fctx, nVars, eqRowsList, rhsList) of
                                      NONE => NONE
                                    | SOME (y0, kerZ, kerDim) =>
                                        let
                                          fun addLinear (coeffs, initM) =
                                            let
                                              fun loop (v, acc) =
                                                if v >= nVars then acc
                                                else
                                                  let val cv = Vector.sub (coeffs, v) in
                                                    if #isZero rCtx cv then loop (v + 1, acc)
                                                    else loop (v + 1, MatCtx.add rCtx (acc, scaleMatCtx fctx (cv, Vector.sub (dirArr, v))))
                                                  end
                                            in
                                              loop (0, initM)
                                            end
                                          val newBase = addLinear (y0, curBase)
                                          val kerCols = matCols (nVars, kerZ)
                                          val newFree = List.tabulate (kerDim, fn k =>
                                            let val mkMat = addLinear (Vector.sub (kerCols, k), zeroMatCtx fctx (rDim, rDim)) in
                                              (exactDepth mkMat, mkMat)
                                            end)
                                        in
                                          liftStep (m + 1, newBase, newFree)
                                        end
                                end
                            end
                          fun insertSorted ((dep, mat), []) = [(dep, mat)]
                            | insertSorted ((dep, mat), (d1, m1) :: rest) =
                                if dep <= d1 then (dep, mat) :: (d1, m1) :: rest
                                else (d1, m1) :: insertSorted ((dep, mat), rest)
                          val sortedFree = List.foldl insertSorted [] freeDirs
                          fun peelQuad (qdRev, rem) =
                            case rem of
                              [] => (List.rev qdRev, [])
                            | [(d1, m1)] =>
                                if 2 * d1 < targetMod then (List.rev ((d1, m1) :: qdRev), [])
                                else (List.rev qdRev, rem)
                            | (d1, m1) :: (d2, m2) :: rest =>
                                if d1 + d2 < targetMod then peelQuad ((d1, m1) :: qdRev, (d2, m2) :: rest)
                                else (List.rev qdRev, rem)
                          val (quadDirs, linDirs) = peelQuad ([], sortedFree)
                        in
                          case quadDirs of
                            [] => solveLinear (baseL, linDirs)
                          | _ =>
                              let
                                val qLen = List.length quadDirs
                                val qMats = List.map #2 quadDirs
                                fun applyQuad coeffs =
                                  let
                                    fun go ([], [], acc) = acc
                                      | go (c :: cr, qm :: qr, acc) =
                                          if #isZero rCtx c then go (cr, qr, acc)
                                          else go (cr, qr, MatCtx.add rCtx (acc, scaleMatCtx fctx (c, qm)))
                                      | go (_, _, acc) = acc
                                  in
                                    go (coeffs, qMats, baseL)
                                  end
                                fun tryCoeffs [] = NONE
                                  | tryCoeffs (cs :: rest) =
                                      case solveLinear (applyQuad cs, linDirs) of
                                        SOME res => SOME res
                                      | NONE => tryCoeffs rest
                                val zeros = List.tabulate (qLen, fn _ => #zero rCtx)
                              in
                                case solveLinear (baseL, linDirs) of
                                  SOME res => SOME res
                                | NONE =>
                                    if pPrime > zeroI andalso intPowLe (pPrime, qLen, IntInf.fromInt 4096) then
                                      tryCoeffs (allTuplesCtx (fctx, pPrime, qLen))
                                    else
                                      let
                                        val smallCands =
                                          if qLen <= 3 then
                                            let
                                              val vs = [#zero rCtx, #one rCtx, #neg rCtx (#one rCtx)]
                                              fun gen 0 = [[]]
                                                | gen n =
                                                    let val subT = gen (n - 1) in
                                                      List.concat (List.map (fn v => List.map (fn t => v :: t) subT) vs)
                                                    end
                                            in
                                              gen qLen
                                            end
                                          else [zeros]
                                        val w64Lim = IntInf.pow (twoI, 64)
                                        fun genRand (rng, k) =
                                          if k <= 0 then []
                                          else
                                            let
                                              fun mk (n, g, acc) =
                                                if n <= 0 then (List.rev acc, g)
                                                else
                                                  let
                                                    val (c, g') =
                                                      if pPrime = zeroI then
                                                        let val (w, nr) = Random.int (~3, 3) g in (#fromInt rCtx (IntInf.fromInt w), nr) end
                                                      else if IntInf.< (pPrime, w64Lim) then
                                                        let val (w, nr) = Random.below (Word64.fromLargeInt pPrime) g in (#fromInt rCtx (Word64.toLargeInt w), nr) end
                                                      else
                                                        let val (w, nr) = Random.word64 g in (#fromInt rCtx (modPos (Word64.toLargeInt w, pPrime)), nr) end
                                                  in
                                                    mk (n - 1, g', c :: acc)
                                                  end
                                              val (cs, rng') = mk (qLen, rng, [])
                                            in
                                              cs :: genRand (rng', k - 1)
                                            end
                                      in
                                        tryCoeffs (smallCands @ genRand (Random.fromSeed 0w719, 32))
                                      end
                              end
                        end
                  in
                    liftStep (1, l0, [])
                  end
              end
          in
            if d0 = 0 andalso List.length vIndices > 0 then NONE
            else
              let
                val h0List = List.tabulate (d0, fn u => Vector.sub (h0Vec, u))
                val sumH0 = List.foldl (fn (a, b) => MatCtx.add rCtx (a, b)) (zeroMatCtx fctx (rDim, rDim)) h0List
                val weightedH0 =
                  let
                    fun go ([], _, acc) = acc
                      | go (l :: ls, w, acc) =
                          go (ls, w + 1, MatCtx.add rCtx (acc, scaleMatCtx fctx (#fromInt rCtx (IntInf.fromInt w), l)))
                  in
                    go (h0List, 1, zeroMatCtx fctx (rDim, rDim))
                  end
                fun scanL0 [] = NONE
                  | scanL0 (l0 :: rest) =
                      case solveFromL0 l0 of
                        SOME res => SOME res
                      | NONE => scanL0 rest
              in
                case scanL0 ([sumH0, weightedH0] @ h0List) of
                  SOME res => SOME res
                | NONE =>
                    if pPrime > zeroI andalso intPowLe (pPrime, d0, IntInf.fromInt 20000) then
                      let
                        val tuples = allTuplesCtx (fctx, pPrime, d0)
                        fun tryTup [] = NONE
                          | tryTup (cs :: rest) =
                              if List.all (#isZero rCtx) cs then tryTup rest
                              else
                                let
                                  fun lin ([], [], acc) = acc
                                    | lin (c :: cr, b :: br, acc) =
                                        if #isZero rCtx c then lin (cr, br, acc)
                                        else lin (cr, br, MatCtx.add rCtx (acc, scaleMatCtx fctx (c, b)))
                                    | lin (_, _, acc) = acc
                                in
                                  case solveFromL0 (lin (cs, h0List, zeroMatCtx fctx (rDim, rDim))) of
                                    SOME res => SOME res
                                  | NONE => tryTup rest
                                end
                      in
                        tryTup tuples
                      end
                    else
                      let
                        val extraCands = extraL0Fn {
                          h0Mats = h0Vec,
                          vIndices = vIndices,
                          projMod2 = Vector.sub (projMods, 2),
                          projMod3 = Vector.sub (projMods, 3),
                          mulR1 = mulR1,
                          mulR2 = mulR2
                        }
                      in
                        case scanL0 extraCands of
                          SOME res => SOME res
                        | NONE =>
                            let
                              val w64Lim = IntInf.pow (twoI, 64)
                              fun tryRand (rng, tries) =
                                if tries <= 0 then NONE
                                else
                                  let
                                    fun mk ([], acc, g) = (acc, g)
                                      | mk (b :: br, acc, g) =
                                          let
                                            val (c, g') =
                                              if pPrime = zeroI then
                                                let val (w, nr) = Random.int (~3, 3) g in
                                                  (#fromInt rCtx (IntInf.fromInt w), nr)
                                                end
                                              else if IntInf.< (pPrime, w64Lim) then
                                                let val (w, nr) = Random.below (Word64.fromLargeInt pPrime) g in
                                                  (#fromInt rCtx (Word64.toLargeInt w), nr)
                                                end
                                              else
                                                let val (w, nr) = Random.word64 g in
                                                  (#fromInt rCtx (modPos (Word64.toLargeInt w, pPrime)), nr)
                                                end
                                          in
                                            mk (br, MatCtx.add rCtx (acc, scaleMatCtx fctx (c, b)), g')
                                          end
                                    val (cand, rng') = mk (h0List, zeroMatCtx fctx (rDim, rDim), rng)
                                  in
                                    case solveFromL0 cand of
                                      SOME res => SOME res
                                    | NONE => tryRand (rng', tries - 1)
                                  end
                            in
                              tryRand (Random.fromSeed 0w402, 48)
                            end
                      end
              end
          end
      end

  fun isoNonSemisimple (al1 : t, al2 : t) : RatMat.t option =
    let
      val d = #dim al1
      val p = #char al1
      val w1 = wedderburnComplement al1
      val w2 = wedderburnComplement al2
      val rp1 = #radPowers w1
      val rp2 = #radPowers w2
      val fac1 = #factors w1
      val fac2 = #factors w2
      val rDim = RatMat.cols (#rad w1)
    in
      if List.map RatMat.cols rp1 <> List.map RatMat.cols rp2 then NONE
      else if List.length fac1 <> List.length fac2 then NONE
      else
        let
          val m = List.length fac1
          val fac2Arr = Vector.fromList fac2
          val peirceDims1 = Vector.tabulate (m, fn a =>
            Vector.tabulate (m, fn b =>
              let
                val ea = #idem (List.nth (fac1, a))
                val eb = #idem (List.nth (fac1, b))
                val radCols = List.tabulate (rDim, fn j =>
                  Elt (Vector.tabulate (d, fn i => RatMat.sub (#rad w1, i, j))))
                val pVecs = List.map (fn r => let val Elt pv = mul (al1, mul (al1, ea, r), eb) in pv end) radCols
              in
                if p = zeroI then
                  #2 (imageSafe RingCtx.ratFieldCtx (d, rDim, colsToMat (d, Vector.fromList pVecs)))
                else
                  let val fctx = mkFpFieldCtx p in
                    #2 (imageSafe fctx (d, rDim, colsToMat (d, Vector.fromList (List.map (Vector.map (fn r => ratToFp ("AssocAlg.isIsom", p, r))) pVecs))))
                  end
              end))
          val peirceDims2 = Vector.tabulate (m, fn a =>
            Vector.tabulate (m, fn b =>
              let
                val ea = #idem (Vector.sub (fac2Arr, a))
                val eb = #idem (Vector.sub (fac2Arr, b))
                val radCols = List.tabulate (rDim, fn j =>
                  Elt (Vector.tabulate (d, fn i => RatMat.sub (#rad w2, i, j))))
                val pVecs = List.map (fn r => let val Elt pv = mul (al2, mul (al2, ea, r), eb) in pv end) radCols
              in
                if p = zeroI then
                  #2 (imageSafe RingCtx.ratFieldCtx (d, rDim, colsToMat (d, Vector.fromList pVecs)))
                else
                  let val fctx = mkFpFieldCtx p in
                    #2 (imageSafe fctx (d, rDim, colsToMat (d, Vector.fromList (List.map (Vector.map (fn r => ratToFp ("AssocAlg.isIsom", p, r))) pVecs))))
                  end
              end))
          val used2 = Array.array (m, false)
          fun tryMatching (i : int, permRev : (int * RatMat.t) list) : RatMat.t option =
            if i >= m then
              let
                val perm = Vector.fromList (List.rev permRev)
                (* Check Peirce dimensions match *)
                val peirceOk =
                  let
                    fun chk (a, b) =
                      if a >= m then true
                      else if b >= m then chk (a + 1, 0)
                      else if Vector.sub (Vector.sub (peirceDims1, a), b) =
                              Vector.sub (Vector.sub (peirceDims2, #1 (Vector.sub (perm, a))), #1 (Vector.sub (perm, b))) then
                        chk (a, b + 1)
                      else false
                  in
                    chk (0, 0)
                  end
              in
                if not peirceOk then NONE
                else
                  (* Solve S-bimodule filtration-preserving Hom(R_1, R_2) *)
                  let
                    val s1Basis = List.concat (List.map #basisInAl fac1)
                    val s2Basis = List.concat (List.tabulate (m, fn idx =>
                      let
                        val (j2, phiFac) = Vector.sub (perm, idx)
                        val f1Rec = List.nth (fac1, idx)
                        val f2Rec = Vector.sub (fac2Arr, j2)
                        val f2 = #basisInAl f2Rec
                        val sz = List.length f2
                        val f2Arr = Vector.fromList f2
                        val b1 = #toSimpleMat f1Rec
                        val b2 = #toSimpleMat f2Rec
                        val phiLifted =
                          if p = zeroI then
                            let
                              val invB2 = valOf (RatMat.invOpt b2)
                            in
                              RatMat.mul (invB2, RatMat.mul (phiFac, b1))
                            end
                          else
                            let
                              val fctx = mkFpFieldCtx p
                              val rCtx = #ring fctx
                              val b1Fp = ratMatToFpMat ("AssocAlg.isIsom", p, b1)
                              val b2Fp = ratMatToFpMat ("AssocAlg.isIsom", p, b2)
                              val phiFp = ratMatToFpMat ("AssocAlg.isIsom", p, phiFac)
                              val invB2Fp = valOf (MatCtx.invOpt fctx b2Fp)
                              val resFp = MatCtx.mul rCtx (invB2Fp, MatCtx.mul rCtx (phiFp, b1Fp))
                            in
                              fpMatToRatMat (p, sz, sz, resFp)
                            end
                      in
                        List.tabulate (sz, fn colIdx =>
                          let
                            val zeroE = Elt (Vector.tabulate (d, fn _ => Rational.zero))
                            fun sumRows (r, acc) =
                              if r >= sz then acc
                              else sumRows (r + 1, add (al2, acc, scaleElt (al2, RatMat.sub (phiLifted, r, colIdx), Vector.sub (f2Arr, r))))
                          in
                            sumRows (0, zeroE)
                          end)
                      end))
                    val s1Mat = mkMatFromCols (d, List.length s1Basis, Vector.fromList (List.map (fn Elt v => v) s1Basis))
                    val s2Mat = mkMatFromCols (d, List.length s2Basis, Vector.fromList (List.map (fn Elt v => v) s2Basis))
                    val r1Basis = List.tabulate (rDim, fn j => Elt (Vector.tabulate (d, fn i => RatMat.sub (#rad w1, i, j))))
                    val r2Basis = List.tabulate (rDim, fn j => Elt (Vector.tabulate (d, fn i => RatMat.sub (#rad w2, i, j))))
                    val r1Mat = #rad w1
                    val r2Mat = #rad w2
                    val _ = (s1Mat, s2Mat)
                    (* Variables: L in M_{rDim}(K), rDim*rDim variables: var(a, b) = a * rDim + b, L(r1_b) = sum_a L_{a,b} r2_a *)
                    val numVars = rDim * rDim
                    fun solveBimodQ () =
                      let
                        val fctx = RingCtx.ratFieldCtx
                        val rCtx = #ring fctx
                        val r1Q = ratMatToQMat r1Mat
                        val r2Q = ratMatToQMat r2Mat
                        val eqRowsRev = ref ([] : Rational.t vector list)
                        fun addZeroEq (row : Rational.t vector) = eqRowsRev := row :: !eqRowsRev
                        (* S-bimodule constraints *)
                        val () = ListPair.app (fn (s1, s2) =>
                          let
                            fun doLeft b =
                              if b >= rDim then ()
                              else
                                let
                                  val Elt lhsEl = mul (al1, s1, List.nth (r1Basis, b))
                                  val lhsC = colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r1Q, vecToColMat lhsEl)))
                                  val rhsActs = Vector.tabulate (rDim, fn a =>
                                    let val Elt pEl = mul (al2, s2, List.nth (r2Basis, a)) in
                                      colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r2Q, vecToColMat pEl)))
                                    end)
                                  fun emitRow k =
                                    if k >= rDim then ()
                                    else
                                      let
                                        val row = Vector.tabulate (numVars, fn vIdx =>
                                          let
                                            val a = vIdx div rDim
                                            val cIdx = vIdx mod rDim
                                            val t1 = if a = k then Vector.sub (lhsC, cIdx) else Rational.zero
                                            val t2 = if cIdx = b then Vector.sub (Vector.sub (rhsActs, a), k) else Rational.zero
                                          in
                                            Rational.- (t1, t2)
                                          end)
                                      in
                                        addZeroEq row;
                                        emitRow (k + 1)
                                      end
                                in
                                  emitRow 0;
                                  doLeft (b + 1)
                                end
                            fun doRight b =
                              if b >= rDim then ()
                              else
                                let
                                  val Elt lhsEl = mul (al1, List.nth (r1Basis, b), s1)
                                  val lhsC = colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r1Q, vecToColMat lhsEl)))
                                  val rhsActs = Vector.tabulate (rDim, fn a =>
                                    let val Elt pEl = mul (al2, List.nth (r2Basis, a), s2) in
                                      colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r2Q, vecToColMat pEl)))
                                    end)
                                  fun emitRow k =
                                    if k >= rDim then ()
                                    else
                                      let
                                        val row = Vector.tabulate (numVars, fn vIdx =>
                                          let
                                            val a = vIdx div rDim
                                            val cIdx = vIdx mod rDim
                                            val t1 = if a = k then Vector.sub (lhsC, cIdx) else Rational.zero
                                            val t2 = if cIdx = b then Vector.sub (Vector.sub (rhsActs, a), k) else Rational.zero
                                          in
                                            Rational.- (t1, t2)
                                          end)
                                      in
                                        addZeroEq row;
                                        emitRow (k + 1)
                                      end
                                in
                                  emitRow 0;
                                  doRight (b + 1)
                                end
                          in
                            doLeft 0;
                            doRight 0
                          end) (s1Basis, s2Basis)
                        (* Filtration constraints: L(R1^k) <= R2^k *)
                        val () = ListPair.app (fn (rk1, rk2) =>
                          let
                            val k1 = RatMat.cols rk1
                            val k2 = RatMat.cols rk2
                          in
                            if k1 = rDim orelse k1 = 0 then ()
                            else
                              let
                                val rk1InR1 = valOf (MatCtx.inverseImage fctx (r1Q, ratMatToQMat rk1))
                                val rk2InR2 = valOf (MatCtx.inverseImage fctx (r2Q, ratMatToQMat rk2))
                                val perp2 = MatCtx.ker fctx (MatCtx.transpose rk2InR2) (* rDim x (rDim - k2) *)
                                val perpCols = RatMat.cols (qMatToRatMat (rDim, rDim - k2, perp2))
                                fun loopU u =
                                  if u >= k1 then ()
                                  else
                                    let
                                      fun loopP pIdx =
                                        if pIdx >= perpCols then ()
                                        else
                                          let
                                            val row = Vector.tabulate (numVars, fn vIdx =>
                                              let
                                                val a = vIdx div rDim
                                                val b = vIdx mod rDim
                                              in
                                                Rational.* (Vector.sub (Vector.sub (perp2, a), pIdx),
                                                            Vector.sub (Vector.sub (rk1InR1, b), u))
                                              end)
                                          in
                                            addZeroEq row;
                                            loopP (pIdx + 1)
                                          end
                                    in
                                      loopP 0;
                                      loopU (u + 1)
                                    end
                              in
                                loopU 0
                              end
                          end) (rp1, rp2)
                        val (homMat, homDim) = solveKernelBatched (fctx, numVars, List.rev (!eqRowsRev))
                        val homCols = matCols (numVars, homMat)
                        fun vecToL pv =
                          Vector.tabulate (rDim, fn a =>
                            Vector.tabulate (rDim, fn b => Vector.sub (pv, a * rDim + b)))
                        fun buildFullPhi (lMat : Rational.t MatCtx.mat) : RatMat.t option =
                          if MatCtx.rank fctx lMat < rDim then NONE
                          else
                            let
                              val srcCols = Vector.concat [
                                Vector.fromList (List.map (fn Elt v => v) s1Basis),
                                Vector.fromList (List.map (fn Elt v => v) r1Basis)
                              ]
                              val r2OnAl = MatCtx.mul rCtx (r2Q, lMat)
                              val dstCols = Vector.concat [
                                Vector.fromList (List.map (fn Elt v => v) s2Basis),
                                matCols (d, r2OnAl)
                              ]
                              val mSrc = colsToMat (d, srcCols)
                              val mDst = colsToMat (d, dstCols)
                            in
                              case MatCtx.invOpt fctx mSrc of
                                NONE => NONE
                              | SOME invSrc =>
                                  let
                                    val phi = qMatToRatMat (d, d, MatCtx.mul rCtx (mDst, invSrc))
                                    (* Verify algebra homomorphism *)
                                    fun checkMult () =
                                      let
                                        fun mapV (v : Rational.t vector) : elt =
                                          Elt (matVecMulCtx fctx (ratMatToQMat phi, v))
                                        val basisE = Vector.tabulate (d, fn k =>
                                          Vector.tabulate (d, fn r => if r = k then Rational.one else Rational.zero))
                                        fun chk (xIdx, yIdx) =
                                          if xIdx >= d then true
                                          else if yIdx >= d then chk (xIdx + 1, 0)
                                          else
                                            let
                                              val ex = Vector.sub (basisE, xIdx)
                                              val ey = Vector.sub (basisE, yIdx)
                                              val lhs = mapV (let val Elt v = mul (al1, Elt ex, Elt ey) in v end)
                                              val rhs = mul (al2, mapV ex, mapV ey)
                                            in
                                              if lhs = rhs then chk (xIdx, yIdx + 1) else false
                                            end
                                      in
                                        chk (0, 0)
                                      end
                                  in
                                    if checkMult () then SOME phi else NONE
                                  end
                            end
                        fun extraL0Q {h0Mats, vIndices, projMod2, projMod3, mulR1, mulR2} =
                          let
                            val d0 = Vector.length h0Mats
                            val (p2, gDim) = projMod2
                            val (p3, s2Dim) = projMod3
                            val _ = (s2Dim)
                            val mPowers = List.length rp1
                            val rp1InR1 = List.map (fn rk => valOf (MatCtx.inverseImage fctx (r1Q, ratMatToQMat rk))) rp1
                            val (p1_3, s1Dim) =
                              if mPowers < 3 then (idMatCtx fctx rDim, rDim)
                              else
                                let
                                  val rk3 = List.nth (rp1InR1, 2)
                                  val k3c = if Vector.length rk3 = 0 then 0 else Vector.length (Vector.sub (rk3, 0))
                                  val (perp, qd) = kerSafe fctx (k3c, rDim, MatCtx.transpose rk3)
                                in
                                  (MatCtx.transpose perp, qd)
                                end
                            val _ = s1Dim
                            fun mulTabVec (tab : Rational.t vector vector vector, u : Rational.t vector, v : Rational.t vector) =
                              let
                                val acc = Array.array (rDim, Rational.zero)
                                fun loopA a =
                                  if a >= rDim then ()
                                  else
                                    let val ua = Vector.sub (u, a) in
                                      if ua = Rational.zero then loopA (a + 1)
                                      else
                                        let
                                          val rowA = Vector.sub (tab, a)
                                          fun loopB b =
                                            if b >= rDim then ()
                                            else
                                              let val vb = Vector.sub (v, b) in
                                                if vb = Rational.zero then loopB (b + 1)
                                                else
                                                  let
                                                    val w = Vector.sub (rowA, b)
                                                    val sc = Rational.* (ua, vb)
                                                    fun loopK k =
                                                      if k >= rDim then ()
                                                      else
                                                        (Array.update (acc, k, Rational.+ (Array.sub (acc, k), Rational.* (sc, Vector.sub (w, k))));
                                                         loopK (k + 1))
                                                  in
                                                    loopK 0;
                                                    loopB (b + 1)
                                                  end
                                              end
                                        in
                                          loopB 0;
                                          loopA (a + 1)
                                        end
                                    end
                              in
                                loopA 0;
                                Vector.tabulate (rDim, fn k => Array.sub (acc, k))
                              end
                            fun solveBinSquareZero (basisV : Rational.t vector list, mulT, projM) : Rational.t vector list =
                              case basisV of
                                [b0, b1] =>
                                  let
                                    val u00 = matVecMulCtx fctx (projM, mulT (b0, b0))
                                    val u01 = matVecMulCtx fctx (projM, addVecCtx (fctx, mulT (b0, b1), mulT (b1, b0)))
                                    val u11 = matVecMulCtx fctx (projM, mulT (b1, b1))
                                    val len = Vector.length u00
                                    fun findNz r =
                                      if r >= len then ~1
                                      else if Vector.sub (u00, r) <> Rational.zero orelse
                                              Vector.sub (u01, r) <> Rational.zero orelse
                                              Vector.sub (u11, r) <> Rational.zero then r
                                      else findNz (r + 1)
                                    val r0 = findNz 0
                                  in
                                    if r0 < 0 then [b0, b1]
                                    else
                                      let
                                        val c2 = Vector.sub (u00, r0)
                                        val c1 = Vector.sub (u01, r0)
                                        val c0 = Vector.sub (u11, r0)
                                        val candPairsRev = ref ([] : (Rational.t * Rational.t) list)
                                        val () = if c2 = Rational.zero then candPairsRev := (Rational.one, Rational.zero) :: !candPairsRev else ()
                                        val () =
                                          if c0 = Rational.zero andalso c1 = Rational.zero andalso c2 <> Rational.zero then
                                            candPairsRev := (Rational.zero, Rational.one) :: !candPairsRev
                                          else if c0 <> Rational.zero orelse c1 <> Rational.zero then
                                            let
                                              val poly = RatPoly.fromCoeffs (Vector.fromList [c0, c1, c2])
                                              val (_, fcs) = PolyFactor.factorRatPoly poly
                                              fun scanF [] = ()
                                                | scanF ((fp, _) :: rest) =
                                                    (if RatPoly.degree fp = 1 then
                                                       let val rt = Rational.~ (Rational./ (RatPoly.coeff (fp, 0), RatPoly.coeff (fp, 1))) in
                                                         candPairsRev := (rt, Rational.one) :: !candPairsRev
                                                       end
                                                     else ();
                                                     scanF rest)
                                            in
                                              scanF fcs
                                            end
                                          else ()
                                        fun isSqZero (t0, t1) =
                                          let
                                            val vec = Vector.tabulate (rDim, fn k =>
                                              Rational.+ (Rational.* (t0, Vector.sub (b0, k)), Rational.* (t1, Vector.sub (b1, k))))
                                            val sq = matVecMulCtx fctx (projM, mulT (vec, vec))
                                          in
                                            if vecIsZeroCtx fctx sq then SOME vec else NONE
                                          end
                                      in
                                        List.mapPartial isSqZero (List.rev (!candPairsRev))
                                      end
                                  end
                              | _ => []
                          in
                            if gDim <> 2 orelse d0 = 0 then []
                            else
                              let
                                val vBasis = List.map (fn idx =>
                                  Vector.tabulate (rDim, fn r => if r = idx then Rational.one else Rational.zero)) vIndices
                                val vRoots = solveBinSquareZero (vBasis, fn (x, y) => mulTabVec (mulR1, x, y), p1_3)
                                val wSecOpt = MatCtx.inverseImage fctx (p2, idMatCtx fctx 2)
                              in
                                case wSecOpt of
                                  NONE => []
                                | SOME wSec =>
                                    let
                                      val wBasis = List.tabulate (2, fn j => Vector.tabulate (rDim, fn i => Vector.sub (Vector.sub (wSec, i), j)))
                                      val wRoots = solveBinSquareZero (wBasis, fn (x, y) => mulTabVec (mulR2, x, y), p3)
                                      fun constrainRoots (pairs : (Rational.t vector * Rational.t vector) list) : Rational.t MatCtx.mat list =
                                        let
                                          val cRowsRev = ref ([] : Rational.t vector list)
                                          val () = List.app (fn (vr, wr) =>
                                            let
                                              val wMod2 = matVecMulCtx fctx (p2, wr)
                                              val (wPerp, wpCols) = kerSafe fctx (1, 2, Vector.fromList [wMod2])
                                              fun loopC c =
                                                if c >= wpCols then ()
                                                else
                                                  let
                                                    val pVec = Vector.tabulate (2, fn i => Vector.sub (Vector.sub (wPerp, i), c))
                                                    val row = Vector.tabulate (d0, fn u =>
                                                      let
                                                        val h0u = Vector.sub (h0Mats, u)
                                                        val lv = matVecMulCtx fctx (p2, matVecMulCtx fctx (h0u, vr))
                                                      in
                                                        Rational.+ (Rational.* (Vector.sub (pVec, 0), Vector.sub (lv, 0)),
                                                                    Rational.* (Vector.sub (pVec, 1), Vector.sub (lv, 1)))
                                                      end)
                                                  in
                                                    cRowsRev := row :: !cRowsRev;
                                                    loopC (c + 1)
                                                  end
                                            in
                                              loopC 0
                                            end) pairs
                                          val cMat = Vector.fromList (List.rev (!cRowsRev))
                                          val (kerC, kcDim) = kerSafe fctx (Vector.length cMat, d0, cMat)
                                          val kcCols = matCols (d0, kerC)
                                          fun colToH0 cv =
                                            let
                                              fun loop (u, acc) =
                                                if u >= d0 then acc
                                                else loop (u + 1, MatCtx.add rCtx (acc, scaleMatCtx fctx (Vector.sub (cv, u), Vector.sub (h0Mats, u))))
                                            in
                                              loop (0, zeroMatCtx fctx (rDim, rDim))
                                            end
                                          val mats = List.tabulate (kcDim, fn j => colToH0 (Vector.sub (kcCols, j)))
                                          val sumM = List.foldl (fn (a, b) => MatCtx.add rCtx (a, b)) (zeroMatCtx fctx (rDim, rDim)) mats
                                        in
                                          if kcDim = 0 then [] else sumM :: mats
                                        end
                                    in
                                      case (vRoots, wRoots) of
                                        (v0 :: v1 :: _, w0 :: w1 :: _) =>
                                          constrainRoots [(v0, w0), (v1, w1)] @ constrainRoots [(v0, w1), (v1, w0)]
                                      | (v0 :: _, ws) =>
                                          List.concat (List.map (fn wi => constrainRoots [(v0, wi)]) ws)
                                      | _ => []
                                    end
                              end
                          end
                        fun mulQVec (v1 : Rational.t vector, v2 : Rational.t vector) : Rational.t vector =
                          let val Elt res = mul (al1, Elt v1, Elt v2) in res end
                        fun mul2QVec (v1 : Rational.t vector, v2 : Rational.t vector) : Rational.t vector =
                          let val Elt res = mul (al2, Elt v1, Elt v2) in res end
                        val rp1Q = List.map ratMatToQMat rp1
                        val rp2Q = List.map ratMatToQMat rp2
                      in
                        solveFilteredBimod (fctx, d, rDim, r1Q, r2Q, rp1Q, rp2Q, mulQVec, mul2QVec,
                          homCols, homDim, buildFullPhi, extraL0Q)
                      end
                    fun solveBimodFp () =
                      let
                        val fctx = mkFpFieldCtx p
                        val rCtx = #ring fctx
                        val r1Fp = ratMatToFpMat ("AssocAlg.isIsom", p, r1Mat)
                        val r2Fp = ratMatToFpMat ("AssocAlg.isIsom", p, r2Mat)
                        val eqRowsRev = ref ([] : IntInf.int vector list)
                        fun addZeroEq (row : IntInf.int vector) = eqRowsRev := row :: !eqRowsRev
                        val () = ListPair.app (fn (s1, s2) =>
                          let
                            fun doLeft b =
                              if b >= rDim then ()
                              else
                                let
                                  val Elt lhsEl = mul (al1, s1, List.nth (r1Basis, b))
                                  val lhsC = colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r1Fp, vecToColMat (Vector.map Rational.num lhsEl))))
                                  val rhsActs = Vector.tabulate (rDim, fn a =>
                                    let val Elt pEl = mul (al2, s2, List.nth (r2Basis, a)) in
                                      colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r2Fp, vecToColMat (Vector.map Rational.num pEl))))
                                    end)
                                  fun emitRow k =
                                    if k >= rDim then ()
                                    else
                                      let
                                        val row = Vector.tabulate (numVars, fn vIdx =>
                                          let
                                            val a = vIdx div rDim
                                            val cIdx = vIdx mod rDim
                                            val t1 = if a = k then Vector.sub (lhsC, cIdx) else zeroI
                                            val t2 = if cIdx = b then Vector.sub (Vector.sub (rhsActs, a), k) else zeroI
                                          in
                                            modPos (IntInf.- (t1, t2), p)
                                          end)
                                      in
                                        addZeroEq row;
                                        emitRow (k + 1)
                                      end
                                in
                                  emitRow 0;
                                  doLeft (b + 1)
                                end
                            fun doRight b =
                              if b >= rDim then ()
                              else
                                let
                                  val Elt lhsEl = mul (al1, List.nth (r1Basis, b), s1)
                                  val lhsC = colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r1Fp, vecToColMat (Vector.map Rational.num lhsEl))))
                                  val rhsActs = Vector.tabulate (rDim, fn a =>
                                    let val Elt pEl = mul (al2, List.nth (r2Basis, a), s2) in
                                      colMatToVec (rDim, valOf (MatCtx.inverseImage fctx (r2Fp, vecToColMat (Vector.map Rational.num pEl))))
                                    end)
                                  fun emitRow k =
                                    if k >= rDim then ()
                                    else
                                      let
                                        val row = Vector.tabulate (numVars, fn vIdx =>
                                          let
                                            val a = vIdx div rDim
                                            val cIdx = vIdx mod rDim
                                            val t1 = if a = k then Vector.sub (lhsC, cIdx) else zeroI
                                            val t2 = if cIdx = b then Vector.sub (Vector.sub (rhsActs, a), k) else zeroI
                                          in
                                            modPos (IntInf.- (t1, t2), p)
                                          end)
                                      in
                                        addZeroEq row;
                                        emitRow (k + 1)
                                      end
                                in
                                  emitRow 0;
                                  doRight (b + 1)
                                end
                          in
                            doLeft 0;
                            doRight 0
                          end) (s1Basis, s2Basis)
                        val () = ListPair.app (fn (rk1, rk2) =>
                          let
                            val k1 = RatMat.cols rk1
                            val k2 = RatMat.cols rk2
                          in
                            if k1 = rDim orelse k1 = 0 then ()
                            else
                              let
                                val rk1InR1 = valOf (MatCtx.inverseImage fctx (r1Fp, ratMatToFpMat ("AssocAlg.isIsom", p, rk1)))
                                val rk2InR2 = valOf (MatCtx.inverseImage fctx (r2Fp, ratMatToFpMat ("AssocAlg.isIsom", p, rk2)))
                                val perp2 = MatCtx.ker fctx (MatCtx.transpose rk2InR2)
                                val perpCols = if Vector.length perp2 = 0 then 0 else Vector.length (Vector.sub (perp2, 0))
                                fun loopU u =
                                  if u >= k1 then ()
                                  else
                                    let
                                      fun loopP pIdx =
                                        if pIdx >= perpCols then ()
                                        else
                                          let
                                            val row = Vector.tabulate (numVars, fn vIdx =>
                                              let
                                                val a = vIdx div rDim
                                                val b = vIdx mod rDim
                                              in
                                                modPos (IntInf.* (Vector.sub (Vector.sub (perp2, a), pIdx),
                                                                  Vector.sub (Vector.sub (rk1InR1, b), u)), p)
                                              end)
                                          in
                                            addZeroEq row;
                                            loopP (pIdx + 1)
                                          end
                                    in
                                      loopP 0;
                                      loopU (u + 1)
                                    end
                              in
                                loopU 0
                              end
                          end) (rp1, rp2)
                        val (homMat, homDim) = solveKernelBatched (fctx, numVars, List.rev (!eqRowsRev))
                        val homCols = matCols (numVars, homMat)
                        fun vecToL pv =
                          Vector.tabulate (rDim, fn a =>
                            Vector.tabulate (rDim, fn b => Vector.sub (pv, a * rDim + b)))
                        fun buildFullPhi (lMat : IntInf.int MatCtx.mat) : RatMat.t option =
                          if MatCtx.rank fctx lMat < rDim then NONE
                          else
                            let
                              val srcCols = Vector.concat [
                                Vector.fromList (List.map (fn Elt v => Vector.map Rational.num v) s1Basis),
                                Vector.fromList (List.map (fn Elt v => Vector.map Rational.num v) r1Basis)
                              ]
                              val r2OnAl = MatCtx.mul rCtx (r2Fp, lMat)
                              val dstCols = Vector.concat [
                                Vector.fromList (List.map (fn Elt v => Vector.map Rational.num v) s2Basis),
                                matCols (d, r2OnAl)
                              ]
                              val mSrc = colsToMat (d, srcCols)
                              val mDst = colsToMat (d, dstCols)
                            in
                              case MatCtx.invOpt fctx mSrc of
                                NONE => NONE
                              | SOME invSrc =>
                                  let
                                    val phiFp = MatCtx.mul rCtx (mDst, invSrc)
                                    fun checkMult () =
                                      let
                                        fun mapV (v : IntInf.int vector) : elt =
                                          Elt (Vector.map fpToRat (matVecMulCtx fctx (phiFp, v)))
                                        val basisE = Vector.tabulate (d, fn k =>
                                          Vector.tabulate (d, fn r => if r = k then oneI else zeroI))
                                        fun chk (xIdx, yIdx) =
                                          if xIdx >= d then true
                                          else if yIdx >= d then chk (xIdx + 1, 0)
                                          else
                                            let
                                              val ex = Vector.sub (basisE, xIdx)
                                              val ey = Vector.sub (basisE, yIdx)
                                              val e1x = Elt (Vector.map fpToRat ex)
                                              val e1y = Elt (Vector.map fpToRat ey)
                                              val lhs = mapV (let val Elt v = mul (al1, e1x, e1y) in Vector.map Rational.num v end)
                                              val rhs = mul (al2, mapV ex, mapV ey)
                                            in
                                              if lhs = rhs then chk (xIdx, yIdx + 1) else false
                                            end
                                      in
                                        chk (0, 0)
                                      end
                                  in
                                    if checkMult () then SOME (fpMatToRatMat (p, d, d, phiFp)) else NONE
                                  end
                            end
                        fun mulFpVec1 (v1 : IntInf.int vector, v2 : IntInf.int vector) : IntInf.int vector =
                          let val Elt res = mul (al1, Elt (Vector.map fpToRat v1), Elt (Vector.map fpToRat v2)) in
                            Vector.map Rational.num res
                          end
                        fun mulFpVec2 (v1 : IntInf.int vector, v2 : IntInf.int vector) : IntInf.int vector =
                          let val Elt res = mul (al2, Elt (Vector.map fpToRat v1), Elt (Vector.map fpToRat v2)) in
                            Vector.map Rational.num res
                          end
                        val rp1Fp = List.map (fn rm => ratMatToFpMat ("AssocAlg.isIsom", p, rm)) rp1
                        val rp2Fp = List.map (fn rm => ratMatToFpMat ("AssocAlg.isIsom", p, rm)) rp2
                      in
                        solveFilteredBimod (fctx, d, rDim, r1Fp, r2Fp, rp1Fp, rp2Fp, mulFpVec1, mulFpVec2,
                          homCols, homDim, buildFullPhi, fn _ => [])
                      end
                  in
                    if p = zeroI then solveBimodQ () else solveBimodFp ()
                  end
              end
            else
              let
                val s1 = #simpleAlg (List.nth (fac1, i))
                fun tryJ j =
                  if j >= m then NONE
                  else if Array.sub (used2, j) then tryJ (j + 1)
                  else
                    let val s2 = #simpleAlg (Vector.sub (fac2Arr, j)) in
                      if #dim s1 <> #dim s2 then tryJ (j + 1)
                      else
                        case isoSimple (s1, s2) of
                          NONE => tryJ (j + 1)
                        | SOME phi =>
                            (Array.update (used2, j, true);
                             case tryMatching (i + 1, (j, phi) :: permRev) of
                               SOME ans => SOME ans
                             | NONE => (Array.update (used2, j, false); tryJ (j + 1)))
                    end
              in
                tryJ 0
              end
        in
          tryMatching (0, [])
        end
    end

  fun isIsom (al1 : t, al2 : t) : RatMat.t option =
    let
      val d1 = #dim al1
      val d2 = #dim al2
      val p1 = #char al1
      val p2 = #char al2
    in
      if d1 <> d2 orelse p1 <> p2 then NONE
      else if d1 = 1 then SOME (isoDim1 (al1, al2))
      else if #mulTable al1 = #mulTable al2 andalso #one al1 = #one al2 then
        SOME (RatMat.identity d1)
      else if isCommutative al1 <> isCommutative al2 then NONE
      else
        let
          val rad1 = radical al1
          val rad2 = radical al2
          val rDim1 = RatMat.cols rad1
          val rDim2 = RatMat.cols rad2
        in
          if rDim1 <> rDim2 then NONE
          else if #dim (#1 (center al1)) <> #dim (#1 (center al2)) then NONE
          else if rDim1 = 0 then
            let
              val (_, dec1) = simpleDecWithLifts al1
              val (_, dec2) = simpleDecWithLifts al2
              val m1 = List.length dec1
              val m2 = List.length dec2
            in
              if m1 <> m2 then NONE
              else
                let
                  val d = d1
                  val dec2Arr = Vector.fromList dec2
                  val used = Array.array (m2, false)
                  fun matchAll ([], matchedRev) = SOME (List.rev matchedRev)
                    | matchAll ((s1, proj1, _) :: rest1, matchedRev) =
                        let
                          fun tryJ j =
                            if j >= m2 then NONE
                            else if Array.sub (used, j) then tryJ (j + 1)
                            else
                              let val (s2, _, _) = Vector.sub (dec2Arr, j) in
                                if #dim s1 <> #dim s2 then tryJ (j + 1)
                                else
                                  case isoSimple (s1, s2) of
                                    NONE => tryJ (j + 1)
                                  | SOME phi =>
                                      (Array.update (used, j, true);
                                       case matchAll (rest1, (proj1, j, phi) :: matchedRev) of
                                         SOME ans => SOME ans
                                       | NONE => (Array.update (used, j, false); tryJ (j + 1)))
                              end
                        in
                          tryJ 0
                        end
                in
                  case matchAll (dec1, []) of
                    NONE => NONE
                  | SOME matches =>
                      if p1 = zeroI then
                        let
                          val fctx = RingCtx.ratFieldCtx
                          val rCtx = #ring fctx
                          val p1Rows = List.concat (List.map (fn (_, proj1, _) =>
                            List.tabulate (RatMat.rows proj1, fn i =>
                              Vector.tabulate (d, fn c => RatMat.sub (proj1, i, c)))) dec1)
                          val p2Rows = List.concat (List.map (fn (_, proj2, _) =>
                            List.tabulate (RatMat.rows proj2, fn i =>
                              Vector.tabulate (d, fn c => RatMat.sub (proj2, i, c)))) dec2)
                          val p1Mat = Vector.fromList p1Rows
                          val p2Mat = Vector.fromList p2Rows
                          val offsets2 =
                            let
                              fun mkOff (j, cur, acc) =
                                if j >= m2 then Vector.fromList (List.rev acc)
                                else mkOff (j + 1, cur + #dim (#1 (Vector.sub (dec2Arr, j))), cur :: acc)
                            in
                              mkOff (0, 0, [])
                            end
                          val blockRows = Array.tabulate (d, fn _ => Array.array (d, Rational.zero))
                          fun fillBlocks ([], _) = ()
                            | fillBlocks ((proj1, j2, phi) :: ms, off1) =
                                let
                                  val sz = RatMat.rows proj1
                                  val off2 = Vector.sub (offsets2, j2)
                                  fun copy (r, c) =
                                    if r >= sz then ()
                                    else if c >= sz then copy (r + 1, 0)
                                    else
                                      (Array.update (Array.sub (blockRows, off2 + r), off1 + c, RatMat.sub (phi, r, c));
                                       copy (r, c + 1))
                                in
                                  copy (0, 0);
                                  fillBlocks (ms, off1 + sz)
                                end
                          val () = fillBlocks (matches, 0)
                          val blkMat = Vector.tabulate (d, fn r => Array.vector (Array.sub (blockRows, r)))
                        in
                          case MatCtx.invOpt fctx p2Mat of
                            NONE => NONE
                          | SOME invP2 =>
                              SOME (qMatToRatMat (d, d, MatCtx.mul rCtx (invP2, MatCtx.mul rCtx (blkMat, p1Mat))))
                        end
                      else
                        let
                          val fctx = mkFpFieldCtx p1
                          val rCtx = #ring fctx
                          val p1Rows = List.concat (List.map (fn (_, proj1, _) =>
                            List.tabulate (RatMat.rows proj1, fn i =>
                              Vector.tabulate (d, fn c => ratToFp ("AssocAlg.isIsom", p1, RatMat.sub (proj1, i, c))))) dec1)
                          val p2Rows = List.concat (List.map (fn (_, proj2, _) =>
                            List.tabulate (RatMat.rows proj2, fn i =>
                              Vector.tabulate (d, fn c => ratToFp ("AssocAlg.isIsom", p1, RatMat.sub (proj2, i, c))))) dec2)
                          val p1Mat = Vector.fromList p1Rows
                          val p2Mat = Vector.fromList p2Rows
                          val offsets2 =
                            let
                              fun mkOff (j, cur, acc) =
                                if j >= m2 then Vector.fromList (List.rev acc)
                                else mkOff (j + 1, cur + #dim (#1 (Vector.sub (dec2Arr, j))), cur :: acc)
                            in
                              mkOff (0, 0, [])
                            end
                          val blockRows = Array.tabulate (d, fn _ => Array.array (d, zeroI))
                          fun fillBlocks ([], _) = ()
                            | fillBlocks ((proj1, j2, phi) :: ms, off1) =
                                let
                                  val sz = RatMat.rows proj1
                                  val off2 = Vector.sub (offsets2, j2)
                                  fun copy (r, c) =
                                    if r >= sz then ()
                                    else if c >= sz then copy (r + 1, 0)
                                    else
                                      (Array.update (Array.sub (blockRows, off2 + r), off1 + c,
                                         ratToFp ("AssocAlg.isIsom", p1, RatMat.sub (phi, r, c)));
                                       copy (r, c + 1))
                                in
                                  copy (0, 0);
                                  fillBlocks (ms, off1 + sz)
                                end
                          val () = fillBlocks (matches, 0)
                          val blkMat = Vector.tabulate (d, fn r => Array.vector (Array.sub (blockRows, r)))
                        in
                          case MatCtx.invOpt fctx p2Mat of
                            NONE => NONE
                          | SOME invP2 =>
                              SOME (fpMatToRatMat (p1, d, d, MatCtx.mul rCtx (invP2, MatCtx.mul rCtx (blkMat, p1Mat))))
                        end
                end
            end
          else
            (* Try fast monogenic commutative solver first, then general Wedderburn-Malcev + Hom solver *)
            let
              fun tryMonogenic () =
                case isMonogenic al1 of
                  NONE => NONE
                | SOME (g1, m1) =>
                    if not (isCommutative al2) then NONE
                    else
                      let
                        val d = d1
                        val p = p1
                        val (semi2, proj2) = quotient (al2, rad2)
                        val s2Idems = splitEtaleIdempotents semi2
                        val s2Dim = #dim semi2
                        val liftSec2 =
                          if p = zeroI then
                            case RatMat.inverseImage (proj2, RatMat.identity s2Dim) of
                              SOME m => m
                            | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "lift failed")
                          else
                            let
                              val fctx = mkFpFieldCtx p
                              val pFp = ratMatToFpMat ("AssocAlg.isIsom", p, proj2)
                            in
                              case MatCtx.inverseImage fctx (pFp, idMatCtx fctx s2Dim) of
                                SOME m => fpMatToRatMat (p, d, s2Dim, m)
                              | NONE => MathError.raiseError (MathError.Singular, "AssocAlg.isIsom", "lift failed")
                            end
                        fun liftIdem2 (Elt vSemi) =
                          let
                            val v0 = Vector.tabulate (d, fn i =>
                              let
                                fun sumJ (j, acc) =
                                  if j >= s2Dim then acc
                                  else sumJ (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (liftSec2, i, j), Vector.sub (vSemi, j))))
                              in
                                if p = zeroI then sumJ (0, Rational.zero)
                                else fpToRat (modPos (Rational.num (sumJ (0, Rational.zero)), p))
                              end)
                          in
                            liftIdemNewton (al2, Elt v0)
                          end
                        val idems2 = List.map liftIdem2 s2Idems
                        val blocks2 = centralProjWithLifts (al2, idems2)
                        val factors1 =
                          if p = zeroI then #2 (PolyFactor.factorRatPoly m1)
                          else
                            let
                              val intM1 = IntPoly.fromCoeffs (Vector.map Rational.num (RatPoly.toCoeffs m1))
                              val (_, fcs) = PolyCtx.factorModPrime (p, intM1)
                            in
                              List.map (fn (fp, mult) =>
                                (RatPoly.fromCoeffs (Vector.map (fn c => fpToRat (modPos (c, p))) (IntPoly.toCoeffs fp)), mult)) fcs
                            end
                      in
                        if List.length factors1 <> List.length blocks2 then NONE
                        else
                          let
                            val zeroVec = Vector.tabulate (d, fn _ => Rational.zero)
                            fun isZeroInBlk (blk : t, Elt v) =
                              let val db = #dim blk in
                                let fun go i = if i >= db then true else if Rational.isZero (Vector.sub (v, i)) then go (i + 1) else false in go 0 end
                              end
                            fun findBlockGen ((fPoly, eMult), (blk, _, _)) : elt option =
                              let
                                val degF = RatPoly.degree fPoly
                                val db = #dim blk
                              in
                                if db <> degF * eMult then NONE
                                else
                                  let
                                    val radB = radical blk
                                    val rDimB = RatMat.cols radB
                                  in
                                    if rDimB <> degF * (eMult - 1) then NONE
                                    else
                                      let
                                        val (resField, projB) =
                                          if rDimB = 0 then (blk, RatMat.identity db)
                                          else quotient (blk, radB)
                                        val fAlg = tableInit (Vector.tabulate (degF, fn i =>
                                          let
                                            val fCs = RatPoly.toCoeffs fPoly
                                            fun buildCol j =
                                              let
                                                val pPow = RatPoly.fromCoeffs (Vector.tabulate (i + j + 1, fn k =>
                                                  if k = i + j then Rational.one else Rational.zero))
                                                val (_, rem) =
                                                  if p = zeroI then RatPoly.divRem (pPow, fPoly)
                                                  else
                                                    let
                                                      val fctx = mkFpFieldCtx p
                                                      val pFp = Vector.map Rational.num (RatPoly.toCoeffs pPow)
                                                      val fFp = Vector.map Rational.num fCs
                                                      val (_, rFp) = PolyCtx.divRem fctx (pFp, fFp)
                                                    in
                                                      (RatPoly.zero, RatPoly.fromCoeffs (Vector.map fpToRat rFp))
                                                    end
                                              in
                                                Vector.tabulate (degF, fn k => RatPoly.coeff (rem, k))
                                              end
                                          in
                                            mkMatFromCols (degF, degF, Vector.tabulate (degF, buildCol))
                                          end), if p = zeroI then NONE else SOME p)
                                        val isoOpt =
                                          if p = zeroI then isoFieldQ (fAlg, resField)
                                          else isoFieldFp (fAlg, resField)
                                      in
                                        case isoOpt of
                                          NONE => NONE
                                        | SOME phi =>
                                            let
                                              val tCoords =
                                                if degF = 1 then
                                                  let val c0 = RatPoly.coeff (fPoly, 0) in
                                                    Vector.fromList [if p = zeroI then Rational.~ c0 else fpToRat (modPos (IntInf.~ (Rational.num c0), p))]
                                                  end
                                                else Vector.tabulate (degF, fn k => if k = 1 then Rational.one else Rational.zero)
                                              val r0Vec =
                                                if degF = 1 then Vector.tabulate (degF, fn i =>
                                                  Rational.* (Vector.sub (tCoords, 0), Vector.sub (#one resField, i)))
                                                else Vector.tabulate (degF, fn i =>
                                                  let
                                                    fun s (j, acc) =
                                                      if j >= degF then acc
                                                      else s (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (phi, i, j), Vector.sub (tCoords, j))))
                                                  in
                                                    if p = zeroI then s (0, Rational.zero)
                                                    else fpToRat (modPos (Rational.num (s (0, Rational.zero)), p))
                                                  end)
                                              val rLift =
                                                if rDimB = 0 then Elt r0Vec
                                                else
                                                  let
                                                    val sec =
                                                      if p = zeroI then
                                                        valOf (RatMat.inverseImage (projB, RatMat.identity degF))
                                                      else
                                                        let
                                                          val fctx = mkFpFieldCtx p
                                                          val pFp = ratMatToFpMat ("AssocAlg.isIsom", p, projB)
                                                        in
                                                          fpMatToRatMat (p, db, degF, valOf (MatCtx.inverseImage fctx (pFp, idMatCtx fctx degF)))
                                                        end
                                                    val v = Vector.tabulate (db, fn i =>
                                                      let
                                                        fun s (j, acc) =
                                                          if j >= degF then acc
                                                          else s (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (sec, i, j), Vector.sub (r0Vec, j))))
                                                      in
                                                        if p = zeroI then s (0, Rational.zero)
                                                        else fpToRat (modPos (Rational.num (s (0, Rational.zero)), p))
                                                      end)
                                                  in
                                                    Elt v
                                                  end
                                              val rFinal =
                                                if eMult <= 1 then rLift
                                                else
                                                  let
                                                    val radCols = List.tabulate (rDimB, fn j =>
                                                      Elt (Vector.tabulate (db, fn i => RatMat.sub (radB, i, j))))
                                                    val rad2Cols = List.concat (List.map (fn a =>
                                                      List.map (fn b => let val Elt pv = mul (blk, a, b) in pv end) radCols) radCols)
                                                    val rad2BasisOpt =
                                                      if null rad2Cols then NONE
                                                      else if p = zeroI then
                                                        let
                                                          val (im, imC) = imageSafe RingCtx.ratFieldCtx (db, List.length rad2Cols, colsToMat (db, Vector.fromList rad2Cols))
                                                        in
                                                          if imC = 0 then NONE else SOME (qMatToRatMat (db, imC, im))
                                                        end
                                                      else
                                                        let
                                                          val fctx = mkFpFieldCtx p
                                                          val fpCols = Vector.fromList (List.map (Vector.map Rational.num) rad2Cols)
                                                          val (im, imC) = imageSafe fctx (db, List.length rad2Cols, colsToMat (db, fpCols))
                                                        in
                                                          if imC = 0 then NONE else SOME (fpMatToRatMat (p, db, imC, im))
                                                        end
                                                    fun inRad2 (Elt cand) =
                                                      case rad2BasisOpt of
                                                        NONE => isZeroInBlk (blk, Elt cand)
                                                      | SOME r2Mat =>
                                                          if p = zeroI then Option.isSome (RatMat.inverseImage (r2Mat, mkMatFromCols (db, 1, Vector.fromList [cand])))
                                                          else
                                                            let val fctx = mkFpFieldCtx p in
                                                              Option.isSome (MatCtx.inverseImage fctx (ratMatToFpMat ("AssocAlg.isIsom", p, r2Mat), vecToColMat (Vector.map Rational.num cand)))
                                                            end
                                                    val fr = polEval (blk, fPoly, rLift)
                                                  in
                                                    if not (inRad2 fr) then rLift
                                                    else
                                                      let
                                                        fun findNonRad2 [] = rLift
                                                          | findNonRad2 (nElt :: ns) =
                                                              let val cand = add (blk, rLift, nElt) in
                                                                if not (inRad2 (polEval (blk, fPoly, cand))) then cand
                                                                else findNonRad2 ns
                                                              end
                                                      in
                                                        findNonRad2 radCols
                                                      end
                                                  end
                                              val fPowR = pow (blk, polEval (blk, fPoly, rFinal), IntInf.fromInt eMult)
                                            in
                                              if isZeroInBlk (blk, fPowR) then SOME rFinal else NONE
                                            end
                                      end
                                  end
                              end
                            val blkArr = Vector.fromList blocks2
                            val usedBlk = Array.array (List.length blocks2, false)
                            fun matchF ([], accGen) = SOME accGen
                              | matchF (fe :: restF, accGen) =
                                  let
                                    fun tryB j =
                                      if j >= Vector.length blkArr then NONE
                                      else if Array.sub (usedBlk, j) then tryB (j + 1)
                                      else
                                        let val (blk, _, liftBlk) = Vector.sub (blkArr, j) in
                                          case findBlockGen (fe, (blk, liftBlk, liftBlk)) of
                                            NONE => tryB (j + 1)
                                          | SOME rBlk =>
                                              let
                                                val Elt rV = rBlk
                                                val db = #dim blk
                                                val rInAl2 = Elt (Vector.tabulate (d, fn i =>
                                                  let
                                                    fun s (c, acc) =
                                                      if c >= db then acc
                                                      else s (c + 1, Rational.+ (acc, Rational.* (RatMat.sub (liftBlk, i, c), Vector.sub (rV, c))))
                                                  in
                                                    if p = zeroI then s (0, Rational.zero)
                                                    else fpToRat (modPos (Rational.num (s (0, Rational.zero)), p))
                                                  end))
                                              in
                                                Array.update (usedBlk, j, true);
                                                case matchF (restF, add (al2, accGen, rInAl2)) of
                                                  SOME g => SOME g
                                                | NONE => (Array.update (usedBlk, j, false); tryB (j + 1))
                                              end
                                        end
                                  in
                                    tryB 0
                                  end
                          in
                            case matchF (factors1, Elt zeroVec) of
                              NONE => NONE
                            | SOME g2 =>
                                let
                                  fun powMat (alg : t, g : elt) : RatMat.t =
                                    let
                                      fun go (cur, j, colsRev) =
                                        if j >= d then mkMatFromCols (d, d, Vector.fromList (List.rev colsRev))
                                        else
                                          let val Elt cv = cur in
                                            go (mul (alg, cur, g), j + 1, cv :: colsRev)
                                          end
                                    in
                                      go (Elt (#one alg), 0, [])
                                    end
                                  val mat1 = powMat (al1, g1)
                                  val mat2 = powMat (al2, g2)
                                in
                                  if p = zeroI then
                                    case (RatMat.invOpt mat1, RatMat.invOpt mat2) of
                                      (SOME inv1, SOME _) => SOME (RatMat.mul (mat2, inv1))
                                    | _ => NONE
                                  else
                                    let
                                      val fctx = mkFpFieldCtx p
                                      val m1Fp = ratMatToFpMat ("AssocAlg.isIsom", p, mat1)
                                      val m2Fp = ratMatToFpMat ("AssocAlg.isIsom", p, mat2)
                                    in
                                      case (MatCtx.invOpt fctx m1Fp, MatCtx.invOpt fctx m2Fp) of
                                        (SOME inv1, SOME _) => SOME (fpMatToRatMat (p, d, d, MatCtx.mul (#ring fctx) (m2Fp, inv1)))
                                      | _ => NONE
                                    end
                                end
                          end
                      end
            in
              case tryMonogenic () of
                SOME res => SOME res
              | NONE => isoNonSemisimple (al1, al2)
            end
        end
    end

  (* ---- Runtime algebraic context ---- *)

  fun ringCtx (al : t) : elt RingCtx.ring_ctx =
    let
      val d = #dim al
      val p = #char al
      val zeroElt = Elt (Vector.tabulate (d, fn _ => Rational.zero))
      val oneElt = Elt (#one al)
      fun norm x = normalizeCoords ("AssocAlg.ringCtx", al, x)
      fun isZeroFn x =
        let
          val vx = norm x
          fun go i =
            if i >= d then true
            else if Rational.isZero (Vector.sub (vx, i)) then go (i + 1)
            else false
        in
          go 0
        end
      fun equalFn (x, y) = norm x = norm y
      fun compareFn (x, y) =
        let
          val vx = norm x
          val vy = norm y
          fun go i =
            if i >= d then EQUAL
            else
              case Rational.compare (Vector.sub (vx, i), Vector.sub (vy, i)) of
                EQUAL => go (i + 1)
              | ord => ord
        in
          go 0
        end
      fun toStringFn x =
        let
          val vx = norm x
          val strs = List.tabulate (d, fn i => Rational.toString (Vector.sub (vx, i)))
        in
          "[" ^ String.concatWith ", " strs ^ "]"
        end
      fun fromIntFn (n : IntInf.int) : elt =
        let
          val c =
            if p = zeroI then Rational.fromIntInf n
            else fpToRat (modPos (n, p))
        in
          scaleElt (al, c, oneElt)
        end
    in
      {
        name = if p = zeroI then "AssocAlg(Q, dim=" ^ Int.toString d ^ ")"
               else "AssocAlg(F_" ^ IntInf.toString p ^ ", dim=" ^ Int.toString d ^ ")",
        isCommutative = isCommutative al,
        characteristic = p,
        zero = zeroElt,
        one = oneElt,
        isZero = isZeroFn,
        equal = equalFn,
        compare = compareFn,
        toString = toStringFn,
        add = fn (x, y) => add (al, x, y),
        sub = fn (x, y) => sub (al, x, y),
        neg = fn x => neg (al, x),
        mul = fn (x, y) => mul (al, x, y),
        fromInt = fromIntFn,
        invOpt = fn x => isInv (al, x)
      }
    end
end

