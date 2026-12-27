(* Exact corefinement and mesh-arrangement CSG boolean operations (Zhou/Cherchi/CGAL
   style using adaptive-exact `orient3d`, `Rational.t` exact intersection points,
   2D CDT coplanar retriangulation, and generalized winding-number classification),
   watertight plane slicing/clipping, and optional SDF/voxel CSG for non-manifold soups.

   Area: Graphics *)
signature MESH_CSG =
sig
  (* ---- Types ---- *)

  (* Boolean set operation on 3D solid regions. *)
  datatype bool_op =
      Union        (* Solid union `A U B`. *)
    | Intersection (* Solid intersection `A ^ B`. *)
    | Difference   (* Solid difference `A \ B`. *)
    | Xor          (* Symmetric difference `(A \ B) U (B \ A)`. *)

  (* CSG evaluation backend. *)
  datatype csg_mode =
      ExactCorefine                                       (* Exact rational/IntInf corefinement + 2D CDT + winding-number classification (watertight, zero T-junctions). *)
    | VoxelSdf of {resolution : int, dualContour : bool}  (* Volumetric SDF fallback handling dirty, open, or non-manifold polygon soups. *)

  (* Composable N-ary CSG expression tree. *)
  datatype csg_expr =
      CsgMesh of Mesh.t                         (* Leaf solid mesh operand. *)
    | CsgTransform of Geom3d.mat4 * csg_expr    (* Affine rigid/scaled transformation of a CSG subtree. *)
    | CsgOp of bool_op * csg_expr list          (* N-ary associative boolean combination (`Difference` folds left-to-right). *)

  (* Result of exact mutual corefinement without discarding patches. *)
  type corefine_result = {
    meshA : Mesh.t,
    meshB : Mesh.t,
    intersectionPolylines : Geom3d.point3 vector list
  }

  (* Result of exact plane slicing and optional watertight half-space capping. *)
  type slice_result = {
    front : Mesh.t,
    back : Mesh.t,
    sectionContours : Geom3d.point3 vector list
  }

  (* ---- Boolean operations and corefinement ---- *)

  (* `boolean cfg (a, b)` computes exact or SDF-backed boolean operation `operation` on `(a, b)`, enforcing `limits`. *)
  val boolean : {
    operation : bool_op,
    mode : csg_mode,
    limits : MeshLimits.limits
  } -> Mesh.t * Mesh.t -> Mesh.t

  (* `union (a, b)` is `boolean {operation = Union, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val union : Mesh.t * Mesh.t -> Mesh.t

  (* `intersect (a, b)` is `boolean {operation = Intersection, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val intersect : Mesh.t * Mesh.t -> Mesh.t

  (* `difference (a, b)` is `boolean {operation = Difference, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val difference : Mesh.t * Mesh.t -> Mesh.t

  (* `xor (a, b)` is `boolean {operation = Xor, mode = ExactCorefine, limits = MeshLimits.default} (a, b)`. *)
  val xor : Mesh.t * Mesh.t -> Mesh.t

  (* `corefine limits (a, b)` mutually subdivides `a` and `b` along their exact intersection curves without discarding triangles. *)
  val corefine : MeshLimits.limits -> Mesh.t * Mesh.t -> corefine_result

  (* `evaluate {mode, limits} expr` evaluates an arbitrary N-ary `csg_expr` tree into a single watertight `Mesh.t`. *)
  val evaluate : {mode : csg_mode, limits : MeshLimits.limits} -> csg_expr -> Mesh.t

  (* ---- Watertight plane slicing and clipping ---- *)

  (* `slicePlane (plane, m)` extracts all closed and open 3D intersection polylines where `plane` cuts `m`. *)
  val slicePlane : Geom3d.plane3 * Mesh.t -> Geom3d.point3 vector list

  (* `splitByPlane {plane, cap} m` splits `m` into front (`signedPlaneDist >= 0`) and back half-spaces, capping cross-sections via earcut when `cap = true`. *)
  val splitByPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> slice_result

  (* `clipPlane {plane, cap} m` keeps only the front half-space (`signedPlaneDist >= 0`) of `m`, capping the cut when `cap = true`. *)
  val clipPlane : {plane : Geom3d.plane3, cap : bool} -> Mesh.t -> Mesh.t
end
