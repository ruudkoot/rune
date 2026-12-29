(* PNG-3 chunk framing, CRC-32 validation, ordering state machine, and
   ancillary/APNG chunk parsers and serializers (docs/plans/lib/image.md, M5-M6). *)
structure PngChunks =
struct
  datatype filter_strategy =
      Adaptive
    | FilterNone
    | FilterSub
    | FilterUp
    | FilterAverage
    | FilterPaeth

  datatype dispose_op =
      DisposeNone
    | DisposeBackground
    | DisposePrevious

  datatype blend_op =
      BlendSource
    | BlendOver

  type cicp = Icc.cicp_info

  type mdcv = {
    rx : real, ry : real, gx : real, gy : real,
    bx : real, by : real, wx : real, wy : real,
    maxLuminance : real, minLuminance : real
  }

  type clli = {maxCll : real, maxFall : real}

  type text_chunk = {
    keyword : string,
    text : string,
    compressed : bool,
    languageTag : string option,
    translatedKeyword : string option
  }

  type phys = {xPerUnit : int, yPerUnit : int, meterUnit : bool}

  type time_stamp = {
    year : int, month : int, day : int,
    hour : int, minute : int, second : int
  }

  type sbit = {channels : int vector}

  datatype background =
      BgGray of int
    | BgRgb of int * int * int
    | BgIndexed of int

  datatype transparency_key =
      TrnsGray of int
    | TrnsRgb of int * int * int

  type frame_control = {
    seqNum : int,
    width : int,
    height : int,
    xOffset : int,
    yOffset : int,
    delayNum : int,
    delayDen : int,
    dispose : dispose_op,
    blend : blend_op
  }

  type raw_chunk = {tag : string, data : Word8Vector.vector}

  type metadata = {
    cicp : cicp option,
    iccp : {name : string, profile : Icc.profile} option,
    srgbIntent : Icc.rendering_intent option,
    chrm : Image.chromaticities option,
    gamma : real option,
    mdcv : mdcv option,
    clli : clli option,
    exif : Exif.t option,
    phys : phys option,
    time : time_stamp option,
    sbit : sbit option,
    background : background option,
    trnsKey : transparency_key option,
    texts : text_chunk list,
    rawChunks : raw_chunk list
  }

  type header_info = {
    width : int,
    height : int,
    bitDepth : int,
    colorType : int,
    interlaced : bool
  }

  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxMetadataBytes : int,
    maxFrames : int
  }

  type encode_options = {
    compression : Deflate.level,
    filter : filter_strategy,
    interlace : bool,
    metadata : metadata
  }

  datatype error_code =
      InvalidSignature
    | InvalidChunk
    | BadCrc
    | InvalidHeader
    | InvalidOrder
    | UnknownCriticalChunk
    | InvalidPalette
    | InvalidFilter
    | InvalidZlib
    | InvalidApng
    | LimitExceeded
    | TruncatedData
    | UnsupportedImageLayout

  exception PngError of {code : error_code, offset : int option, message : string}

  fun fail (code : error_code, off : int option, msg : string) : 'a =
    raise PngError {code = code, offset = off, message = msg}

  val defaultLimits : limits = {
    maxWidth = 32768,
    maxHeight = 32768,
    maxPixels = 67108864,
    maxMetadataBytes = 16777216,
    maxFrames = 64
  }

  val defaultMetadata : metadata = {
    cicp = NONE,
    iccp = NONE,
    srgbIntent = NONE,
    chrm = NONE,
    gamma = NONE,
    mdcv = NONE,
    clli = NONE,
    exif = NONE,
    phys = NONE,
    time = NONE,
    sbit = NONE,
    background = NONE,
    trnsKey = NONE,
    texts = [],
    rawChunks = []
  }

  val defaultEncodeOptions : encode_options = {
    compression = Deflate.Default,
    filter = Adaptive,
    interlace = false,
    metadata = defaultMetadata
  }

  val pngSignature : Word8Vector.vector =
    Word8Vector.fromList [0wx89, 0wx50, 0wx4E, 0wx47, 0wx0D, 0wx0A, 0wx1A, 0wx0A]

  (* ---- Binary big-endian helpers (via lib/binary) ---- *)

  fun u8 (v : Word8Vector.vector, off : int) : int =
    Binary.getU8 (v, off)

  fun u16be (v : Word8Vector.vector, off : int) : int =
    Binary.getU16BE (v, off)

  fun u32beW (v : Word8Vector.vector, off : int) : Word32.word =
    Binary.getU32BE (v, off)

  fun u32beReal (v : Word8Vector.vector, off : int) : real =
    Binary.word32ToReal (Binary.getU32BE (v, off))

  fun u32be31 (v : Word8Vector.vector, off : int, code : error_code, msg : string) : int =
    let
      val w = Binary.getU32BE (v, off)
    in
      if Word32.> (w, 0wx7FFFFFFF) then fail (code, SOME off, msg)
      else Word32.toInt w
    end

  fun setU16be (a : Word8Array.array, off : int, n : int) : unit =
    Binary.setU16BE (a, off, n)

  fun setU32beW (a : Word8Array.array, off : int, w : Word32.word) : unit =
    Binary.setU32BE (a, off, w)

  fun setU32be (a : Word8Array.array, off : int, n : int) : unit =
    Binary.setU32BE (a, off, Word32.fromInt n)

  fun roundU16 (x : real, code : error_code, msg : string) : int =
    if not (Real.isFinite x) orelse x < 0.0 orelse x > 65535.4 then fail (code, NONE, msg)
    else
      let val n = Real.floor (x + 0.5)
      in
        if n < 0 then 0
        else if n > 65535 then 65535
        else n
      end

  fun roundU32W (x : real, code : error_code, msg : string) : Word32.word =
    if not (Real.isFinite x) orelse x < 0.0 orelse x > 4294967295.4 then
      fail (code, NONE, msg)
    else
      let
        val r = Real.realFloor (x + 0.5)
        val rClamped = if r < 0.0 then 0.0 else if r > 4294967295.0 then 4294967295.0 else r
        val hi0 = Real.floor (rClamped / 65536.0)
        val lo0 = Real.floor (rClamped - Real.fromInt hi0 * 65536.0)
        val (hi, lo) =
          if lo0 >= 65536 then (hi0 + 1, lo0 - 65536)
          else if lo0 < 0 then (hi0 - 1, lo0 + 65536)
          else (hi0, lo0)
      in
        Word32.orb (Word32.<< (Word32.fromInt hi, 0w16), Word32.fromInt lo)
      end

  fun sliceVec (v : Word8Vector.vector, off : int, len : int) : Word8Vector.vector =
    Word8VectorSlice.vector (Word8VectorSlice.slice (v, off, SOME len))

  fun concatSlices (slices : Word8VectorSlice.slice list) : Word8Vector.vector =
    case slices of
      [] => Word8Vector.fromList []
    | [single] => Word8VectorSlice.vector single
    | _ =>
        let
          val maxI =
            case Int.maxInt of
              SOME m => m
            | NONE => 4611686018427387903
          val total =
            List.foldl (fn (sl, acc) =>
              let val n = Word8VectorSlice.length sl
              in
                if n > maxI - acc then
                  fail (LimitExceeded, NONE, "concatenated PNG data chunks overflow integer")
                else acc + n
              end) 0 slices
          val () =
            if total > Word8Array.maxLen then
              fail (LimitExceeded, NONE, "concatenated PNG data chunks exceed maximum buffer size")
            else ()
          val out = Word8Array.array (total, 0w0)
          fun copyLoop ([], _) = ()
            | copyLoop (sl :: rest, di) =
                (Word8ArraySlice.copyVec {src = sl, dst = out, di = di};
                 copyLoop (rest, di + Word8VectorSlice.length sl))
          val () = copyLoop (slices, 0)
        in
          Word8Array.vector out
        end

  fun isAsciiLetter (b : int) : bool =
    (b >= 65 andalso b <= 90) orelse (b >= 97 andalso b <= 122)

  fun isCriticalTag (tag : string) : bool =
    size tag = 4 andalso Char.ord (String.sub (tag, 0)) < 97

  fun validTag (tag : string) : bool =
    size tag = 4
    andalso isAsciiLetter (Char.ord (String.sub (tag, 0)))
    andalso isAsciiLetter (Char.ord (String.sub (tag, 1)))
    andalso isAsciiLetter (Char.ord (String.sub (tag, 2)))
    andalso isAsciiLetter (Char.ord (String.sub (tag, 3)))

  fun isValidKeywordChar (b : int) : bool =
    (b >= 32 andalso b <= 126) orelse (b >= 161 andalso b <= 255)

  fun validKeywordBytes (v : Word8Vector.vector, off : int, len : int) : bool =
    if len < 1 orelse len > 79 then false
    else if u8 (v, off) = 32 orelse u8 (v, off + len - 1) = 32 then false
    else
      let
        fun loop (i, prevSpace) =
          if i >= len then true
          else
            let val b = u8 (v, off + i)
            in
              if not (isValidKeywordChar b) then false
              else if b = 32 andalso prevSpace then false
              else loop (i + 1, b = 32)
            end
      in
        loop (0, false)
      end

  fun validKeywordString (s : string) : bool =
    validKeywordBytes (Byte.stringToBytes s, 0, size s)

  fun sanitizeProfileName (s : string) : string =
    let
      val n = size s
      fun loop (i, prevSpace, count, acc) =
        if i >= n orelse count >= 79 then acc
        else
          let val c = Char.ord (String.sub (s, i))
          in
            if c = 32 then
              if count = 0 orelse prevSpace then loop (i + 1, true, count, acc)
              else loop (i + 1, true, count + 1, #" " :: acc)
            else if (c >= 33 andalso c <= 126) orelse (c >= 161 andalso c <= 255) then
              loop (i + 1, false, count + 1, Char.chr c :: acc)
            else
              loop (i + 1, prevSpace, count, acc)
          end
      fun stripTrailing (#" " :: rest) = stripTrailing rest
        | stripTrailing xs = xs
      val chars = List.rev (stripTrailing (loop (0, false, 0, [])))
      val res = String.implode chars
    in
      if size res = 0 then "ICC Profile" else res
    end

  fun findNul (v : Word8Vector.vector, start : int, stop : int) : int option =
    let
      fun loop i =
        if i >= stop then NONE
        else if Word8Vector.sub (v, i) = 0w0 then SOME i
        else loop (i + 1)
    in
      loop start
    end

  (* ---- Limits and Header Validation ---- *)

  fun channelsOfColorType (ct : int) : int =
    case ct of
      0 => 1
    | 2 => 3
    | 3 => 1
    | 4 => 2
    | 6 => 4
    | _ => 0

  fun isValidColorDepth (ct : int, bd : int) : bool =
    case ct of
      0 => bd = 1 orelse bd = 2 orelse bd = 4 orelse bd = 8 orelse bd = 16
    | 2 => bd = 8 orelse bd = 16
    | 3 => bd = 1 orelse bd = 2 orelse bd = 4 orelse bd = 8
    | 4 => bd = 8 orelse bd = 16
    | 6 => bd = 8 orelse bd = 16
    | _ => false

  fun checkDimensionLimits (lim : limits, w : int, h : int, off : int option, what : string) : unit =
    if #maxWidth lim < 1 orelse #maxHeight lim < 1 orelse #maxPixels lim < 1 then
      fail (LimitExceeded, off, what ^ " exceeds non-positive decode limits")
    else if w > #maxWidth lim then
      fail (LimitExceeded, off,
            what ^ " width " ^ Int.toString w ^ " exceeds maxWidth " ^ Int.toString (#maxWidth lim))
    else if h > #maxHeight lim then
      fail (LimitExceeded, off,
            what ^ " height " ^ Int.toString h ^ " exceeds maxHeight " ^ Int.toString (#maxHeight lim))
    else if w > #maxPixels lim div h then
      fail (LimitExceeded, off,
            what ^ " pixel count exceeds maxPixels " ^ Int.toString (#maxPixels lim))
    else ()

  fun checkSignature (bytes : Word8Vector.vector) : unit =
    if Word8Vector.length bytes < 8 then
      fail (InvalidSignature, SOME 0, "input shorter than 8-byte PNG signature")
    else
      let
        fun loop i =
          if i >= 8 then ()
          else if Word8Vector.sub (bytes, i) <> Word8Vector.sub (pngSignature, i) then
            fail (InvalidSignature, SOME i, "invalid PNG file signature")
          else loop (i + 1)
      in
        loop 0
      end

  type raw_chunk_span = {
    chunkOff : int,
    tag : string,
    dataOff : int,
    dataLen : int,
    nextOff : int
  }

  fun readChunkSpan (bytes : Word8Vector.vector, off : int) : raw_chunk_span =
    let
      val total = Word8Vector.length bytes
      val () =
        if total - off < 12 then
          fail (TruncatedData, SOME off, "truncated PNG chunk header")
        else ()
      val lenW = u32beW (bytes, off)
      val () =
        if Word32.> (lenW, 0wx7FFFFFFF) then
          fail (InvalidChunk, SOME off, "PNG chunk length exceeds 2^31 - 1")
        else ()
      val len = Word32.toInt lenW
      val () =
        if len > total - off - 12 then
          fail (TruncatedData, SOME off, "truncated PNG chunk payload or CRC")
        else ()
      val t0 = u8 (bytes, off + 4)
      val t1 = u8 (bytes, off + 5)
      val t2 = u8 (bytes, off + 6)
      val t3 = u8 (bytes, off + 7)
      val () =
        if isAsciiLetter t0 andalso isAsciiLetter t1
           andalso isAsciiLetter t2 andalso isAsciiLetter t3
        then ()
        else fail (InvalidChunk, SOME (off + 4), "chunk type contains non-ASCII-letter byte")
      val tag =
        String.implode [Char.chr t0, Char.chr t1, Char.chr t2, Char.chr t3]
      val crcStored = u32beW (bytes, off + 8 + len)
      val crcCalc =
        Crc32.finish (Crc32.updateSlice (
          Crc32.init,
          Word8VectorSlice.slice (bytes, off + 4, SOME (4 + len))))
      val () =
        if crcStored <> crcCalc then
          fail (BadCrc, SOME (off + 8 + len),
                "CRC-32 mismatch in " ^ tag ^ " chunk")
        else ()
    in
      {
        chunkOff = off,
        tag = tag,
        dataOff = off + 8,
        dataLen = len,
        nextOff = off + 12 + len
      }
    end

  fun parseIhdrSpan (bytes : Word8Vector.vector, sp : raw_chunk_span) : header_info =
    let
      val off = #chunkOff sp
      val d = #dataOff sp
      val () =
        if #tag sp <> "IHDR" then
          fail (InvalidHeader, SOME off, "first PNG chunk must be IHDR, found " ^ #tag sp)
        else ()
      val () =
        if #dataLen sp <> 13 then
          fail (InvalidHeader, SOME off, "IHDR chunk length must be 13")
        else ()
      val w = u32be31 (bytes, d, InvalidHeader, "IHDR width exceeds 2^31 - 1")
      val h = u32be31 (bytes, d + 4, InvalidHeader, "IHDR height exceeds 2^31 - 1")
      val () =
        if w < 1 orelse h < 1 then
          fail (InvalidHeader, SOME d, "IHDR width and height must be positive")
        else ()
      val bd = u8 (bytes, d + 8)
      val ct = u8 (bytes, d + 9)
      val comp = u8 (bytes, d + 10)
      val filt = u8 (bytes, d + 11)
      val interl = u8 (bytes, d + 12)
      val () =
        if isValidColorDepth (ct, bd) then ()
        else fail (InvalidHeader, SOME (d + 8),
                   "illegal IHDR (colorType=" ^ Int.toString ct ^ ", bitDepth=" ^ Int.toString bd ^ ")")
      val () =
        if comp = 0 then ()
        else fail (InvalidHeader, SOME (d + 10), "unsupported IHDR compression method")
      val () =
        if filt = 0 then ()
        else fail (InvalidHeader, SOME (d + 11), "unsupported IHDR filter method")
      val () =
        if interl = 0 orelse interl = 1 then ()
        else fail (InvalidHeader, SOME (d + 12), "unsupported IHDR interlace method")
    in
      {
        width = w,
        height = h,
        bitDepth = bd,
        colorType = ct,
        interlaced = (interl = 1)
      }
    end

  fun inspectHeader (bytes : Word8Vector.vector) : header_info =
    let
      val () = checkSignature bytes
      val sp = readChunkSpan (bytes, 8)
    in
      parseIhdrSpan (bytes, sp)
    end

  (* ---- Bounded ZLIB helper ---- *)

  fun inflateBounded (maxOut : int, compressed : Word8Vector.vector, off : int option) : Word8Vector.vector =
    if maxOut < 0 then
      fail (LimitExceeded, off, "decompression limit exceeded")
    else
      Zlib.decompressWithLimit (SOME maxOut) compressed
      handle Deflate.CompressError {code, message, ...} =>
        if code = "OUTPUT-LIMIT" then
          fail (LimitExceeded, off, "ZLIB stream exceeded output limit: " ^ message)
        else
          fail (InvalidZlib, off, "ZLIB decompression failed: " ^ message)

  (* ---- Full chunk stream parser ---- *)

  type parsed_stream = {
    header : header_info,
    plte : Word8Vector.vector option,
    trnsPalette : Word8Vector.vector option,
    idatChunks : Word8VectorSlice.slice list,
    metadata : metadata,
    actl : {numFrames : int, numPlays : int} option,
    defaultFctl : frame_control option,
    postFrames : {control : frame_control, fdatChunks : Word8VectorSlice.slice list} list
  }

  fun parseIntent (b : int, off : int) : Icc.rendering_intent =
    case b of
      0 => Icc.Perceptual
    | 1 => Icc.RelativeColorimetric
    | 2 => Icc.Saturation
    | 3 => Icc.AbsoluteColorimetric
    | _ => fail (InvalidChunk, SOME off, "invalid sRGB rendering intent")

  fun intentToByte (intent : Icc.rendering_intent) : Word8.word =
    case intent of
      Icc.Perceptual => 0w0
    | Icc.RelativeColorimetric => 0w1
    | Icc.Saturation => 0w2
    | Icc.AbsoluteColorimetric => 0w3

  fun parseDispose (b : int, off : int) : dispose_op =
    case b of
      0 => DisposeNone
    | 1 => DisposeBackground
    | 2 => DisposePrevious
    | _ => fail (InvalidApng, SOME off, "invalid APNG fcTL dispose_op")

  fun disposeToByte (d : dispose_op) : Word8.word =
    case d of
      DisposeNone => 0w0
    | DisposeBackground => 0w1
    | DisposePrevious => 0w2

  fun parseBlend (b : int, off : int) : blend_op =
    case b of
      0 => BlendSource
    | 1 => BlendOver
    | _ => fail (InvalidApng, SOME off, "invalid APNG fcTL blend_op")

  fun blendToByte (b : blend_op) : Word8.word =
    case b of
      BlendSource => 0w0
    | BlendOver => 0w1

  fun parseFctlPayload (bytes : Word8Vector.vector, d : int, len : int, off : int,
                        hdr : header_info, lim : limits, expectedSeq : int) : frame_control =
    let
      val () =
        if len <> 26 then
          fail (InvalidApng, SOME off, "fcTL chunk length must be 26")
        else ()
      val seqNum = u32be31 (bytes, d, InvalidApng, "fcTL sequence_number out of range")
      val () =
        if seqNum <> expectedSeq then
          fail (InvalidApng, SOME d,
                "APNG sequence_number mismatch: expected " ^ Int.toString expectedSeq
                ^ ", got " ^ Int.toString seqNum)
        else ()
      val w = u32be31 (bytes, d + 4, InvalidApng, "fcTL width out of range")
      val h = u32be31 (bytes, d + 8, InvalidApng, "fcTL height out of range")
      val xOff = u32be31 (bytes, d + 12, InvalidApng, "fcTL x_offset out of range")
      val yOff = u32be31 (bytes, d + 16, InvalidApng, "fcTL y_offset out of range")
      val () =
        if w < 1 orelse h < 1 then
          fail (InvalidApng, SOME (d + 4), "fcTL width and height must be positive")
        else ()
      val () =
        if xOff < 0 orelse yOff < 0
           orelse w > #width hdr - xOff
           orelse h > #height hdr - yOff
        then
          fail (InvalidApng, SOME (d + 4), "fcTL sub-frame extends outside IHDR canvas")
        else ()
      val () = checkDimensionLimits (lim, w, h, SOME (d + 4), "fcTL sub-frame")
      val delayNum = u16be (bytes, d + 20)
      val delayDen = u16be (bytes, d + 22)
      val dispose = parseDispose (u8 (bytes, d + 24), d + 24)
      val blend = parseBlend (u8 (bytes, d + 25), d + 25)
    in
      {
        seqNum = seqNum,
        width = w,
        height = h,
        xOffset = xOff,
        yOffset = yOff,
        delayNum = delayNum,
        delayDen = delayDen,
        dispose = dispose,
        blend = blend
      }
    end

  fun parseStreamEx (lim : limits, bytes : Word8Vector.vector, checkApngFrames : bool) : parsed_stream =
    let
      val total = Word8Vector.length bytes
      val () = checkSignature bytes
      val ihdrSpan = readChunkSpan (bytes, 8)
      val hdr = parseIhdrSpan (bytes, ihdrSpan)
      val () = checkDimensionLimits (lim, #width hdr, #height hdr, SOME 8, "IHDR image")
      val ct = #colorType hdr
      val bd = #bitDepth hdr

      val metaBudget = #maxMetadataBytes lim
      val metaUsed = ref 0
      val ancillaryCount = ref 0
      val maxAncillaryChunks = 4096
      val emptyDataChunks = ref 0
      val maxEmptyDataChunks = 4096
      val dataChunkCount = ref 0
      val maxDataChunks = 131072
      fun countAncillary (off : int) : unit =
        (ancillaryCount := !ancillaryCount + 1;
         if !ancillaryCount > maxAncillaryChunks then
           fail (LimitExceeded, SOME off, "ancillary PNG chunk count exceeds limit")
         else ())
      fun countDataChunk (payloadLen : int, off : int) : unit =
        (dataChunkCount := !dataChunkCount + 1;
         if !dataChunkCount > maxDataChunks then
           fail (LimitExceeded, SOME off, "PNG data chunk count exceeds limit")
         else if payloadLen = 0 then
           (emptyDataChunks := !emptyDataChunks + 1;
            if !emptyDataChunks > maxEmptyDataChunks then
              fail (LimitExceeded, SOME off, "empty PNG data chunk count exceeds limit")
            else ())
         else ())
      fun chargeMeta (n : int, off : int) : unit =
        if metaBudget < 0 orelse n > metaBudget - !metaUsed then
          fail (LimitExceeded, SOME off,
                "ancillary metadata bytes exceed maxMetadataBytes " ^ Int.toString metaBudget)
        else
          metaUsed := !metaUsed + n

      val seenPlte = ref false
      val plteOpt : Word8Vector.vector option ref = ref NONE
      val plteEntries = ref 0

      val seenTrns = ref false
      val trnsPalOpt : Word8Vector.vector option ref = ref NONE
      val trnsKeyOpt : transparency_key option ref = ref NONE

      val seenIdat = ref false
      val idatDone = ref false
      val idatRev : Word8VectorSlice.slice list ref = ref []

      val cicpOpt : cicp option ref = ref NONE
      val iccpOpt : {name : string, profile : Icc.profile} option ref = ref NONE
      val srgbOpt : Icc.rendering_intent option ref = ref NONE
      val chrmOpt : Image.chromaticities option ref = ref NONE
      val gammaOpt : real option ref = ref NONE
      val seenGamma = ref false
      val mdcvOpt : mdcv option ref = ref NONE
      val clliOpt : clli option ref = ref NONE
      val exifOpt : Exif.t option ref = ref NONE
      val physOpt : phys option ref = ref NONE
      val timeOpt : time_stamp option ref = ref NONE
      val sbitOpt : sbit option ref = ref NONE
      val bkgdOpt : background option ref = ref NONE
      val textsRev : text_chunk list ref = ref []
      val rawRev : raw_chunk list ref = ref []

      val actlOpt : {numFrames : int, numPlays : int} option ref = ref NONE
      val apngSeq = ref 0
      val fctlCount = ref 0
      val defaultFctlOpt : frame_control option ref = ref NONE
      val currentPostFctl : (frame_control * Word8VectorSlice.slice list) option ref = ref NONE
      val postFramesRev : {control : frame_control, fdatChunks : Word8VectorSlice.slice list} list ref = ref []

      fun flushPostFrame (off : int) : unit =
        case !currentPostFctl of
          NONE => ()
        | SOME (fc, fdatsRev) =>
            if null fdatsRev then
              fail (InvalidApng, SOME off, "APNG fcTL after IDAT has no matching fdAT chunks")
            else
              (postFramesRev := {control = fc, fdatChunks = List.rev fdatsRev} :: !postFramesRev;
               currentPostFctl := NONE)

      fun flushNonEmptyPostFrame () : unit =
        case !currentPostFctl of
          SOME (fc, x :: xs) =>
            (postFramesRev := {control = fc, fdatChunks = List.rev (x :: xs)} :: !postFramesRev;
             currentPostFctl := NONE)
        | _ => ()

      fun maxPlteEntries () : int =
        if bd >= 8 then 256
        else Word.toInt (Word.<< (0w1, Word.fromInt bd))

      fun loop (off : int) : unit =
        if off >= total then
          fail (TruncatedData, SOME off, "missing terminating IEND chunk")
        else
          let
            val sp = readChunkSpan (bytes, off)
            val tag = #tag sp
            val d = #dataOff sp
            val len = #dataLen sp
            val () =
              if tag <> "IDAT" andalso !seenIdat then idatDone := true
              else ()
            val () =
              if tag <> "fdAT" andalso tag <> "fcTL" andalso tag <> "IEND" then
                flushNonEmptyPostFrame ()
              else ()
          in
            case tag of
              "IHDR" =>
                fail (InvalidOrder, SOME off, "duplicate IHDR chunk")

            | "IEND" =>
                let
                  val () =
                    if len <> 0 then
                      fail (InvalidChunk, SOME off, "IEND chunk must have length 0")
                    else ()
                  val () =
                    if not (!seenIdat) then
                      fail (InvalidOrder, SOME off, "PNG stream has no IDAT chunk")
                    else ()
                  val () =
                    if ct = 3 andalso not (!seenPlte) then
                      fail (InvalidPalette, SOME off, "indexed PNG missing required PLTE chunk")
                    else ()
                  val () =
                    if #nextOff sp < total then
                      fail (InvalidOrder, SOME (#nextOff sp), "trailing data after IEND chunk")
                    else ()
                  val () =
                    if checkApngFrames then
                      (flushPostFrame off;
                       case !actlOpt of
                         NONE => ()
                       | SOME {numFrames, ...} =>
                           let
                             val totalFrames =
                               (if Option.isSome (!defaultFctlOpt) then 1 else 0)
                               + List.length (!postFramesRev)
                           in
                             if totalFrames <> numFrames then
                               fail (InvalidApng, SOME off,
                                     "APNG frame count mismatch: acTL declared "
                                     ^ Int.toString numFrames ^ ", found " ^ Int.toString totalFrames)
                             else ()
                           end)
                    else ()
                in
                  ()
                end

            | "PLTE" =>
                let
                  val () =
                    if !seenPlte then fail (InvalidOrder, SOME off, "duplicate PLTE chunk")
                    else if !seenIdat then fail (InvalidOrder, SOME off, "PLTE chunk after IDAT")
                    else if !seenTrns orelse Option.isSome (!bkgdOpt) then
                      fail (InvalidOrder, SOME off, "PLTE chunk must precede tRNS and bKGD")
                    else if ct = 0 orelse ct = 4 then
                      fail (InvalidPalette, SOME off, "PLTE chunk is forbidden for grayscale PNG")
                    else ()
                  val entries = len div 3
                  val () =
                    if len = 0 orelse len mod 3 <> 0 orelse entries > maxPlteEntries () then
                      fail (InvalidPalette, SOME off,
                            "invalid PLTE length " ^ Int.toString len
                            ^ " for bitDepth " ^ Int.toString bd)
                    else ()
                  val () = seenPlte := true
                  val () = plteEntries := entries
                  val () = plteOpt := SOME (sliceVec (bytes, d, len))
                in
                  loop (#nextOff sp)
                end

            | "IDAT" =>
                let
                  val () =
                    if !idatDone then
                      fail (InvalidOrder, SOME off, "non-contiguous IDAT chunks")
                    else if ct = 3 andalso not (!seenPlte) then
                      fail (InvalidPalette, SOME off, "IDAT before required PLTE in indexed PNG")
                    else ()
                  val () = countDataChunk (len, off)
                  val () = seenIdat := true
                  val () = idatRev := Word8VectorSlice.slice (bytes, d, SOME len) :: !idatRev
                in
                  loop (#nextOff sp)
                end

            | "tRNS" =>
                let
                  val () =
                    if !seenTrns then fail (InvalidOrder, SOME off, "duplicate tRNS chunk")
                    else if !seenIdat then fail (InvalidOrder, SOME off, "tRNS chunk after IDAT")
                    else ()
                  val () =
                    case ct of
                      0 =>
                        if len <> 2 then
                          fail (InvalidChunk, SOME off, "tRNS for colorType 0 must have length 2")
                        else
                          trnsKeyOpt := SOME (TrnsGray (u16be (bytes, d)))
                    | 2 =>
                        if len <> 6 then
                          fail (InvalidChunk, SOME off, "tRNS for colorType 2 must have length 6")
                        else
                          trnsKeyOpt := SOME (TrnsRgb (u16be (bytes, d), u16be (bytes, d + 2), u16be (bytes, d + 4)))
                    | 3 =>
                        if not (!seenPlte) then
                          fail (InvalidOrder, SOME off, "tRNS before PLTE in indexed PNG")
                        else if len > !plteEntries then
                          fail (InvalidPalette, SOME off, "tRNS has more entries than PLTE")
                        else
                          trnsPalOpt := SOME (sliceVec (bytes, d, len))
                    | _ =>
                        fail (InvalidChunk, SOME off, "tRNS is forbidden for color types 4 and 6")
                  val () = seenTrns := true
                in
                  loop (#nextOff sp)
                end

            | "cICP" =>
                let
                  val () =
                    if Option.isSome (!cicpOpt) then fail (InvalidOrder, SOME off, "duplicate cICP chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "cICP chunk must appear before PLTE and IDAT")
                    else if len <> 4 then
                      fail (InvalidChunk, SOME off, "cICP chunk length must be 4")
                    else ()
                  val prim = u8 (bytes, d)
                  val trans = u8 (bytes, d + 1)
                  val mat = u8 (bytes, d + 2)
                  val full = u8 (bytes, d + 3)
                  val () =
                    if mat <> 0 then
                      fail (InvalidChunk, SOME (d + 2), "PNG-3 requires cICP matrix coefficients = 0")
                    else if full <> 0 andalso full <> 1 then
                      fail (InvalidChunk, SOME (d + 3), "cICP videoFullRangeFlag must be 0 or 1")
                    else ()
                  val () = cicpOpt := SOME {
                    primaries = prim,
                    transfer = trans,
                    matrix = mat,
                    fullRange = (full = 1)
                  }
                in
                  loop (#nextOff sp)
                end

            | "iCCP" =>
                let
                  val () =
                    if Option.isSome (!iccpOpt) then fail (InvalidOrder, SOME off, "duplicate iCCP chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "iCCP chunk must appear before PLTE and IDAT")
                    else ()
                  val () = chargeMeta (len, off)
                  val nulIdx =
                    case findNul (bytes, d, d + len) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "iCCP missing NUL terminator after profile name")
                  val nameLen = nulIdx - d
                  val () =
                    if not (validKeywordBytes (bytes, d, nameLen)) then
                      fail (InvalidChunk, SOME d, "invalid iCCP profile name")
                    else if nulIdx + 2 > d + len then
                      fail (InvalidChunk, SOME off, "truncated iCCP chunk")
                    else if u8 (bytes, nulIdx + 1) <> 0 then
                      fail (InvalidChunk, SOME (nulIdx + 1), "unsupported iCCP compression method")
                    else ()
                  val name = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, d, SOME nameLen))
                  val compStart = nulIdx + 2
                  val compLen = (d + len) - compStart
                  val rem = metaBudget - !metaUsed
                  val rawIcc = inflateBounded (rem, sliceVec (bytes, compStart, compLen), SOME compStart)
                  val () = chargeMeta (Word8Vector.length rawIcc, off)
                  val prof =
                    Icc.parse rawIcc
                    handle Icc.IccError {message, ...} =>
                      fail (InvalidChunk, SOME off, "invalid ICC profile in iCCP: " ^ message)
                  val () = iccpOpt := SOME {name = name, profile = prof}
                in
                  loop (#nextOff sp)
                end

            | "sRGB" =>
                let
                  val () =
                    if Option.isSome (!srgbOpt) then fail (InvalidOrder, SOME off, "duplicate sRGB chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "sRGB chunk must appear before PLTE and IDAT")
                    else if len <> 1 then
                      fail (InvalidChunk, SOME off, "sRGB chunk length must be 1")
                    else ()
                  val () = srgbOpt := SOME (parseIntent (u8 (bytes, d), d))
                in
                  loop (#nextOff sp)
                end

            | "cHRM" =>
                let
                  val () =
                    if Option.isSome (!chrmOpt) then fail (InvalidOrder, SOME off, "duplicate cHRM chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "cHRM chunk must appear before PLTE and IDAT")
                    else if len <> 32 then
                      fail (InvalidChunk, SOME off, "cHRM chunk length must be 32")
                    else ()
                  fun rd i = u32beReal (bytes, d + i * 4) / 100000.0
                  val () = chrmOpt := SOME {
                    wx = rd 0, wy = rd 1,
                    rx = rd 2, ry = rd 3,
                    gx = rd 4, gy = rd 5,
                    bx = rd 6, by = rd 7
                  }
                in
                  loop (#nextOff sp)
                end

            | "gAMA" =>
                let
                  val () =
                    if !seenGamma then fail (InvalidOrder, SOME off, "duplicate gAMA chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "gAMA chunk must appear before PLTE and IDAT")
                    else if len <> 4 then
                      fail (InvalidChunk, SOME off, "gAMA chunk length must be 4")
                    else ()
                  val g = u32beReal (bytes, d)
                  val () = seenGamma := true
                  val () =
                    if g > 0.0 then gammaOpt := SOME (g / 100000.0)
                    else ()
                in
                  loop (#nextOff sp)
                end

            | "mDCV" =>
                let
                  val () =
                    if Option.isSome (!mdcvOpt) then fail (InvalidOrder, SOME off, "duplicate mDCV chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "mDCV chunk must appear before PLTE and IDAT")
                    else if len <> 24 then
                      fail (InvalidChunk, SOME off, "mDCV chunk length must be 24")
                    else ()
                  fun c16 i = Real.fromInt (u16be (bytes, d + i * 2)) * 0.00002
                  val () = mdcvOpt := SOME {
                    rx = c16 0, ry = c16 1,
                    gx = c16 2, gy = c16 3,
                    bx = c16 4, by = c16 5,
                    wx = c16 6, wy = c16 7,
                    maxLuminance = u32beReal (bytes, d + 16) * 0.0001,
                    minLuminance = u32beReal (bytes, d + 20) * 0.0001
                  }
                in
                  loop (#nextOff sp)
                end

            | "cLLI" =>
                let
                  val () =
                    if Option.isSome (!clliOpt) then fail (InvalidOrder, SOME off, "duplicate cLLI chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "cLLI chunk must appear before PLTE and IDAT")
                    else if len <> 8 then
                      fail (InvalidChunk, SOME off, "cLLI chunk length must be 8")
                    else ()
                  val () = clliOpt := SOME {
                    maxCll = u32beReal (bytes, d) * 0.0001,
                    maxFall = u32beReal (bytes, d + 4) * 0.0001
                  }
                in
                  loop (#nextOff sp)
                end

            | "eXIf" =>
                let
                  val () =
                    if Option.isSome (!exifOpt) then fail (InvalidOrder, SOME off, "duplicate eXIf chunk")
                    else ()
                  val () = chargeMeta (len, off)
                  val payload = sliceVec (bytes, d, len)
                  val ex =
                    Exif.parse payload
                    handle Exif.ExifError {message, ...} =>
                      fail (InvalidChunk, SOME off, "invalid Exif payload in eXIf: " ^ message)
                  val () = exifOpt := SOME ex
                in
                  loop (#nextOff sp)
                end

            | "pHYs" =>
                let
                  val () =
                    if Option.isSome (!physOpt) then fail (InvalidOrder, SOME off, "duplicate pHYs chunk")
                    else if !seenIdat then fail (InvalidOrder, SOME off, "pHYs chunk after IDAT")
                    else if len <> 9 then fail (InvalidChunk, SOME off, "pHYs chunk length must be 9")
                    else ()
                  val xpu = u32be31 (bytes, d, InvalidChunk, "pHYs xPerUnit out of range")
                  val ypu = u32be31 (bytes, d + 4, InvalidChunk, "pHYs yPerUnit out of range")
                  val unit = u8 (bytes, d + 8)
                  val () =
                    if unit <> 0 andalso unit <> 1 then
                      fail (InvalidChunk, SOME (d + 8), "pHYs unit specifier must be 0 or 1")
                    else ()
                  val () = physOpt := SOME {xPerUnit = xpu, yPerUnit = ypu, meterUnit = (unit = 1)}
                in
                  loop (#nextOff sp)
                end

            | "tIME" =>
                let
                  val () =
                    if Option.isSome (!timeOpt) then fail (InvalidOrder, SOME off, "duplicate tIME chunk")
                    else if len <> 7 then fail (InvalidChunk, SOME off, "tIME chunk length must be 7")
                    else ()
                  val yr = u16be (bytes, d)
                  val mo = u8 (bytes, d + 2)
                  val dy = u8 (bytes, d + 3)
                  val hr = u8 (bytes, d + 4)
                  val mi = u8 (bytes, d + 5)
                  val sc = u8 (bytes, d + 6)
                  val () =
                    if mo < 1 orelse mo > 12 orelse dy < 1 orelse dy > 31
                       orelse hr > 23 orelse mi > 59 orelse sc > 60
                    then fail (InvalidChunk, SOME d, "tIME field out of range")
                    else ()
                  val () = timeOpt := SOME {
                    year = yr, month = mo, day = dy,
                    hour = hr, minute = mi, second = sc
                  }
                in
                  loop (#nextOff sp)
                end

            | "sBIT" =>
                let
                  val () =
                    if Option.isSome (!sbitOpt) then fail (InvalidOrder, SOME off, "duplicate sBIT chunk")
                    else if !seenPlte orelse !seenIdat then
                      fail (InvalidOrder, SOME off, "sBIT chunk must appear before PLTE and IDAT")
                    else ()
                  val expectedLen =
                    case ct of
                      0 => 1
                    | 2 => 3
                    | 3 => 3
                    | 4 => 2
                    | 6 => 4
                    | _ => 0
                  val maxBits = if ct = 3 then 8 else bd
                  val () =
                    if len <> expectedLen then
                      fail (InvalidChunk, SOME off, "sBIT length mismatch for colorType")
                    else ()
                  val chans = Vector.tabulate (len, fn i =>
                    let val b = u8 (bytes, d + i)
                    in
                      if b < 1 orelse b > maxBits then
                        fail (InvalidChunk, SOME (d + i), "sBIT channel value out of range")
                      else b
                    end)
                  val () = sbitOpt := SOME {channels = chans}
                in
                  loop (#nextOff sp)
                end

            | "bKGD" =>
                let
                  val () =
                    if Option.isSome (!bkgdOpt) then fail (InvalidOrder, SOME off, "duplicate bKGD chunk")
                    else if !seenIdat then fail (InvalidOrder, SOME off, "bKGD chunk after IDAT")
                    else ()
                  val bg =
                    case ct of
                      0 =>
                        if len <> 2 then fail (InvalidChunk, SOME off, "bKGD for gray must have length 2")
                        else BgGray (u16be (bytes, d))
                    | 4 =>
                        if len <> 2 then fail (InvalidChunk, SOME off, "bKGD for gray-alpha must have length 2")
                        else BgGray (u16be (bytes, d))
                    | 2 =>
                        if len <> 6 then fail (InvalidChunk, SOME off, "bKGD for RGB must have length 6")
                        else BgRgb (u16be (bytes, d), u16be (bytes, d + 2), u16be (bytes, d + 4))
                    | 6 =>
                        if len <> 6 then fail (InvalidChunk, SOME off, "bKGD for RGBA must have length 6")
                        else BgRgb (u16be (bytes, d), u16be (bytes, d + 2), u16be (bytes, d + 4))
                    | 3 =>
                        if not (!seenPlte) then fail (InvalidOrder, SOME off, "bKGD before PLTE in indexed PNG")
                        else if len <> 1 then fail (InvalidChunk, SOME off, "bKGD for indexed must have length 1")
                        else
                          let val idx = u8 (bytes, d)
                          in
                            if idx >= !plteEntries then
                              fail (InvalidPalette, SOME d, "bKGD palette index out of range")
                            else BgIndexed idx
                          end
                    | _ => fail (InvalidChunk, SOME off, "invalid colorType for bKGD")
                  val () = bkgdOpt := SOME bg
                in
                  loop (#nextOff sp)
                end

            | "tEXt" =>
                let
                  val () = countAncillary off
                  val () = chargeMeta (len, off)
                  val nulIdx =
                    case findNul (bytes, d, d + len) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "tEXt missing NUL separator")
                  val kwLen = nulIdx - d
                  val () =
                    if not (validKeywordBytes (bytes, d, kwLen)) then
                      fail (InvalidChunk, SOME d, "invalid tEXt keyword")
                    else ()
                  val kw = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, d, SOME kwLen))
                  val txtStart = nulIdx + 1
                  val txt = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, txtStart, SOME ((d + len) - txtStart)))
                  val () = textsRev := {
                    keyword = kw,
                    text = txt,
                    compressed = false,
                    languageTag = NONE,
                    translatedKeyword = NONE
                  } :: !textsRev
                in
                  loop (#nextOff sp)
                end

            | "zTXt" =>
                let
                  val () = countAncillary off
                  val () = chargeMeta (len, off)
                  val nulIdx =
                    case findNul (bytes, d, d + len) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "zTXt missing NUL separator")
                  val kwLen = nulIdx - d
                  val () =
                    if not (validKeywordBytes (bytes, d, kwLen)) then
                      fail (InvalidChunk, SOME d, "invalid zTXt keyword")
                    else if nulIdx + 2 > d + len then
                      fail (InvalidChunk, SOME off, "truncated zTXt chunk")
                    else if u8 (bytes, nulIdx + 1) <> 0 then
                      fail (InvalidChunk, SOME (nulIdx + 1), "unsupported zTXt compression method")
                    else ()
                  val kw = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, d, SOME kwLen))
                  val compStart = nulIdx + 2
                  val compLen = (d + len) - compStart
                  val rem = metaBudget - !metaUsed
                  val inflated = inflateBounded (rem, sliceVec (bytes, compStart, compLen), SOME compStart)
                  val () = chargeMeta (Word8Vector.length inflated, off)
                  val txt = Byte.bytesToString inflated
                  val () = textsRev := {
                    keyword = kw,
                    text = txt,
                    compressed = true,
                    languageTag = NONE,
                    translatedKeyword = NONE
                  } :: !textsRev
                in
                  loop (#nextOff sp)
                end

            | "iTXt" =>
                let
                  val () = countAncillary off
                  val () = chargeMeta (len, off)
                  val stop = d + len
                  val nul1 =
                    case findNul (bytes, d, stop) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "iTXt missing NUL after keyword")
                  val kwLen = nul1 - d
                  val () =
                    if not (validKeywordBytes (bytes, d, kwLen)) then
                      fail (InvalidChunk, SOME d, "invalid iTXt keyword")
                    else if nul1 + 3 > stop then
                      fail (InvalidChunk, SOME off, "truncated iTXt header")
                    else ()
                  val compFlag = u8 (bytes, nul1 + 1)
                  val compMethod = u8 (bytes, nul1 + 2)
                  val () =
                    if compFlag <> 0 andalso compFlag <> 1 then
                      fail (InvalidChunk, SOME (nul1 + 1), "invalid iTXt compression flag")
                    else if compFlag = 1 andalso compMethod <> 0 then
                      fail (InvalidChunk, SOME (nul1 + 2), "unsupported iTXt compression method")
                    else ()
                  val langStart = nul1 + 3
                  val nul2 =
                    case findNul (bytes, langStart, stop) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "iTXt missing NUL after language tag")
                  val transStart = nul2 + 1
                  val nul3 =
                    case findNul (bytes, transStart, stop) of
                      SOME i => i
                    | NONE => fail (InvalidChunk, SOME off, "iTXt missing NUL after translated keyword")
                  val kw = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, d, SOME kwLen))
                  val langTag = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, langStart, SOME (nul2 - langStart)))
                  val transKw = Byte.unpackStringVec (Word8VectorSlice.slice (bytes, transStart, SOME (nul3 - transStart)))
                  val txtStart = nul3 + 1
                  val txtLen = stop - txtStart
                  val txt =
                    if compFlag = 0 then
                      Byte.unpackStringVec (Word8VectorSlice.slice (bytes, txtStart, SOME txtLen))
                    else
                      let
                        val rem = metaBudget - !metaUsed
                        val inflated = inflateBounded (rem, sliceVec (bytes, txtStart, txtLen), SOME txtStart)
                        val () = chargeMeta (Word8Vector.length inflated, off)
                      in
                        Byte.bytesToString inflated
                      end
                  val () = textsRev := {
                    keyword = kw,
                    text = txt,
                    compressed = (compFlag = 1),
                    languageTag = SOME langTag,
                    translatedKeyword = SOME transKw
                  } :: !textsRev
                in
                  loop (#nextOff sp)
                end

            | "acTL" =>
                let
                  val () =
                    if Option.isSome (!actlOpt) then fail (InvalidApng, SOME off, "duplicate acTL chunk")
                    else if !seenIdat then fail (InvalidApng, SOME off, "acTL chunk must appear before IDAT")
                    else if len <> 8 then fail (InvalidApng, SOME off, "acTL chunk length must be 8")
                    else ()
                  val numFrames = u32be31 (bytes, d, InvalidApng, "acTL num_frames out of range")
                  val numPlays = u32be31 (bytes, d + 4, InvalidApng, "acTL num_plays out of range")
                  val () =
                    if numFrames < 1 then
                      fail (InvalidApng, SOME d, "acTL num_frames must be >= 1")
                    else if numFrames > #maxFrames lim then
                      fail (LimitExceeded, SOME d,
                            "APNG num_frames " ^ Int.toString numFrames
                            ^ " exceeds maxFrames " ^ Int.toString (#maxFrames lim))
                    else ()
                  val () = actlOpt := SOME {numFrames = numFrames, numPlays = numPlays}
                in
                  loop (#nextOff sp)
                end

            | "fcTL" =>
                let
                  val actl =
                    case !actlOpt of
                      SOME a => a
                    | NONE => fail (InvalidApng, SOME off, "fcTL chunk appeared without preceding acTL")
                  val () =
                    if !fctlCount >= #numFrames actl then
                      fail (InvalidApng, SOME off, "more fcTL chunks than acTL num_frames")
                    else ()
                  val fc = parseFctlPayload (bytes, d, len, off, hdr, lim, !apngSeq)
                  val () = apngSeq := !apngSeq + 1
                  val () = fctlCount := !fctlCount + 1
                  val () =
                    if not (!seenIdat) then
                      if Option.isSome (!defaultFctlOpt) then
                        fail (InvalidApng, SOME off, "multiple fcTL chunks before IDAT")
                      else if #width fc <> #width hdr orelse #height fc <> #height hdr
                              orelse #xOffset fc <> 0 orelse #yOffset fc <> 0
                      then
                        fail (InvalidApng, SOME off,
                              "fcTL before IDAT must match full IHDR canvas dimensions at offset (0, 0)")
                      else
                        defaultFctlOpt := SOME fc
                    else
                      (flushPostFrame off;
                       currentPostFctl := SOME (fc, []))
                in
                  loop (#nextOff sp)
                end

            | "fdAT" =>
                let
                  val () =
                    if not (Option.isSome (!actlOpt)) then
                      fail (InvalidApng, SOME off, "fdAT chunk appeared without acTL")
                    else if not (!seenIdat) then
                      fail (InvalidApng, SOME off, "fdAT chunk appeared before IDAT")
                    else if len < 4 then
                      fail (InvalidApng, SOME off, "fdAT chunk shorter than 4-byte sequence_number")
                    else ()
                  val seqNum = u32be31 (bytes, d, InvalidApng, "fdAT sequence_number out of range")
                  val () =
                    if seqNum <> !apngSeq then
                      fail (InvalidApng, SOME d,
                            "APNG fdAT sequence_number mismatch: expected "
                            ^ Int.toString (!apngSeq) ^ ", got " ^ Int.toString seqNum)
                    else ()
                  val () = apngSeq := !apngSeq + 1
                  val () = countDataChunk (len - 4, off)
                  val payload = Word8VectorSlice.slice (bytes, d + 4, SOME (len - 4))
                  val () =
                    case !currentPostFctl of
                      NONE =>
                        fail (InvalidApng, SOME off, "fdAT chunk without preceding post-IDAT fcTL")
                    | SOME (fc, fdatsRev) =>
                        currentPostFctl := SOME (fc, payload :: fdatsRev)
                in
                  loop (#nextOff sp)
                end

            | _ =>
                if isCriticalTag tag then
                  fail (UnknownCriticalChunk, SOME off, "unknown critical PNG chunk: " ^ tag)
                else
                  let
                    val () = countAncillary off
                    val () = chargeMeta (len, off)
                    val () = rawRev := {tag = tag, data = sliceVec (bytes, d, len)} :: !rawRev
                  in
                    loop (#nextOff sp)
                  end
          end

      val () = loop (#nextOff ihdrSpan)
    in
      {
        header = hdr,
        plte = !plteOpt,
        trnsPalette = !trnsPalOpt,
        idatChunks = List.rev (!idatRev),
        metadata = {
          cicp = !cicpOpt,
          iccp = !iccpOpt,
          srgbIntent = !srgbOpt,
          chrm = !chrmOpt,
          gamma = !gammaOpt,
          mdcv = !mdcvOpt,
          clli = !clliOpt,
          exif = !exifOpt,
          phys = !physOpt,
          time = !timeOpt,
          sbit = !sbitOpt,
          background = !bkgdOpt,
          trnsKey = !trnsKeyOpt,
          texts = List.rev (!textsRev),
          rawChunks = List.rev (!rawRev)
        },
        actl = !actlOpt,
        defaultFctl = !defaultFctlOpt,
        postFrames = List.rev (!postFramesRev)
      }
    end

  fun parseStream (lim : limits, bytes : Word8Vector.vector) : parsed_stream =
    parseStreamEx (lim, bytes, true)

  fun parsePreIdatStream (lim : limits, bytes : Word8Vector.vector) : parsed_stream =
    parseStreamEx (lim, bytes, false)

  (* ---- Chunk serializers ---- *)

  fun makeChunk (tag : string, payload : Word8Vector.vector) : Word8Vector.vector =
    let
      val () =
        if validTag tag then ()
        else fail (InvalidChunk, NONE, "invalid PNG chunk tag: " ^ tag)
      val len = Word8Vector.length payload
      val () =
        if len > 2147483647 then
          fail (InvalidChunk, NONE, "PNG chunk payload exceeds 2^31 - 1 bytes")
        else ()
      val out = Word8Array.array (12 + len, 0w0)
      val () = setU32be (out, 0, len)
      val () = Word8Array.update (out, 4, Word8.fromInt (Char.ord (String.sub (tag, 0))))
      val () = Word8Array.update (out, 5, Word8.fromInt (Char.ord (String.sub (tag, 1))))
      val () = Word8Array.update (out, 6, Word8.fromInt (Char.ord (String.sub (tag, 2))))
      val () = Word8Array.update (out, 7, Word8.fromInt (Char.ord (String.sub (tag, 3))))
      val () = Word8Array.copyVec {src = payload, dst = out, di = 8}
      val crc0 = Crc32.update (Crc32.init, Byte.stringToBytes tag)
      val crc = Crc32.finish (Crc32.update (crc0, payload))
      val () = setU32beW (out, 8 + len, crc)
    in
      Word8Array.vector out
    end

  fun makeIhdrChunk ({width, height, bitDepth, colorType, interlaced} : header_info) : Word8Vector.vector =
    let
      val () =
        if width < 1 orelse width > 2147483647 orelse height < 1 orelse height > 2147483647 then
          fail (InvalidHeader, NONE, "PNG IHDR width and height must be in 1..2^31-1")
        else ()
      val a = Word8Array.array (13, 0w0)
      val () = setU32be (a, 0, width)
      val () = setU32be (a, 4, height)
      val () = Word8Array.update (a, 8, Word8.fromInt bitDepth)
      val () = Word8Array.update (a, 9, Word8.fromInt colorType)
      val () = Word8Array.update (a, 10, 0w0)
      val () = Word8Array.update (a, 11, 0w0)
      val () = Word8Array.update (a, 12, if interlaced then 0w1 else 0w0)
    in
      makeChunk ("IHDR", Word8Array.vector a)
    end

  fun makeIendChunk () : Word8Vector.vector =
    makeChunk ("IEND", Word8Vector.fromList [])

  fun makeCicpChunk ({primaries, transfer, matrix, fullRange} : cicp) : Word8Vector.vector =
    let
      val () =
        if primaries < 0 orelse primaries > 255
           orelse transfer < 0 orelse transfer > 255
           orelse matrix <> 0
        then fail (InvalidChunk, NONE, "invalid cICP fields (PNG-3 requires matrix = 0)")
        else ()
    in
      makeChunk ("cICP", Word8Vector.fromList [
        Word8.fromInt primaries,
        Word8.fromInt transfer,
        0w0,
        if fullRange then 0w1 else 0w0
      ])
    end

  fun makeIccpChunk (level : Deflate.level, {name, profile} : {name : string, profile : Icc.profile})
      : Word8Vector.vector =
    let
      val () =
        if validKeywordString name then ()
        else fail (InvalidChunk, NONE, "invalid iCCP profile name")
      val nameBytes = Byte.stringToBytes name
      val comp = Zlib.compress level (Icc.toBytes profile)
      val payload = Word8Vector.concat [nameBytes, Word8Vector.fromList [0w0, 0w0], comp]
    in
      makeChunk ("iCCP", payload)
    end

  fun makeSrgbChunk (intent : Icc.rendering_intent) : Word8Vector.vector =
    makeChunk ("sRGB", Word8Vector.fromList [intentToByte intent])

  fun makeChrmChunk ({wx, wy, rx, ry, gx, gy, bx, by} : Image.chromaticities) : Word8Vector.vector =
    let
      val a = Word8Array.array (32, 0w0)
      fun put (i, v) =
        setU32beW (a, i * 4, roundU32W (v * 100000.0, InvalidChunk, "invalid cHRM chromaticity"))
      val () = (put (0, wx); put (1, wy); put (2, rx); put (3, ry);
                put (4, gx); put (5, gy); put (6, bx); put (7, by))
    in
      makeChunk ("cHRM", Word8Array.vector a)
    end

  fun makeGamaChunk (g : real) : Word8Vector.vector =
    let
      val () =
        if not (Real.isFinite g) orelse g <= 0.0 then
          fail (InvalidChunk, NONE, "gAMA value must be positive and finite")
        else ()
      val w = roundU32W (g * 100000.0, InvalidChunk, "invalid gAMA value")
      val () =
        if w = 0w0 then
          fail (InvalidChunk, NONE, "gAMA value underflows to zero")
        else ()
      val a = Word8Array.array (4, 0w0)
      val () = setU32beW (a, 0, w)
    in
      makeChunk ("gAMA", Word8Array.vector a)
    end

  fun makeMdcvChunk (m : mdcv) : Word8Vector.vector =
    let
      val a = Word8Array.array (24, 0w0)
      fun putC (i, v) =
        setU16be (a, i * 2, roundU16 (v * 50000.0, InvalidChunk, "invalid mDCV chromaticity"))
      val () = (putC (0, #rx m); putC (1, #ry m);
                putC (2, #gx m); putC (3, #gy m);
                putC (4, #bx m); putC (5, #by m);
                putC (6, #wx m); putC (7, #wy m))
      val () = setU32beW (a, 16, roundU32W (#maxLuminance m * 10000.0, InvalidChunk, "invalid mDCV maxLuminance"))
      val () = setU32beW (a, 20, roundU32W (#minLuminance m * 10000.0, InvalidChunk, "invalid mDCV minLuminance"))
    in
      makeChunk ("mDCV", Word8Array.vector a)
    end

  fun makeClliChunk ({maxCll, maxFall} : clli) : Word8Vector.vector =
    let
      val a = Word8Array.array (8, 0w0)
      val () = setU32beW (a, 0, roundU32W (maxCll * 10000.0, InvalidChunk, "invalid cLLI maxCll"))
      val () = setU32beW (a, 4, roundU32W (maxFall * 10000.0, InvalidChunk, "invalid cLLI maxFall"))
    in
      makeChunk ("cLLI", Word8Array.vector a)
    end

  fun makeExifChunk (ex : Exif.t) : Word8Vector.vector =
    makeChunk ("eXIf", Exif.toBytes (Exif.byteOrder ex) ex)

  fun makePhysChunk ({xPerUnit, yPerUnit, meterUnit} : phys) : Word8Vector.vector =
    let
      val () =
        if xPerUnit < 0 orelse xPerUnit > 2147483647
           orelse yPerUnit < 0 orelse yPerUnit > 2147483647
        then fail (InvalidChunk, NONE, "pHYs pixels per unit out of range")
        else ()
      val a = Word8Array.array (9, 0w0)
      val () = setU32be (a, 0, xPerUnit)
      val () = setU32be (a, 4, yPerUnit)
      val () = Word8Array.update (a, 8, if meterUnit then 0w1 else 0w0)
    in
      makeChunk ("pHYs", Word8Array.vector a)
    end

  fun makeTimeChunk ({year, month, day, hour, minute, second} : time_stamp) : Word8Vector.vector =
    let
      val () =
        if year < 0 orelse year > 65535 orelse month < 1 orelse month > 12
           orelse day < 1 orelse day > 31 orelse hour < 0 orelse hour > 23
           orelse minute < 0 orelse minute > 59 orelse second < 0 orelse second > 60
        then fail (InvalidChunk, NONE, "tIME fields out of range")
        else ()
      val a = Word8Array.array (7, 0w0)
      val () = setU16be (a, 0, year)
      val () = Word8Array.update (a, 2, Word8.fromInt month)
      val () = Word8Array.update (a, 3, Word8.fromInt day)
      val () = Word8Array.update (a, 4, Word8.fromInt hour)
      val () = Word8Array.update (a, 5, Word8.fromInt minute)
      val () = Word8Array.update (a, 6, Word8.fromInt second)
    in
      makeChunk ("tIME", Word8Array.vector a)
    end

  fun makeSbitChunkOpt (ct : int, bd : int, {channels} : sbit) : Word8Vector.vector option =
    let
      val expectedLen =
        case ct of
          0 => 1 | 2 => 3 | 3 => 3 | 4 => 2 | 6 => 4 | _ => 0
      val maxBits = if ct = 3 then 8 else bd
      val len = Vector.length channels
      val valid =
        len = expectedLen
        andalso Vector.all (fn b => b >= 1 andalso b <= maxBits) channels
    in
      if not valid then NONE
      else
        SOME (makeChunk ("sBIT", Word8Vector.tabulate (len, fn i =>
          Word8.fromInt (Vector.sub (channels, i)))))
    end

  fun makeBkgdChunkOpt (ct : int, plteCount : int, bg : background) : Word8Vector.vector option =
    case (ct, bg) of
      (0, BgGray g) =>
        let val a = Word8Array.array (2, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, g))); SOME (makeChunk ("bKGD", Word8Array.vector a)) end
    | (4, BgGray g) =>
        let val a = Word8Array.array (2, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, g))); SOME (makeChunk ("bKGD", Word8Array.vector a)) end
    | (2, BgRgb (r, g, b)) =>
        let val a = Word8Array.array (6, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, r)));
           setU16be (a, 2, Int.max (0, Int.min (65535, g)));
           setU16be (a, 4, Int.max (0, Int.min (65535, b)));
           SOME (makeChunk ("bKGD", Word8Array.vector a))
        end
    | (6, BgRgb (r, g, b)) =>
        let val a = Word8Array.array (6, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, r)));
           setU16be (a, 2, Int.max (0, Int.min (65535, g)));
           setU16be (a, 4, Int.max (0, Int.min (65535, b)));
           SOME (makeChunk ("bKGD", Word8Array.vector a))
        end
    | (3, BgIndexed idx) =>
        if idx >= 0 andalso idx < plteCount then
          SOME (makeChunk ("bKGD", Word8Vector.fromList [Word8.fromInt idx]))
        else NONE
    | _ => NONE

  fun makeTrnsKeyChunkOpt (ct : int, key : transparency_key) : Word8Vector.vector option =
    case (ct, key) of
      (0, TrnsGray g) =>
        let val a = Word8Array.array (2, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, g))); SOME (makeChunk ("tRNS", Word8Array.vector a)) end
    | (2, TrnsRgb (r, g, b)) =>
        let val a = Word8Array.array (6, 0w0)
        in setU16be (a, 0, Int.max (0, Int.min (65535, r)));
           setU16be (a, 2, Int.max (0, Int.min (65535, g)));
           setU16be (a, 4, Int.max (0, Int.min (65535, b)));
           SOME (makeChunk ("tRNS", Word8Array.vector a))
        end
    | _ => NONE

  fun makeTextChunk (level : Deflate.level, tc : text_chunk) : Word8Vector.vector =
    let
      val kw = #keyword tc
      val () =
        if validKeywordString kw then ()
        else fail (InvalidChunk, NONE, "invalid PNG text chunk keyword: " ^ kw)
      val kwBytes = Byte.stringToBytes kw
      val txtBytes = Byte.stringToBytes (#text tc)
    in
      case (#languageTag tc, #translatedKeyword tc) of
        (NONE, NONE) =>
          if #compressed tc then
            let val comp = Zlib.compress level txtBytes
            in makeChunk ("zTXt", Word8Vector.concat [kwBytes, Word8Vector.fromList [0w0, 0w0], comp]) end
          else
            makeChunk ("tEXt", Word8Vector.concat [kwBytes, Word8Vector.fromList [0w0], txtBytes])
      | (langOpt, transOpt) =>
          let
            val langStr = Option.getOpt (langOpt, "")
            val transStr = Option.getOpt (transOpt, "")
            fun hasNul (s : string) : bool =
              let
                val n = size s
                fun go i =
                  if i >= n then false
                  else if String.sub (s, i) = #"\000" then true
                  else go (i + 1)
              in go 0 end
            val () =
              if hasNul langStr orelse hasNul transStr then
                fail (InvalidChunk, NONE, "iTXt languageTag and translatedKeyword must not contain NUL bytes")
              else ()
            val langBytes = Byte.stringToBytes langStr
            val transBytes = Byte.stringToBytes transStr
            val (compFlag, bodyBytes) =
              if #compressed tc then (0w1, Zlib.compress level txtBytes)
              else (0w0, txtBytes)
          in
            makeChunk ("iTXt", Word8Vector.concat [
              kwBytes,
              Word8Vector.fromList [0w0, compFlag, 0w0],
              langBytes,
              Word8Vector.fromList [0w0],
              transBytes,
              Word8Vector.fromList [0w0],
              bodyBytes
            ])
          end
    end

  fun makeRawChunk ({tag, data} : raw_chunk) : Word8Vector.vector =
    if not (validTag tag) orelse isCriticalTag tag then
      fail (InvalidChunk, NONE, "rawChunk must have a valid ancillary 4-letter ASCII tag: " ^ tag)
    else
      makeChunk (tag, data)

  fun makeActlChunk (numFrames : int, numPlays : int) : Word8Vector.vector =
    let
      val a = Word8Array.array (8, 0w0)
      val () = setU32be (a, 0, numFrames)
      val () = setU32be (a, 4, numPlays)
    in
      makeChunk ("acTL", Word8Array.vector a)
    end

  fun makeFctlChunk (fc : frame_control) : Word8Vector.vector =
    let
      val a = Word8Array.array (26, 0w0)
      val () = setU32be (a, 0, #seqNum fc)
      val () = setU32be (a, 4, #width fc)
      val () = setU32be (a, 8, #height fc)
      val () = setU32be (a, 12, #xOffset fc)
      val () = setU32be (a, 16, #yOffset fc)
      val () = setU16be (a, 20, #delayNum fc)
      val () = setU16be (a, 22, #delayDen fc)
      val () = Word8Array.update (a, 24, disposeToByte (#dispose fc))
      val () = Word8Array.update (a, 25, blendToByte (#blend fc))
    in
      makeChunk ("fcTL", Word8Array.vector a)
    end

  fun makeFdatChunk (seqNum : int, data : Word8Vector.vector) : Word8Vector.vector =
    let
      val hdr = Word8Array.array (4, 0w0)
      val () = setU32be (hdr, 0, seqNum)
    in
      makeChunk ("fdAT", Word8Vector.concat [Word8Array.vector hdr, data])
    end

  fun splitIdatChunks (zdata : Word8Vector.vector) : Word8Vector.vector list =
    let
      val maxChunk = 1048576
      val n = Word8Vector.length zdata
      fun loop (off, acc) =
        if off >= n then
          if null acc then [makeChunk ("IDAT", Word8Vector.fromList [])]
          else List.rev acc
        else
          let
            val k = Int.min (maxChunk, n - off)
            val chunk = makeChunk ("IDAT", sliceVec (zdata, off, k))
          in
            loop (off + k, chunk :: acc)
          end
    in
      loop (0, [])
    end

  fun splitFdatChunks (startSeq : int, zdata : Word8Vector.vector)
      : Word8Vector.vector list * int =
    let
      val maxChunk = 1048576
      val n = Word8Vector.length zdata
      fun loop (off, seq, acc) =
        if off >= n then
          if null acc then ([makeFdatChunk (seq, Word8Vector.fromList [])], seq + 1)
          else (List.rev acc, seq)
        else
          let
            val k = Int.min (maxChunk, n - off)
            val chunk = makeFdatChunk (seq, sliceVec (zdata, off, k))
          in
            loop (off + k, seq + 1, chunk :: acc)
          end
    in
      loop (0, startSeq, [])
    end
end
