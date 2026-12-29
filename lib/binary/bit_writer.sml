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

  fun lowMask32 (k : int) : Word32.word =
    Word32.- (Word32.<< (0w1, Word.fromInt k), 0w1)

  fun lowMask64 (k : int) : Word64.word =
    Word64.- (Word64.<< (0w1, Word.fromInt k), 0w1)

  fun writeBits (w : t, n : int, v : Word32.word) : unit =
    if n < 0 orelse n > 32 then raise Domain
    else if n = 0 then ()
    else
      case #ord w of
        BitReader.MsbFirst =>
          let
            fun go (rem : int) : unit =
              if rem = 0 then ()
              else
                let
                  val c = !(#bitCnt w)
                  val space = 8 - c
                  val take = if rem < space then rem else space
                  val shift = rem - take
                  val shifted = if shift = 0 then v else Word32.>> (v, Word.fromInt shift)
                  val chunk = Word.fromInt (Word32.toInt (Word32.andb (shifted, lowMask32 take)))
                  val nextCnt = c + take
                in
                  if c = 0 then #curByte w := chunk
                  else #curByte w := Word.orb (Word.<< (!(#curByte w), Word.fromInt take), chunk);
                  #bitCnt w := nextCnt;
                  if nextCnt = 8 then flushByte w else ();
                  go (rem - take)
                end
          in
            go n
          end
      | BitReader.LsbFirst =>
          let
            fun go (pos : int, rem : int) : unit =
              if rem = 0 then ()
              else
                let
                  val c = !(#bitCnt w)
                  val space = 8 - c
                  val take = if rem < space then rem else space
                  val shifted = if pos = 0 then v else Word32.>> (v, Word.fromInt pos)
                  val chunk = Word.fromInt (Word32.toInt (Word32.andb (shifted, lowMask32 take)))
                  val nextCnt = c + take
                in
                  if c = 0 then #curByte w := chunk
                  else #curByte w := Word.orb (!(#curByte w), Word.<< (chunk, Word.fromInt c));
                  #bitCnt w := nextCnt;
                  if nextCnt = 8 then flushByte w else ();
                  go (pos + take, rem - take)
                end
          in
            go (0, n)
          end

  fun writeBits64 (w : t, n : int, v : Word64.word) : unit =
    if n < 0 orelse n > 64 then raise Domain
    else if n = 0 then ()
    else
      case #ord w of
        BitReader.MsbFirst =>
          let
            fun go (rem : int) : unit =
              if rem = 0 then ()
              else
                let
                  val c = !(#bitCnt w)
                  val space = 8 - c
                  val take = if rem < space then rem else space
                  val shift = rem - take
                  val shifted = if shift = 0 then v else Word64.>> (v, Word.fromInt shift)
                  val chunk = Word.fromInt (Word64.toInt (Word64.andb (shifted, lowMask64 take)))
                  val nextCnt = c + take
                in
                  if c = 0 then #curByte w := chunk
                  else #curByte w := Word.orb (Word.<< (!(#curByte w), Word.fromInt take), chunk);
                  #bitCnt w := nextCnt;
                  if nextCnt = 8 then flushByte w else ();
                  go (rem - take)
                end
          in
            go n
          end
      | BitReader.LsbFirst =>
          let
            fun go (pos : int, rem : int) : unit =
              if rem = 0 then ()
              else
                let
                  val c = !(#bitCnt w)
                  val space = 8 - c
                  val take = if rem < space then rem else space
                  val shifted = if pos = 0 then v else Word64.>> (v, Word.fromInt pos)
                  val chunk = Word.fromInt (Word64.toInt (Word64.andb (shifted, lowMask64 take)))
                  val nextCnt = c + take
                in
                  if c = 0 then #curByte w := chunk
                  else #curByte w := Word.orb (!(#curByte w), Word.<< (chunk, Word.fromInt c));
                  #bitCnt w := nextCnt;
                  if nextCnt = 8 then flushByte w else ();
                  go (pos + take, rem - take)
                end
          in
            go (0, n)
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
