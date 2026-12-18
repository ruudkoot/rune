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

  fun intInfToReal n =
    case Real.fromString (IntInf.toString n) of
        SOME r => r
      | NONE => if IntInf.< (n, zero) then Real.negInf else Real.posInf

  fun realToIeee r =
    case r of
        RealZero => 0.0
      | RealNegZero => ~0.0
      | RealPosInf => Real.posInf
      | RealNegInf => Real.negInf
      | RealNaN => 0.0 / 0.0
      | RealDecimal s =>
          let
            val t = Ascii.trim s
            val mapped = String.translate (fn #"," => "." | #"-" => "~" | #"+" => "" | c => str c) t
          in
            case Real.fromString mapped of
                SOME x => x
              | NONE => 0.0 / 0.0
          end
      | RealBinary {mantissa, base, exp} =>
          let
            val e2 =
              if base = 2 then exp
              else if base = 8 then IntInf.* (exp, IntInf.fromInt 3)
              else if base = 16 then IntInf.* (exp, IntInf.fromInt 4)
              else exp
            val mReal = intInfToReal mantissa
          in
            if IntInf.> (e2, IntInf.fromInt 1024) then
              if IntInf.< (mantissa, zero) then Real.negInf else Real.posInf
            else if IntInf.< (e2, IntInf.fromInt ~1150) then
              if IntInf.< (mantissa, zero) then ~0.0 else 0.0
            else
              let
                val ei = IntInf.toInt e2
              in
                if ei >= ~1022 andalso ei <= 1023 then mReal * pow2Real ei
                else if ei < ~1022 then (mReal * pow2Real ~500) * pow2Real (ei + 500)
                else (mReal * pow2Real 500) * pow2Real (ei - 500)
              end
          end

  fun encodeDer r =
    case r of
        RealZero => Word8Vector.fromList []
      | RealNegZero => Word8Vector.fromList [0wx43]
      | RealPosInf => Word8Vector.fromList [0wx40]
      | RealNegInf => Word8Vector.fromList [0wx41]
      | RealNaN => Word8Vector.fromList [0wx42]
      | RealDecimal s =>
          let
            (* Canonical NR3 decimal encoding (X.690 section 11.3.2) *)
            val t = Ascii.trim s
            val raw = Byte.stringToBytes t
            val buf = ByteBuf.new (Word8Vector.length raw + 1)
            val () = ByteBuf.pushByte (buf, 0wx03)
            val () = ByteBuf.pushBytes (buf, raw)
          in
            ByteBuf.toVector buf
          end
      | RealBinary {mantissa, base, exp} =>
          (case normalizeBinary (mantissa, base, exp) of
               RealZero => Word8Vector.fromList []
             | RealBinary {mantissa = m, exp = e, ...} =>
                 let
                   val neg = IntInf.< (m, zero)
                   val mag = if neg then IntInf.~ m else m
                   val expBytes = Asn1Util.encodeIntInfTwos e
                   val expLen = Word8Vector.length expBytes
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
            in
              RealDecimal s
            end
        end
    end

  fun compare (a, b) =
    let
      fun rank RealNegInf = 0
        | rank RealNegZero = 2
        | rank RealZero = 3
        | rank RealPosInf = 5
        | rank RealNaN = 6
        | rank (RealBinary _) = 4
        | rank (RealDecimal _) = 4
    in
      case (a, b) of
          (RealZero, RealZero) => EQUAL
        | (RealNegZero, RealNegZero) => EQUAL
        | (RealPosInf, RealPosInf) => EQUAL
        | (RealNegInf, RealNegInf) => EQUAL
        | (RealNaN, RealNaN) => EQUAL
        | (RealBinary x, RealBinary y) =>
            let
              val nx = normalizeBinary (#mantissa x, #base x, #exp x)
              val ny = normalizeBinary (#mantissa y, #base y, #exp y)
            in
              case (nx, ny) of
                  (RealBinary a', RealBinary b') =>
                    (case IntInf.compare (#mantissa a', #mantissa b') of
                         EQUAL => IntInf.compare (#exp a', #exp b')
                       | ord => ord)
                | _ => Int.compare (rank nx, rank ny)
            end
        | (RealDecimal s1, RealDecimal s2) => String.compare (s1, s2)
        | (RealBinary _, RealDecimal _) => LESS
        | (RealDecimal _, RealBinary _) => GREATER
        | _ => Int.compare (rank a, rank b)
    end
end
