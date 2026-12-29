(* 32-bit CRC-32 checksums with slicing-by-4 lookup tables:
   - Crc32: IEEE 802.3 (RFC 1952, reflected 0xEDB88320, init/xorout 0xFFFFFFFF)
   - Crc32Ogg: RFC 3533 Ogg (MSB-first 0x04C11DB7, init 0, no final XOR)
   - Crc32Bzip2: BZip2 (MSB-first 0x04C11DB7, init/xorout 0xFFFFFFFF) *)

(* Implements: CRC32 *)
structure Crc32 :> CRC32 =
struct
  type value = Word32.word

  val poly : Word32.word = 0wxEDB88320
  val init : value = 0wxFFFFFFFF

  fun entryFor (i : int) : Word32.word =
    let
      fun step (0, c) = c
        | step (k, c) =
            if Word32.andb (c, 0w1) <> 0w0 then
              step (k - 1, Word32.xorb (Word32.>> (c, 0w1), poly))
            else
              step (k - 1, Word32.>> (c, 0w1))
    in
      step (8, Word32.fromInt i)
    end

  val table0 : Word32.word vector = Vector.tabulate (256, entryFor)

  fun nextTable (prev : Word32.word vector) : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        val c = Vector.sub (prev, i)
      in
        Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table0, Word32.toInt (Word32.andb (c, 0wxFF))))
      end)

  val table1 : Word32.word vector = nextTable table0
  val table2 : Word32.word vector = nextTable table1
  val table3 : Word32.word vector = nextTable table2

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (crc, bw), 0wxFF))
    in
      Word32.xorb (Word32.>> (crc, 0w8), Vector.sub (table0, idx))
    end

  fun updateRange (crc : value, v : Word8Vector.vector, start : int, stop : int) : value =
    let
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
          in
            tail (i + 1, Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc)
    end

  fun updateSlice (crc : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (crc, v, start, start + len)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateRange (crc, v, 0, Word8Vector.length v)

  fun updateArraySlice (crc : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
          in
            tail (i + 1, Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc)
    end

  fun finish (crc : value) : value = Word32.xorb (crc, 0wxFFFFFFFF)

  fun compute (v : Word8Vector.vector) : value = finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value = finish (updateSlice (init, sl))

  fun computeString (s : string) : value = compute (Byte.stringToBytes s)

  fun gf2VecTimes (mat : Word32.word vector, vec : Word32.word) : Word32.word =
    let
      fun go (i, v, sum) =
        if v = 0w0 then sum
        else
          let
            val sum' =
              if Word32.andb (v, 0w1) <> 0w0 then
                Word32.xorb (sum, Vector.sub (mat, i))
              else sum
          in
            go (i + 1, Word32.>> (v, 0w1), sum')
          end
    in
      go (0, vec, 0w0)
    end

  fun gf2MatSquare (mat : Word32.word vector) : Word32.word vector =
    Vector.tabulate (32, fn i => gf2VecTimes (mat, Vector.sub (mat, i)))

  (* Precomputed GF(2) byte-shift matrices M8^(2^k) for k = 0..31.
     Because the IEEE 802.3 CRC-32 polynomial is primitive of degree 32,
     M8 has exact multiplicative order 2^32 - 1, so any len2 >= 0 reduces
     modulo 2^32 - 1 into at most 32 matrix-vector products with zero
     allocation and O(1) GF(2) work even for gigantic IntInf lengths. *)
  val combineMats : Word32.word vector vector =
    let
      val m1 = Vector.tabulate (32, fn i =>
        if i = 0 then poly else Word32.<< (0w1, Word.fromInt (i - 1)))
      val m2 = gf2MatSquare m1
      val m4 = gf2MatSquare m2
      val m8 = gf2MatSquare m4
      fun build (k, cur, acc) =
        if k >= 32 then Vector.fromList (List.rev acc)
        else build (k + 1, if k = 31 then cur else gf2MatSquare cur, cur :: acc)
    in
      build (0, m8, [])
    end

  val zeroInf : IntInf.int = IntInf.fromInt 0
  val periodInf : IntInf.int = IntInf.fromLarge (Word32.toLargeInt 0wxFFFFFFFF)

  fun combine (crc1 : Word32.word, crc2 : Word32.word, len2 : IntInf.int) : Word32.word =
    if IntInf.< (len2, zeroInf) then raise Domain
    else if crc1 = 0w0 then crc2
    else
      let
        val rem = Word32.fromLargeInt (IntInf.toLarge (IntInf.rem (len2, periodInf)))
        fun loop (k, c1, r) =
          if r = 0w0 then c1
          else
            let
              val c1' =
                if Word32.andb (r, 0w1) <> 0w0 then
                  gf2VecTimes (Vector.sub (combineMats, k), c1)
                else c1
            in
              loop (k + 1, c1', Word32.>> (r, 0w1))
            end
      in
        Word32.xorb (loop (0, crc1, rem), crc2)
      end
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc32Ogg :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0w0

  val table0 : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx80000000)
              val r1 = Word32.<< (r, 0w1)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx04C11DB7) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w24))
      end)

  fun nextTable (prev : Word32.word vector) : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        val c = Vector.sub (prev, i)
      in
        Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, Word32.toInt (Word32.>> (c, 0w24))))
      end)

  val table1 : Word32.word vector = nextTable table0
  val table2 : Word32.word vector = nextTable table1
  val table3 : Word32.word vector = nextTable table2

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.xorb (Word32.>> (crc, 0w24), bw))
    in
      Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (table0, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), bw))
          in
            tail (i + 1, Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc0)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), bw))
          in
            tail (i + 1, Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc0)
    end

  fun finish (crc : value) : value = crc

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc32Bzip2 :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0wxFFFFFFFF

  val table0 : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx80000000)
              val r1 = Word32.<< (r, 0w1)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx04C11DB7) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w24))
      end)

  fun nextTable (prev : Word32.word vector) : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        val c = Vector.sub (prev, i)
      in
        Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, Word32.toInt (Word32.>> (c, 0w24))))
      end)

  val table1 : Word32.word vector = nextTable table0
  val table2 : Word32.word vector = nextTable table1
  val table3 : Word32.word vector = nextTable table2

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.xorb (Word32.>> (crc, 0w24), bw))
    in
      Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (table0, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), bw))
          in
            tail (i + 1, Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc0)
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun tail (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), bw))
          in
            tail (i + 1, Word32.xorb (Word32.<< (c, 0w8), Vector.sub (table0, idx)))
          end
      fun go (i, c) =
        if stop - i >= 4 then
          let
            val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 1)))
            val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 2)))
            val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i + 3)))
            val i0 = Word32.toInt (Word32.xorb (Word32.>> (c, 0w24), b0))
            val i1 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w16), 0wxFF), b1))
            val i2 = Word32.toInt (Word32.xorb (Word32.andb (Word32.>> (c, 0w8), 0wxFF), b2))
            val i3 = Word32.toInt (Word32.xorb (Word32.andb (c, 0wxFF), b3))
            val c' =
              Word32.xorb (Word32.xorb (Vector.sub (table3, i0), Vector.sub (table2, i1)),
                           Word32.xorb (Vector.sub (table1, i2), Vector.sub (table0, i3)))
          in
            go (i + 4, c')
          end
        else tail (i, c)
    in
      go (start, crc0)
    end

  fun finish (crc : value) : value = Word32.xorb (crc, 0wxFFFFFFFF)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
