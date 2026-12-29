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
    if a < 0 orelse b < 0 then
      IntInf.toInt (gcdInf (IntInf.fromInt a, IntInf.fromInt b))
    else
      let
        fun go (x, y) = if y = 0 then x else go (y, x mod y)
      in
        go (a, b)
      end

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

  val maxCosetsBudget : IntInf.int = IntInf.fromInt 200000
  val maxManinVarsBudget : IntInf.int = IntInf.fromInt 50000
  val maxTermsBudget : int = 1000000
  val maxTwistDiscBudget : IntInf.int = IntInf.fromInt 500000
  val maxMomentsBudget : int = 1024

  fun psiIndexInf (n : IntInf.int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt n
    in
      List.foldl (fn ((p, e), acc) =>
        let
          val pPe1 = powInf (p, e - 1)
        in
          IntInf.* (acc, IntInf.* (pPe1, IntInf.+ (p, i1)))
        end) i1 factors
    end

  fun sturmBoundGamma0 (n : int, k : int) : int =
    let
      val idx = psiIndexInf (IntInf.fromInt n)
      val bInf = IntInf.+ (IntInf.div (IntInf.* (IntInf.fromInt k, idx), IntInf.fromInt 12), i2)
    in
      IntInf.toInt bInf
      handle Overflow =>
        MathError.raiseError (MathError.Budget, "ModSym.sturmBound", "Sturm bound exceeds integer range")
    end

  fun vpFact (n : int, p : IntInf.int) : int =
    if n <= 1 then 0
    else
      let
        fun go (cur, acc) =
          if IntInf.< (cur, p) then acc
          else
            let val q = IntInf.quot (cur, p) in
              go (q, acc + IntInf.toInt q)
            end
      in
        go (IntInf.fromInt n, 0)
      end

  fun valInf (n : IntInf.int, p : IntInf.int) : int =
    case MathBits.valuation (n, p) of
      NONE => 0
    | SOME (v, _) => v

  fun valRat (r : Rational.t, p : IntInf.int) : int option =
    if Rational.isZero r then NONE
    else
      SOME (valInf (Rational.num r, p) - valInf (Rational.den r, p))

  fun capRelPrec (f : Padic.field, x : Padic.t, rp : int) : Padic.t =
    if Padic.isZero x then x
    else if Padic.relPrec x > rp then Padic.changePrec (f, x, rp)
    else x

  (* Convert an integer residue y mod p^absP into Padic.t with exact absPrec = absP
     (never fabricating zero high digits when v_p(y) > 0). *)
  fun padicFromModInt (f : Padic.field, y : IntInf.int, absP : int) : Padic.t =
    if y = i0 then Padic.zero (f, absP)
    else
      case MathBits.valuation (y, Padic.prime f) of
        NONE => Padic.zero (f, absP)
      | SOME (v, _) =>
          if v >= absP then Padic.zero (f, absP)
          else Padic.fromInt (f, y, absP - v)

  (* Lower bound on min_{n >= mLim} v_p(coeff_{w^n}(binom(u(w), m))). *)
  fun seriesTailBound (p : IntInf.int, mLim : int, m : int) : int =
    if m <= 0 then 1000000
    else
      let
        val d = mLim - m
      in
        if d <= 0 then ~(vpFact (m, p))
        else if p = i2 then d - vpFact (m, p)
        else
          let
            val pInt = IntInf.toInt p
            val pm1 = pInt - 1
          in
            (d - ((d + pm1 - 1) div pm1)) - vpFact (m, p)
          end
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

  (* S = [0, -1; 1, 0]: S . P(X, Y) = P(-Y, X) -> c_{w-j} (-1)^{w-j} x^j *)
  fun vActS (w : int, v : vpoly) : vpoly =
    Vector.tabulate (w + 1, fn j =>
      let val c = Vector.sub (v, w - j) in
        if (w - j) mod 2 = 1 then Rational.~ c else c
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
        case Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose b, RatMat.transpose w)) of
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
    else RatMat.colSpace a

  (* ---- P^1(Z/NZ) Coset Table ---- *)

  type coset_table = {
    level : int,
    numCosets : int,
    reps : sl2 vector,
    (* Fast O(1) lookup: given (c, d) with gcd(c, d, N) = 1, returns coset index in [0, numCosets) *)
    divs : int vector,
    divIndex : int vector, (* N+1 -> index into divs, ~1 if not divisor *)
    offsets : int vector,  (* starting index in reps for each divisor d | N *)
    mults : int vector,    (* m = N / d for each divisor *)
    cMap : int vector vector,
    permS : int vector,
    permU : int vector,
    permU2 : int vector,
    permStar : int vector
  }

  fun buildCosetTable (n : int) : coset_table =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "ModSym.cosets", "level must be >= 1")
    else if n = 1 then
      {
        level = 1,
        numCosets = 1,
        reps = Vector.fromList [sl2Id],
        divs = Vector.fromList [1],
        divIndex = Vector.fromList [~1, 0],
        offsets = Vector.fromList [0],
        mults = Vector.fromList [1],
        cMap = Vector.fromList [Vector.fromList [0]],
        permS = Vector.fromList [0],
        permU = Vector.fromList [0],
        permU2 = Vector.fromList [0],
        permStar = Vector.fromList [0]
      }
    else
      let
        val nInf = IntInf.fromInt n
        val () =
          if IntInf.> (nInf, maxCosetsBudget) orelse IntInf.> (psiIndexInf nInf, maxCosetsBudget) then
            MathError.raiseError (MathError.Budget, "ModSym.cosets",
              "level exceeds Gamma_0(N) coset table budget")
          else ()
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
           for each di, vector of size m mapping c -> coset idx (~1 if invalid) *)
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
          cMap = cMap,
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
          in
            Vector.sub (Vector.sub (#cMap ct, di), c')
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
        val () =
          if IntInf.> (nInf, maxCosetsBudget) orelse IntInf.> (psiIndexInf nInf, maxCosetsBudget) then
            MathError.raiseError (MathError.Budget, "ModSym.farey",
              "level exceeds Farey polygon budget")
          else ()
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
        val treeArrRef : iv_tree ref option array ref = ref (Array.array (64, NONE))
        fun ensureTreeCap (id : int) : unit =
          let
            val arr = !treeArrRef
            val cap = Array.length arr
          in
            if id < cap then ()
            else
              let
                fun nextCap c = if id < c then c else nextCap (c * 2)
                val newCap = nextCap (cap * 2)
                val newArr = Array.array (newCap, NONE)
                val () = Array.copy {src = arr, dst = newArr, di = 0}
              in
                treeArrRef := newArr
              end
          end
        fun newIv (p1, q1, p2, q2) : iv =
          let
            val id = !nextId
            val () = nextId := id + 1
            val v = {id = id, p1 = p1, q1 = q1, p2 = p2, q2 = q2, status = ref Open}
          in
            ensureTreeCap id;
            Array.update (!treeArrRef, id, SOME (ref (Leaf id)));
            ivList := v :: !ivList;
            v
          end
        fun getTreeRef (id : int) : iv_tree ref =
          let val arr = !treeArrRef in
            if id >= 0 andalso id < Array.length arr then
              case Array.sub (arr, id) of
                SOME r => r
              | NONE => MathError.raiseError (MathError.Domain, "ModSym.farey", "internal tree ref missing")
            else MathError.raiseError (MathError.Domain, "ModSym.farey", "internal tree ref out of range")
          end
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

        (* ivList contains ONLY the final closed leaf intervals; merge-sort by p1/q1 *)
        fun cmpIv (a : iv, b : iv) : order =
          IntInf.compare (IntInf.* (#p1 a, #q1 b), IntInf.* (#p1 b, #q1 a))
        fun mergeIvs ([], ys) = ys
          | mergeIvs (xs, []) = xs
          | mergeIvs (x :: xs, y :: ys) =
              if cmpIv (x, y) <> GREATER then x :: mergeIvs (xs, y :: ys)
              else y :: mergeIvs (x :: xs, ys)
        fun sortIvs [] = []
          | sortIvs [x] = [x]
          | sortIvs xs =
              let
                fun split ([], a, b) = (a, b)
                  | split (y :: rest, a, b) = split (rest, b, y :: a)
                val (a, b) = split (xs, [], [])
              in
                mergeIvs (sortIvs a, sortIvs b)
              end
        val sortedLeaves = sortIvs (!ivList)
        val numZeroOne = List.length sortedLeaves
        val totalEdges = 2 + numZeroOne
        (* O(1) edge index lookup from iv.id -> edge index in [2, totalEdges) *)
        val idToEdgeArr = Array.array (!nextId, 0)
        val () =
          let
            fun fill (_, []) = ()
              | fill (idx, v :: vs) = (Array.update (idToEdgeArr, #id v, idx); fill (idx + 1, vs))
          in
            fill (2, sortedLeaves)
          end
        fun findEdgeById (id : int) : int = Array.sub (idToEdgeArr, id)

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
      val maxWordLen : int = 50000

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

      (* For every paired or even edge i, g_i^{-1} maps ext(e_i) directly into int(P). *)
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
          else (matInvSl2 g, sg)
        end)

      (* Note for N=1: g0 = [0,1;-1,0] (S), g1 = [0,-1;1,-1].
         g0 * g1 = [1, -1; 0, 1] = T^-1, so T = g1^-1 * g0^-1. *)
      fun reduceN1 (cur : sl2, acc : int list, wLen : int, fuel : int) : int list =
        if isPslId cur then List.rev acc
        else if fuel <= 0 orelse wLen >= maxWordLen then
          MathError.raiseError (MathError.Budget, "ModSym.pathLog",
            "pathLog word length exceeded budget")
        else
          let
            val z = qcAct (cur, tau0)
            val (x, y) = z
          in
            if Rational.< (Rational.+ (Rational.* (x, x), Rational.* (y, y)), r1) then
              reduceN1 (matMul (sl2S, cur), 1 :: acc, wLen + 1, fuel - 1)
            else if Rational.> (x, rHalf) orelse Rational.< (x, rNegHalf) then
              let
                val kInf = Rational.round x
                val kAbsInf = IntInf.abs kInf
                val () =
                  if IntInf.> (IntInf.* (i2, kAbsInf), IntInf.fromInt (maxWordLen - wLen)) then
                    MathError.raiseError (MathError.Budget, "ModSym.pathLog",
                      "pathLog shift count exceeds word-length budget")
                  else ()
                val k = IntInf.toInt kInf
                val kAbs = Int.abs k
                val stepG = if k > 0 then sl2TInv else sl2T
                val wordStep = if k > 0 then [~1, ~2] else [2, 1]
                fun applyK (0, c, w) = reduceN1 (c, w, wLen + 2 * kAbs, fuel - 1)
                  | applyK (m, c, w) = applyK (m - 1, matMul (stepG, c), wordStep @ w)
              in
                applyK (kAbs, cur, acc)
              end
            else
              MathError.raiseError (MathError.Domain, "ModSym.pathLog",
                "failed to reduce matrix in PSL_2(Z)")
          end

      (* Binary search for edge i in [2, numE) containing x in [p1/q1, p2/q2] with z in exterior *)
      fun findExteriorEdge (z as (x, _) : qcomplex) : int option =
        if numE <= 2 then NONE
        else
          let
            fun bsearch (lo, hi) =
              if lo > hi then NONE
              else
                let
                  val mid = lo + (hi - lo) div 2
                  val e = Vector.sub (edges, mid)
                  val l = Rational.make (#p1 e, #q1 e)
                  val r = Rational.make (#p2 e, #q2 e)
                in
                  if Rational.< (x, l) then bsearch (lo, mid - 1)
                  else if Rational.> (x, r) then bsearch (mid + 1, hi)
                  else if inExterior (mid, z) then SOME mid
                  else if mid + 1 < numE andalso x = r andalso inExterior (mid + 1, z) then SOME (mid + 1)
                  else if mid - 1 >= 2 andalso x = l andalso inExterior (mid - 1, z) then SOME (mid - 1)
                  else NONE
                end
          in
            bsearch (2, numE - 1)
          end

      fun reduceGeneral (cur : sl2, acc : int list, wLen : int, fuel : int) : int list =
        if isPslId cur then List.rev acc
        else if fuel <= 0 orelse wLen >= maxWordLen then
          MathError.raiseError (MathError.Budget, "ModSym.pathLog",
            "pathLog reduction exceeded step budget")
        else
          let
            val z as (x, _) = qcAct (cur, tau0)
          in
            if Rational.> (x, r1) then
              let
                val kInf = Rational.floor x
                val () =
                  if IntInf.> (kInf, IntInf.fromInt (maxWordLen - wLen)) then
                    MathError.raiseError (MathError.Budget, "ModSym.pathLog",
                      "pathLog translation count exceeds word-length budget")
                  else ()
                val k = IntInf.toInt kInf
                fun rep (0, c, w) = reduceGeneral (c, w, wLen + k, fuel - 1)
                  | rep (m, c, w) = rep (m - 1, matMul (sl2TInv, c), 1 :: w)
              in
                rep (k, cur, acc)
              end
            else if Rational.< (x, r0) then
              let
                val kInf = Rational.ceil (Rational.~ x)
                val () =
                  if IntInf.> (kInf, IntInf.fromInt (maxWordLen - wLen)) then
                    MathError.raiseError (MathError.Budget, "ModSym.pathLog",
                      "pathLog translation count exceeds word-length budget")
                  else ()
                val k = IntInf.toInt kInf
                fun rep (0, c, w) = reduceGeneral (c, w, wLen + k, fuel - 1)
                  | rep (m, c, w) = rep (m - 1, matMul (sl2T, c), ~1 :: w)
              in
                rep (k, cur, acc)
              end
            else
              case findExteriorEdge z of
                NONE =>
                  MathError.raiseError (MathError.Domain, "ModSym.pathLog",
                    "failed to reduce matrix inside Farey polygon")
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
                            reduceGeneral (matMul (g, cur), ~sg :: acc, wLen + 1, fuel - 1)
                          else
                            reduceGeneral (matMul (gInv, cur), sg :: acc, wLen + 1, fuel - 1)
                        end
                    | _ =>
                        let
                          val (h, sg) = Vector.sub (pullBackMat, ei)
                        in
                          reduceGeneral (matMul (h, cur), sg :: acc, wLen + 1, fuel - 1)
                        end
                  end
          end
    in
      if n = 1 then reduceN1 (gamma, [], 0, 10000)
      else reduceGeneral (gamma, [], 0, 10000)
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
    fareyCache : farey_data option ref,
    m0CuspEisCache : (RatMat.t * RatMat.t * (int * int) vector * RatMat.t) option ref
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
          (* Greedy pivot row search via incremental Gaussian elimination on transposed rows *)
          val selected : int list ref = ref []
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
      (* Eliminate S-pairs up front (w is even, so S^2 = I on V_w):
         - For u < uS: Q_{uS} = -S Q_u (keep only u)
         - For u = uS and w = 0: 2 Q_u = 0 => Q_u = 0 (eliminate u)
         - For u = uS and w > 0: keep u and add (I + S) Q_u = 0. *)
      val repIdx = Array.array (r, ~1)
      val repCount = ref 0
      val () =
        let
          fun assign u =
            if u >= r then ()
            else
              let val us = Vector.sub (#permS ct, u) in
                if u < us orelse (u = us andalso w > 0) then
                  (Array.update (repIdx, u, !repCount);
                   repCount := !repCount + 1)
                else ();
                assign (u + 1)
              end
        in
          assign 0
        end
      val numReps = !repCount
      val redVars = numReps * dv
    in
      if redVars = 0 then
        RatMat.fromRows (Vector.tabulate (totalVars, fn _ => Vector.fromList []))
      else if w = 0 then
        (* Fast weight-2 path: S, U, U^2 all act as +1 on V_0 = Q *)
        let
          val eqList : Rational.t array list ref = ref []
          val seenU = Array.array (r, false)
          fun addTerm (row : Rational.t array, v : int) =
            let val vs = Vector.sub (#permS ct, v) in
              if v = vs then ()
              else if v < vs then
                let val k = Array.sub (repIdx, v) in
                  Array.update (row, k, Rational.+ (Array.sub (row, k), r1))
                end
              else
                let val k = Array.sub (repIdx, vs) in
                  Array.update (row, k, Rational.- (Array.sub (row, k), r1))
                end
            end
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
                val row = Array.array (redVars, r0)
                val () = (addTerm (row, u); addTerm (row, u1); addTerm (row, u2))
                fun isZeroRow i =
                  if i >= redVars then true
                  else Rational.isZero (Array.sub (row, i)) andalso isZeroRow (i + 1)
              in
                if not (isZeroRow 0) then eqList := row :: !eqList else ();
                loopU (u + 1)
              end
          val () = loopU 0
          val eqArr = Array.fromList (List.rev (!eqList))
          val kerCols = nullspaceRowsInPlace (Array.length eqArr, redVars, eqArr)
          val nKer = Vector.length kerCols
        in
          if nKer = 0 then
            RatMat.fromRows (Vector.tabulate (totalVars, fn _ => Vector.fromList []))
          else
            RatMat.fromRows (Vector.tabulate (r, fn u =>
              let val us = Vector.sub (#permS ct, u) in
                if u = us then Vector.tabulate (nKer, fn _ => r0)
                else if u < us then
                  let val k = Array.sub (repIdx, u) in
                    Vector.tabulate (nKer, fn c => Vector.sub (Vector.sub (kerCols, c), k))
                  end
                else
                  let val k = Array.sub (repIdx, us) in
                    Vector.tabulate (nKer, fn c => Rational.~ (Vector.sub (Vector.sub (kerCols, c), k)))
                  end
              end))
        end
      else
        let
          val sMat = vActionMat (w, #u00 sl2S, #u01 sl2S, #u10 sl2S, #u11 sl2S)
          val negSMat = Array.tabulate (dv, fn i =>
            Array.tabulate (dv, fn j => Rational.~ (Array.sub (Array.sub (sMat, i), j))))
          val idMat = Array.tabulate (dv, fn i =>
            Array.tabulate (dv, fn j => if i = j then r1 else r0))
          val uMat = vActionMat (w, #u00 sl2U, #u01 sl2U, #u10 sl2U, #u11 sl2U)
          val u2Mat = vActionMat (w, #u00 sl2U2, #u01 sl2U2, #u10 sl2U2, #u11 sl2U2)
          fun mulMatArr (a : Rational.t array array, b : Rational.t array array) =
            Array.tabulate (dv, fn i =>
              Array.tabulate (dv, fn j =>
                let
                  fun sum k acc =
                    if k >= dv then acc
                    else sum (k + 1) (Rational.+ (acc, Rational.* (Array.sub (Array.sub (a, i), k),
                                                                   Array.sub (Array.sub (b, k), j))))
                in
                  sum 0 r0
                end))
          val uNegSMat = mulMatArr (uMat, negSMat)
          val u2NegSMat = mulMatArr (u2Mat, negSMat)
          val eqList : Rational.t array list ref = ref []
          val () =
            let
              (* Fixed-point S equations: (I + S) Q_u = 0 for u = uS *)
              fun loopFix u =
                if u >= r then ()
                else
                  let val us = Vector.sub (#permS ct, u) in
                    if u = us then
                      let
                        val k = Array.sub (repIdx, u)
                        fun addRow j =
                          if j >= dv then ()
                          else
                            let
                              val row = Array.array (redVars, r0)
                              val () = Array.update (row, k * dv + j, r1)
                              val sRow = Array.sub (sMat, j)
                              fun fill l =
                                if l >= dv then ()
                                else
                                  let val sv = Array.sub (sRow, l) in
                                    if not (Rational.isZero sv) then
                                      let val idx = k * dv + l in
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
                    loopFix (u + 1)
                  end
              fun addMatBlock (row : Rational.t array, j : int, v : int,
                               mDirect : Rational.t array array, mNegS : Rational.t array array) =
                let
                  val vs = Vector.sub (#permS ct, v)
                  val (k, matUse) =
                    if v <= vs then (Array.sub (repIdx, v), mDirect)
                    else (Array.sub (repIdx, vs), mNegS)
                  val mRow = Array.sub (matUse, j)
                  fun fill l =
                    if l >= dv then ()
                    else
                      let val mv = Array.sub (mRow, l) in
                        if not (Rational.isZero mv) then
                          let val idx = k * dv + l in
                            Array.update (row, idx, Rational.+ (Array.sub (row, idx), mv))
                          end
                        else ();
                        fill (l + 1)
                      end
                in
                  fill 0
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
                          val row = Array.array (redVars, r0)
                          val () = addMatBlock (row, j, u, idMat, negSMat)
                          val () = addMatBlock (row, j, u1, uMat, uNegSMat)
                          val () = addMatBlock (row, j, u2, u2Mat, u2NegSMat)
                        in
                          eqList := row :: !eqList;
                          addRow (j + 1)
                        end
                  in
                    addRow 0;
                    loopU (u + 1)
                  end
            in
              loopFix 0;
              loopU 0
            end
          val eqArr = Array.fromList (List.rev (!eqList))
          val kerCols = nullspaceRowsInPlace (Array.length eqArr, redVars, eqArr)
          val nKer = Vector.length kerCols
        in
          if nKer = 0 then
            RatMat.fromRows (Vector.tabulate (totalVars, fn _ => Vector.fromList []))
          else
            RatMat.fromRows (Vector.tabulate (totalVars, fn idx =>
              let
                val u = idx div dv
                val j = idx mod dv
                val us = Vector.sub (#permS ct, u)
              in
                if u <= us then
                  let val k = Array.sub (repIdx, u) in
                    Vector.tabulate (nKer, fn c => Vector.sub (Vector.sub (kerCols, c), k * dv + j))
                  end
                else
                  let
                    val k = Array.sub (repIdx, us)
                    val nsRow = Array.sub (negSMat, j)
                  in
                    Vector.tabulate (nKer, fn c =>
                      let
                        val kc = Vector.sub (kerCols, c)
                        fun dot l acc =
                          if l >= dv then acc
                          else
                            let val v = Array.sub (nsRow, l) in
                              if Rational.isZero v then dot (l + 1) acc
                              else dot (l + 1) (Rational.+ (acc, Rational.* (v, Vector.sub (kc, k * dv + l))))
                            end
                      in
                        dot 0 r0
                      end)
                  end
              end))
        end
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
          val (pivCoords, pivInv) = findPivotsAndInv (basisM0, w)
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
        val () =
          let
            val nInf = IntInf.fromInt level
            val wInf = IntInf.fromInt (weight - 1)
          in
            if IntInf.> (IntInf.* (nInf, wInf), maxManinVarsBudget) orelse
               IntInf.> (IntInf.* (psiIndexInf nInf, wInf), maxManinVarsBudget) then
              MathError.raiseError (MathError.Budget, "ModSym.init",
                "level and weight exceed modular symbol space dimension budget")
            else ()
          end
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
              RatMat.rightKer (RatMat.subMat (stMat, sId))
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
          fareyCache = ref NONE,
          m0CuspEisCache = ref NONE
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
    let
      val w = #weight m - 2
    in
      if #weight m mod 2 = 1 then
        {level = #level m, weight = #weight m,
         manin = Vector.tabulate (#numCosets (#ct m), fn _ => vZero w)}
      else
        {level = #level m, weight = #weight m, manin = fromCuspManin (#ct m, w, cusp)}
    end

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
          (* Precompute Q_u for each basis column c in 0..d-1 *)
          val basisQs = Vector.tabulate (d, fn c =>
            unpackManin (r, w, Vector.tabulate (r * dv, fn idx => RatMat.sub (bFull, idx, c))))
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
          (* For a given coset u and alpha, precompute the steps for am0 and amInf ONCE,
             then accumulate over all d basis vectors! *)
          val uRes = List.map (fn u =>
            let
              val mU = Vector.sub (#reps ct, u)
              val mUInv = matInvSl2 mU
              val mUInvMat = if w = 0 then NONE else SOME (vActionMat (w, #u00 mUInv, #u01 mUInv, #u10 mUInv, #u11 mUInv))
              val accByCol = Array.tabulate (d, fn _ => Array.array (dv, r0))
              val () =
                if w = 0 then
                  List.app (fn alpha =>
                    let
                      val am0 = actCusp (alpha, actCusp (mU, (i0, i1)))
                      val amInf = actCusp (alpha, actCusp (mU, (i1, i0)))
                      val steps0 = unimodularStepsToInf am0
                      val stepsInf = unimodularStepsToInf amInf
                      fun applyStep (signNeg : bool, g : sl2) =
                        let val ug = lookupCoset (ct, g) in
                          let
                            fun addCol c =
                              if c >= d then ()
                              else
                                let val q0 = Vector.sub (Vector.sub (Vector.sub (basisQs, c), ug), 0) in
                                  if not (Rational.isZero q0) then
                                    let val dst = Array.sub (accByCol, c) in
                                      Array.update (dst, 0,
                                        if signNeg then Rational.- (Array.sub (dst, 0), q0)
                                        else Rational.+ (Array.sub (dst, 0), q0))
                                    end
                                  else ();
                                  addCol (c + 1)
                                end
                          in
                            addCol 0
                          end
                        end
                    in
                      List.app (fn g => applyStep (true, g)) steps0;
                      List.app (fn g => applyStep (false, g)) stepsInf
                    end) alphas
                else
                  List.app (fn alpha =>
                    let
                      val am0 = actCusp (alpha, actCusp (mU, (i0, i1)))
                      val amInf = actCusp (alpha, actCusp (mU, (i1, i0)))
                      val steps0 = unimodularStepsToInf am0
                      val stepsInf = unimodularStepsToInf amInf
                      val alphaAdjMat = vActionMat (w, #u11 alpha, IntInf.~ (#u01 alpha), IntInf.~ (#u10 alpha), #u00 alpha)
                      val mAlphaMat =
                        case mUInvMat of
                          NONE => alphaAdjMat
                        | SOME mMat => matMulArr (mMat, alphaAdjMat)
                      val comb : (int * Rational.t array array) list =
                        let
                          fun addSteps (steps, negSign, acc) =
                            List.foldl (fn (g, a) =>
                              let
                                val ug = lookupCoset (ct, g)
                                val gMat = vActionMat (w, #u00 g, #u01 g, #u10 g, #u11 g)
                                val tot = matMulArr (mAlphaMat, gMat)
                                val () =
                                  if negSign then
                                    Array.app (fn row =>
                                      let fun neg j = if j >= dv then () else (Array.update (row, j, Rational.~ (Array.sub (row, j))); neg (j + 1))
                                      in neg 0 end) tot
                                  else ()
                              in
                                (ug, tot) :: a
                              end) acc steps
                        in
                          addSteps (stepsInf, false, addSteps (steps0, true, []))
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
                val uniqueCosets : int list ref = ref []
                val () = Vector.app (fn (u, _) =>
                  if List.exists (fn x => x = u) (!uniqueCosets) then ()
                  else uniqueCosets := u :: !uniqueCosets) pivCoords
                val basisQs = Vector.tabulate (d, fn c =>
                  unpackManin (r, w, Vector.tabulate (r * dv, fn idx => RatMat.sub (bFull, idx, c))))
                val uRes = List.map (fn u =>
                  let
                    val mU = Vector.sub (#reps ct, u)
                    val am0 = actCusp (wq, actCusp (mU, (i0, i1)))
                    val amInf = actCusp (wq, actCusp (mU, (i1, i0)))
                    val steps0 = unimodularStepsToInf am0
                    val stepsInf = unimodularStepsToInf amInf
                    val uSteps0 = List.map (fn g => (lookupCoset (ct, g), g)) steps0
                    val uStepsInf = List.map (fn g => (lookupCoset (ct, g), g)) stepsInf
                    val mUInv = matInvSl2 mU
                    val colsAtU = Vector.tabulate (d, fn c =>
                      let
                        val qVec = Vector.sub (basisQs, c)
                        val v0 = List.foldl (fn ((ug, g), acc) =>
                          let val qu = Vector.sub (qVec, ug) in
                            if vIsZero qu then acc else vSub (acc, vAct (w, g, qu))
                          end) (vZero w) uSteps0
                        val vInf = List.foldl (fn ((ug, g), acc) =>
                          let val qu = Vector.sub (qVec, ug) in
                            if vIsZero qu then acc else vSub (acc, vAct (w, g, qu))
                          end) (vZero w) uStepsInf
                        val valPath = vSub (v0, vInf)
                        val acted = vAct (w, mUInv, vActAdj (w, wq, valPath))
                      in
                        vScale (scaleInv, acted)
                      end)
                  in
                    (u, colsAtU)
                  end) (!uniqueCosets)
                val pivValsMat = RatMat.fromRows (Vector.tabulate (d, fn rowI =>
                  let
                    val (u, j) = Vector.sub (pivCoords, rowI)
                    val colsAtU = #2 (valOf (List.find (fn (uu, _) => uu = u) uRes))
                  in
                    Vector.tabulate (d, fn c => Vector.sub (Vector.sub (colsAtU, c), j))
                  end))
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
                if p1 <= 19 then
                  let
                    val tp = heckePrimeOnSpace (m, p1)
                    val eigE = Rational.fromIntInf (IntInf.+ (powInf (IntInf.fromInt p1, k - 1), i1))
                    val aMat = RatMat.subMat (tp, RatMat.scale (eigE, RatMat.identity d))
                    val eis = RatMat.rightKer aMat
                    val cusp = matImageRat aMat
                  in
                    (eis, cusp)
                  end
                else
                  let
                    (* Compute Eisenstein directly from fromCusp projected to sign eigenspace,
                       then separate S using smallest prime q not dividing N with q^(k-1) >= 7
                       (Deligne bound guarantees q^(k-1) - 1 > 2*q^((k-1)/2), so zero collision). *)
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
                    val qStart = if k = 2 then 7 else 2
                    fun findPrimeNotDiv q =
                      if n mod q <> 0 andalso Prime.isPrime (IntInf.fromInt q) then q
                      else findPrimeNotDiv (q + 1)
                    val q = findPrimeNotDiv qStart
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
                        (RatMat.rightKer aMat, matImageRat aMat)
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
                val pPlus = RatMat.rightKer (RatMat.subMat (stB, idK))
                val pMinus = RatMat.rightKer (RatMat.add (stB, idK))
                val outPlus = if RatMat.cols pPlus > 0 then [RatMat.mul (b, pPlus)] else []
                val outMinus = if RatMat.cols pMinus > 0 then [RatMat.mul (b, pMinus)] else []
              in
                outPlus @ outMinus
              end
          val bound = Int.max (10, sturmBoundGamma0 (#level m, #weight m))
          (* Primes p not dividing N first, then ALL primes dividing N *)
          val n = #level m
          val allPrimes = Vector.foldr op:: [] (Prime.primesInRange (i2, IntInf.fromInt bound))
          val (goodP, badPInRange) = List.partition (fn p => n mod IntInf.toInt p <> 0) allPrimes
          val {factors = nFactors, ...} = FactorInt.factorInt (IntInf.fromInt n)
          val extraBadP =
            List.foldr (fn ((pInf, _), acc) =>
              if IntInf.> (pInf, IntInf.fromInt bound) then pInf :: acc else acc) [] nFactors
          val primeList = List.map IntInf.toInt (goodP @ badPInRange @ extraBadP)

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
                                    val matKer = RatMat.rightKer (evalPolyMat (polyPow, tv))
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
          val bIndep = RatMat.colSpace b
          val (bInt, _) = RatMat.clearDenom bIndep
        in
          IntMat.transpose (IntMat.saturate (IntMat.transpose bInt, i0))
        end
    end

  fun fromHecke (m : space, constraints : (int * IntPoly.t) list) : subspace =
    let
      val () = List.app (fn (p, _) =>
        if p < 1 then
          MathError.raiseError (MathError.Domain, "ModSym.fromHecke", "Hecke index must be >= 1")
        else ()) constraints
      val d = dim m
      fun loop ([], v) = v
        | loop ((p, poly) :: rest, v) =
            if RatMat.cols v = 0 then v
            else
              let
                val tp = hecke (m, p, SOME {level = #level m, weight = #weight m, sign = #sign m, basis = v})
                val pRat = RatPoly.fromIntPoly poly
                val ker = RatMat.rightKer (evalPolyMat (pRat, tp))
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
    else if maxTerms > maxTermsBudget then
      MathError.raiseError (MathError.Budget, "ModSym.qExpansion", "maxTerms exceeds q-expansion budget")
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
                        fun tryCoeffs [] =
                              findPrim (ps, RatMat.add (RatMat.scale (r2, curMat), tp))
                          | tryCoeffs (cInt :: cs) =
                              let
                                val cand = RatMat.add (RatMat.scale (Rational.fromInt cInt, curMat), tp)
                                val cpCand = RatMat.charPoly cand
                              in
                                if PolyFactor.isIrreducibleRat cpCand then (cand, cpCand)
                                else tryCoeffs cs
                              end
                      in
                        tryCoeffs [1, 2, 3, 5, 7]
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
          val (eisM0, cuspM0, piv0, pivInv0) =
            if #sign m = 0 then
              let val (e, c) = computeEisAndCusp m in
                (e, c, #pivots m, #pivotInv m)
              end
            else
              case !(#m0CuspEisCache m) of
                SOME cached => cached
              | NONE =>
                  let
                    val (p0, pi0) = findPivotsAndInv (#basisM0 m, w)
                    val m0Space : space = {
                      level = n, weight = k, sign = 0, ct = ct,
                      basisM0 = #basisM0 m,
                      basisSignInM0 = RatMat.identity d0,
                      basisFull = #basisM0 m,
                      pivots = p0,
                      pivotInv = pi0,
                      cuspCache = ref NONE,
                      eisCache = ref NONE,
                      newCache = ref NONE,
                      fareyCache = ref (!(#fareyCache m)),
                      m0CuspEisCache = ref NONE
                    }
                    val (e, c) = computeEisAndCusp m0Space
                    val res = (e, c, p0, pi0)
                  in
                    #m0CuspEisCache m := SOME res;
                    res
                  end
          val dimS = RatMat.cols cuspM0
          val dimE = RatMat.cols eisM0
        in
          if dimS = 0 then Vector.tabulate (r, fn _ => vZero w)
          else if dimE = 0 then #manin s
          else
            let
              val pivVals = Vector.tabulate (d0, fn i =>
                let val (u, j) = Vector.sub (piv0, i)
                in Vector.sub (Vector.sub (#manin s, u), j) end)
              val coordsMat = RatMat.mul (pivInv0, RatMat.fromRows (Vector.tabulate (d0, fn i =>
                Vector.fromList [Vector.sub (pivVals, i)])))
              val combSE = RatMat.fromRows (Vector.tabulate (d0, fn i =>
                Vector.tabulate (dimS + dimE, fn j =>
                  if j < dimS then RatMat.sub (cuspM0, i, j)
                  else RatMat.sub (eisM0, i, j - dimS))))
              val sol = expressInBasis (combSE, coordsMat)
              val sCoords = RatMat.mul (cuspM0, RatMat.fromRows (Vector.tabulate (dimS, fn i =>
                Vector.fromList [RatMat.sub (sol, i, 0)])))
              val maninVec = RatMat.mul (#basisM0 m, sCoords)
            in
              unpackManin (r, w, Vector.tabulate (r * dv, fn i => RatMat.sub (maninVec, i, 0)))
            end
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
                val ker = RatMat.rightKer (RatMat.subMat (tp, RatMat.scale (ap, RatMat.identity (RatMat.cols v))))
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
        val () =
          if IntInf.> (dAbs, maxTwistDiscBudget) then
            MathError.raiseError (MathError.Budget, "ModSym.twistedEval",
              "twist discriminant exceeds budget")
          else ()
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
      val precFast = 64
      val (omPlusFast, omMinusFast) = omegaPlusMinus (precFast, eMin)
      val omFast = if wantPlus then omPlusFast else omMinusFast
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
                    val lVal64 = #value (Ell.l1 precFast (eTw, 0))
                    val fastOpt =
                      if RealBall.containsZero lVal64 then NONE
                      else
                        let
                          val sqrtD = RealBall.sqrt precFast (RealBall.fromIntInf (IntInf.abs dCand))
                          val lhs = RealBall.divide precFast (RealBall.mul precFast (sqrtD, lVal64), omFast)
                          val ratioBall = RealBall.divide precFast (lhs, RealBall.fromRational precFast sv)
                          val approxRat = BallAnalysis.bestAppr (ratioBall, IntInf.fromInt 1000000)
                          val tightEnough =
                            case RealBall.absAccuracyBits ratioBall of
                              SOME bits => bits >= 48
                            | NONE => false
                        in
                          if not (Rational.isZero approxRat) andalso tightEnough andalso
                             RealBall.containsZero (RealBall.sub precFast (ratioBall, RealBall.fromRational precFast approxRat)) then
                            SOME approxRat
                          else NONE
                        end
                  in
                    case fastOpt of
                      SOME r => (dCand, r)
                    | NONE =>
                        let
                          val prec = 128
                          val (omPlus, omMinus) = omegaPlusMinus (prec, eMin)
                          val om = if wantPlus then omPlus else omMinus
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
              end
            else findNonZeroTwist (k + 1)
          end
      val (_, approxRat) = findNonZeroTwist 0
    in
      approxRat
    end

  fun conductorAsInt (cond : IntInf.int, oper : string) : int =
    if IntInf.> (cond, maxManinVarsBudget) orelse IntInf.> (psiIndexInf cond, maxManinVarsBudget) then
      MathError.raiseError (MathError.Budget, oper, "elliptic curve conductor exceeds modular symbol budget")
    else
      IntInf.toInt cond
      handle Overflow =>
        MathError.raiseError (MathError.Budget, oper, "elliptic curve conductor exceeds integer range")

  fun extractEllCol (m : space, vEig : RatMat.t, oper : string) : Rational.t vector =
    if RatMat.cols vEig <> 1 then
      MathError.raiseError (MathError.Domain, oper, "failed to isolate unique 1-dimensional elliptic curve eigenspace")
    else
      Vector.tabulate (dim m, fn i => RatMat.sub (vEig, i, 0))

  fun fromEll (e : Ell.curve_q, sign : int) : space * sym =
    if sign <> ~1 andalso sign <> 0 andalso sign <> 1 then
      MathError.raiseError (MathError.Domain, "ModSym.fromEll", "sign must be ~1, 0, or 1")
    else
      let
        val (eMin, _) = Ell.minimalModel e
        val gr = Ell.globalRed eMin
        val n = conductorAsInt (#conductor gr, "ModSym.fromEll")
        val m = init {level = n, weight = 2, sign = sign}
      in
        if sign = 0 then
          let
            val mPlus = init {level = n, weight = 2, sign = 1}
            val vPlus = locateEllEigenspace (mPlus, eMin)
            val psiPlus = makePrimitiveSym (mPlus, extractEllCol (mPlus, vPlus, "ModSym.fromEll"))
            val cPlus = computeExactEllScale (mPlus, eMin, psiPlus, true)
            val phiPlus = scaleSym (cPlus, psiPlus)
            val mMinus = init {level = n, weight = 2, sign = ~1}
            val vMinus = locateEllEigenspace (mMinus, eMin)
            val psiMinus = makePrimitiveSym (mMinus, extractEllCol (mMinus, vMinus, "ModSym.fromEll"))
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
            val psi = makePrimitiveSym (m, extractEllCol (m, vEig, "ModSym.fromEll"))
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
      val n = conductorAsInt (#conductor gr, "ModSym.ellWeilCurve")
      val mPlus = init {level = n, weight = 2, sign = 1}
      val mMinus = init {level = n, weight = 2, sign = ~1}
      val vPlus = locateEllEigenspace (mPlus, eMin)
      val psiPlus = makePrimitiveSym (mPlus, extractEllCol (mPlus, vPlus, "ModSym.ellWeilCurve"))
      val cPlus = computeExactEllScale (mPlus, eMin, psiPlus, true)
      val phiPlus = scaleSym (cPlus, psiPlus)
      val vMinus = locateEllEigenspace (mMinus, eMin)
      val psiMinus = makePrimitiveSym (mMinus, extractEllCol (mMinus, vMinus, "ModSym.ellWeilCurve"))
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
      val h1Ker = IntMat.rightKerInt bndMat (* numG x rankH1 *)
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
          Array.tabulate (mLim, fn r => padicFromModInt (f, Array.sub (row, r), wp))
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
    slope2 : int,
    convPrec : int,
    edgeVals : dist vector (* length = numEdges(fdNp) *)
  }

  type oms = oms_rec

  type padic_moments_rec = {
    ctx : padic_ctx,
    ec : ext_ctx,
    alpha : qp_ext,
    slope2 : int,
    convPrec : int,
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

  fun extMinValOpt (a : qp_ext) : int option =
    case a of
      Qp1 x => if Padic.isZero x then NONE else SOME (Padic.valuation x)
    | Qp2 (x0, x1) =>
        (case (Padic.isZero x0, Padic.isZero x1) of
          (true, true) => NONE
        | (false, true) => SOME (Padic.valuation x0)
        | (true, false) => SOME (Padic.valuation x1)
        | (false, false) => SOME (Int.min (Padic.valuation x0, Padic.valuation x1)))

  fun extZeroMod (a : qp_ext, prec : int) : bool =
    case a of
      Qp1 x => Padic.isZero x orelse Padic.valuation x >= prec
    | Qp2 (x0, x1) =>
        (Padic.isZero x0 orelse Padic.valuation x0 >= prec) andalso
        (Padic.isZero x1 orelse Padic.valuation x1 >= prec)

  fun extCapAbsPrec (ec : ext_ctx, a : qp_ext, absP : int) : qp_ext =
    let
      val f = #field ec
      val zCap = Padic.zero (f, absP)
    in
      case a of
        Qp1 x => Qp1 (Padic.add (f, x, zCap))
      | Qp2 (x0, x1) => Qp2 (Padic.add (f, x0, zCap), Padic.add (f, x1, zCap))
    end

  fun branchesMinVal (branches : (IntInf.int * dist) vector) : int =
    let
      val minV = ref 0
      val () = Vector.app (fn (_, d) =>
        Vector.app (fn q =>
          case extMinValOpt q of
            SOME v => if v < !minV then minV := v else ()
          | NONE => ()) d) branches
    in
      !minV
    end

  fun momLossFor (p : IntInf.int, slope2 : int) : int =
    if p = i2 then slope2 else (slope2 + 1) div 2

  fun lTailBound (p : IntInf.int, mLim : int) : int =
    if p = i2 then mLim
    else mLim - vpFact (mLim, p)

  fun padicInit (m : space, p : IntInf.int, relPrec : int, slopeOpt : int option) : padic_ctx =
    if not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "ModSym.padicInit", "p must be prime")
    else if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "ModSym.padicInit", "relPrec must be >= 1")
    else if (case slopeOpt of SOME s => s < 0 | NONE => false) then
      MathError.raiseError (MathError.Domain, "ModSym.padicInit", "slope bound must be >= 0")
    else if IntInf.> (p, maxCosetsBudget) then
      MathError.raiseError (MathError.Budget, "ModSym.padicInit",
        "prime exceeds p-adic modular symbol coset budget")
    else
      let
        val nInf = IntInf.fromInt (#level m)
        val levelNpInf = if IntInf.mod (nInf, p) = i0 then nInf else IntInf.* (nInf, p)
        val () =
          if IntInf.> (levelNpInf, maxCosetsBudget) orelse
             IntInf.> (psiIndexInf levelNpInf, maxCosetsBudget) then
            MathError.raiseError (MathError.Budget, "ModSym.padicInit",
              "p-stabilized level exceeds modular symbol coset budget")
          else ()
        val field = Padic.makeField p
        val pInt = IntInf.toInt p
        val levelNp = IntInf.toInt levelNpInf
        val w = #weight m - 2
        val mMoments =
          Int.max (w + 3,
            w + relPrec + relPrec div Int.max (1, pInt - 1) + ceilLogP (relPrec + 4, p) + 2)
        val () =
          if mMoments > maxMomentsBudget then
            MathError.raiseError (MathError.Budget, "ModSym.padicInit",
              "requested p-adic precision exceeds moment budget")
          else ()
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
      (* 2. Solve alpha^2 - ap * alpha + p^(k-1) = 0 (or alpha = ap if p | N) and determine slope *)
      val pk1Inf = powInf (p, k - 1)
      fun henselAlpha (wpTarget : int) : Padic.t =
        let
          val wpH = wpTarget + 2
          val apP = Padic.fromRat (f, ap, wpH)
          val pk1P = Padic.fromInt (f, pk1Inf, wpH)
          val twoP = Padic.fromInt (f, i2, wpH)
          fun log2Steps (x, acc) = if x <= 1 then acc else log2Steps ((x + 1) div 2, acc + 1)
          val steps = log2Steps (wpH, 3)
          fun go (aCur, iter) =
            if iter <= 0 then aCur
            else
              let
                val fx = Padic.add (f, Padic.sub (f, Padic.mul (f, aCur, aCur), Padic.mul (f, apP, aCur)), pk1P)
                val dfx = Padic.sub (f, Padic.mul (f, twoP, aCur), apP)
              in
                go (Padic.sub (f, aCur, Padic.divF (f, fx, dfx)), iter - 1)
              end
        in
          capRelPrec (f, go (apP, steps), wpTarget)
        end
      val (isExt, slope2, computeAlphaPadic) : bool * int * (int -> Padic.t) =
        if n mod pInt = 0 then
          if Rational.isZero ap then
            MathError.raiseError (MathError.Domain, "ModSym.toOms", "critical/zero U_p eigenvalue")
          else
            let
              val vAp = case valRat (ap, p) of SOME v => v | NONE => 0
            in
              if vAp < 0 then
                MathError.raiseError (MathError.Domain, "ModSym.toOms", "a_p is not p-integral")
              else
                (false, 2 * vAp, fn wpTarget => Padic.fromRat (f, ap, wpTarget))
            end
        else
          let
            val apValOpt = valRat (ap, p)
            val () =
              case apValOpt of
                SOME v =>
                  if v < 0 then
                    MathError.raiseError (MathError.Domain, "ModSym.toOms", "a_p is not p-integral")
                  else ()
              | NONE => ()
            val discRat = Rational.- (Rational.* (ap, ap), Rational.fromIntInf (IntInf.* (i4, pk1Inf)))
          in
            if Rational.isZero discRat then
              let
                val halfAp = Rational./ (ap, Rational.fromInt 2)
                val vHalf = case valRat (halfAp, p) of SOME v => v | NONE => 0
              in
                (false, 2 * vHalf, fn wpTarget => Padic.fromRat (f, halfAp, wpTarget))
              end
            else if apValOpt = SOME 0 andalso IntInf.> (p, i2) then
              (false, 0, henselAlpha)
            else
              case Padic.sqrtOpt (f, Padic.fromRat (f, discRat, 6)) of
                SOME _ =>
                  let
                    fun quadAlpha (wpTarget : int) : Padic.t =
                      let
                        val wpQ = wpTarget + 6
                        val apP = Padic.fromRat (f, ap, wpQ)
                        val discP = Padic.fromRat (f, discRat, wpQ)
                        val sq = valOf (Padic.sqrtOpt (f, discP))
                        val twoP = Padic.fromInt (f, i2, wpQ)
                        val r1 = Padic.divF (f, Padic.add (f, apP, sq), twoP)
                        val r2 = Padic.divF (f, Padic.sub (f, apP, sq), twoP)
                        val best = if Padic.valuation r1 <= Padic.valuation r2 then r1 else r2
                      in
                        capRelPrec (f, best, wpTarget)
                      end
                    val vRoot = Padic.valuation (quadAlpha 8)
                  in
                    (false, 2 * vRoot, quadAlpha)
                  end
              | NONE =>
                  (true, k - 1, fn wpTarget => Padic.zero (f, wpTarget))
          end
      (* Reject critical or excessive slope and validate slopeOpt (v_p(alpha) <= s) *)
      val () =
        if slope2 >= 2 * (k - 1) then
          MathError.raiseError (MathError.Domain, "ModSym.toOms", "symbol has critical or excessive slope")
        else
          case #slopeOpt ctx of
            NONE => ()
          | SOME s =>
              if s < 0 then
                MathError.raiseError (MathError.Domain, "ModSym.toOms", "slope bound must be >= 0")
              else if slope2 > 2 * s then
                MathError.raiseError (MathError.Domain, "ModSym.toOms", "symbol slope exceeds bound")
              else ()

      (* 3. Probe best generator for w+1 moment boundary lifting and size working precision *)
      val fdNp = #fdNp ctx
      val levelNp = #levelNp ctx
      val edgesNp = #edges fdNp
      val numENp = Vector.length edgesNp
      val ctNp = #ctNp ctx
      val genInfoNp = #genInfo fdNp
      val bestGenProbe : (int * int * int) option =
        if levelNp >= 2 andalso w + 1 < mLim then
          let
            val nMom = w + 1
            val maxCol = Int.min (mLim - 1, w + 6)
            val wpProbe = Int.max (16, #relPrec ctx + 6)
            val pPowProbe = powInf (p, wpProbe)
            fun scanGen (gi, bestOpt) =
              if gi >= Vector.length genInfoNp then bestOpt
              else
                let
                  val (_, g, ord) = Vector.sub (genInfoNp, gi)
                  val h = if ord = 0 then matInvSl2 g else g
                  val intMat = distActionMatInt (p, wpProbe, w, maxCol + 1, h)
                  val row = Array.sub (intMat, nMom)
                  fun scanCol (rIdx, curBest) =
                    if rIdx > maxCol then curBest
                    else
                      let
                        val rawEntry = Array.sub (row, rIdx)
                        val cInt =
                          modPos (if rIdx = nMom then IntInf.- (i1, rawEntry) else IntInf.~ rawEntry, pPowProbe)
                      in
                        if cInt = i0 then scanCol (rIdx + 1, curBest)
                        else
                          let
                            val v = valInf (cInt, p)
                            val nextBest =
                              case curBest of
                                NONE => SOME (gi, rIdx, v)
                              | SOME (_, br, bv) =>
                                  if v < bv orelse (v = bv andalso rIdx < br) then SOME (gi, rIdx, v)
                                  else curBest
                          in
                            scanCol (rIdx + 1, nextBest)
                          end
                      end
                in
                  scanGen (gi + 1, scanCol (nMom, bestOpt))
                end
          in
            scanGen (0, NONE)
          end
        else NONE
      val vSymDen =
        let
          val maxDenV = ref 0
          val () = Vector.app (fn v =>
            Vector.app (fn q =>
              case valRat (q, p) of
                SOME vq => if ~vq > !maxDenV then maxDenV := ~vq else ()
              | NONE => ()) v) (#manin eigSym)
        in
          !maxDenV
        end
      val vpBest = case bestGenProbe of SOME (_, _, v) => v | NONE => 0
      val vpEll = if p = i2 orelse p = i3 then 1 else 0
      val momLoss = momLossFor (p, slope2)
      val convPrec = #relPrec ctx + momLoss + ceilLogP (#relPrec ctx + 2, p) + 3
      val gain2 = 2 * (k - 1) - slope2
      val initLossBound =
        vSymDen + vpFact (w, p) + ceilLogP (mLim, p) + vpBest + vpEll +
        (if isExt then k - 1 else (slope2 + 1) div 2) + 2
      val numItersBound = (2 * (convPrec + initLossBound) + gain2 - 1) div gain2 + 3
      val iterLossBound = (numItersBound * slope2 + 1) div 2
      val wp = Int.max (#workPrec ctx, convPrec + initLossBound + iterLossBound + (if isExt then k - 1 else 0) + 4)
      val (ec, alpha) : ext_ctx * qp_ext =
        if isExt then
          let
            val ec2 : ext_ctx = {
              field = f, p = p, workPrec = wp, isExt = true,
              tr = Padic.fromRat (f, ap, wp),
              norm = Padic.fromInt (f, pk1Inf, wp)
            }
            val alpha2 = Qp2 (Padic.zero (f, wp), Padic.fromInt (f, i1, wp))
          in
            (ec2, alpha2)
          end
        else
          let
            val ec0 : ext_ctx = {
              field = f, p = p, workPrec = wp, isExt = false,
              tr = Padic.zero (f, wp), norm = Padic.zero (f, wp)
            }
          in
            (ec0, Qp1 (computeAlphaPadic wp))
          end

      (* 4. Evaluate p-stabilized classical symbol phi_alpha on Farey edges and build initial lift *)
      val ctN = #ct m
      val maninN = #manin eigSym
      val invAlpha = extInv (ec, alpha)
      val pInf = p
      fun evalPhiAlpha (aOpt : Rational.t option, bOpt : Rational.t option) : vpoly * qp_ext vector =
        let
          val v1 = evalManinPath (ctN, w, maninN, aOpt, bOpt)
          fun toExtVec (v : vpoly) = Vector.map (fn q => extFromRat (ec, q)) v
        in
          if n mod pInt = 0 then
            (v1, toExtVec v1)
          else
            let
              fun mulP NONE = NONE
                | mulP (SOME q) = SOME (Rational.* (Rational.fromIntInf pInf, q))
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
      (* Fast action of g in Gamma_0(N') on a classical initial distribution supported on 0..w *)
      fun distActClassical (g : sl2, mu : dist) : dist =
        if w > 0 then distAct (ec, w, g, mu)
        else
          let
            val mu0 = Vector.sub (mu, 0)
          in
            if extIsZero mu0 then Vector.tabulate (mLim, fn _ => extZero ec)
            else if #u01 g = i0 then
              Vector.tabulate (mLim, fn idx => if idx = 0 then mu0 else extZero ec)
            else
              let
                val step = Padic.fromRat (f, Rational.make (#u01 g, #u11 g), wp)
                val out = Array.array (mLim, extZero ec)
                val () = Array.update (out, 0, mu0)
                fun fill (idx, curP) =
                  if idx >= mLim then ()
                  else
                    (Array.update (out, idx, extScalePadic (ec, curP, mu0));
                     if idx + 1 < mLim then fill (idx + 1, Padic.mul (f, curP, step)) else ())
              in
                if mLim > 1 then fill (1, step) else ();
                Array.vector out
              end
          end
      (* Enforce paired & elliptic constraints on initial lift *)
      val () = Vector.app (fn (ei, g, ord) =>
        if ord = 2 then
          let
            val mu = Array.sub (edgeArr, ei)
            val gMu = distActClassical (g, mu)
            val half = extFromRat (ec, Rational.make (i1, i2))
          in
            Array.update (edgeArr, ei, distScale (ec, half, distSub (ec, mu, gMu)))
          end
        else if ord = 3 then
          let
            val mu = Array.sub (edgeArr, ei)
            val gMu = distActClassical (g, mu)
            val g2Mu = distActClassical (matMul (g, g), mu)
            val third = extFromRat (ec, Rational.make (i1, i3))
            val num = distSub (ec, distScale (ec, extFromInt (ec, i2), mu), distAdd (ec, gMu, g2Mu))
          in
            Array.update (edgeArr, ei, distScale (ec, third, num))
          end
        else
          case #kind (Vector.sub (edgesNp, ei)) of
            EdgePaired (ej, _) =>
              let
                val muI = Array.sub (edgeArr, ei)
                val gInv = matInvSl2 g
              in
                Array.update (edgeArr, ej, distScale (ec, extFromInt (ec, IntInf.fromInt (~1)), distActClassical (gInv, muI)))
              end
          | _ => ()) genInfoNp
      (* Fix boundary relation sum_{ei} Phi(e_ei) = 0 in moments w+1 .. mLim-1 *)
      val boundarySum =
        let
          fun sumEdges i acc =
            if i >= numENp then acc
            else sumEdges (i + 1) (distAdd (ec, acc, Array.sub (edgeArr, i)))
        in
          sumEdges 0 (Vector.tabulate (mLim, fn _ => extZero ec))
        end
      val deltaRef = ref boundarySum
      val () =
        if w + 1 < mLim then
          let
            val nMom = w + 1
            val dMom = Vector.sub (!deltaRef, nMom)
          in
            if extIsZero dMom then ()
            else
              case bestGenProbe of
                NONE =>
                  MathError.raiseError (MathError.Domain, "ModSym.toOms",
                    "unable to lift moment w+1 boundary relation")
              | SOME (bestGi, rIdx, _) =>
                  let
                    val (ei, g, ord) = Vector.sub (genInfoNp, bestGi)
                    val h = if ord = 0 then matInvSl2 g else g
                    val hMat = distActionMat (ec, w, mLim, h)
                    val cDiag =
                      if rIdx = nMom then
                        Padic.sub (f, Padic.fromInt (f, i1, wp), Array.sub (Array.sub (hMat, nMom), nMom))
                      else
                        Padic.neg (f, Array.sub (Array.sub (hMat, nMom), rIdx))
                    val cDiagExt = if #isExt ec then Qp2 (cDiag, Padic.zero (f, wp)) else Qp1 cDiag
                    val nuVal = extDiv (ec, extNeg (ec, dMom), cDiagExt)
                    val nuVec = Vector.tabulate (mLim, fn idx => if idx = rIdx then nuVal else extZero ec)
                    val hNu = distApplyPadicMat (ec, hMat, nuVec)
                    val diff = distSub (ec, nuVec, hNu)
                  in
                    if ord = 0 then
                      (Array.update (edgeArr, ei, distAdd (ec, Array.sub (edgeArr, ei), nuVec));
                       case #kind (Vector.sub (edgesNp, ei)) of
                         EdgePaired (ej, _) =>
                           Array.update (edgeArr, ej, distSub (ec, Array.sub (edgeArr, ej), hNu))
                       | _ => ())
                    else
                      Array.update (edgeArr, ei, distAdd (ec, Array.sub (edgeArr, ei), diff));
                    deltaRef := distAdd (ec, !deltaRef, diff)
                  end
          end
        else ()
      val () =
        if levelNp >= 2 andalso w + 2 < mLim then
          let
            val nuArr = Array.array (mLim, extZero ec)
            fun solveN nMom =
              if nMom >= mLim then ()
              else
                let
                  val rIdx = nMom - 1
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

      (* 5. Precompute collapsed integer U_p operator on Farey edges (used for ordinary, positive-slope, and supersingular) *)
      val cosetDecomp = #cosetDecomp ctx
      fun sameSl2 (a : sl2, b : sl2) =
        #u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b
      val actualMinVal =
        let
          val mv = ref 0
          val () = Array.app (fn d =>
            Vector.app (fn q =>
              case extMinValOpt q of
                SOME v => if v < !mv then mv := v else ()
              | NONE => ()) d) edgeArr
        in
          !mv
        end
      val actualInitLoss = Int.max (0, ~actualMinVal)
      val numIters = Int.min (numItersBound, (2 * (convPrec + actualInitLoss) + gain2 - 1) div gain2 + 3)
      val iterLoss = (numIters * slope2 + 1) div 2
      val shiftExtra =
        if slope2 = 0 then 0
        else ((slope2 * ceilLogP (mLim, p) + 1) div 2) + (if isExt then k - 1 else slope2 div 2) + 2
      val shift = actualInitLoss + shiftExtra
      val wpWork = convPrec + shift + iterLoss + (if isExt then k - 1 else 0) + 3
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

      (* 6. Iterate Phi <- alpha^{-1} U_p(Phi) until convergence via collapsed integer matrices *)
      val pShift = powInf (p, shift)
      fun ratToIntMod (q : Rational.t, pMod : IntInf.int) : IntInf.int =
        let
          val num = Rational.num q
          val denMod = modPos (Rational.den q, pMod)
          val invDen = #u (FactorInt.gcdExt (denMod, pMod))
        in
          modPos (IntInf.* (num, modPos (invDen, pMod)), pMod)
        end
      fun padicToIntShifted (x : Padic.t) : IntInf.int =
        if Padic.isZero x then i0
        else
          let val effV = Padic.valuation x + shift in
            if effV >= wpWork then i0
            else ratToIntMod (Rational.* (Padic.lift (f, x), Rational.fromIntInf pShift), pPowWork)
          end
      fun padicZeroValToInt (x : Padic.t) : IntInf.int =
        if Padic.isZero x then i0
        else if Padic.valuation x >= wpWork then i0
        else ratToIntMod (Padic.lift (f, x), pPowWork)
      fun intShiftedToPadic (y : IntInf.int, wpCur : int) : Padic.t =
        let val outAbs = wpCur - shift in
          if y = i0 then Padic.zero (f, outAbs)
          else
            case MathBits.valuation (y, p) of
              NONE => Padic.zero (f, outAbs)
            | SOME (v, _) =>
                if v >= wpCur then Padic.zero (f, outAbs)
                else
                  let val rp = wpCur - v in
                    if shift = 0 then Padic.fromInt (f, y, rp)
                    else Padic.fromRat (f, Rational.make (y, pShift), rp)
                  end
        end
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
          Array.tabulate (mLim, fn nIdx =>
            Array.tabulate (nIdx + 1, fn rIdx =>
              modPos (IntInf.* (binomInf (nIdx, rIdx), IntInf.* (Array.sub (jPows, nIdx - rIdx), Array.sub (pPowsInt, rIdx))), pPowWork)))
        end)
      val jTargetAcc : IntInf.int array array option array = Array.array (numENp, NONE)
      val gTargetAcc : IntInf.int array array option array = Array.array (numENp, NONE)
      val genOpsRaw : (int * (int * IntInf.int array array) list) vector =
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
                        | actPt (SOME q) =
                            SOME (Rational./ (Rational.- (q, Rational.fromInt j), Rational.fromIntInf pInf))
                      val comb = evalPathAsEdgeComb (ctNp, cosetDecomp, actPt p1, actPt p2)
                      val jTouched : int list ref = ref []
                      val () = List.app (fn (s, h, targetEi) =>
                        let
                          val sInf = IntInf.fromInt s
                          val mAcc =
                            case Array.sub (jTargetAcc, targetEi) of
                              SOME mMat => mMat
                            | NONE =>
                                let val mMat = Array.tabulate (mLim, fn _ => Array.array (mLim, i0)) in
                                  Array.update (jTargetAcc, targetEi, SOME mMat);
                                  jTouched := targetEi :: !jTouched;
                                  mMat
                                end
                        in
                          case getHMatInt h of
                            NONE =>
                              let
                                fun addId rIdx =
                                  if rIdx >= mLim then ()
                                  else
                                    let val row = Array.sub (mAcc, rIdx) in
                                      Array.update (row, rIdx, IntInf.+ (Array.sub (row, rIdx), sInf));
                                      addId (rIdx + 1)
                                    end
                              in
                                addId 0
                              end
                          | SOME hMat =>
                              let
                                fun addRow rIdx =
                                  if rIdx >= mLim then ()
                                  else
                                    let
                                      val dst = Array.sub (mAcc, rIdx)
                                      val src = Array.sub (hMat, rIdx)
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
                                      addRow (rIdx + 1)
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
                          val () =
                            let
                              fun redR rIdx =
                                if rIdx >= mLim then ()
                                else
                                  let
                                    val row = Array.sub (rawM, rIdx)
                                    fun redC c =
                                      if c >= mLim then ()
                                      else (Array.update (row, c, modPos (Array.sub (row, c), pPowWork)); redC (c + 1))
                                  in
                                    redC 0; redR (rIdx + 1)
                                  end
                            in
                              redR 0
                            end
                          val dstM =
                            case Array.sub (gTargetAcc, targetEi) of
                              SOME mMat => mMat
                            | NONE =>
                                let val mMat = Array.tabulate (mLim, fn _ => Array.array (mLim, i0)) in
                                  Array.update (gTargetAcc, targetEi, SOME mMat);
                                  gTouched := targetEi :: !gTouched;
                                  mMat
                                end
                          fun mulRow nIdx =
                            if nIdx >= mLim then ()
                            else
                              let
                                val sRow = Array.sub (shiftTbl, nIdx)
                                val dRow = Array.sub (dstM, nIdx)
                                fun mulK kIdx =
                                  if kIdx > nIdx then ()
                                  else
                                    let val sk = Array.sub (sRow, kIdx) in
                                      if sk = i0 then mulK (kIdx + 1)
                                      else
                                        let
                                          val rRow = Array.sub (rawM, kIdx)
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
                                          mulK (kIdx + 1)
                                        end
                                    end
                              in
                                mulK 0;
                                mulRow (nIdx + 1)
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
                      fun redR rIdx =
                        if rIdx >= mLim then ()
                        else
                          let
                            val row = Array.sub (dstM, rIdx)
                            fun redC c =
                              if c >= mLim then ()
                              else
                                let val v = modPos (Array.sub (row, c), pPowWork) in
                                  if v <> i0 then anyNz := true else ();
                                  Array.update (row, c, v);
                                  redC (c + 1)
                                end
                          in
                            redC 0; redR (rIdx + 1)
                          end
                    in
                      redR 0
                    end
                in
                  if !anyNz then (targetEi, dstM) :: accOps else accOps
                end) [] (!gTouched)
          in
            (ei, ops)
          end) genInfoNp
      val pairedWithMatsInt =
        Vector.map (fn (ei, _, _) =>
          case #kind (Vector.sub (edgesNp, ei)) of
            EdgePaired (ej, g) => SOME (ei, ej, getHMatInt (matInvSl2 g))
          | _ => NONE) genInfoNp
      fun applyGenOpsInt (ops : (int * IntInf.int array array) list, srcArr : IntInf.int array array) : IntInf.int array =
        let
          val acc = Array.array (mLim, i0)
          val () = List.app (fn (targetEi, mat) =>
            let
              val dRaw = Array.sub (srcArr, targetEi)
              fun upd nIdx =
                if nIdx >= mLim then ()
                else
                  let
                    val row = Array.sub (mat, nIdx)
                    fun dot rIdx dotAcc =
                      if rIdx >= mLim then dotAcc
                      else
                        let val mr = Array.sub (dRaw, rIdx) in
                          if mr = i0 then dot (rIdx + 1) dotAcc
                          else
                            let val c = Array.sub (row, rIdx) in
                              if c = i0 then dot (rIdx + 1) dotAcc
                              else dot (rIdx + 1) (IntInf.+ (dotAcc, IntInf.* (c, mr)))
                            end
                        end
                    val valN = dot 0 i0
                  in
                    if valN <> i0 then
                      Array.update (acc, nIdx, IntInf.+ (Array.sub (acc, nIdx), valN))
                    else ();
                    upd (nIdx + 1)
                  end
            in
              upd 0
            end) ops
        in
          acc
        end
      fun updatePairedInt (dstArr : IntInf.int array array, newGenVals : (int * IntInf.int array) vector, pMod : IntInf.int) : unit =
        Vector.appi (fn (gi, (ei, newD)) =>
          (Array.update (dstArr, ei, newD);
           case Vector.sub (pairedWithMatsInt, gi) of
             SOME (_, ej, gInvMatOpt) =>
               let
                 val partner =
                   case gInvMatOpt of
                     NONE => Array.tabulate (mLim, fn nIdx => modPos (IntInf.~ (Array.sub (newD, nIdx)), pMod))
                   | SOME gInvMat =>
                       Array.tabulate (mLim, fn nIdx =>
                         let
                           val row = Array.sub (gInvMat, nIdx)
                           fun dot rIdx dAcc =
                             if rIdx >= mLim then modPos (IntInf.~ dAcc, pMod)
                             else
                               let val mr = Array.sub (newD, rIdx) in
                                 if mr = i0 then dot (rIdx + 1) dAcc
                                 else dot (rIdx + 1) (IntInf.+ (dAcc, IntInf.* (Array.sub (row, rIdx), mr)))
                               end
                         in
                           dot 0 i0
                         end)
               in
                 Array.update (dstArr, ej, partner)
               end
           | NONE => ())) newGenVals
      fun runPadicFallback () : unit =
        let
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
                          Array.tabulate (mLim, fn colIdx => padicFromModInt (f, Array.sub (row, colIdx), wp))
                        end)
                    in
                      Array.update (hTablePadic, idx, (h, mat) :: bucket);
                      SOME mat
                    end
              end
          val genEdgeAction =
            Vector.map (fn (ei, _, _) =>
              let
                val edge = Vector.sub (edgesNp, ei)
                val p1 = pairToCusp (#p1 edge, #q1 edge)
                val p2 = pairToCusp (#p2 edge, #q2 edge)
                val jCombs = List.tabulate (pInt, fn j =>
                  let
                    fun actPt NONE = NONE
                      | actPt (SOME q) =
                          SOME (Rational./ (Rational.- (q, Rational.fromInt j), Rational.fromIntInf pInf))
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
          val needStreak = if #isExt ec then 2 else 1
          val checkPrec = convPrec + 2
          fun iterUp (stepIdx : int, streak : int) =
            if stepIdx >= numIters then ()
            else
              let
                val allConv = ref true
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
                    val newD = distScale (ec, invAlpha, Array.vector acc)
                    val oldD = Array.sub (edgeArr, ei)
                    val () =
                      if !allConv then
                        let
                          fun chk idx =
                            if idx >= mLim then ()
                            else if not (extZeroMod (extSub (ec, Vector.sub (newD, idx), Vector.sub (oldD, idx)), checkPrec)) then
                              allConv := false
                            else chk (idx + 1)
                        in
                          chk 0
                        end
                      else ()
                  in
                    (ei, newD)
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
                val nextStreak = if !allConv then streak + 1 else 0
              in
                if nextStreak >= needStreak then ()
                else iterUp (stepIdx + 1, nextStreak)
              end
        in
          iterUp (0, 0)
        end
      val () =
        if not (#isExt ec) andalso slope2 = 0 then
          let
            val invAlphaPrec =
              if wpWork + 2 <= wp then extProj0 invAlpha
              else Padic.inv (f, computeAlphaPadic (wpWork + 2))
            val invAlphaInt = padicZeroValToInt invAlphaPrec
            val genOpsScaled = Vector.map (fn (ei, ops) =>
              (ei, List.map (fn (targetEi, mat) =>
                (targetEi, Array.tabulate (mLim, fn rIdx =>
                  let val row = Array.sub (mat, rIdx) in
                    Array.tabulate (mLim, fn c =>
                      modPos (IntInf.* (invAlphaInt, Array.sub (row, c)), pPowWork))
                  end))) ops)) genOpsRaw
            val edgeArrInt = Array.tabulate (numENp, fn ei =>
              let val d = Array.sub (edgeArr, ei) in
                Array.tabulate (mLim, fn idx =>
                  case Vector.sub (d, idx) of
                    Qp1 x => padicToIntShifted x
                  | Qp2 _ => i0)
              end)
            val pPowConv = powInf (p, Int.min (wpWork, convPrec + shift + 1))
            fun iterUpOrd (stepIdx : int) =
              if stepIdx >= numIters then ()
              else
                let
                  val allConv = ref true
                  val newGenVals = Vector.map (fn (ei, ops) =>
                    let
                      val acc = applyGenOpsInt (ops, edgeArrInt)
                      val oldD = Array.sub (edgeArrInt, ei)
                      val red = Array.tabulate (mLim, fn nIdx =>
                        let val v = modPos (Array.sub (acc, nIdx), pPowWork) in
                          if !allConv andalso
                             IntInf.rem (IntInf.- (v, Array.sub (oldD, nIdx)), pPowConv) <> i0 then
                            allConv := false
                          else ();
                          v
                        end)
                    in
                      (ei, red)
                    end) genOpsScaled
                  val () = updatePairedInt (edgeArrInt, newGenVals, pPowWork)
                in
                  if !allConv then ()
                  else iterUpOrd (stepIdx + 1)
                end
            val () = iterUpOrd 0
            val () = Array.appi (fn (ei, arr) =>
              Array.update (edgeArr, ei, Vector.tabulate (mLim, fn nIdx =>
                Qp1 (intShiftedToPadic (Array.sub (arr, nIdx), wpWork))))) edgeArrInt
          in
            ()
          end
        else if not (#isExt ec) then
          (* Positive integer slope s = slope2 / 2 > 0 in Q_p *)
          let
            val s = slope2 div 2
            val pPowS = powInf (p, s)
            val alphaP = computeAlphaPadic (wpWork + 2)
            val uAlphaP = Padic.mul (f, alphaP, Padic.fromRat (f, Rational.make (i1, pPowS), wpWork + 2))
            val invUInt = padicZeroValToInt (Padic.inv (f, uAlphaP))
            val edgeArrInt = Array.tabulate (numENp, fn ei =>
              let val d = Array.sub (edgeArr, ei) in
                Array.tabulate (mLim, fn idx =>
                  case Vector.sub (d, idx) of
                    Qp1 x => padicToIntShifted x
                  | Qp2 _ => i0)
              end)
            val okRef = ref true
            fun iterUpPos (stepIdx : int, curWp : int) : int =
              if stepIdx >= numIters orelse curWp - s < convPrec + shift + 1 then curWp
              else
                let
                  val pPowCur = powInf (p, curWp)
                  val nextWp = curWp - s
                  val pPowNext = powInf (p, nextWp)
                  val pPowConv = powInf (p, Int.min (nextWp, convPrec + shift + 1))
                  val allConv = ref true
                  val newGenVals = Vector.map (fn (ei, ops) =>
                    let
                      val acc = applyGenOpsInt (ops, edgeArrInt)
                      val oldD = Array.sub (edgeArrInt, ei)
                      val red = Array.tabulate (mLim, fn nIdx =>
                        let
                          val sc = modPos (IntInf.* (invUInt, modPos (Array.sub (acc, nIdx), pPowCur)), pPowCur)
                          val () = if IntInf.rem (sc, pPowS) <> i0 then okRef := false else ()
                          val v = IntInf.quot (sc, pPowS)
                        in
                          if !allConv andalso
                             IntInf.rem (IntInf.- (v, Array.sub (oldD, nIdx)), pPowConv) <> i0 then
                            allConv := false
                          else ();
                          v
                        end)
                    in
                      (ei, red)
                    end) genOpsRaw
                in
                  if not (!okRef) then curWp
                  else
                    (updatePairedInt (edgeArrInt, newGenVals, pPowNext);
                     if !allConv then nextWp
                     else iterUpPos (stepIdx + 1, nextWp))
                end
            val finalWp = iterUpPos (0, wpWork)
          in
            if !okRef then
              Array.appi (fn (ei, arr) =>
                Array.update (edgeArr, ei, Vector.tabulate (mLim, fn nIdx =>
                  Qp1 (intShiftedToPadic (Array.sub (arr, nIdx), finalWp))))) edgeArrInt
            else runPadicFallback ()
          end
        else
          (* Supersingular Q_p(alpha) with alpha^2 - ap * alpha + p^(k-1) = 0 *)
          let
            val apMod = ratToIntMod (ap, pPowWork)
            val vAp = case valRat (ap, p) of SOME v => v | NONE => wpWork
            val edgeArr0 = Array.tabulate (numENp, fn ei =>
              let val d = Array.sub (edgeArr, ei) in
                Array.tabulate (mLim, fn idx =>
                  case Vector.sub (d, idx) of
                    Qp2 (x0, _) => padicToIntShifted x0
                  | Qp1 x => padicToIntShifted x)
              end)
            val edgeArr1 = Array.tabulate (numENp, fn ei =>
              let val d = Array.sub (edgeArr, ei) in
                Array.tabulate (mLim, fn idx =>
                  case Vector.sub (d, idx) of
                    Qp2 (_, x1) => padicToIntShifted x1
                  | Qp1 _ => i0)
              end)
            val okRef = ref true
            fun iterUpQp2 (stepIdx : int, p0Wp : int, p1Wp : int, streak : int) : int * int =
              if stepIdx >= numIters then (p0Wp, p1Wp)
              else
                let
                  val p0Next = Int.min (p0Wp - (k - 1) + vAp, p1Wp)
                  val p1Next = p0Wp - (k - 1)
                in
                  if p0Next < convPrec + shift + 1 orelse p1Next < convPrec + shift + 1 then (p0Wp, p1Wp)
                  else
                    let
                      val pPow0 = powInf (p, p0Wp)
                      val pPow1 = powInf (p, p1Wp)
                      val pPow0Next = powInf (p, p0Next)
                      val pPow1Next = powInf (p, p1Next)
                      val pPowConv = powInf (p, Int.min (Int.min (p0Next, p1Next), convPrec + shift + 2))
                      val allConv = ref true
                      val newVals = Vector.map (fn (ei, ops) =>
                        let
                          val u0 = applyGenOpsInt (ops, edgeArr0)
                          val u1 = applyGenOpsInt (ops, edgeArr1)
                          val old0 = Array.sub (edgeArr0, ei)
                          val old1 = Array.sub (edgeArr1, ei)
                          val new0 = Array.array (mLim, i0)
                          val new1 = Array.array (mLim, i0)
                          fun fill nIdx =
                            if nIdx >= mLim then ()
                            else
                              let
                                val u0M = modPos (Array.sub (u0, nIdx), pPow0)
                                val u1M = modPos (Array.sub (u1, nIdx), pPow1)
                                val () = if IntInf.rem (u0M, pk1Inf) <> i0 then okRef := false else ()
                                val q0 = IntInf.quot (u0M, pk1Inf)
                                val c0 = modPos (IntInf.+ (IntInf.* (apMod, q0), u1M), pPow0Next)
                                val c1 = modPos (IntInf.~ q0, pPow1Next)
                              in
                                Array.update (new0, nIdx, c0);
                                Array.update (new1, nIdx, c1);
                                if !allConv andalso
                                   (IntInf.rem (IntInf.- (c0, Array.sub (old0, nIdx)), pPowConv) <> i0 orelse
                                    IntInf.rem (IntInf.- (c1, Array.sub (old1, nIdx)), pPowConv) <> i0) then
                                  allConv := false
                                else ();
                                fill (nIdx + 1)
                              end
                          val () = fill 0
                        in
                          (ei, new0, new1)
                        end) genOpsRaw
                    in
                      if not (!okRef) then (p0Wp, p1Wp)
                      else
                        let
                          val new0Vec = Vector.map (fn (ei, n0, _) => (ei, n0)) newVals
                          val new1Vec = Vector.map (fn (ei, _, n1) => (ei, n1)) newVals
                          val () = updatePairedInt (edgeArr0, new0Vec, pPow0Next)
                          val () = updatePairedInt (edgeArr1, new1Vec, pPow1Next)
                          val nextStreak = if !allConv then streak + 1 else 0
                        in
                          if nextStreak >= 2 then (p0Next, p1Next)
                          else iterUpQp2 (stepIdx + 1, p0Next, p1Next, nextStreak)
                        end
                    end
                end
            val (finalP0, finalP1) = iterUpQp2 (0, wpWork, wpWork, 0)
          in
            if !okRef then
              Array.appi (fn (ei, arr0) =>
                let val arr1 = Array.sub (edgeArr1, ei) in
                  Array.update (edgeArr, ei, Vector.tabulate (mLim, fn nIdx =>
                    Qp2 (intShiftedToPadic (Array.sub (arr0, nIdx), finalP0),
                         intShiftedToPadic (Array.sub (arr1, nIdx), finalP1))))
                end) edgeArr0
            else runPadicFallback ()
          end
    in
      {
        ctx = ctx,
        ec = ec,
        alpha = alpha,
        ap = ap,
        slope2 = slope2,
        convPrec = convPrec,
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
      val zCap = Padic.zero (f, #convPrec phi)
    in
      Vector.map (fn v => capRelPrec (f, Padic.add (f, extProj0 v, zCap), rp)) distVec
    end

  fun padicMoments (ctx : padic_ctx, eigSym : sym, twistDiscOpt : IntInf.int option) : padic_moments =
    let
      val dTwist = case twistDiscOpt of NONE => i1 | SOME d => d
      val dAbs = IntInf.abs dTwist
      val p = #p ctx
      val f = #field ctx
      val pInt = IntInf.toInt p
      val () =
        if dTwist = i0 orelse IntInf.mod (dTwist, p) = i0 then
          MathError.raiseError (MathError.Domain, "ModSym.padicMoments", "twist discriminant cannot be divisible by p")
        else if IntInf.> (dAbs, maxTwistDiscBudget) then
          MathError.raiseError (MathError.Budget, "ModSym.padicMoments", "twist discriminant exceeds budget")
        else if dTwist <> i1 andalso not (isFundamentalDisc dTwist) then
          MathError.raiseError (MathError.Domain, "ModSym.padicMoments", "twist discriminant must be fundamental")
        else ()
      val phi = toOms (ctx, eigSym)
      val ec = #ec phi
      val wp = #workPrec ec
      val mLim = #mMoments ctx
      val w = #weight (#space ctx) - 2
      val edgeVals = #edgeVals phi
      val invAlpha = extInv (ec, #alpha phi)
      val invAlpha2 = extMul (ec, invAlpha, invAlpha)
      val dInt = IntInf.toInt dAbs
      (* Local cache for distActionMat across all twisted branch evaluations *)
      val hCap = 2048
      val hMod = IntInf.fromInt hCap
      val hCache : (sl2 * Padic.t array array) list array = Array.array (hCap, [])
      fun sameSl2 (a : sl2, b : sl2) =
        #u00 a = #u00 b andalso #u01 a = #u01 b andalso #u10 a = #u10 b andalso #u11 a = #u11 b
      fun getHMatCached (h : sl2) : Padic.t array array option =
        if sameSl2 (h, sl2Id) then NONE
        else
          let
            val s = IntInf.+ (IntInf.+ (#u00 h, IntInf.* (i3, #u01 h)),
                              IntInf.+ (IntInf.* (IntInf.fromInt 7, #u10 h), IntInf.* (IntInf.fromInt 11, #u11 h)))
            val idx = IntInf.toInt (modPos (s, hMod))
            val bucket = Array.sub (hCache, idx)
          in
            case List.find (fn (hh, _) => sameSl2 (hh, h)) bucket of
              SOME (_, mat) => SOME mat
            | NONE =>
                let val mat = distActionMat (ec, w, mLim, h) in
                  Array.update (hCache, idx, (h, mat) :: bucket);
                  SOME mat
                end
          end
      fun evalOmsCached (pt : Rational.t) : dist =
        let
          val comb = evalPathAsEdgeComb (#ctNp ctx, #cosetDecomp ctx, NONE, SOME pt)
          val acc = Array.array (mLim, extZero ec)
          val () = List.app (fn (s, h, ei) =>
            let
              val raw = Vector.sub (edgeVals, ei)
              val mu = case getHMatCached h of NONE => raw | SOME mat => distApplyPadicMat (ec, mat, raw)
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
      (* Evaluate twisted restriction to (-a + p^powExp Z_p).
         The U_p^powExp eigenvalue on Phi^D is (chi_D(p) * alpha)^powExp, so we scale by
         chi_D(p)^powExp / alpha^powExp (at p = 2, powExp = 2 so chi_D(2)^2 = +1). *)
      fun evalBranch (eMod : IntInf.int, powExp : int, invPowAlpha : qp_ext, a : IntInf.int) : dist =
        if dTwist = i1 then
          let
            val pt = Rational.make (IntInf.~ a, eMod)
            val muRaw = evalOmsCached pt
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
                      val muRaw = evalOmsCached pt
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
                            Vector.tabulate (mLim, fn nIdx =>
                              let
                                fun sum rIdx sAcc =
                                  if rIdx > nIdx then sAcc
                                  else
                                    let
                                      val binP = Padic.fromInt (f, binomInf (nIdx, rIdx), wp)
                                      val coef = Padic.mul (f, binP, Array.sub (xPows, nIdx - rIdx))
                                    in
                                      sum (rIdx + 1) (extAdd (ec, sAcc, extScalePadic (ec, coef, Vector.sub (muRaw, rIdx))))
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
            val chiPow = if powExp mod 2 = 0 then 1 else kronecker (dTwist, p)
            val factor = if chiPow = 1 then invPowAlpha else extNeg (ec, invPowAlpha)
          in
            distScale (ec, factor, Array.vector acc)
          end

      val branches =
        if p = i2 then
          Vector.fromList [
            (i1, evalBranch (i4, 2, invAlpha2, i1)),
            (i3, evalBranch (i4, 2, invAlpha2, i3))
          ]
        else
          Vector.tabulate (pInt - 1, fn idx =>
            let val a = IntInf.fromInt (idx + 1) in
              (a, evalBranch (p, 1, invAlpha, a))
            end)
    in
      {
        ctx = ctx,
        ec = ec,
        alpha = #alpha phi,
        slope2 = #slope2 phi,
        convPrec = #convPrec phi,
        twistDisc = dTwist,
        branches = branches
      }
    end

  (* Compute L_p(f, omega^i, T) in Z_p[[T]] (using Q_p projection if supersingular) *)
  fun padicSeriesExt (pm : padic_moments, iComp : int) : qp_ext vector =
    let
      val ctx = #ctx pm
      val ec = #ec pm
      val f = #field ctx
      val p = #p ctx
      val wp = #workPrec ec
      val mLim = #mMoments ctx
      val rp = #relPrec ctx
      val numTerms = rp + 1
      val gamma = if p = i2 then IntInf.fromInt 5 else IntInf.+ (p, i1)
      val logGamma = Padic.log (f, Padic.fromInt (f, gamma, wp))
      val invLogGamma = Padic.inv (f, logGamma)
      val pZero = Padic.zero (f, wp)
      val pOne = Padic.fromInt (f, i1, wp)
      fun wMul (s1 : Padic.t array, s2 : Padic.t array) : Padic.t array =
        Array.tabulate (mLim, fn kIdx =>
          let
            fun sum j acc =
              if j > kIdx then acc
              else
                let val v1 = Array.sub (s1, j) and v2 = Array.sub (s2, kIdx - j) in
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
          (* Branch (a, distA) holds the (-a + pStep Z_p) branch, so Teichmuller weight is omega(-a). *)
          val omegaPow = Padic.pow (f, Padic.neg (f, omegaA), IntInf.fromInt iNorm)
          val pStep = if p = i2 then i4 else p
          val pOverA = Padic.divF (f, Padic.fromInt (f, pStep, wp), aP)
          val logA = Padic.log (f, aP)
          val uArr = Array.array (mLim, pZero)
          val () = Array.update (uArr, 0, Padic.mul (f, logA, invLogGamma))
          val () =
            let
              fun fillU (nIdx, powVal) =
                if nIdx >= mLim then ()
                else
                  let
                    val term = Padic.divF (f, powVal, Padic.fromInt (f, IntInf.fromInt nIdx, wp))
                    val signed = if (nIdx - 1) mod 2 = 1 then Padic.neg (f, term) else term
                  in
                    Array.update (uArr, nIdx, Padic.mul (f, signed, invLogGamma));
                    fillU (nIdx + 1, Padic.mul (f, powVal, pOverA))
                  end
            in
              fillU (1, pOverA)
            end
          val binomCur = Array.tabulate (mLim, fn kIdx => if kIdx = 0 then pOne else pZero)
          fun loopM (mIdx, curS) =
            if mIdx >= numTerms then ()
            else
              let
                fun integrate kIdx acc =
                  if kIdx >= mLim then acc
                  else
                    let val ck = Array.sub (curS, kIdx) and mk = Vector.sub (distA, kIdx) in
                      if Padic.isZero ck orelse extIsZero mk then integrate (kIdx + 1) acc
                      else integrate (kIdx + 1) (extAdd (ec, acc, extScalePadic (ec, ck, mk)))
                    end
                val contrib = extScalePadic (ec, omegaPow, integrate 0 (extZero ec))
                val () = Array.update (outCoeffs, mIdx, extAdd (ec, Array.sub (outCoeffs, mIdx), contrib))
              in
                if mIdx + 1 < numTerms then
                  let
                    val uMinusM = Array.tabulate (mLim, fn kIdx =>
                      if kIdx = 0 then Padic.sub (f, Array.sub (uArr, 0), Padic.fromInt (f, IntInf.fromInt mIdx, wp))
                      else Array.sub (uArr, kIdx))
                    val invM1 = Padic.inv (f, Padic.fromInt (f, IntInf.fromInt (mIdx + 1), wp))
                    val nextS = wMul (curS, uMinusM)
                    val () =
                      let fun sc kIdx = if kIdx >= mLim then () else (Array.update (nextS, kIdx, Padic.mul (f, Array.sub (nextS, kIdx), invM1)); sc (kIdx + 1))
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

  fun seriesCoeffTruncPrec (pm : padic_moments, minMomVal : int, mIdx : int) : int =
    let
      val ctx = #ctx pm
      val p = #p ctx
      val convBound = #convPrec pm - momLossFor (p, #slope2 pm) - vpFact (mIdx, p)
      val tail = seriesTailBound (p, #mMoments ctx, mIdx) + Int.min (0, minMomVal)
    in
      Int.min (convBound, tail)
    end

  fun padicSeries (pm : padic_moments, iComp : int) : Padic.t PowerSeries.ser =
    let
      val ctx = #ctx pm
      val f = #field ctx
      val rp = #relPrec ctx
      val vCtx = Padic.valuedFieldCtx (f, rp)
      val rCtx = #ring (#field vCtx)
      val coeffsExt = padicSeriesExt (pm, iComp)
      val minMomVal = branchesMinVal (#branches pm)
      val coeffs = Vector.mapi (fn (mIdx, v) =>
        let
          val absCap = seriesCoeffTruncPrec (pm, minMomVal, mIdx)
          val capped = Padic.add (f, extProj0 v, Padic.zero (f, absCap))
        in
          capRelPrec (f, capped, rp)
        end) coeffsExt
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
        val wp = #workPrec ec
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
          Array.tabulate (mLim, fn kIdx =>
            let
              fun sum j acc =
                if j > kIdx then acc
                else
                  let val v1 = Array.sub (s1, j) and v2 = Array.sub (s2, kIdx - j) in
                    if Padic.isZero v1 orelse Padic.isZero v2 then sum (j + 1) acc
                    else sum (j + 1) (Padic.add (f, acc, Padic.mul (f, v1, v2)))
                  end
            in
              sum 0 pZero
            end)
        fun wPow (s1 : Padic.t array, e : int) : Padic.t array =
          if e = 0 then Array.tabulate (mLim, fn kIdx => if kIdx = 0 then pOne else pZero)
          else if e = 1 then s1
          else
            let
              fun go (base, kExp, acc) =
                if kExp = 0 then acc
                else
                  let val acc' = if kExp mod 2 = 1 then wMul (acc, base) else acc
                  in go (wMul (base, base), kExp div 2, acc') end
            in
              go (s1, e, Array.tabulate (mLim, fn kIdx => if kIdx = 0 then pOne else pZero))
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
            val omegaPow = Padic.pow (f, Padic.neg (f, omegaA), IntInf.fromInt iComp)
            val pOverA = Padic.divF (f, Padic.fromInt (f, pStep, wp), aP)
            val logA = Padic.log (f, aP)
            val logArr = Array.array (mLim, pZero)
            val () = Array.update (logArr, 0, logA)
            val () =
              let
                fun fill (nIdx, powV) =
                  if nIdx >= mLim then ()
                  else
                    let
                      val term = Padic.divF (f, powV, Padic.fromInt (f, IntInf.fromInt nIdx, wp))
                      val signed = if (nIdx - 1) mod 2 = 1 then Padic.neg (f, term) else term
                    in
                      Array.update (logArr, nIdx, signed);
                      fill (nIdx + 1, Padic.mul (f, powV, pOverA))
                    end
              in
                fill (1, pOverA)
              end
            val brA = Padic.divF (f, aP, omegaA)
            val brAPowS = Padic.pow (f, brA, sInf)
            val powSeries = Array.array (mLim, pZero)
            val () =
              let
                fun fillS (nIdx, binomCur, pPow) =
                  if nIdx >= mLim then ()
                  else
                    (Array.update (powSeries, nIdx, Padic.mul (f, brAPowS, Padic.mul (f, binomCur, pPow)));
                     if nIdx + 1 < mLim then
                       let
                         val diffS = IntInf.- (sInf, IntInf.fromInt nIdx)
                       in
                         if diffS = i0 then ()
                         else
                           let
                             val nextBin = Padic.divF (f,
                               Padic.mul (f, binomCur, Padic.fromInt (f, diffS, wp)),
                               Padic.fromInt (f, IntInf.fromInt (nIdx + 1), wp))
                           in
                             fillS (nIdx + 1, nextBin, Padic.mul (f, pPow, pOverA))
                           end
                       end
                     else ())
              in
                fillS (0, pOne, pOne)
              end
            val integrand =
              if derivOrder = 0 then powSeries
              else wMul (wPow (logArr, derivOrder), powSeries)
            fun integrate kIdx acc =
              if kIdx >= mLim then acc
              else
                let val ck = Array.sub (integrand, kIdx) and mk = Vector.sub (distA, kIdx) in
                  if Padic.isZero ck orelse extIsZero mk then integrate (kIdx + 1) acc
                  else integrate (kIdx + 1) (extAdd (ec, acc, extScalePadic (ec, ck, mk)))
                end
            val contrib = extScalePadic (ec, omegaPow, integrate 0 (extZero ec))
          in
            Array.update (total, 0, extAdd (ec, Array.sub (total, 0), contrib))
          end) (#branches pm)
      in
        Array.sub (total, 0)
      end

  fun padicLValidPrec (pm : padic_moments, charOpt : int option, derivOrder : int) : int =
    let
      val ctx = #ctx pm
      val p = #p ctx
      val convBound = #convPrec pm - momLossFor (p, #slope2 pm)
      val sVal = case charOpt of NONE => 0 | SOME s => s
    in
      if derivOrder = 0 andalso sVal = 0 then convBound
      else
        let val minMomVal = branchesMinVal (#branches pm) in
          Int.min (convBound, lTailBound (p, #mMoments ctx) + Int.min (0, minMomVal))
        end
    end

  fun padicL (pm : padic_moments, charOpt : int option, derivOrder : int) : Padic.t =
    let
      val vExt = padicLExt (pm, charOpt, derivOrder)
      val ctx = #ctx pm
      val f = #field ctx
      val rp = #relPrec ctx
      val absCap = padicLValidPrec (pm, charOpt, derivOrder)
      val capped = Padic.add (f, extProj0 vExt, Padic.zero (f, absCap))
    in
      capRelPrec (f, capped, rp)
    end

  (* ---- Elliptic Curve p-adic L-functions, Lambda/Mu, and p-adic BSD ---- *)

  fun validateEllPadicArgs (oper : string, p : IntInf.int, relPrec : int, twistDiscOpt : IntInf.int option) : IntInf.int =
    let
      val dTwist = case twistDiscOpt of NONE => i1 | SOME d => d
      val dAbs = IntInf.abs dTwist
      val () =
        if not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, oper, "p must be prime")
        else if relPrec < 1 then
          MathError.raiseError (MathError.Precision, oper, "relPrec must be >= 1")
        else if dTwist = i0 orelse IntInf.mod (dTwist, p) = i0 then
          MathError.raiseError (MathError.Domain, oper, "twist discriminant cannot be divisible by p")
        else if IntInf.> (dAbs, maxTwistDiscBudget) then
          MathError.raiseError (MathError.Budget, oper, "twist discriminant exceeds budget")
        else if dTwist <> i1 andalso not (isFundamentalDisc dTwist) then
          MathError.raiseError (MathError.Domain, oper, "twist discriminant must be fundamental")
        else ()
    in
      dTwist
    end

  fun ellPadicMomentsInternal (e : Ell.curve_q, p : IntInf.int, relPrec : int, twistDiscOpt : IntInf.int option)
        : padic_moments * Ell.curve_q * IntInf.int =
    let
      val dTwist = validateEllPadicArgs ("ModSym.ellPadic", p, relPrec, twistDiscOpt)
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
    if derivOrder < 0 then
      MathError.raiseError (MathError.Domain, "ModSym.ellPadicL", "derivOrder must be >= 0")
    else
      let
        val (pm, _, _) = ellPadicMomentsInternal (e, p, relPrec, twistDiscOpt)
      in
        padicL (pm, NONE, derivOrder)
      end

  fun ellPadicLambdaMu (e : Ell.curve_q, p : IntInf.int, twistDiscOpt : IntInf.int option) : int * int =
    let
      val dTwist = validateEllPadicArgs ("ModSym.ellPadicLambdaMu", p, 8, twistDiscOpt)
      val (eMin, _) = Ell.minimalModel e
      val signNeed = if IntInf.< (dTwist, i0) then ~1 else 1
      val (mSpace, phiSym) = fromEll (eMin, signNeed)
      val dOpt = if dTwist = i1 then NONE else SOME dTwist
      fun solve (rp : int, triesLeft : int) : int * int =
        let
          val ctx = padicInit (mSpace, p, rp, NONE)
          val pm = padicMoments (ctx, phiSym, dOpt)
          val ec = #ec pm
          val () =
            if #isExt ec then
              MathError.raiseError (MathError.Domain, "ModSym.ellPadicLambdaMu",
                "classical Iwasawa (lambda, mu) invariants are undefined at supersingular primes")
            else ()
          val f = #field ctx
          val coeffsExt = padicSeriesExt (pm, 0)
          val minMomVal = branchesMinVal (#branches pm)
          val n = Vector.length coeffsExt
          val reliable = Vector.tabulate (n, fn i =>
            let
              val absCap = seriesCoeffTruncPrec (pm, minMomVal, i)
              val c = Padic.add (f, extProj0 (Vector.sub (coeffsExt, i)), Padic.zero (f, absCap))
            in
              if Padic.isZero c then NONE else SOME (Padic.valuation c)
            end)
          fun findMu (i, muOpt) =
            if i >= n then muOpt
            else
              case Vector.sub (reliable, i) of
                NONE => findMu (i + 1, muOpt)
              | SOME v =>
                  let val mu' = case muOpt of NONE => v | SOME m0 => Int.min (v, m0)
                  in findMu (i + 1, SOME mu') end
        in
          case findMu (0, NONE) of
            NONE =>
              if triesLeft > 0 then solve (rp + 5, triesLeft - 1)
              else
                MathError.raiseError (MathError.Precision, "ModSym.ellPadicLambdaMu",
                  "failed to locate non-vanishing Iwasawa series coefficient")
          | SOME mu =>
              let
                fun findLam i =
                  if i >= n then 0
                  else
                    case Vector.sub (reliable, i) of
                      SOME v => if v = mu then i else findLam (i + 1)
                    | NONE => findLam (i + 1)
                val lam = findLam 0
                val checkLimit = Int.min (n - 1, Int.max (lam, 2))
                fun needsMorePrec i =
                  if i > checkLimit then false
                  else if seriesCoeffTruncPrec (pm, minMomVal, i) <= mu then true
                  else needsMorePrec (i + 1)
              in
                if triesLeft > 0 andalso mu > 0 andalso needsMorePrec 0 then
                  solve (rp + 5, triesLeft - 1)
                else (lam, mu)
              end
        end
    in
      solve (if p = i2 then 6 else 5, 2)
    end

  (* Compute Tate parameter q_E in p Z_p from j(E) via series reversion of 1/j(q) *)
  fun computeTateQ (f : Padic.field, jRat : Rational.t, workPrec : int) : Padic.t =
    let
      val x0 = Padic.inv (f, Padic.fromRat (f, jRat, workPrec))
      val vX = Padic.valuation x0
      val () =
        if vX <= 0 then
          MathError.raiseError (MathError.Domain, "ModSym.computeTateQ",
            "expected negative j-invariant valuation for Tate curve")
        else ()
      val numTerms = (workPrec + vX - 1) div vX + 1
      val maxN = numTerms + 2
      val qField = RingCtx.ratFieldCtx
      val qRing = #ring qField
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
      val invJCore = PowerSeries.divF qField (eta24, e4Cube)
      val invJCoeffs = Vector.tabulate (maxN, fn n => PowerSeries.coeff qRing (invJCore, n))
      val invJSer = PowerSeries.fromCoeffs qRing {valuation = 1, coeffs = invJCoeffs}
      val qFromInvJ = PowerSeries.reverse qField invJSer
      fun evalSeries (kIdx, xPow, acc) =
        if kIdx > numTerms then acc
        else
          let
            val ck = PowerSeries.coeff qRing (qFromInvJ, kIdx)
            val ckP = Padic.fromRat (f, ck, workPrec)
            val term = Padic.mul (f, ckP, xPow)
          in
            evalSeries (kIdx + 1, Padic.mul (f, xPow, x0), Padic.add (f, acc, term))
          end
    in
      evalSeries (1, x0, Padic.zero (f, workPrec))
    end

  fun ellPadicBsd (e : Ell.curve_q, p : IntInf.int, relPrec : int, twistDiscOpt : IntInf.int option)
        : {rank : int, leadingTerm : Padic.t} =
    let
      val dTwist = validateEllPadicArgs ("ModSym.ellPadicBsd", p, relPrec, twistDiscOpt)
      val (eMin, _) = Ell.minimalModel e
      val condE = #conductor (Ell.globalRed eMin)
      val eTw = if dTwist = i1 then eMin else Ell.twist (eMin, dTwist)
      val (eTwMin, _) = Ell.minimalModel eTw
      (* Exact rational period ratio: Omega^+(E^D_min) * sqrt(|D|) / Omega^{sgn(D)}(E) *)
      val omegaRatio =
        if dTwist = i1 then r1
        else
          let
            val omPrec = 64
            val (omPlusE, omMinusE) = omegaPlusMinus (omPrec, eMin)
            val omE = if IntInf.< (dTwist, i0) then omMinusE else omPlusE
            val (omPlusTw, _) = omegaPlusMinus (omPrec, eTwMin)
            val sqrtD = RealBall.sqrt omPrec (RealBall.fromIntInf (IntInf.abs dTwist))
            val ratioBall = RealBall.divide omPrec (RealBall.mul omPrec (omPlusTw, sqrtD), omE)
            val approxRat = BallAnalysis.bestAppr (ratioBall, IntInf.fromInt 1000000)
          in
            if Rational.isZero approxRat then
              MathError.raiseError (MathError.Precision, "ModSym.ellPadicBsd",
                "failed to determine twisted period ratio")
            else approxRat
          end
      val grTw = Ell.globalRed eTwMin
      val nTw = #conductor grTw
      val wqTw = Ell.modelQ eTwMin
      val invTw = Ell.invariantsCtx RingCtx.ratFieldCtx wqTw
      val discTw = #disc invTw
      val cInf = if Rational.> (discTw, r0) then i2 else i1
      val tamTotal = IntInf.* (cInf, #tamagawaProd grTw)
      val torsCard = AbelianGroup.order (#group (Ell.torsQ eTwMin))
      val rAlg = Rational.* (Rational.make (tamTotal, IntInf.* (torsCard, torsCard)), omegaRatio)
      val signNeed = if IntInf.< (dTwist, i0) then ~1 else 1
      val (mSpace, phiSym) = fromEll (eMin, signNeed)
      val dOpt = if dTwist = i1 then NONE else SOME dTwist
      fun factInf 0 = i1 | factInf n = IntInf.* (IntInf.fromInt n, factInf (n - 1))
      fun attempt (reqPrec : int, allowRetry : bool) : {rank : int, leadingTerm : Padic.t} =
        let
          val ctx = padicInit (mSpace, p, reqPrec, NONE)
          val pm = padicMoments (ctx, phiSym, dOpt)
          val ec = #ec pm
          val f = #field ctx
          val rAlgExt = extFromRat (ec, rAlg)
          val (rankFound, lDeriv) =
            let
              fun findR r =
                if r > 12 then (r, extZero ec)
                else
                  let
                    val vRaw = padicLExt (pm, NONE, r)
                    val validPrec = padicLValidPrec (pm, NONE, r)
                    val v = extCapAbsPrec (ec, vRaw, validPrec)
                    val zeroThresh = Int.min (validPrec - 1, reqPrec + 2)
                  in
                    if not (extZeroMod (v, zeroThresh)) then (r, v)
                    else findR (r + 1)
                  end
            in
              findR 0
            end
        in
          if rankFound > 12 then
            if allowRetry then attempt (reqPrec + 8, false)
            else {rank = rankFound, leadingTerm = Padic.zero (f, relPrec)}
          else
            let
              val lOverFact = extDiv (ec, lDeriv, extFromInt (ec, factInf rankFound))
              val epFactor =
                if IntInf.mod (condE, p) <> i0 then
                  let
                    val chiP = extFromInt (ec, IntInf.fromInt (kronecker (dTwist, p)))
                    val oneMinus = extSub (ec, extFromInt (ec, i1), extDiv (ec, chiP, #alpha pm))
                  in
                    extMul (ec, oneMinus, oneMinus)
                  end
                else if IntInf.mod (nTw, IntInf.* (p, p)) <> i0 then
                  let
                    val apTw = Ell.ap (eTwMin, p)
                  in
                    if apTw = i1 then
                      let
                        val jTw = #j invTw
                        val vJ = case valRat (jTw, p) of SOME v => ~v | NONE => 1
                        val tatePrec = reqPrec + valInf (IntInf.fromInt (Int.max (1, vJ)), p) + 6
                        val qE = computeTateQ (f, jTw, tatePrec)
                        val ordQ = Padic.valuation qE
                        val logQ = Padic.log (f, qE)
                        val lInv = Padic.divF (f, logQ, Padic.fromInt (f, IntInf.fromInt ordQ, tatePrec))
                      in
                        if #isExt ec then Qp2 (lInv, Padic.zero (f, tatePrec)) else Qp1 lInv
                      end
                    else
                      extFromInt (ec, i2)
                  end
                else
                  extFromInt (ec, i1)
              val leadExt = extDiv (ec, lOverFact, extMul (ec, epFactor, rAlgExt))
              val leadRaw = extProj0 leadExt
              val validRel = if Padic.isZero leadRaw then 0 else Padic.relPrec leadRaw
            in
              if allowRetry andalso validRel < relPrec then
                attempt (reqPrec + Int.max (6, relPrec - validRel + 4), false)
              else
                {rank = rankFound, leadingTerm = capRelPrec (f, leadRaw, relPrec)}
            end
        end
    in
      attempt (relPrec + (if p = i2 then 3 else 1), true)
    end
end
