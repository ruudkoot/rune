(* ITU-T T.81 JPEG, JFIF 1.02, Exif APP1, multi-chunk ICC APP2, and Adobe APP14
   image codec.

   Supports SOF0 Baseline, SOF1 Extended 8/12-bit, SOF2 Progressive decode and
   encode, and SOF3 Lossless DPCM across RGB, YCbCr, inverted CMYK, and inverted
   YCCK. Provides O(1) header inspection, bounded decoding with pre-allocation
   limits, scaled 63-bit integer Loeffler-Ligtenberg-Moschytz and IEEE-754 float
   8x8 FDCT/IDCT, fancy triangle chroma upsampling, and 2-pass Annex K.2 16-bit
   length-limited optimal Huffman coding.

   Area: Graphics *)
signature JPEG =
sig
  (* ---- Types ---- *)

  (* ITU-T T.81 Huffman frame coding mode identified by the SOF marker. *)
  datatype mode =
      Baseline            (* SOF0 (0xC0): 8-bit baseline sequential DCT. *)
    | ExtendedSequential  (* SOF1 (0xC1): 8-bit or 12-bit extended sequential DCT. *)
    | Progressive         (* SOF2 (0xC2): 8-bit or 12-bit multi-scan progressive DCT. *)
    | Lossless            (* SOF3 (0xC3): 2..16-bit lossless spatial DPCM. *)

  (* Standard chroma subsampling geometries for grayscale, YCbCr, and YCCK frames. *)
  datatype subsampling =
      Sub444     (* 4:4:4 full-resolution chroma (`1x1`, `1x1`, `1x1`). *)
    | Sub422     (* 4:2:2 horizontal 2:1 chroma subsampling (`2x1`, `1x1`, `1x1`). *)
    | Sub420     (* 4:2:0 horizontal and vertical 2:1 chroma subsampling (`2x2`, `1x1`, `1x1`). *)
    | Sub440     (* 4:4:0 vertical 2:1 chroma subsampling (`1x2`, `1x1`, `1x1`). *)
    | Grayscale  (* Single-component grayscale (`1x1`). *)

  (* Chroma upsampling filter applied when expanding subsampled components on decode. *)
  datatype upsampling =
      FancyTriangle  (* IJG separable `[3/4, 1/4]` linear triangle upsampling with edge clamping. *)
    | BoxNearest     (* Nearest-neighbor box replication upsampling. *)

  (* 8x8 forward and inverse DCT arithmetic backend. *)
  datatype dct_method =
      FastIntLlm      (* IJG ISLOW 13-bit fixed-point Loeffler-Ligtenberg-Moschytz 1D-separable DCT. *)
    | FloatReference  (* Exact IEEE-754 double-precision cosine reference DCT. *)

  (* Parsed JFIF 1.02 APP0 header fields. *)
  type jfif = {
    versionMajor : int,  (* JFIF major version (normally `1`). *)
    versionMinor : int,  (* JFIF minor version (normally `1` or `2`). *)
    units : int,         (* Density units (`0` aspect ratio, `1` dots/inch, `2` dots/cm). *)
    xDensity : int,      (* Horizontal pixel density or aspect numerator. *)
    yDensity : int       (* Vertical pixel density or aspect denominator. *)
  }

  (* Parsed Adobe APP14 marker fields controlling RGB, YCbCr, CMYK, and YCCK polarity. *)
  type adobe = {
    version : int,    (* Adobe DCT filter version (typically `100`). *)
    flags0 : int,     (* Adobe flags0 bitfield. *)
    flags1 : int,     (* Adobe flags1 bitfield. *)
    transform : int   (* Color transform (`0` RGB/inverted CMYK, `1` YCbCr, `2` inverted YCCK). *)
  }

  (* An unrecognized or preserved APP0..APP15 marker segment payload. *)
  type raw_app_marker = {
    marker : int,               (* Marker code byte in `0xE0..0xEF`. *)
    data : Word8Vector.vector   (* Marker payload bytes following the 2-byte segment length. *)
  }

  (* Format-specific metadata extracted from or written to JPEG marker segments. *)
  type metadata = {
    jfif : jfif option,                  (* Parsed JFIF APP0 header, if present. *)
    exif : Exif.t option,                (* Parsed Exif APP1 metadata, if present. *)
    icc : Icc.profile option,            (* Reassembled multi-chunk APP2 ICC profile, if present. *)
    adobe : adobe option,                (* Parsed Adobe APP14 marker, if present. *)
    comments : string list,              (* COM (0xFE) comment strings in stream order. *)
    rawAppMarkers : raw_app_marker list  (* Preserved unrecognized APPn markers in stream order. *)
  }

  (* Non-decoding header summary produced by `inspectHeader` and `decodeDocument`. *)
  type header_info = {
    width : int,                      (* Image width in pixels from SOF. *)
    height : int,                     (* Image height in pixels from SOF (or DNL when decoded). *)
    precision : int,                  (* Sample bit precision (`8`, `12`, or `2..16` for Lossless). *)
    components : int,                 (* Number of image components (`1`, `3`, or `4`). *)
    mode : mode,                      (* ITU-T T.81 frame coding mode. *)
    subsampling : subsampling option, (* Recognized standard subsampling geometry, or `NONE` for custom factors. *)
    metadata : metadata               (* Leading JFIF, Exif, ICC, Adobe, COM, and raw APPn metadata. *)
  }

  (* Complete decoded JPEG image together with its frame header and metadata. *)
  type document = {
    image : Image.t,     (* Decoded raster image (with Exif orientation applied if requested). *)
    info : header_info   (* Frame header summary and extracted metadata. *)
  }

  (* Pre-allocation resource bounds enforced during JPEG decoding. *)
  type limits = {
    maxWidth : int,          (* Maximum allowed image width in pixels. *)
    maxHeight : int,         (* Maximum allowed image height in pixels. *)
    maxPixels : int,         (* Maximum allowed total pixel count (`width * height`). *)
    maxMetadataBytes : int,  (* Maximum cumulative APPn and COM payload bytes. *)
    maxScans : int           (* Maximum allowed SOS scan segments (defends against scan bombs). *)
  }

  (* Configurable decoding options for `decodeWith` and `decodeDocument`. *)
  type decode_options = {
    limits : limits,             (* Pre-allocation dimension, metadata, and scan limits. *)
    upsampling : upsampling,     (* Chroma upsampling algorithm. *)
    dct : dct_method,            (* Inverse 8x8 DCT arithmetic backend. *)
    applyExifOrientation : bool  (* When true, apply Exif Orientation tag `2..8` to the decoded image. *)
  }

  (* Configurable encoding options for `encodeWith`. *)
  type encode_options = {
    quality : int,                                             (* IJG quality factor in `1..100`. *)
    subsampling : subsampling,                                 (* Chroma subsampling layout for color images. *)
    progressive : bool,                                        (* When true, emit multi-scan SOF2 progressive JPEG instead of SOF0 baseline. *)
    optimizeHuffman : bool,                                    (* When true, build 2-pass Annex K.2 16-bit optimal Huffman tables. *)
    restartInterval : int,                                     (* DRI restart interval in MCUs (`0` disables restart markers). *)
    dct : dct_method,                                          (* Forward 8x8 DCT arithmetic backend. *)
    customQuantTables : {luma : int vector, chroma : int vector} option, (* Optional 64-entry natural-order quantization tables (`1..255`). *)
    metadata : metadata                                        (* Optional JFIF, Exif, ICC, Adobe, COM, and raw APPn metadata to emit. *)
  }

  (* Structured diagnostic categories carried by `JpegError`. *)
  datatype error_code =
      InvalidMarker                (* Missing SOI, malformed marker length, or unexpected marker code. *)
    | InvalidFrame                 (* Malformed, duplicate, missing, or invalid SOF/DNL frame header. *)
    | InvalidScan                  (* Malformed SOS header, bad spectral bounds, or corrupt entropy stream. *)
    | InvalidHuffmanTable          (* Invalid DHT class/id, symbol count, or oversubscribed code table. *)
    | InvalidQuantTable            (* Invalid DQT precision/id, zero table entry, or out-of-range quality. *)
    | InvalidRestartMarker         (* Missing, out-of-sequence, or out-of-range DRI/RST0..RST7 marker. *)
    | UnsupportedArithmeticCoding  (* Stream uses arithmetic coding (SOF9..SOF11 or DAC). *)
    | UnsupportedHierarchicalMode  (* Stream uses hierarchical or differential mode (SOF5..7, SOF13..15, DHP, EXP). *)
    | UnsupportedPrecision         (* Sample bit precision is invalid for the frame coding mode. *)
    | UnsupportedImageLayout       (* Component count or input image layout is unsupported by JPEG. *)
    | LimitExceeded                (* Image dimensions, pixel count, metadata size, or scan count exceeds limits. *)
    | TruncatedData                (* Input stream ends before markers, entropy data, or EOI complete. *)

  (* Raised on malformed JPEG streams, unsupported coding modes, or limit violations. *)
  exception JpegError of {code : error_code, offset : int option, message : string}

  (* ---- Default configuration values ---- *)

  (* Default pre-allocation decode limits (`32768x32768`, 64 MP, 16 MiB metadata, 64 scans).

     Example: `#maxWidth defaultLimits = 32768 andalso #maxScans defaultLimits = 64` *)
  val defaultLimits : limits

  (* Empty JPEG metadata record with all optional markers unset and empty lists.

     Example: `not (Option.isSome (#exif defaultMetadata)) andalso List.null (#comments defaultMetadata)` *)
  val defaultMetadata : metadata

  (* Default decode options (`defaultLimits`, `FancyTriangle`, `FastIntLlm`, `applyExifOrientation = false`).

     Example: `#upsampling defaultDecodeOptions = FancyTriangle andalso #dct defaultDecodeOptions = FastIntLlm` *)
  val defaultDecodeOptions : decode_options

  (* Default encode options (quality 85, `Sub420`, baseline SOF0, 2-pass optimal Huffman, `FastIntLlm`).

     Example: `#quality defaultEncodeOptions = 85 andalso #subsampling defaultEncodeOptions = Sub420` *)
  val defaultEncodeOptions : encode_options

  (* ---- Non-decoding header inspection and decoding ---- *)

  (* `inspectHeader bytes` parses SOI through SOF and leading metadata markers in O(1) without decoding scans.

     Raises: `JpegError` if SOI, SOF, or leading markers are malformed, truncated, or use unsupported coding modes.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]} val info = inspectHeader (encode img) in #width info = 2 andalso #height info = 2 andalso #mode info = Baseline end` *)
  val inspectHeader : Word8Vector.vector -> header_info

  (* `decode bytes` decodes a JPEG stream into an `Image.t` using `defaultDecodeOptions`.

     Raises: `JpegError` if the stream is malformed, truncated, exceeds `defaultLimits`, or uses unsupported modes.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w128, 0w128, 0w128, 0w128]} val out = decode (encode img) in Image.width out = 2 andalso Image.height out = 2 end` *)
  val decode : Word8Vector.vector -> Image.t

  (* `decodeWith {limits, upsampling, dct, applyExifOrientation} bytes` decodes a JPEG stream with explicit options.

     Raises: `JpegError` if the stream is malformed, truncated, violates `limits`, or uses unsupported modes.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w64, 0w64, 0w64, 0w64]} val out = decodeWith defaultDecodeOptions (encode img) in Image.layout out = Image.Gray8 end` *)
  val decodeWith : decode_options -> Word8Vector.vector -> Image.t

  (* `decodeWithLimits limits bytes` decodes a JPEG stream enforcing `limits` with default decoder options.

     Raises: `JpegError` with `LimitExceeded` if dimensions, pixels, or metadata exceed `limits`, or on any JPEG decoding error. *)
  val decodeWithLimits : limits -> Word8Vector.vector -> Image.t

  (* `decodeDocument {limits, upsampling, dct, applyExifOrientation} bytes` decodes both pixel image and full metadata.

     Raises: `JpegError` if the stream is malformed, truncated, violates `limits`, or uses unsupported modes.

     Example: `let val img = Image.fromBytes {width = 3, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn _ => 0w120)} val doc = decodeDocument defaultDecodeOptions (encode img) in #width (#info doc) = 3 andalso Image.height (#image doc) = 2 end` *)
  val decodeDocument : decode_options -> Word8Vector.vector -> document

  (* `decodeDocumentDefault bytes` decodes both pixel image and metadata using `defaultDecodeOptions`. *)
  val decodeDocumentDefault : Word8Vector.vector -> document

  (* `decodeDocumentWithLimits limits bytes` decodes both pixel image and metadata enforcing `limits` with default decoder options. *)
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document

  (* ---- Encoding (Baseline SOF0 and Progressive SOF2) ---- *)

  (* `encode img` encodes `img` as a Baseline SOF0 JPEG stream using `defaultEncodeOptions`.

     Natively encodes `Gray8`, `Rgb8`, and `Cmyk8` (emitting Adobe APP14 inverted YCCK), converts other image layouts cleanly via `ImageConvert`, and auto-embeds ICC profiles for `IccProfile`, `DisplayP3`, and `AdobeRgb1998`.

     Raises: `JpegError` if dimensions exceed 65535 or metadata exceeds marker limits.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w200]} val bs = encode img in Word8Vector.sub (bs, 0) = 0wxFF andalso Word8Vector.sub (bs, 1) = 0wxD8 end` *)
  val encode : Image.t -> Word8Vector.vector

  (* `encodeWith {quality, subsampling, progressive, optimizeHuffman, restartInterval, dct, customQuantTables, metadata} img` encodes `img` with explicit options.

     Supports Baseline SOF0 and Progressive SOF2 coding, quality 1..100, custom quantization tables, 2-pass optimal Huffman tables, restart intervals, and full metadata.

     Raises: `JpegError` if `quality` is outside `1..100`, `customQuantTables` or `restartInterval` is invalid, or limits are exceeded.

     Example: `let val img = Image.fromBytes {width = 4, height = 4, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (48, fn _ => 0w128)} val opts = {quality = 90, subsampling = Sub444, progressive = true, optimizeHuffman = true, restartInterval = 0, dct = FastIntLlm, customQuantTables = NONE, metadata = defaultMetadata} in #mode (inspectHeader (encodeWith opts img)) = Progressive end` *)
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector

  (* ---- File I/O and lossless metadata editing ---- *)

  (* `inspectHeaderFile path` reads JPEG header markers up to `SOS` from `path` in O(1) without reading entropy scan payloads. *)
  val inspectHeaderFile : string -> header_info

  (* `decodeFile path` reads `path` and decodes it using `defaultDecodeOptions`. *)
  val decodeFile : string -> Image.t

  (* `decodeFileWith opts path` reads `path` and decodes it with explicit `opts`. *)
  val decodeFileWith : decode_options -> string -> Image.t

  (* `decodeFileWithLimits limits path` reads `path` and decodes it enforcing `limits`. *)
  val decodeFileWithLimits : limits -> string -> Image.t

  (* `decodeDocumentFile opts path` reads `path` and decodes both pixels and metadata using `opts`. *)
  val decodeDocumentFile : decode_options -> string -> document

  (* `decodeDocumentFileWithLimits limits path` reads `path` and decodes both pixels and metadata enforcing `limits`. *)
  val decodeDocumentFileWithLimits : limits -> string -> document

  (* `writeFile path img` encodes `img` with `defaultEncodeOptions` and writes it to `path`. *)
  val writeFile : string -> Image.t -> unit

  (* `writeFileWith opts path img` encodes `img` with `opts` and writes it to `path`. *)
  val writeFileWith : encode_options -> string -> Image.t -> unit

  (* `writeAtomic path img` encodes `img` with `defaultEncodeOptions` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomic : string -> Image.t -> unit

  (* `writeAtomicWith opts path img` encodes `img` with `opts` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomicWith : encode_options -> string -> Image.t -> unit

  (* `updateMetadata f bytes` updates `APPn` and `COM` metadata markers in `bytes` by applying `f`.

     Rewrites metadata segments losslessly without decoding or re-encoding DCT coefficients or Huffman scan data.

     Raises: `JpegError` if `bytes` has invalid header markers or the updated metadata exceeds marker segment limits.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, fn _ => 0w100)} val b0 = encode img val b1 = updateMetadata (fn m => {jfif = #jfif m, exif = #exif m, icc = #icc m, adobe = #adobe m, comments = ["hi"], rawAppMarkers = #rawAppMarkers m}) b0 val info = inspectHeader b1 in #comments (#metadata info) = ["hi"] end` *)
  val updateMetadata : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector

  (* `updateMetadataFile f path` updates JPEG metadata in `path` without re-encoding image scans and writes back to `path`. *)
  val updateMetadataFile : (metadata -> metadata) -> string -> unit

  (* `updateMetadataAtomic f path` updates JPEG metadata in `path` without re-encoding image scans and replaces `path` atomically. *)
  val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
end
