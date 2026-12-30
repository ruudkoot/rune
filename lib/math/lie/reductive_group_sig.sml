(* Linear algebraic reductive groups over arbitrary exact fields (`H76`, new in
   Magma V2.29).

   Covers classical symplectic, orthogonal, special orthogonal, unitary, special
   unitary, general/special linear, toral, and inner/outer forms over arbitrary
   `'k RingCtx.field_ctx`, including connected component `G^0`, root datum and
   Cartan name, splitting field, maximal and maximal split tori, Tits index, and
   inner-form classification via Galois cohomology and quaternion algebras.

   Area: Mathematics

   Equivalents: Magma V2.30 `H76` (`Reductive Groups`), `ReductiveGroup`,
   `RootDatum`, `CartanName`, `ConnectedComponent`, `ComponentGroup`,
   `SplittingField`, `MaximalTorus`, `IsSplit`, `IsQuasiSplit`, `IsReductive`,
   `IsSemisimple`, `LieAlgebra`, `GroupOfLieType`. *)
signature REDUCTIVE_GROUP =
sig
  (* ---- Types ---- *)

  (* Explicit Lie-theory resource budget matching `LIE_BUDGET.t`. *)
  type budget = {
    math : MathBudget.t,
    maxLieDim : int,
    maxRoots : int,
    maxWeylOrder : int,
    maxPbwDegree : int,
    maxWeightDim : int,
    maxKlLength : int,
    maxKmHeight : int
  }

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Group of Lie type handle (`GROUP_OF_LIE_TYPE.t`, refined via `where type`). *)
  type 'k grp_lie

  (* Classical or exceptional algebraic family of a linear reductive group. *)
  datatype form_family =
      GeneralLinear            (* General linear group `GL_n`. *)
    | SpecialLinear            (* Special linear group `SL_n` (or inner form `SL_n(D)`). *)
    | Symplectic               (* Symplectic group `Sp_{2n}`. *)
    | Orthogonal               (* Full orthogonal group `O(V, Q)` (disconnected, `G/G^0 = Z/2Z`). *)
    | SpecialOrthogonal        (* Special orthogonal group `SO(V, Q)`. *)
    | Unitary                  (* Unitary group `U(V, H)`. *)
    | SpecialUnitary           (* Special unitary group `SU(V, H)`. *)
    | Torus                    (* Algebraic torus `G_m^r` or non-split torus. *)
    | ExceptionalForm of string (* Exceptional algebraic group form named by Cartan type (`G2`, `F4`, `E6..E8`). *)
    | CustomReductive          (* General linear reductive group from root datum or direct product. *)

  (* Galois descent form classification relative to the split Chevalley form. *)
  datatype form_twist =
      SplitForm   (* Split algebraic group over the base field `K`. *)
    | InnerForm   (* Inner `K`-form (trivial `*`-action on Dynkin diagram, classified by `H^1(K, G_ad)`). *)
    | OuterForm   (* Outer `K`-form (non-trivial Galois `*`-action on the Dynkin diagram). *)

  (* Algebraic torus `T <= G` given by rank, splitting status, and commuting basis matrices. *)
  type 'k torus = {
    rank : int,
    isSplit : bool,
    basisMatrices : 'k MatCtx.mat list,
    splittingPolyOpt : 'k PolyCtx.poly option
  }

  (* Minimal splitting field descriptor `L / K` over which `G_L` becomes split. *)
  type 'k splitting_field_info = {
    degree : int,
    definingPoly : 'k PolyCtx.poly,
    isAlreadySplit : bool,
    galoisOrder : int
  }

  (* Tits index describing the `K`-anisotropic kernel and distinguished simple-root orbits. *)
  type tits_index = {
    anisotropicRank : int,
    relativeRank : int,
    distinguishedOrbits : int list list
  }

  (* Galois cohomology and quaternion-algebra invariants classifying an inner or outer form. *)
  type 'k inner_form_class = {
    twist : form_twist,
    quaternionInvariants : ('k * 'k) list,
    titsIndex : tits_index,
    brauerOrder : int
  }

  (* Immutable linear algebraic reductive group `G <= GL_n` over `'k RingCtx.field_ctx`. *)
  type 'k t

  (* ---- Construction ---- *)

  (* `generalLinear (ctx, n)` constructs `GL_n` over field `ctx` (`n >= 1`).

     Raises: `MathError.Error` with `Domain` if `n < 1`. *)
  val generalLinear : 'k RingCtx.field_ctx * int -> 'k t

  (* `specialLinear (ctx, n)` constructs `SL_n` over field `ctx` (`n >= 2`).

     Raises: `MathError.Error` with `Domain` if `n < 2`. *)
  val specialLinear : 'k RingCtx.field_ctx * int -> 'k t

  (* `symplectic (ctx, twoN)` constructs `Sp_{2n}` over field `ctx` for even `twoN >= 2`.

     Raises: `MathError.Error` with `Domain` if `twoN < 2` or odd. *)
  val symplectic : 'k RingCtx.field_ctx * int -> 'k t

  (* `orthogonal (ctx, ps)` constructs full orthogonal group `O(V, Q)` from non-degenerate orthogonal `PolarSpace.t`.

     Raises: `MathError.Error` with `Domain` if `ps` is degenerate or not orthogonal. *)
  val orthogonal : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t

  (* `specialOrthogonal (ctx, ps)` constructs connected `SO(V, Q)` from non-degenerate orthogonal `PolarSpace.t`.

     Raises: `MathError.Error` with `Domain` if `ps` is degenerate or not orthogonal. *)
  val specialOrthogonal : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t

  (* `unitary (ctx, ps)` constructs unitary group `U(V, H)` from non-degenerate Hermitian `PolarSpace.t`.

     Raises: `MathError.Error` with `Domain` if `ps` is degenerate or not unitary. *)
  val unitary : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t

  (* `specialUnitary (ctx, ps)` constructs `SU(V, H)` from non-degenerate Hermitian `PolarSpace.t`.

     Raises: `MathError.Error` with `Domain` if `ps` is degenerate or not unitary. *)
  val specialUnitary : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k t

  (* `fromPolarForm (ps, {special})` builds the isometry (or special isometry) reductive group preserving non-degenerate `ps`.

     Raises: `MathError.Error` with `Domain` if `ps` is degenerate. *)
  val fromPolarForm : 'k PolarSpace.t * {special : bool} -> 'k t

  (* `fromRootDatum bdg (ctx, rd)` constructs the split or quasi-split reductive algebraic group with root datum `rd`.

     Raises: `MathError.Error` with `Domain` or `Budget`.

     Equivalents: Magma V2.30 `ReductiveGroup`. *)
  val fromRootDatum : budget -> 'k RingCtx.field_ctx * root_datum -> 'k t

  (* `fromQuaternionInnerForm bdg (ctx, (a, b), n)` constructs the inner form `SL_n(D)` of type `1A_{2n-1}` from quaternion algebra `(a, b)_K`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `a = 0`, `b = 0`, or `n < 1`. *)
  val fromQuaternionInnerForm : budget -> 'k RingCtx.field_ctx * ('k * 'k) * int -> 'k t

  (* `torus (ctx, r)` constructs the `r`-dimensional split algebraic torus `G_m^r` over `ctx`.

     Raises: `MathError.Error` with `Domain` if `r < 0`. *)
  val torus : 'k RingCtx.field_ctx * int -> 'k t

  (* `directProduct (g1, g2)` constructs the algebraic direct product `g1 x g2`.

     Raises: `MathError.Error` with `RingMismatch` if fields differ. *)
  val directProduct : 'k t * 'k t -> 'k t

  (* ---- Structural invariants, connected component, tori, and Galois forms ---- *)

  (* `field g` returns the base `RingCtx.field_ctx` of `g`. *)
  val field : 'k t -> 'k RingCtx.field_ctx

  (* `family g` returns the `form_family` classification of `g`. *)
  val family : 'k t -> form_family

  (* `degree g` returns the ambient matrix representation degree `n` (`G <= GL_n`). *)
  val degree : 'k t -> int

  (* `dimension g` returns the algebraic variety dimension `dim G`. *)
  val dimension : 'k t -> int

  (* `rank g` returns the absolute reductive rank (dimension of a maximal torus). *)
  val rank : 'k t -> int

  (* `semisimpleRank g` returns the rank of the derived semisimple subgroup `[G^0, G^0]`. *)
  val semisimpleRank : 'k t -> int

  (* `relativeRank g` returns the `K`-split rank (dimension of a maximal `K`-split torus). *)
  val relativeRank : 'k t -> int

  (* `isConnected g` returns `true` iff `G = G^0` (`false` for full orthogonal `O(V, Q)`). *)
  val isConnected : 'k t -> bool

  (* `componentGroup g` returns the finite component group `G / G^0` as an `AbelianGroup.t`.

     Equivalents: Magma V2.30 `ComponentGroup`. *)
  val componentGroup : 'k t -> AbelianGroup.t

  (* `connectedComponent g` returns the identity connected component `G^0` of `g`.

     Equivalents: Magma V2.30 `ConnectedComponent`. *)
  val connectedComponent : 'k t -> 'k t

  (* `isReductive g` returns `true` iff the unipotent radical of `G^0` is trivial.

     Equivalents: Magma V2.30 `IsReductive`. *)
  val isReductive : 'k t -> bool

  (* `isSemisimple g` returns `true` iff `G^0` has zero-dimensional radical torus.

     Equivalents: Magma V2.30 `IsSemisimple`. *)
  val isSemisimple : 'k t -> bool

  (* `isSimple g` returns `true` iff `G^0` is almost simple (irreducible root datum and zero radical torus). *)
  val isSimple : 'k t -> bool

  (* `isSplit g` returns `true` iff `g` contains a maximal torus that is split over `field g`.

     Equivalents: Magma V2.30 `IsSplit`. *)
  val isSplit : 'k t -> bool

  (* `isQuasiSplit g` returns `true` iff `g` possesses a Borel subgroup defined over `field g`.

     Equivalents: Magma V2.30 `IsQuasiSplit`. *)
  val isQuasiSplit : 'k t -> bool

  (* `formTwist g` classifies `g` as `SplitForm`, `InnerForm`, or `OuterForm`. *)
  val formTwist : 'k t -> form_twist

  (* `rootDatum bdg g` computes the root datum of `G^0` (over its splitting field).

     Equivalents: Magma V2.30 `RootDatum`. *)
  val rootDatum : budget -> 'k t -> root_datum

  (* `cartanName bdg g` returns the canonical `CARTAN.cartan_name` of `G^0`.

     Equivalents: Magma V2.30 `CartanName`. *)
  val cartanName : budget -> 'k t -> cartan_name

  (* `splittingField bdg g` computes minimal splitting field metadata `L / K` for `g`.

     Equivalents: Magma V2.30 `SplittingField`. *)
  val splittingField : budget -> 'k t -> 'k splitting_field_info

  (* `maximalTorus bdg g` computes a maximal `K`-torus of `g`.

     Equivalents: Magma V2.30 `MaximalTorus`. *)
  val maximalTorus : budget -> 'k t -> 'k torus

  (* `maximalSplitTorus bdg g` computes a maximal `K`-split torus of `g`. *)
  val maximalSplitTorus : budget -> 'k t -> 'k torus

  (* `innerFormClass bdg g` computes the Tits index, Brauer order, and quaternion-algebra invariants of `g`. *)
  val innerFormClass : budget -> 'k t -> 'k inner_form_class

  (* `radicalTorus g` returns the connected central radical torus `Z(G^0)^0`. *)
  val radicalTorus : 'k t -> 'k t

  (* `derivedSubgroup bdg g` returns the semisimple derived subgroup `[G^0, G^0]`. *)
  val derivedSubgroup : budget -> 'k t -> 'k t

  (* `lieAlgebra bdg g` constructs the tangent Lie algebra `Lie(G)` over `field g`.

     Equivalents: Magma V2.30 `LieAlgebra`. *)
  val lieAlgebra : budget -> 'k t -> 'k lie_alg

  (* `toGroupOfLieTypeOpt bdg g` converts split or quasi-split connected `g` to a `GROUP_OF_LIE_TYPE.t`, else `NONE`.

     Equivalents: Magma V2.30 `GroupOfLieType`. *)
  val toGroupOfLieTypeOpt : budget -> 'k t -> 'k grp_lie option

  (* `isElement (g, mat)` checks whether matrix `mat` satisfies the defining polynomial equations of `g`. *)
  val isElement : 'k t * 'k MatCtx.mat -> bool
end
