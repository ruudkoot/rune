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

  fun safeToInt (oper : string, x : IntInf.int) : int =
    IntInf.toInt x
    handle Overflow =>
      MathError.raiseError (MathError.Budget, oper, "integer value exceeds machine int range")

  fun clampInfToInt (lo : int, hi : int, x : IntInf.int) : int =
    let
      val loInf = IntInf.fromInt lo
      val hiInf = IntInf.fromInt hi
    in
      if IntInf.<= (x, loInf) then lo
      else if IntInf.>= (x, hiInf) then hi
      else IntInf.toInt x
    end

  fun gcdInfInt (x : IntInf.int, n : int) : int =
    IntInf.toInt (FactorInt.gcd (IntInf.abs x, IntInf.fromInt n))

  fun twoWeight (w : Rational.t) : int =
    safeToInt ("ModForm.twoWeight", Rational.num (Rational.* (w, Rational.fromInt 2)))

  fun ceilWeight (w : Rational.t) : int =
    if Rational.den w = i1 then safeToInt ("ModForm.ceilWeight", Rational.num w)
    else safeToInt ("ModForm.ceilWeight", IntInf.div (IntInf.+ (Rational.num w, i1), i2))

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
            let
              val num2 = Rational.* (r, Rational.fromInt 2)
            in
              if Rational.den num2 <> i1 then
                MathError.raiseError (MathError.Domain, "ModForm.evalChiField",
                  "character value does not lie in rational field")
              else if Rational.isZero r then RatPoly.one
              else RatPoly.const (Rational.fromInt ~1)
            end
          else
            let
              val ord = #order cf
              val ordInf = IntInf.fromInt ord
              val prod = Rational.* (r, Rational.fromInt ord)
              val denP = Rational.den prod
            in
              if denP = i1 then
                let
                  val eRaw = IntInf.toInt (IntInf.mod (Rational.num prod, ordInf))
                  val p = RatPoly.pow (RatPoly.x, eRaw)
                in
                  #2 (RatPoly.divRem (p, #rpoly cf))
                end
              else if denP = i2 andalso ord mod 2 = 1 then
                let
                  val eShift = IntInf.div (IntInf.- (Rational.num prod, ordInf), i2)
                  val eRaw = IntInf.toInt (IntInf.mod (eShift, ordInf))
                  val p = RatPoly.neg (RatPoly.pow (RatPoly.x, eRaw))
                in
                  #2 (RatPoly.divRem (p, #rpoly cf))
                end
              else
                MathError.raiseError (MathError.Domain, "ModForm.evalChiField",
                  "character value does not lie in target cyclotomic field")
            end
        end
    end

  fun embedCycloOpt (cfSrc : char_field, cfDst : char_field) : (RatPoly.t -> RatPoly.t) option =
    if #isRat cfSrc then
      SOME (fn rp => RatPoly.const (RatPoly.coeff (rp, 0)))
    else if #poly cfSrc = #poly cfDst then
      SOME (fn rp => rp)
    else if #isRat cfDst then NONE
    else
      let
        val oSrc = #order cfSrc
        val oDst = #order cfDst
      in
        if oDst mod oSrc = 0 then
          let
            val kPow = oDst div oSrc
            val img = #2 (RatPoly.divRem (RatPoly.pow (RatPoly.x, kPow), #rpoly cfDst))
          in
            SOME (fn rp => #2 (RatPoly.divRem (RatPoly.subst (rp, img), #rpoly cfDst)))
          end
        else if oSrc mod 2 = 0 andalso oDst mod 2 = 1 andalso oDst mod (oSrc div 2) = 0 then
          let
            val h = oSrc div 2
            val kPow = ((oDst div h) * ((h + 1) div 2)) mod oDst
            val img = #2 (RatPoly.divRem (RatPoly.neg (RatPoly.pow (RatPoly.x, kPow)), #rpoly cfDst))
          in
            SOME (fn rp => #2 (RatPoly.divRem (RatPoly.subst (rp, img), #rpoly cfDst)))
          end
        else NONE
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
            val cyc = AbelianGroup.invariants ab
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
      else
        let
          val _ = safeToInt (oper, Rational.num (Rational.* (w, Rational.fromInt 2)))
        in
          if gMod = nInf then
            p
          else if IntInf.mod (nInf, gMod) = i0 then
            {level = n, weight = w, nebentypus = ZnStar.charInduce (g, chi, nInf)}
          else
            MathError.raiseError (MathError.Domain, oper, "character modulus does not divide level")
        end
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
      val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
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
      val d0 = case cusp of NONE => n | SOME r => gcdInfInt (Rational.den r, n)
      val nDivD = n div d0
      val lcmD = lcmInt (d0, nDivD)
    in
      if isIntegralWeight w then
        (lcmD mod f = 0)
      else if n mod 4 <> 0 then false
      else
        let
          val r2 = valuationInt (n, 2)
          val s2 = valuationInt (f, 2)
          val j2 = valuationInt (d0, 2)
          val p2N = IntInf.toInt (powInf (i2, r2))
          val p2F = IntInf.toInt (powInf (i2, s2))
          val p2D = IntInf.toInt (powInf (i2, j2))
          val nOdd = n div p2N
          val fOdd = f div p2F
          val dOdd = d0 div p2D
          val regOdd = (lcmInt (dOdd, nOdd div dOdd) mod fOdd = 0)
          val reg2 =
            if r2 = 2 then j2 <> 1
            else if r2 = 3 then (if s2 = 3 then j2 <> 2 else j2 <> 1)
            else Int.max (j2, r2 - j2) >= s2
        in
          regOdd andalso reg2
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
              val remInf = IntInf.fromInt (m div t)
              val xt = kroneckerChar (tInf, n)
              val prodC = mulChars (n, (g, chi), xt)
              val rInf = ZnStar.charConductor prodC
              val r2Inf = IntInf.* (rInf, rInf)
            in
              if IntInf.mod (remInf, r2Inf) = i0 then
                countForT (idx + 1, acc + 1)
              else countForT (idx + 1, acc)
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

  (* Solve A * X = B for rectangular rational matrices via Magma row-convention inverseImage. *)
  fun ratSolveRectRight (a : RatMat.t, b : RatMat.t) : RatMat.t option =
    Option.map RatMat.transpose (RatMat.inverseImage (RatMat.transpose a, RatMat.transpose b))

  (* Solve A * X = B for rectangular MatCtx matrices via Magma row-convention inverseImage. *)
  fun matCtxSolveRectRight (ctx : 'a RingCtx.field_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : 'a MatCtx.mat option =
    let
      val ma = Vector.length a
      val na = if ma = 0 then 0 else Vector.length (Vector.sub (a, 0))
      val mb = Vector.length b
      val nb = if mb = 0 then 0 else Vector.length (Vector.sub (b, 0))
    in
      if ma <> mb then
        MathError.raiseError (MathError.DimensionMismatch, "ModForm.matCtxSolveRectRight", "row counts differ")
      else if ma = 0 then
        SOME (Vector.tabulate (na, fn _ => Vector.tabulate (nb, fn _ => #zero (#ring ctx))))
      else if nb = 0 then
        SOME (Vector.tabulate (na, fn _ => Vector.fromList []))
      else if na = 0 then
        let
          val isZ = #isZero (#ring ctx)
          val allZero = Vector.all (fn row => Vector.all isZ row) b
        in
          if allZero then SOME (Vector.fromList []) else NONE
        end
      else
        Option.map MatCtx.transpose (MatCtx.inverseImage ctx (MatCtx.transpose a, MatCtx.transpose b))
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

  fun genBernoulliKron (k : int, dFund : IntInf.int) : Rational.t =
    let
      val fInf = IntInf.abs dFund
      val f = IntInf.toInt fInf
    in
      if f = 1 then Comb.bernFrac k
      else
        let
          val fPow = powRat (Rational.fromInt f, k - 1)
          fun sumLoop (a, acc) =
            if a >= f then acc
            else
              let
                val kr = ArithFn.kronecker (dFund, IntInf.fromInt a)
              in
                if kr = 0 then sumLoop (a + 1, acc)
                else
                  let
                    val bk = polyBernoulli (k, Rational.make (IntInf.fromInt a, fInf))
                    val term = if kr > 0 then bk else Rational.~ bk
                  in
                    sumLoop (a + 1, Rational.+ (acc, term))
                  end
              end
        in
          Rational.* (fPow, sumLoop (1, Rational.zero))
        end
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
                    val bRD = genBernoulliKron (r, dFund)
                    val lVal = Rational./ (Rational.~ bRD, Rational.fromInt r)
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
              val fInt = safeToInt ("ModForm.theta", f)
              val isOdd = ZnStar.charIsOdd (g, psi)
              val nu = if isOdd then 1 else 0
              val w = Rational.make (IntInf.fromInt (1 + 2 * nu), i2)
              val lvl = safeToInt ("ModForm.theta", IntInf.* (i4, IntInf.* (f, f)))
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
        val m1Inf = ZnStar.modulus g1
        val m2Inf = ZnStar.modulus g2
        val m1 = safeToInt ("ModForm.eisenstein", m1Inf)
        val m2 = safeToInt ("ModForm.eisenstein", m2Inf)
        val lvl = safeToInt ("ModForm.eisenstein", IntInf.* (m1Inf, m2Inf))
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
        val sumRInf = List.foldl (fn ((_, r), s) => IntInf.+ (s, IntInf.fromInt r)) i0 merged
        val sumDRInf = List.foldl (fn ((d, r), s) => IntInf.+ (s, IntInf.* (IntInf.fromInt d, IntInf.fromInt r))) i0 merged
      in
        if IntInf.mod (sumDRInf, i24) <> i0 orelse IntInf.< (sumDRInf, i0) then
          MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo",
            "sum(d_i * r_i) must be a non-negative multiple of 24")
        else if IntInf.< (sumRInf, i0) then
          MathError.raiseError (MathError.Domain, "ModForm.fromEtaQuo", "weight must be >= 0")
        else
          let
            val valN = safeToInt ("ModForm.fromEtaQuo", IntInf.div (sumDRInf, i24))
            val sumR = safeToInt ("ModForm.fromEtaQuo", sumRInf)
            val w = Rational.make (sumRInf, i2)
            val l0Inf = List.foldl (fn ((d, _), acc) => FactorInt.lcm (acc, IntInf.fromInt d)) i1 merged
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
            val okSum0 = List.foldl (fn ((d, r), s) =>
              IntInf.+ (s, IntInf.* (IntInf.div (l0Inf, IntInf.fromInt d), IntInf.fromInt r))) i0 merged
            val m24 = IntInf.div (i24, FactorInt.gcd (i24, IntInf.abs okSum0))
            val m4 = if sumR mod 2 = 0 then i1 else IntInf.div (i4, FactorInt.gcd (i4, l0Inf))
            val mNeb = IntInf.div (nebCond, FactorInt.gcd (nebCond, l0Inf))
            val mMult = FactorInt.lcm (m24, FactorInt.lcm (m4, mNeb))
            val lvl = safeToInt ("ModForm.fromEtaQuo", IntInf.* (mMult, l0Inf))
            (* Ligozat cusp holomorphicity check *)
            val lvlDivs = FactorInt.divisors (IntInf.fromInt lvl)
            fun checkCusp idx =
              if idx >= Vector.length lvlDivs then true
              else
                let
                  val c = IntInf.toInt (Vector.sub (lvlDivs, idx))
                  val s = List.foldl (fn ((d, r), acc) =>
                    let val gInf = IntInf.fromInt (gcdInt (c, d))
                    in Rational.+ (acc, Rational.make (IntInf.* (IntInf.* (gInf, gInf), IntInf.fromInt r), IntInf.fromInt d)) end)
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
                  val cArr = Array.array (deg + 1, i0)
                  val () = List.app (fn (d, r) =>
                    let
                      val rd = IntInf.* (IntInf.fromInt r, IntInf.fromInt d)
                      fun loopK k =
                        let val dk = d * k
                        in
                          if dk > deg then ()
                          else
                            let
                              val term = IntInf.* (rd, IntInf.fromInt k)
                              fun loopMult idx =
                                if idx > deg then ()
                                else (Array.update (cArr, idx, IntInf.+ (Array.sub (cArr, idx), term));
                                      loopMult (idx + dk))
                            in
                              loopMult dk;
                              loopK (k + 1)
                            end
                        end
                    in
                      loopK 1
                    end) merged
                  val arr = Array.array (deg + 1, i0)
                  val () = Array.update (arr, 0, i1)
                  fun fill nIdx =
                    if nIdx > deg then ()
                    else
                      let
                        fun sumJ (j, acc) =
                          if j > nIdx then acc
                          else
                            let val cj = Array.sub (cArr, j)
                            in
                              if cj = i0 then sumJ (j + 1, acc)
                              else sumJ (j + 1, IntInf.+ (acc, IntInf.* (cj, Array.sub (arr, nIdx - j))))
                            end
                        val num = IntInf.~ (sumJ (1, i0))
                      in
                        Array.update (arr, nIdx, IntInf.quot (num, IntInf.fromInt nIdx));
                        fill (nIdx + 1)
                      end
                  val () = fill 1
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
          val expMod =
            if #isRat cf then (if #order cf = 2 then 2 else 1)
            else #order cf
          val yPows =
            if #isRat cf then Vector.fromList [RatPoly.one]
            else Vector.tabulate (expMod, fn e =>
              #2 (RatPoly.divRem (RatPoly.pow (RatPoly.x, e), #rpoly cf)))
          fun evalChiExp (x : IntInf.int) : int =
            if FactorInt.gcd (x, nInf) <> i1 then ~1
            else
              let val r = ZnStar.charEvalRat (g, chi, x)
              in
                if #isRat cf then
                  if Rational.isZero r then 0 else 1
                else IntInf.toInt (Rational.num (Rational.* (r, Rational.fromInt (#order cf))))
              end
          val chiExpTabOpt : int vector option =
            if n <= 20000 then SOME (Vector.tabulate (n, fn y => evalChiExp (IntInf.fromInt y)))
            else NONE
          fun evalChiFast (x : IntInf.int) : int =
            case chiExpTabOpt of
              SOME tab => Vector.sub (tab, IntInf.toInt (IntInf.mod (x, nInf)))
            | NONE => evalChiExp x
          (* Precompute local modular roots for p^r || N: fast table *)
          fun evalLocalExp (z : IntInf.int, pr : IntInf.int) : int =
            if FactorInt.gcd (z, pr) <> i1 then ~1
            else
              let val y = crtPair (z, pr, i1, IntInf.div (nInf, pr))
              in evalChiFast y end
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
              val tab = Vector.tabulate (prInt, fn z => evalLocalExp (IntInf.fromInt z, pr))
              val rootsTabOpt =
                if prInt <= 4096 then
                  let
                    val buckets = Array.array (2 * prInt, [] : int list)
                    fun fillSd sd =
                      if sd > 1 then ()
                      else
                        let
                          fun fillX x =
                            if x >= prInt then ()
                            else
                              let
                                val md = ((sd * x - x * x) mod prInt + prInt) mod prInt
                                val key = sd * prInt + md
                              in
                                Array.update (buckets, key, x :: Array.sub (buckets, key));
                                fillX (x + 1)
                              end
                        in
                          fillX 0;
                          fillSd (sd + 1)
                        end
                  in
                    fillSd 0;
                    SOME (Array.vector buckets)
                  end
                else NONE
            in
              (p, r, pr, prInt, tab, rootsTabOpt)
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
          val classArr : int array = Array.array (maxD + 1, 0)
          val () =
            let
              val bMaxAll = IntInf.toInt (isqrtFloor (IntInf.fromInt (maxD div 3)))
              fun loopB b =
                if b > bMaxAll then ()
                else
                  let
                    val bSq = b * b
                    val aStart = Int.max (1, b)
                    val aMax = IntInf.toInt (isqrtFloor (IntInf.fromInt ((maxD + bSq) div 4)))
                    fun loopA a =
                      if a > aMax then ()
                      else
                        let
                          val gab = gcdInt (a, b)
                          val fourA = 4 * a
                          val cMax = (maxD + bSq) div fourA
                          fun loopC c =
                            if c > cMax then ()
                            else
                              let
                                val ok = gab = 1 orelse gcdInt (gab, c) = 1
                              in
                                if ok then
                                  let
                                    val dIdx = fourA * c - bSq
                                    val inc = if b = 0 orelse b = a orelse a = c then 1 else 2
                                  in
                                    Array.update (classArr, dIdx, Array.sub (classArr, dIdx) + inc)
                                  end
                                else ();
                                loopC (c + 1)
                              end
                        in
                          loopC a;
                          loopA (a + 1)
                        end
                  in
                    loopA aStart;
                    loopB (b + 1)
                  end
            in
              loopB 0
            end
          fun getClassNo (d : IntInf.int) : IntInf.int =
            IntInf.fromInt (Array.sub (classArr, IntInf.toInt (IntInf.~ d)))
          val maxF0 = IntInf.toInt (isqrtFloor (IntInf.fromInt maxD)) + 2
          val divsFCache : IntInf.int vector option array = Array.array (maxF0, NONE)
          fun getDivsF (f0 : int) : IntInf.int vector =
            case Array.sub (divsFCache, f0) of
              SOME v => v
            | NONE =>
                let val v = FactorInt.divisors (IntInf.fromInt f0)
                in Array.update (divsFCache, f0, SOME v); v end
          val accAll = Array.array ((maxM + 1) * expMod, i0)
          fun addAcc (m : int, e : int, delta : IntInf.int) : unit =
            let val idx = m * expMod + e
            in Array.update (accAll, idx, IntInf.+ (Array.sub (accAll, idx), delta)) end
          (* A1 batch: m = s^2 *)
          val () =
            let
              val k1Mu = IntInf.* (IntInf.fromInt (k - 1), muN)
              fun loopS s =
                let val m = s * s
                in
                  if m > maxM then ()
                  else
                    let val sInf = IntInf.fromInt s
                    in
                      if FactorInt.gcd (sInf, nInf) = i1 then
                        let val e = evalChiExp sInf
                        in
                          if e >= 0 then
                            let val sPow = if k = 2 then i1 else powInf (sInf, k - 2)
                            in addAcc (m, e, IntInf.* (k1Mu, sPow)) end
                          else ()
                        end
                      else ();
                      loopS (s + 1)
                    end
                end
            in
              loopS 1
            end
          (* A2 batch: outer loop over dPos = 4*m - t^2 in {0, 3} mod 4 *)
          val () =
            let
              val negSign = if k mod 2 = 0 then 1 else ~1
              fun loopD dPos =
                if dPos > maxD then ()
                else
                  let
                    val kSq = Array.sub (maxSq, dPos)
                    val coreNeg = ~(dPos div (kSq * kSq))
                    val coreMod4 = ((coreNeg mod 4) + 4) mod 4
                    val (d0, f0Int) =
                      if coreMod4 = 0 orelse coreMod4 = 1 then (coreNeg, kSq)
                      else (4 * coreNeg, kSq div 2)
                    val divsF = getDivsF f0Int
                    val tStart = if dPos mod 4 = 0 then 0 else 1
                    fun loopF fIdx =
                      if fIdx >= Vector.length divsF then ()
                      else
                        let
                          val fInf = Vector.sub (divsF, fIdx)
                          val fInt = IntInf.toInt fInf
                          val multF = f0Int div fInt
                          val dInt = d0 * multF * multF
                          val dMod4 = ((dInt mod 4) + 4) mod 4
                        in
                          if dMod4 <> 0 andalso dMod4 <> 1 then loopF (fIdx + 1)
                          else
                            let
                              val dInf = IntInf.fromInt dInt
                              val wMult = if dInt = ~3 then i2
                                          else if dInt = ~4 then i3
                                          else IntInf.fromInt 6
                              val hBase = IntInf.* (getClassNo dInf, wMult)
                              val sdInt = if dInt mod 2 = 0 then 0 else 1
                              val sdInf = IntInf.fromInt sdInt
                              val mdInf = IntInf.div (IntInf.- (IntInf.* (sdInf, sdInf), dInf), i4)
                              (* Precompute shift terms for each prime factor (independent of t!) *)
                              fun buildPrimeSpecs ([], acc) = SOME (List.rev acc)
                                | buildPrimeSpecs ((p, r, pr, prInt, tab, rootsTabOpt) :: rest, acc) =
                                    let
                                      val pInt = IntInf.toInt p
                                      val b = valuationInt (fInt, pInt)
                                      val mr = if r > b then powInf (p, r - b) else i1
                                      val mrInt = IntInf.toInt mr
                                      val xs : int list =
                                        case (b = 0, rootsTabOpt) of
                                          (true, SOME rTab) =>
                                            let val mdInt = IntInf.toInt (IntInf.mod (mdInf, mr))
                                            in Vector.sub (rTab, sdInt * prInt + mdInt) end
                                        | _ =>
                                            if prInt <= 4000 andalso mrInt <= 4000 then
                                              let
                                                val mdInt = IntInf.toInt (IntInf.mod (mdInf, mr))
                                                fun goX (xInt, accX) =
                                                  if xInt >= prInt then accX
                                                  else if (xInt * xInt - sdInt * xInt + mdInt) mod mrInt = 0 then
                                                    goX (xInt + 1, xInt :: accX)
                                                  else goX (xInt + 1, accX)
                                              in
                                                goX (0, [])
                                              end
                                            else
                                              let
                                                fun goX (xInt, accX) =
                                                  if xInt >= prInt then accX
                                                  else
                                                    let
                                                      val xInf = IntInf.fromInt xInt
                                                      val pv = IntInf.+ (IntInf.- (IntInf.* (xInf, xInf), IntInf.* (sdInf, xInf)), mdInf)
                                                    in
                                                      if IntInf.mod (pv, mr) = i0 then goX (xInt + 1, xInt :: accX)
                                                      else goX (xInt + 1, accX)
                                                    end
                                              in
                                                goX (0, [])
                                              end
                                      val baseList : (IntInf.int * int) list =
                                        List.map (fn xInt =>
                                          let
                                            val sh =
                                              if prInt <= 4000 andalso fInt <= 4000 then
                                                ((fInt * (sdInt - xInt)) mod prInt + prInt) mod prInt
                                              else
                                                IntInf.toInt (IntInf.mod (IntInf.* (fInf, IntInf.- (sdInf, IntInf.fromInt xInt)), pr))
                                          in
                                            (i1, sh)
                                          end) xs
                                      val fullList =
                                        if b >= r then (powInf (p, r - 1), 0) :: baseList
                                        else baseList
                                    in
                                      if List.null fullList then NONE
                                      else buildPrimeSpecs (rest, (prInt, tab, fullList) :: acc)
                                    end
                            in
                              case buildPrimeSpecs (faNPre, []) of
                                NONE => loopF (fIdx + 1)
                              | SOME specs =>
                                  let
                                    fun evalAtUd (udInt : int) : (IntInf.int * int) list =
                                      let
                                        fun foldSpec ([], accP) = accP
                                          | foldSpec ((prInt, tab, shifts) :: rest, accP) =
                                              let
                                                val udMod = ((udInt mod prInt) + prInt) mod prInt
                                                val sP = List.mapPartial (fn (c, sh) =>
                                                  let
                                                    val zInt =
                                                      let val s = udMod + sh
                                                      in if s >= prInt then s - prInt else s end
                                                    val e = Vector.sub (tab, zInt)
                                                  in
                                                    if e < 0 then NONE else SOME (c, e)
                                                  end) shifts
                                              in
                                                if List.null sP then []
                                                else if List.null rest andalso (case accP of [(c, 0)] => c = i1 | _ => false) then sP
                                                else
                                                  let
                                                    val nxt = List.concat (List.map (fn (c1, e1) =>
                                                      List.map (fn (c2, e2) => (IntInf.* (c1, c2), (e1 + e2) mod expMod)) sP) accP)
                                                  in
                                                    foldSpec (rest, nxt)
                                                  end
                                              end
                                      in
                                        foldSpec (specs, [(i1, 0)])
                                      end
                                    fun loopT tInt =
                                      let val sqT = tInt * tInt
                                      in
                                        if dPos + sqT > maxD then ()
                                        else
                                          let
                                            val m = (dPos + sqT) div 4
                                            val pk =
                                              if k = 2 then i1
                                              else if k = 3 then IntInf.fromInt tInt
                                              else chebP (IntInf.fromInt tInt, IntInf.fromInt m)
                                            val hPos = IntInf.* (hBase, pk)
                                            val udPos = (tInt - fInt * sdInt) div 2
                                            val pcPos = evalAtUd udPos
                                            val () = List.app (fn (c, e) =>
                                              addAcc (m, e, IntInf.~ (IntInf.* (hPos, c)))) pcPos
                                            val () =
                                              if tInt > 0 then
                                                let
                                                  val udNeg = (~tInt - fInt * sdInt) div 2
                                                  val pcNeg = evalAtUd udNeg
                                                  val hNeg = if negSign = 1 then hPos else IntInf.~ hPos
                                                in
                                                  List.app (fn (c, e) =>
                                                    addAcc (m, e, IntInf.~ (IntInf.* (hNeg, c)))) pcNeg
                                                end
                                              else ()
                                          in
                                            loopT (tInt + 2)
                                          end
                                      end
                                  in
                                    loopT tStart;
                                    loopF (fIdx + 1)
                                  end
                            end
                        end
                    val nextD = if dPos mod 4 = 3 then dPos + 1 else dPos + 3
                  in
                    loopF 0;
                    loopD nextD
                  end
            in
              loopD 3
            end
          (* A3 batch: loop d1 = 1 .. maxM, d2 = 1 .. maxM div d1 *)
          val () =
            let
              val i6 = IntInf.fromInt 6
              val divsNInfo = List.mapPartial (fn c =>
                let
                  val nDivC = IntInf.div (nInf, c)
                  val gC = FactorInt.gcd (c, nDivC)
                  val lC = IntInf.div (nInf, gC)
                in
                  if IntInf.mod (lC, cond) = i0 then
                    let
                      val cRed = IntInf.div (c, gC)
                      val nRed = IntInf.div (nDivC, gC)
                      val {u, ...} = FactorInt.gcdExt (cRed, nRed)
                      val uPos = let val r = IntInf.rem (u, nRed) in if IntInf.< (r, i0) then IntInf.+ (r, nRed) else r end
                      val phiG = ArithFn.eulerPhi gC
                    in
                      SOME (c, IntInf.toInt c, IntInf.toInt gC, gC, nRed, IntInf.toInt nRed, uPos, IntInf.toInt uPos, IntInf.* (i6, phiG))
                    end
                  else NONE
                end) (Vector.foldr op:: [] divsN)
              fun loopD1 d1 =
                if d1 > maxM then ()
                else
                  let
                    val d1Inf = IntInf.fromInt d1
                    val d2Max = maxM div d1
                    fun loopD2 d2 =
                      if d2 > d2Max then ()
                      else
                        let
                          val m = d1 * d2
                          val d2Inf = IntInf.fromInt d2
                          val mn = if k = 2 then IntInf.fromInt (Int.min (d1, d2))
                                   else powInf (IntInf.fromInt (Int.min (d1, d2)), k - 1)
                          val () = List.app (fn (cInf, cInt, gCInt, gCInf, nRed, nRedInt, uPos, uPosInt, sixPhiG) =>
                            if (d2 - d1) mod gCInt = 0 then
                              let
                                val e =
                                  case (n <= 10000, chiExpTabOpt) of
                                    (true, SOME tab) =>
                                      let
                                        val stepMod = ((d2 - d1) div gCInt) mod nRedInt
                                        val tInt = ((stepMod * uPosInt) mod nRedInt + nRedInt) mod nRedInt
                                        val yInt = ((d1 + cInt * tInt) mod n + n) mod n
                                      in
                                        Vector.sub (tab, yInt)
                                      end
                                  | _ =>
                                      let
                                        val step = IntInf.div (IntInf.- (d2Inf, d1Inf), gCInf)
                                        val t = IntInf.mod (IntInf.* (step, uPos), nRed)
                                        val y = IntInf.mod (IntInf.+ (d1Inf, IntInf.* (cInf, t)), nInf)
                                      in
                                        evalChiFast y
                                      end
                              in
                                if e >= 0 then
                                  addAcc (m, e, IntInf.~ (IntInf.* (mn, sixPhiG)))
                                else ()
                              end
                            else ()) divsNInfo
                        in
                          loopD2 (d2 + 1)
                        end
                  in
                    loopD2 1;
                    loopD1 (d1 + 1)
                  end
            in
              if List.null divsNInfo then () else loopD1 1
            end
          (* A4 batch *)
          val () =
            if k = 2 andalso cond = i1 then
              let
                val i12 = IntInf.fromInt 12
                fun loopD1 d1 =
                  if d1 > maxM then ()
                  else
                    let
                      val () =
                        if FactorInt.gcd (nInf, IntInf.fromInt d1) = i1 then
                          let
                            val qMax = maxM div d1
                            fun loopQ q =
                              if q > qMax then ()
                              else (addAcc (d1 * q, 0, IntInf.* (i12, IntInf.fromInt q)); loopQ (q + 1))
                          in loopQ 1 end
                        else ()
                    in
                      loopD1 (d1 + 1)
                    end
              in
                loopD1 1
              end
            else ()
          val i12Div = IntInf.fromInt 12
        in
          Vector.tabulate (maxM + 1, fn m =>
            if m = 0 then RatPoly.zero
            else
              let val base = m * expMod
              in
                if expMod = 1 then
                  RatPoly.const (Rational.make (Array.sub (accAll, base), i12Div))
                else if #isRat cf then
                  RatPoly.const (Rational.make (IntInf.- (Array.sub (accAll, base), Array.sub (accAll, base + 1)), i12Div))
                else
                  let
                    fun buildE (e, acc) =
                      if e >= expMod then acc
                      else
                        let val v = Array.sub (accAll, base + e)
                        in
                          if v = i0 then buildE (e + 1, acc)
                          else buildE (e + 1, addF (acc, RatPoly.scale (Rational.make (v, i12Div), Vector.sub (yPows, e))))
                        end
                  in
                    buildE (0, RatPoly.zero)
                  end
              end)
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

  (* ---- Forward declarations / mutual space & dimension engine ---- *)

  fun sturmBoundRaw (n : int, w : Rational.t) : int =
    if Rational.sign w < 0 then 0
    else
      let
        val mu = muGamma0 n
        val kCeil = IntInf.fromInt (ceilWeight w)
      in
        safeToInt ("ModForm.sturm", IntInf.div (IntInf.* (mu, kCeil), i12))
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
                    val dPow = powRat (Rational.fromIntInf d, k - 1)
                    val term = RatPoly.scale (dPow, evalChiField (cf, g, chi, d))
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
                      val idx = (r div dInt) * (m div dInt)
                      val chD = evalChiField (cf, g, chi, d)
                      val dPow = powRat (Rational.fromIntInf d, k - 1)
                      val term = mulF (RatPoly.scale (dPow, chD),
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

  (* Apply T_{p^2} (or T_{m^2}) in half-integral weight over arbitrary coefficient field ctx *)
  fun applyHeckeHalfPrimeSqCtx (n : int, r : int, ctx : RatPoly.t RingCtx.field_ctx,
                                evalChi : IntInf.int -> RatPoly.t,
                                aVec : RatPoly.t vector, p : int, maxOut : int)
        : RatPoly.t vector =
    let
      val pInf = IntInf.fromInt p
      val p2 = safeToInt ("ModForm.hecke", IntInf.* (pInf, pInf))
    in
      if n mod p = 0 then
        Vector.tabulate (maxOut + 1, fn m => Vector.sub (aVec, p2 * m))
      else
        let
          val addF = #add (#ring ctx)
          val mulF = #mul (#ring ctx)
          val chiP = evalChi pInf
          val chiP2 = mulF (chiP, chiP)
          val sgnR = if r mod 2 = 0 then i1 else IntInf.~ i1
          val pRat = Rational.fromIntInf pInf
          val pPow1 = powRat (pRat, r - 1)
          val pPow2 = powRat (pRat, 2 * r - 1)
        in
          Vector.tabulate (maxOut + 1, fn m =>
            if m = 0 then
              let
                val a0 = Vector.sub (aVec, 0)
                val factor = addF (RatPoly.one, RatPoly.scale (pPow2, chiP2))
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
                    mulF (RatPoly.scale (Rational.* (Rational.fromInt kron, pPow1), chiP),
                          Vector.sub (aVec, m))
                val t3 =
                  if m mod p2 = 0 then
                    mulF (RatPoly.scale (pPow2, chiP2),
                          Vector.sub (aVec, m div p2))
                  else RatPoly.zero
              in
                addF (t1, addF (t2, t3))
              end)
        end
    end

  fun applyHeckeHalfToVecCtx (n : int, r : int, ctx : RatPoly.t RingCtx.field_ctx,
                              evalChi : IntInf.int -> RatPoly.t,
                              genSrc : int -> RatPoly.t vector, m : int, maxOut : int)
        : RatPoly.t vector =
    let
      val isq =
        if m < 1 then ~1
        else
          let
            val mInf = IntInf.fromInt m
            fun search (lo, hi) =
              if IntInf.> (lo, hi) then ~1
              else
                let
                  val mid = IntInf.div (IntInf.+ (lo, hi), i2)
                  val sq = IntInf.* (mid, mid)
                in
                  if sq = mInf then IntInf.toInt mid
                  else if IntInf.< (sq, mInf) then search (IntInf.+ (mid, i1), hi)
                  else search (lo, IntInf.- (mid, i1))
                end
          in
            search (i1, mInf)
          end
    in
      if isq < 0 then Vector.tabulate (maxOut + 1, fn _ => RatPoly.zero)
      else if isq = 1 then genSrc maxOut
      else
        let
          val {factors, ...} = FactorInt.factorInt (IntInf.fromInt isq)
          val subF = #sub (#ring ctx)
          val mulF = #mul (#ring ctx)
          fun applyPP (p : int, e : int, need : int, src : int -> RatPoly.t vector) : RatPoly.t vector =
            if e = 0 then src need
            else if e = 1 then
              let
                val pInf = IntInf.fromInt p
                val maxIn = safeToInt ("ModForm.hecke", IntInf.* (IntInf.* (pInf, pInf), IntInf.fromInt need))
                val big = src maxIn
              in
                applyHeckeHalfPrimeSqCtx (n, r, ctx, evalChi, big, p, need)
              end
            else if n mod p = 0 then
              let
                val p2e = powInf (IntInf.fromInt p, 2 * e)
                val p2eInt = safeToInt ("ModForm.hecke", p2e)
                val maxIn = safeToInt ("ModForm.hecke", IntInf.* (p2e, IntInf.fromInt need))
                val big = src maxIn
              in
                Vector.tabulate (need + 1, fn j => Vector.sub (big, p2eInt * j))
              end
            else
              (* Iterative O(e) recurrence: T_{p^{2j}} = T_{p^2} T_{p^{2(j-1)}} - chi(p^2) p^{2r-1} T_{p^{2(j-2)}} *)
              let
                val pInf = IntInf.fromInt p
                val p2Inf = IntInf.* (pInf, pInf)
                val p2 = safeToInt ("ModForm.hecke", p2Inf)
                val chiP = evalChi pInf
                val chiP2 = mulF (chiP, chiP)
                val pPow2 = powRat (Rational.fromIntInf pInf, 2 * r - 1)
                val coeff = RatPoly.scale (pPow2, chiP2)
                val maxIn = safeToInt ("ModForm.hecke", IntInf.* (powInf (pInf, 2 * e), IntInf.fromInt need))
                val need1 = safeToInt ("ModForm.hecke", IntInf.* (powInf (pInf, 2 * (e - 1)), IntInf.fromInt need))
                val v0 = src maxIn
                val v1 = applyHeckeHalfPrimeSqCtx (n, r, ctx, evalChi, v0, p, need1)
                fun step (j, vPrev2, vPrev1, curNeed) =
                  if j > e then vPrev1
                  else
                    let
                      val nextNeed = curNeed div p2
                      val vTp2 = applyHeckeHalfPrimeSqCtx (n, r, ctx, evalChi, vPrev1, p, nextNeed)
                      val vCur = Vector.tabulate (nextNeed + 1, fn idx =>
                        subF (Vector.sub (vTp2, idx), mulF (coeff, Vector.sub (vPrev2, idx))))
                    in
                      step (j + 1, vPrev1, vCur, nextNeed)
                    end
              in
                step (2, v0, v1, need1)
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

  fun applyHeckeHalfToVec (n : int, r : int, g : ZnStar.group, chi : ZnStar.dchar,
                           cf : char_field, genSrc : int -> RatPoly.t vector, m : int, maxOut : int)
        : RatPoly.t vector =
    applyHeckeHalfToVecCtx (n, r, cfFieldCtx cf, fn x => evalChiField (cf, g, chi, x), genSrc, m, maxOut)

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
        val nNew = safeToInt ("ModForm.bd", IntInf.* (IntInf.fromInt n0, IntInf.fromInt d))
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

  fun sigma1Int (n : int) : IntInf.int =
    let
      val ds = FactorInt.divisors (IntInf.fromInt n)
    in
      Vector.foldl IntInf.+ i0 ds
    end

  fun derivE2Once (f : form) : form =
    let
      val (p0, fp) = params f
      val w0 = #weight p0
      val wNew = Rational.+ (w0, Rational.fromInt 2)
      val pNew = {level = #level p0, weight = wNew, nebentypus = #nebentypus p0}
      val kOver12 = Rational./ (w0, Rational.fromInt 12)
      val ctx = ratPolyFieldCtx (RatPoly.fromIntPoly fp)
      val addF = #add (#ring ctx)
      val subF = #sub (#ring ctx)
      fun gen (maxN : int) : RatPoly.t vector =
        let
          val v = ensureCoefs (f, maxN)
          val e2 = Vector.tabulate (maxN + 1, fn i =>
            if i = 0 then Rational.one
            else Rational.* (Rational.fromInt ~24, Rational.fromIntInf (sigma1Int i)))
        in
          Vector.tabulate (maxN + 1, fn n =>
            let
              val term1 = RatPoly.scale (Rational.fromInt n, Vector.sub (v, n))
              fun sumJ (j, acc) =
                if j > n then acc
                else
                  let
                    val ej = Vector.sub (e2, j)
                    val aj = Vector.sub (v, n - j)
                  in
                    if RatPoly.isZero aj then sumJ (j + 1, acc)
                    else sumJ (j + 1, addF (acc, RatPoly.scale (ej, aj)))
                  end
              val term2 = RatPoly.scale (kOver12, sumJ (0, RatPoly.zero))
            in
              subF (term1, term2)
            end)
        end
    in
      makeForm (pNew, fp, "DerivE2(" ^ describe f ^ ")", NONE, gen)
    end

  fun derivE2 (f : form, order : int) : form =
    if order < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.derivE2", "derivative order must be >= 0")
    else if order = 0 then f
    else
      let
        fun go (cur, r) = if r <= 0 then cur else go (derivE2Once cur, r - 1)
      in
        go (f, order)
      end

  fun ratBinom (alpha : Rational.t, r : int) : Rational.t =
    let
      fun go (j, numAcc, denAcc) =
        if j >= r then Rational./ (numAcc, denAcc)
        else
          go (j + 1,
              Rational.* (numAcc, Rational.- (alpha, Rational.fromInt j)),
              Rational.* (denAcc, Rational.fromInt (j + 1)))
    in
      if r < 0 then Rational.zero
      else if r = 0 then Rational.one
      else go (0, Rational.one, Rational.one)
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

  fun bracket (f1 : form, f2 : form, m : int) : form =
    if m < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.bracket", "Rankin-Cohen order must be >= 0")
    else
      let
        val (p1, fp1) = params f1
        val (p2, fp2) = params f2
        val lvl = lcmInt (#level p1, #level p2)
        val w1 = #weight p1
        val w2 = #weight p2
        val wSum = Rational.+ (w1, w2)
        val wNew = Rational.+ (wSum, Rational.fromInt (2 * m))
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
            let val kSum = IntInf.toInt (Rational.num wSum)
            in if kSum mod 2 = 0 then neb12 else mulChars (lvl, neb12, kroneckerChar (IntInf.~ i4, lvl)) end
        val (fp, e1, e2) = unifyFields (fp1, fp2)
        val ctx = ratPolyFieldCtx (RatPoly.fromIntPoly fp)
        val addF = #add (#ring ctx)
        val mulF = #mul (#ring ctx)
        val pNew = {level = lvl, weight = wNew, nebentypus = neb}
        val a1 = Rational.- (Rational.+ (w1, Rational.fromInt m), Rational.one)
        val a2 = Rational.- (Rational.+ (w2, Rational.fromInt m), Rational.one)
        val termSpecs = List.tabulate (m + 1, fn r =>
          let
            val sgn = if (m - r) mod 2 = 0 then Rational.one else Rational.fromInt ~1
            val c1 = ratBinom (a1, m - r)
            val c2 = ratBinom (a2, r)
          in
            (r, m - r, Rational.* (sgn, Rational.* (c1, c2)))
          end)
        fun gen (maxN : int) : RatPoly.t vector =
          let
            val v1 = Vector.map e1 (ensureCoefs (f1, maxN))
            val v2 = Vector.map e2 (ensureCoefs (f2, maxN))
            val terms = List.map (fn (r1, r2, wt) =>
              let
                val d1 = Vector.tabulate (maxN + 1, fn i =>
                  RatPoly.scale (Rational.fromIntInf (powInf (IntInf.fromInt i, r1)), Vector.sub (v1, i)))
                val d2 = Vector.tabulate (maxN + 1, fn i =>
                  RatPoly.scale (Rational.fromIntInf (powInf (IntInf.fromInt i, r2)), Vector.sub (v2, i)))
              in
                (wt, d1, d2)
              end) termSpecs
          in
            Vector.tabulate (maxN + 1, fn n =>
              List.foldl (fn ((wt, d1, d2), accOut) =>
                if Rational.isZero wt then accOut
                else
                  let
                    fun sumJ (j, acc) =
                      if j > n then acc
                      else
                        let
                          val a = Vector.sub (d1, j)
                          val b = Vector.sub (d2, n - j)
                        in
                          if RatPoly.isZero a orelse RatPoly.isZero b then sumJ (j + 1, acc)
                          else sumJ (j + 1, addF (acc, mulF (a, b)))
                        end
                    val conv = sumJ (0, RatPoly.zero)
                  in
                    addF (accOut, RatPoly.scale (wt, conv))
                  end) RatPoly.zero terms)
          end
      in
        makeForm (pNew, fp, "Bracket(" ^ describe f1 ^ ", " ^ describe f2 ^ ", " ^ Int.toString m ^ ")", NONE, gen)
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
    if disc = i0 then
      MathError.raiseError (MathError.Domain, "ModForm.twist", "twist discriminant must be non-zero")
    else if disc = i1 then f
    else
      let
        val (p0, fp) = params f
        val n0 = #level p0
        val dFund = kroneckerFundDisc disc
        val condD = IntInf.abs dFund
        val radDisc =
          let
            val {factors, ...} = FactorInt.factorInt (IntInf.abs disc)
          in
            List.foldl (fn ((p, _), acc) => IntInf.* (acc, p)) i1 factors
          end
        val mEff = FactorInt.lcm (condD, radDisc)
        val condChi = ZnStar.charConductor (#nebentypus p0)
        val nNewInf = FactorInt.lcm (IntInf.fromInt n0,
                        FactorInt.lcm (IntInf.* (mEff, mEff), IntInf.* (condChi, mEff)))
        val nNew = safeToInt ("ModForm.twist", nNewInf)
        val nebNew = ZnStar.charInduce (#1 (#nebentypus p0), #2 (#nebentypus p0), nNewInf)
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
      val cf = charFieldOf (g, chi)
      val ctx = cfFieldCtx cf
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      (* Project a form over Q(zeta_{ordAll}) down to K_chi = Q(zeta_{#order cf}) *)
      fun projectToCF (bf : form, ordAll : int) : form list * bool =
        let
          val (bp, _) = params bf
          val bp' = {level = n, weight = #weight bp, nebentypus = (g, chi)}
          val cfAll : char_field =
            if ordAll <= 2 then {order = ordAll, poly = IntPoly.x, rpoly = RatPoly.x, isRat = true}
            else
              let val cp = cycloPoly ordAll
              in {order = ordAll, poly = cp, rpoly = RatPoly.fromIntPoly cp, isRat = false} end
        in
          case embedCycloOpt (cfAll, cf) of
            SOME emb =>
              ([makeForm (bp', #poly cf, describe bf, NONE, fn mx => Vector.map emb (ensureCoefs (bf, mx)))], false)
          | NONE =>
              if #isRat cf then
                let
                  val phiAll = IntPoly.degree (#poly cfAll)
                  val forms = List.tabulate (phiAll, fn j =>
                    makeForm (bp', #poly cf, describe bf ^ "[" ^ Int.toString j ^ "]", NONE,
                      fn mx =>
                        let val v = ensureCoefs (bf, mx)
                        in Vector.map (fn rp => RatPoly.const (RatPoly.coeff (rp, j))) v end))
                in
                  (forms, true)
                end
              else
                let
                  val ordChi = #order cf
                  val ordBig = lcmInt (ordChi, ordAll)
                  val cpBig = cycloPoly ordBig
                  val cfBig : char_field = {order = ordBig, poly = cpBig, rpoly = RatPoly.fromIntPoly cpBig, isRat = false}
                  val phiChi = IntPoly.degree (#poly cf)
                  val phiBig = IntPoly.degree cpBig
                  val embAllBig = Option.valOf (embedCycloOpt (cfAll, cfBig))
                  val embChiBig = Option.valOf (embedCycloOpt (cf, cfBig))
                  val eMat = ratMatFromColVecs (List.tabulate (phiChi, fn j =>
                    let val pj = embChiBig (RatPoly.pow (RatPoly.x, j))
                    in Vector.tabulate (phiBig, fn a => RatPoly.coeff (pj, a)) end), phiBig)
                  val eT = RatMat.transpose eMat
                  val eTe = RatMat.mul (eT, eMat)
                  val eTeInv = Option.valOf (RatMat.solveRightOpt (eTe, RatMat.identity phiChi))
                  val leftInv = RatMat.mul (eTeInv, eT)
                  val hElems = List.filter (fn u => gcdInt (u, ordBig) = 1 andalso (u - 1) mod ordChi = 0)
                                 (List.tabulate (ordBig, fn u => u))
                  val trOfMon = Vector.tabulate (2 * phiBig, fn m =>
                    let
                      val sPoly = List.foldl (fn (u, acc) =>
                        let
                          val e = (m * u) mod ordBig
                          val mon = #2 (RatPoly.divRem (RatPoly.pow (RatPoly.x, e), #rpoly cfBig))
                        in
                          RatPoly.add (acc, mon)
                        end) RatPoly.zero hElems
                    in
                      RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn r =>
                        List.foldl (fn (a, acc) =>
                          Rational.+ (acc, Rational.* (RatMat.sub (leftInv, r, a), RatPoly.coeff (sPoly, a))))
                          Rational.zero (List.tabulate (phiBig, fn a => a))))
                    end)
                  val forms = List.tabulate (phiBig, fn j =>
                    makeForm (bp', #poly cf, describe bf ^ "[" ^ Int.toString j ^ "]", NONE,
                      fn mx =>
                        let val vBig = Vector.map embAllBig (ensureCoefs (bf, mx))
                        in
                          Vector.map (fn rp =>
                            List.foldl (fn (a, acc) =>
                              let val ca = RatPoly.coeff (rp, a)
                              in
                                if Rational.isZero ca then acc
                                else RatPoly.add (acc, RatPoly.scale (ca, Vector.sub (trOfMon, j + a)))
                              end) RatPoly.zero (List.tabulate (phiBig, fn a => a))) vBig
                        end))
                in
                  (forms, true)
                end
        end
      fun collectCharPairs (skipTrivPair : bool) : form list * bool =
        let
          val anyProj = ref false
          val primPairs =
            List.concat (List.tabulate (Vector.length divsN, fn i =>
              let
                val f1 = IntInf.toInt (Vector.sub (divsN, i))
                val rem1 = n div f1
                val divsR = FactorInt.divisors (IntInf.fromInt rem1)
                val ps1 = if skipTrivPair andalso f1 = 1 then [] else allPrimitiveChars f1
              in
                if List.null ps1 then []
                else
                  List.concat (List.tabulate (Vector.length divsR, fn j =>
                    let
                      val f2 = IntInf.toInt (Vector.sub (divsR, j))
                    in
                      if (k = 1 andalso f2 < f1) orelse (skipTrivPair andalso f2 = 1) then []
                      else
                        let val ps2 = allPrimitiveChars f2
                        in
                          List.concat (List.map (fn gc1 =>
                            List.concat (List.mapPartial (fn gc2 =>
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
                                        val ord1 = IntInf.toInt (ZnStar.charOrder gc1)
                                        val ord2 = IntInf.toInt (ZnStar.charOrder gc2)
                                        val ordAll = lcmInt (ord1, ord2)
                                        val eForm = eisenstein (k, gc1, gc2)
                                        val rem2 = rem1 div f2
                                        val divsT = FactorInt.divisors (IntInf.fromInt rem2)
                                      in
                                        SOME (List.concat (List.tabulate (Vector.length divsT, fn ti =>
                                          let
                                            val t = IntInf.toInt (Vector.sub (divsT, ti))
                                            val bf = bd (eForm, t)
                                            val (fs, didProj) = projectToCF (bf, ordAll)
                                          in
                                            if didProj then anyProj := true else ();
                                            fs
                                          end)))
                                      end
                                    else NONE
                                  end
                              end) ps2)) ps1)
                        end
                    end))
              end))
        in
          (primPairs, !anyProj)
        end
    in
      if not (isIntegralWeight w) orelse not (checkParity p) orelse k < 1 then []
      else if k = 2 andalso cond = 1 then
        let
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
            if i >= Vector.length divsN then List.rev acc
            else
              let val t = IntInf.toInt (Vector.sub (divsN, i))
              in if t > 1 then collect (i + 1, mkE2Star t :: acc) else collect (i + 1, acc) end
          val e2Stars = collect (0, [])
          val (extraCands, _) = collectCharPairs true
        in
          if List.null extraCands then e2Stars
          else
            let
              val allCands = e2Stars @ extraCands
              val bSturm = Int.max (List.length allCands + 4, sturmBoundRaw (n, w) + 2)
              val vecs = List.map (fn frm => (frm, ensureCoefs (frm, bSturm))) allCands
              val kept = incrementalPivotFilter (ctx, vecs, List.length allCands)
            in
              List.map #1 kept
            end
        end
      else
        let
          val (allCands, anyProj) = collectCharPairs false
        in
          if anyProj then
            let
              val bSturm = Int.max (List.length allCands + 4, sturmBoundRaw (n, w) + 2)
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

  (* buildIntegralNewBasis is placed below fastKerCF so it can use fastKerCF directly *)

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
                                          val rj = Array.sub (rowR, j)
                                        in
                                          if rj = i0 then subJ (j + 1)
                                          else
                                            let
                                              val cur = Array.sub (rowI, j)
                                              val prod = IntInf.rem (IntInf.* (fac, rj), p)
                                              val nv = IntInf.- (cur, prod)
                                            in
                                              Array.update (rowI, j, if IntInf.< (nv, i0) then IntInf.+ (nv, p) else nv);
                                              subJ (j + 1)
                                            end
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
          val primesList =
            let
              fun build (cand, 0, acc) = List.rev acc
                | build (cand, rem, acc) =
                    if Prime.isPrime cand then build (IntInf.+ (cand, i2), rem - 1, cand :: acc)
                    else build (IntInf.+ (cand, i2), rem, acc)
            in
              build (IntInf.fromInt 1000000007, 40, [])
            end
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
                    [] => RatMat.rightKer mat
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

  val has63Int : bool =
    case Int.maxInt of
      NONE => false
    | SOME m => IntInf.>= (IntInf.fromInt m, IntInf.* (IntInf.fromInt 1073741823, IntInf.fromInt 1073741823))

  fun fastKerCF (cf : char_field, mat : RatPoly.t vector vector) : RatPoly.t vector vector =
    let
      val nRows = Vector.length mat
      val nCols = if nRows = 0 then 0 else Vector.length (Vector.sub (mat, 0))
      fun fallbackRatKer () =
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
    in
      if nCols = 0 then Vector.tabulate (0, fn _ => Vector.fromList [])
      else if nRows = 0 then
        Vector.tabulate (nCols, fn r =>
          Vector.tabulate (nCols, fn c => if r = c then RatPoly.one else RatPoly.zero))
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
          val phiChi = IntPoly.degree (#poly cf)
          val ordChi = #order cf
          val ordInf = IntInf.fromInt ordChi
          fun modPos (a : IntInf.int, p : IntInf.int) : IntInf.int =
            let val r = IntInf.rem (a, p)
            in if IntInf.< (r, i0) then IntInf.+ (r, p) else r end
          fun powMod (a : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
            let
              fun go (b, ex, acc) =
                if ex <= i0 then acc
                else
                  let
                    val nextAcc = if IntInf.rem (ex, i2) = i1 then IntInf.rem (IntInf.* (acc, b), m) else acc
                  in
                    go (IntInf.rem (IntInf.* (b, b), m), IntInf.quot (ex, i2), nextAcc)
                  end
            in
              go (modPos (a, m), e, i1)
            end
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
          fun isPrimeSmall (n : IntInf.int) : bool =
            if IntInf.< (n, i2) then false
            else if n = i2 orelse n = i3 orelse n = IntInf.fromInt 5 then true
            else if IntInf.rem (n, i2) = i0 orelse IntInf.rem (n, i3) = i0 then false
            else
              let
                fun decomp (d, s) =
                  if IntInf.rem (d, i2) = i0 then decomp (IntInf.quot (d, i2), s + 1)
                  else (d, s)
                val (d, s) = decomp (IntInf.- (n, i1), 0)
                val nSub1 = IntInf.- (n, i1)
                fun passBase a =
                  let
                    val x = powMod (IntInf.fromInt a, d, n)
                  in
                    if x = i1 orelse x = nSub1 then true
                    else
                      let
                        fun step (r, cur) =
                          if r >= s then false
                          else
                            let val nxt = IntInf.rem (IntInf.* (cur, cur), n)
                            in if nxt = nSub1 then true else step (r + 1, nxt) end
                      in
                        step (1, x)
                      end
                  end
              in
                passBase 2 andalso passBase 3 andalso passBase 5 andalso passBase 7 andalso passBase 11
              end
          (* Clear denominator per row *)
          val rowCleared = Vector.map (fn row =>
            let
              val denLcm = Vector.foldl (fn (rp, acc) =>
                let
                  fun foldB (b, a) =
                    if b >= phiChi then a
                    else foldB (b + 1, FactorInt.lcm (a, Rational.den (RatPoly.coeff (rp, b))))
                in
                  foldB (0, acc)
                end) i1 row
              val zRow = Vector.map (fn rp =>
                Vector.tabulate (phiChi, fn b =>
                  let val c = RatPoly.coeff (rp, b)
                  in IntInf.* (Rational.num c, IntInf.div (denLcm, Rational.den c)) end)) row
            in
              (denLcm, zRow)
            end) mat
          val rowDens = Vector.map #1 rowCleared
          val matZ = Vector.map #2 rowCleared
          fun badDenP p = Vector.exists (fn d => IntInf.rem (d, p) = i0) rowDens
          fun kerScalarModP (p : IntInf.int, root : IntInf.int)
                : int list * int list * IntInf.int array array =
            let
              val a = Array.tabulate (nRows, fn r =>
                let val zRow = Vector.sub (matZ, r)
                in
                  Array.tabulate (nCols, fn c =>
                    let
                      val coeffs = Vector.sub (zRow, c)
                      fun evalR (b, acc) =
                        if b < 0 then acc
                        else evalR (b - 1, IntInf.rem (IntInf.+ (IntInf.* (acc, root), modPos (Vector.sub (coeffs, b), p)), p))
                    in
                      evalR (phiChi - 1, i0)
                    end)
                end)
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
                                          val rj = Array.sub (rowR, j)
                                        in
                                          if rj = i0 then subJ (j + 1)
                                          else
                                            let
                                              val cur = Array.sub (rowI, j)
                                              val prod = IntInf.rem (IntInf.* (fac, rj), p)
                                              val nv = IntInf.- (cur, prod)
                                            in
                                              Array.update (rowI, j, if IntInf.< (nv, i0) then IntInf.+ (nv, p) else nv);
                                              subJ (j + 1)
                                            end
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
          fun vandermondeInv (p : IntInf.int, roots : IntInf.int vector) : IntInf.int array array =
            let
              val m = Array.tabulate (phiChi, fn r =>
                let
                  val rk = Vector.sub (roots, r)
                  val row = Array.array (2 * phiChi, i0)
                  fun fillPows (b, cur) =
                    if b >= phiChi then ()
                    else (Array.update (row, b, cur);
                          fillPows (b + 1, IntInf.rem (IntInf.* (cur, rk), p)))
                in
                  fillPows (0, i1);
                  Array.update (row, phiChi + r, i1);
                  row
                end)
              fun gj c =
                if c >= phiChi then ()
                else
                  let
                    fun findPiv i =
                      if i >= phiChi then i
                      else if Array.sub (Array.sub (m, i), c) <> i0 then i
                      else findPiv (i + 1)
                    val piv = findPiv c
                    val tmp = Array.sub (m, c)
                    val () = Array.update (m, c, Array.sub (m, piv))
                    val () = Array.update (m, piv, tmp)
                    val rowC = Array.sub (m, c)
                    val invP = invModP (Array.sub (rowC, c), p)
                    fun scaleJ j =
                      if j >= 2 * phiChi then ()
                      else (Array.update (rowC, j, IntInf.rem (IntInf.* (Array.sub (rowC, j), invP), p)); scaleJ (j + 1))
                    val () = scaleJ c
                    fun elimOther i =
                      if i >= phiChi then ()
                      else if i = c then elimOther (i + 1)
                      else
                        let
                          val rowI = Array.sub (m, i)
                          val fac = Array.sub (rowI, c)
                        in
                          if fac = i0 then elimOther (i + 1)
                          else
                            let
                              fun subJ j =
                                if j >= 2 * phiChi then ()
                                else
                                  let val nv = IntInf.- (Array.sub (rowI, j), IntInf.rem (IntInf.* (fac, Array.sub (rowC, j)), p))
                                  in Array.update (rowI, j, if IntInf.< (nv, i0) then IntInf.+ (nv, p) else nv); subJ (j + 1) end
                            in
                              subJ c; elimOther (i + 1)
                            end
                        end
                  in
                    elimOther 0; gj (c + 1)
                  end
              val () = gj 0
            in
              Array.tabulate (phiChi, fn r =>
                Array.tabulate (phiChi, fn c => Array.sub (Array.sub (m, r), phiChi + c)))
            end
          fun splitRootsModP (p : IntInf.int) : IntInf.int vector =
            let
              val pm1 = IntInf.- (p, i1)
              val qFacs = List.map #1 (#factors (FactorInt.factorInt pm1))
              fun findGen a =
                let
                  val aInf = IntInf.fromInt a
                  val ok = List.all (fn q => powMod (aInf, IntInf.quot (pm1, q), p) <> i1) qFacs
                in
                  if ok then aInf else findGen (a + 1)
                end
              val gP = findGen 2
              val zeta = powMod (gP, IntInf.quot (pm1, ordInf), p)
              fun collect (e, acc) =
                if e >= ordChi then Vector.fromList (List.rev acc)
                else if FactorInt.gcd (IntInf.fromInt e, ordInf) = i1 then
                  collect (e + 1, powMod (zeta, IntInf.fromInt e, p) :: acc)
                else collect (e + 1, acc)
            in
              collect (1, [])
            end
          fun evalKerCFModPBig (p : IntInf.int) : (int list * IntInf.int array array array) option =
            let
              val roots = splitRootsModP p
              val res0 = kerScalarModP (p, Vector.sub (roots, 0))
              val piv0 = #1 res0
              val dK = List.length (#2 res0)
              fun runRest (k, acc) =
                if k >= phiChi then SOME (List.rev acc)
                else
                  let val rk = kerScalarModP (p, Vector.sub (roots, k))
                  in
                    if #1 rk = piv0 then runRest (k + 1, #3 rk :: acc)
                    else NONE
                  end
            in
              case runRest (1, [#3 res0]) of
                NONE => NONE
              | SOME kerList =>
                  if dK = 0 then SOME (piv0, Array.tabulate (nCols, fn _ => Array.tabulate (0, fn _ => Array.array (phiChi, i0))))
                  else
                    let
              val kerVec = Vector.fromList kerList
              val vInv = vandermondeInv (p, roots)
              val polyKer = Array.tabulate (nCols, fn c =>
                Array.tabulate (dK, fn kIdx =>
                  Array.tabulate (phiChi, fn b =>
                    let
                      val invRow = Array.sub (vInv, b)
                      fun sumK (k, acc) =
                        if k >= phiChi then acc
                        else
                          let
                            val valK = Array.sub (Array.sub (Vector.sub (kerVec, k), c), kIdx)
                            val wK = Array.sub (invRow, k)
                          in
                            sumK (k + 1, IntInf.rem (IntInf.+ (acc, IntInf.* (wK, valK)), p))
                          end
                    in
                      sumK (0, i0)
                    end)))
            in
              SOME (piv0, polyKer)
            end
            end
          fun evalKerCFModP (p : IntInf.int) : (int list * IntInf.int array array array) option =
            if not has63Int orelse IntInf.>= (p, IntInf.fromInt 268435456) then
              evalKerCFModPBig p
            else
              let
                val pI = IntInf.toInt p
                fun invModPI (a0 : int) : int =
                  let
                    val r0 = a0 mod pI
                    val r1 = if r0 < 0 then r0 + pI else r0
                  in
                    IntInf.toInt (invModP (IntInf.fromInt r1, p))
                  end
                val rootsI = Vector.map IntInf.toInt (splitRootsModP p)
                fun kerScalarInt (rootI : int) : (int list * int array array) option =
                  let
                    val a = Array.tabulate (nRows, fn r =>
                      let val zRow = Vector.sub (matZ, r)
                      in
                        Array.tabulate (nCols, fn c =>
                          let
                            val coeffs = Vector.sub (zRow, c)
                            fun evalR (b, acc) =
                              if b < 0 then acc
                              else
                                let val cb = IntInf.toInt (modPos (Vector.sub (coeffs, b), p))
                                in evalR (b - 1, (acc * rootI + cb) mod pI) end
                          in evalR (phiChi - 1, 0) end)
                      end)
                    fun elim (r, c, pivs) =
                      if r >= nRows orelse c >= nCols then List.rev pivs
                      else
                        let
                          fun findPiv i =
                            if i >= nRows then NONE
                            else if Array.sub (Array.sub (a, i), c) <> 0 then SOME i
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
                                val invP = invModPI (Array.sub (rowR, c))
                                fun normJ j =
                                  if j >= nCols then ()
                                  else (Array.update (rowR, j, (Array.sub (rowR, j) * invP) mod pI); normJ (j + 1))
                                val () = normJ c
                                fun subOther i =
                                  if i >= nRows then ()
                                  else if i = r then subOther (i + 1)
                                  else
                                    let
                                      val rowI = Array.sub (a, i)
                                      val fac = Array.sub (rowI, c)
                                    in
                                      if fac = 0 then subOther (i + 1)
                                      else
                                        let
                                          fun subJ j =
                                            if j >= nCols then ()
                                            else
                                              let val rj = Array.sub (rowR, j)
                                              in
                                                if rj = 0 then subJ (j + 1)
                                                else
                                                  let val nv = Array.sub (rowI, j) - ((fac * rj) mod pI)
                                                  in
                                                    Array.update (rowI, j, if nv < 0 then nv + pI else nv);
                                                    subJ (j + 1)
                                                  end
                                              end
                                        in subJ c; subOther (i + 1) end
                                    end
                                val () = subOther 0
                              in elim (r + 1, c + 1, (r, c) :: pivs) end
                        end
                    val pivPairs = elim (0, 0, [])
                    val pivCols = List.map #2 pivPairs
                    val freeCols = List.filter (fn c => not (List.exists (fn pc => pc = c) pivCols))
                                     (List.tabulate (nCols, fn c => c))
                    val dK = List.length freeCols
                    val kerArr = Array.tabulate (nCols, fn _ => Array.array (dK, 0))
                    val () = ListPair.app (fn (fc, kIdx) =>
                      Array.update (Array.sub (kerArr, fc), kIdx, 1)) (freeCols, List.tabulate (dK, fn i => i))
                    val () = List.app (fn (pr, pc) =>
                      let val rowR = Array.sub (a, pr)
                      in
                        ListPair.app (fn (fc, kIdx) =>
                          let val v = Array.sub (rowR, fc)
                          in Array.update (Array.sub (kerArr, pc), kIdx, if v = 0 then 0 else pI - v) end)
                          (freeCols, List.tabulate (dK, fn i => i))
                      end) pivPairs
                  in SOME (pivCols, kerArr) end
              in
                case kerScalarInt (Vector.sub (rootsI, 0)) of
                  NONE => NONE
                | SOME (piv0, ker0) =>
                    let
                      val dK = Array.length (Array.sub (ker0, 0))
                      fun runRest (k, acc) =
                        if k >= phiChi then SOME (List.rev acc)
                        else
                          case kerScalarInt (Vector.sub (rootsI, k)) of
                            NONE => NONE
                          | SOME (pivK, kerK) =>
                              if pivK = piv0 then runRest (k + 1, kerK :: acc)
                              else NONE
                    in
                      case runRest (1, [ker0]) of
                        NONE => NONE
                      | SOME kerList =>
                          if dK = 0 then SOME (piv0, Array.tabulate (nCols, fn _ => Array.tabulate (0, fn _ => Array.array (phiChi, i0))))
                          else
                            let
                              val kerVec = Vector.fromList kerList
                              val rootsInf = Vector.map IntInf.fromInt rootsI
                              val vInvInf = vandermondeInv (p, rootsInf)
                              val vInv = Array.tabulate (phiChi, fn r =>
                                Array.tabulate (phiChi, fn c => IntInf.toInt (Array.sub (Array.sub (vInvInf, r), c))))
                              val polyKer = Array.tabulate (nCols, fn c =>
                                Array.tabulate (dK, fn kIdx =>
                                  Array.tabulate (phiChi, fn b =>
                                    let
                                      val invRow = Array.sub (vInv, b)
                                      fun sumK (k, acc) =
                                        if k >= phiChi then IntInf.fromInt (acc mod pI)
                                        else
                                          let
                                            val valK = Array.sub (Array.sub (Vector.sub (kerVec, k), c), kIdx)
                                            val wK = Array.sub (invRow, k)
                                          in
                                            sumK (k + 1, (acc + wK * valK) mod pI)
                                          end
                                    in sumK (0, 0) end)))
                            in SOME (piv0, polyKer) end
                    end
              end
          fun ratRecon (u : IntInf.int, m : IntInf.int) : Rational.t option =
            let val u0 = modPos (u, m)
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
                        val (q, r2) = IntInf.quotRem (r0, r1)
                      in
                        euclid (r1, r2, t1, IntInf.- (t0, IntInf.* (q, t1)))
                      end
                in
                  euclid (m, u0, i0, i1)
                end
            end
          val mCoeffs = Vector.tabulate (phiChi + 1, fn i => IntPoly.coeff (#poly cf, i))
          fun verifyExact (candMat : RatPoly.t vector vector, dK : int) : bool =
            let
              val candCleared = Vector.tabulate (dK, fn kIdx =>
                let
                  val colDen =
                    let
                      fun foldC (c, acc) =
                        if c >= nCols then acc
                        else
                          let
                            val rp = Vector.sub (Vector.sub (candMat, c), kIdx)
                            fun foldB (b, a) =
                              if b >= phiChi then a
                              else foldB (b + 1, FactorInt.lcm (a, Rational.den (RatPoly.coeff (rp, b))))
                          in
                            foldC (c + 1, foldB (0, acc))
                          end
                    in
                      foldC (0, i1)
                    end
                in
                  Vector.tabulate (nCols, fn c =>
                    let val rp = Vector.sub (Vector.sub (candMat, c), kIdx)
                    in
                      if RatPoly.isZero rp then NONE
                      else SOME (Vector.tabulate (phiChi, fn b =>
                        let val q = RatPoly.coeff (rp, b)
                        in IntInf.* (Rational.num q, IntInf.div (colDen, Rational.den q)) end))
                    end)
                end)
              val prodAcc = Array.array (2 * phiChi, i0)
              fun chkR r =
                if r >= nRows then true
                else
                  let
                    val row = Vector.sub (matZ, r)
                    fun chkK kIdx =
                      if kIdx >= dK then true
                      else
                        let
                          val colZ = Vector.sub (candCleared, kIdx)
                          fun zeroArr i = if i >= 2 * phiChi then () else (Array.update (prodAcc, i, i0); zeroArr (i + 1))
                          val () = zeroArr 0
                          fun sumC c =
                            if c >= nCols then ()
                            else
                              case Vector.sub (colZ, c) of
                                NONE => sumC (c + 1)
                              | SOME kCoeffs =>
                                  let
                                    val rCoeffs = Vector.sub (row, c)
                                    fun loopA a =
                                      if a >= phiChi then ()
                                      else
                                        let val ra = Vector.sub (rCoeffs, a)
                                        in
                                          if ra = i0 then loopA (a + 1)
                                          else
                                            let
                                              fun loopB b =
                                                if b >= phiChi then ()
                                                else
                                                  let val kb = Vector.sub (kCoeffs, b)
                                                  in
                                                    if kb <> i0 then
                                                      Array.update (prodAcc, a + b, IntInf.+ (Array.sub (prodAcc, a + b), IntInf.* (ra, kb)))
                                                    else ();
                                                    loopB (b + 1)
                                                  end
                                            in
                                              loopB 0;
                                              loopA (a + 1)
                                            end
                                        end
                                  in
                                    loopA 0;
                                    sumC (c + 1)
                                  end
                          val () = sumC 0
                          fun redDeg deg =
                            if deg < phiChi then ()
                            else
                              let val q = Array.sub (prodAcc, deg)
                              in
                                if q = i0 then redDeg (deg - 1)
                                else
                                  let
                                    fun subB b =
                                      if b > phiChi then ()
                                      else
                                        let val idx = deg - phiChi + b
                                        in
                                          Array.update (prodAcc, idx, IntInf.- (Array.sub (prodAcc, idx), IntInf.* (q, Vector.sub (mCoeffs, b))));
                                          subB (b + 1)
                                        end
                                  in
                                    subB 0;
                                    redDeg (deg - 1)
                                  end
                              end
                          val () = redDeg (2 * phiChi - 2)
                          fun allZ i =
                            if i >= phiChi then true
                            else Array.sub (prodAcc, i) = i0 andalso allZ (i + 1)
                        in
                          allZ 0 andalso chkK (kIdx + 1)
                        end
                  in
                    chkK 0 andalso chkR (r + 1)
                  end
            in
              chkR 0
            end
          fun nextPrime (kStep : IntInf.int) : IntInf.int * IntInf.int =
            let
              val cand = IntInf.+ (IntInf.* (kStep, ordInf), i1)
            in
              if not (badDenP cand) andalso isPrimeSmall cand then (cand, IntInf.+ (kStep, i1))
              else nextPrime (IntInf.+ (kStep, i1))
            end
          val kStart = IntInf.+ (IntInf.quot (powInf (i2, 27), ordInf), i1)
          fun findFirstPrime kS =
            let val (p0, kNext) = nextPrime kS
            in
              case evalKerCFModP p0 of
                NONE => findFirstPrime kNext
              | SOME (piv0, ker0) => (p0, kNext, piv0, ker0)
            end
          fun tryPrimes (kStep, nPrimes, accMod, accArr, basePivs) =
            if nPrimes > 256 then fallbackRatKer ()
            else
              let
                val dK = Array.length (Array.sub (accArr, 0))
                val checkNow =
                  (nPrimes <= 4 orelse nPrimes = 8 orelse nPrimes = 12 orelse nPrimes = 16
                   orelse nPrimes = 24 orelse nPrimes mod 12 = 0) andalso accMod > IntInf.fromInt 1000000
                val recOpt =
                  if checkNow then
                    let
                      val outArr = Array.tabulate (nCols, fn _ => Array.array (dK, RatPoly.zero))
                      fun reconC c =
                        if c >= nCols then true
                        else
                          let
                            val aRow = Array.sub (accArr, c)
                            val oRow = Array.sub (outArr, c)
                            fun reconK kIdx =
                              if kIdx >= dK then true
                              else
                                let
                                  val coeffsArr = Array.sub (aRow, kIdx)
                                  val rArr = Array.array (phiChi, Rational.zero)
                                  fun reconB b =
                                    if b >= phiChi then true
                                    else
                                      case ratRecon (Array.sub (coeffsArr, b), accMod) of
                                        NONE => false
                                      | SOME q => (Array.update (rArr, b, q); reconB (b + 1))
                                in
                                  if reconB 0 then
                                    (Array.update (oRow, kIdx, RatPoly.fromCoeffs (Array.vector rArr));
                                     reconK (kIdx + 1))
                                  else false
                                end
                          in
                            reconK 0 andalso reconC (c + 1)
                          end
                    in
                      if reconC 0 then
                        let val cand = Vector.tabulate (nCols, fn c => Array.vector (Array.sub (outArr, c)))
                        in if verifyExact (cand, dK) then SOME cand else NONE end
                      else NONE
                    end
                  else NONE
              in
                case recOpt of
                  SOME cand => cand
                | NONE =>
                    let
                      val (pNext, kNext) = nextPrime kStep
                    in
                      case evalKerCFModP pNext of
                        NONE => tryPrimes (kNext, nPrimes, accMod, accArr, basePivs)
                      | SOME (pivN, kerN) =>
                          if pivN = basePivs then
                            let
                              val invAcc = invModP (accMod, pNext)
                              val newMod = IntInf.* (accMod, pNext)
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
                                          val aB = Array.sub (aRow, kIdx)
                                          val nB = Array.sub (nRow, kIdx)
                                          fun updB b =
                                            if b >= phiChi then ()
                                            else
                                              let
                                                val u = Array.sub (aB, b)
                                                val v = Array.sub (nB, b)
                                                val diff = modPos (IntInf.- (v, u), pNext)
                                                val step = IntInf.rem (IntInf.* (diff, invAcc), pNext)
                                              in
                                                Array.update (aB, b, IntInf.+ (u, IntInf.* (accMod, step)));
                                                updB (b + 1)
                                              end
                                        in
                                          updB 0; updK (kIdx + 1)
                                        end
                                  in
                                    updK 0; updC (c + 1)
                                  end
                            in
                              updC 0;
                              tryPrimes (kNext, nPrimes + 1, newMod, accArr, basePivs)
                            end
                          else if List.length pivN > List.length basePivs then
                            let val dK' = Array.length (Array.sub (kerN, 0))
                            in
                              if dK' = 0 then Vector.tabulate (nCols, fn _ => Vector.fromList [])
                              else tryPrimes (kNext, 1, pNext, kerN, pivN)
                            end
                          else
                            tryPrimes (kNext, nPrimes, accMod, accArr, basePivs)
                    end
              end
          fun dixonKerCF () : RatPoly.t vector vector option =
            let
              fun elimTrackRows (pInf : IntInf.int, rootI : int)
                    : (int vector * int vector * int vector) option =
                let
                  val pI = IntInf.toInt pInf
                  fun invModPI x = IntInf.toInt (invModP (IntInf.fromInt x, pInf))
                  val perm = Array.tabulate (nRows, fn i => i)
                  val a = Array.tabulate (nRows, fn r =>
                    let val zRow = Vector.sub (matZ, r)
                    in
                      Array.tabulate (nCols, fn c =>
                        let
                          val coeffs = Vector.sub (zRow, c)
                          fun evalR (b, acc) =
                            if b < 0 then acc
                            else
                              let val cb = IntInf.toInt (modPos (Vector.sub (coeffs, b), pInf))
                              in evalR (b - 1, (acc * rootI + cb) mod pI) end
                        in evalR (phiChi - 1, 0) end)
                    end)
                  fun elim (r, c, pivs) =
                    if r >= nRows orelse c >= nCols then List.rev pivs
                    else
                      let
                        fun findPiv i =
                          if i >= nRows then NONE
                          else if Array.sub (Array.sub (a, i), c) <> 0 then SOME i
                          else findPiv (i + 1)
                      in
                        case findPiv r of
                          NONE => elim (r, c + 1, pivs)
                        | SOME piv =>
                            let
                              val tmp = Array.sub (a, r)
                              val () = Array.update (a, r, Array.sub (a, piv))
                              val () = Array.update (a, piv, tmp)
                              val tmpP = Array.sub (perm, r)
                              val () = Array.update (perm, r, Array.sub (perm, piv))
                              val () = Array.update (perm, piv, tmpP)
                              val rowR = Array.sub (a, r)
                              val invP = invModPI (Array.sub (rowR, c))
                              fun normJ j =
                                if j >= nCols then ()
                                else (Array.update (rowR, j, (Array.sub (rowR, j) * invP) mod pI); normJ (j + 1))
                              val () = normJ c
                              fun subOther i =
                                if i >= nRows then ()
                                else if i = r then subOther (i + 1)
                                else
                                  let
                                    val rowI = Array.sub (a, i)
                                    val fac = Array.sub (rowI, c)
                                  in
                                    if fac = 0 then subOther (i + 1)
                                    else
                                      let
                                        fun subJ j =
                                          if j >= nCols then ()
                                          else
                                            let val rj = Array.sub (rowR, j)
                                            in
                                              if rj = 0 then subJ (j + 1)
                                              else
                                                let val nv = Array.sub (rowI, j) - ((fac * rj) mod pI)
                                                in
                                                  Array.update (rowI, j, if nv < 0 then nv + pI else nv);
                                                  subJ (j + 1)
                                                end
                                            end
                                      in subJ c; subOther (i + 1) end
                                  end
                              val () = subOther 0
                            in elim (r + 1, c + 1, (r, c) :: pivs) end
                      end
                  val pivPairs = elim (0, 0, [])
                  val rowPivs = Vector.fromList (List.map (fn (r, _) => Array.sub (perm, r)) pivPairs)
                  val pivColsL = List.map #2 pivPairs
                  val pivCols = Vector.fromList pivColsL
                  val freeCols = Vector.fromList (List.filter (fn c => not (List.exists (fn pc => pc = c) pivColsL))
                                   (List.tabulate (nCols, fn c => c)))
                in
                  SOME (rowPivs, pivCols, freeCols)
                end
              fun invMatInt (pInf : IntInf.int, sz : int, mIn : int array array) : int array array option =
                let
                  val pI = IntInf.toInt pInf
                  fun invModPI x = IntInf.toInt (invModP (IntInf.fromInt x, pInf))
                  val m = Array.tabulate (sz, fn r =>
                    let val rIn = Array.sub (mIn, r)
                    in
                      Array.tabulate (2 * sz, fn c =>
                        if c < sz then Array.sub (rIn, c)
                        else if c - sz = r then 1
                        else 0)
                    end)
                  fun gj c =
                    if c >= sz then true
                    else
                      let
                        fun findPiv i =
                          if i >= sz then NONE
                          else if Array.sub (Array.sub (m, i), c) <> 0 then SOME i
                          else findPiv (i + 1)
                      in
                        case findPiv c of
                          NONE => false
                        | SOME piv =>
                            let
                              val tmp = Array.sub (m, c)
                              val () = Array.update (m, c, Array.sub (m, piv))
                              val () = Array.update (m, piv, tmp)
                              val rowC = Array.sub (m, c)
                              val invP = invModPI (Array.sub (rowC, c))
                              fun scaleJ j =
                                if j >= 2 * sz then ()
                                else (Array.update (rowC, j, (Array.sub (rowC, j) * invP) mod pI); scaleJ (j + 1))
                              val () = scaleJ c
                              fun elimOther i =
                                if i >= sz then ()
                                else if i = c then elimOther (i + 1)
                                else
                                  let
                                    val rowI = Array.sub (m, i)
                                    val fac = Array.sub (rowI, c)
                                  in
                                    if fac = 0 then elimOther (i + 1)
                                    else
                                      let
                                        fun subJ j =
                                          if j >= 2 * sz then ()
                                          else
                                            let val rj = Array.sub (rowC, j)
                                            in
                                              if rj = 0 then subJ (j + 1)
                                              else
                                                let val nv = Array.sub (rowI, j) - ((fac * rj) mod pI)
                                                in Array.update (rowI, j, if nv < 0 then nv + pI else nv); subJ (j + 1) end
                                            end
                                      in subJ c; elimOther (i + 1) end
                                  end
                              val () = elimOther 0
                            in gj (c + 1) end
                      end
                in
                  if gj 0 then
                    SOME (Array.tabulate (sz, fn r =>
                      Array.tabulate (sz, fn c => Array.sub (Array.sub (m, r), sz + c))))
                  else NONE
                end
              fun findDixonSetup (kS : IntInf.int) =
                let val (pCand, kNext) = nextPrime kS
                in
                  if IntInf.>= (pCand, IntInf.fromInt 268435456) then NONE
                  else
                    let
                      val roots0 = splitRootsModP pCand
                      val r0 = IntInf.toInt (Vector.sub (roots0, 0))
                    in
                      case elimTrackRows (pCand, r0) of
                        NONE => findDixonSetup kNext
                      | SOME (rowPivs, pivCols, freeCols) =>
                          let
                            val (pChk, _) = nextPrime kNext
                            val rChk = IntInf.toInt (Vector.sub (splitRootsModP pChk, 0))
                            val rank = Vector.length pivCols
                            val okRank =
                              if IntInf.>= (pChk, IntInf.fromInt 268435456) then true
                              else
                                case elimTrackRows (pChk, rChk) of
                                  NONE => true
                                | SOME (_, pcChk, _) => Vector.length pcChk <= rank
                          in
                            if not okRank then findDixonSetup kNext
                            else if Vector.length freeCols = 0 then
                              SOME (pCand, roots0, rowPivs, pivCols, freeCols, Vector.fromList [])
                            else if rank = 0 then
                              SOME (pCand, roots0, rowPivs, pivCols, freeCols, Vector.fromList [])
                            else
                              let
                                val pI = IntInf.toInt pCand
                                fun makeBInv s =
                                  let
                                    val rk = IntInf.toInt (Vector.sub (roots0, s))
                                    val subM = Array.tabulate (rank, fn r =>
                                      let val zRow = Vector.sub (matZ, Vector.sub (rowPivs, r))
                                      in
                                        Array.tabulate (rank, fn c =>
                                          let
                                            val coeffs = Vector.sub (zRow, Vector.sub (pivCols, c))
                                            fun evalR (b, acc) =
                                              if b < 0 then acc
                                              else
                                                let val cb = IntInf.toInt (modPos (Vector.sub (coeffs, b), pCand))
                                                in evalR (b - 1, (acc * rk + cb) mod pI) end
                                          in evalR (phiChi - 1, 0) end)
                                      end)
                                  in invMatInt (pCand, rank, subM) end
                                fun buildAll (s, acc) =
                                  if s >= phiChi then SOME (Vector.fromList (List.rev acc))
                                  else
                                    case makeBInv s of
                                      NONE => NONE
                                    | SOME mInv => buildAll (s + 1, mInv :: acc)
                              in
                                case buildAll (0, []) of
                                  NONE => findDixonSetup kNext
                                | SOME bInvs => SOME (pCand, roots0, rowPivs, pivCols, freeCols, bInvs)
                              end
                          end
                    end
                end
            in
              case findDixonSetup kStart of
                NONE => NONE
              | SOME (pInf, rootsInf, rowPivs, pivCols, freeCols, bInvs) =>
                  let
                    val rank = Vector.length pivCols
                    val dK = Vector.length freeCols
                  in
                    if dK = 0 then SOME (Vector.tabulate (nCols, fn _ => Vector.fromList []))
                    else if rank = 0 then
                      SOME (Vector.tabulate (nCols, fn r =>
                        Vector.tabulate (nCols, fn c => if r = c then RatPoly.one else RatPoly.zero)))
                    else
                      let
                        val pI = IntInf.toInt pInf
                        val halfPI = pI div 2
                        val rootsI = Vector.map IntInf.toInt rootsInf
                        val vInvInf = vandermondeInv (pInf, rootsInf)
                        val vInv = Array.tabulate (phiChi, fn r =>
                          Array.tabulate (phiChi, fn c => IntInf.toInt (Array.sub (Array.sub (vInvInf, r), c))))
                        fun isZeroCoeffs (v : IntInf.int vector) : bool =
                          let fun go b = if b >= phiChi then true else Vector.sub (v, b) = i0 andalso go (b + 1)
                          in go 0 end
                        val bzNonZero = Vector.tabulate (rank, fn r =>
                          let val zRow = Vector.sub (matZ, Vector.sub (rowPivs, r))
                          in
                            List.mapPartial (fn j =>
                              let val bj = Vector.sub (zRow, Vector.sub (pivCols, j))
                              in if isZeroCoeffs bj then NONE else SOME (j, bj) end)
                              (List.tabulate (rank, fn j => j))
                          end)
                        val maxBZ = Vector.foldl (fn (lst, ac) =>
                          List.foldl (fn ((_, bj), a2) =>
                            Vector.foldl (fn (x, a3) =>
                              let val ax = IntInf.abs x
                              in if IntInf.> (ax, a3) then ax else a3 end) a2 bj) ac lst) i0 bzNonZero
                        val maxC =
                          let
                            fun foldR (r, ac) =
                              if r >= rank then ac
                              else
                                let val zRow = Vector.sub (matZ, Vector.sub (rowPivs, r))
                                in
                                  foldR (r + 1, Vector.foldl (fn (fc, a2) =>
                                    Vector.foldl (fn (x, a3) =>
                                      let val ax = IntInf.abs x
                                      in if IntInf.> (ax, a3) then ax else a3 end) a2 (Vector.sub (zRow, fc))) ac freeCols)
                                end
                          in foldR (0, i0) end
                        val maxM = Vector.foldl (fn (x, ac) =>
                          let val ax = IntInf.abs x
                          in if IntInf.> (ax, ac) then ax else ac end) i0 mCoeffs
                        val termSumMax = IntInf.* (IntInf.fromInt (rank * phiChi), IntInf.* (maxBZ, IntInf.fromInt halfPI))
                        val redFactor = powInf (IntInf.+ (i1, maxM), phiChi)
                        val safeLim = powInf (i2, 61)
                        val fits63Upd =
                          IntInf.> (pInf, IntInf.* (i2, redFactor)) andalso
                          let
                            val rBound1 = IntInf.quot (IntInf.* (termSumMax, redFactor), IntInf.- (pInf, redFactor))
                            val rBound = if IntInf.> (maxC, rBound1) then maxC else IntInf.+ (rBound1, i1)
                            val peak = IntInf.* (IntInf.+ (rBound, termSumMax), redFactor)
                          in
                            IntInf.< (peak, safeLim) andalso IntInf.< (rBound, safeLim)
                          end
                        val bzJI =
                          if fits63Upd then
                            Vector.map (fn lst => Vector.fromList (List.map #1 lst)) bzNonZero
                          else Vector.fromList []
                        val bzBI =
                          if fits63Upd then
                            Vector.map (fn lst => Vector.fromList (List.map (fn (_, bj) => Vector.map IntInf.toInt bj) lst)) bzNonZero
                          else Vector.fromList []
                        val bzB0I =
                          if fits63Upd andalso phiChi = 4 then
                            Vector.map (fn v => Vector.map (fn bj => Vector.sub (bj, 0)) v) bzBI
                          else Vector.fromList []
                        val bzB1I =
                          if fits63Upd andalso phiChi = 4 then
                            Vector.map (fn v => Vector.map (fn bj => Vector.sub (bj, 1)) v) bzBI
                          else Vector.fromList []
                        val bzB2I =
                          if fits63Upd andalso phiChi = 4 then
                            Vector.map (fn v => Vector.map (fn bj => Vector.sub (bj, 2)) v) bzBI
                          else Vector.fromList []
                        val bzB3I =
                          if fits63Upd andalso phiChi = 4 then
                            Vector.map (fn v => Vector.map (fn bj => Vector.sub (bj, 3)) v) bzBI
                          else Vector.fromList []
                        val mCoeffsI =
                          if fits63Upd then Vector.map IntInf.toInt mCoeffs else Vector.fromList []
                        val rArrI =
                          if fits63Upd then
                            Array.tabulate (rank, fn r =>
                              let val zRow = Vector.sub (matZ, Vector.sub (rowPivs, r))
                              in
                                Array.tabulate (dK, fn k =>
                                  let val cEntry = Vector.sub (zRow, Vector.sub (freeCols, k))
                                  in Array.tabulate (phiChi, fn b => ~(IntInf.toInt (Vector.sub (cEntry, b)))) end)
                              end)
                          else Array.tabulate (0, fn _ => Array.tabulate (0, fn _ => Array.array (0, 0)))
                        val bufI = Array.array (2 * phiChi, 0)
                        val rArr =
                          if fits63Upd then Array.tabulate (0, fn _ => Array.tabulate (0, fn _ => Array.array (0, i0)))
                          else
                            Array.tabulate (rank, fn r =>
                              let val zRow = Vector.sub (matZ, Vector.sub (rowPivs, r))
                              in
                                Array.tabulate (dK, fn k =>
                                  let val cEntry = Vector.sub (zRow, Vector.sub (freeCols, k))
                                  in Array.tabulate (phiChi, fn b => IntInf.~ (Vector.sub (cEntry, b))) end)
                              end)
                        val xAcc = Array.tabulate (rank, fn _ =>
                          Array.tabulate (dK, fn _ => Array.array (phiChi, i0)))
                        val xStepT = Array.tabulate (dK, fn _ =>
                          Array.tabulate (rank, fn _ => Array.array (phiChi, 0)))
                        val rModT = Array.tabulate (phiChi, fn _ =>
                          Array.tabulate (dK, fn _ => Array.array (rank, 0)))
                        val xModS = Array.tabulate (phiChi, fn _ =>
                          Array.tabulate (rank, fn _ => Array.array (dK, 0)))
                        val buf = Array.array (2 * phiChi, i0)
                        fun allZeroR () =
                          if fits63Upd then
                            let
                              fun chkR r =
                                if r >= rank then true
                                else
                                  let
                                    val rr = Array.sub (rArrI, r)
                                    fun chkK k =
                                      if k >= dK then true
                                      else
                                        let
                                          val rrk = Array.sub (rr, k)
                                          fun chkB b = if b >= phiChi then true else Array.sub (rrk, b) = 0 andalso chkB (b + 1)
                                        in chkB 0 andalso chkK (k + 1) end
                                  in chkK 0 andalso chkR (r + 1) end
                            in chkR 0 end
                          else
                            let
                              fun chkR r =
                                if r >= rank then true
                                else
                                  let
                                    val rr = Array.sub (rArr, r)
                                    fun chkK k =
                                      if k >= dK then true
                                      else
                                        let
                                          val rrk = Array.sub (rr, k)
                                          fun chkB b = if b >= phiChi then true else Array.sub (rrk, b) = i0 andalso chkB (b + 1)
                                        in chkB 0 andalso chkK (k + 1) end
                                  in chkK 0 andalso chkR (r + 1) end
                            in chkR 0 end
                        fun buildCandExact () =
                          let
                            val outArr = Array.tabulate (nCols, fn _ => Array.array (dK, RatPoly.zero))
                            val () = ignore (List.tabulate (dK, fn k =>
                              Array.update (Array.sub (outArr, Vector.sub (freeCols, k)), k, RatPoly.one)))
                            val () =
                              let
                                fun setR r =
                                  if r >= rank then ()
                                  else
                                    let
                                      val pc = Vector.sub (pivCols, r)
                                      val oRow = Array.sub (outArr, pc)
                                      val xRow = Array.sub (xAcc, r)
                                      fun setK k =
                                        if k >= dK then ()
                                        else
                                          let val xb = Array.sub (xRow, k)
                                          in
                                            Array.update (oRow, k, RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b =>
                                              Rational.fromIntInf (Array.sub (xb, b)))));
                                            setK (k + 1)
                                          end
                                    in setK 0; setR (r + 1) end
                              in setR 0 end
                          in
                            Vector.tabulate (nCols, fn c => Array.vector (Array.sub (outArr, c)))
                          end
                        fun tryReconCand (pPow : IntInf.int) : RatPoly.t vector vector option =
                          let
                            val outArr = Array.tabulate (nCols, fn _ => Array.array (dK, RatPoly.zero))
                            val () = ignore (List.tabulate (dK, fn k =>
                              Array.update (Array.sub (outArr, Vector.sub (freeCols, k)), k, RatPoly.one)))
                            fun recR r =
                              if r >= rank then true
                              else
                                let
                                  val pc = Vector.sub (pivCols, r)
                                  val oRow = Array.sub (outArr, pc)
                                  val xRow = Array.sub (xAcc, r)
                                  fun recK k =
                                    if k >= dK then true
                                    else
                                      let
                                        val xrk = Array.sub (xRow, k)
                                        val qArr = Array.array (phiChi, Rational.zero)
                                        fun recB b =
                                          if b >= phiChi then true
                                          else
                                            case ratRecon (Array.sub (xrk, b), pPow) of
                                              NONE => false
                                            | SOME q => (Array.update (qArr, b, q); recB (b + 1))
                                      in
                                        if recB 0 then
                                          (Array.update (oRow, k, RatPoly.fromCoeffs (Array.vector qArr));
                                           recK (k + 1))
                                        else false
                                      end
                                in recK 0 andalso recR (r + 1) end
                          in
                            if recR 0 then
                              let val cand = Vector.tabulate (nCols, fn c => Array.vector (Array.sub (outArr, c)))
                              in if verifyExact (cand, dK) then SOME cand else NONE end
                            else NONE
                          end
                        fun liftStep (nStep : int, pPow : IntInf.int) : RatPoly.t vector vector option =
                          if allZeroR () then
                            let val cand = buildCandExact ()
                            in if verifyExact (cand, dK) then SOME cand else NONE end
                          else if nStep > 240 then NONE
                          else
                            let
                              val checkNow =
                                nStep = 2 orelse nStep = 4 orelse nStep = 8 orelse nStep = 12
                                orelse nStep = 16 orelse nStep = 24 orelse (nStep > 24 andalso nStep mod 8 = 0)
                              val hitOpt =
                                if checkNow andalso IntInf.> (pPow, IntInf.fromInt 1000000) then
                                  tryReconCand pPow
                                else NONE
                            in
                              case hitOpt of
                                SOME cand => SOME cand
                              | NONE =>
                                  let
                                    (* 1. Evaluate R mod p at all roots *)
                                    fun evalR r =
                                      if r >= rank then ()
                                      else if fits63Upd then
                                        let
                                          val rr = Array.sub (rArrI, r)
                                          fun evalK k =
                                            if k >= dK then ()
                                            else
                                              let
                                                val rrk = Array.sub (rr, k)
                                                val cMods = Vector.tabulate (phiChi, fn b =>
                                                  let val v = Int.rem (Array.sub (rrk, b), pI)
                                                  in if v < 0 then v + pI else v end)
                                                fun evalS s =
                                                  if s >= phiChi then ()
                                                  else
                                                    let
                                                      val rk = Vector.sub (rootsI, s)
                                                      fun horner (b, acc) =
                                                        if b < 0 then acc
                                                        else horner (b - 1, (acc * rk + Vector.sub (cMods, b)) mod pI)
                                                    in
                                                      Array.update (Array.sub (Array.sub (rModT, s), k), r, horner (phiChi - 1, 0));
                                                      evalS (s + 1)
                                                    end
                                              in evalS 0; evalK (k + 1) end
                                        in evalK 0; evalR (r + 1) end
                                      else
                                        let
                                          val rr = Array.sub (rArr, r)
                                          fun evalK k =
                                            if k >= dK then ()
                                            else
                                              let
                                                val rrk = Array.sub (rr, k)
                                                val cMods = Vector.tabulate (phiChi, fn b =>
                                                  IntInf.toInt (modPos (Array.sub (rrk, b), pInf)))
                                                fun evalS s =
                                                  if s >= phiChi then ()
                                                  else
                                                    let
                                                      val rk = Vector.sub (rootsI, s)
                                                      fun horner (b, acc) =
                                                        if b < 0 then acc
                                                        else horner (b - 1, (acc * rk + Vector.sub (cMods, b)) mod pI)
                                                    in
                                                      Array.update (Array.sub (Array.sub (rModT, s), k), r, horner (phiChi - 1, 0));
                                                      evalS (s + 1)
                                                    end
                                              in evalS 0; evalK (k + 1) end
                                        in evalK 0; evalR (r + 1) end
                                    val () = evalR 0
                                    (* 2. X_s = Binv[s] * R_s mod p *)
                                    fun mulS s =
                                      if s >= phiChi then ()
                                      else
                                        let
                                          val invS = Vector.sub (bInvs, s)
                                          val rST = Array.sub (rModT, s)
                                          val xS = Array.sub (xModS, s)
                                          fun mulK k =
                                            if k >= dK then ()
                                            else
                                              let
                                                val rCol = Array.sub (rST, k)
                                                fun mulR r =
                                                  if r >= rank then ()
                                                  else
                                                    let
                                                      val invRow = Array.sub (invS, r)
                                                      fun sumJ (j, cnt, acc) =
                                                        if j >= rank then acc mod pI
                                                        else
                                                          let
                                                            val rjk = Array.sub (rCol, j)
                                                          in
                                                            if rjk = 0 then sumJ (j + 1, cnt, acc)
                                                            else
                                                              let val aij = Array.sub (invRow, j)
                                                              in
                                                                if aij = 0 then sumJ (j + 1, cnt, acc)
                                                                else if cnt >= 30 then sumJ (j + 1, 0, (acc + aij * rjk) mod pI)
                                                                else sumJ (j + 1, cnt + 1, acc + aij * rjk)
                                                              end
                                                          end
                                                    in
                                                      Array.update (Array.sub (xS, r), k, sumJ (0, 0, 0));
                                                      mulR (r + 1)
                                                    end
                                              in mulR 0; mulK (k + 1) end
                                        in mulK 0; mulS (s + 1) end
                                    val () = mulS 0
                                    (* 3. Interpolate X_i and accumulate X_acc += pPow * X_i *)
                                    fun interpR r =
                                      if r >= rank then ()
                                      else
                                        let
                                          val xARow = Array.sub (xAcc, r)
                                          fun interpK k =
                                            if k >= dK then ()
                                            else
                                              let
                                                val xs = Array.sub (Array.sub (xStepT, k), r)
                                                val xa = Array.sub (xARow, k)
                                                fun interpB b =
                                                  if b >= phiChi then ()
                                                  else
                                                    let
                                                      val invRow = Array.sub (vInv, b)
                                                      fun sumS (s, acc) =
                                                        if s >= phiChi then acc mod pI
                                                        else
                                                          let
                                                            val wS = Array.sub (invRow, s)
                                                            val vS = Array.sub (Array.sub (Array.sub (xModS, s), r), k)
                                                          in sumS (s + 1, (acc + wS * vS) mod pI) end
                                                      val v = sumS (0, 0)
                                                      val vC = if v > halfPI then v - pI else v
                                                    in
                                                      Array.update (xs, b, vC);
                                                      if vC <> 0 then
                                                        Array.update (xa, b, IntInf.+ (Array.sub (xa, b), IntInf.* (pPow, IntInf.fromInt vC)))
                                                      else ();
                                                      interpB (b + 1)
                                                    end
                                              in interpB 0; interpK (k + 1) end
                                        in interpK 0; interpR (r + 1) end
                                    val () = interpR 0
                                    (* 4. R_next = (R - B_Z * X_i) / p *)
                                    fun updNextRInt r =
                                      if r >= rank then true
                                      else
                                        let
                                          val rr = Array.sub (rArrI, r)
                                          val bzJ = Vector.sub (bzJI, r)
                                          val bzB = Vector.sub (bzBI, r)
                                          val nzLen = Vector.length bzJ
                                          fun updNextK k =
                                            if k >= dK then true
                                            else
                                              let
                                                val rrk = Array.sub (rr, k)
                                                val xCol = Array.sub (xStepT, k)
                                                fun initB b =
                                                  if b >= 2 * phiChi then ()
                                                  else (Array.update (bufI, b, if b < phiChi then Array.sub (rrk, b) else 0); initB (b + 1))
                                                val () = initB 0
                                                val () =
                                                  if phiChi = 4 then
                                                    let
                                                      val bz0 = Vector.sub (bzB0I, r)
                                                      val bz1 = Vector.sub (bzB1I, r)
                                                      val bz2 = Vector.sub (bzB2I, r)
                                                      val bz3 = Vector.sub (bzB3I, r)
                                                      fun loop4 idx =
                                                        if idx >= nzLen then ()
                                                        else
                                                          let
                                                            val xjk = Array.sub (xCol, Vector.sub (bzJ, idx))
                                                            val x0 = Array.sub (xjk, 0)
                                                            val x1 = Array.sub (xjk, 1)
                                                            val x2 = Array.sub (xjk, 2)
                                                            val x3 = Array.sub (xjk, 3)
                                                          in
                                                            if x0 = 0 andalso x1 = 0 andalso x2 = 0 andalso x3 = 0 then loop4 (idx + 1)
                                                            else
                                                              let
                                                                val a0 = Vector.sub (bz0, idx)
                                                                val a1 = Vector.sub (bz1, idx)
                                                                val a2 = Vector.sub (bz2, idx)
                                                                val a3 = Vector.sub (bz3, idx)
                                                              in
                                                                Array.update (bufI, 0, Array.sub (bufI, 0) - a0 * x0);
                                                                Array.update (bufI, 1, Array.sub (bufI, 1) - (a0 * x1 + a1 * x0));
                                                                Array.update (bufI, 2, Array.sub (bufI, 2) - (a0 * x2 + a1 * x1 + a2 * x0));
                                                                Array.update (bufI, 3, Array.sub (bufI, 3) - (a0 * x3 + a1 * x2 + a2 * x1 + a3 * x0));
                                                                Array.update (bufI, 4, Array.sub (bufI, 4) - (a1 * x3 + a2 * x2 + a3 * x1));
                                                                Array.update (bufI, 5, Array.sub (bufI, 5) - (a2 * x3 + a3 * x2));
                                                                Array.update (bufI, 6, Array.sub (bufI, 6) - a3 * x3);
                                                                loop4 (idx + 1)
                                                              end
                                                          end
                                                    in loop4 0 end
                                                  else if phiChi = 2 then
                                                    let
                                                      fun loop2 idx =
                                                        if idx >= nzLen then ()
                                                        else
                                                          let
                                                            val xjk = Array.sub (xCol, Vector.sub (bzJ, idx))
                                                            val x0 = Array.sub (xjk, 0)
                                                            val x1 = Array.sub (xjk, 1)
                                                          in
                                                            if x0 = 0 andalso x1 = 0 then loop2 (idx + 1)
                                                            else
                                                              let
                                                                val bj = Vector.sub (bzB, idx)
                                                                val a0 = Vector.sub (bj, 0)
                                                                val a1 = Vector.sub (bj, 1)
                                                              in
                                                                Array.update (bufI, 0, Array.sub (bufI, 0) - a0 * x0);
                                                                Array.update (bufI, 1, Array.sub (bufI, 1) - (a0 * x1 + a1 * x0));
                                                                Array.update (bufI, 2, Array.sub (bufI, 2) - a1 * x1);
                                                                loop2 (idx + 1)
                                                              end
                                                          end
                                                    in loop2 0 end
                                                  else
                                                    let
                                                      fun loopG idx =
                                                        if idx >= nzLen then ()
                                                        else
                                                          let
                                                            val xjk = Array.sub (xCol, Vector.sub (bzJ, idx))
                                                            val bj = Vector.sub (bzB, idx)
                                                            fun subBIdx bIdx =
                                                              if bIdx >= phiChi then ()
                                                              else
                                                                let val xb = Array.sub (xjk, bIdx)
                                                                in
                                                                  if xb <> 0 then
                                                                    let
                                                                      fun subAIdx aIdx =
                                                                        if aIdx >= phiChi then ()
                                                                        else
                                                                          let val ba = Vector.sub (bj, aIdx)
                                                                          in
                                                                            if ba <> 0 then
                                                                              Array.update (bufI, aIdx + bIdx,
                                                                                Array.sub (bufI, aIdx + bIdx) - ba * xb)
                                                                            else ();
                                                                            subAIdx (aIdx + 1)
                                                                          end
                                                                    in subAIdx 0 end
                                                                  else ();
                                                                  subBIdx (bIdx + 1)
                                                                end
                                                          in subBIdx 0; loopG (idx + 1) end
                                                    in loopG 0 end
                                                fun redDeg deg =
                                                  if deg < phiChi then ()
                                                  else
                                                    let val q = Array.sub (bufI, deg)
                                                    in
                                                      if q = 0 then redDeg (deg - 1)
                                                      else
                                                        let
                                                          fun subM b =
                                                            if b > phiChi then ()
                                                            else
                                                              let val idx = deg - phiChi + b
                                                              in
                                                                Array.update (bufI, idx, Array.sub (bufI, idx) - q * Vector.sub (mCoeffsI, b));
                                                                subM (b + 1)
                                                              end
                                                        in subM 0; redDeg (deg - 1) end
                                                    end
                                                val () = redDeg (2 * phiChi - 2)
                                                fun divP b =
                                                  if b >= phiChi then true
                                                  else
                                                    let
                                                      val v = Array.sub (bufI, b)
                                                      val rem = Int.rem (v, pI)
                                                    in
                                                      if rem <> 0 then false
                                                      else (Array.update (rrk, b, Int.quot (v, pI)); divP (b + 1))
                                                    end
                                              in
                                                divP 0 andalso updNextK (k + 1)
                                              end
                                        in
                                          updNextK 0 andalso updNextRInt (r + 1)
                                        end
                                    fun updNextR r =
                                      if r >= rank then true
                                      else
                                        let
                                          val rr = Array.sub (rArr, r)
                                          val bzRow = Vector.sub (bzNonZero, r)
                                          fun updNextK k =
                                            if k >= dK then true
                                            else
                                              let
                                                val rrk = Array.sub (rr, k)
                                                fun initB b =
                                                  if b >= 2 * phiChi then ()
                                                  else (Array.update (buf, b, if b < phiChi then Array.sub (rrk, b) else i0); initB (b + 1))
                                                val () = initB 0
                                                val () = List.app (fn (j, bj) =>
                                                  let val xjk = Array.sub (Array.sub (xStepT, k), j)
                                                  in
                                                    let
                                                      fun subBIdx bIdx =
                                                        if bIdx >= phiChi then ()
                                                        else
                                                          let val xb = Array.sub (xjk, bIdx)
                                                          in
                                                            if xb <> 0 then
                                                              let
                                                                val xbInf = IntInf.fromInt xb
                                                                fun subAIdx aIdx =
                                                                  if aIdx >= phiChi then ()
                                                                  else
                                                                    let val ba = Vector.sub (bj, aIdx)
                                                                    in
                                                                      if ba <> i0 then
                                                                        Array.update (buf, aIdx + bIdx,
                                                                          IntInf.- (Array.sub (buf, aIdx + bIdx), IntInf.* (ba, xbInf)))
                                                                      else ();
                                                                      subAIdx (aIdx + 1)
                                                                    end
                                                              in subAIdx 0 end
                                                            else ();
                                                            subBIdx (bIdx + 1)
                                                          end
                                                    in subBIdx 0 end
                                                  end) bzRow
                                                fun redDeg deg =
                                                  if deg < phiChi then ()
                                                  else
                                                    let val q = Array.sub (buf, deg)
                                                    in
                                                      if q = i0 then redDeg (deg - 1)
                                                      else
                                                        let
                                                          fun subM b =
                                                            if b > phiChi then ()
                                                            else
                                                              let val idx = deg - phiChi + b
                                                              in
                                                                Array.update (buf, idx, IntInf.- (Array.sub (buf, idx), IntInf.* (q, Vector.sub (mCoeffs, b))));
                                                                subM (b + 1)
                                                              end
                                                        in subM 0; redDeg (deg - 1) end
                                                    end
                                                val () = redDeg (2 * phiChi - 2)
                                                fun divP b =
                                                  if b >= phiChi then true
                                                  else
                                                    let val (q, rem) = IntInf.quotRem (Array.sub (buf, b), pInf)
                                                    in
                                                      if rem <> i0 then false
                                                      else (Array.update (rrk, b, q); divP (b + 1))
                                                    end
                                              in
                                                divP 0 andalso updNextK (k + 1)
                                              end
                                        in
                                          updNextK 0 andalso updNextR (r + 1)
                                        end
                                  in
                                    if (if fits63Upd then updNextRInt 0 else updNextR 0) then
                                      liftStep (nStep + 1, IntInf.* (pPow, pInf))
                                    else NONE
                                  end
                            end
                      in
                        liftStep (0, i1)
                      end
                  end
            end
        in
          if nCols > 20 andalso nRows > 20 andalso has63Int then
            case dixonKerCF () of
              SOME res => res
            | NONE =>
                let
                  val (p0, k1, piv0, ker0) = findFirstPrime kStart
                  val dK0 = Array.length (Array.sub (ker0, 0))
                in
                  if dK0 = 0 then Vector.tabulate (nCols, fn _ => Vector.fromList [])
                  else tryPrimes (k1, 1, p0, ker0, piv0)
                end
          else
            let
              val (p0, k1, piv0, ker0) = findFirstPrime kStart
              val dK0 = Array.length (Array.sub (ker0, 0))
            in
              if dK0 = 0 then Vector.tabulate (nCols, fn _ => Vector.fromList [])
              else tryPrimes (k1, 1, p0, ker0, piv0)
            end
        end
    end

  (* Fast modular rank-selection + multi-modular echelonization avoiding rational expression swell *)
  fun buildIntegralNewBasisOpt (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                                dNew : int, echelonize : bool) : form list =
    if dNew <= 0 then []
    else
      let
        val p = {level = n, weight = Rational.fromInt k, nebentypus = (g, chi)}
        val cf = charFieldOf (g, chi)
        val ctx = cfFieldCtx cf
        val ring = #ring ctx
        val addF = #add ring
        val mulF = #mul ring
        val phiChi = IntPoly.degree (#poly cf)
        val ordChi = #order cf
        val ordInf = IntInf.fromInt ordChi
        val bBound = Int.max (dNew + 4, sturmBoundRaw (n, Rational.fromInt k) + 2)
        val nCols = bBound + 1
        val mMax = Int.max (bBound + 4, 2 * dNew + 4)
        val mInit = Int.min (mMax, dNew + 6)
        fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
          let val r = IntInf.rem (a, m)
          in if IntInf.< (r, i0) then IntInf.+ (r, m) else r end
        fun powMod (a : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
          let
            fun go (b, ex, acc) =
              if ex <= i0 then acc
              else
                let val nxt = if IntInf.rem (ex, i2) = i1 then IntInf.rem (IntInf.* (acc, b), m) else acc
                in go (IntInf.rem (IntInf.* (b, b), m), IntInf.quot (ex, i2), nxt) end
          in
            go (modPos (a, m), e, i1)
          end
        fun invModP (a : IntInf.int, m : IntInf.int) : IntInf.int =
          let val {u, ...} = FactorInt.gcdExt (modPos (a, m), m)
          in modPos (u, m) end
        fun isPrimeSmall (x : IntInf.int) : bool =
          if IntInf.< (x, i2) then false
          else if x = i2 orelse x = i3 orelse x = IntInf.fromInt 5 then true
          else if IntInf.rem (x, i2) = i0 orelse IntInf.rem (x, i3) = i0 then false
          else
            let
              fun decomp (d, s) = if IntInf.rem (d, i2) = i0 then decomp (IntInf.quot (d, i2), s + 1) else (d, s)
              val (d, s) = decomp (IntInf.- (x, i1), 0)
              val xm1 = IntInf.- (x, i1)
              fun passBase a =
                let val v = powMod (IntInf.fromInt a, d, x)
                in
                  if v = i1 orelse v = xm1 then true
                  else
                    let
                      fun step (r, cur) =
                        if r >= s then false
                        else
                          let val nxt = IntInf.rem (IntInf.* (cur, cur), x)
                          in if nxt = xm1 then true else step (r + 1, nxt) end
                    in step (1, v) end
                end
            in
              passBase 2 andalso passBase 3 andalso passBase 5 andalso passBase 7 andalso passBase 11
            end
        fun fastSelectCands (cands : (int * RatPoly.t vector) list) : ((int * RatPoly.t vector) list * int list) option =
          let
            fun hasBadDen pTest =
              List.exists (fn (_, vec) =>
                Vector.exists (fn rp =>
                  let
                    fun chkB b =
                      if b >= phiChi then false
                      else IntInf.rem (Rational.den (RatPoly.coeff (rp, b)), pTest) = i0 orelse chkB (b + 1)
                  in chkB 0 end) vec) cands
            val (pMod, rootEval) =
              if #isRat cf then
                let
                  fun findP kS =
                    let val cand = IntInf.+ (IntInf.fromInt 268435459, IntInf.* (kS, i2))
                    in if not (hasBadDen cand) andalso isPrimeSmall cand then cand else findP (IntInf.+ (kS, i1)) end
                in (findP i0, i0) end
              else
                let
                  val kStart = IntInf.+ (IntInf.quot (powInf (i2, 29), ordInf), i1)
                  fun findP kS =
                    let val cand = IntInf.+ (IntInf.* (kS, ordInf), i1)
                    in if not (hasBadDen cand) andalso isPrimeSmall cand then cand else findP (IntInf.+ (kS, i1)) end
                  val pTest = findP kStart
                  val pm1 = IntInf.- (pTest, i1)
                  val qFacs = List.map #1 (#factors (FactorInt.factorInt pm1))
                  fun findGen a =
                    let val aInf = IntInf.fromInt a
                    in if List.all (fn q => powMod (aInf, IntInf.quot (pm1, q), pTest) <> i1) qFacs then aInf else findGen (a + 1) end
                  val zeta = powMod (findGen 2, IntInf.quot (pm1, ordInf), pTest)
                in
                  (pTest, zeta)
                end
            fun evalVecModP (vec : RatPoly.t vector) : IntInf.int array =
              Array.tabulate (nCols, fn c =>
                let val rp = Vector.sub (vec, c)
                in
                  if #isRat cf then
                    let val q = RatPoly.coeff (rp, 0)
                    in IntInf.rem (IntInf.* (modPos (Rational.num q, pMod), invModP (Rational.den q, pMod)), pMod) end
                  else
                    let
                      fun evalB (b, acc) =
                        if b < 0 then acc
                        else
                          let
                            val q = RatPoly.coeff (rp, b)
                            val qMod = IntInf.rem (IntInf.* (modPos (Rational.num q, pMod), invModP (Rational.den q, pMod)), pMod)
                          in
                            evalB (b - 1, IntInf.rem (IntInf.+ (IntInf.* (acc, rootEval), qMod), pMod))
                          end
                    in evalB (phiChi - 1, i0) end
                end)
            fun go ([], _, accChosen, accPivs) = (List.rev accChosen, List.rev accPivs)
              | go ((m, vec) :: rest, pivRows, accChosen, accPivs) =
                  if List.length accChosen >= dNew then (List.rev accChosen, List.rev accPivs)
                  else
                    let
                      val row = evalVecModP vec
                      val () = List.app (fn (pCol, pRow) =>
                        let val fac = Array.sub (row, pCol)
                        in
                          if fac = i0 then ()
                          else
                            let
                              fun upd j =
                                if j >= nCols then ()
                                else
                                  let
                                    val nv = IntInf.- (Array.sub (row, j), IntInf.rem (IntInf.* (fac, Array.sub (pRow, j)), pMod))
                                  in
                                    Array.update (row, j, if IntInf.< (nv, i0) then IntInf.+ (nv, pMod) else nv);
                                    upd (j + 1)
                                  end
                            in upd 0 end
                        end) pivRows
                      fun firstNz j =
                        if j >= nCols then NONE
                        else if Array.sub (row, j) <> i0 then SOME j
                        else firstNz (j + 1)
                    in
                      case firstNz 0 of
                        NONE => go (rest, pivRows, accChosen, accPivs)
                      | SOME pCol =>
                          let
                            val invP = invModP (Array.sub (row, pCol), pMod)
                            fun norm j =
                              if j >= nCols then ()
                              else (Array.update (row, j, IntInf.rem (IntInf.* (Array.sub (row, j), invP), pMod)); norm (j + 1))
                          in
                            norm pCol;
                            go (rest, pivRows @ [(pCol, row)], (m, vec) :: accChosen, pCol :: accPivs)
                          end
                    end
            val (ch, pivs) = go (cands, [], [], [])
          in
            if List.length ch >= dNew then SOME (ch, pivs) else NONE
          end
        fun findBasis mLim =
          let
            val tv = newTracesVec (n, k, g, chi, cf, bBound * mLim)
            val cands = List.tabulate (mLim, fn idx =>
              let val m = idx + 1
              in (m, applyHeckeIntegralToVec (n, k, g, chi, cf, tv, m, bBound)) end)
          in
            case fastSelectCands cands of
              SOME (ch, pivs) => (tv, ch, SOME pivs)
            | NONE =>
                if mLim < mMax then findBasis (Int.min (mMax, 2 * mLim))
                else (tv, incrementalPivotFilter (ctx, cands, dNew), NONE)
          end
        val (trVec, chosen, pivColsOpt) = findBasis mInit
        val mList = List.map #1 chosen
        val rawMat = Vector.fromList (List.map (fn (_, v) => v) chosen)
        val nRows = List.length chosen
        val rowCMatOpt : RatPoly.t vector vector option =
          if not echelonize then NONE
          else SOME (
          case pivColsOpt of
            SOME pivCols =>
              let
                val pivVec = Vector.fromList pivCols
                val negOne = RatPoly.const (Rational.fromInt ~1)
                val sysMat = Vector.tabulate (nRows, fn r =>
                  let val pCol = Vector.sub (pivVec, r)
                  in
                    Vector.tabulate (2 * nRows, fn c =>
                      if c < nRows then Vector.sub (Vector.sub (rawMat, c), pCol)
                      else if c - nRows = r then negOne
                      else RatPoly.zero)
                  end)
                val kMat = fastKerCF (cf, sysMat)
              in
                Vector.tabulate (nRows, fn r =>
                  Vector.tabulate (nRows, fn j => Vector.sub (Vector.sub (kMat, j), r)))
              end
          | NONE =>
              let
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
              in
                Vector.tabulate (nRows, fn r => Array.vector (#2 (Array.sub (matArr, r))))
              end)
        val mVec = Vector.fromList mList
        val maxMChosen = List.foldl Int.max 1 mList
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
          case rowCMatOpt of
            NONE =>
              makeForm (p, #poly cf, "NewCuspidal(" ^ Int.toString n ^ ", " ^ Int.toString k ^ ")#" ^ Int.toString (rowIdx + 1), NONE,
                fn maxOut => Vector.sub (getHvVec maxOut, rowIdx))
          | SOME rowCMat =>
              let
                val rowC = Vector.sub (rowCMat, rowIdx)
                val terms = List.mapPartial (fn j =>
                  let val cj = Vector.sub (rowC, j)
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

  fun buildIntegralNewBasis (n : int, k : int, g : ZnStar.group, chi : ZnStar.dchar,
                             dNew : int) : form list =
    buildIntegralNewBasisOpt (n, k, g, chi, dNew, true)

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
      val (pf, fpF) = params f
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
          if allRat 0 andalso basisAllRat bs then
            let
              val rhs = ratMatFromColVecs ([Vector.map (fn rp => RatPoly.coeff (rp, 0)) vf], b + 1)
              val mat = ratMatFromColVecs (List.map (fn bi =>
                Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (bi, b))) bs, b + 1)
            in
              case ratSolveRectRight (mat, rhs) of
                NONE => NONE
              | SOME sol => SOME (Vector.tabulate (#dimVal s, fn r => RatMat.sub (sol, r, 0)))
            end
          else
            let
              val cf = charFieldOf (#nebentypus p)
            in
              if #isRat cf then NONE
              else if fpF <> #poly cf andalso IntPoly.degree fpF > 1 then NONE
              else
                let
                  val phiChi = IntPoly.degree (#poly cf)
                  val nRows = (b + 1) * phiChi
                  fun flattenVec (v : RatPoly.t vector) : Rational.t vector =
                    Vector.tabulate (nRows, fn idx =>
                      RatPoly.coeff (Vector.sub (v, idx div phiChi), idx mod phiChi))
                  val vfFlat =
                    if IntPoly.degree fpF <= 1 then
                      flattenVec (Vector.map (fn rp => RatPoly.const (RatPoly.coeff (rp, 0))) vf)
                    else flattenVec vf
                  val rhs = ratMatFromColVecs ([vfFlat], nRows)
                  val mat = ratMatFromColVecs (List.map (fn bi => flattenVec (ensureCoefs (bi, b))) bs, nRows)
                in
                  case ratSolveRectRight (mat, rhs) of
                    NONE => NONE
                  | SOME sol => SOME (Vector.tabulate (#dimVal s, fn r => RatMat.sub (sol, r, 0)))
                end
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
                  let
                    val maxIn = safeToInt ("ModForm.hecke", IntInf.* (IntInf.fromInt maxOut, IntInf.fromInt m))
                    val big = ensureCoefs (f, maxIn)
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
                    val maxIn = safeToInt ("ModForm.hecke", IntInf.* (IntInf.fromInt maxOut, mInf))
                    val big = ensureCoefs (f, maxIn)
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
                                  val dPow = powRat (Rational.fromIntInf d, k - 1)
                                  val term = RatPoly.scale (dPow, chD)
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
                                    val idx = (r div dInt) * (m div dInt)
                                    val chD = embChi (evalChiField (cf, g, chi, d))
                                    val dPow = powRat (Rational.fromIntInf d, k - 1)
                                    val term = mulU (RatPoly.scale (dPow, chD),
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
          in
            if fp = #poly cf then
              makeForm (p, fp, "T_" ^ Int.toString m ^ "(" ^ describe f ^ ")", NONE,
                fn maxOut => applyHeckeHalfToVec (n, r, g, chi, cf, fn req => ensureCoefs (f, req), m, maxOut))
            else
              let
                val (fpU, embF, embChi) = unifyFields (fp, #poly cf)
                val ctxU = ratPolyFieldCtx (RatPoly.fromIntPoly fpU)
              in
                makeForm (p, fpU, "T_" ^ Int.toString m ^ "(" ^ describe f ^ ")", NONE,
                  fn maxOut =>
                    applyHeckeHalfToVecCtx (n, r, ctxU,
                      fn x => embChi (evalChiField (cf, g, chi, x)),
                      fn req => Vector.map embF (ensureCoefs (f, req)),
                      m, maxOut))
              end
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
            case ratSolveRectRight (bMat, tMat) of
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

  and buildIntegralSpaceGE2Opt (p : params, k : int, kind : subspace_kind, echelonize : bool) : space =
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
      val newForms = if needNew then buildIntegralNewBasisOpt (n, k, g, chi, newDim, echelonize) else []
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
                      val Space spM = buildIntegralSpaceGE2Opt (pM, k, NewCuspidal, echelonize)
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

  and buildIntegralSpaceGE2 (p : params, k : int, kind : subspace_kind) : space =
    buildIntegralSpaceGE2Opt (p, k, kind, true)

  and buildIntegralSpaceGE2Raw (p : params, k : int, kind : subspace_kind) : space =
    buildIntegralSpaceGE2Opt (p, k, kind, false)

  (* Weight 1 via S_3 * g_2 = S_3 * g_1 (when 4 | N) or S_5 * E_6 = S_7 * E_4 theorem *)
  and buildWeight1Space (p : params, kind : subspace_kind) : space =
    let
      val w1Cache : (int * subspace_kind * space) list ref = ref []
      fun buildW1Memo (pCur : params, kCur : subspace_kind) : space =
        let val nCur = #level pCur
        in
          case List.find (fn (m, kk, _) => m = nCur andalso kk = kCur) (!w1Cache) of
            SOME (_, _, sp) => sp
          | NONE =>
              let val sp = buildW1Uncached (pCur, kCur)
              in w1Cache := (nCur, kCur, sp) :: (!w1Cache); sp end
        end
      and buildW1Uncached (p : params, kind : subspace_kind) : space =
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
      fun convRatPos (uv : RatPoly.t vector, gv : Rational.t vector, mx : int) : RatPoly.t vector =
        Vector.tabulate (mx + 1, fn i =>
          let
            fun sumJ (j, acc) =
              if j > i then acc
              else
                let val gj = Vector.sub (gv, j)
                in
                  if Rational.isZero gj then sumJ (j + 1, acc)
                  else
                    let val uj = Vector.sub (uv, i - j)
                    in
                      if RatPoly.isZero uj then sumJ (j + 1, acc)
                      else sumJ (j + 1, #add ring (acc, RatPoly.scale (gj, uj)))
                    end
                end
          in
            sumJ (0, RatPoly.zero)
          end)
      fun convRatNeg (uv : RatPoly.t vector, gv : Rational.t vector, mx : int) : RatPoly.t vector =
        Vector.tabulate (mx + 1, fn i =>
          let
            fun sumJ (j, acc) =
              if j > i then acc
              else
                let val gj = Vector.sub (gv, j)
                in
                  if Rational.isZero gj then sumJ (j + 1, acc)
                  else
                    let val uj = Vector.sub (uv, i - j)
                    in
                      if RatPoly.isZero uj then sumJ (j + 1, acc)
                      else sumJ (j + 1, subF (acc, RatPoly.scale (gj, uj)))
                    end
                end
          in
            sumJ (0, RatPoly.zero)
          end)
      val phiChi = IntPoly.degree (#poly cf)
      val mCoeffs = Vector.tabulate (phiChi + 1, fn i => IntPoly.coeff (#poly cf, i))
      fun redPolyArr (buf : IntInf.int array) : IntInf.int vector =
        let
          fun redDeg deg =
            if deg < phiChi then ()
            else
              let val q = Array.sub (buf, deg)
              in
                if q = i0 then redDeg (deg - 1)
                else
                  let
                    fun subB b =
                      if b > phiChi then ()
                      else
                        let val idx = deg - phiChi + b
                        in
                          Array.update (buf, idx, IntInf.- (Array.sub (buf, idx), IntInf.* (q, Vector.sub (mCoeffs, b))));
                          subB (b + 1)
                        end
                  in
                    subB 0; redDeg (deg - 1)
                  end
              end
        in
          redDeg (2 * phiChi - 2);
          Vector.tabulate (phiChi, fn b => Array.sub (buf, b))
        end
      fun linCombPolys (alphas : RatPoly.t vector, uArr : RatPoly.t vector vector, mx : int) : RatPoly.t vector =
        let
          val aLen = Vector.length alphas
          val active = List.mapPartial (fn i =>
            let val ai = Vector.sub (alphas, i)
            in if #isZero ring ai then NONE else SOME (i, ai) end) (List.tabulate (aLen, fn i => i))
        in
          if List.null active then Vector.tabulate (mx + 1, fn _ => RatPoly.zero)
          else
            let
              val alphaDen = List.foldl (fn ((_, ai), acc) =>
                let
                  fun fB (b, ac) = if b >= phiChi then ac else fB (b + 1, FactorInt.lcm (ac, Rational.den (RatPoly.coeff (ai, b))))
                in fB (0, acc) end) i1 active
              val uDen = List.foldl (fn ((i, _), acc) =>
                let
                  val uv = Vector.sub (uArr, i)
                  fun fR (r, ac) =
                    if r > mx then ac
                    else
                      let
                        val rp = Vector.sub (uv, r)
                        fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                      in fR (r + 1, fB (0, ac)) end
                in fR (0, acc) end) i1 active
              val denTot = IntInf.* (alphaDen, uDen)
              val activeZ = List.map (fn (i, ai) =>
                let
                  val aZ = Vector.tabulate (phiChi, fn b =>
                    let val q = RatPoly.coeff (ai, b)
                    in IntInf.* (Rational.num q, IntInf.quot (alphaDen, Rational.den q)) end)
                in (Vector.sub (uArr, i), aZ) end) active
              val buf = Array.array (2 * phiChi, i0)
            in
              Vector.tabulate (mx + 1, fn r =>
                let
                  fun zeroBuf k = if k >= 2 * phiChi then () else (Array.update (buf, k, i0); zeroBuf (k + 1))
                  val () = zeroBuf 0
                  val () = List.app (fn (uv, aZ) =>
                    let val rp = Vector.sub (uv, r)
                    in
                      if RatPoly.isZero rp then ()
                      else
                        let
                          fun loopB b =
                            if b >= phiChi then ()
                            else
                              let
                                val q = RatPoly.coeff (rp, b)
                                val ub = IntInf.* (Rational.num q, IntInf.quot (uDen, Rational.den q))
                              in
                                if ub <> i0 then
                                  let
                                    fun loopA aIdx =
                                      if aIdx >= phiChi then ()
                                      else
                                        let val aa = Vector.sub (aZ, aIdx)
                                        in
                                          if aa <> i0 then
                                            Array.update (buf, aIdx + b, IntInf.+ (Array.sub (buf, aIdx + b), IntInf.* (aa, ub)))
                                          else ();
                                          loopA (aIdx + 1)
                                        end
                                  in loopA 0 end
                                else ();
                                loopB (b + 1)
                              end
                        in loopB 0 end
                    end) activeZ
                  val redV = redPolyArr buf
                in
                  RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => Rational.make (Vector.sub (redV, b), denTot)))
                end)
            end
        end
      fun divByIntPowerSeries (numVec : RatPoly.t vector, denIntVec : IntInf.int vector, mx : int) : RatPoly.t vector =
        let
          val numDen =
            let
              fun fR (r, ac) =
                if r > mx then ac
                else
                  let
                    val rp = Vector.sub (numVec, r)
                    fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                  in fR (r + 1, fB (0, ac)) end
            in fR (0, i1) end
          val arr = Array.tabulate (mx + 1, fn r =>
            let val rp = Vector.sub (numVec, r)
            in
              Array.tabulate (phiChi, fn b =>
                let val q = RatPoly.coeff (rp, b)
                in IntInf.* (Rational.num q, IntInf.quot (numDen, Rational.den q)) end)
            end)
          fun fill i =
            if i > mx then ()
            else
              let
                val ai = Array.sub (arr, i)
                fun sumJ j =
                  if j >= i then ()
                  else
                    let val gij = Vector.sub (denIntVec, i - j)
                    in
                      if gij = i0 then sumJ (j + 1)
                      else
                        let
                          val aj = Array.sub (arr, j)
                          fun subB b =
                            if b >= phiChi then ()
                            else
                              let val ajb = Array.sub (aj, b)
                              in
                                if ajb <> i0 then Array.update (ai, b, IntInf.- (Array.sub (ai, b), IntInf.* (gij, ajb)))
                                else ();
                                subB (b + 1)
                              end
                        in
                          subB 0; sumJ (j + 1)
                        end
                    end
              in
                sumJ 0; fill (i + 1)
              end
          val () = fill 1
        in
          Vector.tabulate (mx + 1, fn r =>
            let val ar = Array.sub (arr, r)
            in RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => Rational.make (Array.sub (ar, b), numDen))) end)
        end
      fun mulByIntPS (aVec : RatPoly.t vector, gIntVec : IntInf.int vector, mx : int) : RatPoly.t vector =
        let
          val aDen =
            let
              fun fR (r, ac) =
                if r > mx then ac
                else
                  let
                    val rp = Vector.sub (aVec, r)
                    fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                  in fR (r + 1, fB (0, ac)) end
            in fR (0, i1) end
          val aZ = Vector.tabulate (mx + 1, fn r =>
            let val rp = Vector.sub (aVec, r)
            in
              Vector.tabulate (phiChi, fn b =>
                let val q = RatPoly.coeff (rp, b)
                in IntInf.* (Rational.num q, IntInf.quot (aDen, Rational.den q)) end)
            end)
        in
          Vector.tabulate (mx + 1, fn r =>
            let
              val acc = Array.array (phiChi, i0)
              fun loopJ j =
                if j > r then ()
                else
                  let val gj = Vector.sub (gIntVec, r - j)
                  in
                    if gj = i0 then loopJ (j + 1)
                    else
                      let
                        val aj = Vector.sub (aZ, j)
                        fun addB b =
                          if b >= phiChi then ()
                          else
                            let val v = Vector.sub (aj, b)
                            in
                              if v <> i0 then Array.update (acc, b, IntInf.+ (Array.sub (acc, b), IntInf.* (gj, v))) else ();
                              addB (b + 1)
                            end
                      in addB 0; loopJ (j + 1) end
                  end
              val () = loopJ 0
            in
              RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => Rational.make (Array.sub (acc, b), aDen)))
            end)
        end
      fun linCombDivByIntPS (alphas : RatPoly.t vector, uArr : RatPoly.t vector vector, denIntVec : IntInf.int vector, mx : int) : RatPoly.t vector =
        let
          val aLen = Vector.length alphas
          val active = List.mapPartial (fn i =>
            let val ai = Vector.sub (alphas, i)
            in if #isZero ring ai then NONE else SOME (i, ai) end) (List.tabulate (aLen, fn i => i))
        in
          if List.null active then Vector.tabulate (mx + 1, fn _ => RatPoly.zero)
          else
            let
              val alphaDen = List.foldl (fn ((_, ai), acc) =>
                let
                  fun fB (b, ac) = if b >= phiChi then ac else fB (b + 1, FactorInt.lcm (ac, Rational.den (RatPoly.coeff (ai, b))))
                in fB (0, acc) end) i1 active
              val uDen = List.foldl (fn ((i, _), acc) =>
                let
                  val uv = Vector.sub (uArr, i)
                  fun fR (r, ac) =
                    if r > mx then ac
                    else
                      let
                        val rp = Vector.sub (uv, r)
                        fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                      in fR (r + 1, fB (0, ac)) end
                in fR (0, acc) end) i1 active
              val denTot = IntInf.* (alphaDen, uDen)
              val activeZ = List.map (fn (i, ai) =>
                let
                  val aZ = Vector.tabulate (phiChi, fn b =>
                    let val q = RatPoly.coeff (ai, b)
                    in IntInf.* (Rational.num q, IntInf.quot (alphaDen, Rational.den q)) end)
                in (Vector.sub (uArr, i), aZ) end) active
              val buf = Array.array (2 * phiChi, i0)
              val arr = Array.tabulate (mx + 1, fn r =>
                let
                  fun zeroBuf k = if k >= 2 * phiChi then () else (Array.update (buf, k, i0); zeroBuf (k + 1))
                  val () = zeroBuf 0
                  val () = List.app (fn (uv, aZ) =>
                    let val rp = Vector.sub (uv, r)
                    in
                      if RatPoly.isZero rp then ()
                      else
                        let
                          fun loopB b =
                            if b >= phiChi then ()
                            else
                              let
                                val q = RatPoly.coeff (rp, b)
                                val ub = IntInf.* (Rational.num q, IntInf.quot (uDen, Rational.den q))
                              in
                                if ub <> i0 then
                                  let
                                    fun loopA aIdx =
                                      if aIdx >= phiChi then ()
                                      else
                                        let val aa = Vector.sub (aZ, aIdx)
                                        in
                                          if aa <> i0 then
                                            Array.update (buf, aIdx + b, IntInf.+ (Array.sub (buf, aIdx + b), IntInf.* (aa, ub)))
                                          else ();
                                          loopA (aIdx + 1)
                                        end
                                  in loopA 0 end
                                else ();
                                loopB (b + 1)
                              end
                        in loopB 0 end
                    end) activeZ
                  val redV = redPolyArr buf
                in
                  Array.tabulate (phiChi, fn b => Vector.sub (redV, b))
                end)
              fun fill i =
                if i > mx then ()
                else
                  let
                    val ai = Array.sub (arr, i)
                    fun sumJ j =
                      if j >= i then ()
                      else
                        let val gij = Vector.sub (denIntVec, i - j)
                        in
                          if gij = i0 then sumJ (j + 1)
                          else
                            let
                              val aj = Array.sub (arr, j)
                              fun subB b =
                                if b >= phiChi then ()
                                else
                                  let val ajb = Array.sub (aj, b)
                                  in
                                    if ajb <> i0 then Array.update (ai, b, IntInf.- (Array.sub (ai, b), IntInf.* (gij, ajb)))
                                    else ();
                                    subB (b + 1)
                                  end
                            in
                              subB 0; sumJ (j + 1)
                            end
                        end
                  in
                    sumJ 0; fill (i + 1)
                  end
              val () = fill 1
            in
              Vector.tabulate (mx + 1, fn r =>
                let val ar = Array.sub (arr, r)
                in RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => Rational.make (Array.sub (ar, b), denTot))) end)
            end
        end
      fun computeCuspidal () : form list =
        if n mod 4 = 0 then
          (* Use M_2(4,1) disjoint-divisor forms g1 = theta^4 (div [1/2]) and g2 = E_2^*(2) (div [H]) inside S_3 *)
          let
            val Space s3 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 3, nebentypus = (g, chi)}, 3, Cuspidal)
            val uList = #basisForms s3
            val a = List.length uList
          in
            if a = 0 then []
            else
              let
                val g1 = pow (theta NONE, 4)
                val g2 = List.hd (eisensteinBasisForms {level = 2, weight = Rational.fromInt 2, nebentypus = trivialChar 2})
                val b5 = sturmBoundRaw (n, Rational.fromInt 5) + 2
                val g1Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (g1, b5))
                val g2Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (g2, b5))
                val uCoefsB5 = List.map (fn u => ensureCoefs (u, b5)) uList
                val colsU = List.map (fn uv => convRatPos (uv, g2Rat, b5)) uCoefsB5
                val colsV = List.map (fn uv => convRatNeg (uv, g1Rat, b5)) uCoefsB5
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
                        val g1Int = Vector.map (fn rp => Rational.num (RatPoly.coeff (rp, 0))) (ensureCoefs (g1, maxN))
                        val uCoefsList = Vector.tabulate (a, fn i =>
                          if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (uVec, i), maxN))
                      in
                        linCombDivByIntPS (alphas, uCoefsList, g1Int, maxN)
                      end
                  in
                    makeForm (p, #poly cf, "CuspidalW1(" ^ Int.toString n ^ ")#" ^ Int.toString (col + 1), NONE, gen)
                  end)
              end
          end
        else if n mod 3 = 0 then
          (* Schaeffer's exact Hecke stability in S_2(N, chi * (-3/.)) / E_{1, (-3/.)} *)
          let
            val pCand = List.find (fn q => n mod q <> 0) [2, 5, 11, 17, 23, 29, 41, 47, 53, 59, 71, 83, 89, 101]
            val chi3 = mulChars (n, (g, chi), kroneckerChar (IntInf.~ i3, n))
            val cf3 = charFieldOf chi3
            val emb3Opt : (RatPoly.t -> RatPoly.t) option = embedCycloOpt (cf3, cf)
          in
            case (pCand, emb3Opt) of
              (SOME pHecke, SOME emb3) =>
                let
                  val Space s2 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 2, nebentypus = chi3}, 2, Cuspidal)
                  val uList = #basisForms s2
                  val a = List.length uList
                in
                  if a = 0 then []
                  else
                    let
                      fun g1IntVec (mx : int) : IntInf.int vector =
                        Vector.tabulate (mx + 1, fn m =>
                          if m = 0 then i1
                          else
                            let
                              val ds = FactorInt.divisors (IntInf.fromInt m)
                              val s = Vector.foldl (fn (d, acc) => acc + ArithFn.kronecker (IntInf.~ i3, d)) 0 ds
                            in
                              IntInf.fromInt (6 * s)
                            end)
                      val chiPPoly = evalChiField (cf, g, chi, IntInf.fromInt pHecke)
                      val chiPDen =
                        let fun fB (b, ac) = if b >= phiChi then ac else fB (b + 1, FactorInt.lcm (ac, Rational.den (RatPoly.coeff (chiPPoly, b))))
                        in fB (0, i1) end
                      val chiPZ = Vector.tabulate (phiChi, fn b =>
                        let val q = RatPoly.coeff (chiPPoly, b)
                        in IntInf.* (Rational.num q, IntInf.quot (chiPDen, Rational.den q)) end)
                      val onePlusChiPZ = Vector.tabulate (phiChi, fn b =>
                        if b = 0 then IntInf.+ (chiPDen, Vector.sub (chiPZ, 0)) else Vector.sub (chiPZ, b))
                      fun divMulHeckePS (uv : RatPoly.t vector, g1Int : IntInf.int vector, bOut : int, needIn : int) : RatPoly.t vector =
                        let
                          val uDen =
                            let
                              fun fR (r, ac) =
                                if r > needIn then ac
                                else
                                  let
                                    val rp = Vector.sub (uv, r)
                                    fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                                  in fR (r + 1, fB (0, ac)) end
                            in fR (0, i1) end
                          val denTot = IntInf.* (uDen, chiPDen)
                          val arr = Array.tabulate (needIn + 1, fn r =>
                            let val rp = Vector.sub (uv, r)
                            in
                              Array.tabulate (phiChi, fn b =>
                                let val q = RatPoly.coeff (rp, b)
                                in IntInf.* (Rational.num q, IntInf.quot (uDen, Rational.den q)) end)
                            end)
                          fun fill i =
                            if i > needIn then ()
                            else
                              let
                                val ai = Array.sub (arr, i)
                                fun sumJ j =
                                  if j >= i then ()
                                  else
                                    let val gij = Vector.sub (g1Int, i - j)
                                    in
                                      if gij = i0 then sumJ (j + 1)
                                      else
                                        let
                                          val aj = Array.sub (arr, j)
                                          fun subB b =
                                            if b >= phiChi then ()
                                            else
                                              let val ajb = Array.sub (aj, b)
                                              in
                                                if ajb <> i0 then Array.update (ai, b, IntInf.- (Array.sub (ai, b), IntInf.* (gij, ajb))) else ();
                                                subB (b + 1)
                                              end
                                        in subB 0; sumJ (j + 1) end
                                    end
                              in sumJ 0; fill (i + 1) end
                          val () = fill 1
                          val buf = Array.array (2 * phiChi, i0)
                          fun mulMod (cV : IntInf.int vector, hV : IntInf.int array) : IntInf.int vector =
                            let
                              fun zB k = if k >= 2 * phiChi then () else (Array.update (buf, k, i0); zB (k + 1))
                              val () = zB 0
                              fun lA aIdx =
                                if aIdx >= phiChi then ()
                                else
                                  let val ca = Vector.sub (cV, aIdx)
                                  in
                                    if ca <> i0 then
                                      let
                                        fun lB bIdx =
                                          if bIdx >= phiChi then ()
                                          else
                                            let val hb = Array.sub (hV, bIdx)
                                            in
                                              if hb <> i0 then
                                                Array.update (buf, aIdx + bIdx, IntInf.+ (Array.sub (buf, aIdx + bIdx), IntInf.* (ca, hb)))
                                              else ();
                                              lB (bIdx + 1)
                                            end
                                      in lB 0 end
                                    else ();
                                    lA (aIdx + 1)
                                  end
                            in lA 0; redPolyArr buf end
                          val wArr = Array.tabulate (bOut + 1, fn r =>
                            if r = 0 then
                              let val p0 = mulMod (onePlusChiPZ, Array.sub (arr, 0))
                              in Array.tabulate (phiChi, fn b => Vector.sub (p0, b)) end
                            else
                              let val hMain = Array.sub (arr, pHecke * r)
                              in
                                if r mod pHecke = 0 then
                                  let val pSub = mulMod (chiPZ, Array.sub (arr, r div pHecke))
                                  in
                                    Array.tabulate (phiChi, fn b =>
                                      IntInf.+ (IntInf.* (chiPDen, Array.sub (hMain, b)), Vector.sub (pSub, b)))
                                  end
                                else
                                  Array.tabulate (phiChi, fn b => IntInf.* (chiPDen, Array.sub (hMain, b)))
                              end)
                        in
                          Vector.tabulate (bOut + 1, fn r =>
                            let
                              val acc = Array.array (phiChi, i0)
                              fun lJ j =
                                if j > r then ()
                                else
                                  let val gj = Vector.sub (g1Int, r - j)
                                  in
                                    if gj = i0 then lJ (j + 1)
                                    else
                                      let val wj = Array.sub (wArr, j)
                                      in
                                        let
                                          fun addB b =
                                            if b >= phiChi then ()
                                            else
                                              let val v = Array.sub (wj, b)
                                              in
                                                if v <> i0 then Array.update (acc, b, IntInf.+ (Array.sub (acc, b), IntInf.* (gj, v))) else ();
                                                addB (b + 1)
                                              end
                                        in addB 0; lJ (j + 1) end
                                      end
                                  end
                              val () = lJ 0
                            in
                              RatPoly.fromCoeffs (Vector.tabulate (phiChi, fn b => Rational.make (Array.sub (acc, b), denTot)))
                            end)
                        end
                      val b1 = sturmBoundRaw (n, Rational.fromInt 2) + 8
                      val need1 = pHecke * b1
                      val b2 = Int.max (b1, sturmBoundRaw (n, Rational.fromInt (pHecke + 3)) + 2)
                      val need2 = pHecke * b2
                      val g1Int1 = g1IntVec need1
                      val uVec1 = List.map (fn u => Vector.map emb3 (ensureCoefs (u, need1))) uList
                      fun fastSchaefferBasis () :
                            (RatPoly.t vector list * RatPoly.t vector vector) =
                        let
                          val ordChi = #order cf
                          val ordInf = IntInf.fromInt ordChi
                          val g1NzRaw = List.mapPartial (fn d =>
                            let val gv = Vector.sub (g1Int1, d)
                            in if gv = i0 then NONE else SOME (d, gv) end) (List.tabulate (need1, fn idx => idx + 1))
                          fun modPos (x : IntInf.int, pMod : IntInf.int) : IntInf.int =
                            let val r = IntInf.rem (x, pMod)
                            in if IntInf.< (r, i0) then IntInf.+ (r, pMod) else r end
                          fun powMod (x : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
                            let
                              fun go (b, ex, acc) =
                                if ex <= i0 then acc
                                else
                                  let val nxt = if IntInf.rem (ex, i2) = i1 then IntInf.rem (IntInf.* (acc, b), m) else acc
                                  in go (IntInf.rem (IntInf.* (b, b), m), IntInf.quot (ex, i2), nxt) end
                            in go (modPos (x, m), e, i1) end
                          fun invModP (x : IntInf.int, m : IntInf.int) : IntInf.int =
                            let val {u, ...} = FactorInt.gcdExt (modPos (x, m), m)
                            in modPos (u, m) end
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
                            in if IntInf.<= (x, i0) then i0 else search (i1, x) end
                          fun isPrimeSmall (x : IntInf.int) : bool =
                            if IntInf.< (x, i2) then false
                            else if x = i2 orelse x = i3 orelse x = IntInf.fromInt 5 then true
                            else if IntInf.rem (x, i2) = i0 orelse IntInf.rem (x, i3) = i0 then false
                            else
                              let
                                fun decomp (d, s) = if IntInf.rem (d, i2) = i0 then decomp (IntInf.quot (d, i2), s + 1) else (d, s)
                                val (d, s) = decomp (IntInf.- (x, i1), 0)
                                val xm1 = IntInf.- (x, i1)
                                fun passBase b0 =
                                  let val v = powMod (IntInf.fromInt b0, d, x)
                                  in
                                    if v = i1 orelse v = xm1 then true
                                    else
                                      let
                                        fun step (r, cur) =
                                          if r >= s then false
                                          else
                                            let val nxt = IntInf.rem (IntInf.* (cur, cur), x)
                                            in if nxt = xm1 then true else step (r + 1, nxt) end
                                      in step (1, v) end
                                  end
                              in passBase 2 andalso passBase 3 andalso passBase 5 andalso passBase 7 andalso passBase 11 end
                          fun splitRootsModP (pMod : IntInf.int) : IntInf.int vector =
                            if #isRat cf then Vector.fromList [i0]
                            else
                              let
                                val pm1 = IntInf.- (pMod, i1)
                                val qFacs = List.map #1 (#factors (FactorInt.factorInt pm1))
                                fun findGen a0 =
                                  let
                                    val aInf = IntInf.fromInt a0
                                    val ok = List.all (fn q => powMod (aInf, IntInf.quot (pm1, q), pMod) <> i1) qFacs
                                  in if ok then aInf else findGen (a0 + 1) end
                                val gP = findGen 2
                                val zeta = powMod (gP, IntInf.quot (pm1, ordInf), pMod)
                                fun collect (e, acc) =
                                  if e >= ordChi then Vector.fromList (List.rev acc)
                                  else if FactorInt.gcd (IntInf.fromInt e, ordInf) = i1 then
                                    collect (e + 1, powMod (zeta, IntInf.fromInt e, pMod) :: acc)
                                  else collect (e + 1, acc)
                              in collect (1, []) end
                          fun vandermondeInv (pMod : IntInf.int, roots : IntInf.int vector) : IntInf.int array array =
                            if #isRat cf then Array.tabulate (1, fn _ => Array.fromList [i1])
                            else
                              let
                                val m = Array.tabulate (phiChi, fn r =>
                                  let
                                    val rk = Vector.sub (roots, r)
                                    val row = Array.array (2 * phiChi, i0)
                                    fun fillPows (b, cur) =
                                      if b >= phiChi then ()
                                      else (Array.update (row, b, cur); fillPows (b + 1, IntInf.rem (IntInf.* (cur, rk), pMod)))
                                  in fillPows (0, i1); Array.update (row, phiChi + r, i1); row end)
                                fun gj c =
                                  if c >= phiChi then ()
                                  else
                                    let
                                      fun findPiv i =
                                        if i >= phiChi then i
                                        else if Array.sub (Array.sub (m, i), c) <> i0 then i
                                        else findPiv (i + 1)
                                      val piv = findPiv c
                                      val tmp = Array.sub (m, c)
                                      val () = Array.update (m, c, Array.sub (m, piv))
                                      val () = Array.update (m, piv, tmp)
                                      val rowC = Array.sub (m, c)
                                      val invP = invModP (Array.sub (rowC, c), pMod)
                                      fun scaleJ j =
                                        if j >= 2 * phiChi then ()
                                        else (Array.update (rowC, j, IntInf.rem (IntInf.* (Array.sub (rowC, j), invP), pMod)); scaleJ (j + 1))
                                      val () = scaleJ c
                                      fun elimOther i =
                                        if i >= phiChi then ()
                                        else if i = c then elimOther (i + 1)
                                        else
                                          let
                                            val rowI = Array.sub (m, i)
                                            val fac = Array.sub (rowI, c)
                                          in
                                            if fac = i0 then elimOther (i + 1)
                                            else
                                              let
                                                fun subJ j =
                                                  if j >= 2 * phiChi then ()
                                                  else
                                                    let val nv = IntInf.- (Array.sub (rowI, j), IntInf.rem (IntInf.* (fac, Array.sub (rowC, j)), pMod))
                                                    in Array.update (rowI, j, if IntInf.< (nv, i0) then IntInf.+ (nv, pMod) else nv); subJ (j + 1) end
                                              in subJ c; elimOther (i + 1) end
                                          end
                                    in elimOther 0; gj (c + 1) end
                                val () = gj 0
                              in
                                Array.tabulate (phiChi, fn r =>
                                  Array.tabulate (phiChi, fn c => Array.sub (Array.sub (m, r), phiChi + c)))
                              end
                          fun ratRecon (u : IntInf.int, m : IntInf.int) : Rational.t option =
                            let val u0 = modPos (u, m)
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
                                      let val (q, r2) = IntInf.quotRem (r0, r1)
                                      in euclid (r1, r2, t1, IntInf.- (t0, IntInf.* (q, t1))) end
                                in euclid (m, u0, i0, i1) end
                            end
                          fun makeUData (mx : int, uSrc : RatPoly.t vector list) =
                            let
                              val uArr = Vector.fromList uSrc
                              val uDenVec = Vector.tabulate (a, fn j =>
                                let
                                  val uv = Vector.sub (uArr, j)
                                  fun fR (r, ac) =
                                    if r > mx then ac
                                    else
                                      let
                                        val rp = Vector.sub (uv, r)
                                        fun fB (b, a2) = if b >= phiChi then a2 else fB (b + 1, FactorInt.lcm (a2, Rational.den (RatPoly.coeff (rp, b))))
                                      in fR (r + 1, fB (0, ac)) end
                                in fR (0, i1) end)
                              val uZVec = Vector.tabulate (a, fn j =>
                                let
                                  val uv = Vector.sub (uArr, j)
                                  val denJ = Vector.sub (uDenVec, j)
                                in
                                  Vector.tabulate (mx + 1, fn r =>
                                    let val rp = Vector.sub (uv, r)
                                    in
                                      Vector.tabulate (phiChi, fn b =>
                                        let val q = RatPoly.coeff (rp, b)
                                        in IntInf.* (Rational.num q, IntInf.quot (denJ, Rational.den q)) end)
                                    end)
                                end)
                            in (uArr, uDenVec, uZVec) end
                          val (uArr1, uDen1, uZ1) = makeUData (need1, uVec1)
                          fun colRrefModP (pI : int, invModPI : int -> int, nR : int, nC : int, fIn : int array array)
                                : int list * int array array =
                            let
                              val f = Array.tabulate (nR, fn r => Array.tabulate (nC, fn c => Array.sub (Array.sub (fIn, r), c)))
                              fun go (r, c, pivRows) =
                                if c >= nC orelse r >= nR then (List.rev pivRows, f)
                                else
                                  let
                                    fun findC j =
                                      if j >= nC then NONE
                                      else if Array.sub (Array.sub (f, r), j) <> 0 then SOME j
                                      else findC (j + 1)
                                  in
                                    case findC c of
                                      NONE => go (r + 1, c, pivRows)
                                    | SOME pivC =>
                                        let
                                          val () =
                                            if pivC = c then ()
                                            else
                                              let
                                                fun sw i =
                                                  if i >= nR then ()
                                                  else
                                                    let
                                                      val rowI = Array.sub (f, i)
                                                      val tmp = Array.sub (rowI, c)
                                                    in
                                                      Array.update (rowI, c, Array.sub (rowI, pivC));
                                                      Array.update (rowI, pivC, tmp);
                                                      sw (i + 1)
                                                    end
                                              in sw 0 end
                                          val invP = invModPI (Array.sub (Array.sub (f, r), c))
                                          val () =
                                            let
                                              fun sc i =
                                                if i >= nR then ()
                                                else
                                                  let val rowI = Array.sub (f, i)
                                                  in Array.update (rowI, c, (Array.sub (rowI, c) * invP) mod pI); sc (i + 1) end
                                            in sc 0 end
                                          val rowR = Array.sub (f, r)
                                          fun elimCol j =
                                            if j >= nC then ()
                                            else if j = c then elimCol (j + 1)
                                            else
                                              let val fac = Array.sub (rowR, j)
                                              in
                                                if fac = 0 then elimCol (j + 1)
                                                else
                                                  let
                                                    fun subI i =
                                                      if i >= nR then ()
                                                      else
                                                        let
                                                          val rowI = Array.sub (f, i)
                                                          val rc = Array.sub (rowI, c)
                                                        in
                                                          if rc <> 0 then
                                                            let val nv = Array.sub (rowI, j) - ((fac * rc) mod pI)
                                                            in Array.update (rowI, j, if nv < 0 then nv + pI else nv) end
                                                          else ();
                                                          subI (i + 1)
                                                        end
                                                  in subI 0; elimCol (j + 1) end
                                              end
                                        in
                                          elimCol 0;
                                          go (r + 1, c + 1, r :: pivRows)
                                        end
                                  end
                            in go (0, 0, []) end
                          fun evalFRrefModP (mxOut : int, uDenOut : IntInf.int vector, uZOut : IntInf.int vector vector vector,
                                             pMod : IntInf.int)
                                : (int list * int * IntInf.int array array array) option =
                            let
                              val pI = IntInf.toInt pMod
                              fun invModPI x = IntInf.toInt (invModP (IntInf.fromInt x, pMod))
                              val g1NzD = Vector.fromList (List.map #1 g1NzRaw)
                              val g1NzV = Vector.fromList (List.map (fn (_, gv) => IntInf.toInt (modPos (gv, pMod))) g1NzRaw)
                              val nzLen = Vector.length g1NzD
                              val rootsI = Vector.map IntInf.toInt (splitRootsModP pMod)
                              fun evalPolyZI (coeffs : IntInf.int vector, rootI : int) : int =
                                if #isRat cf then IntInf.toInt (modPos (Vector.sub (coeffs, 0), pMod))
                                else
                                  let
                                    fun go (b, acc) =
                                      if b < 0 then acc
                                      else
                                        let val cb = IntInf.toInt (modPos (Vector.sub (coeffs, b), pMod))
                                        in go (b - 1, (acc * rootI + cb) mod pI) end
                                  in go (phiChi - 1, 0) end
                              val invChiDenI = invModPI (IntInf.toInt (modPos (chiPDen, pMod)))
                              val invUDenI = Vector.map (fn d => invModPI (IntInf.toInt (modPos (d, pMod)))) uDenOut
                              val uZMod = Vector.map (Vector.map (Vector.map (fn x => IntInf.toInt (modPos (x, pMod))))) uZOut
                              fun evalPolyZModI (coeffs : int vector, rootI : int) : int =
                                if #isRat cf then Vector.sub (coeffs, 0)
                                else
                                  let
                                    fun go (b, acc) =
                                      if b < 0 then acc
                                      else go (b - 1, (acc * rootI + Vector.sub (coeffs, b)) mod pI)
                                  in go (phiChi - 1, 0) end
                              fun scalarRref (rootI : int) : (int list * int * int array array) option =
                                let
                                  val chiP = (evalPolyZI (chiPZ, rootI) * invChiDenI) mod pI
                                  val onePlusChiP = (1 + chiP) mod pI
                                  val uModOut = Array.tabulate (a, fn j =>
                                    let
                                      val invDenJ = Vector.sub (invUDenI, j)
                                      val uZj = Vector.sub (uZMod, j)
                                    in
                                      Array.tabulate (mxOut + 1, fn r =>
                                        (evalPolyZModI (Vector.sub (uZj, r), rootI) * invDenJ) mod pI)
                                    end)
                                  val vMod = Array.tabulate (a, fn j =>
                                    let
                                      val uJ = Array.sub (uModOut, j)
                                      val hJ = Array.array (need1 + 1, 0)
                                      val () = Array.update (hJ, 0, Array.sub (uJ, 0))
                                      fun fillH i =
                                        if i > need1 then ()
                                        else
                                          let
                                            fun sumNz (idx, cnt, acc) =
                                              if idx >= nzLen then acc mod pI
                                              else
                                                let val d = Vector.sub (g1NzD, idx)
                                                in
                                                  if d > i then acc mod pI
                                                  else
                                                    let val hv = Array.sub (hJ, i - d)
                                                    in
                                                      if hv = 0 then sumNz (idx + 1, cnt, acc)
                                                      else
                                                        let val gv = Vector.sub (g1NzV, idx)
                                                        in
                                                          if cnt >= 30 then sumNz (idx + 1, 0, (acc + gv * hv) mod pI)
                                                          else sumNz (idx + 1, cnt + 1, acc + gv * hv)
                                                        end
                                                    end
                                                end
                                            val diff = (Array.sub (uJ, i) - sumNz (0, 0, 0)) mod pI
                                          in
                                            Array.update (hJ, i, if diff < 0 then diff + pI else diff);
                                            fillH (i + 1)
                                          end
                                      val () = fillH 1
                                      val wJ = Array.tabulate (b1 + 1, fn r =>
                                        if r = 0 then (onePlusChiP * Array.sub (hJ, 0)) mod pI
                                        else
                                          let val t1 = Array.sub (hJ, pHecke * r)
                                          in
                                            if r mod pHecke = 0 then (t1 + chiP * Array.sub (hJ, r div pHecke)) mod pI
                                            else t1
                                          end)
                                    in
                                      Array.tabulate (b1 + 1, fn r =>
                                        let
                                          fun sumNz (idx, cnt, acc) =
                                            if idx >= nzLen then acc mod pI
                                            else
                                              let val d = Vector.sub (g1NzD, idx)
                                              in
                                                if d > r then acc mod pI
                                                else
                                                  let val wv = Array.sub (wJ, r - d)
                                                  in
                                                    if wv = 0 then sumNz (idx + 1, cnt, acc)
                                                    else
                                                      let val gv = Vector.sub (g1NzV, idx)
                                                      in
                                                        if cnt >= 30 then sumNz (idx + 1, 0, (acc + gv * wv) mod pI)
                                                        else sumNz (idx + 1, cnt + 1, acc + gv * wv)
                                                      end
                                                  end
                                              end
                                        in sumNz (0, 0, Array.sub (wJ, r)) end)
                                    end)
                                  val m = Array.tabulate (b1 + 1, fn r =>
                                    Array.tabulate (2 * a, fn c =>
                                      if c < a then
                                        let val u = Array.sub (Array.sub (uModOut, c), r)
                                        in if u = 0 then 0 else pI - u end
                                      else Array.sub (Array.sub (vMod, c - a), r)))
                                  fun elimU c =
                                    if c >= a then true
                                    else
                                      let
                                        fun findPiv i =
                                          if i > b1 then NONE
                                          else if Array.sub (Array.sub (m, i), c) <> 0 then SOME i
                                          else findPiv (i + 1)
                                      in
                                        case findPiv c of
                                          NONE => false
                                        | SOME piv =>
                                            let
                                              val tmp = Array.sub (m, c)
                                              val () = Array.update (m, c, Array.sub (m, piv))
                                              val () = Array.update (m, piv, tmp)
                                              val rowC = Array.sub (m, c)
                                              val invP = invModPI (Array.sub (rowC, c))
                                              fun normJ j =
                                                if j >= 2 * a then ()
                                                else (Array.update (rowC, j, (Array.sub (rowC, j) * invP) mod pI); normJ (j + 1))
                                              val () = normJ c
                                              fun subOther i =
                                                if i > b1 then ()
                                                else
                                                  let
                                                    val rowI = Array.sub (m, i)
                                                    val fac = Array.sub (rowI, c)
                                                  in
                                                    if fac = 0 then subOther (i + 1)
                                                    else
                                                      let
                                                        fun subJ j =
                                                          if j >= 2 * a then ()
                                                          else
                                                            let val rj = Array.sub (rowC, j)
                                                            in
                                                              if rj = 0 then subJ (j + 1)
                                                              else
                                                                let val nv = Array.sub (rowI, j) - ((fac * rj) mod pI)
                                                                in
                                                                  Array.update (rowI, j, if nv < 0 then nv + pI else nv);
                                                                  subJ (j + 1)
                                                                end
                                                            end
                                                      in subJ c; subOther (i + 1) end
                                                  end
                                            in subOther (c + 1); elimU (c + 1) end
                                      end
                                in
                                  if not (elimU 0) then NONE
                                  else
                                    let
                                      val mSubRows = b1 + 1 - a
                                      val subM = Array.tabulate (mSubRows, fn r =>
                                        Array.tabulate (a, fn c => Array.sub (Array.sub (m, a + r), a + c)))
                                      fun elimSub (r, c, pivs) =
                                        if r >= mSubRows orelse c >= a then List.rev pivs
                                        else
                                          let
                                            fun findPiv i =
                                              if i >= mSubRows then NONE
                                              else if Array.sub (Array.sub (subM, i), c) <> 0 then SOME i
                                              else findPiv (i + 1)
                                          in
                                            case findPiv r of
                                              NONE => elimSub (r, c + 1, pivs)
                                            | SOME piv =>
                                                let
                                                  val tmp = Array.sub (subM, r)
                                                  val () = Array.update (subM, r, Array.sub (subM, piv))
                                                  val () = Array.update (subM, piv, tmp)
                                                  val rowR = Array.sub (subM, r)
                                                  val invP = invModPI (Array.sub (rowR, c))
                                                  fun normJ j =
                                                    if j >= a then ()
                                                    else (Array.update (rowR, j, (Array.sub (rowR, j) * invP) mod pI); normJ (j + 1))
                                                  val () = normJ c
                                                  fun subOther i =
                                                    if i >= mSubRows then ()
                                                    else if i = r then subOther (i + 1)
                                                    else
                                                      let
                                                        val rowI = Array.sub (subM, i)
                                                        val fac = Array.sub (rowI, c)
                                                      in
                                                        if fac = 0 then subOther (i + 1)
                                                        else
                                                          let
                                                            fun subJ j =
                                                              if j >= a then ()
                                                              else
                                                                let val rj = Array.sub (rowR, j)
                                                                in
                                                                  if rj = 0 then subJ (j + 1)
                                                                  else
                                                                    let val nv = Array.sub (rowI, j) - ((fac * rj) mod pI)
                                                                    in
                                                                      Array.update (rowI, j, if nv < 0 then nv + pI else nv);
                                                                      subJ (j + 1)
                                                                    end
                                                                end
                                                          in subJ c; subOther (i + 1) end
                                                      end
                                                in subOther 0; elimSub (r + 1, c + 1, (r, c) :: pivs) end
                                          end
                                      val pivPairs = elimSub (0, 0, [])
                                      val pivCols = List.map #2 pivPairs
                                      val freeCols = List.filter (fn c => not (List.exists (fn pc => pc = c) pivCols)) (List.tabulate (a, fn c => c))
                                      val dK = List.length freeCols
                                    in
                                      if dK = 0 then SOME (pivCols, 0, Array.tabulate (0, fn _ => Array.array (0, 0)))
                                      else
                                        let
                                          val kerArr = Array.tabulate (a, fn _ => Array.array (dK, 0))
                                          val () = ignore (ListPair.map (fn (fc, kIdx) =>
                                            Array.update (Array.sub (kerArr, fc), kIdx, 1)) (freeCols, List.tabulate (dK, fn i => i)))
                                          val () = List.app (fn (pr, pc) =>
                                            let val rowR = Array.sub (subM, pr)
                                            in
                                              ListPair.app (fn (fc, kIdx) =>
                                                let val v = Array.sub (rowR, fc)
                                                in Array.update (Array.sub (kerArr, pc), kIdx, if v = 0 then 0 else pI - v) end)
                                                (freeCols, List.tabulate (dK, fn i => i))
                                            end) pivPairs
                                          val fIn = Array.tabulate (mxOut + 1, fn r =>
                                            Array.tabulate (dK, fn kIdx =>
                                              let
                                                fun sumJ (j, cnt, acc) =
                                                  if j >= a then acc mod pI
                                                  else
                                                    let
                                                      val uj = Array.sub (Array.sub (uModOut, j), r)
                                                      val ajk = Array.sub (Array.sub (kerArr, j), kIdx)
                                                    in
                                                      if uj <> 0 andalso ajk <> 0 then
                                                        if cnt >= 30 then sumJ (j + 1, 0, (acc + uj * ajk) mod pI)
                                                        else sumJ (j + 1, cnt + 1, acc + uj * ajk)
                                                      else sumJ (j + 1, cnt, acc)
                                                    end
                                              in sumJ (0, 0, 0) end))
                                          val (fPivRows, fRref) = colRrefModP (pI, invModPI, mxOut + 1, dK, fIn)
                                        in
                                          if List.length fPivRows <> dK then NONE
                                          else SOME (pivCols @ fPivRows, dK, fRref)
                                        end
                                    end
                                end
                            in
                              case scalarRref (Vector.sub (rootsI, 0)) of
                                NONE => NONE
                              | SOME (piv0, dK, f0) =>
                                  let
                                    fun runRest (k, acc) =
                                      if k >= phiChi then SOME (List.rev acc)
                                      else
                                        case scalarRref (Vector.sub (rootsI, k)) of
                                          NONE => NONE
                                        | SOME (pivK, _, fK) =>
                                            if pivK = piv0 then runRest (k + 1, fK :: acc)
                                            else NONE
                                  in
                                    case runRest (1, [f0]) of
                                      NONE => NONE
                                    | SOME fList =>
                                        if dK = 0 then SOME (piv0, 0, Array.tabulate (0, fn _ => Array.tabulate (0, fn _ => Array.array (phiChi, i0))))
                                        else if #isRat cf then
                                          let
                                            val fScalar = List.hd fList
                                            val polyF = Array.tabulate (mxOut + 1, fn r =>
                                              Array.tabulate (dK, fn kIdx => Array.fromList [IntInf.fromInt (Array.sub (Array.sub (fScalar, r), kIdx))]))
                                          in SOME (piv0, dK, polyF) end
                                        else
                                          let
                                            val fVec = Vector.fromList fList
                                            val rootsInf = Vector.map IntInf.fromInt rootsI
                                            val vInvInf = vandermondeInv (pMod, rootsInf)
                                            val vInv = Array.tabulate (phiChi, fn r =>
                                              Array.tabulate (phiChi, fn c => IntInf.toInt (Array.sub (Array.sub (vInvInf, r), c))))
                                            val polyF = Array.tabulate (mxOut + 1, fn r =>
                                              Array.tabulate (dK, fn kIdx =>
                                                Array.tabulate (phiChi, fn b =>
                                                  let
                                                    val invRow = Array.sub (vInv, b)
                                                    fun sumK (k, acc) =
                                                      if k >= phiChi then IntInf.fromInt (acc mod pI)
                                                      else
                                                        let
                                                          val valK = Array.sub (Array.sub (Vector.sub (fVec, k), r), kIdx)
                                                          val wK = Array.sub (invRow, k)
                                                        in sumK (k + 1, (acc + wK * valK) mod pI) end
                                                  in sumK (0, 0) end)))
                                          in SOME (piv0, dK, polyF) end
                                  end
                            end
                          val kStart =
                            if #isRat cf then IntInf.fromInt 134217757
                            else IntInf.+ (IntInf.quot (powInf (i2, 27), ordInf), i1)
                          fun makeNextPrime uDenOut =
                            let
                              fun badDen pMod =
                                IntInf.rem (chiPDen, pMod) = i0 orelse
                                Vector.exists (fn d => IntInf.rem (d, pMod) = i0) uDenOut
                              fun np kStep =
                                let
                                  val cand =
                                    if #isRat cf then kStep
                                    else IntInf.+ (IntInf.* (kStep, ordInf), i1)
                                  val stepNext = if #isRat cf then IntInf.+ (kStep, i2) else IntInf.+ (kStep, i1)
                                in
                                  if not (badDen cand) andalso isPrimeSmall cand then (cand, stepNext)
                                  else np stepNext
                                end
                            in np end
                          fun checkCandModP (mxOut : int, dK : int, candCols : RatPoly.t vector list,
                                             uDenOut : IntInf.int vector, uZOut : IntInf.int vector vector vector,
                                             basePivs : int list, kStep : IntInf.int) : bool =
                            let
                              val np = makeNextPrime uDenOut
                              fun findGood kS =
                                let val (pChk, kN) = np kS
                                in
                                  if IntInf.>= (pChk, IntInf.fromInt 268435456) then false
                                  else
                                    case evalFRrefModP (mxOut, uDenOut, uZOut, pChk) of
                                      NONE => findGood kN
                                    | SOME (pivC, _, fChk) =>
                                        if pivC <> basePivs then false
                                        else
                                          let
                                            val candVec = Vector.fromList candCols
                                            fun eqK kIdx =
                                              if kIdx >= dK then true
                                              else
                                                let
                                                  val col = Vector.sub (candVec, kIdx)
                                                  fun eqR r =
                                                    if r > mxOut then true
                                                    else
                                                      let
                                                        val rp = Vector.sub (col, r)
                                                        val fRow = Array.sub (Array.sub (fChk, r), kIdx)
                                                        fun eqB b =
                                                          if b >= phiChi then true
                                                          else
                                                            let
                                                              val q = RatPoly.coeff (rp, b)
                                                              val denQ = Rational.den q
                                                            in
                                                              if IntInf.rem (denQ, pChk) = i0 then false
                                                              else
                                                                let val qMod = modPos (IntInf.* (Rational.num q, invModP (denQ, pChk)), pChk)
                                                                in qMod = Array.sub (fRow, b) andalso eqB (b + 1) end
                                                            end
                                                      in eqB 0 andalso eqR (r + 1) end
                                                in eqR 0 andalso eqK (kIdx + 1) end
                                          in eqK 0 end
                                end
                            in findGood kStep end
                          fun reconFPrimes (mxOut : int, uDenOut : IntInf.int vector, uZOut : IntInf.int vector vector vector,
                                            primesIn : IntInf.int list, kAfter : IntInf.int)
                                : (int list * int * RatPoly.t vector list * IntInf.int list * IntInf.int) option =
                            let
                              val np = makeNextPrime uDenOut
                              fun tryFirst kS =
                                let val (p0, kN) = np kS
                                in
                                  if IntInf.>= (p0, IntInf.fromInt 268435456) then NONE
                                  else
                                    case evalFRrefModP (mxOut, uDenOut, uZOut, p0) of
                                      NONE => tryFirst kN
                                    | SOME (piv0, dK0, f0) => SOME (p0, kN, piv0, dK0, f0)
                                end
                              fun runCRT (kStep, nPrimes, accMod, accArr, basePivs, dK, pList, remPrimes) =
                                  if nPrimes > 48 then NONE
                                else
                                  let
                                    val checkNow =
                                      List.null remPrimes andalso
                                      (nPrimes >= 2 andalso (nPrimes <= 6 orelse nPrimes mod 4 = 0))
                                    val hitOpt =
                                      if checkNow then
                                        let
                                          val outArr = Array.tabulate (mxOut + 1, fn _ => Array.array (dK, RatPoly.zero))
                                          fun reconR r =
                                            if r > mxOut then true
                                            else
                                              let
                                                val aRow = Array.sub (accArr, r)
                                                val oRow = Array.sub (outArr, r)
                                                fun reconK kIdx =
                                                  if kIdx >= dK then true
                                                  else
                                                    let
                                                      val coeffsArr = Array.sub (aRow, kIdx)
                                                      val rArr = Array.array (phiChi, Rational.zero)
                                                      fun reconB b =
                                                        if b >= phiChi then true
                                                        else
                                                          case ratRecon (Array.sub (coeffsArr, b), accMod) of
                                                            NONE => false
                                                          | SOME q => (Array.update (rArr, b, q); reconB (b + 1))
                                                    in
                                                      if reconB 0 then
                                                        (Array.update (oRow, kIdx, RatPoly.fromCoeffs (Array.vector rArr));
                                                         reconK (kIdx + 1))
                                                      else false
                                                    end
                                              in reconK 0 andalso reconR (r + 1) end
                                        in
                                          if reconR 0 then
                                            let
                                              val candCols = List.tabulate (dK, fn kIdx =>
                                                Vector.tabulate (mxOut + 1, fn r => Array.sub (Array.sub (outArr, r), kIdx)))
                                            in
                                              if checkCandModP (mxOut, dK, candCols, uDenOut, uZOut, basePivs, kStep) then
                                                SOME (basePivs, dK, candCols, List.rev pList, kStep)
                                              else NONE
                                            end
                                          else NONE
                                        end
                                      else NONE
                                  in
                                    case hitOpt of
                                      SOME res => SOME res
                                    | NONE =>
                                        let
                                          val (pNext, kNext, remNext) =
                                            case remPrimes of
                                              p :: ps => (p, kStep, ps)
                                            | [] => let val (pn, kn) = np kStep in (pn, kn, []) end
                                        in
                                          if IntInf.>= (pNext, IntInf.fromInt 268435456) then NONE
                                          else
                                            case evalFRrefModP (mxOut, uDenOut, uZOut, pNext) of
                                              NONE => runCRT (kNext, nPrimes, accMod, accArr, basePivs, dK, pList, remNext)
                                            | SOME (pivN, dKN, fN) =>
                                                if pivN = basePivs then
                                                  let
                                                    val invAcc = invModP (accMod, pNext)
                                                    val newMod = IntInf.* (accMod, pNext)
                                                    fun updR r =
                                                      if r > mxOut then ()
                                                      else
                                                        let
                                                          val aRow = Array.sub (accArr, r)
                                                          val nRow = Array.sub (fN, r)
                                                          fun updK kIdx =
                                                            if kIdx >= dK then ()
                                                            else
                                                              let
                                                                val aB = Array.sub (aRow, kIdx)
                                                                val nB = Array.sub (nRow, kIdx)
                                                                fun updB b =
                                                                  if b >= phiChi then ()
                                                                  else
                                                                    let
                                                                      val u = Array.sub (aB, b)
                                                                      val v = Array.sub (nB, b)
                                                                      val diff = modPos (IntInf.- (v, u), pNext)
                                                                      val step = IntInf.rem (IntInf.* (diff, invAcc), pNext)
                                                                    in
                                                                      Array.update (aB, b, IntInf.+ (u, IntInf.* (accMod, step)));
                                                                      updB (b + 1)
                                                                    end
                                                              in updB 0; updK (kIdx + 1) end
                                                        in updK 0; updR (r + 1) end
                                                  in updR 0; runCRT (kNext, nPrimes + 1, newMod, accArr, basePivs, dK, pNext :: pList, remNext) end
                                                else if List.length pivN > List.length basePivs then
                                                  if dKN = 0 then SOME (pivN, 0, [], [], kNext)
                                                  else runCRT (kNext, 1, pNext, fN, pivN, dKN, [pNext], remNext)
                                                else runCRT (kNext, nPrimes, accMod, accArr, basePivs, dK, pList, remNext)
                                        end
                                  end
                            in
                              case primesIn of
                                p0 :: restP =>
                                  (case evalFRrefModP (mxOut, uDenOut, uZOut, p0) of
                                     NONE => reconFPrimes (mxOut, uDenOut, uZOut, restP, kAfter)
                                   | SOME (piv0, dK0, f0) =>
                                       if dK0 = 0 then SOME (piv0, 0, [], [], kAfter)
                                       else runCRT (kAfter, 1, p0, f0, piv0, dK0, [p0], restP))
                              | [] =>
                                  (case tryFirst kAfter of
                                     NONE => NONE
                                   | SOME (p0, kN, piv0, dK0, f0) =>
                                       if dK0 = 0 then SOME (piv0, 0, [], [], kN)
                                       else runCRT (kN, 1, p0, f0, piv0, dK0, [p0], []))
                            end
                          fun fallbackAlphas () : RatPoly.t vector list * RatPoly.t vector vector =
                            let
                              val vVec1 = List.map (fn uv => divMulHeckePS (uv, g1Int1, b1, need1)) uVec1
                              val negU1 = List.map (fn uv =>
                                Vector.tabulate (b1 + 1, fn r => #neg ring (Vector.sub (uv, r)))) uVec1
                              val kMat = fastKerCF (cf, matFromColPolys (vVec1 @ negU1, b1 + 1))
                              val dK = if Vector.length kMat = 0 then 0 else Vector.length (Vector.sub (kMat, 0))
                              val alMat = Vector.tabulate (a, fn r => Vector.tabulate (dK, fn c => Vector.sub (Vector.sub (kMat, r), c)))
                            in
                              ([], alMat)
                            end
                        in
                          case reconFPrimes (need1, uDen1, uZ1, [], kStart) of
                            NONE => fallbackAlphas ()
                          | SOME (_, 0, _, _, _) => ([], Vector.tabulate (a, fn _ => Vector.fromList []))
                          | SOME (_, dK, fCand1, usedPrimes, kAfter1) =>
                              let
                                val uTrunc = List.map (fn uv => Vector.tabulate (b1 + 1, fn r => Vector.sub (uv, r))) uVec1
                                val negF1 = List.map (fn fv => Vector.tabulate (b1 + 1, fn r => #neg ring (Vector.sub (fv, r)))) fCand1
                                val kChk = fastKerCF (cf, matFromColPolys (uTrunc @ negF1, b1 + 1))
                                val ok1 =
                                  Vector.length kChk = a + dK andalso
                                  Vector.length (Vector.sub (kChk, 0)) = dK andalso
                                  List.all (fn k =>
                                    #isZero ring (#sub ring (Vector.sub (Vector.sub (kChk, a + k), k), RatPoly.one)))
                                    (List.tabulate (dK, fn k => k))
                              in
                                if ok1 then
                                  let
                                    val alMat = Vector.tabulate (a, fn r => Vector.tabulate (dK, fn c => Vector.sub (Vector.sub (kChk, r), c)))
                                    val uNeed2 = List.map (fn u => Vector.map emb3 (ensureCoefs (u, need2))) uList
                                    val (_, uDen2, uZ2) = makeUData (need2, uNeed2)
                                  in
                                    case reconFPrimes (need2, uDen2, uZ2, usedPrimes, kAfter1) of
                                      SOME (_, _, fCand2, _, _) => (fCand2, alMat)
                                    | NONE => (fCand1, alMat)
                                  end
                                else fallbackAlphas ()
                              end
                        end
                      val (fCandList, ker1) =
                        if has63Int then fastSchaefferBasis ()
                        else
                          let
                            val vVec1 = List.map (fn uv => divMulHeckePS (uv, g1Int1, b1, need1)) uVec1
                            val negU1 = List.map (fn uv =>
                              Vector.tabulate (b1 + 1, fn r => #neg ring (Vector.sub (uv, r)))) uVec1
                          in ([], fastKerCF (cf, matFromColPolys (vVec1 @ negU1, b1 + 1))) end
                      val dCand = if Vector.length ker1 = 0 then 0 else Vector.length (Vector.sub (ker1, 0))
                    in
                      if dCand = 0 then []
                      else
                        let
                          val uVec = Vector.fromList uList
                          val candsRaw = List.tabulate (dCand, fn col =>
                            Vector.tabulate (a, fn row => Vector.sub (Vector.sub (ker1, row), col)))
                          val g1Int2 = g1IntVec need2
                          val uVec2 = List.map (fn u => Vector.map emb3 (ensureCoefs (u, b2))) uList
                          val (cands, fCandExtOpt, candTs) =
                            if not (List.null fCandList) andalso Vector.length (List.hd fCandList) > need2 then
                              let
                                val candTs2 = List.map (fn fv => divMulHeckePS (fv, g1Int2, b2, need2)) fCandList
                              in
                                (candsRaw, SOME (Vector.fromList fCandList), candTs2)
                              end
                            else
                              let
                                val uNeed2 = List.tabulate (a, fn i =>
                                  if List.exists (fn c => not (#isZero ring (Vector.sub (c, i)))) candsRaw then
                                    Vector.map emb3 (ensureCoefs (Vector.sub (uVec, i), need2))
                                  else Vector.fromList [])
                                val uNeed2V = Vector.fromList uNeed2
                                val candPairs = List.map (fn alphas =>
                                  let
                                    val f2 = linCombPolys (alphas, uNeed2V, need2)
                                    fun firstNz r =
                                      if r > need2 then RatPoly.one
                                      else
                                        let val fr = Vector.sub (f2, r)
                                        in if #isZero ring fr then firstNz (r + 1) else fr end
                                    val sc = #inv ctx (firstNz 0)
                                    val f2Norm = Vector.map (fn rp => mulF (sc, rp)) f2
                                    val alphasNorm = Vector.map (fn al => mulF (sc, al)) alphas
                                  in
                                    (alphasNorm, divMulHeckePS (f2Norm, g1Int2, b2, need2))
                                  end) candsRaw
                              in
                                (List.map #1 candPairs, NONE, List.map #2 candPairs)
                              end
                          val negU2 = List.map (fn uv =>
                            Vector.tabulate (b2 + 1, fn r => #neg ring (Vector.sub (uv, r)))) uVec2
                          val ker2 = fastKerCF (cf, matFromColPolys (negU2 @ candTs, b2 + 1))
                          val dimS1 = if Vector.length ker2 = 0 then 0 else Vector.length (Vector.sub (ker2, 0))
                        in
                          List.tabulate (dimS1, fn col =>
                            let
                              val wVec = Vector.tabulate (dCand, fn k => Vector.sub (Vector.sub (ker2, a + k), col))
                              val alphas = Vector.tabulate (a, fn i =>
                                let
                                  fun sumK (k, acc) =
                                    if k >= dCand then acc
                                    else
                                      let
                                        val wk = Vector.sub (wVec, k)
                                        val ck = Vector.sub (List.nth (cands, k), i)
                                      in
                                        sumK (k + 1, #add ring (acc, mulF (wk, ck)))
                                      end
                                in
                                  sumK (0, RatPoly.zero)
                                end)
                              fun gen (maxN : int) : RatPoly.t vector =
                                let
                                  val g1C = g1IntVec maxN
                                in
                                  case fCandExtOpt of
                                    SOME fC2Vec =>
                                      if maxN <= need2 then
                                        divByIntPowerSeries (linCombPolys (wVec, fC2Vec, maxN), g1C, maxN)
                                      else
                                        let
                                          val uCoefsList = Vector.tabulate (a, fn i =>
                                            if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                                            else Vector.map emb3 (ensureCoefs (Vector.sub (uVec, i), maxN)))
                                        in
                                          linCombDivByIntPS (alphas, uCoefsList, g1C, maxN)
                                        end
                                  | NONE =>
                                      let
                                        val uCoefsList = Vector.tabulate (a, fn i =>
                                          if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                                          else Vector.map emb3 (ensureCoefs (Vector.sub (uVec, i), maxN)))
                                      in
                                        linCombDivByIntPS (alphas, uCoefsList, g1C, maxN)
                                      end
                                end
                            in
                              makeForm (p, #poly cf, "CuspidalW1(" ^ Int.toString n ^ ")#" ^ Int.toString (col + 1), NONE, gen)
                            end)
                        end
                    end
                end
            | _ =>
                let
                  val Space s5 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 5, nebentypus = (g, chi)}, 5, Cuspidal)
                  val Space s7 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 7, nebentypus = (g, chi)}, 7, Cuspidal)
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
                      val e4Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (e4, b11))
                      val e6Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (e6, b11))
                      val colsU = List.map (fn u => convRatPos (ensureCoefs (u, b11), e6Rat, b11)) uList
                      val colsV = List.map (fn v => convRatNeg (ensureCoefs (v, b11), e4Rat, b11)) vList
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
          end
        else if n mod 2 = 0 then
          (* Use coprime E_4(tau) and E_4(2*tau) in M_4(2) inside S_5(N, chi) *)
          let
            val Space s5 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 5, nebentypus = (g, chi)}, 5, Cuspidal)
            val uList = #basisForms s5
            val a = List.length uList
          in
            if a = 0 then []
            else
              let
                val e4 = ek 4
                val e4_2 = bd (e4, 2)
                val b9 = sturmBoundRaw (n, Rational.fromInt 9) + 2
                val e4Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (e4, b9))
                val e4_2Rat = Vector.map (fn rp => RatPoly.coeff (rp, 0)) (ensureCoefs (e4_2, b9))
                val uCoefsB9 = List.map (fn u => ensureCoefs (u, b9)) uList
                val colsU = List.map (fn uv => convRatPos (uv, e4_2Rat, b9)) uCoefsB9
                val colsV = List.map (fn uv => convRatNeg (uv, e4Rat, b9)) uCoefsB9
                val mat = matFromColPolys (colsU @ colsV, b9 + 1)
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
        else
          let
            val Space s5 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 5, nebentypus = (g, chi)}, 5, Cuspidal)
            val Space s7 = buildIntegralSpaceGE2Raw ({level = n, weight = Rational.fromInt 7, nebentypus = (g, chi)}, 7, Cuspidal)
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
                        val e4Int = Vector.map (fn rp => Rational.num (RatPoly.coeff (rp, 0))) (ensureCoefs (e4, maxN))
                        val uCoefsList = Vector.tabulate (a, fn i =>
                          if #isZero ring (Vector.sub (alphas, i)) then Vector.fromList []
                          else ensureCoefs (Vector.sub (uVec, i), maxN))
                      in
                        linCombDivByIntPS (alphas, uCoefsList, e4Int, maxN)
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
        if kind = Eisenstein orelse (needCusp andalso List.null allCusp) then []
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
                      val Space spM = buildW1Memo (pM, NewCuspidal)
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
                val oldCoordsOpt = matCtxSolveRectRight ctx (cuspMat, oldMat)
                val oldCoords = case oldCoordsOpt of SOME m => m | NONE => MatCtx.rightKer ctx (MatCtx.transpose cuspMat)
                val oldBasis = MatCtx.colSpace ctx oldCoords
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
                        val m = Option.valOf (matCtxSolveRectRight ctx (cuspMat, matFromColPolys (tpCols, b1 + 1)))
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
                      fun interDimR wMat = RatMat.cols (RatMat.rightKer (concatR (wMat, negOldR)))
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
                              val mW = Option.valOf (ratSolveRectRight (wMat, RatMat.mul (mOp, wMat)))
                              val (_, facs) = PolyFactor.factorRatPoly (RatMat.charPoly mW)
                            in
                              case facs of
                                [(_, _)] => decomposeR (wMat, opIdx + 1)
                              | _ =>
                                  List.concat (List.map (fn (gi, ei) =>
                                    let
                                      val kerM = RatMat.rightKer (evalPolyR (RatPoly.pow (gi, ei), mW))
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
                                    val mW = Option.valOf (ratSolveRectRight (wMat, RatMat.mul (mCombo, wMat)))
                                    val (_, facs) = PolyFactor.factorRatPoly (RatMat.charPoly mW)
                                  in
                                    case facs of
                                      [(_, _)] => tryC (c + 1)
                                    | _ =>
                                        List.concat (List.map (fn (gi, ei) =>
                                          let
                                            val kerM = RatMat.rightKer (evalPolyR (RatPoly.pow (gi, ei), mW))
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
                      fun interDimCF wMat = ncolsCF (MatCtx.rightKer ctx (concatCF (wMat, negOld)))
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
                              val mW = Option.valOf (matCtxSolveRectRight ctx (wMat, polyMatMul (ctx, mOp, wMat)))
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
                                      val kerNf = MatCtx.rightKer nfCtx (evalPolyNf (geExact, mWNf))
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

  and buildIntegralSpaceGE2 (p : params, k : int, kind : subspace_kind) : space =
    buildIntegralSpaceGE2Opt (p, k, kind, true)

  and buildIntegralSpaceGE2Raw (p : params, k : int, kind : subspace_kind) : space =
    buildIntegralSpaceGE2Opt (p, k, kind, false)
    in
      buildW1Memo (p, kind)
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
            val m4Inf = IntInf.fromInt m4
            val divsM = FactorInt.divisors m4Inf
            val th0 = theta NONE
            val forms =
              List.mapPartial (fn tInf =>
                let
                  val t = IntInf.toInt tInf
                  val remInf = IntInf.quot (m4Inf, tInf)
                  val xt = kroneckerChar (tInf, n)
                  val prodC = mulChars (n, (g, chi), xt)
                  val (gPsi, cPsi) = ZnStar.charToPrimitive prodC
                  val rInf = ZnStar.modulus gPsi
                  val rSq = IntInf.* (rInf, rInf)
                in
                  if IntInf.mod (remInf, rSq) = i0 then
                    let
                      val thForm = if rInf = i1 then th0 else theta (SOME (gPsi, cPsi))
                      val bForm = bd (thForm, t)
                      val (bp, _) = params bForm
                      val cfB = charFieldOf (#nebentypus bp)
                      val emb = case embedCycloOpt (cfB, cf) of SOME e => e | NONE => (fn rp => rp)
                    in
                      SOME (makeForm (p, #poly cf, describe bForm, NONE,
                            fn mx => Vector.map emb (ensureCoefs (bForm, mx))))
                    end
                  else NONE
                end) (List.tabulate (Vector.length divsM, fn i => Vector.sub (divsM, i)))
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
                      val cfNeed = charFieldOf chNeed
                      val embNeed = case embedCycloOpt (cfNeed, cf) of SOME e => e | NONE => (fn rp => rp)
                      val Space spM = buildSpace ({level = n, weight = Rational.fromInt m, nebentypus = chNeed}, FullSpace)
                    in
                      List.map (fn fm =>
                        let val pr = mul (thD, fm)
                        in
                          makeForm (p, #poly cf, describe pr, NONE,
                            fn mx => Vector.map embNeed (ensureCoefs (pr, mx)))
                        end) (#basisForms spM)
                    end))
                val fromEh =
                  if m >= 2 then
                    let val hK = eh w
                    in
                      List.mapPartial (fn dInf =>
                        let val d = IntInf.toInt dInf
                        in
                          if charsEqual (kroneckerChar (dInf, n), (g, chi)) then
                            let val bForm = bd (hK, d)
                            in
                              SOME (makeForm (p, #poly cf, describe bForm, NONE,
                                fn mx => ensureCoefs (bForm, mx)))
                            end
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
              (* Extract Cuspidal via f * theta in S_{m+1} (plus f * theta(4z) when 16 | N,
                 and f * theta(2z) when N = 8 mod 16 and 8 | cond(chi), where cusp 1/2 is regular) *)
              let
                val chiProd = if (m + 1) mod 2 = 0 then (g, chi) else mulChars (n, (g, chi), m4Char)
                val cfProd = charFieldOf chiProd
                val embProd = case embedCycloOpt (cfProd, cf) of SOME e => e | NONE => (fn rp => rp)
                val Space spCusp = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd}, m + 1, Cuspidal)
                val Space spEis = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd}, m + 1, Eisenstein)
                val bNext = sturmBoundRaw (n, Rational.fromInt (m + 1)) + 2
                val cuspCols = List.map (fn f => Vector.map embProd (ensureCoefs (f, bNext))) (#basisForms spCusp)
                val eisCols = List.map (fn f => Vector.map embProd (ensureCoefs (f, bNext))) (#basisForms spEis)
                val allCols = cuspCols @ eisCols
                val dCNext = List.length cuspCols
                val dENext = List.length eisCols
                val mMat = matFromColPolys (allCols, bNext + 1)
                fun eisCoordsWith (mat, dC, dE, gForm) =
                  let
                    val rhs = matFromColPolys ([ensureCoefs (gForm, bNext)], bNext + 1)
                  in
                    case matCtxSolveRectRight ctx (mat, rhs) of
                      NONE => Vector.tabulate (dE, fn _ => RatPoly.zero)
                    | SOME sol => Vector.tabulate (dE, fn r => Vector.sub (Vector.sub (sol, dC + r), 0))
                  end
                fun eisCoordsOf gForm = eisCoordsWith (mMat, dCNext, dENext, gForm)
                val needTh4 = (n mod 16 = 0)
                val needTh2 = (n mod 16 = 8) andalso
                              (IntInf.mod (ZnStar.charConductor (g, chi), IntInf.fromInt 8) = i0)
                val (eqCols, nEqRows) =
                  if needTh4 then
                    let
                      val th4 = bd (th0, 4)
                      val cols = List.map (fn f =>
                        Vector.concat [eisCoordsOf (mul (f, th0)), eisCoordsOf (mul (f, th4))]) fullForms
                    in
                      (cols, 2 * dENext)
                    end
                  else if needTh2 then
                    let
                      val th2 = bd (th0, 2)
                      val chiProd2 = mulChars (n, chiProd, kroneckerChar (i2, n))
                      val cfProd2 = charFieldOf chiProd2
                      val embProd2 = case embedCycloOpt (cfProd2, cf) of SOME e => e | NONE => (fn rp => rp)
                      val Space spCusp2 = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd2}, m + 1, Cuspidal)
                      val Space spEis2 = buildIntegralSpaceGE2 ({level = n, weight = Rational.fromInt (m + 1), nebentypus = chiProd2}, m + 1, Eisenstein)
                      val cuspCols2 = List.map (fn f => Vector.map embProd2 (ensureCoefs (f, bNext))) (#basisForms spCusp2)
                      val eisCols2 = List.map (fn f => Vector.map embProd2 (ensureCoefs (f, bNext))) (#basisForms spEis2)
                      val dCNext2 = List.length cuspCols2
                      val dENext2 = List.length eisCols2
                      val mMat2 = matFromColPolys (cuspCols2 @ eisCols2, bNext + 1)
                      val cols = List.map (fn f =>
                        Vector.concat [eisCoordsOf (mul (f, th0)),
                                       eisCoordsWith (mMat2, dCNext2, dENext2, mul (f, th2))]) fullForms
                    in
                      (cols, dENext + dENext2)
                    end
                  else
                    (List.map (fn f => eisCoordsOf (mul (f, th0))) fullForms, dENext)
                val eqMat = matFromColPolys (eqCols, nEqRows)
                val kerMat = MatCtx.rightKer ctx eqMat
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
                    val cuspCands = List.map (fn f => (f, ensureCoefs (f, bSturm))) cuspForms
                    val fullCands = List.map (fn f => (f, ensureCoefs (f, bSturm))) fullForms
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
                  val kerK = MatCtx.rightKer kCtx mWPoly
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
                  val mW = Option.valOf (ratSolveRectRight (wBasis, RatMat.mul (m0, wBasis)))
                in
                  [buildEigenformOnOrbit (wBasis, mW, RatMat.charPoly mW)]
                end
              else if opIdx < Vector.length candVec then
                let
                  val mOp = getOpMat opIdx
                  val mW = Option.valOf (ratSolveRectRight (wBasis, RatMat.mul (mOp, wBasis)))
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
                          val kerM = RatMat.rightKer (evalPolyAtMat (ge, mW))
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
                        val mW = Option.valOf (ratSolveRectRight (wBasis, RatMat.mul (mCombo, wBasis)))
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
                                val kerM = RatMat.rightKer (evalPolyAtMat (ge, mW))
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
              Option.valOf (matCtxSolveRectRight ctx (bMat, tMat))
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
                  val kerCF = MatCtx.rightKer ctx mSub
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
                    val kerNf = MatCtx.rightKer nfCtx (evalPolyMat (geExact, mWNf))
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
                      val mW = Option.valOf (matCtxSolveRectRight ctx (wBasis, polyMatMul (ctx, mCombo, wBasis)))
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
                  val mW = Option.valOf (matCtxSolveRectRight ctx (wBasis, polyMatMul (ctx, m0, wBasis)))
                  val cp = MatCtx.charPoly nfCtx (toNfMat mW)
                in
                  [buildOrbitCF (wBasis, mW, cp)]
                end
              else if opIdx < Vector.length psVec then
                let
                  val mOp = getOpMatCF opIdx
                  val mW = Option.valOf (matCtxSolveRectRight ctx (wBasis, polyMatMul (ctx, mOp, wBasis)))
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
          if k = 0 then
            makeForm (p, #poly cf, "0", NONE, fn maxN => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero))
          else if k >= 2 then
            makeForm (p, #poly cf, "TraceForm(" ^ Int.toString n ^ ", " ^ Int.toString k ^ ")", NONE,
              fn maxN => newTracesVec (n, k, g, chi, cf, maxN))
          else
            (* Weight k = 1: exact trace of T_r on S_1^{new}(N, chi) via dual basis *)
            let
              val stateRef : (form vector * int vector * RatPoly.t vector vector) option option ref = ref NONE
              val ctx = cfFieldCtx cf
              val addF = #add (#ring ctx)
              val subF = #sub (#ring ctx)
              val mulF = #mul (#ring ctx)
              val invF = #inv ctx
              val isZeroF = #isZero (#ring ctx)
              fun getState () =
                case !stateRef of
                  SOME st => st
                | NONE =>
                    let
                      val Space sp = buildWeight1Space (p, NewCuspidal)
                      val bs = #newForms sp
                      val d = List.length bs
                      val res =
                        if d = 0 then NONE
                        else
                          let
                            val bsVec = Vector.fromList bs
                            val bSturm = Int.max (d + 4, sturmBoundRaw (n, w) + 2)
                            val bInit = Vector.tabulate (d, fn j => ensureCoefs (Vector.sub (bsVec, j), bSturm))
                            fun findPivots (r, pivs : (int * RatPoly.t array) list, sel : int list) =
                              if List.length sel = d orelse r > bSturm then List.rev sel
                              else
                                let
                                  val rowArr = Array.tabulate (d, fn j => Vector.sub (Vector.sub (bInit, j), r))
                                  val () = List.app (fn (pCol, pRow) =>
                                    let val fac = Array.sub (rowArr, pCol)
                                    in
                                      if isZeroF fac then ()
                                      else
                                        let
                                          fun subCol c =
                                            if c >= d then ()
                                            else (Array.update (rowArr, c,
                                                    subF (Array.sub (rowArr, c), mulF (fac, Array.sub (pRow, c))));
                                                  subCol (c + 1))
                                        in subCol 0 end
                                    end) pivs
                                  fun firstNZ c =
                                    if c >= d then NONE
                                    else if not (isZeroF (Array.sub (rowArr, c))) then SOME c
                                    else firstNZ (c + 1)
                                in
                                  case firstNZ 0 of
                                    NONE => findPivots (r + 1, pivs, sel)
                                  | SOME pc =>
                                      let
                                        val invP = invF (Array.sub (rowArr, pc))
                                        fun normCol c =
                                          if c >= d then ()
                                          else (Array.update (rowArr, c, mulF (invP, Array.sub (rowArr, c)));
                                                normCol (c + 1))
                                        val () = normCol 0
                                      in
                                        findPivots (r + 1, pivs @ [(pc, rowArr)], r :: sel)
                                      end
                                end
                            val selRows = findPivots (1, [], [])
                          in
                            if List.length selRows <> d then NONE
                            else
                              let
                                val mVec = Vector.fromList selRows
                                val aMat = Vector.tabulate (d, fn i =>
                                  let val mi = Vector.sub (mVec, i)
                                  in Vector.tabulate (d, fn j => Vector.sub (Vector.sub (bInit, j), mi)) end)
                              in
                                case MatCtx.invOpt ctx aMat of
                                  NONE => NONE
                                | SOME aInv => SOME (bsVec, mVec, aInv)
                              end
                          end
                    in
                      stateRef := SOME res;
                      res
                    end
              fun gen (maxN : int) : RatPoly.t vector =
                if maxN < 1 then Vector.tabulate (Int.max (1, maxN + 1), fn _ => RatPoly.zero)
                else
                  case getState () of
                    NONE => Vector.tabulate (maxN + 1, fn _ => RatPoly.zero)
                  | SOME (bsVec, mVec, aInv) =>
                      let
                        val d = Vector.length bsVec
                        val maxM = Vector.foldl Int.max 1 mVec
                        val needMax = safeToInt ("ModForm.traceForm", IntInf.* (IntInf.fromInt maxM, IntInf.fromInt maxN))
                        val bFull = Vector.tabulate (d, fn s => ensureCoefs (Vector.sub (bsVec, s), needMax))
                        val eFull = Vector.tabulate (d, fn j =>
                          Vector.tabulate (needMax + 1, fn idx =>
                            let
                              fun sumS (s, acc) =
                                if s >= d then acc
                                else
                                  let val c = Vector.sub (Vector.sub (aInv, s), j)
                                  in
                                    if isZeroF c then sumS (s + 1, acc)
                                    else
                                      let val v = Vector.sub (Vector.sub (bFull, s), idx)
                                      in
                                        if isZeroF v then sumS (s + 1, acc)
                                        else sumS (s + 1, addF (acc, mulF (c, v)))
                                      end
                                  end
                            in sumS (0, RatPoly.zero) end))
                      in
                        Vector.tabulate (maxN + 1, fn r =>
                          if r = 0 then RatPoly.zero
                          else
                            let
                              fun sumJ (j, accJ) =
                                if j >= d then accJ
                                else
                                  let
                                    val mj = Vector.sub (mVec, j)
                                    val ej = Vector.sub (eFull, j)
                                    val gmr = gcdInt (mj, r)
                                    val divs = FactorInt.divisors (IntInf.fromInt gmr)
                                    fun sumU (ui, accU) =
                                      if ui >= Vector.length divs then accU
                                      else
                                        let
                                          val uInf = Vector.sub (divs, ui)
                                          val u = IntInf.toInt uInf
                                        in
                                          if gcdInt (u, n) <> 1 then sumU (ui + 1, accU)
                                          else
                                            let
                                              val idx = (mj div u) * (r div u)
                                              val aVal = Vector.sub (ej, idx)
                                            in
                                              if isZeroF aVal then sumU (ui + 1, accU)
                                              else sumU (ui + 1, addF (accU, mulF (evalChiField (cf, g, chi, uInf), aVal)))
                                            end
                                        end
                                  in
                                    sumJ (j + 1, addF (accJ, sumU (0, RatPoly.zero)))
                                  end
                            in sumJ (0, RatPoly.zero) end)
                      end
            in
              makeForm (p, #poly cf, "TraceForm(" ^ Int.toString n ^ ", 1)", NONE, gen)
            end
        end
    end

  fun eigenBasis (s : space) : form list =
    #forms (splitSpaceInternal (s, NONE))

  fun split (s : space, dimBoundOpt : int option) : {forms : form list, fields : IntPoly.t list} =
    let val res = splitSpaceInternal (s, dimBoundOpt)
    in {forms = #forms res, fields = #fields res} end

  fun fields (s : space) : IntPoly.t list =
    #fields (splitSpaceInternal (s, NONE))

  fun embed (prec : int) (f : form, embeddingIdxOpt : int option) : ComplexBall.t vector =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.embed", "precision must be >= 1")
    else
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
        val cyc = AbelianGroup.invariants (ZnStar.abelianGroup g)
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
      val cycQ = AbelianGroup.invariants (ZnStar.abelianGroup gQ)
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
              SOME tv => clampInfToInt (64, 700, tv)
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
    matPoly : RatPoly.t vector vector option,
    scaleInv : ComplexBall.t option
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
        Atkin {space = Space s, targetSpace = Space s, q = q, matQ = SOME (RatMat.identity 0), matPoly = NONE, scaleInv = NONE}
      else if q = 1 then
        Atkin {space = Space s, targetSpace = Space s, q = 1, matQ = SOME (RatMat.identity (#dimVal s)), matPoly = NONE, scaleInv = NONE}
      else if w = Rational.zero then
        Atkin {space = Space s, targetSpace = Space s, q = q, matQ = SOME (RatMat.identity (#dimVal s)), matPoly = NONE, scaleInv = NONE}
      else if not (isIntegralWeight w) andalso n mod 4 = 0 andalso q mod 4 <> 0 then
        MathError.raiseError (MathError.Unsupported, "ModForm.atkinInit",
          "Atkin-Lehner operator W_q requires 4 | q in half-integral weight")
      else if isIntegralWeight w andalso IntInf.>= (Rational.num w, i2) andalso
              IntInf.toInt (Rational.num w) mod 2 = 0 andalso
              ZnStar.charConductor (g, chi) = i1 andalso
              (#kind s = NewCuspidal orelse #kind s = OldCuspidal orelse #kind s = Cuspidal orelse
               let
                 val kChk = IntInf.toInt (Rational.num w)
                 val (_, dEChk) = dimIntegralGE2 (n, kChk, g, chi)
                 val nDivsChk = Vector.length (FactorInt.divisors (IntInf.fromInt n))
                 val numTrivEis = if kChk = 2 then nDivsChk - 1 else nDivsChk
               in
                 dEChk = numTrivEis
               end) then
        (* Exact algebraic W_q matrix over Q via decomposition into Eisenstein + New + Old *)
        let
          val k = IntInf.toInt (Rational.num w)
          val d = #dimVal s
          val bs = #basisForms s
          val bSturm = Int.max (d + 4, sturmBoundRaw (n, w) + 2)
          val bMat = ratMatFromColVecs (List.map (fn f =>
            Vector.map (fn c => RatPoly.coeff (c, 0)) (ensureCoefs (f, bSturm))) bs, bSturm + 1)
          val isCuspidalKind = (#kind s = NewCuspidal orelse #kind s = OldCuspidal orelse #kind s = Cuspidal)
          val (fullEis, fullNew, fullOld) =
            if #kind s = NewCuspidal then ([], #newForms s, [])
            else if isCuspidalKind then
              let
                val Space spC =
                  if #kind s = Cuspidal then Space s
                  else buildIntegralSpaceGE2 (p, k, Cuspidal)
              in
                ([], #newForms spC, #oldParts spC)
              end
            else
              let
                val Space spFull =
                  if #kind s = FullSpace then Space s
                  else buildIntegralSpaceGE2 (p, k, FullSpace)
              in
                (#eisForms spFull, #newForms spFull, #oldParts spFull)
              end
          val fullCols : (form * form) list =
            let
              val eisImgs =
                if List.null fullEis then []
                else if k = 2 then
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
                    val cE = Option.valOf (ratSolveRectRight (fMatM, eMatM))
                    val cImg = Option.valOf (ratSolveRectRight (fMatM, eImgMatM))
                    val wMatMT = Option.valOf (RatMat.solveOpt (cE, cImg))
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
                      val wM = Option.valOf (ratSolveRectRight (mMat, iMat))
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
          val fullWMat = Option.valOf (ratSolveRectRight (fullMat, fullImgMat))
          val sInFull = Option.valOf (ratSolveRectRight (fullMat, bMat))
          val wOnS = Option.valOf (ratSolveRectRight (bMat, RatMat.mul (fullMat, RatMat.mul (fullWMat, sInFull))))
        in
          Atkin {space = Space s, targetSpace = Space s, q = q, matQ = SOME wOnS, matPoly = NONE, scaleInv = NONE}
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
          val pts = makeAtkinPoints (prec, q, wA, wB, wC, wD, d, 100)
          fun solveAtEmb (embA : int) : BallLinAlg.complex_mat * ComplexBall.t =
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
                  let
                    val gSum = atkinGaussSumQ (prec, n, q, g, chi, embA)
                    val kInt = IntInf.toInt (Rational.num w)
                    val gAdj =
                      if kInt mod 2 = 0 then ComplexBall.divide prec (ComplexBall.one, gSum)
                      else ComplexBall.divide prec (ComplexBall.fromRealBall (RealBall.sqrt prec (RealBall.fromInt q)), gSum)
                  in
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
                                        val reRat = BallAnalysis.bestAppr (ComplexBall.re z, IntInf.fromInt 10000000)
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
                        else gAdj
                      end
                    else gAdj
                  end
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
              (BallLinAlg.complexFromLists (List.tabulate (d, fn r =>
                 List.tabulate (d, fn c => ComplexBall.mul prec (scaleC, BallLinAlg.complexSub (solRaw, r, c))))),
               scaleC)
            end
        in
          if #isRat cf then
            let
              val (solC, scaleC) = solveAtEmb 1
              val wMat = RatMat.fromRows (Vector.tabulate (d, fn r =>
                Vector.tabulate (d, fn c =>
                  BallAnalysis.bestAppr (ComplexBall.re (BallLinAlg.complexSub (solC, r, c)), IntInf.fromInt 100000000))))
              val sInv = ComplexBall.divide prec (ComplexBall.one, scaleC)
            in
              Atkin {space = Space s, targetSpace = spTarget, q = q, matQ = SOME wMat, matPoly = NONE, scaleInv = SOME sInv}
            end
          else
            (* Vandermonde recovery over Q(chi) = Q(zeta_m) from phi(m) Galois embeddings *)
            let
              val ordChi = #order cf
              val phiChi = IntPoly.degree (#poly cf)
              val embAs = List.filter (fn a => gcdInt (a, ordChi) = 1) (List.tabulate (ordChi, fn i => i))
              val embPairs = List.map solveAtEmb embAs
              val embSols = List.map #1 embPairs
              val scale1 =
                case List.find (fn (a, _) => a = 1) (ListPair.zip (embAs, embPairs)) of
                  SOME (_, (_, sc)) => sc
                | NONE => #2 (List.hd embPairs)
              val sInv = ComplexBall.divide prec (ComplexBall.one, scale1)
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
                      BallAnalysis.bestAppr (ComplexBall.re z, IntInf.fromInt 100000000)) coeffsC
                  in
                    RatPoly.fromCoeffs (Vector.fromList coeffsQ)
                  end))
            in
              Atkin {space = Space s, targetSpace = spTarget, q = q, matQ = NONE, matPoly = SOME wMatCF, scaleInv = SOME sInv}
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
                  case ratSolveRectRight (bMat, rhs) of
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
                              RatMat.solveRightOpt (bMatF, rhsF)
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
                case matCtxSolveRectRight ctx (bMatCF, rhsCF) of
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
              case ratSolveRectRight (mat, rhs) of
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
                case matCtxSolveRectRight ctx (matCF, rhsCF) of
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
                      val degF = Int.max (1, IntPoly.degree fpCheck)
                      val rhs = ratMatFromColVecs (List.tabulate (degF, fn j =>
                        Vector.tabulate (bN + 1, fn r => RatPoly.coeff (Vector.sub (vfCheck, r), j))), bN + 1)
                      val matM = ratMatFromColVecs (List.map (fn bi =>
                        Vector.map (fn q => RatPoly.coeff (q, 0)) (ensureCoefs (bi, bN))) bsM, bN + 1)
                    in
                      Option.isSome (ratSolveRectRight (matM, rhs))
                    end
                  else if fpCheck = #poly cfCheck orelse IntPoly.degree fpCheck <= 1 then
                    let
                      val ctx = cfFieldCtx cfCheck
                      val matCF = matFromColPolys (List.map (fn bi => ensureCoefs (bi, bN)) bsM, bN + 1)
                      val vfCF = if IntPoly.degree fpCheck <= 1 then Vector.map (fn qv => RatPoly.const (RatPoly.coeff (qv, 0))) vfCheck else vfCheck
                      val rhsCF = matFromColPolys ([vfCF], bN + 1)
                    in
                      Option.isSome (matCtxSolveRectRight ctx (matCF, rhsCF))
                    end
                  else
                    let
                      val (fpU, embF, embChi) = unifyFields (fpCheck, #poly cfCheck)
                      val ctxU = ratPolyFieldCtx (RatPoly.fromIntPoly fpU)
                      val matU = matFromColPolys (List.map (fn bi => Vector.map embChi (ensureCoefs (bi, bN))) bsM, bN + 1)
                      val rhsU = matFromColPolys ([Vector.map embF vfCheck], bN + 1)
                    in
                      Option.isSome (matCtxSolveRectRight ctxU (matU, rhsU))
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
                  val gSeries = shift (f, v)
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
                            if Rational.isInt rd andalso
                               IntInf.<= (IntInf.abs (Rational.num rd), IntInf.fromInt 1000000) then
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
                              val sumR = List.foldl (fn ((_, r), s) => IntInf.+ (s, IntInf.fromInt r)) i0 pairs
                              val sumDR = List.foldl (fn ((d, r), s) =>
                                IntInf.+ (s, IntInf.* (IntInf.fromInt d, IntInf.fromInt r))) i0 pairs
                            in
                              if Rational.make (sumR, i2) <> w orelse
                                 sumDR <> IntInf.* (i24, IntInf.fromInt v) then NONE
                              else
                                (let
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
                                 end handle MathError.Error _ => NONE)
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
              val condChi = ZnStar.charConductor (#nebentypus p)
              fun muGamma0Inf (mInf : IntInf.int) : IntInf.int =
                let val {factors, ...} = FactorInt.factorInt mInf
                in
                  List.foldl (fn ((pr, _), acc) =>
                    IntInf.* (IntInf.quot (acc, pr), IntInf.+ (pr, i1))) mInf factors
                end
              fun testD dNeg =
                let
                  val dAbsInf = IntInf.abs dNeg
                  val lvlInf = FactorInt.lcm (IntInf.fromInt n,
                    FactorInt.lcm (IntInf.* (dAbsInf, dAbsInf), IntInf.* (condChi, dAbsInf)))
                  val sturmInf = IntInf.+ (IntInf.div (IntInf.* (Rational.num w, muGamma0Inf lvlInf),
                                                       IntInf.* (i12, Rational.den w)), i1)
                  val b = clampInfToInt (32, 2000, IntInf.+ (sturmInf, i4))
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
                val c0 = gcdInfInt (Rational.den cRat, n)
                val factor = Rational.make (i1, i24)
                val sumTerm = List.foldl (fn ((d, r), acc) =>
                  let val gInf = IntInf.fromInt (gcdInt (c0, d))
                  in Rational.+ (acc, Rational.make (IntInf.* (IntInf.* (gInf, gInf), IntInf.fromInt r), IntInf.fromInt d)) end)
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
                    val d0 = gcdInfInt (dIn, n)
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
                            val aB = ComplexBall.fromIntInf aCan
                            val bB = ComplexBall.fromIntInf bCan
                            val dB = ComplexBall.fromIntInf dCan
                            val eB = ComplexBall.fromIntInf eCan
                            val wRat = RealBall.fromRational prec w
                            val twoPi = RealConst.tau prec
                            val lHor = 16
                            val wpH = 64
                            val twoPiH = RealConst.tau wpH
                            val twoPiIH = ComplexBall.mulI (ComplexBall.fromRealBall twoPiH)
                            val yHorR = Real.min (0.55 * wF, 120.0 / (dF * dF))
                            val yHorRat = Rational.make (IntInf.fromInt (Int.max (1, Real.round (yHorR * 10000.0))), IntInf.fromInt 10000)
                            val yHorB = RealBall.fromRational wpH yHorRat
                            val aBH = ComplexBall.fromIntInf aCan
                            val bBH = ComplexBall.fromIntInf bCan
                            val dBH = ComplexBall.fromIntInf dCan
                            val eBH = ComplexBall.fromIntInf eCan
                            val wRatH = RealBall.fromRational wpH w
                            val rootH =
                              if not (#isRat cf) andalso fpF = #poly cf then
                                let
                                  val ang = RealBall.mul wpH (twoPiH,
                                              RealBall.fromRational wpH (Rational.make (i1, IntInf.fromInt (#order cf))))
                                in
                                  ComplexElem.exp wpH (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                                end
                              else Vector.sub (embed wpH (f, NONE), 0)
                            val horSamples = Vector.tabulate (lHor, fn j =>
                              let
                                val uFrac = Rational.- (Rational.make (IntInf.fromInt j, IntInf.fromInt lHor),
                                                        Rational.make (i1, i2))
                                val xRat = Rational.+ (Rational.make (IntInf.~ eCan, dCan),
                                                       Rational.* (Rational.fromIntInf wCInf, uFrac))
                                val tauJ = ComplexBall.rect (RealBall.fromRational wpH xRat, yHorB)
                                val den = ComplexBall.add wpH (ComplexBall.mul wpH (dBH, tauJ), eBH)
                                val mTau = ComplexBall.divide wpH (ComplexBall.add wpH (ComplexBall.mul wpH (aBH, tauJ), bBH), den)
                                val logQ = RealBall.mul wpH (twoPiH, ComplexBall.im mTau)
                                val nt =
                                  case RealBall.ceil (RealBall.divide wpH (RealBall.fromInt 56, logQ)) of
                                    SOME tv => clampInfToInt (60, 3000, tv)
                                  | NONE => 400
                                val fVal = evalFormUpperHalf (wpH, f, rootH, mTau, nt)
                                val jPow = ComplexElem.powReal wpH (den, wRatH)
                                val slashVal = ComplexBall.divide wpH (fVal, jPow)
                              in
                                (uFrac, slashVal)
                              end)
                            fun normC z =
                              let
                                val re = RealBall.toReal (ComplexBall.re z)
                                val im = RealBall.toReal (ComplexBall.im z)
                              in
                                Math.sqrt (re * re + im * im)
                              end
                            val sMax = Vector.foldl (fn ((_, z), mx) => Real.max (mx, normC z)) 0.0 horSamples
                            val horRaws = List.tabulate (9, fn nTry =>
                              let
                                val expRat = Rational.+ (Rational.fromInt nTry, alphaC)
                                val sumJ = Vector.foldl (fn ((uFrac, sv), acc) =>
                                  let
                                    val ang = RealBall.mul wpH (twoPiH, RealBall.fromRational wpH (Rational.~ (Rational.* (expRat, uFrac))))
                                    val ph = ComplexElem.exp wpH (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                                  in
                                    ComplexBall.add wpH (acc, ComplexBall.mul wpH (sv, ph))
                                  end) ComplexBall.zero horSamples
                              in
                                normC sumJ / Real.fromInt lHor
                              end)
                            val rawMax = List.foldl Real.max 0.0 horRaws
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
                                    SOME tv => clampInfToInt (60, 1000, tv)
                                  | NONE => 250
                                val fVal = evalFormUpperHalf (prec, f, root, mTau, nt)
                                val jPow = ComplexElem.powReal prec (den, wRat)
                                val res = ComplexBall.divide prec (fVal, jPow)
                              in
                                normC res
                              end
                            val y2Max = Real.min (1.5 * wF, 16.0 / (dF * dF))
                            val y2Rat = Rational.make (IntInf.fromInt (Int.max (1, Real.round (y2Max * 10000.0))), IntInf.fromInt 10000)
                            val y1Rat = Rational.* (Rational.make (IntInf.fromInt 7, IntInf.fromInt 10), y2Rat)
                            val dyReal = RealBall.toReal (RealBall.fromRational prec (Rational.- (y2Rat, y1Rat)))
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
                            fun findFirstHor (idx, []) = findSlope 0.0
                              | findFirstHor (idx, r :: rs) =
                                  if r >= 1.0e~4 * rawMax then
                                    Rational.+ (Rational.make (IntInf.fromInt idx, wCInf),
                                                Rational./ (alphaC, Rational.fromIntInf wCInf))
                                  else findFirstHor (idx + 1, rs)
                          in
                            if sMax > 1.0e~25 andalso rawMax > 1.0e~10 * sMax then
                              findFirstHor (0, horRaws)
                            else
                              findSlope 0.0
                          end
                        val mockValOpt =
                          if w = Rational.make (i3, i2) andalso n mod 4 = 0 andalso d0Can = 2 andalso
                             IntPoly.degree (#2 (params f)) <= 1 then
                            let
                              val cs2 = ensureCoefs (f, 1)
                              val a0 = RatPoly.coeff (Vector.sub (cs2, 0), 0)
                              val a1 = RatPoly.coeff (Vector.sub (cs2, 1), 0)
                              val c1 = Rational.* (Rational.fromInt ~2,
                                         Rational.- (Rational.* (Rational.fromInt 6, a0), a1))
                            in
                              if Rational.isZero c1 then NONE
                              else
                                case toBasis (Space s, f) of
                                  SOME _ => NONE
                                | NONE =>
                                    let
                                      val rem = linear ([f, eh w], [Rational.one, Rational.~ c1])
                                      val sp4 = buildSpace ({level = 4, weight = w, nebentypus = trivialChar 4}, FullSpace)
                                    in
                                      case toBasis (sp4, rem) of
                                        SOME _ => SOME (Rational.make (IntInf.~ i1, i4))
                                      | NONE => NONE
                                    end
                            end
                          else NONE
                      in
                        case mockValOpt of
                          SOME v => v
                        | NONE =>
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

  (* ========================================================================= *)
  (* M27 Advanced Operations                                                   *)
  (* ========================================================================= *)

  (* ---- Canonical complex root and multiplier helpers ---- *)

  fun canonicalFormRoot (prec : int, f : form) : ComplexBall.t =
    let
      val (p, fp) = params f
      val (g, chi) = #nebentypus p
      val cf = charFieldOf (g, chi)
      val deg = IntPoly.degree fp
    in
      if deg <= 1 then
        Vector.sub (embed prec (f, SOME 0), 0)
      else if #isRat cf then
        Vector.sub (embed prec (f, SOME 0), 0)
      else
        let
          val phiChi = IntPoly.degree (#poly cf)
          val ordChi = #order cf
          val n = #level p
        in
          if deg = phiChi andalso fp = #poly cf then
            let
              val ang = RealBall.mul prec (RealConst.tau prec,
                          RealBall.fromRational prec (Rational.make (i1, IntInf.fromInt ordChi)))
            in
              ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
            end
          else
            let
              val allRts = embed prec (f, NONE)
              val relC = Int.max (1, deg div phiChi)
              fun collectPs (pCur, acc) =
                if List.length acc >= 6 then List.rev acc
                else if n mod pCur <> 0 andalso Prime.isPrime (IntInf.fromInt pCur) then
                  collectPs (pCur + 1, pCur :: acc)
                else collectPs (pCur + 1, acc)
              val testPs = collectPs (2, [])
              fun scoreRoot r =
                List.foldl (fn (pTest, errSum) =>
                  let val ap = evalPolyAtComplex (prec, coef (f, pTest), r)
                  in
                    if ComplexBall.containsZero ap then errSum
                    else
                      let
                        val ratio = ComplexBall.divide prec (ap, ComplexBall.conj ap)
                        val cPred = evalChiComplex (prec, g, chi, IntInf.fromInt pTest, 1)
                        val diff = ComplexBall.sub prec (ratio, cPred)
                      in
                        errSum + Real.abs (RealBall.toReal (ComplexBall.re diff)) +
                                 Real.abs (RealBall.toReal (ComplexBall.im diff))
                      end
                  end) 0.0 testPs
              fun bestOf (idx, bestIdx, bestScore) =
                if idx >= Vector.length allRts then Vector.sub (allRts, bestIdx)
                else
                  let val sc = scoreRoot (Vector.sub (allRts, idx))
                  in
                    if idx = 0 orelse sc < bestScore then bestOf (idx + 1, idx, sc)
                    else bestOf (idx + 1, bestIdx, bestScore)
                  end
              val _ = relC
            in
              bestOf (0, 0, 1.0e100)
            end
        end
    end

  (* Multiplier epsilon(gamma) such that (f |_k gamma)(tau) = epsilon(gamma) * f(tau) for gamma in Gamma_0(N) *)
  fun gamma0Multiplier (prec : int, p : params, gamma : Qfb.sl2) : ComplexBall.t =
    let
      val w = #weight p
      val (g, chi) = #nebentypus p
      val cG = #u10 gamma
      val dG = #u11 gamma
      val chiD = evalChiComplex (prec, g, chi, dG, 1)
    in
      if isIntegralWeight w then
        if cG = i0 andalso dG < i0 then
          (* (-I) acts by (-1)^k * chi(-1) = 1, while (0*tau - 1)^{-k} = (-1)^{-k} *)
          let val k = IntInf.toInt (Rational.num w)
          in if k mod 2 = 0 then ComplexBall.one else ComplexBall.neg ComplexBall.one end
        else chiD
      else
        let
          val twoK = twoWeight w
        in
          if cG = i0 then
            if dG >= i0 then ComplexBall.one
            else
              (* (-1)^{-1/2} = -i under principal determination *)
              let val negI = ComplexBall.neg ComplexBall.i
              in ComplexBall.powInt prec (negI, IntInf.fromInt twoK) end
          else
            let
              val dAbs = IntInf.abs dG
              val cEff = if dG < i0 then IntInf.~ cG else cG
              val dMod4 = IntInf.toInt (IntInf.mod (dAbs, i4))
              val epsD = if dMod4 = 1 then ComplexBall.one else ComplexBall.i
              val epsPow = ComplexBall.powInt prec (epsD, IntInf.fromInt (~twoK))
              val kr = ArithFn.kronecker (cEff, dAbs)
              val krB = ComplexBall.fromInt kr
              (* When d < 0, (-gamma) has bottom row (-c, |d|). Under principal sqrt,
                 (-z)^{1/2}/z^{1/2} = -i if Im(z) > 0 (c > 0), and +i if Im(z) < 0 (c < 0). *)
              val dSignFlip =
                if dG < i0 then
                  let val base = if cG > i0 then ComplexBall.neg ComplexBall.i else ComplexBall.i
                  in ComplexBall.powInt prec (base, IntInf.fromInt twoK) end
                else ComplexBall.one
            in
              ComplexBall.mul prec (chiD,
                ComplexBall.mul prec (epsPow,
                  ComplexBall.mul prec (krB, dSignFlip)))
            end
        end
    end

  fun cuspWidthFromC (cInf : IntInf.int, n : int) : int =
    let
      val nInf = IntInf.fromInt n
      val g = FactorInt.gcd (cInf, nInf)
    in
      IntInf.toInt (IntInf.div (nInf, FactorInt.gcd (nInf, IntInf.* (g, g))))
    end

  fun termsForDecay (prec : int, w : Rational.t, extraOrd : int, decay : RealBall.t, lo : int, hi : int) : int =
    let
      val alpha = Real.fromInt (Int.max (1, ceilWeight w + extraOrd + 1))
      val baseB = Real.fromInt (prec + 28) * 0.6931471805599453
      val decR = RealBall.toReal decay
      val hiR = Real.fromInt hi
    in
      if not (Real.isFinite decR) orelse decR <= 0.0 then hi
      else
        let
          fun nextEst rhs =
            if rhs >= decR * hiR then hi
            else Int.max (lo, Int.min (hi, Real.ceil (rhs / decR) + 1))
          fun iter (k, nCur) =
            if k <= 0 orelse nCur >= hi then nCur
            else iter (k - 1, nextEst (baseB + alpha * Math.ln (Real.fromInt (Int.max (2, nCur)))))
        in
          iter (3, nextEst baseB)
        end
    end

  val sl2IdMat : Qfb.sl2 = {u00 = i1, u01 = i0, u10 = i0, u11 = i1}

  fun sl2Mul (a : Qfb.sl2, b : Qfb.sl2) : Qfb.sl2 =
    {u00 = IntInf.+ (IntInf.* (#u00 a, #u00 b), IntInf.* (#u01 a, #u10 b)),
     u01 = IntInf.+ (IntInf.* (#u00 a, #u01 b), IntInf.* (#u01 a, #u11 b)),
     u10 = IntInf.+ (IntInf.* (#u10 a, #u00 b), IntInf.* (#u11 a, #u10 b)),
     u11 = IntInf.+ (IntInf.* (#u10 a, #u01 b), IntInf.* (#u11 a, #u11 b))}

  fun sl2Inv (a : Qfb.sl2) : Qfb.sl2 =
    {u00 = #u11 a, u01 = IntInf.~ (#u01 a), u10 = IntInf.~ (#u10 a), u11 = #u00 a}

  (* Cusp canonical info for M in SL_2(Z) relative to Gamma_0(n):
     returns (gamma in Gamma_0(n), mCan, tShift, wC, alphaC, cuspOpt) such that M = gamma * mCan * T^{tShift} *)
  fun cuspCanonicalDecomp (n : int, m : Qfb.sl2)
        : Qfb.sl2 * Qfb.sl2 * int * int * Rational.t * Rational.t option =
    let
      val nInf = IntInf.fromInt n
      val u00 = #u00 m
      val u01 = #u01 m
      val u10 = #u10 m
      val u11 = #u11 m
      val det = IntInf.- (IntInf.* (u00, u11), IntInf.* (u01, u10))
    in
      if det <> i1 then
        MathError.raiseError (MathError.Domain, "ModForm", "matrix must lie in SL_2(Z)")
      else if IntInf.mod (u10, nInf) = i0 then
        (m, sl2IdMat, 0, 1, Rational.zero, NONE)
      else
        let
          val d0 = gcdInfInt (u10, n)
          val {u = eIn, ...} = FactorInt.gcdExt (u00, u10)
          val modEq = IntInf.fromInt (d0 * gcdInt (d0, n div d0))
          val cs = cusps n
          fun findCanon [] = (u00, u10)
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
                      val diff = IntInf.- (IntInf.* (d2, eIn), IntInf.* (u10, e2))
                    in
                      if IntInf.mod (diff, modEq) = i0 then (a2, d2)
                      else findCanon rest
                    end
                end
          val (aCan, dCan) = findCanon cs
          val cuspOpt = SOME (Rational.make (aCan, dCan))
          val wC = cuspWidth (n, cuspOpt)
          val {u = e0, v = bNeg, ...} = FactorInt.gcdExt (aCan, dCan)
          val eShift = IntInf.div (e0, dCan)
          val eCan = IntInf.- (e0, IntInf.* (eShift, dCan))
          val bCan = IntInf.- (IntInf.~ bNeg, IntInf.* (eShift, aCan))
          val mCan : Qfb.sl2 = {
            u00 = aCan, u01 = bCan,
            u10 = dCan, u11 = eCan
          }
          (* Solve C(gamma) = u10*(dCan*t + eCan) - u11*dCan = 0 mod n *)
          val d0Inf = dCan
          val cPrime = IntInf.div (u10, d0Inf)
          val nDivD0 = IntInf.fromInt (n div d0)
          val gStep = FactorInt.gcd (d0Inf, nDivD0)
          val wCInf = IntInf.fromInt wC
          val rhsMod = IntInf.- (u11, IntInf.* (cPrime, eCan))
          val tRaw =
            if wC = 1 then i0
            else
              let
                val aStep = IntInf.div (IntInf.* (cPrime, d0Inf), gStep)
                val bStep = IntInf.div (rhsMod, gStep)
              in
                IntInf.mod (IntInf.* (bStep, invMod (aStep, wCInf)), wCInf)
              end
          val tShift = IntInf.toInt tRaw
          val tMat : Qfb.sl2 = {u00 = i1, u01 = tRaw, u10 = i0, u11 = i1}
          val rightPart = sl2Mul (mCan, tMat)
          val gamma = sl2Mul (m, sl2Inv rightPart)
        in
          (gamma, mCan, tShift, wC, Rational.zero, cuspOpt)
        end
    end

  fun cuspAlpha (p : params, mCan : Qfb.sl2, wC : int) : Rational.t =
    let
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
      val aCan = #u00 mCan
      val dCan = #u10 mCan
      val wCInf = IntInf.fromInt wC
      val cStab = IntInf.~ (IntInf.* (IntInf.* (dCan, dCan), wCInf))
      val dStab = IntInf.+ (i1, IntInf.* (IntInf.* (aCan, dCan), wCInf))
      val rChi = ZnStar.charEvalRat (g, chi, dStab)
      fun fracRat r =
        let val fl = Rational.floor r
        in Rational.- (r, Rational.fromIntInf fl) end
    in
      if IntInf.mod (dCan, IntInf.fromInt n) = i0 then Rational.zero
      else if isIntegralWeight w then rChi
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
    end

  (* Cocycle sign of (f |_k m) / ((f |_k g) |_k r) at a test point tau0 = 10*I *)
  fun cocycleSign (prec : int, w : Rational.t, m : Qfb.sl2, gMat : Qfb.sl2, rMat : Qfb.sl2) : ComplexBall.t =
    if isIntegralWeight w then ComplexBall.one
    else
      let
        val tau0 = ComplexBall.mulI (ComplexBall.fromInt 10)
        val wB = RealBall.fromRational prec w
        fun factorOf mat z =
          let
            val den = ComplexBall.add prec (ComplexBall.mul prec (ComplexBall.fromIntInf (#u10 mat), z),
                                            ComplexBall.fromIntInf (#u11 mat))
          in
            ComplexElem.powReal prec (den, wB)
          end
        val rZ = ComplexBall.divide prec (
          ComplexBall.add prec (ComplexBall.mul prec (ComplexBall.fromIntInf (#u00 rMat), tau0),
                                ComplexBall.fromIntInf (#u01 rMat)),
          ComplexBall.add prec (ComplexBall.mul prec (ComplexBall.fromIntInf (#u10 rMat), tau0),
                                ComplexBall.fromIntInf (#u11 rMat)))
        val lhs = factorOf m tau0
        val rhs = ComplexBall.mul prec (factorOf gMat rZ, factorOf rMat tau0)
      in
        ComplexBall.divide prec (rhs, lhs)
      end

  fun slashExpansionInternal (prec : int, Space s, f : form, m : Qfb.sl2, nTerms : int)
        : ComplexBall.t vector * Rational.t * int =
    if nTerms < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.slashExpansion", "nTerms must be >= 0")
    else
      let
        val p = #params s
        val n = #level p
        val nInf = IntInf.fromInt n
        val w = #weight p
        val (g, chi) = #nebentypus p
        val root = canonicalFormRoot (prec, f)
        val u00 = #u00 m
        val u01 = #u01 m
        val u10 = #u10 m
        val u11 = #u11 m
        val det = IntInf.- (IntInf.* (u00, u11), IntInf.* (u01, u10))
      in
        if det <> i1 then
          MathError.raiseError (MathError.Domain, "ModForm.slashExpansion", "matrix must lie in SL_2(Z)")
        else if IntInf.mod (u10, nInf) = i0 then
          let
            val mult = gamma0Multiplier (prec, p, m)
            val cs = ensureCoefs (f, nTerms)
            val v = Vector.tabulate (nTerms + 1, fn i =>
              ComplexBall.mul prec (mult, evalPolyAtComplex (prec, Vector.sub (cs, i), root)))
          in
            (v, Rational.zero, 1)
          end
        else
          let
            val d0 = gcdInfInt (u10, n)
            val qHall = n div d0
          in
            if gcdInt (d0, qHall) = 1 andalso (isIntegralWeight w orelse qHall mod 4 = 0) then
              (* Exact Atkin-Lehner W_q reduction *)
              let
                val m0 : Qfb.sl2 =
                  if not (isIntegralWeight w) andalso qHall < n then
                    let
                      val qInf = IntInf.fromInt qHall
                      val d0Inf = IntInf.fromInt d0
                      val {u, ...} = FactorInt.gcdExt (qInf, d0Inf)
                      val a0 = IntInf.mod (u, d0Inf)
                      val c0 = IntInf.div (IntInf.- (IntInf.* (qInf, a0), i1), d0Inf)
                    in
                      {u00 = a0, u01 = i1, u10 = IntInf.* (d0Inf, c0), u11 = qInf}
                    end
                  else
                    let
                      val {u, v, ...} = FactorInt.gcdExt (IntInf.fromInt qHall, IntInf.fromInt d0)
                    in
                      {u00 = u, u01 = IntInf.~ v, u10 = IntInf.fromInt d0, u11 = IntInf.fromInt qHall}
                    end
                val tRaw = IntInf.mod (IntInf.* (u11, invMod (u10, IntInf.fromInt qHall)),
                                       IntInf.fromInt qHall)
                val tShift = IntInf.toInt tRaw
                val m0T = sl2Mul (m0, {u00 = i1, u01 = tRaw, u10 = i0, u11 = i1})
                val gamma = sl2Mul (m, sl2Inv m0T)
                val ad as (Atkin adRec) = atkinInit (Space s, qHall)
                val wf = atkin (ad, f)
                val wRoot = canonicalFormRoot (prec, wf)
                val cs = ensureCoefs (wf, nTerms)
                val multGamma = gamma0Multiplier (prec, p, gamma)
                val signC = cocycleSign (prec, w, m, gamma, m0T)
                val chiDg =
                  if not (isIntegralWeight w) then ComplexBall.one
                  else
                    case #5 (atkinWq0 (n, qHall)) of
                      NONE => ComplexBall.one
                    | SOME dg => evalChiComplex (prec, g, chi, dg, 1)
                val qScale =
                  ComplexElem.powReal prec (ComplexBall.fromInt qHall,
                    RealBall.fromRational prec (Rational.~ (Rational./ (w, Rational.fromInt 2))))
                val sInv =
                  case #scaleInv adRec of
                    NONE => ComplexBall.one
                  | SOME z => z
                val baseFac = ComplexBall.mul prec (signC,
                                ComplexBall.mul prec (multGamma,
                                  ComplexBall.mul prec (chiDg,
                                    ComplexBall.mul prec (qScale, sInv))))
                val twoPi = RealConst.tau prec
                val vRes = Vector.tabulate (nTerms + 1, fn idx =>
                  let
                    val cIdx = evalPolyAtComplex (prec, Vector.sub (cs, idx), wRoot)
                    val ang = RealBall.mul prec (twoPi,
                                RealBall.fromRational prec (Rational.make (IntInf.fromInt (idx * tShift), IntInf.fromInt qHall)))
                    val rot = ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                  in
                    ComplexBall.mul prec (baseFac, ComplexBall.mul prec (rot, cIdx))
                  end)
              in
                (vRes, Rational.zero, qHall)
              end
            else
              (* General canonical cusp reduction + centered horocycle DFT *)
              let
                val (gamma, mCan, tShift, wC, _, cuspOpt) = cuspCanonicalDecomp (n, m)
                val alphaFrac = cuspAlpha (p, mCan, wC)
                val cVal = cuspVal (Space s, f, cuspOpt)
                val alpha =
                  if Rational.< (cVal, Rational.zero) then cVal
                  else Rational./ (alphaFrac, Rational.fromInt wC)
                val alphaW = Rational.* (alpha, Rational.fromInt wC)
                val wp = Int.max (128, prec + 48)
                val lPts = Int.max (32, 2 * nTerms + 16)
                val dCan = #u10 mCan
                val eCan = #u11 mCan
                val aCanB = ComplexBall.fromIntInf (#u00 mCan)
                val bCanB = ComplexBall.fromIntInf (#u01 mCan)
                val dCanB = ComplexBall.fromIntInf dCan
                val eCanB = ComplexBall.fromIntInf eCan
                val yHor = Real.min (1.0, 0.25 * Real.fromInt wC)
                val bitsLoss = Real.ceil (9.07 * yHor * Real.fromInt nTerms / Real.fromInt wC)
                val wp = Int.max (128, prec + 48 + bitsLoss)
                val wRat = RealBall.fromRational wp w
                val twoPi = RealConst.tau wp
                val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall twoPi)
                val yRat = Rational.make (IntInf.fromInt (Real.round (yHor * 1000.0)), IntInf.fromInt 1000)
                val yBall = RealBall.fromRational wp yRat
                val centerX = Rational.make (IntInf.~ eCan, dCan)
                val wCRat = Rational.fromInt wC
                val samples = Vector.tabulate (lPts, fn j =>
                  let
                    val uFrac = Rational.- (Rational.make (IntInf.fromInt j, IntInf.fromInt lPts),
                                            Rational.make (i1, i2))
                    val xRat = Rational.+ (centerX, Rational.* (wCRat, uFrac))
                    val tauJ = ComplexBall.rect (RealBall.fromRational wp xRat, yBall)
                    val den = ComplexBall.add wp (ComplexBall.mul wp (dCanB, tauJ), eCanB)
                    val mTau = ComplexBall.divide wp (ComplexBall.add wp (ComplexBall.mul wp (aCanB, tauJ), bCanB), den)
                    val logQ = RealBall.mul wp (twoPi, ComplexBall.im mTau)
                    val nT =
                      case RealBall.ceil (RealBall.divide wp (RealBall.fromInt 96, logQ)) of
                        SOME tv => clampInfToInt (60, 1200, tv)
                      | NONE => 300
                    val fVal = evalFormUpperHalf (wp, f, root, mTau, nT)
                    val jPow = ComplexElem.powReal wp (den, wRat)
                    val slashVal = ComplexBall.divide wp (fVal, jPow)
                    val phaseQ = ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.neg twoPiI,
                                   ComplexBall.mul wp (ComplexBall.fromRational wp alpha, tauJ)))
                  in
                    ComplexBall.mul wp (slashVal, phaseQ)
                  end)
                val multGamma = gamma0Multiplier (wp, p, gamma)
                val signC = cocycleSign (wp, w, m, gamma, sl2Mul (mCan, {u00 = i1, u01 = IntInf.fromInt tShift, u10 = i0, u11 = i1}))
                val gFac = ComplexBall.mul wp (signC, multGamma)
                val lInv = ComplexBall.divide wp (ComplexBall.one, ComplexBall.fromInt lPts)
                val zetaNegTable = Vector.tabulate (lPts, fn k =>
                  if k = 0 then ComplexBall.one
                  else
                    let
                      val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.make (IntInf.fromInt (~ k), IntInf.fromInt lPts)))
                    in
                      ComplexElem.exp wp (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                    end)
                val tau0OverW = ComplexBall.rect (
                                  RealBall.fromRational wp (Rational.- (Rational./ (centerX, wCRat), Rational.make (i1, i2))),
                                  RealBall.divide wp (yBall, RealBall.fromInt wC))
                val vRes = Vector.tabulate (nTerms + 1, fn idx =>
                  let
                    val idxRat = Rational.fromInt idx
                    val idxBase =
                      if idx = 0 then ComplexBall.one
                      else ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.neg twoPiI,
                             ComplexBall.mul wp (ComplexBall.fromRational wp idxRat, tau0OverW)))
                    val sumJ =
                      let
                        fun accLoop (j, acc) =
                          if j >= lPts then acc
                          else
                            let
                              val zPow = Vector.sub (zetaNegTable, (idx * j) mod lPts)
                              val term = ComplexBall.mul wp (Vector.sub (samples, j), zPow)
                            in
                              accLoop (j + 1, ComplexBall.add wp (acc, term))
                            end
                      in
                        ComplexBall.mul wp (idxBase, accLoop (0, ComplexBall.zero))
                      end
                    val vCan = ComplexBall.mul wp (lInv, sumJ)
                    val tPhase =
                      if tShift = 0 then ComplexBall.one
                      else
                        let
                          val rotRat = Rational.* (Rational.+ (idxRat, alphaW),
                                                   Rational.make (IntInf.fromInt tShift, IntInf.fromInt wC))
                          val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp rotRat)
                        in
                          ComplexElem.exp wp (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                        end
                  in
                    ComplexBall.mul prec (gFac, ComplexBall.mul wp (tPhase, vCan))
                  end)
              in
                (vRes, alpha, wC)
              end
          end
      end

  fun slashExpansion (sp : space, f : form, m : Qfb.sl2, nTerms : int) : ComplexBall.t vector =
    let val (v, _, _) = slashExpansionInternal (128, sp, f, m, nTerms)
    in v end

  (* Reduce tau in H via M in SL_2(Z) so tau' = M^{-1}.tau lies near SL_2(Z) fundamental domain *)
  fun reduceToFundDomain (prec : int, tau : ComplexBall.t) : Qfb.sl2 * ComplexBall.t =
    let
      val halfB = RealBall.fromRational prec (Rational.make (i1, i2))
      fun step (m : Qfb.sl2, z : ComplexBall.t, iter : int) =
        if iter >= 200 then (m, z)
        else
          let
            val tInf =
              case RealBall.floor (RealBall.add prec (ComplexBall.re z, halfB)) of
                SOME v => v
              | NONE => i0
            val z1 =
              if tInf = i0 then z
              else ComplexBall.sub prec (z, ComplexBall.fromIntInf tInf)
            val m1 =
              if tInf = i0 then m
              else sl2Mul (m, {u00 = i1, u01 = tInf, u10 = i0, u11 = i1})
            val xR = RealBall.toReal (ComplexBall.re z1)
            val yR = RealBall.toReal (ComplexBall.im z1)
            val n2 = xR * xR + yR * yR
          in
            if n2 < 0.999999 then
              let
                val z2 = ComplexBall.divide prec (ComplexBall.neg ComplexBall.one, z1)
                val m2 = sl2Mul (m1, {u00 = i0, u01 = IntInf.~ i1, u10 = i1, u11 = i0})
              in
                step (m2, z2, iter + 1)
              end
            else (m1, z1)
          end
    in
      step (sl2IdMat, tau, 0)
    end

  fun eval (prec : int) (Space s, f : form, tau : ComplexBall.t) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.eval", "precision must be >= 1")
    else
    let
      val p = #params s
      val w = #weight p
      val imTau = ComplexBall.im tau
    in
      if not (ComplexBall.isFinite tau) orelse not (RealBall.provablyGt (imTau, RealBall.zero)) then
        MathError.raiseError (MathError.Domain, "ModForm.eval", "tau must lie in the upper half-plane")
      else
        let
          val imR = RealBall.toReal imTau
          val twoPi = RealConst.tau prec
        in
          if imR >= 0.35 then
            let
              val root = canonicalFormRoot (prec, f)
              val logQ = RealBall.mul prec (twoPi, imTau)
              val nTerms = termsForDecay (prec, w, 0, logQ, 30, 2000)
            in
              evalFormUpperHalf (prec, f, root, tau, nTerms)
            end
          else
            let
              val wp = prec + 32
              val twoPiW = RealConst.tau wp
              val twoPiIW = ComplexBall.mulI (ComplexBall.fromRealBall twoPiW)
              val (m, tauP) = reduceToFundDomain (wp, tau)
              val imP = ComplexBall.im tauP
              val nLvl = #level p
              val wGuess = cuspWidthFromC (#u10 m, nLvl)
              val logQw = RealBall.divide wp (RealBall.mul wp (twoPiW, imP), RealBall.fromInt wGuess)
              val nTerms = termsForDecay (wp, w, 0, logQw, 24, 1200)
              val (vExp, alpha, wC) = slashExpansionInternal (wp, Space s, f, m, nTerms)
              val qw = ComplexElem.exp wp (ComplexBall.divide wp (ComplexBall.mul wp (twoPiIW, tauP),
                                                                ComplexBall.fromInt wC))
              val qAlpha =
                if Rational.isZero alpha then ComplexBall.one
                else ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.mul wp (twoPiIW, ComplexBall.fromRational wp alpha), tauP))
              fun horner (i, acc) =
                if i < 0 then acc
                else horner (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, qw), Vector.sub (vExp, i)))
              val slashVal = ComplexBall.mul wp (qAlpha, horner (Vector.length vExp - 1, ComplexBall.zero))
              val den = ComplexBall.add wp (ComplexBall.mul wp (ComplexBall.fromIntInf (#u10 m), tauP),
                                          ComplexBall.fromIntInf (#u11 m))
              val jPow = ComplexElem.powReal wp (den, RealBall.fromRational wp w)
            in
              ComplexBall.mul prec (jPow, slashVal)
            end
        end
    end

  fun taylor (prec : int) (f : form, tau0 : ComplexBall.t, order : int) : ComplexBall.t vector =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.taylor", "precision must be >= 1")
    else if order < 0 then
      MathError.raiseError (MathError.Domain, "ModForm.taylor", "order must be >= 0")
    else if not (ComplexBall.isFinite tau0) orelse not (RealBall.provablyGt (ComplexBall.im tau0, RealBall.zero)) then
      MathError.raiseError (MathError.Domain, "ModForm.taylor", "tau0 must lie in the upper half-plane")
    else
      let
        val (p, _) = params f
        val twoPi = RealConst.tau prec
        val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall twoPi)
        val imR = RealBall.toReal (ComplexBall.im tau0)
      in
        if imR >= 0.25 then
          let
            val root = canonicalFormRoot (prec, f)
            val q0 = ComplexElem.exp prec (ComplexBall.mul prec (twoPiI, tau0))
            val logQ = RealBall.mul prec (twoPi, ComplexBall.im tau0)
            val nTerms = termsForDecay (prec, #weight p, order, logQ, 40, 2000)
            val cs = ensureCoefs (f, nTerms)
            val cVals = Vector.tabulate (nTerms + 1, fn m =>
              evalPolyAtComplex (prec, Vector.sub (cs, m), root))
            val qPows =
              let
                val arr = Array.array (nTerms + 1, ComplexBall.one)
                fun fill i =
                  if i > nTerms then ()
                  else (Array.update (arr, i, ComplexBall.mul prec (Array.sub (arr, i - 1), q0)); fill (i + 1))
              in
                if nTerms >= 1 then fill 1 else ();
                Array.vector arr
              end
          in
            Vector.tabulate (order + 1, fn n =>
              let
                val scale =
                  if n = 0 then ComplexBall.one
                  else
                    let
                      fun goFac (j, acc) =
                        if j > n then acc
                        else goFac (j + 1, ComplexBall.divide prec (ComplexBall.mul prec (acc, twoPiI), ComplexBall.fromInt j))
                    in
                      goFac (1, ComplexBall.one)
                    end
                fun sumM (m, acc) =
                  if m > nTerms then acc
                  else
                    let
                      val mPow = ComplexBall.powInt prec (ComplexBall.fromInt m, IntInf.fromInt n)
                      val term = ComplexBall.mul prec (Vector.sub (cVals, m),
                                   ComplexBall.mul prec (mPow, Vector.sub (qPows, m)))
                    in
                      sumM (m + 1, ComplexBall.add prec (acc, term))
                    end
                val raw = if n = 0 then ComplexBall.add prec (Vector.sub (cVals, 0), sumM (1, ComplexBall.zero))
                          else sumM (1, ComplexBall.zero)
              in
                ComplexBall.mul prec (scale, raw)
              end)
          end
        else
          (* Reduce via SL_2(Z) + BallSeries composition *)
          let
            val wp = prec + 32
            val sp = buildSpace (p, FullSpace)
            val (m, tauP) = reduceToFundDomain (wp, tau0)
            val mInv = sl2Inv m
            val nJet = order + 1
            val tau0Jet = BallSeries.complexFromList [tau0, ComplexBall.one]
            val numJet = BallSeries.complexAdd wp (BallSeries.complexScale wp (ComplexBall.fromIntInf (#u00 mInv), tau0Jet),
                                                   BallSeries.complexConst (ComplexBall.fromIntInf (#u01 mInv)))
            val denJet = BallSeries.complexAdd wp (BallSeries.complexScale wp (ComplexBall.fromIntInf (#u10 mInv), tau0Jet),
                                                   BallSeries.complexConst (ComplexBall.fromIntInf (#u11 mInv)))
            val zJet = BallSeries.complexDivide wp (nJet, numJet, denJet)
            val dzJet = BallSeries.complexSub wp (zJet, BallSeries.complexConst tauP)
            val twoPiI_w = ComplexBall.mulI (ComplexBall.fromRealBall (RealConst.tau wp))
            val nLvl = #level p
            val wGuess = cuspWidthFromC (#u10 m, nLvl)
            val logQw = RealBall.divide wp (RealBall.mul wp (RealConst.tau wp, ComplexBall.im tauP), RealBall.fromInt wGuess)
            val nTerms = termsForDecay (wp, #weight p, order, logQw, 30, 1000)
            val (vExp, alpha, wC) = slashExpansionInternal (wp, sp, f, m, nTerms)
            val qw0 = ComplexElem.exp wp (ComplexBall.divide wp (ComplexBall.mul wp (twoPiI_w, tauP), ComplexBall.fromInt wC))
            val qwArg = BallSeries.complexScale wp (ComplexBall.divide wp (twoPiI_w, ComplexBall.fromInt wC), dzJet)
            val qwJet = BallSeries.complexScale wp (qw0, BallSeries.complexExp wp (nJet, qwArg))
            val qAlphaJet =
              if Rational.isZero alpha then BallSeries.complexConst ComplexBall.one
              else
                let
                  val qa0 = ComplexElem.exp wp (ComplexBall.mul wp (ComplexBall.mul wp (twoPiI_w, ComplexBall.fromRational wp alpha), tauP))
                  val qaArg = BallSeries.complexScale wp (ComplexBall.mul wp (twoPiI_w, ComplexBall.fromRational wp alpha), dzJet)
                in
                  BallSeries.complexScale wp (qa0, BallSeries.complexExp wp (nJet, qaArg))
                end
            fun evalQSeries (i, acc) =
              if i < 0 then acc
              else
                let
                  val p1 = BallSeries.complexMul wp (nJet, acc, qwJet)
                  val p2 = BallSeries.complexAdd wp (p1, BallSeries.complexConst (Vector.sub (vExp, i)))
                in
                  evalQSeries (i - 1, p2)
                end
            val slashJet = BallSeries.complexMul wp (nJet, qAlphaJet, evalQSeries (Vector.length vExp - 1, BallSeries.complexZero))
            val jDenJet = BallSeries.complexAdd wp (BallSeries.complexScale wp (ComplexBall.fromIntInf (#u10 m), zJet),
                                                    BallSeries.complexConst (ComplexBall.fromIntInf (#u11 m)))
            (* Compute jDenJet^w via exp(w * ln(jDenJet / jDen0)) * jDen0^w *)
            val jDen0 = BallSeries.complexCoeff (jDenJet, 0)
            val jPow0 = ComplexElem.powReal wp (jDen0, RealBall.fromRational wp (#weight p))
            val normDen = BallSeries.complexScale wp (ComplexBall.divide wp (ComplexBall.one, jDen0), jDenJet)
            val lnDen = BallSeries.complexLn wp (nJet, normDen)
            val wLnDen = BallSeries.complexScale wp (ComplexBall.fromRational wp (#weight p), lnDen)
            val jPowJet = BallSeries.complexScale wp (jPow0, BallSeries.complexExp wp (nJet, wLnDen))
            val finalJet = BallSeries.complexMul wp (nJet, jPowJet, slashJet)
          in
            Vector.tabulate (order + 1, fn i => BallSeries.complexCoeff (finalJet, i))
          end
      end

  (* ---- Modular symbols, period polynomials, Petersson inner product, and Manin periods ---- *)

  datatype mf_symbol_rep = MfSym of {
    space : space,
    form : form
  }

  type mf_symbol = mf_symbol_rep

  fun symbol (sp : space, f : form) : mf_symbol =
    MfSym {space = sp, form = f}

  (* Exact integral int_{w0}^{oo} ((X*c - a)*w + (X*d - b))^{k-2} (f |_k M)(w) dw *)
  fun tailPeriodPoly (prec : int, wC : int, alpha : Rational.t, vExp : ComplexBall.t vector,
                      mMat : Qfb.sl2, k : int, y0 : RealBall.t, reShift : Rational.t)
        : ComplexBall.t vector =
    let
      val degM = k - 2
      val aM = ComplexBall.fromIntInf (#u00 mMat)
      val bM = ComplexBall.fromIntInf (#u01 mMat)
      val cM = ComplexBall.fromIntInf (#u10 mMat)
      val dM = ComplexBall.fromIntInf (#u11 mMat)
      val w0 = ComplexBall.rect (RealBall.fromRational prec reShift, y0)
      val twoPi = RealConst.tau prec
      val twoPiI = ComplexBall.mulI (ComplexBall.fromRealBall twoPi)
      val wCRat = Rational.fromInt wC
      val alphaW = Rational.* (alpha, wCRat)
      val wCBall = ComplexBall.fromInt wC
      (* Poly in w of ((c*w + d)*X - (a*w + b))^{degM} = sum_{r=0}^{degM} X^r * p_r(w) *)
      (* p(X, w) = (cM*X - aM)*w + (dM*X - bM) = L1(X)*w + L0(X) *)
      fun polyPowerCoeffs () : ComplexBall.t vector vector =
        let
          (* coeff (r, j) of X^r * w^j *)
          val arr = Array.tabulate (degM + 1, fn _ => Array.array (degM + 1, ComplexBall.zero))
          val _ = Array.update (Array.sub (arr, 0), 0, ComplexBall.one)
          fun step deg =
            if deg >= degM then ()
            else
              let
                val nextArr = Array.tabulate (degM + 1, fn _ => Array.array (degM + 1, ComplexBall.zero))
                fun loopR r =
                  if r > deg then ()
                  else
                    let
                      fun loopJ j =
                        if j > deg then ()
                        else
                          let
                            val cur = Array.sub (Array.sub (arr, r), j)
                          in
                            if ComplexBall.containsZero cur then ()
                            else
                              let
                                fun addTo (rr, jj, mult) =
                                  let
                                    val row = Array.sub (nextArr, rr)
                                  in
                                    Array.update (row, jj, ComplexBall.add prec (Array.sub (row, jj), ComplexBall.mul prec (cur, mult)))
                                  end
                              in
                                addTo (r + 1, j + 1, cM);
                                addTo (r, j + 1, ComplexBall.neg aM);
                                addTo (r + 1, j, dM);
                                addTo (r, j, ComplexBall.neg bM)
                              end;
                            loopJ (j + 1)
                          end
                    in
                      loopJ 0;
                      loopR (r + 1)
                    end
              in
                loopR 0;
                Array.copy {src = nextArr, dst = arr, di = 0};
                step (deg + 1)
              end
        in
          step 0;
          Vector.tabulate (degM + 1, fn r =>
            Vector.tabulate (degM + 1, fn j => Array.sub (Array.sub (arr, r), j)))
        end
      val cMat = polyPowerCoeffs ()
      (* w0 powers *)
      val w0Pows =
        let
          val arr = Array.array (degM + 1, ComplexBall.one)
          fun fill j =
            if j > degM then ()
            else (Array.update (arr, j, ComplexBall.mul prec (Array.sub (arr, j - 1), w0)); fill (j + 1))
        in
          if degM >= 1 then fill 1 else ();
          Array.vector arr
        end
      (* Exact factorial ratios falling(j, s) *)
      val res = Array.array (degM + 1, ComplexBall.zero)
      val nExpLen = Vector.length vExp
      val localDecay = RealBall.divide prec (RealBall.mul prec (twoPi, y0), RealBall.fromInt wC)
      val bitsTarget = Real.fromInt (prec + 24) * 0.6931471805599453
      val nTerms =
        case RealBall.ceil (RealBall.divide prec (RealBall.fromInt (Real.ceil bitsTarget), localDecay)) of
          SOME tv => clampInfToInt (12, nExpLen, tv)
        | NONE => nExpLen
      val baseRate = ComplexBall.divide prec (twoPiI, wCBall)
      val negBaseInv = ComplexBall.divide prec (ComplexBall.neg ComplexBall.one, baseRate)
      val qStep = ComplexElem.exp prec (ComplexBall.mul prec (baseRate, w0))
      val qInit =
        if Rational.isZero alphaW then ComplexBall.one
        else ComplexElem.exp prec (ComplexBall.mul prec (baseRate, ComplexBall.mul prec (ComplexBall.fromRational prec alphaW, w0)))
      fun addTerm (mIdx, qExpCur) =
        if mIdx >= nTerms then ()
        else
          let
            val nu = Rational.+ (Rational.fromInt mIdx, alphaW)
            val coefM = Vector.sub (vExp, mIdx)
            val qExpUse =
              if mIdx > 0 andalso mIdx mod 64 = 0 then
                ComplexElem.exp prec (ComplexBall.mul prec (baseRate,
                  ComplexBall.mul prec (ComplexBall.fromRational prec nu, w0)))
              else qExpCur
            val qNext = ComplexBall.mul prec (qExpUse, qStep)
          in
            if Rational.isZero nu orelse ComplexBall.containsZero coefM then addTerm (mIdx + 1, qNext)
            else
              let
                val invNuBall = RealBall.fromRational prec (Rational.inv nu)
                val rInv = ComplexBall.scale prec (invNuBall, negBaseInv)
                val cTerm = ComplexBall.mul prec (coefM, qExpUse)
              in
                if degM = 0 then
                  let
                    val term0 = ComplexBall.mul prec (cTerm, rInv)
                  in
                    Array.update (res, 0, ComplexBall.add prec (Array.sub (res, 0), term0))
                  end
                else
                  let
                    val rateInvPows =
                      let
                        val arr = Array.array (degM + 2, ComplexBall.one)
                        fun fill j =
                          if j > degM + 1 then ()
                          else (Array.update (arr, j, ComplexBall.mul prec (Array.sub (arr, j - 1), rInv)); fill (j + 1))
                      in
                        fill 1;
                        Array.vector arr
                      end
                    (* int_{w0}^{oo} w^j e^{-rate w} dw = e^{-rate w0} * sum_{s=0}^j (j!/(j-s)!) w0^{j-s} / rate^{s+1} *)
                    val wInt = Vector.tabulate (degM + 1, fn j =>
                      let
                        fun sumS (s, fall, acc) =
                          if s > j then acc
                          else
                            let
                              val t = ComplexBall.mul prec (fall,
                                        ComplexBall.mul prec (Vector.sub (w0Pows, j - s), Vector.sub (rateInvPows, s + 1)))
                              val nextFall = ComplexBall.mul prec (fall, ComplexBall.fromInt (j - s))
                            in
                              sumS (s + 1, nextFall, ComplexBall.add prec (acc, t))
                            end
                      in
                        sumS (0, ComplexBall.one, ComplexBall.zero)
                      end)
                    fun accR r =
                      if r > degM then ()
                      else
                        let
                          val row = Vector.sub (cMat, r)
                          fun sumJ (j, acc) =
                            if j > degM then acc
                            else sumJ (j + 1, ComplexBall.add prec (acc, ComplexBall.mul prec (Vector.sub (row, j), Vector.sub (wInt, j))))
                          val valR = ComplexBall.mul prec (cTerm, sumJ (0, ComplexBall.zero))
                        in
                          Array.update (res, r, ComplexBall.add prec (Array.sub (res, r), valR));
                          accR (r + 1)
                        end
                  in
                    accR 0
                  end;
                addTerm (mIdx + 1, qNext)
              end
          end
    in
      addTerm (0, qInit);
      Array.vector res
    end

  (* Period polynomial int_{M(0)}^{M(oo)} (X - tau)^{k-2} f(tau) dtau using balanced cusp expansions *)
  fun unimodularPeriodPoly (prec : int, sp : space, f : form, mMat : Qfb.sl2) : ComplexBall.t vector =
    let
      val Space s = sp
      val p = #params s
      val w = #weight p
    in
      if not (isIntegralWeight w) orelse Rational.< (w, Rational.fromInt 2) then
        MathError.raiseError (MathError.Unsupported, "ModForm.periodPol",
          "period polynomials require integral weight k >= 2")
      else
        let
          val k = IntInf.toInt (Rational.num w)
          val mS = sl2Mul (mMat, {u00 = i0, u01 = IntInf.~ i1, u10 = i1, u11 = i0})
          val n = #level p
          val wM = cuspWidthFromC (#u10 mMat, n)
          val wS = cuspWidthFromC (#u10 mS, n)
          (* Balance at y0 = sqrt(wM / wS) so decay rate on both sides is 2*pi / sqrt(wM*wS) *)
          val y0 = RealBall.sqrt prec (RealBall.fromRational prec (Rational.make (IntInf.fromInt wM, IntInf.fromInt wS)))
          val y0Inv = RealBall.divide prec (RealBall.one, y0)
          val twoPi = RealConst.tau prec
          val decay = RealBall.divide prec (twoPi, RealBall.sqrt prec (RealBall.fromIntInf (IntInf.* (IntInf.fromInt wM, IntInf.fromInt wS))))
          val bitsNeed = Real.fromInt (prec + 32) * 0.6931471805599453
          val nTerms =
            case RealBall.ceil (RealBall.divide prec (RealBall.fromInt (Real.ceil bitsNeed), decay)) of
              SOME tv => clampInfToInt (36, 1200, tv)
            | NONE => 160
          val (vM, alphaM, wCM) = slashExpansionInternal (prec, sp, f, mMat, nTerms)
          val (vS, alphaS, wCS) = slashExpansionInternal (prec, sp, f, mS, nTerms)
          val pUp = tailPeriodPoly (prec, wCM, alphaM, vM, mMat, k, y0, Rational.zero)
          val pDown = tailPeriodPoly (prec, wCS, alphaS, vS, mS, k, y0Inv, Rational.zero)
        in
          Vector.tabulate (k - 1, fn r =>
            ComplexBall.sub prec (Vector.sub (pUp, r), Vector.sub (pDown, r)))
        end
    end

  fun periodPol (prec : int) (MfSym {space, form}, parityOpt : int option) : ComplexBall.t PolyCtx.poly =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.periodPol", "precision must be >= 1")
    else
    let
      val Space s = space
      val p = #params s
      val w = #weight p
    in
      if not (isIntegralWeight w) orelse Rational.< (w, Rational.fromInt 2) then
        MathError.raiseError (MathError.Unsupported, "ModForm.periodPol",
          "period polynomials require integral weight k >= 2")
      else
        let
          val idM : Qfb.sl2 = sl2IdMat
          val vec = unimodularPeriodPoly (prec, space, form, idM)
          val deg = Vector.length vec - 1
          val filt =
            case parityOpt of
              NONE => vec
            | SOME 0 => vec
            | SOME 1 => Vector.tabulate (deg + 1, fn i => if i mod 2 = 0 then Vector.sub (vec, i) else ComplexBall.zero)
            | SOME ~1 => Vector.tabulate (deg + 1, fn i => if i mod 2 = 1 then Vector.sub (vec, i) else ComplexBall.zero)
            | SOME _ => MathError.raiseError (MathError.Domain, "ModForm.periodPol", "parity must be NONE, 0, 1, or ~1")
          fun trim len =
            if len <= 0 then Vector.fromList []
            else if ComplexBall.containsZero (Vector.sub (filt, len - 1)) andalso
                    Real.abs (RealBall.toReal (ComplexBall.re (Vector.sub (filt, len - 1)))) +
                    Real.abs (RealBall.toReal (ComplexBall.im (Vector.sub (filt, len - 1)))) <= 1.0e~18
            then trim (len - 1)
            else Vector.tabulate (len, fn i => Vector.sub (filt, i))
        in
          trim (Vector.length filt)
        end
    end

  fun periodPolBasis (weight : int, parityOpt : int option) : RatPoly.t list =
    if weight < 2 orelse weight mod 2 <> 0 then
      MathError.raiseError (MathError.Domain, "ModForm.periodPolBasis",
        "weight must be an even integer >= 2")
    else if weight < 6 then []
    else
      let
        val m = weight - 2
        val dimV = m + 1
        (* Matrix of (P | (1 + S)) and (P | (1 + U + U^2)) on basis X^0 .. X^m *)
        (* For M = [[a,b],[c,d]], ((X^j) | M)(X) = (aX + b)^j * (cX + d)^{m - j} *)
        fun actPolyMat (a : int, b : int, c : int, d : int) : RatMat.t =
          let
            val aR = Rational.fromInt a
            val bR = Rational.fromInt b
            val cR = Rational.fromInt c
            val dR = Rational.fromInt d
            val f1 = RatPoly.fromCoeffs (Vector.fromList [bR, aR])
            val f2 = RatPoly.fromCoeffs (Vector.fromList [dR, cR])
            val cols = List.tabulate (dimV, fn j =>
              let
                val poly = RatPoly.mul (RatPoly.pow (f1, j), RatPoly.pow (f2, m - j))
              in
                Vector.tabulate (dimV, fn i => RatPoly.coeff (poly, i))
              end)
          in
            ratMatFromColVecs (cols, dimV)
          end
        val idMat = RatMat.identity dimV
        val sMat = actPolyMat (0, ~1, 1, 0)
        val uMat = actPolyMat (0, ~1, 1, ~1)
        val u2Mat = actPolyMat (~1, 1, ~1, 0)
        val eq1 = RatMat.add (idMat, sMat)
        val eq2 = RatMat.add (idMat, RatMat.add (uMat, u2Mat))
        val parRows =
          case parityOpt of
            NONE => []
          | SOME 0 => []
          | SOME 1 => List.mapPartial (fn i =>
              if i mod 2 = 1 then SOME (Vector.tabulate (dimV, fn j => if j = i then Rational.one else Rational.zero))
              else NONE) (List.tabulate (dimV, fn i => i))
          | SOME ~1 => List.mapPartial (fn i =>
              if i mod 2 = 0 then SOME (Vector.tabulate (dimV, fn j => if j = i then Rational.one else Rational.zero))
              else NONE) (List.tabulate (dimV, fn i => i))
          | SOME _ => MathError.raiseError (MathError.Domain, "ModForm.periodPolBasis", "parity must be NONE, 0, 1, or ~1")
        val allRows =
          List.tabulate (dimV, fn r => Vector.tabulate (dimV, fn c => RatMat.sub (eq1, r, c))) @
          List.tabulate (dimV, fn r => Vector.tabulate (dimV, fn c => RatMat.sub (eq2, r, c))) @
          parRows
        val sysMat = RatMat.fromRows (Vector.fromList allRows)
        val kerMat = RatMat.rightKer sysMat
        val nCols = RatMat.cols kerMat
      in
        List.tabulate (nCols, fn c =>
          let
            val rp = RatPoly.fromCoeffs (Vector.tabulate (dimV, fn r => RatMat.sub (kerMat, r, c)))
            val (ip, _) = RatPoly.clearDenom rp
          in
            RatPoly.fromIntPoly (IntPoly.primitivePart ip)
          end)
      end

  (* Continued-fraction / unimodular chain from c1 to c2 *)
  fun cuspGeodesicMatrices (c1 : Rational.t option, c2 : Rational.t option) : (int * Qfb.sl2) list =
    let
      fun toOoChain (rOpt : Rational.t option) : (IntInf.int * IntInf.int) list =
        case rOpt of
          NONE => [(i1, i0)]
        | SOME r =>
            let
              fun cfStep (p, q, acc) =
                if q = i0 then List.rev ((p, q) :: acc)
                else if q = i1 then List.rev ((i1, i0) :: (p, q) :: acc)
                else
                  let
                    val a = IntInf.div (p, q)
                    val rem = IntInf.- (p, IntInf.* (a, q))
                  in
                    if rem = i0 then List.rev ((i1, i0) :: (p, q) :: acc)
                    else
                      let
                        (* Extended step to keep intermediate fraction closer *)
                        val {u, v, ...} = FactorInt.gcdExt (p, q)
                        val pNext = IntInf.~ v
                        val qNext = u
                      in
                        (* Ensure qNext >= 0 and step det = +-1 *)
                        if qNext < i0 then cfStep (IntInf.~ pNext, IntInf.~ qNext, (p, q) :: acc)
                        else cfStep (pNext, qNext, (p, q) :: acc)
                      end
                  end
            in
              cfStep (Rational.num r, Rational.den r, [])
            end
      val ch1 = toOoChain c1
      val ch2 = List.rev (toOoChain c2)
      val fullPts =
        case (ch1, ch2) of
          ([], _) => ch2
        | (_, []) => ch1
        | _ => ch1 @ List.tl ch2
      fun steps ([], acc) = List.rev acc
        | steps ([_], acc) = List.rev acc
        | steps ((p1, q1) :: (p2, q2) :: rest, acc) =
            if p1 = p2 andalso q1 = q2 then steps ((p2, q2) :: rest, acc)
            else
              let
                val det = IntInf.- (IntInf.* (p2, q1), IntInf.* (q2, p1))
              in
                if det = i1 then
                  steps ((p2, q2) :: rest,
                         (1, {u00 = p2, u01 = p1, u10 = q2, u11 = q1}) :: acc)
                else
                  steps ((p2, q2) :: rest,
                         (~1, {u00 = p1, u01 = p2, u10 = q1, u11 = q2}) :: acc)
              end
    in
      steps (fullPts, [])
    end

  fun symbolEval (prec : int) (MfSym {space, form}, c1 : Rational.t option, c2 : Rational.t option) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.symbolEval", "precision must be >= 1")
    else
    let
      val Space s = space
      val w = #weight (#params s)
    in
      if not (isIntegralWeight w) orelse Rational.< (w, Rational.fromInt 2) then
        MathError.raiseError (MathError.Unsupported, "ModForm.symbolEval",
          "modular symbols require integral weight k >= 2")
      else if c1 = c2 then ComplexBall.zero
      else
        let
          val k = IntInf.toInt (Rational.num w)
          val arcs = cuspGeodesicMatrices (c1, c2)
        in
          List.foldl (fn ((sgn, mMat), acc) =>
            let
              val polyVec = unimodularPeriodPoly (prec, space, form, mMat)
              val term = Vector.sub (polyVec, k - 2)
              val signed = if sgn >= 0 then term else ComplexBall.neg term
            in
              ComplexBall.add prec (acc, signed)
            end) ComplexBall.zero arcs
        end
    end

  (* Precompute all canonical cusp expansions for fast coset evaluation / Petersson *)
  fun precomputeCuspData (prec : int, sp : space, f : form, nTerms : int) =
    let
      val Space s = sp
      val p = #params s
      val n = #level p
      val cs = cusps n
      val arr = Array.fromList (List.map (fn cOpt =>
        let
          val mCan : Qfb.sl2 =
            case cOpt of
              NONE => sl2IdMat
            | SOME r =>
                let
                  val aC = Rational.num r
                  val dC = Rational.den r
                  val {u = e0, v = bNeg, ...} = FactorInt.gcdExt (aC, dC)
                  val eShift = IntInf.div (e0, dC)
                  val eC = IntInf.- (e0, IntInf.* (eShift, dC))
                  val bC = IntInf.- (IntInf.~ bNeg, IntInf.* (eShift, aC))
                in
                  {u00 = aC, u01 = bC, u10 = dC, u11 = eC}
                end
          val (vExp, alpha, wC) = slashExpansionInternal (prec, sp, f, mCan, nTerms)
        in
          (cOpt, mCan, vExp, alpha, wC)
        end) cs)
    in
      Array.vector arr
    end

  fun cosetExpansionFromCusps (prec : int, sp : space, m : Qfb.sl2, cuspData)
        : ComplexBall.t vector * Rational.t * int =
    let
      val Space s = sp
      val p = #params s
      val n = #level p
      val w = #weight p
      val (gamma, mCan, tShift, wC, _, cuspOpt) = cuspCanonicalDecomp (n, m)
      val multGamma = gamma0Multiplier (prec, p, gamma)
      val signC = cocycleSign (prec, w, m, gamma, sl2Mul (mCan, {u00 = i1, u01 = IntInf.fromInt tShift, u10 = i0, u11 = i1}))
      val fac = ComplexBall.mul prec (signC, multGamma)
      fun findEntry idx =
        if idx >= Vector.length cuspData then Vector.sub (cuspData, 0)
        else
          let val e = Vector.sub (cuspData, idx)
          in if #1 e = cuspOpt then e else findEntry (idx + 1) end
      val (_, _, vCan, alpha, wCan) = findEntry 0
      val alphaW = Rational.* (alpha, Rational.fromInt wCan)
      val twoPi = RealConst.tau prec
      val vRes =
        if tShift = 0 then
          Vector.map (fn x => ComplexBall.mul prec (fac, x)) vCan
        else
          let
            val alphaRot =
              if Rational.isZero alphaW then ComplexBall.one
              else
                let
                  val angA = RealBall.mul prec (twoPi,
                               RealBall.fromRational prec (Rational.* (alphaW, Rational.make (IntInf.fromInt tShift, IntInf.fromInt wCan))))
                in
                  ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall angA))
                end
            val baseFac = ComplexBall.mul prec (fac, alphaRot)
            val len = Vector.length vCan
            val rLen = Int.min (wCan, len)
            val rotTable = Vector.tabulate (rLen, fn r =>
              let
                val tMod = (r * tShift) mod wCan
              in
                if tMod = 0 then baseFac
                else
                  let
                    val ang = RealBall.mul prec (twoPi,
                                RealBall.fromRational prec (Rational.make (IntInf.fromInt tMod, IntInf.fromInt wCan)))
                    val rot = ComplexElem.exp prec (ComplexBall.mulI (ComplexBall.fromRealBall ang))
                  in
                    ComplexBall.mul prec (baseFac, rot)
                  end
              end)
          in
            if wCan = 1 then
              let val f0 = Vector.sub (rotTable, 0)
              in Vector.map (fn x => ComplexBall.mul prec (f0, x)) vCan end
            else
              Vector.tabulate (len, fn j =>
                ComplexBall.mul prec (Vector.sub (rotTable, j mod wCan), Vector.sub (vCan, j)))
          end
    in
      (vRes, alpha, wCan)
    end

  fun cosetCuspMeta (prec : int, sp : space, m : Qfb.sl2, cuspData) =
    let
      val Space s = sp
      val p = #params s
      val n = #level p
      val w = #weight p
      val (gamma, mCan, tShift, _, _, cuspOpt) = cuspCanonicalDecomp (n, m)
      val multGamma = gamma0Multiplier (prec, p, gamma)
      val signC = cocycleSign (prec, w, m, gamma, sl2Mul (mCan, {u00 = i1, u01 = IntInf.fromInt tShift, u10 = i0, u11 = i1}))
      val fac = ComplexBall.mul prec (signC, multGamma)
      fun findEntry idx =
        if idx >= Vector.length cuspData then (0, Vector.sub (cuspData, 0))
        else
          let val e = Vector.sub (cuspData, idx)
          in if #1 e = cuspOpt then (idx, e) else findEntry (idx + 1) end
      val (cIdx, (_, _, vCan, alpha, wCan)) = findEntry 0
    in
      (cIdx, fac, tShift, vCan, alpha, wCan)
    end

  (* n-point Gauss-Legendre nodes and weights on [-1, 1] via Newton-Raphson *)
  fun gaussLegendreNodes (prec : int, nPts : int) : (RealBall.t * RealBall.t) vector =
    let
      val pi = RealConst.pi prec
      val nReal = Real.fromInt nPts
      fun legendreValDeriv (x : RealBall.t) : RealBall.t * RealBall.t =
        let
          fun loop (k, p0, p1) =
            if k >= nPts then
              let
                val num = RealBall.mul prec (RealBall.fromInt nPts,
                            RealBall.sub prec (RealBall.mul prec (x, p1), p0))
                val den = RealBall.sub prec (RealBall.mul prec (x, x), RealBall.one)
              in
                (p1, RealBall.divide prec (num, den))
              end
            else
              let
                val c1 = RealBall.fromInt (2 * k + 1)
                val c2 = RealBall.fromInt k
                val den = RealBall.fromInt (k + 1)
                val p2 = RealBall.divide prec (
                           RealBall.sub prec (RealBall.mul prec (c1, RealBall.mul prec (x, p1)),
                                              RealBall.mul prec (c2, p0)),
                           den)
              in
                loop (k + 1, p1, p2)
              end
        in
          loop (1, RealBall.one, x)
        end
    in
      Vector.tabulate (nPts, fn i =>
        let
          val x0 = ~ (Math.cos (Math.pi * (Real.fromInt i + 0.75) / (nReal + 0.5)))
          val xInit = RealBall.fromRational prec (Rational.make (IntInf.fromInt (Real.round (x0 * 1.0e8)), IntInf.fromInt 100000000))
          fun newton (x, iter) =
            if iter >= 8 then x
            else
              let
                val (pv, dpv) = legendreValDeriv x
                val dx = RealBall.divide prec (pv, dpv)
                val xNext = RealBall.fromBigFloat (RealBall.mid (RealBall.sub prec (x, dx)))
              in
                if Real.abs (RealBall.toReal dx) < 1.0e~20 then xNext
                else newton (xNext, iter + 1)
              end
          val xi = newton (xInit, 0)
          val (_, dp) = legendreValDeriv xi
          val oneMinusX2 = RealBall.sub prec (RealBall.one, RealBall.mul prec (xi, xi))
          val wi = RealBall.divide prec (RealBall.fromInt 2,
                     RealBall.mul prec (oneMinusX2, RealBall.mul prec (dp, dp)))
        in
          (xi, wi)
        end)
    end

  fun petersson (prec : int) (MfSym {space = sp1, form = f1}, MfSym {space = sp2, form = f2}) : ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.petersson", "precision must be >= 1")
    else
    let
      val Space s1 = sp1
      val Space s2 = sp2
      val p1 = #params s1
      val p2 = #params s2
      val n = #level p1
      val w = #weight p1
    in
      if n <> #level p2 orelse w <> #weight p2 orelse not (charsEqual (#nebentypus p1, #nebentypus p2)) then
        MathError.raiseError (MathError.RingMismatch, "ModForm.petersson",
          "forms must belong to compatible spaces")
      else
        let
          val cs = cusps n
          val cv1 = List.map (fn cOpt => cuspVal (sp1, f1, cOpt)) cs
          val cv2 =
            if isEqual (f1, f2) then cv1
            else List.map (fn cOpt => cuspVal (sp2, f2, cOpt)) cs
          val allCuspidal =
            List.all (fn v => Rational.> (v, Rational.zero)) cv1 andalso
            List.all (fn v => Rational.> (v, Rational.zero)) cv2
          val allConvergent =
            ListPair.all (fn (v1, v2) => Rational.> (Rational.+ (v1, v2), Rational.zero)) (cv1, cv2)
        in
          if not allConvergent then
            MathError.raiseError (MathError.Domain, "ModForm.petersson",
              "Petersson inner product diverges at a cusp")
          else if isIntegralWeight w andalso Rational.>= (w, Rational.fromInt 2) andalso allCuspidal then
            (* Exact Stokes / Pasol-Popa coset period-polynomial formula *)
            let
              val k = IntInf.toInt (Rational.num w)
              val degM = k - 2
              val wp = Int.max (prec + 20, 84)
              val rMats = cosets n
              val psiN = Vector.length rMats
              val maxW = List.foldl (fn (cOpt, mx) => Int.max (mx, cuspWidth (n, cOpt))) 1 cs
              val twoPi = RealConst.tau wp
              val twoPiBall = ComplexBall.fromRealBall twoPi
              val twoPiI = ComplexBall.mulI twoPiBall
              val decayMin = RealBall.divide wp (RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.make (IntInf.fromInt 866, IntInf.fromInt 1000))),
                                                  RealBall.fromInt maxW)
              val bitsNeed = Real.fromInt (wp + 24) * 0.6931471805599453
              val nTerms =
                case RealBall.ceil (RealBall.divide wp (RealBall.fromInt (Real.ceil bitsNeed), decayMin)) of
                  SOME tv => clampInfToInt (32, 900, tv)
                | NONE => 200
              val sameForm = isEqual (f1, f2)
              val cData1 = precomputeCuspData (wp, sp1, f1, nTerms)
              val cData2 = if sameForm then cData1 else precomputeCuspData (wp, sp2, f2, nTerms)
              val rho = ComplexBall.rect (RealBall.fromRational wp (Rational.make (IntInf.~ i1, i2)),
                                          RealBall.divide wp (RealBall.sqrt wp (RealBall.fromInt 3), RealBall.fromInt 2))
              val yRho = ComplexBall.im rho
              val yI = RealBall.one
              val wRho = ComplexBall.rect (RealBall.fromRational wp (Rational.make (IntInf.~ i1, i2)), yRho)
              val wI = ComplexBall.rect (RealBall.zero, yI)
              val idMat : Qfb.sl2 = sl2IdMat
              val sMat : Qfb.sl2 = {u00 = i0, u01 = IntInf.~ i1, u10 = i1, u11 = i0}
              fun mkPolyMat (mMat : Qfb.sl2) : ComplexBall.t vector vector =
                let
                  val aM = ComplexBall.fromIntInf (#u00 mMat)
                  val bM = ComplexBall.fromIntInf (#u01 mMat)
                  val cM = ComplexBall.fromIntInf (#u10 mMat)
                  val dM = ComplexBall.fromIntInf (#u11 mMat)
                  val arr = Array.tabulate (degM + 1, fn _ => Array.array (degM + 1, ComplexBall.zero))
                  val _ = Array.update (Array.sub (arr, 0), 0, ComplexBall.one)
                  fun step deg =
                    if deg >= degM then ()
                    else
                      let
                        val nextArr = Array.tabulate (degM + 1, fn _ => Array.array (degM + 1, ComplexBall.zero))
                        fun loopR r =
                          if r > deg then ()
                          else
                            let
                              fun loopJ j =
                                if j > deg then ()
                                else
                                  let val cur = Array.sub (Array.sub (arr, r), j)
                                  in
                                    if ComplexBall.containsZero cur then ()
                                    else
                                      let
                                        fun addTo (rr, jj, mult) =
                                          let val row = Array.sub (nextArr, rr)
                                          in Array.update (row, jj, ComplexBall.add wp (Array.sub (row, jj), ComplexBall.mul wp (cur, mult))) end
                                      in
                                        addTo (r + 1, j + 1, cM);
                                        addTo (r, j + 1, ComplexBall.neg aM);
                                        addTo (r + 1, j, dM);
                                        addTo (r, j, ComplexBall.neg bM)
                                      end;
                                    loopJ (j + 1)
                                  end
                            in
                              loopJ 0; loopR (r + 1)
                            end
                      in
                        loopR 0;
                        Array.copy {src = nextArr, dst = arr, di = 0};
                        step (deg + 1)
                      end
                in
                  step 0;
                  Vector.tabulate (degM + 1, fn r =>
                    Vector.tabulate (degM + 1, fn j => Array.sub (Array.sub (arr, r), j)))
                end
              val cMatId = mkPolyMat idMat
              val cMatS = mkPolyMat sMat
              fun mkW0Pows (w0 : ComplexBall.t) : ComplexBall.t vector =
                let
                  val arr = Array.array (degM + 1, ComplexBall.one)
                  fun fill j =
                    if j > degM then ()
                    else (Array.update (arr, j, ComplexBall.mul wp (Array.sub (arr, j - 1), w0)); fill (j + 1))
                in
                  if degM >= 1 then fill 1 else ();
                  Array.vector arr
                end
              val w0PowsRho = mkW0Pows wRho
              val w0PowsI = mkW0Pows wI
              val bitsTarget = Real.fromInt (wp + 24) * 0.6931471805599453
              fun termsFor (yVal : RealBall.t, wC : int, nLen : int) : int =
                let
                  val localDecay = RealBall.divide wp (RealBall.mul wp (twoPi, yVal), RealBall.fromInt wC)
                in
                  case RealBall.ceil (RealBall.divide wp (RealBall.fromInt (Real.ceil bitsTarget), localDecay)) of
                    SOME tv => clampInfToInt (12, nLen, tv)
                  | NONE => nLen
                end
              fun buildCuspAux cData =
                Vector.map (fn (_, _, vCan, alpha, wC) =>
                  let
                    val wCRat = Rational.fromInt wC
                    val alphaW = Rational.* (alpha, wCRat)
                    val alphaZero = Rational.isZero alphaW
                    val nLen = Vector.length vCan
                    val wCBall = ComplexBall.fromInt wC
                    val baseRate = ComplexBall.divide wp (twoPiI, wCBall)
                    val negBaseInv = ComplexBall.divide wp (ComplexBall.neg ComplexBall.one, baseRate)
                    val invNuVec = Vector.tabulate (nLen, fn mIdx =>
                      let val nu = Rational.+ (Rational.fromInt mIdx, alphaW)
                      in if Rational.isZero nu then RealBall.zero else RealBall.fromRational wp (Rational.inv nu) end)
                    val vDivNuVec =
                      if degM = 0 then
                        Vector.tabulate (nLen, fn mIdx =>
                          ComplexBall.scale wp (Vector.sub (invNuVec, mIdx), Vector.sub (vCan, mIdx)))
                      else Vector.fromList []
                    val rotArr = Vector.tabulate (wC, fn t =>
                      if t = 0 then ComplexBall.one
                      else
                        let val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.make (IntInf.fromInt t, IntInf.fromInt wC)))
                        in ComplexElem.exp wp (ComplexBall.mulI (ComplexBall.fromRealBall ang)) end)
                    val rotAlphaArr =
                      if alphaZero then Vector.fromList []
                      else Vector.tabulate (wC, fn t =>
                        if t = 0 then ComplexBall.one
                        else
                          let val ang = RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.* (alphaW, Rational.make (IntInf.fromInt t, IntInf.fromInt wC))))
                          in ComplexElem.exp wp (ComplexBall.mulI (ComplexBall.fromRealBall ang)) end)
                    val qRho0 = ComplexElem.exp wp (ComplexBall.mul wp (baseRate, wRho))
                    val qI0 = ComplexElem.exp wp (ComplexBall.mul wp (baseRate, wI))
                    val qAlphaRho0 = if alphaZero then ComplexBall.one else ComplexElem.exp wp (ComplexBall.mul wp (baseRate, ComplexBall.mul wp (ComplexBall.fromRational wp alphaW, wRho)))
                    val qAlphaI0 = if alphaZero then ComplexBall.one else ComplexElem.exp wp (ComplexBall.mul wp (baseRate, ComplexBall.mul wp (ComplexBall.fromRational wp alphaW, wI)))
                    val nRho = termsFor (yRho, wC, nLen)
                    val nI = termsFor (yI, wC, nLen)
                  in
                    (vCan, alphaW, alphaZero, wC, baseRate, negBaseInv, invNuVec, vDivNuVec, rotArr, rotAlphaArr,
                     qRho0, qI0, qAlphaRho0, qAlphaI0, nRho, nI)
                  end) cData
              val aux1 = buildCuspAux cData1
              val aux2 = if sameForm then aux1 else buildCuspAux cData2
              fun evalTailFast (auxEntry, cMat, w0Pows, tShift : int, fac : ComplexBall.t,
                                y0Opt : (ComplexBall.t * RealBall.t) option) : ComplexBall.t vector =
                let
                  val (vCan, alphaW, alphaZero, wC, baseRate, negBaseInv, invNuVec, vDivNuVec, rotArr, rotAlphaArr,
                       qRho0, qI0, qAlphaRho0, qAlphaI0, nRho, nI) = auxEntry
                  val rotT = Vector.sub (rotArr, tShift)
                  val (q0Val, qStep, qInit, nTerms) =
                    case y0Opt of
                      SOME (w0, yVal) =>
                        let
                          val q0 = ComplexElem.exp wp (ComplexBall.mul wp (baseRate, w0))
                          val qs = ComplexBall.mul wp (q0, rotT)
                          val qa0 =
                            if alphaZero then ComplexBall.one
                            else ComplexElem.exp wp (ComplexBall.mul wp (baseRate, ComplexBall.mul wp (ComplexBall.fromRational wp alphaW, w0)))
                          val qa =
                            if alphaZero then ComplexBall.one
                            else ComplexBall.mul wp (qa0, Vector.sub (rotAlphaArr, tShift))
                        in
                          (q0, qs, qa, termsFor (yVal, wC, Vector.length vCan))
                        end
                    | NONE =>
                        (* Dispatched via w0Pows reference check *)
                        (ComplexBall.one, ComplexBall.one, ComplexBall.one, 0)
                in
                  if degM = 0 then
                    let
                      val mStart = if alphaZero then 1 else 0
                      val blk = 8
                      val q0Pows =
                        let
                          val arr = Array.array (blk + 1, ComplexBall.one)
                          fun fill r =
                            if r > blk then ()
                            else (Array.update (arr, r, ComplexBall.mul wp (Array.sub (arr, r - 1), q0Val)); fill (r + 1))
                        in fill 1; Array.vector arr end
                      val qPows = Vector.tabulate (blk, fn r =>
                        if r = 0 then ComplexBall.one
                        else ComplexBall.mul wp (Vector.sub (q0Pows, r), Vector.sub (rotArr, (r * tShift) mod wC)))
                      val qBlk = ComplexBall.mul wp (Vector.sub (q0Pows, blk), Vector.sub (rotArr, (blk * tShift) mod wC))
                      fun chunkSum (baseM, rMax, accR) =
                        let
                          fun go (r, acc) =
                            if r < 0 then acc
                            else
                              let val m = baseM + r
                              in
                                if m < mStart then go (r - 1, acc)
                                else go (r - 1, ComplexBall.add wp (acc, ComplexBall.mul wp (Vector.sub (vDivNuVec, m), Vector.sub (qPows, r))))
                              end
                        in
                          go (rMax, ComplexBall.zero)
                        end
                      val firstBlk = ((nTerms - 1) div blk) * blk
                      fun hornerBlk (baseM, acc) =
                        if baseM < 0 then acc
                        else
                          let
                            val rMax = Int.min (blk - 1, nTerms - 1 - baseM)
                            val cVal = chunkSum (baseM, rMax, ComplexBall.zero)
                            val nextAcc =
                              if baseM = firstBlk then cVal
                              else ComplexBall.add wp (cVal, ComplexBall.mul wp (qBlk, acc))
                          in
                            hornerBlk (baseM - blk, nextAcc)
                          end
                      val s0 = if nTerms <= mStart then ComplexBall.zero else hornerBlk (firstBlk, ComplexBall.zero)
                      val s1 = if alphaZero then s0 else ComplexBall.mul wp (qInit, s0)
                      val res0 = ComplexBall.mul wp (fac, ComplexBall.mul wp (s1, negBaseInv))
                    in
                      Vector.fromList [res0]
                    end
                  else
                    let
                      val res = Array.array (degM + 1, ComplexBall.zero)
                      fun addTerm (mIdx, qExpCur) =
                        if mIdx >= nTerms then ()
                        else
                          let
                            val nuZero = alphaZero andalso mIdx = 0
                            val coefM = Vector.sub (vCan, mIdx)
                            val qNext = ComplexBall.mul wp (qExpCur, qStep)
                          in
                            if nuZero orelse ComplexBall.containsZero coefM then addTerm (mIdx + 1, qNext)
                            else
                              let
                                val rInv = ComplexBall.scale wp (Vector.sub (invNuVec, mIdx), negBaseInv)
                                val cTerm = ComplexBall.mul wp (coefM, qExpCur)
                                val rateInvPows =
                                  let
                                    val arr = Array.array (degM + 2, ComplexBall.one)
                                    fun fill j =
                                      if j > degM + 1 then ()
                                      else (Array.update (arr, j, ComplexBall.mul wp (Array.sub (arr, j - 1), rInv)); fill (j + 1))
                                  in fill 1; Array.vector arr end
                                val wInt = Vector.tabulate (degM + 1, fn j =>
                                  let
                                    fun sumS (s, fall, acc) =
                                      if s > j then acc
                                      else
                                        let
                                          val t = ComplexBall.mul wp (fall,
                                                    ComplexBall.mul wp (Vector.sub (w0Pows, j - s), Vector.sub (rateInvPows, s + 1)))
                                          val nextFall = ComplexBall.mul wp (fall, ComplexBall.fromInt (j - s))
                                        in sumS (s + 1, nextFall, ComplexBall.add wp (acc, t)) end
                                  in sumS (0, ComplexBall.one, ComplexBall.zero) end)
                                fun accR r =
                                  if r > degM then ()
                                  else
                                    let
                                      val row = Vector.sub (cMat, r)
                                      fun sumJ (j, acc) =
                                        if j > degM then acc
                                        else sumJ (j + 1, ComplexBall.add wp (acc, ComplexBall.mul wp (Vector.sub (row, j), Vector.sub (wInt, j))))
                                      val valR = ComplexBall.mul wp (cTerm, sumJ (0, ComplexBall.zero))
                                    in
                                      Array.update (res, r, ComplexBall.add wp (Array.sub (res, r), valR));
                                      accR (r + 1)
                                    end
                              in
                                accR 0;
                                addTerm (mIdx + 1, qNext)
                              end
                          end
                    in
                      addTerm (0, qInit);
                      Vector.tabulate (degM + 1, fn r => ComplexBall.mul wp (fac, Array.sub (res, r)))
                    end
                end
              fun evalFixedTail (auxEntry, cMat, w0Pows, isRho : bool, tShift : int, fac : ComplexBall.t) : ComplexBall.t vector =
                let
                  val (vCan, _, alphaZero, wC, _, negBaseInv, invNuVec, vDivNuVec, rotArr, rotAlphaArr,
                       qRho0, qI0, qAlphaRho0, qAlphaI0, nRho, nI) = auxEntry
                  val rotT = Vector.sub (rotArr, tShift)
                  val (q0, qa0, nTerms) = if isRho then (qRho0, qAlphaRho0, nRho) else (qI0, qAlphaI0, nI)
                  val qStep = ComplexBall.mul wp (q0, rotT)
                  val qInit = if alphaZero then ComplexBall.one else ComplexBall.mul wp (qa0, Vector.sub (rotAlphaArr, tShift))
                in
                  if degM = 0 then
                    let
                      val mStart = if alphaZero then 1 else 0
                      val blk = 8
                      val q0Pows =
                        let
                          val arr = Array.array (blk + 1, ComplexBall.one)
                          fun fill r =
                            if r > blk then ()
                            else (Array.update (arr, r, ComplexBall.mul wp (Array.sub (arr, r - 1), q0)); fill (r + 1))
                        in fill 1; Array.vector arr end
                      val qPows = Vector.tabulate (blk, fn r =>
                        if r = 0 then ComplexBall.one
                        else ComplexBall.mul wp (Vector.sub (q0Pows, r), Vector.sub (rotArr, (r * tShift) mod wC)))
                      val qBlk = ComplexBall.mul wp (Vector.sub (q0Pows, blk), Vector.sub (rotArr, (blk * tShift) mod wC))
                      fun chunkSum (baseM, rMax) =
                        let
                          fun go (r, acc) =
                            if r < 0 then acc
                            else
                              let val m = baseM + r
                              in
                                if m < mStart then go (r - 1, acc)
                                else go (r - 1, ComplexBall.add wp (acc, ComplexBall.mul wp (Vector.sub (vDivNuVec, m), Vector.sub (qPows, r))))
                              end
                        in
                          go (rMax, ComplexBall.zero)
                        end
                      val firstBlk = ((nTerms - 1) div blk) * blk
                      fun hornerBlk (baseM, acc) =
                        if baseM < 0 then acc
                        else
                          let
                            val rMax = Int.min (blk - 1, nTerms - 1 - baseM)
                            val cVal = chunkSum (baseM, rMax)
                            val nextAcc =
                              if baseM = firstBlk then cVal
                              else ComplexBall.add wp (cVal, ComplexBall.mul wp (qBlk, acc))
                          in
                            hornerBlk (baseM - blk, nextAcc)
                          end
                      val s0 = if nTerms <= mStart then ComplexBall.zero else hornerBlk (firstBlk, ComplexBall.zero)
                      val s1 = if alphaZero then s0 else ComplexBall.mul wp (qInit, s0)
                      val res0 = ComplexBall.mul wp (fac, ComplexBall.mul wp (s1, negBaseInv))
                    in
                      Vector.fromList [res0]
                    end
                  else
                    let
                      val res = Array.array (degM + 1, ComplexBall.zero)
                      fun addTerm (mIdx, qExpCur) =
                        if mIdx >= nTerms then ()
                        else
                          let
                            val nuZero = alphaZero andalso mIdx = 0
                            val coefM = Vector.sub (vCan, mIdx)
                            val qNext = ComplexBall.mul wp (qExpCur, qStep)
                          in
                            if nuZero orelse ComplexBall.containsZero coefM then addTerm (mIdx + 1, qNext)
                            else
                              let
                                val rInv = ComplexBall.scale wp (Vector.sub (invNuVec, mIdx), negBaseInv)
                                val cTerm = ComplexBall.mul wp (coefM, qExpCur)
                                val rateInvPows =
                                  let
                                    val arr = Array.array (degM + 2, ComplexBall.one)
                                    fun fill j =
                                      if j > degM + 1 then ()
                                      else (Array.update (arr, j, ComplexBall.mul wp (Array.sub (arr, j - 1), rInv)); fill (j + 1))
                                  in fill 1; Array.vector arr end
                                val wInt = Vector.tabulate (degM + 1, fn j =>
                                  let
                                    fun sumS (s, fall, acc) =
                                      if s > j then acc
                                      else
                                        let
                                          val t = ComplexBall.mul wp (fall,
                                                    ComplexBall.mul wp (Vector.sub (w0Pows, j - s), Vector.sub (rateInvPows, s + 1)))
                                          val nextFall = ComplexBall.mul wp (fall, ComplexBall.fromInt (j - s))
                                        in sumS (s + 1, nextFall, ComplexBall.add wp (acc, t)) end
                                  in sumS (0, ComplexBall.one, ComplexBall.zero) end)
                                fun accR r =
                                  if r > degM then ()
                                  else
                                    let
                                      val row = Vector.sub (cMat, r)
                                      fun sumJ (j, acc) =
                                        if j > degM then acc
                                        else sumJ (j + 1, ComplexBall.add wp (acc, ComplexBall.mul wp (Vector.sub (row, j), Vector.sub (wInt, j))))
                                      val valR = ComplexBall.mul wp (cTerm, sumJ (0, ComplexBall.zero))
                                    in
                                      Array.update (res, r, ComplexBall.add wp (Array.sub (res, r), valR));
                                      accR (r + 1)
                                    end
                              in
                                accR 0;
                                addTerm (mIdx + 1, qNext)
                              end
                          end
                    in
                      addTerm (0, qInit);
                      Vector.tabulate (degM + 1, fn r => ComplexBall.mul wp (fac, Array.sub (res, r)))
                    end
                end
              val binomVec = Vector.tabulate (degM + 1, fn r =>
                ComplexBall.fromRational wp (ratBinom (Rational.fromInt degM, r)))
              fun omPair (aVec, bVec) =
                let
                  fun sumR (r, acc) =
                    if r > degM then acc
                    else
                      let
                        val sgn = if r mod 2 = 0 then ComplexBall.one else ComplexBall.neg ComplexBall.one
                        val term = ComplexBall.divide prec (
                                     ComplexBall.mul prec (sgn,
                                       ComplexBall.mul prec (Vector.sub (aVec, r), ComplexBall.conj (Vector.sub (bVec, degM - r)))),
                                     Vector.sub (binomVec, r))
                      in
                        sumR (r + 1, ComplexBall.add prec (acc, term))
                      end
                in
                  sumR (0, ComplexBall.zero)
                end
              fun sumCosets (j, acc) =
                if j >= psiN then acc
                else
                  let
                    val rJ = Vector.sub (rMats, j)
                    val rJS = sl2Mul (rJ, sMat)
                    val (cIdx1, fac1, tShift1, _, _, wC1) = cosetCuspMeta (wp, sp1, rJ, cData1)
                    val (cIdx1S, fac1S, tShift1S, _, _, wC1S) = cosetCuspMeta (wp, sp1, rJS, cData1)
                    val y0 = RealBall.sqrt wp (RealBall.fromRational wp (Rational.make (IntInf.fromInt wC1, IntInf.fromInt wC1S)))
                    val y0Inv = RealBall.divide wp (RealBall.one, y0)
                    val w0Up = ComplexBall.rect (RealBall.zero, y0)
                    val w0Down = ComplexBall.rect (RealBall.zero, y0Inv)
                    val pUp = evalTailFast (Vector.sub (aux1, cIdx1), cMatId, mkW0Pows w0Up, tShift1, fac1, SOME (w0Up, y0))
                    val pDown = evalTailFast (Vector.sub (aux1, cIdx1S), cMatS, mkW0Pows w0Down, tShift1S, fac1S, SOME (w0Down, y0Inv))
                    val pJ = Vector.tabulate (degM + 1, fn r =>
                      ComplexBall.sub wp (Vector.sub (pUp, r), Vector.sub (pDown, r)))
                    val (cIdx2, fac2, tShift2) =
                      if sameForm then (cIdx1, fac1, tShift1)
                      else
                        let val (ci, fc, ts, _, _, _) = cosetCuspMeta (wp, sp2, rJ, cData2)
                        in (ci, fc, ts) end
                    val qRho = evalFixedTail (Vector.sub (aux2, cIdx2), cMatId, w0PowsRho, true, tShift2, fac2)
                    val qI = evalFixedTail (Vector.sub (aux2, cIdx2), cMatId, w0PowsI, false, tShift2, fac2)
                    val qrJ = Vector.tabulate (degM + 1, fn r =>
                      ComplexBall.sub wp (Vector.sub (qRho, r), Vector.sub (qI, r)))
                  in
                    sumCosets (j + 1, ComplexBall.sub prec (acc, omPair (pJ, qrJ)))
                  end
              val tot = sumCosets (0, ComplexBall.zero)
              val neg2I = ComplexBall.neg (ComplexBall.mulI (ComplexBall.fromInt 2))
              val denom = ComplexBall.mul prec (ComplexBall.fromInt psiN,
                            ComplexBall.powInt prec (neg2I, IntInf.fromInt (k - 1)))
            in
              ComplexBall.divide prec (tot, denom)
            end
          else
            (* Adaptive composite Gauss-Legendre on F(SL_2(Z)): finite smooth y-segments + tail *)
            let
              val wp = Int.max (prec, 64)
              val rMats = cosets n
              val psiN = Vector.length rMats
              val maxW = List.foldl (fn (cOpt, mx) => Int.max (mx, cuspWidth (n, cOpt))) 1 cs
              val twoPi = RealConst.tau wp
              val decayMin = RealBall.divide wp (RealBall.mul wp (twoPi, RealBall.fromRational wp (Rational.make (IntInf.fromInt 866, IntInf.fromInt 1000))),
                                                  RealBall.fromInt maxW)
              val bitsNeed = Real.fromInt (wp + 14) * 0.6931471805599453
              val nTerms =
                case RealBall.ceil (RealBall.divide wp (RealBall.fromInt (Real.ceil bitsNeed), decayMin)) of
                  SOME tv => clampInfToInt (24, 420, tv)
                | NONE => 120
              val cData1 = precomputeCuspData (wp, sp1, f1, nTerms)
              val cData2 =
                if isEqual (f1, f2) then cData1
                else precomputeCuspData (wp, sp2, f2, nTerms)
              val cosetData = Vector.tabulate (psiN, fn j =>
                let val rJ = Vector.sub (rMats, j)
                in (cosetExpansionFromCusps (wp, sp1, rJ, cData1),
                    cosetExpansionFromCusps (wp, sp2, rJ, cData2)) end)
              val half = RealBall.fromRational wp (Rational.make (i1, i2))
              val scaleTail = RealBall.fromInt (Int.max (2, maxW))
              val wMinus2 = RealBall.sub wp (RealBall.fromRational wp w, RealBall.fromInt 2)
              val sameForm = isEqual (f1, f2)
              val uniquePairs =
                let
                  fun addUniq (key, acc) =
                    if List.exists (fn k => k = key) acc then acc else key :: acc
                in
                  Vector.fromList (Vector.foldl (fn (((_, a1, w1), (_, a2, w2)), acc) =>
                    addUniq ((w2, a2), addUniq ((w1, a1), acc))) [] cosetData)
                end
              fun idxOfPair key =
                let
                  fun go i =
                    if Vector.sub (uniquePairs, i) = key then i else go (i + 1)
                in
                  go 0
                end
              val cosetIdxData = Vector.map (fn ((v1, a1, w1), (v2, a2, w2)) =>
                ((v1, w1, idxOfPair (w1, a1)), (v2, w2, idxOfPair (w2, a2)))) cosetData
              val canParseval =
                let
                  val nC = Vector.length cData1
                in
                  if nC <> Vector.length cData2 then false
                  else
                    let
                      val seenArr = Array.tabulate (nC, fn idx =>
                        let val wC = #5 (Vector.sub (cData1, idx))
                        in Array.array (wC, false) end)
                      fun markCoset j =
                        if j >= psiN then true
                        else
                          let
                            val rJ = Vector.sub (rMats, j)
                            val (_, _, tShift, wC, _, cuspOpt) = cuspCanonicalDecomp (n, rJ)
                            fun findC k =
                              if k >= nC then ~1
                              else if #1 (Vector.sub (cData1, k)) = cuspOpt then k
                              else findC (k + 1)
                            val cIdx = findC 0
                          in
                            if cIdx < 0 orelse #5 (Vector.sub (cData1, cIdx)) <> wC
                               orelse #5 (Vector.sub (cData2, cIdx)) <> wC
                               orelse #4 (Vector.sub (cData1, cIdx)) <> #4 (Vector.sub (cData2, cIdx))
                            then false
                            else
                              let val arr = Array.sub (seenArr, cIdx)
                              in
                                if tShift < 0 orelse tShift >= wC orelse Array.sub (arr, tShift) then false
                                else (Array.update (arr, tShift, true); markCoset (j + 1))
                              end
                          end
                      fun allFilled k =
                        if k >= nC then true
                        else
                          let
                            val arr = Array.sub (seenArr, k)
                            val len = Array.length arr
                            fun chk i = if i >= len then true else Array.sub (arr, i) andalso chk (i + 1)
                          in
                            chk 0 andalso allFilled (k + 1)
                          end
                    in
                      markCoset 0 andalso allFilled 0
                    end
                end
              val bitsCut = Real.fromInt (wp + 14) * 0.6931471805599453
              val decaySqSkip = 0.5 * bitsCut
              fun evalSeriesQ (vExp, wC, yReal, qw, qAlpha) =
                let
                  val rawCap = 2 + Real.ceil (bitsCut * Real.fromInt wC / (6.283185307179586 * yReal))
                  val nEff = Int.min (Vector.length vExp, Int.max (14, rawCap))
                  fun go (i, acc) =
                    if i < 0 then acc
                    else go (i - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, qw), Vector.sub (vExp, i)))
                in
                  ComplexBall.mul wp (qAlpha, go (nEff - 1, ComplexBall.zero))
                end
              fun evalStride (vExp : ComplexBall.t vector, r : int, nMax : int, maxT : int,
                              qW : ComplexBall.t, wC : int) : ComplexBall.t =
                let
                  val tLim = Int.min (maxT - 1, (nMax - 1 - r) div wC)
                  fun go (t, acc) =
                    if t < 0 then acc
                    else go (t - 1, ComplexBall.add wp (ComplexBall.mul wp (acc, qW), Vector.sub (vExp, r + wC * t)))
                in
                  if r >= nMax then ComplexBall.zero else go (tLim, ComplexBall.zero)
                end
              fun evalYPow y =
                if twoWeight w = 2 then RealBall.divide wp (RealBall.one, y)
                else if twoWeight w = 4 then RealBall.one
                else RealElem.pow wp (y, wMinus2)
              fun runGrid (nX : int, finSegs : (Rational.t * Rational.t * int) list, tailA : Rational.t, nTail : int) : ComplexBall.t =
                let
                  val glX = gaussLegendreNodes (wp, nX)
                  val finOffsets = List.concat (List.map (fn (aR, bR, nSeg) =>
                    let
                      val glS = gaussLegendreNodes (wp, nSeg)
                      val aB = RealBall.fromRational wp aR
                      val lenB = RealBall.fromRational wp (Rational.- (bR, aR))
                      val halfLen = RealBall.mul wp (half, lenB)
                    in
                      List.tabulate (nSeg, fn iy =>
                        let
                          val (uy, wy) = Vector.sub (glS, iy)
                          val t = RealBall.mul wp (half, RealBall.add wp (RealBall.one, uy))
                        in
                          (RealBall.add wp (aB, RealBall.mul wp (lenB, t)),
                           RealBall.mul wp (halfLen, wy))
                        end)
                    end) finSegs)
                  val tailAB = RealBall.fromRational wp tailA
                  val glT = gaussLegendreNodes (wp, nTail)
                  val tailOffsets = List.tabulate (nTail, fn iy =>
                    let
                      val (uy, wy) = Vector.sub (glT, iy)
                      val t = RealBall.mul wp (half, RealBall.add wp (RealBall.one, uy))
                      val yOff = RealBall.sub wp (tailAB, RealBall.mul wp (scaleTail, RealElem.ln wp t))
                      val dyWt = RealBall.mul wp (half, RealBall.divide wp (RealBall.mul wp (wy, scaleTail), t))
                    in
                      (yOff, dyWt)
                    end)
                  val yOffsets = Vector.fromList (finOffsets @ tailOffsets)
                  val nYTot = Vector.length yOffsets
                  fun sumX (ix, accX) =
                    if ix >= nX then accX
                    else
                      let
                        val (ux, wx) = Vector.sub (glX, ix)
                        val x = RealBall.mul wp (half, ux)
                        val y0 = RealBall.sqrt wp (RealBall.sub wp (RealBall.one, RealBall.mul wp (x, x)))
                        val xW =
                          let
                            val ang = RealBall.mul wp (twoPi, x)
                            val (s, c) = RealElem.sinCos wp ang
                          in ComplexBall.rect (c, s) end
                        val xPhases =
                          if canParseval then Vector.fromList []
                          else Vector.map (fn (wC, alpha) =>
                            let
                              val angW = RealBall.divide wp (RealBall.mul wp (twoPi, x), RealBall.fromInt wC)
                              val (sW, cW) = RealElem.sinCos wp angW
                              val xw = ComplexBall.rect (cW, sW)
                              val xa =
                                if Rational.isZero alpha then ComplexBall.one
                                else
                                  let
                                    val angA = RealBall.mul wp (twoPi, RealBall.mul wp (RealBall.fromRational wp alpha, x))
                                    val (sA, cA) = RealElem.sinCos wp angA
                                  in ComplexBall.rect (cA, sA) end
                            in
                              (xw, xa)
                            end) uniquePairs
                        fun sumY (iy, accY) =
                          if iy >= nYTot then accY
                          else
                            let
                              val (yOff, dyWt) = Vector.sub (yOffsets, iy)
                              val y = RealBall.add wp (y0, yOff)
                              val yReal = RealBall.toReal y
                              val yPow = evalYPow y
                              val totSum =
                                if canParseval then
                                  let
                                    val yW = RealElem.exp wp (RealBall.neg (RealBall.mul wp (twoPi, y)))
                                    val qW = ComplexBall.scale wp (yW, xW)
                                    val maxT = Int.max (4, 1 + Real.ceil (bitsCut / (6.283185307179586 * yReal)))
                                    val nCusps = Vector.length cData1
                                    fun sumCusps (cIdx, accC) =
                                      if cIdx >= nCusps then accC
                                      else
                                        let
                                          val (_, _, v1, alpha, wC) = Vector.sub (cData1, cIdx)
                                          val (_, _, v2, _, _) = Vector.sub (cData2, cIdx)
                                          val nMax = Int.min (Vector.length v1, Vector.length v2)
                                          val alphaFac =
                                            if Rational.isZero alpha then RealBall.one
                                            else RealElem.exp wp (RealBall.neg (RealBall.mul wp (RealBall.fromInt 2,
                                                   RealBall.mul wp (twoPi, RealBall.mul wp (RealBall.fromRational wp alpha, y)))))
                                          val stepQ1Sq =
                                            if wC = 1 then RealBall.one
                                            else RealElem.exp wp (RealBall.neg (RealBall.divide wp (
                                                   RealBall.mul wp (RealBall.fromInt 2, RealBall.mul wp (twoPi, y)),
                                                   RealBall.fromInt wC)))
                                          val rSkipLimit = Real.ceil (bitsCut * Real.fromInt wC / (12.566370614359172 * yReal))
                                          val rLim = Int.min (wC - 1, Int.min (nMax - 1, Int.max (0, rSkipLimit)))
                                          fun sumR (r, q1SqPow, accR) =
                                            if r > rLim then accR
                                            else
                                              let
                                                val z1 = evalStride (v1, r, nMax, maxT, qW, wC)
                                                val prodR =
                                                  if sameForm then
                                                    let
                                                      val rz = ComplexBall.re z1
                                                      val iz = ComplexBall.im z1
                                                      val sq = RealBall.add wp (RealBall.mul wp (rz, rz), RealBall.mul wp (iz, iz))
                                                    in
                                                      ComplexBall.fromRealBall (RealBall.mul wp (q1SqPow, sq))
                                                    end
                                                  else
                                                    let
                                                      val z2 = evalStride (v2, r, nMax, maxT, qW, wC)
                                                      val pr = ComplexBall.mul wp (z1, ComplexBall.conj z2)
                                                    in
                                                      ComplexBall.scale wp (q1SqPow, pr)
                                                    end
                                                val nextPow = if r < rLim then RealBall.mul wp (q1SqPow, stepQ1Sq) else q1SqPow
                                              in
                                                sumR (r + 1, nextPow, ComplexBall.add wp (accR, prodR))
                                              end
                                          val cuspContrib = ComplexBall.scale wp (RealBall.mul wp (RealBall.fromInt wC, alphaFac),
                                                              sumR (0, RealBall.one, ComplexBall.zero))
                                        in
                                          sumCusps (cIdx + 1, ComplexBall.add wp (accC, cuspContrib))
                                        end
                                  in
                                    sumCusps (0, ComplexBall.zero)
                                  end
                                else
                                  let
                                    val qPairs = Vector.tabulate (Vector.length uniquePairs, fn kIdx =>
                                      let
                                        val (wC, alpha) = Vector.sub (uniquePairs, kIdx)
                                        val (xw, xa) = Vector.sub (xPhases, kIdx)
                                        val yw = RealElem.exp wp (RealBall.neg (RealBall.divide wp (RealBall.mul wp (twoPi, y), RealBall.fromInt wC)))
                                        val qw = ComplexBall.scale wp (yw, xw)
                                        val qAlpha =
                                          if Rational.isZero alpha then ComplexBall.one
                                          else
                                            let val ya = RealElem.exp wp (RealBall.neg (RealBall.mul wp (twoPi, RealBall.mul wp (RealBall.fromRational wp alpha, y))))
                                            in ComplexBall.scale wp (ya, xa) end
                                      in
                                        (qw, qAlpha)
                                      end)
                                    fun sumJ (j, accJ) =
                                      if j >= psiN then accJ
                                      else
                                        let
                                          val ((v1, w1, idx1), (v2, w2, idx2)) = Vector.sub (cosetIdxData, j)
                                        in
                                          if sameForm andalso (6.283185307179586 * yReal / Real.fromInt w1 > decaySqSkip) then
                                            sumJ (j + 1, accJ)
                                          else
                                            let
                                              val (qw1, qa1) = Vector.sub (qPairs, idx1)
                                              val z1 = evalSeriesQ (v1, w1, yReal, qw1, qa1)
                                              val prod =
                                                if sameForm then
                                                  let
                                                    val rz = ComplexBall.re z1
                                                    val iz = ComplexBall.im z1
                                                  in
                                                    ComplexBall.fromRealBall (RealBall.add wp (RealBall.mul wp (rz, rz), RealBall.mul wp (iz, iz)))
                                                  end
                                                else
                                                  let
                                                    val (qw2, qa2) = Vector.sub (qPairs, idx2)
                                                    val z2 = evalSeriesQ (v2, w2, yReal, qw2, qa2)
                                                  in
                                                    ComplexBall.mul wp (z1, ComplexBall.conj z2)
                                                  end
                                            in
                                              sumJ (j + 1, ComplexBall.add wp (accJ, prod))
                                            end
                                        end
                                  in
                                    sumJ (0, ComplexBall.zero)
                                  end
                              val integrand = ComplexBall.mul wp (totSum,
                                                ComplexBall.fromRealBall (RealBall.mul wp (yPow, dyWt)))
                            in
                              sumY (iy + 1, ComplexBall.add wp (accY, integrand))
                            end
                        val lineVal = sumY (0, ComplexBall.zero)
                        val wtX = ComplexBall.fromRealBall (RealBall.mul wp (half, wx))
                      in
                        sumX (ix + 1, ComplexBall.add wp (accX, ComplexBall.mul wp (wtX, lineVal)))
                      end
                  val total = sumX (0, ComplexBall.zero)
                in
                  ComplexBall.divide prec (total, ComplexBall.fromInt psiN)
                end
              val r0 = Rational.zero
              val r07 = Rational.make (IntInf.fromInt 7, IntInf.fromInt 10)
              val r2 = Rational.fromInt 2
              val vCoarse = runGrid (9, [(r0, r07, 8), (r07, r2, 8)], r2, 8)
              val vMed = runGrid (if prec <= 72 then 12 else 14,
                           [(r0, r07, 10), (r07, r2, 10)], r2, 11)
              fun errNorm z =
                let
                  val rz = ComplexBall.re z
                  val iz = ComplexBall.im z
                in
                  RealBall.sqrt wp (RealBall.add wp (RealBall.mul wp (rz, rz), RealBall.mul wp (iz, iz)))
                end
              val diff21 = errNorm (ComplexBall.sub wp (vMed, vCoarse))
              val magMed = Real.max (1.0e~12, RealBall.toReal (errNorm vMed))
              val relTol = if prec <= 80 then 1.0e~9 else 1.0e~12
              val (vBest, diffFinal) =
                if RealBall.toReal diff21 <= relTol * magMed then (vMed, diff21)
                else
                  let
                    val vFine = runGrid (18, [(r0, r07, 14), (r07, r2, 14)], r2, 15)
                  in
                    (vFine, errNorm (ComplexBall.sub wp (vFine, vMed)))
                  end
              val tailFloor = RealBall.fromRational wp (Rational.make (i1, IntInf.<< (i1, Word.fromInt (Int.min (prec, 64)))))
              val errTotal = RealBall.add wp (RealBall.mul wp (RealBall.fromInt 16, diffFinal), tailFloor)
              val symErr = RealBall.fromInterval wp (RealBall.lower wp (RealBall.neg errTotal), RealBall.upper wp errTotal)
            in
              ComplexBall.addError (vBest, RealBall.rad symErr)
            end
        end
    end

  fun manin (prec : int) (MfSym {space, form}) : ComplexBall.t * ComplexBall.t =
    if prec < 1 then
      MathError.raiseError (MathError.Precision, "ModForm.manin", "precision must be >= 1")
    else
    let
      val Space s = space
      val p = #params s
      val n = #level p
      val w = #weight p
    in
      if not (isIntegralWeight w) orelse Rational.< (w, Rational.fromInt 2) then
        MathError.raiseError (MathError.Unsupported, "ModForm.manin",
          "Manin periods require integral weight k >= 2")
      else
        let
          val wp = Int.max (prec, 96)
          val k = IntInf.toInt (Rational.num w)
          val cs = cusps n
          val maxW = List.foldl (fn (cOpt, mx) => Int.max (mx, cuspWidth (n, cOpt))) 1 cs
          val twoPi = RealConst.tau wp
          val decayMin = RealBall.divide wp (twoPi, RealBall.fromInt maxW)
          val bitsNeed = Real.fromInt (wp + 32) * 0.6931471805599453
          val nTermsMax =
            case RealBall.ceil (RealBall.divide wp (RealBall.fromInt (Real.ceil bitsNeed), decayMin)) of
              SOME tv => clampInfToInt (36, 1200, tv)
            | NONE => 160
          val cData = precomputeCuspData (wp, space, form, nTermsMax)
          val rMats = cosets n
          val psiN = Vector.length rMats
          val sMat : Qfb.sl2 = {u00 = i0, u01 = IntInf.~ i1, u10 = i1, u11 = i0}
          val polys = Vector.tabulate (psiN, fn j =>
            let
              val mMat = Vector.sub (rMats, j)
              val mS = sl2Mul (mMat, sMat)
              val (vM, alphaM, wCM) = cosetExpansionFromCusps (wp, space, mMat, cData)
              val (vS, alphaS, wCS) = cosetExpansionFromCusps (wp, space, mS, cData)
              val y0 = RealBall.sqrt wp (RealBall.fromRational wp (Rational.make (IntInf.fromInt wCM, IntInf.fromInt wCS)))
              val y0Inv = RealBall.divide wp (RealBall.one, y0)
              val pUp = tailPeriodPoly (wp, wCM, alphaM, vM, mMat, k, y0, Rational.zero)
              val pDown = tailPeriodPoly (wp, wCS, alphaS, vS, mS, k, y0Inv, Rational.zero)
            in
              Vector.tabulate (k - 1, fn r => ComplexBall.sub wp (Vector.sub (pUp, r), Vector.sub (pDown, r)))
            end)
          (* Real entries (+), Imaginary entries (-) *)
          fun collectVals (isImag : bool) : RealBall.t list =
            List.concat (List.tabulate (psiN, fn j =>
              let val pv = Vector.sub (polys, j)
              in
                List.mapPartial (fn r =>
                  let
                    val z = Vector.sub (pv, r)
                    val v = if isImag then ComplexBall.im z else ComplexBall.re z
                  in
                    if Real.abs (RealBall.toReal v) > 1.0e~20 then SOME v else NONE
                  end) (List.tabulate (Vector.length pv, fn r => r))
              end))
          val reVals = collectVals false
          val imVals = collectVals true
          fun extractPeriod (vals : RealBall.t list) : RealBall.t =
            case vals of
              [] => RealBall.zero
            | v0 :: rest =>
                let
                  val rats = List.map (fn v =>
                    BallAnalysis.bestAppr (RealBall.divide wp (v, v0), IntInf.fromInt 1000000)) rest
                  val lcmDen = List.foldl (fn (q, acc) =>
                    FactorInt.lcm (acc, Rational.den q)) i1 rats
                  val gcdNum = List.foldl (fn (q, acc) =>
                    FactorInt.gcd (acc, IntInf.abs (IntInf.div (IntInf.* (Rational.num q, lcmDen), Rational.den q))))
                    lcmDen rats
                  val scale = Rational.make (lcmDen, gcdNum)
                  val res = RealBall.divide prec (v0, RealBall.fromRational wp scale)
                  val resPos = if RealBall.toReal res < 0.0 then RealBall.neg res else res
                in
                  RealBall.mul prec (RealBall.fromInt 2, resPos)
                end
          val omegaPlus = ComplexBall.fromRealBall (extractPeriod reVals)
          val omegaMinusRaw = ComplexBall.mulI (ComplexBall.fromRealBall (extractPeriod imVals))
          val prodIm = RealBall.toReal (ComplexBall.im (ComplexBall.mul prec (omegaPlus, ComplexBall.conj omegaMinusRaw)))
          val omegaMinus =
            if prodIm < 0.0 then ComplexBall.neg omegaMinusRaw
            else omegaMinusRaw
        in
          (omegaPlus, omegaMinus)
        end
    end

  (* ---- Half-integral weight: Shimura lift and Kohnen plus-space ---- *)

  fun shimura (Space s, f : form, disc : IntInf.int) : space * form =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if isIntegralWeight w orelse Rational.< (w, Rational.make (i3, i2)) then
        MathError.raiseError (MathError.Domain, "ModForm.shimura",
          "Shimura lift requires half-integral weight >= 3/2")
      else if n mod 4 <> 0 then
        MathError.raiseError (MathError.Domain, "ModForm.shimura",
          "Shimura lift requires 4 | level")
      else if disc < i1 orelse ArithFn.moebius disc = 0 then
        MathError.raiseError (MathError.Domain, "ModForm.shimura",
          "discriminant t must be a positive squarefree integer")
      else
        let
          val m = (twoWeight w - 1) div 2
          val k2 = 2 * m
          val allCuspZero = List.all (fn cOpt => Rational.> (cuspVal (Space s, f, cOpt), Rational.zero)) (cusps n)
          val mDiv4 = IntInf.fromInt (n div 4)
          val chiNeg4 = mulChars (n, (g, chi), kroneckerChar (IntInf.~ i4, n))
          val kohnenSgnOpt =
            if not allCuspZero then NONE
            else if IntInf.mod (mDiv4, ZnStar.charConductor (g, chi)) = i0 then SOME 1
            else if IntInf.mod (mDiv4, ZnStar.charConductor chiNeg4) = i0 then SOME ~1
            else NONE
          val isKohnen =
            case kohnenSgnOpt of
              NONE => false
            | SOME chiSgn =>
                let
                  val mSgn = if m mod 2 = 0 then 1 else ~1
                  val signTot = chiSgn * mSgn
                  val checkMax = Int.max (#dimVal s + 8, sturmBoundRaw (n, w) + 4)
                  val fCoefs = ensureCoefs (f, checkMax)
                  fun loopIdx i =
                    if i > checkMax then true
                    else
                      let val rem = ((signTot * i) mod 4 + 4) mod 4
                      in
                        if (rem = 2 orelse rem = 3) andalso not (RatPoly.isZero (Vector.sub (fCoefs, i))) then false
                        else loopIdx (i + 1)
                      end
                in
                  loopIdx 0
                end
          val useKohnenLevel =
            case (isKohnen, kohnenSgnOpt) of
              (true, SOME chiSgn) =>
                let
                  val mSgn = if m mod 2 = 0 then 1 else ~1
                  val dMod4 = IntInf.toInt (IntInf.mod (disc, i4))
                in
                  ((chiSgn * mSgn * dMod4) mod 4 + 4) mod 4 = 1
                end
            | _ => false
          val nTarget = if useKohnenLevel then n div 4 else n div 2
          val (gBase, chiBase) =
            case (useKohnenLevel, kohnenSgnOpt) of
              (true, SOME ~1) => restrictChar (#1 chiNeg4, #2 chiNeg4, nTarget)
            | (true, _) => restrictChar (g, chi, nTarget)
            | (false, _) => (g, chi)
          val chiSqFull = ZnStar.charMul (g, chi, chi)
          val (g2, chi2) = restrictChar (g, chiSqFull, nTarget)
          val p2 = {level = nTarget, weight = Rational.fromInt k2, nebentypus = (g2, chi2)}
          val sp2 = buildSpace (p2, if allCuspZero then Cuspidal else FullSpace)
          val Space s2 = sp2
          val bs2 = #basisForms s2
          val (_, fpF) = params f
          val d2 = #dimVal s2
          val bSturm = Int.max (d2 + 6, sturmBoundRaw (nTarget, Rational.fromInt k2) + 4)
          val sgnM = if m mod 2 = 0 then i1 else IntInf.~ i1
          val chiSgnUse =
            case (useKohnenLevel, kohnenSgnOpt) of
              (true, SOME cs) => cs
            | _ => 1
          val dShim = IntInf.* (IntInf.fromInt chiSgnUse, IntInf.* (sgnM, disc))
          val cf = charFieldOf (g, chi)
          val cfBase = charFieldOf (gBase, chiBase)
          val cf2 = charFieldOf (g2, chi2)
          val (fpU, embF, embBase) =
            if fpF = #poly cf then
              let val eb = case embedCycloOpt (cfBase, cf) of SOME e => e | NONE => (fn rp => rp)
              in (#poly cf, fn rp => rp, eb) end
            else if IntPoly.degree fpF <= 1 then
              let
                val rF =
                  if IntPoly.degree fpF = 1 then
                    Rational./ (Rational.~ (Rational.fromIntInf (IntPoly.coeff (fpF, 0))),
                                Rational.fromIntInf (IntPoly.lead fpF))
                  else Rational.zero
              in
                (#poly cfBase, fn rp => RatPoly.const (RatPoly.eval (rp, rF)), fn rp => rp)
              end
            else unifyFields (fpF, #poly cfBase)
          val ctxU = ratPolyFieldCtx (RatPoly.fromIntPoly fpU)
          val addU = #add (#ring ctxU)
          val mulU = #mul (#ring ctxU)
          fun shimCoefs (maxOut : int) : RatPoly.t vector =
            let
              val maxOutInf = IntInf.fromInt maxOut
              val maxA = safeToInt ("ModForm.shimura", IntInf.* (disc, IntInf.* (maxOutInf, maxOutInf)))
              val aVec = ensureCoefs (f, maxA)
            in
              Vector.tabulate (maxOut + 1, fn nn =>
                if nn = 0 then RatPoly.zero
                else
                  let
                    val ds = FactorInt.divisors (IntInf.fromInt nn)
                    fun sumD (idx, acc) =
                      if idx >= Vector.length ds then acc
                      else
                        let
                          val d = Vector.sub (ds, idx)
                          val qD = nn div IntInf.toInt d
                          val qDInf = IntInf.fromInt qD
                          val aIdx = safeToInt ("ModForm.shimura", IntInf.* (disc, IntInf.* (qDInf, qDInf)))
                          val kr = ArithFn.kronecker (dShim, d)
                        in
                          if kr = 0 orelse FactorInt.gcd (d, IntInf.fromInt nTarget) <> i1 then sumD (idx + 1, acc)
                          else
                            let
                              val chiU = embBase (evalChiField (cfBase, gBase, chiBase, d))
                              val dPow = powInf (d, m - 1)
                              val multR = Rational.fromIntInf (IntInf.* (IntInf.fromInt kr, dPow))
                              val aVal = embF (Vector.sub (aVec, aIdx))
                              val term = mulU (RatPoly.scale (multR, chiU), aVal)
                            in
                              sumD (idx + 1, addU (acc, term))
                            end
                        end
                  in
                    sumD (0, RatPoly.zero)
                  end)
            end
          val lForm =
            if d2 = 0 then
              makeForm (p2, fpU, "0", NONE, fn maxOut => Vector.tabulate (maxOut + 1, fn _ => RatPoly.zero))
            else
              let
                val targetB = shimCoefs bSturm
              in
                if #isRat cf2 then
                  let
                    val bMat = ratMatFromColVecs (List.map (fn bf =>
                      Vector.tabulate (bSturm, fn i => RatPoly.coeff (Vector.sub (ensureCoefs (bf, bSturm), i + 1), 0))) bs2, bSturm)
                    val degU = Int.max (1, IntPoly.degree fpU)
                    val rhsCols = List.tabulate (degU, fn j =>
                      Vector.tabulate (bSturm, fn i => RatPoly.coeff (Vector.sub (targetB, i + 1), j)))
                    val rhsMat = ratMatFromColVecs (rhsCols, bSturm)
                  in
                    case ratSolveRectRight (bMat, rhsMat) of
                      SOME sol =>
                        if degU = 1 then
                          linear (bs2, List.tabulate (d2, fn r => RatMat.sub (sol, r, 0)))
                        else
                          let
                            fun gen (maxOut : int) : RatPoly.t vector =
                              let val bsCoefs = List.map (fn bf => ensureCoefs (bf, maxOut)) bs2
                              in
                                Vector.tabulate (maxOut + 1, fn idx =>
                                  RatPoly.fromCoeffs (Vector.tabulate (degU, fn j =>
                                    List.foldl (fn ((bfC, r), acc) =>
                                      Rational.+ (acc, Rational.* (RatMat.sub (sol, r, j),
                                                                   RatPoly.coeff (Vector.sub (bfC, idx), 0))))
                                      Rational.zero (ListPair.zip (bsCoefs, List.tabulate (d2, fn r => r))))))
                              end
                          in
                            makeForm (p2, fpU, "Shimura(" ^ describe f ^ ", " ^ IntInf.toString disc ^ ")", NONE, gen)
                          end
                    | NONE =>
                        makeForm (p2, fpU, "Shimura(" ^ describe f ^ ", " ^ IntInf.toString disc ^ ")", NONE, shimCoefs)
                  end
                else
                  let
                    val (fpAll, embUAll, emb2All) =
                      if fpU = #poly cf then
                        let val e2 = case embedCycloOpt (cf2, cf) of SOME e => e | NONE => (fn rp => rp)
                        in (#poly cf, fn rp => rp, e2) end
                      else if fpU = #poly cf2 then
                        (#poly cf2, fn rp => rp, fn rp => rp)
                      else unifyFields (fpU, #poly cf2)
                    val ctxAll = ratPolyFieldCtx (RatPoly.fromIntPoly fpAll)
                    val addAll = #add (#ring ctxAll)
                    val mulAll = #mul (#ring ctxAll)
                    val isZeroAll = #isZero (#ring ctxAll)
                    val bCols = List.map (fn bf =>
                      let val v = ensureCoefs (bf, bSturm)
                      in Vector.tabulate (bSturm, fn i => emb2All (Vector.sub (v, i + 1))) end) bs2
                    val bMatCF = matFromColPolys (bCols, bSturm)
                    val rhsCol = Vector.tabulate (bSturm, fn i => embUAll (Vector.sub (targetB, i + 1)))
                    val rhsCF = matFromColPolys ([rhsCol], bSturm)
                  in
                    case matCtxSolveRectRight ctxAll (bMatCF, rhsCF) of
                      SOME sol =>
                        let
                          val coords = Vector.tabulate (d2, fn r => Vector.sub (Vector.sub (sol, r), 0))
                          val bs2Vec = Vector.fromList bs2
                          fun gen (maxOut : int) : RatPoly.t vector =
                            let
                              val bsCoefs = Vector.tabulate (d2, fn r =>
                                if isZeroAll (Vector.sub (coords, r)) then Vector.fromList []
                                else Vector.map emb2All (ensureCoefs (Vector.sub (bs2Vec, r), maxOut)))
                            in
                              Vector.tabulate (maxOut + 1, fn idx =>
                                let
                                  fun sumR (r, acc) =
                                    if r >= d2 then acc
                                    else
                                      let val cr = Vector.sub (coords, r)
                                      in
                                        if isZeroAll cr then sumR (r + 1, acc)
                                        else sumR (r + 1, addAll (acc, mulAll (cr, Vector.sub (Vector.sub (bsCoefs, r), idx))))
                                      end
                                in sumR (0, RatPoly.zero) end)
                            end
                        in
                          makeForm (p2, fpAll, "Shimura(" ^ describe f ^ ", " ^ IntInf.toString disc ^ ")", NONE, gen)
                        end
                    | NONE =>
                        makeForm (p2, fpU, "Shimura(" ^ describe f ^ ", " ^ IntInf.toString disc ^ ")", NONE, shimCoefs)
                  end
              end
        in
          (sp2, lForm)
        end
    end

  fun kohnenSign (n : int, w : Rational.t, g : ZnStar.group, chi : ZnStar.dchar) : int =
    let
      val mDiv4 = IntInf.fromInt (n div 4)
      val cond1 = ZnStar.charConductor (g, chi)
    in
      if IntInf.mod (mDiv4, cond1) = i0 then 1
      else
        let
          val chiNeg4 = mulChars (n, (g, chi), kroneckerChar (IntInf.~ i4, n))
          val cond2 = ZnStar.charConductor chiNeg4
        in
          if IntInf.mod (mDiv4, cond2) = i0 then ~1
          else
            MathError.raiseError (MathError.Domain, "ModForm.kohnenBasis",
              "conductor of chi or chi*(-4/.) must divide N/4")
        end
    end

  fun kohnenBasis (Space s) : form list =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if isIntegralWeight w orelse Rational.< (w, Rational.make (i3, i2)) orelse n mod 4 <> 0 then
        MathError.raiseError (MathError.Domain, "ModForm.kohnenBasis",
          "Kohnen plus-space requires half-integral weight >= 3/2 and 4 | N")
      else
        let
          val chiSgn = kohnenSign (n, w, g, chi)
          val m = (twoWeight w - 1) div 2
          val mSgn = if m mod 2 = 0 then 1 else ~1
          val signTot = chiSgn * mSgn
          val bs = #basisForms s
          val d = #dimVal s
        in
          if d = 0 then []
          else
            let
              val cf = charFieldOf (g, chi)
              val bSturm = Int.max (d + 8, sturmBoundRaw (n, w) + 4)
              val bsCoefs = List.map (fn f => ensureCoefs (f, bSturm)) bs
            in
              if #isRat cf then
                let
                  val badRows = List.mapPartial (fn idx =>
                    let val rem = ((signTot * idx) mod 4 + 4) mod 4
                    in
                      if rem = 2 orelse rem = 3 then
                        SOME (Vector.tabulate (d, fn c => RatPoly.coeff (Vector.sub (List.nth (bsCoefs, c), idx), 0)))
                      else NONE
                    end) (List.tabulate (bSturm + 1, fn i => i))
                in
                  if List.null badRows then bs
                  else
                    let
                      val ker = RatMat.rightKer (RatMat.fromRows (Vector.fromList badRows))
                      val nCols = RatMat.cols ker
                    in
                      List.tabulate (nCols, fn c =>
                        linear (bs, List.tabulate (d, fn r => RatMat.sub (ker, r, c))))
                    end
                end
              else
                let
                  val badRows = List.mapPartial (fn idx =>
                    let val rem = ((signTot * idx) mod 4 + 4) mod 4
                    in
                      if rem = 2 orelse rem = 3 then
                        SOME (Vector.tabulate (d, fn c => Vector.sub (List.nth (bsCoefs, c), idx)))
                      else NONE
                    end) (List.tabulate (bSturm + 1, fn i => i))
                in
                  if List.null badRows then bs
                  else
                    let
                      val ker = fastKerCF (cf, Vector.fromList badRows)
                      val nCols = if Vector.length ker = 0 then 0 else Vector.length (Vector.sub (ker, 0))
                    in
                      List.tabulate (nCols, fn c =>
                        linearCF (cf, p, bs, List.tabulate (d, fn r => Vector.sub (Vector.sub (ker, r), c))))
                    end
                end
            end
        end
    end

  fun kohnenBijection (Space s) : RatMat.t =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if isIntegralWeight w orelse Rational.< (w, Rational.make (i3, i2)) orelse n mod 4 <> 0 then
        MathError.raiseError (MathError.Domain, "ModForm.kohnenBijection",
          "requires half-integral weight >= 3/2 and 4 | N")
      else
        let
          val mDiv4 = n div 4
        in
          if ArithFn.moebius (IntInf.fromInt mDiv4) = 0 then
            MathError.raiseError (MathError.Domain, "ModForm.kohnenBijection",
              "Kohnen bijection requires N/4 to be squarefree")
          else if not (#isRat (charFieldOf (g, chi))) then
            MathError.raiseError (MathError.Unsupported, "ModForm.kohnenBijection",
              "Kohnen bijection requires rational/quadratic character")
          else
            let
              val chiSgn = kohnenSign (n, w, g, chi)
              val kPlus = kohnenBasis (Space s)
              val r = List.length kPlus
            in
              if r = 0 then RatMat.identity 0
              else
                let
                  val m = (twoWeight w - 1) div 2
                  val k2 = 2 * m
                  val chiSqFull = ZnStar.charMul (g, chi, chi)
                  val (g2, chi2) = restrictChar (g, chiSqFull, mDiv4)
                  val (_, chiBase) =
                    if chiSgn = 1 then (g, chi)
                    else mulChars (n, (g, chi), kroneckerChar (IntInf.~ i4, n))
                  val (gM, chiM) = restrictChar (g, chiBase, mDiv4)
                  val p2 = {level = mDiv4, weight = Rational.fromInt k2, nebentypus = (g2, chi2)}
                  val sp2 = buildSpace (p2, Cuspidal)
                  val Space s2 = sp2
                  val bs2 = #basisForms s2
                  val d2 = #dimVal s2
                  val bSturm = Int.max (d2 + 6, sturmBoundRaw (mDiv4, Rational.fromInt k2) + 4)
                  val bs2Mat = ratMatFromColVecs (List.map (fn bf =>
                    Vector.tabulate (bSturm, fn i => RatPoly.coeff (Vector.sub (ensureCoefs (bf, bSturm), i + 1), 0))) bs2, bSturm)
                  val sgnMInt = if m mod 2 = 0 then 1 else ~1
                  val signTot = chiSgn * sgnMInt
                  val signTotInf = IntInf.fromInt signTot
                  fun shimMatForT (t : int) : RatMat.t option =
                    let
                      val tInf = IntInf.fromInt t
                      val dShim = IntInf.* (signTotInf, tInf)
                      val cols = List.map (fn kf =>
                        let
                          val bStInf = IntInf.fromInt bSturm
                          val maxA = safeToInt ("ModForm.kohnenBijection", IntInf.* (tInf, IntInf.* (bStInf, bStInf)))
                          val aVec = ensureCoefs (kf, maxA)
                        in
                          Vector.tabulate (bSturm, fn i =>
                            let
                              val nn = i + 1
                              val ds = FactorInt.divisors (IntInf.fromInt nn)
                            in
                              Vector.foldl (fn (d, acc) =>
                                let
                                  val qD = nn div IntInf.toInt d
                                  val qDInf = IntInf.fromInt qD
                                  val kr = ArithFn.kronecker (dShim, d)
                                in
                                  if kr = 0 orelse FactorInt.gcd (d, IntInf.fromInt mDiv4) <> i1 then acc
                                  else
                                    let
                                      val cRat = ZnStar.charEvalRat (gM, chiM, d)
                                      val chiR = if Rational.isZero cRat then Rational.one else Rational.fromInt ~1
                                      val aIdx = safeToInt ("ModForm.kohnenBijection", IntInf.* (tInf, IntInf.* (qDInf, qDInf)))
                                      val cK = RatPoly.coeff (Vector.sub (aVec, aIdx), 0)
                                      val mult = Rational.* (chiR, Rational.fromIntInf (IntInf.* (IntInf.fromInt kr, powInf (d, m - 1))))
                                    in
                                      Rational.+ (acc, Rational.* (mult, cK))
                                    end
                                end) Rational.zero ds
                            end)
                        end) kPlus
                      val rhs = ratMatFromColVecs (cols, bSturm)
                    in
                      ratSolveRectRight (bs2Mat, rhs)
                    end
                  fun findInvertible (t, accMatOpt, wIdx) =
                    if t > 50 then
                      MathError.raiseError (MathError.Domain, "ModForm.kohnenBijection",
                        "failed to find invertible Shimura combination")
                    else if ArithFn.moebius (IntInf.fromInt t) = 0 orelse
                            ((signTot * t) mod 4 + 4) mod 4 <> 1 then
                      findInvertible (t + 1, accMatOpt, wIdx)
                    else
                      case shimMatForT t of
                        NONE => findInvertible (t + 1, accMatOpt, wIdx)
                      | SOME mT =>
                          let
                            val comb =
                              case accMatOpt of
                                NONE => mT
                              | SOME prev => RatMat.add (prev, RatMat.scale (Rational.fromInt (wIdx + 1), mT))
                          in
                            if not (Rational.isZero (RatMat.det comb)) then
                              Option.valOf (RatMat.solveRightOpt (comb, RatMat.identity r))
                            else findInvertible (t + 1, SOME comb, wIdx + 1)
                          end
                in
                  findInvertible (1, NONE, 0)
                end
            end
        end
    end

  fun kohnenEigenBasis (Space s, plusBasis : form list) : form list =
    if List.null plusBasis then []
    else
      let
        val p = #params s
        val n = #level p
        val w = #weight p
        val (g, chi) = #nebentypus p
        val mDiv4 = n div 4
        val _ = kohnenSign (n, w, g, chi)
        val cf = charFieldOf (g, chi)
      in
        if ArithFn.moebius (IntInf.fromInt mDiv4) <> 0 andalso #isRat cf andalso
           List.length plusBasis = List.length (kohnenBasis (Space s)) then
          (* Use Kohnen bijection with S_{2k-1}^{new}(N/4, chi^2) *)
          let
            val m = (twoWeight w - 1) div 2
            val k2 = 2 * m
            val chiSqFull = ZnStar.charMul (g, chi, chi)
            val (g2, chi2) = restrictChar (g, chiSqFull, mDiv4)
            val sp2Full = buildSpace ({level = mDiv4, weight = Rational.fromInt k2, nebentypus = (g2, chi2)}, Cuspidal)
            val sp2New = buildSpace ({level = mDiv4, weight = Rational.fromInt k2, nebentypus = (g2, chi2)}, NewCuspidal)
            val eigs2 = eigenBasis sp2New
            val bij = kohnenBijection (Space s)
            val r = List.length plusBasis
            val b2Sturm = sturmBoundRaw (mDiv4, Rational.fromInt k2) + 4
            val Space s2F = sp2Full
            val bs2Mat = ratMatFromColVecs (List.map (fn bf =>
              Vector.tabulate (b2Sturm + 1, fn i => RatPoly.coeff (Vector.sub (ensureCoefs (bf, b2Sturm), i), 0)))
              (#basisForms s2F), b2Sturm + 1)
            val plusArr = Vector.fromList plusBasis
          in
            List.map (fn ef =>
              let
                val (_, fpEf) = params ef
                val deg = Int.max (1, IntPoly.degree fpEf)
                val efCs = ensureCoefs (ef, b2Sturm)
                val rhs = ratMatFromColVecs (List.tabulate (deg, fn j =>
                  Vector.tabulate (b2Sturm + 1, fn i => RatPoly.coeff (Vector.sub (efCs, i), j))), b2Sturm + 1)
                val v2 = Option.valOf (ratSolveRectRight (bs2Mat, rhs))
                val vK = RatMat.mul (bij, v2)
                fun gen (maxOut : int) : RatPoly.t vector =
                  let
                    val pCoefs = Vector.map (fn pf => ensureCoefs (pf, maxOut)) plusArr
                  in
                    Vector.tabulate (maxOut + 1, fn idx =>
                      RatPoly.fromCoeffs (Vector.tabulate (deg, fn j =>
                        List.foldl (fn (i, acc) =>
                          Rational.+ (acc, Rational.* (RatMat.sub (vK, i, j),
                                                       RatPoly.coeff (Vector.sub (Vector.sub (pCoefs, i), idx), 0))))
                          Rational.zero (List.tabulate (r, fn i => i)))))
                  end
              in
                makeForm (p, fpEf, "KohnenEigen(" ^ Int.toString n ^ ")", NONE, gen)
              end) eigs2
          end
        else
          (* Direct splitting of plusBasis under T_{p^2} *)
          let
            val d = List.length plusBasis
            val subSp = Space {
              params = p, kind = #kind s, dimVal = d,
              basisForms = plusBasis, newForms = [], oldParts = [], eisForms = []
            }
          in
            #forms (splitSpaceInternal (subSp, NONE))
          end
      end

  (* ---- Weight-1 Galois projective representations (`galoisType`, `galoisProjRep`) ---- *)

  fun weight1ProjectiveOrders (prec : int, p : params, f : form, maxPrime : int)
        : (int * int * Rational.t) list =
    let
      val n = #level p
      val (g, chi) = #nebentypus p
      val root = canonicalFormRoot (prec, f)
      val twoPi = RealConst.tau prec
      val cs = ensureCoefs (f, maxPrime)
      fun collect (pCur, acc) =
        if pCur > maxPrime then List.rev acc
        else if n mod pCur = 0 orelse not (Prime.isPrime (IntInf.fromInt pCur)) then collect (pCur + 1, acc)
        else
          let
            val ap = evalPolyAtComplex (prec, Vector.sub (cs, pCur), root)
            val cP = evalChiComplex (prec, g, chi, IntInf.fromInt pCur, 1)
            val uP = ComplexBall.divide prec (ComplexBall.mul prec (ap, ap), cP)
            val uRe = RealBall.toReal (ComplexBall.re uP)
            val ord =
              if Real.abs uRe < 1.0e~6 then 2
              else if Real.abs (uRe - 4.0) < 1.0e~6 then 1
              else if Real.abs (uRe - 1.0) < 1.0e~6 then 3
              else if Real.abs (uRe - 2.0) < 1.0e~6 then 4
              else
                let
                  val cosVal = RealBall.divide prec (RealBall.sub prec (ComplexBall.re uP, RealBall.fromInt 2), RealBall.fromInt 2)
                  val clamped =
                    let val cv = RealBall.toReal cosVal
                    in if cv > 1.0 then RealBall.one else if cv < ~1.0 then RealBall.neg RealBall.one else cosVal end
                  val ang = RealBall.divide prec (RealElem.acos prec clamped, twoPi)
                  val qAng = BallAnalysis.bestAppr (ang, IntInf.fromInt 2000)
                in
                  IntInf.toInt (Rational.den qAng)
                end
            val krChi =
              if Real.abs (uRe - 2.0) < 1.0e~6 then 4 else ord
            val _ = krChi
          in
            collect (pCur + 1, (pCur, ord, Rational.zero) :: acc)
          end
    in
      collect (2, [])
    end

  fun findDihedralDiscriminants (p : params, f : form) : IntInf.int list =
    let
      val n = #level p
      val divsN = FactorInt.divisors (IntInf.fromInt n)
      val cands = List.concat (List.mapPartial (fn dInf =>
        let val dAbs = IntInf.abs dInf
        in
          if dAbs <= i2 then NONE
          else
            let
              val posD = if ArithFn.isFundamental dAbs then [dAbs] else []
              val negD = if ArithFn.isFundamental (IntInf.~ dAbs) then [IntInf.~ dAbs] else []
            in
              SOME (posD @ negD)
            end
        end) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i))))
      val bChk = Int.max (sturmBoundRaw (n, Rational.one) + 12, 48)
      val vs = ensureCoefs (f, bChk)
      fun isDih d =
        let
          fun chk q =
            if q > bChk then true
            else if gcdInt (q, n) = 1 andalso Prime.isPrime (IntInf.fromInt q) andalso
                    ArithFn.kronecker (d, IntInf.fromInt q) = ~1 then
              RatPoly.isZero (Vector.sub (vs, q)) andalso chk (q + 1)
            else chk (q + 1)
        in
          chk 2
        end
    in
      List.filter isDih cands
    end

  fun galoisType (Space s, f : form) : string =
    let
      val p = #params s
      val w = #weight p
    in
      if w <> Rational.one then
        MathError.raiseError (MathError.Domain, "ModForm.galoisType",
          "Galois projective representation requires weight 1")
      else
        let
          val prec = 80
          val dihDiscs = findDihedralDiscriminants (p, f)
          val maxP = Int.max (sturmBoundRaw (#level p, Rational.one) + 16, 68)
          val orders = weight1ProjectiveOrders (prec, p, f, maxP)
        in
          if not (List.null dihDiscs) then
            if List.length dihDiscs >= 3 then "D_2"
            else
              let
                val d = List.hd dihDiscs
                val lcmOrd = List.foldl (fn ((q, ord, _), acc) =>
                  if ArithFn.kronecker (d, IntInf.fromInt q) = 1 then lcmInt (acc, ord)
                  else acc) 1 orders
              in
                "D_" ^ Int.toString (Int.max (2, lcmOrd))
              end
          else
            let
              val has5 = List.exists (fn (_, ord, _) => ord = 5) orders
              val has4 = List.exists (fn (_, ord, _) => ord = 4) orders
            in
              if has5 then "A_5"
              else if has4 then "S_4"
              else "A_4"
            end
        end
    end

  fun galoisProjRep (Space s, f : form) : IntPoly.t =
    let
      val p = #params s
      val n = #level p
      val w = #weight p
    in
      if w <> Rational.one then
        MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep",
          "Galois projective representation requires weight 1")
      else
        let
          val prec = 80
          val gType = galoisType (Space s, f)
          val maxP = Int.max (sturmBoundRaw (n, Rational.one) + 24, 110)
          val orders = weight1ProjectiveOrders (prec, p, f, maxP)
          (* Check order of ray class element `coords` modulo row-HNF subgroup `sub` *)
          fun elementOrderModSub (rBnr : Bnr.t, sub : AbelianGroup.subgroup, coords : IntInf.int list) : int =
            let
              val hRows = #hnfRows sub
              val rLen = Vector.length hRows
            in
              if rLen = 0 then 1
              else
                let
                  val hMat = RatMat.fromRows (Vector.map (Vector.map Rational.fromIntInf) hRows)
                  val cRow = RatMat.fromRows (Vector.fromList [Vector.fromList (List.map Rational.fromIntInf coords)])
                in
                  case RatMat.inverseImage (hMat, cRow) of
                    NONE => 0
                  | SOME sol =>
                      let
                        val lcmD = List.foldl (fn (j, acc) =>
                          FactorInt.lcm (acc, Rational.den (RatMat.sub (sol, 0, j)))) i1 (List.tabulate (rLen, fn j => j))
                      in
                        IntInf.toInt lcmD
                      end
                end
            end
          (* Match a ray class subgroup `sub` over quadratic/cubic field against Frobenius orders *)
          fun searchBnrSubgroup (nfK : Nf.t, bnfK : Bnf.t, degSub : IntInf.int, checkCyclic : bool,
                                 modIdeals : Ideal.t list, testPrimeFn : (Bnr.t * AbelianGroup.subgroup -> bool))
                : (Bnr.t * AbelianGroup.subgroup) option =
            let
              val (r1, _) = Nf.sign nfK
              val archZero = Vector.tabulate (r1, fn _ => false)
              val archAll = Vector.tabulate (r1, fn _ => true)
              val archList = if r1 = 0 then [archZero] else [archZero, archAll]
              fun tryPair [] = NONE
                | tryPair ((idl, arch) :: rest) =
                    let
                      val r = Bnr.init (bnfK, (idl, arch), true)
                      val clGrp = Bnr.group r
                    in
                      if IntInf.mod (AbelianGroup.order clGrp, degSub) <> i0 then tryPair rest
                      else
                        let
                          val subs = AbelianGroup.subgroupList {bound = SOME degSub, exactIndex = true} clGrp
                          val rLen = List.length (AbelianGroup.invariants clGrp)
                          fun okSub sub =
                            if not (Bnr.isGalois (r, sub)) then false
                            else if checkCyclic then
                              (* Check cyclic quotient: exists basis vector e_i of order degSub *)
                              let
                                val hasGen = List.exists (fn i =>
                                  let val ei = List.tabulate (rLen, fn j => if i = j then i1 else i0)
                                  in IntInf.fromInt (elementOrderModSub (r, sub, ei)) = degSub end)
                                  (List.tabulate (rLen, fn i => i))
                              in
                                hasGen andalso testPrimeFn (r, sub)
                              end
                            else
                              (* C_2 x C_2: every basis vector has order dividing 2 *)
                              let
                                val isV4 = List.all (fn i =>
                                  let val ei = List.tabulate (rLen, fn j => if i = j then i1 else i0)
                                  in elementOrderModSub (r, sub, ei) <= 2 end)
                                  (List.tabulate (rLen, fn i => i))
                              in
                                isV4 andalso testPrimeFn (r, sub)
                              end
                        in
                          case List.find okSub subs of
                            SOME subFound => SOME (r, subFound)
                          | NONE => tryPair rest
                        end
                    end
              val pairs = List.concat (List.map (fn idl => List.map (fn arch => (idl, arch)) archList) modIdeals)
            in
              tryPair pairs
            end
          fun evalRpInNf (nfDst : Nf.t, rp : RatPoly.t, xElt : Nf.elt) : Nf.elt =
            let
              val d = RatPoly.degree rp
              fun go (i, acc) =
                if i < 0 then acc
                else
                  let val ci = Nf.algToBasis (nfDst, RatPoly.const (RatPoly.coeff (rp, i)))
                  in go (i - 1, Nf.eltAdd (nfDst, Nf.eltMul (nfDst, acc, xElt), ci)) end
            in
              if d < 0 then Nf.zero nfDst else go (d, Nf.zero nfDst)
            end
          fun relPolysToAbs (nfBase : Nf.t, polys : Nf.elt PolyCtx.poly list) : IntPoly.t =
            case polys of
              [] => MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep", "empty classField")
            | [rel1] => #absPoly (Rnf.equation (nfBase, rel1))
            | rel1 :: rest =>
                let
                  val {absPoly = p1, baseRoot = zIn1, shift = _} = Rnf.equation (nfBase, rel1)
                  fun foldExt (nfCur, baseInCurRp, curPoly, []) = curPoly
                    | foldExt (nfCur, baseInCurRp, _, rNext :: tl) =
                        let
                          val baseInCurElt = Nf.algToBasis (nfCur, baseInCurRp)
                          val rLifted = Vector.map (fn c =>
                            evalRpInNf (nfCur, Nf.basisToAlg (nfBase, c), baseInCurElt)) rNext
                          val {absPoly = pNext, baseRoot = curInNextRp, shift = _} = Rnf.equation (nfCur, rLifted)
                        in
                          if List.null tl then pNext
                          else
                            let
                              val nfNext = Nf.init {poly = pNext, prec = 64, partialMaxOrder = true}
                              val curInNextElt = Nf.algToBasis (nfNext, curInNextRp)
                              val baseInNextElt = evalRpInNf (nfNext, baseInCurRp, curInNextElt)
                            in
                              foldExt (nfNext, Nf.basisToAlg (nfNext, baseInNextElt), pNext, tl)
                            end
                        end
                  val nf1 = Nf.init {poly = p1, prec = 64, partialMaxOrder = true}
                in
                  foldExt (nf1, zIn1, p1, rest)
                end
          (* Direct F_2 S-unit Kummer-Selmer construction for V_4 = C_2 x C_2 over K_3 (A_4) or K_6 (S_4) *)
          fun findUnitsByRed (nfK : Nf.t) : Nf.elt list =
            let
              val (r1, r2) = Nf.sign nfK
              val m = r1 + r2
              val discK = IntInf.abs (Nf.fieldDisc nfK)
              val oneIdl = Ideal.fromInt (nfK, i1)
              val negOne = Nf.eltSub (nfK, Nf.zero nfK, Nf.one nfK)
              fun isUnit x = Rational.abs (Nf.eltNorm (nfK, x)) = Rational.one
              fun collectTestPrs (q, acc) =
                if List.length acc >= 6 then List.rev acc
                else if Prime.isPrime (IntInf.fromInt q) andalso IntInf.mod (discK, IntInf.fromInt q) <> i0 then
                  let
                    val prs = Ideal.primeDec (nfK, IntInf.fromInt q, NONE)
                    val okPrs = List.filter (fn pr =>
                      IntInf.mod (Rational.num (Ideal.norm (nfK, Ideal.fromPrime (nfK, pr))), i2) = i1) prs
                  in
                    collectTestPrs (q + 2, okPrs @ acc)
                  end
                else collectTestPrs (q + 2, acc)
              val chkPrs = List.map (fn pr =>
                let
                  val idlP = Ideal.fromPrime (nfK, pr)
                  val normP = Rational.num (Ideal.norm (nfK, idlP))
                  val expP = IntInf.div (IntInf.- (normP, i1), i2)
                  val prHnf = #1 (Ideal.toMatrix idlP)
                in
                  (expP, prHnf)
                end) (collectTestPrs (3, []))
              fun powMod (x, expInf, prHnf) =
                let
                  fun loop (e, base, acc) =
                    if e = i0 then acc
                    else
                      let
                        val acc' = if IntInf.mod (e, i2) = i1 then
                                     Nf.eltReduce (nfK, Nf.eltMul (nfK, acc, base), prHnf)
                                   else acc
                        val eNext = IntInf.div (e, i2)
                      in
                        if eNext = i0 then acc'
                        else loop (eNext, Nf.eltReduce (nfK, Nf.eltMul (nfK, base, base), prHnf), acc')
                      end
                in
                  loop (expInf, Nf.eltReduce (nfK, x, prHnf), Nf.one nfK)
                end
              fun unitSigVec (u : Nf.elt) : int array =
                let
                  val sv = Nf.eltSign (nfK, u)
                  val sBits = List.tabulate (r1, fn i => if Vector.sub (sv, i) < 0 then 1 else 0)
                  val pBits = List.map (fn (expP, prHnf) =>
                    let
                      val res = powMod (u, expP, prHnf)
                      val diff = Nf.eltReduce (nfK, Nf.eltSub (nfK, res, Nf.one nfK), prHnf)
                    in
                      if Vector.all Rational.isZero (Nf.toCoords diff) then 0 else 1
                    end) chkPrs
                in
                  Array.fromList (sBits @ pBits)
                end
              val pivTable : (int * int array) list ref = ref []
              val keptUnits : Nf.elt list ref = ref []
              fun tryInsert (u : Nf.elt, keepIt : bool) : unit =
                let
                  val row = unitSigVec u
                  val len = Array.length row
                  val () = List.app (fn (pc, pRow) =>
                    if Array.sub (row, pc) = 1 then
                      let
                        fun xorJ j =
                          if j >= len then ()
                          else (Array.update (row, j, (Array.sub (row, j) + Array.sub (pRow, j)) mod 2);
                                xorJ (j + 1))
                      in
                        xorJ 0
                      end
                    else ()) (!pivTable)
                  fun firstOne j =
                    if j >= len then NONE
                    else if Array.sub (row, j) = 1 then SOME j
                    else firstOne (j + 1)
                in
                  case firstOne 0 of
                    NONE => ()
                  | SOME pc =>
                      (pivTable := (!pivTable) @ [(pc, row)];
                       if keepIt then keptUnits := u :: (!keptUnits) else ())
                end
              val () = tryInsert (negOne, false)
              fun walk (idlCur, accElts, wVec, steps, visited) =
                if steps >= 12 orelse List.length (!keptUnits) >= m - 1 then ()
                else
                  let
                    val (nextIdl, fac) = Ideal.red (nfK, idlCur, SOME wVec)
                    val nextProd = Nf.eltMul (nfK, accElts, fac)
                    val key = (Ideal.norm (nfK, nextIdl), Ideal.toMatrix nextIdl)
                  in
                    if #1 key = Rational.one then
                      if isUnit nextProd then tryInsert (nextProd, true) else ()
                    else
                      case List.find (fn (k', _) => k' = key) visited of
                        SOME (_, prevProd) =>
                          let val u = Nf.eltDiv (nfK, nextProd, prevProd)
                          in if isUnit u then tryInsert (u, true) else () end
                      | NONE =>
                          walk (nextIdl, nextProd, wVec, steps + 1, (key, nextProd) :: visited)
                  end
              fun runW wVec =
                if List.length (!keptUnits) >= m - 1 then ()
                else walk (oneIdl, Nf.one nfK, wVec, 0, [((Rational.one, Ideal.toMatrix oneIdl), Nf.one nfK)])
              val () = List.app (fn idx =>
                runW (Vector.tabulate (m, fn i => if i = idx then RealBall.fromInt ~3 else RealBall.zero)))
                (List.tabulate (m, fn i => i))
              val () = List.app (fn idx =>
                runW (Vector.tabulate (m, fn i => if i = idx then RealBall.fromInt 3 else RealBall.zero)))
                (List.tabulate (m, fn i => i))
              val () = List.app (fn i =>
                List.app (fn j =>
                  if i < j then
                    runW (Vector.tabulate (m, fn k =>
                      if k = i orelse k = j then RealBall.fromInt ~3 else RealBall.zero))
                  else ()) (List.tabulate (m, fn x => x)))
                (List.tabulate (m, fn x => x))
            in
              List.rev (!keptUnits)
            end

          fun idealGenByRed (nfK : Nf.t, idlP : Ideal.t) : Nf.elt option =
            let
              fun tryPow e =
                if e > 9 then NONE
                else
                  let
                    val idlE = Ideal.pow (nfK, idlP, IntInf.fromInt e)
                    val (rIdl, fac) = Ideal.red (nfK, idlE, NONE)
                  in
                    if Ideal.norm (nfK, rIdl) = Rational.one then
                      SOME (Nf.eltDiv (nfK, Nf.one nfK, fac))
                    else tryPow (e + 2)
                  end
            in
              tryPow 1
            end

          fun findV4BySUnits (nfK : Nf.t, primeDivs : IntInf.int list) : IntPoly.t =
            let
              val degK = Nf.degree nfK
              val (r1, _) = Nf.sign nfK
              val discK = IntInf.abs (Nf.fieldDisc nfK)
              val negOne = Nf.eltSub (nfK, Nf.zero nfK, Nf.one nfK)
              val unitGens = findUnitsByRed nfK
              val primeGens = List.concat (List.map (fn q =>
                let val prs = Ideal.primeDec (nfK, q, NONE)
                in List.mapPartial (fn pr => idealGenByRed (nfK, Ideal.fromPrime (nfK, pr))) prs end) primeDivs)
              val sGens = negOne :: (unitGens @ primeGens)
              val nGens = Int.min (16, List.length sGens)
              val sVec = Vector.tabulate (nGens, fn i => List.nth (sGens, i))
              fun collectSplits ([], acc) = List.rev acc
                | collectSplits ((q, ord, _) :: rest, acc) =
                    if IntInf.mod (discK, IntInf.fromInt q) = i0 orelse q <= 2 then
                      collectSplits (rest, acc)
                    else if ord <> 1 andalso ord <> 2 then
                      collectSplits (rest, acc)
                    else
                      let val prs = Ideal.primeDec (nfK, IntInf.fromInt q, NONE)
                      in
                        if List.length prs = degK then
                          let val nextAcc = (q, ord, prs) :: acc
                          in
                            if List.length nextAcc >= 7 then List.rev nextAcc
                            else collectSplits (rest, nextAcc)
                          end
                        else collectSplits (rest, acc)
                      end
              val splitInit = collectSplits (orders, [])
              val split160 =
                if List.length splitInit >= 4 then splitInit
                else collectSplits (weight1ProjectiveOrders (prec, p, f, 160), [])
              val splitQs =
                if List.length split160 >= 4 then split160
                else collectSplits (weight1ProjectiveOrders (prec, p, f, 250), [])
              fun powModIdeal (x, expInf, prHnf) =
                let
                  fun loop (e, base, acc) =
                    if e = i0 then acc
                    else
                      let
                        val acc' = if IntInf.mod (e, i2) = i1 then
                                     Nf.eltReduce (nfK, Nf.eltMul (nfK, acc, base), prHnf)
                                   else acc
                        val eNext = IntInf.div (e, i2)
                      in
                        if eNext = i0 then acc'
                        else loop (eNext, Nf.eltReduce (nfK, Nf.eltMul (nfK, base, base), prHnf), acc')
                      end
                in
                  loop (expInf, Nf.eltReduce (nfK, x, prHnf), Nf.one nfK)
                end
              fun isZeroElt e = Vector.all Rational.isZero (Nf.toCoords e)
              fun popCnt (w : Word.word) : int =
                let
                  fun go (x, acc) =
                    if x = 0w0 then acc
                    else go (Word.>> (x, 0w1), acc + (if Word.andb (x, 0w1) = 0w1 then 1 else 0))
                in
                  go (w, 0)
                end
              val nSplits = List.length splitQs
              val ordVec = Vector.fromList (List.map #2 splitQs)
              val bitMat = Vector.tabulate (nGens, fn j =>
                let val g = Vector.sub (sVec, j)
                in
                  Vector.fromList (List.map (fn (_, _, prs) =>
                    let
                      fun buildMask ([], _, mAcc) = mAcc
                        | buildMask (pr :: restP, bitW, mAcc) =
                            let
                              val idlP = Ideal.fromPrime (nfK, pr)
                              val normP = Rational.num (Ideal.norm (nfK, idlP))
                              val expP = IntInf.div (IntInf.- (normP, i1), i2)
                              val prHnf = #1 (Ideal.toMatrix idlP)
                              val res = powModIdeal (g, expP, prHnf)
                              val diff = Nf.eltReduce (nfK, Nf.eltSub (nfK, res, Nf.one nfK), prHnf)
                              val nextM = if isZeroElt diff then mAcc else Word.orb (mAcc, bitW)
                            in
                              buildMask (restP, Word.<< (bitW, 0w1), nextM)
                            end
                    in
                      buildMask (prs, 0w1, 0w0)
                    end) splitQs)
                end)
              val signMasks = Vector.tabulate (nGens, fn j =>
                let val sv = Nf.eltSign (nfK, Vector.sub (sVec, j))
                in
                  List.foldl (fn (i, mAcc) =>
                    if Vector.sub (sv, i) < 0 then Word.orb (mAcc, Word.<< (0w1, Word.fromInt i))
                    else mAcc) 0w0 (List.tabulate (r1, fn i => i))
                end)
              val ordExp = (2 * degK) div 3
              val fullSignMask = if r1 = 0 then 0w0 else Word.- (Word.<< (0w1, Word.fromInt r1), 0w1)
              val accCands : (int * Word.word * Word.word vector) list ref = ref []
              val patZero = Vector.tabulate (nSplits, fn _ => 0w0)
              fun okPatVec pat =
                let
                  fun chk k =
                    if k >= nSplits then true
                    else
                      let
                        val c = popCnt (Vector.sub (pat, k))
                        val oK = Vector.sub (ordVec, k)
                      in
                        (if oK = 1 then c = 0 else c = ordExp) andalso chk (k + 1)
                      end
                in
                  chk 0
                end
              fun dfsMasks (j : int, m : int, sMask : Word.word, pat : Word.word vector) : unit =
                if j >= nGens then
                  if m > 0 andalso (r1 = 0 orelse sMask <> 0w0) andalso okPatVec pat then
                    accCands := (m, sMask, pat) :: (!accCands)
                  else ()
                else
                  let
                    val () = dfsMasks (j + 1, m, sMask, pat)
                    val m1 = m + Word.toInt (Word.<< (0w1, Word.fromInt j))
                    val s1 = Word.xorb (sMask, Vector.sub (signMasks, j))
                    val rowJ = Vector.sub (bitMat, j)
                    val pat1 = Vector.tabulate (nSplits, fn k =>
                      Word.xorb (Vector.sub (pat, k), Vector.sub (rowJ, k)))
                  in
                    dfsMasks (j + 1, m1, s1, pat1)
                  end
              val () = dfsMasks (0, 0, 0w0, patZero)
              val candsRaw = List.rev (!accCands)
              fun okPair ((m1, s1, p1), (m2, s2, p2)) =
                m1 <> m2 andalso
                (r1 = 0 orelse Word.orb (s1, s2) = fullSignMask) andalso
                let
                  fun chk k =
                    if k >= nSplits then true
                    else if Vector.sub (ordVec, k) = 1 then chk (k + 1)
                    else
                      let val xk = Word.xorb (Vector.sub (p1, k), Vector.sub (p2, k))
                      in xk <> 0w0 andalso popCnt xk = ordExp andalso chk (k + 1) end
                in
                  chk 0 andalso List.exists (fn k => Vector.sub (p1, k) <> Vector.sub (p2, k))
                                 (List.tabulate (nSplits, fn k => k))
                end
              fun alphaOfMask m =
                let val mw = Word.fromInt m
                in
                  List.foldl (fn (j, acc) =>
                    if Word.andb (mw, Word.<< (0w1, Word.fromInt j)) <> 0w0 then
                      Nf.eltMul (nfK, acc, Vector.sub (sVec, j))
                    else acc) (Nf.one nfK) (List.tabulate (nGens, fn j => j))
                end
              fun eltWeight (e : Nf.elt) : IntInf.int =
                let
                  val cs = Nf.toCoords e
                  val n = Vector.length cs
                  fun go (i, acc) =
                    if i >= n then acc
                    else
                      let val qv = Vector.sub (cs, i)
                      in go (i + 1, IntInf.+ (acc, IntInf.+ (IntInf.abs (Rational.num qv), Rational.den qv))) end
                in
                  go (0, i0)
                end
              val unitSqPairs = List.map (fn u =>
                let val u2 = Nf.eltMul (nfK, u, u)
                in (u2, Nf.eltDiv (nfK, Nf.one nfK, u2)) end) unitGens
              fun reduceByUnitSquares (e : Nf.elt) : Nf.elt =
                let
                  fun pass (cur, curW) =
                    let
                      fun tryUnits ([], best, bestW, changed) = (best, bestW, changed)
                        | tryUnits ((u2, u2Inv) :: rest, best, bestW, changed) =
                            let
                              val c1 = Nf.eltMul (nfK, best, u2)
                              val w1 = eltWeight c1
                              val c2 = Nf.eltMul (nfK, best, u2Inv)
                              val w2 = eltWeight c2
                            in
                              if IntInf.< (w1, bestW) andalso IntInf.<= (w1, w2) then
                                tryUnits (rest, c1, w1, true)
                              else if IntInf.< (w2, bestW) then
                                tryUnits (rest, c2, w2, true)
                              else
                                tryUnits (rest, best, bestW, changed)
                            end
                      val (nxt, nxtW, ch) = tryUnits (unitSqPairs, cur, curW, false)
                    in
                      if ch then pass (nxt, nxtW) else nxt
                    end
                in
                  pass (e, eltWeight e)
                end
              val candsScored =
                let
                  fun maskPop (m : int) : int =
                    let
                      fun go (x, acc) = if x = 0 then acc else go (x div 2, acc + (x mod 2))
                    in go (m, 0) end
                  fun sortByPop [] = []
                    | sortByPop (x :: xs) =
                        let
                          val px = maskPop (#1 x)
                          fun ins (y, py, []) = [y]
                            | ins (y, py, z :: zs) =
                                if py <= maskPop (#1 z) then y :: z :: zs else z :: ins (y, py, zs)
                        in ins (x, px, sortByPop xs) end
                  val sortedRaw = sortByPop candsRaw
                  val topRaw = if List.length sortedRaw > 20 then List.take (sortedRaw, 20) else sortedRaw
                  fun insSort [] = []
                    | insSort (x :: xs) =
                        let
                          fun ins (y, []) = [y]
                            | ins (y, z :: zs) = if IntInf.<= (#4 y, #4 z) then y :: z :: zs else z :: ins (y, zs)
                        in
                          ins (x, insSort xs)
                        end
                in
                  insSort (List.map (fn c as (m, sM, pat) =>
                    let
                      val a = reduceByUnitSquares (alphaOfMask m)
                    in
                      (m, sM, pat, eltWeight a, a)
                    end) topRaw)
                end
              fun collectPairs ([], _, acc) = List.rev acc
                | collectPairs (c1 :: rest, limit, acc) =
                    if List.length acc >= limit then List.rev acc
                    else
                      let
                        val a1 = #5 c1
                        val c1T = (#1 c1, #2 c1, #3 c1)
                        val matches = List.filter (fn c2 => okPair (c1T, (#1 c2, #2 c2, #3 c2))) rest
                        fun takeM ([], accIn) = accIn
                          | takeM (c2 :: ms, accIn) =
                              if List.length accIn >= limit then accIn
                              else takeM (ms, (a1, #5 c2) :: accIn)
                      in
                        collectPairs (rest, limit, takeM (matches, acc))
                      end
              val validPairs0 = collectPairs (candsScored, 6, [])
              val validPairs =
                if not (List.null validPairs0) then validPairs0
                else
                  let
                    val allScored = List.map (fn (m, sM, pat) =>
                      let val a = reduceByUnitSquares (alphaOfMask m)
                      in (m, sM, pat, eltWeight a, a) end) candsRaw
                  in
                    collectPairs (allScored, 4, [])
                  end
              fun normRel4Fast (a1Elt : Nf.elt, a2Elt : Nf.elt) : IntPoly.t =
                let
                  val degT = 4 * degK
                  val tPoly = Nf.pol nfK
                  val rp1 = Nf.basisToAlg (nfK, a1Elt)
                  val rp2 = Nf.basisToAlg (nfK, a2Elt)
                  val negTwoSum = RatPoly.scale (Rational.fromInt ~2, RatPoly.add (rp1, rp2))
                  val diff = RatPoly.sub (rp1, rp2)
                  val (_, sqDiff) = RatPoly.divRem (RatPoly.mul (diff, diff), RatPoly.fromIntPoly tPoly)
                  fun polyDen rp =
                    let val d = RatPoly.degree rp
                    in List.foldl (fn (i, acc) => FactorInt.lcm (acc, Rational.den (RatPoly.coeff (rp, i))))
                         i1 (List.tabulate (d + 1, fn i => i)) end
                  val denAll = FactorInt.lcm (polyDen negTwoSum, polyDen sqDiff)
                  fun modP (x, p) = let val r = IntInf.rem (x, p) in if IntInf.< (r, i0) then IntInf.+ (r, p) else r end
                  fun invP (a, p) = let val {u, ...} = FactorInt.gcdExt (modP (a, p), p) in modP (u, p) end
                  fun polyToModP (rp, p) =
                    Vector.tabulate (degK, fn i =>
                      let val qv = RatPoly.coeff (rp, i)
                      in IntInf.rem (IntInf.* (modP (Rational.num qv, p), invP (Rational.den qv, p)), p) end)
                  fun tModFn p = Vector.tabulate (degK + 1, fn i => modP (IntPoly.coeff (tPoly, i), p))
                  fun mulRingP (aVec, bVec, tMod, p) =
                    let
                      val prod = Array.array (2 * degK, i0)
                      val () = List.app (fn i =>
                        let val ai = Vector.sub (aVec, i)
                        in
                          if ai = i0 then ()
                          else
                            List.app (fn j =>
                              let val cur = Array.sub (prod, i + j)
                                  val nv = IntInf.rem (IntInf.+ (cur, IntInf.* (ai, Vector.sub (bVec, j))), p)
                              in Array.update (prod, i + j, nv) end) (List.tabulate (degK, fn j => j))
                        end) (List.tabulate (degK, fn i => i))
                      fun red k =
                        if k < degK then ()
                        else
                          let val ck = Array.sub (prod, k)
                          in
                            if ck = i0 then red (k - 1)
                            else
                              (List.app (fn j =>
                                 let val subV = IntInf.rem (IntInf.* (ck, Vector.sub (tMod, j)), p)
                                     val cur = Array.sub (prod, k - degK + j)
                                 in Array.update (prod, k - degK + j, modP (IntInf.- (cur, subV), p)) end)
                                 (List.tabulate (degK, fn j => j));
                               Array.update (prod, k, i0);
                               red (k - 1))
                          end
                    in
                      red (2 * degK - 2);
                      Vector.tabulate (degK, fn i => Array.sub (prod, i))
                    end
                  fun detModP (matArr, sz, p) =
                    let
                      fun elim (c, sgnAcc, detAcc) =
                        if c >= sz then modP (IntInf.* (sgnAcc, detAcc), p)
                        else
                          let
                            fun findP r =
                              if r >= sz then NONE
                              else if Array.sub (Array.sub (matArr, r), c) <> i0 then SOME r
                              else findP (r + 1)
                          in
                            case findP c of
                              NONE => i0
                            | SOME piv =>
                                let
                                  val sgn' = if piv = c then sgnAcc else IntInf.~ sgnAcc
                                  val () =
                                    if piv = c then ()
                                    else
                                      let val tmp = Array.sub (matArr, c)
                                      in Array.update (matArr, c, Array.sub (matArr, piv));
                                         Array.update (matArr, piv, tmp) end
                                  val rowC = Array.sub (matArr, c)
                                  val pivV = Array.sub (rowC, c)
                                  val invV = invP (pivV, p)
                                  val () = List.app (fn r =>
                                    if r <= c then ()
                                    else
                                      let val rowR = Array.sub (matArr, r)
                                          val fac = IntInf.rem (IntInf.* (Array.sub (rowR, c), invV), p)
                                      in
                                        if fac = i0 then ()
                                        else List.app (fn j =>
                                          let val subV = IntInf.rem (IntInf.* (fac, Array.sub (rowC, j)), p)
                                          in Array.update (rowR, j, modP (IntInf.- (Array.sub (rowR, j), subV), p)) end)
                                          (List.tabulate (sz - c, fn k => c + k))
                                      end) (List.tabulate (sz, fn r => r))
                                in
                                  elim (c + 1, sgn', IntInf.rem (IntInf.* (detAcc, pivV), p))
                                end
                          end
                    in
                      elim (0, i1, i1)
                    end
                  fun polyModP (s : int, p : IntInf.int) : IntInf.int vector =
                    let
                      val tMod = tModFn p
                      val c2V = polyToModP (negTwoSum, p)
                      val c0V = polyToModP (sqDiff, p)
                      val zBases = Vector.tabulate (degK, fn j =>
                        Vector.tabulate (degK, fn i => if i = j then i1 else i0))
                      fun evalAtX xInt =
                        let
                          val y1 = Vector.tabulate (degK, fn i =>
                            if i = 0 then modP (IntInf.fromInt xInt, p)
                            else if i = 1 then modP (IntInf.fromInt (~s), p)
                            else i0)
                          val y2 = mulRingP (y1, y1, tMod, p)
                          val y4 = mulRingP (y2, y2, tMod, p)
                          val t2 = mulRingP (c2V, y2, tMod, p)
                          val res = Vector.tabulate (degK, fn i =>
                            modP (IntInf.+ (Vector.sub (y4, i), IntInf.+ (Vector.sub (t2, i), Vector.sub (c0V, i))), p))
                          val mat = Array.tabulate (degK, fn _ => Array.array (degK, i0))
                          val () = List.app (fn col =>
                            let val colVec = if col = 0 then res else mulRingP (res, Vector.sub (zBases, col), tMod, p)
                            in
                              List.app (fn row => Array.update (Array.sub (mat, row), col, Vector.sub (colVec, row)))
                                (List.tabulate (degK, fn r => r))
                            end) (List.tabulate (degK, fn c => c))
                        in
                          detModP (mat, degK, p)
                        end
                      val ys = Array.tabulate (degT + 1, fn i => evalAtX i)
                      val dd = Array.tabulate (degT + 1, fn i => Array.sub (ys, i))
                      val () = List.app (fn k =>
                        let
                          val invK = invP (IntInf.fromInt k, p)
                          fun upd i =
                            if i < k then ()
                            else (Array.update (dd, i,
                                    IntInf.rem (IntInf.* (modP (IntInf.- (Array.sub (dd, i), Array.sub (dd, i - 1)), p), invK), p));
                                  upd (i - 1))
                        in
                          upd degT
                        end) (List.tabulate (degT, fn i => i + 1))
                      val acc = Array.array (degT + 1, i0)
                      val basis = Array.array (degT + 1, i0)
                      val () = Array.update (basis, 0, i1)
                      val () = List.app (fn k =>
                        let val dk = Array.sub (dd, k)
                        in
                          List.app (fn i =>
                            Array.update (acc, i, IntInf.rem (IntInf.+ (Array.sub (acc, i), IntInf.* (dk, Array.sub (basis, i))), p)))
                            (List.tabulate (k + 1, fn i => i));
                          if k < degT then
                            let
                              fun shift i =
                                if i < 0 then ()
                                else
                                  let val prev = if i = 0 then i0 else Array.sub (basis, i - 1)
                                      val cur = Array.sub (basis, i)
                                  in
                                    Array.update (basis, i, modP (IntInf.- (prev, IntInf.* (IntInf.fromInt k, cur)), p));
                                    shift (i - 1)
                                  end
                            in
                              shift (k + 1)
                            end
                          else ()
                        end) (List.tabulate (degT + 1, fn i => i))
                    in
                      Array.vector acc
                    end
                  fun isSquarefreeP (v : IntInf.int vector, p : IntInf.int) : bool =
                    let
                      fun trim l =
                        case List.rev l of
                          [] => []
                        | xs =>
                            let fun drop [] = [] | drop (h :: t) = if h = i0 then drop t else List.rev (h :: t)
                            in drop xs end
                      fun deriv l =
                        case l of
                          [] => []
                        | _ :: t =>
                            let fun go (_, []) = []
                                  | go (i, c :: cs) = IntInf.rem (IntInf.* (IntInf.fromInt i, c), p) :: go (i + 1, cs)
                            in trim (go (1, t)) end
                      fun remL (a, b) =
                        let
                          val ta = trim a
                          val tb = trim b
                          val da = List.length ta - 1
                          val db = List.length tb - 1
                        in
                          if da < db orelse db < 0 then ta
                          else
                            let
                              val lcB = List.last tb
                              val invB = invP (lcB, p)
                              val lcA = List.last ta
                              val fac = IntInf.rem (IntInf.* (lcA, invB), p)
                              val sh = da - db
                              val aArr = Array.fromList ta
                              val () = List.app (fn (j, cj) =>
                                Array.update (aArr, j + sh, modP (IntInf.- (Array.sub (aArr, j + sh), IntInf.* (fac, cj)), p)))
                                (ListPair.zip (List.tabulate (db + 1, fn i => i), tb))
                            in
                              remL (List.tabulate (da, fn i => Array.sub (aArr, i)), tb)
                            end
                        end
                      fun gcdL (a, b) =
                        let val tb = trim b
                        in if List.null tb then trim a else gcdL (tb, remL (a, tb)) end
                      val pL = List.tabulate (degT + 1, fn i => Vector.sub (v, i))
                      val g = gcdL (pL, deriv pL)
                    in
                      List.length g = 1
                    end
                  fun nextPrimeSafe pCur =
                    let val nxt = Prime.nextPrime (IntInf.+ (pCur, i1))
                    in if IntInf.mod (denAll, nxt) = i0 then nextPrimeSafe nxt else nxt end
                  val p0 = nextPrimeSafe (IntInf.fromInt 1000000000)
                  fun centerSym (c, m) =
                    let val c0 = modP (c, m)
                        val half = IntInf.div (m, i2)
                    in if IntInf.> (c0, half) then IntInf.- (c0, m) else c0 end
                  fun crtForS (sChosen : int, v0 : IntInf.int vector) : IntPoly.t =
                    let
                      fun crtLoop (pLast, modM, accVec, prevCenter, sameCnt) =
                        let
                          val pNext = nextPrimeSafe pLast
                          val vNext = polyModP (sChosen, pNext)
                          val invM = invP (modM, pNext)
                          val newM = IntInf.* (modM, pNext)
                          val newAcc = Vector.tabulate (degT + 1, fn i =>
                            let
                              val u = Vector.sub (accVec, i)
                              val v = Vector.sub (vNext, i)
                              val step = IntInf.rem (IntInf.* (modP (IntInf.- (v, u), pNext), invM), pNext)
                            in
                              IntInf.+ (u, IntInf.* (modM, step))
                            end)
                          val newCenter = Vector.map (fn c => centerSym (c, newM)) newAcc
                        in
                          if newCenter = prevCenter andalso sameCnt >= 1 then IntPoly.fromCoeffs newCenter
                          else if newCenter = prevCenter then crtLoop (pNext, newM, newAcc, newCenter, sameCnt + 1)
                          else crtLoop (pNext, newM, newAcc, newCenter, 0)
                        end
                    in
                      crtLoop (p0, p0, v0, Vector.map (fn c => centerSym (c, p0)) v0, 0)
                    end
                in
                  if degT <= 12 then
                    let
                      val sCands = List.mapPartial (fn s =>
                        let val v0 = polyModP (s, p0)
                        in if isSquarefreeP (v0, p0) then SOME (crtForS (s, v0)) else NONE end) [0, 1, ~1, 2, ~2]
                      val ps =
                        case sCands of
                          [] =>
                            let
                              fun findS s =
                                let val v0 = polyModP (s, p0)
                                in if isSquarefreeP (v0, p0) then [crtForS (s, v0)]
                                   else findS (if s <= 0 then 1 - s else ~s) end
                            in findS 3 end
                        | xs => xs
                      fun discScore q = IntInf.abs (IntPoly.disc q)
                    in
                      List.foldl (fn (q, best) =>
                        if IntInf.< (discScore q, discScore best) then q else best) (List.hd ps) (List.tl ps)
                    end
                  else
                    let
                      fun findFirstS [] =
                            let
                              fun findS s =
                                let val v0 = polyModP (s, p0)
                                in if isSquarefreeP (v0, p0) then (s, v0) else findS (if s <= 0 then 1 - s else ~s) end
                            in findS 0 end
                        | findFirstS (s :: ss) =
                            let val v0 = polyModP (s, p0)
                            in if isSquarefreeP (v0, p0) then (s, v0) else findFirstS ss end
                      val (sChosen, v0) = findFirstS [1, ~1, 2, ~2, 0]
                    in
                      crtForS (sChosen, v0)
                    end
                end
            in
              case validPairs of
                [] =>
                  MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep",
                    "could not construct V_4 Kummer-Selmer extension")
              | pairs =>
                  let
                    fun polyScore (ip : IntPoly.t) : IntInf.int =
                      if 4 * degK <= 12 then IntInf.abs (IntPoly.disc ip)
                      else
                        let
                          val d = IntPoly.degree ip
                          fun go (i, acc) =
                            if i > d then acc
                            else go (i + 1, IntInf.+ (acc, IntInf.fromInt (IntInf.log2 (IntInf.+ (IntInf.abs (IntPoly.coeff (ip, i)), i1)))))
                        in
                          go (0, i0)
                        end
                    val polys = List.map (fn (a1, a2) => normRel4Fast (a1, a2)) pairs
                    val bestP = List.foldl (fn (p, b) =>
                      if IntInf.< (polyScore p, polyScore b) then p else b) (List.hd polys) (List.tl polys)
                  in
                    bestP
                  end
            end
          val divsN = FactorInt.divisors (IntInf.fromInt n)
          val primeDivs = List.filter (fn d => d > i1 andalso Prime.isPrime d)
                            (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i)))
          fun buildModuliOver (nfK : Nf.t) : Ideal.t list =
            let
              val oneIdl = Ideal.fromInt (nfK, i1)
              val condCandInts =
                let
                  val pInts = List.map IntInf.toInt primeDivs
                  fun prodComb ([], acc) = acc
                    | prodComb (q :: qs, acc) =
                        let
                          val mults = if q = 2 then [1, 2, 4, 8] else [1, q]
                          val next = List.concat (List.map (fn a => List.map (fn m => a * m) mults) acc)
                        in
                          prodComb (qs, next)
                        end
                in
                  prodComb (pInts, [1])
                end
              fun insSort [] = []
                | insSort (x :: xs) =
                    let
                      fun ins (y, []) = [y]
                        | ins (y, z :: zs) = if y <= z then y :: z :: zs else z :: ins (y, zs)
                    in
                      ins (x, insSort xs)
                    end
            in
              oneIdl :: List.map (fn m => Ideal.fromInt (nfK, IntInf.fromInt m))
                          (List.filter (fn m => m > 1) (insSort condCandInts))
            end
        in
          if String.isPrefix "D_" gType then
            let
              val nDih = Option.valOf (Int.fromString (String.extract (gType, 2, NONE)))
              val dihDiscs = findDihedralDiscriminants (p, f)
              val dQuad = List.hd dihDiscs
            in
              if nDih = 2 then
                (* V_4 = Q(sqrt(d1), sqrt(d2)) *)
                (case dihDiscs of
                   d1 :: d2 :: _ =>
                     let
                       val nf1 = Nf.init {poly = QuadField.poly d1, prec = 64, partialMaxOrder = false}
                       val rel2 : Nf.elt PolyCtx.poly = Vector.fromList [
                                    Nf.algToBasis (nf1, RatPoly.const (Rational.fromIntInf (IntInf.~ d2))),
                                    Nf.zero nf1,
                                    Nf.one nf1]
                     in
                       #absPoly (Rnf.equation (nf1, rel2))
                     end
                 | _ => MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep", "expected >= 2 discriminants for D_2"))
              else
                let
                  val qPoly = QuadField.poly dQuad
                  val nfK = Nf.init {poly = qPoly, prec = 64, partialMaxOrder = false}
                  val bnfK = Bnf.init {poly = qPoly, prec = 64, tech = NONE}
                  val splitChecks = List.filter (fn (q, _, _) => ArithFn.kronecker (dQuad, IntInf.fromInt q) = 1) orders
                  val modIdeals = buildModuliOver nfK
                  fun testDih (r, sub) =
                    List.all (fn (q, ord, _) =>
                      let
                        val prs = Ideal.primeDec (nfK, IntInf.fromInt q, NONE)
                      in
                        case prs of
                          [] => true
                        | pr :: _ =>
                            let
                              val idlP = Ideal.fromPrime (nfK, pr)
                              val {coords, ...} = Bnr.isPrincipal (r, idlP)
                              val oSub = elementOrderModSub (r, sub, coords)
                            in
                              oSub = ord
                            end
                      end) splitChecks
                in
                  case searchBnrSubgroup (nfK, bnfK, IntInf.fromInt nDih, true, modIdeals, testDih) of
                    SOME (r, sub) =>
                      let
                        val (condIdl, _) = Bnr.conductor (r, SOME sub)
                        val isHilbert = IntInf.< (dQuad, i0) andalso
                                        Ideal.norm (nfK, condIdl) = Rational.one andalso
                                        IntInf.fromInt nDih = AbelianGroup.order (Bnr.group r)
                      in
                        if isHilbert then
                          let
                            val hPoly = SpecialPoly.hilbertClassPoly {disc = dQuad, inv = SpecialPoly.InvJ}
                            val relJ : Nf.elt PolyCtx.poly =
                              Vector.map (fn c => Nf.algToBasis (nfK, RatPoly.const (Rational.fromIntInf c)))
                                (IntPoly.toCoeffs hPoly)
                          in
                            #absPoly (Rnf.equation (nfK, relJ))
                          end
                        else
                          let val rels = Bnr.classField (r, SOME sub)
                          in relPolysToAbs (nfK, rels) end
                      end
                  | NONE =>
                      MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep",
                        "could not construct D_n projective ray class field")
                end
            end
          else if gType = "A_4" then
            let
              (* Step 1: find cyclic cubic K_3 <= Q(zeta_M) ramified only at primes dividing N *)
              val mCub = List.foldl (fn (q, acc) =>
                if q = i3 then IntInf.* (acc, IntInf.fromInt 9)
                else if IntInf.mod (q, i3) = i1 then IntInf.* (acc, q)
                else acc) i1 primeDivs
              val gZ = ZnStar.init mCub
              val abZ = ZnStar.abelianGroup gZ
              val subs3 = AbelianGroup.subgroupList {bound = SOME i3, exactIndex = true} abZ
              fun testK3 sub3 =
                let
                  val k3Poly = Galois.subcyclo (gZ, sub3)
                  val nf3 = Nf.init {poly = k3Poly, prec = 64, partialMaxOrder = false}
                  fun ok (q, ord, _) =
                    let
                      val prs = Ideal.primeDec (nf3, IntInf.fromInt q, NONE)
                      val splits = List.length prs = 3
                    in
                      if ord = 3 then not splits else splits
                    end
                in
                  if List.all ok orders then SOME (k3Poly, nf3) else NONE
                end
              val (k3Poly, nfK3) =
                case List.foldl (fn (sub, SOME res) => SOME res | (sub, NONE) => testK3 sub) NONE subs3 of
                  SOME x => x
                | NONE => MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep", "no matching cyclic cubic for A_4")
            in
              findV4BySUnits (nfK3, primeDivs)
            end
          else if gType = "S_4" then
            let
              (* Step 1: find quadratic K_2 matching (d/p) = -1 on order-4 primes *)
              val candDiscs = List.concat (List.mapPartial (fn dInf =>
                let val dAbs = IntInf.abs dInf
                in
                  if dAbs <= i2 then NONE
                  else
                    SOME ((if ArithFn.isFundamental dAbs then [dAbs] else []) @
                          (if ArithFn.isFundamental (IntInf.~ dAbs) then [IntInf.~ dAbs] else []))
                end) (List.tabulate (Vector.length divsN, fn i => Vector.sub (divsN, i))))
              val fullDiscs = IntInf.fromInt ~4 :: IntInf.fromInt 8 :: IntInf.fromInt ~8 :: candDiscs
              fun okQuad d =
                ArithFn.isFundamental d andalso
                List.all (fn (q, ord, _) =>
                  let val kr = ArithFn.kronecker (d, IntInf.fromInt q)
                  in
                    if ord = 4 then kr = ~1
                    else if ord = 3 orelse ord = 1 then kr = 1
                    else true
                  end) orders
              val dQuad =
                case List.find okQuad fullDiscs of
                  SOME d => d
                | NONE => MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep", "no matching quadratic field for S_4")
              val k2Poly = QuadField.poly dQuad
              val nfK2 = Nf.init {poly = k2Poly, prec = 64, partialMaxOrder = false}
              val bnfK2 = Bnf.init {poly = k2Poly, prec = 64, tech = NONE}
              val splitK2 = List.filter (fn (q, _, _) => ArithFn.kronecker (dQuad, IntInf.fromInt q) = 1) orders
              val modK2 = buildModuliOver nfK2
              fun testC3 (r, sub) =
                List.all (fn (q, ord, _) =>
                  case Ideal.primeDec (nfK2, IntInf.fromInt q, NONE) of
                    [] => true
                  | pr :: _ =>
                      let
                        val {coords, ...} = Bnr.isPrincipal (r, Ideal.fromPrime (nfK2, pr))
                        val oSub = elementOrderModSub (r, sub, coords)
                      in
                        if ord = 3 then oSub = 3 else oSub = 1
                      end) splitK2
            in
              case searchBnrSubgroup (nfK2, bnfK2, i3, true, modK2, testC3) of
                NONE => MathError.raiseError (MathError.Domain, "ModForm.galoisProjRep", "could not construct S_4 cubic resolvent")
              | SOME (r2, sub2) =>
                  let
                    val rel3 = Bnr.classField (r2, SOME sub2)
                    val k6Poly = relPolysToAbs (nfK2, rel3)
                    val nfK6 = Nf.init {poly = k6Poly, prec = 64, partialMaxOrder = false}
                  in
                    findV4BySUnits (nfK6, primeDivs)
                  end
            end
          else
            (* A_5: check nflistdata if configured, otherwise Unsupported *)
            let
              val polys = NfTables.nfList {
                groupName = "A5",
                discMin = i1,
                discMax = powInf (IntInf.fromInt n, 4),
                onlyReal = NONE,
                dataHook = NONE
              } handle MathError.Error _ => []
            in
              case polys of
                p5 :: _ =>
                  let
                    val gSplit = Galois.splittingInit (p5, SOME 60)
                    val (absP, _) = Galois.fixedField (gSplit, {gens = [], orders = []})
                  in
                    absP
                  end
              | [] =>
                  MathError.raiseError (MathError.Unsupported, "ModForm.galoisProjRep",
                    "A_5 projective field construction requires nflistdata")
            end
        end
    end

  (* ---- Search and L-series specification ---- *)

  fun search (p0 : params, maxDim : int) : form list =
    if maxDim <= 0 then []
    else
      let
        val p = normalizeParams ("ModForm.search", p0)
        val forms =
          if isIntegralWeight (#weight p) then
            eigenBasis (buildSpace (p, NewCuspidal))
          else
            basis (buildSpace (p, Cuspidal))
      in
        if List.length forms <= maxDim then forms
        else List.take (forms, maxDim)
      end

  fun eigenSearch (p0 : params, apConstraints : (int * IntInf.int) list) : form list =
    let
      val _ = List.app (fn (nIdx, _) =>
        if nIdx < 0 then
          MathError.raiseError (MathError.Domain, "ModForm.eigenSearch", "Fourier index must be >= 0")
        else ()) apConstraints
      val p = normalizeParams ("ModForm.eigenSearch", p0)
    in
      if not (isIntegralWeight (#weight p)) then
        MathError.raiseError (MathError.Unsupported, "ModForm.eigenSearch",
          "eigenSearch requires integral weight")
      else
        let
          val eigs = eigenBasis (buildSpace (p, NewCuspidal))
          val maxIdx = List.foldl (fn ((idx, _), mx) => Int.max (idx, mx)) 1 apConstraints
          fun matches f =
            let val cs = ensureCoefs (f, maxIdx)
            in
              List.all (fn (idx, targetVal) =>
                let val c = Vector.sub (cs, idx)
                in RatPoly.degree c <= 0 andalso RatPoly.coeff (c, 0) = Rational.fromIntInf targetVal end)
                apConstraints
            end
        in
          List.filter matches eigs
        end
    end

  fun lSeriesSpec (Space s, f : form) : LSeries.spec =
    let
      val p = #params s
      val w = #weight p
      val (g, chi) = #nebentypus p
    in
      if not (isIntegralWeight w) orelse Rational.< (w, Rational.one) then
        MathError.raiseError (MathError.Domain, "ModForm.lSeriesSpec",
          "L-series requires integral weight >= 1")
      else
        let
          val k = IntInf.toInt (Rational.num w)
          val condLvl = conductor (Space s, f)
          val isSelfDual = (ZnStar.charConductor (g, chi) = i1)
          fun makeAn conjFlag prec maxN =
            let
              val root = canonicalFormRoot (prec, f)
              val cs = ensureCoefs (f, maxN)
            in
              Vector.tabulate (maxN, fn i =>
                let val v = evalPolyAtComplex (prec, Vector.sub (cs, i + 1), root)
                in if conjFlag then ComplexBall.conj v else v end)
            end
          val anFn = makeAn false
          val dualAnOpt = if isSelfDual then NONE else SOME (makeAn true)
          val a0Zero = RatPoly.isZero (coef (f, 0))
          val rootNumOpt =
            if condLvl = 1 andalso a0Zero then
              SOME (ComplexBall.powInt 64 (ComplexBall.i, IntInf.fromInt k))
            else NONE
          val polesList =
            if a0Zero then []
            else
              [{pole = ComplexBall.fromInt k, principalPart = []},
               {pole = ComplexBall.zero, principalPart = []}]
        in
          {
            an = anFn,
            dualAn = dualAnOpt,
            gammaShifts = [ComplexBall.zero, ComplexBall.one],
            weight = k,
            conductor = RealBall.fromInt condLvl,
            rootNumber = rootNumOpt,
            poles = polesList
          }
        end
    end
end
