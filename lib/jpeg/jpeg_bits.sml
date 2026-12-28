(* Internal error model, binary helpers, growable byte buffer, and ITU-T T.81
   MSB-first byte-stuffed entropy bitstream reader and writer. *)
structure JpegBits =
struct
  datatype err_kind =
      EInvalidMarker
    | EInvalidFrame
    | EInvalidScan
    | EInvalidHuffmanTable
    | EInvalidQuantTable
    | EInvalidRestartMarker
    | EUnsupportedArithmeticCoding
    | EUnsupportedHierarchicalMode
    | EUnsupportedPrecision
    | EUnsupportedImageLayout
    | ELimitExceeded
    | ETruncatedData

  exception InternalError of err_kind * int option * string

  fun fail (k : err_kind, off : int option, msg : string) : 'a =
    raise InternalError (k, off, msg)

  (* ---- Integer and byte helpers ---- *)

  fun clampInt (lo : int, hi : int, x : int) : int =
    if x < lo then lo else if x > hi then hi else x

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Binary.getU8 (v, off)

  fun u16 (v : Word8Vector.vector, off : int) : int =
    Binary.getU16BE (v, off)

  fun sliceBytes (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun hasPrefix (v : Word8Vector.vector, off : int, len : int, s : string) : bool =
    let
      val slen = String.size s
      fun loop i =
        if i >= slen then true
        else if u8 (v, off + i) = Char.ord (String.sub (s, i)) then loop (i + 1)
        else false
    in
      len >= slen andalso loop 0
    end

  fun subString (v : Word8Vector.vector, off : int, len : int) : string =
    CharVector.tabulate (len, fn i => Char.chr (u8 (v, off + i)))

  fun pow2 (n : int) : int =
    Word.toInt (Word.<< (0w1, Word.fromInt n))

  fun shiftLeftSigned (x : int, s : int) : int =
    if s <= 0 then x else x * pow2 s

  (* ---- Growable byte buffer (via lib/binary ByteBuf) ---- *)

  type buf = ByteBuf.t

  fun bufNew (cap : int) : buf =
    ByteBuf.new (if cap < 64 then 64 else cap)

  fun bufLen (b : buf) : int = ByteBuf.length b

  fun bufEnsure (b : buf, extra : int) : unit = ByteBuf.reserve (b, extra)

  fun bufPush8 (b : buf, x : int) : unit = ByteBuf.pushIntByte (b, x)

  fun bufPush16 (b : buf, x : int) : unit = ByteBuf.pushU16BE (b, x)

  fun bufPushBytes (b : buf, v : Word8Vector.vector) : unit = ByteBuf.pushBytes (b, v)

  fun bufPushString (b : buf, s : string) : unit = ByteBuf.pushString (b, s)

  fun bufMarker (b : buf, marker : int, payload : Word8Vector.vector) : unit =
    let
      val plen = Word8Vector.length payload
    in
      if plen > 65533 then
        fail (ELimitExceeded, NONE, "JPEG marker segment exceeds 65535-byte limit")
      else (
        ByteBuf.pushIntByte (b, 0xFF);
        ByteBuf.pushIntByte (b, marker);
        ByteBuf.pushU16BE (b, plen + 2);
        ByteBuf.pushBytes (b, payload)
      )
    end

  fun bufToVector (b : buf) : Word8Vector.vector = ByteBuf.toVector b

  (* ---- ITU-T T.81 MSB-first byte-stuffed entropy bit reader ---- *)

  type bit_reader = {
    data : Word8Vector.vector ref,
    len : int ref,
    pos : int ref,
    baseOffset : int ref,
    refill : (unit -> Word8Vector.vector option) option,
    bitBuf : word ref,
    bitCount : int ref,
    marker : int ref,
    markerPos : int ref,
    eof : bool ref
  }

  fun brNew (data : Word8Vector.vector, startPos : int) : bit_reader = {
    data = ref data,
    len = ref (Word8Vector.length data),
    pos = ref startPos,
    baseOffset = ref 0,
    refill = NONE,
    bitBuf = ref 0w0,
    bitCount = ref 0,
    marker = ref 0,
    markerPos = ref startPos,
    eof = ref false
  }

  fun brFromStream (initData : Word8Vector.vector, refillFn : unit -> Word8Vector.vector option) : bit_reader = {
    data = ref initData,
    len = ref (Word8Vector.length initData),
    pos = ref 0,
    baseOffset = ref 0,
    refill = SOME refillFn,
    bitBuf = ref 0w0,
    bitCount = ref 0,
    marker = ref 0,
    markerPos = ref 0,
    eof = ref false
  }

  fun brMarker (br : bit_reader) : int = !(#marker br)
  fun brMarkerPos (br : bit_reader) : int = !(#markerPos br)
  fun brPos (br : bit_reader) : int = !(#baseOffset br) + !(#pos br)
  fun brBitCount (br : bit_reader) : int = !(#bitCount br)
  fun brEof (br : bit_reader) : bool = !(#eof br)

  fun brEnsureData (br : bit_reader) : bool =
    let
      val posRef = #pos br
      val lenRef = #len br
    in
      if !posRef < !lenRef then true
      else
        case #refill br of
          NONE => false
        | SOME refillFn =>
            let
              fun pull () =
                case refillFn () of
                  NONE => false
                | SOME chunk =>
                    if Word8Vector.length chunk = 0 then pull ()
                    else (
                      #baseOffset br := !(#baseOffset br) + !lenRef;
                      #data br := chunk;
                      #len br := Word8Vector.length chunk;
                      #pos br := 0;
                      true
                    )
            in
              pull ()
            end
    end

  fun fillBits (br : bit_reader) : unit =
    let
      val dataRef = #data br
      val lenRef = #len br
      val posRef = #pos br
      val bufRef = #bitBuf br
      val cntRef = #bitCount br
      val mkRef = #marker br
      val mkPosRef = #markerPos br
      val eofRef = #eof br

      fun pushByte (b : int) : unit =
        let
          val bc = !cntRef
          val keepMask = Word.<< (0w1, Word.fromInt bc) - 0w1
          val kept = Word.andb (!bufRef, keepMask)
        in
          bufRef := Word.orb (Word.<< (kept, 0w8), Word.fromInt b);
          cntRef := bc + 8
        end

      fun skipFFs (ffStart : int) : unit =
        if not (brEnsureData br) then (
          eofRef := true
        ) else
          let
            val p = !posRef
            val b2 = u8 (!dataRef, p)
          in
            if b2 = 0xFF then (
              posRef := p + 1;
              skipFFs ffStart
            ) else if b2 = 0x00 then (
              (* Byte-stuffed literal 0xFF inside entropy data. *)
              posRef := p + 1;
              pushByte 0xFF;
              loop ()
            ) else (
              posRef := p + 1;
              mkRef := b2;
              mkPosRef := ffStart
            )
          end

      and loop () : unit =
        if !cntRef > 22 orelse !mkRef <> 0 orelse !eofRef then ()
        else if not (brEnsureData br) then
          eofRef := true
        else
          let
            val p = !posRef
            val b = u8 (!dataRef, p)
          in
            if b <> 0xFF then (
              posRef := p + 1;
              pushByte b;
              loop ()
            ) else (
              posRef := p + 1;
              skipFFs (!(#baseOffset br) + p)
            )
          end
    in
      loop ()
    end

  fun peek9 (br : bit_reader) : int * int =
    let
      val cntRef = #bitCount br
      val () = if !cntRef < 9 then fillBits br else ()
      val bc = !cntRef
    in
      if bc = 0 then
        if !(#eof br) then
          fail (ETruncatedData, SOME (brPos br), "unexpected end of JPEG entropy stream")
        else
          fail (EInvalidScan, SOME (!(#markerPos br)),
                "unexpected marker 0xFF" ^ Int.fmt StringCvt.HEX (!(#marker br))
                ^ " inside entropy stream")
      else if bc >= 9 then
        let
          val v = Word.toInt (Word.andb (Word.>> (!(#bitBuf br), Word.fromInt (bc - 9)), 0wx1FF))
        in
          (v, bc)
        end
      else
        let
          val keepMask = Word.<< (0w1, Word.fromInt bc) - 0w1
          val v = Word.toInt (Word.<< (Word.andb (!(#bitBuf br), keepMask), Word.fromInt (9 - bc)))
        in
          (v, bc)
        end
    end

  fun dropBits (br : bit_reader, n : int) : unit =
    let val cntRef = #bitCount br
    in cntRef := !cntRef - n end

  fun readBit (br : bit_reader) : int =
    let
      val cntRef = #bitCount br
      val () = if !cntRef < 1 then fillBits br else ()
      val bc = !cntRef
    in
      if bc < 1 then
        if !(#eof br) then
          fail (ETruncatedData, SOME (brPos br), "unexpected end of JPEG entropy stream")
        else
          fail (EInvalidScan, SOME (!(#markerPos br)), "unexpected marker inside entropy stream")
      else
        let
          val rem = bc - 1
          val v = Word.toInt (Word.andb (Word.>> (!(#bitBuf br), Word.fromInt rem), 0w1))
        in
          cntRef := rem;
          v
        end
    end

  fun readBits (br : bit_reader, n : int) : int =
    if n = 0 then 0
    else
      let
        val cntRef = #bitCount br
        val () = if !cntRef < n then fillBits br else ()
        val bc = !cntRef
      in
        if bc < n then
          if !(#eof br) then
            fail (ETruncatedData, SOME (brPos br),
                  "unexpected end of JPEG entropy stream while reading bits")
          else
            fail (EInvalidScan, SOME (!(#markerPos br)),
                  "unexpected marker inside entropy stream while reading bits")
        else
          let
            val rem = bc - n
            val mask = Word.<< (0w1, Word.fromInt n) - 0w1
            val v = Word.toInt (Word.andb (Word.>> (!(#bitBuf br), Word.fromInt rem), mask))
          in
            cntRef := rem;
            v
          end
      end

  (* Consume expected restart marker RST0..RST7 at restart interval boundary. *)
  fun consumeRestart (br : bit_reader, expectedRst : int) : unit =
    let
      val expectedCode = 0xD0 + (expectedRst mod 8)
      val cntRef = #bitCount br
      val bufRef = #bitBuf br
      val mkRef = #marker br
      val mkPosRef = #markerPos br
      val posRef = #pos br
      val dataRef = #data br
      val bc = !cntRef
      val () =
        if bc >= 8 then
          fail (EInvalidRestartMarker, SOME (brPos br),
                "expected restart marker RST" ^ Int.toString (expectedRst mod 8)
                ^ " but unread entropy bytes remain")
        else ()
      val () = (cntRef := 0; bufRef := 0w0)
      val () =
        if !mkRef <> 0 then ()
        else
          let
            val p0Abs = brPos br
            val () =
              if not (brEnsureData br) then
                fail (ETruncatedData, SOME p0Abs, "truncated stream expecting restart marker")
              else if u8 (!dataRef, !posRef) <> 0xFF then
                fail (EInvalidRestartMarker, SOME p0Abs,
                      "expected 0xFF for restart marker RST" ^ Int.toString (expectedRst mod 8))
              else
                posRef := !posRef + 1
            fun skip () =
              if not (brEnsureData br) then
                fail (ETruncatedData, SOME (brPos br), "truncated stream after 0xFF expecting restart marker")
              else
                let
                  val p = !posRef
                  val b = u8 (!dataRef, p)
                in
                  posRef := p + 1;
                  if b = 0xFF then skip ()
                  else (
                    mkRef := b;
                    mkPosRef := p0Abs
                  )
                end
          in
            skip ()
          end
      val got = !mkRef
    in
      if got <> expectedCode then
        fail (EInvalidRestartMarker, SOME (!mkPosRef),
              "expected restart marker RST" ^ Int.toString (expectedRst mod 8)
              ^ " (0x" ^ Int.fmt StringCvt.HEX expectedCode
              ^ ") but found 0x" ^ Int.fmt StringCvt.HEX got)
      else (
        mkRef := 0;
        cntRef := 0;
        bufRef := 0w0
      )
    end

  (* Detect end-of-entropy-segment boundary (for SOF height = 0 + DNL). *)
  fun atScanEnd (br : bit_reader) : bool =
    let
      val () = fillBits br
      val bc = !(#bitCount br)
      val mk = !(#marker br)
      val ef = !(#eof br)
    in
      if bc >= 8 then false
      else
        let
          val mask = Word.<< (0w1, Word.fromInt bc) - 0w1
          val rem = Word.andb (!(#bitBuf br), mask)
          val isPad = (bc = 0) orelse (rem = mask)
          val nonRstMarker = mk <> 0 andalso (mk < 0xD0 orelse mk > 0xD7)
        in
          isPad andalso (nonRstMarker orelse ef)
        end
    end

  (* Return any already-parsed trailing marker (markerPos, markerCode, nextPos),
     or NONE with the byte offset where the next marker begins. *)
  fun finishScan (br : bit_reader) : (int * int * int) option * int =
    let
      val mk = !(#marker br)
      val p = brPos br
    in
      if mk <> 0 then (SOME (!(#markerPos br), mk, p), p)
      else (NONE, p)
    end

  (* Read raw byte from underlying byte source of a streaming bit reader. *)
  fun brReadRawByte (br : bit_reader) : int =
    if not (brEnsureData br) then
      fail (ETruncatedData, SOME (brPos br), "unexpected end of JPEG stream")
    else
      let
        val p = !(#pos br)
        val b = u8 (!(#data br), p)
      in
        #pos br := p + 1;
        b
      end

  fun brReadU16 (br : bit_reader) : int =
    let
      val hi = brReadRawByte br
      val lo = brReadRawByte br
    in
      hi * 256 + lo
    end

  fun brSkipBytes (br : bit_reader, n : int) : unit =
    let
      fun loop left =
        if left <= 0 then ()
        else if not (brEnsureData br) then
          fail (ETruncatedData, SOME (brPos br), "truncated JPEG marker segment payload")
        else
          let
            val p = !(#pos br)
            val avail = !(#len br) - p
            val take = Int.min (left, avail)
          in
            #pos br := p + take;
            loop (left - take)
          end
    in
      loop n
    end

  (* Read the next marker code after an entropy scan completes (for streaming readers). *)
  fun brReadNextMarker (br : bit_reader) : int =
    let
      val mkRef = #marker br
      val () = (#bitCount br := 0; #bitBuf br := 0w0)
    in
      if !mkRef <> 0 then
        let val m = !mkRef
        in mkRef := 0; m end
      else
        let
          val b0 = brReadRawByte br
          val () =
            if b0 <> 0xFF then
              fail (EInvalidMarker, SOME (brPos br - 1),
                    "expected 0xFF marker prefix after JPEG scan")
            else ()
          fun skipFF () =
            let val b = brReadRawByte br
            in
              if b = 0xFF then skipFF ()
              else if b = 0x00 then
                fail (EInvalidMarker, SOME (brPos br - 1),
                      "illegal stuffed 0xFF 0x00 outside entropy data")
              else b
            end
        in
          skipFF ()
        end
    end

  (* ---- ITU-T T.81 MSB-first byte-stuffed entropy bit writer ---- *)

  type bit_writer = {
    out : buf,
    bitBuf : word ref,
    bitCount : int ref
  }

  fun bwNew (out : buf) : bit_writer = {
    out = out,
    bitBuf = ref 0w0,
    bitCount = ref 0
  }

  fun bwWriteBits (bw : bit_writer, code : int, nbits : int) : unit =
    if nbits <= 0 then ()
    else
      let
        val out = #out bw
        val bufRef = #bitBuf bw
        val cntRef = #bitCount bw
        val bc = !cntRef
        val keepMask = Word.<< (0w1, Word.fromInt bc) - 0w1
        val codeMask = Word.<< (0w1, Word.fromInt nbits) - 0w1
        val combined = Word.orb (
          Word.<< (Word.andb (!bufRef, keepMask), Word.fromInt nbits),
          Word.andb (Word.fromInt code, codeMask))
        val total = bc + nbits

        fun emitLoop (w : word, rem : int) : unit =
          if rem < 8 then (
            bufRef := w;
            cntRef := rem
          ) else
            let
              val nextRem = rem - 8
              val b = Word.toInt (Word.andb (Word.>> (w, Word.fromInt nextRem), 0wxFF))
            in
              bufPush8 (out, b);
              if b = 0xFF then bufPush8 (out, 0x00) else ();
              emitLoop (w, nextRem)
            end
      in
        emitLoop (combined, total)
      end

  fun bwFlush (bw : bit_writer) : unit =
    let
      val cntRef = #bitCount bw
      val rem = !cntRef
    in
      if rem = 0 then ()
      else
        let
          val padBits = 8 - rem
          val padMask = Word.toInt (Word.<< (0w1, Word.fromInt padBits) - 0w1)
        in
          bwWriteBits (bw, padMask, padBits)
        end
    end

  fun bwEmitRestart (bw : bit_writer, rstIdx : int) : unit = (
    bwFlush bw;
    bufPush8 (#out bw, 0xFF);
    bufPush8 (#out bw, 0xD0 + (rstIdx mod 8))
  )
end
