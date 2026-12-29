(* Constant-memory MCU-row streaming JPEG reader and writer. *)

(* Implements: JPEG_STREAM *)
structure JpegStream :> JPEG_STREAM =
struct
  fun raiseErr (code : Jpeg.error_code, off : int option, msg : string) : 'a =
    raise Jpeg.JpegError {code = code, offset = off, message = msg}

  fun mapErrKind (k : JpegBits.err_kind) : Jpeg.error_code =
    case k of
      JpegBits.EInvalidMarker => Jpeg.InvalidMarker
    | JpegBits.EInvalidFrame => Jpeg.InvalidFrame
    | JpegBits.EInvalidScan => Jpeg.InvalidScan
    | JpegBits.EInvalidHuffmanTable => Jpeg.InvalidHuffmanTable
    | JpegBits.EInvalidQuantTable => Jpeg.InvalidQuantTable
    | JpegBits.EInvalidRestartMarker => Jpeg.InvalidRestartMarker
    | JpegBits.EUnsupportedArithmeticCoding => Jpeg.UnsupportedArithmeticCoding
    | JpegBits.EUnsupportedHierarchicalMode => Jpeg.UnsupportedHierarchicalMode
    | JpegBits.EUnsupportedPrecision => Jpeg.UnsupportedPrecision
    | JpegBits.EUnsupportedImageLayout => Jpeg.UnsupportedImageLayout
    | JpegBits.ELimitExceeded => Jpeg.LimitExceeded
    | JpegBits.ETruncatedData => Jpeg.TruncatedData

  fun wrapInternal (f : unit -> 'a) : 'a =
    f ()
    handle JpegBits.InternalError (k, off, msg) => raiseErr (mapErrKind k, off, msg)

  fun checkUnsupportedMarker (m : int) : unit =
    if m = 0xC9 orelse m = 0xCA orelse m = 0xCB orelse m = 0xCC then
      raiseErr (Jpeg.UnsupportedArithmeticCoding, NONE,
                "arithmetic coding marker 0xFF" ^ Int.fmt StringCvt.HEX m ^ " is unsupported")
    else if (m >= 0xC5 andalso m <= 0xC7) orelse (m >= 0xCD andalso m <= 0xCF)
            orelse m = 0xDE orelse m = 0xDF then
      raiseErr (Jpeg.UnsupportedHierarchicalMode, NONE,
                "hierarchical/differential marker 0xFF" ^ Int.fmt StringCvt.HEX m ^ " is unsupported")
    else ()

  fun classifySubsampling (comps : JpegProg.frame_comp vector) : Jpeg.subsampling =
    case Vector.length comps of
      1 => Jpeg.Grayscale
    | 3 =>
        let
          val c0 = Vector.sub (comps, 0)
          val c1 = Vector.sub (comps, 1)
          val c2 = Vector.sub (comps, 2)
        in
          if #h c1 = 1 andalso #v c1 = 1 andalso #h c2 = 1 andalso #v c2 = 1 then
            case (#h c0, #v c0) of
              (1, 1) => Jpeg.Sub444
            | (2, 1) => Jpeg.Sub422
            | (2, 2) => Jpeg.Sub420
            | (1, 2) => Jpeg.Sub440
            | _ => Jpeg.Sub444
          else Jpeg.Sub444
        end
    | _ => Jpeg.Sub444

  datatype reader_impl =
      FullReader of {
        info : Jpeg.header_info,
        img : Image.t,
        curRow : int ref
      }
    | SeqReader of {
        src : ByteSource.source,
        closed : bool ref,
        info : Jpeg.header_info,
        width : int,
        height : int,
        precision : int,
        maxH : int,
        maxV : int,
        frameComps : JpegProg.frame_comp vector,
        scanComps : JpegProg.scan_comp vector,
        dcTbls : JpegHuff.dec_table vector,
        acTbls : JpegHuff.dec_table vector,
        quants : int vector vector,
        restartInterval : int,
        colorMode : JpegSample.color_mode,
        icc : Icc.profile option,
        mcuCols : int,
        mcuRows : int,
        mcuH : int,
        strides : int vector,
        mcuPlanes : int array vector,
        blk : int array,
        wsInt : int array,
        wsReal : real array,
        dcPreds : int ref vector,
        mcuCount : int ref,
        rstIdx : int ref,
        br : JpegBits.bit_reader,
        curRow : int ref,
        curMcuRow : int ref,
        cache : Image.t option ref,
        cacheOff : int ref
      }

  type reader = reader_impl

  fun parseDqtSeg (v : Word8Vector.vector, quantTables : int vector option array) : unit =
    let
      val endOff = Word8Vector.length v
      fun loop off =
        if off = endOff then ()
        else if off > endOff then
          raiseErr (Jpeg.InvalidQuantTable, NONE, "DQT segment length mismatch")
        else
          let
            val pqTq = JpegBits.u8 (v, off)
            val pq = pqTq div 16
            val tq = pqTq mod 16
            val () =
              if (pq <> 0 andalso pq <> 1) orelse tq > 3 then
                raiseErr (Jpeg.InvalidQuantTable, NONE, "invalid DQT precision or table selector")
              else ()
            val entryBytes = if pq = 0 then 64 else 128
            val () =
              if off + 1 + entryBytes > endOff then
                raiseErr (Jpeg.InvalidQuantTable, NONE, "truncated DQT table payload")
              else ()
            val natA = Array.array (64, 1)
            fun readEntries k =
              if k >= 64 then ()
              else
                let
                  val qv =
                    if pq = 0 then JpegBits.u8 (v, off + 1 + k)
                    else JpegBits.u16 (v, off + 1 + 2 * k)
                in
                  if qv <= 0 then
                    raiseErr (Jpeg.InvalidQuantTable, NONE, "quantization table entry must be positive")
                  else (
                    Array.update (natA, Vector.sub (JpegDct.zigzagToNatural, k), qv);
                    readEntries (k + 1)
                  )
                end
          in
            readEntries 0;
            Array.update (quantTables, tq, SOME (Array.vector natA));
            loop (off + 1 + entryBytes)
          end
    in
      if endOff = 0 then raiseErr (Jpeg.InvalidQuantTable, NONE, "empty DQT segment")
      else loop 0
    end

  fun parseDhtSeg (v : Word8Vector.vector,
                   dcTables : JpegHuff.dec_table option array,
                   acTables : JpegHuff.dec_table option array) : unit =
    let
      val endOff = Word8Vector.length v
      fun loop off =
        if off = endOff then ()
        else if off > endOff orelse off + 17 > endOff then
          raiseErr (Jpeg.InvalidHuffmanTable, NONE, "truncated DHT header")
        else
          let
            val tcTh = JpegBits.u8 (v, off)
            val tc = tcTh div 16
            val th = tcTh mod 16
            val () =
              if (tc <> 0 andalso tc <> 1) orelse th > 3 then
                raiseErr (Jpeg.InvalidHuffmanTable, NONE, "invalid DHT class or table selector")
              else ()
            val bits = Vector.tabulate (16, fn i => JpegBits.u8 (v, off + 1 + i))
            val total = Vector.foldl (fn (c, acc) => acc + c) 0 bits
            val () =
              if total > 256 orelse off + 17 + total > endOff then
                raiseErr (Jpeg.InvalidHuffmanTable, NONE, "invalid or truncated DHT HUFFVAL")
              else ()
            val huffval = Vector.tabulate (total, fn i => JpegBits.u8 (v, off + 17 + i))
            val tbl = JpegHuff.buildDec (bits, huffval, NONE)
          in
            if tc = 0 then Array.update (dcTables, th, SOME tbl)
            else Array.update (acTables, th, SOME tbl);
            loop (off + 17 + total)
          end
    in
      if endOff = 0 then raiseErr (Jpeg.InvalidHuffmanTable, NONE, "empty DHT segment")
      else loop 0
    end

  fun openReader (lim : Jpeg.limits) (path : string) : reader =
    wrapInternal (fn () =>
      let
        val src = ByteSource.fromFile path
        val pos = ref (IntInf.fromInt 0)
        val cBuf = ref (Word8Vector.fromList [])
        val cOff = ref 0
        fun ensureChunk () =
          if !cOff < Word8Vector.length (!cBuf) then true
          else
            let val ch = ByteSource.readAt (src, !pos, 16384)
            in
              if Word8Vector.length ch = 0 then false
              else (pos := IntInf.+ (!pos, IntInf.fromInt (Word8Vector.length ch));
                    cBuf := ch; cOff := 0; true)
            end
        fun readN n =
          if n <= 0 then Word8Vector.fromList []
          else
            let
              fun gather (left, acc) =
                if left <= 0 then Word8Vector.concat (List.rev acc)
                else if not (ensureChunk ()) then
                  raiseErr (Jpeg.TruncatedData, NONE, "truncated JPEG header")
                else
                  let
                    val avail = Word8Vector.length (!cBuf) - !cOff
                    val take = Int.min (left, avail)
                    val piece = Word8VectorSlice.vector (Word8VectorSlice.slice (!cBuf, !cOff, SOME take))
                  in
                    cOff := !cOff + take;
                    gather (left - take, piece :: acc)
                  end
            in gather (n, []) end
        fun readByte () =
          if not (ensureChunk ()) then NONE
          else
            let val b = Word8Vector.sub (!cBuf, !cOff)
            in cOff := !cOff + 1; SOME (Word8.toInt b) end
        fun unreadBuf () =
          if !cOff >= Word8Vector.length (!cBuf) then Word8Vector.fromList []
          else Word8VectorSlice.vector (Word8VectorSlice.slice (!cBuf, !cOff, NONE))
        val hdrBuf = JpegBits.bufNew 4096
      in
        (let
           val soi = readN 2
           val () = JpegBits.bufPushBytes (hdrBuf, soi)
           val () =
             if JpegBits.u8 (soi, 0) <> 0xFF orelse JpegBits.u8 (soi, 1) <> 0xD8 then
               raiseErr (Jpeg.InvalidMarker, SOME 0, "missing JPEG SOI marker")
             else ()
           val quantTables : int vector option array = Array.array (4, NONE)
           val dcTables : JpegHuff.dec_table option array = Array.array (4, NONE)
           val acTables : JpegHuff.dec_table option array = Array.array (4, NONE)
           val restartInterval = ref 0
           val metaBytes = ref 0
           val segCount = ref 0
           val maxSegments = 4096
           val frameRef : {
             mode : Jpeg.mode,
             precision : int,
             width : int,
             height : int,
             comps : JpegProg.frame_comp vector,
             maxH : int,
             maxV : int
           } option ref = ref NONE

           fun readMarker () =
             let
               fun findFF () =
                 case readByte () of
                   NONE => raiseErr (Jpeg.TruncatedData, NONE, "unexpected EOF reading JPEG markers")
                 | SOME 0xFF => ()
                 | SOME _ => raiseErr (Jpeg.InvalidMarker, NONE, "expected 0xFF marker byte")
               fun skipFFs () =
                 case readByte () of
                   NONE => raiseErr (Jpeg.TruncatedData, NONE, "unexpected EOF after 0xFF")
                 | SOME 0xFF => skipFFs ()
                 | SOME 0x00 => raiseErr (Jpeg.InvalidMarker, NONE, "illegal stuffed 0xFF 0x00 outside entropy data")
                 | SOME m => m
             in
               findFF ();
               skipFFs ()
             end

           fun fallbackRest (extraBytes : Word8Vector.vector list) : reader =
             let
               val headRem = unreadBuf ()
               val maxRest =
                 IntInf.min (
                   IntInf.fromInt (128 * 1024 * 1024),
                   IntInf.+ (IntInf.* (IntInf.fromInt (Int.max (0, #maxPixels lim)), IntInf.fromInt 8),
                             IntInf.+ (IntInf.fromInt (Int.max (0, #maxMetadataBytes lim)), IntInf.fromInt 65536)))
               val remFile = IntInf.- (ByteSource.size src, !pos)
               val totalRem = IntInf.+ (remFile, IntInf.fromInt (Word8Vector.length headRem))
               val () =
                 if IntInf.> (totalRem, maxRest) then
                   raiseErr (Jpeg.LimitExceeded, NONE, "JPEG stream exceeds bounded size limit")
                 else ()
               fun readAllRest (left : int, acc : Word8Vector.vector list) =
                 if left <= 0 then Word8Vector.concat (List.rev acc)
                 else
                   let
                     val take = Int.min (65536, left)
                     val ch = ByteSource.readAt (src, !pos, take)
                     val n = Word8Vector.length ch
                   in
                     if n = 0 then Word8Vector.concat (List.rev acc)
                     else (pos := IntInf.+ (!pos, IntInf.fromInt n); readAllRest (left - n, ch :: acc))
                   end
               val rest = readAllRest (Int.max (0, IntInf.toInt remFile), [])
               val () = ByteSource.close src handle _ => ()
               val full = Word8Vector.concat (JpegBits.bufToVector hdrBuf :: extraBytes @ [headRem, rest])
               val doc = Jpeg.decodeDocument {
                 limits = lim,
                 upsampling = Jpeg.BoxNearest,
                 dct = Jpeg.FastIntLlm,
                 applyExifOrientation = false
               } full
             in
               FullReader {
                 info = #info doc,
                 img = #image doc,
                 curRow = ref 0
               }
             end

           fun loopMarkers () : reader =
             let
               val () = segCount := !segCount + 1
               val () =
                 if !segCount > maxSegments then
                   raiseErr (Jpeg.LimitExceeded, NONE, "JPEG header marker segment count exceeds limit")
                 else ()
               val m = readMarker ()
               val () = checkUnsupportedMarker m
             in
               if m = 0xD9 then
                 raiseErr (Jpeg.InvalidScan, NONE, "JPEG stream contains no SOS scan")
               else if m = 0xD8 then
                 raiseErr (Jpeg.InvalidMarker, NONE, "unexpected nested SOI marker")
               else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
                 (JpegBits.bufPush8 (hdrBuf, 0xFF);
                  JpegBits.bufPush8 (hdrBuf, m);
                  loopMarkers ())
               else
                 let
                   val lbytes = readN 2
                   val segLen = JpegBits.u16 (lbytes, 0)
                   val () =
                     if segLen < 2 then
                       raiseErr (Jpeg.InvalidMarker, NONE, "JPEG marker segment length < 2")
                     else ()
                   val payLen = segLen - 2
                   val () =
                     if (m >= 0xE0 andalso m <= 0xEF) orelse m = 0xFE then
                       if #maxMetadataBytes lim < 0 orelse payLen > #maxMetadataBytes lim - !metaBytes then
                         raiseErr (Jpeg.LimitExceeded, NONE,
                                   "cumulative JPEG metadata bytes exceed maxMetadataBytes limit")
                       else metaBytes := !metaBytes + payLen
                     else ()
                   val pay = readN payLen
                   val segWithHdr = Word8Vector.concat [
                     Word8Vector.fromList [0wxFF, Word8.fromInt m],
                     lbytes, pay]
                 in
                   if m = 0xDA then
                     case !frameRef of
                       NONE => raiseErr (Jpeg.InvalidScan, NONE, "SOS marker before SOF")
                     | SOME f =>
                         let
                           val canStream =
                             (#mode f = Jpeg.Baseline orelse #mode f = Jpeg.ExtendedSequential)
                             andalso #height f > 0
                             andalso Word8Vector.length pay >= 6
                             andalso JpegBits.u8 (pay, 0) = Vector.length (#comps f)
                         in
                           if not canStream then
                             fallbackRest [segWithHdr]
                           else
                             let
                               val ns = JpegBits.u8 (pay, 0)
                               val () =
                                 if Word8Vector.length pay <> 4 + 2 * ns then
                                   raiseErr (Jpeg.InvalidScan, NONE, "SOS segment length mismatch")
                                 else ()
                               val ss = JpegBits.u8 (pay, 1 + 2 * ns)
                               val se = JpegBits.u8 (pay, 2 + 2 * ns)
                               val ahAl = JpegBits.u8 (pay, 3 + 2 * ns)
                               val ah = ahAl div 16
                               val al = ahAl mod 16
                               val () =
                                 if ss <> 0 orelse se <> 63 orelse ah <> 0 orelse al <> 0 then
                                   raiseErr (Jpeg.InvalidScan, NONE,
                                             "sequential DCT SOS requires Ss=0, Se=63, Ah=0, Al=0")
                                 else ()
                               val comps = #comps f
                               val seenComps : int list ref = ref []
                               val mcuBlocks = ref 0
                               val scanComps = Vector.tabulate (ns, fn i =>
                                 let
                                   val cid = JpegBits.u8 (pay, 1 + 2 * i)
                                   val tdTa = JpegBits.u8 (pay, 2 + 2 * i)
                                   val td = tdTa div 16
                                   val ta = tdTa mod 16
                                   fun findCi k =
                                     if k >= ns then
                                       raiseErr (Jpeg.InvalidScan, NONE, "SOS references unknown component ID")
                                     else if #id (Vector.sub (comps, k)) = cid then k
                                     else findCi (k + 1)
                                   val ci = findCi 0
                                   val fc = Vector.sub (comps, ci)
                                 in
                                   if List.exists (fn prev => prev = ci) (!seenComps) then
                                     raiseErr (Jpeg.InvalidScan, NONE, "duplicate component in SOS")
                                   else if td > 3 orelse ta > 3 then
                                     raiseErr (Jpeg.InvalidScan, NONE, "invalid Huffman selector in SOS")
                                   else (
                                     seenComps := ci :: (!seenComps);
                                     mcuBlocks := !mcuBlocks + (#h fc) * (#v fc);
                                     {compIdx = ci, td = td, ta = ta}
                                   )
                                 end)
                               val () =
                                 if ns > 1 andalso !mcuBlocks > 10 then
                                   raiseErr (Jpeg.InvalidScan, NONE,
                                             "interleaved MCU contains more than 10 blocks ("
                                             ^ Int.toString (!mcuBlocks) ^ ")")
                                 else ()
                               val dcTs = Vector.tabulate (ns, fn i =>
                                 let val td = #td (Vector.sub (scanComps, i))
                                 in
                                   case Array.sub (dcTables, td) of
                                     SOME t => t
                                   | NONE => raiseErr (Jpeg.InvalidHuffmanTable, NONE,
                                                       "missing DC Huffman table")
                                 end)
                               val acTs = Vector.tabulate (ns, fn i =>
                                 let val ta = #ta (Vector.sub (scanComps, i))
                                 in
                                   case Array.sub (acTables, ta) of
                                     SOME t => t
                                   | NONE => raiseErr (Jpeg.InvalidHuffmanTable, NONE,
                                                       "missing AC Huffman table")
                                 end)
                               val qs = Vector.tabulate (ns, fn i =>
                                 let val tq = #tq (Vector.sub (comps, #compIdx (Vector.sub (scanComps, i))))
                                 in
                                   case Array.sub (quantTables, tq) of
                                     SOME q => q
                                   | NONE => raiseErr (Jpeg.InvalidQuantTable, NONE,
                                                       "missing quantization table")
                                 end)
                               (* Build minimal synthetic header buffer + SOS/EOI so Jpeg.inspectHeader parses all metadata cleanly *)
                               val hdrOnly = Word8Vector.concat [
                                 JpegBits.bufToVector hdrBuf,
                                 Word8Vector.fromList [0wxFF, 0wxDA]
                               ]
                               val info = Jpeg.inspectHeader hdrOnly
                               val meta = #metadata info
                               val compIds = List.tabulate (ns, fn ci => #id (Vector.sub (comps, ci)))
                               val adobeTr = Option.map #transform (#adobe meta)
                               val colorMode = JpegSample.resolveDecodeColor (
                                 ns, compIds, Option.isSome (#jfif meta), adobeTr)
                               val w = #width f
                               val h = #height f
                               val maxH = #maxH f
                               val maxV = #maxV f
                               val mcuCols = (w + 8 * maxH - 1) div (8 * maxH)
                               val mcuRows = (h + 8 * maxV - 1) div (8 * maxV)
                               val mcuH = 8 * maxV
                               val strides = Vector.tabulate (ns, fn ci =>
                                 mcuCols * (#h (Vector.sub (comps, ci))) * 8)
                               val mcuPlanes = Vector.tabulate (ns, fn ci =>
                                 let
                                   val fc = Vector.sub (comps, ci)
                                   val sw = Vector.sub (strides, ci)
                                   val sz = JpegSample.safeMulChecked (sw, (#v fc) * 8, Array.maxLen,
                                                                       "MCU row plane exceeds maximum array length")
                                 in
                                   Array.array (sz, 0)
                                 end)
                               val refill = fn () =>
                                 let val chunk = ByteSource.readAt (src, !pos, 16384)
                                 in
                                   if Word8Vector.length chunk = 0 then NONE
                                   else (pos := IntInf.+ (!pos, IntInf.fromInt (Word8Vector.length chunk)); SOME chunk)
                                 end
                               val br = JpegBits.brFromStream (unreadBuf (), refill)
                             in
                               SeqReader {
                                 src = src,
                                 closed = ref false,
                                 info = info,
                                 width = w,
                                 height = h,
                                 precision = #precision f,
                                 maxH = maxH,
                                 maxV = maxV,
                                 frameComps = comps,
                                 scanComps = scanComps,
                                 dcTbls = dcTs,
                                 acTbls = acTs,
                                 quants = qs,
                                 restartInterval = !restartInterval,
                                 colorMode = colorMode,
                                 icc = #icc meta,
                                 mcuCols = mcuCols,
                                 mcuRows = mcuRows,
                                 mcuH = mcuH,
                                 strides = strides,
                                 mcuPlanes = mcuPlanes,
                                 blk = Array.array (64, 0),
                                 wsInt = Array.array (64, 0),
                                 wsReal = Array.array (64, 0.0),
                                 dcPreds = Vector.tabulate (ns, fn _ => ref 0),
                                 mcuCount = ref 0,
                                 rstIdx = ref 0,
                                 br = br,
                                 curRow = ref 0,
                                 curMcuRow = ref 0,
                                 cache = ref NONE,
                                 cacheOff = ref 0
                               }
                             end
                         end
                   else
                     (JpegBits.bufPushBytes (hdrBuf, segWithHdr);
                      if m = 0xC0 orelse m = 0xC1 orelse m = 0xC2 orelse m = 0xC3 then
                        let
                          val () =
                            if Option.isSome (!frameRef) then
                              raiseErr (Jpeg.InvalidFrame, NONE, "duplicate SOF marker")
                            else ()
                          val mode =
                            case m of
                              0xC0 => Jpeg.Baseline
                            | 0xC1 => Jpeg.ExtendedSequential
                            | 0xC2 => Jpeg.Progressive
                            | _ => Jpeg.Lossless
                          val plen = Word8Vector.length pay
                          val () =
                            if plen < 6 then raiseErr (Jpeg.InvalidFrame, NONE, "SOF segment too short")
                            else ()
                          val prec = JpegBits.u8 (pay, 0)
                          val hh = JpegBits.u16 (pay, 1)
                          val ww = JpegBits.u16 (pay, 3)
                          val nc = JpegBits.u8 (pay, 5)
                          val () =
                            if plen <> 6 + 3 * nc then
                              raiseErr (Jpeg.InvalidFrame, NONE, "SOF length does not match component count")
                            else if ww = 0 then
                              raiseErr (Jpeg.InvalidFrame, NONE, "SOF image width must be positive")
                            else if nc <= 0 then
                              raiseErr (Jpeg.InvalidFrame, NONE, "SOF component count must be positive")
                            else if nc > 4 then
                              raiseErr (Jpeg.UnsupportedImageLayout, NONE,
                                        "JPEG frames with more than 4 components are unsupported")
                            else ()
                          val () =
                            case mode of
                              Jpeg.Baseline =>
                                if prec <> 8 then
                                  raiseErr (Jpeg.UnsupportedPrecision, NONE,
                                            "SOF0 Baseline requires 8-bit precision")
                                else ()
                            | Jpeg.ExtendedSequential =>
                                if prec <> 8 andalso prec <> 12 then
                                  raiseErr (Jpeg.UnsupportedPrecision, NONE,
                                            "SOF1 Extended Sequential requires 8- or 12-bit precision")
                                else ()
                            | Jpeg.Progressive =>
                                if prec <> 8 andalso prec <> 12 then
                                  raiseErr (Jpeg.UnsupportedPrecision, NONE,
                                            "SOF2 Progressive requires 8- or 12-bit precision")
                                else ()
                            | Jpeg.Lossless =>
                                if prec < 2 orelse prec > 16 then
                                  raiseErr (Jpeg.UnsupportedPrecision, NONE,
                                            "SOF3 Lossless requires 2..16-bit precision")
                                else ()
                          val () =
                            if hh = 0 andalso (mode = Jpeg.Progressive orelse mode = Jpeg.Lossless) then
                              raiseErr (Jpeg.InvalidFrame, NONE,
                                        "SOF height = 0 (DNL) is only supported for sequential DCT frames")
                            else ()
                          val () =
                            if ww > #maxWidth lim orelse hh > #maxHeight lim then
                              raiseErr (Jpeg.LimitExceeded, NONE, "image dimensions exceed limits")
                            else if hh > 0 andalso (#maxPixels lim <= 0 orelse ww > #maxPixels lim div hh) then
                              raiseErr (Jpeg.LimitExceeded, NONE, "image pixels exceed maxPixels")
                            else ()
                          val seenIds : int list ref = ref []
                          val maxHr = ref 1
                          val maxVr = ref 1
                          val comps = Vector.tabulate (nc, fn i =>
                            let
                              val b = 6 + 3 * i
                              val id = JpegBits.u8 (pay, b)
                              val hv = JpegBits.u8 (pay, b + 1)
                              val hi = hv div 16
                              val vi = hv mod 16
                              val tq = JpegBits.u8 (pay, b + 2)
                            in
                              if List.exists (fn prev => prev = id) (!seenIds) then
                                raiseErr (Jpeg.InvalidFrame, NONE, "duplicate component ID in SOF")
                              else if hi < 1 orelse hi > 4 orelse vi < 1 orelse vi > 4 then
                                raiseErr (Jpeg.InvalidFrame, NONE, "invalid SOF component factors")
                              else if mode = Jpeg.Lossless andalso tq <> 0 then
                                raiseErr (Jpeg.InvalidFrame, NONE, "SOF3 Lossless component Tq must be 0")
                              else if tq > 3 then
                                raiseErr (Jpeg.InvalidFrame, NONE, "invalid quantization table selector in SOF")
                              else (
                                seenIds := id :: (!seenIds);
                                if hi > !maxHr then maxHr := hi else ();
                                if vi > !maxVr then maxVr := vi else ();
                                {id = id, h = hi, v = vi, tq = tq}
                              )
                            end)
                        in
                          frameRef := SOME {
                            mode = mode,
                            precision = prec,
                            width = ww,
                            height = hh,
                            comps = comps,
                            maxH = !maxHr,
                            maxV = !maxVr
                          };
                          loopMarkers ()
                        end
                      else if m = 0xDB then
                        (parseDqtSeg (pay, quantTables);
                         loopMarkers ())
                      else if m = 0xC4 then
                        (parseDhtSeg (pay, dcTables, acTables);
                         loopMarkers ())
                      else if m = 0xDD then
                        (if Word8Vector.length pay <> 2 then
                           raiseErr (Jpeg.InvalidMarker, NONE, "DRI segment length must be 4")
                         else restartInterval := JpegBits.u16 (pay, 0);
                         loopMarkers ())
                      else
                        loopMarkers ())
                 end
             end
         in
           loopMarkers ()
         end)
        handle e => (ByteSource.close src handle _ => (); raise e)
      end)

  fun readerInfo (r : reader) : Jpeg.header_info =
    case r of
      FullReader s => #info s
    | SeqReader s => #info s

  fun readerHeader (r : reader) : Jpeg.header_info = readerInfo r

  fun rowsRemaining (r : reader) : int =
    case r of
      FullReader s => #height (#info s) - !(#curRow s)
    | SeqReader s => #height s - !(#curRow s)

  fun closeReader (r : reader) : unit =
    case r of
      FullReader _ => ()
    | SeqReader s =>
        if !(#closed s) then ()
        else (#closed s := true; ByteSource.close (#src s) handle _ => ())

  fun decodeNextMcuRow (s) : Image.t =
    let
      val w = #width s
      val h = #height s
      val my = !(#curMcuRow s)
      val rowsLeft = h - my * (#mcuH s)
      val stripH = Int.min (#mcuH s, rowsLeft)
      val comps = #frameComps s
      val scanComps = #scanComps s
      val ns = Vector.length scanComps
      val mcuCols = #mcuCols s
      val rstInt = #restartInterval s

      fun checkRestart () =
        if rstInt > 0 andalso !(#mcuCount s) > 0 andalso (!(#mcuCount s) mod rstInt = 0) then (
          JpegBits.consumeRestart (#br s, !(#rstIdx s));
          #rstIdx s := !(#rstIdx s) + 1;
          Vector.app (fn r => r := 0) (#dcPreds s)
        ) else ()

      fun mcuCol mx =
        if mx >= mcuCols then ()
        else (
          checkRestart ();
          let
            fun compLoop si =
              if si >= ns then ()
              else
                let
                  val sc = Vector.sub (scanComps, si)
                  val ci = #compIdx sc
                  val fc = Vector.sub (comps, ci)
                  val hi = #h fc
                  val vi = #v fc
                  val dcTbl = Vector.sub (#dcTbls s, si)
                  val acTbl = Vector.sub (#acTbls s, si)
                  val quant = Vector.sub (#quants s, si)
                  val pred = Vector.sub (#dcPreds s, si)
                  val plane = Vector.sub (#mcuPlanes s, ci)
                  val stride = Vector.sub (#strides s, ci)
                  fun bvLoop bv =
                    if bv >= vi then ()
                    else
                      let
                        val py = bv * 8
                        fun bhLoop bh =
                          if bh >= hi then ()
                          else
                            let val px = (mx * hi + bh) * 8
                            in
                              JpegProg.decodeSeqBlock (dcTbl, acTbl, #br s, pred, #blk s);
                              JpegProg.runIdct (false, #blk s, 0, quant, #precision s, plane,
                                                py * stride + px, stride, #wsInt s, #wsReal s);
                              bhLoop (bh + 1)
                            end
                      in
                        bhLoop 0;
                        bvLoop (bv + 1)
                      end
                in
                  bvLoop 0;
                  compLoop (si + 1)
                end
          in
            compLoop 0;
            #mcuCount s := !(#mcuCount s) + 1;
            mcuCol (mx + 1)
          end
        )

      val () = mcuCol 0
      val () = #curMcuRow s := my + 1
      val () =
        if my + 1 >= #mcuRows s then
          let
            fun finishTrailing count =
              if count > 4096 then
                raiseErr (Jpeg.LimitExceeded, NONE, "JPEG trailing marker count exceeds limit")
              else
                let val m = JpegBits.brReadNextMarker (#br s)
                in
                  checkUnsupportedMarker m;
                  if m = 0xD9 then ()
                  else if m = 0xD8 then
                    raiseErr (Jpeg.InvalidMarker, NONE, "unexpected nested SOI marker")
                  else if m = 0xC0 orelse m = 0xC1 orelse m = 0xC2 orelse m = 0xC3 then
                    raiseErr (Jpeg.InvalidFrame, NONE, "duplicate SOF marker")
                  else if m = 0xDA then
                    raiseErr (Jpeg.InvalidScan, NONE, "unexpected extra SOS marker after single-scan frame")
                  else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
                    finishTrailing (count + 1)
                  else
                    let val segLen = JpegBits.brReadU16 (#br s)
                    in
                      if segLen < 2 then
                        raiseErr (Jpeg.InvalidMarker, NONE, "JPEG marker segment length < 2")
                      else (
                        JpegBits.brSkipBytes (#br s, segLen - 2);
                        finishTrailing (count + 1)
                      )
                    end
                end
          in
            finishTrailing 0
          end
        else ()
      val maxH = #maxH s
      val maxV = #maxV s
      val fullPlanes = Vector.tabulate (ns, fn ci =>
        let
          val fc = Vector.sub (comps, ci)
          val hi = #h fc
          val vi = #v fc
          val compW = (w * hi + maxH - 1) div maxH
          val compH = (stripH * vi + maxV - 1) div maxV
        in
          JpegSample.upsamplePlane (
            Vector.sub (#mcuPlanes s, ci), Vector.sub (#strides s, ci),
            compW, compH, hi, vi, maxH, maxV, w, stripH, false)
        end)
    in
      JpegSample.assembleImage (w, stripH, #precision s, #colorMode s, fullPlanes, #icc s)
    end

  fun concatStrips (strips : Image.t list) : Image.t =
    case strips of
      [single] => single
    | first :: _ =>
        let
          val w = Image.width first
          val lay = Image.layout first
          val cs = Image.colorSpace first
          val am = Image.alphaMode first
          val totalH = List.foldl (fn (im, acc) => acc + Image.height im) 0 strips
          val parts = List.map Image.toCompactBytes strips
        in
          Image.fromBytes {
            width = w,
            height = totalH,
            layout = lay,
            colorSpace = cs,
            alpha = am,
            bytes = Word8Vector.concat parts
          }
        end
    | [] => raiseErr (Jpeg.TruncatedData, NONE, "empty strip list")

  fun readRows (r : reader, maxRows : int) : Image.t option =
    wrapInternal (fn () =>
      let
        val () = if maxRows <= 0 then raise Domain else ()
      in
        case r of
          FullReader s =>
            let
              val h = #height (#info s)
              val y0 = !(#curRow s)
            in
              if y0 >= h then NONE
              else
                let
                  val count = Int.min (maxRows, h - y0)
                  val w = #width (#info s)
                  val strip = Image.crop (#img s, {x = 0, y = y0, width = w, height = count})
                in
                  #curRow s := y0 + count;
                  SOME strip
                end
            end
        | SeqReader s =>
            if !(#curRow s) >= #height s then NONE
            else if !(#closed s) then
              raiseErr (Jpeg.TruncatedData, NONE, "JpegStream reader is closed")
            else
              let
                val want = Int.min (maxRows, #height s - !(#curRow s))
                val w = #width s
                fun gather (rem : int, acc : Image.t list) : Image.t list =
                  if rem <= 0 then List.rev acc
                  else
                    case !(#cache s) of
                      SOME cached =>
                        let
                          val ch = Image.height cached
                          val off = !(#cacheOff s)
                          val avail = ch - off
                          val take = Int.min (rem, avail)
                          val piece =
                            if off = 0 andalso take = ch then cached
                            else Image.crop (cached, {x = 0, y = off, width = w, height = take})
                        in
                          if take = avail then
                            (#cache s := NONE; #cacheOff s := 0)
                          else
                            #cacheOff s := off + take;
                          #curRow s := !(#curRow s) + take;
                          gather (rem - take, piece :: acc)
                        end
                    | NONE =>
                        let
                          val mcuImg = decodeNextMcuRow s
                        in
                          #cache s := SOME mcuImg;
                          #cacheOff s := 0;
                          gather (rem, acc)
                        end
              in
                SOME (concatStrips (gather (want, [])))
              end
      end)

  fun foldRows (lim : Jpeg.limits) {path : string, stripHeight : int}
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
    colorMode : JpegSample.color_mode,
    frameComps : JpegProg.frame_comp vector,
    maxH : int,
    maxV : int,
    mcuH : int,
    mcuCols : int,
    lumaQ : int vector,
    chromaQ : int vector,
    dcTblIds : int vector,
    acTblIds : int vector,
    dcEncs : JpegHuff.enc_table vector,
    acEncs : JpegHuff.enc_table vector,
    dcPreds : int ref vector,
    useFloat : bool,
    restartInterval : int,
    mcuCount : int ref,
    rstIdx : int ref,
    outBuf : JpegBits.buf,
    bw : JpegBits.bit_writer,
    rowBytes : int,
    mcuRowBuf : Word8Array.array,
    queuedRows : int ref,
    rowsWritten : int ref,
    coeffs : int array,
    wsInt : int array,
    wsReal : real array
  }

  fun emitIccApp2Markers (out : JpegBits.buf, prof : Icc.profile) : unit =
    let
      val raw = Icc.toBytes prof
      val totalLen = Word8Vector.length raw
      val maxChunk = 65519
      val totalChunks = if totalLen = 0 then 1 else (totalLen + maxChunk - 1) div maxChunk
      val () =
        if totalChunks > 255 then
          raiseErr (Jpeg.LimitExceeded, NONE, "ICC profile exceeds 255 JPEG APP2 chunks")
        else ()
      fun emitChunk i =
        if i >= totalChunks then ()
        else
          let
            val start = i * maxChunk
            val clen = Int.min (maxChunk, totalLen - start)
            val b = JpegBits.bufNew (clen + 14)
            val () = JpegBits.bufPushString (b, "ICC_PROFILE\000")
            val () = JpegBits.bufPush8 (b, i + 1)
            val () = JpegBits.bufPush8 (b, totalChunks)
            val () = JpegBits.bufPushBytes (b, JpegBits.sliceBytes (raw, start, clen))
          in
            JpegBits.bufMarker (out, 0xE2, JpegBits.bufToVector b);
            emitChunk (i + 1)
          end
    in
      emitChunk 0
    end

  fun openWriter {
    path : string,
    width : int,
    height : int,
    layout : Image.pixel_layout,
    colorSpace : Image.color_space,
    options : Jpeg.encode_options
  } : writer =
    wrapInternal (fn () =>
      let
        val () =
          if #progressive options then
            raiseErr (Jpeg.InvalidMarker, NONE,
                      "JpegStream.openWriter does not support progressive JPEG output")
          else ()
        val q = #quality options
        val () =
          if q < 1 orelse q > 100 then
            raiseErr (Jpeg.InvalidQuantTable, NONE, "JPEG quality must be in 1..100")
          else ()
        val rstInt = #restartInterval options
        val () =
          if rstInt < 0 orelse rstInt > 65535 then
            raiseErr (Jpeg.InvalidRestartMarker, NONE, "restartInterval must be in 0..65535")
          else ()
        val () =
          if width <= 0 orelse height <= 0 orelse width > 65535 orelse height > 65535 then
            raiseErr (Jpeg.LimitExceeded, NONE, "JPEG dimensions must be in 1..65535")
          else ()
        val (lumaQ, chromaQ) =
          case #customQuantTables options of
            NONE => (JpegDct.scaleQuantTable (JpegDct.stdLumaQuant, q),
                     JpegDct.scaleQuantTable (JpegDct.stdChromaQuant, q))
          | SOME {luma, chroma} =>
              if Vector.length luma <> 64 orelse Vector.length chroma <> 64 then
                raiseErr (Jpeg.InvalidQuantTable, NONE, "custom quantization table must have 64 entries")
              else if Vector.exists (fn x => x < 1 orelse x > 255) luma
                      orelse Vector.exists (fn x => x < 1 orelse x > 255) chroma then
                raiseErr (Jpeg.InvalidQuantTable, NONE, "custom quantization entries must be in 1..255")
              else (luma, chroma)
        val meta = #metadata options
        val () =
          case #jfif meta of
            NONE => ()
          | SOME j =>
              if #versionMajor j < 0 orelse #versionMajor j > 255
                 orelse #versionMinor j < 0 orelse #versionMinor j > 255
                 orelse #units j < 0 orelse #units j > 2
                 orelse #xDensity j < 0 orelse #xDensity j > 65535
                 orelse #yDensity j < 0 orelse #yDensity j > 65535 then
                raiseErr (Jpeg.InvalidMarker, NONE, "JFIF metadata fields out of range")
              else ()
        val () =
          case #adobe meta of
            NONE => ()
          | SOME a =>
              if #version a < 0 orelse #version a > 65535
                 orelse #flags0 a < 0 orelse #flags0 a > 65535
                 orelse #flags1 a < 0 orelse #flags1 a > 65535
                 orelse #transform a < 0 orelse #transform a > 2 then
                raiseErr (Jpeg.InvalidMarker, NONE, "Adobe APP14 metadata fields out of range")
              else ()
        val sub = #subsampling options
        val autoIcc =
          case #icc meta of
            SOME p => SOME p
          | NONE =>
              (case colorSpace of
                 Image.IccProfile {profile, ...} => SOME profile
               | Image.DisplayP3 => SOME (Icc.displayP3Profile ())
               | Image.AdobeRgb1998 => SOME (Icc.adobeRgb1998Profile ())
               | _ => NONE)
        val (grayCs, grayIcc) =
          case colorSpace of
            Image.IccProfile {profile, intent} =>
              if Icc.dataSpace profile = Icc.Gray then
                (Image.IccProfile {profile = profile, intent = intent},
                 case #icc meta of SOME p => SOME p | NONE => SOME profile)
              else (Image.SGray, #icc meta)
          | _ => (Image.SGray, #icc meta)
        val cmykMode =
          case #adobe meta of
            SOME a => if #transform a = 0 then JpegSample.ColorAdobeCmyk else JpegSample.ColorAdobeYcck
          | NONE => JpegSample.ColorAdobeYcck
        val (normLayout, normColorSpace, colorMode, effIcc) =
          case layout of
            Image.Gray8 => (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
          | Image.Gray16 => (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
          | Image.GrayAlpha8 => (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
          | Image.GrayAlpha16 => (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
          | Image.Cmyk8 =>
              if sub = Jpeg.Grayscale then (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
              else (Image.Cmyk8, colorSpace, cmykMode, autoIcc)
          | Image.Cmyk16 =>
              if sub = Jpeg.Grayscale then (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
              else (Image.Cmyk8, colorSpace, cmykMode, autoIcc)
          | _ =>
              if sub = Jpeg.Grayscale then (Image.Gray8, grayCs, JpegSample.ColorGray, grayIcc)
              else
                let
                  val keepCs =
                    case colorSpace of
                      Image.SRgb => Image.SRgb
                    | Image.DisplayP3 => Image.DisplayP3
                    | Image.AdobeRgb1998 => Image.AdobeRgb1998
                    | Image.IccProfile {profile, intent} =>
                        if Icc.dataSpace profile = Icc.Rgb then Image.IccProfile {profile = profile, intent = intent}
                        else Image.SRgb
                    | _ => Image.SRgb
                in
                  (Image.Rgb8, keepCs, JpegSample.ColorYCbCr, autoIcc)
                end
        val (hy0, vy0) =
          case sub of
            Jpeg.Sub444 => (1, 1)
          | Jpeg.Sub422 => (2, 1)
          | Jpeg.Sub420 => (2, 2)
          | Jpeg.Sub440 => (1, 2)
          | Jpeg.Grayscale => (1, 1)
        val (frameComps, maxH, maxV, quantList, dcTblIds, acTblIds) =
          case colorMode of
            JpegSample.ColorGray =>
              (Vector.fromList [{id = 1, h = 1, v = 1, tq = 0}],
               1, 1, [(0, lumaQ)], Vector.fromList [0], Vector.fromList [0])
          | JpegSample.ColorYCbCr =>
              (Vector.fromList [
                 {id = 1, h = hy0, v = vy0, tq = 0},
                 {id = 2, h = 1, v = 1, tq = 1},
                 {id = 3, h = 1, v = 1, tq = 1}
               ],
               hy0, vy0, [(0, lumaQ), (1, chromaQ)],
               Vector.fromList [0, 1, 1], Vector.fromList [0, 1, 1])
          | JpegSample.ColorAdobeYcck =>
              (Vector.fromList [
                 {id = 1, h = hy0, v = vy0, tq = 0},
                 {id = 2, h = 1, v = 1, tq = 1},
                 {id = 3, h = 1, v = 1, tq = 1},
                 {id = 4, h = hy0, v = vy0, tq = 0}
               ],
               hy0, vy0, [(0, lumaQ), (1, chromaQ)],
               Vector.fromList [0, 1, 1, 0], Vector.fromList [0, 1, 1, 0])
          | JpegSample.ColorAdobeCmyk =>
              (Vector.fromList [
                 {id = 1, h = 1, v = 1, tq = 0},
                 {id = 2, h = 1, v = 1, tq = 0},
                 {id = 3, h = 1, v = 1, tq = 0},
                 {id = 4, h = 1, v = 1, tq = 0}
               ],
               1, 1, [(0, lumaQ)],
               Vector.fromList [0, 0, 0, 0], Vector.fromList [0, 0, 0, 0])
          | _ => raiseErr (Jpeg.UnsupportedImageLayout, NONE, "unsupported JPEG encode color mode")
        val nComp = Vector.length frameComps
        val hdrBuf = JpegBits.bufNew 4096
        val () = (JpegBits.bufPush8 (hdrBuf, 0xFF); JpegBits.bufPush8 (hdrBuf, 0xD8))
        (* APP0/APP14 *)
        val () =
          case colorMode of
            JpegSample.ColorAdobeYcck =>
              let
                val (ver, f0, f1) =
                  case #adobe meta of
                    SOME a => (#version a, #flags0 a, #flags1 a)
                  | NONE => (100, 0, 0)
                val b = JpegBits.bufNew 12
              in
                JpegBits.bufPushString (b, "Adobe");
                JpegBits.bufPush16 (b, ver); JpegBits.bufPush16 (b, f0); JpegBits.bufPush16 (b, f1);
                JpegBits.bufPush8 (b, 2);
                JpegBits.bufMarker (hdrBuf, 0xEE, JpegBits.bufToVector b)
              end
          | JpegSample.ColorAdobeCmyk =>
              let
                val (ver, f0, f1) =
                  case #adobe meta of
                    SOME a => (#version a, #flags0 a, #flags1 a)
                  | NONE => (100, 0, 0)
                val b = JpegBits.bufNew 12
              in
                JpegBits.bufPushString (b, "Adobe");
                JpegBits.bufPush16 (b, ver); JpegBits.bufPush16 (b, f0); JpegBits.bufPush16 (b, f1);
                JpegBits.bufPush8 (b, 0);
                JpegBits.bufMarker (hdrBuf, 0xEE, JpegBits.bufToVector b)
              end
          | _ =>
              let
                val j = Option.getOpt (#jfif meta,
                  {versionMajor = 1, versionMinor = 2, units = 0, xDensity = 1, yDensity = 1})
                val b = JpegBits.bufNew 14
              in
                JpegBits.bufPushString (b, "JFIF\000");
                JpegBits.bufPush8 (b, #versionMajor j);
                JpegBits.bufPush8 (b, #versionMinor j);
                JpegBits.bufPush8 (b, #units j);
                JpegBits.bufPush16 (b, #xDensity j);
                JpegBits.bufPush16 (b, #yDensity j);
                JpegBits.bufPush8 (b, 0); JpegBits.bufPush8 (b, 0);
                JpegBits.bufMarker (hdrBuf, 0xE0, JpegBits.bufToVector b);
                case #adobe meta of
                  SOME a =>
                    let val ab = JpegBits.bufNew 12
                    in
                      JpegBits.bufPushString (ab, "Adobe");
                      JpegBits.bufPush16 (ab, #version a);
                      JpegBits.bufPush16 (ab, #flags0 a);
                      JpegBits.bufPush16 (ab, #flags1 a);
                      JpegBits.bufPush8 (ab, #transform a);
                      JpegBits.bufMarker (hdrBuf, 0xEE, JpegBits.bufToVector ab)
                    end
                | NONE => ()
              end
        val () =
          case #exif meta of
            NONE => ()
          | SOME ex => JpegBits.bufMarker (hdrBuf, 0xE1, Exif.toApp1Bytes (Exif.byteOrder ex) ex)
        val () =
          case effIcc of
            NONE => ()
          | SOME p => emitIccApp2Markers (hdrBuf, p)
        val () = List.app (fn c =>
          let val b = JpegBits.bufNew (String.size c)
          in JpegBits.bufPushString (b, c); JpegBits.bufMarker (hdrBuf, 0xFE, JpegBits.bufToVector b) end)
          (#comments meta)
        val () = List.app (fn {marker, data} =>
          if marker < 0xE0 orelse marker > 0xEF then
            raiseErr (Jpeg.InvalidMarker, NONE, "rawAppMarkers marker must be in 0xE0..0xEF")
          else JpegBits.bufMarker (hdrBuf, marker, data)) (#rawAppMarkers meta)
        val () = JpegBits.bufMarker (hdrBuf, 0xDB, JpegDct.encodeDqtPayload quantList)
        val () =
          let
            val b = JpegBits.bufNew (6 + 3 * nComp)
            val () = JpegBits.bufPush8 (b, 8)
            val () = JpegBits.bufPush16 (b, height)
            val () = JpegBits.bufPush16 (b, width)
            val () = JpegBits.bufPush8 (b, nComp)
            val () = Vector.app (fn fc => (
              JpegBits.bufPush8 (b, #id fc);
              JpegBits.bufPush8 (b, (#h fc) * 16 + (#v fc));
              JpegBits.bufPush8 (b, #tq fc)
            )) frameComps
          in
            JpegBits.bufMarker (hdrBuf, 0xC0, JpegBits.bufToVector b)
          end
        val () =
          if rstInt > 0 then
            let val b = JpegBits.bufNew 2
            in
              JpegBits.bufPush16 (b, rstInt);
              JpegBits.bufMarker (hdrBuf, 0xDD, JpegBits.bufToVector b)
            end
          else ()
        val hasChromaTbl = Vector.exists (fn id => id = 1) dcTblIds
        val dhtEntries =
          if hasChromaTbl then
            [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc),
             (0, 1, JpegHuff.stdDcChromaEnc), (1, 1, JpegHuff.stdAcChromaEnc)]
          else
            [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc)]
        val () = JpegBits.bufMarker (hdrBuf, 0xC4, JpegHuff.encodeDhtPayload dhtEntries)
        val () =
          let
            val b = JpegBits.bufNew (4 + 2 * nComp)
            val () = JpegBits.bufPush8 (b, nComp)
            val () = Vector.appi (fn (ci, fc) => (
              JpegBits.bufPush8 (b, #id fc);
              JpegBits.bufPush8 (b, Vector.sub (dcTblIds, ci) * 16 + Vector.sub (acTblIds, ci))
            )) frameComps
            val () = (JpegBits.bufPush8 (b, 0); JpegBits.bufPush8 (b, 63); JpegBits.bufPush8 (b, 0))
          in
            JpegBits.bufMarker (hdrBuf, 0xDA, JpegBits.bufToVector b)
          end
        val outBuf = JpegBits.bufNew 65536
        val bw = JpegBits.bwNew outBuf
        val mcuH = 8 * maxV
        val rowBytes = width * Image.bytesPerPixel normLayout
        val mcuRowBuf = Word8Array.array (mcuH * rowBytes, 0w0)
        val sink = ByteSink.toFile path
        val () =
          ByteSink.writeBytes (sink, JpegBits.bufToVector hdrBuf)
          handle e => (ByteSink.close sink handle _ => (); raise e)
      in
        {
          sink = sink,
          closed = ref false,
          width = width,
          height = height,
          normLayout = normLayout,
          normColorSpace = normColorSpace,
          colorMode = colorMode,
          frameComps = frameComps,
          maxH = maxH,
          maxV = maxV,
          mcuH = mcuH,
          mcuCols = (width + 8 * maxH - 1) div (8 * maxH),
          lumaQ = lumaQ,
          chromaQ = chromaQ,
          dcTblIds = dcTblIds,
          acTblIds = acTblIds,
          dcEncs = Vector.fromList [JpegHuff.stdDcLumaEnc, JpegHuff.stdDcChromaEnc],
          acEncs = Vector.fromList [JpegHuff.stdAcLumaEnc, JpegHuff.stdAcChromaEnc],
          dcPreds = Vector.tabulate (nComp, fn _ => ref 0),
          useFloat = (#dct options = Jpeg.FloatReference),
          restartInterval = rstInt,
          mcuCount = ref 0,
          rstIdx = ref 0,
          outBuf = outBuf,
          bw = bw,
          rowBytes = rowBytes,
          mcuRowBuf = mcuRowBuf,
          queuedRows = ref 0,
          rowsWritten = ref 0,
          coeffs = Array.array (64, 0),
          wsInt = Array.array (64, 0),
          wsReal = Array.array (64, 0.0)
        }
      end)

  fun flushMcuRow (w : writer, stripH : int, stripBytes : Word8Vector.vector) : unit =
    let
      val stripImg = Image.fromBytes {
        width = #width w,
        height = stripH,
        layout = #normLayout w,
        colorSpace = #normColorSpace w,
        alpha = Image.Opaque,
        bytes = stripBytes
      }
      val fullPlanes = JpegSample.extractFullPlanes (stripImg, #colorMode w)
      val nComp = Vector.length (#frameComps w)
      val maxH = #maxH w
      val maxV = #maxV w
      val mcuCols = #mcuCols w
      val dsPlanesAndStrides = Vector.tabulate (nComp, fn ci =>
        let
          val fc = Vector.sub (#frameComps w, ci)
          val hi = #h fc
          val vi = #v fc
          val (dsP, dsS) = JpegSample.downsamplePlane (
            Vector.sub (fullPlanes, ci), #width w, stripH, hi, vi, maxH, maxV, mcuCols, 1)
        in
          (dsP, dsS)
        end)
      val rstInt = #restartInterval w
      fun checkRestart () =
        if rstInt > 0 andalso !(#mcuCount w) > 0 andalso (!(#mcuCount w) mod rstInt = 0) then (
          Vector.app (fn r => r := 0) (#dcPreds w);
          JpegBits.bwEmitRestart (#bw w, !(#rstIdx w));
          #rstIdx w := !(#rstIdx w) + 1
        ) else ()
      fun mcuCol mx =
        if mx >= mcuCols then ()
        else (
          checkRestart ();
          let
            fun compLoop ci =
              if ci >= nComp then ()
              else
                let
                  val fc = Vector.sub (#frameComps w, ci)
                  val hi = #h fc
                  val vi = #v fc
                  val qTbl = if #tq fc = 0 then #lumaQ w else #chromaQ w
                  val (dsPlane, dsStride) = Vector.sub (dsPlanesAndStrides, ci)
                  val pred = Vector.sub (#dcPreds w, ci)
                  val dcEnc = Vector.sub (#dcEncs w, Vector.sub (#dcTblIds w, ci))
                  val acEnc = Vector.sub (#acEncs w, Vector.sub (#acTblIds w, ci))
                  fun bvLoop bv =
                    if bv >= vi then ()
                    else
                      let
                        fun bhLoop bh =
                          if bh >= hi then ()
                          else
                            let
                              val sOff = (bv * 8) * dsStride + (mx * hi + bh) * 8
                              val () =
                                if #useFloat w then
                                  JpegDct.fdctQuantFloat (dsPlane, sOff, dsStride, qTbl, #coeffs w, 0, #wsReal w)
                                else
                                  JpegDct.fdctQuantLlm (dsPlane, sOff, dsStride, qTbl, #coeffs w, 0, #wsInt w)
                            in
                              JpegProg.encodeSeqBlock (#coeffs w, 0, pred, dcEnc, acEnc, #bw w);
                              bhLoop (bh + 1)
                            end
                      in
                        bhLoop 0;
                        bvLoop (bv + 1)
                      end
                in
                  bvLoop 0;
                  compLoop (ci + 1)
                end
          in
            compLoop 0;
            #mcuCount w := !(#mcuCount w) + 1;
            mcuCol (mx + 1)
          end
        )
    in
      mcuCol 0;
      if ByteBuf.length (#outBuf w) >= 65536 then (
        ByteSink.writeBytes (#sink w, ByteBuf.toVector (#outBuf w));
        ByteBuf.clear (#outBuf w)
      ) else ()
    end

  fun writeRows (w : writer, strip : Image.t) : unit =
    wrapInternal (fn () =>
      let
        val () =
          if !(#closed w) then
            raiseErr (Jpeg.TruncatedData, NONE, "JpegStream writer is closed")
          else ()
        val sw = Image.width strip
        val sh = Image.height strip
        val () =
          if sw <> #width w then
            raiseErr (Jpeg.InvalidFrame, NONE,
                      "strip width " ^ Int.toString sw ^ " does not match JPEG width "
                      ^ Int.toString (#width w))
          else if sh > #height w - !(#rowsWritten w) then
            raiseErr (Jpeg.InvalidFrame, NONE,
                      "strip exceeds declared JPEG height " ^ Int.toString (#height w))
          else ()
        val sameCs =
          case (Image.colorSpace strip, #normColorSpace w) of
            (Image.SRgb, Image.SRgb) => true
          | (Image.SGray, Image.SGray) => true
          | (Image.DisplayP3, Image.DisplayP3) => true
          | (Image.AdobeRgb1998, Image.AdobeRgb1998) => true
          | (Image.DeviceCmyk, Image.DeviceCmyk) => true
          | (Image.IccProfile a, Image.IccProfile b) =>
              Icc.toBytes (#profile a) = Icc.toBytes (#profile b)
          | _ => false
        val strip' =
          if Image.layout strip = #normLayout w andalso sameCs
          then strip
          else
            ImageConvert.convert {
              layout = #normLayout w,
              colorSpace = #normColorSpace w
            } strip
        val bytes = Image.toCompactBytes strip'
        val rb = #rowBytes w
        val mcuH = #mcuH w
        val buf = #mcuRowBuf w
        val qRef = #queuedRows w
        fun process srcRow =
          if srcRow >= sh then ()
          else
            let
              val curQ = !qRef
              val need = mcuH - curQ
              val take = Int.min (need, sh - srcRow)
            in
              if curQ = 0 andalso take = mcuH then
                flushMcuRow (w, mcuH, JpegBits.sliceBytes (bytes, srcRow * rb, mcuH * rb))
              else (
                Word8ArraySlice.copyVec {
                  src = Word8VectorSlice.slice (bytes, srcRow * rb, SOME (take * rb)),
                  dst = buf,
                  di = curQ * rb
                };
                if curQ + take = mcuH then (
                  qRef := 0;
                  flushMcuRow (w, mcuH, Word8Array.vector buf)
                ) else
                  qRef := curQ + take
              );
              process (srcRow + take)
            end
      in
        process 0;
        #rowsWritten w := !(#rowsWritten w) + sh
      end)

  fun rowsWritten (w : writer) : int = !(#rowsWritten w)

  fun closeWriter (w : writer) : unit =
    if !(#closed w) then ()
    else
      (#closed w := true;
       (wrapInternal (fn () =>
          let
            val () =
              if !(#rowsWritten w) <> #height w then
                raiseErr (Jpeg.TruncatedData, NONE,
                          "JpegStream writer closed after " ^ Int.toString (!(#rowsWritten w))
                          ^ " of " ^ Int.toString (#height w) ^ " rows")
              else ()
            val q = !(#queuedRows w)
            val () =
              if q > 0 then
                let
                  val sliceVec = Word8ArraySlice.vector (
                    Word8ArraySlice.slice (#mcuRowBuf w, 0, SOME (q * #rowBytes w)))
                in
                  #queuedRows w := 0;
                  flushMcuRow (w, q, sliceVec)
                end
              else ()
            val () = JpegBits.bwFlush (#bw w)
            val () = (JpegBits.bufPush8 (#outBuf w, 0xFF); JpegBits.bufPush8 (#outBuf w, 0xD9))
            val () = ByteSink.writeBytes (#sink w, ByteBuf.toVector (#outBuf w))
          in
            ByteSink.close (#sink w)
          end))
        handle e => (ByteSink.close (#sink w) handle _ => (); raise e))
end
