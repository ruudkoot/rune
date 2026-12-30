(* General (possibly unbounded or empty) rational convex polyhedra
   `P = conv(V) + cone(R) + span(L) = {x in Q^d : A*x >= b, E*x = e}`
   backed by homogenized `Cone` double description and `RationalSimplex`
   Fourier-Motzkin projection.

   Area: Mathematics

   Equivalents: Magma V2.30 H156 `Polyhedron`, `PolyhedronWithInequalities`,
   `HalfspaceToPolyhedron`, `Vertices`, `Rays`, `InfinitePart`, `IsBounded`,
   `IsEmpty`, `MinkowskiSum`, `meet`, `Projection`. *)
signature POLYHEDRON =
sig
  (* ---- Types ---- *)

  (* Immutable rational convex polyhedron in `Q^d` (possibly empty or unbounded). *)
  eqtype t

  (* Closed halfspace `{x in Q^d : normal . x >= bound}`. *)
  type halfspace = Polytope.halfspace

  (* Affine hyperplane `{x in Q^d : normal . x = rhs}`. *)
  type hyperplane = Polytope.hyperplane

  (* Explicit affine hull `point + span(basis) = {x : equations hold}`. *)
  type affine_hull = {
    point : Rational.t vector,          (* One point lying in the affine hull. *)
    basis : IntInf.int vector list,     (* Primitive basis of the parallel direction subspace. *)
    equations : hyperplane list         (* Canonical defining equations of the affine hull. *)
  }

  (* ---- Construction ---- *)

  (* `empty d` returns the empty polyhedron in `Q^d`.

     Raises: `MathError.Error` with `Domain` if `d < 0`. *)
  val empty : int -> t

  (* `universe d` returns the entire ambient space `Q^d` as a polyhedron.

     Raises: `MathError.Error` with `Domain` if `d < 0`. *)
  val universe : int -> t

  (* `halfspace h` builds the single closed halfspace `{x : #normal h . x >= #bound h}`.

     Raises: `MathError.Error` with `Domain` if `#normal h` is empty with inconsistent bound.

     Equivalents: Magma V2.30 H156 `HalfspaceToPolyhedron`. *)
  val halfspace : halfspace -> t

  (* `fromVRep {ambientDim, vertices, rays, lineality}` constructs `conv(vertices) + cone(rays) + span(lineality)` in `Q^ambientDim`.

     Returns the empty polyhedron when `vertices = []`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `Polyhedron`. *)
  val fromVRep : {ambientDim : int, vertices : Rational.t vector list,
                  rays : Rational.t vector list, lineality : Rational.t vector list} -> t

  (* `fromVRepWithBudget budget args` constructs `conv(V) + cone(R) + span(L)` under explicit `budget`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromVRepWithBudget :
    PolytopeBudget.t ->
    {ambientDim : int, vertices : Rational.t vector list,
     rays : Rational.t vector list, lineality : Rational.t vector list} -> t

  (* `fromHRep {ambientDim, inequalities, equations}` constructs `{x in Q^ambientDim : a . x >= b, e . x = rhs}`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`.

     Equivalents: Magma V2.30 H156 `PolyhedronWithInequalities`. *)
  val fromHRep : {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t

  (* `fromHRepWithBudget budget args` constructs a polyhedron from halfspaces and equations under `budget`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val fromHRepWithBudget :
    PolytopeBudget.t -> {ambientDim : int, inequalities : halfspace list, equations : hyperplane list} -> t

  (* `fromPolytope p` embeds bounded polytope `p` as a polyhedron. *)
  val fromPolytope : Polytope.t -> t

  (* `fromCone c` embeds polyhedral cone `c` (with vertex at origin) as a polyhedron. *)
  val fromCone : Cone.t -> t

  (* ---- Inspection ---- *)

  (* `ambientDim p` returns the ambient space dimension `d`. *)
  val ambientDim : t -> int

  (* `dimension p` returns the affine dimension of `p` (`~1` when empty).

     Equivalents: Magma V2.30 H156 `Dimension`. *)
  val dimension : t -> int

  (* `isEmpty p` returns `true` iff `p` has no points.

     Equivalents: Magma V2.30 H156 `IsEmpty`. *)
  val isEmpty : t -> bool

  (* `isBounded p` returns `true` iff `p` is empty or has trivial recession cone (`rays = []` and `lineality = []`).

     Equivalents: Magma V2.30 H156 `IsBounded`, `IsPolytope`. *)
  val isBounded : t -> bool

  (* `isFullDimensional p` returns `true` iff `dimension p = ambientDim p`. *)
  val isFullDimensional : t -> bool

  (* `vertices p` returns minimal extreme vertices of `p` (canonicalized modulo `lineality p`).

     Equivalents: Magma V2.30 H156 `Vertices`. *)
  val vertices : t -> Rational.t vector list

  (* `rays p` returns minimal primitive extreme recession rays of `p` (modulo `lineality p`).

     Equivalents: Magma V2.30 H156 `Rays`. *)
  val rays : t -> IntInf.int vector list

  (* `lineality p` returns a canonical primitive basis of the lineality space of `p`.

     Equivalents: Magma V2.30 H156 `LinearSpace`. *)
  val lineality : t -> IntInf.int vector list

  (* `recessionCone p` returns the recession (tail) cone `cone(rays p) + span(lineality p)`.

     Equivalents: Magma V2.30 H156 `InfinitePart`. *)
  val recessionCone : t -> Cone.t

  (* `inequalities p` returns the minimal canonical facet inequalities `normal . x >= bound` of `p`.

     Equivalents: Magma V2.30 H156 `Inequalities`. *)
  val inequalities : t -> halfspace list

  (* `equations p` returns a canonical basis of affine hull equations `normal . x = rhs` of `p`.

     Equivalents: Magma V2.30 H156 `Equations`. *)
  val equations : t -> hyperplane list

  (* `affineHull p` returns `SOME hull` describing the minimal affine subspace containing `p`, or `NONE` if empty. *)
  val affineHull : t -> affine_hull option

  (* `toPolytopeOpt p` returns `SOME poly` when `p` is bounded, or `NONE` when unbounded. *)
  val toPolytopeOpt : t -> Polytope.t option

  (* ---- Membership, operations, projection, and integer points ---- *)

  (* `contains (p, x)` returns `true` iff rational point `x` lies in `p`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length x <> ambientDim p`.

     Equivalents: Magma V2.30 H156 `in`. *)
  val contains : t * Rational.t vector -> bool

  (* `intersection (p1, p2)` computes `p1 cap p2` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

     Equivalents: Magma V2.30 H156 `meet`. *)
  val intersection : t * t -> t

  (* `intersectionWithBudget budget (p1, p2)` computes `p1 cap p2` under explicit `budget`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Budget`. *)
  val intersectionWithBudget : PolytopeBudget.t -> t * t -> t

  (* `minkowskiSum (p1, p2)` computes the Minkowski sum `p1 + p2` under `PolytopeBudget.default`.

     Raises: `MathError.Error` with `DimensionMismatch` if ambient dimensions differ, or `Budget`.

     Equivalents: Magma V2.30 H156 `+`, `MinkowskiSum`. *)
  val minkowskiSum : t * t -> t

  (* `minkowskiSumWithBudget budget (p1, p2)` computes `p1 + p2` under explicit `budget`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Budget`. *)
  val minkowskiSumWithBudget : PolytopeBudget.t -> t * t -> t

  (* `projection (p, keepCoords)` computes the orthogonal coordinate projection of `p` onto 0-based coordinates `keepCoords`.

     Raises: `MathError.Error` with `Domain` if any coordinate is out of range or duplicated, or `Budget`.

     Equivalents: Magma V2.30 H156 `Projection`. *)
  val projection : t * int list -> t

  (* `projectFourierMotzkin (p, keepCoords)` projects `p` onto `keepCoords` via `RationalSimplex.project` Fourier-Motzkin elimination.

     Raises: `MathError.Error` with `Domain` if any coordinate is out of range or duplicated, or `Budget`. *)
  val projectFourierMotzkin : t * int list -> t

  (* `integerPointsBounded p` enumerates all integer points `p cap Z^d` of bounded polyhedron `p`.

     Raises: `MathError.Error` with `Domain` if `p` is unbounded, or `Budget` if count exceeds `PolytopeBudget.default`. *)
  val integerPointsBounded : t -> IntInf.int vector list

  (* `integerPointsBoundedWithBudget budget p` enumerates integer points of bounded polyhedron `p` under `budget`.

     Raises: `MathError.Error` with `Domain` if `p` is unbounded, or `Budget`. *)
  val integerPointsBoundedWithBudget : PolytopeBudget.t -> t -> IntInf.int vector list
end
