(* Algebraic number fields `K = Q[x]/(T(x))`: Round 2/4 maximal orders,
   discriminants, polynomial reduction (`polred*`), element arithmetic,
   prime-ideal reduction (`modpr`), polynomial factoring/roots over `K`,
   local Hilbert symbols, subfields, composita, and Galois conjugates.

   Implements: NF *)

structure Nf :> NF =
struct
  (* ---- Types ---- *)

  datatype elt = Elt of Rational.t vector

  type prime_ideal = {
    p : IntInf.int,
    gen : elt,
    e : int,
    f : int,
    antiUniformizer : elt
  }

  type modpr = {
    pr : prime_ideal,
    hnfPr : IntMat.t,
    freeCols : int vector,
    ff : FiniteField.field,
    fwdMat : IntInf.int vector vector,
    invMat : IntInf.int vector vector
  }

  type t = {
    pol : IntPoly.t,
    deg : int,
    r1 : int,
    r2 : int,
    fieldDisc : IntInf.int,
    index : IntInf.int,
    zk : RatPoly.t vector,
    zkDen : IntInf.int,
    zkMat : IntMat.t,
    zkInvNum : IntMat.t,
    zkInvDen : IntInf.int,
    mulTable : IntInf.int vector vector vector option,
    traceVec : IntInf.int vector,
    prec : int,
    roots : ComplexBall.t vector,
    t2 : BallLinAlg.real_mat,
    diffMat : IntMat.t,
    codiffMat : RatMat.t,
    uncertified : IntInf.int list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Column-convention adapters over row-convention Layer 1 linalg ---- *)

  fun colHnfModId (a : IntMat.t, d : IntInf.int) : IntMat.t =
    let
      val n = IntMat.rows a
      val m = IntMat.cols a
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        let
          val aRevT = IntMat.tabulate (m, n, fn (j, i) => IntMat.sub (a, n - 1 - i, j))
          val hRow = IntMat.hnfModId (aRevT, d)
        in
          IntMat.tabulate (n, n, fn (i, j) => IntMat.sub (hRow, n - 1 - j, n - 1 - i))
        end
    end

  fun rightKerMod (a : IntMat.t, d : IntInf.int) : IntMat.t =
    IntMat.transpose (MatCtx.kerMod (IntMat.transpose a, d))

  fun lllBallCols (prec : int) (opts : {delta : Rational.t}) (basisCols : BallLinAlg.real_mat) : IntMat.t =
    IntMat.transpose (Lattice.lllBall prec opts (BallLinAlg.realTranspose basisCols))

  (* ---- Integer & F_p helpers ---- *)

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

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

  fun lcmInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if a = zeroI orelse b = zeroI then zeroI
    else IntInf.* (IntInf.quot (IntInf.abs a, gcdInf (a, b)), IntInf.abs b)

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

  fun invModPrime (a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, p), p)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Nf.invModPrime",
          "element not invertible mod p")
      else IntInf.mod (u, p)
    end

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (exp, oneI) <> zeroI then IntInf.mod (IntInf.* (acc, base), m)
              else acc
            val base' = IntInf.mod (IntInf.* (base, base), m)
          in
            go (base', IntInf.~>> (exp, 0w1), acc')
          end
    in
      if m = oneI then zeroI else go (IntInf.mod (b, m), e, oneI)
    end

  fun vpInt (n : IntInf.int, p : IntInf.int) : int option =
    case MathBits.valuation (n, p) of
      NONE => NONE
    | SOME (v, _) => SOME v

  fun vpVal (n : IntInf.int, p : IntInf.int) : int =
    case MathBits.valuation (n, p) of
      NONE => 0
    | SOME (v, _) => v

  (* Incremental row-echelon matrix over F_p for n columns *)
  fun fpNullspaceFromRows (n : int, rows : IntInf.int array list, p : IntInf.int)
        : IntInf.int vector list =
    let
      val pivots : (int * IntInf.int array) option array = Array.array (n, NONE)
      fun insertRow (row : IntInf.int array) : unit =
        let
          fun loop c =
            if c >= n then ()
            else
              let
                val v = IntInf.mod (Array.sub (row, c), p)
              in
                Array.update (row, c, v);
                if v = zeroI then loop (c + 1)
                else
                  case Array.sub (pivots, c) of
                    SOME (_, pRow) =>
                      let
                        fun subCols j =
                          if j >= n then ()
                          else
                            let
                              val nj = IntInf.mod (IntInf.- (Array.sub (row, j),
                                        IntInf.* (v, Array.sub (pRow, j))), p)
                            in
                              Array.update (row, j, nj);
                              subCols (j + 1)
                            end
                      in
                        subCols c;
                        loop (c + 1)
                      end
                  | NONE =>
                      let
                        val inv = invModPrime (v, p)
                        fun normCols j =
                          if j >= n then ()
                          else
                            (Array.update (row, j, IntInf.mod (IntInf.* (Array.sub (row, j), inv), p));
                             normCols (j + 1))
                      in
                        normCols c;
                        Array.update (pivots, c, SOME (c, row))
                      end
              end
        in
          loop 0
        end
      val () = List.app insertRow rows
      (* Back-substitute pivots so RREF is reduced *)
      fun backSub c =
        if c < 0 then ()
        else
          let
            val () =
              case Array.sub (pivots, c) of
                NONE => ()
              | SOME (_, pRow) =>
                  let
                    fun elimUpper r =
                      if r >= c then ()
                      else
                        let
                          val () =
                            case Array.sub (pivots, r) of
                              NONE => ()
                            | SOME (_, rRow) =>
                                let
                                  val factor = Array.sub (rRow, c)
                                in
                                  if factor = zeroI then ()
                                  else
                                    let
                                      fun upd j =
                                        if j >= n then ()
                                        else
                                          (Array.update (rRow, j,
                                             IntInf.mod (IntInf.- (Array.sub (rRow, j),
                                               IntInf.* (factor, Array.sub (pRow, j))), p));
                                           upd (j + 1))
                                    in
                                      upd c
                                    end
                                end
                        in
                          elimUpper (r + 1)
                        end
                  in
                    elimUpper 0
                  end
          in
            backSub (c - 1)
          end
      val () = backSub (n - 1)
      fun collectFree (c, acc) =
        if c >= n then List.rev acc
        else
          case Array.sub (pivots, c) of
            SOME _ => collectFree (c + 1, acc)
          | NONE =>
              let
                val v = Vector.tabulate (n, fn i =>
                  if i = c then oneI
                  else
                    case Array.sub (pivots, i) of
                      NONE => zeroI
                    | SOME (_, pRow) =>
                        let val x = Array.sub (pRow, c) in
                          if x = zeroI then zeroI else IntInf.- (p, x)
                        end)
              in
                collectFree (c + 1, v :: acc)
              end
    in
      collectFree (0, [])
    end

  (* Solve A * x = b mod p; A is m x n, returns NONE if inconsistent, SOME (x0, ker) *)
  fun fpSolve (m : int, n : int, aRows : IntInf.int vector list, bVec : IntInf.int vector,
               p : IntInf.int) : (IntInf.int vector * IntInf.int vector list) option =
    let
      val aug = Array.fromList (ListPair.map (fn (r, bi) =>
        Array.tabulate (n + 1, fn j =>
          if j < n then IntInf.mod (Vector.sub (r, j), p)
          else IntInf.mod (bi, p))) (aRows, Vector.foldr (op ::) [] bVec))
      val pivRowOfCol = Array.array (n, ~1)
      fun gauss (r, c) =
        if r >= m orelse c >= n then r
        else
          let
            fun findPiv i =
              if i >= m then ~1
              else if IntInf.mod (Array.sub (Array.sub (aug, i), c), p) <> zeroI then i
              else findPiv (i + 1)
            val piv = findPiv r
          in
            if piv < 0 then gauss (r, c + 1)
            else
              let
                val tmp = Array.sub (aug, r)
                val () = Array.update (aug, r, Array.sub (aug, piv))
                val () = Array.update (aug, piv, tmp)
                val pRow = Array.sub (aug, r)
                val inv = invModPrime (Array.sub (pRow, c), p)
                fun scaleRow j =
                  if j > n then ()
                  else (Array.update (pRow, j, IntInf.mod (IntInf.* (Array.sub (pRow, j), inv), p));
                        scaleRow (j + 1))
                val () = scaleRow c
                fun elimOther i =
                  if i >= m then ()
                  else if i = r then elimOther (i + 1)
                  else
                    let
                      val oRow = Array.sub (aug, i)
                      val f = Array.sub (oRow, c)
                    in
                      if f <> zeroI then
                        let
                          fun upd j =
                            if j > n then ()
                            else
                              (Array.update (oRow, j,
                                 IntInf.mod (IntInf.- (Array.sub (oRow, j),
                                   IntInf.* (f, Array.sub (pRow, j))), p));
                               upd (j + 1))
                        in
                          upd c
                        end
                      else ();
                      elimOther (i + 1)
                    end
                val () = elimOther 0
              in
                Array.update (pivRowOfCol, c, r);
                gauss (r + 1, c + 1)
              end
          end
      val rank = gauss (0, 0)
      fun checkInconsistent i =
        if i >= m then false
        else if IntInf.mod (Array.sub (Array.sub (aug, i), n), p) <> zeroI then true
        else checkInconsistent (i + 1)
    in
      if checkInconsistent rank then NONE
      else
        let
          val x0 = Vector.tabulate (n, fn j =>
            let val pr = Array.sub (pivRowOfCol, j) in
              if pr < 0 then zeroI else Array.sub (Array.sub (aug, pr), n)
            end)
          fun collectKer (j, acc) =
            if j >= n then List.rev acc
            else if Array.sub (pivRowOfCol, j) >= 0 then collectKer (j + 1, acc)
            else
              let
                val kv = Vector.tabulate (n, fn i =>
                  if i = j then oneI
                  else
                    let val pr = Array.sub (pivRowOfCol, i) in
                      if pr < 0 then zeroI
                      else
                        let val x = Array.sub (Array.sub (aug, pr), j) in
                          if x = zeroI then zeroI else IntInf.- (p, x)
                        end
                    end)
              in
                collectKer (j + 1, kv :: acc)
              end
        in
          SOME (x0, collectKer (0, []))
        end
    end

  (* Matrix multiplication over F_p *)
  fun fpMatMul (a : IntInf.int array array, b : IntInf.int array array,
                n : int, p : IntInf.int) : IntInf.int array array =
    Array.tabulate (n, fn i =>
      Array.tabulate (n, fn j =>
        let
          fun loop (k, acc) =
            if k >= n then IntInf.mod (acc, p)
            else loop (k + 1, IntInf.+ (acc, IntInf.* (Array.sub (Array.sub (a, i), k),
                                                       Array.sub (Array.sub (b, k), j))))
        in
          loop (0, zeroI)
        end))

  fun fpMatPow (m : IntInf.int array array, exp : int, n : int, p : IntInf.int)
        : IntInf.int array array =
    let
      val id = Array.tabulate (n, fn i =>
        Array.tabulate (n, fn j => if i = j then oneI else zeroI))
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then fpMatMul (acc, base, n, p) else acc
          in
            if k = 1 then acc'
            else go (fpMatMul (base, base, n, p), k div 2, acc')
          end
    in
      go (m, exp, id)
    end

  (* ---- Polynomial & RatPoly helpers ---- *)

  fun intPolyModP (f : IntPoly.t, p : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.map (fn c => IntInf.mod (c, p)) (IntPoly.toCoeffs f))

  fun intPolyDivRemModP (a : IntPoly.t, b : IntPoly.t, p : IntInf.int)
        : IntPoly.t * IntPoly.t =
    let
      val a0 = intPolyModP (a, p)
      val b0 = intPolyModP (b, p)
      val db = IntPoly.degree b0
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "Nf.intPolyDivRemModP", "zero divisor mod p")
      else
        let
          val invLb = invModPrime (IntPoly.lead b0, p)
          val da = IntPoly.degree a0
          val rem = Array.tabulate (da + 1, fn i => IntPoly.coeff (a0, i))
          val qLen = if da >= db then da - db + 1 else 0
          val quot = Array.array (qLen, zeroI)
          fun step i =
            if i < db then ()
            else
              let
                val c = IntInf.mod (Array.sub (rem, i), p)
              in
                if c = zeroI then step (i - 1)
                else
                  let
                    val qk = IntInf.mod (IntInf.* (c, invLb), p)
                    val shift = i - db
                    fun subB j =
                      if j > db then ()
                      else
                        let
                          val old = Array.sub (rem, shift + j)
                          val subV = IntInf.* (qk, IntPoly.coeff (b0, j))
                        in
                          Array.update (rem, shift + j, IntInf.mod (IntInf.- (old, subV), p));
                          subB (j + 1)
                        end
                  in
                    Array.update (quot, shift, qk);
                    subB 0;
                    step (i - 1)
                  end
              end
          val () = step da
        in
          (IntPoly.fromCoeffs (Array.vector quot),
           intPolyModP (IntPoly.fromCoeffs (Array.vector rem), p))
        end
    end

  fun intPolyGcdModP (a : IntPoly.t, b : IntPoly.t, p : IntInf.int) : IntPoly.t =
    let
      fun makeMonic f =
        if IntPoly.isZero f then f
        else
          let val invL = invModPrime (IntPoly.lead f, p) in
            IntPoly.fromCoeffs (Vector.map (fn c => IntInf.mod (IntInf.* (c, invL), p))
                                  (IntPoly.toCoeffs f))
          end
      fun go (x, y) =
        if IntPoly.isZero y then makeMonic x
        else
          let val (_, r) = intPolyDivRemModP (x, y, p) in
            go (y, r)
          end
    in
      go (intPolyModP (a, p), intPolyModP (b, p))
    end

  (* Reduce IntPoly modulo monic IntPoly T *)
  fun intPolyRemMonic (a : IntPoly.t, t : IntPoly.t) : IntPoly.t =
    let
      val dt = IntPoly.degree t
      val da = IntPoly.degree a
    in
      if da < dt then a
      else
        let
          val rem = Array.tabulate (da + 1, fn i => IntPoly.coeff (a, i))
          fun step i =
            if i < dt then ()
            else
              let
                val c = Array.sub (rem, i)
              in
                if c = zeroI then step (i - 1)
                else
                  let
                    val shift = i - dt
                    fun subT j =
                      if j > dt then ()
                      else
                        (Array.update (rem, shift + j,
                           IntInf.- (Array.sub (rem, shift + j),
                                     IntInf.* (c, IntPoly.coeff (t, j))));
                         subT (j + 1))
                  in
                    subT 0;
                    step (i - 1)
                  end
              end
          val () = step da
        in
          IntPoly.fromCoeffs (Vector.tabulate (dt, fn i => Array.sub (rem, i)))
        end
    end

  fun ratPolyRem (a : RatPoly.t, t : RatPoly.t) : RatPoly.t =
    if RatPoly.degree a < RatPoly.degree t then a
    else #2 (RatPoly.divRem (a, t))

  fun normalizeMonicPoly (poly : IntPoly.t) : IntPoly.t * IntInf.int =
    let
      val d = IntPoly.degree poly
    in
      if d < 1 orelse IntPoly.isZero poly then
        MathError.raiseError (MathError.Domain, "Nf", "polynomial degree must be >= 1")
      else
        let
          val pp = IntPoly.primitivePart poly
          val lc = IntPoly.lead pp
        in
          if lc = oneI then (pp, oneI)
          else (IntPoly.toMonic pp, lc)
        end
    end

  fun unscaleBasisPoly (w : RatPoly.t, lc : IntInf.int) : RatPoly.t =
    if lc = oneI then w
    else
      let
        val cs = RatPoly.toCoeffs w
        val n = Vector.length cs
        val scaled = Vector.tabulate (n, fn k =>
          Rational.* (Vector.sub (cs, k), Rational.fromIntInf (powInf (lc, k))))
      in
        RatPoly.fromCoeffs scaled
      end

  (* ---- Dedekind Criterion & Zassenhaus Round 2 Maximal Order ---- *)

  (* Back-substitute upper-triangular H * c = target (exact integers) *)
  fun solveUpperTriInt (h : IntMat.t, target : IntInf.int array, n : int) : IntInf.int vector =
    let
      val c = Array.array (n, zeroI)
      fun loop j =
        if j < 0 then Array.vector c
        else
          let
            fun sumUpper (k, acc) =
              if k >= n then acc
              else sumUpper (k + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (h, j, k), Array.sub (c, k))))
            val rhs = IntInf.- (Array.sub (target, j), sumUpper (j + 1, zeroI))
            val diag = IntMat.sub (h, j, j)
            val q = IntInf.quot (rhs, diag)
          in
            Array.update (c, j, q);
            loop (j - 1)
          end
    in
      loop (n - 1)
    end

  (* Solve upper-triangular p * B^{-1} = B' (exact integer matrix) *)
  fun upperTriInvScaled (b : IntMat.t, p : IntInf.int, n : int) : IntMat.t =
    let
      val cols = Array.tabulate (n, fn colIdx =>
        let
          val rhs = Array.tabulate (n, fn i => if i = colIdx then p else zeroI)
        in
          solveUpperTriInt (b, rhs, n)
        end)
    in
      IntMat.tabulate (n, n, fn (i, j) => Vector.sub (Array.sub (cols, j), i))
    end

  (* Compute p-maximal order O_p = (1 / p^exp) * H for monic T in Z[x] *)
  fun pMaximalOrder (t : IntPoly.t, p : IntInf.int, valDiscT : int)
        : {den : IntInf.int, h : IntMat.t, pIdx : IntInf.int, valDiscP : int} =
    let
      val n = IntPoly.degree t
      (* Step A: Dedekind's criterion *)
      val (_, facModP) = PolyCtx.factorModPrime (p, t)
      fun prodModP (ps : IntPoly.t list) : IntPoly.t =
        List.foldl (fn (f, acc) => intPolyModP (IntPoly.mul (acc, f), p)) IntPoly.one ps
      val g = prodModP (List.map #1 facModP)
      val u = prodModP (List.map (fn (f, e) =>
        let
          fun pw (k, acc) =
            if k <= 0 then acc
            else pw (k - 1, intPolyModP (IntPoly.mul (acc, f), p))
        in
          pw (e - 1, IntPoly.one)
        end) facModP)
      val gu = IntPoly.mul (g, u)
      val diffT = IntPoly.sub (t, gu)
      val hPoly = IntPoly.fromCoeffs (Vector.map (fn c => IntInf.quot (c, p))
                                        (IntPoly.toCoeffs diffT))
      val dBar = intPolyGcdModP (intPolyModP (hPoly, p), intPolyGcdModP (g, u, p), p)
      val degD = IntPoly.degree dBar
    in
      if degD <= 0 then
        {den = oneI, h = IntMat.identity n, pIdx = oneI, valDiscP = valDiscT}
      else
        let
          val tModP = intPolyModP (t, p)
          val (uBar, _) = intPolyDivRemModP (tModP, dBar, p)
          (* Lift uBar to monic in Z[x] of degree m = n - degD *)
          val mDeg = n - degD
          val uCols = IntMat.tabulate (n, degD, fn (i, j) =>
            let val k = i - j in
              if k >= 0 andalso k <= mDeg then IntPoly.coeff (uBar, k) else zeroI
            end)
          val hInit = colHnfModId (uCols, p)
          val valInit = valDiscT - 2 * degD

          (* Compute smallest j with p^j >= n *)
          fun minFrobExp (q, j) =
            if IntInf.>= (q, IntInf.fromInt n) then j
            else minFrobExp (IntInf.* (q, p), j + 1)
          val frobJ = minFrobExp (p, 1)

          fun round2Loop (den : IntInf.int, h : IntMat.t, valDiscP : int) =
            if valDiscP < 2 then (den, h, valDiscP)
            else
              let
                (* Polynomial representation of col_a(H) in Z[x] *)
                val wPolys = Vector.tabulate (n, fn a =>
                  IntPoly.fromCoeffs (Vector.tabulate (n, fn i => IntMat.sub (h, i, a))))
                (* Multiplication table in O-coordinates: mulTab[a][b] = w_a * w_b in O *)
                val mulTab = Array.tabulate (n, fn a => Array.array (n, Vector.tabulate (n, fn _ => zeroI)))
                fun fillMul a =
                  if a >= n then ()
                  else
                    let
                      val wa = Vector.sub (wPolys, a)
                      fun fillB b =
                        if b >= n then ()
                        else
                          let
                            val wb = Vector.sub (wPolys, b)
                            val prodMod = intPolyRemMonic (IntPoly.mul (wa, wb), t)
                            val scaledArr = Array.tabulate (n, fn i =>
                              IntInf.quot (IntPoly.coeff (prodMod, i), den))
                            val coords = solveUpperTriInt (h, scaledArr, n)
                          in
                            Array.update (Array.sub (mulTab, a), b, coords);
                            if a <> b then Array.update (Array.sub (mulTab, b), a, coords) else ();
                            fillB (b + 1)
                          end
                    in
                      fillB a;
                      fillMul (a + 1)
                    end
                val () = fillMul 0

                fun mulOVecModP (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
                  let
                    val acc = Array.array (n, zeroI)
                    fun loopA a =
                      if a >= n then Vector.tabulate (n, fn i => IntInf.mod (Array.sub (acc, i), p))
                      else
                        let val ua = IntInf.mod (Vector.sub (u, a), p) in
                          if ua = zeroI then loopA (a + 1)
                          else
                            let
                              fun loopB b =
                                if b >= n then ()
                                else
                                  let val vb = IntInf.mod (Vector.sub (v, b), p) in
                                    if vb = zeroI then loopB (b + 1)
                                    else
                                      let
                                        val c = IntInf.mod (IntInf.* (ua, vb), p)
                                        val tv = Array.sub (Array.sub (mulTab, a), b)
                                        fun addI i =
                                          if i >= n then ()
                                          else
                                            (Array.update (acc, i,
                                               IntInf.+ (Array.sub (acc, i),
                                                 IntInf.* (c, Vector.sub (tv, i))));
                                             addI (i + 1))
                                      in
                                        addI 0;
                                        loopB (b + 1)
                                      end
                                  end
                            in
                              loopB 0;
                              loopA (a + 1)
                            end
                        end
                  in
                    loopA 0
                  end

                fun powOModP (base : IntInf.int vector, exp : IntInf.int) : IntInf.int vector =
                  let
                    val oneO = Vector.tabulate (n, fn i => if i = 0 then oneI else zeroI)
                    fun go (b, e, acc) =
                      if e <= zeroI then acc
                      else
                        let
                          val acc' =
                            if IntInf.andb (e, oneI) <> zeroI then mulOVecModP (acc, b)
                            else acc
                        in
                          if e = oneI then acc'
                          else go (mulOVecModP (b, b), IntInf.~>> (e, 0w1), acc')
                        end
                  in
                    go (base, exp, oneO)
                  end

                (* Frobenius matrix Phi: col a is w_a^p mod p *)
                val phiMat = Array.tabulate (n, fn _ => Array.array (n, zeroI))
                fun buildPhi a =
                  if a >= n then ()
                  else
                    let
                      val ea = Vector.tabulate (n, fn i => if i = a then oneI else zeroI)
                      val wp = powOModP (ea, p)
                      fun setRow i =
                        if i >= n then ()
                        else (Array.update (Array.sub (phiMat, i), a, Vector.sub (wp, i));
                              setRow (i + 1))
                    in
                      setRow 0;
                      buildPhi (a + 1)
                    end
                val () = buildPhi 0
                val phiJ = fpMatPow (phiMat, frobJ, n, p)
                val phiJRows = Array.foldr (op ::) [] phiJ
                val ipKer = fpNullspaceFromRows (n, phiJRows, p)
              in
                if List.null ipKer then (den, h, valDiscP)
                else
                  let
                    val kLen = List.length ipKer
                    val uMat = IntMat.tabulate (n, kLen, fn (i, j) =>
                      Vector.sub (List.nth (ipKer, j), i))
                    val bMat = colHnfModId (uMat, p)
                    val bPrime = upperTriInvScaled (bMat, p, n)

                    fun mulOVecExact (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
                      let
                        val acc = Array.array (n, zeroI)
                        fun loopA a =
                          if a >= n then Array.vector acc
                          else
                            let val ua = Vector.sub (u, a) in
                              if ua = zeroI then loopA (a + 1)
                              else
                                let
                                  fun loopB b =
                                    if b >= n then ()
                                    else
                                      let val vb = Vector.sub (v, b) in
                                        if vb = zeroI then loopB (b + 1)
                                        else
                                          let
                                            val c = IntInf.* (ua, vb)
                                            val tv = Array.sub (Array.sub (mulTab, a), b)
                                            fun addI i =
                                              if i >= n then ()
                                              else
                                                (Array.update (acc, i,
                                                   IntInf.+ (Array.sub (acc, i),
                                                     IntInf.* (c, Vector.sub (tv, i))));
                                                 addI (i + 1))
                                          in
                                            addI 0;
                                            loopB (b + 1)
                                          end
                                      end
                                in
                                  loopB 0;
                                  loopA (a + 1)
                                end
                            end
                      in
                        loopA 0
                      end

                    (* Build system rows: for each basis vec v_r of I_p and each j,
                       C_{i, j, r} = (B' * (w_j * v_r))_i / p mod p *)
                    fun buildEqRows (r, acc) =
                      if r >= n then acc
                      else
                        let
                          val vr = Vector.tabulate (n, fn i => IntMat.sub (bMat, i, r))
                          val cCols = Vector.tabulate (n, fn j =>
                            let
                              val wj = Vector.tabulate (n, fn i => if i = j then oneI else zeroI)
                              val prod = mulOVecExact (wj, vr)
                            in
                              Vector.tabulate (n, fn i =>
                                let
                                  fun dot k s =
                                    if k >= n then IntInf.mod (IntInf.quot (s, p), p)
                                    else dot (k + 1) (IntInf.+ (s, IntInf.* (IntMat.sub (bPrime, i, k),
                                                                             Vector.sub (prod, k))))
                                in
                                  dot 0 zeroI
                                end)
                            end)
                          fun collectI (i, acc2) =
                            if i >= n then acc2
                            else
                              let
                                val row = Array.tabulate (n, fn j => Vector.sub (Vector.sub (cCols, j), i))
                              in
                                collectI (i + 1, row :: acc2)
                              end
                        in
                          buildEqRows (r + 1, collectI (0, acc))
                        end
                    val eqRows = buildEqRows (0, [])
                    val yKer = fpNullspaceFromRows (n, eqRows, p)
                  in
                    if List.null yKer then (den, h, valDiscP)
                    else
                      let
                        val mLen = List.length yKer
                        val newDen = IntInf.* (den, p)
                        val yMat = IntMat.tabulate (n, mLen, fn (i, tIdx) =>
                          Vector.sub (List.nth (yKer, tIdx), i))
                        val hy = IntMat.mul (h, yMat)
                        val combined = IntMat.tabulate (n, n + mLen, fn (i, j) =>
                          if j < n then IntInf.* (p, IntMat.sub (h, i, j))
                          else IntMat.sub (hy, i, j - n))
                        val hNewRaw = colHnfModId (combined, newDen)
                        fun shrink (dCur, hCur) =
                          if dCur = oneI orelse IntInf.rem (dCur, p) <> zeroI then (dCur, hCur)
                          else
                            let
                              val allDiv =
                                let
                                  fun chk (i, j) =
                                    if i >= n then true
                                    else if j >= n then chk (i + 1, 0)
                                    else if IntInf.rem (IntMat.sub (hCur, i, j), p) = zeroI then chk (i, j + 1)
                                    else false
                                in
                                  chk (0, 0)
                                end
                            in
                              if allDiv then
                                shrink (IntInf.quot (dCur, p),
                                  IntMat.tabulate (n, n, fn (i, j) =>
                                    IntInf.quot (IntMat.sub (hCur, i, j), p)))
                              else (dCur, hCur)
                            end
                        val (dNext, hNext) = shrink (newDen, hNewRaw)
                      in
                        round2Loop (dNext, hNext, valDiscP - 2 * mLen)
                      end
                  end
              end

          val (finDen, finH, finVal) = round2Loop (p, hInit, valInit)
          fun prodDiag (i, acc) =
            if i >= n then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (finH, i, i)))
          val pIdx = IntInf.quot (powInf (finDen, n), prodDiag (0, oneI))
        in
          {den = finDen, h = finH, pIdx = pIdx, valDiscP = finVal}
        end
    end

  fun computeMaximalOrder (poly : IntPoly.t, maxPrimeOpt : IntInf.int option, proveAll : bool) =
    let
      val (t, lc) = normalizeMonicPoly poly
      val n = IntPoly.degree t
      val discT = IntPoly.disc t
      val () =
        if discT = zeroI then
          MathError.raiseError (MathError.Domain, "Nf.computeMaximalOrder",
            "polynomial must be squarefree")
        else ()
      val opts : FactorInt.opts = {
        prove = proveAll,
        trialLimit = maxPrimeOpt,
        extraPrimes = [],
        budget = MathBudget.default
      }
      val fac = FactorInt.factor opts discT
      val certLimit64 = powInf (twoI, 64)
      fun stepFactors ([], denAcc, hAcc, idxAcc, discFacAcc, uncertAcc) =
            (denAcc, hAcc, idxAcc, List.rev discFacAcc, List.rev uncertAcc)
        | stepFactors ((p, e) :: rest, denAcc, hAcc, idxAcc, discFacAcc, uncertAcc) =
            let
              val isP =
                if proveAll then Prime.isPrime p
                else Prime.isPseudoPrime p
            in
              if not isP then
                (* Composite unfactored cofactor *)
                stepFactors (rest, denAcc, hAcc, idxAcc, (p, e) :: discFacAcc, p :: uncertAcc)
              else
                let
                  val uncert' =
                    if not proveAll andalso #provenance fac <> MathError.Proven
                       andalso IntInf.>= (p, certLimit64) then
                      p :: uncertAcc
                    else uncertAcc
                in
                  if e < 2 then
                    stepFactors (rest, denAcc, hAcc, idxAcc, (p, e) :: discFacAcc, uncert')
                  else
                    let
                      val {den = dP, h = hP, pIdx, valDiscP} = pMaximalOrder (t, p, e)
                      val discFac' =
                        if valDiscP > 0 then (p, valDiscP) :: discFacAcc else discFacAcc
                    in
                      if dP = oneI then
                        stepFactors (rest, denAcc, hAcc, idxAcc, discFac', uncert')
                      else
                        let
                          val newDen = IntInf.* (denAcc, dP)
                          val combined = IntMat.tabulate (n, 2 * n, fn (i, j) =>
                            if j < n then IntInf.* (dP, IntMat.sub (hAcc, i, j))
                            else IntInf.* (denAcc, IntMat.sub (hP, i, j - n)))
                          val newH = colHnfModId (combined, newDen)
                        in
                          stepFactors (rest, newDen, newH, IntInf.* (idxAcc, pIdx), discFac', uncert')
                        end
                    end
                end
            end
      val (den, h, idx, discFacs, uncert) =
        stepFactors (#factors fac, oneI, IntMat.identity n, oneI, [], [])
      val dK = IntInf.quot (discT, IntInf.* (idx, idx))
      val discFactorization : FactorInt.factorization = {
        sign = #sign fac,
        factors = discFacs,
        provenance = if List.null uncert then MathError.Proven else MathError.Probable
      }
      val basisHnf = Vector.tabulate (n, fn j =>
        let
          val colPoly = RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
            Rational.make (IntMat.sub (h, i, j), den)))
        in
          unscaleBasisPoly (colPoly, lc)
        end)
    in
      {monicPol = t, lead = lc, den = den, h = h, index = idx, fieldDisc = dK,
       discFactors = discFactorization, zkHnf = basisHnf, uncertified = uncert}
    end

  fun basis {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} : RatPoly.t vector =
    #zkHnf (computeMaximalOrder (poly, maxPrimeOpt, false))

  fun disc {poly : IntPoly.t, maxPrimeOpt : IntInf.int option} : IntInf.int =
    #fieldDisc (computeMaximalOrder (poly, maxPrimeOpt, false))

  fun discFactors (poly : IntPoly.t) : IntInf.int * FactorInt.factorization =
    let
      val r = computeMaximalOrder (poly, NONE, false)
    in
      (#fieldDisc r, #discFactors r)
    end

  (* ---- Certified roots & T2 Minkowski matrix ---- *)

  fun computeRootsAndSign (t : IntPoly.t, initPrec : int)
        : int * int * int * ComplexBall.t vector =
    let
      val rt = RatPoly.fromIntPoly t
      val n = IntPoly.degree t
      val realCount = PolyFactor.sturmCount (rt, NONE)
      val r1 = realCount
      val r2 = (n - r1) div 2
      val maxPrec = Int.min (16384, Int.max (4096, initPrec * 4))
      fun tryPrec p =
        let
          val rRoots = PolyFactor.rootsReal p (rt, NONE)
          val cRoots = PolyFactor.rootsComplex (p + 32) rt
          val upper = List.mapPartial (fn (z, _) =>
            if RealBall.isPositive (ComplexBall.im z) then SOME z else NONE) cRoots
        in
          if List.length rRoots = r1 andalso List.length upper = r2 then
            let
              val realVecs = List.map (fn (r, _) => ComplexBall.fromRealBall r) rRoots
            in
              (p, r1, r2, Vector.fromList (realVecs @ upper))
            end
          else if p >= maxPrec then
            MathError.raiseError (MathError.Precision, "Nf.init",
              "failed to separate real/complex roots")
          else
            tryPrec (p * 2)
        end
    in
      tryPrec (Int.max (initPrec, 64))
    end

  fun evalRatPolyComplex (prec : int, p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
    let
      val d = RatPoly.degree p
      fun horner (k, acc) =
        if k < 0 then acc
        else
          let
            val ck = ComplexBall.fromRational prec (RatPoly.coeff (p, k))
          in
            horner (k - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ck))
          end
    in
      if d < 0 then ComplexBall.zero else horner (d, ComplexBall.zero)
    end

  fun computeMinkowskiAndT2 (prec : int, r1 : int, r2 : int,
                            roots : ComplexBall.t vector, zk : RatPoly.t vector)
        : BallLinAlg.real_mat * BallLinAlg.real_mat =
    let
      val n = Vector.length zk
      val sqrt2 = RealBall.sqrt prec (RealBall.fromInt 2)
      val embeds = Vector.tabulate (n, fn j =>
        let val wj = Vector.sub (zk, j) in
          Vector.tabulate (r1 + r2, fn i =>
            evalRatPolyComplex (prec, wj, Vector.sub (roots, i)))
        end)
      val minkRows = Vector.tabulate (n, fn row =>
        Vector.tabulate (n, fn col =>
          let val embCol = Vector.sub (embeds, col) in
            if row < r1 then
              ComplexBall.re (Vector.sub (embCol, row))
            else
              let
                val pairIdx = (row - r1) div 2
                val z = Vector.sub (embCol, r1 + pairIdx)
              in
                if (row - r1) mod 2 = 0 then
                  RealBall.mul prec (sqrt2, ComplexBall.re z)
                else
                  RealBall.mul prec (sqrt2, ComplexBall.im z)
              end
          end))
      val minkMat = BallLinAlg.realFromRows minkRows
      val t2Mat = BallLinAlg.realMul prec (BallLinAlg.realTranspose minkMat, minkMat)
    in
      (minkMat, t2Mat)
    end

  (* ---- Build Nf.t from monic T and HNF basis ---- *)

  fun buildNfFromHnf (t : IntPoly.t, den : IntInf.int, h : IntMat.t,
                      idx : IntInf.int, dK : IntInf.int,
                      uncert : IntInf.int list, reqPrec : int) : t =
    let
      val n = IntPoly.degree t
      val (prec, r1, r2, rootsVec) = computeRootsAndSign (t, reqPrec)
      val zkHnf = Vector.tabulate (n, fn j =>
        RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
          Rational.make (IntMat.sub (h, i, j), den))))
      val (minkHnf, _) = computeMinkowskiAndT2 (prec, r1, r2, rootsVec, zkHnf)
      (* LLL-reduce w_1..w_{n-1} projected orthogonal to w_0 = 1 *)
      val (zkRed, denRed, matRed) =
        if n <= 1 then (zkHnf, den, h)
        else
          let
            val m0NormSq =
              let
                fun loop (i, acc) =
                  if i >= n then acc
                  else
                    let val v = BallLinAlg.realSub (minkHnf, i, 0) in
                      loop (i + 1, RealBall.add prec (acc, RealBall.sqr prec v))
                    end
              in
                loop (0, RealBall.zero)
              end
            val projCols = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
              Vector.tabulate (n - 1, fn j =>
                let
                  val colJ = j + 1
                  fun dot0 (r, acc) =
                    if r >= n then acc
                    else
                      dot0 (r + 1, RealBall.add prec (acc,
                        RealBall.mul prec (BallLinAlg.realSub (minkHnf, r, 0),
                                           BallLinAlg.realSub (minkHnf, r, colJ))))
                  val alpha = RealBall.divide prec (dot0 (0, RealBall.zero), m0NormSq)
                  val mij = BallLinAlg.realSub (minkHnf, i, colJ)
                  val mi0 = BallLinAlg.realSub (minkHnf, i, 0)
                in
                  RealBall.sub prec (mij, RealBall.mul prec (alpha, mi0))
                end)))
            val uSub = lllBallCols prec {delta = Rational.make (IntInf.fromInt 99, oneI * IntInf.fromInt 100)} projCols
            (* Apply uSub to columns 1..n-1 of h *)
            val hSub = IntMat.tabulate (n, n - 1, fn (i, j) => IntMat.sub (h, i, j + 1))
            val hNewSub = IntMat.mul (hSub, uSub)
            (* Size-reduce columns 1..n-1 against w_0 = 1 using exact traces *)
            val newton = IntPoly.newtonSym (t, n - 1)
            fun polyTraceInt (pCols : IntInf.int vector) : IntInf.int =
              let
                fun loop (i, acc) =
                  if i >= n then acc
                  else loop (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (pCols, i),
                                                             Vector.sub (newton, i))))
              in
                loop (0, zeroI)
              end
            val nInf = IntInf.fromInt n
            val denN = IntInf.* (den, nInf)
            val matFinal = IntMat.tabulate (n, n, fn (i, j) =>
              if j = 0 then IntMat.sub (h, i, 0)
              else IntMat.sub (hNewSub, i, j - 1))
            val shiftQs = Vector.tabulate (n, fn j =>
              if j = 0 then zeroI
              else
                let
                  val colJ = Vector.tabulate (n, fn i => IntMat.sub (matFinal, i, j))
                  val trNum = polyTraceInt colJ
                  (* round(trNum / (den * n)) *)
                  val absTr = IntInf.abs trNum
                  val qAbs = IntInf.quot (IntInf.+ (IntInf.* (twoI, absTr), denN),
                                          IntInf.* (twoI, denN))
                in
                  if IntInf.< (trNum, zeroI) then IntInf.~ qAbs else qAbs
                end)
            val matShifted = IntMat.tabulate (n, n, fn (i, j) =>
              if j = 0 then IntMat.sub (matFinal, i, 0)
              else if i = 0 then IntInf.- (IntMat.sub (matFinal, 0, j),
                                           IntInf.* (Vector.sub (shiftQs, j), den))
              else IntMat.sub (matFinal, i, j))
            val zkS = Vector.tabulate (n, fn j =>
              RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
                Rational.make (IntMat.sub (matShifted, i, j), den))))
          in
            (zkS, den, matShifted)
          end
      (* Compute inverse of (1/denRed) * matRed: zkInvNum / zkInvDen *)
      val matRedRat = RatMat.scale (Rational.make (oneI, denRed), RatMat.fromIntMat matRed)
      val invMatRat =
        case RatMat.invOpt matRedRat of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "Nf.init", "singular integral basis")
      val (zkInvNum, zkInvDen) = RatMat.clearDenom invMatRat
      (* Precompute trace vector & multiplication table *)
      val newton = IntPoly.newtonSym (t, n - 1)
      val traceVec = Vector.tabulate (n, fn j =>
        let
          fun loop (i, acc) =
            if i >= n then IntInf.quot (acc, denRed)
            else loop (i + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (matRed, i, j),
                                                       Vector.sub (newton, i))))
        in
          loop (0, zeroI)
        end)
      fun polyToBasisVec (p : RatPoly.t) : Rational.t vector =
        let
          val pMod = ratPolyRem (p, RatPoly.fromIntPoly t)
          val v = Vector.tabulate (n, fn i => RatPoly.coeff (pMod, i))
        in
          Vector.tabulate (n, fn i =>
            let
              fun dot (j, acc) =
                if j >= n then Rational./ (acc, Rational.fromIntInf zkInvDen)
                else dot (j + 1, Rational.+ (acc, Rational.* (
                  Rational.fromIntInf (IntMat.sub (zkInvNum, i, j)),
                  Vector.sub (v, j))))
            in
              dot (0, Rational.zero)
            end)
        end
      val mulTableOpt =
        if n <= 48 then
          let
            val arr = Array.tabulate (n, fn _ => Array.array (n, Vector.tabulate (n, fn _ => zeroI)))
            fun fillI i =
              if i >= n then ()
              else
                let
                  val wi = Vector.sub (zkRed, i)
                  fun fillJ j =
                    if j >= n then ()
                    else
                      let
                        val wj = Vector.sub (zkRed, j)
                        val coords = polyToBasisVec (RatPoly.mul (wi, wj))
                        val intCoords = Vector.map Rational.num coords
                      in
                        Array.update (Array.sub (arr, i), j, intCoords);
                        if i <> j then Array.update (Array.sub (arr, j), i, intCoords) else ();
                        fillJ (j + 1)
                      end
                in
                  fillJ i;
                  fillI (i + 1)
                end
            val () = fillI 0
          in
            SOME (Vector.tabulate (n, fn i => Vector.tabulate (n, fn j =>
              Array.sub (Array.sub (arr, i), j))))
          end
        else NONE
      val (_, t2Mat) = computeMinkowskiAndT2 (prec, r1, r2, rootsVec, zkRed)
      (* Trace Gram matrix G_{i,j} = Tr(w_i * w_j) for diff / codiff *)
      fun mulBasisVecInt (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
        case mulTableOpt of
          SOME tab =>
            let val acc = Array.array (n, zeroI) in
              let
                fun li i =
                  if i >= n then Array.vector acc
                  else
                    let val ai = Vector.sub (a, i) in
                      if ai = zeroI then li (i + 1)
                      else
                        let
                          val rowI = Vector.sub (tab, i)
                          fun lj j =
                            if j >= n then ()
                            else
                              let val bj = Vector.sub (b, j) in
                                if bj = zeroI then lj (j + 1)
                                else
                                  let
                                    val c = IntInf.* (ai, bj)
                                    val tv = Vector.sub (rowI, j)
                                    fun lk k =
                                      if k >= n then ()
                                      else (Array.update (acc, k, IntInf.+ (Array.sub (acc, k),
                                              IntInf.* (c, Vector.sub (tv, k))));
                                            lk (k + 1))
                                  in
                                    lk 0;
                                    lj (j + 1)
                                  end
                              end
                        in
                          lj 0;
                          li (i + 1)
                        end
                    end
              in
                li 0
              end
            end
        | NONE =>
            let
              fun toPoly (v : IntInf.int vector) : RatPoly.t =
                let
                  fun sumK (k, acc) =
                    if k >= n then acc
                    else sumK (k + 1, RatPoly.add (acc,
                      RatPoly.scale (Rational.fromIntInf (Vector.sub (v, k)), Vector.sub (zkRed, k))))
                in
                  sumK (0, RatPoly.zero)
                end
            in
              Vector.map Rational.num (polyToBasisVec (RatPoly.mul (toPoly a, toPoly b)))
            end
      fun basisTraceInt (v : IntInf.int vector) : IntInf.int =
        let
          fun loop (i, acc) =
            if i >= n then acc
            else loop (i + 1, IntInf.+ (acc, IntInf.* (Vector.sub (v, i), Vector.sub (traceVec, i))))
        in
          loop (0, zeroI)
        end
      val gMat = IntMat.tabulate (n, n, fn (i, j) =>
        let
          val ei = Vector.tabulate (n, fn k => if k = i then oneI else zeroI)
          val ej = Vector.tabulate (n, fn k => if k = j then oneI else zeroI)
        in
          basisTraceInt (mulBasisVecInt (ei, ej))
        end)
      val gInvRat =
        case RatMat.invOpt (RatMat.fromIntMat gMat) of
          SOME m => m
        | NONE => MathError.raiseError (MathError.Singular, "Nf.init", "singular trace matrix")
      val (gInvNum, gInvDen) = RatMat.clearDenom gInvRat
      val codiffHnfInt = IntMat.colHnf gInvNum
      val codiffMat = RatMat.scale (Rational.make (oneI, gInvDen), RatMat.fromIntMat codiffHnfInt)
      (* diff D_K = { x in O_K : x * codiff_col_r in O_K for all r } *)
      val mulCodiffRows =
        let
          fun buildR r =
            let
              val cr = Vector.tabulate (n, fn i => IntMat.sub (codiffHnfInt, i, r))
            in
              IntMat.tabulate (n, n, fn (row, j) =>
                let
                  val ej = Vector.tabulate (n, fn i => if i = j then oneI else zeroI)
                  val prod = mulBasisVecInt (ej, cr)
                in
                  Vector.sub (prod, row)
                end)
            end
          val blocks = Vector.tabulate (n, fn r => Vector.tabulate (1, fn _ => buildR r))
        in
          IntMat.concatBlocks blocks
        end
      val diffRaw =
        if gInvDen = oneI then IntMat.identity n
        else colHnfModId (rightKerMod (mulCodiffRows, gInvDen), gInvDen)
    in
      {
        pol = t,
        deg = n,
        r1 = r1,
        r2 = r2,
        fieldDisc = dK,
        index = idx,
        zk = zkRed,
        zkDen = denRed,
        zkMat = matRed,
        zkInvNum = zkInvNum,
        zkInvDen = zkInvDen,
        mulTable = mulTableOpt,
        traceVec = traceVec,
        prec = prec,
        roots = rootsVec,
        t2 = t2Mat,
        diffMat = diffRaw,
        codiffMat = codiffMat,
        uncertified = uncert
      }
    end

  fun init {poly : IntPoly.t, prec : int, partialMaxOrder : bool} : t =
    let
      val pp = if IntPoly.isZero poly then poly else IntPoly.primitivePart poly
      val () =
        if IntPoly.degree pp < 1 orelse IntPoly.isZero pp then
          MathError.raiseError (MathError.NotIrreducible, "Nf.init",
            "defining polynomial must have degree >= 1")
        else if not (PolyFactor.isIrreducibleInt pp) then
          MathError.raiseError (MathError.NotIrreducible, "Nf.init",
            "defining polynomial is reducible over Q")
        else ()
      val maxPOpt = if partialMaxOrder then SOME (IntInf.fromInt 100000) else NONE
      val res = computeMaximalOrder (poly, maxPOpt, not partialMaxOrder)
    in
      buildNfFromHnf (#monicPol res, #den res, #h res, #index res,
                      #fieldDisc res, #uncertified res, prec)
    end

  fun certify (k : t) : IntInf.int list =
    List.filter (fn p => not (Prime.isPrime p)) (#uncertified k)

  fun newPrec (k : t, reqPrec : int) : t =
    let
      val (prec, r1, r2, rootsVec) = computeRootsAndSign (#pol k, reqPrec)
      val (_, t2Mat) = computeMinkowskiAndT2 (prec, r1, r2, rootsVec, #zk k)
    in
      {
        pol = #pol k,
        deg = #deg k,
        r1 = r1,
        r2 = r2,
        fieldDisc = #fieldDisc k,
        index = #index k,
        zk = #zk k,
        zkDen = #zkDen k,
        zkMat = #zkMat k,
        zkInvNum = #zkInvNum k,
        zkInvDen = #zkInvDen k,
        mulTable = #mulTable k,
        traceVec = #traceVec k,
        prec = prec,
        roots = rootsVec,
        t2 = t2Mat,
        diffMat = #diffMat k,
        codiffMat = #codiffMat k,
        uncertified = #uncertified k
      }
    end

  fun pol (k : t) : IntPoly.t = #pol k
  fun degree (k : t) : int = #deg k
  fun sign (k : t) : int * int = (#r1 k, #r2 k)
  fun fieldDisc (k : t) : IntInf.int = #fieldDisc k
  fun index (k : t) : IntInf.int = #index k
  fun zk (k : t) : RatPoly.t vector = #zk k
  fun roots (k : t) : ComplexBall.t vector = #roots k
  fun t2Matrix (k : t) : BallLinAlg.real_mat = #t2 k
  fun diff (k : t) : IntMat.t = #diffMat k
  fun codiff (k : t) : RatMat.t = #codiffMat k

  (* ---- Element conversions & arithmetic ---- *)

  fun fromCoords (cs : Rational.t vector) : elt = Elt cs
  fun toCoords (Elt cs : elt) : Rational.t vector = cs

  fun zero (k : t) : elt =
    Elt (Vector.tabulate (#deg k, fn _ => Rational.zero))

  fun one (k : t) : elt =
    Elt (Vector.tabulate (#deg k, fn i => if i = 0 then Rational.one else Rational.zero))

  fun fromRationalElt (k : t, q : Rational.t) : elt =
    Elt (Vector.tabulate (#deg k, fn i => if i = 0 then q else Rational.zero))

  fun fromIntElt (k : t, n : IntInf.int) : elt =
    fromRationalElt (k, Rational.fromIntInf n)

  fun isZeroElt (Elt cs : elt) : bool = Vector.all Rational.isZero cs

  fun algToBasis (k : t, p : RatPoly.t) : elt =
    let
      val n = #deg k
      val pMod = ratPolyRem (p, RatPoly.fromIntPoly (#pol k))
      val invDen = Rational.make (oneI, #zkInvDen k)
      val m = #zkInvNum k
    in
      Elt (Vector.tabulate (n, fn i =>
        let
          fun dot (j, acc) =
            if j >= n then Rational.* (acc, invDen)
            else dot (j + 1, Rational.+ (acc,
              Rational.* (Rational.fromIntInf (IntMat.sub (m, i, j)),
                          RatPoly.coeff (pMod, j))))
        in
          dot (0, Rational.zero)
        end))
    end

  fun basisToAlg (k : t, Elt cs : elt) : RatPoly.t =
    let
      val n = #deg k
      val () =
        if Vector.length cs <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Nf.basisToAlg",
            "element vector length does not match field degree")
        else ()
      val wVec = #zk k
      fun sum (j, acc) =
        if j >= n then acc
        else
          let val cj = Vector.sub (cs, j) in
            if Rational.isZero cj then sum (j + 1, acc)
            else sum (j + 1, RatPoly.add (acc, RatPoly.scale (cj, Vector.sub (wVec, j))))
          end
    in
      sum (0, RatPoly.zero)
    end

  fun matAlgToBasis (k : t, m : RatPoly.t vector vector) : elt vector vector =
    Vector.map (Vector.map (fn p => algToBasis (k, p))) m

  fun matBasisToAlg (k : t, m : elt vector vector) : RatPoly.t vector vector =
    Vector.map (Vector.map (fn x => basisToAlg (k, x))) m

  fun eltAdd (k : t, Elt a : elt, Elt b : elt) : elt =
    let
      val n = #deg k
    in
      if Vector.length a <> n orelse Vector.length b <> n then
        MathError.raiseError (MathError.DimensionMismatch, "Nf.eltAdd", "element length mismatch")
      else
        Elt (Vector.tabulate (n, fn i => Rational.+ (Vector.sub (a, i), Vector.sub (b, i))))
    end

  fun eltSub (k : t, Elt a : elt, Elt b : elt) : elt =
    let
      val n = #deg k
    in
      if Vector.length a <> n orelse Vector.length b <> n then
        MathError.raiseError (MathError.DimensionMismatch, "Nf.eltSub", "element length mismatch")
      else
        Elt (Vector.tabulate (n, fn i => Rational.- (Vector.sub (a, i), Vector.sub (b, i))))
    end

  fun eltNeg (k : t, Elt a : elt) : elt =
    if Vector.length a <> #deg k then
      MathError.raiseError (MathError.DimensionMismatch, "Nf.eltNeg", "element length mismatch")
    else
      Elt (Vector.map Rational.~ a)

  fun clearEltDenom (Elt cs : elt) : IntInf.int vector * IntInf.int =
    let
      val den = Vector.foldl (fn (c, acc) => lcmInf (acc, Rational.den c)) oneI cs
      val nums = Vector.map (fn c =>
        IntInf.* (Rational.num c, IntInf.quot (den, Rational.den c))) cs
    in
      (nums, den)
    end

  fun eltMul (k : t, a as Elt av : elt, b as Elt bv : elt) : elt =
    let
      val n = #deg k
      val () =
        if Vector.length av <> n orelse Vector.length bv <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Nf.eltMul", "element length mismatch")
        else ()
    in
      case #mulTable k of
        SOME tab =>
          let
            val (an, da) = clearEltDenom a
            val (bn, db) = clearEltDenom b
            val den = IntInf.* (da, db)
            val acc = Array.array (n, zeroI)
            fun li i =
              if i >= n then Elt (Vector.tabulate (n, fn m => Rational.make (Array.sub (acc, m), den)))
              else
                let val ai = Vector.sub (an, i) in
                  if ai = zeroI then li (i + 1)
                  else
                    let
                      val rowI = Vector.sub (tab, i)
                      fun lj j =
                        if j >= n then ()
                        else
                          let val bj = Vector.sub (bn, j) in
                            if bj = zeroI then lj (j + 1)
                            else
                              let
                                val c = IntInf.* (ai, bj)
                                val tv = Vector.sub (rowI, j)
                                fun lk m =
                                  if m >= n then ()
                                  else (Array.update (acc, m, IntInf.+ (Array.sub (acc, m),
                                          IntInf.* (c, Vector.sub (tv, m))));
                                        lk (m + 1))
                              in
                                lk 0;
                                lj (j + 1)
                              end
                          end
                    in
                      lj 0;
                      li (i + 1)
                    end
                end
          in
            li 0
          end
      | NONE =>
          algToBasis (k, RatPoly.mul (basisToAlg (k, a), basisToAlg (k, b)))
    end

  fun eltInv (k : t, b : elt) : elt =
    if isZeroElt b then
      MathError.raiseError (MathError.DivByZero, "Nf.eltDiv", "division by zero in number field")
    else
      let
        val bp = basisToAlg (k, b)
        val tp = RatPoly.fromIntPoly (#pol k)
        val {g, u, ...} = RatPoly.gcdExt (bp, tp)
        val g0 = RatPoly.coeff (g, 0)
      in
        algToBasis (k, RatPoly.scale (Rational.inv g0, u))
      end

  fun eltDiv (k : t, a : elt, b : elt) : elt =
    eltMul (k, a, eltInv (k, b))

  fun eltPow (k : t, a : elt, e : IntInf.int) : elt =
    let
      fun go (base, exp, acc) =
        if exp <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (exp, oneI) <> zeroI then eltMul (k, acc, base)
              else acc
          in
            if exp = oneI then acc'
            else go (eltMul (k, base, base), IntInf.~>> (exp, 0w1), acc')
          end
    in
      if e = zeroI then one k
      else if isZeroElt a then
        if IntInf.< (e, zeroI) then
          MathError.raiseError (MathError.DivByZero, "Nf.eltPow", "negative power of zero element")
        else zero k
      else if a = one k then one k
      else if a = eltNeg (k, one k) then
        if IntInf.rem (e, twoI) = zeroI then one k else a
      else if IntInf.< (e, zeroI) then go (eltInv (k, a), IntInf.~ e, one k)
      else go (a, e, one k)
    end

  fun eltDivRem (k : t, a : elt, b : elt) : elt * elt =
    let
      val Elt qRat = eltDiv (k, a, b)
      val q = Elt (Vector.map (fn c => Rational.fromIntInf (Rational.round c)) qRat)
      val r = eltSub (k, a, eltMul (k, q, b))
    in
      (q, r)
    end

  fun eltReduce (k : t, Elt a : elt, idealHnf : IntMat.t) : elt =
    let
      val n = #deg k
      val () =
        if Vector.length a <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Nf.eltReduce",
            "element vector length does not match field degree")
        else if IntMat.rows idealHnf <> n orelse IntMat.cols idealHnf <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Nf.eltReduce",
            "ideal HNF matrix must be n x n")
        else ()
      val h =
        let
          fun isUpperPos j =
            if j >= n then true
            else if IntInf.<= (IntMat.sub (idealHnf, j, j), zeroI) then false
            else
              let
                fun below i =
                  if i >= n then true
                  else if IntMat.sub (idealHnf, i, j) <> zeroI then false
                  else below (i + 1)
              in
                below (j + 1) andalso isUpperPos (j + 1)
              end
        in
          if isUpperPos 0 then idealHnf else IntMat.colHnf idealHnf
        end
      val () =
        if IntMat.rows h <> n orelse IntMat.cols h <> n then
          MathError.raiseError (MathError.Singular, "Nf.eltReduce",
            "ideal HNF matrix must have full rank")
        else ()
      val arr = Array.tabulate (n, fn i => Vector.sub (a, i))
      fun step j =
        if j < 0 then Elt (Array.vector arr)
        else
          let
            val diag = IntMat.sub (h, j, j)
          in
            if diag = zeroI then step (j - 1)
            else
              let
                val q = Rational.floor (Rational./ (Array.sub (arr, j), Rational.fromIntInf diag))
                val qRat = Rational.fromIntInf q
                fun subCol i =
                  if i > j then ()
                  else
                    (Array.update (arr, i,
                       Rational.- (Array.sub (arr, i),
                         Rational.* (qRat, Rational.fromIntInf (IntMat.sub (h, i, j)))));
                     subCol (i + 1))
              in
                if q <> zeroI then subCol 0 else ();
                step (j - 1)
              end
          end
    in
      step (n - 1)
    end

  fun mulMatrixInt (k : t, an : IntInf.int vector) : IntMat.t =
    let
      val n = #deg k
      val eBasis = Vector.tabulate (n, fn j =>
        Elt (Vector.tabulate (n, fn i => if i = j then Rational.one else Rational.zero)))
      val aElt = Elt (Vector.map Rational.fromIntInf an)
      val cols = Vector.tabulate (n, fn j =>
        let val Elt p = eltMul (k, aElt, Vector.sub (eBasis, j)) in
          Vector.map Rational.num p
        end)
    in
      IntMat.tabulate (n, n, fn (i, j) => Vector.sub (Vector.sub (cols, j), i))
    end

  fun mulMatrixRat (k : t, a : elt) : RatMat.t =
    let
      val (an, da) = clearEltDenom a
      val mInt = mulMatrixInt (k, an)
    in
      RatMat.scale (Rational.make (oneI, da), RatMat.fromIntMat mInt)
    end

  fun eltNorm (k : t, a : elt) : Rational.t =
    if isZeroElt a then Rational.zero
    else
      let
        val (an, da) = clearEltDenom a
        val m = mulMatrixInt (k, an)
        val detM = IntMat.det m
      in
        Rational.make (detM, powInf (da, #deg k))
      end

  fun eltTrace (k : t, Elt a : elt) : Rational.t =
    let
      val n = #deg k
      val () =
        if Vector.length a <> n then
          MathError.raiseError (MathError.DimensionMismatch, "Nf.eltTrace", "element length mismatch")
        else ()
      val tv = #traceVec k
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, Rational.+ (acc,
          Rational.* (Vector.sub (a, i), Rational.fromIntInf (Vector.sub (tv, i)))))
    in
      loop (0, Rational.zero)
    end

  fun eltEmbed (reqPrec : int) (k : t, a : elt) : ComplexBall.t vector =
    let
      val k' = if reqPrec > #prec k then newPrec (k, reqPrec) else k
      val p = basisToAlg (k', a)
      val pUse = Int.max (reqPrec, #prec k')
    in
      Vector.map (fn r => evalRatPolyComplex (pUse, p, r)) (#roots k')
    end

  fun eltSign (k : t, a : elt) : int vector =
    let
      val r1 = #r1 k
    in
      if r1 = 0 then Vector.fromList []
      else if isZeroElt a then Vector.tabulate (r1, fn _ => 0)
      else
        let
          val p = basisToAlg (k, a)
          fun tryPrec curK =
            let
              val pr = #prec curK
              val rs = #roots curK
              val signs = Vector.tabulate (r1, fn i =>
                let val v = ComplexBall.re (evalRatPolyComplex (pr, p, Vector.sub (rs, i))) in
                  if RealBall.isPositive v then 1
                  else if RealBall.isNegative v then ~1
                  else 0
                end)
            in
              if Vector.exists (fn s => s = 0) signs then
                if pr >= 4096 then
                  MathError.raiseError (MathError.Precision, "Nf.eltSign",
                    "failed to certify sign of nonzero element")
                else tryPrec (newPrec (curK, pr * 2))
              else signs
            end
        in
          tryPrec k
        end
    end

  (* ---- Prime ideal HNF & p-adic valuations ---- *)

  fun primeIdealHnf (k : t, pr : prime_ideal) : IntMat.t =
    let
      val (gn, gd) = clearEltDenom (#gen pr)
      val p = #p pr
      val genInt =
        if gd = oneI then gn
        else
          let val invD = invModPrime (gd, p) in
            Vector.map (fn c => IntInf.mod (IntInf.* (c, invD), p)) gn
          end
      val mGen = mulMatrixInt (k, genInt)
    in
      colHnfModId (mGen, p)
    end

  fun allIntegral (Elt cs : elt) : bool =
    Vector.all Rational.isInt cs

  fun computeAntiFromHnf (k : t, p : IntInf.int, hPr : IntMat.t) : elt =
    let
      val n = #deg k
      (* { x in O_K : x * pr subseteq p * O_K } *)
      val cols = List.tabulate (n, fn r =>
        let
          val vr = Vector.tabulate (n, fn i => IntMat.sub (hPr, i, r))
        in
          mulMatrixInt (k, vr)
        end)
      val bigM = IntMat.concatBlocks (Vector.fromList (List.map (fn m => Vector.fromList [m]) cols))
      val invHnf = colHnfModId (rightKerMod (bigM, p), p)
      (* Pick a column of invHnf not in p * O_K *)
      fun findCol j =
        if j >= n then one k
        else
          let
            val col = Vector.tabulate (n, fn i => IntMat.sub (invHnf, i, j))
            val nonZeroModP = Vector.exists (fn c => IntInf.mod (c, p) <> zeroI) col
          in
            if nonZeroModP then Elt (Vector.map Rational.fromIntInf col)
            else findCol (j + 1)
          end
    in
      findCol 0
    end

  fun resolveAntiMultiplier (k : t, pr : prime_ideal) : elt =
    let
      val p = #p pr
      val anti = #antiUniformizer pr
    in
      if isZeroElt anti then
        let
          val hPr = primeIdealHnf (k, pr)
          val aInt = computeAntiFromHnf (k, p, hPr)
        in
          eltDiv (k, aInt, fromIntElt (k, p))
        end
      else if allIntegral anti then
        eltDiv (k, anti, fromIntElt (k, p))
      else
        anti
    end

  fun checkPrimeIdeal (oper : string, pr : prime_ideal) : unit =
    if IntInf.< (#p pr, twoI) orelse not (Prime.isPrime (#p pr))
       orelse #e pr < 1 orelse #f pr < 1 then
      MathError.raiseError (MathError.Domain, oper, "invalid prime ideal")
    else ()

  fun eltVal (k : t, a : elt, pr : prime_ideal) : int option =
    let
      val () = checkPrimeIdeal ("Nf.eltVal", pr)
    in
      if isZeroElt a then NONE
      else
        let
          val p = #p pr
        val e = #e pr
        val tau = resolveAntiMultiplier (k, pr)
        val (an, den) = clearEltDenom a
        val (vd, _) =
          case MathBits.valuation (den, p) of
            NONE => (0, den)
          | SOME (v, d') => (v, d')
        (* v_pr(a) = v_pr(an) - vd * e *)
        fun stripPowP (vec : IntInf.int vector, vAcc : int) : IntInf.int vector * int =
          let
            val minVP = Vector.foldl (fn (c, acc) =>
              if c = zeroI then acc
              else
                let val vc = vpVal (c, p) in
                  case acc of
                    NONE => SOME vc
                  | SOME m => SOME (Int.min (m, vc))
                end) NONE vec
          in
            case minVP of
              SOME mv =>
                if mv > 0 then
                  let val pm = powInf (p, mv) in
                    (Vector.map (fn c => IntInf.quot (c, pm)) vec, vAcc + mv * e)
                  end
                else (vec, vAcc)
            | NONE => (vec, vAcc)
          end
        val (an0, vBase) = stripPowP (an, ~ (vd * e))
        fun stepVal (u : elt, v : int) : int =
          let
            val next = eltMul (k, u, tau)
          in
            if allIntegral next then
              let
                val uInts = Vector.map Rational.num (toCoords next)
                val (uTrim, vPlus) = stripPowP (uInts, v + 1)
              in
                stepVal (Elt (Vector.map Rational.fromIntInf uTrim), vPlus)
              end
            else v
          end
        val u0 = Elt (Vector.map Rational.fromIntInf an0)
      in
        SOME (stepVal (u0, vBase))
      end
    end

  (* ---- Residue fields O_K / pr (modpr) ---- *)

  fun modPrInit (k : t, pr : prime_ideal) : modpr =
    let
      val () = checkPrimeIdeal ("Nf.modPrInit", pr)
      val n = #deg k
      val p = #p pr
      val f = #f pr
      val hPr = primeIdealHnf (k, pr)
      val freeColsList =
        let
          fun collect (j, acc) =
            if j >= n then List.rev acc
            else if IntMat.sub (hPr, j, j) = p then collect (j + 1, j :: acc)
            else collect (j + 1, acc)
        in
          collect (0, [])
        end
      val freeCols = Vector.fromList freeColsList
      val () =
        if Vector.length freeCols <> f then
          MathError.raiseError (MathError.Domain, "Nf.modPrInit",
            "prime ideal inertia degree does not match HNF rank")
        else ()
      fun reduceBasisModPr (x : elt) : IntInf.int vector =
        let
          val Elt r = eltReduce (k, x, hPr)
        in
          Vector.map (fn cIdx =>
            IntInf.mod (Rational.num (Vector.sub (r, cIdx)), p)) freeCols
        end
      fun liftBasisModPr (v : IntInf.int vector) : elt =
        let
          val arr = Array.array (n, Rational.zero)
          fun setI i =
            if i >= f then Elt (Array.vector arr)
            else
              (Array.update (arr, Vector.sub (freeCols, i),
                 Rational.fromIntInf (IntInf.mod (Vector.sub (v, i), p)));
               setI (i + 1))
        in
          setI 0
        end
    in
      if f = 1 then
        let
          val ff = FiniteField.init (p, 1)
          val id1 = Vector.fromList [Vector.fromList [oneI]]
        in
          {pr = pr, hnfPr = hPr, freeCols = freeCols, ff = ff, fwdMat = id1, invMat = id1}
        end
      else
        let
          (* Find primitive generator gamma of A = O_K / pr over F_p *)
          fun matInvertModP (cols : IntInf.int vector vector) : IntInf.int vector vector option =
            let
              val mat = Array.tabulate (f, fn r =>
                Array.tabulate (2 * f, fn c =>
                  if c < f then IntInf.mod (Vector.sub (Vector.sub (cols, c), r), p)
                  else if c - f = r then oneI else zeroI))
              fun gauss r =
                if r >= f then true
                else
                  let
                    fun findPiv i =
                      if i >= f then ~1
                      else if Array.sub (Array.sub (mat, i), r) <> zeroI then i
                      else findPiv (i + 1)
                    val piv = findPiv r
                  in
                    if piv < 0 then false
                    else
                      let
                        val tmp = Array.sub (mat, r)
                        val () = Array.update (mat, r, Array.sub (mat, piv))
                        val () = Array.update (mat, piv, tmp)
                        val pRow = Array.sub (mat, r)
                        val inv = invModPrime (Array.sub (pRow, r), p)
                        fun sc j =
                          if j >= 2 * f then ()
                          else (Array.update (pRow, j, IntInf.mod (IntInf.* (Array.sub (pRow, j), inv), p));
                                sc (j + 1))
                        val () = sc r
                        fun elim i =
                          if i >= f then ()
                          else if i = r then elim (i + 1)
                          else
                            let
                              val oRow = Array.sub (mat, i)
                              val fac = Array.sub (oRow, r)
                            in
                              if fac <> zeroI then
                                let
                                  fun upd j =
                                    if j >= 2 * f then ()
                                    else
                                      (Array.update (oRow, j,
                                         IntInf.mod (IntInf.- (Array.sub (oRow, j),
                                           IntInf.* (fac, Array.sub (pRow, j))), p));
                                       upd (j + 1))
                                in
                                  upd r
                                end
                              else ();
                              elim (i + 1)
                            end
                      in
                        elim 0;
                        gauss (r + 1)
                      end
                  end
            in
              if gauss 0 then
                SOME (Vector.tabulate (f, fn r =>
                  Vector.tabulate (f, fn c => Array.sub (Array.sub (mat, r), f + c))))
              else NONE
            end

          fun tryCandidate (gamma : elt) =
            let
              fun buildPows (j, cur, acc) =
                if j >= f then (List.rev acc, reduceBasisModPr cur)
                else
                  let
                    val vj = reduceBasisModPr cur
                    val next = eltMul (k, cur, gamma)
                  in
                    buildPows (j + 1, next, vj :: acc)
                  end
              val (powCols, powF) = buildPows (0, one k, [])
              val powVec = Vector.fromList powCols
            in
              case matInvertModP powVec of
                NONE => NONE
              | SOME fwd =>
                  let
                    (* Express gamma^f in basis 1, ..., gamma^{f-1} using fwd *)
                    val coeffs = Vector.tabulate (f + 1, fn i =>
                      if i = f then oneI
                      else
                        let
                          val row = Vector.sub (fwd, i)
                          fun dot (j, s) =
                            if j >= f then
                              let val r = IntInf.mod (s, p) in
                                if r = zeroI then zeroI else IntInf.- (p, r)
                              end
                            else dot (j + 1, IntInf.+ (s, IntInf.* (Vector.sub (row, j), Vector.sub (powF, j))))
                        in
                          dot (0, zeroI)
                        end)
                    val ff = FiniteField.fromPoly (p, coeffs)
                    val invMat = Vector.tabulate (f, fn r =>
                      Vector.tabulate (f, fn c => Vector.sub (Vector.sub (powVec, c), r)))
                  in
                    SOME (ff, fwd, invMat)
                  end
            end

          fun searchGamma (rng, idx) =
            if idx < f then
              let
                val cand = liftBasisModPr (Vector.tabulate (f, fn i => if i = idx then oneI else zeroI))
              in
                case tryCandidate cand of
                  SOME res => res
                | NONE => searchGamma (rng, idx + 1)
              end
            else
              let
                fun randVec (i, rng0, acc) =
                  if i >= f then (Vector.fromList (List.rev acc), rng0)
                  else
                    let val (w, rng1) = Random.below (Word64.fromLargeInt (IntInf.toLarge (IntInf.min (p, IntInf.fromInt 1000000007)))) rng0 in
                      randVec (i + 1, rng1, IntInf.fromLarge (Word64.toLargeInt w) :: acc)
                    end
                val (v, rng') = randVec (0, rng, [])
              in
                case tryCandidate (liftBasisModPr v) of
                  SOME res => res
                | NONE => searchGamma (rng', idx + 1)
              end
          val (ff, fwdMat, invMat) = searchGamma (Random.fromSeed 0w42, 1)
        in
          {pr = pr, hnfPr = hPr, freeCols = freeCols, ff = ff, fwdMat = fwdMat, invMat = invMat}
        end
    end

  fun modPrIntegral (k : t, a : elt, mp : modpr) : FiniteField.elt =
    let
      val pr = #pr mp
      val p = #p pr
      val f = #f pr
      val Elt r = eltReduce (k, a, #hnfPr mp)
      val v = Vector.map (fn cIdx =>
        IntInf.mod (Rational.num (Vector.sub (r, cIdx)), p)) (#freeCols mp)
      val fwd = #fwdMat mp
      val cs = Vector.tabulate (f, fn i =>
        let
          val row = Vector.sub (fwd, i)
          fun dot (j, acc) =
            if j >= f then IntInf.mod (acc, p)
            else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, j), Vector.sub (v, j))))
        in
          dot (0, zeroI)
        end)
    in
      FiniteField.fromCoeffs (#ff mp, cs)
    end

  fun modPr (k : t, a : elt, mp : modpr) : FiniteField.elt =
    let
      val pr = #pr mp
      val p = #p pr
      val (an, den) = clearEltDenom a
    in
      if IntInf.rem (den, p) <> zeroI then
        let
          val invD = invModPrime (den, p)
          val scaled = Elt (Vector.map (fn c => Rational.fromIntInf (IntInf.mod (IntInf.* (c, invD), p))) an)
        in
          modPrIntegral (k, scaled, mp)
        end
      else
        case eltVal (k, a, pr) of
          NONE => FiniteField.zero (#ff mp)
        | SOME v =>
            if v < 0 then
              MathError.raiseError (MathError.Domain, "Nf.modPr",
                "element has negative valuation at prime ideal")
            else if v > 0 then
              FiniteField.zero (#ff mp)
            else
              (* v_pr(a) = 0 with p | den: find z in O_K \ pr with z * a in O_K *)
              let
                val n = #deg k
                val mNum = mulMatrixInt (k, an)
                val ker = rightKerMod (mNum, den)
                val numCols = IntMat.cols ker
                fun tryCol j =
                  if j >= numCols then
                    MathError.raiseError (MathError.Domain, "Nf.modPr",
                      "failed to clear prime denominator")
                  else
                    let
                      val z = Elt (Vector.tabulate (n, fn i =>
                        Rational.fromIntInf (IntMat.sub (ker, i, j))))
                      val mz = modPrIntegral (k, z, mp)
                    in
                      if FiniteField.isZero mz then tryCol (j + 1)
                      else
                        let val mza = modPrIntegral (k, eltMul (k, z, a), mp) in
                          FiniteField.divF (#ff mp, mza, mz)
                        end
                    end
              in
                tryCol 0
              end
    end

  fun modPrLift (k : t, x : FiniteField.elt, mp : modpr) : elt =
    let
      val n = #deg k
      val pr = #pr mp
      val p = #p pr
      val f = #f pr
      val cs = FiniteField.toCoeffs (#ff mp, x)
      val inv = #invMat mp
      val v = Vector.tabulate (f, fn i =>
        let
          val row = Vector.sub (inv, i)
          fun dot (j, acc) =
            if j >= Vector.length cs then IntInf.mod (acc, p)
            else dot (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (row, j), Vector.sub (cs, j))))
        in
          dot (0, zeroI)
        end)
      val arr = Array.array (n, Rational.zero)
      fun setI i =
        if i >= f then Elt (Array.vector arr)
        else
          (Array.update (arr, Vector.sub (#freeCols mp, i),
             Rational.fromIntInf (Vector.sub (v, i)));
           setI (i + 1))
    in
      setI 0
    end

  fun eltMulModPr (k : t, a : elt, b : elt, mp : modpr) : elt =
    modPrLift (k, FiniteField.mul (#ff mp, modPr (k, a, mp), modPr (k, b, mp)), mp)

  fun eltDivModPr (k : t, a : elt, b : elt, mp : modpr) : elt =
    modPrLift (k, FiniteField.divF (#ff mp, modPr (k, a, mp), modPr (k, b, mp)), mp)

  fun eltPowModPr (k : t, a : elt, e : IntInf.int, mp : modpr) : elt =
    modPrLift (k, FiniteField.pow (#ff mp, modPr (k, a, mp), e), mp)

  fun kerModPr (k : t, mat : elt vector vector, mp : modpr) : elt vector vector =
    let
      val fctx = FiniteField.fieldCtx (#ff mp)
      val mFF = Vector.map (Vector.map (fn x => modPr (k, x, mp))) mat
      val kFF = MatCtx.rightKer fctx mFF
    in
      Vector.map (Vector.map (fn x => modPrLift (k, x, mp))) kFF
    end

  fun solveModPr (k : t, mat : elt vector vector, rhs : elt vector, mp : modpr)
        : elt vector option =
    let
      val fctx = FiniteField.fieldCtx (#ff mp)
      val mFF = Vector.map (Vector.map (fn x => modPr (k, x, mp))) mat
      val rVec = Vector.map (fn x => modPr (k, x, mp)) rhs
    in
      if Vector.length mFF = 0 then
        if Vector.length rVec = 0 then SOME (Vector.fromList []) else NONE
      else
        case MatCtx.inverseImage fctx (MatCtx.transpose mFF, Vector.fromList [rVec]) of
          NONE => NONE
        | SOME sol =>
            SOME (Vector.map (fn x => modPrLift (k, x, mp)) (Vector.sub (sol, 0)))
    end

  (* ---- FieldCtx ---- *)

  fun eltCompare (Elt a : elt, Elt b : elt) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
      fun go i =
        if i >= na andalso i >= nb then EQUAL
        else if i >= na then LESS
        else if i >= nb then GREATER
        else
          case Rational.compare (Vector.sub (a, i), Vector.sub (b, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  fun fieldCtx (k : t) : elt RingCtx.field_ctx =
    let
      val z = zero k
      val o1 = one k
      val ring : elt RingCtx.ring_ctx = {
        name = "Q[x]/(" ^ IntPoly.toString ("x", #pol k) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = z,
        one = o1,
        isZero = isZeroElt,
        equal = fn (a, b) => a = b,
        compare = eltCompare,
        toString = fn a => RatPoly.toString ("x", basisToAlg (k, a)),
        add = fn (a, b) => eltAdd (k, a, b),
        sub = fn (a, b) => eltSub (k, a, b),
        neg = fn a => eltNeg (k, a),
        mul = fn (a, b) => eltMul (k, a, b),
        fromInt = fn n => fromIntElt (k, n),
        invOpt = fn a => if isZeroElt a then NONE else SOME (eltInv (k, a))
      }
    in
      {
        ring = ring,
        inv = fn a => eltInv (k, a),
        divF = fn (a, b) => eltDiv (k, a, b),
        fromRational = fn q => fromRationalElt (k, q)
      }
    end

  (* ---- Polynomials over K: factorPolyMod, factorPoly, rootsPoly, polSturm ---- *)

  fun factorPolyMod (k : t, poly : elt PolyCtx.poly, pr : prime_ideal)
        : (elt PolyCtx.poly * int) list =
    let
      val mp = modPrInit (k, pr)
      val ffCtx = FiniteField.finiteFieldCtx (#ff mp)
      val pFF = Vector.map (fn c => modPr (k, c, mp)) poly
      val (_, facs) = PolyCtx.factorFiniteField ffCtx pFF
      val nrm = PolyCtx.normalize (#ring (fieldCtx k))
    in
      List.map (fn (f, mult) =>
        (nrm (Vector.map (fn c => modPrLift (k, c, mp)) f), mult)) facs
    end

  fun makeMonicKPoly (fctx : elt RingCtx.field_ctx, p : elt PolyCtx.poly)
        : elt * elt PolyCtx.poly =
    let
      val r = #ring fctx
      val p0 = PolyCtx.normalize r p
      val d = PolyCtx.degree p0
    in
      if d < 0 then
        MathError.raiseError (MathError.Domain, "Nf.factorPoly", "cannot factor zero polynomial")
      else
        let
          val lc = Vector.sub (p0, d)
          val invLc = #inv fctx lc
        in
          (lc, Vector.tabulate (d + 1, fn i =>
            if i = d then #one r else #mul r (Vector.sub (p0, i), invLc)))
        end
    end

  (* Yun's square-free decomposition in characteristic 0 over K[y] *)
  fun sqfDecompK (fctx : elt RingCtx.field_ctx, fMonic : elt PolyCtx.poly)
        : (elt PolyCtx.poly * int) list =
    if PolyCtx.degree fMonic <= 0 then []
    else
      let
        val r = #ring fctx
        val df = PolyCtx.deriv r fMonic
        val g = PolyCtx.gcd fctx (fMonic, df)
        val (w0, _) = PolyCtx.divRem fctx (fMonic, g)
        val (y0, _) = PolyCtx.divRem fctx (df, g)
        fun loop (w, y, i, acc) =
          if PolyCtx.degree w <= 0 then List.rev acc
          else
            let
              val z = PolyCtx.sub r (y, PolyCtx.deriv r w)
            in
              if PolyCtx.degree z < 0 then
                List.rev ((w, i) :: acc)
              else
                let
                  val ai = PolyCtx.gcd fctx (w, z)
                  val (wNext, _) = PolyCtx.divRem fctx (w, ai)
                  val (yNext, _) = PolyCtx.divRem fctx (z, ai)
                  val acc' = if PolyCtx.degree ai > 0 then (ai, i) :: acc else acc
                in
                  loop (wNext, yNext, i + 1, acc')
                end
            end
      in
        loop (w0, y0, 1, [])
      end

  fun substShiftK (k : t, f : elt PolyCtx.poly, shift : elt) : elt PolyCtx.poly =
    (* Compute f(y + shift) via Horner *)
    let
      val fctx = fieldCtx k
      val r = #ring fctx
      val yPlusS = Vector.fromList [shift, one k]
      val pRing = PolyCtx.polyRingCtx r
      val df = PolyCtx.degree f
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let val ci = Vector.fromList [Vector.sub (f, i)] in
            horner (i - 1, #add pRing (#mul pRing (acc, yPlusS), ci))
          end
    in
      if df < 0 then Vector.fromList []
      else horner (df, Vector.fromList [])
    end

  fun ratPolyToKPoly (k : t, q : RatPoly.t) : elt PolyCtx.poly =
    let
      val cs = RatPoly.toCoeffs q
    in
      Vector.map (fn c => fromRationalElt (k, c)) cs
    end

  (* Compute Norm_{K/Q}(f(y)) for f in K[y] via interpolation *)
  fun normOfKPoly (k : t, f : elt PolyCtx.poly) : RatPoly.t =
    let
      val df = PolyCtx.degree f
      val n = #deg k
      val degN = n * df
      val fctx = fieldCtx k
      val r = #ring fctx
      val xs = Vector.tabulate (degN + 1, fn i => Rational.fromInt i)
      val ys = Vector.tabulate (degN + 1, fn i =>
        let val v = PolyCtx.eval r (f, fromIntElt (k, IntInf.fromInt i)) in
          eltNorm (k, v)
        end)
    in
      RatPoly.interpolate (xs, ys)
    end

  fun tragerFactorSqf (k : t, h : elt PolyCtx.poly, onlyLinear : bool)
        : elt PolyCtx.poly list =
    let
      val dh = PolyCtx.degree h
      val n = #deg k
      val fctx = fieldCtx k
      val r = #ring fctx
    in
      if dh <= 0 then []
      else if dh = 1 then [h]
      else if n = 1 then
        let
          val qH = RatPoly.fromCoeffs (Vector.map (fn c => Vector.sub (toCoords c, 0)) h)
          val (_, qFacs) = PolyFactor.factorRatPoly qH
          val res = List.map (fn (g, _) => ratPolyToKPoly (k, g)) qFacs
        in
          if onlyLinear then List.filter (fn p => PolyCtx.degree p = 1) res else res
        end
      else
        let
          val theta = algToBasis (k, RatPoly.x)
          fun nextS (s : int) : int =
            if s = 0 then 1
            else if s > 0 then ~s
            else (~s) + 1
          fun searchS (s : int) =
            let
              val shiftElt = eltMul (k, fromIntElt (k, IntInf.fromInt s), theta)
              val hShifted =
                if s = 0 then h
                else substShiftK (k, h, eltNeg (k, shiftElt))
              val normP = normOfKPoly (k, hShifted)
              val gSqf = RatPoly.gcd (normP, RatPoly.deriv normP)
            in
              if RatPoly.degree gSqf > 0 then searchS (nextS s)
              else
                let
                  val (_, qFacs) = PolyFactor.factorRatPoly normP
                  val backShift = shiftElt
                  fun extract [] = []
                    | extract ((g, _) :: rest) =
                        let val dg = RatPoly.degree g in
                          if onlyLinear andalso (dg > n orelse n mod dg <> 0) then
                            extract rest
                          else
                            let
                              val gK = ratPolyToKPoly (k, g)
                              val facShifted = PolyCtx.gcd fctx (hShifted, gK)
                            in
                              if PolyCtx.degree facShifted <= 0 then extract rest
                              else if onlyLinear andalso PolyCtx.degree facShifted <> 1 then
                                extract rest
                              else
                                let
                                  val (_, facMonic) = makeMonicKPoly (fctx, facShifted)
                                  val facOrig =
                                    if s = 0 then facMonic
                                    else substShiftK (k, facMonic, backShift)
                                  val (_, facNorm) = makeMonicKPoly (fctx, facOrig)
                                in
                                  facNorm :: extract rest
                                end
                            end
                        end
                in
                  extract qFacs
                end
            end
        in
          searchS 0
        end
    end

  fun kPolyCmp (a : elt PolyCtx.poly, b : elt PolyCtx.poly) : order =
    case Int.compare (PolyCtx.degree a, PolyCtx.degree b) of
      EQUAL =>
        let
          fun go i =
            if i < 0 then EQUAL
            else
              case eltCompare (Vector.sub (a, i), Vector.sub (b, i)) of
                EQUAL => go (i - 1)
              | ord => ord
        in
          go (PolyCtx.degree a)
        end
    | ord => ord

  fun factorPoly (k : t, poly : elt PolyCtx.poly) : elt * (elt PolyCtx.poly * int) list =
    let
      val fctx = fieldCtx k
      val (lc, monic) = makeMonicKPoly (fctx, poly)
    in
      if PolyCtx.degree monic = 0 then (lc, [])
      else
        let
          val sqf = sqfDecompK (fctx, monic)
          val all = List.concat (List.map (fn (h, mult) =>
            List.map (fn f => (f, mult)) (tragerFactorSqf (k, h, false))) sqf)
          fun sortPairs xs =
            let
              fun cmp ((p1, e1), (p2, e2)) =
                case kPolyCmp (p1, p2) of
                  EQUAL => Int.compare (e1, e2)
                | ord => ord
              fun split [] = ([], [])
                | split [a] = ([a], [])
                | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge (a :: as0, b :: bs0) =
                    case cmp (a, b) of
                      GREATER => b :: merge (a :: as0, bs0)
                    | _ => a :: merge (as0, b :: bs0)
              fun msort [] = []
                | msort [a] = [a]
                | msort l = let val (a, b) = split l in merge (msort a, msort b) end
            in
              msort xs
            end
        in
          (lc, sortPairs all)
        end
    end

  fun rootsPoly (k : t, poly : elt PolyCtx.poly) : elt list =
    let
      val fctx = fieldCtx k
      val p0 = PolyCtx.normalize (#ring fctx) poly
    in
      if PolyCtx.degree p0 < 0 then
        MathError.raiseError (MathError.Domain, "Nf.rootsPoly", "zero polynomial has infinitely many roots")
      else if PolyCtx.degree p0 = 0 then []
      else
        let
          val (_, monic) = makeMonicKPoly (fctx, p0)
          val sqf = sqfDecompK (fctx, monic)
          val linFacs = List.concat (List.map (fn (h, _) => tragerFactorSqf (k, h, true)) sqf)
          val rts = List.map (fn f => eltNeg (k, Vector.sub (f, 0))) linFacs
          fun sortUnique xs =
            let
              fun split [] = ([], [])
                | split [a] = ([a], [])
                | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
              fun merge ([], ys) = ys
                | merge (xs0, []) = xs0
                | merge (a :: as0, b :: bs0) =
                    case eltCompare (a, b) of
                      EQUAL => merge (as0, b :: bs0)
                    | GREATER => b :: merge (a :: as0, bs0)
                    | LESS => a :: merge (as0, b :: bs0)
              fun msort [] = []
                | msort [a] = [a]
                | msort l = let val (a, b) = split l in merge (msort a, msort b) end
            in
              msort xs
            end
        in
          sortUnique rts
        end
    end

  fun polSturm (k : t, poly : elt PolyCtx.poly, rangeOpt : (Rational.t * Rational.t) option)
        : int vector =
    let
      val fctx = fieldCtx k
      val r = #ring fctx
      val p0 = PolyCtx.normalize r poly
      val r1 = #r1 k
    in
      if PolyCtx.degree p0 < 0 then
        MathError.raiseError (MathError.Domain, "Nf.polSturm", "zero polynomial has infinitely many roots")
      else if r1 = 0 then Vector.fromList []
      else if PolyCtx.degree p0 = 0 then Vector.tabulate (r1, fn _ => 0)
      else
        let
          val g = PolyCtx.gcd fctx (p0, PolyCtx.deriv r p0)
          val (sqf0, _) = PolyCtx.divRem fctx (p0, g)
          val (_, sqf) = makeMonicKPoly (fctx, sqf0)
          fun buildSturm (f0, f1, acc) =
            if PolyCtx.degree f1 <= 0 then List.rev (f1 :: f0 :: acc)
            else
              let
                val (_, rem) = PolyCtx.divRem fctx (f0, f1)
              in
                if PolyCtx.degree rem < 0 then List.rev (f1 :: f0 :: acc)
                else buildSturm (f1, PolyCtx.neg r rem, f0 :: acc)
              end
          fun countSignVar (signs : int list) : int =
            let
              fun go ([], _, cnt) = cnt
                | go (s :: rest, prev, cnt) =
                    if s = 0 then go (rest, prev, cnt)
                    else if prev <> 0 andalso s <> prev then go (rest, s, cnt + 1)
                    else go (rest, s, cnt)
            in
              go (signs, 0, 0)
            end
        in
          case rangeOpt of
            NONE =>
              let
                val seq = buildSturm (sqf, PolyCtx.deriv r sqf, [])
                val leadSigns = List.map (fn p =>
                  eltSign (k, Vector.sub (p, PolyCtx.degree p))) seq
                val degs = List.map PolyCtx.degree seq
                val negInfPerPlace = Vector.tabulate (r1, fn i =>
                  countSignVar (ListPair.map (fn (sv, d) =>
                    let val s = Vector.sub (sv, i) in
                      if d mod 2 = 1 then ~s else s
                    end) (leadSigns, degs)))
                val posInfPerPlace = Vector.tabulate (r1, fn i =>
                  countSignVar (List.map (fn sv => Vector.sub (sv, i)) leadSigns))
              in
                Vector.tabulate (r1, fn i =>
                  Vector.sub (negInfPerPlace, i) - Vector.sub (posInfPerPlace, i))
              end
          | SOME (a, b) =>
              if Rational.>= (a, b) then Vector.tabulate (r1, fn _ => 0)
              else
                let
                  val aElt = fromRationalElt (k, a)
                  val bElt = fromRationalElt (k, b)
                  val seq = buildSturm (sqf, PolyCtx.deriv r sqf, [])
                  val allSignsA = List.map (fn p => eltSign (k, PolyCtx.eval r (p, aElt))) seq
                  val allSignsB = List.map (fn p => eltSign (k, PolyCtx.eval r (p, bElt))) seq
                  fun countAtPlace (i : int) : int =
                    let
                      val signsA = List.map (fn sv => Vector.sub (sv, i)) allSignsA
                      val signsB = List.map (fn sv => Vector.sub (sv, i)) allSignsB
                    in
                      countSignVar signsA - countSignVar signsB
                    end
                in
                  Vector.tabulate (r1, countAtPlace)
                end
        end
    end

  (* ---- Prime ideal decomposition (Dedekind-Kummer + Buchmann-Lenstra) ---- *)

  fun primeDec (k : t, p : IntInf.int) : prime_ideal list =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Nf.primeDec", "modulus must be prime")
    else if IntInf.rem (#index k, p) <> zeroI then
      (* Dedekind-Kummer *)
      let
        val t = #pol k
        val (_, facs) = PolyCtx.factorModPrime (p, t)
        val r = List.length facs
      in
        if r = 1 andalso #2 (List.hd facs) = 1 then
          [{p = p, gen = fromIntElt (k, p), e = 1, f = #deg k, antiUniformizer = one k}]
        else
          let
            fun buildOne ((fi, ei), idx) =
              let
                val fDeg = IntPoly.degree fi
                val genElt = algToBasis (k, RatPoly.fromIntPoly fi)
                fun powPoly (g, m) =
                  let
                    fun go (cnt, acc) =
                      if cnt <= 0 then acc
                      else go (cnt - 1, intPolyModP (IntPoly.mul (acc, g), p))
                  in
                    go (m, IntPoly.one)
                  end
                fun prodOthers (j, [], acc) = acc
                  | prodOthers (j, (fj, ej) :: rest, acc) =
                      let
                        val m = if j = idx then ej - 1 else ej
                        val fac = powPoly (fj, m)
                      in
                        prodOthers (j + 1, rest, intPolyModP (IntPoly.mul (acc, fac), p))
                      end
                val antiPoly = prodOthers (0, facs, IntPoly.one)
                val antiElt = algToBasis (k, RatPoly.fromIntPoly antiPoly)
              in
                {p = p, gen = genElt, e = ei, f = fDeg, antiUniformizer = antiElt}
              end
            fun mapIdx (_, []) = []
              | mapIdx (i, x :: xs) = buildOne (x, i) :: mapIdx (i + 1, xs)
          in
            mapIdx (0, facs)
          end
      end
    else
      (* Buchmann-Lenstra for p | index(k) *)
      let
        val n = #deg k
        fun minFrobExp (q, j) =
          if IntInf.>= (q, IntInf.fromInt n) then j
          else minFrobExp (IntInf.* (q, p), j + 1)
        val frobJ = minFrobExp (p, 1)
        fun eVec i = Elt (Vector.tabulate (n, fn j => if j = i then Rational.one else Rational.zero))
        fun toModP (Elt cs) : IntInf.int vector =
          Vector.map (fn c => IntInf.mod (Rational.num c, p)) cs
        fun fromModP (v : IntInf.int vector) : elt =
          Elt (Vector.map (fn c => Rational.fromIntInf (IntInf.mod (c, p))) v)
        fun mulModP (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
          toModP (eltMul (k, fromModP a, fromModP b))
        fun powModP (base : IntInf.int vector, exp : IntInf.int) : IntInf.int vector =
          let
            val oneV = Vector.tabulate (n, fn i => if i = 0 then oneI else zeroI)
            fun go (b, e, acc) =
              if e <= zeroI then acc
              else
                let val acc' = if IntInf.andb (e, oneI) <> zeroI then mulModP (acc, b) else acc in
                  if e = oneI then acc'
                  else go (mulModP (b, b), IntInf.~>> (e, 0w1), acc')
                end
          in
            go (base, exp, oneV)
          end
        val phiMat = Array.tabulate (n, fn _ => Array.array (n, zeroI))
        val () =
          let
            fun colLoop j =
              if j >= n then ()
              else
                let
                  val wp = powModP (toModP (eVec j), p)
                  fun rowLoop i =
                    if i >= n then ()
                    else (Array.update (Array.sub (phiMat, i), j, Vector.sub (wp, i));
                          rowLoop (i + 1))
                in
                  rowLoop 0;
                  colLoop (j + 1)
                end
          in
            colLoop 0
          end
        val phiJ = fpMatPow (phiMat, frobJ, n, p)
        val ipBasis = fpNullspaceFromRows (n, Array.foldr (op ::) [] phiJ, p)
        val ipMat = IntMat.tabulate (n, List.length ipBasis, fn (i, j) =>
          Vector.sub (List.nth (ipBasis, j), i))
        val hIp = colHnfModId (ipMat, p)
        (* Quotient A = O_K / I_p: find free cols of hIp *)
        val freeList =
          let
            fun collect (j, acc) =
              if j >= n then List.rev acc
              else if IntMat.sub (hIp, j, j) = p then collect (j + 1, j :: acc)
              else collect (j + 1, acc)
          in
            collect (0, [])
          end
        val dimA = List.length freeList
        val freeVec = Vector.fromList freeList
        fun redA (x : elt) : IntInf.int vector =
          let val Elt r = eltReduce (k, x, hIp) in
            Vector.map (fn idx => IntInf.mod (Rational.num (Vector.sub (r, idx)), p)) freeVec
          end
        fun liftA (v : IntInf.int vector) : elt =
          let
            val arr = Array.array (n, Rational.zero)
            fun go i =
              if i >= dimA then Elt (Array.vector arr)
              else (Array.update (arr, Vector.sub (freeVec, i),
                      Rational.fromIntInf (IntInf.mod (Vector.sub (v, i), p)));
                    go (i + 1))
          in
            go 0
          end
        fun mulA (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
          redA (eltMul (k, liftA u, liftA v))
        fun powA (u : IntInf.int vector, exp : IntInf.int) : IntInf.int vector =
          let
            val oneA = Vector.tabulate (dimA, fn i => if i = 0 then oneI else zeroI)
            fun go (b, e, acc) =
              if e <= zeroI then acc
              else
                let val acc' = if IntInf.andb (e, oneI) <> zeroI then mulA (acc, b) else acc in
                  if e = oneI then acc' else go (mulA (b, b), IntInf.~>> (e, 0w1), acc')
                end
          in
            go (u, exp, oneA)
          end
        (* Frobenius on A: ker(Phi_A - I) has basis of dimension r *)
        val phiAMat = Array.tabulate (dimA, fn i => Array.array (dimA, zeroI))
        val () =
          let
            fun colL j =
              if j >= dimA then ()
              else
                let
                  val ej = Vector.tabulate (dimA, fn i => if i = j then oneI else zeroI)
                  val w = powA (ej, p)
                  fun rowL i =
                    if i >= dimA then ()
                    else
                      let
                        val wi = Vector.sub (w, i)
                        val v = if i = j then IntInf.mod (IntInf.- (wi, oneI), p) else wi
                      in
                        Array.update (Array.sub (phiAMat, i), j, v);
                        rowL (i + 1)
                      end
                in
                  rowL 0;
                  colL (j + 1)
                end
          in
            colL 0
          end
        val frobSub = fpNullspaceFromRows (dimA, Array.foldr (op ::) [] phiAMat, p)
        val oneA = Vector.tabulate (dimA, fn i => if i = 0 then oneI else zeroI)
        (* Recursively split idempotent blocks using non-scalar elements of frobSub *)
        fun splitIdempotents (idem : IntInf.int vector, basis : IntInf.int vector list)
              : IntInf.int vector list =
          let
            val proj = List.map (fn u => mulA (u, idem)) basis
            val leadIdxOpt =
              let
                fun findIdx i =
                  if i >= dimA then NONE
                  else if Vector.sub (idem, i) <> zeroI then SOME i
                  else findIdx (i + 1)
              in
                findIdx 0
              end
            fun isScalarOnIdem (u : IntInf.int vector) : bool =
              case leadIdxOpt of
                NONE => true
              | SOME idx0 =>
                  let
                    val invIdem = invModPrime (Vector.sub (idem, idx0), p)
                    val c = IntInf.mod (IntInf.* (Vector.sub (u, idx0), invIdem), p)
                  in
                    u = Vector.map (fn x => IntInf.mod (IntInf.* (c, x), p)) idem
                  end
            fun trySplit [] = [idem]
              | trySplit (u :: rest) =
                  if isScalarOnIdem u then trySplit rest
                  else
                    let
                      (* Find min poly of u on idem*A: u^d + ... + c0 * idem = 0 *)
                      fun findMinPoly (d, pows) =
                        let
                          val rows = List.tabulate (dimA, fn rowIdx =>
                            Vector.tabulate (d + 1, fn colIdx =>
                              Vector.sub (List.nth (pows, colIdx), rowIdx)))
                          val ker = fpNullspaceFromRows (d + 1, List.map Array.fromList (List.map (fn v => Vector.foldr (op ::) [] v) rows), p)
                        in
                          case ker of
                            kVec :: _ => IntPoly.fromCoeffs kVec
                          | [] => findMinPoly (d + 1, pows @ [mulA (List.last pows, u)])
                        end
                      val minP = findMinPoly (1, [idem, u])
                      val (_, facs) = PolyCtx.factorModPrime (p, minP)
                    in
                      if List.length facs <= 1 then trySplit rest
                      else
                        let
                          fun evalPolyA (g : IntPoly.t, x : IntInf.int vector) : IntInf.int vector =
                            let
                              val dg = IntPoly.degree g
                              fun horner (i, acc) =
                                if i < 0 then acc
                                else
                                  let
                                    val ci = Vector.map (fn v => IntInf.mod (IntInf.* (IntPoly.coeff (g, i), v), p)) idem
                                    val next = Vector.tabulate (dimA, fn m =>
                                      IntInf.mod (IntInf.+ (Vector.sub (mulA (acc, x), m), Vector.sub (ci, m)), p))
                                  in
                                    horner (i - 1, next)
                                  end
                            in
                              if dg < 0 then Vector.tabulate (dimA, fn _ => zeroI)
                              else horner (dg, Vector.tabulate (dimA, fn _ => zeroI))
                            end
                          val ff1 = FiniteField.init (p, 1)
                          val fpCtx = FiniteField.fieldCtx ff1
                          (* For each factor f_i of minP, idempotent = (g_i * h_i)(u) where g_i = minP / f_i and g_i * h_i = 1 mod f_i *)
                          val subIdems = List.map (fn (fi, _) =>
                            let
                              val (gi, _) = intPolyDivRemModP (minP, fi, p)
                              val {u = hiVec, ...} = PolyCtx.gcdExt fpCtx
                                (Vector.tabulate (IntPoly.degree gi + 1, fn i => FiniteField.ofInt (ff1, IntPoly.coeff (gi, i))),
                                 Vector.tabulate (IntPoly.degree fi + 1, fn i => FiniteField.ofInt (ff1, IntPoly.coeff (fi, i))))
                              val hi = IntPoly.fromCoeffs (Vector.map (fn c =>
                                let val cs = FiniteField.toCoeffs (ff1, c) in
                                  if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
                                end) hiVec)
                              val (_, eiPoly) = intPolyDivRemModP (IntPoly.mul (gi, hi), minP, p)
                            in
                              evalPolyA (eiPoly, u)
                            end) facs
                        in
                          List.concat (List.map (fn subE => splitIdempotents (subE, proj)) subIdems)
                        end
                    end
          in
            trySplit proj
          end
        val idems = splitIdempotents (oneA, List.map (fn v => v) frobSub)
        fun idemToPrime (idem : IntInf.int vector) : prime_ideal =
          let
            (* pr = ker(x -> x * idem in A) lifted to O_K *)
            val multRows = Array.tabulate (dimA, fn i => Array.array (n, zeroI))
            val () =
              let
                fun colL j =
                  if j >= n then ()
                  else
                    let
                      val y = mulA (redA (eVec j), idem)
                      fun rowL i =
                        if i >= dimA then ()
                        else (Array.update (Array.sub (multRows, i), j, Vector.sub (y, i));
                              rowL (i + 1))
                    in
                      rowL 0;
                      colL (j + 1)
                    end
              in
                colL 0
              end
            val prModPKer = fpNullspaceFromRows (n, Array.foldr (op ::) [] multRows, p)
            val prMat = IntMat.tabulate (n, List.length prModPKer, fn (i, j) =>
              Vector.sub (List.nth (prModPKer, j), i))
            val hPr = colHnfModId (prMat, p)
            val fDeg =
              let
                fun cnt (j, acc) =
                  if j >= n then acc
                  else if IntMat.sub (hPr, j, j) = p then cnt (j + 1, acc + 1)
                  else cnt (j + 1, acc)
              in
                cnt (0, 0)
              end
            val antiInt = computeAntiFromHnf (k, p, hPr)
            val antiFrac = eltDiv (k, antiInt, fromIntElt (k, p))
            val eVal =
              let
                fun findVal (u, acc) =
                  let val nx = eltMul (k, u, antiFrac) in
                    if allIntegral nx then findVal (nx, acc + 1) else acc
                  end
              in
                findVal (fromIntElt (k, p), 0)
              end
            (* Find two-element generator gen such that p*O_K + gen*O_K = pr and v_pr(gen) = 1 *)
            val pElt = fromIntElt (k, p)
            val pSq = IntInf.* (p, p)
            fun testUniformizer cand =
              let
                val nx1 = eltMul (k, cand, antiFrac)
              in
                allIntegral nx1 andalso not (allIntegral (eltMul (k, nx1, antiFrac)))
              end
            fun redModPSq (Elt cs) =
              Elt (Vector.map (fn c => Rational.fromIntInf (IntInf.mod (Rational.num c, pSq))) cs)
            fun isExactTwoElt (v : IntInf.int vector) : bool =
              let val c = Elt (Vector.map Rational.fromIntInf v) in
                testUniformizer c andalso colHnfModId (mulMatrixInt (k, v), p) = hPr
              end
            val gen =
              let
                fun tryCol j =
                  if j >= n then NONE
                  else
                    let val v = Vector.tabulate (n, fn i => IntMat.sub (hPr, i, j)) in
                      if isExactTwoElt v then SOME (Elt (Vector.map Rational.fromIntInf v))
                      else tryCol (j + 1)
                    end
              in
                case tryCol 0 of
                  SOME g => g
                | NONE =>
                    let
                      val ePr = liftA idem
                      val u = eltSub (k, one k, ePr)
                    in
                      if testUniformizer u then redModPSq u
                      else
                        let
                          fun findPi0 j =
                            if j >= n then pElt
                            else
                              let
                                val c = Elt (Vector.tabulate (n, fn i =>
                                  Rational.fromIntInf (IntMat.sub (hPr, i, j))))
                              in
                                if testUniformizer c then c else findPi0 (j + 1)
                              end
                          val pi0 = findPi0 0
                        in
                          redModPSq (eltAdd (k, eltMul (k, ePr, pi0), u))
                        end
                    end
              end
          in
            {p = p, gen = gen, e = eVal, f = fDeg, antiUniformizer = antiInt}
          end
      in
        List.map idemToPrime idems
      end

  (* ---- Local Hilbert Symbol & isLocalPower ---- *)

  fun findUniformizer (k : t, pr : prime_ideal) : elt =
    let
      val p = #p pr
      val g = #gen pr
    in
      case eltVal (k, g, pr) of
        SOME 1 => g
      | _ =>
          let
            val pElt = fromIntElt (k, p)
            val cand = eltAdd (k, g, pElt)
          in
            case eltVal (k, cand, pr) of
              SOME 1 => cand
            | _ =>
                let
                  val hPr = primeIdealHnf (k, pr)
                  val n = #deg k
                  fun loop j =
                    if j >= n then cand
                    else
                      let
                        val cj = Elt (Vector.tabulate (n, fn i =>
                          Rational.fromIntInf (IntMat.sub (hPr, i, j))))
                      in
                        if eltVal (k, cj, pr) = SOME 1 then cj
                        else
                          let val cj2 = eltAdd (k, cj, pElt) in
                            if eltVal (k, cj2, pr) = SOME 1 then cj2
                            else loop (j + 1)
                          end
                      end
                in
                  loop 0
                end
          end
    end

  (* Reduce element a mod pr^m (m >= 1), assuming v_pr(a) >= 0 *)
  fun reduceModPrPow (k : t, pr : prime_ideal, mp : modpr, pi : elt,
                      a : elt, m : int) : elt =
    let
      val p = #p pr
      val e = #e pr
      val pPow = powInf (p, (m + e - 1) div e + 1)
      fun modCoeffs (Elt cs) =
        Elt (Vector.map (fn c =>
          let
            val num = Rational.num c
            val den = Rational.den c
          in
            if IntInf.rem (den, p) <> zeroI then
              let val invD = invModPrime (den, pPow) in
                Rational.fromIntInf (IntInf.mod (IntInf.* (num, invD), pPow))
              end
            else c
          end) cs)
      (* Reconstruct top m digits via modPr + pi^j *)
      val piPows = Array.tabulate (m + 1, fn j =>
        if j = 0 then one k else eltPow (k, pi, IntInf.fromInt j))
      fun extract (cur : elt, j : int, acc : elt) : elt =
        if j >= m then modCoeffs acc
        else
          let
            val v = case eltVal (k, cur, pr) of NONE => m | SOME vv => vv
          in
            if v > j then extract (cur, j + 1, acc)
            else
              let
                val scaled = if j = 0 then cur else eltDiv (k, cur, Array.sub (piPows, j))
                val digitFF = modPr (k, scaled, mp)
                val digitLift = modPrLift (k, digitFF, mp)
                val term = if j = 0 then digitLift else eltMul (k, digitLift, Array.sub (piPows, j))
              in
                extract (eltSub (k, cur, term), j + 1, eltAdd (k, acc, term))
              end
          end
    in
      extract (a, 0, zero k)
    end

  (* Inverse of pr-unit u modulo pr^m via Newton iteration *)
  fun invModPrPow (k : t, pr : prime_ideal, mp : modpr, pi : elt, u : elt, m : int) : elt =
    let
      val u0Inv = modPrLift (k, FiniteField.inv (#ff mp, modPr (k, u, mp)), mp)
      fun refine (curPrec, invCur) =
        if curPrec >= m then reduceModPrPow (k, pr, mp, pi, invCur, m)
        else
          let
            val nxtPrec = Int.min (m, curPrec * 2)
            val twoMinus = eltSub (k, fromIntElt (k, twoI), eltMul (k, u, invCur))
            val nextInv = reduceModPrPow (k, pr, mp, pi, eltMul (k, invCur, twoMinus), nxtPrec)
          in
            refine (nxtPrec, nextInv)
          end
    in
      refine (1, u0Inv)
    end

  (* Powering modulo pr^m using repeated squaring with modular reduction *)
  fun powModPrPow (k : t, pr : prime_ideal, mp : modpr, pi : elt,
                   base : elt, exp : IntInf.int, m : int) : elt =
    let
      fun go (b, e, acc) =
        if e <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (e, oneI) <> zeroI then
                reduceModPrPow (k, pr, mp, pi, eltMul (k, acc, b), m)
              else acc
          in
            if e = oneI then acc'
            else go (reduceModPrPow (k, pr, mp, pi, eltMul (k, b, b), m),
                     IntInf.~>> (e, 0w1), acc')
          end
    in
      go (reduceModPrPow (k, pr, mp, pi, base, m), exp, one k)
    end

  (* p = 2 Hilbert symbol (a, b)_pr via F_2 multiplicative echelon over K_pr^x / (K_pr^x)^2 *)
  fun hilbert2 (k : t, pr : prime_ideal, aIn : elt, bIn : elt) : int =
    let
      val e = #e pr
      val f = #f pr
      val mMod = 2 * e + 1
      val mp = modPrInit (k, pr)
      val ff = #ff mp
      val pi = findUniformizer (k, pr)
      val piPows = Array.tabulate (mMod + 1, fn j => eltPow (k, pi, IntInf.fromInt j))
      val twoOverPiE = eltDiv (k, fromIntElt (k, twoI), Array.sub (piPows, e))
      val alpha0 = modPr (k, twoOverPiE, mp)
      val alpha0Sq = FiniteField.mul (ff, alpha0, alpha0)
      fun traceF2 (x : FiniteField.elt) : int =
        let
          fun loop (i, cur, acc) =
            if i >= f then
              let val cs = FiniteField.toCoeffs (ff, acc) in
                if Vector.length cs = 0 then 0 else IntInf.toInt (IntInf.mod (Vector.sub (cs, 0), twoI))
              end
            else loop (i + 1, FiniteField.frobenius (ff, cur, 1), FiniteField.add (ff, acc, cur))
        in
          loop (0, x, FiniteField.zero ff)
        end
      val halfExp = powInf (twoI, f - 1)
      fun sqrtFF (x : FiniteField.elt) : FiniteField.elt = FiniteField.pow (ff, x, halfExp)
      val dimV = e * f + 2

      (* Canonical reduction of x in K_pr^* -> (vMod2, normUnit mod pr^{2e+1}, bits : bool vector of len dimV) *)
      fun phiEncode (x : elt) : int * elt * bool vector =
        let
          val vx = valOf (eltVal (k, x, pr))
          val bit0 = vx mod 2 = 1
          val u0 = if vx = 0 then x else eltMul (k, x, eltPow (k, pi, IntInf.fromInt (~vx)))
          val u0Red = reduceModPrPow (k, pr, mp, pi, u0, mMod)
          val s0 = sqrtFF (modPr (k, u0Red, mp))
          val s0Lift = modPrLift (k, s0, mp)
          val s0SqInv = invModPrPow (k, pr, mp, pi, eltMul (k, s0Lift, s0Lift), mMod)
          val u1 = reduceModPrPow (k, pr, mp, pi, eltMul (k, u0Red, s0SqInv), mMod)
          val bits = Array.array (dimV, false)
          val () = Array.update (bits, 0, bit0)
          fun loopLevel (lvl : int, curU : elt) : elt =
            if lvl >= 2 * e then curU
            else
              let
                val diff1 = eltSub (k, curU, one k)
                val vDiff = case eltVal (k, diff1, pr) of NONE => mMod | SOME vv => vv
              in
                if vDiff > lvl then loopLevel (lvl + 1, curU)
                else
                  let
                    val cFF = modPr (k, eltDiv (k, diff1, Array.sub (piPows, lvl)), mp)
                  in
                    if lvl mod 2 = 0 then
                      let
                        val m = lvl div 2
                        val dLift = modPrLift (k, sqrtFF cFF, mp)
                        val sq = eltAdd (k, one k, eltMul (k, dLift, Array.sub (piPows, m)))
                        val sq2Inv = invModPrPow (k, pr, mp, pi, eltMul (k, sq, sq), mMod)
                        val nextU = reduceModPrPow (k, pr, mp, pi, eltMul (k, curU, sq2Inv), mMod)
                      in
                        loopLevel (lvl + 1, nextU)
                      end
                    else
                      let
                        val m = lvl div 2
                        val cs = FiniteField.toCoeffs (ff, cFF)
                        val () =
                          let
                            fun setB j =
                              if j >= f then ()
                              else
                                (let val bj = if j < Vector.length cs then Vector.sub (cs, j) <> zeroI else false in
                                   Array.update (bits, 1 + m * f + j, bj)
                                 end;
                                 setB (j + 1))
                          in
                            setB 0
                          end
                        val cLift = modPrLift (k, cFF, mp)
                        val fac = eltAdd (k, one k, eltMul (k, cLift, Array.sub (piPows, lvl)))
                        val facInv = invModPrPow (k, pr, mp, pi, fac, mMod)
                        val nextU = reduceModPrPow (k, pr, mp, pi, eltMul (k, curU, facInv), mMod)
                      in
                        loopLevel (lvl + 1, nextU)
                      end
                  end
              end
          val uTop = loopLevel (1, u1)
          val diffTop = eltSub (k, uTop, one k)
          val vTop = case eltVal (k, diffTop, pr) of NONE => mMod | SOME vv => vv
          val topBit =
            if vTop > 2 * e then false
            else
              let
                val cTop = modPr (k, eltDiv (k, diffTop, Array.sub (piPows, 2 * e)), mp)
              in
                traceF2 (FiniteField.divF (ff, cTop, alpha0Sq)) = 1
              end
          val () = Array.update (bits, dimV - 1, topBit)
        in
          (if bit0 then 1 else 0, u1, Array.vector bits)
        end

      fun leadBit (bv : bool vector) : int option =
        let
          fun go i =
            if i >= dimV then NONE
            else if Vector.sub (bv, i) then SOME i
            else go (i + 1)
        in
          go 0
        end

      val (_, _, bitsA) = phiEncode aIn
      val (_, _, bitsB) = phiEncode bIn
      val isZeroB = leadBit bitsB = NONE
      val isZeroA = leadBit bitsA = NONE
    in
      if isZeroA orelse isZeroB then 1
      else
        (* Check if a is unramified square root: only last bit is true *)
        let
          fun isOnlyLastBit bv =
            let
              fun chk i =
                if i >= dimV - 1 then Vector.sub (bv, dimV - 1)
                else if Vector.sub (bv, i) then false
                else chk (i + 1)
            in
              chk 0
            end
        in
          if isOnlyLastBit bitsA then
            if Vector.sub (bitsB, 0) then ~1 else 1
          else if isOnlyLastBit bitsB then
            if Vector.sub (bitsA, 0) then ~1 else 1
          else
            let
              (* Normalize a into a0 with v_pr(a0) in {0, 1} and no even levels < 2e *)
              val va = valOf (eltVal (k, aIn, pr))
              val uA = if va = 0 then aIn else eltMul (k, aIn, eltPow (k, pi, IntInf.fromInt (~va)))
              val uARed = reduceModPrPow (k, pr, mp, pi, uA, mMod)
              (* Strip squares from uARed so it is 1 + c * pi^{2m+1} or 1 *)
              fun stripUnitSquares u =
                let
                  val s = modPrLift (k, sqrtFF (modPr (k, u, mp)), mp)
                  val u1 = reduceModPrPow (k, pr, mp, pi,
                    eltMul (k, u, invModPrPow (k, pr, mp, pi, eltMul (k, s, s), mMod)), mMod)
                  fun loopEven lvl cur =
                    if lvl >= 2 * e then cur
                    else
                      let
                        val df = eltSub (k, cur, one k)
                        val vd = case eltVal (k, df, pr) of NONE => mMod | SOME vv => vv
                      in
                        if vd > lvl then loopEven (lvl + 1) cur
                        else if lvl mod 2 = 1 then cur
                        else
                          let
                            val cFF = modPr (k, eltDiv (k, df, Array.sub (piPows, lvl)), mp)
                            val dLift = modPrLift (k, sqrtFF cFF, mp)
                            val sq = eltAdd (k, one k, eltMul (k, dLift, Array.sub (piPows, lvl div 2)))
                            val nxt = reduceModPrPow (k, pr, mp, pi,
                              eltMul (k, cur, invModPrPow (k, pr, mp, pi, eltMul (k, sq, sq), mMod)), mMod)
                          in
                            loopEven (lvl + 1) nxt
                          end
                      end
                in
                  loopEven 1 u1
                end
              val (aNorm, isVal1) =
                if va mod 2 = 1 then
                  (eltMul (k, pi, stripUnitSquares uARed), true)
                else
                  (stripUnitSquares uARed, false)

              (* Build norm function N(x + y * omega) *)
              val normPolyParams : {a1 : elt, a0 : elt} =
                if isVal1 then {a1 = zero k, a0 = eltNeg (k, aNorm)}
                else
                  let
                    val df = eltSub (k, aNorm, one k)
                    val kOdd = valOf (eltVal (k, df, pr))
                    val m = (kOdd - 1) div 2
                    val piM = Array.sub (piPows, m)
                    val cPi = eltDiv (k, df, Array.sub (piPows, 2 * m))
                  in
                    {a1 = eltDiv (k, fromIntElt (k, twoI), piM), a0 = eltNeg (k, cPi)}
                  end
              fun normXY (x : elt, y : elt) : elt =
                (* x^2 - a1 * x * y + a0 * y^2 *)
                let
                  val x2 = eltMul (k, x, x)
                  val xy = eltMul (k, #a1 normPolyParams, eltMul (k, x, y))
                  val y2 = eltMul (k, #a0 normPolyParams, eltMul (k, y, y))
                in
                  eltAdd (k, eltSub (k, x2, xy), y2)
                end

              (* Group Gaussian elimination over K_pr^x / (K_pr^x)^2 *)
              val pivots : (int * elt) option array = Array.array (dimV, NONE)
              val rank = ref 0
              fun reduceWithPivots (zIn : elt) : elt * bool vector =
                let
                  fun normToRep z =
                    let
                      val vz = valOf (eltVal (k, z, pr))
                      val (z0, mRed) =
                        if vz mod 2 = 0 then
                          (eltMul (k, z, eltPow (k, pi, IntInf.fromInt (~vz))), mMod)
                        else
                          (eltMul (k, z, eltPow (k, pi, IntInf.fromInt (1 - vz))), mMod + 1)
                    in
                      reduceModPrPow (k, pr, mp, pi, z0, mRed)
                    end
                  fun go z =
                    let
                      val zRep = normToRep z
                      val (_, _, bv) = phiEncode zRep
                    in
                      case leadBit bv of
                        NONE => (zRep, bv)
                      | SOME i =>
                          case Array.sub (pivots, i) of
                            NONE => (zRep, bv)
                          | SOME (_, pivZ) => go (eltMul (k, zRep, pivZ))
                    end
                in
                  go zIn
                end
              fun insertNorm z =
                if !rank >= dimV - 1 then ()
                else if isZeroElt z then ()
                else
                  let val (zRep, bv) = reduceWithPivots z in
                    case leadBit bv of
                      NONE => ()
                    | SOME i =>
                        (Array.update (pivots, i, SOME (i, zRep));
                         rank := !rank + 1)
                  end

              val ffBasis = List.tabulate (f, fn j =>
                modPrLift (k, FiniteField.fromCoeffs (ff, Vector.tabulate (j + 1, fn i =>
                  if i = j then oneI else zeroI)), mp))
              val () = insertNorm (normXY (zero k, one k))
              val () =
                let
                  fun loopR r =
                    if r > 2 * e orelse !rank >= dimV - 1 then ()
                    else
                      let
                        val piR = Array.sub (piPows, r)
                        fun loopJ [] = ()
                          | loopJ (bj :: rest) =
                              if !rank >= dimV - 1 then ()
                              else
                                let
                                  val y1 = eltMul (k, bj, piR)
                                in
                                  insertNorm (normXY (one k, y1));
                                  insertNorm (normXY (y1, one k));
                                  loopJ rest
                                end
                      in
                        loopJ ffBasis;
                        loopR (r + 1)
                      end
                in
                  loopR 0
                end
              val () =
                if !rank < dimV - 1 then
                  let
                    fun loopR r =
                      if r > e orelse !rank >= dimV - 1 then ()
                      else
                        let
                          val piR = Array.sub (piPows, r)
                          fun loopJ [] = ()
                            | loopJ (bj :: rest) =
                                let
                                  val x1 = eltAdd (k, one k, eltMul (k, bj, piR))
                                  fun loopS s =
                                    if s > e orelse !rank >= dimV - 1 then ()
                                    else
                                      let
                                        val piS = Array.sub (piPows, s)
                                        fun loopL [] = ()
                                          | loopL (bl :: restL) =
                                              if !rank >= dimV - 1 then ()
                                              else (insertNorm (normXY (x1, eltMul (k, bl, piS)));
                                                    loopL restL)
                                      in
                                        loopL ffBasis;
                                        loopS (s + 1)
                                      end
                                in
                                  loopS 0;
                                  loopJ rest
                                end
                        in
                          loopJ ffBasis;
                          loopR (r + 1)
                        end
                  in
                    loopR 1
                  end
                else ()
              val () =
                if !rank < dimV - 1 then
                  let
                    val ffArr = Vector.fromList ffBasis
                    fun randElem (g0 : Random.gen) : elt * Random.gen =
                      let
                        fun loopR (r, g, acc) =
                          if r > 2 * e then (acc, g)
                          else
                            let
                              val piR = Array.sub (piPows, r)
                              fun loopJ (j, gj, accJ) =
                                if j >= f then (accJ, gj)
                                else
                                  let val (bit, gj') = Random.int (0, 1) gj in
                                    if bit = 1 then
                                      loopJ (j + 1, gj', eltAdd (k, accJ, eltMul (k, Vector.sub (ffArr, j), piR)))
                                    else loopJ (j + 1, gj', accJ)
                                  end
                              val (acc', g') = loopJ (0, g, acc)
                            in
                              loopR (r + 1, g', acc')
                            end
                      in
                        loopR (0, g0, zero k)
                      end
                    fun randLoop (tries, g) =
                      if tries >= 2000 orelse !rank >= dimV - 1 then ()
                      else
                        let
                          val (rx, g1) = randElem g
                          val (ry, g2) = randElem g1
                        in
                          if not (isZeroElt rx) orelse not (isZeroElt ry) then
                            insertNorm (normXY (rx, ry))
                          else ();
                          randLoop (tries + 1, g2)
                        end
                  in
                    randLoop (0, Random.fromSeed 0w51713)
                  end
                else ()
              val (_, remBV) = reduceWithPivots bIn
            in
              case leadBit remBV of
                NONE => 1
              | SOME _ => ~1
            end
        end
    end

  fun hilbertAtPr (k : t, a : elt, b : elt, pr : prime_ideal) : int =
    if isZeroElt a orelse isZeroElt b then
      MathError.raiseError (MathError.Domain, "Nf.hilbert", "arguments must be nonzero")
    else
      let
        val () = checkPrimeIdeal ("Nf.hilbert", pr)
      in
        if #p pr = twoI then
          hilbert2 (k, pr, a, b)
        else
          let
            val p = #p pr
            val f = #f pr
            val va = valOf (eltVal (k, a, pr))
            val vb = valOf (eltVal (k, b, pr))
            val pi = findUniformizer (k, pr)
            val u = if va = 0 then a else eltMul (k, a, eltPow (k, pi, IntInf.fromInt (~va)))
            val v = if vb = 0 then b else eltMul (k, b, eltPow (k, pi, IntInf.fromInt (~vb)))
            val mp = modPrInit (k, pr)
            val ff = #ff mp
            val q = powInf (p, f)
            val halfQMinus1 = IntInf.quot (IntInf.- (q, oneI), twoI)
            fun legendrePr x =
              let
                val xFF = modPr (k, x, mp)
                val s = FiniteField.pow (ff, xFF, halfQMinus1)
              in
                if s = FiniteField.one ff then 1 else ~1
              end
            val sign1 =
              if (va mod 2 <> 0) andalso (vb mod 2 <> 0) andalso (IntInf.mod (halfQMinus1, twoI) = oneI)
              then ~1 else 1
            val sign2 = if vb mod 2 <> 0 then legendrePr u else 1
            val sign3 = if va mod 2 <> 0 then legendrePr v else 1
          in
            sign1 * sign2 * sign3
          end
      end

  fun hilbert (k : t, a : elt, b : elt, prOpt : prime_ideal option) : int =
    if isZeroElt a orelse isZeroElt b then
      MathError.raiseError (MathError.Domain, "Nf.hilbert", "arguments must be nonzero")
    else
      case prOpt of
        SOME pr => hilbertAtPr (k, a, b, pr)
      | NONE =>
          let
            val sa = eltSign (k, a)
            val sb = eltSign (k, b)
            val r1 = #r1 k
            fun countNeg (i, cnt) =
              if i >= r1 then cnt
              else if Vector.sub (sa, i) = ~1 andalso Vector.sub (sb, i) = ~1 then
                countNeg (i + 1, cnt + 1)
              else countNeg (i + 1, cnt)
          in
            if countNeg (0, 0) mod 2 = 1 then ~1 else 1
          end

  fun isLocalPower (k : t, pr : prime_ideal, a : elt, nIn : int) : bool =
    let
      val () = checkPrimeIdeal ("Nf.isLocalPower", pr)
    in
      if nIn = 0 then a = one k
      else if isZeroElt a then nIn > 0
      else
        let
          val nInf = IntInf.abs (IntInf.fromInt nIn)
        in
          if nInf = oneI then true
          else
            let
              val v = valOf (eltVal (k, a, pr))
            in
              if IntInf.rem (IntInf.fromInt v, nInf) <> zeroI then false
              else
                let
                  val p = #p pr
                  val e = #e pr
                  val f = #f pr
                  val pi = findUniformizer (k, pr)
                  val u = if v = 0 then a else eltMul (k, a, eltPow (k, pi, IntInf.fromInt (~v)))
                  val mp = modPrInit (k, pr)
                  val ff = #ff mp
                  val q = powInf (p, f)
                  val (rExp, nTame) =
                    case MathBits.valuation (nInf, p) of
                      NONE => (0, nInf)
                    | SOME (rv, rem) => (rv, rem)
                  val qMinus1 = IntInf.- (q, oneI)
                  val g = gcdInf (nTame, qMinus1)
                  val expTame = IntInf.quot (qMinus1, g)
                  val uFF = modPr (k, u, mp)
                  val tameOk = (FiniteField.pow (ff, uFF, expTame) = FiniteField.one ff)
                in
                  if not tameOk then false
                  else if rExp = 0 then true
                  else
                    let
                      (* Test if u is a p^r-th power in O_{K_pr}^* *)
                      val pInt = IntInf.toInt p handle Overflow => 0
                      val pMinus1 = IntInf.- (p, oneI)
                      val kThresh = if pInt > 0 then e div (pInt - 1) else 0
                      val precM = rExp * e + kThresh + 3
                      val piPows = Array.tabulate (precM + 1, fn j => eltPow (k, pi, IntInf.fromInt j))
                      val pInvExp = powInf (p, f - 1)
                      fun pRootFF x = FiniteField.pow (ff, x, pInvExp)
                      (* Make u = 1 mod pr *)
                      val s0 = modPrLift (k, FiniteField.pow (ff, uFF, powInf (p, (f - (rExp mod f)) mod f)), mp)
                      val s0P = powModPrPow (k, pr, mp, pi, s0, powInf (p, rExp), precM)
                      val u1 = reduceModPrPow (k, pr, mp, pi,
                        eltMul (k, u, invModPrPow (k, pr, mp, pi, s0P, precM)), precM)
                      val pDivPiE = eltDiv (k, fromIntElt (k, p), Array.sub (piPows, e))
                      val alpha0 = modPr (k, pDivPiE, mp)
                      val eInf = IntInf.fromInt e
                      val hasCrit = IntInf.rem (eInf, pMinus1) = zeroI
                      val critLvlInf = if hasCrit then IntInf.quot (IntInf.* (p, eInf), pMinus1) else zeroI
                      (* Extract possible p-th roots of curU up to curPrec, returning list of roots at prec (curPrec - e) *)
                      fun extractPRoots (curU : elt, curPrec : int, needAll : bool) : elt list =
                        let
                          fun step (lvl : int, remU : elt, wAcc : elt) : elt list =
                            if lvl >= curPrec then [reduceModPrPow (k, pr, mp, pi, wAcc, curPrec - e)]
                            else
                              let
                                val df = eltSub (k, remU, one k)
                                val vd = case eltVal (k, df, pr) of NONE => curPrec | SOME vv => vv
                                val isCritLvl = hasCrit andalso IntInf.fromInt lvl = critLvlInf
                              in
                                if vd > lvl andalso not isCritLvl then step (lvl + 1, remU, wAcc)
                                else
                                  let
                                    val cFF =
                                      if vd > lvl then FiniteField.zero ff
                                      else modPr (k, eltDiv (k, df, Array.sub (piPows, lvl)), mp)
                                  in
                                    if lvl > e + kThresh then
                                      (* 1 + c * pi^lvl = (1 + (c / alpha0) * pi^{lvl - e})^p mod pi^{lvl+1} *)
                                      let
                                        val dFF = FiniteField.divF (ff, cFF, alpha0)
                                        val dLift = modPrLift (k, dFF, mp)
                                        val fac = eltAdd (k, one k, eltMul (k, dLift, Array.sub (piPows, lvl - e)))
                                        val facP = powModPrPow (k, pr, mp, pi, fac, p, curPrec)
                                        val nxtU = reduceModPrPow (k, pr, mp, pi,
                                          eltMul (k, remU, invModPrPow (k, pr, mp, pi, facP, curPrec)), curPrec)
                                        val nxtW = reduceModPrPow (k, pr, mp, pi, eltMul (k, wAcc, fac), curPrec)
                                      in
                                        step (lvl + 1, nxtU, nxtW)
                                      end
                                    else if isCritLvl then
                                      (* Solve x^p + alpha0 * x = cFF in F_{p^f} *)
                                      let
                                        val m = IntInf.toInt (IntInf.quot (IntInf.fromInt lvl, p))
                                        val fBase = List.tabulate (f, fn j =>
                                          FiniteField.fromCoeffs (ff, Vector.tabulate (j + 1, fn i =>
                                            if i = j then oneI else zeroI)))
                                        val aRows = List.tabulate (f, fn rowIdx =>
                                          Vector.tabulate (f, fn colIdx =>
                                            let
                                              val ej = List.nth (fBase, colIdx)
                                              val img = FiniteField.add (ff, FiniteField.pow (ff, ej, p),
                                                          FiniteField.mul (ff, alpha0, ej))
                                              val cs = FiniteField.toCoeffs (ff, img)
                                            in
                                              if rowIdx < Vector.length cs then Vector.sub (cs, rowIdx) else zeroI
                                            end))
                                        val rhsCs = FiniteField.toCoeffs (ff, cFF)
                                        val rhsVec = Vector.tabulate (f, fn i =>
                                          if i < Vector.length rhsCs then Vector.sub (rhsCs, i) else zeroI)
                                      in
                                        case fpSolve (f, f, aRows, rhsVec, p) of
                                          NONE => []
                                        | SOME (x0, ker) =>
                                            let
                                              val sols =
                                                case ker of
                                                  [] => [x0]
                                                | k0 :: _ =>
                                                    if not needAll then [x0]
                                                    else if pInt > 0 then
                                                      List.tabulate (pInt, fn t =>
                                                        Vector.tabulate (f, fn i =>
                                                          IntInf.mod (IntInf.+ (Vector.sub (x0, i),
                                                            IntInf.* (IntInf.fromInt t, Vector.sub (k0, i))), p)))
                                                    else [x0]
                                            in
                                              List.concat (List.map (fn sVec =>
                                                let
                                                  val sFF = FiniteField.fromCoeffs (ff, sVec)
                                                  val sLift = modPrLift (k, sFF, mp)
                                                  val fac = eltAdd (k, one k, eltMul (k, sLift, Array.sub (piPows, m)))
                                                  val facP = powModPrPow (k, pr, mp, pi, fac, p, curPrec)
                                                  val nxtU = reduceModPrPow (k, pr, mp, pi,
                                                    eltMul (k, remU, invModPrPow (k, pr, mp, pi, facP, curPrec)), curPrec)
                                                  val nxtW = reduceModPrPow (k, pr, mp, pi, eltMul (k, wAcc, fac), curPrec)
                                                in
                                                  step (lvl + 1, nxtU, nxtW)
                                                end) sols)
                                            end
                                      end
                                    else if pInt > 0 andalso lvl mod pInt = 0 andalso (not hasCrit orelse IntInf.< (IntInf.fromInt lvl, critLvlInf)) then
                                      let
                                        val m = lvl div pInt
                                        val dLift = modPrLift (k, pRootFF cFF, mp)
                                        val fac = eltAdd (k, one k, eltMul (k, dLift, Array.sub (piPows, m)))
                                        val facP = powModPrPow (k, pr, mp, pi, fac, p, curPrec)
                                        val nxtU = reduceModPrPow (k, pr, mp, pi,
                                          eltMul (k, remU, invModPrPow (k, pr, mp, pi, facP, curPrec)), curPrec)
                                        val nxtW = reduceModPrPow (k, pr, mp, pi, eltMul (k, wAcc, fac), curPrec)
                                      in
                                        step (lvl + 1, nxtU, nxtW)
                                      end
                                    else []
                                  end
                              end
                        in
                          step (1, curU, one k)
                        end
                      fun checkPR (0, _) = true
                        | checkPR (remR, cands) =
                            let
                              val curP = remR * e + kThresh + 3
                              val nextCands = List.concat (List.map (fn c => extractPRoots (c, curP, remR > 1)) cands)
                            in
                              if List.null nextCands then false
                              else checkPR (remR - 1, nextCands)
                            end
                    in
                      checkPR (rExp, [u1])
                    end
                end
            end
        end
    end

  (* ---- eltIsSquare & eltIsPower ---- *)

  fun eltIsPower (k : t, a : elt, nIn : int) : elt option =
    if nIn = 0 then
      MathError.raiseError (MathError.Domain, "Nf.eltIsPower", "exponent cannot be 0")
    else if isZeroElt a then
      if nIn > 0 then SOME (zero k) else NONE
    else
      let
        val nInf = IntInf.abs (IntInf.fromInt nIn)
        val aBase = if nIn < 0 then eltInv (k, a) else a
      in
        if nInf = oneI then SOME aBase
        else if aBase = one k then SOME (one k)
        else if aBase = eltNeg (k, one k) andalso IntInf.rem (nInf, twoI) = oneI then SOME aBase
        else
          let
            val nEven = IntInf.rem (nInf, twoI) = zeroI
            val realFilter =
              if nEven andalso #r1 k > 0 then
                Vector.all (fn s => s = 1) (eltSign (k, aBase))
              else true
          in
            if not realFilter then NONE
            else
              let
                val nm = eltNorm (k, aBase)
                val absNum = IntInf.abs (Rational.num nm)
                val den = Rational.den nm
                val fac = FactorInt.factorInt nInf
                fun expandPrimes ([], acc) = List.rev acc
                  | expandPrimes ((q, e) :: rest, acc) =
                      let
                        fun rep (0, aAcc) = expandPrimes (rest, aAcc)
                          | rep (m, aAcc) = rep (m - 1, q :: aAcc)
                      in
                        rep (e, acc)
                      end
                val primeSteps = expandPrimes (#factors fac, [])
                fun checkNormForPrime (q : IntInf.int) : bool =
                  let
                    fun okPos (v : IntInf.int) : bool =
                      if v = oneI then true
                      else if IntInf.>= (q, IntInf.fromInt (MathBits.bitLength v)) then false
                      else isSome (MathBits.isPower (v, SOME (IntInf.toInt q)))
                  in
                    okPos absNum andalso okPos den
                  end
                val normOk =
                  (not (nEven andalso Rational.sign nm < 0))
                  andalso List.all (fn (q, _) => checkNormForPrime q) (#factors fac)
              in
                if not normOk then NONE
                else
                  let
                    (* Quick modular check at 3 small unramified primes *)
                    val (_, denA) = clearEltDenom aBase
                    fun modFilter (p, count) =
                      if count >= 3 then true
                      else
                        let val pNext = Prime.nextPrime (IntInf.+ (p, oneI)) in
                          if IntInf.rem (#index k, pNext) = zeroI orelse
                             IntInf.rem (denA, pNext) = zeroI orelse
                             IntInf.rem (absNum, pNext) = zeroI orelse
                             IntInf.rem (nInf, pNext) = zeroI then
                            modFilter (pNext, count)
                          else
                            let
                              val prs = primeDec (k, pNext)
                              val ok = List.all (fn pr =>
                                let
                                  val mp = modPrInit (k, pr)
                                  val q1 = IntInf.- (powInf (pNext, #f pr), oneI)
                                  val g = gcdInf (nInf, q1)
                                  val aFF = modPr (k, aBase, mp)
                                in
                                  FiniteField.pow (#ff mp, aFF, IntInf.quot (q1, g)) = FiniteField.one (#ff mp)
                                end) prs
                            in
                              if ok then modFilter (pNext, count + 1) else false
                            end
                        end
                  in
                    if not (modFilter (twoI, 0)) then NONE
                    else
                      let
                        val degK = #deg k
                        val qLim = IntInf.max (twoI, IntInf.fromInt (512 div Int.max (1, degK)))
                        fun solveSteps (cur : elt, []) : elt option = SOME cur
                          | solveSteps (cur, q :: rest) =
                              let
                                val () =
                                  if IntInf.> (q, qLim) then
                                    MathError.raiseError (MathError.Budget, "Nf.eltIsPower",
                                      "prime exponent too large for polynomial root finding")
                                  else ()
                                val qInt = IntInf.toInt q
                                val poly = Vector.tabulate (qInt + 1, fn i =>
                                  if i = 0 then eltNeg (k, cur)
                                  else if i = qInt then one k
                                  else zero k)
                                val rts = rootsPoly (k, poly)
                                fun tryRoots [] = NONE
                                  | tryRoots (r :: rs) =
                                      case solveSteps (r, rest) of
                                        SOME ans => SOME ans
                                      | NONE => tryRoots rs
                              in
                                tryRoots rts
                              end
                      in
                        solveSteps (aBase, primeSteps)
                      end
                  end
              end
          end
      end

  fun eltIsSquare (k : t, a : elt) : elt option = eltIsPower (k, a, 2)

  (* ---- rootsOf1 & weilHeight ---- *)

  fun cycloPoly (m : int) : IntPoly.t =
    (* Compute Phi_m(x) via x^m - 1 divided by Phi_d for d | m, d < m *)
    let
      val divs = FactorInt.divisors (IntInf.fromInt m)
      val phis = Array.array (m + 1, IntPoly.one)
      fun fill i =
        if i >= Vector.length divs then Array.sub (phis, m)
        else
          let
            val d = IntInf.toInt (Vector.sub (divs, i))
            val xdMinus1 = IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn j =>
              if j = 0 then IntInf.~ oneI else if j = d then oneI else zeroI))
            fun divProper (j, acc) =
              if j >= i then acc
              else
                let val dj = IntInf.toInt (Vector.sub (divs, j)) in
                  if d mod dj = 0 then
                    divProper (j + 1, Option.valOf (IntPoly.exactDiv (acc, Array.sub (phis, dj))))
                  else divProper (j + 1, acc)
                end
            val pd = divProper (0, xdMinus1)
          in
            Array.update (phis, d, pd);
            fill (i + 1)
          end
    in
      fill 0
    end

  fun rootsOf1 (k : t) : int * elt =
    if #r1 k > 0 then (2, eltNeg (k, one k))
    else
      let
        val n = #deg k
        val nInf = IntInf.fromInt n
        val discT = IntPoly.disc (#pol k)
        fun getBound (p, cnt, acc) =
          if cnt >= 3 then acc
          else
            let val pNext = Prime.nextPrime (IntInf.+ (p, oneI)) in
              if IntInf.rem (discT, pNext) = zeroI then getBound (pNext, cnt, acc)
              else
                let
                  val (_, facs) = PolyCtx.factorModPrime (pNext, #pol k)
                  val gLocal = List.foldl (fn ((fi, _), g) =>
                    let val pf1 = IntInf.- (powInf (pNext, IntPoly.degree fi), oneI) in
                      if g = zeroI then pf1 else gcdInf (g, pf1)
                    end) zeroI facs
                  val nextAcc = if acc = zeroI then gLocal else gcdInf (acc, gLocal)
                in
                  getBound (pNext, cnt + 1, nextAcc)
                end
            end
        val mBound = getBound (twoI, 0, zeroI)
        fun vpInt (x : IntInf.int, p : IntInf.int) : int =
          case MathBits.valuation (x, p) of
            NONE => 0
          | SOME (v, _) => v
        (* 2-part: phi(2^b) = 2^{b-1} | n => b <= 1 + v_2(n) and 2^b | mBound *)
        val maxB2 = Int.min (1 + vpInt (nInf, twoI), vpInt (mBound, twoI))
        fun step2 (b, curOrd, curZ) =
          if b > maxB2 then (curOrd, curZ)
          else
            case eltIsSquare (k, curZ) of
              NONE => (curOrd, curZ)
            | SOME nxt => step2 (b + 1, curOrd * 2, nxt)
        val (ord2, z2) = step2 (2, 2, eltNeg (k, one k))
        (* Odd primes q: phi(q^b) = (q - 1) * q^{b-1} | n => q = d + 1 for d | n *)
        val nDivs = FactorInt.divisors nInf
        fun loopDivs (i, ordAcc, zAcc) =
          if i >= Vector.length nDivs then (ordAcc, zAcc)
          else
            let
              val d = Vector.sub (nDivs, i)
              val q = IntInf.+ (d, oneI)
            in
              if IntInf.<= (q, twoI) orelse not (Prime.isPrime q) orelse IntInf.rem (mBound, q) <> zeroI then
                loopDivs (i + 1, ordAcc, zAcc)
              else
                let
                  val qInt = IntInf.toInt q
                  val phiQP = ratPolyToKPoly (k, RatPoly.fromIntPoly (cycloPoly qInt))
                in
                  case rootsPoly (k, phiQP) of
                    [] => loopDivs (i + 1, ordAcc, zAcc)
                  | z0 :: _ =>
                      let
                        val maxBQ = Int.min (1 + vpInt (nInf, q), vpInt (mBound, q))
                        fun stepQ (b, curQOrd, curZ) =
                          if b > maxBQ then (curQOrd, curZ)
                          else
                            case eltIsPower (k, curZ, qInt) of
                              NONE => (curQOrd, curZ)
                            | SOME nxt => stepQ (b + 1, curQOrd * qInt, nxt)
                        val (qOrd, zQ) = stepQ (2, qInt, z0)
                      in
                        loopDivs (i + 1, ordAcc * qOrd, eltMul (k, zAcc, zQ))
                      end
                end
            end
      in
        loopDivs (0, ord2, z2)
      end

  fun weilHeight (reqPrec : int) (k : t, a : elt) : RealBall.t =
    if isZeroElt a then RealBall.zero
    else
      let
        val prec = Int.max (reqPrec, 64)
        val mRat = mulMatrixRat (k, a)
        val minP = RatMat.minPoly mRat
        val (pInt, _) = RatPoly.clearDenom minP
        val pp = IntPoly.primitivePart pInt
        val cd = IntPoly.lead pp
        val d = IntPoly.degree pp
        val cRoots = PolyFactor.rootsComplex (prec + 32) (RatPoly.fromIntPoly pp)
        val logSum = List.foldl (fn ((z, _), acc) =>
          let
            val absZ = ComplexBall.abs prec z
            val t =
              if RealBall.provablyLe (absZ, RealBall.one) then RealBall.zero
              else RealBall.max prec (RealBall.zero, RealElem.ln prec absZ)
          in
            RealBall.add prec (acc, t)
          end) (RealElem.ln prec (RealBall.fromIntInf cd)) cRoots
      in
        RealBall.divide prec (logSum, RealBall.fromInt d)
      end

  (* ---- Polynomial Reduction: polTschirnhaus, polRed*, modReverse, bestApprNf ---- *)

  fun modReverse (a : RatPoly.t, modulus : RatPoly.t) : RatPoly.t =
    let
      val n = RatPoly.degree modulus
    in
      if n < 1 then
        MathError.raiseError (MathError.Domain, "Nf.modReverse", "modulus must have degree >= 1")
      else
        let
          val a0 = ratPolyRem (a, modulus)
          val cols = Array.tabulate (n, fn _ => RatPoly.zero)
          val () =
            let
              fun build (j, cur) =
                if j >= n then ()
                else
                  (Array.update (cols, j, cur);
                   build (j + 1, ratPolyRem (RatPoly.mul (cur, a0), modulus)))
            in
              build (0, RatPoly.one)
            end
          val mat = RatMat.fromRows (Vector.tabulate (n, fn i =>
            Vector.tabulate (n, fn j => RatPoly.coeff (Array.sub (cols, j), i))))
          val rhs = RatMat.fromRows (Vector.tabulate (n, fn i =>
            Vector.fromList [if i = 1 then Rational.one else Rational.zero]))
        in
          case RatMat.solveRightOpt (mat, rhs) of
            NONE => MathError.raiseError (MathError.Domain, "Nf.modReverse",
                      "polynomial does not generate the quotient field")
          | SOME sol =>
              RatPoly.fromCoeffs (Vector.tabulate (n, fn i => RatMat.sub (sol, i, 0)))
        end
    end

  fun polTschirnhaus (rng : Random.gen, poly : IntPoly.t) : IntPoly.t * Random.gen =
    let
      val (t, _) = normalizeMonicPoly poly
      val () =
        if IntPoly.degree (IntPoly.gcd (t, IntPoly.deriv t)) > 0 then
          MathError.raiseError (MathError.Domain, "Nf.polTschirnhaus",
            "polynomial must be squarefree")
        else ()
      val n = IntPoly.degree t
      val comp = IntMat.companion t
      fun tryGen (r0, tries) =
        if tries >= 1000 then
          MathError.raiseError (MathError.Budget, "Nf.polTschirnhaus",
            "failed to find a squarefree Tschirnhaus transform")
        else
        let
          val bound = if tries < 5 then 3 else 6
          fun drawCoeffs (i, r, acc) =
            if i >= n then (Vector.fromList (List.rev acc), r)
            else
              let val (c, r') = Random.int (~bound, bound) r in
                drawCoeffs (i + 1, r', IntInf.fromInt c :: acc)
              end
          val (cs, r1) = drawCoeffs (0, r0, [])
          val nonConst =
            let
              fun chk i = if i >= n then false else if Vector.sub (cs, i) <> zeroI then true else chk (i + 1)
            in
              chk 1
            end
        in
          if not nonConst then tryGen (r1, tries + 1)
          else
            let
              (* Matrix of A(comp) *)
              fun hornerMat (i, acc) =
                if i < 0 then acc
                else
                  let
                    val ci = IntMat.scale (Vector.sub (cs, i), IntMat.identity n)
                  in
                    hornerMat (i - 1, IntMat.add (IntMat.mul (acc, comp), ci))
                  end
              val aMat = hornerMat (n - 1, IntMat.zero (n, n))
              val q = IntMat.charPoly aMat
            in
              if IntPoly.degree q = n andalso IntPoly.disc q <> zeroI then (q, r1)
              else tryGen (r1, tries + 1)
            end
        end
    in
      tryGen (rng, 0)
    end

  (* Canonicalize sign P(x) vs (-1)^d P(-x) and compare two polynomials *)
  fun canonicalizePolySign (p : IntPoly.t) : IntPoly.t * bool =
    let
      val d = IntPoly.degree p
      val pNeg = IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
        if (d - i) mod 2 = 1 then IntInf.~ (IntPoly.coeff (p, i))
        else IntPoly.coeff (p, i)))
      fun cmpSign i =
        if i < 0 then false
        else
          let
            val ci = IntPoly.coeff (p, i)
            val ni = IntPoly.coeff (pNeg, i)
          in
            if ci = ni then cmpSign (i - 1)
            else IntInf.< (ni, ci)
          end
    in
      if cmpSign (d - 1) then (pNeg, true) else (p, false)
    end

  fun cmpPolRedCanon (a : IntPoly.t, b : IntPoly.t) : order =
    let
      val da = IntPoly.degree a
      val db = IntPoly.degree b
    in
      case Int.compare (da, db) of
        LESS => LESS
      | GREATER => GREATER
      | EQUAL =>
          let
            fun go i =
              if i < 0 then EQUAL
              else
                let
                  val ca = IntPoly.coeff (a, i)
                  val cb = IntPoly.coeff (b, i)
                in
                  case IntInf.compare (IntInf.abs ca, IntInf.abs cb) of
                    LESS => LESS
                  | GREATER => GREATER
                  | EQUAL =>
                      case IntInf.compare (ca, cb) of
                        EQUAL => go (i - 1)
                      | ord => ord
                end
          in
            go (da - 1)
          end
    end

  fun polRedOrderCore (t : IntPoly.t, den : IntInf.int, h : IntMat.t) : IntPoly.t list =
    let
      val n = IntPoly.degree t
      val prec = 128
      val (_, r1, r2, rootsVec) = computeRootsAndSign (t, prec)
      val basisPolys = Vector.tabulate (n, fn j =>
        RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
          Rational.make (IntMat.sub (h, i, j), den))))
      val (minkMat, _) = computeMinkowskiAndT2 (prec, r1, r2, rootsVec, basisPolys)
      val u = lllBallCols prec {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} minkMat
      val hu = IntMat.mul (h, u)
      fun minPolyOfCol j =
        let
          val pRat = RatPoly.fromCoeffs (Vector.tabulate (n, fn i =>
            Rational.make (IntMat.sub (hu, i, j), den)))
          val pMat =
            let
              val comp = RatMat.fromIntMat (IntMat.companion t)
              val dp = RatPoly.degree pRat
              fun horner (i, acc) =
                if i < 0 then acc
                else
                  let val ci = RatMat.scale (RatPoly.coeff (pRat, i), RatMat.identity n) in
                    horner (i - 1, RatMat.add (RatMat.mul (acc, comp), ci))
                  end
            in
              if dp < 0 then RatMat.scale (Rational.zero, RatMat.identity n)
              else horner (dp, RatMat.scale (Rational.zero, RatMat.identity n))
            end
          val mpRat = RatMat.minPoly pMat
          val (mpInt, _) = RatPoly.clearDenom mpRat
        in
          if IntPoly.degree mpInt = 1 andalso IntPoly.coeff (mpInt, 0) <> zeroI then
            IntPoly.x
          else #1 (canonicalizePolySign mpInt)
        end
      val raw = List.tabulate (n, minPolyOfCol)
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, acc) =
            if List.exists (fn y => y = x) acc then dedup (xs, acc)
            else dedup (xs, x :: acc)
    in
      dedup (raw, [])
    end

  fun polRed (poly : IntPoly.t) : IntPoly.t list =
    let
      val res = computeMaximalOrder (poly, NONE, false)
    in
      polRedOrderCore (#monicPol res, #den res, #h res)
    end

  fun polRedOrd (poly : IntPoly.t) : IntPoly.t list =
    let
      val (t, _) = normalizeMonicPoly poly
      val n = IntPoly.degree t
    in
      polRedOrderCore (t, oneI, IntMat.identity n)
    end

  fun evalT2Ball (prec : int, t2Mat : BallLinAlg.real_mat, coords : IntInf.int vector) : RealBall.t =
    let
      val n = Vector.length coords
      fun loopI (i, acc) =
        if i >= n then acc
        else
          let val ci = Vector.sub (coords, i) in
            if ci = zeroI then loopI (i + 1, acc)
            else
              let
                val ciBall = RealBall.fromIntInf ci
                fun loopJ (j, rowAcc) =
                  if j >= n then rowAcc
                  else
                    let val cj = Vector.sub (coords, j) in
                      if cj = zeroI then loopJ (j + 1, rowAcc)
                      else
                        loopJ (j + 1, RealBall.add prec (rowAcc,
                          RealBall.mul prec (BallLinAlg.realSub (t2Mat, i, j),
                            RealBall.fromIntInf cj)))
                    end
              in
                loopI (i + 1, RealBall.add prec (acc, RealBall.mul prec (ciBall, loopJ (0, RealBall.zero))))
              end
          end
    in
      loopI (0, RealBall.zero)
    end

  fun polRedBestOrAbs (poly : IntPoly.t, exactAbs : bool) : IntPoly.t * RatPoly.t =
    let
      val (t, lc) = normalizeMonicPoly poly
      val n = IntPoly.degree t
      val () =
        if not (PolyFactor.isIrreducibleInt t) then
          MathError.raiseError (MathError.NotIrreducible,
            if exactAbs then "Nf.polRedAbs" else "Nf.polRedBest",
            "polynomial must be irreducible over Q")
        else ()
    in
      if n = 1 then
        (IntPoly.x, RatPoly.const (Rational.make (IntInf.~ (IntPoly.coeff (t, 0)), lc)))
      else
        let
          val res = computeMaximalOrder (t, NONE, false)
          val k = buildNfFromHnf (#monicPol res, #den res, #h res, #index res,
                                  #fieldDisc res, #uncertified res, 128)
          val prec = #prec k
          val t2Mat = #t2 k
          val thetaElt = algToBasis (k, RatPoly.x)
          fun candFromVec (v : IntInf.int vector)
                : (IntPoly.t * RatPoly.t * RealBall.t) option =
            let
              val e = Elt (Vector.map Rational.fromIntInf v)
              val mRat = mulMatrixRat (k, e)
              val mpRat = RatMat.minPoly mRat
            in
              if RatPoly.degree mpRat <> n then NONE
              else
                let
                  val (mpInt, _) = RatPoly.clearDenom mpRat
                  val (mpCanon, negated) = canonicalizePolySign mpInt
                  val eCanon = if negated then eltNeg (k, e) else e
                  val alphaPoly = basisToAlg (k, eCanon)
                  val t2Val = evalT2Ball (prec, t2Mat, v)
                in
                  SOME (mpCanon, alphaPoly, t2Val)
                end
            end

          fun betterCand (p1, a1, t2_1) (p2, a2, t2_2) =
            if p1 = p2 then (p1, a1, t2_1)
            else
              let
                fun cmpAt pr =
                  let
                    val kPr = if pr > prec then newPrec (k, pr) else k
                    val e1 = algToBasis (kPr, a1)
                    val e2 = algToBasis (kPr, a2)
                    val v1 = Vector.map Rational.num (toCoords e1)
                    val v2 = Vector.map Rational.num (toCoords e2)
                    val b1 = evalT2Ball (pr, #t2 kPr, v1)
                    val b2 = evalT2Ball (pr, #t2 kPr, v2)
                  in
                    case RealBall.compare (b1, b2) of
                      SOME LESS => LESS
                    | SOME GREATER => GREATER
                    | _ =>
                        if pr < 512 then cmpAt (pr * 2)
                        else cmpPolRedCanon (p1, p2)
                  end
              in
                case RealBall.compare (t2_1, t2_2) of
                  SOME LESS => (p1, a1, t2_1)
                | SOME GREATER => (p2, a2, t2_2)
                | _ =>
                    case cmpAt (prec * 2) of
                      GREATER => (p2, a2, t2_2)
                    | _ => (p1, a1, t2_1)
              end

          val (tCanon, tNegated) = canonicalizePolySign t
          val initAlpha = if tNegated then RatPoly.neg RatPoly.x else RatPoly.x
          val initBest = (tCanon, initAlpha, evalT2Ball (prec, t2Mat, Vector.map Rational.num (toCoords thetaElt)))
          val cands1 = List.mapPartial (fn j =>
            candFromVec (Vector.tabulate (n, fn i => if i = j then oneI else zeroI))) (List.tabulate (n, fn j => j))
          val cands2 = List.concat (List.tabulate (n, fn i =>
            List.tabulate (n - i - 1, fn off =>
              let val j = i + 1 + off in
                [candFromVec (Vector.tabulate (n, fn m => if m = i orelse m = j then oneI else zeroI)),
                 candFromVec (Vector.tabulate (n, fn m => if m = i then oneI else if m = j then IntInf.~ oneI else zeroI))]
              end)))
          val allSmall = cands1 @ (List.mapPartial (fn x => x) (List.concat cands2))
          val best0 = List.foldl (fn (c, best) => betterCand c best) initBest allSmall

          val (bestPol, bestAlpha, _) =
            if not exactAbs orelse n > 10 then best0
            else
              let
                val scaleBits = 52
                val scaleFactor = RealBall.fromIntInf (powInf (twoI, scaleBits))
                val gramInt = IntMat.tabulate (n, n, fn (i, j) =>
                  let
                    val entry = BallLinAlg.realSub (t2Mat, i, j)
                    val scaled = RealBall.mul prec (entry, scaleFactor)
                  in
                    case RealBall.roundInt scaled of
                      SOME iv => iv
                    | NONE =>
                        if RealBall.isFinite scaled then BigFloat.roundInt (RealBall.mid scaled)
                        else zeroI
                  end)
                val (_, _, bestT2) = best0
                val boundInt =
                  let
                    val upper = RealBall.upper prec (RealBall.mul prec (bestT2, scaleFactor))
                    val bInt = RealBall.ceil (RealBall.fromBigFloat upper)
                    val bVal = Option.getOpt (bInt, IntInf.fromInt 1000000000)
                    val slack = IntInf.max (IntInf.fromInt (n * n * 4), IntInf.quot (bVal, IntInf.fromInt 1000))
                  in
                    IntInf.+ (bVal, slack)
                  end
                val minimRes = Lattice.qfMinim {gram = gramInt, boundOpt = SOME boundInt, maxVecsOpt = SOME 20000}
                val best1 = List.foldl (fn (v, acc) =>
                  case candFromVec v of
                    NONE => acc
                  | SOME c => betterCand c acc) best0 (#vectors minimRes)
              in
                best1
              end

          (* Reverse map: alpha(theta_T) = theta_best => revMap(theta_best) = theta_T (and / lc if non-monic) *)
          val revMap = modReverse (bestAlpha, RatPoly.fromIntPoly t)
          val revFinal = if lc = oneI then revMap else RatPoly.scale (Rational.make (oneI, lc), revMap)
        in
          (bestPol, revFinal)
        end
    end

  fun polRedBest (poly : IntPoly.t) : IntPoly.t * RatPoly.t = polRedBestOrAbs (poly, false)
  fun polRedAbs (poly : IntPoly.t) : IntPoly.t * RatPoly.t = polRedBestOrAbs (poly, true)

  fun bestApprNf (reqPrec : int) (k : t, z : ComplexBall.t, bound : IntInf.int) : elt =
    if IntInf.< (bound, oneI) then
      MathError.raiseError (MathError.Domain, "Nf.bestApprNf", "denominator bound must be >= 1")
    else
      let
        val n = #deg k
        val prec = Int.max (reqPrec, #prec k)
        val k' = if prec > #prec k then newPrec (k, prec) else k
        val r1 = #r1 k'
        val r2 = #r2 k'
        val rootsVec = #roots k'
        val zIsReal = RealBall.containsZero (ComplexBall.im z)
        val r0 =
          if r1 > 0 andalso (zIsReal orelse r2 = 0) then Vector.sub (rootsVec, 0)
          else if r2 > 0 then Vector.sub (rootsVec, r1)
          else Vector.sub (rootsVec, 0)
        val w0Vals = Vector.map (fn wj => evalRatPolyComplex (prec, wj, r0)) (#zk k')
        val weightExp = Int.min (Int.max (prec div 2, prec - 48), 512)
        val wScale = RealBall.fromIntInf (powInf (twoI, weightExp))
        val cols = n + 1
        val rows = 2 + cols
        val mat = BallLinAlg.realFromRows (Vector.tabulate (rows, fn r =>
          Vector.tabulate (cols, fn c =>
            if r = 0 then
              if c < n then RealBall.mul prec (wScale, ComplexBall.re (Vector.sub (w0Vals, c)))
              else RealBall.mul prec (wScale, RealBall.neg (ComplexBall.re z))
            else if r = 1 then
              if c < n then RealBall.mul prec (wScale, ComplexBall.im (Vector.sub (w0Vals, c)))
              else RealBall.mul prec (wScale, RealBall.neg (ComplexBall.im z))
            else if r - 2 = c then RealBall.one
            else RealBall.zero)))
        val u = lllBallCols prec {delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)} mat
        fun checkCol j =
          if j >= cols then NONE
          else
            let val q = IntMat.sub (u, n, j) in
              if q <> zeroI andalso IntInf.<= (IntInf.abs q, bound) then
                let
                  val sgn = if IntInf.< (q, zeroI) then IntInf.~ oneI else oneI
                  val qPos = IntInf.abs q
                in
                  SOME (Elt (Vector.tabulate (n, fn i =>
                    Rational.make (IntInf.* (sgn, IntMat.sub (u, i, j)), qPos))))
                end
              else checkCol (j + 1)
            end
      in
        case checkCol 0 of
          SOME e => e
        | NONE =>
            let
              val bestJ =
                let
                  fun go (j, bestIdx, bestAbsQ) =
                    if j >= cols then bestIdx
                    else
                      let val q = IntInf.abs (IntMat.sub (u, n, j)) in
                        if q <> zeroI andalso (bestIdx < 0 orelse IntInf.< (q, bestAbsQ)) then
                          go (j + 1, j, q)
                        else go (j + 1, bestIdx, bestAbsQ)
                      end
                in
                  go (0, ~1, zeroI)
                end
            in
              if bestJ < 0 then zero k'
              else
                let
                  val q = IntMat.sub (u, n, bestJ)
                  val sgn = if IntInf.< (q, zeroI) then IntInf.~ oneI else oneI
                  val qPos = IntInf.abs q
                in
                  Elt (Vector.tabulate (n, fn i =>
                    Rational.make (IntInf.* (sgn, IntMat.sub (u, i, bestJ)), qPos)))
                end
            end
      end

  (* ---- Morphisms, Composita, Splitting Fields, Subfields, Galois ---- *)

  fun isIncl (k1 : t, k2 : t) : RatPoly.t list =
    let
      val n1 = #deg k1
      val n2 = #deg k2
    in
      if n2 mod n1 <> 0 then []
      else if #r1 k1 = 0 andalso #r1 k2 > 0 then []
      else
        let
          val qPow = n2 div n1
          val d1Pow = powInf (IntInf.abs (#fieldDisc k1), qPow)
        in
          if IntInf.rem (IntInf.abs (#fieldDisc k2), d1Pow) <> zeroI then []
          else if n1 * n2 <= 80 then
            let
              val p1K2 = ratPolyToKPoly (k2, RatPoly.fromIntPoly (#pol k1))
              val rts = rootsPoly (k2, p1K2)
            in
              List.map (fn r => basisToAlg (k2, r)) rts
            end
          else
            let
              (* Complex embedding + LLL root search for large degrees *)
              val prec = Int.max (128, 32 * n2 + 128)
              val k1' = if prec > #prec k1 then newPrec (k1, prec) else k1
              val k2' = if prec > #prec k2 then newPrec (k2, prec) else k2
              val r0IsReal = (#r1 k2' > 0)
              fun collectCands (curK1 : t) : ComplexBall.t list =
                let
                  val rts1 = #roots curK1
                  val len1 = Vector.length rts1
                  fun collect (i, acc) =
                    if i >= len1 then List.rev acc
                    else
                      let val zi = Vector.sub (rts1, i) in
                        if i < #r1 curK1 then collect (i + 1, zi :: acc)
                        else if r0IsReal then collect (i + 1, acc)
                        else collect (i + 1, ComplexBall.conj zi :: zi :: acc)
                      end
                in
                  collect (0, [])
                end
              val t1Cands = collectCands k1'
              val t2R = RatPoly.fromIntPoly (#pol k2')
              val t1R = RatPoly.fromIntPoly (#pol k1')
              fun evalRatPolyModT2 (p : RatPoly.t, arg : RatPoly.t) : RatPoly.t =
                let
                  val dp = RatPoly.degree p
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else
                      let val ci = RatPoly.const (RatPoly.coeff (p, i)) in
                        horner (i - 1, ratPolyRem (RatPoly.add (RatPoly.mul (acc, arg), ci), t2R))
                      end
                in
                  if dp < 0 then RatPoly.zero else horner (dp, RatPoly.zero)
                end
              fun tryTarget (pUse : int, curK2 : t) (beta : ComplexBall.t) : RatPoly.t option =
                let
                  val cand = bestApprNf pUse (curK2, beta, oneI)
                  val candAlg = basisToAlg (curK2, cand)
                in
                  if RatPoly.isZero (evalRatPolyModT2 (t1R, candAlg)) then SOME candAlg
                  else NONE
                end
              fun dedupPolys ([], acc) = List.rev acc
                | dedupPolys (p :: ps, acc) =
                    if List.exists (fn q => q = p) acc then dedupPolys (ps, acc)
                    else dedupPolys (ps, p :: acc)
              val found1 = dedupPolys (List.mapPartial (tryTarget (prec, k2')) t1Cands, [])
              val found =
                if List.null found1 orelse List.length found1 >= n1 then found1
                else
                  let
                    val prec2 = prec * 2
                    val k1'' = newPrec (k1', prec2)
                    val k2'' = newPrec (k2', prec2)
                    val found2 = List.mapPartial (tryTarget (prec2, k2'')) (collectCands k1'')
                  in
                    dedupPolys (found1 @ found2, [])
                  end
            in
              if not (List.null found) then found
              else
                let
                  val p1K2 = ratPolyToKPoly (k2', RatPoly.fromIntPoly (#pol k1'))
                in
                  List.map (fn r => basisToAlg (k2', r)) (rootsPoly (k2', p1K2))
                end
            end
        end
    end

  fun isIsom (k1 : t, k2 : t) : RatPoly.t list =
    if #deg k1 <> #deg k2 orelse #r1 k1 <> #r1 k2 orelse #fieldDisc k1 <> #fieldDisc k2 then []
    else isIncl (k1, k2)

  fun galoisConj (k : t) : RatPoly.t list = isIsom (k, k)

  fun galoisApply (k : t, auto : RatPoly.t, x : elt) : elt =
    let
      val tR = RatPoly.fromIntPoly (#pol k)
      val xP = basisToAlg (k, x)
      val dx = RatPoly.degree xP
      fun horner (i, acc) =
        if i < 0 then acc
        else
          let val ci = RatPoly.const (RatPoly.coeff (xP, i)) in
            horner (i - 1, ratPolyRem (RatPoly.add (RatPoly.mul (acc, auto), ci), tR))
          end
      val img = if dx < 0 then RatPoly.zero else horner (dx, RatPoly.zero)
    in
      algToBasis (k, img)
    end

  fun compositum (p1In : IntPoly.t, p2In : IntPoly.t)
        : {poly : IntPoly.t, emb1 : RatPoly.t, emb2 : RatPoly.t, k : int} list =
    let
      val (p1, lc1) = normalizeMonicPoly p1In
      val (p2, lc2) = normalizeMonicPoly p2In
      val () =
        if IntPoly.degree (IntPoly.gcd (p1, IntPoly.deriv p1)) > 0 orelse
           IntPoly.degree (IntPoly.gcd (p2, IntPoly.deriv p2)) > 0 then
          MathError.raiseError (MathError.Domain, "Nf.compositum",
            "input polynomials must be squarefree")
        else ()
      val d1 = IntPoly.degree p1
      val d2 = IntPoly.degree p2
      val degProd = d1 * d2
      fun nextK kVal =
        if kVal = 1 then ~1
        else if kVal < 0 then (~kVal) + 1
        else ~kVal
      fun findK kVal =
        let
          (* R(z) = Res_y(p1(y), p2(z - kVal * y)) *)
          val xs = Vector.tabulate (degProd + 1, fn i => Rational.fromInt i)
          val ys = Vector.tabulate (degProd + 1, fn i =>
            let
              val zVal = IntInf.fromInt i
              val arg = IntPoly.fromCoeffs (Vector.fromList [zVal, IntInf.fromInt (~kVal)])
              val qSub = IntPoly.subst (p2, arg)
            in
              Rational.fromIntInf (IntPoly.resultant (p1, qSub))
            end)
          val rRat = RatPoly.interpolate (xs, ys)
          val (rInt, _) = RatPoly.clearDenom rRat
          val rMon = IntPoly.primitivePart rInt
        in
          if IntPoly.degree (IntPoly.gcd (rMon, IntPoly.deriv rMon)) = 0 then (kVal, rMon)
          else findK (nextK kVal)
        end
      val (kUsed, rRes) = findK 1
      val (_, facs) = PolyFactor.factorIntPoly rRes
      val p1Rat = RatPoly.fromIntPoly p1
      val p2Rat = RatPoly.fromIntPoly p2
      fun extractComp ((cPoly, _) : IntPoly.t * int) =
        let
          val cMonic = if IntPoly.lead cPoly = oneI then cPoly else IntPoly.toMonic cPoly
          val kc = buildNfFromHnf (cMonic, oneI, IntMat.identity (IntPoly.degree cMonic),
                                   oneI, IntPoly.disc cMonic, [], 64)
          val fctx = fieldCtx kc
          val zElt = algToBasis (kc, RatPoly.x)
          (* p1(y) and p2(z - kUsed * y) in kc[y] *)
          val p1K = ratPolyToKPoly (kc, p1Rat)
          val p2K =
            let
              val arg = Vector.fromList [zElt, fromIntElt (kc, IntInf.fromInt (~kUsed))]
              val pRing = PolyCtx.polyRingCtx (#ring fctx)
              val dp = IntPoly.degree p2
              fun horner (i, acc) =
                if i < 0 then acc
                else
                  let val ci = Vector.fromList [fromIntElt (kc, IntPoly.coeff (p2, i))] in
                    horner (i - 1, #add pRing (#mul pRing (acc, arg), ci))
                  end
            in
              horner (dp, Vector.fromList [])
            end
          val g = PolyCtx.gcd fctx (p1K, p2K)
          val (_, gMonic) = makeMonicKPoly (fctx, g)
          val alphaElt = eltNeg (kc, Vector.sub (gMonic, 0))
          val betaElt = eltSub (kc, zElt, eltMul (kc, fromIntElt (kc, IntInf.fromInt kUsed), alphaElt))
          val emb1 = if lc1 = oneI then basisToAlg (kc, alphaElt)
                     else RatPoly.scale (Rational.make (oneI, lc1), basisToAlg (kc, alphaElt))
          val emb2 = if lc2 = oneI then basisToAlg (kc, betaElt)
                     else RatPoly.scale (Rational.make (oneI, lc2), basisToAlg (kc, betaElt))
        in
          {poly = cMonic, emb1 = emb1, emb2 = emb2, k = kUsed}
        end
    in
      List.map extractComp facs
    end

  fun splittingField (poly : IntPoly.t, degBoundOpt : int option) : IntPoly.t =
    let
      val () =
        if IntPoly.degree poly < 1 then
          MathError.raiseError (MathError.Domain, "Nf.splittingField",
            "polynomial must have degree >= 1")
        else ()
      val (_, facs) = PolyFactor.factorIntPoly poly
      val nonLin = List.filter (fn (f, _) => IntPoly.degree f >= 2) facs
      fun checkBound d =
        case degBoundOpt of
          NONE => ()
        | SOME maxD =>
            if d > maxD then
              MathError.raiseError (MathError.Budget, "Nf.splittingField",
                "splitting field degree exceeds bound")
            else ()
    in
      case nonLin of
        [] => IntPoly.x
      | (f0, _) :: _ =>
          let
            val (c0, _) = normalizeMonicPoly f0
            val () = checkBound (IntPoly.degree c0)
            fun loop (curC : IntPoly.t) : IntPoly.t =
              let
                val k = init {poly = curC, prec = 64, partialMaxOrder = true}
                val degC = degree k
                val pK = ratPolyToKPoly (k, RatPoly.fromIntPoly poly)
                val (_, facsK) = factorPoly (k, pK)
                val remK = List.filter (fn (h, _) => PolyCtx.degree h >= 2) facsK
              in
                case remK of
                  [] => #1 (polRedBest curC)
                | (h, _) :: _ =>
                    let
                      val dh = PolyCtx.degree h
                      val newDeg = degC * dh
                      val () = checkBound newDeg
                      val theta = algToBasis (k, RatPoly.x)
                      fun nextS s = if s = 0 then 1 else if s > 0 then ~s else (~s) + 1
                      fun findPrim s =
                        let
                          val shift = eltMul (k, fromIntElt (k, IntInf.fromInt s), theta)
                          val hShifted = if s = 0 then h else substShiftK (k, h, eltNeg (k, shift))
                          val nm = normOfKPoly (k, hShifted)
                          val g = RatPoly.gcd (nm, RatPoly.deriv nm)
                        in
                          if RatPoly.degree g > 0 then findPrim (nextS s)
                          else
                            let
                              val (nmInt, _) = RatPoly.clearDenom nm
                              val (nmMon, _) = normalizeMonicPoly nmInt
                            in
                              nmMon
                            end
                        end
                      val nextC = findPrim 0
                    in
                      loop nextC
                    end
              end
          in
            loop c0
          end
    end

  (* ---- Subfields: Kluners-van Hoeij Principal Subfields ---- *)

  fun subfieldLattice (k : t) : {deg : int, basis : RatMat.t} list =
    let
      val n = #deg k
      val tRat = RatPoly.fromIntPoly (#pol k)
      val tK = ratPolyToKPoly (k, tRat)
      val (_, facs) = factorPoly (k, tK)
      val nonLin = List.filter (fn (h, _) =>
        PolyCtx.degree h >= 2 orelse
        (PolyCtx.degree h = 1 andalso eltNeg (k, Vector.sub (h, 0)) <> algToBasis (k, RatPoly.x))) facs
      val fctx = fieldCtx k
      val r = #ring fctx
      val pRing = PolyCtx.polyRingCtx r

      (* E_j = { u in K : u(y) - u(theta) = 0 mod h_j(y) } in O_K-coordinates *)
      fun principalSubfield (hj : elt PolyCtx.poly) : RatMat.t =
        let
          val dh = PolyCtx.degree hj
          val yPoly = Vector.fromList [zero k, one k]
          (* Build y^m mod hj for m = 0..n-1 *)
          val yPows = Array.array (n, Vector.fromList [one k])
          val () =
            let
              fun build m =
                if m >= n then ()
                else
                  let
                    val prev = Array.sub (yPows, m - 1)
                    val prod = #mul pRing (prev, yPoly)
                    val (_, rem) = PolyCtx.divRem fctx (prod, hj)
                  in
                    Array.update (yPows, m, rem);
                    build (m + 1)
                  end
            in
              if n > 1 then build 1 else ()
            end
          val wVec = #zk k
          val wInY = Vector.tabulate (n, fn colIdx =>
            let
              val wPol = Vector.sub (wVec, colIdx)
              fun sumTerms (m, acc) =
                if m >= n then acc
                else
                  let val cm = RatPoly.coeff (wPol, m) in
                    if Rational.isZero cm then sumTerms (m + 1, acc)
                    else
                      let
                        val cElt = fromRationalElt (k, cm)
                        val term = PolyCtx.normalize r (Vector.map (fn a => eltMul (k, cElt, a)) (Array.sub (yPows, m)))
                      in
                        sumTerms (m + 1, PolyCtx.add r (acc, term))
                      end
                  end
            in
              sumTerms (0, Vector.fromList [])
            end)
          (* Matrix of n * dh rows and n columns in Q *)
          val rows = Vector.tabulate (n * dh, fn rowIdx =>
            let
              val coeffIdx = rowIdx div n
              val basisIdx = rowIdx mod n
            in
              Vector.tabulate (n, fn colIdx =>
                let
                  val ym = Vector.sub (wInY, colIdx)
                  val cYm = if coeffIdx < Vector.length ym then Vector.sub (ym, coeffIdx) else zero k
                  val Elt coords = cYm
                  val valAtBasis = Vector.sub (coords, basisIdx)
                in
                  if coeffIdx = 0 andalso basisIdx = colIdx then
                    Rational.- (valAtBasis, Rational.one)
                  else valAtBasis
                end)
            end)
        in
          RatMat.transpose (RatMat.rightKer (RatMat.fromRows rows))
        end

      val qMat = RatMat.fromRows (Vector.fromList [Vector.tabulate (n, fn i =>
        if i = 0 then Rational.one else Rational.zero)])
      val kMat = RatMat.identity n
      val principals = List.map (fn (hj, _) => principalSubfield hj) nonLin
      fun sameSubspace (a : RatMat.t, b : RatMat.t) : bool =
        RatMat.rows a = RatMat.rows b andalso
        RatMat.rows (RatMat.intersect (a, b)) = RatMat.rows a
      fun insertUnique (m : RatMat.t, acc : {deg : int, basis : RatMat.t} list) =
        let val d = RatMat.rows m in
          if List.exists (fn x => #deg x = d andalso sameSubspace (#basis x, m)) acc then acc
          else {deg = d, basis = m} :: acc
        end
      val initList = List.foldl (fn (m, acc) => insertUnique (m, acc))
                       [{deg = n, basis = kMat}, {deg = 1, basis = qMat}] principals
      fun closeIntersections (work : {deg : int, basis : RatMat.t} list,
                              known : {deg : int, basis : RatMat.t} list) =
        case work of
          [] => known
        | w :: rest =>
            let
              val newOnes = List.foldl (fn (x, acc) =>
                let
                  val inter = RatMat.intersect (#basis w, #basis x)
                  val d = RatMat.rows inter
                in
                  if d >= 1 andalso d < #deg w andalso d < #deg x andalso
                     not (List.exists (fn y => #deg y = d andalso sameSubspace (#basis y, inter)) known) andalso
                     not (List.exists (fn y => #deg y = d andalso sameSubspace (#basis y, inter)) acc)
                  then {deg = d, basis = inter} :: acc
                  else acc
                end) [] known
            in
              closeIntersections (rest @ newOnes, known @ newOnes)
            end
    in
      closeIntersections (initList, initList)
    end

  fun subfieldDefPoly (k : t, sub : {deg : int, basis : RatMat.t}) : IntPoly.t * RatPoly.t =
    let
      val n = #deg k
      val d = #deg sub
      val mat = #basis sub
    in
      if d = 1 then (IntPoly.x, RatPoly.zero)
      else if d = n then (#pol k, RatPoly.x)
      else
        let
          val (intMat, _) = RatMat.clearDenom mat
          val hBasis = IntMat.hnf intMat
          val cols = Vector.tabulate (d, fn j =>
            Elt (Vector.tabulate (n, fn i => Rational.fromIntInf (IntMat.sub (hBasis, j, i)))))
          fun tryElt (e : elt) : (IntPoly.t * RatPoly.t) option =
            let
              val mRat = mulMatrixRat (k, e)
              val mpRat = RatMat.minPoly mRat
            in
              if RatPoly.degree mpRat <> d then NONE
              else
                let
                  val (mpInt, _) = RatPoly.clearDenom mpRat
                  val mpPrim = IntPoly.primitivePart mpInt
                  val (mpMon, lc) = normalizeMonicPoly mpPrim
                  val eAlg = if lc = oneI then basisToAlg (k, e)
                             else RatPoly.scale (Rational.fromIntInf lc, basisToAlg (k, e))
                in
                  SOME (mpMon, eAlg)
                end
            end
          fun searchSingle j =
            if j >= d then NONE
            else
              case tryElt (Vector.sub (cols, j)) of
                SOME res => SOME res
              | NONE => searchSingle (j + 1)
          fun searchComb (c1, c2, rng) =
            let
              fun build (i, r, acc) =
                if i >= d then (acc, r)
                else
                  let val (kInt, r') = Random.int (~c1, c1) r in
                    build (i + 1, r', eltAdd (k, acc,
                      eltMul (k, fromIntElt (k, IntInf.fromInt kInt), Vector.sub (cols, i))))
                  end
              val (cand, rng') = build (0, rng, zero k)
            in
              case tryElt cand of
                SOME res => res
              | NONE => searchComb (c1 + (if c2 mod 4 = 0 then 1 else 0), c2 + 1, rng')
            end
          val (pRaw, embRaw) =
            case searchSingle 0 of
              SOME res => res
            | NONE => searchComb (1, 1, Random.fromSeed 0w99)
          (* Reduce defining polynomial via polRedBest and compose embedding *)
          val (pBest, revMap) = polRedBest pRaw
          (* revMap satisfies pRaw(revMap(z)) = 0 mod pBest(z); forward map is modReverse(revMap, pBest) *)
          val fwdMap = modReverse (revMap, RatPoly.fromIntPoly pBest)
          val tR = RatPoly.fromIntPoly (#pol k)
          val df = RatPoly.degree fwdMap
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = RatPoly.const (RatPoly.coeff (fwdMap, i)) in
                horner (i - 1, ratPolyRem (RatPoly.add (RatPoly.mul (acc, embRaw), ci), tR))
              end
          val embBest = if df < 0 then RatPoly.zero else horner (df, RatPoly.zero)
        in
          (pBest, embBest)
        end
    end

  fun subfields (k : t, degOpt : int option) : (IntPoly.t * RatPoly.t) list =
    let
      val n = #deg k
      val all = subfieldLattice k
      val filtered =
        case degOpt of
          NONE => all
        | SOME d =>
            if d < 1 orelse n mod d <> 0 then []
            else List.filter (fn s => #deg s = d) all
      val res = List.map (fn s => subfieldDefPoly (k, s)) filtered
      fun sortSubs xs =
        let
          fun cmp ((p1, _), (p2, _)) =
            case Int.compare (IntPoly.degree p1, IntPoly.degree p2) of
              EQUAL => cmpPolRedCanon (p1, p2)
            | ord => ord
          fun split [] = ([], [])
            | split [a] = ([a], [])
            | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
          fun merge ([], ys) = ys
            | merge (xs0, []) = xs0
            | merge (a :: as0, b :: bs0) =
                case cmp (a, b) of
                  GREATER => b :: merge (a :: as0, bs0)
                | _ => a :: merge (as0, b :: bs0)
          fun msort [] = []
            | msort [a] = [a]
            | msort l = let val (a, b) = split l in merge (msort a, msort b) end
        in
          msort xs
        end
    in
      sortSubs res
    end

  fun subfieldsMax (k : t) : (IntPoly.t * RatPoly.t) list =
    let
      val n = #deg k
      val all = List.filter (fn s => #deg s < n) (subfieldLattice k)
      fun isSub (a : RatMat.t, b : RatMat.t) : bool =
        RatMat.rows (RatMat.intersect (a, b)) = RatMat.rows a
      val maximal = List.filter (fn s =>
        not (List.exists (fn s2 => #deg s2 > #deg s andalso isSub (#basis s, #basis s2)) all)) all
    in
      List.map (fn s => subfieldDefPoly (k, s)) maximal
    end

  fun subfieldsCm (k : t) : (IntPoly.t * RatPoly.t) option =
    if #r1 k > 0 then NONE
    else
      let
        val all = subfieldLattice k
        val evenSubs = List.filter (fn s => #deg s >= 2 andalso #deg s mod 2 = 0) all
        (* Sort decreasing by degree *)
        fun sortDesc [] = []
          | sortDesc [a] = [a]
          | sortDesc xs =
              let
                fun split [] = ([], [])
                  | split [a] = ([a], [])
                  | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
                fun merge ([], ys) = ys
                  | merge (xs0, []) = xs0
                  | merge (a :: as0, b :: bs0) =
                      if #deg a >= #deg b then a :: merge (as0, b :: bs0)
                      else b :: merge (a :: as0, bs0)
                val (l, r) = split xs
              in
                merge (sortDesc l, sortDesc r)
              end
        fun isCmSub (pSub : IntPoly.t) : bool =
          let
            val kf = init {poly = pSub, prec = 128, partialMaxOrder = true}
          in
            if #r1 kf <> 0 then false
            else
              let
                val autos = galoisConj kf
                val prec = #prec kf
                val rs = #roots kf
                val r2 = #r2 kf
                fun isComplexConj (tau : RatPoly.t) : bool =
                  if tau = RatPoly.x then false
                  else
                    let
                      val tau2 = galoisApply (kf, tau, algToBasis (kf, tau))
                    in
                      if basisToAlg (kf, tau2) <> RatPoly.x then false
                      else
                        let
                          fun chk i =
                            if i >= r2 then true
                            else
                              let
                                val ri = Vector.sub (rs, i)
                                val img = evalRatPolyComplex (prec, tau, ri)
                              in
                                ComplexBall.overlaps (img, ComplexBall.conj ri) andalso chk (i + 1)
                              end
                        in
                          chk 0
                        end
                    end
              in
                List.exists isComplexConj autos
              end
          end
        fun findFirst [] = NONE
          | findFirst (s :: rest) =
              let val (pSub, embSub) = subfieldDefPoly (k, s) in
                if isCmSub pSub then SOME (pSub, embSub)
                else findFirst rest
              end
      in
        findFirst (sortDesc evenSubs)
      end
end
