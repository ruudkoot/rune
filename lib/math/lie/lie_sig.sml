(* Unified Lie theory architecture and cross-conversions (`H104`) linking
   `CARTAN`, `ROOT_SYS`, `ROOT_DATUM`, `COXETER_GROUP`, `REFLECTION_GROUP`,
   `LIE_ALG`, `GROUP_OF_LIE_TYPE`, and `REDUCTIVE_GROUP`.

   Provides single-step bundle construction from a Cartan name or root datum
   and canonical conversions across all eight Lie-theoretic structures.

   Area: Mathematics

   Equivalents: Magma V2.30 `H104` (`Introduction to Lie Theory`),
   `CartanName`, `RootSystem`, `RootDatum`, `CoxeterGroup`, `WeylGroup`,
   `ReflectionGroup`, `LieAlgebra`, `GroupOfLieType`, `ReductiveGroup`; GAP
   4.12.1 `SimpleLieAlgebra`. *)
signature LIE =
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

  (* Canonical Cartan name handle (`CARTAN.cartan_name`, refined via `where type`). *)
  type cartan_name

  (* Root system handle (`ROOT_SYS.t`, refined via `where type`). *)
  type root_sys

  (* Root datum handle (`ROOT_DATUM.t`, refined via `where type`). *)
  type root_datum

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

  (* Coherent bundle of all primary Lie-theoretic objects attached to one split root datum over `K`. *)
  type 'k lie_bundle = {
    name : cartan_name,
    cartan : cartan,
    rootSys : root_sys,
    rootDatum : root_datum,
    weylGroup : coxeter_grp,
    lieAlg : 'k lie_alg,
    groupOfLieType : 'k grp_lie,
    reductiveGroup : 'k reductive_grp
  }

  (* ---- Unified bundle construction ---- *)

  (* `bundleFromName bdg (ctx, name, isog)` builds a synchronized `lie_bundle` for split crystallographic `name` over `ctx`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val bundleFromName : budget -> 'k RingCtx.field_ctx * string * isogeny_type -> 'k lie_bundle

  (* `bundleFromRootDatum bdg (ctx, rd)` builds a synchronized `lie_bundle` from split root datum `rd` over `ctx`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val bundleFromRootDatum : budget -> 'k RingCtx.field_ctx * root_datum -> 'k lie_bundle

  (* ---- Cross-conversions across Lie structures ---- *)

  (* `cartanToRootSys bdg c` converts finite Coxeter/Cartan system `c` to its `ROOT_SYS.t`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `c` is infinite. *)
  val cartanToRootSys : budget -> cartan -> root_sys

  (* `cartanToRootDatum bdg (c, isog)` converts finite crystallographic `c` to a `ROOT_DATUM.t` with isogeny `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget`. *)
  val cartanToRootDatum : budget -> cartan * isogeny_type -> root_datum

  (* `cartanToCoxeter bdg c` converts Coxeter/Cartan system `c` to its `COXETER_GROUP.t`. *)
  val cartanToCoxeter : budget -> cartan -> coxeter_grp

  (* `rootSysToCartan rs` extracts the underlying `CARTAN.t` of root system `rs`. *)
  val rootSysToCartan : root_sys -> cartan

  (* `rootSysToRootDatum bdg (rs, isog)` upgrades crystallographic root system `rs` to a `ROOT_DATUM.t` with isogeny `isog`.

     Raises: `MathError.Error` with `Domain` or `Budget` if `rs` is non-crystallographic. *)
  val rootSysToRootDatum : budget -> root_sys * isogeny_type -> root_datum

  (* `rootSysToCoxeter bdg rs` constructs the Coxeter/Weyl group of root system `rs`. *)
  val rootSysToCoxeter : budget -> root_sys -> coxeter_grp

  (* `rootSysToReflection bdg rs` constructs the real finite reflection group of root system `rs`. *)
  val rootSysToReflection : budget -> root_sys -> reflection_grp

  (* `rootDatumToCartan rd` extracts the `CARTAN.t` system of root datum `rd`. *)
  val rootDatumToCartan : root_datum -> cartan

  (* `rootDatumToRootSys rd` extracts the underlying `ROOT_SYS.t` of root datum `rd`. *)
  val rootDatumToRootSys : root_datum -> root_sys

  (* `rootDatumToCoxeter bdg rd` constructs the Weyl group of root datum `rd`. *)
  val rootDatumToCoxeter : budget -> root_datum -> coxeter_grp

  (* `rootDatumToLieAlg bdg (ctx, rd)` builds the split Chevalley Lie algebra of `rd` over `ctx`. *)
  val rootDatumToLieAlg : budget -> 'k RingCtx.field_ctx * root_datum -> 'k lie_alg

  (* `rootDatumToGroupOfLieType bdg (ctx, rd)` builds the split Chevalley group of Lie type `G(rd, ctx)`. *)
  val rootDatumToGroupOfLieType : budget -> 'k RingCtx.field_ctx * root_datum -> 'k grp_lie

  (* `rootDatumToReductiveGroup bdg (ctx, rd)` builds the reductive algebraic group of `rd` over `ctx`. *)
  val rootDatumToReductiveGroup : budget -> 'k RingCtx.field_ctx * root_datum -> 'k reductive_grp

  (* `coxeterToCartan w` extracts the `CARTAN.t` system of Coxeter group `w`. *)
  val coxeterToCartan : coxeter_grp -> cartan

  (* `coxeterToRootSysOpt bdg w` converts finite Coxeter group `w` to its `ROOT_SYS.t`, or `NONE` if infinite. *)
  val coxeterToRootSysOpt : budget -> coxeter_grp -> root_sys option

  (* `coxeterToReflectionOpt bdg w` converts finite Coxeter group `w` to its `REFLECTION_GROUP.t`, or `NONE` if infinite. *)
  val coxeterToReflectionOpt : budget -> coxeter_grp -> reflection_grp option

  (* `lieAlgToRootDatumOpt bdg l` extracts or classifies the root datum of split reductive Lie algebra `l`, else `NONE`. *)
  val lieAlgToRootDatumOpt : budget -> 'k lie_alg -> root_datum option

  (* `groupOfLieTypeToRootDatum g` extracts the `ROOT_DATUM.t` of group of Lie type `g`. *)
  val groupOfLieTypeToRootDatum : 'k grp_lie -> root_datum

  (* `groupOfLieTypeToLieAlg bdg g` builds the Chevalley Lie algebra associated with group of Lie type `g`. *)
  val groupOfLieTypeToLieAlg : budget -> 'k grp_lie -> 'k lie_alg

  (* `reductiveGroupToRootDatum bdg g` extracts the `ROOT_DATUM.t` of reductive group `g`. *)
  val reductiveGroupToRootDatum : budget -> 'k reductive_grp -> root_datum

  (* `reductiveGroupToLieAlg bdg g` constructs the tangent Lie algebra `Lie(g)` of reductive group `g`. *)
  val reductiveGroupToLieAlg : budget -> 'k reductive_grp -> 'k lie_alg

  (* `reductiveGroupToGroupOfLieTypeOpt bdg g` converts split or quasi-split connected `g` to `GROUP_OF_LIE_TYPE.t`, else `NONE`. *)
  val reductiveGroupToGroupOfLieTypeOpt : budget -> 'k reductive_grp -> 'k grp_lie option

  (* `dualRootSys rs` returns the dual root system of `rs`. *)
  val dualRootSys : root_sys -> root_sys

  (* `dualRootDatum rd` returns the Langlands dual root datum of `rd`. *)
  val dualRootDatum : root_datum -> root_datum
end
