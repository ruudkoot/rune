(* Curated visual themes, lighting rigs, diagnostic edge/normal colors, and
   perceptual scalar colormaps for `lib/mesh/draw`. *)

(* Implements: MESH_DRAW_THEME *)
structure MeshDrawTheme :> MESH_DRAW_THEME =
struct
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

  val defaultKeyLight : Geom3d.vec3 =
    Geom3d.normalize3 (Geom3d.vec3 (0.45, 0.72, 0.55))

  val defaultFillLight : Geom3d.vec3 =
    Geom3d.normalize3 (Geom3d.vec3 (~0.55, 0.25, ~0.40))

  val blueprintViz : VizTheme.t = {
    name = "blueprint",
    background = Color.fromRgb8 (12, 42, 78),
    surface = Color.fromRgb8 (16, 52, 94),
    foreground = Color.fromRgb8 (240, 246, 255),
    mutedForeground = Color.fromRgb8 (164, 198, 232),
    borderColor = Color.fromRgb8 (96, 152, 208),
    typeface = FontBook.latinModernPair,
    titleSizePt = 12.0,
    subtitleSizePt = 10.0,
    labelSizePt = 10.0,
    smallSizePt = 8.5,
    palette = #palette VizTheme.dark,
    colormap = ColorPalette.cividis,
    divergingColormap = ColorPalette.coolwarm
  }

  val studio : t = {
    name = "studio",
    base = VizTheme.publication,
    surfaceColor = Color.fromRgb8 (208, 214, 224),
    wireColor = Color.fromRgb8 (42, 50, 62),
    wireWidthPt = 0.65,
    boundaryColor = Color.fromRgb8 (224, 72, 40),
    nonManifoldColor = Color.fromRgb8 (216, 28, 132),
    normalArrowColor = Color.fromRgb8 (24, 102, 196),
    bvhBoxColor = Color.fromRgb8 (0, 148, 136),
    sectionColor = Color.fromRgb8 (216, 136, 12),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.34,
    skyColor = Color.fromRgb8 (244, 248, 255),
    groundColor = Color.fromRgb8 (168, 174, 184)
  }

  val blueprint : t = {
    name = "blueprint",
    base = blueprintViz,
    surfaceColor = Color.fromRgb8 (22, 68, 120),
    wireColor = Color.fromRgb8 (240, 248, 255),
    wireWidthPt = 0.75,
    boundaryColor = Color.fromRgb8 (255, 178, 42),
    nonManifoldColor = Color.fromRgb8 (255, 86, 178),
    normalArrowColor = Color.fromRgb8 (112, 228, 255),
    bvhBoxColor = Color.fromRgb8 (128, 206, 250),
    sectionColor = Color.fromRgb8 (255, 224, 92),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.42,
    skyColor = Color.fromRgb8 (36, 92, 154),
    groundColor = Color.fromRgb8 (10, 32, 62)
  }

  val clay : t = {
    name = "clay",
    base = VizTheme.classic,
    surfaceColor = Color.fromRgb8 (198, 108, 82),
    wireColor = Color.fromRgb8 (64, 42, 34),
    wireWidthPt = 0.65,
    boundaryColor = Color.fromRgb8 (16, 136, 164),
    nonManifoldColor = Color.fromRgb8 (196, 24, 120),
    normalArrowColor = Color.fromRgb8 (40, 72, 152),
    bvhBoxColor = Color.fromRgb8 (72, 142, 64),
    sectionColor = Color.fromRgb8 (214, 148, 18),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.30,
    skyColor = Color.fromRgb8 (252, 244, 236),
    groundColor = Color.fromRgb8 (124, 88, 76)
  }

  val cadShaded : t = {
    name = "cadShaded",
    base = VizTheme.minimal,
    surfaceColor = Color.fromRgb8 (110, 148, 188),
    wireColor = Color.fromRgb8 (30, 40, 52),
    wireWidthPt = 0.70,
    boundaryColor = Color.fromRgb8 (220, 68, 30),
    nonManifoldColor = Color.fromRgb8 (204, 20, 128),
    normalArrowColor = Color.fromRgb8 (16, 136, 112),
    bvhBoxColor = Color.fromRgb8 (216, 120, 24),
    sectionColor = Color.fromRgb8 (198, 42, 42),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.35,
    skyColor = Color.fromRgb8 (236, 242, 250),
    groundColor = Color.fromRgb8 (146, 158, 174)
  }

  val darkInspect : t = {
    name = "darkInspect",
    base = VizTheme.dark,
    surfaceColor = Color.fromRgb8 (78, 92, 114),
    wireColor = Color.fromRgb8 (202, 212, 226),
    wireWidthPt = 0.70,
    boundaryColor = Color.fromRgb8 (255, 120, 40),
    nonManifoldColor = Color.fromRgb8 (255, 42, 172),
    normalArrowColor = Color.fromRgb8 (48, 224, 255),
    bvhBoxColor = Color.fromRgb8 (82, 224, 114),
    sectionColor = Color.fromRgb8 (255, 208, 56),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.38,
    skyColor = Color.fromRgb8 (42, 52, 68),
    groundColor = Color.fromRgb8 (18, 22, 30)
  }

  val wireframePaper : t = {
    name = "wireframePaper",
    base = VizTheme.tikz,
    surfaceColor = Color.white,
    wireColor = Color.black,
    wireWidthPt = 0.75,
    boundaryColor = Color.fromRgb8 (192, 32, 32),
    nonManifoldColor = Color.fromRgb8 (152, 24, 160),
    normalArrowColor = Color.fromRgb8 (32, 80, 160),
    bvhBoxColor = Color.fromRgb8 (96, 104, 116),
    sectionColor = Color.fromRgb8 (200, 88, 16),
    keyLightDir = defaultKeyLight,
    fillLightDir = defaultFillLight,
    ambient = 0.45,
    skyColor = Color.white,
    groundColor = Color.fromRgb8 (224, 224, 224)
  }

  fun withBase (viz : VizTheme.t) (th : t) : t =
    {
      name = #name th,
      base = viz,
      surfaceColor = #surfaceColor th,
      wireColor =
        if Color.contrastRatio (#background viz, #wireColor th) < 2.0 then #foreground viz
        else #wireColor th,
      wireWidthPt = #wireWidthPt th,
      boundaryColor = #boundaryColor th,
      nonManifoldColor = #nonManifoldColor th,
      normalArrowColor = #normalArrowColor th,
      bvhBoxColor = #bvhBoxColor th,
      sectionColor = #sectionColor th,
      keyLightDir = #keyLightDir th,
      fillLightDir = #fillLightDir th,
      ambient = #ambient th,
      skyColor = #skyColor th,
      groundColor = #groundColor th
    }
end
