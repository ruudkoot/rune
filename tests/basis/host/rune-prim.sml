(* RunePrim: the primitives of runtime/prims.def written on the Basis Library of a
   host system, for the xc1 configurations of tests/basis/run-matrix.sh, which
   compile lib/basis with MLton, SML/NJ and Poly/ML.

   tests/basis/host/gen-host-basis.sh turns `_prim "name"` in lib/basis into
   `RunePrim.name` and generates signature RUNE_PRIM from the TYPE column of
   runtime/prims.def, so the host checks three things Rune takes on trust: that
   each `_prim` annotation in lib/basis agrees with runtime/prims.def, that this
   structure does, and that lib/basis is portable Standard ML.

   Every primitive follows its description in runtime/prims.def and is written
   independently of runtime/prims.c. `int` and `word` are the default types of the
   host, whatever their precision. *)
structure RunePrim : RUNE_PRIM =
struct
  (* ---- int ---- *)
  val int_add = Int.+
  val int_sub = Int.-
  val int_mul = Int.*
  val int_div = Int.div
  val int_mod = Int.mod
  val int_quot = Int.quot
  val int_rem = Int.rem
  val int_neg = Int.~
  val int_abs = Int.abs
  val int_lt = Int.<
  val int_le = Int.<=
  val int_gt = Int.>
  val int_ge = Int.>=
  val int_order = Int.compare
  val int_to_string = Int.toString
  val int_from_string = Int.fromString
  val int_to_char = Char.chr
  val int_to_real = Real.fromInt

  (* ---- an int modulo its bits, and its bits (Haskell's Int: the haskell2010
     roadmap's D21 and D22), which no file of lib/basis binds: the bits are the
     host int's precision, 63 where it has none, and the arithmetic is done
     in the host's IntInf, which a host whose int is 31 bits reads large
     numbers in ---- *)
  local
    val bits = getOpt (Int.precision, 63)
    val two = IntInf.fromInt 2
    val modulus = IntInf.pow (two, bits)
    val half = IntInf.pow (two, bits - 1)
    fun wrap (i : IntInf.int) =
      let val r = IntInf.mod (i, modulus)
      in IntInf.toInt (if IntInf.>= (r, half) then IntInf.- (r, modulus) else r) end
    val big = IntInf.fromInt
    (* a count of the width or more, or a negative one, shifts every bit out *)
    fun out (n : int) = n < 0 orelse n >= bits
  in
    fun int_add_wrap (a, b) = wrap (IntInf.+ (big a, big b))
    fun int_sub_wrap (a, b) = wrap (IntInf.- (big a, big b))
    fun int_mul_wrap (a, b) = wrap (IntInf.* (big a, big b))
    fun int_neg_wrap a = wrap (IntInf.~ (big a))
    fun int_abs_wrap a = wrap (IntInf.abs (big a))
    fun int_quot_wrap (a, b) = wrap (IntInf.quot (big a, big b))
    fun int_div_wrap (a, b) = wrap (IntInf.div (big a, big b))
    fun intinf_to_int_wrap (i : IntInf.int) = wrap i
    fun int_andb (a, b) = IntInf.toInt (IntInf.andb (big a, big b))
    fun int_orb (a, b) = IntInf.toInt (IntInf.orb (big a, big b))
    fun int_xorb (a, b) = IntInf.toInt (IntInf.xorb (big a, big b))
    fun int_notb a = IntInf.toInt (IntInf.notb (big a))
    fun int_lsl (a, n) = if out n then 0 else wrap (IntInf.<< (big a, Word.fromInt n))
    fun int_lsr (a, n) = if out n then 0 else wrap (IntInf.~>> (IntInf.mod (big a, modulus), Word.fromInt n))
    fun int_asr (a, n) = if out n then (if a < 0 then ~1 else 0) else IntInf.toInt (IntInf.~>> (big a, Word.fromInt n))
  end

  (* ---- word ---- *)
  val word_add = Word.+
  val word_sub = Word.-
  val word_mul = Word.*
  val word_div = Word.div
  val word_mod = Word.mod
  val word_lt = Word.<
  val word_le = Word.<=
  val word_gt = Word.>
  val word_ge = Word.>=
  val word_order = Word.compare
  val word_andb = Word.andb
  val word_orb = Word.orb
  val word_xorb = Word.xorb
  val word_notb = Word.notb
  val word_lsl = Word.<<
  val word_lsr = Word.>>
  val word_to_int = Word.toInt
  val word_to_int_x = Word.toIntX
  val word_from_int = Word.fromInt
  val word_to_string = Word.toString
  val word_neg = Word.~

  (* ---- Int64.int and Word64.word: the host's, which `_prim "int64"` and
     `_prim "word64"` in a type are here (gen-host-basis.sh) ---- *)
  (* Int64.int is not the host's: Poly/ML 5.9 has none (its FixedInt is 63
     bits), and SML/NJ's raises Overflow for minInt mod ~1, which is 0. It
     is the host's IntInf held to 64 bits, Overflow where a result leaves
     them; the bounds are computed, since a host need not read a literal
     that large. *)
  type int64 = IntInf.int
  type word64 = Word64.word
  local
    val two15 = IntInf.fromInt 32768   (* small enough for a host whose int is 31 bits *)
    val two30 = IntInf.* (two15, two15)
    val two63 = IntInf.* (IntInf.* (two30, two30), IntInf.fromInt 8)
    val lo = IntInf.~ two63
    val hi = IntInf.- (two63, IntInf.fromInt 1)
    fun held (i : IntInf.int) = if IntInf.< (i, lo) orelse IntInf.> (i, hi) then raise Overflow else i
  in
    fun int64_add (a, b) = held (IntInf.+ (a, b))
    fun int64_sub (a, b) = held (IntInf.- (a, b))
    fun int64_mul (a, b) = held (IntInf.* (a, b))
    fun int64_div (a, b) = held (IntInf.div (a, b))
    fun int64_mod (a, b) = held (IntInf.mod (a, b))
    fun int64_quot (a, b) = held (IntInf.quot (a, b))
    fun int64_rem (a, b) = held (IntInf.rem (a, b))
    fun int64_neg a = held (IntInf.~ a)
    fun int64_abs a = held (IntInf.abs a)
    (* Overflow is the host's own, where its int does not hold the number *)
    val int64_to_int = IntInf.toInt
    val int64_from_int = IntInf.fromInt
  end
  val int64_lt = IntInf.<
  val int64_le = IntInf.<=
  val int64_gt = IntInf.>
  val int64_ge = IntInf.>=
  val int64_order = IntInf.compare
  val int64_to_string = IntInf.toString
  val word64_add = Word64.+
  val word64_sub = Word64.-
  val word64_mul = Word64.*
  val word64_div = Word64.div
  val word64_mod = Word64.mod
  val word64_neg = Word64.~
  val word64_lt = Word64.<
  val word64_le = Word64.<=
  val word64_gt = Word64.>
  val word64_ge = Word64.>=
  val word64_order = Word64.compare
  val word64_andb = Word64.andb
  val word64_orb = Word64.orb
  val word64_xorb = Word64.xorb
  val word64_notb = Word64.notb
  val word64_lsl = Word64.<<
  val word64_lsr = Word64.>>
  (* the count held to 63, past which every bit is the sign's: Poly/ML 5.9's
     Word64.~>> leaves the word as it is for a count of 64 or more *)
  fun word64_asr (w, n) = Word64.~>> (w, if Word.>= (n, 0w63) then 0w63 else n)
  val word64_to_int = Word64.toInt
  val word64_to_int_x = Word64.toIntX
  val word64_from_int = Word64.fromInt
  fun word64_to_word w = Word.fromLarge (Word64.toLarge w)
  fun word64_from_word w = Word64.fromLarge (Word.toLarge w)
  fun word64_from_word_x w = Word64.fromLarge (Word.toLargeX w)
  val word64_to_string = Word64.toString
  fun word64_to_int64 w = IntInf.fromLarge (Word64.toLargeIntX w)
  fun word64_from_int64 i = Word64.fromLargeInt (IntInf.toLarge i)

  (* ---- real ---- *)
  val real_add = Real.+
  val real_sub = Real.-
  val real_mul = Real.*
  val real_div = Real./
  val real_neg = Real.~
  val real_abs = Real.abs
  val real_lt = Real.<
  val real_le = Real.<=
  val real_gt = Real.>
  val real_ge = Real.>=
  val real_eq = Real.==
  val real_floor = Real.floor
  val real_ceil = Real.ceil
  val real_trunc = Real.trunc
  val real_to_string = Real.toString
  (* Poly/ML raises Overflow for an exponent that does not fit an int; the
     value is then an infinity, or a zero for a negative exponent or a zero
     mantissa. *)
  fun real_from_string s =
    Real.fromString s
    handle Overflow =>
      let
        val cs = String.explode s
        fun mantissaIsZero [] = true
          | mantissaIsZero (c :: rest) =
            if c = #"e" orelse c = #"E" then true
            else if #"1" <= c andalso c <= #"9" then false
            else mantissaIsZero rest
        val negativeExponent = String.isSubstring "e-" s orelse String.isSubstring "e~" s
                               orelse String.isSubstring "E-" s orelse String.isSubstring "E~" s
        val magnitude = if mantissaIsZero cs orelse negativeExponent then 0.0 else Real.posInf
      in SOME (if String.isPrefix "-" s orelse String.isPrefix "~" s then ~ magnitude else magnitude) end
  val real_sqrt = Math.sqrt
  val real_exp = Math.exp
  val real_ln = Math.ln
  val real_sin = Math.sin
  val real_cos = Math.cos
  val real_tan = Math.tan
  fun real_atan x = if Real.== (x, 0.0) then x else Math.atan x   (* SML/NJ: atan 0.0 is ~0.0 *)
  val real_atan2 = Math.atan2
  val real_pow = Math.pow
  val real_is_nan = Real.isNan

  (* ---- the primitives that are C library functions on the VM ----
     Written to avoid what the suite shows to be wrong on a host: reals from
     2^52 are integral already (SML/NJ's realFloor is inexact there), a zero
     result takes the sign of the argument, and rounding is decided on the
     exact fraction x - floor x (Poly/ML rounds 0.49999999999999994 up). *)
  val two52 = 4503599627370496.0
  fun integral (f : real -> real) x =
    if Real.isNan x orelse not (Real.isFinite x) orelse Real.abs x >= two52 then x
    else let val r = f x in if Real.== (r, 0.0) then Real.copySign (0.0, x) else r end
  val real_floor_r = integral Real.realFloor
  val real_ceil_r = integral Real.realCeil
  val real_trunc_r = integral Real.realTrunc
  val real_round_r =
    integral (fn x =>
      let val below = Real.realFloor x
          val d = x - below
      in
        if d < 0.5 then below
        else if d > 0.5 then below + 1.0
        else if Real.== (Real.rem (below, 2.0), 0.0) then below
        else below + 1.0
      end)
  (* real_round_r's whole real as an int, Overflow outside [minInt, ~minInt)
     as in runtime/prims.c (minInt is a power of two, a real in every
     rounding mode). Not the host's Real.round, which adds 0.5 and rounds the
     sum in the rounding mode that is set (Poly/ML 5.7.1 rounds
     0.49999999999999994 up, SML/NJ and MLKit round 2^52 + 1 to 2^52 + 2),
     nor the host's floor for the range (MLKit's floor of 2^62 under TO_POSINF
     is minInt); floor, not trunc, for the rest: SML/NJ 110.99.9 truncates
     minInt to maxInt. *)
  fun real_round r =
    let val n = real_round_r r
    in case Int.minInt of
         SOME m => if Real.>= (n, Real.~ (Real.fromInt m)) orelse Real.< (n, Real.fromInt m) then raise Overflow
                   else Real.floor n
       | NONE => Real.floor n
    end
  val real_sign_bit = Real.signBit
  (* The bits of IEEE 754 binary64, worked out with the host's IntInf, which
     every host has (SML/NJ has no PackReal). A host whose word has fewer
     than 64 bits keeps the low ones. *)
  local
    val two52 = IntInf.pow (2, 52)
    val two63 = IntInf.pow (2, 63)
  in
    fun real_to_bits r =
      let
        val sign = if Real.signBit r then two63 else 0
        val body =
          if Real.isNan r then IntInf.* (0xFFF, IntInf.pow (2, 51))
          else if not (Real.isFinite r) then IntInf.* (0x7FF, two52)
          else if Real.== (r, 0.0) then 0
          else
            let
              val a = Real.abs r
              val {man, exp} = Real.toManExp a
              val e = exp + 1022
            in
              if e >= 1 then
                IntInf.+ (IntInf.* (IntInf.fromInt e, two52),
                          Real.toLargeInt IEEEReal.TO_NEAREST (Real.fromManExp {man = 2.0 * man - 1.0, exp = 52}))
              else Real.toLargeInt IEEEReal.TO_NEAREST (Real.fromManExp {man = a, exp = 1074})
            end
      in Word64.fromLargeInt (IntInf.+ (sign, body)) end
    fun real_from_bits w =
      let
        val i = Word64.toLargeInt w
        val negative = IntInf.>= (i, two63)
        val m = if negative then IntInf.- (i, two63) else i
        val e = IntInf.toInt (IntInf.div (m, two52))
        val f = IntInf.mod (m, two52)
        val magnitude =
          if e = 0x7FF then (if f = 0 then Real.posInf else 0.0 / 0.0)
          else if e = 0 then Real.fromManExp {man = Real.fromLargeInt f, exp = ~1074}
          else Real.fromManExp {man = 1.0 + Real.fromLargeInt f / Real.fromLargeInt two52, exp = e - 1023}
      in if negative then Real.~ magnitude else magnitude end
  end
  val real_copy_sign = Real.copySign
  fun unscaled x = Real.isNan x orelse not (Real.isFinite x) orelse Real.== (x, 0.0)
  fun real_frexp_man x = if unscaled x then x else #man (Real.toManExp x)
  fun real_frexp_exp x = if unscaled x then 0 else #exp (Real.toManExp x)
  fun real_ldexp (x, n) = if unscaled x then x else Real.fromManExp {man = x, exp = n}
  val real_next_after = Real.nextAfter
  (* C's fmod, exactly: the hosts compute x - n*y in floating point. While
     r >= y, subtract y scaled to the binade of r, halved if that is above r;
     then t <= r < 2t and r - t is exact (Sterbenz). *)
  fun real_rem (x, y) =
    if Real.isNan x orelse Real.isNan y then x + y
    else if not (Real.isFinite x) orelse Real.== (y, 0.0) then Real.posInf - Real.posInf
    else if not (Real.isFinite y) then x
    else
      let
        val ay = Real.abs y
        fun go r =
          if r < ay then r
          else
            let
              val t = Real.fromManExp {man = ay, exp = #exp (Real.toManExp r) - #exp (Real.toManExp ay)}
              val t = if t > r then t / 2.0 else t
            in go (r - t) end
      in Real.copySign (go (Real.abs x), x) end

  (* C's printf syntax from the host's fmt, for a finite real that is not negative *)
  fun cSyntax s = String.map (fn #"E" => #"e" | #"~" => #"-" | c => c) s
  fun precision n = if n < 0 orelse n > 100000 then raise Size else SOME n
  fun real_fmt_e (x, n) = cSyntax (Real.fmt (StringCvt.SCI (precision n)) x)
  fun real_fmt_f (x, n) = Real.fmt (StringCvt.FIX (precision n)) x
  fun real_shortest x =
    let
      (* the next decimal of as many digits, as runtime/prims.c has it *)
      fun next (#"." :: ds) = #"." :: next ds
        | next (#"9" :: ds) = #"0" :: next ds
        | next (d :: ds) = Char.succ d :: ds
        | next [] = raise Option
      fun digits (#"E" :: ds) = #"E" :: next ds
        | digits (c :: cs) = c :: digits cs
        | digits [] = raise Option
      fun above s = String.implode (List.rev (digits (List.rev (String.explode s)))) handle Option => s
      fun reads s = case Real.fromString s of SOME y => Real.== (x, y) | NONE => false
      val power = Real.== (#man (Real.toManExp x), 0.5)
      fun go k =
        let val s = Real.fmt (StringCvt.SCI (SOME k)) x
        in
          if k >= 16 orelse reads s then s
          else if power andalso reads (above s) then above s
          else go (k + 1)
        end
    in cSyntax (go 0) end

  fun real_set_round 0 = IEEEReal.setRoundingMode IEEEReal.TO_NEAREST
    | real_set_round 1 = IEEEReal.setRoundingMode IEEEReal.TO_NEGINF
    | real_set_round 2 = IEEEReal.setRoundingMode IEEEReal.TO_POSINF
    | real_set_round _ = IEEEReal.setRoundingMode IEEEReal.TO_ZERO
  fun real_get_round () =
    case IEEEReal.getRoundingMode () of
      IEEEReal.TO_NEAREST => 0 | IEEEReal.TO_NEGINF => 1 | IEEEReal.TO_POSINF => 2 | IEEEReal.TO_ZERO => 3

  (* Real32, rounding to binary32 in the current mode: to a multiple of the
     spacing 2^q of binary32 at the magnitude, as an integral real of at most
     25 bits (real_to_single) or, for the exact value of a numeral, with
     IntInf (real_single_from_string, as strtof). *)
  local
    val maxSingle = Real.fromManExp {man = 1.0 - Real.fromManExp {man = 1.0, exp = ~24}, exp = 128}
    val minSingle = Real.fromManExp {man = 1.0, exp = ~149}
    (* q for a magnitude in [2^(e-1), 2^e) *)
    fun quantum e = if e < ~125 then ~149 else e - 24
    (* whether the mode rounds a magnitude up at this sign *)
    fun away (negative, mode) = (mode = 1 andalso negative) orelse (mode = 2 andalso not negative)
    fun beyond (negative, mode) =
      let val m = if mode = 0 orelse away (negative, mode) then Real.posInf else maxSingle
      in if negative then Real.~ m else m end
    fun signed (negative, r) = if negative then Real.~ r else r
  in
    fun real_to_single x =
      if Real.isNan x orelse not (Real.isFinite x) orelse Real.== (x, 0.0) then x
      else
        let
          val mode = real_get_round ()
          val q = quantum (#exp (Real.toManExp x))
          val scaled = Real.fromManExp {man = x, exp = Int.~ q}
          val n = case mode of 0 => real_round_r scaled | 1 => real_floor_r scaled
                             | 2 => real_ceil_r scaled | _ => real_trunc_r scaled
          val r = Real.fromManExp {man = n, exp = q}
        in if Real.> (Real.abs r, maxSingle) then beyond (Real.< (x, 0.0), mode) else r end

    fun real_single_from_string s =
      let
        val (negative, cs) =
          case String.explode s of
            #"-" :: r => (true, r) | #"~" :: r => (true, r) | #"+" :: r => (false, r) | cs => (false, cs)
        fun isDigit c = #"0" <= c andalso c <= #"9"
        fun value c = IntInf.fromInt (Char.ord c - 48)
        (* the digits as an integer, how many there are, and the rest *)
        fun number (c :: r, acc, n) =
              if isDigit c then number (r, IntInf.+ (IntInf.* (acc, 10), value c), n + 1) else (acc, n, c :: r)
          | number ([], acc, n) = (acc, n, [])
        val (whole, nw, rest) = number (cs, 0, 0)
        val (d, nf, rest) = case rest of #"." :: r => number (r, whole, 0) | _ => (whole, 0, rest)
        val exponent =
          case rest of
            e :: r =>
              if e = #"e" orelse e = #"E" then
                let
                  val (neg, r) = case r of #"-" :: t => (true, t) | #"~" :: t => (true, t)
                                         | #"+" :: t => (false, t) | _ => (false, r)
                  val (x, n, _) = number (r, 0, 0)
                in if n = 0 then 0 else if neg then IntInf.~ x else x end
              else 0
          | [] => 0
        val mode = real_get_round ()
      in
        if nw + nf = 0 then NONE
        else if d = 0 then SOME (signed (negative, 0.0))
        else
          let
            (* d * 10^e; its decimal digits end at 10^(e + digits) *)
            val e = IntInf.- (exponent, IntInf.fromInt nf)
            val top = IntInf.+ (e, IntInf.fromInt (String.size (IntInf.toString d)))
          in
            if IntInf.> (top, 40) then SOME (beyond (negative, mode))
            else if IntInf.< (top, ~50) then SOME (signed (negative, if away (negative, mode) then minSingle else 0.0))
            else
              let
                val e = IntInf.toInt e
                val (num, den) = if e >= 0 then (IntInf.* (d, IntInf.pow (10, e)), 1) else (d, IntInf.pow (10, Int.~ e))
                fun shift (i, k) = IntInf.<< (i, Word.fromInt k)
                (* the magnitude is in [2^(t-1), 2^t) *)
                val k = IntInf.log2 num - IntInf.log2 den
                val below = if k >= 0 then IntInf.< (num, shift (den, k)) else IntInf.< (shift (num, Int.~ k), den)
                val t = (if below then k - 1 else k) + 1
                val q = quantum t
                val (num, den) = if q <= 0 then (shift (num, Int.~ q), den) else (num, shift (den, q))
                val n = IntInf.div (num, den)
                val rem = IntInf.mod (num, den)
                val up =
                  if mode = 0 then
                    (case IntInf.compare (IntInf.* (rem, 2), den) of
                       GREATER => true | LESS => false | EQUAL => IntInf.mod (n, 2) = 1)
                  else away (negative, mode) andalso rem <> 0
                val n = if up then IntInf.+ (n, 1) else n
                val r = Real.fromManExp {man = Real.fromLargeInt n, exp = q}
              in SOME (if Real.> (r, maxSingle) then beyond (negative, mode) else signed (negative, r)) end
          end
      end
  end
  val real_sinh = Math.sinh
  fun real_cosh x = Math.cosh (Real.abs x)   (* even; MLton gives ~inf for ~inf *)
  val real_tanh = Math.tanh

  (* ---- char and string ---- *)
  val char_ord = Char.ord
  val char_lt = Char.<
  val char_le = Char.<=
  val char_gt = Char.>
  val char_ge = Char.>=
  val char_order = Char.compare
  val string_size = String.size
  val string_sub = String.sub
  (* the longest objects, which lib/basis's maxLen and maxSize are: here the
     host's own (the lifting-limits roadmap's D5 B), a string's or a byte
     array's for n = 1, an array's or a vector's for more; the VM's are the
     heap's (runtime/gc/gc.h, LONGEST) *)
  fun rt_max_length n =
    if n < 1 then 0
    else if n = 1 then Int.min (String.maxSize, Word8Array.maxLen)
    else Int.min (Array.maxLen, Vector.maxLen)
  val maxString = rt_max_length 1
  fun string_concat (a, b) = if String.size a > maxString - String.size b then raise Size else a ^ b
  fun string_concat3 (a, b, c) = string_concat (string_concat (a, b), c)
  fun string_concat4 (a, b, c, d) = string_concat (string_concat3 (a, b, c), d)
  fun string_extract (s, i, n) = String.substring (s, i, n)
  val string_lt = String.<
  val string_le = String.<=
  val string_gt = String.>
  val string_ge = String.>=
  fun string_compare (a, b) =
    case String.compare (a, b) of LESS => ~1 | EQUAL => 0 | GREATER => 1
  val string_order = String.compare
  fun string_eq (a : string, b) = a = b
  val string_from_char = String.str
  val string_implode = String.implode
  val string_explode = String.explode
  val string_concat_list = String.concat

  val exn_name = exnName

  (* ---- ref, array, vector ---- *)
  fun ref_new x = ref x
  fun ref_get r = !r
  fun ref_set (r, x) = r := x
  val maxLen = rt_max_length 8
  fun longer (l, n) =
    case l of [] => false | _ :: rest => n = 0 orelse longer (rest, n - 1)
  fun array_new (n, x) = if n > maxLen then raise Size else Array.array (n, x)
  val array_length = Array.length
  val array_sub = Array.sub
  val array_update = Array.update
  fun array_from_list l = if longer (l, maxLen) then raise Size else Array.fromList l

  (* ---- arrays of bytes and of reals: the host's Word8Array and an array of
     reals, which `_prim "bytearray"` and `_prim "realarray"` in a type are
     here (gen-host-basis.sh). The limits are the host's (rt_max_length). ---- *)
  type bytearray = Word8Array.array
  type realarray = real Array.array
  (* the run [i, i + n) lies in [0, len) *)
  fun runOk (i, n, len) = i >= 0 andalso n >= 0 andalso n <= len andalso i <= len - n
  fun bytes_new (n, b) =
    if n < 0 orelse n > maxString then raise Size else Word8Array.array (n, Word8.fromInt b)
  val bytes_length = Word8Array.length
  fun bytes_sub (a, i) = Char.chr (Word8.toInt (Word8Array.sub (a, i)))
  fun bytes_update (a, i, c) = Word8Array.update (a, i, Word8.fromInt (Char.ord c))
  fun bytes_blit (src, si, dst, di, n) =
    if not (runOk (si, n, Word8Array.length src)) orelse not (runOk (di, n, Word8Array.length dst)) then raise Subscript
    else Word8ArraySlice.copy {src = Word8ArraySlice.slice (src, si, SOME n), dst = dst, di = di}
  fun bytes_blit_string (s, si, dst, di, n) =
    if not (runOk (si, n, String.size s)) orelse not (runOk (di, n, Word8Array.length dst)) then raise Subscript
    else
      let fun go k =
            if k >= n then ()
            else (Word8Array.update (dst, di + k, Word8.fromInt (Char.ord (String.sub (s, si + k)))); go (k + 1))
      in go 0 end
  fun bytes_extract (a, i, n) =
    if not (runOk (i, n, Word8Array.length a)) then raise Subscript
    else CharVector.tabulate (n, fn k => Char.chr (Word8.toInt (Word8Array.sub (a, i + k))))
  fun reals_new (n, x : real) : realarray = if n < 0 orelse n > maxLen then raise Size else Array.array (n, x)
  val reals_length : realarray -> int = Array.length
  val reals_sub : realarray * int -> real = Array.sub
  val reals_update : realarray * int * real -> unit = Array.update
  fun reals_blit (src : realarray, si, dst : realarray, di, n) =
    if not (runOk (si, n, Array.length src)) orelse not (runOk (di, n, Array.length dst)) then raise Subscript
    else ArraySlice.copy {src = ArraySlice.slice (src, si, SOME n), dst = dst, di = di}
  fun vector_from_list l = if longer (l, maxLen) then raise Size else Vector.fromList l
  fun array_to_vector a = Array.vector a
  (* the host has no array to make a vector in place: a copy is the same
     vector, and nothing holds the array after it *)
  fun array_freeze a = Array.vector a
  (* ---- PackWord's words: element i of a run of bytes as a word of a form,
     the element's width w in bytes, 1 to 8, plus 16 where its most
     significant byte comes first ---- *)
  local
    fun form f =
      if f < 1 orelse f > 24 orelse f mod 16 < 1 orelse f mod 16 > 8 then raise Fail "word form"
      else (f mod 16, f > 16)
    (* element i of width w lies in len bytes, found without the product *)
    fun inside (i, w, len) = i >= 0 andalso len >= w andalso i <= (len - w) div w
    fun read (byte, len) (i, f) =
      let
        val (w, big) = form f
        fun go (k, acc) =
          if k >= w then acc
          else go (k + 1, Word64.orb (Word64.<< (acc, 0w8),
                                      Word64.fromInt (byte (w * i + (if big then k else w - 1 - k)))))
      in if inside (i, w, len) then go (0, 0w0) else raise Subscript end
  in
    fun bytes_sub_word (a, i, f) = read (fn j => Word8.toInt (Word8Array.sub (a, j)), Word8Array.length a) (i, f)
    fun string_sub_word (s, i, f) = read (fn j => Char.ord (String.sub (s, j)), String.size s) (i, f)
    fun bytes_update_word (a, i, f, x) =
      let
        val (w, big) = form f
        fun go (k, x) =
          if k >= w then ()
          else (Word8Array.update (a, w * i + (if big then w - 1 - k else k),
                                   Word8.fromInt (Word64.toInt (Word64.andb (x, 0wxFF))));
                go (k + 1, Word64.>> (x, 0w8)))
      in if inside (i, w, Word8Array.length a) then go (0, x) else raise Subscript end
  end
  val vector_length = Vector.length
  val vector_sub = Vector.sub
  fun vector_concat (a, b) =
    if Vector.length a > maxLen - Vector.length b then raise Size else Vector.concat [a, b]
  fun vector_concat_list l =
    let
      fun total ([], _) = ()
        | total (v :: rest, n) =
            if Vector.length v > maxLen - n then raise Size else total (rest, n + Vector.length v)
    in total (l, 0); Vector.concat l end
  fun vector_extract (v, i, n) =
    if not (runOk (i, n, Vector.length v)) then raise Subscript
    else VectorSlice.vector (VectorSlice.slice (v, i, SOME n))
  (* the well-formed sequences of UTF-8 are those of the Unicode Standard's
     Table 3-7: by the lead byte, the range of the second byte and the length *)
  fun utf8_decode (s : string, i : int, n : int) =
    let
      val len = String.size s
      fun byte k = Char.ord (String.sub (s, k))
      (* the length of the sequence at k and its code point: 0 when it is not
         UTF-8, ~1 when the end of s cuts it short *)
      fun sequence k =
        let
          fun more (size, lo, hi, bits) =
            let
              fun go (m, c) =
                if m >= size then (size, c)
                else if k + m >= len then (~1, 0)
                else
                  let
                    val x = byte (k + m)
                    val (l, h) = if m = 1 then (lo, hi) else (0x80, 0xBF)
                  in if x < l orelse x > h then (0, 0) else go (m + 1, c * 64 + (x - 0x80)) end
            in go (1, bits) end
          val b = byte k
        in
          if b < 0x80 then (1, b)
          else if b < 0xC2 then (0, 0)
          else if b < 0xE0 then more (2, 0x80, 0xBF, b - 0xC0)
          else if b = 0xE0 then more (3, 0xA0, 0xBF, 0)
          else if b = 0xED then more (3, 0x80, 0x9F, 0xD)
          else if b < 0xF0 then more (3, 0x80, 0xBF, b - 0xE0)
          else if b = 0xF0 then more (4, 0x90, 0xBF, 0)
          else if b < 0xF4 then more (4, 0x80, 0xBF, b - 0xF0)
          else if b = 0xF4 then more (4, 0x80, 0x8F, 4)
          else (0, 0)
        end
      fun go (j, count, acc, limit) =
        if count >= limit orelse j >= len then (acc, j, 0)
        else
          case sequence j of
            (0, _) => (acc, j, 1)
          | (~1, _) => (acc, j, 2)
          | (size, c) => go (j + size, count + 1, c :: acc, limit)
    in
      if i < 0 orelse i > len orelse n < 0 then raise Subscript
      else
        let val (acc, j, status) = go (i, 0, [], if n > maxLen then maxLen else n)
        in (Vector.fromList (List.rev acc), j, status) end
    end

  (* Host builds exercise the independent arithmetic and finite policy. *)
  fun intinf_gmp_available () = false
  fun intinf_max_bits () = 134217728
  fun intinf_check_bits n =
    if n < 0 then raise Fail "invalid IntInf bit count"
    else if n > intinf_max_bits () then raise Fail "IntInf runtime limit: magnitude budget exceeded"
    else ()
  fun intinf_binary _ : bool * string = raise Fail "GMP unavailable on this host"
  fun intinf_divmod _ : (bool * string) * (bool * string) = raise Fail "GMP unavailable on this host"
  fun intinf_shift _ : bool * string = raise Fail "GMP unavailable on this host"
  fun intinf_power _ : bool * string = raise Fail "GMP unavailable on this host"
  fun intinf_decimal _ : string = raise Fail "GMP unavailable on this host"

  (* ---- IntInf.int: the host's, which `_prim "intinf"` in a type is here
     (gen-host-basis.sh). A number is small, as an immediate is on Rune,
     where the host's int holds it; its parts are its sign and its
     magnitude as little-endian bytes with no high zero byte, worked out
     with the host's arithmetic. The budget is intinf_max_bits's. ---- *)
  type intinf = IntInf.int
  val intinf_add = IntInf.+
  val intinf_sub = IntInf.-
  val intinf_mul = IntInf.*
  val intinf_div = IntInf.div
  val intinf_mod = IntInf.mod
  val intinf_quot = IntInf.quot
  val intinf_rem = IntInf.rem
  val intinf_neg = IntInf.~
  val intinf_lt = IntInf.<
  val intinf_le = IntInf.<=
  val intinf_gt = IntInf.>
  val intinf_ge = IntInf.>=
  val intinf_order = IntInf.compare
  val intinf_from_int = IntInf.fromInt
  val intinf_to_int = IntInf.toInt
  local
    val lo = IntInf.fromInt (valOf Int.minInt)
    val hi = IntInf.fromInt (valOf Int.maxInt)
    val byteBase = IntInf.fromInt 256
    fun bitsOf (s : string) =
      let val n = String.size s
          fun top (c, k) = if c = 0 then k else top (c div 2, k + 1)
      in if n = 0 then 0 else (n - 1) * 8 + top (Char.ord (String.sub (s, n - 1)), 0) end
  in
    fun intinf_is_small i = IntInf.>= (i, lo) andalso IntInf.<= (i, hi)
    fun intinf_parts i =
      let fun bytes (m, acc) =
            if m = IntInf.fromInt 0 then String.implode (List.rev acc)
            else bytes (IntInf.div (m, byteBase), Char.chr (IntInf.toInt (IntInf.mod (m, byteBase))) :: acc)
          val s = bytes (IntInf.abs i, [])
      in intinf_check_bits (bitsOf s); (IntInf.< (i, IntInf.fromInt 0), s) end
    fun intinf_make (neg, s) =
      let val n = String.size s
          val () = if n > 0 andalso String.sub (s, n - 1) = #"\000" then raise Fail "noncanonical magnitude" else ()
          val () = intinf_check_bits (bitsOf s)
          fun loop (i, acc) =
            if i < 0 then acc
            else loop (i - 1, IntInf.+ (IntInf.* (acc, byteBase), IntInf.fromInt (Char.ord (String.sub (s, i)))))
          val m = loop (n - 1, IntInf.fromInt 0)
      in if neg then IntInf.~ m else m end
  end

  (* Packed storage, independently of the runtime's C implementation. A
     narrow host's IntInf kernel requests 15-bit digits, a wide one 30. *)
  fun intinf_width bits = if bits = 15 orelse bits = 30 then () else raise Fail "invalid limb width"
  fun intinf_storage_power k = if k = 0 then 1 else 2 * intinf_storage_power (k-1)
  fun intinf_unpack (s,bits) =
    let val () = intinf_width bits
        val n = String.size s
        val count = (n div bits)*8 + ((n mod bits)*8+bits-1) div bits
        val a = array_new(count,0)
        fun loop(i,j,v,k) =
          if i = n then (if k = 0 then () else Array.update(a,j,v))
          else let val c = Char.ord(String.sub(s,i))
                   val remaining = bits-k
               in if remaining <= 8 then
                    let val split = intinf_storage_power remaining
                    in Array.update(a,j,v+(c mod split)*intinf_storage_power k);
                       loop(i+1,j+1,c div split,8-remaining) end
                  else loop(i+1,j,v+c*intinf_storage_power k,k+8)
               end
        val () = loop(0,0,0,0)
    in a end
  fun intinf_pack (a,n,bits) =
    let val () = intinf_width bits
        val () = if n < 0 orelse n > Array.length a then raise Fail "invalid limb count" else ()
        val half = intinf_storage_power (bits-1)
        fun checked i = if i = n then () else
          if Array.sub(a,i) < 0 orelse Array.sub(a,i) div half >= 2 then raise Fail "invalid limb"
          else checked(i+1)
        val () = checked 0
        fun trim n = if n > 0 andalso Array.sub(a,n-1) = 0 then trim(n-1) else n
        val n = trim n
        val size = (n div 8)*bits + ((n mod 8)*bits+7) div 8
        val out = bytes_new(size,0)
        fun loop(i,j,v,k,d,left) =
          if k = 8 then (Word8Array.update(out,j,Word8.fromInt v); loop(i,j+1,0,0,d,left))
          else if left > 0 then
            let val take = Int.min(8-k,left)
                val split = intinf_storage_power take
            in loop(i,j,v+(d mod split)*intinf_storage_power k,k+take,d div split,left-take) end
          else if i = n then
            if v = 0 then j else (Word8Array.update(out,j,Word8.fromInt v); j+1)
          else loop(i+1,j,v,k,Array.sub(a,i),bits)
        val used = loop(0,0,0,0,0,0)
        fun top j = if j > 0 andalso Word8Array.sub(out,j-1) = 0w0 then top(j-1) else j
    in bytes_extract(out,0,top used) end

  (* ---- what the host's Posix may lack ----
     MLKit 4.7.25 leaves out of its Posix FileSys.utime, the times of
     FileSys.ST, IO.fsync and the locks of IO. Each is defined here, and the
     host's own structure, opened after the default, takes its place where
     the host has it, so nothing changes on a host that has them. The
     default fails with ENOSYS, except that utime with the two times the same
     is OS.FileSys.setTime, which sets both; posix_stat gives ~1 for a time
     the host cannot tell, and os_mod_time takes OS.FileSys.modTime. *)
  structure Posix =
  struct
    open Posix
    fun lacks name = raise OS.SysErr (name ^ ": not in the host's Posix", SOME Posix.Error.nosys)
    structure FileSys =
    struct
      fun utime (path, NONE) = OS.FileSys.setTime (path, NONE)
        | utime (path, SOME {actime, modtime}) =
          if Time.compare (actime, modtime) = EQUAL then OS.FileSys.setTime (path, SOME modtime)
          else lacks "utime"
      open Posix.FileSys
      structure ST =
      struct
        fun atime (_ : Posix.FileSys.ST.stat) : Time.time = lacks "ST.atime"
        fun mtime (_ : Posix.FileSys.ST.stat) : Time.time = lacks "ST.mtime"
        fun ctime (_ : Posix.FileSys.ST.stat) : Time.time = lacks "ST.ctime"
        open Posix.FileSys.ST
      end
    end
    structure IO =
    struct
      fun fsync (_ : Posix.IO.file_desc) : unit = lacks "fsync"
      structure FLock =
      struct
        type flock = {ltype : Posix.IO.lock_type, whence : Posix.IO.whence, start : Position.int,
                      len : Position.int, pid : Posix.Process.pid option}
        fun flock (l : flock) = l
        fun ltype (l : flock) = #ltype l
        fun whence (l : flock) = #whence l
        fun start (l : flock) = #start l
        fun len (l : flock) = #len l
        fun pid (l : flock) = #pid l
      end
      fun getlk (_ : Posix.IO.file_desc, _ : FLock.flock) : FLock.flock = lacks "getlk"
      fun setlk (_ : Posix.IO.file_desc, _ : FLock.flock) : FLock.flock = lacks "setlk"
      fun setlkw (_ : Posix.IO.file_desc, _ : FLock.flock) : FLock.flock = lacks "setlkw"
      open Posix.IO
    end
  end

  (* ---- standard streams and the process ---- *)
  val print = TextIO.print
  fun print_err s = (TextIO.output (TextIO.stdErr, s); TextIO.flushOut TextIO.stdErr)
  fun flush_out () = TextIO.flushOut TextIO.stdOut
  fun input_line () = TextIO.inputLine TextIO.stdIn
  fun input_all () = TextIO.inputAll TextIO.stdIn
  (* what the streams of the library hold is written as the program ends,
     which atExit does but for posix_exit: file_buffer below *)
  val buffersWritten : (unit -> unit) ref = ref (fn () => ())
  (* OS.Process.exit flushes the host's streams but knows two statuses only,
     and the number of failure is the host's: MLKit's is ~1, an exit status
     of 255. The others end as posix_exit does, once stdout is flushed. *)
  fun exit 0 = OS.Process.exit OS.Process.success
    | exit n =
      (!buffersWritten (); TextIO.flushOut TextIO.stdOut; Posix.Process.exit (Word8.fromInt n))
  fun posix_exit n = Posix.Process.exit (Word8.fromInt n)
  val command_args = CommandLine.arguments
  val command_name = CommandLine.name

  (* ---- files: handles 0-2 are the standard streams; the others are file
     descriptors of the host, used through Posix.IO so that the stream layer
     of the host, which the suite tests as well, plays no part ---- *)
  structure FS = Posix.FileSys
  datatype file =
      Reader of {fd : Posix.IO.file_desc, buf : string ref, pos : int ref, eof : bool ref, taken : int ref}
    | Writer of Posix.IO.file_desc
  val files : (int * file) list ref = ref []
  val next = ref 3
  val lastError = ref ""
  val lastErrno = ref 0
  val rw = FS.S.flags [FS.S.irusr, FS.S.iwusr, FS.S.irgrp, FS.S.iwgrp, FS.S.iroth, FS.S.iwoth]

  fun noteError (SOME e) = lastErrno := SysWord.toInt (Posix.Error.toWord e)
    | noteError NONE = if !lastErrno = 0 then lastErrno := ~1 else ()   (* (0 says that nothing failed) *)

  fun lookup h =
    let fun go [] = NONE
          | go ((h', f) :: rest) = if h = h' then SOME f else go rest
    in go (!files) end

  fun file_open (name, mode) =
    let
      val f = case mode of
                0 => Reader {fd = FS.openf (name, FS.O_RDONLY, FS.O.flags []),
                             buf = ref "", pos = ref 0, eof = ref false, taken = ref 0}
              | 1 => Writer (FS.createf (name, FS.O_WRONLY, FS.O.trunc, rw))
              | _ => Writer (FS.createf (name, FS.O_WRONLY, FS.O.append, rw))
      val h = !next
    in next := h + 1; files := (h, f) :: !files; SOME h end
    handle OS.SysErr (msg, e) => (lastError := msg; noteError e; NONE)

  (* the buffers of the library's streams: the first !waiting bytes of an
     array wait to be written, and what the system does not take stays *)
  val buffers : (int * (bytearray * int ref)) list ref = ref []
  fun written h =
    case (List.find (fn (h', _) => h = h') (!buffers), lookup h) of
      (SOME (_, (array, waiting)), SOME (Writer fd)) =>
        while !waiting > 0 do
          let val k = Posix.IO.writeArr (fd, Word8ArraySlice.slice (array, 0, SOME (!waiting)))
          in
            Word8ArraySlice.copy {src = Word8ArraySlice.slice (array, k, SOME (!waiting - k)), dst = array, di = 0};
            waiting := !waiting - k
          end
    | _ => ()
  val () = buffersWritten := (fn () => List.app (fn (h, _) => written h handle OS.SysErr _ => ()) (!buffers))
  (* (the last says how much of the array a stream fills without looking
     further: it stays as the library made it, for a host spawns no fiber) *)
  fun file_buffer (h, array, waiting, _ : int ref) =
    (if null (!buffers) then OS.Process.atExit (fn () => !buffersWritten ()) else ();
     buffers := (h, (array, waiting)) :: !buffers)

  (* false where the system's close fails, its error kept; the handle is
     gone either way *)
  fun file_close h =
    let
      fun forget () =
        (files := List.filter (fn (h', _) => h' <> h) (!files);
         buffers := List.filter (fn (h', _) => h' <> h) (!buffers))
    in
      let val unwritten = (written h; NONE) handle OS.SysErr e => SOME e
      in
        (case lookup h of
           SOME (Reader {fd, ...}) => Posix.IO.close fd
         | SOME (Writer fd) => Posix.IO.close fd
         | NONE => ());
        forget ();
        case unwritten of NONE => true | SOME e => raise OS.SysErr e
      end
      handle OS.SysErr (msg, e) => (forget (); lastError := msg; noteError e; false)
    end

  fun writeAll (fd, s) =
    let
      val bytes = Byte.stringToBytes s
      fun go i =
        if i >= Word8Vector.length bytes then ()
        else go (i + Posix.IO.writeVec (fd, Word8VectorSlice.slice (bytes, i, NONE)))
    in go 0 end

  fun file_write (1, s) = (TextIO.output (TextIO.stdOut, s); true)
    | file_write (2, s) = (TextIO.output (TextIO.stdErr, s); true)
    | file_write (h, s) =
      (case lookup h of
         SOME (Writer fd) => (writeAll (fd, s); true)
       | _ => (lastError := OS.errorMsg Posix.Error.badf; noteError (SOME Posix.Error.badf); false))
      handle OS.SysErr (msg, e) => (lastError := msg; noteError e; false)
  fun file_write_char (h, c) = file_write (h, String.str c)

  (* false where the system's flush fails (a full device), its error kept;
     a file has what its stream holds to write (file_buffer) *)
  fun flushed s =
    (TextIO.flushOut s; true)
    handle IO.Io {cause = OS.SysErr (msg, e), ...} => (lastError := msg; noteError e; false)
  fun file_flush 1 = flushed TextIO.stdOut
    | file_flush 2 = flushed TextIO.stdErr
    | file_flush h = (written h; true) handle OS.SysErr (msg, e) => (lastError := msg; noteError e; false)

  (* fill: append what the file has to the buffer; false when it has nothing
     more for now. A file may grow after it has been read to its end, so this
     tries again every time. *)
  fun fill {fd, buf, pos, eof, taken} =
    let val more = Byte.bytesToString (Posix.IO.readVec (fd, 65536))
    in
      if more = "" then (eof := true; false)
      else (buf := String.extract (!buf, !pos, NONE) ^ more; pos := 0; eof := false;
            taken := !taken + String.size more; true)
    end

  fun readLine (r as {buf, pos, ...}
                : {fd : Posix.IO.file_desc, buf : string ref, pos : int ref, eof : bool ref, taken : int ref}) =
    let
      val s = !buf
      val start = !pos
      fun find i =
        if i >= size s then NONE else if String.sub (s, i) = #"\n" then SOME i else find (i + 1)
    in
      case find start of
        SOME i => (pos := i + 1; SOME (String.substring (s, start, i + 1 - start)))
      | NONE =>
          if fill r then readLine r
          else if start >= size s then NONE
          else (pos := size s; SOME (String.extract (s, start, NONE) ^ "\n"))
    end

  fun file_read_line 0 = TextIO.inputLine TextIO.stdIn
    | file_read_line h =
      (case lookup h of SOME (Reader r) => readLine r | _ => NONE)

  (* at most n bytes, "" at end of file *)
  fun file_read_vec (0, n) = (lastErrno := 0; TextIO.inputN (TextIO.stdIn, n))
    | file_read_vec (h, n) =
      if n < 0 then raise Size
      else
        (case lookup h of
           SOME (Reader (r as {buf, pos, ...})) =>
             let
               val () = lastErrno := 0
               val buffered = String.size (!buf) - !pos
               val () = if buffered <= 0 then ignore (fill r) handle OS.SysErr (msg, e) => (lastError := msg; noteError e) else ()
               val have = String.size (!buf) - !pos
               val k = if n < have then n else have
               val s = String.substring (!buf, !pos, k)
             in pos := !pos + k; s end
         | _ => (lastErrno := 0; ""))

  (* What a seekable file has left; ~1 for anything else. The position is
     counted here and the size comes from fstat, because Poly/ML 5.7.1
     answers every lseek with 0. *)
  fun file_avail 0 = ~1
    | file_avail h =
      (case lookup h of
         SOME (Reader {fd, buf, pos, taken, ...}) =>
           (let
              val buffered = String.size (!buf) - !pos
              val theEnd = Position.toInt (Posix.FileSys.ST.size (Posix.FileSys.fstat fd))
            in buffered + theEnd - !taken end
            handle OS.SysErr _ => ~1)
       | _ => 0)

  (* The position of a file: for a reader what it has taken from the file
     less what it holds, for a writer the descriptor's; ~1 for the standard
     handles, which the shim reaches through the host's streams. *)
  fun file_tell h =
    (case lookup h of
       SOME (Reader {buf, pos, taken, ...}) => !taken - (String.size (!buf) - !pos)
     | SOME (Writer fd) => Position.toInt (Posix.IO.lseek (fd, Position.fromInt 0, Posix.IO.SEEK_CUR))
     | NONE => ~1)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun file_seek (h, p) =
    (written h;
     case lookup h of
       SOME (Reader {fd, buf, pos, eof, taken}) =>
         (ignore (Posix.IO.lseek (fd, Position.fromInt p, Posix.IO.SEEK_SET));
          buf := ""; pos := 0; eof := false; taken := p; 0)
     | SOME (Writer fd) => (ignore (Posix.IO.lseek (fd, Position.fromInt p, Posix.IO.SEEK_SET)); 0)
     | NONE => ~1)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun file_read_all 0 = TextIO.inputAll TextIO.stdIn
    | file_read_all h =
      (case lookup h of
         SOME (Reader {fd, buf, pos, eof, taken}) =>
           let
             val buffered = String.extract (!buf, !pos, NONE)
             fun go acc =
               let val more = Byte.bytesToString (Posix.IO.readVec (fd, 65536))
               in
                 if more = "" then (eof := true; String.concat (List.rev acc))
                 else (taken := !taken + String.size more; go (more :: acc))
               end
           in buf := ""; pos := 0; go [buffered] end
       | _ => "")

  fun file_error () = !lastError
  fun file_errno () = !lastErrno

  (* ---- the system layer, on the host's Posix, Date and Timer ----
     The VM numbers the errors of the system the way the C library does,
     which is what Posix.Error holds too; its names are the lower-case tails
     of the C ones. *)
  fun sys_errno () = !lastErrno
  fun errorOf e = Posix.Error.fromWord (SysWord.fromInt e)
  fun sys_error_msg e = Posix.Error.errorMsg (errorOf e)
  (* The C name of the host's name of an error, and the reverse: E2BIG is
     toobig, the others are the C name in lower case without the E. *)
  fun cNameOf "toobig" = "E2BIG"
    | cNameOf name = "E" ^ String.map Char.toUpper name
  fun hostNameOf "E2BIG" = SOME "toobig"
    | hostNameOf name =
      if String.size name < 2 orelse String.sub (name, 0) <> #"E" then NONE
      else SOME (String.map Char.toLower (String.extract (name, 1, NONE)))
  fun sys_error_of_name name =
    case Option.mapPartial Posix.Error.syserror (hostNameOf name) of
      SOME e => SysWord.toInt (Posix.Error.toWord e)
    | NONE => ~1
  (* "" for a number without a name, for which MLton and Poly/ML make one up
     that is not read back; ~1 is what reading none back gives. *)
  fun sys_error_name e =
    let val name = cNameOf (Posix.Error.errorName (errorOf e))
    in if e <> ~1 andalso sys_error_of_name name = e then name else "" end

  fun time_now () = Int.fromLarge (Time.toMicroseconds (Time.now ()))
  (* The processor times count from the start of the process, so they are
     read against totalCPUTimer (), asked for anew at every reading and
     never kept in a val. SML/NJ's totalCPUTimer () returns the readings its
     runtime took when the process started, as a value, and takes them again
     whenever a heap image is resumed (resetTimers, run at AtInit). The xc1
     configurations save the library, this file with it, in an image and
     start each test from it: a timer kept in a val here would be that of
     the process that saved the image, and a test would read its own
     getrusage against another process's, which can come out negative
     (Timer.totalCPUTimer/non-negative and /includes-earlier-computation
     failed so, now and then). *)
  fun cpu () = Timer.totalCPUTimer ()
  fun time_user () = Int.fromLarge (Time.toMicroseconds (#usr (Timer.checkCPUTimer (cpu ()))))
  fun time_sys () = Int.fromLarge (Time.toMicroseconds (#sys (Timer.checkCPUTimer (cpu ()))))
  (* the host's own collector, where it accounts for one; SML/NJ 110.99.9
     counts it twice in time_user (docs/bugreport/smlnj/Timer.checkCPUTimer) *)
  fun time_gc_user () = Int.fromLarge (Time.toMicroseconds (#usr (#gc (Timer.checkCPUTimes (cpu ())))))
  fun time_gc_sys () = Int.fromLarge (Time.toMicroseconds (#sys (#gc (Timer.checkCPUTimes (cpu ())))))
  (* At least n microseconds, as the VM waits: Poly/ML 5.9.2 can return a
     little early, so sleep again for what is left. *)
  fun time_sleep n =
    if n <= 0 then ()
    else
      let
        val until = Time.+ (Time.now (), Time.fromMicroseconds (Int.toLarge n))
        fun go () =
          let val now = Time.now ()
          in if Time.< (now, until) then (OS.Process.sleep (Time.- (until, now)); go ()) else () end
      in go () end

  val months = [Date.Jan, Date.Feb, Date.Mar, Date.Apr, Date.May, Date.Jun,
                Date.Jul, Date.Aug, Date.Sep, Date.Oct, Date.Nov, Date.Dec]
  val weekdays = [Date.Sun, Date.Mon, Date.Tue, Date.Wed, Date.Thu, Date.Fri, Date.Sat]
  fun indexOf (x, l) =
    let fun go (k, y :: rest) = if y = x then k else go (k + 1, rest) | go (_, []) = 0
    in go (0, l) end

  fun partsOf d =
    [Date.second d, Date.minute d, Date.hour d, Date.day d, indexOf (Date.month d, months),
     Date.year d - 1900, indexOf (Date.weekDay d, weekdays), Date.yearDay d,
     case Date.isDst d of NONE => ~1 | SOME true => 1 | SOME false => 0]

  fun dateOf (parts, local') =
    case parts of
      sec :: min :: hr :: mday :: mon :: yr :: _ =>
        Date.date {year = yr + 1900, month = List.nth (months, if mon < 0 then 0 else if mon > 11 then 11 else mon),
                   day = mday, hour = hr, minute = min, second = sec,
                   offset = if local' = 1 then NONE else SOME Time.zeroTime}
    | _ => raise Fail "dateOf"

  fun date_parts (seconds, local') =
    partsOf ((if local' = 1 then Date.fromTimeLocal else Date.fromTimeUniv) (Time.fromSeconds (Int.toLarge seconds)))
    handle _ => []

  fun date_seconds (parts, local') =
    let
      val t = Int.fromLarge (Time.toSeconds (Date.toTime (dateOf (parts, local'))))
      val back = (if local' = 1 then Date.fromTimeLocal else Date.fromTimeUniv) (Time.fromSeconds (Int.toLarge t))
    in t :: partsOf back end
    handle _ => []

  (* how far local time is ahead of UTC *)
  fun date_offset (seconds : int) =
    let
      val t = Time.fromSeconds (Int.toLarge seconds)
      val asLocal = Date.fromTimeLocal t
      val asUtc = Date.fromTimeUniv t
      fun minutesOf d = ((Date.yearDay d * 24 + Date.hour d) * 60 + Date.minute d)
      val difference = minutesOf asLocal - minutesOf asUtc
      (* a day may separate them at the turn of a year *)
      val difference = if difference > 720 then difference - 1440
                       else if difference < ~720 then difference + 1440 else difference
    in difference * 60 end
    handle _ => raise Domain

  (* Piece by piece between the NULs, at which the host's strftime stops, and
     an empty one is itself: Poly/ML's Date.fmt "" raises Date. *)
  fun date_format (format, parts, local') =
    let
      val date = dateOf (parts, local')
      fun piece "" = ""
        | piece format = Date.fmt format date
    in String.concatWith "\000" (List.map piece (String.fields (fn c => c = #"\000") format)) end

  (* The status of the host's OS.Process.system is abstract; Posix.Process
     opens it, which is cheaper and safer than running the command here. *)
  fun os_system command =
    case Posix.Process.fromStatus (OS.Process.system command) of
      Posix.Process.W_EXITED => 0
    | Posix.Process.W_EXITSTATUS w => Word8.toInt w
    | Posix.Process.W_SIGNALED sg => 256 + SysWord.toInt (Posix.Signal.toWord sg)
    | Posix.Process.W_STOPPED sg => 512 + SysWord.toInt (Posix.Signal.toWord sg)
  fun os_getenv name =
    (lastErrno := 0; OS.Process.getEnv name)
    handle OS.SysErr (_, e) => (noteError e; NONE)

  (* ---- the file system, on the host's Posix ---- *)
  fun noted f = (f (); 0) handle OS.SysErr (_, e) => (noteError e; ~1)
  fun notedValue (f, onFailure) = f () handle OS.SysErr (_, e) => (noteError e; onFailure)

  val rwx = Posix.FileSys.S.flags [Posix.FileSys.S.irwxu, Posix.FileSys.S.irwxg, Posix.FileSys.S.irwxo]
  fun os_mkdir path = noted (fn () => Posix.FileSys.mkdir (path, rwx))
  fun os_rmdir path = noted (fn () => Posix.FileSys.rmdir path)
  fun os_chdir path = noted (fn () => Posix.FileSys.chdir path)
  fun os_getcwd () = notedValue (Posix.FileSys.getcwd, "")
  fun os_remove path = noted (fn () => Posix.FileSys.unlink path)
  fun os_rename (from, to) = noted (fn () => Posix.FileSys.rename {old = from, new = to})

  fun os_access (path, flags, _) =
    let
      fun bit (k, m) = if Int.rem (Int.quot (flags, k), 2) = 1 then [m] else []
      val modes = bit (1, Posix.FileSys.A_READ) @ bit (2, Posix.FileSys.A_WRITE) @ bit (4, Posix.FileSys.A_EXEC)
    in if Posix.FileSys.access (path, modes) then 1 else 0 end
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun kindOf st =
    if Posix.FileSys.ST.isReg st then 0
    else if Posix.FileSys.ST.isDir st then 1
    else if Posix.FileSys.ST.isLink st then 2
    else 3
  fun os_file_kind path = notedValue (fn () => kindOf (Posix.FileSys.stat path), ~1)
  fun os_link_kind path = notedValue (fn () => kindOf (Posix.FileSys.lstat path), ~1)
  fun os_file_size path =
    notedValue (fn () => Position.toInt (Posix.FileSys.ST.size (Posix.FileSys.stat path)), ~1)
  fun os_mod_time path =
    notedValue (fn () =>
      let
        val t = Posix.FileSys.ST.mtime (Posix.FileSys.stat path)
                handle e as OS.SysErr (_, SOME err) =>
                  if err = Posix.Error.nosys then OS.FileSys.modTime path else raise e
      in Int.fromLarge (Time.toSeconds t) end, valOf Int.minInt)
  fun os_set_time (path, seconds, now) =
    noted (fn () =>
      Posix.FileSys.utime (path, if now = 1 then NONE
                                 else SOME {actime = Time.fromSeconds (Int.toLarge seconds),
                                            modtime = Time.fromSeconds (Int.toLarge seconds)}))
  fun os_read_link path = notedValue (fn () => Posix.FileSys.readlink path, "")
  fun os_real_path path = notedValue (fn () => OS.FileSys.fullPath path, "")
  fun os_tmp_name () = OS.FileSys.tmpName ()
  fun os_file_id path =
    notedValue (fn () =>
      let val st = Posix.FileSys.stat path
      in [SysWord.toInt (Posix.FileSys.devToWord (Posix.FileSys.ST.dev st)),
          SysWord.toInt (Posix.FileSys.inoToWord (Posix.FileSys.ST.ino st))] end, [])

  (* The directory streams the library holds by number. *)
  val dirs : (int * Posix.FileSys.dirstream option ref) list ref = ref []
  val nextDir = ref 0
  fun dirOf n =
    let fun go [] = NONE | go ((k, d) :: rest) = if k = n then SOME d else go rest
    in go (!dirs) end

  fun os_open_dir path =
    (let
       val d = Posix.FileSys.opendir path
       val n = !nextDir
     in nextDir := n + 1; dirs := (n, ref (SOME d)) :: !dirs; n end)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun os_read_dir n =
    case dirOf n of
      SOME (ref (SOME d)) => Posix.FileSys.readdir d
    | _ => NONE

  fun os_rewind_dir n =
    case dirOf n of
      SOME (ref (SOME d)) => (Posix.FileSys.rewinddir d; 0)
    | _ => ~1

  fun os_close_dir n =
    case dirOf n of
      SOME (r as ref (SOME d)) => (Posix.FileSys.closedir d; r := NONE; 0)
    | _ => ~1

  (* ---- descriptors ---- *)
  fun fdOf (n : int) = Posix.FileSys.wordToFD (SysWord.fromInt n)
  fun fdNum fd = SysWord.toInt (Posix.FileSys.fdToWord fd)

  fun descriptorOf h =
    case lookup h of
      SOME (Reader {fd, ...}) => SOME fd
    | SOME (Writer fd) => SOME fd
    | NONE => NONE

  (* An iodesc is the host's descriptor, as it is the system's on the VM. *)
  fun file_descriptor h =
    case descriptorOf h of
      SOME fd => fdNum fd
    | NONE => if h >= 0 andalso h <= 2 then h else ~1

  fun os_desc_kind n =
        notedValue (fn () =>
          let val st = Posix.FileSys.fstat (fdOf n)
          in
            if Posix.ProcEnv.isatty (fdOf n) then 3
            else if Posix.FileSys.ST.isReg st then 0
            else if Posix.FileSys.ST.isDir st then 1
            else if Posix.FileSys.ST.isLink st then 2
            else if Posix.FileSys.ST.isFIFO st then 4
            else if Posix.FileSys.ST.isSock st then 5
            else 6
          end, ~1)

  (* The host has no poll of its own, so a file is taken to be ready, which
     is what poll says of a regular file. *)
  fun os_poll (handles, events, _) =
    List.map (fn e => e) events

  (* ---- POSIX, on the host's own Posix ----
     The named constants come from the host's structures, so that the same
     library sees the same numbers it would on the VM. *)
  local
    structure PF = Posix.FileSys
    structure PE = Posix.Error
    structure PS = Posix.Signal
    fun ofWord w = SysWord.toInt w
  in
    val constants =
      [("O_APPEND", ofWord (PF.O.toWord PF.O.append)), ("O_EXCL", ofWord (PF.O.toWord PF.O.excl)),
       ("O_NOCTTY", ofWord (PF.O.toWord PF.O.noctty)), ("O_NONBLOCK", ofWord (PF.O.toWord PF.O.nonblock)),
       ("O_SYNC", ofWord (PF.O.toWord PF.O.sync)), ("O_TRUNC", ofWord (PF.O.toWord PF.O.trunc)),
       ("O_RDONLY", 0), ("O_WRONLY", 1), ("O_RDWR", 2), ("O_CREAT", 64),
       ("S_IRUSR", ofWord (PF.S.toWord PF.S.irusr)), ("S_IWUSR", ofWord (PF.S.toWord PF.S.iwusr)),
       ("S_IXUSR", ofWord (PF.S.toWord PF.S.ixusr)), ("S_IRWXU", ofWord (PF.S.toWord PF.S.irwxu)),
       ("S_IRGRP", ofWord (PF.S.toWord PF.S.irgrp)), ("S_IWGRP", ofWord (PF.S.toWord PF.S.iwgrp)),
       ("S_IXGRP", ofWord (PF.S.toWord PF.S.ixgrp)), ("S_IRWXG", ofWord (PF.S.toWord PF.S.irwxg)),
       ("S_IROTH", ofWord (PF.S.toWord PF.S.iroth)), ("S_IWOTH", ofWord (PF.S.toWord PF.S.iwoth)),
       ("S_IXOTH", ofWord (PF.S.toWord PF.S.ixoth)), ("S_IRWXO", ofWord (PF.S.toWord PF.S.irwxo)),
       ("S_ISUID", ofWord (PF.S.toWord PF.S.isuid)), ("S_ISGID", ofWord (PF.S.toWord PF.S.isgid)),
       ("SIGABRT", ofWord (PS.toWord PS.abrt)), ("SIGALRM", ofWord (PS.toWord PS.alrm)),
       ("SIGBUS", ofWord (PS.toWord PS.bus)), ("SIGCHLD", ofWord (PS.toWord PS.chld)),
       ("SIGCONT", ofWord (PS.toWord PS.cont)), ("SIGFPE", ofWord (PS.toWord PS.fpe)),
       ("SIGHUP", ofWord (PS.toWord PS.hup)), ("SIGILL", ofWord (PS.toWord PS.ill)),
       ("SIGINT", ofWord (PS.toWord PS.int)), ("SIGKILL", ofWord (PS.toWord PS.kill)),
       ("SIGPIPE", ofWord (PS.toWord PS.pipe)), ("SIGQUIT", ofWord (PS.toWord PS.quit)),
       ("SIGSEGV", ofWord (PS.toWord PS.segv)), ("SIGSTOP", ofWord (PS.toWord PS.stop)),
       ("SIGTERM", ofWord (PS.toWord PS.term)), ("SIGTSTP", ofWord (PS.toWord PS.tstp)),
       ("SIGTTIN", ofWord (PS.toWord PS.ttin)), ("SIGTTOU", ofWord (PS.toWord PS.ttou)),
       ("SIGUSR1", ofWord (PS.toWord PS.usr1)), ("SIGUSR2", ofWord (PS.toWord PS.usr2)),
       ("SEEK_SET", 0), ("SEEK_CUR", 1), ("SEEK_END", 2),
       ("F_DUPFD", 0), ("F_GETFD", 1), ("F_SETFD", 2), ("F_GETFL", 3), ("F_SETFL", 4),
       ("FD_CLOEXEC", ofWord (Posix.IO.FD.toWord Posix.IO.FD.cloexec)),
       ("F_GETLK", 5), ("F_SETLK", 6), ("F_SETLKW", 7), ("F_RDLCK", 0), ("F_WRLCK", 1), ("F_UNLCK", 2),
       ("WNOHANG", 1), ("WUNTRACED", 2),
       (* the sockets fail with ENOSYS, but their families and types are
          values of the library all the same *)
       ("AF_UNIX", 1), ("AF_INET", 2), ("AF_INET6", 10), ("SOCK_STREAM", 1), ("SOCK_DGRAM", 2), ("SOL_SOCKET", 1),
       ("SO_DEBUG", 1), ("SO_REUSEADDR", 2), ("SO_TYPE", 3), ("SO_ERROR", 4), ("SO_DONTROUTE", 5),
       ("SO_BROADCAST", 6), ("SO_SNDBUF", 7), ("SO_RCVBUF", 8), ("SO_KEEPALIVE", 9), ("SO_OOBINLINE", 10),
       ("SO_LINGER", 13), ("MSG_OOB", 1), ("MSG_PEEK", 2), ("MSG_DONTROUTE", 4),
       ("SHUT_RD", 0), ("SHUT_WR", 1), ("SHUT_RDWR", 2), ("IPPROTO_TCP", 6), ("TCP_NODELAY", 1),
       (* the terminal: the flags, indices and speeds are the host's; the
          actions of TC are abstract on the hosts, so they are Linux's *)
       ("BRKINT", ofWord (Posix.TTY.I.toWord Posix.TTY.I.brkint)),
       ("ICRNL", ofWord (Posix.TTY.I.toWord Posix.TTY.I.icrnl)),
       ("IGNBRK", ofWord (Posix.TTY.I.toWord Posix.TTY.I.ignbrk)),
       ("IGNCR", ofWord (Posix.TTY.I.toWord Posix.TTY.I.igncr)),
       ("IGNPAR", ofWord (Posix.TTY.I.toWord Posix.TTY.I.ignpar)),
       ("INLCR", ofWord (Posix.TTY.I.toWord Posix.TTY.I.inlcr)),
       ("INPCK", ofWord (Posix.TTY.I.toWord Posix.TTY.I.inpck)),
       ("ISTRIP", ofWord (Posix.TTY.I.toWord Posix.TTY.I.istrip)),
       ("IXOFF", ofWord (Posix.TTY.I.toWord Posix.TTY.I.ixoff)),
       ("IXON", ofWord (Posix.TTY.I.toWord Posix.TTY.I.ixon)),
       ("PARMRK", ofWord (Posix.TTY.I.toWord Posix.TTY.I.parmrk)),
       ("OPOST", ofWord (Posix.TTY.O.toWord Posix.TTY.O.opost)),
       ("CLOCAL", ofWord (Posix.TTY.C.toWord Posix.TTY.C.clocal)),
       ("CREAD", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cread)),
       ("CS5", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cs5)),
       ("CS6", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cs6)),
       ("CS7", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cs7)),
       ("CS8", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cs8)),
       ("CSIZE", ofWord (Posix.TTY.C.toWord Posix.TTY.C.csize)),
       ("CSTOPB", ofWord (Posix.TTY.C.toWord Posix.TTY.C.cstopb)),
       ("HUPCL", ofWord (Posix.TTY.C.toWord Posix.TTY.C.hupcl)),
       ("PARENB", ofWord (Posix.TTY.C.toWord Posix.TTY.C.parenb)),
       ("PARODD", ofWord (Posix.TTY.C.toWord Posix.TTY.C.parodd)),
       ("ECHO", ofWord (Posix.TTY.L.toWord Posix.TTY.L.echo)),
       ("ECHOE", ofWord (Posix.TTY.L.toWord Posix.TTY.L.echoe)),
       ("ECHOK", ofWord (Posix.TTY.L.toWord Posix.TTY.L.echok)),
       ("ECHONL", ofWord (Posix.TTY.L.toWord Posix.TTY.L.echonl)),
       ("ICANON", ofWord (Posix.TTY.L.toWord Posix.TTY.L.icanon)),
       ("IEXTEN", ofWord (Posix.TTY.L.toWord Posix.TTY.L.iexten)),
       ("ISIG", ofWord (Posix.TTY.L.toWord Posix.TTY.L.isig)),
       ("NOFLSH", ofWord (Posix.TTY.L.toWord Posix.TTY.L.noflsh)),
       ("TOSTOP", ofWord (Posix.TTY.L.toWord Posix.TTY.L.tostop)),
       ("VEOF", Posix.TTY.V.eof),
       ("VEOL", Posix.TTY.V.eol),
       ("VERASE", Posix.TTY.V.erase),
       ("VINTR", Posix.TTY.V.intr),
       ("VKILL", Posix.TTY.V.kill),
       ("VMIN", Posix.TTY.V.min),
       ("VQUIT", Posix.TTY.V.quit),
       ("VSUSP", Posix.TTY.V.susp),
       ("VTIME", Posix.TTY.V.time),
       ("VSTART", Posix.TTY.V.start),
       ("VSTOP", Posix.TTY.V.stop),
       ("NCCS", Posix.TTY.V.nccs),
       ("B0", ofWord (Posix.TTY.speedToWord Posix.TTY.b0)),
       ("B50", ofWord (Posix.TTY.speedToWord Posix.TTY.b50)),
       ("B75", ofWord (Posix.TTY.speedToWord Posix.TTY.b75)),
       ("B110", ofWord (Posix.TTY.speedToWord Posix.TTY.b110)),
       ("B134", ofWord (Posix.TTY.speedToWord Posix.TTY.b134)),
       ("B150", ofWord (Posix.TTY.speedToWord Posix.TTY.b150)),
       ("B200", ofWord (Posix.TTY.speedToWord Posix.TTY.b200)),
       ("B300", ofWord (Posix.TTY.speedToWord Posix.TTY.b300)),
       ("B600", ofWord (Posix.TTY.speedToWord Posix.TTY.b600)),
       ("B1200", ofWord (Posix.TTY.speedToWord Posix.TTY.b1200)),
       ("B1800", ofWord (Posix.TTY.speedToWord Posix.TTY.b1800)),
       ("B2400", ofWord (Posix.TTY.speedToWord Posix.TTY.b2400)),
       ("B4800", ofWord (Posix.TTY.speedToWord Posix.TTY.b4800)),
       ("B9600", ofWord (Posix.TTY.speedToWord Posix.TTY.b9600)),
       ("B19200", ofWord (Posix.TTY.speedToWord Posix.TTY.b19200)),
       ("B38400", ofWord (Posix.TTY.speedToWord Posix.TTY.b38400)),
       ("TCSANOW", 0),
       ("TCSADRAIN", 1),
       ("TCSAFLUSH", 2),
       ("TCOOFF", 0),
       ("TCOON", 1),
       ("TCIOFF", 2),
       ("TCION", 3),
       ("TCIFLUSH", 0),
       ("TCOFLUSH", 1),
       ("TCIOFLUSH", 2)]

    fun posix_const name =
      let
        fun go [] =
            (case Option.mapPartial PE.syserror (hostNameOf name) of
               SOME e => ofWord (PE.toWord e)
             | NONE => ~1)
          | go ((n, v) :: rest) = if n = name then v else go rest
      in go constants end
  end

  (* The descriptors of the host are abstract; these hold the numbers. *)

  fun posix_fork (_ : unit -> unit) =
    case Posix.Process.fork () of
      NONE => 0
    | SOME pid => SysWord.toInt (Posix.Process.pidToWord pid)

  fun posix_exec (path, args, search) =
    ((if search = 1 then Posix.Process.execp (path, args)
      else Posix.Process.exec (path, args)); ~1)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_exece (path, args, env) =
    (Posix.Process.exece (path, args, env); ~1)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  (* fork, the descriptors onto 0, 1 and 2, exec, and 126 if that fails *)
  fun posix_spawn (path, args, env, flags, fds) =
    case Posix.Process.fork () of
      NONE =>
        ((List.app (fn (to, from) => if from >= 0 andalso from <> to
                                     then Posix.IO.dup2 {old = fdOf from, new = fdOf to} else ())
                   (ListPair.zip ([0, 1, 2], fds));
          if Int.rem (Int.quot (flags, 2), 2) = 1 then Posix.Process.exece (path, args, env)
          else if Int.rem (flags, 2) = 1 then Posix.Process.execp (path, args)
          else Posix.Process.exec (path, args))
         handle _ => ();
         Posix.Process.exit 0w126)
    | SOME pid => SysWord.toInt (Posix.Process.pidToWord pid)

  fun posix_waitpid (pid, flags) =
    let
      val arg = if pid = ~1 then Posix.Process.W_ANY_CHILD
                else if pid = 0 then Posix.Process.W_SAME_GROUP
                else if pid < 0 then Posix.Process.W_GROUP (Posix.Process.wordToPid (SysWord.fromInt (~pid)))
                else Posix.Process.W_CHILD (Posix.Process.wordToPid (SysWord.fromInt pid))
      (* WNOHANG (1) is waitpid_nh, WUNTRACED (2) is W.untraced *)
      val options = if Int.rem (Int.quot (flags, 2), 2) = 1 then [Posix.Process.W.untraced] else []
      val (got, status) =
        if Int.rem (flags, 2) = 1 then
          (case Posix.Process.waitpid_nh (arg, options) of
             SOME r => r
           | NONE => (Posix.Process.wordToPid 0w0, Posix.Process.W_EXITED))
        else Posix.Process.waitpid (arg, options)
      val number = SysWord.toInt (Posix.Process.pidToWord got)
    in
      case status of
        Posix.Process.W_EXITED => [number, 0, 0]
      | Posix.Process.W_EXITSTATUS w => [number, 0, Word8.toInt w]
      | Posix.Process.W_SIGNALED s => [number, 1, ofWordSignal s]
      | Posix.Process.W_STOPPED s => [number, 2, ofWordSignal s]
    end
    handle OS.SysErr (_, e) => (noteError e; [])
  and ofWordSignal s = SysWord.toInt (Posix.Signal.toWord s)

  fun posix_kill (pid, signal) =
    (Posix.Process.kill (if pid = 0 then Posix.Process.K_SAME_GROUP
                         else if pid < 0 then Posix.Process.K_GROUP (Posix.Process.wordToPid (SysWord.fromInt (~pid)))
                         else Posix.Process.K_PROC (Posix.Process.wordToPid (SysWord.fromInt pid)),
                        Posix.Signal.fromWord (SysWord.fromInt signal));
     0)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  (* what is left of the alarm in whole seconds, a part of one as one, as the
     system counts them: 0 would be no alarm *)
  fun posix_alarm n =
    Int.fromLarge ((Time.toMicroseconds (Posix.Process.alarm (Time.fromSeconds (Int.toLarge n))) + 999999) div 1000000)
  fun posix_pause () = (Posix.Process.pause (); 0)
  fun posix_getpid () = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
  fun posix_getppid () = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getppid ()))
  fun posix_getuid () = SysWord.toInt (Posix.ProcEnv.uidToWord (Posix.ProcEnv.getuid ()))
  fun posix_geteuid () = SysWord.toInt (Posix.ProcEnv.uidToWord (Posix.ProcEnv.geteuid ()))
  fun posix_getgid () = SysWord.toInt (Posix.ProcEnv.gidToWord (Posix.ProcEnv.getgid ()))
  fun posix_getegid () = SysWord.toInt (Posix.ProcEnv.gidToWord (Posix.ProcEnv.getegid ()))
  fun posix_setuid u = (Posix.ProcEnv.setuid (Posix.ProcEnv.wordToUid (SysWord.fromInt u)); 0)
                       handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_setgid g = (Posix.ProcEnv.setgid (Posix.ProcEnv.wordToGid (SysWord.fromInt g)); 0)
                       handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_getgroups () =
    List.map (fn g => SysWord.toInt (Posix.ProcEnv.gidToWord g)) (Posix.ProcEnv.getgroups ())
    handle OS.SysErr (_, e) => (noteError e; [~1])
  fun posix_getlogin () = Posix.ProcEnv.getlogin () handle OS.SysErr (_, e) => (noteError e; "")
  fun posix_getpgrp () = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpgrp ()))
  fun posix_setsid () = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.setsid ()))
                        handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_setpgid (pid, pgid) =
    (Posix.ProcEnv.setpgid {pid = if pid = 0 then NONE else SOME (Posix.Process.wordToPid (SysWord.fromInt pid)),
                            pgid = if pgid = 0 then NONE else SOME (Posix.Process.wordToPid (SysWord.fromInt pgid))};
     0)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  (* in the order of the primitive; the hosts list the fields in orders of their own *)
  fun posix_uname () =
    let val fields = Posix.ProcEnv.uname ()
    in
      List.map (fn name => case List.find (fn (n, _) => n = name) fields of SOME (_, v) => v | NONE => "")
               ["sysname", "nodename", "release", "version", "machine"]
    end
  fun posix_times () =
    let val {elapsed, utime, stime, cutime, cstime} = Posix.ProcEnv.times ()
    in List.map (fn t => Int.fromLarge (Time.toMicroseconds t)) [elapsed, utime, stime, cutime, cstime] end
  fun posix_environ () = Posix.ProcEnv.environ ()
  fun posix_ctermid () = Posix.ProcEnv.ctermid ()
  fun posix_ttyname n = Posix.ProcEnv.ttyname (fdOf n) handle OS.SysErr (_, e) => (noteError e; "")
  fun posix_isatty n = (if Posix.ProcEnv.isatty (fdOf n) then 1 else 0) handle OS.SysErr _ => 0
  fun posix_sysconf name = SysWord.toInt (Posix.ProcEnv.sysconf name)
                           handle OS.SysErr (_, e) => (noteError e; ~1)

  fun posix_openf (path, flags, mode) =
    let
      val accessBits = Int.rem (flags, 4)
      val openMode = if accessBits = 1 then Posix.FileSys.O_WRONLY
                     else if accessBits = 2 then Posix.FileSys.O_RDWR
                     else Posix.FileSys.O_RDONLY
      val others = Posix.FileSys.O.fromWord (SysWord.fromInt (flags - accessBits - (if mode = 0 then 0 else 64)))
      val fd = if mode = 0 then Posix.FileSys.openf (path, openMode, others)
               else Posix.FileSys.createf (path, openMode, others,
                                           Posix.FileSys.S.fromWord (SysWord.fromInt mode))
    in fdNum fd end
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun posix_close n = (Posix.IO.close (fdOf n); 0) handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_dup n = fdNum (Posix.IO.dup (fdOf n)) handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_dup2 (old, new) = (Posix.IO.dup2 {old = fdOf old, new = fdOf new}; 0)
                              handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_pipe () =
    let val {infd, outfd} = Posix.IO.pipe () in [fdNum infd, fdNum outfd] end
    handle OS.SysErr (_, e) => (noteError e; [])
  (* errno is 0 after a read that succeeds, as posix_read promises *)
  fun posix_read (n, k) =
    if k < 0 then raise Size
    else (Byte.bytesToString (Posix.IO.readVec (fdOf n, k)) before lastErrno := 0)
         handle OS.SysErr (_, e) => (noteError e; "")
  fun posix_utime (path, access, modification) =
    (Posix.FileSys.utime (path, SOME {actime = Time.fromSeconds (Int.toLarge access),
                                      modtime = Time.fromSeconds (Int.toLarge modification)}); 0)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_pathconf (path, n, name) =
    (case (if path = "" then Posix.FileSys.fpathconf (fdOf n, name) else Posix.FileSys.pathconf (path, name)) of
       NONE => [~1]
     | SOME w => [SysWord.toInt w])
    handle OS.SysErr (_, e) => (noteError e; [])
  (* the terminal, on the host's Posix.TTY; the numbers of the actions are
     Linux's (see posix_const). Poly/ML has no TC.getpgrp or setpgrp, so
     those two fail with ENOSYS on every host. *)
  fun posix_tcgetattr n =
    let
      val {iflag, oflag, cflag, lflag, cc, ispeed, ospeed} = Posix.TTY.fieldsOf (Posix.TTY.TC.getattr (fdOf n))
      fun w x = SysWord.toInt x
    in
      [w (Posix.TTY.I.toWord iflag), w (Posix.TTY.O.toWord oflag), w (Posix.TTY.C.toWord cflag),
       w (Posix.TTY.L.toWord lflag), w (Posix.TTY.speedToWord ispeed), w (Posix.TTY.speedToWord ospeed)]
      @ List.tabulate (Posix.TTY.V.nccs, fn i => ord (Posix.TTY.V.sub (cc, i)))
    end
    handle OS.SysErr (_, e) => (noteError e; [])
  fun posix_tcsetattr (n, action, fields) =
    (case fields of
       iflag :: oflag :: cflag :: lflag :: ispeed :: ospeed :: cc =>
         let
           fun w x = SysWord.fromInt x
           val t = Posix.TTY.termios
                     {iflag = Posix.TTY.I.fromWord (w iflag), oflag = Posix.TTY.O.fromWord (w oflag),
                      cflag = Posix.TTY.C.fromWord (w cflag), lflag = Posix.TTY.L.fromWord (w lflag),
                      cc = Posix.TTY.V.cc (List.tabulate (List.length cc, fn i => (i, chr (List.nth (cc, i))))),
                      ispeed = Posix.TTY.wordToSpeed (w ispeed), ospeed = Posix.TTY.wordToSpeed (w ospeed)}
           val a = if action = 1 then Posix.TTY.TC.sadrain else if action = 2 then Posix.TTY.TC.saflush
                   else Posix.TTY.TC.sanow
         in Posix.TTY.TC.setattr (fdOf n, a, t); 0 end
     | _ => (lastErrno := posix_const "EINVAL"; ~1))
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_tcop (op', n, argument) =
    (case op' of
       0 => (Posix.TTY.TC.drain (fdOf n); 0)
     | 1 => (Posix.TTY.TC.flush (fdOf n, if argument = 1 then Posix.TTY.TC.oflush
                                         else if argument = 2 then Posix.TTY.TC.ioflush
                                         else Posix.TTY.TC.iflush); 0)
     | 2 => (Posix.TTY.TC.flow (fdOf n, if argument = 1 then Posix.TTY.TC.oon
                                        else if argument = 2 then Posix.TTY.TC.ioff
                                        else if argument = 3 then Posix.TTY.TC.ion
                                        else Posix.TTY.TC.ooff); 0)
     | 3 => (Posix.TTY.TC.sendbreak (fdOf n, argument); 0)
     | _ => (lastErrno := posix_const "ENOSYS"; ~1))
    handle OS.SysErr (_, e) => (noteError e; ~1)

  (* the host's locks, in the numbers of the system *)
  fun posix_lock (n, command, ltype, whence, start, len) =
    let
      fun lt t = if t = posix_const "F_RDLCK" then Posix.IO.F_RDLCK
                 else if t = posix_const "F_WRLCK" then Posix.IO.F_WRLCK else Posix.IO.F_UNLCK
      fun ltNum Posix.IO.F_RDLCK = posix_const "F_RDLCK"
        | ltNum Posix.IO.F_WRLCK = posix_const "F_WRLCK"
        | ltNum Posix.IO.F_UNLCK = posix_const "F_UNLCK"
      fun wh w = if w = posix_const "SEEK_CUR" then Posix.IO.SEEK_CUR
                 else if w = posix_const "SEEK_END" then Posix.IO.SEEK_END else Posix.IO.SEEK_SET
      fun whNum Posix.IO.SEEK_SET = posix_const "SEEK_SET"
        | whNum Posix.IO.SEEK_CUR = posix_const "SEEK_CUR"
        | whNum Posix.IO.SEEK_END = posix_const "SEEK_END"
      val fl = Posix.IO.FLock.flock {ltype = lt ltype, whence = wh whence, start = Position.fromInt start,
                                     len = Position.fromInt len, pid = NONE}
      val got = if command = posix_const "F_GETLK" then Posix.IO.getlk (fdOf n, fl)
                else if command = posix_const "F_SETLKW" then Posix.IO.setlkw (fdOf n, fl)
                else Posix.IO.setlk (fdOf n, fl)
    in
      [ltNum (Posix.IO.FLock.ltype got), whNum (Posix.IO.FLock.whence got),
       Position.toInt (Posix.IO.FLock.start got), Position.toInt (Posix.IO.FLock.len got),
       (* the system leaves the pid of a segment without a lock as it was
          given, which is 0 on the VM; SML/NJ gives one it did not set *)
       case (Posix.IO.FLock.ltype got, Posix.IO.FLock.pid got) of
         (Posix.IO.F_UNLCK, _) => 0
       | (_, SOME p) => SysWord.toInt (Posix.Process.pidToWord p)
       | (_, NONE) => 0]
    end
    handle OS.SysErr (_, e) => (noteError e; [])
  fun posix_write (n, s) =
    Posix.IO.writeVec (fdOf n, Word8VectorSlice.full (Byte.stringToBytes s))
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_lseek (n, offset, whence) =
    Position.toInt (Posix.IO.lseek (fdOf n, Position.fromInt offset,
                                    if whence = 0 then Posix.IO.SEEK_SET
                                    else if whence = 1 then Posix.IO.SEEK_CUR
                                    else Posix.IO.SEEK_END))
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_fsync n = (Posix.IO.fsync (fdOf n); 0) handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_fcntl (n, command, argument) =
    (case command of
       0 => fdNum (Posix.IO.dupfd {old = fdOf n, base = fdOf argument})
     | 1 => SysWord.toInt (Posix.IO.FD.toWord (Posix.IO.getfd (fdOf n)))
     | 2 => (Posix.IO.setfd (fdOf n, Posix.IO.FD.fromWord (SysWord.fromInt argument)); 0)
     | 3 => let val (flags, mode) = Posix.IO.getfl (fdOf n)
            in SysWord.toInt (Posix.IO.O.toWord flags)
               + (case mode of Posix.FileSys.O_RDONLY => 0 | Posix.FileSys.O_WRONLY => 1 | Posix.FileSys.O_RDWR => 2)
            end
     | _ => (Posix.IO.setfl (fdOf n, Posix.IO.O.fromWord (SysWord.fromInt argument)); 0))
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_ftruncate (n, length) =
    (Posix.FileSys.ftruncate (fdOf n, Position.fromInt length); 0)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun posix_stat (path, follow, n) =
    let
      val st = if path = "" then Posix.FileSys.fstat (fdOf n)
               else if follow = 1 then Posix.FileSys.lstat path
               else Posix.FileSys.stat path
      (* ~1 for a time the host's Posix cannot tell (MLKit's) *)
      fun seconds time = Int.fromLarge (Time.toSeconds (time st)) handle OS.SysErr _ => ~1
      val kind = if Posix.FileSys.ST.isReg st then 0
                 else if Posix.FileSys.ST.isDir st then 1
                 else if Posix.FileSys.ST.isLink st then 2
                 else if Posix.FileSys.ST.isFIFO st then 4
                 else if Posix.FileSys.ST.isSock st then 5
                 else if Posix.FileSys.ST.isChr st then 6
                 else if Posix.FileSys.ST.isBlk st then 7
                 else 3
    in
      [kind, SysWord.toInt (Posix.FileSys.S.toWord (Posix.FileSys.ST.mode st)),
       SysWord.toInt (Posix.FileSys.inoToWord (Posix.FileSys.ST.ino st)),
       SysWord.toInt (Posix.FileSys.devToWord (Posix.FileSys.ST.dev st)),
       Posix.FileSys.ST.nlink st,
       SysWord.toInt (Posix.ProcEnv.uidToWord (Posix.FileSys.ST.uid st)),
       SysWord.toInt (Posix.ProcEnv.gidToWord (Posix.FileSys.ST.gid st)),
       Position.toInt (Posix.FileSys.ST.size st),
       seconds Posix.FileSys.ST.atime, seconds Posix.FileSys.ST.mtime, seconds Posix.FileSys.ST.ctime]
    end
    handle OS.SysErr (_, e) => (noteError e; [])

  fun posix_chmod (path, n, mode) =
    ((if path = "" then Posix.FileSys.fchmod (fdOf n, Posix.FileSys.S.fromWord (SysWord.fromInt mode))
      else Posix.FileSys.chmod (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)));
     0)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun posix_chown (path, n, uid, gid) =
    ((if path = "" then Posix.FileSys.fchown (fdOf n, Posix.ProcEnv.wordToUid (SysWord.fromInt uid),
                                              Posix.ProcEnv.wordToGid (SysWord.fromInt gid))
      else Posix.FileSys.chown (path, Posix.ProcEnv.wordToUid (SysWord.fromInt uid),
                                Posix.ProcEnv.wordToGid (SysWord.fromInt gid)));
     0)
    handle OS.SysErr (_, e) => (noteError e; ~1)

  fun posix_link (from, to) = (Posix.FileSys.link {old = from, new = to}; 0)
                              handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_symlink (from, to) = (Posix.FileSys.symlink {old = from, new = to}; 0)
                                 handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_mkfifo (path, mode) =
    (Posix.FileSys.mkfifo (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)); 0)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_mkdir (path, mode) =
    (Posix.FileSys.mkdir (path, Posix.FileSys.S.fromWord (SysWord.fromInt mode)); 0)
    handle OS.SysErr (_, e) => (noteError e; ~1)
  fun posix_umask mask =
    SysWord.toInt (Posix.FileSys.S.toWord (Posix.FileSys.umask (Posix.FileSys.S.fromWord (SysWord.fromInt mask))))

  fun posix_getpw (name, uid) =
    let
      val pw = if name = "" then Posix.SysDB.getpwuid (Posix.ProcEnv.wordToUid (SysWord.fromInt uid))
               else Posix.SysDB.getpwnam name
    in
      [Posix.SysDB.Passwd.name pw, Posix.SysDB.Passwd.home pw, Posix.SysDB.Passwd.shell pw,
       Int.toString (SysWord.toInt (Posix.ProcEnv.uidToWord (Posix.SysDB.Passwd.uid pw))),
       Int.toString (SysWord.toInt (Posix.ProcEnv.gidToWord (Posix.SysDB.Passwd.gid pw)))]
    end
    handle OS.SysErr (_, e) => (noteError e; [])

  (* ---- sockets and the network databases ----
     The hosts keep a socket and its address behind types that carry the
     family and the mode, where the library passes numbers and bytes; the
     cross-check leaves them out (XC1-N/A), and every call fails with ENOSYS. *)
  fun unsupported onFailure = (lastErrno := posix_const "ENOSYS"; onFailure)
  fun socket_create (_ : int, _ : int, _ : int) = unsupported ~1
  fun socket_pair (_ : int, _ : int, _ : int) : int list = unsupported []
  fun socket_bind (_ : int, _ : string) = unsupported ~1
  fun socket_connect (_ : int, _ : string) = unsupported ~1
  fun socket_listen (_ : int, _ : int) = unsupported ~1
  fun socket_accept (_ : int) = unsupported ~1
  fun socket_send (_ : int, _ : string, _ : int) = unsupported ~1
  fun socket_sendto (_ : int, _ : string, _ : int, _ : string) = unsupported ~1
  fun socket_recv (_ : int, _ : int, _ : int) = unsupported ""
  fun socket_recvfrom (_ : int, _ : int, _ : int) : string list = unsupported []
  fun socket_shutdown (_ : int, _ : int) = unsupported ~1
  fun socket_name (_ : int) = unsupported ""
  fun socket_peer (_ : int) = unsupported ""
  fun socket_getopt (_ : int, _ : int, _ : int) = unsupported ~1
  fun socket_setopt (_ : int, _ : int, _ : int, _ : int) = unsupported ~1
  fun socket_inet_addr (_ : string, _ : int) = unsupported ""
  fun socket_inet6_addr (_ : string, _ : int) = unsupported ""
  fun socket_unix_addr (_ : string) = unsupported ""
  fun socket_addr_family (_ : string) = unsupported ~1
  fun socket_inet_parts (_ : string) : string list = unsupported []
  fun socket_inet6_parts (_ : string) : string list = unsupported []
  fun socket_unix_path (_ : string) = unsupported ""
  fun socket_linger (_ : int, _ : int, _ : int) : int list = unsupported []
  fun socket_query (_ : int, _ : int) = unsupported ~1
  fun netdb_host_byname (_ : string) : string list = unsupported []
  fun netdb_host_byaddr (_ : string) : string list = unsupported []
  fun netdb_hostname () = unsupported ""
  fun netdb_proto_byname (_ : string) : string list = unsupported []
  fun netdb_proto_bynumber (_ : int) : string list = unsupported []
  fun netdb_serv_byname (_ : string, _ : string) : string list = unsupported []
  fun netdb_serv_byport (_ : int, _ : string) : string list = unsupported []

  (* ---- the structure Windows: Windows' own, which fails with ENOSYS on
     every host, as on a VM of another system ---- *)
  fun win_reg_open (_ : int, _ : string, _ : int, _ : int) : int list = unsupported []
  fun win_reg_close (_ : int) = unsupported ~1
  fun win_reg_delete (_ : int, _ : string, _ : int) = unsupported ~1
  fun win_reg_enum (_ : int, _ : int, _ : int) : string list = unsupported []
  fun win_reg_query (_ : int, _ : string) : string list = unsupported []
  fun win_reg_set (_ : int, _ : string, _ : int, _ : string) = unsupported ~1
  fun win_config (_ : int) = unsupported ""
  fun win_version () : string list = unsupported []
  fun win_volume (_ : string) : string list = unsupported []
  fun win_find_executable (_ : string) : string list = unsupported []
  fun win_shell_execute (_ : string, _ : string, _ : int) = unsupported ~1
  fun win_spawn (_ : string, _ : string, _ : int list) = unsupported ~1
  fun win_wait (_ : int) : int list = unsupported []
  fun win_dde_start (_ : string, _ : string) = unsupported ~1
  fun win_dde_execute (_ : int, _ : string, _ : int, _ : int) = unsupported ~1
  fun win_dde_stop (_ : int) = unsupported ~1

  (* Runtime: the counters of Rune's VM. A host counts none of them -- it has
     neither Rune's instructions nor Rune's heap -- and lib/basis/runtime.sml
     is `host=no` in lib/basis/library.build, so nothing here calls these. *)
  fun rt_instructions () = unsupported ~1
  fun rt_bytes () = unsupported ~1
  fun rt_objects () = unsupported ~1
  fun rt_collections () = unsupported ~1
  fun rt_live () = unsupported ~1
  fun rt_heap_size () = unsupported ~1
  fun rt_minor_collections () = unsupported ~1
  fun rt_major_collections () = unsupported ~1
  fun rt_promoted () = unsupported ~1
  fun rt_collect () = unsupported ()
  fun rt_share () = unsupported ~1
  fun rt_alone (_ : bool) = ()
  fun repl_printer_add (_ : int -> 'a -> 'b -> 'c) = ()
  fun unsafe_cast (_ : 'a) : 'b = raise Fail "unsafe_cast: Rune's alone"
  (* a lazy front end's suspensions (docs/ir.md, Suspensions), which no
     file of the Basis Library makes: Rune's alone *)
  type 'a susp = 'a option ref
  fun thunk_make (_ : unit -> 'a) : 'a susp = raise Fail "thunk_make: Rune's alone"
  fun thunk_force (_ : 'a susp) : 'a = raise Fail "thunk_force: Rune's alone"
  fun thunk_blackhole () : unit = raise Fail "thunk_blackhole: Rune's alone"
  fun thunk_self_update (_ : 'a) : unit = raise Fail "thunk_self_update: Rune's alone"
  fun thunk_selector (_ : 'a susp, _ : 'b susp, _ : int) : unit = raise Fail "thunk_selector: Rune's alone"
  fun any_check (x : 'a) : 'a = x
  (* cells that fibers share (the structure Atomic, host=no): a host runs
     one fiber, to which a step is a step. A ticket is the word a ref held,
     which no host has a name for: Rune's alone *)
  fun atomic_get r = !r
  fun atomic_set (r, x) = r := x
  fun atomic_exchange (r, x) = let val old = !r in r := x; old end
  fun atomic_add (r, n) = let val old : int = !r in r := old + n; old end
  val atomic_array_get = Array.sub
  val atomic_array_set = Array.update
  fun atomic_array_exchange (a, i, x) = let val old = Array.sub (a, i) in Array.update (a, i, x); old end
  datatype 'a ticket = Ticket of 'a
  fun ticket_value (Ticket x) = x
  fun atomic_ticket (_ : 'a ref) : 'a ticket = raise Fail "atomic_ticket: Rune's alone"
  fun atomic_swap (_ : 'a ref, _ : 'a ticket, _ : 'a) : bool = raise Fail "atomic_swap: Rune's alone"
  fun atomic_array_ticket (_ : 'a Array.array, _ : int) : 'a ticket = raise Fail "atomic_array_ticket: Rune's alone"
  fun atomic_array_swap (_ : 'a Array.array, _ : int, _ : 'a ticket, _ : 'a) : bool =
    raise Fail "atomic_array_swap: Rune's alone"
  (* the primitives of fibers: a host's program is one fiber, which makes no
     other and waits for none. What a value given comes back as has a type
     that no host can say: Rune's alone *)
  local val me = ref () in fun fiber_self () = me end
  fun fiber_spawn (_ : unit -> 'a, e : exn) : unit ref = raise e
  fun fiber_yield (_ : exn) = ()
  fun fiber_local () : 'a = raise Fail "fiber_local: Rune's alone"
  fun fiber_local_set (_ : 'a) : unit = raise Fail "fiber_local_set: Rune's alone"
  fun fiber_workers () = 1
  fun fiber_end (_ : 'a) : unit = raise Fail "fiber_end: Rune's alone"
  fun fiber_stat (_ : int) : int = unsupported 0
  fun fiber_wait () : 'a ref = raise Fail "fiber_wait: Rune's alone"
  fun fiber_wait_park (_ : 'a ref, _ : exn * exn) : 'a = raise Fail "fiber_wait_park: Rune's alone"
  fun fiber_wait_unpark (_ : 'a ref, _ : 'a) : bool = raise Fail "fiber_wait_unpark: Rune's alone"
  fun fiber_wait_until (_ : 'a ref, _ : int, _ : exn * exn) : bool = raise Fail "fiber_wait_until: Rune's alone"
  fun fiber_interrupt (_ : unit ref, _ : exn) : unit = raise Fail "fiber_interrupt: Rune's alone"
  (* one thread, so what was asked for is all there is of it *)
  local val bound = ref 0
  in
    fun fiber_bind p =
      let val was = !bound in if p = was orelse p = 0 orelse was = 0 then (bound := p; was) else ~1 end
  end
  fun rt_io_backend () = ""
  (* the library's locks, which it takes once there are other fibers *)
  fun lock_try (_ : int ref) = true
  fun lock_take (_ : int ref, _ : exn * exn) = ()
  fun lock_give (_ : int ref) = ()
  fun files_end (_ : bool) = ()
  (* a host's writes are over when they return *)
  fun file_wait (_ : int) = true
  (* what is ready a host's own library may tell, and these readers and
     writers do not say *)
  fun file_ready (_ : int, what) = if what = 0 then 0 else ~1
  fun file_try_read (h, n) = file_read_vec (h, n)
  fun file_try_write (h, s) = if file_write (h, s) then size s else ~1
  fun posix_try_read (n, k) = posix_read (n, k)
  fun posix_try_write (n, s) = if s = "" then ~1 else posix_write (n, s)
  fun rt_version () = unsupported ""
  fun rt_trace (_ : int) : (string * string * int * int) list = unsupported []
  fun rt_raise_mark (_ : int) : int = 0
  fun rt_raise_trace () : (string * string * int * int) list = []
  fun rt_save (_ : string) = unsupported ~1
  fun rt_restore (_ : string) = unsupported ~1
  (* a host has no program of Rune's to append a unit to *)
  fun rt_link (_ : string) : (unit -> unit) option = unsupported NONE
  fun rt_link_error () = "a host of another compiler links no units of Rune's"
  fun rt_linked_units () : string list = unsupported []
  (* a host's program ends at an uncaught exception as the host has it *)
  fun rt_uncaught (_ : unit -> unit) = ()
  fun rt_interrupt_catch (_ : exn) = false
  fun rt_interrupt_mask (_ : bool) = false
  fun rt_interrupt_is (_ : exn) = false
  (* a host's limits are its own: none is caught as an exception of the program's *)
  fun rt_limit_stack (_ : exn) = false
  fun rt_limit_heap (_ : int, _ : exn) = false
  (* a host has no debugger of Rune's VM *)
  fun rt_debug_hook (_ : int -> unit) = false
  fun rt_debug_mode (_ : int) = 0
  fun rt_debug_user () = ()
  fun rt_debug_break (_ : string, _ : int, _ : bool) = 0
  fun rt_debug_step (_ : int) = ()
  fun rt_debug_frames () : (int * string * string * int * int) list = []
  fun rt_debug_where (_ : int) = (~1, 0)
  fun rt_debug_live (_ : int, _ : int) = 0
  fun rt_debug_local (_ : int, _ : int) : 'a = raise Fail "rt_debug_local: Rune's alone"
  fun rt_debug_env (_ : int, _ : int) : 'a = raise Fail "rt_debug_env: Rune's alone"
  fun rt_debug_exn () : exn = raise Fail "rt_debug_exn: Rune's alone"
  fun rt_debug_return (_ : 'a) = ()
  fun rt_debug_program () = 0
  fun rt_random_bytes (_ : int) = ""
  fun win_event_new () = ~1
  fun win_event_set (_ : int) = false
  (* Terminal is Rune's alone (host no): a host has no terminal of a
     line editor here, and lib/terminal has a Terminal over Posix.TTY for
     the hosts *)
  fun term_size (_ : int) : int list = []
  fun term_resizes () = ~1
  fun term_enter (_ : int, _ : int, _ : string, _ : int) = ~1
  fun term_leave () = 0
  fun term_read (_ : int, _ : int, _ : int) : string option = NONE
  (* Runtime.clock and processors, and Subprocess, are Rune's alone (host
     no): what a runner of tests needs of the system, which no host reaches
     here (docs/plans/unit-testing.md, M2) *)
  fun rt_clock_ns () = 0
  fun rt_processors () = 1
  fun proc_spawn (_ : string, _ : string list, _ : string list, _ : int, _ : int list, _ : string, _ : int list) =
    unsupported ~1
  fun proc_wait (_ : int, _ : int) : int list = unsupported []
  fun proc_kill (_ : int, _ : int) = unsupported ~1

  (* The host Basis shim has no PTY backend. As with Subprocess, the
     primitive boundary records ENOSYS and returns its failure sentinel. *)
  fun pty_spawn (_ : string, _ : string list, _ : string list, _ : string, _ : int, _ : int) : int list = unsupported []
  fun pty_resize (_ : int, _ : int, _ : int) = unsupported ~1
  fun pty_close (_ : int) = unsupported ~1

  fun posix_getgr (name, gid) =
    let
      val gr = if name = "" then Posix.SysDB.getgrgid (Posix.ProcEnv.wordToGid (SysWord.fromInt gid))
               else Posix.SysDB.getgrnam name
    in
      Posix.SysDB.Group.name gr
      :: Int.toString (SysWord.toInt (Posix.ProcEnv.gidToWord (Posix.SysDB.Group.gid gr)))
      :: Posix.SysDB.Group.members gr
    end
    handle OS.SysErr (_, e) => (noteError e; [])
  (* Native resource transactions, including guarded disposal and identity
     queries, have no implementation on a host's portable primitive shim. *)
  fun foreign_callback _ = unsupported (false, (0w0 : Word64.word), "host has no Rune VM foreign callback bridge", 38, (0w0 : Word32.word))
  fun foreign _ = unsupported (false, (0w0 : Word64.word), "", "host has no Rune VM foreign bridge", 38, (0w0 : Word32.word))
  fun foreign_blocking _ = unsupported (false, (0w0 : Word64.word), "", "host has no Rune VM foreign bridge", 38, (0w0 : Word32.word))
  (* The raw-address family (docs/ffi/addresses.md) is rhc's Core's alone,
     which the elaborator refuses to SML: no host runs it. *)
  fun address_peek_int (_ : int, _ : Word64.word) : int = raise Fail "address_peek_int: rhc's Core's alone"
  fun address_peek_word64 (_ : int, _ : Word64.word) : Word64.word = raise Fail "address_peek_word64: rhc's Core's alone"
  fun address_peek_real (_ : int, _ : Word64.word) : real = raise Fail "address_peek_real: rhc's Core's alone"
  fun address_poke_int (_ : int, _ : Word64.word, _ : int) : unit = raise Fail "address_poke_int: rhc's Core's alone"
  fun address_poke_word64 (_ : int, _ : Word64.word, _ : Word64.word) : unit = raise Fail "address_poke_word64: rhc's Core's alone"
  fun address_poke_real (_ : int, _ : Word64.word, _ : real) : unit = raise Fail "address_poke_real: rhc's Core's alone"
  fun address_peek_bytes (_ : Word64.word, _ : int) : string = raise Fail "address_peek_bytes: rhc's Core's alone"
  fun address_poke_bytes (_ : Word64.word, _ : string) : unit = raise Fail "address_poke_bytes: rhc's Core's alone"
  fun address_of (_ : Word64.word) : Word64.word = raise Fail "address_of: rhc's Core's alone"
  fun address_adopt (_ : Word64.word) : Word64.word = raise Fail "address_adopt: rhc's Core's alone"
  fun address_call (_ : Word64.word, _ : string) : bool * Word64.word * string * string * int * Word32.word =
    raise Fail "address_call: rhc's Core's alone"

  (* Shm is Rune's alone (host=no); the host primitive shim reports ENOSYS. *)
  fun shm_map (_ : int, _ : int, _ : int, _ : bool) = unsupported ~1
  fun shm_unmap (_ : int) = unsupported ~1
  fun shm_read (_ : int, _ : int, _ : int) = unsupported ""
  fun shm_write (_ : int, _ : int, _ : string) = unsupported ~1
  fun shm_load32 (_ : int, _ : int) : Word32.word = unsupported (0w0 : Word32.word)
  fun shm_store32 (_ : int, _ : int, _ : Word32.word) = unsupported ~1
  fun shm_fence () = unsupported ()

  (* NetSys is Rune's alone (host=no): each call answers ~ENOSYS, which it
     carries in its result rather than in sys_errno. *)
  fun noNet () = ~(posix_const "ENOSYS")
  fun noNetAnswer () =
    let val e = posix_const "ENOSYS"
        val w = Word32.fromInt (~e)
        fun byte k = Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, Word.fromInt k), 0wxff)))
    in String.implode [byte 24, byte 16, byte 8, byte 0] end
  fun net_socket (_ : int, _ : int, _ : int, _ : int) = noNet ()
  fun net_socketpair (_ : int, _ : int, _ : int) : int list = [noNet ()]
  fun net_nonblocking (_ : int, _ : int) = noNet ()
  fun net_bind (_ : int, _ : string) = noNet ()
  fun net_listen (_ : int, _ : int) = noNet ()
  fun net_connect (_ : int, _ : string) = noNet ()
  fun net_connect_result (_ : int) = noNet ()
  fun net_accept (_ : int, _ : int, _ : bytearray) = noNet ()
  fun net_recv (_ : int, _ : bytearray, _ : int, _ : int, _ : int) = noNet ()
  fun net_send (_ : int, _ : string, _ : int, _ : int, _ : int) = noNet ()
  fun net_send_bytes (_ : int, _ : bytearray, _ : int, _ : int, _ : int) = noNet ()
  fun net_sendv (_ : int, _ : string list, _ : int list, _ : int) = noNet ()
  fun net_recvfrom (_ : int, _ : bytearray, _ : int, _ : int, _ : int, _ : bytearray) = noNet ()
  fun net_sendto (_ : int, _ : string, _ : int, _ : int, _ : int, _ : string) = noNet ()
  fun net_sendto_bytes (_ : int, _ : bytearray, _ : int, _ : int, _ : int, _ : string) = noNet ()
  fun net_recvmsg (_ : int, _ : bytearray, _ : int, _ : int, _ : int, _ : bytearray) = noNet ()
  fun net_sendmsg (_ : int, _ : string list, _ : int list, _ : int, _ : string) = noNet ()
  fun net_recvmmsg (_ : int, _ : bytearray, _ : int list, _ : int, _ : bytearray) = noNet ()
  fun net_sendmmsg (_ : int, _ : string list, _ : int list, _ : int, _ : string list) = noNet ()
  fun net_shutdown (_ : int, _ : int) = noNet ()
  fun net_close (_ : int) = noNet ()
  fun net_local (_ : int, _ : bytearray) = noNet ()
  fun net_peer (_ : int, _ : bytearray) = noNet ()
  fun net_getopt (_ : int, _ : int) = noNet ()
  fun net_setopt (_ : int, _ : int, _ : int) = noNet ()
  fun net_setopt_bytes (_ : int, _ : int, _ : string) = noNet ()
  fun net_getopt_bytes (_ : int, _ : int, _ : bytearray) = noNet ()
  fun net_wait (_ : int, _ : int, _ : int) = noNet ()
  fun net_poller_new (_ : int) = noNet ()
  fun net_poller_ctl (_ : int, _ : int, _ : int, _ : int) = noNet ()
  fun net_poller_wait (_ : int, _ : bytearray, _ : int) = noNet ()
  fun net_poller_close (_ : int) = noNet ()
  fun net_poller_backend (_ : int) = noNet ()
  fun net_resolve (_ : string, _ : string, _ : int, _ : int, _ : int) = noNetAnswer ()
  fun net_nameinfo (_ : string, _ : int) = noNetAnswer ()
  fun net_interfaces () = noNetAnswer ()
  fun net_if_index (_ : string) = 0
  fun net_if_name (_ : int) = ""
  fun net_sendfile (_ : int, _ : int, _ : int, _ : int) = noNet ()
  fun net_icmp_echo (_ : string, _ : string, _ : int, _ : bytearray) = noNet ()
  fun net_stable_bytes () = ~1
  (* these two say it as file_errno does *)
  fun net_recv_vec (_ : int, _ : int, _ : int) = (lastErrno := posix_const "ENOSYS"; "")
  fun net_recvfrom_vec (_ : int, _ : int, _ : int) = (lastErrno := posix_const "ENOSYS"; ("", ""))

end
