(* Constant-memory scanline-streaming PNG-3 reader and writer. *)

(* Implements: PNG_STREAM *)
structure PngStream :> PNG_STREAM =
struct
  fun toPngBg (b : PngChunks.background) : Png.background =
    case b of
      PngChunks.BgGray g => Png.BgGray g
    | PngChunks.BgRgb (r, g, bl) => Png.BgRgb (r, g, bl)
    | PngChunks.BgIndexed i => Png.BgIndexed i

  fun toChunksBg (b : Png.background) : PngChunks.background =
    case b of
      Png.BgGray g => PngChunks.BgGray g
    | Png.BgRgb (r, g, bl) => PngChunks.BgRgb (r, g, bl)
    | Png.BgIndexed i => PngChunks.BgIndexed i

  fun toPngTrnsKey (k : PngChunks.transparency_key) : Png.transparency_key =
    case k of
      PngChunks.TrnsGray g => Png.TrnsGray g
    | PngChunks.TrnsRgb (r, g, b) => Png.TrnsRgb (r, g, b)

  fun toChunksTrnsKey (k : Png.transparency_key) : PngChunks.transparency_key =
    case k of
      Png.TrnsGray g => PngChunks.TrnsGray g
    | Png.TrnsRgb (r, g, b) => PngChunks.TrnsRgb (r, g, b)

  fun toPngMetadata (m : PngChunks.metadata) : Png.metadata = {
    cicp = #cicp m,
    iccp = #iccp m,
    srgbIntent = #srgbIntent m,
    chrm = #chrm m,
    gamma = #gamma m,
    mdcv = #mdcv m,
    clli = #clli m,
    exif = #exif m,
    phys = #phys m,
    time = #time m,
    sbit = #sbit m,
    background = Option.map toPngBg (#background m),
    trnsKey = Option.map toPngTrnsKey (#trnsKey m),
    texts = #texts m,
    rawChunks = #rawChunks m
  }

  fun toChunksMetadata (m : Png.metadata) : PngChunks.metadata = {
    cicp = #cicp m,
    iccp = #iccp m,
    srgbIntent = #srgbIntent m,
    chrm = #chrm m,
    gamma = #gamma m,
    mdcv = #mdcv m,
    clli = #clli m,
    exif = #exif m,
    phys = #phys m,
    time = #time m,
    sbit = #sbit m,
    background = Option.map toChunksBg (#background m),
    trnsKey = Option.map toChunksTrnsKey (#trnsKey m),
    texts = #texts m,
    rawChunks = #rawChunks m
  }

  fun toChunksStrategy (s : Png.filter_strategy) : PngChunks.filter_strategy =
    case s of
      Png.Adaptive => PngChunks.Adaptive
    | Png.FilterNone => PngChunks.FilterNone
    | Png.FilterSub => PngChunks.FilterSub
    | Png.FilterUp => PngChunks.FilterUp
    | Png.FilterAverage => PngChunks.FilterAverage
    | Png.FilterPaeth => PngChunks.FilterPaeth

  fun toChunksOptions (opts : Png.encode_options) : PngChunks.encode_options = {
    compression = #compression opts,
    filter = toChunksStrategy (#filter opts),
    interlace = #interlace opts,
    metadata = toChunksMetadata (#metadata opts)
  }

  fun readExactStream (src : ByteSource.source, pos : IntInf.int ref, n : int, off : int option, what : string) : Word8Vector.vector =
    if n = 0 then Word8Vector.fromList []
    else
      let
        val v = ByteSource.readAt (src, !pos, n)
      in
        if Word8Vector.length v <> n then
          PngChunks.fail (PngChunks.TruncatedData, off, what)
        else
          (pos := IntInf.+ (!pos, IntInf.fromInt n); v)
      end

  fun readBoundedRest (src : ByteSource.source, pos : IntInf.int ref, maxBytes : IntInf.int) : Word8Vector.vector =
    let
      val rem = IntInf.- (ByteSource.size src, !pos)
    in
      if IntInf.> (rem, maxBytes) then
        PngChunks.fail (PngChunks.LimitExceeded, NONE, "PNG stream exceeds bounded size limit")
      else
        let
          fun loop (left : int, acc : Word8Vector.vector list) =
            if left <= 0 then Word8Vector.concat (List.rev acc)
            else
              let
                val take = Int.min (65536, left)
                val ch = ByteSource.readAt (src, !pos, take)
                val n = Word8Vector.length ch
              in
                if n = 0 then Word8Vector.concat (List.rev acc)
                else (pos := IntInf.+ (!pos, IntInf.fromInt n); loop (left - n, ch :: acc))
              end
        in loop (Int.max (0, IntInf.toInt rem), []) end
    end

  fun u32beW (v : Word8Vector.vector, off : int) : Word32.word =
    Binary.getU32BE (v, off)

  fun readChunkHeader (src : ByteSource.source, pos : IntInf.int ref) : int * string * Word8Vector.vector =
    let
      val hdr8 = readExactStream (src, pos, 8, NONE, "truncated PNG chunk header")
      val lenW = u32beW (hdr8, 0)
      val () =
        if Word32.> (lenW, 0wx7FFFFFFF) then
          PngChunks.fail (PngChunks.InvalidChunk, NONE, "PNG chunk length exceeds 2^31 - 1")
        else ()
      val len = Word32.toInt lenW
      fun chkTagByte i =
        let val b = Word8.toInt (Word8Vector.sub (hdr8, 4 + i))
        in
          if (b >= 65 andalso b <= 90) orelse (b >= 97 andalso b <= 122) then Char.chr b
          else PngChunks.fail (PngChunks.InvalidChunk, NONE, "chunk type contains non-ASCII-letter byte")
        end
      val tag = String.implode [chkTagByte 0, chkTagByte 1, chkTagByte 2, chkTagByte 3]
    in
      (len, tag, hdr8)
    end

  fun readChunkRestAndVerify (src : ByteSource.source, pos : IntInf.int ref, hdr8 : Word8Vector.vector, len : int, tag : string)
      : Word8Vector.vector =
    let
      val payload = readExactStream (src, pos, len, NONE, "truncated PNG chunk payload for " ^ tag)
      val crcVec = readExactStream (src, pos, 4, NONE, "truncated PNG chunk CRC for " ^ tag)
      val crcStored = u32beW (crcVec, 0)
      val tagSlice = Word8VectorSlice.slice (hdr8, 4, SOME 4)
      val crc0 = Crc32.updateSlice (Crc32.init, tagSlice)
      val crcCalc = Crc32.finish (Crc32.update (crc0, payload))
      val () =
        if crcStored <> crcCalc then
          PngChunks.fail (PngChunks.BadCrc, NONE, "CRC-32 mismatch in " ^ tag ^ " chunk")
        else ()
    in
      Word8Vector.concat [hdr8, payload, crcVec]
    end

  datatype reader_impl =
      InterlacedReader of {
        header : Png.header_info,
        metadata : Png.metadata,
        img : Image.t,
        curRow : int ref
      }
    | SeqReader of {
        src : ByteSource.source,
        pos : IntInf.int ref,
        closed : bool ref,
        header : Png.header_info,
        metadata : Png.metadata,
        layout : Image.pixel_layout,
        alpha : Image.alpha_mode,
        colorSpace : Image.color_space,
        trnsKey : PngChunks.transparency_key option,
        numPlte : int,
        rowBytes : int,
        filtBpp : int,
        outBpp : int,
        outStride : int,
        curRow : int ref,
        prevRow : Word8Array.array ref,
        curRowBuf : Word8Array.array ref,
        inf : Zlib.inflater,
        zlibFinished : bool ref,
        infBuf : Word8Array.array ref,
        infStart : int ref,
        infEnd : int ref,
        idatRem : int ref,
        idatCrc : Crc32.value ref,
        idatEof : bool ref,
        firstPostChunk : (int * string * Word8Vector.vector) option ref,
        emptyIdatCount : int ref,
        idatChunkCount : int ref,
        pendingIn : Word8Vector.vector ref,
        pendingInOff : int ref
      }

  type reader = reader_impl

  fun openReader (lim : Png.limits) (path : string) : reader =
    let
      val src = ByteSource.fromFile path
      val pos = ref (IntInf.fromInt 0)
    in
      (let
         val sigVec = readExactStream (src, pos, 8, SOME 0, "truncated PNG signature")
         val () = PngChunks.checkSignature sigVec
         val (ihdrLen, ihdrTag, ihdrHdr8) = readChunkHeader (src, pos)
         val () =
           if ihdrTag <> "IHDR" then
             PngChunks.fail (PngChunks.InvalidHeader, SOME 8,
                             "first PNG chunk must be IHDR, found " ^ ihdrTag)
           else ()
         val () =
           if ihdrLen <> 13 then
             PngChunks.fail (PngChunks.InvalidHeader, SOME 8, "IHDR chunk length must be 13")
           else ()
         val ihdrChunk = readChunkRestAndVerify (src, pos, ihdrHdr8, ihdrLen, ihdrTag)
         val hdr = PngChunks.inspectHeader (Word8Vector.concat [sigVec, ihdrChunk])
         val w = #width hdr
         val h = #height hdr
         val () = PngChunks.checkDimensionLimits (lim, w, h, SOME 8, "IHDR image")
       in
         if #interlaced hdr then
           let
             val maxRest =
               IntInf.min (
                 IntInf.fromInt (128 * 1024 * 1024),
                 IntInf.+ (IntInf.* (IntInf.fromInt (Int.max (0, #maxPixels lim)), IntInf.fromInt 16),
                           IntInf.+ (IntInf.fromInt (Int.max (0, #maxMetadataBytes lim)), IntInf.fromInt 65536)))
             val rest = readBoundedRest (src, pos, maxRest)
             val () = ByteSource.close src
             val full = Word8Vector.concat [sigVec, ihdrChunk, rest]
             val doc = Png.decodeDocumentWithLimits lim full
           in
             InterlacedReader {
               header = #header doc,
               metadata = #metadata doc,
               img = #image doc,
               curRow = ref 0
             }
           end
         else
           let
             val prefixChunks = ref [ihdrChunk, sigVec]
             val metaBudget = #maxMetadataBytes lim
             val metaUsed = ref 0
             val maxPreIdatChunks = 4096
             fun isFixedSizePreIdatChunk (tag : string) : bool =
               tag = "sRGB" orelse tag = "cICP" orelse tag = "gAMA" orelse tag = "cHRM"
               orelse tag = "mDCV" orelse tag = "cLLI" orelse tag = "pHYs" orelse tag = "tIME"
               orelse tag = "sBIT" orelse tag = "bKGD" orelse tag = "acTL" orelse tag = "fcTL"
             fun scanPreIdat chunkCount : int =
               if chunkCount >= maxPreIdatChunks then
                 PngChunks.fail (PngChunks.LimitExceeded, NONE,
                                 "pre-IDAT PNG chunk count exceeds limit")
               else
                 let
                   val (len, tag, hdr8) = readChunkHeader (src, pos)
                 in
                   if tag = "IDAT" then len
                   else
                     let
                       val () =
                         if tag = "IHDR" then
                           PngChunks.fail (PngChunks.InvalidOrder, NONE, "duplicate IHDR chunk")
                         else if tag = "IEND" then
                           if len <> 0 then
                             PngChunks.fail (PngChunks.InvalidChunk, NONE, "IEND chunk must have length 0")
                           else
                             let val _ = readChunkRestAndVerify (src, pos, hdr8, 0, "IEND")
                             in PngChunks.fail (PngChunks.InvalidOrder, NONE, "PNG stream has no IDAT chunk") end
                         else if tag = "PLTE" orelse tag = "tRNS" then
                           if len > 1024 then
                             PngChunks.fail (PngChunks.InvalidPalette, NONE,
                                             tag ^ " chunk exceeds maximum valid size")
                           else ()
                         else if isFixedSizePreIdatChunk tag then
                           if len > 64 then
                             PngChunks.fail (PngChunks.InvalidChunk, NONE,
                                             tag ^ " chunk exceeds maximum valid size")
                           else ()
                         else if PngChunks.isCriticalTag tag then
                           PngChunks.fail (PngChunks.UnknownCriticalChunk, NONE,
                                           "unknown critical PNG chunk: " ^ tag)
                         else
                           if metaBudget < 0 orelse len > metaBudget - !metaUsed then
                             PngChunks.fail (PngChunks.LimitExceeded, NONE,
                                             "ancillary metadata bytes exceed maxMetadataBytes")
                           else metaUsed := !metaUsed + len
                       val raw = readChunkRestAndVerify (src, pos, hdr8, len, tag)
                     in
                       prefixChunks := raw :: !prefixChunks;
                       if tag = "IEND" then ~1
                       else scanPreIdat (chunkCount + 1)
                     end
                 end
             val firstIdatLen = scanPreIdat 0
             val () =
               if firstIdatLen < 0 then
                 PngChunks.fail (PngChunks.InvalidOrder, NONE, "PNG stream contains no IDAT chunks")
               else ()
             val fakeTail = [
               PngChunks.makeChunk ("IDAT", Word8Vector.fromList []),
               PngChunks.makeIendChunk ()
             ]
             val headerBytes = Word8Vector.concat (List.rev (!prefixChunks) @ fakeTail)
             val parsed = PngChunks.parsePreIdatStream (lim, headerBytes)
             val meta = #metadata parsed
             val (layout, alpha, numPlte) = PngAdam7.decodeLayoutAndAlpha {
               colorType = #colorType hdr,
               bitDepth = #bitDepth hdr,
               plte = #plte parsed,
               trnsPalette = #trnsPalette parsed,
               trnsKey = #trnsKey meta
             }
             val cs = PngAdam7.resolveColorSpace (#colorType hdr, layout, meta)
             val rowBytes = PngFilter.rowBytes (w, #colorType hdr, #bitDepth hdr)
             val filtBpp = PngFilter.bpp (#colorType hdr, #bitDepth hdr)
             val outBpp = Image.bytesPerPixel layout
             val outStride = PngAdam7.safeMulAdd (0, w, outBpp)
             val expected = PngAdam7.expectedUnfilteredBytes (
               w, h, #colorType hdr, #bitDepth hdr, false)
             val cap = Int.max (65536, PngAdam7.safeMulAdd (0, 2, rowBytes + 1))
             val () =
               if cap > Word8Array.maxLen then
                 PngChunks.fail (PngChunks.LimitExceeded, NONE, "PNG scanline buffer exceeds maximum size")
               else ()
             val emptyVec = Word8Vector.fromList []
             val idatTagCrc = Crc32.update (Crc32.init, Byte.stringToBytes "IDAT")
           in
             SeqReader {
               src = src,
               pos = pos,
               closed = ref false,
               header = hdr,
               metadata = toPngMetadata meta,
               layout = layout,
               alpha = alpha,
               colorSpace = cs,
               trnsKey = #trnsKey meta,
               numPlte = numPlte,
               rowBytes = rowBytes,
               filtBpp = filtBpp,
               outBpp = outBpp,
               outStride = outStride,
               curRow = ref 0,
               prevRow = ref (Word8Array.array (rowBytes, 0w0)),
               curRowBuf = ref (Word8Array.array (rowBytes, 0w0)),
               inf = Zlib.newInflater {maxOutput = SOME (IntInf.fromInt expected)},
               zlibFinished = ref false,
               infBuf = ref (Word8Array.array (cap, 0w0)),
               infStart = ref 0,
               infEnd = ref 0,
               idatRem = ref firstIdatLen,
               idatCrc = ref idatTagCrc,
               idatEof = ref false,
               firstPostChunk = ref NONE,
               emptyIdatCount = ref (if firstIdatLen = 0 then 1 else 0),
               idatChunkCount = ref 1,
               pendingIn = ref emptyVec,
               pendingInOff = ref 0
             }
           end
       end)
      handle e => (ByteSource.close src handle _ => (); raise e)
    end

  fun readerHeader (r : reader) : Png.header_info =
    case r of
      InterlacedReader s => #header s
    | SeqReader s => #header s

  fun readerMetadata (r : reader) : Png.metadata =
    case r of
      InterlacedReader s => #metadata s
    | SeqReader s => #metadata s

  fun rowsRemaining (r : reader) : int =
    case r of
      InterlacedReader s => #height (#header s) - !(#curRow s)
    | SeqReader s => #height (#header s) - !(#curRow s)

  fun closeReader (r : reader) : unit =
    case r of
      InterlacedReader _ => ()
    | SeqReader s =>
        if !(#closed s) then ()
        else (#closed s := true; ByteSource.close (#src s) handle _ => ())

  fun appendInfBytes (s, chunk : Word8Vector.vector) : unit =
    let
      val n = Word8Vector.length chunk
    in
      if n = 0 then ()
      else
        let
          val buf = !(#infBuf s)
          val st = !(#infStart s)
          val en = !(#infEnd s)
          val avail = en - st
          val cap = Word8Array.length buf
        in
          if en + n <= cap then
            (Word8ArraySlice.copyVec {
               src = Word8VectorSlice.full chunk, dst = buf, di = en
             };
             #infEnd s := en + n)
          else if avail + n <= cap then
            (if avail > 0 andalso st > 0 then
               Word8ArraySlice.copy {
                 src = Word8ArraySlice.slice (buf, st, SOME avail),
                 dst = buf,
                 di = 0
               }
             else ();
             #infStart s := 0;
             Word8ArraySlice.copyVec {
               src = Word8VectorSlice.full chunk, dst = buf, di = avail
             };
             #infEnd s := avail + n)
          else
            let
              val newCap = Int.max (cap * 2, avail + n)
              val newBuf = Word8Array.array (newCap, 0w0)
              val () =
                if avail > 0 then
                  Word8ArraySlice.copy {
                    src = Word8ArraySlice.slice (buf, st, SOME avail),
                    dst = newBuf,
                    di = 0
                  }
                else ()
            in
              Word8ArraySlice.copyVec {
                src = Word8VectorSlice.full chunk, dst = newBuf, di = avail
              };
              #infBuf s := newBuf;
              #infStart s := 0;
              #infEnd s := avail + n
            end
        end
    end

  fun feedNextIdatChunk (s) : bool =
    if !(#zlibFinished s) then false
    else
      let
        val p = !(#pendingIn s)
        val po = !(#pendingInOff s)
      in
        if po < Word8Vector.length p then
          let
            val sl = Word8VectorSlice.slice (p, po, NONE)
            val {out, consumed, finished} =
              Zlib.inflateChunk (#inf s, sl)
              handle Deflate.CompressError {code, message, ...} =>
                if code = "OUTPUT-LIMIT" then
                  PngChunks.fail (PngChunks.LimitExceeded, NONE, message)
                else
                  PngChunks.fail (PngChunks.InvalidZlib, NONE, message)
            val () = #pendingInOff s := po + consumed
            val () = if finished then #zlibFinished s := true else ()
            val () = appendInfBytes (s, out)
          in
            consumed > 0 orelse Word8Vector.length out > 0
          end
        else if !(#idatEof s) then
          false
        else if !(#idatRem s) > 0 then
          let
            val take = Int.min (16384, !(#idatRem s))
            val chunk = readExactStream (#src s, #pos s, take, NONE, "truncated IDAT chunk payload")
            val () = #idatCrc s := Crc32.update (!(#idatCrc s), chunk)
            val () = #idatRem s := !(#idatRem s) - take
            val () = #pendingIn s := chunk
            val () = #pendingInOff s := 0
          in
            feedNextIdatChunk s
          end
        else
          let
            val crcVec = readExactStream (#src s, #pos s, 4, NONE, "truncated IDAT chunk CRC")
            val crcStored = u32beW (crcVec, 0)
            val crcCalc = Crc32.finish (!(#idatCrc s))
            val () =
              if crcStored <> crcCalc then
                PngChunks.fail (PngChunks.BadCrc, NONE, "CRC-32 mismatch in IDAT chunk")
              else ()
            val (nextLen, nextTag, nextHdr8) = readChunkHeader (#src s, #pos s)
          in
            if nextTag = "IDAT" then
              let
                val () = #idatChunkCount s := !(#idatChunkCount s) + 1
                val () =
                  if !(#idatChunkCount s) > 131072 then
                    PngChunks.fail (PngChunks.LimitExceeded, NONE, "IDAT chunk count exceeds limit")
                  else ()
                val () =
                  if nextLen = 0 then
                    (#emptyIdatCount s := !(#emptyIdatCount s) + 1;
                     if !(#emptyIdatCount s) > 4096 then
                       PngChunks.fail (PngChunks.LimitExceeded, NONE, "empty IDAT chunk count exceeds limit")
                     else ())
                  else ()
              in
                #idatRem s := nextLen;
                #idatCrc s := Crc32.update (Crc32.init, Byte.stringToBytes "IDAT");
                feedNextIdatChunk s
              end
            else
              (#firstPostChunk s := SOME (nextLen, nextTag, nextHdr8);
               #idatEof s := true;
               false)
          end
      end

  fun ensureInfBytes (s, needed : int) : unit =
    let
      fun loop () =
        let val avail = !(#infEnd s) - !(#infStart s)
        in
          if avail >= needed then ()
          else if feedNextIdatChunk s then loop ()
          else
            PngChunks.fail (PngChunks.TruncatedData, NONE,
                            "inflated PNG scanline stream truncated")
        end
    in
      loop ()
    end

  fun streamVerifyChunkPayload (src : ByteSource.source, pos : IntInf.int ref,
                                hdr8 : Word8Vector.vector, len : int, tag : string) : unit =
    let
      val crc0 = Crc32.updateSlice (Crc32.init, Word8VectorSlice.slice (hdr8, 4, SOME 4))
      fun loop (rem, crcAcc) =
        if rem <= 0 then crcAcc
        else
          let
            val take = Int.min (16384, rem)
            val chunk = readExactStream (src, pos, take, NONE, "truncated PNG chunk payload for " ^ tag)
          in
            loop (rem - take, Crc32.update (crcAcc, chunk))
          end
      val crcCalc = Crc32.finish (loop (len, crc0))
      val crcVec = readExactStream (src, pos, 4, NONE, "truncated PNG chunk CRC for " ^ tag)
      val crcStored = u32beW (crcVec, 0)
    in
      if crcStored <> crcCalc then
        PngChunks.fail (PngChunks.BadCrc, NONE, "CRC-32 mismatch in " ^ tag ^ " chunk")
      else ()
    end

  fun isPreIdatOnlyTag (tag : string) : bool =
    tag = "PLTE" orelse tag = "tRNS" orelse tag = "cICP" orelse tag = "iCCP"
    orelse tag = "sRGB" orelse tag = "cHRM" orelse tag = "gAMA" orelse tag = "mDCV"
    orelse tag = "cLLI" orelse tag = "pHYs" orelse tag = "sBIT" orelse tag = "bKGD"

  fun finishIdatStream (s) : unit =
    let
      fun feedBytesToZlib (vec : Word8Vector.vector, off : int) : unit =
        if !(#zlibFinished s) orelse off >= Word8Vector.length vec then ()
        else
          let
            val sl = Word8VectorSlice.slice (vec, off, NONE)
            val {out, consumed, finished} =
              Zlib.inflateChunk (#inf s, sl)
              handle Deflate.CompressError {code, message, ...} =>
                if code = "OUTPUT-LIMIT" then
                  PngChunks.fail (PngChunks.LimitExceeded, NONE, message)
                else
                  PngChunks.fail (PngChunks.InvalidZlib, NONE, message)
            val () = if finished then #zlibFinished s := true else ()
            val () = appendInfBytes (s, out)
          in
            if consumed > 0 andalso not finished then
              feedBytesToZlib (vec, off + consumed)
            else ()
          end

      (* 1. Drain any buffered bytes in pendingIn into Zlib *)
      val () =
        let
          val p = !(#pendingIn s)
          val po = !(#pendingInOff s)
        in
          if po < Word8Vector.length p then
            (feedBytesToZlib (p, po);
             #pendingInOff s := Word8Vector.length p)
          else ()
        end

      (* 2. Finish reading & CRC-verifying current IDAT and any remaining contiguous IDAT chunks *)
      fun drainRemainingIdats () : unit =
        if !(#idatEof s) then ()
        else
          let
            fun drainCurrent () =
              if !(#idatRem s) <= 0 then ()
              else
                let
                  val take = Int.min (16384, !(#idatRem s))
                  val chunk = readExactStream (#src s, #pos s, take, NONE, "truncated IDAT chunk payload")
                in
                  #idatCrc s := Crc32.update (!(#idatCrc s), chunk);
                  #idatRem s := !(#idatRem s) - take;
                  if not (!(#zlibFinished s)) then feedBytesToZlib (chunk, 0) else ();
                  drainCurrent ()
                end
            val () = drainCurrent ()
            val crcVec = readExactStream (#src s, #pos s, 4, NONE, "truncated IDAT chunk CRC")
            val crcStored = u32beW (crcVec, 0)
            val crcCalc = Crc32.finish (!(#idatCrc s))
            val () =
              if crcStored <> crcCalc then
                PngChunks.fail (PngChunks.BadCrc, NONE, "CRC-32 mismatch in IDAT chunk")
              else ()
            val (nextLen, nextTag, nextHdr8) = readChunkHeader (#src s, #pos s)
          in
            if nextTag = "IDAT" then
              let
                val () = #idatChunkCount s := !(#idatChunkCount s) + 1
                val () =
                  if !(#idatChunkCount s) > 131072 then
                    PngChunks.fail (PngChunks.LimitExceeded, NONE, "IDAT chunk count exceeds limit")
                  else ()
                val () =
                  if nextLen = 0 then
                    (#emptyIdatCount s := !(#emptyIdatCount s) + 1;
                     if !(#emptyIdatCount s) > 4096 then
                       PngChunks.fail (PngChunks.LimitExceeded, NONE, "empty IDAT chunk count exceeds limit")
                     else ())
                  else ()
              in
                #idatRem s := nextLen;
                #idatCrc s := Crc32.update (Crc32.init, Byte.stringToBytes "IDAT");
                drainRemainingIdats ()
              end
            else
              (#firstPostChunk s := SOME (nextLen, nextTag, nextHdr8);
               #idatEof s := true)
          end

      val () = drainRemainingIdats ()
      val () =
        Zlib.finishInflate (#inf s)
        handle Deflate.CompressError {message, ...} =>
          PngChunks.fail (PngChunks.InvalidZlib, NONE, message)
      val () =
        if !(#infEnd s) > !(#infStart s) then
          PngChunks.fail (PngChunks.InvalidZlib, NONE, "inflated PNG data exceeds expected scanline size")
        else ()

      (* 3. Verify all post-IDAT chunks (order, critical tags, CRCs, IEND, no trailing bytes) *)
      val maxPostChunks = 4096
      fun checkPost (chunkOpt : (int * string * Word8Vector.vector) option, count : int) : unit =
        if count >= maxPostChunks then
          PngChunks.fail (PngChunks.LimitExceeded, NONE, "post-IDAT PNG chunk count exceeds limit")
        else
          let
            val (len, tag, hdr8) =
              case chunkOpt of
                SOME c => c
              | NONE => readChunkHeader (#src s, #pos s)
          in
            case tag of
              "IHDR" =>
                PngChunks.fail (PngChunks.InvalidOrder, NONE, "duplicate IHDR chunk")
            | "IDAT" =>
                PngChunks.fail (PngChunks.InvalidOrder, NONE, "non-contiguous IDAT chunks")
            | "acTL" =>
                PngChunks.fail (PngChunks.InvalidApng, NONE, "acTL chunk must appear before IDAT")
            | "IEND" =>
                let
                  val () =
                    if len <> 0 then
                      PngChunks.fail (PngChunks.InvalidChunk, NONE, "IEND chunk must have length 0")
                    else ()
                  val () = streamVerifyChunkPayload (#src s, #pos s, hdr8, 0, "IEND")
                in
                  if IntInf.< (!(#pos s), ByteSource.size (#src s)) then
                    PngChunks.fail (PngChunks.InvalidOrder, NONE, "trailing data after IEND chunk")
                  else ()
                end
            | _ =>
                if isPreIdatOnlyTag tag then
                  PngChunks.fail (PngChunks.InvalidOrder, NONE, tag ^ " chunk after IDAT")
                else if PngChunks.isCriticalTag tag then
                  PngChunks.fail (PngChunks.UnknownCriticalChunk, NONE, "unknown critical PNG chunk: " ^ tag)
                else
                  (streamVerifyChunkPayload (#src s, #pos s, hdr8, len, tag);
                   checkPost (NONE, count + 1))
          end

      val firstPost = !(#firstPostChunk s)
      val () = #firstPostChunk s := NONE
    in
      checkPost (firstPost, 0)
    end

  fun readRows (r : reader, maxRows : int) : Image.t option =
    let
      val () =
        if maxRows <= 0 then raise Domain
        else ()
    in
      case r of
        InterlacedReader s =>
          let
            val h = #height (#header s)
            val y0 = !(#curRow s)
          in
            if y0 >= h then NONE
            else
              let
                val count = Int.min (maxRows, h - y0)
                val w = #width (#header s)
                val strip = Image.crop (#img s, {x = 0, y = y0, width = w, height = count})
              in
                #curRow s := y0 + count;
                SOME strip
              end
          end
      | SeqReader s =>
          let
            val h = #height (#header s)
            val y0 = !(#curRow s)
          in
            if y0 >= h then NONE
            else if !(#closed s) then
              PngChunks.fail (PngChunks.TruncatedData, NONE, "PngStream reader is closed")
            else
              let
                val count = Int.min (maxRows, h - y0)
                val w = #width (#header s)
                val outStride = #outStride s
                val outBytes = PngAdam7.safeMulAdd (0, count, outStride)
                val () =
                  if outBytes > Word8Array.maxLen then
                    PngChunks.fail (PngChunks.LimitExceeded, NONE, "PNG strip exceeds maximum buffer size")
                  else ()
                val outArr = Word8Array.array (outBytes, 0w0)
                val rb = #rowBytes s
                val need = rb + 1
                val filtBpp = #filtBpp s
                val outBpp = #outBpp s
                val ct = #colorType (#header s)
                val bd = #bitDepth (#header s)
                val trnsKey = #trnsKey s
                val numPlte = #numPlte s
                fun rowLoop i =
                  if i >= count then ()
                  else
                    let
                      val () = ensureInfBytes (s, need)
                      val st = !(#infStart s)
                      val buf = !(#infBuf s)
                      val rowSliceVec =
                        Word8ArraySlice.vector (Word8ArraySlice.slice (buf, st, SOME need))
                      val () = #infStart s := st + need
                      val prev = !(#prevRow s)
                      val cur = !(#curRowBuf s)
                      val rowIdx = y0 + i
                      val () = PngFilter.unfilterRow {
                        src = rowSliceVec,
                        srcOff = 0,
                        prev = prev,
                        hasPrev = (rowIdx > 0),
                        dst = cur,
                        rowBytes = rb,
                        bpp = filtBpp
                      }
                      val () = PngAdam7.unpackRowInto {
                        row = cur,
                        outArr = outArr,
                        outStride = outStride,
                        outBpp = outBpp,
                        colorType = ct,
                        bitDepth = bd,
                        trnsKey = trnsKey,
                        numPlteEntries = numPlte,
                        pw = w,
                        y = i,
                        x0 = 0,
                        dx = 1
                      }
                    in
                      #prevRow s := cur;
                      #curRowBuf s := prev;
                      #curRow s := rowIdx + 1;
                      rowLoop (i + 1)
                    end
                val () = rowLoop 0
                val () =
                  if !(#curRow s) >= h then finishIdatStream s else ()
              in
                SOME (Image.fromBytes {
                  width = w,
                  height = count,
                  layout = #layout s,
                  colorSpace = #colorSpace s,
                  alpha = #alpha s,
                  bytes = Word8Array.vector outArr
                })
              end
          end
    end

  fun foldRows (lim : Png.limits) {path : string, stripHeight : int}
      (f : Image.t * 'a -> 'a) (init : 'a) : 'a =
    let
      val () = if stripHeight <= 0 then raise Domain else ()
      val r = openReader lim path
      fun loop acc =
        case readRows (r, stripHeight) of
          NONE => acc
        | SOME strip => loop (f (strip, acc))
      val res = loop init handle e => (closeReader r; raise e)
      val () = closeReader r
    in
      res
    end

  type writer = {
    sink : ByteSink.sink,
    closed : bool ref,
    width : int,
    height : int,
    normLayout : Image.pixel_layout,
    normColorSpace : Image.color_space,
    normAlpha : Image.alpha_mode,
    colorType : int,
    bitDepth : int,
    strategy : Png.filter_strategy,
    allowAdaptive : bool,
    rowBytes : int,
    filtBpp : int,
    prevRow : Word8Array.array ref,
    curRowBuf : Word8Array.array ref,
    outRowBuf : Word8Array.array,
    scratch : PngFilter.scratch,
    def : Zlib.deflater,
    zBuf : ByteBuf.t,
    idatCount : int ref,
    rowsWritten : int ref
  }

  fun openWriter {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    alpha : Image.alpha_mode,
    options : Png.encode_options
  } : writer =
    let
      val () =
        if width < 1 orelse width > 2147483647 orelse height < 1 orelse height > 2147483647 then
          PngChunks.fail (PngChunks.InvalidHeader, NONE, "PNG width and height must be in 1..2^31-1")
        else ()
      val () =
        case layout of
          Image.Indexed8 pal =>
            let val n = Word8Vector.length pal
            in
              if n < 4 orelse n > 1024 orelse n mod 4 <> 0 then
                PngChunks.fail (PngChunks.InvalidPalette, NONE,
                                "Indexed8 palette length must be in 4..1024 and divisible by 4")
              else ()
            end
        | _ => ()
      val () =
        if #interlace options then
          PngChunks.fail (PngChunks.UnsupportedImageLayout, NONE,
                          "PngStream.openWriter does not support interlaced PNG output")
        else ()
      val spec = PngAdam7.normalizeSpecForPng {
        layout = layout,
        colorSpace = colorSpace,
        alpha = alpha
      }
      val ct = #colorType spec
      val bd = #bitDepth spec
      val prefix = PngAdam7.buildHeaderAndMetaChunksFromSpec {
        opts = toChunksOptions options,
        width = width,
        height = height,
        layout = #layout spec,
        colorSpace = #colorSpace spec,
        colorType = ct,
        bitDepth = bd
      }
      val rb = PngFilter.rowBytes (width, ct, bd)
      val fb = PngFilter.bpp (ct, bd)
      val sink = ByteSink.toFile path
      val () =
        (List.app (fn v => ByteSink.writeBytes (sink, v)) prefix)
        handle e => (ByteSink.close sink handle _ => (); raise e)
    in
      {
        sink = sink,
        closed = ref false,
        width = width,
        height = height,
        normLayout = #layout spec,
        normColorSpace = #colorSpace spec,
        normAlpha = #alpha spec,
        colorType = ct,
        bitDepth = bd,
        strategy = #filter options,
        allowAdaptive = (ct <> 3 andalso bd >= 8),
        rowBytes = rb,
        filtBpp = fb,
        prevRow = ref (Word8Array.array (rb, 0w0)),
        curRowBuf = ref (Word8Array.array (rb, 0w0)),
        outRowBuf = Word8Array.array (1 + rb, 0w0),
        scratch = PngFilter.makeScratch rb,
        def = Zlib.newDeflater (#compression options),
        zBuf = ByteBuf.new 65536,
        idatCount = ref 0,
        rowsWritten = ref 0
      }
    end

  fun flushIdatBuffer (w : writer, force : bool) : unit =
    let
      val n = ByteBuf.length (#zBuf w)
    in
      if (n >= 65536) orelse (force andalso (n > 0 orelse !(#idatCount w) = 0)) then
        let
          val chunk = PngChunks.makeChunk ("IDAT", ByteBuf.toVector (#zBuf w))
        in
          ByteSink.writeBytes (#sink w, chunk);
          ByteBuf.clear (#zBuf w);
          #idatCount w := !(#idatCount w) + 1
        end
      else ()
    end

  fun sameLayout (l1 : Image.pixel_layout, l2 : Image.pixel_layout) : bool =
    case (l1, l2) of
      (Image.Gray8, Image.Gray8) => true
    | (Image.Gray16, Image.Gray16) => true
    | (Image.GrayAlpha8, Image.GrayAlpha8) => true
    | (Image.GrayAlpha16, Image.GrayAlpha16) => true
    | (Image.Rgb8, Image.Rgb8) => true
    | (Image.Rgb16, Image.Rgb16) => true
    | (Image.Rgba8, Image.Rgba8) => true
    | (Image.Rgba16, Image.Rgba16) => true
    | (Image.Indexed8 p1, Image.Indexed8 p2) => p1 = p2
    | _ => false

  fun writeRows (w : writer, strip : Image.t) : unit =
    let
      val () =
        if !(#closed w) then
          PngChunks.fail (PngChunks.TruncatedData, NONE, "PngStream writer is closed")
        else ()
      val sw = Image.width strip
      val sh = Image.height strip
      val () =
        if sw <> #width w then
          PngChunks.fail (PngChunks.InvalidHeader, NONE,
                          "strip width " ^ Int.toString sw ^ " does not match PNG width "
                          ^ Int.toString (#width w))
        else if sh > #height w - !(#rowsWritten w) then
          PngChunks.fail (PngChunks.InvalidHeader, NONE,
                          "strip exceeds declared PNG height " ^ Int.toString (#height w))
        else ()
      val strip' =
        if sameLayout (Image.layout strip, #normLayout w)
           andalso Image.alphaMode strip = #normAlpha w
           andalso PngAdam7.isPngColorSpace (Image.colorSpace strip)
        then strip
        else
          ImageConvert.convertWith {
            layout = #normLayout w,
            colorSpace = #normColorSpace w,
            alpha = #normAlpha w,
            intent = Icc.RelativeColorimetric,
            dither = ImageConvert.RoundNearest
          } strip
      val {bytes = srcBytes, offset = srcOff, pitch = srcPitch} = Image.rawBytes strip'
      val srcBpp = Image.bytesPerPixel (Image.layout strip')
      val rb = #rowBytes w
      fun loop y =
        if y >= sh then ()
        else
          let
            val cur = !(#curRowBuf w)
            val prev = !(#prevRow w)
            val rowIdx = !(#rowsWritten w)
            val () = PngAdam7.packRowFrom {
              srcBytes = srcBytes,
              srcOff = srcOff,
              srcPitch = srcPitch,
              srcBpp = srcBpp,
              bitDepth = #bitDepth w,
              cur = cur,
              pw = #width w,
              y = y,
              x0 = 0,
              dx = 1
            }
            val () = PngFilter.filterRow {
              strategy = toChunksStrategy (#strategy w),
              allowAdaptive = #allowAdaptive w,
              cur = cur,
              prev = prev,
              hasPrev = (rowIdx > 0),
              out = #outRowBuf w,
              outOff = 0,
              rowBytes = rb,
              bpp = #filtBpp w,
              scratch = #scratch w
            }
            val zOut = Zlib.deflateChunk (
              #def w,
              Word8VectorSlice.full (Word8Array.vector (#outRowBuf w)))
          in
            ByteBuf.pushBytes (#zBuf w, zOut);
            flushIdatBuffer (w, false);
            #prevRow w := cur;
            #curRowBuf w := prev;
            #rowsWritten w := rowIdx + 1;
            loop (y + 1)
          end
    in
      loop 0
    end

  fun rowsWritten (w : writer) : int = !(#rowsWritten w)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (let
          val () =
            if !(#rowsWritten w) <> #height w then
              PngChunks.fail (PngChunks.TruncatedData, NONE,
                              "PngStream writer closed after " ^ Int.toString (!(#rowsWritten w))
                              ^ " of " ^ Int.toString (#height w) ^ " rows")
            else ()
          val zEnd = Zlib.finishDeflate (#def w)
          val () = ByteBuf.pushBytes (#zBuf w, zEnd)
          val () = flushIdatBuffer (w, true)
          val () = ByteSink.writeBytes (#sink w, PngChunks.makeIendChunk ())
        in
          ByteSink.close (#sink w)
        end)
       handle e => (ByteSink.close (#sink w) handle _ => (); raise e))
end
