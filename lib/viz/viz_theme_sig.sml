(* Shared base visual themes controlling typography, surface/foreground
   colors, colorblind-safe categorical palettes, and perceptual colormaps.

   Area: Graphics *)
signature VIZ_THEME =
sig
  (* ---- Types ---- *)

  (* Shared base visual theme record specifying colors, typography, and palettes.

     Figure: Color swatches and sample typography across all seven curated `VizTheme` presets.

         let
           val book = FontBook.default ()
           val presets = [publication, classic, minimal, ggplotGray, dark, tufte, tikz]
           val rowH = 30.0
           val w = 380.0
           val h = 16.0 + Real.fromInt (List.length presets) * rowH
           fun drawRow (i, th : t) =
             let
               val y = 8.0 + Real.fromInt i * rowH
               val bg = Draw.FillAndStroke {
                 contours = DrawPath.roundedRect ({minX = 8.0, minY = y, maxX = w - 8.0, maxY = y + rowH - 4.0}, 3.0, 3.0),
                 rule = Draw.NonZero,
                 fill = Draw.Solid (#surface th),
                 style = {widthPt = 0.7, cap = DrawPath.CapButt, join = DrawPath.JoinRound, dash = [], dashOffset = 0.0},
                 stroke = Draw.Solid (#borderColor th)
               }
               val para = FontLayout.layoutParagraph {
                 book = book, typeface = #typeface th, sizePt = 9.5,
                 maxWidthPt = NONE, lineHeightFactor = 1.15, baseDir = FontBidi.DirLtr,
                 wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
               } (#name th)
               val lbl = Draw.Paragraph {
                 origin = Geom2d.pt (16.0, y + 6.0),
                 paragraph = para,
                 paint = Draw.Solid (#foreground th)
               }
               val nSw = Int.min (8, Vector.length (#palette th))
               val sw = List.tabulate (nSw, fn k =>
                 let val sx = 120.0 + Real.fromInt k * 28.0
                 in
                   Draw.Fill {
                     contours = DrawPath.rect {minX = sx, minY = y + 5.0, maxX = sx + 22.0, maxY = y + rowH - 9.0},
                     rule = Draw.NonZero,
                     paint = Draw.Solid (Vector.sub (#palette th, k))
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
    background : Color.t,
    surface : Color.t,
    foreground : Color.t,
    mutedForeground : Color.t,
    borderColor : Color.t,
    typeface : FontBook.typeface_pair,
    titleSizePt : real,
    subtitleSizePt : real,
    labelSizePt : real,
    smallSizePt : real,
    palette : Color.t vector,
    colormap : (real * Color.t) list,
    divergingColormap : (real * Color.t) list
  }

  (* ---- Curated themes ---- *)

  (* Clean journal-ready theme using `FontBook.latinModernPair`, Okabe-Ito palette, and Viridis colormap.

     Example: `#name publication = "publication" andalso Color.contrastRatio (#surface publication, #foreground publication) >= 7.0` *)
  val publication : t

  (* Traditional high-contrast black-on-white theme with Okabe-Ito palette and Viridis colormap.

     Example: `#name classic = "classic" andalso Color.contrastRatio (#surface classic, #foreground classic) >= 7.0` *)
  val classic : t

  (* Low-clutter light theme with subtle borders, Tableau-10 palette, and Cividis colormap.

     Example: `#name minimal = "minimal" andalso Vector.length (#palette minimal) = 10` *)
  val minimal : t

  (* Grammar-of-Graphics gray panel surface theme with Okabe-Ito palette and Viridis colormap.

     Example: `#name ggplotGray = "ggplotGray" andalso Color.luminance (#surface ggplotGray) < Color.luminance (#background ggplotGray)` *)
  val ggplotGray : t

  (* High-contrast dark-background theme with bright colorblind-safe palette and Plasma colormap.

     Example: `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1` *)
  val dark : t

  (* Edward Tufte high data-ink ratio theme with crisp dark ink and Magma colormap.

     Example: `#name tufte = "tufte" andalso Color.contrastRatio (#surface tufte, #foreground tufte) >= 7.0` *)
  val tufte : t

  (* LaTeX/PGF-inspired crisp monochrome-framed theme using `FontBook.latinModernPair` and Viridis colormap.

     Example: `#name tikz = "tikz" andalso #mathFamily (#typeface tikz) = "Latin Modern Math"` *)
  val tikz : t
end
