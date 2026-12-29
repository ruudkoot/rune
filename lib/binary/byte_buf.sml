(* ByteBuf: growable mutable Word8Array byte buffer with bomb-resistance cap,
   endian writes, backpatching, alignment padding, and LZ77 self-copy.

   Implements: BYTE_BUF *)
structure ByteBuf :> BYTE_BUF =
struct
  type t = {
    buf : Word8Array.array ref,
    len : int ref,
    cap : int
  }

  exception CapacityExceeded

  val maxArrLen : int = Word8Array.maxLen

  fun new (initialCap : int) : t =
    if initialCap > maxArrLen then raise CapacityExceeded
    else
      let
        val n = if initialCap < 0 then 0 else initialCap
      in
        {buf = ref (Word8Array.array (n, 0w0)), len = ref 0, cap = maxArrLen}
      end

  fun newBounded ({initial, maxBytes} : {initial : int, maxBytes : int}) : t =
    if maxBytes < 0 then raise Domain
    else
      let
        val cap = Int.min (maxBytes, maxArrLen)
        val initCap = if initial <= 0 then 0 else Int.min (initial, cap)
      in
        {buf = ref (Word8Array.array (initCap, 0w0)), len = ref 0, cap = cap}
      end

  fun length ({len, ...} : t) : int = !len

  fun isEmpty ({len, ...} : t) : bool = !len = 0

  fun nextCap (curCap : int, needed : int, maxCap : int) : int =
    let
      val start = if curCap < 16 then 16 else curCap
      val halfMax = maxCap div 2
      fun grow c =
        if c >= needed then Int.min (c, maxCap)
        else if c >= halfMax then maxCap
        else grow (c * 2)
    in
      Int.min (grow start, maxCap)
    end

  fun ensure ({buf, len, cap} : t, extra : int) : unit =
    let
      val cur = !len
    in
      if extra <= 0 then ()
      else if extra > cap - cur then raise CapacityExceeded
      else
        let
          val needed = cur + extra
          val arr = !buf
          val curCap = Word8Array.length arr
        in
          if needed <= curCap then ()
          else
            let
              val newSize = nextCap (curCap, needed, cap)
              val nextArr = Word8Array.array (newSize, 0w0)
              val () =
                if cur > 0 then
                  Word8ArraySlice.copy {
                    src = Word8ArraySlice.slice (arr, 0, SOME cur),
                    dst = nextArr,
                    di = 0
                  }
                else ()
            in
              buf := nextArr
            end
        end
    end

  fun reserve (b : t, extra : int) : unit =
    ensure (b, extra)

  fun sub ({buf, len, ...} : t, i : int) : Word8.word =
    if i < 0 orelse i >= !len then raise Subscript
    else Word8Array.sub (!buf, i)

  fun update ({buf, len, ...} : t, i : int, w : Word8.word) : unit =
    if i < 0 orelse i >= !len then raise Subscript
    else Word8Array.update (!buf, i, w)

  fun pushByte (b as {buf, len, ...} : t, w : Word8.word) : unit =
    let
      val cur = !len
      val arr = !buf
    in
      if cur < Word8Array.length arr then (
        Word8Array.update (arr, cur, w);
        len := cur + 1
      ) else (
        ensure (b, 1);
        Word8Array.update (!buf, cur, w);
        len := cur + 1
      )
    end

  fun pushIntByte (b : t, n : int) : unit =
    pushByte (b, Word8.fromInt (Word.toInt (Word.andb (Word.fromInt n, 0wxFF))))

  fun pushU16BE (b as {buf, len, ...} : t, n : int) : unit =
    let
      val cur = !len
      val () = ensure (b, 2)
    in
      Binary.setU16BE (!buf, cur, n);
      len := cur + 2
    end

  fun pushU16LE (b as {buf, len, ...} : t, n : int) : unit =
    let
      val cur = !len
      val () = ensure (b, 2)
    in
      Binary.setU16LE (!buf, cur, n);
      len := cur + 2
    end

  fun pushU24BE (b as {buf, len, ...} : t, n : int) : unit =
    let
      val cur = !len
      val () = ensure (b, 3)
    in
      Binary.setU24BE (!buf, cur, n);
      len := cur + 3
    end

  fun pushU24LE (b as {buf, len, ...} : t, n : int) : unit =
    let
      val cur = !len
      val () = ensure (b, 3)
    in
      Binary.setU24LE (!buf, cur, n);
      len := cur + 3
    end

  fun writeVlqRange (arr : Word8Array.array, dst : int, count : int, k : IntInf.int, isLast : bool) : unit =
    if count <= 4 then
      let
        fun go (j, w) =
          if j < 0 then ()
          else
            let
              val low = Word.toInt (Word.andb (w, 0wx7F))
              val byte =
                if isLast andalso j = count - 1 then Word8.fromInt low
                else Word8.fromInt (128 + low)
            in
              Word8Array.update (arr, dst + j, byte);
              go (j - 1, Word.>> (w, 0w7))
            end
      in
        go (count - 1, Word.fromInt (IntInf.toInt k))
      end
    else
      let
        val right = count div 2
        val left = count - right
        val shift = Word.fromInt (7 * right)
        val hi = IntInf.~>> (k, shift)
        val lo = IntInf.- (k, IntInf.<< (hi, shift))
      in
        writeVlqRange (arr, dst, left, hi, false);
        writeVlqRange (arr, dst + left, right, lo, isLast)
      end

  fun pushVlqBE (b as {buf, len, ...} : t, n : IntInf.int) : unit =
    let
      val count = Binary.vlqBELength n
      val cur = !len
      val () = ensure (b, count)
    in
      writeVlqRange (!buf, cur, count, n, true);
      len := cur + count
    end

  fun pushU32BE (b as {buf, len, ...} : t, w : Word32.word) : unit =
    let
      val cur = !len
      val () = ensure (b, 4)
    in
      Binary.setU32BE (!buf, cur, w);
      len := cur + 4
    end

  fun pushU32LE (b as {buf, len, ...} : t, w : Word32.word) : unit =
    let
      val cur = !len
      val () = ensure (b, 4)
    in
      Binary.setU32LE (!buf, cur, w);
      len := cur + 4
    end

  fun pushU64BE (b as {buf, len, ...} : t, n : IntInf.int) : unit =
    let
      val cur = !len
      val () = ensure (b, 8)
    in
      Binary.setU64BE (!buf, cur, n);
      len := cur + 8
    end

  fun pushU64LE (b as {buf, len, ...} : t, n : IntInf.int) : unit =
    let
      val cur = !len
      val () = ensure (b, 8)
    in
      Binary.setU64LE (!buf, cur, n);
      len := cur + 8
    end

  fun pushU64BEW (b as {buf, len, ...} : t, w : Word64.word) : unit =
    let
      val cur = !len
      val () = ensure (b, 8)
    in
      Binary.setU64BEW (!buf, cur, w);
      len := cur + 8
    end

  fun pushU64LEW (b as {buf, len, ...} : t, w : Word64.word) : unit =
    let
      val cur = !len
      val () = ensure (b, 8)
    in
      Binary.setU64LEW (!buf, cur, w);
      len := cur + 8
    end

  fun pushU16 Binary.BigEndian = pushU16BE
    | pushU16 Binary.LittleEndian = pushU16LE

  fun pushU24 Binary.BigEndian = pushU24BE
    | pushU24 Binary.LittleEndian = pushU24LE

  fun pushU32 Binary.BigEndian = pushU32BE
    | pushU32 Binary.LittleEndian = pushU32LE

  fun pushU64 Binary.BigEndian = pushU64BE
    | pushU64 Binary.LittleEndian = pushU64LE

  fun pushU64W Binary.BigEndian = pushU64BEW
    | pushU64W Binary.LittleEndian = pushU64LEW

  fun pushF32BE (b as {buf, len, ...} : t, x : real) : unit =
    let val cur = !len val () = ensure (b, 4)
    in BinaryFloat.setF32BE (!buf, cur, x); len := cur + 4 end

  fun pushF32LE (b as {buf, len, ...} : t, x : real) : unit =
    let val cur = !len val () = ensure (b, 4)
    in BinaryFloat.setF32LE (!buf, cur, x); len := cur + 4 end

  fun pushF64BE (b as {buf, len, ...} : t, x : real) : unit =
    let val cur = !len val () = ensure (b, 8)
    in BinaryFloat.setF64BE (!buf, cur, x); len := cur + 8 end

  fun pushF64LE (b as {buf, len, ...} : t, x : real) : unit =
    let val cur = !len val () = ensure (b, 8)
    in BinaryFloat.setF64LE (!buf, cur, x); len := cur + 8 end

  fun pushF32 Binary.BigEndian = pushF32BE
    | pushF32 Binary.LittleEndian = pushF32LE

  fun pushF64 Binary.BigEndian = pushF64BE
    | pushF64 Binary.LittleEndian = pushF64LE

  fun pushBytes (b as {buf, len, ...} : t, v : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length v
    in
      if n = 0 then ()
      else
        let
          val cur = !len
          val () = ensure (b, n)
        in
          Word8Array.copyVec {src = v, dst = !buf, di = cur};
          len := cur + n
        end
    end

  fun pushSlice (b as {buf, len, ...} : t, sl : Word8VectorSlice.slice) : unit =
    let
      val n = Word8VectorSlice.length sl
    in
      if n = 0 then ()
      else
        let
          val cur = !len
          val () = ensure (b, n)
        in
          Word8ArraySlice.copyVec {src = sl, dst = !buf, di = cur};
          len := cur + n
        end
    end

  fun pushArraySlice (b as {buf, len, ...} : t, sl : Word8ArraySlice.slice) : unit =
    let
      val n = Word8ArraySlice.length sl
    in
      if n = 0 then ()
      else
        let
          val cur = !len
          val () = ensure (b, n)
        in
          Word8ArraySlice.copy {src = sl, dst = !buf, di = cur};
          len := cur + n
        end
    end

  fun pushString (b : t, s : string) : unit =
    pushBytes (b, Byte.stringToBytes s)

  fun pushFourcc (b : t, tag : string) : unit =
    if String.size tag <> 4 then raise Domain
    else pushString (b, tag)

  fun pushZeros (b as {buf, len, ...} : t, n : int) : unit =
    if n < 0 then raise Domain
    else if n = 0 then ()
    else
      let
        val cur = !len
        val () = ensure (b, n)
        val arr = !buf
        val stop = cur + n
        fun fill i =
          if i >= stop then ()
          else (Word8Array.update (arr, i, 0w0); fill (i + 1))
      in
        fill cur;
        len := stop
      end

  fun padAlign (b as {len, ...} : t, align : int) : unit =
    if align <= 0 then raise Domain
    else
      let
        val r = !len mod align
      in
        if r = 0 then () else pushZeros (b, align - r)
      end

  fun setU16BE ({buf, len, ...} : t, i : int, n : int) : unit =
    if i < 0 orelse i > !len - 2 then raise Subscript
    else Binary.setU16BE (!buf, i, n)

  fun setU16LE ({buf, len, ...} : t, i : int, n : int) : unit =
    if i < 0 orelse i > !len - 2 then raise Subscript
    else Binary.setU16LE (!buf, i, n)

  fun setU32BE ({buf, len, ...} : t, i : int, w : Word32.word) : unit =
    if i < 0 orelse i > !len - 4 then raise Subscript
    else Binary.setU32BE (!buf, i, w)

  fun setU32LE ({buf, len, ...} : t, i : int, w : Word32.word) : unit =
    if i < 0 orelse i > !len - 4 then raise Subscript
    else Binary.setU32LE (!buf, i, w)

  fun setU64BE ({buf, len, ...} : t, i : int, n : IntInf.int) : unit =
    if i < 0 orelse i > !len - 8 then raise Subscript
    else Binary.setU64BE (!buf, i, n)

  fun setU64LE ({buf, len, ...} : t, i : int, n : IntInf.int) : unit =
    if i < 0 orelse i > !len - 8 then raise Subscript
    else Binary.setU64LE (!buf, i, n)

  fun copySelf (b as {buf, len, ...} : t, dist : int, count : int) : unit =
    let
      val cur = !len
    in
      if dist <= 0 orelse dist > cur orelse count < 0 then raise Domain
      else if count = 0 then ()
      else
        let
          val () = ensure (b, count)
          val arr = !buf
          val src0 = cur - dist
        in
          if dist = 1 then
            let
              val byte = Word8Array.sub (arr, src0)
              val stop = cur + count
              fun fill i =
                if i >= stop then ()
                else (Word8Array.update (arr, i, byte); fill (i + 1))
            in
              fill cur;
              len := stop
            end
          else if count <= 16 then
            let
              fun go k =
                if k >= count then ()
                else (
                  Word8Array.update (arr, cur + k, Word8Array.sub (arr, src0 + k));
                  go (k + 1)
                )
            in
              go 0;
              len := cur + count
            end
          else if dist >= count then (
            Word8ArraySlice.copy {
              src = Word8ArraySlice.slice (arr, src0, SOME count),
              dst = arr,
              di = cur
            };
            len := cur + count
          ) else
            let
              val () =
                Word8ArraySlice.copy {
                  src = Word8ArraySlice.slice (arr, src0, SOME dist),
                  dst = arr,
                  di = cur
                }
              fun doubleCopy copied =
                if copied >= count then ()
                else
                  let
                    val chunk = Int.min (copied, count - copied)
                  in
                    Word8ArraySlice.copy {
                      src = Word8ArraySlice.slice (arr, cur, SOME chunk),
                      dst = arr,
                      di = cur + copied
                    };
                    doubleCopy (copied + chunk)
                  end
            in
              doubleCopy dist;
              len := cur + count
            end
        end
    end

  fun truncate ({len, ...} : t, n : int) : unit =
    let
      val cur = !len
      val target = if n < 0 then 0 else if n > cur then cur else n
    in
      len := target
    end

  fun clear ({len, ...} : t) : unit =
    len := 0

  fun toVector ({buf, len, ...} : t) : Word8Vector.vector =
    Word8ArraySlice.vector (Word8ArraySlice.slice (!buf, 0, SOME (!len)))

  fun toSlice (b : t) : Word8VectorSlice.slice =
    Word8VectorSlice.full (toVector b)

  fun toString ({buf, len, ...} : t) : string =
    Byte.unpackString (Word8ArraySlice.slice (!buf, 0, SOME (!len)))
end
