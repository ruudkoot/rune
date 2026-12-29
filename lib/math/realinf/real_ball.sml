(* Rigorous real midpoint-radius ball arithmetic [mid - rad, mid + rad],
   modeled on Fredrik Johansson's Arb (docs/plans/lib/realinf.md, Section 3). *)

structure RealBall :> REAL_BALL =
struct
  type t = {mid : BigFloat.t, rad : Mag.t}

  datatype tri =
      SurelyTrue
    | SurelyFalse
    | Unknown

  datatype fmt_mode =
      FmtBall
    | FmtMidpoint
    | FmtInterval

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  val maxIntVal : int =
    case Int.maxInt of
      SOME m => m
    | NONE => 1000000000

  val zero : t = {mid = BigFloat.zero, rad = Mag.zero}
  val one : t = {mid = BigFloat.one, rad = Mag.zero}
  val negOne : t = {mid = BigFloat.negOne, rad = Mag.zero}
  val posInf : t = {mid = BigFloat.posInf, rad = Mag.zero}
  val negInf : t = {mid = BigFloat.negInf, rad = Mag.zero}
  val indeterminate : t = {mid = BigFloat.nan, rad = Mag.posInf}

  fun isIndet ({mid, rad} : t) : bool =
    BigFloat.isNan mid orelse (BigFloat.isInf mid andalso Mag.isInf rad)

  fun magToBigFloat (r : Mag.t) : BigFloat.t =
    case Mag.toManExp r of
      NONE => if Mag.isZero r then BigFloat.zero else BigFloat.posInf
    | SOME {man, exp} =>
        BigFloat.fromManExp (IntInf.fromInt man, IntInf.- (exp, IntInf.fromInt 30))

  (* Guaranteed upper bound <= 1/2 ULP_p(m) on ToNearestEven rounding of m to prec bits. *)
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

  fun fromInt (n : int) : t = {mid = BigFloat.fromInt n, rad = Mag.zero}
  fun fromIntInf (n : IntInf.int) : t = {mid = BigFloat.fromIntInf n, rad = Mag.zero}
  fun fromBigFloat (x : BigFloat.t) : t =
    if BigFloat.isNan x then indeterminate
    else {mid = x, rad = Mag.zero}

  fun fromRealExact (x : real) : t =
    fromBigFloat (BigFloat.fromRealExact x)

  fun fromMidRad (mid : BigFloat.t, rad : Mag.t) : t =
    if BigFloat.isNan mid then indeterminate
    else {mid = mid, rad = rad}

  fun fromRational (prec : int) (q : Rational.t) : t =
    let
      val lo = BigFloat.fromRational (prec, BigFloat.ToNegInf, q)
      val hi = BigFloat.fromRational (prec, BigFloat.ToPosInf, q)
    in
      if BigFloat.equal (lo, hi) then {mid = lo, rad = Mag.zero}
      else
        let
          val m = BigFloat.fromRational (prec, BigFloat.ToNearestEven, q)
        in
          {mid = m, rad = halfUlp (prec, m)}
        end
    end

  fun mid ({mid = m, ...} : t) : BigFloat.t = m
  fun rad ({rad = r, ...} : t) : Mag.t = r

  fun lower (prec : int) ({mid = m, rad = r} : t) : BigFloat.t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if BigFloat.isNan m then BigFloat.nan
      else if Mag.isInf r then BigFloat.negInf
      else if BigFloat.isInf m then m
      else BigFloat.sub (prec, BigFloat.ToNegInf, m, magToBigFloat r)
    end

  fun upper (prec : int) ({mid = m, rad = r} : t) : BigFloat.t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if BigFloat.isNan m then BigFloat.nan
      else if Mag.isInf r then BigFloat.posInf
      else if BigFloat.isInf m then m
      else BigFloat.add (prec, BigFloat.ToPosInf, m, magToBigFloat r)
    end

  fun isExact ({mid = m, rad = r} : t) : bool =
    Mag.isZero r andalso not (BigFloat.isNan m)

  fun isFinite ({mid = m, rad = r} : t) : bool =
    BigFloat.isFinite m andalso Mag.isFinite r

  fun isZero ({mid = m, rad = r} : t) : bool =
    BigFloat.isZero m andalso Mag.isZero r

  fun invertOrder LESS = GREATER
    | invertOrder GREATER = LESS
    | invertOrder EQUAL = EQUAL

  fun topOf (x : BigFloat.t) : IntInf.int =
    case BigFloat.toManExp x of
      SOME {man, exp} => IntInf.+ (exp, IntInf.fromInt (IntInf.log2 (IntInf.abs man)))
    | NONE => z0

  (* Exact a - b for finite BigFloats with a > b > 0 and 0 <= topOf a - topOf b <= 2. *)
  fun subExactPos (a : BigFloat.t, b : BigFloat.t) : BigFloat.t =
    case (BigFloat.toManExp a, BigFloat.toManExp b) of
      (SOME {man = ma, exp = ea}, SOME {man = mb, exp = eb}) =>
        (case IntInf.compare (ea, eb) of
           EQUAL => BigFloat.fromManExp (IntInf.- (ma, mb), ea)
         | GREATER =>
             let val sh = Word.fromInt (IntInf.toInt (IntInf.- (ea, eb)))
             in BigFloat.fromManExp (IntInf.- (IntInf.<< (ma, sh), mb), eb) end
         | LESS =>
             let val sh = Word.fromInt (IntInf.toInt (IntInf.- (eb, ea)))
             in BigFloat.fromManExp (IntInf.- (ma, IntInf.<< (mb, sh)), ea) end)
    | _ => BigFloat.sub (64, BigFloat.ToNearestEven, a, b)

  (* Exact comparison of (a + b) vs c for finite non-negative BigFloat a, b, c. *)
  fun compareSum (a : BigFloat.t, b : BigFloat.t, c : BigFloat.t) : order =
    if BigFloat.isZero b then BigFloat.compare (a, c)
    else if BigFloat.isZero a then BigFloat.compare (b, c)
    else if BigFloat.isZero c then GREATER
    else
      let
        val (hi, lo) = if BigFloat.lt (a, b) then (b, a) else (a, b)
      in
        if BigFloat.ge (hi, c) then GREATER
        else if IntInf.compare (IntInf.+ (topOf hi, z2), topOf c) <> GREATER then LESS
        else
          let
            val sLo = BigFloat.add (64, BigFloat.ToZero, hi, lo)
            val sHi = BigFloat.add (64, BigFloat.ToPosInf, hi, lo)
          in
            if BigFloat.lt (sHi, c) then LESS
            else if BigFloat.gt (sLo, c) then GREATER
            else if BigFloat.equal (sLo, c) andalso BigFloat.equal (sHi, c) then EQUAL
            else BigFloat.compare (lo, subExactPos (c, hi))
          end
      end

  (* Exact comparison of (a + b + c) vs d for finite non-negative BigFloat a, b, c, d. *)
  fun compareSum3vs1 (a : BigFloat.t, b : BigFloat.t, c : BigFloat.t, d : BigFloat.t) : order =
    let
      val (x1, x2) = if BigFloat.lt (a, b) then (b, a) else (a, b)
      val (x1, x2, x3) =
        if BigFloat.lt (x1, c) then (c, x1, x2)
        else if BigFloat.lt (x2, c) then (x1, c, x2)
        else (x1, x2, c)
    in
      if BigFloat.isZero x3 then compareSum (x1, x2, d)
      else if BigFloat.isZero d then GREATER
      else if BigFloat.ge (x1, d) then GREATER
      else if IntInf.compare (IntInf.+ (topOf x1, IntInf.fromInt 3), topOf d) <> GREATER then LESS
      else compareSum (x2, x3, subExactPos (d, x1))
    end

  (* Exact comparison of (a + b) vs (c + d) for finite non-negative BigFloat a, b, c, d. *)
  fun compareSum2vs2 (a : BigFloat.t, b : BigFloat.t, c : BigFloat.t, d : BigFloat.t) : order =
    let
      val (x1, x2) = if BigFloat.lt (a, b) then (b, a) else (a, b)
      val (y1, y2) = if BigFloat.lt (c, d) then (d, c) else (c, d)
    in
      if BigFloat.isZero x2 then invertOrder (compareSum (y1, y2, x1))
      else if BigFloat.isZero y2 then compareSum (x1, x2, y1)
      else
        case BigFloat.compare (x1, y1) of
          EQUAL => BigFloat.compare (x2, y2)
        | GREATER =>
            if IntInf.compare (IntInf.+ (topOf y1, z2), topOf x1) <> GREATER then GREATER
            else compareSum (subExactPos (x1, y1), x2, y2)
        | LESS =>
            if IntInf.compare (IntInf.+ (topOf x1, z2), topOf y1) <> GREATER then LESS
            else invertOrder (compareSum (subExactPos (y1, x1), y2, x2))
    end

  (* Exact comparison of |mx - my| vs (rx + ry) for finite mx, my and finite non-negative rx, ry. *)
  fun compareAbsDiffVsSum (mx : BigFloat.t, my : BigFloat.t, rx : BigFloat.t, ry : BigFloat.t) : order =
    if BigFloat.equal (mx, my) then
      if BigFloat.isZero rx andalso BigFloat.isZero ry then EQUAL else LESS
    else
      let
        val sx = BigFloat.sign mx
        val sy = BigFloat.sign my
      in
        if sx = 0 then invertOrder (compareSum (rx, ry, BigFloat.abs my))
        else if sy = 0 then invertOrder (compareSum (rx, ry, BigFloat.abs mx))
        else if sx <> sy then compareSum2vs2 (BigFloat.abs mx, BigFloat.abs my, rx, ry)
        else
          let
            val ax = BigFloat.abs mx
            val ay = BigFloat.abs my
            val (big, small) = if BigFloat.gt (ax, ay) then (ax, ay) else (ay, ax)
          in
            invertOrder (compareSum3vs1 (small, rx, ry, big))
          end
      end

  (* Exact comparison of (|mo - mi| + ri) vs ro for finite mo, mi and finite non-negative ri, ro. *)
  fun compareAbsDiffPlusVs (mo : BigFloat.t, mi : BigFloat.t, ri : BigFloat.t, ro : BigFloat.t) : order =
    if BigFloat.gt (ri, ro) then GREATER
    else if BigFloat.equal (mo, mi) then BigFloat.compare (ri, ro)
    else
      let
        val so = BigFloat.sign mo
        val si = BigFloat.sign mi
      in
        if so = 0 then compareSum (BigFloat.abs mi, ri, ro)
        else if si = 0 then compareSum (BigFloat.abs mo, ri, ro)
        else if so <> si then compareSum3vs1 (BigFloat.abs mo, BigFloat.abs mi, ri, ro)
        else
          let
            val ao = BigFloat.abs mo
            val ai = BigFloat.abs mi
            val (big, small) = if BigFloat.gt (ao, ai) then (ao, ai) else (ai, ao)
          in
            compareSum2vs2 (big, ri, ro, small)
          end
      end

  (* Exact comparison of |a - b| vs r >= 0 for finite BigFloat a, b, r. *)
  fun compareAbsDiff (a : BigFloat.t, b : BigFloat.t, r : BigFloat.t) : order =
    compareAbsDiffVsSum (a, b, r, BigFloat.zero)

  fun containsBigFloat (x as {mid = m, rad = r} : t, a : BigFloat.t) : bool =
    if isIndet x then true
    else if BigFloat.isNan a then false
    else if Mag.isInf r then true
    else if BigFloat.isInf m then BigFloat.equal (m, a)
    else if BigFloat.isInf a then false
    else compareAbsDiff (m, a, magToBigFloat r) <> GREATER

  fun containsZero (x : t) : bool = containsBigFloat (x, BigFloat.zero)
  fun containsInt (x : t, n : IntInf.int) : bool = containsBigFloat (x, BigFloat.fromIntInf n)

  fun isPositive (x as {mid = m, rad = r} : t) : bool =
    if isIndet x orelse Mag.isInf r then false
    else if BigFloat.isInf m then BigFloat.gt (m, BigFloat.zero)
    else BigFloat.gt (m, BigFloat.zero) andalso BigFloat.gt (m, magToBigFloat r)

  fun isNegative (x as {mid = m, rad = r} : t) : bool =
    if isIndet x orelse Mag.isInf r then false
    else if BigFloat.isInf m then BigFloat.lt (m, BigFloat.zero)
    else BigFloat.lt (m, BigFloat.zero) andalso BigFloat.gt (BigFloat.abs m, magToBigFloat r)

  fun isNonNegative (x as {mid = m, rad = r} : t) : bool =
    if isIndet x orelse Mag.isInf r then false
    else if BigFloat.isInf m then BigFloat.gt (m, BigFloat.zero)
    else BigFloat.ge (m, BigFloat.zero) andalso BigFloat.ge (m, magToBigFloat r)

  fun isNonPositive (x as {mid = m, rad = r} : t) : bool =
    if isIndet x orelse Mag.isInf r then false
    else if BigFloat.isInf m then BigFloat.lt (m, BigFloat.zero)
    else BigFloat.le (m, BigFloat.zero) andalso BigFloat.ge (BigFloat.abs m, magToBigFloat r)

  fun isNonzero (x : t) : bool = not (containsZero x)

  fun contains (outer as {mid = mo, rad = ro} : t, inner as {mid = mi, rad = ri} : t) : bool =
    if isIndet outer then true
    else if isIndet inner then false
    else if Mag.isInf ro then true
    else if Mag.isInf ri then false
    else if BigFloat.isInf mo then BigFloat.equal (mo, mi)
    else if BigFloat.isInf mi then false
    else if Mag.compare (ro, ri) = LESS then false
    else
      let
        val dLo = BigFloat.abs (BigFloat.sub (64, BigFloat.ToZero, mo, mi))
        val dHi = BigFloat.abs (BigFloat.sub (64, BigFloat.AwayFromZero, mo, mi))
        val rIn = magToBigFloat ri
        val rOut = magToBigFloat ro
        val sHi = BigFloat.add (64, BigFloat.ToPosInf, dHi, rIn)
        val sLo = BigFloat.add (64, BigFloat.ToZero, dLo, rIn)
      in
        if BigFloat.le (sHi, rOut) then true
        else if BigFloat.gt (sLo, rOut) then false
        else compareAbsDiffPlusVs (mo, mi, rIn, rOut) <> GREATER
      end

  fun overlaps (x as {mid = mx, rad = rx} : t, y as {mid = my, rad = ry} : t) : bool =
    if isIndet x orelse isIndet y then true
    else if Mag.isInf rx orelse Mag.isInf ry then true
    else if BigFloat.isInf mx orelse BigFloat.isInf my then BigFloat.equal (mx, my)
    else
      let
        val rX = magToBigFloat rx
        val rY = magToBigFloat ry
        val dLo = BigFloat.abs (BigFloat.sub (64, BigFloat.ToZero, mx, my))
        val dHi = BigFloat.abs (BigFloat.sub (64, BigFloat.AwayFromZero, mx, my))
        val sumHi = BigFloat.add (64, BigFloat.ToPosInf, rX, rY)
        val sumLo = BigFloat.add (64, BigFloat.ToZero, rX, rY)
      in
        if BigFloat.le (dHi, sumLo) then true
        else if BigFloat.gt (dLo, sumHi) then false
        else compareAbsDiffVsSum (mx, my, rX, rY) <> GREATER
      end

  fun clampInt (v : IntInf.int) : int =
    let
      val maxI = IntInf.fromInt maxIntVal
      val minI = IntInf.~ maxI
    in
      if IntInf.compare (v, maxI) = GREATER then maxIntVal
      else if IntInf.compare (v, minI) = LESS then Int.~ maxIntVal
      else IntInf.toInt v
    end

  fun ceilLog2Mag (r : Mag.t) : IntInf.int option =
    case Mag.toManExp r of
      NONE => NONE
    | SOME {man, exp} =>
        if man = 536870912 then SOME (IntInf.- (exp, z1))
        else SOME exp

  fun absAccuracyBits ({mid = m, rad = r} : t) : int option =
    if not (BigFloat.isFinite m) then NONE
    else
      case ceilLog2Mag r of
        NONE => NONE
      | SOME c => SOME (clampInt (IntInf.~ c))

  fun relAccuracyBits (x as {mid = m, rad = r} : t) : int =
    if not (isFinite x) orelse containsZero x then Int.~ maxIntVal
    else if Mag.isZero r then maxIntVal
    else
      case (BigFloat.toManExp m, ceilLog2Mag r) of
        (SOME {man, exp}, SOME cr) =>
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
          in
            clampInt (IntInf.- (top, cr))
          end
      | _ => Int.~ maxIntVal

  fun trim (x as {mid = m, rad = r} : t) : t =
    if not (isFinite x) orelse Mag.isZero r orelse BigFloat.isZero m then x
    else
      case (BigFloat.toManExp m, ceilLog2Mag r) of
        (SOME {man, exp}, SOME cr) =>
          let
            val b = Int.+ (IntInf.log2 (IntInf.abs man), 1)
            val top = IntInf.+ (exp, IntInf.fromInt (Int.- (b, 1)))
            val keepInf = IntInf.+ (IntInf.- (top, cr), IntInf.fromInt 16)
          in
            if IntInf.compare (keepInf, z0) <> GREATER then
              {mid = BigFloat.zero, rad = Mag.add (r, BigFloat.magUpper m)}
            else if IntInf.compare (keepInf, IntInf.fromInt b) = LESS andalso
                    IntInf.compare (keepInf, IntInf.fromInt BigFloat.maxPrecBits) <> GREATER then
              let
                val keep = IntInf.toInt keepInf
                val m' = BigFloat.round (keep, BigFloat.ToNearestEven, m)
                val err = halfUlp (keep, m')
              in
                {mid = m', rad = Mag.add (r, err)}
              end
            else x
          end
      | _ => x

  fun addError ({mid = m, rad = r} : t, err : Mag.t) : t =
    if BigFloat.isNan m then indeterminate
    else {mid = m, rad = Mag.add (r, err)}

  fun addError2Exp (x : t, e : IntInf.int) : t =
    addError (x, Mag.from2Exp e)

  (* ---- Certified three-valued comparisons ---- *)

  fun compare (x as {mid = mx, rad = rx} : t, y as {mid = my, rad = ry} : t) : order option =
    if isIndet x orelse isIndet y then NONE
    else if isExact x andalso isExact y then SOME (BigFloat.compare (mx, my))
    else if Mag.isInf rx orelse Mag.isInf ry then NONE
    else if BigFloat.isInf mx orelse BigFloat.isInf my then
      let val ord = BigFloat.compare (mx, my)
      in if ord = EQUAL then NONE else SOME ord end
    else
      case BigFloat.compare (mx, my) of
        EQUAL => NONE
      | LESS =>
          let
            val rX = magToBigFloat rx
            val rY = magToBigFloat ry
            val dLo = BigFloat.abs (BigFloat.sub (64, BigFloat.ToZero, my, mx))
            val dHi = BigFloat.abs (BigFloat.sub (64, BigFloat.AwayFromZero, my, mx))
            val sumHi = BigFloat.add (64, BigFloat.ToPosInf, rX, rY)
            val sumLo = BigFloat.add (64, BigFloat.ToZero, rX, rY)
          in
            if BigFloat.gt (dLo, sumHi) then SOME LESS
            else if BigFloat.le (dHi, sumLo) then NONE
            else if compareAbsDiffVsSum (mx, my, rX, rY) = GREATER then SOME LESS
            else NONE
          end
      | GREATER =>
          let
            val rX = magToBigFloat rx
            val rY = magToBigFloat ry
            val dLo = BigFloat.abs (BigFloat.sub (64, BigFloat.ToZero, mx, my))
            val dHi = BigFloat.abs (BigFloat.sub (64, BigFloat.AwayFromZero, mx, my))
            val sumHi = BigFloat.add (64, BigFloat.ToPosInf, rX, rY)
            val sumLo = BigFloat.add (64, BigFloat.ToZero, rX, rY)
          in
            if BigFloat.gt (dLo, sumHi) then SOME GREATER
            else if BigFloat.le (dHi, sumLo) then NONE
            else if compareAbsDiffVsSum (mx, my, rX, rY) = GREATER then SOME GREATER
            else NONE
          end

  fun lt (x, y) =
    if isIndet x orelse isIndet y then Unknown
    else if isExact x andalso isExact y then
      if BigFloat.lt (mid x, mid y) then SurelyTrue else SurelyFalse
    else
      case compare (x, y) of
        SOME LESS => SurelyTrue
      | SOME GREATER => SurelyFalse
      | _ =>
          if isFinite x andalso isFinite y andalso BigFloat.ge (mid x, mid y) then
            (* If hi(y) <= lo(x), then x >= y everywhere => lt is SurelyFalse. *)
            if compareAbsDiffVsSum (mid x, mid y, magToBigFloat (rad x), magToBigFloat (rad y)) <> LESS then
              SurelyFalse
            else Unknown
          else Unknown

  fun le (x, y) =
    if isIndet x orelse isIndet y then Unknown
    else if isExact x andalso isExact y then
      if BigFloat.le (mid x, mid y) then SurelyTrue else SurelyFalse
    else
      case compare (x, y) of
        SOME GREATER => SurelyFalse
      | SOME LESS => SurelyTrue
      | _ =>
          if isFinite x andalso isFinite y andalso BigFloat.le (mid x, mid y) then
            if compareAbsDiffVsSum (mid x, mid y, magToBigFloat (rad x), magToBigFloat (rad y)) <> LESS then
              SurelyTrue
            else Unknown
          else Unknown

  fun gt (x, y) = lt (y, x)
  fun ge (x, y) = le (y, x)

  fun eq (x, y) =
    if isIndet x orelse isIndet y then Unknown
    else if isExact x andalso isExact y then
      if BigFloat.equal (mid x, mid y) then SurelyTrue else SurelyFalse
    else if not (overlaps (x, y)) then SurelyFalse
    else Unknown

  fun ne (x, y) =
    case eq (x, y) of
      SurelyTrue => SurelyFalse
    | SurelyFalse => SurelyTrue
    | Unknown => Unknown

  fun provablyLt (x, y) = lt (x, y) = SurelyTrue
  fun provablyLe (x, y) = le (x, y) = SurelyTrue
  fun provablyGt (x, y) = gt (x, y) = SurelyTrue
  fun provablyGe (x, y) = ge (x, y) = SurelyTrue
  fun provablyNe (x, y) = ne (x, y) = SurelyTrue

  (* ---- Certified arithmetic ---- *)

  fun neg ({mid = m, rad = r} : t) : t =
    if BigFloat.isNan m then indeterminate
    else {mid = BigFloat.neg m, rad = r}

  fun abs (x as {mid = m, rad = r} : t) : t =
    if isIndet x then indeterminate
    else if Mag.isInf r then {mid = BigFloat.zero, rad = Mag.posInf}
    else if BigFloat.isInf m then posInf
    else if isNonNegative x then x
    else if isNonPositive x then neg x
    else
      (* 0 is inside (m - r, m + r); enclose [0, |m| + r] tightly and non-negatively. *)
      let
        val hi = Mag.add (BigFloat.magUpper m, r)
        val half = Mag.mul2Exp (hi, IntInf.fromInt ~1)
        val m' = magToBigFloat half
      in
        {mid = m', rad = half}
      end

  fun mul2Exp ({mid = m, rad = r} : t, e : IntInf.int) : t =
    if BigFloat.isNan m then indeterminate
    else {mid = BigFloat.mul2Exp (m, e), rad = Mag.mul2Exp (r, e)}

  fun add (prec : int) (x as {mid = mx, rad = rx} : t, y as {mid = my, rad = ry} : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if Mag.isInf rx orelse Mag.isInf ry then
        if BigFloat.isFinite mx andalso BigFloat.isFinite my then
          {mid = BigFloat.zero, rad = Mag.posInf}
        else indeterminate
      else if BigFloat.isInf mx orelse BigFloat.isInf my then
        let val s = BigFloat.add (prec, BigFloat.ToNearestEven, mx, my)
        in if BigFloat.isNan s then indeterminate else {mid = s, rad = Mag.add (rx, ry)} end
      else
        let
          val m = BigFloat.add (prec, BigFloat.ToNearestEven, mx, my)
          val isExactSum =
            Mag.isZero rx andalso Mag.isZero ry andalso
            (if BigFloat.isZero mx then Int.<= (BigFloat.bitLength my, prec)
             else if BigFloat.isZero my then Int.<= (BigFloat.bitLength mx, prec)
             else if BigFloat.isZero m then true
             else
               case (BigFloat.toManExp mx, BigFloat.toManExp my) of
                 (SOME {man = m1, exp = e1}, SOME {man = m2, exp = e2}) =>
                   let
                     val b1 = Int.+ (IntInf.log2 (IntInf.abs m1), 1)
                     val b2 = Int.+ (IntInf.log2 (IntInf.abs m2), 1)
                     val eMin = IntInf.min (e1, e2)
                     val topMax = IntInf.max (IntInf.+ (e1, IntInf.fromInt (Int.- (b1, 1))),
                                              IntInf.+ (e2, IntInf.fromInt (Int.- (b2, 1))))
                   in
                     if IntInf.compare (IntInf.- (topMax, eMin), IntInf.fromInt (Int.- (prec, 2))) <> GREATER then
                       true
                     else
                       let
                         val mLo = BigFloat.add (prec, BigFloat.ToNegInf, mx, my)
                         val mHi = BigFloat.add (prec, BigFloat.ToPosInf, mx, my)
                       in
                         BigFloat.equal (mLo, mHi)
                       end
                   end
               | _ => false)
          val rndErr = if isExactSum then Mag.zero else halfUlp (prec, m)
        in
          {mid = m, rad = Mag.add (Mag.add (rx, ry), rndErr)}
        end
    end

  fun sub (prec : int) (x : t, y : t) : t =
    add prec (x, neg y)

  fun mul (prec : int) (x as {mid = mx, rad = rx} : t, y as {mid = my, rad = ry} : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if isZero x then
        if isFinite y then zero else indeterminate
      else if isZero y then
        if isFinite x then zero else indeterminate
      else if not (BigFloat.isFinite mx) orelse not (BigFloat.isFinite my) then
        if containsZero x orelse containsZero y orelse Mag.isInf rx orelse Mag.isInf ry then
          indeterminate
        else
          let
            val pos = (BigFloat.sign mx > 0) = (BigFloat.sign my > 0)
          in
            if pos then posInf else negInf
          end
      else if Mag.isInf rx orelse Mag.isInf ry then
        {mid = BigFloat.zero, rad = Mag.posInf}
      else
        let
          val m = BigFloat.mul (prec, BigFloat.ToNearestEven, mx, my)
          val isExactProd =
            Mag.isZero rx andalso Mag.isZero ry andalso
            Int.<= (Int.+ (BigFloat.bitLength mx, BigFloat.bitLength my), prec)
          val rndErr = if isExactProd then Mag.zero else halfUlp (prec, m)
          val t1 = Mag.mul (BigFloat.magUpper mx, ry)
          val t2 = Mag.mul (BigFloat.magUpper my, rx)
          val t3 = Mag.mul (rx, ry)
          val r = Mag.add (Mag.add (t1, t2), Mag.add (t3, rndErr))
        in
          {mid = m, rad = r}
        end
    end

  fun divide (prec : int) (x as {mid = mx, rad = rx} : t, y as {mid = my, rad = ry} : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if containsZero y then indeterminate
      else if BigFloat.isInf my then
        if isFinite x then zero else indeterminate
      else if BigFloat.isInf mx then
        let
          val pos = (BigFloat.sign mx > 0) = (BigFloat.sign my > 0)
        in
          if pos then posInf else negInf
        end
      else if Mag.isInf rx then
        {mid = BigFloat.zero, rad = Mag.posInf}
      else
        let
          val myLo = BigFloat.magLower my
          val yLo0 = Mag.subLower (myLo, ry)
          val yLo =
            if not (Mag.isZero yLo0) then yLo0
            else
              let
                val absMy = BigFloat.abs my
                val rBf = magToBigFloat ry
                val p = Int.min (BigFloat.maxPrecBits,
                          Int.max (64, Int.+ (BigFloat.bitLength absMy, 64)))
                val diff = BigFloat.sub (p, BigFloat.ToZero, absMy, rBf)
              in
                BigFloat.magLower diff
              end
          val m = BigFloat.divide (prec, BigFloat.ToNearestEven, mx, my)
          val isExactPow2Div =
            Mag.isZero rx andalso Mag.isZero ry andalso
            BigFloat.bitLength my = 1 andalso Int.<= (BigFloat.bitLength mx, prec)
          val rndErr = if isExactPow2Div then Mag.zero else halfUlp (prec, m)
          val num = Mag.add (Mag.mul (BigFloat.magUpper my, rx), Mag.mul (BigFloat.magUpper mx, ry))
          val den = Mag.mulLower (myLo, yLo)
          val err = Mag.divide (num, den)
        in
          {mid = m, rad = Mag.add (err, rndErr)}
        end
    end

  fun inv (prec : int) (x : t) : t = divide prec (one, x)

  fun sqr (prec : int) (x as {mid = mx, rad = rx} : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x then indeterminate
      else if Mag.isInf rx then
        (* x^2 >= 0 with unbounded upper end *)
        indeterminate
      else if BigFloat.isInf mx then posInf
      else
        let
          fun nonNegZeroToHi () =
            let
              val u = Mag.add (BigFloat.magUpper mx, rx)
              val hi = Mag.sqr u
              val half = Mag.mul2Exp (hi, IntInf.fromInt ~1)
              val m0 = magToBigFloat half
            in
              if Int.>= (prec, 30) then {mid = m0, rad = half}
              else
                let
                  val m = BigFloat.round (prec, BigFloat.ToPosInf, m0)
                in
                  {mid = m, rad = BigFloat.magUpper m}
                end
            end
        in
          if containsZero x then nonNegZeroToHi ()
          else
            let
              val m = BigFloat.sqr (prec, BigFloat.ToNearestEven, mx)
              val isExactSqr =
                Mag.isZero rx andalso Int.<= (Int.* (2, BigFloat.bitLength mx), prec)
              val rndErr = if isExactSqr then Mag.zero else halfUlp (prec, m)
              val twoMxRx = Mag.mul2Exp (Mag.mul (BigFloat.magUpper mx, rx), z1)
              val r = Mag.add (Mag.add (twoMxRx, Mag.sqr rx), rndErr)
            in
              if BigFloat.ge (m, magToBigFloat r) then {mid = m, rad = r}
              else nonNegZeroToHi ()
            end
        end
    end

  fun nonNegEnclosure (prec : int, hi : Mag.t) : t =
    if Mag.isZero hi then zero
    else if Mag.isInf hi then indeterminate
    else
      let
        val half = Mag.mul2Exp (hi, IntInf.fromInt ~1)
        val m0 = magToBigFloat half
      in
        if Int.>= (prec, 30) then {mid = m0, rad = half}
        else
          let val m = BigFloat.round (prec, BigFloat.ToPosInf, m0)
          in {mid = m, rad = BigFloat.magUpper m} end
      end

  fun clampNonNeg (prec : int, x : t) : t =
    if isIndet x then indeterminate
    else if isNonNegative x then x
    else if Mag.isInf (rad x) then indeterminate
    else if BigFloat.isInf (mid x) then
      if BigFloat.gt (mid x, BigFloat.zero) then posInf else indeterminate
    else
      let
        val hiBf = upper (Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))) x
      in
        if BigFloat.le (hiBf, BigFloat.zero) then zero
        else nonNegEnclosure (prec, BigFloat.magUpper hiBf)
      end

  fun sqrt (prec : int) (x as {mid = mx, rad = rx} : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x then indeterminate
      else if not (isNonNegative x) then
        if BigFloat.isInf mx andalso BigFloat.gt (mx, BigFloat.zero) andalso Mag.isFinite rx then posInf
        else indeterminate
      else if isZero x then zero
      else if BigFloat.isInf mx then posInf
      else if isPositive x then
        let
          val mxLo = BigFloat.magLower mx
          val lo0 = Mag.subLower (mxLo, rx)
          val lo =
            if not (Mag.isZero lo0) then lo0
            else
              let
                val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength mx, 64)))
              in
                BigFloat.magLower (BigFloat.sub (p, BigFloat.ToZero, mx, magToBigFloat rx))
              end
          val m = BigFloat.sqrt (prec, BigFloat.ToNearestEven, mx)
          val isExactSqrt =
            Mag.isZero rx andalso
            let val bm = BigFloat.bitLength m
            in Int.<= (bm, prec) andalso
               Int.<= (Int.* (2, bm), BigFloat.maxPrecBits) andalso
               Int.<= (Int.* (2, bm), Int.+ (BigFloat.bitLength mx, 2)) andalso
               BigFloat.equal (BigFloat.sqr (Int.max (1, Int.* (2, bm)), BigFloat.ToNearestEven, m), mx)
            end
          val rndErr = if isExactSqrt then Mag.zero else halfUlp (prec, m)
          val denLo = Mag.max (Mag.mul2Exp (Mag.sqrtLower lo, z1), Mag.sqrtLower mxLo)
          val err = Mag.divide (rx, denLo)
          val r = Mag.add (err, rndErr)
        in
          if BigFloat.ge (m, magToBigFloat r) then {mid = m, rad = r}
          else nonNegEnclosure (prec, Mag.sqrt (Mag.add (BigFloat.magUpper mx, rx)))
        end
      else
        nonNegEnclosure (prec, Mag.sqrt (Mag.add (BigFloat.magUpper mx, rx)))
    end

  fun rsqrt (prec : int) (x : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x then indeterminate
      else if BigFloat.isInf (mid x) andalso BigFloat.gt (mid x, BigFloat.zero) andalso Mag.isFinite (rad x) then zero
      else if not (isPositive x) then indeterminate
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
        in
          inv prec (sqrt p' x)
        end
    end

  fun fromInterval (prec : int) (lo : BigFloat.t, hi : BigFloat.t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if BigFloat.isNan lo orelse BigFloat.isNan hi then indeterminate
      else if BigFloat.gt (lo, hi) then indeterminate
      else if BigFloat.isInf lo orelse BigFloat.isInf hi then
        if BigFloat.equal (lo, hi) then {mid = lo, rad = Mag.zero}
        else indeterminate
      else if BigFloat.equal (lo, hi) then
        let
          val m = BigFloat.round (prec, BigFloat.ToNearestEven, lo)
        in
          {mid = m, rad = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, m, lo))}
        end
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
          val sum = BigFloat.add (p', BigFloat.ToNearestEven, lo, hi)
          val m = BigFloat.round (prec, BigFloat.ToNearestEven, BigFloat.mul2Exp (sum, IntInf.~ z1))
          val pErr = Int.min (BigFloat.maxPrecBits,
                       Int.max (64, Int.+ (Int.+ (BigFloat.bitLength lo, BigFloat.bitLength hi), 32)))
          val d1 = BigFloat.magUpper (BigFloat.sub (pErr, BigFloat.AwayFromZero, m, lo))
          val d2 = BigFloat.magUpper (BigFloat.sub (pErr, BigFloat.AwayFromZero, hi, m))
        in
          {mid = m, rad = Mag.max (d1, d2)}
        end
    end

  fun powInt (prec : int) (x : t, n : IntInf.int) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if BigFloat.isNan (mid x) then indeterminate
      else if IntInf.compare (n, z0) = EQUAL then one
      else if isZero x then
        if IntInf.compare (n, z0) = GREATER then zero else indeterminate
      else if isExact x andalso BigFloat.equal (mid x, BigFloat.one) then one
      else if isExact x andalso BigFloat.equal (mid x, BigFloat.negOne) then
        if IntInf.compare (IntInf.rem (n, z2), z0) = EQUAL then one else negOne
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
          val posRes = powPos (x, IntInf.abs n, one)
        in
          if IntInf.compare (n, z0) = GREATER then
            add prec (posRes, zero)
          else
            inv prec posRes
        end
    end

  fun rootN (prec : int) (n : int, x : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if Int.< (n, 1) then
        MathError.raiseError (MathError.Domain, "RealBall.rootN", "root order must be >= 1")
      else if n = 1 then add prec (x, zero)
      else if n = 2 then sqrt prec x
      else if isIndet x then indeterminate
      else if isZero x then zero
      else if Int.rem (n, 2) = 0 andalso not (isNonNegative x) then
        if BigFloat.isInf (mid x) andalso BigFloat.gt (mid x, BigFloat.zero) andalso Mag.isFinite (rad x) then posInf
        else indeterminate
      else if not (isFinite x) then
        if Mag.isInf (rad x) then indeterminate
        else if BigFloat.gt (mid x, BigFloat.zero) then posInf
        else negInf
      else if isNegative x then
        neg (rootN prec (n, neg x))
      else if containsZero x then
        (* Odd root crossing zero, or non-negative even root containing zero. *)
        let
          val u = Mag.add (BigFloat.magUpper (mid x), rad x)
          val uBall = fromBigFloat (magToBigFloat u)
          val rBall = rootN prec (n, uBall)
          val hi = Mag.add (BigFloat.magUpper (mid rBall), rad rBall)
        in
          if isNonNegative x then nonNegEnclosure (prec, hi)
          else {mid = BigFloat.zero, rad = hi}
        end
      else
        (* Strictly positive finite x. *)
        let
          val mx = mid x
          val rx = rad x
          val nInf = IntInf.fromInt n
          val w = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 24))
          (* Seed y0 for mx^(1/n) using scaled mantissa. *)
          val {man = mMan, exp = mExp} = valOf (BigFloat.toManExp mx)
          val b = Int.+ (IntInf.log2 mMan, 1)
          val top = IntInf.+ (mExp, IntInf.fromInt (Int.- (b, 1)))
          val (qExp, remExp) = IntInf.divMod (top, nInf)
          val topBits = BigFloat.round (53, BigFloat.ToNearestEven, BigFloat.mul2Exp (mx, IntInf.~ top))
          val manReal = BigFloat.toReal (BigFloat.ToNearestEven, topBits)
          val logVal = (Math.ln manReal + Real.fromLargeInt remExp * Math.ln 2.0) / Real.fromInt n
          val y0 = BigFloat.mul2Exp (BigFloat.fromRealExact (Math.exp logVal), qExp)
          val nBf = BigFloat.fromInt n
          val nMinus1Bf = BigFloat.fromInt (Int.- (n, 1))
          val nMinus1 = IntInf.fromInt (Int.- (n, 1))
          fun newtonStep (pw, y) =
            let
              val yPow = powInt pw (fromBigFloat y, nMinus1)
              val yPowM = mid yPow
              val term1 = BigFloat.mul (pw, BigFloat.ToNearestEven, nMinus1Bf, y)
              val term2 = BigFloat.divide (pw, BigFloat.ToNearestEven, mx, yPowM)
            in
              BigFloat.divide (pw, BigFloat.ToNearestEven, BigFloat.add (pw, BigFloat.ToNearestEven, term1, term2), nBf)
            end
          fun polish (pw, y) =
            let
              val y1 = newtonStep (pw, y)
              val y2 = newtonStep (pw, y1)
            in
              if Int.>= (pw, w) then y2
              else polish (Int.min (w, Int.* (pw, 2)), y2)
            end
          val yFinal = polish (Int.min (w, 64), y0)
          val m = BigFloat.round (prec, BigFloat.ToNearestEven, yFinal)
          (* Rigorously certify |m - x^(1/n)| for all x in [mx - rx, mx + rx]. *)
          val loBf = lower w x
          val loBall = fromBigFloat loBf
          val hiBf = upper w x
          fun wideFallback () =
            let
              val hiMag =
                case BigFloat.toManExp hiBf of
                  SOME {man = hm, exp = he} =>
                    let
                      val hiTop = IntInf.+ (he, IntInf.fromInt (Int.+ (IntInf.log2 (IntInf.abs hm), 1)))
                    in
                      Mag.from2Exp (IntInf.+ (IntInf.div (hiTop, nInf), z1))
                    end
                | NONE => Mag.posInf
            in
              nonNegEnclosure (prec, hiMag)
            end
        in
          if BigFloat.le (loBf, BigFloat.zero) orelse
             not (BigFloat.isFinite m) orelse
             BigFloat.le (m, BigFloat.zero) then
            wideFallback ()
          else
            let
              val mPow = powInt w (fromBigFloat m, nInf)
              val diffMid = sub w (mPow, fromBigFloat mx)
              val resid = Mag.add (BigFloat.magUpper (mid diffMid), rad diffMid)
              val totalNum = Mag.add (resid, rx)
              (* Lower bound for derivative n * y^(n-1) on [lo^(1/n), m]: require 0 < loRoot <= min(m, lo^(1/n)). *)
              val loRoot =
                let
                  fun tryFactors [] =
                        let
                          val loTop = topOf loBf
                        in
                          BigFloat.min (m, BigFloat.from2Exp (IntInf.div (loTop, nInf)))
                        end
                    | tryFactors (f :: fs) =
                        let
                          val yMin = BigFloat.mul (64, BigFloat.ToZero, m, BigFloat.fromRealExact f)
                          val yMinPow = powInt 64 (fromBigFloat yMin, nInf)
                        in
                          if BigFloat.gt (yMin, BigFloat.zero) andalso provablyLe (yMinPow, loBall) then yMin
                          else tryFactors fs
                        end
                in
                  tryFactors [0.9999, 0.99, 0.9, 0.5]
                end
              val loRootPow = powInt 64 (fromBigFloat loRoot, nMinus1)
              val derivLo = Mag.mulLower (Mag.fromIntInfLower nInf, Mag.subLower (BigFloat.magLower (mid loRootPow), rad loRootPow))
              val err = Mag.divide (totalNum, derivLo)
              val r = Mag.add (err, halfUlp (prec, m))
            in
              if BigFloat.ge (m, magToBigFloat r) then {mid = m, rad = r}
              else wideFallback ()
            end
        end
    end

  fun cbrt (prec : int) (x : t) : t = rootN prec (3, x)

  fun hypot (prec : int) (x : t, y : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if not (isFinite x) orelse not (isFinite y) then
        if Mag.isInf (rad x) orelse Mag.isInf (rad y) then indeterminate
        else posInf
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
          val sumSq = clampNonNeg (p', add p' (sqr p' x, sqr p' y))
        in
          sqrt prec sumSq
        end
    end

  fun fma (prec : int) (a : t, b : t, c : t) : t =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet a orelse isIndet b orelse isIndet c then indeterminate
      else if not (isFinite a) orelse not (isFinite b) orelse not (isFinite c) then
        add prec (mul prec (a, b), c)
      else
        let
          val ma = mid a and ra = rad a
          val mb = mid b and rb = rad b
          val mc = mid c and rc = rad c
          val m = BigFloat.fma (prec, BigFloat.ToNearestEven, ma, mb, mc)
          val rndErr = halfUlp (prec, m)
          val abErr = Mag.add (Mag.add (Mag.mul (BigFloat.magUpper ma, rb),
                                        Mag.mul (BigFloat.magUpper mb, ra)),
                               Mag.mul (ra, rb))
          val r = Mag.add (Mag.add (abErr, rc), rndErr)
        in
          {mid = m, rad = r}
        end
    end

  fun min (prec : int) (x : t, y : t) : t =
    let val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if provablyLe (x, y) then add prec (x, zero)
      else if provablyLe (y, x) then add prec (y, zero)
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
          val lo = BigFloat.min (lower p' x, lower p' y)
          val hi = BigFloat.min (upper p' x, upper p' y)
        in
          fromInterval prec (lo, hi)
        end
    end

  fun max (prec : int) (x : t, y : t) : t =
    let val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else if provablyGe (x, y) then add prec (x, zero)
      else if provablyGe (y, x) then add prec (y, zero)
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
          val lo = BigFloat.max (lower p' x, lower p' y)
          val hi = BigFloat.max (upper p' x, upper p' y)
        in
          fromInterval prec (lo, hi)
        end
    end

  fun union (prec : int) (x : t, y : t) : t =
    let val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if isIndet x orelse isIndet y then indeterminate
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 8))
          val lo = BigFloat.min (lower p' x, lower p' y)
          val hi = BigFloat.max (upper p' x, upper p' y)
        in
          fromInterval prec (lo, hi)
        end
    end

  fun intersect (prec : int) (x : t, y : t) : t option =
    let val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
    in
      if not (overlaps (x, y)) then NONE
      else if isIndet x then SOME (add prec (y, zero))
      else if isIndet y then SOME (add prec (x, zero))
      else
        let
          val p' = Int.min (BigFloat.maxPrecBits, Int.+ (prec, 16))
          val lo = BigFloat.max (lower p' x, lower p' y)
          val hi = BigFloat.min (upper p' x, upper p' y)
        in
          if BigFloat.gt (lo, hi) then NONE
          else SOME (fromInterval prec (lo, hi))
        end
    end

  val halfMag : Mag.t = Mag.from2Exp (IntInf.~ z1)

  fun floor (x : t) : IntInf.int option =
    if not (isFinite x) then NONE
    else if isExact x then SOME (BigFloat.floor (mid x))
    else if Mag.compare (rad x, halfMag) <> LESS then NONE
    else
      let
        val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength (mid x), 64)))
        val fl = BigFloat.floor (lower p x)
        val fu = BigFloat.floor (upper p x)
      in
        if IntInf.compare (fl, fu) = EQUAL then SOME fl else NONE
      end

  fun ceil (x : t) : IntInf.int option =
    if not (isFinite x) then NONE
    else if isExact x then SOME (BigFloat.ceil (mid x))
    else if Mag.compare (rad x, halfMag) <> LESS then NONE
    else
      let
        val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength (mid x), 64)))
        val cl = BigFloat.ceil (lower p x)
        val cu = BigFloat.ceil (upper p x)
      in
        if IntInf.compare (cl, cu) = EQUAL then SOME cl else NONE
      end

  fun trunc (x : t) : IntInf.int option =
    if not (isFinite x) then NONE
    else if isExact x then SOME (BigFloat.trunc (mid x))
    else if Mag.compare (rad x, Mag.one) <> LESS then NONE
    else
      let
        val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength (mid x), 64)))
        val tl = BigFloat.trunc (lower p x)
        val tu = BigFloat.trunc (upper p x)
      in
        if IntInf.compare (tl, tu) = EQUAL then SOME tl else NONE
      end

  fun roundInt (x : t) : IntInf.int option =
    if not (isFinite x) then NONE
    else if isExact x then SOME (BigFloat.roundInt (mid x))
    else if Mag.compare (rad x, halfMag) <> LESS then NONE
    else
      let
        val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.+ (BigFloat.bitLength (mid x), 64)))
        val rl = BigFloat.roundInt (lower p x)
        val ru = BigFloat.roundInt (upper p x)
      in
        if IntInf.compare (rl, ru) = EQUAL then SOME rl else NONE
      end

  fun toReal ({mid = m, ...} : t) : real =
    BigFloat.toReal (BigFloat.ToNearestEven, m)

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

  fun findSub (pat : string, s : string) : int option =
    let
      val plen = String.size pat
      val slen = String.size s
      fun loop i =
        if Int.> (Int.+ (i, plen), slen) then NONE
        else if String.substring (s, i, plen) = pat then SOME i
        else loop (Int.+ (i, 1))
    in
      loop 0
    end

  fun parsePlainBall (prec : int, s : string) : t option =
    let val t = trimStr s
    in
      if t = "" then NONE
      else
        let
          val loOpt = BigFloat.fromString (prec, BigFloat.ToNegInf, t)
          val hiOpt = BigFloat.fromString (prec, BigFloat.ToPosInf, t)
        in
          case (loOpt, hiOpt) of
            (SOME lo, SOME hi) =>
              if BigFloat.isNan lo then SOME indeterminate
              else SOME (fromInterval prec (lo, hi))
          | _ => NONE
        end
    end

  fun parseMidRadSplit (s : string) : (string * string) option =
    case findSub ("+/-", s) of
      SOME i => SOME (String.substring (s, 0, i), String.substring (s, Int.+ (i, 3), Int.- (String.size s, Int.+ (i, 3))))
    | NONE =>
        (case findSub ("\194\177", s) of
           SOME i => SOME (String.substring (s, 0, i), String.substring (s, Int.+ (i, 2), Int.- (String.size s, Int.+ (i, 2))))
         | NONE => NONE)

  fun fromString (prec : int) (raw : string) : t option =
    let
      val _ = BigFloat.round (prec, BigFloat.ToZero, BigFloat.zero)
      val s = trimStr raw
      val len = String.size s
    in
      if len = 0 then NONE
      else
        let
          val inner =
            if Int.>= (len, 2) andalso
               ((String.sub (s, 0) = #"[" andalso String.sub (s, Int.- (len, 1)) = #"]") orelse
                (String.sub (s, 0) = #"(" andalso String.sub (s, Int.- (len, 1)) = #")"))
            then trimStr (String.substring (s, 1, Int.- (len, 2)))
            else s
        in
          case parseMidRadSplit inner of
            SOME (mStr, rStr) =>
              let val rTrim = trimStr rStr
              in
                if String.map Char.toLower rTrim = "inf" then
                  (case parsePlainBall (prec, mStr) of
                     SOME mb => if BigFloat.isNan (mid mb) then SOME indeterminate else SOME {mid = mid mb, rad = Mag.posInf}
                   | NONE => NONE)
                else
                  case (parsePlainBall (prec, mStr), BigFloat.fromString (64, BigFloat.ToPosInf, rTrim)) of
                    (SOME mb, SOME rb) =>
                      if BigFloat.isNan rb orelse BigFloat.lt (rb, BigFloat.zero) then NONE
                      else SOME (addError (mb, BigFloat.magUpper rb))
                  | _ => NONE
              end
          | NONE =>
              (* Check interval "[lo, hi]" if outer brackets were present *)
              if Int.>= (len, 2) andalso String.sub (s, 0) = #"[" andalso String.sub (s, Int.- (len, 1)) = #"]" then
                (case findSub (",", inner) of
                   SOME ci =>
                     let
                       val loStr = trimStr (String.substring (inner, 0, ci))
                       val hiStr = trimStr (String.substring (inner, Int.+ (ci, 1), Int.- (String.size inner, Int.+ (ci, 1))))
                     in
                       case (BigFloat.fromString (prec, BigFloat.ToNegInf, loStr),
                             BigFloat.fromString (prec, BigFloat.ToPosInf, hiStr)) of
                         (SOME lo, SOME hi) =>
                           if BigFloat.isNan lo orelse BigFloat.isNan hi orelse BigFloat.gt (lo, hi) then NONE
                           else SOME (fromInterval prec (lo, hi))
                       | _ => NONE
                     end
                 | NONE => parsePlainBall (prec, inner))
              else
                parsePlainBall (prec, s)
        end
    end

  fun addMidDecError (m : BigFloat.t, mStr : string, r : Mag.t) : Mag.t =
    if not (BigFloat.isFinite m) orelse Mag.isInf r then r
    else
      let
        val strBits = Int.quot (Int.* (String.size mStr, 34), 10)
        val wp = Int.min (BigFloat.maxPrecBits,
                   Int.max (64, Int.max (Int.+ (BigFloat.bitLength m, 64), Int.+ (strBits, 64))))
      in
        case (BigFloat.fromString (wp, BigFloat.ToNegInf, mStr),
              BigFloat.fromString (wp, BigFloat.ToPosInf, mStr)) of
          (SOME lo, SOME hi) =>
            if BigFloat.isFinite lo andalso BigFloat.isFinite hi then
              let
                val d1 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, m, lo))
                val d2 = BigFloat.magUpper (BigFloat.sub (64, BigFloat.AwayFromZero, hi, m))
              in
                Mag.add (r, Mag.max (d1, d2))
              end
            else Mag.posInf
        | _ => Mag.posInf
      end

  fun toBallString (digits : int, x as {mid = m, rad = r} : t) : string =
    if isIndet x then "[NaN +/- inf]"
    else
      let
        val mStr = BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, m)
        val totalRad = addMidDecError (m, mStr, r)
      in
        "[" ^ mStr ^ " +/- " ^ Mag.toString totalRad ^ "]"
      end

  fun toIntervalString (digits : int, x : t) : string =
    if isIndet x then "[-inf, inf]"
    else
      let
        val p = Int.min (BigFloat.maxPrecBits, Int.max (64, Int.* (digits, 4)))
        val lo = lower p x
        val hi = upper p x
      in
        "[" ^ BigFloat.toDecimalString (digits, BigFloat.ToNegInf, lo) ^ ", " ^
        BigFloat.toDecimalString (digits, BigFloat.ToPosInf, hi) ^ "]"
      end

  fun toString {digits : int, mode : fmt_mode} (x : t) : string =
    case mode of
      FmtBall => toBallString (digits, x)
    | FmtInterval => toIntervalString (digits, x)
    | FmtMidpoint =>
        if isIndet x then "NaN"
        else if isExact x then BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, mid x)
        else if not (isFinite x) then toBallString (digits, x)
        else
          let
            val rel = relAccuracyBits x
          in
            if Int.<= (rel, 4) then toBallString (digits, x)
            else
              let
                (* Conservative decimal digits: floor(rel * 0.301) - 1 *)
                val certDigits = Int.min (digits, Int.max (1, Int.- (Int.quot (Int.* (rel, 301), 1000), 1)))
              in
                BigFloat.toDecimalString (certDigits, BigFloat.ToNearestEven, mid x)
              end
          end

  fun pretty (digits : int, x : t) : Compiler.pretty =
    if isIndet x then
      Compiler.PrettyBlock (0, false, [Compiler.ContextProperty ("role", "faint")],
        [Compiler.PrettyString "[NaN +/- inf]"])
    else if isExact x then
      BigFloat.pretty (digits, mid x)
    else
      let
        val m = mid x
        val mStr = BigFloat.toDecimalString (digits, BigFloat.ToNearestEven, m)
        val totalRad = addMidDecError (m, mStr, rad x)
      in
        Compiler.PrettyBlock
          (0, false, [Compiler.ContextProperty ("role", "syn.number")],
           [Compiler.PrettyBlock (0, false, [Compiler.ContextProperty ("role", "syn.number")],
              [Compiler.PrettyString mStr]),
            Compiler.PrettyBlock
              (0, false, [Compiler.ContextProperty ("role", "faint")],
               [Compiler.PrettyString " ",
                Compiler.PrettyStringWithWidth ("\194\177", 1),
                Compiler.PrettyString (" " ^ Mag.toString totalRad)])])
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
