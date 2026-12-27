(* Modular symbols on Gamma_0(N) (Manin symbols, Kulkarni Farey symbols and
   hyperbolic polygons, Hecke and Atkin-Lehner operators, eigenform splitting,
   canonical integral lattices, q-expansions, Petersson intersection pairing,
   strong Weil curves) and Pollack-Stevens overconvergent p-adic modular
   symbols & p-adic L-functions.

   Implements: MOD_SYM *)

structure ModSym :> MOD_SYM =
struct
  (* ---- Basic integer, rational, and modular helpers ---- *)

  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val i6 : IntInf.int = IntInf.fromInt 6

  val r0 = Rational.zero
  val r1 = Rational.one
  val r2 = Rational.fromInt 2
  val r6 = Rational.fromInt 6

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.mod (a, m)
    in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    FactorInt.gcd (a, b)

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    FactorInt.lcm (a, b)

  fun gcdInt (a : int, b : int) : int =
    IntInf.toInt (gcdInf (IntInf.fromInt a, IntInf.fromInt b))

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m)
    in
      if g = i1 then modPos (u, m)
      else MathError.raiseError (MathError.DivByZero, "ModSym.invMod", "non-invertible residue")
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then i1
    else
      let
        fun go (base, k, acc) =
          if k = 0 then acc
          else
            let val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
            in go (IntInf.* (base, base), k div 2, acc') end
      in
        go (b, e, i1)
      end

  fun powRat (x : Rational.t, e : int) : Rational.t =
    if e = 0 then r1 else Rational.pow (x, e)

  fun binomInf (n : int, k : int) : IntInf.int =
    if k < 0 orelse k > n then i0
    else
      let
        val kk = if k > n - k then n - k else k
        fun loop (i, acc) =
          if i > kk then acc
          else loop (i + 1, IntInf.div (IntInf.* (acc, IntInf.fromInt (n - kk + i)), IntInf.fromInt i))
      in
        loop (1, i1)
      end

  (* Kronecker symbol (D / a) for integer D and integer a *)
  fun kronecker (d : IntInf.int, a : IntInf.int) : int =
    let
      fun legendreOdd (x : IntInf.int, p : IntInf.int) : int =
        let
          fun loop (u, v, sign) =
            if u = i0 then 0
            else
              let
                fun strip2 (z, s) =
                  if IntInf.mod (z, i2) = i0 then
                    let
                      val v8 = IntInf.mod (v, IntInf.fromInt 8)
                      val s' = if v8 = IntInf.fromInt 3 orelse v8 = IntInf.fromInt 5 then ~s else s
                    in
                      strip2 (IntInf.div (z, i2), s')
                    end
                  else (z, s)
                val (u', s1) = strip2 (u, sign)
              in
                if u' = i1 then s1
                else
                  let
                    val s2 =
                      if IntInf.mod (u', i4) = i3 andalso IntInf.mod (v, i4) = i3
                      then ~s1 else s1
                  in
                    loop (IntInf.mod (v, u'), u', s2)
                  end
              end
        in
          loop (modPos (x, p), p, 1)
        end
    in
      if a = i0 then
        if d = i1 orelse d = IntInf.fromInt (~1) then 1 else 0
      else if a = i1 then 1
      else
        let
          val (aAbs, s0) =
            if IntInf.< (a, i0) then
              (IntInf.~ a, if IntInf.< (d, i0) then ~1 else 1)
            else (a, 1)
          fun strip2A (x, s) =
            if IntInf.mod (x, i2) = i0 then
              if IntInf.mod (d, i2) = i0 then (i0, 0)
              else
                let
                  val d8 = modPos (d, IntInf.fromInt 8)
                  val s' = if d8 = IntInf.fromInt 3 orelse d8 = IntInf.fromInt 5 then ~s else s
                in
                  strip2A (IntInf.div (x, i2), s')
                end
            else (x, s)
          val (aOdd, s1) = strip2A (aAbs, s0)
        in
          if s1 = 0 then 0
          else if aOdd = i1 then s1
          else s1 * legendreOdd (d, aOdd)
        end
    end

  fun psiIndex (n : int) : int =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      val res =
        List.foldl (fn ((p, e), acc) =>
          let
            val pPe1 = powInf (p, e - 1)
          in
            IntInf.* (acc, IntInf.* (pPe1, IntInf.+ (p, i1)))
          end) i1 factors
    in
      IntInf.toInt res
    end

  fun sturmBoundGamma0 (n : int, k : int) : int =
    let
      val idx = psiIndex n
    in
      (k * idx) div 12 + 2
    end

  (* ---- SL_2(Z) and GL_2(Z) matrix helpers ---- *)

  type sl2 = Qfb.sl2

  val sl2Id : sl2 = {u00 = i1, u01 = i0, u10 = i0, u11 = i1}
  val sl2S : sl2 = {u00 = i0, u01 = IntInf.fromInt (~1), u10 = i1, u11 = i0}
  val sl2T : sl2 = {u00 = i1, u01 = i1, u10 = i0, u11 = i1}
  val sl2TInv : sl2 = {u00 = i1, u01 = IntInf.fromInt (~1), u10 = i0, u11 = i1}
  val sl2U : sl2 = {u00 = i0, u01 = IntInf.fromInt (~1), u10 = i1, u11 = i1}
  val sl2U2 : sl2 = {u00 = IntInf.fromInt (~1), u01 = IntInf.fromInt (~1), u10 = i1, u11 = i0}

  fun matMul (a : sl2, b : sl2) : sl2 =
    {
      u00 = IntInf.+ (IntInf.* (#u00 a, #u00 b), IntInf.* (#u01 a, #u10 b)),
      u01 = IntInf.+ (IntInf.* (#u00 a, #u01 b), IntInf.* (#u01 a, #u11 b)),
      u10 = IntInf.+ (IntInf.* (#u10 a, #u00 b), IntInf.* (#u11 a, #u10 b)),
      u11 = IntInf.+ (IntInf.* (#u10 a, #u01 b), IntInf.* (#u11 a, #u11 b))
    }

  fun matInvSl2 (a : sl2) : sl2 =
    {u00 = #u11 a, u01 = IntInf.~ (#u01 a), u10 = IntInf.~ (#u10 a), u11 = #u00 a}

  fun matDet (a : sl2) : IntInf.int =
    IntInf.- (IntInf.* (#u00 a, #u11 a), IntInf.* (#u01 a, #u10 a))

  fun isPslId (a : sl2) : bool =
    ((#u00 a = i1 andalso #u11 a = i1) orelse (#u00 a = IntInf.fromInt (~1) andalso #u11 a = IntInf.fromInt (~1)))
    andalso #u01 a = i0 andalso #u10 a = i0

  fun matNeg (a : sl2) : sl2 =
    {u00 = IntInf.~ (#u00 a), u01 = IntInf.~ (#u01 a), u10 = IntInf.~ (#u10 a), u11 = IntInf.~ (#u11 a)}

  (* Normalize projective rational p/q as reduced (p, q) with q >= 0, (1, 0) for oo *)
  fun cuspToPair (cOpt : Rational.t option) : IntInf.int * IntInf.int =
    case cOpt of
      NONE => (i1, i0)
    | SOME r =>
        if Rational.isZero r then (i0, i1)
        else (Rational.num r, Rational.den r)

  fun pairToCusp (p : IntInf.int, q : IntInf.int) : Rational.t option =
    if q = i0 then NONE
    else SOME (Rational.make (p, q))

  fun actCusp (g : sl2, (p, q) : IntInf.int * IntInf.int) : IntInf.int * IntInf.int =
    let
      val p' = IntInf.+ (IntInf.* (#u00 g, p), IntInf.* (#u01 g, q))
      val q' = IntInf.+ (IntInf.* (#u10 g, p), IntInf.* (#u11 g, q))
    in
      if q' = i0 then (i1, i0)
      else
        let
          val gg = gcdInf (p', q')
          val p'' = IntInf.div (p', gg)
          val q'' = IntInf.div (q', gg)
        in
          if IntInf.< (q'', i0) then (IntInf.~ p'', IntInf.~ q'') else (p'', q'')
        end
    end

  (* ---- Polynomial space V_{k-2} = Q[X, Y]_{k-2} (vectors of length w+1) ---- *)

  type vpoly = Rational.t vector

  fun vZero (w : int) : vpoly = Vector.tabulate (w + 1, fn _ => r0)

  fun vAdd (a : vpoly, b : vpoly) : vpoly =
    Vector.tabulate (Vector.length a, fn i => Rational.+ (Vector.sub (a, i), Vector.sub (b, i)))

  fun vSub (a : vpoly, b : vpoly) : vpoly =
    Vector.tabulate (Vector.length a, fn i => Rational.- (Vector.sub (a, i), Vector.sub (b, i)))

  fun vNeg (a : vpoly) : vpoly =
    Vector.map Rational.~ a

  fun vScale (c : Rational.t, a : vpoly) : vpoly =
    if Rational.isZero c then vZero (Vector.length a - 1)
    else Vector.map (fn x => Rational.* (c, x)) a

  fun vIsZero (a : vpoly) : bool =
    let
      val n = Vector.length a
      fun loop i = if i >= n then true else Rational.isZero (Vector.sub (a, i)) andalso loop (i + 1)
    in
      loop 0
    end

  fun vToRatPoly (a : vpoly) : RatPoly.t = RatPoly.fromCoeffs a

  fun ratPolyToV (w : int, p : RatPoly.t) : vpoly =
    Vector.tabulate (w + 1, fn i => RatPoly.coeff (p, i))

  (* Action matrix of g = [a, b; c, d] on V_w:
     (g . P)(X, Y) = P(d X + b Y, c X + a Y) = sum_i c_i (d X + b Y)^i (c X + a Y)^{w-i}.
     Returns (w+1)x(w+1) matrix M where M[outDeg][inDeg] is coeff of x^outDeg in g . (x^inDeg). *)
  fun vActionMat (w : int, a : IntInf.int, b : IntInf.int, c : IntInf.int, d : IntInf.int)
        : Rational.t array array =
    let
      val dimV = w + 1
      val mat = Array.tabulate (dimV, fn _ => Array.array (dimV, r0))
      val rA = Rational.fromIntInf a
      val rB = Rational.fromIntInf b
      val rC = Rational.fromIntInf c
      val rD = Rational.fromIntInf d
      (* Multiply poly vec p by (alpha*x + beta) *)
      fun mulLin (p : Rational.t array, deg : int, alpha : Rational.t, beta : Rational.t) : Rational.t array =
        let
          val out = Array.array (deg + 2, r0)
          fun loop i =
            if i > deg then ()
            else
              let val v = Array.sub (p, i) in
                if not (Rational.isZero v) then
                  (Array.update (out, i, Rational.+ (Array.sub (out, i), Rational.* (beta, v)));
                   Array.update (out, i + 1, Rational.+ (Array.sub (out, i + 1), Rational.* (alpha, v))))
                else ();
                loop (i + 1)
              end
        in
          loop 0;
          out
        end
      (* Precompute powers of (d*x + b) and (c*x + a) *)
      val powDB = Array.array (dimV, Array.array (1, r1))
      val powCA = Array.array (dimV, Array.array (1, r1))
      fun buildPows i =
        if i > w then ()
        else
          (Array.update (powDB, i, mulLin (Array.sub (powDB, i - 1), i - 1, rD, rB));
           Array.update (powCA, i, mulLin (Array.sub (powCA, i - 1), i - 1, rC, rA));
           buildPows (i + 1))
      val () = buildPows 1
      fun fillCol inDeg =
        if inDeg > w then ()
        else
          let
            val p1 = Array.sub (powDB, inDeg)
            val p2 = Array.sub (powCA, w - inDeg)
            val d1 = inDeg
            val d2 = w - inDeg
            fun loopI i =
              if i > d1 then ()
              else
                let val vi = Array.sub (p1, i) in
                  if not (Rational.isZero vi) then
                    let
                      fun loopJ j =
                        if j > d2 then ()
                        else
                          let val vj = Array.sub (p2, j) in
                            if not (Rational.isZero vj) then
                              let val r = Array.sub (mat, i + j) in
                                Array.update (r, inDeg, Rational.+ (Array.sub (r, inDeg), Rational.* (vi, vj)))
                              end
                            else ();
                            loopJ (j + 1)
                          end
                    in
                      loopJ 0
                    end
                  else ();
                  loopI (i + 1)
                end
          in
            loopI 0;
            fillCol (inDeg + 1)
          end
    in
      fillCol 0;
      mat
    end

  fun vApplyMat (mat : Rational.t array array, v : vpoly) : vpoly =
    let
      val dimV = Vector.length v
    in
      Vector.tabulate (dimV, fn i =>
        let
          val row = Array.sub (mat, i)
          fun loop j acc =
            if j >= dimV then acc
            else
              let val x = Vector.sub (v, j) in
                if Rational.isZero x then loop (j + 1) acc
                else loop (j + 1) (Rational.+ (acc, Rational.* (Array.sub (row, j), x)))
              end
        in
          loop 0 r0
        end)
    end

  fun vAct (w : int, g : sl2, v : vpoly) : vpoly =
    if w = 0 then v
    else vApplyMat (vActionMat (w, #u00 g, #u01 g, #u10 g, #u11 g), v)

  (* Adjoint action for det g > 0: (g^* . P)(X, Y) = P(a X - b Y, -c X + d Y) *)
  fun vActAdj (w : int, g : sl2, v : vpoly) : vpoly =
    if w = 0 then v
    else
      vApplyMat (vActionMat (w, #u11 g, IntInf.~ (#u01 g), IntInf.~ (#u10 g), #u00 g), v)

  (* Star involution: eta = [-1, 0; 0, 1] -> P(X, -Y) = (-1)^(w-j) c_j x^j *)
  fun vActStar (w : int, v : vpoly) : vpoly =
    Vector.tabulate (w + 1, fn j =>
      let val c = Vector.sub (v, j) in
        if (w - j) mod 2 = 1 then Rational.~ c else c
      end)

  (* S = [0, -1; 1, 0]: S . P(X, Y) = P(-Y, X) -> c_j (-1)^{w-j} x^{w-j} *)
  fun vActS (w : int, v : vpoly) : vpoly =
    Vector.tabulate (w + 1, fn j =>
      let val c = Vector.sub (v, w - j) in
        if j mod 2 = 1 then Rational.~ c else c
      end)

  (* SL_2(Z)-invariant pairing on V_w: sum_i (-1)^i / binom(w, i) * a_i * b_{w-i} *)
  fun pairV (w : int, a : vpoly, b : vpoly) : Rational.t =
    let
      fun loop i acc =
        if i > w then acc
        else
          let
            val ai = Vector.sub (a, i)
            val bi = Vector.sub (b, w - i)
          in
            if Rational.isZero ai orelse Rational.isZero bi then loop (i + 1) acc
            else
              let
                val coeff = Rational.make (if i mod 2 = 1 then IntInf.fromInt (~1) else i1, binomInf (w, i))
                val term = Rational.* (coeff, Rational.* (ai, bi))
              in
                loop (i + 1) (Rational.+ (acc, term))
              end
          end
    in
      loop 0 r0
    end

  (* ---- Fast in-place rational linear algebra ---- *)

  (* Nullspace of r x c rational matrix A (represented as Array of rows, modified in-place).
     Returns column basis vectors as Rational.t array vector (length = nullity, each length c). *)
  fun nullspaceRowsInPlace (r : int, c : int, rows : Rational.t array array) : Rational.t vector vector =
    let
      val pivots = Array.array (c, ~1)
      fun elim (rowIdx, colIdx) =
        if rowIdx >= r orelse colIdx >= c then ()
        else
          let
            fun findPiv i =
              if i >= r then ~1
              else if not (Rational.isZero (Array.sub (Array.sub (rows, i), colIdx))) then i
              else findPiv (i + 1)
            val piv = findPiv rowIdx
          in
            if piv = ~1 then elim (rowIdx, colIdx + 1)
            else
              let
                val () =
                  if piv <> rowIdx then
                    let val tmp = Array.sub (rows, rowIdx) in
                      Array.update (rows, rowIdx, Array.sub (rows, piv));
                      Array.update (rows, piv, tmp)
                    end
                  else ()
                val pRow = Array.sub (rows, rowIdx)
                val pv = Array.sub (pRow, colIdx)
                val invPv = Rational.inv pv
                val () =
                  let
                    fun norm j =
                      if j >= c then ()
                      else (Array.update (pRow, j, Rational.* (Array.sub (pRow, j), invPv)); norm (j + 1))
                  in
                    Array.update (pRow, colIdx, r1);
                    norm (colIdx + 1)
                  end
                fun clear i =
                  if i >= r then ()
                  else if i = rowIdx then clear (i + 1)
                  else
                    let
                      val cur = Array.sub (rows, i)
                      val f = Array.sub (cur, colIdx)
                    in
                      if not (Rational.isZero f) then
                        let
                          fun subRow j =
                            if j >= c then ()
                            else
                              let val pvj = Array.sub (pRow, j) in
                                if not (Rational.isZero pvj) then
                                  Array.update (cur, j, Rational.- (Array.sub (cur, j), Rational.* (f, pvj)))
                                else ();
                                subRow (j + 1)
                              end
                        in
                          Array.update (cur, colIdx, r0);
                          subRow (colIdx + 1)
                        end
                      else ();
                      clear (i + 1)
                    end
              in
                clear 0;
                Array.update (pivots, colIdx, rowIdx);
                elim (rowIdx + 1, colIdx + 1)
              end
          end
      val () = elim (0, 0)
      val freeCols =
        let
          fun collect j acc =
            if j < 0 then acc
            else if Array.sub (pivots, j) = ~1 then collect (j - 1) (j :: acc)
            else collect (j - 1) acc
        in
          collect (c - 1) []
        end
    in
      Vector.fromList (List.map (fn fc =>
        let
          val vec = Array.array (c, r0)
          val () = Array.update (vec, fc, r1)
          fun fill j =
            if j >= c then ()
            else
              let val pr = Array.sub (pivots, j) in
                if pr <> ~1 then
                  Array.update (vec, j, Rational.~ (Array.sub (Array.sub (rows, pr), fc)))
                else ();
                fill (j + 1)
              end
        in
          fill 0;
          Array.vector vec
        end) freeCols)
    end

  (* Given full-column-rank matrix B (m x k) and matrix W (m x s) with im(W) <= im(B),
     solve B * X = W for X (k x s). *)
  fun expressInBasis (b : RatMat.t, w : RatMat.t) : RatMat.t =
    let
      val k = RatMat.cols b
      val s = RatMat.cols w
    in
      if k = 0 orelse s = 0 then
        RatMat.fromRows (Vector.tabulate (k, fn _ => Vector.tabulate (s, fn _ => r0)))
      else
        case RatMat.inverseImage (b, w) of
          SOME x => x
        | NONE => MathError.raiseError (MathError.DimensionMismatch, "ModSym.expressInBasis", "subspace mismatch")
    end

  (* Restrict linear operator T (d x d on space) to subspace B (d x k) *)
  fun restrictOp (tMat : RatMat.t, bMat : RatMat.t) : RatMat.t =
    let
      val k = RatMat.cols bMat
    in
      if k = 0 then RatMat.fromRows (Vector.fromList [])
      else expressInBasis (bMat, RatMat.mul (tMat, bMat))
    end

  (* Eval RatPoly at square RatMat via Horner's method *)
  fun evalPolyMat (p : RatPoly.t, a : RatMat.t) : RatMat.t =
    let
      val n = RatMat.rows a
      val d = RatPoly.degree p
    in
      if n = 0 then a
      else if d < 0 then RatMat.scale (r0, a)
      else
        let
          val idN = RatMat.identity n
          fun loop (k, acc) =
            if k < 0 then acc
            else
              let
                val ck = RatPoly.coeff (p, k)
                val scaledId = RatMat.scale (ck, idN)
                val acc' = RatMat.add (RatMat.mul (acc, a), scaledId)
              in
                loop (k - 1, acc')
              end
        in
          loop (d - 1, RatMat.scale (RatPoly.coeff (p, d), idN))
        end
    end

  (* Complementary subspace of E inside M given operator A that is 0 on E and invertible on S *)
  fun matImageRat (a : RatMat.t) : RatMat.t =
    if RatMat.rows a = 0 orelse RatMat.cols a = 0 then a
    else RatMat.image a

  (* ---- P^1(Z/NZ) Coset Table ---- *)

  type coset_table = {
    level : int,
    numCosets : int,
    reps : sl2 vector,
    (* Fast lookup: given (c, d) with gcd(c, d, N) = 1, returns coset index in [0, numCosets) *)
    divs : int vector,
    divIndex : int vector, (* N+1 -> index into divs, ~1 if not divisor *)
    offsets : int vector,  (* starting index in reps for each divisor d | N *)
    mults : int vector,    (* m = N / d for each divisor *)
    permS : int vector,
    permU : int vector,
    permU2 : int vector,
    permStar : int vector
  }

  fun buildCosetTable (n : int) : coset_table =
    if n = 1 then
      {
        level = 1,
        numCosets = 1,
        reps = Vector.fromList [sl2Id],
        divs = Vector.fromList [1],
        divIndex = Vector.fromList [~1, 0],
        offsets = Vector.fromList [0],
        mults = Vector.fromList [1],
        permS = Vector.fromList [0],
        permU = Vector.fromList [0],
        permU2 = Vector.fromList [0],
        permStar = Vector.fromList [0]
      }
    else
      let
        val nInf = IntInf.fromInt n
        val divsVec = FactorInt.divisors nInf
        val divs = Vector.map IntInf.toInt divsVec
        val numDivs = Vector.length divs
        val divIdxArr = Array.array (n + 1, ~1)
        val () = Vector.appi (fn (i, d) => Array.update (divIdxArr, d, i)) divs
        val divIndex = Array.vector divIdxArr
        val mults = Vector.map (fn d => n div d) divs
        val offArr = Array.array (numDivs, 0)
        val repListRef : sl2 list ref = ref []
        val countRef = ref 0
        (* For each d | N (including d = N), m = N / d:
           enumerate c in 0..m-1 with gcd(c, gcd(d, m)) = 1 *)
        val () = Vector.appi (fn (di, d) =>
          let
            val m = Vector.sub (mults, di)
            val gdm = gcdInt (d, m)
            val () = Array.update (offArr, di, !countRef)
            fun loopC c =
              if c >= m then ()
              else
                if gcdInt (c, gdm) = 1 then
                  let
                    (* Lift c mod m to cLift with gcd(cLift, d) = 1 *)
                    fun findLift k =
                      let
                        val cTry = c + k * m
                        val cActual = if cTry = 0 andalso d > 1 then m else cTry
                      in
                        if gcdInt (cActual, d) = 1 then cActual
                        else findLift (k + 1)
                      end
                    val cLift = if d = 1 then c else if c = 0 andalso m = 1 then 1 else findLift 0
                    val dActual = if d = n then 0 else d
                    val cInf = IntInf.fromInt cLift
                    val dInf = IntInf.fromInt dActual
                    (* Solve u * cInf + v * dInf = 1 -> mat = [v, -u; cInf, dInf], det = v*dInf + u*cInf = 1 *)
                    val {g, u, v} = FactorInt.gcdExt (cInf, dInf)
                    val _ = if g <> i1 then MathError.raiseError (MathError.Domain, "ModSym.cosets", "internal gcdExt failure") else ()
                    val mat : sl2 = {u00 = v, u01 = IntInf.~ u, u10 = cInf, u11 = dInf}
                  in
                    repListRef := mat :: !repListRef;
                    countRef := !countRef + 1;
                    loopC (c + 1)
                  end
                else loopC (c + 1)
          in
            loopC 0
          end) divs
        val reps = Vector.fromList (List.rev (!repListRef))
        val numCosets = !countRef
        val offsets = Array.vector offArr
        (* Lookup table within each divisor block:
           for each di, array of size m mapping c -> coset idx (~1 if invalid) *)
        val cMap = Vector.tabulate (numDivs, fn di =>
          let
            val d = Vector.sub (divs, di)
            val m = Vector.sub (mults, di)
            val gdm = gcdInt (d, m)
            val arr = Array.array (m, ~1)
            val idxRef = ref (Vector.sub (offsets, di))
            fun fill c =
              if c >= m then ()
              else
                if gcdInt (c, gdm) = 1 then
                  (Array.update (arr, c, !idxRef); idxRef := !idxRef + 1; fill (c + 1))
                else fill (c + 1)
          in
            fill 0;
            Array.vector arr
          end)
        fun lookup (c : IntInf.int, d : IntInf.int) : int =
          let
            val dMod = IntInf.toInt (modPos (d, nInf))
            val d' = if dMod = 0 then n else gcdInt (dMod, n)
            val di = Vector.sub (divIndex, d')
            val m = Vector.sub (mults, di)
          in
            if m = 1 then Vector.sub (offsets, di)
            else
              let
                val mInf = IntInf.fromInt m
                val d0 = IntInf.fromInt (dMod div d')
                val u = invMod (d0, mInf)
                val c' = IntInf.toInt (modPos (IntInf.* (c, u), mInf))
              in
                Vector.sub (Vector.sub (cMap, di), c')
              end
          end
        val permS = Vector.tabulate (numCosets, fn i =>
          let val g = matMul (Vector.sub (reps, i), sl2S)
          in lookup (#u10 g, #u11 g) end)
        val permU = Vector.tabulate (numCosets, fn i =>
          let val g = matMul (Vector.sub (reps, i), sl2U)
          in lookup (#u10 g, #u11 g) end)
        val permU2 = Vector.tabulate (numCosets, fn i =>
          let val g = matMul (Vector.sub (reps, i), sl2U2)
          in lookup (#u10 g, #u11 g) end)
        val permStar = Vector.tabulate (numCosets, fn i =>
          let val g = Vector.sub (reps, i)
          in lookup (#u10 g, IntInf.~ (#u11 g)) end)
      in
        {
          level = n,
          numCosets = numCosets,
          reps = reps,
          divs = divs,
          divIndex = divIndex,
          offsets = offsets,
          mults = mults,
          permS = permS,
          permU = permU,
          permU2 = permU2,
          permStar = permStar
        }
      end

  fun lookupCoset (ct : coset_table, g : sl2) : int =
    if #level ct = 1 then 0
    else
      let
        val nInf = IntInf.fromInt (#level ct)
        val dMod = IntInf.toInt (modPos (#u11 g, nInf))
        val d' = if dMod = 0 then #level ct else gcdInt (dMod, #level ct)
        val di = Vector.sub (#divIndex ct, d')
        val m = Vector.sub (#mults ct, di)
      in
        if m = 1 then Vector.sub (#offsets ct, di)
        else
          let
            val mInf = IntInf.fromInt m
            val d0 = IntInf.fromInt (dMod div d')
            val u = invMod (d0, mInf)
            val c' = IntInf.toInt (modPos (IntInf.* (#u10 g, u), mInf))
            val d = Vector.sub (#divs ct, di)
            val gdm = gcdInt (d, m)
            (* Count valid residues < c' in O(c')? Even faster: binary or direct scan;
               wait: store cMap? We can store cMap inside coset_table! Let's check: *)
            fun countBefore (x, acc) =
              if x >= c' then acc
              else if gcdInt (x, gdm) = 1 then countBefore (x + 1, acc + 1)
              else countBefore (x + 1, acc)
          in
            Vector.sub (#offsets ct, di) + countBefore (0, 0)
          end
      end

  (* ---- Kulkarni Farey Symbol, Polygon, Triangulation, pathGens, pathLog ---- *)

  datatype edge_kind =
      EdgePaired of int * sl2 (* partner edge idx, side-pairing matrix *)
    | EdgeEven of sl2         (* order 2 elliptic matrix *)
    | EdgeOdd of sl2          (* order 3 elliptic matrix *)

  type farey_edge = {
    p1 : IntInf.int, q1 : IntInf.int,
    p2 : IntInf.int, q2 : IntInf.int,
    mat : sl2,   (* M_i = [-p1, p2; -q1, q2] for i >= 2; [1,0;0,1] or [-1,1;-1,0] for i=0,1 *)
    kind : edge_kind
  }

  (* Binary tree of Farey subdivisions in [0, 1] for Stern-Brocot coset decomposition *)
  datatype sb_node =
      SbLeaf of int (* edge index >= 2 in farey_edge array *)
    | SbSplit of {
        p1 : IntInf.int, q1 : IntInf.int,
        pm : IntInf.int, qm : IntInf.int,
        p2 : IntInf.int, q2 : IntInf.int,
        left : sb_node,
        right : sb_node
      }

  type farey_poly = {
    cusps : Rational.t option vector,
    pairing : int vector,
    gens : Qfb.sl2 vector
  }

  type farey_data = {
    level : int,
    poly : farey_poly,
    edges : farey_edge vector,
    sbTree : sb_node option,
    (* Basis generators for pathGens / pathLog: (edgeIdx, genMatrix, order: 0=inf, 2=even, 3=odd) *)
    genInfo : (int * sl2 * int) vector,
    (* For each edge i, (genIdx1BasedWithSign) that maps P across e_i into exterior *)
    relMat : IntMat.t
  }

  (* Build Kulkarni Farey symbol & polygon for Gamma_0(N) *)
  fun computeFareyData (n : int) : farey_data =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "ModSym.farey", "level must be >= 1")
    else if n = 1 then
      let
        val g0 : sl2 = {u00 = i0, u01 = i1, u10 = IntInf.fromInt (~1), u11 = i0}
        val g1 : sl2 = {u00 = i0, u01 = IntInf.fromInt (~1), u10 = i1, u11 = IntInf.fromInt (~1)}
        val poly : farey_poly = {
          cusps = Vector.fromList [NONE, SOME r0],
          pairing = Vector.fromList [0, 1],
          gens = Vector.fromList [g0, g1]
        }
        val e0 : farey_edge = {p1 = i1, q1 = i0, p2 = i0, q2 = i1, mat = sl2Id, kind = EdgeEven g0}
        val e1 : farey_edge = {p1 = i0, q1 = i1, p2 = i1, q2 = i0, mat = sl2S, kind = EdgeOdd g1}
        val relMat = IntMat.fromRows (Vector.fromList [
          Vector.fromList [i2, i0],
          Vector.fromList [i0, i3]
        ])
      in
        {
          level = 1,
          poly = poly,
          edges = Vector.fromList [e0, e1],
          sbTree = NONE,
          genInfo = Vector.fromList [(0, g0, 2), (1, g1, 3)],
          relMat = relMat
        }
      end
    else
      let
        val nInf = IntInf.fromInt n
        (* Each open/closed interval in [0, 1] *)
        datatype iv_status = Open | ClosedEven | ClosedOdd | ClosedPair of int
        type iv = {
          id : int,
          p1 : IntInf.int, q1 : IntInf.int,
          p2 : IntInf.int, q2 : IntInf.int,
          status : iv_status ref
        }
        (* Represent tree of subdivisions by keeping a mutable node per interval id *)
        datatype iv_tree = Leaf of int | Node of iv_tree * iv_tree * IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int
        val nextId = ref 1
        val ivList : iv list ref = ref []
        val treeMap : (int * iv_tree ref) list ref = ref []
        fun newIv (p1, q1, p2, q2) : iv =
          let
            val id = !nextId
            val () = nextId := id + 1
            val v = {id = id, p1 = p1, q1 = q1, p2 = p2, q2 = q2, status = ref Open}
          in
            ivList := v :: !ivList;
            treeMap := (id, ref (Leaf id)) :: !treeMap;
            v
          end
        fun getTreeRef id =
          case List.find (fn (k, _) => k = id) (!treeMap) of
            SOME (_, r) => r
          | NONE => MathError.raiseError (MathError.Domain, "ModSym.farey", "internal tree ref missing")
        val rootIv = newIv (i0, i1, i1, i1)
        val rootTreeRef = getTreeRef (#id rootIv)

        fun isEven (q1, q2) =
          IntInf.mod (IntInf.+ (IntInf.* (q1, q1), IntInf.* (q2, q2)), nInf) = i0
        fun isOdd (q1, q2) =
          IntInf.mod (IntInf.+ (IntInf.* (q1, q1), IntInf.+ (IntInf.* (q1, q2), IntInf.* (q2, q2))), nInf) = i0
        fun isPair (q1, q2, q1', q2') =
          IntInf.mod (IntInf.+ (IntInf.* (q1, q1'), IntInf.* (q2, q2')), nInf) = i0

        fun tryClose (v : iv) : bool =
          case !(#status v) of
            Open =>
              if isEven (#q1 v, #q2 v) then (#status v := ClosedEven; true)
              else if isOdd (#q1 v, #q2 v) then (#status v := ClosedOdd; true)
              else
                let
                  fun findPartner [] = NONE
                    | findPartner (w :: ws) =
                        if #id w <> #id v andalso !(#status w) = Open
                           andalso isPair (#q1 v, #q2 v, #q1 w, #q2 w)
                        then SOME w
                        else findPartner ws
                in
                  case findPartner (!ivList) of
                    SOME w =>
                      (#status v := ClosedPair (#id w);
                       #status w := ClosedPair (#id v);
                       true)
                  | NONE => false
                end
          | _ => true

        val _ = tryClose rootIv

        fun step () =
          let
            val opens = List.filter (fn v => !(#status v) = Open) (!ivList)
          in
            case opens of
              [] => ()
            | first :: rest =>
                let
                  fun sumQ (v : iv) = IntInf.+ (#q1 v, #q2 v)
                  val best = List.foldl (fn (v, b) =>
                    if IntInf.< (sumQ v, sumQ b) then v else b) first rest
                  val pm = IntInf.+ (#p1 best, #p2 best)
                  val qm = IntInf.+ (#q1 best, #q2 best)
                  val lIv = newIv (#p1 best, #q1 best, pm, qm)
                  val rIv = newIv (pm, qm, #p2 best, #q2 best)
                  val tRef = getTreeRef (#id best)
                  val ltRef = getTreeRef (#id lIv)
                  val rtRef = getTreeRef (#id rIv)
                in
                  tRef := Node (!ltRef, !rtRef, #p1 best, #q1 best, pm, qm, #p2 best, #q2 best);
                  (* Remove best from ivList *)
                  ivList := List.filter (fn v => #id v <> #id best) (!ivList);
                  ignore (tryClose lIv);
                  ignore (tryClose rIv);
                  step ()
                end
          end
        val () = step ()

        (* Collect leaves in left-to-right order *)
        fun flatten (trRef : iv_tree ref) : iv list =
          case !trRef of
            Leaf id =>
              (case List.find (fn v => #id v = id) (!ivList) of
                SOME v => [v]
              | NONE => [])
          | Node (lt, rt, _, _, _, _, _, _) =>
              let
                fun findLeafNodes (Leaf id) =
                      (case List.find (fn v => #id v = id) (!ivList) of
                        SOME v => [v] | NONE => [])
                  | findLeafNodes (Node (l, r, _, _, _, _, _, _)) =
                      findLeafNodes l @ findLeafNodes r
              in
                findLeafNodes lt @ findLeafNodes rt
              end
        (* Wait: flatten using treeMap directly because iv_tree captured !ltRef at split time!
           Let's traverse via iv id lookup in treeMap so sub-splits are seen! *)
        fun flattenId (id : int) : iv list =
          let val tr = !(getTreeRef id) in
            case tr of
              Leaf lid =>
                (case List.find (fn v => #id v = lid) (!ivList) of
                  SOME v => [v] | NONE => [])
            | Node _ => []
          end
        (* Actually, ivList contains ONLY the final closed leaf intervals! Just sort ivList by p1/q1 < p1'/q1'! *)
        fun cmpIv (a : iv, b : iv) : order =
          IntInf.compare (IntInf.* (#p1 a, #q1 b), IntInf.* (#p1 b, #q1 a))
        fun sortIvs [] = []
          | sortIvs (x :: xs) =
              let
                val (ls, rs) = List.partition (fn y => cmpIv (y, x) = LESS) xs
              in
                sortIvs ls @ [x] @ sortIvs rs
              end
        val sortedLeaves = sortIvs (!ivList)
        val numZeroOne = List.length sortedLeaves
        val totalEdges = 2 + numZeroOne
        (* Edge index mapping from iv.id -> edge index in [2, totalEdges) *)
        val idToEdge =
          let
            fun build (_, []) = []
              | build (idx, v :: vs) = (#id v, idx) :: build (idx + 1, vs)
          in
            build (2, sortedLeaves)
          end
        fun findEdgeById id =
          case List.find (fn (k, _) => k = id) idToEdge of
            SOME (_, idx) => idx
          | NONE => 0

        (* Build sb_node matching final tree *)
        fun buildSb (tr : iv_tree) : sb_node =
          case tr of
            Leaf id =>
              let val trNow = !(getTreeRef id) in
                case trNow of
                  Leaf lid => SbLeaf (findEdgeById lid)
                | Node _ => buildSb trNow
              end
          | Node (l, r, p1, q1, pm, qm, p2, q2) =>
              SbSplit {
                p1 = p1, q1 = q1, pm = pm, qm = qm, p2 = p2, q2 = q2,
                left = buildSb l, right = buildSb r
              }
        val sbTree = buildSb (!rootTreeRef)

        (* Edge matrices M_i:
           e_0: 1 -> oo: [-1, 1; -1, 0], paired with e_1, gen = T^-1 (or [-1,-1;0,-1])
           e_1: oo -> 0: [1, 0; 0, 1], paired with e_0, gen = T^-1 = [1,-1;0,1] (Wait: T maps [0, oo] -> [1, oo])
           e_i (i >= 2): p1/q1 -> p2/q2, M_i = [-p1, p2; -q1, q2] *)
        val m0 : sl2 = {u00 = IntInf.fromInt (~1), u01 = i1, u10 = IntInf.fromInt (~1), u11 = i0}
        val g0 : sl2 = {u00 = i1, u01 = i1, u10 = i0, u11 = i1} (* T *)
        val g1 : sl2 = {u00 = i1, u01 = IntInf.fromInt (~1), u10 = i0, u11 = i1} (* T^-1 *)
        val e0 : farey_edge = {p1 = i1, q1 = i1, p2 = i1, q2 = i0, mat = m0, kind = EdgePaired (1, g0)}
        val e1 : farey_edge = {p1 = i1, q1 = i0, p2 = i0, q2 = i1, mat = sl2Id, kind = EdgePaired (0, g1)}
        val leafMats = Vector.fromList (List.map (fn v =>
          {u00 = IntInf.~ (#p1 v), u01 = #p2 v, u10 = IntInf.~ (#q1 v), u11 = #q2 v} : sl2) sortedLeaves)
        fun getEdgeMat i =
          if i = 0 then m0 else if i = 1 then sl2Id else Vector.sub (leafMats, i - 2)
        fun listMapi f xs =
          let
            fun go (_, []) = []
              | go (k, y :: ys) = f (k, y) :: go (k + 1, ys)
          in
            go (0, xs)
          end
        val leafEdges = listMapi (fn (idx0, v) =>
          let
            val i = idx0 + 2
            val mi = Vector.sub (leafMats, idx0)
            val miInv = matInvSl2 mi
            val kind =
              case !(#status v) of
                ClosedEven =>
                  let val g = matMul (mi, matMul (matInvSl2 sl2S, miInv))
                  in EdgeEven g end
              | ClosedOdd =>
                  let val stInv : sl2 = {u00 = i1, u01 = i1, u10 = IntInf.fromInt (~1), u11 = i0}
                      val g = matMul (mi, matMul (stInv, miInv))
                  in EdgeOdd g end
              | ClosedPair partnerId =>
                  let
                    val j = findEdgeById partnerId
                    val mj = getEdgeMat j
                    (* g maps e_i -> -e_j (or e_j -> -e_i): g_i = M_i * S^-1 * M_j^-1, g_j = g_i^-1 *)
                    val g =
                      if i < j then matMul (mi, matMul (matInvSl2 sl2S, matInvSl2 mj))
                      else matMul (mj, matMul (matInvSl2 sl2S, miInv))
                    val gActual = if i < j then g else matInvSl2 g
                  in
                    EdgePaired (j, gActual)
                  end
              | Open => MathError.raiseError (MathError.Domain, "ModSym.farey", "open interval remained")
          in
            {p1 = #p1 v, q1 = #q1 v, p2 = #p2 v, q2 = #q2 v, mat = mi, kind = kind}
          end) sortedLeaves
        val edges = Vector.fromList (e0 :: e1 :: leafEdges)
        val cusps = Vector.tabulate (totalEdges, fn i =>
          if i = 0 then NONE
          else if i = 1 then SOME r0
          else
            let val e = Vector.sub (edges, i) in
              pairToCusp (#p2 e, #q2 e)
            end)
        (* Double check cusps for N=11 (totalEdges=6):
           i=0: NONE (oo)
           i=1: SOME 0
           i=2: e_2.p2/q2 = 1/3
           i=3: e_3.p2/q2 = 1/2
           i=4: e_4.p2/q2 = 2/3
           i=5: e_5.p2/q2 = 1/1
           -> [NONE, SOME 0, SOME 1/3, SOME 1/2, SOME 2/3, SOME 1]! *)
        val pairing = Vector.tabulate (totalEdges, fn i =>
          case #kind (Vector.sub (edges, i)) of
            EdgePaired (j, _) => j
          | EdgeEven _ => i
          | EdgeOdd _ => i)
        val gens = Vector.tabulate (totalEdges, fn i =>
          case #kind (Vector.sub (edges, i)) of
            EdgePaired (_, g) => g
          | EdgeEven g => g
          | EdgeOdd g => g)
        val poly : farey_poly = {cusps = cusps, pairing = pairing, gens = gens}
        val genInfoList =
          let
            fun collect i acc =
              if i >= totalEdges then List.rev acc
              else
                case #kind (Vector.sub (edges, i)) of
                  EdgePaired (j, g) =>
                    if i < j then collect (i + 1) ((i, g, 0) :: acc)
                    else collect (i + 1) acc
                | EdgeEven g => collect (i + 1) ((i, g, 2) :: acc)
                | EdgeOdd g => collect (i + 1) ((i, g, 3) :: acc)
          in
            collect 0 []
          end
        val genInfo = Vector.fromList genInfoList
        val numG = Vector.length genInfo
        val relRows =
          let
            fun build (idx, acc) =
              if idx >= numG then List.rev acc
              else
                let val (_, _, ord) = Vector.sub (genInfo, idx) in
                  if ord > 0 then
                    let
                      val row = Vector.tabulate (numG, fn j =>
                        if j = idx then IntInf.fromInt ord else i0)
                    in
                      build (idx + 1, row :: acc)
                    end
                  else build (idx + 1, acc)
                end
          in
            build (0, [])
          end
        val relMat = IntMat.fromRows (Vector.fromList relRows)
      in
        {
          level = n,
          poly = poly,
          edges = edges,
          sbTree = SOME sbTree,
          genInfo = genInfo,
          relMat = relMat
        }
      end

  (* Exact rational complex arithmetic Q(i) for pathLog hyperbolic reduction *)
  type qcomplex = Rational.t * Rational.t (* x + y*i with y > 0 *)

  fun qcAct (g : sl2, (x, y) : qcomplex) : qcomplex =
    let
      val a = Rational.fromIntInf (#u00 g)
      val b = Rational.fromIntInf (#u01 g)
      val c = Rational.fromIntInf (#u10 g)
      val d = Rational.fromIntInf (#u11 g)
      val numRe = Rational.+ (Rational.* (Rational.+ (Rational.* (a, x), b), Rational.+ (Rational.* (c, x), d)),
                              Rational.* (Rational.* (a, c), Rational.* (y, y)))
      val den = Rational.+ (Rational.pow (Rational.+ (Rational.* (c, x), d), 2),
                            Rational.* (Rational.pow (c, 2), Rational.pow (y, 2)))
      val numIm = y (* since det g = ad - bc = 1 *)
    in
      (Rational./ (numRe, den), Rational./ (numIm, den))
    end

  fun qcDist (z : qcomplex, (x0, y0) : qcomplex) : Rational.t =
    let
      val dx = Rational.- (#1 z, x0)
      val dy = Rational.- (#2 z, y0)
    in
      Rational./ (Rational.+ (Rational.* (dx, dx), Rational.* (dy, dy)), #2 z)
    end

  fun pathLogFarey (fd : farey_data, gamma : sl2) : int list =
    let
      val nInf = IntInf.fromInt (#level fd)
      val () =
        if matDet gamma <> i1 orelse IntInf.mod (#u10 gamma, nInf) <> i0 then
          MathError.raiseError (MathError.Domain, "ModSym.pathLog", "matrix is not in Gamma_0(N)")
        else ()
      val n = #level fd
      val edges = #edges fd
      val numE = Vector.length edges
      val genInfo = #genInfo fd
      val numG = Vector.length genInfo
      (* Map edge index i -> signed 1-based generator index k (or ~k if partner j < i) *)
      val edgeToSignedGen = Array.array (numE, 0)
      val () = Vector.appi (fn (gi, (ei, _, _)) =>
        let
          val gIdx1 = gi + 1
          val () = Array.update (edgeToSignedGen, ei, gIdx1)
        in
          case #kind (Vector.sub (edges, ei)) of
            EdgePaired (ej, _) => Array.update (edgeToSignedGen, ej, ~gIdx1)
          | _ => ()
        end) genInfo

      val rHalf = Rational.make (i1, i2)
      val rNegHalf = Rational.make (IntInf.fromInt (~1), i2)
      val tau0 : qcomplex = (if n = 1 then r0 else rHalf, r2)

      (* Check if z lies in the exterior half-plane of edge i *)
      fun inExterior (i : int, (x, y) : qcomplex) : bool =
        if n = 1 then
          if i = 0 then Rational.> (x, rHalf)
          else if i = 1 then Rational.< (x, rNegHalf)
          else false
        else if i = 0 then Rational.> (x, r1)
        else if i = 1 then Rational.< (x, r0)
        else
          let
            val e = Vector.sub (edges, i)
            val rp1 = Rational.fromIntInf (#p1 e)
            val rq1 = Rational.fromIntInf (#q1 e)
            val rp2 = Rational.fromIntInf (#p2 e)
            val rq2 = Rational.fromIntInf (#q2 e)
            val v1 = Rational.- (Rational.* (rq1, x), rp1)
            val v2 = Rational.- (Rational.* (rq2, x), rp2)
          in
            Rational.< (Rational.+ (Rational.* (v1, v2), Rational.* (Rational.* (rq1, rq2), Rational.* (y, y))), r0)
          end

      (* For each edge i, precompute the matrix h_i in {g_i, g_i^-1} that pulls exterior z BACK into interior!
         Specifically, if h_i maps exterior of e_i into P, then h_i(z) for z just outside e_i is NOT in exterior,
         or wait: let z_test be a point in exterior of e_i, test which of g_i or g_i^-1 moves z_test out of exterior! *)
      val pullBackMat : (sl2 * int) vector = Vector.tabulate (numE, fn i =>
        let
          val sg = Array.sub (edgeToSignedGen, i)
          val g = Vector.sub (#gens (#poly fd), i)
        in
          if n = 1 then
            if i = 0 then (sl2TInv, sg)
            else (sl2T, sg)
          else if i = 0 then (sl2TInv, sg)
          else if i = 1 then (sl2T, sg)
          else
            let
              val e = Vector.sub (edges, i)
              val xMid = Rational./ (Rational.+ (Rational.make (#p1 e, #q1 e), Rational.make (#p2 e, #q2 e)), r2)
              val yTiny = Rational.make (i1, IntInf.* (IntInf.fromInt 4, IntInf.* (#q1 e, #q2 e)))
              val zTest = (xMid, yTiny)
              val gInv = matInvSl2 g
            in
              if Rational.< (qcDist (qcAct (g, zTest), tau0), qcDist (qcAct (gInv, zTest), tau0)) then
                (g, ~sg)
              else
                (gInv, sg)
            end
        end)

      (* Note for N=1: g0 = [0,1;-1,0] (S), g1 = [0,-1;1,-1].
         g0 * g1 = [1, -1; 0, 1] = T^-1, so T = g1^-1 * g0^-1. *)
      fun reduceN1 (cur : sl2, acc : int list) : int list =
        if isPslId cur then List.rev acc
        else
          let
            val z = qcAct (cur, tau0)
            val (x, y) = z
          in
            if Rational.< (Rational.+ (Rational.* (x, x), Rational.* (y, y)), r1) then
              reduceN1 (matMul (sl2S, cur), 1 :: acc)
            else if Rational.> (x, rHalf) orelse Rational.< (x, rNegHalf) then
              let
                val k = IntInf.toInt (Rational.round x)
                val stepG = if k > 0 then sl2TInv else sl2T
                val wordStep = if k > 0 then [~1, ~2] else [2, 1]
                fun applyK (0, c, w) = reduceN1 (c, w)
                  | applyK (m, c, w) = applyK (m - 1, matMul (stepG, c), wordStep @ w)
              in
                applyK (Int.abs k, cur, acc)
              end
            else List.rev acc
          end

      fun reduceGeneral (cur : sl2, acc : int list, fuel : int) : int list =
        if isPslId cur orelse fuel <= 0 then List.rev acc
        else
          let
            val z as (x, y) = qcAct (cur, tau0)
          in
            if Rational.> (x, r1) then
              let
                val k = IntInf.toInt (Rational.floor x)
                fun rep (0, c, w) = reduceGeneral (c, w, fuel - 1)
                  | rep (m, c, w) = rep (m - 1, matMul (sl2TInv, c), 1 :: w)
              in
                rep (k, cur, acc)
              end
            else if Rational.< (x, r0) then
              let
                val k = IntInf.toInt (Rational.ceil (Rational.~ x))
                fun rep (0, c, w) = reduceGeneral (c, w, fuel - 1)
                  | rep (m, c, w) = rep (m - 1, matMul (sl2T, c), ~1 :: w)
              in
                rep (k, cur, acc)
              end
            else
              (* Find edge i >= 2 covering x in [p1/q1, p2/q2] *)
              let
                fun findEdge i =
                  if i >= numE then NONE
                  else
                    let
                      val e = Vector.sub (edges, i)
                      val l = Rational.make (#p1 e, #q1 e)
                      val r = Rational.make (#p2 e, #q2 e)
                    in
                      if Rational.>= (x, l) andalso Rational.<= (x, r) andalso inExterior (i, z)
                      then SOME i
                      else findEdge (i + 1)
                    end
              in
                case findEdge 2 of
                  NONE => List.rev acc
                | SOME ei =>
                    let
                      val e = Vector.sub (edges, ei)
                    in
                      case #kind e of
                        EdgeOdd g =>
                          let
                            val sg = Array.sub (edgeToSignedGen, ei)
                            val gInv = matInvSl2 g
                            val d1 = qcDist (qcAct (g, z), tau0)
                            val d2 = qcDist (qcAct (gInv, z), tau0)
                          in
                            if Rational.< (d1, d2) then
                              reduceGeneral (matMul (g, cur), ~sg :: acc, fuel - 1)
                            else
                              reduceGeneral (matMul (gInv, cur), sg :: acc, fuel - 1)
                          end
                      | _ =>
                          let
                            val (h, sg) = Vector.sub (pullBackMat, ei)
                            (* If h * cur pulls z back, then h^-1 is the factor on the left of cur:
                               Wait: cur = h^-1 * (h * cur), and sg was the generator for h!
                               Wait: check T: pullBackMat(0) = (T^-1, +1) where +1 is g0 = T!
                               So cur = T * (T^-1 * cur) -> word has +1 = T! *)
                          in
                            reduceGeneral (matMul (h, cur), sg :: acc, fuel - 1)
                          end
                    end
              end
          end
    in
      if n = 1 then reduceN1 (gamma, [])
      else reduceGeneral (gamma, [], 10000)
    end

  (* ---- Continued fraction unimodular path decomposition ---- *)

  (* Given reduced rational p/q (with q > 0, or (1, 0) for oo),
     returns list of SL_2(Z) matrices g_t such that:
     [p/q, oo] = sum_t [g_t(oo), g_t(0)] = - sum_t [g_t(0), g_t(oo)]. *)
  fun unimodularStepsToInf (p : IntInf.int, q : IntInf.int) : sl2 list =
    if q = i0 then []
    else
      let
        (* Euclidean continued fraction of p/q *)
        fun cf (a : IntInf.int, b : IntInf.int, acc : IntInf.int list) =
          if b = i0 then List.rev acc
          else
            let
              val q0 = IntInf.div (a, b) (* floor division since b > 0 *)
              val r0 = IntInf.- (a, IntInf.* (q0, b))
            in
              cf (b, r0, q0 :: acc)
            end
        val coeffs = cf (p, q, [])
        fun build ([], _, _, _, _, _, acc) = List.rev acc
          | build (ak :: rest, pm2, qm2, pm1, qm1, sign, acc) =
              let
                val pk = IntInf.+ (IntInf.* (ak, pm1), pm2)
                val qk = IntInf.+ (IntInf.* (ak, qm1), qm2)
                (* det([pk, sign*pm1; qk, sign*qm1]) = sign*(pk*qm1 - pm1*qk) = sign*(-sign) ...
                   Wait: p_{-1}=1, q_{-1}=0; p_0 = a_0, q_0 = 1 -> p_0*q_{-1} - p_{-1}*q_0 = -1!
                   So for k=0 (sign = ~1): g = [p_0, -1; q_0, 0] has det = 0 - (-q_0)? No: det = -(-1) = +1!
                   Wait: det([pk, sign*pm1; qk, sign*qm1]) = sign * (pk*qm1 - pm1*qk).
                   Since pk*qm1 - pm1*qk = (-1)^{k-1} = ~1 at k=0, sign = ~1 gives det = +1! *)
                val g : sl2 = {
                  u00 = pk,
                  u01 = IntInf.* (sign, pm1),
                  u10 = qk,
                  u11 = IntInf.* (sign, qm1)
                }
              in
                build (rest, pm1, qm1, pk, qk, IntInf.~ sign, g :: acc)
              end
      in
        build (coeffs, i0, i1, i1, i0, IntInf.fromInt (~1), [])
      end

  (* Evaluate Manin-coordinate modular symbol Q = (Q_u)_{u=0..r-1} on path [a, b]
     where [a, b] = [a, oo] - [b, oo] *)
  fun evalManinPath (ct : coset_table, w : int, qVec : vpoly vector,
                     aOpt : Rational.t option, bOpt : Rational.t option) : vpoly =
    let
      fun evalToInf (p, q) =
        let
          val steps = unimodularStepsToInf (p, q)
        in
          List.foldl (fn (g, acc) =>
            let
              val u = lookupCoset (ct, g)
              val qu = Vector.sub (qVec, u)
            in
              if vIsZero qu then acc
              else vSub (acc, vAct (w, g, qu))
            end) (vZero w) steps
        end
      val va = evalToInf (cuspToPair aOpt)
      val vb = evalToInf (cuspToPair bOpt)
    in
      vSub (va, vb)
    end

  (* ---- Space, Subspace, Sym Types & Manin Relations Solver ---- *)

  type sym_rec = {
    level : int,
    weight : int,
    manin : vpoly vector (* length = numCosets, each vpoly length = w+1 *)
  }

  type space_rec = {
    level : int,
    weight : int,
    sign : int,
    ct : coset_table,
    (* Basis of M_0 = Hom_{Gamma_0(N)}(Delta_0, V_w) in Q^{r*(w+1)}:
       each column is a Manin vector Q of length r*(w+1). *)
    basisM0 : RatMat.t,
    (* Basis of requested sign subspace inside M_0: dim0 x dim *)
    basisSignInM0 : RatMat.t,
    (* Full basis in Q^{r*(w+1)}: (r*(w+1)) x dim *)
    basisFull : RatMat.t,
    (* Pivot coordinates (u, j) of basisFull in Manin coords, length = dim *)
    pivots : (int * int) vector,
    (* Inverse of the dim x dim submatrix of basisFull at pivot rows *)
    pivotInv : RatMat.t,
    (* Cached subspaces & Farey data *)
    cuspCache : RatMat.t option ref, (* dim x dimS in space coords *)
    eisCache : RatMat.t option ref,  (* dim x dimE in space coords *)
    newCache : RatMat.t option ref,  (* dim x dimNew in space coords *)
    fareyCache : farey_data option ref
  }

  type space = space_rec
  type subspace = {level : int, weight : int, sign : int, basis : RatMat.t}
  type sym = sym_rec

  fun packManin (r : int, w : int, qVec : vpoly vector) : Rational.t vector =
    let val dv = w + 1 in
      Vector.tabulate (r * dv, fn idx =>
        Vector.sub (Vector.sub (qVec, idx div dv), idx mod dv))
    end

  fun unpackManin (r : int, w : int, vec : Rational.t vector) : vpoly vector =
    let val dv = w + 1 in
      Vector.tabulate (r, fn u =>
        Vector.tabulate (dv, fn j => Vector.sub (vec, u * dv + j)))
    end

  fun colToManin (m : space, col : Rational.t vector) : vpoly vector =
    let
      val r = #numCosets (#ct m)
      val w = #weight m - 2
      val d = RatMat.cols (#basisFull m)
      val bMat = #basisFull m
      val rows = RatMat.rows bMat
      val full = Vector.tabulate (rows, fn i =>
        let
          fun loop j acc =
            if j >= d then acc
            else
              let val cj = Vector.sub (col, j) in
                if Rational.isZero cj then loop (j + 1) acc
                else loop (j + 1) (Rational.+ (acc, Rational.* (RatMat.sub (bMat, i, j), cj)))
              end
        in
          loop 0 r0
        end)
    in
      unpackManin (r, w, full)
    end

  fun maninToCoords (m : space, qVec : vpoly vector) : Rational.t vector option =
    let
      val w = #weight m - 2
      val dv = w + 1
      val d = RatMat.cols (#basisFull m)
    in
      if d = 0 then SOME (Vector.fromList [])
      else
        let
          val pivVals = Vector.tabulate (d, fn i =>
            let val (u, j) = Vector.sub (#pivots m, i)
            in Vector.sub (Vector.sub (qVec, u), j) end)
          val coordsMat = RatMat.mul (#pivotInv m, RatMat.fromRows (Vector.tabulate (d, fn i =>
            Vector.fromList [Vector.sub (pivVals, i)])))
          val coords = Vector.tabulate (d, fn i => RatMat.sub (coordsMat, i, 0))
        in
          SOME coords
        end
    end

  fun findPivotsAndInv (bMat : RatMat.t, w : int) : (int * int) vector * RatMat.t =
    let
      val r = RatMat.rows bMat
      val d = RatMat.cols bMat
      val dv = w + 1
    in
      if d = 0 then (Vector.fromList [], RatMat.fromRows (Vector.fromList []))
      else
        let
          (* Row-selection to find d linearly independent rows of bMat *)
          val curRows : (int * Rational.t vector) list ref = ref []
          val matArr = Array.tabulate (d, fn _ => Array.array (d, r0))
          val selected : int list ref = ref []
          (* Greedy pivot row search via incremental Gaussian elimination on transposed rows *)
          val redRows = Array.array (d, Array.array (d, r0))
          val pivOfCol = Array.array (d, false)
          fun tryRow i =
            if i >= r orelse List.length (!selected) = d then ()
            else
              let
                val row = Array.tabulate (d, fn j => RatMat.sub (bMat, i, j))
                (* Reduce against already chosen pivot rows *)
                fun reduce k =
                  if k >= d then ()
                  else if Array.sub (pivOfCol, k) then
                    let val f = Array.sub (row, k) in
                      if not (Rational.isZero f) then
                        let
                          val pRow = Array.sub (redRows, k)
                          fun sub j =
                            if j >= d then ()
                            else
                              (Array.update (row, j, Rational.- (Array.sub (row, j), Rational.* (f, Array.sub (pRow, j))));
                               sub (j + 1))
                        in
                          sub k
                        end
                      else ();
                      reduce (k + 1)
                    end
                  else reduce (k + 1)
                val () = reduce 0
                fun firstNz k =
                  if k >= d then ~1
                  else if not (Rational.isZero (Array.sub (row, k))) then k
                  else firstNz (k + 1)
                val nz = firstNz 0
              in
                if nz <> ~1 then
                  let
                    val invV = Rational.inv (Array.sub (row, nz))
                    fun scale j =
                      if j >= d then ()
                      else (Array.update (row, j, Rational.* (Array.sub (row, j), invV)); scale (j + 1))
                  in
                    scale nz;
                    Array.update (redRows, nz, row);
                    Array.update (pivOfCol, nz, true);
                    selected := i :: !selected
                  end
                else ();
                tryRow (i + 1)
              end
          val () = tryRow 0
          val pivRows = List.rev (!selected)
          val pivSub = RatMat.fromRows (Vector.fromList (List.map (fn i =>
            Vector.tabulate (d, fn j => RatMat.sub (bMat, i, j))) pivRows))
          val pivInv =
            case RatMat.invOpt pivSub of
              SOME invM => invM
            | NONE => MathError.raiseError (MathError.Singular, "ModSym.init", "pivot submatrix singular")
          val pivCoords = Vector.fromList (List.map (fn i => (i div dv, i mod dv)) pivRows)
        in
          (pivCoords, pivInv)
        end
    end

  fun solveManinRelations (ct : coset_table, w : int) : RatMat.t =
    let
      val r = #numCosets ct
      val dv = w + 1
      val totalVars = r * dv
      (* Build equations:
         1) For each S-orbit {u, uS}:
            - If u = uS: (I + S) Q_u = 0
            - If u < uS: Q_u + S Q_{uS} = 0 (we can include all S-equations + U-equations)
         2) For each U-orbit {u, uU, uU^2}:
            Q_u + U Q_{uU} + U^2 Q_{uU^2} = 0
            (or if u = uU = uU^2, (I + U + U^2) Q_u = 0) *)
      val sMat = vActionMat (w, #u00 sl2S, #u01 sl2S, #u10 sl2S, #u11 sl2S)
      val uMat = vActionMat (w, #u00 sl2U, #u01 sl2U, #u10 sl2U, #u11 sl2U)
      val u2Mat = vActionMat (w, #u00 sl2U2, #u01 sl2U2, #u10 sl2U2, #u11 sl2U2)
      val eqList : Rational.t array list ref = ref []
      val () =
        let
          fun loopS u =
            if u >= r then ()
            else
              let val us = Vector.sub (#permS ct, u) in
                if u <= us then
                  let
                    fun addRow j =
                      if j >= dv then ()
                      else
                        let
                          val row = Array.array (totalVars, r0)
                          val () = Array.update (row, u * dv + j, r1)
                          val sRow = Array.sub (sMat, j)
                          fun fill l =
                            if l >= dv then ()
                            else
                              let val sv = Array.sub (sRow, l) in
                                if not (Rational.isZero sv) then
                                  let val idx = us * dv + l in
                                    Array.update (row, idx, Rational.+ (Array.sub (row, idx), sv))
                                  end
                                else ();
                                fill (l + 1)
                              end
                          val () = fill 0
                        in
                          eqList := row :: !eqList;
                          addRow (j + 1)
                        end
                  in
                    addRow 0
                  end
                else ();
                loopS (u + 1)
              end
          val seenU = Array.array (r, false)
          fun loopU u =
            if u >= r then ()
            else if Array.sub (seenU, u) then loopU (u + 1)
            else
              let
                val u1 = Vector.sub (#permU ct, u)
                val u2 = Vector.sub (#permU2 ct, u)
                val () = (Array.update (seenU, u, true);
                          Array.update (seenU, u1, true);
                          Array.update (seenU, u2, true))
                fun addRow j =
                  if j >= dv then ()
                  else
                    let
                      val row = Array.array (totalVars, r0)
                      val () = Array.update (row, u * dv + j, r1)
                      val r1 = Array.sub (uMat, j)
                      val r2 = Array.sub (u2Mat, j)
                      fun fill (targetU, mRow, l) =
                        if l >= dv then ()
                        else
                          let val v = Array.sub (mRow, l) in
                            if not (Rational.isZero v) then
                              let val idx = targetU * dv + l in
                                Array.update (row, idx, Rational.+ (Array.sub (row, idx), v))
                              end
                            else ();
                            fill (targetU, mRow, l + 1)
                          end
                    in
                      fill (u1, r1, 0);
                      fill (u2, r2, 0);
                      eqList := row :: !eqList;
                      addRow (j + 1)
                    end
              in
                addRow 0;
                loopU (u + 1)
              end
        in
          loopS 0;
          loopU 0
        end
      val eqArr = Array.fromList (List.rev (!eqList))
      val kerCols = nullspaceRowsInPlace (Array.length eqArr, totalVars, eqArr)
    in
      if Vector.length kerCols = 0 then
        RatMat.fromRows (Vector.tabulate (totalVars, fn _ => Vector.fromList []))
      else
        RatMat.fromRows (Vector.tabulate (totalVars, fn i =>
          Vector.tabulate (Vector.length kerCols, fn j => Vector.sub (Vector.sub (kerCols, j), i))))
    end

  (* Apply star involution to a Manin vector Q *)
  fun applyStarManin (ct : coset_table, w : int, qVec : vpoly vector) : vpoly vector =
    Vector.tabulate (#numCosets ct, fn u =>
      let val us = Vector.sub (#permStar ct, u)
      in vActStar (w, Vector.sub (qVec, us)) end)

  (* Compute star matrix on M_0 *)
  fun starMatrixOnBasis (ct : coset_table, w : int, basisM0 : RatMat.t) : RatMat.t =
    let
      val r = #numCosets ct
      val d0 = RatMat.cols basisM0
    in
      if d0 = 0 then RatMat.fromRows (Vector.fromList [])
      else
        let
          val (_, pivInv) = findPivotsAndInv (basisM0, w)
          val (pivCoords, _) = findPivotsAndInv (basisM0, w)
          val cols = Vector.tabulate (d0, fn c =>
            let
              val col = Vector.tabulate (RatMat.rows basisM0, fn i => RatMat.sub (basisM0, i, c))
              val qVec = unpackManin (r, w, col)
              val qStar = applyStarManin (ct, w, qVec)
            in
              Vector.tabulate (d0, fn i =>
                let val (u, j) = Vector.sub (pivCoords, i)
                in Vector.sub (Vector.sub (qStar, u), j) end)
            end)
          val pivValsMat = RatMat.fromRows (Vector.tabulate (d0, fn i =>
            Vector.tabulate (d0, fn c => Vector.sub (Vector.sub (cols, c), i))))
        in
          RatMat.mul (pivInv, pivValsMat)
        end
    end

  fun init {level : int, weight : int, sign : int} : space =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModSym.init", "level must be >= 1")
    else if weight < 2 then
      MathError.raiseError (MathError.Domain, "ModSym.init", "weight must be >= 2")
    else if sign <> ~1 andalso sign <> 0 andalso sign <> 1 then
      MathError.raiseError (MathError.Domain, "ModSym.init", "sign must be ~1, 0, or 1")
    else
      let
        val ct = buildCosetTable level
        val r = #numCosets ct
        val w = weight - 2
        val dv = w + 1
        val basisM0 =
          if weight mod 2 = 1 then
            RatMat.fromRows (Vector.tabulate (r * dv, fn _ => Vector.fromList []))
          else
            solveManinRelations (ct, w)
        val d0 = RatMat.cols basisM0
        val basisSignInM0 =
          if d0 = 0 then RatMat.fromRows (Vector.fromList [])
          else if sign = 0 then RatMat.identity d0
          else
            let
              val stMat = starMatrixOnBasis (ct, w, basisM0)
              val sId = RatMat.scale (Rational.fromInt sign, RatMat.identity d0)
            in
              RatMat.ker (RatMat.subMat (stMat, sId))
            end
        val basisFull =
          if RatMat.cols basisSignInM0 = 0 then
            RatMat.fromRows (Vector.tabulate (r * dv, fn _ => Vector.fromList []))
          else if sign = 0 then basisM0
          else RatMat.mul (basisM0, basisSignInM0)
        val (pivots, pivotInv) = findPivotsAndInv (basisFull, w)
      in
        {
          level = level,
          weight = weight,
          sign = sign,
          ct = ct,
          basisM0 = basisM0,
          basisSignInM0 = basisSignInM0,
          basisFull = basisFull,
          pivots = pivots,
          pivotInv = pivotInv,
          cuspCache = ref NONE,
          eisCache = ref NONE,
          newCache = ref NONE,
          fareyCache = ref NONE
        }
      end

  fun getLevel (m : space) : int = #level m
  fun getWeight (m : space) : int = #weight m
  fun getSign (m : space) : int = #sign m
  fun dim (m : space) : int = RatMat.cols (#basisFull m)

  fun cosets (m : space) : sl2 vector = #reps (#ct m)

  fun getFareyData (m : space) : farey_data =
    case !(#fareyCache m) of
      SOME fd => fd
    | NONE =>
        let val fd = computeFareyData (#level m) in
          #fareyCache m := SOME fd;
          fd
        end

  fun farey (level : int) : farey_poly = #poly (computeFareyData level)
  fun polygon (level : int) : farey_poly = #poly (computeFareyData level)

  fun pathGens (m : space) : sl2 vector * IntMat.t =
    let
      val fd = getFareyData m
      val gens = Vector.map (fn (_, g, _) => g) (#genInfo fd)
    in
      (gens, #relMat fd)
    end

  fun pathLog (m : space, gamma : sl2) : int list =
    pathLogFarey (getFareyData m, gamma)

  (* ---- Cusp / Eisenstein Symbols ---- *)

  (* Enumerate all inequivalent cusps of Gamma_0(N) *)
  fun allCusps (n : int) : (IntInf.int * IntInf.int) list =
    if n = 1 then [(i1, i0)]
    else
      let
        val nInf = IntInf.fromInt n
        val divs = FactorInt.divisors nInf
        val acc : (IntInf.int * IntInf.int) list ref = ref []
        val () = Vector.app (fn d =>
          let
            val m = IntInf.div (nInf, d)
            val g = gcdInf (d, m)
            val gInt = IntInf.toInt g
            fun loopP p =
              if p >= gInt then ()
              else
                let val pInf = IntInf.fromInt p in
                  if gcdInf (pInf, g) = i1 then
                    (* Lift p mod g to pLift coprime to d *)
                    let
                      fun lift k =
                        let val pt = IntInf.+ (pInf, IntInf.* (IntInf.fromInt k, g))
                        in if gcdInf (pt, d) = i1 then pt else lift (k + 1) end
                      val pGood = if d = i1 then i0 else if p = 0 andalso g = i1 then i1 else lift 0
                      val cusp = if d = nInf then (i1, i0) else (pGood, d)
                    in
                      acc := cusp :: !acc;
                      loopP (p + 1)
                    end
                  else loopP (p + 1)
                end
          in
            loopP 0
          end) divs
      in
        List.rev (!acc)
      end

  fun fromCuspManin (ct : coset_table, w : int, cusp : Rational.t option) : vpoly vector =
    let
      val n = #level ct
      val nInf = IntInf.fromInt n
      val (p0, q0) = cuspToPair cusp
      val {g = gCheck, u = u0, v = v0} = FactorInt.gcdExt (p0, q0)
      val _ = if gCheck <> i1 then MathError.raiseError (MathError.Domain, "ModSym.fromCusp", "invalid cusp") else ()
      (* gamma_c = [p0, -v0; q0, u0] -> det = p0*u0 + q0*v0 = 1 *)
      val d0 = u0
      fun evalVertex (p : IntInf.int, q : IntInf.int) : vpoly =
        let
          val {u = ua, ...} = FactorInt.gcdExt (p, q)
          val d = ua
          val modulus = gcdInf (IntInf.* (q, q0), nInf)
          val diff = IntInf.- (IntInf.* (q, d0), IntInf.* (d, q0))
        in
          if IntInf.mod (diff, modulus) <> i0 then vZero w
          else
            (* (q X + p Y)^w = sum_j binom(w, j) q^j p^{w-j} X^j Y^{w-j} *)
            Vector.tabulate (w + 1, fn j =>
              let
                val c = IntInf.* (binomInf (w, j), IntInf.* (powInf (q, j), powInf (p, w - j)))
              in
                Rational.fromIntInf c
              end)
        end
      val r = #numCosets ct
    in
      Vector.tabulate (r, fn u =>
        let
          val g = Vector.sub (#reps ct, u)
          val v0Cusp = actCusp (g, (i0, i1))
          val vInfCusp = actCusp (g, (i1, i0))
          val phiPath = vSub (evalVertex v0Cusp, evalVertex vInfCusp)
          val gInv = matInvSl2 g
        in
          vAct (w, gInv, phiPath)
        end)
    end

  fun fromCusp (m : space, cusp : Rational.t option) : sym =
    {level = #level m, weight = #weight m, manin = fromCuspManin (#ct m, #weight m - 2, cusp)}

  fun eval (m : space, s : sym, pathOpt : (Rational.t option * Rational.t option) option) : RatPoly.t =
    if #level s <> #level m orelse #weight s <> #weight m then
      MathError.raiseError (MathError.RingMismatch, "ModSym.eval", "symbol does not match space")
    else
      let
        val (aOpt, bOpt) =
          case pathOpt of
            NONE => (SOME r0, NONE)
          | SOME p => p
        val v = evalManinPath (#ct m, #weight m - 2, #manin s, aOpt, bOpt)
      in
        vToRatPoly v
      end

  fun isSymbol (m : space, s : sym) : bool =
    if #level s <> #level m orelse #weight s <> #weight m then false
    else
      let
        val ct = #ct m
        val r = #numCosets ct
        val w = #weight m - 2
        val qVec = #manin s
      in
        if Vector.length qVec <> r then false
        else
          let
            fun checkS u =
              if u >= r then true
              else
                let
                  val us = Vector.sub (#permS ct, u)
                  val sum = vAdd (Vector.sub (qVec, u), vActS (w, Vector.sub (qVec, us)))
                in
                  vIsZero sum andalso checkS (u + 1)
                end
            fun checkU u =
              if u >= r then true
              else
                let
                  val u1 = Vector.sub (#permU ct, u)
                  val u2 = Vector.sub (#permU2 ct, u)
                  val sum = vAdd (Vector.sub (qVec, u),
                              vAdd (vAct (w, sl2U, Vector.sub (qVec, u1)),
                                    vAct (w, sl2U2, Vector.sub (qVec, u2))))
                in
                  vIsZero sum andalso checkU (u + 1)
                end
          in
            checkS 0 andalso checkU 0
          end
      end

  (* ---- Prime Hecke operator T_p and Atkin-Lehner W_q ---- *)

  (* Apply T_p (for prime p) to a single Manin vector qVec, evaluating only at needed pivot cosets if wanted,
     or on all cosets for direct sym application *)
  fun heckePrimeMatrices (n : int, p : int) : sl2 list =
    let
      val pInf = IntInf.fromInt p
      val matsJ = List.tabulate (p, fn j =>
        {u00 = i1, u01 = IntInf.fromInt j, u10 = i0, u11 = pInf} : sl2)
    in
      if n mod p = 0 then matsJ
      else {u00 = pInf, u01 = i0, u10 = i0, u11 = i1} :: matsJ
    end

  fun applyGL2ToManinAtCoset (ct : coset_table, w : int, qVec : vpoly vector,
                               alpha : sl2, u : int) : vpoly =
    let
      val mU = Vector.sub (#reps ct, u)
      val am0 = actCusp (alpha, actCusp (mU, (i0, i1)))
      val amInf = actCusp (alpha, actCusp (mU, (i1, i0)))
      val valPath = evalManinPath (ct, w, qVec, pairToCusp am0, pairToCusp amInf)
      val alphaAdjApplied = vActAdj (w, alpha, valPath)
    in
      vAct (w, matInvSl2 mU, alphaAdjApplied)
    end

  fun applyHeckePrimeSym (m : space, p : int, qVec : vpoly vector) : vpoly vector =
    let
      val ct = #ct m
      val r = #numCosets ct
      val w = #weight m - 2
      val alphas = heckePrimeMatrices (#level m, p)
    in
      Vector.tabulate (r, fn u =>
        List.foldl (fn (alpha, acc) =>
          vAdd (acc, applyGL2ToManinAtCoset (ct, w, qVec, alpha, u))) (vZero w) alphas)
    end

  (* Fast Hecke matrix on space m for prime p: precompute unimodular action ONCE per pivot coset! *)
  fun heckePrimeOnSpace (m : space, p : int) : RatMat.t =
    let
      val d = dim m
    in
      if d = 0 then RatMat.fromRows (Vector.fromList [])
      else
        let
          val ct = #ct m
          val w = #weight m - 2
          val dv = w + 1
          val alphas = heckePrimeMatrices (#level m, p)
          val bFull = #basisFull m
          val r = #numCosets ct
          (* Group pivots by coset u so each coset's continued fraction is computed once *)
          val pivCoords = #pivots m
          val uniqueCosets : int list ref = ref []
          val () = Vector.app (fn (u, _) =>
            if List.exists (fn x => x = u) (!uniqueCosets) then ()
            else uniqueCosets := u :: !uniqueCosets) pivCoords
          (* For each unique coset u, compute the linear map from M_d -> V_w! *)
          val resArr = Array.tabulate (d, fn _ => Array.array (d, r0))
          (* Precompute Q_u for each basis column c in 0..d-1 *)
          val basisQs = Vector.tabulate (d, fn c =>
            unpackManin (r, w, Vector.tabulate (r * dv, fn idx => RatMat.sub (bFull, idx, c))))
          (* For a given coset u and alpha, precompute the steps for am0 and amInf ONCE,
             then accumulate over all d basis vectors! *)
          val uRes = List.map (fn u =>
            let
              val mU = Vector.sub (#reps ct, u)
              val mUInv = matInvSl2 mU
              val mUInvMat = if w = 0 then NONE else SOME (vActionMat (w, #u00 mUInv, #u01 mUInv, #u10 mUInv, #u11 mUInv))
              val accByCol = Array.tabulate (d, fn _ => Array.array (dv, r0))
              val () = List.app (fn alpha =>
                let
                  val am0 = actCusp (alpha, actCusp (mU, (i0, i1)))
                  val amInf = actCusp (alpha, actCusp (mU, (i1, i0)))
                  val steps0 = unimodularStepsToInf am0
                  val stepsInf = unimodularStepsToInf amInf
                  (* Total operator M_u^-1 * alpha^* * sum (+/- g_t) * Q_{coset(g_t)} *)
                  val comb : (int * Rational.t array array) list =
                    let
                      fun addSteps (steps, signR, acc) =
                        List.foldl (fn (g, a) =>
                          let
                            val ug = lookupCoset (ct, g)
                            (* Action matrix = mUInv * alpha^* * g (actually -(g) for am0, +(g) for amInf) *)
                            val gMat = vActionMat (w, #u00 g, #u01 g, #u10 g, #u11 g)
                            val alphaAdjMat = vActionMat (w, #u11 alpha, IntInf.~ (#u01 alpha), IntInf.~ (#u10 alpha), #u00 alpha)
                            (* Multiply matrices: total = mUInv * alphaAdj * g * signR *)
                            fun matMulArr (a : Rational.t array array, b : Rational.t array array) =
                              Array.tabulate (dv, fn i =>
                                Array.tabulate (dv, fn j =>
                                  let
                                    fun sum k accS =
                                      if k >= dv then accS
                                      else sum (k + 1) (Rational.+ (accS, Rational.* (Array.sub (Array.sub (a, i), k), Array.sub (Array.sub (b, k), j))))
                                  in
                                    sum 0 r0
                                  end))
                            val ag = matMulArr (alphaAdjMat, gMat)
                            val tot = case mUInvMat of NONE => ag | SOME mMat => matMulArr (mMat, ag)
                            val () =
                              if signR = IntInf.fromInt (~1) then
                                Array.app (fn row =>
                                  let fun neg j = if j >= dv then () else (Array.update (row, j, Rational.~ (Array.sub (row, j))); neg (j + 1))
                                  in neg 0 end) tot
                              else ()
                          in
                            (ug, tot) :: a
                          end) acc steps
                    in
                      addSteps (stepsInf, i1, addSteps (steps0, IntInf.fromInt (~1), []))
                    end
                in
                  List.app (fn (ug, opMat) =>
                    let
                      fun addCol c =
                        if c >= d then ()
                        else
                          let
                            val qUg = Vector.sub (Vector.sub (basisQs, c), ug)
                          in
                            if not (vIsZero qUg) then
                              let
                                val dst = Array.sub (accByCol, c)
                                fun loopI i =
                                  if i >= dv then ()
                                  else
                                    let
                                      val opRow = Array.sub (opMat, i)
                                      fun loopJ j accV =
                                        if j >= dv then accV
                                        else
                                          let val qj = Vector.sub (qUg, j) in
                                            if Rational.isZero qj then loopJ (j + 1) accV
                                            else loopJ (j + 1) (Rational.+ (accV, Rational.* (Array.sub (opRow, j), qj)))
                                          end
                                      val contrib = loopJ 0 r0
                                    in
                                      if not (Rational.isZero contrib) then
                                        Array.update (dst, i, Rational.+ (Array.sub (dst, i), contrib))
                                      else ();
                                      loopI (i + 1)
                                    end
                              in
                                loopI 0
                              end
                            else ();
                            addCol (c + 1)
                          end
                    in
                      addCol 0
                    end) comb
                end) alphas
            in
              (u, accByCol)
            end) (!uniqueCosets)
          val pivValsMat = RatMat.fromRows (Vector.tabulate (d, fn rowI =>
            let
              val (u, j) = Vector.sub (pivCoords, rowI)
              val accByCol = #2 (valOf (List.find (fn (uu, _) => uu = u) uRes))
            in
              Vector.tabulate (d, fn c => Array.sub (Array.sub (accByCol, c), j))
            end))
        in
          RatMat.mul (#pivotInv m, pivValsMat)
        end
    end

  fun heckeOnSpace (m : space, n : int) : RatMat.t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "ModSym.hecke", "index must be >= 1")
    else if dim m = 0 then RatMat.fromRows (Vector.fromList [])
    else if n = 1 then RatMat.identity (dim m)
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
        val level = #level m
        val km1 = #weight m - 1
        fun powPrimeOp (p : int, e : int) : RatMat.t =
          let
            val tp = heckePrimeOnSpace (m, p)
          in
            if e = 1 then tp
            else if level mod p = 0 then
              let
                fun loop (k, acc) =
                  if k <= 1 then acc else loop (k - 1, RatMat.mul (acc, tp))
              in
                loop (e, tp)
              end
            else
              let
                val pk = Rational.fromIntInf (powInf (IntInf.fromInt p, km1))
                fun loop (k, tm2, tm1) =
                  if k > e then tm1
                  else
                    let
                      val tk = RatMat.subMat (RatMat.mul (tp, tm1), RatMat.scale (pk, tm2))
                    in
                      loop (k + 1, tm1, tk)
                    end
              in
                loop (2, RatMat.identity (dim m), tp)
              end
          end
      in
        List.foldl (fn ((pInf, e), acc) =>
          RatMat.mul (acc, powPrimeOp (IntInf.toInt pInf, e)))
          (RatMat.identity (dim m)) factors
      end

  fun checkSubspace (m : space, sub : subspace, oper : string) : RatMat.t =
    if #level sub <> #level m orelse #weight sub <> #weight m orelse #sign sub <> #sign m then
      MathError.raiseError (MathError.RingMismatch, oper, "subspace belongs to a different modular symbol space")
    else #basis sub

  fun hecke (m : space, p : int, subOpt : subspace option) : RatMat.t =
    let
      val tFull = heckeOnSpace (m, p)
    in
      case subOpt of
        NONE => tFull
      | SOME sub => restrictOp (tFull, checkSubspace (m, sub, "ModSym.hecke"))
    end

  fun atkinLehner (m : space, q : int, subOpt : subspace option) : RatMat.t =
    let
      val n = #level m
      val d = dim m
    in
      if q < 1 orelse n mod q <> 0 orelse gcdInt (q, n div q) <> 1 then
        MathError.raiseError (MathError.Domain, "ModSym.atkinLehner", "q must exactly divide level N")
      else if d = 0 then
        case subOpt of
          NONE => RatMat.fromRows (Vector.fromList [])
        | SOME sub =>
            let val b = checkSubspace (m, sub, "ModSym.atkinLehner")
            in RatMat.fromRows (Vector.tabulate (RatMat.cols b, fn _ => Vector.fromList [])) end
      else
        let
          val wFull =
            if q = 1 then RatMat.identity d
            else
              let
                val ct = #ct m
                val w = #weight m - 2
                val dv = w + 1
                val r = #numCosets ct
                val qInf = IntInf.fromInt q
                val nDivQ = IntInf.fromInt (n div q)
                val wq : sl2 =
                  if q = n then {u00 = i0, u01 = IntInf.fromInt (~1), u10 = qInf, u11 = i0}
                  else
                    let val {u = x, v = yNeg, ...} = FactorInt.gcdExt (qInf, nDivQ)
                    in {u00 = IntInf.* (qInf, x), u01 = IntInf.~ yNeg, u10 = IntInf.fromInt n, u11 = qInf} end
                val scaleInv = Rational.inv (Rational.fromIntInf (powInf (qInf, w div 2)))
                val bFull = #basisFull m
                val pivCoords = #pivots m
                val cols = Vector.tabulate (d, fn c =>
                  let
                    val qVec = unpackManin (r, w, Vector.tabulate (r * dv, fn idx => RatMat.sub (bFull, idx, c)))
                    val wqVec = Vector.tabulate (r, fn u =>
                      vScale (scaleInv, applyGL2ToManinAtCoset (ct, w, qVec, wq, u)))
                  in
                    Vector.tabulate (d, fn i =>
                      let val (u, j) = Vector.sub (pivCoords, i)
                      in Vector.sub (Vector.sub (wqVec, u), j) end)
                  end)
                val pivValsMat = RatMat.fromRows (Vector.tabulate (d, fn i =>
                  Vector.tabulate (d, fn c => Vector.sub (Vector.sub (cols, c), i))))
              in
                RatMat.mul (#pivotInv m, pivValsMat)
              end
        in
          case subOpt of
            NONE => wFull
          | SOME sub => restrictOp (wFull, checkSubspace (m, sub, "ModSym.atkinLehner"))
        end
    end

  fun star (m : space, subOpt : subspace option) : RatMat.t =
    let
      val d = dim m
      val stFull =
        if d = 0 then RatMat.fromRows (Vector.fromList [])
        else if #sign m = 1 then RatMat.identity d
        else if #sign m = ~1 then RatMat.scale (Rational.fromInt (~1), RatMat.identity d)
        else starMatrixOnBasis (#ct m, #weight m - 2, #basisFull m)
    in
      case subOpt of
        NONE => stFull
      | SOME sub => restrictOp (stFull, checkSubspace (m, sub, "ModSym.star"))
    end

  (* ---- Cuspidal, Eisenstein, and New Subspaces ---- *)

  fun computeEisAndCusp (m : space) : RatMat.t * RatMat.t =
    case (!(#eisCache m), !(#cuspCache m)) of
      (SOME e, SOME s) => (e, s)
    | _ =>
        let
          val d = dim m
        in
          if d = 0 then
            let
              val empty = RatMat.fromRows (Vector.fromList [])
            in
              #eisCache m := SOME empty;
              #cuspCache m := SOME empty;
              (empty, empty)
            end
          else
            let
              val n = #level m
              val k = #weight m
              val ct = #ct m
              val w = k - 2
              (* Find smallest prime p = 1 (mod N) *)
              fun findPrime1ModN p =
                if Prime.isPrime (IntInf.fromInt p) then p
                else findPrime1ModN (p + n)
              val p1 = findPrime1ModN (n + 1)
              val (eisMat, cuspMat) =
                if p1 <= 250 then
                  let
                    val tp = heckePrimeOnSpace (m, p1)
                    val eigE = Rational.fromIntInf (IntInf.+ (powInf (IntInf.fromInt p1, k - 1), i1))
                    val aMat = RatMat.subMat (tp, RatMat.scale (eigE, RatMat.identity d))
                    val eis = RatMat.ker aMat
                    val cusp = matImageRat aMat
                  in
                    (eis, cusp)
                  end
                else
                  let
                    (* Compute Eisenstein directly from fromCusp projected to sign eigenspace,
                       then use smallest prime q not dividing N to separate S *)
                    val cuspsList = allCusps n
                    val eisVecs = List.map (fn (pc, qc) =>
                      let
                        val qv = fromCuspManin (ct, w, pairToCusp (pc, qc))
                        val qvSign =
                          if #sign m = 0 then qv
                          else
                            let
                              val qStar = applyStarManin (ct, w, qv)
                              val sR = Rational.fromInt (#sign m)
                            in
                              Vector.tabulate (#numCosets ct, fn u =>
                                vScale (Rational.make (i1, i2), vAdd (Vector.sub (qv, u), vScale (sR, Vector.sub (qStar, u)))))
                            end
                      in
                        valOf (maninToCoords (m, qvSign))
                      end) cuspsList
                    val eisRaw = RatMat.fromRows (Vector.tabulate (d, fn i =>
                      Vector.fromList (List.map (fn v => Vector.sub (v, i)) eisVecs)))
                    val eis = matImageRat eisRaw
                    val dimE = RatMat.cols eis
                    fun findPrimeNotDiv q =
                      if n mod q <> 0 andalso Prime.isPrime (IntInf.fromInt q) then q
                      else findPrimeNotDiv (q + 1)
                    val q = findPrimeNotDiv 2
                    val tq = heckePrimeOnSpace (m, q)
                    val tqE = restrictOp (tq, eis)
                    val pe = if dimE = 0 then RatPoly.one else RatMat.charPoly tqE
                    val peTq = evalPolyMat (pe, tq)
                    val cusp = matImageRat peTq
                  in
                    if RatMat.cols cusp + dimE = d then (eis, cusp)
                    else
                      (* Fallback to exact p = 1 (mod N) *)
                      let
                        val tp = heckePrimeOnSpace (m, p1)
                        val eigE = Rational.fromIntInf (IntInf.+ (powInf (IntInf.fromInt p1, k - 1), i1))
                        val aMat = RatMat.subMat (tp, RatMat.scale (eigE, RatMat.identity d))
                      in
                        (RatMat.ker aMat, matImageRat aMat)
                      end
                  end
            in
              #eisCache m := SOME eisMat;
              #cuspCache m := SOME cuspMat;
              (eisMat, cuspMat)
            end
        end

  fun cuspidal (m : space) : subspace =
    let val (_, s) = computeEisAndCusp m
    in {level = #level m, weight = #weight m, sign = #sign m, basis = s} end

  fun eisenstein (m : space) : subspace =
    let val (e, _) = computeEisAndCusp m
    in {level = #level m, weight = #weight m, sign = #sign m, basis = e} end

  (* Trace / degeneracy maps beta_1, beta_q : Hom_{Gamma_0(N)}(Delta_0, V_w) -> Hom_{Gamma_0(N/q)}(Delta_0, V_w) *)
  fun computeNewSpace (m : space) : RatMat.t =
    case !(#newCache m) of
      SOME nMat => nMat
    | NONE =>
        let
          val (_, cuspMat) = computeEisAndCusp m
          val dimS = RatMat.cols cuspMat
          val n = #level m
        in
          if dimS = 0 orelse n = 1 then
            (#newCache m := SOME cuspMat; cuspMat)
          else
            let
              val ctN = #ct m
              val rN = #numCosets ctN
              val w = #weight m - 2
              val dv = w + 1
              val bFull = #basisFull m
              val bCuspFull = RatMat.mul (bFull, cuspMat) (* (rN*dv) x dimS *)
              val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
              val primes = List.map (fn (pInf, _) => IntInf.toInt pInf) factors
              val cuspQs = Vector.tabulate (dimS, fn c =>
                unpackManin (rN, w, Vector.tabulate (rN * dv, fn idx => RatMat.sub (bCuspFull, idx, c))))
              (* Build linear system on R^dimS: intersection of ker(beta_1) and ker(beta_q) over all q | N *)
              val eqRows : Rational.t array list ref = ref []
              val () = List.app (fn q =>
                let
                  val mLev = n div q
                  val ctM = buildCosetTable mLev
                  val rM = #numCosets ctM
                  (* 1. beta_1: Q_v(beta_1 phi) = sum_{u -> v} Q_u(phi) *)
                  val proj : int vector = Vector.tabulate (rN, fn u =>
                    lookupCoset (ctM, Vector.sub (#reps ctN, u)))
                  val fibers = Array.array (rM, [])
                  val () = Vector.appi (fn (u, v) =>
                    Array.update (fibers, v, u :: Array.sub (fibers, v))) proj
                  fun addBeta1 v =
                    if v >= rM then ()
                    else
                      let val us = Array.sub (fibers, v) in
                        let
                          fun addJ j =
                            if j >= dv then ()
                            else
                              let
                                val row = Array.array (dimS, r0)
                                fun loopC c =
                                  if c >= dimS then ()
                                  else
                                    let
                                      val qc = Vector.sub (cuspQs, c)
                                      val sumV = List.foldl (fn (u, acc) =>
                                        Rational.+ (acc, Vector.sub (Vector.sub (qc, u), j))) r0 us
                                    in
                                      Array.update (row, c, sumV);
                                      loopC (c + 1)
                                    end
                              in
                                loopC 0;
                                eqRows := row :: !eqRows;
                                addJ (j + 1)
                              end
                        in
                          addJ 0
                        end;
                        addBeta1 (v + 1)
                      end
                  val () = addBeta1 0
                  (* 2. beta_q: Q_v(beta_q phi) = M_v^-1 * sum_j r_j^-1 delta_q . phi([delta_q^-1 r_j M_v(0), ...]) *)
                  val qInf = IntInf.fromInt q
                  val mInf = IntInf.fromInt mLev
                  val rMats : sl2 list =
                    let
                      val base = List.tabulate (q, fn j =>
                        {u00 = i1, u01 = IntInf.fromInt j, u10 = i0, u11 = i1} : sl2)
                    in
                      if mLev mod q = 0 then base
                      else
                        let
                          val {u = x, v = uVal, ...} = FactorInt.gcdExt (qInf, mInf)
                          (* qInf * x + mInf * uVal = 1 => qInf * x - mInf * (-uVal) = 1 *)
                          val rq : sl2 = {u00 = qInf, u01 = i1, u10 = IntInf.* (mInf, IntInf.~ uVal), u11 = x}
                        in
                          rq :: base
                        end
                    end
                  (* For each v in 0..rM-1 and each r_j, compute delta_q^-1 * r_j * M_v *)
                  fun addBetaQ v =
                    if v >= rM then ()
                    else
                      let
                        val mV = Vector.sub (#reps ctM, v)
                        val mVInv = matInvSl2 mV
                        val mV0 = actCusp (mV, (i0, i1))
                        val mVInf = actCusp (mV, (i1, i0))
                        (* For each r_j, alpha = [1, 0; 0, q] * r_j (since delta_q^-1 = 1/q * [1, 0; 0, q])
                           and outer factor = mV^-1 * r_j^-1 * [q, 0; 0, 1] *)
                        val terms = List.map (fn rj =>
                          let
                            val rjInv = matInvSl2 rj
                            val rM0 = actCusp (rj, mV0)
                            val rMInf = actCusp (rj, mVInf)
                            val p0 = (#1 rM0, IntInf.* (qInf, #2 rM0))
                            val pInf = (#1 rMInf, IntInf.* (qInf, #2 rMInf))
                            val p0Red = if #2 p0 = i0 then (i1, i0) else
                              let val g = gcdInf (#1 p0, #2 p0)
                              in (IntInf.div (#1 p0, g), IntInf.div (#2 p0, g)) end
                            val pInfRed = if #2 pInf = i0 then (i1, i0) else
                              let val g = gcdInf (#1 pInf, #2 pInf)
                              in (IntInf.div (#1 pInf, g), IntInf.div (#2 pInf, g)) end
                            val dq : sl2 = {u00 = qInf, u01 = i0, u10 = i0, u11 = i1}
                            val outer = matMul (mVInv, matMul (rjInv, dq))
                          in
                            (outer, p0Red, pInfRed)
                          end) rMats
                        (* Collect polynomial outputs for all dimS basis symbols *)
                        val polyCols = Vector.tabulate (dimS, fn c =>
                          let val qc = Vector.sub (cuspQs, c) in
                            List.foldl (fn ((outer, p0, pInf), acc) =>
                              let
                                val valPath = evalManinPath (ctN, w, qc, pairToCusp p0, pairToCusp pInf)
                              in
                                vAdd (acc, vAct (w, outer, valPath))
                              end) (vZero w) terms
                          end)
                        fun addJ j =
                          if j >= dv then ()
                          else
                            let
                              val row = Array.tabulate (dimS, fn c =>
                                Vector.sub (Vector.sub (polyCols, c), j))
                            in
                              eqRows := row :: !eqRows;
                              addJ (j + 1)
                            end
                      in
                        addJ 0;
                        addBetaQ (v + 1)
                      end
                in
                  addBetaQ 0
                end) primes
              val eqArr = Array.fromList (List.rev (!eqRows))
              val kerVecs = nullspaceRowsInPlace (Array.length eqArr, dimS, eqArr)
              val nCols = Vector.length kerVecs
              val newInS =
                if nCols = 0 then RatMat.fromRows (Vector.tabulate (dimS, fn _ => Vector.fromList []))
                else
                  RatMat.fromRows (Vector.tabulate (dimS, fn i =>
                    Vector.tabulate (nCols, fn j => Vector.sub (Vector.sub (kerVecs, j), i))))
              val newInM = if nCols = 0 then
                RatMat.fromRows (Vector.tabulate (dim m, fn _ => Vector.fromList []))
              else RatMat.mul (cuspMat, newInS)
            in
              #newCache m := SOME newInM;
              newInM
            end
        end

  fun newSpace (m : space) : subspace =
    {level = #level m, weight = #weight m, sign = #sign m, basis = computeNewSpace m}

  (* ---- Splitting, Lattice, q-Expansion, Petersson, FromHecke ---- *)

  fun splitSubspace (m : space, b : RatMat.t, dimBoundOpt : int option) : RatMat.t list =
    let
      val k0 = RatMat.cols b
    in
      if k0 = 0 then []
      else
        let
          (* If sign = 0, split by star first *)
          val initParts =
            if #sign m <> 0 then [b]
            else
              let
                val stB = restrictOp (star (m, NONE), b)
                val idK = RatMat.identity k0
                val pPlus = RatMat.ker (RatMat.subMat (stB, idK))
                val pMinus = RatMat.ker (RatMat.add (stB, idK))
                val outPlus = if RatMat.cols pPlus > 0 then [RatMat.mul (b, pPlus)] else []
                val outMinus = if RatMat.cols pMinus > 0 then [RatMat.mul (b, pMinus)] else []
              in
                outPlus @ outMinus
              end
          val bound = Int.max (10, sturmBoundGamma0 (#level m, #weight m))
          (* Primes p not dividing N first, then primes dividing N *)
          val n = #level m
          val allPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt bound))
          val (goodP, badP) = List.partition (fn p => n mod IntInf.toInt p <> 0) allPrimes
          val primeList = List.map IntInf.toInt (goodP @ badP)

          fun refineList ([], parts) = parts
            | refineList (p :: ps, parts) =
                let
                  val allDone = List.all (fn v => RatMat.cols v <= 1) parts
                in
                  if allDone then parts
                  else
                    let
                      val tpFull = heckePrimeOnSpace (m, p)
                      val nextParts = List.concat (List.map (fn v =>
                        let val dv = RatMat.cols v in
                          if dv <= 1 then [v]
                          else
                            let
                              val tv = restrictOp (tpFull, v)
                              val cp = RatMat.charPoly tv
                              val (_, facs) = PolyFactor.factorRatPoly cp
                            in
                              if List.length facs <= 1 then [v]
                              else
                                List.foldr (fn ((irred, mult), acc) =>
                                  let
                                    val polyPow = RatPoly.pow (irred, mult)
                                    val matKer = RatMat.ker (evalPolyMat (polyPow, tv))
                                  in
                                    if RatMat.cols matKer > 0 then RatMat.mul (v, matKer) :: acc
                                    else acc
                                  end) [] facs
                            end
                        end) parts)
                    in
                      refineList (ps, nextParts)
                    end
                end
          val splitParts = refineList (primeList, initParts)
          val filtered =
            case dimBoundOpt of
              NONE => splitParts
            | SOME dMax => List.filter (fn v => RatMat.cols v <= dMax) splitParts
        in
          filtered
        end
    end

  fun split (m : space, subOpt : subspace option, dimBoundOpt : int option) : subspace list =
    let
      val baseMat =
        case subOpt of
          NONE => computeNewSpace m
        | SOME sub => checkSubspace (m, sub, "ModSym.split")
      val parts = splitSubspace (m, baseMat, dimBoundOpt)
    in
      List.map (fn b => {level = #level m, weight = #weight m, sign = #sign m, basis = b}) parts
    end

  fun lattice (m : space, sub : subspace) : IntMat.t =
    let
      val b = checkSubspace (m, sub, "ModSym.lattice")
      val bRows = RatMat.rows b
      val bCols = RatMat.cols b
    in
      if bCols = 0 then IntMat.zero (bRows, 0)
      else
        let
          val bIndep = RatMat.image b
          val (bInt, _) = RatMat.clearDenom bIndep
        in
          IntMat.matrixQz (bInt, i0)
        end
    end

  fun fromHecke (m : space, constraints : (int * IntPoly.t) list) : subspace =
    let
      val d = dim m
      fun loop ([], v) = v
        | loop ((p, poly) :: rest, v) =
            if RatMat.cols v = 0 then v
            else
              let
                val tp = hecke (m, p, SOME {level = #level m, weight = #weight m, sign = #sign m, basis = v})
                val pRat = RatPoly.fromIntPoly poly
                val ker = RatMat.ker (evalPolyMat (pRat, tp))
                val v' = if RatMat.cols ker = 0 then
                           RatMat.fromRows (Vector.tabulate (d, fn _ => Vector.fromList []))
                         else RatMat.mul (v, ker)
              in
                loop (rest, v')
              end
      val initBasis = RatMat.identity d
    in
      {level = #level m, weight = #weight m, sign = #sign m, basis = loop (constraints, initBasis)}
    end

  fun qExpansion (m : space, sub : subspace, maxTerms : int) : RatPoly.t vector =
    if maxTerms < 0 then
      MathError.raiseError (MathError.Domain, "ModSym.qExpansion", "maxTerms must be >= 0")
    else
      let
        val b = checkSubspace (m, sub, "ModSym.qExpansion")
        val d = RatMat.cols b
      in
        if d = 0 then
          MathError.raiseError (MathError.Domain, "ModSym.qExpansion", "subspace is zero-dimensional")
        else if maxTerms = 0 then Vector.fromList []
        else if d = 1 then
          (* 1-dimensional eigenspace: rational eigenvalues *)
          let
            val n = #level m
            val k = #weight m
            val km1 = k - 1
            val aArr = Array.array (maxTerms + 1, r0)
            val () = Array.update (aArr, 1, r1)
            val primes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt maxTerms))
            val () = List.app (fn pInf =>
              let
                val p = IntInf.toInt pInf
                val tp = restrictOp (heckePrimeOnSpace (m, p), b)
                val ap = RatMat.sub (tp, 0, 0)
                val pk = Rational.fromIntInf (powInf (pInf, km1))
                fun fillPows (pkInt, prev2, prev1) =
                  if pkInt > maxTerms then ()
                  else
                    let
                      val cur =
                        if n mod p = 0 then Rational.* (ap, prev1)
                        else Rational.- (Rational.* (ap, prev1), Rational.* (pk, prev2))
                    in
                      Array.update (aArr, pkInt, cur);
                      if pkInt <= maxTerms div p then fillPows (pkInt * p, prev1, cur) else ()
                    end
              in
                Array.update (aArr, p, ap);
                if p <= maxTerms div p then fillPows (p * p, r1, ap) else ()
              end) primes
            (* Fill composites via multiplicativity *)
            fun fillAll idx =
              if idx > maxTerms then ()
              else
                let
                  val {factors, ...} = FactorInt.factorInt (IntInf.fromInt idx)
                in
                  if List.length factors > 1 then
                    let
                      val prod = List.foldl (fn ((pInf, e), acc) =>
                        let val pe = IntInf.toInt (powInf (pInf, e))
                        in Rational.* (acc, Array.sub (aArr, pe)) end) r1 factors
                    in
                      Array.update (aArr, idx, prod)
                    end
                  else ();
                  fillAll (idx + 1)
                end
            val () = fillAll 2
          in
            Vector.tabulate (maxTerms, fn i => RatPoly.const (Array.sub (aArr, i + 1)))
          end
        else
          (* d > 1: find primitive linear combination A = sum c_p T_p|_b whose charPoly is irreducible of degree d *)
          let
            val n = #level m
            val k = #weight m
            val km1 = k - 1
            val bound = Int.max (maxTerms, sturmBoundGamma0 (n, k))
            val searchPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt (Int.max (bound, 29))))
            fun findPrim ([], curMat) =
                  let
                    val cp = RatMat.charPoly curMat
                  in
                    if PolyFactor.isIrreducibleRat cp then (curMat, cp)
                    else MathError.raiseError (MathError.Domain, "ModSym.qExpansion", "subspace is not Hecke-irreducible")
                  end
              | findPrim (pInf :: ps, curMat) =
                  let
                    val p = IntInf.toInt pInf
                    val tp = restrictOp (heckePrimeOnSpace (m, p), b)
                    val cpTp = RatMat.charPoly tp
                  in
                    if PolyFactor.isIrreducibleRat cpTp then (tp, cpTp)
                    else
                      let
                        val cand = RatMat.add (RatMat.scale (r2, curMat), tp)
                        val cpCand = RatMat.charPoly cand
                      in
                        if PolyFactor.isIrreducibleRat cpCand then (cand, cpCand)
                        else findPrim (ps, cand)
                      end
                  end
            val (primMat, minPoly) = findPrim (searchPrimes, RatMat.scale (r0, RatMat.identity d))
            (* Build d^2 x d matrix whose j-th column is vec(primMat^j) for j = 0..d-1,
               so solving Pow * coeffs = vec(T_p) expresses T_p as polynomial in primMat! *)
            val powMats = Array.array (d, RatMat.identity d)
            fun buildPows j =
              if j >= d then ()
              else (Array.update (powMats, j, RatMat.mul (Array.sub (powMats, j - 1), primMat)); buildPows (j + 1))
            val () = buildPows 1
            val basisMat = RatMat.fromRows (Vector.tabulate (d * d, fn rc =>
              let val r = rc div d and c = rc mod d in
                Vector.tabulate (d, fn j => RatMat.sub (Array.sub (powMats, j), r, c))
              end))
            fun expressOp (opMat : RatMat.t) : RatPoly.t =
              let
                val rhs = RatMat.fromRows (Vector.tabulate (d * d, fn rc =>
                  Vector.fromList [RatMat.sub (opMat, rc div d, rc mod d)]))
                val sol = expressInBasis (basisMat, rhs)
              in
                RatPoly.fromCoeffs (Vector.tabulate (d, fn j => RatMat.sub (sol, j, 0)))
              end
            fun mulMod (a : RatPoly.t, b : RatPoly.t) : RatPoly.t =
              #2 (RatPoly.divRem (RatPoly.mul (a, b), minPoly))
            val aArr = Array.array (maxTerms + 1, RatPoly.zero)
            val () = Array.update (aArr, 1, RatPoly.one)
            val primes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt maxTerms))
            val () = List.app (fn pInf =>
              let
                val p = IntInf.toInt pInf
                val tp = restrictOp (heckePrimeOnSpace (m, p), b)
                val ap = expressOp tp
                val pk = Rational.fromIntInf (powInf (pInf, km1))
                fun fillPows (pkInt, prev2, prev1) =
                  if pkInt > maxTerms then ()
                  else
                    let
                      val cur =
                        if n mod p = 0 then mulMod (ap, prev1)
                        else RatPoly.sub (mulMod (ap, prev1), RatPoly.scale (pk, prev2))
                    in
                      Array.update (aArr, pkInt, cur);
                      if pkInt <= maxTerms div p then fillPows (pkInt * p, prev1, cur) else ()
                    end
              in
                Array.update (aArr, p, ap);
                if p <= maxTerms div p then fillPows (p * p, RatPoly.one, ap) else ()
              end) primes
            fun fillAll idx =
              if idx > maxTerms then ()
              else
                let val {factors, ...} = FactorInt.factorInt (IntInf.fromInt idx) in
                  if List.length factors > 1 then
                    let
                      val prod = List.foldl (fn ((pInf, e), acc) =>
                        let val pe = IntInf.toInt (powInf (pInf, e))
                        in mulMod (acc, Array.sub (aArr, pe)) end) RatPoly.one factors
                    in
                      Array.update (aArr, idx, prod)
                    end
                  else ();
                  fillAll (idx + 1)
                end
            val () = fillAll 2
          in
            Vector.tabulate (maxTerms, fn i => Array.sub (aArr, i + 1))
          end
      end

  (* ---- Petersson Pairing (Pasol-Popa Haberland formula) ---- *)

  fun projectToCuspidalM0 (m : space, s : sym) : vpoly vector =
    let
      val ct = #ct m
      val r = #numCosets ct
      val w = #weight m - 2
      val k = #weight m
      val n = #level m
      val d0 = RatMat.cols (#basisM0 m)
      val dv = w + 1
    in
      if d0 = 0 then #manin s
      else
        let
          (* Project s onto M_0 (in case s was fromCusp, it lies in M_0), then project out E_0 via (T_p - (p^(k-1)+1)I) *)
          val m0Space : space =
            if #sign m = 0 then m
            else
              let
                val (piv0, pivInv0) = findPivotsAndInv (#basisM0 m, w)
              in
                {
                  level = n, weight = k, sign = 0, ct = ct,
                  basisM0 = #basisM0 m,
                  basisSignInM0 = RatMat.identity d0,
                  basisFull = #basisM0 m,
                  pivots = piv0,
                  pivotInv = pivInv0,
                  cuspCache = ref NONE,
                  eisCache = ref NONE,
                  newCache = ref NONE,
                  fareyCache = ref NONE
                }
              end
          val (_, cuspM0) = computeEisAndCusp m0Space
          val (eisM0, _) = computeEisAndCusp m0Space
          val fullM0 =
            let
              val coords = valOf (maninToCoords (m0Space, #manin s))
              val dimS = RatMat.cols cuspM0
              val dimE = RatMat.cols eisM0
            in
              if dimS = 0 then Vector.tabulate (r, fn _ => vZero w)
              else if dimE = 0 then #manin s
              else
                let
                  val combSE = RatMat.fromRows (Vector.tabulate (d0, fn i =>
                    Vector.tabulate (dimS + dimE, fn j =>
                      if j < dimS then RatMat.sub (cuspM0, i, j)
                      else RatMat.sub (eisM0, i, j - dimS))))
                  val rhs = RatMat.fromRows (Vector.tabulate (d0, fn i =>
                    Vector.fromList [Vector.sub (coords, i)]))
                  val sol = expressInBasis (combSE, rhs)
                  val sCoords = RatMat.mul (cuspM0, RatMat.fromRows (Vector.tabulate (dimS, fn i =>
                    Vector.fromList [RatMat.sub (sol, i, 0)])))
                  val maninVec = RatMat.mul (#basisM0 m, sCoords)
                in
                  unpackManin (r, w, Vector.tabulate (r * dv, fn i => RatMat.sub (maninVec, i, 0)))
                end
            end
        in
          fullM0
        end
    end

  fun peterssonRaw (ct : coset_table, w : int, q1 : vpoly vector, q2 : vpoly vector) : Rational.t =
    let
      val r = #numCosets ct
      val uMat = vActionMat (w, #u00 sl2U, #u01 sl2U, #u10 sl2U, #u11 sl2U)
      val u2Mat = vActionMat (w, #u00 sl2U2, #u01 sl2U2, #u10 sl2U2, #u11 sl2U2)
      fun loop u acc =
        if u >= r then acc
        else
          let
            val u1 = Vector.sub (#permU ct, u)
            val u2 = Vector.sub (#permU2 ct, u)
            val qu1 = Vector.sub (q1, u)
          in
            if vIsZero qu1 then loop (u + 1) acc
            else
              let
                val qu2a = vApplyMat (uMat, Vector.sub (q2, u1))
                val qu2b = vApplyMat (u2Mat, Vector.sub (q2, u2))
                val term = pairV (w, qu1, vSub (qu2a, qu2b))
              in
                loop (u + 1) (Rational.+ (acc, term))
              end
          end
    in
      Rational./ (loop 0 r0, r6)
    end

  fun petersson (m : space, s1 : sym, s2 : sym) : Rational.t =
    if #level s1 <> #level m orelse #weight s1 <> #weight m orelse
       #level s2 <> #level m orelse #weight s2 <> #weight m then
      MathError.raiseError (MathError.RingMismatch, "ModSym.petersson", "symbols do not match space")
    else if not (isSymbol (m, s1)) orelse not (isSymbol (m, s2)) then
      MathError.raiseError (MathError.Domain, "ModSym.petersson", "input is not a valid modular symbol")
    else
      let
        val q1 = projectToCuspidalM0 (m, s1)
        val q2 = projectToCuspidalM0 (m, s2)
      in
        peterssonRaw (#ct m, #weight m - 2, q1, q2)
      end

  (* ---- Elliptic Curves: fromEll & ellWeilCurve ---- *)

  fun omegaPlusMinus (prec : int, e : Ell.curve_q) : RealBall.t * RealBall.t =
    let
      val wp = Int.max (prec + 64, 160)
      val wq = Ell.modelQ e
      val wc : ComplexBall.t Ell.weierstrass = {
        a1 = ComplexBall.fromRational wp (#a1 wq),
        a2 = ComplexBall.fromRational wp (#a2 wq),
        a3 = ComplexBall.fromRational wp (#a3 wq),
        a4 = ComplexBall.fromRational wp (#a4 wq),
        a6 = ComplexBall.fromRational wp (#a6 wq)
      }
      val ec = Ell.initC wp wc
      val {omega1, omega2, ...} = Ell.periods wp ec
      val {disc, ...} = Ell.invariantsCtx RingCtx.ratFieldCtx wq
      val omPlus = RealBall.abs (ComplexBall.re omega1)
      val im2 = RealBall.abs (ComplexBall.im omega2)
      val omMinus = if Rational.> (disc, r0) then im2 else RealBall.mul wp (RealBall.fromInt 2, im2)
    in
      (omPlus, omMinus)
    end

  (* Primitive integer-valued Manin vector from 1D rational vector *)
  fun makePrimitiveSym (m : space, col : Rational.t vector) : sym =
    let
      val qVec = colToManin (m, col)
      val packed = packManin (#numCosets (#ct m), #weight m - 2, qVec)
      val lcmDen = Vector.foldl (fn (q, acc) => lcmInf (acc, Rational.den q)) i1 packed
      val scaled = Vector.map (fn q => IntInf.div (IntInf.* (Rational.num q, lcmDen), Rational.den q)) packed
      val g = Vector.foldl gcdInf i0 scaled
      val prim = if g = i0 then scaled else Vector.map (fn x => IntInf.div (x, g)) scaled
      val primRat = Vector.map Rational.fromIntInf prim
    in
      {level = #level m, weight = #weight m, manin = unpackManin (#numCosets (#ct m), #weight m - 2, primRat)}
    end

  fun scaleSym (c : Rational.t, s : sym) : sym =
    {level = #level s, weight = #weight s, manin = Vector.map (fn v => vScale (c, v)) (#manin s)}

  fun locateEllEigenspace (m : space, eMin : Ell.curve_q) : RatMat.t =
    let
      val n = #level m
      val newSub = newSpace m
      fun refine (pInt, v) =
        if RatMat.cols v <= 1 then v
        else
          let
            val pInf = IntInf.fromInt pInt
          in
            if n mod pInt <> 0 andalso Prime.isPrime pInf then
              let
                val ap = Rational.fromIntInf (Ell.ap (eMin, pInf))
                val tp = restrictOp (heckePrimeOnSpace (m, pInt), v)
                val ker = RatMat.ker (RatMat.subMat (tp, RatMat.scale (ap, RatMat.identity (RatMat.cols v))))
              in
                refine (pInt + 1, if RatMat.cols ker = 0 then
                  RatMat.fromRows (Vector.tabulate (dim m, fn _ => Vector.fromList []))
                else RatMat.mul (v, ker))
              end
            else refine (pInt + 1, v)
          end
    in
      refine (2, #basis newSub)
    end

  (* Small fundamental discriminants > 0 or < 0 coprime to N *)
  fun isFundamentalDisc (d : IntInf.int) : bool =
    let
      val dAbs = IntInf.abs d
      val m4 = modPos (d, i4)
    in
      if d = i0 orelse d = i1 then false
      else if m4 = i1 then
        let val {factors, ...} = FactorInt.factorInt dAbs
        in List.all (fn (_, e) => e = 1) factors end
      else if m4 = i0 then
        let
          val d4 = IntInf.div (d, i4)
          val m4b = modPos (d4, i4)
        in
          (m4b = i2 orelse m4b = i3) andalso
          let val {factors, ...} = FactorInt.factorInt (IntInf.abs d4)
          in List.all (fn (_, e) => e = 1) factors end
        end
      else false
    end

  fun twistedEval (m : space, s : sym, d : IntInf.int) : Rational.t =
    if d = i1 then
      RatPoly.coeff (eval (m, s, SOME (NONE, SOME r0)), 0)
    else
      let
        val dAbs = IntInf.abs d
        val dInt = IntInf.toInt dAbs
        fun loop (a, acc) =
          if a >= dInt then acc
          else
            let val k = kronecker (d, IntInf.fromInt a) in
              if k = 0 then loop (a + 1, acc)
              else
                let
                  val p = Rational.make (IntInf.fromInt a, dAbs)
                  val v = RatPoly.coeff (eval (m, s, SOME (NONE, SOME p)), 0)
                  val term = if k = 1 then v else Rational.~ v
                in
                  loop (a + 1, Rational.+ (acc, term))
                end
            end
      in
        loop (1, r0)
      end

  (* Compute exact rational scaling factor c for primitive symbol psi such that
     c * twistedEval(m, psi, D) = sqrt(|D|) * L(E^D, 1) / Omega^{sgn(D)}(E) *)
  fun computeExactEllScale (m : space, eMin : Ell.curve_q, psi : sym, wantPlus : bool) : Rational.t =
    let
      val nInf = IntInf.fromInt (#level m)
      val prec = 128
      val (omPlus, omMinus) = omegaPlusMinus (prec, eMin)
      val om = if wantPlus then omPlus else omMinus
      fun findNonZeroTwist (k : int) : IntInf.int * Rational.t =
        if k >= 500 then
          MathError.raiseError (MathError.Domain, "ModSym.fromEll",
            "failed to locate non-vanishing quadratic twist for elliptic curve scaling")
        else
          let
            val dCand =
              if wantPlus then
                if k = 0 then i1 else IntInf.fromInt (k + 4)
              else IntInf.fromInt (~(k + 3))
          in
            if (dCand = i1 orelse (isFundamentalDisc dCand andalso gcdInf (IntInf.abs dCand, nInf) = i1)) then
              let val sv = twistedEval (m, psi, dCand) in
                if Rational.isZero sv then findNonZeroTwist (k + 1)
                else
                  let
                    val eTw = if dCand = i1 then eMin else Ell.twist (eMin, dCand)
                    val lVal = #value (Ell.l1 prec (eTw, 0))
                  in
                    if RealBall.containsZero lVal then findNonZeroTwist (k + 1)
                    else
                      let
                        val sqrtD = RealBall.sqrt prec (RealBall.fromIntInf (IntInf.abs dCand))
                        val lhs = RealBall.divide prec (RealBall.mul prec (sqrtD, lVal), om)
                        val ratioBall = RealBall.divide prec (lhs, RealBall.fromRational prec sv)
                        val approxRat = BallAnalysis.bestAppr (ratioBall, IntInf.fromInt 1000000)
                      in
                        if Rational.isZero approxRat then findNonZeroTwist (k + 1)
                        else (dCand, approxRat)
                      end
                  end
              end
            else findNonZeroTwist (k + 1)
          end
      val (_, approxRat) = findNonZeroTwist 0
    in
      approxRat
    end

  fun fromEll (e : Ell.curve_q, sign : int) : space * sym =
    if sign <> ~1 andalso sign <> 0 andalso sign <> 1 then
      MathError.raiseError (MathError.Domain, "ModSym.fromEll", "sign must be ~1, 0, or 1")
    else
      let
        val (eMin, _) = Ell.minimalModel e
        val gr = Ell.globalRed eMin
        val n = IntInf.toInt (#conductor gr)
        val m = init {level = n, weight = 2, sign = sign}
      in
        if sign = 0 then
          let
            val mPlus = init {level = n, weight = 2, sign = 1}
            val vPlus = locateEllEigenspace (mPlus, eMin)
            val psiPlus = makePrimitiveSym (mPlus, Vector.tabulate (dim mPlus, fn i => RatMat.sub (vPlus, i, 0)))
            val cPlus = computeExactEllScale (mPlus, eMin, psiPlus, true)
            val phiPlus = scaleSym (cPlus, psiPlus)
            val mMinus = init {level = n, weight = 2, sign = ~1}
            val vMinus = locateEllEigenspace (mMinus, eMin)
            val psiMinus = makePrimitiveSym (mMinus, Vector.tabulate (dim mMinus, fn i => RatMat.sub (vMinus, i, 0)))
            val cMinus = computeExactEllScale (mMinus, eMin, psiMinus, false)
            val phiMinus = scaleSym (cMinus, psiMinus)
            val comb = Vector.tabulate (#numCosets (#ct m), fn u =>
              vAdd (Vector.sub (#manin phiPlus, u), Vector.sub (#manin phiMinus, u)))
          in
            (m, {level = n, weight = 2, manin = comb})
          end
        else
          let
            val vEig = locateEllEigenspace (m, eMin)
            val psi = makePrimitiveSym (m, Vector.tabulate (dim m, fn i => RatMat.sub (vEig, i, 0)))
            val cScale = computeExactEllScale (m, eMin, psi, sign = 1)
          in
            (m, scaleSym (cScale, psi))
          end
      end

  fun ellWeilCurve (e : Ell.curve_q)
        : {strongWeil : Ell.curve_q, classCurves : Ell.curve_q list, periods : ComplexBall.t list} =
    let
      val (eMin, _) = Ell.minimalModel e
      val gr = Ell.globalRed eMin
      val n = IntInf.toInt (#conductor gr)
      val mPlus = init {level = n, weight = 2, sign = 1}
      val mMinus = init {level = n, weight = 2, sign = ~1}
      val vPlus = locateEllEigenspace (mPlus, eMin)
      val psiPlus = makePrimitiveSym (mPlus, Vector.tabulate (dim mPlus, fn i => RatMat.sub (vPlus, i, 0)))
      val cPlus = computeExactEllScale (mPlus, eMin, psiPlus, true)
      val phiPlus = scaleSym (cPlus, psiPlus)
      val vMinus = locateEllEigenspace (mMinus, eMin)
      val psiMinus = makePrimitiveSym (mMinus, Vector.tabulate (dim mMinus, fn i => RatMat.sub (vMinus, i, 0)))
      val cMinus = computeExactEllScale (mMinus, eMin, psiMinus, false)
      val phiMinus = scaleSym (cMinus, psiMinus)
      (* Compute H_1(X_0(N), Z) cycles from Kulkarni Farey polygon *)
      val fd = getFareyData mPlus
      val cuspsN = allCusps n
      val numCuspsN = List.length cuspsN
      fun cuspClassIdx (cOpt : Rational.t option) : int =
        let
          val (p, q) = cuspToPair cOpt
          val nInf = IntInf.fromInt n
          val {u = d, ...} = FactorInt.gcdExt (p, q)
          fun find (_, []) = 0
            | find (idx, (p0, q0) :: rest) =
                let
                  val {u = d0, ...} = FactorInt.gcdExt (p0, q0)
                  val modulus = gcdInf (IntInf.* (q, q0), nInf)
                  val diff = IntInf.- (IntInf.* (q, d0), IntInf.* (d, q0))
                in
                  if IntInf.mod (diff, modulus) = i0 then idx
                  else find (idx + 1, rest)
                end
        in
          find (0, cuspsN)
        end
      val genEdges = #genInfo fd
      val numG = Vector.length genEdges
      (* Boundary matrix: rows = cusps (numCuspsN), cols = generators (numG) *)
      val bndRows = Array.tabulate (numCuspsN, fn _ => Array.array (numG, i0))
      val () = Vector.appi (fn (gi, (ei, _, _)) =>
        let
          val edge = Vector.sub (#edges fd, ei)
          val c1 = cuspClassIdx (pairToCusp (#p1 edge, #q1 edge))
          val c2 = cuspClassIdx (pairToCusp (#p2 edge, #q2 edge))
        in
          if c1 <> c2 then
            (Array.update (Array.sub (bndRows, c1), gi, IntInf.- (Array.sub (Array.sub (bndRows, c1), gi), i1));
             Array.update (Array.sub (bndRows, c2), gi, IntInf.+ (Array.sub (Array.sub (bndRows, c2), gi), i1)))
          else ()
        end) genEdges
      val bndMat = IntMat.fromRows (Vector.tabulate (numCuspsN, fn r => Array.vector (Array.sub (bndRows, r))))
      val h1Ker = IntMat.kerInt bndMat (* numG x rankH1 *)
      val rankH1 = IntMat.cols h1Ker
      (* Evaluate (phiPlus, phiMinus) on each generator *)
      val genPlus = Vector.tabulate (numG, fn gi =>
        let
          val (ei, _, _) = Vector.sub (genEdges, gi)
          val edge = Vector.sub (#edges fd, ei)
          val p1 = pairToCusp (#p1 edge, #q1 edge)
          val p2 = pairToCusp (#p2 edge, #q2 edge)
        in
          RatPoly.coeff (eval (mPlus, phiPlus, SOME (p1, p2)), 0)
        end)
      val genMinus = Vector.tabulate (numG, fn gi =>
        let
          val (ei, _, _) = Vector.sub (genEdges, gi)
          val edge = Vector.sub (#edges fd, ei)
          val p1 = pairToCusp (#p1 edge, #q1 edge)
          val p2 = pairToCusp (#p2 edge, #q2 edge)
        in
          RatPoly.coeff (eval (mMinus, phiMinus, SOME (p1, p2)), 0)
        end)
      (* Modular period lattice Lambda_f in coordinates (Omega^+_{eMin}, i * Omega^-_{eMin}) *)
      val fVecs = List.tabulate (rankH1, fn c =>
        let
          fun sumG (gi, ap, am) =
            if gi >= numG then (ap, am)
            else
              let val coef = Rational.fromIntInf (IntMat.sub (h1Ker, gi, c)) in
                sumG (gi + 1,
                      Rational.+ (ap, Rational.* (coef, Vector.sub (genPlus, gi))),
                      Rational.+ (am, Rational.* (coef, Vector.sub (genMinus, gi))))
              end
        in
          sumG (0, r0, r0)
        end)
      val prec = 128
      val (omPlus0, omMinus0) = omegaPlusMinus (prec, eMin)
      val {curves = classCurvesRaw, degrees} = Ell.isomatQ eMin
      val maxDeg =
        let
          val mr = IntMat.rows degrees and mc = IntMat.cols degrees
          fun loop (i, j, acc) =
            if i >= mr then acc
            else if j >= mc then loop (i + 1, 0, acc)
            else
              let val v = IntInf.abs (IntMat.sub (degrees, i, j))
              in loop (i, j + 1, if IntInf.> (v, acc) then v else acc) end
        in
          IntInf.max (IntInf.fromInt 100, IntInf.* (i4, loop (0, 0, i1)))
        end
      (* Evaluate each curve in the isogeny class *)
      fun evalCurve (ei : Ell.curve_q) =
        let
          val (eiMin, _) = Ell.minimalModel ei
          val (omPlusI, omMinusI) = omegaPlusMinus (prec, eiMin)
          val ratioPlus = BallAnalysis.bestAppr (RealBall.divide prec (omPlusI, omPlus0), maxDeg)
          val ratioMinus = BallAnalysis.bestAppr (RealBall.divide prec (omMinusI, omMinus0), maxDeg)
          val discI = #disc (Ell.invariantsCtx RingCtx.ratFieldCtx (Ell.modelQ eiMin))
          val isPosDisc = Rational.> (discI, r0)
          (* Period lattice L_i in basis (omPlus0, i*omMinus0):
             if disc > 0: Z * (ratioPlus, 0) + Z * (0, ratioMinus)
             if disc < 0: Z * (ratioPlus, 0) + Z * (ratioPlus/2, ratioMinus/2) *)
          val lInvMat =
            if isPosDisc then
              RatMat.fromRows (Vector.fromList [
                Vector.fromList [Rational.inv ratioPlus, r0],
                Vector.fromList [r0, Rational.inv ratioMinus]
              ])
            else
              (* L_i = [rp, rp/2; 0, rm/2], so L_i^-1 = [1/rp, -1/rm; 0, 2/rm] *)
              RatMat.fromRows (Vector.fromList [
                Vector.fromList [Rational.inv ratioPlus, Rational.~ (Rational.inv ratioMinus)],
                Vector.fromList [r0, Rational./ (r2, ratioMinus)]
              ])
          val containsF = List.all (fn (fp, fm) =>
            let
              val c0 = Rational.+ (Rational.* (RatMat.sub (lInvMat, 0, 0), fp),
                                   Rational.* (RatMat.sub (lInvMat, 0, 1), fm))
              val c1 = Rational.+ (Rational.* (RatMat.sub (lInvMat, 1, 0), fp),
                                   Rational.* (RatMat.sub (lInvMat, 1, 1), fm))
            in
              Rational.isInt c0 andalso Rational.isInt c1
            end) fVecs
          val covolume =
            if isPosDisc then Rational.* (ratioPlus, ratioMinus)
            else Rational./ (Rational.* (ratioPlus, ratioMinus), r2)
        in
          (ei, containsF, covolume)
        end
      val evaluated = List.map evalCurve classCurvesRaw
      val validCurves = List.filter #2 evaluated
      val strongWeil =
        case validCurves of
          [] => eMin
        | first :: rest =>
            #1 (List.foldl (fn (x, best) =>
              if Rational.> (#3 x, #3 best) then x else best) first rest)
      val (swMin, _) = Ell.minimalModel strongWeil
      val swWq = Ell.modelQ swMin
      val swC = Ell.initC prec {
        a1 = ComplexBall.fromRational prec (#a1 swWq),
        a2 = ComplexBall.fromRational prec (#a2 swWq),
        a3 = ComplexBall.fromRational prec (#a3 swWq),
        a4 = ComplexBall.fromRational prec (#a4 swWq),
        a6 = ComplexBall.fromRational prec (#a6 swWq)
      }
      val {omega1, omega2, ...} = Ell.periods prec swC
    in
      {strongWeil = strongWeil, classCurves = classCurvesRaw, periods = [omega1, omega2]}
    end

  (* ---- Pollack-Stevens Overconvergent Modular Symbols & p-adic L-functions ---- *)

  (* Representation of elements in Q_p or Q_p[alpha]/(alpha^2 - tr*alpha + norm = 0) *)
  datatype qp_ext =
      Qp1 of Padic.t
    | Qp2 of Padic.t * Padic.t (* c0 + c1 * alpha *)

  type ext_ctx = {
    field : Padic.field,
    p : IntInf.int,
    workPrec : int,
    isExt : bool,
    tr : Padic.t,
    norm : Padic.t
  }

  fun extZero (ec : ext_ctx) : qp_ext =
    if #isExt ec then Qp2 (Padic.zero (#field ec, #workPrec ec), Padic.zero (#field ec, #workPrec ec))
    else Qp1 (Padic.zero (#field ec, #workPrec ec))

  fun extFromInt (ec : ext_ctx, n : IntInf.int) : qp_ext =
    let val v = Padic.fromInt (#field ec, n, #workPrec ec) in
      if #isExt ec then Qp2 (v, Padic.zero (#field ec, #workPrec ec)) else Qp1 v
    end

  fun extFromRat (ec : ext_ctx, r : Rational.t) : qp_ext =
    let val v = Padic.fromRat (#field ec, r, #workPrec ec) in
      if #isExt ec then Qp2 (v, Padic.zero (#field ec, #workPrec ec)) else Qp1 v
    end

  fun extAdd (ec : ext_ctx, a : qp_ext, b : qp_ext) : qp_ext =
    let val f = #field ec in
      case (a, b) of
        (Qp1 x, Qp1 y) => Qp1 (Padic.add (f, x, y))
      | (Qp2 (x0, x1), Qp2 (y0, y1)) => Qp2 (Padic.add (f, x0, y0), Padic.add (f, x1, y1))
      | _ => MathError.raiseError (MathError.RingMismatch, "ModSym.extAdd", "field mismatch")
    end

  fun extSub (ec : ext_ctx, a : qp_ext, b : qp_ext) : qp_ext =
    let val f = #field ec in
      case (a, b) of
        (Qp1 x, Qp1 y) => Qp1 (Padic.sub (f, x, y))
      | (Qp2 (x0, x1), Qp2 (y0, y1)) => Qp2 (Padic.sub (f, x0, y0), Padic.sub (f, x1, y1))
      | _ => MathError.raiseError (MathError.RingMismatch, "ModSym.extSub", "field mismatch")
    end

  fun extNeg (ec : ext_ctx, a : qp_ext) : qp_ext =
    let val f = #field ec in
      case a of
        Qp1 x => Qp1 (Padic.neg (f, x))
      | Qp2 (x0, x1) => Qp2 (Padic.neg (f, x0), Padic.neg (f, x1))
    end

  fun extMul (ec : ext_ctx, a : qp_ext, b : qp_ext) : qp_ext =
    let val f = #field ec in
      case (a, b) of
        (Qp1 x, Qp1 y) => Qp1 (Padic.mul (f, x, y))
      | (Qp2 (a0, a1), Qp2 (b0, b1)) =>
          (* (a0 + a1*alpha)(b0 + b1*alpha) = (a0*b0 - a1*b1*norm) + (a0*b1 + a1*b0 + a1*b1*tr)*alpha *)
          let
            val a1b1 = Padic.mul (f, a1, b1)
            val c0 = Padic.sub (f, Padic.mul (f, a0, b0), Padic.mul (f, a1b1, #norm ec))
            val c1 = Padic.add (f, Padic.add (f, Padic.mul (f, a0, b1), Padic.mul (f, a1, b0)),
                                   Padic.mul (f, a1b1, #tr ec))
          in
            Qp2 (c0, c1)
          end
      | _ => MathError.raiseError (MathError.RingMismatch, "ModSym.extMul", "field mismatch")
    end

  fun extScalePadic (ec : ext_ctx, s : Padic.t, a : qp_ext) : qp_ext =
    let val f = #field ec in
      case a of
        Qp1 x => Qp1 (Padic.mul (f, s, x))
      | Qp2 (x0, x1) => Qp2 (Padic.mul (f, s, x0), Padic.mul (f, s, x1))
    end

  fun extInv (ec : ext_ctx, a : qp_ext) : qp_ext =
    let val f = #field ec in
      case a of
        Qp1 x => Qp1 (Padic.inv (f, x))
      | Qp2 (a0, a1) =>
          (* Conj(a0 + a1*alpha) = (a0 + a1*tr) - a1*alpha; N(a) = a0^2 + a0*a1*tr + a1^2*norm *)
          let
            val nm = Padic.add (f, Padic.mul (f, a0, a0),
                       Padic.add (f, Padic.mul (f, Padic.mul (f, a0, a1), #tr ec),
                                     Padic.mul (f, Padic.mul (f, a1, a1), #norm ec)))
            val c0 = Padic.divF (f, Padic.add (f, a0, Padic.mul (f, a1, #tr ec)), nm)
            val c1 = Padic.divF (f, Padic.neg (f, a1), nm)
          in
            Qp2 (c0, c1)
          end
    end

  fun extDiv (ec : ext_ctx, a : qp_ext, b : qp_ext) : qp_ext =
    extMul (ec, a, extInv (ec, b))

  fun extProj0 (a : qp_ext) : Padic.t =
    case a of Qp1 x => x | Qp2 (x0, _) => x0

  fun extIsZero (a : qp_ext) : bool =
    case a of
      Qp1 x => Padic.isZero x
    | Qp2 (x0, x1) => Padic.isZero x0 andalso Padic.isZero x1

  (* Distribution in D_{k-2} / Fil^M: vector of length M of moments m_0..m_{M-1} in Q_p(alpha) *)
  type dist = qp_ext vector

  fun distAdd (ec : ext_ctx, a : dist, b : dist) : dist =
    Vector.tabulate (Vector.length a, fn i => extAdd (ec, Vector.sub (a, i), Vector.sub (b, i)))

  fun distSub (ec : ext_ctx, a : dist, b : dist) : dist =
    Vector.tabulate (Vector.length a, fn i => extSub (ec, Vector.sub (a, i), Vector.sub (b, i)))

  fun distScale (ec : ext_ctx, c : qp_ext, a : dist) : dist =
    Vector.map (fn x => extMul (ec, c, x)) a

  fun distActionMatInt (p : IntInf.int, wpMod : int, w : int, mLim : int, g : sl2) : IntInf.int array array =
    let
      val pPow = powInf (p, wpMod)
      val aMod = modPos (#u00 g, pPow)
      val bMod = modPos (#u01 g, pPow)
      val cMod = modPos (#u10 g, pPow)
      val dMod = modPos (#u11 g, pPow)
      val invDRaw = #u (FactorInt.gcdExt (dMod, pPow))
      val invD = modPos (invDRaw, pPow)
      val negCD = modPos (IntInf.~ (IntInf.* (cMod, invD)), pPow)
      fun seriesMul (s1 : IntInf.int array, s2 : IntInf.int array) : IntInf.int array =
        Array.tabulate (mLim, fn k =>
          let
            fun sum i acc =
              if i > k then modPos (acc, pPow)
              else
                let val v1 = Array.sub (s1, i) and v2 = Array.sub (s2, k - i) in
                  if v1 = i0 orelse v2 = i0 then sum (i + 1) acc
                  else sum (i + 1) (IntInf.+ (acc, IntInf.* (v1, v2)))
                end
          in
            sum 0 i0
          end)
      val linAB = Array.tabulate (mLim, fn i => if i = 0 then bMod else if i = 1 then aMod else i0)
      val linCD = Array.tabulate (mLim, fn i => if i = 0 then dMod else if i = 1 then cMod else i0)
      val invCD = Array.array (mLim, i0)
      val () =
        let
          fun fill (k, cur) =
            if k >= mLim then ()
            else (Array.update (invCD, k, modPos (IntInf.* (invD, cur), pPow));
                  fill (k + 1, modPos (IntInf.* (cur, negCD), pPow)))
        in
          fill (0, i1)
        end
      val cdPowW =
        let
          fun powS (0, acc) = acc
            | powS (e, acc) = powS (e - 1, seriesMul (acc, linCD))
          val unitS = Array.tabulate (mLim, fn i => if i = 0 then i1 else i0)
        in
          powS (w, unitS)
        end
      val mat = Array.array (mLim, Array.array (mLim, i0))
      val stepFactor = seriesMul (linAB, invCD)
      fun loop (n, cur) =
        if n >= mLim then ()
        else
          (Array.update (mat, n, cur);
           if n + 1 < mLim then loop (n + 1, seriesMul (cur, stepFactor)) else ())
    in
      loop (0, cdPowW);
      mat
    end

  fun distActionMat (ec : ext_ctx, w : int, mLim : int, g : sl2) : Padic.t array array =
    let
      val f = #field ec
      val wp = #workPrec ec
      val intMat = distActionMatInt (#p ec, wp, w, mLim, g)
    in
      Array.tabulate (mLim, fn n =>
        let val row = Array.sub (intMat, n) in
          Array.tabulate (mLim, fn r => Padic.fromInt (f, Array.sub (row, r), wp))
        end)
    end

  fun distApplyPadicMat (ec : ext_ctx, mat : Padic.t array array, mu : dist) : dist =
    let val mLim = Vector.length mu in
      Vector.tabulate (mLim, fn n =>
        let
          val row = Array.sub (mat, n)
          fun sum r acc =
            if r >= mLim then acc
            else
              let val c = Array.sub (row, r) and mr = Vector.sub (mu, r) in
                if Padic.isZero c orelse extIsZero mr then sum (r + 1) acc
                else sum (r + 1) (extAdd (ec, acc, extScalePadic (ec, c, mr)))
              end
        in
          sum 0 (extZero ec)
        end)
    end

  fun distAct (ec : ext_ctx, w : int, g : sl2, mu : dist) : dist =
    distApplyPadicMat (ec, distActionMat (ec, w, Vector.length mu, g), mu)

  (* Action of alpha_j^* where alpha_j = [1, -j; 0, p] (for 0 <= j < p):
     alpha_j^* . z^n = (j + p z)^n = sum_{r=0}^n binom(n, r) j^{n-r} p^r z^r *)
  fun distActAlphaJ (ec : ext_ctx, mLim : int, j : int, pMul : IntInf.int, mu : dist) : dist =
    let
      val f = #field ec
      val wp = #workPrec ec
      val pOne = Padic.fromInt (f, i1, wp)
      val jP = Padic.fromInt (f, IntInf.fromInt j, wp)
      val pP = Padic.fromInt (f, pMul, wp)
      (* Precompute j^{n-r} and p^r *)
      val jPows = Array.array (mLim, pOne)
      val pPows = Array.array (mLim, pOne)
      fun fillP i =
        if i >= mLim then ()
        else
          (Array.update (jPows, i, Padic.mul (f, Array.sub (jPows, i - 1), jP));
           Array.update (pPows, i, Padic.mul (f, Array.sub (pPows, i - 1), pP));
           fillP (i + 1))
      val () = fillP 1
    in
      Vector.tabulate (mLim, fn n =>
        let
          fun sum r acc =
            if r > n then acc
            else
              let
                val b = Padic.fromInt (f, binomInf (n, r), wp)
                val coef = Padic.mul (f, b, Padic.mul (f, Array.sub (jPows, n - r), Array.sub (pPows, r)))
              in
                sum (r + 1) (extAdd (ec, acc, extScalePadic (ec, coef, Vector.sub (mu, r))))
              end
        in
          sum 0 (extZero ec)
        end)
    end

  (* Decompose every coset u of Gamma_0(N') as a Z[Gamma_0(N')]-linear combination of Farey edges!
     Returns vector of length numCosets(N') of (coeff * gamma * edgeIdx) lists *)
  type edge_comb = (int * sl2 * int) list (* (sign +/-1, gamma in Gamma_0(N'), edgeIdx in Farey) *)

  fun simplifyEdgeComb (comb : edge_comb) : edge_comb =
    let
      fun cmpTerm ((_, h1 : sl2, e1 : int), (_, h2 : sl2, e2 : int)) : order =
        case Int.compare (e1, e2) of
          EQUAL =>
            (case IntInf.compare (#u00 h1, #u00 h2) of
              EQUAL =>
                (case IntInf.compare (#u01 h1, #u01 h2) of
                  EQUAL =>
                    (case IntInf.compare (#u10 h1, #u10 h2) of
                      EQUAL => IntInf.compare (#u11 h1, #u11 h2)
                    | c => c)
                | c => c)
            | c => c)
        | c => c
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xs, y :: ys) =
            case cmpTerm (x, y) of
              LESS => x :: merge (xs, y :: ys)
            | GREATER => y :: merge (x :: xs, ys)
            | EQUAL =>
                let val ns = #1 x + #1 y in
                  if ns = 0 then merge (xs, ys)
                  else (ns, #2 x, #3 x) :: merge (xs, ys)
                end
      fun msort [] = []
        | msort [x] = if #1 x = 0 then [] else [x]
        | msort xs =
            let
              fun split ([], a, b) = (a, b)
                | split (x :: rest, a, b) = split (rest, b, x :: a)
              val (a, b) = split (xs, [], [])
            in
              merge (msort a, msort b)
            end
    in
      msort comb
    end

  fun buildCosetToFareyDecomp (ct : coset_table, fd : farey_data) : edge_comb vector =
    let
      val r = #numCosets ct
      val n = #level ct
      val edges = #edges fd
    in
      if n = 1 then
        Vector.tabulate (r, fn _ => [(~1, sl2Id, 0)])
      else
        let
          val bestLen = Array.array (r, 1000000000)
          val decomp = Array.array (r, NONE : edge_comb option)
          val maxBucket = 512
          val buckets : int list array = Array.array (maxBucket + 1, [])
          val filledCount = ref 0
          val sl2V : sl2 = {u00 = i1, u01 = IntInf.fromInt (~1), u10 = i1, u11 = i0} (* T * S *)
          val sl2V2 = matMul (sl2V, sl2V)
          fun relaxCoset (u : int, gammaInv : sl2, comb : edge_comb) =
            let
              val len = List.length comb
            in
              if len < Array.sub (bestLen, u) then
                let
                  val combU = List.map (fn (s, h, ei) => (s, matMul (gammaInv, h), ei)) comb
                  val wasNone = case Array.sub (decomp, u) of NONE => true | SOME _ => false
                in
                  if wasNone then filledCount := !filledCount + 1 else ();
                  Array.update (bestLen, u, len);
                  Array.update (decomp, u, SOME combU);
                  if len <= maxBucket then
                    Array.update (buckets, len, u :: Array.sub (buckets, len))
                  else ()
                end
              else ()
            end
          fun relaxMat (g : sl2, comb : edge_comb) =
            let
              val u = lookupCoset (ct, g)
              val mU = Vector.sub (#reps ct, u)
              val gammaInv = matMul (mU, matInvSl2 g)
            in
              relaxCoset (u, gammaInv, comb)
            end
          (* 1. Seed boundary edges M_i and M_i * S (length 1) *)
          val () = Vector.appi (fn (ei, edge) =>
            let val g = #mat edge in
              relaxMat (g, [(~1, sl2Id, ei)]);
              relaxMat (matMul (g, sl2S), [(1, sl2Id, ei)])
            end) edges
          (* Also seed root triangle mRoot = [0,1;-1,1] via e_0 + e_1 (length 2) *)
          val mRoot : sl2 = {u00 = i0, u01 = i1, u10 = IntInf.fromInt (~1), u11 = i1}
          val () = relaxMat (mRoot, [(1, sl2Id, 0), (1, sl2Id, 1)])
          val () = relaxMat (matMul (mRoot, sl2S), [(~1, sl2Id, 0), (~1, sl2Id, 1)])
          (* 2. Bucket-Dijkstra over S-flips and V-triangles *)
          fun popBucket b =
            if b > maxBucket orelse !filledCount >= r then ()
            else
              case Array.sub (buckets, b) of
                [] => popBucket (b + 1)
              | u :: rest =>
                  let
                    val () = Array.update (buckets, b, rest)
                  in
                    if b <> Array.sub (bestLen, u) then popBucket b
                    else
                      let
                        val combU = valOf (Array.sub (decomp, u))
                        val mU = Vector.sub (#reps ct, u)
                        (* S-flip: mU * S -> -combU *)
                        val negCombU = List.map (fn (s, h, ei) => (~s, h, ei)) combU
                        val () = relaxMat (matMul (mU, sl2S), negCombU)
                        (* V-triangle: mU + mU*V + mU*V^2 = 0 *)
                        val g1 = matMul (mU, sl2V)
                        val u1 = lookupCoset (ct, g1)
                        val g2 = matMul (mU, sl2V2)
                        val u2 = lookupCoset (ct, g2)
                        val () =
                          case Array.sub (decomp, u1) of
                            NONE => ()
                          | SOME comb1 =>
                              let
                                val gamma1 = matMul (g1, matInvSl2 (Vector.sub (#reps ct, u1)))
                                val mapped1 = List.map (fn (s, h, ei) => (~s, matMul (gamma1, h), ei)) comb1
                                val cand = simplifyEdgeComb (negCombU @ mapped1)
                              in
                                relaxMat (g2, cand)
                              end
                        val () =
                          case Array.sub (decomp, u2) of
                            NONE => ()
                          | SOME comb2 =>
                              let
                                val gamma2 = matMul (g2, matInvSl2 (Vector.sub (#reps ct, u2)))
                                val mapped2 = List.map (fn (s, h, ei) => (~s, matMul (gamma2, h), ei)) comb2
                                val cand = simplifyEdgeComb (negCombU @ mapped2)
                              in
                                relaxMat (g1, cand)
                              end
                      in
                        popBucket b
                      end
                  end
          val () = popBucket 1
          (* 3. Fallback to Stern-Brocot only if any coset exceeded maxBucket *)
          val () =
            if !filledCount < r then
              let
                fun setDecomp (g : sl2, comb : edge_comb) =
                  let
                    val u = lookupCoset (ct, g)
                    val mU = Vector.sub (#reps ct, u)
                    val gammaInv = matMul (mU, matInvSl2 g)
                  in
                    case Array.sub (decomp, u) of
                      NONE => Array.update (decomp, u, SOME (List.map (fn (s, h, ei) => (s, matMul (gammaInv, h), ei)) comb))
                    | SOME _ => ()
                  end
                fun traverse (SbLeaf ei) : edge_comb = [(1, sl2Id, ei)]
                  | traverse (SbSplit {p1, q1, pm = _, qm = _, p2, q2, left, right}) =
                      let
                        val cL = traverse left
                        val cR = traverse right
                        val cSum = cL @ cR
                        val cNeg = List.map (fn (s, h, ei) => (~s, h, ei)) cSum
                        val mMat : sl2 = {u00 = IntInf.~ p1, u01 = p2, u10 = IntInf.~ q1, u11 = q2}
                      in
                        setDecomp (mMat, cNeg);
                        setDecomp (matMul (mMat, sl2S), cSum);
                        cSum
                      end
              in
                ignore (traverse (valOf (#sbTree fd)))
              end
            else ()
        in
          Vector.tabulate (r, fn u =>
            case Array.sub (decomp, u) of
              SOME comb => comb
            | NONE => MathError.raiseError (MathError.Domain, "ModSym.toOms", "incomplete Farey coset table"))
        end
    end

  fun evalPathAsEdgeComb (ct : coset_table, cosetDecomp : edge_comb vector,
                          aOpt : Rational.t option, bOpt : Rational.t option) : edge_comb =
    let
      fun sameSl2 (a : sl2, b : sl2) =
        #u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b
      val stepsA = unimodularStepsToInf (cuspToPair aOpt)
      val stepsB = unimodularStepsToInf (cuspToPair bOpt)
      fun stripPrefix (x :: xs, y :: ys) =
            if sameSl2 (x, y) then stripPrefix (xs, ys) else (x :: xs, y :: ys)
        | stripPrefix pair = pair
      val (remA, remB) = stripPrefix (stepsA, stepsB)
      fun stepsToComb (steps : sl2 list, signMul : int, acc : edge_comb) : edge_comb =
        List.foldl (fn (g, a) =>
          let
            val u = lookupCoset (ct, g)
            val mU = Vector.sub (#reps ct, u)
            val gamma = matMul (g, matInvSl2 mU)
            val combU = Vector.sub (cosetDecomp, u)
          in
            List.foldl (fn ((s, h, ei), a2) =>
              (signMul * s, matMul (gamma, h), ei) :: a2) a combU
          end) acc steps
      val cA = stepsToComb (remA, ~1, [])
      val cB = stepsToComb (remB, 1, cA)
    in
      simplifyEdgeComb cB
    end

  (* ---- padic_ctx, oms, padic_moments ---- *)

  type padic_ctx_rec = {
    space : space,
    p : IntInf.int,
    relPrec : int,
    workPrec : int,
    mMoments : int,
    slopeOpt : int option,
    field : Padic.field,
    levelNp : int,
    ctNp : coset_table,
    fdNp : farey_data,
    cosetDecomp : edge_comb vector
  }

  type padic_ctx = padic_ctx_rec

  type oms_rec = {
    ctx : padic_ctx,
    ec : ext_ctx,
    alpha : qp_ext,
    ap : Rational.t,
    edgeVals : dist vector (* length = numEdges(fdNp) *)
  }

  type oms = oms_rec

  type padic_moments_rec = {
    ctx : padic_ctx,
    ec : ext_ctx,
    twistDisc : IntInf.int,
    (* Branch distributions: for odd p, a = 1..p-1 (length p-1); for p=2, a in {1, 3} (length 2) *)
    branches : (IntInf.int * dist) vector
  }

  type padic_moments = padic_moments_rec

  fun ceilLogP (n : int, p : IntInf.int) : int =
    let
      val nInf = IntInf.fromInt n
      fun loop (cur, acc) =
        if IntInf.> (cur, nInf) then acc
        else loop (IntInf.* (cur, p), acc + 1)
    in
      loop (i1, 0)
    end

  fun padicInit (m : space, p : IntInf.int, relPrec : int, slopeOpt : int option) : padic_ctx =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "ModSym.padicInit", "p must be prime")
    else if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "ModSym.padicInit", "relPrec must be >= 1")
    else if (case slopeOpt of SOME s => s < 0 | NONE => false) then
      MathError.raiseError (MathError.Domain, "ModSym.padicInit", "slope bound must be >= 0")
    else
      let
        val field = Padic.makeField p
        val pInt = IntInf.toInt p
        val n = #level m
        val levelNp = if n mod pInt = 0 then n else n * pInt
        val mMoments = Int.max (relPrec + relPrec div Int.max (1, pInt - 1) + ceilLogP (relPrec + 4, p) + 2, 5)
        val workPrec = relPrec + ceilLogP (mMoments + 2, p) + 5
        val ctNp = buildCosetTable levelNp
        val fdNp = computeFareyData levelNp
        val cosetDecomp = buildCosetToFareyDecomp (ctNp, fdNp)
      in
        {
          space = m,
          p = p,
          relPrec = relPrec,
          workPrec = workPrec,
          mMoments = mMoments,
          slopeOpt = slopeOpt,
          field = field,
          levelNp = levelNp,
          ctNp = ctNp,
          fdNp = fdNp,
          cosetDecomp = cosetDecomp
        }
      end

  fun toOms (ctx : padic_ctx, eigSym : sym) : oms =
    let
      val m = #space ctx
      val n = #level m
      val k = #weight m
      val w = k - 2
      val p = #p ctx
      val pInt = IntInf.toInt p
      val f = #field ctx
      val wp = #workPrec ctx
      val mLim = #mMoments ctx
      val () =
        if #level eigSym <> n orelse #weight eigSym <> k then
          MathError.raiseError (MathError.RingMismatch, "ModSym.toOms", "symbol does not match context space")
        else if not (isSymbol (m, eigSym)) then
          MathError.raiseError (MathError.Domain, "ModSym.toOms", "input is not a valid modular symbol")
        else ()
      (* 1. Determine T_p eigenvalue a_p *)
      val tpSym = applyHeckePrimeSym (m, pInt, #manin eigSym)
      val r = #numCosets (#ct m)
      fun findNz u =
        if u >= r then NONE
        else
          let
            val qu = Vector.sub (#manin eigSym, u)
            fun findJ j =
              if j > w then NONE
              else
                let val c = Vector.sub (qu, j) in
                  if not (Rational.isZero c) then SOME (u, j, c) else findJ (j + 1)
                end
          in
            case findJ 0 of
              SOME res => SOME res
            | NONE => findNz (u + 1)
          end
      val ap =
        case findNz 0 of
          NONE => MathError.raiseError (MathError.Domain, "ModSym.toOms", "cannot lift zero symbol")
        | SOME (u0, j0, c0) =>
            let
              val tpVal = Vector.sub (Vector.sub (tpSym, u0), j0)
              val apCand = Rational./ (tpVal, c0)
              fun verify u =
                if u >= r then true
                else
                  let
                    val lhs = Vector.sub (tpSym, u)
                    val rhs = vScale (apCand, Vector.sub (#manin eigSym, u))
                  in
                    vIsZero (vSub (lhs, rhs)) andalso verify (u + 1)
                  end
            in
              if verify 0 then apCand
              else MathError.raiseError (MathError.Domain, "ModSym.toOms", "symbol is not a Hecke eigensymbol for T_p")
            end
      (* 2. Solve alpha^2 - ap * alpha + p^(k-1) = 0 (or alpha = ap if p | N) *)
      val (ec, alpha) : ext_ctx * qp_ext =
        if n mod pInt = 0 then
          if Rational.isZero ap then
            MathError.raiseError (MathError.Domain, "ModSym.toOms", "critical/zero U_p eigenvalue")
          else
            let
              val ec0 : ext_ctx = {field = f, p = p, workPrec = wp, isExt = false,
                                   tr = Padic.zero (f, wp), norm = Padic.zero (f, wp)}
            in
              (ec0, extFromRat (ec0, ap))
            end
        else
          let
            val apP = Padic.fromRat (f, ap, wp)
            val pk1 = Padic.fromInt (f, powInf (p, k - 1), wp)
            val discP = Padic.sub (f, Padic.mul (f, apP, apP), Padic.mul (f, Padic.fromInt (f, i4, wp), pk1))
            val apVal = Padic.valuation apP
          in
            if apVal < 0 then
              MathError.raiseError (MathError.Domain, "ModSym.toOms", "a_p is not p-integral")
            else if apVal = 0 andalso p > i2 then
              (* Ordinary odd prime: Hensel lift alpha = ap mod p *)
              let
                fun hensel (aCur, iter) =
                  if iter <= 0 then aCur
                  else
                    let
                      val fx = Padic.add (f, Padic.sub (f, Padic.mul (f, aCur, aCur), Padic.mul (f, apP, aCur)), pk1)
                      val dfx = Padic.sub (f, Padic.mul (f, Padic.fromInt (f, i2, wp), aCur), apP)
                    in
                      hensel (Padic.sub (f, aCur, Padic.divF (f, fx, dfx)), iter - 1)
                    end
                val alphaP = hensel (apP, wp + 4)
                val ec0 : ext_ctx = {field = f, p = p, workPrec = wp, isExt = false,
                                     tr = Padic.zero (f, wp), norm = Padic.zero (f, wp)}
              in
                (ec0, Qp1 alphaP)
              end
            else
              case Padic.sqrtOpt (f, discP) of
                SOME sq =>
                  let
                    val twoP = Padic.fromInt (f, i2, wp)
                    val r1 = Padic.divF (f, Padic.add (f, apP, sq), twoP)
                    val r2 = Padic.divF (f, Padic.sub (f, apP, sq), twoP)
                    val alphaP = if Padic.valuation r1 <= Padic.valuation r2 then r1 else r2
                    val ec0 : ext_ctx = {field = f, p = p, workPrec = wp, isExt = false,
                                         tr = Padic.zero (f, wp), norm = Padic.zero (f, wp)}
                  in
                    (ec0, Qp1 alphaP)
                  end
              | NONE =>
                  let
                    val ec2 : ext_ctx = {field = f, p = p, workPrec = wp, isExt = true,
                                         tr = apP, norm = pk1}
                    val alpha2 = Qp2 (Padic.zero (f, wp), Padic.fromInt (f, i1, wp))
                  in
                    (ec2, alpha2)
                  end
          end
      (* Validate slopeOpt: PARI/GP v_p(alpha) <= s *)
      val () =
        case #slopeOpt ctx of
          NONE => ()
        | SOME s =>
            if s < 0 then
              MathError.raiseError (MathError.Domain, "ModSym.toOms", "slope bound must be >= 0")
            else if #isExt ec then
              if k - 1 > 2 * s then
                MathError.raiseError (MathError.Domain, "ModSym.toOms", "symbol slope exceeds bound")
              else ()
            else if Padic.valuation (extProj0 alpha) > s then
              MathError.raiseError (MathError.Domain, "ModSym.toOms", "symbol slope exceeds bound")
            else ()
      (* 3. Evaluate p-stabilized classical symbol phi_alpha on Farey edge [a, b] *)
      val ctN = #ct m
      val maninN = #manin eigSym
      val invAlpha = extInv (ec, alpha)
      val pInf = p
      fun evalPhiAlpha (aOpt : Rational.t option, bOpt : Rational.t option) : vpoly * qp_ext vector =
        let
          val v1 = evalManinPath (ctN, w, maninN, aOpt, bOpt)
          fun toExtVec (v : vpoly) = Vector.map (fn r => extFromRat (ec, r)) v
        in
          if n mod pInt = 0 then
            (v1, toExtVec v1)
          else
            let
              fun mulP NONE = NONE
                | mulP (SOME r) = SOME (Rational.* (Rational.fromIntInf pInf, r))
              val vOld = evalManinPath (ctN, w, maninN, mulP aOpt, mulP bOpt)
              val alphaInf : sl2 = {u00 = pInf, u01 = i0, u10 = i0, u11 = i1}
              val vOldAct = vActAdj (w, alphaInf, vOld)
              val e1 = toExtVec v1
              val eOld = toExtVec vOldAct
              val combined = Vector.tabulate (w + 1, fn j =>
                extSub (ec, Vector.sub (e1, j), extMul (ec, invAlpha, Vector.sub (eOld, j))))
            in
              (v1, combined)
            end
        end
      (* 4. Lift phi_alpha to initial D_{k-2}/Fil^M cocycle on Farey edges of Gamma_0(levelNp) *)
      val fdNp = #fdNp ctx
      val levelNp = #levelNp ctx
      val edgesNp = #edges fdNp
      val numENp = Vector.length edgesNp
      val ctNp = #ctNp ctx
      val polyNp = #poly fdNp
      (* Precompute classical moments m_0..m_{w}:
         phi_alpha = sum_{j=0}^w c_j X^{w-j} Y^j (wait: in vpoly, coeff j is X^j Y^{w-j}!
         And specialization of mu is int (X + z Y)^w dmu(z) = sum_{j=0}^w binom(w, j) m_{w-j} X^j Y^{w-j}
         so c_j = binom(w, j) * m_{w-j} => m_r = c_{w-r} / binom(w, r)!) *)
      fun classicalToDist (coeffs : qp_ext vector) : dist =
        Vector.tabulate (mLim, fn rIdx =>
          if rIdx <= w then
            let val bInv = Rational.make (i1, binomInf (w, rIdx)) in
              extMul (ec, extFromRat (ec, bInv), Vector.sub (coeffs, w - rIdx))
            end
          else extZero ec)
      val edgeArr : dist array = Array.tabulate (numENp, fn ei =>
        let
          val edge = Vector.sub (edgesNp, ei)
          val p1 = pairToCusp (#p1 edge, #q1 edge)
          val p2 = pairToCusp (#p2 edge, #q2 edge)
          val (_, clsCoeffs) = evalPhiAlpha (p1, p2)
        in
          classicalToDist clsCoeffs
        end)
      (* Enforce paired & elliptic constraints on initial lift *)
      val genInfoNp = #genInfo fdNp
      val () = Vector.app (fn (ei, g, ord) =>
        if ord = 2 then
          (* (1 - g) / 2 *)
          let
            val mu = Array.sub (edgeArr, ei)
            val gMu = distAct (ec, w, g, mu)
            val half = extFromRat (ec, Rational.make (i1, i2))
          in
            Array.update (edgeArr, ei, distScale (ec, half, distSub (ec, mu, gMu)))
          end
        else if ord = 3 then
          (* (2 - g - g^2) / 3 *)
          let
            val mu = Array.sub (edgeArr, ei)
            val gMu = distAct (ec, w, g, mu)
            val g2Mu = distAct (ec, w, g, gMu)
            val third = extFromRat (ec, Rational.make (i1, i3))
            val num = distSub (ec, distScale (ec, extFromInt (ec, i2), mu), distAdd (ec, gMu, g2Mu))
          in
            Array.update (edgeArr, ei, distScale (ec, third, num))
          end
        else
          case #kind (Vector.sub (edgesNp, ei)) of
            EdgePaired (ej, _) =>
              (* g maps e_ei -> -e_ej, so Phi(e_ej) = -g^-1 . Phi(e_ei) (wait: e_ej = -g^-1 e_ei or -g e_ei?
                 Recall g_i = M_i S^-1 M_j^-1 => g_i M_j S = M_i => g_i(-e_j) = e_i => -g_i(e_j) = e_i => g_i^-1(e_i) = -e_j!
                 Let's check: for e_0=[1,oo], e_1=[oo,0], g_0=T, T(e_1)=[1, oo]? No, T([oo,0])=[oo,1]=-e_0, so -T(e_1)=e_0!) *)
              let
                val muI = Array.sub (edgeArr, ei)
                val gInv = matInvSl2 g
              in
                Array.update (edgeArr, ej, distScale (ec, extFromInt (ec, IntInf.fromInt (~1)), distAct (ec, w, gInv, muI)))
              end
          | _ => ()) genInfoNp
      (* Fix boundary relation sum_{ei in polygon} Phi(e_ei) = 0 in moments w+1 .. mLim-1!
         Recall around the boundary of P, the polygon edges e_0..e_{numENp-1} form a closed cycle!
         Specifically, sum_{ei} Phi(e_ei) MUST equal 0 in D_w!
         And changing Phi(e_{gen_r}) by nu changes Phi(e_{partner}) by -g_r^-1 . nu,
         so total boundary changes by (1 - g_r^-1) . nu (or (1 - g) for paired)! *)
      val boundarySum =
        let
          fun sumEdges i acc =
            if i >= numENp then acc
            else sumEdges (i + 1) (distAdd (ec, acc, Array.sub (edgeArr, i)))
        in
          sumEdges 0 (Vector.tabulate (mLim, fn _ => extZero ec))
        end
      (* Moment w+1 (e.g. moment 1 when k=2) adjustment via a paired generator e_k (k >= 1) with smallest v_p(1 - a^{w+1}/d) *)
      val deltaRef = ref boundarySum
      val () =
        if w + 1 < mLim then
          let
            val nMom = w + 1
            (* Find best generator ei with non-zero coefficient of m_{w+1} in (1 - g_i^-1) *)
            fun findBestGen (gi, bestOpt) =
              if gi >= Vector.length genInfoNp then bestOpt
              else
                let val (ei, g, ord) = Vector.sub (genInfoNp, gi) in
                  if ord <> 0 orelse levelNp = 1 then findBestGen (gi + 1, bestOpt)
                  else
                    let
                      val gInv = matInvSl2 g
                      val gInvMat = distActionMat (ec, w, mLim, gInv)
                      (* Coefficient of m_{w+1} in (1 - g^-1) is 1 - gInvMat[w+1][w+1] *)
                      val cDiag = Padic.sub (f, Padic.fromInt (f, i1, wp), Array.sub (Array.sub (gInvMat, nMom), nMom))
                    in
                      if Padic.isZero cDiag then findBestGen (gi + 1, bestOpt)
                      else
                        let val v = Padic.valuation cDiag in
                          case bestOpt of
                            NONE => findBestGen (gi + 1, SOME (ei, g, gInv, cDiag, v))
                          | SOME (_, _, _, _, bv) =>
                              if v < bv then findBestGen (gi + 1, SOME (ei, g, gInv, cDiag, v))
                              else findBestGen (gi + 1, bestOpt)
                        end
                    end
                end
          in
            case findBestGen (0, NONE) of
              NONE => ()
            | SOME (ei, _, gInv, cDiag, _) =>
                let
                  val dMom = Vector.sub (!deltaRef, nMom)
                in
                  if not (extIsZero dMom) then
                    let
                      val cDiagExt = if #isExt ec then Qp2 (cDiag, Padic.zero (f, wp)) else Qp1 cDiag
                      val nuVal = extDiv (ec, extNeg (ec, dMom), cDiagExt)
                      val nuVec = Vector.tabulate (mLim, fn idx => if idx = nMom then nuVal else extZero ec)
                      val gInvNu = distAct (ec, w, gInv, nuVec)
                      val diff = distSub (ec, nuVec, gInvNu)
                    in
                      Array.update (edgeArr, ei, distAdd (ec, Array.sub (edgeArr, ei), nuVec));
                      (case #kind (Vector.sub (edgesNp, ei)) of
                        EdgePaired (ej, _) =>
                          Array.update (edgeArr, ej, distSub (ec, Array.sub (edgeArr, ej), gInvNu))
                      | _ => ());
                      deltaRef := distAdd (ec, !deltaRef, diff)
                    end
                  else ()
                end
          end
        else ()
      (* Moments w+2 .. mLim-1 adjustment via T = g_0 on e_0/e_1:
         Note e_0 = [1, oo], e_1 = [oo, 0], g_0 = T maps e_1 -> -e_0 (or g_1 = T^-1 maps e_0 -> -e_1).
         Adding nu (supported at moment r) to e_0 changes boundary by (1 - T) . nu (wait: check!).
         For T = [1, 1; 0, 1], T . z^n = (z + 1)^n, so ((1 - T) nu)(z^n) = - sum_{r < n} binom(n, r) nu_r.
         Wait: in e_0/e_1, e_0 = [1, oo] and e_1 = [oo, 0], and T(oo, 0) = (oo, 1) = -e_0, so e_0 + e_1 = (1 - T) e_1!
         Adding nu to e_1 and -T . nu to e_0 changes (e_0 + e_1) by (1 - T) nu, whose (r+1)-th moment is -(r+1)*nu_r! *)
      val () =
        if levelNp >= 2 andalso w + 2 < mLim then
          let
            val nuArr = Array.array (mLim, extZero ec)
            fun solveN nMom =
              if nMom >= mLim then ()
              else
                let
                  val rIdx = nMom - 1
                  (* delta[nMom] - sum_{j < rIdx} binom(nMom, j) nu_j = (nMom) * nu_{rIdx} *)
                  fun sumPrev (j, acc) =
                    if j >= rIdx then acc
                    else
                      let val b = extFromInt (ec, binomInf (nMom, j))
                      in sumPrev (j + 1, extAdd (ec, acc, extMul (ec, b, Array.sub (nuArr, j)))) end
                  val rhs = extSub (ec, Vector.sub (!deltaRef, nMom), sumPrev (0, extZero ec))
                  val nuR = extDiv (ec, rhs, extFromInt (ec, IntInf.fromInt nMom))
                in
                  Array.update (nuArr, rIdx, nuR);
                  solveN (nMom + 1)
                end
            val () = solveN (w + 2)
            val nuVec = Array.vector nuArr
            val tNu = distAct (ec, w, sl2T, nuVec)
          in
            Array.update (edgeArr, 1, distAdd (ec, Array.sub (edgeArr, 1), nuVec));
            Array.update (edgeArr, 0, distSub (ec, Array.sub (edgeArr, 0), tNu))
          end
        else ()

      (* 5. Precompute U_p action combs + hashed h matrices on Farey edges! *)
      val cosetDecomp = #cosetDecomp ctx
      fun sameSl2 (a : sl2, b : sl2) =
        #u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b
      val useIntFast = not (#isExt ec) andalso Padic.valuation (extProj0 invAlpha) >= 0
      val shift =
        if not useIntFast then 0
        else
          let
            val minV = ref 0
            val () = Array.app (fn d =>
              Vector.app (fn q =>
                case q of
                  Qp1 x =>
                    if not (Padic.isZero x) then
                      let val vx = Padic.valuation x in
                        if vx < !minV then minV := vx else ()
                      end
                    else ()
                | Qp2 _ => ()) d) edgeArr
          in
            Int.max (0, ~(!minV))
          end
      val wpWork = wp + shift
      val pPowWork = powInf (p, wpWork)
      val hashCap = 16384
      val hashMod = IntInf.fromInt hashCap
      fun hashSl2 (h : sl2) : int =
        let
          val s = IntInf.+ (IntInf.+ (#u00 h, IntInf.* (i3, #u01 h)),
                            IntInf.+ (IntInf.* (IntInf.fromInt 7, #u10 h), IntInf.* (IntInf.fromInt 11, #u11 h)))
        in
          IntInf.toInt (modPos (s, hashMod))
        end
      val hTableInt : (sl2 * IntInf.int array array) list array = Array.array (hashCap, [])
      fun getHMatInt (h : sl2) : IntInf.int array array option =
        if sameSl2 (h, sl2Id) then NONE
        else
          let
            val idx = hashSl2 h
            val bucket = Array.sub (hTableInt, idx)
          in
            case List.find (fn (hh, _) => sameSl2 (hh, h)) bucket of
              SOME (_, mat) => SOME mat
            | NONE =>
                let val mat = distActionMatInt (p, wpWork, w, mLim, h) in
                  Array.update (hTableInt, idx, (h, mat) :: bucket);
                  SOME mat
                end
          end
      val hTablePadic : (sl2 * Padic.t array array) list array = Array.array (hashCap, [])
      fun getHMatPadic (h : sl2) : Padic.t array array option =
        if sameSl2 (h, sl2Id) then NONE
        else
          let
            val idx = hashSl2 h
            val bucket = Array.sub (hTablePadic, idx)
          in
            case List.find (fn (hh, _) => sameSl2 (hh, h)) bucket of
              SOME (_, mat) => SOME mat
            | NONE =>
                let
                  val intMat = distActionMatInt (p, wp, w, mLim, h)
                  val mat = Array.tabulate (mLim, fn rowIdx =>
                    let val row = Array.sub (intMat, rowIdx) in
                      Array.tabulate (mLim, fn colIdx => Padic.fromInt (f, Array.sub (row, colIdx), wp))
                    end)
                in
                  Array.update (hTablePadic, idx, (h, mat) :: bucket);
                  SOME mat
                end
          end

      (* 6. Iterate Phi <- alpha^{-1} U_p(Phi) until convergence *)
      val slopeApprox =
        if #isExt ec then 1
        else Int.max (0, Padic.valuation (extProj0 alpha))
      val numIters = (#relPrec ctx + 2) * (if #isExt ec then 2 else slopeApprox + 1) + 2
      val () =
        if useIntFast then
          let
            val pShift = powInf (p, shift)
            fun padicToIntShifted (x : Padic.t) : IntInf.int =
              if Padic.isZero x then i0
              else
                let val effV = Padic.valuation x + shift in
                  if effV >= wpWork then i0
                  else
                    let
                      val qShifted = Rational.* (Padic.lift (f, x), Rational.fromIntInf pShift)
                      val num = Rational.num qShifted
                      val denMod = modPos (Rational.den qShifted, pPowWork)
                      val invDen = #u (FactorInt.gcdExt (denMod, pPowWork))
                    in
                      modPos (IntInf.* (num, modPos (invDen, pPowWork)), pPowWork)
                    end
                end
            fun padicZeroValToInt (x : Padic.t) : IntInf.int =
              if Padic.isZero x then i0
              else if Padic.valuation x >= wpWork then i0
              else
                let
                  val q = Padic.lift (f, x)
                  val num = Rational.num q
                  val denMod = modPos (Rational.den q, pPowWork)
                  val invDen = #u (FactorInt.gcdExt (denMod, pPowWork))
                in
                  modPos (IntInf.* (num, modPos (invDen, pPowWork)), pPowWork)
                end
            val invAlphaInt = padicZeroValToInt (extProj0 invAlpha)
            val edgeArrInt = Array.tabulate (numENp, fn ei =>
              let val d = Array.sub (edgeArr, ei) in
                Array.tabulate (mLim, fn idx =>
                  case Vector.sub (d, idx) of
                    Qp1 x => padicToIntShifted x
                  | Qp2 _ => i0)
              end)
            val pPowsInt = Array.array (mLim, i1)
            val () =
              let fun fill i = if i >= mLim then () else (Array.update (pPowsInt, i, modPos (IntInf.* (Array.sub (pPowsInt, i - 1), pInf), pPowWork)); fill (i + 1))
              in fill 1 end
            val jShiftTables = Vector.tabulate (pInt, fn j =>
              let
                val jInf = IntInf.fromInt j
                val jPows = Array.array (mLim, i1)
                fun fill i = if i >= mLim then () else (Array.update (jPows, i, modPos (IntInf.* (Array.sub (jPows, i - 1), jInf), pPowWork)); fill (i + 1))
                val () = fill 1
              in
                Array.tabulate (mLim, fn n =>
                  Array.tabulate (n + 1, fn r =>
                    modPos (IntInf.* (binomInf (n, r), IntInf.* (Array.sub (jPows, n - r), Array.sub (pPowsInt, r))), pPowWork)))
              end)
            (* Collapse (j, s, h, targetEi) per generator into sparse [(targetEi, combinedMat)]! *)
            val jTargetAcc : IntInf.int array array option array = Array.array (numENp, NONE)
            val gTargetAcc : IntInf.int array array option array = Array.array (numENp, NONE)
            val genOps : (int * (int * IntInf.int array array) list) vector =
              Vector.map (fn (ei, _, _) =>
                let
                  val edge = Vector.sub (edgesNp, ei)
                  val p1 = pairToCusp (#p1 edge, #q1 edge)
                  val p2 = pairToCusp (#p2 edge, #q2 edge)
                  val gTouched : int list ref = ref []
                  val () =
                    let
                      fun loopJ j =
                        if j >= pInt then ()
                        else
                          let
                            fun actPt NONE = NONE
                              | actPt (SOME r) =
                                  SOME (Rational./ (Rational.- (r, Rational.fromInt j), Rational.fromIntInf pInf))
                            val comb = evalPathAsEdgeComb (ctNp, cosetDecomp, actPt p1, actPt p2)
                            val jTouched : int list ref = ref []
                            val () = List.app (fn (s, h, targetEi) =>
                              let
                                val sInf = IntInf.fromInt s
                                val mAcc =
                                  case Array.sub (jTargetAcc, targetEi) of
                                    SOME m => m
                                  | NONE =>
                                      let val m = Array.tabulate (mLim, fn _ => Array.array (mLim, i0)) in
                                        Array.update (jTargetAcc, targetEi, SOME m);
                                        jTouched := targetEi :: !jTouched;
                                        m
                                      end
                              in
                                case getHMatInt h of
                                  NONE =>
                                    let
                                      fun addId r =
                                        if r >= mLim then ()
                                        else
                                          let val row = Array.sub (mAcc, r) in
                                            Array.update (row, r, IntInf.+ (Array.sub (row, r), sInf));
                                            addId (r + 1)
                                          end
                                    in
                                      addId 0
                                    end
                                | SOME hMat =>
                                    let
                                      fun addRow r =
                                        if r >= mLim then ()
                                        else
                                          let
                                            val dst = Array.sub (mAcc, r)
                                            val src = Array.sub (hMat, r)
                                            fun addCol c =
                                              if c >= mLim then ()
                                              else
                                                let val v = Array.sub (src, c) in
                                                  if v <> i0 then
                                                    Array.update (dst, c, IntInf.+ (Array.sub (dst, c), IntInf.* (sInf, v)))
                                                  else ();
                                                  addCol (c + 1)
                                                end
                                          in
                                            addCol 0;
                                            addRow (r + 1)
                                          end
                                    in
                                      addRow 0
                                    end
                              end) comb
                            val shiftTbl = Vector.sub (jShiftTables, j)
                            val () = List.app (fn targetEi =>
                              let
                                val rawM = valOf (Array.sub (jTargetAcc, targetEi))
                                val () = Array.update (jTargetAcc, targetEi, NONE)
                                (* Reduce rawM mod pPowWork first *)
                                val () =
                                  let
                                    fun redR r =
                                      if r >= mLim then ()
                                      else
                                        let
                                          val row = Array.sub (rawM, r)
                                          fun redC c =
                                            if c >= mLim then ()
                                            else (Array.update (row, c, modPos (Array.sub (row, c), pPowWork)); redC (c + 1))
                                        in
                                          redC 0; redR (r + 1)
                                        end
                                  in
                                    redR 0
                                  end
                                val dstM =
                                  case Array.sub (gTargetAcc, targetEi) of
                                    SOME m => m
                                  | NONE =>
                                      let val m = Array.tabulate (mLim, fn _ => Array.array (mLim, i0)) in
                                        Array.update (gTargetAcc, targetEi, SOME m);
                                        gTouched := targetEi :: !gTouched;
                                        m
                                      end
                                (* Accumulate shiftTbl * rawM into dstM *)
                                fun mulRow n =
                                  if n >= mLim then ()
                                  else
                                    let
                                      val sRow = Array.sub (shiftTbl, n)
                                      val dRow = Array.sub (dstM, n)
                                      fun mulK k =
                                        if k > n then ()
                                        else
                                          let val sk = Array.sub (sRow, k) in
                                            if sk = i0 then mulK (k + 1)
                                            else
                                              let
                                                val rRow = Array.sub (rawM, k)
                                                fun mulC c =
                                                  if c >= mLim then ()
                                                  else
                                                    let val rc = Array.sub (rRow, c) in
                                                      if rc <> i0 then
                                                        Array.update (dRow, c, IntInf.+ (Array.sub (dRow, c), IntInf.* (sk, rc)))
                                                      else ();
                                                      mulC (c + 1)
                                                    end
                                              in
                                                mulC 0;
                                                mulK (k + 1)
                                              end
                                          end
                                    in
                                      mulK 0;
                                      mulRow (n + 1)
                                    end
                              in
                                mulRow 0
                              end) (!jTouched)
                          in
                            loopJ (j + 1)
                          end
                    in
                      loopJ 0
                    end
                  val ops =
                    List.foldl (fn (targetEi, accOps) =>
                      let
                        val dstM = valOf (Array.sub (gTargetAcc, targetEi))
                        val () = Array.update (gTargetAcc, targetEi, NONE)
                        val anyNz = ref false
                        val () =
                          let
                            fun scR r =
                              if r >= mLim then ()
                              else
                                let
                                  val row = Array.sub (dstM, r)
                                  fun scC c =
                                    if c >= mLim then ()
                                    else
                                      let val v = modPos (IntInf.* (invAlphaInt, modPos (Array.sub (row, c), pPowWork)), pPowWork) in
                                        if v <> i0 then anyNz := true else ();
                                        Array.update (row, c, v);
                                        scC (c + 1)
                                      end
                                in
                                  scC 0; scR (r + 1)
                                end
                          in
                            scR 0
                          end
                      in
                        if !anyNz then (targetEi, dstM) :: accOps else accOps
                      end) [] (!gTouched)
                in
                  (ei, ops)
                end) genInfoNp
            val pairedWithMats =
              Vector.map (fn (ei, _, _) =>
                case #kind (Vector.sub (edgesNp, ei)) of
                  EdgePaired (ej, g) => SOME (ei, ej, getHMatInt (matInvSl2 g))
                | _ => NONE) genInfoNp
            fun iterUpInt (stepIdx : int) =
              if stepIdx >= numIters then ()
              else
                let
                  val newGenVals = Vector.map (fn (ei, ops) =>
                    let
                      val acc = Array.array (mLim, i0)
                      val () = List.app (fn (targetEi, mat) =>
                        let
                          val dRaw = Array.sub (edgeArrInt, targetEi)
                          fun upd n =
                            if n >= mLim then ()
                            else
                              let
                                val row = Array.sub (mat, n)
                                fun dot r dotAcc =
                                  if r >= mLim then dotAcc
                                  else
                                    let val mr = Array.sub (dRaw, r) in
                                      if mr = i0 then dot (r + 1) dotAcc
                                      else
                                        let val c = Array.sub (row, r) in
                                          if c = i0 then dot (r + 1) dotAcc
                                          else dot (r + 1) (IntInf.+ (dotAcc, IntInf.* (c, mr)))
                                        end
                                    end
                                val valN = dot 0 i0
                              in
                                if valN <> i0 then
                                  Array.update (acc, n, IntInf.+ (Array.sub (acc, n), valN))
                                else ();
                                upd (n + 1)
                              end
                        in
                          upd 0
                        end) ops
                      val red = Array.tabulate (mLim, fn n => modPos (Array.sub (acc, n), pPowWork))
                    in
                      (ei, red)
                    end) genOps
                  val () = Vector.appi (fn (gi, (ei, newD)) =>
                    (Array.update (edgeArrInt, ei, newD);
                     case Vector.sub (pairedWithMats, gi) of
                       SOME (_, ej, gInvMatOpt) =>
                         let
                           val partner =
                             case gInvMatOpt of
                               NONE => Array.tabulate (mLim, fn n => modPos (IntInf.~ (Array.sub (newD, n)), pPowWork))
                             | SOME gInvMat =>
                                 Array.tabulate (mLim, fn n =>
                                   let
                                     val row = Array.sub (gInvMat, n)
                                     fun dot r dAcc =
                                       if r >= mLim then modPos (IntInf.~ dAcc, pPowWork)
                                       else
                                         let val mr = Array.sub (newD, r) in
                                           if mr = i0 then dot (r + 1) dAcc
                                           else dot (r + 1) (IntInf.+ (dAcc, IntInf.* (Array.sub (row, r), mr)))
                                         end
                                   in
                                     dot 0 i0
                                   end)
                         in
                           Array.update (edgeArrInt, ej, partner)
                         end
                     | NONE => ())) newGenVals
                in
                  iterUpInt (stepIdx + 1)
                end
            val () = iterUpInt 0
            fun intShiftedToPadic (y : IntInf.int) : Padic.t =
              if y = i0 then Padic.zero (f, wp)
              else if shift = 0 then Padic.fromInt (f, y, wp)
              else Padic.fromRat (f, Rational.make (y, pShift), wp)
            val () = Array.appi (fn (ei, arr) =>
              Array.update (edgeArr, ei, Vector.tabulate (mLim, fn n => Qp1 (intShiftedToPadic (Array.sub (arr, n)))))) edgeArrInt
          in
            ()
          end
        else
          let
            val genEdgeAction : (int * (int * (int * Padic.t array array option * int) list) list) vector =
              Vector.map (fn (ei, _, _) =>
                let
                  val edge = Vector.sub (edgesNp, ei)
                  val p1 = pairToCusp (#p1 edge, #q1 edge)
                  val p2 = pairToCusp (#p2 edge, #q2 edge)
                  val jCombs = List.tabulate (pInt, fn j =>
                    let
                      fun actPt NONE = NONE
                        | actPt (SOME r) =
                            SOME (Rational./ (Rational.- (r, Rational.fromInt j), Rational.fromIntInf pInf))
                      val comb = evalPathAsEdgeComb (ctNp, cosetDecomp, actPt p1, actPt p2)
                      val combWithMats = List.map (fn (s, h, targetEi) =>
                        (s, getHMatPadic h, targetEi)) comb
                    in
                      (j, combWithMats)
                    end)
                in
                  (ei, jCombs)
                end) genInfoNp
            val pairedWithMats =
              Vector.map (fn (ei, _, _) =>
                case #kind (Vector.sub (edgesNp, ei)) of
                  EdgePaired (ej, g) => SOME (ei, ej, getHMatPadic (matInvSl2 g))
                | _ => NONE) genInfoNp
            fun iterUp (stepIdx : int) =
              if stepIdx >= numIters then ()
              else
                let
                  val newGenVals = Vector.map (fn (ei, jCombs) =>
                    let
                      val acc = Array.array (mLim, extZero ec)
                      val () = List.app (fn (j, combWithMats) =>
                        let
                          val sumJ = Array.array (mLim, extZero ec)
                          val () = List.app (fn (s, hMatOpt, targetEi) =>
                            let
                              val dRaw = Array.sub (edgeArr, targetEi)
                              val dH = case hMatOpt of NONE => dRaw | SOME mat => distApplyPadicMat (ec, mat, dRaw)
                              val absS = Int.abs s
                              val sExt = extFromInt (ec, IntInf.fromInt s)
                            in
                              if absS = 1 then
                                Vector.appi (fn (i, v) =>
                                  let val term = if s > 0 then v else extNeg (ec, v) in
                                    Array.update (sumJ, i, extAdd (ec, Array.sub (sumJ, i), term))
                                  end) dH
                              else
                                Vector.appi (fn (i, v) =>
                                  Array.update (sumJ, i, extAdd (ec, Array.sub (sumJ, i), extMul (ec, sExt, v)))) dH
                            end) combWithMats
                          val shifted = distActAlphaJ (ec, mLim, j, pInf, Array.vector sumJ)
                        in
                          Vector.appi (fn (i, v) =>
                            Array.update (acc, i, extAdd (ec, Array.sub (acc, i), v))) shifted
                        end) jCombs
                    in
                      (ei, distScale (ec, invAlpha, Array.vector acc))
                    end) genEdgeAction
                  val () = Vector.appi (fn (gi, (ei, newD)) =>
                    (Array.update (edgeArr, ei, newD);
                     case Vector.sub (pairedWithMats, gi) of
                       SOME (_, ej, gInvMatOpt) =>
                         let
                           val acted = case gInvMatOpt of NONE => newD | SOME mat => distApplyPadicMat (ec, mat, newD)
                         in
                           Array.update (edgeArr, ej, distScale (ec, extFromInt (ec, IntInf.fromInt (~1)), acted))
                         end
                     | NONE => ())) newGenVals
                in
                  iterUp (stepIdx + 1)
                end
          in
            iterUp 0
          end
    in
      {
        ctx = ctx,
        ec = ec,
        alpha = alpha,
        ap = ap,
        edgeVals = Array.vector edgeArr
      }
    end

  fun evalOmsRaw (phi : oms, aOpt : Rational.t option, bOpt : Rational.t option) : dist =
    let
      val ctx = #ctx phi
      val ec = #ec phi
      val w = #weight (#space ctx) - 2
      val mLim = #mMoments ctx
      val comb = evalPathAsEdgeComb (#ctNp ctx, #cosetDecomp ctx, aOpt, bOpt)
      val edgeVals = #edgeVals phi
      val acc = Array.array (mLim, extZero ec)
      val () = List.app (fn (s, h, ei) =>
        let
          val mu = distAct (ec, w, h, Vector.sub (edgeVals, ei))
          val muS =
            if s = 1 then mu
            else if s = ~1 then distScale (ec, extFromInt (ec, IntInf.fromInt (~1)), mu)
            else distScale (ec, extFromInt (ec, IntInf.fromInt s), mu)
        in
          Vector.appi (fn (i, v) => Array.update (acc, i, extAdd (ec, Array.sub (acc, i), v))) muS
        end) comb
    in
      Array.vector acc
    end

  fun omsEval (ctx : padic_ctx, phi : oms, path : Rational.t option * Rational.t option) : Padic.t vector =
    let
      val distVec = evalOmsRaw (phi, #1 path, #2 path)
      val f = #field ctx
      val rp = #relPrec ctx
    in
      Vector.map (fn v => Padic.changePrec (f, extProj0 v, rp)) distVec
    end

  fun padicMoments (ctx : padic_ctx, eigSym : sym, twistDiscOpt : IntInf.int option) : padic_moments =
    let
      val dTwist = case twistDiscOpt of NONE => i1 | SOME d => d
      val p = #p ctx
      val f = #field ctx
      val wp = #workPrec ctx
      val pInt = IntInf.toInt p
      val () =
        if dTwist = i0 orelse IntInf.mod (dTwist, p) = i0 then
          MathError.raiseError (MathError.Domain, "ModSym.padicMoments", "twist discriminant cannot be divisible by p")
        else if dTwist <> i1 andalso not (isFundamentalDisc dTwist) then
          MathError.raiseError (MathError.Domain, "ModSym.padicMoments", "twist discriminant must be fundamental")
        else ()
      val phi = toOms (ctx, eigSym)
      val ec = #ec phi
      val mLim = #mMoments ctx
      val w = #weight (#space ctx) - 2
      val invAlpha = extInv (ec, #alpha phi)
      val invAlpha2 = extMul (ec, invAlpha, invAlpha)
      val dAbs = IntInf.abs dTwist
      val dInt = IntInf.toInt dAbs
      (* Evaluate twisted restriction to (a + p^e Z_p):
         Phi^D([oo, 0]) | (a + p^e Z_p) = (1/alpha^e) * sum_{b mod |D|} (D/b) * (1, -b; 0, |D|)^* . Phi([oo, -a/p^e - b/|D|])
         Wait: verify sign of b/|D|:
         For D = 1, b = 0: (1/alpha) * alpha_a^* . Phi([oo, -a/p]),
         where alpha_a = [1, -a; 0, p] maps oo -> oo, 0 -> -a/p, and alpha_a^* . z^n = (a + p z)^n! *)
      fun evalBranch (eMod : IntInf.int, invPowAlpha : qp_ext, a : IntInf.int) : dist =
        if dTwist = i1 then
          let
            val pt = Rational.make (IntInf.~ a, eMod)
            val muRaw = evalOmsRaw (phi, NONE, SOME pt)
          in
            distScale (ec, invPowAlpha, muRaw)
          end
        else
          let
            val acc = Array.array (mLim, extZero ec)
            fun loopB b =
              if b >= dInt then ()
              else
                let val kr = kronecker (dTwist, IntInf.fromInt b) in
                  if kr = 0 then loopB (b + 1)
                  else
                    let
                      val bInf = IntInf.fromInt b
                      val bRat = Rational.make (bInf, dAbs)
                      val pt = Rational.- (bRat, Rational.make (a, eMod))
                      val muRaw = evalOmsRaw (phi, NONE, SOME pt)
                      (* Shift variable w -> w - b/|D| for T_{b/|D|}^{-1} *)
                      val shiftX = Padic.fromRat (f, Rational.~ bRat, wp)
                      val muShifted =
                        if mLim <= 1 then muRaw
                        else
                          let
                            val pOne = Padic.fromInt (f, i1, wp)
                            val xPows = Array.array (mLim, pOne)
                            fun fillX i =
                              if i >= mLim then ()
                              else (Array.update (xPows, i, Padic.mul (f, Array.sub (xPows, i - 1), shiftX)); fillX (i + 1))
                            val () = fillX 1
                          in
                            Vector.tabulate (mLim, fn n =>
                              let
                                fun sum r acc =
                                  if r > n then acc
                                  else
                                    let
                                      val binP = Padic.fromInt (f, binomInf (n, r), wp)
                                      val coef = Padic.mul (f, binP, Array.sub (xPows, n - r))
                                    in
                                      sum (r + 1) (extAdd (ec, acc, extScalePadic (ec, coef, Vector.sub (muRaw, r))))
                                    end
                              in
                                sum 0 (extZero ec)
                              end)
                          end
                    in
                      Vector.appi (fn (i, v) =>
                        let val term = if kr = 1 then v else extNeg (ec, v) in
                          Array.update (acc, i, extAdd (ec, Array.sub (acc, i), term))
                        end) muShifted;
                      loopB (b + 1)
                    end
                end
            val () = loopB 1
            val chiP = kronecker (dTwist, p)
            val factor = if chiP = 1 then invPowAlpha else extNeg (ec, invPowAlpha)
          in
            distScale (ec, factor, Array.vector acc)
          end

      val branches =
        if p = i2 then
          Vector.fromList [
            (i1, evalBranch (i4, invAlpha2, i1)),
            (i3, evalBranch (i4, invAlpha2, i3))
          ]
        else
          Vector.tabulate (pInt - 1, fn idx =>
            let val a = IntInf.fromInt (idx + 1) in
              (a, evalBranch (p, invAlpha, a))
            end)
    in
      {ctx = ctx, ec = ec, twistDisc = dTwist, branches = branches}
    end

  (* Compute L_p(f, omega^i, T) in Z_p[[T]] (using Q_p projection if supersingular) *)
  fun padicSeriesExt (pm : padic_moments, iComp : int) : qp_ext vector =
    let
      val ctx = #ctx pm
      val ec = #ec pm
      val f = #field ctx
      val p = #p ctx
      val wp = #workPrec ctx
      val mLim = #mMoments ctx
      val rp = #relPrec ctx
      val numTerms = rp + 1
      val gamma = if p = i2 then IntInf.fromInt 5 else IntInf.+ (p, i1)
      val logGamma = Padic.log (f, Padic.fromInt (f, gamma, wp))
      val invLogGamma = Padic.inv (f, logGamma)
      val pZero = Padic.zero (f, wp)
      val pOne = Padic.fromInt (f, i1, wp)
      (* Series multiplication mod w^mLim over Padic.t *)
      fun wMul (s1 : Padic.t array, s2 : Padic.t array) : Padic.t array =
        Array.tabulate (mLim, fn k =>
          let
            fun sum j acc =
              if j > k then acc
              else
                let val v1 = Array.sub (s1, j) and v2 = Array.sub (s2, k - j) in
                  if Padic.isZero v1 orelse Padic.isZero v2 then sum (j + 1) acc
                  else sum (j + 1) (Padic.add (f, acc, Padic.mul (f, v1, v2)))
                end
          in
            sum 0 pZero
          end)
      val iNorm =
        if p = i2 then ((iComp mod 2) + 2) mod 2
        else
          let val pm1 = IntInf.toInt (IntInf.- (p, i1))
          in ((iComp mod pm1) + pm1) mod pm1 end
      val outCoeffs = Array.array (numTerms, extZero ec)
      val () = Vector.app (fn (aInf, distA) =>
        let
          val aP = Padic.fromInt (f, aInf, wp)
          val omegaA =
            if p = i2 then
              if aInf = i1 then pOne else Padic.fromInt (f, IntInf.fromInt (~1), wp)
            else Padic.teichmuller (f, aP)
          (* Branch (a, distA) holds the (-a + p Z_p) branch, so Teichmuller weight is omega(-a). *)
          val omegaPow = Padic.pow (f, Padic.neg (f, omegaA), IntInf.fromInt iNorm)
          (* u(w) = (log_p(a) + sum_{n=1}^{mLim-1} (-1)^{n-1} (pStep/a)^n / n * w^n) / log_p(gamma) *)
          val pStep = if p = i2 then i4 else p
          val pOverA = Padic.divF (f, Padic.fromInt (f, pStep, wp), aP)
          val logA = Padic.log (f, aP)
          val uArr = Array.array (mLim, pZero)
          val () = Array.update (uArr, 0, Padic.mul (f, logA, invLogGamma))
          val () =
            let
              fun fillU (n, powVal) =
                if n >= mLim then ()
                else
                  let
                    val term = Padic.divF (f, powVal, Padic.fromInt (f, IntInf.fromInt n, wp))
                    val signed = if (n - 1) mod 2 = 1 then Padic.neg (f, term) else term
                  in
                    Array.update (uArr, n, Padic.mul (f, signed, invLogGamma));
                    fillU (n + 1, Padic.mul (f, powVal, pOverA))
                  end
            in
              fillU (1, pOverA)
            end
          (* Compute binom(u(w), m) = prod_{j=0}^{m-1} (u(w) - j) / m! *)
          val binomCur = Array.tabulate (mLim, fn k => if k = 0 then pOne else pZero)
          fun loopM (mIdx, curS) =
            if mIdx >= numTerms then ()
            else
              let
                (* Integrate curS(w) against distA *)
                fun integrate k acc =
                  if k >= mLim then acc
                  else
                    let val ck = Array.sub (curS, k) and mk = Vector.sub (distA, k) in
                      if Padic.isZero ck orelse extIsZero mk then integrate (k + 1) acc
                      else integrate (k + 1) (extAdd (ec, acc, extScalePadic (ec, ck, mk)))
                    end
                val contrib = extScalePadic (ec, omegaPow, integrate 0 (extZero ec))
                val () = Array.update (outCoeffs, mIdx, extAdd (ec, Array.sub (outCoeffs, mIdx), contrib))
              in
                if mIdx + 1 < numTerms then
                  let
                    val uMinusM = Array.tabulate (mLim, fn k =>
                      if k = 0 then Padic.sub (f, Array.sub (uArr, 0), Padic.fromInt (f, IntInf.fromInt mIdx, wp))
                      else Array.sub (uArr, k))
                    val invM1 = Padic.inv (f, Padic.fromInt (f, IntInf.fromInt (mIdx + 1), wp))
                    val nextS = wMul (curS, uMinusM)
                    val () =
                      let fun sc k = if k >= mLim then () else (Array.update (nextS, k, Padic.mul (f, Array.sub (nextS, k), invM1)); sc (k + 1))
                      in sc 0 end
                  in
                    loopM (mIdx + 1, nextS)
                  end
                else ()
              end
        in
          loopM (0, binomCur)
        end) (#branches pm)
    in
      Array.vector outCoeffs
    end

  fun padicSeries (pm : padic_moments, iComp : int) : Padic.t PowerSeries.ser =
    let
      val ctx = #ctx pm
      val f = #field ctx
      val rp = #relPrec ctx
      val vCtx = Padic.valuedFieldCtx (f, rp)
      val rCtx = #ring (#field vCtx)
      val coeffsExt = padicSeriesExt (pm, iComp)
      val coeffs = Vector.map (fn v => Padic.changePrec (f, extProj0 v, rp)) coeffsExt
    in
      PowerSeries.fromCoeffs rCtx {valuation = 0, coeffs = coeffs}
    end

  fun padicLExt (pm : padic_moments, charOpt : int option, derivOrder : int) : qp_ext =
    if derivOrder < 0 then
      MathError.raiseError (MathError.Domain, "ModSym.padicL", "derivOrder must be >= 0")
    else
      let
        val ctx = #ctx pm
        val ec = #ec pm
        val f = #field ctx
        val p = #p ctx
        val wp = #workPrec ctx
        val mLim = #mMoments ctx
        val sVal = case charOpt of NONE => 0 | SOME s => s
        val iComp =
          if p = i2 then ((sVal mod 2) + 2) mod 2
          else
            let val pm1 = IntInf.toInt (IntInf.- (p, i1))
            in ((sVal mod pm1) + pm1) mod pm1 end
        val pZero = Padic.zero (f, wp)
        val pOne = Padic.fromInt (f, i1, wp)
        fun wMul (s1 : Padic.t array, s2 : Padic.t array) : Padic.t array =
          Array.tabulate (mLim, fn k =>
            let
              fun sum j acc =
                if j > k then acc
                else
                  let val v1 = Array.sub (s1, j) and v2 = Array.sub (s2, k - j) in
                    if Padic.isZero v1 orelse Padic.isZero v2 then sum (j + 1) acc
                    else sum (j + 1) (Padic.add (f, acc, Padic.mul (f, v1, v2)))
                  end
            in
              sum 0 pZero
            end)
        fun wPow (s1 : Padic.t array, e : int) : Padic.t array =
          if e = 0 then Array.tabulate (mLim, fn k => if k = 0 then pOne else pZero)
          else if e = 1 then s1
          else
            let
              fun go (base, k, acc) =
                if k = 0 then acc
                else
                  let val acc' = if k mod 2 = 1 then wMul (acc, base) else acc
                  in go (wMul (base, base), k div 2, acc') end
            in
              go (s1, e, Array.tabulate (mLim, fn k => if k = 0 then pOne else pZero))
            end
        val sInf = IntInf.fromInt sVal
        val pStep = if p = i2 then i4 else p
        val total = Array.array (1, extZero ec)
        val () = Vector.app (fn (aInf, distA) =>
          let
            val aP = Padic.fromInt (f, aInf, wp)
            val omegaA =
              if p = i2 then
                if aInf = i1 then pOne else Padic.fromInt (f, IntInf.fromInt (~1), wp)
              else Padic.teichmuller (f, aP)
            (* Branch (a, distA) holds the (-a + p Z_p) branch, so Teichmuller weight is omega(-a). *)
            val omegaPow = Padic.pow (f, Padic.neg (f, omegaA), IntInf.fromInt iComp)
            val pOverA = Padic.divF (f, Padic.fromInt (f, pStep, wp), aP)
            val logA = Padic.log (f, aP)
            (* log_p(a + pStep*w) *)
            val logArr = Array.array (mLim, pZero)
            val () = Array.update (logArr, 0, logA)
            val () =
              let
                fun fill (n, powV) =
                  if n >= mLim then ()
                  else
                    let
                      val term = Padic.divF (f, powV, Padic.fromInt (f, IntInf.fromInt n, wp))
                      val signed = if (n - 1) mod 2 = 1 then Padic.neg (f, term) else term
                    in
                      Array.update (logArr, n, signed);
                      fill (n + 1, Padic.mul (f, powV, pOverA))
                    end
              in
                fill (1, pOverA)
              end
            (* <a + pStep*w>^s = <a>^s * (1 + pStep/a * w)^s *)
            val brA = Padic.divF (f, aP, omegaA)
            val brAPowS = Padic.pow (f, brA, sInf)
            val powSeries = Array.array (mLim, pZero)
            val () =
              let
                fun fillS (n, binomCur, pPow) =
                  if n >= mLim then ()
                  else
                    (Array.update (powSeries, n, Padic.mul (f, brAPowS, Padic.mul (f, binomCur, pPow)));
                     if n + 1 < mLim then
                       let
                         val nextBin = Padic.divF (f,
                           Padic.mul (f, binomCur, Padic.fromInt (f, IntInf.- (sInf, IntInf.fromInt n), wp)),
                           Padic.fromInt (f, IntInf.fromInt (n + 1), wp))
                       in
                         fillS (n + 1, nextBin, Padic.mul (f, pPow, pOverA))
                       end
                     else ())
              in
                fillS (0, pOne, pOne)
              end
            val integrand =
              if derivOrder = 0 then powSeries
              else wMul (wPow (logArr, derivOrder), powSeries)
            fun integrate k acc =
              if k >= mLim then acc
              else
                let val ck = Array.sub (integrand, k) and mk = Vector.sub (distA, k) in
                  if Padic.isZero ck orelse extIsZero mk then integrate (k + 1) acc
                  else integrate (k + 1) (extAdd (ec, acc, extScalePadic (ec, ck, mk)))
                end
            val contrib = extScalePadic (ec, omegaPow, integrate 0 (extZero ec))
          in
            Array.update (total, 0, extAdd (ec, Array.sub (total, 0), contrib))
          end) (#branches pm)
      in
        Array.sub (total, 0)
      end

  fun padicL (pm : padic_moments, charOpt : int option, derivOrder : int) : Padic.t =
    let
      val ctx = #ctx pm
      val f = #field ctx
      val rp = #relPrec ctx
      val v = extProj0 (padicLExt (pm, charOpt, derivOrder))
    in
      Padic.changePrec (f, v, rp)
    end

  (* ---- Elliptic Curve p-adic L-functions, Lambda/Mu, and p-adic BSD ---- *)

  fun ellPadicMomentsInternal (e : Ell.curve_q, p : IntInf.int, relPrec : int, twistDiscOpt : IntInf.int option)
        : padic_moments * Ell.curve_q * IntInf.int =
    let
      val dTwist = case twistDiscOpt of NONE => i1 | SOME d => d
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "ModSym.ellPadic", "p must be prime")
        else if relPrec < 1 then
          MathError.raiseError (MathError.Precision, "ModSym.ellPadic", "relPrec must be >= 1")
        else if dTwist = i0 orelse IntInf.mod (dTwist, p) = i0 then
          MathError.raiseError (MathError.Domain, "ModSym.ellPadic", "twist discriminant cannot be divisible by p")
        else if dTwist <> i1 andalso not (isFundamentalDisc dTwist) then
          MathError.raiseError (MathError.Domain, "ModSym.ellPadic", "twist discriminant must be fundamental")
        else ()
      val (eMin, _) = Ell.minimalModel e
      val signNeed = if IntInf.< (dTwist, i0) then ~1 else 1
      val (m, phi) = fromEll (eMin, signNeed)
      val ctx = padicInit (m, p, relPrec, NONE)
      val pm = padicMoments (ctx, phi, if dTwist = i1 then NONE else SOME dTwist)
    in
      (pm, eMin, dTwist)
    end

  fun ellPadicL (e : Ell.curve_q, p : IntInf.int, relPrec : int, derivOrder : int,
                 twistDiscOpt : IntInf.int option) : Padic.t =
    let
      val (pm, _, _) = ellPadicMomentsInternal (e, p, relPrec, twistDiscOpt)
    in
      padicL (pm, NONE, derivOrder)
    end

  fun ellPadicLambdaMu (e : Ell.curve_q, p : IntInf.int, twistDiscOpt : IntInf.int option) : int * int =
    let
      val rp = 8
      val (pm, _, _) = ellPadicMomentsInternal (e, p, rp, twistDiscOpt)
      val ctx = #ctx pm
      val f = #field ctx
      val coeffs = padicSeriesExt (pm, 0)
      val n = Vector.length coeffs
      fun coeffVal c =
        case c of
          Qp1 x => if Padic.isZero x then NONE else SOME (Padic.valuation x)
        | Qp2 (x0, x1) =>
            if Padic.isZero x0 andalso Padic.isZero x1 then NONE
            else if Padic.isZero x0 then SOME (Padic.valuation x1)
            else if Padic.isZero x1 then SOME (Padic.valuation x0)
            else SOME (Int.min (Padic.valuation x0, Padic.valuation x1))
      fun findMu (i, muOpt) =
        if i >= n then muOpt
        else
          case coeffVal (Vector.sub (coeffs, i)) of
            NONE => findMu (i + 1, muOpt)
          | SOME v =>
              let val mu' = case muOpt of NONE => v | SOME m0 => Int.min (v, m0)
              in findMu (i + 1, SOME mu') end
    in
      case findMu (0, NONE) of
        NONE => (0, 0)
      | SOME mu =>
          let
            fun findLam i =
              if i >= n then 0
              else
                case coeffVal (Vector.sub (coeffs, i)) of
                  SOME v => if v = mu then i else findLam (i + 1)
                | NONE => findLam (i + 1)
          in
            (findLam 0, mu)
          end
    end

  (* Compute Tate parameter q_E in p Z_p from j(E) via series reversion of 1/j(q) *)
  fun computeTateQ (f : Padic.field, jRat : Rational.t, workPrec : int) : Padic.t =
    let
      val qField = RingCtx.ratFieldCtx
      val qRing = #ring qField
      val maxN = workPrec + 4
      (* E_4(q) = 1 + 240 * sum_{n>=1} sigma_3(n) q^n, Delta(q) = q * prod_{n>=1} (1 - q^n)^24 *)
      fun sigma3 n =
        let
          val divs = FactorInt.divisors (IntInf.fromInt n)
        in
          Vector.foldl (fn (d, acc) => IntInf.+ (acc, powInf (d, 3))) i0 divs
        end
      val e4Coeffs = Vector.tabulate (maxN, fn n =>
        if n = 0 then r1
        else Rational.fromIntInf (IntInf.* (IntInf.fromInt 240, sigma3 n)))
      val e4Ser = PowerSeries.fromCoeffs qRing {valuation = 0, coeffs = e4Coeffs}
      val e4Cube = PowerSeries.mul qRing (e4Ser, PowerSeries.mul qRing (e4Ser, e4Ser))
      (* prod_{m=1}^{maxN} (1 - q^m)^24 *)
      val eta24 =
        let
          val arr = Array.array (maxN, r0)
          val () = Array.update (arr, 0, r1)
          fun mulFactor (m : int, e : int) =
            if m >= maxN then ()
            else
              let
                fun step 0 = ()
                  | step rem =
                      let
                        fun upd i =
                          if i < m then ()
                          else (Array.update (arr, i, Rational.- (Array.sub (arr, i), Array.sub (arr, i - m)));
                                upd (i - 1))
                      in
                        upd (maxN - 1);
                        step (rem - 1)
                      end
              in
                step e;
                mulFactor (m + 1, e)
              end
        in
          mulFactor (1, 24);
          PowerSeries.fromCoeffs qRing {valuation = 0, coeffs = Array.vector arr}
        end
      (* 1/j(q) = q * eta24(q) / E_4(q)^3 *)
      val invJCore = PowerSeries.divF qField (eta24, e4Cube)
      val invJCoeffs = Vector.tabulate (maxN, fn n => PowerSeries.coeff qRing (invJCore, n))
      val invJSer = PowerSeries.fromCoeffs qRing {valuation = 1, coeffs = invJCoeffs}
      val qFromInvJ = PowerSeries.reverse qField invJSer
      val x0 = Padic.inv (f, Padic.fromRat (f, jRat, workPrec))
      val vX = Padic.valuation x0
      val numTerms = Int.min (maxN - 1, (workPrec + vX - 1) div Int.max (1, vX) + 1)
      fun evalSeries (k, xPow, acc) =
        if k > numTerms then acc
        else
          let
            val ck = PowerSeries.coeff qRing (qFromInvJ, k)
            val ckP = Padic.fromRat (f, ck, workPrec)
            val term = Padic.mul (f, ckP, xPow)
          in
            evalSeries (k + 1, Padic.mul (f, xPow, x0), Padic.add (f, acc, term))
          end
    in
      evalSeries (1, x0, Padic.zero (f, workPrec))
    end

  fun ellPadicBsd (e : Ell.curve_q, p : IntInf.int, relPrec : int, twistDiscOpt : IntInf.int option)
        : {rank : int, leadingTerm : Padic.t} =
    let
      val (pm, eMin, dTwist) = ellPadicMomentsInternal (e, p, relPrec, twistDiscOpt)
      val eTw = if dTwist = i1 then eMin else Ell.twist (eMin, dTwist)
      val (eTwMin, _) = Ell.minimalModel eTw
      val omegaRatio = r1
      val ctx = #ctx pm
      val ec = #ec pm
      val f = #field ctx
      val wp = #workPrec ctx
      val grTw = Ell.globalRed eTwMin
      val nTw = #conductor grTw
      val wqTw = Ell.modelQ eTwMin
      val invTw = Ell.invariantsCtx RingCtx.ratFieldCtx wqTw
      val discTw = #disc invTw
      val cInf = if Rational.> (discTw, r0) then i2 else i1
      val tamTotal = IntInf.* (cInf, #tamagawaProd grTw)
      val torsCard = AbelianGroup.order (#group (Ell.torsQ eTwMin))
      val rAlg = Rational.make (tamTotal, IntInf.* (torsCard, torsCard))
      val rAlgExt = extFromRat (ec, Rational.* (rAlg, omegaRatio))
      (* Find analytic p-adic rank r >= 0 and L_p^(r)(E, D, 1) *)
      val (rankFound, lDeriv) =
        let
          fun findR r =
            if r > 12 then (r, extZero ec)
            else
              let
                val v = padicLExt (pm, NONE, r)
                val isZeroPrec =
                  case v of
                    Qp1 x => Padic.isZero x orelse Padic.valuation x >= relPrec
                  | Qp2 (x0, x1) =>
                      (Padic.isZero x0 orelse Padic.valuation x0 >= relPrec) andalso
                      (Padic.isZero x1 orelse Padic.valuation x1 >= relPrec)
              in
                if not isZeroPrec then (r, v)
                else findR (r + 1)
              end
        in
          findR 0
        end
      (* Compute r! *)
      fun factInf 0 = i1 | factInf n = IntInf.* (IntInf.fromInt n, factInf (n - 1))
      val lOverFact = extDiv (ec, lDeriv, extFromInt (ec, factInf rankFound))
      (* Compute Euler factor E_p *)
      val (eMin, _) = Ell.minimalModel e
      val condE = #conductor (Ell.globalRed eMin)
      val epFactor =
        if IntInf.mod (condE, p) <> i0 then
          (* Good reduction (ordinary or supersingular): (1 - chi_D(p) / alpha)^2 *)
          let
            val ap = Ell.ap (eMin, p)
            val apP = Padic.fromInt (f, ap, wp)
            val pP = Padic.fromInt (f, p, wp)
            val alpha =
              if #isExt ec then Qp2 (Padic.zero (f, wp), Padic.fromInt (f, i1, wp))
              else
                let
                  val discP = Padic.sub (f, Padic.mul (f, apP, apP), Padic.mul (f, Padic.fromInt (f, i4, wp), pP))
                  val apV = Padic.valuation apP
                in
                  if apV = 0 andalso p > i2 then
                    let
                      fun hensel (aCur, iter) =
                        if iter <= 0 then aCur
                        else
                          let
                            val fx = Padic.add (f, Padic.sub (f, Padic.mul (f, aCur, aCur), Padic.mul (f, apP, aCur)), pP)
                            val dfx = Padic.sub (f, Padic.mul (f, Padic.fromInt (f, i2, wp), aCur), apP)
                          in
                            hensel (Padic.sub (f, aCur, Padic.divF (f, fx, dfx)), iter - 1)
                          end
                    in
                      Qp1 (hensel (apP, wp + 4))
                    end
                  else
                    case Padic.sqrtOpt (f, discP) of
                      SOME sq =>
                        let
                          val twoP = Padic.fromInt (f, i2, wp)
                          val r1 = Padic.divF (f, Padic.add (f, apP, sq), twoP)
                          val r2 = Padic.divF (f, Padic.sub (f, apP, sq), twoP)
                        in
                          Qp1 (if Padic.valuation r1 <= Padic.valuation r2 then r1 else r2)
                        end
                    | NONE => Qp2 (Padic.zero (f, wp), Padic.fromInt (f, i1, wp))
                end
            val chiP = extFromInt (ec, IntInf.fromInt (kronecker (dTwist, p)))
            val oneMinus = extSub (ec, extFromInt (ec, i1), extDiv (ec, chiP, alpha))
          in
            extMul (ec, oneMinus, oneMinus)
          end
        else if IntInf.mod (nTw, IntInf.* (p, p)) <> i0 then
          (* Multiplicative reduction at p for E^D *)
          let
            val apTw = Ell.ap (eTwMin, p)
          in
            if apTw = i1 then
              (* Split multiplicative: L_p = log_p(q_E) / ord_p(q_E) *)
              let
                val jTw = #j invTw
                val qE = computeTateQ (f, jTw, wp)
                val ordQ = Padic.valuation qE
                val logQ = Padic.log (f, qE)
                val lInv = Padic.divF (f, logQ, Padic.fromInt (f, IntInf.fromInt ordQ, wp))
              in
                if #isExt ec then Qp2 (lInv, Padic.zero (f, wp)) else Qp1 lInv
              end
            else
              (* Non-split multiplicative: 1 - a_p = 2 *)
              extFromInt (ec, i2)
          end
        else
          (* Additive reduction *)
          extFromInt (ec, i1)
      val leadExt = extDiv (ec, lOverFact, extMul (ec, epFactor, rAlgExt))
      val leadPadic = Padic.changePrec (f, extProj0 leadExt, relPrec)
    in
      {rank = rankFound, leadingTerm = leadPadic}
    end
end
