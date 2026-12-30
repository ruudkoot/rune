(* Internal utilities for lib/json: deterministic balanced string map, exact
   arbitrary-precision decimal number normalization and comparison, RFC 8785
   JCS UTF-16 code-unit key ordering, exact ECMAScript binary64 shortest-decimal
   formatting (Burger-Dybvig Dragon4), RFC 8259 string escaping, and atomic
   file persistence.

   Uses CharBuf and ListSort from lib/collections (no OrdMap/IntTable so flat
   builder/REPL builds stay collision-free). *)
structure JsonUtil =
struct
  (* ---- Self-contained deterministic AVL map over string keys ---- *)

  structure StrMap =
  struct
    datatype 'a t =
        Empty
      | Node of int * 'a t * string * 'a * 'a t

    val empty : 'a t = Empty

    fun height Empty = 0
      | height (Node (h, _, _, _, _)) = h

    fun mk (l, k, v, r) =
      let val hl = height l
          val hr = height r
      in Node ((if hl >= hr then hl else hr) + 1, l, k, v, r) end

    fun balance (l, k, v, r) =
      let val hl = height l
          val hr = height r
      in
        if hl > hr + 1 then
          (case l of
             Node (_, ll, lk, lv, lr) =>
               if height ll >= height lr then
                 mk (ll, lk, lv, mk (lr, k, v, r))
               else
                 (case lr of
                    Node (_, lrl, lrk, lrv, lrr) =>
                      mk (mk (ll, lk, lv, lrl), lrk, lrv, mk (lrr, k, v, r))
                  | Empty => mk (l, k, v, r))
           | Empty => mk (l, k, v, r))
        else if hr > hl + 1 then
          (case r of
             Node (_, rl, rk, rv, rr) =>
               if height rr >= height rl then
                 mk (mk (l, k, v, rl), rk, rv, rr)
               else
                 (case rl of
                    Node (_, rll, rlk, rlv, rlr) =>
                      mk (mk (l, k, v, rll), rlk, rlv, mk (rlr, rk, rv, rr))
                  | Empty => mk (l, k, v, r))
           | Empty => mk (l, k, v, r))
        else mk (l, k, v, r)
      end

    fun find (Empty, _) = NONE
      | find (Node (_, l, k, v, r), key) =
          case String.compare (key, k) of
            LESS => find (l, key)
          | GREATER => find (r, key)
          | EQUAL => SOME v

    fun insert (Empty, key, v) = Node (1, Empty, key, v, Empty)
      | insert (Node (_, l, k, v0, r), key, v) =
          case String.compare (key, k) of
            LESS => balance (insert (l, key, v), k, v0, r)
          | GREATER => balance (l, k, v0, insert (r, key, v))
          | EQUAL => mk (l, k, v, r)

    fun extractMin (Node (_, Empty, k, v, r)) = (k, v, r)
      | extractMin (Node (_, l, k, v, r)) =
          let val (mk0, mv0, l') = extractMin l
          in (mk0, mv0, balance (l', k, v, r)) end
      | extractMin Empty = raise Fail "JsonUtil.StrMap.extractMin"

    fun delete (Empty, _) = Empty
      | delete (Node (_, l, k, v, r), key) =
          case String.compare (key, k) of
            LESS => balance (delete (l, key), k, v, r)
          | GREATER => balance (l, k, v, delete (r, key))
          | EQUAL =>
              (case (l, r) of
                 (Empty, _) => r
               | (_, Empty) => l
               | _ =>
                   let val (rk, rv, r') = extractMin r
                   in balance (l, rk, rv, r') end)

    fun foldl (f : string * 'a * 'b -> 'b) (acc : 'b) (m : 'a t) : 'b =
      case m of
        Empty => acc
      | Node (_, l, k, v, r) =>
          let
            val acc1 = foldl f acc l
            val acc2 = f (k, v, acc1)
          in
            foldl f acc2 r
          end
  end

  (* ---- RFC 8259 number grammar validation ---- *)

  fun rfcNumberEnd (s : string, i : int) : int =
    let
      val n = size s
      fun at j = if j < n then String.sub (s, j) else #"\000"
      fun digits j = if Ascii.isDigit (at j) then digits (j + 1) else j
      val i1 = if at i = #"-" then i + 1 else i
      val i2 =
        if at i1 = #"0" then i1 + 1
        else if Ascii.isDigit (at i1) then digits i1
        else ~1
      val i3 =
        if i2 < 0 then ~1
        else if at i2 = #"." then
          if Ascii.isDigit (at (i2 + 1)) then digits (i2 + 1) else ~1
        else i2
    in
      if i3 < 0 then ~1
      else if at i3 = #"e" orelse at i3 = #"E" then
        let val j = if at (i3 + 1) = #"+" orelse at (i3 + 1) = #"-" then i3 + 2 else i3 + 1
        in if Ascii.isDigit (at j) then digits j else ~1 end
      else i3
    end

  fun isValidRfcNumber (s : string) : bool =
    size s > 0 andalso rfcNumberEnd (s, 0) = size s

  (* ---- Exact arbitrary-precision decimal normalization & ordering ---- *)

  (* Normalized decimal:
     Zero is always (false, "0", 0).
     Non-zero is (neg, digits, exp10) where `digits` has no leading or trailing
     zeros and represents 0.<digits> * 10^exp10? No, cleaner:
     digits[0] <> #"0", last(digits) <> #"0", and value is
     (if neg then -1 else 1) * (digits[0] . digits[1..]) * 10^exp10.
     Then for two positive non-zero numbers (d1, e1) and (d2, e2):
     first compare IntInf.compare (e1, e2), then String.compare (d1, d2)!!
     Verify: 1.5e2 ("15", 2) vs 1.52e2 ("152", 2): String.compare("15","152") = LESS!
     1.5e2 ("15", 2) vs 2e1 ("2", 1): exp 2 > 1 -> GREATER!
     9.9e0 ("99", 0) vs 1e1 ("1", 1): exp 0 < 1 -> LESS! *)
  datatype norm_num =
      NZero
    | NFinite of bool * string * IntInf.int
    | NPosInf
    | NNegInf
    | NNaN

  fun parseHexIntInf (s : string, startIdx : int) : IntInf.int option =
    let
      val n = size s
      fun go (i, acc) =
        if i >= n then SOME acc
        else
          case Ascii.hexVal (String.sub (s, i)) of
            SOME d => go (i + 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 16), IntInf.fromInt d))
          | NONE => NONE
    in
      if startIdx >= n then NONE else go (startIdx, IntInf.fromInt 0)
    end

  fun normalizeNumber (raw : string) : norm_num option =
    let
      val n = size raw
    in
      if n = 0 then NONE
      else
        let
          val (neg, i0) =
            case String.sub (raw, 0) of
              #"-" => (true, 1)
            | #"+" => (false, 1)
            | _ => (false, 0)
          val rest = String.extract (raw, i0, NONE)
        in
          if rest = "NaN" then SOME NNaN
          else if rest = "Infinity" then SOME (if neg then NNegInf else NPosInf)
          else if size rest >= 3 andalso String.sub (rest, 0) = #"0"
                  andalso (String.sub (rest, 1) = #"x" orelse String.sub (rest, 1) = #"X") then
            (case parseHexIntInf (rest, 2) of
               NONE => NONE
             | SOME v =>
                 if IntInf.compare (v, IntInf.fromInt 0) = EQUAL then SOME NZero
                 else
                   let
                     val ds = IntInf.toString v
                     fun stripTrail j =
                       if j > 0 andalso String.sub (ds, j) = #"0" then stripTrail (j - 1)
                       else String.substring (ds, 0, j + 1)
                     val sigDigits = stripTrail (size ds - 1)
                   in
                     SOME (NFinite (neg, sigDigits, IntInf.fromInt (size ds - 1)))
                   end)
          else
            let
              (* Parse optional integer digits, optional . frac digits, optional e[+-]exp *)
              fun scanDigits i =
                if i < n andalso Ascii.isDigit (String.sub (raw, i)) then scanDigits (i + 1) else i
              val intEnd = scanDigits i0
              val intLen = intEnd - i0
              val (fracStart, fracEnd) =
                if intEnd < n andalso String.sub (raw, intEnd) = #"." then
                  (intEnd + 1, scanDigits (intEnd + 1))
                else (intEnd, intEnd)
              val fracLen = fracEnd - fracStart
            in
              if (intLen = 0 andalso fracLen = 0)
                 orelse (intLen > 1 andalso String.sub (raw, i0) = #"0")
              then NONE
              else
                let
                  val (expVal, expEnd) =
                    if fracEnd < n andalso (String.sub (raw, fracEnd) = #"e" orelse String.sub (raw, fracEnd) = #"E") then
                      let
                        val (eNeg, j0) =
                          if fracEnd + 1 < n andalso String.sub (raw, fracEnd + 1) = #"-" then (true, fracEnd + 2)
                          else if fracEnd + 1 < n andalso String.sub (raw, fracEnd + 1) = #"+" then (false, fracEnd + 2)
                          else (false, fracEnd + 1)
                        val j1 = scanDigits j0
                      in
                        if j1 = j0 then (NONE, j1)
                        else
                          let
                            val mag = valOf (IntInf.fromString (String.substring (raw, j0, j1 - j0)))
                            val e = if eNeg then IntInf.~ mag else mag
                          in
                            (SOME e, j1)
                          end
                      end
                    else (SOME (IntInf.fromInt 0), fracEnd)
                in
                  case expVal of
                    NONE => NONE
                  | SOME e0 =>
                      if expEnd <> n then NONE
                      else
                        let
                          val buf = CharBuf.new (intLen + fracLen)
                          fun copyRange (a, b) =
                            if a >= b then ()
                            else (CharBuf.pushChar (buf, String.sub (raw, a)); copyRange (a + 1, b))
                          val () = copyRange (i0, intEnd)
                          val () = copyRange (fracStart, fracEnd)
                          val all = CharBuf.toString buf
                          val total = size all
                          fun firstNonZero i =
                            if i >= total then total
                            else if String.sub (all, i) = #"0" then firstNonZero (i + 1)
                            else i
                          val nz = firstNonZero 0
                        in
                          if nz >= total then SOME NZero
                          else
                            let
                              fun lastNonZero j =
                                if j <= nz then nz
                                else if String.sub (all, j) = #"0" then lastNonZero (j - 1)
                                else j
                              val lz = lastNonZero (total - 1)
                              val sigDigits = String.substring (all, nz, lz - nz + 1)
                              (* Position of first non-zero digit relative to decimal point:
                                 intLen - 1 - nz + e0 *)
                              val exp10 = IntInf.+ (e0, IntInf.fromInt (intLen - 1 - nz))
                            in
                              SOME (NFinite (neg, sigDigits, exp10))
                            end
                        end
                end
            end
        end
    end

  fun compareNorm (a : norm_num, b : norm_num) : order =
    case (a, b) of
      (NNaN, NNaN) => EQUAL
    | (NNaN, _) => GREATER
    | (_, NNaN) => LESS
    | (NNegInf, NNegInf) => EQUAL
    | (NNegInf, _) => LESS
    | (_, NNegInf) => GREATER
    | (NPosInf, NPosInf) => EQUAL
    | (NPosInf, _) => GREATER
    | (_, NPosInf) => LESS
    | (NZero, NZero) => EQUAL
    | (NZero, NFinite (neg, _, _)) => if neg then GREATER else LESS
    | (NFinite (neg, _, _), NZero) => if neg then LESS else GREATER
    | (NFinite (n1, d1, e1), NFinite (n2, d2, e2)) =>
        if n1 <> n2 then (if n1 then LESS else GREATER)
        else
          let
            val magOrd =
              case IntInf.compare (e1, e2) of
                EQUAL => String.compare (d1, d2)
              | ord => ord
          in
            if n1 then
              (case magOrd of LESS => GREATER | GREATER => LESS | EQUAL => EQUAL)
            else magOrd
          end

  fun compareNumber (a : string, b : string) : order =
    case (normalizeNumber a, normalizeNumber b) of
      (SOME na, SOME nb) => compareNorm (na, nb)
    | (SOME _, NONE) => LESS
    | (NONE, SOME _) => GREATER
    | (NONE, NONE) => String.compare (a, b)

  fun equalNumber (a : string, b : string) : bool =
    case (normalizeNumber a, normalizeNumber b) of
      (SOME NNaN, SOME NNaN) => false
    | (SOME na, SOME nb) => compareNorm (na, nb) = EQUAL
    | (NONE, NONE) => a = b
    | _ => false

  (* ---- RFC 8785 JCS UTF-16 code-unit string comparison ---- *)

  (* Advance through a UTF-8 string yielding UTF-16 code units (one unit for BMP,
     high then low surrogate for supplementary U+10000..U+10FFFF). *)
  fun compareUtf16 (a : string, b : string) : order =
    let
      val na = size a
      val nb = size b
      (* State: (byteIdx, pendingLowSurrogate) *)
      fun nextUnit (s, n, i, SOME lo) = SOME (lo, (i, NONE))
        | nextUnit (s, n, i, NONE) =
            if i >= n then NONE
            else
              case Utf8.decode (s, i) of
                SOME (cp, k) =>
                  if cp < 0x10000 then SOME (cp, (i + k, NONE))
                  else
                    let
                      val u = cp - 0x10000
                      val hi = 0xD800 + (u div 0x400)
                      val lo = 0xDC00 + (u mod 0x400)
                    in
                      SOME (hi, (i + k, SOME lo))
                    end
              | NONE => SOME (Char.ord (String.sub (s, i)), (i + 1, NONE))
      fun go (sa, sb) =
        case (nextUnit (a, na, #1 sa, #2 sa), nextUnit (b, nb, #1 sb, #2 sb)) of
          (NONE, NONE) => EQUAL
        | (NONE, SOME _) => LESS
        | (SOME _, NONE) => GREATER
        | (SOME (ua, sa'), SOME (ub, sb')) =>
            if ua < ub then LESS
            else if ua > ub then GREATER
            else go (sa', sb')
    in
      go ((0, NONE), (0, NONE))
    end

  (* ---- Exact ECMAScript / RFC 8785 IEEE-754 binary64 formatting (Dragon4) ---- *)

  fun powIntInf (base : IntInf.int, exp : int) : IntInf.int =
    if exp <= 0 then IntInf.fromInt 1
    else
      let
        fun loop (b, e, acc) =
          if e = 0 then acc
          else if e mod 2 = 1 then loop (IntInf.* (b, b), e div 2, IntInf.* (acc, b))
          else loop (IntInf.* (b, b), e div 2, acc)
      in
        loop (base, exp, IntInf.fromInt 1)
      end

  val twoBI = IntInf.fromInt 2
  val tenBI = IntInf.fromInt 10
  val pow2_52 = powIntInf (twoBI, 52)
  val pow2_53 = powIntInf (twoBI, 53)

  fun repeatZero n = CharVector.tabulate (n, fn _ => #"0")

  (* Burger-Dybvig Dragon4 for positive finite binary64 (m, e) where value = m * 2^e,
     m > 0, e >= -1074. Returns (digits, k) where value = 0.<digits> * 10^k. *)
  fun dragon4FromManExp (m : IntInf.int, e : int) : string * int =
    let
      val isEven = IntInf.compare (IntInf.rem (m, twoBI), IntInf.fromInt 0) = EQUAL
      val lowBoundary = (e > ~1074) andalso IntInf.compare (m, pow2_52) = EQUAL
      val expApprox = e + IntInf.log2 m + 1
      (* Initial rational values (r, s, mp, mm) representing:
         v = r / s, upper half-step = mp / s, lower half-step = mm / s *)
      val (r0, s0, mp0, mm0) =
        if e >= 0 then
          if lowBoundary then
            let
              val be = powIntInf (twoBI, e)
              val be1 = IntInf.* (be, twoBI)
            in
              (IntInf.* (m, IntInf.* (be1, twoBI)), IntInf.fromInt 4, be1, be)
            end
          else
            let val be = powIntInf (twoBI, e)
            in (IntInf.* (m, IntInf.* (be, twoBI)), twoBI, be, be) end
        else
          if lowBoundary then
            (IntInf.* (m, IntInf.fromInt 4), powIntInf (twoBI, 2 - e), twoBI, IntInf.fromInt 1)
          else
            (IntInf.* (m, twoBI), powIntInf (twoBI, 1 - e), IntInf.fromInt 1, IntInf.fromInt 1)

      fun scaleUp (r, s, mp, mm, k) =
        let
          val hi = IntInf.+ (r, mp)
          val ok = if isEven then IntInf.>= (hi, s) else IntInf.> (hi, s)
        in
          if ok then scaleUp (r, IntInf.* (s, tenBI), mp, mm, k + 1)
          else (r, s, mp, mm, k)
        end
      fun scaleDown (r, s, mp, mm, k) =
        let
          val r10 = IntInf.* (r, tenBI)
          val mp10 = IntInf.* (mp, tenBI)
          val hi10 = IntInf.+ (r10, mp10)
          val small = if isEven then IntInf.< (hi10, s) else IntInf.<= (hi10, s)
        in
          if small then scaleDown (r10, s, mp10, IntInf.* (mm, tenBI), k - 1)
          else (r, s, mp, mm, k)
        end

      val approxLog10 = (expApprox * 30103) div 100000
      val (r1, s1, mp1, mm1, k1) =
        if approxLog10 > 0 then
          (r0, IntInf.* (s0, powIntInf (tenBI, approxLog10)), mp0, mm0, approxLog10)
        else if approxLog10 < 0 then
          let val p10 = powIntInf (tenBI, ~approxLog10)
          in (IntInf.* (r0, p10), s0, IntInf.* (mp0, p10), IntInf.* (mm0, p10), approxLog10) end
        else (r0, s0, mp0, mm0, 0)
      val (r2, s2, mp2, mm2, k2) = scaleUp (r1, s1, mp1, mm1, k1)
      val (r3, s3, mp3, mm3, k3) = scaleDown (r2, s2, mp2, mm2, k2)

      fun generate (r, s, mp, mm, acc) =
        let
          val r10 = IntInf.* (r, tenBI)
          val q = IntInf.toInt (IntInf.quot (r10, s))
          val r' = IntInf.rem (r10, s)
          val mp' = IntInf.* (mp, tenBI)
          val mm' = IntInf.* (mm, tenBI)
          val low = if isEven then IntInf.<= (r', mm') else IntInf.< (r', mm')
          val high = if isEven then IntInf.>= (IntInf.+ (r', mp'), s) else IntInf.> (IntInf.+ (r', mp'), s)
        in
          if low andalso not high then
            String.implode (List.rev (Char.chr (48 + q) :: acc))
          else if high andalso not low then
            String.implode (List.rev (Char.chr (48 + q + 1) :: acc))
          else if low andalso high then
            let
              val cmp = IntInf.compare (IntInf.* (r', twoBI), s)
              val d =
                case cmp of
                  LESS => q
                | GREATER => q + 1
                | EQUAL => if q mod 2 = 0 then q else q + 1
            in
              String.implode (List.rev (Char.chr (48 + d) :: acc))
            end
          else
            generate (r', s, mp', mm', Char.chr (48 + q) :: acc)
        end
    in
      (generate (r3, s3, mp3, mm3, []), k3)
    end

  fun formatEs6Digits (neg : bool, s : string, n : int) : string =
    let
      val k = size s
      val body =
        if k <= n andalso n <= 21 then
          s ^ repeatZero (n - k)
        else if 0 < n andalso n < k then
          String.substring (s, 0, n) ^ "." ^ String.extract (s, n, NONE)
        else if ~6 < n andalso n <= 0 then
          "0." ^ repeatZero (~n) ^ s
        else
          let
            val e = n - 1
            val eStr = (if e >= 0 then "e+" else "e-") ^ Int.toString (Int.abs e)
          in
            if k = 1 then s ^ eStr
            else String.str (String.sub (s, 0)) ^ "." ^ String.extract (s, 1, NONE) ^ eStr
          end
    in
      if neg then "-" ^ body else body
    end

  (* Format a finite IEEE-754 binary64 real per ECMAScript 7.1.12.1 / RFC 8785 3.2.2.3 *)
  fun formatEs6Real (x : real) : string option =
    if not (Real.isFinite x) then NONE
    else if Real.== (x, 0.0) then SOME "0"
    else
      let
        val neg = Real.signBit x
        val ax = Real.abs x
        val {man, exp} = Real.toManExp ax
        val e = Int.max (~1074, exp - 53)
        val p = exp - e
        val scaled = Real.fromManExp {man = man, exp = p}
        val m = Real.toLargeInt IEEEReal.TO_ZERO scaled
        val (s, n) = dragon4FromManExp (m, e)
      in
        SOME (formatEs6Digits (neg, s, n))
      end

  (* Correctly-rounded decimal -> IEEE-754 binary64 (neg, m, e) in pure IntInf
     (independent of host Real.fromString / x87 FPU rounding). *)
  fun decimalToBinary64 (raw : string) : (bool * IntInf.int * int) option =
    case normalizeNumber raw of
      NONE => NONE
    | SOME NNaN => NONE
    | SOME NPosInf => NONE
    | SOME NNegInf => NONE
    | SOME NZero =>
        let val neg = size raw > 0 andalso String.sub (raw, 0) = #"-"
        in SOME (neg, IntInf.fromInt 0, 0) end
    | SOME (NFinite (neg, sigDigits, exp10)) =>
        if IntInf.> (exp10, IntInf.fromInt 309) then NONE
        else if IntInf.< (exp10, IntInf.fromInt ~326) then SOME (neg, IntInf.fromInt 0, 0)
        else
          let
            (* Every exact IEEE-754 binary64 midpoint has at most 768 significant
               decimal digits; because sigDigits has trailing zeros stripped,
               any digits past 768 are non-zero and collapse to one sticky "1". *)
            val effDigits =
              if size sigDigits > 768 then String.substring (sigDigits, 0, 768) ^ "1"
              else sigDigits
            val d = valOf (IntInf.fromString effDigits)
            val p10 = IntInf.toInt exp10 - (size effDigits - 1)
            val (num, den) =
              if p10 >= 0 then (IntInf.* (d, powIntInf (tenBI, p10)), IntInf.fromInt 1)
              else (d, powIntInf (tenBI, ~p10))
            (* Find exact e2 = floor(log2(num / den)) *)
            fun cmpPow2 (e2 : int) : order =
              if e2 >= 0 then IntInf.compare (num, IntInf.* (den, powIntInf (twoBI, e2)))
              else IntInf.compare (IntInf.* (num, powIntInf (twoBI, ~e2)), den)
            val eEst = IntInf.log2 num - IntInf.log2 den
            fun adjDown e2 = if cmpPow2 e2 = LESS then adjDown (e2 - 1) else e2
            fun adjUp e2 = if cmpPow2 (e2 + 1) <> LESS then adjUp (e2 + 1) else e2
            val e2 = adjUp (adjDown eEst)
            val e0 = Int.max (~1074, e2 - 52)
            val (num', den') =
              if e0 >= 0 then (num, IntInf.* (den, powIntInf (twoBI, e0)))
              else (IntInf.* (num, powIntInf (twoBI, ~e0)), den)
            val (q, rem) = IntInf.quotRem (num', den')
            val m0 =
              case IntInf.compare (IntInf.* (rem, twoBI), den') of
                LESS => q
              | GREATER => IntInf.+ (q, IntInf.fromInt 1)
              | EQUAL =>
                  if IntInf.compare (IntInf.rem (q, twoBI), IntInf.fromInt 0) = EQUAL then q
                  else IntInf.+ (q, IntInf.fromInt 1)
            val (m1, e1) =
              if IntInf.compare (m0, pow2_53) = EQUAL then (pow2_52, e0 + 1)
              else (m0, e0)
          in
            if e1 > 971 then NONE
            else if IntInf.compare (m1, IntInf.fromInt 0) = EQUAL then SOME (neg, IntInf.fromInt 0, 0)
            else SOME (neg, m1, e1)
          end

  (* Parse a JSON/JSON5 numeric string to IEEE-754 binary64 real *)
  fun parseJsonReal (raw : string) : real option =
    case decimalToBinary64 raw of
      NONE => NONE
    | SOME (neg, m, e) =>
        if IntInf.compare (m, IntInf.fromInt 0) = EQUAL then
          SOME (if neg then Real.~ 0.0 else 0.0)
        else
          let
            val r = Real.fromManExp {man = Real.fromLargeInt m, exp = e}
          in
            if Real.isFinite r then SOME (if neg then Real.~ r else r) else NONE
          end

  fun canonicalizeNumber (raw : string) : string option =
    case decimalToBinary64 raw of
      NONE => NONE
    | SOME (neg, m, e) =>
        if IntInf.compare (m, IntInf.fromInt 0) = EQUAL then SOME "0"
        else
          let val (s, n) = dragon4FromManExp (m, e)
          in SOME (formatEs6Digits (neg, s, n)) end

  (* ---- RFC 8259 string escaping ---- *)

  fun hexDigit n =
    if n < 10 then Char.chr (48 + n) else Char.chr (55 + n)

  fun hexDigitLower n =
    if n < 10 then Char.chr (48 + n) else Char.chr (87 + n)

  fun escapeHex4 (lower : bool, code : int) : string =
    let
      val hd = if lower then hexDigitLower else hexDigit
      val d3 = (code div 4096) mod 16
      val d2 = (code div 256) mod 16
      val d1 = (code div 16) mod 16
      val d0 = code mod 16
    in
      "\\u" ^ String.implode [hd d3, hd d2, hd d1, hd d0]
    end

  (* Escape string to quoted JSON text.
     When `canonical = true`: RFC 8785 s.3.2.2.2 uses lowercase hex (`\u000b`) for
     control chars < 0x20, `\b`, `\t`, `\n`, `\f`, `\r`, `\"`, `\\`, and unescaped UTF-8.
     When `asciiOnly = true`: escapes all code points >= 0x80 as `\uXXXX` / surrogate pairs.
     When `latin1Fallback = true`: preserves existing `Json.encode` behavior for non-UTF-8 bytes. *)
  fun escapeString {canonical : bool, asciiOnly : bool, latin1Fallback : bool} (s : string) : string =
    let
      val n = size s
      val buf = CharBuf.new (n + 2)
      val () = CharBuf.pushChar (buf, #"\"")
      fun addNonAscii cp =
        if cp < 0x10000 then
          CharBuf.pushString (buf, escapeHex4 (canonical, cp))
        else
          let
            val u = cp - 0x10000
            val hi = 0xD800 + (u div 0x400)
            val lo = 0xDC00 + (u mod 0x400)
          in
            CharBuf.pushString (buf, escapeHex4 (canonical, hi));
            CharBuf.pushString (buf, escapeHex4 (canonical, lo))
          end
      fun loop i =
        if i >= n then ()
        else
          let val c = String.sub (s, i)
              val b = Char.ord c
          in
            if b < 0x80 then
              (if b >= 0x20 andalso b <> 0x22 andalso b <> 0x5C then
                 CharBuf.pushChar (buf, c)
               else if b = 0x22 then CharBuf.pushString (buf, "\\\"")
               else if b = 0x5C then CharBuf.pushString (buf, "\\\\")
               else if b = 0x08 then CharBuf.pushString (buf, "\\b")
               else if b = 0x0C then CharBuf.pushString (buf, "\\f")
               else if b = 0x0A then CharBuf.pushString (buf, "\\n")
               else if b = 0x0D then CharBuf.pushString (buf, "\\r")
               else if b = 0x09 then CharBuf.pushString (buf, "\\t")
               else CharBuf.pushString (buf, escapeHex4 (canonical, b));
               loop (i + 1))
            else
              case Utf8.decode (s, i) of
                SOME (cp, k) =>
                  (if asciiOnly then addNonAscii cp
                   else CharBuf.pushSubstring (buf, Substring.substring (s, i, k));
                   loop (i + k))
              | NONE =>
                  if latin1Fallback then
                    (CharBuf.pushString (buf, escapeHex4 (canonical, b));
                     loop (i + 1))
                  else
                    raise JsonPos.JsonError {
                      category = JsonPos.Utf8,
                      code = "E_UTF8",
                      message = "invalid UTF-8 byte sequence in JSON string",
                      span = JsonPos.emptySpan,
                      context = NONE
                    }
          end
      val () = loop 0
      val () = CharBuf.pushChar (buf, #"\"")
    in
      CharBuf.toString buf
    end

  (* ---- Atomic file writing & bounded file reading (via FileIo) ---- *)

  fun writeFileAtomic (path : string, data : string) : unit =
    FileIo.writeBytesAtomic (path, Byte.stringToBytes data)
    handle IO.Io {name, ...} =>
             raise JsonPos.JsonError {
               category = JsonPos.Io,
               code = "E_IO",
               message = "failed to write file " ^ name,
               span = JsonPos.emptySpan,
               context = SOME path
             }
         | OS.SysErr (msg, _) =>
             raise JsonPos.JsonError {
               category = JsonPos.Io,
               code = "E_IO",
               message = "failed to write file " ^ path ^ ": " ^ msg,
               span = JsonPos.emptySpan,
               context = SOME path
             }

  fun readFileBytesBounded (limitOpt : int option, path : string) : Word8Vector.vector =
    (case limitOpt of
       SOME m =>
         if m < 0 then raise FileIo.FileTooLarge {path = path, limit = IntInf.fromInt m}
         else FileIo.readBytesBounded (IntInf.fromInt m, path)
     | NONE => FileIo.readBytes path)
    handle FileIo.FileTooLarge _ =>
             raise JsonPos.JsonError {
               category = JsonPos.Limit,
               code = "E_MAX_INPUT_BYTES",
               message = "input exceeds maxInputBytes limit",
               span = JsonPos.emptySpan,
               context = SOME path
             }
         | e =>
             raise JsonPos.JsonError {
               category = JsonPos.Io,
               code = "E_IO",
               message = "failed to read file " ^ path ^ ": " ^ General.exnMessage e,
               span = JsonPos.emptySpan,
               context = SOME path
             }

  fun readFileBytes (path : string) : Word8Vector.vector =
    readFileBytesBounded (NONE, path)
end
