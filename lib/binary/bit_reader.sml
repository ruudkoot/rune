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

  fun hasBits (r : t, n : int) : bool =
    let
      val remBuf = !(#bitCnt r)
    in
      if n <= remBuf then true
      else
        let
          val needBytes = (n - remBuf + 7) div 8
        in
          #len r - !(#bytePos r) >= needBytes
        end
    end

  fun lowMask (k : int) : Word.word =
    Word.- (Word.<< (0w1, Word.fromInt k), 0w1)

  fun readBits (r : t, n : int) : Word32.word =
    if n < 0 orelse n > 32 then raise Domain
    else if not (hasBits (r, n)) then raise BitEof
    else if n = 0 then 0w0
    else
      case #ord r of
        MsbFirst =>
          let
            fun go (rem : int, acc : Word32.word) : Word32.word =
              if rem = 0 then acc
              else
                let
                  val () = if !(#bitCnt r) = 0 then refill r else ()
                  val c = !(#bitCnt r)
                  val take = if rem < c then rem else c
                  val shift = c - take
                  val chunk =
                    if take = 8 then !(#bitBuf r)
                    else if shift = 0 then Word.andb (!(#bitBuf r), lowMask take)
                    else Word.andb (Word.>> (!(#bitBuf r), Word.fromInt shift), lowMask take)
                  val () = #bitCnt r := shift
                  val chunk32 = Word32.fromInt (Word.toInt chunk)
                in
                  go (rem - take, Word32.orb (Word32.<< (acc, Word.fromInt take), chunk32))
                end
          in
            go (n, 0w0)
          end
      | LsbFirst =>
          let
            fun go (pos : int, rem : int, acc : Word32.word) : Word32.word =
              if rem = 0 then acc
              else
                let
                  val () = if !(#bitCnt r) = 0 then refill r else ()
                  val c = !(#bitCnt r)
                  val take = if rem < c then rem else c
                  val buf = !(#bitBuf r)
                  val chunk =
                    if take = 8 then buf
                    else Word.andb (buf, lowMask take)
                  val () =
                    if take = c then (#bitBuf r := 0w0; #bitCnt r := 0)
                    else (#bitBuf r := Word.>> (buf, Word.fromInt take); #bitCnt r := c - take)
                  val chunk32 = Word32.fromInt (Word.toInt chunk)
                  val placed =
                    if pos = 0 then chunk32
                    else Word32.<< (chunk32, Word.fromInt pos)
                in
                  go (pos + take, rem - take, Word32.orb (acc, placed))
                end
          in
            go (0, n, 0w0)
          end

  fun readBits64 (r : t, n : int) : Word64.word =
    if n < 0 orelse n > 64 then raise Domain
    else if not (hasBits (r, n)) then raise BitEof
    else if n = 0 then 0w0
    else
      case #ord r of
        MsbFirst =>
          let
            fun go (rem : int, acc : Word64.word) : Word64.word =
              if rem = 0 then acc
              else
                let
                  val () = if !(#bitCnt r) = 0 then refill r else ()
                  val c = !(#bitCnt r)
                  val take = if rem < c then rem else c
                  val shift = c - take
                  val chunk =
                    if take = 8 then !(#bitBuf r)
                    else if shift = 0 then Word.andb (!(#bitBuf r), lowMask take)
                    else Word.andb (Word.>> (!(#bitBuf r), Word.fromInt shift), lowMask take)
                  val () = #bitCnt r := shift
                  val chunk64 = Word64.fromInt (Word.toInt chunk)
                in
                  go (rem - take, Word64.orb (Word64.<< (acc, Word.fromInt take), chunk64))
                end
          in
            go (n, 0w0)
          end
      | LsbFirst =>
          let
            fun go (pos : int, rem : int, acc : Word64.word) : Word64.word =
              if rem = 0 then acc
              else
                let
                  val () = if !(#bitCnt r) = 0 then refill r else ()
                  val c = !(#bitCnt r)
                  val take = if rem < c then rem else c
                  val buf = !(#bitBuf r)
                  val chunk =
                    if take = 8 then buf
                    else Word.andb (buf, lowMask take)
                  val () =
                    if take = c then (#bitBuf r := 0w0; #bitCnt r := 0)
                    else (#bitBuf r := Word.>> (buf, Word.fromInt take); #bitCnt r := c - take)
                  val chunk64 = Word64.fromInt (Word.toInt chunk)
                  val placed =
                    if pos = 0 then chunk64
                    else Word64.<< (chunk64, Word.fromInt pos)
                in
                  go (pos + take, rem - take, Word64.orb (acc, placed))
                end
          in
            go (0, n, 0w0)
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
    else if n <= 29 then
      let
        val u = readBits (r, n)
        val ui = Word32.toInt u
        val signBit = Word32.<< (0w1, Word.fromInt (n - 1))
      in
        if Word32.andb (u, signBit) <> 0w0 then
          IntInf.fromInt (ui - Word32.toInt (Word32.<< (0w1, Word.fromInt n)))
        else
          IntInf.fromInt ui
      end
    else
      let
        val u = readBits64 (r, n)
        val isNeg = Word64.andb (u, Word64.<< (0w1, Word.fromInt (n - 1))) <> 0w0
        val uInf = word64ToInf u
      in
        if isNeg then IntInf.- (uInf, pow2Inf n) else uInf
      end

  fun alignToByte (r : t) : unit =
    (#bitCnt r := 0; #bitBuf r := 0w0)
end
