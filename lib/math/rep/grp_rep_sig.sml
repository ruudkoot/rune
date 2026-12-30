(* Abstract group representations (`H103`, new in Magma V2.29): unified
   representation category wrapping `MathMap.hom` from any `RingCtx.group_ctx`
   into `GL_n(K)` over arbitrary exact fields `'k RingCtx.field_ctx`.

   Supports character extraction, direct sums, tensor, exterior, and symmetric
   powers, duals, restriction, induction, inflation, intertwining homomorphism
   spaces, equivalence testing, and Maschke/MeatAxe decomposition.

   Area: Mathematics

   Equivalents: Magma V2.30 `H103` (`Group Representations`), `Representation`,
   `Degree`, `Character`, `DirectSum`, `TensorProduct`, `Dual`,
   `ExteriorPower`, `SymmetricPower`, `Restriction`, `Induction`, `Inflation`,
   `IsIrreducible`, `IsFaithful`, `IsEquivalent`, `Decomposition`,
   `HomomorphismSpace`. *)
signature GRP_REP =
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

  (* Group representation `rho : G -> GL_n(K)` over `'g RingCtx.group_ctx` and `'k RingCtx.field_ctx`. *)
  type ('g, 'k) t

  (* Intertwining homomorphism `T : rho_1 -> rho_2` satisfying `rho_1(g) * T = T * rho_2(g)`. *)
  type ('g, 'k) rep_hom = {
    domain : ('g, 'k) t,
    codomain : ('g, 'k) t,
    matrix : 'k MatCtx.mat
  }

  (* Direct-sum decomposition of a representation into irreducible/indecomposable summands. *)
  type ('g, 'k) rep_decomp = {
    summands : ('g, 'k) t list,
    basis : 'k MatCtx.mat,
    multiplicities : (int * int) list
  }

  (* ---- Construction and inspection ---- *)

  (* `fromHom (gCtx, fCtx, deg, gens, hom)` constructs a degree-`deg` representation from homomorphism `hom : G -> GL_deg(K)`.

     Validates that `hom` sends every generator in `gens` to an invertible `deg x deg` matrix.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular` on invalid images.

     Equivalents: Magma V2.30 `Representation`. *)
  val fromHom :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * 'g list * ('g, 'k MatCtx.mat) MathMap.hom
      -> ('g, 'k) t

  (* `fromGenImages (gCtx, fCtx, deg, pairs, evalFn)` builds a representation from `(gen, matrix)` pairs and evaluator `evalFn`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Singular`. *)
  val fromGenImages :
      'g RingCtx.group_ctx * 'k RingCtx.field_ctx * int * ('g * 'k MatCtx.mat) list * ('g -> 'k MatCtx.mat)
      -> ('g, 'k) t

  (* `trivial (gCtx, fCtx, gens)` constructs the 1-dimensional trivial representation of `gCtx` over `fCtx`. *)
  val trivial : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list -> ('g, 'k) t

  (* `fromLinearChar (gCtx, fCtx, gens, chi)` builds the 1-dimensional representation `g |-> [[chi g]]`.

     Raises: `MathError.Error` with `Domain` if `chi` vanishes on any generator in `gens`. *)
  val fromLinearChar : 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list * ('g -> 'k) -> ('g, 'k) t

  (* `permutationRep (fCtx, deg, gens)` builds the `deg`-dimensional permutation representation of `<gens>` over `fCtx`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch`. *)
  val permutationRep : 'k RingCtx.field_ctx * int * Perm.t list -> (Perm.t, 'k) t

  (* `regularRep bdg (gCtx, fCtx, gens)` builds the right regular representation of finite `<gens>` over `fCtx`.

     Returns `MathError.Undetermined` with partial elements if group closure exceeds `#maxGroupOrder bdg`. *)
  val regularRep :
      budget -> 'g RingCtx.group_ctx * 'k RingCtx.field_ctx * 'g list
      -> (('g, 'k) t, 'g list) MathError.decision

  (* `groupCtx r` returns the domain `RingCtx.group_ctx` of `r`. *)
  val groupCtx : ('g, 'k) t -> 'g RingCtx.group_ctx

  (* `fieldCtx r` returns the codomain `RingCtx.field_ctx` of `r`. *)
  val fieldCtx : ('g, 'k) t -> 'k RingCtx.field_ctx

  (* `degree r` returns the matrix degree `n` of `r`.

     Equivalents: Magma V2.30 `Degree`. *)
  val degree : ('g, 'k) t -> int

  (* `generators r` returns the domain group generators stored on `r`. *)
  val generators : ('g, 'k) t -> 'g list

  (* `genImages r` returns the invertible action matrices of `generators r`. *)
  val genImages : ('g, 'k) t -> 'k MatCtx.mat list

  (* `toHom r` exposes the underlying homomorphism `G -> GL_n(K)` as a `MathMap.hom`. *)
  val toHom : ('g, 'k) t -> ('g, 'k MatCtx.mat) MathMap.hom

  (* `eval (r, g)` evaluates the representation matrix `rho(g) in GL_n(K)`. *)
  val eval : ('g, 'k) t * 'g -> 'k MatCtx.mat

  (* `toModAlg r` views `r` as a right `K[G]`-module `MOD_ALG.t`. *)
  val toModAlg : ('g, 'k) t -> 'k mod_t

  (* `verifyHomOn (r, sample)` verifies `rho(x * y) = rho(x) * rho(y)` for all pairs `(x, y)` in `sample`. *)
  val verifyHomOn : ('g, 'k) t * 'g list -> bool

  (* ---- Character extraction and representation operations ---- *)

  (* `character r` returns the trace function `g |-> tr(rho(g))`.

     Equivalents: Magma V2.30 `Character`. *)
  val character : ('g, 'k) t -> 'g -> 'k

  (* `characterOnClasses (r, classReps)` evaluates `tr(rho(g_i))` on conjugacy class representatives `classReps`. *)
  val characterOnClasses : ('g, 'k) t * 'g vector -> 'k vector

  (* `determinantRep r` constructs the 1-dimensional determinant representation `g |-> [[det(rho(g))]]`. *)
  val determinantRep : ('g, 'k) t -> ('g, 'k) t

  (* `directSum reps` forms the block-diagonal direct sum `(+) reps`.

     Raises: `MathError.Error` with `Domain` or `RingMismatch` if `reps` is empty or incompatible.

     Equivalents: Magma V2.30 `DirectSum`. *)
  val directSum : ('g, 'k) t list -> ('g, 'k) t

  (* `tensorProduct (r1, r2)` forms the Kronecker tensor product `r1 (x) r2`.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : ('g, 'k) t * ('g, 'k) t -> ('g, 'k) t

  (* `dual r` constructs the contragredient dual representation `g |-> (rho(g)^-1)^T`.

     Equivalents: Magma V2.30 `Dual`. *)
  val dual : ('g, 'k) t -> ('g, 'k) t

  (* `exteriorPower bdg (r, k)` constructs the `k`-th exterior power `Lambda^k(r)`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `ExteriorPower`. *)
  val exteriorPower : budget -> ('g, 'k) t * int -> ('g, 'k) t

  (* `symmetricPower bdg (r, k)` constructs the `k`-th symmetric power `Sym^k(r)`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `SymmetricPower`. *)
  val symmetricPower : budget -> ('g, 'k) t * int -> ('g, 'k) t

  (* `changeBasis (r, p)` conjugates `r` by invertible matrix `p`: `g |-> p * rho(g) * p^-1`.

     Raises: `MathError.Error` with `DimensionMismatch` or `Singular`. *)
  val changeBasis : ('g, 'k) t * 'k MatCtx.mat -> ('g, 'k) t

  (* `restrict (r, subCtx, subGens, embed)` restricts `r` along group homomorphism `embed : H -> G`.

     Equivalents: Magma V2.30 `Restriction`. *)
  val restrict : ('g, 'k) t * 'h RingCtx.group_ctx * 'h list * ('h -> 'g) -> ('h, 'k) t

  (* `induce bdg (subRep, grpCtx, args)` computes the induced representation `Ind_H^G(subRep)` from coset transversals.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `Induction`. *)
  val induce :
      budget
      -> ('h, 'k) t * 'g RingCtx.group_ctx
         * {groupGens : 'g list, cosetReps : 'g vector, inSub : 'g -> bool, toSub : 'g -> 'h}
      -> ('g, 'k) t

  (* `inflate (quotRep, grpCtx, grpGens, proj)` inflates `quotRep` along quotient homomorphism `proj : G -> Q`.

     Equivalents: Magma V2.30 `Inflation`. *)
  val inflate : ('q, 'k) t * 'g RingCtx.group_ctx * 'g list * ('g -> 'q) -> ('g, 'k) t

  (* ---- Hom spaces, equivalence, faithfulness, and Maschke/MeatAxe decomposition ---- *)

  (* `isIntertwiner (r1, r2, mat)` tests `rho_1(g) * mat = mat * rho_2(g)` on all generators. *)
  val isIntertwiner : ('g, 'k) t * ('g, 'k) t * 'k MatCtx.mat -> bool

  (* `homSpace bdg (r1, r2)` computes a basis of `Hom_G(r1, r2)` via `SparseExactCore`.

     Equivalents: Magma V2.30 `HomomorphismSpace`, `GHom`. *)
  val homSpace :
      budget -> ('g, 'k) t * ('g, 'k) t
      -> {dim : int, basis : 'k MatCtx.mat list, toHom : 'k vector -> ('g, 'k) rep_hom}

  (* `isFaithfulOn (r, elements)` tests whether `rho(g) = I` holds only for `g = id` among `elements`.

     Equivalents: Magma V2.30 `IsFaithful`. *)
  val isFaithfulOn : ('g, 'k) t * 'g vector -> bool

  (* `isIrreducibleFinite bdg ffCtx mode (rng, r)` decides irreducibility over finite field `ffCtx` via MeatAxe.

     Equivalents: Magma V2.30 `IsIrreducible`. *)
  val isIrreducibleFinite :
      budget -> 'k RingCtx.finite_field_ctx -> MathError.rand_mode
      -> Random.gen * ('g, 'k) t
      -> bool MathError.verified * Random.gen

  (* `isEquivalentFinite bdg ffCtx (rng, r1, r2)` returns `SOME P` with `P * r2(g) = r1(g) * P`, or `NONE`.

     Equivalents: Magma V2.30 `IsEquivalent`, `IsIsomorphic`. *)
  val isEquivalentFinite :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * ('g, 'k) t * ('g, 'k) t
      -> 'k MatCtx.mat option * Random.gen

  (* `decomposeFinite bdg ffCtx (rng, r)` decomposes `r` into indecomposable summands over finite field `ffCtx`.

     Equivalents: Magma V2.30 `Decomposition`. *)
  val decomposeFinite :
      budget -> 'k RingCtx.finite_field_ctx
      -> Random.gen * ('g, 'k) t
      -> ('g, 'k) rep_decomp * Random.gen

  (* `decomposeMaschke bdg factorPoly r` decomposes semisimple `r` into irreducibles via Maschke/Wedderburn splitting.

     Equivalents: Magma V2.30 `Decomposition`. *)
  val decomposeMaschke :
      budget -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      -> ('g, 'k) t -> ('g, 'k) rep_decomp
end
