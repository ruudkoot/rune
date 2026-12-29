(* Internal binary I/O, checksums, sorting, and string encodings for OpenType. *)
structure OtBin =
struct
  datatype err_code =
      InvalidHeader
    | InvalidTableDirectory
    | InvalidChecksum
    | MissingRequiredTable
    | CorruptTable
    | UnsupportedFormat
    | RecursionLimitExceeded
    | TruncatedData

  exception BinError of {code : err_code, offset : int option, message : string}

  fun fail (code, off, msg) =
    raise BinError {code = code, offset = off, message = msg}

  (* ---- sfnt magic constants (Word32 for 31-bit SML/NJ portability) ---- *)

  val sfntTrueType  : Word32.word = 0wx00010000
  val sfntAppleTrue : Word32.word = 0wx74727565
  val sfntOtto      : Word32.word = 0wx4F54544F
  val sfntTtcf      : Word32.word = 0wx74746366
  val headMagic     : Word32.word = 0wxB1B0AFBA
  val maxSafeIntW32 : Word32.word = 0wx3FFFFFFF

  (* ---- Bounds-checked big-endian readers ---- *)

  fun checkRange (v : Word8Vector.vector, off : int, len : int) : unit =
    let
      val n = Word8Vector.length v
    in
      if off < 0 orelse len < 0 orelse off > n orelse len > n - off then
        fail (TruncatedData, SOME off,
              "out of bounds read at offset " ^ Int.toString off
              ^ " len " ^ Int.toString len ^ " in " ^ Int.toString n ^ " bytes")
      else ()
    end

  fun u8 (v, off) =
    (checkRange (v, off, 1);
     Binary.getU8 (v, off))

  fun i8 (v, off) =
    (checkRange (v, off, 1);
     Binary.getI8 (v, off))

  fun u16 (v, off) =
    (checkRange (v, off, 2);
     Binary.getU16BE (v, off))

  fun i16 (v, off) =
    (checkRange (v, off, 2);
     Binary.getI16BE (v, off))

  fun u24 (v, off) =
    (checkRange (v, off, 3);
     Binary.getU24BE (v, off))

  fun u32w (v, off) =
    (checkRange (v, off, 4);
     Binary.getU32BE (v, off))

  fun u32 (v, off) =
    let val w = u32w (v, off)
    in
      if Word32.> (w, maxSafeIntW32) then
        fail (CorruptTable, SOME off, "32-bit unsigned value exceeds safe int range")
      else
        Word32.toInt w
    end

  (* Signed 16.16 Fixed number, safe on 31-bit int hosts. *)
  fun fixed (v, off) =
    let
      val hi = i16 (v, off)
      val lo = u16 (v, off + 2)
    in
      Real.fromInt hi + Real.fromInt lo / 65536.0
    end

  (* Signed 2.14 Fixed number used in TrueType composite matrices. *)
  fun f2dot14 (v, off) =
    Real.fromInt (i16 (v, off)) / 16384.0

  fun tag (v, off) =
    (checkRange (v, off, 4);
     CharVector.tabulate (4, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, off + i)))))

  fun slice (v, off, len) =
    (checkRange (v, off, len);
     Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len)))

  fun bytesToString (v, off, len) =
    (checkRange (v, off, len);
     CharVector.tabulate (len, fn i => Char.chr (Word8.toInt (Word8Vector.sub (v, off + i)))))

  fun stringToBytes (s : string) : Word8Vector.vector =
    Word8Vector.tabulate (String.size s, fn i => Word8.fromInt (Char.ord (String.sub (s, i))))

  (* ---- Growable big-endian byte buffer (via lib/binary ByteBuf) ---- *)

  type buf = ByteBuf.t

  fun newBuf (cap : int) : buf =
    ByteBuf.new (if cap < 16 then 16 else cap)

  fun bufLen (b : buf) = ByteBuf.length b

  fun putW8 (b : buf, w : Word8.word) : unit = ByteBuf.pushByte (b, w)

  fun putU8 (b : buf, n : int) = ByteBuf.pushIntByte (b, n)

  fun putI8 (b : buf, n : int) = ByteBuf.pushIntByte (b, n)

  fun putU16 (b : buf, n : int) = ByteBuf.pushU16BE (b, n)

  fun putI16 (b : buf, n : int) = ByteBuf.pushU16BE (b, n)

  fun putU24 (b : buf, n : int) = ByteBuf.pushU24BE (b, n)

  fun putU32w (b : buf, w : Word32.word) = ByteBuf.pushU32BE (b, w)

  fun putU32 (b : buf, n : int) = ByteBuf.pushU32BE (b, Word32.fromInt n)

  fun putFixed (b, r : real) =
    let
      val v =
        if not (Real.isFinite r) then 0.0
        else if r < ~32768.0 then ~32768.0
        else if r > 32767.99998474121 then 32767.99998474121
        else r
      val fl = Real.floor v
      val frac = Real.round ((v - Real.fromInt fl) * 65536.0)
      val (hi, lo) = if frac >= 65536 then (fl + 1, frac - 65536) else (fl, frac)
      val hiClamped = if hi > 32767 then 32767 else if hi < ~32768 then ~32768 else hi
    in
      putI16 (b, hiClamped);
      putU16 (b, lo)
    end

  fun putTag (b, s : string) =
    if String.size s <> 4 then
      fail (InvalidTableDirectory, NONE, "table tag must be 4 bytes: " ^ s)
    else
      ByteBuf.pushString (b, s)

  fun putBytes (b : buf, v : Word8Vector.vector) = ByteBuf.pushBytes (b, v)

  fun putZeros (b : buf, n : int) =
    if n <= 0 then () else ByteBuf.pushZeros (b, n)

  fun pad4 (b : buf) = ByteBuf.padAlign (b, 4)

  fun setU32w (b : buf, off : int, w : Word32.word) =
    if off < 0 orelse off + 4 > ByteBuf.length b then
      fail (CorruptTable, SOME off, "setU32w out of range")
    else
      ByteBuf.setU32BE (b, off, w)

  fun toVector (b : buf) : Word8Vector.vector = ByteBuf.toVector b

  (* ---- OpenType 32-bit table checksum ---- *)

  fun calcChecksum (v : Word8Vector.vector, off : int, len : int) : Word32.word =
    let
      val () = checkRange (v, off, len)
      val fullEnd = off + (len div 4) * 4
      val endPos = off + len
      fun loop (i, acc) =
        if i >= fullEnd then
          if i >= endPos then acc
          else
            let
              fun byteAt j =
                if j < endPos then Word32.fromInt (Word8.toInt (Word8Vector.sub (v, j)))
                else 0w0
              val w = Word32.orb (
                        Word32.orb (Word32.<< (byteAt i, 0w24), Word32.<< (byteAt (i + 1), 0w16)),
                        Word32.orb (Word32.<< (byteAt (i + 2), 0w8), byteAt (i + 3)))
            in
              Word32.+ (acc, w)
            end
        else
          loop (i + 4, Word32.+ (acc, Binary.getU32BE (v, i)))
    in
      loop (off, 0w0)
    end

  fun calcChecksumVec (v : Word8Vector.vector) : Word32.word =
    calcChecksum (v, 0, Word8Vector.length v)

  (* ---- sfnt binary search parameters ---- *)

  fun maxPow2AndLog (n : int) : int * int =
    if n <= 0 then (0, 0)
    else
      let
        fun lp (p, k) =
          if p <= n div 2 then lp (p * 2, k + 1)
          else (p, k)
      in
        lp (1, 0)
      end

  fun searchParams (numTables : int) : {searchRange : int, entrySelector : int, rangeShift : int} =
    if numTables <= 0 then {searchRange = 0, entrySelector = 0, rangeShift = 0}
    else
      let
        val (p, k) = maxPow2AndLog numTables
        val sr = p * 16
      in
        {searchRange = sr, entrySelector = k, rangeShift = numTables * 16 - sr}
      end

  (* ---- Deterministic merge sort (via lib/collections ListSort) ---- *)

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    ListSort.sort cmp xs

  (* ---- UTF-16BE and MacRoman string encodings (via lib/encoding) ---- *)

  fun decodeUtf16BE (v : Word8Vector.vector, off : int, len : int) : string =
    let
      val () = checkRange (v, off, len)
      val byteLen = (len div 2) * 2
    in
      if byteLen = 0 then ""
      else
        Encoding.decodeBytesWith (
          Encoding.Utf16BE,
          Encoding.Replace,
          Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME byteLen)))
    end

  fun encodeUtf16BE (s : string) : Word8Vector.vector =
    Encoding.encodeString (Encoding.Utf16BE, s)

  fun decodeMacRoman (v : Word8Vector.vector, off : int, len : int) : string =
    (checkRange (v, off, len);
     if len = 0 then ""
     else
       Encoding.decodeBytesWith (
         Encoding.MacRoman,
         Encoding.Replace,
         Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))))

  fun encodeMacRoman (s : string) : Word8Vector.vector =
    Encoding.encodeString (Encoding.MacRoman, s)
    handle Encoding.EncodingError _ =>
      let
        val b = ByteBuf.new (String.size s)
        fun emit cp =
          if cp >= 0 andalso cp < 128 then ByteBuf.pushIntByte (b, cp)
          else
            (ByteBuf.pushBytes (b, Encoding.encodeString (Encoding.MacRoman, Utf8.encode cp))
             handle Encoding.EncodingError _ => ByteBuf.pushByte (b, 0wx3F))
      in
        List.app emit (Utf8.explode s);
        ByteBuf.toVector b
      end
end
