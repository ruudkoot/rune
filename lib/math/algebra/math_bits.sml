(* Exact integer bit, radix-digit, shift, valuation, and integer-root
   operations over Rune's GMP-backed `IntInf.int`. *)

structure MathBits :> MATH_BITS =
struct
  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2
  val threeI : IntInf.int = IntInf.fromInt 3
  val fourI : IntInf.int = IntInf.fromInt 4
  val eightI : IntInf.int = IntInf.fromInt 8
  val mask30 : IntInf.int = IntInf.- (IntInf.<< (oneI, 0w30), oneI)

  fun digits (x : IntInf.int, base : IntInf.int) : IntInf.int list =
    if IntInf.< (base, twoI) then
      MathError.raiseError (MathError.Domain, "MathBits.digits", "base must be >= 2")
    else
      let
        val ax = IntInf.abs x
        fun go (y, acc) =
          if y = zeroI then acc
          else
            let
              val (q, r) = IntInf.quotRem (y, base)
            in
              go (q, r :: acc)
            end
      in
        if ax = zeroI then [] else go (ax, [])
      end

  fun fromDigits (ds : IntInf.int list, base : IntInf.int) : IntInf.int =
    if IntInf.< (base, twoI) then
      MathError.raiseError (MathError.Domain, "MathBits.fromDigits", "base must be >= 2")
    else
      List.foldl (fn (d, acc) => IntInf.+ (IntInf.* (acc, base), d)) zeroI ds

  fun binary (x : IntInf.int) : int list =
    List.map IntInf.toInt (digits (x, twoI))

  fun sumDigits (x : IntInf.int, base : IntInf.int) : IntInf.int =
    if IntInf.< (base, twoI) then
      MathError.raiseError (MathError.Domain, "MathBits.sumDigits", "base must be >= 2")
    else
      List.foldl IntInf.+ zeroI (digits (x, base))

  fun popcount30 (w0 : int) : int =
    let
      fun loop (w, acc) =
        if w = 0 then acc
        else
          let
            val lsb = Int.rem (w, 2)
          in
            loop (w div 2, acc + lsb)
          end
    in
      loop (w0, 0)
    end

  val popTbl : int vector = Vector.tabulate (256, popcount30)

  fun hammingWeight (x : IntInf.int) : int =
    let
      fun go (y, acc) =
        if y = zeroI then acc
        else
          let
            val chunk = IntInf.toInt (IntInf.andb (y, mask30))
            val b0 = Vector.sub (popTbl, chunk mod 256)
            val b1 = Vector.sub (popTbl, (chunk div 256) mod 256)
            val b2 = Vector.sub (popTbl, (chunk div 65536) mod 256)
            val b3 = Vector.sub (popTbl, chunk div 16777216)
          in
            go (IntInf.~>> (y, 0w30), acc + b0 + b1 + b2 + b3)
          end
    in
      go (IntInf.abs x, 0)
    end

  fun bitLength (x : IntInf.int) : int =
    let
      val ax = IntInf.abs x
      fun smallLen (0, acc) = acc
        | smallLen (w, acc) = smallLen (w div 2, acc + 1)
      fun go (y, acc) =
        if IntInf.<= (y, mask30) then acc + smallLen (IntInf.toInt y, 0)
        else go (IntInf.~>> (y, 0w30), acc + 30)
    in
      if ax = zeroI then 0 else go (ax, 0)
    end

  fun bitTest (x : IntInf.int, n : int) : bool =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathBits.bitTest", "bit index must be >= 0")
    else
      IntInf.andb (IntInf.~>> (x, Word.fromInt n), oneI) <> zeroI

  fun bitSet (x : IntInf.int, n : int) : IntInf.int =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathBits.bitSet", "bit index must be >= 0")
    else
      IntInf.orb (x, IntInf.<< (oneI, Word.fromInt n))

  fun bitClear (x : IntInf.int, n : int) : IntInf.int =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathBits.bitClear", "bit index must be >= 0")
    else
      IntInf.andb (x, IntInf.notb (IntInf.<< (oneI, Word.fromInt n)))

  fun bitFlip (x : IntInf.int, n : int) : IntInf.int =
    if n < 0 then
      MathError.raiseError (MathError.Domain, "MathBits.bitFlip", "bit index must be >= 0")
    else
      IntInf.xorb (x, IntInf.<< (oneI, Word.fromInt n))

  fun bitNeg (x : IntInf.int, nOpt : int option) : IntInf.int =
    case nOpt of
      NONE => IntInf.notb x
    | SOME n =>
        if n < 0 then
          MathError.raiseError (MathError.Domain, "MathBits.bitNeg", "bit width must be >= 0")
        else
          let
            val mask = IntInf.- (IntInf.<< (oneI, Word.fromInt n), oneI)
          in
            IntInf.andb (IntInf.notb x, mask)
          end

  fun bitNegImply (x : IntInf.int, y : IntInf.int) : IntInf.int =
    IntInf.andb (x, IntInf.notb y)

  fun shift (x : IntInf.int, n : int) : IntInf.int =
    if n >= 0 then IntInf.<< (x, Word.fromInt n)
    else if IntInf.>= (x, zeroI) then IntInf.~>> (x, Word.fromInt (~n))
    else IntInf.~ (IntInf.~>> (IntInf.~ x, Word.fromInt (~n)))

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, k, acc) =
        if k = 0 then acc
        else
          let
            val acc' = if k mod 2 = 1 then IntInf.* (acc, base) else acc
          in
            go (IntInf.* (base, base), k div 2, acc')
          end
    in
      go (b, e, oneI)
    end

  fun valuation (x : IntInf.int, p : IntInf.int) : (int * IntInf.int) option =
    if IntInf.<= (IntInf.abs p, oneI) then
      MathError.raiseError (MathError.Domain, "MathBits.valuation", "base |p| must be >= 2")
    else if x = zeroI then NONE
    else
      let
        fun strip (u, v) =
          let
            val (q, r) = IntInf.quotRem (u, p)
          in
            if r = zeroI then strip (q, v + 1) else (v, u)
          end
        (* Exponential squaring blocks for large valuations *)
        fun stripExp (u, pows) =
          case pows of
            [] => (0, u)
          | (k, pk) :: rest =>
              let
                val (q, r) = IntInf.quotRem (u, pk)
              in
                if r = zeroI then
                  let
                    val (vRest, uRest) = stripExp (q, pows)
                  in
                    (k + vRest, uRest)
                  end
                else
                  stripExp (u, rest)
              end
        fun buildPows (k, pk, acc) =
          if IntInf.> (IntInf.abs pk, IntInf.abs x) then acc
          else buildPows (k * 2, IntInf.* (pk, pk), (k, pk) :: acc)
      in
        if IntInf.rem (x, p) <> zeroI then SOME (0, x)
        else
          let
            val pows = buildPows (1, p, [])
            val (v, u) = stripExp (x, pows)
          in
            if IntInf.rem (u, p) = zeroI then
              let val (v2, u2) = strip (u, 0) in SOME (v + v2, u2) end
            else SOME (v, u)
          end
      end

  fun valuationRat (r : Rational.t, p : IntInf.int) : int option =
    if IntInf.<= (IntInf.abs p, oneI) then
      MathError.raiseError (MathError.Domain, "MathBits.valuationRat", "base |p| must be >= 2")
    else if Rational.isZero r then NONE
    else
      let
        val vn =
          case valuation (Rational.num r, p) of
            SOME (v, _) => v
          | NONE => 0
        val vd =
          case valuation (Rational.den r, p) of
            SOME (v, _) => v
          | NONE => 0
      in
        SOME (vn - vd)
      end

  fun logInt (x : IntInf.int, b : IntInf.int) : int * IntInf.int =
    if IntInf.< (x, oneI) orelse IntInf.< (b, twoI) then
      MathError.raiseError (MathError.Domain, "MathBits.logInt", "requires x >= 1 and b >= 2")
    else if IntInf.< (x, b) then (0, oneI)
    else
      let
        fun ascend (e, be, stack) =
          let
            val be2 = IntInf.* (be, be)
          in
            if IntInf.<= (be2, x) then ascend (e * 2, be2, (e, be) :: stack)
            else ((e, be), stack)
          end
        val ((e0, p0), stack) = ascend (1, b, [])
        fun descend (eAcc, pAcc, []) = (eAcc, pAcc)
          | descend (eAcc, pAcc, (ek, pk) :: rest) =
              let
                val pTry = IntInf.* (pAcc, pk)
              in
                if IntInf.<= (pTry, x) then descend (eAcc + ek, pTry, rest)
                else descend (eAcc, pAcc, rest)
              end
      in
        descend (e0, p0, stack)
      end

  fun sqrtInt (x : IntInf.int) : IntInf.int * IntInf.int =
    if IntInf.< (x, zeroI) then
      MathError.raiseError (MathError.Domain, "MathBits.sqrtInt", "negative argument")
    else if x = zeroI then (zeroI, zeroI)
    else if IntInf.< (x, fourI) then (oneI, IntInf.- (x, oneI))
    else
      let
        val bits = bitLength x
        val init = IntInf.<< (oneI, Word.fromInt ((bits + 1) div 2))
        fun newton g =
          let
            val gNext = IntInf.quot (IntInf.+ (g, IntInf.quot (x, g)), twoI)
          in
            if IntInf.>= (gNext, g) then g else newton gNext
          end
        val s = newton init
      in
        (s, IntInf.- (x, IntInf.* (s, s)))
      end

  fun sqrtnInt (x : IntInf.int, n : int) : IntInf.int =
    if IntInf.< (x, zeroI) orelse n < 1 then
      MathError.raiseError (MathError.Domain, "MathBits.sqrtnInt", "requires x >= 0 and n >= 1")
    else if n = 1 orelse x = zeroI then x
    else if n = 2 then #1 (sqrtInt x)
    else
      let
        val bits = bitLength x
      in
        if bits <= n then
          if IntInf.< (x, IntInf.<< (oneI, Word.fromInt n)) then oneI else twoI
        else
          let
            val nI = IntInf.fromInt n
            val nm1I = IntInf.fromInt (n - 1)
            val init = IntInf.<< (oneI, Word.fromInt ((bits + n - 1) div n))
            fun newton g =
              let
                val gPow = powInf (g, n - 1)
                val q = IntInf.quot (x, gPow)
                val gNext = IntInf.quot (IntInf.+ (IntInf.* (nm1I, g), q), nI)
              in
                if IntInf.>= (gNext, g) then g else newton gNext
              end
          in
            newton init
          end
      end

  fun isSquare (x : IntInf.int) : IntInf.int option =
    if IntInf.< (x, zeroI) then NONE
    else if x = zeroI then SOME zeroI
    else
      let
        val m64 = IntInf.toInt (IntInf.andb (x, IntInf.fromInt 63))
        (* Quadratic residues mod 64: 0,1,4,9,16,17,25,33,36,41,49,57 *)
        val ok64 =
          m64 = 0 orelse m64 = 1 orelse m64 = 4 orelse m64 = 9
          orelse m64 = 16 orelse m64 = 17 orelse m64 = 25 orelse m64 = 33
          orelse m64 = 36 orelse m64 = 41 orelse m64 = 49 orelse m64 = 57
      in
        if not ok64 then NONE
        else
          let
            val (s, r) = sqrtInt x
          in
            if r = zeroI then SOME s else NONE
          end
      end

  fun isPower (x : IntInf.int, kOpt : int option) : (int * IntInf.int) option =
    case kOpt of
      SOME k =>
        if k < 2 then
          MathError.raiseError (MathError.Domain, "MathBits.isPower", "exponent k must be >= 2")
        else if x = zeroI then SOME (k, zeroI)
        else if x = oneI then SOME (k, oneI)
        else if x = IntInf.fromInt (~1) then
          if k mod 2 = 1 then SOME (k, x) else NONE
        else if IntInf.< (x, zeroI) andalso k mod 2 = 0 then NONE
        else
          let
            val ax = IntInf.abs x
            val r = sqrtnInt (ax, k)
          in
            if powInf (r, k) = ax then
              SOME (k, if IntInf.< (x, zeroI) then IntInf.~ r else r)
            else NONE
          end
    | NONE =>
        if IntInf.<= (IntInf.abs x, oneI) then NONE
        else
          let
            val ax = IntInf.abs x
            val neg = IntInf.< (x, zeroI)
            val maxK = bitLength ax
            fun nextPrime p =
              let
                fun isP d =
                  if d * d > p then true
                  else if p mod d = 0 then false
                  else isP (d + 2)
              in
                if p = 2 then 3
                else
                  let
                    fun scan q = if isP q then q else scan (q + 2)
                  in
                    scan (p + 2)
                  end
              end
            fun extract (cur, p, kAcc) =
              if p > bitLength cur then (kAcc, cur)
              else if neg andalso p = 2 then extract (cur, 3, kAcc)
              else
                let
                  val r = sqrtnInt (cur, p)
                in
                  if powInf (r, p) = cur then extract (r, p, kAcc * p)
                  else extract (cur, nextPrime p, kAcc)
                end
            val (k, rootAbs) = extract (ax, 2, 1)
          in
            if k >= 2 andalso k <= maxK then
              SOME (k, if neg then IntInf.~ rootAbs else rootAbs)
            else NONE
          end

  fun isPolygonal (x : IntInf.int, s : IntInf.int) : IntInf.int option =
    if IntInf.< (s, threeI) then
      MathError.raiseError (MathError.Domain, "MathBits.isPolygonal", "polygon sides s must be >= 3")
    else if IntInf.< (x, zeroI) then NONE
    else if x = zeroI then SOME zeroI
    else
      let
        val sm4 = IntInf.- (s, fourI)
        val sm2 = IntInf.- (s, twoI)
        val disc = IntInf.+ (IntInf.* (sm4, sm4), IntInf.* (IntInf.* (eightI, sm2), x))
      in
        case isSquare disc of
          NONE => NONE
        | SOME d =>
            let
              val num = IntInf.+ (d, sm4)
              val den = IntInf.* (twoI, sm2)
              val (q, r) = IntInf.quotRem (num, den)
            in
              if r = zeroI andalso IntInf.>= (q, zeroI) then SOME q else NONE
            end
      end
end
