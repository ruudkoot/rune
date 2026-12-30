(* Generic right-action group operations over `RingCtx.group_ctx` (`H64`) and
   general homomorphism bridges for `AbelianGroup` (`H77`).

   Follows Rune's global Magma/GAP right-action conventions: conjugation is
   `g^-1 * x * g`, commutator is `[x, y] = x^-1 * y^-1 * x * y`, and
   homomorphism composition is diagrammatic (`MathMap.composeHom`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H64` (`Groups`), `H77` (`Abelian Groups`),
   `Conjugate`, `Commutator`, `Order`, `DirectProduct`, `SemidirectProduct`,
   `PrimaryAbelianInvariants`, `SylowSubgroup`. *)
signature GROUP_OPS =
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

  (* Generating set witness for a subgroup of a generic `RingCtx.group_ctx`. *)
  type 'g subgroup_witness = {
    gens : 'g list,
    orderOpt : IntInf.int option
  }

  (* ---- Right-action generic group arithmetic (`H64`) ---- *)

  (* `conjugate ctx (x, g)` computes `g^-1 * x * g` in `ctx`.

     Equivalents: Magma V2.30 `x^g`. *)
  val conjugate : 'g RingCtx.group_ctx -> 'g * 'g -> 'g

  (* `commutator ctx (x, y)` computes `[x, y] = x^-1 * y^-1 * x * y` in `ctx`.

     Equivalents: Magma V2.30 `(x, y)`. *)
  val commutator : 'g RingCtx.group_ctx -> 'g * 'g -> 'g

  (* `commutatorList ctx xs` computes the left-normed commutator `[...[[x_1, x_2], x_3]..., x_k]`.

     Raises: `MathError.Error` with `Domain` if `xs` has fewer than two elements. *)
  val commutatorList : 'g RingCtx.group_ctx -> 'g list -> 'g

  (* `prod ctx xs` multiplies elements of `xs` left-to-right, returning `#identity ctx` for `[]`. *)
  val prod : 'g RingCtx.group_ctx -> 'g list -> 'g

  (* `evalWord ctx (gens, word)` evaluates signed 1-based generator word `word` over `gens`.

     Positive entry `i` uses `gens[i - 1]` and negative entry `~i` uses its inverse.

     Raises: `MathError.Error` with `Domain` if any entry is `0` or out of bounds. *)
  val evalWord : 'g RingCtx.group_ctx -> 'g vector * int vector -> 'g

  (* `elemOrder bdg ctx x` finds the exact finite order of `x` up to `bdg`, or `NONE` if exceeded. *)
  val elemOrder : budget -> 'g RingCtx.group_ctx -> 'g -> IntInf.int option

  (* `elemOrderWithMultiple ctx (x, mult)` computes the exact order of `x` given positive multiple `mult`.

     Raises: `MathError.Error` with `Domain` if `mult <= 0` or `x^mult <> 1`. *)
  val elemOrderWithMultiple : 'g RingCtx.group_ctx -> 'g * IntInf.int -> IntInf.int

  (* `elemOrderFactored ctx (x, factors)` computes the exact order of `x` given factored multiple `factors`.

     Raises: `MathError.Error` with `Domain` if `x^(prod p^e) <> 1`. *)
  val elemOrderFactored : 'g RingCtx.group_ctx -> 'g * (IntInf.int * int) list -> IntInf.int

  (* `closure bdg ctx gens` enumerates `<gens>` in `ctx`, stopping cleanly if `bdg` is exceeded. *)
  val closure : budget -> 'g RingCtx.group_ctx -> 'g list -> ('g list, 'g list) MathError.decision

  (* `orbit bdg (act, cmp) (gens, pt)` computes the right-action orbit of `pt` under `gens`. *)
  val orbit : budget -> (('pt * 'g -> 'pt) * ('pt * 'pt -> order)) -> 'g list * 'pt -> ('pt list, 'pt list) MathError.decision

  (* `isHomomorphism (src, dst) (h, sample)` verifies `h (x * y) = h x * h y` on all pairs from `sample`. *)
  val isHomomorphism : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -> ('a, 'b) MathMap.hom * 'a list -> bool

  (* `verifyGroupAxioms (ctx, sample)` checks identity, inverse, and associativity laws on `sample`. *)
  val verifyGroupAxioms : 'g RingCtx.group_ctx * 'g list -> bool

  (* `directProductCtx (c1, c2)` constructs the `RingCtx.group_ctx` for `G_1 x G_2`.

     Equivalents: Magma V2.30 `DirectProduct`. *)
  val directProductCtx : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -> ('a * 'b) RingCtx.group_ctx

  (* `semidirectProductCtx (nCtx, hCtx, act)` builds `N :| H` with right action `act (n, h) = n^h`.

     Multiplication satisfies `(n_1, h_1) * (n_2, h_2) = (n_1 * act (n_2, h_1^-1), h_1 * h_2)` or
     equivalently right-action conjugation `(1, h)^-1 * (n, 1) * (1, h) = (act (n, h), 1)`.

     Equivalents: Magma V2.30 `SemidirectProduct`. *)
  val semidirectProductCtx : 'n RingCtx.group_ctx * 'h RingCtx.group_ctx * ('n * 'h -> 'n) -> ('n * 'h) RingCtx.group_ctx

  (* ---- Abelian group bridges (`H77`) ---- *)

  (* `abelianToGroupCtx g` exposes `g` as a `RingCtx.group_ctx`. *)
  val abelianToGroupCtx : AbelianGroup.t -> AbelianGroup.elt RingCtx.group_ctx

  (* `abelianHomToGroup (src, dst, genImages)` builds a homomorphism from `src` into arbitrary `dst`.

     Validates that images commute pairwise and satisfy all torsion invariants of `src`.

     Raises: `MathError.Error` with `Domain` if `genImages` fails length, commutativity, or torsion checks. *)
  val abelianHomToGroup : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -> (AbelianGroup.elt, 'g) MathMap.hom

  (* `groupHomToAbelian (src, dst, applyFn, sampleGens)` wraps `applyFn` as a validated `MathMap.hom`.

     Raises: `MathError.Error` with `Domain` if `applyFn` fails homomorphism checks on `sampleGens`. *)
  val groupHomToAbelian : 'g RingCtx.group_ctx * AbelianGroup.t * ('g -> AbelianGroup.elt) * 'g list -> ('g, AbelianGroup.elt) MathMap.hom

  (* `abelianIsIsomorphic (g1, g2)` returns `SOME iso` iff `g1` and `g2` have identical rank and invariants.

     Equivalents: Magma V2.30 `IsIsomorphic` on `GrpAb`. *)
  val abelianIsIsomorphic : AbelianGroup.t * AbelianGroup.t -> (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option

  (* `abelianPrimaryDecomposition g` decomposes finite `g` into its `p`-primary Sylow summands.

     Raises: `MathError.Error` with `Domain` if `g` is infinite.

     Equivalents: Magma V2.30 `PrimaryAbelianBasis`, `SylowSubgroup`. *)
  val abelianPrimaryDecomposition : AbelianGroup.t -> (IntInf.int * AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom) list

  (* `abelianSylowSubgroup (g, p)` returns the `p`-Sylow subgroup of finite `g` with its inclusion map.

     Raises: `MathError.Error` with `NotPrime` if `p` is not prime or `Domain` if `g` is infinite.

     Equivalents: Magma V2.30 `SylowSubgroup` on `GrpAb`. *)
  val abelianSylowSubgroup : AbelianGroup.t * IntInf.int -> {sub : AbelianGroup.t, inclusion : (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom}

  (* `abelianExponent g` returns `SOME exp` for finite `g`, or `NONE` if `g` has positive free rank.

     Equivalents: Magma V2.30 `Exponent` on `GrpAb`. *)
  val abelianExponent : AbelianGroup.t -> IntInf.int option

  (* `abelianGenerators g` returns the canonical free and torsion generators of `g`.

     Equivalents: Magma V2.30 `Generators` on `GrpAb`. *)
  val abelianGenerators : AbelianGroup.t -> AbelianGroup.elt list
end
