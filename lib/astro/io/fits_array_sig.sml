(* Unboxed `Word8Vector`-backed strided N-dimensional FITS array container
   (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions,
   O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy
   raw byte descriptor for future `lib/tensor` handoff).

   Area: Science and engineering *)
signature FITS_ARRAY =
sig
  (* ---- Types ---- *)

  (* Standard FITS 4.0 `BITPIX` wire storage types (stored native-endian in memory, big-endian in FITS files). *)
  datatype bitpix =
      U8   (* `BITPIX = 8`: unsigned 8-bit integer (`0..255`). *)
    | I16  (* `BITPIX = 16`: signed 16-bit two's-complement integer. *)
    | I32  (* `BITPIX = 32`: signed 32-bit two's-complement integer. *)
    | I64  (* `BITPIX = 64`: signed 64-bit two's-complement integer. *)
    | F32  (* `BITPIX = -32`: IEEE-754 binary32 single-precision float. *)
    | F64  (* `BITPIX = -64`: IEEE-754 binary64 double-precision float. *)

  (* Physical scaling metadata `physical = bzero + bscale * raw` and integer `BLANK` sentinel. *)
  type scaling = {
    bscale : real,
    bzero : real,
    blank : Int64.int option
  }

  (* Immutable unboxed strided N-dimensional FITS array (`NAXIS` axes in Fortran/FITS fastest-first order `[NAXIS1, NAXIS2, ...]`). *)
  type t

  (* Summary statistics computed over finite, non-BLANK physical samples. *)
  type stats = {
    validCount : int,
    nanOrBlankCount : int,
    minVal : real,
    maxVal : real,
    mean : real,
    stdDev : real,
    median : real,
    madStd : real (* `1.4826 * MAD` robust standard deviation estimator. *)
  }

  (* ---- Scaling & BITPIX Helpers ---- *)

  (* Identity scaling (`bscale = 1.0`, `bzero = 0.0`, `blank = NONE`). *)
  val unitScaling : scaling

  (* Standard FITS unsigned-16 convention (`BITPIX = 16`, `bzero = 32768.0`, `bscale = 1.0`). *)
  val u16Scaling : scaling

  (* Standard FITS unsigned-32 convention (`BITPIX = 32`, `bzero = 2147483648.0`, `bscale = 1.0`). *)
  val u32Scaling : scaling

  (* `bitpixToInt bp` returns the FITS integer `BITPIX` code (`8`, `16`, `32`, `64`, `~32`, `~64`). *)
  val bitpixToInt : bitpix -> int

  (* `bitpixFromInt n` parses a FITS `BITPIX` integer, returning `NONE` if unrecognized. *)
  val bitpixFromInt : int -> bitpix option

  (* `bytesPerElement bp` returns the element width in bytes (`1`, `2`, `4`, or `8`). *)
  val bytesPerElement : bitpix -> int

  (* ---- Metadata & Shape Queries ---- *)

  (* `bitpixOf a` returns the unboxed element storage type of `a`. *)
  val bitpixOf : t -> bitpix

  (* `scalingOf a` returns the physical scaling metadata `{bscale, bzero, blank}` of `a`. *)
  val scalingOf : t -> scaling

  (* `shape a` returns FITS axis dimensions `[NAXIS1, NAXIS2, ...]` (empty list for `NAXIS = 0`). *)
  val shape : t -> int list

  (* `rank a` returns `NAXIS` (`List.length (shape a)`). *)
  val rank : t -> int

  (* `length a` returns the total element count `product (shape a)`. *)
  val length : t -> int

  (* `stridesBytes a` returns the per-axis byte strides corresponding to `shape a`. *)
  val stridesBytes : t -> int list

  (* `isCompact a` is `true` iff `a` is contiguous from byte offset 0 with minimal FITS-order strides. *)
  val isCompact : t -> bool

  (* ---- Construction & Raw Zero-Copy Views ---- *)

  (* `empty bp` constructs a rank-0 (`NAXIS = 0`) empty FITS array with `bitpix = bp`. *)
  val empty : bitpix -> t

  (* `fromNativeBytes {bitpix, shape, scaling, bytes}` wraps compact native-endian `bytes` without copying. *)
  val fromNativeBytes : {
    bitpix : bitpix,
    shape : int list,
    scaling : scaling,
    bytes : Word8Vector.vector
  } -> t

  (* `fromBigEndianBytes lim {bitpix, shape, scaling, bytes}` decodes wire big-endian FITS bytes into native-endian `t`. *)
  val fromBigEndianBytes : AstroError.limits -> {
    bitpix : bitpix,
    shape : int list,
    scaling : scaling,
    bytes : Word8Vector.vector
  } -> t

  (* `toBigEndianBytes a` encodes `a` as compact big-endian FITS wire bytes. *)
  val toBigEndianBytes : t -> Word8Vector.vector

  (* `fromReals2d {width, height, bitpix} f` builds a 2D `[width, height]` FITS array evaluating `f (x, y)`. *)
  val fromReals2d : {width : int, height : int, bitpix : bitpix} -> (int * int -> real) -> t

  (* `fromRealVector {shape, bitpix} v` constructs a compact FITS array from flat FITS-order `real vector` `v`. *)
  val fromRealVector : {shape : int list, bitpix : bitpix} -> real vector -> t

  (* `rawDescriptor a` exposes the underlying native-endian byte buffer, byte offset, and byte strides in O(1) for future `lib/tensor` handoff. *)
  val rawDescriptor : t -> {
    bitpix : bitpix,
    shape : int list,
    stridesBytes : int list,
    offsetBytes : int,
    bytes : Word8Vector.vector
  }

  (* ---- Indexing, Slicing & Materialization ---- *)

  (* `getPhysical (a, idx)` reads element at FITS-order coordinates `idx` (`[i1, i2, ...]`) with `BZERO`/`BSCALE` applied (`NONE` if `BLANK` or `NaN`). *)
  val getPhysical : t * int list -> real option

  (* `getPhysical2d (a, x, y)` fast-path reads 2D element `(x, y)` (returning `NaN` for `BLANK` or `NaN`). *)
  val getPhysical2d : t * int * int -> real

  (* `getRawInt64 (a, idx)` reads raw unscaled integer element at `idx` (for integer `bitpix`). *)
  val getRawInt64 : t * int list -> Int64.int

  (* `slice (a, ranges)` returns an O(1) zero-copy strided N-D sub-array view over `(start, stop, step)` axis slices. *)
  val slice : t * (int * int * int) list -> t

  (* `extractPlane2d (a, higherIdx)` returns an O(1) zero-copy 2D `[NAXIS1, NAXIS2]` plane fixed at higher-axis indices `higherIdx`. *)
  val extractPlane2d : t * int list -> t

  (* `toCompact a` returns a tightly packed copy (or `a` directly in O(1) if `isCompact a`). *)
  val toCompact : t -> t

  (* `toPhysicalReals a` materializes all elements of `a` into a flat FITS-order `real vector` (`NaN` for `BLANK`). *)
  val toPhysicalReals : t -> real vector

  (* `withScaling (sc, a)` returns an O(1) zero-copy view of `a` retagged with scaling `sc`. *)
  val withScaling : scaling * t -> t

  (* ---- Robust Image Statistics ---- *)

  (* `computeStats a` computes min, max, mean, stdDev, median, and `1.4826 * MAD` over finite non-BLANK elements. *)
  val computeStats : t -> stats

  (* `sigmaClipStats {sigmaLow, sigmaHigh, maxIters} a` computes iterative sigma-clipped `{mean, median, stdDev, count}`. *)
  val sigmaClipStats : {sigmaLow : real, sigmaHigh : real, maxIters : int} -> t -> {
    mean : real,
    median : real,
    stdDev : real,
    count : int
  }

  (* `percentiles (ps, a)` evaluates sorted percentiles `ps` (in `[0.0, 100.0]`) over finite non-BLANK samples. *)
  val percentiles : real list * t -> real list

  (* ---- Scoped Mutable Buffer ---- *)

  (* Scoped mutable native-endian N-D array builder for codecs and in-place numerical fills. *)
  structure Buffer :
  sig
    (* Mutable compact FITS array buffer. *)
    type buffer

    (* `create {bitpix, shape, scaling}` allocates a zero-initialized mutable buffer. *)
    val create : {bitpix : bitpix, shape : int list, scaling : scaling} -> buffer

    (* `withBuffer spec f` creates a buffer, invokes `f`, and freezes it into an immutable `FitsArray.t`. *)
    val withBuffer : {bitpix : bitpix, shape : int list, scaling : scaling} -> (buffer -> unit) -> t

    (* `setPhysical2d (b, x, y, v)` writes physical value `v` (applying inverse scaling) to 2D coordinate `(x, y)`. *)
    val setPhysical2d : buffer * int * int * real -> unit

    (* `setRawInt64 (b, idx, v)` writes raw unscaled integer `v` at N-D index `idx`. *)
    val setRawInt64 : buffer * int list * Int64.int -> unit

    (* `setRawReal (b, idx, v)` writes raw float `v` at N-D index `idx`. *)
    val setRawReal : buffer * int list * real -> unit

    (* `snapshot b` freezes a copy of `b` into an immutable `FitsArray.t`. *)
    val snapshot : buffer -> t
  end
end
