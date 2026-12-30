(* Pure Standard ML LZMA2 framing codec (7z Method `21` and XZ LZMA2 filter)
   built over shared internal `LzmaCore` (docs/plans/lib/7zip.md, M2).

   Implements: LZMA2 *)
structure Lzma2 :> LZMA2 =
struct
  type stats = {
    totalIn : IntInf.int,
    totalOut : IntInf.int,
    finished : bool
  }

  type encode_options = {
    props : Lzma.props,
    level : Deflate.level
  }

  val defaultEncodeOptions : encode_options = {
    props = Lzma.defaultProps,
    level = Deflate.Default
  }

  type decode_options = {
    dictProp : Word8.word,
    maxOutput : IntInf.int option,
    maxDictSize : int option
  }

  fun fail (code, msg, off) =
    raise Deflate.CompressError {code = code, message = msg, byteOffset = off}

  val maxU32Inf : IntInf.int =
    IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1)

  fun decodeDictSizeProp (p : Word8.word) : IntInf.int =
    let val v = Word8.toInt p
    in
      if v > 40 then fail ("LZMA2-HEADER", "invalid LZMA2 dictionary size property (> 40)", 0)
      else if v = 40 then maxU32Inf
      else
        let val base = IntInf.fromInt (2 + (v mod 2))
            val shift = Word.fromInt (v div 2 + 11)
        in IntInf.<< (base, shift) end
    end

  fun encodeDictSizeProp (dictSize : int) : Word8.word =
    if dictSize < 4096 then 0w0
    else
      let
        val target = IntInf.fromInt dictSize
        fun find p =
          if p >= 40 then 0w40
          else if IntInf.>= (decodeDictSizeProp (Word8.fromInt p), target) then Word8.fromInt p
          else find (p + 1)
      in find 0 end

  fun defaultDecodeOptions (dictProp : Word8.word) : decode_options = {
    dictProp = dictProp,
    maxOutput = SOME (IntInf.fromInt Deflate.defaultMaxOutput),
    maxDictSize = SOME Lzma.defaultMaxDictSize
  }

  (* ===================================================================== *)
  (* Constant-Memory Streaming LZMA2 Inflater                              *)
  (* ===================================================================== *)

  datatype inf_state =
      StControl
    | StUncompHdr of {resetDict : bool}
    | StUncompBody of {rem : int}
    | StLzmaHdr of {ctrl : int, needProps : bool}
    | StLzmaBody of {uncompSize : int, packSize : int}
    | StDone

  type inflater = {
    ds : LzmaCore.dec_state,
    maxOutput : IntInf.int option,
    state : inf_state ref,
    needDictReset : bool ref,
    needProps : bool ref,
    buf : ByteBuf.t,
    bufPos : int ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newInflater (opts : decode_options) : inflater =
    let
      val () =
        case #maxOutput opts of
          SOME m => if IntInf.< (m, 0) then fail ("INVALID-LIMIT", "negative LZMA2 maxOutput", 0) else ()
        | NONE => ()
      val () =
        case #maxDictSize opts of
          SOME m => if m < 0 then fail ("INVALID-LIMIT", "negative LZMA2 maxDictSize", 0) else ()
        | NONE => ()
      val rawDictInf = decodeDictSizeProp (#dictProp opts)
      val dictSize = LzmaCore.checkDictCapInf (rawDictInf, #maxDictSize opts, 0)
    in
      {ds = LzmaCore.newDecState dictSize,
       maxOutput = #maxOutput opts,
       state = ref StControl,
       needDictReset = ref true,
       needProps = ref true,
       buf = ByteBuf.new 4096,
       bufPos = ref 0,
       totalIn = ref (IntInf.fromInt 0),
       totalOut = ref (IntInf.fromInt 0),
       finished = ref false}
    end

  fun inflateInto (inf : inflater, sl : Word8VectorSlice.slice, emit : Word8VectorSlice.slice -> unit) =
    if !(#finished inf) then {consumed = 0, finished = true}
    else
      let
        val (inVec, inBase, inLen) = Word8VectorSlice.base sl
        val inIdx = ref 0
        val buf = #buf inf
        val bufPos = #bufPos inf
        val ds = #ds inf
        val maxOut = #maxOutput inf
        val state = #state inf
        val needDictR = #needDictReset inf
        val needPropsR = #needProps inf
        val totalInR = #totalIn inf
        val totalOutR = #totalOut inf
        val finR = #finished inf

        fun availBuf () = ByteBuf.length buf - !bufPos

        (* Pull needed bytes into inf.buf only up to `need` so `consumed` stays exact at 0x00 EOPM *)
        fun ensure need =
          let val have = availBuf ()
          in
            if have >= need then true
            else
              let
                val want = need - have
                val take = Int.min (want, inLen - !inIdx)
              in
                if take > 0 then
                  (ByteBuf.pushSlice (buf, Word8VectorSlice.slice (inVec, inBase + !inIdx, SOME take));
                   inIdx := !inIdx + take;
                   totalInR := IntInf.+ (!totalInR, IntInf.fromInt take))
                else ();
                availBuf () >= need
              end
          end

        fun compactIfEmpty () =
          if !bufPos >= ByteBuf.length buf then (ByteBuf.clear buf; bufPos := 0) else ()

        fun takeBufBytes n =
          let
            val p = !bufPos
            val bl = ByteBuf.length buf
          in
            if p = 0 andalso n = bl then
              let val out = ByteBuf.toVector buf
              in ByteBuf.clear buf; out end
            else
              let
                val full = ByteBuf.toVector buf
                val out = Word8VectorSlice.vector (Word8VectorSlice.slice (full, p, SOME n))
                val () = bufPos := p + n
                val () = compactIfEmpty ()
              in out end
          end

        fun checkOut addN =
          let val next = IntInf.+ (!totalOutR, IntInf.fromInt addN)
          in
            case maxOut of
              SOME m => if IntInf.> (next, m) then fail ("OUTPUT-LIMIT", "LZMA2 decompressed output exceeds maxOutput", 0) else ()
            | NONE => ()
          end

        fun loop () =
          if !finR then ()
          else
            let
              val prog =
                case !state of
                  StDone => (finR := true; false)
                | StControl =>
                    if not (ensure 1) then false
                    else
                      let
                        val b = Word8.toInt (Word8Vector.sub (takeBufBytes 1, 0))
                      in
                        if b = 0 then (finR := true; state := StDone; false)
                        else if b = 1 then
                          (state := StUncompHdr {resetDict = true}; true)
                        else if b = 2 then
                          if !needDictR then fail ("LZMA2-STREAM", "LZMA2 chunk 0x02 before initial dictionary reset", 0)
                          else (state := StUncompHdr {resetDict = false}; true)
                        else if b < 0x80 then
                          fail ("LZMA2-STREAM", "invalid LZMA2 control byte", 0)
                        else
                          let val action = (b div 32) mod 4
                          in
                            if action < 3 andalso !needDictR then
                              fail ("LZMA2-STREAM", "LZMA2 LZMA chunk before initial dictionary reset", 0)
                            else if action < 2 andalso !needPropsR then
                              fail ("LZMA2-STREAM", "LZMA2 LZMA chunk before initial properties byte", 0)
                            else
                              (state := StLzmaHdr {ctrl = b, needProps = action >= 2}; true)
                          end
                      end
                | StUncompHdr {resetDict} =>
                    if not (ensure 2) then false
                    else
                      let
                        val h = takeBufBytes 2
                        val uSize = Binary.getU16BE (h, 0) + 1
                      in
                        checkOut uSize;
                        if resetDict then (LzmaCore.resetDict ds; needDictR := false; needPropsR := true) else ();
                        state := StUncompBody {rem = uSize};
                        true
                      end
                | StUncompBody {rem} =>
                    if rem <= 0 then (state := StControl; true)
                    else
                      let
                        val step = Int.min (rem, 32768)
                        val takeNow = Int.min (step, availBuf () + (inLen - !inIdx))
                      in
                        if takeNow = 0 then false
                        else
                          let
                            val _ = ensure takeNow
                            val chunk = takeBufBytes takeNow
                            val () = checkOut takeNow
                          in
                            LzmaCore.feedUncompressed (ds, chunk, 0, takeNow);
                            totalOutR := IntInf.+ (!totalOutR, IntInf.fromInt takeNow);
                            emit (Word8VectorSlice.full chunk);
                            if rem - takeNow = 0 then state := StControl
                            else state := StUncompBody {rem = rem - takeNow};
                            true
                          end
                      end
                | StLzmaHdr {ctrl, needProps} =>
                    let val hdrLen = if needProps then 5 else 4
                    in
                      if not (ensure hdrLen) then false
                      else
                        let
                          val h = takeBufBytes hdrLen
                          val uHi = ctrl mod 32
                          val uLo = Binary.getU16BE (h, 0)
                          val uSize = uHi * 65536 + uLo + 1
                          val pSize = Binary.getU16BE (h, 2) + 1
                          val action = (ctrl div 32) mod 4
                          val () = checkOut uSize
                          val () = if action = 3 then (LzmaCore.resetDict ds; needDictR := false) else ()
                          val () =
                            if needProps then
                              let
                                val props = LzmaCore.decodePropsByte (Word8Vector.sub (h, 4))
                                val () =
                                  if #lc props + #lp props > 4 then
                                    fail ("LZMA2-STREAM", "invalid LZMA2 properties (lc + lp > 4)", 0)
                                  else ()
                              in LzmaCore.setProps (ds, props); needPropsR := false end
                            else ()
                          val () = if action >= 1 then LzmaCore.resetState ds else ()
                        in
                          state := StLzmaBody {uncompSize = uSize, packSize = pSize};
                          true
                        end
                    end
                | StLzmaBody {uncompSize, packSize} =>
                    if not (ensure packSize) then false
                    else
                      let
                        val packed = takeBufBytes packSize
                        val () = checkOut uncompSize
                        val {data, ...} =
                          LzmaCore.decodeChunkInto (ds, packed, 0, packSize,
                            SOME (IntInf.fromInt uncompSize), maxOut, !totalOutR, true)
                      in
                        totalOutR := IntInf.+ (!totalOutR, IntInf.fromInt (Word8Vector.length data));
                        if Word8Vector.length data > 0 then emit (Word8VectorSlice.full data) else ();
                        state := StControl;
                        true
                      end
            in if prog then loop () else () end
        val () = loop ()
      in
        {consumed = !inIdx, finished = !finR}
      end

  fun inflateChunk (inf : inflater, sl : Word8VectorSlice.slice) =
    let
      val outBuf = ByteBuf.new 256
      val {consumed, finished} = inflateInto (inf, sl, fn outSl => ByteBuf.pushSlice (outBuf, outSl))
    in {out = ByteBuf.toVector outBuf, consumed = consumed, finished = finished} end

  fun finishInflate (inf : inflater) =
    if !(#finished inf) then ()
    else fail ("TRUNCATED", "truncated LZMA2 stream (missing 0x00 terminator)", 0)

  fun inflaterStats (inf : inflater) : stats = {
    totalIn = !(#totalIn inf),
    totalOut = !(#totalOut inf),
    finished = !(#finished inf)
  }

  fun decompressSlice (opts : decode_options) (sl : Word8VectorSlice.slice) =
    let
      val inf = newInflater opts
      val {out, consumed, ...} = inflateChunk (inf, sl)
      val () = finishInflate inf
    in {data = out, consumed = consumed} end

  fun decompressWith (opts : decode_options) (data : Word8Vector.vector) =
    #data (decompressSlice opts (Word8VectorSlice.full data))

  fun decompress (dictProp : Word8.word) (data : Word8Vector.vector) =
    decompressWith (defaultDecodeOptions dictProp) data

  (* ===================================================================== *)
  (* Constant-Memory Streaming LZMA2 Deflater                              *)
  (* ===================================================================== *)

  val blockTarget = 65536

  type deflater = {
    opts : encode_options,
    dictSize : int,
    propByte : Word8.word,
    hist : Word8Vector.vector ref,
    posBias : IntInf.int ref,
    pending : ByteBuf.t,
    needDictReset : bool ref,
    needProps : bool ref,
    totalIn : IntInf.int ref,
    totalOut : IntInf.int ref,
    finished : bool ref
  }

  fun newDeflater (opts : encode_options) : deflater * Word8.word =
    let
      val d = LzmaCore.validateEncodeProps (#props opts)
      val () =
        if #lc (#props opts) + #lp (#props opts) > 4 then
          fail ("LZMA-PARAM", "LZMA2 requires lc + lp <= 4", 0)
        else ()
      val dp = encodeDictSizeProp d
      val effDict = IntInf.toInt (decodeDictSizeProp dp)
      val effProps : Lzma.props = {
        lc = #lc (#props opts), lp = #lp (#props opts), pb = #pb (#props opts), dictSize = effDict
      }
      val pb = LzmaCore.encodePropsByte {lc = #lc effProps, lp = #lp effProps, pb = #pb effProps}
    in
      ({opts = {props = effProps, level = #level opts},
        dictSize = effDict,
        propByte = pb,
        hist = ref (Word8Vector.fromList []),
        posBias = ref (IntInf.fromInt 0),
        pending = ByteBuf.new 4096,
        needDictReset = ref true,
        needProps = ref true,
        totalIn = ref (IntInf.fromInt 0),
        totalOut = ref (IntInf.fromInt 0),
        finished = ref false},
       dp)
    end

  fun flushBlock (def : deflater, block : Word8Vector.vector, out : ByteBuf.t) : unit =
    let
      val blkLen = Word8Vector.length block
    in
      if blkLen = 0 then ()
      else
        let
          val hist0 = !(#hist def)
          val histLen = Word8Vector.length hist0
          val combined = if histLen = 0 then block else Word8Vector.concat [hist0, block]
          val tryLzma =
            if #level (#opts def) = Deflate.Store then NONE
            else
              let
                val c = LzmaCore.encodeSpan {
                  props = #props (#opts def),
                  level = #level (#opts def),
                  writeEndMarker = false,
                  input = combined,
                  startPos = histLen,
                  posBias = !(#posBias def)
                }
                val cLen = Word8Vector.length c
              in
                if cLen < blkLen andalso cLen <= 65536 then SOME c else NONE
              end
          val () =
            case tryLzma of
              SOME c =>
                let
                  val cLen = Word8Vector.length c
                  val uM1 = blkLen - 1
                  val pM1 = cLen - 1
                  val (action, emitP) =
                    if !(#needDictReset def) then (#needDictReset def := false; #needProps def := false; (3, true))
                    else if !(#needProps def) then (#needProps def := false; (2, true))
                    else (1, false)
                  val ctrl = 0x80 + action * 32 + (uM1 div 65536)
                in
                  ByteBuf.pushIntByte (out, ctrl);
                  ByteBuf.pushU16BE (out, uM1 mod 65536);
                  ByteBuf.pushU16BE (out, pM1);
                  if emitP then ByteBuf.pushByte (out, #propByte def) else ();
                  ByteBuf.pushBytes (out, c)
                end
            | NONE =>
                let
                  val ctrl = if !(#needDictReset def) then (#needDictReset def := false; 0x01) else 0x02
                in
                  ByteBuf.pushIntByte (out, ctrl);
                  ByteBuf.pushU16BE (out, blkLen - 1);
                  ByteBuf.pushBytes (out, block)
                end
          (* Retain at most dictSize trailing history bytes *)
          val combLen = Word8Vector.length combined
          val keep = Int.min (#dictSize def, combLen)
          val drop = combLen - keep
        in
          #hist def := Word8VectorSlice.vector (Word8VectorSlice.slice (combined, drop, SOME keep));
          #posBias def := IntInf.+ (!(#posBias def), IntInf.fromInt drop)
        end
    end

  fun deflateChunk (def : deflater, sl : Word8VectorSlice.slice) : Word8Vector.vector =
    if !(#finished def) then fail ("LZMA2-FINISHED", "deflateChunk called after finishDeflate", 0)
    else
      let
        val n = Word8VectorSlice.length sl
        val () = ByteBuf.pushSlice (#pending def, sl)
        val () = #totalIn def := IntInf.+ (!(#totalIn def), IntInf.fromInt n)
        val out = ByteBuf.new 1024
        val () =
          if ByteBuf.length (#pending def) >= blockTarget then
            let
              val full = ByteBuf.toVector (#pending def)
              val total = Word8Vector.length full
              fun emitFull off =
                if total - off < blockTarget then
                  let val rem = Word8VectorSlice.vector (Word8VectorSlice.slice (full, off, NONE))
                  in ByteBuf.clear (#pending def); ByteBuf.pushBytes (#pending def, rem) end
                else
                  let val blk = Word8VectorSlice.vector (Word8VectorSlice.slice (full, off, SOME blockTarget))
                  in flushBlock (def, blk, out); emitFull (off + blockTarget) end
            in emitFull 0 end
          else ()
        val res = ByteBuf.toVector out
        val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length res))
      in res end

  fun finishDeflate (def : deflater) : Word8Vector.vector =
    if !(#finished def) then fail ("LZMA2-FINISHED", "finishDeflate called twice", 0)
    else
      let
        val out = ByteBuf.new 1024
        val rem = ByteBuf.toVector (#pending def)
        val () = ByteBuf.clear (#pending def)
        val () = flushBlock (def, rem, out)
        val () = ByteBuf.pushIntByte (out, 0) (* LZMA2 EOPM *)
        val () = #finished def := true
        val res = ByteBuf.toVector out
        val () = #totalOut def := IntInf.+ (!(#totalOut def), IntInf.fromInt (Word8Vector.length res))
      in res end

  fun deflaterStats (def : deflater) : stats = {
    totalIn = !(#totalIn def),
    totalOut = !(#totalOut def),
    finished = !(#finished def)
  }

  fun compress (opts : encode_options) (data : Word8Vector.vector) =
    let
      val (d, dp) = newDeflater opts
      val a = deflateChunk (d, Word8VectorSlice.full data)
      val b = finishDeflate d
      val res = if Word8Vector.length a = 0 then b else Word8Vector.concat [a, b]
    in {data = res, dictProp = dp} end
end
