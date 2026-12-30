(* Unsigned and signed LEB128 variable-length integer codecs (`lib/binary`).

   Implements: LEB128 *)
structure Leb128 :> LEB128 =
struct
  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1
  val pow16 : IntInf.int = IntInf.fromInt 65536
  val pow32 : IntInf.int = IntInf.* (pow16, pow16)

  fun unsignedLength (n : IntInf.int) : int =
    if IntInf.< (n, zero) then raise Domain
    else if n = zero then 1
    else (IntInf.log2 n div 7) + 1

  fun signedLength (n : IntInf.int) : int =
    if n = zero orelse n = negOne then 1
    else
      let
        val m = if IntInf.> (n, zero) then n else IntInf.~ (IntInf.+ (n, one))
        val b = IntInf.log2 m
      in
        (b div 7) + (if b mod 7 = 6 then 2 else 1)
      end

  fun pushNonNegRange (buf : ByteBuf.t, count : int, m : IntInf.int, invert : bool, isLast : bool) : unit =
    if count <= 4 then
      let
        fun go (i, w) =
          if i >= count then ()
          else
            let
              val d = Word.toInt (Word.andb (w, 0wx7F))
              val d' = if invert then 127 - d else d
              val b =
                if isLast andalso i = count - 1 then Word8.fromInt d'
                else Word8.fromInt (128 + d')
            in
              ByteBuf.pushByte (buf, b);
              go (i + 1, Word.>> (w, 0w7))
            end
      in
        go (0, Word.fromInt (IntInf.toInt m))
      end
    else
      let
        val mid = count div 2
        val shift = Word.fromInt (7 * mid)
        val hi = IntInf.~>> (m, shift)
        val lo = IntInf.- (m, IntInf.<< (hi, shift))
      in
        pushNonNegRange (buf, mid, lo, invert, false);
        pushNonNegRange (buf, count - mid, hi, invert, isLast)
      end

  fun pushUnsigned (buf : ByteBuf.t, n : IntInf.int) : unit =
    let
      val count = unsignedLength n
      val () = ByteBuf.ensure (buf, count)
    in
      pushNonNegRange (buf, count, n, false, true)
    end

  fun encodeUnsigned (n : IntInf.int) : Word8Vector.vector =
    let
      val count = unsignedLength n
      val buf = ByteBuf.new count
    in
      pushNonNegRange (buf, count, n, false, true);
      ByteBuf.toVector buf
    end

  fun pushSigned (buf : ByteBuf.t, n : IntInf.int) : unit =
    let
      val count = signedLength n
      val () = ByteBuf.ensure (buf, count)
    in
      if IntInf.>= (n, zero) then
        pushNonNegRange (buf, count, n, false, true)
      else
        pushNonNegRange (buf, count, IntInf.~ (IntInf.+ (n, one)), true, true)
    end

  fun encodeSigned (n : IntInf.int) : Word8Vector.vector =
    let
      val count = signedLength n
      val buf = ByteBuf.new count
    in
      if IntInf.>= (n, zero) then
        pushNonNegRange (buf, count, n, false, true)
      else
        pushNonNegRange (buf, count, IntInf.~ (IntInf.+ (n, one)), true, true);
      ByteBuf.toVector buf
    end

  fun w64ToInf (u : Word64.word) : IntInf.int =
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

  fun decodeRange (v : Word8Vector.vector, start : int, count : int, invert : bool) : IntInf.int =
    if count <= 0 then zero
    else if count <= 4 then
      let
        fun lp (j, acc) =
          if j < start then IntInf.fromInt acc
          else
            let
              val raw = Word8.toInt (Word8.andb (Word8Vector.sub (v, j), 0wx7F))
              val d = if invert then 127 - raw else raw
            in
              lp (j - 1, acc * 128 + d)
            end
      in
        lp (start + count - 1, 0)
      end
    else if count <= 9 then
      let
        fun lp (j, acc) =
          if j < start then w64ToInf acc
          else
            let
              val raw = Word8.toInt (Word8.andb (Word8Vector.sub (v, j), 0wx7F))
              val d = Word64.fromInt (if invert then 127 - raw else raw)
            in
              lp (j - 1, Word64.orb (Word64.<< (acc, 0w7), d))
            end
      in
        lp (start + count - 1, 0w0)
      end
    else
      let
        val mid = count div 2
        val lo = decodeRange (v, start, mid, invert)
        val hi = decodeRange (v, start + mid, count - mid, invert)
      in
        IntInf.+ (lo, IntInf.<< (hi, Word.fromInt (7 * mid)))
      end

  fun findEnd (v : Word8Vector.vector, offset : int, limit : int) : int =
    let
      fun lp j =
        if j >= limit then ~1
        else if Word8.andb (Word8Vector.sub (v, j), 0wx80) <> 0w0 then lp (j + 1)
        else j
    in
      lp offset
    end

  fun decodeUnsignedCore (v : Word8Vector.vector, offset : int, limit : int, allowNonMinimal : bool)
                         : (IntInf.int * int) option =
    let
      val endIdx = findEnd (v, offset, limit)
    in
      if endIdx < 0 then NONE
      else
        let
          val count = endIdx - offset + 1
        in
          if (not allowNonMinimal) andalso count > 1 andalso Word8Vector.sub (v, endIdx) = 0wx00 then
            NONE
          else
            let
              fun trim k =
                if k <= 0 then 0
                else if Word8.andb (Word8Vector.sub (v, offset + k - 1), 0wx7F) = 0w0 then trim (k - 1)
                else k
              val eff = trim count
            in
              SOME (decodeRange (v, offset, eff, false), endIdx + 1)
            end
        end
    end

  fun decodeSignedCore (v : Word8Vector.vector, offset : int, limit : int, allowNonMinimal : bool)
                       : (IntInf.int * int) option =
    let
      val endIdx = findEnd (v, offset, limit)
    in
      if endIdx < 0 then NONE
      else
        let
          val count = endIdx - offset + 1
          val bLast = Word8Vector.sub (v, endIdx)
          val nonMin =
            (not allowNonMinimal) andalso count > 1 andalso
            let
              val prevSign = Word8.andb (Word8Vector.sub (v, endIdx - 1), 0wx40) <> 0w0
            in
              (bLast = 0wx00 andalso not prevSign)
              orelse (bLast = 0wx7F andalso prevSign)
            end
        in
          if nonMin then NONE
          else if Word8.andb (bLast, 0wx40) = 0w0 then
            let
              fun trim k =
                if k <= 0 then 0
                else if Word8.andb (Word8Vector.sub (v, offset + k - 1), 0wx7F) = 0w0 then trim (k - 1)
                else k
              val eff = trim count
            in
              SOME (decodeRange (v, offset, eff, false), endIdx + 1)
            end
          else
            let
              fun trim k =
                if k <= 0 then 0
                else if Word8.andb (Word8Vector.sub (v, offset + k - 1), 0wx7F) = 0wx7F then trim (k - 1)
                else k
              val eff = trim count
              val comp = decodeRange (v, offset, eff, true)
            in
              SOME (IntInf.~ (IntInf.+ (comp, one)), endIdx + 1)
            end
        end
    end

  fun decodeUnsigned (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
    in
      if offset < 0 orelse offset >= n then NONE
      else decodeUnsignedCore (v, offset, n, true)
    end

  fun decodeUnsignedBounded {maxBytes : int, allowNonMinimal : bool}
                            (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
    in
      if offset < 0 orelse offset >= n orelse maxBytes <= 0 then NONE
      else
        let
          val avail = n - offset
          val maxCount = if maxBytes < avail then maxBytes else avail
        in
          decodeUnsignedCore (v, offset, offset + maxCount, allowNonMinimal)
        end
    end

  fun decodeSigned (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
    in
      if offset < 0 orelse offset >= n then NONE
      else decodeSignedCore (v, offset, n, true)
    end

  fun decodeSignedBounded {maxBytes : int, allowNonMinimal : bool}
                          (v : Word8Vector.vector, offset : int) : (IntInf.int * int) option =
    let
      val n = Word8Vector.length v
    in
      if offset < 0 orelse offset >= n orelse maxBytes <= 0 then NONE
      else
        let
          val avail = n - offset
          val maxCount = if maxBytes < avail then maxBytes else avail
        in
          decodeSignedCore (v, offset, offset + maxCount, allowNonMinimal)
        end
    end
end
