(* Group algebras `R[G]` (`H93`) over arbitrary rings `'r RingCtx.ring_ctx` and
   generic groups `'g RingCtx.group_ctx` in dense vector or sparse term form.

   Supports finite dense vector representations and sparse infinite/large group
   representations, augmentation maps and ideals, conjugacy class sums spanning
   the center `Z(R[G])`, class multiplication matrices, involution, and central
   primitive character idempotents.

   Area: Mathematics

   Equivalents: Magma V2.30 `H93` (`Group Algebras`), `GroupAlgebra`,
   `Augmentation`, `AugmentationIdeal`, `CentralIdempotents`, `Centre`,
   `ClassSum`, `Support`, `Trace`, `Involution`. *)
signature GROUP_ALG =
sig
  (* ---- Types ---- *)

  (* Explicit algebra resource budget matching `NCALG_BUDGET.t`. *)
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

  (* Internal element storage representation for `R[G]`. *)
  datatype rep_mode =
      VectorRep    (* Dense coefficient vector indexed by enumerated finite group elements. *)
    | SparseRep    (* Canonical sorted sparse `(groupElt, coeff)` term list supporting arbitrary groups. *)

  (* Group algebra `R[G]` over base ring `'r` and group `'g`. *)
  type ('r, 'g) t

  (* Element `sum c_g * g` of group algebra `('r, 'g) t`. *)
  type ('r, 'g) elt

  (* Conjugacy class of a finite group inside `R[G]`. *)
  type 'g conj_class = {
    rep : 'g,
    elements : 'g vector,
    size : int
  }

  (* Central primitive idempotent of semisimple `K[G]` with character degree and class-sum coordinates. *)
  type ('k, 'g) central_idempotent = {
    idempotent : ('k, 'g) elt,
    degree : int,
    classCoeffs : 'k vector
  }

  (* ---- Construction and inspection ---- *)

  (* `vectorGroupAlgebra bdg (rCtx, gCtx, elements)` constructs dense `R[G]` from finite group element list `elements`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `elements` is empty, missing identity, or exceeds `#maxGroupOrder bdg`.

     Equivalents: Magma V2.30 `GroupAlgebra` (`Vector` representation). *)
  val vectorGroupAlgebra : budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g vector -> ('r, 'g) t

  (* `fromGroupGenerators bdg (rCtx, gCtx, gens)` closes finite `<gens>` within `#maxGroupOrder bdg` to build dense `R[G]`.

     Returns `MathError.Undetermined` with partial element list if group closure exceeds `#maxGroupOrder bdg`.

     Equivalents: Magma V2.30 `GroupAlgebra`. *)
  val fromGroupGenerators :
      budget -> 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx * 'g list -> (('r, 'g) t, 'g list) MathError.decision

  (* `sparseGroupAlgebra (rCtx, gCtx)` constructs sparse `R[G]` for arbitrary (possibly large or infinite) groups.

     Equivalents: Magma V2.30 `GroupAlgebra` (`Terms` representation). *)
  val sparseGroupAlgebra : 'r RingCtx.ring_ctx * 'g RingCtx.group_ctx -> ('r, 'g) t

  (* `permGroupAlgebra bdg (rCtx, gens)` builds dense `R[G]` for finite permutation group `<gens>`.

     Raises: `MathError.Error` with `Domain`, `DimensionMismatch`, or `Budget`. *)
  val permGroupAlgebra : budget -> 'r RingCtx.ring_ctx * Perm.t list -> ('r, Perm.t) t

  (* `ringCtx ga` returns the coefficient `RingCtx.ring_ctx`. *)
  val ringCtx : ('r, 'g) t -> 'r RingCtx.ring_ctx

  (* `groupCtx ga` returns the underlying `RingCtx.group_ctx`. *)
  val groupCtx : ('r, 'g) t -> 'g RingCtx.group_ctx

  (* `repMode ga` returns `VectorRep` or `SparseRep`. *)
  val repMode : ('r, 'g) t -> rep_mode

  (* `groupOrderOpt ga` returns `SOME |G|` when `ga` carries a finite group order, else `NONE`. *)
  val groupOrderOpt : ('r, 'g) t -> IntInf.int option

  (* `groupElementsOpt ga` returns `SOME elems` for finite `VectorRep` algebras, else `NONE`. *)
  val groupElementsOpt : ('r, 'g) t -> 'g vector option

  (* ---- Element construction and arithmetic ---- *)

  (* `zero ga` returns `0` in `ga`. *)
  val zero : ('r, 'g) t -> ('r, 'g) elt

  (* `one ga` returns `1 * id_G` in `ga`. *)
  val one : ('r, 'g) t -> ('r, 'g) elt

  (* `fromGroupElt (ga, g)` embeds `g in G` as `1 * g` in `ga`.

     Raises: `MathError.Error` with `Domain` if `ga` is `VectorRep` and `g` is not among its elements. *)
  val fromGroupElt : ('r, 'g) t * 'g -> ('r, 'g) elt

  (* `fromScalar (ga, c)` embeds scalar `c * id_G` into `ga`. *)
  val fromScalar : ('r, 'g) t * 'r -> ('r, 'g) elt

  (* `fromTerms (ga, terms)` constructs `sum c_i * g_i`, combining duplicate group elements and dropping zeros. *)
  val fromTerms : ('r, 'g) t * ('g * 'r) list -> ('r, 'g) elt

  (* `toTerms (ga, x)` returns all nonzero `(g, c_g)` pairs in canonical order. *)
  val toTerms : ('r, 'g) t * ('r, 'g) elt -> ('g * 'r) list

  (* `fromVector (ga, coords)` builds an element of `VectorRep` `ga` from its coordinate vector.

     Raises: `MathError.Error` with `Domain` or `DimensionMismatch` if `ga` is sparse or length mismatches. *)
  val fromVector : ('r, 'g) t * 'r vector -> ('r, 'g) elt

  (* `toVectorOpt (ga, x)` returns `SOME coords` for `VectorRep` `ga`, or `NONE` for `SparseRep`. *)
  val toVectorOpt : ('r, 'g) t * ('r, 'g) elt -> 'r vector option

  (* `coeff (ga, x, g)` returns the coefficient of `g` in `x`. *)
  val coeff : ('r, 'g) t * ('r, 'g) elt * 'g -> 'r

  (* `support (ga, x)` returns the list of group elements having nonzero coefficient in `x`.

     Equivalents: Magma V2.30 `Support`. *)
  val support : ('r, 'g) t * ('r, 'g) elt -> 'g list

  (* `isZero (ga, x)` returns `true` iff `x = 0`. *)
  val isZero : ('r, 'g) t * ('r, 'g) elt -> bool

  (* `equal (ga, x, y)` tests element equality `x = y`. *)
  val equal : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> bool

  (* `add (ga, x, y)` computes `x + y`. *)
  val add : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt

  (* `sub (ga, x, y)` computes `x - y`. *)
  val sub : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt

  (* `neg (ga, x)` computes `-x`. *)
  val neg : ('r, 'g) t * ('r, 'g) elt -> ('r, 'g) elt

  (* `scale (ga, c, x)` computes `c * x`. *)
  val scale : ('r, 'g) t * 'r * ('r, 'g) elt -> ('r, 'g) elt

  (* `mul (ga, x, y)` computes convolution product `x * y` in `R[G]`. *)
  val mul : ('r, 'g) t * ('r, 'g) elt * ('r, 'g) elt -> ('r, 'g) elt

  (* `pow (ga, x, n)` computes `x^n` for `n >= 0`.

     Raises: `MathError.Error` with `Domain` if `n < 0`. *)
  val pow : ('r, 'g) t * ('r, 'g) elt * IntInf.int -> ('r, 'g) elt

  (* `involution (ga, x)` applies the canonical anti-involution `sum c_g * g |-> sum c_g * g^-1`.

     Equivalents: Magma V2.30 `Involution`. *)
  val involution : ('r, 'g) t * ('r, 'g) elt -> ('r, 'g) elt

  (* `augmentation (ga, x)` computes `eps(sum c_g * g) = sum c_g`.

     Equivalents: Magma V2.30 `Augmentation`. *)
  val augmentation : ('r, 'g) t * ('r, 'g) elt -> 'r

  (* `trace (ga, x)` returns the coefficient `c_{id}` of the group identity in `x`.

     Equivalents: Magma V2.30 `Trace` on `AlgGrp`. *)
  val trace : ('r, 'g) t * ('r, 'g) elt -> 'r

  (* `toString (ga, x)` formats `x` as a readable sum of group terms. *)
  val toString : ('r, 'g) t * ('r, 'g) elt -> string

  (* ---- Augmentation ideal, class sums, center, and character idempotents ---- *)

  (* `augmentationIdealBasis ga` returns `{g - 1 : g in G \ {1}}` for finite `VectorRep` `ga`.

     Raises: `MathError.Error` with `Domain` if `ga` is not a finite `VectorRep` algebra.

     Equivalents: Magma V2.30 `AugmentationIdeal`. *)
  val augmentationIdealBasis : ('r, 'g) t -> ('r, 'g) elt list

  (* `rightMulMatrix (ga, x)` returns the `|G| x |G|` matrix of right multiplication by `x` on `VectorRep` `ga`.

     Raises: `MathError.Error` with `Domain` if `ga` is not `VectorRep`. *)
  val rightMulMatrix : ('r, 'g) t * ('r, 'g) elt -> 'r MatCtx.mat

  (* `toMulTables ga` returns the `|G|` right-multiplication matrices of `VectorRep` `ga`.

     Raises: `MathError.Error` with `Domain` if `ga` is not `VectorRep`. *)
  val toMulTables : ('r, 'g) t -> 'r MatCtx.mat vector

  (* `conjugacyClasses ga` partitions the finite group of `VectorRep` `ga` into conjugacy classes.

     Raises: `MathError.Error` with `Domain` if `ga` is not `VectorRep`. *)
  val conjugacyClasses : ('r, 'g) t -> 'g conj_class vector

  (* `classSums ga` returns the conjugacy class sums `K_0, ..., K_{c-1}` spanning `Z(R[G])`.

     Raises: `MathError.Error` with `Domain` if `ga` is not `VectorRep`.

     Equivalents: Magma V2.30 `Centre`, `ClassSum`. *)
  val classSums : ('r, 'g) t -> ('r, 'g) elt vector

  (* `classMultiplicationMatrix (ga, i)` computes the integer matrix `M_i` where `K_i * K_j = sum_k (M_i)_{j, k} K_k`.

     Raises: `MathError.Error` with `Domain` if `ga` is not `VectorRep` or `i` is out of range. *)
  val classMultiplicationMatrix : ('r, 'g) t * int -> IntInf.int MatCtx.mat

  (* `isSemisimple fCtx ga` tests Maschke's criterion `char(K) = 0` or `char(K)` does not divide `|G|`.

     Raises: `MathError.Error` with `Domain` if `ga` is not finite. *)
  val isSemisimple : 'k RingCtx.field_ctx -> ('k, 'g) t -> bool

  (* `centralPrimitiveIdempotents bdg fCtx factorPoly ga` computes orthogonal central primitive idempotents of semisimple `K[G]`.

     Raises: `MathError.Error` with `Domain` if `ga` is not finite or not semisimple over `fCtx`.

     Equivalents: Magma V2.30 `CentralIdempotents`. *)
  val centralPrimitiveIdempotents :
      budget -> 'k RingCtx.field_ctx -> ('k PolyCtx.poly -> ('k PolyCtx.poly * int) list)
      -> ('k, 'g) t -> ('k, 'g) central_idempotent list

  (* `centralIdempotentFromChar fCtx (ga, deg, charFn)` forms `e_chi = (deg / |G|) * sum_{g in G} charFn(g^-1) * g`.

     Raises: `MathError.Error` with `Domain` or `DivByZero` if `ga` is not finite or `|G| = 0` in `fCtx`. *)
  val centralIdempotentFromChar : 'k RingCtx.field_ctx -> ('k, 'g) t * int * ('g -> 'k) -> ('k, 'g) elt

  (* `algebraCtx ga` exposes `ga` as a first-class `RingCtx.algebra_ctx`. *)
  val algebraCtx : ('r, 'g) t -> ('r, ('r, 'g) elt) RingCtx.algebra_ctx
end
