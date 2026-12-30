(* Buekenhout-Tits incidence geometries, coset geometries, residues,
   truncations, Buekenhout diagrams, connectivity, and automorphism groups.

   Area: Mathematics

   Equivalents: Magma V2.30 H155 `IncidenceGeometry`, `CosetGeometry`,
   `Rank`, `Types`, `Residue`, `Truncation`, `Diagram`, `IsConnected`,
   `IsResiduallyConnected`, `IsThin`, `IsFirm`, `IsThick`,
   `IsFlagTransitive`, `AutomorphismGroup`, `CorrelationGroup`. *)
signature INCIDENCE_GEOM =
sig
  (* ---- Types ---- *)

  (* Immutable finite Buekenhout-Tits incidence geometry on 1-based elements and types. *)
  eqtype t

  (* 1-based element identifier in `1..numElements`. *)
  type element = int

  (* 1-based type identifier in `1..rank`. *)
  type elem_type = int

  (* A flag: sorted list of pairwise incident elements of distinct types. *)
  type flag = element list

  (* Automorphism or correlation group summary with right-action `Perm.t` generators on elements `1..n`. *)
  type aut_group = {
    generators : Perm.t list,  (* Generating set acting on elements `1..n`. *)
    order : IntInf.int,        (* Exact group order. *)
    orbits : int list list     (* Disjoint element orbits. *)
  }

  (* Rank-2 residue invariants `(g_{ij}, d_{ij}, d_{ji})` between two types `type1` and `type2`. *)
  type gonality_entry = {
    type1 : elem_type,        (* First type `i`. *)
    type2 : elem_type,        (* Second type `j`. *)
    gonality : int option,    (* Half the shortest cycle length in the rank-2 incidence graph (`NONE` if acyclic). *)
    diameter1 : int option,   (* Point diameter `d_{ij}` from `type1` (`NONE` if disconnected). *)
    diameter2 : int option    (* Line diameter `d_{ji}` from `type2` (`NONE` if disconnected). *)
  }

  (* Buekenhout diagram summarizing type orders and pairwise rank-2 residue gonalities and diameters. *)
  type diagram = {
    rank : int,                     (* Geometry rank `|I|`. *)
    orders : int option vector,     (* Uniform order `s_i` at each type `i` (`NONE` if non-uniform). *)
    edges : gonality_entry list     (* Pairwise rank-2 residue parameters for all `1 <= i < j <= rank`. *)
  }

  (* ---- Construction ---- *)

  (* `fromIncidence {numTypes, typeOf, incidences}` builds an incidence geometry from element types and symmetric incidence pairs.

     Raises: `MathError.Error` with `Domain` if `numTypes < 0`, any type is outside `1..numTypes`, or any element is out of range.

     Equivalents: Magma V2.30 H155 `IncidenceGeometry`. *)
  val fromIncidence : {numTypes : int, typeOf : elem_type vector, incidences : (element * element) list} -> t

  (* `fromCosets {groupGens, parabolicGens}` builds the Tits coset geometry `Gamma(G; (G_i))` from permutation generators.

     Raises: `MathError.Error` with `Domain` on mismatched permutation degrees, or `Budget` if group order exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 H155 `CosetGeometry`. *)
  val fromCosets : {groupGens : Perm.t list, parabolicGens : Perm.t list list} -> t

  (* `fromPointLineBlocks (numPts, blocks)` constructs a rank-2 point-line incidence geometry from 1-based point blocks.

     Raises: `MathError.Error` with `Domain` if `numPts < 0` or any block point lies outside `1..numPts`.

     Equivalents: Magma V2.30 H155 `IncidenceGeometry`. *)
  val fromPointLineBlocks : int * int list list -> t

  (* `residue (g, fl)` constructs the residue geometry `Gamma_fl` of all elements of cotype disjoint from `fl` incident with every element of `fl`.

     Raises: `MathError.Error` with `Domain` if `fl` is not a valid flag of `g`.

     Equivalents: Magma V2.30 H155 `Residue`. *)
  val residue : t * flag -> t

  (* `truncation (g, keepTypes)` restricts `g` to elements whose type belongs to `keepTypes`.

     Raises: `MathError.Error` with `Domain` if any type in `keepTypes` is outside `1..rank g`.

     Equivalents: Magma V2.30 H155 `Truncation`. *)
  val truncation : t * elem_type list -> t

  (* ---- Inspection and flags ---- *)

  (* `rank g` returns the number of types `|I|` of `g`.

     Equivalents: Magma V2.30 H155 `Rank`. *)
  val rank : t -> int

  (* `numElements g` returns the total number of elements of `g`.

     Equivalents: Magma V2.30 H155 `NumberOfElements`. *)
  val numElements : t -> int

  (* `typeOf (g, e)` returns the 1-based type of element `e`.

     Raises: `MathError.Error` with `Domain` if `e` is outside `1..numElements g`.

     Equivalents: Magma V2.30 H155 `Type`. *)
  val typeOf : t * element -> elem_type

  (* `elementsOfType (g, ty)` returns the sorted list of all elements of type `ty`.

     Raises: `MathError.Error` with `Domain` if `ty` is outside `1..rank g`.

     Equivalents: Magma V2.30 H155 `Elements`. *)
  val elementsOfType : t * elem_type -> element list

  (* `isIncident (g, e1, e2)` tests whether elements `e1` and `e2` are incident in `g`.

     Raises: `MathError.Error` with `Domain` if `e1` or `e2` is out of range.

     Equivalents: Magma V2.30 H155 `IsIncident`. *)
  val isIncident : t * element * element -> bool

  (* `incidenceMatrix (g, ty1, ty2)` returns the 0-1 incidence matrix between elements of `ty1` and elements of `ty2`.

     Raises: `MathError.Error` with `Domain` if `ty1` or `ty2` is out of range.

     Equivalents: Magma V2.30 H155 `IncidenceMatrix`. *)
  val incidenceMatrix : t * elem_type * elem_type -> IntMat.t

  (* `isFlag (g, elems)` tests whether `elems` consists of pairwise incident elements of distinct types.

     Equivalents: Magma V2.30 H155 `IsFlag`. *)
  val isFlag : t * element list -> bool

  (* `isChamber (g, elems)` tests whether `elems` is a maximal flag of cardinality `rank g`.

     Equivalents: Magma V2.30 H155 `IsChamber`. *)
  val isChamber : t * element list -> bool

  (* `chambers g` enumerates all chambers (flags of cardinality `rank g`) under `MathBudget.default`.

     Raises: `MathError.Error` with `Budget` if the chamber count exceeds `MathBudget.default`.

     Equivalents: Magma V2.30 H155 `Chambers`. *)
  val chambers : t -> flag list

  (* `cotype (g, fl)` returns the sorted list of types in `1..rank g` not occurring in flag `fl`.

     Raises: `MathError.Error` with `Domain` if `fl` is not a valid flag of `g`.

     Equivalents: Magma V2.30 H155 `Cotype`. *)
  val cotype : t * flag -> elem_type list

  (* ---- Buekenhout-Tits properties, diagrams, and automorphisms ---- *)

  (* `isThin g` tests whether every corank-1 flag of `g` lies in exactly two chambers.

     Equivalents: Magma V2.30 H155 `IsThin`. *)
  val isThin : t -> bool

  (* `isFirm g` tests whether every corank-1 flag of `g` lies in at least two chambers.

     Equivalents: Magma V2.30 H155 `IsFirm`. *)
  val isFirm : t -> bool

  (* `isThick g` tests whether every corank-1 flag of `g` lies in at least three chambers.

     Equivalents: Magma V2.30 H155 `IsThick`. *)
  val isThick : t -> bool

  (* `isConnected g` tests whether the incidence graph of `g` is connected.

     Equivalents: Magma V2.30 H155 `IsConnected`. *)
  val isConnected : t -> bool

  (* `isResiduallyConnected g` tests whether `g` and every residue of rank `>= 2` are connected and nonempty.

     Equivalents: Magma V2.30 H155 `IsResiduallyConnected`. *)
  val isResiduallyConnected : t -> bool

  (* `isFlagTransitive g` tests whether the type-preserving automorphism group acts transitively on chambers of `g`.

     Equivalents: Magma V2.30 H155 `IsFlagTransitive`. *)
  val isFlagTransitive : t -> bool

  (* `diagram g` computes the Buekenhout diagram of orders, gonalities, and diameters of `g`.

     Equivalents: Magma V2.30 H155 `Diagram`. *)
  val diagram : t -> diagram

  (* `automorphismGroup g` computes the type-preserving automorphism group `Aut_I(g)`.

     Equivalents: Magma V2.30 H155 `AutomorphismGroup`. *)
  val automorphismGroup : t -> aut_group

  (* `correlationGroup g` computes the full correlation group (allowing type permutations) of `g`.

     Equivalents: Magma V2.30 H155 `CorrelationGroup`. *)
  val correlationGroup : t -> aut_group

  (* `isIsomorphic (g1, g2)` returns `SOME perm` giving a type-preserving element isomorphism from `g1` to `g2`, or `NONE`.

     Equivalents: Magma V2.30 H155 `IsIsomorphic`. *)
  val isIsomorphic : t * t -> Perm.t option
end
