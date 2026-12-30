(* Minimal finite-field row-module spin and Norton irreducibility core over
   `RingCtx.field_ctx`, `RingCtx.finite_field_ctx`, and `MatCtx.mat`.

   Provides cyclic submodule spinning, quotient/submodule restrictions,
   Holt-Rees Norton irreducibility splitting, absolute irreducibility,
   composition series, module isomorphism, and invariant bilinear/quadratic/
   hermitian form detection for `MAT_GROUP_FF` and `COMP_TREE`, designed for
   direct reuse by `lib/math/rep` without any dependency cycle.

   Area: Mathematics

   Equivalents: Magma V2.30 `Spin`, `Meataxe`, `IsIrreducible`,
   `IsAbsolutelyIrreducible`, `CompositionFactors`, `IsIsomorphic`,
   `ClassicalForms`. *)
signature SPIN_BASIS =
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

  (* Row-echelonized invariant subspace of `K^ambientDim` (`0`-based pivot columns). *)
  type 'a subspace = {
    basis : 'a MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  (* Right row-module action `v |-> v * g_i` of matrix generators `gens` on `K^dim`. *)
  type 'a module_action = {
    dim : int,
    gens : 'a MatCtx.mat list
  }

  (* Outcome of Holt-Rees Norton irreducibility test on a finite-field row module. *)
  datatype 'a split_result =
      Irreducible                    (* Proved irreducible via Norton's irreducibility test. *)
    | ProperSubmodule of 'a subspace (* Explicit proper nonzero invariant subspace found. *)

  (* Invariant sesquilinear or quadratic form preserved by an irreducible matrix group action. *)
  datatype form_kind =
      SymplecticForm   (* Non-degenerate alternating bilinear form `g * J * g^T = J`. *)
    | UnitaryForm      (* Non-degenerate Hermitian form `g * H * (g^sigma)^T = H`. *)
    | OrthogonalPlus   (* Non-degenerate symmetric/quadratic form of Witt index `d/2`. *)
    | OrthogonalMinus  (* Non-degenerate symmetric/quadratic form of Witt index `d/2 - 1`. *)
    | OrthogonalZero   (* Non-degenerate odd-dimensional symmetric/quadratic form. *)

  (* Irreducible composition factor paired with its multiplicity. *)
  type 'a comp_factor = {
    action : 'a module_action,
    mult : int
  }

  (* ---- Subspace spinning and basis change (any exact field) ---- *)

  (* `spinVector ctx (act, v)` returns the smallest `act`-invariant row subspace containing `v`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length v <> #dim act`. *)
  val spinVector : 'a RingCtx.field_ctx -> 'a module_action * 'a vector -> 'a subspace

  (* `spinSubspace ctx (act, rows)` returns the smallest `act`-invariant row subspace containing `rows`.

     Raises: `MathError.Error` with `DimensionMismatch` if row widths differ from `#dim act`. *)
  val spinSubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a MatCtx.mat -> 'a subspace

  (* `transposeAction act` replaces each generator `g` by its transpose `g^T`. *)
  val transposeAction : 'a module_action -> 'a module_action

  (* `dualAction ctx act` computes the contragredient group action `(g^-1)^T` for invertible generators.

     Raises: `MathError.Error` with `Singular` if any generator is singular. *)
  val dualAction : 'a RingCtx.field_ctx -> 'a module_action -> 'a module_action

  (* `restrictToSubspace ctx (act, sub)` computes the induced action of `act` on invariant `sub`.

     Raises: `MathError.Error` with `Domain` if `sub` is not invariant under `act`. *)
  val restrictToSubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a subspace -> 'a module_action

  (* `quotientBySubspace ctx (act, sub)` computes the induced action on `K^dim / sub`.

     Raises: `MathError.Error` with `Domain` if `sub` is not invariant under `act`. *)
  val quotientBySubspace : 'a RingCtx.field_ctx -> 'a module_action * 'a subspace -> 'a module_action

  (* `changeBasis ctx (act, basis)` conjugates every generator `g` to `basis * g * basis^-1`.

     Raises: `MathError.Error` with `Singular` if `basis` is not invertible. *)
  val changeBasis : 'a RingCtx.field_ctx -> 'a module_action * 'a MatCtx.mat -> 'a module_action

  (* ---- Holt-Rees MeatAxe irreducibility, composition series, isomorphism, and forms ---- *)

  (* `nortonTest bdg ctx mode (rng, act)` runs the Holt-Rees Norton irreducibility split over `ctx`.

     Under `MathError.LasVegas`, returns `MathError.Proven` whenever a proper submodule or Norton
     proof is certified; under `MathError.MonteCarlo`, may return `MathError.Probable`.

     Equivalents: Magma V2.30 `Meataxe`. *)
  val nortonTest :
      budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * 'a module_action
      -> 'a split_result MathError.verified * Random.gen

  (* `isIrreducible bdg ctx mode (rng, act)` decides whether `act` is irreducible over `ctx`.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducible :
      budget -> 'a RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * 'a module_action
      -> bool MathError.verified * Random.gen

  (* `isAbsolutelyIrreducible bdg ctx (rng, act)` checks absolute irreducibility and finds the splitting degree.

     Returns `{isAbsIrred, fieldDeg, endoGenOpt}` where `endoGenOpt` generates the centralizing field
     when `fieldDeg > 1`.

     Equivalents: Magma V2.30 `IsAbsolutelyIrreducible`. *)
  val isAbsolutelyIrreducible :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action
      -> {isAbsIrred : bool, fieldDeg : int, endoGenOpt : 'a MatCtx.mat option} * Random.gen

  (* `compositionSeries bdg ctx (rng, act)` computes a change-of-basis matrix and irreducible composition factors.

     Equivalents: Magma V2.30 `CompositionSeries`. *)
  val compositionSeries :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action
      -> {basis : 'a MatCtx.mat, factors : 'a module_action list} * Random.gen

  (* `compositionFactors bdg ctx (rng, act)` collects irreducible composition factors up to isomorphism with multiplicities.

     Equivalents: Magma V2.30 `CompositionFactors`. *)
  val compositionFactors :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action
      -> 'a comp_factor list * Random.gen

  (* `areIsomorphic bdg ctx (rng, act1, act2)` finds invertible `P` with `P * g_i = h_i * P`, or `NONE`.

     Equivalents: Magma V2.30 `IsIsomorphic` on modules. *)
  val areIsomorphic :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action * 'a module_action
      -> 'a MatCtx.mat option * Random.gen

  (* `endoAlgebraBasis bdg ctx (rng, act)` computes a `K`-basis of `End_{K[G]}(act)`.

     Equivalents: Magma V2.30 `EndomorphismAlgebra`. *)
  val endoAlgebraBasis :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action
      -> 'a MatCtx.mat list * Random.gen

  (* `invariantForm bdg ctx (rng, act)` searches for a non-degenerate classical form preserved by irreducible `act`.

     Used by Aschbacher `C8` recognition in `COMP_TREE`.

     Equivalents: Magma V2.30 `ClassicalForms`, `SymplecticForm`, `UnitaryForm`, `QuadraticForm`. *)
  val invariantForm :
      budget -> 'a RingCtx.finite_field_ctx
      -> Random.gen * 'a module_action
      -> {kind : form_kind, form : 'a MatCtx.mat} option * Random.gen
end
