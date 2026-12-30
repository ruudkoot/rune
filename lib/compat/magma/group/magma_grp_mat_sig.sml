(* Magma V2.30 typed matrix group compatibility facades across general rings
   (`H66`), finite fields (`H67`), infinite fields (`H68`), and `Q`/`Z` (`H69`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H66`, `H67`, `H68`, `H69`. *)

(* Magma V2.30 matrix groups over general rings (`H66`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H66` (`Matrix Groups over General Rings`),
   `MatrixGroup`, `GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`, `GU`, `SU`. *)
signature MAGMA_GRP_MAT =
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

  (* General matrix group handle (`MAT_GROUP.t`, refined via `where type`). *)
  type 'a grp

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* `MatrixGroup (ctx, d, gens)` constructs a degree-`d` matrix group over `ctx`. *)
  val MatrixGroup : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -> 'a grp

  (* `GL (ctx, d)` constructs `GL(d, q)` over `ctx`. *)
  val GL : 'a RingCtx.finite_field_ctx * int -> 'a grp

  (* `SL (ctx, d)` constructs `SL(d, q)` over `ctx`. *)
  val SL : 'a RingCtx.finite_field_ctx * int -> 'a grp

  (* `Sp (ctx, d)` constructs `Sp(d, q)` for even `d >= 2`. *)
  val Sp : 'a RingCtx.finite_field_ctx * int -> 'a grp

  (* `GO (ctx, d, sign)` constructs `GO(d, q)` (`sign in {0, 1, ~1}`). *)
  val GO : 'a RingCtx.finite_field_ctx * int * int -> 'a grp

  (* `SO (ctx, d, sign)` constructs `SO(d, q)`. *)
  val SO : 'a RingCtx.finite_field_ctx * int * int -> 'a grp

  (* `Omega (ctx, d, sign)` constructs `Omega(d, q)`. *)
  val Omega : 'a RingCtx.finite_field_ctx * int * int -> 'a grp

  (* `GU (ctx, d)` constructs `GU(d, q)` over `F_{q^2}`. *)
  val GU : 'a RingCtx.finite_field_ctx * int -> 'a grp

  (* `SU (ctx, d)` constructs `SU(d, q)` over `F_{q^2}`. *)
  val SU : 'a RingCtx.finite_field_ctx * int -> 'a grp

  (* `Degree g` returns matrix dimension `d`. *)
  val Degree : 'a grp -> int

  (* `Generators g` returns the generating matrices of `g`. *)
  val Generators : 'a grp -> 'a MatCtx.mat list

  (* `DirectProduct (g1, g2)` builds the block-diagonal direct product. *)
  val DirectProduct : 'a grp * 'a grp -> 'a grp

  (* `TensorProduct (g1, g2)` builds the Kronecker tensor product group. *)
  val TensorProduct : 'a grp * 'a grp -> 'a grp

  (* `PermutationGroup bdg g` constructs a faithful permutation rep for small finite `g`. *)
  val PermutationGroup : budget -> 'a grp -> (perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom, int) MathError.decision
end

(* Magma V2.30 matrix groups over finite fields and `LMG*` (`H67`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
   `CompositionTree`, `LMGOrder`, `LMGMembership`, `LMGSylow`, `LMGRadical`,
   `LMGCentre`, `LMGChiefFactors`, `LMGCompositionFactors`, `IsIrreducible`,
   `IsAbsolutelyIrreducible`. *)
signature MAGMA_GRP_MAT_FF =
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

  (* Finite-field matrix group handle (`MAT_GROUP_FF.t`, refined via `where type`). *)
  type 'a grp

  (* Composition tree node (`COMP_TREE.node`, refined via `where type`). *)
  type 'a tree

  (* Straight-line program handle (`SLP_GROUP.slp`, refined via `where type`). *)
  type slp

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_grp

  (* `MatrixGroupFF bdg ctx mode (d, gens, rng)` builds an enriched finite-field matrix group with composition tree. *)
  val MatrixGroupFF :
      budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
      -> int * 'a MatCtx.mat list * Random.gen
      -> 'a grp * Random.gen

  (* `CompositionTree g` returns the immutable composition tree of `g`. *)
  val CompositionTree : 'a grp -> 'a tree

  (* `LMGOrder g` returns the exact order `|g|`. *)
  val LMGOrder : 'a grp -> IntInf.int

  (* `LMGMembership (g, m)` decides whether `m` belongs to `g`. *)
  val LMGMembership : 'a grp * 'a MatCtx.mat -> bool

  (* `CompositionTreeElementToWord (g, m)` returns `(true, SOME slp)` iff `m in g`. *)
  val CompositionTreeElementToWord : 'a grp * 'a MatCtx.mat -> bool * slp option

  (* `LMGSylow bdg (g, p, rng)` computes a Sylow `p`-subgroup of `g`. *)
  val LMGSylow : budget -> 'a grp * IntInf.int * Random.gen -> 'a grp * Random.gen

  (* `LMGRadical bdg (g, rng)` computes the solvable radical of `g`. *)
  val LMGRadical : budget -> 'a grp * Random.gen -> 'a grp * Random.gen

  (* `LMGCentre bdg (g, rng)` computes the center of `g`. *)
  val LMGCentre : budget -> 'a grp * Random.gen -> 'a grp * Random.gen

  (* `LMGChiefFactors bdg g` returns the chief factor summaries of `g`. *)
  val LMGChiefFactors : budget -> 'a grp -> {order : IntInf.int, name : string, isAbelian : bool} list

  (* `LMGCompositionFactors bdg g` returns the simple composition factors of `g`. *)
  val LMGCompositionFactors : budget -> 'a grp -> {order : IntInf.int, name : string} list

  (* `LMGRadicalQuotient bdg (g, rng)` returns `(permGroup, hom, rng')` for `g / O_infinity(g)`. *)
  val LMGRadicalQuotient : budget -> 'a grp * Random.gen -> perm_grp * ('a MatCtx.mat, Perm.t) MathMap.hom * Random.gen

  (* `IsIrreducible bdg (g, rng)` tests natural-module irreducibility of `g`. *)
  val IsIrreducible : budget -> 'a grp * Random.gen -> bool MathError.verified * Random.gen

  (* `IsAbsolutelyIrreducible bdg (g, rng)` tests absolute irreducibility of `g`. *)
  val IsAbsolutelyIrreducible : budget -> 'a grp * Random.gen -> bool * Random.gen
end

(* Magma V2.30 matrix groups over infinite fields (`H68`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H68` (`Matrix Groups over Infinite Fields`),
   `CongruenceImage`, `IsFinite`, `IsSoluble`, `IsNilpotent`,
   `IsCompletelyReducible`, `PolycyclicGroup`. *)
signature MAGMA_GRP_MAT_INF =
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

  (* Infinite-field matrix group handle (`MAT_GROUP_INF.t`, refined via `where type`). *)
  type 'a grp

  (* Polycyclic group handle (`GPC_GROUP.t`, refined via `where type`). *)
  type gpc_grp

  (* `MatrixGroupRat (d, gens)` constructs a rational matrix group in `GL(d, Q)`. *)
  val MatrixGroupRat : int * RatMat.t list -> Rational.t grp

  (* `CongruenceImage bdg g` constructs a Minkowski congruence reduction mod a good odd prime. *)
  val CongruenceImage : budget -> Rational.t grp -> {prime : IntInf.int, imageOrder : IntInf.int, isIsomorphism : bool}

  (* `IsFinite bdg g` decides whether `g <= GL(d, Q)` is finite within `bdg`. *)
  val IsFinite : budget -> Rational.t grp -> (bool, int) MathError.decision

  (* `IsSoluble bdg g` decides solubility of `g <= GL(d, Q)` via Polenta. *)
  val IsSoluble : budget -> Rational.t grp -> (bool, string) MathError.decision

  (* `IsNilpotent bdg g` decides nilpotency of `g <= GL(d, Q)` via Polenta. *)
  val IsNilpotent : budget -> Rational.t grp -> (bool, string) MathError.decision

  (* `IsCompletelyReducible bdg g` tests complete reducibility of `g <= GL(d, Q)`. *)
  val IsCompletelyReducible : budget -> Rational.t grp -> (bool, string) MathError.decision

  (* `PolycyclicGroup bdg g` computes a polycyclic presentation of soluble `g <= GL(d, Q)`. *)
  val PolycyclicGroup :
      budget -> Rational.t grp
      -> ({group : gpc_grp, hom : (RatMat.t, IntInf.int vector) MathMap.hom} option, string) MathError.decision
end

(* Magma V2.30 matrix groups over `Q` and `Z` (`H69`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H69` (`Matrix Groups over Q and Z`),
   `PositiveDefiniteForm`, `IntegralGroup`, `BravaisGroup`, `IsGLZConjugate`,
   `IsGLQConjugate`, `NormalizerGLZ`, `CentralizerGLZ`. *)
signature MAGMA_GRP_MAT_QZ =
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

  (* Integer matrix group handle (`MAT_GROUP_QZ.int_mat_group`, refined via `where type`). *)
  type int_grp

  (* Rational matrix group handle (`MAT_GROUP_QZ.rat_mat_group`, refined via `where type`). *)
  type rat_grp

  (* `MatrixGroupZ (d, gens)` constructs a unimodular subgroup of `GL(d, Z)`. *)
  val MatrixGroupZ : int * IntMat.t list -> int_grp

  (* `MatrixGroupQ (d, gens)` constructs a subgroup of `GL(d, Q)`. *)
  val MatrixGroupQ : int * RatMat.t list -> rat_grp

  (* `PositiveDefiniteForm bdg g` returns a positive-definite `g`-invariant Gram matrix, or `NONE`. *)
  val PositiveDefiniteForm : budget -> int_grp -> IntMat.t option

  (* `IntegralGroup bdg g` conjugates finite `g <= GL(d, Q)` into `GL(d, Z)`. *)
  val IntegralGroup : budget -> rat_grp -> (int_grp * RatMat.t) option

  (* `OrderZ bdg g` returns `SOME |g|` if finite, or `NONE` if infinite. *)
  val OrderZ : budget -> int_grp -> IntInf.int option

  (* `BravaisGroup bdg g` computes the Bravais group of finite `g <= GL(d, Z)`. *)
  val BravaisGroup : budget -> int_grp -> int_grp

  (* `IsGLZConjugate bdg (g1, g2)` returns `(true, SOME U)` iff `g1` and `g2` are conjugate in `GL(d, Z)`. *)
  val IsGLZConjugate : budget -> int_grp * int_grp -> bool * IntMat.t option

  (* `IsGLQConjugate bdg (g1, g2)` returns `(true, SOME P)` iff `g1` and `g2` are conjugate in `GL(d, Q)`. *)
  val IsGLQConjugate : budget -> rat_grp * rat_grp -> bool * RatMat.t option

  (* `NormalizerGLZ bdg g` computes `N_{GL(d, Z)}(g)`. *)
  val NormalizerGLZ : budget -> int_grp -> int_grp

  (* `CentralizerGLZ bdg g` computes `C_{GL(d, Z)}(g)`. *)
  val CentralizerGLZ : budget -> int_grp -> int_grp
end
