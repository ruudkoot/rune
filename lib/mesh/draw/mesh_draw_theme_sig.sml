(* Curated visual themes, lighting rigs, diagnostic edge/normal colors, and
   perceptual scalar colormaps for `lib/mesh/draw` inspection sheets and
   software PBR rendering.

   Area: Graphics

   See also: `MESH_DRAW`, `VizTheme`, `Color` *)
signature MESH_DRAW_THEME =
sig
  (* ---- Types ---- *)

  (* 3D mesh visualization and inspection theme paired with `VizTheme.t`.

     Figure (themes): Color swatches for the six curated `MeshDrawTheme` presets.

         let
           val book = FontBook.default ()
           val presets = [
             ("studio", studio),
             ("blueprint", blueprint),
             ("clay", clay),
             ("cadShaded", cadShaded),
             ("darkInspect", darkInspect),
             ("wireframePaper", wireframePaper)
           ]
           val rowH = 26.0
           val w = 360.0
           val h = 16.0 + Real.fromInt (List.length presets) * rowH
           fun drawRow (i, (label, th : t)) =
             let
               val y = 8.0 + Real.fromInt i * rowH
               val bg = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect (
                   {minX = 8.0, minY = y, maxX = w - 8.0, maxY = y + rowH - 4.0},
                   3.0, 3.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#surface (#base th)),
                 style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (#borderColor (#base th))
               }
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = #typeface (#base th), sizePt = 9.0,
                 maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } label
               val lbl = Draw.Paragraph {
                 origin = Geom2d.pt (16.0, y + 5.0),
                 paragraph = para,
                 paint = Draw.Solid (#foreground (#base th))
               }
               val cols = [
                 #surfaceColor th, #wireColor th, #boundaryColor th,
                 #nonManifoldColor th, #normalArrowColor th, #bvhBoxColor th,
                 #sectionColor th
               ]
               val sw = List.tabulate (List.length cols, fn k =>
                 let val sx = 128.0 + Real.fromInt k * 30.0
                 in
                   Draw.FillAndStroke {
                     contours = DrawPath.rect {minX = sx, minY = y + 4.0, maxX = sx + 22.0, maxY = y + rowH - 8.0},
                     rule = Draw.NonZero,
                     fill = Draw.Solid (List.nth (cols, k)),
                     style = {widthPt = 0.5, cap = DrawPath.CapButt, join = DrawPath.JoinMiter 4.0, dash = [], dashOffset = 0.0},
                     stroke = Draw.Solid (#borderColor (#base th))
                   }
                 end)
             in
               Draw.Group (bg :: lbl :: sw)
             end
         in
           {
             widthPt = w,
             heightPt = h,
             background = SOME Color.white,
             root = Draw.Group (List.tabulate (List.length presets, fn i => drawRow (i, List.nth (presets, i))))
           }
         end *)
  type t = {
    name : string,
    base : VizTheme.t,
    surfaceColor : Color.t,
    wireColor : Color.t,
    wireWidthPt : real,
    boundaryColor : Color.t,
    nonManifoldColor : Color.t,
    normalArrowColor : Color.t,
    bvhBoxColor : Color.t,
    sectionColor : Color.t,
    keyLightDir : Geom3d.vec3,
    fillLightDir : Geom3d.vec3,
    ambient : real,
    skyColor : Color.t,
    groundColor : Color.t
  }

  (* ---- Curated themes ---- *)

  (* Clean neutral studio lighting over white paper for publication figures.

     Example: `#name studio = "studio" andalso Color.luminance (#background (#base studio)) > 0.9` *)
  val studio : t

  (* Technical CAD blueprint aesthetic with crisp white lines on deep Prussian blue.

     Example: `#name blueprint = "blueprint" andalso Color.luminance (#background (#base blueprint)) < 0.1` *)
  val blueprint : t

  (* Warm terracotta clay shading emphasizing curvature and silhouette flow.

     Example: `#name clay = "clay" andalso Color.luminance (#background (#base clay)) > 0.9` *)
  val clay : t

  (* Engineering shaded-with-edges CAD theme using cool steel blue and crisp dark wireframes.

     Example: `#name cadShaded = "cadShaded" andalso #wireWidthPt cadShaded > 0.0` *)
  val cadShaded : t

  (* High-contrast dark-background diagnostic inspection theme with bright magenta/cyan highlights.

     Example: `#name darkInspect = "darkInspect" andalso Color.luminance (#background (#base darkInspect)) < 0.1` *)
  val darkInspect : t

  (* Monochrome ink-on-paper vector wireframe theme suited to LaTeX/PDF publication diagrams.

     Example: `#name wireframePaper = "wireframePaper" andalso #ambient wireframePaper > 0.0` *)
  val wireframePaper : t

  (* `withBase viz theme` returns `theme` with its underlying `VizTheme.t` replaced by `viz`.

     Example: `#name (#base (withBase VizTheme.dark studio)) = "dark"` *)
  val withBase : VizTheme.t -> t -> t
end
