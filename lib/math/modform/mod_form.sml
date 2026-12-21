(* Classical modular forms of integer and half-integral weight on Gamma_0(N)
   and Gamma_1(N) with Nebentypus: dimensions, Sturm bounds, trace formula,
   space bases, eigenform splitting, Hecke operators, Atkin-Lehner involutions,
   cusps, Fourier expansions, and built-in constructors.

   Implements: MOD_FORM *)

structure ModForm :> MOD_FORM =
struct
  (* ---- Basic integer and rational constants ---- *)

  val i0 : IntInf.int = IntInf.fromInt 0
  val i1 : IntInf.int = IntInf.fromInt 1
  val i2 : IntInf.int = IntInf.fromInt 2
  val i3 : IntInf.int = IntInf.fromInt 3
  val i4 : IntInf.int = IntInf.fromInt 4
  val i6 : IntInf.int = IntInf.fromInt 6
  val i12 : IntInf.int = IntInf.fromInt 12
  val i24 : IntInf.int = IntInf.fromInt 24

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

  fun powRat (r : Rational.t, e : int) : Rational.t =
    if e = 0 then Rational.one
    else Rational.pow (r, e)

  fun gcdInt (a : int, b : int) : int =
    IntInf.toInt (FactorInt.gcd (IntInf.fromInt a, IntInf.fromInt b))

  fun lcmInt (a : int, b : int) : int =
    IntInf.toInt (FactorInt.lcm (IntInf.fromInt a, IntInf.fromInt b))

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (IntInf.mod (a, m), m)
    in
      if g = i1 then IntInf.mod (u, m)
      else MathError.raiseError (MathError.DivByZero, "ModForm.invMod", "non-invertible residue")
    end

  fun crtPair (a : IntInf.int, m1 : IntInf.int, b : IntInf.int, m2 : IntInf.int) : IntInf.int =
    if m1 = i1 then IntInf.mod (b, m2)
    else if m2 = i1 then IntInf.mod (a, m1)
    else
      let
        val {g, u, ...} = FactorInt.gcdExt (m1, m2)
        val diff = IntInf.- (b, a)
      in
        if IntInf.mod (diff, g) <> i0 then
          MathError.raiseError (MathError.Domain, "ModForm.crtPair", "incompatible congruences")
        else
          let
            val lcmM = IntInf.div (IntInf.* (m1, m2), g)
            val step = IntInf.* (u, IntInf.div (diff, g))
            val res = IntInf.+ (a, IntInf.* (m1, step))
          in
            IntInf.mod (res, lcmM)
          end
      end

  fun valuationInt (n : int, p : int) : int =
    let
      fun go (x, acc) = if x mod p = 0 then go (x div p, acc + 1) else acc
    in
      if n = 0 then 0 else go (Int.abs n, 0)
    end

  fun isHalfInt (w : Rational.t) : bool =
    let val d = Rational.den w
    in d = i1 orelse d = i2 end

  fun isIntegralWeight (w : Rational.t) : bool = Rational.den w = i1

  fun twoWeight (w : Rational.t) : int =
    IntInf.toInt (Rational.num (Rational.* (w, Rational.fromInt 2)))

  fun ceilWeight (w : Rational.t) : int =
    if Rational.den w = i1 then IntInf.toInt (Rational.num w)
    else (IntInf.toInt (Rational.num w) + 1) div 2

  (* ---- Public types ---- *)

  datatype subspace_kind =
      NewCuspidal
    | Cuspidal
    | OldCuspidal
    | Eisenstein
    | FullSpace
    | DihedralWeight1

  type params = {
    level : int,
    weight : Rational.t,
    nebentypus : ZnStar.group * ZnStar.dchar
  }

  (* ---- Cyclotomic / character field arithmetic ---- *)

  type char_field = {
    order : int,
    poly : IntPoly.t,
    rpoly : RatPoly.t,
    isRat : bool
  }

  fun cycloPoly (m : int) : IntPoly.t =
    if m <= 1 then IntPoly.sub (IntPoly.x, IntPoly.one)
    else if m = 2 then IntPoly.add (IntPoly.x, IntPoly.one)
    else
      let
        val divs = FactorInt.divisors (IntInf.fromInt m)
        fun xnMinus1 k =
          IntPoly.fromCoeffs (Vector.tabulate (k + 1, fn i =>
            if i = 0 then IntInf.~ i1 else if i = k then i1 else i0))
        fun build (k : int) : IntPoly.t =
          if k = 1 then IntPoly.sub (IntPoly.x, IntPoly.one)
          else
            let
              val ds = FactorInt.divisors (IntInf.fromInt k)
              fun loop (idx, cur) =
                if idx >= Vector.length ds then cur
                else
                  let val d = IntInf.toInt (Vector.sub (ds, idx))
                  in
                    if d < k then
                      case IntPoly.exactDiv (cur, build d) of
                        SOME q => loop (idx + 1, q)
                      | NONE => loop (idx + 1, cur)
                    else loop (idx + 1, cur)
                  end
            in
              loop (0, xnMinus1 k)
            end
        val _ = divs
      in
        build m
      end

  fun charFieldOf (g : ZnStar.group, chi : ZnStar.dchar) : char_field =
    let
      val ord = IntInf.toInt (ZnStar.charOrder (g, chi))
    in
      if ord <= 2 then
        {order = ord, poly = IntPoly.x, rpoly = RatPoly.x, isRat = true}
      else
        let
          val p = cycloPoly ord
        in
          {order = ord, poly = p, rpoly = RatPoly.fromIntPoly p, isRat = false}
        end
    end

  fun cfFieldCtx (cf : char_field) : RatPoly.t RingCtx.field_ctx =
    let
      val modP = #rpoly cf
      val isR = #isRat cf
      fun norm p =
        if isR then RatPoly.const (RatPoly.coeff (p, 0))
        else #2 (RatPoly.divRem (p, modP))
      fun addF (a, b) = RatPoly.add (a, b)
      fun subF (a, b) = RatPoly.sub (a, b)
      fun negF a = RatPoly.neg a
      fun mulF (a, b) =
        if isR then
          RatPoly.const (Rational.* (RatPoly.coeff (a, 0), RatPoly.coeff (b, 0)))
        else norm (RatPoly.mul (a, b))
      fun invF a =
        if RatPoly.isZero a then
          MathError.raiseError (MathError.DivByZero, "ModForm.cfInv", "division by zero in character field")
        else if isR then
          RatPoly.const (Rational.inv (RatPoly.coeff (a, 0)))
        else
          let
            val {g, u, ...} = RatPoly.gcdExt (a, modP)
            val lc = RatPoly.lead g
          in
            norm (RatPoly.scale (Rational.inv lc, u))
          end
      fun divFF (a, b) = mulF (a, invF b)
      fun cmp (a, b) =
        let
          val da = RatPoly.degree a
          val db = RatPoly.degree b
        in
          if da < db then LESS
          else if da > db then GREATER
          else
            let
              fun loop i =
                if i < 0 then EQUAL
                else
                  case Rational.compare (RatPoly.coeff (a, i), RatPoly.coeff (b, i)) of
                    EQUAL => loop (i - 1)
                  | ord => ord
            in
              loop da
            end
        end
      val ring : RatPoly.t RingCtx.ring_ctx = {
        name = "Q(chi)",
        isCommutative = true,
        characteristic = i0,
        zero = RatPoly.zero,
        one = RatPoly.one,
        isZero = RatPoly.isZero,
        equal = (fn (a, b) => a = b),
        compare = cmp,
        toString = (fn p => RatPoly.toString ("t", p)),
        add = addF,
        sub = subF,
        neg = negF,
        mul = mulF,
        fromInt = (fn n => RatPoly.const (Rational.fromIntInf n)),
        invOpt = (fn a => if RatPoly.isZero a then NONE else SOME (invF a))
      }
    in
      {
        ring = ring,
        inv = invF,
        divF = divFF,
        fromRational = RatPoly.const
      }
    end

  fun ratPolyFieldCtx (modPoly : RatPoly.t) : RatPoly.t RingCtx.field_ctx =
    let
      val isDeg1 = RatPoly.degree modPoly <= 1
      fun norm p =
        if isDeg1 then
          let
            val r =
              if RatPoly.degree modPoly = 1 then
                Rational./ (Rational.~ (RatPoly.coeff (modPoly, 0)), RatPoly.lead modPoly)
              else Rational.zero
          in
            RatPoly.const (RatPoly.eval (p, r))
          end
        else #2 (RatPoly.divRem (p, modPoly))
      fun addF (a, b) = RatPoly.add (a, b)
      fun subF (a, b) = RatPoly.sub (a, b)
      fun negF a = RatPoly.neg a
      fun mulF (a, b) = norm (RatPoly.mul (a, b))
      fun invF a =
        if RatPoly.isZero a then
          MathError.raiseError (MathError.DivByZero, "ModForm.fieldInv", "division by zero in coefficient field")
        else if isDeg1 then
          RatPoly.const (Rational.inv (RatPoly.coeff (norm a, 0)))
        else
          let
            val {g, u, ...} = RatPoly.gcdExt (a, modPoly)
          in
            norm (RatPoly.scale (Rational.inv (RatPoly.lead g), u))
          end
      fun cmp (a, b) =
        let
          val da = RatPoly.degree a
          val db = RatPoly.degree b
        in
          if da < db then LESS
          else if da > db then GREATER
          else
            let
              fun loop i =
                if i < 0 then EQUAL
                else
                  case Rational.compare (RatPoly.coeff (a, i), RatPoly.coeff (b, i)) of
                    EQUAL => loop (i - 1)
                  | ord => ord
            in
              loop da
            end
        end
      val ring : RatPoly.t RingCtx.ring_ctx = {
        name = "Q(f)",
        isCommutative = true,
        characteristic = i0,
        zero = RatPoly.zero,
        one = RatPoly.one,
        isZero = RatPoly.isZero,
        equal = (fn (a, b) => a = b),
        compare = cmp,
        toString = (fn p => RatPoly.toString ("y", p)),
        add = addF,
        sub = subF,
        neg = negF,
        mul = mulF,
        fromInt = (fn n => RatPoly.const (Rational.fromIntInf n)),
        invOpt = (fn a => if RatPoly.isZero a then NONE else SOME (invF a))
      }
    in
      {
        ring = ring,
        inv = invF,
        divF = (fn (a, b) => mulF (a, invF b)),
        fromRational = RatPoly.const
      }
    end

  fun evalChiField (cf : char_field, g : ZnStar.group, chi : ZnStar.dchar, x : IntInf.int) : RatPoly.t =
    let
      val m = ZnStar.modulus g
    in
      if FactorInt.gcd (x, m) <> i1 then RatPoly.zero
      else
        let
          val r = ZnStar.charEvalRat (g, chi, x)
        in
          if #isRat cf then
            if Rational.isZero r then RatPoly.one
            else RatPoly.const (Rational.fromInt ~1)
          else
            let
              val e = IntInf.toInt (Rational.num (Rational.* (r, Rational.fromInt (#order cf))))
              val p = RatPoly.pow (RatPoly.x, e)
            in
              #2 (RatPoly.divRem (p, #rpoly cf))
            end
        end
    end

  fun trivialChar (n : int) : ZnStar.group * ZnStar.dchar =
    let
      val g = ZnStar.init (IntInf.fromInt n)
      val c = ZnStar.conreyChar (g, i1)
    in
      (g, c)
    end

  fun kroneckerFundDisc (d : IntInf.int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.abs d)
      val sfPos = List.foldl (fn ((p, e), acc) =>
        if e mod 2 = 1 then IntInf.* (acc, p) else acc) i1 factors
      val sf = if IntInf.< (d, i0) then IntInf.~ sfPos else sfPos
    in
      if IntInf.mod (sf, i4) = i1 then sf else IntInf.* (i4, sf)
    end

  fun kroneckerChar (d : IntInf.int, n : int) : ZnStar.group * ZnStar.dchar =
    if d = i0 then
      MathError.raiseError (MathError.Domain, "ModForm.kroneckerChar", "Kronecker discriminant must be non-zero")
    else
      let
        val fundD = kroneckerFundDisc d
        val cond = IntInf.abs fundD
        val nInf = IntInf.fromInt n
      in
        if IntInf.mod (nInf, cond) <> i0 then
          MathError.raiseError (MathError.Domain, "ModForm.kroneckerChar",
            "Kronecker character conductor does not divide level")
        else
          let
            val g = ZnStar.init nInf
            val gs = ZnStar.gens g
            val ab = ZnStar.abelianGroup g
            val cyc = AbelianGroup.cyc ab
            val exps = ListPair.map (fn (gen, ord) =>
              if ArithFn.kronecker (fundD, gen) < 0 then IntInf.div (ord, i2) else i0) (gs, cyc)
          in
            (g, ZnStar.charFromVec (g, exps))
          end
      end

  fun normalizeParams (oper : string, p : params) : params =
    let
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val nInf = IntInf.fromInt n
      val gMod = ZnStar.modulus g
    in
      if n < 1 then
        MathError.raiseError (MathError.Domain, oper, "level must be >= 1")
      else if not (isHalfInt w) then
        MathError.raiseError (MathError.Domain, oper, "weight must be an integer or half-integer")
      else if gMod = nInf then
        p
      else if IntInf.mod (nInf, gMod) = i0 then
        {level = n, weight = w, nebentypus = ZnStar.charInduce (g, chi, nInf)}
      else
        MathError.raiseError (MathError.Domain, oper, "character modulus does not divide level")
    end

  fun checkParity (p : params) : bool =
    let
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val isOddChi = ZnStar.charIsOdd (g, chi)
    in
      if Rational.sign w < 0 then false
      else if isIntegralWeight w then
        let val k = IntInf.toInt (Rational.num w)
        in isOddChi = (k mod 2 = 1) end
      else
        (n mod 4 = 0) andalso (not isOddChi)
    end

  (* Restrict character mod N to divisor M (requires cond(chi) | M) *)
  fun restrictChar (g : ZnStar.group, chi : ZnStar.dchar, m : int) : ZnStar.group * ZnStar.dchar =
    let
      val mInf = IntInf.fromInt m
      val (g0, chi0) = ZnStar.charToPrimitive (g, chi)
      val cond = ZnStar.modulus g0
    in
      if IntInf.mod (mInf, cond) <> i0 then
        MathError.raiseError (MathError.Domain, "ModForm.restrictChar", "conductor does not divide level")
      else if cond = mInf then (g0, chi0)
      else ZnStar.charInduce (g0, chi0, mInf)
    end

  fun mulChars (n : int, gc1 : ZnStar.group * ZnStar.dchar, gc2 : ZnStar.group * ZnStar.dchar)
        : ZnStar.group * ZnStar.dchar =
    let
      val nInf = IntInf.fromInt n
      val (_, c1) = ZnStar.charInduce (#1 gc1, #2 gc1, nInf)
      val (g, c2) = ZnStar.charInduce (#1 gc2, #2 gc2, nInf)
    in
      (g, ZnStar.charMul (g, c1, c2))
    end

  fun charsEqual (gc1 : ZnStar.group * ZnStar.dchar, gc2 : ZnStar.group * ZnStar.dchar) : bool =
    let
      val (g1, c1) = ZnStar.charToPrimitive gc1
      val (g2, c2) = ZnStar.charToPrimitive gc2
    in
      ZnStar.modulus g1 = ZnStar.modulus g2 andalso
      ZnStar.conreyExp (g1, c1) = ZnStar.conreyExp (g2, c2)
    end

  fun invChar (g : ZnStar.group, chi : ZnStar.dchar) : ZnStar.group * ZnStar.dchar =
    (g, ZnStar.charConj (g, chi))

  fun allCharsMod (n : int) : (ZnStar.group * ZnStar.dchar) list =
    let
      val g = ZnStar.init (IntInf.fromInt n)
      val gs = ZnStar.gens g
      val cyc = AbelianGroup.cyc (ZnStar.abelianGroup g)
      fun enum ([], []) = [[]]
        | enum (ord :: ords, _ :: rest) =
            let
              val tails = enum (ords, rest)
              val kMax = IntInf.toInt ord
              fun addVal (k, acc) =
                if k >= kMax then acc
                else
                  let val kInf = IntInf.fromInt k
                  in addVal (k + 1, acc @ List.map (fn t => kInf :: t) tails) end
            in
              addVal (0, [])
            end
        | enum _ = [[]]
    in
      List.map (fn exps => (g, ZnStar.charFromVec (g, exps))) (enum (cyc, gs))
    end

  fun allPrimitiveChars (f : int) : (ZnStar.group * ZnStar.dchar) list =
    let
      val fInf = IntInf.fromInt f
      val allC = allCharsMod f
    in
      List.filter (fn (g, c) => ZnStar.charConductor (g, c) = fInf) allC
    end

  (* ---- Generalized Bernoulli numbers and Euler numbers ---- *)

  fun polyBernoulli (k : int, x : Rational.t) : Rational.t =
    let
      fun go (j, acc) =
        if j > k then acc
        else
          let
            val bin = Rational.fromIntInf (Comb.binomial (IntInf.fromInt k, j))
            val term = Rational.* (Rational.* (bin, Comb.bernFrac j), powRat (x, k - j))
          in
            go (j + 1, Rational.+ (acc, term))
          end
    in
      go (0, Rational.zero)
    end

  (* Generalized Bernoulli number B_{k, chi} in Q(chi) for primitive chi of conductor f *)
  fun genBernoulli (k : int, cf : char_field, g : ZnStar.group, chi : ZnStar.dchar) : RatPoly.t =
    let
      val f = IntInf.toInt (ZnStar.modulus g)
    in
      if f = 1 then RatPoly.const (Comb.bernFrac k)
      else
        let
          val fRat = Rational.fromInt f
          val fPow = powRat (fRat, k - 1)
          fun sumLoop (a, acc) =
            if a >= f then acc
            else
              let
                val cv = evalChiField (cf, g, chi, IntInf.fromInt a)
              in
                if RatPoly.isZero cv then sumLoop (a + 1, acc)
                else
                  let
                    val bk = polyBernoulli (k, Rational.make (IntInf.fromInt a, IntInf.fromInt f))
                    val term = RatPoly.scale (bk, cv)
                  in
                    sumLoop (a + 1, RatPoly.add (acc, term))
                  end
              end
          val s = sumLoop (1, RatPoly.zero)
        in
          RatPoly.scale (fPow, s)
        end
    end

  (* ---- Cusps, widths, regularity, cosets ---- *)

  fun numCusps (level : int) : int =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.numCusps", "level must be >= 1")
    else
      let
        val nInf = IntInf.fromInt level
        val divs = FactorInt.divisors nInf
        fun loop (i, acc) =
          if i >= Vector.length divs then acc
          else
            let
              val d = Vector.sub (divs, i)
              val g = FactorInt.gcd (d, IntInf.div (nInf, d))
            in
              loop (i + 1, IntInf.+ (acc, ArithFn.eulerPhi g))
            end
      in
        IntInf.toInt (loop (0, i0))
      end

  fun cusps (level : int) : Rational.t option list =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.cusps", "level must be >= 1")
    else
      let
        val nInf = IntInf.fromInt level
        val divs = FactorInt.divisors nInf
        fun liftCoprime (a : int, g : int, d : int) : int =
          let
            fun go cand =
              if gcdInt (cand, d) = 1 then cand
              else go (cand + g)
          in
            go a
          end
        fun forDiv (idx, acc) =
          if idx >= Vector.length divs then acc
          else
            let
              val d = IntInf.toInt (Vector.sub (divs, idx))
              val g = gcdInt (d, level div d)
            in
              if d = level then forDiv (idx + 1, NONE :: acc)
              else if d = 1 then forDiv (idx + 1, SOME Rational.zero :: acc)
              else
                let
                  fun forA (a, cur) =
                    if a > g then cur
                    else if gcdInt (a, g) = 1 then
                      let
                        val aLift = liftCoprime (a, g, d)
                        val r = Rational.make (IntInf.fromInt aLift, IntInf.fromInt d)
                      in
                        forA (a + 1, SOME r :: cur)
                      end
                    else forA (a + 1, cur)
                in
                  forDiv (idx + 1, forA (1, acc))
                end
            end
      in
        List.rev (forDiv (0, []))
      end

  fun cuspWidth (level : int, cusp : Rational.t option) : int =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.cuspWidth", "level must be >= 1")
    else
      case cusp of
        NONE => 1
      | SOME r =>
          let
            val nInf = IntInf.fromInt level
            val d = Rational.den r
            val d2 = IntInf.* (d, d)
          in
            IntInf.toInt (IntInf.div (nInf, FactorInt.gcd (d2, nInf)))
          end

  fun cuspIsRegular (p : params, cusp : Rational.t option) : bool =
    let
      val p' = normalizeParams ("ModForm.cuspIsRegular", p)
      val n = #level p'
      val w = #weight p'
      val (g, chi) = #nebentypus p'
      val f = IntInf.toInt (ZnStar.charConductor (g, chi))
      val dRaw = case cusp of NONE => n | SOME r => IntInf.toInt (Rational.den r)
      val d0 = gcdInt (dRaw, n)
      val nDivD = n div d0
      val lcmD = lcmInt (d0, nDivD)
      val regOdd = (lcmD mod f = 0)
    in
      if not regOdd then false
      else if isIntegralWeight w then true
      else if n mod 4 <> 0 then false
      else
        let
          val r2 = valuationInt (n, 2)
          val j2 = valuationInt (d0, 2)
        in
          if r2 = 2 then j2 <> 1
          else if r2 = 3 then j2 <> 1
          else true
        end
    end

  fun cosets (level : int) : Qfb.sl2 vector =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.cosets", "level must be >= 1")
    else
      let
        val nInf = IntInf.fromInt level
        val divs = FactorInt.divisors nInf
        fun liftMat (c : IntInf.int, d : IntInf.int) : Qfb.sl2 =
          let
            val {g, u, v} = FactorInt.gcdExt (d, c)
          in
            if g = i1 then
              (* u * d + v * c = 1 => a = u, b = -v => a*d - b*c = 1 *)
              {u00 = u, u01 = IntInf.~ v, u10 = c, u11 = d}
            else
              (* shift d by multiples of N/c until gcd(c, d') = 1 *)
              let
                val step = IntInf.div (nInf, c)
                fun findD cand =
                  let val {g = g', u = u', v = v'} = FactorInt.gcdExt (cand, c)
                  in
                    if g' = i1 then {u00 = u', u01 = IntInf.~ v', u10 = c, u11 = cand}
                    else findD (IntInf.+ (cand, step))
                  end
              in
                findD (IntInf.+ (d, step))
              end
          end
        fun collect (idx, acc) =
          if idx >= Vector.length divs then acc
          else
            let
              val c = Vector.sub (divs, idx)
              val nDivC = IntInf.div (nInf, c)
              val g0 = FactorInt.gcd (c, nDivC)
              fun loopD (d, cur) =
                if IntInf.>= (d, nDivC) then cur
                else if FactorInt.gcd (d, g0) = i1 then
                  let
                    val mat =
                      if c = i1 then {u00 = i0, u01 = IntInf.~ i1, u10 = i1, u11 = d}
                      else liftMat (c, d)
                  in
                    loopD (IntInf.+ (d, i1), mat :: cur)
                  end
                else loopD (IntInf.+ (d, i1), cur)
            in
              collect (idx + 1, loopD (i0, acc))
            end
      in
        Vector.fromList (List.rev (collect (0, [])))
      end

  fun toCoset (level : int, m : Qfb.sl2) : Qfb.sl2 * int =
    if level < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.toCoset", "level must be >= 1")
    else if IntInf.- (IntInf.* (#u00 m, #u11 m), IntInf.* (#u01 m, #u10 m)) <> i1 then
      MathError.raiseError (MathError.Domain, "ModForm.toCoset", "input matrix not in SL_2(Z)")
    else
      let
        val cs = cosets level
        val nInf = IntInf.fromInt level
        val mc = #u10 m
        val md = #u11 m
        fun find (i : int) : Qfb.sl2 * int =
          if i >= Vector.length cs then
            MathError.raiseError (MathError.Domain, "ModForm.toCoset", "input matrix not in SL_2(Z)")
          else
            let
              val r = Vector.sub (cs, i)
              val rc = #u10 r
              val rd = #u11 r
              (* m * r^(-1) has lower-left = mc * rd - md * rc *)
              val lowerLeft = IntInf.- (IntInf.* (mc, rd), IntInf.* (md, rc))
            in
              if IntInf.mod (lowerLeft, nInf) = i0 then
                let
                  (* r^(-1) = [[u11, -u01], [-u10, u00]] *)
                  val gamma : Qfb.sl2 = {
                    u00 = IntInf.- (IntInf.* (#u00 m, #u11 r), IntInf.* (#u01 m, #u10 r)),
                    u01 = IntInf.- (IntInf.* (#u01 m, #u00 r), IntInf.* (#u00 m, #u01 r)),
                    u10 = lowerLeft,
                    u11 = IntInf.- (IntInf.* (#u11 m, #u00 r), IntInf.* (#u10 m, #u01 r))
                  }
                in
                  (gamma, i)
                end
              else find (i + 1)
            end
      in
        find 0
      end

  (* ---- Closed-form dimensions for k >= 2, k = 1/2, and half-integral k >= 3/2 ---- *)

  fun muGamma0 (n : int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      fun step ((p, e), acc) =
        IntInf.* (acc, IntInf.* (IntInf.+ (p, i1), powInf (p, e - 1)))
    in
      List.foldl step i1 factors
    end

  fun lambdaP (p : IntInf.int, r : int, s : int) : IntInf.int =
    if 2 * s <= r + 1 then
      if r mod 2 = 0 then IntInf.* (IntInf.+ (p, i1), powInf (p, r div 2 - 1))
      else IntInf.* (i2, powInf (p, (r - 1) div 2))
    else
      IntInf.* (i2, powInf (p, r - s))

  fun lambdaCuspCount (n : int, f : int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      fun step ((p, r), acc) =
        let val s = valuationInt (f, IntInf.toInt p)
        in IntInf.* (acc, lambdaP (p, r, s)) end
    in
      List.foldl step i1 factors
    end

  fun zeta2Half (r2 : int, s2 : int) : IntInf.int =
    if r2 = 2 then i2
    else if r2 = 3 then i3
    else lambdaP (i2, r2, s2)

  fun zetaHalfCuspCount (n : int, f : int) : IntInf.int =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      fun step ((p, r), acc) =
        let val s = valuationInt (f, IntInf.toInt p)
        in
          if p = i2 then IntInf.* (acc, zeta2Half (r, s))
          else IntInf.* (acc, lambdaP (p, r, s))
        end
    in
      List.foldl step i1 factors
    end

  (* Nu_2(N, chi) for even integer k >= 2: sum_{x^2 + 1 = 0 mod N} chi(x) in Z *)
  fun nu2Chi (n : int, g : ZnStar.group, chi : ZnStar.dchar) : Rational.t =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      val nInf = IntInf.fromInt n
      (* Compute local sum modulo p^r as (mod 1) angle * 4 in Z/4Z, since x^2=-1 => chi(x)^4 = 1 *)
      fun localRoots (p : IntInf.int, r : int) : IntInf.int list =
        if p = i2 then
          if r = 1 then [i1] else []
        else if IntInf.mod (p, i4) = i3 then []
        else
          let
            val pr = powInf (p, r)
            (* Find x mod p with x^2 + 1 = 0 mod p, then Hensel lift *)
            val pInt = IntInf.toInt p
            fun findBase x =
              if x >= pInt then i0
              else
                let val xInf = IntInf.fromInt x
                in
                  if IntInf.mod (IntInf.+ (IntInf.* (xInf, xInf), i1), p) = i0 then xInf
                  else findBase (x + 1)
                end
            val x0 = findBase 1
            fun lift (cur, curMod, k) =
              if k >= r then cur
              else
                let
                  val nextMod = IntInf.* (curMod, p)
                  val fx = IntInf.+ (IntInf.* (cur, cur), i1)
                  val deriv = IntInf.* (i2, cur)
                  val invD = invMod (deriv, p)
                  val step = IntInf.mod (IntInf.* (IntInf.~ (IntInf.div (fx, curMod)), invD), p)
                  val nxt = IntInf.mod (IntInf.+ (cur, IntInf.* (curMod, step)), nextMod)
                in
                  lift (nxt, nextMod, k + 1)
                end
            val root = lift (x0, p, 1)
          in
            [root, IntInf.mod (IntInf.~ root, pr)]
          end
      (* Build global CRT roots? If many primes = 1 mod 4, product over primes in Z[i] *)
      (* In Z[i], (a + b i): chi_p(x) is 1, -1, i, or -i *)
      fun evalQuarter (z : IntInf.int, pr : IntInf.int) : int * int =
        let
          val y = crtPair (z, pr, i1, IntInf.div (nInf, pr))
          val r = ZnStar.charEvalRat (g, chi, y)
          val q4 = IntInf.toInt (Rational.num (Rational.* (r, Rational.fromInt 4))) mod 4
        in
          case q4 of
            0 => (1, 0)
          | 1 => (0, 1)
          | 2 => (~1, 0)
          | _ => (0, ~1)
        end
      fun mulZi ((a1, b1), (a2, b2)) = (a1 * a2 - b1 * b2, a1 * b2 + b1 * a2)
      fun addZi ((a1, b1), (a2, b2)) = (a1 + a2, b1 + b2)
      fun step ((p, r), acc) =
        let
          val pr = powInf (p, r)
          val rs = localRoots (p, r)
          val locSum = List.foldl (fn (z, s) => addZi (s, evalQuarter (z, pr))) (0, 0) rs
        in
          mulZi (acc, locSum)
        end
      val (re, _) = List.foldl step (1, 0) factors
    in
      Rational.fromInt re
    end

  (* Nu_3(N, chi) for integer k >= 2: sum_{x^2 + x + 1 = 0 mod N} chi(x) in Z *)
  fun nu3Chi (n : int, g : ZnStar.group, chi : ZnStar.dchar) : Rational.t =
    let
      val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
      val nInf = IntInf.fromInt n
      fun localRoots (p : IntInf.int, r : int) : IntInf.int list =
        if p = i3 then
          if r = 1 then [i1] else []
        else if IntInf.mod (p, i3) = i2 then []
        else
          let
            val pr = powInf (p, r)
            val pInt = IntInf.toInt p
            fun findBase x =
              if x >= pInt then i0
              else
                let val xInf = IntInf.fromInt x
                in
                  if IntInf.mod (IntInf.+ (IntInf.+ (IntInf.* (xInf, xInf), xInf), i1), p) = i0 then xInf
                  else findBase (x + 1)
                end
            val x0 = findBase 1
            fun lift (cur, curMod, k) =
              if k >= r then cur
              else
                let
                  val nextMod = IntInf.* (curMod, p)
                  val fx = IntInf.+ (IntInf.+ (IntInf.* (cur, cur), cur), i1)
                  val deriv = IntInf.+ (IntInf.* (i2, cur), i1)
                  val invD = invMod (deriv, p)
                  val step = IntInf.mod (IntInf.* (IntInf.~ (IntInf.div (fx, curMod)), invD), p)
                  val nxt = IntInf.mod (IntInf.+ (cur, IntInf.* (curMod, step)), nextMod)
                in
                  lift (nxt, nextMod, k + 1)
                end
            val r1 = lift (x0, p, 1)
            val r2 = IntInf.mod (IntInf.~ (IntInf.+ (r1, i1)), pr)
          in
            [r1, r2]
          end
      (* Exact arithmetic in Z[zeta_3]: a + b*w with w^2 + w + 1 = 0 *)
      fun evalThird (z : IntInf.int, pr : IntInf.int) : int * int =
        let
          val y = crtPair (z, pr, i1, IntInf.div (nInf, pr))
          val r = ZnStar.charEvalRat (g, chi, y)
          val q3 = IntInf.toInt (Rational.num (Rational.* (r, Rational.fromInt 3))) mod 3
        in
          case q3 of
            0 => (1, 0)
          | 1 => (0, 1)
          | _ => (~1, ~1)
        end
      fun mulZ3 ((a1, b1), (a2, b2)) = (a1 * a2 - b1 * b2, a1 * b2 + b1 * a2 - b1 * b2)
      fun addZ3 ((a1, b1), (a2, b2)) = (a1 + a2, b1 + b2)
      fun step ((p, r), acc) =
        let
          val pr = powInf (p, r)
          val rs = localRoots (p, r)
          val locSum = List.foldl (fn (z, s) => addZ3 (s, evalThird (z, pr))) (0, 0) rs
        in
          mulZ3 (acc, locSum)
        end
      val (re, _) = List.foldl step (1, 0) factors
    in
      Rational.fromInt re
    end

  fun dimIntegralGE2 (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar) : int * int =
    let
      val f = IntInf.toInt (ZnStar.charConductor (g, chi))
      val mu = Rational.fromIntInf (muGamma0 n)
      val lam = Rational.fromIntInf (lambdaCuspCount (n, f))
      val eps2 =
        if k mod 2 = 1 then Rational.zero
        else if (k div 2) mod 2 = 0 then Rational.make (i1, i4)
        else Rational.make (IntInf.~ i1, i4)
      val eps3 =
        case k mod 3 of
          0 => Rational.make (i1, i3)
        | 1 => Rational.zero
        | _ => Rational.make (IntInf.~ i1, i3)
      val n2 = if k mod 2 = 1 then Rational.zero else nu2Chi (n, g, chi)
      val n3 = nu3Chi (n, g, chi)
      val delta21 = if k = 2 andalso f = 1 then Rational.one else Rational.zero
      val dimS =
        Rational.+ (
          Rational.- (
            Rational.* (Rational.make (IntInf.fromInt (k - 1), i12), mu),
            Rational.* (Rational.make (i1, i2), lam)),
          Rational.+ (
            Rational.+ (Rational.* (eps2, n2), Rational.* (eps3, n3)),
            delta21))
      val dimE = Rational.- (lam, delta21)
    in
      (IntInf.toInt (Rational.num dimS), IntInf.toInt (Rational.num dimE))
    end

  (* Beta(n) = (mu * mu)(n): 1 at 1, -2 at p, 1 at p^2, 0 at p^e (e >= 3) *)
  fun betaMobius (n : int) : int =
    if n = 1 then 1
    else
      let
        val {factors, ...} = FactorInt.factorInt (IntInf.fromInt n)
        fun step ((_, e), acc) =
          if e = 1 then ~2 * acc
          else if e = 2 then acc
          else 0
      in
        List.foldl step 1 factors
      end

  fun dimHalf12 (n : int, g : ZnStar.group, chi : ZnStar.dchar) : int =
    if n mod 4 <> 0 orelse ZnStar.charIsOdd (g, chi) then 0
    else
      let
        val m = n div 4
        val divsM = FactorInt.divisors (IntInf.fromInt m)
        fun countForT (idx, acc) =
          if idx >= Vector.length divsM then acc
          else
            let
              val tInf = Vector.sub (divsM, idx)
              val t = IntInf.toInt tInf
              val rem = m div t
              val remDivs = FactorInt.divisors (IntInf.fromInt rem)
              fun checkR (j, cur) =
                if j >= Vector.length remDivs then cur
                else
                  let
                    val r = IntInf.toInt (Vector.sub (remDivs, j))
                  in
                    if rem mod (r * r) = 0 then
                      let
                        val prims = allPrimitiveChars r
                        val xt = kroneckerChar (tInf, n)
                        val cnt = List.length (List.filter (fn (gr, cr) =>
                          let
                            val indR = ZnStar.charInduce (gr, cr, IntInf.fromInt n)
                            val prodC = mulChars (n, indR, xt)
                          in
                            charsEqual (prodC, (g, chi))
                          end) prims)
                      in
                        checkR (j + 1, cur + cnt)
                      end
                    else checkR (j + 1, cur)
                  end
            in
              countForT (idx + 1, checkR (0, acc))
            end
      in
        countForT (0, 0)
      end

  fun dimHalfGE32 (n : int, kRat : Rational.t, g : ZnStar.group, chi : ZnStar.dchar) : int * int =
    let
      (* k = m + 1/2, m >= 1 *)
      val m = (twoWeight kRat - 1) div 2
      val f = IntInf.toInt (ZnStar.charConductor (g, chi))
      val mu = Rational.fromIntInf (muGamma0 n)
      val zeta = Rational.fromIntInf (zetaHalfCuspCount (n, f))
      val dimM12 = if m = 1 then Rational.fromInt (dimHalf12 (n, g, chi)) else Rational.zero
      val r2 = valuationInt (n, 2)
      val s2 = valuationInt (f, 2)
      val xi =
        if r2 <> 2 then Rational.zero
        else
          let
            val mOdd = n div 4
            val {factors, ...} = FactorInt.factorInt (IntInf.fromInt mOdd)
            fun alphaStep ((p, r), acc) =
              let
                val s = valuationInt (f, IntInf.toInt p)
                val pMod4 = IntInf.toInt (IntInf.mod (p, i4))
                val fac =
                  if pMod4 = 1 then lambdaP (p, r, s)
                  else if r mod 2 = 0 andalso 2 * s <= r then lambdaP (p, r, s)
                  else i0
              in
                IntInf.* (acc, fac)
              end
            val prodAlpha = List.foldl alphaStep i1 factors
            val sgnChi2 = if s2 = 0 then 1 else ~1
            val sgnM = if m mod 2 = 0 then 1 else ~1
            val sgn = sgnChi2 * sgnM
          in
            Rational.make (IntInf.* (IntInf.fromInt sgn, prodAlpha), i4)
          end
      val dimS =
        Rational.+ (
          Rational.- (
            Rational.* (Rational.make (IntInf.fromInt (2 * m - 1), i24), mu),
            Rational.* (Rational.make (i1, i2), zeta)),
          Rational.+ (xi, dimM12))
      val dimE = Rational.- (zeta, dimM12)
    in
      (IntInf.toInt (Rational.num dimS), IntInf.toInt (Rational.num dimE))
    end

  (* ---- Linear algebra helpers over K_chi and Q ---- *)

  fun matFromColPolys (cols : RatPoly.t vector list, rows : int) : RatPoly.t vector vector =
    let
      val nc = List.length cols
      val colVec = Vector.fromList cols
    in
      Vector.tabulate (rows, fn r =>
        Vector.tabulate (nc, fn c => Vector.sub (Vector.sub (colVec, c), r)))
    end

  fun ratMatFromColVecs (cols : Rational.t vector list, rows : int) : RatMat.t =
    let
      val nc = List.length cols
      val colVec = Vector.fromList cols
    in
      RatMat.fromRows (Vector.tabulate (rows, fn r =>
        Vector.tabulate (nc, fn c => Vector.sub (Vector.sub (colVec, c), r))))
    end

  (* Incremental row-echelon filter on candidate rows over K_chi *)
  fun incrementalPivotFilter (ctx : RatPoly.t RingCtx.field_ctx,
                              cands : ('a * RatPoly.t vector) list,
                              targetDim : int) : ('a * RatPoly.t vector) list =
    let
      val ring = #ring ctx
      val isZero = #isZero ring
      val subF = #sub ring
      val mulF = #mul ring
      val invF = #inv ctx
      fun reduceRow (pivots : (int * RatPoly.t vector) list, row : RatPoly.t vector)
            : (int * RatPoly.t vector) option =
        let
          val len = Vector.length row
          fun step ([], cur) =
                let
                  fun firstNz i =
                    if i >= len then NONE
                    else if not (isZero (Vector.sub (cur, i))) then SOME i
                    else firstNz (i + 1)
                in
                  case firstNz 0 of
                    NONE => NONE
                  | SOME pIdx =>
                      let
                        val invP = invF (Vector.sub (cur, pIdx))
                        val normRow = Vector.map (fn x => mulF (x, invP)) cur
                      in
                        SOME (pIdx, normRow)
                      end
                end
            | step ((pIdx, pivRow) :: rest, cur) =
                let val c = Vector.sub (cur, pIdx)
                in
                  if isZero c then step (rest, cur)
                  else
                    let
                      val cur' = Vector.tabulate (len, fn j =>
                        subF (Vector.sub (cur, j), mulF (c, Vector.sub (pivRow, j))))
                    in
                      step (rest, cur')
                    end
                end
        in
          step (pivots, row)
        end
      fun loop ([], _, chosen) = List.rev chosen
        | loop ((item, vec) :: rest, pivots, chosen) =
            if List.length chosen >= targetDim then List.rev chosen
            else
              case reduceRow (pivots, vec) of
                NONE => loop (rest, pivots, chosen)
              | SOME piv => loop (rest, pivots @ [piv], (item, vec) :: chosen)
    in
      loop (cands, [], [])
    end

  (* ---- Internal space and form representations ---- *)

  datatype form_rep = Form of {
    params : params,
    fieldPoly : IntPoly.t,
    desc : string,
    etaQuo : (int * int) list option,
    cache : RatPoly.t vector ref,
    genCoefs : int -> RatPoly.t vector
  }

  type form = form_rep

  fun params (Form f) : params * IntPoly.t = (#params f, #fieldPoly f)
  fun describe (Form f) : string = #desc f

  fun ensureCoefs (Form f, maxN : int) : RatPoly.t vector =
    let
      val cur = !(#cache f)
    in
      if maxN < 0 then Vector.fromList []
      else if Vector.length cur > maxN then cur
      else
        let val next = (#genCoefs f) maxN
        in
          #cache f := next;
          next
        end
    end

  fun coef (f : form, n : int) : RatPoly.t =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.coef", "index n must be >= 0")
    else
      let val v = ensureCoefs (f, n)
      in Vector.sub (v, n) end

  fun coefs (f : form, n : int, stepOpt : int option) : RatPoly.t vector =
    let
      val step = case stepOpt of NONE => 1 | SOME s => s
    in
      if n < 0 orelse step < 1 then
        MathError.raiseError (MathError.Domain, "ModForm.coefs", "require n >= 0 and step >= 1")
      else
        let
          val v = ensureCoefs (f, n)
          val len = n div step + 1
        in
          Vector.tabulate (len, fn i => Vector.sub (v, i * step))
        end
    end

  fun makeForm (p : params, fp : IntPoly.t, desc : string, eta : (int * int) list option,
                gen : int -> RatPoly.t vector) : form =
    Form {
      params = p,
      fieldPoly = fp,
      desc = desc,
      etaQuo = eta,
      cache = ref (Vector.fromList []),
      genCoefs = gen
    }

  (* ---- Built-in modular form constructors ---- *)

  fun delta () : form =
    let
      val p = {level = 1, weight = Rational.fromInt 12, nebentypus = trivialChar 1}
      fun gen (maxN : int) : RatPoly.t vector =
        if maxN < 1 then Vector.tabulate (maxN + 1, fn _ => RatPoly.zero)
        else
          let
            val deg = maxN - 1
            fun mulTrunc (a : IntInf.int vector, b : IntInf.int vector) : IntInf.int vector =
              let
                val la = Vector.length a
                val lb = Vector.length b
              in
                Vector.tabulate (deg + 1, fn i =>
                  let
                    val jMin = Int.max (0, i - lb + 1)
                    val jMax = Int.min (i, la - 1)
                    fun sumJ (j, acc) =
                      if j > jMax then acc
                      else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Vector.sub (a, j), Vector.sub (b, i - j))))
                  in
                    sumJ (jMin, i0)
                  end)
              end
            (* Euler pentagonal series prod (1 - q^n) *)
            val euler =
              let
                val arr = Array.array (deg + 1, i0)
                fun fill k =
                  let
                    val p1 = k * (3 * k - 1) div 2
                    val p2 = k * (3 * k + 1) div 2
                  in
                    if p1 > deg andalso p2 > deg then ()
                    else
                      let val sgn = if k mod 2 = 0 then i1 else IntInf.~ i1
                      in
                        if p1 <= deg then Array.update (arr, p1, sgn) else ();
                        if p2 <= deg then Array.update (arr, p2, sgn) else ();
                        fill (k + 1)
                      end
                  end
              in
                Array.update (arr, 0, i1);
                fill 1;
                Array.vector arr
              end
            val e2 = mulTrunc (euler, euler)
            val e4 = mulTrunc (e2, e2)
            val e8 = mulTrunc (e4, e4)
            val e16 = mulTrunc (e8, e8)
            val e24 = mulTrunc (e16, e8)
          in
            Vector.tabulate (maxN + 1, fn i =>
              if i = 0 then RatPoly.zero
              else RatPoly.const (Rational.fromIntInf (Vector.sub (e24, i - 1))))
          end
    in
      makeForm (p, IntPoly.x, "Delta", SOME [(1, 24)], gen)
    end

  fun ek (k : int) : form =
    if k < 2 orelse k mod 2 <> 0 then
      MathError.raiseError (MathError.Domain, "ModForm.ek", "weight k must be an even integer >= 2")
    else
      let
        val p = {level = 1, weight = Rational.fromInt k, nebentypus = trivialChar 1}
        val bk = Comb.bernFrac k
        val mult = Rational./ (Rational.fromInt (~2 * k), bk)
        fun gen (maxN : int) : RatPoly.t vector =
          Vector.tabulate (maxN + 1, fn n =>
            if n = 0 then RatPoly.one
            else
              let val sigVal = ArithFn.sigma (IntInf.fromInt n, k - 1)
              in RatPoly.const (Rational.* (mult, Rational.fromIntInf sigVal)) end)
      in
        makeForm (p, IntPoly.x, "E_" ^ Int.toString k, NONE, gen)
      end

  fun eh (kRat : Rational.t) : form =
    let
      val k2 = twoWeight kRat
    in
      if not (isHalfInt kRat) orelse isIntegralWeight kRat orelse k2 < 3 then
        MathError.raiseError (MathError.Domain, "ModForm.eh", "weight must be a half-integer >= 3/2")
      else
        let
          val r = (k2 - 1) div 2
          val p = {level = 4, weight = kRat, nebentypus = trivialChar 4}
          val a0 = Rational./ (Rational.~ (Comb.bernFrac (2 * r)), Rational.fromInt (2 * r))
          val sgn = if r mod 2 = 0 then i1 else IntInf.~ i1
          fun cohenH (n : int) : Rational.t =
            if n = 0 then a0
            else
              let
                val ns = IntInf.* (sgn, IntInf.fromInt n)
                val nsMod4 = IntInf.toInt (IntInf.mod (ns, i4))
              in
                if nsMod4 = 2 orelse nsMod4 = 3 then Rational.zero
                else
                  let
                    val (dFund, f) = ArithFn.coreDisc ns
                    val dAbs = IntInf.toInt (IntInf.abs dFund)
                    val gD = ZnStar.init (IntInf.fromInt dAbs)
                    val (gD', chiD) = kroneckerChar (dFund, dAbs)
                    val cfD = charFieldOf (gD', chiD)
                    val bRD = RatPoly.coeff (genBernoulli (r, cfD, gD', chiD), 0)
                    val lVal = Rational./ (Rational.~ bRD, Rational.fromInt r)
                    val _ = gD
                    val divsF = FactorInt.divisors f
                    fun sumD (idx, acc) =
                      if idx >= Vector.length divsF then acc
                      else
                        let
                          val d = Vector.sub (divsF, idx)
                          val muD = ArithFn.moebius d
                        in
                          if muD = 0 then sumD (idx + 1, acc)
                          else
                            let
                              val kron = ArithFn.kronecker (dFund, d)
                              val dPow = powInf (d, r - 1)
                              val sigV = ArithFn.sigma (IntInf.div (f, d), 2 * r - 1)
                              val term = IntInf.* (IntInf.fromInt (muD * kron), IntInf.* (dPow, sigV))
                            in
                              sumD (idx + 1, IntInf.+ (acc, term))
                            end
                        end
                    val s = sumD (0, i0)
                  in
                    Rational.* (lVal, Rational.fromIntInf s)
                  end
              end
          fun gen (maxN : int) : RatPoly.t vector =
            Vector.tabulate (maxN + 1, fn n => RatPoly.const (cohenH n))
        in
          makeForm (p, IntPoly.x, "H_(" ^ Int.toString k2 ^ "/2)", NONE, gen)
        end
    end

  fun theta (psiOpt : (ZnStar.group * ZnStar.dchar) option) : form =
    case psiOpt of
      NONE =>
        let
          val p = {level = 4, weight = Rational.make (i1, i2), nebentypus = trivialChar 4}
          fun gen (maxN : int) : RatPoly.t vector =
            let
              val arr = Array.array (maxN + 1, RatPoly.zero)
              fun fill m =
                let val sq = m * m
                in
                  if sq > maxN then ()
                  else
                    (Array.update (arr, sq,
                       if m = 0 then RatPoly.one else RatPoly.const (Rational.fromInt 2));
                     fill (m + 1))
                end
            in
              fill 0;
              Array.vector arr
            end
        in
          makeForm (p, IntPoly.x, "Theta", SOME [(1, ~2), (2, 5), (4, ~2)], gen)
        end
    | SOME (g, psi) =>
        let
          val f = ZnStar.charConductor (g, psi)
          val gMod = ZnStar.modulus g
        in
          if f <> gMod then
            MathError.raiseError (MathError.Domain, "ModForm.theta", "character psi must be primitive")
          else
            let
              val fInt = IntInf.toInt f
              val isOdd = ZnStar.charIsOdd (g, psi)
              val nu = if isOdd then 1 else 0
              val w = Rational.make (IntInf.fromInt (1 + 2 * nu), i2)
              val lvl = 4 * fInt * fInt
              val neb =
                if not isOdd then
                  ZnStar.charInduce (g, psi, IntInf.fromInt lvl)
                else
                  let
                    val psiInd = ZnStar.charInduce (g, psi, IntInf.fromInt lvl)
                    val m4 = kroneckerChar (IntInf.~ i4, lvl)
                  in
                    mulChars (lvl, psiInd, m4)
                  end
              val p = {level = lvl, weight = w, nebentypus = neb}
              val cf = charFieldOf neb
              val (gN, chiN) = neb
              val _ = (gN, chiN)
              fun gen (maxN : int) : RatPoly.t vector =
                let
                  val arr = Array.array (maxN + 1, RatPoly.zero)
                  fun fill m =
                    let val sq = m * m
                    in
                      if sq > maxN then ()
                      else if m = 0 then
                        (if fInt = 1 then Array.update (arr, 0, RatPoly.one) else ();
                         fill 1)
                      else
                        let
                          val pv = evalChiField (cf, g, psi, IntInf.fromInt m)
                          val sc = if nu = 1 then Rational.fromInt (2 * m) else Rational.fromInt 2
                        in
                          Array.update (arr, sq, RatPoly.scale (sc, pv));
                          fill (m + 1)
                        end
                    end
                in
                  fill 0;
                  Array.vector arr
                end
            in
              makeForm (p, #poly cf, "Theta(psi)", NONE, gen)
            end
        end

  fun eisenstein (k : int, gc1 : ZnStar.group * ZnStar.dchar, gc2 : ZnStar.group * ZnStar.dchar) : form =
    if k < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.eisenstein", "weight k must be >= 1")
    else
      let
        val (g1, c1) = gc1
        val (g2, c2) = gc2
        val m1 = IntInf.toInt (ZnStar.modulus g1)
        val m2 = IntInf.toInt (ZnStar.modulus g2)
        val lvl = m1 * m2
        val neb = mulChars (lvl, gc1, gc2)
        val p = {level = lvl, weight = Rational.fromInt k, nebentypus = neb}
        val cf = charFieldOf neb
        val ctx = cfFieldCtx cf
        val ring = #ring ctx
        val odd1 = ZnStar.charIsOdd (g1, c1)
        val odd2 = ZnStar.charIsOdd (g2, c2)
        val prodOdd = (odd1 <> odd2)
      in
        if prodOdd <> (k mod 2 = 1) then
          makeForm (p, #poly cf, "0", NONE, fn maxN => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero))
        else
          let
            val (gNeb, cNeb) = neb
            val _ = cNeb
            (* Evaluate c1, c2 in cf using primitive or direct? Since cond(c1)*cond(c2) | lvl,
               Wait: chi1(a) in Q(chi1), which may be larger than Q(chi1*chi2) in general;
               handle common case where Q(chi1) <= Q(neb), or compute compositum if needed.
               Actually for Q(chi1) and Q(chi2) cyclotomic, let M = lcm(ord1, ord2). *)
            val ord1 = IntInf.toInt (ZnStar.charOrder (g1, c1))
            val ord2 = IntInf.toInt (ZnStar.charOrder (g2, c2))
            val ordAll = lcmInt (ord1, ord2)
            val cfAll : char_field =
              if ordAll <= 2 then {order = ordAll, poly = IntPoly.x, rpoly = RatPoly.x, isRat = true}
              else
                let val cp = cycloPoly ordAll
                in {order = ordAll, poly = cp, rpoly = RatPoly.fromIntPoly cp, isRat = false} end
            val ctxAll = cfFieldCtx cfAll
            val mulAll = #mul (#ring ctxAll)
            val addAll = #add (#ring ctxAll)
            fun evalC (g, c, x) = evalChiField (cfAll, g, c, x)
            val _ = (ctx, ring, gNeb)
            val a0 =
              if k = 1 then
                if m1 = 1 andalso m2 > 1 then
                  let
                    val b1 = genBernoulli (1, cfAll, g2, c2)
                  in
                    RatPoly.scale (Rational.make (IntInf.~ i1, i2), b1)
                  end
                else if m2 = 1 andalso m1 >= 1 then
                  let
                    val b1 = genBernoulli (1, cfAll, g1, c1)
                  in
                    RatPoly.scale (Rational.make (IntInf.~ i1, i2), b1)
                  end
                else RatPoly.zero
              else if m2 = 1 then
                let
                  val bk = genBernoulli (k, cfAll, g1, c1)
                in
                  RatPoly.scale (Rational.make (IntInf.~ i1, IntInf.fromInt (2 * k)), bk)
                end
              else RatPoly.zero
            fun gen (maxN : int) : RatPoly.t vector =
              Vector.tabulate (maxN + 1, fn n =>
                if n = 0 then a0
                else
                  let
                    val nInf = IntInf.fromInt n
                    val divs = FactorInt.divisors nInf
                    fun sumD (i, acc) =
                      if i >= Vector.length divs then acc
                      else
                        let
                          val d = Vector.sub (divs, i)
                          val v1 = evalC (g1, c1, d)
                          val v2 = evalC (g2, c2, IntInf.div (nInf, d))
                        in
                          if RatPoly.isZero v1 orelse RatPoly.isZero v2 then sumD (i + 1, acc)
                          else
                            let
                              val dp = powInf (d, k - 1)
                              val term = RatPoly.scale (Rational.fromIntInf dp, mulAll (v1, v2))
                            in
                              sumD (i + 1, addAll (acc, term))
                            end
                        end
                  in
                    sumD (0, RatPoly.zero)
                  end)
          in
            makeForm (p, #poly cfAll, "E_" ^ Int.toString k ^ "(chi1, chi2)", NONE, gen)
          end
      end

  fun fromEll (e : Ell.curve_q) : form =
    let
      val gr = Ell.globalRed e
      val cond = IntInf.toInt (#conductor gr)
      val p = {level = cond, weight = Rational.fromInt 2, nebentypus = trivialChar cond}
      fun gen (maxN : int) : RatPoly.t vector =
        if maxN <= 0 then Vector.fromList [RatPoly.zero]
        else
          let val anVec = Ell.an (e, maxN)
          in
            Vector.tabulate (maxN + 1, fn n =>
              if n = 0 then RatPoly.zero
              else RatPoly.const (Rational.fromIntInf (Vector.sub (anVec, n - 1))))
          end
    in
      makeForm (p, IntPoly.x, "Ell(" ^ Int.toString cond ^ ")", NONE, gen)
    end

  fun fromEtaQuo (pairs : (int * int) list) : form =
    if List.null pairs then
      MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo", "empty eta-quotient list")
    else
      let
        (* Merge duplicate d_i *)
        fun insertPair ((d, r), acc) =
          if d < 1 then
            MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo", "eta argument d must be >= 1")
          else
            case acc of
              [] => if r = 0 then [] else [(d, r)]
            | (d', r') :: rest =>
                if d = d' then
                  let val s = r + r'
                  in if s = 0 then rest else (d, s) :: rest end
                else if d < d' then (d, r) :: acc
                else (d', r') :: insertPair ((d, r), rest)
        val merged = List.foldl insertPair [] pairs
        val sumR = List.foldl (fn ((_, r), s) => s + r) 0 merged
        val sumDR = List.foldl (fn ((d, r), s) => s + d * r) 0 merged
      in
        if sumDR mod 24 <> 0 orelse sumDR < 0 then
          MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo",
            "sum(d_i * r_i) must be a non-negative multiple of 24")
        else if sumR < 0 then
          MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo", "weight must be >= 0")
        else
          let
            val valN = sumDR div 24
            val w = Rational.make (IntInf.fromInt sumR, i2)
            val l0 = List.foldl (fn ((d, _), acc) => lcmInt (acc, d)) 1 merged
            fun prodD ([], acc) = acc
              | prodD ((d, r) :: rest, acc) =
                  if r mod 2 = 0 then prodD (rest, acc)
                  else prodD (rest, IntInf.* (acc, IntInf.fromInt d))
            val dOdd = prodD (merged, i1)
            val nebDisc =
              if sumR mod 2 = 0 then
                let
                  val k = sumR div 2
                  val sgn = if k mod 2 = 0 then i1 else IntInf.~ i1
                in
                  IntInf.* (sgn, dOdd)
                end
              else IntInf.* (i2, dOdd)
            val nebCond = IntInf.abs (kroneckerFundDisc nebDisc)
            fun findLevel m =
              let
                val cand = m * l0
                val okSum = List.foldl (fn ((d, r), s) => s + (cand div d) * r) 0 merged
              in
                if okSum mod 24 = 0 andalso (sumR mod 2 = 0 orelse cand mod 4 = 0) andalso
                   IntInf.mod (IntInf.fromInt cand, nebCond) = i0 then cand
                else findLevel (m + 1)
              end
            val lvl = findLevel 1
            (* Ligozat cusp holomorphicity check *)
            val lvlDivs = FactorInt.divisors (IntInf.fromInt lvl)
            fun checkCusp idx =
              if idx >= Vector.length lvlDivs then true
              else
                let
                  val c = IntInf.toInt (Vector.sub (lvlDivs, idx))
                  val s = List.foldl (fn ((d, r), acc) =>
                    let val g = gcdInt (c, d)
                    in Rational.+ (acc, Rational.make (IntInf.fromInt (g * g * r), IntInf.fromInt d)) end)
                    Rational.zero merged
                in
                  Rational.sign s >= 0 andalso checkCusp (idx + 1)
                end
            val _ =
              if checkCusp 0 then ()
              else MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo",
                     "eta quotient is not holomorphic at all cusps")
            val neb = kroneckerChar (nebDisc, lvl)
            val p = {level = lvl, weight = w, nebentypus = neb}
            fun gen (maxN : int) : RatPoly.t vector =
              if maxN < valN then Vector.tabulate (maxN + 1, fn _ => RatPoly.zero)
              else
                let
                  val deg = maxN - valN
                  val arr = Array.array (deg + 1, i0)
                  val () = Array.update (arr, 0, i1)
                  (* Multiply by (1 - q^{d*m})^r = exp(-r * ...) or direct sparse step *)
                  fun mulByTerm (step : int, mult : int) =
                    if mult > 0 then
                      let
                        fun rep 0 = ()
                          | rep k =
                              let
                                fun down i =
                                  if i < step then ()
                                  else (Array.update (arr, i, IntInf.- (Array.sub (arr, i), Array.sub (arr, i - step)));
                                        down (i - 1))
                              in
                                down deg;
                                rep (k - 1)
                              end
                      in
                        rep mult
                      end
                    else
                      let
                        fun rep 0 = ()
                          | rep k =
                              let
                                fun up i =
                                  if i > deg then ()
                                  else (Array.update (arr, i, IntInf.+ (Array.sub (arr, i), Array.sub (arr, i - step)));
                                        up (i + 1))
                              in
                                up step;
                                rep (k - 1)
                              end
                      in
                        rep (~mult)
                      end
                  fun applyPair (d, r) =
                    let
                      fun loopM m =
                        if d * m > deg then ()
                        else (mulByTerm (d * m, r); loopM (m + 1))
                    in
                      loopM 1
                    end
                  val () = List.app applyPair merged
                in
                  Vector.tabulate (maxN + 1, fn i =>
                    if i < valN then RatPoly.zero
                    else RatPoly.const (Rational.fromIntInf (Array.sub (arr, i - valN))))
                end
          in
            makeForm (p, IntPoly.x, "EtaQuo", SOME merged, gen)
          end
      end

  fun fromQf (gram : IntMat.t, harmPolyOpt : IntPoly.t option) : form =
    let
      val n = IntMat.rows gram
      val cols = IntMat.cols gram
    in
      if n < 1 orelse n <> cols then
        MathError.raiseError (MathError.Domain, "ModForm.fromQf", "gram matrix must be non-empty square")
      else
        let
          fun isEvenSym () =
            let
              fun chk (i, j) =
                if i >= n then true
                else if j >= n then chk (i + 1, 0)
                else
                  let val v = IntMat.sub (gram, i, j)
                  in
                    v = IntMat.sub (gram, j, i) andalso
                    (i <> j orelse IntInf.mod (v, i2) = i0) andalso
                    chk (i, j + 1)
                  end
            in
              chk (0, 0)
            end
          val () =
            if isEvenSym () then ()
            else MathError.raiseError (MathError.Domain, "ModForm.fromQf", "gram matrix must be symmetric and even")
          val rm = RatMat.fromIntMat gram
          val (pos, neg) = QuadForm.sign rm
          val () =
            if pos = n andalso neg = 0 then ()
            else MathError.raiseError (MathError.Domain, "ModForm.fromQf", "gram matrix must be positive definite")
          val d = IntMat.det gram
          val adj = IntMat.adjoint gram
          (* Level N: smallest N > 0 such that N * adj / d is an even integer matrix *)
          val divs = FactorInt.divisors (IntInf.* (i2, d))
          fun isEvenMul (cand : IntInf.int) : bool =
            let
              fun chk (i, j) =
                if i >= n then true
                else if j >= n then chk (i + 1, 0)
                else
                  let val entry = IntInf.* (cand, IntMat.sub (adj, i, j))
                  in
                    if IntInf.mod (entry, d) <> i0 then false
                    else if i = j andalso IntInf.mod (IntInf.div (entry, d), i2) <> i0 then false
                    else chk (i, j + 1)
                  end
            in
              chk (0, 0)
            end
          fun findLvl idx =
            if idx >= Vector.length divs then IntInf.toInt (IntInf.* (i2, d))
            else
              let val c = Vector.sub (divs, idx)
              in if isEvenMul c then IntInf.toInt c else findLvl (idx + 1) end
          val lvl0 = findLvl 0
          val lvl = if n mod 2 = 1 andalso lvl0 mod 4 <> 0 then lcmInt (lvl0, 4) else lvl0
          val degP = case harmPolyOpt of NONE => 0 | SOME hp => Int.max (0, IntPoly.degree hp)
          val w = Rational.make (IntInf.fromInt (n + 2 * degP), i2)
          val discSgn =
            if n mod 2 = 0 then
              if (n div 2) mod 2 = 0 then d else IntInf.~ d
            else IntInf.* (i2, d)
          val neb = kroneckerChar (discSgn, lvl)
          val p = {level = lvl, weight = w, nebentypus = neb}
          fun gen (maxN : int) : RatPoly.t vector =
            case harmPolyOpt of
              NONE =>
                if maxN = 0 then Vector.fromList [RatPoly.one]
                else
                  let val reps = Lattice.qfRep {gram = gram, bound = maxN, oddOnly = false}
                  in
                    Vector.tabulate (maxN + 1, fn i =>
                      if i = 0 then RatPoly.one
                      else RatPoly.const (Rational.fromIntInf (IntInf.* (i2, Vector.sub (reps, i - 1)))))
                  end
            | SOME hp =>
                let
                  val arr = Array.array (maxN + 1, i0)
                  val st = Lattice.forQfVec (gram, IntInf.fromInt (2 * maxN))
                  val hp0 = IntPoly.eval (hp, i0)
                  val () = Array.update (arr, 0, hp0)
                  fun evalVec (v : IntInf.int vector) : IntInf.int =
                    let
                      val x0 = Vector.sub (v, 0)
                    in
                      IntInf.+ (IntPoly.eval (hp, x0), IntPoly.eval (hp, IntInf.~ x0))
                    end
                  fun qNorm (v : IntInf.int vector) : int =
                    let
                      fun sumI (i, acc) =
                        if i >= n then acc
                        else
                          let
                            val vi = Vector.sub (v, i)
                            fun sumJ (j, accJ) =
                              if j >= n then accJ
                              else sumJ (j + 1, IntInf.+ (accJ, IntInf.* (IntMat.sub (gram, i, j), IntInf.* (vi, Vector.sub (v, j)))))
                          in
                            sumI (i + 1, sumJ (0, acc))
                          end
                    in
                      IntInf.toInt (IntInf.div (sumI (0, i0), i2))
                    end
                  val () = MathIter.app (fn v =>
                    let val qv = qNorm v
                    in
                      if qv <= maxN then
                        Array.update (arr, qv, IntInf.+ (Array.sub (arr, qv), evalVec v))
                      else ()
                    end) st
                in
                  Vector.tabulate (maxN + 1, fn i => RatPoly.const (Rational.fromIntInf (Array.sub (arr, i))))
                end
        in
          makeForm (p, IntPoly.x, "ThetaQf", NONE, gen)
        end
    end

  (* ---- Trace formula (Hijikata + new-trace subtraction) ---- *)

  fun hijikataTraceVec (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                        cf : char_field, maxM : int) : RatPoly.t vector =
    let
      val ctx = cfFieldCtx cf
      val ring = #ring ctx
      val addF = #add ring
      val subF = #sub ring
      val mulF = #mul ring
      val nInf = IntInf.fromInt n
      val cond = ZnStar.charConductor (g, chi)
      val {factors = faN, ...} = FactorInt.factorInt nInf
      val muN = muGamma0 n
      val oddChi = ZnStar.charIsOdd (g, chi)
    in
      if k < 2 orelse oddChi <> (k mod 2 = 1) orelse maxM < 1 then
        Vector.tabulate (Int.max (1, maxM + 1), fn _ => RatPoly.zero)
      else
        let
          (* Precompute local modular roots for p^r || N: fast table *)
          fun evalLocalP (z : IntInf.int, pr : IntInf.int) : RatPoly.t =
            if FactorInt.gcd (z, pr) <> i1 then RatPoly.zero
            else
              let val y = crtPair (z, pr, i1, IntInf.div (nInf, pr))
              in evalChiField (cf, g, chi, y) end
          fun chebP (t : IntInf.int, mInf : IntInf.int) : IntInf.int =
            let
              fun loop (j, p0, p1) =
                if j > k then p0
                else loop (j + 1, p1, IntInf.- (IntInf.* (t, p1), IntInf.* (mInf, p0)))
            in
              loop (2, i0, i1)
            end
          val divsN = FactorInt.divisors nInf
          fun isqrtFloor (x : IntInf.int) : IntInf.int =
            let
              fun search (lo, hi) =
                if IntInf.> (lo, hi) then hi
                else
                  let
                    val mid = IntInf.div (IntInf.+ (lo, hi), i2)
                    val sq = IntInf.* (mid, mid)
                  in
                    if sq = x then mid
                    else if IntInf.< (sq, x) then search (IntInf.+ (mid, i1), hi)
                    else search (lo, IntInf.- (mid, i1))
                  end
            in
              if IntInf.<= (x, i0) then i0 else search (i1, x)
            end
          val faNPre = List.map (fn (p, r) =>
            let
              val pr = powInf (p, r)
              val prInt = IntInf.toInt pr
              val tab = Vector.tabulate (prInt, fn z => evalLocalP (IntInf.fromInt z, pr))
            in
              (p, r, pr, prInt, tab)
            end) faN
          val maxD = 4 * maxM
          val maxSq = Array.array (maxD + 1, 1)
          val () =
            let
              fun outer kSq =
                let val step = kSq * kSq
                in
                  if step > maxD then ()
                  else
                    let
                      fun inner j =
                        if j > maxD then ()
                        else (Array.update (maxSq, j, kSq); inner (j + step))
                    in
                      inner step;
                      outer (kSq + 1)
                    end
                end
            in
              outer 2
            end
          val classArr : IntInf.int option array = Array.array (maxD + 1, NONE)
          fun getClassNo (d : IntInf.int) : IntInf.int =
            let val idx = IntInf.toInt (IntInf.~ d)
            in
              case Array.sub (classArr, idx) of
                SOME v => v
              | NONE =>
                  let val v = Qfb.classNo d
                  in Array.update (classArr, idx, SOME v); v end
            end
          val maxF0 = IntInf.toInt (isqrtFloor (IntInf.fromInt maxD)) + 2
          val divsFCache : IntInf.int vector option array = Array.array (maxF0, NONE)
          fun getDivsF (f0 : int) : IntInf.int vector =
            case Array.sub (divsFCache, f0) of
              SOME v => v
            | NONE =>
                let val v = FactorInt.divisors (IntInf.fromInt f0)
                in Array.update (divsFCache, f0, SOME v); v end
          fun computeOne (m : int) : RatPoly.t =
            let
              val mInf = IntInf.fromInt m
              (* A1 *)
              val a1 =
                let val s = isqrtFloor mInf
                in
                  if IntInf.* (s, s) = mInf andalso FactorInt.gcd (s, nInf) = i1 then
                    let
                      val c0 = Rational.* (Rational.make (IntInf.fromInt (k - 1), i12),
                                           Rational.fromIntInf (IntInf.* (muN, powInf (s, k - 2))))
                    in
                      RatPoly.scale (c0, evalChiField (cf, g, chi, s))
                    end
                  else RatPoly.zero
                end
              (* A2 *)
              val tBound = IntInf.toInt (isqrtFloor (IntInf.- (IntInf.* (i4, mInf), i1)))
              fun sumT (tInt : int, accT : RatPoly.t) : RatPoly.t =
                if tInt > tBound then accT
                else
                  let
                    val tInf = IntInf.fromInt tInt
                    val dPos = 4 * m - tInt * tInt
                  in
                    if dPos <= 0 then sumT (tInt + 1, accT)
                    else
                      let
                        val pk = chebP (tInf, mInf)
                        val kSq = Array.sub (maxSq, dPos)
                        val coreNeg = ~(dPos div (kSq * kSq))
                        val coreMod4 = ((coreNeg mod 4) + 4) mod 4
                        val (d0, f0Int) =
                          if coreMod4 = 0 orelse coreMod4 = 1 then (IntInf.fromInt coreNeg, kSq)
                          else (IntInf.fromInt (4 * coreNeg), kSq div 2)
                        val divsF = getDivsF f0Int
                        fun sumF (fIdx, accF) =
                          if fIdx >= Vector.length divsF then accF
                          else
                            let
                              val fInf = Vector.sub (divsF, fIdx)
                              val fInt = IntInf.toInt fInf
                              val multF = f0Int div fInt
                              val d = IntInf.* (d0, IntInf.fromInt (multF * multF))
                              val dMod4 = IntInf.mod (d, i4)
                            in
                              if dMod4 <> i0 andalso dMod4 <> i1 then sumF (fIdx + 1, accF)
                              else
                                let
                                  val w = if d = IntInf.fromInt ~3 then i3
                                          else if d = IntInf.fromInt ~4 then i2
                                          else i1
                                  val hw = Rational.make (getClassNo d, w)
                                  val sd = if IntInf.mod (d, i2) = i0 then i0 else i1
                                  val md = IntInf.div (IntInf.- (IntInf.* (sd, sd), d), i4)
                                  val ud = IntInf.div (IntInf.- (tInf, IntInf.* (fInf, sd)), i2)
                                  fun prodFactors ([], accP) = accP
                                    | prodFactors ((p, r, pr, prInt, tab) :: rest, accP) =
                                        let
                                          val pInt = IntInf.toInt p
                                          val b = valuationInt (fInt, pInt)
                                          val mr = if r > b then powInf (p, r - b) else i1
                                          val mrInt = IntInf.toInt mr
                                          val sP0 =
                                            if prInt <= 4000 andalso fInt <= 4000 andalso mrInt <= 4000 then
                                              let
                                                val sdInt = IntInf.toInt sd
                                                val mdInt = IntInf.toInt (IntInf.mod (md, mr))
                                                val udInt = IntInf.toInt (IntInf.mod (ud, pr))
                                                fun sumXFast (xInt, accX) =
                                                  if xInt >= prInt then accX
                                                  else
                                                    let
                                                      val pv = (xInt * xInt - sdInt * xInt + mdInt) mod mrInt
                                                    in
                                                      if pv = 0 then
                                                        let val zInt = (udInt + fInt * (sdInt - xInt)) mod prInt
                                                        in sumXFast (xInt + 1, addF (accX, Vector.sub (tab, zInt))) end
                                                      else sumXFast (xInt + 1, accX)
                                                    end
                                              in
                                                sumXFast (0, RatPoly.zero)
                                              end
                                            else
                                              let
                                                fun sumX (xInt, accX) =
                                                  if xInt >= prInt then accX
                                                  else
                                                    let
                                                      val xInf = IntInf.fromInt xInt
                                                      val polyVal = IntInf.+ (IntInf.- (IntInf.* (xInf, xInf),
                                                                                        IntInf.* (sd, xInf)), md)
                                                    in
                                                      if IntInf.mod (polyVal, mr) = i0 then
                                                        let
                                                          val z = IntInf.mod (IntInf.+ (ud, IntInf.* (fInf, IntInf.- (sd, xInf))), pr)
                                                        in
                                                          sumX (xInt + 1, addF (accX, Vector.sub (tab, IntInf.toInt z)))
                                                        end
                                                      else sumX (xInt + 1, accX)
                                                    end
                                              in
                                                sumX (0, RatPoly.zero)
                                              end
                                          val sP =
                                            if b >= r then
                                              let
                                                val multP = Rational.fromIntInf (powInf (p, r - 1))
                                                val ev = Vector.sub (tab, IntInf.toInt (IntInf.mod (ud, pr)))
                                              in
                                                addF (sP0, RatPoly.scale (multP, ev))
                                              end
                                            else sP0
                                        in
                                          if RatPoly.isZero sP then RatPoly.zero
                                          else prodFactors (rest, mulF (accP, sP))
                                        end
                                  val pc = prodFactors (faNPre, RatPoly.one)
                                  val term = RatPoly.scale (Rational.* (hw, Rational.fromIntInf pk), pc)
                                in
                                  sumF (fIdx + 1, addF (accF, term))
                                end
                            end
                      in
                        sumT (tInt + 1, sumF (0, accT))
                      end
                  end
              val a2 = RatPoly.scale (Rational.make (i1, i2), sumT (~tBound, RatPoly.zero))
              (* A3 *)
              val divsM = FactorInt.divisors mInf
              fun sumD1 (i, accD) =
                if i >= Vector.length divsM then accD
                else
                  let
                    val d1 = Vector.sub (divsM, i)
                    val d2 = IntInf.div (mInf, d1)
                    val mn = powInf (IntInf.min (d1, d2), k - 1)
                    fun sumC (j, accC) =
                      if j >= Vector.length divsN then accC
                      else
                        let
                          val c = Vector.sub (divsN, j)
                          val nDivC = IntInf.div (nInf, c)
                          val gC = FactorInt.gcd (c, nDivC)
                          val lC = IntInf.div (nInf, gC)
                        in
                          if IntInf.mod (IntInf.- (d2, d1), gC) = i0 andalso
                             IntInf.mod (lC, cond) = i0 then
                            let
                              val y = crtPair (d1, c, d2, nDivC)
                              val phiG = ArithFn.eulerPhi gC
                              val ev = evalChiField (cf, g, chi, y)
                              val term = RatPoly.scale (Rational.fromIntInf phiG, ev)
                            in
                              sumC (j + 1, addF (accC, term))
                            end
                          else sumC (j + 1, accC)
                        end
                    val s3 = sumC (0, RatPoly.zero)
                  in
                    sumD1 (i + 1, addF (accD, RatPoly.scale (Rational.fromIntInf mn, s3)))
                  end
              val a3 = RatPoly.scale (Rational.make (i1, i2), sumD1 (0, RatPoly.zero))
              (* A4 *)
              val a4 =
                if k = 2 andalso cond = i1 then
                  let
                    fun sumD (i, acc) =
                      if i >= Vector.length divsM then acc
                      else
                        let val d1 = Vector.sub (divsM, i)
                        in
                          if FactorInt.gcd (nInf, d1) = i1 then
                            sumD (i + 1, IntInf.+ (acc, IntInf.div (mInf, d1)))
                          else sumD (i + 1, acc)
                        end
                  in
                    RatPoly.const (Rational.fromIntInf (sumD (0, i0)))
                  end
                else RatPoly.zero
            in
              addF (subF (subF (a1, a2), a3), a4)
            end
        in
          Vector.tabulate (maxM + 1, fn m =>
            if m = 0 then RatPoly.zero else computeOne m)
        end
    end

  fun newTracesVec (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                    cf : char_field, maxM : int) : RatPoly.t vector =
    let
      val ctx = cfFieldCtx cf
      val subF = #sub (#ring ctx)
      val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      val divs = Vector.fromList (List.filter (fn d =>
        IntInf.toInt d mod cond = 0) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i))))
      val numDivs = Vector.length divs
      val tracesArr = Array.array (numDivs, Vector.fromList [])
      fun processIdx idx =
        if idx >= numDivs then ()
        else
          let
            val m = IntInf.toInt (Vector.sub (divs, idx))
            val (gM, cM) = restrictChar (g, chi, m)
            val trM = hijikataTraceVec (m, k, gM, cM, cf, maxM)
            val arr = Array.tabulate (maxM + 1, fn r => Vector.sub (trM, r))
            fun subOld j =
              if j >= idx then ()
              else
                let
                  val mp = IntInf.toInt (Vector.sub (divs, j))
                in
                  if m mod mp <> 0 then subOld (j + 1)
                  else
                    let
                      val l = m div mp
                      val (gMp, cMp) = restrictChar (g, chi, mp)
                      val {factors = faL, ...} = FactorInt.factorInt (IntInf.fromInt l)
                      val divsL = FactorInt.divisors (IntInf.fromInt l)
                      val oldVec = Array.sub (tracesArr, j)
                      fun forN nIdx =
                        if nIdx > maxM then ()
                        else
                          let
                            val sig0 = List.foldl (fn ((p, e), acc) =>
                              if nIdx mod IntInf.toInt p <> 0 then acc * (e + 1) else acc) 1 faL
                            fun forU uIdx =
                              if uIdx >= Vector.length divsL then ()
                              else
                                let
                                  val uInf = Vector.sub (divsL, uIdx)
                                  val u = IntInf.toInt uInf
                                  val u2 = u * u
                                in
                                  if nIdx mod u2 = 0 andalso ArithFn.isSquareFree uInf then
                                    let
                                      val muU = ArithFn.moebius uInf
                                      val chiU = evalChiField (cf, gMp, cMp, uInf)
                                      val uPow = powInf (uInf, k - 1)
                                      val coeff = RatPoly.scale (Rational.fromIntInf (IntInf.* (IntInf.fromInt (sig0 * muU), uPow)), chiU)
                                      val prev = Vector.sub (oldVec, nIdx div u2)
                                      val prodT = #mul (#ring ctx) (coeff, prev)
                                    in
                                      Array.update (arr, nIdx, subF (Array.sub (arr, nIdx), prodT));
                                      forU (uIdx + 1)
                                    end
                                  else forU (uIdx + 1)
                                end
                          in
                            forU 0;
                            forN (nIdx + 1)
                          end
                    in
                      forN 1;
                      subOld (j + 1)
                    end
                end
          in
            subOld 0;
            Array.update (tracesArr, idx, Array.vector arr);
            processIdx (idx + 1)
          end
    in
      if numDivs = 0 orelse maxM < 1 then Vector.tabulate (Int.max (1, maxM + 1), fn _ => RatPoly.zero)
      else (processIdx 0; Array.sub (tracesArr, numDivs - 1))
    end

  fun traceForm (p0 : params) : form =
    let
      val p = normalizeParams ("ModForm.traceForm", p0)
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val cf = charFieldOf (g, chi)
    in
      if not (isIntegralWeight w) orelse not (checkParity p) then
        makeForm (p, #poly cf, "0", NONE, fn maxN => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero))
      else
        let
          val k = IntInf.toInt (Rational.num w)
        in
          if k < 2 then
            makeForm (p, #poly cf, "TraceForm(" ^ Int.toString n ^ ", " ^ Int.toString k ^ ")", NONE,
              fn maxN => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero))
          else
            makeForm (p, #poly cf, "TraceForm(" ^ Int.toString n ^ ", " ^ Int.toString k ^ ")", NONE,
              fn maxN => newTracesVec (n, k, g, chi, cf, maxN))
        end
    end

  (* ---- Forward declarations / mutual space & dimension engine ---- *)

  fun sturmBoundRaw (n : int, w : Rational.t) : int =
    if Rational.sign w < 0 then 0
    else
      let
        val mu = muGamma0 n
        val kCeil = IntInf.fromInt (ceilWeight w)
      in
        IntInf.toInt (IntInf.div (IntInf.* (mu, kCeil), i12))
      end

  (* Apply T_m to a q-series vector [a_0, ..., a_{m*maxN}] producing [b_0, ..., b_maxN] *)
  fun applyHeckeIntegralToVec (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                               cf : char_field, aVec : RatPoly.t vector, m : int, maxOut : int)
        : RatPoly.t vector =
    let
      val ctx = cfFieldCtx cf
      val addF = #add (#ring ctx)
      val mulF = #mul (#ring ctx)
      val nInf = IntInf.fromInt n
      val mInf = IntInf.fromInt m
      val divsM = FactorInt.divisors mInf
      val b0 =
        let
          fun sumD (i, acc) =
            if i >= Vector.length divsM then acc
            else
              let val d = Vector.sub (divsM, i)
              in
                if FactorInt.gcd (d, nInf) = i1 then
                  let
                    val term = RatPoly.scale (Rational.fromIntInf (powInf (d, k - 1)),
                                              evalChiField (cf, g, chi, d))
                  in
                    sumD (i + 1, addF (acc, term))
                  end
                else sumD (i + 1, acc)
              end
        in
          mulF (sumD (0, RatPoly.zero), Vector.sub (aVec, 0))
        end
    in
      Vector.tabulate (maxOut + 1, fn r =>
        if r = 0 then b0
        else
          let
            val gMR = FactorInt.gcd (mInf, IntInf.fromInt r)
            val divs = FactorInt.divisors gMR
            fun sumD (i, acc) =
              if i >= Vector.length divs then acc
              else
                let val d = Vector.sub (divs, i)
                in
                  if FactorInt.gcd (d, nInf) = i1 then
                    let
                      val dInt = IntInf.toInt d
                      val idx = (r * m) div (dInt * dInt)
                      val chD = evalChiField (cf, g, chi, d)
                      val dPow = powInf (d, k - 1)
                      val term = mulF (RatPoly.scale (Rational.fromIntInf dPow, chD),
                                       Vector.sub (aVec, idx))
                    in
                      sumD (i + 1, addF (acc, term))
                    end
                  else sumD (i + 1, acc)
                end
          in
            sumD (0, RatPoly.zero)
          end)
    end

  (* Apply T_{p^2} (or T_{m^2}) in half-integral weight *)
  fun applyHeckeHalfPrimeSq (n : int, r : int, g : ZnStar.group, chi : ZnStar.dchar,
                             cf : char_field, aVec : RatPoly.t vector, p : int, maxOut : int)
        : RatPoly.t vector =
    let
      val pInf = IntInf.fromInt p
      val p2 = p * p
    in
      if n mod p = 0 then
        Vector.tabulate (maxOut + 1, fn m => Vector.sub (aVec, p2 * m))
      else
        let
          val ctx = cfFieldCtx cf
          val addF = #add (#ring ctx)
          val mulF = #mul (#ring ctx)
          val chiP = evalChiField (cf, g, chi, pInf)
          val chiP2 = mulF (chiP, chiP)
          val sgnR = if r mod 2 = 0 then i1 else IntInf.~ i1
          val pPow1 = powInf (pInf, r - 1)
          val pPow2 = powInf (pInf, 2 * r - 1)
        in
          Vector.tabulate (maxOut + 1, fn m =>
            if m = 0 then
              let
                val a0 = Vector.sub (aVec, 0)
                val factor = addF (RatPoly.one, RatPoly.scale (Rational.fromIntInf pPow2, chiP2))
              in
                mulF (factor, a0)
              end
            else
              let
                val t1 = Vector.sub (aVec, p2 * m)
                val kron = ArithFn.kronecker (IntInf.* (sgnR, IntInf.fromInt m), pInf)
                val t2 =
                  if kron = 0 then RatPoly.zero
                  else
                    mulF (RatPoly.scale (Rational.fromIntInf (IntInf.* (IntInf.fromInt kron, pPow1)), chiP),
                          Vector.sub (aVec, m))
                val t3 =
                  if m mod p2 = 0 then
                    mulF (RatPoly.scale (Rational.fromIntInf pPow2, chiP2),
                          Vector.sub (aVec, m div p2))
                  else RatPoly.zero
              in
                addF (t1, addF (t2, t3))
              end)
        end
    end

  fun applyHeckeHalfToVec (n : int, r : int, g : ZnStar.group, chi : ZnStar.dchar,
                           cf : char_field, genSrc : int -> RatPoly.t vector, m : int, maxOut : int)
        : RatPoly.t vector =
    let
      val isq =
        let
          val mInf = IntInf.fromInt m
          val r0 = IntInf.toInt (IntInf.fromInt m)
          fun search (lo, hi) =
            if lo > hi then ~1
            else
              let val mid = (lo + hi) div 2
              in
                if mid * mid = m then mid
                else if mid * mid < m then search (mid + 1, hi)
                else search (lo, mid - 1)
              end
          val _ = (mInf, r0)
        in
          if m < 1 then ~1 else search (1, m)
        end
    in
      if isq < 0 then Vector.tabulate (maxOut + 1, fn _ => RatPoly.zero)
      else if isq = 1 then genSrc maxOut
      else
        let
          val {factors, ...} = FactorInt.factorInt (IntInf.fromInt isq)
          val ctx = cfFieldCtx cf
          val subF = #sub (#ring ctx)
          val mulF = #mul (#ring ctx)
          fun applyPP (p : int, e : int, need : int, src : int -> RatPoly.t vector) : RatPoly.t vector =
            if e = 0 then src need
            else if e = 1 then
              let val big = src (p * p * need)
              in applyHeckeHalfPrimeSq (n, r, g, chi, cf, big, p, need) end
            else if n mod p = 0 then
              let
                val p2e = powInf (IntInf.fromInt p, 2 * e)
                val p2eInt = IntInf.toInt p2e
                val big = src (p2eInt * need)
              in
                Vector.tabulate (need + 1, fn j => Vector.sub (big, p2eInt * j))
              end
            else
              (* T_{p^{2e}} = T_{p^2} T_{p^{2(e-1)}} - chi(p^2) p^{2r-1} T_{p^{2(e-2)}} *)
              let
                val pInf = IntInf.fromInt p
                val chiP = evalChiField (cf, g, chi, pInf)
                val chiP2 = mulF (chiP, chiP)
                val pPow2 = powInf (pInf, 2 * r - 1)
                val coeff = RatPoly.scale (Rational.fromIntInf pPow2, chiP2)
                val vPrev2 = applyPP (p, e - 2, need, src)
                val vPrev1 = applyPP (p, e - 1, p * p * need, src)
                val vTp2Prev1 = applyHeckeHalfPrimeSq (n, r, g, chi, cf, vPrev1, p, need)
              in
                Vector.tabulate (need + 1, fn j =>
                  subF (Vector.sub (vTp2Prev1, j), mulF (coeff, Vector.sub (vPrev2, j))))
              end
          fun foldPrimes ([], need, src) = src need
            | foldPrimes ((pInf, e) :: rest, need, src) =
                let val p = IntInf.toInt pInf
                in
                  foldPrimes (rest, need, fn req => applyPP (p, e, req, src))
                end
        in
          foldPrimes (factors, maxOut, genSrc)
        end
    end

  (* ---- Field-aware basic form operations ---- *)

  fun shift (f : form, m : int) : form =
    let
      val (p, fp) = params f
      fun gen (maxN : int) : RatPoly.t vector =
        if m >= 0 then
          let val v = ensureCoefs (f, maxN + m)
          in Vector.tabulate (maxN + 1, fn i => Vector.sub (v, i + m)) end
        else
          let
            val k = ~m
            val v = ensureCoefs (f, Int.max (0, maxN - k))
          in
            Vector.tabulate (maxN + 1, fn i =>
              if i < k then RatPoly.zero else Vector.sub (v, i - k))
          end
    in
      makeForm (p, fp, "Shift(" ^ describe f ^ ", " ^ Int.toString m ^ ")", NONE, gen)
    end

  fun bd (f : form, d : int) : form =
    if d < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.bd", "degeneracy d must be >= 1")
    else if d = 1 then f
    else
      let
        val (p0, fp) = params f
        val n0 = #level p0
        val w0 = #weight p0
        val (g0, c0) = #nebentypus p0
        val nNew = n0 * d
        val nebNew =
          if isIntegralWeight w0 then
            ZnStar.charInduce (g0, c0, IntInf.fromInt nNew)
          else
            let
              val ind0 = ZnStar.charInduce (g0, c0, IntInf.fromInt nNew)
              val kronD = kroneckerChar (IntInf.fromInt d, nNew)
            in
              mulChars (nNew, ind0, kronD)
            end
        val pNew = {level = nNew, weight = w0, nebentypus = nebNew}
        fun gen (maxN : int) : RatPoly.t vector =
          let val v = ensureCoefs (f, maxN div d)
          in
            Vector.tabulate (maxN + 1, fn i =>
              if i mod d = 0 then Vector.sub (v, i div d) else RatPoly.zero)
          end
      in
        makeForm (pNew, fp, "B_" ^ Int.toString d ^ "(" ^ describe f ^ ")", NONE, gen)
      end

  fun deriv (f : form, order : int) : form =
    if order < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.deriv", "derivative order must be >= 0")
    else if order = 0 then f
    else
      let
        val (p0, fp) = params f
        val wNew = Rational.+ (#weight p0, Rational.fromInt (2 * order))
        val pNew = {level = #level p0, weight = wNew, nebentypus = #nebentypus p0}
        fun gen (maxN : int) : RatPoly.t vector =
          let val v = ensureCoefs (f, maxN)
          in
            Vector.tabulate (maxN + 1, fn i =>
              let val mult = powInf (IntInf.fromInt i, order)
              in RatPoly.scale (Rational.fromIntInf mult, Vector.sub (v, i)) end)
          end
      in
        makeForm (pNew, fp, "Deriv(" ^ describe f ^ ")", NONE, gen)
      end

  (* Join coefficient fields of two forms *)
  fun unifyFields (fp1 : IntPoly.t, fp2 : IntPoly.t)
        : IntPoly.t * (RatPoly.t -> RatPoly.t) * (RatPoly.t -> RatPoly.t) =
    let
      val d1 = IntPoly.degree fp1
      val d2 = IntPoly.degree fp2
    in
      if fp1 = fp2 then (fp1, fn x => x, fn x => x)
      else if d1 <= 1 then
        let
          val r1 = if d1 = 1 then Rational./ (Rational.~ (RatPoly.coeff (RatPoly.fromIntPoly fp1, 0)),
                                              Rational.fromIntInf (IntPoly.lead fp1))
                   else Rational.zero
        in
          (fp2, fn p => RatPoly.const (RatPoly.eval (p, r1)), fn x => x)
        end
      else if d2 <= 1 then
        let
          val r2 = if d2 = 1 then Rational./ (Rational.~ (RatPoly.coeff (RatPoly.fromIntPoly fp2, 0)),
                                              Rational.fromIntInf (IntPoly.lead fp2))
                   else Rational.zero
        in
          (fp1, fn x => x, fn p => RatPoly.const (RatPoly.eval (p, r2)))
        end
      else
        let
          val comps = Nf.compositum (fp1, fp2)
        in
          case comps of
            [] => MathError.raiseError (MathError.RingMismatch, "ModForm.unifyFields", "incompatible fields")
          | c0 :: _ =>
              let
                val fp = #poly c0
                val rfp = RatPoly.fromIntPoly fp
                val e1 = #emb1 c0
                val e2 = #emb2 c0
                fun mapPoly emb p =
                  let val (_, rem) = RatPoly.divRem (RatPoly.subst (p, emb), rfp)
                  in rem end
              in
                (fp, mapPoly e1, mapPoly e2)
              end
        end
    end

  fun linear (forms : form list, coeffs : Rational.t list) : form =
    if List.length forms <> List.length coeffs then
      MathError.raiseError (MathError.DimensionMismatch, "ModForm.linear", "forms and coeffs length mismatch")
    else
      let
        val nonZero = List.filter (fn (_, c) => not (Rational.isZero c)) (ListPair.zip (forms, coeffs))
      in
        case nonZero of
          [] =>
            let
              val p0 = case forms of
                         [] => {level = 1, weight = Rational.zero, nebentypus = trivialChar 1}
                       | f0 :: _ => #1 (params f0)
            in
              makeForm (p0, IntPoly.x, "0", NONE, fn maxN => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero))
            end
        | (f0, c0) :: rest =>
            let
              val (p0, fp0) = params f0
              val lvlInit = #level p0
              val w0 = #weight p0
              val (g0, ch0) = #nebentypus p0
              fun foldMeta ([], curLvl, curNeb, curFp, maps) =
                    (curLvl, curNeb, curFp, List.rev maps)
                | foldMeta ((fi, _) :: tail, curLvl, curNeb, curFp, maps) =
                    let
                      val (pi, fpi) = params fi
                      val _ =
                        if #weight pi = w0 then ()
                        else MathError.raiseError (MathError.RingMismatch, "ModForm.linear", "weight mismatch")
                      val nextLvl = lcmInt (curLvl, #level pi)
                      val nextNeb = ZnStar.charInduce (#1 curNeb, #2 curNeb, IntInf.fromInt nextLvl)
                      val _ =
                        if charsEqual (curNeb, #nebentypus pi) then ()
                        else MathError.raiseError (MathError.RingMismatch, "ModForm.linear", "character mismatch")
                      val (fp', embOld, embNew) = unifyFields (curFp, fpi)
                      val maps' = List.map (fn m => fn x => embOld (m x)) maps @ [embNew]
                    in
                      foldMeta (tail, nextLvl, nextNeb, fp', maps')
                    end
              val (lvl, neb, fpFinal, embList) =
                foldMeta (rest, lvlInit, (g0, ch0), fp0, [fn x => x])
              val pFinal = {level = lvl, weight = w0, nebentypus = neb}
              val items = ListPair.zip (nonZero, embList)
              val rfp = RatPoly.fromIntPoly fpFinal
              fun gen (maxN : int) : RatPoly.t vector =
                let
                  val vecs = List.map (fn ((fi, ci), emb) =>
                    let val v = ensureCoefs (fi, maxN)
                    in (v, ci, emb) end) items
                in
                  Vector.tabulate (maxN + 1, fn i =>
                    let
                      val s = List.foldl (fn ((v, ci, emb), acc) =>
                        let
                          val cv = emb (Vector.sub (v, i))
                          val term = RatPoly.scale (ci, cv)
                        in
                          RatPoly.add (acc, term)
                        end) RatPoly.zero vecs
                    in
                      if IntPoly.degree fpFinal <= 1 then RatPoly.const (RatPoly.coeff (s, 0))
                      else #2 (RatPoly.divRem (s, rfp))
                    end)
                end
            in
              makeForm (pFinal, fpFinal, "Linear", NONE, gen)
            end
      end

  fun mul (f1 : form, f2 : form) : form =
    let
      val (p1, fp1) = params f1
      val (p2, fp2) = params f2
      val lvl = lcmInt (#level p1, #level p2)
      val w1 = #weight p1
      val w2 = #weight p2
      val w = Rational.+ (w1, w2)
      val neb12 = mulChars (lvl, #nebentypus p1, #nebentypus p2)
      val neb =
        if isIntegralWeight w1 andalso isIntegralWeight w2 then neb12
        else if isIntegralWeight w1 then
          let val m1 = IntInf.toInt (Rational.num w1)
          in if m1 mod 2 = 0 then neb12 else mulChars (lvl, neb12, kroneckerChar (IntInf.~ i4, lvl)) end
        else if isIntegralWeight w2 then
          let val m2 = IntInf.toInt (Rational.num w2)
          in if m2 mod 2 = 0 then neb12 else mulChars (lvl, neb12, kroneckerChar (IntInf.~ i4, lvl)) end
        else
          let val kSum = IntInf.toInt (Rational.num w)
          in if kSum mod 2 = 0 then neb12 else mulChars (lvl, neb12, kroneckerChar (IntInf.~ i4, lvl)) end
      val (fp, e1, e2) = unifyFields (fp1, fp2)
      val ctx = ratPolyFieldCtx (RatPoly.fromIntPoly fp)
      val addF = #add (#ring ctx)
      val mulF = #mul (#ring ctx)
      val p = {level = lvl, weight = w, nebentypus = neb}
      fun gen (maxN : int) : RatPoly.t vector =
        let
          val v1 = Vector.map e1 (ensureCoefs (f1, maxN))
          val v2 = Vector.map e2 (ensureCoefs (f2, maxN))
        in
          Vector.tabulate (maxN + 1, fn i =>
            let
              fun sumJ (j, acc) =
                if j > i then acc
                else
                  let
                    val a = Vector.sub (v1, j)
                    val b = Vector.sub (v2, i - j)
                  in
                    if RatPoly.isZero a orelse RatPoly.isZero b then sumJ (j + 1, acc)
                    else sumJ (j + 1, addF (acc, mulF (a, b)))
                  end
            in
              sumJ (0, RatPoly.zero)
            end)
        end
    in
      makeForm (p, fp, "(" ^ describe f1 ^ " * " ^ describe f2 ^ ")", NONE, gen)
    end

  fun pow (f : form, e : int) : form =
    if e < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.pow", "exponent must be >= 0")
    else if e = 0 then
      let val (p, _) = params f
      in makeForm ({level = 1, weight = Rational.zero, nebentypus = trivialChar 1}, IntPoly.x, "1", NONE,
                   fn maxN => Vector.tabulate (maxN + 1, fn i => if i = 0 then RatPoly.one else RatPoly.zero))
      end
    else if e = 1 then f
    else
      let
        fun go (base, k, accOpt) =
          if k = 0 then Option.valOf accOpt
          else
            let
              val acc' =
                if k mod 2 = 1 then
                  case accOpt of NONE => SOME base | SOME a => SOME (mul (a, base))
                else accOpt
              val base' = if k > 1 then mul (base, base) else base
            in
              go (base', k div 2, acc')
            end
      in
        go (f, e, NONE)
      end

  fun divF (f1 : form, f2 : form) : form =
    let
      val (p1, fp1) = params f1
      val (p2, fp2) = params f2
      val lvl = lcmInt (#level p1, #level p2)
      val w1 = #weight p1
      val w2 = #weight p2
      val w = Rational.- (w1, w2)
      val (fp, e1, e2) = unifyFields (fp1, fp2)
      val ctx = ratPolyFieldCtx (RatPoly.fromIntPoly fp)
      val subF = #sub (#ring ctx)
      val mulF = #mul (#ring ctx)
      val invF = #inv ctx
      (* Find valuation of f2 within Sturm bound + safety *)
      val b2 = Int.max (10, sturmBoundRaw (#level p2, w2) + 4)
      val v2Init = ensureCoefs (f2, b2)
      fun firstNz (v, i) =
        if i >= Vector.length v then NONE
        else if not (RatPoly.isZero (e2 (Vector.sub (v, i)))) then SOME i
        else firstNz (v, i + 1)
      val val2 =
        case firstNz (v2Init, 0) of
          SOME v => v
        | NONE => MathError.raiseError (MathError.DivByZero, "ModForm.divF", "divisor form is zero")
      val v1Init = ensureCoefs (f1, val2)
      fun chkZero i =
        if i >= val2 then true
        else if RatPoly.isZero (e1 (Vector.sub (v1Init, i))) then chkZero (i + 1)
        else false
      val () =
        if chkZero 0 then ()
        else MathError.raiseError (MathError.Domain, "ModForm.divF", "quotient has pole at infinity")
      val nebDiff = mulChars (lvl, #nebentypus p1, invChar (#nebentypus p2))
      val neb =
        if isIntegralWeight w1 andalso isIntegralWeight w2 then nebDiff
        else if isIntegralWeight w1 then
          let val m1 = IntInf.toInt (Rational.num w1)
          in if m1 mod 2 = 0 then nebDiff else mulChars (lvl, nebDiff, kroneckerChar (IntInf.~ i4, lvl)) end
        else if isIntegralWeight w2 then
          let val m2 = IntInf.toInt (Rational.num w2)
          in if m2 mod 2 = 0 then nebDiff else mulChars (lvl, nebDiff, kroneckerChar (IntInf.~ i4, lvl)) end
        else
          let val kDiff = IntInf.toInt (Rational.num w)
          in if kDiff mod 2 = 0 then nebDiff else mulChars (lvl, nebDiff, kroneckerChar (IntInf.~ i4, lvl)) end
      val p = {level = lvl, weight = w, nebentypus = neb}
      fun gen (maxN : int) : RatPoly.t vector =
        let
          val a = Vector.map e1 (ensureCoefs (f1, maxN + val2))
          val b = Vector.map e2 (ensureCoefs (f2, maxN + val2))
          val b0Inv = invF (Vector.sub (b, val2))
          val arr = Array.array (maxN + 1, RatPoly.zero)
          fun fill i =
            if i > maxN then ()
            else
              let
                fun sumJ (j, acc) =
                  if j >= i then acc
                  else
                    let val qj = Array.sub (arr, j)
                    in
                      if RatPoly.isZero qj then sumJ (j + 1, acc)
                      else sumJ (j + 1, subF (acc, mulF (qj, Vector.sub (b, val2 + i - j))))
                    end
                val num = sumJ (0, Vector.sub (a, val2 + i))
                val qi = mulF (num, b0Inv)
              in
                Array.update (arr, i, qi);
                fill (i + 1)
              end
        in
          fill 0;
          Array.vector arr
        end
    in
      makeForm (p, fp, "(" ^ describe f1 ^ " / " ^ describe f2 ^ ")", NONE, gen)
    end

  fun twist (f : form, disc : IntInf.int) : form =
    let
      val (p0, fp) = params f
      val n0 = #level p0
      val (dFund, _) = ArithFn.coreDisc disc
      val mD = IntInf.toInt (IntInf.abs dFund)
    in
      if mD = 1 then f
      else
        let
          val condChi = IntInf.toInt (ZnStar.charConductor (#nebentypus p0))
          val nNew = lcmInt (n0, lcmInt (mD * mD, condChi * mD))
          val nebNew = ZnStar.charInduce (#1 (#nebentypus p0), #2 (#nebentypus p0), IntInf.fromInt nNew)
          val pNew = {level = nNew, weight = #weight p0, nebentypus = nebNew}
          fun gen (maxN : int) : RatPoly.t vector =
            let val v = ensureCoefs (f, maxN)
            in
              Vector.tabulate (maxN + 1, fn n =>
                if n = 0 then RatPoly.zero
                else
                  let val k = ArithFn.kronecker (disc, IntInf.fromInt n)
                  in
                    if k = 0 then RatPoly.zero
                    else if k = 1 then Vector.sub (v, n)
                    else RatPoly.neg (Vector.sub (v, n))
                  end)
            end
        in
          makeForm (pNew, fp, "Twist(" ^ describe f ^ ", " ^ IntInf.toString disc ^ ")", NONE, gen)
        end
    end

  (* ---- Space representation & recursive basis construction ---- *)

  datatype space_rep = Space of {
    params : params,
    kind : subspace_kind,
    dimVal : int,
    basisForms : form list,
    newForms : form list,       (* newforms / new basis if available *)
    oldParts : (int * int * form list) list, (* (M, d, B_d(newForms(M))) *)
    eisForms : form list
  }

  type space = space_rep

  fun eisensteinBasisForms (p : params) : form list =
    let
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val k = IntInf.toInt (Rational.num w)
      val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
    in
      if not (isIntegralWeight w) orelse not (checkParity p) orelse k < 1 then []
      else if k = 2 andalso cond = 1 then
        (* E_2^*(t) = - (1/24) * (E_2(z) - t * E_2(t z)) normalized with a_1 = 1?
           Actually E_2(z) - t * E_2(t z) normalized to a_1 = 1 (when t > 1):
           E_2(z) = 1 - 24 sum sigma_1(n) q^n, so (E_2(t z) - (1/t) E_2(z)) * (t / 24)
           gives a_0 = (t - 1) / 24, a_1 = 1, a_n = sigma_1(n) - t * sigma_1(n/t)! *)
        let
          val divs = FactorInt.divisors (IntInf.fromInt n)
          val e2 = ek 2
          fun mkE2Star t =
            let
              val pT = {level = n, weight = w, nebentypus = (g, chi)}
              fun gen maxN =
                let val v = ensureCoefs (e2, maxN)
                in
                  Vector.tabulate (maxN + 1, fn m =>
                    let
                      val c1 = RatPoly.coeff (Vector.sub (v, m), 0)
                      val c2 = if m mod t = 0 then Rational.* (Rational.fromInt t, RatPoly.coeff (Vector.sub (v, m div t), 0))
                               else Rational.zero
                      val diff = Rational.- (c1, c2)
                    in
                      RatPoly.const (Rational./ (diff, Rational.fromInt ~24))
                    end)
                end
            in
              makeForm (pT, IntPoly.x, "E2*(" ^ Int.toString t ^ ")", NONE, gen)
            end
          fun collect (i, acc) =
            if i >= Vector.length divs then List.rev acc
            else
              let val t = IntInf.toInt (Vector.sub (divs, i))
              in if t > 1 then collect (i + 1, mkE2Star t :: acc) else collect (i + 1, acc) end
        in
          collect (0, [])
        end
      else
        let
          val cf = charFieldOf (g, chi)
          val divsN = FactorInt.divisors (IntInf.fromInt n)
          (* Cache primitive characters by modulus *)
          fun primsFor f = allPrimitiveChars f
          val primPairs =
            List.concat (List.tabulate (Vector.length divsN, fn i =>
              let
                val f1 = IntInf.toInt (Vector.sub (divsN, i))
                val ps1 = primsFor f1
                val rem1 = n div f1
                val divsR = FactorInt.divisors (IntInf.fromInt rem1)
              in
                List.concat (List.tabulate (Vector.length divsR, fn j =>
                  let
                    val f2 = IntInf.toInt (Vector.sub (divsR, j))
                  in
                    if k = 1 andalso f2 < f1 then []
                    else
                      let val ps2 = primsFor f2
                      in
                        List.concat (List.map (fn gc1 =>
                          List.mapPartial (fn gc2 =>
                            let
                              val keepOrder =
                                if k = 1 andalso f1 = f2 then
                                  ZnStar.conreyExp gc1 <= ZnStar.conreyExp gc2
                                else true
                            in
                              if not keepOrder then NONE
                              else
                                let
                                  val prod = mulChars (n, gc1, gc2)
                                in
                                  if charsEqual (prod, (g, chi)) then
                                    let
                                      val eForm = eisenstein (k, gc1, gc2)
                                      val rem2 = rem1 div f2
                                      val divsT = FactorInt.divisors (IntInf.fromInt rem2)
                                    in
                                      SOME (List.tabulate (Vector.length divsT, fn ti =>
                                        let
                                          val t = IntInf.toInt (Vector.sub (divsT, ti))
                                          val bf = bd (eForm, t)
                                          val (bp, bfp) = params bf
                                          val bp' = {level = n, weight = #weight bp, nebentypus = (g, chi)}
                                        in
                                          makeForm (bp', bfp, describe bf, NONE, fn mx => ensureCoefs (bf, mx))
                                        end))
                                    end
                                  else NONE
                                end
                            end) ps2) ps1)
                      end
                  end))
              end))
          val allCands = List.concat primPairs
          (* Ensure linear independence & exact order via pivot filter if needed *)
          val bSturm = Int.max (List.length allCands + 4, sturmBoundRaw (n, w) + 2)
          val ctx = cfFieldCtx cf
        in
          if #isRat cf andalso k <> 1 then
            let
              val vecs = List.map (fn frm => (frm, ensureCoefs (frm, bSturm))) allCands
              val kept = incrementalPivotFilter (ctx, vecs, List.length allCands)
            in
              List.map #1 kept
            end
          else allCands
        end
    end

  (* Linear algebra over K_chi: solve A * x = b or nullspace using MatCtx *)
  fun polyMatMul (ctx : RatPoly.t RingCtx.field_ctx, a, b) = MatCtx.mul (#ring ctx) (a, b)

  (* Forward recursive cache during space construction (per call, no global state) *)
  fun buildIntegralNewBasis (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                             dNew : int) : form list =
    if dNew <= 0 then []
    else
      let
        val p = {level = n, weight = Rational.fromInt k, nebentypus = (g, chi)}
        val cf = charFieldOf (g, chi)
        val ctx = cfFieldCtx cf
        val ring = #ring ctx
        val addF = #add ring
        val mulF = #mul ring
        val bBound = Int.max (dNew + 4, sturmBoundRaw (n, Rational.fromInt k) + 2)
        (* Generate T_m(T^{new}) incrementally to keep maxTraceIdx as small as possible *)
        val mMax = Int.max (bBound + 4, 2 * dNew + 4)
        val mInit = Int.min (mMax, dNew + 6)
        fun findBasis mLim =
          let
            val tv = newTracesVec (n, k, g, chi, cf, bBound * mLim)
            val cands = List.tabulate (mLim, fn idx =>
              let val m = idx + 1
              in (m, applyHeckeIntegralToVec (n, k, g, chi, cf, tv, m, bBound)) end)
            val ch = incrementalPivotFilter (ctx, cands, dNew)
          in
            if List.length ch >= dNew orelse mLim >= mMax then (tv, ch)
            else findBasis (Int.min (mMax, 2 * mLim))
          end
        val (trVec, chosen) = findBasis mInit
        (* Build echelonized linear combinations of T_{m_j}(T^{new}) *)
        val mList = List.map #1 chosen
        val rawMat = Vector.fromList (List.map (fn (_, v) => v) chosen)
        (* Also compute coordinates of an echelonized basis of the dNew chosen translates?
           Actually keeping each chosen T_{m_j}(T^{new}) OR echelonizing them gives an exact basis,
           and each basis element evaluates a_r(f) at ANY r >= 0 on demand via newTracesVec(m_j * r)! *)
        (* Let's RREF the dNew x (bBound+1) matrix to get clean echelonized forms! *)
        val nCols = bBound + 1
        val nRows = List.length chosen
        val matArr = Array.tabulate (nRows, fn i =>
          (Array.tabulate (nCols, fn j => Vector.sub (Vector.sub (rawMat, i), j)),
           Array.tabulate (nRows, fn j => if i = j then RatPoly.one else RatPoly.zero)))
        fun rrefRow (r : int, col : int) =
          if r >= nRows orelse col >= nCols then ()
          else
            let
              fun findPiv i =
                if i >= nRows then NONE
                else if not (#isZero ring (Array.sub (#1 (Array.sub (matArr, i)), col))) then SOME i
                else findPiv (i + 1)
            in
              case findPiv r of
                NONE => rrefRow (r, col + 1)
              | SOME piv =>
                  let
                    val tmp = Array.sub (matArr, r)
                    val () = Array.update (matArr, r, Array.sub (matArr, piv))
                    val () = Array.update (matArr, piv, tmp)
                    val (rowA, rowC) = Array.sub (matArr, r)
                    val invP = #inv ctx (Array.sub (rowA, col))
                    val () = Array.modify (fn x => mulF (x, invP)) rowA
                    val () = Array.modify (fn x => mulF (x, invP)) rowC
                    fun elimRow i =
                      if i >= nRows then ()
                      else if i = r then elimRow (i + 1)
                      else
                        let
                          val (rA, rC) = Array.sub (matArr, i)
                          val fac = Array.sub (rA, col)
                        in
                          if #isZero ring fac then elimRow (i + 1)
                          else
                            let
                              fun updA j =
                                if j >= nCols then ()
                                else (Array.update (rA, j, #sub ring (Array.sub (rA, j), mulF (fac, Array.sub (rowA, j))));
                                      updA (j + 1))
                              fun updC j =
                                if j >= nRows then ()
                                else (Array.update (rC, j, #sub ring (Array.sub (rC, j), mulF (fac, Array.sub (rowC, j))));
                                      updC (j + 1))
                            in
                              updA 0; updC 0; elimRow (i + 1)
                            end
                        end
                  in
                    elimRow 0;
                    rrefRow (r + 1, col + 1)
                  end
            end
        val () = rrefRow (0, 0)
        val mVec = Vector.fromList mList
        val maxMChosen = List.foldl Int.max 1 mList
        (* Shared trace & Hecke vector cache per space *)
        val trCache : RatPoly.t vector ref = ref trVec
        fun getTraceMax reqMax =
          let val cur = !trCache
          in
            if Vector.length cur > reqMax then cur
            else
              let val next = newTracesVec (n, k, g, chi, cf, reqMax)
              in trCache := next; next end
          end
        val hvCache : (int * RatPoly.t vector vector) option ref = ref NONE
        fun getHvVec (maxOut : int) : RatPoly.t vector vector =
          case !hvCache of
            SOME (cachedMax, hvVec) =>
              if cachedMax >= maxOut then hvVec
              else
                let
                  val tv = getTraceMax (maxOut * maxMChosen)
                  val hv = Vector.tabulate (nRows, fn j =>
                    applyHeckeIntegralToVec (n, k, g, chi, cf, tv, Vector.sub (mVec, j), maxOut))
                in
                  hvCache := SOME (maxOut, hv);
                  hv
                end
          | NONE =>
              let
                val tv = getTraceMax (maxOut * maxMChosen)
                val hv = Vector.tabulate (nRows, fn j =>
                  applyHeckeIntegralToVec (n, k, g, chi, cf, tv, Vector.sub (mVec, j), maxOut))
              in
                hvCache := SOME (maxOut, hv);
                hv
              end
        fun mkBasisForm rowIdx =
          let
            val (_, rowC) = Array.sub (matArr, rowIdx)
            val terms = List.mapPartial (fn j =>
              let val cj = Array.sub (rowC, j)
              in if #isZero ring cj then NONE else SOME (j, cj) end)
              (List.tabulate (nRows, fn j => j))
            fun gen (maxOut : int) : RatPoly.t vector =
              let
                val hvVec = getHvVec maxOut
              in
                Vector.tabulate (maxOut + 1, fn r =>
                  List.foldl (fn ((j, cj), acc) =>
                    addF (acc, mulF (cj, Vector.sub (Vector.sub (hvVec, j), r)))) RatPoly.zero terms)
              end
          in
            makeForm (p, #poly cf, "NewCuspidal(" ^ Int.toString n ^ ", " ^ Int.toString k ^ ")#" ^ Int.toString (rowIdx + 1), NONE, gen)
          end
      in
        List.tabulate (nRows, mkBasisForm)
      end

  (* Exact multi-modular matrix kernel over Q: CRT + rational reconstruction + exact verification *)
  fun fastKerQ (mat : RatMat.t) : RatMat.t =
    let
      val nRows = RatMat.rows mat
      val nCols = RatMat.cols mat
    in
      if nCols = 0 then RatMat.fromRows (Vector.tabulate (0, fn _ => Vector.fromList []))
      else if nRows = 0 then RatMat.identity nCols
      else
        let
          fun lcmInf (a, b) = if a = i0 orelse b = i0 then i0 else IntInf.div (IntInf.* (a, b), FactorInt.gcd (a, b))
          val matZ = Vector.tabulate (nRows, fn r =>
            let
              val rowDen = List.foldl (fn (c, acc) =>
                lcmInf (acc, Rational.den (RatMat.sub (mat, r, c)))) i1 (List.tabulate (nCols, fn c => c))
            in
              Vector.tabulate (nCols, fn c =>
                let val qv = RatMat.sub (mat, r, c)
                in IntInf.* (Rational.num qv, IntInf.div (rowDen, Rational.den qv)) end)
            end)
          fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
            let val r = IntInf.rem (a, p)
            in if IntInf.< (r, i0) then IntInf.+ (r, p) else r end
          fun invModP (a : IntInf.int, p : IntInf.int) : IntInf.int =
            let val {u, ...} = FactorInt.gcdExt (modPos (a, p), p)
            in modPos (u, p) end
          fun isqrtFloorInf (x : IntInf.int) : IntInf.int =
            let
              fun search (lo, hi) =
                if IntInf.> (lo, hi) then hi
                else
                  let
                    val mid = IntInf.div (IntInf.+ (lo, hi), i2)
                    val sq = IntInf.* (mid, mid)
                  in
                    if sq = x then mid
                    else if IntInf.< (sq, x) then search (IntInf.+ (mid, i1), hi)
                    else search (lo, IntInf.- (mid, i1))
                  end
            in
              if IntInf.<= (x, i0) then i0 else search (i1, x)
            end
          fun kerModP (p : IntInf.int) : int list * int list * IntInf.int array array =
            let
              val a = Array.tabulate (nRows, fn r =>
                Array.tabulate (nCols, fn c => modPos (Vector.sub (Vector.sub (matZ, r), c), p)))
              fun elim (r, c, pivs) =
                if r >= nRows orelse c >= nCols then List.rev pivs
                else
                  let
                    fun findPiv i =
                      if i >= nRows then NONE
                      else if Array.sub (Array.sub (a, i), c) <> i0 then SOME i
                      else findPiv (i + 1)
                  in
                    case findPiv r of
                      NONE => elim (r, c + 1, pivs)
                    | SOME piv =>
                        let
                          val tmp = Array.sub (a, r)
                          val () = Array.update (a, r, Array.sub (a, piv))
                          val () = Array.update (a, piv, tmp)
                          val rowR = Array.sub (a, r)
                          val invP = invModP (Array.sub (rowR, c), p)
                          fun normJ j =
                            if j >= nCols then ()
                            else (Array.update (rowR, j, IntInf.rem (IntInf.* (Array.sub (rowR, j), invP), p));
                                  normJ (j + 1))
                          val () = normJ c
                          fun subOther i =
                            if i >= nRows then ()
                            else if i = r then subOther (i + 1)
                            else
                              let
                                val rowI = Array.sub (a, i)
                                val fac = Array.sub (rowI, c)
                              in
                                if fac = i0 then subOther (i + 1)
                                else
                                  let
                                    fun subJ j =
                                      if j >= nCols then ()
                                      else
                                        let
                                          val cur = Array.sub (rowI, j)
                                          val prod = IntInf.rem (IntInf.* (fac, Array.sub (rowR, j)), p)
                                          val nv = IntInf.- (cur, prod)
                                        in
                                          Array.update (rowI, j, if IntInf.< (nv, i0) then IntInf.+ (nv, p) else nv);
                                          subJ (j + 1)
                                        end
                                  in
                                    subJ c; subOther (i + 1)
                                  end
                              end
                          val () = subOther 0
                        in
                          elim (r + 1, c + 1, (r, c) :: pivs)
                        end
                  end
              val pivPairs = elim (0, 0, [])
              val pivCols = List.map #2 pivPairs
              val freeCols = List.filter (fn c => not (List.exists (fn pc => pc = c) pivCols))
                               (List.tabulate (nCols, fn c => c))
              val dK = List.length freeCols
              val kerArr = Array.tabulate (nCols, fn _ => Array.array (dK, i0))
              val () = ListPair.app (fn (fc, kIdx) =>
                Array.update (Array.sub (kerArr, fc), kIdx, i1)) (freeCols, List.tabulate (dK, fn i => i))
              val () = List.app (fn (pr, pc) =>
                let val rowR = Array.sub (a, pr)
                in
                  ListPair.app (fn (fc, kIdx) =>
                    let val v = Array.sub (rowR, fc)
                    in Array.update (Array.sub (kerArr, pc), kIdx, if v = i0 then i0 else IntInf.- (p, v)) end)
                    (freeCols, List.tabulate (dK, fn i => i))
                end) pivPairs
            in
              (pivCols, freeCols, kerArr)
            end
          fun ratRecon (u : IntInf.int, m : IntInf.int) : Rational.t option =
            let
              val u0 = modPos (u, m)
            in
              if u0 = i0 then SOME Rational.zero
              else
                let
                  val bound = isqrtFloorInf (IntInf.div (m, i2))
                  fun euclid (r0, r1, t0, t1) =
                    if IntInf.<= (r1, bound) then
                      if t1 = i0 then NONE
                      else if IntInf.< (t1, i0) then
                        if IntInf.<= (IntInf.~ t1, bound) andalso FactorInt.gcd (r1, IntInf.~ t1) = i1 then
                          SOME (Rational.make (IntInf.~ r1, IntInf.~ t1))
                        else NONE
                      else if IntInf.<= (t1, bound) andalso FactorInt.gcd (r1, t1) = i1 then
                        SOME (Rational.make (r1, t1))
                      else NONE
                    else
                      let
                        val q = IntInf.div (r0, r1)
                        val r2 = IntInf.- (r0, IntInf.* (q, r1))
                        val t2 = IntInf.- (t0, IntInf.* (q, t1))
                      in
                        euclid (r1, r2, t1, t2)
                      end
                in
                  euclid (m, u0, i0, i1)
                end
            end
          val primesList = [
            IntInf.fromInt 1000000007, IntInf.fromInt 1000000009,
            IntInf.fromInt 1000000021, IntInf.fromInt 1000000033,
            IntInf.fromInt 1000000087, IntInf.fromInt 1000000093,
            IntInf.fromInt 1000000097, IntInf.fromInt 1000000103
          ]
          val p0 = List.hd primesList
          val (piv0, _, ker0) = kerModP p0
          fun verifyQ (candK : RatMat.t, dK : int) : bool =
            let
              fun checkCol kIdx =
                if kIdx >= dK then true
                else
                  let
                    val colDen = List.foldl (fn (c, acc) =>
                      lcmInf (acc, Rational.den (RatMat.sub (candK, c, kIdx)))) i1 (List.tabulate (nCols, fn c => c))
                    val colZ = Vector.tabulate (nCols, fn c =>
                      let val qv = RatMat.sub (candK, c, kIdx)
                      in IntInf.* (Rational.num qv, IntInf.div (colDen, Rational.den qv)) end)
                    fun chkRow r =
                      if r >= nRows then true
                      else
                        let
                          val rowZ = Vector.sub (matZ, r)
                          fun dot (c, acc) =
                            if c >= nCols then acc
                            else dot (c + 1, IntInf.+ (acc, IntInf.* (Vector.sub (rowZ, c), Vector.sub (colZ, c))))
                        in
                          dot (0, i0) = i0 andalso chkRow (r + 1)
                        end
                  in
                    chkRow 0 andalso checkCol (kIdx + 1)
                  end
            in
              checkCol 0
            end
          fun tryPrimes (ps, accMod, accArr, basePivs) =
            let
              val dK = Array.length (Array.sub (accArr, 0))
              val reconstructed =
                let
                  val resArr = Array.array (nCols, Vector.fromList [])
                  fun reconRow c =
                    if c >= nCols then true
                    else
                      let
                        val rArr = Array.sub (accArr, c)
                        fun reconCol kIdx acc =
                          if kIdx >= dK then SOME (Vector.fromList (List.rev acc))
                          else
                            case ratRecon (Array.sub (rArr, kIdx), accMod) of
                              NONE => NONE
                            | SOME qv => reconCol (kIdx + 1) (qv :: acc)
                      in
                        case reconCol 0 [] of
                          NONE => false
                        | SOME vec => (Array.update (resArr, c, vec); reconRow (c + 1))
                      end
                in
                  if reconRow 0 then
                    let val cand = RatMat.fromRows (Array.vector resArr)
                    in if verifyQ (cand, dK) then SOME cand else NONE end
                  else NONE
                end
            in
              case reconstructed of
                SOME ans => ans
              | NONE =>
                  (case ps of
                    [] => RatMat.ker mat
                  | pNext :: rest =>
                      let
                        val (pivN, _, kerN) = kerModP pNext
                      in
                        if pivN = basePivs then
                          let
                            val invAcc = invModP (accMod, pNext)
                            val newMod = IntInf.* (accMod, pNext)
                            val () =
                              let
                                fun updC c =
                                  if c >= nCols then ()
                                  else
                                    let
                                      val aRow = Array.sub (accArr, c)
                                      val nRow = Array.sub (kerN, c)
                                      fun updK kIdx =
                                        if kIdx >= dK then ()
                                        else
                                          let
                                            val u = Array.sub (aRow, kIdx)
                                            val v = Array.sub (nRow, kIdx)
                                            val diff = modPos (IntInf.- (v, u), pNext)
                                            val step = IntInf.rem (IntInf.* (diff, invAcc), pNext)
                                            val combined = IntInf.+ (u, IntInf.* (accMod, step))
                                          in
                                            Array.update (aRow, kIdx, combined);
                                            updK (kIdx + 1)
                                          end
                                    in
                                      updK 0; updC (c + 1)
                                    end
                              in
                                updC 0
                              end
                          in
                            tryPrimes (rest, newMod, accArr, basePivs)
                          end
                        else if List.length pivN > List.length basePivs then
                          let val dK' = Array.length (Array.sub (kerN, 0))
                          in
                            if dK' = 0 then RatMat.fromRows (Vector.tabulate (nCols, fn _ => Vector.fromList []))
                            else tryPrimes (rest, pNext, kerN, pivN)
                          end
                        else
                          tryPrimes (rest, accMod, accArr, basePivs)
                      end)
            end
          val dK0 = Array.length (Array.sub (ker0, 0))
        in
          if dK0 = 0 then RatMat.fromRows (Vector.tabulate (nCols, fn _ => Vector.fromList []))
          else tryPrimes (List.tl primesList, p0, ker0, piv0)
        end
    end

  fun fastKerCF (cf : char_field, mat : RatPoly.t vector vector) : RatPoly.t vector vector =
    let
      val nRows = Vector.length mat
      val nCols = if nRows = 0 then 0 else Vector.length (Vector.sub (mat, 0))
    in
      if nCols = 0 then Vector.tabulate (0, fn _ => Vector.fromList [])
      else if #isRat cf then
        let
          val matQ = RatMat.fromRows (Vector.map (Vector.map (fn p => RatPoly.coeff (p, 0))) mat)
          val kQ = fastKerQ matQ
        in
          Vector.tabulate (nCols, fn r =>
            Vector.tabulate (RatMat.cols kQ, fn c => RatPoly.const (RatMat.sub (kQ, r, c))))
        end
      else
        let
          val ctx = cfFieldCtx cf
          val mulF = #mul (#ring ctx)
          val phiChi = IntPoly.degree (#poly cf)
          val matQ = RatMat.fromRows (Vector.tabulate (nRows * phiChi, fn rIdx =>
            let
              val r = rIdx div phiChi
              val a = rIdx mod phiChi
            in
              Vector.tabulate (nCols * phiChi, fn cIdx =>
                let
                  val c = cIdx div phiChi
                  val b = cIdx mod phiChi
                  val prod = mulF (Vector.sub (Vector.sub (mat, r), c), RatPoly.pow (RatPoly.x, b))
                in
                  RatPoly.coeff (prod, a)
                end)
            end))
          val kQ = fastKerQ matQ
          val dKQ = RatMat.cols kQ
        in
          if dKQ = 0 then Vector.tabulate (nCols, fn _ => Vector.fromList [])
          else
            let
              val vecs = List.tabulate (dKQ, fn k =>
                let
                  val v = Vector.tabulate (nCols, fn c =>
                    RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => RatMat.sub (kQ, c * phiChi + b, k))))
                in
                  (v, v)
                end)
              val kept = incrementalPivotFilter (ctx, vecs, dKQ div phiChi)
            in
              matFromColPolys (List.map #1 kept, nCols)
            end
        end
    end

  fun dimEisenstein1 (n : int, g : ZnStar.group, chi : ZnStar.dchar) : int =
    let
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      fun countIdx (i, acc) =
        if i >= Vector.length divsN then acc
        else
          let
            val f1 = IntInf.toInt (Vector.sub (divsN, i))
            val ps1 = allPrimitiveChars f1
            val rem1 = n div f1
            val divsR = FactorInt.divisors (IntInf.fromInt rem1)
            fun countJ (j, accJ) =
              if j >= Vector.length divsR then accJ
              else
                let val f2 = IntInf.toInt (Vector.sub (divsR, j))
                in
                  if f2 < f1 then countJ (j + 1, accJ)
                  else
                    let
                      val ps2 = allPrimitiveChars f2
                      val rem2 = rem1 div f2
                      val numT = Vector.length (FactorInt.divisors (IntInf.fromInt rem2))
                      val cPairs = List.foldl (fn (gc1, s1) =>
                        List.foldl (fn (gc2, s2) =>
                          let
                            val keepOrder =
                              if f1 = f2 then ZnStar.conreyExp gc1 <= ZnStar.conreyExp gc2
                              else true
                          in
                            if keepOrder andalso charsEqual (mulChars (n, gc1, gc2), (g, chi)) then
                              s2 + numT
                            else s2
                          end) s1 ps2) 0 ps1
                    in
                      countJ (j + 1, accJ + cPairs)
                    end
                end
          in
            countIdx (i + 1, acc + countJ (0, 0))
          end
    in
      countIdx (0, 0)
    end

  fun linearCF (cf : char_field, p : params, forms : form list, coeffs : RatPoly.t list) : form =
    if List.length forms <> List.length coeffs then
      MathError.raiseError (MathError.DimensionMismatch, "ModForm.linearCF",
        "forms and coeffs must have equal length")
    else
      let
        val ctx = cfFieldCtx cf
        val addF = #add (#ring ctx)
        val mulF = #mul (#ring ctx)
        val pairs = ListPair.zip (forms, coeffs)
        val nzPairs = List.filter (fn (_, c) => not (RatPoly.isZero c)) pairs
        fun gen (maxN : int) : RatPoly.t vector =
          if List.null nzPairs then Vector.tabulate (maxN + 1, fn _ => RatPoly.zero)
          else
            let
              val vecs = List.map (fn (frm, c) =>
                let
                  val (_, fpF) = params frm
                  val v = ensureCoefs (frm, maxN)
                in
                  if IntPoly.degree fpF <= 1 then
                    (Vector.map (fn q => RatPoly.const (RatPoly.coeff (q, 0))) v, c)
                  else (v, c)
                end) nzPairs
            in
              Vector.tabulate (maxN + 1, fn r =>
                List.foldl (fn ((v, c), acc) =>
                  let val vr = Vector.sub (v, r)
                  in if RatPoly.isZero vr then acc else addF (acc, mulF (c, vr)) end)
                  RatPoly.zero vecs)
            end
      in
        makeForm (p, #poly cf, "LinearCF", NONE, gen)
      end

  fun toBasis (Space s, f : form) : Rational.t vector option =
    let
      val p = #params s
      val (pf, _) = params f
      val n = #level p
      val w = #weight p
    in
      if #weight pf <> w orelse n mod (#level pf) <> 0 orelse
         not (charsEqual (#nebentypus p, #nebentypus pf)) then NONE
      else if #dimVal s = 0 then
        let
          val b = sturmBoundRaw (n, w)
          val vf = ensureCoefs (f, b)
          fun isZero i =
            if i > b then true
            else if RatPoly.isZero (Vector.sub (vf, i)) then isZero (i + 1)
            else false
        in
          if isZero 0 then SOME (Vector.fromList []) else NONE
        end
      else
        let
          val b = Int.max (#dimVal s + 4, sturmBoundRaw (n, w) + 2)
          val vf = ensureCoefs (f, b)
          fun allRat i =
            if i > b then true
            else if RatPoly.degree (Vector.sub (vf, i)) <= 0 then allRat (i + 1)
            else false
          val bs = #basisForms s
          fun basisAllRat [] = true
            | basisAllRat (bi :: rest) =
                let
                  val vb = ensureCoefs (bi, b)
                  fun chk j =
                    if j > b then true
                    else if RatPoly.degree (Vector.sub (vb, j)) <= 0 then chk (j + 1)
                    else false
                in
                  chk 0 andalso basisAllRat rest
                end
        in
          if not (allRat 0) orelse not (basisAllRat bs) then NONE
          else
            let
              val rhs = ratMatFromColVecs ([Vector.map (fn p => RatPoly.coeff (p, 0)) vf], b + 1)
              val mat = ratMatFromColVecs (List.map (fn bi =>
                Vector.map (fn p => RatPoly.coeff (p, 0)) (ensureCoefs (bi, b))) bs, b + 1)
            in
              case RatMat.inverseImage (mat, rhs) of
                NONE => NONE
              | SOME sol => SOME (Vector.tabulate (#dimVal s, fn r => RatMat.sub (sol, r, 0)))
            end
        end
    end

  fun hecke (Space s, f : form, m : int) : form =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.hecke", "Hecke index n must be >= 1")
    else
      let
        val p = #params s
        val n = #level p
        val w = #weight p
        val (g, chi) = #nebentypus p
        val (pf, fp) = params f
        val cf = charFieldOf (g, chi)
        val _ = pf
      in
        if m = 1 then f
        else if isIntegralWeight w then
          let
            val k = IntInf.toInt (Rational.num w)
          in
            if fp = #poly cf then
              let
                fun gen (maxOut : int) : RatPoly.t vector =
                  let val big = ensureCoefs (f, maxOut * m)
                  in applyHeckeIntegralToVec (n, k, g, chi, cf, big, m, maxOut) end
              in
                makeForm (p, fp, "T_" ^ Int.toString m ^ "(" ^ describe f ^ ")", NONE, gen)
              end
            else
              (* f over extension field K_f >= K_chi: unify K_f and K_chi *)
              let
                val (fpU, embF, embChi) = unifyFields (fp, #poly cf)
                val ctxU = ratPolyFieldCtx (RatPoly.fromIntPoly fpU)
                val addU = #add (#ring ctxU)
                val mulU = #mul (#ring ctxU)
                val nInf = IntInf.fromInt n
                val mInf = IntInf.fromInt m
                val divsM = FactorInt.divisors mInf
                fun gen (maxOut : int) : RatPoly.t vector =
                  let
                    val big = ensureCoefs (f, maxOut * m)
                    val b0 =
                      let
                        fun sumD (i, acc) =
                          if i >= Vector.length divsM then acc
                          else
                            let val d = Vector.sub (divsM, i)
                            in
                              if FactorInt.gcd (d, nInf) = i1 then
                                let
                                  val chD = embChi (evalChiField (cf, g, chi, d))
                                  val term = RatPoly.scale (Rational.fromIntInf (powInf (d, k - 1)), chD)
                                in
                                  sumD (i + 1, addU (acc, term))
                                end
                              else sumD (i + 1, acc)
                            end
                      in
                        mulU (sumD (0, RatPoly.zero), embF (Vector.sub (big, 0)))
                      end
                  in
                    Vector.tabulate (maxOut + 1, fn r =>
                      if r = 0 then b0
                      else
                        let
                          val gMR = FactorInt.gcd (mInf, IntInf.fromInt r)
                          val divs = FactorInt.divisors gMR
                          fun sumD (i, acc) =
                            if i >= Vector.length divs then acc
                            else
                              let val d = Vector.sub (divs, i)
                              in
                                if FactorInt.gcd (d, nInf) = i1 then
                                  let
                                    val dInt = IntInf.toInt d
                                    val idx = (r * m) div (dInt * dInt)
                                    val chD = embChi (evalChiField (cf, g, chi, d))
                                    val dPow = powInf (d, k - 1)
                                    val term = mulU (RatPoly.scale (Rational.fromIntInf dPow, chD),
                                                     embF (Vector.sub (big, idx)))
                                  in
                                    sumD (i + 1, addU (acc, term))
                                  end
                                else sumD (i + 1, acc)
                              end
                        in
                          sumD (0, RatPoly.zero)
                        end)
                  end
              in
                makeForm (p, fpU, "T_" ^ Int.toString m ^ "(" ^ describe f ^ ")", NONE, gen)
              end
          end
        else
          let
            val r = (twoWeight w - 1) div 2
            val cfUse : char_field =
              if #isRat cf andalso IntPoly.degree fp > 1 then
                {order = #order cf, poly = fp, rpoly = RatPoly.fromIntPoly fp, isRat = false}
              else cf
          in
            makeForm (p, fp, "T_" ^ Int.toString m ^ "(" ^ describe f ^ ")", NONE,
              fn maxOut => applyHeckeHalfToVec (n, r, g, chi, cfUse, fn req => ensureCoefs (f, req), m, maxOut))
          end
      end

  fun heckeMat (Space s, m : int) : RatMat.t =
    if m < 1 then
      MathError.raiseError (MathError.Domain, "ModForm.heckeMat", "Hecke index n must be >= 1")
    else if #dimVal s = 0 then
      RatMat.identity 0
    else
      let
        val d = #dimVal s
        val p = #params s
        val cf = charFieldOf (#nebentypus p)
        val b = Int.max (d + 4, sturmBoundRaw (#level p, #weight p) + 2)
        val bs = #basisForms s
        val tf = List.map (fn f => hecke (Space s, f, m)) bs
      in
        if not (#isRat cf) then
          MathError.raiseError (MathError.Unsupported, "ModForm.heckeMat",
            "heckeMat requires rational character field; use hecke for cyclotomic spaces")
        else
          let
            val bMat = ratMatFromColVecs (List.map (fn f =>
              Vector.map (fn q => RatPoly.coeff (q, 0)) (ensureCoefs (f, b))) bs, b + 1)
            val tMat = ratMatFromColVecs (List.map (fn f =>
              Vector.map (fn q => RatPoly.coeff (q, 0)) (ensureCoefs (f, b))) tf, b + 1)
          in
            case RatMat.inverseImage (bMat, tMat) of
              SOME sol => sol
            | NONE =>
                MathError.raiseError (MathError.Singular, "ModForm.heckeMat",
                  "Hecke image outside space basis")
          end
      end

  fun buildSpace (p0 : params, kind : subspace_kind) : space =
    let
      val p = normalizeParams ("ModForm.init", p0)
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val valid = checkParity p
      val cf = charFieldOf (g, chi)
    in
      if not valid then
        Space {params = p, kind = kind, dimVal = 0, basisForms = [], newForms = [], oldParts = [], eisForms = []}
      else if w = Rational.zero then
        let
          val isTriv = (ZnStar.charConductor (g, chi) = i1)
          val f1 = makeForm (p, IntPoly.x, "1", NONE,
                     fn mx => Vector.tabulate (mx + 1, fn i => if i = 0 then RatPoly.one else RatPoly.zero))
        in
          case kind of
            Eisenstein =>
              if isTriv then Space {params = p, kind = kind, dimVal = 1, basisForms = [f1], newForms = [], oldParts = [], eisForms = [f1]}
              else Space {params = p, kind = kind, dimVal = 0, basisForms = [], newForms = [], oldParts = [], eisForms = []}
          | FullSpace =>
              if isTriv then Space {params = p, kind = kind, dimVal = 1, basisForms = [f1], newForms = [], oldParts = [], eisForms = [f1]}
              else Space {params = p, kind = kind, dimVal = 0, basisForms = [], newForms = [], oldParts = [], eisForms = []}
          | _ =>
              Space {params = p, kind = kind, dimVal = 0, basisForms = [], newForms = [], oldParts = [], eisForms = []}
        end
      else if isIntegralWeight w then
        let
          val k = IntInf.toInt (Rational.num w)
        in
          if k >= 2 then
            buildIntegralSpaceGE2 (p, k, kind)
          else
            (* Weight k = 1 *)
            buildWeight1Space (p, kind)
        end
      else
        (* Half-integral weight *)
        buildHalfIntegralSpace (p, kind)
    end

  and buildIntegralSpaceGE2 (p : params, k : int, kind : subspace_kind) : space =
    let
      val n = #level p
      val (g, chi) = #nebentypus p
      val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
      val needNew = (kind = NewCuspidal orelse kind = Cuspidal orelse kind = FullSpace)
      val needOld = (kind = OldCuspidal orelse kind = Cuspidal orelse kind = FullSpace)
      val needEis = (kind = Eisenstein orelse kind = FullSpace)
      val eisForms = if needEis then eisensteinBasisForms p else []
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      val newDim =
        let
          fun loop (i, acc) =
            if i >= Vector.length divsN then acc
            else
              let val m = IntInf.toInt (Vector.sub (divsN, i))
              in
                if m mod cond = 0 then
                  let
                    val (gM, cM) = restrictChar (g, chi, m)
                    val (dSM, _) = dimIntegralGE2 (m, k, gM, cM)
                  in
                    loop (i + 1, acc + betaMobius (n div m) * dSM)
                  end
                else loop (i + 1, acc)
              end
        in
          loop (0, 0)
        end
      val newForms = if needNew then buildIntegralNewBasis (n, k, g, chi, newDim) else []
      val oldParts =
        if not needOld then []
        else
          let
            fun collect (i, acc) =
              if i >= Vector.length divsN then List.rev acc
              else
                let val m = IntInf.toInt (Vector.sub (divsN, i))
                in
                  if m < n andalso m mod cond = 0 then
                    let
                      val (gM, cM) = restrictChar (g, chi, m)
                      val pM = {level = m, weight = Rational.fromInt k, nebentypus = (gM, cM)}
                      val Space spM = buildIntegralSpaceGE2 (pM, k, NewCuspidal)
                      val nfM = #newForms spM
                    in
                      if List.null nfM then collect (i + 1, acc)
                      else
                        let
                          val l = n div m
                          val divsL = FactorInt.divisors (IntInf.fromInt l)
                          fun forD (j, accD) =
                            if j >= Vector.length divsL then accD
                            else
                              let
                                val d = IntInf.toInt (Vector.sub (divsL, j))
                                val bdForms = List.map (fn f =>
                                  let
                                    val bf = bd (f, d)
                                    val (_, bfp) = params bf
                                  in
                                    makeForm (p, bfp, describe bf, NONE, fn mx => ensureCoefs (bf, mx))
                                  end) nfM
                              in
                                forD (j + 1, (m, d, bdForms) :: accD)
                              end
                        in
                          collect (i + 1, forD (0, acc))
                        end
                    end
                  else collect (i + 1, acc)
                end
          in
            collect (0, [])
          end
      val oldForms = List.concat (List.map #3 oldParts)
      val basisForms =
        case kind of
          NewCuspidal => newForms
        | OldCuspidal => oldForms
        | Cuspidal => newForms @ oldForms
        | Eisenstein => eisForms
        | FullSpace => eisForms @ newForms @ oldForms
        | DihedralWeight1 =>
            MathError.raiseError (MathError.Unsupported, "ModForm.init",
              "DihedralWeight1 applies only to weight 1")
    in
      Space {
        params = p,
        kind = kind,
        dimVal = List.length basisForms,
        basisForms = basisForms,
        newForms = newForms,
        oldParts = oldParts,
        eisForms = eisForms
      }
    end

  (* Weight 1 via S_3 * g_2 = S_3 * g_1 (when 4 | N) or S_5 * E_6 = S_7 * E_4 theorem *)
  and buildWeight1Space (p : params, kind : subspace_kind) : space =
    let
      val n = #level p
      val (g, chi) = #nebentypus p
      val cf = charFieldOf (g, chi)
      val ctx = cfFieldCtx cf
      val ring = #ring ctx
      val subF = #sub ring
      val mulF = #mul ring
      val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
      val eisForms =
        if kind = Eisenstein orelse kind = FullSpace then eisensteinBasisForms p
        else []
      fun computeCuspidal () : form list =
        if n mod 4 = 0 then
          (* Use M_2(4,1) disjoint-divisor forms g1 = theta^4 (div [1/2]) and g2 = E_2^*(2) (div [H]) inside S_3 *)
          let
            val Space s3 = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt 3, nebentypus = (g, chi)}, 3, Cuspidal)
            val uList = #basisForms s3
            val a = List.length uList
          in
            if a = 0 then []
            else
              let
                val g1 = pow (theta NONE, 4)
                val g2 = List.hd (eisensteinBasisForms {level = 2, weight = Rational.fromInt 2, nebentypus = trivialChar 2})
                val b5 = sturmBoundRaw (n, Rational.fromInt 5) + 2
                val colsU = List.map (fn u => ensureCoefs (mul (u, g2), b5)) uList
                val colsV = List.map (fn u => Vector.map (#neg ring) (ensureCoefs (mul (u, g1), b5))) uList
                val mat = matFromColPolys (colsU @ colsV, b5 + 1)
                val kerMat = fastKerCF (cf, mat)
                val dimS1 = if Vector.length kerMat = 0 then 0 else Vector.length (Vector.sub (kerMat, 0))
                val uVec = Vector.fromList uList
              in
                List.tabulate (dimS1, fn col =>
                  let
                    val alphas = Vector.tabulate (a, fn row => Vector.sub (Vector.sub (kerMat, row), col))
                    fun gen (maxN : int) : RatPoly.t vector =
                      let
                        val g1Coefs = ensureCoefs (g1, maxN)
                        val uCoefsList = Vector.tabulate (a, fn i =>
                          if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (uVec, i), maxN))
                        val numVec = Vector.tabulate (maxN + 1, fn r =>
                          let
                            fun sumI (i, acc) =
                              if i >= a then acc
                              else
                                let val ai = Vector.sub (alphas, i)
                                in
                                  if #isZero ring ai then sumI (i + 1, acc)
                                  else sumI (i + 1, #add ring (acc, mulF (ai, Vector.sub (Vector.sub (uCoefsList, i), r))))
                                end
                          in
                            sumI (0, RatPoly.zero)
                          end)
                        (* Divide numVec by g1Coefs (g1_0 = 1) *)
                        val arr = Array.array (maxN + 1, RatPoly.zero)
                        fun divStep i =
                          if i > maxN then ()
                          else
                            let
                              fun sumJ (j, acc) =
                                if j >= i then acc
                                else sumJ (j + 1, subF (acc, mulF (Array.sub (arr, j), Vector.sub (g1Coefs, i - j))))
                            in
                              Array.update (arr, i, sumJ (0, Vector.sub (numVec, i)));
                              divStep (i + 1)
                            end
                      in
                        divStep 0;
                        Array.vector arr
                      end
                  in
                    makeForm (p, #poly cf, "CuspidalW1(" ^ Int.toString n ^ ")#" ^ Int.toString (col + 1), NONE, gen)
                  end)
              end
          end
        else
          let
            val Space s5 = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt 5, nebentypus = (g, chi)}, 5, Cuspidal)
            val Space s7 = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt 7, nebentypus = (g, chi)}, 7, Cuspidal)
            val uList = #basisForms s5
            val vList = #basisForms s7
            val a = List.length uList
            val b = List.length vList
          in
            if a = 0 orelse b = 0 then []
            else
              let
                val e4 = ek 4
                val e6 = ek 6
                val b11 = sturmBoundRaw (n, Rational.fromInt 11) + 2
                val colsU = List.map (fn u => ensureCoefs (mul (u, e6), b11)) uList
                val colsV = List.map (fn v => Vector.map (#neg ring) (ensureCoefs (mul (v, e4), b11))) vList
                val mat = matFromColPolys (colsU @ colsV, b11 + 1)
                val kerMat = fastKerCF (cf, mat)
                val dimS1 = if Vector.length kerMat = 0 then 0 else Vector.length (Vector.sub (kerMat, 0))
                val uVec = Vector.fromList uList
              in
                List.tabulate (dimS1, fn col =>
                  let
                    val alphas = Vector.tabulate (a, fn row => Vector.sub (Vector.sub (kerMat, row), col))
                    fun gen (maxN : int) : RatPoly.t vector =
                      let
                        val e4Coefs = ensureCoefs (e4, maxN)
                        val uCoefsList = Vector.tabulate (a, fn i =>
                          if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (uVec, i), maxN))
                        val numVec = Vector.tabulate (maxN + 1, fn r =>
                          let
                            fun sumI (i, acc) =
                              if i >= a then acc
                              else
                                let val ai = Vector.sub (alphas, i)
                                in
                                  if #isZero ring ai then sumI (i + 1, acc)
                                  else sumI (i + 1, #add ring (acc, mulF (ai, Vector.sub (Vector.sub (uCoefsList, i), r))))
                                end
                          in
                            sumI (0, RatPoly.zero)
                          end)
                        (* Divide numVec by e4Coefs (e4_0 = 1) *)
                        val arr = Array.array (maxN + 1, RatPoly.zero)
                        fun divStep i =
                          if i > maxN then ()
                          else
                            let
                              fun sumJ (j, acc) =
                                if j >= i then acc
                                else sumJ (j + 1, subF (acc, mulF (Array.sub (arr, j), Vector.sub (e4Coefs, i - j))))
                            in
                              Array.update (arr, i, sumJ (0, Vector.sub (numVec, i)));
                              divStep (i + 1)
                            end
                      in
                        divStep 0;
                        Array.vector arr
                      end
                  in
                    makeForm (p, #poly cf, "CuspidalW1(" ^ Int.toString n ^ ")#" ^ Int.toString (col + 1), NONE, gen)
                  end)
              end
          end
      val needCusp = (kind <> Eisenstein)
      val allCusp = if needCusp then computeCuspidal () else []
      (* Separate old vs new in weight 1 *)
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      val oldParts =
        if kind = Eisenstein then []
        else
          let
            fun collect (i, acc) =
              if i >= Vector.length divsN then List.rev acc
              else
                let val m = IntInf.toInt (Vector.sub (divsN, i))
                in
                  if m < n andalso m mod cond = 0 then
                    let
                      val (gM, cM) = restrictChar (g, chi, m)
                      val pM = {level = m, weight = Rational.one, nebentypus = (gM, cM)}
                      val Space spM = buildWeight1Space (pM, NewCuspidal)
                      val nfM = #newForms spM
                    in
                      if List.null nfM then collect (i + 1, acc)
                      else
                        let
                          val l = n div m
                          val divsL = FactorInt.divisors (IntInf.fromInt l)
                          fun forD (j, accD) =
                            if j >= Vector.length divsL then accD
                            else
                              let
                                val d = IntInf.toInt (Vector.sub (divsL, j))
                                val bdForms = List.map (fn f =>
                                  let
                                    val bf = bd (f, d)
                                    val (_, bfp) = params bf
                                  in
                                    makeForm (p, bfp, describe bf, NONE, fn mx => ensureCoefs (bf, mx))
                                  end) nfM
                              in
                                forD (j + 1, (m, d, bdForms) :: accD)
                              end
                        in
                          collect (i + 1, forD (0, acc))
                        end
                    end
                  else collect (i + 1, acc)
                end
          in
            collect (0, [])
          end
      val oldForms = List.concat (List.map #3 oldParts)
      fun computeNewW1 () : form list =
        if List.null allCusp then []
        else if List.null oldForms then allCusp
        else
          (* Split allCusp using recursive T_p-primary decomposition so shared eigenvalues never kill newforms *)
          let
            val dAll = List.length allCusp
            val dOld = List.length oldForms
            val dNewTarget = dAll - dOld
          in
            if dNewTarget <= 0 then []
            else
              let
                val b1 = sturmBoundRaw (n, Rational.one) + 4
                val oldColVecs = List.map (fn f => ensureCoefs (f, b1)) oldForms
                val cuspColVecs = List.map (fn f => ensureCoefs (f, b1)) allCusp
                val cuspMat = matFromColPolys (cuspColVecs, b1 + 1)
                val oldMat = matFromColPolys (oldColVecs, b1 + 1)
                val oldCoordsOpt = MatCtx.inverseImage ctx (cuspMat, oldMat)
                val oldCoords = case oldCoordsOpt of SOME m => m | NONE => MatCtx.ker ctx (MatCtx.transpose cuspMat)
                val oldBasis = MatCtx.image ctx oldCoords
                fun collectGoodPrimes (pCur, acc, limit) =
                  if List.length acc >= limit then List.rev acc
                  else if n mod pCur <> 0 andalso Prime.isPrime (IntInf.fromInt pCur) then
                    collectGoodPrimes (pCur + 1, pCur :: acc, limit)
                  else collectGoodPrimes (pCur + 1, acc, limit)
                val primesW1 = Vector.fromList (collectGoodPrimes (2, [], Int.max (16, b1 + 8)))
                val tpCache : RatPoly.t vector vector option array = Array.array (Vector.length primesW1, NONE)
                fun getTpCF (idx : int) : RatPoly.t vector vector =
                  case Array.sub (tpCache, idx) of
                    SOME m => m
                  | NONE =>
                      let
                        val pInt = Vector.sub (primesW1, idx)
                        val tpCols = List.map (fn f =>
                          let val big = ensureCoefs (f, pInt * b1)
                          in applyHeckeIntegralToVec (n, 1, g, chi, cf, big, pInt, b1) end) allCusp
                        val m = Option.valOf (MatCtx.inverseImage ctx (cuspMat, matFromColPolys (tpCols, b1 + 1)))
                      in
                        Array.update (tpCache, idx, SOME m);
                        m
                      end
                val newCoords : RatPoly.t vector vector =
                  if #isRat cf then
                    let
                      fun toRat m = RatMat.fromRows (Vector.map (Vector.map (fn q => RatPoly.coeff (q, 0))) m)
                      fun fromRat m =
                        Vector.tabulate (RatMat.rows m, fn r =>
                          Vector.tabulate (RatMat.cols m, fn c => RatPoly.const (RatMat.sub (m, r, c))))
                      val oldBasisR = toRat oldBasis
                      val negOldR = RatMat.scale (Rational.fromInt ~1, oldBasisR)
                      fun concatR (a, b) =
                        RatMat.fromRows (Vector.tabulate (RatMat.rows a, fn r =>
                          Vector.tabulate (RatMat.cols a + RatMat.cols b, fn c =>
                            if c < RatMat.cols a then RatMat.sub (a, r, c)
                            else RatMat.sub (b, r, c - RatMat.cols a))))
                      fun interDimR wMat = RatMat.cols (RatMat.ker (concatR (wMat, negOldR)))
                      fun evalPolyR (poly : RatPoly.t, m : RatMat.t) : RatMat.t =
                        let
                          val sz = RatMat.rows m
                          val deg = RatPoly.degree poly
                          val idM = RatMat.identity sz
                          fun go (i, acc) =
                            if i < 0 then acc
                            else go (i - 1, RatMat.add (RatMat.mul (acc, m), RatMat.scale (RatPoly.coeff (poly, i), idM)))
                        in
                          if deg < 0 then RatMat.scale (Rational.zero, idM) else go (deg, RatMat.scale (Rational.zero, idM))
                        end
                      fun decomposeR (wMat : RatMat.t, opIdx : int) : RatMat.t list =
                        let
                          val r = RatMat.cols wMat
                          val iDim = if r = 0 then 0 else interDimR wMat
                        in
                          if r = 0 orelse iDim = r then []
                          else if iDim = 0 then [wMat]
                          else if opIdx < Vector.length primesW1 then
                            let
                              val mOp = toRat (getTpCF opIdx)
                              val mW = Option.valOf (RatMat.inverseImage (wMat, RatMat.mul (mOp, wMat)))
                              val (_, facs) = PolyFactor.factorRatPoly (RatMat.charPoly mW)
                            in
                              case facs of
                                [(_, _)] => decomposeR (wMat, opIdx + 1)
                              | _ =>
                                  List.concat (List.map (fn (gi, ei) =>
                                    let
                                      val kerM = RatMat.ker (evalPolyR (RatPoly.pow (gi, ei), mW))
                                      val wSub = RatMat.mul (wMat, kerM)
                                    in
                                      decomposeR (wSub, opIdx + 1)
                                    end) facs)
                            end
                          else
                            let
                              val nOps = Int.min (6, Vector.length primesW1)
                              fun tryC c =
                                if c > 20 then []
                                else
                                  let
                                    val mCombo = List.foldl (fn (i, acc) =>
                                      let val wt = Rational.fromInt ((c + 1) * (i + 1) + (if i mod 2 = 0 then 1 else ~1))
                                      in RatMat.add (acc, RatMat.scale (wt, toRat (getTpCF i))) end)
                                      (RatMat.scale (Rational.zero, RatMat.identity dAll)) (List.tabulate (nOps, fn i => i))
                                    val mW = Option.valOf (RatMat.inverseImage (wMat, RatMat.mul (mCombo, wMat)))
                                    val (_, facs) = PolyFactor.factorRatPoly (RatMat.charPoly mW)
                                  in
                                    case facs of
                                      [(_, _)] => tryC (c + 1)
                                    | _ =>
                                        List.concat (List.map (fn (gi, ei) =>
                                          let
                                            val kerM = RatMat.ker (evalPolyR (RatPoly.pow (gi, ei), mW))
                                          in
                                            decomposeR (RatMat.mul (wMat, kerM), opIdx)
                                          end) facs)
                                  end
                            in
                              tryC 1
                            end
                        end
                      val parts = decomposeR (RatMat.identity dAll, 0)
                      val cols = List.concat (List.map (fn m =>
                        List.tabulate (RatMat.cols m, fn c =>
                          Vector.tabulate (dAll, fn r => RatMat.sub (m, r, c)))) parts)
                    in
                      if List.null cols then Vector.tabulate (dAll, fn _ => Vector.fromList [])
                      else fromRat (ratMatFromColVecs (cols, dAll))
                    end
                  else
                    let
                      val nf = Nf.init {poly = #poly cf, prec = 64, partialMaxOrder = false}
                      val nfCtx = Nf.fieldCtx nf
                      val nfRing = #ring nfCtx
                      fun toNfMat m = Vector.map (Vector.map (fn rp => Nf.algToBasis (nf, rp))) m
                      fun fromNfMat m = Vector.map (Vector.map (fn e => Nf.basisToAlg (nf, e))) m
                      val negOld = Vector.map (Vector.map (#neg ring)) oldBasis
                      fun concatCF (a, b) = Vector.tabulate (Vector.length a, fn i => Vector.concat [Vector.sub (a, i), Vector.sub (b, i)])
                      fun ncolsCF m = if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
                      fun interDimCF wMat = ncolsCF (MatCtx.ker ctx (concatCF (wMat, negOld)))
                      fun evalPolyNf (poly, m) =
                        let
                          val sz = Vector.length m
                          val deg = PolyCtx.degree poly
                          val idM = Vector.tabulate (sz, fn i =>
                            Vector.tabulate (sz, fn j => if i = j then #one nfRing else #zero nfRing))
                          val zeroM = Vector.tabulate (sz, fn _ => Vector.tabulate (sz, fn _ => #zero nfRing))
                          fun go (i, acc) =
                            if i < 0 then acc
                            else
                              let
                                val c = Vector.sub (poly, i)
                                val prod = MatCtx.mul nfRing (acc, m)
                                val next = Vector.tabulate (sz, fn r =>
                                  Vector.tabulate (sz, fn col =>
                                    #add nfRing (Vector.sub (Vector.sub (prod, r), col),
                                                 #mul nfRing (c, Vector.sub (Vector.sub (idM, r), col)))))
                              in
                                go (i - 1, next)
                              end
                        in
                          if deg < 0 then zeroM else go (deg, zeroM)
                        end
                      fun decomposeCF (wMat : RatPoly.t vector vector, opIdx : int) : RatPoly.t vector vector list =
                        let
                          val r = ncolsCF wMat
                          val iDim = if r = 0 then 0 else interDimCF wMat
                        in
                          if r = 0 orelse iDim = r then []
                          else if iDim = 0 then [wMat]
                          else if opIdx < Vector.length primesW1 then
                            let
                              val mOp = getTpCF opIdx
                              val mW = Option.valOf (MatCtx.inverseImage ctx (wMat, polyMatMul (ctx, mOp, wMat)))
                              val mWNf = toNfMat mW
                              val cp = MatCtx.charPoly nfCtx mWNf
                              val (_, facs) = Nf.factorPoly (nf, cp)
                            in
                              case facs of
                                [(_, _)] => decomposeCF (wMat, opIdx + 1)
                              | _ =>
                                  List.concat (List.map (fn (gi, ei) =>
                                    let
                                      fun powP (0, acc) = acc
                                        | powP (e, acc) = powP (e - 1, PolyCtx.mul nfRing (acc, gi))
                                      val geExact = powP (ei, Vector.fromList [#one nfRing])
                                      val kerNf = MatCtx.ker nfCtx (evalPolyNf (geExact, mWNf))
                                      val wSub = polyMatMul (ctx, wMat, fromNfMat kerNf)
                                    in
                                      decomposeCF (wSub, opIdx + 1)
                                    end) facs)
                            end
                          else []
                        end
                      val idMatCF = Vector.tabulate (dAll, fn i =>
                        Vector.tabulate (dAll, fn j => if i = j then RatPoly.one else RatPoly.zero))
                      val parts = decomposeCF (idMatCF, 0)
                      val cols = List.concat (List.map (fn m =>
                        List.tabulate (ncolsCF m, fn c =>
                          Vector.tabulate (dAll, fn r => Vector.sub (Vector.sub (m, r), c)))) parts)
                    in
                      if List.null cols then Vector.tabulate (dAll, fn _ => Vector.fromList [])
                      else matFromColPolys (cols, dAll)
                    end
                val nc = if Vector.length newCoords = 0 then 0 else Vector.length (Vector.sub (newCoords, 0))
                val cuspArr = Vector.fromList allCusp
              in
                List.tabulate (nc, fn col =>
                  let
                    val cs = Vector.tabulate (dAll, fn row => Vector.sub (Vector.sub (newCoords, row), col))
                    fun gen (maxN : int) : RatPoly.t vector =
                      let
                        val subVecs = Vector.tabulate (dAll, fn i =>
                          if #isZero ring (Vector.sub (cs, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (cuspArr, i), maxN))
                      in
                        Vector.tabulate (maxN + 1, fn r =>
                          let
                            fun sumI (i, acc) =
                              if i >= dAll then acc
                              else
                                let val ci = Vector.sub (cs, i)
                                in
                                  if #isZero ring ci then sumI (i + 1, acc)
                                  else sumI (i + 1, #add ring (acc, mulF (ci, Vector.sub (Vector.sub (subVecs, i), r))))
                                end
                          in
                            sumI (0, RatPoly.zero)
                          end)
                      end
                  in
                    makeForm (p, #poly cf, "NewW1(" ^ Int.toString n ^ ")#" ^ Int.toString (col + 1), NONE, gen)
                  end)
              end
          end
      val newForms =
        if kind = NewCuspidal orelse kind = DihedralWeight1 then computeNewW1 ()
        else []
      val dihedralForms =
        if kind <> DihedralWeight1 orelse List.null newForms then []
        else
          (* Filter eigenBasis orbits (NOT unsplit basis) whose T_p vanishes at inert primes *)
          let
            val divsN = FactorInt.divisors (IntInf.fromInt n)
            val candDiscs =
              List.mapPartial (fn dInf =>
                let val d = IntInf.abs dInf
                in
                  if d <= i2 then NONE
                  else if ArithFn.isFundamental d then SOME d
                  else if ArithFn.isFundamental (IntInf.~ d) then SOME (IntInf.~ d)
                  else NONE
                end) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i)))
            val candNeg =
              List.mapPartial (fn dInf =>
                let val d = IntInf.~ (IntInf.abs dInf)
                in if IntInf.<= (d, IntInf.~ i3) andalso ArithFn.isFundamental d then SOME d else NONE
                end) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i)))
            val allDiscs = candDiscs @ candNeg
            val bChk = sturmBoundRaw (n, Rational.one) + 20
            val spNew = Space {
              params = p,
              kind = NewCuspidal,
              dimVal = List.length newForms,
              basisForms = newForms,
              newForms = newForms,
              oldParts = oldParts,
              eisForms = []
            }
            val orbits = #orbits (splitSpaceInternal (spNew, NONE))
          in
            List.concat (List.mapPartial (fn (eigF, _, wSubForms) =>
              let
                val vs = ensureCoefs (eigF, bChk)
                val isDih = List.exists (fn d =>
                  let
                    fun ok m =
                      if m > bChk then true
                      else if gcdInt (m, n) = 1 andalso Prime.isPrime (IntInf.fromInt m) andalso
                              ArithFn.kronecker (d, IntInf.fromInt m) = ~1 then
                        RatPoly.isZero (Vector.sub (vs, m)) andalso ok (m + 1)
                      else ok (m + 1)
                  in
                    ok 1
                  end) allDiscs
              in
                if isDih then SOME wSubForms else NONE
              end) orbits)
          end
      val basisForms =
        case kind of
          NewCuspidal => newForms
        | OldCuspidal => oldForms
        | Cuspidal => allCusp
        | Eisenstein => eisForms
        | FullSpace => eisForms @ allCusp
        | DihedralWeight1 => dihedralForms
    in
      Space {
        params = p,
        kind = kind,
        dimVal = List.length basisForms,
        basisForms = basisForms,
        newForms = newForms,
        oldParts = oldParts,
        eisForms = eisForms
      }
    end

  and buildHalfIntegralSpace (p : params, kind : subspace_kind) : space =
    if kind = NewCuspidal orelse kind = OldCuspidal orelse kind = DihedralWeight1 then
      MathError.raiseError (MathError.Unsupported, "ModForm.init",
        "NewCuspidal/OldCuspidal/DihedralWeight1 not defined for half-integral weight")
    else
      let
        val n = #level p
        val w = #weight p
        val (g, chi) = #nebentypus p
        val cf = charFieldOf (g, chi)
        val ctx = cfFieldCtx cf
        val k2 = twoWeight w
        val m = (k2 - 1) div 2
      in
        if m = 0 then
          (* k = 1/2: Serre-Stark *)
          let
            val m4 = n div 4
            val divsM = FactorInt.divisors (IntInf.fromInt m4)
            val th0 = theta NONE
            val forms =
              List.concat (List.tabulate (Vector.length divsM, fn i =>
                let
                  val t = IntInf.toInt (Vector.sub (divsM, i))
                  val rem = m4 div t
                  val remDivs = FactorInt.divisors (IntInf.fromInt rem)
                  val xt = kroneckerChar (IntInf.fromInt t, n)
                in
                  List.concat (List.tabulate (Vector.length remDivs, fn j =>
                    let val r = IntInf.toInt (Vector.sub (remDivs, j))
                    in
                      if rem mod (r * r) = 0 then
                        let val prims = allPrimitiveChars r
                        in
                          List.mapPartial (fn (gr, cr) =>
                            let
                              val indR = ZnStar.charInduce (gr, cr, IntInf.fromInt n)
                              val prodC = mulChars (n, indR, xt)
                            in
                              if charsEqual (prodC, (g, chi)) then
                                let
                                  val thForm = if r = 1 then th0 else theta (SOME (gr, cr))
                                  val bForm = bd (thForm, t)
                                  val (_, bfp) = params bForm
                                in
                                  SOME (makeForm (p, bfp, describe bForm, NONE, fn mx => ensureCoefs (bForm, mx)))
                                end
                              else NONE
                            end) prims
                        end
                      else []
                    end))
                end))
            val outForms = if kind = Cuspidal then [] else forms
          in
            Space {params = p, kind = kind, dimVal = List.length outForms, basisForms = outForms,
                   newForms = [], oldParts = [], eisForms = outForms}
          end
        else
          (* k = m + 1/2 >= 3/2 *)
          let
            val (dCusp, dEis) = dimHalfGE32 (n, w, g, chi)
            val dFull = dCusp + dEis
            val bSturm = Int.max (dFull + 6, sturmBoundRaw (n, w) + 4)
            val m4 = n div 4
            val divsM4 = FactorInt.divisors (IntInf.fromInt m4)
            val th0 = theta NONE
            val m4Char = kroneckerChar (IntInf.~ i4, n)
            (* Span M_k(N, chi) via B_d(theta) * M_m(N, ch_need) + B_d(eh(k)) + T_{p^2} *)
            fun buildFullCandidates () =
              let
                val fromTheta =
                  List.concat (List.tabulate (Vector.length divsM4, fn i =>
                    let
                      val d = IntInf.toInt (Vector.sub (divsM4, i))
                      val thD = bd (th0, d)
                      val chD = kroneckerChar (IntInf.fromInt d, n)
                      val chNeed0 = mulChars (n, (g, chi), invChar chD)
                      val chNeed = if m mod 2 = 1 then mulChars (n, chNeed0, m4Char) else chNeed0
                      val Space spM = buildSpace ({level = n, weight = Rational.fromInt m, nebentypus = chNeed}, FullSpace)
                    in
                      List.map (fn fm => mul (thD, fm)) (#basisForms spM)
                    end))
                val fromEh =
                  if m >= 2 andalso ZnStar.charConductor (g, chi) = i1 then
                    let val hK = eh w
                    in
                      List.mapPartial (fn dInf =>
                        let val d = IntInf.toInt dInf
                        in
                          if IntInf.mod (IntInf.fromInt m4, IntInf.* (dInf, dInf)) = i0 andalso
                             charsEqual (kroneckerChar (dInf, n), (g, chi)) then
                            SOME (bd (hK, d))
                          else NONE
                        end) (List.tabulate (Vector.length divsM4, fn i => Vector.sub (divsM4, i)))
                    end
                  else []
                val initCands = fromTheta @ fromEh
                fun addHeckeCands (cur : (form * RatPoly.t vector) list, pInt : int) =
                  if List.length cur >= dFull orelse pInt > 19 then cur
                  else if not (Prime.isPrime (IntInf.fromInt pInt)) then addHeckeCands (cur, pInt + 1)
                  else
                    let
                      val extra = List.map (fn (f, _) =>
                        let
                          val fH = makeForm (p, #poly cf, "T_" ^ Int.toString (pInt * pInt) ^ "(" ^ describe f ^ ")", NONE,
                                     fn mx => applyHeckeHalfToVec (n, m, g, chi, cf, fn r => ensureCoefs (f, r), pInt * pInt, mx))
                        in
                          (fH, ensureCoefs (fH, bSturm))
                        end) cur
                      val next = incrementalPivotFilter (ctx, cur @ extra, dFull)
                    in
                      addHeckeCands (next, pInt + 1)
                    end
                val initWithVecs = List.map (fn f => (f, ensureCoefs (f, bSturm))) initCands
                val baseFiltered = incrementalPivotFilter (ctx, initWithVecs, dFull)
                val fullFiltered = addHeckeCands (baseFiltered, 2)
              in
                List.map #1 fullFiltered
              end
            val fullForms = buildFullCandidates ()
          in
            if kind = FullSpace then
              Space {params = p, kind = FullSpace, dimVal = List.length fullForms, basisForms = fullForms,
                     newForms = [], oldParts = [], eisForms = []}
            else
              (* Extract Cuspidal via f * theta in S_{m+1} (and f * theta(4z) in S_{m+1} when 16 | N) *)
              let
                val chiProd = if (m + 1) mod 2 = 0 then (g, chi) else mulChars (n, (g, chi), m4Char)
                val Space spCusp = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd}, m + 1, Cuspidal)
                val Space spEis = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd}, m + 1, Eisenstein)
                val bNext = sturmBoundRaw (n, Rational.fromInt (m + 1)) + 2
                val cuspCols = List.map (fn f => ensureCoefs (f, bNext)) (#basisForms spCusp)
                val eisCols = List.map (fn f => ensureCoefs (f, bNext)) (#basisForms spEis)
                val allCols = cuspCols @ eisCols
                val dCNext = List.length cuspCols
                val dENext = List.length eisCols
                val mMat = matFromColPolys (allCols, bNext + 1)
                fun eisCoordsOf gForm =
                  let
                    val rhs = matFromColPolys ([ensureCoefs (gForm, bNext)], bNext + 1)
                  in
                    case MatCtx.inverseImage ctx (mMat, rhs) of
                      NONE => Vector.tabulate (dENext, fn _ => RatPoly.zero)
                    | SOME sol => Vector.tabulate (dENext, fn r => Vector.sub (Vector.sub (sol, dCNext + r), 0))
                  end
                val th4 = bd (th0, 4)
                val needTh4 = (n mod 16 = 0)
                val eqCols = List.map (fn f =>
                  let
                    val c1 = eisCoordsOf (mul (f, th0))
                  in
                    if not needTh4 then c1
                    else
                      let val c2 = eisCoordsOf (mul (f, th4))
                      in Vector.concat [c1, c2] end
                  end) fullForms
                val nEqRows = if needTh4 then 2 * dENext else dENext
                val eqMat = matFromColPolys (eqCols, nEqRows)
                val kerMat = MatCtx.ker ctx eqMat
                val dKer = if Vector.length kerMat = 0 then 0 else Vector.length (Vector.sub (kerMat, 0))
                val fullVec = Vector.fromList fullForms
                val nFull = Vector.length fullVec
                val cuspForms = List.tabulate (dKer, fn col =>
                  let
                    val cs = Vector.tabulate (nFull, fn row => Vector.sub (Vector.sub (kerMat, row), col))
                    fun gen (maxOut : int) : RatPoly.t vector =
                      let
                        val subVs = Vector.tabulate (nFull, fn i =>
                          if #isZero (#ring ctx) (Vector.sub (cs, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (fullVec, i), maxOut))
                      in
                        Vector.tabulate (maxOut + 1, fn rIdx =>
                          List.foldl (fn (i, acc) =>
                            let val ci = Vector.sub (cs, i)
                            in
                              if #isZero (#ring ctx) ci then acc
                              else #add (#ring ctx) (acc, #mul (#ring ctx) (ci, Vector.sub (Vector.sub (subVs, i), rIdx)))
                            end) RatPoly.zero (List.tabulate (nFull, fn i => i)))
                      end
                  in
                    makeForm (p, #poly cf, "CuspidalHalf#" ^ Int.toString (col + 1), NONE, gen)
                  end)
              in
                if kind = Cuspidal then
                  Space {params = p, kind = Cuspidal, dimVal = List.length cuspForms, basisForms = cuspForms,
                         newForms = [], oldParts = [], eisForms = []}
                else
                  (* Eisenstein complement *)
                  let
                    val fullMat = matFromColPolys (List.map (fn f => ensureCoefs (f, bSturm)) fullForms, bSturm + 1)
                    val cuspMat = matFromColPolys (List.map (fn f => ensureCoefs (f, bSturm)) cuspForms, bSturm + 1)
                    val cuspCands = List.map (fn f => (f, ensureCoefs (f, bSturm))) cuspForms
                    val fullCands = List.map (fn f => (f, ensureCoefs (f, bSturm))) fullForms
                    (* Filter fullForms that extend cuspForms *)
                    val _ = (fullMat, cuspMat)
                    val extended = incrementalPivotFilter (ctx, cuspCands @ fullCands, List.length fullForms)
                    val eisList = List.drop (List.map #1 extended, List.length cuspForms)
                  in
                    Space {params = p, kind = Eisenstein, dimVal = List.length eisList, basisForms = eisList,
                           newForms = [], oldParts = [], eisForms = eisList}
                  end
              end
          end
      end

  (* ---- Eigenform decomposition (`eigenBasis`, `split`, `fields`, `embed`) ---- *)

  and splitSpaceInternal (Space s, dimBoundOpt : int option)
        : {forms : form list, fields : IntPoly.t list, orbits : (form * IntPoly.t * form list) list} =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val cf = charFieldOf (g, chi)
      val d = #dimVal s
      val bs = #basisForms s
    in
      if d = 0 then {forms = [], fields = [], orbits = []}
      else if #isRat cf then
        (* Exact Q-splitting via RatMat + PolyFactor.factorRatPoly + Nf.polRedBest *)
        let
          val bSturm = Int.max (d + 4, sturmBoundRaw (n, w) + 2)
          val bsArr = Vector.fromList bs
          val bCoefs = Vector.map (fn f => Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bSturm))) bsArr
          val bMat = ratMatFromColVecs (Vector.foldr (op ::) [] bCoefs, bSturm + 1)
          fun evalPolyAtMat (poly : RatPoly.t, m : RatMat.t) : RatMat.t =
            let
              val sz = RatMat.rows m
              val deg = RatPoly.degree poly
              val idM = RatMat.identity sz
              val zeroM = RatMat.scale (Rational.zero, idM)
              fun go (i, acc) =
                if i < 0 then acc
                else
                  let
                    val c = RatPoly.coeff (poly, i)
                    val next = RatMat.add (RatMat.mul (acc, m), RatMat.scale (c, idM))
                  in
                    go (i - 1, next)
                  end
            in
              if deg < 0 then zeroM else go (deg, zeroM)
            end
          fun matForOp (opIdx : int) : RatMat.t =
            if isIntegralWeight w then
              heckeMat (Space s, opIdx)
            else
              heckeMat (Space s, opIdx * opIdx)
          fun collectPrimes (cur, limit) =
            if cur > limit then []
            else if Prime.isPrime (IntInf.fromInt cur) then cur :: collectPrimes (cur + 1, limit)
            else collectPrimes (cur + 1, limit)
          val candVec =
            let
              val ps = collectPrimes (2, Int.max (31, bSturm + 10))
              val allNs = List.tabulate (Int.max (10, bSturm), fn i => i + 2)
            in
              Vector.fromList (ps @ List.filter (fn m => not (Prime.isPrime (IntInf.fromInt m))) allNs)
            end
          val opCache : RatMat.t option array = Array.array (Vector.length candVec, NONE)
          fun getOpMat (idx : int) : RatMat.t =
            case Array.sub (opCache, idx) of
              SOME m => m
            | NONE =>
                let val m = matForOp (Vector.sub (candVec, idx))
                in Array.update (opCache, idx, SOME m); m end
          fun subFormsOf (wBasis : RatMat.t) : form list =
            List.tabulate (RatMat.cols wBasis, fn j =>
              linear (bs, List.tabulate (d, fn i => RatMat.sub (wBasis, i, j))))
          fun buildEigenformOnOrbit (wBasis : RatMat.t, mW : RatMat.t, irredPoly : RatPoly.t)
                : form * IntPoly.t * form list =
            let
              val r = RatMat.cols wBasis
              val wSubForms = subFormsOf wBasis
            in
              if r = 1 then
                let
                  val root = Rational./ (Rational.~ (RatPoly.coeff (irredPoly, 0)), RatPoly.lead irredPoly)
                  val col0 = Vector.tabulate (d, fn i => RatMat.sub (wBasis, i, 0))
                  val rawF = linear (bs, Vector.foldr (op ::) [] col0)
                  val v = ensureCoefs (rawF, bSturm)
                  fun findNz i =
                    if i > bSturm then Rational.one
                    else
                      let val ci = RatPoly.coeff (Vector.sub (v, i), 0)
                      in if not (Rational.isZero ci) then ci else findNz (i + 1) end
                  val normC =
                    let val c1 = RatPoly.coeff (Vector.sub (v, 1), 0)
                    in if not (Rational.isZero c1) then Rational.inv c1 else Rational.inv (findNz 0) end
                  val fNorm = linear (bs, List.map (fn x => Rational.* (normC, x)) (Vector.foldr (op ::) [] col0))
                  val _ = root
                  val fp = IntPoly.x
                in
                  (makeForm (p, fp, "Eigen(" ^ Int.toString n ^ ")", NONE,
                             fn mx => ensureCoefs (fNorm, mx)), fp, wSubForms)
                end
              else
                let
                  val (intCp, _) = RatPoly.clearDenom irredPoly
                  val intPrim = IntPoly.primitivePart intCp
                  val (redPol, revMap) = Nf.polRedBest intPrim
                  val redRPol = RatPoly.fromIntPoly redPol
                  val kCtx = ratPolyFieldCtx redRPol
                  val mulK = #mul (#ring kCtx)
                  val subK = #sub (#ring kCtx)
                  val mWPoly = Vector.tabulate (r, fn i =>
                    Vector.tabulate (r, fn j =>
                      let val v = RatPoly.const (RatMat.sub (mW, i, j))
                      in if i = j then subK (v, revMap) else v end))
                  val kerK = MatCtx.ker kCtx mWPoly
                  val uVec = Vector.tabulate (r, fn i => Vector.sub (Vector.sub (kerK, i), 0))
                  val cCoords = Vector.tabulate (d, fn i =>
                    List.foldl (fn (j, acc) =>
                      #add (#ring kCtx) (acc, RatPoly.scale (RatMat.sub (wBasis, i, j), Vector.sub (uVec, j))))
                      RatPoly.zero (List.tabulate (r, fn j => j)))
                  fun evalAtR (idx : int) : RatPoly.t =
                    List.foldl (fn (i, acc) =>
                      let val ci = Vector.sub (cCoords, i)
                      in
                        if RatPoly.isZero ci then acc
                        else #add (#ring kCtx) (acc, RatPoly.scale (Vector.sub (Vector.sub (bCoefs, i), idx), ci))
                      end) RatPoly.zero (List.tabulate (d, fn i => i))
                  fun findNorm () =
                    let val a1 = evalAtR 1
                    in
                      if not (RatPoly.isZero a1) then #inv kCtx a1
                      else
                        let
                          fun go idx =
                            if idx > bSturm then RatPoly.one
                            else
                              let val ai = evalAtR idx
                              in if not (RatPoly.isZero ai) then #inv kCtx ai else go (idx + 1) end
                        in
                          go 0
                        end
                    end
                  val normFactor = findNorm ()
                  val cNorm = Vector.map (fn x => mulK (normFactor, x)) cCoords
                  fun gen (maxOut : int) : RatPoly.t vector =
                    let
                      val bsCoefs = Vector.map (fn bi => ensureCoefs (bi, maxOut)) bsArr
                    in
                      Vector.tabulate (maxOut + 1, fn idx =>
                        List.foldl (fn (i, acc) =>
                          let
                            val ci = Vector.sub (cNorm, i)
                            val bi = RatPoly.coeff (Vector.sub (Vector.sub (bsCoefs, i), idx), 0)
                          in
                            if RatPoly.isZero ci orelse Rational.isZero bi then acc
                            else #add (#ring kCtx) (acc, RatPoly.scale (bi, ci))
                          end) RatPoly.zero (List.tabulate (d, fn i => i)))
                    end
                in
                  (makeForm (p, redPol, "Eigen(" ^ Int.toString n ^ ", deg=" ^ Int.toString r ^ ")", NONE, gen),
                   redPol, wSubForms)
                end
            end
          fun splitWork (wBasis : RatMat.t, opIdx : int) : (form * IntPoly.t * form list) list =
            let
              val r = RatMat.cols wBasis
            in
              if r = 0 then []
              else if r = 1 then
                let
                  val m0 = getOpMat 0
                  val mW = Option.valOf (RatMat.inverseImage (wBasis, RatMat.mul (m0, wBasis)))
                in
                  [buildEigenformOnOrbit (wBasis, mW, RatMat.charPoly mW)]
                end
              else if opIdx < Vector.length candVec then
                let
                  val mOp = getOpMat opIdx
                  val mW = Option.valOf (RatMat.inverseImage (wBasis, RatMat.mul (mOp, wBasis)))
                  val cp = RatMat.charPoly mW
                  val (_, facs) = PolyFactor.factorRatPoly cp
                in
                  case facs of
                    [(g1, 1)] => [buildEigenformOnOrbit (wBasis, mW, g1)]
                  | [(_, _)] => splitWork (wBasis, opIdx + 1)
                  | _ =>
                      List.concat (List.map (fn (gi, ei) =>
                        let
                          val ge = RatPoly.pow (gi, ei)
                          val kerM = RatMat.ker (evalPolyAtMat (ge, mW))
                          val wSub = RatMat.mul (wBasis, kerM)
                        in
                          splitWork (wSub, opIdx + 1)
                        end) facs)
                end
              else
                let
                  val nOps = Int.min (8, Vector.length candVec)
                  fun tryCombo (c : int) : (form * IntPoly.t * form list) list =
                    if c > 40 then
                      List.tabulate (r, fn j =>
                        let
                          val col = Vector.tabulate (d, fn i => RatMat.sub (wBasis, i, j))
                          val f = linear (bs, Vector.foldr (op ::) [] col)
                        in
                          (f, IntPoly.x, [f])
                        end)
                    else
                      let
                        val mCombo = List.foldl (fn (i, acc) =>
                          let
                            val mi = getOpMat i
                            val wt = Rational.fromInt ((c + 1) * (i + 1) + (if i mod 2 = 0 then 1 else ~1))
                          in
                            RatMat.add (acc, RatMat.scale (wt, mi))
                          end) (RatMat.scale (Rational.zero, RatMat.identity d)) (List.tabulate (nOps, fn i => i))
                        val mW = Option.valOf (RatMat.inverseImage (wBasis, RatMat.mul (mCombo, wBasis)))
                        val cp = RatMat.charPoly mW
                        val (_, facs) = PolyFactor.factorRatPoly cp
                      in
                        case facs of
                          [(g1, 1)] => [buildEigenformOnOrbit (wBasis, mW, g1)]
                        | [(_, _)] => tryCombo (c + 1)
                        | _ =>
                            List.concat (List.map (fn (gi, ei) =>
                              let
                                val ge = RatPoly.pow (gi, ei)
                                val kerM = RatMat.ker (evalPolyAtMat (ge, mW))
                                val wSub = RatMat.mul (wBasis, kerM)
                              in
                                splitWork (wSub, opIdx)
                              end) facs)
                      end
                in
                  tryCombo 1
                end
            end
          val _ = bMat
          val allOrbits = splitWork (RatMat.identity d, 0)
          val filtered =
            case dimBoundOpt of
              NONE => allOrbits
            | SOME bdMax => List.filter (fn (_, fp, _) => IntPoly.degree fp <= bdMax) allOrbits
        in
          {forms = List.map #1 filtered, fields = List.map #2 filtered, orbits = filtered}
        end
      else
        (* Cyclotomic Q(chi) splitting via Nf.factorPoly + lazy Hecke ops + Cayley-Hamilton *)
        let
          val ctx = cfFieldCtx cf
          val ring = #ring ctx
          val nf = Nf.init {poly = #poly cf, prec = 64, partialMaxOrder = false}
          val nfCtx = Nf.fieldCtx nf
          val bSturm = Int.max (d + 4, sturmBoundRaw (n, w) + 2)
          val bsArr = Vector.fromList bs
          val bMat = matFromColPolys (List.map (fn f => ensureCoefs (f, bSturm)) bs, bSturm + 1)
          fun heckeMatCF m =
            let
              val tf = List.map (fn f => hecke (Space s, f, m)) bs
              val tMat = matFromColPolys (List.map (fn f => ensureCoefs (f, bSturm)) tf, bSturm + 1)
            in
              Option.valOf (MatCtx.inverseImage ctx (bMat, tMat))
            end
          fun toNfMat m =
            Vector.map (Vector.map (fn rp => Nf.algToBasis (nf, rp))) m
          fun fromNfMat m =
            Vector.map (Vector.map (fn e => Nf.basisToAlg (nf, e))) m
          fun evalPolyMat (poly : Nf.elt PolyCtx.poly, m : Nf.elt MatCtx.mat) : Nf.elt MatCtx.mat =
            let
              val sz = Vector.length m
              val deg = PolyCtx.degree poly
              val nfRing = #ring nfCtx
              val idM = Vector.tabulate (sz, fn i =>
                Vector.tabulate (sz, fn j => if i = j then #one nfRing else #zero nfRing))
              val zeroM = Vector.tabulate (sz, fn _ => Vector.tabulate (sz, fn _ => #zero nfRing))
              fun go (i, acc) =
                if i < 0 then acc
                else
                  let
                    val c = Vector.sub (poly, i)
                    val p = MatCtx.mul nfRing (acc, m)
                    val next = Vector.tabulate (sz, fn r =>
                      Vector.tabulate (sz, fn col =>
                        #add nfRing (Vector.sub (Vector.sub (p, r), col),
                                     #mul nfRing (c, Vector.sub (Vector.sub (idM, r), col)))))
                  in
                    go (i - 1, next)
                  end
            in
              if deg < 0 then zeroM else go (deg, zeroM)
            end
          fun collectPrimes (cur, limit) =
            if cur > limit then []
            else if Prime.isPrime (IntInf.fromInt cur) then cur :: collectPrimes (cur + 1, limit)
            else collectPrimes (cur + 1, limit)
          val psVec = Vector.fromList (collectPrimes (2, Int.max (47, bSturm + 20)))
          val opCacheCF : RatPoly.t vector vector option array = Array.array (Vector.length psVec, NONE)
          fun getOpMatCF (idx : int) : RatPoly.t vector vector =
            case Array.sub (opCacheCF, idx) of
              SOME m => m
            | NONE =>
                let
                  val pInt = Vector.sub (psVec, idx)
                  val m = heckeMatCF (if isIntegralWeight w then pInt else pInt * pInt)
                in
                  Array.update (opCacheCF, idx, SOME m);
                  m
                end
          fun ncolsCF m = if Vector.length m = 0 then 0 else Vector.length (Vector.sub (m, 0))
          fun subFormsCF (wBasis : RatPoly.t vector vector) : form list =
            let val nc = ncolsCF wBasis
            in
              List.tabulate (nc, fn j =>
                linearCF (cf, p, bs, List.tabulate (d, fn i => Vector.sub (Vector.sub (wBasis, i), j))))
            end
          fun buildOrbitCF (wBasis : RatPoly.t vector vector, mW : RatPoly.t vector vector,
                            irredFac : Nf.elt PolyCtx.poly) : form * IntPoly.t * form list =
            let
              val r = Vector.length mW
              val degRel = PolyCtx.degree irredFac
              val wSubForms = subFormsCF wBasis
            in
              if degRel = 1 then
                let
                  val nfRing = #ring nfCtx
                  val c0 = Nf.basisToAlg (nf, #neg nfRing (Vector.sub (irredFac, 0)))
                  val c1Inv = #inv ctx (Nf.basisToAlg (nf, Vector.sub (irredFac, 1)))
                  val rootCF = #mul ring (c0, c1Inv)
                  val mSub = Vector.tabulate (r, fn i =>
                    Vector.tabulate (r, fn j =>
                      let val v = Vector.sub (Vector.sub (mW, i), j)
                      in if i = j then #sub ring (v, rootCF) else v end))
                  val kerCF = MatCtx.ker ctx mSub
                  val uVec = Vector.tabulate (r, fn i => Vector.sub (Vector.sub (kerCF, i), 0))
                  val cCoords = Vector.tabulate (d, fn i =>
                    List.foldl (fn (j, acc) =>
                      #add ring (acc, #mul ring (Vector.sub (Vector.sub (wBasis, i), j), Vector.sub (uVec, j))))
                      RatPoly.zero (List.tabulate (r, fn j => j)))
                  fun evalAt idx =
                    List.foldl (fn (i, acc) =>
                      let val ci = Vector.sub (cCoords, i)
                      in
                        if #isZero ring ci then acc
                        else #add ring (acc, #mul ring (ci, Vector.sub (ensureCoefs (Vector.sub (bsArr, i), idx), idx)))
                      end) RatPoly.zero (List.tabulate (d, fn i => i))
                  fun findNorm () =
                    let val a1 = evalAt 1
                    in
                      if not (#isZero ring a1) then #inv ctx a1
                      else
                        let
                          fun go idx =
                            if idx > bSturm then RatPoly.one
                            else
                              let val ai = evalAt idx
                              in if not (#isZero ring ai) then #inv ctx ai else go (idx + 1) end
                        in
                          go 0
                        end
                    end
                  val normFac = findNorm ()
                  val cNorm = Vector.map (fn x => #mul ring (normFac, x)) cCoords
                  fun gen (maxOut : int) : RatPoly.t vector =
                    let val bsCoefs = Vector.map (fn bi => ensureCoefs (bi, maxOut)) bsArr
                    in
                      Vector.tabulate (maxOut + 1, fn idx =>
                        List.foldl (fn (i, acc) =>
                          let val ci = Vector.sub (cNorm, i)
                          in
                            if #isZero ring ci then acc
                            else #add ring (acc, #mul ring (ci, Vector.sub (Vector.sub (bsCoefs, i), idx)))
                          end) RatPoly.zero (List.tabulate (d, fn i => i)))
                    end
                in
                  (makeForm (p, #poly cf, "Eigen(" ^ Int.toString n ^ ")", NONE, gen), #poly cf, wSubForms)
                end
              else
                let
                  val phiChi = IntPoly.degree (#poly cf)
                  val dimAbs = r * phiChi
                  fun polyToQVec (vec : RatPoly.t vector) : Rational.t vector =
                    Vector.tabulate (dimAbs, fn idx =>
                      let
                        val j = idx div phiChi
                        val a = idx mod phiChi
                      in
                        RatPoly.coeff (Vector.sub (vec, j), a)
                      end)
                  fun mulByScalarQ (s : RatPoly.t) : RatMat.t =
                    ratMatFromColVecs (List.tabulate (dimAbs, fn idx =>
                      let
                        val j = idx div phiChi
                        val a = idx mod phiChi
                        val sa = #mul ring (s, RatPoly.pow (RatPoly.x, a))
                      in
                        Vector.tabulate (dimAbs, fn idx2 =>
                          if idx2 div phiChi = j then RatPoly.coeff (sa, idx2 mod phiChi)
                          else Rational.zero)
                      end), dimAbs)
                  val mWQ =
                    ratMatFromColVecs (List.tabulate (dimAbs, fn idx =>
                      let
                        val j = idx div phiChi
                        val a = idx mod phiChi
                        val ya = RatPoly.pow (RatPoly.x, a)
                        val col = Vector.tabulate (r, fn i =>
                          #mul ring (Vector.sub (Vector.sub (mW, i), j), ya))
                      in
                        polyToQVec col
                      end), dimAbs)
                  val mulY = mulByScalarQ RatPoly.x
                  fun findAbsGen (c : int) : RatMat.t * RatPoly.t * IntPoly.t =
                    let
                      val mCand = RatMat.add (mWQ, RatMat.scale (Rational.fromInt c, mulY))
                      val cp = RatMat.charPoly mCand
                    in
                      if PolyFactor.isIrreducibleRat cp then
                        let val (intP, _) = RatPoly.clearDenom cp
                        in (mCand, cp, IntPoly.primitivePart intP) end
                      else findAbsGen (c + 1)
                    end
                  val (mAbs, absCp, absPol) = findAbsGen 1
                  val (redPol, revMap) =
                    if dimAbs <= 8 then Nf.polRedBest absPol
                    else (absPol, RatPoly.x)
                  val redRPol = RatPoly.fromIntPoly redPol
                  val kCtx = ratPolyFieldCtx redRPol
                  val kRing = #ring kCtx
                  (* Cayley-Hamilton eigenvector uQ via g(mAbs) * e_k where g(z) = (monic(z) - monic(alpha))/(z - alpha) *)
                  val monicCp = RatPoly.scale (Rational.inv (RatPoly.lead absCp), absCp)
                  val bCoeffs =
                    let
                      val arr = Array.array (dimAbs, RatPoly.zero)
                      val () = Array.update (arr, dimAbs - 1, RatPoly.one)
                      fun fill s =
                        if s <= 0 then ()
                        else
                          let
                            val bs = Array.sub (arr, s)
                            val cs = RatPoly.const (RatPoly.coeff (monicCp, s))
                            val next = #add kRing (#mul kRing (revMap, bs), cs)
                          in
                            Array.update (arr, s - 1, next);
                            fill (s - 1)
                          end
                    in
                      fill (dimAbs - 1);
                      Array.vector arr
                    end
                  fun matVecQ (m : RatMat.t, v : Rational.t vector) : Rational.t vector =
                    Vector.tabulate (dimAbs, fn i =>
                      let
                        fun sumJ (j, acc) =
                          if j >= dimAbs then acc
                          else sumJ (j + 1, Rational.+ (acc, Rational.* (RatMat.sub (m, i, j), Vector.sub (v, j))))
                      in
                        sumJ (0, Rational.zero)
                      end)
                  fun findEigenvector colTry =
                    if colTry >= dimAbs then
                      MathError.raiseError (MathError.Singular, "ModForm.eigenBasis", "failed to find eigenvector")
                    else
                      let
                        val wArr = Array.array (dimAbs, Vector.fromList [])
                        val eK = Vector.tabulate (dimAbs, fn i => if i = colTry then Rational.one else Rational.zero)
                        val () = Array.update (wArr, 0, eK)
                        val () =
                          let
                            fun powS s =
                              if s >= dimAbs then ()
                              else (Array.update (wArr, s, matVecQ (mAbs, Array.sub (wArr, s - 1))); powS (s + 1))
                          in
                            powS 1
                          end
                        val uCand = Vector.tabulate (dimAbs, fn i =>
                          let
                            fun sumS (s, acc) =
                              if s >= dimAbs then acc
                              else
                                let val ws_i = Vector.sub (Array.sub (wArr, s), i)
                                in
                                  if Rational.isZero ws_i then sumS (s + 1, acc)
                                  else sumS (s + 1, #add kRing (acc, RatPoly.scale (ws_i, Vector.sub (bCoeffs, s))))
                                end
                          in
                            sumS (0, RatPoly.zero)
                          end)
                        fun isAllZero i =
                          if i >= dimAbs then true
                          else if #isZero kRing (Vector.sub (uCand, i)) then isAllZero (i + 1)
                          else false
                      in
                        if not (isAllZero 0) then uCand else findEigenvector (colTry + 1)
                      end
                  val uQ = findEigenvector 0
                  val (pivI, invPivU) =
                    let
                      fun findNz i =
                        if i >= dimAbs then (0, RatPoly.one)
                        else if not (#isZero kRing (Vector.sub (uQ, i))) then
                          (i, #inv kCtx (Vector.sub (uQ, i)))
                        else findNz (i + 1)
                    in
                      findNz 0
                    end
                  val mulYuPiv = List.foldl (fn (j, acc) =>
                    #add kRing (acc, RatPoly.scale (RatMat.sub (mulY, pivI, j), Vector.sub (uQ, j))))
                    RatPoly.zero (List.tabulate (dimAbs, fn j => j))
                  val zetaImg = #mul kRing (mulYuPiv, invPivU)
                  val zetaPows =
                    let
                      val arr = Array.array (phiChi, RatPoly.one)
                      fun fill a =
                        if a >= phiChi then ()
                        else (Array.update (arr, a, #mul kRing (Array.sub (arr, a - 1), zetaImg)); fill (a + 1))
                    in
                      if phiChi > 1 then fill 1 else ();
                      Array.vector arr
                    end
                  fun liftCF (rp : RatPoly.t) : RatPoly.t =
                    let
                      val deg = RatPoly.degree rp
                      fun sumA (a, acc) =
                        if a > deg then acc
                        else
                          let val ca = RatPoly.coeff (rp, a)
                          in
                            if Rational.isZero ca then sumA (a + 1, acc)
                            else sumA (a + 1, #add kRing (acc, RatPoly.scale (ca, Vector.sub (zetaPows, a))))
                          end
                    in
                      if deg < 0 then RatPoly.zero else sumA (0, RatPoly.zero)
                    end
                  val uW = Vector.tabulate (r, fn j =>
                    List.foldl (fn (a, acc) =>
                      let
                        val uja = Vector.sub (uQ, j * phiChi + a)
                        val za = Vector.sub (zetaPows, a)
                      in
                        #add kRing (acc, #mul kRing (uja, za))
                      end) RatPoly.zero (List.tabulate (phiChi, fn a => a)))
                  val cCoords = Vector.tabulate (d, fn i =>
                    List.foldl (fn (j, acc) =>
                      let val wij = liftCF (Vector.sub (Vector.sub (wBasis, i), j))
                      in #add kRing (acc, #mul kRing (wij, Vector.sub (uW, j))) end)
                      RatPoly.zero (List.tabulate (r, fn j => j)))
                  fun evalAt (idx : int) : RatPoly.t =
                    List.foldl (fn (i, acc) =>
                      let val ci = Vector.sub (cCoords, i)
                      in
                        if #isZero kRing ci then acc
                        else
                          let val bVi = liftCF (Vector.sub (ensureCoefs (Vector.sub (bsArr, i), idx), idx))
                          in #add kRing (acc, #mul kRing (ci, bVi)) end
                      end) RatPoly.zero (List.tabulate (d, fn i => i))
                  fun findNorm () =
                    let val a1 = evalAt 1
                    in
                      if not (#isZero kRing a1) then #inv kCtx a1
                      else
                        let
                          fun go idx =
                            if idx > bSturm then RatPoly.one
                            else
                              let val ai = evalAt idx
                              in if not (#isZero kRing ai) then #inv kCtx ai else go (idx + 1) end
                        in
                          go 0
                        end
                    end
                  val normFac = findNorm ()
                  val cNorm = Vector.map (fn x => #mul kRing (normFac, x)) cCoords
                  val cZeta = Vector.tabulate (d, fn i =>
                    let val ci = Vector.sub (cNorm, i)
                    in Vector.tabulate (phiChi, fn a => #mul kRing (ci, Vector.sub (zetaPows, a))) end)
                  fun gen (maxOut : int) : RatPoly.t vector =
                    let val bsCoefs = Vector.map (fn bi => ensureCoefs (bi, maxOut)) bsArr
                    in
                      Vector.tabulate (maxOut + 1, fn idx =>
                        List.foldl (fn (i, acc) =>
                          let
                            val ci = Vector.sub (cNorm, i)
                          in
                            if #isZero kRing ci then acc
                            else
                              let
                                val rp = Vector.sub (Vector.sub (bsCoefs, i), idx)
                                val degRp = RatPoly.degree rp
                                val czI = Vector.sub (cZeta, i)
                                fun sumA (a, accA) =
                                  if a > degRp then accA
                                  else
                                    let val ca = RatPoly.coeff (rp, a)
                                    in
                                      if Rational.isZero ca then sumA (a + 1, accA)
                                      else sumA (a + 1, #add kRing (accA, RatPoly.scale (ca, Vector.sub (czI, a))))
                                    end
                              in
                                if degRp < 0 then acc else sumA (0, acc)
                              end
                          end) RatPoly.zero (List.tabulate (d, fn i => i)))
                    end
                in
                  (makeForm (p, redPol, "Eigen(" ^ Int.toString n ^ ")", NONE, gen), redPol, wSubForms)
                end
            end
          fun splitWorkCF (wBasis : RatPoly.t vector vector, opIdx : int) : (form * IntPoly.t * form list) list =
            let
              val r = ncolsCF wBasis
              fun splitFactors (mWNf, facs, nextIdx) =
                List.concat (List.map (fn (gi, ei) =>
                  let
                    fun powPoly (0, acc) = acc
                      | powPoly (e, acc) = powPoly (e - 1, PolyCtx.mul (#ring nfCtx) (acc, gi))
                    val geExact = powPoly (ei, Vector.fromList [#one (#ring nfCtx)])
                    val kerNf = MatCtx.ker nfCtx (evalPolyMat (geExact, mWNf))
                    val kerCF = fromNfMat kerNf
                    val wSub = polyMatMul (ctx, wBasis, kerCF)
                  in
                    splitWorkCF (wSub, nextIdx)
                  end) facs)
              fun tryComboCF (c : int) : (form * IntPoly.t * form list) list =
                let
                  val nOps = Int.min (8, Vector.length psVec)
                in
                  if c > 40 then
                    List.map (fn f => (f, #poly cf, [f])) (subFormsCF wBasis)
                  else
                    let
                      val zeroM = Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => RatPoly.zero))
                      val mCombo = List.foldl (fn (i, acc) =>
                        let
                          val mi = getOpMatCF i
                          val wt = Rational.fromInt ((c + 1) * (i + 1) + (if i mod 2 = 0 then 1 else ~1))
                        in
                          Vector.tabulate (d, fn rIdx =>
                            Vector.tabulate (d, fn cIdx =>
                              #add ring (Vector.sub (Vector.sub (acc, rIdx), cIdx),
                                         RatPoly.scale (wt, Vector.sub (Vector.sub (mi, rIdx), cIdx)))))
                        end) zeroM (List.tabulate (nOps, fn i => i))
                      val mW = Option.valOf (MatCtx.inverseImage ctx (wBasis, polyMatMul (ctx, mCombo, wBasis)))
                      val mWNf = toNfMat mW
                      val cp = MatCtx.charPoly nfCtx mWNf
                      val (_, facs) = Nf.factorPoly (nf, cp)
                    in
                      case facs of
                        [(g1, 1)] => [buildOrbitCF (wBasis, mW, g1)]
                      | [(_, _)] => tryComboCF (c + 1)
                      | _ => splitFactors (mWNf, facs, opIdx)
                    end
                end
            in
              if r = 0 then []
              else if r = 1 then
                let
                  val m0 = getOpMatCF 0
                  val mW = Option.valOf (MatCtx.inverseImage ctx (wBasis, polyMatMul (ctx, m0, wBasis)))
                  val cp = MatCtx.charPoly nfCtx (toNfMat mW)
                in
                  [buildOrbitCF (wBasis, mW, cp)]
                end
              else if opIdx < Vector.length psVec then
                let
                  val mOp = getOpMatCF opIdx
                  val mW = Option.valOf (MatCtx.inverseImage ctx (wBasis, polyMatMul (ctx, mOp, wBasis)))
                  val mWNf = toNfMat mW
                  val cp = MatCtx.charPoly nfCtx mWNf
                  val (_, facs) = Nf.factorPoly (nf, cp)
                in
                  case facs of
                    [(g1, 1)] => [buildOrbitCF (wBasis, mW, g1)]
                  | [(_, _)] => splitWorkCF (wBasis, opIdx + 1)
                  | _ => splitFactors (mWNf, facs, opIdx + 1)
                end
              else
                tryComboCF 1
            end
          val idCF = Vector.tabulate (d, fn i =>
            Vector.tabulate (d, fn j => if i = j then RatPoly.one else RatPoly.zero))
          val allOrbits = splitWorkCF (idCF, 0)
          val filtered =
            case dimBoundOpt of
              NONE => allOrbits
            | SOME bdMax => List.filter (fn (_, fp, _) => IntPoly.degree fp <= bdMax) allOrbits
        in
          {forms = List.map #1 filtered, fields = List.map #2 filtered, orbits = filtered}
        end
    end

  fun dim (p0 : params, kind : subspace_kind) : int =
    let
      val p = normalizeParams ("ModForm.dim", p0)
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if not (checkParity p) then 0
      else if w = Rational.zero then
        let val isTriv = (ZnStar.charConductor (g, chi) = i1)
        in
          case kind of
            Eisenstein => if isTriv then 1 else 0
          | FullSpace => if isTriv then 1 else 0
          | _ => 0
        end
      else if isIntegralWeight w then
        let val k = IntInf.toInt (Rational.num w)
        in
          if k >= 2 then
            let
              val (dS, dE) = dimIntegralGE2 (n, k, g, chi)
            in
              case kind of
                Cuspidal => dS
              | Eisenstein => dE
              | FullSpace => dS + dE
              | NewCuspidal =>
                  let
                    val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
                    val divsN = FactorInt.divisors (IntInf.fromInt n)
                    fun loop (i, acc) =
                      if i >= Vector.length divsN then acc
                      else
                        let val m = IntInf.toInt (Vector.sub (divsN, i))
                        in
                          if m mod cond = 0 then
                            let
                              val (gM, cM) = restrictChar (g, chi, m)
                              val (dSM, _) = dimIntegralGE2 (m, k, gM, cM)
                            in
                              loop (i + 1, acc + betaMobius (n div m) * dSM)
                            end
                          else loop (i + 1, acc)
                        end
                  in
                    loop (0, 0)
                  end
              | OldCuspidal =>
                  dS - dim (p, NewCuspidal)
              | DihedralWeight1 =>
                  MathError.raiseError (MathError.Unsupported, "ModForm.dim",
                    "DihedralWeight1 applies only to weight 1")
            end
          else if kind = Eisenstein then
            dimEisenstein1 (n, g, chi)
          else
            (* Weight 1 cuspidal / full / new / old / dihedral *)
            let val Space sp = buildWeight1Space (p, kind)
            in #dimVal sp end
        end
      else
        (* Half-integral weight *)
        if kind = NewCuspidal orelse kind = OldCuspidal orelse kind = DihedralWeight1 then
          MathError.raiseError (MathError.Unsupported, "ModForm.dim",
            "NewCuspidal/OldCuspidal/DihedralWeight1 not defined for half-integral weight")
        else
          let
            val k2 = twoWeight w
          in
            if k2 = 1 then
              let val d = dimHalf12 (n, g, chi)
              in if kind = Cuspidal then 0 else d end
            else
              let val (dS, dE) = dimHalfGE32 (n, w, g, chi)
              in
                case kind of
                  Cuspidal => dS
                | Eisenstein => dE
                | FullSpace => dS + dE
                | _ => 0
              end
          end
    end

  fun sturm (p0 : params, kind : subspace_kind) : int =
    let
      val p = normalizeParams ("ModForm.sturm", p0)
      val d = dim (p, kind)
    in
      if d = 0 then 0
      else sturmBoundRaw (#level p, #weight p)
    end

  fun init (p : params, kind : subspace_kind) : space = buildSpace (p, kind)
  fun spaceOf (p : params, kind : subspace_kind) : space = buildSpace (p, kind)
  fun basis (Space s) : form list = #basisForms s

  fun eigenBasis (s : space) : form list =
    #forms (splitSpaceInternal (s, NONE))

  fun split (s : space, dimBoundOpt : int option) : {forms : form list, fields : IntPoly.t list} =
    let val res = splitSpaceInternal (s, dimBoundOpt)
    in {forms = #forms res, fields = #fields res} end

  fun fields (s : space) : IntPoly.t list =
    #fields (splitSpaceInternal (s, NONE))

  fun embed (prec : int) (f : form, embeddingIdxOpt : int option) : ComplexBall.t vector =
    let
      val (_, fp) = params f
      val deg = IntPoly.degree fp
      val rts =
        if deg <= 1 then
          let
            val r =
              if deg = 1 then
                Rational./ (Rational.~ (Rational.fromIntInf (IntPoly.coeff (fp, 0))),
                            Rational.fromIntInf (IntPoly.lead fp))
              else Rational.zero
          in
            [ComplexBall.fromRational prec r]
          end
        else
          let
            val pairs = PolyFactor.rootsComplex prec (RatPoly.fromIntPoly fp)
          in
            List.map #1 pairs
          end
      val v = Vector.fromList rts
    in
      case embeddingIdxOpt of
        NONE => v
      | SOME idx =>
          if idx < 0 orelse idx >= Vector.length v then
            MathError.raiseError (MathError.Domain, "ModForm.embed", "embedding index out of bounds")
          else Vector.fromList [Vector.sub (v, idx)]
    end

  (* ---- Numerical ComplexBall evaluation helper for Atkin-Lehner W_q ---- *)

  fun evalPolyAtComplex (prec : int, rp : RatPoly.t, root : ComplexBall.t) : ComplexBall.t =
    let
      val d = RatPoly.degree rp
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = ComplexBall.fromRational prec (RatPoly.coeff (rp, i))
          in go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, root), ci)) end
    in
      if d < 0 then ComplexBall.zero else go (d, ComplexBall.zero)
    end

  fun evalFormUpperHalf (prec : int, f : form, root : ComplexBall.t, tau : ComplexBall.t, nTerms : int)
        : ComplexBall.t =
    let
      val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall (RealConst.tau prec))
      val q = ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, tau))
      val cs = ensureCoefs (f, nTerms)
      fun go (i, acc) =
        if i < 0 then acc
        else
          let val ci = evalPolyAtComplex (prec, Vector.sub (cs, i), root)
          in go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, q), ci)) end
    in
      go (nTerms, ComplexBall.zero)
    end

  (* Canonical Atkin-Lehner matrix helpers:
     W_q^{(0)} = [[q*u, -v], [n, q]] when q < n (with u*q + v*(n/q) = 1),
     giving f |_k W_q^{(0)} = chi(q - n/q) * (f |_k W_q);
     and W_n = [[0, -1], [n, 0]] when q = n. *)
  fun atkinWq0 (n : int, q : int) : IntInf.int * IntInf.int * IntInf.int * IntInf.int * IntInf.int option =
    if q = n then
      (i0, IntInf.~ i1, IntInf.fromInt n, i0, NONE)
    else
      let
        val qInf = IntInf.fromInt q
        val nDivQ = IntInf.fromInt (n div q)
        val {u, v, ...} = FactorInt.gcdExt (qInf, nDivQ)
        (* Relates W_q^{(0)} = [[q*u, -v], [n, q]] to canonical Atkin-Li W_q = [[q*a, 1], [n*c, q]]
           (where q*a = 1 mod n/q): gamma = W_q^{-1} * W_q^{(0)} has bottom-right D with
           D = 1 mod n/q and D = -(n/q)^{-1} mod q, so chiDual(D) = chi_q(-n/q) = chi(dGamma). *)
        val dGamma = crtPair (IntInf.~ nDivQ, qInf, i1, nDivQ)
      in
        (IntInf.* (qInf, u), IntInf.~ v, IntInf.fromInt n, qInf, SOME dGamma)
      end

  fun evalChiComplex (prec : int, g : ZnStar.group, chi : ZnStar.dchar, x : IntInf.int, embA : int) : ComplexBall.t =
    let
      val m = ZnStar.modulus g
    in
      if FactorInt.gcd (x, m) <> i1 then ComplexBall.zero
      else
        let
          val r = ZnStar.charEvalRat (g, chi, x)
          val angle = RealBall.mul prec (RealConst.tau prec,
                        RealBall.fromRational prec (Rational.* (r, Rational.fromInt embA)))
        in
          ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall angle))
        end
    end

  fun atkinDualChar (n : int, q : int, g : ZnStar.group, chi : ZnStar.dchar) : ZnStar.group * ZnStar.dchar =
    if q = 1 then (g, chi)
    else if q = n then (g, ZnStar.charConj (g, chi))
    else
      let
        val qInf = IntInf.fromInt q
        val nDivQ = IntInf.fromInt (n div q)
        val gs = ZnStar.gens g
        val cyc = AbelianGroup.cyc (ZnStar.abelianGroup g)
        val exps = ListPair.map (fn (gen, ord) =>
          let
            val {u = genInvQ, ...} = FactorInt.gcdExt (gen, qInf)
            val y = crtPair (genInvQ, qInf, gen, nDivQ)
            val r = ZnStar.charEvalRat (g, chi, y)
            val eRat = Rational.* (r, Rational.fromIntInf ord)
          in
            IntInf.mod (Rational.num eRat, ord)
          end) (gs, cyc)
      in
        (g, ZnStar.charFromVec (g, exps))
      end

  fun atkinGaussSumQ (prec : int, n : int, q : int, g : ZnStar.group, chi : ZnStar.dchar, embA : int) : ComplexBall.t =
    let
      val gQ = ZnStar.init (IntInf.fromInt q)
      val gsQ = ZnStar.gens gQ
      val cycQ = AbelianGroup.cyc (ZnStar.abelianGroup gQ)
      val qInf = IntInf.fromInt q
      val nDivQ = IntInf.fromInt (n div q)
      val expsQ = ListPair.map (fn (gen, ord) =>
        let
          val y = crtPair (gen, qInf, i1, nDivQ)
          val r = ZnStar.charEvalRat (g, chi, y)
        in
          IntInf.mod (Rational.num (Rational.* (r, Rational.fromIntInf ord)), ord)
        end) (gsQ, cycQ)
      val chiQ = ZnStar.charFromVec (gQ, expsQ)
      val (gPrim, chiPrim) = ZnStar.charToPrimitive (gQ, chiQ)
      val condQ = IntInf.toInt (ZnStar.modulus gPrim)
    in
      if condQ = 1 then ComplexBall.one
      else
        let
          val twoPi = RealConst.tau prec
          val cQ = ComplexBall.fromInt condQ
          fun loop (x, acc) =
            if x >= condQ then acc
            else if gcdInt (x, condQ) <> 1 then loop (x + 1, acc)
            else
              let
                val cx = evalChiComplex (prec, gPrim, chiPrim, IntInf.fromInt x, embA)
                val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec (Rational.make (IntInf.fromInt x, IntInf.fromInt condQ)))
                val zeta = ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
              in
                loop (x + 1, ComplexBall.add prec (acc, ComplexBall.mul prec (cx, zeta)))
              end
        in
          loop (1, ComplexBall.zero)
        end
    end

  fun chiQIsOdd (n : int, q : int, g : ZnStar.group, chi : ZnStar.dchar) : bool =
    let
      val y = if q = n then IntInf.~ i1 else crtPair (IntInf.~ i1, IntInf.fromInt q, i1, IntInf.fromInt (n div q))
      val r = ZnStar.charEvalRat (g, chi, y)
    in
      not (Rational.isZero r)
    end

  fun slashEvalAtPoints (prec : int, n : int, q : int, w : Rational.t, g : ZnStar.group, chi : ZnStar.dchar,
                         forms : form list, root : ComplexBall.t, embA : int,
                         pts : (ComplexBall.t * ComplexBall.t * ComplexBall.t * int) list,
                         dGammaOpt : IntInf.int option) : ComplexBall.t list list =
    let
      val wA = ComplexBall.fromInt q
      val qBall = ComplexBall.fromInt q
      val qHalf = ComplexElem.powReal prec (qBall, RealBall.fromRational prec (Rational.make (Rational.num w, IntInf.* (i2, Rational.den w))))
      val wRat = RealBall.fromRational prec w
      val chiDegFac =
        case dGammaOpt of
          NONE => ComplexBall.one
        | SOME dg =>
            if isIntegralWeight w then
              let val c = evalChiComplex (prec, g, chi, dg, embA)
              in if ComplexBall.containsZero c then ComplexBall.one else ComplexBall.divide prec (ComplexBall.one, c) end
            else ComplexBall.one
      val _ = wA
    in
      List.map (fn (tau, wTau, wDen, nt) =>
        let
          val jPow = ComplexElem.powReal prec (wDen, wRat)
          val fac = ComplexBall.mul prec (chiDegFac, ComplexBall.divide prec (qHalf, jPow))
          val _ = tau
        in
          List.map (fn f => ComplexBall.mul prec (fac, evalFormUpperHalf (prec, f, root, wTau, nt))) forms
        end) pts
    end

  fun slashFactor (prec : int, w : Rational.t, q : int, wDen : ComplexBall.t) : ComplexBall.t =
    let
      val qHalf = ComplexElem.powReal prec (ComplexBall.fromInt q,
                    RealBall.fromRational prec (Rational.make (Rational.num w, IntInf.* (i2, Rational.den w))))
      val jPow = ComplexElem.powReal prec (wDen, RealBall.fromRational prec w)
    in
      ComplexBall.divide prec (qHalf, jPow)
    end

  fun makeAtkinPoints (prec : int, q : int, wA : IntInf.int, wB : IntInf.int, wC : IntInf.int, wD : IntInf.int,
                       count : int, cutoff : int) : (ComplexBall.t * ComplexBall.t * ComplexBall.t * int) list =
    let
      val sqrtQ = ComplexBall.fromRealBall (RealBall.sqrt prec (RealBall.fromInt q))
      val aB = ComplexBall.fromIntInf wA
      val bB = ComplexBall.fromIntInf wB
      val cB = ComplexBall.fromIntInf wC
      val dB = ComplexBall.fromIntInf wD
      val twoPi = RealConst.tau prec
    in
      List.tabulate (count, fn idx =>
        let
          val xOff = Rational.make (IntInf.fromInt (idx + 1), IntInf.fromInt (2 * count + 5))
          val yScale = RealBall.fromRational prec (Rational.make (IntInf.fromInt (9 + idx), IntInf.fromInt 8))
          val zOff = ComplexBall.rect (RealBall.fromRational prec xOff, yScale)
          val tau = ComplexBall.divide prec (ComplexBall.sub prec (ComplexBall.mul prec (zOff, sqrtQ), dB), cB)
          val wDen = ComplexBall.add prec (ComplexBall.mul prec (cB, tau), dB)
          val wTau = ComplexBall.divide prec (ComplexBall.add prec (ComplexBall.mul prec (aB, tau), bB), wDen)
          val minIm = RealBall.min prec (ComplexBall.im tau, ComplexBall.im wTau)
          val logQ = RealBall.mul prec (twoPi, minIm)
          val nTerms =
            case RealBall.ceil (RealBall.divide prec (RealBall.fromInt cutoff, logQ)) of
              SOME tv => Int.min (700, Int.max (64, IntInf.toInt tv))
            | NONE => 220
        in
          (tau, wTau, wDen, nTerms)
        end)
    end

  (* Compute Atkin-Lehner eigenvalue of newform f (all weights/chars) at q || N *)
  fun newformAtkinEigenvalues (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                              f : form, q : int) : ComplexBall.t vector =
    let
      val (_, fp) = params f
      val cf = charFieldOf (g, chi)
      val deg = Int.max (1, IntPoly.degree fp)
      val phiChi = if #isRat cf then 1 else IntPoly.degree (#poly cf)
      val relDeg = Int.max (1, deg div phiChi)
    in
      if q = 1 then Vector.tabulate (relDeg, fn _ => ComplexBall.one)
      else
        let
          val prec = 64
          val (wA, wB, wC, wD, dGammaOpt) = atkinWq0 (n, q)
          val w = Rational.fromInt k
          val (gDual, chiDual) = atkinDualChar (n, q, g, chi)
          val isSelfDual = charsEqual ((g, chi), (gDual, chiDual))
          val useConjDual = (not isSelfDual) andalso (q = n)
          fun canonicalRoots (gC, chiC, fC) =
            let
              val (_, fpC) = params fC
              val cfC = charFieldOf (gC, chiC)
              val degC = Int.max (1, IntPoly.degree fpC)
              val phiC = if #isRat cfC then 1 else IntPoly.degree (#poly cfC)
              val relC = Int.max (1, degC div phiC)
              val ordC = #order cfC
            in
              if #isRat cfC then embed prec (fC, NONE)
              else if degC = phiC then
                let
                  val ang = RealBall.mul prec (RealConst.tau prec,
                              RealBall.fromRational prec (Rational.make (i1, IntInf.fromInt ordC)))
                in
                  Vector.fromList [ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))]
                end
              else
                let
                  val allRts = embed prec (fC, NONE)
                  fun collectPs (pCur, acc) =
                    if List.length acc >= 8 then List.rev acc
                    else if n mod pCur <> 0 andalso Prime.isPrime (IntInf.fromInt pCur) then
                      collectPs (pCur + 1, pCur :: acc)
                    else collectPs (pCur + 1, acc)
                  val testPs = collectPs (2, [])
                  fun scoreRoot1 r =
                    List.foldl (fn (pTest, errSum) =>
                      let val ap = evalPolyAtComplex (prec, coef (fC, pTest), r)
                      in
                        if ComplexBall.containsZero ap then errSum
                        else
                          let
                            val ratio = ComplexBall.divide prec (ap, ComplexBall.conj ap)
                            val cPred = evalChiComplex (prec, gC, chiC, IntInf.fromInt pTest, 1)
                            val diff = ComplexBall.sub prec (ratio, cPred)
                          in
                            errSum + Real.abs (RealBall.toReal (ComplexBall.re diff)) +
                                     Real.abs (RealBall.toReal (ComplexBall.im diff))
                          end
                      end) 0.0 testPs
                  val scored = List.tabulate (Vector.length allRts, fn i =>
                    let val r = Vector.sub (allRts, i) in (i, r, scoreRoot1 r) end)
                  fun insertSort [] = []
                    | insertSort (x :: xs) =
                        let
                          fun ins (y, []) = [y]
                            | ins (y, z :: zs) = if #3 y <= #3 z then y :: z :: zs else z :: ins (y, zs)
                        in
                          ins (x, insertSort xs)
                        end
                  val best = List.take (insertSort scored, relC)
                  val bestSorted =
                    let
                      fun insIdx (y, []) = [y]
                        | insIdx (y, z :: zs) = if #1 y <= #1 z then y :: z :: zs else z :: insIdx (y, zs)
                      fun sortIdx [] = []
                        | sortIdx (x :: xs) = insIdx (x, sortIdx xs)
                    in
                      sortIdx best
                    end
                in
                  Vector.fromList (List.map #2 bestSorted)
                end
            end
          val rts = canonicalRoots (g, chi, f)
          val dualEigs : (form * ComplexBall.t vector) list =
            if isSelfDual orelse useConjDual then []
            else
              let
                val Space spDual = buildSpace ({level = n, weight = w, nebentypus = (gDual, chiDual)}, NewCuspidal)
                val eigsD = eigenBasis (Space spDual)
              in
                List.map (fn gF => (gF, canonicalRoots (gDual, chiDual, gF))) eigsD
              end
          fun evalAllEmbs (pts : (ComplexBall.t * ComplexBall.t * ComplexBall.t * int) list) =
            let
              val (tau1, wTau1, wDen1, nt1) = List.nth (pts, 0)
              val (tau2, wTau2, wDen2, nt2) = List.nth (pts, 1)
              val maxNt = Int.max (nt1, nt2)
              val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall (RealConst.tau prec))
              val qTau1 = ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, tau1))
              val qWTau1 = ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, wTau1))
              val needPt2 = not (isSelfDual orelse useConjDual)
              val qTau2 = if needPt2 then ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, tau2)) else ComplexBall.zero
              val qWTau2 = if needPt2 then ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, wTau2)) else ComplexBall.zero
              fun hornerFromVec (cVec : ComplexBall.t vector, qVal : ComplexBall.t, nTerms : int) : ComplexBall.t =
                let
                  fun go (i, acc) =
                    if i < 0 then acc
                    else go (i - 1, ComplexBall.add prec (ComplexBall.mul prec (acc, qVal), Vector.sub (cVec, i)))
                in
                  go (nTerms, ComplexBall.zero)
                end
              fun polyVec (cs : RatPoly.t vector, root : ComplexBall.t, nTerms : int) : ComplexBall.t vector =
                Vector.tabulate (nTerms + 1, fn i => evalPolyAtComplex (prec, Vector.sub (cs, i), root))
              val fac1 = slashFactor (prec, w, q, wDen1)
              val fac2 = if needPt2 then slashFactor (prec, w, q, wDen2) else ComplexBall.zero
              val fCoefs = ensureCoefs (f, if needPt2 then maxNt else nt1)
              val dualVals =
                if isSelfDual orelse useConjDual then []
                else
                  List.concat (List.map (fn (gF, rtsD) =>
                    let
                      val gCoefs = ensureCoefs (gF, maxNt)
                    in
                      List.tabulate (Vector.length rtsD, fn u =>
                        let
                          val rd = Vector.sub (rtsD, u)
                          val gVec = polyVec (gCoefs, rd, maxNt)
                        in
                          (hornerFromVec (gVec, qTau1, nt1),
                           hornerFromVec (gVec, qTau2, nt2))
                        end)
                    end) dualEigs)
              val tau1Bar =
                if useConjDual then ComplexBall.neg (ComplexBall.conj tau1) else ComplexBall.zero
              val qTau1Bar =
                if useConjDual then ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, tau1Bar)) else ComplexBall.zero
            in
              Vector.tabulate (Vector.length rts, fn j =>
                let
                  val root = Vector.sub (rts, j)
                  val fVec = polyVec (fCoefs, root, if needPt2 then maxNt else nt1)
                  val fW1 = ComplexBall.mul prec (fac1, hornerFromVec (fVec, qWTau1, nt1))
                  val fW2 = if needPt2 then ComplexBall.mul prec (fac2, hornerFromVec (fVec, qWTau2, nt2)) else ComplexBall.zero
                  val lam =
                    if isSelfDual then
                      let
                        val f1 = hornerFromVec (fVec, qTau1, nt1)
                        val r1 = ComplexBall.divide prec (fW1, f1)
                        val reMid = RealBall.toReal (ComplexBall.re r1)
                        val imMid = RealBall.toReal (ComplexBall.im r1)
                      in
                        if Real.abs imMid < 1.0e~15 andalso Real.abs (Real.abs reMid - 1.0) < 1.0e~12 then
                          if reMid >= 0.0 then ComplexBall.one else ComplexBall.neg ComplexBall.one
                        else if Real.abs reMid < 1.0e~15 andalso Real.abs (Real.abs imMid - 1.0) < 1.0e~12 then
                          if imMid >= 0.0 then ComplexBall.mulI ComplexBall.one
                          else ComplexBall.neg (ComplexBall.mulI ComplexBall.one)
                        else r1
                      end
                    else if useConjDual then
                      let
                        (* For q = n: dual newform has a_m(fDual) = conj(a_m(f)), so fDual(tau) = conj(f(-conj(tau))) *)
                        val g1 = ComplexBall.conj (hornerFromVec (fVec, qTau1Bar, nt1))
                      in
                        ComplexBall.divide prec (fW1, g1)
                      end
                    else
                      let
                        fun pickBest ([], bestLam, _) = bestLam
                          | pickBest ((g1, g2) :: rest, bestLam, bestErr) =
                              if ComplexBall.containsZero g1 orelse ComplexBall.containsZero g2 then
                                pickBest (rest, bestLam, bestErr)
                              else
                                let
                                  val l1 = ComplexBall.divide prec (fW1, g1)
                                  val l2 = ComplexBall.divide prec (fW2, g2)
                                  val diff = ComplexBall.sub prec (l1, l2)
                                  val err = Real.abs (RealBall.toReal (ComplexBall.re diff)) +
                                            Real.abs (RealBall.toReal (ComplexBall.im diff))
                                in
                                  if err < bestErr then pickBest (rest, l1, err)
                                  else pickBest (rest, bestLam, bestErr)
                                end
                        val rawLam = pickBest (dualVals, ComplexBall.zero, 1.0e100)
                      in
                        case dGammaOpt of
                          NONE => rawLam
                        | SOME dg =>
                            let val cDg = evalChiComplex (prec, g, chi, dg, 1)
                            in ComplexBall.divide prec (rawLam, cDg) end
                      end
                in
                  lam
                end)
            end
          val pts = makeAtkinPoints (prec, q, wA, wB, wC, wD, 2, 48)
        in
          evalAllEmbs pts
        end
    end

  (* ---- Atkin-Lehner involution (`atkinInit`, `atkin`, `atkinEigenvalues`) ---- *)

  datatype atkin_data_rep = Atkin of {
    space : space,
    targetSpace : space,
    q : int,
    matQ : RatMat.t option,
    matPoly : RatPoly.t vector vector option
  }

  type atkin_data = atkin_data_rep

  fun atkinInit (Space s, q : int) : atkin_data =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val cf = charFieldOf (g, chi)
    in
      if q < 1 orelse n mod q <> 0 orelse gcdInt (q, n div q) <> 1 then
        MathError.raiseError (MathError.Domain, "ModForm.atkinInit", "q must be an exact Hall divisor of level N")
      else if #dimVal s = 0 then
        Atkin {space = Space s, targetSpace = Space s, q = q, matQ = SOME (RatMat.identity 0), matPoly = NONE}
      else if q = 1 then
        Atkin {space = Space s, targetSpace = Space s, q = 1, matQ = SOME (RatMat.identity (#dimVal s)), matPoly = NONE}
      else if not (isIntegralWeight w) andalso n mod 4 = 0 andalso q mod 4 <> 0 then
        MathError.raiseError (MathError.Unsupported, "ModForm.atkinInit",
          "Atkin-Lehner operator W_q requires 4 | q in half-integral weight")
      else if isIntegralWeight w andalso IntInf.toInt (Rational.num w) mod 2 = 0 andalso
              ZnStar.charConductor (g, chi) = i1 then
        (* Exact algebraic W_q matrix over Q via decomposition into Eisenstein + New + Old *)
        let
          val k = IntInf.toInt (Rational.num w)
          val d = #dimVal s
          val bs = #basisForms s
          val bSturm = Int.max (d + 4, sturmBoundRaw (n, w) + 2)
          val bMat = ratMatFromColVecs (List.map (fn f =>
            Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bSturm))) bs, bSturm + 1)
          val Space spFull =
            if #kind s = FullSpace then Space s
            else buildIntegralSpaceGE2 (p, k, FullSpace)
          val fullEis = #eisForms spFull
          val fullNew = #newForms spFull
          val fullOld = #oldParts spFull
          val fullCols : (form * form) list =
            let
              val eisImgs =
                if k = 2 then
                  let
                    val divs = FactorInt.divisors (IntInf.fromInt n)
                    val tList = List.mapPartial (fn dInf =>
                      let val t = IntInf.toInt dInf in if t > 1 then SOME t else NONE end)
                      (List.tabulate (Vector.length divs, fn i => Vector.sub (divs, i)))
                    fun findIndex (x, [], _) = 0
                      | findIndex (x, y :: ys, idx) = if x = y then idx else findIndex (x, ys, idx + 1)
                    fun findEis t =
                      List.nth (fullEis, findIndex (t, tList, 0))
                    val eqForm = findEis q
                  in
                    ListPair.map (fn (t, eForm) =>
                      let
                        val tQ = gcdInt (t, q)
                        val tP = t div tQ
                        val a = (q div tQ) * tP
                        val img =
                          if a = 1 then linear ([eqForm], [Rational.fromInt ~1])
                          else linear ([findEis a, eqForm], [Rational.one, Rational.fromInt ~1])
                      in
                        (eForm, img)
                      end) (tList, fullEis)
                  end
                else
                  let
                    val divs = FactorInt.divisors (IntInf.fromInt n)
                    val tList = List.tabulate (Vector.length divs, fn i => IntInf.toInt (Vector.sub (divs, i)))
                    fun findIndex (x, [], _) = 0
                      | findIndex (x, y :: ys, idx) = if x = y then idx else findIndex (x, ys, idx + 1)
                    fun findEis t =
                      List.nth (fullEis, findIndex (t, tList, 0))
                  in
                    ListPair.map (fn (t, eForm) =>
                      let
                        val tQ = gcdInt (t, q)
                        val tP = t div tQ
                        val a = (q div tQ) * tP
                        val scale = powRat (Rational.make (IntInf.fromInt q, IntInf.fromInt (tQ * tQ)), k div 2)
                      in
                        (eForm, linear ([findEis a], [scale]))
                      end) (tList, fullEis)
                  end
              fun newSpaceWq (m : int, qM : int, formsM : form list) : form list =
                if qM = 1 orelse List.null formsM then formsM
                else
                  let
                    val (gM, cM) = trivialChar m
                    val Space spM = buildIntegralSpaceGE2 ({level = m, weight = w, nebentypus = (gM, cM)}, k, NewCuspidal)
                    val eigs = eigenBasis (Space spM)
                    val bM = Int.max (List.length formsM + 4, sturmBoundRaw (m, w) + 2)
                    val fMatM = ratMatFromColVecs (List.map (fn f =>
                      Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bM))) formsM, bM + 1)
                    val wMCols = List.concat (List.map (fn eigF =>
                      let
                        val lamVec = newformAtkinEigenvalues (m, k, gM, cM, eigF, qM)
                        val sgn = if RealBall.toReal (ComplexBall.re (Vector.sub (lamVec, 0))) >= 0.0 then 1 else ~1
                        val (_, fpEig) = params eigF
                        val rDeg = Int.max (1, IntPoly.degree fpEig)
                        val eVec = ensureCoefs (eigF, bM)
                      in
                        List.tabulate (rDeg, fn j =>
                          let
                            val col = Vector.tabulate (bM + 1, fn row => RatPoly.coeff (Vector.sub (eVec, row), j))
                            val imgCol = Vector.map (fn c => Rational.* (Rational.fromInt sgn, c)) col
                          in
                            (col, imgCol)
                          end)
                      end) eigs)
                    val eMatM = ratMatFromColVecs (List.map #1 wMCols, bM + 1)
                    val eImgMatM = ratMatFromColVecs (List.map #2 wMCols, bM + 1)
                    val cE = Option.valOf (RatMat.inverseImage (fMatM, eMatM))
                    val cImg = Option.valOf (RatMat.inverseImage (fMatM, eImgMatM))
                    val wMatM = Option.valOf (RatMat.solveOpt (RatMat.transpose cE, RatMat.transpose cImg))
                    val wMatMT = RatMat.transpose wMatM
                  in
                    List.tabulate (List.length formsM, fn colIdx =>
                      linear (formsM, List.tabulate (List.length formsM, fn rIdx => RatMat.sub (wMatMT, rIdx, colIdx))))
                  end
              val newImgs =
                let val imgs = newSpaceWq (n, q, fullNew)
                in ListPair.zip (fullNew, imgs) end
              val oldImgs =
                let
                  fun findPart (mTarget, dTarget) =
                    case List.find (fn (m, d, _) => m = mTarget andalso d = dTarget) fullOld of
                      SOME (_, _, fs) => fs
                    | NONE => []
                  fun uniqM ([], acc) = List.rev acc
                    | uniqM ((m, _, fs) :: rest, acc) =
                        if List.exists (fn (m', _) => m' = m) acc then uniqM (rest, acc)
                        else uniqM (rest, (m, fs) :: acc)
                  val wMapByM = List.map (fn (m, _) =>
                    let
                      val (gM, cM) = trivialChar m
                      val Space spM = buildIntegralSpaceGE2 ({level = m, weight = w, nebentypus = (gM, cM)}, k, NewCuspidal)
                      val nfM = #newForms spM
                      val qM = gcdInt (q, m)
                      val imgsM = newSpaceWq (m, qM, nfM)
                      val bM = Int.max (List.length nfM + 4, sturmBoundRaw (m, w) + 2)
                      val mMat = ratMatFromColVecs (List.map (fn f =>
                        Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bM))) nfM, bM + 1)
                      val iMat = ratMatFromColVecs (List.map (fn f =>
                        Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bM))) imgsM, bM + 1)
                      val wM = Option.valOf (RatMat.inverseImage (mMat, iMat))
                    in
                      (m, wM)
                    end) (uniqM (fullOld, []))
                in
                  List.concat (List.map (fn (m, d, bdFs) =>
                    let
                      val qM = gcdInt (q, m)
                      val qL = q div qM
                      val dQ = gcdInt (d, qL)
                      val dP = d div dQ
                      val dTarget = (qL div dQ) * dP
                      val targetFs = findPart (m, dTarget)
                      val scale = powRat (Rational.make (IntInf.fromInt qL, IntInf.fromInt (dQ * dQ)), k div 2)
                      val wM = #2 (Option.valOf (List.find (fn (m', _) => m' = m) wMapByM))
                      val nNf = List.length bdFs
                    in
                      List.tabulate (nNf, fn idx =>
                        let
                          val fSrc = List.nth (bdFs, idx)
                          val coeffs = List.tabulate (nNf, fn r => Rational.* (scale, RatMat.sub (wM, r, idx)))
                          val fImg = linear (targetFs, coeffs)
                        in
                          (fSrc, fImg)
                        end)
                    end) fullOld)
                end
            in
              eisImgs @ newImgs @ oldImgs
            end
          val fullMat = ratMatFromColVecs (List.map (fn (f, _) =>
            Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bSturm))) fullCols, bSturm + 1)
          val fullImgMat = ratMatFromColVecs (List.map (fn (_, fImg) =>
            Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (fImg, bSturm))) fullCols, bSturm + 1)
          val fullWMat = Option.valOf (RatMat.inverseImage (fullMat, fullImgMat))
          val sInFull = Option.valOf (RatMat.inverseImage (fullMat, bMat))
          val wOnS = Option.valOf (RatMat.inverseImage (bMat, RatMat.mul (fullMat, RatMat.mul (fullWMat, sInFull))))
        in
          Atkin {space = Space s, targetSpace = Space s, q = q, matQ = SOME wOnS, matPoly = NONE}
        end
      else
        (* General ComplexBall + rational/cyclotomic coordinate recovery for ALL weights & characters *)
        let
          val prec = 160
          val d = #dimVal s
          val bs = #basisForms s
          val (gDual, chiDual) = atkinDualChar (n, q, g, chi)
          val isSelfDual = charsEqual ((g, chi), (gDual, chiDual))
          val spTarget =
            if isSelfDual then Space s
            else buildSpace ({level = n, weight = w, nebentypus = (gDual, chiDual)}, #kind s)
          val Space st = spTarget
          val bsTarget = #basisForms st
          (* Use W_q = [[q*a0, 1], [n*c0, q]] with a0, c0 > 0 if half-integral and q < n, else W_q^{(0)} *)
          val (wA, wB, wC, wD, dGammaOpt) =
            if not (isIntegralWeight w) andalso q < n then
              let
                val qInf = IntInf.fromInt q
                val nDivQ = IntInf.fromInt (n div q)
                val {u, ...} = FactorInt.gcdExt (qInf, nDivQ)
                val a0 = IntInf.mod (u, nDivQ)
                val c0 = IntInf.div (IntInf.- (IntInf.* (qInf, a0), i1), nDivQ)
              in
                (IntInf.* (qInf, a0), i1, IntInf.* (IntInf.fromInt n, c0), qInf, NONE)
              end
            else atkinWq0 (n, q)
          val pts = makeAtkinPoints (prec, q, wA, wB, wC, wD, d, 72)
          fun solveAtEmb (embA : int) : BallLinAlg.complex_mat =
            let
              val ordChi = #order cf
              val twoPi = RealConst.tau prec
              val root =
                if #isRat cf then ComplexBall.zero
                else
                  let val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec (Rational.make (IntInf.fromInt embA, IntInf.fromInt ordChi)))
                  in ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang)) end
              val valMat = BallLinAlg.complexFromLists (List.map (fn (tau, _, _, nt) =>
                List.map (fn f => evalFormUpperHalf (prec, f, root, tau, nt)) bsTarget) pts)
              val rhsRows = slashEvalAtPoints (prec, n, q, w, g, chi, bs, root, embA, pts, dGammaOpt)
              val rhsMat = BallLinAlg.complexFromLists rhsRows
              val solRaw = Option.valOf (BallLinAlg.complexSolve prec (valMat, rhsMat))
              val scaleC =
                if isIntegralWeight w then
                  if #isRat cf then
                    let
                      val c0 = if chiQIsOdd (n, q, g, chi) then ComplexBall.neg (ComplexBall.mulI ComplexBall.one)
                               else ComplexBall.one
                      fun checkRat cTry =
                        let
                          fun okRow r =
                            if r >= d then true
                            else
                              let
                                fun okCol c =
                                  if c >= d then true
                                  else
                                    let
                                      val z = ComplexBall.mul prec (cTry, BallLinAlg.complexSub (solRaw, r, c))
                                      val imAbs = Real.abs (RealBall.toReal (ComplexBall.im z))
                                      val reRat = PolyFactor.bestAppr (ComplexBall.re z, IntInf.fromInt 10000000)
                                      val err = Real.abs (RealBall.toReal (RealBall.sub prec (ComplexBall.re z, RealBall.fromRational prec reRat)))
                                    in
                                      imAbs < 1.0e~12 andalso err < 1.0e~12 andalso okCol (c + 1)
                                    end
                              in
                                okCol 0 andalso okRow (r + 1)
                              end
                        in
                          okRow 0
                        end
                    in
                      if checkRat c0 then c0
                      else ComplexBall.divide prec (ComplexBall.one, atkinGaussSumQ (prec, n, q, g, chi, embA))
                    end
                  else
                    ComplexBall.divide prec (ComplexBall.one, atkinGaussSumQ (prec, n, q, g, chi, embA))
                else
                  (* Half-integral weight: C = q^{expQ} * (1 +- i) with Re(C) > 0 making matrix real *)
                  let
                    val mHalf = (twoWeight w - 1) div 2
                    val expQ = Rational.make (IntInf.fromInt (if mHalf mod 2 = 0 then 3 else 1), IntInf.fromInt 4)
                    val qPow = ComplexElem.powReal prec (ComplexBall.fromInt q, RealBall.fromRational prec expQ)
                    val cPlus = ComplexBall.mul prec (qPow, ComplexBall.rect (RealBall.one, RealBall.one))
                    val cMinus = ComplexBall.mul prec (qPow, ComplexBall.rect (RealBall.one, RealBall.neg RealBall.one))
                    fun findBig (r, c) =
                      if r >= d then ComplexBall.one
                      else if c >= d then findBig (r + 1, 0)
                      else
                        let val z = BallLinAlg.complexSub (solRaw, r, c)
                        in if Real.abs (RealBall.toReal (ComplexBall.re z)) +
                              Real.abs (RealBall.toReal (ComplexBall.im z)) > 1.0e~8 then z
                           else findBig (r, c + 1)
                        end
                    val zRef = findBig (0, 0)
                    val prodP = ComplexBall.mul prec (cPlus, zRef)
                  in
                    if Real.abs (RealBall.toReal (ComplexBall.im prodP)) < 1.0e~10 then cPlus
                    else cMinus
                  end
            in
              BallLinAlg.complexFromLists (List.tabulate (d, fn r =>
                List.tabulate (d, fn c => ComplexBall.mul prec (scaleC, BallLinAlg.complexSub (solRaw, r, c)))))
            end
        in
          if #isRat cf then
            let
              val solC = solveAtEmb 1
              val wMat = RatMat.fromRows (Vector.tabulate (d, fn r =>
                Vector.tabulate (d, fn c =>
                  PolyFactor.bestAppr (ComplexBall.re (BallLinAlg.complexSub (solC, r, c)), IntInf.fromInt 100000000))))
            in
              Atkin {space = Space s, targetSpace = spTarget, q = q, matQ = SOME wMat, matPoly = NONE}
            end
          else
            (* Vandermonde recovery over Q(chi) = Q(zeta_m) from phi(m) Galois embeddings *)
            let
              val ordChi = #order cf
              val phiChi = IntPoly.degree (#poly cf)
              val embAs = List.filter (fn a => gcdInt (a, ordChi) = 1) (List.tabulate (ordChi, fn i => i))
              val embSols = List.map solveAtEmb embAs
              val twoPi = RealConst.tau prec
              val vand = BallLinAlg.complexFromLists (List.map (fn a =>
                let
                  val ang = RealBall.mul prec (twoPi, RealBall.fromRational prec (Rational.make (IntInf.fromInt a, IntInf.fromInt ordChi)))
                  val z = ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                in
                  List.tabulate (phiChi, fn r => ComplexBall.powInt prec (z, IntInf.fromInt r))
                end) embAs)
              val idMatV = BallLinAlg.complexFromLists (List.tabulate (phiChi, fn r =>
                List.tabulate (phiChi, fn c => if r = c then ComplexBall.one else ComplexBall.zero)))
              val vandInv = Option.valOf (BallLinAlg.complexSolve prec (vand, idMatV))
              val wMatCF = Vector.tabulate (d, fn r =>
                Vector.tabulate (d, fn c =>
                  let
                    val zVec = Vector.fromList (List.map (fn mC => BallLinAlg.complexSub (mC, r, c)) embSols)
                    val coeffsC = List.tabulate (phiChi, fn j =>
                      List.foldl (fn (u, acc) =>
                        ComplexBall.add prec (acc, ComplexBall.mul prec (BallLinAlg.complexSub (vandInv, j, u), Vector.sub (zVec, u))))
                        ComplexBall.zero (List.tabulate (phiChi, fn u => u)))
                    val coeffsQ = List.map (fn z =>
                      PolyFactor.bestAppr (ComplexBall.re z, IntInf.fromInt 100000000)) coeffsC
                  in
                    RatPoly.fromCoeffs (Vector.fromList coeffsQ)
                  end))
            in
              Atkin {space = Space s, targetSpace = spTarget, q = q, matQ = NONE, matPoly = SOME wMatCF}
            end
        end
    end

  fun atkin (Atkin ad, f : form) : form =
    let
      val Space s = #space ad
      val Space st = #targetSpace ad
      val q = #q ad
      val bs = #basisForms s
      val bsT = #basisForms st
      val d = #dimVal s
      val pt = #params st
      val cf = charFieldOf (#nebentypus (#params s))
    in
      if q = 1 then f
      else if d = 0 then f
      else
        case (#matQ ad, #matPoly ad) of
          (SOME wMat, NONE) =>
            (case toBasis (Space s, f) of
              SOME vec =>
                let
                  val coeffs = List.tabulate (d, fn r =>
                    List.foldl (fn (c, acc) =>
                      Rational.+ (acc, Rational.* (RatMat.sub (wMat, r, c), Vector.sub (vec, c))))
                      Rational.zero (List.tabulate (d, fn c => c)))
                in
                  linear (bsT, coeffs)
                end
            | NONE =>
                let
                  val p = #params s
                  val bSturm = Int.max (d + 4, sturmBoundRaw (#level p, #weight p) + 2)
                  val (_, fp) = params f
                  val bMat = ratMatFromColVecs (List.map (fn bi =>
                    Vector.map (fn qv => RatPoly.coeff (qv, 0)) (ensureCoefs (bi, bSturm))) bs, bSturm + 1)
                  val fCoefs = ensureCoefs (f, bSturm)
                  val deg = Int.max (1, IntPoly.degree fp)
                  val cols = List.tabulate (deg, fn j =>
                    Vector.tabulate (bSturm + 1, fn r => RatPoly.coeff (Vector.sub (fCoefs, r), j)))
                  val rhs = ratMatFromColVecs (cols, bSturm + 1)
                in
                  case RatMat.inverseImage (bMat, rhs) of
                    SOME cMat =>
                      let
                        val wC = RatMat.mul (wMat, cMat)
                        fun gen (maxOut : int) : RatPoly.t vector =
                          let val bsCoefs = List.map (fn bi => ensureCoefs (bi, maxOut)) bsT
                          in
                            Vector.tabulate (maxOut + 1, fn idx =>
                              let
                                val rowPolys = List.tabulate (d, fn r =>
                                  RatPoly.fromCoeffs (Vector.tabulate (deg, fn j => RatMat.sub (wC, r, j))))
                              in
                                List.foldl (fn ((rp, bVec), acc) =>
                                  let val bVal = RatPoly.coeff (Vector.sub (bVec, idx), 0)
                                  in RatPoly.add (acc, RatPoly.scale (bVal, rp)) end)
                                  RatPoly.zero (ListPair.zip (rowPolys, bsCoefs))
                              end)
                          end
                      in
                        makeForm (pt, fp, "W_" ^ Int.toString q ^ "(" ^ describe f ^ ")", NONE, gen)
                      end
                  | NONE =>
                      (* Half-integral weight forms with poles at cusps (e.g. H_{3/2}) match space via PARI Sturm floor *)
                      let
                        val (pf, fpF) = params f
                        val wS = #weight p
                        val nS = #level p
                        val bFloor = IntInf.toInt (IntInf.div (IntInf.* (muGamma0 nS, Rational.num wS),
                                                               IntInf.* (i12, Rational.den wS)))
                        fun tryFloor () =
                          if isIntegralWeight wS orelse #weight pf <> wS orelse
                             nS mod (#level pf) <> 0 orelse IntPoly.degree fpF > 1 orelse
                             not (charsEqual (#nebentypus p, #nebentypus pf)) then NONE
                          else
                            let
                              val bMatF = ratMatFromColVecs (List.map (fn bi =>
                                Vector.map (fn qv => RatPoly.coeff (qv, 0)) (ensureCoefs (bi, bFloor))) bs, bFloor + 1)
                              val rhsF = ratMatFromColVecs ([Vector.map (fn qv => RatPoly.coeff (qv, 0))
                                                              (ensureCoefs (f, bFloor))], bFloor + 1)
                            in
                              RatMat.solveOpt (bMatF, rhsF)
                            end
                      in
                        case tryFloor () of
                          SOME sol =>
                            let
                              val coeffs = List.tabulate (d, fn r =>
                                List.foldl (fn (c, acc) =>
                                  Rational.+ (acc, Rational.* (RatMat.sub (wMat, r, c), RatMat.sub (sol, c, 0))))
                                  Rational.zero (List.tabulate (d, fn c => c)))
                            in
                              linear (bsT, coeffs)
                            end
                        | NONE =>
                            MathError.raiseError (MathError.RingMismatch, "ModForm.atkin",
                              "form does not belong to Atkin-Lehner space")
                      end
                end)
        | (NONE, SOME wMatCF) =>
            let
              val p = #params s
              val ctx = cfFieldCtx cf
              val addF = #add (#ring ctx)
              val mulF = #mul (#ring ctx)
              val bSturm = Int.max (d + 4, sturmBoundRaw (#level p, #weight p) + 2)
              val (_, fpF) = params f
              val bMatCF = matFromColPolys (List.map (fn bi => ensureCoefs (bi, bSturm)) bs, bSturm + 1)
              val vf = ensureCoefs (f, bSturm)
              val vfCF =
                if IntPoly.degree fpF <= 1 then Vector.map (fn qv => RatPoly.const (RatPoly.coeff (qv, 0))) vf
                else vf
              val rhsCF = matFromColPolys ([vfCF], bSturm + 1)
            in
              if fpF <> IntPoly.x andalso fpF <> #poly cf andalso IntPoly.degree fpF > 1 then
                MathError.raiseError (MathError.Unsupported, "ModForm.atkin",
                  "form coefficient field strictly extends character field")
              else
                case MatCtx.inverseImage ctx (bMatCF, rhsCF) of
                  SOME sol =>
                    let
                      val coeffs = List.tabulate (d, fn r =>
                        List.foldl (fn (c, acc) =>
                          addF (acc, mulF (Vector.sub (Vector.sub (wMatCF, r), c),
                                          Vector.sub (Vector.sub (sol, c), 0))))
                          RatPoly.zero (List.tabulate (d, fn c => c)))
                    in
                      linearCF (cf, pt, bsT, coeffs)
                    end
                | NONE =>
                    MathError.raiseError (MathError.RingMismatch, "ModForm.atkin",
                      "form does not belong to Atkin-Lehner space")
            end
        | _ =>
            MathError.raiseError (MathError.RingMismatch, "ModForm.atkin",
              "invalid Atkin-Lehner data")
    end

  fun atkinEigenvalues (Space s, q : int) : ComplexBall.t vector list =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if q < 1 orelse n mod q <> 0 orelse gcdInt (q, n div q) <> 1 then
        MathError.raiseError (MathError.Domain, "ModForm.atkinEigenvalues", "q must be a Hall divisor of N")
      else if not (isIntegralWeight w) then
        MathError.raiseError (MathError.Unsupported, "ModForm.atkinEigenvalues",
          "atkinEigenvalues requires integral weight")
      else
        let
          val k = IntInf.toInt (Rational.num w)
          val Space spNew =
            if #kind s = NewCuspidal then Space s
            else buildSpace (p, NewCuspidal)
          val eigs = eigenBasis (Space spNew)
        in
          List.map (fn ef => newformAtkinEigenvalues (n, k, g, chi, ef, q)) eigs
        end
    end

  (* ---- toNew, conductor, cuspVal, isCm, isEqual, isEtaQuo ---- *)

  fun toNew (Space s, f : form) : (int * form) list =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val bSturm = Int.max (#dimVal s + 4, sturmBoundRaw (n, w) + 2)
    in
      if not (isIntegralWeight w) then
        MathError.raiseError (MathError.Unsupported, "ModForm.toNew",
          "toNew requires integral weight")
      else
        let
          val k = IntInf.toInt (Rational.num w)
          val cond = IntInf.toInt (ZnStar.charConductor (g, chi))
          val cf = charFieldOf (g, chi)
          val divsN = FactorInt.divisors (IntInf.fromInt n)
          (* Collect (d, basisFormAtM, B_d(basisFormAtM)) *)
          val pairs =
            List.concat (List.tabulate (Vector.length divsN, fn i =>
              let val m = IntInf.toInt (Vector.sub (divsN, i))
              in
                if m mod cond <> 0 then []
                else
                  let
                    val (gM, cM) = restrictChar (g, chi, m)
                    val pM = {level = m, weight = w, nebentypus = (gM, cM)}
                    val Space spM =
                      if k >= 2 then buildIntegralSpaceGE2 (pM, k, NewCuspidal)
                      else buildWeight1Space (pM, NewCuspidal)
                    val nfM = #newForms spM
                    val l = n div m
                    val divsL = FactorInt.divisors (IntInf.fromInt l)
                  in
                    if List.null nfM then []
                    else
                      List.concat (List.map (fn j =>
                        let
                          val d = IntInf.toInt (Vector.sub (divsL, j))
                        in
                          List.map (fn gForm => (d, gForm, bd (gForm, d))) nfM
                        end) (List.tabulate (Vector.length divsL, fn j => j)))
                  end
              end))
        in
          if List.null pairs then []
          else if #isRat cf then
            let
              val mat = ratMatFromColVecs (List.map (fn (_, _, bf) =>
                Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (bf, bSturm))) pairs, bSturm + 1)
              val vf = ensureCoefs (f, bSturm)
              val rhs = ratMatFromColVecs ([Vector.map (fn c => RatPoly.coeff (c, 0)) vf], bSturm + 1)
            in
              case RatMat.inverseImage (mat, rhs) of
                NONE =>
                  MathError.raiseError (MathError.Domain, "ModForm.toNew",
                    "form is not in the cuspidal space")
              | SOME sol =>
                  let
                    val indexed = ListPair.zip (pairs, List.tabulate (List.length pairs, fn i => RatMat.sub (sol, i, 0)))
                    val nonZero = List.filter (fn (_, c) => not (Rational.isZero c)) indexed
                    fun groupByD ([], acc) = List.rev acc
                      | groupByD (((d, gForm, _), c) :: rest, acc) =
                          let
                            val (sameD, other) = List.partition (fn ((d', _, _), _) => d' = d) rest
                            val gForms = gForm :: List.map (fn ((_, gf, _), _) => gf) sameD
                            val coeffs = c :: List.map #2 sameD
                          in
                            groupByD (other, (d, linear (gForms, coeffs)) :: acc)
                          end
                  in
                    groupByD (nonZero, [])
                  end
            end
          else
            let
              val ctx = cfFieldCtx cf
              val (_, fpF) = params f
              val vf = ensureCoefs (f, bSturm)
              fun toCFVec v =
                if IntPoly.degree fpF <= 1 then
                  Vector.map (fn c => RatPoly.const (RatPoly.coeff (c, 0))) v
                else v
              val matCF = matFromColPolys (List.map (fn (_, _, bf) =>
                let
                  val (_, fpB) = params bf
                  val vb = ensureCoefs (bf, bSturm)
                in
                  if IntPoly.degree fpB <= 1 then
                    Vector.map (fn c => RatPoly.const (RatPoly.coeff (c, 0))) vb
                  else vb
                end) pairs, bSturm + 1)
              val rhsCF = matFromColPolys ([toCFVec vf], bSturm + 1)
            in
              if fpF <> IntPoly.x andalso fpF <> #poly cf andalso IntPoly.degree fpF > 1 then
                MathError.raiseError (MathError.Unsupported, "ModForm.toNew",
                  "form coefficient field strictly extends character field")
              else
                case MatCtx.inverseImage ctx (matCF, rhsCF) of
                  NONE =>
                    MathError.raiseError (MathError.Domain, "ModForm.toNew",
                      "form is not in the cuspidal space")
                | SOME sol =>
                    let
                      val indexed = ListPair.zip (pairs, List.tabulate (List.length pairs, fn i => Vector.sub (Vector.sub (sol, i), 0)))
                      val nonZero = List.filter (fn (_, c) => not (#isZero (#ring ctx) c)) indexed
                      fun groupByD ([], acc) = List.rev acc
                        | groupByD (((d, gForm, _), c) :: rest, acc) =
                            let
                              val (sameD, other) = List.partition (fn ((d', _, _), _) => d' = d) rest
                              val gForms = gForm :: List.map (fn ((_, gf, _), _) => gf) sameD
                              val coeffs = c :: List.map #2 sameD
                              val (pG, _) = params gForm
                            in
                              groupByD (other, (d, linearCF (cf, pG, gForms, coeffs)) :: acc)
                            end
                    in
                      groupByD (nonZero, [])
                    end
            end
        end
    end

  fun conductor (Space s, f : form) : int =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (fCheck, pCheck) =
        if isIntegralWeight w then (f, p)
        else
          let
            val fMul = mul (f, theta NONE)
            val (pMul, _) = params fMul
          in
            (fMul, {level = n, weight = #weight pMul, nebentypus = #nebentypus pMul})
          end
      val (_, fpCheck) = params fCheck
      val (g, chi) = #nebentypus pCheck
      val wCheck = #weight pCheck
      val cfCheck = charFieldOf (g, chi)
      val condChi = IntInf.toInt (ZnStar.charConductor (g, chi))
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      val bN = Int.max (#dimVal s + 4, sturmBoundRaw (n, wCheck) + 4)
      val vfCheck = ensureCoefs (fCheck, bN)
      fun tryDiv i =
        if i >= Vector.length divsN then n
        else
          let val m = IntInf.toInt (Vector.sub (divsN, i))
          in
            if m mod condChi <> 0 then tryDiv (i + 1)
            else
              let
                val (gM, cM) = restrictChar (g, chi, m)
                val pM = {level = m, weight = wCheck, nebentypus = (gM, cM)}
                val Space sM = buildSpace (pM, FullSpace)
                val bsM = #basisForms sM
                val inM =
                  if List.null bsM then
                    let
                      fun isZ idx = idx > bN orelse (RatPoly.isZero (Vector.sub (vfCheck, idx)) andalso isZ (idx + 1))
                    in
                      isZ 0
                    end
                  else if #isRat cfCheck then
                    let
                      fun allRat idx =
                        idx > bN orelse (RatPoly.degree (Vector.sub (vfCheck, idx)) <= 0 andalso allRat (idx + 1))
                    in
                      if not (allRat 0) then false
                      else
                        let
                          val rhs = ratMatFromColVecs ([Vector.map (fn q => RatPoly.coeff (q, 0)) vfCheck], bN + 1)
                          val matM = ratMatFromColVecs (List.map (fn bi =>
                            Vector.map (fn q => RatPoly.coeff (q, 0)) (ensureCoefs (bi, bN))) bsM, bN + 1)
                        in
                          Option.isSome (RatMat.inverseImage (matM, rhs))
                        end
                    end
                  else
                    let
                      val ctx = cfFieldCtx cfCheck
                      val matCF = matFromColPolys (List.map (fn bi => ensureCoefs (bi, bN)) bsM, bN + 1)
                      val vfCF = if IntPoly.degree fpCheck <= 1 then Vector.map (fn qv => RatPoly.const (RatPoly.coeff (qv, 0))) vfCheck else vfCheck
                      val rhsCF = matFromColPolys ([vfCF], bN + 1)
                    in
                      Option.isSome (MatCtx.inverseImage ctx (matCF, rhsCF))
                    end
              in
                if inM then m else tryDiv (i + 1)
              end
          end
    in
      tryDiv 0
    end

  fun ordInfinity (f : form, bound : int) : int =
    let
      val v = ensureCoefs (f, bound)
      fun go i =
        if i > bound then bound + 1
        else if not (RatPoly.isZero (Vector.sub (v, i))) then i
        else go (i + 1)
    in
      go 0
    end

  fun isEtaQuo (f : form) : (int * int) list option =
    case f of
      Form {etaQuo = SOME pairs, ...} => SOME pairs
    | Form {params = p, ...} =>
        let
          val n = #level p
          val w = #weight p
          val bSturm = Int.max (n + 4, sturmBoundRaw (n, w) + 4)
          val v = ordInfinity (f, bSturm)
        in
          if v > bSturm then NONE
          else
            let
              val av = coef (f, v)
            in
              if av <> RatPoly.one then NONE
              else
                let
                  val gSeries = shift (f, ~v)
                  val maxD = n
                  val gVec = ensureCoefs (gSeries, maxD)
                  (* Check all rational coefficients *)
                  fun allRat i =
                    if i > maxD then true
                    else if RatPoly.degree (Vector.sub (gVec, i)) <= 0 then allRat (i + 1)
                    else false
                in
                  if not (allRat 0) then NONE
                  else
                    let
                      val bVec = Vector.map (fn qv => RatPoly.coeff (qv, 0)) gVec
                      (* Compute c_m = coeff of q^m in - q * g'/g:
                         -q g' = sum_{m>=1} (-m b_m) q^m = (sum_{j>=0} b_j q^j) * (sum_{m>=1} c_m q^m) *)
                      val cArr = Array.array (maxD + 1, Rational.zero)
                      fun compC m =
                        if m > maxD then ()
                        else
                          let
                            val lhs = Rational.* (Rational.fromInt (~m), Vector.sub (bVec, m))
                            fun subLoop (j, acc) =
                              if j >= m then acc
                              else subLoop (j + 1, Rational.- (acc, Rational.* (Vector.sub (bVec, j), Array.sub (cArr, m - j))))
                          in
                            Array.update (cArr, m, subLoop (1, lhs));
                            compC (m + 1)
                          end
                      val () = compC 1
                      val divsN = FactorInt.divisors (IntInf.fromInt n)
                      val rMap = Array.array (n + 1, 0)
                      fun solveDivs idx =
                        if idx >= Vector.length divsN then true
                        else
                          let
                            val d = IntInf.toInt (Vector.sub (divsN, idx))
                            val divsD = FactorInt.divisors (IntInf.fromInt d)
                            fun subPrev (j, acc) =
                              if j >= Vector.length divsD then acc
                              else
                                let val dp = IntInf.toInt (Vector.sub (divsD, j))
                                in
                                  if dp < d then
                                    let
                                      val rDp = Array.sub (rMap, dp)
                                      val sig1 = ArithFn.sigma (IntInf.fromInt (d div dp), 1)
                                    in
                                      subPrev (j + 1, Rational.- (acc, Rational.fromIntInf (IntInf.* (IntInf.fromInt (rDp * dp), sig1))))
                                    end
                                  else subPrev (j + 1, acc)
                                end
                            val rem = subPrev (0, Array.sub (cArr, d))
                            val rd = Rational./ (rem, Rational.fromInt d)
                          in
                            if Rational.isInt rd then
                              (Array.update (rMap, d, IntInf.toInt (Rational.num rd));
                               solveDivs (idx + 1))
                            else false
                          end
                    in
                      if not (solveDivs 0) then NONE
                      else
                        let
                          val pairs = List.mapPartial (fn i =>
                            let
                              val d = IntInf.toInt (Vector.sub (divsN, i))
                              val rd = Array.sub (rMap, d)
                            in
                              if rd = 0 then NONE else SOME (d, rd)
                            end) (List.tabulate (Vector.length divsN, fn i => i))
                        in
                          if List.null pairs then NONE
                          else
                            let
                              val sumR = List.foldl (fn ((_, r), s) => s + r) 0 pairs
                              val sumDR = List.foldl (fn ((d, r), s) => s + d * r) 0 pairs
                            in
                              if Rational.make (IntInf.fromInt sumR, i2) <> w orelse sumDR <> 24 * v then NONE
                              else
                                let
                                  val etaF = fromEtaQuo pairs
                                  val (pE, _) = params etaF
                                  val bCmp = Int.max (bSturm, sturmBoundRaw (lcmInt (n, #level pE), w) + 2)
                                  val vF = ensureCoefs (f, bCmp)
                                  val vE = ensureCoefs (etaF, bCmp)
                                  fun eqLoop i =
                                    if i > bCmp then true
                                    else Vector.sub (vF, i) = Vector.sub (vE, i) andalso eqLoop (i + 1)
                                in
                                  if eqLoop 0 then SOME pairs else NONE
                                end
                            end
                        end
                    end
                end
            end
        end

  fun isEqual (f1 : form, f2 : form) : bool =
    let
      val (p1, fp1) = params f1
      val (p2, fp2) = params f2
    in
      if #weight p1 <> #weight p2 then false
      else
        let
          val n = lcmInt (#level p1, #level p2)
          val b = sturmBoundRaw (n, #weight p1) + 2
          val (fp, e1, e2) = unifyFields (fp1, fp2)
          val v1 = ensureCoefs (f1, b)
          val v2 = ensureCoefs (f2, b)
          val _ = fp
          fun allEq i =
            if i > b then true
            else e1 (Vector.sub (v1, i)) = e2 (Vector.sub (v2, i)) andalso allEq (i + 1)
          fun allZero (v, e, i) =
            if i > b then true
            else RatPoly.isZero (e (Vector.sub (v, i))) andalso allZero (v, e, i + 1)
        in
          if allZero (v1, e1, 0) andalso allZero (v2, e2, 0) then true
          else charsEqual (#nebentypus p1, #nebentypus p2) andalso allEq 0
        end
    end

  fun isCm (f : form) : IntInf.int option =
    let
      val (p, _) = params f
      val n = #level p
      val w = #weight p
    in
      if not (isIntegralWeight w) then NONE
      else
        let
          val a0 = coef (f, 0)
          val a1 = coef (f, 1)
        in
          if not (RatPoly.isZero a0) orelse a1 <> RatPoly.one then NONE
          else
            let
              val divsN = FactorInt.divisors (IntInf.fromInt n)
              val cands = List.mapPartial (fn dInf =>
                let val dNeg = IntInf.~ dInf
                in
                  if IntInf.<= (dNeg, IntInf.~ i3) andalso ArithFn.isFundamental dNeg then SOME dNeg
                  else NONE
                end) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i)))
              fun testD dNeg =
                let
                  val dAbs = IntInf.toInt (IntInf.abs dNeg)
                  val lvl = lcmInt (n, dAbs * dAbs)
                  val b = Int.min (200, sturmBoundRaw (lvl, w) + 4)
                  val vs = ensureCoefs (f, b)
                  fun chk i =
                    if i > b then true
                    else if gcdInt (i, n) = 1 andalso ArithFn.kronecker (dNeg, IntInf.fromInt i) = ~1 then
                      RatPoly.isZero (Vector.sub (vs, i)) andalso chk (i + 1)
                    else chk (i + 1)
                in
                  chk 2
                end
            in
              List.find testD cands
            end
        end
    end

  fun cuspVal (Space s, f : form, cusp : Rational.t option) : Rational.t =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val bSturm = Int.max (#dimVal s + 4, sturmBoundRaw (n, w) + 4)
    in
      case cusp of
        NONE =>
          let val ord = ordInfinity (f, bSturm)
          in Rational.fromInt ord end
      | SOME cRat =>
          case isEtaQuo f of
            SOME pairs =>
              let
                val cDen = IntInf.toInt (Rational.den cRat)
                val c0 = gcdInt (cDen, n)
                val factor = Rational.make (i1, i24)
                val sumTerm = List.foldl (fn ((d, r), acc) =>
                  let val g = gcdInt (c0, d)
                  in Rational.+ (acc, Rational.make (IntInf.fromInt (g * g * r), IntInf.fromInt d)) end)
                  Rational.zero pairs
              in
                Rational.* (factor, sumTerm)
              end
          | NONE =>
              let
                val ordInf = ordInfinity (f, bSturm)
              in
                if ordInf > bSturm then Rational.fromInt ordInf
                else
                  let
                    val aIn = Rational.num cRat
                    val dIn = Rational.den cRat
                    val d0 = gcdInt (IntInf.toInt dIn, n)
                  in
                    if d0 = n then Rational.fromInt ordInf
                    else
                      let
                        (* Canonicalize cRat to cusp rep aCan/dCan with dCan = d0 | n *)
                        val {u = eIn, ...} = FactorInt.gcdExt (aIn, dIn)
                        val modEq = IntInf.fromInt (d0 * gcdInt (d0, n div d0))
                        val cs = cusps n
                        fun findCanon [] = (aIn, dIn)
                          | findCanon (NONE :: rest) = findCanon rest
                          | findCanon (SOME r :: rest) =
                              let
                                val d2 = Rational.den r
                              in
                                if IntInf.toInt d2 <> d0 then findCanon rest
                                else
                                  let
                                    val a2 = Rational.num r
                                    val {u = e2, ...} = FactorInt.gcdExt (a2, d2)
                                    val diff = IntInf.- (IntInf.* (d2, eIn), IntInf.* (dIn, e2))
                                  in
                                    if IntInf.mod (diff, modEq) = i0 then (a2, d2)
                                    else findCanon rest
                                  end
                              end
                        val (aCan, dCan) = findCanon cs
                        val d0Can = IntInf.toInt dCan
                        val qHall = n div d0Can
                        fun computeViaMc () : Rational.t =
                          let
                            val wC = cuspWidth (n, SOME (Rational.make (aCan, dCan)))
                            val {u = e0, v = bNeg, ...} = FactorInt.gcdExt (aCan, dCan)
                            val eShift = IntInf.div (e0, dCan)
                            val eCan = IntInf.- (e0, IntInf.* (eShift, dCan))
                            val bCan = IntInf.- (IntInf.~ bNeg, IntInf.* (eShift, aCan))
                            val wCInf = IntInf.fromInt wC
                            val cStab = IntInf.~ (IntInf.* (IntInf.* (dCan, dCan), wCInf))
                            val dStab = IntInf.+ (i1, IntInf.* (IntInf.* (aCan, dCan), wCInf))
                            val (g, chi) = #nebentypus p
                            val cf = charFieldOf (g, chi)
                            val rChi = ZnStar.charEvalRat (g, chi, dStab)
                            fun fracRat r =
                              let val fl = Rational.floor r
                              in Rational.- (r, Rational.fromIntInf fl) end
                            val alphaC =
                              if isIntegralWeight w then rChi
                              else
                                let
                                  val mHalf = (twoWeight w - 1) div 2
                                  val sym = ArithFn.kronecker (cStab, dStab)
                                  val dMod4 = IntInf.toInt (IntInf.mod (dStab, i4))
                                  val epsInvPh = if dMod4 = 1 then Rational.zero else Rational.make (i3, i4)
                                  val symPh = if sym = 1 then Rational.zero else Rational.make (i1, i2)
                                  val neg4Ph = if mHalf mod 2 = 0 orelse dMod4 = 1 then Rational.zero else Rational.make (i1, i2)
                                in
                                  fracRat (Rational.+ (rChi, Rational.+ (epsInvPh, Rational.+ (symPh, neg4Ph))))
                                end
                            val prec = 128
                            val (_, fpF) = params f
                            val root =
                              if not (#isRat cf) andalso fpF = #poly cf then
                                let
                                  val ang = RealBall.mul prec (RealConst.tau prec,
                                              RealBall.fromRational prec (Rational.make (i1, IntInf.fromInt (#order cf))))
                                in
                                  ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                                end
                              else Vector.sub (embed prec (f, NONE), 0)
                            val dF = Real.fromInt (IntInf.toInt dCan)
                            val wF = Real.fromInt wC
                            val y2Max = Real.min (1.5 * wF, 16.0 / (dF * dF))
                            val y2Rat = Rational.make (IntInf.fromInt (Int.max (1, Real.round (y2Max * 10000.0))), IntInf.fromInt 10000)
                            val y1Rat = Rational.* (Rational.make (IntInf.fromInt 7, IntInf.fromInt 10), y2Rat)
                            val dyReal = RealBall.toReal (RealBall.fromRational prec (Rational.- (y2Rat, y1Rat)))
                            val aB = ComplexBall.fromIntInf aCan
                            val bB = ComplexBall.fromIntInf bCan
                            val dB = ComplexBall.fromIntInf dCan
                            val eB = ComplexBall.fromIntInf eCan
                            val wRat = RealBall.fromRational prec w
                            val twoPi = RealConst.tau prec
                            fun evalAt (xOffReal : Real.real, yRat : Rational.t) : Real.real =
                              let
                                val tau = ComplexBall.rect (RealBall.fromRational prec
                                            (Rational.+ (Rational.make (IntInf.~ eCan, dCan),
                                                         Rational.make (IntInf.fromInt (Real.round (xOffReal * 100.0)), IntInf.fromInt (100 * IntInf.toInt dCan)))),
                                            RealBall.fromRational prec yRat)
                                val den = ComplexBall.add prec (ComplexBall.mul prec (dB, tau), eB)
                                val mTau = ComplexBall.divide prec (ComplexBall.add prec (ComplexBall.mul prec (aB, tau), bB), den)
                                val logQ = RealBall.mul prec (twoPi, ComplexBall.im mTau)
                                val nt =
                                  case RealBall.ceil (RealBall.divide prec (RealBall.fromInt 100, logQ)) of
                                    SOME tv => Int.min (1000, Int.max (60, IntInf.toInt tv))
                                  | NONE => 250
                                val fVal = evalFormUpperHalf (prec, f, root, mTau, nt)
                                val jPow = ComplexElem.powReal prec (den, wRat)
                                val res = ComplexBall.divide prec (fVal, jPow)
                                val re = RealBall.toReal (ComplexBall.re res)
                                val im = RealBall.toReal (ComplexBall.im res)
                              in
                                Math.sqrt (re * re + im * im)
                              end
                            fun findSlope xOff =
                              let
                                val v1 = evalAt (xOff, y1Rat)
                                val v2 = evalAt (xOff, y2Rat)
                              in
                                if (v1 < 1.0e~40 orelse v2 < 1.0e~40) andalso xOff < 0.25 then
                                  findSlope (xOff + 0.07)
                                else
                                  let
                                    val slope = (Math.ln v1 - Math.ln v2) / (2.0 * Math.pi * dyReal)
                                    val n0 = Real.round (slope * wF - RealBall.toReal (RealBall.fromRational prec alphaC))
                                    val n0Inf = IntInf.fromInt n0
                                  in
                                    Rational.+ (Rational.make (n0Inf, wCInf),
                                                Rational./ (alphaC, Rational.fromIntInf wCInf))
                                  end
                              end
                          in
                            findSlope 0.0
                          end
                      in
                        if d0Can = 1 orelse gcdInt (d0Can, qHall) = 1 then
                          (let
                             val ad = atkinInit (Space s, qHall)
                             val wf = atkin (ad, f)
                             val ordW = ordInfinity (wf, bSturm)
                           in
                             Rational.make (IntInf.fromInt ordW, IntInf.fromInt qHall)
                           end handle MathError.Error _ => computeViaMc ())
                        else
                          computeViaMc ()
                      end
                  end
              end
    end
end
