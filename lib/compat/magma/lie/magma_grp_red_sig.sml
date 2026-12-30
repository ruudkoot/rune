(* Typed Magma V2.30 reductive algebraic group compatibility facade (`H76`:
   `MagmaGrpRed`, new in V2.29), wrapping `REDUCTIVE_GROUP`.

   Area: Mathematics

   Equivalents: Magma V2.30 `H76` (`Reductive Groups`), `ReductiveGroup`,
   `RootDatum`, `CartanName`, `ConnectedComponent`, `ComponentGroup`,
   `SplittingField`, `MaximalTorus`, `IsSplit`, `IsQuasiSplit`, `IsReductive`,
   `IsSemisimple`, `LieAlgebra`, `GroupOfLieType`. *)
signature MAGMA_GRP_RED =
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

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_dtm

  (* Reductive group handle (`REDUCTIVE_GROUP.t`, refined via `where type`). *)
  type 'k grp

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Group of Lie type handle (`GROUP_OF_LIE_TYPE.t`, refined via `where type`). *)
  type 'k grp_lie

  (* Algebraic torus descriptor matching `REDUCTIVE_GROUP.torus`. *)
  type 'k torus = {
    rank : int,
    isSplit : bool,
    basisMatrices : 'k MatCtx.mat list,
    splittingPolyOpt : 'k PolyCtx.poly option
  }

  (* Splitting field descriptor matching `REDUCTIVE_GROUP.splitting_field_info`. *)
  type 'k splitting_field_info = {
    degree : int,
    definingPoly : 'k PolyCtx.poly,
    isAlreadySplit : bool,
    galoisOrder : int
  }

  (* Galois inner-form classification handle (`REDUCTIVE_GROUP.inner_form_class`, refined via `where type`). *)
  type 'k inner_form_class

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Construction and structural queries ---- *)

  (* `ReductiveGroup bdg (ctx, rd)` constructs the split or quasi-split reductive group for root datum `rd`.

     Equivalents: Magma V2.30 `ReductiveGroup`. *)
  val ReductiveGroup : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k grp

  (* `GeneralLinearGroup (ctx, n)` constructs `GL_n` over `ctx`. *)
  val GeneralLinearGroup : 'k RingCtx.field_ctx * int -> 'k grp

  (* `SpecialLinearGroup (ctx, n)` constructs `SL_n` over `ctx`. *)
  val SpecialLinearGroup : 'k RingCtx.field_ctx * int -> 'k grp

  (* `SymplecticGroup (ctx, twoN)` constructs `Sp_{2n}` over `ctx`. *)
  val SymplecticGroup : 'k RingCtx.field_ctx * int -> 'k grp

  (* `OrthogonalGroup (ctx, ps)` constructs `O(V, Q)` from orthogonal `PolarSpace.t`. *)
  val OrthogonalGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp

  (* `SpecialOrthogonalGroup (ctx, ps)` constructs `SO(V, Q)` from orthogonal `PolarSpace.t`. *)
  val SpecialOrthogonalGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp

  (* `UnitaryGroup (ctx, ps)` constructs `U(V, H)` from Hermitian `PolarSpace.t`. *)
  val UnitaryGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp

  (* `SpecialUnitaryGroup (ctx, ps)` constructs `SU(V, H)` from Hermitian `PolarSpace.t`. *)
  val SpecialUnitaryGroup : 'k RingCtx.field_ctx * 'k PolarSpace.t -> 'k grp

  (* `InnerFormFromQuaternion bdg (ctx, (a, b), n)` builds inner form `SL_n(D)` from quaternion algebra `(a, b)_K`. *)
  val InnerFormFromQuaternion : budget -> 'k RingCtx.field_ctx * ('k * 'k) * int -> 'k grp

  (* `Dimension g` returns the algebraic group dimension `dim g`. *)
  val Dimension : 'k grp -> int

  (* `Rank g` returns the absolute reductive rank of `g`. *)
  val Rank : 'k grp -> int

  (* `SemisimpleRank g` returns the semisimple rank of `[G^0, G^0]`. *)
  val SemisimpleRank : 'k grp -> int

  (* `RelativeRank g` returns the `K`-split rank of `g`. *)
  val RelativeRank : 'k grp -> int

  (* `IsConnected g` tests whether `g = G^0`. *)
  val IsConnected : 'k grp -> bool

  (* `ComponentGroup g` returns `G / G^0` as an `AbelianGroup.t`. *)
  val ComponentGroup : 'k grp -> AbelianGroup.t

  (* `ConnectedComponent g` returns the identity component `G^0` of `g`. *)
  val ConnectedComponent : 'k grp -> 'k grp

  (* `IsReductive g` tests whether `g` is reductive. *)
  val IsReductive : 'k grp -> bool

  (* `IsSemisimple g` tests whether `g` is semisimple. *)
  val IsSemisimple : 'k grp -> bool

  (* `IsSplit g` tests whether `g` is split over its base field. *)
  val IsSplit : 'k grp -> bool

  (* `IsQuasiSplit g` tests whether `g` is quasi-split over its base field. *)
  val IsQuasiSplit : 'k grp -> bool

  (* `RootDatum bdg g` returns the root datum of `G^0`. *)
  val RootDatum : budget -> 'k grp -> root_dtm

  (* `CartanName bdg g` returns the canonical Cartan name string of `G^0`. *)
  val CartanName : budget -> 'k grp -> string

  (* `SplittingField bdg g` computes the minimal splitting field descriptor of `g`. *)
  val SplittingField : budget -> 'k grp -> 'k splitting_field_info

  (* `MaximalTorus bdg g` computes a maximal `K`-torus of `g`. *)
  val MaximalTorus : budget -> 'k grp -> 'k torus

  (* `MaximalSplitTorus bdg g` computes a maximal `K`-split torus of `g`. *)
  val MaximalSplitTorus : budget -> 'k grp -> 'k torus

  (* `InnerFormInvariants bdg g` returns the Galois cohomology / quaternion-algebra and Tits-index invariants of `g`. *)
  val InnerFormInvariants : budget -> 'k grp -> 'k inner_form_class

  (* `LieAlgebra bdg g` returns the tangent Lie algebra `Lie(g)`. *)
  val LieAlgebra : budget -> 'k grp -> 'k lie_alg

  (* `GroupOfLieType bdg g` returns `SOME G_lie` when `g` is split or quasi-split connected, else `NONE`. *)
  val GroupOfLieType : budget -> 'k grp -> 'k grp_lie option
end
