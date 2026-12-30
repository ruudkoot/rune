(* Typed Magma V2.30 finite projective and affine plane facade (`H154`:
   `PlaneProj`, `PlaneAff`), wrapping `FinitePlane`.

   Area: Mathematics

   Equivalents: Magma V2.30 Handbook Chapter H154 (`Finite Planes`). *)
signature MAGMA_PLANE =
sig
  (* ---- Construction ---- *)

  (* `FiniteProjectivePlane q` constructs `PG(2, q)` for prime power `q`.

     Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`. *)
  val FiniteProjectivePlane : int -> FinitePlane.t

  (* `FiniteAffinePlane q` constructs `AG(2, q)` for prime power `q`.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane`. *)
  val FiniteAffinePlane : int -> FinitePlane.t

  (* `ProjectivePlaneOverField f` constructs `PG(2, f)` over `FiniteField.field`.

     Equivalents: Magma V2.30 H154 `FiniteProjectivePlane`. *)
  val ProjectivePlaneOverField : FiniteField.field -> FinitePlane.t

  (* `AffinePlaneOverField f` constructs `AG(2, f)` over `FiniteField.field`.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane`. *)
  val AffinePlaneOverField : FiniteField.field -> FinitePlane.t

  (* `TranslationPlane nf` constructs the affine translation plane of right nearfield `nf`.

     Equivalents: Magma V2.30 H154 `FiniteAffinePlane` over nearfields. *)
  val TranslationPlane : NearField.t -> FinitePlane.t

  (* `HughesPlane q` constructs the non-Desarguesian Hughes plane of order `q^2`.

     Equivalents: Magma V2.30 H154 `HughesPlane`. *)
  val HughesPlane : int -> FinitePlane.t

  (* `HallPlane q` constructs the non-Desarguesian Hall plane of order `q^2`.

     Equivalents: Magma V2.30 H154 `HallPlane`. *)
  val HallPlane : int -> FinitePlane.t

  (* `ProjectiveEmbedding p` completes affine plane `p` with its line at infinity.

     Equivalents: Magma V2.30 H154 `ProjectiveEmbedding`. *)
  val ProjectiveEmbedding : FinitePlane.t -> FinitePlane.t

  (* `AffineRestriction (p, l)` deletes line `l` from projective plane `p`.

     Equivalents: Magma V2.30 H154 `AffinePlane`. *)
  val AffineRestriction : FinitePlane.t * FinitePlane.line -> FinitePlane.t

  (* `Dual p` returns the dual projective plane of `p`.

     Equivalents: Magma V2.30 H154 `Dual`. *)
  val Dual : FinitePlane.t -> FinitePlane.t

  (* ---- Incidence, configurations, and collineations ---- *)

  (* `Order p` returns the order `q` of plane `p`.

     Equivalents: Magma V2.30 H154 `Order`. *)
  val Order : FinitePlane.t -> int

  (* `NumberOfPoints p` returns the total point count of `p`.

     Equivalents: Magma V2.30 H154 `NumberOfPoints`. *)
  val NumberOfPoints : FinitePlane.t -> int

  (* `NumberOfLines p` returns the total line count of `p`.

     Equivalents: Magma V2.30 H154 `NumberOfLines`. *)
  val NumberOfLines : FinitePlane.t -> int

  (* `Support (p, l)` returns the sorted list of points incident with line `l`.

     Equivalents: Magma V2.30 H154 `Support`. *)
  val Support : FinitePlane.t * FinitePlane.line -> FinitePlane.point list

  (* `Pencil (p, pt)` returns all lines incident with point `pt`.

     Equivalents: Magma V2.30 H154 `Pencil`. *)
  val Pencil : FinitePlane.t * FinitePlane.point -> FinitePlane.line list

  (* `Line (p, pt1, pt2)` returns the unique line joining `pt1` and `pt2`.

     Equivalents: Magma V2.30 H154 `Line`. *)
  val Line : FinitePlane.t * FinitePlane.point * FinitePlane.point -> FinitePlane.line

  (* `Meet (p, l1, l2)` returns the intersection point of distinct lines `l1` and `l2`, or `NONE` if parallel.

     Equivalents: Magma V2.30 H154 `meet`. *)
  val Meet : FinitePlane.t * FinitePlane.line * FinitePlane.line -> FinitePlane.point option

  (* `IsParallel (p, l1, l2)` tests parallelism of lines `l1` and `l2` in affine plane `p`.

     Equivalents: Magma V2.30 H154 `IsParallel`. *)
  val IsParallel : FinitePlane.t * FinitePlane.line * FinitePlane.line -> bool

  (* `IncidenceMatrix p` returns the 0-1 point-line incidence matrix of `p`.

     Equivalents: Magma V2.30 H154 `IncidenceMatrix`. *)
  val IncidenceMatrix : FinitePlane.t -> IntMat.t

  (* `IsDesarguesian p` tests Desargues' theorem in plane `p`.

     Equivalents: Magma V2.30 H154 `IsDesarguesian`. *)
  val IsDesarguesian : FinitePlane.t -> bool

  (* `BaerSubplane p` finds a Baer subplane of order `sqrt(q)` in `p`, or `NONE`.

     Equivalents: Magma V2.30 H154 `BaerSubplane`. *)
  val BaerSubplane : FinitePlane.t -> FinitePlane.point list option

  (* `IsArc (p, pts)` tests whether `pts` is an arc in `p`.

     Equivalents: Magma V2.30 H154 `IsArc`. *)
  val IsArc : FinitePlane.t * FinitePlane.point list -> bool

  (* `IsOval (p, pts)` tests whether `pts` is an oval in `p`.

     Equivalents: Magma V2.30 H154 `IsOval`. *)
  val IsOval : FinitePlane.t * FinitePlane.point list -> bool

  (* `IsHyperoval (p, pts)` tests whether `pts` is a hyperoval in even-order `p`.

     Equivalents: Magma V2.30 H154 `IsHyperoval`. *)
  val IsHyperoval : FinitePlane.t * FinitePlane.point list -> bool

  (* `IsUnital (p, pts)` tests whether `pts` is a unital in square-order `p`.

     Equivalents: Magma V2.30 H154 `IsUnital`. *)
  val IsUnital : FinitePlane.t * FinitePlane.point list -> bool

  (* `CentralCollineations (p, center, axis)` lists all central collineations with `center` and `axis`.

     Equivalents: Magma V2.30 H154 `CentralCollineations`. *)
  val CentralCollineations : FinitePlane.t * FinitePlane.point * FinitePlane.line -> Perm.t list

  (* `CollineationGroup p` computes the full point collineation group of `p`.

     Equivalents: Magma V2.30 H154 `CollineationGroup`. *)
  val CollineationGroup : FinitePlane.t -> FinitePlane.aut_group

  (* `IsIsomorphic (p1, p2)` returns `(true, SOME perm)` if `p1` and `p2` are isomorphic, else `(false, NONE)`.

     Equivalents: Magma V2.30 H154 `IsIsomorphic`. *)
  val IsIsomorphic : FinitePlane.t * FinitePlane.t -> bool * Perm.t option
end
