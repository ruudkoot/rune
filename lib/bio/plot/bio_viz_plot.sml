(* Bioinformatics data visualizations over lib/plot and lib/draw:
   dotplots, MSA alignment + Shannon sequence logos, Manhattan plots,
   Volcano plots, and GWAS Q-Q plots. *)

(* Implements: BIO_VIZ_PLOT *)
structure BioVizPlot :> BIO_VIZ_PLOT =
struct
  type dotplot_config = {
    title : string option,
    xLabel : string,
    yLabel : string,
    kmerSize : int,
    checkRevComp : bool,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.t
  }

  type msa_logo_config = {
    title : string option,
    startCol : int,
    endCol : int option,
    showLogo : bool,
    showConservation : bool,
    proteinPalette : BioVizTheme.protein_palette,
    widthPt : real,
    theme : BioVizTheme.t
  }

  type manhattan_config = {
    title : string option,
    genomeWideP : real,
    suggestiveP : real,
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.t
  }

  type volcano_point = {
    label : string option,
    log2Fc : real,
    pValue : real
  }

  type volcano_config = {
    title : string option,
    fcThreshold : real,
    pThreshold : real,
    annotateTopN : int,
    widthPt : real,
    heightPt : real,
    theme : BioVizTheme.t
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

  fun failLimit (code : string, msg : string) : 'a =
    BioError.fail {
      kind = BioError.LimitExceeded,
      code = code,
      message = msg,
      source = NONE,
      line = NONE,
      offset = NONE
    }

  val maxDotplotSeqLen : int = 2000000
  val maxDotplotPoints : int = 250000
  val maxMsaCols : int = 20000
  val maxMsaRows : int = 5000
  val maxMsaCells : int = 500000

  val ln10 : real = Math.ln 10.0

  fun isValidP (p : real) : bool =
    Real.isFinite p andalso p >= 0.0 andalso p <= 1.0

  fun negLog10 (p : real) : real =
    let val clamped = if not (Real.isFinite p) orelse p <= 1.0e~300 then 1.0e~300 else Real.min (1.0, p)
    in if clamped >= 1.0 then 0.0 else ~(Math.ln clamped / ln10) end

  fun fmtFixed (prec : int, r : real) : string =
    if not (Real.isFinite r) then "NaN"
    else
      let
        val raw = Real.fmt (StringCvt.FIX (SOME prec)) r
      in
        CharVector.tabulate (String.size raw, fn i =>
          let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
      end

  fun makePlotTheme (bt : BioVizTheme.t) : PlotTheme.t =
    PlotTheme.withBase (#base bt) PlotTheme.publication

  fun applyOptTitle (NONE, p) = p
    | applyOptTitle (SOME t, p) = Plot.withTitle t p

  fun palColor (v : Color.t vector, idx : int) : Color.t =
    let val n = Vector.length v in
      if n = 0 then Color.black
      else Vector.sub (v, idx mod n)
    end

  (* ---- Dotplot ---- *)

  fun dotplot (cfg : dotplot_config, seqX : BioSeq.seq, seqY : BioSeq.seq) : Plot.plot2d =
    let
      val k = #kmerSize cfg
      val w = #widthPt cfg
      val h = #heightPt cfg
      val () =
        if k < 1 then failInvalid ("INVALID_KMER_SIZE", "dotplot kmerSize must be >= 1")
        else if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
          failInvalid ("INVALID_DIMENSIONS", "dotplot widthPt and heightPt must be positive")
        else ()

      val strX = BioSeq.toString seqX
      val strY = BioSeq.toString seqY
      val lenX = String.size strX
      val lenY = String.size strY
      val () =
        if lenX > maxDotplotSeqLen orelse lenY > maxDotplotSeqLen then
          failLimit ("DOTPLOT_SEQ_TOO_LONG",
                     "dotplot sequence length exceeds limit (2000000)")
        else ()

      (* Build k-mer position index on seqY *)
      val yIndex : int list StringMap.map =
        let
          fun loop (j, m) =
            if j + k > lenY then m
            else
              let
                val km = String.substring (strY, j, k)
                val prev = Option.getOpt (StringMap.find (m, km), [])
              in
                loop (j + 1, StringMap.insert (m, km, j :: prev))
              end
        in
          StringMap.map List.rev (loop (0, StringMap.empty))
        end

      fun collectMatches (targetX : string, isRev : bool) : (real * real) vector =
        let
          val acc : (real * real) list ref = ref []
          val countRef : int ref = ref 0
          fun loop i =
            if i + k > lenX then ()
            else
              let val km = String.substring (targetX, i, k) in
                (case StringMap.find (yIndex, km) of
                   NONE => ()
                 | SOME js =>
                     let val xPos = Real.fromInt (if isRev then lenX - k - i else i) in
                       List.app (fn j =>
                         let val c = !countRef + 1 in
                           if c > maxDotplotPoints then
                             failLimit ("DOTPLOT_MATCH_LIMIT",
                                        "dotplot match count exceeds limit (250000); increase kmerSize")
                           else (
                             countRef := c;
                             acc := (xPos, Real.fromInt j) :: (!acc)
                           )
                         end) js
                     end);
                loop (i + 1)
              end
        in
          loop 0;
          Vector.fromList (List.rev (!acc))
        end

      val fwdPts = collectMatches (strX, false)
      val pal = #palette (#base (#theme cfg))
      val fwdCol = palColor (pal, 4) (* blue *)
      val revCol = palColor (pal, 5) (* vermilion *)

      val fwdLayer =
        Plot.withLabel "Forward"
          (Plot.withColor fwdCol
            (Plot.withMarker (Plot.MarkerCircle, 1.8)
              (Plot.scatter fwdPts)))

      val layers =
        if #checkRevComp cfg andalso
           (BioSeq.alphabetOf seqX = BioSeq.Dna orelse BioSeq.alphabetOf seqX = BioSeq.Rna) andalso
           (BioSeq.alphabetOf seqY = BioSeq.Dna orelse BioSeq.alphabetOf seqY = BioSeq.Rna)
        then
          let
            val rcStr = BioSeq.toString (BioSeq.reverseComplement seqX)
            val revPts = collectMatches (rcStr, true)
            val revLayer =
              Plot.withLabel "RevComp"
                (Plot.withColor revCol
                  (Plot.withMarker (Plot.MarkerDiamond, 1.8)
                    (Plot.scatter revPts)))
          in
            [fwdLayer, revLayer]
          end
        else [fwdLayer]

      val maxX = Real.fromInt (Int.max (1, lenX))
      val maxY = Real.fromInt (Int.max (1, lenY))
      val p0 =
        Plot.withYLim (0.0, maxY)
          (Plot.withXLim (0.0, maxX)
            (Plot.withYLabel (#yLabel cfg)
              (Plot.withXLabel (#xLabel cfg)
                (Plot.withSizePt (w, h)
                  (Plot.withTheme (makePlotTheme (#theme cfg))
                    (Plot.plot2d layers))))))
    in
      applyOptTitle (#title cfg, p0)
    end
    handle x => case x of BioError.BioError _ => raise x | _ => failInvalid ("DOTPLOT_ERROR", exnMessage x)

  (* ---- MSA + Sequence Logo ---- *)

  fun layoutPara (book : FontBook.t, theme : VizTheme.t, sizePt : real,
                  align : FontLayout.align, s : string) : FontLayout.paragraph =
    VizText.layoutText {
      book = book,
      theme = theme,
      sizePt = sizePt,
      maxWidthPt = NONE,
      align = align,
      tabularNums = true
    } s

  fun msaLogoToDraw (book : FontBook.t, cfg : msa_logo_config, m : BioMsa.msa) : Draw.scene =
    let
      val w = #widthPt cfg
      val () =
        if not (Real.isFinite w) orelse w <= 40.0 then
          failInvalid ("INVALID_WIDTH", "msaLogoToDraw widthPt must be > 40.0")
        else ()

      val btheme = #theme cfg
      val base = #base btheme
      val bgCol = #background base
      val fgCol = #foreground base
      val mutedCol = #mutedForeground base
      val borderCol = #borderColor base
      val alpha = BioMsa.alphabetOf m
      val nRows = BioMsa.rowCount m
      val totalCols = BioMsa.columnCount m
      val cStart = Int.max (0, Int.min (totalCols, #startCol cfg))
      val cEnd = Int.max (cStart, Int.min (totalCols, Option.getOpt (#endCol cfg, totalCols)))
      val visCols = cEnd - cStart
      val () =
        if visCols > maxMsaCols then
          failLimit ("MSA_TOO_WIDE", "msaLogoToDraw visible columns exceed limit (20000); set startCol/endCol")
        else if nRows > maxMsaRows then
          failLimit ("MSA_TOO_TALL", "msaLogoToDraw row count exceeds limit (5000)")
        else if IntInf.> (IntInf.* (IntInf.fromInt visCols, IntInf.fromInt nRows), IntInf.fromInt maxMsaCells) then
          failLimit ("MSA_TOO_LARGE", "msaLogoToDraw visible cell count exceeds limit (500000); narrow startCol/endCol")
        else ()

      val leftMargin = Real.min (100.0, 0.22 * w)
      val rightMargin = 14.0
      val plotW = Real.max (20.0, w - leftMargin - rightMargin)
      val colW = if visCols <= 0 then plotW else plotW / Real.fromInt visCols

      val titleH =
        case #title cfg of
          NONE => 12.0
        | SOME ttl =>
            let val p = layoutPara (book, base, #titleSizePt base, FontLayout.AlignCenter, ttl)
            in 12.0 + #heightPt p + 8.0 end

      val logoH = if #showLogo cfg then 64.0 else 0.0
      val logoGap = if #showLogo cfg then 8.0 else 0.0
      val consH = if #showConservation cfg then 22.0 else 0.0
      val consGap = if #showConservation cfg then 6.0 else 0.0
      val rowH = 14.0
      val msaH = Real.fromInt nRows * rowH
      val totalH = Real.max (60.0, titleH + logoH + logoGap + consH + consGap + msaH + 22.0)

      val nodes : Draw.node list ref = ref []
      fun emit n = nodes := n :: (!nodes)

      val () =
        case #title cfg of
          NONE => ()
        | SOME ttl =>
            let val para = layoutPara (book, base, #titleSizePt base, FontLayout.AlignCenter, ttl) in
              emit (Draw.Paragraph {
                origin = Geom2d.pt (0.5 * (w - #widthPt para), 10.0),
                paragraph = para,
                paint = Draw.Solid fgCol
              })
            end

      fun symColor (ch : char) : Color.t =
        case alpha of
          BioSeq.Protein => #proteinColor btheme (#proteinPalette cfg) ch
        | BioSeq.Custom => #proteinColor btheme (#proteinPalette cfg) ch
        | _ => #nucleotideColor btheme ch

      val visMsa =
        if visCols <= 0 orelse (cStart = 0 andalso cEnd = totalCols) then m
        else BioMsa.sliceColumns (m, cStart, visCols)
      val profs = if visCols <= 0 then Vector.fromList [] else BioMsa.columnProfiles visMsa
      val maxBits =
        case alpha of
          BioSeq.Protein => Math.ln 20.0 / Math.ln 2.0
        | BioSeq.Custom =>
            Vector.foldl (fn (p, mx) =>
              if Real.isFinite (#informationBits p) then Real.max (mx, #informationBits p) else mx)
              2.0 profs
        | _ => 2.0

      val curY = ref titleH

      (* 1. Sequence Logo track *)
      val () =
        if #showLogo cfg andalso visCols > 0 then
          let
            val yTop = !curY
            val yBot = yTop + logoH
            val frame = Draw.Stroke {
              contours = DrawPath.rect {minX = leftMargin, minY = yTop, maxX = leftMargin + plotW, maxY = yBot},
              style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
              paint = Draw.Solid borderCol
            }
            val bitsLbl = layoutPara (book, base, #smallSizePt base * 0.85, FontLayout.AlignRight, "Bits")
          in
            emit frame;
            emit (Draw.Paragraph {
              origin = Geom2d.pt (leftMargin - 6.0 - #widthPt bitsLbl, yTop + 0.5 * (logoH - #heightPt bitsLbl)),
              paragraph = bitsLbl,
              paint = Draw.Solid fgCol
            });
            let
              fun drawCol offset =
                if offset >= visCols then ()
                else
                  let
                    val p = Vector.sub (profs, offset)
                    val rawInfo = #informationBits p
                    val info =
                      if Real.isFinite rawInfo then Real.max (0.0, Real.min (maxBits, rawInfo))
                      else 0.0
                    val nonGaps = List.filter (fn (ch, cnt) =>
                      ch <> #"-" andalso ch <> #"." andalso cnt > 0) (#counts p)
                    val totObs = List.foldl (fn ((_, cnt), s) => s + cnt) 0 nonGaps
                    val sorted =
                      let val arr = Array.fromList nonGaps in
                        ArraySort.sort (fn ((c1, n1), (c2, n2)) =>
                          case Int.compare (n1, n2) of
                            EQUAL => Char.compare (c1, c2)
                          | ord => ord) arr;
                        Array.foldr op:: [] arr
                      end
                    val cx = leftMargin + Real.fromInt offset * colW
                    val barW = Real.max (1.0, colW - 1.0)
                  in
                    if totObs > 0 andalso info > 0.0 then
                      let
                        val totH = (info / maxBits) * (logoH - 4.0)
                        val _ = List.foldl (fn ((ch, cnt), yBase) =>
                          let
                            val hPart = totH * (Real.fromInt cnt / Real.fromInt totObs)
                            val y0 = yBase - hPart
                            val col = symColor ch
                          in
                            if hPart >= 0.6 then
                              (emit (Draw.Fill {
                                 contours = DrawPath.rect {minX = cx + 0.5, minY = y0, maxX = cx + 0.5 + barW, maxY = yBase},
                                 rule = Draw.NonZero,
                                 paint = Draw.Solid col
                               });
                               if hPart >= 7.5 andalso barW >= 6.0 then
                                 let
                                   val txtSize = Real.min (barW * 0.9, hPart * 0.85)
                                   val lp = layoutPara (book, base, txtSize, FontLayout.AlignCenter, String.str ch)
                                 in
                                   emit (Draw.Paragraph {
                                     origin = Geom2d.pt (cx + 0.5 + 0.5 * (barW - #widthPt lp),
                                                         y0 + 0.5 * (hPart - #heightPt lp)),
                                     paragraph = lp,
                                     paint = Draw.Solid (Color.bestTextColor col)
                                   })
                                 end
                               else ())
                            else ();
                            y0
                          end) (yBot - 2.0) sorted
                      in () end
                    else ();
                    drawCol (offset + 1)
                  end
            in
              drawCol 0
            end;
            curY := yBot + logoGap
          end
        else ()

      (* 2. Conservation track *)
      val () =
        if #showConservation cfg andalso visCols > 0 then
          let
            val yTop = !curY
            val yBot = yTop + consH
            val consLbl = layoutPara (book, base, #smallSizePt base * 0.8, FontLayout.AlignRight, "Cons.")
            val barCol = #cdsFill btheme
          in
            emit (Draw.Paragraph {
              origin = Geom2d.pt (leftMargin - 6.0 - #widthPt consLbl, yTop + 0.5 * (consH - #heightPt consLbl)),
              paragraph = consLbl,
              paint = Draw.Solid mutedCol
            });
            let
              fun drawCons offset =
                if offset >= visCols then ()
                else
                  let
                    val p = Vector.sub (profs, offset)
                    val rawInfo = #informationBits p
                    val rawGap = #gapFraction p
                    val score =
                      if Real.isFinite rawInfo andalso Real.isFinite rawGap then
                        Real.max (0.0, Real.min (1.0, (rawInfo / maxBits) * (1.0 - rawGap)))
                      else 0.0
                    val bh = Real.max (0.8, score * (consH - 2.0))
                    val cx = leftMargin + Real.fromInt offset * colW
                    val barW = Real.max (1.0, colW - 1.0)
                  in
                    emit (Draw.Fill {
                      contours = DrawPath.rect {minX = cx + 0.5, minY = yBot - bh, maxX = cx + 0.5 + barW, maxY = yBot},
                      rule = Draw.NonZero,
                      paint = Draw.Solid barCol
                    });
                    drawCons (offset + 1)
                  end
            in
              drawCons 0
            end;
            curY := yBot + consGap
          end
        else ()

      (* 3. MSA residue rows *)
      val rowsVec = BioMsa.rows m
      val () =
        if visCols > 0 then
          let
            val yTop = !curY
            fun drawRow rIdx =
              if rIdx >= nRows then ()
              else
                let
                  val rowItem = Vector.sub (rowsVec, rIdx)
                  val ry = yTop + Real.fromInt rIdx * rowH
                  val idPara = layoutPara (book, base, #smallSizePt base * 0.85, FontLayout.AlignRight, #id rowItem)
                  val seq = #aligned rowItem
                  val () = emit (Draw.Paragraph {
                    origin = Geom2d.pt (leftMargin - 6.0 - #widthPt idPara, ry + 0.5 * (rowH - #heightPt idPara)),
                    paragraph = idPara,
                    paint = Draw.Solid fgCol
                  })
                  fun drawCell cIdx =
                    if cIdx >= cEnd then ()
                    else
                      let
                        val ch = BioSeq.sub (seq, cIdx)
                        val col = symColor ch
                        val cx = leftMargin + Real.fromInt (cIdx - cStart) * colW
                      in
                        emit (Draw.Fill {
                          contours = DrawPath.rect {minX = cx, minY = ry, maxX = cx + colW, maxY = ry + rowH - 0.5},
                          rule = Draw.NonZero,
                          paint = Draw.Solid col
                        });
                        if colW >= 6.5 then
                          let
                            val lp = layoutPara (book, base, Real.min (8.5, colW * 0.85),
                                                 FontLayout.AlignCenter, String.str ch)
                          in
                            emit (Draw.Paragraph {
                              origin = Geom2d.pt (cx + 0.5 * (colW - #widthPt lp),
                                                  ry + 0.5 * (rowH - #heightPt lp)),
                              paragraph = lp,
                              paint = Draw.Solid (Color.bestTextColor col)
                            })
                          end
                        else ();
                        drawCell (cIdx + 1)
                      end
                in
                  drawCell cStart;
                  drawRow (rIdx + 1)
                end
          in
            drawRow 0
          end
        else ()
    in
      {
        widthPt = w,
        heightPt = totalH,
        background = SOME bgCol,
        root = Draw.Group (List.rev (!nodes))
      }
    end

  fun msaLogoToPanel (cfg : msa_logo_config, m : BioMsa.msa) : VizFigure.panel =
    let
      val w = #widthPt cfg
      val () =
        if not (Real.isFinite w) orelse w <= 40.0 then
          failInvalid ("INVALID_WIDTH", "msaLogoToPanel widthPt must be > 40.0")
        else ()
      val nRows = BioMsa.rowCount m
      val logoH = if #showLogo cfg then 72.0 else 0.0
      val consH = if #showConservation cfg then 28.0 else 0.0
      val titleH = case #title cfg of NONE => 12.0 | SOME _ => 34.0
      val nomH = Real.max (60.0, titleH + logoH + consH + Real.fromInt nRows * 14.0 + 22.0)
    in
      VizFigure.makePanel {
        sizePt = (w, nomH),
        render = fn book => fn {nextTag, overrideSizePt, ...} =>
          let
            val cfg' =
              case overrideSizePt of
                NONE => cfg
              | SOME (ow, _) => {
                  title = #title cfg,
                  startCol = #startCol cfg,
                  endCol = #endCol cfg,
                  showLogo = #showLogo cfg,
                  showConservation = #showConservation cfg,
                  proteinPalette = #proteinPalette cfg,
                  widthPt = ow,
                  theme = #theme cfg
                }
          in
            {
              scene = msaLogoToDraw (book, cfg', m),
              nextTag = nextTag,
              payload = NONE
            }
          end
      }
    end

  (* ---- Manhattan Plot ---- *)

  fun manhattanPlot (cfg : manhattan_config, hits : BioPopGen.gwas_hit list) : Plot.plot2d =
    let
      val w = #widthPt cfg
      val h = #heightPt cfg
      val gwP = #genomeWideP cfg
      val sugP = #suggestiveP cfg
      val () =
        if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
          failInvalid ("INVALID_DIMENSIONS", "manhattanPlot widthPt and heightPt must be positive")
        else if not (Real.isFinite gwP) orelse gwP <= 0.0 orelse gwP > 1.0 then
          failInvalid ("INVALID_THRESHOLD", "manhattanPlot genomeWideP must be in (0.0, 1.0]")
        else if not (Real.isFinite sugP) orelse sugP <= 0.0 orelse sugP > 1.0 then
          failInvalid ("INVALID_THRESHOLD", "manhattanPlot suggestiveP must be in (0.0, 1.0]")
        else ()

      fun hitNegLog10P (hit : BioPopGen.gwas_hit) : real option =
        let val nlp = #negLog10P hit in
          if Real.isFinite nlp andalso nlp >= 0.0 then SOME nlp
          else if isValidP (#pValue hit) then SOME (negLog10 (#pValue hit))
          else NONE
        end

      val byChrom : (string * (BioPopGen.gwas_hit * real) list) list =
        let
          val orderRev : string list ref = ref []
          val mapRef : (BioPopGen.gwas_hit * real) list StringMap.map ref = ref StringMap.empty
          val () = List.app (fn (hit : BioPopGen.gwas_hit) =>
            case hitNegLog10P hit of
              NONE => ()
            | SOME y =>
                let val ch = #chrom hit in
                  case StringMap.find (!mapRef, ch) of
                    NONE => (orderRev := ch :: (!orderRev);
                             mapRef := StringMap.insert (!mapRef, ch, [(hit, y)]))
                  | SOME xs => mapRef := StringMap.insert (!mapRef, ch, (hit, y) :: xs)
                end) hits
        in
          List.map (fn ch => (ch, List.rev (Option.getOpt (StringMap.find (!mapRef, ch), []))))
            (List.rev (!orderRev))
        end

      val evenPts : (real * real) list ref = ref []
      val oddPts : (real * real) list ref = ref []
      val ticks : VizScale.tick list ref = ref []
      val ranked : (real * real * string) list ref = ref []

      val totalX = ref 0.0
      val _ =
        ListPair.app (fn ((chrom, chHits), cIdx) =>
          let
            val maxPos =
              List.foldl (fn ((hit : BioPopGen.gwas_hit, _), mx) =>
                Real.max (mx, Real.fromLargeInt (Int64.toLarge (BioCoord.posToZero (#pos hit)))))
                1.0 chHits
            val offset = !totalX
            val span = Real.max (1.0, maxPos)
            val mid = offset + 0.5 * span
            val () = ticks := {value = mid, label = chrom, major = true} :: (!ticks)
            val targetRef = if cIdx mod 2 = 0 then evenPts else oddPts
          in
            List.app (fn (hit : BioPopGen.gwas_hit, y : real) =>
              let
                val x = offset + Real.fromLargeInt (Int64.toLarge (BioCoord.posToZero (#pos hit)))
              in
                targetRef := (x, y) :: (!targetRef);
                case #id hit of
                  SOME lbl => ranked := (y, x, lbl) :: (!ranked)
                | NONE => ()
              end) chHits;
            totalX := offset + span * 1.05
          end)
          (byChrom, List.tabulate (List.length byChrom, fn i => i))

      val pal = #palette (#base (#theme cfg))
      val colEven = palColor (pal, 4) (* blue *)
      val colOdd = palColor (pal, 1)  (* sky blue *)
      val gwCol = palColor (pal, 5)   (* vermilion *)
      val sugCol = #mutedForeground (#base (#theme cfg))

      val lEven =
        Plot.withColor colEven
          (Plot.withMarker (Plot.MarkerCircle, 2.4)
            (Plot.scatter (Vector.fromList (List.rev (!evenPts)))))
      val lOdd =
        Plot.withColor colOdd
          (Plot.withMarker (Plot.MarkerCircle, 2.4)
            (Plot.scatter (Vector.fromList (List.rev (!oddPts)))))

      val gwY = negLog10 (#genomeWideP cfg)
      val sugY = negLog10 (#suggestiveP cfg)
      val gwLine =
        Plot.withLabel "Genome-wide"
          (Plot.withColor gwCol (Plot.withDash [5.0, 3.0] (Plot.hline gwY)))
      val sugLine =
        Plot.withLabel "Suggestive"
          (Plot.withColor sugCol (Plot.withDash [3.0, 3.0] (Plot.hline sugY)))

      val topAnnots =
        if #annotateTopN cfg <= 0 then []
        else
          let
            val arr = Array.fromList (!ranked)
            val () = ArraySort.sort (fn ((y1, _, _), (y2, _, _)) => Real.compare (y2, y1)) arr
            val nTop = Int.min (#annotateTopN cfg, Array.length arr)
          in
            List.tabulate (nTop, fn i =>
              let val (y, x, lbl) = Array.sub (arr, i)
              in Plot.textAnnot {x = x, y = y + 0.15, text = lbl} end)
          end

      val baseLayers =
        if List.null (!oddPts) then [lEven, gwLine, sugLine] @ topAnnots
        else [lEven, lOdd, gwLine, sugLine] @ topAnnots

      val tickOpt = if List.null (!ticks) then NONE else SOME (List.rev (!ticks))
      val p0 =
        Plot.withXTicks tickOpt
          (Plot.withYLabel "-log10(p)"
            (Plot.withXLabel "Chromosome"
              (Plot.withSizePt (w, h)
                (Plot.withTheme (makePlotTheme (#theme cfg))
                  (Plot.plot2d baseLayers)))))
    in
      applyOptTitle (#title cfg, p0)
    end

  (* ---- Volcano Plot ---- *)

  fun volcanoPlot (cfg : volcano_config, pts : volcano_point list) : Plot.plot2d =
    let
      val w = #widthPt cfg
      val h = #heightPt cfg
      val pTh = #pThreshold cfg
      val rawFc = #fcThreshold cfg
      val () =
        if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
          failInvalid ("INVALID_DIMENSIONS", "volcanoPlot widthPt and heightPt must be positive")
        else if not (Real.isFinite rawFc) then
          failInvalid ("INVALID_THRESHOLD", "volcanoPlot fcThreshold must be finite")
        else if not (Real.isFinite pTh) orelse pTh <= 0.0 orelse pTh > 1.0 then
          failInvalid ("INVALID_THRESHOLD", "volcanoPlot pThreshold must be in (0.0, 1.0]")
        else ()

      val fcTh = Real.abs rawFc
      val yTh = negLog10 pTh

      val upPts : (real * real) list ref = ref []
      val downPts : (real * real) list ref = ref []
      val nsPts : (real * real) list ref = ref []
      val ranked : (real * real * string) list ref = ref []

      val () = List.app (fn (pt : volcano_point) =>
        let
          val x = #log2Fc pt
          val p = #pValue pt
        in
          if Real.isFinite x andalso isValidP p then
            let val y = negLog10 p in
              if p <= pTh andalso x >= fcTh then
                (upPts := (x, y) :: (!upPts);
                 case #label pt of SOME lbl => ranked := (y, x, lbl) :: (!ranked) | NONE => ())
              else if p <= pTh andalso x <= ~fcTh then
                (downPts := (x, y) :: (!downPts);
                 case #label pt of SOME lbl => ranked := (y, x, lbl) :: (!ranked) | NONE => ())
              else
                nsPts := (x, y) :: (!nsPts)
            end
          else ()
        end) pts

      val pal = #palette (#base (#theme cfg))
      val upCol = palColor (pal, 5)
      val downCol = palColor (pal, 4)
      val nsCol = #mutedForeground (#base (#theme cfg))

      val nsLayer =
        Plot.withLabel "NS"
          (Plot.withColor nsCol
            (Plot.withOpacity 0.55
              (Plot.withMarker (Plot.MarkerCircle, 2.2)
                (Plot.scatter (Vector.fromList (List.rev (!nsPts)))))))
      val upLayer =
        Plot.withLabel "Up"
          (Plot.withColor upCol
            (Plot.withMarker (Plot.MarkerCircle, 2.8)
              (Plot.scatter (Vector.fromList (List.rev (!upPts))))))
      val downLayer =
        Plot.withLabel "Down"
          (Plot.withColor downCol
            (Plot.withMarker (Plot.MarkerCircle, 2.8)
              (Plot.scatter (Vector.fromList (List.rev (!downPts))))))

      val threshLines = [
        Plot.withColor nsCol (Plot.withDash [4.0, 3.0] (Plot.hline yTh)),
        Plot.withColor nsCol (Plot.withDash [4.0, 3.0] (Plot.vline fcTh)),
        Plot.withColor nsCol (Plot.withDash [4.0, 3.0] (Plot.vline (~fcTh)))
      ]

      val topAnnots =
        if #annotateTopN cfg <= 0 then []
        else
          let
            val arr = Array.fromList (!ranked)
            val () = ArraySort.sort (fn ((y1, _, _), (y2, _, _)) => Real.compare (y2, y1)) arr
            val nTop = Int.min (#annotateTopN cfg, Array.length arr)
          in
            List.tabulate (nTop, fn i =>
              let val (y, x, lbl) = Array.sub (arr, i)
              in Plot.textAnnot {x = x, y = y + 0.12, text = lbl} end)
          end

      val p0 =
        Plot.withYLabel "-log10(p)"
          (Plot.withXLabel "log2(Fold Change)"
            (Plot.withSizePt (w, h)
              (Plot.withTheme (makePlotTheme (#theme cfg))
                (Plot.plot2d ([nsLayer, downLayer, upLayer] @ threshLines @ topAnnots)))))
    in
      applyOptTitle (#title cfg, p0)
    end

  (* ---- GWAS Q-Q Plot ---- *)

  fun gwasQqPlot {title : string option, widthPt : real, heightPt : real, theme : BioVizTheme.t}
                 (pValues : real vector) : Plot.plot2d =
    let
      val () =
        if not (Real.isFinite widthPt) orelse not (Real.isFinite heightPt) orelse widthPt <= 0.0 orelse heightPt <= 0.0 then
          failInvalid ("INVALID_DIMENSIONS", "gwasQqPlot widthPt and heightPt must be positive")
        else ()

      val finiteList =
        Vector.foldr (fn (p, acc) =>
          if Real.isFinite p andalso p >= 0.0 andalso p <= 1.0 then p :: acc else acc) [] pValues
      val arr = Array.fromList finiteList
      val () = ArraySort.sort Real.compare arr
      val n = Array.length arr
      val pts =
        Vector.tabulate (n, fn i =>
          let
            val obs = negLog10 (Array.sub (arr, i))
            val expP = (Real.fromInt i + 0.5) / Real.fromInt n
            val expVal = negLog10 expP
          in
            (expVal, obs)
          end)

      val maxVal =
        Vector.foldl (fn ((x, y), mx) => Real.max (mx, Real.max (x, y))) 1.0 pts
      val lambdaGc =
        if n = 0 then 1.0
        else BioPopGen.genomicInflationLambda (Array.vector arr)

      val pal = #palette (#base theme)
      val ptCol = palColor (pal, 4)
      val diagCol = palColor (pal, 5)

      val scatterLayer =
        Plot.withLabel "Observed"
          (Plot.withColor ptCol
            (Plot.withMarker (Plot.MarkerCircle, 2.5)
              (Plot.scatter pts)))
      val diagLayer =
        Plot.withLabel "Expected (y = x)"
          (Plot.withColor diagCol
            (Plot.withDash [4.0, 3.0]
              (Plot.abline {intercept = 0.0, slope = 1.0})))
      val annotLayer =
        Plot.textAnnot {
          x = 0.12 * maxVal,
          y = 0.90 * maxVal,
          text = "lambda_GC = " ^ fmtFixed (3, lambdaGc)
        }

      val p0 =
        Plot.withYLabel "Observed -log10(p)"
          (Plot.withXLabel "Expected -log10(p)"
            (Plot.withSizePt (widthPt, heightPt)
              (Plot.withTheme (makePlotTheme theme)
                (Plot.plot2d [diagLayer, scatterLayer, annotLayer]))))
    in
      applyOptTitle (title, p0)
    end
end
