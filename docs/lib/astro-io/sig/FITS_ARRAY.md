# signature FITS_ARRAY

[Astronomy and astrophysics I/O](../README.md) &rsaquo; Science and engineering &rsaquo; **FITS_ARRAY**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 43 of 43 entries documented |
| Tests | not listed |
| Source | [lib/astro/io/fits\_array\_sig.sml](../../../../lib/astro/io/fits_array_sig.sml) |

## Synopsis

```sml
signature FITS_ARRAY
structure FitsArray :> FITS_ARRAY
```

| Implementation |  | Source |
| --- | --- | --- |
| [`FitsArray`](../str/FitsArray.md) | Unboxed `Word8Vector`\-backed strided N-dimensional FITS array container (`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions, O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy raw byte descriptor for future `lib/tensor` handoff). | [lib/astro/io/fits\_array.sml](../../../../lib/astro/io/fits_array.sml) |

Unboxed [`Word8Vector`](../../basis/str/Word8Vector.md)\-backed strided N-dimensional FITS array container
(`BITPIX` 8/16/32/64/-32/-64, `BZERO`/`BSCALE`/`BLANK`, unsigned conventions,
O(1) slicing, scoped mutable buffer, robust image statistics, and zero-copy
raw byte descriptor for future `lib/tensor` handoff).

## Contents

[Types](#types) &middot;
[Scaling &amp; BITPIX Helpers](#scaling--bitpix-helpers) &middot;
[Metadata &amp; Shape Queries](#metadata--shape-queries) &middot;
[Construction &amp; Raw Zero-Copy Views](#construction--raw-zero-copy-views) &middot;
[Indexing, Slicing &amp; Materialization](#indexing-slicing--materialization) &middot;
[Robust Image Statistics](#robust-image-statistics) &middot;
[Scoped Mutable Buffer](#scoped-mutable-buffer)

## Interface

<pre>
signature FITS_ARRAY =
sig
  datatype <a href="#type-bitpix">bitpix</a> =
      <a href="#con-u8">U8</a>
    | <a href="#con-i16">I16</a>
    | <a href="#con-i32">I32</a>
    | <a href="#con-i64">I64</a>
    | <a href="#con-f32">F32</a>
    | <a href="#con-f64">F64</a>
  type <a href="#type-scaling">scaling</a> = {
    <a href="#fld-scaling.bscale">bscale</a> : real,
    <a href="#fld-scaling.bzero">bzero</a> : real,
    <a href="#fld-scaling.blank">blank</a> : Int64.int option
  }
  type <a href="#type-t">t</a>
  type <a href="#type-stats">stats</a> = {
    <a href="#fld-stats.validcount">validCount</a> : int,
    <a href="#fld-stats.nanorblankcount">nanOrBlankCount</a> : int,
    <a href="#fld-stats.minval">minVal</a> : real,
    <a href="#fld-stats.maxval">maxVal</a> : real,
    <a href="#fld-stats.mean">mean</a> : real,
    <a href="#fld-stats.stddev">stdDev</a> : real,
    <a href="#fld-stats.median">median</a> : real,
    <a href="#fld-stats.madstd">madStd</a> : real
  }
  val <a href="#val-unitscaling">unitScaling</a> : scaling
  val <a href="#val-u16scaling">u16Scaling</a> : scaling
  val <a href="#val-u32scaling">u32Scaling</a> : scaling
  val <a href="#val-bitpixtoint">bitpixToInt</a> : bitpix -&gt; int
  val <a href="#val-bitpixfromint">bitpixFromInt</a> : int -&gt; bitpix option
  val <a href="#val-bytesperelement">bytesPerElement</a> : bitpix -&gt; int
  val <a href="#val-bitpixof">bitpixOf</a> : t -&gt; bitpix
  val <a href="#val-scalingof">scalingOf</a> : t -&gt; scaling
  val <a href="#val-shape">shape</a> : t -&gt; int list
  val <a href="#val-rank">rank</a> : t -&gt; int
  val <a href="#val-length">length</a> : t -&gt; int
  val <a href="#val-stridesbytes">stridesBytes</a> : t -&gt; int list
  val <a href="#val-iscompact">isCompact</a> : t -&gt; bool
  val <a href="#val-empty">empty</a> : bitpix -&gt; t
  val <a href="#val-fromnativebytes">fromNativeBytes</a> : {
    <a href="#fld-fromnativebytes.bitpix">bitpix</a> : bitpix,
    <a href="#fld-fromnativebytes.shape">shape</a> : int list,
    <a href="#fld-fromnativebytes.scaling">scaling</a> : scaling,
    <a href="#fld-fromnativebytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-frombigendianbytes">fromBigEndianBytes</a> : AstroError.limits -&gt; {
    <a href="#fld-frombigendianbytes.bitpix">bitpix</a> : bitpix,
    <a href="#fld-frombigendianbytes.shape">shape</a> : int list,
    <a href="#fld-frombigendianbytes.scaling">scaling</a> : scaling,
    <a href="#fld-frombigendianbytes.bytes">bytes</a> : Word8Vector.vector
  } -&gt; t
  val <a href="#val-tobigendianbytes">toBigEndianBytes</a> : t -&gt; Word8Vector.vector
  val <a href="#val-fromreals2d">fromReals2d</a> : {<a href="#fld-fromreals2d.width">width</a> : int, <a href="#fld-fromreals2d.height">height</a> : int, <a href="#fld-fromreals2d.bitpix">bitpix</a> : bitpix} -&gt; (int * int -&gt; real) -&gt; t
  val <a href="#val-fromrealvector">fromRealVector</a> : {<a href="#fld-fromrealvector.shape">shape</a> : int list, <a href="#fld-fromrealvector.bitpix">bitpix</a> : bitpix} -&gt; real vector -&gt; t
  val <a href="#val-rawdescriptor">rawDescriptor</a> : t -&gt; {
    <a href="#fld-rawdescriptor.bitpix">bitpix</a> : bitpix,
    <a href="#fld-rawdescriptor.shape">shape</a> : int list,
    <a href="#fld-rawdescriptor.stridesbytes">stridesBytes</a> : int list,
    <a href="#fld-rawdescriptor.offsetbytes">offsetBytes</a> : int,
    <a href="#fld-rawdescriptor.bytes">bytes</a> : Word8Vector.vector
  }
  val <a href="#val-getphysical">getPhysical</a> : t * int list -&gt; real option
  val <a href="#val-getphysical2d">getPhysical2d</a> : t * int * int -&gt; real
  val <a href="#val-getrawint64">getRawInt64</a> : t * int list -&gt; Int64.int
  val <a href="#val-slice">slice</a> : t * (int * int * int) list -&gt; t
  val <a href="#val-extractplane2d">extractPlane2d</a> : t * int list -&gt; t
  val <a href="#val-tocompact">toCompact</a> : t -&gt; t
  val <a href="#val-tophysicalreals">toPhysicalReals</a> : t -&gt; real vector
  val <a href="#val-withscaling">withScaling</a> : scaling * t -&gt; t
  val <a href="#val-computestats">computeStats</a> : t -&gt; stats
  val <a href="#val-sigmaclipstats">sigmaClipStats</a> : {<a href="#fld-sigmaclipstats.sigmalow">sigmaLow</a> : real, <a href="#fld-sigmaclipstats.sigmahigh">sigmaHigh</a> : real, <a href="#fld-sigmaclipstats.maxiters">maxIters</a> : int} -&gt; t -&gt; {
    mean : real,
    median : real,
    stdDev : real,
    count : int
  }
  val <a href="#val-percentiles">percentiles</a> : real list * t -&gt; real list
  structure <a href="#str-buffer">Buffer</a> :
  sig
    type <a href="#type-buffer.buffer">buffer</a>
    val <a href="#val-buffer.create">create</a> : {<a href="#fld-buffer.create.bitpix">bitpix</a> : bitpix, <a href="#fld-buffer.create.shape">shape</a> : int list, <a href="#fld-buffer.create.scaling">scaling</a> : scaling} -&gt; buffer
    val <a href="#val-buffer.withbuffer">withBuffer</a> : {<a href="#fld-buffer.withbuffer.bitpix">bitpix</a> : bitpix, <a href="#fld-buffer.withbuffer.shape">shape</a> : int list, <a href="#fld-buffer.withbuffer.scaling">scaling</a> : scaling} -&gt; (buffer -&gt; unit) -&gt; t
    val <a href="#val-buffer.setphysical2d">setPhysical2d</a> : buffer * int * int * real -&gt; unit
    val <a href="#val-buffer.setrawint64">setRawInt64</a> : buffer * int list * Int64.int -&gt; unit
    val <a href="#val-buffer.setrawreal">setRawReal</a> : buffer * int list * real -&gt; unit
    val <a href="#val-buffer.snapshot">snapshot</a> : buffer -&gt; t
  end
end
</pre>

## Types

### <a name="type-bitpix"></a>`bitpix`

```sml
datatype bitpix =
    U8
  | I16
  | I32
  | I64
  | F32
  | F64
```

Standard FITS 4.0 `BITPIX` wire storage types (stored native-endian in memory, big-endian in FITS files).

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-u8"></a>`U8` |  | `BITPIX = 8`: unsigned 8-bit integer (`0..255`). |
| <a name="con-i16"></a>`I16` |  | `BITPIX = 16`: signed 16-bit two's-complement integer. |
| <a name="con-i32"></a>`I32` |  | `BITPIX = 32`: signed 32-bit two's-complement integer. |
| <a name="con-i64"></a>`I64` |  | `BITPIX = 64`: signed 64-bit two's-complement integer. |
| <a name="con-f32"></a>`F32` |  | `BITPIX = -32`: IEEE-754 binary32 single-precision float. |
| <a name="con-f64"></a>`F64` |  | `BITPIX = -64`: IEEE-754 binary64 double-precision float. |

### <a name="type-scaling"></a>`scaling`

```sml
type scaling = {
  bscale : real,
  bzero : real,
  blank : Int64.int option
}
```

Physical scaling metadata `physical = bzero + bscale * raw` and integer `BLANK` sentinel.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-scaling.bscale"></a>`bscale` | `real` |  |
| <a name="fld-scaling.bzero"></a>`bzero` | `real` |  |
| <a name="fld-scaling.blank"></a>`blank` | `Int64.int option` |  |

### <a name="type-t"></a>`t`

```sml
type t
```

Immutable unboxed strided N-dimensional FITS array (`NAXIS` axes in Fortran/FITS fastest-first order `[NAXIS1, NAXIS2, ...]`).

### <a name="type-stats"></a>`stats`

```sml
type stats = {
  validCount : int,
  nanOrBlankCount : int,
  minVal : real,
  maxVal : real,
  mean : real,
  stdDev : real,
  median : real,
  madStd : real
}
```

Summary statistics computed over finite, non-BLANK physical samples.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-stats.validcount"></a>`validCount` | `int` |  |
| <a name="fld-stats.nanorblankcount"></a>`nanOrBlankCount` | `int` |  |
| <a name="fld-stats.minval"></a>`minVal` | `real` |  |
| <a name="fld-stats.maxval"></a>`maxVal` | `real` |  |
| <a name="fld-stats.mean"></a>`mean` | `real` |  |
| <a name="fld-stats.stddev"></a>`stdDev` | `real` |  |
| <a name="fld-stats.median"></a>`median` | `real` |  |
| <a name="fld-stats.madstd"></a>`madStd` | `real` | `1.4826 * MAD` robust standard deviation estimator. |

## Scaling &amp; BITPIX Helpers

### <a name="val-unitscaling"></a>`unitScaling`

```sml
val unitScaling : scaling
```

Identity scaling (`bscale = 1.0`, `bzero = 0.0`, `blank = NONE`).

### <a name="val-u16scaling"></a>`u16Scaling`

```sml
val u16Scaling : scaling
```

Standard FITS unsigned-16 convention (`BITPIX = 16`, `bzero = 32768.0`, `bscale = 1.0`).

### <a name="val-u32scaling"></a>`u32Scaling`

```sml
val u32Scaling : scaling
```

Standard FITS unsigned-32 convention (`BITPIX = 32`, `bzero = 2147483648.0`, `bscale = 1.0`).

### <a name="val-bitpixtoint"></a>`bitpixToInt`

```sml
val bitpixToInt : bitpix -> int
```

`bitpixToInt bp` returns the FITS integer `BITPIX` code (`8`, `16`, `32`, `64`, `~32`, `~64`).

### <a name="val-bitpixfromint"></a>`bitpixFromInt`

```sml
val bitpixFromInt : int -> bitpix option
```

`bitpixFromInt n` parses a FITS `BITPIX` integer, returning `NONE` if unrecognized.

### <a name="val-bytesperelement"></a>`bytesPerElement`

```sml
val bytesPerElement : bitpix -> int
```

`bytesPerElement bp` returns the element width in bytes (`1`, `2`, `4`, or `8`).

## Metadata &amp; Shape Queries

### <a name="val-bitpixof"></a>`bitpixOf`

```sml
val bitpixOf : t -> bitpix
```

`bitpixOf a` returns the unboxed element storage type of `a`.

### <a name="val-scalingof"></a>`scalingOf`

```sml
val scalingOf : t -> scaling
```

`scalingOf a` returns the physical scaling metadata `{bscale, bzero, blank}` of `a`.

### <a name="val-shape"></a>`shape`

```sml
val shape : t -> int list
```

`shape a` returns FITS axis dimensions `[NAXIS1, NAXIS2, ...]` (empty list for `NAXIS = 0`).

### <a name="val-rank"></a>`rank`

```sml
val rank : t -> int
```

`rank a` returns `NAXIS` (`List.length (shape a)`).

### <a name="val-length"></a>`length`

```sml
val length : t -> int
```

`length a` returns the total element count `product (shape a)`.

### <a name="val-stridesbytes"></a>`stridesBytes`

```sml
val stridesBytes : t -> int list
```

`stridesBytes a` returns the per-axis byte strides corresponding to `shape a`.

### <a name="val-iscompact"></a>`isCompact`

```sml
val isCompact : t -> bool
```

`isCompact a` is `true` iff `a` is contiguous from byte offset 0 with minimal FITS-order strides.

## Construction &amp; Raw Zero-Copy Views

### <a name="val-empty"></a>`empty`

```sml
val empty : bitpix -> t
```

`empty bp` constructs a rank-0 (`NAXIS = 0`) empty FITS array with `bitpix = bp`.

### <a name="val-fromnativebytes"></a>`fromNativeBytes`

```sml
val fromNativeBytes : {
  bitpix : bitpix,
  shape : int list,
  scaling : scaling,
  bytes : Word8Vector.vector
} -> t
```

`fromNativeBytes {bitpix, shape, scaling, bytes}` wraps compact native-endian `bytes` without copying.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromnativebytes.bitpix"></a>`bitpix` | `bitpix` |  |
| <a name="fld-fromnativebytes.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromnativebytes.scaling"></a>`scaling` | `scaling` |  |
| <a name="fld-fromnativebytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-frombigendianbytes"></a>`fromBigEndianBytes`

```sml
val fromBigEndianBytes : AstroError.limits -> {
  bitpix : bitpix,
  shape : int list,
  scaling : scaling,
  bytes : Word8Vector.vector
} -> t
```

`fromBigEndianBytes lim {bitpix, shape, scaling, bytes}` decodes wire big-endian FITS bytes into native-endian [`t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-frombigendianbytes.bitpix"></a>`bitpix` | `bitpix` |  |
| <a name="fld-frombigendianbytes.shape"></a>`shape` | `int list` |  |
| <a name="fld-frombigendianbytes.scaling"></a>`scaling` | `scaling` |  |
| <a name="fld-frombigendianbytes.bytes"></a>`bytes` | `Word8Vector.vector` |  |

### <a name="val-tobigendianbytes"></a>`toBigEndianBytes`

```sml
val toBigEndianBytes : t -> Word8Vector.vector
```

`toBigEndianBytes a` encodes `a` as compact big-endian FITS wire bytes.

### <a name="val-fromreals2d"></a>`fromReals2d`

```sml
val fromReals2d : {width : int, height : int, bitpix : bitpix} -> (int * int -> real) -> t
```

`fromReals2d {width, height, bitpix} f` builds a 2D `[width, height]` FITS array evaluating `f (x, y)`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromreals2d.width"></a>`width` | `int` |  |
| <a name="fld-fromreals2d.height"></a>`height` | `int` |  |
| <a name="fld-fromreals2d.bitpix"></a>`bitpix` | `bitpix` |  |

### <a name="val-fromrealvector"></a>`fromRealVector`

```sml
val fromRealVector : {shape : int list, bitpix : bitpix} -> real vector -> t
```

`fromRealVector {shape, bitpix} v` constructs a compact FITS array from flat FITS-order `real vector` `v`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-fromrealvector.shape"></a>`shape` | `int list` |  |
| <a name="fld-fromrealvector.bitpix"></a>`bitpix` | `bitpix` |  |

### <a name="val-rawdescriptor"></a>`rawDescriptor`

```sml
val rawDescriptor : t -> {
  bitpix : bitpix,
  shape : int list,
  stridesBytes : int list,
  offsetBytes : int,
  bytes : Word8Vector.vector
}
```

`rawDescriptor a` exposes the underlying native-endian byte buffer, byte offset, and byte strides in O(1) for future `lib/tensor` handoff.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-rawdescriptor.bitpix"></a>`bitpix` | `bitpix` |  |
| <a name="fld-rawdescriptor.shape"></a>`shape` | `int list` |  |
| <a name="fld-rawdescriptor.stridesbytes"></a>`stridesBytes` | `int list` |  |
| <a name="fld-rawdescriptor.offsetbytes"></a>`offsetBytes` | `int` |  |
| <a name="fld-rawdescriptor.bytes"></a>`bytes` | `Word8Vector.vector` |  |

## Indexing, Slicing &amp; Materialization

### <a name="val-getphysical"></a>`getPhysical`

```sml
val getPhysical : t * int list -> real option
```

`getPhysical (a, idx)` reads element at FITS-order coordinates `idx` (`[i1, i2, ...]`) with `BZERO`/`BSCALE` applied (`NONE` if `BLANK` or `NaN`).

### <a name="val-getphysical2d"></a>`getPhysical2d`

```sml
val getPhysical2d : t * int * int -> real
```

`getPhysical2d (a, x, y)` fast-path reads 2D element `(x, y)` (returning `NaN` for `BLANK` or `NaN`).

### <a name="val-getrawint64"></a>`getRawInt64`

```sml
val getRawInt64 : t * int list -> Int64.int
```

`getRawInt64 (a, idx)` reads raw unscaled integer element at `idx` (for integer [`bitpix`](#type-bitpix)).

### <a name="val-slice"></a>`slice`

```sml
val slice : t * (int * int * int) list -> t
```

`slice (a, ranges)` returns an O(1) zero-copy strided N-D sub-array view over `(start, stop, step)` axis slices.

### <a name="val-extractplane2d"></a>`extractPlane2d`

```sml
val extractPlane2d : t * int list -> t
```

`extractPlane2d (a, higherIdx)` returns an O(1) zero-copy 2D `[NAXIS1, NAXIS2]` plane fixed at higher-axis indices `higherIdx`.

### <a name="val-tocompact"></a>`toCompact`

```sml
val toCompact : t -> t
```

`toCompact a` returns a tightly packed copy (or `a` directly in O(1) if `isCompact a`).

### <a name="val-tophysicalreals"></a>`toPhysicalReals`

```sml
val toPhysicalReals : t -> real vector
```

`toPhysicalReals a` materializes all elements of `a` into a flat FITS-order `real vector` (`NaN` for `BLANK`).

### <a name="val-withscaling"></a>`withScaling`

```sml
val withScaling : scaling * t -> t
```

`withScaling (sc, a)` returns an O(1) zero-copy view of `a` retagged with scaling `sc`.

## Robust Image Statistics

### <a name="val-computestats"></a>`computeStats`

```sml
val computeStats : t -> stats
```

`computeStats a` computes min, max, mean, stdDev, median, and `1.4826 * MAD` over finite non-BLANK elements.

### <a name="val-sigmaclipstats"></a>`sigmaClipStats`

```sml
val sigmaClipStats : {sigmaLow : real, sigmaHigh : real, maxIters : int} -> t -> {
  mean : real,
  median : real,
  stdDev : real,
  count : int
}
```

`sigmaClipStats {sigmaLow, sigmaHigh, maxIters} a` computes iterative sigma-clipped `{mean, median, stdDev, count}`.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-sigmaclipstats.sigmalow"></a>`sigmaLow` | `real` |  |
| <a name="fld-sigmaclipstats.sigmahigh"></a>`sigmaHigh` | `real` |  |
| <a name="fld-sigmaclipstats.maxiters"></a>`maxIters` | `int` |  |

### <a name="val-percentiles"></a>`percentiles`

```sml
val percentiles : real list * t -> real list
```

`percentiles (ps, a)` evaluates sorted percentiles `ps` (in `[0.0, 100.0]`) over finite non-BLANK samples.

## Scoped Mutable Buffer

### <a name="str-buffer"></a>`Buffer`

Scoped mutable native-endian N-D array builder for codecs and in-place numerical fills.

#### <a name="type-buffer.buffer"></a>`buffer`

```sml
type buffer
```

Mutable compact FITS array buffer.

#### <a name="val-buffer.create"></a>`create`

```sml
val create : {bitpix : bitpix, shape : int list, scaling : scaling} -> buffer
```

`create {bitpix, shape, scaling}` allocates a zero-initialized mutable buffer.

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.create.bitpix"></a>`bitpix` | `bitpix` |  |
| <a name="fld-buffer.create.shape"></a>`shape` | `int list` |  |
| <a name="fld-buffer.create.scaling"></a>`scaling` | `scaling` |  |

#### <a name="val-buffer.withbuffer"></a>`withBuffer`

```sml
val withBuffer : {bitpix : bitpix, shape : int list, scaling : scaling} -> (buffer -> unit) -> t
```

`withBuffer spec f` creates a buffer, invokes `f`, and freezes it into an immutable [`FitsArray.t`](#type-t).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-buffer.withbuffer.bitpix"></a>`bitpix` | `bitpix` |  |
| <a name="fld-buffer.withbuffer.shape"></a>`shape` | `int list` |  |
| <a name="fld-buffer.withbuffer.scaling"></a>`scaling` | `scaling` |  |

#### <a name="val-buffer.setphysical2d"></a>`setPhysical2d`

```sml
val setPhysical2d : buffer * int * int * real -> unit
```

`setPhysical2d (b, x, y, v)` writes physical value `v` (applying inverse scaling) to 2D coordinate `(x, y)`.

#### <a name="val-buffer.setrawint64"></a>`setRawInt64`

```sml
val setRawInt64 : buffer * int list * Int64.int -> unit
```

`setRawInt64 (b, idx, v)` writes raw unscaled integer `v` at N-D index `idx`.

#### <a name="val-buffer.setrawreal"></a>`setRawReal`

```sml
val setRawReal : buffer * int list * real -> unit
```

`setRawReal (b, idx, v)` writes raw float `v` at N-D index `idx`.

#### <a name="val-buffer.snapshot"></a>`snapshot`

```sml
val snapshot : buffer -> t
```

`snapshot b` freezes a copy of `b` into an immutable [`FitsArray.t`](#type-t).

---

<sub>Generated by runedoc from lib/astro/io/fits\_array\_sig.sml; do not edit.</sub>
