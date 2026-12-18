# signature PREDICTOR

[Compression](../README.md) &rsaquo; Compression and archives &rsaquo; **PREDICTOR**

|  |  |
| --- | --- |
| Status | required |
| Implementations | 1 |
| Documentation | 8 of 8 entries documented |
| Tests | not listed |
| Source | [lib/compress/predictor\_sig.sml](../../../../lib/compress/predictor_sig.sml) |

## Synopsis

```sml
signature PREDICTOR
structure Predictor :> PREDICTOR
```

| Implementation |  | Source |
| --- | --- | --- |
| [`Predictor`](../str/Predictor.md) | TIFF Horizontal (2), TIFF Floating-Point (3, Adobe Tech Note 3), and PNG (10..15) row differencing predictors. | [lib/compress/predictor.sml](../../../../lib/compress/predictor.sml) |

Row differencing predictors for TIFF 6.0, Tech Note 3, and PDF streams.

Supports TIFF Horizontal differencing (Predictor 2) for 1/2/4/8/16/32-bit
samples, TIFF Floating-Point differencing (Predictor 3, Adobe Tech Note 3)
for 16/32/64-bit big-endian floats, and PNG row filters (Predictors 10..15)
used in PDF FlateDecode and XRef streams.

## Interface

<pre>
signature PREDICTOR =
sig
  datatype <a href="#type-kind">kind</a> =
      <a href="#con-prednone">PredNone</a>
    | <a href="#con-tiffhorizontal">TiffHorizontal</a>
    | <a href="#con-tifffloat">TiffFloat</a>
    | <a href="#con-pngnone">PngNone</a>
    | <a href="#con-pngsub">PngSub</a>
    | <a href="#con-pngup">PngUp</a>
    | <a href="#con-pngaverage">PngAverage</a>
    | <a href="#con-pngpaeth">PngPaeth</a>
    | <a href="#con-pngoptimum">PngOptimum</a>
  type <a href="#type-params">params</a> = {
    <a href="#fld-params.kind">kind</a> : kind,
    <a href="#fld-params.columns">columns</a> : int,
    <a href="#fld-params.colors">colors</a> : int,
    <a href="#fld-params.bitspercomponent">bitsPerComponent</a> : int
  }
  val <a href="#val-frompdfcode">fromPdfCode</a> : int -&gt; kind option
  val <a href="#val-topdfcode">toPdfCode</a> : kind -&gt; int
  val <a href="#val-apply">apply</a> : params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-unapply">unapply</a> : params -&gt; Word8Vector.vector -&gt; Word8Vector.vector
  val <a href="#val-unfilterpngrow">unfilterPngRow</a> : {
    <a href="#fld-unfilterpngrow.src">src</a> : Word8Vector.vector,
    <a href="#fld-unfilterpngrow.srcoff">srcOff</a> : int,
    <a href="#fld-unfilterpngrow.prev">prev</a> : Word8Array.array,
    <a href="#fld-unfilterpngrow.hasprev">hasPrev</a> : bool,
    <a href="#fld-unfilterpngrow.dst">dst</a> : Word8Array.array,
    <a href="#fld-unfilterpngrow.rowbytes">rowBytes</a> : int,
    <a href="#fld-unfilterpngrow.bpp">bpp</a> : int
  } -&gt; unit
  val <a href="#val-filterpngrow">filterPngRow</a> : {
    <a href="#fld-filterpngrow.kind">kind</a> : kind,
    <a href="#fld-filterpngrow.cur">cur</a> : Word8Array.array,
    <a href="#fld-filterpngrow.prev">prev</a> : Word8Array.array,
    <a href="#fld-filterpngrow.hasprev">hasPrev</a> : bool,
    <a href="#fld-filterpngrow.out">out</a> : Word8Array.array,
    <a href="#fld-filterpngrow.outoff">outOff</a> : int,
    <a href="#fld-filterpngrow.rowbytes">rowBytes</a> : int,
    <a href="#fld-filterpngrow.bpp">bpp</a> : int,
    <a href="#fld-filterpngrow.trial">trial</a> : Word8Array.array,
    <a href="#fld-filterpngrow.best">best</a> : Word8Array.array
  } -&gt; unit
end
</pre>

### <a name="type-kind"></a>`kind`

```sml
datatype kind =
    PredNone
  | TiffHorizontal
  | TiffFloat
  | PngNone
  | PngSub
  | PngUp
  | PngAverage
  | PngPaeth
  | PngOptimum
```

Predictor algorithm corresponding to TIFF Predictor and PDF DecodeParms codes.

| Constructor | Argument | Description |
| --- | --- | --- |
| <a name="con-prednone"></a>`PredNone` |  | PDF/TIFF code 1: no prediction (identity). |
| <a name="con-tiffhorizontal"></a>`TiffHorizontal` |  | PDF/TIFF code 2: horizontal sample differencing per scanline. |
| <a name="con-tifffloat"></a>`TiffFloat` |  | TIFF Tech Note 3 code 3: floating-point byte-plane transpose and delta. |
| <a name="con-pngnone"></a>`PngNone` |  | PDF code 10: PNG filter tag 0 (None) on every row. |
| <a name="con-pngsub"></a>`PngSub` |  | PDF code 11: PNG filter tag 1 (Sub) on every row. |
| <a name="con-pngup"></a>`PngUp` |  | PDF code 12: PNG filter tag 2 (Up) on every row. |
| <a name="con-pngaverage"></a>`PngAverage` |  | PDF code 13: PNG filter tag 3 (Average) on every row. |
| <a name="con-pngpaeth"></a>`PngPaeth` |  | PDF code 14: PNG filter tag 4 (Paeth) on every row. |
| <a name="con-pngoptimum"></a>`PngOptimum` |  | PDF code 15: per-row minimum-SAD PNG filter selection (tags 0..4). |

### <a name="type-params"></a>`params`

```sml
type params = {
  kind : kind,
  columns : int,
  colors : int,
  bitsPerComponent : int
}
```

Scanline geometry and predictor selection parameters.

`columns` is the number of pixels per row, `colors` is the number of
components per pixel, and `bitsPerComponent` is the sample bit depth
(`1`, `2`, `4`, `8`, `16`, or `32` for [`TiffHorizontal`](#con-tiffhorizontal) and PNG
predictors; `16`, `32`, or `64` for [`TiffFloat`](#con-tifffloat)).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-params.kind"></a>`kind` | `kind` |  |
| <a name="fld-params.columns"></a>`columns` | `int` |  |
| <a name="fld-params.colors"></a>`colors` | `int` |  |
| <a name="fld-params.bitspercomponent"></a>`bitsPerComponent` | `int` |  |

### <a name="val-frompdfcode"></a>`fromPdfCode`

```sml
val fromPdfCode : int -> kind option
```

`fromPdfCode code` maps a TIFF/PDF numeric Predictor code to its [`kind`](#type-kind), or `NONE` if unknown.

Maps `1` to [`PredNone`](#con-prednone), `2` to [`TiffHorizontal`](#con-tiffhorizontal), `3` to [`TiffFloat`](#con-tifffloat), and
`10..15` to `PngNone..PngOptimum`.

**Example** `fromPdfCode 2 = SOME TiffHorizontal andalso fromPdfCode 15 = SOME PngOptimum andalso fromPdfCode 99 = NONE`

### <a name="val-topdfcode"></a>`toPdfCode`

```sml
val toPdfCode : kind -> int
```

`toPdfCode k` returns the TIFF/PDF numeric Predictor code for `k`.

**Example** `toPdfCode TiffFloat = 3 andalso toPdfCode PngPaeth = 14`

### <a name="val-apply"></a>`apply`

```sml
val apply : params -> Word8Vector.vector -> Word8Vector.vector
```

`apply p data` applies forward prediction to packed scanlines `data`.

For PNG predictors (`10..15`), each output row is prefixed with a 1-byte
PNG filter tag (`0..4`). For [`TiffHorizontal`](#con-tiffhorizontal) and [`TiffFloat`](#con-tifffloat), output has
the same length as `data`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid parameters (`"PREDICTOR-PARAM"`)
or input length not divisible by the raw row byte width (`"PREDICTOR-SIZE"`).

**Example** `let val p = {kind = PngPaeth, columns = 4, colors = 3, bitsPerComponent = 8} val img = Word8Vector.tabulate (24, Word8.fromInt) in unapply p (apply p img) = img end`

### <a name="val-unapply"></a>`unapply`

```sml
val unapply : params -> Word8Vector.vector -> Word8Vector.vector
```

`unapply p data` reverses prediction on `data` to recover raw packed scanlines.

For PNG predictors (`10..15`), each input row must begin with a valid PNG
filter tag (`0..4`) followed by the filtered row bytes.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) on invalid parameters (`"PREDICTOR-PARAM"`),
mismatched row size (`"PREDICTOR-SIZE"`), or invalid PNG filter tags
(`"PREDICTOR-FILTER"`).

### <a name="val-unfilterpngrow"></a>`unfilterPngRow`

```sml
val unfilterPngRow : {
  src : Word8Vector.vector,
  srcOff : int,
  prev : Word8Array.array,
  hasPrev : bool,
  dst : Word8Array.array,
  rowBytes : int,
  bpp : int
} -> unit
```

`unfilterPngRow {src, srcOff, prev, hasPrev, dst, rowBytes, bpp}` reverses
one PNG filter-prefixed row at `src[srcOff .. srcOff + rowBytes]`.

Writes raw scanline bytes into `dst[0 .. rowBytes - 1]`.

**Raises** [`Deflate.CompressError`](../sig/DEFLATE.md#exn-compresserror) with `"PREDICTOR-FILTER"` on an invalid filter byte (`>= 5`).

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-unfilterpngrow.src"></a>`src` | `Word8Vector.vector` |  |
| <a name="fld-unfilterpngrow.srcoff"></a>`srcOff` | `int` |  |
| <a name="fld-unfilterpngrow.prev"></a>`prev` | `Word8Array.array` |  |
| <a name="fld-unfilterpngrow.hasprev"></a>`hasPrev` | `bool` |  |
| <a name="fld-unfilterpngrow.dst"></a>`dst` | `Word8Array.array` |  |
| <a name="fld-unfilterpngrow.rowbytes"></a>`rowBytes` | `int` |  |
| <a name="fld-unfilterpngrow.bpp"></a>`bpp` | `int` |  |

### <a name="val-filterpngrow"></a>`filterPngRow`

```sml
val filterPngRow : {
  kind : kind,
  cur : Word8Array.array,
  prev : Word8Array.array,
  hasPrev : bool,
  out : Word8Array.array,
  outOff : int,
  rowBytes : int,
  bpp : int,
  trial : Word8Array.array,
  best : Word8Array.array
} -> unit
```

`filterPngRow {kind, cur, prev, hasPrev, out, outOff, rowBytes, bpp, trial, best}`
filters `cur[0 .. rowBytes - 1]` using `kind`.

Writes the 1-byte filter tag and filtered bytes into
`out[outOff .. outOff + rowBytes]`.

**Example** `let val cur = Word8Array.tabulate (4, fn i => Word8.fromInt (i + 1)) val prev = Word8Array.array (4, 0w0) val out = Word8Array.array (5, 0w0) val dst = Word8Array.array (4, 0w0) val tr = Word8Array.array (4, 0w0) val bs = Word8Array.array (4, 0w0) val () = filterPngRow {kind = PngOptimum, cur = cur, prev = prev, hasPrev = false, out = out, outOff = 0, rowBytes = 4, bpp = 1, trial = tr, best = bs} val () = unfilterPngRow {src = Word8Array.vector out, srcOff = 0, prev = prev, hasPrev = false, dst = dst, rowBytes = 4, bpp = 1} in Word8Array.vector dst = Word8Array.vector cur end`

| Field | Type | Description |
| --- | --- | --- |
| <a name="fld-filterpngrow.kind"></a>`kind` | `kind` |  |
| <a name="fld-filterpngrow.cur"></a>`cur` | `Word8Array.array` |  |
| <a name="fld-filterpngrow.prev"></a>`prev` | `Word8Array.array` |  |
| <a name="fld-filterpngrow.hasprev"></a>`hasPrev` | `bool` |  |
| <a name="fld-filterpngrow.out"></a>`out` | `Word8Array.array` |  |
| <a name="fld-filterpngrow.outoff"></a>`outOff` | `int` |  |
| <a name="fld-filterpngrow.rowbytes"></a>`rowBytes` | `int` |  |
| <a name="fld-filterpngrow.bpp"></a>`bpp` | `int` |  |
| <a name="fld-filterpngrow.trial"></a>`trial` | `Word8Array.array` |  |
| <a name="fld-filterpngrow.best"></a>`best` | `Word8Array.array` |  |

---

<sub>Generated by runedoc from lib/compress/predictor\_sig.sml; do not edit.</sub>
