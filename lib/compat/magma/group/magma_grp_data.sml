(* Magma V2.30 group database compatibility facade (`H73`) wiring
   `MathData.config` and `MathTables` GAP hooks into pure `GroupDb`.

   Implements: MAGMA_GRP_DATA where type perm_grp = PermGroup.t and type pc_grp = PcGroup.t and type db_group = GroupDb.db_group *)
structure MagmaGrpData :>
  MAGMA_GRP_DATA
    where type perm_grp = PermGroup.t
    and type pc_grp = PcGroup.t
    and type db_group = GroupDb.db_group =
struct
  type budget = GroupBudget.t
  type perm_grp = PermGroup.t
  type pc_grp = PcGroup.t
  type db_group = GroupDb.db_group
  type small_entry = GroupDb.small_group_entry
  type perm_entry = GroupDb.perm_db_entry

  type db_env = {
    small : GroupDb.small_hook,
    trans : GroupDb.perm_hook,
    prim : GroupDb.perm_hook
  }

  (* ---- Pure MathData.datum decoders for external smallgrp payloads ---- *)

  fun datumToIntOpt (d : MathData.datum) : int option =
    case d of
      MathData.DInt k => (SOME (IntInf.toInt k) handle Overflow => NONE)
    | _ => NONE

  fun datumToIntVecOpt (d : MathData.datum) : int vector option =
    case d of
      MathData.DVecSmall v => SOME v
    | MathData.DVec vs =>
        let
          val n = Vector.length vs
          fun go (i, acc) =
            if i >= n then SOME (Vector.fromList (List.rev acc))
            else
              case datumToIntOpt (Vector.sub (vs, i)) of
                SOME k => go (i + 1, k :: acc)
              | NONE => NONE
        in
          go (0, [])
        end
    | _ => NONE

  fun datumToGenWordOpt (d : MathData.datum) : (int * int) list option =
    case d of
      MathData.DVec vs =>
        let
          val n = Vector.length vs
          fun go (i, acc) =
            if i >= n then SOME (List.rev acc)
            else
              case datumToIntVecOpt (Vector.sub (vs, i)) of
                SOME pairV =>
                  if Vector.length pairV = 2 then
                    go (i + 1, (Vector.sub (pairV, 0), Vector.sub (pairV, 1)) :: acc)
                  else NONE
              | NONE => NONE
        in
          go (0, [])
        end
    | MathData.DVecSmall v =>
        if Vector.length v = 0 then SOME [] else NONE
    | _ => NONE

  fun decodePermSmallSpec (d : MathData.datum)
      : {name : string, degree : int, gens : int vector list} option =
    let
      fun parseFields (name : string, degD : MathData.datum, gensD : MathData.datum) =
        case (datumToIntOpt degD, gensD) of
          (SOME deg, MathData.DVec gs) =>
            let
              val m = Vector.length gs
              fun go (i, acc) =
                if i >= m then SOME {name = name, degree = deg, gens = List.rev acc}
                else
                  case datumToIntVecOpt (Vector.sub (gs, i)) of
                    SOME gv => go (i + 1, gv :: acc)
                  | NONE => NONE
            in
              if deg < 1 then NONE else go (0, [])
            end
        | _ => NONE
    in
      case d of
        MathData.DVec v =>
          if Vector.length v = 4 then
            (case (Vector.sub (v, 0), Vector.sub (v, 1)) of
               (MathData.DStr "perm", MathData.DStr name) =>
                 parseFields (name, Vector.sub (v, 2), Vector.sub (v, 3))
             | _ => NONE)
          else if Vector.length v = 3 then
            (case Vector.sub (v, 0) of
               MathData.DStr name =>
                 parseFields (name, Vector.sub (v, 1), Vector.sub (v, 2))
             | _ => NONE)
          else NONE
      | _ => NONE
    end

  fun decodePcSmallSpec (d : MathData.datum)
      : {name : string,
         relOrders : int vector,
         powers : (int * int) list vector,
         conjugates : (int * int * (int * int) list) list} option =
    case d of
      MathData.DVec v =>
        if Vector.length v = 5 then
          (case (Vector.sub (v, 0), Vector.sub (v, 1), datumToIntVecOpt (Vector.sub (v, 2)),
                 Vector.sub (v, 3), Vector.sub (v, 4)) of
             (MathData.DStr "pc", MathData.DStr name, SOME ros, MathData.DVec powV, MathData.DVec conjV) =>
               let
                 val np = Vector.length powV
                 fun parsePows (i, acc) =
                   if i >= np then SOME (Vector.fromList (List.rev acc))
                   else
                     case datumToGenWordOpt (Vector.sub (powV, i)) of
                       SOME w => parsePows (i + 1, w :: acc)
                     | NONE => NONE
                 val nc = Vector.length conjV
                 fun parseConjs (i, acc) =
                   if i >= nc then SOME (List.rev acc)
                   else
                     case Vector.sub (conjV, i) of
                       MathData.DVec cv =>
                         if Vector.length cv = 3 then
                           (case (datumToIntOpt (Vector.sub (cv, 0)),
                                  datumToIntOpt (Vector.sub (cv, 1)),
                                  datumToGenWordOpt (Vector.sub (cv, 2))) of
                              (SOME j, SOME k, SOME w) => parseConjs (i + 1, (j, k, w) :: acc)
                            | _ => NONE)
                         else NONE
                     | _ => NONE
               in
                 case (parsePows (0, []), parseConjs (0, [])) of
                   (SOME powers, SOME conjugates) =>
                     SOME {name = name, relOrders = ros, powers = powers, conjugates = conjugates}
                 | _ => NONE
               end
           | _ => NONE)
        else NONE
    | _ => NONE

  fun bridgeSmallHook (mtHook : MathTables.small_group_hook) : GroupDb.small_hook =
    {
      countOfOrder = #countOfOrder mtHook,
      loadPermGens = fn key =>
        (case #loadSpec mtHook key of
           SOME d => decodePermSmallSpec d
         | NONE => NONE),
      loadPcSpec = fn key =>
        (case #loadSpec mtHook key of
           SOME d => decodePcSmallSpec d
         | NONE => NONE)
    }

  (* ---- Environment setup ---- *)

  fun OpenDatabase (cfg : MathData.config) : db_env =
    {
      small = bridgeSmallHook (MathTables.smallGroupHook cfg),
      trans = MathTables.transGroupHook cfg,
      prim = MathTables.primGroupHook cfg
    }

  fun BuiltInDatabase () : db_env =
    {
      small = GroupDb.emptySmallHook,
      trans = GroupDb.emptyPermHook,
      prim = GroupDb.emptyPermHook
    }

  (* ---- SmallGroups ---- *)

  fun NumberOfSmallGroups (env : db_env) (n : int) : int option =
    GroupDb.numberOfSmallGroups (#small env) n

  fun SmallGroup (bdg : budget) (env : db_env) (n : int, id : int) : small_entry =
    GroupDb.smallGroup bdg (#small env) (n, id)

  fun SmallGroups (bdg : budget) (env : db_env) (n : int) : small_entry list =
    GroupDb.smallGroupsOfOrder bdg (#small env) n

  fun IdentifyGroupPerm (bdg : budget) (env : db_env) (g : perm_grp) : (int * int) option =
    GroupDb.identifySmallGroup bdg (#small env) g

  fun IdentifyGroupPC (bdg : budget) (env : db_env) (g : pc_grp) : (int * int) option =
    GroupDb.identifySmallPcGroup bdg (#small env) g

  (* ---- Transitive, Primitive, Perfect, and Atlas groups ---- *)

  fun NumberOfTransitiveGroups (env : db_env) (d : int) : int option =
    GroupDb.numberOfTransitiveGroups (#trans env) d

  fun TransitiveGroup (bdg : budget) (env : db_env) (d : int, id : int) : perm_entry =
    GroupDb.transitiveGroup bdg (#trans env) (d, id)

  fun TransitiveGroups (bdg : budget) (env : db_env) (d : int) : perm_entry list =
    GroupDb.transitiveGroupsOfDegree bdg (#trans env) d

  fun TransitiveGroupIdentification (bdg : budget) (env : db_env) (g : perm_grp) : (int * int) option =
    GroupDb.identifyTransitiveGroup bdg (#trans env) g

  fun NumberOfPrimitiveGroups (env : db_env) (d : int) : int option =
    GroupDb.numberOfPrimitiveGroups (#prim env) d

  fun PrimitiveGroup (bdg : budget) (env : db_env) (d : int, id : int) : perm_entry =
    GroupDb.primitiveGroup bdg (#prim env) (d, id)

  fun PrimitiveGroups (bdg : budget) (env : db_env) (d : int) : perm_entry list =
    GroupDb.primitiveGroupsOfDegree bdg (#prim env) d

  fun PerfectGroup (bdg : budget) (_ : db_env) (ord : int, id : int) : perm_entry option =
    GroupDb.perfectGroup bdg GroupDb.emptyPermHook (ord, id)

  val ATLASGroup = GroupDb.atlasSimpleGroup
end
