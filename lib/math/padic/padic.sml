(* Arbitrary-precision p-adic numbers `Q_p`, Teichmuller lifts, p-adic
   elementary functions (`exp`, `log`, `sqrtOpt`, `sqrtnOpt`), Morita's p-adic
   Gamma function (`gamma`), and Diamond's p-adic log-gamma (`lnGamma`).

   Implements: PADIC *)

structure Padic :> PADIC =
struct
  type field = {p : IntInf.int}

  (* Zero valn represents O(p^valn).
     NonZero {valn, prec, unit} represents p^valn * (unit + O(p^prec)),
     maintaining prec >= 1, 1 <= unit < p^prec, and p not dividing unit. *)
  datatype t =
      Zero of int
    | NonZero of {valn : int, prec : int, unit : IntInf.int}

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8

  (* ---- Internal integer helpers ---- *)

  val maxBitBudget : int = 4000000

  fun maxPrecFor (p : IntInf.int) : int =
    let
      val bitsP = Int.max (1, IntInf.log2 p + 1)
    in
      Int.max (1, maxBitBudget div bitsP)
    end

  fun checkPrecBudget (oper : string, p : IntInf.int, prec : int) : unit =
    if prec > maxPrecFor p then
      MathError.raiseError (MathError.Precision, oper,
        "requested p-adic precision exceeds bit budget")
    else ()

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun gcdInf (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      fun go (x, y) = if y = zeroI then x else go (y, IntInf.rem (x, y))
    in
      go (IntInf.abs a, IntInf.abs b)
    end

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

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k <= 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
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
      if m = oneI then zeroI
      else go (IntInf.mod (b, m), e, oneI)
    end

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "Padic.invMod",
          "element not invertible modulo p^k")
      else
        IntInf.mod (u, m)
    end

  fun isqrtInt (n : int) : int =
    if n <= 0 then 0
    else IntInf.toInt (#1 (MathBits.sqrtInt (IntInf.fromInt n)))

  fun vpFact (n : int, p : IntInf.int) : int =
    let
      fun go (cur, acc) =
        if cur < p then acc
        else
          let
            val q = IntInf.quot (cur, p)
          in
            go (q, acc + IntInf.toInt q)
          end
    in
      if n <= 1 then 0 else go (IntInf.fromInt n, 0)
    end

  fun logPFloor (n : int, p : IntInf.int) : int =
    if n <= 1 then 0
    else #1 (MathBits.logInt (IntInf.fromInt n, p))

  (* ---- Field and element construction ---- *)

  fun makeField (p : IntInf.int) : field =
    if IntInf.< (p, twoI) orelse not (Prime.isPrime p) then
      MathError.raiseError (MathError.NotPrime, "Padic.makeField",
        "modulus must be a prime integer")
    else
      {p = p}

  fun prime (f : field) : IntInf.int = #p f

  fun zero (_ : field, valn : int) : t = Zero valn

  fun fromInt (f : field, n : IntInf.int, relPrec : int) : t =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "Padic.fromInt",
        "relPrec must be >= 1")
    else
      let
        val p = #p f
        val () = checkPrecBudget ("Padic.fromInt", p, relPrec)
      in
        case MathBits.valuation (n, p) of
          NONE => Zero relPrec
        | SOME (v, u) =>
            let
              val m = powInf (p, relPrec)
            in
              NonZero {valn = v, prec = relPrec, unit = IntInf.mod (u, m)}
            end
      end

  fun fromRat (f : field, r : Rational.t, relPrec : int) : t =
    if relPrec < 1 then
      MathError.raiseError (MathError.Precision, "Padic.fromRat",
        "relPrec must be >= 1")
    else
      let
        val p = #p f
        val () = checkPrecBudget ("Padic.fromRat", p, relPrec)
      in
        if Rational.isZero r then
          Zero relPrec
        else
          let
            val (vn, un) = Option.valOf (MathBits.valuation (Rational.num r, p))
            val (vd, ud) = Option.valOf (MathBits.valuation (Rational.den r, p))
            val m = powInf (p, relPrec)
            val u = IntInf.mod (IntInf.* (un, invMod (ud, m)), m)
          in
            NonZero {valn = vn - vd, prec = relPrec, unit = u}
          end
      end

  fun valuation (x : t) : int =
    case x of
      Zero v => v
    | NonZero {valn, ...} => valn

  fun relPrec (x : t) : int =
    case x of
      Zero _ => 0
    | NonZero {prec, ...} => prec

  fun isZero (x : t) : bool =
    case x of
      Zero _ => true
    | NonZero _ => false

  fun absPrec (x : t) : int =
    case x of
      Zero v => v
    | NonZero {valn, prec, ...} => valn + prec

  fun lift (f : field, x : t) : Rational.t =
    case x of
      Zero _ => Rational.zero
    | NonZero {valn, unit, ...} =>
        let
          val p = #p f
          val absValnInf = IntInf.abs (IntInf.fromInt valn)
          val () =
            if IntInf.> (absValnInf, IntInf.fromInt (maxPrecFor p)) then
              MathError.raiseError (MathError.Budget, "Padic.lift",
                "valuation magnitude exceeds rational lift bit budget")
            else ()
          val absValn = IntInf.toInt absValnInf
        in
          if valn >= 0 then
            Rational.fromIntInf (IntInf.* (powInf (p, absValn), unit))
          else
            Rational.make (unit, powInf (p, absValn))
        end

  fun changePrec (f : field, x : t, newRelPrec : int) : t =
    if newRelPrec < 0 then
      MathError.raiseError (MathError.Precision, "Padic.changePrec",
        "newRelPrec must be >= 0")
    else if newRelPrec = 0 then
      Zero (valuation x)
    else
      let
        val p = #p f
        val () = checkPrecBudget ("Padic.changePrec", p, newRelPrec)
      in
        case x of
          Zero v => Zero v
        | NonZero {valn, prec, unit} =>
            if newRelPrec = prec then x
            else if newRelPrec < prec then
              NonZero {
                valn = valn,
                prec = newRelPrec,
                unit = IntInf.mod (unit, powInf (p, newRelPrec))
              }
            else
              NonZero {valn = valn, prec = newRelPrec, unit = unit}
      end

  (* ---- Arithmetic ---- *)

  fun neg (f : field, a : t) : t =
    case a of
      Zero v => Zero v
    | NonZero {valn, prec, unit} =>
        NonZero {
          valn = valn,
          prec = prec,
          unit = IntInf.- (powInf (#p f, prec), unit)
        }

  fun add (f : field, a : t, b : t) : t =
    let
      val p = #p f
      val nAbs = Int.min (absPrec a, absPrec b)
    in
      case (a, b) of
        (Zero _, Zero _) => Zero nAbs
      | (Zero _, NonZero {valn = vb, prec = _, unit = ub}) =>
          if nAbs <= vb then Zero nAbs
          else
            let
              val e = nAbs - vb
            in
              NonZero {valn = vb, prec = e, unit = IntInf.mod (ub, powInf (p, e))}
            end
      | (NonZero _, Zero _) => add (f, b, a)
      | (NonZero {valn = va, prec = ea, unit = ua},
         NonZero {valn = vb, prec = eb, unit = ub}) =>
          if va > vb then add (f, b, a)
          else if va = vb then
            let
              val e = nAbs - va
              val m = powInf (p, e)
              val s = IntInf.mod (IntInf.+ (ua, ub), m)
            in
              case MathBits.valuation (s, p) of
                NONE => Zero nAbs
              | SOME (dv, u') =>
                  NonZero {valn = va + dv, prec = e - dv, unit = u'}
            end
          else
            (* va < vb *)
            if vb >= nAbs then
              changePrec (f, a, nAbs - va)
            else
              let
                val e = nAbs - va
                val m = powInf (p, e)
                val shift = powInf (p, vb - va)
                val s = IntInf.mod (IntInf.+ (ua, IntInf.* (ub, shift)), m)
              in
                NonZero {valn = va, prec = e, unit = s}
              end
    end

  fun sub (f : field, a : t, b : t) : t = add (f, a, neg (f, b))

  fun mul (f : field, a : t, b : t) : t =
    case (a, b) of
      (Zero va, Zero vb) => Zero (va + vb)
    | (Zero va, NonZero {valn = vb, ...}) => Zero (va + vb)
    | (NonZero {valn = va, ...}, Zero vb) => Zero (va + vb)
    | (NonZero {valn = va, prec = ea, unit = ua},
       NonZero {valn = vb, prec = eb, unit = ub}) =>
        let
          val e = Int.min (ea, eb)
          val m = powInf (#p f, e)
        in
          NonZero {
            valn = va + vb,
            prec = e,
            unit = IntInf.mod (IntInf.* (ua, ub), m)
          }
        end

  fun inv (f : field, a : t) : t =
    case a of
      Zero _ =>
        MathError.raiseError (MathError.DivByZero, "Padic.inv",
          "cannot invert p-adic zero")
    | NonZero {valn, prec, unit} =>
        NonZero {
          valn = ~valn,
          prec = prec,
          unit = invMod (unit, powInf (#p f, prec))
        }

  fun divF (f : field, a : t, b : t) : t =
    if isZero b then
      MathError.raiseError (MathError.DivByZero, "Padic.divF",
        "division by p-adic zero")
    else
      mul (f, a, inv (f, b))

  fun pow (f : field, a : t, n : IntInf.int) : t =
    if n = zeroI then
      fromInt (f, oneI, Int.max (1, relPrec a))
    else
      case a of
        Zero v =>
          if IntInf.> (n, zeroI) then
            if v = 0 then Zero 0
            else
              Zero (IntInf.toInt (IntInf.* (IntInf.fromInt v, n))
                handle Overflow =>
                  MathError.raiseError (MathError.Budget, "Padic.pow",
                    "valuation overflow in p-adic power"))
          else
            MathError.raiseError (MathError.DivByZero, "Padic.pow",
              "negative power of p-adic zero")
      | NonZero {valn, prec, unit} =>
          if IntInf.< (n, zeroI) then
            pow (f, inv (f, a), IntInf.~ n)
          else
            let
              val p = #p f
              val outValn =
                if valn = 0 then 0
                else
                  (IntInf.toInt (IntInf.* (IntInf.fromInt valn, n))
                   handle Overflow =>
                     MathError.raiseError (MathError.Budget, "Padic.pow",
                       "valuation overflow in p-adic power"))
              val k =
                case MathBits.valuation (n, p) of
                  NONE => 0
                | SOME (kv, _) => kv
              val cap = Int.max (prec, maxPrecFor p)
              val outPrec = if k >= cap - prec then cap else prec + k
              val m = powInf (p, outPrec)
            in
              NonZero {
                valn = outValn,
                prec = outPrec,
                unit = modPowInf (unit, n, m)
              }
            end

  (* ---- Teichmuller lift, exp, log ---- *)

  fun teichmullerUnit (p : IntInf.int, u : IntInf.int, prec : int) : IntInf.int =
    if p = twoI then
      if prec <= 1 then oneI
      else if IntInf.rem (u, fourI) = oneI then oneI
      else IntInf.- (powInf (twoI, prec), oneI)
    else
      let
        val x0 = IntInf.mod (u, p)
        fun lift (x, k) =
          if k >= prec then x
          else
            let
              val kNext = Int.min (prec, 2 * k)
              val m = powInf (p, kNext)
              val xpMinus1 = modPowInf (x, IntInf.- (p, oneI), m)
              val xp = IntInf.mod (IntInf.* (xpMinus1, x), m)
              val fVal = IntInf.mod (IntInf.- (xp, x), m)
              val fpVal = IntInf.mod (IntInf.- (IntInf.* (p, xpMinus1), oneI), m)
              val step = IntInf.mod (IntInf.* (fVal, invMod (fpVal, m)), m)
              val xNext = IntInf.mod (IntInf.- (x, step), m)
            in
              lift (xNext, kNext)
            end
      in
        lift (x0, 1)
      end

  fun teichmuller (f : field, a : t) : t =
    case a of
      Zero v =>
        if v < 0 then
          MathError.raiseError (MathError.Domain, "Padic.teichmuller",
            "Teichmuller lift requires v_p(a) >= 0")
        else Zero v
    | NonZero {valn, prec, unit} =>
        if valn < 0 then
          MathError.raiseError (MathError.Domain, "Padic.teichmuller",
            "Teichmuller lift requires v_p(a) >= 0")
        else if valn > 0 then
          Zero (valn + prec)
        else
          NonZero {
            valn = 0,
            prec = prec,
            unit = teichmullerUnit (#p f, unit, prec)
          }

  (* Binary splitting for exp_p(aInt) = sum_{k=0}^{K-1} aInt^k / k! *)
  fun exp (f : field, a : t) : t =
    let
      val p = #p f
      val minVal = if p = twoI then 2 else 1
    in
      case a of
        Zero v =>
          if v < minVal then
            MathError.raiseError (MathError.Domain, "Padic.exp",
              "argument lies outside p-adic exp convergence disk")
          else
            (checkPrecBudget ("Padic.exp", p, v);
             NonZero {valn = 0, prec = v, unit = oneI})
      | NonZero {valn, prec, unit} =>
          if valn < minVal then
            MathError.raiseError (MathError.Domain, "Padic.exp",
              "argument lies outside p-adic exp convergence disk")
          else
            let
              val targetN = valn + prec
              val () = checkPrecBudget ("Padic.exp", p, targetN)
              val pMinus1 = IntInf.- (p, oneI)
              fun findK k =
                let
                  val kInf = IntInf.fromInt k
                  val lhs = IntInf.- (IntInf.* (kInf, IntInf.fromInt valn),
                                      IntInf.quot (kInf - oneI, pMinus1))
                in
                  if IntInf.>= (lhs, IntInf.fromInt targetN) then k
                  else findK (k + 1)
                end
              val capK = findK 1
              val vq = vpFact (capK - 1, p)
              val workMod = powInf (p, targetN + vq + 2)
              val aInt = IntInf.mod (IntInf.* (powInf (p, valn), unit), workMod)

              fun bs (l : int, r : int) : IntInf.int * IntInf.int * IntInf.int =
                if r - l = 1 then
                  if l = 0 then (oneI, oneI, oneI)
                  else (aInt, IntInf.fromInt l, aInt)
                else
                  let
                    val mid = l + (r - l) div 2
                    val (p1, q1, t1) = bs (l, mid)
                    val (p2, q2, t2) = bs (mid, r)
                    val pTot = IntInf.mod (IntInf.* (p1, p2), workMod)
                    val qTot = IntInf.mod (IntInf.* (q1, q2), workMod)
                    val tTot = IntInf.mod (IntInf.+ (IntInf.* (t1, q2), IntInf.* (p1, t2)), workMod)
                  in
                    (pTot, qTot, tTot)
                  end

              val (_, qAll, tAll) = bs (0, capK)
              val (vqActual, uq) =
                case MathBits.valuation (qAll, p) of
                  NONE => (0, oneI)
                | SOME pair => pair
              val pVq = powInf (p, vqActual)
              val tShifted = IntInf.quot (tAll, pVq)
              val outMod = powInf (p, targetN)
              val res = IntInf.mod (IntInf.* (tShifted, invMod (uq, outMod)), outMod)
            in
              NonZero {valn = 0, prec = targetN, unit = res}
            end
    end

  fun logUnit (p : IntInf.int, unit : IntInf.int, prec : int) : t =
    if prec <= 1 then Zero prec
    else if p = twoI then
      let
        val mOut = powInf (twoI, prec)
        val u =
          if IntInf.rem (unit, fourI) = threeI then IntInf.- (mOut, unit)
          else unit
      in
        if u = oneI then Zero prec
        else
          let
            val r = if prec <= 16 then 0 else Int.min (18, isqrtInt prec)
            val mWork = powInf (twoI, prec + r)
            val w =
              if r = 0 then u
              else modPowInf (u, powInf (twoI, r), mWork)
          in
            if w = oneI then Zero prec
            else
              let
                val t = IntInf.mod (IntInf.- (oneI, w), mWork)
                val vt =
                  case MathBits.valuation (t, twoI) of
                    NONE => prec + r
                  | SOME (v, _) => v
                val () =
                  if vt < 2 then
                    MathError.raiseError (MathError.Precision, "Padic.log",
                      "internal log convergence invariant violated")
                  else ()
                fun findK k =
                  if k * vt - logPFloor (k, twoI) >= prec + r then k
                  else findK (k + 1)
                val capK = findK 1
                val extra = logPFloor (capK, twoI) + 2
                val mSum = powInf (twoI, prec + r + extra)
                val tSum = IntInf.mod (IntInf.- (oneI, w), mSum)
                fun sumTerms (k, tPow, acc) =
                  if k > capK then acc
                  else
                    let
                      val (vk, mk) = Option.valOf (MathBits.valuation (IntInf.fromInt k, twoI))
                      val shifted = IntInf.quot (tPow, powInf (twoI, vk))
                      val term = IntInf.mod (IntInf.* (shifted, invMod (mk, mSum)), mSum)
                      val acc' = IntInf.mod (IntInf.+ (acc, term), mSum)
                      val tPow' = IntInf.mod (IntInf.* (tPow, tSum), mSum)
                    in
                      sumTerms (k + 1, tPow', acc')
                    end
                val raw = sumTerms (1, tSum, zeroI)
                (* -log(w) = raw, so log(w) = -raw *)
                val logW = IntInf.mod (IntInf.~ raw, mWork)
                val logU = IntInf.mod (IntInf.quot (logW, powInf (twoI, r)), mOut)
              in
                case MathBits.valuation (logU, twoI) of
                  NONE => Zero prec
                | SOME (dv, u') =>
                    if dv >= prec then Zero prec
                    else NonZero {valn = dv, prec = prec - dv, unit = u'}
              end
          end
      end
    else
      let
        val mOut = powInf (p, prec)
        val u1 = modPowInf (unit, IntInf.- (p, oneI), mOut)
      in
        if u1 = oneI then Zero prec
        else
          let
            val r =
              if IntInf.> (p, IntInf.fromInt 1000) orelse prec <= 16 then 0
              else Int.min (14, isqrtInt prec - 1)
            val mWork = powInf (p, prec + r)
            val w =
              if r = 0 then u1
              else modPowInf (u1, powInf (p, r), mWork)
          in
            if w = oneI then Zero prec
            else
              let
                val t = IntInf.mod (IntInf.- (oneI, w), mWork)
                val vtW =
                  case MathBits.valuation (t, p) of
                    NONE => prec + r
                  | SOME (v, _) => v
                val () =
                  if vtW < 1 then
                    MathError.raiseError (MathError.Precision, "Padic.log",
                      "internal log convergence invariant violated")
                  else ()
                fun findK k =
                  if k * vtW - logPFloor (k, p) >= prec + r then k
                  else findK (k + 1)
                val capK = findK 1
                val extra = logPFloor (capK, p) + 2
                val mSum = powInf (p, prec + r + extra)
                val tSum = IntInf.mod (IntInf.- (oneI, w), mSum)
                fun sumTerms (k, tPow, acc) =
                  if k > capK then acc
                  else
                    let
                      val (vk, mk) = Option.valOf (MathBits.valuation (IntInf.fromInt k, p))
                      val shifted = IntInf.quot (tPow, powInf (p, vk))
                      val term = IntInf.mod (IntInf.* (shifted, invMod (mk, mSum)), mSum)
                      val acc' = IntInf.mod (IntInf.+ (acc, term), mSum)
                      val tPow' = IntInf.mod (IntInf.* (tPow, tSum), mSum)
                    in
                      sumTerms (k + 1, tPow', acc')
                    end
                val raw = sumTerms (1, tSum, zeroI)
                val logW = IntInf.mod (IntInf.~ raw, mWork)
                val logU1 = IntInf.mod (IntInf.quot (logW, powInf (p, r)), mOut)
                val logU = IntInf.mod (IntInf.* (logU1, invMod (IntInf.- (p, oneI), mOut)), mOut)
              in
                case MathBits.valuation (logU, p) of
                  NONE => Zero prec
                | SOME (dv, u') =>
                    if dv >= prec then Zero prec
                    else NonZero {valn = dv, prec = prec - dv, unit = u'}
              end
          end
      end

  fun log (f : field, a : t) : t =
    case a of
      Zero _ =>
        MathError.raiseError (MathError.Domain, "Padic.log",
          "cannot take p-adic log of zero")
    | NonZero {prec, unit, ...} => logUnit (#p f, unit, prec)

  (* ---- p-adic roots: sqrtOpt and sqrtnOpt ---- *)

  fun sqrtUnitOdd (p : IntInf.int, u : IntInf.int, prec : int) : IntInf.int option =
    if ArithFn.kronecker (u, p) <> 1 then NONE
    else
      let
        val ff = FiniteField.init (p, 1)
        val uModP = FiniteField.ofInt (ff, IntInf.mod (u, p))
        val s0Raw =
          case FiniteField.sqrtOpt (ff, uModP) of
            NONE => zeroI
          | SOME e =>
              let
                val v = FiniteField.toCoeffs (ff, e)
              in
                if Vector.length v = 0 then zeroI else Vector.sub (v, 0)
              end
        val s0Alt = IntInf.- (p, s0Raw)
        val s0 = if IntInf.< (s0Raw, s0Alt) then s0Raw else s0Alt
        fun lift (s, k) =
          if k >= prec then s
          else
            let
              val kNext = Int.min (prec, 2 * k)
              val m = powInf (p, kNext)
              val inv2 = invMod (twoI, m)
              val sInv = invMod (s, m)
              val sNext = IntInf.mod (IntInf.* (IntInf.+ (s, IntInf.* (u, sInv)), inv2), m)
            in
              lift (sNext, kNext)
            end
      in
        SOME (lift (s0, 1))
      end

  fun sqrtOpt (f : field, a : t) : t option =
    let
      val p = #p f
    in
      case a of
        Zero v => SOME (Zero ((v + 1) div 2))
      | NonZero {valn, prec, unit} =>
          if valn mod 2 <> 0 then NONE
          else if p = twoI then
            if prec = 1 then
              SOME (NonZero {valn = valn div 2, prec = 1, unit = oneI})
            else if prec = 2 then
              if IntInf.rem (unit, fourI) = oneI then
                SOME (NonZero {valn = valn div 2, prec = 1, unit = oneI})
              else NONE
            else if IntInf.rem (unit, eightI) <> oneI then
              NONE
            else
              let
                (* Maintain s^2 == unit (mod 2^(k+1)) with k >= 2.
                   Error delta = (unit - s^2) / (2*s) doubles precision to 2*k - 1. *)
                fun lift (s, k) =
                  if k >= prec - 1 then s
                  else
                    let
                      val kNext = Int.min (prec - 1, 2 * k - 1)
                      val mCheck = powInf (twoI, Int.min (prec, kNext + 1))
                      val sInv = invMod (s, mCheck)
                      val diff = IntInf.mod (IntInf.- (unit, IntInf.* (s, s)), mCheck)
                      val delta = IntInf.quot (IntInf.* (diff, sInv), twoI)
                      val mOut = powInf (twoI, kNext)
                      val sNext = IntInf.mod (IntInf.+ (s, delta), mOut)
                    in
                      lift (sNext, kNext)
                    end
                val raw = lift (oneI, 2)
                val outPrec = prec - 1
                val mOut = powInf (twoI, outPrec)
                val canon =
                  if IntInf.rem (raw, fourI) = threeI then IntInf.- (mOut, raw)
                  else raw
              in
                SOME (NonZero {valn = valn div 2, prec = outPrec, unit = canon})
              end
          else
            case sqrtUnitOdd (p, unit, prec) of
              NONE => NONE
            | SOME s => SOME (NonZero {valn = valn div 2, prec = prec, unit = s})
    end

  fun solvePrimePowerRoot (p : IntInf.int, m : IntInf.int, uModP : IntInf.int) : IntInf.int option =
    let
      val pMinus1 = IntInf.- (p, oneI)
      val mRed = IntInf.mod (m, pMinus1)
      val g = gcdInf (m, pMinus1)
      val expTest = IntInf.quot (pMinus1, g)
    in
      if modPowInf (uModP, expTest, p) <> oneI then NONE
      else if mRed = zeroI then SOME oneI
      else
        let
          val m1 = IntInf.quot (mRed, g)
          val invM1 = invMod (m1, expTest)
          val yOpt =
            if g = oneI then SOME uModP
            else if g = twoI then
              let
                val ff = FiniteField.init (p, 1)
                val e = Option.valOf (FiniteField.sqrtOpt (ff, FiniteField.ofInt (ff, uModP)))
                val v = FiniteField.toCoeffs (ff, e)
              in
                SOME (if Vector.length v = 0 then zeroI else Vector.sub (v, 0))
              end
            else if IntInf.<= (g, IntInf.fromInt 2000) then
              let
                val gInt = IntInf.toInt g
                val poly = IntPoly.fromCoeffs (Vector.tabulate (gInt + 1, fn i =>
                  if i = 0 then IntInf.- (p, uModP)
                  else if i = gInt then oneI
                  else zeroI))
                val rs = PolyCtx.rootsModPrime (p, poly)
              in
                case rs of
                  [] => NONE
                | r :: _ => SOME r
              end
            else
              let
                val base = Option.valOf (ZnStar.primRoot p)
                val l = Option.valOf (ZnStar.dlog (uModP, base, p, NONE))
              in
                SOME (modPowInf (base, IntInf.quot (l, g), p))
              end
        in
          case yOpt of
            NONE => NONE
          | SOME y => SOME (modPowInf (y, invM1, p))
        end
    end

  fun sqrtnPosInf (f : field, a : t, nInf : IntInf.int) : t option =
    if nInf = oneI then
      SOME a
    else if nInf = twoI then
      sqrtOpt (f, a)
    else
      let
        val p = #p f
      in
        case a of
          Zero v =>
            let
              val vInf = IntInf.fromInt v
              val qCeil = IntInf.div (IntInf.+ (vInf, IntInf.- (nInf, oneI)), nInf)
            in
              SOME (Zero (IntInf.toInt qCeil))
            end
        | NonZero {valn, prec, unit} =>
            let
              val valnInf = IntInf.fromInt valn
            in
              if IntInf.rem (valnInf, nInf) <> zeroI then NONE
              else
                let
                  val vn = IntInf.toInt (IntInf.quot (valnInf, nInf))
                  val (k, m) = Option.valOf (MathBits.valuation (nInf, p))
                  val outPrec = Int.max (1, prec - k)
                in
                  if p = twoI then
                    if k = 0 then
                      (* n is odd: every odd unit has a unique n-th root *)
                      if prec = 1 then
                        SOME (NonZero {valn = vn, prec = 1, unit = oneI})
                      else
                        let
                          val negSign = (IntInf.rem (unit, fourI) = threeI)
                          val uPos =
                            if negSign then IntInf.- (powInf (twoI, prec), unit)
                            else unit
                          val l = logUnit (twoI, uPos, prec)
                          val q = divF (f, l, fromInt (f, nInf, prec))
                          val ePart = exp (f, q)
                          val rUnit = if negSign then neg (f, ePart) else ePart
                        in
                          SOME (NonZero {
                            valn = vn,
                            prec = relPrec rUnit,
                            unit =
                              case rUnit of
                                Zero _ => oneI
                              | NonZero {unit = uu, ...} => uu
                          })
                        end
                    else
                      (* p = 2, n even *)
                      let
                        val checkMod = powInf (twoI, Int.min (prec, k + 2))
                      in
                        if IntInf.mod (unit, checkMod) <> oneI then NONE
                        else if prec <= k + 1 then
                          SOME (NonZero {valn = vn, prec = outPrec, unit = oneI})
                        else
                          let
                            val l = logUnit (twoI, unit, prec)
                            val q = divF (f, l, fromInt (f, nInf, prec))
                            val ePart = changePrec (f, exp (f, q), outPrec)
                          in
                            case ePart of
                              Zero _ => SOME (NonZero {valn = vn, prec = outPrec, unit = oneI})
                            | NonZero {unit = uu, ...} =>
                                SOME (NonZero {valn = vn, prec = outPrec, unit = uu})
                          end
                      end
                  else
                    (* p > 2 *)
                    let
                      val uModP = IntInf.mod (unit, p)
                    in
                      case solvePrimePowerRoot (p, m, uModP) of
                        NONE => NONE
                      | SOME r0 =>
                          let
                            val checkExp = Int.min (prec, k + 1)
                            val okP =
                              if k = 0 orelse prec = 1 then true
                              else
                                modPowInf (unit, IntInf.- (p, oneI), powInf (p, checkExp)) = oneI
                          in
                            if not okP then NONE
                            else if prec <= k then
                              SOME (NonZero {
                                valn = vn,
                                prec = 1,
                                unit = teichmullerUnit (p, r0, 1)
                              })
                            else
                              let
                                val wRoot = NonZero {
                                  valn = 0,
                                  prec = outPrec,
                                  unit = teichmullerUnit (p, r0, outPrec)
                                }
                                val wU = NonZero {
                                  valn = 0,
                                  prec = prec,
                                  unit = teichmullerUnit (p, uModP, prec)
                                }
                                val u1 = divF (f, NonZero {valn = 0, prec = prec, unit = unit}, wU)
                                val l = log (f, u1)
                                val q = divF (f, l, fromInt (f, nInf, prec))
                                val ePart = exp (f, q)
                                val res = changePrec (f, mul (f, wRoot, ePart), outPrec)
                              in
                                case res of
                                  Zero _ => SOME (Zero vn)
                                | NonZero {unit = uu, ...} =>
                                    SOME (NonZero {valn = vn, prec = outPrec, unit = uu})
                              end
                          end
                    end
                end
            end
      end

  fun sqrtnOpt (f : field, a : t, n : int) : t option =
    if n = 0 then
      MathError.raiseError (MathError.Domain, "Padic.sqrtnOpt",
        "root index n must be nonzero")
    else if n < 0 then
      sqrtnPosInf (f, inv (f, a), IntInf.~ (IntInf.fromInt n))
    else
      sqrtnPosInf (f, a, IntInf.fromInt n)

  (* ---- Morita Gamma_p and Diamond lnGamma ---- *)

  (* Computes Gamma_p(p * y) mod p^outPrec for p <= 250 using Dwork's recurrence:
     c_0 = ... = c_{p-1} = 1, c_{k+1} = c_k + prod_{j=k-p+2}^k j * c_{k-p+1},
     Gamma_p(p * y) = sum_{k>=0} c_k * (-1)^k * binom(p * y, k). *)
  fun gammaDworkSmallP (p : IntInf.int, pyInt : IntInf.int, outPrec : int) : IntInf.int =
    let
      val pInt = IntInf.toInt p
      val capK =
        if p = twoI then 4 * outPrec + 8
        else ((pInt * pInt * outPrec + pInt - 2) div (pInt - 1)) + pInt + 4
      val vFact = vpFact (capK, p)
      val workPrec = outPrec + vFact + 4
      val mWork = powInf (p, workPrec)
      val mOut = powInf (p, outPrec)

      val cArr = Array.array (capK + 1, oneI)
      fun fillC k =
        if k >= capK then ()
        else
          let
            val ck = Array.sub (cArr, k)
            val cNext =
              if k < pInt - 1 then ck
              else
                let
                  fun prodFall (j, acc) =
                    if j > k then acc
                    else prodFall (j + 1, IntInf.mod (IntInf.* (acc, IntInf.fromInt j), mWork))
                  val fall = prodFall (k - pInt + 2, oneI)
                  val prev = Array.sub (cArr, k - pInt + 1)
                in
                  IntInf.mod (IntInf.+ (ck, IntInf.* (fall, prev)), mWork)
                end
          in
            Array.update (cArr, k + 1, cNext);
            fillC (k + 1)
          end
      val () = fillC 0

      (* b_0 = 1, b_k = (-1)^k * binom(py, k) = b_{k-1} * (k - 1 - py) / k *)
      fun sumSeries (k, bCur, acc) =
        if k > capK then IntInf.mod (acc, mOut)
        else
          let
            val ck = Array.sub (cArr, k)
            val acc' = IntInf.mod (IntInf.+ (acc, IntInf.* (ck, bCur)), mWork)
          in
            if k = capK then IntInf.mod (acc', mOut)
            else
              let
                val numFactor = IntInf.mod (IntInf.- (IntInf.fromInt k, pyInt), mWork)
                val prod = IntInf.mod (IntInf.* (bCur, numFactor), mWork)
                val (vk, mk) = Option.valOf (MathBits.valuation (IntInf.fromInt (k + 1), p))
                val shifted = IntInf.quot (prod, powInf (p, vk))
                val bNext = IntInf.mod (IntInf.* (shifted, invMod (mk, mWork)), mWork)
              in
                sumSeries (k + 1, bNext, acc')
              end
          end
    in
      sumSeries (0, oneI, zeroI)
    end

  (* Evaluates Faulhaber polynomial F_j(y) = (B_{j+1}(y) - B_{j+1}(0)) / (j + 1) mod mWork.
     By Von Staudt-Clausen, denom(B_m) is squarefree so v_p(denom(B_m)) <= 1; scaling the sum
     by p keeps every term p-integral modulo mExtra * p without truncating remainders. *)
  fun faulhaberMod (j : int, y : IntInf.int, p : IntInf.int, mWork : IntInf.int) : IntInf.int =
    let
      val j1 = j + 1
      val mJ1 =
        case MathBits.valuation (IntInf.fromInt j1, p) of
          NONE => (0, oneI)
        | SOME pair => pair
      val vJ1 = #1 mJ1
      val uJ1 = #2 mJ1
      val pShift = powInf (p, vJ1 + 1)
      val mSuper = IntInf.* (mWork, pShift)
      (* p * (B_{j+1}(y) - B_{j+1}(0)) = sum_{i=1}^{j+1} binom(j+1, i) * (p * B_{j+1-i}) * y^i *)
      fun loop (i, binomCur, yPow, acc) =
        if i > j1 then acc
        else
          let
            val bRat = Comb.bernFrac (j1 - i)
            val bNum = Rational.num bRat
            val bDen = Rational.den bRat
            val (vd, ud) = Option.valOf (MathBits.valuation (bDen, p))
            val numBase = IntInf.* (IntInf.* (binomCur, bNum), yPow)
            val numScaled =
              if vd = 0 then IntInf.mod (IntInf.* (numBase, p), mSuper)
              else IntInf.mod (numBase, mSuper)
            val term = IntInf.mod (IntInf.* (numScaled, invMod (ud, mSuper)), mSuper)
            val acc' = IntInf.mod (IntInf.+ (acc, term), mSuper)
            val binomNext = IntInf.quot (IntInf.* (binomCur, IntInf.fromInt (j1 - i)), IntInf.fromInt (i + 1))
            val yPowNext = IntInf.mod (IntInf.* (yPow, y), mSuper)
          in
            loop (i + 1, binomNext, yPowNext, acc')
          end
      val rawSum = loop (1, IntInf.fromInt j1, IntInf.mod (y, mSuper), zeroI)
      val shifted = IntInf.quot (rawSum, pShift)
    in
      IntInf.mod (IntInf.* (shifted, invMod (uJ1, mWork)), mWork)
    end

  (* Computes Gamma_p(p * y) mod p^outPrec for p > 250 using harmonic sums + Faulhaber + exp_p *)
  fun gammaFaulhaberLargeP (f : field, yInt : IntInf.int, outPrec : int) : IntInf.int =
    let
      val p = #p f
      val capJ = outPrec + logPFloor (outPrec + 4, p) + 2
      val mOut = powInf (p, outPrec)
      val vExtra = logPFloor (capJ + 1, p) + 3
      val mWork = powInf (p, outPrec + vExtra)
      val halfP = IntInf.quot (p - oneI, twoI)

      val sArr = Array.array (capJ + 1, zeroI)
      fun scanR (r, facAcc) =
        if IntInf.> (r, halfP) then facAcc
        else
          let
            val rComp = IntInf.- (p, r)
            val facNext = IntInf.mod (IntInf.* (IntInf.* (facAcc, r), rComp), mOut)
            val ri1 = invMod (r, mWork)
            val ri2 = invMod (rComp, mWork)
            fun addJ (j, rp1, rp2) =
              if j > capJ then ()
              else
                let
                  val cur = Array.sub (sArr, j)
                  val sumBoth = IntInf.mod (IntInf.+ (cur, IntInf.+ (rp1, rp2)), mWork)
                in
                  Array.update (sArr, j, sumBoth);
                  addJ (j + 1, IntInf.mod (IntInf.* (rp1, ri1), mWork),
                        IntInf.mod (IntInf.* (rp2, ri2), mWork))
                end
            val () = addJ (1, ri1, ri2)
          in
            scanR (r + oneI, facNext)
          end
      val facMod = scanR (oneI, oneI)
      val negFac = IntInf.mod (IntInf.~ facMod, mOut)
      val logFac = log (f, NonZero {valn = 0, prec = outPrec, unit = negFac})
      val yPadic = fromInt (f, yInt, outPrec)
      val initLog = mul (f, yPadic, logFac)

      fun sumFaul (j, pPow, acc) =
        if j > capJ then acc
        else
          let
            val sj = Array.sub (sArr, j)
            val fy = faulhaberMod (j, yInt, p, mWork)
            val (vj, uj) = Option.valOf (MathBits.valuation (IntInf.fromInt j, p))
            val sign = if j mod 2 = 1 then oneI else IntInf.~ oneI
            val pTerm = IntInf.quot (pPow, powInf (p, vj))
            val coeff = IntInf.mod (IntInf.* (IntInf.* (IntInf.* (sign, sj), fy),
                                              invMod (uj, mWork)), mWork)
            val prod = IntInf.mod (IntInf.* (pTerm, coeff), mWork)
            val termPadic = fromInt (f, prod, outPrec + vExtra)
            val acc' = add (f, acc, changePrec (f, termPadic, outPrec + 2))
          in
            sumFaul (j + 1, IntInf.mod (IntInf.* (pPow, p), mWork), acc')
          end

      val logVal = sumFaul (1, p, initLog)
      val expVal = exp (f, logVal)
    in
      case expVal of
        Zero _ => oneI
      | NonZero {unit, ...} => IntInf.mod (unit, mOut)
    end

  fun gamma (f : field, a : t) : t =
    let
      val p = #p f
    in
      case a of
        Zero v =>
          if v < 0 then
            MathError.raiseError (MathError.Domain, "Padic.gamma",
              "p-adic gamma requires v_p(a) >= 0")
          else if v = 0 then
            Zero 0
          else
            let
              val outPrec = if p = twoI then Int.max (1, v - 1) else v
              val () = checkPrecBudget ("Padic.gamma", p, outPrec)
            in
              NonZero {valn = 0, prec = outPrec, unit = oneI}
            end
      | NonZero {valn, prec, unit} =>
          if valn < 0 then
            MathError.raiseError (MathError.Domain, "Padic.gamma",
              "p-adic gamma requires v_p(a) >= 0")
          else
            let
              val absP = valn + prec
              val () = checkPrecBudget ("Padic.gamma", p, absP)
              val outPrec = if p = twoI then Int.max (1, absP - 1) else absP
              val mIn = powInf (p, absP)
              val mOut = powInf (p, outPrec)
              val xInt = IntInf.mod (IntInf.* (powInf (p, valn), unit), mIn)
              val r = IntInf.mod (xInt, p)
              val yInt = IntInf.quot (xInt - r, p)
              val pyInt = IntInf.mod (IntInf.* (p, yInt), powInf (p, outPrec + 4))

              fun evalGammaPy y =
                if IntInf.<= (p, IntInf.fromInt 250) then
                  gammaDworkSmallP (p, IntInf.* (p, y), outPrec)
                else
                  gammaFaulhaberLargeP (f, y, outPrec)

              val resUnit =
                if r = zeroI then
                  evalGammaPy yInt
                else if IntInf.<= (r, IntInf.quot (p + oneI, twoI)) then
                  let
                    val gp = evalGammaPy yInt
                    val pyOut = IntInf.mod (pyInt, mOut)
                    fun prodLoop (j, acc) =
                      if IntInf.>= (j, r) then acc
                      else prodLoop (j + oneI, IntInf.mod (IntInf.* (acc, IntInf.+ (j, pyOut)), mOut))
                    val pr = prodLoop (oneI, gp)
                    val signed =
                      if IntInf.rem (r, twoI) = oneI then IntInf.mod (IntInf.~ pr, mOut)
                      else pr
                  in
                    signed
                  end
                else
                  (* Reflection formula: Gamma_p(x) * Gamma_p(1 - x) = (-1)^r *)
                  let
                    val xComp = IntInf.mod (IntInf.- (oneI, xInt), mIn)
                    val rComp = IntInf.mod (xComp, p)
                    val yComp = IntInf.quot (xComp - rComp, p)
                    val gpComp = evalGammaPy yComp
                    val pyCompOut = IntInf.mod (IntInf.* (p, yComp), mOut)
                    fun prodLoop (j, acc) =
                      if IntInf.>= (j, rComp) then acc
                      else prodLoop (j + oneI, IntInf.mod (IntInf.* (acc, IntInf.+ (j, pyCompOut)), mOut))
                    val prComp = prodLoop (oneI, gpComp)
                    val g1mx =
                      if IntInf.rem (rComp, twoI) = oneI then IntInf.mod (IntInf.~ prComp, mOut)
                      else prComp
                    val invG = invMod (g1mx, mOut)
                    val signed =
                      if IntInf.rem (r, twoI) = oneI then IntInf.mod (IntInf.~ invG, mOut)
                      else invG
                  in
                    signed
                  end
            in
              NonZero {valn = 0, prec = outPrec, unit = resUnit}
            end
    end

  fun lnGamma (f : field, a : t) : t =
    case a of
      Zero v =>
        if v <= 0 then
          MathError.raiseError (MathError.Domain, "Padic.lnGamma",
            "cannot take p-adic lnGamma of zero with non-positive precision")
        else
          log (f, gamma (f, a))
    | NonZero _ =>
        if valuation a >= 0 then
          log (f, gamma (f, a))
        else
          let
            (* Diamond's Stirling expansion for v_p(a) < 0 *)
            val p = #p f
            val v = ~(valuation a)
            val rp = relPrec a
            val targetAbs = rp - v
            val half = fromRat (f, Rational.make (oneI, twoI), rp + 4)
            val aExt = changePrec (f, a, rp + 4)
            val leadTerm = sub (f, mul (f, sub (f, a, half), log (f, a)), a)
            val capCheck = targetAbs + 4
            val invA = inv (f, aExt)
            val invA2 = mul (f, invA, invA)

            fun sumBern (k, invAPow, acc) =
              let
                val k2 = 2 * k
                val k2Inf = IntInf.fromInt k2
                val denomInf = IntInf.* (k2Inf, IntInf.- (k2Inf, oneI))
                val logDenom =
                  if IntInf.<= (denomInf, oneI) then 0
                  else #1 (MathBits.logInt (denomInf, p))
                val minV = ~1 + (k2 - 1) * v - logDenom
              in
                if k >= 2 andalso minV >= capCheck then acc
                else
                  let
                    val b2k = Comb.bernFrac k2
                    val coeff = Rational./ (b2k, Rational.fromIntInf denomInf)
                    val cPadic = fromRat (f, coeff, rp + 4)
                    val term = mul (f, cPadic, invAPow)
                    val acc' = add (f, acc, term)
                  in
                    sumBern (k + 1, mul (f, invAPow, invA2), acc')
                  end
              end

            val raw = sumBern (1, invA, leadTerm)
          in
            if isZero raw then raw
            else
              let
                val vr = valuation raw
                val keepRel = targetAbs - vr
              in
                if keepRel <= 0 then Zero targetAbs
                else changePrec (f, raw, Int.min (relPrec raw, keepRel))
              end
          end

  (* ---- Formatting and RingCtx adapter ---- *)

  fun toString (f : field, x : t) : string =
    let
      val p = #p f
      val pStr = IntInf.toString p
    in
      case x of
        Zero v => "O(" ^ pStr ^ "^" ^ intToAscii v ^ ")"
      | NonZero {valn, prec, unit} =>
          let
            fun decompose (i, rem, acc) =
              if i >= prec then List.rev acc
              else
                let
                  val (q, d) = IntInf.quotRem (rem, p)
                in
                  if d = zeroI then decompose (i + 1, q, acc)
                  else
                    let
                      val exp = valn + i
                      val term =
                        if exp = 0 then IntInf.toString d
                        else if exp = 1 then
                          (if d = oneI then pStr else IntInf.toString d ^ "*" ^ pStr)
                        else
                          (if d = oneI then pStr ^ "^" ^ intToAscii exp
                           else IntInf.toString d ^ "*" ^ pStr ^ "^" ^ intToAscii exp)
                    in
                      decompose (i + 1, q, term :: acc)
                    end
                end
            val terms = decompose (0, unit, [])
            val oTerm = "O(" ^ pStr ^ "^" ^ intToAscii (valn + prec) ^ ")"
          in
            String.concatWith " + " (terms @ [oTerm])
          end
    end

  fun valuedFieldCtx (f : field, defaultPrec : int) : t RingCtx.valued_field_ctx =
    if defaultPrec < 1 then
      MathError.raiseError (MathError.Precision, "Padic.valuedFieldCtx",
        "defaultPrec must be >= 1")
    else
      let
        val p = #p f
        val () = checkPrecBudget ("Padic.valuedFieldCtx", p, defaultPrec)
        val rCtx : t RingCtx.ring_ctx = {
          name = "Q_" ^ IntInf.toString p,
          isCommutative = true,
          characteristic = zeroI,
          zero = Zero defaultPrec,
          one = fromInt (f, oneI, defaultPrec),
          isZero = isZero,
          equal = fn (a, b) => isZero (sub (f, a, b)),
          compare = fn (a, b) =>
            case (a, b) of
              (Zero va, Zero vb) => Int.compare (va, vb)
            | (Zero _, NonZero _) => LESS
            | (NonZero _, Zero _) => GREATER
            | (NonZero {valn = va, prec = pa, unit = ua},
               NonZero {valn = vb, prec = pb, unit = ub}) =>
                (case Int.compare (va, vb) of
                   EQUAL =>
                     (case Int.compare (pa, pb) of
                        EQUAL => IntInf.compare (ua, ub)
                      | ord => ord)
                 | ord => ord),
          toString = fn x => toString (f, x),
          add = fn (a, b) => add (f, a, b),
          sub = fn (a, b) => sub (f, a, b),
          neg = fn a => neg (f, a),
          mul = fn (a, b) => mul (f, a, b),
          fromInt = fn n => fromInt (f, n, defaultPrec),
          invOpt = fn a => if isZero a then NONE else SOME (inv (f, a))
        }
        val fCtx : t RingCtx.field_ctx = {
          ring = rCtx,
          inv = fn a => inv (f, a),
          divF = fn (a, b) => divF (f, a, b),
          fromRational = fn r => fromRat (f, r, defaultPrec)
        }
      in
        {
          field = fCtx,
          valuation = fn x => if isZero x then NONE else SOME (valuation x),
          precision = fn x => if isZero x then NONE else SOME (relPrec x)
        }
      end
end
