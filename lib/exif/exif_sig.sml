(* TIFF 6.0 and Exif 2.32 IFD metadata reader and writer shared by PNG-3 eXIf
   chunks and JPEG APP1 Exif segments.

   Parses and serializes little-endian ('II') and big-endian ('MM') TIFF
   directory hierarchies (IFD0, IFD1, ExifIFD 0x8769, GPSIFD 0x8825, and
   InteropIFD 0xA005) across all ten TIFF 6.0 field types with cyclic-offset
   and entry-count guards.

   Area: Graphics *)
signature EXIF =
sig
  (* ---- Types ---- *)

  (* An immutable collection of TIFF/Exif metadata entries and its byte order. *)
  type t

  (* Byte order of a serialized TIFF/Exif payload (aliased to `Binary.order`). *)
  datatype byte_order = datatype Binary.order

  (* Image File Directory (IFD) in which a metadata entry resides. *)
  datatype ifd_kind =
      Ifd0       (* Primary image IFD (TIFF IFD0). *)
    | Ifd1       (* Optional thumbnail IFD linked from IFD0's next-IFD offset. *)
    | ExifIfd    (* Exif private sub-IFD referenced by IFD0 tag 0x8769. *)
    | GpsIfd     (* GPS info sub-IFD referenced by IFD0 tag 0x8825. *)
    | InteropIfd (* Interoperability sub-IFD referenced by ExifIFD tag 0xA005. *)

  (* Typed TIFF 6.0 field payload covering field types 1 through 10. *)
  datatype value =
      Bytes of Word8Vector.vector                   (* Type 1: unsigned 8-bit bytes. *)
    | Ascii of string                               (* Type 2: ASCII string (trailing NULs trimmed on read, one NUL appended on write). *)
    | Shorts of int vector                          (* Type 3: unsigned 16-bit integers (`0..65535`). *)
    | Longs of Word32.word vector                   (* Type 4: unsigned 32-bit integers. *)
    | Rationals of (Word32.word * Word32.word) vector (* Type 5: unsigned `(numerator, denominator)` rational pairs. *)
    | SBytes of int vector                          (* Type 6: signed 8-bit integers (`~128..127`). *)
    | Undefined of Word8Vector.vector               (* Type 7: raw uninterpreted bytes. *)
    | SShorts of int vector                         (* Type 8: signed 16-bit integers (`~32768..32767`). *)
    | SLongs of Int32.int vector                    (* Type 9: signed 32-bit integers. *)
    | SRationals of (Int32.int * Int32.int) vector  (* Type 10: signed `(numerator, denominator)` rational pairs. *)

  (* A tagged metadata entry identifying its `ifd`, 16-bit `tag`, and `value`. *)
  type entry = {ifd : ifd_kind, tag : int, value : value}

  (* Category of a failure reported through `ExifError`. *)
  datatype error_code =
      InvalidHeader     (* Invalid TIFF magic number, invalid tag, or out-of-range field argument. *)
    | InvalidByteOrder  (* TIFF byte-order mark is neither 'II' (0x4949) nor 'MM' (0x4D4D). *)
    | InvalidOffset     (* IFD or out-of-line data offset lies outside the TIFF payload. *)
    | CyclicIfd         (* An IFD link or sub-IFD pointer forms a loop to an already visited IFD. *)
    | LimitExceeded     (* Total IFD entry count (4096), IFD count (1024), or decoded byte budget exceeded. *)
    | TruncatedData     (* Payload ends before a header, IFD directory, or field value completes. *)
    | InvalidApp1Prefix (* JPEG APP1 payload does not begin with the 6-byte "Exif\000\000" prefix. *)

  (* Raised on malformed TIFF/Exif input, security-limit violations, or invalid
     tag arguments. *)
  exception ExifError of {code : error_code, offset : int option, message : string}

  (* ---- Parsing and serialization ---- *)

  (* An empty metadata set with default `LittleEndian` byte order.

     Example: `entries empty = [] andalso byteOrder empty = LittleEndian` *)
  val empty : t

  (* `parse bytes` parses a raw TIFF 6.0 / Exif payload starting with `'II'` or
     `'MM'`.

     Validates the 8-byte header, traverses `Ifd0`, optional `Ifd1`, `ExifIfd`
     (`0x8769`), `GpsIfd` (`0x8825`), and `InteropIfd` (`0xA005`), checks all
     offsets without overflow, detects IFD cycles, and caps total entries at
     4096. Sub-IFD pointer tags that are followed are omitted from `entries`.

     Raises: `ExifError` if the header, byte order, offsets, or data are
     malformed, cyclic, truncated, or exceed 4096 entries.

     Example: `entries (parse (toBytes LittleEndian empty)) = []` *)
  val parse : Word8Vector.vector -> t

  (* `parseApp1 bytes` strips the 6-byte JPEG APP1 `"Exif\000\000"` prefix and
     parses the embedded TIFF payload.

     Raises: `ExifError` with `InvalidApp1Prefix` if `bytes` does not start with
     `"Exif\000\000"`, or any error raised by `parse`.

     Example: `byteOrder (parseApp1 (toApp1Bytes BigEndian empty)) = BigEndian` *)
  val parseApp1 : Word8Vector.vector -> t

  (* `toBytes order exif` serializes `exif` as a deterministic TIFF 6.0 payload
     in byte order `order`.

     Entries are sorted in ascending `tag` order within each IFD, out-of-line
     data areas are 2-byte aligned, sub-IFD pointer tags (`0x8769`, `0x8825`,
     `0xA005`) are generated automatically for non-empty sub-IFDs, and `Ifd1` is
     linked when non-empty.

     Raises: `ExifError` if an IFD exceeds the TIFF 16-bit entry count limit or
     contains an out-of-range integer element.

     Example: `Word8Vector.length (toBytes LittleEndian empty) = 14` *)
  val toBytes : byte_order -> t -> Word8Vector.vector

  (* `toApp1Bytes order exif` serializes `exif` prefixed with the 6-byte JPEG
     APP1 `"Exif\000\000"` identifier.

     Raises: `ExifError` under the same conditions as `toBytes`.

     Example: `Word8Vector.length (toApp1Bytes BigEndian empty) = 20` *)
  val toApp1Bytes : byte_order -> t -> Word8Vector.vector

  (* ---- Inspection and editing ---- *)

  (* `byteOrder exif` returns the byte order recorded on `exif`.

     Example: `byteOrder (parse (toBytes BigEndian empty)) = BigEndian` *)
  val byteOrder : t -> byte_order

  (* `entries exif` returns all metadata entries of `exif` in canonical order.

     Example: `List.length (entries (setOrientation (empty, 6))) = 1` *)
  val entries : t -> entry list

  (* `lookup (exif, ifd, tag)` returns the value bound to `(ifd, tag)`, or
     `NONE` if absent.

     Example: `lookup (setOrientation (empty, 3), Ifd0, 0x0112) = SOME (Shorts (Vector.fromList [3]))` *)
  val lookup : t * ifd_kind * int -> value option

  (* `set (exif, entry)` returns `exif` with `entry` inserted or replacing any
     prior value for the same `(ifd, tag)`.

     Raises: `ExifError` if `tag` is outside `0..65535` or a `Shorts`, `SBytes`,
     or `SShorts` element is out of its TIFF integer range.

     Example: `make (set (empty, {ifd = Ifd0, tag = 0x010F, value = Ascii "Rune"})) = SOME "Rune"` *)
  val set : t * entry -> t

  (* `remove (exif, ifd, tag)` returns `exif` without any entry for `(ifd, tag)`.

     Example: `orientation (remove (setOrientation (empty, 6), Ifd0, 0x0112)) = NONE` *)
  val remove : t * ifd_kind * int -> t

  (* ---- Common camera and geometry tag helpers ---- *)

  (* `orientation exif` returns the validated `Ifd0` Orientation tag (`0x0112`)
     in `1..8`, or `NONE` if absent or invalid.

     Example: `orientation (setOrientation (empty, 6)) = SOME 6` *)
  val orientation : t -> int option

  (* `setOrientation (exif, n)` sets the `Ifd0` Orientation tag (`0x0112`) to
     `n` (`1..8`).

     Raises: `ExifError` if `n < 1` or `n > 8`.

     Example: `orientation (parse (toBytes BigEndian (setOrientation (empty, 8)))) = SOME 8` *)
  val setOrientation : t * int -> t

  (* `dpi exif` returns the `{x, y}` resolution in dots per inch from `Ifd0`
     tags `0x011A`, `0x011B`, and `0x0128`.

     Interprets `ResolutionUnit` `2` (default when absent) as pixels per inch
     and `3` as pixels per centimeter (scaled by `2.54`). Returns `NONE` if
     either resolution tag is missing, a denominator is zero, or the unit is
     neither `2` nor `3`.

     Example: `case dpi (setDpi (empty, {x = 300.0, y = 150.0})) of SOME {x, y} => Real.== (x, 300.0) andalso Real.== (y, 150.0) | NONE => false` *)
  val dpi : t -> {x : real, y : real} option

  (* `setDpi (exif, {x, y})` sets `Ifd0` `XResolution` (`0x011A`),
     `YResolution` (`0x011B`), and `ResolutionUnit` (`0x0128` = `2`).

     Encodes `x` and `y` as positive GCD-reduced unsigned rationals.

     Raises: `ExifError` if `x` or `y` is non-finite or not positive.

     Example: `lookup (setDpi (empty, {x = 72.0, y = 72.0}), Ifd0, 0x0128) = SOME (Shorts (Vector.fromList [2]))` *)
  val setDpi : t * {x : real, y : real} -> t

  (* `dateTimeOriginal exif` returns the `ExifIfd` `DateTimeOriginal` ASCII tag
     (`0x9003`), if present.

     Example: `dateTimeOriginal (set (empty, {ifd = ExifIfd, tag = 0x9003, value = Ascii "2026:12:07 12:00:00"})) = SOME "2026:12:07 12:00:00"` *)
  val dateTimeOriginal : t -> string option

  (* `make exif` returns the `Ifd0` camera manufacturer `Make` ASCII tag
     (`0x010F`), if present.

     Example: `make (set (empty, {ifd = Ifd0, tag = 0x010F, value = Ascii "RuneCam"})) = SOME "RuneCam"` *)
  val make : t -> string option

  (* `model exif` returns the `Ifd0` camera `Model` ASCII tag (`0x0110`), if
     present.

     Example: `model (set (empty, {ifd = Ifd0, tag = 0x0110, value = Ascii "RC-1"})) = SOME "RC-1"` *)
  val model : t -> string option

  (* `software exif` returns the `Ifd0` `Software` ASCII tag (`0x0131`), if
     present.

     Example: `software (set (empty, {ifd = Ifd0, tag = 0x0131, value = Ascii "Rune 1.0"})) = SOME "Rune 1.0"` *)
  val software : t -> string option

  (* ---- GPS WGS84 coordinate helpers ---- *)

  (* WGS84 geographic coordinates decoded from or encoded into `GpsIfd`. *)
  type gps_coord = {
    latDeg : real,              (* Latitude in decimal degrees `[-90.0, 90.0]` (`N >= 0`, `S < 0`). *)
    lonDeg : real,              (* Longitude in decimal degrees `[-180.0, 180.0]` (`E >= 0`, `W < 0`). *)
    altMeters : real option     (* Optional altitude in meters (`>= 0` above sea level, `< 0` below). *)
  }

  (* `gpsCoord exif` decodes WGS84 latitude, longitude, and optional altitude
     from `GpsIfd` tags `0x0001`..`0x0006`.

     Returns `NONE` if latitude or longitude tags are absent, malformed,
     have zero denominators, or fall outside `[-90, 90]` / `[-180, 180]`. If
     altitude tags are absent or malformed, `altMeters` is `NONE`.

     Example: `case gpsCoord (setGpsCoord (empty, {latDeg = 52.37, lonDeg = 4.89, altMeters = SOME 12.5})) of SOME c => Real.abs (#latDeg c - 52.37) < 1.0e~6 andalso Real.abs (#lonDeg c - 4.89) < 1.0e~6 | NONE => false` *)
  val gpsCoord : t -> gps_coord option

  (* `setGpsCoord (exif, coord)` writes WGS84 DMS latitude, longitude, and
     optional altitude into `GpsIfd` tags `0x0001`..`0x0006`.

     Removes `0x0005` and `0x0006` when `altMeters` is `NONE`.

     Raises: `ExifError` if `latDeg` is outside `[-90.0, 90.0]`, `lonDeg` is
     outside `[-180.0, 180.0]`, or any coordinate or altitude is non-finite.

     Example: `lookup (setGpsCoord (empty, {latDeg = ~33.86, lonDeg = 151.21, altMeters = NONE}), GpsIfd, 0x0001) = SOME (Ascii "S")` *)
  val setGpsCoord : t * gps_coord -> t

  (* ---- Shared TIFF 6.0 Field Codecs (used by `lib/tiff`) ---- *)

  (* `fieldTypeSize fieldType` returns the byte width of one element of TIFF field type `fieldType` (`1..10`, `13`), or `NONE` if unknown.

     Example: `fieldTypeSize 3 = SOME 2 andalso fieldTypeSize 5 = SOME 8 andalso fieldTypeSize 99 = NONE` *)
  val fieldTypeSize : int -> int option

  (* `decodeField order {fieldType, count, bytes, offset}` decodes `count` TIFF
     field elements starting at `offset` in byte order `order`.

     Returns `NONE` if `fieldType` is not in `{1..10, 13}`.

     Raises: `ExifError` (`TruncatedData`) if `count < 0`, `offset < 0`, or the
     requested byte span exceeds `bytes`. *)
  val decodeField : byte_order -> {fieldType : int, count : int, bytes : Word8Vector.vector, offset : int} -> value option

  (* `encodeField order v` encodes `v` into its TIFF `(fieldType, count, bytes)` representation in byte order `order`.

     Raises: `ExifError` (`InvalidHeader`) if a `Shorts`, `SBytes`, or `SShorts`
     element is out of its TIFF integer range.

     Example: `decodeField LittleEndian {fieldType = 3, count = 1, bytes = #bytes (encodeField LittleEndian (Shorts (Vector.fromList [6]))), offset = 0} = SOME (Shorts (Vector.fromList [6]))` *)
  val encodeField : byte_order -> value -> {fieldType : int, count : int, bytes : Word8Vector.vector}
end
