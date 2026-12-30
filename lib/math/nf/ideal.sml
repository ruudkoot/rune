(* Fractional and integral ideals of `O_K`: HNF and two-element forms,
   ideal arithmetic, Dedekind-Kummer and Buchmann-Lenstra prime decomposition,
   ideal factorization, Chinese remainder theorem, ray-modulus unit groups
   `(O_K / m)^*` (`idealstar` / `ideallog`), principal units, Frobenius and
   higher ramification groups, LLL reduction, and bounded-norm enumeration.

   Implements: IDEAL *)

structure Ideal :> IDEAL =
struct
  (* ---- Types ---- *)

  datatype t = Idl of {
    hnf : IntMat.t,
    den : IntInf.int
  }

  type modulus = t * bool vector

  type res_field = {
    pr : Nf.prime_ideal,
    hPr : IntMat.t,
    freeCols : int vector,
    ff : FiniteField.field,
    fwdMat : IntInf.int vector vector,
    invMat : IntInf.int vector vector
  }

  type u1_ctx = {
    pr : Nf.prime_ideal,
    e : int,
    peHnf : IntMat.t,
    rf : res_field,
    tauPows : Nf.elt vector,
    mCount : int,
    basisGens : Nf.elt vector,
    basisInvs : Nf.elt vector,
    snfU : IntMat.t,
    cyc : IntInf.int list,
    snfGens : Nf.elt list
  }

  type prime_pow_ctx = {
    pr : Nf.prime_ideal,
    e : int,
    peHnf : IntMat.t,
    rf : res_field,
    tameOrd : IntInf.int,
    tameFactors : (IntInf.int * int) list,
    tamePrimFF : FiniteField.elt,
    tameGen : Nf.elt,
    u1 : u1_ctx
  }

  type bid = {
    deg : int,
    r1 : int,
    idealMod : t,
    archMask : bool vector,
    primeComps : prime_pow_ctx list,
    archIndices : int list,
    snfU : IntMat.t,
    cyc : IntInf.int list,
    abGrp : AbelianGroup.t,
    gens : Nf.elt list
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

  (* ---- Small integer and F_p helpers ---- *)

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

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Ideal.invMod",
          "element not invertible modulo modulus")
      else IntInf.mod (u, m)
    end

  fun vpVal (n : IntInf.int, p : IntInf.int) : int =
    case MathBits.valuation (n, p) of
      NONE => 0
    | SOME (v, _) => v

  fun invUnimodular (u : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows u
    in
      if n = 0 then IntMat.zero (0, 0)
      else
        case RatMat.invOpt (RatMat.fromIntMat u) of
          NONE => MathError.raiseError (MathError.Singular, "Ideal.invUnimodular",
                    "matrix is not invertible")
        | SOME invR =>
            let
              val (numM, den) = RatMat.clearDenom invR
            in
              if den = oneI then numM
              else IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (numM, i, j), den))
            end
    end

  (* Incremental row-echelon nullspace over F_p for n columns *)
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
                            (Array.update (row, j,
                               IntInf.mod (IntInf.- (Array.sub (row, j),
                                 IntInf.* (v, Array.sub (pRow, j))), p));
                             subCols (j + 1))
                      in
                        subCols c;
                        loop (c + 1)
                      end
                  | NONE =>
                      let
                        val inv = invMod (v, p)
                        fun normCols j =
                          if j >= n then ()
                          else
                            (Array.update (row, j,
                               IntInf.mod (IntInf.* (Array.sub (row, j), inv), p));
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
                                  if factor <> zeroI then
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
                                  else ()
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
        MathError.raiseError (MathError.DivByZero, "Ideal.intPolyDivRemModP", "zero divisor mod p")
      else
        let
          val invLb = invMod (IntPoly.lead b0, p)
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

  (* ---- Element helpers ---- *)

  fun basisElt (k : Nf.t, j : int) : Nf.elt =
    let
      val n = Nf.degree k
    in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = j then Rational.one else Rational.zero))
    end

  fun fromIntElt (k : Nf.t, c : IntInf.int) : Nf.elt =
    let
      val n = Nf.degree k
    in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then Rational.fromIntInf c else Rational.zero))
    end

  fun fromRationalElt (k : Nf.t, q : Rational.t) : Nf.elt =
    let
      val n = Nf.degree k
    in
      Nf.fromCoords (Vector.tabulate (n, fn i =>
        if i = 0 then q else Rational.zero))
    end

  fun isZeroElt (x : Nf.elt) : bool =
    Vector.all Rational.isZero (Nf.toCoords x)

  fun allIntegral (x : Nf.elt) : bool =
    Vector.all Rational.isInt (Nf.toCoords x)

  fun clearEltDenom (x : Nf.elt) : IntInf.int vector * IntInf.int =
    let
      val cs = Nf.toCoords x
      val den = Vector.foldl (fn (c, acc) => lcmInf (acc, Rational.den c)) oneI cs
      val nums = Vector.map (fn c =>
        IntInf.* (Rational.num c, IntInf.quot (den, Rational.den c))) cs
    in
      (nums, den)
    end

  fun intVecToElt (v : IntInf.int vector) : Nf.elt =
    Nf.fromCoords (Vector.map Rational.fromIntInf v)

  fun scaledIntVecToElt (v : IntInf.int vector, den : IntInf.int) : Nf.elt =
    Nf.fromCoords (Vector.map (fn c => Rational.make (c, den)) v)

  fun mulMatrixInt (k : Nf.t, xVec : IntInf.int vector) : IntMat.t =
    let
      val n = Nf.degree k
      val xElt = intVecToElt xVec
      val cols = Vector.tabulate (n, fn j =>
        let
          val prod = Nf.eltMul (k, basisElt (k, j), xElt)
        in
          Vector.map Rational.num (Nf.toCoords prod)
        end)
    in
      IntMat.tabulate (n, n, fn (i, j) => Vector.sub (Vector.sub (cols, j), i))
    end

  (* ---- Canonical ideal representation ---- *)

  fun zeroIdeal (n : int) : t =
    Idl {hnf = IntMat.zero (n, n), den = oneI}

  fun isZeroIdl (Idl {hnf, ...} : t) : bool =
    IntMat.rows hnf = 0 orelse IntMat.sub (hnf, 0, 0) = zeroI

  fun checkFieldMatch (oper : string, k : Nf.t, Idl {hnf, ...} : t) : unit =
    if IntMat.rows hnf <> Nf.degree k orelse IntMat.cols hnf <> Nf.degree k then
      MathError.raiseError (MathError.DimensionMismatch, oper,
        "ideal dimension does not match number field degree")
    else ()

  fun canonicalizeHnf (n : int, h : IntMat.t, denIn : IntInf.int) : t =
    if IntMat.rows h <> n orelse IntMat.cols h < n orelse IntMat.sub (h, 0, 0) = zeroI then
      zeroIdeal n
    else
      let
        val (hPos, dPos) =
          if IntInf.< (denIn, zeroI) then (IntMat.neg h, IntInf.~ denIn)
          else (h, denIn)
        fun matGcd (i, j, g) =
          if g = oneI then oneI
          else if i >= n then g
          else if j >= n then matGcd (i + 1, i + 1, g)
          else matGcd (i, j + 1, gcdInf (g, IntMat.sub (hPos, i, j)))
        val g = matGcd (0, 0, dPos)
      in
        if g = oneI then Idl {hnf = hPos, den = dPos}
        else
          Idl {
            hnf = IntMat.tabulate (n, n, fn (i, j) => IntInf.quot (IntMat.sub (hPos, i, j), g)),
            den = IntInf.quot (dPos, g)
          }
      end

  fun canonicalizeMat (n : int, mat : IntMat.t, denIn : IntInf.int) : t =
    let
      val h = IntMat.colHnf mat
    in
      canonicalizeHnf (n, h, denIn)
    end

  fun colAsIntVec (h : IntMat.t, j : int) : IntInf.int vector =
    Vector.tabulate (IntMat.rows h, fn i => IntMat.sub (h, i, j))

  fun colAsElt (h : IntMat.t, den : IntInf.int, j : int) : Nf.elt =
    scaledIntVecToElt (colAsIntVec (h, j), den)

  fun isDiagonalScaled (h : IntMat.t, s : IntInf.int) : bool =
    let
      val n = IntMat.rows h
      fun chk (i, j) =
        if i >= n then true
        else if j >= n then chk (i + 1, 0)
        else
          let val expect = if i = j then s else zeroI in
            IntMat.sub (h, i, j) = expect andalso chk (i, j + 1)
          end
    in
      chk (0, 0)
    end

  fun checkPrimeIdeal (oper : string, pr : Nf.prime_ideal) : unit =
    if IntInf.< (#p pr, twoI) orelse not (Prime.isPrime (#p pr))
       orelse #e pr < 1 orelse #f pr < 1 then
      MathError.raiseError (MathError.NotPrime, oper, "invalid prime ideal")
    else ()

  (* ---- Construction and inspection ---- *)

  fun hnf (k : Nf.t, gens : Nf.elt list) : t =
    let
      val n = Nf.degree k
      val nz = List.filter (fn x => not (isZeroElt x)) gens
    in
      case nz of
        [] => zeroIdeal n
      | _ =>
          let
            val cleared = List.map clearEltDenom nz
            val d = List.foldl (fn ((_, dj), acc) => lcmInf (acc, dj)) oneI cleared
            val blocks = List.map (fn (vn, dj) =>
              let
                val mult = IntInf.quot (d, dj)
                val vScaled = if mult = oneI then vn else Vector.map (fn c => IntInf.* (c, mult)) vn
              in
                mulMatrixInt (k, vScaled)
              end) cleared
            val bigM = IntMat.concatBlocks (Vector.fromList [Vector.fromList blocks])
          in
            canonicalizeMat (n, bigM, d)
          end
    end

  fun fromTwoElt (k : Nf.t, a : Nf.elt, b : Nf.elt) : t =
    hnf (k, [a, b])

  fun fromInt (k : Nf.t, m : IntInf.int) : t =
    let
      val n = Nf.degree k
    in
      if m = zeroI then zeroIdeal n
      else Idl {hnf = IntMat.scale (IntInf.abs m, IntMat.identity n), den = oneI}
    end

  fun primeIdealHnf (k : Nf.t, pr : Nf.prime_ideal) : IntMat.t =
    let
      val p = #p pr
      val (gn, gd) = clearEltDenom (#gen pr)
    in
      if IntInf.rem (gd, p) = zeroI then
        let
          val Idl {hnf = h, den} = hnf (k, [fromIntElt (k, p), #gen pr])
        in
          if den = oneI then h
          else
            MathError.raiseError (MathError.Domain, "Ideal.fromPrime",
              "prime ideal generator is not integral")
        end
      else
        let
          val genInt =
            if gd = oneI then gn
            else
              let val invD = invMod (gd, p) in
                Vector.map (fn c => IntInf.mod (IntInf.* (c, invD), p)) gn
              end
          val mGen = mulMatrixInt (k, genInt)
        in
          colHnfModId (mGen, p)
        end
    end

  fun fromPrime (k : Nf.t, pr : Nf.prime_ideal) : t =
    let
      val () = checkPrimeIdeal ("Ideal.fromPrime", pr)
      val n = Nf.degree k
      val h = primeIdealHnf (k, pr)
    in
      canonicalizeHnf (n, h, oneI)
    end

  fun toMatrix (Idl {hnf, den} : t) : IntMat.t * IntInf.int = (hnf, den)

  fun norm (k : Nf.t, idl as Idl {hnf, den} : t) : Rational.t =
    let
      val () = checkFieldMatch ("Ideal.norm", k, idl)
      val n = Nf.degree k
    in
      if isZeroIdl idl then Rational.zero
      else
        let
          fun prodDiag (i, acc) =
            if i >= n then acc
            else prodDiag (i + 1, IntInf.* (acc, IntMat.sub (hnf, i, i)))
        in
          Rational.make (prodDiag (0, oneI), powInf (den, n))
        end
    end

  fun down (k : Nf.t, idl as Idl {hnf, den} : t) : Rational.t =
    let
      val () = checkFieldMatch ("Ideal.down", k, idl)
    in
      if isZeroIdl idl then Rational.zero
      else Rational.make (IntMat.sub (hnf, 0, 0), den)
    end

  fun isIdeal (k : Nf.t, mat : RatMat.t) : bool =
    let
      val n = Nf.degree k
    in
      if RatMat.rows mat <> n then false
      else
        let
          val (mInt, _) = RatMat.clearDenom mat
          val h = IntMat.colHnf mInt
          val r = IntMat.cols h
        in
          if r = 0 then true
          else if r <> n then false
          else
            let
              fun divUpper (vec : IntInf.int vector) : bool =
                let
                  val c = Array.array (n, zeroI)
                  fun loop j =
                    if j < 0 then true
                    else
                      let
                        fun sumUpper (m, acc) =
                          if m >= n then acc
                          else sumUpper (m + 1,
                            IntInf.+ (acc, IntInf.* (IntMat.sub (h, j, m), Array.sub (c, m))))
                        val rhs = IntInf.- (Vector.sub (vec, j), sumUpper (j + 1, zeroI))
                        val diag = IntMat.sub (h, j, j)
                        val (q, rem) = IntInf.quotRem (rhs, diag)
                      in
                        if rem <> zeroI then false
                        else (Array.update (c, j, q); loop (j - 1))
                      end
                in
                  loop (n - 1)
                end
              fun checkAll (i, j) =
                if i >= n then true
                else if j >= n then checkAll (i + 1, 0)
                else
                  let
                    val wi = basisElt (k, i)
                    val colJ = intVecToElt (colAsIntVec (h, j))
                    val prod = Vector.map Rational.num (Nf.toCoords (Nf.eltMul (k, wi, colJ)))
                  in
                    divUpper prod andalso checkAll (i, j + 1)
                  end
            in
              checkAll (1, 0)
            end
        end
    end

  (* ---- Arithmetic: add, mul, inv, divI, pow, intersect, numDen, addToOne ---- *)

  fun add (k : Nf.t, i1 as Idl {hnf = h1, den = d1} : t,
                     i2 as Idl {hnf = h2, den = d2} : t) : t =
    let
      val () = checkFieldMatch ("Ideal.add", k, i1)
      val () = checkFieldMatch ("Ideal.add", k, i2)
      val n = Nf.degree k
    in
      if isZeroIdl i1 then i2
      else if isZeroIdl i2 then i1
      else
        let
          val d = lcmInf (d1, d2)
          val s1 = IntInf.quot (d, d1)
          val s2 = IntInf.quot (d, d2)
          val m1 = if s1 = oneI then h1 else IntMat.scale (s1, h1)
          val m2 = if s2 = oneI then h2 else IntMat.scale (s2, h2)
          val g = gcdInf (IntInf.* (s1, IntMat.sub (h1, 0, 0)),
                          IntInf.* (s2, IntMat.sub (h2, 0, 0)))
          val combined = IntMat.concatBlocks (Vector.fromList [Vector.fromList [m1, m2]])
          val hSum = colHnfModId (combined, g)
        in
          canonicalizeHnf (n, hSum, d)
        end
    end

  fun mul (k : Nf.t, i1 as Idl {hnf = h1, den = d1} : t,
                     i2 as Idl {hnf = h2, den = d2} : t) : t =
    let
      val () = checkFieldMatch ("Ideal.mul", k, i1)
      val () = checkFieldMatch ("Ideal.mul", k, i2)
      val n = Nf.degree k
    in
      if isZeroIdl i1 orelse isZeroIdl i2 then zeroIdeal n
      else if isDiagonalScaled (h1, IntMat.sub (h1, 0, 0)) then
        let val s = IntMat.sub (h1, 0, 0) in
          canonicalizeHnf (n, if s = oneI then h2 else IntMat.scale (s, h2), IntInf.* (d1, d2))
        end
      else if isDiagonalScaled (h2, IntMat.sub (h2, 0, 0)) then
        let val s = IntMat.sub (h2, 0, 0) in
          canonicalizeHnf (n, if s = oneI then h1 else IntMat.scale (s, h1), IntInf.* (d1, d2))
        end
      else
        let
          val a1 = IntMat.sub (h1, 0, 0)
          val a2 = IntMat.sub (h2, 0, 0)
          val den = IntInf.* (d1, d2)
          val modZ = IntInf.* (a1, a2)
          val h1Elts = Vector.tabulate (n, fn i => intVecToElt (colAsIntVec (h1, i)))
          val h2Elts = Vector.tabulate (n, fn j => intVecToElt (colAsIntVec (h2, j)))
          val prodCols = Vector.tabulate (n * n, fn idx =>
            let
              val i = idx div n
              val j = idx mod n
            in
              if i = 0 then
                Vector.map (fn c => IntInf.* (a1, c)) (colAsIntVec (h2, j))
              else if j = 0 then
                Vector.map (fn c => IntInf.* (a2, c)) (colAsIntVec (h1, i))
              else
                Vector.map Rational.num
                  (Nf.toCoords (Nf.eltMul (k, Vector.sub (h1Elts, i), Vector.sub (h2Elts, j))))
            end)
          val m = IntMat.fromCols prodCols
          val hProd = colHnfModId (m, modZ)
        in
          canonicalizeHnf (n, hProd, den)
        end
    end

  fun inv (k : Nf.t, idl as Idl {hnf = h, den = d} : t) : t =
    let
      val () = checkFieldMatch ("Ideal.inv", k, idl)
      val n = Nf.degree k
    in
      if isZeroIdl idl then
        MathError.raiseError (MathError.DivByZero, "Ideal.inv", "cannot invert zero ideal")
      else
        let
          val a = IntMat.sub (h, 0, 0)
        in
          if isDiagonalScaled (h, a) then
            canonicalizeHnf (n, IntMat.scale (d, IntMat.identity n), a)
          else
            let
              val blocks = Vector.tabulate (n - 1, fn idx =>
                Vector.fromList [mulMatrixInt (k, colAsIntVec (h, idx + 1))])
              val bigM = IntMat.concatBlocks blocks
              val ker = rightKerMod (bigM, a)
              val invHnf = colHnfModId (ker, a)
            in
              canonicalizeHnf (n, if d = oneI then invHnf else IntMat.scale (d, invHnf), a)
            end
        end
    end

  fun divI (k : Nf.t, i1 : t, i2 : t) : t =
    mul (k, i1, inv (k, i2))

  fun pow (k : Nf.t, idl : t, e : IntInf.int) : t =
    let
      val () = checkFieldMatch ("Ideal.pow", k, idl)
      val oneIdl = fromInt (k, oneI)
    in
      if e = zeroI then oneIdl
      else if isZeroIdl idl then
        if IntInf.< (e, zeroI) then
          MathError.raiseError (MathError.DivByZero, "Ideal.pow",
            "cannot raise zero ideal to negative power")
        else idl
      else if idl = oneIdl then oneIdl
      else if IntInf.> (IntInf.abs e, IntInf.fromInt 1000000) then
        MathError.raiseError (MathError.Budget, "Ideal.pow",
          "ideal exponent exceeds budget")
      else
        let
          val (base0, exp0) =
            if IntInf.< (e, zeroI) then (inv (k, idl), IntInf.~ e) else (idl, e)
          fun go (b, ex, acc) =
            if ex <= zeroI then acc
            else
              let
                val acc' = if IntInf.andb (ex, oneI) <> zeroI then mul (k, acc, b) else acc
              in
                if ex = oneI then acc'
                else go (mul (k, b, b), IntInf.~>> (ex, 0w1), acc')
              end
        in
          go (base0, exp0, oneIdl)
        end
    end

  fun intersect (k : Nf.t, i1 as Idl {hnf = h1, den = d1} : t,
                           i2 as Idl {hnf = h2, den = d2} : t) : t =
    let
      val () = checkFieldMatch ("Ideal.intersect", k, i1)
      val () = checkFieldMatch ("Ideal.intersect", k, i2)
      val n = Nf.degree k
    in
      if isZeroIdl i1 orelse isZeroIdl i2 then zeroIdeal n
      else if i1 = i2 then i1
      else
        let
          val d = lcmInf (d1, d2)
          val s1 = IntInf.quot (d, d1)
          val s2 = IntInf.quot (d, d2)
          val a = if s1 = oneI then h1 else IntMat.scale (s1, h1)
          val b = if s2 = oneI then h2 else IntMat.scale (s2, h2)
          val aug = IntMat.concatBlocks (Vector.fromList [Vector.fromList [a, IntMat.neg b]])
          val ker = IntMat.rightKerInt aug
          val kCols = IntMat.cols ker
          val xTop = IntMat.tabulate (n, kCols, fn (i, j) => IntMat.sub (ker, i, j))
          val prod = IntMat.mul (a, xTop)
          val lMod = lcmInf (IntMat.sub (a, 0, 0), IntMat.sub (b, 0, 0))
          val hInter = colHnfModId (prod, lMod)
        in
          canonicalizeHnf (n, hInter, d)
        end
    end

  fun numDen (k : Nf.t, idl as Idl {den, ...} : t) : t * t =
    let
      val () = checkFieldMatch ("Ideal.numDen", k, idl)
    in
      if isZeroIdl idl then (idl, fromInt (k, oneI))
      else if den = oneI then (idl, fromInt (k, oneI))
      else
        let
          val ok = fromInt (k, oneI)
          val g = add (k, idl, ok)
          val dIdl = inv (k, g)
          val nIdl = mul (k, idl, dIdl)
        in
          (nIdl, dIdl)
        end
    end

  fun addToOne (k : Nf.t, ideals : t list) : Nf.elt list =
    let
      val n = Nf.degree k
      val () = List.app (fn idl => checkFieldMatch ("Ideal.addToOne", k, idl)) ideals
      val m = List.length ideals
    in
      if m = 0 then
        MathError.raiseError (MathError.Domain, "Ideal.addToOne", "empty ideal list")
      else if m = 1 then
        let
          val idl as Idl {hnf = h, den} = List.hd ideals
          val h00 = IntMat.sub (h, 0, 0)
        in
          if isZeroIdl idl orelse IntInf.rem (den, h00) <> zeroI then
            MathError.raiseError (MathError.Domain, "Ideal.addToOne",
              "ideal does not contain 1")
          else [Nf.one k]
        end
      else
        let
          val indexed = ListPair.zip (List.tabulate (m, fn i => i), ideals)
          val nz = List.filter (fn (_, idl) => not (isZeroIdl idl)) indexed
        in
          case nz of
            [] => MathError.raiseError (MathError.Domain, "Ideal.addToOne",
                    "ideals are not jointly coprime")
          | _ =>
              let
                val d = List.foldl (fn ((_, Idl {den, ...}), acc) => lcmInf (acc, den)) oneI nz
                val scaledMats = List.map (fn (_, Idl {hnf = h, den}) =>
                  let val s = IntInf.quot (d, den) in
                    if s = oneI then h else IntMat.scale (s, h)
                  end) nz
                val mMat = IntMat.concatBlocks (Vector.fromList [Vector.fromList scaledMats])
                val {h = hAll, u} = IntMat.colHnfWithTransform mMat
                val totalCols = IntMat.cols hAll
                val colOff = totalCols - n
                val h00 = IntMat.sub (hAll, 0, colOff)
              in
                if h00 = zeroI orelse IntInf.rem (d, h00) <> zeroI then
                  MathError.raiseError (MathError.Domain, "Ideal.addToOne",
                    "ideals are not jointly coprime")
                else
                  let
                    val q = IntInf.quot (d, h00)
                    val outArr = Array.array (m, Nf.zero k)
                    fun fillNZ (_, []) = ()
                      | fillNZ (blkIdx, (origIdx, Idl {hnf = hJ, den = dJ}) :: rest) =
                          let
                            val xVec = Vector.tabulate (n, fn i =>
                              IntInf.* (q, IntMat.sub (u, blkIdx * n + i, colOff)))
                            val hx = Vector.tabulate (n, fn i =>
                              let
                                fun dot (c, acc) =
                                  if c >= n then acc
                                  else dot (c + 1, IntInf.+ (acc,
                                    IntInf.* (IntMat.sub (hJ, i, c), Vector.sub (xVec, c))))
                              in
                                dot (0, zeroI)
                              end)
                          in
                            Array.update (outArr, origIdx, scaledIntVecToElt (hx, dJ));
                            fillNZ (blkIdx + 1, rest)
                          end
                    val () = fillNZ (0, nz)
                  in
                    if m = 2 andalso not (isZeroIdl (List.nth (ideals, 0)))
                       andalso not (isZeroIdl (List.nth (ideals, 1))) then
                      let
                        val i1 = List.nth (ideals, 0)
                        val i2 = List.nth (ideals, 1)
                        val Idl {den = di1, ...} = i1
                        val Idl {den = di2, ...} = i2
                      in
                        if di1 = oneI andalso di2 = oneI then
                          let
                            val Idl {hnf = hInter, ...} = intersect (k, i1, i2)
                            val e1Red = Nf.eltReduce (k, Array.sub (outArr, 0), hInter)
                            val e2Red = Nf.eltSub (k, Nf.one k, e1Red)
                          in
                            [e1Red, e2Red]
                          end
                        else Array.foldr (op ::) [] outArr
                      end
                    else Array.foldr (op ::) [] outArr
                  end
              end
        end
    end

  (* ---- Anti-uniformizer & prime decomposition ---- *)

  fun computeAntiFromHnf (k : Nf.t, p : IntInf.int, hPr : IntMat.t) : Nf.elt =
    let
      val n = Nf.degree k
      val blocks = Vector.tabulate (n, fn r =>
        Vector.fromList [mulMatrixInt (k, colAsIntVec (hPr, r))])
      val bigM = IntMat.concatBlocks blocks
      val invHnf = colHnfModId (rightKerMod (bigM, p), p)
      fun findCol j =
        if j >= n then Nf.one k
        else
          let
            val col = colAsIntVec (invHnf, j)
            val nonZeroModP = Vector.exists (fn c => IntInf.mod (c, p) <> zeroI) col
          in
            if nonZeroModP then intVecToElt col
            else findCol (j + 1)
          end
    in
      findCol 0
    end

  fun resolveAntiMultiplier (k : Nf.t, pr : Nf.prime_ideal) : Nf.elt =
    let
      val p = #p pr
      val anti = #antiUniformizer pr
    in
      if isZeroElt anti then
        let
          val hPr = primeIdealHnf (k, pr)
          val aInt = computeAntiFromHnf (k, p, hPr)
        in
          Nf.eltDiv (k, aInt, fromIntElt (k, p))
        end
      else if allIntegral anti then
        Nf.eltDiv (k, anti, fromIntElt (k, p))
      else anti
    end

  fun sortPrimeIdeals (k : Nf.t, prs : Nf.prime_ideal list) : Nf.prime_ideal list =
    let
      fun cmpHnf (h1 : IntMat.t, h2 : IntMat.t) : order =
        let
          val n = IntMat.rows h1
          fun loop (i, j) =
            if i >= n then EQUAL
            else if j >= n then loop (i + 1, 0)
            else
              case IntInf.compare (IntMat.sub (h1, i, j), IntMat.sub (h2, i, j)) of
                EQUAL => loop (i, j + 1)
              | ord => ord
        in
          loop (0, 0)
        end
      val keyed = List.map (fn pr => (pr, primeIdealHnf (k, pr))) prs
      fun cmp ((pr1, h1), (pr2, h2)) =
        case Int.compare (#f pr1, #f pr2) of
          EQUAL =>
            (case Int.compare (#e pr1, #e pr2) of
               EQUAL => cmpHnf (h1, h2)
             | ord => ord)
        | ord => ord
      fun split [] = ([], [])
        | split [a] = ([a], [])
        | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (a :: as0, b :: bs0) =
            if cmp (a, b) = GREATER then b :: merge (a :: as0, bs0)
            else a :: merge (as0, b :: bs0)
      fun msort [] = []
        | msort [a] = [a]
        | msort l = let val (a, b) = split l in merge (msort a, msort b) end
    in
      List.map #1 (msort keyed)
    end

  fun primeDec (k : Nf.t, p : IntInf.int, maxRamOpt : int option) : Nf.prime_ideal list =
    let
      val () =
        if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
          MathError.raiseError (MathError.NotPrime, "Ideal.primeDec", "modulus must be prime")
        else ()
      val () =
        case maxRamOpt of
          NONE => ()
        | SOME lim =>
            if lim < 0 then
              MathError.raiseError (MathError.Domain, "Ideal.primeDec",
                "ramification bound must be >= 0")
            else ()
      val n = Nf.degree k
      val idx = Nf.index k
      val rawPrs =
        if IntInf.rem (idx, p) <> zeroI then
          (* Dedekind-Kummer *)
          let
            val t = Nf.pol k
            val (_, facs) = PolyCtx.factorModPrime (p, t)
            val r = List.length facs
          in
            if r = 1 andalso #2 (List.hd facs) = 1 then
              [{p = p, gen = fromIntElt (k, p), e = 1, f = n, antiUniformizer = Nf.one k}]
            else
              let
                fun powPoly (g, m) =
                  let
                    fun go (cnt, acc) =
                      if cnt <= 0 then acc
                      else go (cnt - 1, intPolyModP (IntPoly.mul (acc, g), p))
                  in
                    go (m, IntPoly.one)
                  end
                fun buildOne ((fi, ei), posIdx) =
                  let
                    val fDeg = IntPoly.degree fi
                    val genElt = Nf.algToBasis (k, RatPoly.fromIntPoly fi)
                    fun prodOthers (j, [], acc) = acc
                      | prodOthers (j, (fj, ej) :: rest, acc) =
                          let
                            val m = if j = posIdx then ej - 1 else ej
                            val fac = powPoly (fj, m)
                          in
                            prodOthers (j + 1, rest, intPolyModP (IntPoly.mul (acc, fac), p))
                          end
                    val antiPoly = prodOthers (0, facs, IntPoly.one)
                    val antiElt = Nf.algToBasis (k, RatPoly.fromIntPoly antiPoly)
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
          (* Buchmann-Lenstra *)
          let
            fun minFrobExp (q, j) =
              if IntInf.>= (q, IntInf.fromInt n) then j
              else minFrobExp (IntInf.* (q, p), j + 1)
            val frobJ = minFrobExp (p, 1)
            fun toModP (x : Nf.elt) : IntInf.int vector =
              Vector.map (fn c => IntInf.mod (Rational.num c, p)) (Nf.toCoords x)
            fun fromModP (v : IntInf.int vector) : Nf.elt =
              Nf.fromCoords (Vector.map (fn c => Rational.fromIntInf (IntInf.mod (c, p))) v)
            fun mulModP (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
              toModP (Nf.eltMul (k, fromModP a, fromModP b))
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
                      val wp = powModP (toModP (basisElt (k, j)), p)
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
            fun redA (x : Nf.elt) : IntInf.int vector =
              let val r = Nf.toCoords (Nf.eltReduce (k, x, hIp)) in
                Vector.map (fn idxC => IntInf.mod (Rational.num (Vector.sub (r, idxC)), p)) freeVec
              end
            fun liftA (v : IntInf.int vector) : Nf.elt =
              let
                val arr = Array.array (n, Rational.zero)
                fun go i =
                  if i >= dimA then Nf.fromCoords (Array.vector arr)
                  else (Array.update (arr, Vector.sub (freeVec, i),
                          Rational.fromIntInf (IntInf.mod (Vector.sub (v, i), p)));
                        go (i + 1))
              in
                go 0
              end
            fun mulA (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int vector =
              redA (Nf.eltMul (k, liftA u, liftA v))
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
            val phiAMat = Array.tabulate (dimA, fn _ => Array.array (dimA, zeroI))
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
            val oneA = redA (Nf.one k)
            fun firstNzIdx (v : IntInf.int vector) : int =
              let
                fun go i =
                  if i >= Vector.length v then 0
                  else if Vector.sub (v, i) <> zeroI then i
                  else go (i + 1)
              in
                go 0
              end
            fun splitIdempotents (idem : IntInf.int vector, basis : IntInf.int vector list)
                  : IntInf.int vector list =
              let
                val proj = List.map (fn u => mulA (u, idem)) basis
                val pivIdx = firstNzIdx idem
                val invPiv = invMod (Vector.sub (idem, pivIdx), p)
                fun isNonScalar u =
                  let
                    val c = IntInf.mod (IntInf.* (Vector.sub (u, pivIdx), invPiv), p)
                  in
                    not (u = Vector.map (fn x => IntInf.mod (IntInf.* (c, x), p)) idem)
                  end
                fun trySplit [] = [idem]
                  | trySplit (u :: rest) =
                      if not (isNonScalar u) then trySplit rest
                      else
                        let
                          fun findMinPoly (d, pows) =
                            let
                              val rows = List.tabulate (dimA, fn rowIdx =>
                                Array.tabulate (d + 1, fn colIdx =>
                                  Vector.sub (List.nth (pows, colIdx), rowIdx)))
                              val ker = fpNullspaceFromRows (d + 1, rows, p)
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
                              fun evalPolyA (g : IntPoly.t, x : IntInf.int vector)
                                    : IntInf.int vector =
                                let
                                  val dg = IntPoly.degree g
                                  fun horner (i, acc) =
                                    if i < 0 then acc
                                    else
                                      let
                                        val ci = Vector.map (fn v =>
                                          IntInf.mod (IntInf.* (IntPoly.coeff (g, i), v), p)) idem
                                        val prod = mulA (acc, x)
                                        val next = Vector.tabulate (dimA, fn m =>
                                          IntInf.mod (IntInf.+ (Vector.sub (prod, m),
                                                                Vector.sub (ci, m)), p))
                                      in
                                        horner (i - 1, next)
                                      end
                                in
                                  if dg < 0 then Vector.tabulate (dimA, fn _ => zeroI)
                                  else horner (dg, Vector.tabulate (dimA, fn _ => zeroI))
                                end
                              val ff1 = FiniteField.init (p, 1)
                              val ff1Ctx = FiniteField.fieldCtx ff1
                              val subIdems = List.map (fn (fi, _) =>
                                let
                                  val (gi, _) = intPolyDivRemModP (minP, fi, p)
                                  val {u = hiVec, ...} = PolyCtx.gcdExt ff1Ctx
                                    (Vector.tabulate (IntPoly.degree gi + 1, fn i =>
                                       FiniteField.ofInt (ff1, IntPoly.coeff (gi, i))),
                                     Vector.tabulate (IntPoly.degree fi + 1, fn i =>
                                       FiniteField.ofInt (ff1, IntPoly.coeff (fi, i))))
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
            val idems = splitIdempotents (oneA, frobSub)
            fun idemToPrime (idem : IntInf.int vector) : Nf.prime_ideal =
              let
                val multRows = Array.tabulate (dimA, fn _ => Array.array (n, zeroI))
                val () =
                  let
                    fun colL j =
                      if j >= n then ()
                      else
                        let
                          val y = mulA (redA (basisElt (k, j)), idem)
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
                val antiFrac = Nf.eltDiv (k, antiInt, fromIntElt (k, p))
                val eVal =
                  let
                    fun findVal (u, acc) =
                      let val nx = Nf.eltMul (k, u, antiFrac) in
                        if allIntegral nx then findVal (nx, acc + 1) else acc
                      end
                  in
                    findVal (fromIntElt (k, p), 0)
                  end
                val pElt = fromIntElt (k, p)
                fun testUniformizer cand =
                  let
                    val nx1 = Nf.eltMul (k, cand, antiFrac)
                  in
                    allIntegral nx1 andalso not (allIntegral (Nf.eltMul (k, nx1, antiFrac)))
                  end
                val gen =
                  if isDiagonalScaled (hPr, p) then pElt
                  else
                    let
                      fun isValidGen (v : IntInf.int vector) : bool =
                        let
                          val c = intVecToElt v
                        in
                          testUniformizer c andalso
                          colHnfModId (mulMatrixInt (k, v), p) = hPr
                        end
                      fun tryCol j =
                        if j >= n then NONE
                        else
                          let val cj = colAsIntVec (hPr, j) in
                            if isValidGen cj then SOME (intVecToElt cj)
                            else
                              let
                                val cjP = Vector.tabulate (n, fn i =>
                                  if i = 0 then IntInf.+ (Vector.sub (cj, 0), p)
                                  else Vector.sub (cj, i))
                              in
                                if isValidGen cjP then SOME (intVecToElt cjP)
                                else tryCol (j + 1)
                              end
                          end
                      val pSq = IntInf.* (p, p)
                      fun redModPSq (x : Nf.elt) : Nf.elt =
                        Nf.fromCoords (Vector.map (fn c =>
                          Rational.fromIntInf (IntInf.mod (Rational.num c, pSq))) (Nf.toCoords x))
                    in
                      case tryCol 1 of
                        SOME g => g
                      | NONE =>
                          let
                            val ePr = liftA idem
                            val u = Nf.eltSub (k, Nf.one k, ePr)
                          in
                            if testUniformizer u then redModPSq u
                            else
                              let
                                fun findPi0 j =
                                  if j >= n then pElt
                                  else
                                    let val cj = intVecToElt (colAsIntVec (hPr, j)) in
                                      if testUniformizer cj then cj else findPi0 (j + 1)
                                    end
                                val pi0 = findPi0 0
                              in
                                redModPSq (Nf.eltAdd (k, Nf.eltMul (k, ePr, pi0), u))
                              end
                          end
                    end
              in
                {p = p, gen = gen, e = eVal, f = fDeg, antiUniformizer = antiInt}
              end
          in
            List.map idemToPrime idems
          end
      val filtered =
        case maxRamOpt of
          NONE => rawPrs
        | SOME lim => List.filter (fn pr => #e pr <= lim) rawPrs
    in
      sortPrimeIdeals (k, filtered)
    end

  (* ---- Valuations, factorization, maximality, power test ---- *)

  fun valAt (k : Nf.t, idl as Idl {hnf = h, den} : t, pr : Nf.prime_ideal) : int =
    let
      val () = checkFieldMatch ("Ideal.valAt", k, idl)
      val () = checkPrimeIdeal ("Ideal.valAt", pr)
    in
      if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, "Ideal.valAt",
          "zero ideal has infinite valuation")
      else
        let
          val n = Nf.degree k
          val p = #p pr
          val e = #e pr
          val vd = vpVal (den, p)
          val h00 = IntMat.sub (h, 0, 0)
        in
          if IntInf.rem (h00, p) <> zeroI then ~ (vd * e)
          else
            let
              fun minCol (j, bestOpt) =
                if j >= n then valOf bestOpt
                else
                  let
                    val cj = intVecToElt (colAsIntVec (h, j))
                  in
                    case Nf.eltVal (k, cj, pr) of
                      NONE => minCol (j + 1, bestOpt)
                    | SOME v =>
                        let
                          val nextBest =
                            case bestOpt of
                              NONE => SOME v
                            | SOME b => SOME (Int.min (b, v))
                        in
                          if nextBest = SOME 0 then 0 else minCol (j + 1, nextBest)
                        end
                  end
            in
              minCol (0, NONE) - vd * e
            end
        end
    end

  fun factor (k : Nf.t, idl : t) : (Nf.prime_ideal * int) list =
    let
      val () = checkFieldMatch ("Ideal.factor", k, idl)
    in
      if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, "Ideal.factor", "cannot factor zero ideal")
      else
        let
          val (nIdl, dIdl) = numDen (k, idl)
          val nNorm = Rational.num (norm (k, nIdl))
          val dNorm = Rational.num (norm (k, dIdl))
          val nFacs = if nNorm = oneI then [] else #factors (FactorInt.factorInt nNorm)
          val dFacs = if dNorm = oneI then [] else #factors (FactorInt.factorInt dNorm)
          fun mergePrimes (xs : IntInf.int list, ys : IntInf.int list) : IntInf.int list =
            case (xs, ys) of
              ([], _) => ys
            | (_, []) => xs
            | (x :: xs', y :: ys') =>
                (case IntInf.compare (x, y) of
                   LESS => x :: mergePrimes (xs', ys)
                 | GREATER => y :: mergePrimes (xs, ys')
                 | EQUAL => x :: mergePrimes (xs', ys'))
          val allP = mergePrimes (List.map #1 nFacs, List.map #1 dFacs)
        in
          List.concat (List.map (fn p =>
            let
              val prs = primeDec (k, p, NONE)
            in
              List.mapPartial (fn pr =>
                let val v = valAt (k, idl, pr) in
                  if v = 0 then NONE else SOME (pr, v)
                end) prs
            end) allP)
        end
    end

  fun factorBack (k : Nf.t, pairs : (t * int) list) : t =
    List.foldl (fn ((idl, e), acc) =>
      mul (k, acc, pow (k, idl, IntInf.fromInt e))) (fromInt (k, oneI)) pairs

  fun isMaximal (k : Nf.t, idl as Idl {den, ...} : t) : Nf.prime_ideal option =
    let
      val () = checkFieldMatch ("Ideal.isMaximal", k, idl)
    in
      if isZeroIdl idl orelse den <> oneI then NONE
      else
        let
          val nrm = Rational.num (norm (k, idl))
        in
          if nrm = oneI then NONE
          else
            case Prime.isPrimePower nrm of
              NONE => NONE
            | SOME (p, _) =>
                List.find (fn pr => fromPrime (k, pr) = idl) (primeDec (k, p, NONE))
        end
    end

  fun isPower (k : Nf.t, idl : t, e : int) : t option =
    let
      val () = checkFieldMatch ("Ideal.isPower", k, idl)
    in
      if e = 0 then
        MathError.raiseError (MathError.Domain, "Ideal.isPower", "exponent cannot be zero")
      else if isZeroIdl idl then
        if e > 0 then SOME idl
        else MathError.raiseError (MathError.DivByZero, "Ideal.isPower",
               "zero ideal cannot be raised to negative power")
      else
        let
          val eInf = IntInf.abs (IntInf.fromInt e)
          val baseIdl = if e < 0 then inv (k, idl) else idl
        in
          if eInf = oneI then SOME baseIdl
          else
            let
              val facs = factor (k, baseIdl)
            in
              if List.all (fn (_, v) => IntInf.rem (IntInf.fromInt v, eInf) = zeroI) facs then
                SOME (factorBack (k, List.map (fn (pr, v) =>
                  (fromPrime (k, pr), IntInf.toInt (IntInf.quot (IntInf.fromInt v, eInf)))) facs))
              else NONE
            end
        end
    end

  (* ---- Residue field & p-adic reduction helpers ---- *)

  fun resFieldInit (k : Nf.t, pr : Nf.prime_ideal) : res_field =
    let
      val () = checkPrimeIdeal ("Ideal.resFieldInit", pr)
      val n = Nf.degree k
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
          MathError.raiseError (MathError.Domain, "Ideal.resFieldInit",
            "prime ideal inertia degree does not match HNF rank")
        else ()
      fun reduceBasisModPr (x : Nf.elt) : IntInf.int vector =
        let
          val r = Nf.toCoords (Nf.eltReduce (k, x, hPr))
        in
          Vector.map (fn cIdx =>
            IntInf.mod (Rational.num (Vector.sub (r, cIdx)), p)) freeCols
        end
      fun liftBasisModPr (v : IntInf.int vector) : Nf.elt =
        let
          val arr = Array.array (n, Rational.zero)
          fun setI i =
            if i >= f then Nf.fromCoords (Array.vector arr)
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
          {pr = pr, hPr = hPr, freeCols = freeCols, ff = ff, fwdMat = id1, invMat = id1}
        end
      else
        let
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
                        val inv = invMod (Array.sub (pRow, r), p)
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
          fun tryCandidate (gamma : Nf.elt) =
            let
              fun buildPows (j, cur, acc) =
                if j >= f then (List.rev acc, reduceBasisModPr cur)
                else
                  let
                    val vj = reduceBasisModPr cur
                    val next = Nf.eltMul (k, cur, gamma)
                  in
                    buildPows (j + 1, next, vj :: acc)
                  end
              val (powCols, powF) = buildPows (0, Nf.one k, [])
              val powVec = Vector.fromList powCols
            in
              case matInvertModP powVec of
                NONE => NONE
              | SOME fwd =>
                  let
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
                            else dot (j + 1, IntInf.+ (s, IntInf.* (Vector.sub (row, j),
                                                                    Vector.sub (powF, j))))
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
                    let
                      val bound = Word64.fromLargeInt (IntInf.toLarge (IntInf.min (p, IntInf.fromInt 1000000007)))
                      val (w, rng1) = Random.below bound rng0
                    in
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
          {pr = pr, hPr = hPr, freeCols = freeCols, ff = ff, fwdMat = fwdMat, invMat = invMat}
        end
    end

  fun rfModIntegral (k : Nf.t, a : Nf.elt, rf : res_field) : FiniteField.elt =
    let
      val pr = #pr rf
      val p = #p pr
      val f = #f pr
      val r = Nf.toCoords (Nf.eltReduce (k, a, #hPr rf))
      val v = Vector.map (fn cIdx =>
        IntInf.mod (Rational.num (Vector.sub (r, cIdx)), p)) (#freeCols rf)
      val fwd = #fwdMat rf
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
      FiniteField.fromCoeffs (#ff rf, cs)
    end

  fun rfMod (k : Nf.t, a : Nf.elt, rf : res_field) : FiniteField.elt =
    let
      val pr = #pr rf
      val p = #p pr
      val (an, den) = clearEltDenom a
    in
      if IntInf.rem (den, p) <> zeroI then
        let
          val invD = invMod (den, p)
          val scaled = intVecToElt (Vector.map (fn c => IntInf.mod (IntInf.* (c, invD), p)) an)
        in
          rfModIntegral (k, scaled, rf)
        end
      else
        case Nf.eltVal (k, a, pr) of
          NONE => FiniteField.zero (#ff rf)
        | SOME v =>
            if v < 0 then
              MathError.raiseError (MathError.Domain, "Ideal.rfMod",
                "element has negative valuation at prime ideal")
            else if v > 0 then
              FiniteField.zero (#ff rf)
            else
              let
                val n = Nf.degree k
                val mNum = mulMatrixInt (k, an)
                val ker = rightKerMod (mNum, den)
                val numCols = IntMat.cols ker
                fun tryCol j =
                  if j >= numCols then
                    MathError.raiseError (MathError.Domain, "Ideal.rfMod",
                      "failed to clear prime denominator")
                  else
                    let
                      val z = intVecToElt (Vector.tabulate (n, fn i => IntMat.sub (ker, i, j)))
                      val mz = rfModIntegral (k, z, rf)
                    in
                      if FiniteField.isZero mz then tryCol (j + 1)
                      else
                        let val mza = rfModIntegral (k, Nf.eltMul (k, z, a), rf) in
                          FiniteField.divF (#ff rf, mza, mz)
                        end
                    end
              in
                tryCol 0
              end
    end

  fun rfLift (k : Nf.t, x : FiniteField.elt, rf : res_field) : Nf.elt =
    let
      val n = Nf.degree k
      val pr = #pr rf
      val p = #p pr
      val f = #f pr
      val cs = FiniteField.toCoeffs (#ff rf, x)
      val inv = #invMat rf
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
        if i >= f then Nf.fromCoords (Array.vector arr)
        else
          (Array.update (arr, Vector.sub (#freeCols rf, i),
             Rational.fromIntInf (Vector.sub (v, i)));
           setI (i + 1))
    in
      setI 0
    end

  fun findUniformizer (k : Nf.t, pr : Nf.prime_ideal) : Nf.elt =
    let
      val p = #p pr
      val g = #gen pr
    in
      case Nf.eltVal (k, g, pr) of
        SOME 1 => g
      | _ =>
          let
            val pElt = fromIntElt (k, p)
            val cand = Nf.eltAdd (k, g, pElt)
          in
            case Nf.eltVal (k, cand, pr) of
              SOME 1 => cand
            | _ =>
                let
                  val hPr = primeIdealHnf (k, pr)
                  val n = Nf.degree k
                  fun loop j =
                    if j >= n then cand
                    else
                      let val cj = intVecToElt (colAsIntVec (hPr, j)) in
                        if Nf.eltVal (k, cj, pr) = SOME 1 then cj
                        else
                          let val cj2 = Nf.eltAdd (k, cj, pElt) in
                            if Nf.eltVal (k, cj2, pr) = SOME 1 then cj2
                            else loop (j + 1)
                          end
                      end
                in
                  loop 0
                end
          end
    end

  fun eltPowModHnf (k : Nf.t, a : Nf.elt, exp : IntInf.int, hnfMat : IntMat.t) : Nf.elt =
    let
      fun mulMod (x, y) = Nf.eltReduce (k, Nf.eltMul (k, x, y), hnfMat)
      fun go (base, ex, acc) =
        if ex <= zeroI then acc
        else
          let val acc' = if IntInf.andb (ex, oneI) <> zeroI then mulMod (acc, base) else acc in
            if ex = oneI then acc'
            else go (mulMod (base, base), IntInf.~>> (ex, 0w1), acc')
          end
    in
      if exp = zeroI then Nf.eltReduce (k, Nf.one k, hnfMat)
      else go (Nf.eltReduce (k, a, hnfMat), exp, Nf.eltReduce (k, Nf.one k, hnfMat))
    end

  fun invModPrPow (k : Nf.t, pr : Nf.prime_ideal, rf : res_field,
                   u : Nf.elt, peHnf : IntMat.t, m : int) : Nf.elt =
    let
      val u0Inv = rfLift (k, FiniteField.inv (#ff rf, rfMod (k, u, rf)), rf)
      val _ = pr
      val twoElt = fromIntElt (k, twoI)
      fun refine (curPrec, invCur) =
        if curPrec >= m then Nf.eltReduce (k, invCur, peHnf)
        else
          let
            val twoMinus = Nf.eltSub (k, twoElt, Nf.eltMul (k, u, invCur))
            val nextInv = Nf.eltReduce (k, Nf.eltMul (k, invCur, twoMinus), peHnf)
          in
            refine (Int.min (m, curPrec * 2), nextInv)
          end
    in
      refine (1, Nf.eltReduce (k, u0Inv, peHnf))
    end

  fun normalizedAnti (k : Nf.t, pr : Nf.prime_ideal, rf : res_field, pi : Nf.elt) : Nf.elt =
    let
      val tau = resolveAntiMultiplier (k, pr)
      val piTau = rfMod (k, Nf.eltMul (k, pi, tau), rf)
      val invPiTau = rfLift (k, FiniteField.inv (#ff rf, piTau), rf)
    in
      Nf.eltMul (k, tau, invPiTau)
    end

  (* Reduce pr-integral element `a` into O_K modulo pr^m *)
  fun liftIntegralModPrPow (k : Nf.t, pr : Nf.prime_ideal, rf : res_field,
                            pi : Nf.elt, a : Nf.elt, m : int, peHnf : IntMat.t) : Nf.elt =
    if m <= 0 then Nf.zero k
    else
      let
        val p = #p pr
        val (an, den) = clearEltDenom a
      in
        if IntInf.rem (den, p) <> zeroI then
          let
            val pPow = powInf (p, (m + #e pr - 1) div #e pr + 1)
            val invD = invMod (den, pPow)
            val scaled = intVecToElt (Vector.map (fn c => IntInf.mod (IntInf.* (c, invD), pPow)) an)
          in
            Nf.eltReduce (k, scaled, peHnf)
          end
        else
          let
            val tau = normalizedAnti (k, pr, rf, pi)
            fun step (cur : Nf.elt, curTauPow : Nf.elt, j : int, piPow : Nf.elt, acc : Nf.elt) : Nf.elt =
              if j >= m then Nf.eltReduce (k, acc, peHnf)
              else
                let
                  val scaled = if j = 0 then cur else Nf.eltMul (k, cur, curTauPow)
                  val digitFF = rfMod (k, scaled, rf)
                  val digitLift = rfLift (k, digitFF, rf)
                  val term = if j = 0 then digitLift else Nf.eltMul (k, digitLift, piPow)
                in
                  step (Nf.eltSub (k, cur, term),
                        Nf.eltMul (k, curTauPow, tau),
                        j + 1,
                        Nf.eltReduce (k, Nf.eltMul (k, piPow, pi), peHnf),
                        Nf.eltReduce (k, Nf.eltAdd (k, acc, term), peHnf))
                end
          in
            step (a, Nf.one k, 0, Nf.one k, Nf.zero k)
          end
      end

  (* ---- Chinese Remainder Theorem, coprime, appr ---- *)

  fun chinese (k : Nf.t, congruences : (Nf.prime_ideal * int * Nf.elt) list,
               archSignsOpt : int vector option) : Nf.elt =
    let
      val n = Nf.degree k
      val (r1, r2) = Nf.sign k
      val () =
        case archSignsOpt of
          NONE => ()
        | SOME signs =>
            if Vector.length signs <> r1 then
              MathError.raiseError (MathError.DimensionMismatch, "Ideal.chinese",
                "archSigns length must equal r1")
            else
              Vector.app (fn s =>
                if s <> ~1 andalso s <> 0 andalso s <> 1 then
                  MathError.raiseError (MathError.Domain, "Ideal.chinese",
                    "archSigns entries must be in {~1, 0, 1}")
                else ()) signs
      val () = List.app (fn (pr, _, _) => checkPrimeIdeal ("Ideal.chinese", pr)) congruences

      (* Deduplicate / check consistency for identical prime ideals *)
      fun mergeCongs ([], acc) = List.rev acc
        | mergeCongs ((pr, e, a) :: rest, acc) =
            let
              val hPr = fromPrime (k, pr)
              fun insert [] = [(hPr, pr, e, a)]
                | insert ((h2, pr2, e2, a2) :: tail) =
                    if h2 = hPr then
                      let
                        val minE = Int.min (e, e2)
                        val diff = Nf.eltSub (k, a, a2)
                        val ok =
                          case Nf.eltVal (k, diff, pr) of
                            NONE => true
                          | SOME vd => vd >= minE
                      in
                        if not ok then
                          MathError.raiseError (MathError.Domain, "Ideal.chinese",
                            "inconsistent congruences at same prime")
                        else if e >= e2 then (hPr, pr, e, a) :: tail
                        else (h2, pr2, e2, a2) :: tail
                      end
                    else (h2, pr2, e2, a2) :: insert tail
            in
              mergeCongs (rest, insert acc)
            end
      val merged = mergeCongs (congruences, [])

      (* Compute global rational integer multiplier D >= 1 so all targets become pr-integral *)
      val multD = List.foldl (fn ((_, pr, e, a), dAcc) =>
        let
          val va = case Nf.eltVal (k, a, pr) of NONE => e | SOME v => v
          val need =
            if va < 0 then Int.max (~va, if e > 0 then 0 else ~e + 1)
            else 0
        in
          if need <= 0 then dAcc
          else
            let
              val kPow = (need + #e pr - 1) div #e pr
              val pPow = powInf (#p pr, kPow)
            in
              lcmInf (dAcc, pPow)
            end
        end) oneI merged
      val dElt = fromIntElt (k, multD)

      val positiveCongs = List.mapPartial (fn (_, pr, e, a) =>
        let
          val dVal = case Nf.eltVal (k, dElt, pr) of NONE => 0 | SOME v => v
          val eNew = e + dVal
          val aNew = if multD = oneI then a else Nf.eltMul (k, dElt, a)
        in
          if eNew <= 0 then NONE
          else SOME (pr, eNew, aNew)
        end) merged

      val (x0, modIdl) =
        case positiveCongs of
          [] => (Nf.zero k, fromInt (k, oneI))
        | _ =>
            let
              val pairs = List.map (fn (pr, e, a) =>
                let
                  val qIdl = pow (k, fromPrime (k, pr), IntInf.fromInt e)
                  val Idl {hnf = qHnf, ...} = qIdl
                  val rf = resFieldInit (k, pr)
                  val pi = findUniformizer (k, pr)
                  val b = liftIntegralModPrPow (k, pr, rf, pi, a, e, qHnf)
                in
                  (b, qIdl)
                end) positiveCongs
              fun combine ([], curX, curM) = (curX, curM)
                | combine ((bi, qi) :: rest, curX, curM) =
                    let
                      val uv = addToOne (k, [curM, qi])
                      val u = List.nth (uv, 0)
                      val v = List.nth (uv, 1)
                      val nextM = mul (k, curM, qi)
                      val Idl {hnf = nextHnf, ...} = nextM
                      val xCombined = Nf.eltAdd (k, Nf.eltMul (k, curX, v), Nf.eltMul (k, bi, u))
                      val nextX = Nf.eltReduce (k, xCombined, nextHnf)
                    in
                      combine (rest, nextX, nextM)
                    end
              val (b0, q0) = List.hd pairs
            in
              combine (List.tl pairs, b0, q0)
            end

      val xSigned =
        case archSignsOpt of
          NONE => x0
        | SOME signs =>
            let
              val hasConstraint = Vector.exists (fn s => s <> 0) signs
            in
              if not hasConstraint orelse r1 = 0 then x0
              else
                let
                  fun matchesSigns (cand : Nf.elt) : bool =
                    let
                      val cs = Nf.eltSign (k, cand)
                      fun chk i =
                        if i >= r1 then true
                        else
                          let val req = Vector.sub (signs, i) in
                            (req = 0 orelse Vector.sub (cs, i) = req) andalso chk (i + 1)
                          end
                    in
                      chk 0
                    end
                in
                  if matchesSigns x0 then x0
                  else
                    let
                      val Idl {hnf = mHnf, ...} = modIdl
                      val _ = r2
                      fun bitLenInf (v : IntInf.int) : int =
                        let
                          fun go (x, acc) =
                            if x = zeroI then acc
                            else go (IntInf.~>> (x, 0w16), acc + 16)
                        in
                          go (IntInf.abs v, 0)
                        end
                      val maxBitsH =
                        let
                          fun scanH (i, j, best) =
                            if i >= n then best
                            else if j >= n then scanH (i + 1, 0, best)
                            else scanH (i, j + 1, Int.max (best, bitLenInf (IntMat.sub (mHnf, i, j))))
                          val (x0Nums, x0Den) = clearEltDenom x0
                          val bX0 = Vector.foldl (fn (c, acc) => Int.max (acc, bitLenInf c)) (bitLenInf x0Den) x0Nums
                        in
                          Int.max (scanH (0, 0, 0), bX0)
                        end
                      val startPrec = Int.max (128, maxBitsH + 128)
                      val maxPrec = Int.max (4096, startPrec * 4)
                      fun buildMinkMFromH (prec : int, curK : Nf.t, hMat : IntMat.t) : BallLinAlg.real_mat =
                        let
                          val sq2 = RealBall.sqrt prec (RealBall.fromInt 2)
                          val mCols = Vector.tabulate (n, fn col =>
                            let val cElt = intVecToElt (colAsIntVec (hMat, col)) in
                              Nf.eltEmbed prec (curK, cElt)
                            end)
                        in
                          BallLinAlg.realFromRows (Vector.tabulate (n, fn row =>
                            Vector.tabulate (n, fn col =>
                              let val embs = Vector.sub (mCols, col) in
                                if row < r1 then ComplexBall.re (Vector.sub (embs, row))
                                else
                                  let
                                    val pIdx = (row - r1) div 2
                                    val z = Vector.sub (embs, r1 + pIdx)
                                  in
                                    if (row - r1) mod 2 = 0 then
                                      RealBall.mul prec (sq2, ComplexBall.re z)
                                    else
                                      RealBall.mul prec (sq2, ComplexBall.im z)
                                  end
                              end)))
                        end
                      fun ballUpperCeil (prec : int, b : RealBall.t) : IntInf.int option =
                        if not (RealBall.isFinite b) then NONE
                        else
                          let
                            val u = RealBall.upper prec b
                          in
                            case BigFloat.classOf u of
                              BigFloat.ClassZero => SOME zeroI
                            | BigFloat.ClassFinite =>
                                (case BigFloat.toManExp u of
                                   NONE => SOME zeroI
                                 | SOME {man, exp} =>
                                     if IntInf.<= (man, zeroI) then SOME zeroI
                                     else if IntInf.>= (exp, zeroI) then
                                       SOME (IntInf.<< (man, Word.fromInt (IntInf.toInt exp)))
                                     else
                                       let val sh = IntInf.toInt (IntInf.~ exp) in
                                         if sh > BigFloat.bitLength u + 2 then SOME oneI
                                         else SOME (IntInf.+ (IntInf.~>> (man, Word.fromInt sh), oneI))
                                       end)
                            | _ => NONE
                          end
                      fun roundMid (b : RealBall.t) : IntInf.int option =
                        if not (RealBall.isFinite b) then NONE
                        else
                          let
                            val m = RealBall.mid b
                          in
                            case BigFloat.classOf m of
                              BigFloat.ClassZero => SOME zeroI
                            | BigFloat.ClassFinite =>
                                (case BigFloat.toManExp m of
                                   NONE => SOME zeroI
                                 | SOME {man, exp} =>
                                     if IntInf.>= (exp, zeroI) then
                                       SOME (IntInf.<< (man, Word.fromInt (IntInf.toInt exp)))
                                     else
                                       let val sh = IntInf.toInt (IntInf.~ exp) in
                                         if sh > BigFloat.bitLength m + 2 then SOME zeroI
                                         else
                                           let
                                             val half = IntInf.<< (oneI, Word.fromInt (sh - 1))
                                             val absM = IntInf.abs man
                                             val q = IntInf.~>> (IntInf.+ (absM, half), Word.fromInt sh)
                                           in
                                             SOME (if IntInf.< (man, zeroI) then IntInf.~ q else q)
                                           end
                                       end)
                            | _ => NONE
                          end
                      fun solveWithScale (prec : int, scaleMult : IntInf.int) : Nf.elt =
                        let
                          val curK = if prec <= 128 then k else Nf.newPrec (k, prec)
                          val minkRaw = buildMinkMFromH (prec, curK, mHnf)
                          val (hWork, minkWork) =
                            if n <= 1 then (mHnf, minkRaw)
                            else
                              let
                                val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
                                val uLll = lllBallCols prec {delta = delta} minkRaw
                                val hRed = IntMat.mul (mHnf, uLll)
                                val minkRed = buildMinkMFromH (prec, curK, hRed)
                              in
                                (hRed, minkRed)
                              end
                              handle MathError.Error _ => (mHnf, minkRaw)
                          val infNormOpt = ballUpperCeil (prec, BallLinAlg.realInfNorm prec minkWork)
                          val embsX0 = Nf.eltEmbed prec (curK, x0)
                          fun x0Max (i, accOpt) =
                            case accOpt of
                              NONE => NONE
                            | SOME acc =>
                                if i >= r1 then SOME acc
                                else
                                  case ballUpperCeil (prec, RealBall.abs (ComplexBall.re (Vector.sub (embsX0, i)))) of
                                    NONE => NONE
                                  | SOME c => x0Max (i + 1, SOME (IntInf.max (acc, c)))
                        in
                          case (infNormOpt, x0Max (0, SOME zeroI)) of
                            (SOME errB, SOME x0B) =>
                              let
                                val baseScale = IntInf.+ (IntInf.+ (x0B, errB), IntInf.fromInt 16)
                                val scaleC = IntInf.* (scaleMult, baseScale)
                                val rhs = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
                                  Vector.fromList [
                                    if i < r1 then
                                      RealBall.fromIntInf (IntInf.* (scaleC, IntInf.fromInt (Vector.sub (signs, i))))
                                    else RealBall.zero
                                  ]))
                              in
                                case BallLinAlg.realSolve prec (minkWork, rhs) of
                                  NONE =>
                                    if prec >= maxPrec then
                                      MathError.raiseError (MathError.Precision, "Ideal.chinese",
                                        "failed to satisfy archimedean sign constraints")
                                    else solveWithScale (prec * 2, IntInf.* (scaleMult, twoI))
                                | SOME solMat =>
                                    let
                                      fun collectY (i, acc) =
                                        if i >= n then SOME (Vector.fromList (List.rev acc))
                                        else
                                          case roundMid (BallLinAlg.realSub (solMat, i, 0)) of
                                            NONE => NONE
                                          | SOME r => collectY (i + 1, r :: acc)
                                    in
                                      case collectY (0, []) of
                                        NONE =>
                                          if prec >= maxPrec then
                                            MathError.raiseError (MathError.Precision, "Ideal.chinese",
                                              "failed to satisfy archimedean sign constraints")
                                          else solveWithScale (prec * 2, IntInf.* (scaleMult, twoI))
                                      | SOME yRounded =>
                                          let
                                            val mShift = Vector.tabulate (n, fn i =>
                                              let
                                                fun dot (j, acc) =
                                                  if j >= n then acc
                                                  else dot (j + 1, IntInf.+ (acc,
                                                    IntInf.* (IntMat.sub (hWork, i, j), Vector.sub (yRounded, j))))
                                              in
                                                dot (0, zeroI)
                                              end)
                                            val cand = Nf.eltAdd (k, x0, intVecToElt mShift)
                                          in
                                            if matchesSigns cand then cand
                                            else if prec >= maxPrec then
                                              MathError.raiseError (MathError.Precision, "Ideal.chinese",
                                                "failed to satisfy archimedean sign constraints")
                                            else solveWithScale (prec * 2, IntInf.* (scaleMult, twoI))
                                          end
                                    end
                              end
                          | _ =>
                              if prec >= maxPrec then
                                MathError.raiseError (MathError.Precision, "Ideal.chinese",
                                  "failed to satisfy archimedean sign constraints")
                              else solveWithScale (prec * 2, IntInf.* (scaleMult, twoI))
                        end
                    in
                      solveWithScale (startPrec, twoI)
                    end
                end
            end
    in
      if multD = oneI then xSigned
      else Nf.eltDiv (k, xSigned, dElt)
    end

  fun coprime (k : Nf.t, i1 : t, i2 : t) : Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.coprime", k, i1)
      val () = checkFieldMatch ("Ideal.coprime", k, i2)
    in
      if isZeroIdl i1 then
        MathError.raiseError (MathError.Domain, "Ideal.coprime", "first ideal cannot be zero")
      else if isZeroIdl i2 then
        MathError.raiseError (MathError.Domain, "Ideal.coprime", "second ideal cannot be zero")
      else
        let
          val Idl {den = d1, ...} = i1
          val ok = fromInt (k, oneI)
        in
          if d1 = oneI andalso add (k, i1, i2) = ok then Nf.one k
          else
            let
              val jIdl as Idl {hnf = jHnf, den = jDen} = inv (k, i1)
              val facs2 = factor (k, i2)
            in
              case facs2 of
                [] =>
                  if d1 = oneI then Nf.one k
                  else colAsElt (jHnf, jDen, 0)
              | _ =>
                  let
                    val jInt = Idl {hnf = jHnf, den = oneI}
                    val primes2 = List.map #1 facs2
                    val valsJ = List.map (fn pr =>
                      let val v = valAt (k, jInt, pr) in (pr, v) end) primes2
                    val vProd = List.foldl (fn ((pr, v), acc) =>
                      if v = 0 then acc
                      else mul (k, acc, pow (k, fromPrime (k, pr), IntInf.fromInt v))) ok valsJ
                    val j0 = mul (k, jInt, inv (k, vProd))
                    val pBig = List.foldl (fn ((pr, v), acc) =>
                      mul (k, acc, pow (k, fromPrime (k, pr), IntInf.fromInt (v + 1)))) ok valsJ
                    val congs = List.map (fn (pr, v) =>
                      let
                        fun findCol colIdx =
                          if colIdx >= Nf.degree k then colAsElt (jHnf, oneI, 0)
                          else
                            let val c = colAsElt (jHnf, oneI, colIdx) in
                              case Nf.eltVal (k, c, pr) of
                                SOME vc => if vc = v then c else findCol (colIdx + 1)
                              | NONE => findCol (colIdx + 1)
                            end
                      in
                        (pr, v + 1, findCol 0)
                      end) valsJ
                    val y = chinese (k, congs, NONE)
                    val uv = addToOne (k, [j0, pBig])
                    val u = List.nth (uv, 0)
                    val betaRaw = Nf.eltMul (k, y, u)
                    val modReduce = List.foldl (fn ((pr, _), acc) =>
                      mul (k, acc, fromPrime (k, pr))) jInt valsJ
                    val Idl {hnf = modHnf, ...} = modReduce
                    val betaInt = Nf.eltReduce (k, betaRaw, modHnf)
                    val betaFinal =
                      if isZeroElt betaInt then betaRaw else betaInt
                  in
                    if jDen = oneI then betaFinal
                    else Nf.eltDiv (k, betaFinal, fromIntElt (k, jDen))
                  end
            end
        end
    end

  fun appr (k : Nf.t, idl : t) : Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.appr", k, idl)
    in
      if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, "Ideal.appr", "cannot approximate zero ideal")
      else
        let
          val (nIdl, dIdl) = numDen (k, idl)
          val ok = fromInt (k, oneI)
        in
          if nIdl = ok andalso dIdl = ok then Nf.one k
          else coprime (k, inv (k, idl), mul (k, nIdl, dIdl))
        end
    end

  (* ---- twoElt ---- *)

  fun twoElt (k : Nf.t, idl as Idl {hnf = h, den} : t) : Rational.t * Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.twoElt", k, idl)
      val n = Nf.degree k
    in
      if isZeroIdl idl then (Rational.zero, Nf.zero k)
      else
        let
          val a = down (k, idl)
          val aInt = IntMat.sub (h, 0, 0)
        in
          if isDiagonalScaled (h, aInt) then (a, Nf.zero k)
          else
            let
              fun checkCandidate (v : IntInf.int vector) : bool =
                if Vector.all (fn c => c = zeroI) v then false
                else
                  let
                    val m = mulMatrixInt (k, v)
                    val hCand = colHnfModId (m, aInt)
                  in
                    hCand = h
                  end
              fun tryBasis j =
                if j >= n then NONE
                else
                  let val cj = colAsIntVec (h, j) in
                    if checkCandidate cj then SOME cj else tryBasis (j + 1)
                  end
              val colsH = Vector.tabulate (n, fn j => colAsIntVec (h, j))
              fun tryRandom (tries, bound, rng) =
                if tries <= 0 then NONE
                else
                  let
                    fun mkVec (j, r, acc) =
                      if j >= n then (acc, r)
                      else
                        let
                          val (c, r') = Random.int (~bound, bound) r
                          val cj = Vector.sub (colsH, j)
                          val cInf = IntInf.fromInt c
                          val nextAcc = Vector.tabulate (n, fn i =>
                            IntInf.+ (Vector.sub (acc, i), IntInf.* (cInf, Vector.sub (cj, i))))
                        in
                          mkVec (j + 1, r', nextAcc)
                        end
                    val (cand, rng') = mkVec (0, rng, Vector.tabulate (n, fn _ => zeroI))
                  in
                    if checkCandidate cand then SOME cand
                    else tryRandom (tries - 1, bound + (if tries mod 8 = 0 then 1 else 0), rng')
                  end
              val bIntVec =
                case tryBasis 1 of
                  SOME v => v
                | NONE =>
                    (case tryRandom (40, 2, Random.fromSeed 0w137) of
                       SOME v => v
                     | NONE =>
                         let
                           val hIntIdl = Idl {hnf = h, den = oneI}
                           val facs = factor (k, fromInt (k, aInt))
                           val congs = List.map (fn (pr, _) =>
                             let
                               val v = valAt (k, hIntIdl, pr)
                               fun findCol j =
                                 if j >= n then colAsElt (h, oneI, 0)
                                 else
                                   let val cj = colAsElt (h, oneI, j) in
                                     if Nf.eltVal (k, cj, pr) = SOME v then cj
                                     else findCol (j + 1)
                                   end
                             in
                               (pr, v + 1, findCol 0)
                             end) facs
                           val modA = IntMat.scale (aInt, h)
                           val bElt = Nf.eltReduce (k, chinese (k, congs, NONE), modA)
                         in
                           Vector.map Rational.num (Nf.toCoords bElt)
                         end)
            in
              (a, scaledIntVecToElt (bIntVec, den))
            end
        end
    end

  (* ---- LLL reduction: min, red, redModPower ---- *)

  fun min (k : Nf.t, idl as Idl {hnf = h, den} : t,
           weightsOpt : RealBall.t vector option) : Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.min", k, idl)
      val n = Nf.degree k
      val (r1, r2) = Nf.sign k
      val () =
        case weightsOpt of
          NONE => ()
        | SOME w =>
            if Vector.length w <> r1 + r2 then
              MathError.raiseError (MathError.DimensionMismatch, "Ideal.min",
                "weights length must equal r1 + r2")
            else ()
    in
      if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, "Ideal.min", "zero ideal has no nonzero elements")
      else if n = 1 then
        colAsElt (h, den, 0)
      else
        let
          val delta = Rational.make (IntInf.fromInt 99, IntInf.fromInt 100)
          fun attempt prec =
            let
              val curK = if prec <= 128 then k else Nf.newPrec (k, prec)
              val rs = Nf.roots curK
              val zk = Nf.zk curK
              val sqrt2 = RealBall.sqrt prec (RealBall.fromInt 2)
              fun wFactor idx =
                case weightsOpt of
                  NONE => RealBall.one
                | SOME w => RealElem.exp prec (Vector.sub (w, idx))
              val wScales = Vector.tabulate (r1 + r2, wFactor)
              fun evalRatPoly (p : RatPoly.t, z : ComplexBall.t) : ComplexBall.t =
                let
                  val d = RatPoly.degree p
                  fun horner (i, acc) =
                    if i < 0 then acc
                    else
                      let val ci = ComplexBall.fromRational prec (RatPoly.coeff (p, i)) in
                        horner (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, z), ci))
                      end
                in
                  if d < 0 then ComplexBall.zero else horner (d, ComplexBall.zero)
                end
              val embeds = Vector.tabulate (n, fn j =>
                let val wj = Vector.sub (zk, j) in
                  Vector.tabulate (r1 + r2, fn i => evalRatPoly (wj, Vector.sub (rs, i)))
                end)
              val minkZk = BallLinAlg.realFromRows (Vector.tabulate (n, fn row =>
                Vector.tabulate (n, fn col =>
                  let val embCol = Vector.sub (embeds, col) in
                    if row < r1 then
                      RealBall.mul prec (Vector.sub (wScales, row),
                        ComplexBall.re (Vector.sub (embCol, row)))
                    else
                      let
                        val pairIdx = (row - r1) div 2
                        val ws = RealBall.mul prec (Vector.sub (wScales, r1 + pairIdx), sqrt2)
                        val z = Vector.sub (embCol, r1 + pairIdx)
                      in
                        if (row - r1) mod 2 = 0 then RealBall.mul prec (ws, ComplexBall.re z)
                        else RealBall.mul prec (ws, ComplexBall.im z)
                      end
                  end)))
              val hReal = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j => RealBall.fromIntInf (IntMat.sub (h, i, j)))))
              val minkH = BallLinAlg.realMul prec (minkZk, hReal)
              val u = lllBallCols prec {delta = delta} minkH
              val hu = IntMat.mul (h, u)
              val uReal = BallLinAlg.realFromRows (Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j => RealBall.fromIntInf (IntMat.sub (u, i, j)))))
              val minkRed = BallLinAlg.realMul prec (minkH, uReal)
              fun colNormMid j =
                let
                  fun sumSq (i, acc) =
                    if i >= n then acc
                    else
                      let val v = BallLinAlg.realSub (minkRed, i, j) in
                        sumSq (i + 1, RealBall.add prec (acc, RealBall.sqr prec v))
                      end
                in
                  RealBall.mid (sumSq (0, RealBall.zero))
                end
              fun bestCol (j, bestIdx, bestVal) =
                if j >= n then bestIdx
                else
                  let val v = colNormMid j in
                    if BigFloat.compare (v, bestVal) = LESS then bestCol (j + 1, j, v)
                    else bestCol (j + 1, bestIdx, bestVal)
                  end
              val idx = bestCol (1, 0, colNormMid 0)
            in
              colAsElt (hu, den, idx)
            end
          fun tryPrec prec =
            attempt prec
            handle MathError.Error _ =>
              if prec >= 1024 then colAsElt (h, den, 0)
              else tryPrec (prec * 2)
        in
          tryPrec 128
        end
    end

  fun red (k : Nf.t, idl : t, weightsOpt : RealBall.t vector option) : t * Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.red", k, idl)
      val invIdl = inv (k, idl)
      val factor = min (k, invIdl, weightsOpt)
      val redIdl = mul (k, hnf (k, [factor]), idl)
    in
      (redIdl, factor)
    end

  fun redModPower (k : Nf.t, idl : t, n : int) : Nf.elt =
    let
      val () = checkFieldMatch ("Ideal.redModPower", k, idl)
    in
      if n = 0 then
        MathError.raiseError (MathError.Domain, "Ideal.redModPower", "exponent cannot be zero")
      else if isZeroIdl idl then
        MathError.raiseError (MathError.Domain, "Ideal.redModPower", "ideal cannot be zero")
      else
        let
          val nInf = IntInf.abs (IntInf.fromInt n)
          val alpha =
            if nInf = oneI then
              #2 (red (k, idl, NONE))
            else
              let
                val facs = factor (k, idl)
                val cPairs = List.mapPartial (fn (pr, v) =>
                  let val q = IntInf.div (IntInf.fromInt v, nInf) in
                    if q = zeroI then NONE else SOME (fromPrime (k, pr), IntInf.toInt q)
                  end) facs
              in
                case cPairs of
                  [] => Nf.one k
                | _ =>
                    let val cIdl = factorBack (k, cPairs) in
                      #2 (red (k, cIdl, NONE))
                    end
              end
        in
          if n < 0 then Nf.eltDiv (k, Nf.one k, alpha) else alpha
        end
    end

  (* ---- Principal units (1 + pr) / (1 + pr^e) and idealstar / ideallog ---- *)

  fun buildU1Ctx (k : Nf.t, pr : Nf.prime_ideal, e : int,
                  rf : res_field, peHnf : IntMat.t) : u1_ctx =
    let
      val () = checkPrimeIdeal ("Ideal.principalUnits", pr)
      val () =
        if e < 1 then
          MathError.raiseError (MathError.Domain, "Ideal.principalUnits",
            "exponent must be >= 1")
        else ()
    in
      if e = 1 then
        {
          pr = pr, e = 1, peHnf = peHnf, rf = rf,
          tauPows = Vector.fromList [Nf.one k],
          mCount = 0,
          basisGens = Vector.fromList [],
          basisInvs = Vector.fromList [],
          snfU = IntMat.zero (0, 0),
          cyc = [],
          snfGens = []
        }
      else
        let
          val p = #p pr
          val f = #f pr
          val mCountInf = IntInf.* (IntInf.fromInt (e - 1), IntInf.fromInt f)
          val () =
            if IntInf.> (mCountInf, IntInf.fromInt 1024) then
              MathError.raiseError (MathError.Budget, "Ideal.principalUnits",
                "principal unit group dimension (e - 1) * f exceeds budget")
            else ()
          val ff = #ff rf
          val pi = findUniformizer (k, pr)
          val tau = normalizedAnti (k, pr, rf, pi)
          val tauPows = Vector.tabulate (e, fn j =>
            if j = 0 then Nf.one k else Nf.eltPow (k, tau, IntInf.fromInt j))
          val piPows = Vector.tabulate (e, fn j =>
            if j = 0 then Nf.one k else Nf.eltReduce (k, Nf.eltPow (k, pi, IntInf.fromInt j), peHnf))
          val omegaLifts = Vector.tabulate (f, fn i =>
            let
              val ei = FiniteField.fromCoeffs (ff, Vector.tabulate (i + 1, fn m =>
                if m = i then oneI else zeroI))
            in
              rfLift (k, ei, rf)
            end)
          val mCount = (e - 1) * f
          val basisGens = Vector.tabulate (mCount, fn r =>
            let
              val j = 1 + r div f
              val i = r mod f
              val term = Nf.eltMul (k, Vector.sub (omegaLifts, i), Vector.sub (piPows, j))
            in
              Nf.eltReduce (k, Nf.eltAdd (k, Nf.one k, term), peHnf)
            end)
          val basisInvs = Vector.map (fn g =>
            invModPrPow (k, pr, rf, g, peHnf, e)) basisGens

          fun decomposeU1 (xIn : Nf.elt) : IntInf.int vector =
            let
              val exps = Array.array (mCount, zeroI)
              fun loopLevel (j : int, cur : Nf.elt) : unit =
                if j >= e then ()
                else
                  let
                    val diff = Nf.eltSub (k, cur, Nf.one k)
                    val scaled = Nf.eltMul (k, diff, Vector.sub (tauPows, j))
                    val alphaFF = rfMod (k, scaled, rf)
                    val cs = FiniteField.toCoeffs (ff, alphaFF)
                    fun applyI (i, cCur) =
                      if i >= f then loopLevel (j + 1, cCur)
                      else
                        let
                          val ci = if i < Vector.length cs then Vector.sub (cs, i) else zeroI
                          val r = (j - 1) * f + i
                        in
                          Array.update (exps, r, ci);
                          if ci = zeroI then applyI (i + 1, cCur)
                          else
                            let
                              val gInvPow = eltPowModHnf (k, Vector.sub (basisInvs, r), ci, peHnf)
                              val nextC = Nf.eltReduce (k, Nf.eltMul (k, cCur, gInvPow), peHnf)
                            in
                              applyI (i + 1, nextC)
                            end
                        end
                  in
                    applyI (0, cur)
                  end
              val () = loopLevel (1, Nf.eltReduce (k, xIn, peHnf))
            in
              Array.vector exps
            end

          (* Relation matrix R (mCount x mCount): column r is p * e_r - decomposeU1(g_r^p) *)
          val relCols = Vector.tabulate (mCount, fn r =>
            let
              val gp = eltPowModHnf (k, Vector.sub (basisGens, r), p, peHnf)
              val coeffs = decomposeU1 gp
            in
              Vector.tabulate (mCount, fn s =>
                if s = r then p
                else if s > r then IntInf.~ (Vector.sub (coeffs, s))
                else zeroI)
            end)
          val relMat = IntMat.fromCols relCols
          val {u, d, ...} = IntMat.snfWithTransforms relMat
          val uInv = invUnimodular u
          val keptPairs =
            let
              fun collect (idx, acc) =
                if idx >= Vector.length d then List.rev acc
                else
                  let val di = Vector.sub (d, idx) in
                    if IntInf.> (di, oneI) then collect (idx + 1, (idx, di) :: acc)
                    else collect (idx + 1, acc)
                  end
            in
              collect (0, [])
            end
          val keptIdx = Vector.fromList (List.map #1 keptPairs)
          val cycList = List.map #2 keptPairs
          val tRank = List.length cycList
          val snfUSliced = IntMat.tabulate (tRank, mCount, fn (rIdx, j) =>
            IntMat.sub (u, Vector.sub (keptIdx, rIdx), j))
          val snfGens = List.tabulate (tRank, fn cIdx =>
            let
              val colIdx = Vector.sub (keptIdx, cIdx)
              fun mulGen (r, acc) =
                if r >= mCount then acc
                else
                  let
                    val expRaw = IntMat.sub (uInv, r, colIdx)
                  in
                    if expRaw = zeroI then mulGen (r + 1, acc)
                    else
                      let
                        val (baseG, absExp) =
                          if IntInf.< (expRaw, zeroI) then
                            (Vector.sub (basisInvs, r), IntInf.~ expRaw)
                          else
                            (Vector.sub (basisGens, r), expRaw)
                        val gPow = eltPowModHnf (k, baseG, absExp, peHnf)
                      in
                        mulGen (r + 1, Nf.eltReduce (k, Nf.eltMul (k, acc, gPow), peHnf))
                      end
                  end
            in
              mulGen (0, Nf.eltReduce (k, Nf.one k, peHnf))
            end)
        in
          {
            pr = pr, e = e, peHnf = peHnf, rf = rf,
            tauPows = tauPows,
            mCount = mCount,
            basisGens = basisGens,
            basisInvs = basisInvs,
            snfU = snfUSliced,
            cyc = cycList,
            snfGens = snfGens
          }
        end
    end

  fun u1Log (k : Nf.t, u1 : u1_ctx, xIn : Nf.elt) : IntInf.int list =
    if #e u1 <= 1 then []
    else
      let
        val mCount = #mCount u1
        val f = #f (#pr u1)
        val rf = #rf u1
        val ff = #ff rf
        val peHnf = #peHnf u1
        val exps = Array.array (mCount, zeroI)
        fun loopLevel (j : int, cur : Nf.elt) : unit =
          if j >= #e u1 then ()
          else
            let
              val diff = Nf.eltSub (k, cur, Nf.one k)
              val scaled = Nf.eltMul (k, diff, Vector.sub (#tauPows u1, j))
              val alphaFF = rfMod (k, scaled, rf)
              val cs = FiniteField.toCoeffs (ff, alphaFF)
              fun applyI (i, cCur) =
                if i >= f then loopLevel (j + 1, cCur)
                else
                  let
                    val ci = if i < Vector.length cs then Vector.sub (cs, i) else zeroI
                    val r = (j - 1) * f + i
                  in
                    Array.update (exps, r, ci);
                    if ci = zeroI then applyI (i + 1, cCur)
                    else
                      let
                        val gInvPow = eltPowModHnf (k, Vector.sub (#basisInvs u1, r), ci, peHnf)
                        val nextC = Nf.eltReduce (k, Nf.eltMul (k, cCur, gInvPow), peHnf)
                      in
                        applyI (i + 1, nextC)
                      end
                  end
            in
              applyI (0, cur)
            end
        val () = loopLevel (1, Nf.eltReduce (k, xIn, peHnf))
        val cVec = Array.vector exps
        val uMat = #snfU u1
      in
        List.tabulate (List.length (#cyc u1), fn rowIdx =>
          let
            val di = List.nth (#cyc u1, rowIdx)
            fun dot (j, acc) =
              if j >= mCount then IntInf.mod (acc, di)
              else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, rowIdx, j),
                                                        Vector.sub (cVec, j))))
          in
            dot (0, zeroI)
          end)
      end

  fun principalUnits (k : Nf.t, pr : Nf.prime_ideal, e : int)
        : AbelianGroup.t * Nf.elt list =
    let
      val () = checkPrimeIdeal ("Ideal.principalUnits", pr)
      val () =
        if e < 1 then
          MathError.raiseError (MathError.Domain, "Ideal.principalUnits",
            "exponent must be >= 1")
        else ()
      val peIdl = pow (k, fromPrime (k, pr), IntInf.fromInt e)
      val Idl {hnf = peHnf, ...} = peIdl
      val rf = resFieldInit (k, pr)
      val ctx = buildU1Ctx (k, pr, e, rf, peHnf)
    in
      (AbelianGroup.fromInvariants (0, #cyc ctx), #snfGens ctx)
    end

  fun star (k : Nf.t, (idealMod, archMask) : modulus) : bid =
    let
      val () = checkFieldMatch ("Ideal.star", k, idealMod)
      val n = Nf.degree k
      val (r1, _) = Nf.sign k
      val Idl {den, ...} = idealMod
      val () =
        if isZeroIdl idealMod orelse den <> oneI then
          MathError.raiseError (MathError.Domain, "Ideal.star",
            "modulus ideal must be nonzero and integral")
        else ()
      val () =
        if Vector.length archMask <> r1 then
          MathError.raiseError (MathError.DimensionMismatch, "Ideal.star",
            "archMask length must equal r1")
        else ()
      val facs = factor (k, idealMod)
      val primeComps = List.map (fn (pr, e) =>
        let
          val p = #p pr
          val f = #f pr
          val peIdl = pow (k, fromPrime (k, pr), IntInf.fromInt e)
          val Idl {hnf = peHnf, ...} = peIdl
          val rf = resFieldInit (k, pr)
          val ff = #ff rf
          val q = powInf (p, f)
          val tameOrd = IntInf.- (q, oneI)
          val {gen = primFF, groupOrderFactors = tameFactors} = FiniteField.primRoot ff
          val z0 = rfLift (k, primFF, rf)
          val tameGen =
            if e = 1 orelse tameOrd = oneI then z0
            else
              let
                fun teich (cur, stepsLeft) =
                  if stepsLeft <= 0 then cur
                  else if eltPowModHnf (k, cur, tameOrd, peHnf) = Nf.one k then cur
                  else teich (eltPowModHnf (k, cur, q, peHnf), stepsLeft - 1)
              in
                teich (Nf.eltReduce (k, z0, peHnf), e)
              end
          val u1 = buildU1Ctx (k, pr, e, rf, peHnf)
        in
          {
            pr = pr, e = e, peHnf = peHnf, rf = rf,
            tameOrd = tameOrd, tameFactors = tameFactors,
            tamePrimFF = primFF, tameGen = tameGen, u1 = u1
          }
        end) facs

      val archIndices =
        let
          fun collect (i, acc) =
            if i >= r1 then List.rev acc
            else if Vector.sub (archMask, i) then collect (i + 1, i :: acc)
            else collect (i + 1, acc)
        in
          collect (0, [])
        end

      (* Collect all cyclic components (order, globalLiftGen) *)
      val allPosSigns = Vector.tabulate (r1, fn i => if Vector.sub (archMask, i) then 1 else 0)
      val archOptPos = if List.null archIndices then NONE else SOME allPosSigns

      val primeCycGens : (IntInf.int * Nf.elt) list =
        List.concat (List.map (fn pc =>
          let
            val prSelf = #pr pc
            fun liftLocal (gLoc : Nf.elt) : Nf.elt =
              let
                val congs = List.map (fn pc2 =>
                  if #pr pc2 = prSelf then (#pr pc2, #e pc2, gLoc)
                  else (#pr pc2, #e pc2, Nf.one k)) primeComps
              in
                chinese (k, congs, archOptPos)
              end
            val tameList =
              if IntInf.> (#tameOrd pc, oneI) then [(#tameOrd pc, liftLocal (#tameGen pc))]
              else []
            val u1List = ListPair.map (fn (ord, g) => (ord, liftLocal g))
                           (#cyc (#u1 pc), #snfGens (#u1 pc))
          in
            tameList @ u1List
          end) primeComps)

      val archCycGens : (IntInf.int * Nf.elt) list =
        List.map (fn jPlace =>
          let
            val signs = Vector.tabulate (r1, fn i =>
              if i = jPlace then ~1
              else if Vector.sub (archMask, i) then 1
              else 0)
            val congs = List.map (fn pc => (#pr pc, #e pc, Nf.one k)) primeComps
          in
            (twoI, chinese (k, congs, SOME signs))
          end) archIndices

      val rawCycGens = primeCycGens @ archCycGens
      val lLen = List.length rawCycGens
    in
      if lLen = 0 then
        {
          deg = n, r1 = r1, idealMod = idealMod, archMask = archMask,
          primeComps = primeComps, archIndices = archIndices,
          snfU = IntMat.zero (0, 0), cyc = [], abGrp = AbelianGroup.fromInvariants (0, []),
          gens = []
        }
      else
        let
          val ordersVec = Vector.fromList (List.map #1 rawCycGens)
          val gVec = Vector.fromList (List.map #2 rawCycGens)
          val diagMat = IntMat.diagonal ordersVec
          val {u, d, ...} = IntMat.snfWithTransforms diagMat
          val uInv = invUnimodular u
          val keptPairs =
            let
              fun collect (idx, acc) =
                if idx >= Vector.length d then List.rev acc
                else
                  let val di = Vector.sub (d, idx) in
                    if IntInf.> (di, oneI) then collect (idx + 1, (idx, di) :: acc)
                    else collect (idx + 1, acc)
                  end
            in
              collect (0, [])
            end
          val keptIdx = Vector.fromList (List.map #1 keptPairs)
          val cycList = List.map #2 keptPairs
          val tRank = List.length cycList
          val snfUSliced = IntMat.tabulate (tRank, lLen, fn (rIdx, j) =>
            IntMat.sub (u, Vector.sub (keptIdx, rIdx), j))
          val nPrimeComps = List.foldl (fn (pc, acc) =>
            acc + (if IntInf.> (#tameOrd pc, oneI) then 1 else 0) + List.length (#cyc (#u1 pc)))
            0 primeComps
          val Idl {hnf = modHnf, ...} = idealMod
          val globalGens = List.tabulate (tRank, fn cIdx =>
            let
              val colIdx = Vector.sub (keptIdx, cIdx)
              fun mulGen (lIdx, acc) =
                if lIdx >= lLen then acc
                else
                  let
                    val ordL = Vector.sub (ordersVec, lIdx)
                    val expRaw = IntInf.mod (IntMat.sub (uInv, lIdx, colIdx), ordL)
                  in
                    if expRaw = zeroI then mulGen (lIdx + 1, acc)
                    else
                      let
                        val gPow = eltPowModHnf (k, Vector.sub (gVec, lIdx), expRaw, modHnf)
                      in
                        mulGen (lIdx + 1, Nf.eltReduce (k, Nf.eltMul (k, acc, gPow), modHnf))
                      end
                  end
              val gModI =
                if List.null primeComps then Nf.one k
                else mulGen (0, Nf.eltReduce (k, Nf.one k, modHnf))
            in
              if List.null archIndices then gModI
              else
                let
                  val targetSigns = Vector.tabulate (r1, fn i =>
                    if not (Vector.sub (archMask, i)) then 0
                    else
                      let
                        fun findArchPos (pos, []) = ~1
                          | findArchPos (pos, pIdx :: rest) =
                              if pIdx = i then pos else findArchPos (pos + 1, rest)
                        val aPos = findArchPos (0, archIndices)
                        val eSign = IntMat.sub (uInv, nPrimeComps + aPos, colIdx)
                      in
                        if IntInf.mod (eSign, twoI) = oneI then ~1 else 1
                      end)
                  val congs = List.map (fn pc => (#pr pc, #e pc, gModI)) primeComps
                in
                  chinese (k, congs, SOME targetSigns)
                end
            end)
        in
          {
            deg = n, r1 = r1, idealMod = idealMod, archMask = archMask,
            primeComps = primeComps, archIndices = archIndices,
            snfU = snfUSliced, cyc = cycList, abGrp = AbelianGroup.fromInvariants (0, cycList),
            gens = globalGens
          }
        end
    end

  fun bidGroup (b : bid) : AbelianGroup.t = #abGrp b
  fun bidGens (b : bid) : Nf.elt list = #gens b

  fun log (k : Nf.t, x : Nf.elt, b : bid) : IntInf.int list =
    let
      val () =
        if Nf.degree k <> #deg b then
          MathError.raiseError (MathError.DimensionMismatch, "Ideal.log",
            "number field degree does not match bid")
        else ()
      val () =
        if isZeroElt x then
          MathError.raiseError (MathError.Domain, "Ideal.log", "cannot take discrete log of zero")
        else ()
      val primeVecs = List.concat (List.map (fn pc =>
        let
          val pr = #pr pc
          val e = #e pc
        in
          case Nf.eltVal (k, x, pr) of
            SOME 0 =>
              let
                val rf = #rf pc
                val ff = #ff rf
                val pi = findUniformizer (k, pr)
                val xInt = liftIntegralModPrPow (k, pr, rf, pi, x, e, #peHnf pc)
                val tameLog =
                  if IntInf.<= (#tameOrd pc, oneI) then []
                  else
                    let
                      val xFF = rfModIntegral (k, xInt, rf)
                    in
                      case FiniteField.dlog (ff, xFF, #tamePrimFF pc, SOME (#tameFactors pc)) of
                        SOME d => [d]
                      | NONE => MathError.raiseError (MathError.Domain, "Ideal.log",
                                  "finite-field discrete log failed")
                    end
                val u1Part =
                  if e <= 1 then []
                  else
                    let
                      val uElt =
                        case tameLog of
                          [] => xInt
                        | [d0] =>
                            let
                              val negD0 = IntInf.mod (IntInf.- (#tameOrd pc, d0), #tameOrd pc)
                              val zInv = eltPowModHnf (k, #tameGen pc, negD0, #peHnf pc)
                            in
                              Nf.eltReduce (k, Nf.eltMul (k, xInt, zInv), #peHnf pc)
                            end
                        | _ => xInt
                    in
                      u1Log (k, #u1 pc, uElt)
                    end
              in
                tameLog @ u1Part
              end
          | _ => MathError.raiseError (MathError.Domain, "Ideal.log",
                   "element is not coprime to modulus ideal")
        end) (#primeComps b))
      val archVecs =
        if List.null (#archIndices b) then []
        else
          let
            val signs = Nf.eltSign (k, x)
          in
            List.map (fn j =>
              let val sj = Vector.sub (signs, j) in
                if sj = ~1 then oneI
                else if sj = 1 then zeroI
                else MathError.raiseError (MathError.Domain, "Ideal.log",
                       "indeterminate sign at real place")
              end) (#archIndices b)
          end
      val cVec = Vector.fromList (primeVecs @ archVecs)
      val lLen = Vector.length cVec
      val uMat = #snfU b
    in
      List.tabulate (List.length (#cyc b), fn rowIdx =>
        let
          val di = List.nth (#cyc b, rowIdx)
          fun dot (j, acc) =
            if j >= lLen then IntInf.mod (acc, di)
            else dot (j + 1, IntInf.+ (acc, IntInf.* (IntMat.sub (uMat, rowIdx, j),
                                                      Vector.sub (cVec, j))))
        in
          dot (0, zeroI)
        end)
    end

  (* ---- Galois inertia & Frobenius: frobenius, ramGroups ---- *)

  fun autoToPerm (k : Nf.t, galAutos : RatPoly.t list, sigma : RatPoly.t) : Perm.t =
    let
      val n = Nf.degree k
      val () =
        if List.length galAutos <> n then
          MathError.raiseError (MathError.Domain, "Ideal.autoToPerm",
            "galAutos must contain deg(K) automorphisms")
        else ()
      val tauElts = Vector.fromList (List.map (fn tau => Nf.algToBasis (k, tau)) galAutos)
      val imgs = Vector.tabulate (n, fn j =>
        let
          val img = Nf.galoisApply (k, sigma, Vector.sub (tauElts, j))
          fun findIdx m =
            if m >= n then
              MathError.raiseError (MathError.Domain, "Ideal.autoToPerm",
                "automorphism list is not closed under composition")
            else if Vector.sub (tauElts, m) = img then m + 1
            else findIdx (m + 1)
        in
          findIdx 0
        end)
    in
      Perm.fromImages imgs
    end

  fun frobenius (k : Nf.t, galAutos : RatPoly.t list, pr : Nf.prime_ideal) : Perm.t =
    let
      val () = checkPrimeIdeal ("Ideal.frobenius", pr)
      val n = Nf.degree k
      val () =
        if List.length galAutos <> n then
          MathError.raiseError (MathError.Domain, "Ideal.frobenius",
            "field must be Galois with deg(K) automorphisms")
        else ()
      val () =
        if #e pr <> 1 then
          MathError.raiseError (MathError.Domain, "Ideal.frobenius",
            "Frobenius automorphism is only defined for unramified primes")
        else ()
      val p = #p pr
      val rf = resFieldInit (k, pr)
      val ff = #ff rf
      val basis = Vector.tabulate (n, fn j => basisElt (k, j))
      val basisPows = Vector.tabulate (n, fn j =>
        FiniteField.pow (ff, rfModIntegral (k, Vector.sub (basis, j), rf), p))
      fun isFrob (sigma : RatPoly.t) : bool =
        let
          fun chk j =
            if j >= n then true
            else
              let
                val img = Nf.galoisApply (k, sigma, Vector.sub (basis, j))
              in
                rfMod (k, img, rf) = Vector.sub (basisPows, j) andalso chk (j + 1)
              end
        in
          chk 0
        end
    in
      case List.find isFrob galAutos of
        SOME sigma => autoToPerm (k, galAutos, sigma)
      | NONE =>
          MathError.raiseError (MathError.Domain, "Ideal.frobenius",
            "no matching Frobenius automorphism found in galAutos")
    end

  fun ramGroups (k : Nf.t, galAutos : RatPoly.t list, pr : Nf.prime_ideal) : Perm.t list list =
    let
      val () = checkPrimeIdeal ("Ideal.ramGroups", pr)
      val n = Nf.degree k
      val () =
        if List.length galAutos <> n then
          MathError.raiseError (MathError.Domain, "Ideal.ramGroups",
            "field must be Galois with deg(K) automorphisms")
        else ()
      val basis = Vector.tabulate (n, fn j => basisElt (k, j))
      fun ramOrder (sigma : RatPoly.t) : int option =
        let
          fun loop (j, minV) =
            if j >= n then minV
            else
              let
                val wj = Vector.sub (basis, j)
                val diff = Nf.eltSub (k, Nf.galoisApply (k, sigma, wj), wj)
              in
                case Nf.eltVal (k, diff, pr) of
                  NONE => loop (j + 1, minV)
                | SOME v =>
                    let
                      val nextMin =
                        case minV of
                          NONE => SOME v
                        | SOME cur => SOME (Int.min (cur, v))
                    in
                      loop (j + 1, nextMin)
                    end
              end
        in
          loop (0, NONE)
        end
      val classified = List.map (fn sigma =>
        (autoToPerm (k, galAutos, sigma), ramOrder sigma)) galAutos
      val vMax = List.foldl (fn ((_, vOpt), acc) =>
        case vOpt of
          NONE => acc
        | SOME v => Int.max (acc, v)) 0 classified
      fun sortPerms (ps : Perm.t list) : Perm.t list =
        let
          fun split [] = ([], [])
            | split [a] = ([a], [])
            | split (a :: b :: r) = let val (l, rr) = split r in (a :: l, b :: rr) end
          fun merge ([], ys) = ys
            | merge (xs, []) = xs
            | merge (a :: as0, b :: bs0) =
                if IntInf.<= (Perm.permToNum a, Perm.permToNum b) then a :: merge (as0, b :: bs0)
                else b :: merge (a :: as0, bs0)
          fun msort [] = []
            | msort [a] = [a]
            | msort l = let val (a, b) = split l in merge (msort a, msort b) end
        in
          msort ps
        end
    in
      if vMax <= 0 then []
      else
        List.tabulate (vMax, fn i =>
          let
            val thresh = i + 1
            val gi = List.mapPartial (fn (perm, vOpt) =>
              case vOpt of
                NONE => SOME perm
              | SOME v => if v >= thresh then SOME perm else NONE) classified
          in
            sortPerms gi
          end)
    end

  (* ---- Bounded-norm ideal enumeration: list, listArch ---- *)

  fun list (k : Nf.t, bound : int) : t list vector =
    if bound < 0 then
      MathError.raiseError (MathError.Domain, "Ideal.list", "norm bound must be >= 0")
    else if bound > 2000000 then
      MathError.raiseError (MathError.Budget, "Ideal.list", "norm bound exceeds enumeration budget")
    else if bound = 0 then
      Vector.fromList []
    else
      let
        val boundInf = IntInf.fromInt bound
        val buckets : t list Array.array = Array.array (bound + 1, [])
        val ok = fromInt (k, oneI)
        val () = Array.update (buckets, 1, [ok])
        val primes = Prime.primesInRange (twoI, boundInf)
        fun processPrime p =
          let
            val prs = primeDec (k, p, NONE)
            fun processPr (pr : Nf.prime_ideal) =
              let
                val qInf = powInf (p, #f pr)
              in
                if IntInf.> (qInf, boundInf) then ()
                else
                  let
                    val q = IntInf.toInt qInf
                    val prIdl = fromPrime (k, pr)
                    fun buildPows (curIdl, curN, acc) =
                      if curN > bound then Vector.fromList (List.rev acc)
                      else
                        let
                          val nxtN = IntInf.* (IntInf.fromInt curN, qInf)
                          val acc' = (curN, curIdl) :: acc
                        in
                          if IntInf.> (nxtN, boundInf) then Vector.fromList (List.rev acc')
                          else buildPows (mul (k, curIdl, prIdl), IntInf.toInt nxtN, acc')
                        end
                    val pows = buildPows (prIdl, q, [])
                    val nPows = Vector.length pows
                    fun loopM m =
                      if m < 1 then ()
                      else
                        let
                          val existing = Array.sub (buckets, m)
                        in
                          if not (List.null existing) then
                            let
                              fun addPow idx =
                                if idx >= nPows then ()
                                else
                                  let
                                    val (qk, pkIdl) = Vector.sub (pows, idx)
                                    val target = m * qk
                                  in
                                    if target > bound then ()
                                    else
                                      let
                                        val newIdls = List.map (fn idl => mul (k, idl, pkIdl)) existing
                                      in
                                        Array.update (buckets, target,
                                          List.revAppend (newIdls, Array.sub (buckets, target)));
                                        addPow (idx + 1)
                                      end
                                  end
                            in
                              addPow 0
                            end
                          else ();
                          loopM (m - 1)
                        end
                  in
                    loopM (bound div q)
                  end
              end
          in
            List.app processPr prs
          end
        val () = Vector.app processPrime primes
      in
        Vector.tabulate (bound, fn i => Array.sub (buckets, i + 1))
      end

  fun listArch (k : Nf.t, ideals : t list vector, archMask : bool vector)
        : (t * bid) list vector =
    let
      val (r1, _) = Nf.sign k
      val () =
        if Vector.length archMask <> r1 then
          MathError.raiseError (MathError.DimensionMismatch, "Ideal.listArch",
            "archMask length must equal r1")
        else ()
    in
      Vector.map (List.map (fn idl => (idl, star (k, (idl, archMask))))) ideals
    end
end
