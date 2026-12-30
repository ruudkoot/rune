(* Exact arbitrary-precision rational numbers over IntInf.int.
   Every value (n, d) satisfies d > 0, gcd (|n|, d) = 1, and n = 0 => d = 1. *)

(* Implements: RATIONAL *)
structure Rational :> RATIONAL =
struct
  type t = IntInf.int * IntInf.int

  exception DivByZero

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val z2 : IntInf.int = IntInf.fromInt 2
  val zm1 : IntInf.int = IntInf.fromInt ~1
  val z10e9 : IntInf.int = IntInf.fromInt 1000000000

  val zero : t = (z0, z1)
  val one : t = (z1, z1)

  fun gcdPos (a : IntInf.int, b : IntInf.int) : IntInf.int =
    if IntInf.compare (b, z0) = EQUAL then a
    else gcdPos (b, IntInf.rem (a, b))

  fun gcd (a : IntInf.int, b : IntInf.int) : IntInf.int =
    gcdPos (IntInf.abs a, IntInf.abs b)

  fun lcm (a : IntInf.int, b : IntInf.int) : IntInf.int =
    let
      val aa = IntInf.abs a
      val bb = IntInf.abs b
    in
      if IntInf.compare (aa, z0) = EQUAL orelse IntInf.compare (bb, z0) = EQUAL then z0
      else IntInf.* (IntInf.quot (aa, gcdPos (aa, bb)), bb)
    end

  fun fromInt (n : int) : t = (IntInf.fromInt n, z1)

  fun fromIntInf (n : IntInf.int) : t = (n, z1)

  fun make (p : IntInf.int, q : IntInf.int) : t =
    case IntInf.compare (q, z0) of
      EQUAL => raise DivByZero
    | LESS => make (IntInf.~ p, IntInf.~ q)
    | GREATER =>
        if IntInf.compare (p, z0) = EQUAL then zero
        else if IntInf.compare (q, z1) = EQUAL then (p, z1)
        else
          let
            val g = gcdPos (IntInf.abs p, q)
          in
            if IntInf.compare (g, z1) = EQUAL then (p, q)
            else (IntInf.quot (p, g), IntInf.quot (q, g))
          end

  fun num ((n, _) : t) : IntInf.int = n
  fun den ((_, d) : t) : IntInf.int = d
  fun isInt ((_, d) : t) : bool = IntInf.compare (d, z1) = EQUAL
  fun isZero ((n, _) : t) : bool = IntInf.compare (n, z0) = EQUAL
  fun sign ((n, _) : t) : int = IntInf.sign n

  (* Knuth TAOCP 4.5.1 cross-GCD addition: avoids reducing against the full
     product denominator d1 * d2. *)
  fun add ((n1, d1) : t, (n2, d2) : t) : t =
    if IntInf.compare (n1, z0) = EQUAL then (n2, d2)
    else if IntInf.compare (n2, z0) = EQUAL then (n1, d1)
    else if IntInf.compare (d1, z1) = EQUAL andalso IntInf.compare (d2, z1) = EQUAL then
      (IntInf.+ (n1, n2), z1)
    else if IntInf.compare (d1, z1) = EQUAL then
      (IntInf.+ (IntInf.* (n1, d2), n2), d2)
    else if IntInf.compare (d2, z1) = EQUAL then
      (IntInf.+ (n1, IntInf.* (n2, d1)), d1)
    else if IntInf.compare (d1, d2) = EQUAL then
      make (IntInf.+ (n1, n2), d1)
    else
      let
        val g = gcdPos (d1, d2)
      in
        if IntInf.compare (g, z1) = EQUAL then
          let
            val n = IntInf.+ (IntInf.* (n1, d2), IntInf.* (n2, d1))
          in
            if IntInf.compare (n, z0) = EQUAL then zero
            else (n, IntInf.* (d1, d2))
          end
        else
          let
            val d1' = IntInf.quot (d1, g)
            val d2' = IntInf.quot (d2, g)
            val n = IntInf.+ (IntInf.* (n1, d2'), IntInf.* (n2, d1'))
          in
            if IntInf.compare (n, z0) = EQUAL then zero
            else
              let
                val g2 = gcdPos (IntInf.abs n, g)
                val num' = if IntInf.compare (g2, z1) = EQUAL then n else IntInf.quot (n, g2)
                val g' = if IntInf.compare (g2, z1) = EQUAL then g else IntInf.quot (g, g2)
              in
                (num', IntInf.* (IntInf.* (d1', d2'), g'))
              end
          end
      end

  fun neg ((n, d) : t) : t = (IntInf.~ n, d)

  fun sub (a : t, b : t) : t = add (a, neg b)

  fun mul ((n1, d1) : t, (n2, d2) : t) : t =
    if IntInf.compare (n1, z0) = EQUAL orelse IntInf.compare (n2, z0) = EQUAL then zero
    else if IntInf.compare (d1, z1) = EQUAL andalso IntInf.compare (d2, z1) = EQUAL then
      (IntInf.* (n1, n2), z1)
    else if IntInf.compare (d1, z1) = EQUAL then
      let val g1 = gcdPos (IntInf.abs n1, d2)
      in
        if IntInf.compare (g1, z1) = EQUAL then (IntInf.* (n1, n2), d2)
        else (IntInf.* (IntInf.quot (n1, g1), n2), IntInf.quot (d2, g1))
      end
    else if IntInf.compare (d2, z1) = EQUAL then
      let val g2 = gcdPos (IntInf.abs n2, d1)
      in
        if IntInf.compare (g2, z1) = EQUAL then (IntInf.* (n1, n2), d1)
        else (IntInf.* (n1, IntInf.quot (n2, g2)), IntInf.quot (d1, g2))
      end
    else
      let
        val g1 = gcdPos (IntInf.abs n1, d2)
        val g2 = gcdPos (IntInf.abs n2, d1)
        val n1' = if IntInf.compare (g1, z1) = EQUAL then n1 else IntInf.quot (n1, g1)
        val d2' = if IntInf.compare (g1, z1) = EQUAL then d2 else IntInf.quot (d2, g1)
        val n2' = if IntInf.compare (g2, z1) = EQUAL then n2 else IntInf.quot (n2, g2)
        val d1' = if IntInf.compare (g2, z1) = EQUAL then d1 else IntInf.quot (d1, g2)
      in
        (IntInf.* (n1', n2'), IntInf.* (d1', d2'))
      end

  fun inv ((n, d) : t) : t =
    case IntInf.compare (n, z0) of
      EQUAL => raise DivByZero
    | LESS => (IntInf.~ d, IntInf.~ n)
    | GREATER => (d, n)

  fun divide (a : t, b : t) : t = mul (a, inv b)

  fun abs ((n, d) : t) : t = (IntInf.abs n, d)

  fun powPos (x : IntInf.int, e : int) : IntInf.int =
    if IntInf.compare (x, z1) = EQUAL then z1
    else if IntInf.compare (x, zm1) = EQUAL then
      if Int.rem (e, 2) = 0 then z1 else zm1
    else IntInf.pow (x, e)

  fun powNegMag (x : IntInf.int, e : int) : IntInf.int =
    if IntInf.compare (x, z1) = EQUAL then z1
    else if IntInf.compare (x, zm1) = EQUAL then
      if Int.rem (e, 2) = 0 then z1 else zm1
    else
      (* Handle e = Int.minInt without overflowing Int.~ e *)
      let val posE = Int.~ (Int.+ (e, 1))
      in IntInf.* (IntInf.pow (x, posE), x) end

  fun pow ((n, d) : t, e : int) : t =
    if e = 0 then one
    else if IntInf.compare (n, z0) = EQUAL then
      if e > 0 then zero else raise DivByZero
    else if e = 1 then (n, d)
    else if e > 0 then
      (powPos (n, e), powPos (d, e))
    else
      let val (n', d') = inv (n, d)
      in
        if e = ~1 then (n', d')
        else (powNegMag (n', e), powNegMag (d', e))
      end

  val op + = add
  val op - = sub
  val op * = mul
  val op / = divide
  val ~ = neg

  fun compare ((n1, d1) : t, (n2, d2) : t) : order =
    let
      val s1 = IntInf.sign n1
      val s2 = IntInf.sign n2
    in
      if s1 < s2 then LESS
      else if s1 > s2 then GREATER
      else if s1 = 0 then EQUAL
      else if IntInf.compare (d1, d2) = EQUAL then IntInf.compare (n1, n2)
      else IntInf.compare (IntInf.* (n1, d2), IntInf.* (n2, d1))
    end

  fun lt (a, b) = compare (a, b) = LESS
  fun le (a, b) = compare (a, b) <> GREATER
  fun gt (a, b) = compare (a, b) = GREATER
  fun ge (a, b) = compare (a, b) <> LESS

  val op < = lt
  val op <= = le
  val op > = gt
  val op >= = ge

  fun min (a, b) = if le (a, b) then a else b
  fun max (a, b) = if ge (a, b) then a else b

  fun floor ((n, d) : t) : IntInf.int =
    if IntInf.compare (d, z1) = EQUAL then n else IntInf.div (n, d)

  fun ceil ((n, d) : t) : IntInf.int =
    if IntInf.compare (d, z1) = EQUAL then n else IntInf.~ (IntInf.div (IntInf.~ n, d))

  fun trunc ((n, d) : t) : IntInf.int =
    if IntInf.compare (d, z1) = EQUAL then n else IntInf.quot (n, d)

  (* Round to nearest integer, breaking exact half-integer ties to even. *)
  fun round ((n, d) : t) : IntInf.int =
    if IntInf.compare (d, z1) = EQUAL then n
    else
      let
        val (q, r) = IntInf.divMod (n, d)
        val r2 = IntInf.+ (r, r)
      in
        case IntInf.compare (r2, d) of
          LESS => q
        | GREATER => IntInf.+ (q, z1)
        | EQUAL =>
            if IntInf.compare (IntInf.andb (q, z1), z0) = EQUAL then q
            else IntInf.+ (q, z1)
      end

  (* Correctly-rounded IEEE-754 binary64 conversion via exact bit-length
     scaling and single round-to-nearest-even division. *)
  fun toRealPos (a : IntInf.int, b : IntInf.int) : real =
    let
      val ka = IntInf.log2 a
      val kb = IntInf.log2 b
      val e0 = Int.- (ka, kb)
    in
      if Int.> (e0, 1024) then Real.posInf
      else if Int.< (e0, ~1075) then 0.0
      else
        let
          val e =
            if Int.>= (e0, 0) then
              if IntInf.compare (a, IntInf.<< (b, Word.fromInt e0)) = LESS then Int.- (e0, 1) else e0
            else
              if IntInf.compare (IntInf.<< (a, Word.fromInt (Int.~ e0)), b) = LESS then Int.- (e0, 1) else e0
        in
          if Int.> (e, 1023) then Real.posInf
          else if Int.< (e, ~1075) then 0.0
          else
            let
              (* Normal binary64 has 53 bits (LSB at 2^(e-52)); subnormals have LSB at 2^(-1074). *)
              val shift = if Int.>= (e, ~1022) then Int.- (52, e) else 1074
              val (q, r, denom) =
                if Int.>= (shift, 0) then
                  let val (q, r) = IntInf.divMod (IntInf.<< (a, Word.fromInt shift), b)
                  in (q, r, b) end
                else
                  let
                    val b' = IntInf.<< (b, Word.fromInt (Int.~ shift))
                    val (q, r) = IntInf.divMod (a, b')
                  in (q, r, b') end
              val r2 = IntInf.+ (r, r)
              val m =
                case IntInf.compare (r2, denom) of
                  LESS => q
                | GREATER => IntInf.+ (q, z1)
                | EQUAL =>
                    if IntInf.compare (IntInf.andb (q, z1), z0) = EQUAL then q
                    else IntInf.+ (q, z1)
            in
              Real.fromManExp {man = Real.fromLargeInt m, exp = Int.~ shift}
            end
        end
    end

  fun toReal ((n, d) : t) : real =
    case IntInf.compare (n, z0) of
      EQUAL => 0.0
    | GREATER => toRealPos (n, d)
    | LESS => Real.~ (toRealPos (IntInf.~ n, d))

  (* Correctly-rounded IEEE-754 binary32 conversion via exact bit-length
     scaling and single round-to-nearest-even division (no double-rounding). *)
  fun toReal32Pos (a : IntInf.int, b : IntInf.int) : Real32.real =
    let
      val ka = IntInf.log2 a
      val kb = IntInf.log2 b
      val e0 = Int.- (ka, kb)
    in
      if Int.> (e0, 128) then Real32.posInf
      else if Int.< (e0, ~150) then Real32.fromInt 0
      else
        let
          val e =
            if Int.>= (e0, 0) then
              if IntInf.compare (a, IntInf.<< (b, Word.fromInt e0)) = LESS then Int.- (e0, 1) else e0
            else
              if IntInf.compare (IntInf.<< (a, Word.fromInt (Int.~ e0)), b) = LESS then Int.- (e0, 1) else e0
        in
          if Int.> (e, 127) then Real32.posInf
          else if Int.< (e, ~150) then Real32.fromInt 0
          else
            let
              (* Normal binary32 has 24 bits (LSB at 2^(e-23)); subnormals have LSB at 2^(-149). *)
              val shift = if Int.>= (e, ~126) then Int.- (23, e) else 149
              val (q, r, denom) =
                if Int.>= (shift, 0) then
                  let val (q, r) = IntInf.divMod (IntInf.<< (a, Word.fromInt shift), b)
                  in (q, r, b) end
                else
                  let
                    val b' = IntInf.<< (b, Word.fromInt (Int.~ shift))
                    val (q, r) = IntInf.divMod (a, b')
                  in (q, r, b') end
              val r2 = IntInf.+ (r, r)
              val m =
                case IntInf.compare (r2, denom) of
                  LESS => q
                | GREATER => IntInf.+ (q, z1)
                | EQUAL =>
                    if IntInf.compare (IntInf.andb (q, z1), z0) = EQUAL then q
                    else IntInf.+ (q, z1)
              val d = Real.fromManExp {man = Real.fromLargeInt m, exp = Int.~ shift}
            in
              Real32.fromLarge IEEEReal.TO_NEAREST (Real.toLarge d)
            end
        end
    end

  fun toReal32 ((n, d) : t) : Real32.real =
    case IntInf.compare (n, z0) of
      EQUAL => Real32.fromInt 0
    | GREATER => toReal32Pos (n, d)
    | LESS => Real32.~ (toReal32Pos (IntInf.~ n, d))

  (* Exact IEEE-754 binary64 decomposition via Real.toManExp. *)
  fun fromRealExact (x : real) : t option =
    if not (Real.isFinite x) then NONE
    else if Real.== (x, 0.0) then SOME zero
    else
      let
        val isNeg = Real.< (x, 0.0)
        val ax = Real.abs x
        val {man, exp} = Real.toManExp ax
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m0 = Real.toLargeInt IEEEReal.TO_ZERO scaled
        val e0 = Int.- (exp, 53)
        fun stripZeros (m, e) =
          if Int.< (e, 0) andalso IntInf.compare (IntInf.andb (m, z1), z0) = EQUAL then
            stripZeros (IntInf.~>> (m, 0w1), Int.+ (e, 1))
          else (m, e)
        val (p, q) =
          if Int.>= (e0, 0) then
            (IntInf.<< (m0, Word.fromInt e0), z1)
          else
            let val (m, e) = stripZeros (m0, e0)
            in (m, IntInf.<< (z1, Word.fromInt (Int.~ e))) end
      in
        SOME (if isNeg then (IntInf.~ p, q) else (p, q))
      end

  (* Simplest rational p/q in [lo, hi] for 0 < lo <= hi via iterative
     continued-fraction convergents (O(1) stack, no intermediate GCDs;
     canonicality is guaranteed by the convergent determinant |p1*q0 - p0*q1| = 1). *)
  fun simplestPos ((nL0, dL0) : t, (nH0, dH0) : t) : t =
    let
      fun loop (nL, dL, nH, dH, p0, p1, q0, q1) =
        let
          val (ql, rl) = IntInf.divMod (nL, dL)
          val (qh, rh) = IntInf.divMod (nH, dH)
        in
          if IntInf.sign rl = 0 then
            (IntInf.+ (IntInf.* (ql, p1), p0), IntInf.+ (IntInf.* (ql, q1), q0))
          else if IntInf.compare (ql, qh) = LESS then
            let val a = IntInf.+ (ql, z1)
            in (IntInf.+ (IntInf.* (a, p1), p0), IntInf.+ (IntInf.* (a, q1), q0)) end
          else
            let
              val p2 = IntInf.+ (IntInf.* (ql, p1), p0)
              val q2 = IntInf.+ (IntInf.* (ql, q1), q0)
            in
              loop (dH, rh, dL, rl, p1, p2, q1, q2)
            end
        end
    in
      loop (nL0, dL0, nH0, dH0, z0, z1, z1, z0)
    end

  fun rationalizeExact (x : t, eps : t) : t option =
    if lt (eps, zero) then NONE
    else if isZero eps then SOME x
    else
      let
        val lo = sub (x, eps)
        val hi = add (x, eps)
      in
        if le (lo, zero) andalso le (zero, hi) then SOME zero
        else if lt (hi, zero) then SOME (neg (simplestPos (neg hi, neg lo)))
        else SOME (simplestPos (lo, hi))
      end

  fun rationalize (x : real, eps : real) : t option =
    if not (Real.isFinite x) orelse not (Real.isFinite eps) orelse Real.< (eps, 0.0) then
      NONE
    else
      case (fromRealExact x, fromRealExact eps) of
        (SOME rx, SOME re) => rationalizeExact (rx, re)
      | _ => NONE

  fun intToAscii (i : IntInf.int) : string =
    if Int.< (IntInf.sign i, 0) then "-" ^ IntInf.toString (IntInf.~ i)
    else IntInf.toString i

  fun toString ((n, d) : t) : string =
    if IntInf.compare (d, z1) = EQUAL then intToAscii n
    else intToAscii n ^ "/" ^ IntInf.toString d

  fun fromString (s : string) : t option =
    let
      val len = String.size s
      fun isWs c = c = #" " orelse c = #"\t" orelse c = #"\n" orelse c = #"\r"
      fun skipWs i =
        if Int.< (i, len) andalso isWs (String.sub (s, i)) then skipWs (Int.+ (i, 1))
        else i
      fun parseSign i =
        if Int.< (i, len) then
          let val c = String.sub (s, i)
          in
            if c = #"-" orelse c = #"~" then (true, Int.+ (i, 1))
            else if c = #"+" then (false, Int.+ (i, 1))
            else (false, i)
          end
        else (false, i)
      fun scanDigits i =
        if Int.< (i, len) andalso Char.isDigit (String.sub (s, i)) then
          scanDigits (Int.+ (i, 1))
        else i
      fun scanIntSpan i =
        let
          val (isNeg, i1) = parseSign i
          val i2 = scanDigits i1
        in
          if i2 = i1 then NONE else SOME (isNeg, i1, i2)
        end
      fun skipZeros (i, stop) =
        if Int.< (i, stop) andalso String.sub (s, i) = #"0" then
          skipZeros (Int.+ (i, 1), stop)
        else i
      fun parseSmall (i, stop, acc) =
        if Int.>= (i, stop) then acc
        else
          let val d = Int.- (Char.ord (String.sub (s, i)), Char.ord #"0")
          in parseSmall (Int.+ (i, 1), stop, Int.+ (Int.* (acc, 10), d)) end
      fun pairUp (xs, base, acc) =
        case xs of
          [] => List.rev acc
        | [x] => List.rev (x :: acc)
        | x0 :: x1 :: rest =>
            pairUp (rest, base, IntInf.+ (IntInf.* (x1, base), x0) :: acc)
      fun merge ([], _) = z0
        | merge ([x], _) = x
        | merge (xs, base) =
            let val next = pairUp (xs, base, [])
            in
              case next of
                [x] => x
              | _ => merge (next, IntInf.* (base, base))
            end
      fun parseMag (start, stop) =
        let
          val i0 = skipZeros (start, stop)
          val digits = Int.- (stop, i0)
        in
          if digits = 0 then z0
          else if Int.<= (digits, 9) then IntInf.fromInt (parseSmall (i0, stop, 0))
          else
            let
              fun buildChunks (pos, acc) =
                if Int.<= (pos, i0) then List.rev acc
                else
                  let
                    val lo = if Int.> (Int.- (pos, i0), 9) then Int.- (pos, 9) else i0
                    val chunk = IntInf.fromInt (parseSmall (lo, pos, 0))
                  in
                    buildChunks (lo, chunk :: acc)
                  end
            in
              merge (buildChunks (stop, []), z10e9)
            end
        end
      fun parseSigned (isNeg, start, stop) =
        let val mag = parseMag (start, stop)
        in if isNeg then IntInf.~ mag else mag end
      val i0 = skipWs 0
    in
      case scanIntSpan i0 of
        NONE => NONE
      | SOME (pNeg, pStart, pEnd) =>
          let val i1 = skipWs pEnd
          in
            if i1 = len then SOME (parseSigned (pNeg, pStart, pEnd), z1)
            else
              let val sep = String.sub (s, i1)
              in
                if sep = #"/" orelse sep = #"r" then
                  let val i2 = skipWs (Int.+ (i1, 1))
                  in
                    case scanIntSpan i2 of
                      NONE => NONE
                    | SOME (qNeg, qStart, qEnd) =>
                        if skipWs qEnd = len andalso Int.< (skipZeros (qStart, qEnd), qEnd) then
                          SOME (make (parseSigned (pNeg, pStart, pEnd),
                                      parseSigned (qNeg, qStart, qEnd)))
                        else NONE
                  end
                else NONE
              end
          end
    end
end
