(* Matrix groups over arbitrary rings (`H66`) following Rune's global Magma/GAP
   row-vector right-action convention (`v |-> v * g`, 0-based matrix indexing).

   Provides validated invertible generator storage over any `RingCtx.ring_ctx`,
   classical matrix group constructors (`GL`, `SL`, `Sp`, `GO`, `SO`, `Omega`,
   `GU`, `SU`) over finite fields, row-vector orbit actions, and faithful
   permutation representations for small finite matrix groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `H66` (`Matrix Groups over General Rings`),
   `MatrixGroup`, `GeneralLinearGroup`, `SpecialLinearGroup`,
   `SymplecticGroup`, `GeneralOrthogonalGroup`, `SpecialOrthogonalGroup`,
   `Omega`, `GeneralUnitaryGroup`, `SpecialUnitaryGroup`, `DirectProduct`,
   `TensorProduct`, `PermutationGroup`. *)
signature MAT_GROUP =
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

  (* Immutable matrix group of degree `d` over `'a RingCtx.ring_ctx`. *)
  type 'a t

  (* ---- Construction and inspection ---- *)

  (* `fromGens (ctx, deg, gens)` builds a matrix group of degree `deg` from invertible generators `gens`.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if any matrix is non-square, wrong size, or non-invertible.

     Equivalents: Magma V2.30 `MatrixGroup`. *)
  val fromGens : 'a RingCtx.ring_ctx * int * 'a MatCtx.mat list -> 'a t

  (* `ringCtx g` returns the entry `RingCtx.ring_ctx` of `g`. *)
  val ringCtx : 'a t -> 'a RingCtx.ring_ctx

  (* `degree g` returns the matrix dimension `d`. *)
  val degree : 'a t -> int

  (* `generators g` returns the generating matrices of `g`. *)
  val generators : 'a t -> 'a MatCtx.mat list

  (* `identity g` returns the `d`-by-`d` identity matrix over `ringCtx g`. *)
  val identity : 'a t -> 'a MatCtx.mat

  (* `groupCtx g` exposes the ambient matrix multiplication group as a `RingCtx.group_ctx`. *)
  val groupCtx : 'a t -> 'a MatCtx.mat RingCtx.group_ctx

  (* `isTrivial g` returns `true` iff every generator of `g` is the identity matrix. *)
  val isTrivial : 'a t -> bool

  (* `isAbelian g` returns `true` iff all generators of `g` commute pairwise. *)
  val isAbelian : 'a t -> bool

  (* ---- Row-vector actions and small permutation representation ---- *)

  (* `actRow ctx (v, m)` computes the right row-vector image `v * m`.

     Raises: `MathError.Error` with `DimensionMismatch` if dimensions disagree. *)
  val actRow : 'a RingCtx.ring_ctx -> 'a vector * 'a MatCtx.mat -> 'a vector

  (* `orbitRow bdg (g, v)` computes the row-vector orbit `{v * x : x in g}` bounded by `#maxCosets bdg`. *)
  val orbitRow : budget -> 'a t * 'a vector -> ('a vector list, 'a vector list) MathError.decision

  (* `permRep bdg g` constructs a faithful permutation rep of small finite `g` via row-vector orbits.

     Returns `MathError.Undetermined` cleanly if orbit closure exceeds `#maxCosets bdg`.

     Equivalents: Magma V2.30 `PermutationGroup` on `GrpMat`. *)
  val permRep : budget -> 'a t -> ({permGroup : perm_group, hom : ('a MatCtx.mat, Perm.t) MathMap.hom}, int) MathError.decision

  (* ---- Classical group constructors over finite fields ---- *)

  (* `gl (ctx, d)` constructs generating matrices for `GL(d, q)` over `ctx` (`d >= 1`).

     Raises: `MathError.Error` with `Domain` if `d < 1`.

     Equivalents: Magma V2.30 `GL`, `GeneralLinearGroup`. *)
  val gl : 'a RingCtx.finite_field_ctx * int -> 'a t

  (* `sl (ctx, d)` constructs generating matrices for `SL(d, q)` over `ctx` (`d >= 1`).

     Raises: `MathError.Error` with `Domain` if `d < 1`.

     Equivalents: Magma V2.30 `SL`, `SpecialLinearGroup`. *)
  val sl : 'a RingCtx.finite_field_ctx * int -> 'a t

  (* `sp (ctx, d)` constructs generating matrices for symplectic `Sp(d, q)` (even `d >= 2`).

     Raises: `MathError.Error` with `Domain` if `d < 2` or `d` is odd.

     Equivalents: Magma V2.30 `Sp`, `SymplecticGroup`. *)
  val sp : 'a RingCtx.finite_field_ctx * int -> 'a t

  (* `go (ctx, d, sign)` constructs `GO(d, q)` (`sign = 0` for odd `d`, `sign in {1, ~1}` for even `d`).

     Raises: `MathError.Error` with `Domain` on invalid `(d, sign)`.

     Equivalents: Magma V2.30 `GO`, `GOPlus`, `GOMinus`. *)
  val go : 'a RingCtx.finite_field_ctx * int * int -> 'a t

  (* `so (ctx, d, sign)` constructs `SO(d, q)` (`sign in {0, 1, ~1}`).

     Raises: `MathError.Error` with `Domain` on invalid `(d, sign)`.

     Equivalents: Magma V2.30 `SO`, `SOPlus`, `SOMinus`. *)
  val so : 'a RingCtx.finite_field_ctx * int * int -> 'a t

  (* `omega (ctx, d, sign)` constructs `Omega(d, q)` (`sign in {0, 1, ~1}`).

     Raises: `MathError.Error` with `Domain` on invalid `(d, sign)`.

     Equivalents: Magma V2.30 `Omega`, `OmegaPlus`, `OmegaMinus`. *)
  val omega : 'a RingCtx.finite_field_ctx * int * int -> 'a t

  (* `gu (ctx, d)` constructs `GU(d, q)` over `F_{q^2}` (requires even `#degree ctx`).

     Raises: `MathError.Error` with `Domain` if `d < 1` or `#degree ctx` is odd.

     Equivalents: Magma V2.30 `GU`, `GeneralUnitaryGroup`. *)
  val gu : 'a RingCtx.finite_field_ctx * int -> 'a t

  (* `su (ctx, d)` constructs `SU(d, q)` over `F_{q^2}` (requires even `#degree ctx`).

     Raises: `MathError.Error` with `Domain` if `d < 1` or `#degree ctx` is odd.

     Equivalents: Magma V2.30 `SU`, `SpecialUnitaryGroup`. *)
  val su : 'a RingCtx.finite_field_ctx * int -> 'a t

  (* ---- Composite constructions and homomorphisms ---- *)

  (* `monomialGroup (ctx, d, scalars, perms)` constructs the monomial matrix group generated by diagonals and permutations. *)
  val monomialGroup : 'a RingCtx.ring_ctx * int * 'a list * Perm.t list -> 'a t

  (* `directProduct (g1, g2)` builds the block-diagonal direct product of `g1` and `g2`.

     Equivalents: Magma V2.30 `DirectProduct`. *)
  val directProduct : 'a t * 'a t -> 'a t

  (* `tensorProduct (g1, g2)` builds the Kronecker tensor product matrix group `g1 (x) g2`.

     Equivalents: Magma V2.30 `TensorProduct`. *)
  val tensorProduct : 'a t * 'a t -> 'a t

  (* `inducedActionOnSubspace ctx (g, subBasis)` restricts `g` to an invariant row subspace with basis `subBasis`.

     Raises: `MathError.Error` with `Domain` if `subBasis` is not `g`-invariant. *)
  val inducedActionOnSubspace : 'a RingCtx.field_ctx -> 'a t * 'a MatCtx.mat -> 'a t

  (* `homFromImages (g, dst, images)` constructs a homomorphism on generators of `g` into `dst`.

     Raises: `MathError.Error` with `DimensionMismatch` if `length images <> length (generators g)`. *)
  val homFromImages : 'a t * 'b RingCtx.group_ctx * 'b list -> ('a MatCtx.mat, 'b) MathMap.hom
end
