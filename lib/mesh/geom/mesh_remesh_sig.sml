(* Mesh decimation (Garland-Heckbert QEM with boundary and attribute preservation),
   subdivision surfaces (Loop, Catmull-Clark, Sqrt(3), Midpoint), Botsch-Kobbelt
   isotropic remeshing, and Laplacian / Taubin / implicit / bilateral smoothing.

   Area: Graphics *)
signature MESH_REMESH =
sig
  (* ---- Types ---- *)

  (* Configuration for Garland-Heckbert Quadric Error Metric (QEM) simplification. *)
  type decimate_options = {
    targetTriangles : int option,
    maxError : real option,
    preserveBoundary : bool,
    boundaryWeight : real,
    preserveAttributes : bool,
    attributeWeight : real,
    checkFoldover : bool
  }

  (* Result of QEM simplification reporting final quadric error and collapse counts. *)
  type decimate_result = {
    mesh : Mesh.t,
    collapses : int,
    maxCollapseError : real
  }

  (* Configuration for Botsch-Kobbelt incremental isotropic surface remeshing. *)
  type isotropic_options = {
    targetEdgeLength : real,
    iterations : int,
    preserveBoundary : bool,
    featureAngleRad : real option,
    reproject : bool
  }

  (* Surface smoothing and denoising kernel. *)
  datatype smooth_mode =
      LaplacianUniform of {lambda : real, iterations : int, preserveBoundary : bool}     (* Explicit uniform umbrella smoothing. *)
    | LaplacianCotangent of {lambda : real, iterations : int, preserveBoundary : bool}   (* Explicit cotangent-weighted smoothing. *)
    | Taubin of {lambda : real, mu : real, iterations : int, preserveBoundary : bool}    (* Shrinkage-free Taubin passband filter (`mu < ~lambda`). *)
    | ImplicitMeanCurvature of {timeStep : real, iterations : int}                       (* Desbrun et al. unconditionally stable implicit flow via `lib/sparse`. *)
    | Bilateral of {sigmaC : real, sigmaS : real, iterations : int}                      (* Fleishman-Drori-Cohen-Or feature-preserving bilateral denoising. *)

  (* ---- Simplification ---- *)

  (* Default QEM simplification preset preserving boundaries and rejecting normal foldovers. *)
  val defaultDecimateOptions : decimate_options

  (* `decimate opts m` simplifies `m` via QEM edge collapses until `targetTriangles` or `maxError` is reached. *)
  val decimate : decimate_options -> Mesh.t -> decimate_result

  (* ---- Subdivision surfaces ---- *)

  (* `subdivideLoop {levels, preserveBoundary} m` applies `levels` iterations of Loop triangle subdivision. *)
  val subdivideLoop : {levels : int, preserveBoundary : bool} -> Mesh.t -> Mesh.t

  (* `subdivideCatmullClark {levels, preserveBoundary} pm` applies `levels` iterations of Catmull-Clark subdivision on general `PolyMesh.t`. *)
  val subdivideCatmullClark : {levels : int, preserveBoundary : bool} -> PolyMesh.t -> PolyMesh.t

  (* `subdivideSqrt3 {levels} m` applies `levels` iterations of Kobbelt Sqrt(3) subdivision on triangle `Mesh.t`. *)
  val subdivideSqrt3 : {levels : int} -> Mesh.t -> Mesh.t

  (* `subdivideMidpoint {levels} m` splits every triangle into 4 linear midpoint sub-triangles without vertex smoothing. *)
  val subdivideMidpoint : {levels : int} -> Mesh.t -> Mesh.t

  (* ---- Isotropic remeshing and smoothing ---- *)

  (* `remeshIsotropic opts m` executes Botsch-Kobbelt split/collapse/flip/tangential-relax/reproject remeshing. *)
  val remeshIsotropic : isotropic_options -> Mesh.t -> Mesh.t

  (* `smooth mode m` denoises or fairs vertex positions of `m` under `mode`. *)
  val smooth : smooth_mode -> Mesh.t -> Mesh.t
end
