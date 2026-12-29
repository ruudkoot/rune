(* W3C Portable Network Graphics (PNG) Third Edition reader, O(1) header
   inspector, writer, metadata codec, and APNG animation decoder/encoder.

   Supports all five PNG color types across bit depths 1, 2, 4, 8, and 16, all
   five scanline filters plus adaptive minimum-SAD selection, Adam7 7-pass
   interlacing, pre-allocation limits with bounded ZLIB decompression, PNG-3
   color-space precedence (`cICP > iCCP > sRGB > cHRM+gAMA`), HDR/WCG chunks
   (`cICP`, `mDCV`, `cLLI`), `iCCP`, `eXIf`, `tRNS`, `bKGD`, `pHYs`, `sBIT`,
   `tIME`, `tEXt`/`zTXt`/`iTXt`, preserved unknown ancillary chunks, and APNG
   (`acTL`, `fcTL`, `fdAT`) frame access, coalescing, and encoding.

   Area: Graphics *)
signature PNG =
sig
  (* ---- Types ---- *)

  (* Scanline pre-compression filter selection policy used by the PNG encoder. *)
  datatype filter_strategy =
      Adaptive      (* Evaluate all five filters per scanline and select minimum SAD (or `FilterNone` for indexed/sub-8-bit images). *)
    | FilterNone    (* Always emit filter type 0 (None). *)
    | FilterSub     (* Always emit filter type 1 (Sub). *)
    | FilterUp      (* Always emit filter type 2 (Up). *)
    | FilterAverage (* Always emit filter type 3 (Average). *)
    | FilterPaeth   (* Always emit filter type 4 (Paeth). *)

  (* APNG frame disposal method applied to the frame rectangle after display (PNG-3 section 11.3.7.2). *)
  datatype dispose_op =
      DisposeNone       (* Leave the canvas unchanged after displaying the frame. *)
    | DisposeBackground (* Clear the frame rectangle to transparent black `(0, 0, 0, 0)` after display. *)
    | DisposePrevious   (* Restore the frame rectangle to the canvas contents prior to rendering the frame. *)

  (* APNG frame compositing operator applied when rendering a sub-frame onto the canvas. *)
  datatype blend_op =
      BlendSource (* Overwrite destination pixels in the frame rectangle directly with source pixels. *)
    | BlendOver   (* Composite source pixels over destination pixels using unassociated source-over alpha blending. *)

  (* Coding-independent code points carried in a PNG-3 `cICP` chunk (ITU-T H.273). *)
  type cicp = Icc.cicp_info

  (* Mastering Display Color Volume metadata carried in a PNG-3 `mDCV` chunk. *)
  type mdcv = {
    rx : real,           (* Mastering display red primary x chromaticity. *)
    ry : real,           (* Mastering display red primary y chromaticity. *)
    gx : real,           (* Mastering display green primary x chromaticity. *)
    gy : real,           (* Mastering display green primary y chromaticity. *)
    bx : real,           (* Mastering display blue primary x chromaticity. *)
    by : real,           (* Mastering display blue primary y chromaticity. *)
    wx : real,           (* Mastering display white point x chromaticity. *)
    wy : real,           (* Mastering display white point y chromaticity. *)
    maxLuminance : real, (* Maximum display luminance in cd/m^2. *)
    minLuminance : real  (* Minimum display luminance in cd/m^2. *)
  }

  (* Content Light Level Information carried in a PNG-3 `cLLI` chunk. *)
  type clli = {
    maxCll : real,  (* Maximum Content Light Level in cd/m^2. *)
    maxFall : real  (* Maximum Frame-Average Light Level in cd/m^2. *)
  }

  (* Decoded or to-be-encoded `tEXt`, `zTXt`, or `iTXt` textual metadata chunk. *)
  type text_chunk = {
    keyword : string,                 (* 1..79-byte Latin-1 keyword identifying the text item. *)
    text : string,                    (* Latin-1 (`tEXt`/`zTXt`) or UTF-8 (`iTXt`) text payload. *)
    compressed : bool,                (* True for ZLIB-compressed `zTXt` or compressed `iTXt`. *)
    languageTag : string option,      (* Optional BCP-47 language tag (`SOME` marks an `iTXt` chunk). *)
    translatedKeyword : string option (* Optional UTF-8 translated keyword (`SOME` marks an `iTXt` chunk). *)
  }

  (* Physical pixel dimensions carried in a `pHYs` chunk. *)
  type phys = {
    xPerUnit : int,  (* Horizontal pixels per unit. *)
    yPerUnit : int,  (* Vertical pixels per unit. *)
    meterUnit : bool (* True when units are meters (`unit = 1`), false for aspect ratio only (`unit = 0`). *)
  }

  (* Last-modification UTC timestamp carried in a `tIME` chunk. *)
  type time_stamp = {
    year : int,   (* Full four-digit year (e.g. `2026`). *)
    month : int,  (* Month in `1..12`. *)
    day : int,    (* Day of month in `1..31`. *)
    hour : int,   (* Hour in `0..23`. *)
    minute : int, (* Minute in `0..59`. *)
    second : int  (* Second in `0..60` (allowing leap seconds). *)
  }

  (* Significant bits per source sample channel carried in an `sBIT` chunk. *)
  type sbit = {
    channels : int vector (* Per-channel significant bit counts matching the PNG color type. *)
  }

  (* Suggested default background color carried in a `bKGD` chunk. *)
  datatype background =
      BgGray of int             (* Grayscale background sample value for color types 0 and 4. *)
    | BgRgb of int * int * int  (* RGB background sample triple `(r, g, b)` for color types 2 and 6. *)
    | BgIndexed of int          (* Palette index for color type 3. *)

  (* Single-color transparency key carried in a `tRNS` chunk for color types 0 and 2. *)
  datatype transparency_key =
      TrnsGray of int            (* Raw unscaled grayscale sample value treated as fully transparent. *)
    | TrnsRgb of int * int * int (* Raw unscaled RGB sample triple treated as fully transparent. *)

  (* Parsed APNG `fcTL` frame control record specifying sub-frame geometry, timing, disposal, and blending. *)
  type frame_control = {
    seqNum : int,        (* Monotonic APNG chunk sequence number. *)
    width : int,         (* Sub-frame width in pixels (`>= 1`). *)
    height : int,        (* Sub-frame height in pixels (`>= 1`). *)
    xOffset : int,       (* Horizontal offset within the canvas (`xOffset + width <= ihdrWidth`). *)
    yOffset : int,       (* Vertical offset within the canvas (`yOffset + height <= ihdrHeight`). *)
    delayNum : int,      (* Frame delay numerator in seconds (`0..65535`). *)
    delayDen : int,      (* Frame delay denominator (`0` is interpreted as `100`). *)
    dispose : dispose_op, (* Disposal method applied after displaying the frame. *)
    blend : blend_op     (* Compositing operator used to render the frame onto the canvas. *)
  }

  (* Preserved unknown ancillary chunk with its 4-byte ASCII tag and raw payload. *)
  type raw_chunk = {
    tag : string,             (* 4-character ASCII chunk type name. *)
    data : Word8Vector.vector (* Raw uninterpreted chunk payload bytes. *)
  }

  (* Complete collection of parsed or writable PNG-3 ancillary metadata chunks. *)
  type metadata = {
    cicp : cicp option,                                    (* Optional `cICP` H.273 coding-independent code points. *)
    iccp : {name : string, profile : Icc.profile} option,  (* Optional `iCCP` profile name and parsed ICC v2/v4 profile. *)
    srgbIntent : Icc.rendering_intent option,              (* Optional `sRGB` rendering intent. *)
    chrm : Image.chromaticities option,                    (* Optional `cHRM` CIE 1931 chromaticity coordinates. *)
    gamma : real option,                                   (* Optional `gAMA` file gamma (`u32 / 100000.0`). *)
    mdcv : mdcv option,                                    (* Optional `mDCV` mastering display color volume. *)
    clli : clli option,                                    (* Optional `cLLI` content light level information. *)
    exif : Exif.t option,                                  (* Optional `eXIf` TIFF/Exif metadata. *)
    phys : phys option,                                    (* Optional `pHYs` physical pixel dimensions. *)
    time : time_stamp option,                              (* Optional `tIME` UTC modification timestamp. *)
    sbit : sbit option,                                    (* Optional `sBIT` significant bit counts. *)
    background : background option,                        (* Optional `bKGD` suggested background color. *)
    trnsKey : transparency_key option,                     (* Optional `tRNS` transparency key for color types 0 and 2. *)
    texts : text_chunk list,                               (* All `tEXt`, `zTXt`, and `iTXt` chunks in stream order. *)
    rawChunks : raw_chunk list                             (* Preserved unknown ancillary chunks in stream order. *)
  }

  (* Decoded APNG animation payload carrying loop count, default-frame flag, and raw sub-frames. *)
  type animation = {
    numPlays : int,                                          (* Loop count from `acTL` (`0` means loop indefinitely). *)
    defaultIsFirstFrame : bool,                              (* True when an `fcTL` preceded `IDAT` so `IDAT` is frame 0. *)
    frames : {control : frame_control, subImage : Image.t} vector (* Ordered sequence of raw decoded APNG sub-frames. *)
  }

  (* Decoded `IHDR` image header fields returned by `inspectHeader` and stored on `document`. *)
  type header_info = {
    width : int,      (* Image width in pixels (`>= 1`). *)
    height : int,     (* Image height in pixels (`>= 1`). *)
    bitDepth : int,   (* Sample bit depth (`1`, `2`, `4`, `8`, or `16`). *)
    colorType : int,  (* PNG color type (`0`, `2`, `3`, `4`, or `6`). *)
    interlaced : bool (* True when Adam7 interlacing (`interlace = 1`) is used. *)
  }

  (* Full decoded PNG-3 document combining header, default image, metadata, and optional APNG animation. *)
  type document = {
    header : header_info,       (* Validated `IHDR` fields. *)
    image : Image.t,            (* Decoded default (`IDAT`) raster image. *)
    metadata : metadata,        (* Parsed PNG-3 ancillary metadata chunks. *)
    animation : animation option (* Parsed APNG animation data when `acTL` is present. *)
  }

  (* Pre-allocation resource bounds enforced against untrusted PNG and APNG inputs. *)
  type limits = {
    maxWidth : int,         (* Maximum permitted image or sub-frame width in pixels. *)
    maxHeight : int,        (* Maximum permitted image or sub-frame height in pixels. *)
    maxPixels : int,        (* Maximum permitted total pixel count (`width * height`). *)
    maxMetadataBytes : int, (* Maximum cumulative ancillary metadata byte budget (including decompressed payloads). *)
    maxFrames : int         (* Maximum permitted APNG frame count (`acTL.numFrames`). *)
  }

  (* Complete encoder configuration for `encodeWith` and `encodeAnimation`. *)
  type encode_options = {
    compression : Deflate.level, (* ZLIB/DEFLATE compression effort level. *)
    filter : filter_strategy,    (* Scanline filter selection strategy. *)
    interlace : bool,            (* True to emit Adam7 interlaced scanlines, false for sequential rows. *)
    metadata : metadata          (* Explicit metadata chunks to write into the PNG stream. *)
  }

  (* Structured diagnostic categories reported through `PngError`. *)
  datatype error_code =
      InvalidSignature       (* Missing or mismatched 8-byte PNG file signature. *)
    | InvalidChunk           (* Malformed chunk length, type characters, or chunk payload format. *)
    | BadCrc                 (* Chunk CRC-32 checksum mismatch. *)
    | InvalidHeader          (* Missing, misplaced, or invalid `IHDR` dimensions, color type, depth, or methods. *)
    | InvalidOrder           (* Chunk violates PNG-3 ordering, multiplicity, or `IDAT` contiguity rules. *)
    | UnknownCriticalChunk   (* Encountered an unrecognized critical chunk (uppercase first type byte). *)
    | InvalidPalette         (* Missing, forbidden, malformed `PLTE`, or out-of-range palette pixel index. *)
    | InvalidFilter          (* Encountered an unknown scanline filter type byte (`>= 5`). *)
    | InvalidZlib            (* Malformed ZLIB/DEFLATE stream or mismatched inflated scanline length. *)
    | InvalidApng            (* Malformed `acTL`/`fcTL`/`fdAT` sequencing, bounds, frame count, or animation input. *)
    | LimitExceeded          (* Image dimensions, pixel count, frame count, or metadata bytes exceeded `limits`. *)
    | TruncatedData          (* Input stream ended prematurely before a chunk, `IEND`, or scanline completed. *)
    | UnsupportedImageLayout (* Image layout or color space cannot be encoded as requested. *)

  (* Raised on malformed PNG/APNG input, CRC or ZLIB errors, security limit violations, or invalid encoder arguments. *)
  exception PngError of {code : error_code, offset : int option, message : string}

  (* ---- Defaults ---- *)

  (* Default pre-allocation limits (`32768 x 32768`, 64 MP, 16 MiB metadata, 64 APNG frames).

     Example: `#maxWidth defaultLimits = 32768 andalso #maxHeight defaultLimits = 32768 andalso #maxPixels defaultLimits = 67108864 andalso #maxMetadataBytes defaultLimits = 16777216 andalso #maxFrames defaultLimits = 64` *)
  val defaultLimits : limits

  (* Empty PNG-3 metadata record with all optional chunks set to `NONE` and empty text and raw chunk lists.

     Example: `null (#texts defaultMetadata) andalso null (#rawChunks defaultMetadata)` *)
  val defaultMetadata : metadata

  (* Default encoding options (`Deflate.Default`, `Adaptive` filtering, non-interlaced, `defaultMetadata`).

     Example: `#filter defaultEncodeOptions = Adaptive andalso not (#interlace defaultEncodeOptions)` *)
  val defaultEncodeOptions : encode_options

  (* ---- Non-decoding header inspection and decoding ---- *)

  (* `inspectHeader bytes` validates the 8-byte PNG signature and `IHDR` chunk (including CRC-32) in O(1) without reading `IDAT`.

     Raises: `PngError` if the signature is wrong, `IHDR` is missing, truncated, fails CRC-32, or has invalid fields.

     Example: `let val img = Image.fromBytes {width = 2, height = 3, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn _ => 0w0)} val h = inspectHeader (encode img) in #width h = 2 andalso #height h = 3 andalso #colorType h = 2 andalso #bitDepth h = 8 end` *)
  val inspectHeader : Word8Vector.vector -> header_info

  (* `decode bytes` decodes the default image of a PNG datastream using `defaultLimits`.

     Applies PNG-3 color-space precedence (`cICP > iCCP > sRGB > cHRM+gAMA > untagged`), promotes `tRNS` keys on color types 0 and 2 to straight alpha, and unpacks 1/2/4/8/16-bit and Adam7 streams.

     Raises: `PngError` on malformed PNG data, CRC/ZLIB errors, or limit violations.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40]} in Image.getRgba8 (decode (encode img), 0, 0) = (0w10, 0w20, 0w30, 0w40) end` *)
  val decode : Word8Vector.vector -> Image.t

  (* `decodeWithLimits limits bytes` decodes the default image of a PNG datastream enforcing `limits` before allocating buffers.

     Raises: `PngError` with `LimitExceeded` if header dimensions, pixel count, or metadata bytes exceed `limits`, or on any PNG decoding error.

     Example: `let val img = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w12, 0w34]} in Image.toCompactBytes (decodeWithLimits defaultLimits (encode img)) = Word8Vector.fromList [0w12, 0w34] end` *)
  val decodeWithLimits : limits -> Word8Vector.vector -> Image.t

  (* `decodeDocument bytes` decodes a full PNG-3 / APNG document (header, default image, metadata, and optional animation) using `defaultLimits`.

     Raises: `PngError` on malformed PNG/APNG data, CRC/ZLIB errors, or limit violations.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} val doc = decodeDocument (encode img) in #bitDepth (#header doc) = 8 andalso not (Option.isSome (#animation doc)) end` *)
  val decodeDocument : Word8Vector.vector -> document

  (* `decodeDocumentWithLimits limits bytes` decodes a full PNG-3 / APNG document enforcing `limits`.

     Checks `IHDR`, every `fcTL` frame, APNG frame count, and ancillary metadata budgets before allocating buffers.

     Raises: `PngError` with `LimitExceeded` if any limit is exceeded, or on any PNG/APNG decoding error.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w7]} val doc = decodeDocumentWithLimits defaultLimits (encode img) in #colorType (#header doc) = 0 end` *)
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document

  (* `coalesceAnimation doc` renders all APNG frames of `doc` onto a full canvas according to PNG-3 section 11.3.7 disposal and blending rules.

     Returns a single-frame vector containing `#image doc` with `delayMs = 0.0` when `#animation doc` is `NONE`. Preserves 8-bit or 16-bit depth (`Rgba8` or `Rgba16`, `Unassociated`) and converts `(delayNum, delayDen)` to milliseconds (`delayDen = 0` treated as `100`).

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w5, 0w6, 0w7, 0w255]} val frames = coalesceAnimation (decodeDocument (encode img)) in Vector.length frames = 1 end` *)
  val coalesceAnimation : document -> {delayMs : real, image : Image.t} vector

  (* ---- Encoding (static PNG-3 and APNG) ---- *)

  (* `encode img` encodes `img` as a PNG-3 datastream using `defaultEncodeOptions`.

     Automatically converts premultiplied alpha to unassociated, `Bgra8` to `Rgba8`, floating-point layouts to `Rgba16`, and `Cmyk8`/`Cmyk16` to `Rgb8`/`Rgb16`, and emits a color-space chunk matching `Image.colorSpace img`.

     Raises: `PngError` if an image or metadata argument cannot be validly encoded.

     Example: `Word8Vector.sub (encode (Image.fromBytes {width = 1, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w0]}), 0) = 0wx89` *)
  val encode : Image.t -> Word8Vector.vector

  (* `encodeWith opts img` encodes `img` as a PNG-3 datastream using explicit compression, filter strategy, interlacing, and metadata options.

     When `#metadata opts` omits all color-space chunks (`cicp`, `iccp`, `srgbIntent`, `chrm`, `gamma`), automatically emits the chunk corresponding to `Image.colorSpace img`.

     Raises: `PngError` if metadata fields (such as chunk tags, text keywords, or timestamps) are invalid.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (12, Word8.fromInt)} val opts = {compression = Deflate.Fast, filter = FilterPaeth, interlace = true, metadata = defaultMetadata} in Image.toCompactBytes (decode (encodeWith opts img)) = Image.toCompactBytes img end` *)
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector

  (* `encodeAnimation opts {numPlays, trimSubRects, frames}` encodes an APNG animation datastream (`acTL`, `fcTL`, `IDAT`, `fdAT`).

     All frames must share identical canvas dimensions. When `trimSubRects` is true, frames after frame 0 are trimmed to the minimal bounding rectangle changed relative to the preceding frame with `DisposeNone` and `BlendSource`.

     Raises: `PngError` (`InvalidApng`) if `frames` is empty, frame dimensions differ, `numPlays < 0`, or delay values fall outside `0..65535`.

     Example: `let val f0 = Image.fromBytes {width = 2, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255, 0w4, 0w5, 0w6, 0w255]} val f1 = Image.fromBytes {width = 2, height = 1, layout = Image.Rgba8, colorSpace = Image.SRgb, alpha = Image.Unassociated, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w255, 0w9, 0w8, 0w7, 0w255]} val bytes = encodeAnimation defaultEncodeOptions {numPlays = 0, trimSubRects = true, frames = Vector.fromList [{delayNum = 1, delayDen = 10, image = f0}, {delayNum = 1, delayDen = 10, image = f1}]} val out = coalesceAnimation (decodeDocument bytes) in Vector.length out = 2 andalso Image.getRgba8 (#image (Vector.sub (out, 1)), 1, 0) = (0w9, 0w8, 0w7, 0w255) end` *)
  val encodeAnimation : encode_options -> {
    numPlays : int,
    trimSubRects : bool,
    frames : {delayNum : int, delayDen : int, image : Image.t} vector
  } -> Word8Vector.vector

  (* ---- File I/O and lossless metadata editing ---- *)

  (* `inspectHeaderFile path` validates the PNG signature and `IHDR` chunk at the start of `path` in O(1) without reading `IDAT`.

     Raises: `PngError` on malformed PNG headers or `IO.Io` on file read failure. *)
  val inspectHeaderFile : string -> header_info

  (* `decodeFile path` reads `path` and decodes its default image using `defaultLimits`. *)
  val decodeFile : string -> Image.t

  (* `decodeFileWithLimits limits path` reads `path` and decodes its default image enforcing `limits`. *)
  val decodeFileWithLimits : limits -> string -> Image.t

  (* `decodeDocumentFile path` reads `path` and decodes the full PNG-3 / APNG document using `defaultLimits`. *)
  val decodeDocumentFile : string -> document

  (* `decodeDocumentFileWithLimits limits path` reads `path` and decodes the full PNG-3 / APNG document enforcing `limits`. *)
  val decodeDocumentFileWithLimits : limits -> string -> document

  (* `writeFile path img` encodes `img` with `defaultEncodeOptions` and writes it to `path`. *)
  val writeFile : string -> Image.t -> unit

  (* `writeFileWith opts path img` encodes `img` with `opts` and writes it to `path`. *)
  val writeFileWith : encode_options -> string -> Image.t -> unit

  (* `writeAtomic path img` encodes `img` with `defaultEncodeOptions` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomic : string -> Image.t -> unit

  (* `writeAtomicWith opts path img` encodes `img` with `opts` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomicWith : encode_options -> string -> Image.t -> unit

  (* `updateMetadata f bytes` updates ancillary metadata chunks in `bytes` by applying `f` without decompressing or recompressing `IDAT`/`fdAT` pixel payloads.

     Raises: `PngError` if `bytes` fails PNG validation or if the resulting metadata contains invalid chunk fields.

     Example: `let val img = Image.fromBytes {width = 1, height = 1, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3]} val b0 = encode img val b1 = updateMetadata (fn m => {cicp = #cicp m, iccp = #iccp m, srgbIntent = #srgbIntent m, chrm = #chrm m, gamma = #gamma m, mdcv = #mdcv m, clli = #clli m, exif = #exif m, phys = #phys m, time = #time m, sbit = #sbit m, background = #background m, trnsKey = #trnsKey m, texts = [{keyword = "Title", text = "Hi", compressed = false, languageTag = NONE, translatedKeyword = NONE}], rawChunks = #rawChunks m}) b0 val doc = decodeDocument b1 in length (#texts (#metadata doc)) = 1 andalso Image.toCompactBytes (#image doc) = Word8Vector.fromList [0w1, 0w2, 0w3] end` *)
  val updateMetadata : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector

  (* `updateMetadataFile f path` updates ancillary metadata in `path` without recompressing pixel data and writes the result back to `path`. *)
  val updateMetadataFile : (metadata -> metadata) -> string -> unit

  (* `updateMetadataAtomic f path` updates ancillary metadata in `path` without recompressing pixel data and replaces `path` atomically. *)
  val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
end
