(* Multi-page TIFF 6.0 and 64-bit BigTIFF image reader, header inspector,
   writer, and tag-preserving modifier over lib/image.

   Supports little-endian ('II') and big-endian ('MM') Classic TIFF (0x002A)
   and BigTIFF (0x002B), strips and tiles, chunky and planar layouts,
   1/2/4/8/16/32-bit integer and 32/64-bit IEEE float samples, WhiteIsZero,
   BlackIsZero, RGB, PaletteColor, CMYK, YCbCr, CIELab, and ICCLab
   photometrics, associated and unassociated ExtraSamples alpha, Uncompressed,
   CCITT 1D/Group 3/Group 4, LZW, PackBits, Deflate, and Tech Note #2 JPEG (7),
   horizontal (2) and floating-point (3) predictors, ICC/Exif/DPI/Orientation
   metadata, and cycle-safe pre-allocation limits.

   Area: Graphics *)
signature TIFF =
sig
  (* ---- Types ---- *)

  (* Byte order of a TIFF or BigTIFF binary container. *)
  datatype byte_order = datatype Binary.order

  (* Supported TIFF compression schemes (Tag 259). *)
  datatype compression =
      Uncompressed  (* Tag 259 = 1: uncompressed packed scanlines or tiles. *)
    | Ccitt1D       (* Tag 259 = 2: CCITT Modified Huffman 1D (CCITTRLE). *)
    | CcittGroup3   (* Tag 259 = 3: ITU-T T.4 Group 3 (1D or 2D via T4Options). *)
    | CcittGroup4   (* Tag 259 = 4: ITU-T T.6 Group 4 MMR bilevel facsimile. *)
    | Lzw           (* Tag 259 = 5: MSB-first 9..12-bit LZW with early change. *)
    | Jpeg          (* Tag 259 = 7: Adobe Tech Note #2 JPEG (with optional JPEGTables). *)
    | Deflate       (* Tag 259 = 8 or 32946: RFC 1950 ZLIB / RFC 1951 DEFLATE. *)
    | PackBits      (* Tag 259 = 32773: TIFF PackBits byte run-length coding. *)

  (* Row differencing predictor applied before compression (Tag 317). *)
  datatype predictor =
      PredNone           (* Tag 317 = 1: no prediction. *)
    | PredHorizontal     (* Tag 317 = 2: horizontal integer sample differencing. *)
    | PredFloatingPoint  (* Tag 317 = 3: Tech Note #3 floating-point byte-plane delta. *)

  (* Strip or tile storage geometry for encoded TIFF pages. *)
  datatype storage =
      Strips of int                                    (* Contiguous horizontal strips of the given rows per strip. *)
    | Tiles of {tileWidth : int, tileHeight : int}     (* Rectangular tiles of dimensions tileWidth by tileHeight. *)

  (* Typed single-band sample storage covering 1/2/4/8/16/32-bit integers and 32/64-bit floats. *)
  datatype band_data =
      BandU8 of Word8Vector.vector  (* Unsigned 1/2/4/8-bit integer samples. *)
    | BandS8 of int vector          (* Signed 8-bit two's-complement integer samples. *)
    | BandU16 of int vector         (* Unsigned 16-bit integer samples. *)
    | BandS16 of int vector         (* Signed 16-bit two's-complement integer samples. *)
    | BandU32 of Word32.word vector (* Unsigned 32-bit integer samples. *)
    | BandS32 of Int32.int vector   (* Signed 32-bit two's-complement integer samples. *)
    | BandF32 of real vector        (* IEEE-754 32-bit floating-point samples. *)
    | BandF64 of real vector        (* IEEE-754 64-bit floating-point samples. *)

  (* Arbitrary N-band raw raster sample container decoupled from 4-channel `Image.pixel_layout`. *)
  type raw_bands = {
    width : int,
    height : int,
    samplesPerPixel : int,
    planar : bool,
    bands : band_data vector
  }

  (* A preserved raw IFD tag storing its numeric tag id, TIFF field type, element count, and byte-order payload. *)
  type raw_tag = {
    tag : int,
    fieldType : int,
    count : int,
    bytes : Word8Vector.vector
  }

  (* Non-decoding per-page IFD header summary returned by `inspectHeaders` and stored in `page`. *)
  type page_info = {
    width : int,
    height : int,
    samplesPerPixel : int,
    bitsPerSample : int vector,
    sampleFormat : int,
    photometric : int,
    compression : compression,
    planar : bool,
    tiled : bool,
    orientation : int option
  }

  (* A single decoded TIFF page carrying its raster image, header summary, metadata, and preserved raw tags. *)
  type page = {
    image : Image.t,
    info : page_info,
    exif : Exif.t option,
    icc : Icc.profile option,
    dpi : {x : real, y : real} option,
    rawTags : raw_tag list
  }

  (* Complete multi-page TIFF or BigTIFF document together with its container byte order and version flag. *)
  type document = {
    byteOrder : byte_order,
    bigTiff : bool,
    pages : page vector
  }

  (* Pre-allocation resource bounds enforced during TIFF inspection and decoding. *)
  type limits = {
    maxWidth : int,
    maxHeight : int,
    maxPixels : int,
    maxPages : int,
    maxMetadataBytes : int
  }

  (* Page-level TIFF metadata updated losslessly by `updateMetadata`. *)
  type metadata = {
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : raw_tag list
  }

  (* Configurable container, compression, predictor, storage, and metadata options for encoding TIFF pages. *)
  type encode_options = {
    byteOrder : byte_order,
    bigTiff : bool,
    compression : compression,
    predictor : predictor,
    storage : storage,
    jpegQuality : int,
    dpi : {x : real, y : real} option,
    orientation : int option,
    exif : Exif.t option,
    icc : Icc.profile option,
    extraTags : raw_tag list
  }

  (* Structured diagnostic categories carried by `TiffError`. *)
  datatype error_code =
      InvalidHeader           (* Invalid byte-order mark, magic number, or BigTIFF header fields. *)
    | InvalidIfd              (* Malformed IFD directory, invalid tag count/type/offset, or bad encode option. *)
    | CyclicIfd               (* An IFD chain or sub-IFD pointer loops back to a previously visited offset. *)
    | MissingRequiredTag      (* A required image geometry, strip/tile, or ColorMap tag is absent. *)
    | UnsupportedCompression  (* Tag 259 specifies an unrecognized or unsupported compression scheme. *)
    | UnsupportedLegacyJpeg6  (* Tag 259 = 6 specifies deprecated OJPEG (TIFF 6.0 old-style JPEG). *)
    | UnsupportedPhotometric  (* Tag 262 specifies an unsupported PhotometricInterpretation or InkSet. *)
    | UnsupportedBitDepth     (* BitsPerSample or SampleFormat combination is not supported. *)
    | DecompressionFailed     (* A strip or tile failed CCITT, LZW, PackBits, Deflate, Predictor, or JPEG decoding. *)
    | LimitExceeded           (* Dimensions, pixel count, page count, metadata size, or output bytes exceeded limits. *)
    | TruncatedData           (* Input buffer ends before header, IFD, tag payload, or strip/tile data completes. *)

  (* Raised on malformed TIFF/BigTIFF containers, unsupported codecs, limit violations, or invalid encode options. *)
  exception TiffError of {code : error_code, offset : int option, message : string}

  (* ---- Default configuration values ---- *)

  (* Default pre-allocation decode limits (65535x65535, 64 MP, 1024 pages, 16 MiB metadata).

     Example: `#maxPages defaultLimits = 1024 andalso #maxPixels defaultLimits = 67108864` *)
  val defaultLimits : limits

  (* Default encoding options (LittleEndian Classic TIFF, Deflate, PredNone, Strips 64, JPEG quality 85).

     Example: `#byteOrder defaultEncodeOptions = LittleEndian andalso not (#bigTiff defaultEncodeOptions) andalso #compression defaultEncodeOptions = Deflate` *)
  val defaultEncodeOptions : encode_options

  (* ---- Inspection and decoding ---- *)

  (* `inspectHeaders bytes` parses every IFD header in `bytes` without allocating pixel buffers or decompressing strips.

     Walks the Classic TIFF or BigTIFF IFD chain with cycle detection and `defaultLimits` checks, returning one `page_info` per page.

     Raises: `TiffError` if the header or any IFD is malformed, cyclic, truncated, uses legacy JPEG 6, or exceeds `defaultLimits`.

     Example: `let val img = Image.fromBytes {width = 3, height = 2, layout = Image.Rgb8, colorSpace = Image.SRgb, alpha = Image.Opaque, bytes = Word8Vector.tabulate (18, fn i => Word8.fromInt (i * 10))} val hs = inspectHeaders (encode img) in Vector.length hs = 1 andalso #width (Vector.sub (hs, 0)) = 3 andalso #height (Vector.sub (hs, 0)) = 2 end` *)
  val inspectHeaders : Word8Vector.vector -> page_info vector

  (* `decode bytes` decodes the first page of a TIFF or BigTIFF image using `defaultLimits`.

     Raises: `TiffError` if the container is invalid, cyclic, truncated, exceeds `defaultLimits`, or fails decompression.

     Example: `let val px = Word8Vector.fromList [0w10, 0w20, 0w30, 0w40] val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = px} in Image.toCompactBytes (decode (encode img)) = px end` *)
  val decode : Word8Vector.vector -> Image.t

  (* `decodeWithLimits lim bytes` decodes the first page of `bytes` under explicit resource limits `lim`.

     Enforces `maxWidth`, `maxHeight`, `maxPixels`, `maxPages`, and `maxMetadataBytes` before allocating pixel buffers or decompressing strips and tiles.

     Raises: `TiffError` on malformed input, unsupported formats, decompression errors, or any violation of `lim`. *)
  val decodeWithLimits : limits -> Word8Vector.vector -> Image.t

  (* `decodeDocument bytes` decodes every page, header summary, ICC profile, Exif block, DPI, and raw tags using `defaultLimits`.

     Raises: `TiffError` if the container is invalid, cyclic, truncated, exceeds `defaultLimits`, or fails decompression.

     Example: `let val a = Image.fromBytes {width = 2, height = 1, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2]} val b = Image.fromBytes {width = 1, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w3, 0w4]} val doc = decodeDocument (encodeDocument [(defaultEncodeOptions, a), (defaultEncodeOptions, b)]) in Vector.length (#pages doc) = 2 end` *)
  val decodeDocument : Word8Vector.vector -> document

  (* `decodeDocumentWithLimits lim bytes` decodes all pages and metadata of `bytes` under explicit resource limits `lim`.

     Raises: `TiffError` on malformed input, unsupported formats, decompression errors, or any violation of `lim`. *)
  val decodeDocumentWithLimits : limits -> Word8Vector.vector -> document

  (* `extractRawBilevelG4 bytes` checks IFD0 in O(1) and returns the raw single-strip CCITT Group 4 bitstream when eligible.

     Returns `SOME {width, height, blackIs1, data}` when IFD0 is a non-tiled single-strip 1-bit CCITT Group 4 image with `FillOrder = 1` and `Predictor = 1`, enabling zero-recompression PDF `/CCITTFaxDecode` embedding; returns `NONE` otherwise.

     Example: `let val img = Image.fromBytes {width = 8, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w255,0w255,0w0,0w0,0w255,0w0,0w255,0w0, 0w0,0w0,0w255,0w255,0w0,0w255,0w0,0w255]} val opts = {byteOrder = LittleEndian, bigTiff = false, compression = CcittGroup4, predictor = PredNone, storage = Strips 2, jpegQuality = 85, dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []} in case extractRawBilevelG4 (encodeWith opts img) of SOME r => #width r = 8 andalso #height r = 2 andalso not (#blackIs1 r) | NONE => false end` *)
  val extractRawBilevelG4 : Word8Vector.vector -> {
    width : int, height : int, blackIs1 : bool, data : Word8Vector.vector
  } option

  (* ---- Encoding ---- *)

  (* `encode img` encodes `img` as a single-page Classic TIFF using `defaultEncodeOptions`.

     Raises: `TiffError` if encoding options or image parameters cannot be serialized. *)
  val encode : Image.t -> Word8Vector.vector

  (* `encodeWith opts img` encodes `img` as a single-page Classic TIFF or BigTIFF according to `opts`.

     Supports all `compression`, `predictor`, `storage`, `byteOrder`, `bigTiff`, `dpi`, `orientation`, `exif`, `icc`, and `extraTags` settings, and auto-embeds ICC profiles for `IccProfile`, `DisplayP3`, and `AdobeRgb1998` color spaces.

     Raises: `TiffError` on invalid options (such as incompatible predictor, invalid JPEG quality, invalid orientation/DPI, or Classic TIFF 4 GiB overflow). *)
  val encodeWith : encode_options -> Image.t -> Word8Vector.vector

  (* `encodeDocument pages` encodes a non-empty list of `(encode_options, Image.t)` pairs into one multi-page TIFF or BigTIFF file.

     Uses the first page's `byteOrder` and emits BigTIFF if any page specifies `bigTiff = true`, while applying each page's own compression, predictor, storage, and metadata options independently.

     Raises: `TiffError` if `pages` is empty or any page's options are invalid. *)
  val encodeDocument : (encode_options * Image.t) list -> Word8Vector.vector

  (* ---- File I/O and lossless metadata editing ---- *)

  (* `inspectHeadersFile path` reads every IFD header in `path` via `ByteSource.fromFile` in O(IFDs) without reading strip or tile pixel payloads. *)
  val inspectHeadersFile : string -> page_info vector

  (* `decodeFile path` reads `path` and decodes its first page using `defaultLimits`. *)
  val decodeFile : string -> Image.t

  (* `decodeFileWithLimits lim path` reads `path` and decodes its first page under explicit `lim`. *)
  val decodeFileWithLimits : limits -> string -> Image.t

  (* `decodeDocumentFile path` reads `path` and decodes every page and metadata using `defaultLimits`. *)
  val decodeDocumentFile : string -> document

  (* `decodeDocumentFileWithLimits lim path` reads `path` and decodes every page and metadata under explicit `lim`. *)
  val decodeDocumentFileWithLimits : limits -> string -> document

  (* `writeFile path img` encodes `img` with `defaultEncodeOptions` and writes it to `path`. *)
  val writeFile : string -> Image.t -> unit

  (* `writeFileWith opts path img` encodes `img` with `opts` and writes it to `path`. *)
  val writeFileWith : encode_options -> string -> Image.t -> unit

  (* `writeAtomic path img` encodes `img` with `defaultEncodeOptions` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomic : string -> Image.t -> unit

  (* `writeAtomicWith opts path img` encodes `img` with `opts` and writes it atomically to `path` via `FileIo.withAtomicFile`. *)
  val writeAtomicWith : encode_options -> string -> Image.t -> unit

  (* `writeDocumentFile path pages` encodes a multi-page document and writes it to `path`. *)
  val writeDocumentFile : string -> (encode_options * Image.t) list -> unit

  (* `writeDocumentAtomic path pages` encodes a multi-page document and writes it atomically to `path`. *)
  val writeDocumentAtomic : string -> (encode_options * Image.t) list -> unit

  (* `updateMetadata f bytes` updates IFD0 metadata in `bytes` without
     recompressing strip or tile pixel data.

     Updates `dpi`, `orientation`, `exif`, `icc`, and `extraTags` across any
     page.

     Raises: `TiffError` if `bytes` has invalid IFDs/offsets or if updated metadata values (such as DPI or orientation) are invalid.

     Example: `let val img = Image.fromBytes {width = 2, height = 2, layout = Image.Gray8, colorSpace = Image.SGray, alpha = Image.Opaque, bytes = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]} val b0 = encode img val b1 = updateMetadata (fn m => {dpi = SOME {x = 300.0, y = 300.0}, orientation = SOME 6, exif = #exif m, icc = #icc m, extraTags = #extraTags m}) b0 val doc = decodeDocument b1 in #orientation (#info (Vector.sub (#pages doc, 0))) = SOME 6 andalso Option.isSome (#dpi (Vector.sub (#pages doc, 0))) end` *)
  val updateMetadata : (metadata -> metadata) -> Word8Vector.vector -> Word8Vector.vector

  (* `updateMetadataFile f path` updates IFD0 metadata in `path` without recompressing pixel data and writes back to `path`. *)
  val updateMetadataFile : (metadata -> metadata) -> string -> unit

  (* `updateMetadataAtomic f path` updates IFD0 metadata in `path` without recompressing pixel data and replaces `path` atomically. *)
  val updateMetadataAtomic : (metadata -> metadata) -> string -> unit
end
