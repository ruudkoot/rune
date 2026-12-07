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
     Word8.toInt (Word8Vector.sub (v, off)))

  fun i8 (v, off) =
    let val x = u8 (v, off)
    in if x >= 128 then x - 256 else x end

  fun u16 (v, off) =
    (checkRange (v, off, 2);
     let
       val b0 = Word8.toInt (Word8Vector.sub (v, off))
       val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
     in
       b0 * 256 + b1
     end)

  fun i16 (v, off) =
    let val x = u16 (v, off)
    in if x >= 32768 then x - 65536 else x end

  fun u24 (v, off) =
    (checkRange (v, off, 3);
     let
       val b0 = Word8.toInt (Word8Vector.sub (v, off))
       val b1 = Word8.toInt (Word8Vector.sub (v, off + 1))
       val b2 = Word8.toInt (Word8Vector.sub (v, off + 2))
     in
       (b0 * 256 + b1) * 256 + b2
     end)

  fun u32w (v, off) =
    (checkRange (v, off, 4);
     let
       val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
       val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
       val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2)))
       val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3)))
     in
       Word32.orb (
         Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
         Word32.orb (Word32.<< (b2, 0w8), b3))
     end)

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

  (* ---- Growable big-endian byte buffer ---- *)

  type buf = {arr : Word8Array.array ref, len : int ref}

  fun newBuf (cap : int) : buf =
    let val c = if cap < 16 then 16 else cap
    in {arr = ref (Word8Array.array (c, 0w0)), len = ref 0} end

  fun bufLen ({len, ...} : buf) = !len

  fun ensureCap ({arr, len} : buf, extra : int) : unit =
    let
      val need = !len + extra
      val cur = Word8Array.length (!arr)
    in
      if need <= cur then ()
      else
        let
          fun nextCap c = if c >= need then c else nextCap (c * 2)
          val ncap = nextCap cur
          val narr = Word8Array.array (ncap, 0w0)
          val () =
            Word8ArraySlice.copy {
              src = Word8ArraySlice.slice (!arr, 0, SOME (!len)),
              dst = narr,
              di = 0
            }
        in
          arr := narr
        end
    end

  fun putW8 (b as {arr, len} : buf, w : Word8.word) : unit =
    (ensureCap (b, 1);
     Word8Array.update (!arr, !len, w);
     len := !len + 1)

  fun putU8 (b, n : int) =
    putW8 (b, Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF))))

  fun putI8 (b, n : int) = putU8 (b, n)

  fun putU16 (b, n : int) =
    let
      val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in
      ensureCap (b, 2);
      putW8 (b, Word8.fromInt (Word.toInt (Word.>> (w, 0w8))));
      putW8 (b, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))))
    end

  fun putI16 (b, n : int) = putU16 (b, n)

  fun putU24 (b, n : int) =
    let
      val w = Word.fromInt n
    in
      ensureCap (b, 3);
      putW8 (b, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))));
      putW8 (b, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      putW8 (b, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))))
    end

  fun putU32w (b, w : Word32.word) =
    (ensureCap (b, 4);
     putW8 (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))));
     putW8 (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
     putW8 (b, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
     putW8 (b, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))))

  fun putU32 (b, n : int) = putU32w (b, Word32.fromInt n)

  fun putFixed (b, r : real) =
    let
      val fl = Real.floor r
      val frac = Real.round ((r - Real.fromInt fl) * 65536.0)
      val (hi, lo) = if frac >= 65536 then (fl + 1, frac - 65536) else (fl, frac)
    in
      putI16 (b, hi);
      putU16 (b, lo)
    end

  fun putTag (b, s : string) =
    if String.size s <> 4 then
      fail (InvalidTableDirectory, NONE, "table tag must be 4 bytes: " ^ s)
    else
      (ensureCap (b, 4);
       putW8 (b, Word8.fromInt (Char.ord (String.sub (s, 0))));
       putW8 (b, Word8.fromInt (Char.ord (String.sub (s, 1))));
       putW8 (b, Word8.fromInt (Char.ord (String.sub (s, 2))));
       putW8 (b, Word8.fromInt (Char.ord (String.sub (s, 3)))))

  fun putBytes (b as {arr, len} : buf, v : Word8Vector.vector) =
    let val n = Word8Vector.length v
    in
      if n = 0 then ()
      else
        (ensureCap (b, n);
         Word8Array.copyVec {src = v, dst = !arr, di = !len};
         len := !len + n)
    end

  fun putZeros (b, n : int) =
    if n <= 0 then ()
    else
      let
        val () = ensureCap (b, n)
        fun lp i = if i >= n then () else (putW8 (b, 0w0); lp (i + 1))
      in lp 0 end

  fun pad4 (b : buf) =
    let val r = bufLen b mod 4
    in if r = 0 then () else putZeros (b, 4 - r) end

  fun setU32w ({arr, len} : buf, off : int, w : Word32.word) =
    if off < 0 orelse off + 4 > !len then
      fail (CorruptTable, SOME off, "setU32w out of range")
    else
      let val a = !arr
      in
        Word8Array.update (a, off,     Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))));
        Word8Array.update (a, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
        Word8Array.update (a, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
        Word8Array.update (a, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF))))
      end

  fun toVector ({arr, len} : buf) : Word8Vector.vector =
    Word8ArraySlice.vector (Word8ArraySlice.slice (!arr, 0, SOME (!len)))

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
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))
            val w = Word32.orb (
                      Word32.orb (Word32.<< (b0, 0w24), Word32.<< (b1, 0w16)),
                      Word32.orb (Word32.<< (b2, 0w8), b3))
          in
            loop (i + 4, Word32.+ (acc, w))
          end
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
          if p * 2 <= n then lp (p * 2, k + 1)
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

  (* ---- Deterministic merge sort ---- *)

  fun sortBy (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xt, y :: yt, acc) =
            (case cmp (x, y) of
               GREATER => merge (x :: xt, yt, y :: acc)
             | _ => merge (xt, y :: yt, x :: acc))
      fun split ([], l, r) = (l, r)
        | split ([x], l, r) = (x :: l, r)
        | split (x :: y :: t, l, r) = split (t, x :: l, y :: r)
      fun ms [] = []
        | ms [x] = [x]
        | ms l =
            let val (a, b) = split (l, [], [])
            in merge (ms a, ms b, []) end
    in
      ms xs
    end

  (* ---- UTF-16BE and MacRoman string encodings ---- *)

  fun decodeUtf16BE (v : Word8Vector.vector, off : int, len : int) : string =
    let
      val () = checkRange (v, off, len)
      val endPos = off + (len div 2) * 2
      fun loop (i, acc) =
        if i >= endPos then String.concat (List.rev acc)
        else
          let val cu = u16 (v, i)
          in
            if cu >= 0xD800 andalso cu <= 0xDBFF andalso i + 4 <= endPos then
              let val lo = u16 (v, i + 2)
              in
                if lo >= 0xDC00 andalso lo <= 0xDFFF then
                  let val cp = 0x10000 + (cu - 0xD800) * 1024 + (lo - 0xDC00)
                  in loop (i + 4, Utf8.encode cp :: acc) end
                else
                  loop (i + 2, Utf8.encode 0xFFFD :: acc)
              end
            else if cu >= 0xD800 andalso cu <= 0xDFFF then
              loop (i + 2, Utf8.encode 0xFFFD :: acc)
            else
              loop (i + 2, Utf8.encode cu :: acc)
          end
    in
      loop (off, [])
    end

  fun encodeUtf16BE (s : string) : Word8Vector.vector =
    let
      val b = newBuf (String.size s * 2)
      fun emit cp =
        if cp <= 0xFFFF then putU16 (b, cp)
        else
          let
            val u = cp - 0x10000
            val hi = 0xD800 + (u div 1024)
            val lo = 0xDC00 + (u mod 1024)
          in
            putU16 (b, hi);
            putU16 (b, lo)
          end
      val () = List.app emit (Utf8.explode s)
    in
      toVector b
    end

  (* Standard Apple MacRoman table for 0x80..0xFF -> Unicode code points. *)
  val macRomanHi : int vector = Vector.fromList [
    0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1,
    0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
    0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3,
    0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
    0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF,
    0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
    0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211,
    0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
    0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB,
    0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
    0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA,
    0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
    0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1,
    0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
    0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC,
    0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7
  ]

  fun macRomanByteToUnicode (b : int) : int =
    if b < 128 then b
    else Vector.sub (macRomanHi, b - 128)

  fun decodeMacRoman (v : Word8Vector.vector, off : int, len : int) : string =
    let
      val () = checkRange (v, off, len)
      fun loop (i, acc) =
        if i >= off + len then String.concat (List.rev acc)
        else
          let
            val b = Word8.toInt (Word8Vector.sub (v, i))
            val cp = macRomanByteToUnicode b
          in
            loop (i + 1, Utf8.encode cp :: acc)
          end
    in
      loop (off, [])
    end

  fun encodeMacRoman (s : string) : Word8Vector.vector =
    let
      fun findHi (cp, i) =
        if i >= 128 then 0x3F
        else if Vector.sub (macRomanHi, i) = cp then 128 + i
        else findHi (cp, i + 1)
      val b = newBuf (String.size s)
      fun emit cp =
        if cp >= 0 andalso cp < 128 then putU8 (b, cp)
        else putU8 (b, findHi (cp, 0))
      val () = List.app emit (Utf8.explode s)
    in
      toVector b
    end
end
