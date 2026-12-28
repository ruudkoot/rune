(* CRAM varints (ITF8, LTF8, u7), little-endian fixed integers, and CRC-32
   helpers for CRAM containers, headers, slices, and blocks.

   Internal to `BioCram` (not exported from the `bio` library). *)
structure CramVarint =
struct
  fun failFormat (code, msg) =
    raise BioError.BioError {
      kind = BioError.Format,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failCodec (code, msg) =
    raise BioError.BioError {
      kind = BioError.Codec,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun failLimit (code, msg) =
    raise BioError.BioError {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun byteAtBounded (v, i, endPos) =
    if i < 0 orelse i >= endPos orelse i >= Word8Vector.length v then
      failFormat ("CRAM-TRUNCATED", "unexpected end of CRAM stream")
    else
      Word8.toInt (Word8Vector.sub (v, i))

  fun byteAt (v, i) = byteAtBounded (v, i, Word8Vector.length v)

  fun wordAtBounded (v, i, endPos) =
    Word32.fromInt (byteAtBounded (v, i, endPos))

  fun wordAt (v, i) = wordAtBounded (v, i, Word8Vector.length v)

  fun word32ToInt32 (w : Word32.word) : Int32.int =
    let
      val signBit : Word32.word = 0wx80000000
      val mask31 : Word32.word = 0wx7fffffff
    in
      if Word32.andb (w, signBit) <> 0w0 then
        let
          val mag = Word32.toLargeInt (Word32.andb (Word32.notb w, mask31)) + 1
        in
          Int32.fromLarge (~ mag)
        end
      else
        Int32.fromLarge (Word32.toLargeInt w)
    end

  fun int32ToWord32 (x : Int32.int) : Word32.word =
    if x >= 0 then
      Word32.fromLargeInt (Int32.toLarge x)
    else
      let
        val mag = ~(Int32.toLarge x)
        val w = Word32.fromLargeInt (mag - 1)
      in
        Word32.orb (0wx80000000 : Word32.word,
          Word32.andb (Word32.notb w, 0wx7fffffff : Word32.word))
      end

  fun word64ToInt64 (w : Word64.word) : Int64.int =
    let
      val signBit : Word64.word = 0wx8000000000000000
      val mask63 : Word64.word = 0wx7fffffffffffffff
    in
      if Word64.andb (w, signBit) <> 0w0 then
        let
          val mag = Word64.toLargeInt (Word64.andb (Word64.notb w, mask63)) + 1
        in
          Int64.fromLarge (~ mag)
        end
      else
        Int64.fromLarge (Word64.toLargeInt w)
    end

  fun int64ToWord64 (x : Int64.int) : Word64.word =
    if x >= 0 then
      Word64.fromLargeInt (Int64.toLarge x)
    else
      let
        val mag = ~(Int64.toLarge x)
        val w = Word64.fromLargeInt (mag - 1)
      in
        Word64.orb (0wx8000000000000000 : Word64.word,
          Word64.andb (Word64.notb w, 0wx7fffffffffffffff : Word64.word))
      end

  (* Read 1..5 byte CRAM ITF8 signed 32-bit integer from vector slice [pos, endPos). *)
  fun readItf8Bounded (v : Word8Vector.vector, pos : int, endPos : int) : Int32.int * int =
    let
      val b0 = byteAtBounded (v, pos, endPos)
    in
      if b0 < 128 then
        (Int32.fromInt b0, pos + 1)
      else if b0 < 192 then
        let
          val b1 = byteAtBounded (v, pos + 1, endPos)
          val w = Word32.orb (Word32.<< (Word32.fromInt (b0 mod 64), 0w8), Word32.fromInt b1)
        in
          (word32ToInt32 w, pos + 2)
        end
      else if b0 < 224 then
        let
          val b1 = byteAtBounded (v, pos + 1, endPos)
          val b2 = byteAtBounded (v, pos + 2, endPos)
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 32), 0w16),
              Word32.orb (Word32.<< (Word32.fromInt b1, 0w8), Word32.fromInt b2))
        in
          (word32ToInt32 w, pos + 3)
        end
      else if b0 < 240 then
        let
          val b1 = byteAtBounded (v, pos + 1, endPos)
          val b2 = byteAtBounded (v, pos + 2, endPos)
          val b3 = byteAtBounded (v, pos + 3, endPos)
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 16), 0w24),
              Word32.orb (
                Word32.<< (Word32.fromInt b1, 0w16),
                Word32.orb (Word32.<< (Word32.fromInt b2, 0w8), Word32.fromInt b3)))
        in
          (word32ToInt32 w, pos + 4)
        end
      else
        let
          val b1 = byteAtBounded (v, pos + 1, endPos)
          val b2 = byteAtBounded (v, pos + 2, endPos)
          val b3 = byteAtBounded (v, pos + 3, endPos)
          val b4 = byteAtBounded (v, pos + 4, endPos)
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 16), 0w28),
              Word32.orb (
                Word32.<< (Word32.fromInt b1, 0w20),
                Word32.orb (
                  Word32.<< (Word32.fromInt b2, 0w12),
                  Word32.orb (Word32.<< (Word32.fromInt b3, 0w4), Word32.fromInt (b4 mod 16)))))
        in
          (word32ToInt32 w, pos + 5)
        end
    end

  fun readItf8 (v : Word8Vector.vector, pos : int) : Int32.int * int =
    readItf8Bounded (v, pos, Word8Vector.length v)

  fun readItf8IntBounded (v : Word8Vector.vector, pos : int, endPos : int) : int * int =
    let
      val (x, next) = readItf8Bounded (v, pos, endPos)
      val n = Int32.toInt x
        handle Overflow => failLimit ("CRAM-ITF8-OVERFLOW", "ITF8 value exceeds platform int")
    in
      (n, next)
    end

  fun readItf8Int (v : Word8Vector.vector, pos : int) : int * int =
    readItf8IntBounded (v, pos, Word8Vector.length v)

  fun readItf8FromReader (r : ByteReader.t) : Int32.int * ByteReader.t =
    let
      fun nextByte cur =
        ByteReader.readU8 cur
        handle ByteReader.Truncated _ => failFormat ("CRAM-TRUNCATED", "unexpected end of CRAM stream")
      val (b0, r1) = nextByte r
    in
      if b0 < 128 then
        (Int32.fromInt b0, r1)
      else if b0 < 192 then
        let
          val (b1, r2) = nextByte r1
          val w = Word32.orb (Word32.<< (Word32.fromInt (b0 mod 64), 0w8), Word32.fromInt b1)
        in
          (word32ToInt32 w, r2)
        end
      else if b0 < 224 then
        let
          val (b1, r2) = nextByte r1
          val (b2, r3) = nextByte r2
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 32), 0w16),
              Word32.orb (Word32.<< (Word32.fromInt b1, 0w8), Word32.fromInt b2))
        in
          (word32ToInt32 w, r3)
        end
      else if b0 < 240 then
        let
          val (b1, r2) = nextByte r1
          val (b2, r3) = nextByte r2
          val (b3, r4) = nextByte r3
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 16), 0w24),
              Word32.orb (
                Word32.<< (Word32.fromInt b1, 0w16),
                Word32.orb (Word32.<< (Word32.fromInt b2, 0w8), Word32.fromInt b3)))
        in
          (word32ToInt32 w, r4)
        end
      else
        let
          val (b1, r2) = nextByte r1
          val (b2, r3) = nextByte r2
          val (b3, r4) = nextByte r3
          val (b4, r5) = nextByte r4
          val w =
            Word32.orb (
              Word32.<< (Word32.fromInt (b0 mod 16), 0w28),
              Word32.orb (
                Word32.<< (Word32.fromInt b1, 0w20),
                Word32.orb (
                  Word32.<< (Word32.fromInt b2, 0w12),
                  Word32.orb (Word32.<< (Word32.fromInt b3, 0w4), Word32.fromInt (b4 mod 16)))))
        in
          (word32ToInt32 w, r5)
        end
    end

  fun pushB (buf : ByteBuf.t, w : Word32.word) =
    ByteBuf.pushByte (buf, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxff : Word32.word))))

  fun writeItf8 (buf : ByteBuf.t, x : Int32.int) : unit =
    let
      val u = int32ToWord32 x
    in
      if Word32.< (u, 0wx80 : Word32.word) then
        pushB (buf, u)
      else if Word32.< (u, 0wx4000 : Word32.word) then
        (pushB (buf, Word32.orb (0wx80 : Word32.word, Word32.>> (u, 0w8)));
         pushB (buf, u))
      else if Word32.< (u, 0wx200000 : Word32.word) then
        (pushB (buf, Word32.orb (0wxc0 : Word32.word, Word32.>> (u, 0w16)));
         pushB (buf, Word32.>> (u, 0w8));
         pushB (buf, u))
      else if Word32.< (u, 0wx10000000 : Word32.word) then
        (pushB (buf, Word32.orb (0wxe0 : Word32.word, Word32.>> (u, 0w24)));
         pushB (buf, Word32.>> (u, 0w16));
         pushB (buf, Word32.>> (u, 0w8));
         pushB (buf, u))
      else
        (pushB (buf, Word32.orb (0wxf0 : Word32.word, Word32.>> (u, 0w28)));
         pushB (buf, Word32.>> (u, 0w20));
         pushB (buf, Word32.>> (u, 0w12));
         pushB (buf, Word32.>> (u, 0w4));
         pushB (buf, Word32.andb (u, 0wx0f : Word32.word)))
    end

  fun countLeadingOnes8 (b : int) : int =
    let
      fun loop (n, mask) =
        if n >= 8 orelse (b div mask) mod 2 = 0 then n
        else loop (n + 1, mask div 2)
    in
      loop (0, 128)
    end

  (* Read 1..9 byte CRAM LTF8 signed 64-bit integer from vector. *)
  fun readLtf8 (v : Word8Vector.vector, pos : int) : Int64.int * int =
    let
      val b0 = byteAt (v, pos)
      val n = countLeadingOnes8 b0
    in
      if n = 0 then
        (Int64.fromInt b0, pos + 1)
      else
        let
          val init =
            if n = 8 then (0w0 : Word64.word)
            else
              let val mask = Word64.fromInt (Word.toInt (Word.<< (0w1, Word.fromInt (7 - n))) - 1)
              in Word64.andb (Word64.fromInt b0, mask)
              end
          fun loop (i, acc) =
            if i >= n then acc
            else
              let
                val bi = Word64.fromInt (byteAt (v, pos + 1 + i))
              in
                loop (i + 1, Word64.orb (Word64.<< (acc, 0w8), bi))
              end
          val w = loop (0, init)
        in
          (word64ToInt64 w, pos + 1 + n)
        end
    end

  fun readLtf8FromReader (r : ByteReader.t) : Int64.int * ByteReader.t =
    let
      fun nextByte cur =
        ByteReader.readU8 cur
        handle ByteReader.Truncated _ => failFormat ("CRAM-TRUNCATED", "unexpected end of CRAM stream")
      val (b0, r1) = nextByte r
      val n = countLeadingOnes8 b0
    in
      if n = 0 then
        (Int64.fromInt b0, r1)
      else
        let
          val init =
            if n = 8 then (0w0 : Word64.word)
            else
              let val mask = Word64.fromInt (Word.toInt (Word.<< (0w1, Word.fromInt (7 - n))) - 1)
              in Word64.andb (Word64.fromInt b0, mask)
              end
          fun loop (i, acc, cur) =
            if i >= n then (acc, cur)
            else
              let
                val (bi, nxt) = nextByte cur
              in
                loop (i + 1, Word64.orb (Word64.<< (acc, 0w8), Word64.fromInt bi), nxt)
              end
          val (w, rf) = loop (0, init, r1)
        in
          (word64ToInt64 w, rf)
        end
    end

  fun pushB64 (buf : ByteBuf.t, w : Word64.word) =
    ByteBuf.pushByte (buf, Word8.fromInt (Word64.toInt (Word64.andb (w, 0wxff : Word64.word))))

  fun writeLtf8 (buf : ByteBuf.t, x : Int64.int) : unit =
    let
      val u = int64ToWord64 x
      val b1 : Word64.word = 0wx80
      val b2 : Word64.word = 0wx4000
      val b3 : Word64.word = 0wx200000
      val b4 : Word64.word = 0wx10000000
      val b5 : Word64.word = 0wx800000000
      val b6 : Word64.word = 0wx40000000000
      val b7 : Word64.word = 0wx2000000000000
      val b8 : Word64.word = 0wx100000000000000
    in
      if Word64.< (u, b1) then
        pushB64 (buf, u)
      else if Word64.< (u, b2) then
        (pushB64 (buf, Word64.orb (0wx80 : Word64.word, Word64.>> (u, 0w8)));
         pushB64 (buf, u))
      else if Word64.< (u, b3) then
        (pushB64 (buf, Word64.orb (0wxc0 : Word64.word, Word64.>> (u, 0w16)));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else if Word64.< (u, b4) then
        (pushB64 (buf, Word64.orb (0wxe0 : Word64.word, Word64.>> (u, 0w24)));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else if Word64.< (u, b5) then
        (pushB64 (buf, Word64.orb (0wxf0 : Word64.word, Word64.>> (u, 0w32)));
         pushB64 (buf, Word64.>> (u, 0w24));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else if Word64.< (u, b6) then
        (pushB64 (buf, Word64.orb (0wxf8 : Word64.word, Word64.>> (u, 0w40)));
         pushB64 (buf, Word64.>> (u, 0w32));
         pushB64 (buf, Word64.>> (u, 0w24));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else if Word64.< (u, b7) then
        (pushB64 (buf, Word64.orb (0wxfc : Word64.word, Word64.>> (u, 0w48)));
         pushB64 (buf, Word64.>> (u, 0w40));
         pushB64 (buf, Word64.>> (u, 0w32));
         pushB64 (buf, Word64.>> (u, 0w24));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else if Word64.< (u, b8) then
        (pushB64 (buf, Word64.orb (0wxfe : Word64.word, Word64.>> (u, 0w56)));
         pushB64 (buf, Word64.>> (u, 0w48));
         pushB64 (buf, Word64.>> (u, 0w40));
         pushB64 (buf, Word64.>> (u, 0w32));
         pushB64 (buf, Word64.>> (u, 0w24));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
      else
        (ByteBuf.pushByte (buf, 0wxff);
         pushB64 (buf, Word64.>> (u, 0w56));
         pushB64 (buf, Word64.>> (u, 0w48));
         pushB64 (buf, Word64.>> (u, 0w40));
         pushB64 (buf, Word64.>> (u, 0w32));
         pushB64 (buf, Word64.>> (u, 0w24));
         pushB64 (buf, Word64.>> (u, 0w16));
         pushB64 (buf, Word64.>> (u, 0w8));
         pushB64 (buf, u))
    end

  (* Read CRAM 3.1 uint7 big-endian 7-bit-per-byte varint bounded by endPos. *)
  fun readU7Bounded (v : Word8Vector.vector, pos : int, endPos : int) : int * int =
    let
      val maxIntInf = IntInf.fromInt (case Int.maxInt of SOME m => m | NONE => 1073741823)
      fun loop (p, acc : IntInf.int, count) =
        if count >= 6 then
          failCodec ("CRAM-U7-OVERFLOW", "CRAM 3.1 u7 varint too long")
        else
          let
            val b = byteAtBounded (v, p, endPos)
            val nextAcc = acc * 128 + IntInf.fromInt (b mod 128)
          in
            if nextAcc > maxIntInf then
              failLimit ("CRAM-U7-OVERFLOW", "CRAM 3.1 u7 varint exceeds platform int")
            else if b < 128 then
              (IntInf.toInt nextAcc, p + 1)
            else
              loop (p + 1, nextAcc, count + 1)
          end
    in
      loop (pos, 0, 0)
    end

  fun readU7 (v : Word8Vector.vector, pos : int) : int * int =
    readU7Bounded (v, pos, Word8Vector.length v)

  fun readU7CappedBounded (maxOut : int) (v : Word8Vector.vector, pos : int, endPos : int) : int * int =
    let
      val (sz, next) = readU7Bounded (v, pos, endPos)
    in
      if sz < 0 orelse sz > maxOut then
        failLimit ("CRAM-CODEC-LIMIT", "decoded CRAM codec size exceeds limit")
      else
        (sz, next)
    end

  fun readU7Capped (maxOut : int) (v : Word8Vector.vector, pos : int) : int * int =
    readU7CappedBounded maxOut (v, pos, Word8Vector.length v)

  fun writeU7 (buf : ByteBuf.t, n : int) : unit =
    if n < 0 then
      failCodec ("CRAM-U7-NEG", "negative u7 value")
    else
      let
        fun collect (x, acc) =
          let
            val lo = x mod 128
            val hi = x div 128
            val acc' = lo :: acc
          in
            if hi = 0 then acc'
            else collect (hi, acc')
          end
        val parts = collect (n, [])
        fun emit [] = ()
          | emit [last] = ByteBuf.pushByte (buf, Word8.fromInt last)
          | emit (h :: t) = (ByteBuf.pushByte (buf, Word8.fromInt (h + 128)); emit t)
      in
        emit parts
      end

  fun readU32LeBounded (v : Word8Vector.vector, pos : int, endPos : int) : Word32.word * int =
    let
      val b0 = wordAtBounded (v, pos, endPos)
      val b1 = wordAtBounded (v, pos + 1, endPos)
      val b2 = wordAtBounded (v, pos + 2, endPos)
      val b3 = wordAtBounded (v, pos + 3, endPos)
      val w =
        Word32.orb (b0,
          Word32.orb (Word32.<< (b1, 0w8),
            Word32.orb (Word32.<< (b2, 0w16), Word32.<< (b3, 0w24))))
    in
      (w, pos + 4)
    end

  fun readU32Le (v : Word8Vector.vector, pos : int) : Word32.word * int =
    readU32LeBounded (v, pos, Word8Vector.length v)

  fun writeU32Le (buf : ByteBuf.t, w : Word32.word) : unit =
    (pushB (buf, w);
     pushB (buf, Word32.>> (w, 0w8));
     pushB (buf, Word32.>> (w, 0w16));
     pushB (buf, Word32.>> (w, 0w24)))

  fun readI32Le (v : Word8Vector.vector, pos : int) : Int32.int * int =
    let
      val (w, next) = readU32Le (v, pos)
    in
      (word32ToInt32 w, next)
    end

  fun writeI32Le (buf : ByteBuf.t, x : Int32.int) : unit =
    writeU32Le (buf, int32ToWord32 x)

  fun crc32 (v : Word8Vector.vector) : Word32.word =
    Crc32.compute v

  fun crc32Slice (v : Word8Vector.vector, off : int, len : int) : Word32.word =
    Crc32.computeSlice (Word8VectorSlice.slice (v, off, SOME len))
end
