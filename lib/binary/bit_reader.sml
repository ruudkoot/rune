(* Plain MSB-first and LSB-first bit-level reader for byte slices (`lib/binary`).

   Implements: BIT_READER *)
structure BitReader :> BIT_READER =
struct
  datatype bit_order = MsbFirst | LsbFirst

  type t = {
    ord : bit_order,
    vec : Word8Vector.vector,
    base : int,
    len : int,
    bytePos : int ref,
    bitBuf : Word.word ref,
    bitCnt : int ref
  }

  exception BitEof

  val pow16 : IntInf.int = IntInf.fromInt 65536
  val pow32 : IntInf.int = IntInf.* (pow16, pow16)

  fun fromSlice (ord : bit_order, sl : Word8VectorSlice.slice) : t =
    let
      val (vec, base, len) = Word8VectorSlice.base sl
    in
      {ord = ord,
       vec = vec,
       base = base,
       len = len,
       bytePos = ref 0,
       bitBuf = ref 0w0,
       bitCnt = ref 0}
    end

  fun fromVector (ord : bit_order, v : Word8Vector.vector) : t =
    {ord = ord,
     vec = v,
     base = 0,
     len = Word8Vector.length v,
     bytePos = ref 0,
     bitBuf = ref 0w0,
     bitCnt = ref 0}

  fun bitPosition (r : t) : int =
    !(#bytePos r) * 8 - !(#bitCnt r)

  fun remainingBits (r : t) : int =
    (#len r - !(#bytePos r)) * 8 + !(#bitCnt r)

  fun refill (r : t) : unit =
    let
      val bp = !(#bytePos r)
    in
      if bp >= #len r then raise BitEof
      else
        let
          val b = Word8.toInt (Word8Vector.sub (#vec r, #base r + bp))
        in
          #bytePos r := bp + 1;
          #bitBuf r := Word.fromInt b;
          #bitCnt r := 8
        end
    end

  fun readBit (r : t) : int =
    let
      val () = if !(#bitCnt r) = 0 then refill r else ()
    in
      case #ord r of
        MsbFirst =>
          let
            val c = !(#bitCnt r) - 1
            val () = #bitCnt r := c
            val bit =
              if c = 0 then Word.andb (!(#bitBuf r), 0w1)
              else Word.andb (Word.>> (!(#bitBuf r), Word.fromInt c), 0w1)
          in
            Word.toInt bit
          end
      | LsbFirst =>
          let
            val bit = Word.andb (!(#bitBuf r), 0w1)
          in
            #bitBuf r := Word.>> (!(#bitBuf r), 0w1);
            #bitCnt r := !(#bitCnt r) - 1;
            Word.toInt bit
          end
    end

  fun readBits (r : t, n : int) : Word32.word =
    if n < 0 orelse n > 32 then raise Domain
    else if remainingBits r < n then raise BitEof
    else
      case #ord r of
        MsbFirst =>
          let
            fun go (k, acc) =
              if k >= n then acc
              else
                let val b = Word32.fromInt (readBit r)
                in go (k + 1, Word32.orb (Word32.<< (acc, 0w1), b)) end
          in
            go (0, 0w0)
          end
      | LsbFirst =>
          let
            fun go (k, acc) =
              if k >= n then acc
              else if readBit r = 0 then go (k + 1, acc)
              else if k = 0 then go (1, Word32.orb (acc, 0w1))
              else go (k + 1, Word32.orb (acc, Word32.<< (0w1, Word.fromInt k)))
          in
            go (0, 0w0)
          end

  fun readBits64 (r : t, n : int) : Word64.word =
    if n < 0 orelse n > 64 then raise Domain
    else if remainingBits r < n then raise BitEof
    else
      case #ord r of
        MsbFirst =>
          let
            fun go (k, acc) =
              if k >= n then acc
              else
                let val b = Word64.fromInt (readBit r)
                in go (k + 1, Word64.orb (Word64.<< (acc, 0w1), b)) end
          in
            go (0, 0w0)
          end
      | LsbFirst =>
          let
            fun go (k, acc) =
              if k >= n then acc
              else if readBit r = 0 then go (k + 1, acc)
              else if k = 0 then go (1, Word64.orb (acc, 0w1))
              else go (k + 1, Word64.orb (acc, Word64.<< (0w1, Word.fromInt k)))
          in
            go (0, 0w0)
          end

  fun word64ToInf (u : Word64.word) : IntInf.int =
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

  fun pow2Inf (n : int) : IntInf.int =
    IntInf.<< (IntInf.fromInt 1, Word.fromInt n)

  fun readSigned (r : t, n : int) : IntInf.int =
    if n < 1 orelse n > 64 then raise Domain
    else
      let
        val u = readBits64 (r, n)
        val isNeg =
          if n = 1 then Word64.andb (u, 0w1) <> 0w0
          else Word64.andb (u, Word64.<< (0w1, Word.fromInt (n - 1))) <> 0w0
        val uInf = word64ToInf u
      in
        if isNeg then IntInf.- (uInf, pow2Inf n) else uInf
      end

  fun alignToByte (r : t) : unit =
    (#bitCnt r := 0; #bitBuf r := 0w0)
end
