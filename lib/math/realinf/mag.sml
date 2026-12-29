(* Fast unsigned error-radius arithmetic with normalized 30-bit significand
   and unbounded IntInf.int exponent (docs/plans/lib/realinf.md, Section 1). *)

structure Mag :> MAG =
struct
  datatype t =
      Zero
    | PosInf
    | Fin of {man : int, exp : IntInf.int}

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2

  val minMan : int = 536870912    (* 2^29 *)
  val limb : int = 1073741824     (* 2^30 *)

  val zero : t = Zero
  val one : t = Fin {man = minMan, exp = z1}
  val posInf : t = PosInf

  (* Precomputed 30-bit and 60-bit bounds for ln 2, 1 / ln 2, and log10 2. *)
  val ln2Hi : t = Fin {man = 744261118, exp = z0}  (* ceil(2^30 * ln 2) * 2^-30 *)
  val ln2Lo : t = Fin {man = 744261117, exp = z0}  (* floor(2^30 * ln 2) * 2^-30 *)
  val invLn2Hi60 : IntInf.int =
    case IntInf.fromString "1663314137230540312" of
      SOME v => v
    | NONE => raise Fail "Mag: bad constant"
  val invLn2Lo60 : IntInf.int =
    case IntInf.fromString "1663314137230540311" of
      SOME v => v
    | NONE => raise Fail "Mag: bad constant"
  val log10TwoLo128 : IntInf.int =
    case IntInf.fromString "102435199438739363750012109250103232700" of
      SOME v => v
    | NONE => raise Fail "Mag: bad constant"
  val log10TwoHi128 : IntInf.int =
    case IntInf.fromString "102435199438739363750012109250103232701" of
      SOME v => v
    | NONE => raise Fail "Mag: bad constant"

  val expCap : IntInf.int = IntInf.fromInt 700000000
  val expNegFloor : IntInf.int = IntInf.fromInt ~1000000000

  (* Bit length of v with 0 < v < 2^61 in 63-bit int. *)
  fun bitLen60 (v : int) : int =
    let
      val w = Word.fromInt v
      val (w, b0) = if Word.>= (w, Word.<< (0w1, 0w32)) then (Word.>> (w, 0w32), 32) else (w, 0)
      val (w, b1) = if Word.>= (w, 0wx10000) then (Word.>> (w, 0w16), Int.+ (b0, 16)) else (w, b0)
      val (w, b2) = if Word.>= (w, 0wx100) then (Word.>> (w, 0w8), Int.+ (b1, 8)) else (w, b1)
      val (w, b3) = if Word.>= (w, 0wx10) then (Word.>> (w, 0w4), Int.+ (b2, 4)) else (w, b2)
      val (w, b4) = if Word.>= (w, 0wx4) then (Word.>> (w, 0w2), Int.+ (b3, 2)) else (w, b3)
      val (w, b5) = if Word.>= (w, 0wx2) then (Word.>> (w, 0w1), Int.+ (b4, 1)) else (w, b4)
    in
      if w <> 0w0 then Int.+ (b5, 1) else b5
    end

  (* Normalize v * 2^(e - 30) upward for 0 < v < 2^61. *)
  fun normUp60 (v : int, e : IntInf.int) : t =
    let
      val b = bitLen60 v
    in
      if Int.<= (b, 30) then
        let
          val s = Int.- (30, b)
          val m = Word.toInt (Word.<< (Word.fromInt v, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.- (e, IntInf.fromInt s)}
        end
      else
        let
          val s = Int.- (b, 30)
          val sw = Word.fromInt s
          val w = Word.fromInt v
          val q = Word.toInt (Word.>> (w, sw))
          val mask = Word.- (Word.<< (0w1, sw), 0w1)
          val m1 = if Word.andb (w, mask) <> 0w0 then Int.+ (q, 1) else q
          val e1 = IntInf.+ (e, IntInf.fromInt s)
        in
          if m1 = limb then Fin {man = minMan, exp = IntInf.+ (e1, z1)}
          else Fin {man = m1, exp = e1}
        end
    end

  (* Normalize v * 2^(e - 30) downward for 0 < v < 2^61. *)
  fun normDown60 (v : int, e : IntInf.int) : t =
    let
      val b = bitLen60 v
    in
      if Int.<= (b, 30) then
        let
          val s = Int.- (30, b)
          val m = Word.toInt (Word.<< (Word.fromInt v, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.- (e, IntInf.fromInt s)}
        end
      else
        let
          val s = Int.- (b, 30)
          val m = Word.toInt (Word.>> (Word.fromInt v, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.+ (e, IntInf.fromInt s)}
        end
    end

  (* Convert positive IntInf value a * 2^eShift upward to Mag.t. *)
  fun fromPosIntInfUp (a : IntInf.int, eShift : IntInf.int) : t =
    let
      val b = Int.+ (IntInf.log2 a, 1)
    in
      if Int.<= (b, 30) then
        let
          val s = Int.- (30, b)
          val m = IntInf.toInt (IntInf.<< (a, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.+ (IntInf.fromInt b, eShift)}
        end
      else
        let
          val s = Int.- (b, 30)
          val sw = Word.fromInt s
          val q = IntInf.~>> (a, sw)
          val hasRem = IntInf.compare (IntInf.<< (q, sw), a) <> EQUAL
          val qi = IntInf.toInt q
          val m1 = if hasRem then Int.+ (qi, 1) else qi
          val e1 = IntInf.+ (IntInf.fromInt b, eShift)
        in
          if m1 = limb then Fin {man = minMan, exp = IntInf.+ (e1, z1)}
          else Fin {man = m1, exp = e1}
        end
    end

  (* Convert positive IntInf value a * 2^eShift downward to Mag.t. *)
  fun fromPosIntInfDown (a : IntInf.int, eShift : IntInf.int) : t =
    let
      val b = Int.+ (IntInf.log2 a, 1)
    in
      if Int.<= (b, 30) then
        let
          val s = Int.- (30, b)
          val m = IntInf.toInt (IntInf.<< (a, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.+ (IntInf.fromInt b, eShift)}
        end
      else
        let
          val s = Int.- (b, 30)
          val m = IntInf.toInt (IntInf.~>> (a, Word.fromInt s))
        in
          Fin {man = m, exp = IntInf.+ (IntInf.fromInt b, eShift)}
        end
    end

  fun fromIntInf (n : IntInf.int) : t =
    if IntInf.compare (n, z0) = EQUAL then Zero
    else fromPosIntInfUp (IntInf.abs n, z0)

  fun fromIntInfLower (n : IntInf.int) : t =
    if IntInf.compare (n, z0) = EQUAL then Zero
    else fromPosIntInfDown (IntInf.abs n, z0)

  fun fromInt (n : int) : t =
    if n = 0 then Zero
    else fromIntInf (IntInf.fromInt n)

  fun from2Exp (e : IntInf.int) : t =
    Fin {man = minMan, exp = IntInf.+ (e, z1)}

  fun fromReal (x : real) : t =
    if not (Real.isFinite x) then PosInf
    else if Real.== (x, 0.0) then Zero
    else
      let
        val ax = Real.abs x
        val {man, exp} = Real.toManExp ax
        val scaled = Real.fromManExp {man = man, exp = 30}
        val m0 = Real.toLargeInt IEEEReal.TO_ZERO scaled
        val rem = Real.- (scaled, Real.fromLargeInt m0)
        val m0i = IntInf.toInt m0
        val m1 = if Real.> (rem, 0.0) then Int.+ (m0i, 1) else m0i
        val eInf = IntInf.fromInt exp
      in
        if m1 = limb then Fin {man = minMan, exp = IntInf.+ (eInf, z1)}
        else Fin {man = m1, exp = eInf}
      end

  fun isZero Zero = true
    | isZero _ = false

  fun isFinite PosInf = false
    | isFinite _ = true

  fun isInf PosInf = true
    | isInf _ = false

  fun toManExp (Fin {man, exp}) = SOME {man = man, exp = exp}
    | toManExp _ = NONE

  fun toReal Zero = 0.0
    | toReal PosInf = Real.posInf
    | toReal (Fin {man, exp}) =
        if IntInf.compare (exp, IntInf.fromInt 1024) = GREATER then Real.posInf
        else if IntInf.compare (exp, IntInf.fromInt ~1074) <> GREATER then Real.minPos
        else
          let
            val ei = IntInf.toInt exp
          in
            if Int.>= (ei, ~1044) then
              Real.fromManExp {man = Real.fromInt man, exp = Int.- (ei, 30)}
            else
              (* Subnormal range: ~1073 <= ei <= ~1045; LSB is 2^(~1074). *)
              let
                val shift = Int.- (~1044, ei)
                val sw = Word.fromInt shift
                val w = Word.fromInt man
                val q = Word.toInt (Word.>> (w, sw))
                val mask = Word.- (Word.<< (0w1, sw), 0w1)
                val q1 = if Word.andb (w, mask) <> 0w0 then Int.+ (q, 1) else q
              in
                Real.fromManExp {man = Real.fromInt q1, exp = ~1074}
              end
          end

  fun compare (Zero, Zero) = EQUAL
    | compare (Zero, _) = LESS
    | compare (_, Zero) = GREATER
    | compare (PosInf, PosInf) = EQUAL
    | compare (PosInf, _) = GREATER
    | compare (_, PosInf) = LESS
    | compare (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        (case IntInf.compare (e1, e2) of
           EQUAL => Int.compare (m1, m2)
         | ord => ord)

  fun min (a, b) = if compare (a, b) <> GREATER then a else b
  fun max (a, b) = if compare (a, b) <> LESS then a else b

  fun mul2Exp (Zero, _) = Zero
    | mul2Exp (PosInf, _) = PosInf
    | mul2Exp (Fin {man, exp}, e) = Fin {man = man, exp = IntInf.+ (exp, e)}

  fun add (PosInf, _) = PosInf
    | add (_, PosInf) = PosInf
    | add (Zero, b) = b
    | add (a, Zero) = a
    | add (a as Fin {man = m1, exp = e1}, b as Fin {man = m2, exp = e2}) =
        if IntInf.compare (e1, e2) = LESS then add (b, a)
        else
          let
            val d = IntInf.- (e1, e2)
          in
            if IntInf.compare (d, IntInf.fromInt 30) <> LESS then
              let val m' = Int.+ (m1, 1)
              in
                if m' = limb then Fin {man = minMan, exp = IntInf.+ (e1, z1)}
                else Fin {man = m', exp = e1}
              end
            else
              let
                val di = IntInf.toInt d
                val sw = Word.fromInt di
                val w2 = Word.fromInt m2
                val shifted = Word.toInt (Word.>> (w2, sw))
                val mask = Word.- (Word.<< (0w1, sw), 0w1)
                val carry = if Word.andb (w2, mask) <> 0w0 then 1 else 0
                val sum = Int.+ (Int.+ (m1, shifted), carry)
              in
                if Int.>= (sum, limb) then
                  let
                    val ws = Word.fromInt sum
                    val q = Word.toInt (Word.>> (ws, 0w1))
                    val c = Word.toInt (Word.andb (ws, 0w1))
                    val m' = Int.+ (q, c)
                  in
                    if m' = limb then Fin {man = minMan, exp = IntInf.+ (e1, z2)}
                    else Fin {man = m', exp = IntInf.+ (e1, z1)}
                  end
                else
                  Fin {man = sum, exp = e1}
              end
          end

  fun addLower (PosInf, _) = PosInf
    | addLower (_, PosInf) = PosInf
    | addLower (Zero, b) = b
    | addLower (a, Zero) = a
    | addLower (a as Fin {man = m1, exp = e1}, b as Fin {man = m2, exp = e2}) =
        if IntInf.compare (e1, e2) = LESS then addLower (b, a)
        else
          let
            val d = IntInf.- (e1, e2)
          in
            if IntInf.compare (d, IntInf.fromInt 30) <> LESS then a
            else
              let
                val sw = Word.fromInt (IntInf.toInt d)
                val shifted = Word.toInt (Word.>> (Word.fromInt m2, sw))
              in
                normDown60 (Int.+ (m1, shifted), e1)
              end
          end

  fun add2Exp (r, e) = add (r, from2Exp e)

  fun subLower (Zero, _) = Zero
    | subLower (_, PosInf) = Zero
    | subLower (PosInf, _) = PosInf
    | subLower (a as Fin _, Zero) = a
    | subLower (a as Fin {man = m1, exp = e1}, b as Fin {man = m2, exp = e2}) =
        if compare (a, b) <> GREATER then Zero
        else
          let
            val d = IntInf.- (e1, e2)
          in
            if IntInf.compare (d, IntInf.fromInt 30) <> LESS then
              if m1 > minMan then Fin {man = Int.- (m1, 1), exp = e1}
              else Fin {man = Int.- (limb, 2), exp = IntInf.- (e1, z1)}
            else
              let
                val sw = Word.fromInt (IntInf.toInt d)
                val v1 = Word.toInt (Word.<< (Word.fromInt m1, sw))
                val diff = Int.- (v1, m2)
              in
                if Int.<= (diff, 0) then Zero
                else normDown60 (diff, e2)
              end
          end

  fun mul (Zero, _) = Zero
    | mul (_, Zero) = Zero
    | mul (PosInf, _) = PosInf
    | mul (_, PosInf) = PosInf
    | mul (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        let
          val p = Int.* (m1, m2)
          val wp = Word.fromInt p
          val eSum = IntInf.+ (e1, e2)
          val two59 = Word.<< (0w1, 0w59)
        in
          if Word.>= (wp, two59) then
            let
              val q = Word.toInt (Word.>> (wp, 0w30))
              val m' = if Word.andb (wp, 0wx3FFFFFFF) <> 0w0 then Int.+ (q, 1) else q
            in
              if m' = limb then Fin {man = minMan, exp = IntInf.+ (eSum, z1)}
              else Fin {man = m', exp = eSum}
            end
          else
            let
              val q = Word.toInt (Word.>> (wp, 0w29))
              val m' = if Word.andb (wp, 0wx1FFFFFFF) <> 0w0 then Int.+ (q, 1) else q
              val e' = IntInf.- (eSum, z1)
            in
              if m' = limb then Fin {man = minMan, exp = eSum}
              else Fin {man = m', exp = e'}
            end
        end

  fun mulLower (Zero, _) = Zero
    | mulLower (_, Zero) = Zero
    | mulLower (PosInf, _) = PosInf
    | mulLower (_, PosInf) = PosInf
    | mulLower (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        let
          val p = Int.* (m1, m2)
          val wp = Word.fromInt p
          val eSum = IntInf.+ (e1, e2)
          val two59 = Word.<< (0w1, 0w59)
        in
          if Word.>= (wp, two59) then
            Fin {man = Word.toInt (Word.>> (wp, 0w30)), exp = eSum}
          else
            Fin {man = Word.toInt (Word.>> (wp, 0w29)), exp = IntInf.- (eSum, z1)}
        end

  fun divide (_, Zero) = PosInf
    | divide (Zero, _) = Zero
    | divide (PosInf, _) = PosInf
    | divide (_, PosInf) = Zero
    | divide (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        let
          val eDiff = IntInf.- (e1, e2)
        in
          if Int.>= (m1, m2) then
            let
              val num = Word.toInt (Word.<< (Word.fromInt m1, 0w29))
              val q0 = Int.quot (num, m2)
              val r = Int.rem (num, m2)
              val q = if r <> 0 then Int.+ (q0, 1) else q0
              val e' = IntInf.+ (eDiff, z1)
            in
              if q = limb then Fin {man = minMan, exp = IntInf.+ (e', z1)}
              else Fin {man = q, exp = e'}
            end
          else
            let
              val num = Word.toInt (Word.<< (Word.fromInt m1, 0w30))
              val q0 = Int.quot (num, m2)
              val r = Int.rem (num, m2)
              val q = if r <> 0 then Int.+ (q0, 1) else q0
            in
              if q = limb then Fin {man = minMan, exp = IntInf.+ (eDiff, z1)}
              else Fin {man = q, exp = eDiff}
            end
        end

  fun divideLower (_, PosInf) = Zero
    | divideLower (Zero, _) = Zero
    | divideLower (_, Zero) = PosInf
    | divideLower (PosInf, _) = PosInf
    | divideLower (Fin {man = m1, exp = e1}, Fin {man = m2, exp = e2}) =
        let
          val eDiff = IntInf.- (e1, e2)
        in
          if Int.>= (m1, m2) then
            let
              val num = Word.toInt (Word.<< (Word.fromInt m1, 0w29))
              val q = Int.quot (num, m2)
            in
              Fin {man = q, exp = IntInf.+ (eDiff, z1)}
            end
          else
            let
              val num = Word.toInt (Word.<< (Word.fromInt m1, 0w30))
              val q = Int.quot (num, m2)
            in
              Fin {man = q, exp = eDiff}
            end
        end

  fun inv r = divide (one, r)
  fun invLower r = divideLower (one, r)
  fun sqr r = mul (r, r)

  (* Exact floor(sqrt(n)) for 2^58 <= n < 2^60 in 63-bit int. *)
  fun isqrt60 (n : int) : int =
    let
      val s0 = Real.floor (Math.sqrt (Real.fromInt n))
      val s1 = Int.quot (Int.+ (s0, Int.quot (n, s0)), 2)
      val s2 = Int.quot (Int.+ (s1, Int.quot (n, s1)), 2)
      fun adjDown s = if Int.> (Int.* (s, s), n) then adjDown (Int.- (s, 1)) else s
      fun adjUp s =
        let val s' = Int.+ (s, 1)
        in if Int.<= (Int.* (s', s'), n) then adjUp s' else s end
    in
      adjUp (adjDown s2)
    end

  fun sqrt Zero = Zero
    | sqrt PosInf = PosInf
    | sqrt (Fin {man, exp}) =
        let
          val (qExp, rem) = IntInf.divMod (exp, z2)
        in
          if IntInf.compare (rem, z0) = EQUAL then
            let
              val n = Word.toInt (Word.<< (Word.fromInt man, 0w30))
              val s = isqrt60 n
              val m' = if Int.< (Int.* (s, s), n) then Int.+ (s, 1) else s
            in
              if m' = limb then Fin {man = minMan, exp = IntInf.+ (qExp, z1)}
              else Fin {man = m', exp = qExp}
            end
          else
            let
              val n = Word.toInt (Word.<< (Word.fromInt man, 0w29))
              val s = isqrt60 n
              val m' = if Int.< (Int.* (s, s), n) then Int.+ (s, 1) else s
              val e' = IntInf.+ (qExp, z1)
            in
              if m' = limb then Fin {man = minMan, exp = IntInf.+ (e', z1)}
              else Fin {man = m', exp = e'}
            end
        end

  fun sqrtLower Zero = Zero
    | sqrtLower PosInf = PosInf
    | sqrtLower (Fin {man, exp}) =
        let
          val (qExp, rem) = IntInf.divMod (exp, z2)
        in
          if IntInf.compare (rem, z0) = EQUAL then
            let
              val n = Word.toInt (Word.<< (Word.fromInt man, 0w30))
              val s = isqrt60 n
            in
              Fin {man = s, exp = qExp}
            end
          else
            let
              val n = Word.toInt (Word.<< (Word.fromInt man, 0w29))
              val s = isqrt60 n
            in
              Fin {man = s, exp = IntInf.+ (qExp, z1)}
            end
        end

  fun rsqrt r = inv (sqrtLower r)

  fun pow (r, n : int) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "Mag.pow", "exponent must be non-negative")
    else if n = 0 then one
    else
      case r of
        Zero => Zero
      | PosInf => PosInf
      | _ =>
          let
            fun loop (base, k, acc) =
              if k = 0 then acc
              else
                let
                  val acc' = if Int.rem (k, 2) = 1 then mul (acc, base) else acc
                  val k' = Int.quot (k, 2)
                in
                  if k' = 0 then acc'
                  else loop (sqr base, k', acc')
                end
          in
            loop (r, n, one)
          end

  (* Horner upper bound for (exp(r) - 1) / r on 0 <= r <= 1. *)
  fun expm1SmallRatio (r : t) : t =
    let
      val h11 = add (one, divide (r, fromInt 11))
      fun step (k, acc) =
        if Int.< (k, 2) then acc
        else step (Int.- (k, 1), add (one, mul (divide (r, fromInt k), acc)))
    in
      step (11, h11)
    end

  (* Horner lower bound for exp(r) on 0 <= r <= 1. *)
  fun expSmallLower (r : t) : t =
    let
      fun step (k, acc) =
        if Int.< (k, 1) then acc
        else step (Int.- (k, 1), addLower (one, mulLower (divideLower (r, fromInt k), acc)))
    in
      step (11, one)
    end

  fun exp Zero = one
    | exp PosInf = PosInf
    | exp (r as Fin {man, exp = e}) =
        if compare (r, one) <> GREATER then
          add (one, mul (r, expm1SmallRatio r))
        else if IntInf.compare (e, IntInf.fromInt 30) = GREATER then
          PosInf
        else if compare (r, Fin {man = 700000000, exp = IntInf.fromInt 30}) = GREATER then
          PosInf
        else
          let
            (* r <= expCap <= 7e8, so 1 <= e <= 30. *)
            val ei = IntInf.toInt e
            val prod = IntInf.* (IntInf.fromInt man, invLn2Hi60)
            val shift = Int.- (90, ei)
            val k = IntInf.~>> (prod, Word.fromInt shift)
            val rem = IntInf.- (prod, IntInf.<< (k, Word.fromInt shift))
            val fMag =
              if IntInf.compare (rem, z0) = EQUAL then Zero
              else fromPosIntInfUp (rem, IntInf.fromInt (Int.~ shift))
            val t = mul (fMag, ln2Hi)
            val expT = add (one, mul (t, expm1SmallRatio t))
          in
            mul2Exp (expT, k)
          end

  fun expm1 Zero = Zero
    | expm1 PosInf = PosInf
    | expm1 r =
        if compare (r, one) <> GREATER then
          mul (r, expm1SmallRatio r)
        else
          exp r

  fun expNeg Zero = one
    | expNeg PosInf = Zero
    | expNeg (r as Fin {man, exp = e}) =
        if compare (r, one) <> GREATER then
          inv (expSmallLower r)
        else if IntInf.compare (e, IntInf.fromInt 30) = GREATER orelse
                compare (r, Fin {man = 700000000, exp = IntInf.fromInt 30}) = GREATER then
          from2Exp expNegFloor
        else
          let
            val ei = IntInf.toInt e
            val prod = IntInf.* (IntInf.fromInt man, invLn2Lo60)
            val shift = Int.- (90, ei)
            val k = IntInf.~>> (prod, Word.fromInt shift)
            val rem = IntInf.- (prod, IntInf.<< (k, Word.fromInt shift))
            val fMagLo =
              if IntInf.compare (rem, z0) = EQUAL then Zero
              else fromPosIntInfDown (rem, IntInf.fromInt (Int.~ shift))
            val tLo = mulLower (fMagLo, ln2Lo)
            val expTLo = expSmallLower tLo
            val expRLo = mul2Exp (expTLo, k)
          in
            inv expRLo
          end

  fun log1p Zero = Zero
    | log1p PosInf = PosInf
    | log1p r =
        if compare (r, one) <> GREATER then r
        else
          let
            val v = add (one, r)
          in
            case v of
              PosInf => PosInf
            | Zero => Zero
            | Fin {man = mv, exp = ev} =>
                (* v = (mv * 2^-29) * 2^(ev - 1) with 1 <= mv * 2^-29 < 2, ev >= 2. *)
                let
                  val k = IntInf.- (ev, z1)
                  val frac = if mv = minMan then Zero else normUp60 (Int.- (mv, minMan), z1)
                  val kTerm = mul (fromIntInf k, ln2Hi)
                in
                  add (kTerm, frac)
                end
          end

  fun geomSeries (c, n : int) : t =
    if Int.< (n, 0) then
      MathError.raiseError (MathError.Domain, "Mag.geomSeries", "index must be non-negative")
    else if compare (c, one) <> LESS then PosInf
    else if isZero c then (if n = 0 then one else Zero)
    else divide (pow (c, n), subLower (one, c))

  local
    fun padLeft (n, ch, s) =
      if Int.>= (String.size s, n) then s
      else
        let
          fun loop (k, acc) = if Int.<= (k, 0) then String.implode acc else loop (Int.- (k, 1), ch :: acc)
        in
          loop (Int.- (n, String.size s), []) ^ s
        end

    fun stripTrailingZeros s =
      let
        fun findLast i =
          if Int.<= (i, 0) then 1
          else if String.sub (s, i) = #"0" then findLast (Int.- (i, 1))
          else Int.+ (i, 1)
        val n = String.size s
      in
        if Int.<= (n, 1) then s
        else String.substring (s, 0, findLast (Int.- (n, 1)))
      end

    fun fmtSignedExp (e : IntInf.int) : string =
      if IntInf.compare (e, z0) = LESS then "-" ^ IntInf.toString (IntInf.abs e)
      else IntInf.toString e

    (* Format 4-digit mantissa with given base-10 exponent. *)
    fun formatDigits (d4 : int, decExp : IntInf.int) : string =
      let
        val raw = padLeft (4, #"0", Int.toString d4)
        val stripped = stripTrailingZeros raw
        val len = String.size stripped
      in
        if IntInf.compare (decExp, z0) <> LESS andalso
           IntInf.compare (decExp, IntInf.fromInt 4) = LESS then
          let
            val de = IntInf.toInt decExp
          in
            if Int.<= (len, Int.+ (de, 1)) then
              stripped ^ String.implode (List.tabulate (Int.- (Int.+ (de, 1), len), fn _ => #"0"))
            else
              String.substring (stripped, 0, Int.+ (de, 1)) ^ "." ^
              String.substring (stripped, Int.+ (de, 1), Int.- (len, Int.+ (de, 1)))
          end
        else if IntInf.compare (decExp, z0) = LESS andalso
                IntInf.compare (decExp, IntInf.fromInt ~4) <> LESS then
          let
            val zeros = Int.- (IntInf.toInt (IntInf.abs decExp), 1)
          in
            "0." ^ String.implode (List.tabulate (zeros, fn _ => #"0")) ^ stripped
          end
        else if len = 1 then
          stripped ^ "e" ^ fmtSignedExp decExp
        else
          String.substring (stripped, 0, 1) ^ "." ^
          String.substring (stripped, 1, Int.- (len, 1)) ^ "e" ^ fmtSignedExp decExp
      end
  in
    fun toString Zero = "0"
      | toString PosInf = "inf"
      | toString (r as Fin {man, exp}) =
          if IntInf.compare (IntInf.abs exp, IntInf.fromInt 900) = LESS then
            let
              val z10 = IntInf.fromInt 10
              val z1000 = IntInf.fromInt 1000
              val z10000 = IntInf.fromInt 10000
              val eVal = Int.- (IntInf.toInt exp, 30)
              val x = toReal r
              val e10 = Real.floor (Math.log10 x)
              val s10 = Int.- (3, e10)
              val mInf = IntInf.fromInt man
              val (num0, den0) =
                if Int.>= (eVal, 0) then (IntInf.<< (mInf, Word.fromInt eVal), z1)
                else (mInf, IntInf.<< (z1, Word.fromInt (Int.~ eVal)))
              val (num, den) =
                if Int.>= (s10, 0) then (IntInf.* (num0, IntInf.pow (z10, s10)), den0)
                else (num0, IntInf.* (den0, IntInf.pow (z10, Int.~ s10)))
              fun adjust (n, d, de) =
                let val (q, rem) = IntInf.quotRem (n, d)
                in
                  if IntInf.compare (q, z1000) = LESS then
                    adjust (IntInf.* (n, z10), d, Int.- (de, 1))
                  else if IntInf.compare (q, z10000) <> LESS then
                    adjust (n, IntInf.* (d, z10), Int.+ (de, 1))
                  else
                    (IntInf.toInt q, IntInf.compare (rem, z0) <> EQUAL, de)
                end
              val (qInt, hasRem, decE) = adjust (num, den, e10)
              val d0 = if hasRem then Int.+ (qInt, 1) else qInt
              val (d, decExp) =
                if Int.>= (d0, 10000) then (1000, IntInf.fromInt (Int.+ (decE, 1)))
                else (d0, IntInf.fromInt decE)
            in
              formatDigits (d, decExp)
            end
          else
            (* Huge exponent: directed 128-bit log10(2) upper bound without constructing 10^|exp|. *)
            let
              val eVal = IntInf.- (exp, IntInf.fromInt 30)
              val log10C =
                if IntInf.compare (eVal, z0) <> LESS then log10TwoHi128
                else log10TwoLo128
              val logMan = Math.log10 (Real.fromInt man)
              val prod = IntInf.* (eVal, log10C)
              val two128 = IntInf.<< (z1, 0w128)
              val (q, rem) = IntInf.divMod (prod, two128)
              val remHi = IntInf.+ (IntInf.~>> (rem, 0w78), z1)
              val frac = Real.fromLargeInt (IntInf.toLarge remHi) /
                         Real.fromLargeInt (IntInf.toLarge (IntInf.<< (z1, 0w50)))
              val totalFrac = logMan + frac + 1.0e~12
              val extra = Real.floor totalFrac
              val decExp = IntInf.+ (q, IntInf.fromInt extra)
              val mantFrac = totalFrac - Real.fromInt extra
              val d0 = Real.ceil (Math.pow (10.0, mantFrac + 3.0))
              val (d, decExp') =
                if Int.>= (d0, 10000) then (Int.quot (Int.+ (d0, 9), 10), IntInf.+ (decExp, z1))
                else if Int.< (d0, 1000) then (Int.* (d0, 10), IntInf.- (decExp, z1))
                else (d0, decExp)
            in
              formatDigits (d, decExp')
            end
  end
end
