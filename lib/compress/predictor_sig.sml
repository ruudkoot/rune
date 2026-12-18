(* Row differencing predictors for TIFF 6.0, Tech Note 3, and PDF streams.

   Supports TIFF Horizontal differencing (Predictor 2) for 1/2/4/8/16/32-bit
   samples, TIFF Floating-Point differencing (Predictor 3, Adobe Tech Note 3)
   for 16/32/64-bit big-endian floats, and PNG row filters (Predictors 10..15)
   used in PDF FlateDecode and XRef streams.

   Area: Compression and archives *)
signature PREDICTOR =
sig
  (* Predictor algorithm corresponding to TIFF Predictor and PDF DecodeParms codes. *)
  datatype kind =
      PredNone        (* PDF/TIFF code 1: no prediction (identity). *)
    | TiffHorizontal  (* PDF/TIFF code 2: horizontal sample differencing per scanline. *)
    | TiffFloat       (* TIFF Tech Note 3 code 3: floating-point byte-plane transpose and delta. *)
    | PngNone         (* PDF code 10: PNG filter tag 0 (None) on every row. *)
    | PngSub          (* PDF code 11: PNG filter tag 1 (Sub) on every row. *)
    | PngUp           (* PDF code 12: PNG filter tag 2 (Up) on every row. *)
    | PngAverage      (* PDF code 13: PNG filter tag 3 (Average) on every row. *)
    | PngPaeth        (* PDF code 14: PNG filter tag 4 (Paeth) on every row. *)
    | PngOptimum      (* PDF code 15: per-row minimum-SAD PNG filter selection (tags 0..4). *)

  (* Scanline geometry and predictor selection parameters.

     `columns` is the number of pixels per row, `colors` is the number of
     components per pixel, and `bitsPerComponent` is the sample bit depth
     (`1`, `2`, `4`, `8`, `16`, or `32` for `TiffHorizontal` and PNG
     predictors; `16`, `32`, or `64` for `TiffFloat`). *)
  type params = {
    kind : kind,
    columns : int,
    colors : int,
    bitsPerComponent : int
  }

  (* `fromPdfCode code` maps a TIFF/PDF numeric Predictor code to its `kind`, or `NONE` if unknown.

     Maps `1` to `PredNone`, `2` to `TiffHorizontal`, `3` to `TiffFloat`, and
     `10..15` to `PngNone..PngOptimum`.

     Example: `fromPdfCode 2 = SOME TiffHorizontal andalso fromPdfCode 15 = SOME PngOptimum andalso fromPdfCode 99 = NONE` *)
  val fromPdfCode : int -> kind option

  (* `toPdfCode k` returns the TIFF/PDF numeric Predictor code for `k`.

     Example: `toPdfCode TiffFloat = 3 andalso toPdfCode PngPaeth = 14` *)
  val toPdfCode : kind -> int

  (* `apply p data` applies forward prediction to packed scanlines `data`.

     For PNG predictors (`10..15`), each output row is prefixed with a 1-byte
     PNG filter tag (`0..4`). For `TiffHorizontal` and `TiffFloat`, output has
     the same length as `data`.

     Raises: `Deflate.CompressError` on invalid parameters (`"PREDICTOR-PARAM"`)
     or input length not divisible by the raw row byte width (`"PREDICTOR-SIZE"`).

     Example: `let val p = {kind = PngPaeth, columns = 4, colors = 3, bitsPerComponent = 8} val img = Word8Vector.tabulate (24, Word8.fromInt) in unapply p (apply p img) = img end` *)
  val apply : params -> Word8Vector.vector -> Word8Vector.vector

  (* `unapply p data` reverses prediction on `data` to recover raw packed scanlines.

     For PNG predictors (`10..15`), each input row must begin with a valid PNG
     filter tag (`0..4`) followed by the filtered row bytes.

     Raises: `Deflate.CompressError` on invalid parameters (`"PREDICTOR-PARAM"`),
     mismatched row size (`"PREDICTOR-SIZE"`), or invalid PNG filter tags
     (`"PREDICTOR-FILTER"`). *)
  val unapply : params -> Word8Vector.vector -> Word8Vector.vector

  (* `unfilterPngRow {src, srcOff, prev, hasPrev, dst, rowBytes, bpp}` reverses
     one PNG filter-prefixed row at `src[srcOff .. srcOff + rowBytes]`.

     Writes raw scanline bytes into `dst[0 .. rowBytes - 1]`.

     Raises: `Deflate.CompressError` with `"PREDICTOR-FILTER"` on an invalid filter byte (`>= 5`). *)
  val unfilterPngRow : {
    src : Word8Vector.vector,
    srcOff : int,
    prev : Word8Array.array,
    hasPrev : bool,
    dst : Word8Array.array,
    rowBytes : int,
    bpp : int
  } -> unit

  (* `filterPngRow {kind, cur, prev, hasPrev, out, outOff, rowBytes, bpp, trial, best}`
     filters `cur[0 .. rowBytes - 1]` using `kind`.

     Writes the 1-byte filter tag and filtered bytes into
     `out[outOff .. outOff + rowBytes]`.

     Example: `let val cur = Word8Array.tabulate (4, fn i => Word8.fromInt (i + 1)) val prev = Word8Array.array (4, 0w0) val out = Word8Array.array (5, 0w0) val dst = Word8Array.array (4, 0w0) val tr = Word8Array.array (4, 0w0) val bs = Word8Array.array (4, 0w0) val () = filterPngRow {kind = PngOptimum, cur = cur, prev = prev, hasPrev = false, out = out, outOff = 0, rowBytes = 4, bpp = 1, trial = tr, best = bs} val () = unfilterPngRow {src = Word8Array.vector out, srcOff = 0, prev = prev, hasPrev = false, dst = dst, rowBytes = 4, bpp = 1} in Word8Array.vector dst = Word8Array.vector cur end` *)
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
end
