(* Unified Lie theory architecture and cross-conversions (`H104`) linking
   `CARTAN`, `ROOT_SYS`, `ROOT_DATUM`, `COXETER_GROUP`, `REFLECTION_GROUP`,
   `LIE_ALG`, `GROUP_OF_LIE_TYPE`, and `REDUCTIVE_GROUP`.

   Provides synchronized single-step bundle construction from a Cartan name or
   root datum and all 23 canonical cross-conversions across the eight Lie
   theory structures, including Langlands duality and `LieStruct`-backed root
   datum recovery from stripped split reductive Lie algebras.

   Pure SML '97 with zero primitives, zero mutable refs, zero top-level `open`, zero
   non-ASCII bytes, and zero `io`.

   Implements: LIE where type cartan = Cartan.t and type cartan_name = Cartan.cartan_name and type root_sys = RootSys.t and type root_datum = RootDatum.t and type isogeny_type = RootDatum.isogeny_type and type coxeter_grp = CoxeterGroup.t and type reflection_grp = ReflectionGroup.t and type 'k lie_alg = 'k LieAlg.t and type 'k grp_lie = 'k GroupOfLieType.t and type 'k reductive_grp = 'k ReductiveGroup.t *)
structure Lie :>
  LIE
    where type cartan = Cartan.t
    and type cartan_name = Cartan.cartan_name
    and type root_sys = RootSys.t
    and type root_datum = RootDatum.t
    and type isogeny_type = RootDatum.isogeny_type
    and type coxeter_grp = CoxeterGroup.t
    and type reflection_grp = ReflectionGroup.t
    and type 'k lie_alg = 'k LieAlg.t
    and type 'k grp_lie = 'k GroupOfLieType.t
    and type 'k reductive_grp = 'k ReductiveGroup.t =
struct
  structure E = MathError
  structure RC = RingCtx

  (* ---- Public types ---- *)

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

  type cartan = Cartan.t
  type cartan_name = Cartan.cartan_name
  type root_sys = RootSys.t
  type root_datum = RootDatum.t
  type isogeny_type = RootDatum.isogeny_type
  type coxeter_grp = CoxeterGroup.t
  type reflection_grp = ReflectionGroup.t
  type 'k lie_alg = 'k LieAlg.t
  type 'k grp_lie = 'k GroupOfLieType.t
  type 'k reductive_grp = 'k ReductiveGroup.t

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

  fun bundleFromRootDatum (bdg : budget) (ctx : 'k RC.field_ctx, rd : root_datum) : 'k lie_bundle =
    if not (RootDatum.isSplit rd) then
      E.raiseError (E.Domain, "Lie.bundleFromRootDatum", "bundle requires a split root datum")
    else if not (RootDatum.isReduced rd) then
      E.raiseError (E.Domain, "Lie.bundleFromRootDatum", "bundle requires a reduced root datum")
    else
      let
        val cname = RootDatum.cartanName rd
        val c = RootDatum.cartan rd
        val rs = RootDatum.rootSystem rd
        val w = CoxeterGroup.fromRootDatum bdg (rd, CoxeterGroup.PermCoxeter)
        val l = LieAlg.chevalley bdg (ctx, rd)
        val gl = GroupOfLieType.make bdg (rd, ctx)
        val rg = ReductiveGroup.fromRootDatum bdg (ctx, rd)
      in
        {
          name = cname,
          cartan = c,
          rootSys = rs,
          rootDatum = rd,
          weylGroup = w,
          lieAlg = l,
          groupOfLieType = gl,
          reductiveGroup = rg
        }
      end

  fun bundleFromName (bdg : budget) (ctx : 'k RC.field_ctx, name : string, isog : isogeny_type) : 'k lie_bundle =
    let
      val rd = RootDatum.fromName bdg (name, isog)
      val () =
        if not (RootDatum.isSplit rd) then
          E.raiseError (E.Domain, "Lie.bundleFromName",
            "bundle requires a split crystallographic Cartan name: " ^ name)
        else if not (RootDatum.isReduced rd) then
          E.raiseError (E.Domain, "Lie.bundleFromName",
            "bundle requires a reduced Cartan name: " ^ name)
        else ()
    in
      bundleFromRootDatum bdg (ctx, rd)
    end

  (* ---- Cross-conversions across Lie structures ---- *)

  fun cartanToRootSys (bdg : budget) (c : cartan) : root_sys =
    RootSys.fromCartan bdg c

  fun cartanToRootDatum (bdg : budget) (c : cartan, isog : isogeny_type) : root_datum =
    RootDatum.fromCartan bdg (c, isog)

  fun cartanToCoxeter (bdg : budget) (c : cartan) : coxeter_grp =
    if Cartan.isFinite c then
      CoxeterGroup.fromCartan bdg (c, CoxeterGroup.PermCoxeter)
    else
      CoxeterGroup.fromCartan bdg (c, CoxeterGroup.FpCoxeter)

  fun rootSysToCartan (rs : root_sys) : cartan =
    RootSys.cartan rs

  fun rootSysToRootDatum (bdg : budget) (rs : root_sys, isog : isogeny_type) : root_datum =
    if not (RootSys.isCrystallographic rs) then
      E.raiseError (E.Domain, "Lie.rootSysToRootDatum",
        "cannot construct a root datum from a non-crystallographic root system")
    else
      let
        val c = RootSys.cartan rs
        val base = RootDatum.fromCartan bdg (c, isog)
        val extraToral = RootSys.dimension rs - RootDatum.dimension base
      in
        if extraToral > 0 andalso RootSys.isReduced rs then
          RootDatum.extended bdg (base, extraToral)
        else base
      end

  fun rootSysToCoxeter (bdg : budget) (rs : root_sys) : coxeter_grp =
    CoxeterGroup.fromRootSystem bdg (rs, CoxeterGroup.PermCoxeter)

  fun rootSysToReflection (bdg : budget) (rs : root_sys) : reflection_grp =
    ReflectionGroup.fromRootSystem bdg rs

  fun rootDatumToCartan (rd : root_datum) : cartan =
    RootDatum.cartan rd

  fun rootDatumToRootSys (rd : root_datum) : root_sys =
    RootDatum.rootSystem rd

  fun rootDatumToCoxeter (bdg : budget) (rd : root_datum) : coxeter_grp =
    CoxeterGroup.fromRootDatum bdg (rd, CoxeterGroup.PermCoxeter)

  fun rootDatumToLieAlg (bdg : budget) (ctx : 'k RC.field_ctx, rd : root_datum) : 'k lie_alg =
    LieAlg.chevalley bdg (ctx, rd)

  fun rootDatumToGroupOfLieType (bdg : budget) (ctx : 'k RC.field_ctx, rd : root_datum) : 'k grp_lie =
    GroupOfLieType.make bdg (rd, ctx)

  fun rootDatumToReductiveGroup (bdg : budget) (ctx : 'k RC.field_ctx, rd : root_datum) : 'k reductive_grp =
    ReductiveGroup.fromRootDatum bdg (ctx, rd)

  fun coxeterToCartan (w : coxeter_grp) : cartan =
    CoxeterGroup.cartan w

  fun coxeterToRootSysOpt (bdg : budget) (w : coxeter_grp) : root_sys option =
    if not (CoxeterGroup.isFinite w) then NONE
    else SOME (RootSys.fromCartan bdg (CoxeterGroup.cartan w))

  fun coxeterToReflectionOpt (bdg : budget) (w : coxeter_grp) : reflection_grp option =
    if not (CoxeterGroup.isFinite w) then NONE
    else SOME (ReflectionGroup.fromCoxeterGroup bdg w)

  fun lieAlgToRootDatumOpt (bdg : budget) (l : 'k lie_alg) : root_datum option =
    case LieAlg.rootDatumOpt l of
      SOME rd => SOME rd
    | NONE =>
        if not (LieStruct.isReductive l) then NONE
        else
          (let
             val {semisimple, toralDim, rootDatumOpt} = LieStruct.reductiveType bdg l
           in
             case rootDatumOpt of
               SOME rd => SOME rd
             | NONE =>
                 if List.null semisimple then SOME (RootDatum.toral toralDim)
                 else
                   let
                     val ssRd = RootDatum.fromName bdg (Cartan.formatName semisimple, RootDatum.SC)
                   in
                     if toralDim = 0 then SOME ssRd
                     else SOME (RootDatum.extended bdg (ssRd, toralDim))
                   end
           end
           handle E.Error {kind = E.Domain, ...} => NONE
                | E.Error {kind = E.Unsupported, ...} => NONE)

  fun groupOfLieTypeToRootDatum (g : 'k grp_lie) : root_datum =
    GroupOfLieType.rootDatum g

  fun groupOfLieTypeToLieAlg (bdg : budget) (g : 'k grp_lie) : 'k lie_alg =
    let
      val rd = GroupOfLieType.rootDatum g
      val ctx = GroupOfLieType.field g
    in
      if RootDatum.isSplit rd then LieAlg.chevalley bdg (ctx, rd)
      else
        let
          val rdSplit =
            if RootDatum.rank rd = 0 then RootDatum.toral (RootDatum.dimension rd)
            else
              RootDatum.fromRootsAndCoroots bdg {
                simpleRoots = RootDatum.simpleRoots rd,
                simpleCoroots = RootDatum.simpleCoroots rd
              }
        in
          LieAlg.chevalley bdg (ctx, rdSplit)
        end
    end

  fun reductiveGroupToRootDatum (bdg : budget) (g : 'k reductive_grp) : root_datum =
    ReductiveGroup.rootDatum bdg g

  fun reductiveGroupToLieAlg (bdg : budget) (g : 'k reductive_grp) : 'k lie_alg =
    ReductiveGroup.lieAlgebra bdg g

  fun reductiveGroupToGroupOfLieTypeOpt (bdg : budget) (g : 'k reductive_grp) : 'k grp_lie option =
    ReductiveGroup.toGroupOfLieTypeOpt bdg g

  fun dualRootSys (rs : root_sys) : root_sys =
    RootSys.dual rs

  fun dualRootDatum (rd : root_datum) : root_datum =
    RootDatum.dual rd
end
