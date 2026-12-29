(* Multi-track genome browser figure renderer over lib/draw and lib/viz. *)

(* Implements: BIO_VIZ_TRACK *)
structure BioVizTrack :> BIO_VIZ_TRACK =
struct
  datatype track =
      RulerTrack of {label : string}
    | GeneTrack of {label : string, models : BioGff.gene_model list, heightPt : real}
    | BedTrack of {label : string, records : BioBed.record list, heightPt : real}
    | SignalTrack of {
        label : string,
        intervals : BioBigWig.wig_interval list,
        yRange : (real * real) option,
        fill : Color.t option,
        heightPt : real
      }
    | PileupTrack of {
        label : string,
        columns : BioPileup.column list,
        heightPt : real
      }
    | AlignmentTrack of {
        label : string,
        header : BioSam.header,
        records : BioSam.record list,
        reference : BioSeq.seq option,
        maxRows : int,
        heightPt : real
      }
    | VariantTrack of {
        label : string,
        records : BioVcf.record list,
        heightPt : real
      }

  type config = {
    window : BioCoord.region,
    widthPt : real,
    title : string option,
    trackGapPt : real,
    theme : BioVizTheme.t
  }

  fun defaultConfig (window : BioCoord.region) : config = {
    window = window,
    widthPt = 640.0,
    title = NONE,
    trackGapPt = 8.0,
    theme = BioVizTheme.publication
  }

  (* ---- Helpers ---- *)

  fun failInvalid (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.InvalidArgument,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  fun i64ToReal (x : Int64.int) : real = Real.fromLargeInt (Int64.toLarge x)

  fun fmtCoord (bp : Int64.int) : string =
    let
      val r = i64ToReal bp
      fun clean s =
        CharVector.tabulate (String.size s, fn i =>
          let val c = String.sub (s, i) in if c = #"~" then #"-" else c end)
    in
      if Int64.>= (bp, Int64.fromInt 1000000) then
        clean (Real.fmt (StringCvt.FIX (SOME 2)) (r / 1.0e6)) ^ " Mb"
      else if Int64.>= (bp, Int64.fromInt 1000) then
        clean (Real.fmt (StringCvt.FIX (SOME 1)) (r / 1.0e3)) ^ " kb"
      else
        clean (Int64.toString bp) ^ " bp"
    end

  fun fmtReal (r : real) : string =
    if not (Real.isFinite r) then "0.00"
    else
      let
        val raw =
          if Real.abs r >= 1.0e9 orelse (Real.abs r > 0.0 andalso Real.abs r < 1.0e~4) then
            Real.fmt (StringCvt.GEN (SOME 4)) r
          else
            Real.fmt (StringCvt.FIX (SOME 2)) r
      in
        CharVector.tabulate (String.size raw, fn i =>
          let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
      end

  fun layoutLabel (book : FontBook.t, theme : VizTheme.t, sizePt : real,
                   align : FontLayout.align, text : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = theme,
      sizePt = sizePt,
      maxWidthPt = NONE,
      align = align,
      tabularNums = true
    } text

  fun strokeStyle (w : real) : DrawPath.stroke_style = {
    widthPt = w,
    cap = DrawPath.CapButt,
    join = DrawPath.JoinMiter 4.0,
    dash = [],
    dashOffset = 0.0
  }

  fun validateTrackHeight (h : real) : unit =
    if not (Real.isFinite h) then
      failInvalid ("INVALID_TRACK_HEIGHT", "BioVizTrack track heightPt must be finite")
    else ()

  fun trackHeightOf (tr : track) : real =
    case tr of
      RulerTrack _ => 30.0
    | GeneTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (24.0, heightPt))
    | BedTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (20.0, heightPt))
    | SignalTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (28.0, heightPt))
    | PileupTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (28.0, heightPt))
    | AlignmentTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (32.0, heightPt))
    | VariantTrack {heightPt, ...} => (validateTrackHeight heightPt; Real.max (28.0, heightPt))

  (* Greedy interval packing into rows [0..maxRows-1] with O(1) in-place row updates. *)
  fun greedyPack (items : (Int64.int * Int64.int * 'a) list, maxRows : int)
      : (int * Int64.int * Int64.int * 'a) list =
    let
      val arr = Array.fromList items
      val () = ArraySort.sort (fn ((s1, e1, _), (s2, e2, _)) =>
        case Int64.compare (s1, s2) of
          EQUAL => Int64.compare (e1, e2)
        | ord => ord) arr
      val n = Array.length arr
      val initCap =
        if maxRows > 0 then Int.min (256, maxRows)
        else 64
      val endsRef : Int64.int array ref = ref (Array.array (Int.max (1, initCap), Int64.fromInt 0))
      val numRowsRef : int ref = ref 0
      val placed : (int * Int64.int * Int64.int * 'a) list ref = ref []

      fun findRow (ends : Int64.int array, r : int, nRows : int, startPos : Int64.int) : int =
        if r >= nRows then ~1
        else if Int64.<= (Array.sub (ends, r), startPos) then r
        else findRow (ends, r + 1, nRows, startPos)

      fun appendRow (e : Int64.int) : int =
        let
          val nRows = !numRowsRef
          val ends = !endsRef
          val cap = Array.length ends
          val ends' =
            if nRows < cap then ends
            else
              let
                val newCap = Int.max (cap * 2, nRows + 1)
                val grown = Array.tabulate (newCap, fn k =>
                  if k < nRows then Array.sub (ends, k) else Int64.fromInt 0)
              in
                endsRef := grown;
                grown
              end
        in
          Array.update (ends', nRows, e);
          numRowsRef := nRows + 1;
          nRows
        end

      fun step i =
        if i >= n then ()
        else
          let
            val (s, e, payload) = Array.sub (arr, i)
            val nRows = !numRowsRef
            val rIdx = findRow (!endsRef, 0, nRows, s)
          in
            if rIdx >= 0 then (
              Array.update (!endsRef, rIdx, e);
              placed := (rIdx, s, e, payload) :: (!placed)
            ) else if maxRows <= 0 orelse nRows < maxRows then
              let val newR = appendRow e in
                placed := (newR, s, e, payload) :: (!placed)
              end
            else ();
            step (i + 1)
          end
    in
      step 0;
      List.rev (!placed)
    end

  fun toDraw (book : FontBook.t, cfg : config, tracks : track list) : Draw.scene =
    let
      val w = #widthPt cfg
      val rawGap = #trackGapPt cfg
      val () =
        if not (Real.isFinite w) orelse w <= 40.0 then
          failInvalid ("INVALID_WIDTH", "BioVizTrack widthPt must be > 40.0")
        else if not (Real.isFinite rawGap) orelse rawGap < 0.0 then
          failInvalid ("INVALID_GAP", "BioVizTrack trackGapPt must be finite and >= 0.0")
        else ()
      val gap = rawGap

      val btheme = #theme cfg
      val base = #base btheme
      val bgCol = #background base
      val surfCol = #surface base
      val fgCol = #foreground base
      val mutedCol = #mutedForeground base
      val borderCol = #borderColor base

      val winChrom = BioCoord.regionChrom (#window cfg)
      val {start = winStart, stop = winStop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#window cfg))
      val winLen64 = Int64.max (Int64.fromInt 1, Int64.- (winStop, winStart))
      val winStartR = i64ToReal winStart
      val winStopR = i64ToReal winStop
      val winLenR = i64ToReal winLen64

      val leftMargin = Real.min (128.0, 0.22 * w)
      val rightMargin = 16.0
      val trackX0 = leftMargin
      val trackX1 = w - rightMargin
      val trackW = Real.max (20.0, trackX1 - trackX0)

      fun mapX (pos64 : Int64.int) : real =
        let
          val frac = (i64ToReal pos64 - winStartR) / winLenR
          val clamped = Real.max (0.0, Real.min (1.0, frac))
        in
          trackX0 + clamped * trackW
        end

      val titleH =
        case #title cfg of
          NONE => 12.0
        | SOME ttl =>
            let val p = layoutLabel (book, base, #titleSizePt base, FontLayout.AlignCenter, ttl)
            in 12.0 + #heightPt p + 10.0 end

      val totalTrackH =
        List.foldl (fn (tr, acc) => acc + trackHeightOf tr) 0.0 tracks
      val totalGapH =
        if List.length tracks <= 1 then 0.0
        else Real.fromInt (List.length tracks - 1) * gap
      val totalH = Real.max (60.0, titleH + totalTrackH + totalGapH + 14.0)

      val drawAcc : Draw.node list ref = ref []
      fun emitDraw n = drawAcc := n :: (!drawAcc)

      (* Optional Title *)
      val () =
        case #title cfg of
          NONE => ()
        | SOME ttl =>
            let val para = layoutLabel (book, base, #titleSizePt base, FontLayout.AlignCenter, ttl) in
              emitDraw (Draw.Paragraph {
                origin = Geom2d.pt (0.5 * (w - #widthPt para), 10.0),
                paragraph = para,
                paint = Draw.Solid fgCol
              })
            end

      fun drawRect (x : real, y : real, rw : real, rh : real,
                    fillOpt : Color.t option, strokeOpt : (Color.t * real) option) =
        let
          val w' = Real.max (0.5, rw)
          val h' = Real.max (0.5, rh)
          val box = Geom2d.boxFromRect {x = x, y = y, width = w', height = h'}
          val contours = DrawPath.rect box
        in
          case (fillOpt, strokeOpt) of
            (SOME fc, SOME (sc, sw)) =>
              emitDraw (Draw.FillAndStroke {
                contours = contours, rule = Draw.NonZero,
                fill = Draw.Solid fc, style = strokeStyle sw, stroke = Draw.Solid sc
              })
          | (SOME fc, NONE) =>
              emitDraw (Draw.Fill {
                contours = contours, rule = Draw.NonZero, paint = Draw.Solid fc
              })
          | (NONE, SOME (sc, sw)) =>
              emitDraw (Draw.Stroke {
                contours = contours, style = strokeStyle sw, paint = Draw.Solid sc
              })
          | (NONE, NONE) => ()
        end

      fun drawLine (x1 : real, y1 : real, x2 : real, y2 : real, col : Color.t, lw : real) =
        emitDraw (Draw.Stroke {
          contours = DrawPath.polyline (Vector.fromList [Geom2d.pt (x1, y1), Geom2d.pt (x2, y2)]),
          style = strokeStyle lw,
          paint = Draw.Solid col
        })

      fun drawCircle (cx : real, cy : real, r : real, fc : Color.t, sc : Color.t) =
        emitDraw (Draw.FillAndStroke {
          contours = DrawPath.circle (Geom2d.pt (cx, cy), r),
          rule = Draw.NonZero,
          fill = Draw.Solid fc,
          style = strokeStyle 0.8,
          stroke = Draw.Solid sc
        })

      fun drawText (x : real, y : real, sizePt : real, col : Color.t,
                    align : FontLayout.align, s : string) =
        let
          val para = layoutLabel (book, base, sizePt, align, s)
          val px =
            case align of
              FontLayout.AlignLeft => x
            | FontLayout.AlignCenter => x - 0.5 * #widthPt para
            | FontLayout.AlignRight => x - #widthPt para
            | FontLayout.AlignJustify => x
          val py = y - 0.5 * #heightPt para
        in
          emitDraw (Draw.Paragraph {
            origin = Geom2d.pt (px, py),
            paragraph = para,
            paint = Draw.Solid col
          })
        end

      fun drawTrackFrame (label : string, y0 : real, hPt : real) =
        (drawRect (trackX0, y0, trackW, hPt, SOME surfCol, SOME (borderCol, 0.7));
         drawText (trackX0 - 8.0, y0 + 0.5 * hPt, #smallSizePt base, fgCol, FontLayout.AlignRight, label))

      fun overlapsWindow (reg : BioCoord.region) : bool =
        BioCoord.regionChrom reg = winChrom andalso
        BioCoord.spanOverlaps (BioCoord.regionSpan reg, BioCoord.regionSpan (#window cfg))

      (* Render tracks top-to-bottom *)
      fun renderTrack (tr : track, y0 : real) : unit =
        let
          val hPt = trackHeightOf tr
        in
          case tr of
            RulerTrack {label} =>
              let
                val lbl = if label = "" then winChrom else label
                val axisY = y0 + hPt - 8.0
                val ticks = VizScale.ticks {
                  scale = VizScale.Linear,
                  minVal = winStartR,
                  maxVal = winStopR,
                  targetCount = 6,
                  availablePt = trackW,
                  labelSizePt = #smallSizePt base * 0.85
                }
              in
                drawText (trackX0 - 8.0, y0 + 0.5 * hPt, #smallSizePt base, fgCol, FontLayout.AlignRight, lbl);
                drawLine (trackX0, axisY, trackX1, axisY, fgCol, 1.0);
                List.app (fn (tk : VizScale.tick) =>
                  let
                    val v = #value tk
                  in
                    if Real.isFinite v andalso v >= winStartR andalso v <= winStopR then
                      let
                        val tx = trackX0 + ((v - winStartR) / winLenR) * trackW
                        val tickH = if #major tk then 5.0 else 3.0
                        val bpOpt =
                          SOME (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST v))
                          handle Overflow => NONE
                      in
                        drawLine (tx, axisY - tickH, tx, axisY, fgCol, if #major tk then 0.9 else 0.6);
                        if #major tk then
                          case bpOpt of
                            SOME bp =>
                              drawText (tx, axisY - 12.0, #smallSizePt base * 0.8, mutedCol,
                                        FontLayout.AlignCenter, fmtCoord bp)
                          | NONE => ()
                        else ()
                      end
                    else ()
                  end) ticks
              end

          | GeneTrack {label, models, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val txItems : (Int64.int * Int64.int * (string * BioGff.transcript)) list =
                  List.concat (List.map (fn (gm : BioGff.gene_model) =>
                    let val gName = Option.getOpt (#name gm, #id gm) in
                      List.mapPartial (fn (tx : BioGff.transcript) =>
                        if overlapsWindow (#region (#feature tx)) then
                          let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region (#feature tx)))
                          in SOME (start, stop, (gName, tx)) end
                        else NONE) (#transcripts gm)
                    end) models)
                val packed = greedyPack (txItems, 64)
                val numRows = Int.max (1, List.foldl (fn ((r, _, _, _), m) => Int.max (m, r + 1)) 1 packed)
                val rowH = (hPt - 6.0) / Real.fromInt numRows
                val featH = Real.max (3.0, Real.min (12.0, rowH * 0.62))
              in
                List.app (fn (rIdx, s, e, (gName, tx)) =>
                  let
                    val cy = y0 + 3.0 + (Real.fromInt rIdx + 0.5) * rowH
                    val xStart = mapX s
                    val xStop = mapX e
                    val strand = BioCoord.regionStrand (#region (#feature tx))
                    val exonH = featH * 0.72
                    val utrH = featH * 0.45
                    val cdsH = featH
                  in
                    (* Intron backbone *)
                    drawLine (xStart, cy, xStop, cy, #intronStroke btheme, 1.0);
                    (* Strand chevrons along intron backbone *)
                    let
                      val spanPx = xStop - xStart
                      val stepPx = 28.0
                      val nChev = Int.min (12, Real.floor (spanPx / stepPx))
                      val dir = case strand of BioCoord.Minus => ~1.0 | _ => 1.0
                      fun drawChevs k =
                        if k >= nChev then ()
                        else
                          let val cx = xStart + (Real.fromInt k + 0.5) * (spanPx / Real.fromInt (Int.max (1, nChev))) in
                            drawLine (cx - dir * 2.5, cy - 2.2, cx + dir * 2.0, cy, #intronStroke btheme, 0.8);
                            drawLine (cx - dir * 2.5, cy + 2.2, cx + dir * 2.0, cy, #intronStroke btheme, 0.8);
                            drawChevs (k + 1)
                          end
                    in
                      if nChev > 0 andalso strand <> BioCoord.Unstranded then drawChevs 0 else ()
                    end;
                    (* UTRs, exons, CDS *)
                    List.app (fn (recItem : BioGff.record) =>
                      if overlapsWindow (#region recItem) then
                        let
                          val {start = rs, stop = re} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region recItem))
                          val bx = mapX rs
                          val bw = Real.max (1.2, mapX re - bx)
                        in
                          drawRect (bx, cy - 0.5 * exonH, bw, exonH, SOME (#exonFill btheme), NONE)
                        end
                      else ()) (#exons tx);
                    List.app (fn (recItem : BioGff.record) =>
                      if overlapsWindow (#region recItem) then
                        let
                          val {start = rs, stop = re} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region recItem))
                          val bx = mapX rs
                          val bw = Real.max (1.2, mapX re - bx)
                        in
                          drawRect (bx, cy - 0.5 * utrH, bw, utrH, SOME (#utrFill btheme), NONE)
                        end
                      else ()) (#utr5 tx @ #utr3 tx);
                    List.app (fn (recItem : BioGff.record) =>
                      if overlapsWindow (#region recItem) then
                        let
                          val {start = rs, stop = re} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region recItem))
                          val bx = mapX rs
                          val bw = Real.max (1.5, mapX re - bx)
                        in
                          drawRect (bx, cy - 0.5 * cdsH, bw, cdsH, SOME (#cdsFill btheme), NONE)
                        end
                      else ()) (#cds tx);
                    if rowH >= 13.0 andalso xStop - xStart >= 18.0 then
                      drawText (Real.min (trackX1 - 4.0, xStart + 2.0), cy - 0.5 * featH - 4.5,
                                #smallSizePt base * 0.75, fgCol, FontLayout.AlignLeft, gName)
                    else ()
                  end) packed
              end

          | BedTrack {label, records, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val items =
                  List.mapPartial (fn (r : BioBed.record) =>
                    if overlapsWindow (#region r) then
                      let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region r))
                      in SOME (start, stop, r) end
                    else NONE) records
                val packed = greedyPack (items, 64)
                val numRows = Int.max (1, List.foldl (fn ((rowI, _, _, _), m) => Int.max (m, rowI + 1)) 1 packed)
                val rowH = (hPt - 6.0) / Real.fromInt numRows
                val barH = Real.max (3.0, Real.min (12.0, rowH * 0.68))
              in
                List.app (fn (rIdx, s, e, recItem : BioBed.record) =>
                  let
                    val cy = y0 + 3.0 + (Real.fromInt rIdx + 0.5) * rowH
                    val bx0 = mapX s
                    val bx1 = mapX e
                    val col =
                      case #itemRgb recItem of
                        SOME {r, g, b} =>
                          Color.fromRgb8 (
                            Int.max (0, Int.min (255, r)),
                            Int.max (0, Int.min (255, g)),
                            Int.max (0, Int.min (255, b)))
                      | NONE =>
                          (case BioCoord.regionStrand (#region recItem) of
                             BioCoord.Plus => #plusStrandFill btheme
                           | BioCoord.Minus => #minusStrandFill btheme
                           | BioCoord.Unstranded => #exonFill btheme)
                  in
                    case #blocks recItem of
                      NONE =>
                        drawRect (bx0, cy - 0.5 * barH, Real.max (1.2, bx1 - bx0), barH, SOME col, NONE)
                    | SOME blks =>
                        (drawLine (bx0, cy, bx1, cy, col, 1.0);
                         List.app (fn (blk : BioBed.block) =>
                           if Int64.<= (#size blk, Int64.fromInt 0) then ()
                           else
                             let
                               val absS = Int64.+ (s, #relStart blk)
                               val absE = Int64.+ (absS, #size blk)
                             in
                               if Int64.<= (absE, winStart) orelse Int64.>= (absS, winStop) then ()
                               else
                                 let
                                   val sx = mapX absS
                                   val ex = mapX absE
                                 in
                                   drawRect (sx, cy - 0.5 * barH, Real.max (1.2, ex - sx), barH, SOME col, NONE)
                                 end
                             end) blks)
                  end) packed
              end

          | SignalTrack {label, intervals, yRange, fill, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val vis = List.filter (fn (iv : BioBigWig.wig_interval) =>
                  Real.isFinite (#value iv) andalso overlapsWindow (#region iv)) intervals
                val (yMin, yMax) =
                  case yRange of
                    SOME (lo0, hi0) =>
                      if not (Real.isFinite lo0) orelse not (Real.isFinite hi0) then
                        failInvalid ("INVALID_YRANGE", "SignalTrack yRange bounds must be finite")
                      else
                        let
                          val lo = Real.min (lo0, hi0)
                          val hi = Real.max (lo0, hi0)
                        in
                          if hi > lo then (lo, hi)
                          else if Real.isFinite (lo + 1.0) then (lo, lo + 1.0)
                          else (lo - 1.0, lo)
                        end
                  | NONE =>
                      (case vis of
                         [] => (0.0, 1.0)
                       | first :: rest =>
                           let
                             val (lo, hi) = List.foldl (fn (iv, (a, b)) =>
                               (Real.min (a, #value iv), Real.max (b, #value iv)))
                               (Real.min (0.0, #value first), Real.max (0.0, #value first)) rest
                           in
                             if hi > lo then (lo, hi)
                             else if Real.isFinite (lo + 1.0) then (lo, lo + 1.0)
                             else (lo - 1.0, lo)
                           end)
                val ySpan = yMax - yMin
                val ySpanFinite = Real.isFinite ySpan andalso ySpan > 0.0
                val halfYMin = 0.5 * yMin
                val halfYSpan = 0.5 * yMax - halfYMin
                fun mapY (v : real) : real =
                  let
                    val frac =
                      if ySpanFinite then (v - yMin) / ySpan
                      else if Real.isFinite halfYSpan andalso halfYSpan > 0.0 then (0.5 * v - halfYMin) / halfYSpan
                      else 0.5
                    val clamped =
                      if not (Real.isFinite frac) then 0.5
                      else Real.max (0.0, Real.min (1.0, frac))
                  in
                    y0 + hPt - 2.0 - clamped * (hPt - 4.0)
                  end
                val baseY = mapY (Real.max (yMin, Real.min (yMax, 0.0)))
                val fc = Option.getOpt (fill, #plusStrandFill btheme)
                val visCount = List.length vis
              in
                drawLine (trackX0, baseY, trackX1, baseY, borderCol, 0.6);
                if visCount <= 4096 then
                  List.app (fn (iv : BioBigWig.wig_interval) =>
                    let
                      val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region iv))
                      val x0 = mapX start
                      val x1 = mapX stop
                      val yVal = mapY (#value iv)
                      val topY = Real.min (yVal, baseY)
                      val rectH = Real.max (0.8, Real.abs (baseY - yVal))
                    in
                      drawRect (x0, topY, Real.max (0.8, x1 - x0), rectH, SOME fc, NONE)
                    end) vis
                else
                  (* Aggregate dense signal tracks into pixel-width bins to bound Draw nodes *)
                  let
                    val nBins = Int.max (64, Int.min (2048, Real.ceil (trackW * 2.0)))
                    val nBinsR = Real.fromInt nBins
                    val binW = trackW / nBinsR
                    val hasVal = Array.array (nBins, false)
                    val binLo = Array.array (nBins, 0.0)
                    val binHi = Array.array (nBins, 0.0)
                    val () = List.app (fn (iv : BioBigWig.wig_interval) =>
                      let
                        val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan (#region iv))
                        val f0 = Real.max (0.0, Real.min (1.0, (i64ToReal start - winStartR) / winLenR))
                        val f1 = Real.max (0.0, Real.min (1.0, (i64ToReal stop - winStartR) / winLenR))
                        val b0 = Int.min (nBins - 1, Int.max (0, Real.floor (f0 * nBinsR)))
                        val b1 = Int.min (nBins - 1, Int.max (b0, Real.floor (f1 * nBinsR)))
                        val v = #value iv
                        fun mark b =
                          if b > b1 then ()
                          else (
                            if Array.sub (hasVal, b) then (
                              Array.update (binLo, b, Real.min (Array.sub (binLo, b), v));
                              Array.update (binHi, b, Real.max (Array.sub (binHi, b), v))
                            ) else (
                              Array.update (hasVal, b, true);
                              Array.update (binLo, b, v);
                              Array.update (binHi, b, v)
                            );
                            mark (b + 1)
                          )
                      in
                        mark b0
                      end) vis
                    fun emitBins b =
                      if b >= nBins then ()
                      else (
                        if Array.sub (hasVal, b) then
                          let
                            val x0 = trackX0 + Real.fromInt b * binW
                            val yHiPt = mapY (Array.sub (binHi, b))
                            val yLoPt = mapY (Array.sub (binLo, b))
                            val topY = Real.min (baseY, Real.min (yHiPt, yLoPt))
                            val botY = Real.max (baseY, Real.max (yHiPt, yLoPt))
                          in
                            drawRect (x0, topY, Real.max (0.8, binW), Real.max (0.8, botY - topY), SOME fc, NONE)
                          end
                        else ();
                        emitBins (b + 1)
                      )
                  in
                    emitBins 0
                  end;
                drawText (trackX0 + 3.0, y0 + 7.0, #smallSizePt base * 0.72, mutedCol,
                          FontLayout.AlignLeft, "[" ^ fmtReal yMin ^ ", " ^ fmtReal yMax ^ "]")
              end

          | PileupTrack {label, columns, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val vis = List.filter (fn (col : BioPileup.column) =>
                  #chrom col = winChrom andalso
                  let val p = BioCoord.posToZero (#pos col)
                  in Int64.>= (p, winStart) andalso Int64.< (p, winStop) end) columns
                val maxD = Int.max (1, List.foldl (fn (c, m) => Int.max (m, Int.max (0, #depth c))) 0 vis)
                val maxDR = Real.fromInt maxD
                val barCol = #cdsFill btheme
                val baseW = Real.max (1.0, trackW / winLenR)
                val visCount = List.length vis
              in
                if visCount <= 4096 then
                  List.app (fn (col : BioPileup.column) =>
                    let
                      val p = BioCoord.posToZero (#pos col)
                      val x0 = mapX p
                      val d = Int.max (0, #depth col)
                      val frac = Real.fromInt d / maxDR
                      val bh = Real.max (0.5, frac * (hPt - 6.0))
                    in
                      drawRect (x0, y0 + hPt - 2.0 - bh, baseW, bh, SOME barCol, NONE)
                    end) vis
                else
                  let
                    val nBins = Int.max (64, Int.min (2048, Real.ceil (trackW * 2.0)))
                    val nBinsR = Real.fromInt nBins
                    val binW = trackW / nBinsR
                    val binMax = Array.array (nBins, ~1)
                    val () = List.app (fn (col : BioPileup.column) =>
                      let
                        val p = BioCoord.posToZero (#pos col)
                        val frac = Real.max (0.0, Real.min (1.0, (i64ToReal p - winStartR) / winLenR))
                        val b = Int.min (nBins - 1, Int.max (0, Real.floor (frac * nBinsR)))
                        val d = Int.max (0, #depth col)
                      in
                        if d > Array.sub (binMax, b) then Array.update (binMax, b, d) else ()
                      end) vis
                    fun emitBins b =
                      if b >= nBins then ()
                      else
                        let val d = Array.sub (binMax, b) in
                          if d >= 0 then
                            let
                              val x0 = trackX0 + Real.fromInt b * binW
                              val bh = Real.max (0.5, (Real.fromInt d / maxDR) * (hPt - 6.0))
                            in
                              drawRect (x0, y0 + hPt - 2.0 - bh, Real.max (1.0, binW), bh, SOME barCol, NONE)
                            end
                          else ();
                          emitBins (b + 1)
                        end
                  in
                    emitBins 0
                  end;
                drawText (trackX0 + 3.0, y0 + 7.0, #smallSizePt base * 0.72, mutedCol,
                          FontLayout.AlignLeft, "0.." ^ Int.toString maxD ^ "x")
              end

          | AlignmentTrack {label, header, records, reference, maxRows, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val items =
                  List.mapPartial (fn (recItem : BioSam.record) =>
                    case BioSam.recordRegion (header, recItem) of
                      NONE => NONE
                    | SOME reg =>
                        if overlapsWindow reg then
                          let val {start, stop} = BioCoord.toZeroHalfOpen (BioCoord.regionSpan reg)
                          in SOME (start, stop, recItem) end
                        else NONE) records
                val rowCap = Int.min (512, if maxRows <= 0 then 32 else maxRows)
                val packed = greedyPack (items, rowCap)
                val numRows = Int.max (1, List.foldl (fn ((r, _, _, _), m) => Int.max (m, r + 1)) 1 packed)
                val rowH = (hPt - 6.0) / Real.fromInt numRows
                val readH = Real.max (2.5, Real.min (9.0, rowH * 0.72))
                val basePx = trackW / winLenR
                val winLenInt = Int64.toInt winLen64 handle Overflow => ~1
                val maxMismatchesPerRead = 4096
              in
                List.app (fn (rIdx, s, e, recItem : BioSam.record) =>
                  let
                    val cy = y0 + 3.0 + (Real.fromInt rIdx + 0.5) * rowH
                    val rx0 = mapX s
                    val rx1 = mapX e
                    val col =
                      if BioSam.isReverse recItem then #minusStrandFill btheme
                      else #plusStrandFill btheme
                    val () = drawRect (rx0, cy - 0.5 * readH, Real.max (1.2, rx1 - rx0), readH, SOME col, NONE)
                    val mismatchCount = ref 0
                    (* Render CIGAR indels, splice skips, and reference mismatches *)
                    fun walkCigar (refPos64 : Int64.int, qPos : int, []) = ()
                      | walkCigar (refPos64, qPos, opItem :: rest) =
                          case opItem of
                            BioSam.HardClip _ => walkCigar (refPos64, qPos, rest)
                          | BioSam.Pad _ => walkCigar (refPos64, qPos, rest)
                          | BioSam.SoftClip n => walkCigar (refPos64, qPos + Int.max (0, n), rest)
                          | BioSam.Ins n =>
                              let val nPos = Int.max (0, n) in
                                if nPos > 0 andalso Int64.>= (refPos64, winStart) andalso Int64.<= (refPos64, winStop) then
                                  let val ix = mapX refPos64 in
                                    drawLine (ix, cy - 0.5 * readH - 1.0, ix, cy + 0.5 * readH + 1.0,
                                              #indelStroke btheme, 1.3)
                                  end
                                else ();
                                walkCigar (refPos64, qPos + nPos, rest)
                              end
                          | BioSam.Del n =>
                              let
                                val nPos = Int.max (0, n)
                                val endRef = Int64.+ (refPos64, Int64.fromInt nPos)
                                val dx0 = mapX refPos64
                                val dx1 = mapX endRef
                              in
                                if nPos > 0 andalso Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  drawLine (dx0, cy, dx1, cy, #indelStroke btheme, 1.4)
                                else ();
                                walkCigar (endRef, qPos, rest)
                              end
                          | BioSam.RefSkip n =>
                              let
                                val nPos = Int.max (0, n)
                                val endRef = Int64.+ (refPos64, Int64.fromInt nPos)
                                val sx0 = mapX refPos64
                                val sx1 = mapX endRef
                              in
                                if nPos > 0 andalso Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  drawLine (sx0, cy, sx1, cy, #intronStroke btheme, 0.9)
                                else ();
                                walkCigar (endRef, qPos, rest)
                              end
                          | BioSam.Match n => checkMismatches (refPos64, qPos, Int.max (0, n), false, rest)
                          | BioSam.SeqMatch n =>
                              let val nPos = Int.max (0, n) in
                                walkCigar (Int64.+ (refPos64, Int64.fromInt nPos), qPos + nPos, rest)
                              end
                          | BioSam.SeqDiff n => checkMismatches (refPos64, qPos, Int.max (0, n), true, rest)

                    and checkMismatches (refPos64 : Int64.int, qPos : int, n : int, forceDiff : bool, rest) =
                      let
                        val () =
                          if n <= 0 orelse !mismatchCount >= maxMismatchesPerRead then ()
                          else
                            case (#seq recItem, reference) of
                              (SOME qSeq, SOME refSeq) =>
                                let
                                  val qLen = BioSeq.length qSeq
                                  val refLen = BioSeq.length refSeq
                                  val lo64 = Int64.max (Int64.fromInt 0, Int64.- (winStart, refPos64))
                                  val hi64 = Int64.min (Int64.fromInt n, Int64.- (winStop, refPos64))
                                  val iStart = Int64.toInt lo64 handle Overflow => n
                                  val iStop0 = Int64.toInt hi64 handle Overflow => n
                                  val iStop = Int.min (iStop0, qLen - qPos)
                                  val useRelRef = winLenInt > 0 andalso refLen = winLenInt
                                  fun scan i =
                                    if i >= iStop orelse !mismatchCount >= maxMismatchesPerRead then ()
                                    else
                                      let
                                        val rp = Int64.+ (refPos64, Int64.fromInt i)
                                        val qp = qPos + i
                                        val rpInt =
                                          if useRelRef then
                                            Int64.toInt (Int64.- (rp, winStart)) handle Overflow => ~1
                                          else
                                            Int64.toInt rp handle Overflow => ~1
                                      in
                                        if qp >= 0 andalso qp < qLen andalso rpInt >= 0 andalso rpInt < refLen then
                                          let
                                            val qb = Char.toUpper (BioSeq.sub (qSeq, qp))
                                            val rb = Char.toUpper (BioSeq.sub (refSeq, rpInt))
                                          in
                                            if (forceDiff orelse qb <> rb) andalso qb <> #"N" andalso rb <> #"N" then
                                              let val mx = mapX rp in
                                                mismatchCount := !mismatchCount + 1;
                                                drawRect (mx, cy - 0.5 * readH, Real.max (1.2, basePx), readH,
                                                          SOME (#nucleotideColor btheme qb), NONE)
                                              end
                                            else ()
                                          end
                                        else ();
                                        scan (i + 1)
                                      end
                                in
                                  if iStart < iStop then scan iStart else ()
                                end
                            | _ =>
                                let val endRef = Int64.+ (refPos64, Int64.fromInt n) in
                                  if forceDiff andalso Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                    let val mx = mapX refPos64
                                        val mw = Real.max (1.2, mapX endRef - mx)
                                    in
                                      mismatchCount := !mismatchCount + 1;
                                      drawRect (mx, cy - 0.5 * readH, mw, readH, SOME (#mismatchFill btheme), NONE)
                                    end
                                  else ()
                                end
                      in
                        walkCigar (Int64.+ (refPos64, Int64.fromInt n), qPos + n, rest)
                      end
                  in
                    walkCigar (s, 0, #cigar recItem)
                  end) packed
              end

          | VariantTrack {label, records, heightPt = _} =>
              let
                val () = drawTrackFrame (label, y0, hPt)
                val vis = List.filter (fn (vr : BioVcf.record) =>
                  overlapsWindow (BioVcf.recordRegion vr)) records
                val visCount = List.length vis
                val showVariantIds = visCount <= 20
                val baseY = y0 + hPt - 5.0
                val stemTopY = y0 + 10.0
                val pal = #cladePalette btheme
                val palLen = Vector.length pal
                fun palAt idx =
                  if palLen = 0 then fgCol else Vector.sub (pal, idx mod palLen)
                fun kindColor k =
                  case k of
                    BioVcf.KindSnv => palAt 0
                  | BioVcf.KindMnv => palAt 1
                  | BioVcf.KindIndel => palAt 4
                  | BioVcf.KindSymbolic => palAt 5
                  | BioVcf.KindBreakend => palAt 5
                  | BioVcf.KindMixed => palAt 2
                  | BioVcf.KindRef => mutedCol
                fun qualBonusOf (vr : BioVcf.record) : real =
                  case #qual vr of
                    NONE => 0.5
                  | SOME q =>
                      if Real.isFinite q then Real.max (0.2, Real.min (1.0, q / 100.0))
                      else 0.5
                fun drawOneVariant (vr : BioVcf.record) =
                  let
                    val p0 = BioCoord.posToZero (#pos vr)
                    val vx = mapX p0
                    val kCol = kindColor (BioVcf.classify vr)
                    val headY = baseY - qualBonusOf vr * (baseY - stemTopY)
                  in
                    drawLine (vx, baseY, vx, headY, fgCol, 1.0);
                    drawCircle (vx, headY, 3.5, kCol, fgCol);
                    case #ids vr of
                      id0 :: _ =>
                        if showVariantIds then
                          drawText (vx + 5.0, headY, #smallSizePt base * 0.75, fgCol, FontLayout.AlignLeft, id0)
                        else ()
                    | [] => ()
                  end
              in
                drawLine (trackX0, baseY, trackX1, baseY, borderCol, 0.7);
                if visCount <= 4096 then
                  List.app drawOneVariant vis
                else
                  let
                    val nBins = Int.max (64, Int.min (2048, Real.ceil (trackW * 2.0)))
                    val nBinsR = Real.fromInt nBins
                    val best : (real * BioVcf.record) option array = Array.array (nBins, NONE)
                    val () = List.app (fn (vr : BioVcf.record) =>
                      let
                        val p0 = BioCoord.posToZero (#pos vr)
                        val frac = Real.max (0.0, Real.min (1.0, (i64ToReal p0 - winStartR) / winLenR))
                        val b = Int.min (nBins - 1, Int.max (0, Real.floor (frac * nBinsR)))
                        val qb = qualBonusOf vr
                      in
                        case Array.sub (best, b) of
                          NONE => Array.update (best, b, SOME (qb, vr))
                        | SOME (prevQ, _) =>
                            if qb > prevQ then Array.update (best, b, SOME (qb, vr)) else ()
                      end) vis
                    fun emitBins b =
                      if b >= nBins then ()
                      else (
                        (case Array.sub (best, b) of
                           NONE => ()
                         | SOME (_, vr) => drawOneVariant vr);
                        emitBins (b + 1)
                      )
                  in
                    emitBins 0
                  end
              end
        end

      val _ =
        List.foldl (fn (tr, yPos) =>
          (renderTrack (tr, yPos); yPos + trackHeightOf tr + gap))
          titleH tracks
    in
      {
        widthPt = w,
        heightPt = totalH,
        background = SOME bgCol,
        root = Draw.Group (List.rev (!drawAcc))
      }
    end

  fun toPanel (cfg : config, tracks : track list) : VizFigure.panel =
    let
      val w = #widthPt cfg
      val rawGap = #trackGapPt cfg
      val () =
        if not (Real.isFinite w) orelse w <= 40.0 then
          failInvalid ("INVALID_WIDTH", "BioVizTrack widthPt must be > 40.0")
        else if not (Real.isFinite rawGap) orelse rawGap < 0.0 then
          failInvalid ("INVALID_GAP", "BioVizTrack trackGapPt must be finite and >= 0.0")
        else ()
      val gap = rawGap
      val titleH =
        case #title cfg of
          NONE => 12.0
        | SOME _ => 34.0
      val totalTrackH = List.foldl (fn (tr, acc) => acc + trackHeightOf tr) 0.0 tracks
      val totalGapH =
        if List.length tracks <= 1 then 0.0
        else Real.fromInt (List.length tracks - 1) * gap
      val nomH = Real.max (60.0, titleH + totalTrackH + totalGapH + 14.0)
    in
      VizFigure.makePanel {
        sizePt = (w, nomH),
        render = fn book => fn {nextTag, overrideSizePt, ...} =>
          let
            val cfg' =
              case overrideSizePt of
                NONE => cfg
              | SOME (ow, _) => {
                  window = #window cfg,
                  widthPt = ow,
                  title = #title cfg,
                  trackGapPt = #trackGapPt cfg,
                  theme = #theme cfg
                }
          in
            {
              scene = toDraw (book, cfg', tracks),
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end
end
