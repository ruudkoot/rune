(* PNG-3 scanline filter reconstruction (all 5 filter types) and encoder
   filtering with adaptive minimum-SAD selection (docs/plans/lib/image.md, M5-M6). *)
structure PngFilter =
struct
  fun bpp (colorType : int, bitDepth : int) : int =
    Int.max (1, (PngChunks.channelsOfColorType colorType * bitDepth) div 8)

  fun rowBytes (width : int, colorType : int, bitDepth : int) : int =
    let
      val chans = PngChunks.channelsOfColorType colorType
    in
      if width <= 0 orelse chans <= 0 then
        PngChunks.fail (PngChunks.InvalidHeader, NONE, "non-positive scanline width or channels")
      else if bitDepth < 8 then
        let val spb = 8 div bitDepth
        in (width - 1) div spb + 1 end
      else
        let
          val bytesPerPx = chans * (bitDepth div 8)
          val maxI =
            case Int.maxInt of
              SOME m => m
            | NONE => 4611686018427387903
        in
          if width > maxI div bytesPerPx then
            PngChunks.fail (PngChunks.LimitExceeded, NONE, "PNG scanline width overflows integer")
          else
            width * bytesPerPx
        end
    end

  fun unfilterRow {
    src : Word8Vector.vector,
    srcOff : int,
    prev : Word8Array.array,
    hasPrev : bool,
    dst : Word8Array.array,
    rowBytes : int,
    bpp : int
  } : unit =
    Predictor.unfilterPngRow {
      src = src,
      srcOff = srcOff,
      prev = prev,
      hasPrev = hasPrev,
      dst = dst,
      rowBytes = rowBytes,
      bpp = bpp
    }
    handle Deflate.CompressError {message, ...} =>
      PngChunks.fail (PngChunks.InvalidFilter, NONE, message)

  type scratch = {
    trial : Word8Array.array,
    best : Word8Array.array
  }

  fun makeScratch (rowBytes : int) : scratch = {
    trial = Word8Array.array (rowBytes, 0w0),
    best = Word8Array.array (rowBytes, 0w0)
  }

  fun toPredictorKind (strategy : PngChunks.filter_strategy, allowAdaptive : bool) : Predictor.kind =
    case strategy of
      PngChunks.FilterNone => Predictor.PngNone
    | PngChunks.FilterSub => Predictor.PngSub
    | PngChunks.FilterUp => Predictor.PngUp
    | PngChunks.FilterAverage => Predictor.PngAverage
    | PngChunks.FilterPaeth => Predictor.PngPaeth
    | PngChunks.Adaptive =>
        if allowAdaptive then Predictor.PngOptimum
        else Predictor.PngNone

  fun filterRow {
    strategy : PngChunks.filter_strategy,
    allowAdaptive : bool,
    cur : Word8Array.array,
    prev : Word8Array.array,
    hasPrev : bool,
    out : Word8Array.array,
    outOff : int,
    rowBytes : int,
    bpp : int,
    scratch : scratch
  } : unit =
    Predictor.filterPngRow {
      kind = toPredictorKind (strategy, allowAdaptive),
      cur = cur,
      prev = prev,
      hasPrev = hasPrev,
      out = out,
      outOff = outOff,
      rowBytes = rowBytes,
      bpp = bpp,
      trial = #trial scratch,
      best = #best scratch
    }
end
