(* Typed Magma V2.30 unified Lie-theory facade (`H104`: `MagmaLie`), wrapping
   `LIE` for cross-conversions across Cartan systems, root systems, root data,
   Coxeter/reflection groups, Lie algebras, groups of Lie type, and reductive
   groups.

   Area: Mathematics

   Equivalents: Magma V2.30 `H104` (`Introduction to Lie Theory`),
   `CartanName`, `RootSystem`, `RootDatum`, `CoxeterGroup`, `WeylGroup`,
   `ReflectionGroup`, `LieAlgebra`, `GroupOfLieType`, `ReductiveGroup`, `Dual`. *)
signature MAGMA_LIE =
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

  (* Coxeter/Cartan system handle (`CARTAN.t`, refined via `where type`). *)
  type cartan

  (* Root system handle (`ROOT_SYS.t`, refined via `where type`). *)
  type root_sys

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_dtm

  (* Isogeny specification handle (`ROOT_DATUM.isogeny_type`, refined via `where type`). *)
  type isogeny_type

  (* Coxeter/Weyl group handle (`COXETER_GROUP.t`, refined via `where type`). *)
  type coxeter_grp

  (* Reflection group handle (`REFLECTION_GROUP.t`, refined via `where type`). *)
  type reflection_grp

  (* Lie algebra handle (`LIE_ALG.t`, refined via `where type`). *)
  type 'k lie_alg

  (* Group of Lie type handle (`GROUP_OF_LIE_TYPE.t`, refined via `where type`). *)
  type 'k grp_lie

  (* Reductive algebraic group handle (`REDUCTIVE_GROUP.t`, refined via `where type`). *)
  type 'k reductive_grp

  (* Unified Lie bundle handle (`LIE.lie_bundle`, refined via `where type`). *)
  type 'k lie_bundle

  (* Default Lie-theory resource budget. *)
  val DefaultBudget : budget

  (* ---- Unified construction and cross-conversions ---- *)

  (* `LieBundle bdg (ctx, name, isog)` builds a coherent bundle of all Lie structures for `name` over `ctx`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val LieBundle : budget -> 'k RingCtx.field_ctx * string * isogeny_type -> 'k lie_bundle

  (* `RootSystemOfCartan bdg c` converts finite `c` to its `ROOT_SYS.t`. *)
  val RootSystemOfCartan : budget -> cartan -> root_sys

  (* `RootDatumOfCartan bdg (c, isog)` converts finite crystallographic `c` to a `ROOT_DATUM.t`. *)
  val RootDatumOfCartan : budget -> cartan * isogeny_type -> root_dtm

  (* `RootDatumOfRootSystem bdg (rs, isog)` upgrades crystallographic `rs` to a `ROOT_DATUM.t`. *)
  val RootDatumOfRootSystem : budget -> root_sys * isogeny_type -> root_dtm

  (* `RootSystemOfRootDatum rd` extracts the `ROOT_SYS.t` of `rd`. *)
  val RootSystemOfRootDatum : root_dtm -> root_sys

  (* `WeylGroupOfRootSystem bdg rs` builds the Weyl/Coxeter group of `rs`. *)
  val WeylGroupOfRootSystem : budget -> root_sys -> coxeter_grp

  (* `WeylGroupOfRootDatum bdg rd` builds the Weyl group of `rd`. *)
  val WeylGroupOfRootDatum : budget -> root_dtm -> coxeter_grp

  (* `ReflectionGroupOfRootSystem bdg rs` builds the real reflection group of `rs`. *)
  val ReflectionGroupOfRootSystem : budget -> root_sys -> reflection_grp

  (* `LieAlgebraOfRootDatum bdg (ctx, rd)` builds the split Chevalley Lie algebra of `rd` over `ctx`. *)
  val LieAlgebraOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k lie_alg

  (* `GroupOfLieTypeOfRootDatum bdg (ctx, rd)` builds the split Chevalley group of Lie type `G(rd, ctx)`. *)
  val GroupOfLieTypeOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k grp_lie

  (* `ReductiveGroupOfRootDatum bdg (ctx, rd)` builds the reductive algebraic group of `rd` over `ctx`. *)
  val ReductiveGroupOfRootDatum : budget -> 'k RingCtx.field_ctx * root_dtm -> 'k reductive_grp

  (* `RootDatumOfLieAlgebra bdg l` extracts or classifies the root datum of split reductive `l`, else `NONE`. *)
  val RootDatumOfLieAlgebra : budget -> 'k lie_alg -> root_dtm option

  (* `RootDatumOfGroupOfLieType g` extracts the root datum of `g`. *)
  val RootDatumOfGroupOfLieType : 'k grp_lie -> root_dtm

  (* `RootDatumOfReductiveGroup bdg g` extracts the root datum of reductive group `g`. *)
  val RootDatumOfReductiveGroup : budget -> 'k reductive_grp -> root_dtm

  (* `LieAlgebraOfGroupOfLieType bdg g` constructs the Chevalley Lie algebra of `g`. *)
  val LieAlgebraOfGroupOfLieType : budget -> 'k grp_lie -> 'k lie_alg

  (* `LieAlgebraOfReductiveGroup bdg g` constructs the tangent Lie algebra of reductive group `g`. *)
  val LieAlgebraOfReductiveGroup : budget -> 'k reductive_grp -> 'k lie_alg

  (* `DualRootSystem rs` returns the dual root system of `rs`. *)
  val DualRootSystem : root_sys -> root_sys

  (* `DualRootDatum rd` returns the Langlands dual root datum of `rd`. *)
  val DualRootDatum : root_dtm -> root_dtm
end
