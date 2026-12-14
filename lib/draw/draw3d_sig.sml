(* Native 3D vector scene DAG with 6-plane frustum clipping, normal lighting,
   BSP exact vector 3D-to-2D projection, and float32 Z-buffer rasterization.

   Area: Graphics *)
signature DRAW3D =
sig
  (* ---- Types ---- *)

  (* Surface illumination and optional wireframe overlay model for 3D polygons and meshes. *)
  datatype shading =
      Unlit (* Uses flat unshaded surface color without directional lighting. *)
    | FlatDirectional (* Two-sided Lambertian directional shading from face normals. *)
    | HemisphereSmooth (* Smooth sky/ground hemisphere and directional shading using vertex normals. *)
    | ShadedWireframe of {wireColor : Color.t, wireWidthPt : real} (* Directional face shading overlaid with depth-resolved wireframe edges. *)

  (* Hidden-surface removal strategy used by `projectTo2d`. *)
  datatype hsr_mode =
      BspExactVector of {maxBspFragments : int} (* Exact 3D BSP plane-splitting HSR capped at `maxBspFragments` with painter fallback. *)
    | DepthSortPainter (* Fast back-to-front centroid NDC depth sorting. *)

  (* Algebraic 3D vector scene graph node in right-handed world coordinates. *)
  datatype node3d =
      Empty3d (* Empty 3D node producing no primitives. *)
    | Polyline3d of {
        points : Geom3d.point3 vector,
        color : Color.t,
        widthPt : real,
        dash : real list
      } (* Connected 3D space polyline with uniform color, width, and dash pattern. *)
    | ColoredPolyline3d of {
        points : (Geom3d.point3 * Color.t) vector,
        widthPt : real
      } (* Connected 3D space polyline with per-vertex colors. *)
    | Polygon3d of {
        vertices : Geom3d.point3 vector,
        fill : Color.t,
        stroke : (Color.t * real) option,
        shading : shading,
        opacity : real
      } (* Planar 3D polygon with optional edge stroke, shading mode, and opacity. *)
    | Mesh3d of {
        vertices : Geom3d.point3 vector,
        normals : Geom3d.vec3 vector option,
        colors : Color.t vector,
        triangles : (int * int * int) vector,
        shading : shading,
        opacity : real
      } (* Indexed 3D triangle mesh with optional vertex normals and per-vertex or per-face colors. *)
    | Points3d of {
        points : (Geom3d.point3 * Color.t * real) vector
      } (* 3D scatter markers as `(position, color, radiusPt)` triples. *)
    | Arrows3d of {
        arrows : {origin : Geom3d.point3, dir : Geom3d.vec3, color : Color.t} vector,
        widthPt : real,
        headSizePt : real
      } (* 3D vector field arrows with shaft width and projected arrowhead size in points. *)
    | Billboard3d of {
        anchor : Geom3d.point3,
        offsetPt : Geom2d.vec,
        node : Draw.node
      } (* Screen-aligned 2D `Draw.node` (such as text or math) anchored to a 3D world point. *)
    | Tagged3d of {id : int, role : string, child : node3d} (* Semantic picking wrapper propagated to `Draw.Tagged` by `projectTo2d`. *)
    | Group3d of node3d list (* Ordered collection of 3D child nodes. *)
    | Transform3d of Geom3d.mat4 * node3d (* Child 3D subtree transformed by column-major 4x4 matrix. *)

  (* Complete 3D scene specification with output viewport size, camera, lighting, and root node. *)
  type scene3d = {
    widthPt : real,
    heightPt : real,
    background : Color.t option,
    camera : Geom3d.camera,
    lightDir : Geom3d.vec3,
    ambient : real,
    root : node3d
  }

  (* ---- Defaults, 3D-to-2D projection, and direct Z-buffer rasterization ---- *)

  (* Default exact vector HSR mode (`BspExactVector {maxBspFragments = 200000}`).

     Example: `case defaultHsr of BspExactVector {maxBspFragments} => maxBspFragments = 200000 | DepthSortPainter => false` *)
  val defaultHsr : hsr_mode

  (* `projectTo2d hsr sc` clips `sc` against the 6 frustum planes and projects it into a 2D `Draw.scene`.

     Applies directional/hemisphere shading, resolves occlusion via `hsr`, and propagates `Tagged3d` to `Draw.Tagged`.

     Example: `let val cam = Geom3d.orbitCamera {target = Geom3d.origin3, distance = 5.0, azimuthDeg = 0.0, elevationDeg = 0.0, projection = Geom3d.Perspective {fovYRad = Math.pi / 3.0, aspect = 1.0, near = 0.5, far = 20.0}} val sc = {widthPt = 100.0, heightPt = 100.0, background = SOME Color.white, camera = cam, lightDir = Geom3d.unitZ, ambient = 0.3, root = Polygon3d {vertices = Vector.fromList [Geom3d.pt3 (~1.0, ~1.0, 0.0), Geom3d.pt3 (1.0, ~1.0, 0.0), Geom3d.pt3 (0.0, 1.0, 0.0)], fill = Color.black, stroke = NONE, shading = Unlit, opacity = 1.0}} val d = projectTo2d defaultHsr sc in Real.== (#widthPt d, 100.0) end` *)
  val projectTo2d : hsr_mode -> scene3d -> Draw.scene

  (* `rasterizeZBuffer (book, cfg) sc` renders `sc` directly into an `Image.t` using a supersampled Z-buffer.

     Performs 4D homogeneous frustum clipping, perspective-correct interpolation, depth-biased wireframes, and 2D billboard overlays.

     Raises: `DrawRaster.RasterLimitError` if `dpi` or canvas dimensions violate raster safety limits.

     Example: `let val b = FontBook.default () val cam = Geom3d.orbitCamera {target = Geom3d.origin3, distance = 5.0, azimuthDeg = 0.0, elevationDeg = 0.0, projection = Geom3d.Isometric {scale = 2.0, aspect = 1.0, near = 0.5, far = 20.0}} val sc = {widthPt = 16.0, heightPt = 16.0, background = SOME Color.white, camera = cam, lightDir = Geom3d.unitZ, ambient = 0.3, root = Empty3d} val img = rasterizeZBuffer (b, {dpi = 72.0, supersample = 1}) sc in Image.width img = 16 andalso Image.height img = 16 end` *)
  val rasterizeZBuffer : FontBook.t * {dpi : real, supersample : int} -> scene3d -> Image.t
end
