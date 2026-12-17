(* 16-bit CRC-16-IBM/ARC (0xA001 reflected) and CRC-16-CCITT (0x1021 MSB-first)
   checksums (docs/plans/lib/lha.md, M1).

   Implements: CRC16 *)
structure Crc16 :> CRC16 =
struct
  val ibmInit : Word32.word = 0w0
  val ccittInit : Word32.word = 0w0

  val ibmTable : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let val lo = Word32.andb (r, 0w1)
                val r1 = Word32.>> (r, 0w1)
            in step (k + 1, if lo <> 0w0 then Word32.xorb (r1, 0wxA001) else r1) end
      in
        step (0, Word32.fromInt i)
      end)

  val ccittTable : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let val hi = Word32.andb (r, 0wx8000)
                val r1 = Word32.andb (Word32.<< (r, 0w1), 0wxFFFF)
            in step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx1021) else r1) end
      in
        step (0, Word32.<< (Word32.fromInt i, 0w8))
      end)

  fun ibmUpdateByte (crc : Word32.word, b : Word8.word) : Word32.word =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (crc, bw), 0wxFF))
    in
      Word32.andb (Word32.xorb (Word32.>> (crc, 0w8), Vector.sub (ibmTable, idx)), 0wxFFFF)
    end

  fun ibmUpdateSlice (crc0 : Word32.word, sl : Word8VectorSlice.slice) : Word32.word =
    let
      val n = Word8VectorSlice.length sl
      fun loop (i, crc) =
        if i >= n then crc
        else loop (i + 1, ibmUpdateByte (crc, Word8VectorSlice.sub (sl, i)))
    in
      loop (0, Word32.andb (crc0, 0wxFFFF))
    end

  fun ibmUpdate (crc : Word32.word, v : Word8Vector.vector) : Word32.word =
    ibmUpdateSlice (crc, Word8VectorSlice.full v)

  fun ibmUpdateArraySlice (crc0 : Word32.word, sl : Word8ArraySlice.slice) : Word32.word =
    let
      val n = Word8ArraySlice.length sl
      fun loop (i, crc) =
        if i >= n then crc
        else loop (i + 1, ibmUpdateByte (crc, Word8ArraySlice.sub (sl, i)))
    in
      loop (0, Word32.andb (crc0, 0wxFFFF))
    end

  fun ibmCompute (v : Word8Vector.vector) : Word32.word =
    ibmUpdate (ibmInit, v)

  fun ibmComputeSlice (sl : Word8VectorSlice.slice) : Word32.word =
    ibmUpdateSlice (ibmInit, sl)

  fun ibmComputeString (s : string) : Word32.word =
    ibmCompute (Byte.stringToBytes s)

  fun ccittUpdateByte (crc : Word32.word, b : Word8.word) : Word32.word =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (Word32.>> (crc, 0w8), bw), 0wxFF))
    in
      Word32.andb (Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (ccittTable, idx)), 0wxFFFF)
    end

  fun ccittUpdateSlice (crc0 : Word32.word, sl : Word8VectorSlice.slice) : Word32.word =
    let
      val n = Word8VectorSlice.length sl
      fun loop (i, crc) =
        if i >= n then crc
        else loop (i + 1, ccittUpdateByte (crc, Word8VectorSlice.sub (sl, i)))
    in
      loop (0, Word32.andb (crc0, 0wxFFFF))
    end

  fun ccittUpdateArraySlice (crc0 : Word32.word, sl : Word8ArraySlice.slice) : Word32.word =
    let
      val n = Word8ArraySlice.length sl
      fun loop (i, crc) =
        if i >= n then crc
        else loop (i + 1, ccittUpdateByte (crc, Word8ArraySlice.sub (sl, i)))
    in
      loop (0, Word32.andb (crc0, 0wxFFFF))
    end

  fun ccittCompute (v : Word8Vector.vector) : Word32.word =
    ccittUpdateSlice (ccittInit, Word8VectorSlice.full v)

  (* ---- CRC-16-BUYPASS / UMTS / FLAC (0x8005 MSB-first) ---- *)

  val buypassInit : Word32.word = 0w0

  val buypassTable : Word32.word vector =
    Vector.tabulate (256, fn i =>
      let
        fun step (k, r) =
          if k >= 8 then r
          else
            let val hi = Word32.andb (r, 0wx8000)
                val r1 = Word32.andb (Word32.<< (r, 0w1), 0wxFFFF)
            in step (k + 1, if hi <> 0w0 then Word32.xorb (r1, 0wx8005) else r1) end
      in step (0, Word32.<< (Word32.fromInt i, 0w8)) end)

  fun buypassUpdateByte (crc : Word32.word, b : Word8.word) : Word32.word =
    let
      val bw = Word32.fromInt (Word8.toInt b)
      val idx = Word32.toInt (Word32.andb (Word32.xorb (Word32.>> (crc, 0w8), bw), 0wxFF))
    in
      Word32.andb (Word32.xorb (Word32.<< (crc, 0w8), Vector.sub (buypassTable, idx)), 0wxFFFF)
    end

  fun buypassUpdateSlice (crc0 : Word32.word, sl : Word8VectorSlice.slice) : Word32.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun loop (i, crc) =
        if i >= stop then crc
        else loop (i + 1, buypassUpdateByte (crc, Word8Vector.sub (v, i)))
    in loop (start, Word32.andb (crc0, 0wxFFFF)) end

  fun buypassUpdate (crc, v) = buypassUpdateSlice (crc, Word8VectorSlice.full v)
  fun buypassCompute v = buypassUpdate (buypassInit, v)
  fun buypassComputeSlice sl = buypassUpdateSlice (buypassInit, sl)
end
