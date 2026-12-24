(* Native vector and analytical 3D mesh visualization bridging `lib/mesh` to
   `Draw3d`, `Draw`, `VizLegend`, and `VizFigure` for exact SVG/PDF export,
   multi-view engineering sheets, scalar-field colormaps, and `runedoc`
   visual documentation galleries.

   Area: Graphics

   See also: `MESH_DRAW_THEME`, `Draw3d`, `Draw`, `VizLegend`, `VizFigure` *)
signature MESH_DRAW =
sig
  (* ---- Types ---- *)

  (* Per-vertex or per-triangle scalar field mapped through a perceptual `ColorPalette`. *)
  datatype scalar_field =
      VertexScalar of RealVector.vector (* One scalar value per vertex (`length = Mesh.vertexCount m`). *)
    | FaceScalar of RealVector.vector   (* One scalar value per triangle (`length = Mesh.triangleCount m`). *)

  (* Surface coloring mode for `Draw3d` mesh projection. *)
  datatype color_mode =
      SolidColor of Color.t (* Uniform single surface color across all triangles. *)
    | VertexColors          (* Use per-vertex linear RGBA `Mesh.colors` channel when present. *)
    | MaterialPalette       (* Map per-triangle `Mesh.materialIds` onto the theme categorical palette. *)
    | ScalarColormap of {
        field : scalar_field,
        stops : (real * Color.t) list,
        range : (real * real) option,
        label : string option
      } (* Map `field` linearly over `range` (auto min/max when `NONE`) through `stops`. *)

  (* Optional analytical geometry overlays drawn atop a 3D mesh. *)
  type overlay_options = {
    showWireframe : bool,
    showBoundaryEdges : bool,
    showNonManifoldEdges : bool,
    showVertexNormals : real option,
    showBvhDepth : int option,
    showObb : bool
  }

  (* Panel specification for single-view 3D vector/Z-buffer mesh visualization. *)
  type view_spec = {
    widthPt : real,
    heightPt : real,
    theme : MeshDrawTheme.t,
    camera : Geom3d.camera option,
    shading : Draw3d.shading,
    colorMode : color_mode,
    overlays : overlay_options,
    hsr : Draw3d.hsr_mode,
    title : string option,
    showColorbar : bool
  }

  (* ---- Defaults and camera framing ---- *)

  (* Empty overlay configuration (all diagnostic overlays disabled).

     Example: `not (#showWireframe noOverlays) andalso not (#showObb noOverlays)` *)
  val noOverlays : overlay_options

  (* Default publication view specification (`320 x 240 pt`, `MeshDrawTheme.studio`, `HemisphereSmooth`).

     Example: `Real.== (#widthPt defaultViewSpec, 320.0) andalso Real.== (#heightPt defaultViewSpec, 240.0)` *)
  val defaultViewSpec : view_spec

  (* `autoOrbitCamera cfg bbox` frames `bbox` cleanly at `azimuthDeg`, `elevationDeg`, and `aspect` with margin factor `margin`.

     Example: `let val cam = autoOrbitCamera {azimuthDeg = 35.0, elevationDeg = 25.0, aspect = 1.0, fovYRad = SOME (Math.pi / 4.0), margin = 1.2} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}) in Geom3d.dist3 (#eye cam, #target cam) > 1.0 end` *)
  val autoOrbitCamera : {
    azimuthDeg : real,
    elevationDeg : real,
    aspect : real,
    fovYRad : real option,
    margin : real
  } -> Geom3d.bbox3 -> Geom3d.camera

  (* `fourViewCameras {aspect, margin} bbox` builds `(front, top, right, iso)` orthographic/isometric cameras framing `bbox`.

     Example: `let val cams = fourViewCameras {aspect = 1.0, margin = 1.15} (Geom3d.Box3 {minX = ~1.0, minY = ~1.0, minZ = ~1.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}) in Geom3d.dist3 (#eye (#front cams), #target (#front cams)) > 1.0 end` *)
  val fourViewCameras : {aspect : real, margin : real} -> Geom3d.bbox3 -> {
    front : Geom3d.camera,
    top : Geom3d.camera,
    right : Geom3d.camera,
    iso : Geom3d.camera
  }

  (* ---- `Draw3d` node and overlay constructors ---- *)

  (* `meshToNode3d {theme, shading, colorMode} m` converts `m` into a `Draw3d.node3d`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if a `ScalarColormap` field length mismatches vertex or triangle count.

     Example: `case meshToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional, colorMode = SolidColor Color.black} Mesh.empty of Draw3d.Empty3d => true | _ => false` *)
  val meshToNode3d : {
    theme : MeshDrawTheme.t,
    shading : Draw3d.shading,
    colorMode : color_mode
  } -> Mesh.t -> Draw3d.node3d

  (* `polyMeshToNode3d {theme, shading} pm` converts `PolyMesh.t` preserving quad/N-gon wireframe edges into `Draw3d.node3d`.

     Example: `case polyMeshToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional} PolyMesh.empty of Draw3d.Empty3d => true | _ => false` *)
  val polyMeshToNode3d : {theme : MeshDrawTheme.t, shading : Draw3d.shading} -> PolyMesh.t -> Draw3d.node3d

  (* `sceneToNode3d {theme, shading, pose} sc` converts a posed `MeshScene.scene` into a `Draw3d.node3d`.

     Example: `case sceneToNode3d {theme = MeshDrawTheme.studio, shading = Draw3d.FlatDirectional, pose = MeshScene.restPose MeshScene.empty} MeshScene.empty of Draw3d.Empty3d => true | _ => false` *)
  val sceneToNode3d : {
    theme : MeshDrawTheme.t,
    shading : Draw3d.shading,
    pose : MeshScene.pose
  } -> MeshScene.scene -> Draw3d.node3d

  (* `boundaryOverlay {color, widthPt} m` emits `Draw3d.Polyline3d` segments for all open boundary edges of `m`.

     Figure (diagnostic-overlays): Open plane mesh with boundary edge, vertex normal quiver, and OBB overlays.

         let
           val book = FontBook.default ()
           val m = MeshPrim.plane {width = 2.0, depth = 1.6, segX = 3, segZ = 2}
           val spec : view_spec = {
             widthPt = 300.0,
             heightPt = 200.0,
             theme = MeshDrawTheme.cadShaded,
             camera = NONE,
             shading = Draw3d.FlatDirectional,
             colorMode = SolidColor (#surfaceColor MeshDrawTheme.cadShaded),
             overlays = {
               showWireframe = true,
               showBoundaryEdges = true,
               showNonManifoldEdges = false,
               showVertexNormals = SOME 0.35,
               showBvhDepth = NONE,
               showObb = true
             },
             hsr = Draw3d.DepthSortPainter,
             title = SOME "Wireframe, Boundary, Normals, and OBB Overlays",
             showColorbar = false
           }
         in
           toDraw book spec m
         end

     Example: `case boundaryOverlay {color = Color.black, widthPt = 1.0} (MeshPrim.plane {width = 1.0, depth = 1.0, segX = 1, segZ = 1}) of Draw3d.Group3d xs => List.length xs = 4 | _ => false` *)
  val boundaryOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d

  (* `nonManifoldOverlay {color, widthPt} m` emits highlighted edges for all edges with `> 2` incident faces.

     Example: `case nonManifoldOverlay {color = Color.black, widthPt = 1.0} (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}) of Draw3d.Empty3d => true | _ => false` *)
  val nonManifoldOverlay : {color : Color.t, widthPt : real} -> Mesh.t -> Draw3d.node3d

  (* `normalQuivers {color, scale, stride} m` emits `Draw3d.Arrows3d` depicting unit vertex normals.

     Example: `case normalQuivers {color = Color.black, scale = 0.2, stride = 1} (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) of Draw3d.Arrows3d _ => true | _ => false` *)
  val normalQuivers : {color : Color.t, scale : real, stride : int} -> Mesh.t -> Draw3d.node3d

  (* `bvhOverlay {color, maxDepth, widthPt} bvh` emits wireframe boxes for BVH nodes up to `maxDepth`.

     Example: `let val bvh = MeshBvh.build MeshBvh.defaultMode (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in case bvhOverlay {color = Color.black, maxDepth = 2, widthPt = 0.8} bvh of Draw3d.Group3d xs => not (List.null xs) | _ => false end` *)
  val bvhOverlay : {color : Color.t, maxDepth : int, widthPt : real} -> MeshBvh.t -> Draw3d.node3d

  (* `obbOverlay {color, widthPt} obb` emits the 12 wireframe edges of a `MeshHull.obb`.

     Example: `let val m = MeshPrim.box {width = 2.0, height = 1.0, depth = 1.0} val pts = Vector.tabulate (Mesh.vertexCount m, fn i => Mesh.vertexPos (m, i)) in case MeshHull.orientedBoundingBox pts of SOME obb => (case obbOverlay {color = Color.black, widthPt = 1.0} obb of Draw3d.Group3d xs => List.length xs = 12 | _ => false) | NONE => false end` *)
  val obbOverlay : {color : Color.t, widthPt : real} -> MeshHull.obb -> Draw3d.node3d

  (* `pointCloudOverlay {color, radiusPt} pc` converts `MeshPointCloud.t` into `Draw3d.Points3d`.

     Example: `let val pc = MeshPointCloud.fromPoints (Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)]) in case pointCloudOverlay {color = Color.black, radiusPt = 2.0} pc of Draw3d.Points3d {points} => Vector.length points = 2 | _ => false end` *)
  val pointCloudOverlay : {color : Color.t, radiusPt : real} -> MeshPointCloud.t -> Draw3d.node3d

  (* ---- `Draw.scene` and `VizFigure` publication compositions ---- *)

  (* `toScene3d spec m` assembles a complete `Draw3d.scene3d` with overlays and auto-framed camera.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if a `ScalarColormap` field length mismatches vertex or triangle count.

     Example: `let val sc = toScene3d defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in Real.== (#widthPt sc, 320.0) andalso Real.== (#heightPt sc, 240.0) end` *)
  val toScene3d : view_spec -> Mesh.t -> Draw3d.scene3d

  (* `toDraw book spec m` projects `m` (plus optional colorbar and title) into a 2D vector `Draw.scene`.

     Raises: `MeshError.MeshError` with `InvalidAttribute` if a `ScalarColormap` field length mismatches vertex or triangle count.

     Figure (scalar-colormap): Geodesic-style height scalar field rendered with Viridis colormap and perceptual colorbar.

         let
           val book = FontBook.default ()
           val m = MeshPrim.icoSphere {radius = 1.0, subdivisions = 1}
           val nV = Mesh.vertexCount m
           val scalars = RealVector.tabulate (nV, fn i =>
             let val p = Mesh.vertexPos (m, i)
             in #y p end)
           val spec : view_spec = {
             widthPt = 340.0,
             heightPt = 220.0,
             theme = MeshDrawTheme.studio,
             camera = NONE,
             shading = Draw3d.HemisphereSmooth,
             colorMode = ScalarColormap {
               field = VertexScalar scalars,
               stops = ColorPalette.viridis,
               range = SOME (~1.0, 1.0),
               label = SOME "Height y"
             },
             overlays = {
               showWireframe = true,
               showBoundaryEdges = false,
               showNonManifoldEdges = false,
               showVertexNormals = NONE,
               showBvhDepth = NONE,
               showObb = false
             },
             hsr = Draw3d.DepthSortPainter,
             title = SOME "Icosphere Height Scalar Field",
             showColorbar = true
           }
         in
           toDraw book spec m
         end

     Example: `let val sc = toDraw (FontBook.default ()) defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}) in Real.== (#widthPt sc, 320.0) andalso Option.isSome (#background sc) end` *)
  val toDraw : FontBook.t -> view_spec -> Mesh.t -> Draw.scene

  (* `meshPanel spec m` wraps a single mesh view as a composable `VizFigure.panel`.

     Example: `let val fig = VizFigure.single (meshPanel defaultViewSpec (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0})) val sc = VizFigure.toDraw (FontBook.default ()) fig in Real.== (#widthPt sc, 320.0) end` *)
  val meshPanel : view_spec -> Mesh.t -> VizFigure.panel

  (* `fourViewSheet cfg m` builds a 2x2 Front/Top/Right/Isometric engineering `VizFigure.t` sheet for `m`.

     Figure (four-view): Engineering 2x2 orthographic Front/Top/Right/Isometric sheet for an extruded L-bracket.

         let
           val book = FontBook.default ()
           val ext = Vector.fromList [
             Geom2d.pt (~0.9, ~0.7), Geom2d.pt (0.9, ~0.7),
             Geom2d.pt (0.9, ~0.15), Geom2d.pt (~0.2, ~0.15),
             Geom2d.pt (~0.2, 0.8), Geom2d.pt (~0.9, 0.8)
           ]
           val m = MeshPrim.extrude2d {
             polygon = {exterior = ext, holes = Vector.fromList []},
             depth = 0.7,
             bevelSize = 0.0,
             bevelSegments = 0,
             capped = true
           }
           val fig = fourViewSheet {
             theme = MeshDrawTheme.blueprint,
             panelSizePt = (150.0, 110.0),
             shading = Draw3d.ShadedWireframe {
               wireColor = #wireColor MeshDrawTheme.blueprint,
               wireWidthPt = 0.55
             },
             colorMode = SolidColor (#surfaceColor MeshDrawTheme.blueprint),
             title = SOME "Four-View Engineering Sheet (L-Bracket)"
           } m
         in
           VizFigure.toDraw book fig
         end

     Example: `let val fig = fourViewSheet {theme = MeshDrawTheme.studio, panelSizePt = (120.0, 90.0), shading = Draw3d.FlatDirectional, colorMode = SolidColor (#surfaceColor MeshDrawTheme.studio), title = NONE} (MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}) val c = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels c) = 4 end` *)
  val fourViewSheet : {
    theme : MeshDrawTheme.t,
    panelSizePt : real * real,
    shading : Draw3d.shading,
    colorMode : color_mode,
    title : string option
  } -> Mesh.t -> VizFigure.t

  (* `comparisonSheet cfg items` builds a side-by-side labeled `VizFigure.t` comparing meshes.

     Figure (comparison): Side-by-side comparison of Platonic solids rendered in clay shading.

         let
           val book = FontBook.default ()
           val items = [
             ("Tetrahedron", MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}),
             ("Octahedron", MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0}),
             ("Icosahedron", MeshPrim.platonic {solid = MeshPrim.Icosahedron, radius = 1.0})
           ]
           val fig = comparisonSheet {
             theme = MeshDrawTheme.clay,
             panelSizePt = (115.0, 100.0),
             shading = Draw3d.ShadedWireframe {
               wireColor = #wireColor MeshDrawTheme.clay,
               wireWidthPt = 0.55
             },
             title = SOME "Platonic Solids Comparison"
           } items
         in
           VizFigure.toDraw book fig
         end

     Example: `let val fig = comparisonSheet {theme = MeshDrawTheme.studio, panelSizePt = (100.0, 80.0), shading = Draw3d.FlatDirectional, title = SOME "Comp"} [("A", MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}), ("B", MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0})] val c = VizFigure.compile (FontBook.default ()) fig in Vector.length (#panels c) = 2 end` *)
  val comparisonSheet : {
    theme : MeshDrawTheme.t,
    panelSizePt : real * real,
    shading : Draw3d.shading,
    title : string option
  } -> (string * Mesh.t) list -> VizFigure.t
end
