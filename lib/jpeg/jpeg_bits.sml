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
    Word8.toInt (Word8Vector.sub (v, off))

  fun u16 (v : Word8Vector.vector, off : int) : int =
    u8 (v, off) * 256 + u8 (v, off + 1)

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

  (* ---- Growable byte buffer ---- *)

  type buf = {
    arr : Word8Array.array ref,
    len : int ref
  }

  fun bufNew (cap : int) : buf =
    let val c = if cap < 64 then 64 else cap
    in {arr = ref (Word8Array.array (c, 0w0)), len = ref 0} end

  fun bufLen (b : buf) : int = !(#len b)

  fun bufEnsure (b : buf, extra : int) : unit =
    let
      val a = !(#arr b)
      val n = !(#len b)
      val need = n + extra
      val cap = Word8Array.length a
    in
      if need <= cap then ()
      else
        let
          fun nextCap c = if c >= need then c else nextCap (c * 2)
          val newCap = nextCap (cap * 2)
          val na = Word8Array.array (newCap, 0w0)
          val () = Word8ArraySlice.copy {
            src = Word8ArraySlice.slice (a, 0, SOME n),
            dst = na,
            di = 0
          }
        in
          #arr b := na
        end
    end

  fun bufPush8 (b : buf, x : int) : unit =
    let
      val () = bufEnsure (b, 1)
      val n = !(#len b)
    in
      Word8Array.update (!(#arr b), n, Word8.fromInt (x mod 256));
      #len b := n + 1
    end

  fun bufPush16 (b : buf, x : int) : unit =
    let
      val () = bufEnsure (b, 2)
      val n = !(#len b)
      val a = !(#arr b)
    in
      Word8Array.update (a, n, Word8.fromInt ((x div 256) mod 256));
      Word8Array.update (a, n + 1, Word8.fromInt (x mod 256));
      #len b := n + 2
    end

  fun bufPushBytes (b : buf, v : Word8Vector.vector) : unit =
    let
      val vlen = Word8Vector.length v
      val () = bufEnsure (b, vlen)
      val n = !(#len b)
    in
      Word8Array.copyVec {src = v, dst = !(#arr b), di = n};
      #len b := n + vlen
    end

  fun bufPushString (b : buf, s : string) : unit =
    let
      val slen = String.size s
      val () = bufEnsure (b, slen)
      val n = !(#len b)
      val a = !(#arr b)
      fun loop i =
        if i >= slen then ()
        else (
          Word8Array.update (a, n + i, Word8.fromInt (Char.ord (String.sub (s, i))));
          loop (i + 1)
        )
    in
      loop 0;
      #len b := n + slen
    end

  fun bufMarker (b : buf, marker : int, payload : Word8Vector.vector) : unit =
    let
      val plen = Word8Vector.length payload
    in
      if plen > 65533 then
        fail (ELimitExceeded, NONE, "JPEG marker segment exceeds 65535-byte limit")
      else (
        bufPush8 (b, 0xFF);
        bufPush8 (b, marker);
        bufPush16 (b, plen + 2);
        bufPushBytes (b, payload)
      )
    end

  fun bufToVector (b : buf) : Word8Vector.vector =
    Word8ArraySlice.vector (Word8ArraySlice.slice (!(#arr b), 0, SOME (!(#len b))))

  (* ---- ITU-T T.81 MSB-first byte-stuffed entropy bit reader ---- *)

  type bit_reader = {
    data : Word8Vector.vector,
    len : int,
    pos : int ref,
    bitBuf : word ref,
    bitCount : int ref,
    marker : int ref,
    markerPos : int ref,
    eof : bool ref
  }

  fun brNew (data : Word8Vector.vector, startPos : int) : bit_reader = {
    data = data,
    len = Word8Vector.length data,
    pos = ref startPos,
    bitBuf = ref 0w0,
    bitCount = ref 0,
    marker = ref 0,
    markerPos = ref startPos,
    eof = ref false
  }

  fun brMarker (br : bit_reader) : int = !(#marker br)
  fun brMarkerPos (br : bit_reader) : int = !(#markerPos br)
  fun brPos (br : bit_reader) : int = !(#pos br)
  fun brBitCount (br : bit_reader) : int = !(#bitCount br)
  fun brEof (br : bit_reader) : bool = !(#eof br)

  fun fillBits (br : bit_reader) : unit =
    let
      val data = #data br
      val len = #len br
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

      fun skipFFs (p : int, ffStart : int) : unit =
        if p >= len then (
          posRef := len;
          eofRef := true
        ) else
          let val b2 = u8 (data, p)
          in
            if b2 = 0xFF then skipFFs (p + 1, ffStart)
            else if b2 = 0x00 then (
              (* Byte-stuffed literal 0xFF inside entropy data.
                 Note: T.81 allows multiple 0xFF before a marker, whereas
                 0xFF 0x00 is stuffed 0xFF. *)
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
        else
          let val p = !posRef
          in
            if p >= len then eofRef := true
            else
              let val b = u8 (data, p)
              in
                if b <> 0xFF then (
                  posRef := p + 1;
                  pushByte b;
                  loop ()
                ) else
                  skipFFs (p + 1, p)
              end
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
          fail (ETruncatedData, SOME (!(#pos br)), "unexpected end of JPEG entropy stream")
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
          fail (ETruncatedData, SOME (!(#pos br)), "unexpected end of JPEG entropy stream")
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
            fail (ETruncatedData, SOME (!(#pos br)),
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
      val data = #data br
      val len = #len br
      val bc = !cntRef
      val () =
        if bc >= 8 then
          fail (EInvalidRestartMarker, SOME (!posRef),
                "expected restart marker RST" ^ Int.toString (expectedRst mod 8)
                ^ " but unread entropy bytes remain")
        else ()
      val () = (cntRef := 0; bufRef := 0w0)
      val () =
        if !mkRef <> 0 then ()
        else
          let
            val p0 = !posRef
            val () =
              if p0 >= len then
                fail (ETruncatedData, SOME p0, "truncated stream expecting restart marker")
              else if u8 (data, p0) <> 0xFF then
                fail (EInvalidRestartMarker, SOME p0,
                      "expected 0xFF for restart marker RST" ^ Int.toString (expectedRst mod 8))
              else ()
            fun skip p =
              if p >= len then
                fail (ETruncatedData, SOME p, "truncated stream after 0xFF expecting restart marker")
              else
                let val b = u8 (data, p)
                in
                  if b = 0xFF then skip (p + 1)
                  else (
                    posRef := p + 1;
                    mkRef := b;
                    mkPosRef := p0
                  )
                end
          in
            skip (p0 + 1)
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
    in
      if mk <> 0 then (SOME (!(#markerPos br), mk, !(#pos br)), !(#pos br))
      else (NONE, !(#pos br))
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
