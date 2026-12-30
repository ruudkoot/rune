(* Finite incidence structures, t-(v, k, lambda) block designs, Steiner and
   Witt designs, difference sets, derived/residual/dual constructions,
   resolutions, incidence/block graphs, and nauty automorphism groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `IncidenceStructure`, `Design`, `IsDesign`,
   `Parameters`, `IncidenceMatrix`, `Dual`, `Complement`, `Contraction`,
   `Residual`, `DifferenceSet`, `WittDesign`, `BlockGraph`, `IncidenceGraph`,
   `Resolutions`, `AutomorphismGroup`, `IsIsomorphic`. *)
signature DESIGN =
sig
  (* ---- Types ---- *)

  (* Immutable finite incidence structure on 1-based points `1..v` and blocks `1..b`. *)
  eqtype t

  (* Parameters of a `t-(v, k, lambda)` combinatorial block design. *)
  type design_params = {
    t : int,       (* Design strength `t >= 0`. *)
    v : int,       (* Number of points `v >= 0`. *)
    k : int,       (* Common block size `k`. *)
    lambda : int   (* Number of blocks containing each `t`-subset of points. *)
  }

  (* Automorphism group summary computed via `GraphIso.canonicalNauty` using right-action `Perm.t` generators. *)
  type aut_group = {
    generators : Perm.t list,  (* Strong generating set acting on points `1..v` (or points + blocks). *)
    order : IntInf.int,        (* Exact automorphism group order `|Aut(D)|`. *)
    orbits : int list list     (* Sorted disjoint orbits of the automorphism action. *)
  }

  (* ---- Construction ---- *)

  (* `fromBlocks (v, blocks)` builds an incidence structure on points `1..v` from block point-lists.

     Raises: `MathError.Error` with `Domain` if `v < 0` or any block entry lies outside `1..v`.

     Equivalents: Magma V2.30 `IncidenceStructure`, `Design`. *)
  val fromBlocks : int * int list list -> t

  (* `fromIncidenceMatrix m` builds an incidence structure from a `v`-by-`b` 0-1 point-block incidence matrix.

     Raises: `MathError.Error` with `Domain` if any entry is not `0` or `1`.

     Equivalents: Magma V2.30 `IncidenceStructure`. *)
  val fromIncidenceMatrix : IntMat.t -> t

  (* `differenceSet {modulus, blocks}` develops cyclic base blocks modulo `modulus` into an incidence structure.

     Raises: `MathError.Error` with `Domain` if `modulus <= 0`.

     Equivalents: Magma V2.30 `DifferenceSet`, `Design`. *)
  val differenceSet : {modulus : int, blocks : int list list} -> t

  (* `steinerTriple v` constructs a Steiner triple system `STS(v)` (`2-(v, 3, 1)` design) for admissible `v = 1, 3 (mod 6)`.

     Raises: `MathError.Error` with `Domain` if `v < 1` or `v mod 6` is not `1` or `3`, or `Budget` if `v` exceeds budget.

     Equivalents: Magma V2.30 `SteinerTripleSystem`. *)
  val steinerTriple : int -> t

  (* `wittDesign n` constructs the classical Witt design on `n` points (`n in {9, 10, 11, 12, 21, 22, 23, 24}`).

     Produces `S(5, 6, 12)`, `S(5, 8, 24)`, and their derived/punctured Mathieu designs.

     Raises: `MathError.Error` with `Domain` if `n` is not a supported Witt order.

     Equivalents: Magma V2.30 `WittDesign`. *)
  val wittDesign : int -> t

  (* `projectivePlane q` constructs the Desarguesian projective plane `PG(2, q)` as a `2-(q^2+q+1, q+1, 1)` design.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power, or `Budget` if `q` exceeds budget.

     Equivalents: Magma V2.30 `ProjectivePlane`. *)
  val projectivePlane : int -> t

  (* `affinePlane q` constructs the Desarguesian affine plane `AG(2, q)` as a `2-(q^2, q, 1)` design.

     Raises: `MathError.Error` with `Domain` if `q` is not a prime power, or `Budget` if `q` exceeds budget.

     Equivalents: Magma V2.30 `AffinePlane`. *)
  val affinePlane : int -> t

  (* ---- Inspection and t-design tests ---- *)

  (* `numPoints d` returns the number of points `v`.

     Equivalents: Magma V2.30 `NumberOfPoints`. *)
  val numPoints : t -> int

  (* `numBlocks d` returns the number of blocks `b`.

     Equivalents: Magma V2.30 `NumberOfBlocks`. *)
  val numBlocks : t -> int

  (* `blocks d` returns the list of blocks as sorted 1-based point lists.

     Equivalents: Magma V2.30 `Blocks`. *)
  val blocks : t -> int list list

  (* `blockSizes d` returns the list of cardinalities of all blocks of `d`.

     Equivalents: Magma V2.30 `BlockSizes`. *)
  val blockSizes : t -> int list

  (* `pointDegrees d` returns the replication numbers `r_p` for points `1..v`.

     Equivalents: Magma V2.30 `PointDegrees`. *)
  val pointDegrees : t -> int list

  (* `incidenceMatrix d` returns the `v`-by-`b` 0-1 point-block incidence matrix of `d`.

     Equivalents: Magma V2.30 `IncidenceMatrix`. *)
  val incidenceMatrix : t -> IntMat.t

  (* `isSimple d` returns `true` iff `d` has no repeated blocks.

     Equivalents: Magma V2.30 `IsSimple`. *)
  val isSimple : t -> bool

  (* `isUniform d` returns `SOME k` iff every block has size `k`, or `NONE`. *)
  val isUniform : t -> int option

  (* `isDesign (d, strength)` checks whether `d` is a `t-(v, k, lambda)` design with `t = strength`.

     Raises: `MathError.Error` with `Domain` if `strength < 0`.

     Equivalents: Magma V2.30 `IsDesign`. *)
  val isDesign : t * int -> design_params option

  (* `isBalanced d` checks whether `d` is a balanced incomplete block design (2-design).

     Equivalents: Magma V2.30 `IsBalanced`. *)
  val isBalanced : t -> design_params option

  (* `isSymmetric d` returns `true` iff `d` is a balanced 2-design with `v = b`.

     Equivalents: Magma V2.30 `IsSymmetric`. *)
  val isSymmetric : t -> bool

  (* `isSteiner (d, strength)` returns `true` iff `d` is a `strength-(v, k, 1)` Steiner system.

     Raises: `MathError.Error` with `Domain` if `strength < 1`.

     Equivalents: Magma V2.30 `IsSteiner`. *)
  val isSteiner : t * int -> bool

  (* `designParameters d` returns `SOME params` for the maximum strength `t` at which `d` is a `t`-design, or `NONE`.

     Equivalents: Magma V2.30 `Parameters`. *)
  val designParameters : t -> design_params option

  (* ---- Derived structures and associated graphs ---- *)

  (* `dual d` returns the dual incidence structure whose incidence matrix is the transpose of `incidenceMatrix d`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : t -> t

  (* `complement d` replaces each block `B` with `{1..v} \ B`.

     Equivalents: Magma V2.30 `Complement`. *)
  val complement : t -> t

  (* `derived (d, p)` constructs the derived design at point `p`: blocks containing `p`, with `p` deleted.

     Raises: `MathError.Error` with `Domain` if `p` is outside `1..v`.

     Equivalents: Magma V2.30 `Contraction`, `DerivedDesign`. *)
  val derived : t * int -> t

  (* `residual (d, p)` constructs the residual design at point `p`: blocks not containing `p`, on `{1..v} \ {p}`.

     Raises: `MathError.Error` with `Domain` if `p` is outside `1..v`.

     Equivalents: Magma V2.30 `Residual`. *)
  val residual : t * int -> t

  (* `restriction (d, pts)` restricts `d` to the induced substructure on subset `pts` of `1..v`.

     Raises: `MathError.Error` with `Domain` if any point in `pts` is outside `1..v`.

     Equivalents: Magma V2.30 `Restriction`. *)
  val restriction : t * int list -> t

  (* `blockGraph d` returns the graph whose vertices are blocks of `d` joined iff they intersect non-trivially.

     Equivalents: Magma V2.30 `BlockGraph`. *)
  val blockGraph : t -> GraphCsr.t

  (* `incidenceGraph d` returns the bipartite Levi incidence graph on `v + b` vertices (`0..v-1` points, `v..v+b-1` blocks).

     Equivalents: Magma V2.30 `IncidenceGraph`. *)
  val incidenceGraph : t -> GraphCsr.t

  (* `pointGraph d` returns the collinearity graph on `v` points joined iff some block contains both.

     Equivalents: Magma V2.30 `PointGraph`. *)
  val pointGraph : t -> GraphCsr.t

  (* ---- Resolutions, canonical form, and automorphisms ---- *)

  (* `parallelClasses d` enumerates all parallel classes (partitions of `1..v` into disjoint blocks of `d`).

     Raises: `MathError.Error` with `Budget` if search exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `ParallelClasses`. *)
  val parallelClasses : t -> int list list list

  (* `resolution d` finds one resolution partitioning all blocks of `d` into parallel classes, or `NONE`.

     Raises: `MathError.Error` with `Budget` if search exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 `HasResolution`, `Resolution`. *)
  val resolution : t -> int list list list option

  (* `isResolvable d` returns `true` iff `d` admits a resolution into parallel classes.

     Equivalents: Magma V2.30 `IsResolvable`. *)
  val isResolvable : t -> bool

  (* `automorphismGroup d` computes the point automorphism group of `d` via colored Levi graph `GraphIso.canonicalNauty`.

     Equivalents: Magma V2.30 `AutomorphismGroup`, `PointGroup`. *)
  val automorphismGroup : t -> aut_group

  (* `isIsomorphic (d1, d2)` finds a 1-based point bijection mapping `d1` onto `d2`, or `NONE` if non-isomorphic.

     Equivalents: Magma V2.30 `IsIsomorphic`. *)
  val isIsomorphic : t * t -> Perm.t option

  (* `canonicalForm d` returns `(dCanon, perm)` where `dCanon` is the canonical relabeling of `d` under `perm`. *)
  val canonicalForm : t -> t * Perm.t
end
