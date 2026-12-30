(* 16-bit CRC-16 checksums:
   - Crc16Ibm: CRC-16-IBM/ARC/LHA (reflected 0xA001, init 0, Check = 0xBB3D;
     MODBUS uses the same polynomial with initial state 0xFFFF, Check = 0x4B37)
   - Crc16Ccitt: CRC-16-CCITT/XMODEM (MSB-first 0x1021, init 0, Check = 0x31C3)
   - Crc16Buypass: CRC-16-BUYPASS/UMTS/FLAC (MSB-first 0x8005, init 0, Check = 0xFEE8) *)

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc16Ibm :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0w0

  val table : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val lo = Word32.andb (r, 0w1)
              val r1 = Word32.>> (r, 0w1)
            in
              step (k + 1, if lo <> 0w0 then Word32.xorb (r1, 0wxA001) else r1)
            end
      in
        step (0, Word32.fromInt i)
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val c = Word32.andb (crc, 0wxFFFF)
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
    in
      Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
          in
            lp (i + 1, Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.andb (Word32.xorb (c, bw), 0wxFF))
          in
            lp (i + 1, Word32.xorb (Word32.>> (c, 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun finish (crc : value) : value = Word32.andb (crc, 0wxFFFF)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc16Ccitt :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0w0

  val table : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx8000)
              val r1 = Word32.andb (Word32.<< (r, 0w1), 0wxFFFF)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx1021) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w8))
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val c = Word32.andb (crc, 0wxFFFF)
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
    in
      Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
          in
            lp (i + 1, Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
          in
            lp (i + 1, Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun finish (crc : value) : value = Word32.andb (crc, 0wxFFFF)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end

(* Implements: CHECKSUM where type value = Word32.word *)
structure Crc16Buypass :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val init : value = 0w0

  val table : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let
              val hi = Word32.andb (r, 0wx8000)
              val r1 = Word32.andb (Word32.<< (r, 0w1), 0wxFFFF)
            in
              step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx8005) else r1)
            end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w8))
      end)

  fun updateByte (crc : value, b : Word8.word) : value =
    let
      val c = Word32.andb (crc, 0wxFFFF)
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
    in
      Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx))
    end

  fun updateSlice (crc0 : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
          in
            lp (i + 1, Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun update (crc : value, v : Word8Vector.vector) : value =
    updateSlice (crc, Word8VectorSlice.full v)

  fun updateArraySlice (crc0 : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
      fun lp (i, c) =
        if i >= stop then c
        else
          let
            val bw = Word32.fromInt (Word8.toInt (Word8Array.sub (arr, i)))
            val idx = Word32.toInt (Word32.xorb (Word32.>> (c, 0w8), bw))
          in
            lp (i + 1, Word32.xorb (Word32.<< (Word32.andb (c, 0wxFF), 0w8), Vector.sub (table, idx)))
          end
    in
      lp (start, Word32.andb (crc0, 0wxFFFF))
    end

  fun finish (crc : value) : value = Word32.andb (crc, 0wxFFFF)

  fun compute (v : Word8Vector.vector) : value =
    finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init, sl))

  fun computeString (s : string) : value =
    compute (Byte.stringToBytes s)
end
