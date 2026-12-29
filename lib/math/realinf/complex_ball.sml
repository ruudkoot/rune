(* Rigorous complex rectangular ball arithmetic re + i * im, modeled on
   Fredrik Johansson's Arb (docs/plans/lib/realinf.md, Section 3). *)

structure ComplexBall :> COMPLEX_BALL =
struct
  type t = {re : RealBall.t, im : RealBall.t}

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  val zero : t = {re = RealBall.zero, im = RealBall.zero}
  val one : t = {re = RealBall.one, im = RealBall.zero}
  val i : t = {re = RealBall.zero, im = RealBall.one}
  val indeterminate : t = {re = RealBall.indeterminate, im = RealBall.indeterminate}

  fun rect (r : RealBall.t, im : RealBall.t) : t = {re = r, im = im}
  fun fromRealBall (x : RealBall.t) : t = {re = x, im = RealBall.zero}
  fun fromInt (n : int) : t = {re = RealBall.fromInt n, im = RealBall.zero}
  fun fromIntInf (n : IntInf.int) : t = {re = RealBall.fromIntInf n, im = RealBall.zero}
  fun fromRational (prec : int) (q : Rational.t) : t =
    {re = RealBall.fromRational prec q, im = RealBall.zero}
  fun fromRationalPair (prec : int) (r : Rational.t, im : Rational.t) : t =
    {re = RealBall.fromRational prec r, im = RealBall.fromRational prec im}

  fun re ({re = r, ...} : t) : RealBall.t = r
  fun im ({im = im, ...} : t) : RealBall.t = im
  fun conj ({re = r, im = im} : t) : t = {re = r, im = RealBall.neg im}
  fun neg ({re = r, im = im} : t) : t = {re = RealBall.neg r, im = RealBall.neg im}

  fun isExact ({re = r, im = im} : t) : bool =
    RealBall.isExact r andalso RealBall.isExact im

  fun isFinite ({re = r, im = im} : t) : bool =
    RealBall.isFinite r andalso RealBall.isFinite im

  fun isReal ({re = r, im = im} : t) : bool =
    RealBall.isZero im andalso not (BigFloat.isNan (RealBall.mid r))

  fun isZero ({re = r, im = im} : t) : bool =
    RealBall.isZero r andalso RealBall.isZero im

  fun containsZero ({re = r, im = im} : t) : bool =
    RealBall.containsZero r andalso RealBall.containsZero im

  fun contains (outer : t, inner : t) : bool =
    RealBall.contains (re outer, re inner) andalso RealBall.contains (im outer, im inner)

  fun overlaps (z : t, w : t) : bool =
    RealBall.overlaps (re z, re w) andalso RealBall.overlaps (im z, im w)

  fun relAccuracyBits (z : t) : int =
    if not (isFinite z) orelse containsZero z then
      case Int.maxInt of SOME m => Int.~ m | NONE => ~1000000000
    else if isExact z then
      case Int.maxInt of SOME m => m | NONE => 1000000000
    else
      let
        fun absTop (b : RealBall.t) : IntInf.int option =
          case BigFloat.toManExp (RealBall.mid b) of
            NONE => NONE
          | SOME {man, exp} =>
              SOME (IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man))))
        fun radCeil (r : Mag.t) : IntInf.int option =
          case Mag.toManExp r of
            NONE => NONE
          | SOME {man, exp} =>
              if man = 536870912 then SOME (IntInf.- (exp, z1)) else SOME exp
        val topOpt =
          case (absTop (re z), absTop (im z)) of
            (SOME tr, SOME ti) => SOME (IntInf.max (tr, ti))
          | (SOME tr, NONE) => SOME tr
          | (NONE, SOME ti) => SOME ti
          | (NONE, NONE) => NONE
        val radOpt =
          case (radCeil (RealBall.rad (re z)), radCeil (RealBall.rad (im z))) of
            (SOME rr, SOME ri) => SOME (IntInf.max (rr, ri))
          | (SOME rr, NONE) => SOME rr
          | (NONE, SOME ri) => SOME ri
          | (NONE, NONE) => NONE
        val maxI = case Int.maxInt of SOME m => m | NONE => 1000000000
      in
        case (topOpt, radOpt) of
          (SOME top, SOME cr) =>
            let val d = IntInf.- (top, cr)
            in
              if IntInf.compare (d, IntInf.fromInt maxI) = GREATER then maxI
              else if IntInf.compare (d, IntInf.fromInt (Int.~ maxI)) = LESS then Int.~ maxI
              else IntInf.toInt d
            end
        | _ => Int.~ maxI
      end

  fun trim ({re = r, im = im} : t) : t =
    {re = RealBall.trim r, im = RealBall.trim im}

  fun addError ({re = r, im = im} : t, err : Mag.t) : t =
    {re = RealBall.addError (r, err), im = RealBall.addError (im, err)}

  fun addError2Exp (z : t, e : IntInf.int) : t =
    addError (z, Mag.from2Exp e)

  fun eq (z : t, w : t) : RealBall.tri =
    case (RealBall.eq (re z, re w), RealBall.eq (im z, im w)) of
      (RealBall.SurelyTrue, RealBall.SurelyTrue) => RealBall.SurelyTrue
    | (RealBall.SurelyFalse, _) => RealBall.SurelyFalse
    | (_, RealBall.SurelyFalse) => RealBall.SurelyFalse
    | _ => RealBall.Unknown

  fun ne (z : t, w : t) : RealBall.tri =
    case eq (z, w) of
      RealBall.SurelyTrue => RealBall.SurelyFalse
    | RealBall.SurelyFalse => RealBall.SurelyTrue
    | RealBall.Unknown => RealBall.Unknown

  fun provablyNe (z : t, w : t) : bool = ne (z, w) = RealBall.SurelyTrue

  fun add (prec : int) (z : t, w : t) : t =
    {re = RealBall.add prec (re z, re w), im = RealBall.add prec (im z, im w)}

  fun sub (prec : int) (z : t, w : t) : t =
    {re = RealBall.sub prec (re z, re w), im = RealBall.sub prec (im z, im w)}

  fun halfUlp (prec : int, m : BigFloat.t) : Mag.t =
    case BigFloat.toManExp m of
      NONE => Mag.zero
    | SOME {man, exp} =>
        let
          val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
          val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
        in
          Mag.from2Exp (IntInf.- (top, IntInf.fromInt prec))
        end

  fun mul (prec : int) (z : t, w : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val a = re z and b = im z
      val c = re w and d = im w
    in
      if RealBall.isZero b andalso RealBall.isZero d then
        {re = RealBall.mul prec (a, c), im = RealBall.zero}
      else if RealBall.isZero b andalso RealBall.isZero c then
        {re = RealBall.zero, im = RealBall.mul prec (a, d)}
      else if RealBall.isZero a andalso RealBall.isZero d then
        {re = RealBall.zero, im = RealBall.mul prec (b, c)}
      else if RealBall.isZero a andalso RealBall.isZero c then
        {re = RealBall.neg (RealBall.mul prec (b, d)), im = RealBall.zero}
      else if Int.>= (prec, 512) andalso isFinite z andalso isFinite w then
        (* Gauss 3-multiplication on midpoints at guard precision + exact ball radius propagation. *)
        let
          val ma = RealBall.mid a and ra = RealBall.rad a
          val mb = RealBall.mid b and rb = RealBall.rad b
          val mc = RealBall.mid c and rc = RealBall.rad c
          val md = RealBall.mid d and rd = RealBall.rad d
          val gw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
          val ac = BigFloat.mul (gw, BigFloat.ToNearestEven, ma, mc)
          val bd = BigFloat.mul (gw, BigFloat.ToNearestEven, mb, md)
          val s1 = BigFloat.add (gw, BigFloat.ToNearestEven, ma, mb)
          val s2 = BigFloat.add (gw, BigFloat.ToNearestEven, mc, md)
          val p = BigFloat.mul (gw, BigFloat.ToNearestEven, s1, s2)
          val mRe = BigFloat.sub (prec, BigFloat.ToNearestEven, ac, bd)
          val acPlusBd = BigFloat.add (gw, BigFloat.ToNearestEven, ac, bd)
          val mIm = BigFloat.sub (prec, BigFloat.ToNearestEven, p, acPlusBd)
          (* Bound midpoint evaluation errors conservatively at gw bits *)
          val eAc = halfUlp (gw, ac)
          val eBd = halfUlp (gw, bd)
          val eS1 = halfUlp (gw, s1)
          val eS2 = halfUlp (gw, s2)
          val eP = Mag.add (Mag.add (Mag.mul (BigFloat.magUpper s1, eS2),
                                     Mag.mul (BigFloat.magUpper s2, eS1)),
                            Mag.add (Mag.mul (eS1, eS2), halfUlp (gw, p)))
          val eReMid = Mag.add (Mag.add (eAc, eBd), halfUlp (prec, mRe))
          val eImMid = Mag.add (Mag.add (eP, Mag.add (eAc, Mag.add (eBd, halfUlp (gw, acPlusBd)))),
                                halfUlp (prec, mIm))
          val maU = BigFloat.magUpper ma and mbU = BigFloat.magUpper mb
          val mcU = BigFloat.magUpper mc and mdU = BigFloat.magUpper md
          val rRe = Mag.add (Mag.add (Mag.add (Mag.mul (maU, rc), Mag.mul (mcU, ra)), Mag.mul (ra, rc)),
                             Mag.add (Mag.add (Mag.mul (mbU, rd), Mag.mul (mdU, rb)),
                                      Mag.add (Mag.mul (rb, rd), eReMid)))
          val rIm = Mag.add (Mag.add (Mag.add (Mag.mul (maU, rd), Mag.mul (mdU, ra)), Mag.mul (ra, rd)),
                             Mag.add (Mag.add (Mag.mul (mbU, rc), Mag.mul (mcU, rb)),
                                      Mag.add (Mag.mul (rb, rc), eImMid)))
        in
          {re = RealBall.fromMidRad (mRe, rRe), im = RealBall.fromMidRad (mIm, rIm)}
        end
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 4))
          val ac = RealBall.mul p' (a, c)
          val bd = RealBall.mul p' (b, d)
          val ad = RealBall.mul p' (a, d)
          val bc = RealBall.mul p' (b, c)
        in
          {re = RealBall.sub prec (ac, bd), im = RealBall.add prec (ad, bc)}
        end
    end

  fun mul2Exp ({re = r, im = im} : t, e : IntInf.int) : t =
    {re = RealBall.mul2Exp (r, e), im = RealBall.mul2Exp (im, e)}

  fun divide (prec : int) (z : t, w : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val a = re z and b = im z
      val c = re w and d = im w
    in
      if containsZero w then indeterminate
      else if RealBall.isZero d then
        {re = RealBall.divide prec (a, c), im = RealBall.divide prec (b, c)}
      else if RealBall.isZero c then
        {re = RealBall.divide prec (b, d), im = RealBall.neg (RealBall.divide prec (a, d))}
      else if not (isFinite z) orelse not (isFinite w) then
        if isFinite z andalso not (RealBall.isFinite c andalso RealBall.isFinite d) andalso
           Mag.isFinite (RealBall.rad c) andalso Mag.isFinite (RealBall.rad d) then
          zero
        else indeterminate
      else
        let
          fun maxExp (x : RealBall.t) : IntInf.int =
            let
              val midExp =
                case BigFloat.toManExp (RealBall.mid x) of
                  NONE => NONE
                | SOME {man, exp} => SOME (IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man))))
              val radExp =
                case Mag.toManExp (RealBall.rad x) of
                  NONE => NONE
                | SOME {exp, ...} => SOME exp
            in
              case (midExp, radExp) of
                (SOME me, SOME re) => IntInf.max (me, re)
              | (SOME me, NONE) => me
              | (NONE, SOME re) => re
              | (NONE, NONE) => z0
            end
          val s = IntInf.max (maxExp c, maxExp d)
          val z' = mul2Exp (z, IntInf.~ s)
          val w' = mul2Exp (w, IntInf.~ s)
          val a' = re z' and b' = im z'
          val c' = re w' and d' = im w'
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val denom = RealBall.add p' (RealBall.sqr p' c', RealBall.sqr p' d')
        in
          if RealBall.containsZero denom then indeterminate
          else
            let
              val numRe = RealBall.add p' (RealBall.mul p' (a', c'), RealBall.mul p' (b', d'))
              val numIm = RealBall.sub p' (RealBall.mul p' (b', c'), RealBall.mul p' (a', d'))
            in
              {re = RealBall.divide prec (numRe, denom),
               im = RealBall.divide prec (numIm, denom)}
            end
        end
    end

  fun inv (prec : int) (z : t) : t = divide prec (one, z)

  fun sqr (prec : int) (z : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val a = re z and b = im z
    in
      if RealBall.isZero b then {re = RealBall.sqr prec a, im = RealBall.zero}
      else if RealBall.isZero a then {re = RealBall.neg (RealBall.sqr prec b), im = RealBall.zero}
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 6))
          val a2 = RealBall.sqr p' a
          val b2 = RealBall.sqr p' b
          val ab2 = RealBall.mul2Exp (RealBall.mul p' (a, b), z1)
        in
          {re = RealBall.sub prec (a2, b2), im = RealBall.add prec (ab2, RealBall.zero)}
        end
    end

  fun mulI ({re = r, im = im} : t) : t = {re = RealBall.neg im, im = r}
  fun divI ({re = r, im = im} : t) : t = {re = im, im = RealBall.neg r}

  fun scale (prec : int) (s : RealBall.t, z : t) : t =
    {re = RealBall.mul prec (s, re z), im = RealBall.mul prec (s, im z)}

  fun powInt (prec : int) (z : t, n : IntInf.int) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if BigFloat.isNan (RealBall.mid (re z)) orelse BigFloat.isNan (RealBall.mid (im z)) then
        indeterminate
      else if IntInf.compare (n, z0) = EQUAL then one
      else if isZero z then
        if IntInf.compare (n, z0) = GREATER then zero else indeterminate
      else if isReal z then
        fromRealBall (RealBall.powInt prec (re z, n))
      else if IntInf.compare (IntInf.abs n, BigFloat.maxExpBits) = GREATER then
        indeterminate
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
          fun powPos (base : t, e : IntInf.int, acc : t) : t =
            if IntInf.compare (e, z0) = EQUAL then acc
            else
              let
                val acc' =
                  if IntInf.compare (IntInf.andb (e, z1), z0) <> EQUAL then mul p' (acc, base)
                  else acc
                val e' = IntInf.~>> (e, 0w1)
              in
                if IntInf.compare (e', z0) = EQUAL then acc'
                else powPos (sqr p' base, e', acc')
              end
          val posRes = powPos (z, IntInf.abs n, one)
        in
          if IntInf.compare (n, z0) = GREATER then
            add prec (posRes, zero)
          else
            inv prec posRes
        end
    end

  fun nonNegFromUpper (prec : int, u : BigFloat.t) : RealBall.t =
    if BigFloat.isNan u then RealBall.indeterminate
    else if BigFloat.isInf u then
      if BigFloat.gt (u, BigFloat.zero) then RealBall.posInf else RealBall.indeterminate
    else if BigFloat.le (u, BigFloat.zero) then RealBall.zero
    else
      let
        val uMag = BigFloat.magUpper u
        val half = Mag.mul2Exp (uMag, IntInf.fromInt ~1)
        val m0 =
          case Mag.toManExp half of
            NONE => BigFloat.zero
          | SOME {man, exp} => BigFloat.fromManExp (IntInf.fromInt man, IntInf.- (exp, IntInf.fromInt 30))
      in
        if Int.>= (prec, 30) then RealBall.fromMidRad (m0, half)
        else
          let val m = BigFloat.round (prec, BigFloat.ToPosInf, m0)
          in RealBall.fromMidRad (m, BigFloat.magUpper m) end
      end

  fun clampNonNeg (prec : int, b : RealBall.t) : RealBall.t =
    if not (RealBall.isFinite b) then
      if RealBall.isNonNegative b then b else RealBall.indeterminate
    else if RealBall.isNonNegative b then b
    else
      nonNegFromUpper (prec, RealBall.upper (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))) b)

  fun absSq (prec : int) (z : t) : RealBall.t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 6))
    in
      clampNonNeg (prec, RealBall.add prec (RealBall.sqr p' (re z), RealBall.sqr p' (im z)))
    end

  fun abs (prec : int) (z : t) : RealBall.t =
    RealBall.hypot prec (re z, im z)

  (* Self-contained certified atan for |x| <= 1 and pi for branch-cut arg in M2. *)
  local
    (* Certified atan(t) for finite RealBall t with |t| <= 1. *)
    fun atanUnit (prec : int, t : RealBall.t) : RealBall.t =
      if RealBall.isZero t then RealBall.zero
      else
        let
          val k = 12
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 32))
          fun halve (0, u) = u
            | halve (n, u) =
                let
                  val u2 = RealBall.sqr pw u
                  val den = RealBall.add pw (RealBall.one, RealBall.sqrt pw (RealBall.add pw (RealBall.one, u2)))
                in
                  halve (Int.- (n, 1), RealBall.divide pw (u, den))
                end
          val u = halve (k, t)
          (* Now |u| <= 2^-11; each term gains ~22 bits. *)
          val u2 = RealBall.sqr pw u
          val terms = Int.+ (Int.quot (pw, 20), 3)
          fun sumSeries (j, power, acc) =
            if Int.>= (j, terms) then
              let
                val tailMag = Mag.divide (Mag.add (BigFloat.magUpper (RealBall.mid power), RealBall.rad power),
                                          Mag.fromInt (Int.+ (Int.* (2, j), 1)))
              in
                RealBall.addError (acc, tailMag)
              end
            else
              let
                val denom = RealBall.fromInt (Int.+ (Int.* (2, j), 1))
                val term = RealBall.divide pw (power, denom)
                val acc' = if Int.rem (j, 2) = 0 then RealBall.add pw (acc, term)
                           else RealBall.sub pw (acc, term)
                val power' = RealBall.mul pw (power, u2)
              in
                sumSeries (Int.+ (j, 1), power', acc')
              end
          val s = sumSeries (0, u, RealBall.zero)
        in
          RealBall.mul2Exp (RealBall.add prec (s, RealBall.zero), IntInf.fromInt k)
        end

    fun atanNonNeg (prec : int, x : RealBall.t) : RealBall.t =
      let
        val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
        val pHalf = RealBall.mul2Exp (piBall pw, IntInf.fromInt ~1)
      in
        if RealBall.provablyLe (x, RealBall.one) then atanUnit (prec, x)
        else if RealBall.provablyGe (x, RealBall.one) then
          RealBall.sub prec (pHalf, atanUnit (prec, RealBall.inv pw x))
        else
          (* Straddles 1: evaluate at endpoints [lo, hi] safely. *)
          let
            val lo = RealBall.fromBigFloat (RealBall.lower pw x)
            val hi = RealBall.fromBigFloat (RealBall.upper pw x)
            val aLo = atanNonNeg (pw, lo)
            val aHi = atanNonNeg (pw, hi)
          in
            RealBall.fromInterval prec (RealBall.lower pw aLo, RealBall.upper pw aHi)
          end
      end

    and piBall (prec : int) : RealBall.t =
      let
        val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 24))
        val r5 = RealBall.fromRational pw (Rational.make (z1, IntInf.fromInt 5))
        val r239 = RealBall.fromRational pw (Rational.make (z1, IntInf.fromInt 239))
        val t5 = RealBall.mul pw (RealBall.fromInt 16, atanUnit (pw, r5))
        val t239 = RealBall.mul pw (RealBall.fromInt 4, atanUnit (pw, r239))
      in
        RealBall.sub prec (t5, t239)
      end

    fun atanAny (prec : int, x : RealBall.t) : RealBall.t =
      if RealBall.isNonNegative x then atanNonNeg (prec, x)
      else if RealBall.isNonPositive x then RealBall.neg (atanNonNeg (prec, RealBall.neg x))
      else
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val lo = RealBall.fromBigFloat (RealBall.lower pw x)
          val hi = RealBall.fromBigFloat (RealBall.upper pw x)
          val aLo = RealBall.neg (atanNonNeg (pw, RealBall.neg lo))
          val aHi = atanNonNeg (pw, hi)
        in
          RealBall.fromInterval prec (RealBall.lower pw aLo, RealBall.upper pw aHi)
        end
  in
    fun arg (prec : int) (z : t) : RealBall.t =
      let
        val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
        val x = re z and y = im z
      in
        if not (isFinite z) then RealBall.indeterminate
        else if isZero z then RealBall.indeterminate
        else if containsZero z then
          let
            val p = piBall (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12)))
            val r = Mag.add (BigFloat.magUpper (RealBall.mid p), RealBall.rad p)
          in
            RealBall.fromMidRad (BigFloat.zero, r)
          end
        else if RealBall.isPositive x then
          let val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          in atanAny (prec, RealBall.divide pw (y, x)) end
        else if RealBall.isPositive y then
          let
            val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
            val halfPi = RealBall.mul2Exp (piBall pw, IntInf.fromInt ~1)
          in
            RealBall.sub prec (halfPi, atanAny (pw, RealBall.divide pw (x, y)))
          end
        else if RealBall.isNegative y then
          let
            val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
            val negHalfPi = RealBall.neg (RealBall.mul2Exp (piBall pw, IntInf.fromInt ~1))
          in
            RealBall.sub prec (negHalfPi, atanAny (pw, RealBall.divide pw (x, y)))
          end
        else if RealBall.isNonNegative y then
          (* x <= 0, 0 not in z, y >= 0 (upper side of (-inf, 0) cut -> +pi). *)
          let
            val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
            val p = piBall pw
          in
            RealBall.sub prec (p, atanNonNeg (pw, RealBall.divide pw (y, RealBall.neg x)))
          end
        else
          (* x < 0 and 0 in y: crosses branch cut (-inf, 0), widen to [-pi, pi]. *)
          let
            val p = piBall (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12)))
            val r = Mag.add (BigFloat.magUpper (RealBall.mid p), RealBall.rad p)
          in
            RealBall.fromMidRad (BigFloat.zero, r)
          end
      end
  end

  fun sqrt (prec : int) (z : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val x = re z and y = im z
    in
      if not (isFinite z) then indeterminate
      else if isZero z then zero
      else if RealBall.isZero y andalso RealBall.isNonNegative x then
        fromRealBall (RealBall.sqrt prec x)
      else if RealBall.isZero y andalso RealBall.isNonPositive x then
        {re = RealBall.zero, im = RealBall.sqrt prec (RealBall.neg x)}
      else if containsZero z then
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val s = RealBall.sqrt prec (abs pw z)
          val rMax = Mag.add (BigFloat.magUpper (RealBall.mid s), RealBall.rad s)
        in
          {re = s, im = RealBall.fromMidRad (BigFloat.zero, rMax)}
        end
      else if RealBall.isNonNegative x then
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val r = abs pw z
          val rx = clampNonNeg (pw, RealBall.add pw (r, x))
          val u = RealBall.sqrt prec (RealBall.mul2Exp (rx, IntInf.fromInt ~1))
          val v = RealBall.divide prec (y, RealBall.mul2Exp (u, z1))
        in
          {re = u, im = v}
        end
      else if RealBall.isPositive y then
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val r = abs pw z
          val rx = clampNonNeg (pw, RealBall.sub pw (r, x))
          val v = RealBall.sqrt prec (RealBall.mul2Exp (rx, IntInf.fromInt ~1))
          val u = RealBall.divide prec (y, RealBall.mul2Exp (v, z1))
        in
          {re = u, im = v}
        end
      else if RealBall.isNegative y then
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val r = abs pw z
          val rx = clampNonNeg (pw, RealBall.sub pw (r, x))
          val vPos = RealBall.sqrt prec (RealBall.mul2Exp (rx, IntInf.fromInt ~1))
          val v = RealBall.neg vPos
          val u = RealBall.divide prec (RealBall.neg y, RealBall.mul2Exp (vPos, z1))
        in
          {re = u, im = v}
        end
      else
        (* Crosses branch cut (-inf, 0): 0 in y and x can be negative. *)
        let
          val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 12))
          val r = abs pw z
          val rHi = RealBall.upper pw r
          val xHi = RealBall.upper pw x
          val xLo = RealBall.lower pw x
          val sumHi = BigFloat.max (BigFloat.zero, BigFloat.add (pw, BigFloat.ToPosInf, rHi, xHi))
          val uMax = BigFloat.sqrt (pw, BigFloat.ToPosInf, BigFloat.mul2Exp (sumHi, IntInf.fromInt ~1))
          val reBall = nonNegFromUpper (prec, uMax)
          val diffHi = BigFloat.max (BigFloat.zero, BigFloat.sub (pw, BigFloat.ToPosInf, rHi, xLo))
          val vMax = BigFloat.sqrt (pw, BigFloat.ToPosInf, BigFloat.mul2Exp (diffHi, IntInf.fromInt ~1))
          val imBall = RealBall.fromMidRad (BigFloat.zero, BigFloat.magUpper vMax)
        in
          {re = reBall, im = imBall}
        end
    end

  fun rsqrt (prec : int) (z : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val pw = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
    in
      inv prec (sqrt pw z)
    end

  fun union (prec : int) (z : t, w : t) : t =
    {re = RealBall.union prec (re z, re w), im = RealBall.union prec (im z, im w)}

  fun intersect (prec : int) (z : t, w : t) : t option =
    case (RealBall.intersect prec (re z, re w), RealBall.intersect prec (im z, im w)) of
      (SOME r, SOME im) => SOME {re = r, im = im}
    | _ => NONE

  (* ---- Parsing and formatting ---- *)

  fun trimStr (s : string) : string =
    let
      val n = String.size s
      fun skipL i = if Int.< (i, n) andalso Char.isSpace (String.sub (s, i)) then skipL (Int.+ (i, 1)) else i
      fun skipR i = if Int.> (i, 0) andalso Char.isSpace (String.sub (s, Int.- (i, 1))) then skipR (Int.- (i, 1)) else i
      val lo = skipL 0
      val hi = skipR n
    in
      if Int.>= (lo, hi) then "" else String.substring (s, lo, Int.- (hi, lo))
    end

  fun parseImagTerm (prec : int, raw : string) : RealBall.t option =
    let
      val s = trimStr raw
      val n = String.size s
    in
      if n = 0 then NONE
      else if String.sub (s, Int.- (n, 1)) <> #"i" then NONE
      else
        let
          val body0 = trimStr (String.substring (s, 0, Int.- (n, 1)))
          val bn = String.size body0
          val body =
            if Int.> (bn, 0) andalso String.sub (body0, Int.- (bn, 1)) = #"*" then
              trimStr (String.substring (body0, 0, Int.- (bn, 1)))
            else body0
        in
          if body = "" orelse body = "+" then SOME RealBall.one
          else if body = "-" orelse body = "~" then SOME RealBall.negOne
          else RealBall.fromString prec body
        end
    end

  (* Find top-level binary '+' or '-' splitting "a + bi" or "a - bi". *)
  fun findSplitOp (s : string) : (int * bool) option =
    let
      val n = String.size s
      fun scan (idx, pDepth, bDepth, prevNonSpace, lastMatch) =
        if Int.>= (idx, n) then lastMatch
        else
          let
            val c = String.sub (s, idx)
            val nextPrev = if Char.isSpace c then prevNonSpace else c
          in
            if c = #"(" then scan (Int.+ (idx, 1), Int.+ (pDepth, 1), bDepth, nextPrev, lastMatch)
            else if c = #")" then scan (Int.+ (idx, 1), Int.max (0, Int.- (pDepth, 1)), bDepth, nextPrev, lastMatch)
            else if c = #"[" then scan (Int.+ (idx, 1), pDepth, Int.+ (bDepth, 1), nextPrev, lastMatch)
            else if c = #"]" then scan (Int.+ (idx, 1), pDepth, Int.max (0, Int.- (bDepth, 1)), nextPrev, lastMatch)
            else if pDepth = 0 andalso bDepth = 0 andalso Int.> (idx, 0) andalso (c = #"+" orelse c = #"-") then
              let
                val prev = String.sub (s, Int.- (idx, 1))
                val isExp = prev = #"e" orelse prev = #"E" orelse prev = #"p" orelse prev = #"P"
                val isPlusMinus =
                  c = #"+" andalso Int.<= (Int.+ (idx, 3), n) andalso String.substring (s, idx, 3) = "+/-"
                val isUnaryAfterOp =
                  prevNonSpace = #"+" orelse prevNonSpace = #"-" orelse
                  prevNonSpace = #"/" orelse prevNonSpace = #"\000"
              in
                if isPlusMinus then
                  scan (Int.+ (idx, 3), pDepth, bDepth, #"-", lastMatch)
                else if isExp orelse isUnaryAfterOp then
                  scan (Int.+ (idx, 1), pDepth, bDepth, nextPrev, lastMatch)
                else
                  scan (Int.+ (idx, 1), pDepth, bDepth, nextPrev, SOME (idx, c = #"-"))
              end
            else
              scan (Int.+ (idx, 1), pDepth, bDepth, nextPrev, lastMatch)
          end
    in
      scan (0, 0, 0, #"\000", NONE)
    end

  fun fromString (prec : int) (raw : string) : t option =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val s = trimStr raw
      val n = String.size s
    in
      if n = 0 then NONE
      else
        case findSplitOp s of
          SOME (opIdx, isNeg) =>
            let
              val lhs = trimStr (String.substring (s, 0, opIdx))
              val rhs = trimStr (String.substring (s, Int.+ (opIdx, 1), Int.- (n, Int.+ (opIdx, 1))))
            in
              if lhs = "" then
                (case parseImagTerm (prec, s) of
                   SOME imB => SOME {re = RealBall.zero, im = imB}
                 | NONE =>
                     (case RealBall.fromString prec s of
                        SOME reB => SOME {re = reB, im = RealBall.zero}
                      | NONE => NONE))
              else
                case (RealBall.fromString prec lhs, parseImagTerm (prec, rhs)) of
                  (SOME reB, SOME imB) =>
                    SOME {re = reB, im = if isNeg then RealBall.neg imB else imB}
                | _ => NONE
            end
        | NONE =>
            (case parseImagTerm (prec, s) of
               SOME imB => SOME {re = RealBall.zero, im = imB}
             | NONE =>
                 (case RealBall.fromString prec s of
                    SOME reB => SOME {re = reB, im = RealBall.zero}
                  | NONE => NONE))
    end

  fun toBallString (digits : int, z : t) : string =
    RealBall.toBallString (digits, re z) ^ " + " ^ RealBall.toBallString (digits, im z) ^ "i"

  fun toString {digits : int, mode : RealBall.fmt_mode} (z : t) : string =
    let
      val r = re z
      val imB = im z
    in
      if RealBall.isZero imB then
        RealBall.toString {digits = digits, mode = mode} r
      else if RealBall.isZero r then
        RealBall.toString {digits = digits, mode = mode} imB ^ "i"
      else
        let
          val rs = RealBall.toString {digits = digits, mode = mode} r
          val ims = RealBall.toString {digits = digits, mode = mode} imB
        in
          if Int.> (String.size ims, 0) andalso String.sub (ims, 0) = #"-" andalso mode = RealBall.FmtMidpoint then
            rs ^ " - " ^ String.substring (ims, 1, Int.- (String.size ims, 1)) ^ "i"
          else
            rs ^ " + " ^ ims ^ "i"
        end
    end

  fun pretty (digits : int, z : t) : Compiler.pretty =
    let
      val r = re z
      val imB = im z
      val iTok = Compiler.PrettyBlock (0, false, [Compiler.ContextProperty ("role", "syn.imaginary")],
                   [Compiler.PrettyString "i"])
      fun parenWrap (b : RealBall.t) : Compiler.pretty =
        if RealBall.isExact b then RealBall.pretty (digits, b)
        else
          Compiler.PrettyBlock (0, false, [],
            [Compiler.PrettyString "(", RealBall.pretty (digits, b), Compiler.PrettyString ")"])
    in
      if RealBall.isZero imB then
        RealBall.pretty (digits, r)
      else if RealBall.isZero r then
        Compiler.PrettyBlock (0, false, [], [parenWrap imB, iTok])
      else
        let
          val negExact = RealBall.isExact imB andalso RealBall.isNegative imB
        in
          if negExact then
            Compiler.PrettyBlock (0, false, [],
              [parenWrap r, Compiler.PrettyString " - ", RealBall.pretty (digits, RealBall.neg imB), iTok])
          else
            Compiler.PrettyBlock (0, false, [],
              [parenWrap r, Compiler.PrettyString " + ", parenWrap imB, iTok])
        end
    end

  fun refine {initPrec : int, maxPrec : int} (f : int -> t) (ok : t -> bool) : t option =
    let
      val _ = BigFloat.round (initPrec, BigFloat.ToZero, BigFloat.zero)
      val _ = BigFloat.round (maxPrec, BigFloat.ToZero, BigFloat.zero)
      fun loop p =
        let val b = f p
        in
          if ok b then SOME b
          else if Int.>= (p, maxPrec) then NONE
          else
            let
              val nextP = if Int.> (p, Int.quot (maxPrec, 2)) then maxPrec else Int.* (p, 2)
            in
              loop nextP
            end
        end
    in
      if Int.> (initPrec, maxPrec) then NONE
      else loop initPrec
    end
end
