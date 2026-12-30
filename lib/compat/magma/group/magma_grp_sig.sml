(* Magma V2.30 compatibility facades for generic, abelian, SLP, and black-box
   groups (`H64`, `H71`, `H77`, `H85`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H64` (`Groups`), `H71` (`Black-Box Groups`),
   `H77` (`Abelian Groups`), `H85` (`Groups of Straight-Line Programs`). *)

(* Magma V2.30 generic group operations (`H64`) over `RingCtx.group_ctx`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H64` (`Groups`), `Conjugate`, `Commutator`,
   `Order`, `DirectProduct`, `SemidirectProduct`. *)
signature MAGMA_GRP =
sig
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

  (* Default group-theory resource budget. *)
  val DefaultBudget : budget

  (* `Conjugate ctx (x, g)` computes `g^-1 * x * g` in `ctx`. *)
  val Conjugate : 'g RingCtx.group_ctx -> 'g * 'g -> 'g

  (* `Commutator ctx (x, y)` computes `x^-1 * y^-1 * x * y` in `ctx`. *)
  val Commutator : 'g RingCtx.group_ctx -> 'g * 'g -> 'g

  (* `ElementOrder bdg ctx x` returns the exact order of `x` within `bdg`, or `NONE` if exceeded. *)
  val ElementOrder : budget -> 'g RingCtx.group_ctx -> 'g -> IntInf.int option

  (* `Orbit bdg (act, cmp) (gens, pt)` computes the right-action orbit of `pt` under `gens`. *)
  val Orbit : budget -> (('pt * 'g -> 'pt) * ('pt * 'pt -> order)) -> 'g list * 'pt -> ('pt list, 'pt list) MathError.decision

  (* `DirectProduct (c1, c2)` constructs the direct product `RingCtx.group_ctx`. *)
  val DirectProduct : 'a RingCtx.group_ctx * 'b RingCtx.group_ctx -> ('a * 'b) RingCtx.group_ctx

  (* `SemidirectProduct (nCtx, hCtx, act)` builds the semidirect product `N :| H` context. *)
  val SemidirectProduct : 'n RingCtx.group_ctx * 'h RingCtx.group_ctx * ('n * 'h -> 'n) -> ('n * 'h) RingCtx.group_ctx
end

(* Magma V2.30 typed abelian group compatibility facade (`H77`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H77` (`Abelian Groups`), `AbelianGroup`,
   `FreeAbelianGroup`, `Invariants`, `PrimaryAbelianInvariants`,
   `TorsionSubgroup`, `SylowSubgroup`, `Subgroups`, `IsIsomorphic`. *)
signature MAGMA_GRP_AB =
sig
  (* `AbelianGroup invs` constructs the finite abelian group with cyclic invariants `invs`.

     Raises: `MathError.Error` with `Domain` if any entry in `invs` is `<= 0`. *)
  val AbelianGroup : IntInf.int list -> AbelianGroup.t

  (* `FreeAbelianGroup r` constructs the free abelian group `Z^r`.

     Raises: `MathError.Error` with `Domain` if `r < 0`. *)
  val FreeAbelianGroup : int -> AbelianGroup.t

  (* `Invariants g` returns ascending torsion invariant factors `[d_1, ..., d_k]` (`d_1 | ... | d_k`). *)
  val Invariants : AbelianGroup.t -> IntInf.int list

  (* `PrimaryAbelianInvariants g` returns sorted prime-power elementary divisors of `g`. *)
  val PrimaryAbelianInvariants : AbelianGroup.t -> IntInf.int list

  (* `TorsionFreeRank g` returns the free rank of `g`. *)
  val TorsionFreeRank : AbelianGroup.t -> int

  (* `Order g` returns `|g|` for finite `g`.

     Raises: `MathError.Error` with `Domain` if `g` is infinite. *)
  val Order : AbelianGroup.t -> IntInf.int

  (* `Exponent g` returns `SOME exp` for finite `g`, or `NONE` if infinite. *)
  val Exponent : AbelianGroup.t -> IntInf.int option

  (* `TorsionSubgroup g` returns the finite torsion subgroup of `g`. *)
  val TorsionSubgroup : AbelianGroup.t -> AbelianGroup.t

  (* `SylowSubgroup (g, p)` returns the `p`-Sylow subgroup of finite `g` with its inclusion map.

     Raises: `MathError.Error` with `NotPrime` or `Domain`. *)
  val SylowSubgroup : AbelianGroup.t * IntInf.int -> AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom

  (* `Subgroups opts g` enumerates finite-index subgroups of finite `g`.

     Raises: `MathError.Error` with `Domain` if `g` is infinite. *)
  val Subgroups : {IndexLimit : IntInf.int option, ExactIndex : bool} -> AbelianGroup.t -> AbelianGroup.subgroup list

  (* `DirectSum (g1, g2)` returns `g1 (+) g2`. *)
  val DirectSum : AbelianGroup.t * AbelianGroup.t -> AbelianGroup.t

  (* `Generators g` returns the canonical generating list of `g`. *)
  val Generators : AbelianGroup.t -> AbelianGroup.elt list

  (* `Hom (src, dst, images)` builds a validated homomorphism `src -> dst` on canonical generators.

     Raises: `MathError.Error` with `Domain` if torsion or commutativity relations fail. *)
  val Hom : AbelianGroup.t * 'g RingCtx.group_ctx * 'g list -> (AbelianGroup.elt, 'g) MathMap.hom

  (* `IsIsomorphic (g1, g2)` returns `(true, SOME iso)` if isomorphic, else `(false, NONE)`. *)
  val IsIsomorphic : AbelianGroup.t * AbelianGroup.t -> bool * (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option
end

(* Magma V2.30 typed straight-line program group facade (`H85`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H85` (`Groups of Straight-Line Programs`),
   `SLPGroup`, `Evaluate`, `Length`, `Ngens`. *)
signature MAGMA_GRP_SLP =
sig
  (* SLP parent group (`SLP_GROUP.group`, refined via `where type`). *)
  type grp

  (* Straight-line program element (`SLP_GROUP.slp`, refined via `where type`). *)
  type elt

  (* `SLPGroup n` creates an SLP parent group on `n` generators.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val SLPGroup : int -> grp

  (* `Ngens g` returns the number of generators of `g`. *)
  val Ngens : grp -> int

  (* `Generators g` returns the generator SLPs of `g`. *)
  val Generators : grp -> elt list

  (* `Id g` returns the identity SLP of `g`. *)
  val Id : grp -> elt

  (* `Length p` returns the DAG instruction length of `p`. *)
  val Length : elt -> int

  (* `Mul (a, b)` forms the SLP product `a * b`. *)
  val Mul : elt * elt -> elt

  (* `Inv a` forms the SLP inverse `a^-1`. *)
  val Inv : elt -> elt

  (* `Pow (a, k)` forms the SLP power `a^k`. *)
  val Pow : elt * IntInf.int -> elt

  (* `Compress p` compresses DAG `p` by eliminating dead and duplicate nodes. *)
  val Compress : elt -> elt

  (* `Evaluate ctx (p, imgs)` evaluates `p` at generator images `imgs` in `ctx`. *)
  val Evaluate : 'g RingCtx.group_ctx -> elt * 'g vector -> 'g

  (* `EvaluateMany ctx (ps, imgs)` evaluates a vector of SLPs at shared images `imgs`. *)
  val EvaluateMany : 'g RingCtx.group_ctx -> elt vector * 'g vector -> 'g vector
end

(* Magma V2.30 typed black-box group and Product Replacement facade (`H71`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H71` (`Black-Box Groups`), `RandomProcess`,
   `RandomProcessWithWords`, `Random`, `IsAbelian`, `NormalClosure`. *)
signature MAGMA_GRP_BB =
sig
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

  (* Black-box group (`BLACK_BOX_GROUP.t`, refined via `where type`). *)
  type 'g grp

  (* Product Replacement process (`BLACK_BOX_GROUP.random_process`, refined via `where type`). *)
  type 'g proc

  (* Straight-line program witness (`SLP_GROUP.slp`, refined via `where type`). *)
  type slp

  (* `BlackBoxGroup (ctx, gens)` creates a black-box group over `ctx`. *)
  val BlackBoxGroup : 'g RingCtx.group_ctx * 'g list -> 'g grp

  (* `Generators g` returns the defining generators of `g`. *)
  val Generators : 'g grp -> 'g list

  (* `IsAbelian g` returns `true` iff all generators commute. *)
  val IsAbelian : 'g grp -> bool

  (* `RandomProcess opts (g, rng)` initializes an immutable Product Replacement process. *)
  val RandomProcess : {Slots : int, Scramble : int} -> 'g grp * Random.gen -> 'g proc * Random.gen

  (* `RandomProcessWithWords opts (g, rng)` initializes a Product Replacement process with SLP tracking. *)
  val RandomProcessWithWords : {Slots : int, Scramble : int} -> 'g grp * Random.gen -> 'g proc * Random.gen

  (* `Random (p, rng)` returns `(elem, p', rng')` from Product Replacement process `p`. *)
  val Random : 'g proc * Random.gen -> 'g * 'g proc * Random.gen

  (* `RandomWithWord (p, rng)` returns `(elem, slp, p', rng')` from a word-tracking process `p`.

     Raises: `MathError.Error` with `Domain` if `p` does not track SLPs. *)
  val RandomWithWord : 'g proc * Random.gen -> 'g * slp * 'g proc * Random.gen

  (* `NormalClosure bdg (g, subGens, trials, rng)` samples normal-closure generators in `g`. *)
  val NormalClosure : budget -> 'g grp * 'g list * int * Random.gen -> 'g list * Random.gen
end
