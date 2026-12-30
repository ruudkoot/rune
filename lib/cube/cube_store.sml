(* Unified MOLAP/HOLAP surrogate-encoded cuboid storage, Harinarayan-Rajaraman-
   Ullman (1996) greedy cuboid lattice advisor, RelPlan.backend_source cuboid
   export, and O(|delta|) RelIvm incremental refresh.

   Implements: CUBE_STORE *)
structure CubeStore :> CUBE_STORE =
struct
  (* ---- Types & Exceptions ---- *)

  datatype storage_mode =
      ModeRolap
    | ModeMolap
    | ModeHolap

  datatype cuboid_layout = datatype CubeMolap.cuboid_layout

  type cuboid_id = CubeMolap.cuboid_id

  type cuboid_stats = {
    id : cuboid_id,
    measureGroup : string,
    rowCount : int,
    memoryBytes : int,
    layout : cuboid_layout,
    hits : int,
    refreshes : int
  }

  type hru_plan = CubeMolap.hru_plan

  type cuboid = CubeMolap.cuboid

  exception StoreError of string

  val lowerAscii = CubeUtil.lowerAscii

  structure StoreKey =
  struct
    type ord_key = string * cuboid_id
    fun compare ((mg1, id1), (mg2, id2)) =
      case String.compare (mg1, mg2) of
        EQUAL => CubeMolap.compareId (id1, id2)
      | ord => ord
  end
  structure StoreMap = OrdMapFn (StoreKey)

  type store = {
    budgetBytes : int,
    totalBytes : int,
    cuboids : cuboid StoreMap.map
  }

  (* ---- Store Lifecycle & HRU Lattice Advisor ---- *)

  fun empty (budget : int) : store = {
    budgetBytes = Int.max (0, budget),
    totalBytes = 0,
    cuboids = StoreMap.empty
  }

  fun budgetBytes (st : store) : int = #budgetBytes st

  fun totalBytes (st : store) : int = #totalBytes st

  fun cuboidCount (st : store) : int = StoreMap.size (#cuboids st)

  fun statsOfCuboid (c : cuboid) : cuboid_stats = {
    id = #id c,
    measureGroup = #measureGroup c,
    rowCount = #rowCount c,
    memoryBytes = #memoryBytes c,
    layout = #layout c,
    hits = !(#hits c),
    refreshes = #refreshes c
  }

  fun listStats (st : store) : cuboid_stats list =
    List.map statsOfCuboid (StoreMap.values (#cuboids st))

  fun adviseHru spec : hru_plan =
    CubeMolap.adviseHru spec
    handle CubeMolap.MolapError msg => raise StoreError msg

  fun covers (cuboidId : cuboid_id, requestedId : cuboid_id) : bool =
    CubeMolap.covers (cuboidId, requestedId)
    handle CubeMolap.MolapError msg => raise StoreError msg

  fun findExact (st : store, mgName : string, id : cuboid_id) : cuboid option =
    let
      val normId =
        CubeMolap.normalizeId id
        handle CubeMolap.MolapError msg => raise StoreError msg
    in
      StoreMap.find (#cuboids st, (lowerAscii mgName, normId))
    end

  fun betterCovering (c1 : cuboid, c2 : cuboid) : bool =
    case Int.compare (#rowCount c1, #rowCount c2) of
      LESS => true
    | GREATER => false
    | EQUAL =>
        (case Int.compare (#memoryBytes c1, #memoryBytes c2) of
           LESS => true
         | GREATER => false
         | EQUAL =>
             (case Int.compare (List.length (#id c1), List.length (#id c2)) of
                LESS => true
              | GREATER => false
              | EQUAL => CubeMolap.compareId (#id c1, #id c2) = LESS))

  fun findBestCovering (st : store, mgName : string, requestedId : cuboid_id) : cuboid option =
    let
      val normReq =
        CubeMolap.normalizeId requestedId
        handle CubeMolap.MolapError msg => raise StoreError msg
      val mgLow = lowerAscii mgName
      fun consider (c : cuboid, bestOpt : cuboid option) : cuboid option =
        if lowerAscii (#measureGroup c) <> mgLow then bestOpt
        else if not (CubeMolap.coversSorted (#id c, normReq)) then bestOpt
        else
          case bestOpt of
            NONE => SOME c
          | SOME best => if betterCovering (c, best) then SOME c else bestOpt
      val bestOpt = StoreMap.foldl consider NONE (#cuboids st)
    in
      case bestOpt of
        NONE => NONE
      | SOME c =>
          (#hits c := !(#hits c) + 1;
           SOME c)
    end

  fun materializeCuboid spec (st : store) : store =
    let
      val normId =
        CubeMolap.normalizeId (#id spec)
        handle CubeMolap.MolapError msg => raise StoreError msg
      val key = (lowerAscii (#measureGroup spec), normId)
      val oldBytes =
        case StoreMap.find (#cuboids st, key) of
          NONE => 0
        | SOME oldC => #memoryBytes oldC
      val baseBytesInf = IntInf.- (IntInf.fromInt (#totalBytes st), IntInf.fromInt oldBytes)
      val maxAllowedInf = IntInf.- (IntInf.fromInt (#budgetBytes st), baseBytesInf)
      val maxAllowed =
        if IntInf.<= (maxAllowedInf, IntInf.fromInt 0) then 0
        else (IntInf.toInt maxAllowedInf handle General.Overflow => #budgetBytes st)
      val c =
        CubeMolap.materializeCuboidWithBudget (SOME maxAllowed) spec
        handle CubeMolap.MolapError msg => raise StoreError msg
             | Rel.ColumnNotFound msg => raise StoreError msg
             | Rel.SchemaError msg => raise StoreError msg
             | RelCol.TypeMismatch msg => raise StoreError msg
      val newTotalInf = IntInf.+ (baseBytesInf, IntInf.fromInt (#memoryBytes c))
    in
      if IntInf.> (newTotalInf, IntInf.fromInt (#budgetBytes st)) then
        raise StoreError ("materializeCuboid: adding cuboid " ^ CubeMolap.idToString (#id c)
                          ^ " (" ^ Int.toString (#memoryBytes c) ^ " bytes) exceeds budgetBytes "
                          ^ Int.toString (#budgetBytes st))
      else
        {
          budgetBytes = #budgetBytes st,
          totalBytes = IntInf.toInt newTotalInf,
          cuboids = StoreMap.insert (#cuboids st, key, c)
        }
    end

  fun dropCuboid (mgName : string, id : cuboid_id) (st : store) : store =
    let
      val normId =
        CubeMolap.normalizeId id
        handle CubeMolap.MolapError msg => raise StoreError msg
      val key = (lowerAscii mgName, normId)
    in
      case StoreMap.find (#cuboids st, key) of
        NONE => st
      | SOME c =>
          {
            budgetBytes = #budgetBytes st,
            totalBytes = Int.max (0, #totalBytes st - #memoryBytes c),
            cuboids = StoreMap.remove (#cuboids st, key)
          }
    end

  (* ---- Probing, RelIvm Incremental Refresh & RelPlan.backend_source Bridge ---- *)

  fun probe (c : cuboid, coords : int list, measureName : string) : CubeVal.cell_val =
    CubeMolap.probe (c, coords, measureName)
    handle CubeMolap.MolapError msg => raise StoreError msg

  fun rollupFrom (c : cuboid, targetCoords : (int * int list) list, measureName : string) : CubeVal.cell_val =
    CubeMolap.rollupFrom (c, targetCoords, measureName)
    handle CubeMolap.MolapError msg => raise StoreError msg
         | General.Overflow => raise StoreError "Numeric overflow during cuboid rollup"

  fun applyDelta {
    measureGroup : string,
    dimKeyCols : (string * int RelCol.col) list,
    measures : CubeSchema.measure_def list,
    insertions : Rel.t,
    deletions : Rel.t
  } (st : store) : store =
    let
      val _ = measures
      val mgLow = lowerAscii measureGroup
      val items = StoreMap.toList (#cuboids st)
      fun step ((key, c), (mpAcc, bytesAcc)) =
        if lowerAscii (#measureGroup c) <> mgLow then
          (StoreMap.insert (mpAcc, key, c), IntInf.+ (bytesAcc, IntInf.fromInt (#memoryBytes c)))
        else
          let
            val updatedOpt =
              CubeMolap.applyDeltaToCuboid {
                c = c,
                dimKeyCols = dimKeyCols,
                insertions = insertions,
                deletions = deletions
              }
              handle CubeMolap.MolapError msg => raise StoreError msg
                   | General.Overflow => raise StoreError "Numeric overflow during applyDelta"
                   | Rel.ColumnNotFound msg => raise StoreError msg
                   | Rel.SchemaError msg => raise StoreError msg
                   | RelCol.TypeMismatch msg => raise StoreError msg
          in
            case updatedOpt of
              NONE => (mpAcc, bytesAcc)
            | SOME c' => (StoreMap.insert (mpAcc, key, c'), IntInf.+ (bytesAcc, IntInf.fromInt (#memoryBytes c')))
          end
      val (newMap, newTotalInf) = List.foldl step (StoreMap.empty, IntInf.fromInt 0) items
    in
      if IntInf.> (newTotalInf, IntInf.fromInt (#budgetBytes st)) then
        raise StoreError ("applyDelta: updated cuboids (" ^ IntInf.toString newTotalInf
                          ^ " bytes) exceed budgetBytes " ^ Int.toString (#budgetBytes st))
      else
        {
          budgetBytes = #budgetBytes st,
          totalBytes = IntInf.toInt newTotalInf,
          cuboids = newMap
        }
    end

  fun cuboidIdToString (id : cuboid_id) : string =
    CubeMolap.idToString id
    handle CubeMolap.MolapError msg => raise StoreError msg

  (* ---- RelPlan.backend_source Export ---- *)

  val cuboidCaps : RelPlan.backend_caps = {
    pushFilter = true,
    pushProject = true,
    pushJoin = false,
    pushGroupBy = true,
    pushGroupingSets = false,
    pushSort = false,
    pushLimit = true,
    pushDistinct = false
  }

  fun toBackendSource (c : cuboid,
                       dimCols : (string * RelCol.any_col) list,
                       measureCols : (string * RelCol.any_col) list) : RelPlan.backend_source =
    let
      val normId = #id c
      fun findDimIdx (roleName : string) : int =
        let
          val rl = lowerAscii roleName
          fun loop (_, []) =
                raise StoreError ("toBackendSource: dimension role '" ^ roleName
                                  ^ "' not present in cuboid " ^ CubeMolap.idToString normId)
            | loop (i, (d, _) :: rest) =
                if lowerAscii d = rl then i else loop (i + 1, rest)
        in
          loop (0, normId)
        end

      fun findMeasIdx (measName : string) : int =
        case StringMap.find (#measIndex c, lowerAscii measName) of
          SOME idx => idx
        | NONE =>
            raise StoreError ("toBackendSource: measure '" ^ measName
                              ^ "' not present in cuboid " ^ CubeMolap.idToString normId)

      val seenOut = ref StringSet.empty
      fun registerOut (col : RelCol.any_col) : unit =
        let val nm = RelCol.anyName col
        in
          if StringSet.member (!seenOut, nm) then
            raise StoreError ("toBackendSource: duplicate output column '" ^ nm ^ "'")
          else
            seenOut := StringSet.add (!seenOut, nm)
        end

      val resolvedDims =
        List.map (fn (roleName, col) =>
          (registerOut col; (findDimIdx roleName, col))) dimCols

      val resolvedMeas =
        List.map (fn (measName, col) =>
          (registerOut col; (findMeasIdx measName, col))) measureCols

      val baseSchema : (string * RelCol.col_kind) list =
        List.map (fn (_, col) => (RelCol.anyName col, RelCol.anyKind col)) resolvedDims
        @ List.map (fn (_, col) => (RelCol.anyName col, RelCol.anyKind col)) resolvedMeas

      val baseWitnessMap : RelCol.any_col StringMap.map =
        List.foldl (fn ((_, col), mp) => StringMap.insert (mp, RelCol.anyName col, col))
          StringMap.empty (resolvedDims @ resolvedMeas)

      val bId = "cuboid:" ^ #measureGroup c ^ ":" ^ CubeMolap.idToString normId

      type push_state = {
        schema : (string * RelCol.col_kind) list,
        witnessMap : RelCol.any_col StringMap.map,
        filters : bool RelExpr.t list,
        filterDeps : FdSet.attr_set,
        preProj : string list option,
        groupBy : {by : RelCol.any_col list, aggs : RelExpr.agg list} option,
        groupDeps : FdSet.attr_set,
        postProj : string list option,
        limitOpt : int option,
        pushedFilter : bool,
        pushedGroupBy : bool,
        pushedCols : string list,
        pushedLimit : int option
      }

      fun schemaAnyCols (sch : (string * RelCol.col_kind) list,
                         wMap : RelCol.any_col StringMap.map) : RelCol.any_col list =
        List.mapPartial (fn (nm, _) => StringMap.find (wMap, nm)) sch

      fun findSchemaKind (sch : (string * RelCol.col_kind) list, nm : string) : RelCol.col_kind option =
        case List.find (fn (sn, _) => sn = nm) sch of
          SOME (_, k) => SOME k
        | NONE => NONE

      fun buildSource (pst : push_state) : RelPlan.backend_source =
        let
          fun describe () : string =
            let
              val parts =
                ["Cuboid(" ^ #measureGroup c ^ ", " ^ CubeMolap.idToString normId ^ ")"]
              val parts =
                if #pushedFilter pst then
                  parts @ ["filter(" ^ Int.toString (List.length (#filters pst)) ^ ")"]
                else parts
              val parts =
                case #groupBy pst of
                  NONE => parts
                | SOME {by, aggs} =>
                    parts @ ["groupBy(" ^ Int.toString (List.length by) ^ ", "
                             ^ Int.toString (List.length aggs) ^ ")"]
              val parts =
                if List.null (#pushedCols pst) then parts
                else parts @ ["project([" ^ String.concatWith "," (#pushedCols pst) ^ "])"]
              val parts =
                case #limitOpt pst of
                  NONE => parts
                | SOME n => parts @ ["limit(" ^ Int.toString n ^ ")"]
            in
              String.concatWith " |> " parts
            end

          fun tryPush (opP : RelPlan.push_op) : RelPlan.backend_source option =
            case opP of
              RelPlan.PushJoin _ => NONE
            | RelPlan.PushSort _ => NONE
            | RelPlan.PushDistinct => NONE
            | RelPlan.PushFilter pred =>
                if Option.isSome (#groupBy pst) orelse Option.isSome (#limitOpt pst) then
                  NONE
                else if not (RelExpr.isPushable pred) then
                  NONE
                else
                  let
                    val deps = RelExpr.deps pred
                    val depsList = FdSet.setToList deps
                    val allPresent =
                      List.all (fn nm => Option.isSome (findSchemaKind (#schema pst, nm))) depsList
                  in
                    if not allPresent then NONE
                    else
                      let
                        val dummyCols = schemaAnyCols (#schema pst, #witnessMap pst)
                        val validPred =
                          (ignore (Rel.materialize (Rel.filter pred (Rel.empty dummyCols))); true)
                          handle _ => false
                      in
                        if not validPred then NONE
                        else
                          SOME (buildSource {
                            schema = #schema pst,
                            witnessMap = #witnessMap pst,
                            filters = #filters pst @ [pred],
                            filterDeps = FdSet.setUnion (#filterDeps pst, deps),
                            preProj = #preProj pst,
                            groupBy = #groupBy pst,
                            groupDeps = #groupDeps pst,
                            postProj = #postProj pst,
                            limitOpt = #limitOpt pst,
                            pushedFilter = true,
                            pushedGroupBy = #pushedGroupBy pst,
                            pushedCols = #pushedCols pst,
                            pushedLimit = #pushedLimit pst
                          })
                      end
                  end
            | RelPlan.PushProject keepNames =>
                if List.null keepNames then NONE
                else
                  let
                    val seen = ref StringSet.empty
                    fun collect [] acc = SOME (List.rev acc)
                      | collect (nm :: rest) acc =
                          if StringSet.member (!seen, nm) then NONE
                          else
                            case findSchemaKind (#schema pst, nm) of
                              NONE => NONE
                            | SOME k =>
                                (seen := StringSet.add (!seen, nm);
                                 collect rest ((nm, k) :: acc))
                  in
                    case collect keepNames [] of
                      NONE => NONE
                    | SOME newSchema =>
                        let
                          val keepSet = FdSet.setFromList keepNames
                        in
                          if Option.isSome (#groupBy pst) then
                            if not (FdSet.setSubset (#groupDeps pst, keepSet)) then NONE
                            else
                              SOME (buildSource {
                                schema = newSchema,
                                witnessMap = #witnessMap pst,
                                filters = #filters pst,
                                filterDeps = #filterDeps pst,
                                preProj = #preProj pst,
                                groupBy = #groupBy pst,
                                groupDeps = #groupDeps pst,
                                postProj = SOME keepNames,
                                limitOpt = #limitOpt pst,
                                pushedFilter = #pushedFilter pst,
                                pushedGroupBy = #pushedGroupBy pst,
                                pushedCols = keepNames,
                                pushedLimit = #pushedLimit pst
                              })
                          else
                            if not (FdSet.setSubset (#filterDeps pst, keepSet)) then NONE
                            else
                              SOME (buildSource {
                                schema = newSchema,
                                witnessMap = #witnessMap pst,
                                filters = #filters pst,
                                filterDeps = #filterDeps pst,
                                preProj = SOME keepNames,
                                groupBy = #groupBy pst,
                                groupDeps = #groupDeps pst,
                                postProj = #postProj pst,
                                limitOpt = #limitOpt pst,
                                pushedFilter = #pushedFilter pst,
                                pushedGroupBy = #pushedGroupBy pst,
                                pushedCols = keepNames,
                                pushedLimit = #pushedLimit pst
                              })
                        end
                  end
            | RelPlan.PushGroupBy {by, aggs} =>
                if Option.isSome (#groupBy pst) orelse Option.isSome (#limitOpt pst) then
                  NONE
                else if List.null by andalso List.null aggs then
                  NONE
                else
                  let
                    val byOk =
                      List.all (fn c =>
                        case findSchemaKind (#schema pst, RelCol.anyName c) of
                          SOME sk => sk = RelCol.anyKind c
                        | NONE => false) by
                    val outCols = by @ List.map RelExpr.Agg.outCol aggs
                    val seen = ref StringSet.empty
                    val uniqueOut =
                      List.all (fn c =>
                        let val nm = RelCol.anyName c
                        in
                          if StringSet.member (!seen, nm) then false
                          else (seen := StringSet.add (!seen, nm); true)
                        end) outCols
                  in
                    if not (byOk andalso uniqueOut) then NONE
                    else
                      let
                        val dummyCols = schemaAnyCols (#schema pst, #witnessMap pst)
                        val validAggs =
                          (let
                             val base = Rel.empty dummyCols
                             val grouped =
                               if List.null by then Rel.aggAll aggs base
                               else Rel.groupBy by aggs base
                           in
                             ignore (Rel.materialize grouped); true
                           end)
                          handle _ => false
                      in
                        if not validAggs then NONE
                        else
                          let
                            val newSchema =
                              List.map (fn c => (RelCol.anyName c, RelCol.anyKind c)) outCols
                            val newWMap =
                              List.foldl (fn (c, mp) => StringMap.insert (mp, RelCol.anyName c, c))
                                (#witnessMap pst) outCols
                            val bySet = FdSet.setFromList (List.map RelCol.anyName by)
                          in
                            SOME (buildSource {
                              schema = newSchema,
                              witnessMap = newWMap,
                              filters = #filters pst,
                              filterDeps = #filterDeps pst,
                              preProj = #preProj pst,
                              groupBy = SOME {by = by, aggs = aggs},
                              groupDeps = bySet,
                              postProj = #postProj pst,
                              limitOpt = #limitOpt pst,
                              pushedFilter = #pushedFilter pst,
                              pushedGroupBy = true,
                              pushedCols = List.map #1 newSchema,
                              pushedLimit = #pushedLimit pst
                            })
                          end
                      end
                  end
            | RelPlan.PushLimit n =>
                if n < 0 then NONE
                else
                  let
                    val lim' =
                      case #limitOpt pst of
                        NONE => n
                      | SOME prev => Int.min (prev, n)
                  in
                    SOME (buildSource {
                      schema = #schema pst,
                      witnessMap = #witnessMap pst,
                      filters = #filters pst,
                      filterDeps = #filterDeps pst,
                      preProj = #preProj pst,
                      groupBy = #groupBy pst,
                      groupDeps = #groupDeps pst,
                      postProj = #postProj pst,
                      limitOpt = SOME lim',
                      pushedFilter = #pushedFilter pst,
                      pushedGroupBy = #pushedGroupBy pst,
                      pushedCols = #pushedCols pst,
                      pushedLimit = SOME lim'
                    })
                  end

          fun execute () : RelCol.col_data list * int * RelPlan.exec_telemetry =
            let
              val (slots, dimVecs) = CubeMolap.extractSlotsForRel c
              val measVec =
                case #body c of
                  CubeMolap.BodyDense db => #measures db
                | CubeMolap.BodySparse sb => #measures sb
              val baseColsNeededOpt : StringSet.set option =
                case (#preProj pst, #groupBy pst) of
                  (SOME ps, NONE) =>
                    let
                      val s = FdSet.setUnion (FdSet.setFromList ps, #filterDeps pst)
                    in
                      SOME (List.foldl (fn (nm, acc) => StringSet.add (acc, nm))
                              StringSet.empty (FdSet.setToList s))
                    end
                | _ => NONE

              fun needCol nm =
                case baseColsNeededOpt of
                  NONE => true
                | SOME s => StringSet.member (s, nm)

              val dimColDatas =
                List.mapPartial (fn (dIdx, col) =>
                  if needCol (RelCol.anyName col) then
                    SOME (CubeMolap.buildDimColData (col, Vector.sub (dimVecs, dIdx)))
                  else NONE) resolvedDims

              val measColDatas =
                List.mapPartial (fn (mIdx, col) =>
                  if needCol (RelCol.anyName col) then
                    SOME (CubeMolap.buildMeasColData (col, Vector.sub (measVec, mIdx), slots))
                  else NONE) resolvedMeas

              fun projectCols (ps : string list, r : Rel.t) : Rel.t =
                let val mr = Rel.materialize r
                in Rel.fromColumns (List.map (fn nm => Rel.colData (mr, nm)) ps) end

              val baseRel = Rel.fromColumns (dimColDatas @ measColDatas)
              val filteredRel =
                List.foldl (fn (pred, r) => Rel.filter pred r) baseRel (#filters pst)
              val preProjRel =
                case #preProj pst of
                  NONE => filteredRel
                | SOME ps => projectCols (ps, filteredRel)
              val groupedRel =
                case #groupBy pst of
                  NONE => preProjRel
                | SOME {by, aggs} =>
                    if List.null by then Rel.aggAll aggs preProjRel
                    else Rel.groupBy by aggs preProjRel
              val postProjRel =
                case #postProj pst of
                  NONE => groupedRel
                | SOME ps => projectCols (ps, groupedRel)
              val limitedRel =
                case #limitOpt pst of
                  NONE => postProjRel
                | SOME n => Rel.limit n postProjRel
              val finalRel = Rel.materialize limitedRel
              val nRows = Rel.nrows finalRel
              val tel : RelPlan.exec_telemetry = {
                rowsFetched = nRows,
                pushedFilter = #pushedFilter pst,
                pushedJoin = false,
                pushedGroupBy = #pushedGroupBy pst,
                pushedCols = #pushedCols pst,
                pushedLimit = #pushedLimit pst,
                backendDetail = describe ()
              }
            in
              (Rel.columns finalRel, nRows, tel)
            end
        in
          RelPlan.BackendSource {
            backendId = bId,
            schema = #schema pst,
            caps = cuboidCaps,
            tryPush = tryPush,
            execute = execute,
            describe = describe
          }
        end
    in
      buildSource {
        schema = baseSchema,
        witnessMap = baseWitnessMap,
        filters = [],
        filterDeps = FdSet.setEmpty,
        preProj = NONE,
        groupBy = NONE,
        groupDeps = FdSet.setEmpty,
        postProj = NONE,
        limitOpt = NONE,
        pushedFilter = false,
        pushedGroupBy = false,
        pushedCols = [],
        pushedLimit = NONE
      }
    end
end
