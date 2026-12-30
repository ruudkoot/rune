(* Aschbacher C1-C8 reductions, constructive classical recognition, and
   immutable Composition Trees (`H67`) over finite fields.

   All randomized geometric probes thread explicit `Random.gen` and honour
   `MathError.rand_mode`, defaulting to verified `MathError.LasVegas` (`Proven`).

   Area: Mathematics

   Equivalents: Magma V2.30 `H67` (`Matrix Groups over Finite Fields`),
   `CompositionTree`, `CompositionTreeVerify`, `CompositionTreeOrder`,
   `CompositionTreeElementToWord`, `RecogniseSL`, `RecogniseClassical`;
   GAP 4.12.1 `recog` (`RecogniseGroup`). *)
signature COMP_TREE =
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

  (* Straight-line program handle (`SLP_GROUP.slp`, refined via `where type`). *)
  type slp

  (* Permutation group handle (`PERM_GROUP.t`, refined via `where type`). *)
  type perm_group

  (* Aschbacher geometric reduction class or leaf category of a composition tree node. *)
  datatype aschbacher_class =
      C1Reducible        (* Reducible action: block-triangular projection onto submodule/quotient. *)
    | C2Imprimitive      (* Imprimitive decomposition: permutation action on subspace blocks. *)
    | C3Semilinear       (* Semilinear action over an extension field `F_{q^e}`. *)
    | C4TensorProduct    (* Tensor product decomposition `A (x) B`. *)
    | C5Subfield         (* Conjugate modulo scalars to matrices over a proper subfield. *)
    | C6ExtraspecialNorm (* Normalizer of an extraspecial or symplectic-type `r`-group. *)
    | C7TensorInduced    (* Tensor-induced permutation action on tensor factors. *)
    | C8Classical        (* Classical group preserving a non-degenerate sesquilinear/quadratic form. *)
    | C9AlmostSimple     (* Almost simple non-classical leaf recognized constructively. *)
    | SmallLeaf          (* Small matrix group handled via faithful permutation / BSGS leaf. *)
    | TrivialLeaf        (* Trivial matrix group leaf. *)

  (* Classical family recognized constructively at a `C8Classical` leaf. *)
  datatype classical_kind =
      ClassicSL          (* Special linear group `SL(d, q)`. *)
    | ClassicSp          (* Symplectic group `Sp(d, q)`. *)
    | ClassicSU          (* Special unitary group `SU(d, q)`. *)
    | ClassicOmegaPlus   (* Orthogonal group `Omega^+(d, q)`. *)
    | ClassicOmegaMinus  (* Orthogonal group `Omega^-(d, q)`. *)
    | ClassicOmegaZero   (* Odd-dimensional orthogonal group `Omega(d, q)`. *)

  (* Constructive recognition certificate for a classical matrix group leaf. *)
  type 'a recognition = {
    kind : classical_kind,
    degree : int,
    fieldOrder : IntInf.int,
    order : IntInf.int,
    stdGens : 'a MatCtx.mat list,
    toSlp : 'a MatCtx.mat -> slp option
  }

  (* Summary record describing one leaf factor of a composition tree. *)
  type leaf_summary = {
    name : string,
    order : IntInf.int,
    classKind : aschbacher_class
  }

  (* Immutable composition tree node storing reduction maps, image/kernel subtrees, and constructive membership. *)
  type 'a node

  (* ---- Tree construction, verification, and queries ---- *)

  (* `build bdg ctx mode (deg, gens, rng)` constructs a composition tree for `<gens> <= GL(deg, ctx)`.

     Defaults to `MathError.LasVegas` verification (`MathError.Proven`); under `MathError.MonteCarlo`
     returns `MathError.Probable` without presentation verification.

     Raises: `MathError.Error` with `Domain` or `Budget` on invalid matrices or depth overflow.

     Equivalents: Magma V2.30 `CompositionTree`. *)
  val build :
      budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
      -> int * 'a MatCtx.mat list * Random.gen
      -> 'a node MathError.verified * Random.gen

  (* `verify bdg ctx tree` verifies the presentation implied by `tree` to certify `order tree`.

     Equivalents: Magma V2.30 `CompositionTreeVerify`. *)
  val verify : budget -> 'a RingCtx.finite_field_ctx -> 'a node -> bool

  (* `order tree` returns the product of leaf orders recorded in `tree`.

     Equivalents: Magma V2.30 `CompositionTreeOrder`. *)
  val order : 'a node -> IntInf.int

  (* `depth tree` returns the nesting depth of `tree`. *)
  val depth : 'a node -> int

  (* `reductionClass tree` returns the top-level Aschbacher class of `tree`. *)
  val reductionClass : 'a node -> aschbacher_class

  (* `leafFactors tree` returns the ordered list of leaf factor summaries of `tree`. *)
  val leafFactors : 'a node -> leaf_summary list

  (* `member (tree, m)` decides whether `m` lies in the group represented by `tree`. *)
  val member : 'a node * 'a MatCtx.mat -> bool

  (* `elementToSlp (tree, m)` expresses `m` as an SLP in the original generators, or `NONE` if `m` is outside the group.

     Equivalents: Magma V2.30 `CompositionTreeElementToWord`. *)
  val elementToSlp : 'a node * 'a MatCtx.mat -> slp option

  (* `randomElement (tree, rng)` samples a random element of the group via `tree`. *)
  val randomElement : 'a node * Random.gen -> 'a MatCtx.mat * Random.gen

  (* ---- Individual Aschbacher C1-C8 geometric recognizers ---- *)

  (* `findC1Reduction bdg ctx (rng, deg, gens)` finds a basis-change matrix exposing a proper invariant subspace, or `NONE`. *)
  val findC1Reduction :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> 'a MatCtx.mat option * Random.gen

  (* `findC2Blocks bdg ctx (rng, deg, gens)` searches for a system of imprimitivity subspace blocks, or `NONE`. *)
  val findC2Blocks :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> 'a MatCtx.mat list option * Random.gen

  (* `findC3Semilinear bdg ctx (rng, deg, gens)` tests whether irreducible `<gens>` acts semilinearly over an extension field. *)
  val findC3Semilinear :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> {extDegree : int, fieldGen : 'a MatCtx.mat} option * Random.gen

  (* `findC4Tensor bdg ctx (rng, deg, gens)` searches for a tensor product factorization `A (x) B`. *)
  val findC4Tensor :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> {dimA : int, dimB : int, basis : 'a MatCtx.mat} option * Random.gen

  (* `findC5Subfield bdg ctx (rng, deg, gens)` tests whether `<gens>` is conjugate mod scalars into a proper subfield. *)
  val findC5Subfield :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> {subDegree : int, conjMat : 'a MatCtx.mat} option * Random.gen

  (* `findC8Form bdg ctx (rng, deg, gens)` detects a preserved classical form (symplectic, unitary, or orthogonal). *)
  val findC8Form :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> {kind : classical_kind, form : 'a MatCtx.mat} option * Random.gen

  (* `recogniseSL bdg ctx (rng, deg, gens)` constructively recognizes `SL(deg, q)` and builds its SLP solver.

     Equivalents: Magma V2.30 `RecogniseSL`, `RecogniseSL2`. *)
  val recogniseSL :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> 'a recognition option * Random.gen

  (* `recogniseClassical bdg ctx (rng, deg, gens)` constructively recognizes classical groups `SL`, `Sp`, `SU`, and `Omega`.

     Equivalents: Magma V2.30 `RecogniseClassical`. *)
  val recogniseClassical :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * int * 'a MatCtx.mat list
      -> 'a recognition option * Random.gen

  (* `recogniseSmallDegree bdg ctx (deg, gens)` constructs a faithful permutation BSGS when the group or vector orbit is small. *)
  val recogniseSmallDegree :
      budget -> 'a RingCtx.finite_field_ctx
      -> int * 'a MatCtx.mat list
      -> {permGroup : perm_group, iso : ('a MatCtx.mat, Perm.t) MathMap.iso} option
end
