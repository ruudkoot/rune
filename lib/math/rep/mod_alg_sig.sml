(* Right row-action modules over finite-dimensional algebras and group algebras
   (`H99`), represented by action matrices `[M_1, ..., M_r]` (`v |-> v * M_i`).

   Supports cyclic and subspace spinning, submodules, quotients, basis change,
   direct sums, duals, tensor, exterior, and symmetric powers, induction and
   restriction, `Hom` spaces (`AHom`/`GHom`) via `SparseExactCore`, and
   endomorphism algebras.

   Area: Mathematics

   Equivalents: Magma V2.30 `H99` (`Modules over an Algebra and Group
   Representations`), `RModule`, `GModule`, `sub`, `quo`, `DirectSum`, `Dual`,
   `TensorProduct`, `ExteriorPower`, `SymmetricPower`, `Induction`,
   `Restriction`, `AHom`, `GHom`, `EndomorphismAlgebra`. *)
signature MOD_ALG =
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

  (* Right row-action module over an algebra or group algebra on `K^dim`. *)
  type 'k t

  (* Row-echelonized invariant subspace matching `SPIN_BASIS.subspace`. *)
  type 'k subspace = {
    basis : 'k MatCtx.mat,
    pivots : int vector,
    dim : int,
    ambientDim : int
  }

  (* Raw right row-module action record matching `SPIN_BASIS.module_action`. *)
  type 'k module_action = {
    dim : int,
    gens : 'k MatCtx.mat list
  }

  (* Module homomorphism `f : domain -> codomain` (`M_i * matrix = matrix * N_i`). *)
  type 'k mod_hom = {
    domain : 'k t,
    codomain : 'k t,
    matrix : 'k MatCtx.mat
  }

  (* Vector space `Hom_A(domain, codomain)` with basis of intertwining matrices. *)
  type 'k hom_space = {
    domain : 'k t,
    codomain : 'k t,
    dim : int,
    basis : 'k MatCtx.mat list,
    toHom : 'k vector -> 'k mod_hom
  }

  (* Endomorphism algebra `End_A(M)` with matrix basis and multiplication tables. *)
  type 'k endo_ring = {
    module : 'k t,
    dim : int,
    basis : 'k MatCtx.mat list,
    mulTables : 'k MatCtx.mat vector
  }

  (* ---- Construction and inspection ---- *)

  (* `fromActionMatrices (ctx, dim, mats)` builds a right `A`-module of dimension `dim` with generator matrices `mats`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `dim < 0` or any matrix is not `dim x dim`.

     Equivalents: Magma V2.30 `RModule`. *)
  val fromActionMatrices : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k t

  (* `fromGroupActionMatrices (ctx, dim, mats)` builds a right `K[G]`-module validating that every generator matrix is invertible.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` if any matrix is singular or wrong size.

     Equivalents: Magma V2.30 `GModule`. *)
  val fromGroupActionMatrices : 'k RingCtx.field_ctx * int * 'k MatCtx.mat list -> 'k t

  (* `trivialModule (ctx, numGens)` builds the 1-dimensional trivial `K[G]`-module on `numGens` generators. *)
  val trivialModule : 'k RingCtx.field_ctx * int -> 'k t

  (* `regularModule (ctx, rightMulTables)` builds the right regular `A`-module from basis right-multiplication tables. *)
  val regularModule : 'k RingCtx.field_ctx * 'k MatCtx.mat vector -> 'k t

  (* `permutationModule (ctx, deg, perms)` constructs the `deg`-dimensional permutation `K[G]`-module for `perms`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if degrees mismatch.

     Equivalents: Magma V2.30 `PermutationModule`. *)
  val permutationModule : 'k RingCtx.field_ctx * int * Perm.t list -> 'k t

  (* `fromSpinAction (ctx, act)` wraps a `SPIN_BASIS.module_action` as a right `MOD_ALG.t`. *)
  val fromSpinAction : 'k RingCtx.field_ctx * 'k module_action -> 'k t

  (* `toSpinAction m` extracts the underlying `SPIN_BASIS.module_action` of `m`. *)
  val toSpinAction : 'k t -> 'k module_action

  (* `field m` returns the base `RingCtx.field_ctx`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `dim m` returns the vector-space dimension of `m`.

     Equivalents: Magma V2.30 `Dimension`. *)
  val dim : 'k t -> int

  (* `numGens m` returns the number of defining action matrices of `m`. *)
  val numGens : 'k t -> int

  (* `actionMatrices m` returns the defining right-action matrices `[M_1, ..., M_r]` of `m`.

     Equivalents: Magma V2.30 `ActionGenerators`. *)
  val actionMatrices : 'k t -> 'k MatCtx.mat list

  (* `isGroupModule m` returns `true` iff `m` is a `K[G]`-module with invertible action generators. *)
  val isGroupModule : 'k t -> bool

  (* `actRow (m, v, genIdx)` computes `v * M_{genIdx}` for 0-based `genIdx`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch`. *)
  val actRow : 'k t * 'k vector * int -> 'k vector

  (* `isSubmodule (m, rows)` tests whether the row span of `rows` is invariant under all action matrices of `m`. *)
  val isSubmodule : 'k t * 'k MatCtx.mat -> bool

  (* ---- Submodules, spinning, quotients, and basis change ---- *)

  (* `spinVector (m, v)` returns the smallest `m`-invariant subspace containing row vector `v`.

     Raises: `MathError.Error` with `DimensionMismatch` if `Vector.length v <> dim m`.

     Equivalents: Magma V2.30 `sub` (cyclic spin). *)
  val spinVector : 'k t * 'k vector -> 'k subspace

  (* `spinSubspace (m, rows)` returns the smallest `m`-invariant subspace containing the rows of `rows`.

     Raises: `MathError.Error` with `DimensionMismatch` if column width differs from `dim m`. *)
  val spinSubspace : 'k t * 'k MatCtx.mat -> 'k subspace

  (* `submodule (m, sub)` restricts `m` to invariant `sub`, returning `{subMod, inclusion}`.

     Raises: `MathError.Error` with `Domain` if `sub` is not `m`-invariant.

     Equivalents: Magma V2.30 `sub`. *)
  val submodule : 'k t * 'k subspace -> {subMod : 'k t, inclusion : 'k mod_hom}

  (* `quotient (m, sub)` constructs the quotient module `m / sub` with canonical projection `{quot, projection}`.

     Raises: `MathError.Error` with `Domain` if `sub` is not `m`-invariant.

     Equivalents: Magma V2.30 `quo`. *)
  val quotient : 'k t * 'k subspace -> {quot : 'k t, projection : 'k mod_hom}

  (* `subspaceSum (m, s1, s2)` computes the invariant submodule sum `s1 + s2`. *)
  val subspaceSum : 'k t * 'k subspace * 'k subspace -> 'k subspace

  (* `subspaceMeet (m, s1, s2)` computes the invariant submodule intersection `s1 cap s2`. *)
  val subspaceMeet : 'k t * 'k subspace * 'k subspace -> 'k subspace

  (* `changeBasis (m, p)` conjugates every action matrix `M_i` to `p * M_i * p^-1`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Singular` if `p` is not square invertible. *)
  val changeBasis : 'k t * 'k MatCtx.mat -> 'k t

  (* ---- Functorial constructions: direct sum, dual, tensor, exterior, symmetric, induction, Hom, End ---- *)

  (* `directSum mods` builds the external direct sum `(+) mods` with canonical embeddings and projections.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `mods` is empty or generator counts differ.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : 'k t list -> {
    module : 'k t,
    embeddings : 'k mod_hom list,
    projections : 'k mod_hom list
  }

  (* `dual m` computes the contragredient dual `(M_i^-1)^T` for `K[G]`-modules (or `M_i^T` for non-group algebra modules).

     Raises: `MathError.Error` with `Singular` if `isGroupModule m` and a generator is singular.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : 'k t -> 'k t

  (* `transposeModule m` replaces every action matrix `M_i` by its transpose `M_i^T`. *)
  val transposeModule : 'k t -> 'k t

  (* `tensorProduct (m1, m2)` constructs the diagonal Kronecker tensor product `m1 (x) m2` (`M_i (x) N_i`).

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if generator counts or fields differ.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : 'k t * 'k t -> 'k t

  (* `exteriorPower bdg (m, k)` constructs the `k`-th exterior power `Lambda^k(m)` of group module `m`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `k < 0` or `C(dim m, k)` exceeds `#maxAlgDim bdg`.

     Equivalents: Magma V2.30 `ExteriorPower`. *)
  val exteriorPower : budget -> 'k t * int -> 'k t

  (* `symmetricPower bdg (m, k)` constructs the `k`-th symmetric power `Sym^k(m)` of group module `m`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `k < 0` or dimension exceeds `#maxAlgDim bdg`.

     Equivalents: Magma V2.30 `SymmetricPower`. *)
  val symmetricPower : budget -> 'k t * int -> 'k t

  (* `restrictByWords (m, words)` restricts `K[G]`-module `m` to subgroup generators given as signed 1-based words.

     Raises: `MathError.Error` with `Domain` if `m` is not a group module or a word index is out of range.

     Equivalents: Magma V2.30 `Restriction`. *)
  val restrictByWords : 'k t * int list list -> 'k t

  (* `induce bdg gCtx args` builds the induced `K[G]`-module `Ind_H^G(subMod)` from right coset transversals `cosetReps`.

     Raises: `MathError.Error` with `Domain` or `Budget` if coset data is invalid or induced dimension exceeds budget.

     Equivalents: Magma V2.30 `Induction`. *)
  val induce :
      budget -> 'g RingCtx.group_ctx
      -> {
        subMod : 'k t,
        evalSub : 'g -> 'k MatCtx.mat,
        inSub : 'g -> bool,
        groupGens : 'g list,
        cosetReps : 'g vector
      }
      -> 'k t

  (* `isModuleHom (m1, m2, mat)` tests whether `M_i * mat = mat * N_i` for every generator `i`. *)
  val isModuleHom : 'k t * 'k t * 'k MatCtx.mat -> bool

  (* `composeHom (f, g)` composes compatible module homomorphisms `f : A -> B` and `g : B -> C`.

     Raises: `MathError.Error` with `DimensionMismatch` if dimensions do not match. *)
  val composeHom : 'k mod_hom * 'k mod_hom -> 'k mod_hom

  (* `kernelOfHom f` returns the invariant kernel subspace `ker(f) <= domain f`. *)
  val kernelOfHom : 'k mod_hom -> 'k subspace

  (* `imageOfHom f` returns the invariant image subspace `im(f) <= codomain f`. *)
  val imageOfHom : 'k mod_hom -> 'k subspace

  (* `homSpace bdg (m1, m2)` solves the exact linear intertwining system for `Hom_A(m1, m2)` via `SparseExactCore`.

     Equivalents: Magma V2.30 `AHom`, `GHom`. *)
  val homSpace : budget -> 'k t * 'k t -> 'k hom_space

  (* `endomorphismRing bdg m` computes `End_A(m)` with matrix basis and multiplication tables.

     Equivalents: Magma V2.30 `EndomorphismAlgebra`. *)
  val endomorphismRing : budget -> 'k t -> 'k endo_ring
end
