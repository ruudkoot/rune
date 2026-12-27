(* Binary: portable big-endian and little-endian integer codecs, byte swaps,
   and 256-byte LUT bit reversal.

   Implements: BINARY *)
structure Binary :> BINARY =
struct
  datatype order = BigEndian | LittleEndian

  (* ---- Bounds checks (overflow-safe for all int widths) ---- *)

  fun checkVec (v : Word8Vector.vector, i : int, need : int) : unit =
    if i < 0 orelse i > Word8Vector.length v - need then raise Subscript
    else ()

  fun checkArr (a : Word8Array.array, i : int, need : int) : unit =
    if i < 0 orelse i > Word8Array.length a - need then raise Subscript
    else ()

  fun byteToInt (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun byteToW32 (v : Word8Vector.vector, i : int) : Word32.word =
    Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))

  fun arrByteToInt (a : Word8Array.array, i : int) : int =
    Word8.toInt (Word8Array.sub (a, i))

  fun arrByteToW32 (a : Word8Array.array, i : int) : Word32.word =
    Word32.fromInt (Word8.toInt (Word8Array.sub (a, i)))

  fun arrByteToW64 (a : Word8Array.array, i : int) : Word64.word =
    Word64.fromInt (Word8.toInt (Word8Array.sub (a, i)))

  fun byteToW64 (v : Word8Vector.vector, i : int) : Word64.word =
    Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i)))

  fun lowByte (n : int) : Word8.word =
    Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF)))

  fun w32Byte (w : Word32.word, shift : Word.word) : Word8.word =
    Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF)))

  fun w64Byte (w : Word64.word, shift : Word.word) : Word8.word =
    Word8.fromInt (Word64.toInt (Word64.andb (Word64.>> (w, shift), 0wxFF)))

  (* ---- 31-bit-safe 32-bit conversions ---- *)

  val maxIntW32Opt : Word32.word option =
    case Int.maxInt of
      NONE => NONE
    | SOME m =>
        let
          val q = m div 65536
        in
          if q >= 65536 then NONE
          else
            SOME (Word32.orb (Word32.<< (Word32.fromInt q, 0w16),
                              Word32.fromInt (m mod 65536)))
        end

  fun u32ToInt (w : Word32.word) : int option =
    let
      fun convert () =
        Word32.toInt (Word32.>> (w, 0w16)) * 65536
        + Word32.toInt (Word32.andb (w, 0wxFFFF))
    in
      case maxIntW32Opt of
        NONE => SOME (convert ())
      | SOME lim =>
          if Word32.> (w, lim) then NONE
          else SOME (convert ())
    end

  fun word32ToInt32 (w : Word32.word) : Int32.int =
    let
      val hi = Word32.toInt (Word32.>> (w, 0w16))
      val lo = Word32.toInt (Word32.andb (w, 0wxFFFF))
      val hiSigned = if hi >= 32768 then hi - 65536 else hi
    in
      Int32.+ (Int32.* (Int32.fromInt hiSigned, 65536), Int32.fromInt lo)
    end

  fun int32ToWord32 (n : Int32.int) : Word32.word =
    let
      val q = Int32.toInt (Int32.div (n, 65536))
      val r = Int32.toInt (Int32.mod (n, 65536))
      val hi = if q < 0 then q + 65536 else q
    in
      Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt r)
    end

  fun word32ToReal (w : Word32.word) : real =
    Real.fromInt (Word32.toInt (Word32.>> (w, 0w16))) * 65536.0
    + Real.fromInt (Word32.toInt (Word32.andb (w, 0wxFFFF)))

  (* ---- 64-bit IntInf powers (no big int literals, no large IntInf.~>>) ---- *)

  val pow16 : IntInf.int = IntInf.fromInt 65536
  val pow32 : IntInf.int = IntInf.* (pow16, pow16)
  val pow63 : IntInf.int = IntInf.* (IntInf.fromInt 32768, IntInf.* (pow16, pow32))
  val pow64 : IntInf.int = IntInf.* (pow32, pow32)

  (* ---- Readers ---- *)

  fun getU8 (v, i) = byteToInt (v, i)

  fun getI8 (v, i) =
    let
      val b = byteToInt (v, i)
    in
      if b >= 128 then b - 256 else b
    end

  fun getU16BE (v, i) =
    (checkVec (v, i, 2);
     byteToInt (v, i) * 256 + byteToInt (v, i + 1))

  fun getU16LE (v, i) =
    (checkVec (v, i, 2);
     byteToInt (v, i) + byteToInt (v, i + 1) * 256)

  fun getI16BE (v, i) =
    let
      val u = getU16BE (v, i)
    in
      if u >= 32768 then u - 65536 else u
    end

  fun getI16LE (v, i) =
    let
      val u = getU16LE (v, i)
    in
      if u >= 32768 then u - 65536 else u
    end

  fun getU24BE (v, i) =
    (checkVec (v, i, 3);
     byteToInt (v, i) * 65536 + byteToInt (v, i + 1) * 256 + byteToInt (v, i + 2))

  fun getU24LE (v, i) =
    (checkVec (v, i, 3);
     byteToInt (v, i) + byteToInt (v, i + 1) * 256 + byteToInt (v, i + 2) * 65536)

  fun getI24BE (v, i) =
    let val u = getU24BE (v, i)
    in if u >= 8388608 then u - 16777216 else u end

  fun getI24LE (v, i) =
    let val u = getU24LE (v, i)
    in if u >= 8388608 then u - 16777216 else u end

  fun getU32BE (v, i) =
    (checkVec (v, i, 4);
     Word32.orb (
       Word32.<< (byteToW32 (v, i), 0w24),
       Word32.orb (
         Word32.<< (byteToW32 (v, i + 1), 0w16),
         Word32.orb (Word32.<< (byteToW32 (v, i + 2), 0w8), byteToW32 (v, i + 3)))))

  fun getU32LE (v, i) =
    (checkVec (v, i, 4);
     Word32.orb (
       byteToW32 (v, i),
       Word32.orb (
         Word32.<< (byteToW32 (v, i + 1), 0w8),
         Word32.orb (Word32.<< (byteToW32 (v, i + 2), 0w16), Word32.<< (byteToW32 (v, i + 3), 0w24)))))

  fun getI32BE (v, i) = word32ToInt32 (getU32BE (v, i))

  fun getI32LE (v, i) = word32ToInt32 (getU32LE (v, i))

  fun getU64BE (v, i) =
    let
      val () = checkVec (v, i, 8)
      val w0 = byteToInt (v, i) * 256 + byteToInt (v, i + 1)
      val w1 = byteToInt (v, i + 2) * 256 + byteToInt (v, i + 3)
      val w2 = byteToInt (v, i + 4) * 256 + byteToInt (v, i + 5)
      val w3 = byteToInt (v, i + 6) * 256 + byteToInt (v, i + 7)
      val hi = IntInf.+ (IntInf.* (IntInf.fromInt w0, pow16), IntInf.fromInt w1)
      val lo = IntInf.+ (IntInf.* (IntInf.fromInt w2, pow16), IntInf.fromInt w3)
    in
      IntInf.+ (IntInf.* (hi, pow32), lo)
    end

  fun getU64LE (v, i) =
    let
      val () = checkVec (v, i, 8)
      val w0 = byteToInt (v, i) + byteToInt (v, i + 1) * 256
      val w1 = byteToInt (v, i + 2) + byteToInt (v, i + 3) * 256
      val w2 = byteToInt (v, i + 4) + byteToInt (v, i + 5) * 256
      val w3 = byteToInt (v, i + 6) + byteToInt (v, i + 7) * 256
      val lo = IntInf.+ (IntInf.* (IntInf.fromInt w1, pow16), IntInf.fromInt w0)
      val hi = IntInf.+ (IntInf.* (IntInf.fromInt w3, pow16), IntInf.fromInt w2)
    in
      IntInf.+ (IntInf.* (hi, pow32), lo)
    end

  fun getI64BE (v, i) =
    let
      val u = getU64BE (v, i)
    in
      if IntInf.>= (u, pow63) then IntInf.- (u, pow64) else u
    end

  fun getI64LE (v, i) =
    let
      val u = getU64LE (v, i)
    in
      if IntInf.>= (u, pow63) then IntInf.- (u, pow64) else u
    end

  fun getU64BEW (v, i) =
    (checkVec (v, i, 8);
     Word64.orb (Word64.<< (byteToW64 (v, i), 0w56),
     Word64.orb (Word64.<< (byteToW64 (v, i + 1), 0w48),
     Word64.orb (Word64.<< (byteToW64 (v, i + 2), 0w40),
     Word64.orb (Word64.<< (byteToW64 (v, i + 3), 0w32),
     Word64.orb (Word64.<< (byteToW64 (v, i + 4), 0w24),
     Word64.orb (Word64.<< (byteToW64 (v, i + 5), 0w16),
     Word64.orb (Word64.<< (byteToW64 (v, i + 6), 0w8),
                 byteToW64 (v, i + 7)))))))))

  fun getU64LEW (v, i) =
    (checkVec (v, i, 8);
     Word64.orb (byteToW64 (v, i),
     Word64.orb (Word64.<< (byteToW64 (v, i + 1), 0w8),
     Word64.orb (Word64.<< (byteToW64 (v, i + 2), 0w16),
     Word64.orb (Word64.<< (byteToW64 (v, i + 3), 0w24),
     Word64.orb (Word64.<< (byteToW64 (v, i + 4), 0w32),
     Word64.orb (Word64.<< (byteToW64 (v, i + 5), 0w40),
     Word64.orb (Word64.<< (byteToW64 (v, i + 6), 0w48),
                 Word64.<< (byteToW64 (v, i + 7), 0w56)))))))))

  fun getU16 BigEndian = getU16BE
    | getU16 LittleEndian = getU16LE

  fun getI16 BigEndian = getI16BE
    | getI16 LittleEndian = getI16LE

  fun getU24 BigEndian = getU24BE
    | getU24 LittleEndian = getU24LE

  fun getI24 BigEndian = getI24BE
    | getI24 LittleEndian = getI24LE

  fun getU32 BigEndian = getU32BE
    | getU32 LittleEndian = getU32LE

  fun getI32 BigEndian = getI32BE
    | getI32 LittleEndian = getI32LE

  fun getU64 BigEndian = getU64BE
    | getU64 LittleEndian = getU64LE

  fun getI64 BigEndian = getI64BE
    | getI64 LittleEndian = getI64LE

  fun getU64W BigEndian = getU64BEW
    | getU64W LittleEndian = getU64LEW

  (* ---- Mutable array readers ---- *)

  fun getU8Arr (a, i) = arrByteToInt (a, i)

  fun getI8Arr (a, i) =
    let val b = arrByteToInt (a, i)
    in if b >= 128 then b - 256 else b end

  fun getU16BEArr (a, i) =
    (checkArr (a, i, 2);
     arrByteToInt (a, i) * 256 + arrByteToInt (a, i + 1))

  fun getU16LEArr (a, i) =
    (checkArr (a, i, 2);
     arrByteToInt (a, i) + arrByteToInt (a, i + 1) * 256)

  fun getI16BEArr (a, i) =
    let val u = getU16BEArr (a, i)
    in if u >= 32768 then u - 65536 else u end

  fun getI16LEArr (a, i) =
    let val u = getU16LEArr (a, i)
    in if u >= 32768 then u - 65536 else u end

  fun getU24BEArr (a, i) =
    (checkArr (a, i, 3);
     arrByteToInt (a, i) * 65536 + arrByteToInt (a, i + 1) * 256 + arrByteToInt (a, i + 2))

  fun getU24LEArr (a, i) =
    (checkArr (a, i, 3);
     arrByteToInt (a, i) + arrByteToInt (a, i + 1) * 256 + arrByteToInt (a, i + 2) * 65536)

  fun getI24BEArr (a, i) =
    let val u = getU24BEArr (a, i)
    in if u >= 8388608 then u - 16777216 else u end

  fun getI24LEArr (a, i) =
    let val u = getU24LEArr (a, i)
    in if u >= 8388608 then u - 16777216 else u end

  fun getU32BEArr (a, i) =
    (checkArr (a, i, 4);
     Word32.orb (
       Word32.<< (arrByteToW32 (a, i), 0w24),
       Word32.orb (
         Word32.<< (arrByteToW32 (a, i + 1), 0w16),
         Word32.orb (Word32.<< (arrByteToW32 (a, i + 2), 0w8), arrByteToW32 (a, i + 3)))))

  fun getU32LEArr (a, i) =
    (checkArr (a, i, 4);
     Word32.orb (
       arrByteToW32 (a, i),
       Word32.orb (
         Word32.<< (arrByteToW32 (a, i + 1), 0w8),
         Word32.orb (Word32.<< (arrByteToW32 (a, i + 2), 0w16), Word32.<< (arrByteToW32 (a, i + 3), 0w24)))))

  fun getI32BEArr (a, i) = word32ToInt32 (getU32BEArr (a, i))

  fun getI32LEArr (a, i) = word32ToInt32 (getU32LEArr (a, i))

  fun getU64BEArr (a, i) =
    let
      val () = checkArr (a, i, 8)
      val w0 = arrByteToInt (a, i) * 256 + arrByteToInt (a, i + 1)
      val w1 = arrByteToInt (a, i + 2) * 256 + arrByteToInt (a, i + 3)
      val w2 = arrByteToInt (a, i + 4) * 256 + arrByteToInt (a, i + 5)
      val w3 = arrByteToInt (a, i + 6) * 256 + arrByteToInt (a, i + 7)
      val hi = IntInf.+ (IntInf.* (IntInf.fromInt w0, pow16), IntInf.fromInt w1)
      val lo = IntInf.+ (IntInf.* (IntInf.fromInt w2, pow16), IntInf.fromInt w3)
    in
      IntInf.+ (IntInf.* (hi, pow32), lo)
    end

  fun getU64LEArr (a, i) =
    let
      val () = checkArr (a, i, 8)
      val w0 = arrByteToInt (a, i) + arrByteToInt (a, i + 1) * 256
      val w1 = arrByteToInt (a, i + 2) + arrByteToInt (a, i + 3) * 256
      val w2 = arrByteToInt (a, i + 4) + arrByteToInt (a, i + 5) * 256
      val w3 = arrByteToInt (a, i + 6) + arrByteToInt (a, i + 7) * 256
      val lo = IntInf.+ (IntInf.* (IntInf.fromInt w1, pow16), IntInf.fromInt w0)
      val hi = IntInf.+ (IntInf.* (IntInf.fromInt w3, pow16), IntInf.fromInt w2)
    in
      IntInf.+ (IntInf.* (hi, pow32), lo)
    end

  fun getI64BEArr (a, i) =
    let val u = getU64BEArr (a, i)
    in if IntInf.>= (u, pow63) then IntInf.- (u, pow64) else u end

  fun getI64LEArr (a, i) =
    let val u = getU64LEArr (a, i)
    in if IntInf.>= (u, pow63) then IntInf.- (u, pow64) else u end

  fun getU64BEWArr (a, i) =
    (checkArr (a, i, 8);
     Word64.orb (Word64.<< (arrByteToW64 (a, i), 0w56),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 1), 0w48),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 2), 0w40),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 3), 0w32),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 4), 0w24),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 5), 0w16),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 6), 0w8),
                 arrByteToW64 (a, i + 7)))))))))

  fun getU64LEWArr (a, i) =
    (checkArr (a, i, 8);
     Word64.orb (arrByteToW64 (a, i),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 1), 0w8),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 2), 0w16),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 3), 0w24),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 4), 0w32),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 5), 0w40),
     Word64.orb (Word64.<< (arrByteToW64 (a, i + 6), 0w48),
                 Word64.<< (arrByteToW64 (a, i + 7), 0w56)))))))))

  fun getU16Arr BigEndian = getU16BEArr
    | getU16Arr LittleEndian = getU16LEArr

  fun getI16Arr BigEndian = getI16BEArr
    | getI16Arr LittleEndian = getI16LEArr

  fun getU24Arr BigEndian = getU24BEArr
    | getU24Arr LittleEndian = getU24LEArr

  fun getI24Arr BigEndian = getI24BEArr
    | getI24Arr LittleEndian = getI24LEArr

  fun getU32Arr BigEndian = getU32BEArr
    | getU32Arr LittleEndian = getU32LEArr

  fun getI32Arr BigEndian = getI32BEArr
    | getI32Arr LittleEndian = getI32LEArr

  fun getU64Arr BigEndian = getU64BEArr
    | getU64Arr LittleEndian = getU64LEArr

  fun getI64Arr BigEndian = getI64BEArr
    | getI64Arr LittleEndian = getI64LEArr

  fun getU64WArr BigEndian = getU64BEWArr
    | getU64WArr LittleEndian = getU64LEWArr

  (* ---- Writers ---- *)

  fun setU8 (a, i, n) =
    (checkArr (a, i, 1);
     Word8Array.update (a, i, lowByte n))

  fun setI8 (a, i, n) = setU8 (a, i, n)

  fun setU16BE (a, i, n) =
    let
      val () = checkArr (a, i, 2)
      val w = Word.fromInt n
    in
      Word8Array.update (a, i, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (a, i + 1, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))))
    end

  fun setU16LE (a, i, n) =
    let
      val () = checkArr (a, i, 2)
      val w = Word.fromInt n
    in
      Word8Array.update (a, i, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))));
      Word8Array.update (a, i + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))))
    end

  fun setI16BE (a, i, n) = setU16BE (a, i, n)

  fun setI16LE (a, i, n) = setU16LE (a, i, n)

  fun setU24BE (a, i, n) =
    let
      val () = checkArr (a, i, 3)
      val w = Word.fromInt n
    in
      Word8Array.update (a, i, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))));
      Word8Array.update (a, i + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (a, i + 2, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))))
    end

  fun setU24LE (a, i, n) =
    let
      val () = checkArr (a, i, 3)
      val w = Word.fromInt n
    in
      Word8Array.update (a, i, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))));
      Word8Array.update (a, i + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (a, i + 2, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))))
    end

  fun setI24BE (a, i, n) = setU24BE (a, i, n)

  fun setI24LE (a, i, n) = setU24LE (a, i, n)

  fun setU32BE (a, i, w) =
    (checkArr (a, i, 4);
     Word8Array.update (a, i, w32Byte (w, 0w24));
     Word8Array.update (a, i + 1, w32Byte (w, 0w16));
     Word8Array.update (a, i + 2, w32Byte (w, 0w8));
     Word8Array.update (a, i + 3, w32Byte (w, 0w0)))

  fun setU32LE (a, i, w) =
    (checkArr (a, i, 4);
     Word8Array.update (a, i, w32Byte (w, 0w0));
     Word8Array.update (a, i + 1, w32Byte (w, 0w8));
     Word8Array.update (a, i + 2, w32Byte (w, 0w16));
     Word8Array.update (a, i + 3, w32Byte (w, 0w24)))

  fun setI32BE (a, i, n) = setU32BE (a, i, int32ToWord32 n)

  fun setI32LE (a, i, n) = setU32LE (a, i, int32ToWord32 n)

  fun splitU64 (n : IntInf.int) : int * int * int * int =
    let
      val u = IntInf.mod (n, pow64)
      val (hi, lo) = IntInf.divMod (u, pow32)
      val (w0, w1) = IntInf.divMod (hi, pow16)
      val (w2, w3) = IntInf.divMod (lo, pow16)
    in
      (IntInf.toInt w0, IntInf.toInt w1, IntInf.toInt w2, IntInf.toInt w3)
    end

  fun setU64BE (a, i, n) =
    let
      val () = checkArr (a, i, 8)
      val (w0, w1, w2, w3) = splitU64 n
    in
      Word8Array.update (a, i, Word8.fromInt (w0 div 256));
      Word8Array.update (a, i + 1, lowByte w0);
      Word8Array.update (a, i + 2, Word8.fromInt (w1 div 256));
      Word8Array.update (a, i + 3, lowByte w1);
      Word8Array.update (a, i + 4, Word8.fromInt (w2 div 256));
      Word8Array.update (a, i + 5, lowByte w2);
      Word8Array.update (a, i + 6, Word8.fromInt (w3 div 256));
      Word8Array.update (a, i + 7, lowByte w3)
    end

  fun setU64LE (a, i, n) =
    let
      val () = checkArr (a, i, 8)
      val (w0, w1, w2, w3) = splitU64 n
    in
      Word8Array.update (a, i, lowByte w3);
      Word8Array.update (a, i + 1, Word8.fromInt (w3 div 256));
      Word8Array.update (a, i + 2, lowByte w2);
      Word8Array.update (a, i + 3, Word8.fromInt (w2 div 256));
      Word8Array.update (a, i + 4, lowByte w1);
      Word8Array.update (a, i + 5, Word8.fromInt (w1 div 256));
      Word8Array.update (a, i + 6, lowByte w0);
      Word8Array.update (a, i + 7, Word8.fromInt (w0 div 256))
    end

  fun setI64BE (a, i, n) = setU64BE (a, i, n)

  fun setI64LE (a, i, n) = setU64LE (a, i, n)

  fun setU64BEW (a, i, w) =
    (checkArr (a, i, 8);
     Word8Array.update (a, i, w64Byte (w, 0w56));
     Word8Array.update (a, i + 1, w64Byte (w, 0w48));
     Word8Array.update (a, i + 2, w64Byte (w, 0w40));
     Word8Array.update (a, i + 3, w64Byte (w, 0w32));
     Word8Array.update (a, i + 4, w64Byte (w, 0w24));
     Word8Array.update (a, i + 5, w64Byte (w, 0w16));
     Word8Array.update (a, i + 6, w64Byte (w, 0w8));
     Word8Array.update (a, i + 7, w64Byte (w, 0w0)))

  fun setU64LEW (a, i, w) =
    (checkArr (a, i, 8);
     Word8Array.update (a, i, w64Byte (w, 0w0));
     Word8Array.update (a, i + 1, w64Byte (w, 0w8));
     Word8Array.update (a, i + 2, w64Byte (w, 0w16));
     Word8Array.update (a, i + 3, w64Byte (w, 0w24));
     Word8Array.update (a, i + 4, w64Byte (w, 0w32));
     Word8Array.update (a, i + 5, w64Byte (w, 0w40));
     Word8Array.update (a, i + 6, w64Byte (w, 0w48));
     Word8Array.update (a, i + 7, w64Byte (w, 0w56)))

  fun setU16 BigEndian = setU16BE
    | setU16 LittleEndian = setU16LE

  fun setI16 BigEndian = setI16BE
    | setI16 LittleEndian = setI16LE

  fun setU24 BigEndian = setU24BE
    | setU24 LittleEndian = setU24LE

  fun setI24 BigEndian = setI24BE
    | setI24 LittleEndian = setI24LE

  fun setU32 BigEndian = setU32BE
    | setU32 LittleEndian = setU32LE

  fun setI32 BigEndian = setI32BE
    | setI32 LittleEndian = setI32LE

  fun setU64 BigEndian = setU64BE
    | setU64 LittleEndian = setU64LE

  fun setI64 BigEndian = setI64BE
    | setI64 LittleEndian = setI64LE

  fun setU64W BigEndian = setU64BEW
    | setU64W LittleEndian = setU64LEW

  (* ---- Byte swaps ---- *)

  fun swap16 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n mod 2 <> 0 then raise Size
      else if n = 0 then v
      else
        let
          val arr = Word8Array.array (n, 0w0)
          fun go i =
            if i >= n then Word8Array.vector arr
            else (
              Word8Array.update (arr, i, Word8Vector.sub (v, i + 1));
              Word8Array.update (arr, i + 1, Word8Vector.sub (v, i));
              go (i + 2)
            )
        in
          go 0
        end
    end

  fun swap24 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n mod 3 <> 0 then raise Size
      else if n = 0 then v
      else
        let
          val arr = Word8Array.array (n, 0w0)
          fun go i =
            if i >= n then Word8Array.vector arr
            else (
              Word8Array.update (arr, i, Word8Vector.sub (v, i + 2));
              Word8Array.update (arr, i + 1, Word8Vector.sub (v, i + 1));
              Word8Array.update (arr, i + 2, Word8Vector.sub (v, i));
              go (i + 3)
            )
        in
          go 0
        end
    end

  fun swap32 (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n mod 4 <> 0 then raise Size
      else if n = 0 then v
      else
        let
          val arr = Word8Array.array (n, 0w0)
          fun go i =
            if i >= n then Word8Array.vector arr
            else (
              Word8Array.update (arr, i, Word8Vector.sub (v, i + 3));
              Word8Array.update (arr, i + 1, Word8Vector.sub (v, i + 2));
              Word8Array.update (arr, i + 2, Word8Vector.sub (v, i + 1));
              Word8Array.update (arr, i + 3, Word8Vector.sub (v, i));
              go (i + 4)
            )
        in
          go 0
        end
    end

  (* ---- 256-byte bit-reversal lookup table ---- *)

  val revBitsLut : Word8Vector.vector =
    Word8Vector.tabulate (256, fn b =>
      let
        fun go (k, cur, acc) =
          if k >= 8 then Word8.fromInt acc
          else go (k + 1, cur div 2, acc * 2 + (cur mod 2))
      in
        go (0, b, 0)
      end)

  fun reverseBitsByte (b : Word8.word) : Word8.word =
    Word8Vector.sub (revBitsLut, Word8.toInt b)

  fun reverseBitsVec (v : Word8Vector.vector) : Word8Vector.vector =
    let
      val n = Word8Vector.length v
    in
      if n = 0 then v
      else
        let
          val arr = Word8Array.array (n, 0w0)
          fun go i =
            if i >= n then Word8Array.vector arr
            else (
              Word8Array.update (arr, i,
                Word8Vector.sub (revBitsLut, Word8.toInt (Word8Vector.sub (v, i))));
              go (i + 1)
            )
        in
          go 0
        end
    end

  (* ---- Big-Endian Base-128 VLQ & FourCC Helpers ---- *)

  val vlqZero : IntInf.int = IntInf.fromInt 0

  fun vlqBELength (n : IntInf.int) : int =
    if IntInf.< (n, vlqZero) then raise Domain
    else if n = vlqZero then 1
    else (IntInf.log2 n div 7) + 1

  fun w64ToInf (u : Word64.word) : IntInf.int =
    let
      val w0 = Word64.toInt (Word64.>> (u, 0w48))
      val w1 = Word64.toInt (Word64.andb (Word64.>> (u, 0w32), 0wxFFFF))
      val w2 = Word64.toInt (Word64.andb (Word64.>> (u, 0w16), 0wxFFFF))
      val w3 = Word64.toInt (Word64.andb (u, 0wxFFFF))
      val hi = IntInf.+ (IntInf.* (IntInf.fromInt w0, pow16), IntInf.fromInt w1)
      val lo = IntInf.+ (IntInf.* (IntInf.fromInt w2, pow16), IntInf.fromInt w3)
    in
      IntInf.+ (IntInf.* (hi, pow32), lo)
    end

  fun decodeVlqRange (v : Word8Vector.vector, start : int, count : int) : IntInf.int =
    if count <= 0 then vlqZero
    else if count <= 4 then
      let
        val stop = start + count
        fun lp (j, acc) =
          if j >= stop then IntInf.fromInt acc
          else
            let val d = Word8.toInt (Word8.andb (Word8Vector.sub (v, j), 0wx7F))
            in lp (j + 1, acc * 128 + d) end
      in
        lp (start, 0)
      end
    else if count <= 9 then
      let
        val stop = start + count
        fun lp (j, acc) =
          if j >= stop then w64ToInf acc
          else
            let val d = Word64.fromInt (Word8.toInt (Word8.andb (Word8Vector.sub (v, j), 0wx7F)))
            in lp (j + 1, Word64.orb (Word64.<< (acc, 0w7), d)) end
      in
        lp (start, 0w0)
      end
    else
      let
        val left = count div 2
        val right = count - left
        val hi = decodeVlqRange (v, start, left)
        val lo = decodeVlqRange (v, start + left, right)
      in
        IntInf.+ (IntInf.<< (hi, Word.fromInt (7 * right)), lo)
      end

  fun getVlqBE {maxBytes : int, allowNonMinimal : bool}
               (v : Word8Vector.vector, i0 : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
    in
      if i0 < 0 orelse i0 >= n orelse maxBytes <= 0 then NONE
      else if (not allowNonMinimal) andalso Word8Vector.sub (v, i0) = 0wx80 then NONE
      else
        let
          val avail = n - i0
          val maxCount = if maxBytes < avail then maxBytes else avail
          val limit = i0 + maxCount
          fun findEnd j =
            if j >= limit then ~1
            else if Word8.andb (Word8Vector.sub (v, j), 0wx80) <> 0w0 then findEnd (j + 1)
            else j
          val endIdx = findEnd i0
        in
          if endIdx < 0 then NONE
          else
            let
              fun skipZero j =
                if j >= endIdx then j
                else if Word8Vector.sub (v, j) = 0wx80 then skipZero (j + 1)
                else j
              val effStart = skipZero i0
              val effCount = endIdx - effStart + 1
            in
              SOME (decodeVlqRange (v, effStart, effCount), endIdx + 1)
            end
        end
    end

  fun fourcc (v : Word8Vector.vector, i : int) : string =
    (checkVec (v, i, 4);
     Byte.unpackStringVec (Word8VectorSlice.slice (v, i, SOME 4)))
end
