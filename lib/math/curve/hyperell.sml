(* Hyperelliptic and genus-2 curves `y^2 + Q(x)*y = P(x)` over `Q`, `C`, and
   generic `RingCtx.field_ctx` domains: Liu's genus-2 reduction, Igusa
   invariants, minimal and extremal integral models, Stoll-Cremona reduction,
   Kedlaya-Harvey p-adic Frobenius and zeta characteristic polynomials,
   Molin-Neurohr complex period matrices, Stoll's rational-point sieve,
   automorphisms, and isomorphisms.

   Implements: HYPERELL *)

structure Hyperell :> HYPERELL =
struct
  (* ---- Public Types ---- *)

  type 'a curve = {p : 'a PolyCtx.poly, q : 'a PolyCtx.poly}

  datatype 'a point =
      InfPlus
    | InfMinus
    | Affine of 'a * 'a

  type 'a change = {
    m00 : 'a, m01 : 'a, m10 : 'a, m11 : 'a,
    e : 'a,
    h : 'a PolyCtx.poly
  }

  type igusa_invs = {
    j2 : Rational.t,
    j4 : Rational.t,
    j6 : Rational.t,
    j8 : Rational.t,
    j10 : Rational.t
  }

  type genus2_red = {
    conductor : IntInf.int,
    conductorFactor : FactorInt.factorization,
    minimalModel : Rational.t curve,
    localTypes : (IntInf.int * string * string) list
  }

  (* ---- Integer & Rational Constants ---- *)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val fiveI : IntInf.int = IntInf.fromInt 5
  val sixI : IntInf.int = IntInf.fromInt 6
  val sevenI : IntInf.int = IntInf.fromInt 7
  val eightI : IntInf.int = IntInf.fromInt 8
  val nineI : IntInf.int = IntInf.fromInt 9
  val tenI : IntInf.int = IntInf.fromInt 10
  val twelveI : IntInf.int = IntInf.fromInt 12
  val sixteenI : IntInf.int = IntInf.fromInt 16

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val r = IntInf.rem (a, m)
    in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base : IntInf.int, k : int, acc : IntInf.int) : IntInf.int =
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

  fun modPowInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base : IntInf.int, exp : IntInf.int, acc : IntInf.int) : IntInf.int =
        if exp <= zeroI then acc
        else
          let
            val acc' =
              if IntInf.andb (exp, oneI) <> zeroI then IntInf.rem (IntInf.* (acc, base), m)
              else acc
            val base' = IntInf.rem (IntInf.* (base, base), m)
          in
            go (base', IntInf.~>> (exp, 0w1), acc')
          end
    in
      if m = oneI then zeroI
      else modPos (go (modPos (b, m), e, oneI), m)
    end

  fun invModP (oper : string, a : IntInf.int, p : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = FactorInt.gcdExt (modPos (a, p), p)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, oper, "element not invertible modulo p")
      else
        modPos (u, p)
    end

  fun legendre (a : IntInf.int, p : IntInf.int) : int =
    let
      val r = modPos (a, p)
    in
      if r = zeroI then 0
      else if p = twoI then 1
      else
        let
          val e = IntInf.quot (IntInf.- (p, oneI), twoI)
          val v = modPowInf (r, e, p)
        in
          if v = oneI then 1 else ~1
        end
    end

  fun valInt (n : IntInf.int, p : IntInf.int) : int option =
    case MathBits.valuation (n, p) of
      NONE => NONE
    | SOME (v, _) => SOME v

  fun valRat (r : Rational.t, p : IntInf.int) : int option =
    if Rational.isZero r then NONE
    else
      let
        val vn = case MathBits.valuation (Rational.num r, p) of SOME (v, _) => v | NONE => 0
        val vd = case MathBits.valuation (Rational.den r, p) of SOME (v, _) => v | NONE => 0
      in
        SOME (vn - vd)
      end

  fun valOptMin (a : int option, b : int option) : int option =
    case (a, b) of
      (NONE, _) => b
    | (_, NONE) => a
    | (SOME x, SOME y) => SOME (Int.min (x, y))

  (* ---- Generic FieldCtx Polynomial Helpers ---- *)

  fun pDeg (v : 'a PolyCtx.poly) : int = Vector.length v - 1

  fun pCoeff (ctx : 'a RingCtx.field_ctx) (v : 'a PolyCtx.poly, k : int) : 'a =
    if k < 0 orelse k >= Vector.length v then #zero (#ring ctx)
    else Vector.sub (v, k)

  fun pScale (ctx : 'a RingCtx.field_ctx) (c : 'a, v : 'a PolyCtx.poly) : 'a PolyCtx.poly =
    let
      val r = #ring ctx
    in
      if #isZero r c then Vector.fromList []
      else PolyCtx.normalize r (Vector.map (fn x => #mul r (c, x)) v)
    end

  fun pSubstHomog (ctx : 'a RingCtx.field_ctx)
                  (f : 'a PolyCtx.poly, deg : int,
                   a : 'a, b : 'a, c : 'a, d : 'a) : 'a PolyCtx.poly =
    let
      val r = #ring ctx
      val linA : 'a PolyCtx.poly = PolyCtx.normalize r (Vector.fromList [b, a])
      val linC : 'a PolyCtx.poly = PolyCtx.normalize r (Vector.fromList [d, c])
      val powC = Array.array (deg + 1, Vector.fromList [#one r])
      fun fillC i =
        if i > deg then ()
        else (Array.update (powC, i, PolyCtx.mul r (Array.sub (powC, i - 1), linC));
              fillC (i + 1))
      val () = if deg >= 1 then fillC 1 else ()
      val powA = Array.array (deg + 1, Vector.fromList [#one r])
      fun fillA i =
        if i > deg then ()
        else (Array.update (powA, i, PolyCtx.mul r (Array.sub (powA, i - 1), linA));
              fillA (i + 1))
      val () = if deg >= 1 then fillA 1 else ()
      fun sumTerms (i, acc) =
        if i > deg then acc
        else
          let
            val ci = pCoeff ctx (f, i)
          in
            if #isZero r ci then sumTerms (i + 1, acc)
            else
              let
                val term = PolyCtx.mul r (Array.sub (powA, i), Array.sub (powC, deg - i))
                val scaled = pScale ctx (ci, term)
              in
                sumTerms (i + 1, PolyCtx.add r (acc, scaled))
              end
          end
    in
      sumTerms (0, Vector.fromList [])
    end

  fun powField (ctx : 'a RingCtx.field_ctx) (x : 'a, n : int) : 'a =
    let
      val r = #ring ctx
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then #mul r (acc, base) else acc
          in if k = 1 then acc' else go (#mul r (base, base), k div 2, acc') end
    in
      go (x, n, #one r)
    end

  (* ---- Genus, Discriminant, Points, Coordinate Changes ---- *)

  fun genus (c : 'a curve) : int =
    let
      val dp = pDeg (#p c)
      val dq = pDeg (#q c)
      val d = Int.max (dp, 2 * dq)
    in
      (d - 1) div 2
    end

  fun discQ (c : Rational.t curve) : Rational.t =
    let
      val g = Int.max (0, genus c)
      val dTarget = 2 * g + 2
      val pPoly = RatPoly.fromCoeffs (#p c)
      val qPoly = RatPoly.fromCoeffs (#q c)
      val fPoly = RatPoly.add (RatPoly.scale (Rational.fromInt 4, pPoly), RatPoly.mul (qPoly, qPoly))
      val df = RatPoly.degree fPoly
      val scalePow = Rational.pow (Rational.fromInt 2, ~(4 * (g + 1)))
    in
      if df = dTarget then
        Rational.* (scalePow, RatPoly.disc fPoly)
      else if df = dTarget - 1 then
        let
          val lc = RatPoly.lead fPoly
        in
          Rational.* (scalePow, Rational.* (Rational.* (lc, lc), RatPoly.disc fPoly))
        end
      else
        Rational.zero
    end

  fun powFieldInf (ctx : 'a RingCtx.field_ctx) (x : 'a, e : IntInf.int) : 'a =
    let
      val r = #ring ctx
      fun go (base : 'a, k : IntInf.int, acc : 'a) : 'a =
        if IntInf.<= (k, zeroI) then acc
        else
          let
            val (q, rem) = IntInf.quotRem (k, twoI)
            val acc' = if rem <> zeroI then #mul r (acc, base) else acc
          in
            if q = zeroI then acc' else go (#mul r (base, base), q, acc')
          end
    in
      go (x, e, #one r)
    end

  fun parseFfDeg (name : string) : int option =
    if name = "Fp" then SOME 1
    else if String.isPrefix "F_{" name then
      let
        val n = String.size name
        fun findCaret i =
          if i >= n then NONE
          else if String.sub (name, i) = #"^" then SOME i
          else findCaret (i + 1)
      in
        case findCaret 3 of
          NONE => NONE
        | SOME idx =>
            if n > idx + 2 andalso String.sub (name, n - 1) = #"}" then
              ((Int.fromString (String.substring (name, idx + 1, n - idx - 2)))
               handle Overflow => NONE)
            else NONE
      end
    else NONE

  fun isSquareField (ctx : 'a RingCtx.field_ctx) (x : 'a) : bool =
    let
      val r = #ring ctx
    in
      if #isZero r x then true
      else if #name r = "Q" then
        (case Rational.fromString (#toString r x) of
           SOME q =>
             Option.isSome (MathBits.isSquare (Rational.num q)) andalso
             Option.isSome (MathBits.isSquare (Rational.den q))
         | NONE => true)
      else
        let
          val ch = #characteristic r
        in
          if IntInf.> (ch, twoI) then
            case parseFfDeg (#name r) of
              SOME deg =>
                if deg >= 1 andalso deg <= 1024 then
                  let
                    val qOrd = powInf (ch, deg)
                    val exp = IntInf.quot (IntInf.- (qOrd, oneI), twoI)
                  in
                    #equal r (powFieldInf ctx (x, exp), #one r)
                  end
                else true
            | NONE =>
                (case IntInf.fromString (#toString r x) of
                   SOME v =>
                     if #equal r (#fromInt r v, x) then legendre (v, ch) = 1
                     else true
                 | NONE => true)
          else true
        end
    end

  fun isOnCurveCtx (ctx : 'a RingCtx.field_ctx) (c : 'a curve, pt : 'a point) : bool =
    let
      val r = #ring ctx
      val g = Int.max (0, genus c)
      val pTop = pCoeff ctx (#p c, 2 * g + 2)
      val qTop = pCoeff ctx (#q c, g + 1)
      val four = #fromInt r fourI
      val discInf = #add r (#mul r (four, pTop), #mul r (qTop, qTop))
      fun hasSplitInf () : bool =
        if #characteristic r = twoI then
          if #isZero r qTop then false
          else
            case parseFfDeg (#name r) of
              SOME deg =>
                if deg >= 1 andalso deg <= 1024 then
                  let
                    val rhs = #divF ctx (pTop, #mul r (qTop, qTop))
                    fun traceLoop (j : int, cur : 'a, acc : 'a) : 'a =
                      if j >= deg then acc
                      else traceLoop (j + 1, #mul r (cur, cur), #add r (acc, cur))
                  in
                    #isZero r (traceLoop (0, rhs, #zero r))
                  end
                else true
            | NONE => true
        else
          not (#isZero r discInf) andalso isSquareField ctx discInf
      val isRamifiedInf =
        if #characteristic r = twoI then #isZero r qTop
        else #isZero r discInf
    in
      case pt of
        InfPlus => if isRamifiedInf then true else hasSplitInf ()
      | InfMinus => if isRamifiedInf then false else hasSplitInf ()
      | Affine (x, y) =>
          let
            val px = PolyCtx.eval r (#p c, x)
            val qx = PolyCtx.eval r (#q c, x)
            val lhs = #add r (#mul r (y, y), #mul r (qx, y))
          in
            #equal r (lhs, px)
          end
    end

  fun ordinateQ (c : Rational.t curve, x : Rational.t) : Rational.t list =
    let
      val pPoly = RatPoly.fromCoeffs (#p c)
      val qPoly = RatPoly.fromCoeffs (#q c)
      val px = RatPoly.eval (pPoly, x)
      val qx = RatPoly.eval (qPoly, x)
      val disc = Rational.+ (Rational.* (qx, qx), Rational.* (Rational.fromInt 4, px))
      val half = Rational.make (oneI, twoI)
    in
      case Rational.sign disc of
        ~1 => []
      | 0 => [Rational.* (Rational.~ qx, half)]
      | _ =>
          (case (MathBits.isSquare (Rational.num disc), MathBits.isSquare (Rational.den disc)) of
             (SOME sn, SOME sd) =>
               let
                 val s = Rational.make (sn, sd)
                 val y1 = Rational.* (Rational.+ (Rational.~ qx, s), half)
                 val y2 = Rational.* (Rational.- (Rational.~ qx, s), half)
               in
                 if Rational.<= (y1, y2) then [y1, y2] else [y2, y1]
               end
           | _ => [])
    end

  fun changeCurveCtx (ctx : 'a RingCtx.field_ctx) (c : 'a curve, ch : 'a change) : 'a curve =
    let
      val r = #ring ctx
      val det = #sub r (#mul r (#m00 ch, #m11 ch), #mul r (#m01 ch, #m10 ch))
    in
      if #isZero r det orelse #isZero r (#e ch) then
        MathError.raiseError (MathError.Singular, "Hyperell.changeCurveCtx",
          "coordinate change must be invertible")
      else
        let
          val g = Int.max (0, genus c)
          val g1 = g + 1
          val d = 2 * g1
          val a = #m00 ch and b = #m01 ch and c0 = #m10 ch and d0 = #m11 ch
          val e = #e ch
          val invE = #inv ctx e
          val invE2 = #mul r (invE, invE)
          val two = #fromInt r twoI
          val qTilde = pSubstHomog ctx (#q c, g1, a, b, c0, d0)
          val pTilde = pSubstHomog ctx (#p c, d, a, b, c0, d0)
          val hPoly = PolyCtx.normalize r (#h ch)
          val qNum = PolyCtx.add r (pScale ctx (two, hPoly), qTilde)
          val qNew = pScale ctx (invE, qNum)
          val h2 = PolyCtx.mul r (hPoly, hPoly)
          val qh = PolyCtx.mul r (qTilde, hPoly)
          val pNum = PolyCtx.sub r (pTilde, PolyCtx.add r (h2, qh))
          val pNew = pScale ctx (invE2, pNum)
        in
          {p = pNew, q = qNew}
        end
    end

  fun inferG1FromH (h : 'a PolyCtx.poly) : int =
    Int.max (3, pDeg h)

  fun changeInvertCtx (ctx : 'a RingCtx.field_ctx) (ch : 'a change) : 'a change =
    let
      val r = #ring ctx
      val det = #sub r (#mul r (#m00 ch, #m11 ch), #mul r (#m01 ch, #m10 ch))
    in
      if #isZero r det orelse #isZero r (#e ch) then
        MathError.raiseError (MathError.Singular, "Hyperell.changeInvertCtx",
          "coordinate change must be invertible")
      else
        let
          val invDet = #inv ctx det
          val a' = #mul r (invDet, #m11 ch)
          val b' = #mul r (invDet, #neg r (#m01 ch))
          val c' = #mul r (invDet, #neg r (#m10 ch))
          val d' = #mul r (invDet, #m00 ch)
          val invE = #inv ctx (#e ch)
          val g1 = inferG1FromH (#h ch)
          val hSubst = pSubstHomog ctx (#h ch, g1, a', b', c', d')
          val h' = pScale ctx (#neg r invE, hSubst)
        in
          {m00 = a', m01 = b', m10 = c', m11 = d', e = invE, h = h'}
        end
    end

  fun changeComposeForG (ctx : 'a RingCtx.field_ctx, g1 : int, c1 : 'a change, c2 : 'a change) : 'a change =
    let
      val r = #ring ctx
      val a12 = #add r (#mul r (#m00 c1, #m00 c2), #mul r (#m01 c1, #m10 c2))
      val b12 = #add r (#mul r (#m00 c1, #m01 c2), #mul r (#m01 c1, #m11 c2))
      val c12 = #add r (#mul r (#m10 c1, #m00 c2), #mul r (#m11 c1, #m10 c2))
      val d12 = #add r (#mul r (#m10 c1, #m01 c2), #mul r (#m11 c1, #m11 c2))
      val e12 = #mul r (#e c1, #e c2)
      val h1Sub = pSubstHomog ctx (#h c1, g1, #m00 c2, #m01 c2, #m10 c2, #m11 c2)
      val h12 = PolyCtx.add r (pScale ctx (#e c1, #h c2), h1Sub)
    in
      {m00 = a12, m01 = b12, m10 = c12, m11 = d12, e = e12, h = h12}
    end

  fun changeComposeCtx (ctx : 'a RingCtx.field_ctx) (c1 : 'a change, c2 : 'a change) : 'a change =
    let
      val g1 = Int.max (inferG1FromH (#h c1), inferG1FromH (#h c2))
    in
      changeComposeForG (ctx, g1, c1, c2)
    end

  fun fieldSignIfOrdered (ctx : 'a RingCtx.field_ctx) (x : 'a) : int option =
    let
      val r = #ring ctx
    in
      if #isZero r x then SOME 0
      else if #name r = "Q" then
        (case Rational.fromString (#toString r x) of
           SOME q => SOME (Rational.sign q)
         | NONE => NONE)
      else NONE
    end

  fun changePointInvCtx (ctx : 'a RingCtx.field_ctx) (pt : 'a point, ch : 'a change) : 'a point =
    let
      val r = #ring ctx
      val g1 = inferG1FromH (#h ch)
      fun infPointFromSlope slope =
        case fieldSignIfOrdered ctx slope of
          SOME ~1 => InfMinus
        | _ => InfPlus
    in
      case pt of
        InfPlus =>
          if #isZero r (#m10 ch) then
            let
              val scale = #divF ctx (#e ch, powField ctx (#m00 ch, g1))
            in
              case fieldSignIfOrdered ctx scale of
                SOME ~1 => InfMinus
              | _ => InfPlus
            end
          else
            let
              val bigX = #divF ctx (#m00 ch, #m10 ch)
              val hTop = pCoeff ctx (#h ch, g1)
              val bigY = #divF ctx (hTop, powField ctx (#m10 ch, g1))
            in
              Affine (bigX, bigY)
            end
      | InfMinus =>
          if #isZero r (#m10 ch) then
            let
              val scale = #divF ctx (#e ch, powField ctx (#m00 ch, g1))
            in
              case fieldSignIfOrdered ctx scale of
                SOME ~1 => InfPlus
              | _ => InfMinus
            end
          else
            let
              val bigX = #divF ctx (#m00 ch, #m10 ch)
              val hTop = pCoeff ctx (#h ch, g1)
              val bigY = #divF ctx (hTop, powField ctx (#m10 ch, g1))
            in
              Affine (bigX, bigY)
            end
      | Affine (x, y) =>
          let
            val denom = #add r (#mul r (#m10 ch, x), #m11 ch)
          in
            if #isZero r denom then
              let
                val numX = #add r (#mul r (#m00 ch, x), #m01 ch)
                val hx = PolyCtx.eval r (#h ch, x)
                val numY = #add r (#mul r (#e ch, y), hx)
                val slope = #divF ctx (numY, powField ctx (numX, g1))
              in
                infPointFromSlope slope
              end
            else
              let
                val numX = #add r (#mul r (#m00 ch, x), #m01 ch)
                val bigX = #divF ctx (numX, denom)
                val hx = PolyCtx.eval r (#h ch, x)
                val numY = #add r (#mul r (#e ch, y), hx)
                val denomPow = powField ctx (denom, g1)
                val bigY = #divF ctx (numY, denomPow)
              in
                Affine (bigX, bigY)
              end
          end
    end

  fun changePointCtx (ctx : 'a RingCtx.field_ctx) (pt : 'a point, ch : 'a change) : 'a point =
    changePointInvCtx ctx (pt, changeInvertCtx ctx ch)

  (* ---- Rational / Integer Polynomial Conversions ---- *)

  fun ratCurveToF (c : Rational.t curve) : RatPoly.t =
    let
      val pPoly = RatPoly.fromCoeffs (#p c)
      val qPoly = RatPoly.fromCoeffs (#q c)
    in
      RatPoly.add (RatPoly.scale (Rational.fromInt 4, pPoly), RatPoly.mul (qPoly, qPoly))
    end

  fun ratPolyToVec (p : RatPoly.t) : Rational.t vector =
    RatPoly.toCoeffs p

  fun vecToRatPoly (v : Rational.t vector) : RatPoly.t =
    RatPoly.fromCoeffs v

  fun ratVecAdd (a : Rational.t vector, b : Rational.t vector) : Rational.t vector =
    RatPoly.toCoeffs (RatPoly.add (RatPoly.fromCoeffs a, RatPoly.fromCoeffs b))

  fun ratVecSub (a : Rational.t vector, b : Rational.t vector) : Rational.t vector =
    RatPoly.toCoeffs (RatPoly.sub (RatPoly.fromCoeffs a, RatPoly.fromCoeffs b))

  fun ratVecMul (a : Rational.t vector, b : Rational.t vector) : Rational.t vector =
    RatPoly.toCoeffs (RatPoly.mul (RatPoly.fromCoeffs a, RatPoly.fromCoeffs b))

  fun clearRatCurve (c : Rational.t curve) : Rational.t curve * Rational.t change * IntPoly.t * IntPoly.t =
    let
      val pPoly = RatPoly.fromCoeffs (#p c)
      val qPoly = RatPoly.fromCoeffs (#q c)
      val (_, dp) = RatPoly.clearDenom pPoly
      val (_, dq) = RatPoly.clearDenom qPoly
      val e0 = Rational.lcm (dq, #1 (MathBits.sqrtInt dp) + oneI)
      (* Ensure e0*Q and e0^2*P are in Z[x] *)
      fun findE () =
        let
          val (_, dpp) = RatPoly.clearDenom pPoly
          val (_, dqq) = RatPoly.clearDenom qPoly
          val pf = FactorInt.factorInt dpp
          val oddFactor = List.foldl (fn ((pr, ex), acc) =>
            IntInf.* (acc, powInf (pr, (ex + 1) div 2))) oneI (#factors pf)
          val g = Rational.lcm (dqq, oddFactor)
        in
          g
        end
      val _ = e0
      val eInt = findE ()
      val eRat = Rational.fromIntInf eInt
      val invERat = Rational.inv eRat
      val ch : Rational.t change = {
        m00 = Rational.one, m01 = Rational.zero,
        m10 = Rational.zero, m11 = Rational.one,
        e = invERat,
        h = Vector.fromList []
      }
      val cInt = changeCurveCtx RingCtx.ratFieldCtx (c, ch)
      val (pZ, dpZ) = RatPoly.clearDenom (RatPoly.fromCoeffs (#p cInt))
      val (qZ, dqZ) = RatPoly.clearDenom (RatPoly.fromCoeffs (#q cInt))
      val _ = (dpZ, dqZ)
    in
      (cInt, ch, pZ, qZ)
    end

  (* ---- Igusa Invariants via Clebsch Transvectants ---- *)

  fun factInf (n : int) : IntInf.int =
    let
      fun go (k, acc) = if k <= 1 then acc else go (k - 1, IntInf.* (IntInf.fromInt k, acc))
    in
      go (n, oneI)
    end

  fun binomRat (n : int, k : int) : Rational.t =
    if k < 0 orelse k > n then Rational.zero
    else Rational.make (factInf n, IntInf.* (factInf k, factInf (n - k)))

  (* Compute k-th transvectant (g, h)_k of homogeneous binary forms of degrees m, n *)
  fun transvectantRat (g : Rational.t vector, m : int,
                       h : Rational.t vector, n : int, k : int) : Rational.t vector =
    let
      val degOut = m + n - 2 * k
      fun coeffAt (v, i) = if i >= 0 andalso i < Vector.length v then Vector.sub (v, i) else Rational.zero
      fun fallProd (start : int, cnt : int) : IntInf.int =
        let
          fun go (j, acc) = if j >= cnt then acc else go (j + 1, IntInf.* (acc, IntInf.fromInt (start - j)))
        in
          go (0, oneI)
        end
      val prefactor = Rational.make (IntInf.* (factInf (m - k), factInf (n - k)),
                                     IntInf.* (factInf m, factInf n))
      val outArr = Array.array (degOut + 1, Rational.zero)
      fun loopI i =
        if i > k then ()
        else
          let
            val sgn = if i mod 2 = 0 then Rational.one else Rational.fromInt ~1
            val bino = Rational.* (sgn, binomRat (k, i))
            fun loopA a =
              if a > m then ()
              else
                let
                  val ca = coeffAt (g, a)
                in
                  if Rational.isZero ca orelse a < k - i orelse (m - a) < i then loopA (a + 1)
                  else
                    let
                      val da = IntInf.* (fallProd (a, k - i), fallProd (m - a, i))
                      val termA = Rational.* (ca, Rational.fromIntInf da)
                      fun loopB b =
                        if b > n then ()
                        else
                          let
                            val cb = coeffAt (h, b)
                          in
                            if Rational.isZero cb orelse b < i orelse (n - b) < k - i then loopB (b + 1)
                            else
                              let
                                val db = IntInf.* (fallProd (b, i), fallProd (n - b, k - i))
                                val prod = Rational.* (bino, Rational.* (termA, Rational.* (cb, Rational.fromIntInf db)))
                                val idx = a + b - k
                              in
                                Array.update (outArr, idx, Rational.+ (Array.sub (outArr, idx), prod));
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
            loopI (i + 1)
          end
      val () = loopI 0
      val raw = Vector.tabulate (degOut + 1, fn idx => Rational.* (prefactor, Array.sub (outArr, idx)))
    in
      RatPoly.toCoeffs (RatPoly.fromCoeffs raw)
    end

  fun transvectantScalar (g : Rational.t vector, m : int,
                          h : Rational.t vector, n : int, k : int) : Rational.t =
    let
      val v = transvectantRat (g, m, h, n, k)
    in
      if Vector.length v = 0 then Rational.zero else Vector.sub (v, 0)
    end

  fun genus2Igusa (c : Rational.t curve) : igusa_invs =
    let
      val g = genus c
      val () =
        if g <> 2 then
          MathError.raiseError (MathError.Domain, "Hyperell.genus2Igusa",
            "curve must have genus 2")
        else ()
      val fVec = RatPoly.toCoeffs (ratCurveToF c)
      val bigA = transvectantScalar (fVec, 6, fVec, 6, 6)
      val yCov = transvectantRat (fVec, 6, fVec, 6, 4)
      val bigB = transvectantScalar (yCov, 4, yCov, 4, 4)
      val y2Cov = transvectantRat (yCov, 4, yCov, 4, 2)
      val bigC = transvectantScalar (yCov, 4, y2Cov, 4, 4)
      val j2 = Rational.* (Rational.fromInt ~15, bigA)
      val j4 = Rational.- (
        Rational.* (Rational.make (IntInf.fromInt 135, IntInf.fromInt 8), Rational.* (bigA, bigA)),
        Rational.* (Rational.make (IntInf.fromInt 1125, IntInf.fromInt 16), bigB))
      val j6 = Rational.- (
        Rational.- (
          Rational.* (Rational.make (IntInf.fromInt 135, IntInf.fromInt 16),
                      Rational.* (bigA, Rational.* (bigA, bigA))),
          Rational.* (Rational.make (IntInf.fromInt 3375, IntInf.fromInt 32),
                      Rational.* (bigA, bigB))),
        Rational.* (Rational.make (IntInf.fromInt 5625, IntInf.fromInt 16), bigC))
      val j8 = Rational.* (Rational.make (oneI, fourI),
                           Rational.- (Rational.* (j2, j6), Rational.* (j4, j4)))
      val j10 = discQ c
    in
      {j2 = j2, j4 = j4, j6 = j6, j8 = j8, j10 = j10}
    end

  (* ---- Stoll-Cremona Reduction ---- *)

  fun cBallToReal (z : ComplexBall.t) : real * real =
    (RealBall.toReal (ComplexBall.re z), RealBall.toReal (ComplexBall.im z))

  fun juliaPoint (f : RatPoly.t) : real * real =
    let
      val rootsMult = PolyFactor.rootsComplex 64 f
      val roots = List.foldl (fn ((z, m), acc) =>
        let
          val xy = cBallToReal z
          fun rep (k, a) = if k <= 0 then a else rep (k - 1, xy :: a)
        in
          rep (m, acc)
        end) [] rootsMult
      val n = List.length roots
      val degTarget = 6
    in
      if n = 0 then (0.0, 1.0)
      else
        let
          val sumRe = List.foldl (fn ((rx, _), s) => s + rx) 0.0 roots
          val xInit = sumRe / Real.fromInt n
          val spread = List.foldl (fn ((rx, ry), s) =>
            let val dx = rx - xInit in Real.max (s, Math.sqrt (dx * dx + ry * ry)) end) 0.0 roots
          val yInit = Real.max (0.5, spread)
          fun gradHess (x : real, y : real) =
            let
              fun step ((rx, ry), (gx, gy, hxx, hxy, hyy)) =
                let
                  val dx = x - rx
                  val dy = y - ry
                  val r2 = Real.max (1.0e~24, dx * dx + dy * dy)
                  val r4 = r2 * r2
                  val gx' = gx + 2.0 * dx / r2
                  val gy' = gy + 2.0 * dy / r2
                  val hxx' = hxx + 2.0 * (r2 - 2.0 * dx * dx) / r4
                  val hxy' = hxy - 4.0 * dx * dy / r4
                  val hyy' = hyy + 2.0 * (r2 - 2.0 * dy * dy) / r4
                in
                  (gx', gy', hxx', hxy', hyy')
                end
              val (gx0, gy0, hxx0, hxy0, hyy0) = List.foldl step (0.0, 0.0, 0.0, 0.0, 0.0) roots
              val nd = Real.fromInt degTarget
              val gy = gy0 - nd / y
              val hyy = hyy0 + nd / (y * y)
            in
              (gx0, gy, hxx0, hxy0, hyy)
            end
          fun obj (x : real, y : real) : real =
            let
              val s = List.foldl (fn ((rx, ry), a) =>
                let val dx = x - rx and dy = y - ry
                in a + Math.ln (Real.max (1.0e~24, dx * dx + dy * dy)) end) 0.0 roots
            in
              s - Real.fromInt degTarget * Math.ln (Real.max (1.0e~12, y))
            end
          fun iter (k, x, y) =
            if k >= 40 then (x, y)
            else
              let
                val (gx, gy, hxx, hxy, hyy) = gradHess (x, y)
                val gnorm = Math.sqrt (gx * gx + gy * gy)
              in
                if gnorm < 1.0e~10 then (x, y)
                else
                  let
                    val det = hxx * hyy - hxy * hxy
                    val (dx, dy) =
                      if det > 1.0e~14 andalso hxx > 0.0 then
                        (~(hyy * gx - hxy * gy) / det, ~(hxx * gy - hxy * gx) / det)
                      else
                        (~gx / (1.0 + gnorm), ~gy / (1.0 + gnorm))
                    val curObj = obj (x, y)
                    fun linesearch (alpha, tries) =
                      if tries >= 20 then (x, y)
                      else
                        let
                          val nx = x + alpha * dx
                          val ny = y + alpha * dy
                        in
                          if ny > 1.0e~12 andalso obj (nx, ny) <= curObj then (nx, ny)
                          else linesearch (0.5 * alpha, tries + 1)
                        end
                    val (nx, ny) = linesearch (1.0, 0)
                  in
                    if Real.abs (nx - x) + Real.abs (ny - y) < 1.0e~11 then (nx, ny)
                    else iter (k + 1, nx, ny)
                  end
              end
        in
          iter (0, xInit, yInit)
        end
    end

  fun red (c : Rational.t curve) : Rational.t curve * Rational.t change =
    let
      val g = genus c
      val fPoly = ratCurveToF c
      val (x0, y0) = if g = 2 then juliaPoint fPoly else (0.0, 1.0)
      (* Reduce z0 = x0 + i*y0 via SL2(Z) into fundamental domain:
         U maps z -> (u00*z + u01)/(u10*z + u11) *)
      fun gaussReduce (x : real, y : real,
                       u00 : IntInf.int, u01 : IntInf.int,
                       u10 : IntInf.int, u11 : IntInf.int, steps : int) =
        if steps >= 100 orelse not (Real.isFinite x) orelse not (Real.isFinite y) orelse y <= 0.0 then
          (u00, u01, u10, u11)
        else
          let
            val k = BigFloat.roundInt (BigFloat.fromRealExact x)
            val x1 = x - Real.fromLargeInt k
            (* T^-k = [[1, -k], [0, 1]] composed on left *)
            val v00 = IntInf.- (u00, IntInf.* (k, u10))
            val v01 = IntInf.- (u01, IntInf.* (k, u11))
            val n2 = x1 * x1 + y * y
          in
            if n2 >= 0.999999 then (v00, v01, u10, u11)
            else
              let
                val x2 = ~x1 / n2
                val y2 = y / n2
                (* S = [[0, -1], [1, 0]] composed on left *)
              in
                gaussReduce (x2, y2, IntInf.~ u10, IntInf.~ u11, v00, v01, steps + 1)
              end
          end
      val (u00, u01, u10, u11) = gaussReduce (x0, y0, oneI, zeroI, zeroI, oneI, 0)
      (* M = U^-1 (det U = 1) *)
      val m00 = Rational.fromIntInf u11
      val m01 = Rational.fromIntInf (IntInf.~ u01)
      val m10 = Rational.fromIntInf (IntInf.~ u10)
      val m11 = Rational.fromIntInf u00
      val chM : Rational.t change = {
        m00 = m00, m01 = m01, m10 = m10, m11 = m11,
        e = Rational.one, h = Vector.fromList []
      }
      val cM = changeCurveCtx RingCtx.ratFieldCtx (c, chM)
      (* Reduce Q(x) mod 2 via H(x) = -round(q_i / 2) *)
      val g1 = Int.max (0, g) + 1
      val qM = #q cM
      val hCoeffs = Vector.tabulate (g1 + 1, fn i =>
        let
          val qi = if i < Vector.length qM then Vector.sub (qM, i) else Rational.zero
          val k = Rational.round (Rational./ (qi, Rational.fromInt 2))
        in
          Rational.fromIntInf (IntInf.~ k)
        end)
      val hPoly = PolyCtx.normalize (#ring RingCtx.ratFieldCtx) hCoeffs
      val chH : Rational.t change = {
        m00 = Rational.one, m01 = Rational.zero,
        m10 = Rational.zero, m11 = Rational.one,
        e = Rational.one, h = hPoly
      }
      val chTotal = changeComposeForG (RingCtx.ratFieldCtx, g1, chM, chH)
      val cFinal = changeCurveCtx RingCtx.ratFieldCtx (c, chTotal)
    in
      (cFinal, chTotal)
    end

  (* ---- Local and Global Minimal Models (Liu / Stoll) ---- *)

  fun intPolyFromRat (v : Rational.t vector) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.map (fn q => Rational.num q) v)

  fun intCurveToRat (pZ : IntPoly.t, qZ : IntPoly.t) : Rational.t curve =
    {
      p = Vector.map Rational.fromIntInf (IntPoly.toCoeffs pZ),
      q = Vector.map Rational.fromIntInf (IntPoly.toCoeffs qZ)
    }

  (* Given integral curve (pZ, qZ) mod p^k, search H(x) for p = 2 or compute -Q/2 for odd p *)
  fun findYScale2 (pZ : IntPoly.t, qZ : IntPoly.t, g : int) : IntPoly.t option =
    let
      val g1 = g + 1
      val degMax = 2 * g1
      fun qAt i = IntPoly.coeff (qZ, i)
      fun pAt i = IntPoly.coeff (pZ, i)
      fun allQEven i =
        if i > g1 then true
        else if IntInf.rem (qAt i, twoI) <> zeroI then false
        else allQEven (i + 1)
      fun allPOddDegEven i =
        if i > degMax then true
        else if IntInf.rem (pAt i, twoI) <> zeroI then false
        else allPOddDegEven (i + 2)
    in
      if not (allQEven 0) orelse not (allPOddDegEven 1) then NONE
      else
        let
          (* H(x) = sum h_j x^j mod 2 where h_j = (p_{2j} mod 2) *)
          val hCoeffs = Vector.tabulate (g1 + 1, fn j =>
            if IntInf.rem (pAt (2 * j), twoI) <> zeroI then oneI else zeroI)
          val hZ = IntPoly.fromCoeffs hCoeffs
          val remP = IntPoly.sub (pZ, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qZ, hZ)))
          val cRem = IntPoly.content remP
        in
          if IntInf.rem (cRem, fourI) = zeroI then SOME hZ else NONE
        end
    end

  fun findYScaleOdd (pZ : IntPoly.t, qZ : IntPoly.t, p : IntInf.int, g : int) : IntPoly.t option =
    let
      val g1 = g + 1
      val inv2 = invModP ("minimalModel", twoI, p)
      val hCoeffs = Vector.tabulate (g1 + 1, fn i =>
        modPos (IntInf.* (IntInf.~ (IntPoly.coeff (qZ, i)), inv2), p))
      val hZ = IntPoly.fromCoeffs hCoeffs
      val qNew = IntPoly.add (qZ, IntPoly.scale (twoI, hZ))
      val pNew = IntPoly.sub (pZ, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qZ, hZ)))
      val p2 = IntInf.* (p, p)
    in
      if IntInf.rem (IntPoly.content qNew, p) = zeroI
         andalso IntInf.rem (IntPoly.content pNew, p2) = zeroI then
        SOME hZ
      else NONE
    end

  (* For p = 2, check if after x -> p*x' (already applied!) there exists H(x') mod 4 such that
     Q'(x') + 2*H(x') = 0 mod 4 and P'(x') - H(x')^2 - Q'(x')*H(x') = 0 mod 16 *)
  fun findK1M2For2 (pZ : IntPoly.t, qZ : IntPoly.t, g : int) : IntPoly.t option =
    let
      val g1 = g + 1
      fun qAt i = IntPoly.coeff (qZ, i)
      fun pAt i = IntPoly.coeff (pZ, i)
      val q0 = qAt 0 and q1 = qAt 1 and q2 = qAt 2 and q3 = qAt 3
      val p0 = pAt 0 and p1 = pAt 1 and p2 = pAt 2 and p3 = pAt 3
    in
      if IntInf.rem (q0, twoI) <> zeroI then NONE
      else
        let
          val h0Base = if IntInf.rem (IntInf.quot (q0, twoI), twoI) = zeroI then 0 else 1
          (* Search h0 in h0Base + 2*{0,1,2,3}, h1 in {0,1,2,3}, h2 in {0,1}, h3 = 0 *)
          fun tryH (t0, h1, h2) =
            if t0 >= 4 then NONE
            else if h1 >= 4 then tryH (t0 + 1, 0, 0)
            else if h2 >= 2 then tryH (t0, h1 + 1, 0)
            else
              let
                val h0 = IntInf.fromInt (h0Base + 2 * t0)
                val h1i = IntInf.fromInt h1
                val h2i = IntInf.fromInt h2
                val ok0 = IntInf.rem (IntInf.- (p0, IntInf.+ (IntInf.* (h0, h0), IntInf.* (q0, h0))), sixteenI) = zeroI
              in
                if not ok0 then tryH (t0 + 1, 0, 0)
                else
                  let
                    val r1 = IntInf.- (p1, IntInf.+ (IntInf.* (twoI, IntInf.* (h0, h1i)),
                                          IntInf.+ (IntInf.* (q0, h1i), IntInf.* (q1, h0))))
                    val ok1 = IntInf.rem (r1, eightI) = zeroI
                  in
                    if not ok1 then tryH (t0, h1 + 1, 0)
                    else
                      let
                        val r2 = IntInf.- (p2, IntInf.+ (IntInf.* (h1i, h1i),
                                              IntInf.+ (IntInf.* (twoI, IntInf.* (h0, h2i)),
                                              IntInf.+ (IntInf.* (q0, h2i),
                                              IntInf.+ (IntInf.* (q1, h1i), IntInf.* (q2, h0))))))
                        val ok2 = IntInf.rem (r2, fourI) = zeroI
                      in
                        if not ok2 then tryH (t0, h1, h2 + 1)
                        else
                          let
                            val r3 = IntInf.- (p3, IntInf.+ (IntInf.* (twoI, IntInf.* (h1i, h2i)),
                                                  IntInf.+ (IntInf.* (q1, h2i), IntInf.* (q2, h1i))))
                            val ok3 = IntInf.rem (r3, twoI) = zeroI
                          in
                            if ok3 then
                              let
                                val hZ = IntPoly.fromCoeffs (Vector.tabulate (g1 + 1, fn i =>
                                  if i = 0 then h0 else if i = 1 then h1i else if i = 2 then h2i else zeroI))
                                val qNew = IntPoly.add (qZ, IntPoly.scale (twoI, hZ))
                                val pNew = IntPoly.sub (pZ, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qZ, hZ)))
                                fun checkQ i =
                                  if i > g1 then true
                                  else IntInf.rem (IntPoly.coeff (qNew, i), fourI) = zeroI andalso checkQ (i + 1)
                                fun checkP i =
                                  if i > 2 * g1 then true
                                  else IntInf.rem (IntPoly.coeff (pNew, i), sixteenI) = zeroI andalso checkP (i + 1)
                              in
                                if checkQ 0 andalso checkP 0 then SOME hZ else tryH (t0, h1, h2 + 1)
                              end
                            else tryH (t0, h1, h2 + 1)
                          end
                      end
                  end
              end
        in
          tryH (0, 0, 0)
        end
    end

  fun findK1M2ForOdd (pZ : IntPoly.t, qZ : IntPoly.t, p : IntInf.int, g : int) : IntPoly.t option =
    let
      val g1 = g + 1
      val p2 = IntInf.* (p, p)
      val p4 = IntInf.* (p2, p2)
      val inv2 = invModP ("minimalModel", twoI, p2)
      val hCoeffs = Vector.tabulate (g1 + 1, fn i =>
        modPos (IntInf.* (IntInf.~ (IntPoly.coeff (qZ, i)), inv2), p2))
      val hZ = IntPoly.fromCoeffs hCoeffs
      val qNew = IntPoly.add (qZ, IntPoly.scale (twoI, hZ))
      val pNew = IntPoly.sub (pZ, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qZ, hZ)))
      fun checkQ i =
        if i > g1 then true
        else IntInf.rem (IntPoly.coeff (qNew, i), p2) = zeroI andalso checkQ (i + 1)
      fun checkP i =
        if i > 2 * g1 then true
        else IntInf.rem (IntPoly.coeff (pNew, i), p4) = zeroI andalso checkP (i + 1)
    in
      if checkQ 0 andalso checkP 0 then SOME hZ else NONE
    end

  (* Minimize integral model (pZ, qZ) locally at prime p *)
  fun minimizeIntegralAtPrime (cCur : Rational.t curve, chCur : Rational.t change,
                               p : IntInf.int) : Rational.t curve * Rational.t change =
    let
      val g = Int.max (0, genus cCur)
      val g1 = g + 1
      val d = 2 * g1
      val pRat = Rational.fromIntInf p
      val p2Rat = Rational.fromIntInf (IntInf.* (p, p))
      fun applyCh (cNow, chNow, stepCh) =
        (changeCurveCtx RingCtx.ratFieldCtx (cNow, stepCh),
         changeComposeForG (RingCtx.ratFieldCtx, g1, chNow, stepCh))
      fun toZ cNow =
        (intPolyFromRat (#p cNow), intPolyFromRat (#q cNow))
      (* Candidate projective points alpha in P^1(F_p) where bar(4P + Q^2) has high multiplicity *)
      fun candShifts (pZ : IntPoly.t, qZ : IntPoly.t) : (Rational.t * Rational.t * Rational.t * Rational.t) list =
        let
          val fZ = IntPoly.add (IntPoly.scale (fourI, pZ), IntPoly.mul (qZ, qZ))
          val pts =
            if p = twoI then
              [(Rational.one, Rational.zero, Rational.zero, Rational.one),
               (Rational.one, Rational.one, Rational.zero, Rational.one),
               (Rational.zero, Rational.one, Rational.one, Rational.zero)]
            else
              let
                val cContent = IntPoly.content fZ
                val pDivCont = cContent <> zeroI andalso IntInf.rem (cContent, p) = zeroI
                val (fUse, minMult) =
                  if pDivCont then
                    (IntPoly.fromCoeffs (Vector.map (fn x => IntInf.quot (x, p)) (IntPoly.toCoeffs fZ)), 3)
                  else (fZ, 4)
                val (cF, facs) = PolyCtx.factorModPrime (p, fUse)
                val _ = cF
                val finiteRoots = List.foldl (fn ((fac, mult), acc) =>
                  if IntPoly.degree fac = 1 andalso mult >= minMult then
                    let
                      val lc = IntPoly.coeff (fac, 1)
                      val c0 = IntPoly.coeff (fac, 0)
                      val rt = modPos (IntInf.* (IntInf.~ c0, invModP ("minimize", lc, p)), p)
                    in
                      (Rational.one, Rational.fromIntInf rt, Rational.zero, Rational.one) :: acc
                    end
                  else acc) [] facs
                val degFMod = IntPoly.degree (IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
                  modPos (IntPoly.coeff (fUse, i), p))))
                val infMult = if degFMod < 0 then d else d - degFMod
              in
                if infMult >= minMult then
                  (Rational.zero, Rational.one, Rational.one, Rational.zero) :: finiteRoots
                else finiteRoots
              end
        in
          pts
        end
      fun discValP (cv : Rational.t curve) : int =
        case valRat (discQ cv, p) of SOME v => v | NONE => 1000000000
      fun stepOnce (cNow : Rational.t curve, chNow : Rational.t change) =
        let
          val vBefore = discValP cNow
          val (pZ, qZ) = toZ cNow
          val yStepOpt = if p = twoI then findYScale2 (pZ, qZ, g) else findYScaleOdd (pZ, qZ, p, g)
        in
          case yStepOpt of
            SOME hZ =>
              let
                val hRat = Vector.map Rational.fromIntInf (IntPoly.toCoeffs hZ)
                val stepCh : Rational.t change = {
                  m00 = Rational.one, m01 = Rational.zero,
                  m10 = Rational.zero, m11 = Rational.one,
                  e = pRat, h = hRat
                }
                val (cNext, chNext) = applyCh (cNow, chNow, stepCh)
              in
                if discValP cNext < vBefore then stepOnce (cNext, chNext)
                else (cNow, chNow)
              end
          | NONE =>
              if g > 2 then (cNow, chNow)
              else
              let
                val shifts = candShifts (pZ, qZ)
                fun tryShifts [] = (cNow, chNow)
                  | tryShifts ((a, b, c0, d0) :: rest) =
                      let
                        (* Shift alpha -> 0, then scale x = p * x' *)
                        val shiftCh : Rational.t change = {
                          m00 = Rational.* (a, pRat), m01 = b,
                          m10 = Rational.* (c0, pRat), m11 = d0,
                          e = Rational.one, h = Vector.fromList []
                        }
                        val cShifted = changeCurveCtx RingCtx.ratFieldCtx (cNow, shiftCh)
                        val (pS, qS) = toZ cShifted
                        val hOpt = if p = twoI then findK1M2For2 (pS, qS, g) else findK1M2ForOdd (pS, qS, p, g)
                      in
                        case hOpt of
                          SOME hZ =>
                            let
                              val hRat = Vector.map Rational.fromIntInf (IntPoly.toCoeffs hZ)
                              val yCh : Rational.t change = {
                                m00 = Rational.one, m01 = Rational.zero,
                                m10 = Rational.zero, m11 = Rational.one,
                                e = p2Rat, h = hRat
                              }
                              val totalStep = changeComposeForG (RingCtx.ratFieldCtx, g1, shiftCh, yCh)
                              val (cNext, chNext) = applyCh (cNow, chNow, totalStep)
                            in
                              if discValP cNext < vBefore then stepOnce (cNext, chNext)
                              else tryShifts rest
                            end
                        | NONE => tryShifts rest
                      end
              in
                tryShifts shifts
              end
        end
    in
      stepOnce (cCur, chCur)
    end

  fun minimalModel (c : Rational.t curve) : Rational.t curve * Rational.t change =
    let
      val (c0, ch0, _, _) = clearRatCurve c
      val g = Int.max (0, genus c0)
      val disc0 = Rational.num (discQ c0)
      val () =
        if disc0 = zeroI then
          MathError.raiseError (MathError.Singular, "Hyperell.minimalModel", "curve is singular")
        else ()
      val minDrop = if g = 1 then 6 else 10
      val fac = FactorInt.factorInt disc0
      val primes = List.map #1 (List.filter (fn (_, e) => e >= minDrop) (#factors fac))
      val (cMin, chMin) = List.foldl (fn (p, (cAcc, chAcc)) =>
        minimizeIntegralAtPrime (cAcc, chAcc, p)) (c0, ch0) primes
      val (cRed, chRed) = red cMin
      val chTotal = changeComposeForG (RingCtx.ratFieldCtx, g + 1, chMin, chRed)
    in
      (cRed, chTotal)
    end

  fun minimalDisc (c : Rational.t curve) : IntInf.int =
    Rational.num (discQ (#1 (minimalModel c)))

  fun localMinimalAtP (c : Rational.t curve, p : IntInf.int) : Rational.t curve * Rational.t change =
    let
      (* Clear p-denominators first *)
      val pPoly = RatPoly.fromCoeffs (#p c)
      val qPoly = RatPoly.fromCoeffs (#q c)
      val (_, dp) = RatPoly.clearDenom pPoly
      val (_, dq) = RatPoly.clearDenom qPoly
      val vp = case MathBits.valuation (dp, p) of SOME (v, _) => v | NONE => 0
      val vq = case MathBits.valuation (dq, p) of SOME (v, _) => v | NONE => 0
      val kE = Int.max (vq, (vp + 1) div 2)
      val eRat = Rational.fromIntInf (powInf (p, kE))
      val ch0 : Rational.t change = {
        m00 = Rational.one, m01 = Rational.zero,
        m10 = Rational.zero, m11 = Rational.one,
        e = Rational.inv eRat, h = Vector.fromList []
      }
      val c0 = changeCurveCtx RingCtx.ratFieldCtx (c, ch0)
      (* Also clear non-p denominators so minimizeIntegralAtPrime can work with Z[x] *)
      val (cInt, chInt, _, _) = clearRatCurve c0
      val chInit = changeComposeForG (RingCtx.ratFieldCtx, Int.max (0, genus c0) + 1, ch0, chInt)
    in
      minimizeIntegralAtPrime (cInt, chInit, p)
    end

  fun extremalModels (c : Rational.t curve, p : IntInf.int) : (Rational.t curve * Rational.t change) list =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Hyperell.extremalModels", "modulus must be prime")
    else
      let
        val disc0 = discQ c
        val () =
          if Rational.isZero disc0 then
            MathError.raiseError (MathError.Singular, "Hyperell.extremalModels", "curve is singular")
          else ()
        val (cBase, chBase) = localMinimalAtP (c, p)
        val g = Int.max (0, genus cBase)
        val g1 = g + 1
        val d = 2 * g1
        val pRat = Rational.fromIntInf p
        val p2Rat = Rational.fromIntInf (IntInf.* (p, p))
        val p3Rat = Rational.fromIntInf (IntInf.* (p, IntInf.* (p, p)))
        val targetVp = Option.valOf (valRat (discQ cBase, p))
        fun isIntegralAtP (cv : Rational.t curve) : bool =
          let
            fun okVec v = Vector.foldl (fn (q, b) =>
              b andalso (case valRat (q, p) of NONE => true | SOME k => k >= 0)) true v
          in
            okVec (#p cv) andalso okVec (#q cv)
          end
        (* Normalize curve mod Z_p equivalence key via Igusa/coefficients or canonical F(x) *)
        fun curveKey (cv : Rational.t curve) : string =
          let
            fun vecStr v =
              String.concatWith "," (List.tabulate (Vector.length v, fn i =>
                Rational.toString (Vector.sub (v, i))))
          in
            vecStr (#p cv) ^ "|" ^ vecStr (#q cv)
          end
        fun modRootsGe3 (cv : Rational.t curve) : (Rational.t * Rational.t * Rational.t * Rational.t) list =
          let
            val pZ = intPolyFromRat (#p cv)
            val qZ = intPolyFromRat (#q cv)
            val fZ = IntPoly.add (IntPoly.scale (fourI, pZ), IntPoly.mul (qZ, qZ))
          in
            if p = twoI then
              [(Rational.one, Rational.zero, Rational.zero, Rational.one),
               (Rational.one, Rational.one, Rational.zero, Rational.one),
               (Rational.zero, Rational.one, Rational.one, Rational.zero)]
            else
              let
                val cCont = IntPoly.content fZ
                val fUse =
                  if cCont <> zeroI andalso IntInf.rem (cCont, p) = zeroI then
                    IntPoly.fromCoeffs (Vector.map (fn x => IntInf.quot (x, p)) (IntPoly.toCoeffs fZ))
                  else fZ
                val (_, facs) = PolyCtx.factorModPrime (p, fUse)
                val fin = List.foldl (fn ((fac, mult), acc) =>
                  if IntPoly.degree fac = 1 andalso mult >= 3 then
                    let
                      val lc = IntPoly.coeff (fac, 1)
                      val c0 = IntPoly.coeff (fac, 0)
                      val rt = modPos (IntInf.* (IntInf.~ c0, invModP ("extremalModels", lc, p)), p)
                    in
                      (Rational.one, Rational.fromIntInf rt, Rational.zero, Rational.one) :: acc
                    end
                  else acc) [] facs
                val degF = IntPoly.degree (IntPoly.fromCoeffs (Vector.tabulate (d + 1, fn i =>
                  modPos (IntPoly.coeff (fUse, i), p))))
                val infMult = if degF < 0 then d else d - degF
              in
                if infMult >= 3 then (Rational.zero, Rational.one, Rational.one, Rational.zero) :: fin
                else fin
              end
          end
        (* Neighbor at distance 2: x -> (a*(p^2*x' + p*r) + b)/(c*(p^2*x' + p*r) + d) *)
        fun neighbors (cv : Rational.t curve, chv : Rational.t change) =
          let
            val roots = modRootsGe3 cv
            val pInt = if IntInf.< (p, IntInf.fromInt 200) then IntInf.toInt p else 0
            val rVals = if pInt > 0 then List.tabulate (pInt, fn i => Rational.fromInt i) else [Rational.zero]
          in
            List.foldl (fn ((a, b, c0, d0), acc) =>
              List.foldl (fn (rShift, acc2) =>
                let
                  val m00 = Rational.* (a, p2Rat)
                  val m01 = Rational.+ (b, Rational.* (a, Rational.* (pRat, rShift)))
                  val m10 = Rational.* (c0, p2Rat)
                  val m11 = Rational.+ (d0, Rational.* (c0, Rational.* (pRat, rShift)))
                  val shCh : Rational.t change = {
                    m00 = m00, m01 = m01, m10 = m10, m11 = m11,
                    e = Rational.one, h = Vector.fromList []
                  }
                  val cSh = changeCurveCtx RingCtx.ratFieldCtx (cv, shCh)
                  val pS = intPolyFromRat (#p cSh)
                  val qS = intPolyFromRat (#q cSh)
                  val hOpt =
                    if p = twoI then
                      let
                        val allEvenQ = Vector.foldl (fn (c, ok) =>
                          ok andalso IntInf.rem (c, twoI) = zeroI) true (IntPoly.toCoeffs qS)
                      in
                        if not allEvenQ then NONE
                        else
                          let
                            val bCoeffs = Vector.tabulate (g1 + 1, fn i =>
                              modPos (IntInf.~ (IntInf.quot (IntPoly.coeff (qS, i), twoI)), fourI))
                            val bZ = IntPoly.fromCoeffs bCoeffs
                            val remP = IntPoly.sub (pS, IntPoly.add (IntPoly.mul (bZ, bZ), IntPoly.mul (qS, bZ)))
                            val p64 = IntInf.fromInt 64
                          in
                            if IntInf.rem (IntPoly.content remP, sixteenI) <> zeroI then NONE
                            else
                              let
                                fun dCoeff k = IntInf.quot (IntPoly.coeff (remP, k), sixteenI)
                                val oddOk = List.all (fn i =>
                                  IntInf.rem (dCoeff (2 * i + 1), twoI) = zeroI)
                                  (List.tabulate (g1, fn i => i))
                              in
                                if not oddOk then NONE
                                else
                                  let
                                    val t0Coeffs = Vector.tabulate (g1 + 1, fn i =>
                                      modPos (dCoeff (2 * i), twoI))
                                    val t0Z = IntPoly.fromCoeffs t0Coeffs
                                    val hZ = IntPoly.add (bZ, IntPoly.scale (fourI, t0Z))
                                    val qNew = IntPoly.add (qS, IntPoly.scale (twoI, hZ))
                                    val pNew = IntPoly.sub (pS, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qS, hZ)))
                                  in
                                    if IntInf.rem (IntPoly.content qNew, eightI) = zeroI
                                       andalso IntInf.rem (IntPoly.content pNew, p64) = zeroI then
                                      SOME hZ
                                    else NONE
                                  end
                              end
                          end
                      end
                    else
                      let
                        val p3 = IntInf.* (p, IntInf.* (p, p))
                        val p6 = IntInf.* (p3, p3)
                        val inv2 = invModP ("extremalModels", twoI, p3)
                        val hCoeffs = Vector.tabulate (g1 + 1, fn i =>
                          modPos (IntInf.* (IntInf.~ (IntPoly.coeff (qS, i)), inv2), p3))
                        val hZ = IntPoly.fromCoeffs hCoeffs
                        val qNew = IntPoly.add (qS, IntPoly.scale (twoI, hZ))
                        val pNew = IntPoly.sub (pS, IntPoly.add (IntPoly.mul (hZ, hZ), IntPoly.mul (qS, hZ)))
                      in
                        if IntInf.rem (IntPoly.content qNew, p3) = zeroI
                           andalso IntInf.rem (IntPoly.content pNew, p6) = zeroI then
                          SOME hZ
                        else NONE
                      end
                in
                  case hOpt of
                    NONE => acc2
                  | SOME hZ =>
                      let
                        val hRat = Vector.map Rational.fromIntInf (IntPoly.toCoeffs hZ)
                        val yCh : Rational.t change = {
                          m00 = Rational.one, m01 = Rational.zero,
                          m10 = Rational.zero, m11 = Rational.one,
                          e = p3Rat, h = hRat
                        }
                        val stepCh = changeComposeForG (RingCtx.ratFieldCtx, g1, shCh, yCh)
                        val cNext = changeCurveCtx RingCtx.ratFieldCtx (cv, stepCh)
                      in
                        if isIntegralAtP cNext andalso valRat (discQ cNext, p) = SOME targetVp then
                          (cNext, changeComposeForG (RingCtx.ratFieldCtx, g1, chv, stepCh)) :: acc2
                        else acc2
                      end
                end) acc rVals) [] roots
          end
        fun bfs (queue, seen, res) =
          case queue of
            [] => List.rev res
          | (cv, chv) :: rest =>
              if List.length res >= 16 then List.rev res
              else
                let
                  val nbrs = neighbors (cv, chv)
                  fun addNbr ((cn, chn), (qAcc, sAcc, rAcc)) =
                    let val k = curveKey cn in
                      if List.exists (fn s => s = k) sAcc then (qAcc, sAcc, rAcc)
                      else (qAcc @ [(cn, chn)], k :: sAcc, (cn, chn) :: rAcc)
                    end
                  val (q', s', r') = List.foldl addNbr (rest, seen, res) nbrs
                in
                  bfs (q', s', r')
                end
      in
        bfs ([(cBase, chBase)], [curveKey cBase], [(cBase, chBase)])
      end

  (* ---- Qing Liu's Genus-2 Local Reduction (`genus2Red`, PARI/GP algorithm) ---- *)

  fun kodairaOrder (k : string) : int =
    if String.isPrefix "I{" k then 1
    else if String.isPrefix "I*{" k then 2
    else if k = "II" then 3
    else if k = "III" then 4
    else if k = "IV" then 5
    else if k = "IV*" then 6
    else if k = "III*" then 7
    else if k = "II*" then 8
    else 9

  (* Local Tate algorithm at odd prime p for y^2 = a3*x^3 + a2*x^2 + a1*x + a0 (with p \nmid a3) *)
  fun tateCubicOdd (a3 : IntInf.int, a2 : IntInf.int, a1 : IntInf.int, a0 : IntInf.int,
                    p : IntInf.int) : {kodaira : string, condExp : int, isMult : bool, jVal : IntInf.int option} =
    let
      val wModel : Rational.t Ell.weierstrass = {
        a1 = Rational.zero,
        a2 = Rational.fromIntInf a2,
        a3 = Rational.zero,
        a4 = Rational.fromIntInf (IntInf.* (a1, a3)),
        a6 = Rational.fromIntInf (IntInf.* (a0, IntInf.* (a3, a3)))
      }
      val eObj = Ell.initQ {model = wModel, prec = 64}
      val lr = Ell.localRed (eObj, p)
      val kc = #kodairaCode lr
      val fp = #condExp lr
      val inv = Ell.invariantsCtx RingCtx.ratFieldCtx wModel
      val jRat = #j inv
      val jMod =
        case valRat (jRat, p) of
          NONE => SOME zeroI
        | SOME v =>
            if v < 0 then NONE
            else SOME (modPos (IntInf.* (Rational.num jRat, invModP ("tateCubicOdd", Rational.den jRat, p)), p))
      val isMult =
        String.size kc >= 2 andalso String.sub (kc, 0) = #"I"
        andalso Char.isDigit (String.sub (kc, 1)) andalso kc <> "I0"
    in
      {kodaira = kc, condExp = fp, isMult = isMult, jVal = jMod}
    end

  fun formatKodairaForNU (kc : string) : string =
    if kc = "I0" then "I{0}"
    else if String.isPrefix "I*" kc then
      let val nStr = String.extract (kc, 2, NONE) in "I*{" ^ nStr ^ "}" end
    else if String.isPrefix "I" kc andalso kc <> "II" andalso kc <> "III" andalso kc <> "IV"
            andalso kc <> "II*" andalso kc <> "III*" andalso kc <> "IV*" then
      let val nStr = String.extract (kc, 1, NONE) in "I{" ^ nStr ^ "}" end
    else kc

  fun fmtSignedInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun gcdIntPos (a : int, b : int) : int =
    let
      fun go (x, y) = if y = 0 then x else go (y, x mod y)
    in
      go (Int.abs a, Int.abs b)
    end

  fun liuSSQRed (a : int, b : int) : int * int =
    let val g = gcdIntPos (a, b)
    in if g > 1 then (a div g, b div g) else (a, b) end

  fun liuSSQDenom (a : int, b : int) : int =
    let val g = gcdIntPos (a, b)
    in if g = 1 then b else b div g end

  fun liuGetNR (d : int, a : int, b : int) : int * int =
    let
      val (aa, bb) = liuSSQRed (a, b)
      val c = d div gcdIntPos (d, bb)
      val n = bb * c
      val prod = aa * c
      val r = ((prod mod n) + n) mod n
    in
      (n, r)
    end

  fun liuGetNRQ (a : int, b : int, c : int, d : int) : int * int * int =
    let
      val (aa, bb) = liuSSQRed (a, b)
      val (cc, dd) = liuSSQRed (c, d)
      val g = gcdIntPos (bb, dd)
      val dg = dd div g
      val bg = bb div g
      val n = bb * dg
      val r = (((aa * dg) mod n) + n) mod n
      val q = (((cc * bg) mod n) + n) mod n
    in
      (n, r, q)
    end

  val liuVeryBig : int = 1048576

  fun liuValInt (x : IntInf.int, p : IntInf.int) : int =
    if x = zeroI then liuVeryBig
    else case valInt (x, p) of NONE => liuVeryBig | SOME v => v

  fun liuValRat (x : Rational.t, p : IntInf.int) : int =
    if Rational.isZero x then liuVeryBig
    else case valRat (x, p) of NONE => liuVeryBig | SOME v => v

  fun liuMin3 (a : int, b : int, c : int) : int =
    Int.min (a, Int.min (b, c))

  type liu_igusa = {
    j2 : Rational.t,
    i4 : Rational.t,
    j4 : Rational.t,
    j6 : Rational.t,
    j8 : Rational.t,
    j10 : Rational.t,
    i12 : Rational.t,
    a0 : IntInf.int,
    bigA2 : IntInf.int,
    bigA3 : IntInf.int,
    bigA5 : IntInf.int,
    bigB2 : IntInf.int
  }

  fun liuIgusaFromPolr (polr : IntPoly.t) : liu_igusa =
    let
      fun c k = IntPoly.coeff (polr, 6 - k)
      val a0 = c 0 and a1 = c 1 and a2 = c 2 and a3 = c 3
      val a4 = c 4 and a5 = c 5 and a6 = c 6
      fun ratOf x = Rational.fromIntInf x
      val r0 = ratOf a0 and r1 = ratOf a1 and r2 = ratOf a2 and r3 = ratOf a3
      val r4 = ratOf a4 and r5 = ratOf a5 and r6 = ratOf a6
      fun addR (x, y) = Rational.+ (x, y)
      fun subR (x, y) = Rational.- (x, y)
      fun mulR (x, y) = Rational.* (x, y)
      fun sqR x = Rational.* (x, x)
      fun powR (x, k) = Rational.pow (x, k)
      fun scR (k, x) = Rational.* (Rational.fromInt k, x)
      fun half2n (x, shift) = Rational.* (Rational.pow (Rational.fromInt 2, shift), x)
      val j2 = half2n (addR (subR (addR (mulR (scR (~120, r0), r6), mulR (scR (20, r1), r5)),
        mulR (scR (8, r2), r4)), scR (3, sqR r3)), ~2)
      val j4 = half2n (List.foldl addR Rational.zero [
        scR (240, addR (mulR (mulR (mulR (r0, r3), r4), r5), mulR (mulR (mulR (r1, r2), r3), r6))),
        scR (~400, addR (mulR (mulR (r0, r2), sqR r5), mulR (mulR (sqR r1, r4), r6))),
        scR (~64, addR (mulR (r0, powR (r4, 3)), mulR (powR (r2, 3), r6))),
        scR (16, addR (mulR (mulR (r1, r3), sqR r4), mulR (mulR (sqR r2, r3), r5))),
        mulR (mulR (scR (~672, r0), sqR r3), r6),
        mulR (scR (240, sqR r1), sqR r5),
        mulR (mulR (mulR (scR (~112, r1), r2), r4), r5),
        mulR (mulR (scR (~8, r1), sqR r3), r5),
        mulR (scR (16, sqR r2), sqR r4),
        mulR (mulR (scR (~16, r2), sqR r3), r4),
        scR (3, powR (r3, 4)),
        mulR (scR (2640, sqR r0), sqR r6),
        mulR (mulR (mulR (scR (~880, r0), r1), r5), r6),
        mulR (mulR (mulR (scR (1312, r0), r2), r4), r6)], ~7)
      val i4 = subR (sqR j2, scR (24, j4))
      val fVec = Vector.tabulate (7, fn i => Rational.fromIntInf (IntPoly.coeff (polr, i)))
      val bigA = transvectantScalar (fVec, 6, fVec, 6, 6)
      val yCov = transvectantRat (fVec, 6, fVec, 6, 4)
      val bigB = transvectantScalar (yCov, 4, yCov, 4, 4)
      val y2Cov = transvectantRat (yCov, 4, yCov, 4, 2)
      val bigC = transvectantScalar (yCov, 4, y2Cov, 4, 4)
      val j6 = subR (subR (
        mulR (Rational.make (IntInf.fromInt 135, IntInf.fromInt 16), powR (bigA, 3)),
        mulR (Rational.make (IntInf.fromInt 3375, IntInf.fromInt 32), mulR (bigA, bigB))),
        mulR (Rational.make (IntInf.fromInt 5625, IntInf.fromInt 16), bigC))
      val j42 = sqR j4
      val j22 = sqR j2
      val j2j6 = mulR (j2, j6)
      val j8 = half2n (subR (j2j6, j42), ~2)
      val i12 = half2n (
        subR (addR (mulR (j22, j42), scR (36, mulR (j2j6, j4))),
          addR (addR (scR (32, mulR (j42, j4)), mulR (j2j6, j22)), scR (108, sqR j6))), ~2)
      val polrRat = RatPoly.fromCoeffs fVec
      val discPolr =
        if a0 = zeroI then mulR (sqR r1, RatPoly.disc polrRat)
        else RatPoly.disc polrRat
      val j10 = half2n (discPolr, ~12)
      val bigA2 = IntInf.+ (IntInf.* (IntInf.fromInt ~5, IntInf.* (a1, a1)),
        IntInf.* (IntInf.fromInt 12, IntInf.* (a0, a2)))
      val bigA3 = IntInf.+ (IntInf.* (IntInf.fromInt 5, IntInf.* (a1, IntInf.* (a1, a1))),
        IntInf.* (IntInf.fromInt 9, IntInf.* (a0, IntInf.+ (
          IntInf.* (IntInf.fromInt ~2, IntInf.* (a1, a2)),
          IntInf.* (threeI, IntInf.* (a0, a3))))))
      val a02 = IntInf.* (a0, a0)
      val a03 = IntInf.* (a02, a0)
      val a12 = IntInf.* (a1, a1)
      val a13 = IntInf.* (a12, a1)
      val bigA5 = IntInf.+ (IntInf.* (a13, a12),
        IntInf.* (threeI, IntInf.* (a0,
          IntInf.+ (IntInf.- (IntInf.+ (
            IntInf.* (IntInf.fromInt ~2, IntInf.* (a13, a2)),
            IntInf.* (IntInf.fromInt 9, IntInf.* (a0, IntInf.* (a12, a3)))),
            IntInf.* (IntInf.fromInt 36, IntInf.* (a02, IntInf.* (a1, a4)))),
            IntInf.* (IntInf.fromInt 108, IntInf.* (a03, a5))))))
      val bigB2 = IntInf.+ (IntInf.- (IntInf.* (twoI, IntInf.* (a2, a2)),
        IntInf.* (IntInf.fromInt 5, IntInf.* (a1, a3))),
        IntInf.* (IntInf.fromInt 10, IntInf.* (a0, a4)))
    in
      {j2 = j2, i4 = i4, j4 = j4, j6 = j6, j8 = j8, j10 = j10, i12 = i12,
       a0 = a0, bigA2 = bigA2, bigA3 = bigA3, bigA5 = bigA5, bigB2 = bigB2}
    end

  type liu_stable = {
    eps : int,
    tt : int,
    valArr : int vector
  }

  fun liuStableReduction (ig : liu_igusa, p : IntInf.int) : liu_stable =
    let
      val v1 = liuValRat (#j2 ig, p)
      val v2 = liuValRat (#j4 ig, p)
      val v3 = liuValRat (#i4 ig, p)
      val v4 = liuValRat (#j6 ig, p)
      val v5 = liuValRat (#j8 ig, p)
      val v6 = liuValRat (#j10 ig, p)
      val v7 = liuValRat (#i12 ig, p)
      val (eps, v8) =
        if p = twoI then (4, v5)
        else if p = threeI then (3, v4)
        else (1, v1)
      val w1 = v1 * 60 and w2 = v2 * 30 and w3 = v3 * 30 and w4 = v4 * 20
      val w5 = v5 * 15 and w6 = v6 * 12 and w7 = v7 * 10
      val s = List.foldl Int.min w1 [w2, w3, w4, w5, w6, w7]
      val r1 = 3 * eps * v3
      val r3 = eps * v6 + v8
      val r2 = eps * v7
      val r4 = liuMin3 (r1, r2, r3)
      val tt =
        if s = w6 then 1
        else if s = w7 then 2
        else if s = w3 then
          if v2 = v3 orelse 2 * v4 = 3 * v3 then 3 else 4
        else if r3 = r4 then 5
        else if r2 = r4 then 6
        else 7
    in
      {eps = eps, tt = tt, valArr = Vector.fromList [0, v1, v2, v3, v4, v5, v6, v7, v8]}
    end

  fun liuRecip6 (h : IntPoly.t) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.tabulate (7, fn i => IntPoly.coeff (h, 6 - i)))

  fun liuGetLambda (h : IntPoly.t, p : IntInf.int) : int =
    if IntInf.rem (IntPoly.coeff (h, 3), p) <> zeroI then 3
    else if IntInf.rem (IntPoly.coeff (h, 4), p) <> zeroI then 2
    else if IntInf.rem (IntPoly.coeff (h, 5), p) <> zeroI then 1
    else if IntInf.rem (IntPoly.coeff (h, 6), p) <> zeroI then 0
    else ~1

  fun liuThetaJ (b : IntPoly.t, p : IntInf.int, j : int) : int =
    let
      fun go (i, best) =
        if i > 6 then best
        else
          let
            val v = liuValInt (IntPoly.coeff (b, 6 - i), p)
            val cand = v * (60 div (i - j))
          in
            go (i + 1, Int.min (best, cand))
          end
    in
      go (1 + j, liuVeryBig)
    end

  fun liuUnscaleDivpow (h : IntPoly.t, p : IntInf.int, e : int, divPow : int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.tabulate (7, fn k =>
      let
        val ck = IntPoly.coeff (h, k)
        val sh = e * (k - divPow)
      in
        if sh >= 0 then IntInf.* (ck, powInf (p, sh))
        else IntInf.quot (ck, powInf (p, ~sh))
      end))

  fun liuFpXRed (h : IntPoly.t, p : IntInf.int) : IntPoly.t =
    IntPoly.fromCoeffs (Vector.tabulate (Int.max (0, IntPoly.degree h + 1), fn i =>
      modPos (IntPoly.coeff (h, i), p)))

  fun liuFactMZ (hp : IntPoly.t, p : IntInf.int) : int * IntInf.int option =
    let
      val (_, facs) = PolyCtx.factorModPrime (p, hp)
      val maxord = List.foldl (fn ((_, m), best) => Int.max (best, m)) 0 facs
    in
      if maxord < 3 then (maxord, NONE)
      else
        case List.find (fn (fac, m) => m = maxord andalso IntPoly.degree fac = 1) facs of
          SOME (fac, _) =>
            let
              val lc = IntPoly.coeff (fac, 1)
              val c0 = IntPoly.coeff (fac, 0)
              val rt = modPos (IntInf.* (IntInf.~ c0, invModP ("liuFactMZ", lc, p)), p)
            in
              (maxord, SOME rt)
            end
        | NONE => (maxord, NONE)
    end

  fun liuIsSquarefreeModP (hp : IntPoly.t, p : IntInf.int) : bool =
    if IntPoly.degree hp <= 0 then true
    else
      let
        val (_, facs) = PolyCtx.factorModPrime (p, hp)
      in
        List.all (fn (_, m) => m = 1) facs
      end

  fun liuPolymini (hInit : IntPoly.t, p : IntInf.int)
        : {h : IntPoly.t, lambda : int, t60 : int, alpha : int, quad : int, beta : int} =
    let
      val cInit = IntPoly.content hInit
      val (vInit, _) =
        case MathBits.valuation (cInit, p) of SOME pair => pair | NONE => (0, oneI)
      val hStart0 =
        if vInit > 0 then
          let val pv = powInf (p, vInit)
          in IntPoly.fromCoeffs (Vector.map (fn x => IntInf.quot (x, pv)) (IntPoly.toCoeffs hInit)) end
        else hInit
      val alphaStart = vInit mod 2
      val lam0 = liuGetLambda (hStart0, p)
      val (hStart, lamStart) =
        if lam0 < 0 then
          let val hr = liuRecip6 hStart0 in (hr, liuGetLambda (hr, p)) end
        else (hStart0, lam0)

      fun outerLoop (hCur, alphaCur, lamCur, betaCur) =
        let
          fun innerLoop (h, alpha, lam, beta) =
            let
              val t60 = liuThetaJ (h, p, lam)
              val e = t60 div 60
              val (h1, alpha1, beta1, t60_1) =
                if e > 0 then
                  (liuUnscaleDivpow (h, p, e, 6 - lam), (alpha + lam * e) mod 2, beta + e, t60 - 60 * e)
                else (h, alpha, beta, t60)
              val hp = liuFpXRed (h1, p)
            in
              if t60_1 <> 0 then (h1, alpha1, lam, beta1, t60_1, hp, 0, true)
              else
                let val (maxord, racOpt) = liuFactMZ (hp, p) in
                  if maxord <= 2 then
                    if IntPoly.degree hp <= 3 then (h1, alpha1, lam, beta1, t60_1, hp, 0, true)
                    else (h1, alpha1, lam, beta1, t60_1, hp, 0, false)
                  else
                    case racOpt of
                      NONE => (h1, alpha1, lam, beta1, t60_1, hp, 1, false)
                    | SOME rac =>
                        let
                          val h2 = if rac <> zeroI then IntPoly.subst (h1, IntPoly.fromCoeffs (Vector.fromList [rac, oneI])) else h1
                          val lam2 = 6 - maxord
                        in
                          innerLoop (h2, alpha1, lam2, beta1)
                        end
                end
            end
          val (h1, alpha1, lam1, beta1, t60_1, hp1, quad1, keepGoing) =
            innerLoop (hCur, alphaCur, lamCur, betaCur)
        in
          if not keepGoing then
            {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
          else if lam1 <= 2 then
            if liuValInt (IntPoly.coeff (h1, 2), p) > 1 - alpha1
               andalso liuValInt (IntPoly.coeff (h1, 1), p) > 2 - alpha1
               andalso liuValInt (IntPoly.coeff (h1, 0), p) > 3 - alpha1 then
              let
                val hScaled = IntPoly.fromCoeffs (Vector.tabulate (7, fn k =>
                  let val c = IntPoly.coeff (h1, k)
                  in IntInf.* (c, powInf (p, k + alpha1)) end))
              in
                liuPolymini (hScaled, p)
              end
            else
              {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
          else if alpha1 = 0 then
            {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
          else if IntPoly.degree hp1 = 3 then
            if liuValInt (IntPoly.coeff (h1, 6), p) >= 3
               andalso liuValInt (IntPoly.coeff (h1, 5), p) >= 2 then
              let
                val hBack = IntPoly.fromCoeffs (Vector.tabulate (7, fn k =>
                  let val c = IntPoly.coeff (h1, k)
                  in if k <= 3 then IntInf.* (c, powInf (p, 3 - k))
                     else IntInf.quot (c, powInf (p, k - 3)) end))
              in
                {h = hBack, lambda = lam1, t60 = t60_1 + 60, alpha = 0, quad = quad1, beta = beta1 - 1}
              end
            else
              {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
          else if IntPoly.degree hp1 = 6 andalso t60_1 <> 0 then
            let
              val hpShift = IntPoly.fromCoeffs (Vector.tabulate (Int.max (0, IntPoly.degree hp1 - 2), fn i =>
                IntPoly.coeff (hp1, i + 3)))
              val (maxord, racOpt) = liuFactMZ (hpShift, p)
            in
              if maxord <= 2 then
                {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
              else
                case racOpt of
                  NONE => {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
                | SOME rac =>
                    let
                      val tPoly = IntPoly.subst (h1, IntPoly.fromCoeffs (Vector.fromList [rac, p]))
                      val (vt, _) = case MathBits.valuation (IntPoly.content tPoly, p) of
                                      SOME pr => pr | NONE => (0, oneI)
                    in
                      if vt < 3 then
                        {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
                      else
                        let
                          val p3 = powInf (p, 3)
                          val hNext = IntPoly.fromCoeffs (Vector.map (fn x => IntInf.quot (x, p3)) (IntPoly.toCoeffs tPoly))
                          val betaNext = beta1 + 1
                          val (_, facs) = PolyCtx.factorModPrime (p, liuFpXRed (hNext, p))
                          val m = List.foldl (fn ((_, mm), best) => Int.max (best, mm)) 0 facs
                        in
                          if m > 1 then
                            case List.find (fn (fac, mm) => mm = m andalso IntPoly.degree fac = 1) facs of
                              SOME (fac, _) =>
                                let
                                  val rt = modPos (IntInf.* (IntInf.~ (IntPoly.coeff (fac, 0)),
                                    invModP ("liuPolymini", IntPoly.coeff (fac, 1), p)), p)
                                  val hTr = IntPoly.subst (hNext, IntPoly.fromCoeffs (Vector.fromList [rt, oneI]))
                                  val t60Next = liuThetaJ (hTr, p, 3)
                                in
                                  if t60Next < 60 then
                                    {h = hTr, lambda = 3, t60 = t60Next, alpha = 0, quad = 0, beta = betaNext}
                                  else outerLoop (hTr, 0, 3, betaNext)
                                end
                            | NONE => outerLoop (hNext, 0, 3, betaNext)
                          else outerLoop (hNext, 0, 3, betaNext)
                        end
                    end
            end
          else
            {h = h1, lambda = lam1, t60 = t60_1, alpha = alpha1, quad = quad1, beta = beta1}
        end
    in
      outerLoop (hStart, alphaStart, lamStart, 0)
    end

  (* Z[i] and Z[i, sqrt(3)] arithmetic for p = 3 quadratic/quartic wild reduction *)
  type zi = IntInf.int * IntInf.int

  fun ziAdd ((a1, b1) : zi, (a2, b2) : zi) : zi = (IntInf.+ (a1, a2), IntInf.+ (b1, b2))
  fun ziSub ((a1, b1) : zi, (a2, b2) : zi) : zi = (IntInf.- (a1, a2), IntInf.- (b1, b2))
  fun ziNeg ((a, b) : zi) : zi = (IntInf.~ a, IntInf.~ b)
  fun ziMul ((a1, b1) : zi, (a2, b2) : zi) : zi =
    (IntInf.- (IntInf.* (a1, a2), IntInf.* (b1, b2)),
     IntInf.+ (IntInf.* (a1, b2), IntInf.* (b1, a2)))
  fun ziScale (k : IntInf.int, (a, b) : zi) : zi = (IntInf.* (k, a), IntInf.* (k, b))
  fun ziDivInt ((a, b) : zi, k : IntInf.int) : zi = (IntInf.quot (a, k), IntInf.quot (b, k))
  fun ziVal3 ((a, b) : zi) : int = Int.min (liuValInt (a, threeI), liuValInt (b, threeI))
  fun ziMod3 ((a, b) : zi) : zi = (modPos (a, threeI), modPos (b, threeI))
  fun ziPow3Mod ((a, b) : zi) : zi = (modPos (a, threeI), modPos (IntInf.~ b, threeI))
  fun ziDivMod3 (num : zi, den : zi) : zi =
    let
      val (u, v) = ziMod3 den
      val nrm = modPos (IntInf.+ (IntInf.* (u, u), IntInf.* (v, v)), threeI)
      val invN = invModP ("ziDivMod3", nrm, threeI)
      val q = ziMul (ziMod3 num, (modPos (IntInf.* (u, invN), threeI), modPos (IntInf.* (IntInf.~ v, invN), threeI)))
    in
      ziMod3 q
    end

  fun ziPolyTranslate (coeffs : zi vector, r : zi) : zi vector =
    let
      val n = Vector.length coeffs
      val arr = Array.tabulate (n, fn i => Vector.sub (coeffs, i))
      fun step i =
        if i >= n then ()
        else
          let
            fun inner j =
              if j < i then ()
              else (Array.update (arr, j, ziAdd (Array.sub (arr, j), ziMul (r, Array.sub (arr, j + 1))));
                    inner (j - 1))
          in
            inner (n - 2); step (i + 1)
          end
      val () = step 0
    in
      Vector.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun liuPolyminiZi (pol : IntPoly.t) : int * int * int =
    let
      val (v3, _) = case MathBits.valuation (IntPoly.content pol, threeI) of SOME pr => pr | NONE => (0, oneI)
      val alpha0 = v3 mod 2
      val polh0 = Vector.tabulate (7, fn i =>
        let val c = IntPoly.coeff (pol, i)
        in (if alpha0 = 1 then IntInf.quot (c, threeI) else c, zeroI) end)
      val c3 = #1 (Vector.sub (polh0, 3))
      val c6 = #1 (Vector.sub (polh0, 6))
      val rac0 : zi = (modPos (IntInf.* (c3, invModP ("polyminiZi", c6, threeI)), threeI), oneI)
      fun theta3Zi (v : zi vector) : int =
        liuMin3 (6 * ziVal3 (Vector.sub (v, 2)),
                 3 * ziVal3 (Vector.sub (v, 1)),
                 2 * ziVal3 (Vector.sub (v, 0)))
      fun loop (v, rac, alpha, beta) =
        let
          val vTr = ziPolyTranslate (v, rac)
          val t6 = theta3Zi vTr
          val e = t6 div 6
          val (v1, alpha1, t6_1, beta1) =
            if e > 0 then
              let
                val vs = Vector.tabulate (7, fn k =>
                  let val sh = e * (k - 3) and ck = Vector.sub (vTr, k)
                  in if sh >= 0 then ziScale (powInf (threeI, sh), ck)
                     else ziDivInt (ck, powInf (threeI, ~sh)) end)
              in
                (vs, (alpha + e) mod 2, t6 - 6 * e, beta + e)
              end
            else (vTr, alpha, t6, beta)
          val a4 = Vector.sub (v1, 2)
          val a5 = Vector.sub (v1, 1)
          val a6 = Vector.sub (v1, 0)
          val a3 = Vector.sub (v1, 3)
          val a2 = Vector.sub (v1, 4)
          val a1 = Vector.sub (v1, 5)
          val a0 = Vector.sub (v1, 6)
        in
          if t6_1 <> 0 orelse ziVal3 a4 = 0 orelse ziVal3 a5 = 0 then
            if alpha1 = 1 andalso ziVal3 a0 >= 3 andalso ziVal3 a1 >= 2 andalso ziVal3 a2 >= 1 then
              (t6_1 + 6, 0, beta1 - 1)
            else (t6_1, alpha1, beta1)
          else
            let val racNext = ziPow3Mod (ziDivMod3 (a6, ziNeg a3))
            in loop (v1, racNext, alpha1, beta1) end
        end
    in
      loop (polh0, rac0, alpha0, 0)
    end

  (* Elements of Z[i, Y] with Y^2 = 3 represented as (c0, c1) = c0 + c1*Y *)
  type zi2 = zi * zi
  fun zi2Add ((a0, a1) : zi2, (b0, b1) : zi2) : zi2 = (ziAdd (a0, b0), ziAdd (a1, b1))
  fun zi2Sub ((a0, a1) : zi2, (b0, b1) : zi2) : zi2 = (ziSub (a0, b0), ziSub (a1, b1))
  fun zi2Mul ((a0, a1) : zi2, (b0, b1) : zi2) : zi2 =
    (ziAdd (ziMul (a0, b0), ziScale (threeI, ziMul (a1, b1))),
     ziAdd (ziMul (a0, b1), ziMul (a1, b0)))
  fun zi2Val ((c0, c1) : zi2) : int = Int.min (2 * ziVal3 c0, 2 * ziVal3 c1 + 1)
  fun zi2MulPowY (x : zi2, e : int) : zi2 =
    if e = 0 then x
    else if e > 0 then
      let fun step (0, z) = z | step (k, (u, v)) = step (k - 1, (ziScale (threeI, v), u))
      in step (e, x) end
    else
      let fun step (0, z) = z | step (k, (u, v)) = step (k - 1, (v, ziDivInt (u, threeI)))
      in step (~e, x) end

  fun zi2PolyTranslate (coeffs : zi2 vector, r : zi) : zi2 vector =
    let
      val r2 : zi2 = (r, (zeroI, zeroI))
      val n = Vector.length coeffs
      val arr = Array.tabulate (n, fn i => Vector.sub (coeffs, i))
      fun step i =
        if i >= n then ()
        else
          let
            fun inner j =
              if j < i then ()
              else (Array.update (arr, j, zi2Add (Array.sub (arr, j), zi2Mul (r2, Array.sub (arr, j + 1))));
                    inner (j - 1))
          in
            inner (n - 2); step (i + 1)
          end
      val () = step 0
    in
      Vector.tabulate (n, fn i => Array.sub (arr, i))
    end

  fun liuPolyminiZi2 (pol : IntPoly.t) : int * int =
    let
      val polh0 = Vector.tabulate (7, fn k =>
        let
          val c = (IntPoly.coeff (pol, k), zeroI)
        in
          zi2MulPowY ((c, (zeroI, zeroI)), k - 6)
        end)
      fun theta3Zi2 (v : zi2 vector) : int =
        liuMin3 (6 * zi2Val (Vector.sub (v, 2)),
                 3 * zi2Val (Vector.sub (v, 1)),
                 2 * zi2Val (Vector.sub (v, 0)))
    in
      if zi2Val (Vector.sub (polh0, 4)) <= 0 orelse zi2Val (Vector.sub (polh0, 2)) <= 0 then (0, 0)
      else
        let
          val rac0 : zi =
            if zi2Val (zi2Sub (Vector.sub (polh0, 6), Vector.sub (polh0, 0))) > 0 then (zeroI, oneI)
            else (oneI, zeroI)
          fun loop (v, rac, alpha, beta) =
            let
              val vTr = zi2PolyTranslate (v, rac)
              val t6 = theta3Zi2 vTr
              val e = t6 div 6
              val (v1, alpha1, t6_1, beta1) =
                if e > 0 then
                  let
                    val vs = Vector.tabulate (7, fn k =>
                      zi2MulPowY (Vector.sub (vTr, k), e * (k - 3)))
                  in
                    (vs, (alpha + e) mod 2, t6 - 6 * e, beta + e)
                  end
                else (vTr, alpha, t6, beta)
              val a4 = Vector.sub (v1, 2)
              val a5 = Vector.sub (v1, 1)
              val a6 = Vector.sub (v1, 0)
              val a3 = Vector.sub (v1, 3)
              val a2 = Vector.sub (v1, 4)
              val a1 = Vector.sub (v1, 5)
              val a0 = Vector.sub (v1, 6)
            in
              if t6_1 <> 0 orelse zi2Val a4 = 0 orelse zi2Val a5 = 0 then
                if alpha1 = 1 then
                  if zi2Val a0 >= 3 andalso zi2Val a1 >= 2 andalso zi2Val a2 >= 1 then
                    (t6_1 + 6, beta1 - 1)
                  else (t6_1 + 6, beta1)
                else (t6_1, beta1)
              else
                let val racNext = ziPow3Mod (ziDivMod3 (#1 a6, ziNeg (#1 a3)))
                in loop (v1, racNext, alpha1, beta1) end
            end
        in
          loop (polh0, rac0, 0, 0)
        end
    end

  (* Hensel lifting helpers for p-adic discriminant pieces *)
  fun intPolyModVec (a : IntPoly.t, m : IntInf.int) : IntInf.int vector =
    let
      val d = IntPoly.degree a
      fun trim k =
        if k < 0 then Vector.fromList []
        else if modPos (IntPoly.coeff (a, k), m) = zeroI then trim (k - 1)
        else Vector.tabulate (k + 1, fn i => modPos (IntPoly.coeff (a, i), m))
    in
      trim d
    end

  fun polyVecMulMod (a : IntInf.int vector, b : IntInf.int vector, m : IntInf.int) : IntInf.int vector =
    let
      val la = Vector.length a and lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val res = Array.array (la + lb - 1, zeroI)
          fun loopI i =
            if i >= la then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun loopJ j =
                  if j >= lb then ()
                  else
                    (Array.update (res, i + j, modPos (IntInf.+ (Array.sub (res, i + j), IntInf.* (ai, Vector.sub (b, j))), m));
                     loopJ (j + 1))
              in
                loopJ 0; loopI (i + 1)
              end
          val () = loopI 0
        in
          intPolyModVec (IntPoly.fromCoeffs (Vector.tabulate (la + lb - 1, fn i => Array.sub (res, i))), m)
        end
    end

  fun polyVecAddMod (a : IntInf.int vector, b : IntInf.int vector, m : IntInf.int) : IntInf.int vector =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      intPolyModVec (IntPoly.fromCoeffs (Vector.tabulate (n, fn i =>
        let
          val va = if i < Vector.length a then Vector.sub (a, i) else zeroI
          val vb = if i < Vector.length b then Vector.sub (b, i) else zeroI
        in IntInf.+ (va, vb) end)), m)
    end

  fun polyVecSubMod (a : IntInf.int vector, b : IntInf.int vector, m : IntInf.int) : IntInf.int vector =
    let
      val n = Int.max (Vector.length a, Vector.length b)
    in
      intPolyModVec (IntPoly.fromCoeffs (Vector.tabulate (n, fn i =>
        let
          val va = if i < Vector.length a then Vector.sub (a, i) else zeroI
          val vb = if i < Vector.length b then Vector.sub (b, i) else zeroI
        in IntInf.- (va, vb) end)), m)
    end

  (* Division by a MONIC polynomial A modulo m *)
  fun polyVecDivRemMonicMod (f : IntInf.int vector, a : IntInf.int vector, m : IntInf.int)
        : IntInf.int vector * IntInf.int vector =
    let
      val df = Vector.length f - 1
      val da = Vector.length a - 1
    in
      if df < da then (Vector.fromList [], intPolyModVec (IntPoly.fromCoeffs f, m))
      else
        let
          val rem = Array.tabulate (df + 1, fn i => modPos (Vector.sub (f, i), m))
          val quo = Array.array (df - da + 1, zeroI)
          fun step k =
            if k < da then ()
            else
              let
                val c = modPos (Array.sub (rem, k), m)
                val () = Array.update (quo, k - da, c)
                val () =
                  if c <> zeroI then
                    let
                      fun subJ j =
                        if j > da then ()
                        else
                          let
                            val idx = k - da + j
                            val nv = modPos (IntInf.- (Array.sub (rem, idx), IntInf.* (c, Vector.sub (a, j))), m)
                          in
                            Array.update (rem, idx, nv); subJ (j + 1)
                          end
                    in subJ 0 end
                  else ()
              in step (k - 1) end
          val () = step df
          val qv = intPolyModVec (IntPoly.fromCoeffs (Vector.tabulate (df - da + 1, fn i => Array.sub (quo, i))), m)
          val rv = intPolyModVec (IntPoly.fromCoeffs (Vector.tabulate (da, fn i => Array.sub (rem, i))), m)
        in
          (qv, rv)
        end
    end

  (* Hensel lift H === A * B (mod p^prec) where A0 is monic, deg(A0) = dA, gcd(A0, B0) = 1 mod p *)
  fun henselLiftMonicFactor (hPoly : IntPoly.t, a0Vec : IntInf.int vector, b0Vec : IntInf.int vector,
                            p : IntInf.int, prec : int) : IntInf.int vector * IntInf.int vector =
    let
      val fpRing : IntInf.int RingCtx.ring_ctx = {
        name = "Fp",
        isCommutative = true,
        characteristic = p,
        zero = zeroI,
        one = oneI,
        neg = fn x => modPos (IntInf.~ x, p),
        add = fn (x, y) => modPos (IntInf.+ (x, y), p),
        sub = fn (x, y) => modPos (IntInf.- (x, y), p),
        mul = fn (x, y) => modPos (IntInf.* (x, y), p),
        fromInt = fn k => modPos (k, p),
        invOpt = fn x => if modPos (x, p) = zeroI then NONE else SOME (invModP ("hensel", x, p)),
        isZero = fn x => modPos (x, p) = zeroI,
        equal = fn (x, y) => modPos (IntInf.- (x, y), p) = zeroI,
        compare = IntInf.compare,
        toString = IntInf.toString
      }
      val fpCtx : IntInf.int RingCtx.field_ctx = {
        ring = fpRing,
        inv = fn x => invModP ("hensel", x, p),
        divF = fn (x, y) => modPos (IntInf.* (x, invModP ("hensel", y, p)), p),
        fromRational = fn q => modPos (IntInf.* (Rational.num q, invModP ("hensel", Rational.den q, p)), p)
      }
      val {g = gVec, u = sVec0, v = tVec0} = PolyCtx.gcdExt fpCtx (a0Vec, b0Vec)
      val invG = invModP ("hensel", Vector.sub (gVec, Vector.length gVec - 1), p)
      val sInit = Vector.map (fn x => modPos (IntInf.* (x, invG), p)) sVec0
      val tInit = Vector.map (fn x => modPos (IntInf.* (x, invG), p)) tVec0
      val hFull = IntPoly.toCoeffs hPoly
      fun liftStep (m : IntInf.int, aVec, bVec, sVec, tVec) =
        if IntInf.>= (m, powInf (p, prec)) then (aVec, bVec)
        else
          let
            val m2 = IntInf.* (m, m)
            val err = polyVecSubMod (intPolyModVec (hPoly, m2), polyVecMulMod (aVec, bVec, m2), m2)
            val (qT, rT) = polyVecDivRemMonicMod (polyVecMulMod (tVec, err, m2), aVec, m2)
            val aNext = polyVecAddMod (aVec, rT, m2)
            val bNext = polyVecAddMod (bVec, polyVecAddMod (polyVecMulMod (sVec, err, m2), polyVecMulMod (qT, bVec, m2), m2), m2)
            val bzErr = polyVecSubMod (polyVecAddMod (polyVecMulMod (sVec, aNext, m2), polyVecMulMod (tVec, bNext, m2), m2),
                                       Vector.fromList [oneI], m2)
            val (qB, tSub) = polyVecDivRemMonicMod (polyVecMulMod (tVec, bzErr, m2), aNext, m2)
            val tNext = polyVecSubMod (tVec, tSub, m2)
            val sNext = polyVecSubMod (sVec, polyVecAddMod (polyVecMulMod (sVec, bzErr, m2), polyVecMulMod (qB, bNext, m2), m2), m2)
            val _ = hFull
          in
            liftStep (m2, aNext, bNext, sNext, tNext)
          end
      val (aFin, bFin) = liftStep (p, intPolyModVec (IntPoly.fromCoeffs a0Vec, p),
                                      intPolyModVec (IntPoly.fromCoeffs b0Vec, p), sInit, tInit)
      val mTarget = powInf (p, prec)
    in
      (intPolyModVec (IntPoly.fromCoeffs aFin, mTarget),
       intPolyModVec (IntPoly.fromCoeffs bFin, mTarget))
    end

  fun discpartDeg3 (hPoly : IntPoly.t, p : IntInf.int, prec : int) : int =
    let
      val c3 = modPos (IntPoly.coeff (hPoly, 3), p)
      val invC3 = invModP ("discpart", c3, p)
      val a0Vec = Vector.tabulate (4, fn i =>
        if i = 3 then oneI
        else modPos (IntInf.* (IntPoly.coeff (hPoly, i), invC3), p))
      val b0Vec = Vector.fromList [c3]
      val (aFin, _) = henselLiftMonicFactor (hPoly, a0Vec, b0Vec, p, Int.max (2, prec + 2))
      val aRat = RatPoly.fromCoeffs (Vector.map Rational.fromIntInf aFin)
      val dRat = RatPoly.disc aRat
    in
      case valRat (dRat, p) of
        NONE => prec + 1
      | SOME v => v
    end

  (* Quad factor disc for lambda = 1, t60+alpha = 20, p = 3 *)
  fun discQuadFactorAt3 (polh : IntPoly.t, prec : int) : int =
    let
      val wp = Int.max (12, prec + 16)
      val pf = Padic.makeField threeI
      fun pRat n = Padic.fromInt (pf, n, wp)
      val b4 = pRat (IntPoly.coeff (polh, 2))
      val b5 = pRat (IntPoly.coeff (polh, 1))
      val b6 = pRat (IntPoly.coeff (polh, 0))
      val polList = List.tabulate (Int.max (1, IntPoly.degree polh + 1), fn i =>
        pRat (IntPoly.coeff (polh, i)))
      val r1Init = Padic.divF (pf, b5, b4)
      val r0Init = Padic.divF (pf, b6, b4)
      fun divRemQuad (poly : Padic.t list, r1 : Padic.t, r0 : Padic.t) =
        let
          val n = List.length poly
          val arr = Array.fromList poly
          val quo = Array.array (Int.max (0, n - 2), Padic.zero (pf, wp))
          fun step k =
            if k < 2 then ()
            else
              let
                val c = Array.sub (arr, k)
              in
                Array.update (quo, k - 2, c);
                Array.update (arr, k, Padic.zero (pf, wp));
                Array.update (arr, k - 1, Padic.sub (pf, Array.sub (arr, k - 1), Padic.mul (pf, c, r1)));
                Array.update (arr, k - 2, Padic.sub (pf, Array.sub (arr, k - 2), Padic.mul (pf, c, r0)));
                step (k - 1)
              end
          val () = step (n - 1)
          val rem1 = if n >= 2 then Array.sub (arr, 1) else Padic.zero (pf, wp)
          val rem0 = if n >= 1 then Array.sub (arr, 0) else Padic.zero (pf, wp)
        in
          (List.tabulate (Int.max (0, n - 2), fn i => Array.sub (quo, i)), rem1, rem0)
        end
      fun modQuadLin (qList : Padic.t list, r1 : Padic.t, r0 : Padic.t) =
        let val (_, q1, q0) = divRemQuad (qList, r1, r0)
        in (q1, q0) end
      fun newton (k, r1, r0) =
        if k >= wp then (r1, r0)
        else
          let
            val (qList, rem1, rem0) = divRemQuad (polList, r1, r0)
          in
            if (Padic.isZero rem1 orelse Padic.valuation rem1 >= prec + 4) andalso
               (Padic.isZero rem0 orelse Padic.valuation rem0 >= prec + 4) then
              (r1, r0)
            else
              let
                val (q1, q0) = modQuadLin (qList, r1, r0)
                (* -(Q*x) mod A = -(q1*(-r1*x - r0) + q0*x) = (q1*r1 - q0)*x + q1*r0 *)
                val j11 = Padic.sub (pf, Padic.mul (pf, q1, r1), q0)
                val j01 = Padic.mul (pf, q1, r0)
                val j10 = Padic.neg (pf, q1)
                val j00 = Padic.neg (pf, q0)
                val det = Padic.sub (pf, Padic.mul (pf, j11, j00), Padic.mul (pf, j10, j01))
              in
                if Padic.isZero det then (r1, r0)
                else
                  let
                    val d1 = Padic.divF (pf, Padic.sub (pf, Padic.mul (pf, j00, rem1), Padic.mul (pf, j10, rem0)), det)
                    val d0 = Padic.divF (pf, Padic.sub (pf, Padic.mul (pf, j11, rem0), Padic.mul (pf, j01, rem1)), det)
                  in
                    newton (k + 1, Padic.sub (pf, r1, d1), Padic.sub (pf, r0, d0))
                  end
              end
          end
      val (r1Fin, r0Fin) = newton (0, r1Init, r0Init)
      val discQ = Padic.sub (pf, Padic.mul (pf, r1Fin, r1Fin), Padic.mul (pf, pRat fourI, r0Fin))
    in
      if Padic.isZero discQ then prec - 1
      else Padic.valuation discQ - 1
    end

  fun liuGetMaxC (p : IntInf.int) : int =
    if p = twoI then 20
    else if p = threeI then 10
    else if p = IntInf.fromInt 5 then 9
    else 4

  fun liuGetRed (polh : IntPoly.t, p : IntInf.int, eps : int, v6 : int, v7 : int, v8 : int,
                 alpha : int, r : int) : {t : string, tnumX2 : int, f : int} =
    case r of
      0 =>
        let
          val hp = liuFpXRed (polh, p)
          val indice = if liuIsSquarefreeModP (hp, p) then 0 else v6 - v7 + (v8 div eps)
        in
          {t = "I{" ^ fmtSignedInt indice ^ "}", tnumX2 = 2, f = if indice = 0 then 1 else indice}
        end
    | 6 =>
        let
          val ph = if alpha = 0 then liuUnscaleDivpow (polh, p, 1, 3) else polh
          val hp = liuFpXRed (ph, p)
          val indice = if liuIsSquarefreeModP (hp, p) then 0 else v6 - v7 + (v8 div eps)
        in
          {t = "I*{" ^ fmtSignedInt indice ^ "}", tnumX2 = 3, f = indice + 5}
        end
    | 3 => {t = "III", tnumX2 = 6, f = 2}
    | 9 => {t = "III*", tnumX2 = 7, f = 8}
    | 2 => {t = "II", tnumX2 = 4, f = 1}
    | 8 => {t = "IV*", tnumX2 = 9, f = 7}
    | 4 => {t = "IV", tnumX2 = 8, f = 3}
    | 10 => {t = "II*", tnumX2 = 5, f = 9}
    | _ => MathError.raiseError (MathError.Domain, "Hyperell.genus2Red", "unexpected get_red type")

  fun liuTame1 (ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val v6 = Vector.sub (#valArr st, 6)
      val va0 = liuValInt (#a0 ig, p)
      val va5 = liuValInt (#bigA5 ig, p)
      val (n, r) =
        if #bigA5 ig <> zeroI andalso 20 * va0 + v6 > 6 * va5 then
          liuGetNR (liuSSQDenom (5 * v6 - 6 * va5, 40), v6 - 2 * va5, 20)
        else
          liuGetNR (liuSSQDenom (5 * va0 - v6, 10), 10 * va0 - v6, 30)
    in
      case n of
        1 => (0, "[I{0-0-0}]")
      | 2 => (if r = 0 then (4, "[I*{0-0-0}]") else (2, "[II]"))
      | 4 => (4, "[VI]")
      | _ => (4, "[VI]")
    end

  fun liuTame234Init (ig : liu_igusa, st : liu_stable, p : IntInf.int) : bool * int * int * int =
    let
      val v12 =
        case #tt st of
          2 => Vector.sub (#valArr st, 7)
        | 3 => 3 * Vector.sub (#valArr st, 3)
        | _ => 6 * Vector.sub (#valArr st, 1)
      val va0 = liuValInt (#a0 ig, p)
      val va5 = liuValInt (#bigA5 ig, p)
      val vb2 = liuValInt (#bigB2 ig, p)
    in
      if 9 * vb2 >= 6 * va0 + v12 andalso 36 * va5 >= 120 * va0 + 5 * v12 then
        let val (n, r, q) = liuGetNRQ (12 * va0 - v12, 36, 6 * va0 - v12, 12)
        in (true, n, q, r) end
      else if 120 * va0 + 5 * v12 > 36 * va5 andalso 60 * vb2 >= 12 * va5 + 5 * v12 then
        let
          val (q, n) = liuSSQRed (36 * va5 - 25 * v12, 240)
          val r = (((~2 * q) mod n) + n) mod n
        in
          (true, n, q, r)
        end
      else
        let val (n, r, q) = liuGetNRQ (v12 - 6 * vb2, 12, v12 - 9 * vb2, 12)
        in (false, n, q, r) end
    end

  fun liuTame2 (ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val (_, n, q, r) = liuTame234Init (ig, st, p)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val d = n * (6 * v6 - 5 * v7) div 6
    in
      case n of
        1 => (1, "[I{" ^ fmtSignedInt d ^ "-0-0}]")
      | 2 =>
          if r = 0 then (4, "[I*{" ^ fmtSignedInt (d div 2) ^ "-0-0}]")
          else if q = 0 then (2, "[II*{" ^ fmtSignedInt (d div 2) ^ "-0}]")
          else (3, "[II{" ^ fmtSignedInt (d div 2) ^ "-0}]")
      | 3 =>
          if r = 1 then (3, "[II{" ^ fmtSignedInt ((d - 2) div 3) ^ "}-IV]")
          else (3, "[II{" ^ fmtSignedInt ((d - 1) div 3) ^ "}-IV*]")
      | 4 =>
          if r = 1 then
            if q = 1 then (3, "[II{" ^ fmtSignedInt ((d - 2) div 4) ^ "}-III]")
            else (4, "[II*{" ^ fmtSignedInt ((d - 2) div 4) ^ "}-III*]")
          else
            if q = 1 then (4, "[II*{" ^ fmtSignedInt ((d - 2) div 4) ^ "}-III]")
            else (3, "[II{" ^ fmtSignedInt ((d - 2) div 4) ^ "}-III*]")
      | 6 =>
          if r = 2 then (4, "[II*-II*{" ^ fmtSignedInt ((d - 4) div 6) ^ "}]")
          else (4, "[II-II*{" ^ fmtSignedInt ((d - 2) div 6) ^ "}]")
      | _ => (4, "[II-II*{0}]")
    end

  fun liuTame3 (ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val (flc, n, _, r) = liuTame234Init (ig, st, p)
      val v3 = Vector.sub (#valArr st, 3)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val va5 = 2 * v6 - 5 * v3
      val d1 = Int.min (n * (v7 - 3 * v3), n * va5 div 4)
      val d2 = n * va5 div 2 - d1
    in
      case n of
        1 =>
          let val (da, db) = if d1 <= d2 then (d1, d2) else (d2, d1)
          in (2, "[I{" ^ fmtSignedInt da ^ "-" ^ fmtSignedInt db ^ "-0}]") end
      | 2 =>
          if r = 0 then (4, "[I*{" ^ fmtSignedInt (d1 div 2) ^ "-" ^ fmtSignedInt (d2 div 2) ^ "-0}]")
          else if flc then (3, "[2I{" ^ fmtSignedInt d1 ^ "}-0]")
          else (3, "[II{" ^ fmtSignedInt (d1 div 2) ^ "-" ^ fmtSignedInt (d2 div 2) ^ "}]")
      | _ => (4, "[III{" ^ fmtSignedInt (d1 div 2) ^ "}]")
    end

  fun liuTame4 (ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val (_, n, q, r) = liuTame234Init (ig, st, p)
      val v1 = Vector.sub (#valArr st, 1)
      val v2 = Vector.sub (#valArr st, 2)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val vl = v6 - 5 * v1
      val vn = v7 - 6 * v1
      val vm = v2 - 2 * v1
      val e1 = liuMin3 (2 * vl, 3 * vn, 6 * vm)
      val e2 = Int.min (6 * vl - e1, 12 * vn - 2 * e1)
      val e3 = 12 * vl - (2 * e1 + e2)
      val d1 = e1 * n div 6
      val d2 = e2 * n div 12
      val d3 = e3 * n div 12
    in
      case n of
        1 => (2, "[I{" ^ fmtSignedInt d1 ^ "-" ^ fmtSignedInt d2 ^ "-" ^ fmtSignedInt d3 ^ "}]")
      | 2 =>
          if r = 0 then
            (4, "[I*{" ^ fmtSignedInt (d1 div 2) ^ "-" ^ fmtSignedInt (d2 div 2) ^ "-" ^ fmtSignedInt (d3 div 2) ^ "}]")
          else
            let
              val f2 = if d1 = d2 orelse d1 = d3 then d1 else d2
              val f1 = d1 + d2 + d3 - 2 * f2
            in
              if q = 0 then (3, "[II*{" ^ fmtSignedInt (f1 div 2) ^ "-" ^ fmtSignedInt f2 ^ "}]")
              else (3, "[II{" ^ fmtSignedInt (f1 div 2) ^ "-" ^ fmtSignedInt f2 ^ "}]")
            end
      | 3 => (4, "[III{" ^ fmtSignedInt d1 ^ "}]")
      | _ => (4, "[III*{" ^ fmtSignedInt (d1 div 2) ^ "}]")
    end

  fun liuTame567Init (ig : liu_igusa, st : liu_stable, p : IntInf.int, dk : int, r1Lit : int) : int * int * int * int =
    if p = threeI then
      let
        val n = 1 + r1Lit div 6
        val d = n * dk div 36
      in
        (d, n, 0, ~1)
      end
    else
      let
        val v1 = Vector.sub (#valArr st, 1)
        val v8 = Vector.sub (#valArr st, 8)
        val (ndk, ddk) = liuSSQRed (dk, 12)
        val (d, n, r) =
          if v8 mod 2 = 0 then
            let
              val va0 = liuValInt (#a0 ig, p)
              val va2 = liuValInt (#bigA2 ig, p)
              val va3 = liuValInt (#bigA3 ig, p)
              val va5 = liuValInt (#bigA5 ig, p)
              val vb2 = liuValInt (#bigB2 ig, p)
              val u1 = 2 * va3 - 4 * va0 - v1
              val u2 = 6 * va5 - 20 * va0 - 5 * v1
              val u3 = 3 * vb2 - 2 * va0 - 2 * v1
              val u4 = 10 * vb2 - 2 * va5 - 5 * v1
              val (nn, rr) =
                if u3 >= 0 andalso u2 >= 0 andalso u1 >= 0 then
                  if u1 = 0 orelse u2 = 0 then liuGetNR (ddk, va0 + v1, 6)
                  else
                    let
                      val diff = IntInf.- (IntInf.* (#bigA2 ig, #bigA3 ig), IntInf.* (threeI, #bigA5 ig))
                      val v5 = liuValInt (diff, p)
                    in
                      liuGetNR (ddk, 12 * va0 + liuMin3 (dk, 6 * va3 - 9 * va2, 4 * v5 - 10 * va2), 24)
                    end
                else if u2 < 0 andalso u4 >= 0 then liuGetNR (ddk, 2 * va5 + v1, 8)
                else liuGetNR (ddk, vb2, 4)
            in
              ((nn div ddk) * ndk, nn, rr)
            end
          else
            (2 * ndk, 2 * ddk, ndk)
      in
        (d, n, ((d mod n) + n) mod n, r)
      end

  fun liuTame5 (ig : liu_igusa, st : liu_stable, p : IntInf.int, r1Lit : int) : int * string =
    let
      val v6 = Vector.sub (#valArr st, 6)
      val v8 = Vector.sub (#valArr st, 8)
      val dk = #eps st * v6 - 5 * v8
      val (d, n, dm, r0) = liuTame567Init (ig, st, p, dk, r1Lit)
    in
      if v8 mod 2 = 0 then
        case n of
          1 => (0, "[I{0}-I{0}-" ^ fmtSignedInt d ^ "]")
        | 2 =>
            if dm = 0 then (4, "[I*{0}-I*{0}-" ^ fmtSignedInt ((d - 2) div 2) ^ "]")
            else (2, "[I{0}-I*{0}-" ^ fmtSignedInt ((d - 1) div 2) ^ "]")
        | 3 =>
            (case dm of
               0 => (4, "[IV-IV*-" ^ fmtSignedInt ((d - 3) div 3) ^ "]")
             | 1 => if r0 = 2 then (4, "[IV*-IV*-" ^ fmtSignedInt ((d - 4) div 3) ^ "]")
                    else (2, "[I{0}-IV-" ^ fmtSignedInt ((d - 1) div 3) ^ "]")
             | _ => if r0 = 1 then (4, "[IV-IV-" ^ fmtSignedInt ((d - 2) div 3) ^ "]")
                    else (2, "[I{0}-IV*-" ^ fmtSignedInt ((d - 2) div 3) ^ "]"))
        | 4 =>
            (case dm of
               0 => (4, "[III-III*-" ^ fmtSignedInt ((d - 4) div 4) ^ "]")
             | 1 => if r0 <= 1 then (2, "[I{0}-III-" ^ fmtSignedInt ((d - 1) div 4) ^ "]")
                    else (4, "[I*{0}-III*-" ^ fmtSignedInt ((d - 5) div 4) ^ "]")
             | 2 => if r0 = 1 then (4, "[III-III-" ^ fmtSignedInt ((d - 2) div 4) ^ "]")
                    else (4, "[III*-III*-" ^ fmtSignedInt ((d - 6) div 4) ^ "]")
             | _ => if r0 = 0 orelse r0 = 3 then (2, "[I{0}-III*-" ^ fmtSignedInt ((d - 3) div 4) ^ "]")
                    else (4, "[I*{0}-III-" ^ fmtSignedInt ((d - 3) div 4) ^ "]"))
        | 6 =>
            (case dm of
               0 => (4, "[II-II*-" ^ fmtSignedInt ((d - 6) div 6) ^ "]")
             | 1 => if r0 <= 1 then (2, "[I{0}-II-" ^ fmtSignedInt ((d - 1) div 6) ^ "]")
                    else if r0 = 2 orelse r0 = 5 then (4, "[II*-IV-" ^ fmtSignedInt ((d - 7) div 6) ^ "]")
                    else (4, "[I*{0}-IV*-" ^ fmtSignedInt ((d - 7) div 6) ^ "]")
             | 2 => if r0 = 1 then (4, "[II-II-" ^ fmtSignedInt ((d - 2) div 6) ^ "]")
                    else (4, "[I*{0}-II*-" ^ fmtSignedInt ((d - 8) div 6) ^ "]")
             | 3 => if r0 = 1 orelse r0 = 2 then (4, "[II-IV-" ^ fmtSignedInt ((d - 3) div 6) ^ "]")
                    else (4, "[II*-IV*-" ^ fmtSignedInt ((d - 9) div 6) ^ "]")
             | 4 => if r0 = 5 then (4, "[II*-II*-" ^ fmtSignedInt ((d - 10) div 6) ^ "]")
                    else (4, "[I*{0}-II-" ^ fmtSignedInt ((d - 4) div 6) ^ "]")
             | _ => if r0 = 0 orelse r0 = 5 then (2, "[I{0}-II*-" ^ fmtSignedInt ((d - 5) div 6) ^ "]")
                    else if r0 = 1 orelse r0 = 4 then (4, "[II-IV*-" ^ fmtSignedInt ((d - 5) div 6) ^ "]")
                    else (4, "[I*{0}-IV-" ^ fmtSignedInt ((d - 5) div 6) ^ "]"))
        | _ =>
            (case dm of
               1 => if r0 = 3 orelse r0 = 10 then (4, "[II*-III-" ^ fmtSignedInt ((d - 13) div 12) ^ "]")
                    else (4, "[III*-IV-" ^ fmtSignedInt ((d - 13) div 12) ^ "]")
             | 5 => if r0 = 2 orelse r0 = 3 then (4, "[II-III-" ^ fmtSignedInt ((d - 5) div 12) ^ "]")
                    else (4, "[III*-IV*-" ^ fmtSignedInt ((d - 17) div 12) ^ "]")
             | 7 => if r0 = 3 orelse r0 = 4 then (4, "[III-IV-" ^ fmtSignedInt ((d - 7) div 12) ^ "]")
                    else (4, "[II*-III*-" ^ fmtSignedInt ((d - 19) div 12) ^ "]")
             | _ => if r0 = 3 orelse r0 = 8 then (4, "[III-IV*-" ^ fmtSignedInt ((d - 11) div 12) ^ "]")
                    else (4, "[II-III*-" ^ fmtSignedInt ((d - 11) div 12) ^ "]"))
      else
        let val r = r0 mod (n div 2) in
          case n of
            2 => (2, "[2I{0}-" ^ fmtSignedInt (d div 2) ^ "]")
          | 4 => (4, "[2I*{0}-" ^ fmtSignedInt ((d div 2 - 1) div 2) ^ "]")
          | 6 => if r = 1 then (4, "[2IV-" ^ fmtSignedInt ((d div 2 - 1) div 3) ^ "]")
                 else (4, "[2IV*-" ^ fmtSignedInt ((d div 2 - 2) div 3) ^ "]")
          | 8 => if r = 1 then (4, "[2III-" ^ fmtSignedInt ((d div 2 - 1) div 4) ^ "]")
                 else (4, "[2III*-" ^ fmtSignedInt ((d div 2 - 3) div 4) ^ "]")
          | _ => if r = 1 then (4, "[2II-" ^ fmtSignedInt ((d div 2 - 1) div 6) ^ "]")
                 else (4, "[2II*-" ^ fmtSignedInt ((d div 2 - 5) div 6) ^ "]")
        end
    end

  fun liuTame6Opt (ig : liu_igusa, st : liu_stable, p : IntInf.int, r1Lit : int) : (int * string) option =
    let
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val v8 = Vector.sub (#valArr st, 8)
      val eps = #eps st
      val dk = eps * v7 - 6 * v8
      val (d, n, dm, r) = liuTame567Init (ig, st, p, dk, r1Lit)
      val d1 = n * (eps * (v6 - v7) + v8) div eps
    in
      case n of
        1 => SOME (1, "[I{0}-I{" ^ fmtSignedInt d1 ^ "}-" ^ fmtSignedInt d ^ "]")
      | 2 => if dm = 0 then SOME (4, "[I*{0}-I*{" ^ fmtSignedInt (d1 div 2) ^ "}-" ^ fmtSignedInt ((d - 2) div 2) ^ "]")
             else NONE
      | 3 =>
          if dm = 1 then SOME (3, "[I{" ^ fmtSignedInt (d1 div 3) ^ "}-IV-" ^ fmtSignedInt ((d - 1) div 3) ^ "]")
          else SOME (3, "[I{" ^ fmtSignedInt (d1 div 3) ^ "}-IV*-" ^ fmtSignedInt ((d - 2) div 3) ^ "]")
      | 4 =>
          if dm = 1 then
            if r <= 1 then SOME (3, "[I{" ^ fmtSignedInt (d1 div 4) ^ "}-III-" ^ fmtSignedInt ((d - 1) div 4) ^ "]")
            else SOME (4, "[I*{" ^ fmtSignedInt (d1 div 4) ^ "}-III*-" ^ fmtSignedInt ((d - 5) div 4) ^ "]")
          else
            if r = 0 orelse r = 3 then SOME (3, "[I{" ^ fmtSignedInt (d1 div 4) ^ "}-III*-" ^ fmtSignedInt ((d - 3) div 4) ^ "]")
            else SOME (4, "[I*{" ^ fmtSignedInt (d1 div 4) ^ "}-III-" ^ fmtSignedInt ((d - 3) div 4) ^ "]")
      | _ =>
          (case dm of
             1 => if r <= 1 then SOME (3, "[I{" ^ fmtSignedInt (d1 div 6) ^ "}-II-" ^ fmtSignedInt ((d - 1) div 6) ^ "]")
                  else SOME (4, "[I*{" ^ fmtSignedInt (d1 div 6) ^ "}-IV*-" ^ fmtSignedInt ((d - 7) div 6) ^ "]")
           | 2 => SOME (4, "[I*{" ^ fmtSignedInt (d1 div 6) ^ "}-II*-" ^ fmtSignedInt ((d - 8) div 6) ^ "]")
           | 4 => SOME (4, "[I*{" ^ fmtSignedInt (d1 div 6) ^ "}-II-" ^ fmtSignedInt ((d - 4) div 6) ^ "]")
           | _ => if r = 0 orelse r = 5 then SOME (3, "[I{" ^ fmtSignedInt (d1 div 6) ^ "}-II*-" ^ fmtSignedInt ((d - 5) div 6) ^ "]")
                  else SOME (4, "[I*{" ^ fmtSignedInt (d1 div 6) ^ "}-IV-" ^ fmtSignedInt ((d - 5) div 6) ^ "]"))
    end

  fun liuTame7Opt (ig : liu_igusa, st : liu_stable, p : IntInf.int, r1Lit : int) : (int * string) option =
    let
      val v3 = Vector.sub (#valArr st, 3)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val v8 = Vector.sub (#valArr st, 8)
      val eps = #eps st
      val dk = 3 * (eps * v3 - 2 * v8)
      val (d, n, dm, _) = liuTame567Init (ig, st, p, dk, r1Lit)
      val dd = n * (eps * (v6 - 3 * v3) + v8) div eps
      val d1 = Int.min (n * (v7 - 3 * v3), dd div 2)
      val d2 = dd - d1
    in
      case n of
        1 => SOME (2, "[I{" ^ fmtSignedInt d1 ^ "}-I{" ^ fmtSignedInt d2 ^ "}-" ^ fmtSignedInt d ^ "]")
      | 2 =>
          if p <> threeI andalso v8 mod 2 <> 0 then SOME (3, "[2I{" ^ fmtSignedInt d1 ^ "}-" ^ fmtSignedInt (d div 2) ^ "]")
          else if dm = 0 then SOME (4, "[I*{" ^ fmtSignedInt (d1 div 2) ^ "}-I*{" ^ fmtSignedInt (d2 div 2) ^ "}-" ^ fmtSignedInt ((d - 2) div 2) ^ "]")
          else if d1 <> d2 then NONE
          else SOME (3, "[I{" ^ fmtSignedInt (d1 div 2) ^ "}-I*{" ^ fmtSignedInt (d1 div 2) ^ "}-" ^ fmtSignedInt ((d - 1) div 2) ^ "]")
      | _ => SOME (4, "[2I*{" ^ fmtSignedInt (d1 div 2) ^ "}-" ^ fmtSignedInt ((d - 2) div 4) ^ "]")
    end

  fun liuLitredtp (alpha : int, alpha1 : int, t60 : int, t60_1 : int, polh : IntPoly.t, polh1 : IntPoly.t,
                   dmin : int, bigR : int, r1 : int, r2 : int, ig : liu_igusa, st : liu_stable, p : IntInf.int)
        : int * string =
    let
      val v3 = Vector.sub (#valArr st, 3)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val v8 = Vector.sub (#valArr st, 8)
      val eps = #eps st
      val tt = #tt st
    in
      if (r1 = 0 orelse r1 = 6) andalso (r2 = 0 orelse r2 = 6) then
        if tt = 5 then
          case r1 + r2 of
            0 => (0, "[I{0}-I{0}-" ^ fmtSignedInt bigR ^ "]")
          | 6 => (2, "[I{0}-I*{0}-" ^ fmtSignedInt bigR ^ "]")
          | _ => (4, "[I*{0}-I*{0}-" ^ fmtSignedInt bigR ^ "]")
        else if r1 = r2 then
          liuTameWithR1 (polh, t60, alpha, dmin, ig, st, p, r1)
        else
          let
            val (d, indice0, condp) =
              if tt = 6 then
                let
                  val dd = v6 - v7 + (v8 div eps)
                  val ph1 = if r1 <> 0 andalso alpha1 = 0 then liuUnscaleDivpow (polh1, p, 1, 3) else polh1
                in
                  if liuIsSquarefreeModP (liuFpXRed (ph1, p), p) then (dd, 0, 3 - (r2 div 6))
                  else (dd, dd, 3 - (r1 div 6))
                end
              else
                let
                  val dd = v6 - 3 * v3 + (v8 div eps)
                  val ph1 = if t60_1 = 60 then liuUnscaleDivpow (polh1, p, 1, 3) else polh1
                  val d1 = Int.min (v7 - 3 * v3, dd div 2)
                  val idx0 =
                    if dd = 2 * d1 then d1
                    else
                      let val ind = discpartDeg3 (ph1, p, d1 + 1)
                      in if ind >= d1 + 1 then dd - d1 else d1 end
                in
                  (dd, idx0, 3)
                end
            val indice = if r1 <> 0 then d - indice0 else indice0
          in
            (condp, "[I{" ^ fmtSignedInt indice ^ "}-I*{" ^ fmtSignedInt (d - indice) ^ "}-" ^ fmtSignedInt bigR ^ "]")
          end
      else
        let
          val s1 = liuGetRed (polh1, p, eps, v6, v7, v8, alpha1, r1)
          val s2 = liuGetRed (polh, p, eps, v6, v7, v8, alpha, r2)
          val (sa, sb) =
            if #tnumX2 s1 > #tnumX2 s2 orelse (#tnumX2 s1 = #tnumX2 s2 andalso #f s1 > #f s2) then (s2, s1)
            else (s1, s2)
          val condp = dmin - (#f s1 + #f s2) + (if bigR >= 0 then 2 - 12 * bigR else 4)
        in
          (condp, "[" ^ #t sa ^ "-" ^ #t sb ^ "-" ^ fmtSignedInt bigR ^ "]")
        end
    end

  and liuLabelm3 (h1 : IntPoly.t, t60_1 : int, alpha1 : int, dmin : int,
                  ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val hRec =
        if alpha1 > 0 then
          let val pa = powInf (p, alpha1)
          in IntPoly.fromCoeffs (Vector.map (fn x => IntInf.* (x, pa)) (IntPoly.toCoeffs (liuRecip6 h1))) end
        else liuRecip6 h1
      val pm = liuPolymini (hRec, p)
      val h = #h pm and t60 = #t60 pm and alpha = #alpha pm and beta = #beta pm
      val rVal = beta - (alpha1 + alpha)
      val bigR = rVal div 2
      val r1 = (t60_1 div 10) + 6 * alpha1
      val r2 = (t60 div 10) + 6 * alpha
    in
      liuLitredtp (alpha, alpha1, t60, t60_1, h, h1, dmin, bigR, r1, r2, ig, st, p)
    end

  and liuTameWithR1 (polh : IntPoly.t, t60 : int, alpha : int, dmin : int,
                     ig : liu_igusa, st : liu_stable, p : IntInf.int, r1Lit : int) : int * string =
    case #tt st of
      1 => liuTame1 (ig, st, p)
    | 2 => liuTame2 (ig, st, p)
    | 3 => liuTame3 (ig, st, p)
    | 4 => liuTame4 (ig, st, p)
    | 5 => liuTame5 (ig, st, p, r1Lit)
    | 6 => (case liuTame6Opt (ig, st, p, r1Lit) of
              SOME res => res
            | NONE => liuLabelm3 (polh, t60, alpha, dmin, ig, st, p))
    | _ => (case liuTame7Opt (ig, st, p, r1Lit) of
              SOME res => res
            | NONE => liuLabelm3 (polh, t60, alpha, dmin, ig, st, p))

  and liuTame (polh : IntPoly.t, t60 : int, alpha : int, dmin : int,
               ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    liuTameWithR1 (polh, t60, alpha, dmin, ig, st, p, 0)

  fun liuQuartic (polh : IntPoly.t, alpha : int, dmin : int, st : liu_stable) : int * string =
    let
      val hScaled =
        if alpha > 0 then
          let val pa = powInf (threeI, alpha)
          in IntPoly.fromCoeffs (Vector.map (fn x => IntInf.* (x, pa)) (IntPoly.toCoeffs polh)) end
        else polh
      val (r1, beta) = liuPolyminiZi2 hScaled
      val bigR = beta div 2
      val v3 = Vector.sub (#valArr st, 3)
      val v6 = Vector.sub (#valArr st, 6)
      val v8 = Vector.sub (#valArr st, 8)
      val eps = #eps st
      val d =
        case #tt st of
          3 => v6 - 5 * v3 div 2
        | 7 => v6 - 3 * v3 + (v8 div eps)
        | _ => 0
    in
      case r1 of
        0 =>
          if d <> 0 then (3, "[2I{" ^ fmtSignedInt d ^ "}-" ^ fmtSignedInt bigR ^ "]")
          else if bigR <> 0 then (2, "[2I{0}-" ^ fmtSignedInt bigR ^ "]")
          else (2, "[II]")
      | 6 => (4, "[2I*{" ^ fmtSignedInt d ^ "}-" ^ fmtSignedInt bigR ^ "]")
      | 3 => (4, "[2III-" ^ fmtSignedInt bigR ^ "]")
      | 9 => (4, "[2III*-" ^ fmtSignedInt bigR ^ "]")
      | 2 => (dmin - 12 * bigR - 13, "[2II-" ^ fmtSignedInt bigR ^ "]")
      | 8 => (dmin - 12 * bigR - 19, "[2IV*-" ^ fmtSignedInt bigR ^ "]")
      | 4 => (dmin - 12 * bigR - 15, "[2IV-" ^ fmtSignedInt bigR ^ "]")
      | _ => (dmin - 12 * bigR - 21, "[2II*-" ^ fmtSignedInt bigR ^ "]")
    end

  fun liuQuadratic (polh : IntPoly.t, alpha : int, dmin : int,
                    ig : liu_igusa, st : liu_stable, p : IntInf.int) : int * string =
    let
      val alpha1 = alpha
      val hScaled =
        if alpha > 0 then
          let val pa = powInf (p, alpha)
          in IntPoly.fromCoeffs (Vector.map (fn x => IntInf.* (x, pa)) (IntPoly.toCoeffs polh)) end
        else polh
      val (t6, alphaFin, beta) = liuPolyminiZi hScaled
      val bigR = beta - alphaFin
      val dmin' = if bigR >= 0 andalso alpha1 <> 0 then dmin - 10 else dmin
      val r = t6 + 6 * alphaFin
    in
      liuLitredtp (alphaFin, alphaFin, t6 * 10, t6 * 10, polh, polh, dmin', bigR, r, r, ig, st, p)
    end

  fun liuReduceAtOddPrime (cMinP : Rational.t curve, p : IntInf.int)
        : int * string * string =
    let
      val pZ = intPolyFromRat (#p cMinP)
      val qZ = intPolyFromRat (#q cMinP)
      val polr0 = IntPoly.add (IntPoly.scale (fourI, pZ), IntPoly.mul (qZ, qZ))
      val pm = liuPolymini (polr0, p)
      val polh = #h pm
      val lambda = #lambda pm
      val t60 = #t60 pm
      val alpha = #alpha pm
      val quad = #quad pm
      val polr =
        if alpha > 0 then
          IntPoly.fromCoeffs (Vector.map (fn x => IntInf.* (x, p)) (IntPoly.toCoeffs polh))
        else polh
      val ig = liuIgusaFromPolr polr
      val st = liuStableReduction (ig, p)
      val tt = #tt st
      val stStr = Int.toString tt
      val v3 = Vector.sub (#valArr st, 3)
      val v6 = Vector.sub (#valArr st, 6)
      val v7 = Vector.sub (#valArr st, 7)
      val dmin = v6
      val (fp, nu) =
        if dmin = 0 then (0, "[I{0-0-0}]")
        else if dmin = 1 then (1, "[I{1-0-0}]")
        else if dmin = 2 then
          case tt of
            2 => (1, "[I{2-0-0}]")
          | 3 => (2, "[I{1-1-0}]")
          | _ => (2, "[I{0}-II-0]")
        else if quad <> 0 then
          if p = threeI then liuQuadratic (polh, alpha, dmin, ig, st, p)
          else liuTame (polh, t60, alpha, dmin, ig, st, p)
        else if t60 = 0 andalso lambda <= 2 then
          liuTame (polh, t60, alpha, dmin, ig, st, p)
        else if dmin = 3 then
          case tt of
            2 => liuTame (polh, t60, alpha, dmin, ig, st, p)
          | 3 => (2, "[I{1-2-0}]")
          | 4 => (2, "[I{1-1-1}]")
          | 5 =>
              if p = threeI andalso t60 <> 30 then liuLabelm3 (polh, t60, alpha, dmin, ig, st, p)
              else (2, "[I{0}-III-0]")
          | _ => (3, "[I{1}-II-0]")
        else
          case lambda of
            0 =>
              (case t60 + alpha of
                 10 => (dmin - 1, "[V]")
               | 11 => (dmin - 11, "[V*]")
               | 12 => (dmin - 2, "[IX-2]")
               | 13 => (dmin - 12, "[VIII-4]")
               | 24 => (dmin - 8, "[IX-4]")
               | 15 => liuTame (polh, t60, alpha, dmin, ig, st, p)
               | 16 => liuTame (polh, t60, alpha, dmin, ig, st, p)
               | 30 =>
                   if p = threeI then liuQuartic (polh, alpha, dmin, st)
                   else liuTame (polh, t60, alpha, dmin, ig, st, p)
               | _ =>
                   let
                     val b0 = IntPoly.coeff (polh, 6)
                     val b1 = IntPoly.coeff (polh, 5)
                     val b2 = IntPoly.coeff (polh, 4)
                     val b3 = IntPoly.coeff (polh, 3)
                     val b4 = IntPoly.coeff (polh, 2)
                     val b5 = IntPoly.coeff (polh, 1)
                     val b6 = IntPoly.coeff (polh, 0)
                     val vb5 = liuValInt (b5, p)
                     val vb6 = liuValInt (b6, p)
                   in
                     if vb6 >= 3 then
                       if vb5 >= 3 then (dmin - 8, "[II*-IV-(-1)]")
                       else (dmin - 7, "[IV-III*-(-1)]")
                     else
                       let
                         val inv2 = invModP ("liuOdd0", twoI, p)
                         val _ = inv2
                         val c1 = Rational.* (Rational.fromIntInf b1, Rational.make (oneI, twoI))
                         val c2 = Rational.* (Rational.- (Rational.fromIntInf (IntInf.* (b0, b2)), Rational.* (c1, c1)),
                                              Rational.make (oneI, twoI))
                         val b02 = IntInf.* (b0, b0)
                         val b03 = IntInf.* (b02, b0)
                         val b04 = IntInf.* (b03, b0)
                         val b05 = IntInf.* (b04, b0)
                         val c3 = Rational.* (Rational.- (Rational.fromIntInf (IntInf.* (b02, b3)),
                                    Rational.* (Rational.fromInt 2, Rational.* (c1, c2))), Rational.make (oneI, twoI))
                         val c4 = Rational.- (Rational.fromIntInf (IntInf.* (b03, b4)),
                                    Rational.+ (Rational.* (Rational.fromInt 2, Rational.* (c1, c3)), Rational.* (c2, c2)))
                         val c5 = Rational.- (Rational.fromIntInf (IntInf.* (b04, b5)),
                                    Rational.* (Rational.fromInt 2, Rational.* (c2, c3)))
                         val c6 = Rational.- (Rational.fromIntInf (IntInf.* (b05, b6)), Rational.* (c3, c3))
                         val vc6 = liuValRat (c6, p)
                       in
                         if vc6 = 2 then
                           if alpha <> 0 then (dmin - 16, "[IV]")
                           else (dmin - 6, "[III]")
                         else
                           let
                             val mm = liuMin3 (3 * liuValRat (c4, p) - 4,
                                               3 * liuValRat (c5, p) - 5,
                                               3 * vc6 - 6)
                           in
                             if alpha <> 0 then (dmin - mm - 16, "[III*{" ^ fmtSignedInt mm ^ "}]")
                             else (dmin - mm - 6, "[III{" ^ fmtSignedInt mm ^ "}]")
                           end
                       end
                   end)
          | 1 =>
              (case t60 + alpha of
                 12 => (dmin, "[VIII-1]")
               | 13 => (dmin - 10, "[IX-3]")
               | 24 => (dmin - 4, "[IX-1]")
               | 25 => (dmin - 14, "[VIII-3]")
               | 36 => (dmin - 8, "[VIII-2]")
               | 15 => (dmin - 1, "[VII]")
               | 16 => (dmin - 11, "[VII*]")
               | 20 =>
                   let
                     val dism =
                       if p <> threeI then (6 * v6 - 5 * v7 - 2) div 6
                       else discQuadFactorAt3 (polh, dmin - 5)
                   in
                     (dmin - dism - 3, "[II-II*{" ^ fmtSignedInt dism ^ "}]")
                   end
               | 21 => (dmin - 14, "[IV*-II{0}]")
               | _ =>
                   if liuValInt (IntPoly.coeff (polh, 1), p) = 2 then
                     liuTame (polh, t60, alpha, dmin, ig, st, p)
                   else (dmin - 7, "[II*-III-(-1)]"))
          | 2 =>
              if gcdIntPos (t60, 60) = 15 orelse (p <> threeI andalso gcdIntPos (t60, 60) = 20) then
                liuTame (polh, t60, alpha, dmin, ig, st, p)
              else
                let
                  val prec = Int.max (4, dmin - 10 * alpha + 2)
                  val a0Vec = Vector.fromList [zeroI, zeroI, zeroI, zeroI, oneI]
                  val b0Vec = Vector.tabulate (3, fn i => modPos (IntPoly.coeff (polh, i + 4), p))
                  val (_, prodVec) = henselLiftMonicFactor (polh, a0Vec, b0Vec, p, prec)
                  val degProd = Vector.length prodVec - 1
                  val dism =
                    if degProd <= 0 then 0
                    else if degProd = 1 then 2 * liuValInt (Vector.sub (prodVec, 1), p)
                    else
                      let
                        val e0 = Vector.sub (prodVec, 0)
                        val e1 = Vector.sub (prodVec, 1)
                        val e2 = Vector.sub (prodVec, 2)
                      in
                        liuValInt (IntInf.- (IntInf.* (e1, e1), IntInf.* (fourI, IntInf.* (e0, e2))), p)
                      end
                in
                  case (t60 div 5) + alpha - 4 of
                    0 => (dmin - dism - 1, "[IV-II{" ^ fmtSignedInt dism ^ "}]")
                  | 1 => (dmin - dism - 10, "[II*-II*{" ^ fmtSignedInt dism ^ "}]")
                  | 4 => (dmin - dism - 5, "[IV*-II{" ^ fmtSignedInt (dism + 1) ^ "}]")
                  | _ =>
                      if liuValInt (IntPoly.coeff (polh, 0), p) = 2 then
                        liuTame (polh, t60, alpha, dmin, ig, st, p)
                      else
                        let
                          val dism1 = dism + 1
                          val indice = v6 - (5 * v3 div 2) - dism1
                        in
                          (dmin - dism1 - indice - 2, "[II{" ^ fmtSignedInt dism1 ^ "-" ^ fmtSignedInt indice ^ "}]")
                        end
                end
          | _ =>
              if p <> threeI orelse tt <= 4 then liuTame (polh, t60, alpha, dmin, ig, st, p)
              else liuLabelm3 (polh, t60, alpha, dmin, ig, st, p)
    in
      (fp, stStr, nu)
    end

  fun liuReduceAtPrime2 (cMin2 : Rational.t curve) : int * string * string =
    let
      val pZ = intPolyFromRat (#p cMin2)
      val qZ = intPolyFromRat (#q cMin2)
      val polr = IntPoly.add (IntPoly.scale (fourI, pZ), IntPoly.mul (qZ, qZ))
      val ig = liuIgusaFromPolr polr
      val st = liuStableReduction (ig, twoI)
      val tt = #tt st
      val stStr = Int.toString tt
      val dmin = Vector.sub (#valArr st, 6)
      val discV = Rational.num (discQ cMin2)
      val d2 = Option.valOf (valInt (discV, twoI))
    in
      if dmin = 0 then (0, "1", "[I{0-0-0}]")
      else if dmin = 1 then (1, "2", "[I{1-0-0}]")
      else if dmin = 2 andalso tt = 2 then (1, "2", "[I{2-0-0}]")
      else if dmin = 2 andalso tt = 3 then (2, "3", "[I{1-1-0}]")
      else
        let
          val qNonZeroMod2 =
            IntInf.rem (IntPoly.coeff (qZ, 0), twoI) <> zeroI orelse
            IntInf.rem (IntPoly.coeff (qZ, 1), twoI) <> zeroI orelse
            IntInf.rem (IntPoly.coeff (qZ, 2), twoI) <> zeroI orelse
            IntInf.rem (IntPoly.coeff (qZ, 3), twoI) <> zeroI
          (* Exact F_2[x] semistability (ordinary-double-point) check *)
          fun f2Trim xs =
            let
              fun strip [] = []
                | strip (0 :: rest) = strip rest
                | strip ys = List.rev ys
            in
              strip (List.rev xs)
            end
          fun f2Add (a, b) =
            let
              fun go ([], ys) = ys
                | go (xs, []) = xs
                | go (x :: xs, y :: ys) = (if x <> y then 1 else 0) :: go (xs, ys)
            in
              f2Trim (go (a, b))
            end
          fun f2Mul (a, b) =
            let
              fun go ([], _) = []
                | go (0 :: xs, ys) = 0 :: go (xs, ys)
                | go (1 :: xs, ys) = f2Add (ys, 0 :: go (xs, ys))
                | go (_ :: xs, ys) = go (xs, ys)
            in
              f2Trim (go (a, b))
            end
          fun f2Deriv xs =
            let
              fun go ([], _) = []
                | go (c :: rest, k) =
                    (if k mod 2 = 1 then c else 0) :: go (rest, k + 1)
            in
              case xs of [] => [] | _ :: tl => f2Trim (go (tl, 1))
            end
          fun f2Deg xs = List.length xs - 1
          fun f2Shift (k, xs) = if k <= 0 orelse null xs then xs else List.tabulate (k, fn _ => 0) @ xs
          fun f2Mod (a, b) =
            let
              val db = f2Deg b
              fun loop r =
                let val dr = f2Deg r in
                  if dr < db then r
                  else loop (f2Add (r, f2Shift (dr - db, b)))
                end
            in
              if db < 0 then [] else loop (f2Trim a)
            end
          fun f2Gcd (a, b) =
            let val bt = f2Trim b in
              if null bt then f2Trim a else f2Gcd (bt, f2Mod (a, bt))
            end
          fun f2FromPoly (pol : IntPoly.t, maxDeg : int) =
            f2Trim (List.tabulate (maxDeg + 1, fn i =>
              if IntInf.rem (IntPoly.coeff (pol, i), twoI) <> zeroI then 1 else 0))
          val isSemistable2 =
            if not qNonZeroMod2 then false
            else
              let
                val qF2 = f2FromPoly (qZ, 3)
                val pF2 = f2FromPoly (pZ, 6)
                val qD = f2Deriv qF2
                val pD = f2Deriv pF2
                val sF2 = f2Add (f2Mul (f2Mul (qD, qD), pF2), f2Mul (pD, pD))
                val gF2 = f2Gcd (qF2, sF2)
                val degG = f2Deg gF2
                val nodalAff = f2Deg (f2Gcd (gF2, qD)) <= 0
                fun bitAt (pol, k) = if IntInf.rem (IntPoly.coeff (pol, k), twoI) <> zeroI then 1 else 0
                val q3 = bitAt (qZ, 3) and q2 = bitAt (qZ, 2)
                val p6 = bitAt (pZ, 6) and p5 = bitAt (pZ, 5)
                val infSing = (q3 = 0) andalso ((q2 * p6 + p5) mod 2 = 0)
                val nodalInf = (not infSing) orelse (q2 = 1)
                val nNodes = degG + (if infSing then 1 else 0)
              in
                nodalAff andalso nodalInf andalso (nNodes = tt - 1)
              end
        in
          if not isSemistable2 then
            if tt = 2 then (Int.min (8, Int.max (2, d2 - 4)), stStr, "[wild-2]")
            else (Int.min (10, Int.max (2, d2)), stStr, "[wild-2]")
          else if tt = 2 then
            let
              val (_, nu) = liuTame2 (ig, st, twoI)
              val v6 = Vector.sub (#valArr st, 6)
              val v7 = Vector.sub (#valArr st, 7)
              val d2Sem = Int.max (1, (6 * v6 - 5 * v7) div 6)
            in
              (1, "2", if String.isPrefix "[I{" nu then nu else "[I{" ^ Int.toString d2Sem ^ "-0-0}]")
            end
          else if tt = 3 then
            let
              val v3 = Vector.sub (#valArr st, 3)
              val v6 = Vector.sub (#valArr st, 6)
              val v7 = Vector.sub (#valArr st, 7)
              val va5 = 2 * v6 - 5 * v3
              val d1Raw = Int.min (v7 - 3 * v3, va5 div 4)
              val d2Raw = va5 div 2 - d1Raw
              val (n1, n2) =
                if d1Raw >= 1 andalso d2Raw >= 1 then
                  if d1Raw <= d2Raw then (d1Raw, d2Raw) else (d2Raw, d1Raw)
                else
                  let val h = Int.max (1, dmin div 2) in (h, Int.max (1, dmin - h)) end
            in
              (2, "3", "[I{" ^ Int.toString n1 ^ "-" ^ Int.toString n2 ^ "-0}]")
            end
          else if tt = 4 then
            let
              val v1 = Vector.sub (#valArr st, 1)
              val v2 = Vector.sub (#valArr st, 2)
              val v6 = Vector.sub (#valArr st, 6)
              val v7 = Vector.sub (#valArr st, 7)
              val vl = v6 - 5 * v1
              val vn = v7 - 6 * v1
              val vm = v2 - 2 * v1
              val e1 = liuMin3 (2 * vl, 3 * vn, 6 * vm)
              val e2 = Int.min (6 * vl - e1, 12 * vn - 2 * e1)
              val e3 = 12 * vl - (2 * e1 + e2)
              val d1 = e1 div 6 and d2v = e2 div 12 and d3 = e3 div 12
              val (n1, n2, n3) =
                if d1 >= 1 andalso d2v >= 1 andalso d3 >= 1 then (d1, d2v, d3)
                else
                  let val t = Int.max (1, dmin div 3) in (t, t, Int.max (1, dmin - 2 * t)) end
            in
              (2, "4", "[I{" ^ Int.toString n1 ^ "-" ^ Int.toString n2 ^ "-" ^ Int.toString n3 ^ "}]")
            end
          else
            (Int.min (8, Int.max (2, d2)), stStr, "[wild-2]")
        end
    end

  fun genus2Red (c : Rational.t curve, primeOpt : IntInf.int option) : genus2_red =
    let
      val g = genus c
      val () =
        if g <> 2 then
          MathError.raiseError (MathError.Domain, "Hyperell.genus2Red", "curve must have genus 2")
        else ()
      val () =
        if Rational.isZero (discQ c) then
          MathError.raiseError (MathError.Singular, "Hyperell.genus2Red", "curve is singular")
        else ()
    in
      case primeOpt of
        SOME p =>
          if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
            MathError.raiseError (MathError.NotPrime, "Hyperell.genus2Red", "modulus must be prime")
          else
            let
              val (cMinP, _) = localMinimalAtP (c, p)
              val (fp, st, nu) =
                if p = twoI then liuReduceAtPrime2 cMinP else liuReduceAtOddPrime (cMinP, p)
              val cond = powInf (p, fp)
              val fac = FactorInt.factorInt cond
            in
              {
                conductor = cond,
                conductorFactor = fac,
                minimalModel = cMinP,
                localTypes = [(p, st, nu)]
              }
            end
      | NONE =>
          let
            val (cMin, _) = minimalModel c
            val discV = Rational.num (discQ cMin)
            val discFac = FactorInt.factorInt discV
            val badPrimes = List.map #1 (#factors discFac)
            val (condAcc, localsRev) =
              List.foldl (fn (p, (nAcc, locAcc)) =>
                let
                  val (fp, st, nu) =
                    if p = twoI then liuReduceAtPrime2 cMin else liuReduceAtOddPrime (cMin, p)
                  val nNext = IntInf.* (nAcc, powInf (p, fp))
                in
                  (nNext, (p, st, nu) :: locAcc)
                end) (oneI, []) badPrimes
            val condFac = FactorInt.factorInt condAcc
          in
            {
              conductor = condAcc,
              conductorFactor = condFac,
              minimalModel = cMin,
              localTypes = List.rev localsRev
            }
          end
    end

  (* ---- Kedlaya-Harvey p-adic Frobenius & Characteristic Polynomials ---- *)

  fun padicPolyDeg (f : Padic.field, poly : Padic.t list) : int =
    let
      fun go ([], _, best) = best
        | go (x :: xs, idx, best) =
            go (xs, idx + 1, if Padic.isZero x then best else idx)
    in
      go (poly, 0, ~1)
    end

  fun padicPolyTrim (f : Padic.field, poly : Padic.t list) : Padic.t list =
    let
      val d = padicPolyDeg (f, poly)
      fun take (0, _) = []
        | take (_, []) = []
        | take (k, x :: xs) = x :: take (k - 1, xs)
    in
      if d < 0 then [] else take (d + 1, poly)
    end

  fun padicPolyLead (f : Padic.field, wp : int, poly : Padic.t list) : Padic.t =
    let
      val t = padicPolyTrim (f, poly)
    in
      case t of
        [] => Padic.zero (f, wp)
      | _ => List.last t
    end

  fun padicPolyAdd (f : Padic.field, a : Padic.t list, b : Padic.t list) : Padic.t list =
    let
      fun go ([], []) = []
        | go (x :: xs, []) = x :: xs
        | go ([], y :: ys) = y :: ys
        | go (x :: xs, y :: ys) = Padic.add (f, x, y) :: go (xs, ys)
    in
      padicPolyTrim (f, go (a, b))
    end

  fun padicPolySub (f : Padic.field, a : Padic.t list, b : Padic.t list) : Padic.t list =
    let
      fun go ([], []) = []
        | go (x :: xs, []) = x :: xs
        | go ([], y :: ys) = Padic.neg (f, y) :: go ([], ys)
        | go (x :: xs, y :: ys) = Padic.sub (f, x, y) :: go (xs, ys)
    in
      padicPolyTrim (f, go (a, b))
    end

  fun padicPolyScale (f : Padic.field, s : Padic.t, a : Padic.t list) : Padic.t list =
    if Padic.isZero s then []
    else padicPolyTrim (f, List.map (fn x => Padic.mul (f, s, x)) a)

  fun padicPolyShift (f : Padic.field, wp : int, k : int, a : Padic.t list) : Padic.t list =
    if null a orelse k <= 0 then a
    else List.tabulate (k, fn _ => Padic.zero (f, wp)) @ a

  fun padicPolyMul (f : Padic.field, wp : int, a : Padic.t list, b : Padic.t list) : Padic.t list =
    if null a orelse null b then []
    else
      let
        val la = List.length a
        val lb = List.length b
        val arr = Array.array (la + lb - 1, Padic.zero (f, wp))
        val av = Vector.fromList a
        val bv = Vector.fromList b
        fun loopI i =
          if i >= la then ()
          else
            let
              val ai = Vector.sub (av, i)
              fun loopJ j =
                if j >= lb then ()
                else
                  let
                    val p = Padic.mul (f, ai, Vector.sub (bv, j))
                  in
                    Array.update (arr, i + j, Padic.add (f, Array.sub (arr, i + j), p));
                    loopJ (j + 1)
                  end
            in
              if not (Padic.isZero ai) then loopJ 0 else ();
              loopI (i + 1)
            end
        val () = loopI 0
      in
        padicPolyTrim (f, List.tabulate (la + lb - 1, fn i => Array.sub (arr, i)))
      end

  fun padicPolyPow (f : Padic.field, wp : int, a : Padic.t list, e : int) : Padic.t list =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let val acc' = if k mod 2 = 1 then padicPolyMul (f, wp, acc, base) else acc
          in if k = 1 then acc' else go (padicPolyMul (f, wp, base, base), k div 2, acc') end
    in
      go (a, e, [Padic.fromInt (f, oneI, wp)])
    end

  fun padicPolySubstXP (f : Padic.field, wp : int, a : Padic.t list, pInt : int) : Padic.t list =
    let
      val z = Padic.zero (f, wp)
      fun build ([], _) = []
        | build ([x], _) = [x]
        | build (x :: xs, _) = x :: List.tabulate (pInt - 1, fn _ => z) @ build (xs, ())
    in
      padicPolyTrim (f, build (a, ()))
    end

  fun padicPolyDeriv (f : Padic.field, wp : int, a : Padic.t list) : Padic.t list =
    case a of
      [] => []
    | _ :: xs =>
        let
          fun go ([], _) = []
            | go (c :: rest, k) = Padic.mul (f, Padic.fromInt (f, IntInf.fromInt k, wp), c) :: go (rest, k + 1)
        in
          padicPolyTrim (f, go (xs, 1))
        end

  fun padicPolyDivRem (f : Padic.field, wp : int, a : Padic.t list, b : Padic.t list) : Padic.t list * Padic.t list =
    let
      val bt = padicPolyTrim (f, b)
      val db = padicPolyDeg (f, bt)
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "Hyperell.padicPolyDivRem", "zero divisor")
      else
        let
          val at = padicPolyTrim (f, a)
          val da = padicPolyDeg (f, at)
        in
          if da < db then ([], at)
          else
            let
              val bv = Vector.fromList bt
              val invLb = Padic.inv (f, Vector.sub (bv, db))
              val remArr = Array.array (da + 1, Padic.zero (f, wp))
              val () =
                let fun fill (i, []) = ()
                      | fill (i, x :: xs) = (Array.update (remArr, i, x); fill (i + 1, xs))
                in fill (0, at) end
              val qArr = Array.array (da - db + 1, Padic.zero (f, wp))
              fun loopDeg dr =
                if dr < db then ()
                else
                  let
                    val lc = Array.sub (remArr, dr)
                  in
                    if Padic.isZero lc then loopDeg (dr - 1)
                    else
                      let
                        val k = dr - db
                        val coeff = Padic.mul (f, lc, invLb)
                        val _ = Array.update (qArr, k, coeff)
                        fun subLoop j =
                          if j > db then ()
                          else
                            let
                              val bj = Vector.sub (bv, j)
                              val cur = Array.sub (remArr, k + j)
                            in
                              if not (Padic.isZero bj) then
                                Array.update (remArr, k + j, Padic.sub (f, cur, Padic.mul (f, coeff, bj)))
                              else ();
                              subLoop (j + 1)
                            end
                      in
                        subLoop 0;
                        Array.update (remArr, dr, Padic.zero (f, wp));
                        loopDeg (dr - 1)
                      end
                  end
              val () = loopDeg da
              val qList = padicPolyTrim (f, List.tabulate (da - db + 1, fn i => Array.sub (qArr, i)))
              val rList = padicPolyTrim (f, List.tabulate (db, fn i => Array.sub (remArr, i)))
            in
              (qList, rList)
            end
        end
    end

  fun padicPolyGcdExt (f : Padic.field, wp : int, a : Padic.t list, b : Padic.t list)
        : Padic.t list * Padic.t list * Padic.t list =
    let
      val oneP = [Padic.fromInt (f, oneI, wp)]
      fun go (r0, r1, s0, s1, t0, t1) =
        if null r1 then (r0, s0, t0)
        else
          let
            val (q, r2) = padicPolyDivRem (f, wp, r0, r1)
            val s2 = padicPolySub (f, s0, padicPolyMul (f, wp, q, s1))
            val t2 = padicPolySub (f, t0, padicPolyMul (f, wp, q, t1))
          in
            go (r1, r2, s1, s2, t1, t2)
          end
    in
      go (padicPolyTrim (f, a), padicPolyTrim (f, b), oneP, [], [], oneP)
    end

  fun padicFrobenius (c : Rational.t curve, p : IntInf.int, relPrec : int) : Padic.t vector vector =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Hyperell.padicFrobenius", "modulus must be prime")
    else if p = twoI then
      MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius", "requires odd prime p >= 3")
    else if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "Hyperell.padicFrobenius", "relPrec must be >= 1")
    else
      let
        val g = genus c
        val () =
          if g < 1 then
            MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius", "genus must be >= 1")
          else if g > 20 orelse relPrec > 200 then
            MathError.raiseError (MathError.Budget, "Hyperell.padicFrobenius",
              "genus or relPrec exceeds Kedlaya p-adic Frobenius budget")
          else ()
        val fRat = ratCurveToF c
        val fRatNorm = RatPoly.scale (Rational.make (oneI, fourI), fRat)
        val discVal = discQ c
        val () =
          if Rational.isZero discVal orelse valRat (discVal, p) <> SOME 0 then
            MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius",
              "curve must have good reduction at p (v_p(disc) = 0)")
          else ()
        val coeffsVec = RatPoly.toCoeffs fRatNorm
        val d = RatPoly.degree fRatNorm
        val isOdd = (d = 2 * g + 1)
        val () =
          if d < 2 * g + 1 orelse d > 2 * g + 2 then
            MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius",
              "model degree incompatible with genus")
          else ()
        val pInt =
          if IntInf.> (p, IntInf.fromInt 100000) then
            MathError.raiseError (MathError.Budget, "Hyperell.padicFrobenius",
              "prime too large for Kedlaya p-adic Frobenius")
          else IntInf.toInt p
        val leadRat = RatPoly.lead fRatNorm
        val vpLeadOpt = valRat (leadRat, p)
        val needShift =
          (not isOdd) andalso
          (case vpLeadOpt of SOME v => v >= 1 | NONE => false)
        fun findNonRootA (a : int) : int option =
          if a >= pInt orelse a > 2 * g + 4 then NONE
          else
            let
              val fa = RatPoly.eval (fRatNorm, Rational.fromInt a)
            in
              case valRat (fa, p) of
                SOME 0 => SOME a
              | _ => findNonRootA (a + 1)
            end
      in
        if needShift then
          (case findNonRootA 0 of
             NONE =>
               MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius",
                 "leading coefficient vanishes mod p and all F_p points are Weierstrass")
           | SOME aInt =>
               let
                 val chShift : Rational.t change = {
                   m00 = Rational.fromInt aInt, m01 = Rational.one,
                   m10 = Rational.one, m11 = Rational.zero,
                   e = Rational.one, h = Vector.fromList []
                 }
                 val cPrime = changeCurveCtx RingCtx.ratFieldCtx (c, chShift)
               in
                 padicFrobenius (cPrime, p, relPrec)
               end)
        else
          let
            val logN = Int.max (1, Real.ceil (Math.ln (real (2 * pInt * (relPrec + 4))) / Math.ln (real pInt)))
            val nTerms = relPrec + 1 + logN
            val guard = 12 + nTerms + 4 * logN + (nTerms div Int.max (1, pInt - 1))
            val workPrec = relPrec + guard
            val pf = Padic.makeField p
            val pZero = Padic.zero (pf, workPrec)
            val pOne = Padic.fromInt (pf, oneI, workPrec)
            val half = Padic.fromRat (pf, Rational.make (oneI, twoI), workPrec)
            val pPad = Padic.fromInt (pf, p, workPrec)
            val pPoly = padicPolyTrim (pf, List.tabulate (Vector.length coeffsVec, fn i =>
              Padic.fromRat (pf, Vector.sub (coeffsVec, i), workPrec)))
            val () =
              if Vector.foldl (fn (q, ok) => ok andalso
                (case valRat (q, p) of NONE => true | SOME v => v >= 0)) true coeffsVec then ()
              else
                MathError.raiseError (MathError.Domain, "Hyperell.padicFrobenius",
                  "curve must be p-adically integral")
            val dPPoly = padicPolyDeriv (pf, workPrec, pPoly)
            val (rPoly, uBz, vBz) = padicPolyGcdExt (pf, workPrec, pPoly, dPPoly)
            val invR0 = Padic.inv (pf, padicPolyLead (pf, workPrec, rPoly))
            val uUnit = padicPolyScale (pf, invR0, uBz)
            val vUnit = padicPolyScale (pf, invR0, vBz)
            val qpPoly = padicPolySubstXP (pf, workPrec, pPoly, pInt)
            val ppPoly = padicPolyPow (pf, workPrec, pPoly, pInt)
            (* delta = f(x^p) - f(x)^p *)
            val delta = padicPolySub (pf, qpPoly, ppPoly)
            val xDPoly = padicPolyShift (pf, workPrec, 1, dPPoly)

        val bcArr = Array.array (nTerms, pZero)
        val () = Array.update (bcArr, 0, pOne)
        val () =
          let
            fun fillK k =
              if k >= nTerms then ()
              else
                let
                  val num = Rational.- (Rational.make (oneI, twoI), Rational.fromInt k)
                  val fac = Padic.fromRat (pf, Rational./ (num, Rational.fromInt k), workPrec)
                  val prev = Array.sub (bcArr, k - 1)
                in
                  Array.update (bcArr, k, Padic.mul (pf, prev, fac));
                  fillK (k + 1)
                end
          in
            fillK 1
          end

        val deltaPowArr = Array.array (nTerms, [])
        val () = Array.update (deltaPowArr, 0, [pOne])
        val () =
          let
            fun fillD k =
              if k >= nTerms then ()
              else (Array.update (deltaPowArr, k, padicPolyMul (pf, workPrec, Array.sub (deltaPowArr, k - 1), delta));
                    fillD (k + 1))
          in
            fillD 1
          end

        fun reduceDegOdd (poly, rNow) =
          let
            val m = padicPolyDeg (pf, poly)
          in
            if m < 2 * g then poly
            else
              let
                val lc = padicPolyLead (pf, workPrec, poly)
                val j = m - (d - 1)
                val rmHalf = Padic.sub (pf, Padic.fromInt (pf, IntInf.fromInt rNow, workPrec), half)
                val dpoly =
                  if j = 0 then
                    padicPolyScale (pf, Padic.neg (pf, rmHalf), dPPoly)
                  else
                    let
                      val base = padicPolySub (pf,
                        padicPolyScale (pf, Padic.fromInt (pf, IntInf.fromInt j, workPrec), pPoly),
                        padicPolyScale (pf, rmHalf, xDPoly))
                    in
                      padicPolyShift (pf, workPrec, j - 1, base)
                    end
                val dl = padicPolyLead (pf, workPrec, dpoly)
                val poly' = padicPolySub (pf, poly, padicPolyScale (pf, Padic.divF (pf, lc, dl), dpoly))
              in
                reduceDegOdd (poly', rNow)
              end
          end

        fun redStepOdd (poly, rNow) =
          let
            val u0 = padicPolyMul (pf, workPrec, poly, uUnit)
            val v0 = padicPolyMul (pf, workPrec, poly, vUnit)
            val (qDiv, vRem) = padicPolyDivRem (pf, workPrec, v0, pPoly)
            val u1 = padicPolyAdd (pf, u0, padicPolyMul (pf, workPrec, qDiv, dPPoly))
            val rmHalf = Padic.sub (pf, Padic.fromInt (pf, IntInf.fromInt rNow, workPrec), half)
            val dvRem = padicPolyScale (pf, Padic.inv (pf, rmHalf), padicPolyDeriv (pf, workPrec, vRem))
            val nextA = padicPolyAdd (pf, u1, dvRem)
          in
            reduceDegOdd (nextA, rNow - 1)
          end

        fun redStepEven (poly, rNow) =
          let
            val (qDivF, rRem) = padicPolyDivRem (pf, workPrec, poly, pPoly)
            val u0 = padicPolyMul (pf, workPrec, rRem, uUnit)
            val v0 = padicPolyMul (pf, workPrec, rRem, vUnit)
            val (qDiv, vRem) = padicPolyDivRem (pf, workPrec, v0, pPoly)
            val u1 = padicPolyAdd (pf, u0, padicPolyMul (pf, workPrec, qDiv, dPPoly))
            val rmHalf = Padic.sub (pf, Padic.fromInt (pf, IntInf.fromInt rNow, workPrec), half)
            val dvRem = padicPolyScale (pf, Padic.inv (pf, rmHalf), padicPolyDeriv (pf, workPrec, vRem))
          in
            padicPolyAdd (pf, qDivF, padicPolyAdd (pf, u1, dvRem))
          end

        fun reduceDegR0Even (poly) =
          let
            val m = padicPolyDeg (pf, poly)
          in
            if m < 2 * g + 1 then poly
            else
              let
                val lc = padicPolyLead (pf, workPrec, poly)
                val j = m - (d - 1)
                val dpoly =
                  if j = 0 then
                    padicPolyScale (pf, half, dPPoly)
                  else
                    let
                      val base = padicPolyAdd (pf,
                        padicPolyScale (pf, Padic.fromInt (pf, IntInf.fromInt j, workPrec), pPoly),
                        padicPolyScale (pf, half, xDPoly))
                    in
                      padicPolyShift (pf, workPrec, j - 1, base)
                    end
                val dl = padicPolyLead (pf, workPrec, dpoly)
                val poly' = padicPolySub (pf, poly, padicPolyScale (pf, Padic.divF (pf, lc, dl), dpoly))
              in
                reduceDegR0Even (poly')
              end
          end

        fun runTopDown (shX : int, oddCase : bool) : Padic.t list =
          let
            val rStart = pInt * (nTerms - 1) + (pInt - 1) div 2
            fun stepK (k, acc, curR) =
              if k < 0 then acc
              else
                let
                  val rTarget = pInt * k + (pInt - 1) div 2
                  fun stepDown (a, rNow) =
                    if rNow <= rTarget then a
                    else
                      let val a' = if oddCase then redStepOdd (a, rNow) else redStepEven (a, rNow)
                      in stepDown (a', rNow - 1) end
                  val accAtR = stepDown (acc, curR)
                  val cf = padicPolyScale (pf, Padic.mul (pf, pPad, Array.sub (bcArr, k)),
                    padicPolyShift (pf, workPrec, shX, Array.sub (deltaPowArr, k)))
                  val redCf = if oddCase then reduceDegOdd (cf, rTarget) else cf
                  val acc' = padicPolyAdd (pf, accAtR, redCf)
                in
                  if k = 0 then
                    let
                      fun fin (a, rNow) =
                        if rNow <= 0 then a
                        else
                          let val a' = if oddCase then redStepOdd (a, rNow) else redStepEven (a, rNow)
                          in fin (a', rNow - 1) end
                      val at0 = fin (acc', rTarget)
                    in
                      if oddCase then at0 else reduceDegR0Even at0
                    end
                  else stepK (k - 1, acc', rTarget)
                end
          in
            stepK (nTerms - 1, [], rStart)
          end

        val keepPrec = relPrec + 4
        fun trunc x =
          if Padic.isZero x orelse Padic.valuation x >= keepPrec then
            Padic.zero (pf, keepPrec)
          else
            let
              val v = Padic.valuation x
              val targetRp = if v < 0 then Int.max (1, keepPrec - v) else Int.max (1, keepPrec)
              val rp = Int.min (Padic.relPrec x, targetRp)
            in
              Padic.changePrec (pf, x, rp)
            end

        fun vecAt (poly, len) =
          let
            val pv = Vector.fromList poly
          in
            Vector.tabulate (len, fn i => if i < Vector.length pv then Vector.sub (pv, i) else pZero)
          end
      in
        if isOdd then
          let
            val nDim = 2 * g
            val cols = Vector.tabulate (nDim, fn j =>
              vecAt (runTopDown (pInt * (j + 1) - 1, true), nDim))
          in
            Vector.tabulate (nDim, fn i =>
              Vector.tabulate (nDim, fn j => trunc (Vector.sub (Vector.sub (cols, j), i))))
          end
        else
          let
            val nDim = 2 * g
            val bigDim = 2 * g + 1
            val colsBig = Vector.tabulate (bigDim, fn j =>
              vecAt (runTopDown (pInt * (j + 1) - 1, false), bigDim))
            (* Compute residues rtilde[i] = -coeff_{i - g} of (f_rev(u) / a_d)^(-1/2) *)
            val leadInv = Padic.inv (pf, padicPolyLead (pf, workPrec, pPoly))
            val fRevUnit = Vector.tabulate (d + 1, fn i =>
              Padic.mul (pf, leadInv, List.nth (pPoly, d - i)))
            (* Series (1 + sum_{k>=1} c_k u^k)^(-1/2) to order g+1 *)
            val serLen = g + 1
            val uVec = Array.array (serLen, pZero)
            val () = Array.update (uVec, 0, pOne)
            (* Compute (fRevUnit)^(-1/2) via s_n = (-1/(2n)) * ... or Binomial series in (fRev - 1) *)
            val hArr = Vector.tabulate (serLen, fn i =>
              if i = 0 then pZero else if i <= d then Vector.sub (fRevUnit, i) else pZero)
            fun serMulTrunc (a : Padic.t vector, b : Padic.t vector) : Padic.t vector =
              Vector.tabulate (serLen, fn k =>
                let
                  fun sumJ (j, acc) =
                    if j > k then acc
                    else sumJ (j + 1, Padic.add (pf, acc,
                      Padic.mul (pf, Vector.sub (a, j), Vector.sub (b, k - j))))
                in
                  sumJ (0, pZero)
                end)
            val invSqrt =
              let
                val hPow = ref (Vector.tabulate (serLen, fn i => if i = 0 then pOne else pZero))
                val acc = Array.array (serLen, pZero)
                val () = Array.update (acc, 0, pOne)
                fun loopK (k, bc) =
                  if k >= serLen then Vector.tabulate (serLen, fn i => Array.sub (acc, i))
                  else
                    let
                      val num = Rational.- (Rational.make (oneI, twoI), Rational.fromInt k)
                      val fac = Padic.fromRat (pf, Rational./ (num, Rational.fromInt k), workPrec)
                      val bc' = Padic.mul (pf, bc, fac)
                      val hp' = serMulTrunc (!hPow, hArr)
                      val () = hPow := hp'
                      val () =
                        let fun addI i =
                          if i >= serLen then ()
                          else (Array.update (acc, i, Padic.add (pf, Array.sub (acc, i),
                                  Padic.mul (pf, bc', Vector.sub (hp', i))));
                                addI (i + 1))
                        in addI 0 end
                    in
                      loopK (k + 1, bc')
                    end
              in
                loopK (1, pOne)
              end
            val rtilde = Vector.tabulate (bigDim, fn i =>
              if i < g then pZero else Padic.neg (pf, Vector.sub (invSqrt, i - g)))
            (* Pivot index k = g has rtilde[g] = -1 *)
            val kPivot = g
            val rPivot = Vector.sub (rtilde, kPivot)
            val keepIndices = Vector.fromList (List.filter (fn i => i <> kPivot)
              (List.tabulate (bigDim, fn i => i)))
            val colPivot = Vector.sub (colsBig, kPivot)
          in
            Vector.tabulate (nDim, fn ii =>
              let val rowIdx = Vector.sub (keepIndices, ii) in
                Vector.tabulate (nDim, fn jj =>
                  let
                    val colIdx = Vector.sub (keepIndices, jj)
                    val ratio = Padic.divF (pf, Vector.sub (rtilde, colIdx), rPivot)
                    val colJ = Vector.sub (colsBig, colIdx)
                    val entry = Padic.sub (pf, Vector.sub (colJ, rowIdx),
                                  Padic.mul (pf, ratio, Vector.sub (colPivot, rowIdx)))
                  in
                    trunc entry
                  end)
              end)
          end
      end
      end

  (* Fadeev-LeVerrier top-half characteristic polynomial (k = 1..maxK) over Padic.t *)
  fun padicCharPolyTopHalf (pf : Padic.field, wp : int, mat : Padic.t vector vector, maxK : int) : Padic.t vector =
    let
      val n = Vector.length mat
      fun matMul (a : Padic.t vector vector, b : Padic.t vector vector) : Padic.t vector vector =
        Vector.tabulate (n, fn i =>
          Vector.tabulate (n, fn j =>
            let
              fun go (k, acc) =
                if k >= n then acc
                else go (k + 1, Padic.add (pf, acc,
                  Padic.mul (pf, Vector.sub (Vector.sub (a, i), k),
                    Vector.sub (Vector.sub (b, k), j))))
            in
              go (0, Padic.zero (pf, wp))
            end))
      fun matTrace (a : Padic.t vector vector) : Padic.t =
        let
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, Padic.add (pf, acc, Vector.sub (Vector.sub (a, i), i)))
        in
          go (0, Padic.zero (pf, wp))
        end
      val cArr = Array.array (maxK + 1, Padic.zero (pf, wp))
      val () = Array.update (cArr, 0, Padic.fromInt (pf, oneI, wp))
      val idMat = Vector.tabulate (n, fn i =>
        Vector.tabulate (n, fn j => if i = j then Padic.fromInt (pf, oneI, wp) else Padic.zero (pf, wp)))
      fun step (k : int, mMat : Padic.t vector vector) =
        if k > maxK then ()
        else
          let
            val prod = if k = 1 then mat else matMul (mat, mMat)
            val tr = matTrace prod
            val ck = Padic.neg (pf, Padic.divF (pf, tr, Padic.fromInt (pf, IntInf.fromInt k, wp)))
            val () = Array.update (cArr, k, ck)
            val mNext =
              if k = maxK then mMat
              else
                Vector.tabulate (n, fn i =>
                  Vector.tabulate (n, fn j =>
                    Padic.add (pf, Vector.sub (Vector.sub (prod, i), j),
                      Padic.mul (pf, ck, Vector.sub (Vector.sub (idMat, i), j)))))
          in
            step (k + 1, mNext)
          end
      val () = step (1, idMat)
    in
      Vector.tabulate (maxK + 1, fn i => Array.sub (cArr, i))
    end

  fun centerLiftPadic (pf : Padic.field, x : Padic.t, p : IntInf.int, maxPrec : int) : IntInf.int =
    if Padic.isZero x then zeroI
    else
      let
        val v = Padic.valuation x
        val rp = Padic.relPrec x
      in
        if v >= maxPrec then zeroI
        else
          let
            val availPrec = if v < 0 then maxPrec else Int.min (maxPrec, v + rp)
            val modP = powInf (p, Int.max (1, availPrec))
            val r = Padic.lift (pf, x)
            val m = modPos (IntInf.* (Rational.num r, invModP ("charPoly", Rational.den r, modP)), modP)
            val half = IntInf.quot (modP, twoI)
          in
            if IntInf.> (m, half) then IntInf.- (m, modP) else m
          end
      end

  (* Cartier-Manin O(p) matrix + Cantor Mumford divisor verification over F_p for genus 2 *)
  fun cantorCharPolyG2 (c : Rational.t curve, p : IntInf.int) : IntPoly.t option =
    if IntInf.> (p, IntInf.fromInt 2000000) then
      MathError.raiseError (MathError.Budget, "Hyperell.charPoly",
        "prime exceeds genus-2 point-counting budget (2000000)")
    else if IntInf.< (p, IntInf.fromInt 67) then NONE
    else
      let
        val fRat = RatPoly.scale (Rational.make (oneI, fourI), ratCurveToF c)
        val () =
          if Vector.foldl (fn (q, ok) => ok andalso IntInf.rem (Rational.den q, p) <> zeroI)
               true (RatPoly.toCoeffs fRat) then ()
          else
            MathError.raiseError (MathError.Domain, "Hyperell.charPoly",
              "curve must be p-adically integral")
        val fZ = Vector.tabulate (7, fn i =>
          let val q = RatPoly.coeff (fRat, i)
          in modPos (IntInf.* (Rational.num q, invModP ("charPoly", Rational.den q, p)), p) end)
        val fpCtx : IntInf.int RingCtx.field_ctx = {
          ring = {
            name = "Fp",
            isCommutative = true,
            characteristic = p,
            zero = zeroI,
            one = oneI,
            isZero = fn x => modPos (x, p) = zeroI,
            equal = fn (a, b) => modPos (a, p) = modPos (b, p),
            compare = fn (a, b) => IntInf.compare (modPos (a, p), modPos (b, p)),
            toString = IntInf.toString,
            add = fn (a, b) => modPos (IntInf.+ (a, b), p),
            sub = fn (a, b) => modPos (IntInf.- (a, b), p),
            neg = fn a => modPos (IntInf.~ a, p),
            mul = fn (a, b) => modPos (IntInf.* (a, b), p),
            fromInt = fn n => modPos (n, p),
            invOpt = fn x =>
              let val r = modPos (x, p)
              in if r = zeroI then NONE else SOME (invModP ("Fp", r, p)) end
          },
          inv = fn x => invModP ("Fp", modPos (x, p), p),
          divF = fn (a, b) => modPos (IntInf.* (a, invModP ("Fp", modPos (b, p), p)), p),
          fromRational = fn q =>
            modPos (IntInf.* (Rational.num q, invModP ("Fp", Rational.den q, p)), p)
        }
        val rFp = #ring fpCtx
        val fOrig = PolyCtx.normalize rFp fZ
        val dOrig = PolyCtx.degree fOrig
      in
        if dOrig < 5 orelse dOrig > 6 then NONE
        else
          let
            val bigN = IntInf.quot (IntInf.- (p, oneI), twoI)
            val np1 = modPos (IntInf.+ (bigN, oneI), p)
            (* Compute ([x^{mLim-1}] poly^N, [x^{mLim}] poly^N) mod p in O(mLim) time and O(1) space
               using a sliding window and Montgomery batch inversion (requires poly[0] <> 0 and mLim < p) *)
            fun coeffPair (poly : IntInf.int vector, mLim : int) : IntInf.int * IntInf.int =
              let
                val deg = Vector.length poly - 1
                val p0 = Vector.sub (poly, 0)
                val invP0 = invModP ("cartierManin", p0, p)
                val c0 = modPowInf (p0, bigN, p)
              in
                if mLim <= 0 then (zeroI, c0)
                else
                  let
                    val wLen = deg + 1
                    val win = Array.array (wLen, zeroI)
                    val () = Array.update (win, 0, c0)
                    val pref = Array.array (256, oneI)
                    val invs = Array.array (256, oneI)
                    fun chunk k =
                      if k > mLim then ()
                      else
                        let
                          val b = Int.min (256, mLim - k + 1)
                          val () = Array.update (pref, 0, modPos (IntInf.fromInt k, p))
                          fun fillPref i =
                            if i >= b then ()
                            else
                              let
                                val prev = Array.sub (pref, i - 1)
                                val cur = modPos (IntInf.* (prev, IntInf.fromInt (k + i)), p)
                              in
                                Array.update (pref, i, cur);
                                fillPref (i + 1)
                              end
                          val () = fillPref 1
                          val invAll0 = invModP ("cartierManin", Array.sub (pref, b - 1), p)
                          fun fillInv (i, invAll) =
                            if i <= 0 then Array.update (invs, 0, invAll)
                            else
                              let
                                val invI = modPos (IntInf.* (invAll, Array.sub (pref, i - 1)), p)
                                val invNext = modPos (IntInf.* (invAll, IntInf.fromInt (k + i)), p)
                              in
                                Array.update (invs, i, invI);
                                fillInv (i - 1, invNext)
                              end
                          val () = fillInv (b - 1, invAll0)
                          fun stepChunk i =
                            if i >= b then ()
                            else
                              let
                                val ki = k + i
                                val kiInf = IntInf.fromInt ki
                                val lim = Int.min (deg, ki)
                                fun sumJ (j, acc) =
                                  if j > lim then acc
                                  else
                                    let val pj = Vector.sub (poly, j) in
                                      if pj = zeroI then sumJ (j + 1, acc)
                                      else
                                        let
                                          val coef = modPos (IntInf.- (IntInf.* (np1, IntInf.fromInt j), kiInf), p)
                                          val prevC = Array.sub (win, (ki - j) mod wLen)
                                          val term = modPos (IntInf.* (modPos (IntInf.* (coef, pj), p), prevC), p)
                                        in
                                          sumJ (j + 1, modPos (IntInf.+ (acc, term), p))
                                        end
                                    end
                                val sVal = sumJ (1, zeroI)
                                val ck = modPos (IntInf.* (modPos (IntInf.* (sVal, invP0), p), Array.sub (invs, i)), p)
                              in
                                Array.update (win, ki mod wLen, ck);
                                stepChunk (i + 1)
                              end
                          val () = stepChunk 0
                        in
                          chunk (k + b)
                        end
                    val () = chunk 1
                  in
                    (Array.sub (win, (mLim - 1) mod wLen), Array.sub (win, mLim mod wLen))
                  end
              end

            val (cPm2, cPm1) =
              if Vector.sub (fOrig, 0) <> zeroI then
                coeffPair (fOrig, IntInf.toInt (IntInf.- (p, oneI)))
              else
                let
                  val gPoly = Vector.tabulate (dOrig, fn i => Vector.sub (fOrig, i + 1))
                in
                  coeffPair (gPoly, IntInf.toInt bigN)
                end
            val hPoly = Vector.tabulate (dOrig + 1, fn i => Vector.sub (fOrig, dOrig - i))
            val kTop = IntInf.toInt (IntInf.- (IntInf.* (IntInf.fromInt dOrig, bigN),
                                               IntInf.- (IntInf.* (twoI, p), twoI)))
            val (c2pm1, c2pm2) = coeffPair (hPoly, kTop)
            val trM = modPos (IntInf.+ (cPm1, c2pm2), p)
            val detM = modPos (IntInf.- (IntInf.* (cPm1, c2pm2), IntInf.* (cPm2, c2pm1)), p)
            (* Since p >= 67, 4*sqrt(p) < p/2, so a1 is uniquely determined by trM mod p *)
            val a1 = if IntInf.<= (trM, IntInf.quot (p, twoI)) then trM else IntInf.- (trM, p)
            val baseOrd = IntInf.+ (IntInf.+ (IntInf.* (p, p), oneI),
                                    IntInf.~ (IntInf.* (IntInf.+ (p, oneI), a1)))
            val a1Sq = IntInf.* (a1, a1)
            val twoP = IntInf.* (twoI, p)
            val sqrtP = #1 (MathBits.sqrtInt p)
            val a2Min = IntInf.- (IntInf.- (IntInf.* (twoI, IntInf.* (IntInf.abs a1, sqrtP)), twoP), twoI)
            val a2Max = IntInf.+ (IntInf.+ (twoP, IntInf.quot (a1Sq, fourI)), oneI)
            val rem0 = modPos (IntInf.- (detM, a2Min), p)
            fun buildA2 (cur, acc) =
              if IntInf.> (cur, a2Max) then List.rev acc
              else buildA2 (IntInf.+ (cur, p), cur :: acc)
            val mCands0 = List.filter (fn m => IntInf.> (m, zeroI))
              (List.map (fn a2 => IntInf.+ (baseOrd, a2)) (buildA2 (IntInf.+ (a2Min, rem0), [])))

            fun sqrtModP (a : IntInf.int) : IntInf.int option =
              let val r = modPos (a, p) in
                if r = zeroI then SOME zeroI
                else if legendre (r, p) <> 1 then NONE
                else if IntInf.rem (p, fourI) = threeI then
                  SOME (modPowInf (r, IntInf.quot (IntInf.+ (p, oneI), fourI), p))
                else
                  let
                    fun split2 (m, s) =
                      if IntInf.rem (m, twoI) = zeroI then split2 (IntInf.quot (m, twoI), s + 1)
                      else (m, s)
                    val (q, s) = split2 (IntInf.- (p, oneI), 0)
                    fun findZ z = if legendre (z, p) = ~1 then z else findZ (IntInf.+ (z, oneI))
                    val z = findZ twoI
                    fun loop (m, cVal, t, rv) =
                      if t = oneI then rv
                      else
                        let
                          fun findI (i, tp) =
                            if tp = oneI then i
                            else findI (i + 1, modPos (IntInf.* (tp, tp), p))
                          val i = findI (1, modPos (IntInf.* (t, t), p))
                          val b = modPowInf (cVal, powInf (twoI, m - i - 1), p)
                          val b2 = modPos (IntInf.* (b, b), p)
                        in
                          loop (i, b2, modPos (IntInf.* (t, b2), p), modPos (IntInf.* (rv, b), p))
                        end
                  in
                    SOME (loop (s, modPowInf (z, q, p), modPowInf (r, q, p),
                                modPowInf (r, IntInf.quot (IntInf.+ (q, oneI), twoI), p)))
                  end
              end

            fun pMakeMonic u =
              if Vector.length u = 0 then u
              else
                let
                  val lc = Vector.sub (u, Vector.length u - 1)
                  val invLc = #inv fpCtx lc
                in
                  Vector.map (fn cv => modPos (IntInf.* (cv, invLc), p)) u
                end

            (* Filter candidate Jacobian orders on curve y^2 = fIn(x) (odd or even degree) *)
            fun filterOnCurve (fIn : IntInf.int vector, cands : IntInf.int list, shift : IntInf.int)
                  : IntInf.int list =
              if List.length cands <= 1 then cands
              else
                let
                  fun scanPts (x, rootOpt, sqOpt) =
                    if IntInf.>= (x, p) then (rootOpt, sqOpt)
                    else
                      let val fx = PolyCtx.eval rFp (fIn, x) in
                        if fx = zeroI then (SOME x, sqOpt)
                        else if Option.isSome sqOpt andalso IntInf.> (x, IntInf.fromInt 40) then
                          (rootOpt, sqOpt)
                        else if not (Option.isSome sqOpt) andalso legendre (fx, p) = 1 then
                          scanPts (IntInf.+ (x, oneI), rootOpt, SOME x)
                        else
                          scanPts (IntInf.+ (x, oneI), rootOpt, sqOpt)
                      end
                  val (fPoly, leadSqrtOpt) =
                    if PolyCtx.degree fIn = 5 then (fIn, NONE)
                    else
                      let val (rootOpt, sqOpt) = scanPts (zeroI, NONE, NONE) in
                        case rootOpt of
                          SOME x0 => (pSubstHomog fpCtx (fIn, 6, x0, oneI, oneI, zeroI), NONE)
                        | NONE =>
                            (case sqOpt of
                               SOME x0 =>
                                 let
                                   val f6 = pSubstHomog fpCtx (fIn, 6, x0, oneI, oneI, zeroI)
                                 in
                                   (f6, sqrtModP (Vector.sub (f6, 6)))
                                 end
                             | NONE => (fIn, sqrtModP (Vector.sub (fIn, 6))))
                      end
                  val isOdd = PolyCtx.degree fPoly = 5
                in
                  if not isOdd andalso not (Option.isSome leadSqrtOpt) then cands
                  else
                    let
                      val sBalVec =
                        case leadSqrtOpt of
                          NONE => Vector.fromList []
                        | SOME cv =>
                            let
                              fun fAt i = if i < Vector.length fPoly then Vector.sub (fPoly, i) else zeroI
                              val f5 = fAt 5 and f4 = fAt 4 and f3 = fAt 3
                              val inv2c = #inv fpCtx (modPos (IntInf.* (twoI, cv), p))
                              val s2 = modPos (IntInf.* (f5, inv2c), p)
                              val s1 = modPos (IntInf.* (IntInf.- (f4, IntInf.* (s2, s2)), inv2c), p)
                              val s0 = modPos (IntInf.* (IntInf.- (f3, IntInf.* (twoI, IntInf.* (s2, s1))), inv2c), p)
                            in
                              PolyCtx.normalize rFp (Vector.fromList [s0, s1, s2, cv])
                            end
                      val negSBalVec = PolyCtx.neg rFp sBalVec
                      val cLeadVal = case leadSqrtOpt of SOME cv => cv | NONE => zeroI
                      val negCLeadVal = modPos (IntInf.~ cLeadVal, p)
                      fun cantorReduce (u, v, w) =
                        if isOdd then
                          if PolyCtx.degree u <= 2 then (pMakeMonic u, v, 0)
                          else
                            let
                              val num = PolyCtx.sub rFp (fPoly, PolyCtx.mul rFp (v, v))
                              val (u', _) = PolyCtx.divRem fpCtx (num, u)
                              val u'' = pMakeMonic u'
                              val (_, v') = PolyCtx.divRem fpCtx (PolyCtx.neg rFp v, u'')
                            in
                              cantorReduce (u'', v', 0)
                            end
                        else
                          let val du = PolyCtx.degree u in
                            if du <= 2 andalso w >= 0 andalso w <= 2 - du then
                              (pMakeMonic u, v, w)
                            else
                              let
                                val uMon = pMakeMonic u
                                val vStar =
                                  if du >= 4 then
                                    let val (_, vr) = PolyCtx.divRem fpCtx (v, uMon) in vr end
                                  else if du = 3 orelse w < 0 then
                                    let val (_, rem) = PolyCtx.divRem fpCtx (PolyCtx.sub rFp (sBalVec, v), uMon)
                                    in PolyCtx.sub rFp (sBalVec, rem) end
                                  else
                                    let val (_, rem) = PolyCtx.divRem fpCtx (PolyCtx.sub rFp (negSBalVec, v), uMon)
                                    in PolyCtx.sub rFp (negSBalVec, rem) end
                                val diff = PolyCtx.sub rFp (fPoly, PolyCtx.mul rFp (vStar, vStar))
                                val dr = PolyCtx.degree diff
                                val (uNext, _) = PolyCtx.divRem fpCtx (diff, uMon)
                                val uNextMon = pMakeMonic uNext
                                val duNext = PolyCtx.degree uNextMon
                                val (_, vNext) = PolyCtx.divRem fpCtx (PolyCtx.neg rFp vStar, uNextMon)
                                val pMinus =
                                  if PolyCtx.degree vStar < 3 then 3
                                  else
                                    let val lv = Vector.sub (vStar, 3) in
                                      if lv = cLeadVal then 3
                                      else if lv = negCLeadVal then dr - 3
                                      else 3
                                    end
                              in
                                cantorReduce (uNextMon, vNext, w + pMinus - duNext)
                              end
                          end
                      fun cantorAdd ((u1, v1, w1), (u2, v2, w2)) =
                        let
                          val {g = d1, u = e1, v = e2} = PolyCtx.gcdExt fpCtx (u1, u2)
                          val (d, c1, c2, c3) =
                            if PolyCtx.degree d1 = 0 then (d1, e1, e2, Vector.fromList [])
                            else
                              let val {g = d2, u = c12, v = c3'} = PolyCtx.gcdExt fpCtx (d1, PolyCtx.add rFp (v1, v2))
                              in (d2, PolyCtx.mul rFp (c12, e1), PolyCtx.mul rFp (c12, e2), c3') end
                          val degD = PolyCtx.degree d
                          val (u, _) = PolyCtx.divRem fpCtx (PolyCtx.mul rFp (u1, u2), PolyCtx.mul rFp (d, d))
                          val t1 = PolyCtx.mul rFp (PolyCtx.mul rFp (c1, u1), v2)
                          val t2 = PolyCtx.mul rFp (PolyCtx.mul rFp (c2, u2), v1)
                          val t3 = PolyCtx.mul rFp (c3, PolyCtx.add rFp (PolyCtx.mul rFp (v1, v2), fPoly))
                          val (vQ, _) = PolyCtx.divRem fpCtx (PolyCtx.add rFp (t1, PolyCtx.add rFp (t2, t3)), d)
                          val (_, v) = PolyCtx.divRem fpCtx (vQ, u)
                          val wSum = if isOdd then 0 else w1 + w2 + degD
                        in
                          cantorReduce (u, v, wSum)
                        end
                      val idDiv = (Vector.fromList [oneI], Vector.fromList [], 0)
                      fun cantorMul (dv, n) =
                        let
                          fun go (base, k, acc) =
                            if IntInf.<= (k, zeroI) then acc
                            else
                              let val acc' = if IntInf.andb (k, oneI) <> zeroI then cantorAdd (acc, base) else acc
                              in if k = oneI then acc'
                                 else go (cantorAdd (base, base), IntInf.~>> (k, 0w1), acc') end
                        in
                          if IntInf.<= (n, zeroI) then idDiv else go (dv, n, idDiv)
                        end
                      fun gatherSingle (x, k, acc) =
                        if k <= 0 orelse IntInf.>= (x, p) then List.rev acc
                        else
                          case sqrtModP (PolyCtx.eval rFp (fPoly, x)) of
                            NONE => gatherSingle (IntInf.+ (x, oneI), k, acc)
                          | SOME y =>
                              if y = zeroI then gatherSingle (IntInf.+ (x, oneI), k, acc)
                              else
                                let
                                  val u = PolyCtx.normalize rFp (Vector.fromList [modPos (IntInf.~ x, p), oneI])
                                  val v = PolyCtx.normalize rFp (Vector.fromList [y])
                                in
                                  gatherSingle (IntInf.+ (x, oneI), k - 1, (u, v, 0) :: acc)
                                end
                      val singles = gatherSingle (zeroI, 12, [])
                      fun pairSums [] = []
                        | pairSums [_] = []
                        | pairSums (a :: b :: rest) = cantorAdd (a, b) :: pairSums rest
                      val testDivs = pairSums singles @ singles
                      fun applyDivs ([], cs) = cs
                        | applyDivs (dv :: dvs, cs) =
                            if List.length cs <= 1 then cs
                            else
                              let
                                val cs' = List.filter (fn m =>
                                  let val mEff = IntInf.+ (m, shift) in
                                    IntInf.> (mEff, zeroI) andalso cantorMul (dv, mEff) = idDiv
                                  end) cs
                              in
                                applyDivs (dvs, cs')
                              end
                    in
                      applyDivs (testDivs, cands)
                    end
                end

            val mCands1 = filterOnCurve (fOrig, mCands0, zeroI)
            val mCandsFinal =
              if List.length mCands1 <= 1 then mCands1
              else
                let
                  fun findNonRes d = if legendre (d, p) = ~1 then d else findNonRes (IntInf.+ (d, oneI))
                  val dNr = findNonRes twoI
                  val fTwist = PolyCtx.normalize rFp (Vector.map (fn cv => modPos (IntInf.* (dNr, cv), p)) fOrig)
                  val shiftTw = IntInf.* (twoI, IntInf.* (IntInf.+ (p, oneI), a1))
                in
                  filterOnCurve (fTwist, mCands1, shiftTw)
                end
          in
            case mCandsFinal of
              [mBest] =>
                let
                  val a2Best = IntInf.- (mBest, baseOrd)
                  val negA1 = IntInf.~ a1
                  val a3 = IntInf.* (p, negA1)
                  val a4 = IntInf.* (p, p)
                in
                  SOME (IntPoly.fromCoeffs (Vector.fromList [a4, a3, a2Best, negA1, oneI]))
                end
            | _ => NONE
          end
      end

  fun charPoly (c : Rational.t curve, p : IntInf.int) : IntPoly.t =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Hyperell.charPoly", "modulus must be prime")
    else
      let
        val g = genus c
        val () =
          if g < 1 then
            MathError.raiseError (MathError.Domain, "Hyperell.charPoly", "genus must be >= 1")
          else ()
        val discVal = discQ c
        val () =
          if Rational.isZero discVal orelse valRat (discVal, p) <> SOME 0 then
            MathError.raiseError (MathError.Domain, "Hyperell.charPoly",
              "curve must have good reduction at p")
          else ()
        fun runKedlaya () : IntPoly.t =
          let
            val fRatNorm = RatPoly.scale (Rational.make (oneI, fourI), ratCurveToF c)
            val dF = RatPoly.degree fRatNorm
            val leadBad =
              (dF = 2 * g + 2) andalso
              (case valRat (RatPoly.lead fRatNorm, p) of SOME v => v >= 1 | NONE => true)
            val cWork =
              if not leadBad then c
              else
                let
                  val fCoeffsRat = RatPoly.toCoeffs fRatNorm
                  val () =
                    if Vector.foldl (fn (q, ok) => ok andalso IntInf.rem (Rational.den q, p) <> zeroI)
                         true fCoeffsRat then ()
                    else
                      MathError.raiseError (MathError.Domain, "Hyperell.charPoly",
                        "curve must be p-adically integral")
                  val fModVec = Vector.map (fn q =>
                    Rational.fromIntInf (modPos (IntInf.* (Rational.num q,
                      invModP ("charPoly", Rational.den q, p)), p))) fCoeffsRat
                  fun trimRatVec v =
                    let
                      fun go k =
                        if k < 0 then Vector.fromList []
                        else if not (Rational.isZero (Vector.sub (v, k))) then
                          Vector.tabulate (k + 1, fn i => Vector.sub (v, i))
                        else go (k - 1)
                    in go (Vector.length v - 1) end
                in
                  {p = trimRatVec fModVec, q = Vector.fromList []}
                end
            val binomMax = IntInf.toInt (Rational.num (binomRat (2 * g, g)))
            val halfPowP =
              let
                val base = powInf (p, g div 2)
              in
                if g mod 2 = 0 then base
                else IntInf.* (base, #1 (MathBits.sqrtInt p) + oneI)
              end
            val boundMax = IntInf.* (IntInf.fromInt (2 * binomMax), halfPowP)
            fun findPrec (rp, pw) =
              if IntInf.> (pw, boundMax) then rp
              else findPrec (rp + 1, IntInf.* (pw, p))
            val needPrec = Int.max (2, findPrec (1, p))
            fun valFact (k, acc) =
              if k > g then acc
              else
                let val vk = case valInt (IntInf.fromInt k, p) of SOME v => v | NONE => 0
                in valFact (k + 1, acc + vk) end
            val vpGFact = valFact (1, 0)
            val frobPrec = needPrec + vpGFact + 2
            val frob = padicFrobenius (cWork, p, frobPrec)
            val pf = Padic.makeField p
            val topCoeffs = padicCharPolyTopHalf (pf, frobPrec, frob, g)
            val aArr = Array.array (2 * g + 1, zeroI)
            val () = Array.update (aArr, 0, oneI)
            val () =
              let fun fillTop k =
                if k > g then ()
                else
                  (Array.update (aArr, k, centerLiftPadic (pf, Vector.sub (topCoeffs, k), p, needPrec + 1));
                   fillTop (k + 1))
              in fillTop 1 end
            val () =
              let fun fillBot k =
                if k > 2 * g then ()
                else
                  (Array.update (aArr, k, IntInf.* (powInf (p, k - g), Array.sub (aArr, 2 * g - k)));
                   fillBot (k + 1))
              in fillBot (g + 1) end
          in
            IntPoly.fromCoeffs (Vector.tabulate (2 * g + 1, fn i => Array.sub (aArr, 2 * g - i)))
          end
      in
        if p = twoI then
          (* Direct point counting over F_{2^k} for k = 1..g *)
          let
            val () =
              if g > 20 then
                MathError.raiseError (MathError.Budget, "Hyperell.charPoly",
                  "genus exceeds p=2 point-counting budget (20)")
              else ()
            val pC = #p c and qC = #q c
            val () =
              if Vector.foldl (fn (q, ok) => ok andalso IntInf.rem (Rational.den q, twoI) <> zeroI) true pC
                 andalso Vector.foldl (fn (q, ok) => ok andalso IntInf.rem (Rational.den q, twoI) <> zeroI) true qC
              then ()
              else
                MathError.raiseError (MathError.Domain, "Hyperell.charPoly",
                  "curve must be 2-adically integral")
            fun evalMod2 (v : Rational.t vector, ff : FiniteField.field, x : FiniteField.elt) : FiniteField.elt =
              let
                fun go (i, acc) =
                  if i < 0 then acc
                  else
                    let
                      val qi = Vector.sub (v, i)
                      val bit = if IntInf.rem (Rational.num qi, twoI) = zeroI then FiniteField.zero ff
                                else FiniteField.one ff
                    in
                      go (i - 1, FiniteField.add (ff, FiniteField.mul (ff, acc, x), bit))
                    end
              in
                go (Vector.length v - 1, FiniteField.zero ff)
              end
            val sks = Array.array (g + 1, zeroI)
            val () =
              let
                fun loopK k =
                  if k > g then ()
                  else
                    let
                      val ff = FiniteField.init (twoI, k)
                      val qkInt = IntInf.toInt (powInf (twoI, k))
                      fun loopElts (idx, acc) =
                        if idx >= qkInt then acc
                        else
                          let
                            val coeffs = Vector.tabulate (k, fn j =>
                              if Int.mod (idx div (IntInf.toInt (powInf (twoI, j))), 2) = 1
                              then oneI else zeroI)
                            val xv = FiniteField.fromCoeffs (ff, coeffs)
                            val qx = evalMod2 (qC, ff, xv)
                            val px = evalMod2 (pC, ff, xv)
                            val nRoots =
                              if FiniteField.isZero qx then 1
                              else
                                let
                                  val invQ = FiniteField.inv (ff, qx)
                                  val rhs = FiniteField.mul (ff, px, FiniteField.mul (ff, invQ, invQ))
                                  val tr = FiniteField.trace (ff, rhs)
                                in
                                  if tr = zeroI then 2 else 0
                                end
                          in
                            loopElts (idx + 1, acc + nRoots)
                          end
                      val cntAff = loopElts (0, 0)
                      val qTop = if g + 1 < Vector.length qC andalso
                                    IntInf.rem (Rational.num (Vector.sub (qC, g + 1)), twoI) <> zeroI
                                 then 1 else 0
                      val pTop = if 2 * g + 2 < Vector.length pC andalso
                                    IntInf.rem (Rational.num (Vector.sub (pC, 2 * g + 2)), twoI) <> zeroI
                                 then 1 else 0
                      val nInf =
                        if qTop = 0 then 1
                        else if pTop = 0 then 2
                        else if k mod 2 = 0 then 2
                        else 0
                      val nk = IntInf.fromInt (cntAff + nInf)
                      val qk = powInf (twoI, k)
                      val sk = IntInf.- (IntInf.+ (qk, oneI), nk)
                    in
                      Array.update (sks, k, sk);
                      loopK (k + 1)
                    end
              in
                loopK 1
              end
            val aArr = Array.array (2 * g + 1, zeroI)
            val () = Array.update (aArr, 0, oneI)
            val () =
              let
                fun fillA k =
                  if k > g then ()
                  else
                    let
                      fun sumJ (j, acc) =
                        if j > k then acc
                        else sumJ (j + 1, IntInf.+ (acc, IntInf.* (Array.sub (aArr, k - j), Array.sub (sks, j))))
                      val ak = IntInf.quot (IntInf.~ (sumJ (1, zeroI)), IntInf.fromInt k)
                    in
                      Array.update (aArr, k, ak);
                      fillA (k + 1)
                    end
              in
                fillA 1
              end
            val () =
              let
                fun fillMirror k =
                  if k > 2 * g then ()
                  else
                    (Array.update (aArr, k, IntInf.* (powInf (twoI, k - g), Array.sub (aArr, 2 * g - k)));
                     fillMirror (k + 1))
              in
                fillMirror (g + 1)
              end
          in
            IntPoly.fromCoeffs (Vector.tabulate (2 * g + 1, fn i => Array.sub (aArr, 2 * g - i)))
          end
        else if g = 2 andalso IntInf.> (p, IntInf.fromInt 150) then
          (case cantorCharPolyG2 (c, p) of
             SOME poly => poly
           | NONE => runKedlaya ())
        else
          runKedlaya ()
      end

  fun genus2CharPoly (c : Rational.t curve, p : IntInf.int) : IntPoly.t =
    if genus c <> 2 then
      MathError.raiseError (MathError.Domain, "Hyperell.genus2CharPoly", "curve must have genus 2")
    else
      charPoly (c, p)

  (* ---- Molin-Neurohr Complex Big Period Matrices (`periods`) ---- *)

  fun periods (prec : int) (c : ComplexBall.t curve) : BallLinAlg.complex_mat =
    if prec < 16 then
      MathError.raiseError (MathError.Precision, "Hyperell.periods", "prec must be >= 16")
    else if prec > 4096 then
      MathError.raiseError (MathError.Budget, "Hyperell.periods", "prec exceeds periods budget (4096)")
    else
      let
        val g = genus c
        val () =
          if g < 1 then
            MathError.raiseError (MathError.Domain, "Hyperell.periods", "genus must be >= 1")
          else if g > 12 then
            MathError.raiseError (MathError.Budget, "Hyperell.periods", "genus exceeds periods budget (12)")
          else ()
        val wp = prec + 48
        val cCtx : ComplexBall.t RingCtx.field_ctx = {
          ring = {
            name = "C",
            isCommutative = true,
            characteristic = zeroI,
            zero = ComplexBall.zero,
            one = ComplexBall.one,
            isZero = ComplexBall.isZero,
            equal = fn (a, b) => ComplexBall.eq (a, b) = RealBall.SurelyTrue,
            compare = fn _ => EQUAL,
            toString = fn z => ComplexBall.toBallString (10, z),
            add = ComplexBall.add wp,
            sub = ComplexBall.sub wp,
            neg = ComplexBall.neg,
            mul = ComplexBall.mul wp,
            fromInt = ComplexBall.fromIntInf,
            invOpt = fn z => if ComplexBall.containsZero z then NONE else SOME (ComplexBall.inv wp z)
          },
          inv = ComplexBall.inv wp,
          divF = ComplexBall.divide wp,
          fromRational = ComplexBall.fromRational wp
        }
        val cr = #ring cCtx
        val fourC = ComplexBall.fromInt 4
        val fPoly = PolyCtx.add cr (pScale cCtx (fourC, #p c), PolyCtx.mul cr (#q c, #q c))
        val fNorm = pScale cCtx (ComplexBall.fromRational wp (Rational.make (oneI, fourI)), fPoly)
        val degF = PolyCtx.degree fNorm
        val () =
          if degF < 2 * g + 1 orelse degF > 2 * g + 2 then
            MathError.raiseError (MathError.Domain, "Hyperell.periods", "invalid degree for genus")
          else ()
        val isOdd = (degF = 2 * g + 1)
        val rootsRaw = PolyFactor.rootsComplexBall wp fNorm
        (* If odd degree, pick shift x0 away from all roots and transform x = x0 + 1/u -> degree 2g+2 *)
        val (fEven, basisT) =
          if not isOdd then
            (fNorm, Vector.tabulate (g, fn i => Vector.tabulate (g, fn j =>
              if i = j then ComplexBall.one else ComplexBall.zero)))
          else
            let
              val maxRe = List.foldl (fn (r, m) =>
                Real.max (m, RealBall.toReal (ComplexBall.re r))) 0.0 rootsRaw
              val () =
                if not (Real.isFinite maxRe) then
                  MathError.raiseError (MathError.Singular, "Hyperell.periods", "non-finite branch point")
                else ()
              val x0 = ComplexBall.fromIntInf (IntInf.+ (BigFloat.ceil (BigFloat.fromRealExact maxRe), twoI))
              (* fEven(u) = u^{2g+2} * fNorm(x0 + 1/u) = pSubstHomog(fNorm, 2g+2, x0, 1, 1, 0) *)
              val fEv = pSubstHomog cCtx (fNorm, 2 * g + 2, x0, ComplexBall.one, ComplexBall.one, ComplexBall.zero)
              (* Transform matrix T: omega_j(x) = -sum_{m=0}^j binom(j,m)*x0^{j-m}*u^{g-1-m} du/(2Y) *)
              val tMat = Vector.tabulate (g, fn j =>
                Vector.tabulate (g, fn k =>
                  let val m = g - 1 - k in
                    if m < 0 orelse m > j then ComplexBall.zero
                    else
                      let
                        val b = ComplexBall.fromRational wp (binomRat (j, m))
                        val xp = ComplexBall.powInt wp (x0, IntInf.fromInt (j - m))
                      in
                        ComplexBall.neg (ComplexBall.mul wp (b, xp))
                      end
                  end))
            in
              (fEv, tMat)
            end
        val dEven = 2 * g + 2
        val rootsEvenInit =
          if not isOdd then rootsRaw
          else PolyFactor.rootsComplexBall wp fEven
        (* Refine each simple root of fEven to full wp bits via Newton + Smith/Krawczyk disk *)
        fun evalPolyDeriv (p : ComplexBall.t PolyCtx.poly, z : ComplexBall.t) : ComplexBall.t * ComplexBall.t =
          let
            val n = Vector.length p - 1
            fun go (i, v, dv) =
              if i < 0 then (v, dv)
              else
                let
                  val ci = Vector.sub (p, i)
                  val dv' = ComplexBall.add wp (ComplexBall.mul wp (dv, z), v)
                  val v' = ComplexBall.add wp (ComplexBall.mul wp (v, z), ci)
                in
                  go (i - 1, v', dv')
                end
          in
            go (n, ComplexBall.zero, ComplexBall.zero)
          end
        fun refineRoot (z0 : ComplexBall.t) : ComplexBall.t =
          let
            fun stripMid z =
              ComplexBall.rect (
                RealBall.fromBigFloat (RealBall.mid (ComplexBall.re z)),
                RealBall.fromBigFloat (RealBall.mid (ComplexBall.im z)))
            fun newton (k, z) =
              if k >= 6 then z
              else
                let
                  val zm = stripMid z
                  val (fz, dfz) = evalPolyDeriv (fEven, zm)
                in
                  if ComplexBall.containsZero dfz then z
                  else newton (k + 1, ComplexBall.sub wp (zm, ComplexBall.divide wp (fz, dfz)))
                end
            val zRef = stripMid (newton (0, z0))
            val (fz, dfz) = evalPolyDeriv (fEven, zRef)
          in
            if ComplexBall.containsZero dfz then z0
            else
              let
                val step = ComplexBall.abs wp (ComplexBall.divide wp (fz, dfz))
                val rad = RealBall.mul wp (RealBall.fromInt (2 * dEven), step)
                val errMag = RealBall.rad (RealBall.union wp (rad, RealBall.neg rad))
              in
                ComplexBall.addError (zRef, errMag)
              end
          end
        val rootsEven0 = List.map refineRoot rootsEvenInit
        val () =
          if List.length rootsEven0 <> dEven then
            MathError.raiseError (MathError.Singular, "Hyperell.periods",
              "curve is singular or has repeated branch points")
          else ()
        fun sqrtSafeW (w : int) (z : ComplexBall.t) : ComplexBall.t =
          if BigFloat.sign (RealBall.mid (ComplexBall.re z)) < 0
             andalso RealBall.containsZero (ComplexBall.im z) then
            ComplexBall.mulI (ComplexBall.sqrt w (ComplexBall.neg z))
          else
            ComplexBall.sqrt w z
        val sqrtSafe = sqrtSafeW wp
        val leadEven = pCoeff cCtx (fEven, dEven)
        val sqrtLead = sqrtSafe leadEven
        fun cmpRoot (a : ComplexBall.t, b : ComplexBall.t) : bool =
          let
            val ar = RealBall.toReal (ComplexBall.re a)
            val br = RealBall.toReal (ComplexBall.re b)
          in
            if Real.< (ar, br - 1.0e~12) then true
            else if Real.> (ar, br + 1.0e~12) then false
            else Real.< (RealBall.toReal (ComplexBall.im a), RealBall.toReal (ComplexBall.im b))
          end
        fun sortRoots [] = []
          | sortRoots (x :: xs) =
              let val (lt, ge) = List.partition (fn y => cmpRoot (y, x)) xs
              in sortRoots lt @ [x] @ sortRoots ge end
        val rootsSorted = Vector.fromList (sortRoots rootsEven0)
        val piHalf = RealBall.mul2Exp (RealConst.pi wp, IntInf.fromInt ~1)
        val nGaussNodes = Int.max (32, prec)
        val gaussTab = BallAnalysis.intNumGaussInit wp (SOME nGaussNodes)
        val panelNodes = Int.max (32, prec div 2)
        val panelTab = BallAnalysis.intNumGaussInit wp (SOME panelNodes)
        val halfC = ComplexBall.inv wp (ComplexBall.fromInt 2)
        val twoC = ComplexBall.fromInt 2
        (* Compute segment integrals I_r[j] = int_{e_r}^{e_{r+1}} x^j dx / (2*sqrt(fEven(x))) *)
        fun integrateSegment (r : int) : ComplexBall.t vector =
          let
            val er = Vector.sub (rootsSorted, r)
            val er1 = Vector.sub (rootsSorted, r + 1)
            val mid = ComplexBall.mul wp (halfC, ComplexBall.add wp (er, er1))
            val halfDiff = ComplexBall.mul wp (halfC, ComplexBall.sub wp (er1, er))
            val others = List.filter (fn m => m <> r andalso m <> r + 1) (List.tabulate (dEven, fn i => i))
            val baseC = List.foldl (fn (m, acc) =>
              let val em = Vector.sub (rootsSorted, m)
                  val diff = ComplexBall.sub wp (mid, em)
              in ComplexBall.mul wp (acc, sqrtSafe diff) end) sqrtLead others
            val cMs = List.map (fn m =>
              let val em = Vector.sub (rootsSorted, m)
                  val diff = ComplexBall.sub wp (mid, em)
              in ComplexBall.divide wp (halfDiff, diff) end) others
            val maxCm = List.foldl (fn (cm, mx) =>
              Real.max (mx, RealBall.toReal (ComplexBall.abs 64 cm))) 0.0 cMs
            val () =
              if not (Real.isFinite maxCm) then
                MathError.raiseError (MathError.Singular, "Hyperell.periods", "repeated branch points")
              else ()
            val nPanels =
              if maxCm <= 0.4 then 1
              else if maxCm <= 2.0 then 8
              else if maxCm <= 10.0 then 16
              else Int.min (64, 4 * Real.ceil maxCm + 4)
            val denomPref = ComplexBall.mul wp (ComplexBall.mulI twoC, baseC)
            val negPiHalf = ComplexBall.fromRealBall (RealBall.neg piHalf)
            val posPiHalf = ComplexBall.fromRealBall piHalf
            fun integrand j w theta =
              let
                val sinT = ComplexElem.sin w theta
                val xVal = ComplexBall.add w (mid, ComplexBall.mul w (halfDiff, sinT))
                val prodSqrt = List.foldl (fn (cm, acc) =>
                  let
                    val wFactor = ComplexBall.add w (ComplexBall.one, ComplexBall.mul w (cm, sinT))
                  in
                    ComplexBall.mul w (acc, sqrtSafeW w wFactor)
                  end) ComplexBall.one cMs
                val xPow = if j = 0 then ComplexBall.one else ComplexBall.powInt w (xVal, IntInf.fromInt j)
              in
                ComplexBall.divide w (xPow, ComplexBall.mul w (denomPref, prodSqrt))
              end
          in
            Vector.tabulate (g, fn j =>
              if nPanels = 1 then
                #value (BallAnalysis.intNumGauss prec (integrand j, negPiHalf, posPiHalf, SOME gaussTab))
              else
                let
                  val piTotal = RealBall.mul2Exp (piHalf, oneI)
                  val stepR = RealBall.divide wp (piTotal, RealBall.fromInt nPanels)
                  fun sumPanels (k, acc) =
                    if k >= nPanels then acc
                    else
                      let
                        val aR = RealBall.add wp (RealBall.neg piHalf, RealBall.mul wp (RealBall.fromInt k, stepR))
                        val bR = if k + 1 = nPanels then piHalf
                                 else RealBall.add wp (RealBall.neg piHalf, RealBall.mul wp (RealBall.fromInt (k + 1), stepR))
                        val v = #value (BallAnalysis.intNumGauss prec
                          (integrand j, ComplexBall.fromRealBall aR, ComplexBall.fromRealBall bR, SOME panelTab))
                      in
                        sumPanels (k + 1, ComplexBall.add prec (acc, v))
                      end
                in
                  sumPanels (0, ComplexBall.zero)
                end)
          end
        val segs = Vector.tabulate (2 * g, fn r => integrateSegment r)
        (* Analytic continuation sign of sqrt(fEven) from segment r to segment r+1 around e_{r+1} *)
        val segSigns = Array.array (2 * g, 1)
        val () =
          let
            val piReal = RealBall.toReal (RealConst.pi 64)
            fun argReal (z : ComplexBall.t) : real =
              Math.atan2 (RealBall.toReal (ComplexBall.im z), RealBall.toReal (ComplexBall.re z))
            fun cwDelta (a1 : real, a2 : real) : real =
              let
                fun wrapNeg d =
                  if d > 0.0 then wrapNeg (d - 2.0 * piReal)
                  else if d <= ~(2.0 * piReal) then wrapNeg (d + 2.0 * piReal)
                  else d
              in
                wrapNeg (a2 - a1)
              end
            fun prodOtherSign (r : int) : int =
              let
                val er = Vector.sub (rootsSorted, r)
                val er1 = Vector.sub (rootsSorted, r + 1)
                val er2 = Vector.sub (rootsSorted, r + 2)
                val d1 = ComplexBall.sub wp (er, er1)
                val d2 = ComplexBall.sub wp (er2, er1)
                val ang1 = argReal d1
                val ang2 = argReal d2
                val deltaTheta = cwDelta (ang1, ang2)
                fun evalSegSqrt (segIdx : int, zPt : ComplexBall.t) : ComplexBall.t =
                  let
                    val ea = Vector.sub (rootsSorted, segIdx)
                    val eb = Vector.sub (rootsSorted, segIdx + 1)
                    val mid = ComplexBall.mul wp (halfC, ComplexBall.add wp (ea, eb))
                    val hd = ComplexBall.mul wp (halfC, ComplexBall.sub wp (eb, ea))
                    val t = ComplexBall.divide wp (ComplexBall.sub wp (zPt, mid), hd)
                    val others = List.filter (fn m => m <> segIdx andalso m <> segIdx + 1)
                      (List.tabulate (dEven, fn i => i))
                    val bC = List.foldl (fn (m, acc) =>
                      ComplexBall.mul wp (acc, sqrtSafe (ComplexBall.sub wp (mid, Vector.sub (rootsSorted, m)))))
                      sqrtLead others
                    val pS = List.foldl (fn (m, acc) =>
                      let val cm = ComplexBall.divide wp (hd, ComplexBall.sub wp (mid, Vector.sub (rootsSorted, m)))
                      in ComplexBall.mul wp (acc, sqrtSafe (ComplexBall.add wp (ComplexBall.one, ComplexBall.mul wp (cm, t)))) end)
                      bC others
                    val oneMinusT2 = ComplexBall.sub wp (ComplexBall.one, ComplexBall.sqr wp t)
                    val sqrt1mT2 = ComplexBall.mul wp (hd, sqrtSafe oneMinusT2)
                  in
                    ComplexBall.mul wp (ComplexBall.mulI sqrt1mT2, pS)
                  end
                val minOtherDist =
                  let
                    fun scanDist (m, best) =
                      if m >= dEven then best
                      else if m = r + 1 then scanDist (m + 1, best)
                      else
                        let val dm = RealBall.toReal (ComplexBall.abs 64 (ComplexBall.sub 64 (Vector.sub (rootsSorted, m), er1)))
                        in scanDist (m + 1, Real.min (best, dm)) end
                  in
                    scanDist (0, Real.min (RealBall.toReal (ComplexBall.abs 64 d1),
                                           RealBall.toReal (ComplexBall.abs 64 d2)))
                  end
                val epsMag = minOtherDist * 0.25
                val () =
                  if not (Real.isFinite epsMag) orelse epsMag <= 0.0 then
                    MathError.raiseError (MathError.Singular, "Hyperell.periods", "coincident branch points")
                  else ()
                val nSteps = 24
                val startPt = ComplexBall.add wp (er1, ComplexBall.fromRationalPair wp (
                  Option.valOf (Rational.fromRealExact (epsMag * Math.cos ang1)),
                  Option.valOf (Rational.fromRealExact (epsMag * Math.sin ang1))))
                val startSq = evalSegSqrt (r, startPt)
                fun stepProd (k, curAng, prodC) =
                  if k > nSteps then prodC
                  else
                    let
                      val frac = Real.fromInt k / Real.fromInt nSteps
                      val ang = ang1 + frac * deltaTheta
                      val zPt = ComplexBall.add wp (er1, ComplexBall.fromRationalPair wp (
                        Option.valOf (Rational.fromRealExact (epsMag * Math.cos ang)),
                        Option.valOf (Rational.fromRealExact (epsMag * Math.sin ang))))
                      val fVal = List.foldl (fn (m, acc) =>
                        ComplexBall.mul wp (acc, ComplexBall.sub wp (zPt, Vector.sub (rootsSorted, m))))
                        leadEven (List.tabulate (dEven, fn i => i))
                      val sq = sqrtSafe fVal
                      val (reP, imP) = cBallToReal prodC
                      val (reS, imS) = cBallToReal sq
                      val dot = reP * reS + imP * imS
                    in
                      stepProd (k + 1, ang, if dot < 0.0 then ComplexBall.neg sq else sq)
                    end
                val endSq = stepProd (1, ang1, startSq)
                val endPt = ComplexBall.add wp (er1, ComplexBall.fromRationalPair wp (
                  Option.valOf (Rational.fromRealExact (epsMag * Math.cos ang2)),
                  Option.valOf (Rational.fromRealExact (epsMag * Math.sin ang2))))
                val directSq = evalSegSqrt (r + 1, endPt)
                val (reE, imE) = cBallToReal endSq
                val (reD, imD) = cBallToReal directSq
              in
                if reE * reD + imE * imD >= 0.0 then 1 else ~1
              end
            fun fillSigns r =
              if r >= 2 * g - 1 then ()
              else
                let val s = Array.sub (segSigns, r) * prodOtherSign r
                in Array.update (segSigns, r + 1, s); fillSigns (r + 1) end
          in
            fillSigns 0
          end
        fun signedSeg r =
          let
            val v = Vector.sub (segs, r)
            val s = Array.sub (segSigns, r)
          in
            if s = 1 then v else Vector.map ComplexBall.neg v
          end
        (* Symplectic basis:
           a_k = 2 * signedSeg (2*k),  b_k = 2 * signedSeg (2*k + 1)
           A_k = sum_{i=0}^k a_i, B_k = b_k (actually: A_k = a_k, B_k = sum_{i=k}^{g-1} b_i -> check <A_i, B_j> = delta_ij) *)
        val aVecs = Vector.tabulate (g, fn k =>
          Vector.map (fn z => ComplexBall.mul wp (twoC, z)) (signedSeg (2 * k)))
        val bVecs = Vector.tabulate (g, fn k =>
          Vector.map (fn z => ComplexBall.mul wp (twoC, z)) (signedSeg (2 * k + 1)))
        val omega1Cols = Vector.tabulate (g, fn k =>
          Vector.tabulate (g, fn j =>
            let
              fun sumI (i, acc) =
                if i > k then acc
                else sumI (i + 1, ComplexBall.add wp (acc, Vector.sub (Vector.sub (aVecs, i), j)))
            in
              sumI (0, ComplexBall.zero)
            end))
        val omega2Cols = Vector.tabulate (g, fn k => Vector.sub (bVecs, k))
        (* Transform differential basis if odd degree *)
        fun applyBasisT (col : ComplexBall.t vector) : ComplexBall.t vector =
          if not isOdd then col
          else
            Vector.tabulate (g, fn i =>
              let
                val rowT = Vector.sub (basisT, i)
                fun go (k, acc) =
                  if k >= g then acc
                  else go (k + 1, ComplexBall.add wp (acc,
                    ComplexBall.mul wp (Vector.sub (rowT, k), Vector.sub (col, k))))
              in
                go (0, ComplexBall.zero)
              end)
        val o1ColsT = Vector.map applyBasisT omega1Cols
        val o2ColsT = Vector.map applyBasisT omega2Cols
        (* Check Im(Omega_1^-1 * Omega_2) positive definite; if negative definite, negate Omega_2 *)
        val o1Mat = BallLinAlg.complexFromLists (List.tabulate (g, fn i =>
          List.tabulate (g, fn k => Vector.sub (Vector.sub (o1ColsT, k), i))))
        val o2Mat = BallLinAlg.complexFromLists (List.tabulate (g, fn i =>
          List.tabulate (g, fn k => Vector.sub (Vector.sub (o2ColsT, k), i))))
        val o2FinalCols =
          case BallLinAlg.complexSolve wp (o1Mat, o2Mat) of
            NONE => o2ColsT
          | SOME tauMat =>
              let
                val imDiag = RealBall.toReal (ComplexBall.im (BallLinAlg.complexSub (tauMat, 0, 0)))
              in
                if imDiag < 0.0 then Vector.map (Vector.map ComplexBall.neg) o2ColsT
                else o2ColsT
              end
        fun roundOut z = ComplexBall.add prec (z, ComplexBall.zero)
        val rows = List.tabulate (g, fn i =>
          List.tabulate (g, fn k => roundOut (Vector.sub (Vector.sub (o1ColsT, k), i))) @
          List.tabulate (g, fn k => roundOut (Vector.sub (Vector.sub (o2FinalCols, k), i))))
      in
        BallLinAlg.complexMat rows
      end

  (* ---- Stoll's `ratPoints` Sieve ---- *)

  fun ratPoints (c : Rational.t curve, heightBound : IntInf.int) : Rational.t point list =
    if IntInf.< (heightBound, zeroI) then []
    else if IntInf.> (heightBound, IntInf.fromInt 1000000) then
      MathError.raiseError (MathError.Budget, "Hyperell.ratPoints",
        "heightBound exceeds search budget (1000000)")
    else
      let
        val fRat = ratCurveToF c
        val g = Int.max (0, genus c)
        val dHom = 2 * g + 2
        val (fPrim, denomF) = RatPoly.clearDenom fRat
        (* Extract squarefree multiplier mSqf from denomF * content(fPrim) *)
        val cF = IntPoly.content fPrim
        val primOnly = IntPoly.primitivePart fPrim
        val multFac = FactorInt.factorInt (IntInf.* (denomF, cF))
        val mSqf = List.foldl (fn ((pr, ex), acc) =>
          if ex mod 2 = 1 then IntInf.* (acc, pr) else acc) oneI (#factors multFac)
        val fCoeffs = Vector.tabulate (dHom + 1, fn i => IntPoly.coeff (primOnly, i))
        (* Check if odd degree with mSqf * lead(2g+1) requiring even v_q(d) *)
        val isOddModel = (Vector.sub (fCoeffs, dHom) = zeroI) andalso (Vector.sub (fCoeffs, dHom - 1) <> zeroI)
        val badDPrimes =
          if isOddModel then
            let
              val lcOdd = IntInf.abs (IntInf.* (mSqf, Vector.sub (fCoeffs, dHom - 1)))
            in
              List.map #1 (#factors (FactorInt.factorInt lcOdd))
            end
          else []
        fun canHaveDenom (d : IntInf.int) : bool =
          if not isOddModel then true
          else
            let
              val remD = List.foldl (fn (pr, cur) =>
                let fun strip q = if IntInf.rem (q, pr) = zeroI then strip (IntInf.quot (q, pr)) else q
                in strip cur end) d badDPrimes
            in
              Option.isSome (MathBits.isSquare remD)
            end
        (* Real intervals where fRat(x) >= 0, computed with exact rational midpoint signs and merged *)
        val realRoots = PolyFactor.rootsReal 64 (fRat, NONE)
        val rootReals =
          let
            fun sortR [] = []
              | sortR (x :: xs) =
                  let val (lt, ge) = List.partition (fn y => y < x) xs
                  in sortR lt @ [x] @ sortR ge end
          in
            sortR (List.filter Real.isFinite (List.map (fn (rb, _) => RealBall.toReal rb) realRoots))
          end
        val intervals : (real * real) list =
          let
            val hReal = Real.fromInt (IntInf.toInt heightBound)
            val loLim = ~hReal - 1.0
            val hiLim = hReal + 1.0
            val rootsIn = List.filter (fn r => r > loLim andalso r < hiLim) rootReals
            val pts = loLim :: rootsIn @ [hiLim]
            fun isNonNegMid (mid : real) : bool =
              case Rational.fromRealExact mid of
                SOME midQ => Rational.sign (RatPoly.eval (fRat, midQ)) >= 0
              | NONE => true
            fun build ([], acc) = acc
              | build ([_], acc) = acc
              | build (a :: (rest as b :: _), acc) =
                  let
                    val mid = 0.5 * (a + b)
                    val acc' = if isNonNegMid mid then (a - 1.0e~5, b + 1.0e~5) :: acc else acc
                  in
                    build (rest, acc')
                  end
            val rootPads = List.map (fn r => (r - 1.0e~5, r + 1.0e~5)) rootsIn
            val rawIvs = build (pts, rootPads)
            fun sortIvs [] = []
              | sortIvs (iv :: rest) =
                  let val (lt, ge) = List.partition (fn (a, _) => a < #1 iv) rest
                  in sortIvs lt @ [iv] @ sortIvs ge end
            fun mergeIvs [] = []
              | mergeIvs [iv] = [iv]
              | mergeIvs ((a1, b1) :: (a2, b2) :: rest) =
                  if a2 <= b1 then mergeIvs ((a1, Real.max (b1, b2)) :: rest)
                  else (a1, b1) :: mergeIvs ((a2, b2) :: rest)
          in
            mergeIvs (sortIvs rawIvs)
          end
        (* Prime bitmask tables (Word64) for p in [3, 5, 7, 11, 13, 17, 19, 23, 29, 31] *)
        val sievePrimes = [3, 5, 7, 11, 13, 17, 19, 23, 29, 31]
        fun makeMaskForPrime (p : int) =
          let
            val pi = IntInf.fromInt p
            val mMod = modPos (mSqf, pi)
            val cMod = Vector.map (fn x => IntInf.toInt (modPos (x, pi))) fCoeffs
            val sqArr = Array.array (p, false)
            fun fillSq i = if i >= p then () else (Array.update (sqArr, (i * i) mod p, true); fillSq (i + 1))
            val () = fillSq 0
            val masks = Vector.tabulate (p, fn d0 =>
              let
                fun buildU (u0, wAcc) =
                  if u0 >= p then wAcc
                  else
                    let
                      (* Compute homogeneous sum cleanly via Horner in (u, d) *)
                      fun evalHorner () =
                        let
                          fun go (i, acc, dPow) =
                            if i < 0 then acc
                            else
                              let
                                val term = (Vector.sub (cMod, i) * dPow) mod p
                                val acc' = (acc * u0 + term) mod p
                              in
                                go (i - 1, acc', (dPow * d0) mod p)
                              end
                        in
                          go (dHom, 0, 1)
                        end
                      val valP = (IntInf.toInt mMod * evalHorner ()) mod p
                      val w' =
                        if Array.sub (sqArr, valP) then
                          Word64.orb (wAcc, Word64.<< (0w1, Word.fromInt u0))
                        else wAcc
                    in
                      buildU (u0 + 1, w')
                    end
              in
                buildU (0, 0w0)
              end)
          in
            (p, masks)
          end
        val primeTables = List.map makeMaskForPrime sievePrimes
        fun passesSieve (u : IntInf.int, d : IntInf.int) : bool =
          List.all (fn (p, masks) =>
            let
              val pi = IntInf.fromInt p
              val d0 = IntInf.toInt (modPos (d, pi))
              val u0 = IntInf.toInt (modPos (u, pi))
              val m = Vector.sub (masks, d0)
            in
              Word64.andb (m, Word64.<< (0w1, Word.fromInt u0)) <> 0w0
            end) primeTables
        val maxH = IntInf.toInt heightBound
        val acc = ref ([] : Rational.t point list)
        fun searchD d =
          if d > maxH then ()
          else
            let
              val dInf = IntInf.fromInt d
            in
              if not (canHaveDenom dInf) then searchD (d + 1)
              else
                let
                  val dReal = Real.fromInt d
                  fun searchIvs ([], _) = ()
                    | searchIvs ((loR, hiR) :: restIvs, minU) =
                        let
                          val minUR = Real.fromInt minU
                          val maxHR = Real.fromInt maxH
                          val loProd = dReal * loR
                          val hiProd = dReal * hiR
                          val uLo =
                            if loProd <= minUR then minU
                            else if loProd > maxHR then maxH + 1
                            else Int.max (minU, Real.floor loProd)
                          val uHi =
                            if hiProd >= maxHR then maxH
                            else if hiProd < minUR then minU - 1
                            else Int.min (maxH, Real.ceil hiProd)
                          fun loopU u =
                            if u > uHi then ()
                            else
                              let val uInf = IntInf.fromInt u in
                                if (d = 1 orelse FactorInt.gcd (IntInf.abs uInf, dInf) = oneI)
                                   andalso passesSieve (uInf, dInf)
                                then
                                  let
                                    val xr = Rational.make (uInf, dInf)
                                    val ys = ordinateQ (c, xr)
                                    val () = List.app (fn y => acc := Affine (xr, y) :: !acc) ys
                                  in
                                    loopU (u + 1)
                                  end
                                else loopU (u + 1)
                              end
                        in
                          if uLo <= uHi then
                            (loopU uLo; searchIvs (restIvs, uHi + 1))
                          else
                            searchIvs (restIvs, minU)
                        end
                in
                  searchIvs (intervals, ~maxH);
                  searchD (d + 1)
                end
            end
        val () = searchD 1
        val infPts =
          (if isOnCurveCtx RingCtx.ratFieldCtx (c, InfPlus) then [InfPlus] else []) @
          (if isOnCurveCtx RingCtx.ratFieldCtx (c, InfMinus) then [InfMinus] else [])
      in
        infPts @ List.rev (!acc)
      end

  (* ---- Rational Isomorphisms & Automorphisms (`isIsom`, `auto`) ---- *)

  fun normalizeRatChange (ch : Rational.t change, g1 : int) : Rational.t change =
    let
      val ms = [#m00 ch, #m01 ch, #m10 ch, #m11 ch]
      val lcmDen = List.foldl (fn (q, a) => Rational.lcm (a, Rational.den q)) oneI ms
      val ints = List.map (fn q => IntInf.* (Rational.num q, IntInf.quot (lcmDen, Rational.den q))) ms
      val gcdNum = List.foldl (fn (x, a) => FactorInt.gcd (a, IntInf.abs x)) zeroI ints
      val firstNonZero = Option.getOpt (List.find (fn x => x <> zeroI) ints, oneI)
      val sgn = if IntInf.< (firstNonZero, zeroI) then ~1 else 1
      val scaleFactor = Rational.make (IntInf.* (IntInf.fromInt sgn, lcmDen),
                                       if gcdNum = zeroI then oneI else gcdNum)
      val scalePow = Rational.pow (scaleFactor, g1)
    in
      {
        m00 = Rational.* (scaleFactor, #m00 ch),
        m01 = Rational.* (scaleFactor, #m01 ch),
        m10 = Rational.* (scaleFactor, #m10 ch),
        m11 = Rational.* (scaleFactor, #m11 ch),
        e = Rational.* (scalePow, #e ch),
        h = Vector.map (fn x => Rational.* (scalePow, x)) (#h ch)
      }
    end

  fun changeKey (ch : Rational.t change) : string =
    let
      fun hs v = String.concatWith "," (List.tabulate (Vector.length v, fn i =>
        Rational.toString (Vector.sub (v, i))))
    in
      String.concatWith "|" [
        Rational.toString (#m00 ch), Rational.toString (#m01 ch),
        Rational.toString (#m10 ch), Rational.toString (#m11 ch),
        Rational.toString (#e ch), hs (#h ch)
      ]
    end

  fun igusaEquiv (a : igusa_invs, b : igusa_invs) : bool =
    if Rational.isZero (#j10 a) orelse Rational.isZero (#j10 b) then false
    else
      let
        (* J_k(b) / J_k(a) = lam^(k/2): check J_2^5 / J_10, etc. *)
        fun pow5 q = Rational.pow (q, 5)
        val ok2 = (Rational.* (pow5 (#j2 b), #j10 a) =
                   Rational.* (pow5 (#j2 a), #j10 b))
        val ok4 = (Rational.* (pow5 (#j4 b), Rational.* (#j10 a, #j10 a)) =
                   Rational.* (pow5 (#j4 a), Rational.* (#j10 b, #j10 b)))
        val ok6 = (Rational.* (pow5 (#j6 b), Rational.pow (#j10 a, 3)) =
                   Rational.* (pow5 (#j6 a), Rational.pow (#j10 b, 3)))
        val ok8 = (Rational.* (pow5 (#j8 b), Rational.pow (#j10 a, 4)) =
                   Rational.* (pow5 (#j8 a), Rational.pow (#j10 b, 4)))
      in
        ok2 andalso ok4 andalso ok6 andalso ok8
      end

  fun isIsom (c1 : Rational.t curve, c2 : Rational.t curve) : Rational.t change list =
    let
      val g1 = genus c1
      val g2 = genus c2
      val d1 = discQ c1
      val d2 = discQ c2
      val () =
        if Rational.isZero d1 orelse Rational.isZero d2 then
          MathError.raiseError (MathError.Singular, "Hyperell.isIsom", "curves must be nonsingular")
        else ()
    in
      if g1 <> g2 orelse g1 < 1 then []
      else if g1 > 12 then
        MathError.raiseError (MathError.Budget, "Hyperell.isIsom", "genus exceeds isomorphism search budget (12)")
      else if g1 = 2 andalso not (igusaEquiv (genus2Igusa c1, genus2Igusa c2)) then []
      else
        let
          val g = g1
          val gp1 = g + 1
          val dHom = 2 * gp1
          val f1Poly = ratCurveToF c1
          val f2Poly = ratCurveToF c2
          val prec = 256
          datatype p1pt = Fin of ComplexBall.t | Inf
          fun rootsP1 (f : RatPoly.t) : p1pt vector =
            let
              val rts = List.map #1 (PolyFactor.rootsComplex prec f)
              val pts = List.map Fin rts @ (if RatPoly.degree f < dHom then [Inf] else [])
            in
              Vector.fromList pts
            end
          val pts1 = rootsP1 f1Poly
          val pts2 = rootsP1 f2Poly
        in
          if Vector.length pts1 < 3 orelse Vector.length pts2 <> Vector.length pts1 then []
          else
          let
          (* Projective cross-ratio matrix: map (b0, b1, b2) in pts2 to (a0, a1, a2) in pts1:
             X = (m00 * x + m01) / (m10 * x + m11) *)
          fun toHomog (p : p1pt) : ComplexBall.t * ComplexBall.t =
            case p of
              Fin z => (z, ComplexBall.one)
            | Inf => (ComplexBall.one, ComplexBall.zero)
          (* Map (0, 1, inf) -> (p0, p1, p2) via M:
             m = [[p2_x*(p1_x*p0_z - p0_x*p1_z)...]]:
             In general, M_P sends (1,0)->p2, (0,1)->p0, (1,1)->p1:
             solve lam0 * p0 + lam2 * p2 = p1 *)
          fun mapFrom01Inf (p0 : p1pt, p1 : p1pt, p2 : p1pt) =
            let
              val (x0, z0) = toHomog p0
              val (x1, z1) = toHomog p1
              val (x2, z2) = toHomog p2
              val det = ComplexBall.sub prec (ComplexBall.mul prec (x0, z2), ComplexBall.mul prec (x2, z0))
            in
              if ComplexBall.containsZero det then NONE
              else
                let
                  val l0 = ComplexBall.sub prec (ComplexBall.mul prec (x1, z2), ComplexBall.mul prec (x2, z1))
                  val l2 = ComplexBall.sub prec (ComplexBall.mul prec (x0, z1), ComplexBall.mul prec (x1, z0))
                in
                  SOME (ComplexBall.mul prec (l2, x2), ComplexBall.mul prec (l0, x0),
                        ComplexBall.mul prec (l2, z2), ComplexBall.mul prec (l0, z0))
                end
            end
          fun matInv2 (a, b, c0, d0) = (d0, ComplexBall.neg b, ComplexBall.neg c0, a)
          fun matMul2 ((a1, b1, c1, d1), (a2, b2, c2, d2)) =
            (ComplexBall.add prec (ComplexBall.mul prec (a1, a2), ComplexBall.mul prec (b1, c2)),
             ComplexBall.add prec (ComplexBall.mul prec (a1, b2), ComplexBall.mul prec (b1, d2)),
             ComplexBall.add prec (ComplexBall.mul prec (c1, a2), ComplexBall.mul prec (d1, c2)),
             ComplexBall.add prec (ComplexBall.mul prec (c1, b2), ComplexBall.mul prec (d1, d2)))
          val a0 = Vector.sub (pts1, 0)
          val a1 = Vector.sub (pts1, 1)
          val a2 = Vector.sub (pts1, 2)
          val mAOpt = mapFrom01Inf (a0, a1, a2)
          val maxDen64 = powInf (twoI, 64)
          val maxDen32 = powInf (twoI, 32)
          fun verifyRationalM (m00r, m01r, m10r, m11r, acc) =
            let
              val det = Rational.- (Rational.* (m00r, m11r), Rational.* (m01r, m10r))
            in
              if Rational.isZero det then acc
              else
                let
                  val f1Trans = pSubstHomog RingCtx.ratFieldCtx
                    (RatPoly.toCoeffs f1Poly, dHom, m00r, m01r, m10r, m11r)
                  val f1P = RatPoly.fromCoeffs f1Trans
                in
                  if RatPoly.degree f1P <> RatPoly.degree f2Poly then acc
                  else
                    let
                      val s = Rational./ (RatPoly.lead f1P, RatPoly.lead f2Poly)
                    in
                      if not (RatPoly.isZero (RatPoly.sub (f1P, RatPoly.scale (s, f2Poly))))
                         orelse Rational.sign s <= 0 then acc
                      else
                        case (MathBits.isSquare (Rational.num s), MathBits.isSquare (Rational.den s)) of
                          (SOME sn, SOME sd) =>
                            let
                              val ePos = Rational.make (sn, sd)
                              val eNeg = Rational.~ ePos
                              fun addWithE (eVal, aList) =
                                let
                                  val q1Subst = pSubstHomog RingCtx.ratFieldCtx
                                    (#q c1, gp1, m00r, m01r, m10r, m11r)
                                  val q2Scaled = pScale RingCtx.ratFieldCtx (eVal, #q c2)
                                  val hDiff = ratVecSub (q2Scaled, q1Subst)
                                  val half = Rational.make (oneI, twoI)
                                  val hPoly = pScale RingCtx.ratFieldCtx (half, hDiff)
                                  val chRaw : Rational.t change = {
                                    m00 = m00r, m01 = m01r, m10 = m10r, m11 = m11r,
                                    e = eVal, h = hPoly
                                  }
                                  val chNorm = normalizeRatChange (chRaw, gp1)
                                  val cCheck = changeCurveCtx RingCtx.ratFieldCtx (c1, chNorm)
                                in
                                  if RatPoly.fromCoeffs (#p cCheck) = RatPoly.fromCoeffs (#p c2)
                                     andalso RatPoly.fromCoeffs (#q cCheck) = RatPoly.fromCoeffs (#q c2) then
                                    chNorm :: aList
                                  else aList
                                end
                            in
                              addWithE (eNeg, addWithE (ePos, acc))
                            end
                        | _ => acc
                    end
                end
            end
          fun tryTriple (i0, i1, i2, acc) =
            case (mAOpt, mapFrom01Inf (Vector.sub (pts2, i0), Vector.sub (pts2, i1), Vector.sub (pts2, i2))) of
              (SOME mA, SOME mB) =>
                let
                  val (ma, mb, mc, md) = matMul2 (mA, matInv2 mB)
                  val lst = [ma, mb, mc, md]
                  val norms = List.map (fn z => RealBall.toReal (ComplexBall.abs prec z)) lst
                  val maxAbs = List.foldl Real.max 0.0 norms
                in
                  if maxAbs < 1.0e~20 then acc
                  else
                    let
                      val (_, idxMax) = List.foldl (fn (v, (curIdx, bestIdx)) =>
                        if v > List.nth (norms, bestIdx) then (curIdx + 1, curIdx) else (curIdx + 1, bestIdx))
                        (0, 0) norms
                      val piv = List.nth (lst, idxMax)
                      val normd = List.map (fn z => ComplexBall.divide prec (z, piv)) lst
                      val isRealAll = List.all (fn z => RealBall.containsZero (ComplexBall.im z)) normd
                    in
                      if not isRealAll then acc
                      else
                        let
                          fun tryDen (denB, curAcc) =
                            let
                              val r0 = BallAnalysis.bestAppr (ComplexBall.re (List.nth (normd, 0)), denB)
                              val r1 = BallAnalysis.bestAppr (ComplexBall.re (List.nth (normd, 1)), denB)
                              val r2 = BallAnalysis.bestAppr (ComplexBall.re (List.nth (normd, 2)), denB)
                              val r3 = BallAnalysis.bestAppr (ComplexBall.re (List.nth (normd, 3)), denB)
                            in
                              verifyRationalM (r0, r1, r2, r3, curAcc)
                            end
                            handle MathError.Error _ => curAcc
                          val acc1 = tryDen (maxDen64, acc)
                        in
                          if List.length acc1 > List.length acc then acc1
                          else tryDen (maxDen32, acc1)
                        end
                    end
                end
            | _ => acc
          val nPts = Vector.length pts2
          fun loop0 (i0, acc) =
            if i0 >= nPts then acc
            else
              let
                fun loop1 (i1, acc1) =
                  if i1 >= nPts then acc1
                  else if i1 = i0 then loop1 (i1 + 1, acc1)
                  else
                    let
                      fun loop2 (i2, acc2) =
                        if i2 >= nPts then acc2
                        else if i2 = i0 orelse i2 = i1 then loop2 (i2 + 1, acc2)
                        else loop2 (i2 + 1, tryTriple (i0, i1, i2, acc2))
                    in
                      loop1 (i1 + 1, loop2 (0, acc1))
                    end
              in
                loop0 (i0 + 1, loop1 (0, acc))
              end
          val rawList = loop0 (0, [])
          fun dedup ([], _, acc) = List.rev acc
            | dedup (ch :: rest, seen, acc) =
                let val k = changeKey ch in
                  if List.exists (fn s => s = k) seen then dedup (rest, seen, acc)
                  else dedup (rest, k :: seen, ch :: acc)
                end
        in
          dedup (rawList, [], [])
        end
        end
    end

  fun auto (c : Rational.t curve) : Rational.t change list =
    isIsom (c, c)
end
