(* Publication color, typography, and bond-geometry themes for 2D skeletal
   depiction and 3D molecular visualization.

   Area: Science and engineering

   See also: `CHEM_DEPICT`, `CHEM_DRAW3D`, `ChemElement`, `Color`, `VizTheme` *)
signature CHEM_DRAW_THEME =
sig
  (* Visual theme controlling background, bond/atom ink, typography, bond
     metrics, canvas padding, and element-coloring policy. *)
  type t = {
    base : VizTheme.t,
    name : string,
    background : Color.t,
    foreground : Color.t,
    bondColor : Color.t,
    fontSizePt : real,
    bondWidthPt : real,
    doubleBondOffsetPt : real,
    wedgeWidthPt : real,
    paddingPt : real,
    colorByElement : bool,
    typeface : FontBook.typeface_pair
  }

  (* ACS Document 1996 publication style (crisp black-on-white geometry, 10 pt labels, 0.6 pt bonds).

     Example: `#name acs1996 = "acs1996" andalso not (#colorByElement acs1996)` *)
  val acs1996 : t

  (* Royal Society of Chemistry publication style with slightly heavier strokes and element coloring.

     Example: `#name rsc = "rsc" andalso #colorByElement rsc` *)
  val rsc : t

  (* RDKit-inspired light theme with high-contrast Jmol/CPK heteroatom colors on white.

     Example: `#name rdkitLight = "rdkitLight" andalso #colorByElement rdkitLight` *)
  val rdkitLight : t

  (* High-contrast dark-background theme for dark-mode interfaces and presentations.

     Example: `#name dark = "dark" andalso Color.luminance (#background dark) < 0.1` *)
  val dark : t

  (* Pure monochrome theme rendering all atoms and bonds in `#foreground monochrome`.

     Example: `#name monochrome = "monochrome" andalso not (#colorByElement monochrome)` *)
  val monochrome : t

  (* `elementColor theme z` returns the theme-adapted `Color.t` for atomic number `z`.

     Uses `ChemElement.cpkColor` adapted for background contrast when `#colorByElement theme` is `true`, and `#foreground theme` when `false` or for neutral carbon in 2D light/dark themes.

     Example: `Color.approxEqual 1.0e~6 (elementColor monochrome 8, #foreground monochrome) andalso not (Color.approxEqual 1.0e~3 (elementColor rdkitLight 8, elementColor rdkitLight 7))` *)
  val elementColor : t -> int -> Color.t

  (* `withBase viz theme` returns `theme` with `#base`, `#background`, `#foreground`, and `#typeface` updated from `viz`.

     Example: `Color.luminance (#background (withBase VizTheme.dark rdkitLight)) < 0.1` *)
  val withBase : VizTheme.t -> t -> t
end
