(* Internal big-endian bit reader/writer, RFC 9639 UTF-8 36-bit integer codec,
   and ZigZag / Rice / Rice2 coding helpers for lib/flac
   (docs/plans/lib/flac.md, M2). *)
structure FlacBits =
struct
  exception BitEof
  exception BitFormat of string

  (* ---- Big-Endian Bit Reader over Word8Vector ---- *)

  type reader = {
    vec : Word8Vector.vector,
    stop : int,
    bytePos : int ref,
    bitBuf : Word32.word ref,
    bitCount : int ref
  }

  fun newReader (v : Word8Vector.vector, start : int, len : int) : reader = {
    vec = v,
    stop = Int.min (Word8Vector.length v, start + len),
    bytePos = ref start,
    bitBuf = ref (0w0 : Word32.word),
    bitCount = ref 0
  }

  fun byteOffset (r : reader) : int =
    !(#bytePos r) - (!(#bitCount r) div 8)

  fun alignToByte (r : reader) : unit =
    let
      val rem = !(#bitCount r) mod 8
    in
      if rem = 0 then ()
      else (
        #bitCount r := !(#bitCount r) - rem;
        #bitBuf r := Word32.andb (!(#bitBuf r), Word32.<< (0w1, Word.fromInt (!(#bitCount r))) - 0w1)
      )
    end

  fun readByteAligned (r : reader) : Word8.word =
    if !(#bitCount r) >= 8 then
      let
        val bc = !(#bitCount r) - 8
        val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (!(#bitBuf r), Word.fromInt bc), 0wxFF)))
      in
        #bitCount r := bc;
        #bitBuf r := (if bc = 0 then 0w0 else Word32.andb (!(#bitBuf r), Word32.<< (0w1, Word.fromInt bc) - 0w1));
        b
      end
    else
      let val p = !(#bytePos r)
      in
        if p >= #stop r then raise BitEof
        else (#bytePos r := p + 1; Word8Vector.sub (#vec r, p))
      end

  fun refill (r : reader, need : int) : unit =
    let
      fun lp () =
        if !(#bitCount r) >= need then ()
        else
          let val p = !(#bytePos r)
          in
            if p >= #stop r then raise BitEof
            else (
              #bytePos r := p + 1;
              #bitBuf r := Word32.orb (Word32.<< (!(#bitBuf r), 0w8), Word32.fromInt (Word8.toInt (Word8Vector.sub (#vec r, p))));
              #bitCount r := !(#bitCount r) + 8;
              lp ()
            )
          end
    in lp () end

  (* Read 0..24 unsigned bits as int *)
  fun readBitsU (r : reader, n : int) : int =
    if n = 0 then 0
    else if n <= 24 then
      let
        val () = refill (r, n)
        val bc = !(#bitCount r) - n
        val v = Word32.toInt (Word32.>> (!(#bitBuf r), Word.fromInt bc))
      in
        #bitCount r := bc;
        #bitBuf r := (if bc = 0 then 0w0 else Word32.andb (!(#bitBuf r), Word32.<< (0w1, Word.fromInt bc) - 0w1));
        v
      end
    else
      let
        val hiN = n - 16
        val hi = readBitsU (r, hiN)
        val lo = readBitsU (r, 16)
      in hi * 65536 + lo end

  (* Read 0..33 unsigned bits as IntInf.int (supports 32-bit PCM + 33-bit side channel!) *)
  fun readBitsUInf (r : reader, n : int) : IntInf.int =
    if n <= 24 then IntInf.fromInt (readBitsU (r, n))
    else
      let
        val hiN = n - 16
        val hi = readBitsUInf (r, hiN)
        val lo = IntInf.fromInt (readBitsU (r, 16))
      in IntInf.+ (IntInf.* (hi, IntInf.fromInt 65536), lo) end

  (* Read 1..24 signed two's-complement bits as int *)
  fun readBitsS (r : reader, n : int) : int =
    let
      val u = readBitsU (r, n)
      val half = Word.toInt (Word.<< (0w1, Word.fromInt (n - 1)))
    in if u >= half then u - half * 2 else u end

  (* Read 1..33 signed two's-complement bits as IntInf.int *)
  fun readBitsSInf (r : reader, n : int) : IntInf.int =
    if n <= 24 then IntInf.fromInt (readBitsS (r, n))
    else
      let
        val u = readBitsUInf (r, n)
        val half = IntInf.pow (IntInf.fromInt 2, n - 1)
      in if IntInf.>= (u, half) then IntInf.- (u, IntInf.* (half, IntInf.fromInt 2)) else u end

  (* Read Rice unary quotient: count zero bits until terminating 1 bit (bounded against DoS!) *)
  fun readUnary (r : reader) : int =
    let
      val maxZeros = 1048576
      fun lp acc =
        if acc > maxZeros then raise BitFormat "unary Rice quotient exceeded bound"
        else if !(#bitCount r) = 0 then
          let val p = !(#bytePos r)
          in
            if p >= #stop r then raise BitEof
            else
              let val b = Word8.toInt (Word8Vector.sub (#vec r, p))
              in
                #bytePos r := p + 1;
                if b = 0 then lp (acc + 8)
                else (
                  #bitBuf r := Word32.fromInt b;
                  #bitCount r := 8;
                  lp acc
                )
              end
          end
        else
          let
            val bc = !(#bitCount r) - 1
            val bit = Word32.>> (!(#bitBuf r), Word.fromInt bc)
          in
            #bitCount r := bc;
            #bitBuf r := (if bc = 0 then 0w0 else Word32.andb (!(#bitBuf r), Word32.<< (0w1, Word.fromInt bc) - 0w1));
            if bit <> 0w0 then acc else lp (acc + 1)
          end
    in lp 0 end

  (* RFC 9639 UTF-8-coded 31/36-bit unsigned integer (1..7 bytes) *)
  fun readUtf8U64 (r : reader) : IntInf.int =
    let
      val b0 = Word8.toInt (readByteAligned r)
      fun readCont (rem, acc : IntInf.int) =
        if rem <= 0 then acc
        else
          let val b = Word8.toInt (readByteAligned r)
          in
            if b < 0x80 orelse b >= 0xC0 then raise BitFormat "invalid UTF-8 continuation byte in frame header"
            else readCont (rem - 1, IntInf.+ (IntInf.* (acc, IntInf.fromInt 64), IntInf.fromInt (b - 0x80)))
          end
    in
      if b0 < 0x80 then IntInf.fromInt b0
      else if b0 >= 0xC0 andalso b0 < 0xE0 then readCont (1, IntInf.fromInt (b0 - 0xC0))
      else if b0 >= 0xE0 andalso b0 < 0xF0 then readCont (2, IntInf.fromInt (b0 - 0xE0))
      else if b0 >= 0xF0 andalso b0 < 0xF8 then readCont (3, IntInf.fromInt (b0 - 0xF0))
      else if b0 >= 0xF8 andalso b0 < 0xFC then readCont (4, IntInf.fromInt (b0 - 0xF8))
      else if b0 >= 0xFC andalso b0 < 0xFE then readCont (5, IntInf.fromInt (b0 - 0xFC))
      else if b0 = 0xFE then readCont (6, IntInf.fromInt 0)
      else raise BitFormat "invalid UTF-8 leading byte 0xFF in frame header"
    end

  fun zigzagDecode (u : int) : int =
    if u mod 2 = 0 then u div 2 else ~(u div 2) - 1

  fun zigzagDecodeInf (u : IntInf.int) : IntInf.int =
    let val (q, r) = IntInf.quotRem (u, IntInf.fromInt 2)
    in if r = IntInf.fromInt 0 then q else IntInf.- (IntInf.~ q, IntInf.fromInt 1) end

  fun zigzagEncode (s : int) : int =
    if s >= 0 then s * 2 else (~s) * 2 - 1

  fun zigzagEncodeInf (s : IntInf.int) : IntInf.int =
    if IntInf.>= (s, IntInf.fromInt 0) then IntInf.* (s, IntInf.fromInt 2)
    else IntInf.- (IntInf.* (IntInf.~ s, IntInf.fromInt 2), IntInf.fromInt 1)

  (* ---- Big-Endian Bit Writer over ByteBuf ---- *)

  type writer = {
    buf : ByteBuf.t,
    bitBuf : Word32.word ref,
    bitCount : int ref
  }

  fun newWriter (cap : int) : writer = {
    buf = ByteBuf.new cap,
    bitBuf = ref (0w0 : Word32.word),
    bitCount = ref 0
  }

  fun flushFullBytes (w : writer) : unit =
    let
      fun lp () =
        if !(#bitCount w) < 8 then ()
        else
          let
            val bc = !(#bitCount w) - 8
            val b = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (!(#bitBuf w), Word.fromInt bc), 0wxFF)))
          in
            ByteBuf.pushByte (#buf w, b);
            #bitCount w := bc;
            #bitBuf w := (if bc = 0 then 0w0 else Word32.andb (!(#bitBuf w), Word32.<< (0w1, Word.fromInt bc) - 0w1));
            lp ()
          end
    in lp () end

  fun writeBitsU (w : writer, n : int, v : int) : unit =
    if n <= 0 then ()
    else if n <= 24 then
      let
        val mask = Word32.<< (0w1, Word.fromInt n) - 0w1
        val bits = Word32.andb (Word32.fromInt v, mask)
      in
        #bitBuf w := Word32.orb (Word32.<< (!(#bitBuf w), Word.fromInt n), bits);
        #bitCount w := !(#bitCount w) + n;
        flushFullBytes w
      end
    else
      let
        val hiN = n - 16
        val hi = Word.toInt (Word.>> (Word.fromInt v, 0w16))
        val lo = Word.toInt (Word.andb (Word.fromInt v, 0wxFFFF))
      in writeBitsU (w, hiN, hi); writeBitsU (w, 16, lo) end

  fun writeBitsUInf (w : writer, n : int, v : IntInf.int) : unit =
    if n <= 24 then writeBitsU (w, n, IntInf.toInt (IntInf.mod (v, IntInf.pow (IntInf.fromInt 2, n))))
    else
      let
        val p16 = IntInf.fromInt 65536
        val hi = IntInf.div (v, p16)
        val lo = IntInf.toInt (IntInf.mod (v, p16))
      in writeBitsUInf (w, n - 16, hi); writeBitsU (w, 16, lo) end

  fun writeBitsS (w : writer, n : int, v : int) : unit =
    let
      val u = if v < 0 then v + Word.toInt (Word.<< (0w1, Word.fromInt n)) else v
    in writeBitsU (w, n, u) end

  fun writeBitsSInf (w : writer, n : int, v : IntInf.int) : unit =
    if n <= 24 then writeBitsS (w, n, IntInf.toInt v)
    else
      let
        val p = IntInf.pow (IntInf.fromInt 2, n)
        val u = if IntInf.< (v, IntInf.fromInt 0) then IntInf.+ (v, p) else v
      in writeBitsUInf (w, n, u) end

  fun writeUnary (w : writer, zeros : int) : unit =
    let
      fun emitZ k =
        if k <= 0 then writeBitsU (w, 1, 1)
        else if k >= 24 then (writeBitsU (w, 24, 0); emitZ (k - 24))
        else (writeBitsU (w, k, 0); writeBitsU (w, 1, 1))
    in emitZ zeros end

  fun padToByte (w : writer) : unit =
    let val bc = !(#bitCount w)
    in if bc > 0 then writeBitsU (w, 8 - bc, 0) else () end

  fun writeUtf8U64 (w : writer, n : IntInf.int) : unit =
    let
      fun pushB b = writeBitsU (w, 8, b)
      fun emitRest (k, v) =
        if k <= 0 then ()
        else
          let
            val shift = IntInf.pow (IntInf.fromInt 64, k - 1)
            val d = IntInf.toInt (IntInf.mod (IntInf.div (v, shift), IntInf.fromInt 64))
          in pushB (0x80 + d); emitRest (k - 1, v) end
    in
      if IntInf.< (n, IntInf.fromInt 0x80) then pushB (IntInf.toInt n)
      else if IntInf.< (n, IntInf.fromInt 0x800) then
        (pushB (0xC0 + IntInf.toInt (IntInf.div (n, IntInf.fromInt 64))); emitRest (1, n))
      else if IntInf.< (n, IntInf.fromInt 0x10000) then
        (pushB (0xE0 + IntInf.toInt (IntInf.div (n, IntInf.fromInt 4096))); emitRest (2, n))
      else if IntInf.< (n, IntInf.fromInt 0x200000) then
        (pushB (0xF0 + IntInf.toInt (IntInf.div (n, IntInf.fromInt 262144))); emitRest (3, n))
      else if IntInf.< (n, IntInf.fromInt 0x4000000) then
        (pushB (0xF8 + IntInf.toInt (IntInf.div (n, IntInf.fromInt 16777216))); emitRest (4, n))
      else if IntInf.< (n, IntInf.pow (IntInf.fromInt 2, 31)) then
        (pushB (0xFC + IntInf.toInt (IntInf.div (n, IntInf.pow (IntInf.fromInt 2, 30)))); emitRest (5, n))
      else
        (pushB 0xFE; emitRest (6, n))
    end

  fun toVector (w : writer) : Word8Vector.vector =
    (padToByte w; ByteBuf.toVector (#buf w))

  fun writerBuf (w : writer) : ByteBuf.t = #buf w
end
