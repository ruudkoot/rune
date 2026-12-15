(* Implements: FOREIGN_BYTES *)
structure ForeignBytes : FOREIGN_BYTES =
struct
  exception Error of string
  fun power n = IntInf.<< (1, Word.fromInt n)
  fun ord littleEndian = if littleEndian then Binary.LittleEndian else Binary.BigEndian
  fun valid width = if width >= 1 andalso width <= 16 then () else raise Error "foreign integer width must be 1..16 bytes"
  val pow16 : IntInf.int = IntInf.fromInt 65536
  val pow64 : IntInf.int = power 64
  fun intInfToW32 u =
    let
      val (hi, lo) = IntInf.divMod (u, pow16)
    in
      Word32.orb (Word32.<< (Word32.fromInt (IntInf.toInt hi), 0w16), Word32.fromInt (IntInf.toInt lo))
    end
  fun w32ToIntInf w =
    IntInf.+ (IntInf.* (IntInf.fromInt (Word32.toInt (Word32.>> (w, 0w16))), pow16),
              IntInf.fromInt (Word32.toInt (Word32.andb (w, 0wxFFFF))))
  fun integer {width, signed, littleEndian, value} =
    let
      val () = valid width
      val modulus = power (width * 8)
      val half = power (width * 8 - 1)
      val () = if value >= (if signed then IntInf.~ half else 0) andalso value < (if signed then half else modulus)
               then () else raise Error "foreign integer value is out of range"
      val bits = IntInf.mod (value, modulus)
      val a = Word8Array.array (width, 0w0)
      val o' = ord littleEndian
      val () =
        case width of
          1 => Word8Array.update (a, 0, Word8.fromInt (IntInf.toInt bits))
        | 2 => Binary.setU16 o' (a, 0, IntInf.toInt bits)
        | 4 => Binary.setU32 o' (a, 0, intInfToW32 bits)
        | 8 => Binary.setU64 o' (a, 0, bits)
        | 16 =>
            let val (hi, lo) = IntInf.divMod (bits, pow64)
            in
              if littleEndian then (Binary.setU64LE (a, 0, lo); Binary.setU64LE (a, 8, hi))
              else (Binary.setU64BE (a, 0, hi); Binary.setU64BE (a, 8, lo))
            end
        | _ =>
            let
              fun loop (i, rem) =
                if i = width then ()
                else
                  let
                    val (q, r) = IntInf.divMod (rem, 256)
                    val idx = if littleEndian then i else width - i - 1
                  in
                    Word8Array.update (a, idx, Word8.fromInt (IntInf.toInt r));
                    loop (i + 1, q)
                  end
            in
              loop (0, bits)
            end
    in
      Byte.bytesToString (Word8Array.vector a)
    end
  fun value {signed, littleEndian, bytes} =
    let
      val width = size bytes
      val () = valid width
      val v = Byte.stringToBytes bytes
      val o' = ord littleEndian
      val n =
        case width of
          1 => IntInf.fromInt (Binary.getU8 (v, 0))
        | 2 => IntInf.fromInt (Binary.getU16 o' (v, 0))
        | 4 => w32ToIntInf (Binary.getU32 o' (v, 0))
        | 8 => Binary.getU64 o' (v, 0)
        | 16 =>
            let
              val (hi, lo) =
                if littleEndian then (Binary.getU64LE (v, 8), Binary.getU64LE (v, 0))
                else (Binary.getU64BE (v, 0), Binary.getU64BE (v, 8))
            in
              IntInf.+ (IntInf.* (hi, pow64), lo)
            end
        | _ =>
            let
              fun loop (i, acc) =
                if i = width then acc
                else
                  let val idx = if littleEndian then width - i - 1 else i
                  in loop (i + 1, IntInf.+ (IntInf.* (acc, 256), IntInf.fromInt (Binary.getU8 (v, idx)))) end
            in
              loop (0, 0)
            end
    in
      if signed andalso n >= power (width * 8 - 1) then IntInf.- (n, power (width * 8)) else n
    end
  fun checkReal64 () =
    if PackRealLittle.bytesPerElem <> 8 orelse PackRealBig.bytesPerElem <> 8 then
      raise Error "default SML real is not binary64"
    else ()
  fun real64 {littleEndian, value} =
    let val () = checkReal64 ()
    in
      Byte.bytesToString
        ((if littleEndian then PackRealLittle.toBytes else PackRealBig.toBytes) value)
    end
  fun real64Value {littleEndian, bytes} =
    if size bytes <> 8 then raise Error "foreign binary64 requires eight bytes"
    else
      let val () = checkReal64 ()
      in
        (if littleEndian then PackRealLittle.fromBytes else PackRealBig.fromBytes)
          (Byte.stringToBytes bytes)
      end
  fun f64BitsToF32 (hi : Word32.word, lo : Word32.word) : Word32.word =
    let
      val sign32 = Word32.andb (hi, 0wx80000000)
      val exp64 = Word32.toInt (Word32.andb (Word32.>> (hi, 0w20), 0wx7FF))
      val fracHi = Word32.andb (hi, 0wx000FFFFF)
    in
      if exp64 = 2047 then
        if fracHi = 0w0 andalso lo = 0w0 then Word32.orb (sign32, 0wx7F800000)
        else Word32.orb (sign32, 0wx7FC00000)
      else if exp64 = 0 then
        sign32
      else
        let
          val e = exp64 - 1023
          val sHi = Word32.orb (0wx00100000, fracHi)
        in
          if e > 127 then Word32.orb (sign32, 0wx7F800000)
          else if e < ~150 then sign32
          else if e >= ~126 then
            let
              val q = Word32.orb (Word32.<< (sHi, 0w3), Word32.>> (lo, 0w29))
              val rem = Word32.andb (lo, 0wx1FFFFFFF)
              val roundUp =
                Word32.> (rem, 0wx10000000)
                orelse (rem = 0wx10000000 andalso Word32.andb (q, 0w1) <> 0w0)
              val m = if roundUp then Word32.+ (q, 0w1) else q
            in
              if m = 0wx01000000 then
                if e + 1 > 127 then Word32.orb (sign32, 0wx7F800000)
                else Word32.orb (sign32, Word32.<< (Word32.fromInt (e + 128), 0w23))
              else
                Word32.orb (sign32,
                  Word32.orb (Word32.<< (Word32.fromInt (e + 127), 0w23),
                              Word32.andb (m, 0wx7FFFFF)))
            end
          else
            let
              val shift = ~97 - e
            in
              if shift < 32 then
                let
                  val sh = Word.fromInt shift
                  val q = Word32.orb (Word32.<< (sHi, Word.fromInt (32 - shift)),
                                      Word32.>> (lo, sh))
                  val half = Word32.<< (0w1 : Word32.word, Word.fromInt (shift - 1))
                  val mask = Word32.- (Word32.<< (0w1 : Word32.word, sh), 0w1)
                  val rem = Word32.andb (lo, mask)
                  val roundUp =
                    Word32.> (rem, half)
                    orelse (rem = half andalso Word32.andb (q, 0w1) <> 0w0)
                in
                  Word32.orb (sign32, if roundUp then Word32.+ (q, 0w1) else q)
                end
              else if shift = 32 then
                let
                  val q = sHi
                  val roundUp =
                    Word32.> (lo, 0wx80000000)
                    orelse (lo = 0wx80000000 andalso Word32.andb (q, 0w1) <> 0w0)
                in
                  Word32.orb (sign32, if roundUp then Word32.+ (q, 0w1) else q)
                end
              else if shift <= 52 then
                let
                  val k = shift - 32
                  val kw = Word.fromInt k
                  val q = Word32.>> (sHi, kw)
                  val halfHi = Word32.<< (0w1 : Word32.word, Word.fromInt (k - 1))
                  val maskHi = Word32.- (Word32.<< (0w1 : Word32.word, kw), 0w1)
                  val remHi = Word32.andb (sHi, maskHi)
                  val roundUp =
                    Word32.> (remHi, halfHi)
                    orelse (remHi = halfHi andalso (lo <> 0w0 orelse Word32.andb (q, 0w1) <> 0w0))
                in
                  Word32.orb (sign32, if roundUp then Word32.+ (q, 0w1) else q)
                end
              else
                if sHi <> 0wx00100000 orelse lo <> 0w0 then Word32.orb (sign32, 0w1)
                else sign32
            end
        end
    end
  fun f32BitsToF64 (w : Word32.word) : Word32.word * Word32.word =
    let
      val sign64 = Word32.andb (w, 0wx80000000)
      val exp32 = Word32.toInt (Word32.andb (Word32.>> (w, 0w23), 0wxFF))
      val frac32 = Word32.andb (w, 0wx007FFFFF)
    in
      if exp32 = 255 then
        if frac32 = 0w0 then (Word32.orb (sign64, 0wx7FF00000), 0w0)
        else (Word32.orb (sign64, Word32.orb (0wx7FF80000, Word32.>> (frac32, 0w3))),
              Word32.<< (frac32, 0w29))
      else if exp32 = 0 then
        if frac32 = 0w0 then (sign64, 0w0)
        else
          let
            fun norm (m, exp64) =
              if Word32.andb (m, 0wx00800000) <> 0w0 then
                let val f = Word32.andb (m, 0wx007FFFFF)
                in
                  (Word32.orb (sign64, Word32.orb (Word32.<< (Word32.fromInt exp64, 0w20), Word32.>> (f, 0w3))),
                   Word32.<< (f, 0w29))
                end
              else norm (Word32.<< (m, 0w1), exp64 - 1)
          in norm (frac32, 897) end
      else
        (Word32.orb (sign64, Word32.orb (Word32.<< (Word32.fromInt (exp32 + 896), 0w20), Word32.>> (frac32, 0w3))),
         Word32.<< (frac32, 0w29))
    end
  fun real32 {littleEndian, value} =
    let
      val () = checkReal64 ()
      val b64 = PackRealLittle.toBytes value
      val lo = Binary.getU32LE (b64, 0)
      val hi = Binary.getU32LE (b64, 4)
      val w32 = f64BitsToF32 (hi, lo)
      val a = Word8Array.array (4, 0w0)
      val () = Binary.setU32 (ord littleEndian) (a, 0, w32)
    in
      Byte.bytesToString (Word8Array.vector a)
    end
  fun real32Value {littleEndian, bytes} =
    if size bytes <> 4 then raise Error "foreign binary32 requires four bytes"
    else
      let
        val () = checkReal64 ()
        val w32 = Binary.getU32 (ord littleEndian) (Byte.stringToBytes bytes, 0)
        val (hi, lo) = f32BitsToF64 w32
        val a = Word8Array.array (8, 0w0)
        val () = Binary.setU32LE (a, 0, lo)
        val () = Binary.setU32LE (a, 4, hi)
      in
        PackRealLittle.fromBytes (Word8Array.vector a)
      end
end
