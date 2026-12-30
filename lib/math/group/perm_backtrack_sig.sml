(* Leon partition-refinement backtrack search (`H65`) for permutation groups:
   stabilizers, centralizers, normalizers, conjugacy, and Sylow subgroups.

   Computes set and ordered-partition stabilizers and transporters, element and
   subgroup centralizers, normalizers, intersections, conjugacy, double cosets,
   and Sylow `p`-subgroups via Kantor / Butler-Cannon reduction.

   Area: Mathematics

   Equivalents: Magma V2.30 `Stabilizer`, `Centralizer`, `Centre`,
   `Normalizer`, `meet`, `IsConjugate`, `SylowSubgroup`, `DoubleCosetRepresentatives`;
   GAP 4.12.1 `Stabilizer`, `Centralizer`, `Normalizer`, `Intersection`,
   `RepresentativeAction`, `SylowSubgroup`. *)
signature PERM_BACKTRACK =
sig
  (* ---- Types ---- *)

  (* Explicit group-theory resource budget matching `GROUP_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Ordered partition of `{1, ..., n}` represented as disjoint nonempty sorted cell lists. *)
  type ordered_partition = int list list

  (* ---- Set and partition stabilizers and transporters ---- *)

  (* `setStabilizer bdg (g, pts)` computes the setwise stabilizer `{x in g : pts^x = pts}`.

     Raises: `MathError.Error` with `Domain` if any point in `pts` is out of range, or `Budget` on node overflow.

     Equivalents: Magma V2.30 `Stabilizer(G, S)`. *)
  val setStabilizer : budget -> perm_group * int list -> perm_group

  (* `partitionStabilizer bdg (g, part)` computes the ordered-partition stabilizer preserving every cell of `part`.

     Raises: `MathError.Error` with `Domain` if `part` is not a valid partition of `{1, ..., n}`. *)
  val partitionStabilizer : budget -> perm_group * ordered_partition -> perm_group

  (* `setTransporter bdg (g, s1, s2)` finds `x in g` with `s1^x = s2`, or `NONE`.

     Equivalents: Magma V2.30 `IsConjugate(G, S1, S2)`. *)
  val setTransporter : budget -> perm_group * int list * int list -> Perm.t option

  (* `partitionTransporter bdg (g, p1, p2)` finds `x in g` sending ordered partition `p1` to `p2`, or `NONE`. *)
  val partitionTransporter : budget -> perm_group * ordered_partition * ordered_partition -> Perm.t option

  (* ---- Centralizers, normalizers, intersection, conjugacy, double cosets, and Sylow ---- *)

  (* `centralizerElem bdg (g, x)` computes `C_g(x) = {y in g : y^-1 * x * y = x}`.

     Equivalents: Magma V2.30 `Centralizer(G, x)`. *)
  val centralizerElem : budget -> perm_group * Perm.t -> perm_group

  (* `centralizerSubgroup bdg (g, h)` computes `C_g(h)` for subgroup `h`.

     Equivalents: Magma V2.30 `Centralizer(G, H)`. *)
  val centralizerSubgroup : budget -> perm_group * perm_group -> perm_group

  (* `center bdg g` computes the center `Z(g) = C_g(g)`.

     Equivalents: Magma V2.30 `Centre`, `Center`. *)
  val center : budget -> perm_group -> perm_group

  (* `normalizer bdg (g, h)` computes `N_g(h) = {x in g : x^-1 * h * x = h}`.

     Equivalents: Magma V2.30 `Normalizer(G, H)`. *)
  val normalizer : budget -> perm_group * perm_group -> perm_group

  (* `intersection bdg (g, h)` computes the exact subgroup intersection `g cap h`.

     Raises: `MathError.Error` with `DimensionMismatch` if degrees differ.

     Equivalents: Magma V2.30 `G meet H`. *)
  val intersection : budget -> perm_group * perm_group -> perm_group

  (* `conjugatingElement bdg (g, x, y)` finds `c in g` satisfying `c^-1 * x * c = y`, or `NONE`.

     Equivalents: Magma V2.30 `IsConjugate(G, x, y)`. *)
  val conjugatingElement : budget -> perm_group * Perm.t * Perm.t -> Perm.t option

  (* `isConjugate bdg (g, x, y)` returns `true` iff `x` and `y` are conjugate in `g`. *)
  val isConjugate : budget -> perm_group * Perm.t * Perm.t -> bool

  (* `conjugatingSubgroup bdg (g, h1, h2)` finds `c in g` with `c^-1 * h1 * c = h2`, or `NONE`.

     Equivalents: Magma V2.30 `IsConjugate(G, H1, H2)`. *)
  val conjugatingSubgroup : budget -> perm_group * perm_group * perm_group -> Perm.t option

  (* `isConjugateSubgroup bdg (g, h1, h2)` returns `true` iff subgroups `h1` and `h2` are conjugate in `g`. *)
  val isConjugateSubgroup : budget -> perm_group * perm_group * perm_group -> bool

  (* `sylowSubgroup bdg (g, p)` computes a Sylow `p`-subgroup of `g` via Kantor / Butler-Cannon reduction.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime.

     Equivalents: Magma V2.30 `SylowSubgroup`, `Sylow`. *)
  val sylowSubgroup : budget -> perm_group * IntInf.int -> perm_group

  (* `doubleCosetReps bdg (g, h, k)` returns exact representatives of double cosets `h \ g / k`.

     Raises: `MathError.Error` with `Domain` if `h` or `k` is not a subgroup of `g`.

     Equivalents: Magma V2.30 `DoubleCosetRepresentatives`. *)
  val doubleCosetReps : budget -> perm_group * perm_group * perm_group -> Perm.t list
end
