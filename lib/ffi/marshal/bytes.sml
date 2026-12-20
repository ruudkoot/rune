(* Implements: FOREIGN_BYTES *)
structure ForeignBytes :> FOREIGN_BYTES =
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
  fun real64 {littleEndian, value} =
    Byte.bytesToString (BinaryFloat.encodeF64 (ord littleEndian, value))
  fun real64Value {littleEndian, bytes} =
    if size bytes <> 8 then raise Error "foreign binary64 requires eight bytes"
    else BinaryFloat.getF64 (ord littleEndian) (Byte.stringToBytes bytes, 0)
  fun real32 {littleEndian, value} =
    Byte.bytesToString (BinaryFloat.encodeF32 (ord littleEndian, value))
  fun real32Value {littleEndian, bytes} =
    if size bytes <> 4 then raise Error "foreign binary32 requires four bytes"
    else BinaryFloat.getF32 (ord littleEndian) (Byte.stringToBytes bytes, 0)
end
