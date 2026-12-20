(* Visual themes for graph diagrams extending `VizTheme.t` with node, edge,
   cluster, port, and label styling defaults across nine curated presets.

   Area: Graphics *)
signature GRAPH_THEME =
sig
  (* ---- Types ---- *)

  (* Graph visual theme extending `VizTheme.t` with diagram element defaults.

     Figure: All nine curated `GraphTheme` presets showing cluster, node, edge, and label styling.

         let
           val book = FontBook.default ()
           val items = [
             ("publication", publication), ("classic", classic), ("minimal", minimal),
             ("dark", dark), ("tufte", tufte), ("tikz", tikz),
             ("graphviz", graphviz), ("gephi", gephi), ("elk", elk)
           ]
           val cols = 3
           val cardW = 126.0
           val cardH = 62.0
           val gap = 8.0
           val w = 12.0 + Real.fromInt cols * cardW + Real.fromInt (cols - 1) * gap
           val h = 12.0 + 3.0 * cardH + 2.0 * gap
           fun drawCard (idx, (nm, th : t)) =
             let
               val r = idx div cols
               val c = idx mod cols
               val x = 6.0 + Real.fromInt c * (cardW + gap)
               val y = 6.0 + Real.fromInt r * (cardH + gap)
               val bgBox = {minX = x, minY = y, maxX = x + cardW, maxY = y + cardH}
               val bg = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect (bgBox, 4.0, 4.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#background (#base th)),
                 style = {widthPt = 0.7, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (#borderColor (#base th))
               }
               val clusBox = {minX = x + 6.0, minY = y + 18.0, maxX = x + cardW - 6.0, maxY = y + cardH - 6.0}
               val clus = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect (clusBox, #clusterCornerRadiusPt th, #clusterCornerRadiusPt th),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#clusterFill th),
                 style = {widthPt = #clusterStrokeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = #clusterDash th, dashOffset = 0.0},
                 stroke = Draw.Solid (#clusterStroke th)
               }
               val n1Box = {minX = x + 14.0, minY = y + 26.0, maxX = x + 46.0, maxY = y + 48.0}
               val n2Box = {minX = x + 78.0, minY = y + 26.0, maxX = x + 110.0, maxY = y + 48.0}
               val sty = {widthPt = #nodeStrokeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val n1 = GraphShape.render {shape = #nodeShape th, box = n1Box, fill = SOME (Draw.Solid (#nodeFill th)), stroke = SOME (Draw.Solid (#nodeStroke th)), strokeStyle = sty}
               val n2 = GraphShape.render {shape = #nodeShape th, box = n2Box, fill = SOME (Draw.Solid (#nodeFill th)), stroke = SOME (Draw.Solid (#nodeStroke th)), strokeStyle = sty}
               val edgeN = Draw.Stroke {
                 contours = [[Geom2d.SegLine (Geom2d.pt (x + 46.0, y + 37.0), Geom2d.pt (x + 78.0, y + 37.0))]],
                 style = {widthPt = #edgeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = #edgeDash th, dashOffset = 0.0},
                 paint = Draw.Solid (#edgeStroke th)
               }
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = #typeface (#base th), sizePt = 8.0, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } nm
               val titleN = Draw.Paragraph {origin = Geom2d.pt (x + 8.0, y + 4.0), paragraph = para, paint = Draw.Solid (#foreground (#base th))}
             in
               Draw.Group [bg, clus, edgeN, n1, n2, titleN]
             end
         in
           {
             widthPt = w,
             heightPt = h,
             background = SOME Color.white,
             root = Draw.Group (List.tabulate (List.length items, fn i => drawCard (i, List.nth (items, i))))
           }
         end *)
  type t = {
    base : VizTheme.t,
    nodeFill : Color.t,
    nodeStroke : Color.t,
    nodeStrokeWidthPt : real,
    nodeShape : GraphShape.t,
    nodePaddingPt : real,
    nodeCornerRadiusPt : real,
    nodeShadow : bool,
    edgeStroke : Color.t,
    edgeWidthPt : real,
    edgeDash : real list,
    arrowSizePt : real,
    clusterFill : Color.t,
    clusterStroke : Color.t,
    clusterStrokeWidthPt : real,
    clusterDash : real list,
    clusterCornerRadiusPt : real,
    portFill : Color.t,
    portStroke : Color.t,
    portSizePt : real,
    labelColor : Color.t,
    labelSizePt : real,
    edgeLabelColor : Color.t,
    edgeLabelSizePt : real,
    labelHaloColor : Color.t option
  }

  (* ---- Curated presets ---- *)

  (* Clean journal-ready graph theme backed by `VizTheme.publication`.

     Example: `#name (#base publication) = "publication" andalso Color.contrastRatio (#nodeFill publication, #labelColor publication) >= 7.0` *)
  val publication : t

  (* Traditional high-contrast theme backed by `VizTheme.classic`.

     Example: `#name (#base classic) = "classic" andalso Color.contrastRatio (#nodeFill classic, #labelColor classic) >= 7.0` *)
  val classic : t

  (* Low-clutter light theme backed by `VizTheme.minimal`.

     Example: `#name (#base minimal) = "minimal"` *)
  val minimal : t

  (* High-contrast dark-background theme backed by `VizTheme.dark`.

     Example: `#name (#base dark) = "dark" andalso Color.luminance (#background (#base dark)) < 0.1` *)
  val dark : t

  (* Edward Tufte high data-ink ratio theme backed by `VizTheme.tufte`.

     Example: `#name (#base tufte) = "tufte"` *)
  val tufte : t

  (* Crisp LaTeX/TikZ-inspired diagram theme backed by `VizTheme.tikz`.

     Example: `#name (#base tikz) = "tikz"` *)
  val tikz : t

  (* Classic Graphviz `dot`/`neato` ellipse-and-black-ink diagram theme.

     Example: `GraphShape.toName (#nodeShape graphviz) = "ellipse"` *)
  val graphviz : t

  (* Gephi network-exploration theme with circular nodes and subtle edges.

     Example: `GraphShape.toName (#nodeShape gephi) = "circle"` *)
  val gephi : t

  (* Eclipse Layout Kernel technical schematic theme with rounded boxes and port squares.

     Example: `GraphShape.toName (#nodeShape elk) = "roundedBox"` *)
  val elk : t

  (* `withBase base theme` returns `theme` re-anchored onto `base`, adapting fill, stroke, and label contrast.

     Figure: Multi-theme comparison rendering identical clustered micro-graphs in `publication`, `dark`, `tikz`, and `gephi`.

         let
           val book = FontBook.default ()
           val items = [("publication", publication), ("dark", dark), ("tikz", tikz), ("gephi", gephi)]
           val pw = 186.0
           val ph = 112.0
           val gap = 10.0
           fun renderOne (idx, (nm, th : t)) =
             let
               val c = idx mod 2
               val r = idx div 2
               val x = 8.0 + Real.fromInt c * (pw + gap)
               val y = 8.0 + Real.fromInt r * (ph + gap)
               val bg = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect ({minX = x, minY = y, maxX = x + pw, maxY = y + ph}, 4.0, 4.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#background (#base th)),
                 style = {widthPt = 0.8, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (#borderColor (#base th))
               }
               val clus = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect ({minX = x + 10.0, minY = y + 22.0, maxX = x + pw - 10.0, maxY = y + ph - 10.0}, #clusterCornerRadiusPt th, #clusterCornerRadiusPt th),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#clusterFill th),
                 style = {widthPt = #clusterStrokeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = #clusterDash th, dashOffset = 0.0},
                 stroke = Draw.Solid (#clusterStroke th)
               }
               val b0 = {minX = x + 22.0, minY = y + 34.0, maxX = x + 64.0, maxY = y + 58.0}
               val b1 = {minX = x + 122.0, minY = y + 34.0, maxX = x + 164.0, maxY = y + 58.0}
               val b2 = {minX = x + 72.0, minY = y + 72.0, maxX = x + 114.0, maxY = y + 96.0}
               val nSty = {widthPt = #nodeStrokeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0}
               val eSty = {widthPt = #edgeWidthPt th, cap = DrawPath.CapRound, join = DrawPath.JoinRound, dash = #edgeDash th, dashOffset = 0.0}
               fun mkNode (b, lbl) =
                 let
                   val nd = GraphShape.render {shape = #nodeShape th, box = b, fill = SOME (Draw.Solid (#nodeFill th)), stroke = SOME (Draw.Solid (#nodeStroke th)), strokeStyle = nSty}
                   val p = FontLayout.layoutParagraph {
                     book = book, typeface = #typeface (#base th), sizePt = 8.0, maxWidthPt = NONE,
                     lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                     wrap = FontLayout.NoWrap, align = FontLayout.AlignCenter, tabularNums = true
                   } lbl
                   val cx = 0.5 * (#minX b + #maxX b - #widthPt p)
                   val cy = 0.5 * (#minY b + #maxY b - #heightPt p)
                   val tx = Draw.Paragraph {origin = Geom2d.pt (cx, cy), paragraph = p, paint = Draw.Solid (#labelColor th)}
                 in
                   Draw.Group [nd, tx]
                 end
               val e01 = Draw.Stroke {contours = [[Geom2d.SegLine (Geom2d.pt (x + 64.0, y + 46.0), Geom2d.pt (x + 122.0, y + 46.0))]], style = eSty, paint = Draw.Solid (#edgeStroke th)}
               val e02 = Draw.Stroke {contours = [[Geom2d.SegLine (Geom2d.pt (x + 43.0, y + 58.0), Geom2d.pt (x + 76.0, y + 74.0))]], style = eSty, paint = Draw.Solid (#edgeStroke th)}
               val e12 = Draw.Stroke {contours = [[Geom2d.SegLine (Geom2d.pt (x + 143.0, y + 58.0), Geom2d.pt (x + 110.0, y + 74.0))]], style = eSty, paint = Draw.Solid (#edgeStroke th)}
               val tp = FontLayout.layoutParagraph {
                 book = book, typeface = #typeface (#base th), sizePt = 8.5, maxWidthPt = NONE,
                 lineHeightFactor = 1.1, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } nm
               val titleN = Draw.Paragraph {origin = Geom2d.pt (x + 10.0, y + 5.0), paragraph = tp, paint = Draw.Solid (#foreground (#base th))}
             in
               Draw.Group [bg, clus, e01, e02, e12, mkNode (b0, "src"), mkNode (b1, "mid"), mkNode (b2, "out"), titleN]
             end
         in
           {
             widthPt = 398.0,
             heightPt = 250.0,
             background = SOME Color.white,
             root = Draw.Group (List.tabulate (List.length items, fn i => renderOne (i, List.nth (items, i))))
           }
         end

     Example: `#name (#base (withBase VizTheme.dark publication)) = "dark"` *)
  val withBase : VizTheme.t -> t -> t
end
