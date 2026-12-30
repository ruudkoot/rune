(* Shared resource and security limits presets and quota validators for
   Rune archive libraries.

   Area: Compression and archives *)
signature ARCHIVE_LIMITS =
sig
  (* Core resource and policy limits shared across ZIP, ARJ, LHA, 7z, and TAR. *)
  type base_limits = {
    maxEntries : int option,
    maxEntryUncompressed : IntInf.int option,
    maxTotalUncompressed : IntInf.int option,
    maxCompressionRatio : int option,
    ratioMinBytes : IntInf.int,
    allowPrefixBytes : bool,
    allowTrailingBytes : bool,
    allowDuplicateNames : bool
  }

  (* `1 KiB` (`1024` bytes). *)
  val oneKiB : IntInf.int
  (* `1 MiB` (`1048576` bytes). *)
  val oneMiB : IntInf.int
  (* `16 MiB`. *)
  val sixteenMiB : IntInf.int
  (* `64 MiB`. *)
  val sixtyFourMiB : IntInf.int
  (* `256 MiB`. *)
  val twoFiftySixMiB : IntInf.int
  (* `1 GiB`. *)
  val oneGiB : IntInf.int
  (* `4 GiB`. *)
  val fourGiB : IntInf.int

  (* Safe general-purpose baseline limits (`256 MiB` entry, `1 GiB` total, ratio `100:1` over `1 MiB`). *)
  val defaultBaseLimits : base_limits

  (* Strict limits forbidding SFX prefix bytes, trailing bytes, and duplicate names. *)
  val strictBaseLimits : base_limits

  (* Lenient recovery limits permitting SFX prefix, trailing bytes, and duplicate names with higher quotas. *)
  val lenientBaseLimits : base_limits

  (* `isRatioExceeded {maxRatio, ratioMinBytes, compressed, uncompressed}` tests
     whether decompression ratio exceeds `maxRatio`.

     Returns `true` when `uncompressed > ratioMinBytes` and
     `uncompressed > maxRatio * max (1, compressed)`.

     Example: `isRatioExceeded {maxRatio = SOME 100, ratioMinBytes = oneMiB, compressed = IntInf.fromInt 10, uncompressed = sixteenMiB}` *)
  val isRatioExceeded : {
    maxRatio : int option,
    ratioMinBytes : IntInf.int,
    compressed : IntInf.int,
    uncompressed : IntInf.int
  } -> bool

  (* `checkEntryCount {maxEntries, count, onExceeded}` invokes `onExceeded` if `count < 0` or `count` exceeds `maxEntries`. *)
  val checkEntryCount : {
    maxEntries : int option,
    count : int,
    onExceeded : string -> 'a
  } -> unit

  (* `checkEntrySize {maxEntryUncompressed, size, onExceeded}` invokes `onExceeded` if `size < 0` or `size > maxEntryUncompressed`. *)
  val checkEntrySize : {
    maxEntryUncompressed : IntInf.int option,
    size : IntInf.int,
    onExceeded : string -> 'a
  } -> unit

  (* `checkTotalSize {maxTotalUncompressed, total, onExceeded}` invokes `onExceeded` if `total < 0` or `total > maxTotalUncompressed`. *)
  val checkTotalSize : {
    maxTotalUncompressed : IntInf.int option,
    total : IntInf.int,
    onExceeded : string -> 'a
  } -> unit

  (* `checkCompressionRatio {maxRatio, ratioMinBytes, compressed, uncompressed, onExceeded}` invokes `onExceeded` if `isRatioExceeded` holds. *)
  val checkCompressionRatio : {
    maxRatio : int option,
    ratioMinBytes : IntInf.int,
    compressed : IntInf.int,
    uncompressed : IntInf.int,
    onExceeded : string -> 'a
  } -> unit
end
