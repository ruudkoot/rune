(* Pure-SML phylogenetic tree rendering (rectangular, slanted, circular, and fan)
   with branch-length scale bars, support badges, clade highlights, and collapsed
   clade wedges over lib/draw, lib/svg, and lib/viz. *)

(* Implements: BIO_VIZ_PHYLO *)
structure BioVizPhylo :> BIO_VIZ_PHYLO =
struct
  datatype layout =
      Rectangular
    | Slanted
    | Circular
    | Fan of {startDeg : real, sweepDeg : real}

  type clade_highlight = {
    nodeId : int,
    label : string option,
    fill : Color.t
  }

  type config = {
    layout : layout,
    useBranchLengths : bool,
    widthPt : real,
    heightPt : real,
    title : string option,
    showTipLabels : bool,
    showSupport : bool,
    minSupportToShow : real,
    showScaleBar : bool,
    highlights : clade_highlight list,
    collapsedNodes : (int * string) list,
    tipColors : (string * Color.t) list,
    theme : BioVizTheme.theme
  }

  val defaultConfig : config = {
    layout = Rectangular,
    useBranchLengths = true,
    widthPt = 480.0,
    heightPt = 360.0,
    title = NONE,
    showTipLabels = true,
    showSupport = true,
    minSupportToShow = 0.0,
    showScaleBar = true,
    highlights = [],
    collapsedNodes = [],
    tipColors = [],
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

  fun fmtNum (r : real) : string =
    let
      val rounded = Real.round r
      val raw =
        if Real.abs (r - Real.fromInt rounded) < 1.0e~6 andalso Real.abs r < 1.0e6 then
          Int.toString rounded
        else
          Real.fmt (StringCvt.FIX (SOME 3)) r
      val n = String.size raw
      val s = CharVector.tabulate (n, fn i =>
        let val c = String.sub (raw, i) in if c = #"~" then #"-" else c end)
    in
      if CharVector.exists (fn c => c = #".") s then
        let
          fun trimZeroes idx =
            if idx <= 0 then s
            else
              let val c = String.sub (s, idx) in
                if c = #"0" then trimZeroes (idx - 1)
                else if c = #"." then String.substring (s, 0, idx)
                else String.substring (s, 0, idx + 1)
              end
        in
          trimZeroes (String.size s - 1)
        end
      else s
    end

  fun degToRad (d : real) : real = d * (Math.pi / 180.0)
  fun radToDeg (r : real) : real = r * (180.0 / Math.pi)

  fun niceStep (target : real) : real =
    if not (Real.isFinite target) orelse target <= 0.0 then 1.0
    else
      let
        val exp10 = Real.fromInt (Real.floor (Math.ln target / Math.ln 10.0))
        val pow10 = Math.pow (10.0, exp10)
        val frac = target / pow10
        val nice =
          if frac < 1.5 then 1.0
          else if frac < 3.5 then 2.0
          else if frac < 7.5 then 5.0
          else 10.0
      in
        nice * pow10
      end

  (* ---- Layout Computation ---- *)

  type laid_node = {
    id : int,
    name : string option,
    collapsedLabel : string option,
    support : real option,
    isLeaf : bool,
    depthX : real,
    posY : real,
    minLeaf : int,
    maxLeaf : int,
    parentId : int option,
    childrenIds : int list
  }

  fun computeTreeLayout (cfg : config, t : BioPhylo.tree)
      : {nodes : laid_node list, byId : laid_node IntMap.map, numLeaves : int, maxDepth : real} =
    let
      val collapsedMap =
        List.foldl (fn ((nid, lbl), m) => IntMap.insert (m, nid, lbl))
          IntMap.empty (#collapsedNodes cfg)

      fun cladogramHeight (BioPhylo.Node {id, children, ...}) : int =
        case IntMap.find (collapsedMap, id) of
          SOME _ => 0
        | NONE =>
            (case children of
               [] => 0
             | _ =>
                 1 + List.foldl (fn (ch, mx) => Int.max (mx, cladogramHeight ch)) 0 children)

      val maxCladH = cladogramHeight (#root t)
      val leafIdx = ref 0
      val allNodes : laid_node list ref = ref []

      fun walk (BioPhylo.Node {id, name, branchLength, support, children, ...},
                parentId : int option,
                cumX : real) : laid_node =
        let
          val collapsedOpt = IntMap.find (collapsedMap, id)
          val effectiveChildren =
            case collapsedOpt of
              SOME _ => []
            | NONE => children
          val myDepthX =
            if #useBranchLengths cfg then
              case parentId of
                NONE => 0.0
              | SOME _ =>
                  let val bl = Option.getOpt (branchLength, 1.0)
                  in cumX + (if bl > 0.0 then bl else 0.0) end
            else
              let val h = cladogramHeight (BioPhylo.Node {
                    id = id, name = name, branchLength = branchLength,
                    support = support, meta = [], children = effectiveChildren
                  })
              in Real.fromInt (maxCladH - h) end
        in
          case effectiveChildren of
            [] =>
              let
                val idx = !leafIdx
                val () = leafIdx := idx + 1
                val ln : laid_node = {
                  id = id,
                  name = name,
                  collapsedLabel = collapsedOpt,
                  support = support,
                  isLeaf = true,
                  depthX = myDepthX,
                  posY = Real.fromInt idx,
                  minLeaf = idx,
                  maxLeaf = idx,
                  parentId = parentId,
                  childrenIds = []
                }
              in
                allNodes := ln :: (!allNodes);
                ln
              end
          | _ =>
              let
                val kids = List.map (fn ch => walk (ch, SOME id, myDepthX)) effectiveChildren
                val firstKid = List.hd kids
                val lastKid = List.last kids
                val minL = List.foldl (fn (k, m) => Int.min (m, #minLeaf k)) (#minLeaf firstKid) kids
                val maxL = List.foldl (fn (k, m) => Int.max (m, #maxLeaf k)) (#maxLeaf firstKid) kids
                val midY = 0.5 * (#posY firstKid + #posY lastKid)
                val nd : laid_node = {
                  id = id,
                  name = name,
                  collapsedLabel = NONE,
                  support = support,
                  isLeaf = false,
                  depthX = myDepthX,
                  posY = midY,
                  minLeaf = minL,
                  maxLeaf = maxL,
                  parentId = parentId,
                  childrenIds = List.map #id kids
                }
              in
                allNodes := nd :: (!allNodes);
                nd
              end
        end

      val _ = walk (#root t, NONE, 0.0)
      val nodeList = List.rev (!allNodes)
      val maxD =
        List.foldl (fn (nd, mx) => Real.max (mx, #depthX nd)) 0.0 nodeList
      val maxDepth = if maxD <= 0.0 then 1.0 else maxD
      val byId =
        List.foldl (fn (nd, m) => IntMap.insert (m, #id nd, nd)) IntMap.empty nodeList
    in
      {nodes = nodeList, byId = byId, numLeaves = Int.max (1, !leafIdx), maxDepth = maxDepth}
    end

  (* ---- Drawing Helpers ---- *)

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
    cap = DrawPath.CapRound,
    join = DrawPath.JoinRound,
    dash = [],
    dashOffset = 0.0
  }

  (* ---- Unified Scene + SVG Renderer ---- *)

  fun renderBoth (book : FontBook.t, cfg : config, t : BioPhylo.tree)
      : Draw.scene * Svg.document =
    let
      val w = #widthPt cfg
      val h = #heightPt cfg
      val () =
        if not (Real.isFinite w) orelse not (Real.isFinite h) orelse w <= 0.0 orelse h <= 0.0 then
          failInvalid ("INVALID_DIMENSIONS", "BioVizPhylo widthPt and heightPt must be positive finite reals")
        else ()

      val btheme = #theme cfg
      val base = #base btheme
      val bgCol = #background base
      val fgCol = #foreground base
      val mutedCol = #mutedForeground base
      val branchCol = #branchStroke btheme
      val fontFam =
        case #families (#prose (#typeface base)) of
          f :: _ => f
        | [] => "sans-serif"

      val {nodes, byId, numLeaves, maxDepth} = computeTreeLayout (cfg, t)

      val tipColorMap =
        List.foldl (fn ((nm, col), m) => StringMap.insert (m, nm, col))
          StringMap.empty (#tipColors cfg)

      val drawAcc : Draw.node list ref = ref []
      val svgAcc : Svg.node list ref = ref []
      fun emitDraw n = drawAcc := n :: (!drawAcc)
      fun emitSvg n = svgAcc := n :: (!svgAcc)

      (* Background rect for SVG *)
      val () = emitSvg (SvgBuild.rect [SvgBuild.fillColor bgCol] {
        x = 0.0, y = 0.0, width = w, height = h
      })

      val titlePad =
        case #title cfg of
          NONE => 14.0
        | SOME ttl =>
            let
              val para = layoutLabel (book, base, #titleSizePt base, FontLayout.AlignCenter, ttl)
              val tx = 0.5 * (w - #widthPt para)
              val ty = 10.0
            in
              emitDraw (Draw.Paragraph {
                origin = Geom2d.pt (tx, ty),
                paragraph = para,
                paint = Draw.Solid fgCol
              });
              emitSvg (SvgBuild.text [
                SvgBuild.fillColor fgCol,
                SvgBuild.fontFamily fontFam,
                SvgBuild.fontSize (#titleSizePt base),
                SvgBuild.fontWeight "bold",
                SvgBuild.anchorMiddle
              ] {x = 0.5 * w, y = ty + #titleSizePt base} ttl);
              ty + #heightPt para + 10.0
            end

      val scalePad = if #showScaleBar cfg andalso #useBranchLengths cfg then 30.0 else 14.0

      fun drawLine (p1 : Geom2d.point, p2 : Geom2d.point, col : Color.t, width : real) =
        let
          val pts = Vector.fromList [p1, p2]
        in
          emitDraw (Draw.Stroke {
            contours = DrawPath.polyline pts,
            style = strokeStyle width,
            paint = Draw.Solid col
          });
          emitSvg (SvgBuild.line [
            SvgBuild.strokeColor col,
            SvgBuild.strokeWidth width,
            SvgBuild.linecap SvgStyle.RoundCap
          ] {x1 = #x p1, y1 = #y p1, x2 = #x p2, y2 = #y p2})
        end

      fun drawPoly (ptsList : Geom2d.point list, fillOpt : Color.t option,
                    strokeOpt : (Color.t * real) option, closed : bool) =
        let
          val ptsVec = Vector.fromList ptsList
          val contours = if closed then DrawPath.polygon ptsVec else DrawPath.polyline ptsVec
        in
          (case (fillOpt, strokeOpt) of
             (SOME fc, SOME (sc, sw)) =>
               (emitDraw (Draw.FillAndStroke {
                  contours = contours, rule = Draw.NonZero,
                  fill = Draw.Solid fc, style = strokeStyle sw, stroke = Draw.Solid sc
                });
                emitSvg ((if closed then SvgBuild.polygon else SvgBuild.polyline) [
                  SvgBuild.fillColor fc, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
                ] ptsList))
           | (SOME fc, NONE) =>
               (emitDraw (Draw.Fill {
                  contours = contours, rule = Draw.NonZero, paint = Draw.Solid fc
                });
                emitSvg ((if closed then SvgBuild.polygon else SvgBuild.polyline) [
                  SvgBuild.fillColor fc, SvgBuild.stroke SvgStyle.PaintNone
                ] ptsList))
           | (NONE, SOME (sc, sw)) =>
               (emitDraw (Draw.Stroke {
                  contours = contours, style = strokeStyle sw, paint = Draw.Solid sc
                });
                emitSvg ((if closed then SvgBuild.polygon else SvgBuild.polyline) [
                  SvgBuild.noFill, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
                ] ptsList))
           | (NONE, NONE) => ())
        end

      fun drawRect (box : Geom2d.box, fillOpt : Color.t option, strokeOpt : (Color.t * real) option) =
        let
          val contours = DrawPath.rect box
          val x = #minX box
          val y = #minY box
          val rw = #maxX box - #minX box
          val rh = #maxY box - #minY box
        in
          case (fillOpt, strokeOpt) of
            (SOME fc, SOME (sc, sw)) =>
              (emitDraw (Draw.FillAndStroke {
                 contours = contours, rule = Draw.NonZero,
                 fill = Draw.Solid fc, style = strokeStyle sw, stroke = Draw.Solid sc
               });
               emitSvg (SvgBuild.rect [
                 SvgBuild.fillColor fc, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
               ] {x = x, y = y, width = rw, height = rh}))
          | (SOME fc, NONE) =>
              (emitDraw (Draw.Fill {
                 contours = contours, rule = Draw.NonZero, paint = Draw.Solid fc
               });
               emitSvg (SvgBuild.rect [SvgBuild.fillColor fc] {x = x, y = y, width = rw, height = rh}))
          | (NONE, SOME (sc, sw)) =>
              (emitDraw (Draw.Stroke {
                 contours = contours, style = strokeStyle sw, paint = Draw.Solid sc
               });
               emitSvg (SvgBuild.rect [
                 SvgBuild.noFill, SvgBuild.strokeColor sc, SvgBuild.strokeWidth sw
               ] {x = x, y = y, width = rw, height = rh}))
          | (NONE, NONE) => ()
        end

      fun drawCircle (center : Geom2d.point, rad : real, fillCol : Color.t) =
        (emitDraw (Draw.Fill {
           contours = DrawPath.circle (center, rad),
           rule = Draw.NonZero,
           paint = Draw.Solid fillCol
         });
         emitSvg (SvgBuild.circle [
           SvgBuild.fillColor fillCol
         ] {cx = #x center, cy = #y center, r = rad}))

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

      val maxTipLabelW =
        if not (#showTipLabels cfg) then 0.0
        else
          List.foldl (fn (nd, mx) =>
            if not (#isLeaf nd) then mx
            else
              let
                val lblOpt =
                  case #collapsedLabel nd of
                    SOME s => SOME s
                  | NONE => #name nd
              in
                case lblOpt of
                  NONE => mx
                | SOME lbl =>
                    let val para = layoutLabel (book, base, #smallSizePt base, FontLayout.AlignLeft, lbl)
                    in Real.max (mx, #widthPt para) end
              end) 0.0 nodes

      fun renderCartesian (isRect : bool, tipW : real) : unit =
        let
          val leftPad = 20.0
          val rightPad = if #showTipLabels cfg then Real.min (0.42 * w, tipW + 24.0) else 20.0
          val topPad = titlePad
          val botPad = h - scalePad
          val plotW = Real.max (20.0, w - leftPad - rightPad)
          val plotH = Real.max (20.0, botPad - topPad)
          val denomY = Real.fromInt (Int.max (1, numLeaves - 1))
          val leafStepY = if numLeaves <= 1 then plotH * 0.5 else plotH / denomY

          fun sx d = leftPad + (d / maxDepth) * plotW
          fun sy py =
            if numLeaves <= 1 then topPad + 0.5 * plotH
            else topPad + (py / denomY) * plotH

          (* 1. Clade highlights *)
          val () = List.app (fn (hl : clade_highlight) =>
            case IntMap.find (byId, #nodeId hl) of
              NONE => ()
            | SOME nd =>
                let
                  val x0 = Real.max (leftPad - 4.0, sx (#depthX nd) - 4.0)
                  val x1 = leftPad + plotW + (if #showTipLabels cfg then tipW + 12.0 else 6.0)
                  val halfStep = Real.min (12.0, 0.45 * leafStepY)
                  val y0 = sy (Real.fromInt (#minLeaf nd)) - halfStep
                  val y1 = sy (Real.fromInt (#maxLeaf nd)) + halfStep
                  val fillC = Color.withAlpha 0.18 (#fill hl)
                in
                  drawRect ({minX = x0, minY = y0, maxX = x1, maxY = y1}, SOME fillC, NONE);
                  case #label hl of
                    NONE => ()
                  | SOME lbl =>
                      drawText (x1 - 4.0, y0 + 7.0, #smallSizePt base * 0.9,
                                #fill hl, FontLayout.AlignRight, lbl)
                end) (#highlights cfg)

          (* 2. Branches *)
          val () = List.app (fn (nd : laid_node) =>
            let
              val px = sx (#depthX nd)
              val py = sy (#posY nd)
            in
              List.app (fn cid =>
                case IntMap.find (byId, cid) of
                  NONE => ()
                | SOME ch =>
                    let
                      val cx = sx (#depthX ch)
                      val cy = sy (#posY ch)
                    in
                      if isRect then
                        (drawLine (Geom2d.pt (px, py), Geom2d.pt (px, cy), branchCol, 1.2);
                         drawLine (Geom2d.pt (px, cy), Geom2d.pt (cx, cy), branchCol, 1.2))
                      else
                        drawLine (Geom2d.pt (px, py), Geom2d.pt (cx, cy), branchCol, 1.2)
                    end) (#childrenIds nd)
            end) nodes

          (* 3. Nodes: collapsed triangles, support badges, tip dots & labels *)
          val () = List.app (fn (nd : laid_node) =>
            let
              val nx = sx (#depthX nd)
              val ny = sy (#posY nd)
            in
              case #collapsedLabel nd of
                SOME clbl =>
                  let
                    val wedgeEndX = Real.min (leftPad + plotW, nx + 26.0)
                    val halfH = Real.max (4.0, Real.min (12.0, 0.42 * leafStepY))
                    val tri = [
                      Geom2d.pt (nx, ny),
                      Geom2d.pt (wedgeEndX, ny - halfH),
                      Geom2d.pt (wedgeEndX, ny + halfH)
                    ]
                    val fc = Vector.sub (#cladePalette btheme, 0)
                  in
                    drawPoly (tri, SOME (Color.withAlpha 0.35 fc), SOME (branchCol, 1.0), true);
                    if #showTipLabels cfg then
                      drawText (wedgeEndX + 5.0, ny, #smallSizePt base, fgCol, FontLayout.AlignLeft, clbl)
                    else ()
                  end
              | NONE =>
                  if #isLeaf nd then
                    let
                      val lblOpt = #name nd
                      val tipColOpt =
                        case lblOpt of
                          SOME lbl => StringMap.find (tipColorMap, lbl)
                        | NONE => NONE
                      val () =
                        case tipColOpt of
                          SOME tc => drawCircle (Geom2d.pt (nx, ny), 3.0, tc)
                        | NONE => ()
                    in
                      if #showTipLabels cfg then
                        case lblOpt of
                          SOME lbl =>
                            let val txtCol = Option.getOpt (tipColOpt, fgCol) in
                              drawText (nx + 6.0, ny, #smallSizePt base, txtCol, FontLayout.AlignLeft, lbl)
                            end
                        | NONE => ()
                      else ()
                    end
                  else
                    if #showSupport cfg then
                      case #support nd of
                        SOME sup =>
                          if sup >= #minSupportToShow cfg then
                            drawText (nx - 3.0, ny - 6.0, #smallSizePt base * 0.85,
                                      mutedCol, FontLayout.AlignRight, fmtNum sup)
                          else ()
                      | NONE => ()
                    else ()
            end) nodes

          (* 4. Scale bar *)
          val () =
            if #showScaleBar cfg andalso #useBranchLengths cfg then
              let
                val barData = niceStep (0.2 * maxDepth)
                val barPx = Real.min (plotW * 0.6, (barData / maxDepth) * plotW)
                val bx0 = leftPad
                val bx1 = bx0 + barPx
                val by = h - 14.0
              in
                drawLine (Geom2d.pt (bx0, by), Geom2d.pt (bx1, by), fgCol, 1.3);
                drawLine (Geom2d.pt (bx0, by - 3.0), Geom2d.pt (bx0, by + 3.0), fgCol, 1.1);
                drawLine (Geom2d.pt (bx1, by - 3.0), Geom2d.pt (bx1, by + 3.0), fgCol, 1.1);
                drawText (0.5 * (bx0 + bx1), by - 8.0, #smallSizePt base * 0.85,
                          fgCol, FontLayout.AlignCenter, fmtNum barData)
              end
            else ()
        in
          ()
        end

      fun renderRadial (startDeg : real, sweepDeg : real, isFullCircle : bool, tipW : real) : unit =
        let
          val cx = 0.5 * w
          val availH = Real.max (40.0, h - titlePad - scalePad)
          val cy = titlePad + 0.5 * availH
          val labelSpace = if #showTipLabels cfg then Real.min (0.26 * Real.min (w, availH), tipW + 14.0) else 12.0
          val maxR = Real.max (24.0, 0.5 * Real.min (w - 24.0, availH) - labelSpace)
          val denomA =
            if isFullCircle then Real.fromInt (Int.max (1, numLeaves))
            else Real.fromInt (Int.max (1, numLeaves - 1))

          fun angleRadOf (py : real) : real =
            if numLeaves <= 1 then degToRad (startDeg + 0.5 * sweepDeg)
            else degToRad (startDeg + (py / denomA) * sweepDeg)

          fun radiusOf (dx : real) : real = (dx / maxDepth) * maxR

          fun polarPt (r : real, theta : real) : Geom2d.point =
            Geom2d.pt (cx + r * Math.cos theta, cy + r * Math.sin theta)

          fun arcPoints (r : real, th1 : real, th2 : real) : Geom2d.point list =
            let
              val diff = th2 - th1
              val nSegs = Int.max (2, Real.ceil (Real.abs diff / (Math.pi / 24.0)))
            in
              List.tabulate (nSegs + 1, fn i =>
                let val f = Real.fromInt i / Real.fromInt nSegs in
                  polarPt (r, th1 + f * diff)
                end)
            end

          (* 1. Clade highlights *)
          val () = List.app (fn (hl : clade_highlight) =>
            case IntMap.find (byId, #nodeId hl) of
              NONE => ()
            | SOME nd =>
                let
                  val rIn = radiusOf (#depthX nd)
                  val rOut = maxR + 6.0
                  val halfStepAng =
                    if numLeaves <= 1 then 0.25
                    else 0.45 * Real.abs (degToRad (sweepDeg / denomA))
                  val thLo = angleRadOf (Real.fromInt (#minLeaf nd)) - halfStepAng
                  val thHi = angleRadOf (Real.fromInt (#maxLeaf nd)) + halfStepAng
                  val outerPts = arcPoints (rOut, thLo, thHi)
                  val innerPts = List.rev (arcPoints (rIn, thLo, thHi))
                  val fillC = Color.withAlpha 0.18 (#fill hl)
                in
                  drawPoly (outerPts @ innerPts, SOME fillC, NONE, true)
                end) (#highlights cfg)

          (* 2. Branches *)
          val () = List.app (fn (nd : laid_node) =>
            let
              val rp = radiusOf (#depthX nd)
              val ap = angleRadOf (#posY nd)
            in
              List.app (fn cid =>
                case IntMap.find (byId, cid) of
                  NONE => ()
                | SOME ch =>
                    let
                      val rc = radiusOf (#depthX ch)
                      val ac = angleRadOf (#posY ch)
                    in
                      if rp > 0.5 then
                        drawPoly (arcPoints (rp, ap, ac), NONE, SOME (branchCol, 1.2), false)
                      else ();
                      drawLine (polarPt (rp, ac), polarPt (rc, ac), branchCol, 1.2)
                    end) (#childrenIds nd)
            end) nodes

          (* 3. Nodes, collapsed wedges, support, tip labels *)
          val () = List.app (fn (nd : laid_node) =>
            let
              val rn = radiusOf (#depthX nd)
              val an = angleRadOf (#posY nd)
              val pt = polarPt (rn, an)
            in
              case #collapsedLabel nd of
                SOME clbl =>
                  let
                    val rEnd = Real.min (maxR, rn + 22.0)
                    val dAng = 0.08
                    val tri = [pt, polarPt (rEnd, an - dAng), polarPt (rEnd, an + dAng)]
                    val fc = Vector.sub (#cladePalette btheme, 0)
                  in
                    drawPoly (tri, SOME (Color.withAlpha 0.35 fc), SOME (branchCol, 1.0), true);
                    if #showTipLabels cfg then
                      let
                        val lp = polarPt (rEnd + 5.0, an)
                        val cosA = Math.cos an
                        val align =
                          if cosA >= 0.15 then FontLayout.AlignLeft
                          else if cosA <= ~0.15 then FontLayout.AlignRight
                          else FontLayout.AlignCenter
                      in
                        drawText (#x lp, #y lp, #smallSizePt base, fgCol, align, clbl)
                      end
                    else ()
                  end
              | NONE =>
                  if #isLeaf nd then
                    let
                      val lblOpt = #name nd
                      val tipColOpt =
                        case lblOpt of
                          SOME lbl => StringMap.find (tipColorMap, lbl)
                        | NONE => NONE
                      val () =
                        case tipColOpt of
                          SOME tc => drawCircle (pt, 3.0, tc)
                        | NONE => ()
                    in
                      if #showTipLabels cfg then
                        case lblOpt of
                          SOME lbl =>
                            let
                              val lp = polarPt (rn + 6.0, an)
                              val cosA = Math.cos an
                              val align =
                                if cosA >= 0.15 then FontLayout.AlignLeft
                                else if cosA <= ~0.15 then FontLayout.AlignRight
                                else FontLayout.AlignCenter
                              val txtCol = Option.getOpt (tipColOpt, fgCol)
                            in
                              drawText (#x lp, #y lp, #smallSizePt base, txtCol, align, lbl)
                            end
                        | NONE => ()
                      else ()
                    end
                  else
                    if #showSupport cfg then
                      case #support nd of
                        SOME sup =>
                          if sup >= #minSupportToShow cfg then
                            let val sp = polarPt (Real.max (0.0, rn - 8.0), an) in
                              drawText (#x sp, #y sp, #smallSizePt base * 0.8,
                                        mutedCol, FontLayout.AlignCenter, fmtNum sup)
                            end
                          else ()
                      | NONE => ()
                    else ()
            end) nodes

          (* 4. Scale bar *)
          val () =
            if #showScaleBar cfg andalso #useBranchLengths cfg then
              let
                val barData = niceStep (0.25 * maxDepth)
                val barPx = Real.min (w * 0.35, (barData / maxDepth) * maxR)
                val bx0 = 18.0
                val bx1 = bx0 + barPx
                val by = h - 14.0
              in
                drawLine (Geom2d.pt (bx0, by), Geom2d.pt (bx1, by), fgCol, 1.3);
                drawLine (Geom2d.pt (bx0, by - 3.0), Geom2d.pt (bx0, by + 3.0), fgCol, 1.1);
                drawLine (Geom2d.pt (bx1, by - 3.0), Geom2d.pt (bx1, by + 3.0), fgCol, 1.1);
                drawText (0.5 * (bx0 + bx1), by - 8.0, #smallSizePt base * 0.85,
                          fgCol, FontLayout.AlignCenter, fmtNum barData)
              end
            else ()
        in
          ()
        end

      val () =
        case #layout cfg of
          Rectangular => renderCartesian (true, maxTipLabelW)
        | Slanted => renderCartesian (false, maxTipLabelW)
        | Circular => renderRadial (0.0, 360.0, true, maxTipLabelW)
        | Fan {startDeg, sweepDeg} => renderRadial (startDeg, sweepDeg, false, maxTipLabelW)

      val scene : Draw.scene = {
        widthPt = w,
        heightPt = h,
        background = SOME bgCol,
        root = Draw.Group (List.rev (!drawAcc))
      }
      val svgDoc = SvgBuild.doc {width = w, height = h} (List.rev (!svgAcc))
    in
      (scene, svgDoc)
    end

  fun toDraw (book : FontBook.t, cfg : config, t : BioPhylo.tree) : Draw.scene =
    #1 (renderBoth (book, cfg, t))

  fun toSvg (book : FontBook.t, cfg : config, t : BioPhylo.tree) : Svg.document =
    #2 (renderBoth (book, cfg, t))

  fun toPanel (cfg : config, t : BioPhylo.tree) : VizFigure.panel =
    VizFigure.makePanel {
      sizePt = (#widthPt cfg, #heightPt cfg),
      render = fn book => fn {nextTag, overrideSizePt, ...} =>
        let
          val cfg' =
            case overrideSizePt of
              NONE => cfg
            | SOME (ow, oh) => {
                layout = #layout cfg,
                useBranchLengths = #useBranchLengths cfg,
                widthPt = ow,
                heightPt = oh,
                title = #title cfg,
                showTipLabels = #showTipLabels cfg,
                showSupport = #showSupport cfg,
                minSupportToShow = #minSupportToShow cfg,
                showScaleBar = #showScaleBar cfg,
                highlights = #highlights cfg,
                collapsedNodes = #collapsedNodes cfg,
                tipColors = #tipColors cfg,
                theme = #theme cfg
              }
        in
          {
            scene = toDraw (book, cfg', t),
            nextTag = nextTag,
            payload = NONE
          }
        end
    }
end
