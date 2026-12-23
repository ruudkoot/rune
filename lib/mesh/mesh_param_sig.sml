(* UV parameterization and atlas generation: Tutte barycentric/cotangent disk
   embedding, Levy et al. Least-Squares Conformal Maps (LSCM), automatic chart
   segmentation and seam cutting, skyline rectangle atlas packing, and conformal
   and area stretch distortion diagnostics.

   Area: Graphics *)
signature MESH_PARAM =
sig
  (* ---- Types ---- *)

  (* Weighting scheme for Tutte fixed-boundary disk parameterization. *)
  datatype tutte_weight =
      TutteUniform   (* Graph-combinatorial uniform barycentric weights (guaranteed bijective on convex boundary). *)
    | TutteCotangent (* Discrete harmonic cotangent weights clamped for stability. *)

  (* One segmented topological-disk UV chart extracted by `autoSeamCut`. *)
  type uv_chart = {
    chartId : int,
    triIndices : int vector,
    mesh : Mesh.t
  }

  (* Configuration for automatic UV unwrapping and atlas packing. *)
  type unwrap_options = {
    angleThresholdRad : real,
    maxCharts : int option,
    paddingPx : int,
    resolutionPx : int,
    allowRotate90 : bool
  }

  (* UV parameterization distortion and overlap quality report. *)
  type distortion_report = {
    flippedTriangles : int,
    zeroAreaUvTriangles : int,
    meanConformalError : real,
    maxConformalError : real,
    meanAreaStretch : real,
    atlasEfficiency : real
  }

  (* ---- Parameterization and chart packing ---- *)

  (* `tutteEmbed {weight, circleBoundary} diskMesh` maps a single topological-disk `Mesh.t` into `[0, 1]^2` (`texcoords0`) via Tutte embedding. *)
  val tutteEmbed : {weight : tutte_weight, circleBoundary : bool} -> Mesh.t -> Mesh.t

  (* `lscm {pinA, pinB} diskMesh` computes a free-boundary Least-Squares Conformal Map via `lib/sparse`, auto-picking extremal pins when `NONE`. *)
  val lscm : {
    pinA : (int * Geom2d.point) option,
    pinB : (int * Geom2d.point) option
  } -> Mesh.t -> Mesh.t

  (* `autoSeamCut {angleThresholdRad, maxCharts} m` partitions `m` into disk-topology UV charts along sharp creases and cut-graphs. *)
  val autoSeamCut : {angleThresholdRad : real, maxCharts : int option} -> Mesh.t -> uv_chart vector

  (* `packAtlas {paddingPx, resolutionPx, allowRotate90} charts` packs parameterized UV charts into `[0, 1]^2` and reassembles a single `Mesh.t`. *)
  val packAtlas : {
    paddingPx : int,
    resolutionPx : int,
    allowRotate90 : bool
  } -> Mesh.t vector -> {mesh : Mesh.t, efficiency : real}

  (* `unwrap opts m` executes end-to-end automatic UV unwrapping (`autoSeamCut -> lscm -> packAtlas`). *)
  val unwrap : unwrap_options -> Mesh.t -> {
    mesh : Mesh.t,
    chartCount : int,
    distortion : distortion_report
  }

  (* `uvDistortion m` evaluates flipped UV triangles, conformal angle distortion, area stretch, and atlas occupancy of `texcoords0 m`. *)
  val uvDistortion : Mesh.t -> distortion_report
end
