(* Unramified extensions `Q_{p^f}` (Conway lifts from `FiniteField`) and
   totally ramified Eisenstein extensions of `Q_p` / `Q_{p^f}` with exact
   fixed- and free-precision arithmetic, Teichmuller lifts, Frobenius,
   norm/trace/minPoly, Hensel roots/factorization, local CFT, and `RingCtx`
   adapters.

   Implements: PADIC_EXT *)

structure PadicExt :> PADIC_EXT =
struct
  datatype prec_mode =
      FixedPrec of int
    | FreePrec of int

  (* ok_elt: length-f vector of IntInf coefficients c_0 + c_1*t + ... + c_{f-1}*t^{f-1} *)
  type ok_elt = IntInf.int vector

  (* ol_elt: length-e vector of ok_elt coefficients d_0 + d_1*pi + ... + d_{e-1}*pi^{e-1} *)
  type ol_elt = ok_elt vector

  type ext = {
    p : IntInf.int,
    qp : Padic.field,
    e : int,
    f : int,
    mode : prec_mode,
    defPrec : int,
    unramPoly : IntPoly.t,
    unramMod : IntInf.int vector,
    eisenExact : ok_elt vector,
    eisenInQp : bool,
    resField : FiniteField.field
  }

  datatype elt =
      Zero of int
    | NonZero of {
        valn : int,
        relPrec : int,
        unit : ol_elt
      }

  type artin_symbol = {
    isTrivial : bool,
    frobExp : int,
    rootOfUnity : elt,
    applyOpt : (elt -> elt) option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small integer and modular helpers ---- *)

  fun intToAscii (n : int) : string =
    if n < 0 then "-" ^ IntInf.toString (IntInf.~ (IntInf.fromInt n))
    else Int.toString n

  fun ceilDiv (a : int, b : int) : int =
    if a >= 0 then (a + b - 1) div b
    else a div b

  fun floorDiv (a : int, b : int) : int =
    if a >= 0 then a div b
    else ~((~a + b - 1) div b)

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

  fun invMod (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      val {g, u, ...} = extGcdInf (IntInf.mod (a, m), m)
    in
      if g <> oneI then
        MathError.raiseError (MathError.DivByZero, "PadicExt.invMod",
          "element not invertible modulo p^k")
      else
        IntInf.mod (u, m)
    end

  fun vpInt (n : IntInf.int, p : IntInf.int) : int option =
    case MathBits.valuation (n, p) of
      NONE => NONE
    | SOME (v, _) => SOME v

  fun vpIntPos (n : int, p : IntInf.int) : int =
    case MathBits.valuation (IntInf.fromInt n, p) of
      NONE => 0
    | SOME (v, _) => v

  fun modePrec (mode : prec_mode) : int =
    case mode of
      FixedPrec n => n
    | FreePrec n => n

  fun validateMode (oper : string, mode : prec_mode) : int =
    let
      val n = modePrec mode
    in
      if n < 1 then
        MathError.raiseError (MathError.Precision, oper,
          "precision must be >= 1")
      else n
    end

  fun capPrec (k : ext, rp : int) : int =
    case #mode k of
      FixedPrec cap => Int.min (rp, cap)
    | FreePrec _ => rp

  fun mBound (e : int, span : int, i : int) : int =
    Int.max (0, ceilDiv (span - i, e))

  (* ---- Unramified O_{K_ur} = (Z/mZ)[t]/(U(t)) arithmetic ---- *)

  fun okZero (f : int) : ok_elt = Vector.tabulate (f, fn _ => zeroI)

  fun okOne (f : int) : ok_elt = Vector.tabulate (f, fn i => if i = 0 then oneI else zeroI)

  fun okFromInt (f : int, m : IntInf.int, c : IntInf.int) : ok_elt =
    Vector.tabulate (f, fn i => if i = 0 then IntInf.mod (c, m) else zeroI)

  fun okIsZero (a : ok_elt) : bool = Vector.all (fn c => c = zeroI) a

  fun okMod (m : IntInf.int, a : ok_elt) : ok_elt =
    if m = oneI then okZero (Vector.length a)
    else Vector.map (fn c => IntInf.mod (c, m)) a

  fun okAdd (m : IntInf.int, a : ok_elt, b : ok_elt) : ok_elt =
    Vector.tabulate (Vector.length a, fn i =>
      IntInf.mod (IntInf.+ (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun okSub (m : IntInf.int, a : ok_elt, b : ok_elt) : ok_elt =
    Vector.tabulate (Vector.length a, fn i =>
      IntInf.mod (IntInf.- (Vector.sub (a, i), Vector.sub (b, i)), m))

  fun okNeg (m : IntInf.int, a : ok_elt) : ok_elt =
    Vector.map (fn c => IntInf.mod (IntInf.~ c, m)) a

  fun okScale (m : IntInf.int, s : IntInf.int, a : ok_elt) : ok_elt =
    let
      val sm = IntInf.mod (s, m)
    in
      Vector.map (fn c => IntInf.mod (IntInf.* (sm, c), m)) a
    end

  fun okMul (m : IntInf.int, uMod : IntInf.int vector, a : ok_elt, b : ok_elt) : ok_elt =
    let
      val f = Vector.length a
    in
      if f = 1 then
        Vector.fromList [IntInf.mod (IntInf.* (Vector.sub (a, 0), Vector.sub (b, 0)), m)]
      else
        let
          val prod = Array.array (2 * f, zeroI)
          fun outer i =
            if i >= f then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= f then ()
                  else
                    let
                      val idx = i + j
                      val v = IntInf.+ (Array.sub (prod, idx), IntInf.* (ai, Vector.sub (b, j)))
                    in
                      Array.update (prod, idx, v);
                      inner (j + 1)
                    end
              in
                if ai <> zeroI then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
          fun reduce d =
            if d < f then ()
            else
              let
                val cd = IntInf.mod (Array.sub (prod, d), m)
              in
                if cd = zeroI then reduce (d - 1)
                else
                  let
                    val shift = d - f
                    fun subJ j =
                      if j >= f then ()
                      else
                        let
                          val idx = shift + j
                          val v = IntInf.- (Array.sub (prod, idx),
                                            IntInf.* (cd, Vector.sub (uMod, j)))
                        in
                          Array.update (prod, idx, v);
                          subJ (j + 1)
                        end
                  in
                    subJ 0;
                    Array.update (prod, d, zeroI);
                    reduce (d - 1)
                  end
              end
          val () = reduce (2 * f - 1)
        in
          Vector.tabulate (f, fn i => IntInf.mod (Array.sub (prod, i), m))
        end
    end

  fun okVal (p : IntInf.int, a : ok_elt) : int option =
    Vector.foldl (fn (c, best) =>
      case vpInt (c, p) of
        NONE => best
      | SOME v =>
          case best of
            NONE => SOME v
          | SOME b => SOME (Int.min (v, b))) NONE a

  fun okDivPowP (p : IntInf.int, a : ok_elt, r : int) : ok_elt =
    if r <= 0 then a
    else
      let
        val pr = powInf (p, r)
      in
        Vector.map (fn c => IntInf.quot (c, pr)) a
      end

  fun okToFp (p : IntInf.int, ff : FiniteField.field, a : ok_elt) : FiniteField.elt =
    FiniteField.fromCoeffs (ff, Vector.map (fn c => IntInf.mod (c, p)) a)

  fun okFromFp (p : IntInf.int, ff : FiniteField.field, x : FiniteField.elt) : ok_elt =
    let
      val f = FiniteField.degree ff
      val cs = FiniteField.toCoeffs (ff, x)
    in
      Vector.tabulate (f, fn i =>
        if i < Vector.length cs then IntInf.mod (Vector.sub (cs, i), p) else zeroI)
    end

  (* Invert a unit in O_{K_ur} / (p^M) via quadratic Hensel lifting *)
  fun okInvMod (p : IntInf.int, uMod : IntInf.int vector, ff : FiniteField.field,
                mExp : int, a : ok_elt) : ok_elt =
    let
      val f = Vector.length a
      val aFp = okToFp (p, ff, a)
      val () =
        if FiniteField.isZero aFp then
          MathError.raiseError (MathError.DivByZero, "PadicExt.okInvMod",
            "non-unit in O_{K_ur}")
        else ()
      val inv0 = okFromFp (p, ff, FiniteField.inv (ff, aFp))
      fun lift (w, curExp) =
        if curExp >= mExp then okMod (powInf (p, mExp), w)
        else
          let
            val nextExp = Int.min (mExp, 2 * curExp)
            val mNext = powInf (p, nextExp)
            val aw = okMul (mNext, uMod, okMod (mNext, a), w)
            val twoMinusAw = okSub (mNext, okFromInt (f, mNext, twoI), aw)
            val wNext = okMul (mNext, uMod, w, twoMinusAw)
          in
            lift (wNext, nextExp)
          end
    in
      lift (inv0, 1)
    end

  (* ---- Tower O_L = O_{K_ur}[pi]/(E(pi)) arithmetic ---- *)

  fun olZero (e : int, f : int) : ol_elt = Vector.tabulate (e, fn _ => okZero f)

  fun olOne (e : int, f : int) : ol_elt =
    Vector.tabulate (e, fn i => if i = 0 then okOne f else okZero f)

  fun olCanonical (k : ext, span : int, w : ol_elt) : ol_elt =
    let
      val p = #p k
      val e = #e k
      val f = #f k
    in
      Vector.tabulate (e, fn i =>
        let
          val mi = mBound (e, span, i)
        in
          if mi <= 0 then okZero f
          else okMod (powInf (p, mi), Vector.sub (w, i))
        end)
    end

  fun olVal (k : ext, w : ol_elt) : int option =
    let
      val p = #p k
      val e = #e k
      fun go (i, best) =
        if i >= e then best
        else
          case okVal (p, Vector.sub (w, i)) of
            NONE => go (i + 1, best)
          | SOME vp =>
              let
                val vl = e * vp + i
                val best' =
                  case best of
                    NONE => SOME vl
                  | SOME b => SOME (Int.min (vl, b))
              in
                go (i + 1, best')
              end
    in
      go (0, NONE)
    end

  fun olAddMod (m : IntInf.int, a : ol_elt, b : ol_elt) : ol_elt =
    Vector.tabulate (Vector.length a, fn i =>
      okAdd (m, Vector.sub (a, i), Vector.sub (b, i)))

  fun olSubMod (m : IntInf.int, a : ol_elt, b : ol_elt) : ol_elt =
    Vector.tabulate (Vector.length a, fn i =>
      okSub (m, Vector.sub (a, i), Vector.sub (b, i)))

  fun olNegMod (m : IntInf.int, a : ol_elt) : ol_elt =
    Vector.map (fn c => okNeg (m, c)) a

  fun olMulMod (k : ext, m : IntInf.int, a : ol_elt, b : ol_elt) : ol_elt =
    let
      val e = #e k
      val f = #f k
      val uMod = #unramMod k
      val eisen = #eisenExact k
    in
      if e = 1 then
        Vector.fromList [okMul (m, uMod, Vector.sub (a, 0), Vector.sub (b, 0))]
      else
        let
          val prod = Array.array (2 * e, okZero f)
          fun outer i =
            if i >= e then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= e then ()
                  else
                    let
                      val idx = i + j
                      val term = okMul (m, uMod, ai, Vector.sub (b, j))
                    in
                      Array.update (prod, idx, okAdd (m, Array.sub (prod, idx), term));
                      inner (j + 1)
                    end
              in
                if not (okIsZero ai) then inner 0 else ();
                outer (i + 1)
              end
          val () = outer 0
          fun reduce d =
            if d < e then ()
            else
              let
                val cd = Array.sub (prod, d)
              in
                if okIsZero cd then reduce (d - 1)
                else
                  let
                    val shift = d - e
                    fun subJ j =
                      if j >= e then ()
                      else
                        let
                          val idx = shift + j
                          val ej = okMod (m, Vector.sub (eisen, j))
                          val term = okMul (m, uMod, cd, ej)
                        in
                          Array.update (prod, idx, okSub (m, Array.sub (prod, idx), term));
                          subJ (j + 1)
                        end
                  in
                    subJ 0;
                    Array.update (prod, d, okZero f);
                    reduce (d - 1)
                  end
              end
          val () = reduce (2 * e - 1)
        in
          Vector.tabulate (e, fn i => Array.sub (prod, i))
        end
    end

  fun olMul (k : ext, span : int, a : ol_elt, b : ol_elt) : ol_elt =
    let
      val m = powInf (#p k, ceilDiv (span, #e k))
    in
      olCanonical (k, span, olMulMod (k, m, a, b))
    end

  fun olPowMod (k : ext, span : int, a : ol_elt, n : int) : ol_elt =
    let
      val e = #e k
      val f = #f k
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else
          let
            val acc' = if exp mod 2 = 1 then olMul (k, span, acc, base) else acc
          in
            go (olMul (k, span, base, base), exp div 2, acc')
          end
    in
      go (olCanonical (k, span, a), n, olOne (e, f))
    end

  (* Invert a unit in O_L / (pi^span) via quadratic Hensel lifting *)
  fun olInv (k : ext, span : int, u : ol_elt) : ol_elt =
    let
      val p = #p k
      val e = #e k
      val f = #f k
      val ff = #resField k
      val u0Fp = okToFp (p, ff, Vector.sub (u, 0))
      val () =
        if FiniteField.isZero u0Fp then
          MathError.raiseError (MathError.DivByZero, "PadicExt.olInv",
            "attempted to invert non-unit in O_L")
        else ()
      val inv0Ok = okFromFp (p, ff, FiniteField.inv (ff, u0Fp))
      val w0 = Vector.tabulate (e, fn i => if i = 0 then inv0Ok else okZero f)
      val twoOl = Vector.tabulate (e, fn i =>
        if i = 0 then Vector.tabulate (f, fn j => if j = 0 then twoI else zeroI)
        else okZero f)
      fun lift (w, curSpan) =
        if curSpan >= span then olCanonical (k, span, w)
        else
          let
            val nextSpan = Int.min (span, 2 * curSpan)
            val mNext = powInf (p, ceilDiv (nextSpan, e))
            val uw = olMulMod (k, mNext, u, w)
            val diff = olSubMod (mNext, twoOl, uw)
            val wNext = olCanonical (k, nextSpan, olMulMod (k, mNext, w, diff))
          in
            lift (wNext, nextSpan)
          end
    in
      lift (w0, 1)
    end

  (* Unit W in O_L^* satisfying pi^e = p * W *)
  fun unitW (k : ext, span : int) : ol_elt =
    let
      val p = #p k
      val e = #e k
      val f = #f k
    in
      if e = 1 then olOne (1, f)
      else
        let
          val m = powInf (p, ceilDiv (span, e))
          val eisen = #eisenExact k
          val raw = Vector.tabulate (e, fn i =>
            okNeg (m, okDivPowP (p, Vector.sub (eisen, i), 1)))
        in
          olCanonical (k, span, raw)
        end
    end

  (* Multiply w (known mod pi^span) by pi^s (s >= 0), returning canonical mod pi^span *)
  fun mulByPiPow (k : ext, w : ol_elt, s : int, span : int) : ol_elt =
    if s >= span then olZero (#e k, #f k)
    else if s = 0 then olCanonical (k, span, w)
    else
      let
        val p = #p k
        val e = #e k
        val f = #f k
      in
        if e = 1 then
          let
            val m = powInf (p, span)
            val ps = powInf (p, s)
          in
            Vector.fromList [okScale (m, ps, Vector.sub (w, 0))]
          end
        else
          let
            val q = s div e
            val r = s mod e
            val remSpan = span - q * e
            val wQ =
              if q = 0 then olCanonical (k, remSpan, w)
              else
                let
                  val wUnit = unitW (k, remSpan)
                  val wPow = olPowMod (k, remSpan, wUnit, q)
                in
                  olMul (k, remSpan, w, wPow)
                end
            val wQR =
              if r = 0 then wQ
              else
                let
                  val piR = Vector.tabulate (e, fn i => if i = r then okOne f else okZero f)
                in
                  olMul (k, remSpan, wQ, piR)
                end
            val pq = powInf (p, q)
            val scaled = Vector.map (fn ok => Vector.map (fn c => IntInf.* (c, pq)) ok) wQR
          in
            olCanonical (k, span, scaled)
          end
      end

  (* Divide w (known mod pi^span, with v_L(w) >= 1) by pi, exact mod pi^{span - 1} *)
  fun divByPiOnce (k : ext, w : ol_elt, span : int) : ol_elt =
    let
      val p = #p k
      val e = #e k
      val f = #f k
      val uMod = #unramMod k
      val ff = #resField k
      val eisen = #eisenExact k
      val nextSpan = span - 1
    in
      if e = 1 then
        let
          val mNext = powInf (p, nextSpan)
        in
          Vector.fromList [okMod (mNext, okDivPowP (p, Vector.sub (w, 0), 1))]
        end
      else
        let
          val mExp = ceilDiv (span, e)
          val m = powInf (p, mExp)
          val d0 = okDivPowP (p, Vector.sub (w, 0), 1)
          val u0 = okDivPowP (p, Vector.sub (eisen, 0), 1)
          val u0Inv = okInvMod (p, uMod, ff, mExp, u0)
          val negFactor = okNeg (m, okMul (m, uMod, u0Inv, d0))
          val raw = Vector.tabulate (e, fn j =>
            if j = e - 1 then negFactor
            else
              let
                val aj1 = okMod (m, Vector.sub (eisen, j + 1))
                val fromD0 = okMul (m, uMod, negFactor, aj1)
              in
                okAdd (m, fromD0, Vector.sub (w, j + 1))
              end)
        in
          olCanonical (k, nextSpan, raw)
        end
    end

  (* Divide w (known mod pi^span, v_L(w) = d < span) by pi^d, exact mod pi^{span - d} *)
  fun divByPiPow (k : ext, w : ol_elt, d : int, span : int) : ol_elt =
    if d = 0 then olCanonical (k, span, w)
    else
      let
        val p = #p k
        val e = #e k
      in
        if e = 1 then
          let
            val mNext = powInf (p, span - d)
          in
            Vector.fromList [okMod (mNext, okDivPowP (p, Vector.sub (w, 0), d))]
          end
        else
          let
            val q = d div e
            val r = d mod e
            val span1 = span - q * e
            val w1 =
              if q = 0 then w
              else Vector.map (fn ok => okDivPowP (p, ok, q)) w
            val w2 =
              if q = 0 then olCanonical (k, span1, w1)
              else
                let
                  val wUnit = unitW (k, span1)
                  val wInv = olInv (k, span1, wUnit)
                  val wInvQ = olPowMod (k, span1, wInv, q)
                in
                  olMul (k, span1, w1, wInvQ)
                end
            fun stepR (cur, remR, curSpan) =
              if remR <= 0 then olCanonical (k, curSpan, cur)
              else stepR (divByPiOnce (k, cur, curSpan), remR - 1, curSpan - 1)
          in
            stepR (w2, r, span1)
          end
      end

  (* ---- Field construction ---- *)

  fun baseField (p : IntInf.int, mode : prec_mode) : ext =
    let
      val qp = Padic.makeField p
      val dp = validateMode ("PadicExt.baseField", mode)
      val uPoly = IntPoly.x
      val uMod = Vector.fromList [zeroI, oneI]
      val ff = FiniteField.init (p, 1)
    in
      {
        p = p,
        qp = qp,
        e = 1,
        f = 1,
        mode = mode,
        defPrec = dp,
        unramPoly = uPoly,
        unramMod = uMod,
        eisenExact = Vector.fromList [Vector.fromList [IntInf.~ p]],
        eisenInQp = true,
        resField = ff
      }
    end

  fun unramified (p : IntInf.int, f : int, mode : prec_mode) : ext =
    let
      val qp = Padic.makeField p
      val dp = validateMode ("PadicExt.unramified", mode)
      val () =
        if f < 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.unramified",
            "inertia degree f must be >= 1")
        else ()
      val ff = FiniteField.init (p, f)
      val modVec = FiniteField.modulusPoly ff
      val uPoly = IntPoly.fromCoeffs modVec
    in
      {
        p = p,
        qp = qp,
        e = 1,
        f = f,
        mode = mode,
        defPrec = dp,
        unramPoly = uPoly,
        unramMod = modVec,
        eisenExact = Vector.fromList [Vector.tabulate (f, fn i => if i = 0 then IntInf.~ p else zeroI)],
        eisenInQp = true,
        resField = ff
      }
    end

  fun unramifiedFromPoly (p : IntInf.int, poly : IntPoly.t, mode : prec_mode) : ext =
    let
      val qp = Padic.makeField p
      val dp = validateMode ("PadicExt.unramifiedFromPoly", mode)
      val d = IntPoly.degree poly
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.unramifiedFromPoly",
            "polynomial degree must be >= 1")
        else if IntPoly.lead poly <> oneI then
          MathError.raiseError (MathError.Domain, "PadicExt.unramifiedFromPoly",
            "defining polynomial must be monic")
        else ()
      val modVec = Vector.tabulate (d + 1, fn i => IntPoly.coeff (poly, i))
      val modFp = Vector.map (fn c => IntInf.mod (c, p)) modVec
      val ff = FiniteField.fromPoly (p, modFp)
    in
      {
        p = p,
        qp = qp,
        e = 1,
        f = d,
        mode = mode,
        defPrec = dp,
        unramPoly = poly,
        unramMod = modVec,
        eisenExact = Vector.fromList [Vector.tabulate (d, fn i => if i = 0 then IntInf.~ p else zeroI)],
        eisenInQp = true,
        resField = ff
      }
    end

  fun totallyRamified (base : ext, eisenPoly : IntPoly.t) : ext =
    let
      val () =
        if #e base <> 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.totallyRamified",
            "base field must be unramified")
        else ()
      val p = #p base
      val f = #f base
      val d = IntPoly.degree eisenPoly
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.totallyRamified",
            "Eisenstein polynomial degree must be >= 1")
        else if IntPoly.lead eisenPoly <> oneI then
          MathError.raiseError (MathError.Domain, "PadicExt.totallyRamified",
            "Eisenstein polynomial must be monic")
        else ()
      fun checkCoeff i =
        if i >= d then ()
        else
          let
            val ci = IntPoly.coeff (eisenPoly, i)
          in
            if i = 0 then
              (case vpInt (ci, p) of
                 SOME 1 => checkCoeff (i + 1)
               | _ =>
                   MathError.raiseError (MathError.Domain, "PadicExt.totallyRamified",
                     "constant term must have p-adic valuation 1"))
            else
              (case vpInt (ci, p) of
                 NONE => checkCoeff (i + 1)
               | SOME v =>
                   if v >= 1 then checkCoeff (i + 1)
                   else
                     MathError.raiseError (MathError.Domain, "PadicExt.totallyRamified",
                       "all non-leading coefficients must be divisible by p"))
          end
      val () = checkCoeff 0
      val eisenExact = Vector.tabulate (d, fn i =>
        let val ci = IntPoly.coeff (eisenPoly, i)
        in Vector.tabulate (f, fn j => if j = 0 then ci else zeroI) end)
      val newMode =
        case #mode base of
          FixedPrec n => FixedPrec (n * d)
        | FreePrec n => FreePrec (n * d)
    in
      {
        p = p,
        qp = #qp base,
        e = d,
        f = f,
        mode = newMode,
        defPrec = #defPrec base * d,
        unramPoly = #unramPoly base,
        unramMod = #unramMod base,
        eisenExact = eisenExact,
        eisenInQp = true,
        resField = #resField base
      }
    end

  fun totallyRamifiedOver (base : ext, eisenPoly : elt PolyCtx.poly) : ext =
    let
      val () =
        if #e base <> 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
            "base field must be unramified")
        else ()
      val p = #p base
      val f = #f base
      val d = Vector.length eisenPoly - 1
      val () =
        if d < 1 then
          MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
            "Eisenstein polynomial degree must be >= 1")
        else ()
      (* Check monic leading term *)
      val leadC = Vector.sub (eisenPoly, d)
      val () =
        case leadC of
          Zero _ =>
            MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
              "Eisenstein polynomial must be monic")
        | NonZero {valn, unit, ...} =>
            if valn <> 0 orelse Vector.length unit <> 1 orelse
               Vector.length (Vector.sub (unit, 0)) <> f orelse
               Vector.sub (Vector.sub (unit, 0), 0) <> oneI orelse
               not (Vector.all (fn idx => idx = 0 orelse Vector.sub (Vector.sub (unit, 0), idx) = zeroI)
                      (Vector.tabulate (f, fn i => i))) then
              MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
                "Eisenstein polynomial must be monic")
            else ()
      fun liftCoeff (i : int) : ok_elt * bool =
        case Vector.sub (eisenPoly, i) of
          Zero _ =>
            if i = 0 then
              MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
                "constant term must have valuation 1")
            else (okZero f, true)
        | NonZero {valn, unit, ...} =>
            let
              val () =
                if Vector.length unit <> 1 orelse Vector.length (Vector.sub (unit, 0)) <> f then
                  MathError.raiseError (MathError.RingMismatch, "PadicExt.totallyRamifiedOver",
                    "coefficient does not belong to base unramified field")
                else if i = 0 andalso valn <> 1 then
                  MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
                    "constant term must have valuation 1")
                else if i > 0 andalso valn < 1 then
                  MathError.raiseError (MathError.Domain, "PadicExt.totallyRamifiedOver",
                    "non-leading coefficients must have valuation >= 1")
                else ()
              val pv = powInf (p, valn)
              val u0 = Vector.sub (unit, 0)
              val lifted = Vector.map (fn c => IntInf.* (c, pv)) u0
              val inQp = Vector.all (fn idx => idx = 0 orelse Vector.sub (lifted, idx) = zeroI)
                           (Vector.tabulate (f, fn j => j))
            in
              (lifted, inQp)
            end
      val liftedList = List.tabulate (d, liftCoeff)
      val eisenExact = Vector.fromList (List.map #1 liftedList)
      val inQp = List.all #2 liftedList
      val newMode =
        case #mode base of
          FixedPrec n => FixedPrec (n * d)
        | FreePrec n => FreePrec (n * d)
    in
      {
        p = p,
        qp = #qp base,
        e = d,
        f = f,
        mode = newMode,
        defPrec = #defPrec base * d,
        unramPoly = #unramPoly base,
        unramMod = #unramMod base,
        eisenExact = eisenExact,
        eisenInQp = inQp,
        resField = #resField base
      }
    end

  fun prime (k : ext) : IntInf.int = #p k
  fun ramIndex (k : ext) : int = #e k
  fun inertiaDeg (k : ext) : int = #f k
  fun degree (k : ext) : int = #e k * #f k
  fun precMode (k : ext) : prec_mode = #mode k
  fun defaultPrec (k : ext) : int = #defPrec k
  fun unramPoly (k : ext) : IntPoly.t = #unramPoly k
  fun residueField (k : ext) : FiniteField.field = #resField k

  fun unramSubfield (k : ext) : ext =
    let
      val e = #e k
      val dp = Int.max (1, ceilDiv (#defPrec k, e))
      val m =
        case #mode k of
          FixedPrec n => FixedPrec (Int.max (1, ceilDiv (n, e)))
        | FreePrec n => FreePrec (Int.max (1, ceilDiv (n, e)))
    in
      {
        p = #p k,
        qp = #qp k,
        e = 1,
        f = #f k,
        mode = m,
        defPrec = dp,
        unramPoly = #unramPoly k,
        unramMod = #unramMod k,
        eisenExact = Vector.fromList [Vector.tabulate (#f k, fn i => if i = 0 then IntInf.~ (#p k) else zeroI)],
        eisenInQp = true,
        resField = #resField k
      }
    end

  (* ---- Element construction and inspection ---- *)

  fun zero (_ : ext, valn : int) : elt = Zero valn

  fun isZero (x : elt) : bool =
    case x of
      Zero _ => true
    | NonZero _ => false

  fun valuation (x : elt) : int =
    case x of
      Zero v => v
    | NonZero {valn, ...} => valn

  fun ratValuation (k : ext, x : elt) : Rational.t =
    Rational.make (IntInf.fromInt (valuation x), IntInf.fromInt (#e k))

  fun relPrec (x : elt) : int =
    case x of
      Zero _ => 0
    | NonZero {relPrec, ...} => relPrec

  fun absPrec (x : elt) : int =
    case x of
      Zero v => v
    | NonZero {valn, relPrec, ...} => valn + relPrec

  fun one (k : ext) : elt =
    NonZero {
      valn = 0,
      relPrec = #defPrec k,
      unit = olOne (#e k, #f k)
    }

  fun uniformizer (k : ext) : elt =
    NonZero {
      valn = 1,
      relPrec = #defPrec k,
      unit = olOne (#e k, #f k)
    }

  fun unramGen (k : ext) : elt =
    let
      val f = #f k
      val e = #e k
      val dp = #defPrec k
    in
      if f = 1 then
        Zero dp
      else
        let
          val tOk = Vector.tabulate (f, fn j => if j = 1 then oneI else zeroI)
          val u = Vector.tabulate (e, fn i => if i = 0 then tOk else okZero f)
        in
          NonZero {valn = 0, relPrec = dp, unit = olCanonical (k, dp, u)}
        end
    end

  fun fromIntPrec (k : ext, n : IntInf.int, rp : int) : elt =
    if rp < 1 then
      MathError.raiseError (MathError.Precision, "PadicExt.fromIntPrec",
        "relPrec must be >= 1")
    else
      let
        val p = #p k
        val e = #e k
        val f = #f k
        val rpC = capPrec (k, rp)
      in
        case MathBits.valuation (n, p) of
          NONE => Zero rpC
        | SOME (vp, uInt) =>
            let
              val valn = vp * e
              val m = powInf (p, ceilDiv (rpC, e))
              val uOl = Vector.tabulate (e, fn i =>
                if i = 0 then okFromInt (f, m, uInt) else okZero f)
              val unitFin =
                if e = 1 orelse vp = 0 then olCanonical (k, rpC, uOl)
                else
                  (* p^vp = pi^{vp*e} * W^{-vp} *)
                  let
                    val w = unitW (k, rpC)
                    val wInv = olInv (k, rpC, w)
                    val wInvPow = olPowMod (k, rpC, wInv, vp)
                  in
                    olMul (k, rpC, uOl, wInvPow)
                  end
            in
              NonZero {valn = valn, relPrec = rpC, unit = unitFin}
            end
      end

  fun fromInt (k : ext, n : IntInf.int) : elt = fromIntPrec (k, n, #defPrec k)

  fun fromRatPrec (k : ext, r : Rational.t, rp : int) : elt =
    if rp < 1 then
      MathError.raiseError (MathError.Precision, "PadicExt.fromRatPrec",
        "relPrec must be >= 1")
    else if Rational.isZero r then Zero (capPrec (k, rp))
    else
      let
        val p = #p k
        val e = #e k
        val f = #f k
        val rpC = capPrec (k, rp)
        val (vn, un) = Option.valOf (MathBits.valuation (Rational.num r, p))
        val (vd, ud) = Option.valOf (MathBits.valuation (Rational.den r, p))
        val vp = vn - vd
        val valn = vp * e
        val m = powInf (p, ceilDiv (rpC, e))
        val uInt = IntInf.mod (IntInf.* (un, invMod (ud, m)), m)
        val uOl = Vector.tabulate (e, fn i =>
          if i = 0 then okFromInt (f, m, uInt) else okZero f)
        val unitFin =
          if e = 1 orelse vp = 0 then olCanonical (k, rpC, uOl)
          else if vp > 0 then
            let
              val wInv = olInv (k, rpC, unitW (k, rpC))
              val wInvPow = olPowMod (k, rpC, wInv, vp)
            in
              olMul (k, rpC, uOl, wInvPow)
            end
          else
            let
              val wPow = olPowMod (k, rpC, unitW (k, rpC), ~vp)
            in
              olMul (k, rpC, uOl, wPow)
            end
      in
        NonZero {valn = valn, relPrec = rpC, unit = unitFin}
      end

  fun fromRat (k : ext, r : Rational.t) : elt = fromRatPrec (k, r, #defPrec k)

  fun fromPadic (k : ext, x : Padic.t) : elt =
    let
      val e = #e k
    in
      if Padic.isZero x then Zero (Padic.valuation x * e)
      else
        let
          val rp = capPrec (k, Padic.relPrec x * e)
          val lifted = Padic.lift (#qp k, x)
        in
          fromRatPrec (k, lifted, rp)
        end
    end

  fun fromTowerCoeffs (k : ext, coeffs : IntInf.int vector vector, rp : int) : elt =
    let
      val e = #e k
      val f = #f k
      val () =
        if rp < 1 then
          MathError.raiseError (MathError.Precision, "PadicExt.fromTowerCoeffs",
            "relPrec must be >= 1")
        else if Vector.length coeffs <> e orelse
                not (Vector.all (fn row => Vector.length row = f) coeffs) then
          MathError.raiseError (MathError.DimensionMismatch, "PadicExt.fromTowerCoeffs",
            "coefficient matrix must have dimensions ramIndex x inertiaDeg")
        else ()
      val rpC = capPrec (k, rp)
    in
      case olVal (k, coeffs) of
        NONE => Zero rpC
      | SOME d =>
          let
            val span = d + rpC
            val canon = olCanonical (k, span, coeffs)
            val u = divByPiPow (k, canon, d, span)
          in
            NonZero {valn = d, relPrec = rpC, unit = u}
          end
    end

  fun toUnitCoeffs (k : ext, x : elt) : IntInf.int vector vector =
    case x of
      Zero _ => olZero (#e k, #f k)
    | NonZero {unit, ...} => unit

  fun changePrec (k : ext, x : elt, newRelPrec : int) : elt =
    if newRelPrec < 0 then
      MathError.raiseError (MathError.Precision, "PadicExt.changePrec",
        "newRelPrec must be >= 0")
    else if newRelPrec = 0 then Zero (valuation x)
    else
      case x of
        Zero v => Zero v
      | NonZero {valn, relPrec = rp, unit} =>
          let
            val target = capPrec (k, newRelPrec)
          in
            if target = rp then x
            else NonZero {valn = valn, relPrec = target, unit = olCanonical (k, target, unit)}
          end

  fun embedFromUnram (k : ext, x : elt) : elt =
    let
      val e = #e k
      val f = #f k
    in
      case x of
        Zero v => Zero (v * e)
      | NonZero {valn, relPrec = rp, unit} =>
          let
            val () =
              if Vector.length unit <> 1 orelse Vector.length (Vector.sub (unit, 0)) <> f then
                MathError.raiseError (MathError.RingMismatch, "PadicExt.embedFromUnram",
                  "element does not belong to maximal unramified subfield")
              else ()
            val rpNew = capPrec (k, rp * e)
            val u0 = Vector.sub (unit, 0)
            val uOl = Vector.tabulate (e, fn i => if i = 0 then u0 else okZero f)
            val unitFin =
              if e = 1 orelse valn = 0 then olCanonical (k, rpNew, uOl)
              else if valn > 0 then
                let
                  val wInv = olInv (k, rpNew, unitW (k, rpNew))
                  val wInvPow = olPowMod (k, rpNew, wInv, valn)
                in
                  olMul (k, rpNew, uOl, wInvPow)
                end
              else
                let
                  val wPow = olPowMod (k, rpNew, unitW (k, rpNew), ~valn)
                in
                  olMul (k, rpNew, uOl, wPow)
                end
          in
            NonZero {valn = valn * e, relPrec = rpNew, unit = unitFin}
          end
    end

  fun eisensteinPoly (k : ext) : elt PolyCtx.poly =
    let
      val base = unramSubfield k
      val e = #e k
      val dp = #defPrec base
      val eisen = #eisenExact k
    in
      Vector.tabulate (e + 1, fn i =>
        if i = e then one base
        else fromTowerCoeffs (base, Vector.fromList [Vector.sub (eisen, i)], dp))
    end

  (* ---- Field arithmetic ---- *)

  fun neg (k : ext, a : elt) : elt =
    case a of
      Zero v => Zero v
    | NonZero {valn, relPrec = rp, unit} =>
        let
          val m = powInf (#p k, ceilDiv (rp, #e k))
        in
          NonZero {valn = valn, relPrec = rp, unit = olCanonical (k, rp, olNegMod (m, unit))}
        end

  fun add (k : ext, a : elt, b : elt) : elt =
    case (a, b) of
      (Zero va, Zero vb) => Zero (Int.min (va, vb))
    | (Zero va, NonZero {valn = vb, relPrec = pb, unit = ub}) =>
        if va <= vb then Zero va
        else
          let
            val rp = capPrec (k, Int.min (pb, va - vb))
          in
            NonZero {valn = vb, relPrec = rp, unit = olCanonical (k, rp, ub)}
          end
    | (NonZero _, Zero _) => add (k, b, a)
    | (NonZero {valn = va, relPrec = pa, unit = ua},
       NonZero {valn = vb, relPrec = pb, unit = ub}) =>
        if va > vb then add (k, b, a)
        else
          let
            val absN = Int.min (va + pa, vb + pb)
          in
            if vb >= absN then
              let
                val rp = capPrec (k, absN - va)
              in
                if rp <= 0 then Zero absN
                else NonZero {valn = va, relPrec = rp, unit = olCanonical (k, rp, ua)}
              end
            else
              let
                val s = vb - va
                val span = absN - va
                val m = powInf (#p k, ceilDiv (span, #e k))
                val ubShifted = mulByPiPow (k, ub, s, span)
                val sum = olCanonical (k, span, olAddMod (m, ua, ubShifted))
              in
                case olVal (k, sum) of
                  NONE => Zero absN
                | SOME d =>
                    if d >= span then Zero absN
                    else
                      let
                        val rp = capPrec (k, span - d)
                        val u = divByPiPow (k, sum, d, span)
                      in
                        NonZero {valn = va + d, relPrec = rp, unit = olCanonical (k, rp, u)}
                      end
              end
          end

  fun sub (k : ext, a : elt, b : elt) : elt = add (k, a, neg (k, b))

  fun equalToPrec (k : ext, a : elt, b : elt, targetAbs : int) : bool =
    valuation (sub (k, a, b)) >= targetAbs

  fun mul (k : ext, a : elt, b : elt) : elt =
    case (a, b) of
      (Zero va, Zero vb) => Zero (va + vb)
    | (Zero va, NonZero {valn = vb, ...}) => Zero (va + vb)
    | (NonZero {valn = va, ...}, Zero vb) => Zero (va + vb)
    | (NonZero {valn = va, relPrec = pa, unit = ua},
       NonZero {valn = vb, relPrec = pb, unit = ub}) =>
        let
          val rp = capPrec (k, Int.min (pa, pb))
          val u = olMul (k, rp, ua, ub)
        in
          NonZero {valn = va + vb, relPrec = rp, unit = u}
        end

  fun inv (k : ext, a : elt) : elt =
    case a of
      Zero _ =>
        MathError.raiseError (MathError.DivByZero, "PadicExt.inv",
          "division by p-adic zero")
    | NonZero {valn, relPrec = rp, unit} =>
        let
          val rpC = capPrec (k, rp)
        in
          NonZero {valn = ~valn, relPrec = rpC, unit = olInv (k, rpC, unit)}
        end

  fun divF (k : ext, a : elt, b : elt) : elt = mul (k, a, inv (k, b))

  fun pow (k : ext, a : elt, n : IntInf.int) : elt =
    if n = zeroI then one k
    else if IntInf.< (n, zeroI) then pow (k, inv (k, a), IntInf.~ n)
    else
      case a of
        Zero v =>
          let
            val vInf = IntInf.* (IntInf.fromInt v, n)
          in
            Zero (IntInf.toInt vInf)
          end
      | NonZero {valn, relPrec = rp, unit} =>
          let
            val rpC = capPrec (k, rp)
            val newValn = IntInf.toInt (IntInf.* (IntInf.fromInt valn, n))
            fun go (base, exp, acc) =
              if exp <= zeroI then acc
              else
                let
                  val acc' =
                    if IntInf.andb (exp, oneI) <> zeroI then olMul (k, rpC, acc, base)
                    else acc
                in
                  go (olMul (k, rpC, base, base), IntInf.~>> (exp, 0w1), acc')
                end
          in
            NonZero {
              valn = newValn,
              relPrec = rpC,
              unit = go (olCanonical (k, rpC, unit), n, olOne (#e k, #f k))
            }
          end

  (* ---- Residue field, Teichmuller lift, square roots, Frobenius ---- *)

  fun reduceToResidue (k : ext, x : elt) : FiniteField.elt =
    let
      val ff = #resField k
    in
      case x of
        Zero v =>
          if v < 0 then
            MathError.raiseError (MathError.Domain, "PadicExt.reduceToResidue",
              "element has negative valuation")
          else FiniteField.zero ff
      | NonZero {valn, unit, ...} =>
          if valn < 0 then
            MathError.raiseError (MathError.Domain, "PadicExt.reduceToResidue",
              "element has negative valuation")
          else if valn > 0 then FiniteField.zero ff
          else okToFp (#p k, ff, Vector.sub (unit, 0))
    end

  fun liftFromResidue (k : ext, r : FiniteField.elt) : elt =
    let
      val dp = #defPrec k
      val e = #e k
      val f = #f k
    in
      if FiniteField.isZero r then Zero dp
      else
        let
          val rOk = okFromFp (#p k, #resField k, r)
          val u = Vector.tabulate (e, fn i => if i = 0 then rOk else okZero f)
        in
          NonZero {valn = 0, relPrec = dp, unit = olCanonical (k, dp, u)}
        end
    end

  (* Unique (q-1)-st root of unity (or 0) congruent to x mod pi, via quadratic Newton on T^{q-1} - 1 *)
  fun teichmuller (k : ext, x : elt) : elt =
    let
      val () =
        if valuation x < 0 then
          MathError.raiseError (MathError.Domain, "PadicExt.teichmuller",
            "Teichmuller lift requires integral element (valuation >= 0)")
        else ()
      val rFp = reduceToResidue (k, x)
      val rp =
        case x of
          Zero v => v
        | NonZero {relPrec, valn, ...} => valn + relPrec
    in
      if FiniteField.isZero rFp then Zero rp
      else
        let
          val q = powInf (#p k, #f k)
          val qm1 = IntInf.- (q, oneI)
        in
          if qm1 = oneI then
            fromIntPrec (k, oneI, Int.max (1, rp))
          else
            let
              val target = Int.max (1, capPrec (k, rp))
              val r0Ok = okFromFp (#p k, #resField k, rFp)
              val w0 = Vector.tabulate (#e k, fn i => if i = 0 then r0Ok else okZero (#f k))
              val qm1Elt = fromIntPrec (k, qm1, target)
              fun step (cur : elt, curPrec : int) : elt =
                if curPrec >= target then changePrec (k, cur, target)
                else
                  let
                    val nextP = Int.min (target, 2 * curPrec)
                    val curExt = changePrec (k, cur, nextP)
                    val tQm2 = pow (k, curExt, IntInf.- (qm1, oneI))
                    val tQm1 = mul (k, tQm2, curExt)
                    val fVal = sub (k, tQm1, fromIntPrec (k, oneI, nextP))
                    val fpVal = mul (k, changePrec (k, qm1Elt, nextP), tQm2)
                    val next = sub (k, curExt, divF (k, fVal, fpVal))
                  in
                    step (next, nextP)
                  end
              val init = NonZero {valn = 0, relPrec = 1, unit = olCanonical (k, 1, w0)}
            in
              step (init, 1)
            end
        end
    end

  (* Square root in k for all primes including p = 2 *)
  fun sqrtOpt (k : ext, a : elt) : elt option =
    case a of
      Zero v =>
        if v mod 2 = 0 then SOME (Zero (v div 2))
        else SOME (Zero (floorDiv (v, 2)))
    | NonZero {valn, relPrec = rp, unit} =>
        if valn mod 2 <> 0 then NONE
        else
          let
            val p = #p k
            val e = #e k
            val f = #f k
            val ff = #resField k
            val halfV = valn div 2
            val uElt = NonZero {valn = 0, relPrec = rp, unit = unit}
          in
            if p <> twoI then
              let
                val uBar = reduceToResidue (k, uElt)
              in
                case FiniteField.sqrtOpt (ff, uBar) of
                  NONE => NONE
                | SOME sBar =>
                    let
                      val s0Ok = okFromFp (p, ff, sBar)
                      val s0 = NonZero {
                        valn = 0,
                        relPrec = 1,
                        unit = olCanonical (k, 1,
                          Vector.tabulate (e, fn i => if i = 0 then s0Ok else okZero f))
                      }
                      val twoElt = fromIntPrec (k, twoI, rp)
                      fun newton (cur : elt, curP : int) : elt =
                        if curP >= rp then changePrec (k, cur, rp)
                        else
                          let
                            val nextP = Int.min (rp, 2 * curP)
                            val curExt = changePrec (k, cur, nextP)
                            val uLoc = changePrec (k, uElt, nextP)
                            val num = add (k, curExt, divF (k, uLoc, curExt))
                            val next = divF (k, num, changePrec (k, twoElt, nextP))
                          in
                            newton (next, nextP)
                          end
                      val sUnit = newton (s0, 1)
                    in
                      case sUnit of
                        NonZero {relPrec = srp, unit = su, ...} =>
                          SOME (NonZero {valn = halfV, relPrec = srp, unit = su})
                      | Zero _ => NONE
                    end
              end
            else
              (* p = 2: exact Hasse reduction + Hensel lifting *)
              let
                val workPrec = Int.max (rp, 2 * e + 4)
                val uWork = changePrec (k, uElt, workPrec)
                val teich = teichmuller (k, uWork)
                val halfQ = powInf (twoI, f - 1)
                val teichSqrt = pow (k, teich, halfQ)
                val u1 = divF (k, uWork, teich)
                val piElt = changePrec (k, uniformizer k, workPrec)
                val oneW = fromIntPrec (k, oneI, workPrec)

                fun peel (r : int, cur : elt, sAcc : elt) : (elt * elt) option =
                  if r >= 2 * e then SOME (cur, sAcc)
                  else
                    let
                      val diff = sub (k, cur, oneW)
                    in
                      if isZero diff orelse valuation diff > r then
                        peel (r + 1, cur, sAcc)
                      else if r mod 2 = 1 then
                        NONE
                      else
                        let
                          val j = r div 2
                          val piR = pow (k, piElt, IntInf.fromInt r)
                          val cBar = reduceToResidue (k, divF (k, diff, piR))
                          val gBar = FiniteField.pow (ff, cBar, halfQ)
                          val gLift = changePrec (k, liftFromResidue (k, gBar), workPrec)
                          val piJ = pow (k, piElt, IntInf.fromInt j)
                          val step = add (k, oneW, mul (k, gLift, piJ))
                          val stepSq = mul (k, step, step)
                        in
                          peel (r + 1, divF (k, cur, stepSq), mul (k, sAcc, step))
                        end
                    end
              in
                case peel (1, u1, teichSqrt) of
                  NONE => NONE
                | SOME (cur2e, sAcc0) =>
                    let
                      val fourW = fromIntPrec (k, IntInf.fromInt 4, workPrec)
                      val diff = sub (k, cur2e, oneW)
                      val scaled = divF (k, diff, fourW)
                      val cBar =
                        if isZero scaled orelse valuation scaled > 0 then FiniteField.zero ff
                        else reduceToResidue (k, scaled)
                    in
                      if FiniteField.trace (ff, cBar) <> zeroI then NONE
                      else
                        let
                          val ffCtx = FiniteField.finiteFieldCtx ff
                          (* Solve y^2 + y = cBar over F_{2^f} *)
                          val asPoly = Vector.fromList [cBar, FiniteField.one ff, FiniteField.one ff]
                          val rts = PolyCtx.rootsFiniteField ffCtx asPoly
                          val yBar =
                            case rts of
                              (y0, _) :: _ => y0
                            | [] => FiniteField.zero ff
                          val yLift = changePrec (k, liftFromResidue (k, yBar), workPrec)
                          val twoW = fromIntPrec (k, twoI, workPrec)
                          val stepLast = add (k, oneW, mul (k, twoW, yLift))
                          val sAcc1 = mul (k, sAcc0, stepLast)
                          val rem = divF (k, cur2e, mul (k, stepLast, stepLast))
                          val outPrec = Int.max (1, rp - e)
                          (* Now rem = 1 + O(pi^{2e + 1}), Newton converges quadratically *)
                          fun newton2 (s : elt, iter : int) : elt =
                            let
                              val err = sub (k, mul (k, s, s), rem)
                            in
                              if isZero err orelse valuation err >= workPrec orelse iter > 60 then s
                              else
                                let
                                  val corr = divF (k, err, mul (k, twoW, s))
                                in
                                  newton2 (sub (k, s, corr), iter + 1)
                                end
                            end
                          val sTail = newton2 (oneW, 0)
                          val sTot = changePrec (k, mul (k, sAcc1, sTail), outPrec)
                        in
                          case sTot of
                            NonZero {relPrec = srp, unit = su, ...} =>
                              SOME (NonZero {valn = halfV, relPrec = srp, unit = su})
                          | Zero _ => NONE
                        end
                    end
              end
          end

  (* Compute Frobenius image sigma(t) in O_{K_ur}/(p^mExp) via Hensel lift of t^p *)
  fun frobeniusImageT (k : ext, mExp : int) : ok_elt =
    let
      val p = #p k
      val f = #f k
      val uMod = #unramMod k
      val ff = #resField k
    in
      if f = 1 then okZero 1
      else
        let
          val tFp = FiniteField.gen ff
          val tpFp = FiniteField.frobenius (ff, tFp, 1)
          val r0 = okFromFp (p, ff, tpFp)
          fun evalUAndDeriv (m : IntInf.int, r : ok_elt) : ok_elt * ok_elt =
            let
              fun go (i, accU, accD) =
                if i < 0 then (accU, accD)
                else
                  let
                    val ci = IntInf.mod (Vector.sub (uMod, i), m)
                    val ciOk = okFromInt (f, m, ci)
                    val accU' = okAdd (m, okMul (m, uMod, accU, r), ciOk)
                    val accD' =
                      if i > 0 then
                        let
                          val di = IntInf.mod (IntInf.* (IntInf.fromInt i, ci), m)
                        in
                          okAdd (m, okMul (m, uMod, accD, r), okFromInt (f, m, di))
                        end
                      else accD
                  in
                    go (i - 1, accU', accD')
                  end
            in
              go (f, okZero f, okZero f)
            end
          fun lift (r : ok_elt, curExp : int) : ok_elt =
            if curExp >= mExp then okMod (powInf (p, mExp), r)
            else
              let
                val nextExp = Int.min (mExp, 2 * curExp)
                val mNext = powInf (p, nextExp)
                val (uVal, duVal) = evalUAndDeriv (mNext, okMod (mNext, r))
                val duInv = okInvMod (p, uMod, ff, nextExp, duVal)
                val rNext = okSub (mNext, okMod (mNext, r), okMul (mNext, uMod, uVal, duInv))
              in
                lift (rNext, nextExp)
              end
        in
          lift (r0, 1)
        end
    end

  fun applyFrobOk (m : IntInf.int, uMod : IntInf.int vector, frobT : ok_elt, a : ok_elt) : ok_elt =
    let
      val f = Vector.length a
    in
      if f = 1 then a
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let
                val ci = IntInf.mod (Vector.sub (a, i), m)
                val prod = okMul (m, uMod, acc, frobT)
                val next = Vector.tabulate (f, fn j =>
                  if j = 0 then IntInf.mod (IntInf.+ (Vector.sub (prod, 0), ci), m)
                  else Vector.sub (prod, j))
              in
                horner (i - 1, next)
              end
        in
          horner (f - 1, okZero f)
        end
    end

  fun frobenius (k : ext, x : elt, steps : int) : elt =
    let
      val () =
        if #e k > 1 andalso not (#eisenInQp k) then
          MathError.raiseError (MathError.Domain, "PadicExt.frobenius",
            "Frobenius does not fix uniformizer when Eisenstein polynomial is not defined over Q_p")
        else ()
      val f = #f k
      val s = steps mod f
    in
      if s = 0 then x
      else
        case x of
          Zero v => Zero v
        | NonZero {valn, relPrec = rp, unit} =>
            let
              val mExp = ceilDiv (rp, #e k)
              val m = powInf (#p k, mExp)
              val uMod = #unramMod k
              val frob1 = frobeniusImageT (k, mExp)
              fun iterFrob (0, cur) = cur
                | iterFrob (n, cur) = iterFrob (n - 1, applyFrobOk (m, uMod, frob1, cur))
              val frobS = iterFrob (s - 1, frob1)
              val newUnit = Vector.map (fn ok => applyFrobOk (m, uMod, frobS, ok)) unit
            in
              NonZero {valn = valn, relPrec = rp, unit = olCanonical (k, rp, newUnit)}
            end
    end

  (* ---- Multiplication matrix, norm, trace, charPoly, minPoly ---- *)

  (* Flatten an ol_elt into a length-(e*f) IntInf vector *)
  fun olToFlat (k : ext, w : ol_elt) : IntInf.int vector =
    let
      val e = #e k
      val f = #f k
    in
      Vector.tabulate (e * f, fn idx =>
        Vector.sub (Vector.sub (w, idx div f), idx mod f))
    end

  (* Multiplication matrix M_u (n x n) of u in O_L mod p^mExp *)
  fun mulMatrixMod (k : ext, mExp : int, u : ol_elt) : IntInf.int vector vector =
    let
      val e = #e k
      val f = #f k
      val n = e * f
      val m = powInf (#p k, mExp)
      val cols = Vector.tabulate (n, fn col =>
        let
          val ci = col div f
          val cj = col mod f
          val basis = Vector.tabulate (e, fn i =>
            if i = ci then Vector.tabulate (f, fn j => if j = cj then oneI else zeroI)
            else okZero f)
          val prod = olMulMod (k, m, u, basis)
        in
          olToFlat (k, prod)
        end)
    in
      Vector.tabulate (n, fn r =>
        Vector.tabulate (n, fn c => IntInf.mod (Vector.sub (Vector.sub (cols, c), r), m)))
    end

  (* Modular Berkowitz algorithm: charPoly det(x I - A) mod m (ascending coeffs, monic degree n) *)
  fun berkowitzMod (mat : IntInf.int vector vector, m : IntInf.int) : IntInf.int vector =
    let
      val n = Vector.length mat
      fun mAdd (a, b) = IntInf.mod (IntInf.+ (a, b), m)
      fun mSub (a, b) = IntInf.mod (IntInf.- (a, b), m)
      fun mMul (a, b) = IntInf.mod (IntInf.* (a, b), m)

      fun matVecMul (rows : int, a : IntInf.int vector vector, v : IntInf.int vector) : IntInf.int vector =
        Vector.tabulate (rows, fn i =>
          let
            val row = Vector.sub (a, i)
            fun go (j, acc) =
              if j >= Vector.length v then acc
              else go (j + 1, mAdd (acc, mMul (Vector.sub (row, j), Vector.sub (v, j))))
          in
            go (0, zeroI)
          end)

      fun dot (u : IntInf.int vector, v : IntInf.int vector) : IntInf.int =
        let
          fun go (j, acc) =
            if j >= Vector.length u then acc
            else go (j + 1, mAdd (acc, mMul (Vector.sub (u, j), Vector.sub (v, j))))
        in
          go (0, zeroI)
        end

      (* Compute Toeplitz multiplier vector c_0..c_{k} for submatrix starting at index idx *)
      fun step (idx : int, pVec : IntInf.int vector) : IntInf.int vector =
        if idx < 0 then pVec
        else
          let
            val rem = n - 1 - idx
            val aii = Vector.sub (Vector.sub (mat, idx), idx)
            val rVec = Vector.tabulate (rem, fn j => Vector.sub (Vector.sub (mat, idx), idx + 1 + j))
            val sVec = Vector.tabulate (rem, fn i => Vector.sub (Vector.sub (mat, idx + 1 + i), idx))
            val subM = Vector.tabulate (rem, fn i =>
              Vector.tabulate (rem, fn j => Vector.sub (Vector.sub (mat, idx + 1 + i), idx + 1 + j)))
            (* c[0] = 1, c[1] = -aii, c[k] = -(r * subM^{k-2} * s) for k >= 2 *)
            val cArr = Array.array (rem + 2, zeroI)
            val () = Array.update (cArr, 0, oneI)
            val () = Array.update (cArr, 1, IntInf.mod (IntInf.~ aii, m))
            fun fillC (k, curS) =
              if k > rem + 1 then ()
              else
                let
                  val dVal = dot (rVec, curS)
                in
                  Array.update (cArr, k, IntInf.mod (IntInf.~ dVal, m));
                  if k <= rem then fillC (k + 1, matVecMul (rem, subM, curS))
                  else ()
                end
            val () = if rem > 0 then fillC (2, sVec) else ()
            (* Multiply Toeplitz(c) * pVec (pVec has length rem + 1, result length rem + 2) *)
            val nextLen = rem + 2
            val nextP = Vector.tabulate (nextLen, fn i =>
              let
                fun sumJ (j, acc) =
                  if j > i orelse j >= Vector.length pVec then acc
                  else
                    let
                      val cIdx = i - j
                      val term = mMul (Array.sub (cArr, cIdx), Vector.sub (pVec, j))
                    in
                      sumJ (j + 1, mAdd (acc, term))
                    end
              in
                sumJ (0, zeroI)
              end)
          in
            step (idx - 1, nextP)
          end
      val desc = step (n - 1, Vector.fromList [oneI])
    in
      (* desc[0] = 1 (coeff of x^n), desc[n] = constant term -> reverse to ascending *)
      Vector.tabulate (n + 1, fn i => Vector.sub (desc, n - i))
    end

  fun normOfPi (k : ext, qpPrec : int) : Padic.t =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
    in
      if e = 1 then
        Padic.fromInt (qp, powInf (p, f), qpPrec)
      else
        let
          (* N_{L/Q_p}(pi) = N_{K_ur/Q_p}((-1)^e * a_0) *)
          val a0 = Vector.sub (#eisenExact k, 0)
          val u0 = okDivPowP (p, a0, 1)
          val base = unramSubfield k
          val m = powInf (p, qpPrec)
          val matU0 = mulMatrixMod (base, qpPrec, Vector.fromList [u0])
          val cpU0 = berkowitzMod (matU0, m)
          (* det(M) = (-1)^f * cp[0] *)
          val detU0 =
            if f mod 2 = 0 then Vector.sub (cpU0, 0)
            else IntInf.mod (IntInf.~ (Vector.sub (cpU0, 0)), m)
          val signAdj =
            if (e * f) mod 2 = 0 then detU0
            else IntInf.mod (IntInf.~ detU0, m)
          val unitP = Padic.fromInt (qp, signAdj, qpPrec)
          val pfP = Padic.fromInt (qp, powInf (p, f), qpPrec)
        in
          Padic.mul (qp, pfP, unitP)
        end
    end

  fun norm (k : ext, x : elt) : Padic.t =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
    in
      case x of
        Zero v => Padic.zero (qp, floorDiv (v * f, e))
      | NonZero {valn, relPrec = rp, unit} =>
          let
            val qpPrec = Int.max (1, ceilDiv (rp, e))
            val m = powInf (p, qpPrec)
            val matU = mulMatrixMod (k, qpPrec, unit)
            val cpU = berkowitzMod (matU, m)
            val detU =
              if n mod 2 = 0 then Vector.sub (cpU, 0)
              else IntInf.mod (IntInf.~ (Vector.sub (cpU, 0)), m)
            val normU = Padic.fromInt (qp, detU, qpPrec)
          in
            if valn = 0 then normU
            else
              let
                val nPi = normOfPi (k, qpPrec)
              in
                Padic.mul (qp, normU, Padic.pow (qp, nPi, IntInf.fromInt valn))
              end
          end
    end

  fun trace (k : ext, x : elt) : Padic.t =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
    in
      case x of
        Zero v => Padic.zero (qp, ceilDiv (v, e))
      | NonZero {valn, relPrec = rp, unit} =>
          let
            (* Shift by p^q so element is integral: x = p^q * y with 0 <= v_L(y) < e *)
            val qShift = floorDiv (valn, e)
            val rRem = valn - qShift * e
            val span = rRem + rp
            val mExp = ceilDiv (span, e)
            val m = powInf (p, mExp)
            val yOl = mulByPiPow (k, unit, rRem, span)
            val matY = mulMatrixMod (k, mExp, yOl)
            fun sumDiag (i, acc) =
              if i >= n then acc
              else sumDiag (i + 1, IntInf.mod (IntInf.+ (acc, Vector.sub (Vector.sub (matY, i), i)), m))
            val trMod = sumDiag (0, zeroI)
            val trPadic =
              if trMod = zeroI then Padic.zero (qp, mExp)
              else
                let
                  val raw = Padic.fromInt (qp, trMod, mExp)
                  val vRaw = Padic.valuation raw
                in
                  if vRaw >= mExp then Padic.zero (qp, mExp)
                  else Padic.changePrec (qp, raw, mExp - vRaw)
                end
          in
            if qShift = 0 then trPadic
            else
              let
                val pQ = Padic.pow (qp, Padic.fromInt (qp, p, mExp + 2), IntInf.fromInt qShift)
              in
                Padic.mul (qp, trPadic, pQ)
              end
          end
    end

  fun charPoly (k : ext, x : elt) : Padic.t PolyCtx.poly =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
    in
      case x of
        Zero v =>
          let
            val qpV = floorDiv (v, e)
          in
            Vector.tabulate (n + 1, fn i =>
              if i = n then Padic.fromInt (qp, oneI, Int.max (1, ceilDiv (#defPrec k, e)))
              else Padic.zero (qp, qpV * (n - i)))
          end
      | NonZero {valn, relPrec = rp, unit} =>
          let
            val qShift = floorDiv (valn, e)
            val rRem = valn - qShift * e
            val span = rRem + rp
            val mExp = Int.max (1, ceilDiv (span, e))
            val m = powInf (p, mExp)
            val yOl = mulByPiPow (k, unit, rRem, span)
            val matY = mulMatrixMod (k, mExp, yOl)
            val cpY = berkowitzMod (matY, m)
            (* charPoly(p^q * y)(X) = sum c_i * p^{q*(n-i)} * X^i *)
            val pQp = Padic.fromInt (qp, p, mExp + 2)
          in
            Vector.tabulate (n + 1, fn i =>
              if i = n then Padic.fromInt (qp, oneI, mExp)
              else
                let
                  val ci = Vector.sub (cpY, i)
                  val cQp =
                    if ci = zeroI then Padic.zero (qp, mExp)
                    else
                      let
                        val raw = Padic.fromInt (qp, ci, mExp)
                        val vRaw = Padic.valuation raw
                      in
                        if vRaw >= mExp then Padic.zero (qp, mExp)
                        else Padic.changePrec (qp, raw, mExp - vRaw)
                      end
                  val shiftExp = qShift * (n - i)
                in
                  if shiftExp = 0 then cQp
                  else Padic.mul (qp, cQp, Padic.pow (qp, pQp, IntInf.fromInt shiftExp))
                end)
          end
    end

  (* Discriminant and different valuation of tower k / Q_p *)
  fun differentVal (k : ext) : int =
    let
      val e = #e k
    in
      if e = 1 then 0
      else
        let
          (* v_k(E'(pi)) = min_{1 <= i <= e} (e * v_p(i * a_i) + i - 1) where a_e = 1 *)
          val p = #p k
          val eisen = #eisenExact k
          fun go (i, best) =
            if i > e then best
            else
              let
                val vTermOpt =
                  if i = e then
                    SOME (e * vpIntPos (e, p) + (e - 1))
                  else
                    case okVal (p, Vector.sub (eisen, i)) of
                      NONE => NONE
                    | SOME va => SOME (e * (va + vpIntPos (i, p)) + (i - 1))
                val best' =
                  case vTermOpt of
                    NONE => best
                  | SOME vt => Int.min (best, vt)
              in
                go (i + 1, best')
              end
        in
          go (1, e * vpIntPos (e, p) + (e - 1))
        end
    end

  fun discVal (k : ext) : int = #f k * differentVal k

  (* Minimal polynomial of x over Q_p via Krylov linear dependence over Q_p *)
  fun minPoly (k : ext, x : elt) : Padic.t PolyCtx.poly =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
    in
      case x of
        Zero v =>
          Vector.fromList [Padic.zero (qp, floorDiv (v, e)),
                           Padic.fromInt (qp, oneI, Int.max (1, ceilDiv (#defPrec k, e)))]
      | NonZero {valn, relPrec = rp, ...} =>
          let
            val qpPrec = Int.max (1, ceilDiv (rp, e))
            (* Shift x by p^qShift so y = p^{-qShift} x is integral with 0 <= v_L(y) < e *)
            val qShift = floorDiv (valn, e)
            val pQp = Padic.fromInt (qp, p, qpPrec + 4)
            val y =
              if qShift = 0 then x
              else mul (k, x, fromRatPrec (k,
                if qShift > 0 then Rational.make (oneI, powInf (p, qShift))
                else Rational.fromIntInf (powInf (p, ~qShift)), rp + 2 * e))
            (* Express element z in Q_p^n basis {pi^i t^j} to qpPrec *)
            fun toQpVec (z : elt) : Padic.t vector =
              case z of
                Zero zv => Vector.tabulate (n, fn _ => Padic.zero (qp, floorDiv (zv, e)))
              | NonZero {valn = zv, relPrec = zrp, unit = zu} =>
                  let
                    val zq = floorDiv (zv, e)
                    val zr = zv - zq * e
                    val sp = zr + zrp
                    val mE = Int.max (1, ceilDiv (sp, e))
                    val shifted = mulByPiPow (k, zu, zr, sp)
                    val flat = olToFlat (k, shifted)
                    val scaleP = Padic.pow (qp, pQp, IntInf.fromInt zq)
                  in
                    Vector.tabulate (n, fn idx =>
                      let
                        val c = Vector.sub (flat, idx)
                        val cQp =
                          if c = zeroI then Padic.zero (qp, mE)
                          else
                            let
                              val raw = Padic.fromInt (qp, c, mE)
                              val vr = Padic.valuation raw
                            in
                              if vr >= mE then Padic.zero (qp, mE)
                              else Padic.changePrec (qp, raw, mE - vr)
                            end
                      in
                        if zq = 0 then cQp else Padic.mul (qp, cQp, scaleP)
                      end)
                  end
            (* Threshold below which a residual is zero to working precision *)
            val zeroTol = Int.max (1, qpPrec - 2)
            fun isEffectivelyZero (v : Padic.t) : bool =
              Padic.isZero v orelse Padic.valuation v >= zeroTol

            (* Build Krylov powers 1, y, y^2, ... with p-adic Gaussian elimination (min-val pivoting) *)
            fun findDep (d : int, curPow : elt,
                         pivots : (int * Padic.t vector * Padic.t vector) list) : Padic.t vector =
              let
                val v = toQpVec curPow
                val comb = Vector.tabulate (d + 1, fn i =>
                  if i = d then Padic.fromInt (qp, oneI, qpPrec)
                  else Padic.zero (qp, qpPrec))
                fun reduceRow (rVec : Padic.t vector, rComb : Padic.t vector,
                               pivs : (int * Padic.t vector * Padic.t vector) list)
                      : Padic.t vector * Padic.t vector =
                  case pivs of
                    [] => (rVec, rComb)
                  | (col, pVec, pComb) :: rest =>
                      let
                        val entry = Vector.sub (rVec, col)
                      in
                        if isEffectivelyZero entry then reduceRow (rVec, rComb, rest)
                        else
                          let
                            val factor = Padic.divF (qp, entry, Vector.sub (pVec, col))
                            val rVec' = Vector.tabulate (n, fn j =>
                              Padic.sub (qp, Vector.sub (rVec, j),
                                         Padic.mul (qp, factor, Vector.sub (pVec, j))))
                            val rComb' = Vector.tabulate (d + 1, fn j =>
                              let
                                val pc = if j < Vector.length pComb then Vector.sub (pComb, j)
                                         else Padic.zero (qp, qpPrec)
                              in
                                Padic.sub (qp, Vector.sub (rComb, j), Padic.mul (qp, factor, pc))
                              end)
                          in
                            reduceRow (rVec', rComb', rest)
                          end
                      end
                val (remVec, remComb) = reduceRow (v, comb, List.rev pivots)
                (* Pick minimum-valuation non-zero entry as pivot *)
                fun bestCol (j, best) =
                  if j >= n then best
                  else
                    let val ej = Vector.sub (remVec, j)
                    in
                      if isEffectivelyZero ej then bestCol (j + 1, best)
                      else
                        let val vj = Padic.valuation ej
                        in
                          case best of
                            NONE => bestCol (j + 1, SOME (j, vj))
                          | SOME (_, bv) =>
                              if vj < bv then bestCol (j + 1, SOME (j, vj))
                              else bestCol (j + 1, best)
                        end
                    end
              in
                if d >= n then remComb
                else
                  case bestCol (0, NONE) of
                    NONE => remComb
                  | SOME (pCol, _) =>
                      findDep (d + 1, mul (k, curPow, y), (pCol, remVec, remComb) :: pivots)
              end

            val minPolyY = findDep (0, fromIntPrec (k, oneI, rp), [])
            val degM = Vector.length minPolyY - 1
          in
            if qShift = 0 then minPolyY
            else
              (* Rescale X -> p^{-qShift} X, keeping monic *)
              Vector.tabulate (degM + 1, fn i =>
                if i = degM then Padic.fromInt (qp, oneI, qpPrec)
                else
                  let
                    val ci = Vector.sub (minPolyY, i)
                    val sh = qShift * (degM - i)
                  in
                    if sh = 0 then ci
                    else Padic.mul (qp, ci, Padic.pow (qp, pQp, IntInf.fromInt sh))
                  end)
          end
    end

  (* ---- Polynomial operations, roots (Panayi + Hensel), and factorization over k[x] ---- *)

  fun evalPoly (k : ext, poly : elt PolyCtx.poly, x : elt) : elt =
    let
      val d = Vector.length poly - 1
    in
      if d < 0 then Zero (#defPrec k)
      else
        let
          fun horner (i, acc) =
            if i < 0 then acc
            else horner (i - 1, add (k, mul (k, acc, x), Vector.sub (poly, i)))
        in
          horner (d - 1, Vector.sub (poly, d))
        end
    end

  fun polyDeriv (k : ext, poly : elt PolyCtx.poly) : elt PolyCtx.poly =
    let
      val len = Vector.length poly
    in
      if len <= 1 then Vector.fromList []
      else
        Vector.tabulate (len - 1, fn i =>
          mul (k, fromInt (k, IntInf.fromInt (i + 1)), Vector.sub (poly, i + 1)))
    end

  fun polyTrim (poly : elt PolyCtx.poly) : elt PolyCtx.poly =
    let
      fun lastNz i =
        if i < 0 then ~1
        else if isZero (Vector.sub (poly, i)) then lastNz (i - 1)
        else i
      val d = lastNz (Vector.length poly - 1)
    in
      if d < 0 then Vector.fromList []
      else Vector.tabulate (d + 1, fn i => Vector.sub (poly, i))
    end

  fun polyScale (k : ext, c : elt, poly : elt PolyCtx.poly) : elt PolyCtx.poly =
    polyTrim (Vector.map (fn a => mul (k, c, a)) poly)

  fun polyAdd (k : ext, a : elt PolyCtx.poly, b : elt PolyCtx.poly) : elt PolyCtx.poly =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      polyTrim (Vector.tabulate (n, fn i =>
        if i < la andalso i < lb then add (k, Vector.sub (a, i), Vector.sub (b, i))
        else if i < la then Vector.sub (a, i)
        else Vector.sub (b, i)))
    end

  fun polySub (k : ext, a : elt PolyCtx.poly, b : elt PolyCtx.poly) : elt PolyCtx.poly =
    let
      val la = Vector.length a
      val lb = Vector.length b
      val n = Int.max (la, lb)
    in
      polyTrim (Vector.tabulate (n, fn i =>
        if i < la andalso i < lb then sub (k, Vector.sub (a, i), Vector.sub (b, i))
        else if i < la then Vector.sub (a, i)
        else neg (k, Vector.sub (b, i))))
    end

  fun polyMul (k : ext, a : elt PolyCtx.poly, b : elt PolyCtx.poly) : elt PolyCtx.poly =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la = 0 orelse lb = 0 then Vector.fromList []
      else
        let
          val dp = #defPrec k
          val n = la + lb - 1
          val arr = Array.array (n, Zero (dp * 2))
          fun outer i =
            if i >= la then ()
            else
              let
                val ai = Vector.sub (a, i)
                fun inner j =
                  if j >= lb then ()
                  else
                    let
                      val bj = Vector.sub (b, j)
                      val idx = i + j
                      val term = mul (k, ai, bj)
                      val prev = Array.sub (arr, idx)
                    in
                      Array.update (arr, idx,
                        if isZero prev andalso valuation prev >= dp * 2 then term
                        else add (k, prev, term));
                      inner (j + 1)
                    end
              in
                inner 0;
                outer (i + 1)
              end
          val () = outer 0
        in
          polyTrim (Array.vector arr)
        end
    end

  fun polyDivRem (k : ext, a : elt PolyCtx.poly, b : elt PolyCtx.poly)
        : elt PolyCtx.poly * elt PolyCtx.poly =
    let
      val b' = polyTrim b
      val db = Vector.length b' - 1
    in
      if db < 0 then
        MathError.raiseError (MathError.DivByZero, "PadicExt.polyDivRem",
          "polynomial division by zero")
      else
        let
          val a' = polyTrim a
          val da = Vector.length a' - 1
        in
          if da < db then (Vector.fromList [], a')
          else
            let
              val rem = Array.tabulate (da + 1, fn i => Vector.sub (a', i))
              val qArr = Array.array (da - db + 1, Zero (#defPrec k))
              val invLead = inv (k, Vector.sub (b', db))
              fun step i =
                if i < db then ()
                else
                  let
                    val ci = Array.sub (rem, i)
                  in
                    if isZero ci then step (i - 1)
                    else
                      let
                        val qCoeff = mul (k, ci, invLead)
                        val sh = i - db
                        val () = Array.update (qArr, sh, qCoeff)
                        fun subJ j =
                          if j > db then ()
                          else
                            let
                              val idx = sh + j
                              val term = mul (k, qCoeff, Vector.sub (b', j))
                            in
                              Array.update (rem, idx, sub (k, Array.sub (rem, idx), term));
                              subJ (j + 1)
                            end
                      in
                        subJ 0;
                        Array.update (rem, i, Zero (#defPrec k));
                        step (i - 1)
                      end
                  end
              val () = step da
              val rVec = Vector.tabulate (db, fn i => Array.sub (rem, i))
            in
              (polyTrim (Array.vector qArr), polyTrim rVec)
            end
        end
    end

  (* Shift polynomial: g(x + shift) via synthetic Horner shift *)
  fun polyShift (k : ext, poly : elt PolyCtx.poly, sh : elt) : elt PolyCtx.poly =
    let
      val d = Vector.length poly - 1
    in
      if d <= 0 orelse isZero sh then poly
      else
        let
          val arr = Array.tabulate (d + 1, fn i => Vector.sub (poly, i))
          fun outer i =
            if i < 0 then ()
            else
              let
                fun inner j =
                  if j >= d then ()
                  else
                    (Array.update (arr, j,
                       add (k, Array.sub (arr, j), mul (k, sh, Array.sub (arr, j + 1))));
                     inner (j + 1))
              in
                inner i;
                outer (i - 1)
              end
          val () = outer (d - 1)
        in
          Array.vector arr
        end
    end

  (* Scale variable: g(pi^v * y) and normalize so min coeff valuation is 0 *)
  fun scaleAndNormalizePoly (k : ext, poly : elt PolyCtx.poly, v : int, workPrec : int)
        : elt PolyCtx.poly =
    let
      val len = Vector.length poly
      val piE = changePrec (k, uniformizer k, workPrec)
      val scaled = Vector.tabulate (len, fn i =>
        let
          val ci = Vector.sub (poly, i)
        in
          if isZero ci then Zero (valuation ci + i * v)
          else mul (k, ci, pow (k, piE, IntInf.fromInt (i * v)))
        end)
      val minVOpt =
        Vector.foldl (fn (c, best) =>
          if isZero c then best
          else
            let val vc = valuation c
            in case best of NONE => SOME vc | SOME b => SOME (Int.min (vc, b)) end)
          NONE scaled
    in
      case minVOpt of
        NONE => scaled
      | SOME mv =>
          let
            val piNegMv = pow (k, piE, IntInf.fromInt (~mv))
          in
            Vector.map (fn c => mul (k, c, piNegMv)) scaled
          end
    end

  (* Newton polygon of polynomial over k using pi-valuations *)
  fun polyNewton (poly : elt PolyCtx.poly) : NewtonPoly.polygon =
    let
      val len = Vector.length poly
      fun collect (i, acc) =
        if i >= len then List.rev acc
        else
          let val ci = Vector.sub (poly, i)
          in
            if isZero ci then collect (i + 1, acc)
            else collect (i + 1, (i, valuation ci) :: acc)
          end
    in
      NewtonPoly.fromIntPoints (collect (0, []))
    end

  (* Panayi root finder over k: finds all roots of poly in k *)
  fun roots (k : ext, poly : elt PolyCtx.poly) : (elt * int) list =
    let
      val pTrim = polyTrim poly
      val deg = Vector.length pTrim - 1
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "PadicExt.roots",
            "cannot find roots of zero polynomial")
        else ()
    in
      if deg = 0 then []
      else
        let
          val ff = #resField k
          val ffCtx = FiniteField.finiteFieldCtx ff
          val workPrec =
            let
              val minRp =
                Vector.foldl (fn (c, best) =>
                  if isZero c then best
                  else Int.min (best, relPrec c)) (#defPrec k) pTrim
            in
              Int.max (minRp, #defPrec k)
            end
          val piE = changePrec (k, uniformizer k, workPrec)

          (* Strip x = 0 roots *)
          fun stripZeros (i, acc) =
            if i > deg then (acc, Vector.fromList [])
            else if isZero (Vector.sub (pTrim, i)) then stripZeros (i + 1, acc + 1)
            else (acc, Vector.tabulate (deg - i + 1, fn j => Vector.sub (pTrim, i + j)))
          val (zeroMult, pNz) = stripZeros (0, 0)

          (* Hensel polish a simple root r0 of g(Y) in O_k with v_k(g'(r0)) = 0 *)
          fun henselPolish (g : elt PolyCtx.poly, r0 : elt) : elt =
            let
              val dg = polyDeriv (k, g)
              fun loop (cur : elt, iter : int) : elt =
                if iter > 40 then cur
                else
                  let
                    val curW = changePrec (k, cur, workPrec)
                    val fv = evalPoly (k, g, curW)
                  in
                    if isZero fv orelse valuation fv >= workPrec - 1 then curW
                    else
                      let
                        val dfv = evalPoly (k, dg, curW)
                      in
                        if isZero dfv then curW
                        else
                          let
                            val step = divF (k, fv, dfv)
                            val next = sub (k, curW, step)
                          in
                            if isZero step orelse valuation step >= workPrec - 1 then next
                            else loop (next, iter + 1)
                          end
                      end
                  end
            in
              loop (r0, 0)
            end

          (* Panayi DFS returning list of (root, mult) for g(X) with optional lower bound on valuation *)
          fun panayi (g : elt PolyCtx.poly, minValOpt : int option, depth : int) : (elt * int) list =
            let
              val dg = Vector.length g - 1
            in
              if dg <= 0 then []
              else if dg = 1 then
                let
                  val rt = neg (k, divF (k, Vector.sub (g, 0), Vector.sub (g, 1)))
                in
                  case minValOpt of
                    NONE => [(rt, 1)]
                  | SOME mv => if valuation rt >= mv then [(rt, 1)] else []
                end
              else if depth > workPrec + 8 then
                (* Multiple or indistinguishable root within precision *)
                [(Zero workPrec, dg)]
              else
                let
                  val np = polyNewton g
                  val faces = NewtonPoly.faces np
                  fun processFace (face : NewtonPoly.face) : (elt * int) list =
                    let
                      val sl = #slope face
                    in
                      if Rational.den sl <> oneI then []
                      else
                        let
                          val v = IntInf.toInt (IntInf.~ (Rational.num sl))
                          val allowed =
                            case minValOpt of
                              NONE => true
                            | SOME mv => v >= mv
                        in
                          if not allowed then []
                          else if v >= workPrec then
                            let
                              val multFace =
                                IntInf.toInt (Rational.num (Rational.- (#1 (#right face), #1 (#left face))))
                            in
                              [(Zero workPrec, multFace)]
                            end
                          else
                            let
                              val gNorm = scaleAndNormalizePoly (k, g, v, workPrec)
                              val gBarRaw = Vector.map (fn c =>
                                if isZero c orelse valuation c > 0 then FiniteField.zero ff
                                else reduceToResidue (k, c)) gNorm
                              val gBar = PolyCtx.normalize (#ring (#field ffCtx)) gBarRaw
                              val ffRoots = PolyCtx.rootsFiniteField ffCtx gBar
                              val piV = pow (k, piE, IntInf.fromInt v)
                              fun handleRoot (rBar : FiniteField.elt, mult : int) : (elt * int) list =
                                if FiniteField.isZero rBar then []
                                else
                                  let
                                    val rLift = changePrec (k, liftFromResidue (k, rBar), workPrec)
                                  in
                                    if mult = 1 then
                                      let
                                        val polished = henselPolish (gNorm, rLift)
                                      in
                                        [(mul (k, piV, polished), 1)]
                                      end
                                    else
                                      let
                                        val shifted = polyShift (k, gNorm, rLift)
                                        (* Check if rLift itself is already a root to precision *)
                                        val c0 = Vector.sub (shifted, 0)
                                        val subRoots =
                                          if isZero c0 orelse valuation c0 >= workPrec - 1 then
                                            let
                                              (* Strip zero term and check remaining positive-val roots *)
                                              fun cntZ (i, acc) =
                                                if i >= Vector.length shifted then acc
                                                else
                                                  let val ci = Vector.sub (shifted, i)
                                                  in
                                                    if isZero ci orelse valuation ci >= workPrec - 1 then
                                                      cntZ (i + 1, acc + 1)
                                                    else acc
                                                  end
                                              val zM = cntZ (0, 0)
                                              val restPoly =
                                                Vector.tabulate (Vector.length shifted - zM, fn i =>
                                                  Vector.sub (shifted, i + zM))
                                              val more = panayi (restPoly, SOME 1, depth + 1)
                                            in
                                              (Zero workPrec, zM) :: more
                                            end
                                          else
                                            panayi (shifted, SOME 1, depth + 1)
                                      in
                                        List.map (fn (zRt, m) =>
                                          (mul (k, piV, add (k, rLift, zRt)), m)) subRoots
                                      end
                                  end
                            in
                              List.concat (List.map handleRoot ffRoots)
                            end
                        end
                    end
                in
                  List.concat (List.map processFace faces)
                end
            end

          val nzRoots = if Vector.length pNz <= 1 then [] else panayi (pNz, NONE, 0)
          val rawAll = if zeroMult > 0 then (Zero workPrec, zeroMult) :: nzRoots else nzRoots

          (* Merge roots agreeing within precision *)
          val mergeTol = Int.max (1, workPrec - 2)
          fun mergeRoots ([], acc) = List.rev acc
            | mergeRoots ((r, m) :: rest, acc) =
                let
                  fun tryMerge [] = NONE
                    | tryMerge ((r0, m0) :: xs) =
                        if equalToPrec (k, r, r0, mergeTol) then SOME ((r0, m0 + m) :: xs)
                        else
                          case tryMerge xs of
                            NONE => NONE
                          | SOME xs' => SOME ((r0, m0) :: xs')
                in
                  case tryMerge acc of
                    NONE => mergeRoots (rest, (r, m) :: acc)
                  | SOME acc' => mergeRoots (rest, acc')
                end
        in
          mergeRoots (rawAll, [])
        end
    end

  (* Zassenhaus quadratic Hensel lifting of monic g0 * h0 = f (mod pi) over O_k[x] *)
  fun henselLiftFactorPair (k : ext, fPoly : elt PolyCtx.poly,
                            gBar : FiniteField.elt PolyCtx.poly,
                            hBar : FiniteField.elt PolyCtx.poly,
                            targetPrec : int) : elt PolyCtx.poly * elt PolyCtx.poly =
    let
      val ff = #resField k
      val ffCtx = FiniteField.finiteFieldCtx ff
      val {u = uBar, v = vBar, ...} = PolyCtx.gcdExt (#field ffCtx) (gBar, hBar)
      fun liftFpPoly (pFp : FiniteField.elt PolyCtx.poly, prec : int) : elt PolyCtx.poly =
        Vector.map (fn c =>
          if FiniteField.isZero c then Zero prec
          else changePrec (k, liftFromResidue (k, c), prec)) pFp
      fun liftMonicFp (pFp : FiniteField.elt PolyCtx.poly, prec : int) : elt PolyCtx.poly =
        let
          val d = Vector.length pFp - 1
        in
          Vector.tabulate (d + 1, fn i =>
            if i = d then fromIntPrec (k, oneI, prec)
            else
              let val c = Vector.sub (pFp, i)
              in
                if FiniteField.isZero c then Zero prec
                else changePrec (k, liftFromResidue (k, c), prec)
              end)
        end
      fun setPolyPrec (pE : elt PolyCtx.poly, prec : int) : elt PolyCtx.poly =
        Vector.map (fn c =>
          if isZero c then Zero prec else changePrec (k, c, prec)) pE
      fun fixMonic (pE : elt PolyCtx.poly, d : int, prec : int) : elt PolyCtx.poly =
        Vector.tabulate (d + 1, fn i =>
          if i = d then fromIntPrec (k, oneI, prec)
          else if i < Vector.length pE then
            let val c = Vector.sub (pE, i)
            in if isZero c then Zero prec else changePrec (k, c, prec) end
          else Zero prec)

      val degG = Vector.length gBar - 1
      val degH = Vector.length hBar - 1
      val g0 = liftMonicFp (gBar, 1)
      val h0 = liftMonicFp (hBar, 1)
      val u0 = liftFpPoly (uBar, 1)
      val v0 = liftFpPoly (vBar, 1)

      fun liftStep (g, h, u, v, curP) =
        if curP >= targetPrec then
          (fixMonic (g, degG, targetPrec), fixMonic (h, degH, targetPrec))
        else
          let
            val nextP = Int.min (targetPrec, 2 * curP)
            val fLoc = setPolyPrec (fPoly, nextP)
            val gLoc = fixMonic (g, degG, nextP)
            val hLoc = fixMonic (h, degH, nextP)
            val uLoc = setPolyPrec (u, nextP)
            val vLoc = setPolyPrec (v, nextP)
            val err = polySub (k, fLoc, polyMul (k, gLoc, hLoc))
            val ve = polyMul (k, vLoc, err)
            val (q1, r1) = polyDivRem (k, ve, gLoc)
            val gNext = fixMonic (polyAdd (k, gLoc, r1), degG, nextP)
            val hNext = fixMonic (polyAdd (k, hLoc, polyAdd (k, polyMul (k, uLoc, err), polyMul (k, q1, hLoc))),
                                  degH, nextP)
            (* Lift Bezout u * gNext + v * hNext = 1 *)
            val oneP = Vector.fromList [fromIntPrec (k, oneI, nextP)]
            val err2 = polySub (k, polyAdd (k, polyMul (k, uLoc, gNext), polyMul (k, vLoc, hNext)), oneP)
            val ve2 = polyMul (k, vLoc, err2)
            val (q2, r2) = polyDivRem (k, ve2, gNext)
            val vNext = setPolyPrec (polySub (k, vLoc, r2), nextP)
            val uNext = setPolyPrec (polySub (k, uLoc, polyAdd (k, polyMul (k, uLoc, err2), polyMul (k, q2, hNext))),
                                     nextP)
          in
            liftStep (gNext, hNext, uNext, vNext, nextP)
          end
    in
      liftStep (g0, h0, u0, v0, 1)
    end

  (* Split a polynomial over k[x] at slope s1 (minimum slope of Newton polygon) via Weierstrass prep *)
  fun splitMinSlope (k : ext, g : elt PolyCtx.poly, s1 : Rational.t, mult1 : int, workPrec : int)
        : elt PolyCtx.poly * elt PolyCtx.poly =
    let
      (* Weierstrass division of X^mult1 by g at slope nu = -s1 *)
      val nu = Rational.~ s1
      val d = mult1
      val dg = Vector.length g - 1
      val gLe = Vector.tabulate (d + 1, fn i => Vector.sub (g, i))
      val gGt = Vector.tabulate (dg + 1, fn i =>
        if i <= d then Zero (workPrec * 2) else Vector.sub (g, i))
      val oneK = fromIntPrec (k, oneI, workPrec)
      val xD = Vector.tabulate (d + 1, fn i =>
        if i = d then oneK else Zero workPrec)

      fun vNu (poly : elt PolyCtx.poly) : Rational.t option =
        let
          val len = Vector.length poly
          fun go (i, best) =
            if i >= len then best
            else
              let val ci = Vector.sub (poly, i)
              in
                if isZero ci then go (i + 1, best)
                else
                  let
                    val vi = Rational.+ (Rational.fromIntInf (IntInf.fromInt (valuation ci)),
                                         Rational.* (Rational.fromIntInf (IntInf.fromInt i), nu))
                  in
                    case best of
                      NONE => go (i + 1, SOME vi)
                    | SOME b => go (i + 1, SOME (if Rational.< (vi, b) then vi else b))
                  end
              end
        in
          go (0, NONE)
        end

      val cutoff = Rational.+ (Rational.* (Rational.fromIntInf (IntInf.fromInt d), nu),
                               Rational.fromIntInf (IntInf.fromInt (workPrec + 2)))

      (* Keep terms of poly whose v_nu < cutoff and degree <= maxDeg *)
      fun trimNu (poly : elt PolyCtx.poly, maxDeg : int) : elt PolyCtx.poly =
        let
          val len = Int.min (Vector.length poly, maxDeg + 1)
          val raw = Vector.tabulate (len, fn i =>
            let val ci = Vector.sub (poly, i)
            in
              if isZero ci then ci
              else
                let
                  val vi = Rational.+ (Rational.fromIntInf (IntInf.fromInt (valuation ci)),
                                       Rational.* (Rational.fromIntInf (IntInf.fromInt i), nu))
                in
                  if Rational.>= (vi, cutoff) then Zero workPrec else ci
                end
            end)
        in
          polyTrim raw
        end

      val maxDegCap = dg + workPrec * 2 + 8
      fun iterDiv (h : elt PolyCtx.poly, rAcc : elt PolyCtx.poly, steps : int) : elt PolyCtx.poly =
        if steps > workPrec * 6 + 20 then rAcc
        else
          case vNu h of
            NONE => rAcc
          | SOME vh =>
              if Rational.>= (vh, cutoff) then rAcc
              else
                let
                  val (qk, rk) = polyDivRem (k, h, gLe)
                  val rAcc' = polyAdd (k, rAcc, rk)
                  val hNext = trimNu (polyScale (k, neg (k, oneK), polyMul (k, qk, gGt)), maxDegCap)
                in
                  iterDiv (hNext, rAcc', steps + 1)
                end

      val rFin = iterDiv (xD, Vector.fromList [], 0)
      val pMonic = Vector.tabulate (d + 1, fn i =>
        if i = d then oneK
        else if i < Vector.length rFin then neg (k, Vector.sub (rFin, i))
        else Zero workPrec)
      val (uPoly, _) = polyDivRem (k, g, pMonic)
      val uLeadInv = inv (k, Vector.sub (uPoly, Vector.length uPoly - 1))
      val uMonic = polyScale (k, uLeadInv, uPoly)
    in
      (pMonic, uMonic)
    end

  (* Check residual face polynomial along single rational slope s = -a/b *)
  fun singleSlopeResidualIrred (k : ext, g : elt PolyCtx.poly, s : Rational.t) : bool =
    let
      val dg = Vector.length g - 1
      val b = IntInf.toInt (Rational.den s)
      val a = IntInf.toInt (IntInf.~ (Rational.num s))
      val degPhi = dg div b
      val ff = #resField k
      val ffCtx = FiniteField.finiteFieldCtx ff
    in
      if degPhi <= 1 then true
      else
        let
          val c0 = Vector.sub (g, 0)
          val v0 = valuation c0
          val piE = uniformizer k
          val phiCoeffs = Vector.tabulate (degPhi + 1, fn j =>
            let
              val idx = j * b
              val cj = Vector.sub (g, idx)
              val expectedV = v0 - j * a
            in
              if isZero cj orelse valuation cj > expectedV then FiniteField.zero ff
              else
                let
                  val scaled = mul (k, cj, pow (k, piE, IntInf.fromInt (~expectedV)))
                in
                  reduceToResidue (k, scaled)
                end
            end)
          val phiPoly = PolyCtx.normalize (#ring (#field ffCtx)) phiCoeffs
        in
          PolyCtx.degree phiPoly = degPhi andalso
          PolyCtx.isIrreducibleFiniteField ffCtx phiPoly
        end
    end

  (* Compute monic GCD of a and b in k[x] stopping when degree reaches targetDeg *)
  fun polyGcdToDeg (k : ext, a : elt PolyCtx.poly, b : elt PolyCtx.poly, targetDeg : int)
        : elt PolyCtx.poly =
    let
      fun go (x, y) =
        let
          val dx = Vector.length x - 1
          val dy = Vector.length y - 1
        in
          if dy <= 0 orelse dx <= targetDeg then
            if dx >= 0 then
              let val lcInv = inv (k, Vector.sub (x, dx))
              in polyScale (k, lcInv, x) end
            else x
          else if dy = targetDeg then
            let val lcInv = inv (k, Vector.sub (y, dy))
            in polyScale (k, lcInv, y) end
          else
            let
              val (_, r) = polyDivRem (k, x, y)
            in
              if Vector.length r = 0 then
                let val lcInv = inv (k, Vector.sub (y, dy))
                in polyScale (k, lcInv, y) end
              else go (y, r)
            end
        end
    in
      go (polyTrim a, polyTrim b)
    end

  (* Trager norm fallback for higher-order / wild single-slope factors over k[x] *)
  fun factorViaTrager (k : ext, g : elt PolyCtx.poly, workPrec : int) : elt PolyCtx.poly list =
    let
      val qp = #qp k
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
      val dg = Vector.length g - 1
    in
      if dg <= 1 then [g]
      else if n = 1 then
        (* Directly lift g in Q_p[x] to RatPoly -> IntPoly and call PadicPoly.factorPadic *)
        let
          val ratCs = Vector.map (fn c =>
            if isZero c then Rational.zero
            else
              let
                val v = valuation c
                val u = Vector.sub (Vector.sub (toUnitCoeffs (k, c), 0), 0)
              in
                if v >= 0 then Rational.fromIntInf (IntInf.* (u, powInf (p, v)))
                else Rational.make (u, powInf (p, ~v))
              end) g
          val rPoly = RatPoly.fromCoeffs ratCs
          val (zPoly, _) = RatPoly.clearDenom rPoly
          val facs = PadicPoly.factorPadic (qp, zPoly, workPrec + 4)
        in
          List.concat (List.map (fn (fp, mult) =>
            let
              val fpK = Vector.map (fn c => fromPadic (k, c)) fp
              val lcInv = inv (k, Vector.sub (fpK, Vector.length fpK - 1))
              val monicFp = polyScale (k, lcInv, fpK)
            in
              List.tabulate (mult, fn _ => monicFp)
            end) facs)
        end
      else
        (* Build exact primitive element theta = pi + c * t of Q(t, pi) *)
        let
          val piElt = changePrec (k, uniformizer k, workPrec + 4 * e)
          val tElt = changePrec (k, unramGen k, workPrec + 4 * e)
          val rCtx = RingCtx.ratFieldCtx
          val rPolyCtx = PolyCtx.polyRingCtx (#ring rCtx)

          (* Lift elt in k to exact Q-vector of length n in basis {pi^i t^j} *)
          fun liftEltQ (x : elt) : Rational.t vector =
            if isZero x then Vector.tabulate (n, fn _ => Rational.zero)
            else
              let
                val v = valuation x
                val qSh = floorDiv (v, e)
                val rRem = v - qSh * e
                val sp = rRem + relPrec x
                val uSh = mulByPiPow (k, toUnitCoeffs (k, x), rRem, sp)
                val flat = olToFlat (k, uSh)
                val m = powInf (p, ceilDiv (sp, e))
                val half = IntInf.quot (m, twoI)
                fun center c = if IntInf.> (c, half) then IntInf.- (c, m) else c
              in
                Vector.tabulate (n, fn idx =>
                  let val ci = center (Vector.sub (flat, idx))
                  in
                    if qSh >= 0 then Rational.fromIntInf (IntInf.* (ci, powInf (p, qSh)))
                    else Rational.make (ci, powInf (p, ~qSh))
                  end)
              end

          (* Exact Q-multiplication matrix for basis element pi^i t^j using exact uMod & eisenExact *)
          fun exactOkMul (a : Rational.t vector, b : Rational.t vector) : Rational.t vector =
            let
              val uMod = #unramMod k
              val prod = Array.array (2 * f, Rational.zero)
              fun outer i =
                if i >= f then ()
                else
                  let
                    val ai = Vector.sub (a, i)
                    fun inner j =
                      if j >= f then ()
                      else
                        (Array.update (prod, i + j,
                           Rational.+ (Array.sub (prod, i + j), Rational.* (ai, Vector.sub (b, j))));
                         inner (j + 1))
                  in
                    if not (Rational.isZero ai) then inner 0 else ();
                    outer (i + 1)
                  end
              val () = outer 0
              fun red d =
                if d < f then ()
                else
                  let val cd = Array.sub (prod, d)
                  in
                    if Rational.isZero cd then red (d - 1)
                    else
                      let
                        val sh = d - f
                        fun subJ j =
                          if j >= f then ()
                          else
                            (Array.update (prod, sh + j,
                               Rational.- (Array.sub (prod, sh + j),
                                           Rational.* (cd, Rational.fromIntInf (Vector.sub (uMod, j)))));
                             subJ (j + 1))
                      in
                        subJ 0; Array.update (prod, d, Rational.zero); red (d - 1)
                      end
                  end
              val () = red (2 * f - 1)
            in
              Vector.tabulate (f, fn i => Array.sub (prod, i))
            end

          fun exactOlMul (a : Rational.t vector, b : Rational.t vector) : Rational.t vector =
            let
              val eisen = #eisenExact k
              fun sliceOk (v, i) = Vector.tabulate (f, fn j => Vector.sub (v, i * f + j))
              fun okAddQ (x, y) = Vector.tabulate (f, fn j => Rational.+ (Vector.sub (x, j), Vector.sub (y, j)))
              fun okSubQ (x, y) = Vector.tabulate (f, fn j => Rational.- (Vector.sub (x, j), Vector.sub (y, j)))
              val zeroOk = Vector.tabulate (f, fn _ => Rational.zero)
              val prod = Array.array (2 * e, zeroOk)
              fun outer i =
                if i >= e then ()
                else
                  let
                    val ai = sliceOk (a, i)
                    fun inner j =
                      if j >= e then ()
                      else
                        let
                          val bj = sliceOk (b, j)
                          val term = exactOkMul (ai, bj)
                        in
                          Array.update (prod, i + j, okAddQ (Array.sub (prod, i + j), term));
                          inner (j + 1)
                        end
                  in
                    inner 0; outer (i + 1)
                  end
              val () = outer 0
              fun red d =
                if d < e then ()
                else
                  let val cd = Array.sub (prod, d)
                  in
                    if Vector.all Rational.isZero cd then red (d - 1)
                    else
                      let
                        val sh = d - e
                        fun subJ j =
                          if j >= e then ()
                          else
                            let
                              val ej = Vector.map Rational.fromIntInf (Vector.sub (eisen, j))
                              val term = exactOkMul (cd, ej)
                            in
                              Array.update (prod, sh + j, okSubQ (Array.sub (prod, sh + j), term));
                              subJ (j + 1)
                            end
                      in
                        subJ 0; Array.update (prod, d, zeroOk); red (d - 1)
                      end
                  end
              val () = red (2 * e - 1)
            in
              Vector.tabulate (n, fn idx => Vector.sub (Array.sub (prod, idx div f), idx mod f))
            end

          fun exactMulMat (v : Rational.t vector) : RatMat.t =
            let
              val cols = Vector.tabulate (n, fn col =>
                let
                  val basis = Vector.tabulate (n, fn idx => if idx = col then Rational.one else Rational.zero)
                in
                  exactOlMul (v, basis)
                end)
            in
              RatMat.fromRows (Vector.tabulate (n, fn r =>
                Vector.tabulate (n, fn c => Vector.sub (Vector.sub (cols, c), r))))
            end

          (* Choose primitive element theta = pi + c*t (or t if e=1, pi if f=1) *)
          fun findPrim (cTry : int) : elt * Rational.t vector * RatPoly.t =
            let
              val thetaK =
                if e = 1 then tElt
                else if f = 1 then piElt
                else add (k, piElt, mul (k, fromIntPrec (k, IntInf.fromInt cTry, workPrec + 4 * e), tElt))
              val thetaQ = Vector.tabulate (n, fn idx =>
                if e = 1 then (if idx = 1 then Rational.one else Rational.zero)
                else if f = 1 then (if idx = 1 then Rational.one else Rational.zero)
                else if idx = f then Rational.one
                else if idx = 1 then Rational.fromIntInf (IntInf.fromInt cTry)
                else Rational.zero)
              val cp = RatMat.charPoly (exactMulMat thetaQ)
              val gSq = RatPoly.gcd (cp, RatPoly.deriv cp)
            in
              if RatPoly.degree gSq = 0 then (thetaK, thetaQ, cp)
              else findPrim (cTry + 1)
            end

          val (thetaK, thetaQ, _) = findPrim 1
          (* Lift g(X) to exact poly with coefficients in Q^n, compute norm N(X) = det(g(X + c*theta)) in Q[X] *)
          val gQ = Vector.map liftEltQ g

          (* Compute norm poly in Q[X] of g(X + shiftC * theta) via det of companion-eval matrix in Q[X] *)
          fun normPolyQ (shiftC : int) : RatPoly.t =
            let
              (* Evaluate g(X + shiftC * theta) as an n x n matrix over Q[X]:
                 M(X) = sum_{j=0}^{dg} M_{g_j} * (X * I + shiftC * M_theta)^j *)
              val matT = exactMulMat thetaQ
              val idMat = Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  if i = j then RatPoly.one else RatPoly.zero))
              val xPlusCTheta = Vector.tabulate (n, fn i =>
                Vector.tabulate (n, fn j =>
                  let
                    val cEntry = Rational.* (Rational.fromIntInf (IntInf.fromInt shiftC),
                                             RatMat.sub (matT, i, j))
                  in
                    if i = j then RatPoly.add (RatPoly.x, RatPoly.const cEntry)
                    else RatPoly.const cEntry
                  end))
              fun polyMatMul (a : RatPoly.t vector vector, b : RatPoly.t vector vector)
                    : RatPoly.t vector vector =
                Vector.tabulate (n, fn i =>
                  Vector.tabulate (n, fn j =>
                    let
                      fun go (r, acc) =
                        if r >= n then acc
                        else
                          go (r + 1, RatPoly.add (acc,
                            RatPoly.mul (Vector.sub (Vector.sub (a, i), r),
                                         Vector.sub (Vector.sub (b, r), j))))
                    in
                      go (0, RatPoly.zero)
                    end))
              fun polyMatAdd (a : RatPoly.t vector vector, b : RatPoly.t vector vector)
                    : RatPoly.t vector vector =
                Vector.tabulate (n, fn i =>
                  Vector.tabulate (n, fn j =>
                    RatPoly.add (Vector.sub (Vector.sub (a, i), j),
                                 Vector.sub (Vector.sub (b, i), j))))
              fun constMat (v : Rational.t vector) : RatPoly.t vector vector =
                let val m = exactMulMat v
                in Vector.tabulate (n, fn i =>
                     Vector.tabulate (n, fn j => RatPoly.const (RatMat.sub (m, i, j))))
                end
              fun hornerMat (j : int, acc : RatPoly.t vector vector) =
                if j < 0 then acc
                else
                  let
                    val term = constMat (Vector.sub (gQ, j))
                  in
                    hornerMat (j - 1, polyMatAdd (polyMatMul (acc, xPlusCTheta), term))
                  end
              val evalMat = hornerMat (dg - 1, idMat)
              (* Compute determinant of evalMat over Q[X] via fraction-free Bareiss! *)
              val a = Array.tabulate (n, fn i => Array.tabulate (n, fn j =>
                Vector.sub (Vector.sub (evalMat, i), j)))
              fun exactDivRP (num : RatPoly.t, den : RatPoly.t) : RatPoly.t =
                #1 (RatPoly.divRem (num, den))
              fun bareiss (pivotIdx : int, prevPiv : RatPoly.t, signFlip : bool) : RatPoly.t =
                if pivotIdx >= n then
                  let val d = Array.sub (Array.sub (a, n - 1), n - 1)
                  in if signFlip then RatPoly.neg d else d end
                else
                  let
                    fun findNz r =
                      if r >= n then NONE
                      else if not (RatPoly.isZero (Array.sub (Array.sub (a, r), pivotIdx))) then SOME r
                      else findNz (r + 1)
                  in
                    case findNz pivotIdx of
                      NONE => RatPoly.zero
                    | SOME rPiv =>
                        let
                          val flip' =
                            if rPiv = pivotIdx then signFlip
                            else
                              let
                                val tmp = Array.sub (a, pivotIdx)
                              in
                                Array.update (a, pivotIdx, Array.sub (a, rPiv));
                                Array.update (a, rPiv, tmp);
                                not signFlip
                              end
                          val piv = Array.sub (Array.sub (a, pivotIdx), pivotIdx)
                          fun elimRow r =
                            if r >= n then ()
                            else
                              let
                                val rowR = Array.sub (a, r)
                                val rowP = Array.sub (a, pivotIdx)
                                val aRP = Array.sub (rowR, pivotIdx)
                                fun elimCol c =
                                  if c >= n then ()
                                  else
                                    let
                                      val num = RatPoly.sub (
                                        RatPoly.mul (piv, Array.sub (rowR, c)),
                                        RatPoly.mul (aRP, Array.sub (rowP, c)))
                                      val q = if pivotIdx = 0 then num else exactDivRP (num, prevPiv)
                                    in
                                      Array.update (rowR, c, q);
                                      elimCol (c + 1)
                                    end
                              in
                                elimCol (pivotIdx + 1);
                                Array.update (rowR, pivotIdx, RatPoly.zero);
                                elimRow (r + 1)
                              end
                        in
                          elimRow (pivotIdx + 1);
                          bareiss (pivotIdx + 1, piv, flip')
                        end
                  end
            in
              RatPoly.makeMonic (bareiss (0, RatPoly.one, false))
            end

          fun findSqfNorm (cShift : int) : int * RatPoly.t =
            let
              val np = normPolyQ cShift
              val gSq = RatPoly.gcd (np, RatPoly.deriv np)
            in
              if RatPoly.degree gSq = 0 then (cShift, np)
              else
                let val nextC = if cShift <= 0 then ~cShift + 1 else ~cShift
                in findSqfNorm nextC end
            end

          val (cShift, normP) = findSqfNorm 0
          val (normZ, _) = RatPoly.clearDenom normP
          val padicPrec = Int.max (ceilDiv (workPrec, e) + 6, 12)
          val normFacs = PadicPoly.factorPadic (qp, normZ, padicPrec)
          val _ = rPolyCtx
        in
          if List.length normFacs = 1 andalso #2 (List.hd normFacs) = 1 then
            [g]
          else
            let
              val shiftElt =
                if cShift = 0 then Zero workPrec
                else mul (k, fromIntPrec (k, IntInf.fromInt (~cShift), workPrec), thetaK)
              fun extractFactor (fp : Padic.t PolyCtx.poly, _ : int) : elt PolyCtx.poly =
                let
                  val targetDeg = (Vector.length fp - 1) div n
                  val fpK = Vector.map (fn c => fromPadic (k, c)) fp
                  val fpShifted =
                    if cShift = 0 then fpK
                    else polyShift (k, fpK, shiftElt)
                in
                  polyGcdToDeg (k, g, fpShifted, targetDeg)
                end
            in
              List.map extractFactor normFacs
            end
        end
    end

  fun factor (k : ext, poly : elt PolyCtx.poly) : elt * (elt PolyCtx.poly * int) list =
    let
      val pTrim = polyTrim poly
      val deg = Vector.length pTrim - 1
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, "PadicExt.factor",
            "cannot factor zero polynomial")
        else ()
    in
      if deg = 0 then (Vector.sub (pTrim, 0), [])
      else
        let
          val lc = Vector.sub (pTrim, deg)
          val workPrec =
            Vector.foldl (fn (c, best) =>
              if isZero c then best else Int.min (best, relPrec c)) (#defPrec k) pTrim
          val pMonic = polyScale (k, inv (k, lc), pTrim)
          val ff = #resField k
          val ffCtx = FiniteField.finiteFieldCtx ff
          val piE = changePrec (k, uniformizer k, workPrec)
          val oneK = fromIntPrec (k, oneI, workPrec)

          (* Strip X^m *)
          fun stripX (i, acc) =
            if i > deg then (acc, Vector.fromList [])
            else if isZero (Vector.sub (pMonic, i)) then stripX (i + 1, acc + 1)
            else (acc, Vector.tabulate (deg - i + 1, fn j => Vector.sub (pMonic, i + j)))
          val (xMult, pNz) = stripX (0, 0)

          (* Factor a monic polynomial g with g(0) <> 0 *)
          fun factorMonic (g : elt PolyCtx.poly) : (elt PolyCtx.poly * int) list =
            let
              val dg = Vector.length g - 1
            in
              if dg <= 0 then []
              else if dg = 1 then [(g, 1)]
              else
                let
                  val np = polyNewton g
                  val faces = NewtonPoly.faces np
                in
                  case faces of
                    [] => [(g, 1)]
                  | [singleFace] =>
                      let
                        val s = #slope singleFace
                      in
                        if Rational.den s = oneI then
                          (* Integer slope: rescale to O_k[Y] and factor mod pi *)
                          let
                            val a = IntInf.toInt (IntInf.~ (Rational.num s))
                            val gNorm = scaleAndNormalizePoly (k, g, a, workPrec)
                            (* Ensure gNorm is monic *)
                            val lcNorm = Vector.sub (gNorm, dg)
                            val gNormMonic = polyScale (k, inv (k, lcNorm), gNorm)
                            val gBarRaw = Vector.map (fn c =>
                              if isZero c orelse valuation c > 0 then FiniteField.zero ff
                              else reduceToResidue (k, c)) gNormMonic
                            val gBar = PolyCtx.normalize (#ring (#field ffCtx)) gBarRaw
                            val (_, ffFacs) = PolyCtx.factorFiniteField ffCtx gBar
                            fun unscale (h : elt PolyCtx.poly) : elt PolyCtx.poly =
                              let
                                val dh = Vector.length h - 1
                                val raw = Vector.tabulate (dh + 1, fn i =>
                                  mul (k, Vector.sub (h, i),
                                       pow (k, piE, IntInf.fromInt (a * (dh - i)))))
                              in
                                polyScale (k, inv (k, Vector.sub (raw, dh)), raw)
                              end
                          in
                            case ffFacs of
                              [(_, 1)] => [(g, 1)]
                            | [(phi, _)] =>
                                (* Pure power mod pi: peel off any linear factors via Panayi roots first! *)
                                let
                                  val linRoots =
                                    if Vector.length phi = 2 then roots (k, g)
                                    else []
                                in
                                  case linRoots of
                                    [] =>
                                      let val irreds = factorViaTrager (k, g, workPrec)
                                      in List.map (fn ir => (ir, 1)) irreds end
                                  | _ =>
                                      let
                                        fun peelRoots ([], curG, acc) =
                                              let
                                                val dCur = Vector.length curG - 1
                                                val tail =
                                                  if dCur <= 0 then []
                                                  else if dCur = 1 then [(curG, 1)]
                                                  else List.map (fn ir => (ir, 1))
                                                         (factorViaTrager (k, curG, workPrec))
                                              in
                                                List.rev acc @ tail
                                              end
                                          | peelRoots ((rt, mRt) :: restR, curG, acc) =
                                              let
                                                val linP = Vector.fromList [neg (k, rt), oneK]
                                                fun divM (0, gAcc) = gAcc
                                                  | divM (cnt, gAcc) =
                                                      let val (qG, _) = polyDivRem (k, gAcc, linP)
                                                      in divM (cnt - 1, qG) end
                                              in
                                                peelRoots (restR, divM (mRt, curG), (linP, mRt) :: acc)
                                              end
                                      in
                                        peelRoots (linRoots, g, [])
                                      end
                                end
                            | [] => [(g, 1)]
                            | (f1, m1) :: restF =>
                                (* Multiple coprime residue factors: split by Zassenhaus Hensel *)
                                let
                                  fun powFpPoly (pFp, m) =
                                    let
                                      val rF = #ring (#field ffCtx)
                                      fun go (0, acc) = acc
                                        | go (r, acc) = go (r - 1, PolyCtx.mul rF (acc, pFp))
                                    in
                                      go (m, Vector.fromList [FiniteField.one ff])
                                    end
                                  val g1Bar = powFpPoly (f1, m1)
                                  val h1Bar = List.foldl (fn ((fi, mi), acc) =>
                                    PolyCtx.mul (#ring (#field ffCtx)) (acc, powFpPoly (fi, mi)))
                                    (Vector.fromList [FiniteField.one ff]) restF
                                  val (g1Lift, h1Lift) =
                                    henselLiftFactorPair (k, gNormMonic, g1Bar, h1Bar, workPrec)
                                in
                                  factorMonic (unscale g1Lift) @ factorMonic (unscale h1Lift)
                                end
                          end
                        else
                          (* Fractional slope s = -a/b *)
                          if singleSlopeResidualIrred (k, g, s) then [(g, 1)]
                          else
                            let
                              val irreds = factorViaTrager (k, g, workPrec)
                            in
                              List.map (fn ir => (ir, 1)) irreds
                            end
                      end
                  | face1 :: _ =>
                      (* Multiple slopes: split off steepest (minimum) slope via Weierstrass prep *)
                      let
                        val s1 = #slope face1
                        val mult1 =
                          IntInf.toInt (Rational.num (Rational.- (#1 (#right face1), #1 (#left face1))))
                        val (p1, p2) = splitMinSlope (k, g, s1, mult1, workPrec)
                      in
                        factorMonic p1 @ factorMonic p2
                      end
                end
            end

          val nzFacs = if Vector.length pNz <= 1 then [] else factorMonic pNz
          val xPoly = Vector.fromList [Zero workPrec, oneK]
          val rawAll = if xMult > 0 then (xPoly, xMult) :: nzFacs else nzFacs

          (* Merge identical factors agreeing to precision *)
          val mergeTol = Int.max (1, workPrec - 2)
          fun polyAgrees (a : elt PolyCtx.poly, b : elt PolyCtx.poly) : bool =
            Vector.length a = Vector.length b andalso
            let
              fun go i =
                if i >= Vector.length a then true
                else equalToPrec (k, Vector.sub (a, i), Vector.sub (b, i), mergeTol) andalso go (i + 1)
            in
              go 0
            end
          fun mergeFacs ([], acc) = List.rev acc
            | mergeFacs ((fp, m) :: rest, acc) =
                let
                  fun tryMerge [] = NONE
                    | tryMerge ((f0, m0) :: xs) =
                        if polyAgrees (fp, f0) then SOME ((f0, m0 + m) :: xs)
                        else
                          case tryMerge xs of
                            NONE => NONE
                          | SOME xs' => SOME ((f0, m0) :: xs')
                in
                  case tryMerge acc of
                    NONE => mergeFacs (rest, (fp, m) :: acc)
                  | SOME acc' => mergeFacs (rest, acc')
                end
        in
          (lc, mergeFacs (rawAll, []))
        end
    end

  (* ---- Local Class Field Theory: Hilbert symbol, norm group, local Artin symbol ---- *)

  (* Exact F_2^{n+2} square class coordinate map for any extension k / Q_2 *)
  fun squareClassCoord2 (k : ext, x : elt) : bool vector =
    let
      val e = #e k
      val f = #f k
      val n = e * f
      val ff = #resField k
      val workPrec = Int.max (#defPrec k, 2 * e + 4)
      val vx = valuation x
      val bPi = (vx mod 2 <> 0)
      val piE = changePrec (k, uniformizer k, workPrec)
      val oneW = fromIntPrec (k, oneI, workPrec)
      val uRaw =
        case x of
          Zero _ =>
            MathError.raiseError (MathError.DivByZero, "PadicExt.hilbertSymbol",
              "Hilbert symbol requires nonzero elements")
        | NonZero {unit, ...} => NonZero {valn = 0, relPrec = workPrec, unit = olCanonical (k, workPrec, unit)}
      val teich = teichmuller (k, uRaw)
      val u1 = divF (k, uRaw, teich)
      val halfQ = powInf (twoI, f - 1)
      val bits = Array.array (n + 2, false)
      val () = Array.update (bits, 0, bPi)

      fun reduceOddEven (r : int, cur : elt) : elt =
        if r >= 2 * e then cur
        else
          let
            val diff = sub (k, cur, oneW)
          in
            if isZero diff orelse valuation diff > r then
              reduceOddEven (r + 1, cur)
            else
              let
                val piR = pow (k, piE, IntInf.fromInt r)
                val cBar = reduceToResidue (k, divF (k, diff, piR))
              in
                if r mod 2 = 1 then
                  let
                    val oddIdx = r div 2
                    val cs = FiniteField.toCoeffs (ff, cBar)
                    fun peelJ (j, curJ) =
                      if j >= f then curJ
                      else
                        let
                          val cj = if j < Vector.length cs then Vector.sub (cs, j) else zeroI
                        in
                          if cj = zeroI then peelJ (j + 1, curJ)
                          else
                            let
                              val () = Array.update (bits, 1 + oddIdx * f + j, true)
                              val tj =
                                if j = 0 then oneW
                                else pow (k, changePrec (k, unramGen k, workPrec), IntInf.fromInt j)
                              val gen = add (k, oneW, mul (k, tj, piR))
                            in
                              peelJ (j + 1, divF (k, curJ, gen))
                            end
                        end
                  in
                    reduceOddEven (r + 1, peelJ (0, cur))
                  end
                else
                  let
                    val j = r div 2
                    val gBar = FiniteField.pow (ff, cBar, halfQ)
                    val gLift = changePrec (k, liftFromResidue (k, gBar), workPrec)
                    val piJ = pow (k, piE, IntInf.fromInt j)
                    val step = add (k, oneW, mul (k, gLift, piJ))
                    val stepSq = mul (k, step, step)
                  in
                    reduceOddEven (r + 1, divF (k, cur, stepSq))
                  end
              end
          end

      val cur2e = reduceOddEven (1, u1)
      val fourW = fromIntPrec (k, IntInf.fromInt 4, workPrec)
      val diff2e = sub (k, cur2e, oneW)
      val scaled = divF (k, diff2e, fourW)
      val cBar =
        if isZero scaled orelse valuation scaled > 0 then FiniteField.zero ff
        else reduceToResidue (k, scaled)
      val () = Array.update (bits, n + 1, FiniteField.trace (ff, cBar) <> zeroI)
    in
      Array.vector bits
    end

  (* F_2 Gaussian elimination to test membership in hyperplane spanned by norm vectors *)
  fun hilbertSymbol2General (k : ext, a : elt, b : elt) : int =
    let
      val e = #e k
      val f = #f k
      val n = e * f
      val dim = n + 2
      val workPrec = Int.max (#defPrec k, 2 * e + 6)
      val aW = changePrec (k, a, workPrec)
      val bW = changePrec (k, b, workPrec)
      val vA = squareClassCoord2 (k, aW)
      val vB = squareClassCoord2 (k, bW)
    in
      if Vector.all (fn bit => not bit) vA orelse Vector.all (fn bit => not bit) vB then 1
      else
        let
          (* Basis of norm subgroup H = N(K(sqrt b)^x) / (K^x)^2 of dimension dim - 1 *)
          val pivs : bool vector option array = Array.array (dim, NONE)
          fun xorVec (u : bool vector, v : bool vector) : bool vector =
            Vector.tabulate (dim, fn i => Vector.sub (u, i) <> Vector.sub (v, i))

          fun reduceVec (v : bool vector) : (int * bool vector) option =
            let
              fun go (i, cur) =
                if i >= dim then NONE
                else if not (Vector.sub (cur, i)) then go (i + 1, cur)
                else
                  case Array.sub (pivs, i) of
                    SOME pv => go (i + 1, xorVec (cur, pv))
                  | NONE => SOME (i, cur)
            in
              go (0, v)
            end

          fun insertNorm (x : elt, rankAcc : int) : int =
            if isZero x orelse rankAcc >= dim - 1 then rankAcc
            else
              let
                val coord = squareClassCoord2 (k, x)
              in
                case reduceVec coord of
                  NONE => rankAcc
                | SOME (pCol, redV) =>
                    (Array.update (pivs, pCol, SOME redV);
                     rankAcc + 1)
              end

          (* Deterministic generators of K(sqrt b)^*: -b, and x^2 - b * y^2 over integral basis *)
          val oneW = fromIntPrec (k, oneI, workPrec)
          val piW = changePrec (k, uniformizer k, workPrec)
          val tW = changePrec (k, unramGen k, workPrec)
          val basisElts : elt list =
            let
              fun mkTerm (i, j) =
                let
                  val piI = if i = 0 then oneW else pow (k, piW, IntInf.fromInt i)
                  val tJ = if j = 0 then oneW else pow (k, tW, IntInf.fromInt j)
                in
                  mul (k, piI, tJ)
                end
              fun collectI (i, acc) =
                if i > 2 * e then List.rev acc
                else
                  let
                    fun collectJ (j, accJ) =
                      if j >= f then accJ
                      else collectJ (j + 1, mkTerm (i, j) :: accJ)
                  in
                    collectI (i + 1, collectJ (0, acc))
                  end
            in
              collectI (0, [])
            end

          fun normOf (x : elt, y : elt) : elt =
            sub (k, mul (k, x, x), mul (k, bW, mul (k, y, y)))

          val sumElts : elt list =
            List.map (fn x => add (k, oneW, x)) basisElts
          val allCands : elt list = basisElts @ sumElts

          val r0 = insertNorm (neg (k, bW), 0)
          val r1 = List.foldl (fn (y, r) => insertNorm (normOf (oneW, y), r)) r0 allCands
          val r2 = List.foldl (fn (x, r) => insertNorm (normOf (x, oneW), r)) r1 allCands
          val r3 =
            if r2 >= dim - 1 then r2
            else
              List.foldl (fn (x, r) =>
                if r >= dim - 1 then r
                else List.foldl (fn (y, r') =>
                  insertNorm (normOf (x, y), r')) r allCands) r2 allCands
          val r4 =
            if r3 >= dim - 1 then r3
            else
              let
                val pairSums = List.concat (List.map (fn x =>
                  List.map (fn y => add (k, x, y)) basisElts) basisElts)
              in
                List.foldl (fn (x, r) =>
                  if r >= dim - 1 then r
                  else List.foldl (fn (y, r') =>
                    insertNorm (normOf (x, y), r')) r allCands) r3 pairSums
              end
          val _ = r4
        in
          case reduceVec vA of
            NONE => 1
          | SOME _ => ~1
        end
    end

  fun hilbertSymbol (k : ext, a : elt, b : elt) : int =
    let
      val () =
        if isZero a orelse isZero b then
          MathError.raiseError (MathError.DivByZero, "PadicExt.hilbertSymbol",
            "Hilbert symbol requires nonzero elements")
        else ()
      val p = #p k
      val e = #e k
      val f = #f k
    in
      if p <> twoI then
        (* Exact tame Hilbert symbol: ((-1)^{alpha*beta} * v^alpha / u^beta)^{(q-1)/2} *)
        let
          val ff = #resField k
          val alpha = valuation a
          val beta = valuation b
          val uA = okToFp (p, ff, Vector.sub (toUnitCoeffs (k, a), 0))
          val uB = okToFp (p, ff, Vector.sub (toUnitCoeffs (k, b), 0))
          val q = powInf (p, f)
          val halfQm1 = IntInf.quot (IntInf.- (q, oneI), twoI)
          val signFp =
            if (alpha * beta) mod 2 = 0 then FiniteField.one ff
            else FiniteField.neg (ff, FiniteField.one ff)
          val term = FiniteField.mul (ff, signFp,
            FiniteField.divF (ff,
              FiniteField.pow (ff, uB, IntInf.fromInt alpha),
              FiniteField.pow (ff, uA, IntInf.fromInt beta)))
          val sym = FiniteField.pow (ff, term, halfQm1)
        in
          if sym = FiniteField.one ff then 1 else ~1
        end
      else if e = 1 andalso f = 1 then
        (* Q_2 closed formula *)
        let
          val alpha = valuation a
          val beta = valuation b
          val u = IntInf.toInt (IntInf.mod (Vector.sub (Vector.sub (toUnitCoeffs (k, a), 0), 0), IntInf.fromInt 8))
          val v = IntInf.toInt (IntInf.mod (Vector.sub (Vector.sub (toUnitCoeffs (k, b), 0), 0), IntInf.fromInt 8))
          val e1 = ((u - 1) div 2) * ((v - 1) div 2)
          val e2 = alpha * ((v * v - 1) div 8)
          val e3 = beta * ((u * u - 1) div 8)
        in
          if (e1 + e2 + e3) mod 2 = 0 then 1 else ~1
        end
      else
        hilbertSymbol2General (k, a, b)
    end

  fun tameHilbertSymbol (k : ext, a : elt, b : elt, m : int) : elt =
    let
      val () =
        if isZero a orelse isZero b then
          MathError.raiseError (MathError.DivByZero, "PadicExt.tameHilbertSymbol",
            "Hilbert symbol requires nonzero elements")
        else ()
      val q = powInf (#p k, #f k)
      val qm1 = IntInf.- (q, oneI)
      val mInf = IntInf.fromInt m
      val () =
        if m < 1 orelse IntInf.rem (qm1, mInf) <> zeroI then
          MathError.raiseError (MathError.Domain, "PadicExt.tameHilbertSymbol",
            "m must be a positive divisor of p^f - 1")
        else ()
      val ff = #resField k
      val alpha = valuation a
      val beta = valuation b
      val uA = okToFp (#p k, ff, Vector.sub (toUnitCoeffs (k, a), 0))
      val uB = okToFp (#p k, ff, Vector.sub (toUnitCoeffs (k, b), 0))
      val signFp =
        if (alpha * beta) mod 2 = 0 then FiniteField.one ff
        else FiniteField.neg (ff, FiniteField.one ff)
      val base = FiniteField.mul (ff, signFp,
        FiniteField.divF (ff,
          FiniteField.pow (ff, uB, IntInf.fromInt alpha),
          FiniteField.pow (ff, uA, IntInf.fromInt beta)))
      val exp = IntInf.quot (qm1, mInf)
      val symFp = FiniteField.pow (ff, base, exp)
    in
      teichmuller (k, liftFromResidue (k, symFp))
    end

  (* Exact unit norm subgroup N(O_k^x) mod p^{c0} inside (Z/p^{c0}Z)^x *)
  fun computeNormSubgroup (k : ext) : {
    c0 : int,
    modP : IntInf.int,
    group : ZnStar.group,
    abGroup : AbelianGroup.t,
    normSub : AbelianGroup.subgroup,
    unitIndex : int,
    conductorExp : int,
    piNormUnit : IntInf.int
  } =
    let
      val p = #p k
      val e = #e k
      val f = #f k
      val n = e * f
      val c0 = vpIntPos (n, p) + (if p = twoI then 2 else 1)
      val modP = powInf (p, c0)
      val znG = ZnStar.init modP
      val abG = ZnStar.abelianGroup znG
      val workPrec = Int.max (#defPrec k, (c0 + 3) * e)
      val ff = #resField k
      val oneW = fromIntPrec (k, oneI, workPrec)
      val piW = changePrec (k, uniformizer k, workPrec)
      val tW = changePrec (k, unramGen k, workPrec)

      (* Extract unit norm mod p^{c0} as an element of AbelianGroup *)
      fun normUnitResidue (u : elt) : IntInf.int =
        let
          val nu = norm (k, u)
          val lifted = Padic.lift (#qp k, Padic.changePrec (#qp k, nu, Int.max (c0, Padic.relPrec nu)))
          val num = Rational.num lifted
          val den = Rational.den lifted
        in
          IntInf.mod (IntInf.* (num, invMod (den, modP)), modP)
        end

      fun residueToAb (r : IntInf.int) : AbelianGroup.elt =
        let
          val logs = ZnStar.conreyLog (znG, IntInf.mod (r, modP))
        in
          AbelianGroup.fromCoords (abG, Vector.fromList logs)
        end

      (* Generators of O_k^* / (1 + p^{c0} O_k): primitive (q-1)-st root + 1 + pi^r t^j *)
      val {gen = prFp, ...} = FiniteField.primRoot ff
      val prLift = changePrec (k, liftFromResidue (k, prFp), workPrec)
      val gen1 = [residueToAb (normUnitResidue prLift)]

      fun collectUnitGens (r : int, acc : AbelianGroup.elt list) : AbelianGroup.elt list =
        if r > e * c0 then acc
        else
          let
            val piR = pow (k, piW, IntInf.fromInt r)
            fun goJ (j, accJ) =
              if j >= f then accJ
              else
                let
                  val tj = if j = 0 then oneW else pow (k, tW, IntInf.fromInt j)
                  val u = add (k, oneW, mul (k, tj, piR))
                in
                  goJ (j + 1, residueToAb (normUnitResidue u) :: accJ)
                end
          in
            collectUnitGens (r + 1, goJ (0, acc))
          end

      val allAbGens = collectUnitGens (1, gen1)
      val {sub = subGrp, ...} = AbelianGroup.subgroup (abG, allAbGens)
      val totOrder = AbelianGroup.order abG
      val subOrder = AbelianGroup.order subGrp
      val unitIdx = IntInf.toInt (IntInf.quot (totOrder, subOrder))

      (* Build exact row-HNF subgroup for membership testing *)
      val invs = AbelianGroup.invariants abG
      val rDim = List.length invs
      val relRows = List.tabulate (rDim, fn i =>
        let val di = List.nth (invs, i)
        in Vector.tabulate (rDim, fn j => if i = j then di else zeroI) end)
      val genRows = List.map AbelianGroup.toCoords allAbGens
      val hnfMat =
        if rDim = 0 then IntMat.zero (0, 0)
        else IntMat.hnf (IntMat.fromRows (Vector.fromList (genRows @ relRows)))
      val hnfRows = IntMat.toRows hnfMat

      fun inSubgroup (r : IntInf.int) : bool =
        if rDim = 0 then true
        else
          let
            val v = AbelianGroup.toCoords (residueToAb r)
            (* Reduce v against upper-triangular row HNF hnfRows *)
            val arr = Array.tabulate (rDim, fn i => Vector.sub (v, i))
            fun reduceRow rowIdx =
              if rowIdx >= Vector.length hnfRows then ()
              else
                let
                  val row = Vector.sub (hnfRows, rowIdx)
                  fun findPiv j =
                    if j >= rDim then NONE
                    else if Vector.sub (row, j) <> zeroI then SOME j
                    else findPiv (j + 1)
                in
                  case findPiv 0 of
                    NONE => reduceRow (rowIdx + 1)
                  | SOME piv =>
                      let
                        val aPiv = Array.sub (arr, piv)
                        val rPiv = Vector.sub (row, piv)
                        val q =
                          if IntInf.>= (aPiv, zeroI) then IntInf.quot (aPiv, rPiv)
                          else IntInf.~ (IntInf.quot (IntInf.+ (IntInf.~ aPiv, IntInf.- (rPiv, oneI)), rPiv))
                        fun subJ j =
                          if j >= rDim then ()
                          else
                            (Array.update (arr, j,
                               IntInf.- (Array.sub (arr, j), IntInf.* (q, Vector.sub (row, j))));
                             subJ (j + 1))
                      in
                        subJ piv;
                        reduceRow (rowIdx + 1)
                      end
                end
            val () = reduceRow 0
          in
            Vector.all (fn c => c = zeroI) (Array.vector arr)
          end

      (* Minimal conductor exponent c in 0..c0 such that 1 + p^c Z_p <= N(O_k^x) *)
      fun findConductor (c : int) : int =
        if c >= c0 then c0
        else if c = 0 then
          if unitIdx = 1 then 0 else findConductor 1
        else
          let
            val pc = powInf (p, c)
            (* Generators of (1 + p^c Z_p) / (1 + p^{c0} Z_p) *)
            val testElts =
              if p = twoI andalso c = 1 then
                [IntInf.mod (IntInf.~ oneI, modP), IntInf.fromInt 5]
              else
                [IntInf.mod (IntInf.+ (oneI, pc), modP)]
          in
            if List.all inSubgroup testElts then c
            else findConductor (c + 1)
          end

      val condExp = findConductor 0
      val nPi = normOfPi (k, Int.max (c0 + 2, 4))
      val nPiLifted = Padic.lift (#qp k, nPi)
      val nPiUnitRat = Rational./ (nPiLifted, Rational.fromIntInf (powInf (p, f)))
      val piNormUnit = IntInf.mod (IntInf.* (Rational.num nPiUnitRat,
                                             invMod (Rational.den nPiUnitRat, modP)), modP)
    in
      {
        c0 = c0,
        modP = modP,
        group = znG,
        abGroup = abG,
        normSub = {index = SOME (IntInf.fromInt unitIdx), hnfRows = hnfRows},
        unitIndex = unitIdx,
        conductorExp = condExp,
        piNormUnit = piNormUnit
      }
    end

  fun normGroupIndex (k : ext) : int =
    let
      val info = computeNormSubgroup k
    in
      #f k * #unitIndex info
    end

  fun localConductor (k : ext) : int =
    #conductorExp (computeNormSubgroup k)

  fun isLocalNorm (k : ext, x : Padic.t) : bool =
    let
      val () =
        if Padic.isZero x then
          MathError.raiseError (MathError.DivByZero, "PadicExt.isLocalNorm",
            "norm test requires nonzero element of Q_p")
        else ()
      val p = #p k
      val f = #f k
      val vx = Padic.valuation x
    in
      if vx mod f <> 0 then false
      else
        let
          val info = computeNormSubgroup k
          val modP = #modP info
          val znG = #group info
          val abG = #abGroup info
          val hnfRows = #hnfRows (#normSub info)
          val rDim = List.length (AbelianGroup.invariants abG)
        in
          if rDim = 0 then true
          else
            let
              val mVal = vx div f
              val lifted = Padic.lift (#qp k, x)
              val uRat =
                if vx >= 0 then Rational./ (lifted, Rational.fromIntInf (powInf (p, vx)))
                else Rational.* (lifted, Rational.fromIntInf (powInf (p, ~vx)))
              val uRes = IntInf.mod (IntInf.* (Rational.num uRat,
                                               invMod (Rational.den uRat, modP)), modP)
              val piU = #piNormUnit info
              fun modPow (b, exp) =
                let
                  fun go (bs, kE, acc) =
                    if kE <= 0 then acc
                    else
                      let val acc' = if kE mod 2 = 1 then IntInf.mod (IntInf.* (acc, bs), modP) else acc
                      in go (IntInf.mod (IntInf.* (bs, bs), modP), kE div 2, acc') end
                in
                  if exp >= 0 then go (b, exp, oneI)
                  else go (invMod (b, modP), ~exp, oneI)
                end
              val adj = IntInf.mod (IntInf.* (uRes, modPow (piU, ~mVal)), modP)
              val logs = ZnStar.conreyLog (znG, adj)
              val v = AbelianGroup.toCoords (AbelianGroup.fromCoords (abG, Vector.fromList logs))
              val arr = Array.tabulate (rDim, fn i => Vector.sub (v, i))
              fun reduceRow rowIdx =
                if rowIdx >= Vector.length hnfRows then ()
                else
                  let
                    val row = Vector.sub (hnfRows, rowIdx)
                    fun findPiv j =
                      if j >= rDim then NONE
                      else if Vector.sub (row, j) <> zeroI then SOME j
                      else findPiv (j + 1)
                  in
                    case findPiv 0 of
                      NONE => reduceRow (rowIdx + 1)
                    | SOME piv =>
                        let
                          val aPiv = Array.sub (arr, piv)
                          val rPiv = Vector.sub (row, piv)
                          val q =
                            if IntInf.>= (aPiv, zeroI) then IntInf.quot (aPiv, rPiv)
                            else IntInf.~ (IntInf.quot (IntInf.+ (IntInf.~ aPiv, IntInf.- (rPiv, oneI)), rPiv))
                          fun subJ j =
                            if j >= rDim then ()
                            else
                              (Array.update (arr, j,
                                 IntInf.- (Array.sub (arr, j), IntInf.* (q, Vector.sub (row, j))));
                               subJ (j + 1))
                        in
                          subJ piv;
                          reduceRow (rowIdx + 1)
                        end
                  end
              val () = reduceRow 0
            in
              Vector.all (fn c => c = zeroI) (Array.vector arr)
            end
        end
    end

  fun localArtinSymbol (k : ext, x : Padic.t) : artin_symbol =
    let
      val () =
        if Padic.isZero x then
          MathError.raiseError (MathError.DivByZero, "PadicExt.localArtinSymbol",
            "local Artin symbol requires nonzero element of Q_p")
        else ()
      val p = #p k
      val e = #e k
      val f = #f k
      val vx = Padic.valuation x
      val fExp = vx mod f
      val isNorm = isLocalNorm (k, x)
    in
      if e = 1 then
        {
          isTrivial = isNorm,
          frobExp = fExp,
          rootOfUnity = one k,
          applyOpt = SOME (fn y => frobenius (k, y, fExp))
        }
      else if f = 1 andalso e = 2 then
        (* Quadratic totally ramified extension: unique nontrivial automorphism flips pi *)
        let
          val a1 = Vector.sub (Vector.sub (#eisenExact k, 1), 0)
          val negA1 = fromInt (k, IntInf.~ a1)
          fun flipPi (y : elt) : elt =
            if isNorm then y
            else
              (* Automorphism sends pi -> -a1 - pi *)
              let
                val yPoly =
                  case y of
                    Zero _ => Vector.fromList []
                  | NonZero {valn, relPrec = rp, unit} =>
                      let
                        val piImg = sub (k, changePrec (k, negA1, rp + 4),
                                         changePrec (k, uniformizer k, rp + 4))
                        val c0 = fromIntPrec (k, Vector.sub (Vector.sub (unit, 0), 0), rp + 2)
                        val c1 = fromIntPrec (k, Vector.sub (Vector.sub (unit, 1), 0), rp + 2)
                        val uImg = add (k, c0, mul (k, c1, piImg))
                        val piPow = pow (k, piImg, IntInf.fromInt valn)
                      in
                        Vector.fromList [changePrec (k, mul (k, piPow, uImg), rp)]
                      end
              in
                if Vector.length yPoly = 0 then y else Vector.sub (yPoly, 0)
              end
          val rootU = if isNorm then one k else neg (k, one k)
        in
          {
            isTrivial = isNorm,
            frobExp = 0,
            rootOfUnity = rootU,
            applyOpt = SOME flipPi
          }
        end
      else if f = 1 andalso IntInf.rem (IntInf.- (p, oneI), IntInf.fromInt e) = zeroI andalso
              Vector.all (fn i => i = 0 orelse okIsZero (Vector.sub (#eisenExact k, i)))
                (Vector.tabulate (e, fn i => i)) then
        (* Pure Kummer tame extension pi^e = -a_0 = p * u with e | (p - 1) *)
        let
          val bElt = fromInt (k, IntInf.~ (Vector.sub (Vector.sub (#eisenExact k, 0), 0)))
          val qpExt = baseField (p, #mode k)
          val xBase = fromPadic (qpExt, x)
          val bBase = fromInt (qpExt, IntInf.~ (Vector.sub (Vector.sub (#eisenExact k, 0), 0)))
          val zetaBase = tameHilbertSymbol (qpExt, xBase, bBase, e)
          val zeta = embedFromUnram (k, zetaBase)
          val _ = bElt
          fun kummerAuto (y : elt) : elt =
            case y of
              Zero _ => y
            | NonZero {valn, relPrec = rp, unit} =>
                let
                  val piImg = mul (k, changePrec (k, zeta, rp + 2), changePrec (k, uniformizer k, rp + 2))
                  fun sumI (i, acc) =
                    if i >= e then acc
                    else
                      let
                        val ci = fromIntPrec (k, Vector.sub (Vector.sub (unit, i), 0), rp + 2)
                        val term = mul (k, ci, pow (k, piImg, IntInf.fromInt i))
                      in
                        sumI (i + 1, add (k, acc, term))
                      end
                  val uImg = sumI (0, Zero (rp + 2))
                in
                  changePrec (k, mul (k, pow (k, piImg, IntInf.fromInt valn), uImg), rp)
                end
        in
          {
            isTrivial = isNorm,
            frobExp = 0,
            rootOfUnity = zeta,
            applyOpt = SOME kummerAuto
          }
        end
      else
        {
          isTrivial = isNorm,
          frobExp = fExp,
          rootOfUnity = one k,
          applyOpt = NONE
        }
    end

  (* ---- Formatting and RingCtx / ValRing adapters ---- *)

  fun toString (k : ext, x : elt) : string =
    let
      val e = #e k
      val f = #f k
      val pStr = IntInf.toString (#p k)
      val piName = if e = 1 then pStr else "pi"
    in
      case x of
        Zero v => "O(" ^ piName ^ "^" ^ intToAscii v ^ ")"
      | NonZero {valn, relPrec = rp, unit} =>
          let
            fun formatOk (ok : ok_elt) : string =
              let
                fun go (j, acc) =
                  if j >= f then List.rev acc
                  else
                    let val cj = Vector.sub (ok, j)
                    in
                      if cj = zeroI then go (j + 1, acc)
                      else
                        let
                          val term =
                            if j = 0 then IntInf.toString cj
                            else if j = 1 then
                              (if cj = oneI then "t" else IntInf.toString cj ^ "*t")
                            else
                              (if cj = oneI then "t^" ^ Int.toString j
                               else IntInf.toString cj ^ "*t^" ^ Int.toString j)
                        in
                          go (j + 1, term :: acc)
                        end
                    end
                val parts = go (0, [])
              in
                case parts of
                  [] => "0"
                | [s] => s
                | _ => "(" ^ String.concatWith " + " parts ^ ")"
              end
            fun goI (i, acc) =
              if i >= e then List.rev acc
              else
                let val oi = Vector.sub (unit, i)
                in
                  if okIsZero oi then goI (i + 1, acc)
                  else
                    let
                      val s = formatOk oi
                      val term =
                        if i = 0 then s
                        else if i = 1 then
                          (if s = "1" then piName else s ^ "*" ^ piName)
                        else
                          (if s = "1" then piName ^ "^" ^ Int.toString i
                           else s ^ "*" ^ piName ^ "^" ^ Int.toString i)
                    in
                      goI (i + 1, term :: acc)
                    end
                end
            val uStr = String.concatWith " + " (goI (0, []))
            val prefix =
              if valn = 0 then uStr
              else if valn = 1 then piName ^ "*(" ^ uStr ^ ")"
              else piName ^ "^" ^ intToAscii valn ^ "*(" ^ uStr ^ ")"
          in
            prefix ^ " + O(" ^ piName ^ "^" ^ intToAscii (valn + rp) ^ ")"
          end
    end

  fun compareElt (a : elt, b : elt) : order =
    case (a, b) of
      (Zero va, Zero vb) => Int.compare (va, vb)
    | (Zero _, NonZero _) => LESS
    | (NonZero _, Zero _) => GREATER
    | (NonZero {valn = va, relPrec = pa, unit = ua},
       NonZero {valn = vb, relPrec = pb, unit = ub}) =>
        (case Int.compare (va, vb) of
           EQUAL =>
             (case Int.compare (pa, pb) of
                EQUAL =>
                  let
                    fun cmpI i =
                      if i >= Vector.length ua then EQUAL
                      else
                        let
                          val oa = Vector.sub (ua, i)
                          val ob = Vector.sub (ub, i)
                          fun cmpJ j =
                            if j >= Vector.length oa then cmpI (i + 1)
                            else
                              case IntInf.compare (Vector.sub (oa, j), Vector.sub (ob, j)) of
                                EQUAL => cmpJ (j + 1)
                              | ord => ord
                        in
                          cmpJ 0
                        end
                  in
                    cmpI 0
                  end
              | ord => ord)
         | ord => ord)

  fun fieldCtx (k : ext) : elt RingCtx.field_ctx =
    let
      val rCtx : elt RingCtx.ring_ctx = {
        name = "Q_" ^ IntInf.toString (#p k) ^ "(e=" ^ Int.toString (#e k) ^ ",f=" ^ Int.toString (#f k) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = Zero (#defPrec k),
        one = one k,
        isZero = isZero,
        equal = fn (a, b) => isZero (sub (k, a, b)),
        compare = compareElt,
        toString = fn x => toString (k, x),
        add = fn (a, b) => add (k, a, b),
        sub = fn (a, b) => sub (k, a, b),
        neg = fn a => neg (k, a),
        mul = fn (a, b) => mul (k, a, b),
        fromInt = fn n => fromInt (k, n),
        invOpt = fn a => if isZero a then NONE else SOME (inv (k, a))
      }
    in
      {
        ring = rCtx,
        inv = fn a => inv (k, a),
        divF = fn (a, b) => divF (k, a, b),
        fromRational = fn r => fromRat (k, r)
      }
    end

  fun valuedFieldCtx (k : ext) : elt RingCtx.valued_field_ctx =
    {
      field = fieldCtx k,
      valuation = fn x => if isZero x then NONE else SOME (valuation x),
      precision = fn x => if isZero x then NONE else SOME (relPrec x)
    }

  fun valRingDivRem (k : ext, a : elt, b : elt) : elt * elt =
    let
      val () =
        if isZero b then
          MathError.raiseError (MathError.DivByZero, "PadicExt.valRingDivRem",
            "division by zero in valuation ring")
        else if valuation a < 0 orelse valuation b < 0 then
          MathError.raiseError (MathError.Domain, "PadicExt.valRingDivRem",
            "elements must be integral (valuation >= 0)")
        else ()
    in
      if isZero a then (Zero (valuation a), Zero (valuation a))
      else if valuation a >= valuation b then (divF (k, a, b), Zero (absPrec a))
      else (Zero (absPrec a), a)
    end

  fun valRingEuclideanCtx (k : ext) : elt RingCtx.euclidean_ctx =
    let
      val fCtx = fieldCtx k
      val rBase = #ring fCtx
      val rCtx : elt RingCtx.ring_ctx = {
        name = "O_Q_" ^ IntInf.toString (#p k) ^ "(e=" ^ Int.toString (#e k) ^ ",f=" ^ Int.toString (#f k) ^ ")",
        isCommutative = true,
        characteristic = zeroI,
        zero = #zero rBase,
        one = #one rBase,
        isZero = isZero,
        equal = #equal rBase,
        compare = compareElt,
        toString = #toString rBase,
        add = #add rBase,
        sub = #sub rBase,
        neg = #neg rBase,
        mul = #mul rBase,
        fromInt = #fromInt rBase,
        invOpt = fn a => if isZero a orelse valuation a <> 0 then NONE else SOME (inv (k, a))
      }
      fun exactDiv (a, b) =
        if isZero b then NONE
        else if isZero a then SOME a
        else if valuation a >= valuation b then SOME (divF (k, a, b))
        else NONE
      fun unitNormal a =
        case a of
          Zero _ => {unitPart = one k, canonical = a}
        | NonZero {valn, relPrec = rp, unit} =>
            {
              unitPart = NonZero {valn = 0, relPrec = rp, unit = unit},
              canonical = NonZero {valn = valn, relPrec = rp, unit = olOne (#e k, #f k)}
            }
      fun gcdOk (a, b) =
        if isZero a then #canonical (unitNormal b)
        else if isZero b then #canonical (unitNormal a)
        else if valuation a <= valuation b then #canonical (unitNormal a)
        else #canonical (unitNormal b)
      fun gcdExtOk (a, b) =
        if isZero a andalso isZero b then {g = a, u = Zero (#defPrec k), v = Zero (#defPrec k)}
        else if isZero b orelse (not (isZero a) andalso valuation a <= valuation b) then
          let
            val {unitPart, canonical} = unitNormal a
          in
            {g = canonical, u = inv (k, unitPart), v = Zero (#defPrec k)}
          end
        else
          let
            val {unitPart, canonical} = unitNormal b
          in
            {g = canonical, u = Zero (#defPrec k), v = inv (k, unitPart)}
          end
    in
      {
        ring = rCtx,
        exactDiv = exactDiv,
        unitNormal = unitNormal,
        divRem = fn (a, b) => valRingDivRem (k, a, b),
        gcd = gcdOk,
        gcdExt = gcdExtOk
      }
    end
end
