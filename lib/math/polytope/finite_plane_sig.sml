(* Finite projective and affine planes, non-Desarguesian planes from finite
   nearfields, arcs, ovals, unitals, Baer subplanes, and collineation groups.

   Area: Mathematics

   Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`, `FiniteAffinePlane`,
   `ProjectivePlane`, `AffinePlane`, `HughesPlane`, `HallPlane`,
   `IsDesarguesian`, `IsArc`, `IsOval`, `IsHyperoval`, `IsUnital`,
   `BaerSubplane`, `CollineationGroup`, `CentralCollineations`. *)
signature FINITE_PLANE =
sig
  (* ---- Types ---- *)

  (* Immutable finite projective or affine plane on 1-based points and lines. *)
  eqtype t

  (* Kind of finite plane. *)
  datatype plane_kind =
      Projective  (* Projective plane of order `q` (`q^2 + q + 1` points and lines). *)
    | Affine      (* Affine plane of order `q` (`q^2` points and `q^2 + q` lines). *)

  (* 1-based point index in `1..numPoints`. *)
  type point = int

  (* 1-based line index in `1..numLines`. *)
  type line = int

  (* Collineation group summary represented by right-action `Perm.t` generators on points `1..v`. *)
  type aut_group = {
    generators : Perm.t list,  (* Generating set of point collineations. *)
    order : IntInf.int,        (* Exact collineation group order. *)
    orbits : int list list     (* Disjoint point orbits under the collineation group. *)
  }

  (* ---- Construction ---- *)

  (* `projectiveOverField f` constructs the Desarguesian projective plane `PG(2, f)` over finite field `f`.

     Raises: `MathError.Error` with `Budget` if the plane size exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`. *)
  val projectiveOverField : FiniteField.field -> t

  (* `affineOverField f` constructs the Desarguesian affine plane `AG(2, f)` over finite field `f`.

     Raises: `MathError.Error` with `Budget` if the plane size exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane`. *)
  val affineOverField : FiniteField.field -> t

  (* `projective q` constructs the Desarguesian projective plane `PG(2, q)` for prime power `q`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power, or `Budget` if oversized.

     Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`. *)
  val projective : int -> t

  (* `affine q` constructs the Desarguesian affine plane `AG(2, q)` for prime power `q`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power, or `Budget` if oversized.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane`. *)
  val affine : int -> t

  (* `fromLines (k, numPts, lines)` builds and validates a finite plane of kind `k` from 1-based line point-lists.

     Raises: `MathError.Error` with `Domain` if the incidence axioms for kind `k` fail.

     Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`, `FiniteAffinePlane`. *)
  val fromLines : plane_kind * int * point list list -> t

  (* `translationPlane nf` constructs the affine translation plane coordinatized by finite right nearfield `nf`.

     Raises: `MathError.Error` with `Budget` if the plane size exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane` over nearfields. *)
  val translationPlane : NearField.t -> t

  (* `hughesPlane q` constructs the non-Desarguesian Hughes projective plane of order `q^2` for odd prime power `q >= 3`.

     Raises: `MathError.Error` with `Domain` if `q` is not an odd prime power `>= 3`, or `Budget` if oversized.

     Equivalents: Magma V2.30 H154 `HughesPlane`. *)
  val hughesPlane : int -> t

  (* `hallPlane q` constructs the non-Desarguesian Hall projective plane of order `q^2` for prime power `q >= 3`.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power `>= 3`, or `Budget` if oversized.

     Equivalents: Magma V2.30 H154 `HallPlane`. *)
  val hallPlane : int -> t

  (* `projectiveClosure p` completes an affine plane `p` by adjoining its line at infinity.

     Raises: `MathError.Error` with `Domain` if `p` is already projective.

     Equivalents: Magma V2.30 H154 `ProjectiveEmbedding`. *)
  val projectiveClosure : t -> t

  (* `affineRestriction (p, l)` deletes line `l` and all its points from projective plane `p` to form an affine plane.

     Raises: `MathError.Error` with `Domain` if `p` is not projective or `l` is out of range.

     Equivalents: Magma V2.30 H154 `AffinePlane`. *)
  val affineRestriction : t * line -> t

  (* `dual p` returns the dual projective plane obtained by swapping points and lines.

     Raises: `MathError.Error` with `Domain` if `p` is not projective.

     Equivalents: Magma V2.30 H154 `Dual`. *)
  val dual : t -> t

  (* ---- Inspection and incidence ---- *)

  (* `kind p` returns whether `p` is `Projective` or `Affine`. *)
  val kind : t -> plane_kind

  (* `order p` returns the order `q` of plane `p`.

     Equivalents: Magma V2.30 H154 `Order`. *)
  val order : t -> int

  (* `numPoints p` returns the total number of points of `p`.

     Equivalents: Magma V2.30 H154 `NumberOfPoints`. *)
  val numPoints : t -> int

  (* `numLines p` returns the total number of lines of `p`.

     Equivalents: Magma V2.30 H154 `NumberOfLines`. *)
  val numLines : t -> int

  (* `linePoints (p, l)` returns the sorted list of points incident with line `l`.

     Raises: `MathError.Error` with `Domain` if `l` is outside `1..numLines p`.

     Equivalents: Magma V2.30 H154 `Support`. *)
  val linePoints : t * line -> point list

  (* `pointLines (p, pt)` returns the sorted list of lines passing through point `pt`.

     Raises: `MathError.Error` with `Domain` if `pt` is outside `1..numPoints p`.

     Equivalents: Magma V2.30 H154 `Pencil`. *)
  val pointLines : t * point -> line list

  (* `isIncident (p, pt, l)` tests whether point `pt` lies on line `l`.

     Raises: `MathError.Error` with `Domain` if `pt` or `l` is out of range. *)
  val isIncident : t * point * line -> bool

  (* `lineThrough (p, pt1, pt2)` returns the unique line joining distinct points `pt1` and `pt2`.

     Raises: `MathError.Error` with `Domain` if `pt1 = pt2` or either point is out of range.

     Equivalents: Magma V2.30 H154 `Line`. *)
  val lineThrough : t * point * point -> line

  (* `intersectionPoint (p, l1, l2)` returns `SOME pt` if distinct lines `l1` and `l2` meet at `pt`, or `NONE` if parallel.

     Raises: `MathError.Error` with `Domain` if `l1 = l2` or either line is out of range.

     Equivalents: Magma V2.30 H154 `meet`. *)
  val intersectionPoint : t * line * line -> point option

  (* `areParallel (p, l1, l2)` tests whether lines `l1` and `l2` are equal or disjoint in affine plane `p`.

     Raises: `MathError.Error` with `Domain` if `l1` or `l2` is out of range.

     Equivalents: Magma V2.30 H154 `IsParallel`. *)
  val areParallel : t * line * line -> bool

  (* `parallelClass (p, l)` returns all lines parallel to `l` (including `l`) in affine plane `p`.

     Raises: `MathError.Error` with `Domain` if `p` is not affine or `l` is out of range.

     Equivalents: Magma V2.30 H154 `ParallelClass`. *)
  val parallelClass : t * line -> line list

  (* `incidenceMatrix p` returns the `numPoints`-by-`numLines` 0-1 point-line incidence matrix of `p`.

     Equivalents: Magma V2.30 H154 `IncidenceMatrix`. *)
  val incidenceMatrix : t -> IntMat.t

  (* `isDesarguesian p` tests whether Desargues' configuration theorem holds in `p`.

     Equivalents: Magma V2.30 H154 `IsDesarguesian`. *)
  val isDesarguesian : t -> bool

  (* ---- Subplanes, arcs, ovals, and unitals ---- *)

  (* `isSubplane (p, pts)` tests whether point subset `pts` induces a non-degenerate subplane of `p`.

     Raises: `MathError.Error` with `Domain` if any point in `pts` is out of range.

     Equivalents: Magma V2.30 H154 `Subplane`. *)
  val isSubplane : t * point list -> bool

  (* `baerSubplane p` finds a Baer subplane of order `sqrt(q)` inside projective plane `p`, or `NONE` if none exists.

     Equivalents: Magma V2.30 H154 `BaerSubplane`. *)
  val baerSubplane : t -> point list option

  (* `isArc (p, pts)` tests whether no three points of `pts` are collinear in `p`.

     Raises: `MathError.Error` with `Domain` if any point in `pts` is out of range.

     Equivalents: Magma V2.30 H154 `IsArc`. *)
  val isArc : t * point list -> bool

  (* `isOval (p, pts)` tests whether `pts` is a `(q + 1)`-arc (oval) in plane `p` of order `q`.

     Equivalents: Magma V2.30 H154 `IsOval`. *)
  val isOval : t * point list -> bool

  (* `isHyperoval (p, pts)` tests whether `pts` is a `(q + 2)`-arc (hyperoval) in even-order projective plane `p`.

     Equivalents: Magma V2.30 H154 `IsHyperoval`. *)
  val isHyperoval : t * point list -> bool

  (* `isUnital (p, pts)` tests whether `pts` is a unital of size `q * sqrt(q) + 1` in projective plane `p` of square order `q`.

     Equivalents: Magma V2.30 H154 `IsUnital`. *)
  val isUnital : t * point list -> bool

  (* ---- Collineations and isomorphism ---- *)

  (* `centralCollineations (p, center, axis)` lists all central collineations with center `center` and axis `axis`.

     Raises: `MathError.Error` with `Domain` if `p` is not projective or `center`/`axis` is out of range.

     Equivalents: Magma V2.30 H154 `CentralCollineations`. *)
  val centralCollineations : t * point * line -> Perm.t list

  (* `collineationGroup p` computes the full point collineation group of `p`.

     Equivalents: Magma V2.30 H154 `CollineationGroup`. *)
  val collineationGroup : t -> aut_group

  (* `isIsomorphic (p1, p2)` returns `SOME perm` giving a point isomorphism from `p1` to `p2`, or `NONE`.

     Equivalents: Magma V2.30 H154 `IsIsomorphic`. *)
  val isIsomorphic : t * t -> Perm.t option
end
