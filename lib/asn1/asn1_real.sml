(* Internal ITU-T X.690 section 8.5 & 11.3 REAL codec and IEEE-754 bridge. *)
structure Asn1Real =
struct
  datatype real_val =
      RealZero
    | RealNegZero
    | RealPosInf
    | RealNegInf
    | RealNaN
    | RealBinary of {mantissa : IntInf.int, base : int, exp : IntInf.int}
    | RealDecimal of string

  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val two = IntInf.fromInt 2

  fun fail (cat, code, msg, span) =
    raise Asn1Pos.Asn1Error {
      category = cat, code = code, message = msg, span = span, context = NONE
    }

  (* Normalize base-2 binary real so mantissa is odd (required by DER section 11.3.1). *)
  fun normalizeBinary (m, base, e) =
    if m = zero then RealZero
    else
      let
        val (m2, e2) =
          if base = 2 then (m, e)
          else if base = 8 then (m, IntInf.* (e, IntInf.fromInt 3))
          else if base = 16 then (m, IntInf.* (e, IntInf.fromInt 4))
          else (m, e)
        fun strip (k, ex) =
          if IntInf.rem (k, two) = zero then strip (IntInf.quot (k, two), IntInf.+ (ex, one))
          else (k, ex)
        val (mNorm, eNorm) = strip (m2, e2)
      in
        RealBinary {mantissa = mNorm, base = 2, exp = eNorm}
      end

  fun realFromIeee x =
    if Real.isNan x then RealNaN
    else if not (Real.isFinite x) then
      if Real.< (x, 0.0) then RealNegInf else RealPosInf
    else
      let
        val bytes = BinaryFloat.encodeF64 (Binary.BigEndian, x)
        val b0 = Word8.toInt (Word8Vector.sub (bytes, 0))
        val b1 = Word8.toInt (Word8Vector.sub (bytes, 1))
        val neg = b0 >= 128
        val expBits = (b0 mod 128) * 16 + (b1 div 16)
        fun readFrac i acc =
          if i >= 8 then acc
          else readFrac (i + 1) (IntInf.+ (IntInf.* (acc, IntInf.fromInt 256),
                                           IntInf.fromInt (Word8.toInt (Word8Vector.sub (bytes, i)))))
        val frac = readFrac 2 (IntInf.fromInt (b1 mod 16))
      in
        if expBits = 0 andalso frac = zero then
          if neg then RealNegZero else RealZero
        else
          let
            val (mag, exp2) =
              if expBits = 0 then
                (* Subnormal: frac * 2^-1074 *)
                (frac, IntInf.fromInt ~1074)
              else
                (* Normal: (2^52 + frac) * 2^(expBits - 1023 - 52) *)
                (IntInf.+ (IntInf.<< (one, 0w52), frac), IntInf.fromInt (expBits - 1075))
            val signed = if neg then IntInf.~ mag else mag
          in
            normalizeBinary (signed, 2, exp2)
          end
      end

  fun intInfToReal n = Real.fromLargeInt n

  fun pow2Real e =
    if e = 0 then 1.0
    else if e > 0 then
      let
        fun loop k acc = if k = 0 then acc else loop (k - 1) (acc * 2.0)
      in if e > 1024 then Real.posInf else loop e 1.0 end
    else
      let
        fun loop k acc = if k = 0 then acc else loop (k - 1) (acc * 0.5)
      in if e < ~1075 then 0.0 else loop (~e) 1.0 end

  fun scalePow2 (x : real, e : int) : real =
    if e >= ~1022 andalso e <= 1023 then x * pow2Real e
    else if e < ~1022 then
      let
        val half = e div 2
      in (x * pow2Real half) * pow2Real (e - half) end
    else
      let
        val half = e div 2
      in (x * pow2Real half) * pow2Real (e - half) end

  (* Strict/lenient ISO 6093 decimal parser (NR1 = 1, NR2 = 2, NR3 = 3; nr = 0 allows any). *)
  fun parseDecimalIso (nr : int, raw : string, isCanon : bool, span) =
    let
      val n = size raw
      val () = if n = 0 then fail (Asn1Pos.Content, "E_REAL_DEC_EMPTY", "empty decimal REAL", span) else ()
      val () =
        if isCanon then
          let
            (* X.690 s11.3.2: optional '-', non-zero digits with no leading/trailing '0', '.E', then '+0' or non-zero int *)
            fun bad msg = fail (Asn1Pos.Canonical, "E_REAL_DER_NR3", msg, span)
            val i0 = if String.sub (raw, 0) = #"-" then 1 else 0
            fun scanMant i =
              if i < n andalso Ascii.isDigit (String.sub (raw, i)) then scanMant (i + 1)
              else i
            val dotIdx = scanMant i0
            val mLen = dotIdx - i0
            val () =
              if mLen = 0 then bad "DER decimal REAL missing mantissa digits"
              else if String.sub (raw, i0) = #"0" then bad "DER decimal REAL forbids leading zero in mantissa"
              else if String.sub (raw, dotIdx - 1) = #"0" then bad "DER decimal REAL forbids trailing zero in mantissa"
              else if dotIdx + 2 >= n orelse String.sub (raw, dotIdx) <> #"." orelse String.sub (raw, dotIdx + 1) <> #"E" then
                bad "DER decimal REAL must have '.E' immediately after mantissa"
              else ()
            val eStart = dotIdx + 2
            val ePart = String.substring (raw, eStart, n - eStart)
            val () =
              if ePart = "+0" then ()
              else
                let
                  val ei0 = if String.sub (ePart, 0) = #"-" then 1 else 0
                  val en = size ePart
                  fun allDig j = if j >= en then true else Ascii.isDigit (String.sub (ePart, j)) andalso allDig (j + 1)
                in
                  if ei0 >= en orelse not (allDig ei0) then bad "DER decimal REAL malformed exponent"
                  else if String.sub (ePart, ei0) = #"0" then bad "DER decimal REAL forbids leading zero or -0 exponent"
                  else ()
                end
          in () end
        else ()
      (* Parse value components (lenient for BER / encodeDer) *)
      fun skipSp i = if i < n andalso String.sub (raw, i) = #" " then skipSp (i + 1) else i
      val i0 = if isCanon then 0 else skipSp 0
      val () = if i0 >= n then fail (Asn1Pos.Content, "E_REAL_DEC", "empty decimal REAL", span) else ()
      val (neg, i1) =
        let val c = String.sub (raw, i0)
        in
          if c = #"-" orelse (nr = 0 andalso c = #"~") then (true, i0 + 1)
          else if c = #"+" then (false, i0 + 1)
          else (false, i0)
        end
      fun scanDigits i =
        if i < n andalso Ascii.isDigit (String.sub (raw, i)) then scanDigits (i + 1) else i
      val i2 = scanDigits i1
      val intStr = String.substring (raw, i1, i2 - i1)
      val (hasDot, fracStr, i3) =
        if i2 < n andalso (String.sub (raw, i2) = #"." orelse String.sub (raw, i2) = #",") then
          if nr = 1 then fail (Asn1Pos.Content, "E_REAL_NR1", "NR1 decimal REAL forbids decimal mark", span)
          else
            let val j = scanDigits (i2 + 1)
            in (true, String.substring (raw, i2 + 1, j - (i2 + 1)), j) end
        else (false, "", i2)
      val () =
        if size intStr = 0 andalso size fracStr = 0 then
          fail (Asn1Pos.Content, "E_REAL_DEC", "decimal REAL has no digits", span)
        else if nr = 2 andalso not hasDot then
          fail (Asn1Pos.Content, "E_REAL_NR2", "NR2 decimal REAL requires decimal mark", span)
        else if nr = 3 andalso not hasDot then
          fail (Asn1Pos.Content, "E_REAL_NR3", "NR3 decimal REAL requires decimal mark", span)
        else ()
      val (hasExp, exp10, i4) =
        if i3 < n andalso (String.sub (raw, i3) = #"E" orelse String.sub (raw, i3) = #"e") then
          if nr = 1 orelse nr = 2 then
            fail (Asn1Pos.Content, "E_REAL_DEC", "NR1/NR2 decimal REAL forbids exponent", span)
          else
            let
              val j0 = i3 + 1
              val (eNeg, j1) =
                if j0 < n andalso String.sub (raw, j0) = #"-" then (true, j0 + 1)
                else if j0 < n andalso String.sub (raw, j0) = #"+" then (false, j0 + 1)
                else (false, j0)
              val j2 = scanDigits j1
              val () = if j2 = j1 then fail (Asn1Pos.Content, "E_REAL_DEC", "missing exponent digits in REAL", span) else ()
              fun parseExp k acc =
                if k >= j2 then acc
                else parseExp (k + 1) (IntInf.+ (IntInf.* (acc, IntInf.fromInt 10),
                                                 IntInf.fromInt (ord (String.sub (raw, k)) - ord #"0")))
              val mag = parseExp j1 zero
            in (true, if eNeg then IntInf.~ mag else mag, j2) end
        else (false, zero, i3)
      val () =
        if nr = 3 andalso not hasExp then
          fail (Asn1Pos.Content, "E_REAL_NR3", "NR3 decimal REAL requires exponent", span)
        else if i4 <> n then
          fail (Asn1Pos.Content, "E_REAL_DEC", "trailing characters in decimal REAL", span)
        else ()
    in
      {neg = neg, intStr = intStr, fracStr = fracStr, exp10 = exp10}
    end

  fun canonicalizeDecimal (s : string, span) : Word8Vector.vector =
    let
      val {neg, intStr, fracStr, exp10} = parseDecimalIso (0, Ascii.trim s, false, span)
      val allDigits = intStr ^ fracStr
      val n = size allDigits
      fun firstNonZero i =
        if i >= n then n
        else if String.sub (allDigits, i) = #"0" then firstNonZero (i + 1)
        else i
      val fnz = firstNonZero 0
    in
      if fnz >= n then
        if neg then Word8Vector.fromList [0wx43] else Word8Vector.fromList []
      else
        let
          fun lastNonZero j =
            if j <= fnz then fnz
            else if String.sub (allDigits, j) = #"0" then lastNonZero (j - 1)
            else j
          val lnz = lastNonZero (n - 1)
          val normDigits = String.substring (allDigits, fnz, lnz - fnz + 1)
          val trailingStripped = (n - 1) - lnz
          val normExp = IntInf.+ (IntInf.- (exp10, IntInf.fromInt (size fracStr)), IntInf.fromInt trailingStripped)
          val signStr = if neg then "-" else ""
          val expStr =
            if normExp = zero then "+0"
            else if IntInf.< (normExp, zero) then "-" ^ IntInf.toString (IntInf.~ normExp)
            else IntInf.toString normExp
          val canon = signStr ^ normDigits ^ ".E" ^ expStr
          val raw = Byte.stringToBytes canon
          val buf = ByteBuf.new (Word8Vector.length raw + 1)
          val () = ByteBuf.pushByte (buf, 0wx03)
          val () = ByteBuf.pushBytes (buf, raw)
        in
          ByteBuf.toVector buf
        end
    end

  fun realToIeee r =
    case r of
        RealZero => 0.0
      | RealNegZero => ~0.0
      | RealPosInf => Real.posInf
      | RealNegInf => Real.negInf
      | RealNaN => 0.0 / 0.0
      | RealDecimal s =>
          ((let
              val {neg, intStr, fracStr, exp10} = parseDecimalIso (0, Ascii.trim s, false, Asn1Pos.emptySpan)
              val ip = if intStr = "" then "0" else intStr
              val fp = if fracStr = "" then "0" else fracStr
              val sign = if neg then "~" else ""
              val ePart =
                if exp10 = zero then ""
                else if IntInf.< (exp10, zero) then "E~" ^ IntInf.toString (IntInf.~ exp10)
                else "E" ^ IntInf.toString exp10
            in
              case Real.fromString (sign ^ ip ^ "." ^ fp ^ ePart) of
                  SOME x => x
                | NONE => 0.0 / 0.0
            end)
           handle Asn1Pos.Asn1Error _ => 0.0 / 0.0)
      | RealBinary {mantissa, base, exp} =>
          if mantissa = zero then 0.0
          else
            let
              val neg = IntInf.< (mantissa, zero)
              val mag = if neg then IntInf.~ mantissa else mantissa
              val e2 =
                if base = 2 then exp
                else if base = 8 then IntInf.* (exp, IntInf.fromInt 3)
                else if base = 16 then IntInf.* (exp, IntInf.fromInt 4)
                else exp
              val k = IntInf.log2 mag
              val effExp = IntInf.+ (e2, IntInf.fromInt k)
            in
              if IntInf.> (effExp, IntInf.fromInt 1024) then
                if neg then Real.negInf else Real.posInf
              else if IntInf.< (effExp, IntInf.fromInt ~1076) then
                if neg then ~0.0 else 0.0
              else
                let
                  val ee = IntInf.toInt effExp
                  val targetExp = Int.max (~1076, ee - 54)
                  val shiftBig = IntInf.- (IntInf.fromInt targetExp, e2)
                  val (top, eNew) =
                    if IntInf.> (shiftBig, zero) then
                      let
                        val sh = IntInf.toInt shiftBig
                        val shW = Word.fromInt sh
                        val q = IntInf.~>> (mag, shW)
                        val sticky = if IntInf.<< (q, shW) = mag then q else IntInf.orb (q, one)
                      in (sticky, targetExp) end
                    else (mag, IntInf.toInt e2)
                  val rMag = scalePow2 (intInfToReal top, eNew)
                in
                  if neg then Real.~ rMag else rMag
                end
            end

  fun encodeDer r =
    case r of
        RealZero => Word8Vector.fromList []
      | RealNegZero => Word8Vector.fromList [0wx43]
      | RealPosInf => Word8Vector.fromList [0wx40]
      | RealNegInf => Word8Vector.fromList [0wx41]
      | RealNaN => Word8Vector.fromList [0wx42]
      | RealDecimal s => canonicalizeDecimal (s, Asn1Pos.emptySpan)
      | RealBinary {mantissa, base, exp} =>
          (case normalizeBinary (mantissa, base, exp) of
               RealZero => Word8Vector.fromList []
             | RealBinary {mantissa = m, exp = e, ...} =>
                 let
                   val neg = IntInf.< (m, zero)
                   val mag = if neg then IntInf.~ m else m
                   val expBytes = Asn1Util.encodeIntInfTwos e
                   val expLen = Word8Vector.length expBytes
                   val () =
                     if expLen > 255 then
                       fail (Asn1Pos.Serialization, "E_REAL_EXPLEN", "REAL exponent exceeds 255 octets", Asn1Pos.emptySpan)
                     else ()
                   val mantBytes = Asn1Util.encodeIntInfUnsigned mag
                   val signBit = if neg then 0wx40 else 0wx00
                   val (expFmt, extraExpLen) =
                     if expLen = 1 then (0wx00, NONE)
                     else if expLen = 2 then (0wx01, NONE)
                     else if expLen = 3 then (0wx02, NONE)
                     else (0wx03, SOME expLen)
                   val hdr = Word8.orb (0wx80, Word8.orb (signBit, expFmt))
                   val buf = ByteBuf.new (2 + expLen + Word8Vector.length mantBytes)
                   val () = ByteBuf.pushByte (buf, hdr)
                   val () = case extraExpLen of SOME n => ByteBuf.pushIntByte (buf, n) | NONE => ()
                   val () = ByteBuf.pushBytes (buf, expBytes)
                   val () = ByteBuf.pushBytes (buf, mantBytes)
                 in
                   ByteBuf.toVector buf
                 end
             | _ => Word8Vector.fromList [])

  fun decode (cfg, bytes, span) =
    let
      val n = Word8Vector.length bytes
      val isCanon = Asn1Config.ruleOf cfg = Asn1Config.Der orelse Asn1Config.ruleOf cfg = Asn1Config.Cer
    in
      if n = 0 then RealZero
      else
        let val b0 = Word8Vector.sub (bytes, 0)
        in
          if Word8.andb (b0, 0wx80) <> 0wx00 then
            (* Binary encoding *)
            let
              val neg = Word8.andb (b0, 0wx40) <> 0wx00
              val baseBits = Word8.toInt (Word8.andb (Word8.>> (b0, 0w4), 0wx03))
              val base =
                case baseBits of
                    0 => 2
                  | 1 => 8
                  | 2 => 16
                  | _ => fail (Asn1Pos.Content, "E_REAL_BASE", "reserved binary REAL base bits 11", span)
              val () =
                if isCanon andalso base <> 2 then
                  fail (Asn1Pos.Canonical, "E_REAL_DER_BASE", "DER/CER binary REAL must use base 2", span)
                else ()
              val f = Word8.toInt (Word8.andb (Word8.>> (b0, 0w2), 0wx03))
              val () =
                if isCanon andalso f <> 0 then
                  fail (Asn1Pos.Canonical, "E_REAL_DER_SCALE", "DER/CER binary REAL must have scaling factor F=0", span)
                else ()
              val expFmt = Word8.toInt (Word8.andb (b0, 0wx03))
              val (expOff, expLen) =
                case expFmt of
                    0 => (1, 1)
                  | 1 => (1, 2)
                  | 2 => (1, 3)
                  | _ =>
                      if n < 2 then fail (Asn1Pos.Content, "E_REAL_TRUNC", "truncated REAL exponent length", span)
                      else
                        let val el = Word8.toInt (Word8Vector.sub (bytes, 1))
                        in
                          if el = 0 then fail (Asn1Pos.Content, "E_REAL_EXPLEN", "zero REAL exponent length", span)
                          else if isCanon andalso el <= 3 then
                            fail (Asn1Pos.Canonical, "E_REAL_DER_EXPLEN",
                                  "DER/CER binary REAL forbids long exponent format for <= 3 octets", span)
                          else (2, el)
                        end
              val mantOff = expOff + expLen
              val () =
                if mantOff >= n then
                  fail (Asn1Pos.Content, "E_REAL_TRUNC", "truncated REAL exponent or missing mantissa", span)
                else ()
              val expSlice = Asn1Util.sliceBytes (bytes, expOff, expLen)
              val expVal =
                if isCanon then Asn1Util.decodeIntInfTwos (expSlice, span)
                else Asn1Util.decodeIntInfTwosRaw expSlice
              val mantSlice = Asn1Util.sliceBytes (bytes, mantOff, n - mantOff)
              val () =
                if isCanon andalso Word8Vector.sub (mantSlice, 0) = 0wx00 then
                  fail (Asn1Pos.Canonical, "E_REAL_NONMIN_MANT", "DER/CER REAL mantissa has leading 0x00", span)
                else ()
              val mag = Asn1Util.decodeIntInfUnsigned mantSlice
              val () =
                if mag = zero then
                  fail (Asn1Pos.Content, "E_REAL_ZERO_MANT", "binary REAL mantissa cannot be zero", span)
                else ()
              val scaled = IntInf.<< (mag, Word.fromInt f)
              val () =
                if isCanon andalso IntInf.rem (scaled, two) = zero then
                  fail (Asn1Pos.Canonical, "E_REAL_EVEN_MANT", "DER/CER binary REAL mantissa must be odd", span)
                else ()
              val signed = if neg then IntInf.~ scaled else scaled
            in
              RealBinary {mantissa = signed, base = base, exp = expVal}
            end
          else if Word8.andb (b0, 0wxC0) = 0wx40 then
            (* SpecialRealValue *)
            let
              val () =
                if n <> 1 then
                  fail (Asn1Pos.Content, "E_REAL_SPECIAL_LEN", "special REAL value must be 1 octet", span)
                else ()
            in
              case b0 of
                  0wx40 => RealPosInf
                | 0wx41 => RealNegInf
                | 0wx42 => RealNaN
                | 0wx43 => RealNegZero
                | _ => fail (Asn1Pos.Content, "E_REAL_SPECIAL", "unknown special REAL octet", span)
            end
          else
            (* Decimal ISO 6093 encoding *)
            let
              val () =
                if b0 <> 0wx01 andalso b0 <> 0wx02 andalso b0 <> 0wx03 then
                  fail (Asn1Pos.Content, "E_REAL_DEC_HDR", "invalid decimal REAL header octet", span)
                else if isCanon andalso b0 <> 0wx03 then
                  fail (Asn1Pos.Canonical, "E_REAL_DER_NR3", "DER/CER decimal REAL must use NR3 (0x03)", span)
                else if n < 2 then
                  fail (Asn1Pos.Content, "E_REAL_DEC_EMPTY", "empty decimal REAL payload", span)
                else ()
              val s = Byte.bytesToString (Asn1Util.sliceBytes (bytes, 1, n - 1))
              val _ = parseDecimalIso (Word8.toInt b0, s, isCanon, span)
            in
              RealDecimal s
            end
        end
    end

  fun normVal (RealBinary {mantissa, base, exp}) = normalizeBinary (mantissa, base, exp)
    | normVal r = r

  fun compareBinaryPos (m1, e1, m2, e2) =
    let
      val top1 = IntInf.+ (e1, IntInf.fromInt (IntInf.log2 m1))
      val top2 = IntInf.+ (e2, IntInf.fromInt (IntInf.log2 m2))
    in
      case IntInf.compare (top1, top2) of
          EQUAL =>
            (case IntInf.compare (e1, e2) of
                 EQUAL => IntInf.compare (m1, m2)
               | GREATER =>
                   let val d = IntInf.toInt (IntInf.- (e1, e2))
                   in IntInf.compare (IntInf.<< (m1, Word.fromInt d), m2) end
               | LESS =>
                   let val d = IntInf.toInt (IntInf.- (e2, e1))
                   in IntInf.compare (m1, IntInf.<< (m2, Word.fromInt d)) end)
        | ord => ord
    end

  fun compare (a0, b0) =
    let
      val a = normVal a0
      val b = normVal b0
      fun rank RealNegInf = 0
        | rank (RealBinary {mantissa, ...}) = if IntInf.< (mantissa, zero) then 1 else 4
        | rank RealNegZero = 2
        | rank RealZero = 3
        | rank RealPosInf = 5
        | rank (RealDecimal _) = 6
        | rank RealNaN = 7
    in
      case (a, b) of
          (RealZero, RealZero) => EQUAL
        | (RealNegZero, RealNegZero) => EQUAL
        | (RealPosInf, RealPosInf) => EQUAL
        | (RealNegInf, RealNegInf) => EQUAL
        | (RealNaN, RealNaN) => EQUAL
        | (RealBinary x, RealBinary y) =>
            let
              val nx = IntInf.< (#mantissa x, zero)
              val ny = IntInf.< (#mantissa y, zero)
            in
              if nx andalso not ny then LESS
              else if not nx andalso ny then GREATER
              else if not nx then
                compareBinaryPos (#mantissa x, #exp x, #mantissa y, #exp y)
              else
                compareBinaryPos (IntInf.~ (#mantissa y), #exp y, IntInf.~ (#mantissa x), #exp x)
            end
        | (RealDecimal s1, RealDecimal s2) => String.compare (s1, s2)
        | _ => Int.compare (rank a, rank b)
    end
end
