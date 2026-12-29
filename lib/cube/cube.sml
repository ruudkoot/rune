(* Top-level pure-SML '97 multidimensional OLAP & MDX cube facade unifying
   ROLAP, MOLAP, HOLAP, HRU cuboid optimization, RelIvm incremental refresh,
   DRILLTHROUGH, UPDATE CUBE writeback, role security, and multi-cube catalogs.

   Implements: CUBE *)
structure Cube :> CUBE =
struct
  (* ---- Types & Exceptions ---- *)

  datatype fact_source =
      FactRel of Rel.t
    | FactSqlite of {
        db : Sqlite.db,
        table : string,
        cols : RelCol.any_col list
      }

  type build_options = {
    mode : CubeStore.storage_mode,
    dialect : CubeSchema.dialect_mode,
    limits : CubeVal.limits,
    autoAdviseCuboids : bool,
    maxAutoCuboids : int,
    denseThreshold : real
  }

  type t = CubeEval.cube_rep

  type catalog = {
    name : string,
    cubes : t list
  }

  exception CubeError of string

  (* ---- String & General Helpers ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val trimAscii = CubeUtil.trimAscii
  val stripBrackets = CubeUtil.stripBrackets

  fun toRolapFact (f : fact_source) : CubeRolap.fact_source =
    case f of
      FactRel r => CubeRolap.FactRel r
    | FactSqlite s => CubeRolap.FactSqlite s

  (* ---- Defaults & Construction ---- *)

  val defaultOptions : build_options = {
    mode = CubeStore.ModeHolap,
    dialect = CubeSchema.DialectSsas,
    limits = CubeVal.defaultLimits,
    autoAdviseCuboids = false,
    maxAutoCuboids = 8,
    denseThreshold = 0.25
  }

  fun findDimMatch (dims : CubeDim.dimension list, roleName : string, dimName : string) : CubeDim.dimension =
    let
      val rLow = lowerAscii roleName
      val dLow = lowerAscii dimName
    in
      case List.find (fn d => lowerAscii (CubeDim.dimName d) = rLow) dims of
        SOME d => d
      | NONE =>
          (case List.find (fn d => lowerAscii (CubeDim.dimName d) = dLow) dims of
             SOME d => CubeDim.asRole (roleName, d)
           | NONE =>
               raise CubeError ("Missing dimension '" ^ roleName ^ "' (dimName '" ^ dimName ^ "')"))
    end

  fun findMeasureGroup (schema : CubeSchema.cube_def, mgName : string) : CubeSchema.measure_group =
    let val mgLow = lowerAscii mgName
    in
      case List.find (fn (mg : CubeSchema.measure_group) => lowerAscii (#name mg) = mgLow) (#measureGroups schema) of
        SOME mg => mg
      | NONE => raise CubeError ("Measure group '" ^ mgName ^ "' not found in cube '" ^ #name schema ^ "'")
    end

  fun findFact (facts : (string * CubeRolap.fact_source) list, mgName : string) : CubeRolap.fact_source =
    let val mgLow = lowerAscii mgName
    in
      case List.find (fn (nm, _) => lowerAscii nm = mgLow) facts of
        SOME (_, f) => f
      | NONE => raise CubeError ("Fact source missing for measure group '" ^ mgName ^ "'")
    end

  fun baseCuboidIdForMg (mg : CubeSchema.measure_group, dimMap : CubeDim.dimension StringMap.map) : CubeStore.cuboid_id =
    CubeMolap.normalizeId (
      List.mapPartial (fn (du : CubeSchema.dim_usage) =>
        case StringMap.find (dimMap, lowerAscii (#roleName du)) of
          NONE => NONE
        | SOME d =>
            let val h = CubeDim.defaultHierarchy d
            in
              if CubeDim.hierKind h = CubeDim.ParentChild
                 orelse CubeDim.hierKind h = CubeDim.Ragged then NONE
              else
                let
                  val lvls = CubeDim.levels h
                  val maxDepth =
                    List.foldl (fn (l : CubeDim.level_info, mx) => Int.max (mx, #depth l)) 0 lvls
                in
                  if maxDepth > 0 then SOME (#roleName du, maxDepth) else NONE
                end
            end) (#dimUsages mg))

  fun materializeOneCuboid (c : t, mg : CubeSchema.measure_group, id : CubeStore.cuboid_id, st : CubeStore.store)
      : CubeStore.store =
    let
      val fact = findFact (#facts c, #name mg)
      val (dimKeyCols, augRel) =
        CubeRolap.buildCuboidSourceRel {
          mg = mg,
          dims = #dims c,
          fact = fact,
          id = id
        }
        handle CubeRolap.RolapError msg => raise CubeError msg
             | CubeMolap.MolapError msg => raise CubeError msg
             | CubeDim.DimError msg => raise CubeError msg
    in
      CubeStore.materializeCuboid {
        measureGroup = #name mg,
        id = id,
        dimKeyCols = dimKeyCols,
        measures = #measures mg,
        source = augRel,
        denseThreshold = #denseThreshold c
      } st
    end

  fun adviseCuboids {measureGroup, budgetBytes, maxCuboids, workload} (c : t) : CubeStore.hru_plan =
    let
      val mg = findMeasureGroup (#schema c, measureGroup)
      val fact = findFact (#facts c, #name mg)
      val baseRows =
        case fact of
          CubeRolap.FactRel r => Rel.nrows r
        | CubeRolap.FactSqlite {db, table, cols} =>
            let
              val cntC = RelCol.int "__cnt"
              val q = Rel.aggAll [RelExpr.Agg.count cntC] (RelSqlite.scanTable (db, table, cols))
              val m = Rel.materialize q
            in
              if Rel.nrows m = 0 then 0
              else Vector.sub (Rel.getCol cntC m, 0)
            end
      val dimCards =
        List.mapPartial (fn (du : CubeSchema.dim_usage) =>
          case StringMap.find (#dimMap c, lowerAscii (#roleName du)) of
            NONE => NONE
          | SOME d =>
              let val h = CubeDim.defaultHierarchy d
              in
                if CubeDim.hierKind h = CubeDim.ParentChild
                   orelse CubeDim.hierKind h = CubeDim.Ragged then NONE
                else SOME (#roleName du, List.map #memberCount (CubeDim.levels h))
              end) (#dimUsages mg)
      val bytesPerCell = Int.max (24, 8 * List.length (#dimUsages mg) + 8 * List.length (#measures mg))
    in
      CubeStore.adviseHru {
        dims = dimCards,
        baseFactRows = Int.max (1, baseRows),
        bytesPerCell = bytesPerCell,
        budgetBytes = budgetBytes,
        maxCuboids = maxCuboids,
        workload = workload
      }
    end

  fun materializeCuboids (mgName : string, ids : CubeStore.cuboid_id list) (c : t) : t =
    let
      val mg = findMeasureGroup (#schema c, mgName)
      val newStore =
        List.foldl (fn (id, st) => materializeOneCuboid (c, mg, id, st)) (#store c) ids
    in
      {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = newStore,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    end

  fun materializeHru {measureGroup, budgetBytes, maxCuboids, workload} (c : t) : t * CubeStore.hru_plan =
    let
      val plan = adviseCuboids {
        measureGroup = measureGroup,
        budgetBytes = budgetBytes,
        maxCuboids = maxCuboids,
        workload = workload
      } c
      val mg = findMeasureGroup (#schema c, measureGroup)
      val newStore =
        List.foldl (fn (id, st) =>
          materializeOneCuboid (c, mg, id, st)
          handle CubeStore.StoreError msg =>
            if String.isSubstring "exceeds budgetBytes" msg then st
            else raise CubeError msg) (#store c) (#selected plan)
      val c' : t = {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = newStore,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    in
      (c', plan)
    end

  fun materializeBaseForMolap (c : t) : t =
    let
      val newStore =
        List.foldl (fn (mg : CubeSchema.measure_group, st) =>
          let val bid = baseCuboidIdForMg (mg, #dimMap c)
          in
            materializeOneCuboid (c, mg, bid, st)
            handle CubeStore.StoreError msg =>
              if String.isSubstring "exceeds budgetBytes" msg then st
              else raise CubeError msg
          end) (#store c) (#measureGroups (#schema c))
    in
      {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = newStore,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    end

  fun buildWithOptions (opts : build_options)
                       {schema : CubeSchema.cube_def,
                        dimensions : CubeDim.dimension list,
                        facts : (string * fact_source) list} : t =
    let
      val () = CubeSchema.validateOrRaise schema
      val rolapFacts = List.map (fn (nm, fs) => (nm, toRolapFact fs)) facts

      (* Verify every measureGroup has a fact source and collect role dimensions *)
      val dimMapRef = ref (StringMap.empty : CubeDim.dimension StringMap.map)
      val dimsRev = ref ([] : CubeDim.dimension list)
      val seenRoles = ref StringSet.empty
      val () =
        List.app (fn (mg : CubeSchema.measure_group) =>
          (ignore (findFact (rolapFacts, #name mg));
           List.app (fn (du : CubeSchema.dim_usage) =>
             let val rLow = lowerAscii (#roleName du)
             in
               if StringSet.member (!seenRoles, rLow) then ()
               else
                 let val d = findDimMatch (dimensions, #roleName du, #dimName du)
                 in
                   seenRoles := StringSet.add (!seenRoles, rLow);
                   dimMapRef := StringMap.insert (!dimMapRef, rLow, d);
                   dimsRev := d :: (!dimsRev)
                 end
             end) (#dimUsages mg))) (#measureGroups schema)

      val scriptStmts =
        case #mdxScript schema of
          NONE => []
        | SOME s =>
            if trimAscii s = "" then []
            else
              (MdxParse.parseScriptWith (#limits opts) s
               handle MdxParse.SyntaxError {message, ...} =>
                 raise CubeError ("Invalid schema mdxScript: " ^ message))

      val initCube : t = {
        schema = schema,
        baseSchema = schema,
        perspName = NONE,
        dims = List.rev (!dimsRev),
        dimMap = !dimMapRef,
        facts = rolapFacts,
        mode = #mode opts,
        dialect = #dialect opts,
        limits = #limits opts,
        store = CubeStore.empty (#maxCuboidBytes (#limits opts)),
        roleOpt = NONE,
        scenarioOpt = NONE,
        scriptStmts = scriptStmts,
        denseThreshold = #denseThreshold opts
      }
    in
      if #autoAdviseCuboids opts andalso (#mode opts = CubeStore.ModeHolap orelse #mode opts = CubeStore.ModeMolap) then
        let
          val mgs = #measureGroups schema
          val nMgs = Int.max (1, List.length mgs)
          val totalBudget = #maxCuboidBytes (#limits opts)
          val cWithHru =
            List.foldl (fn (mg : CubeSchema.measure_group, accC) =>
              let
                val remBudget = Int.max (0, totalBudget - CubeStore.totalBytes (#store accC))
                val perMgBudget = Int.min (remBudget, Int.max (1, totalBudget div nMgs))
                val (accC', _) =
                  materializeHru {
                    measureGroup = #name mg,
                    budgetBytes = perMgBudget,
                    maxCuboids = #maxAutoCuboids opts,
                    workload = NONE
                  } accC
              in
                accC'
              end) initCube mgs
        in
          if #mode opts = CubeStore.ModeMolap andalso CubeStore.cuboidCount (#store cWithHru) = 0 then
            materializeBaseForMolap cWithHru
          else cWithHru
        end
      else if #mode opts = CubeStore.ModeMolap then
        materializeBaseForMolap initCube
      else
        initCube
    end

  fun build spec : t = buildWithOptions defaultOptions spec

  (* ---- Configuration Combinators ---- *)

  fun withMode (m : CubeStore.storage_mode) (c : t) : t =
    let
      val c' : t = {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = m,
        dialect = #dialect c,
        limits = #limits c,
        store = #store c,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    in
      if m = CubeStore.ModeMolap andalso CubeStore.cuboidCount (#store c') = 0 then
        materializeBaseForMolap c'
      else
        c'
    end

  fun withDialect (d : CubeSchema.dialect_mode) (c : t) : t = {
    schema = #schema c,
    baseSchema = #baseSchema c,
    perspName = #perspName c,
    dims = #dims c,
    dimMap = #dimMap c,
    facts = #facts c,
    mode = #mode c,
    dialect = d,
    limits = #limits c,
    store = #store c,
    roleOpt = #roleOpt c,
    scenarioOpt = #scenarioOpt c,
    scriptStmts = #scriptStmts c,
    denseThreshold = #denseThreshold c
  }

  fun withLimits (lim : CubeVal.limits) (c : t) : t =
    let
      val st' =
        if CubeStore.cuboidCount (#store c) = 0 then CubeStore.empty (#maxCuboidBytes lim)
        else #store c
    in
      {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = lim,
        store = st',
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    end

  fun withRole (roleOpt : CubeSecurity.role option) (c : t) : t = {
    schema = #schema c,
    baseSchema = #baseSchema c,
    perspName = #perspName c,
    dims = #dims c,
    dimMap = #dimMap c,
    facts = #facts c,
    mode = #mode c,
    dialect = #dialect c,
    limits = #limits c,
    store = #store c,
    roleOpt = roleOpt,
    scenarioOpt = #scenarioOpt c,
    scriptStmts = #scriptStmts c,
    denseThreshold = #denseThreshold c
  }

  fun withPerspective (nameOpt : string option) (c : t) : t =
    case nameOpt of
      NONE => {
        schema = #baseSchema c,
        baseSchema = #baseSchema c,
        perspName = NONE,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = #store c,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    | SOME pName =>
        let
          val pLow = lowerAscii (trimAscii pName)
          val persp =
            case List.find (fn (p : CubeSchema.perspective_def) => lowerAscii (#name p) = pLow)
                   (#perspectives (#baseSchema c)) of
              SOME p => p
            | NONE => raise CubeError ("Perspective '" ^ pName ^ "' not found in cube '" ^ #name (#baseSchema c) ^ "'")
          val effSchema = CubeSecurity.applyPerspective (persp, #baseSchema c)
        in
          {
            schema = effSchema,
            baseSchema = #baseSchema c,
            perspName = SOME (#name persp),
            dims = #dims c,
            dimMap = #dimMap c,
            facts = #facts c,
            mode = #mode c,
            dialect = #dialect c,
            limits = #limits c,
            store = #store c,
            roleOpt = #roleOpt c,
            scenarioOpt = #scenarioOpt c,
            scriptStmts = #scriptStmts c,
            denseThreshold = #denseThreshold c
          }
        end

  fun withScenario (scOpt : CubeWriteback.scenario option) (c : t) : t = {
    schema = #schema c,
    baseSchema = #baseSchema c,
    perspName = #perspName c,
    dims = #dims c,
    dimMap = #dimMap c,
    facts = #facts c,
    mode = #mode c,
    dialect = #dialect c,
    limits = #limits c,
    store = #store c,
    roleOpt = #roleOpt c,
    scenarioOpt = scOpt,
    scriptStmts = #scriptStmts c,
    denseThreshold = #denseThreshold c
  }

  fun withScript (mdxScript : string) (c : t) : t =
    let
      val stmts =
        if trimAscii mdxScript = "" then []
        else
          (MdxParse.parseScriptWith (#limits c) mdxScript
           handle MdxParse.SyntaxError {message, ...} =>
             raise CubeError ("Invalid MDX script: " ^ message))
    in
      {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = #store c,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = stmts,
        denseThreshold = #denseThreshold c
      }
    end

  (* ---- Inspection ---- *)

  fun name (c : t) : string = #name (#schema c)
  fun schema (c : t) : CubeSchema.cube_def = #schema c
  fun dimensions (c : t) : CubeDim.dimension list = #dims c
  fun findDimension (c : t, roleName : string) : CubeDim.dimension option =
    StringMap.find (#dimMap c, lowerAscii roleName)
  fun storageMode (c : t) : CubeStore.storage_mode = #mode c
  fun dialect (c : t) : CubeSchema.dialect_mode = #dialect c
  fun limits (c : t) : CubeVal.limits = #limits c
  fun activeScenario (c : t) : CubeWriteback.scenario option = #scenarioOpt c
  fun activeRole (c : t) : CubeSecurity.role option = #roleOpt c

  (* ---- Cuboid Stats, Backend Export, Incremental Delta & Refresh ---- *)

  fun cuboidStats (c : t) : CubeStore.cuboid_stats list =
    CubeStore.listStats (#store c)

  fun cuboidAsBackend (mgName : string, id : CubeStore.cuboid_id) (c : t) : RelPlan.backend_source option =
    let
      val mg = findMeasureGroup (#schema c, mgName)
    in
      case CubeStore.findExact (#store c, #name mg, id) of
        NONE => NONE
      | SOME cuboid =>
          let
            val dimCols =
              List.map (fn (rName, _) => (rName, RelCol.any (RelCol.int rName))) id
            val measCols =
              List.map (fn (md : CubeSchema.measure_def) =>
                let
                  val col =
                    case #precision md of
                      CubeSchema.PrecReal => RelCol.any (RelCol.real (#name md))
                    | CubeSchema.PrecInt64 => RelCol.any (RelCol.int64 (#name md))
                    | CubeSchema.PrecRational => RelCol.any (RelCol.rational (#name md))
                in
                  (#name md, col)
                end) (#measures mg)
          in
            SOME (CubeStore.toBackendSource (cuboid, dimCols, measCols))
          end
    end

  (* Bag subtraction of `deletions` from `baseRel` + `unionAll insertions` *)
  fun applyFactRelDelta (baseRel : Rel.t, insertions : Rel.t, deletions : Rel.t) : Rel.t =
    let
      val baseMat = Rel.materialize baseRel
      val insMat = Rel.materialize insertions
      val delMat = Rel.materialize deletions
      val nDel = Rel.nrows delMat
      val nIns = Rel.nrows insMat
    in
      if nDel = 0 then
        if nIns = 0 then baseMat
        else Rel.materialize (Rel.unionAll (baseMat, insMat))
      else
        let
          val cols = Rel.columns baseMat
          val nBase = Rel.nrows baseMat
          val delCols = List.map (fn cd => Rel.colData (delMat, RelCol.dataName cd)) cols
          fun rowKeyAt (colList : RelCol.col_data list, r : int) : string =
            String.concat
              (List.map (fn cd =>
                case RelCol.showOptAt (cd, r) of
                  NONE => "N;"
                | SOME s => "V" ^ Int.toString (String.size s) ^ ":" ^ s ^ ";") colList)
          val delCounts : int ref StringTable.table = StringTable.new (Int.max (8, nDel * 2))
          val () =
            let
              fun scanDel r =
                if r >= nDel then ()
                else
                  let val k = rowKeyAt (delCols, r)
                  in
                    (case StringTable.find (delCounts, k) of
                       SOME cntRef => cntRef := !cntRef + 1
                     | NONE => StringTable.insert (delCounts, k, ref 1));
                    scanDel (r + 1)
                  end
            in
              scanDel 0
            end
          val keepIndices = DynArray.new (nBase, 0)
          val () =
            let
              fun scanBase r =
                if r >= nBase then ()
                else
                  let
                    val k = rowKeyAt (cols, r)
                    val keep =
                      case StringTable.find (delCounts, k) of
                        NONE => true
                      | SOME cntRef =>
                          if !cntRef > 0 then (cntRef := !cntRef - 1; false)
                          else true
                  in
                    if keep then DynArray.push (keepIndices, r) else ();
                    scanBase (r + 1)
                  end
            in
              scanBase 0
            end
          val keptVec = DynArray.toVector keepIndices
          val nKept = Vector.length keptVec
          val filteredCols =
            List.map (fn cd =>
              let val nm = RelCol.dataName cd
              in
                case RelCol.dataKind cd of
                  RelCol.KInt =>
                    let val col = RelCol.int nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KInt64 =>
                    let val col = RelCol.int64 nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KReal =>
                    let val col = RelCol.real nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KBool =>
                    let val col = RelCol.bool nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KString =>
                    let val col = RelCol.string nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KDate =>
                    let val col = RelCol.date nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | RelCol.KRational =>
                    let val col = RelCol.rational nm
                    in RelCol.tabulateOpt col nKept (fn i => RelCol.getOpt col (cd, Vector.sub (keptVec, i))) end
                | _ =>
                    RelCol.tabulateOpt (RelCol.string nm) nKept (fn i => RelCol.showOptAt (cd, Vector.sub (keptVec, i)))
              end) cols
          val filteredBase = Rel.fromColumns filteredCols
        in
          if nIns = 0 then filteredBase
          else Rel.materialize (Rel.unionAll (filteredBase, insMat))
        end
    end

  fun applyDelta {measureGroup : string, insertions : Rel.t, deletions : Rel.t} (c : t) : t =
    let
      val mg = findMeasureGroup (#baseSchema c, measureGroup)
      val mgLow = lowerAscii (#name mg)

      (* 1. Update FactRel if applicable *)
      val newFacts =
        List.map (fn (nm, f) =>
          if lowerAscii nm <> mgLow then (nm, f)
          else
            case f of
              CubeRolap.FactRel baseRel =>
                (nm, CubeRolap.FactRel (applyFactRelDelta (baseRel, insertions, deletions)))
            | CubeRolap.FactSqlite _ => (nm, f)) (#facts c)

      (* 2. Partition cuboids of mg into depth-compatible primary set (applied incrementally in O(|delta|))
            vs conflicting-depth cuboids (dropped before applyDelta and re-derived after). *)
      val mgStats =
        List.filter (fn (st : CubeStore.cuboid_stats) => lowerAscii (#measureGroup st) = mgLow)
          (CubeStore.listStats (#store c))
    in
      if List.null mgStats then
        {
          schema = #schema c,
          baseSchema = #baseSchema c,
          perspName = #perspName c,
          dims = #dims c,
          dimMap = #dimMap c,
          facts = newFacts,
          mode = #mode c,
          dialect = #dialect c,
          limits = #limits c,
          store = #store c,
          roleOpt = #roleOpt c,
          scenarioOpt = #scenarioOpt c,
          scriptStmts = #scriptStmts c,
          denseThreshold = #denseThreshold c
        }
      else
        let
          (* Choose finest depth per dimRole so covering cuboids are updated incrementally *)
          val finestDepthMap =
            List.foldl (fn (st : CubeStore.cuboid_stats, mp) =>
              List.foldl (fn ((r, d), m2) =>
                let val rl = lowerAscii r
                    val prev = Option.getOpt (StringMap.find (m2, rl), ~1)
                in StringMap.insert (m2, rl, Int.max (prev, d)) end) mp (#id st))
              StringMap.empty mgStats

          val primaryId =
            CubeMolap.normalizeId (
              StringMap.foldli (fn (rl, d, acc) =>
                let
                  val origName =
                    case StringMap.find (#dimMap c, rl) of
                      SOME dim => CubeDim.dimName dim
                    | NONE => rl
                in
                  (origName, d) :: acc
                end) [] finestDepthMap)

          fun isDepthCompatible (cid : CubeStore.cuboid_id) : bool =
            List.all (fn (r, d) =>
              case StringMap.find (finestDepthMap, lowerAscii r) of
                SOME fd => fd = d
              | NONE => false) cid

          val conflictingIds =
            List.mapPartial (fn (st : CubeStore.cuboid_stats) =>
              if isDepthCompatible (#id st) then NONE else SOME (#id st)) mgStats

          val stPrepared =
            List.foldl (fn (cid, st) => CubeStore.dropCuboid (#name mg, cid) st)
              (#store c) conflictingIds

          (* Augment insertions and deletions with surrogate IDs at primaryId depths *)
          val (dimKeyColsIns, insAug) =
            CubeRolap.buildCuboidSourceRel {
              mg = mg,
              dims = #dims c,
              fact = CubeRolap.FactRel insertions,
              id = primaryId
            }
            handle CubeRolap.RolapError msg => raise CubeError msg
          val (_, delAug) =
            CubeRolap.buildCuboidSourceRel {
              mg = mg,
              dims = #dims c,
              fact = CubeRolap.FactRel deletions,
              id = primaryId
            }
            handle CubeRolap.RolapError msg => raise CubeError msg

          val stAfterIvm =
            CubeStore.applyDelta {
              measureGroup = #name mg,
              dimKeyCols = dimKeyColsIns,
              measures = #measures mg,
              insertions = insAug,
              deletions = delAug
            } stPrepared

          val cMid : t = {
            schema = #schema c,
            baseSchema = #baseSchema c,
            perspName = #perspName c,
            dims = #dims c,
            dimMap = #dimMap c,
            facts = newFacts,
            mode = #mode c,
            dialect = #dialect c,
            limits = #limits c,
            store = stAfterIvm,
            roleOpt = #roleOpt c,
            scenarioOpt = #scenarioOpt c,
            scriptStmts = #scriptStmts c,
            denseThreshold = #denseThreshold c
          }

          (* Re-materialize any dropped cuboids (non-invertible or conflicting depth) from updated facts *)
          val remainingIds =
            List.foldl (fn (st : CubeStore.cuboid_stats, acc) =>
              if lowerAscii (#measureGroup st) = mgLow then #id st :: acc else acc)
              [] (CubeStore.listStats stAfterIvm)

          fun hasId (id : CubeStore.cuboid_id) : bool =
            List.exists (fn x => CubeMolap.compareId (x, id) = EQUAL) remainingIds

          val missingIds =
            List.filter (fn (st : CubeStore.cuboid_stats) => not (hasId (#id st))) mgStats

          val finalStore =
            List.foldl (fn (st : CubeStore.cuboid_stats, stAcc) =>
              materializeOneCuboid (cMid, mg, #id st, stAcc)
              handle CubeStore.StoreError _ => stAcc) stAfterIvm missingIds
        in
          {
            schema = #schema c,
            baseSchema = #baseSchema c,
            perspName = #perspName c,
            dims = #dims c,
            dimMap = #dimMap c,
            facts = newFacts,
            mode = #mode c,
            dialect = #dialect c,
            limits = #limits c,
            store = finalStore,
            roleOpt = #roleOpt c,
            scenarioOpt = #scenarioOpt c,
            scriptStmts = #scriptStmts c,
            denseThreshold = #denseThreshold c
          }
        end
    end

  fun refresh (c : t) : t =
    let
      val existing = CubeStore.listStats (#store c)
      val emptySt = CubeStore.empty (CubeStore.budgetBytes (#store c))
      val cEmpty : t = {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = emptySt,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
      val newStore =
        List.foldl (fn (st : CubeStore.cuboid_stats, stAcc) =>
          let val mg = findMeasureGroup (#baseSchema c, #measureGroup st)
          in
            materializeOneCuboid (cEmpty, mg, #id st, stAcc)
          end) emptySt existing
    in
      {
        schema = #schema c,
        baseSchema = #baseSchema c,
        perspName = #perspName c,
        dims = #dims c,
        dimMap = #dimMap c,
        facts = #facts c,
        mode = #mode c,
        dialect = #dialect c,
        limits = #limits c,
        store = newStore,
        roleOpt = #roleOpt c,
        scenarioOpt = #scenarioOpt c,
        scriptStmts = #scriptStmts c,
        denseThreshold = #denseThreshold c
      }
    end

  (* ---- MDX & Typed SML Query Execution, Planning, Drill-Through & Writeback ---- *)

  fun wrapEvalErrors (f : unit -> 'a) : 'a =
    f ()
    handle CubeEval.EvalError msg => raise CubeError msg
         | CubeMdxFns.EvalFail msg => raise CubeError msg
         | CubeRolap.RolapError msg => raise CubeError msg
         | CubeStore.StoreError msg => raise CubeError msg
         | CubeDim.DimError msg => raise CubeError msg
         | MdxParse.SyntaxError {message, ...} => raise CubeError message

  fun planSelect (c : t) (q : MdxAst.select_query) : CubePlan.t =
    wrapEvalErrors (fn () => CubeEval.planSelect c q)

  fun planMdx (c : t) (mdx : string) : CubePlan.t =
    wrapEvalErrors (fn () =>
      case MdxParse.parseWith (#limits c) mdx of
        MdxAst.SelectStmt q => CubeEval.planSelect c q
      | MdxAst.DrillthroughStmt {maxRows, query, ...} =>
          let
            val p = CubeEval.planSelect c query
            val mgName =
              case #measureGroups (#schema c) of
                mg :: _ => #name mg
              | [] => ""
          in
            CubePlan.make {
              cubeName = name c,
              mode = #mode c,
              root = CubePlan.DrillthroughScan {
                measureGroup = mgName,
                maxRows = maxRows,
                pushedSql = NONE
              },
              subcubes = CubePlan.subcubeRequests p,
              estimatedCost = CubePlan.estimatedCost p
            }
          end
      | MdxAst.UpdateCubeStmt _ =>
          raise CubeError "planMdx expects SELECT or DRILLTHROUGH statement")

  fun explainMdx (c : t) (mdx : string) : string =
    CubePlan.explain (planMdx c mdx)

  fun executeSelect (c : t) (q : MdxAst.select_query) : CellSet.t =
    wrapEvalErrors (fn () => CubeEval.executeSelect c q)

  fun executeMdx (c : t) (mdx : string) : CellSet.t =
    wrapEvalErrors (fn () =>
      case MdxParse.parseWith (#limits c) mdx of
        MdxAst.SelectStmt q => CubeEval.executeSelect c q
      | _ => raise CubeError "executeMdx expects an MDX SELECT statement")

  fun query (c : t) (q : CubeQuery.query) : CellSet.t =
    executeSelect c (CubeQuery.toSelectQuery q)

  fun drillthroughMdx (c : t) (mdx : string) : Rel.t =
    wrapEvalErrors (fn () =>
      case MdxParse.parseWith (#limits c) mdx of
        MdxAst.DrillthroughStmt spec => CubeEval.drillthroughSelect c spec
      | _ => raise CubeError "drillthroughMdx expects an MDX DRILLTHROUGH statement")

  fun drillthroughCell spec (c : t) : Rel.t =
    wrapEvalErrors (fn () => CubeEval.drillthroughCell c spec)

  fun updateCubeMdx (c : t) (mdx : string) : t * CubeWriteback.alloc_result =
    case MdxParse.parseWith (#limits c) mdx
         handle MdxParse.SyntaxError {message, ...} => raise CubeWriteback.WritebackError message of
      MdxAst.UpdateCubeStmt spec => CubeEval.updateCube c spec
    | _ => raise CubeError "updateCubeMdx expects an MDX UPDATE CUBE statement"

  (* ---- Ergonomic High-Level OLAP Navigation ---- *)

  fun slice {cols : string list, rows : string list, whereMuns : string list} (c : t) : CellSet.t =
    wrapEvalErrors (fn () =>
      let
        fun parseMunExpr (s : string) : MdxAst.expr =
          MdxAst.MunRef (MdxParse.parseMun s)
        val colAxis : MdxAst.axis_spec = {
          axis = MdxAst.AxisColumns,
          nonEmpty = false,
          expr = MdxAst.SetExpr (List.map parseMunExpr cols),
          having = NONE,
          dimProps = []
        }
        val axes =
          if List.null rows then [colAxis]
          else
            [colAxis,
             {
               axis = MdxAst.AxisRows,
               nonEmpty = false,
               expr = MdxAst.SetExpr (List.map parseMunExpr rows),
               having = NONE,
               dimProps = []
             }]
        val whereOpt =
          case whereMuns of
            [] => NONE
          | [m] => SOME (parseMunExpr m)
          | ms => SOME (MdxAst.TupleExpr (List.map parseMunExpr ms))
        val q = MdxAst.SelectQuery {
          withItems = [],
          axes = axes,
          from = MdxAst.FromCube (name c),
          whereSlicer = whereOpt,
          cellProps = []
        }
      in
        executeSelect c q
      end)

  fun rebuildQueryFromCellSet (c : t, cs : CellSet.t,
                               modifyAxis : MdxAst.axis_id * CellSet.axis_pos vector -> MdxAst.expr)
      : MdxAst.select_query =
    let
      fun posToExpr (pos : CellSet.axis_pos) : MdxAst.expr =
        let
          val ms = List.map (fn (mi : CubeDim.member_info) =>
            MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi))) (#members pos)
        in
          case ms of
            [m] => m
          | _ => MdxAst.TupleExpr ms
        end
      val axes =
        Vector.foldr (fn (ax : CellSet.axis, acc) =>
          let
            val axExpr = modifyAxis (#axisId ax, #positions ax)
            val spec : MdxAst.axis_spec = {
              axis = #axisId ax,
              nonEmpty = false,
              expr = axExpr,
              having = NONE,
              dimProps = []
            }
          in
            spec :: acc
          end) [] (CellSet.axes cs)
      val _ = posToExpr
      val whereOpt =
        case CellSet.slicer cs of
          [] => NONE
        | [mi] => SOME (MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi)))
        | ms => SOME (MdxAst.TupleExpr (List.map (fn (mi : CubeDim.member_info) =>
            MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi))) ms))
    in
      MdxAst.SelectQuery {
        withItems = [],
        axes = axes,
        from = MdxAst.FromCube (name c),
        whereSlicer = whereOpt,
        cellProps = []
      }
    end

  fun posToTupleExpr (pos : CellSet.axis_pos) : MdxAst.expr =
    let
      val ms = List.map (fn (mi : CubeDim.member_info) =>
        MdxAst.MunRef (MdxParse.parseMun (#uniqueName mi))) (#members pos)
    in
      case ms of
        [m] => m
      | _ => MdxAst.TupleExpr ms
    end

  fun memberMatchesMun (c : t, mi : CubeDim.member_info, memberMun : string) : bool =
    let val targetMunLow = lowerAscii (trimAscii memberMun)
    in
      lowerAscii (#uniqueName mi) = targetMunLow
      orelse lowerAscii (#name mi) = targetMunLow
      orelse
      (case findDimension (c, #dimName mi) of
         NONE => false
       | SOME dim =>
           let val h = Option.getOpt (CubeDim.findHierarchy (dim, #hierName mi), CubeDim.defaultHierarchy dim)
           in
             case CubeDim.memberByUniqueName (h, memberMun) of
               SOME m2 => #id m2 = #id mi
             | NONE => false
           end)
    end

  fun drillDown {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} (c : t) : CellSet.t =
    wrapEvalErrors (fn () =>
      let
        val targetOrd = MdxAst.axisOrdinal axis
        val q =
          rebuildQueryFromCellSet (c, cellSet, fn (axId, positions) =>
            if MdxAst.axisOrdinal axId <> targetOrd then
              MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
            else
              let
                fun expandPos (pos : CellSet.axis_pos) : MdxAst.expr list =
                  let
                    val baseExpr = posToTupleExpr pos
                    val ms = #members pos
                    fun findIdx (_, []) = NONE
                      | findIdx (i, (mi : CubeDim.member_info) :: rest) =
                          if memberMatchesMun (c, mi, memberMun)
                          then SOME (i, mi)
                          else findIdx (i + 1, rest)
                  in
                    case findIdx (0, ms) of
                      NONE => [baseExpr]
                    | SOME (idx, mi) =>
                        (case findDimension (c, #dimName mi) of
                           NONE => [baseExpr]
                         | SOME dim =>
                             let
                               val h = Option.getOpt (CubeDim.findHierarchy (dim, #hierName mi), CubeDim.defaultHierarchy dim)
                               val rawCh = CubeDim.children (h, #id mi)
                               val ch =
                                 case #roleOpt c of
                                   NONE => rawCh
                                 | SOME r => CubeSecurity.visibleMembers (r, h, rawCh)
                               fun replaceAt (i, [], _) = []
                                 | replaceAt (0, _ :: xs, y) = y :: xs
                                 | replaceAt (i, x :: xs, y) = x :: replaceAt (i - 1, xs, y)
                               val chExprs =
                                 Vector.foldr (fn (cid, acc) =>
                                   let
                                     val cmi = CubeDim.memberById (h, cid)
                                     val ms' = replaceAt (idx, ms, cmi)
                                     val segs = List.map (fn (m : CubeDim.member_info) =>
                                       MdxAst.MunRef (MdxParse.parseMun (#uniqueName m))) ms'
                                     val te = case segs of [s] => s | _ => MdxAst.TupleExpr segs
                                   in
                                     te :: acc
                                   end) [] ch
                             in
                               baseExpr :: chExprs
                             end)
                  end
                val expanded = Vector.foldr (fn (p, acc) => expandPos p @ acc) [] positions
              in
                MdxAst.SetExpr expanded
              end)
      in
        executeSelect c q
      end)

  fun rollUp {cellSet : CellSet.t, axis : MdxAst.axis_id, memberMun : string} (c : t) : CellSet.t =
    wrapEvalErrors (fn () =>
      let
        val targetOrd = MdxAst.axisOrdinal axis
        val q =
          rebuildQueryFromCellSet (c, cellSet, fn (axId, positions) =>
            if MdxAst.axisOrdinal axId <> targetOrd then
              MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
            else
              let
                (* Find parent info of target member *)
                val targetInfoOpt =
                  let
                    val len = Vector.length positions
                    fun scanP i =
                      if i >= len then NONE
                      else
                        let
                          val ms = #members (Vector.sub (positions, i))
                          fun scanM (_, []) = NONE
                            | scanM (j, (mi : CubeDim.member_info) :: rest) =
                                if memberMatchesMun (c, mi, memberMun)
                                then SOME (j, mi)
                                else scanM (j + 1, rest)
                        in
                          case scanM (0, ms) of
                            SOME r => SOME r
                          | NONE => scanP (i + 1)
                        end
                  in
                    scanP 0
                  end
              in
                case targetInfoOpt of
                  NONE =>
                    MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
                | SOME (mIdx, mi) =>
                    (case findDimension (c, #dimName mi) of
                       NONE =>
                         MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
                     | SOME dim =>
                         let
                           val h = Option.getOpt (CubeDim.findHierarchy (dim, #hierName mi), CubeDim.defaultHierarchy dim)
                         in
                           case CubeDim.parent (h, #id mi) of
                             NONE =>
                               MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
                           | SOME pid =>
                               let
                                 val parentAllowed =
                                   case #roleOpt c of
                                     NONE => true
                                   | SOME r => CubeSecurity.isMemberAllowed (r, h, pid)
                               in
                                 if not parentAllowed then
                                   MdxAst.SetExpr (Vector.foldr (fn (p, acc) => posToTupleExpr p :: acc) [] positions)
                                 else
                               let
                                 val pInfo = CubeDim.memberById (h, pid)
                                 val sibSet =
                                   Vector.foldl (fn (sid, st) => IntSet.add (st, sid))
                                     IntSet.empty (CubeDim.descendants (h, pid, NONE))
                                 fun replaceAt (0, _ :: xs, y) = y :: xs
                                   | replaceAt (i, x :: xs, y) = x :: replaceAt (i - 1, xs, y)
                                   | replaceAt (_, [], _) = []
                                 val seenTuples = ref StringSet.empty
                                 val outExprsRev =
                                   Vector.foldl (fn (pos, acc) =>
                                     let
                                       val ms = #members pos
                                       val ms' =
                                         if mIdx < List.length ms then
                                           let val curM = List.nth (ms, mIdx)
                                           in
                                             if lowerAscii (#dimName curM) = lowerAscii (#dimName mi)
                                                andalso lowerAscii (#hierName curM) = lowerAscii (#hierName mi)
                                                andalso IntSet.member (sibSet, #id curM)
                                             then
                                               replaceAt (mIdx, ms, pInfo)
                                             else ms
                                           end
                                         else ms
                                       val key =
                                         String.concatWith "|" (List.map (fn (m : CubeDim.member_info) => #uniqueName m) ms')
                                     in
                                       if StringSet.member (!seenTuples, key) then acc
                                       else
                                         (seenTuples := StringSet.add (!seenTuples, key);
                                          let
                                            val segs = List.map (fn (m : CubeDim.member_info) =>
                                              MdxAst.MunRef (MdxParse.parseMun (#uniqueName m))) ms'
                                            val te = case segs of [s] => s | _ => MdxAst.TupleExpr segs
                                          in
                                            te :: acc
                                          end)
                                     end) [] positions
                               in
                                 MdxAst.SetExpr (List.rev outExprsRev)
                               end
                               end
                         end)
              end)
      in
        executeSelect c q
      end)

  (* ---- Multi-Cube Catalog ---- *)

  fun makeCatalog {name : string, cubes : t list} : catalog =
    {name = name, cubes = cubes}

  fun catalogName (cat : catalog) : string = #name cat

  fun catalogCubes (cat : catalog) : t list = #cubes cat

  fun findCube (cat : catalog, cubeName : string) : t option =
    let val cLow = lowerAscii (stripBrackets cubeName)
    in List.find (fn c => lowerAscii (name c) = cLow) (#cubes cat) end

  fun executeInCatalog (cat : catalog) (mdx : string) : CellSet.t =
    let
      val stmt =
        MdxParse.parse mdx
        handle MdxParse.SyntaxError {message, ...} => raise CubeError message
      fun findSourceCube (MdxAst.SelectQuery sq) : string =
        case #from sq of
          MdxAst.FromCube nm => nm
        | MdxAst.FromSubselect sub => findSourceCube sub
    in
      case stmt of
        MdxAst.SelectStmt q =>
          let val cName = findSourceCube q
          in
            case findCube (cat, cName) of
              SOME c =>
                let
                  val stmtChecked =
                    MdxParse.parseWith (limits c) mdx
                    handle MdxParse.SyntaxError {message, ...} => raise CubeError message
                in
                  case stmtChecked of
                    MdxAst.SelectStmt qChecked => executeSelect c qChecked
                  | _ => raise CubeError "executeInCatalog expects an MDX SELECT statement"
                end
            | NONE => raise CubeError ("Cube '" ^ cName ^ "' not found in catalog '" ^ #name cat ^ "'")
          end
      | _ => raise CubeError "executeInCatalog expects an MDX SELECT statement"
    end
end
