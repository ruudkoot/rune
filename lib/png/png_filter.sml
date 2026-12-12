(* PNG-3 scanline filter reconstruction (all 5 filter types) and encoder
   filtering with adaptive minimum-SAD selection (docs/plans/lib/image.md, M5-M6). *)
structure PngFilter =
struct
  fun bpp (colorType : int, bitDepth : int) : int =
    Int.max (1, (PngChunks.channelsOfColorType colorType * bitDepth) div 8)

  fun rowBytes (width : int, colorType : int, bitDepth : int) : int =
    (width * PngChunks.channelsOfColorType colorType * bitDepth + 7) div 8

  fun paethPredictor (a : int, b : int, c : int) : int =
    let
      val p = a + b - c
      val pa = if p >= a then p - a else a - p
      val pb = if p >= b then p - b else b - p
      val pc = if p >= c then p - c else c - p
    in
      if pa <= pb andalso pa <= pc then a
      else if pb <= pc then b
      else c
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
    let
      val ft = Word8.toInt (Word8Vector.sub (src, srcOff))
      val dataOff = srcOff + 1
    in
      case ft of
        0 =>
          let
            fun loop i =
              if i >= rowBytes then ()
              else
                (Word8Array.update (dst, i, Word8Vector.sub (src, dataOff + i));
                 loop (i + 1))
          in
            loop 0
          end
      | 1 =>
          let
            fun loop i =
              if i >= rowBytes then ()
              else
                let
                  val x = Word8Vector.sub (src, dataOff + i)
                  val v =
                    if i < bpp then x
                    else Word8.+ (x, Word8Array.sub (dst, i - bpp))
                in
                  Word8Array.update (dst, i, v);
                  loop (i + 1)
                end
          in
            loop 0
          end
      | 2 =>
          if not hasPrev then
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  (Word8Array.update (dst, i, Word8Vector.sub (src, dataOff + i));
                   loop (i + 1))
            in
              loop 0
            end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8Vector.sub (src, dataOff + i)
                    val b = Word8Array.sub (prev, i)
                  in
                    Word8Array.update (dst, i, Word8.+ (x, b));
                    loop (i + 1)
                  end
            in
              loop 0
            end
      | 3 =>
          if not hasPrev then
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (dst, i - bpp))
                    val v = (x + (a div 2)) mod 256
                  in
                    Word8Array.update (dst, i, Word8.fromInt v);
                    loop (i + 1)
                  end
            in
              loop 0
            end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (dst, i - bpp))
                    val b = Word8.toInt (Word8Array.sub (prev, i))
                    val v = (x + ((a + b) div 2)) mod 256
                  in
                    Word8Array.update (dst, i, Word8.fromInt v);
                    loop (i + 1)
                  end
            in
              loop 0
            end
      | 4 =>
          if not hasPrev then
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (dst, i - bpp))
                    val pr = paethPredictor (a, 0, 0)
                    val v = (x + pr) mod 256
                  in
                    Word8Array.update (dst, i, Word8.fromInt v);
                    loop (i + 1)
                  end
            in
              loop 0
            end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (dst, i - bpp))
                    val b = Word8.toInt (Word8Array.sub (prev, i))
                    val c = if i < bpp then 0 else Word8.toInt (Word8Array.sub (prev, i - bpp))
                    val pr = paethPredictor (a, b, c)
                    val v = (x + pr) mod 256
                  in
                    Word8Array.update (dst, i, Word8.fromInt v);
                    loop (i + 1)
                  end
            in
              loop 0
            end
      | _ =>
          PngChunks.fail (PngChunks.InvalidFilter, NONE,
                          "invalid PNG scanline filter type " ^ Int.toString ft)
    end

  fun signedAbsByte (w : Word8.word) : int =
    let val b = Word8.toInt w
    in if b < 128 then b else 256 - b end

  fun applyFilterAndSad (
    ft : int,
    cur : Word8Array.array,
    prev : Word8Array.array,
    hasPrev : bool,
    dst : Word8Array.array,
    dstOff : int,
    rowBytes : int,
    bpp : int
  ) : int =
    case ft of
      0 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let val x = Word8Array.sub (cur, i)
              in
                Word8Array.update (dst, dstOff + i, x);
                loop (i + 1, sad + signedAbsByte x)
              end
        in
          loop (0, 0)
        end
    | 1 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if i < bpp then x else Word8.- (x, Word8Array.sub (cur, i - bpp))
              in
                Word8Array.update (dst, dstOff + i, f);
                loop (i + 1, sad + signedAbsByte f)
              end
        in
          loop (0, 0)
        end
    | 2 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if hasPrev then Word8.- (x, Word8Array.sub (prev, i)) else x
              in
                Word8Array.update (dst, dstOff + i, f);
                loop (i + 1, sad + signedAbsByte f)
              end
        in
          loop (0, 0)
        end
    | 3 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val f = Word8.fromInt ((x - ((a + b) div 2)) mod 256)
              in
                Word8Array.update (dst, dstOff + i, f);
                loop (i + 1, sad + signedAbsByte f)
              end
        in
          loop (0, 0)
        end
    | _ =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val c = if hasPrev andalso i >= bpp then Word8.toInt (Word8Array.sub (prev, i - bpp)) else 0
                val pr = paethPredictor (a, b, c)
                val f = Word8.fromInt ((x - pr) mod 256)
              in
                Word8Array.update (dst, dstOff + i, f);
                loop (i + 1, sad + signedAbsByte f)
              end
        in
          loop (0, 0)
        end

  type scratch = {
    trial : Word8Array.array,
    best : Word8Array.array
  }

  fun makeScratch (rowBytes : int) : scratch = {
    trial = Word8Array.array (rowBytes, 0w0),
    best = Word8Array.array (rowBytes, 0w0)
  }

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
    let
      fun emitFixed (ft : int) =
        (Word8Array.update (out, outOff, Word8.fromInt ft);
         ignore (applyFilterAndSad (ft, cur, prev, hasPrev, out, outOff + 1, rowBytes, bpp)))
    in
      case strategy of
        PngChunks.FilterNone => emitFixed 0
      | PngChunks.FilterSub => emitFixed 1
      | PngChunks.FilterUp => emitFixed 2
      | PngChunks.FilterAverage => emitFixed 3
      | PngChunks.FilterPaeth => emitFixed 4
      | PngChunks.Adaptive =>
          if not allowAdaptive then emitFixed 0
          else
            let
              val trial = #trial scratch
              val best = #best scratch
              val bestSad = ref (applyFilterAndSad (0, cur, prev, hasPrev, best, 0, rowBytes, bpp))
              val bestFt = ref 0
              fun tryFt ft =
                if ft > 4 then ()
                else
                  let
                    val sad = applyFilterAndSad (ft, cur, prev, hasPrev, trial, 0, rowBytes, bpp)
                  in
                    if sad < !bestSad then
                      (bestSad := sad;
                       bestFt := ft;
                       Word8ArraySlice.copy {
                         src = Word8ArraySlice.slice (trial, 0, SOME rowBytes),
                         dst = best,
                         di = 0
                       })
                    else ();
                    tryFt (ft + 1)
                  end
              val () = tryFt 1
            in
              Word8Array.update (out, outOff, Word8.fromInt (!bestFt));
              Word8ArraySlice.copy {
                src = Word8ArraySlice.slice (best, 0, SOME rowBytes),
                dst = out,
                di = outOff + 1
              }
            end
    end
end
