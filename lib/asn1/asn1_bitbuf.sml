(* Internal MSB-first bit reader and bounded bit writer for ITU-T X.691 PER. *)
structure Asn1BitBuf =
struct
  val zero = IntInf.fromInt 0
  val one = IntInf.fromInt 1
  val two = IntInf.fromInt 2

  fun perFail (code, msg, byteOff, bitOff) =
    raise Asn1Pos.Asn1Error {
      category = Asn1Pos.Per,
      code = code,
      message = msg,
      span = Asn1Pos.bitSpan (NONE, byteOff, bitOff),
      context = NONE
    }

  (* ---- Bit Writer ---- *)

  type writer = {
    buf : ByteBuf.t,
    curByte : Word8.word ref,
    curBits : int ref (* 0..7 bits currently loaded in MSB of curByte *)
  }

  fun newWriter cap : writer = {
    buf = ByteBuf.new cap,
    curByte = ref 0wx00,
    curBits = ref 0
  }

  fun writeBit ({buf, curByte, curBits} : writer, b : bool) =
    let
      val k = !curBits
      val () =
        if b then
          let val mask = Word8.<< (0wx01, Word.fromInt (7 - k))
          in curByte := Word8.orb (!curByte, mask) end
        else ()
      val k' = k + 1
    in
      if k' = 8 then
        (ByteBuf.pushByte (buf, !curByte);
         curByte := 0wx00;
         curBits := 0)
      else curBits := k'
    end

  fun writeBitsIntInf (w : writer, v : IntInf.int, nBits : int) =
    if nBits <= 0 then ()
    else
      let
        fun loop i =
          if i < 0 then ()
          else
            let
              val bit = IntInf.andb (IntInf.~>> (v, Word.fromInt i), one) <> zero
            in
              writeBit (w, bit);
              loop (i - 1)
            end
      in
        loop (nBits - 1)
      end

  fun writeBitsInt (w, v, nBits) = writeBitsIntInf (w, IntInf.fromInt v, nBits)

  fun alignWrite ({buf, curByte, curBits} : writer) =
    if !curBits > 0 then
      (ByteBuf.pushByte (buf, !curByte);
       curByte := 0wx00;
       curBits := 0)
    else ()

  fun writeBytes (w as {buf, curBits, ...} : writer, bv : Word8Vector.vector) =
    if !curBits = 0 then ByteBuf.pushBytes (buf, bv)
    else
      let
        val n = Word8Vector.length bv
        fun loop i =
          if i >= n then ()
          else
            (writeBitsInt (w, Word8.toInt (Word8Vector.sub (bv, i)), 8);
             loop (i + 1))
      in loop 0 end

  fun finishWriter (w as {buf, curBits, ...} : writer) =
    let
      val () = alignWrite w
      val v = ByteBuf.toVector buf
    in
      (* ITU-T X.691 section 10.1.3: empty outer PDU is padded to one zero octet. *)
      if Word8Vector.length v = 0 then Word8Vector.fromList [0wx00]
      else v
    end

  fun finishInnerWriter (w as {buf, ...} : writer) =
    (alignWrite w; ByteBuf.toVector buf)

  (* ---- Bit Reader ---- *)

  type reader = {
    bytes : Word8Vector.vector,
    totalBits : int,
    bitPos : int ref
  }

  fun newReader bv : reader = {
    bytes = bv,
    totalBits = Word8Vector.length bv * 8,
    bitPos = ref 0
  }

  fun bitPos (r : reader) = !(#bitPos r)
  fun remainingBits (r : reader) = #totalBits r - !(#bitPos r)

  fun readBit (r as {bytes, totalBits, bitPos} : reader) =
    let val p = !bitPos
    in
      if p >= totalBits then
        perFail ("E_PER_EOF", "unexpected end of PER bit stream", p div 8, p mod 8)
      else
        let
          val () = bitPos := p + 1
          val b = Word8Vector.sub (bytes, p div 8)
        in
          Word8.andb (Word8.>> (b, Word.fromInt (7 - (p mod 8))), 0wx01) <> 0wx00
        end
    end

  fun readBitsIntInf (r : reader, nBits : int) : IntInf.int =
    if nBits <= 0 then zero
    else if remainingBits r < nBits then
      let val p = bitPos r
      in perFail ("E_PER_EOF", "truncated PER bit field", p div 8, p mod 8) end
    else
      let
        fun loop 0 acc = acc
          | loop k acc =
              let val b = if readBit r then one else zero
              in loop (k - 1) (IntInf.+ (IntInf.* (acc, two), b)) end
      in loop nBits zero end

  fun readBitsInt (r, nBits) = IntInf.toInt (readBitsIntInf (r, nBits))

  fun alignRead (canonical : bool, r : reader) =
    let
      val p = bitPos r
      val rem = p mod 8
    in
      if rem = 0 then ()
      else
        let
          val pad = 8 - rem
          val bits = readBitsInt (r, pad)
        in
          if canonical andalso bits <> 0 then
            perFail ("E_CPER_PAD", "non-zero canonical PER alignment padding bits", p div 8, rem)
          else ()
        end
    end

  fun readBytes (r as {bytes, totalBits, bitPos = bp} : reader, nBytes : int) =
    if nBytes < 0 then perFail ("E_PER_LEN", "negative PER byte read", 0, 0)
    else if nBytes = 0 then Word8Vector.fromList []
    else if remainingBits r < nBytes * 8 then
      let val p = bitPos r
      in perFail ("E_PER_EOF", "truncated PER octet sequence", p div 8, p mod 8) end
    else
      let val p = !bp
      in
        if p mod 8 = 0 then
          let
            val off = p div 8
            val () = bp := p + nBytes * 8
          in Asn1Util.sliceBytes (bytes, off, nBytes) end
        else
          let
            val arr = Word8Array.array (nBytes, 0wx00)
            fun loop i =
              if i >= nBytes then ()
              else (Word8Array.update (arr, i, Word8.fromInt (readBitsInt (r, 8))); loop (i + 1))
            val () = loop 0
          in Word8Array.vector arr end
      end

  (* Number of bits needed to represent `range` distinct values (`ceil(log2(range))`). *)
  fun bitsForRange (range : IntInf.int) : int =
    if IntInf.<= (range, one) then 0
    else
      let
        val m = IntInf.- (range, one)
        fun lp k acc =
          if k = zero then acc
          else lp (IntInf.~>> (k, 0w1)) (acc + 1)
      in lp m 0 end

  fun octetsForUnsigned (maxVal : IntInf.int) : int =
    if IntInf.<= (maxVal, zero) then 1
    else
      let
        fun lp k acc =
          if k = zero then acc
          else lp (IntInf.~>> (k, 0w8)) (acc + 1)
      in lp maxVal 0 end
end
