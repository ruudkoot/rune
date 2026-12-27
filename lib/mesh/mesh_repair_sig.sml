(* Topological inspection, mesh repair, vertex welding, consistent winding
   orientation, Liepa minimum-dihedral hole filling, and exact Mirtich/Eberly
   polyhedral mass and inertia tensor properties.

   Area: Graphics *)
signature MESH_REPAIR =
sig
  (* ---- Types ---- *)

  (* Comprehensive topological and geometric health report produced by `inspect`. *)
  type mesh_report = {
    vertexCount : int,
    triangleCount : int,
    edgeCount : int,
    connectedComponents : int,
    boundaryEdges : int,
    boundaryLoops : int,
    nonManifoldEdges : int,
    nonManifoldVertices : int,
    degenerateTriangles : int,
    duplicateTriangles : int,
    unreferencedVertices : int,
    selfIntersections : int option,
    eulerCharacteristic : int,
    genus : int option,
    isManifold : bool,
    isWatertight : bool,
    isConsistentlyOriented : bool
  }

  (* Exact closed-form polyhedral volume, centroid, and inertia tensor properties. *)
  type mass_properties = {
    surfaceArea : real,
    signedVolume : real,
    centerOfMass : Geom3d.point3,
    inertiaOrigin : Geom3d.mat3,
    inertiaCentroid : Geom3d.mat3,
    principalMoments : real * real * real,
    principalAxes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3
  }

  (* Configuration for the one-shot `repair` pipeline. *)
  type repair_options = {
    weldTolerance : real option,
    removeDegenerates : bool,
    removeDuplicates : bool,
    removeUnreferenced : bool,
    fixWinding : bool,
    orientOutward : bool,
    fillHolesMaxEdges : int option,
    fairFilledHoles : bool
  }

  (* ---- Inspection and mass properties ---- *)

  (* `inspect {checkSelfIntersections} m` analyzes topology, boundaries, manifoldness, degeneracies, and optional BVH self-intersections. *)
  val inspect : {checkSelfIntersections : bool} -> Mesh.t -> mesh_report

  (* `surfaceArea m` returns the total non-negative surface area of all triangles in `m`. *)
  val surfaceArea : Mesh.t -> real

  (* `signedVolume m` computes the signed enclosed volume of `m` via the divergence theorem (exact for watertight meshes). *)
  val signedVolume : Mesh.t -> real

  (* `massProperties {density} m` computes exact Mirtich/Eberly surface area, signed volume, center of mass, 3x3 inertia tensors, and principal axes. *)
  val massProperties : {density : real} -> Mesh.t -> mass_properties

  (* ---- Repair operations ---- *)

  (* Default repair configuration (weld `1e~9`, remove degenerates/duplicates/unreferenced, fix winding outward, fill holes up to 64 edges). *)
  val defaultRepairOptions : repair_options

  (* `weldVertices {tolerance, preserveAttributes} m` merges coincident vertices within `tolerance` using `Geom3dSpatial`. *)
  val weldVertices : {tolerance : real, preserveAttributes : bool} -> Mesh.t -> Mesh.t

  (* `removeDegenerateFaces {areaEps} m` drops triangles with repeated vertex indices or area `<= areaEps`. *)
  val removeDegenerateFaces : {areaEps : real} -> Mesh.t -> Mesh.t

  (* `removeDuplicateFaces m` removes duplicate triangles sharing identical sorted vertex index triples. *)
  val removeDuplicateFaces : Mesh.t -> Mesh.t

  (* `removeUnreferencedVertices m` compacts `m` to retain only vertices referenced by at least one triangle. *)
  val removeUnreferencedVertices : Mesh.t -> Mesh.t

  (* `splitConnectedComponents m` decomposes `m` into face-connected component submeshes sorted by descending triangle count. *)
  val splitConnectedComponents : Mesh.t -> Mesh.t list

  (* `keepLargestComponent m` returns the face-connected component with the most triangles (or `Mesh.empty`). *)
  val keepLargestComponent : Mesh.t -> Mesh.t

  (* `fixWinding {orientOutward} m` establishes consistent face winding per connected component and flips closed components outward when `orientOutward` is true. *)
  val fixWinding : {orientOutward : bool} -> Mesh.t -> Mesh.t

  (* `fillHoles {maxHoleEdges, fair} m` triangulates open boundary loops up to `maxHoleEdges` via Liepa minimum-dihedral DP with optional fairing. *)
  val fillHoles : {maxHoleEdges : int, fair : bool} -> Mesh.t -> Mesh.t

  (* `repair opts m` executes the configured repair pipeline deterministically and returns the repaired mesh and post-repair report. *)
  val repair : repair_options -> Mesh.t -> {mesh : Mesh.t, report : mesh_report}
end
