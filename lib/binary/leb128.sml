(* Unsigned and signed LEB128 variable-length integer codecs (`lib/binary`).

   Implements: LEB128 *)
structure Leb128 :> LEB128 =
struct
  val zero : IntInf.int = IntInf.fromInt 0
  val negOne : IntInf.int = IntInf.fromInt ~1
  val base128 : IntInf.int = IntInf.fromInt 128

  fun pushUnsigned (buf : ByteBuf.t, n : IntInf.int) : unit =
    if IntInf.< (n, zero) then raise Domain
    else
      let
        fun loop k =
          let
            val (q, r) = IntInf.quotRem (k, base128)
            val low = Word8.fromInt (IntInf.toInt r)
          in
            if q = zero then ByteBuf.pushByte (buf, low)
            else (ByteBuf.pushByte (buf, Word8.orb (0wx80, low)); loop q)
          end
      in
        loop n
      end

  fun encodeUnsigned (n : IntInf.int) : Word8Vector.vector =
    if IntInf.< (n, zero) then raise Domain
    else
      let
        val buf = ByteBuf.new 8
      in
        pushUnsigned (buf, n);
        ByteBuf.toVector buf
      end

  fun decodeUnsigned (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
      fun loop (i : int, acc : IntInf.int, mul : IntInf.int) =
        if i >= n then NONE
        else
          let
            val b = Word8Vector.sub (v, i)
            val low = IntInf.fromInt (Word8.toInt (Word8.andb (b, 0wx7F)))
            val acc' = IntInf.+ (acc, IntInf.* (low, mul))
          in
            if Word8.andb (b, 0wx80) <> 0w0 then
              loop (i + 1, acc', IntInf.* (mul, base128))
            else
              SOME (acc', i + 1)
          end
    in
      if offset < 0 orelse offset >= n then NONE
      else loop (offset, zero, IntInf.fromInt 1)
    end

  fun pushSigned (buf : ByteBuf.t, n : IntInf.int) : unit =
    let
      fun loop k =
        let
          val (q, r) = IntInf.divMod (k, base128)
          val rInt = IntInf.toInt r
          val signBit = rInt >= 64
          val done =
            (q = zero andalso not signBit)
            orelse (q = negOne andalso signBit)
          val b = Word8.fromInt rInt
        in
          if done then ByteBuf.pushByte (buf, b)
          else (ByteBuf.pushByte (buf, Word8.orb (0wx80, b)); loop q)
        end
    in
      loop n
    end

  fun encodeSigned (n : IntInf.int) : Word8Vector.vector =
    let
      val buf = ByteBuf.new 8
    in
      pushSigned (buf, n);
      ByteBuf.toVector buf
    end

  fun decodeSigned (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
      fun loop (i : int, acc : IntInf.int, mul : IntInf.int) =
        if i >= n then NONE
        else
          let
            val b = Word8Vector.sub (v, i)
            val low = IntInf.fromInt (Word8.toInt (Word8.andb (b, 0wx7F)))
            val acc' = IntInf.+ (acc, IntInf.* (low, mul))
            val mul' = IntInf.* (mul, base128)
          in
            if Word8.andb (b, 0wx80) <> 0w0 then
              loop (i + 1, acc', mul')
            else if Word8.andb (b, 0wx40) <> 0w0 then
              SOME (IntInf.- (acc', mul'), i + 1)
            else
              SOME (acc', i + 1)
          end
    in
      if offset < 0 orelse offset >= n then NONE
      else loop (offset, zero, IntInf.fromInt 1)
    end
end
