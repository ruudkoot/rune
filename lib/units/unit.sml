(* Physical unit values with exact symbolic and empirical conversion factors.

   Supports `(Rational.t * pi^p)` and measured conversion factors, SI/IEC
   prefixes, compound unit terms, affine offset scales, logarithmic scales,
   and UCUM special non-linear scale transforms.

   Implements: UNIT *)
structure Unit :> UNIT =
struct
  datatype factor =
      ExactFactor of {
        rat : Rational.t,
        piExp : Rational.t
      }
    | MeasuredFactor of {
        value : real,
        stdUnc : real
      }

  type prefix = {
    name : string,
    symbol : string,
    unicodeSymbol : string,
    ucumCode : string,
    base : int,
    exponent : int
  }

  datatype scale =
      ScaleLinear
    | ScaleAffine of {offset : factor}
    | ScaleLog of {base : real, refFactor : factor, multiplier : real}
    | ScaleSpecial of {
        id : string,
        name : string,
        toLinear : real -> real,
        fromLinear : real -> real
      }

  type term = {
    symbol : string,
    prefix : prefix option,
    exp : Rational.t
  }

  type t = {
    name : string,
    symbol : string,
    dim : Dimension.t,
    factor : factor,
    scale : scale,
    terms : term list
  }

  (* ---- IntInf bit-length and exact root helpers ---- *)

  fun bitLen (x : IntInf.int) : int =
    let
      val ax = IntInf.abs x
    in
      if ax = 0 then 0 else IntInf.log2 ax + 1
    end

  fun checkRatBits (lim : UnitLimits.t) (q : Rational.t) : unit =
    let
      val maxB = #maxFactorBits lim
    in
      if bitLen (Rational.num q) > maxB orelse bitLen (Rational.den q) > maxB then
        UnitError.fail (UnitError.LimitExceeded,
          "Unit conversion factor exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
      else ()
    end

  fun checkExpBounds (lim : UnitLimits.t) (q : Rational.t) : unit =
    let
      val maxN = IntInf.fromInt (#maxExponentNum lim)
      val maxD = IntInf.fromInt (#maxExponentDen lim)
    in
      if IntInf.abs (Rational.num q) > maxN orelse Rational.den q > maxD then
        UnitError.fail (UnitError.LimitExceeded,
          "Unit exponent " ^ Rational.toString q ^ " exceeds UnitLimits bounds")
      else ()
    end

  fun intInfPowBounded (base : IntInf.int, exp : IntInf.int, maxBits : int) : IntInf.int =
    if exp = 0 then 1
    else if base = 1 then 1
    else
      let
        val bl = bitLen base
        val estMin = IntInf.* (IntInf.fromInt (Int.max (0, bl - 1)), exp) + 1
        val () =
          if estMin > IntInf.fromInt maxBits then
            UnitError.fail (UnitError.LimitExceeded,
              "Unit factor power exceeds maxFactorBits (" ^ Int.toString maxBits ^ ")")
          else ()
        fun loop (b, e, acc) =
          if e = 0 then acc
          else
            let
              val acc' =
                if IntInf.mod (e, 2) = 1 then
                  let
                    val p = IntInf.* (acc, b)
                  in
                    if bitLen p > maxBits then
                      UnitError.fail (UnitError.LimitExceeded, "Unit factor exceeds maxFactorBits")
                    else p
                  end
                else acc
              val e' = IntInf.div (e, 2)
            in
              if e' = 0 then acc'
              else
                let
                  val b2 = IntInf.* (b, b)
                in
                  if bitLen b2 > maxBits then
                    UnitError.fail (UnitError.LimitExceeded, "Unit factor exceeds maxFactorBits")
                  else loop (b2, e', acc')
                end
            end
      in
        loop (base, exp, 1)
      end

  fun ratPowIntInf (lim : UnitLimits.t) (r : Rational.t, n : IntInf.int) : Rational.t =
    if n = 0 then Rational.one
    else
      let
        val (baseR, eAbs) =
          if n < 0 then (Rational.inv r, IntInf.~ n)
          else (r, n)
        val maxB = #maxFactorBits lim
        val num' = intInfPowBounded (Rational.num baseR, eAbs, maxB)
        val den' = intInfPowBounded (Rational.den baseR, eAbs, maxB)
      in
        Rational.make (num', den')
      end

  (* Compute x^b, stopping early and returning GREATER if x^b > target. *)
  fun cmpPow (x : IntInf.int, b : IntInf.int, target : IntInf.int) : order =
    let
      fun loop (base, e, acc) =
        if e = 0 then IntInf.compare (acc, target)
        else
          let
            val acc' =
              if IntInf.mod (e, 2) = 1 then IntInf.* (acc, base)
              else acc
          in
            if acc' > target then GREATER
            else
              let
                val e' = IntInf.div (e, 2)
              in
                if e' = 0 then IntInf.compare (acc', target)
                else
                  let
                    val base2 = IntInf.* (base, base)
                  in
                    if base2 > target then GREATER
                    else loop (base2, e', acc')
                  end
              end
          end
    in
      loop (x, b, 1)
    end

  fun exactIntRoot (x : IntInf.int, b : IntInf.int) : IntInf.int option =
    if x < 0 orelse b <= 0 then NONE
    else if x = 0 then SOME 0
    else if x = 1 orelse b = 1 then SOME x
    else
      let
        val bl = bitLen x
      in
        if b >= IntInf.fromInt bl then NONE
        else
          let
            val bInt = IntInf.toInt b
            val hiShift = Word.fromInt ((bl + bInt - 1) div bInt)
            val lo0 : IntInf.int = 2
            val hi0 : IntInf.int = IntInf.<< (1, hiShift)
            fun search (lo, hi) =
              if lo > hi then NONE
              else
                let
                  val mid = IntInf.div (IntInf.+ (lo, hi), 2)
                in
                  case cmpPow (mid, b, x) of
                    EQUAL => SOME mid
                  | LESS => search (IntInf.+ (mid, 1), hi)
                  | GREATER => search (lo, IntInf.- (mid, 1))
                end
          in
            search (lo0, hi0)
          end
      end

  (* ---- Factor Algebra ---- *)

  val factorOne : factor = ExactFactor {rat = Rational.one, piExp = Rational.zero}

  fun factorFromInt n =
    if n <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Unit factor must be strictly positive, got " ^ Int.toString n)
    else ExactFactor {rat = Rational.fromInt n, piExp = Rational.zero}

  fun factorFromRational q =
    if Rational.sign q <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Unit factor must be strictly positive, got " ^ Rational.toString q)
    else
      let
        val () = checkRatBits UnitLimits.default q
      in
        ExactFactor {rat = q, piExp = Rational.zero}
      end

  fun factorFromPi (rat, piExp) =
    if Rational.sign rat <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Unit factor rational coefficient must be strictly positive")
    else
      let
        val () = checkRatBits UnitLimits.default rat
        val () = checkExpBounds UnitLimits.default piExp
      in
        ExactFactor {rat = rat, piExp = piExp}
      end

  fun factorMeasured (value, stdUnc) =
    if not (Real.isFinite value) orelse value <= 0.0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Measured unit factor value must be finite and strictly positive")
    else if not (Real.isFinite stdUnc) orelse stdUnc < 0.0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Measured unit factor uncertainty must be finite and non-negative")
    else
      MeasuredFactor {value = value, stdUnc = stdUnc}

  val piVal = Math.pi

  fun hypotReal (x : real, y : real) : real =
    let
      val ax = Real.abs x
      val ay = Real.abs y
      val hi = Real.max (ax, ay)
      val lo = Real.min (ax, ay)
    in
      if Real.== (hi, 0.0) then 0.0
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
    end

  fun factorToReal f =
    case f of
      ExactFactor {rat, piExp} =>
        let
          val r = Rational.toReal rat
          val p =
            if Rational.isZero piExp then 1.0
            else if piExp = Rational.one then piVal
            else if piExp = Rational.fromInt ~1 then 1.0 / piVal
            else Math.pow (piVal, Rational.toReal piExp)
          val res0 = r * p
          val res =
            if Real.isFinite res0 andalso res0 > 0.0 then res0
            else if not (Rational.isZero piExp) then
              (* Avoid spurious inf*0 or 0*inf when rat and pi^piExp cancel *)
              let
                val num = Rational.num rat
                val den = Rational.den rat
                val lnNum =
                  let
                    val bl = bitLen num
                    val shift = Int.max (0, bl - 53)
                    val top = IntInf.~>> (num, Word.fromInt shift)
                  in
                    Math.ln (Real.fromLargeInt top) + Real.fromInt shift * Math.ln 2.0
                  end
                val lnDen =
                  let
                    val bl = bitLen den
                    val shift = Int.max (0, bl - 53)
                    val top = IntInf.~>> (den, Word.fromInt shift)
                  in
                    Math.ln (Real.fromLargeInt top) + Real.fromInt shift * Math.ln 2.0
                  end
                val logTotal = (lnNum - lnDen) + Rational.toReal piExp * Math.ln piVal
              in
                Math.exp logTotal
              end
            else res0
        in
          if Real.isFinite res andalso res > 0.0 then res
          else UnitError.fail (UnitError.Overflow, "Unit factor overflows or underflows IEEE-754 real")
        end
    | MeasuredFactor {value, ...} => value

  fun factorToRationalOpt f =
    case f of
      ExactFactor {rat, piExp} =>
        if Rational.isZero piExp then SOME rat else NONE
    | MeasuredFactor _ => NONE

  fun factorStdUnc f =
    case f of
      ExactFactor _ => 0.0
    | MeasuredFactor {stdUnc, ...} => stdUnc

  fun factorIsExact f =
    case f of
      ExactFactor _ => true
    | MeasuredFactor _ => false

  fun mulExactChecked (lim : UnitLimits.t) (r1 : Rational.t, r2 : Rational.t) : Rational.t =
    let
      val n1 = Rational.num r1
      val d1 = Rational.den r1
      val n2 = Rational.num r2
      val d2 = Rational.den r2
      val g1 = Rational.gcd (n1, d2)
      val g2 = Rational.gcd (n2, d1)
      val n1' = IntInf.div (n1, g1)
      val d2' = IntInf.div (d2, g1)
      val n2' = IntInf.div (n2, g2)
      val d1' = IntInf.div (d1, g2)
      val maxB = #maxFactorBits lim
      val () =
        if bitLen n1' + bitLen n2' - 1 > maxB
           orelse bitLen d1' + bitLen d2' - 1 > maxB then
          UnitError.fail (UnitError.LimitExceeded,
            "Product of unit factors exceeds maxFactorBits (" ^ Int.toString maxB ^ ")")
        else ()
      val prod = Rational.make (IntInf.* (n1', n2'), IntInf.* (d1', d2'))
      val () = checkRatBits lim prod
    in
      prod
    end

  fun factorMulWith lim (a, b) =
    case (a, b) of
      (ExactFactor {rat = r1, piExp = p1}, ExactFactor {rat = r2, piExp = p2}) =>
        let
          val rat = mulExactChecked lim (r1, r2)
          val piExp = Rational.+ (p1, p2)
          val () = checkExpBounds lim piExp
        in
          ExactFactor {rat = rat, piExp = piExp}
        end
    | _ =>
        let
          val v1 = factorToReal a
          val u1 = factorStdUnc a
          val v2 = factorToReal b
          val u2 = factorStdUnc b
          val v = v1 * v2
          val u =
            if Real.== (u1, 0.0) andalso Real.== (u2, 0.0) then 0.0
            else hypotReal (v2 * u1, v1 * u2)
        in
          if Real.isFinite v andalso v > 0.0 andalso Real.isFinite u then
            MeasuredFactor {value = v, stdUnc = u}
          else
            UnitError.fail (UnitError.Overflow, "Unit factor multiplication overflowed")
        end

  fun factorInvWith lim a =
    case a of
      ExactFactor {rat, piExp} =>
        let
          val rat' = Rational.inv rat
          val () = checkRatBits lim rat'
        in
          ExactFactor {rat = rat', piExp = Rational.~ piExp}
        end
    | MeasuredFactor {value, stdUnc} =>
        let
          val v = 1.0 / value
          val u = if Real.== (stdUnc, 0.0) then 0.0 else (stdUnc / value) * v
        in
          if Real.isFinite v andalso v > 0.0 andalso Real.isFinite u then
            MeasuredFactor {value = v, stdUnc = u}
          else
            UnitError.fail (UnitError.Overflow, "Unit factor inversion overflowed")
        end

  fun factorMul (a, b) = factorMulWith UnitLimits.default (a, b)
  fun factorInv a = factorInvWith UnitLimits.default a
  fun factorDiv (a, b) = factorMulWith UnitLimits.default (a, factorInvWith UnitLimits.default b)

  fun factorPowRatWith (lim : UnitLimits.t) (a : factor, q : Rational.t) : factor =
    let
      val () = UnitLimits.validate lim
      val () = checkExpBounds lim q
    in
      if Rational.isZero q then factorOne
      else if q = Rational.one then a
      else
        case a of
          ExactFactor {rat, piExp} =>
            let
              val piExp' = Rational.* (piExp, q)
              val () = checkExpBounds lim piExp'
            in
              if Rational.isInt q then
                ExactFactor {
                  rat = ratPowIntInf lim (rat, Rational.num q),
                  piExp = piExp'
                }
              else
                let
                  val numR = Rational.num rat
                  val denR = Rational.den rat
                  val b = Rational.den q
                in
                  case (exactIntRoot (numR, b), exactIntRoot (denR, b)) of
                    (SOME rn, SOME rd) =>
                      ExactFactor {
                        rat = ratPowIntInf lim (Rational.make (rn, rd), Rational.num q),
                        piExp = piExp'
                      }
                  | _ =>
                      let
                        val v = Math.pow (factorToReal a, Rational.toReal q)
                      in
                        if Real.isFinite v andalso v > 0.0 then
                          MeasuredFactor {value = v, stdUnc = 0.0}
                        else
                          UnitError.fail (UnitError.Overflow, "Unit factor rational power overflowed")
                      end
                end
            end
        | MeasuredFactor {value, stdUnc} =>
            let
              val p = Rational.toReal q
              val v = Math.pow (value, p)
              val u =
                if Real.== (stdUnc, 0.0) then 0.0
                else Real.abs p * v * (stdUnc / value)
            in
              if Real.isFinite v andalso v > 0.0 andalso Real.isFinite u then
                MeasuredFactor {value = v, stdUnc = u}
              else
                UnitError.fail (UnitError.Overflow, "Unit factor rational power overflowed")
            end
    end

  fun factorPow (a, n) = factorPowRatWith UnitLimits.default (a, Rational.fromInt n)
  fun factorPowRat (a, q) = factorPowRatWith UnitLimits.default (a, q)

  (* ---- Prefix Catalog ---- *)

  fun mkSi (name, sym, uni, ucum, exp) : prefix = {
    name = name,
    symbol = sym,
    unicodeSymbol = uni,
    ucumCode = ucum,
    base = 10,
    exponent = exp
  }

  fun mkIec (name, sym, exp) : prefix = {
    name = name,
    symbol = sym,
    unicodeSymbol = sym,
    ucumCode = sym,
    base = 2,
    exponent = exp
  }

  val siPrefixes : prefix list = [
    mkSi ("quecto", "q", "q", "q", ~30),
    mkSi ("ronto", "r", "r", "r", ~27),
    mkSi ("yocto", "y", "y", "y", ~24),
    mkSi ("zepto", "z", "z", "z", ~21),
    mkSi ("atto", "a", "a", "a", ~18),
    mkSi ("femto", "f", "f", "f", ~15),
    mkSi ("pico", "p", "p", "p", ~12),
    mkSi ("nano", "n", "n", "n", ~9),
    mkSi ("micro", "u", "\194\181", "u", ~6),
    mkSi ("milli", "m", "m", "m", ~3),
    mkSi ("centi", "c", "c", "c", ~2),
    mkSi ("deci", "d", "d", "d", ~1),
    mkSi ("deka", "da", "da", "da", 1),
    mkSi ("hecto", "h", "h", "h", 2),
    mkSi ("kilo", "k", "k", "k", 3),
    mkSi ("mega", "M", "M", "M", 6),
    mkSi ("giga", "G", "G", "G", 9),
    mkSi ("tera", "T", "T", "T", 12),
    mkSi ("peta", "P", "P", "P", 15),
    mkSi ("exa", "E", "E", "E", 18),
    mkSi ("zetta", "Z", "Z", "Z", 21),
    mkSi ("yotta", "Y", "Y", "Y", 24),
    mkSi ("ronna", "R", "R", "R", 27),
    mkSi ("quetta", "Q", "Q", "Q", 30)
  ]

  val iecPrefixes : prefix list = [
    mkIec ("kibi", "Ki", 10),
    mkIec ("mebi", "Mi", 20),
    mkIec ("gibi", "Gi", 30),
    mkIec ("tebi", "Ti", 40),
    mkIec ("pebi", "Pi", 50),
    mkIec ("exbi", "Ei", 60),
    mkIec ("zebi", "Zi", 70),
    mkIec ("yobi", "Yi", 80)
  ]

  fun prefixFactor (p : prefix) : Rational.t =
    if #base p <= 0 then
      UnitError.fail (UnitError.InvalidArgument,
        "Prefix base must be strictly positive, got " ^ Int.toString (#base p))
    else
      let
        val b = IntInf.fromInt (#base p)
        val eInf = IntInf.fromInt (#exponent p)
        val maxB = #maxFactorBits UnitLimits.default
      in
        if eInf >= 0 then
          Rational.fromIntInf (intInfPowBounded (b, eInf, maxB))
        else
          Rational.make (1, intInfPowBounded (b, IntInf.~ eInf, maxB))
      end

  val prefixLookupMap : prefix StringMap.map =
    let
      fun addP (p : prefix, m) =
        let
          val m1 = StringMap.insert (m, #symbol p, p)
          val m2 = StringMap.insert (m1, #unicodeSymbol p, p)
          val m3 = StringMap.insert (m2, #ucumCode p, p)
          val m4 = StringMap.insert (m3, #name p, p)
          val m5 =
            if #name p = "deka" then StringMap.insert (m4, "deca", p)
            else if #name p = "micro" then StringMap.insert (m4, "\206\188", p)
            else m4
        in
          m5
        end
    in
      List.foldl addP StringMap.empty (siPrefixes @ iecPrefixes)
    end

  fun lookupPrefix s = StringMap.find (prefixLookupMap, s)

  (* ---- Term canonicalization & compound formatting ---- *)

  fun comparePrefixOpt (NONE, NONE) = EQUAL
    | comparePrefixOpt (NONE, SOME _) = LESS
    | comparePrefixOpt (SOME _, NONE) = GREATER
    | comparePrefixOpt (SOME a, SOME b) =
        case Int.compare (#base a, #base b) of
          EQUAL =>
            (case Int.compare (#exponent a, #exponent b) of
              EQUAL => String.compare (#symbol a, #symbol b)
            | ord => ord)
        | ord => ord

  fun compareTermKey (t1 : term, t2 : term) : order =
    case String.compare (#symbol t1, #symbol t2) of
      EQUAL => comparePrefixOpt (#prefix t1, #prefix t2)
    | ord => ord

  fun sameTermKey (t1 : term, t2 : term) =
    compareTermKey (t1, t2) = EQUAL

  fun mergeTerms (ts : term list) : term list =
    let
      val sortedByKey = ListSort.sort compareTermKey ts
      fun collapse [] = []
        | collapse [t] =
            if Rational.isZero (#exp t) then [] else [t]
        | collapse (t1 :: (rest as t2 :: tl)) =
            if sameTermKey (t1, t2) then
              collapse ({symbol = #symbol t1, prefix = #prefix t1, exp = Rational.+ (#exp t1, #exp t2)} :: tl)
            else if Rational.isZero (#exp t1) then collapse rest
            else t1 :: collapse rest
      val collapsed = collapse sortedByKey
      fun termOrder (t1 : term, t2 : term) =
        let
          val s1 = if Rational.sign (#exp t1) >= 0 then 0 else 1
          val s2 = if Rational.sign (#exp t2) >= 0 then 0 else 1
        in
          case Int.compare (s1, s2) of
            EQUAL => compareTermKey (t1, t2)
          | ord => ord
        end
    in
      ListSort.sort termOrder collapsed
    end

  fun formatTerm (isDenom : bool) (t : term) : string =
    let
      val pfx = case #prefix t of NONE => "" | SOME p => #symbol p
      val baseStr = pfx ^ #symbol t
      val e = if isDenom then Rational.~ (#exp t) else #exp t
    in
      if e = Rational.one then baseStr
      else if Rational.isInt e then baseStr ^ "^" ^ Rational.toString e
      else baseStr ^ "^(" ^ Rational.toString e ^ ")"
    end

  fun formatTermsSymbol (ts : term list) : string =
    let
      val pos = List.filter (fn t => Rational.sign (#exp t) > 0) ts
      val neg = List.filter (fn t => Rational.sign (#exp t) < 0) ts
      val posStr =
        case pos of
          [] => "1"
        | _ => String.concatWith "*" (List.map (formatTerm false) pos)
    in
      case neg of
        [] => posStr
      | [single] => posStr ^ "/" ^ formatTerm true single
      | _ => posStr ^ "/(" ^ String.concatWith "*" (List.map (formatTerm true) neg) ^ ")"
    end

  (* ---- Unit Constructors & Modifiers ---- *)

  val dimensionless : t = {
    name = "dimensionless",
    symbol = "1",
    dim = Dimension.one,
    factor = factorOne,
    scale = ScaleLinear,
    terms = []
  }

  fun baseUnit {name, symbol, dim} : t =
    let
      val ts =
        if symbol = "" orelse symbol = "1" then []
        else [{symbol = symbol, prefix = NONE, exp = Rational.one}]
    in
      {
        name = name,
        symbol = symbol,
        dim = dim,
        factor = factorOne,
        scale = ScaleLinear,
        terms = ts
      }
    end

  fun derived {name, symbol, factor, dim} : t =
    let
      val ts =
        if symbol = "" orelse symbol = "1" then []
        else [{symbol = symbol, prefix = NONE, exp = Rational.one}]
    in
      {
        name = name,
        symbol = symbol,
        dim = dim,
        factor = factor,
        scale = ScaleLinear,
        terms = ts
      }
    end

  fun ensureLinear (opName, u : t) : unit =
    case #scale u of
      ScaleLinear => ()
    | ScaleAffine _ =>
        UnitError.fail (UnitError.AffineScaleError,
          opName ^ " is not permitted on affine unit " ^ #symbol u)
    | ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " is not permitted on logarithmic unit " ^ #symbol u)
    | ScaleSpecial _ =>
        UnitError.fail (UnitError.LogScaleError,
          opName ^ " is not permitted on special non-linear unit " ^ #symbol u)

  fun withPrefix (p : prefix, u : t) : t =
    let
      val () = ensureLinear ("withPrefix", u)
      val term =
        case #terms u of
          [t] =>
            if Option.isSome (#prefix t) orelse #exp t <> Rational.one then
              UnitError.fail (UnitError.InvalidArgument,
                "Cannot apply prefix to already-prefixed or exponentiated unit " ^ #symbol u)
            else t
        | _ =>
            UnitError.fail (UnitError.InvalidArgument,
              "Cannot apply prefix to compound or dimensionless unit " ^ #symbol u)
      val pf = ExactFactor {rat = prefixFactor p, piExp = Rational.zero}
      val newFactor = factorMul (pf, #factor u)
    in
      {
        name = #name p ^ #name u,
        symbol = #symbol p ^ #symbol u,
        dim = #dim u,
        factor = newFactor,
        scale = ScaleLinear,
        terms = [{symbol = #symbol term, prefix = SOME p, exp = Rational.one}]
      }
    end

  fun withAffine {name, symbol, factor, offset, dim} : t =
    {
      name = name,
      symbol = symbol,
      dim = dim,
      factor = factor,
      scale = ScaleAffine {offset = offset},
      terms = [{symbol = symbol, prefix = NONE, exp = Rational.one}]
    }

  fun withLog {name, symbol, base, refFactor, multiplier, dim} : t =
    if not (Real.isFinite base) orelse base <= 0.0 orelse Real.== (base, 1.0) then
      UnitError.fail (UnitError.InvalidArgument, "Logarithmic unit base must be finite, > 0, and <> 1")
    else if not (Real.isFinite multiplier) orelse Real.== (multiplier, 0.0) then
      UnitError.fail (UnitError.InvalidArgument, "Logarithmic unit multiplier must be finite and non-zero")
    else
      {
        name = name,
        symbol = symbol,
        dim = dim,
        factor = refFactor,
        scale = ScaleLog {base = base, refFactor = refFactor, multiplier = multiplier},
        terms = [{symbol = symbol, prefix = NONE, exp = Rational.one}]
      }

  fun withSpecial {name, symbol, id, dim, toLinear, fromLinear} : t =
    {
      name = name,
      symbol = symbol,
      dim = dim,
      factor = factorOne,
      scale = ScaleSpecial {id = id, name = name, toLinear = toLinear, fromLinear = fromLinear},
      terms = [{symbol = symbol, prefix = NONE, exp = Rational.one}]
    }

  fun withKind (k, u : t) : t =
    {
      name = #name u,
      symbol = #symbol u,
      dim = Dimension.withKind (k, #dim u),
      factor = #factor u,
      scale = #scale u,
      terms = #terms u
    }

  fun stripKind (u : t) : t =
    {
      name = #name u,
      symbol = #symbol u,
      dim = Dimension.stripKind (#dim u),
      factor = #factor u,
      scale = #scale u,
      terms = #terms u
    }

  fun deltaOf (u : t) : t =
    case #scale u of
      ScaleLinear => u
    | ScaleAffine _ =>
        {
          name = "delta_" ^ #name u,
          symbol = "delta_" ^ #symbol u,
          dim = #dim u,
          factor = #factor u,
          scale = ScaleLinear,
          terms = [{symbol = "delta_" ^ #symbol u, prefix = NONE, exp = Rational.one}]
        }
    | ScaleLog _ =>
        UnitError.fail (UnitError.LogScaleError,
          "deltaOf is undefined on logarithmic unit " ^ #symbol u)
    | ScaleSpecial {id, toLinear, ...} =>
        if String.isPrefix "affine_neg:" id then
          let
            val slope = toLinear 1.0 - toLinear 0.0
            val fac =
              if Real.== (slope, 1.0) then factorOne
              else
                case Rational.fromRealExact slope of
                  SOME q => factorFromRational q
                | NONE => factorMeasured (slope, 0.0)
          in
            {
              name = "delta_" ^ #name u,
              symbol = "delta_" ^ #symbol u,
              dim = #dim u,
              factor = fac,
              scale = ScaleLinear,
              terms = [{symbol = "delta_" ^ #symbol u, prefix = NONE, exp = Rational.one}]
            }
          end
        else
          UnitError.fail (UnitError.LogScaleError,
            "deltaOf is undefined on special non-linear unit " ^ #symbol u)

  (* ---- Compound Unit Algebra ---- *)

  fun mul (a : t, b : t) : t =
    let
      val () = ensureLinear ("Unit.mul", a)
      val () = ensureLinear ("Unit.mul", b)
      val ts = mergeTerms (#terms a @ #terms b)
      val () =
        if List.length ts > #maxTerms UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "Compound unit exceeds maxTerms")
        else ()
      val sym = formatTermsSymbol ts
    in
      {
        name = sym,
        symbol = sym,
        dim = Dimension.mul (#dim a, #dim b),
        factor = factorMul (#factor a, #factor b),
        scale = ScaleLinear,
        terms = ts
      }
    end

  fun powRatWith (lim : UnitLimits.t) (u : t, q : Rational.t) : t =
    let
      val () = UnitLimits.validate lim
      val () = ensureLinear ("Unit.powRat", u)
      val () = checkExpBounds lim q
    in
      if Rational.isZero q then dimensionless
      else if q = Rational.one then u
      else
        let
          val dim' = Dimension.powRatWith lim (#dim u, q)
          val factor' = factorPowRatWith lim (#factor u, q)
          val ts =
            mergeTerms (List.map (fn t =>
              {symbol = #symbol t, prefix = #prefix t, exp = Rational.* (#exp t, q)}) (#terms u))
          val () =
            if List.length ts > #maxTerms lim then
              UnitError.fail (UnitError.LimitExceeded, "Compound unit exceeds maxTerms")
            else ()
          val sym = formatTermsSymbol ts
        in
          {
            name = sym,
            symbol = sym,
            dim = dim',
            factor = factor',
            scale = ScaleLinear,
            terms = ts
          }
        end
    end

  fun powRat (u, q) = powRatWith UnitLimits.default (u, q)
  fun pow (u, n) = powRatWith UnitLimits.default (u, Rational.fromInt n)

  fun inv (u : t) : t =
    let
      val () = ensureLinear ("Unit.inv", u)
      val ts =
        mergeTerms (List.map (fn t =>
          {symbol = #symbol t, prefix = #prefix t, exp = Rational.~ (#exp t)}) (#terms u))
      val sym = formatTermsSymbol ts
    in
      {
        name = sym,
        symbol = sym,
        dim = Dimension.inv (#dim u),
        factor = factorInv (#factor u),
        scale = ScaleLinear,
        terms = ts
      }
    end

  fun divOp (a : t, b : t) : t =
    let
      val () = ensureLinear ("Unit.divOp", a)
      val () = ensureLinear ("Unit.divOp", b)
      val negTerms =
        List.map (fn t =>
          {symbol = #symbol t, prefix = #prefix t, exp = Rational.~ (#exp t)}) (#terms b)
      val ts = mergeTerms (#terms a @ negTerms)
      val () =
        if List.length ts > #maxTerms UnitLimits.default then
          UnitError.fail (UnitError.LimitExceeded, "Compound unit exceeds maxTerms")
        else ()
      val sym = formatTermsSymbol ts
    in
      {
        name = sym,
        symbol = sym,
        dim = Dimension.divOp (#dim a, #dim b),
        factor = factorDiv (#factor a, #factor b),
        scale = ScaleLinear,
        terms = ts
      }
    end

  (* ---- Inspection & Comparison ---- *)

  fun name (u : t) = #name u
  fun symbol (u : t) = #symbol u
  fun dimension (u : t) = #dim u
  fun kind (u : t) = Dimension.kind (#dim u)
  fun factor (u : t) = #factor u
  fun scale (u : t) = #scale u
  fun terms (u : t) = #terms u

  fun isLinear (u : t) =
    case #scale u of ScaleLinear => true | _ => false

  fun isAffine (u : t) =
    case #scale u of ScaleAffine _ => true | _ => false

  fun isLog (u : t) =
    case #scale u of ScaleLog _ => true | _ => false

  fun isSpecial (u : t) =
    case #scale u of ScaleSpecial _ => true | _ => false

  fun isDimensionless (u : t) = Dimension.isDimensionless (#dim u)

  fun isCompatibleWith policy (a : t, b : t) =
    Dimension.compatibleWith policy (#dim a, #dim b)

  fun isCompatible (a, b) = isCompatibleWith Dimension.StrictKinds (a, b)

  fun compareRealSafe (x, y) =
    if Real.isNan x andalso Real.isNan y then EQUAL
    else if Real.isNan x then LESS
    else if Real.isNan y then GREATER
    else Real.compare (x, y)

  fun compareFactor (a, b) =
    case (a, b) of
      (ExactFactor _, MeasuredFactor _) => LESS
    | (MeasuredFactor _, ExactFactor _) => GREATER
    | (ExactFactor {rat = r1, piExp = p1}, ExactFactor {rat = r2, piExp = p2}) =>
        (case Rational.compare (r1, r2) of
          EQUAL => Rational.compare (p1, p2)
        | ord => ord)
    | (MeasuredFactor {value = v1, stdUnc = u1}, MeasuredFactor {value = v2, stdUnc = u2}) =>
        (case compareRealSafe (v1, v2) of
          EQUAL => compareRealSafe (u1, u2)
        | ord => ord)

  fun scaleRank s =
    case s of
      ScaleLinear => 0
    | ScaleAffine _ => 1
    | ScaleLog _ => 2
    | ScaleSpecial _ => 3

  fun compareScale (s1, s2) =
    case Int.compare (scaleRank s1, scaleRank s2) of
      EQUAL =>
        (case (s1, s2) of
          (ScaleLinear, ScaleLinear) => EQUAL
        | (ScaleAffine {offset = o1}, ScaleAffine {offset = o2}) => compareFactor (o1, o2)
        | (ScaleLog {base = b1, refFactor = r1, multiplier = m1},
           ScaleLog {base = b2, refFactor = r2, multiplier = m2}) =>
            (case compareRealSafe (b1, b2) of
              EQUAL =>
                (case compareFactor (r1, r2) of
                  EQUAL => compareRealSafe (m1, m2)
                | ord => ord)
            | ord => ord)
        | (ScaleSpecial {id = id1, name = n1, ...},
           ScaleSpecial {id = id2, name = n2, ...}) =>
            (case String.compare (id1, id2) of
              EQUAL => String.compare (n1, n2)
            | ord => ord)
        | _ => EQUAL)
    | ord => ord

  fun compareTerm (t1 : term, t2 : term) =
    case compareTermKey (t1, t2) of
      EQUAL => Rational.compare (#exp t1, #exp t2)
    | ord => ord

  fun compareTermList ([], []) = EQUAL
    | compareTermList ([], _) = LESS
    | compareTermList (_, []) = GREATER
    | compareTermList (x :: xs, y :: ys) =
        case compareTerm (x, y) of
          EQUAL => compareTermList (xs, ys)
        | ord => ord

  fun sameMagnitude (a : t, b : t) =
    Dimension.equal (#dim a, #dim b)
    andalso compareFactor (#factor a, #factor b) = EQUAL
    andalso compareScale (#scale a, #scale b) = EQUAL

  fun sameUnit (a : t, b : t) =
    sameMagnitude (a, b)
    andalso compareTermList (#terms a, #terms b) = EQUAL

  fun compare (a : t, b : t) =
    case Dimension.compare (#dim a, #dim b) of
      EQUAL =>
        (case compareFactor (#factor a, #factor b) of
          EQUAL =>
            (case compareScale (#scale a, #scale b) of
              EQUAL =>
                (case compareTermList (#terms a, #terms b) of
                  EQUAL =>
                    (case String.compare (#symbol a, #symbol b) of
                      EQUAL => String.compare (#name a, #name b)
                    | ord => ord)
                | ord => ord)
            | ord => ord)
        | ord => ord)
    | ord => ord
end
