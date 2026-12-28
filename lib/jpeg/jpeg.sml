(* ITU-T T.81, JFIF 1.02, Exif APP1, multi-chunk ICC APP2, and Adobe APP14
   JPEG codec (docs/plans/lib/image.md, M7-M8). *)

(* Implements: JPEG *)
structure Jpeg :> JPEG =
struct
  datatype mode = Baseline | ExtendedSequential | Progressive | Lossless
  datatype subsampling = Sub444 | Sub422 | Sub420 | Sub440 | Grayscale
  datatype upsampling = FancyTriangle | BoxNearest
  datatype dct_method = FastIntLlm | FloatReference

  type jfif = {
    versionMajor : int,
    versionMinor : int,
    units : int,
    xDensity : int,
    yDensity : int
  }

  type adobe = {
    version : int,
    flags0 : int,
    flags1 : int,
    transform : int
  }

  type raw_app_marker = {
    marker : int,
    data : Word8Vector.vector
  }

  type metadata = {
    jfif : jfif option,
    exif : Exif.t option,
    icc : Icc.profile option,
    adobe : adobe option,
    comments : string list,
    rawAppMarkers : raw_app_marker list
  }

  type header_info = {
    width : int,
    height : int,
    precision : int,
    components : int,
    mode : mode,
    subsampling : subsampling option,
    metadata : metadata
  }

  type document = {
    image : Image.t,
    info : header_info
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxMetadataBytes : int,
    maxScans : int
  }

  type decode_options = {
    limits : limits,
    upsampling : upsampling,
    dct : dct_method,
    applyExifOrientation : bool
  }

  type encode_options = {
    quality : int,
    subsampling : subsampling,
    progressive : bool,
    optimizeHuffman : bool,
    restartInterval : int,
    dct : dct_method,
    customQuantTables : {luma : int vector, chroma : int vector} option,
    metadata : metadata
  }

  datatype error_code =
      InvalidMarker
    | InvalidFrame
    | InvalidScan
    | InvalidHuffmanTable
    | InvalidQuantTable
    | InvalidRestartMarker
    | UnsupportedArithmeticCoding
    | UnsupportedHierarchicalMode
    | UnsupportedPrecision
    | UnsupportedImageLayout
    | LimitExceeded
    | TruncatedData

  exception JpegError of {code : error_code, offset : int option, message : string}

  fun mapErr (k : JpegBits.err_kind) : error_code =
    case k of
      JpegBits.EInvalidMarker => InvalidMarker
    | JpegBits.EInvalidFrame => InvalidFrame
    | JpegBits.EInvalidScan => InvalidScan
    | JpegBits.EInvalidHuffmanTable => InvalidHuffmanTable
    | JpegBits.EInvalidQuantTable => InvalidQuantTable
    | JpegBits.EInvalidRestartMarker => InvalidRestartMarker
    | JpegBits.EUnsupportedArithmeticCoding => UnsupportedArithmeticCoding
    | JpegBits.EUnsupportedHierarchicalMode => UnsupportedHierarchicalMode
    | JpegBits.EUnsupportedPrecision => UnsupportedPrecision
    | JpegBits.EUnsupportedImageLayout => UnsupportedImageLayout
    | JpegBits.ELimitExceeded => LimitExceeded
    | JpegBits.ETruncatedData => TruncatedData

  fun raiseErr (code : error_code, off : int option, msg : string) : 'a =
    raise JpegError {code = code, offset = off, message = msg}

  fun wrapInternal (f : unit -> 'a) : 'a =
    f () handle JpegBits.InternalError (k, off, msg) => raiseErr (mapErr k, off, msg)

  (* ---- Defaults ---- *)

  val defaultLimits : limits = {
    maxWidth = 32768,
    maxHeight = 32768,
    maxPixels = 67108864,
    maxMetadataBytes = 16777216,
    maxScans = 64
  }

  val defaultMetadata : metadata = {
    jfif = NONE,
    exif = NONE,
    icc = NONE,
    adobe = NONE,
    comments = [],
    rawAppMarkers = []
  }

  val defaultDecodeOptions : decode_options = {
    limits = defaultLimits,
    upsampling = FancyTriangle,
    dct = FastIntLlm,
    applyExifOrientation = false
  }

  val defaultEncodeOptions : encode_options = {
    quality = 85,
    subsampling = Sub420,
    progressive = false,
    optimizeHuffman = true,
    restartInterval = 0,
    dct = FastIntLlm,
    customQuantTables = NONE,
    metadata = defaultMetadata
  }

  (* ---- Frame & subsampling classification ---- *)

  type frame_state = {
    mode : mode,
    precision : int,
    width : int,
    height : int ref,
    comps : JpegProg.frame_comp vector,
    maxH : int,
    maxV : int
  }

  fun classifySubsampling (comps : JpegProg.frame_comp vector) : subsampling option =
    let
      val n = Vector.length comps
      fun hv i = let val c = Vector.sub (comps, i) in (#h c, #v c) end
    in
      case n of
        1 => SOME Grayscale
      | 3 =>
          (case (hv 0, hv 1, hv 2) of
             ((h0, v0), (h1, v1), (h2, v2)) =>
               if h0 = h1 andalso h1 = h2 andalso v0 = v1 andalso v1 = v2 then SOME Sub444
               else if h0 = 2 * h1 andalso h1 = h2 andalso v0 = v1 andalso v1 = v2 then SOME Sub422
               else if h0 = 2 * h1 andalso h1 = h2 andalso v0 = 2 * v1 andalso v1 = v2 then SOME Sub420
               else if h0 = h1 andalso h1 = h2 andalso v0 = 2 * v1 andalso v1 = v2 then SOME Sub440
               else NONE)
      | 4 =>
          (case (hv 0, hv 1, hv 2, hv 3) of
             ((h0, v0), (h1, v1), (h2, v2), (h3, v3)) =>
               if h0 = h1 andalso h1 = h2 andalso h2 = h3 andalso v0 = v1 andalso v1 = v2 andalso v2 = v3 then SOME Sub444
               else if h0 = 2 * h1 andalso h1 = h2 andalso h3 = h0 andalso v0 = v1 andalso v1 = v2 andalso v3 = v0 then SOME Sub422
               else if h0 = 2 * h1 andalso h1 = h2 andalso h3 = h0 andalso v0 = 2 * v1 andalso v1 = v2 andalso v3 = v0 then SOME Sub420
               else if h0 = h1 andalso h1 = h2 andalso h3 = h0 andalso v0 = 2 * v1 andalso v1 = v2 andalso v3 = v0 then SOME Sub440
               else NONE)
      | _ => NONE
    end

  (* ---- Multi-chunk ICC APP2 reassembly ---- *)

  type icc_chunk = {seq : int, total : int, data : Word8Vector.vector}

  fun reassembleIcc (chunks : icc_chunk list) : Icc.profile option =
    case chunks of
      [] => NONE
    | first :: _ =>
        let
          val total = #total first
          val validTotal = total >= 1 andalso total <= 255
        in
          if not validTotal then NONE
          else
            let
              val slots : Word8Vector.vector option array = Array.array (total, NONE)
              val consistent = ref true
              val () = List.app (fn ch =>
                if #total ch <> total orelse #seq ch < 1 orelse #seq ch > total then
                  consistent := false
                else if Option.isSome (Array.sub (slots, #seq ch - 1)) then
                  consistent := false
                else
                  Array.update (slots, #seq ch - 1, SOME (#data ch))) chunks
            in
              if not (!consistent) then NONE
              else
                let
                  fun collect (i, acc) =
                    if i >= total then SOME (Word8Vector.concat (List.rev acc))
                    else
                      case Array.sub (slots, i) of
                        SOME v => collect (i + 1, v :: acc)
                      | NONE => NONE
                in
                  case collect (0, []) of
                    NONE => NONE
                  | SOME raw => (SOME (Icc.parse raw) handle Icc.IccError _ => NONE)
                end
            end
        end

  (* ---- Marker reader helpers ---- *)

  fun readNextMarker (v : Word8Vector.vector, startPos : int) : int * int * int =
    let
      val len = Word8Vector.length v
      val () =
        if startPos >= len then
          raiseErr (TruncatedData, SOME startPos, "unexpected end of JPEG stream expecting marker")
        else if JpegBits.u8 (v, startPos) <> 0xFF then
          raiseErr (InvalidMarker, SOME startPos,
                    "expected 0xFF marker prefix at offset " ^ Int.toString startPos)
        else ()
      fun skipFF p =
        if p >= len then
          raiseErr (TruncatedData, SOME p, "truncated JPEG marker after 0xFF fill bytes")
        else
          let val b = JpegBits.u8 (v, p)
          in
            if b = 0xFF then skipFF (p + 1)
            else if b = 0x00 then
              raiseErr (InvalidMarker, SOME p, "illegal stuffed 0xFF 0x00 outside entropy data")
            else (startPos, b, p + 1)
          end
    in
      skipFF (startPos + 1)
    end

  fun readSegment (v : Word8Vector.vector, pos : int, markerOff : int) : int * int * int =
    let
      val len = Word8Vector.length v
      val () =
        if pos + 2 > len then
          raiseErr (TruncatedData, SOME markerOff, "truncated JPEG marker segment length")
        else ()
      val segLen = JpegBits.u16 (v, pos)
      val () =
        if segLen < 2 then
          raiseErr (InvalidMarker, SOME markerOff, "JPEG marker segment length < 2")
        else if pos + segLen > len then
          raiseErr (TruncatedData, SOME markerOff, "truncated JPEG marker segment payload")
        else ()
    in
      (pos + 2, segLen - 2, pos + segLen)
    end

  fun checkUnsupportedMarker (m : int, off : int) : unit =
    if m = 0xC9 orelse m = 0xCA orelse m = 0xCB orelse m = 0xCC then
      raiseErr (UnsupportedArithmeticCoding, SOME off,
                "arithmetic coding marker 0xFF" ^ Int.fmt StringCvt.HEX m ^ " is unsupported")
    else if (m >= 0xC5 andalso m <= 0xC7) orelse (m >= 0xCD andalso m <= 0xCF)
            orelse m = 0xDE orelse m = 0xDF then
      raiseErr (UnsupportedHierarchicalMode, SOME off,
                "hierarchical/differential marker 0xFF" ^ Int.fmt StringCvt.HEX m ^ " is unsupported")
    else ()

  fun parseSof (m : int, v : Word8Vector.vector, payOff : int, payLen : int,
                markerOff : int, enforceLimits : limits option) : frame_state =
    let
      val mode =
        case m of
          0xC0 => Baseline
        | 0xC1 => ExtendedSequential
        | 0xC2 => Progressive
        | 0xC3 => Lossless
        | _ => raiseErr (InvalidFrame, SOME markerOff, "unexpected SOF marker")
      val () =
        if payLen < 6 then
          raiseErr (InvalidFrame, SOME markerOff, "SOF segment too short")
        else ()
      val precision = JpegBits.u8 (v, payOff)
      val height = JpegBits.u16 (v, payOff + 1)
      val width = JpegBits.u16 (v, payOff + 3)
      val nComp = JpegBits.u8 (v, payOff + 5)
      val () =
        if payLen <> 6 + 3 * nComp then
          raiseErr (InvalidFrame, SOME markerOff, "SOF length does not match component count")
        else if width = 0 then
          raiseErr (InvalidFrame, SOME markerOff, "SOF image width must be positive")
        else if nComp = 0 then
          raiseErr (InvalidFrame, SOME markerOff, "SOF component count must be positive")
        else if nComp > 4 then
          raiseErr (UnsupportedImageLayout, SOME markerOff,
                    "JPEG frames with more than 4 components are unsupported")
        else ()
      val () =
        case mode of
          Baseline =>
            if precision <> 8 then
              raiseErr (UnsupportedPrecision, SOME markerOff,
                        "SOF0 Baseline requires 8-bit precision, got " ^ Int.toString precision)
            else ()
        | ExtendedSequential =>
            if precision <> 8 andalso precision <> 12 then
              raiseErr (UnsupportedPrecision, SOME markerOff,
                        "SOF1 Extended Sequential requires 8- or 12-bit precision, got "
                        ^ Int.toString precision)
            else ()
        | Progressive =>
            if precision <> 8 andalso precision <> 12 then
              raiseErr (UnsupportedPrecision, SOME markerOff,
                        "SOF2 Progressive requires 8- or 12-bit precision, got "
                        ^ Int.toString precision)
            else ()
        | Lossless =>
            if precision < 2 orelse precision > 16 then
              raiseErr (UnsupportedPrecision, SOME markerOff,
                        "SOF3 Lossless requires 2..16-bit precision, got "
                        ^ Int.toString precision)
            else ()
      val () =
        if height = 0 andalso (mode = Progressive orelse mode = Lossless) then
          raiseErr (InvalidFrame, SOME markerOff,
                    "SOF height = 0 (DNL) is only supported for sequential DCT frames")
        else ()
      val () =
        case enforceLimits of
          NONE => ()
        | SOME lim => (
            if width > #maxWidth lim then
              raiseErr (LimitExceeded, SOME markerOff,
                        "image width " ^ Int.toString width ^ " exceeds maxWidth "
                        ^ Int.toString (#maxWidth lim))
            else ();
            if height > 0 then (
              if height > #maxHeight lim then
                raiseErr (LimitExceeded, SOME markerOff,
                          "image height " ^ Int.toString height ^ " exceeds maxHeight "
                          ^ Int.toString (#maxHeight lim))
              else ();
              if #maxPixels lim <= 0 orelse width > #maxPixels lim div height then
                raiseErr (LimitExceeded, SOME markerOff,
                          "image pixel count exceeds maxPixels limit")
              else ()
            ) else ()
          )

      val seenIds : int list ref = ref []
      val maxHRef = ref 1
      val maxVRef = ref 1

      val comps = Vector.tabulate (nComp, fn i =>
        let
          val base = payOff + 6 + 3 * i
          val id = JpegBits.u8 (v, base)
          val hv = JpegBits.u8 (v, base + 1)
          val h = hv div 16
          val vFac = hv mod 16
          val tq = JpegBits.u8 (v, base + 2)
        in
          if List.exists (fn prev => prev = id) (!seenIds) then
            raiseErr (InvalidFrame, SOME base, "duplicate component ID in SOF")
          else if h < 1 orelse h > 4 orelse vFac < 1 orelse vFac > 4 then
            raiseErr (InvalidFrame, SOME base, "invalid component sampling factors in SOF")
          else if mode = Lossless andalso tq <> 0 then
            raiseErr (InvalidFrame, SOME base, "SOF3 Lossless component Tq must be 0")
          else if tq > 3 then
            raiseErr (InvalidFrame, SOME base, "invalid quantization table selector in SOF")
          else (
            seenIds := id :: (!seenIds);
            if h > !maxHRef then maxHRef := h else ();
            if vFac > !maxVRef then maxVRef := vFac else ();
            {id = id, h = h, v = vFac, tq = tq}
          )
        end)
    in
      {
        mode = mode,
        precision = precision,
        width = width,
        height = ref height,
        comps = comps,
        maxH = !maxHRef,
        maxV = !maxVRef
      }
    end

  fun parseDqt (v : Word8Vector.vector, payOff : int, payLen : int,
                markerOff : int, quantTables : int vector option array) : unit =
    let
      val endOff = payOff + payLen
      fun loop off =
        if off = endOff then ()
        else if off > endOff then
          raiseErr (InvalidQuantTable, SOME markerOff, "DQT segment length mismatch")
        else
          let
            val pqTq = JpegBits.u8 (v, off)
            val pq = pqTq div 16
            val tq = pqTq mod 16
            val () =
              if (pq <> 0 andalso pq <> 1) orelse tq > 3 then
                raiseErr (InvalidQuantTable, SOME off, "invalid DQT precision or table selector")
              else ()
            val entryBytes = if pq = 0 then 64 else 128
            val () =
              if off + 1 + entryBytes > endOff then
                raiseErr (InvalidQuantTable, SOME off, "truncated DQT table payload")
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
                    raiseErr (InvalidQuantTable, SOME off, "quantization table entry must be positive")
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
      if payLen = 0 then
        raiseErr (InvalidQuantTable, SOME markerOff, "empty DQT segment")
      else loop payOff
    end

  fun parseDht (v : Word8Vector.vector, payOff : int, payLen : int,
                markerOff : int,
                dcTables : JpegHuff.dec_table option array,
                acTables : JpegHuff.dec_table option array) : unit =
    let
      val endOff = payOff + payLen
      fun loop off =
        if off = endOff then ()
        else if off > endOff then
          raiseErr (InvalidHuffmanTable, SOME markerOff, "DHT segment length mismatch")
        else if off + 17 > endOff then
          raiseErr (InvalidHuffmanTable, SOME off, "truncated DHT header")
        else
          let
            val tcTh = JpegBits.u8 (v, off)
            val tc = tcTh div 16
            val th = tcTh mod 16
            val () =
              if (tc <> 0 andalso tc <> 1) orelse th > 3 then
                raiseErr (InvalidHuffmanTable, SOME off, "invalid DHT class or table selector")
              else ()
            val bits = Vector.tabulate (16, fn i => JpegBits.u8 (v, off + 1 + i))
            val total = Vector.foldl (fn (c, acc) => acc + c) 0 bits
            val () =
              if total > 256 orelse off + 17 + total > endOff then
                raiseErr (InvalidHuffmanTable, SOME off, "invalid or truncated DHT HUFFVAL payload")
              else ()
            val huffval = Vector.tabulate (total, fn i => JpegBits.u8 (v, off + 17 + i))
            val tbl = JpegHuff.buildDec (bits, huffval, SOME off)
          in
            if tc = 0 then Array.update (dcTables, th, SOME tbl)
            else Array.update (acTables, th, SOME tbl);
            loop (off + 17 + total)
          end
    in
      if payLen = 0 then
        raiseErr (InvalidHuffmanTable, SOME markerOff, "empty DHT segment")
      else loop payOff
    end

  (* Mutable metadata accumulator shared by inspectHeader and decodeDocument. *)
  type meta_acc = {
    metaBytes : int ref,
    maxMetaBytes : int,
    metaSegs : int ref,
    jfif : jfif option ref,
    exif : Exif.t option ref,
    iccChunks : icc_chunk list ref,
    adobe : adobe option ref,
    commentsRev : string list ref,
    rawAppsRev : raw_app_marker list ref
  }

  fun newMetaAcc (maxMetaBytes : int) : meta_acc = {
    metaBytes = ref 0,
    maxMetaBytes = maxMetaBytes,
    metaSegs = ref 0,
    jfif = ref NONE,
    exif = ref NONE,
    iccChunks = ref [],
    adobe = ref NONE,
    commentsRev = ref [],
    rawAppsRev = ref []
  }

  val maxMetaSegments = 4096

  fun accountMeta (acc : meta_acc, payLen : int, off : int) : unit =
    let
      val segs = !(#metaSegs acc) + 1
      val () =
        if segs > maxMetaSegments then
          raiseErr (LimitExceeded, SOME off,
                    "JPEG metadata segment count exceeds limit (" ^ Int.toString maxMetaSegments ^ ")")
        else #metaSegs acc := segs
      val next = !(#metaBytes acc) + payLen
    in
      if next > #maxMetaBytes acc then
        raiseErr (LimitExceeded, SOME off,
                  "cumulative JPEG metadata bytes exceed maxMetadataBytes limit")
      else #metaBytes acc := next
    end

  fun parseAppOrCom (acc : meta_acc, m : int, v : Word8Vector.vector,
                     payOff : int, payLen : int, markerOff : int) : unit =
    let
      val () = accountMeta (acc, payLen, markerOff)
      fun pushRaw () =
        let val payload = JpegBits.sliceBytes (v, payOff, payLen)
        in #rawAppsRev acc := {marker = m, data = payload} :: !(#rawAppsRev acc) end
    in
      if m = 0xFE then
        #commentsRev acc := JpegBits.subString (v, payOff, payLen) :: !(#commentsRev acc)
      else if m = 0xE0 andalso payLen >= 14
              andalso JpegBits.hasPrefix (v, payOff, payLen, "JFIF\000") then
        (case !(#jfif acc) of
           NONE =>
             #jfif acc := SOME {
               versionMajor = JpegBits.u8 (v, payOff + 5),
               versionMinor = JpegBits.u8 (v, payOff + 6),
               units = JpegBits.u8 (v, payOff + 7),
               xDensity = JpegBits.u16 (v, payOff + 8),
               yDensity = JpegBits.u16 (v, payOff + 10)
             }
         | SOME _ => pushRaw ())
      else if m = 0xE1 andalso payLen >= 6
              andalso JpegBits.hasPrefix (v, payOff, payLen, "Exif\000\000") then
        let val payload = JpegBits.sliceBytes (v, payOff, payLen)
        in
          case !(#exif acc) of
            NONE =>
              ((#exif acc := SOME (Exif.parseApp1 payload))
               handle Exif.ExifError _ =>
                 #rawAppsRev acc := {marker = m, data = payload} :: !(#rawAppsRev acc))
          | SOME _ =>
              #rawAppsRev acc := {marker = m, data = payload} :: !(#rawAppsRev acc)
        end
      else if m = 0xE2 andalso payLen >= 14
              andalso JpegBits.hasPrefix (v, payOff, payLen, "ICC_PROFILE\000") then
        let
          val seqNo = JpegBits.u8 (v, payOff + 12)
          val total = JpegBits.u8 (v, payOff + 13)
        in
          if seqNo >= 1 andalso seqNo <= total then
            let val chunkData = JpegBits.sliceBytes (v, payOff + 14, payLen - 14)
            in #iccChunks acc := {seq = seqNo, total = total, data = chunkData} :: !(#iccChunks acc) end
          else pushRaw ()
        end
      else if m = 0xEE andalso payLen >= 12
              andalso JpegBits.hasPrefix (v, payOff, payLen, "Adobe") then
        #adobe acc := SOME {
          version = JpegBits.u16 (v, payOff + 5),
          flags0 = JpegBits.u16 (v, payOff + 7),
          flags1 = JpegBits.u16 (v, payOff + 9),
          transform = JpegBits.u8 (v, payOff + 11)
        }
      else
        pushRaw ()
    end

  fun finalizeMetadata (acc : meta_acc) : metadata = {
    jfif = !(#jfif acc),
    exif = !(#exif acc),
    icc = reassembleIcc (List.rev (!(#iccChunks acc))),
    adobe = !(#adobe acc),
    comments = List.rev (!(#commentsRev acc)),
    rawAppMarkers = List.rev (!(#rawAppsRev acc))
  }

  fun checkSoi (v : Word8Vector.vector) : unit =
    if Word8Vector.length v < 2 then
      raiseErr (TruncatedData, SOME 0, "input shorter than 2-byte JPEG SOI marker")
    else if JpegBits.u8 (v, 0) <> 0xFF orelse JpegBits.u8 (v, 1) <> 0xD8 then
      raiseErr (InvalidMarker, SOME 0, "missing JPEG SOI marker (0xFF 0xD8)")
    else ()

  (* ---- O(1) non-decoding header inspection ---- *)

  fun inspectHeader (v : Word8Vector.vector) : header_info =
    wrapInternal (fn () =>
      let
        val () = checkSoi v
        val metaAcc = newMetaAcc (#maxMetadataBytes defaultLimits)
        val frameRef : frame_state option ref = ref NONE
        val markerCount = ref 0

        fun loop pos =
          let
            val () = markerCount := !markerCount + 1
            val () =
              if !markerCount > 8192 then
                raiseErr (LimitExceeded, SOME pos, "JPEG header marker count exceeds limit")
              else ()
            val (mOff, m, nextPos) = readNextMarker (v, pos)
          in
            checkUnsupportedMarker (m, mOff);
            if m = 0xD9 then
              (* EOI *)
              ()
            else if m = 0xD8 then
              raiseErr (InvalidMarker, SOME mOff, "unexpected nested SOI marker")
            else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
              loop nextPos
            else if m = 0xDA then
              (* SOS: stop in O(1) without decoding entropy scan *)
              ()
            else
              let val (payOff, payLen, afterPos) = readSegment (v, nextPos, mOff)
              in
                if m = 0xC0 orelse m = 0xC1 orelse m = 0xC2 orelse m = 0xC3 then
                  (case !frameRef of
                     SOME _ => raiseErr (InvalidFrame, SOME mOff, "duplicate SOF marker")
                   | NONE => (
                       frameRef := SOME (parseSof (m, v, payOff, payLen, mOff, NONE));
                       loop afterPos
                     ))
                else if (m >= 0xE0 andalso m <= 0xEF) orelse m = 0xFE then (
                  parseAppOrCom (metaAcc, m, v, payOff, payLen, mOff);
                  loop afterPos
                ) else
                  loop afterPos
              end
          end

        val () = loop 2
      in
        case !frameRef of
          NONE => raiseErr (InvalidFrame, NONE, "JPEG stream contains no Start of Frame marker")
        | SOME f => {
            width = #width f,
            height = !(#height f),
            precision = #precision f,
            components = Vector.length (#comps f),
            mode = #mode f,
            subsampling = classifySubsampling (#comps f),
            metadata = finalizeMetadata metaAcc
          }
      end)

  (* ---- Full decoding (SOF0, SOF1 8/12-bit, SOF2 Progressive, SOF3 Lossless) ---- *)

  fun decodeDocument (opts : decode_options) (v : Word8Vector.vector) : document =
    wrapInternal (fn () =>
      let
        val lim = #limits opts
        val useFloat = (#dct opts = FloatReference)
        val fancy = (#upsampling opts = FancyTriangle)
        val () = checkSoi v

        val metaAcc = newMetaAcc (#maxMetadataBytes lim)
        val quantTables : int vector option array = Array.array (4, NONE)
        val dcTables : JpegHuff.dec_table option array = Array.array (4, NONE)
        val acTables : JpegHuff.dec_table option array = Array.array (4, NONE)
        val restartInterval = ref 0
        val scanCount = ref 0
        val markerCount = ref 0
        val maxMarkers = Int.max (8192, Int.max (0, #maxScans lim) * 4 + 4096)
        val frameRef : frame_state option ref = ref NONE

        (* Storage allocated lazily once SOF + first SOS are known *)
        val seqCompPlanesRef : (int array * int) option array option ref = ref NONE
        val progCoeffsRef : (int array vector * int vector) option ref = ref NONE
        val losslessPlanesRef : (int array vector * int vector) option ref = ref NONE

        fun getSeqPlaneSlots (f : frame_state) : (int array * int) option array =
          case !seqCompPlanesRef of
            SOME arr => arr
          | NONE =>
              let val arr = Array.array (Vector.length (#comps f), NONE)
              in seqCompPlanesRef := SOME arr; arr end

        fun allocSeqPlanes (f : frame_state, scanComps : JpegProg.scan_comp vector, isInterleaved : bool)
            : int array vector * int vector =
          let
            val w = #width f
            val h = !(#height f)
            val maxH = #maxH f
            val maxV = #maxV f
            val mcuCols = (w + 8 * maxH - 1) div (8 * maxH)
            val mcuRows = (h + 8 * maxV - 1) div (8 * maxV)
            val comps = #comps f
            val nComp = Vector.length comps
            val slots = getSeqPlaneSlots f
            val inScan = Array.array (nComp, false)
            val () = Vector.app (fn sc => Array.update (inScan, #compIdx sc, true)) scanComps

            fun ensureComp ci =
              let
                val fc = Vector.sub (comps, ci)
                val sw = mcuCols * (#h fc) * 8
                val sh = mcuRows * (#v fc) * 8
                val needSz = JpegSample.safeMulChecked (sw, sh, Array.maxLen,
                                                        "sequential JPEG plane exceeds maximum array length")
              in
                case Array.sub (slots, ci) of
                  SOME (p, s) =>
                    let
                      val curH = if s > 0 then Array.length p div s else 0
                    in
                      if Array.sub (inScan, ci) andalso (s < sw orelse (isInterleaved andalso curH < sh)
                                                         orelse (not isInterleaved andalso curH < ((h * (#v fc) + maxV - 1) div maxV + 7) div 8 * 8)) then
                        let val fresh = Array.array (needSz, 0)
                        in Array.update (slots, ci, SOME (fresh, sw)); (fresh, sw) end
                      else (p, s)
                    end
                | NONE =>
                    let val fresh = Array.array (needSz, 0)
                    in Array.update (slots, ci, SOME (fresh, sw)); (fresh, sw) end
              end

            val pairs = Vector.tabulate (nComp, ensureComp)
          in
            (Vector.map #1 pairs, Vector.map #2 pairs)
          end

        fun allocProgCoeffs (f : frame_state) : int array vector * int vector =
          case !progCoeffsRef of
            SOME p => p
          | NONE =>
              let
                val w = #width f
                val h = !(#height f)
                val maxH = #maxH f
                val maxV = #maxV f
                val mcuCols = (w + 8 * maxH - 1) div (8 * maxH)
                val mcuRows = (h + 8 * maxV - 1) div (8 * maxV)
                val comps = #comps f
                val nComp = Vector.length comps
                val bStrides = Vector.tabulate (nComp, fn ci =>
                  mcuCols * (#h (Vector.sub (comps, ci))))
                val coeffs = Vector.tabulate (nComp, fn ci =>
                  let
                    val fc = Vector.sub (comps, ci)
                    val bw = Vector.sub (bStrides, ci)
                    val bh = mcuRows * (#v fc)
                    val nBlks = JpegSample.safeMulChecked (bw, bh, Array.maxLen,
                                                           "progressive block count exceeds maximum array length")
                    val sz = JpegSample.safeMulChecked (nBlks, 64, Array.maxLen,
                                                        "progressive coefficient buffer exceeds maximum array length")
                  in
                    Array.array (sz, 0)
                  end)
                val res = (coeffs, bStrides)
              in
                progCoeffsRef := SOME res;
                res
              end

        fun allocLosslessPlanes (f : frame_state) : int array vector * int vector =
          case !losslessPlanesRef of
            SOME p => p
          | NONE =>
              let
                val w = #width f
                val h = !(#height f)
                val maxH = #maxH f
                val maxV = #maxV f
                val mcuCols = (w + maxH - 1) div maxH
                val mcuRows = (h + maxV - 1) div maxV
                val comps = #comps f
                val nComp = Vector.length comps
                val strides = Vector.tabulate (nComp, fn ci =>
                  mcuCols * (#h (Vector.sub (comps, ci))))
                val planes = Vector.tabulate (nComp, fn ci =>
                  let
                    val fc = Vector.sub (comps, ci)
                    val sw = Vector.sub (strides, ci)
                    val sh = mcuRows * (#v fc)
                    val sz = JpegSample.safeMulChecked (sw, sh, Array.maxLen,
                                                        "lossless JPEG plane exceeds maximum array length")
                  in
                    Array.array (sz, 0)
                  end)
                val res = (planes, strides)
              in
                losslessPlanesRef := SOME res;
                res
              end

        fun parseAndRunSos (f : frame_state, payOff : int, payLen : int,
                            afterPos : int, markerOff : int) : (int * int * int) option * int =
          let
            val () = scanCount := !scanCount + 1
            val () =
              if !scanCount > #maxScans lim then
                raiseErr (LimitExceeded, SOME markerOff,
                          "JPEG scan count exceeds maxScans limit ("
                          ^ Int.toString (#maxScans lim) ^ ")")
              else ()
            val () =
              if payLen < 1 then
                raiseErr (InvalidScan, SOME markerOff, "SOS segment too short")
              else ()
            val ns = JpegBits.u8 (v, payOff)
            val comps = #comps f
            val nComp = Vector.length comps
            val () =
              if ns < 1 orelse ns > nComp orelse payLen <> 4 + 2 * ns then
                raiseErr (InvalidScan, SOME markerOff, "SOS length or component count invalid")
              else ()

            val seenComps : int list ref = ref []
            val mcuBlocks = ref 0

            fun findCompIdx (cid : int) : int =
              let
                fun go i =
                  if i >= nComp then
                    raiseErr (InvalidScan, SOME markerOff,
                              "SOS references unknown component ID " ^ Int.toString cid)
                  else if #id (Vector.sub (comps, i)) = cid then i
                  else go (i + 1)
              in
                go 0
              end

            val scanComps = Vector.tabulate (ns, fn i =>
              let
                val cid = JpegBits.u8 (v, payOff + 1 + 2 * i)
                val tdTa = JpegBits.u8 (v, payOff + 2 + 2 * i)
                val td = tdTa div 16
                val ta = tdTa mod 16
                val ci = findCompIdx cid
                val fc = Vector.sub (comps, ci)
              in
                if List.exists (fn prev => prev = ci) (!seenComps) then
                  raiseErr (InvalidScan, SOME markerOff, "duplicate component in SOS")
                else if td > 3 orelse ta > 3 then
                  raiseErr (InvalidScan, SOME markerOff, "invalid Huffman table selector in SOS")
                else (
                  seenComps := ci :: (!seenComps);
                  mcuBlocks := !mcuBlocks + (#h fc) * (#v fc);
                  {compIdx = ci, td = td, ta = ta}
                )
              end)

            val () =
              if ns > 1 andalso (#mode f <> Lossless) andalso !mcuBlocks > 10 then
                raiseErr (InvalidScan, SOME markerOff,
                          "interleaved MCU contains more than 10 blocks ("
                          ^ Int.toString (!mcuBlocks) ^ ")")
              else ()

            val ss = JpegBits.u8 (v, payOff + 1 + 2 * ns)
            val se = JpegBits.u8 (v, payOff + 2 + 2 * ns)
            val ahAl = JpegBits.u8 (v, payOff + 3 + 2 * ns)
            val ah = ahAl div 16
            val al = ahAl mod 16
            val br = JpegBits.brNew (v, afterPos)

            fun getDc i =
              let val td = #td (Vector.sub (scanComps, i))
              in
                case Array.sub (dcTables, td) of
                  SOME t => t
                | NONE => raiseErr (InvalidHuffmanTable, SOME markerOff,
                                    "missing DC Huffman table " ^ Int.toString td)
              end

            fun getAc i =
              let val ta = #ta (Vector.sub (scanComps, i))
              in
                case Array.sub (acTables, ta) of
                  SOME t => t
                | NONE => raiseErr (InvalidHuffmanTable, SOME markerOff,
                                    "missing AC Huffman table " ^ Int.toString ta)
              end

            fun getQuantForComp ci =
              let val tq = #tq (Vector.sub (comps, ci))
              in
                case Array.sub (quantTables, tq) of
                  SOME q => q
                | NONE => raiseErr (InvalidQuantTable, SOME markerOff,
                                    "missing quantization table " ^ Int.toString tq)
              end
          in
            case #mode f of
              Progressive =>
                let
                  val (coeffs, bStrides) = allocProgCoeffs f
                  val dcOpts = Vector.tabulate (ns, fn i => Array.sub (dcTables, #td (Vector.sub (scanComps, i))))
                  val acOpts = Vector.tabulate (ns, fn i => Array.sub (acTables, #ta (Vector.sub (scanComps, i))))
                in
                  JpegProg.decodeProgressiveScan (
                    #width f, !(#height f), #maxH f, #maxV f,
                    comps, scanComps, ss, se, ah, al,
                    dcOpts, acOpts, !restartInterval, br,
                    coeffs, bStrides);
                  JpegBits.finishScan br
                end
            | Lossless =>
                let
                  val (planes, strides) = allocLosslessPlanes f
                  val dcTs = Vector.tabulate (ns, getDc)
                in
                  JpegProg.decodeLosslessScan (
                    #width f, !(#height f), #precision f, #maxH f, #maxV f,
                    comps, scanComps, ss, se, ah, al, dcTs,
                    !restartInterval, br, planes, strides);
                  JpegBits.finishScan br
                end
            | _ =>
                (* Baseline SOF0 or ExtendedSequential SOF1 *)
                let
                  val () =
                    if ss <> 0 orelse se <> 63 orelse ah <> 0 orelse al <> 0 then
                      raiseErr (InvalidScan, SOME markerOff,
                                "sequential DCT SOS requires Ss=0, Se=63, Ah=0, Al=0")
                    else ()
                  val dcTs = Vector.tabulate (ns, getDc)
                  val acTs = Vector.tabulate (ns, getAc)
                  val qs = Vector.tabulate (ns, fn i => getQuantForComp (#compIdx (Vector.sub (scanComps, i))))
                in
                  if !(#height f) = 0 then
                    let
                      val (_, dnlPlanes) = JpegProg.decodeSequentialDnlScan (
                        #width f, #precision f, #maxH f, #maxV f,
                        #maxHeight lim, #maxPixels lim,
                        comps, scanComps, dcTs, acTs, qs,
                        !restartInterval, useFloat, br)
                      val slots = getSeqPlaneSlots f
                      val () = Vector.appi (fn (ci, optP) =>
                        case optP of
                          SOME p => Array.update (slots, ci, SOME p)
                        | NONE => ()) dnlPlanes
                    in
                      JpegBits.finishScan br
                    end
                  else
                    let val (planes, strides) = allocSeqPlanes (f, scanComps, ns > 1)
                    in
                      JpegProg.decodeSequentialScan (
                        #width f, !(#height f), #precision f, #maxH f, #maxV f,
                        comps, scanComps, dcTs, acTs, qs,
                        !restartInterval, useFloat, br, planes, strides);
                      JpegBits.finishScan br
                    end
                end
          end

        fun handleMarker (mOff : int, m : int, nextPos : int) : unit = (
          markerCount := !markerCount + 1;
          if !markerCount > maxMarkers then
            raiseErr (LimitExceeded, SOME mOff, "JPEG marker count exceeds limit")
          else ();
          checkUnsupportedMarker (m, mOff);
          if m = 0xD9 then
            () (* EOI: stop *)
          else if m = 0xD8 then
            raiseErr (InvalidMarker, SOME mOff, "unexpected nested SOI marker")
          else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
            markerLoop nextPos
          else
            let val (payOff, payLen, afterPos) = readSegment (v, nextPos, mOff)
            in
              if m = 0xC0 orelse m = 0xC1 orelse m = 0xC2 orelse m = 0xC3 then
                (case !frameRef of
                   SOME _ => raiseErr (InvalidFrame, SOME mOff, "duplicate SOF marker")
                 | NONE => (
                     frameRef := SOME (parseSof (m, v, payOff, payLen, mOff, SOME lim));
                     markerLoop afterPos
                   ))
              else if m = 0xDB then (
                parseDqt (v, payOff, payLen, mOff, quantTables);
                markerLoop afterPos
              ) else if m = 0xC4 then (
                parseDht (v, payOff, payLen, mOff, dcTables, acTables);
                markerLoop afterPos
              ) else if m = 0xDD then (
                if payLen <> 2 then
                  raiseErr (InvalidMarker, SOME mOff, "DRI segment length must be 4")
                else (
                  restartInterval := JpegBits.u16 (v, payOff);
                  markerLoop afterPos
                )
              ) else if m = 0xDC then (
                if payLen <> 2 then
                  raiseErr (InvalidMarker, SOME mOff, "DNL segment length must be 4")
                else
                  let val nl = JpegBits.u16 (v, payOff)
                  in
                    case !frameRef of
                      NONE => raiseErr (InvalidFrame, SOME mOff, "DNL marker before SOF")
                    | SOME f => (
                        if nl <= 0 then
                          raiseErr (InvalidFrame, SOME mOff, "DNL line count must be positive")
                        else if !(#height f) = 0 then (
                          if nl > #maxHeight lim then
                            raiseErr (LimitExceeded, SOME mOff,
                                      "DNL height " ^ Int.toString nl ^ " exceeds maxHeight")
                          else if #maxPixels lim <= 0 orelse (#width f) > #maxPixels lim div nl then
                            raiseErr (LimitExceeded, SOME mOff,
                                      "DNL pixel count exceeds maxPixels limit")
                          else #height f := nl
                        ) else ();
                        markerLoop afterPos
                      )
                  end
              ) else if (m >= 0xE0 andalso m <= 0xEF) orelse m = 0xFE then (
                parseAppOrCom (metaAcc, m, v, payOff, payLen, mOff);
                markerLoop afterPos
              ) else if m = 0xDA then
                (case !frameRef of
                   NONE => raiseErr (InvalidScan, SOME mOff, "SOS marker before SOF")
                 | SOME f =>
                     let val (trailOpt, posAfter) = parseAndRunSos (f, payOff, payLen, afterPos, mOff)
                     in
                       case trailOpt of
                         SOME (tmOff, tm, tNext) => handleMarker (tmOff, tm, tNext)
                       | NONE => markerLoop posAfter
                     end)
              else
                (* Unknown benign marker (e.g. JPGn): skip payload *)
                markerLoop afterPos
            end
        )

        and markerLoop (pos : int) : unit =
          let val (mOff, m, nextPos) = readNextMarker (v, pos)
          in handleMarker (mOff, m, nextPos) end

        val () = markerLoop 2
      in
        case !frameRef of
          NONE => raiseErr (InvalidFrame, NONE, "JPEG stream contains no SOF frame")
        | SOME f =>
            let
              val h = !(#height f)
              val w = #width f
              val () =
                if h <= 0 then
                  raiseErr (InvalidFrame, NONE, "JPEG SOF height = 0 without DNL marker")
                else if !scanCount = 0 then
                  raiseErr (InvalidScan, NONE, "JPEG stream contains no SOS scan")
                else ()

              val comps = #comps f
              val nComp = Vector.length comps
              val maxH = #maxH f
              val maxV = #maxV f

              val (rawPlanes, rawStrides) =
                case #mode f of
                  Progressive =>
                    let
                      val (coeffs, bStrides) = valOf (!progCoeffsRef)
                      val mcuCols = (w + 8 * maxH - 1) div (8 * maxH)
                      val mcuRows = (h + 8 * maxV - 1) div (8 * maxV)
                      val qs = Vector.tabulate (nComp, fn ci =>
                        let val tq = #tq (Vector.sub (comps, ci))
                        in
                          case Array.sub (quantTables, tq) of
                            SOME q => q
                          | NONE => raiseErr (InvalidQuantTable, NONE,
                                              "missing quantization table " ^ Int.toString tq)
                        end)
                    in
                      JpegProg.idctProgressiveCoeffs (
                        mcuCols, mcuRows, #precision f, comps, qs, useFloat, coeffs, bStrides)
                    end
                | Lossless => valOf (!losslessPlanesRef)
                | _ => allocSeqPlanes (f, Vector.fromList [], false)

              (* Check DNL height and width fit inside decoded plane dimensions for every component *)
              val () =
                if #mode f <> Lossless then
                  Vector.appi (fn (ci, fc) =>
                    let
                      val p = Vector.sub (rawPlanes, ci)
                      val s = Vector.sub (rawStrides, ci)
                      val compW = (w * (#h fc) + maxH - 1) div maxH
                      val compH = (h * (#v fc) + maxV - 1) div maxV
                      val decodedH = if s > 0 then Array.length p div s else 0
                    in
                      if compW > s orelse compH > decodedH then
                        raiseErr (InvalidFrame, NONE, "DNL height exceeds decoded scan lines")
                      else ()
                    end) comps
                else ()

              val fullPlanes = Vector.tabulate (nComp, fn ci =>
                let
                  val fc = Vector.sub (comps, ci)
                  val hi = #h fc
                  val vi = #v fc
                  val compW = (w * hi + maxH - 1) div maxH
                  val compH = (h * vi + maxV - 1) div maxV
                in
                  JpegSample.upsamplePlane (
                    Vector.sub (rawPlanes, ci), Vector.sub (rawStrides, ci),
                    compW, compH, hi, vi, maxH, maxV, w, h, fancy)
                end)

              val meta = finalizeMetadata metaAcc
              val compIds = List.tabulate (nComp, fn ci => #id (Vector.sub (comps, ci)))
              val adobeTr = Option.map #transform (#adobe meta)
              val colorMode = JpegSample.resolveDecodeColor (
                nComp, compIds, Option.isSome (#jfif meta), adobeTr)
              val decodedImg = JpegSample.assembleImage (
                w, h, #precision f, colorMode, fullPlanes, #icc meta)

              val finalImg =
                if #applyExifOrientation opts then
                  case #exif meta of
                    SOME ex =>
                      (case Exif.orientation ex of
                         SOME tag =>
                           (case Image.orientationFromExif tag of
                              SOME ori => Image.applyOrientation (ori, decodedImg)
                            | NONE => decodedImg)
                       | NONE => decodedImg)
                  | NONE => decodedImg
                else decodedImg

              val info : header_info = {
                width = w,
                height = h,
                precision = #precision f,
                components = nComp,
                mode = #mode f,
                subsampling = classifySubsampling comps,
                metadata = meta
              }
            in
              {image = finalImg, info = info}
            end
      end)

  fun decodeWith (opts : decode_options) (v : Word8Vector.vector) : Image.t =
    #image (decodeDocument opts v)

  fun decodeDocumentDefault (v : Word8Vector.vector) : document =
    decodeDocument defaultDecodeOptions v

  fun decodeDocumentWithLimits (lim : limits) (v : Word8Vector.vector) : document =
    decodeDocument {
      limits = lim,
      upsampling = #upsampling defaultDecodeOptions,
      dct = #dct defaultDecodeOptions,
      applyExifOrientation = #applyExifOrientation defaultDecodeOptions
    } v

  fun decodeWithLimits (lim : limits) (v : Word8Vector.vector) : Image.t =
    #image (decodeDocumentWithLimits lim v)

  fun decode (v : Word8Vector.vector) : Image.t =
    decodeWith defaultDecodeOptions v

  (* ---- Encoding (Baseline SOF0 and Progressive SOF2) ---- *)

  fun validateCustomQuant (q : int vector, name : string) : unit =
    if Vector.length q <> 64 then
      raiseErr (InvalidQuantTable, NONE, name ^ " custom quantization table must have 64 entries")
    else if Vector.exists (fn x => x < 1 orelse x > 255) q then
      raiseErr (InvalidQuantTable, NONE, name ^ " custom quantization entries must be in 1..255")
    else ()

  fun validateJfif (j : jfif) : unit =
    if #versionMajor j < 0 orelse #versionMajor j > 255
       orelse #versionMinor j < 0 orelse #versionMinor j > 255
       orelse #units j < 0 orelse #units j > 2
       orelse #xDensity j < 0 orelse #xDensity j > 65535
       orelse #yDensity j < 0 orelse #yDensity j > 65535 then
      raiseErr (InvalidMarker, NONE, "JFIF metadata fields out of range")
    else ()

  fun validateAdobe (a : adobe) : unit =
    if #version a < 0 orelse #version a > 65535
       orelse #flags0 a < 0 orelse #flags0 a > 65535
       orelse #flags1 a < 0 orelse #flags1 a > 65535
       orelse #transform a < 0 orelse #transform a > 2 then
      raiseErr (InvalidMarker, NONE, "Adobe APP14 metadata fields out of range")
    else ()

  fun prepareInputForEncode (img : Image.t, sub : subsampling, meta : metadata)
      : Image.t * JpegSample.color_mode * Icc.profile option =
    let
      val lay = Image.layout img
      val cs = Image.colorSpace img
      val autoIcc : Icc.profile option =
        case #icc meta of
          SOME p => SOME p
        | NONE =>
            (case cs of
               Image.IccProfile {profile, ...} => SOME profile
             | Image.DisplayP3 => SOME (Icc.displayP3Profile ())
             | Image.AdobeRgb1998 => SOME (Icc.adobeRgb1998Profile ())
             | _ => NONE)

      fun toGray () =
        let
          val (targetCs, keepGray) =
            case cs of
              Image.SGray => (Image.SGray, true)
            | Image.IccProfile {profile, intent} =>
                if Icc.dataSpace profile = Icc.Gray then
                  (Image.IccProfile {profile = profile, intent = intent}, true)
                else (Image.SGray, false)
            | _ => (Image.SGray, false)
          val gImg =
            if lay = Image.Gray8 andalso keepGray then img
            else ImageConvert.convert {layout = Image.Gray8, colorSpace = targetCs} img
          val effIcc =
            case #icc meta of
              SOME p => SOME p
            | NONE =>
                (case Image.colorSpace gImg of
                   Image.IccProfile {profile, ...} => SOME profile
                 | _ => NONE)
        in
          (gImg, JpegSample.ColorGray, effIcc)
        end

      fun toRgb () =
        let
          val keepSpace =
            case cs of
              Image.SRgb => SOME Image.SRgb
            | Image.DisplayP3 => SOME Image.DisplayP3
            | Image.AdobeRgb1998 => SOME Image.AdobeRgb1998
            | Image.IccProfile {profile, intent} =>
                if Icc.dataSpace profile = Icc.Rgb then SOME (Image.IccProfile {profile = profile, intent = intent})
                else NONE
            | _ => NONE
          val (rgbImg, effIcc) =
            case keepSpace of
              SOME kcs =>
                let val r = if lay = Image.Rgb8 then img
                            else ImageConvert.convert {layout = Image.Rgb8, colorSpace = kcs} img
                in (r, autoIcc) end
            | NONE =>
                (ImageConvert.convert {layout = Image.Rgb8, colorSpace = Image.SRgb} img,
                 #icc meta)
        in
          (rgbImg, JpegSample.ColorYCbCr, effIcc)
        end

      fun toCmyk () =
        let
          val cImg =
            if lay = Image.Cmyk8 then img
            else ImageConvert.convert {layout = Image.Cmyk8, colorSpace = cs} img
          val mode =
            case #adobe meta of
              SOME a => if #transform a = 0 then JpegSample.ColorAdobeCmyk else JpegSample.ColorAdobeYcck
            | NONE => JpegSample.ColorAdobeYcck
        in
          (cImg, mode, autoIcc)
        end
    in
      case lay of
        Image.Gray8 => toGray ()
      | Image.GrayAlpha8 => toGray ()
      | Image.Gray16 => toGray ()
      | Image.GrayAlpha16 => toGray ()
      | Image.Cmyk8 => if sub = Grayscale then toGray () else toCmyk ()
      | Image.Cmyk16 => if sub = Grayscale then toGray () else toCmyk ()
      | _ => if sub = Grayscale then toGray () else toRgb ()
    end

  fun emitIccApp2Markers (out : JpegBits.buf, prof : Icc.profile) : unit =
    let
      val raw = Icc.toBytes prof
      val totalLen = Word8Vector.length raw
      val maxChunk = 65519 (* 65533 - 14 bytes of "ICC_PROFILE\0" + seq + count *)
      val totalChunks = if totalLen = 0 then 1 else (totalLen + maxChunk - 1) div maxChunk
      val () =
        if totalChunks > 255 then
          raiseErr (LimitExceeded, NONE, "ICC profile exceeds 255 JPEG APP2 chunks")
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

  fun encodeWith (opts : encode_options) (img : Image.t) : Word8Vector.vector =
    wrapInternal (fn () =>
      let
        val q = #quality opts
        val () =
          if q < 1 orelse q > 100 then
            raiseErr (InvalidQuantTable, NONE, "JPEG quality must be in 1..100")
          else ()
        val rstInt = #restartInterval opts
        val () =
          if rstInt < 0 orelse rstInt > 65535 then
            raiseErr (InvalidRestartMarker, NONE, "restartInterval must be in 0..65535")
          else ()
        val w = Image.width img
        val h = Image.height img
        val () =
          if w <= 0 orelse h <= 0 orelse w > 65535 orelse h > 65535 then
            raiseErr (LimitExceeded, NONE, "JPEG dimensions must be in 1..65535")
          else ()

        val (lumaQ, chromaQ) =
          case #customQuantTables opts of
            NONE => (JpegDct.scaleQuantTable (JpegDct.stdLumaQuant, q),
                     JpegDct.scaleQuantTable (JpegDct.stdChromaQuant, q))
          | SOME {luma, chroma} => (
              validateCustomQuant (luma, "luma");
              validateCustomQuant (chroma, "chroma");
              (luma, chroma)
            )

        val meta = #metadata opts
        val () = Option.app validateJfif (#jfif meta)
        val () = Option.app validateAdobe (#adobe meta)
        val (normImg, colorMode, effIcc) = prepareInputForEncode (img, #subsampling opts, meta)
        val useFloat = (#dct opts = FloatReference)

        val (frameComps, maxH, maxV, quantList, dcTblIds, acTblIds) =
          case colorMode of
            JpegSample.ColorGray =>
              (Vector.fromList [{id = 1, h = 1, v = 1, tq = 0}],
               1, 1, [(0, lumaQ)], Vector.fromList [0], Vector.fromList [0])
          | JpegSample.ColorYCbCr =>
              let
                val (hy, vy) =
                  case #subsampling opts of
                    Sub444 => (1, 1)
                  | Sub422 => (2, 1)
                  | Sub420 => (2, 2)
                  | Sub440 => (1, 2)
                  | Grayscale => (1, 1)
              in
                (Vector.fromList [
                   {id = 1, h = hy, v = vy, tq = 0},
                   {id = 2, h = 1, v = 1, tq = 1},
                   {id = 3, h = 1, v = 1, tq = 1}
                 ],
                 hy, vy, [(0, lumaQ), (1, chromaQ)],
                 Vector.fromList [0, 1, 1], Vector.fromList [0, 1, 1])
              end
          | JpegSample.ColorAdobeYcck =>
              let
                val (hy, vy) =
                  case #subsampling opts of
                    Sub444 => (1, 1)
                  | Sub422 => (2, 1)
                  | Sub420 => (2, 2)
                  | Sub440 => (1, 2)
                  | Grayscale => (1, 1)
              in
                (Vector.fromList [
                   {id = 1, h = hy, v = vy, tq = 0},
                   {id = 2, h = 1, v = 1, tq = 1},
                   {id = 3, h = 1, v = 1, tq = 1},
                   {id = 4, h = hy, v = vy, tq = 0}
                 ],
                 hy, vy, [(0, lumaQ), (1, chromaQ)],
                 Vector.fromList [0, 1, 1, 0], Vector.fromList [0, 1, 1, 0])
              end
          | JpegSample.ColorAdobeCmyk =>
              (Vector.fromList [
                 {id = 1, h = 1, v = 1, tq = 0},
                 {id = 2, h = 1, v = 1, tq = 0},
                 {id = 3, h = 1, v = 1, tq = 0},
                 {id = 4, h = 1, v = 1, tq = 0}
               ],
               1, 1, [(0, lumaQ)],
               Vector.fromList [0, 0, 0, 0], Vector.fromList [0, 0, 0, 0])
          | _ => raiseErr (UnsupportedImageLayout, NONE, "unsupported encode color mode")

        val nComp = Vector.length frameComps
        val mcuCols = (w + 8 * maxH - 1) div (8 * maxH)
        val mcuRows = (h + 8 * maxV - 1) div (8 * maxV)

        (* Extract planes, downsample with edge replication, and run 8x8 FDCT + quantization *)
        val fullPlanes = JpegSample.extractFullPlanes (normImg, colorMode)
        val wsInt = Array.array (64, 0)
        val wsReal = Array.array (64, 0.0)

        val compBlockStrides = Vector.tabulate (nComp, fn ci =>
          mcuCols * (#h (Vector.sub (frameComps, ci))))

        val compCoeffs = Vector.tabulate (nComp, fn ci =>
          let
            val fc = Vector.sub (frameComps, ci)
            val hi = #h fc
            val vi = #v fc
            val (dsPlane, dsStride) = JpegSample.downsamplePlane (
              Vector.sub (fullPlanes, ci), w, h, hi, vi, maxH, maxV, mcuCols, mcuRows)
            val bw = mcuCols * hi
            val bh = mcuRows * vi
            val coeffs = Array.array (bw * bh * 64, 0)
            val qTbl = if #tq fc = 0 then lumaQ else chromaQ
            fun row by =
              if by >= bh then ()
              else
                let
                  fun col bx =
                    if bx >= bw then ()
                    else
                      let
                        val sOff = (by * 8) * dsStride + bx * 8
                        val dOff = (by * bw + bx) * 64
                      in
                        if useFloat then
                          JpegDct.fdctQuantFloat (dsPlane, sOff, dsStride, qTbl, coeffs, dOff, wsReal)
                        else
                          JpegDct.fdctQuantLlm (dsPlane, sOff, dsStride, qTbl, coeffs, dOff, wsInt);
                        col (bx + 1)
                      end
                in col 0; row (by + 1) end
          in
            row 0;
            coeffs
          end)

        val out = JpegBits.bufNew (Int.max (4096, w * h div 2))

        (* 1. SOI *)
        val () = (JpegBits.bufPush8 (out, 0xFF); JpegBits.bufPush8 (out, 0xD8))

        (* 2. APP0 JFIF (for Grayscale / YCbCr) or APP14 Adobe (for CMYK / YCCK) *)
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
                JpegBits.bufPush16 (b, ver);
                JpegBits.bufPush16 (b, f0);
                JpegBits.bufPush16 (b, f1);
                JpegBits.bufPush8 (b, 2);
                JpegBits.bufMarker (out, 0xEE, JpegBits.bufToVector b)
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
                JpegBits.bufPush16 (b, ver);
                JpegBits.bufPush16 (b, f0);
                JpegBits.bufPush16 (b, f1);
                JpegBits.bufPush8 (b, 0);
                JpegBits.bufMarker (out, 0xEE, JpegBits.bufToVector b)
              end
          | _ =>
              let
                val j =
                  case #jfif meta of
                    SOME x => x
                  | NONE => {versionMajor = 1, versionMinor = 2, units = 0, xDensity = 1, yDensity = 1}
                val b = JpegBits.bufNew 14
              in
                JpegBits.bufPushString (b, "JFIF\000");
                JpegBits.bufPush8 (b, #versionMajor j);
                JpegBits.bufPush8 (b, #versionMinor j);
                JpegBits.bufPush8 (b, #units j);
                JpegBits.bufPush16 (b, #xDensity j);
                JpegBits.bufPush16 (b, #yDensity j);
                JpegBits.bufPush8 (b, 0);
                JpegBits.bufPush8 (b, 0);
                JpegBits.bufMarker (out, 0xE0, JpegBits.bufToVector b);
                case #adobe meta of
                  SOME a =>
                    let val ab = JpegBits.bufNew 12
                    in
                      JpegBits.bufPushString (ab, "Adobe");
                      JpegBits.bufPush16 (ab, #version a);
                      JpegBits.bufPush16 (ab, #flags0 a);
                      JpegBits.bufPush16 (ab, #flags1 a);
                      JpegBits.bufPush8 (ab, #transform a);
                      JpegBits.bufMarker (out, 0xEE, JpegBits.bufToVector ab)
                    end
                | NONE => ()
              end

        (* 3. APP1 Exif *)
        val () =
          case #exif meta of
            NONE => ()
          | SOME ex =>
              let val app1 = Exif.toApp1Bytes (Exif.byteOrder ex) ex
              in JpegBits.bufMarker (out, 0xE1, app1) end

        (* 4. APP2 multi-chunk ICC *)
        val () =
          case effIcc of
            NONE => ()
          | SOME prof => emitIccApp2Markers (out, prof)

        (* 5. COM comments *)
        val () = List.app (fn c =>
          let val b = JpegBits.bufNew (String.size c)
          in
            JpegBits.bufPushString (b, c);
            JpegBits.bufMarker (out, 0xFE, JpegBits.bufToVector b)
          end) (#comments meta)

        (* 6. Raw APPn markers *)
        val () = List.app (fn {marker, data} =>
          if marker < 0xE0 orelse marker > 0xEF then
            raiseErr (InvalidMarker, NONE, "rawAppMarkers marker must be in 0xE0..0xEF")
          else
            JpegBits.bufMarker (out, marker, data)) (#rawAppMarkers meta)

        (* 7. DQT *)
        val () = JpegBits.bufMarker (out, 0xDB, JpegDct.encodeDqtPayload quantList)

        (* 8. SOF0 or SOF2 *)
        val () =
          let
            val sofMarker = if #progressive opts then 0xC2 else 0xC0
            val b = JpegBits.bufNew (6 + 3 * nComp)
            val () = JpegBits.bufPush8 (b, 8)
            val () = JpegBits.bufPush16 (b, h)
            val () = JpegBits.bufPush16 (b, w)
            val () = JpegBits.bufPush8 (b, nComp)
            val () = Vector.app (fn fc => (
              JpegBits.bufPush8 (b, #id fc);
              JpegBits.bufPush8 (b, (#h fc) * 16 + (#v fc));
              JpegBits.bufPush8 (b, #tq fc)
            )) frameComps
          in
            JpegBits.bufMarker (out, sofMarker, JpegBits.bufToVector b)
          end

        (* 9. Optional DRI *)
        val () =
          if rstInt > 0 then
            let val b = JpegBits.bufNew 2
            in
              JpegBits.bufPush16 (b, rstInt);
              JpegBits.bufMarker (out, 0xDD, JpegBits.bufToVector b)
            end
          else ()

        fun emitSos (scanCompList : (int * int * int) list, ss : int, se : int, ah : int, al : int) : unit =
          let
            val ns = List.length scanCompList
            val b = JpegBits.bufNew (4 + 2 * ns)
            val () = JpegBits.bufPush8 (b, ns)
            val () = List.app (fn (ci, td, ta) => (
              JpegBits.bufPush8 (b, #id (Vector.sub (frameComps, ci)));
              JpegBits.bufPush8 (b, td * 16 + ta)
            )) scanCompList
            val () = JpegBits.bufPush8 (b, ss)
            val () = JpegBits.bufPush8 (b, se)
            val () = JpegBits.bufPush8 (b, ah * 16 + al)
          in
            JpegBits.bufMarker (out, 0xDA, JpegBits.bufToVector b)
          end

        val hasChromaTbl = Vector.exists (fn id => id = 1) dcTblIds
        val optHuff = #optimizeHuffman opts
        val emptyFreqs = Vector.fromList []
        val emptyEncs = Vector.fromList []

        (* 10. DHT + SOS + entropy scans *)
        val () =
          if not (#progressive opts) then
            let
              val (dcEncs, acEncs, dhtEntries) =
                if optHuff then
                  let
                    val numTbls = if hasChromaTbl then 2 else 1
                    val dcFreqs = Vector.tabulate (numTbls, fn _ => Array.array (256, 0))
                    val acFreqs = Vector.tabulate (numTbls, fn _ => Array.array (256, 0))
                    val () = JpegProg.encodeBaselineScan (
                      mcuCols, mcuRows, frameComps, compCoeffs, compBlockStrides,
                      dcTblIds, acTblIds, rstInt, true,
                      dcFreqs, acFreqs, emptyEncs, emptyEncs, NONE)
                    val dcEs = Vector.tabulate (numTbls, fn t => JpegHuff.buildOptimal (Vector.sub (dcFreqs, t)))
                    val acEs = Vector.tabulate (numTbls, fn t => JpegHuff.buildOptimal (Vector.sub (acFreqs, t)))
                    val entries =
                      if hasChromaTbl then
                        [(0, 0, Vector.sub (dcEs, 0)), (1, 0, Vector.sub (acEs, 0)),
                         (0, 1, Vector.sub (dcEs, 1)), (1, 1, Vector.sub (acEs, 1))]
                      else
                        [(0, 0, Vector.sub (dcEs, 0)), (1, 0, Vector.sub (acEs, 0))]
                  in
                    (dcEs, acEs, entries)
                  end
                else
                  let
                    val dcEs = Vector.fromList [JpegHuff.stdDcLumaEnc, JpegHuff.stdDcChromaEnc]
                    val acEs = Vector.fromList [JpegHuff.stdAcLumaEnc, JpegHuff.stdAcChromaEnc]
                    val entries =
                      if hasChromaTbl then
                        [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc),
                         (0, 1, JpegHuff.stdDcChromaEnc), (1, 1, JpegHuff.stdAcChromaEnc)]
                      else
                        [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc)]
                  in
                    (dcEs, acEs, entries)
                  end
              val () = JpegBits.bufMarker (out, 0xC4, JpegHuff.encodeDhtPayload dhtEntries)
              val sosList = List.tabulate (nComp, fn ci =>
                (ci, Vector.sub (dcTblIds, ci), Vector.sub (acTblIds, ci)))
              val () = emitSos (sosList, 0, 63, 0, 0)
              val bw = JpegBits.bwNew out
            in
              JpegProg.encodeBaselineScan (
                mcuCols, mcuRows, frameComps, compCoeffs, compBlockStrides,
                dcTblIds, acTblIds, rstInt, false,
                emptyFreqs, emptyFreqs, dcEncs, acEncs, SOME bw)
            end
          else
            (* Progressive SOF2 encoding *)
            let
              val script = JpegProg.progressiveScript nComp
              val stdDcEncs = Vector.fromList [JpegHuff.stdDcLumaEnc, JpegHuff.stdDcChromaEnc]
              val stdAcEncs = Vector.fromList [JpegHuff.stdAcLumaEnc, JpegHuff.stdAcChromaEnc]
              val () =
                if not optHuff then
                  let
                    val entries =
                      if hasChromaTbl then
                        [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc),
                         (0, 1, JpegHuff.stdDcChromaEnc), (1, 1, JpegHuff.stdAcChromaEnc)]
                      else
                        [(0, 0, JpegHuff.stdDcLumaEnc), (1, 0, JpegHuff.stdAcLumaEnc)]
                  in
                    JpegBits.bufMarker (out, 0xC4, JpegHuff.encodeDhtPayload entries)
                  end
                else ()

              fun runScan (spec : JpegProg.scan_spec) : unit =
                let
                  val ss = #ss spec
                  val se = #se spec
                  val ah = #ah spec
                  val al = #al spec
                  val comps = #comps spec
                  val isDc = (ss = 0)
                  val isDcRefine = isDc andalso ah > 0
                  val tblIds = Vector.fromList (List.map (fn ci =>
                    if isDc then Vector.sub (dcTblIds, ci) else Vector.sub (acTblIds, ci)) comps)
                  val sosList = List.map (fn ci =>
                    if isDc then (ci, Vector.sub (dcTblIds, ci), 0)
                    else (ci, 0, Vector.sub (acTblIds, ci))) comps
                in
                  if isDcRefine then (
                    emitSos (sosList, ss, se, ah, al);
                    let val bw = JpegBits.bwNew out
                    in
                      JpegProg.encodeProgressiveScan (
                        w, h, maxH, maxV, mcuCols, mcuRows,
                        frameComps, compCoeffs, compBlockStrides,
                        spec, tblIds, rstInt, optHuff, false,
                        emptyFreqs, emptyEncs, SOME bw)
                    end
                  ) else if optHuff then
                    let
                      val uses0 = Vector.exists (fn t => t = 0) tblIds
                      val uses1 = Vector.exists (fn t => t = 1) tblIds
                      val freqs = Vector.fromList [Array.array (256, 0), Array.array (256, 0)]
                      val () = JpegProg.encodeProgressiveScan (
                        w, h, maxH, maxV, mcuCols, mcuRows,
                        frameComps, compCoeffs, compBlockStrides,
                        spec, tblIds, rstInt, true, true,
                        freqs, emptyEncs, NONE)
                      val e0 = if uses0 then JpegHuff.buildOptimal (Vector.sub (freqs, 0))
                               else JpegHuff.stdDcLumaEnc
                      val e1 = if uses1 then JpegHuff.buildOptimal (Vector.sub (freqs, 1))
                               else JpegHuff.stdDcChromaEnc
                      val encs = Vector.fromList [e0, e1]
                      val tc = if isDc then 0 else 1
                      val dhtEntries =
                        (if uses0 then [(tc, 0, e0)] else [])
                        @ (if uses1 then [(tc, 1, e1)] else [])
                      val () = JpegBits.bufMarker (out, 0xC4, JpegHuff.encodeDhtPayload dhtEntries)
                      val () = emitSos (sosList, ss, se, ah, al)
                      val bw = JpegBits.bwNew out
                    in
                      JpegProg.encodeProgressiveScan (
                        w, h, maxH, maxV, mcuCols, mcuRows,
                        frameComps, compCoeffs, compBlockStrides,
                        spec, tblIds, rstInt, true, false,
                        emptyFreqs, encs, SOME bw)
                    end
                  else
                    let
                      val encs = if isDc then stdDcEncs else stdAcEncs
                      val () = emitSos (sosList, ss, se, ah, al)
                      val bw = JpegBits.bwNew out
                    in
                      JpegProg.encodeProgressiveScan (
                        w, h, maxH, maxV, mcuCols, mcuRows,
                        frameComps, compCoeffs, compBlockStrides,
                        spec, tblIds, rstInt, false, false,
                        emptyFreqs, encs, SOME bw)
                    end
                end
            in
              List.app runScan script
            end

        (* 11. EOI *)
        val () = (JpegBits.bufPush8 (out, 0xFF); JpegBits.bufPush8 (out, 0xD9))
      in
        JpegBits.bufToVector out
      end)

  fun encode (img : Image.t) : Word8Vector.vector =
    encodeWith defaultEncodeOptions img

  (* ---- File I/O and lossless metadata editing ---- *)

  val maxJpegFileCap : IntInf.int = IntInf.fromInt (128 * 1024 * 1024)

  fun maxJpegBytesFor (lim : limits) : IntInf.int =
    let
      val pxBytes = IntInf.* (IntInf.fromInt (Int.max (0, #maxPixels lim)), IntInf.fromInt 8)
      val meta = IntInf.fromInt (Int.max (0, #maxMetadataBytes lim))
    in
      IntInf.min (maxJpegFileCap, IntInf.+ (pxBytes, IntInf.+ (meta, IntInf.fromInt 65536)))
    end

  fun readJpegBounded (cap : IntInf.int, path : string) : Word8Vector.vector =
    FileIo.readBytesBounded (cap, path)
    handle FileIo.FileTooLarge _ =>
      raiseErr (LimitExceeded, NONE, "JPEG file exceeds bounded size limit: " ^ path)

  fun inspectHeaderFile (path : string) : header_info =
    let
      val src = ByteSource.fromFile path
      val pos = ref (IntInf.fromInt 0)
      val cBuf = ref (Word8Vector.fromList [])
      val cOff = ref 0
      val totalRead = ref 0
      val segCount = ref 0
      val maxHeaderBytes = #maxMetadataBytes defaultLimits + 65536
      val maxSegments = 4096
      fun ensureChunk () =
        if !cOff < Word8Vector.length (!cBuf) then true
        else
          let val ch = ByteSource.readAt (src, !pos, 4096)
          in
            if Word8Vector.length ch = 0 then false
            else (pos := IntInf.+ (!pos, IntInf.fromInt (Word8Vector.length ch));
                  cBuf := ch; cOff := 0; true)
          end
      fun countBytes k =
        (totalRead := !totalRead + k;
         if !totalRead > maxHeaderBytes then
           raiseErr (LimitExceeded, NONE, "JPEG header exceeds maximum bounded bytes in " ^ path)
         else ())
      fun readByte () =
        if not (ensureChunk ()) then NONE
        else
          let
            val () = countBytes 1
            val b = Word8Vector.sub (!cBuf, !cOff)
          in cOff := !cOff + 1; SOME (Word8.toInt b) end
      fun readN n =
        if n <= 0 then Word8Vector.fromList []
        else
          let
            val () = countBytes n
            fun gather (left, acc) =
              if left <= 0 then Word8Vector.concat (List.rev acc)
              else if not (ensureChunk ()) then
                raiseErr (TruncatedData, NONE, "truncated JPEG header in " ^ path)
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
      val buf = JpegBits.bufNew 4096
      val () =
        (let
           val soi = readN 2
           val () = JpegBits.bufPushBytes (buf, soi)
           val () = checkSoi soi
           fun readMarker () =
             let
               fun findFF () =
                 case readByte () of
                   NONE => raiseErr (TruncatedData, NONE, "unexpected EOF reading JPEG header")
                 | SOME 0xFF => ()
                 | SOME _ => raiseErr (InvalidMarker, NONE, "expected 0xFF marker byte")
               fun skipFFs () =
                 case readByte () of
                   NONE => raiseErr (TruncatedData, NONE, "unexpected EOF after 0xFF marker prefix")
                 | SOME 0xFF => skipFFs ()
                 | SOME 0x00 => raiseErr (InvalidMarker, NONE, "illegal stuffed 0xFF 0x00 outside entropy data")
                 | SOME m => m
             in
               findFF ();
               skipFFs ()
             end
           fun loop () =
             let
               val () = segCount := !segCount + 1
               val () =
                 if !segCount > maxSegments then
                   raiseErr (LimitExceeded, NONE, "JPEG header exceeds maximum marker segment count")
                 else ()
               val m = readMarker ()
               val () = checkUnsupportedMarker (m, !totalRead)
             in
               if m = 0xD8 then
                 raiseErr (InvalidMarker, NONE, "unexpected nested SOI marker")
               else ();
               JpegBits.bufPush8 (buf, 0xFF);
               JpegBits.bufPush8 (buf, m);
               if m = 0xD9 orelse m = 0xDA then ()
               else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then loop ()
               else
                 let
                   val lbytes = readN 2
                   val segLen = JpegBits.u16 (lbytes, 0)
                   val () =
                     if segLen < 2 then
                       raiseErr (InvalidMarker, NONE, "JPEG marker segment length < 2")
                     else ()
                   val pay = readN (segLen - 2)
                 in
                   JpegBits.bufPushBytes (buf, lbytes);
                   JpegBits.bufPushBytes (buf, pay);
                   loop ()
                 end
             end
         in
           loop ()
         end)
        handle e => (ByteSource.close src handle _ => (); raise e)
      val () = ByteSource.close src handle _ => ()
    in
      inspectHeader (JpegBits.bufToVector buf)
    end

  fun decodeFileWith (opts : decode_options) (path : string) : Image.t =
    decodeWith opts (readJpegBounded (maxJpegBytesFor (#limits opts), path))

  fun decodeFileWithLimits (lim : limits) (path : string) : Image.t =
    decodeWithLimits lim (readJpegBounded (maxJpegBytesFor lim, path))

  fun decodeFile (path : string) : Image.t =
    decodeFileWith defaultDecodeOptions path

  fun decodeDocumentFile (opts : decode_options) (path : string) : document =
    decodeDocument opts (readJpegBounded (maxJpegBytesFor (#limits opts), path))

  fun decodeDocumentFileWithLimits (lim : limits) (path : string) : document =
    decodeDocumentWithLimits lim (readJpegBounded (maxJpegBytesFor lim, path))

  fun writeFileWith (opts : encode_options) (path : string) (img : Image.t) : unit =
    FileIo.writeBytes (path, encodeWith opts img)

  fun writeFile (path : string) (img : Image.t) : unit =
    writeFileWith defaultEncodeOptions path img

  fun writeAtomicWith (opts : encode_options) (path : string) (img : Image.t) : unit =
    FileIo.writeBytesAtomic (path, encodeWith opts img)

  fun writeAtomic (path : string) (img : Image.t) : unit =
    writeAtomicWith defaultEncodeOptions path img

  fun emitUpdatedMetadata (out : JpegBits.buf, meta : metadata) : unit =
    let
      val () = Option.app validateJfif (#jfif meta)
      val () = Option.app validateAdobe (#adobe meta)
      val () =
        case #jfif meta of
          NONE => ()
        | SOME j =>
            let val b = JpegBits.bufNew 14
            in
              JpegBits.bufPushString (b, "JFIF\000");
              JpegBits.bufPush8 (b, #versionMajor j);
              JpegBits.bufPush8 (b, #versionMinor j);
              JpegBits.bufPush8 (b, #units j);
              JpegBits.bufPush16 (b, #xDensity j);
              JpegBits.bufPush16 (b, #yDensity j);
              JpegBits.bufPush8 (b, 0);
              JpegBits.bufPush8 (b, 0);
              JpegBits.bufMarker (out, 0xE0, JpegBits.bufToVector b)
            end
      val () =
        case #adobe meta of
          NONE => ()
        | SOME a =>
            let val ab = JpegBits.bufNew 12
            in
              JpegBits.bufPushString (ab, "Adobe");
              JpegBits.bufPush16 (ab, #version a);
              JpegBits.bufPush16 (ab, #flags0 a);
              JpegBits.bufPush16 (ab, #flags1 a);
              JpegBits.bufPush8 (ab, #transform a);
              JpegBits.bufMarker (out, 0xEE, JpegBits.bufToVector ab)
            end
      val () =
        case #exif meta of
          NONE => ()
        | SOME ex =>
            JpegBits.bufMarker (out, 0xE1, Exif.toApp1Bytes (Exif.byteOrder ex) ex)
      val () =
        case #icc meta of
          NONE => ()
        | SOME prof => emitIccApp2Markers (out, prof)
      val () = List.app (fn c =>
        let val b = JpegBits.bufNew (String.size c)
        in
          JpegBits.bufPushString (b, c);
          JpegBits.bufMarker (out, 0xFE, JpegBits.bufToVector b)
        end) (#comments meta)
      val () = List.app (fn {marker, data} =>
        if marker < 0xE0 orelse marker > 0xEF then
          raiseErr (InvalidMarker, NONE, "rawAppMarkers marker must be in 0xE0..0xEF")
        else
          JpegBits.bufMarker (out, marker, data)) (#rawAppMarkers meta)
    in
      ()
    end

  fun updateMetadata (f : metadata -> metadata) (v : Word8Vector.vector) : Word8Vector.vector =
    wrapInternal (fn () =>
      let
        val () = checkSoi v
        val totalLen = Word8Vector.length v
        val metaAcc = newMetaAcc (#maxMetadataBytes defaultLimits)
        val keptRev : Word8Vector.vector list ref = ref []
        val markerCount = ref 0
        fun scan (pos : int) : int =
          let
            val () = markerCount := !markerCount + 1
            val () =
              if !markerCount > 8192 then
                raiseErr (LimitExceeded, SOME pos, "JPEG header marker count exceeds limit")
              else ()
            val (mOff, m, nextPos) = readNextMarker (v, pos)
          in
            checkUnsupportedMarker (m, mOff);
            if m = 0xD8 then
              raiseErr (InvalidMarker, SOME mOff, "unexpected nested SOI marker")
            else if m = 0xDA orelse m = 0xD9 then
              mOff
            else if m = 0x01 orelse (m >= 0xD0 andalso m <= 0xD7) then
              (keptRev := Word8Vector.fromList [0wxFF, Word8.fromInt m] :: !keptRev;
               scan nextPos)
            else
              let
                val (payOff, payLen, afterPos) = readSegment (v, nextPos, mOff)
              in
                if (m >= 0xE0 andalso m <= 0xEF) orelse m = 0xFE then
                  parseAppOrCom (metaAcc, m, v, payOff, payLen, mOff)
                else
                  keptRev := Word8VectorSlice.vector (
                    Word8VectorSlice.slice (v, mOff, SOME (afterPos - mOff))) :: !keptRev;
                scan afterPos
              end
          end
        val tailStart = scan 2
        val newMeta = f (finalizeMetadata metaAcc)
        val out = JpegBits.bufNew (totalLen)
        val () = (JpegBits.bufPush8 (out, 0xFF); JpegBits.bufPush8 (out, 0xD8))
        val () = emitUpdatedMetadata (out, newMeta)
        val () = List.app (fn seg => JpegBits.bufPushBytes (out, seg)) (List.rev (!keptRev))
        val tailSlice = Word8VectorSlice.vector (
          Word8VectorSlice.slice (v, tailStart, SOME (totalLen - tailStart)))
      in
        JpegBits.bufPushBytes (out, tailSlice);
        JpegBits.bufToVector out
      end)

  fun updateMetadataFile (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytes (path, updateMetadata f (readJpegBounded (maxJpegFileCap, path)))

  fun updateMetadataAtomic (f : metadata -> metadata) (path : string) : unit =
    FileIo.writeBytesAtomic (path, updateMetadata f (readJpegBounded (maxJpegFileCap, path)))
end
