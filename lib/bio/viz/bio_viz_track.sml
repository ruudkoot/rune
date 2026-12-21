(* Multi-track genome browser figure renderer over lib/draw, lib/svg, and lib/viz. *)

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
    theme : BioVizTheme.theme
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
        Int64.toString bp ^ " bp"
    end

  fun fmtReal (r : real) : string =
    let
      val raw = Real.fmt (StringCvt.FIX (SOME 2)) r
    in
      CharVector.tabulate (String.size raw, fn i =>
        let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
    end

  fun layoutLabel (book : FontBook.t, theme : VizTheme.t, sizePt : real,
                   align : FontLayout.align, text : string) : FontLayout.paragraph =
    FontLayout.layoutParagraph {
      book = book,
      typeface = #typeface theme,
      sizePt = sizePt,
      maxWidthPt = NONE,
      lineHeightFactor = 1.15,
      baseDir = FontBidi.DirLtr,
      wrap = FontLayout.NoWrap,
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

  fun trackLabelOf (tr : track) : string =
    case tr of
      RulerTrack {label} => label
    | GeneTrack {label, ...} => label
    | BedTrack {label, ...} => label
    | SignalTrack {label, ...} => label
    | PileupTrack {label, ...} => label
    | AlignmentTrack {label, ...} => label
    | VariantTrack {label, ...} => label

  fun trackHeightOf (tr : track) : real =
    case tr of
      RulerTrack _ => 30.0
    | GeneTrack {heightPt, ...} => Real.max (24.0, heightPt)
    | BedTrack {heightPt, ...} => Real.max (20.0, heightPt)
    | SignalTrack {heightPt, ...} => Real.max (28.0, heightPt)
    | PileupTrack {heightPt, ...} => Real.max (28.0, heightPt)
    | AlignmentTrack {heightPt, ...} => Real.max (32.0, heightPt)
    | VariantTrack {heightPt, ...} => Real.max (28.0, heightPt)

  (* Greedy interval packing into rows [0..maxRows-1] *)
  fun greedyPack (items : (Int64.int * Int64.int * 'a) list, maxRows : int)
      : (int * Int64.int * Int64.int * 'a) list =
    let
      val arr = Array.fromList items
      val () = ArraySort.sort (fn ((s1, e1, _), (s2, e2, _)) =>
        case Int64.compare (s1, s2) of
          EQUAL => Int64.compare (e1, e2)
        | ord => ord) arr
      val rowEnds : Int64.int list ref = ref []
      val placed : (int * Int64.int * Int64.int * 'a) list ref = ref []
      val n = Array.length arr

      fun findRow ([], _, _, _) = NONE
        | findRow (endPos :: rest, idx, startPos, accRev) =
            if Int64.<= (endPos, startPos) then SOME (idx, List.rev accRev, rest)
            else findRow (rest, idx + 1, startPos, endPos :: accRev)

      fun step i =
        if i >= n then ()
        else
          let
            val (s, e, payload) = Array.sub (arr, i)
            val ends = !rowEnds
          in
            (case findRow (ends, 0, s, []) of
               SOME (rIdx, pref, suf) =>
                 (rowEnds := pref @ (e :: suf);
                  placed := (rIdx, s, e, payload) :: (!placed))
             | NONE =>
                 let val curRows = List.length ends in
                   if maxRows <= 0 orelse curRows < maxRows then
                     (rowEnds := ends @ [e];
                      placed := (curRows, s, e, payload) :: (!placed))
                   else ()
                 end);
            step (i + 1)
          end
    in
      step 0;
      List.rev (!placed)
    end

  fun renderBoth (book : FontBook.t, cfg : config, tracks : track list)
      : Draw.scene * Svg.document =
    let
      val w = #widthPt cfg
      val gap = Real.max (0.0, #trackGapPt cfg)
      val () =
        if not (Real.isFinite w) orelse w <= 40.0 then
          failInvalid ("INVALID_WIDTH", "BioVizTrack widthPt must be > 40.0")
        else ()

      val btheme = #theme cfg
      val base = #base btheme
      val bgCol = #background base
      val surfCol = #surface base
      val fgCol = #foreground base
      val mutedCol = #mutedForeground base
      val borderCol = #borderColor base
      val fontFam =
        case #families (#prose (#typeface base)) of
          f :: _ => f
        | [] => "sans-serif"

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

      fun mapXUnclamped (pos64 : Int64.int) : real =
        trackX0 + ((i64ToReal pos64 - winStartR) / winLenR) * trackW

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
      val svgAcc : Svg.node list ref = ref []
      fun emitDraw n = drawAcc := n :: (!drawAcc)
      fun emitSvg n = svgAcc := n :: (!svgAcc)

      (* Background *)
      val () = emitSvg (SvgBuild.rect [SvgBuild.fillColor bgCol] {
        x = 0.0, y = 0.0, width = w, height = totalH
      })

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
              });
              emitSvg (SvgBuild.text [
                SvgBuild.fillColor fgCol,
                SvgBuild.fontFamily fontFam,
                SvgBuild.fontSize (#titleSizePt base),
                SvgBuild.fontWeight "bold",
                SvgBuild.anchorMiddle
              ] {x = 0.5 * w, y = 10.0 + #titleSizePt base} ttl)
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
              (emitDraw (Draw.FillAndStroke {
                 contours = contours, rule = Draw.NonZero,
                 fill = Draw.Solid fc, style = strokeStyle sw, stroke = Draw.Solid sc
               });
               emitSvg (SvgBuild.rect [
                 SvgBuild.fillColor fc, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
               ] {x = x, y = y, width = w', height = h'}))
          | (SOME fc, NONE) =>
              (emitDraw (Draw.Fill {
                 contours = contours, rule = Draw.NonZero, paint = Draw.Solid fc
               });
               emitSvg (SvgBuild.rect [SvgBuild.fillColor fc] {x = x, y = y, width = w', height = h'}))
          | (NONE, SOME (sc, sw)) =>
              (emitDraw (Draw.Stroke {
                 contours = contours, style = strokeStyle sw, paint = Draw.Solid sc
               });
               emitSvg (SvgBuild.rect [
                 SvgBuild.noFill, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
               ] {x = x, y = y, width = w', height = h'}))
          | (NONE, NONE) => ()
        end

      fun drawLine (x1 : real, y1 : real, x2 : real, y2 : real, col : Color.t, lw : real) =
        (emitDraw (Draw.Stroke {
           contours = DrawPath.polyline (Vector.fromList [Geom2d.pt (x1, y1), Geom2d.pt (x2, y2)]),
           style = strokeStyle lw,
           paint = Draw.Solid col
         });
         emitSvg (SvgBuild.line [
           SvgBuild.strokeColor col, SvgBuild.strokeWidth lw
         ] {x1 = x1, y1 = y1, x2 = x2, y2 = y2}))

      fun drawCircle (cx : real, cy : real, r : real, fc : Color.t, sc : Color.t) =
        (emitDraw (Draw.FillAndStroke {
           contours = DrawPath.circle (Geom2d.pt (cx, cy), r),
           rule = Draw.NonZero,
           fill = Draw.Solid fc,
           style = strokeStyle 0.8,
           stroke = Draw.Solid sc
         });
         emitSvg (SvgBuild.circle [
           SvgBuild.fillColor fc, SvgBuild.strokeColor sc, SvgBuild.strokeWidth 0.8
         ] {cx = cx, cy = cy, r = r}))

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
          val anchorMod =
            case align of
              FontLayout.AlignLeft => SvgBuild.anchorStart
            | FontLayout.AlignCenter => SvgBuild.anchorMiddle
            | FontLayout.AlignRight => SvgBuild.anchorEnd
            | FontLayout.AlignJustify => SvgBuild.anchorStart
        in
          emitDraw (Draw.Paragraph {
            origin = Geom2d.pt (px, py),
            paragraph = para,
            paint = Draw.Solid col
          });
          emitSvg (SvgBuild.text [
            SvgBuild.fillColor col,
            SvgBuild.fontFamily fontFam,
            SvgBuild.fontSize sizePt,
            anchorMod,
            SvgBuild.baselineCentral
          ] {x = x, y = y} s)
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
                    if v >= winStartR andalso v <= winStopR then
                      let
                        val tx = trackX0 + ((v - winStartR) / winLenR) * trackW
                        val tickH = if #major tk then 5.0 else 3.0
                      in
                        drawLine (tx, axisY - tickH, tx, axisY, fgCol, if #major tk then 0.9 else 0.6);
                        if #major tk then
                          drawText (tx, axisY - 12.0, #smallSizePt base * 0.8, mutedCol,
                                    FontLayout.AlignCenter, fmtCoord (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST v)))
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
                        SOME {r, g, b} => Color.fromRgb8 (r, g, b)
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
                val vis = List.filter (fn (iv : BioBigWig.wig_interval) => overlapsWindow (#region iv)) intervals
                val (yMin, yMax) =
                  case yRange of
                    SOME (lo, hi) => if hi > lo then (lo, hi) else (lo, lo + 1.0)
                  | NONE =>
                      (case vis of
                         [] => (0.0, 1.0)
                       | first :: rest =>
                           let
                             val (lo, hi) = List.foldl (fn (iv, (a, b)) =>
                               (Real.min (a, #value iv), Real.max (b, #value iv)))
                               (Real.min (0.0, #value first), Real.max (0.0, #value first)) (first :: rest)
                           in
                             if hi > lo then (lo, hi) else (lo, lo + 1.0)
                           end)
                val ySpan = yMax - yMin
                fun mapY (v : real) : real =
                  let
                    val frac = (v - yMin) / ySpan
                    val clamped = Real.max (0.0, Real.min (1.0, frac))
                  in
                    y0 + hPt - 2.0 - clamped * (hPt - 4.0)
                  end
                val baseY = mapY (Real.max (yMin, Real.min (yMax, 0.0)))
                val fc = Option.getOpt (fill, #plusStrandFill btheme)
              in
                drawLine (trackX0, baseY, trackX1, baseY, borderCol, 0.6);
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
                  end) vis;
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
                val maxD = Int.max (1, List.foldl (fn (c, m) => Int.max (m, #depth c)) 0 vis)
                val maxDR = Real.fromInt maxD
                val barCol = #cdsFill btheme
                val baseW = Real.max (1.0, trackW / winLenR)
              in
                List.app (fn (col : BioPileup.column) =>
                  let
                    val p = BioCoord.posToZero (#pos col)
                    val x0 = mapX p
                    val frac = Real.fromInt (#depth col) / maxDR
                    val bh = Real.max (0.5, frac * (hPt - 6.0))
                  in
                    drawRect (x0, y0 + hPt - 2.0 - bh, baseW, bh, SOME barCol, NONE)
                  end) vis;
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
                val rowCap = if maxRows <= 0 then 32 else maxRows
                val packed = greedyPack (items, rowCap)
                val numRows = Int.max (1, List.foldl (fn ((r, _, _, _), m) => Int.max (m, r + 1)) 1 packed)
                val rowH = (hPt - 6.0) / Real.fromInt numRows
                val readH = Real.max (2.5, Real.min (9.0, rowH * 0.72))
                val basePx = trackW / winLenR
                val one64 = Int64.fromInt 1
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
                    (* Render CIGAR indels, splice skips, and reference mismatches *)
                    fun walkCigar (refPos64 : Int64.int, qPos : int, []) = ()
                      | walkCigar (refPos64, qPos, opItem :: rest) =
                          case opItem of
                            BioSam.HardClip _ => walkCigar (refPos64, qPos, rest)
                          | BioSam.Pad _ => walkCigar (refPos64, qPos, rest)
                          | BioSam.SoftClip n => walkCigar (refPos64, qPos + n, rest)
                          | BioSam.Ins n =>
                              (if Int64.>= (refPos64, winStart) andalso Int64.<= (refPos64, winStop) then
                                 let val ix = mapX refPos64 in
                                   drawLine (ix, cy - 0.5 * readH - 1.0, ix, cy + 0.5 * readH + 1.0,
                                             #indelStroke btheme, 1.3)
                                 end
                               else ();
                               walkCigar (refPos64, qPos + n, rest))
                          | BioSam.Del n =>
                              let
                                val endRef = Int64.+ (refPos64, Int64.fromInt n)
                                val dx0 = mapX refPos64
                                val dx1 = mapX endRef
                              in
                                if Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  drawLine (dx0, cy, dx1, cy, #indelStroke btheme, 1.4)
                                else ();
                                walkCigar (endRef, qPos, rest)
                              end
                          | BioSam.RefSkip n =>
                              let
                                val endRef = Int64.+ (refPos64, Int64.fromInt n)
                                val sx0 = mapX refPos64
                                val sx1 = mapX endRef
                              in
                                if Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  drawLine (sx0, cy, sx1, cy, #intronStroke btheme, 0.9)
                                else ();
                                walkCigar (endRef, qPos, rest)
                              end
                          | BioSam.Match n => checkMismatches (refPos64, qPos, n, false, rest)
                          | BioSam.SeqMatch n => walkCigar (Int64.+ (refPos64, Int64.fromInt n), qPos + n, rest)
                          | BioSam.SeqDiff n => checkMismatches (refPos64, qPos, n, true, rest)

                    and checkMismatches (refPos64 : Int64.int, qPos : int, n : int, forceDiff : bool, rest) =
                      let
                        val () =
                          case (#seq recItem, reference) of
                            (SOME qSeq, SOME refSeq) =>
                              let
                                val qLen = BioSeq.length qSeq
                                val refLen = BioSeq.length refSeq
                                fun scan i =
                                  if i >= n then ()
                                  else
                                    let
                                      val rp = Int64.+ (refPos64, Int64.fromInt i)
                                      val qp = qPos + i
                                    in
                                      if Int64.>= (rp, winStart) andalso Int64.< (rp, winStop) andalso qp < qLen then
                                        let
                                          val winLenInt = Int64.toInt winLen64 handle Overflow => ~1
                                          val rpInt =
                                            if winLenInt > 0 andalso refLen = winLenInt then
                                              Int64.toInt (Int64.- (rp, winStart)) handle Overflow => ~1
                                            else
                                              Int64.toInt rp handle Overflow => ~1
                                        in
                                          if rpInt >= 0 andalso rpInt < refLen then
                                            let
                                              val qb = Char.toUpper (BioSeq.sub (qSeq, qp))
                                              val rb = Char.toUpper (BioSeq.sub (refSeq, rpInt))
                                            in
                                              if (forceDiff orelse qb <> rb) andalso qb <> #"N" andalso rb <> #"N" then
                                                let val mx = mapX rp in
                                                  drawRect (mx, cy - 0.5 * readH, Real.max (1.2, basePx), readH,
                                                            SOME (#nucleotideColor btheme qb), NONE)
                                                end
                                              else ()
                                            end
                                          else ()
                                        end
                                      else ();
                                      scan (i + 1)
                                    end
                              in
                                scan 0
                              end
                          | (NONE, _) =>
                              let val endRef = Int64.+ (refPos64, Int64.fromInt n) in
                                if forceDiff andalso Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  let val mx = mapX refPos64
                                      val mw = Real.max (1.2, mapX endRef - mx)
                                  in
                                    drawRect (mx, cy - 0.5 * readH, mw, readH, SOME (#mismatchFill btheme), NONE)
                                  end
                                else ()
                              end
                          | (SOME _, NONE) =>
                              let val endRef = Int64.+ (refPos64, Int64.fromInt n) in
                                if forceDiff andalso Int64.< (refPos64, winStop) andalso Int64.> (endRef, winStart) then
                                  let val mx = mapX refPos64
                                      val mw = Real.max (1.2, mapX endRef - mx)
                                  in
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
                val baseY = y0 + hPt - 5.0
                val stemTopY = y0 + 10.0
                val pal = #cladePalette btheme
                val palLen = Vector.length pal
                fun kindColor k =
                  case k of
                    BioVcf.KindSnv => Vector.sub (pal, 0 mod palLen)
                  | BioVcf.KindMnv => Vector.sub (pal, 1 mod palLen)
                  | BioVcf.KindIndel => Vector.sub (pal, 4 mod palLen)
                  | BioVcf.KindSymbolic => Vector.sub (pal, 5 mod palLen)
                  | BioVcf.KindBreakend => Vector.sub (pal, 5 mod palLen)
                  | BioVcf.KindMixed => Vector.sub (pal, 2 mod palLen)
                  | BioVcf.KindRef => mutedCol
              in
                drawLine (trackX0, baseY, trackX1, baseY, borderCol, 0.7);
                List.app (fn (vr : BioVcf.record) =>
                  let
                    val p0 = BioCoord.posToZero (#pos vr)
                    val vx = mapX p0
                    val kCol = kindColor (BioVcf.classify vr)
                    val qualBonus =
                      case #qual vr of
                        NONE => 0.5
                      | SOME q => Real.max (0.2, Real.min (1.0, q / 100.0))
                    val headY = baseY - qualBonus * (baseY - stemTopY)
                  in
                    drawLine (vx, baseY, vx, headY, fgCol, 1.0);
                    drawCircle (vx, headY, 3.5, kCol, fgCol);
                    case #ids vr of
                      id0 :: _ =>
                        if List.length vis <= 20 then
                          drawText (vx + 5.0, headY, #smallSizePt base * 0.75, fgCol, FontLayout.AlignLeft, id0)
                        else ()
                    | [] => ()
                  end) vis
              end
        end

      val _ =
        List.foldl (fn (tr, yPos) =>
          (renderTrack (tr, yPos); yPos + trackHeightOf tr + gap))
          titleH tracks

      val scene : Draw.scene = {
        widthPt = w,
        heightPt = totalH,
        background = SOME bgCol,
        root = Draw.Group (List.rev (!drawAcc))
      }
      val svgDoc = SvgBuild.doc {width = w, height = totalH} (List.rev (!svgAcc))
    in
      (scene, svgDoc)
    end

  fun toDraw (book : FontBook.t, cfg : config, tracks : track list) : Draw.scene =
    #1 (renderBoth (book, cfg, tracks))

  fun toSvg (book : FontBook.t, cfg : config, tracks : track list) : Svg.document =
    #2 (renderBoth (book, cfg, tracks))

  fun toPanel (cfg : config, tracks : track list) : VizFigure.panel =
    let
      val gap = Real.max (0.0, #trackGapPt cfg)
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
        sizePt = (#widthPt cfg, nomH),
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
