(* Holt-Rees MeatAxe over finite fields (`H99`) reusing `SPIN_BASIS` from
   `lib/math/group`: irreducibility, absolute irreducibility, constituents,
   composition series, Lux-Muller-Ringe submodule lattices, and indecomposable
   summands.

   Threads `Random.gen` and `MathError.rand_mode` explicitly (defaulting to
   verified `MathError.LasVegas` -> `MathError.Proven`) with zero hidden
   mutable state.

   Area: Mathematics

   Equivalents: Magma V2.30 `H99` (`MeatAxe`), `Meataxe`, `IsIrreducible`,
   `IsAbsolutelyIrreducible`, `Constituents`, `CompositionFactors`,
   `CompositionSeries`, `MinimalSubmodules`, `MaximalSubmodules`, `Socle`,
   `SocleSeries`, `JacobsonRadical`, `RadicalSeries`, `SubmoduleLattice`,
   `IndecomposableSummands`, `IsIndecomposable`, `IsIsomorphic`; GAP 4.12.1
   `MeatAxe`. *)
signature MEATAXE =
sig
  (* ---- Types ---- *)

  (* Explicit algebra and representation budget matching `NCALG_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxAlgDim : int,
    maxGbDegree : int,
    maxGbPolys : int,
    maxGbOverlaps : int,
    maxResolutionDeg : int,
    maxCliffordDim : int,
    maxGroupOrder : int
  }

  (* Right module handle (`MOD_ALG.t`, refined via `where type`). *)
  type 'k mod_t

  (* Row-echelonized invariant subspace matching `SPIN_BASIS.subspace`. *)
  type 'k subspace = {
    basis : 'k MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  (* Outcome of Holt-Rees Norton irreducibility splitting matching `SPIN_BASIS.split_result`. *)
  datatype 'k split_result =
      Irreducible                    (* Proved irreducible via Norton's test. *)
    | ProperSubmodule of 'k subspace (* Explicit proper nonzero invariant subspace found. *)

  (* Irreducible composition factor paired with its Jordan-Holder multiplicity. *)
  type 'k comp_factor = {
    module : 'k mod_t,
    mult : int
  }

  (* Node in the Hasse diagram of the submodule lattice of `M` (Lux-Muller-Ringe). *)
  type 'k lattice_node = {
    id : int,
    subspace : 'k subspace,
    dim : int,
    parents : int list,
    children : int list,
    isMinimal : bool,
    isMaximal : bool
  }

  (* Krull-Schmidt decomposition `M = M_1 (+) ... (+) M_r` into indecomposable summands. *)
  type 'k summand_decomp = {
    summands : 'k mod_t list,
    basis : 'k MatCtx.mat,
    idempotents : 'k MatCtx.mat list
  }

  (* Loewy (socle or radical) filtration with subspaces and semisimple layer quotients. *)
  type 'k loewy_series = {
    subspaces : 'k subspace list,
    layers : 'k mod_t list
  }

  (* ---- Irreducibility, absolute irreducibility, and isomorphism ---- *)

  (* `split bdg ctx mode (rng, m)` runs the Holt-Rees Norton irreducibility split over finite field `ctx`.

     Equivalents: Magma V2.30 `Meataxe`. *)
  val split :
      budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * 'k mod_t
      -> 'k split_result MathError.verified * Random.gen

  (* `isIrreducible bdg ctx mode (rng, m)` decides whether `m` is irreducible over `ctx`.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducible :
      budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * 'k mod_t
      -> bool MathError.verified * Random.gen

  (* `isAbsolutelyIrreducible bdg ctx (rng, m)` tests absolute irreducibility and finds the splitting field degree.

     Equivalents: Magma V2.30 `IsAbsolutelyIrreducible`. *)
  val isAbsolutelyIrreducible :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> {isAbsIrred : bool, splittingDeg : int, endoGenOpt : 'k MatCtx.mat option} * Random.gen

  (* `isIsomorphic bdg ctx (rng, m1, m2)` finds an invertible intertwining matrix `P` with `P * N_i = M_i * P`, or `NONE`.

     Equivalents: Magma V2.30 `IsIsomorphic`. *)
  val isIsomorphic :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t * 'k mod_t
      -> 'k MatCtx.mat option * Random.gen

  (* ---- Composition series, constituents, socle/radical series, lattice, and Krull-Schmidt ---- *)

  (* `compositionSeries bdg ctx (rng, m)` computes a Jordan-Holder filtration, change of basis, and simple quotients.

     Equivalents: Magma V2.30 `CompositionSeries`. *)
  val compositionSeries :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> {basis : 'k MatCtx.mat, subspaces : 'k subspace list, factors : 'k mod_t list} * Random.gen

  (* `compositionFactors bdg ctx (rng, m)` returns distinct irreducible factors with Jordan-Holder multiplicities.

     Equivalents: Magma V2.30 `CompositionFactors`. *)
  val compositionFactors :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k comp_factor list * Random.gen

  (* `constituents bdg ctx (rng, m)` returns pairwise non-isomorphic irreducible constituents of `m`.

     Equivalents: Magma V2.30 `Constituents`. *)
  val constituents :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k mod_t list * Random.gen

  (* `minimalSubmodules bdg ctx (rng, m)` enumerates all minimal nonzero submodules of `m` via peakwords.

     Equivalents: Magma V2.30 `MinimalSubmodules`. *)
  val minimalSubmodules :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k subspace list * Random.gen

  (* `maximalSubmodules bdg ctx (rng, m)` enumerates all maximal proper submodules of `m` via dual minimal submodules.

     Equivalents: Magma V2.30 `MaximalSubmodules`. *)
  val maximalSubmodules :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k subspace list * Random.gen

  (* `socle bdg ctx (rng, m)` computes the socle `soc(m)` (sum of all minimal submodules of `m`).

     Equivalents: Magma V2.30 `Socle`. *)
  val socle :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k subspace * Random.gen

  (* `socleSeries bdg ctx (rng, m)` computes the ascending socle series `0 < soc(m) < ... <= m`.

     Equivalents: Magma V2.30 `SocleSeries`. *)
  val socleSeries :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k loewy_series * Random.gen

  (* `jacobsonRadical bdg ctx (rng, m)` computes the radical `rad(m)` (intersection of all maximal submodules of `m`).

     Equivalents: Magma V2.30 `JacobsonRadical`. *)
  val jacobsonRadical :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k subspace * Random.gen

  (* `radicalSeries bdg ctx (rng, m)` computes the descending radical series `m > rad(m) > ... > 0`.

     Equivalents: Magma V2.30 `RadicalSeries`. *)
  val radicalSeries :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k loewy_series * Random.gen

  (* `submoduleLattice bdg ctx (rng, m)` constructs the full submodule lattice via Lux-Muller-Ringe local submodules.

     Returns `MathError.Undetermined` with partial lattice nodes if the submodule count exceeds budget.

     Equivalents: Magma V2.30 `SubmoduleLattice`. *)
  val submoduleLattice :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> ('k lattice_node vector, 'k lattice_node vector) MathError.decision * Random.gen

  (* `isIndecomposable bdg ctx (rng, m)` tests whether `m` admits no nontrivial direct-sum splitting.

     Equivalents: Magma V2.30 `IsIndecomposable`. *)
  val isIndecomposable :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> bool * Random.gen

  (* `indecomposableSummands bdg ctx (rng, m)` splits `m` via Fitting decomposition and idempotent lifting in `End_A(m)`.

     Equivalents: Magma V2.30 `IndecomposableSummands`. *)
  val indecomposableSummands :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> 'k summand_decomp * Random.gen

  (* `isSemisimple bdg ctx (rng, m)` returns `true` iff `m` equals its socle (`rad(m) = 0`).

     Equivalents: Magma V2.30 `IsSemisimple`. *)
  val isSemisimple :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * 'k mod_t
      -> bool * Random.gen
end
