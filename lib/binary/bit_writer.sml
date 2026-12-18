(* Plain MSB-first and LSB-first bit-level writer backed by an internal byte
   buffer (`lib/binary`).

   Implements: BIT_WRITER *)
structure BitWriter :> BIT_WRITER =
struct
  type t = {
    ord : BitReader.bit_order,
    buf : ByteBuf.t,
    curByte : Word.word ref,
    bitCnt : int ref
  }

  fun new (ord : BitReader.bit_order, initialBytes : int) : t =
    {ord = ord,
     buf = ByteBuf.new initialBytes,
     curByte = ref 0w0,
     bitCnt = ref 0}

  fun bitLength (w : t) : int =
    ByteBuf.length (#buf w) * 8 + !(#bitCnt w)

  fun flushByte (w : t) : unit =
    (ByteBuf.pushByte (#buf w, Word8.fromInt (Word.toInt (!(#curByte w))));
     #curByte w := 0w0;
     #bitCnt w := 0)

  fun writeBit (w : t, b : int) : unit =
    let
      val bit = Word.andb (Word.fromInt b, 0w1)
      val c = !(#bitCnt w)
    in
      case #ord w of
        BitReader.MsbFirst =>
          (#curByte w := Word.orb (Word.<< (!(#curByte w), 0w1), bit);
           #bitCnt w := c + 1;
           if c + 1 = 8 then flushByte w else ())
      | BitReader.LsbFirst =>
          let
            val placed = if c = 0 then bit else Word.<< (bit, Word.fromInt c)
          in
            #curByte w := Word.orb (!(#curByte w), placed);
            #bitCnt w := c + 1;
            if c + 1 = 8 then flushByte w else ()
          end
    end

  fun writeBits (w : t, n : int, v : Word32.word) : unit =
    if n < 0 orelse n > 32 then raise Domain
    else
      case #ord w of
        BitReader.MsbFirst =>
          let
            fun go i =
              if i < 0 then ()
              else
                let
                  val bit =
                    if i = 0 then Word32.andb (v, 0w1)
                    else Word32.andb (Word32.>> (v, Word.fromInt i), 0w1)
                in
                  writeBit (w, Word32.toInt bit);
                  go (i - 1)
                end
          in
            go (n - 1)
          end
      | BitReader.LsbFirst =>
          let
            fun go i =
              if i >= n then ()
              else
                let
                  val bit =
                    if i = 0 then Word32.andb (v, 0w1)
                    else Word32.andb (Word32.>> (v, Word.fromInt i), 0w1)
                in
                  writeBit (w, Word32.toInt bit);
                  go (i + 1)
                end
          in
            go 0
          end

  fun writeBits64 (w : t, n : int, v : Word64.word) : unit =
    if n < 0 orelse n > 64 then raise Domain
    else
      case #ord w of
        BitReader.MsbFirst =>
          let
            fun go i =
              if i < 0 then ()
              else
                let
                  val bit =
                    if i = 0 then Word64.andb (v, 0w1)
                    else Word64.andb (Word64.>> (v, Word.fromInt i), 0w1)
                in
                  writeBit (w, Word64.toInt bit);
                  go (i - 1)
                end
          in
            go (n - 1)
          end
      | BitReader.LsbFirst =>
          let
            fun go i =
              if i >= n then ()
              else
                let
                  val bit =
                    if i = 0 then Word64.andb (v, 0w1)
                    else Word64.andb (Word64.>> (v, Word.fromInt i), 0w1)
                in
                  writeBit (w, Word64.toInt bit);
                  go (i + 1)
                end
          in
            go 0
          end

  fun alignToByte (w : t) : unit =
    let
      val c = !(#bitCnt w)
    in
      if c = 0 then ()
      else
        (case #ord w of
           BitReader.MsbFirst =>
             #curByte w := Word.<< (!(#curByte w), Word.fromInt (8 - c))
         | BitReader.LsbFirst => ();
         flushByte w)
    end

  fun finish (w : t) : Word8Vector.vector =
    (alignToByte w; ByteBuf.toVector (#buf w))
end
