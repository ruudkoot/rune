(* Internal ROLAP / HOLAP subcube batch execution, RelSqlite query pushdown,
   semi-additive Time reduction, parent-child unary operator rollup, and
   physical plan routing helpers. *)
structure CubeRolap =
struct
  exception RolapError of string

  (* ---- Public Internal Types ---- *)

  datatype fact_source =
      FactRel of Rel.t
    | FactSqlite of {
        db : Sqlite.db,
        table : string,
        cols : RelCol.any_col list
      }

  type subcube_req = {
    measureGroup : string,
    measures : string list,
    cuboidId : CubeStore.cuboid_id,
    dimFilters : (string * CubeDim.member_id list) list
  }

  datatype subcube_route =
      RouteMolap of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        layout : CubeStore.cuboid_layout,
        exact : bool
      }
    | RouteRolapRel of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        relPlanDesc : string
      }
    | RouteRolapSqlite of {
        measureGroup : string,
        cuboidId : CubeStore.cuboid_id,
        sqlPreview : string
      }

  type plan_info = {
    route : subcube_route,
    semiAdditive : (string * CubeSchema.agg_kind * string) list,
    parentChild : (string * string) list,
    estimatedCost : real
  }

  (* ---- String & General Utilities ---- *)

  val lowerAscii = CubeUtil.lowerAscii
  val trimAscii = CubeUtil.trimAscii

  fun dedupInts (xs : int list) : int list =
    let
      fun go ([], _, acc) = List.rev acc
        | go (x :: rest, seen, acc) =
            if IntSet.member (seen, x) then go (rest, seen, acc)
            else go (rest, IntSet.add (seen, x), x :: acc)
    in
      go (xs, IntSet.empty, [])
    end

  (* ---- Normalized Cell Cache ---- *)

  type cache_key = string * (string * CubeDim.member_id) list

  fun compareDimPair ((d1 : string, id1 : int), (d2 : string, id2 : int)) : order =
    case String.compare (d1, d2) of
      EQUAL => Int.compare (id1, id2)
    | ord => ord

  fun compareDimList ([], []) = EQUAL
    | compareDimList ([], _ :: _) = LESS
    | compareDimList (_ :: _, []) = GREATER
    | compareDimList (x :: xs, y :: ys) =
        case compareDimPair (x, y) of
          EQUAL => compareDimList (xs, ys)
        | ord => ord

  structure CacheKey =
  struct
    type ord_key = cache_key
    fun compare ((m1, d1), (m2, d2)) =
      case String.compare (m1, m2) of
        EQUAL => compareDimList (d1, d2)
      | ord => ord
  end
  structure CacheMap = OrdMapFn (CacheKey)

  type cell_cache = CubeVal.cell_val CacheMap.map

  val emptyCache : cell_cache = CacheMap.empty

  fun normCoords (coords : (string * CubeDim.member_id) list) : (string * CubeDim.member_id) list =
    ListSort.sort compareDimPair (List.map (fn (d, id) => (lowerAscii d, id)) coords)

  fun normCacheKey (measName : string, coords : (string * CubeDim.member_id) list) : cache_key =
    (lowerAscii measName, normCoords coords)

  fun lookupCell (cache : cell_cache, measName : string, coords : (string * CubeDim.member_id) list)
      : CubeVal.cell_val option =
    CacheMap.find (cache, normCacheKey (measName, coords))

  fun insertCell (cache : cell_cache, measName : string, coords : (string * CubeDim.member_id) list,
                  v : CubeVal.cell_val) : cell_cache =
    if CubeVal.isEmpty v then cache
    else CacheMap.insert (cache, normCacheKey (measName, coords), v)

  fun insertCellPreSorted (cache : cell_cache, measLower : string,
                           sortedCoords : (string * CubeDim.member_id) list,
                           v : CubeVal.cell_val) : cell_cache =
    if CubeVal.isEmpty v then cache
    else CacheMap.insert (cache, (measLower, sortedCoords), v)

  fun mergeCaches (c1 : cell_cache, c2 : cell_cache) : cell_cache =
    CacheMap.unionWith (fn (_, v2) => v2) (c1, c2)

  (* ---- Exec Stats Helpers ---- *)

  val emptyStats : CellSet.exec_stats = {
    molapHits = 0,
    rolapRelBatches = 0,
    rolapSqliteBatches = 0,
    sqliteRowsFetched = 0,
    calcPasses = 0,
    cellsEvaluated = 0,
    cellsNonEmpty = 0,
    pushedSqls = []
  }

  fun addStats (a : CellSet.exec_stats, b : CellSet.exec_stats) : CellSet.exec_stats = {
    molapHits = #molapHits a + #molapHits b,
    rolapRelBatches = #rolapRelBatches a + #rolapRelBatches b,
    rolapSqliteBatches = #rolapSqliteBatches a + #rolapSqliteBatches b,
    sqliteRowsFetched = #sqliteRowsFetched a + #sqliteRowsFetched b,
    calcPasses = #calcPasses a + #calcPasses b,
    cellsEvaluated = #cellsEvaluated a + #cellsEvaluated b,
    cellsNonEmpty = #cellsNonEmpty a + #cellsNonEmpty b,
    pushedSqls = #pushedSqls a @ #pushedSqls b
  }

  (* ---- Member Key Comparison & Mapping ---- *)

  fun keyRank (k : CubeDim.member_key) : int =
    case k of
      CubeDim.KInt _ => 0
    | CubeDim.KInt64 _ => 1
    | CubeDim.KReal _ => 2
    | CubeDim.KString _ => 3
    | CubeDim.KDate _ => 4
    | CubeDim.KBool _ => 5

  fun compareMemberKey (a : CubeDim.member_key, b : CubeDim.member_key) : order =
    let
      val ra = keyRank a
      val rb = keyRank b
    in
      if ra <> rb then Int.compare (ra, rb)
      else
        case (a, b) of
          (CubeDim.KInt x, CubeDim.KInt y) => Int.compare (x, y)
        | (CubeDim.KInt64 x, CubeDim.KInt64 y) => Int64.compare (x, y)
        | (CubeDim.KReal x, CubeDim.KReal y) => (#compare OrdHash.realTotal) (x, y)
        | (CubeDim.KString x, CubeDim.KString y) => String.compare (x, y)
        | (CubeDim.KDate x, CubeDim.KDate y) => CivilDate.compare (x, y)
        | (CubeDim.KBool x, CubeDim.KBool y) =>
            (case (x, y) of
               (false, true) => LESS
             | (true, false) => GREATER
             | _ => EQUAL)
        | _ => EQUAL
    end

  structure MemberKeyOrd =
  struct
    type ord_key = CubeDim.member_key
    val compare = compareMemberKey
  end
  structure MemberKeyMap = OrdMapFn (MemberKeyOrd)
  structure MemberKeySet = OrdSetFn (MemberKeyOrd)

  fun findKeyIds (mp : CubeDim.member_id list MemberKeyMap.map, k : CubeDim.member_key) : CubeDim.member_id list =
    case MemberKeyMap.find (mp, k) of
      SOME ids => ids
    | NONE =>
        (case k of
           CubeDim.KInt n =>
             (case MemberKeyMap.find (mp, CubeDim.KInt64 (Int64.fromInt n)) of
                SOME ids => ids
              | NONE => [])
         | CubeDim.KInt64 n64 =>
             (let val i = Int64.toInt n64
              in
                case MemberKeyMap.find (mp, CubeDim.KInt i) of
                  SOME ids => ids
                | NONE => []
              end handle General.Overflow => [])
         | CubeDim.KString s =>
             let
               val dOpt = SOME (CalendarFormat.fromIsoDate s) handle CivilDate.CalendarError _ => NONE
             in
               case dOpt of
                 SOME d => (case MemberKeyMap.find (mp, CubeDim.KDate d) of SOME ids => ids | NONE => [])
               | NONE => []
             end
         | CubeDim.KDate d =>
             (case MemberKeyMap.find (mp, CubeDim.KString (CalendarFormat.toIsoDate d)) of
                SOME ids => ids
              | NONE => [])
         | _ => [])

  fun memberInKeySet (ks : MemberKeySet.set, k : CubeDim.member_key) : bool =
    if MemberKeySet.member (ks, k) then true
    else
      case k of
        CubeDim.KInt n => MemberKeySet.member (ks, CubeDim.KInt64 (Int64.fromInt n))
      | CubeDim.KInt64 n64 =>
          (MemberKeySet.member (ks, CubeDim.KInt (Int64.toInt n64))
           handle General.Overflow => false)
      | CubeDim.KString s =>
          (MemberKeySet.member (ks, CubeDim.KDate (CalendarFormat.fromIsoDate s))
           handle CivilDate.CalendarError _ => false)
      | CubeDim.KDate d =>
          MemberKeySet.member (ks, CubeDim.KString (CalendarFormat.toIsoDate d))
      | _ => false

  (* ---- Dimension & Hierarchy Resolution ---- *)

  fun findDimForUsage (dims : CubeDim.dimension list, du : CubeSchema.dim_usage) : CubeDim.dimension =
    let
      val rLow = lowerAscii (#roleName du)
      val dLow = lowerAscii (#dimName du)
    in
      case List.find (fn d => lowerAscii (CubeDim.dimName d) = rLow) dims of
        SOME d => d
      | NONE =>
          (case List.find (fn d => lowerAscii (CubeDim.dimName d) = dLow) dims of
             SOME d => d
           | NONE =>
               raise RolapError ("Dimension '" ^ #roleName du ^ "' (dimName '" ^ #dimName du
                                 ^ "') not found in cube dimensions"))
    end

  fun resolveHier (dim : CubeDim.dimension, hierOverrides : (string * string) list,
                   roleName : string) : CubeDim.hierarchy =
    let val rLow = lowerAscii roleName
    in
      case List.find (fn (r, _) => lowerAscii r = rLow) hierOverrides of
        SOME (_, hName) =>
          (case CubeDim.findHierarchy (dim, hName) of
             SOME h => h
           | NONE =>
               raise RolapError ("Hierarchy '" ^ hName ^ "' not found in dimension '" ^ roleName ^ "'"))
      | NONE => CubeDim.defaultHierarchy dim
    end

  fun hierHasNonPlusOps (h : CubeDim.hierarchy) : bool =
    if CubeDim.hierKind h <> CubeDim.ParentChild then false
    else
      let
        val n = CubeDim.memberCount h
        fun scan i =
          if i >= n then false
          else
            case #unaryOp (CubeDim.memberById (h, i)) of
              CubeDim.OpPlus => scan (i + 1)
            | _ => true
      in
        scan 0
      end

  type resolved_dim = {
    du : CubeSchema.dim_usage,
    dim : CubeDim.dimension,
    hier : CubeDim.hierarchy,
    grantOpt : CubeSecurity.hierarchy_grant option,
    visualTotals : bool,
    hasVisRestriction : bool,
    hasExtraFilter : bool,
    isAllowed : CubeDim.member_id -> bool,
    isPcNonPlus : bool,
    targets : CubeDim.member_id list,
    targetSet : IntSet.set,
    isAllOnly : bool,
    allowedLeafIds : CubeDim.member_id list,
    allowedKeys : CubeDim.member_key list,
    allowedKeySet : MemberKeySet.set,
    keyToMembers : CubeDim.member_id list MemberKeyMap.map
  }

  fun resolveDimContext (roleOpt : CubeSecurity.role option,
                         hierOverrides : (string * string) list,
                         extraDimFilters : (string * string * CubeDim.member_id list) list,
                         req : subcube_req,
                         dims : CubeDim.dimension list)
                        (du : CubeSchema.dim_usage) : resolved_dim =
    let
      val roleName = #roleName du
      val rLow = lowerAscii roleName
      val dim = findDimForUsage (dims, du)
      val h = resolveHier (dim, hierOverrides, roleName)
      val grantOpt =
        Option.mapPartial (fn r => CubeSecurity.grantForHierarchy (r, roleName, CubeDim.hierName h)) roleOpt
      val visualTotals =
        case grantOpt of
          SOME g => #visualTotals g
        | NONE => false
      val hasVisRestriction =
        visualTotals andalso
        (case grantOpt of
           SOME g => Option.isSome (#allowedMembers g) orelse not (List.null (#deniedMembers g))
         | NONE => false)
      val isAllowed : CubeDim.member_id -> bool =
        if not hasVisRestriction then (fn _ => true)
        else
          case roleOpt of
            NONE => (fn _ => true)
          | SOME r => (fn id => CubeSecurity.isMemberAllowed (r, h, id))

      val isPcNonPlus = hierHasNonPlusOps h

      val targets : CubeDim.member_id list =
        case List.find (fn (r, _) => lowerAscii r = rLow) (#dimFilters req) of
          SOME (_, ids) => dedupInts ids
        | NONE =>
            (case List.find (fn (r, _) => lowerAscii r = rLow) (#cuboidId req) of
               SOME (_, depth) =>
                 let
                   val mems = CubeDim.levelMembers (h, depth)
                   val ids = Vector.map #id mems
                   val visIds =
                     case roleOpt of
                       NONE => ids
                     | SOME r => CubeSecurity.visibleMembers (r, h, ids)
                 in
                   Vector.foldr op:: [] visIds
                 end
             | NONE => [#id (CubeDim.defaultMember h)])

      val targetSet = IntSet.fromList targets
      val isAllOnly =
        case targets of
          [id] =>
            (id >= 0 andalso id < CubeDim.memberCount h
             andalso #isAll (CubeDim.memberById (h, id)))
        | _ => false

      val includeNonLeaves = CubeDim.hierKind h = CubeDim.ParentChild

      (* Collect contributing leaf (and for ParentChild, descendant) member IDs under targets *)
      val contribIds : CubeDim.member_id list =
        let
          val seen = ref IntSet.empty
          val acc = ref ([] : CubeDim.member_id list)
          fun addIfOk id =
            if not (IntSet.member (!seen, id)) andalso isAllowed id then
              (seen := IntSet.add (!seen, id);
               acc := id :: (!acc))
            else ()
          fun collectFor tId =
            if tId < 0 orelse tId >= CubeDim.memberCount h then ()
            else if includeNonLeaves then
              let
                val mi = CubeDim.memberById (h, tId)
                val () = if not (#isAll mi) then addIfOk tId else ()
                val desc = CubeDim.descendants (h, tId, NONE)
              in
                Vector.app (fn dId =>
                  if not (#isAll (CubeDim.memberById (h, dId))) then addIfOk dId else ()) desc
              end
            else
              let
                val lvs = CubeDim.leaves (h, tId)
              in
                Vector.app (fn (lf, _) => addIfOk lf) lvs
              end
          val () = List.app collectFor targets
        in
          List.rev (!acc)
        end

      val matchingExtras =
        List.filter (fn (dr, _, _) => lowerAscii dr = rLow) extraDimFilters
      val hasExtraFilter = not (List.null matchingExtras)

      fun collectExtraKeySet (hn : string, mids : CubeDim.member_id list) : MemberKeySet.set =
        let
          val eh =
            case CubeDim.findHierarchy (dim, hn) of
              SOME h' => h'
            | NONE => raise RolapError ("Hierarchy '" ^ hn ^ "' not found in dimension '" ^ roleName ^ "'")
          val ehGrantOpt =
            Option.mapPartial (fn r => CubeSecurity.grantForHierarchy (r, roleName, CubeDim.hierName eh)) roleOpt
          val ehVisualTotals =
            case ehGrantOpt of SOME g => #visualTotals g | NONE => false
          val ehHasVis =
            ehVisualTotals andalso
            (case ehGrantOpt of
               SOME g => Option.isSome (#allowedMembers g) orelse not (List.null (#deniedMembers g))
             | NONE => false)
          val ehAllowed =
            if not ehHasVis then (fn _ => true)
            else
              case roleOpt of
                NONE => (fn _ => true)
              | SOME r => (fn id => CubeSecurity.isMemberAllowed (r, eh, id))
          val ehPc = CubeDim.hierKind eh = CubeDim.ParentChild
          val nEh = CubeDim.memberCount eh
          val ksRef = ref MemberKeySet.empty
          val () =
            List.app (fn eId =>
              if eId < 0 orelse eId >= nEh then ()
              else if ehPc then
                let
                  val mi = CubeDim.memberById (eh, eId)
                  val () =
                    if not (#isAll mi) andalso ehAllowed eId then
                      ksRef := MemberKeySet.add (!ksRef, #key mi)
                    else ()
                  val desc = CubeDim.descendants (eh, eId, NONE)
                in
                  Vector.app (fn dId =>
                    let val dmi = CubeDim.memberById (eh, dId)
                    in
                      if not (#isAll dmi) andalso ehAllowed dId then
                        ksRef := MemberKeySet.add (!ksRef, #key dmi)
                      else ()
                    end) desc
                end
              else
                let val lvs = CubeDim.leaves (eh, eId)
                in
                  Vector.app (fn (lf, _) =>
                    if ehAllowed lf then
                      ksRef := MemberKeySet.add (!ksRef, #key (CubeDim.memberById (eh, lf)))
                    else ()) lvs
                end) (dedupInts mids)
        in
          !ksRef
        end

      val finalContribIds : CubeDim.member_id list =
        if not hasExtraFilter then contribIds
        else
          let
            val initKs =
              List.foldl (fn (id, s) =>
                MemberKeySet.add (s, #key (CubeDim.memberById (h, id)))) MemberKeySet.empty contribIds
            val intersectedKs =
              List.foldl (fn ((_, hn, mids), accKs) =>
                MemberKeySet.intersection (accKs, collectExtraKeySet (hn, mids))) initKs matchingExtras
          in
            List.filter (fn id =>
              MemberKeySet.member (intersectedKs, #key (CubeDim.memberById (h, id)))) contribIds
          end

      val keyToMembersRef = ref MemberKeyMap.empty
      val allowedKeysRef = ref ([] : CubeDim.member_key list)
      val allowedKeySetRef = ref MemberKeySet.empty

      val () =
        List.app (fn id =>
          let
            val k = #key (CubeDim.memberById (h, id))
            val prev = case MemberKeyMap.find (!keyToMembersRef, k) of SOME xs => xs | NONE => []
          in
            keyToMembersRef := MemberKeyMap.insert (!keyToMembersRef, k, id :: prev);
            if not (MemberKeySet.member (!allowedKeySetRef, k)) then
              (allowedKeySetRef := MemberKeySet.add (!allowedKeySetRef, k);
               allowedKeysRef := k :: (!allowedKeysRef))
            else ()
          end) finalContribIds
    in
      {
        du = du,
        dim = dim,
        hier = h,
        grantOpt = grantOpt,
        visualTotals = visualTotals,
        hasVisRestriction = hasVisRestriction,
        hasExtraFilter = hasExtraFilter,
        isAllowed = isAllowed,
        isPcNonPlus = isPcNonPlus,
        targets = targets,
        targetSet = targetSet,
        isAllOnly = isAllOnly,
        allowedLeafIds = finalContribIds,
        allowedKeys = List.rev (!allowedKeysRef),
        allowedKeySet = !allowedKeySetRef,
        keyToMembers = !keyToMembersRef
      }
    end

  (* ---- Relational Predicate & Column Helpers ---- *)

  fun findColInList (cols : RelCol.any_col list, name : string) : RelCol.any_col option =
    List.find (fn c => RelCol.anyName c = name) cols

  fun schemaColKind (src : fact_source, colName : string) : RelCol.col_kind =
    case src of
      FactRel r =>
        (if not (Rel.hasCol (r, colName)) then
           raise RolapError ("Fact relation missing column '" ^ colName ^ "'")
         else
           RelCol.dataKind (Rel.colData (r, colName)))
    | FactSqlite {cols, table, ...} =>
        (case findColInList (cols, colName) of
           SOME c => RelCol.anyKind c
         | NONE =>
             raise RolapError ("FactSqlite table '" ^ table ^ "' missing column '" ^ colName ^ "'"))

  fun makeFactBaseRel (src : fact_source) : Rel.t =
    case src of
      FactRel r => r
    | FactSqlite {db, table, cols} => RelSqlite.scanTable (db, table, cols)

  fun isSqliteSource (FactSqlite _) = true
    | isSqliteSource (FactRel _) = false

  fun buildKeyInFilter (colName : string, colKind : RelCol.col_kind,
                        keys : CubeDim.member_key list, keySet : MemberKeySet.set,
                        forSqlite : bool) : bool RelExpr.t option =
    let
      fun convertIntKeys () =
        List.mapPartial (fn CubeDim.KInt n => SOME n
                          | CubeDim.KInt64 n64 => (SOME (Int64.toInt n64) handle General.Overflow => NONE)
                          | _ => NONE) keys
      fun convertInt64Keys () =
        List.mapPartial (fn CubeDim.KInt64 n64 => SOME n64
                          | CubeDim.KInt n => SOME (Int64.fromInt n)
                          | _ => NONE) keys
      fun convertRealKeys () =
        List.mapPartial (fn CubeDim.KReal r => SOME r
                          | CubeDim.KInt n => SOME (Real.fromInt n)
                          | CubeDim.KInt64 n64 => SOME (Real.fromLargeInt (Int64.toLarge n64))
                          | _ => NONE) keys
      fun convertStrKeys () =
        List.mapPartial (fn CubeDim.KString s => SOME s
                          | CubeDim.KDate d => SOME (CalendarFormat.toIsoDate d)
                          | k => SOME (CubeDim.memberKeyToString k)) keys
      fun convertDateKeys () =
        List.mapPartial (fn CubeDim.KDate d => SOME d
                          | CubeDim.KString s =>
                              (SOME (CalendarFormat.fromIsoDate s) handle CivilDate.CalendarError _ => NONE)
                          | _ => NONE) keys
      fun convertBoolKeys () =
        List.mapPartial (fn CubeDim.KBool b => SOME b | _ => NONE) keys

      val useIsIn =
        if forSqlite then List.length keys <= 500
        else List.length keys <= 32
    in
      if List.null keys then NONE
      else if forSqlite andalso not useIsIn then NONE
      else if useIsIn then
        case colKind of
          RelCol.KInt =>
            (case convertIntKeys () of
               [] => NONE
             | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.int colName), RelExpr.litInt v))
             | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.int colName), vs)))
        | RelCol.KInt64 =>
            (case convertInt64Keys () of
               [] => NONE
             | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.int64 colName), RelExpr.litInt64 v))
             | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.int64 colName), vs)))
        | RelCol.KReal =>
            (let val rs = convertRealKeys ()
             in
               if forSqlite andalso List.exists (fn r => not (Real.isFinite r)) rs then NONE
               else
                 case rs of
                   [] => NONE
                 | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.real colName), RelExpr.litReal v))
                 | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.real colName), vs))
             end)
        | RelCol.KString =>
            (case convertStrKeys () of
               [] => NONE
             | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.string colName), RelExpr.litStr v))
             | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.string colName), vs)))
        | RelCol.KDate =>
            (case convertDateKeys () of
               [] => NONE
             | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.date colName), RelExpr.litDate v))
             | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.date colName), vs)))
        | RelCol.KBool =>
            (case convertBoolKeys () of
               [] => NONE
             | [v] => SOME (RelExpr.eq (RelExpr.col (RelCol.bool colName), RelExpr.litBool v))
             | vs => SOME (RelExpr.isIn (RelExpr.col (RelCol.bool colName), vs)))
        | _ => NONE
      else
        (* Fast O(1) OrdSet membership filter for FactRel when key list > 32 *)
        case colKind of
          RelCol.KInt =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KInt v)) (RelExpr.col (RelCol.int colName)))
        | RelCol.KInt64 =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KInt64 v)) (RelExpr.col (RelCol.int64 colName)))
        | RelCol.KReal =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KReal v)) (RelExpr.col (RelCol.real colName)))
        | RelCol.KString =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KString v)) (RelExpr.col (RelCol.string colName)))
        | RelCol.KDate =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KDate v)) (RelExpr.col (RelCol.date colName)))
        | RelCol.KBool =>
            SOME (RelExpr.map (fn v => memberInKeySet (keySet, CubeDim.KBool v)) (RelExpr.col (RelCol.bool colName)))
        | _ => NONE
    end

  fun anyColForNameKind (name : string, k : RelCol.col_kind) : RelCol.any_col =
    case k of
      RelCol.KInt => RelCol.any (RelCol.int name)
    | RelCol.KInt64 => RelCol.any (RelCol.int64 name)
    | RelCol.KReal => RelCol.any (RelCol.real name)
    | RelCol.KBool => RelCol.any (RelCol.bool name)
    | RelCol.KString => RelCol.any (RelCol.string name)
    | RelCol.KDate => RelCol.any (RelCol.date name)
    | RelCol.KRational => RelCol.any (RelCol.rational name)
    | _ => raise RolapError ("Unsupported column kind '" ^ RelCol.kindToString k ^ "' on '" ^ name ^ "'")

  datatype col_key_reader =
      CKInt of int RelCol.col * RelCol.col_data
    | CKInt64 of Int64.int RelCol.col * RelCol.col_data
    | CKReal of real RelCol.col * RelCol.col_data
    | CKBool of bool RelCol.col * RelCol.col_data
    | CKString of string RelCol.col * RelCol.col_data
    | CKDate of CivilDate.t RelCol.col * RelCol.col_data

  fun makeKeyReader (d : RelCol.col_data) : col_key_reader =
    let val nm = RelCol.dataName d
    in
      case RelCol.dataKind d of
        RelCol.KInt => CKInt (RelCol.int nm, d)
      | RelCol.KInt64 => CKInt64 (RelCol.int64 nm, d)
      | RelCol.KReal => CKReal (RelCol.real nm, d)
      | RelCol.KBool => CKBool (RelCol.bool nm, d)
      | RelCol.KString => CKString (RelCol.string nm, d)
      | RelCol.KDate => CKDate (RelCol.date nm, d)
      | k => raise RolapError ("Unsupported key column kind '" ^ RelCol.kindToString k ^ "' on '" ^ nm ^ "'")
    end

  fun readMemberKeyOpt (rd : col_key_reader, row : int) : CubeDim.member_key option =
    case rd of
      CKInt (c, d) => Option.map CubeDim.KInt (RelCol.getOpt c (d, row))
    | CKInt64 (c, d) => Option.map CubeDim.KInt64 (RelCol.getOpt c (d, row))
    | CKReal (c, d) => Option.map CubeDim.KReal (RelCol.getOpt c (d, row))
    | CKBool (c, d) => Option.map CubeDim.KBool (RelCol.getOpt c (d, row))
    | CKString (c, d) => Option.map CubeDim.KString (RelCol.getOpt c (d, row))
    | CKDate (c, d) => Option.map CubeDim.KDate (RelCol.getOpt c (d, row))

  (* ---- Rational & Numeric Conversions ---- *)

  fun realToRatSafe (r : real) : Rational.t =
    if not (Real.isFinite r) then
      raise RolapError "Non-finite real encountered during PrecRational conversion"
    else
      case Rational.fromRealExact r of
        SOME q => q
      | NONE => Rational.zero

  fun realToInt64Safe (r : real) : Int64.int =
    if not (Real.isFinite r) then
      raise RolapError "Non-finite real encountered during PrecInt64 conversion"
    else
      (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
       handle General.Overflow => raise RolapError "Real value overflows Int64"
            | General.Domain => raise RolapError "Non-finite real encountered during PrecInt64 conversion")

  fun ratToInt64Safe (q : Rational.t) : Int64.int =
    Int64.fromLarge (Rational.trunc q)
    handle General.Overflow => raise RolapError "Rational value overflows Int64"

  fun realTotalLess (a : real, b : real) : bool =
    (#compare OrdHash.realTotal) (a, b) = LESS

  fun realTotalGreater (a : real, b : real) : bool =
    (#compare OrdHash.realTotal) (a, b) = GREATER

  fun parseRatStr (s : string) : Rational.t =
    let val t = trimAscii s
    in
      case Rational.fromString t of
        SOME q => q
      | NONE =>
          (case CubeUtil.parseDecimalParts true t of
             SOME {neg, digits, exp10} =>
               (case IntInf.fromString digits of
                  NONE => raise RolapError ("Cannot parse rational value '" ^ s ^ "'")
                | SOME mag =>
                    let
                      val signed = if neg then IntInf.~ mag else mag
                      val ten = IntInf.fromInt 10
                    in
                      if exp10 >= 0 then
                        Rational.fromIntInf (IntInf.* (signed, IntInf.pow (ten, exp10)))
                      else
                        Rational.make (signed, IntInf.pow (ten, ~exp10))
                    end)
           | NONE => raise RolapError ("Cannot parse rational value '" ^ s ^ "'"))
    end

  val ratOptOrdHash : Rational.t option OrdHash.t =
    OrdHash.option OrdHash.rational

  (* ---- Measure Cell Accumulation & Rollup ---- *)

  datatype val_acc =
      VASumReal of real ref * bool ref
    | VASumInt64 of Int64.int ref * bool ref
    | VASumRat of Rational.t ref * bool ref
    | VAMinReal of real ref * bool ref
    | VAMinInt64 of Int64.int ref * bool ref
    | VAMinRat of Rational.t ref * bool ref
    | VAMaxReal of real ref * bool ref
    | VAMaxInt64 of Int64.int ref * bool ref
    | VAMaxRat of Rational.t ref * bool ref
    | VAAvgReal of real ref * Int64.int ref
    | VAAvgInt64 of Int64.int ref * Int64.int ref
    | VAAvgRat of Rational.t ref * Int64.int ref

  fun newValAcc (agg : CubeSchema.agg_kind, prec : CubeSchema.precision_mode) : val_acc =
    case agg of
      CubeSchema.AggMin =>
        (case prec of
           CubeSchema.PrecReal => VAMinReal (ref 0.0, ref false)
         | CubeSchema.PrecInt64 => VAMinInt64 (ref (0 : Int64.int), ref false)
         | CubeSchema.PrecRational => VAMinRat (ref Rational.zero, ref false))
    | CubeSchema.AggMax =>
        (case prec of
           CubeSchema.PrecReal => VAMaxReal (ref 0.0, ref false)
         | CubeSchema.PrecInt64 => VAMaxInt64 (ref (0 : Int64.int), ref false)
         | CubeSchema.PrecRational => VAMaxRat (ref Rational.zero, ref false))
    | CubeSchema.AggAvg =>
        (case prec of
           CubeSchema.PrecReal => VAAvgReal (ref 0.0, ref (0 : Int64.int))
         | CubeSchema.PrecInt64 => VAAvgInt64 (ref (0 : Int64.int), ref (0 : Int64.int))
         | CubeSchema.PrecRational => VAAvgRat (ref Rational.zero, ref (0 : Int64.int)))
    | _ =>
        (case prec of
           CubeSchema.PrecReal => VASumReal (ref 0.0, ref false)
         | CubeSchema.PrecInt64 => VASumInt64 (ref (0 : Int64.int), ref false)
         | CubeSchema.PrecRational => VASumRat (ref Rational.zero, ref false))

  datatype row_meas_val =
      RMVEmpty
    | RMVReal of real
    | RMVInt64 of Int64.int
    | RMVRat of Rational.t
    | RMVAvgReal of real * Int64.int
    | RMVAvgInt64 of Int64.int * Int64.int
    | RMVAvgRat of Rational.t * Int64.int

  fun stepValAcc (acc : val_acc, v : row_meas_val) : unit =
    case (acc, v) of
      (_, RMVEmpty) => ()
    | (VASumReal (r, s), RMVReal x) => (r := !r + x; s := true)
    | (VASumInt64 (r, s), RMVInt64 x) => (r := Int64.+ (!r, x); s := true)
    | (VASumRat (r, s), RMVRat x) => (r := Rational.+ (!r, x); s := true)
    | (VAMinReal (r, s), RMVReal x) =>
        if not (!s) orelse realTotalLess (x, !r) then (r := x; s := true) else ()
    | (VAMinInt64 (r, s), RMVInt64 x) =>
        if not (!s) orelse Int64.< (x, !r) then (r := x; s := true) else ()
    | (VAMinRat (r, s), RMVRat x) =>
        if not (!s) orelse Rational.< (x, !r) then (r := x; s := true) else ()
    | (VAMaxReal (r, s), RMVReal x) =>
        if not (!s) orelse realTotalGreater (x, !r) then (r := x; s := true) else ()
    | (VAMaxInt64 (r, s), RMVInt64 x) =>
        if not (!s) orelse Int64.> (x, !r) then (r := x; s := true) else ()
    | (VAMaxRat (r, s), RMVRat x) =>
        if not (!s) orelse Rational.> (x, !r) then (r := x; s := true) else ()
    | (VAAvgReal (sr, cr), RMVAvgReal (sx, cx)) =>
        if cx > (0 : Int64.int) then (sr := !sr + sx; cr := Int64.+ (!cr, cx)) else ()
    | (VAAvgInt64 (sr, cr), RMVAvgInt64 (sx, cx)) =>
        if cx > (0 : Int64.int) then (sr := Int64.+ (!sr, sx); cr := Int64.+ (!cr, cx)) else ()
    | (VAAvgRat (sr, cr), RMVAvgRat (sx, cx)) =>
        if cx > (0 : Int64.int) then (sr := Rational.+ (!sr, sx); cr := Int64.+ (!cr, cx)) else ()
    | _ => ()

  fun finishValAcc (acc : val_acc) : CubeVal.cell_val =
    case acc of
      VASumReal (r, s) => if !s then CubeVal.VReal (!r) else CubeVal.Empty
    | VASumInt64 (r, s) => if !s then CubeVal.VInt64 (!r) else CubeVal.Empty
    | VASumRat (r, s) => if !s then CubeVal.VRational (!r) else CubeVal.Empty
    | VAMinReal (r, s) => if !s then CubeVal.VReal (!r) else CubeVal.Empty
    | VAMinInt64 (r, s) => if !s then CubeVal.VInt64 (!r) else CubeVal.Empty
    | VAMinRat (r, s) => if !s then CubeVal.VRational (!r) else CubeVal.Empty
    | VAMaxReal (r, s) => if !s then CubeVal.VReal (!r) else CubeVal.Empty
    | VAMaxInt64 (r, s) => if !s then CubeVal.VInt64 (!r) else CubeVal.Empty
    | VAMaxRat (r, s) => if !s then CubeVal.VRational (!r) else CubeVal.Empty
    | VAAvgReal (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VReal (!sr / Real.fromLargeInt (Int64.toLarge (!cr)))
    | VAAvgInt64 (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VRational (Rational.make (Int64.toLarge (!sr), Int64.toLarge (!cr)))
    | VAAvgRat (sr, cr) =>
        if !cr <= (0 : Int64.int) then CubeVal.Empty
        else CubeVal.VRational (Rational./ (!sr, Rational.fromIntInf (Int64.toLarge (!cr))))

  (* ---- Relational Aggregate Building for Additive / Avg / SemiAdditive ---- *)

  datatype meas_agg_plan =
      MAggCountRow of {outColName : string, prec : CubeSchema.precision_mode}
    | MAggSingle of {
        outColName : string,
        agg : RelExpr.agg,
        readRow : Rel.t -> int -> row_meas_val
      }
    | MAggAvg of {
        sumAgg : RelExpr.agg,
        cntAgg : RelExpr.agg,
        readRow : Rel.t -> int -> row_meas_val
      }
    | MAggFoldRat of {
        outColName : string,
        agg : RelExpr.agg,
        readRow : Rel.t -> int -> row_meas_val
      }
    | MAggFallbackScanRat of {
        meas : CubeSchema.measure_def,
        effAgg : CubeSchema.agg_kind,
        srcColName : string
      }

  fun buildSingleAggPlan (idx : int, m : CubeSchema.measure_def, effAgg : CubeSchema.agg_kind,
                          src : fact_source) : meas_agg_plan =
    let
      val pfx = "__m" ^ Int.toString idx ^ "_"
      val sc = #sourceCol m
      val prec = #precision m
      val forSqlite = isSqliteSource src
    in
      case effAgg of
        CubeSchema.AggCount =>
          if sc = "" then
            MAggCountRow {outColName = "__cube_row_cnt", prec = prec}
          else
            let
              val srcKind = schemaColKind (src, sc)
              val outC = RelCol.int (pfx ^ "cnt")
              val ag = RelExpr.Agg.countNonNull (outC, anyColForNameKind (sc, srcKind))
              fun rd rel =
                let val d = Rel.colData (rel, pfx ^ "cnt")
                in
                  fn row =>
                    case RelCol.getOpt outC (d, row) of
                      NONE => RMVEmpty
                    | SOME n =>
                        (case prec of
                           CubeSchema.PrecReal => RMVReal (Real.fromInt n)
                         | CubeSchema.PrecInt64 => RMVInt64 (Int64.fromInt n)
                         | CubeSchema.PrecRational => RMVRat (Rational.fromInt n))
                end
            in
              MAggSingle {outColName = pfx ^ "cnt", agg = ag, readRow = rd}
            end
      | CubeSchema.AggSum =>
          let
            val srcKind = schemaColKind (src, sc)
          in
            case prec of
              CubeSchema.PrecReal =>
                let
                  val outC = RelCol.real (pfx ^ "sum")
                  val ag =
                    case srcKind of
                      RelCol.KReal => RelExpr.Agg.sum (outC, RelCol.real sc)
                    | RelCol.KInt => RelExpr.Agg.sumExpr outC (RelExpr.toReal (RelExpr.col (RelCol.int sc)))
                    | RelCol.KInt64 => RelExpr.Agg.sumExpr outC (RelExpr.int64ToReal (RelExpr.col (RelCol.int64 sc)))
                    | RelCol.KRational =>
                        RelExpr.Agg.sumExpr outC (RelExpr.map Rational.toReal (RelExpr.col (RelCol.rational sc)))
                    | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
                  fun rd rel =
                    let val d = Rel.colData (rel, pfx ^ "sum")
                    in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME r => RMVReal r end
                in
                  MAggSingle {outColName = pfx ^ "sum", agg = ag, readRow = rd}
                end
            | CubeSchema.PrecInt64 =>
                (case srcKind of
                   RelCol.KInt =>
                     let
                       val outC = RelCol.int (pfx ^ "sum_i")
                       val ag = RelExpr.Agg.sumInt (outC, RelCol.int sc)
                       fun rd rel =
                         let val d = Rel.colData (rel, pfx ^ "sum_i")
                         in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME n => RMVInt64 (Int64.fromInt n) end
                     in
                       MAggSingle {outColName = pfx ^ "sum_i", agg = ag, readRow = rd}
                     end
                 | RelCol.KInt64 =>
                     let
                       val outC = RelCol.int64 (pfx ^ "sum_i64")
                       val ag = RelExpr.Agg.sumInt64 (outC, RelCol.int64 sc)
                       fun rd rel =
                         let val d = Rel.colData (rel, pfx ^ "sum_i64")
                         in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME n => RMVInt64 n end
                     in
                       MAggSingle {outColName = pfx ^ "sum_i64", agg = ag, readRow = rd}
                     end
                 | RelCol.KReal =>
                     let
                       val outC = RelCol.real (pfx ^ "sum_r")
                       val ag = RelExpr.Agg.sum (outC, RelCol.real sc)
                       fun rd rel =
                         let val d = Rel.colData (rel, pfx ^ "sum_r")
                         in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME r => RMVInt64 (realToInt64Safe r) end
                     in
                       MAggSingle {outColName = pfx ^ "sum_r", agg = ag, readRow = rd}
                     end
                 | RelCol.KRational =>
                     let
                       val outC = RelCol.real (pfx ^ "sum_qr")
                       val ag = RelExpr.Agg.sumExpr outC (RelExpr.map Rational.toReal (RelExpr.col (RelCol.rational sc)))
                       fun rd rel =
                         let val d = Rel.colData (rel, pfx ^ "sum_qr")
                         in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME r => RMVInt64 (realToInt64Safe r) end
                     in
                       MAggSingle {outColName = pfx ^ "sum_qr", agg = ag, readRow = rd}
                     end
                 | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'"))
            | CubeSchema.PrecRational =>
                if not forSqlite then
                  let
                    val outC = RelCol.custom {name = pfx ^ "sum_rat", ordHash = ratOptOrdHash}
                    fun mkFold (srcC : 'a RelCol.col, toRat : 'a -> Rational.t) =
                      RelExpr.Agg.fold {
                        out = outC,
                        src = srcC,
                        init = NONE,
                        step = fn (x, NONE) => SOME (toRat x)
                                | (x, SOME acc) => SOME (Rational.+ (acc, toRat x))
                      }
                    val ag =
                      case srcKind of
                        RelCol.KRational => mkFold (RelCol.rational sc, fn q => q)
                      | RelCol.KInt => mkFold (RelCol.int sc, Rational.fromInt)
                      | RelCol.KInt64 => mkFold (RelCol.int64 sc, fn n => Rational.fromIntInf (Int64.toLarge n))
                      | RelCol.KReal => mkFold (RelCol.real sc, realToRatSafe)
                      | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
                    fun rd rel =
                      let val d = Rel.colData (rel, pfx ^ "sum_rat")
                      in
                        fn row =>
                          case RelCol.getOpt outC (d, row) of
                            NONE => RMVEmpty
                          | SOME NONE => RMVEmpty
                          | SOME (SOME q) => RMVRat q
                      end
                  in
                    MAggFoldRat {outColName = pfx ^ "sum_rat", agg = ag, readRow = rd}
                  end
                else
                  (* FactSqlite PrecRational: push exact int sum or real sum when numeric, or fetch rows if string *)
                  (case srcKind of
                     RelCol.KInt =>
                       let
                         val outC = RelCol.int (pfx ^ "sum_i")
                         val ag = RelExpr.Agg.sumInt (outC, RelCol.int sc)
                         fun rd rel =
                           let val d = Rel.colData (rel, pfx ^ "sum_i")
                           in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME n => RMVRat (Rational.fromInt n) end
                       in
                         MAggSingle {outColName = pfx ^ "sum_i", agg = ag, readRow = rd}
                       end
                   | RelCol.KInt64 =>
                       let
                         val outC = RelCol.int64 (pfx ^ "sum_i64")
                         val ag = RelExpr.Agg.sumInt64 (outC, RelCol.int64 sc)
                         fun rd rel =
                           let val d = Rel.colData (rel, pfx ^ "sum_i64")
                           in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME n => RMVRat (Rational.fromIntInf (Int64.toLarge n)) end
                       in
                         MAggSingle {outColName = pfx ^ "sum_i64", agg = ag, readRow = rd}
                       end
                   | RelCol.KReal =>
                       let
                         val outC = RelCol.real (pfx ^ "sum_r")
                         val ag = RelExpr.Agg.sum (outC, RelCol.real sc)
                         fun rd rel =
                           let val d = Rel.colData (rel, pfx ^ "sum_r")
                           in fn row => case RelCol.getOpt outC (d, row) of NONE => RMVEmpty | SOME r => RMVRat (realToRatSafe r) end
                       in
                         MAggSingle {outColName = pfx ^ "sum_r", agg = ag, readRow = rd}
                       end
                   | RelCol.KString =>
                       MAggFallbackScanRat {meas = m, effAgg = effAgg, srcColName = sc}
                   | _ => raise RolapError ("Measure '" ^ #name m ^ "' has unsupported SQLite column kind"))
          end
      | CubeSchema.AggMin =>
          let
            val srcKind = schemaColKind (src, sc)
            val isMax = false
            fun mkMin () =
              case srcKind of
                RelCol.KReal =>
                  let
                    val outC = RelCol.real (pfx ^ "min_r")
                    val ag = RelExpr.Agg.min (outC, RelCol.real sc)
                    fun rd rel =
                      let val d = Rel.colData (rel, pfx ^ "min_r")
                      in
                        fn row =>
                          case RelCol.getOpt outC (d, row) of
                            NONE => RMVEmpty
                          | SOME r =>
                              (case prec of
                                 CubeSchema.PrecReal => RMVReal r
                               | CubeSchema.PrecInt64 => RMVInt64 (realToInt64Safe r)
                               | CubeSchema.PrecRational => RMVRat (realToRatSafe r))
                      end
                  in MAggSingle {outColName = pfx ^ "min_r", agg = ag, readRow = rd} end
              | RelCol.KInt =>
                  let
                    val outC = RelCol.int (pfx ^ "min_i")
                    val ag = RelExpr.Agg.min (outC, RelCol.int sc)
                    fun rd rel =
                      let val d = Rel.colData (rel, pfx ^ "min_i")
                      in
                        fn row =>
                          case RelCol.getOpt outC (d, row) of
                            NONE => RMVEmpty
                          | SOME n =>
                              (case prec of
                                 CubeSchema.PrecReal => RMVReal (Real.fromInt n)
                               | CubeSchema.PrecInt64 => RMVInt64 (Int64.fromInt n)
                               | CubeSchema.PrecRational => RMVRat (Rational.fromInt n))
                      end
                  in MAggSingle {outColName = pfx ^ "min_i", agg = ag, readRow = rd} end
              | RelCol.KInt64 =>
                  let
                    val outC = RelCol.int64 (pfx ^ "min_i64")
                    val ag = RelExpr.Agg.min (outC, RelCol.int64 sc)
                    fun rd rel =
                      let val d = Rel.colData (rel, pfx ^ "min_i64")
                      in
                        fn row =>
                          case RelCol.getOpt outC (d, row) of
                            NONE => RMVEmpty
                          | SOME n =>
                              (case prec of
                                 CubeSchema.PrecReal => RMVReal (Real.fromLargeInt (Int64.toLarge n))
                               | CubeSchema.PrecInt64 => RMVInt64 n
                               | CubeSchema.PrecRational => RMVRat (Rational.fromIntInf (Int64.toLarge n)))
                      end
                  in MAggSingle {outColName = pfx ^ "min_i64", agg = ag, readRow = rd} end
              | RelCol.KRational =>
                  let
                    val outC = RelCol.rational (pfx ^ "min_q")
                    val ag = RelExpr.Agg.min (outC, RelCol.rational sc)
                    fun rd rel =
                      let val d = Rel.colData (rel, pfx ^ "min_q")
                      in
                        fn row =>
                          case RelCol.getOpt outC (d, row) of
                            NONE => RMVEmpty
                          | SOME q =>
                              (case prec of
                                 CubeSchema.PrecReal => RMVReal (Rational.toReal q)
                               | CubeSchema.PrecInt64 => RMVInt64 (ratToInt64Safe q)
                               | CubeSchema.PrecRational => RMVRat q)
                      end
                  in MAggSingle {outColName = pfx ^ "min_q", agg = ag, readRow = rd} end
              | RelCol.KString =>
                  if forSqlite andalso prec = CubeSchema.PrecRational then
                    MAggFallbackScanRat {meas = m, effAgg = effAgg, srcColName = sc}
                  else raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
              | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
            val _ = isMax
          in
            mkMin ()
          end
      | CubeSchema.AggMax =>
          let
            val srcKind = schemaColKind (src, sc)
          in
            case srcKind of
              RelCol.KReal =>
                let
                  val outC = RelCol.real (pfx ^ "max_r")
                  val ag = RelExpr.Agg.max (outC, RelCol.real sc)
                  fun rd rel =
                    let val d = Rel.colData (rel, pfx ^ "max_r")
                    in
                      fn row =>
                        case RelCol.getOpt outC (d, row) of
                          NONE => RMVEmpty
                        | SOME r =>
                            (case prec of
                               CubeSchema.PrecReal => RMVReal r
                             | CubeSchema.PrecInt64 => RMVInt64 (realToInt64Safe r)
                             | CubeSchema.PrecRational => RMVRat (realToRatSafe r))
                    end
                in MAggSingle {outColName = pfx ^ "max_r", agg = ag, readRow = rd} end
            | RelCol.KInt =>
                let
                  val outC = RelCol.int (pfx ^ "max_i")
                  val ag = RelExpr.Agg.max (outC, RelCol.int sc)
                  fun rd rel =
                    let val d = Rel.colData (rel, pfx ^ "max_i")
                    in
                      fn row =>
                        case RelCol.getOpt outC (d, row) of
                          NONE => RMVEmpty
                        | SOME n =>
                            (case prec of
                               CubeSchema.PrecReal => RMVReal (Real.fromInt n)
                             | CubeSchema.PrecInt64 => RMVInt64 (Int64.fromInt n)
                             | CubeSchema.PrecRational => RMVRat (Rational.fromInt n))
                    end
                in MAggSingle {outColName = pfx ^ "max_i", agg = ag, readRow = rd} end
            | RelCol.KInt64 =>
                let
                  val outC = RelCol.int64 (pfx ^ "max_i64")
                  val ag = RelExpr.Agg.max (outC, RelCol.int64 sc)
                  fun rd rel =
                    let val d = Rel.colData (rel, pfx ^ "max_i64")
                    in
                      fn row =>
                        case RelCol.getOpt outC (d, row) of
                          NONE => RMVEmpty
                        | SOME n =>
                            (case prec of
                               CubeSchema.PrecReal => RMVReal (Real.fromLargeInt (Int64.toLarge n))
                             | CubeSchema.PrecInt64 => RMVInt64 n
                             | CubeSchema.PrecRational => RMVRat (Rational.fromIntInf (Int64.toLarge n)))
                    end
                in MAggSingle {outColName = pfx ^ "max_i64", agg = ag, readRow = rd} end
            | RelCol.KRational =>
                let
                  val outC = RelCol.rational (pfx ^ "max_q")
                  val ag = RelExpr.Agg.max (outC, RelCol.rational sc)
                  fun rd rel =
                    let val d = Rel.colData (rel, pfx ^ "max_q")
                    in
                      fn row =>
                        case RelCol.getOpt outC (d, row) of
                          NONE => RMVEmpty
                        | SOME q =>
                            (case prec of
                               CubeSchema.PrecReal => RMVReal (Rational.toReal q)
                             | CubeSchema.PrecInt64 => RMVInt64 (ratToInt64Safe q)
                             | CubeSchema.PrecRational => RMVRat q)
                    end
                in MAggSingle {outColName = pfx ^ "max_q", agg = ag, readRow = rd} end
            | RelCol.KString =>
                if forSqlite andalso prec = CubeSchema.PrecRational then
                  MAggFallbackScanRat {meas = m, effAgg = effAgg, srcColName = sc}
                else raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
            | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
          end
      | CubeSchema.AggAvg =>
          let
            val srcKind = schemaColKind (src, sc)
            val cntCol = RelCol.int (pfx ^ "avg_cnt")
            val cntAgg = RelExpr.Agg.countNonNull (cntCol, anyColForNameKind (sc, srcKind))
          in
            case prec of
              CubeSchema.PrecReal =>
                let
                  val sumCol = RelCol.real (pfx ^ "avg_sum")
                  val sumAgg =
                    case srcKind of
                      RelCol.KReal => RelExpr.Agg.sum (sumCol, RelCol.real sc)
                    | RelCol.KInt => RelExpr.Agg.sumExpr sumCol (RelExpr.toReal (RelExpr.col (RelCol.int sc)))
                    | RelCol.KInt64 => RelExpr.Agg.sumExpr sumCol (RelExpr.int64ToReal (RelExpr.col (RelCol.int64 sc)))
                    | RelCol.KRational =>
                        RelExpr.Agg.sumExpr sumCol (RelExpr.map Rational.toReal (RelExpr.col (RelCol.rational sc)))
                    | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
                  fun rd rel =
                    let
                      val sd = Rel.colData (rel, pfx ^ "avg_sum")
                      val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                    in
                      fn row =>
                        case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                          (SOME s, SOME c) => if c <= 0 then RMVEmpty else RMVAvgReal (s, Int64.fromInt c)
                        | _ => RMVEmpty
                    end
                in
                  MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                end
            | CubeSchema.PrecInt64 =>
                (case srcKind of
                   RelCol.KInt =>
                     let
                       val sumCol = RelCol.int (pfx ^ "avg_sum_i")
                       val sumAgg = RelExpr.Agg.sumInt (sumCol, RelCol.int sc)
                       fun rd rel =
                         let
                           val sd = Rel.colData (rel, pfx ^ "avg_sum_i")
                           val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                         in
                           fn row =>
                             case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                               (SOME s, SOME c) => if c <= 0 then RMVEmpty else RMVAvgInt64 (Int64.fromInt s, Int64.fromInt c)
                             | _ => RMVEmpty
                         end
                     in
                       MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                     end
                 | RelCol.KInt64 =>
                     let
                       val sumCol = RelCol.int64 (pfx ^ "avg_sum_i64")
                       val sumAgg = RelExpr.Agg.sumInt64 (sumCol, RelCol.int64 sc)
                       fun rd rel =
                         let
                           val sd = Rel.colData (rel, pfx ^ "avg_sum_i64")
                           val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                         in
                           fn row =>
                             case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                               (SOME s, SOME c) => if c <= 0 then RMVEmpty else RMVAvgInt64 (s, Int64.fromInt c)
                             | _ => RMVEmpty
                         end
                     in
                       MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                     end
                 | _ =>
                     let
                       val sumCol = RelCol.real (pfx ^ "avg_sum_r")
                       val sumAgg =
                         case srcKind of
                           RelCol.KReal => RelExpr.Agg.sum (sumCol, RelCol.real sc)
                         | RelCol.KRational =>
                             RelExpr.Agg.sumExpr sumCol (RelExpr.map Rational.toReal (RelExpr.col (RelCol.rational sc)))
                         | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
                       fun rd rel =
                         let
                           val sd = Rel.colData (rel, pfx ^ "avg_sum_r")
                           val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                         in
                           fn row =>
                             case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                               (SOME s, SOME c) =>
                                 if c <= 0 then RMVEmpty
                                 else RMVAvgInt64 (realToInt64Safe s, Int64.fromInt c)
                             | _ => RMVEmpty
                         end
                     in
                       MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                     end)
            | CubeSchema.PrecRational =>
                if not forSqlite then
                  let
                    val outC = RelCol.custom {name = pfx ^ "avg_rat", ordHash = ratOptOrdHash}
                    fun mkFold (srcC : 'a RelCol.col, toRat : 'a -> Rational.t) =
                      RelExpr.Agg.fold {
                        out = outC,
                        src = srcC,
                        init = NONE,
                        step = fn (x, NONE) => SOME (toRat x)
                                | (x, SOME acc) => SOME (Rational.+ (acc, toRat x))
                      }
                    val sumAgg =
                      case srcKind of
                        RelCol.KRational => mkFold (RelCol.rational sc, fn q => q)
                      | RelCol.KInt => mkFold (RelCol.int sc, Rational.fromInt)
                      | RelCol.KInt64 => mkFold (RelCol.int64 sc, fn n => Rational.fromIntInf (Int64.toLarge n))
                      | RelCol.KReal => mkFold (RelCol.real sc, realToRatSafe)
                      | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
                    fun rd rel =
                      let
                        val sd = Rel.colData (rel, pfx ^ "avg_rat")
                        val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                      in
                        fn row =>
                          case (RelCol.getOpt outC (sd, row), RelCol.getOpt cntCol (cd, row)) of
                            (SOME (SOME s), SOME c) => if c <= 0 then RMVEmpty else RMVAvgRat (s, Int64.fromInt c)
                          | _ => RMVEmpty
                      end
                  in
                    MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                  end
                else
                  (case srcKind of
                     RelCol.KInt =>
                       let
                         val sumCol = RelCol.int (pfx ^ "avg_sum_i")
                         val sumAgg = RelExpr.Agg.sumInt (sumCol, RelCol.int sc)
                         fun rd rel =
                           let
                             val sd = Rel.colData (rel, pfx ^ "avg_sum_i")
                             val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                           in
                             fn row =>
                               case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                                 (SOME s, SOME c) => if c <= 0 then RMVEmpty else RMVAvgRat (Rational.fromInt s, Int64.fromInt c)
                               | _ => RMVEmpty
                           end
                       in
                         MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                       end
                   | RelCol.KInt64 =>
                       let
                         val sumCol = RelCol.int64 (pfx ^ "avg_sum_i64")
                         val sumAgg = RelExpr.Agg.sumInt64 (sumCol, RelCol.int64 sc)
                         fun rd rel =
                           let
                             val sd = Rel.colData (rel, pfx ^ "avg_sum_i64")
                             val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                           in
                             fn row =>
                               case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                                 (SOME s, SOME c) =>
                                   if c <= 0 then RMVEmpty
                                   else RMVAvgRat (Rational.fromIntInf (Int64.toLarge s), Int64.fromInt c)
                               | _ => RMVEmpty
                           end
                       in
                         MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                       end
                   | RelCol.KReal =>
                       let
                         val sumCol = RelCol.real (pfx ^ "avg_sum_r")
                         val sumAgg = RelExpr.Agg.sum (sumCol, RelCol.real sc)
                         fun rd rel =
                           let
                             val sd = Rel.colData (rel, pfx ^ "avg_sum_r")
                             val cd = Rel.colData (rel, pfx ^ "avg_cnt")
                           in
                             fn row =>
                               case (RelCol.getOpt sumCol (sd, row), RelCol.getOpt cntCol (cd, row)) of
                                 (SOME s, SOME c) => if c <= 0 then RMVEmpty else RMVAvgRat (realToRatSafe s, Int64.fromInt c)
                               | _ => RMVEmpty
                           end
                       in
                         MAggAvg {sumAgg = sumAgg, cntAgg = cntAgg, readRow = rd}
                       end
                   | RelCol.KString =>
                       MAggFallbackScanRat {meas = m, effAgg = effAgg, srcColName = sc}
                   | _ => raise RolapError ("Measure '" ^ #name m ^ "' has unsupported SQLite column kind"))
          end
      | _ => raise RolapError ("buildSingleAggPlan called with unsupported aggKind")
    end

  fun mkRawRowReader (mat : Rel.t, m : CubeSchema.measure_def, effAgg : CubeSchema.agg_kind)
      : int -> row_meas_val =
    let
      val sc = #sourceCol m
      val prec = #precision m
      fun oneVal () =
        case prec of
          CubeSchema.PrecReal => RMVReal 1.0
        | CubeSchema.PrecInt64 => RMVInt64 (1 : Int64.int)
        | CubeSchema.PrecRational => RMVRat Rational.one
      fun wrapRat (q : Rational.t) : row_meas_val =
        case prec of
          CubeSchema.PrecReal => RMVReal (Rational.toReal q)
        | CubeSchema.PrecInt64 => RMVInt64 (ratToInt64Safe q)
        | CubeSchema.PrecRational => RMVRat q
      fun wrapAvgRat (q : Rational.t) : row_meas_val =
        case prec of
          CubeSchema.PrecReal => RMVAvgReal (Rational.toReal q, (1 : Int64.int))
        | CubeSchema.PrecInt64 => RMVAvgInt64 (ratToInt64Safe q, (1 : Int64.int))
        | CubeSchema.PrecRational => RMVAvgRat (q, (1 : Int64.int))
    in
      case effAgg of
        CubeSchema.AggCount =>
          if sc = "" then
            (fn _ => oneVal ())
          else
            let val d = Rel.colData (mat, sc)
            in fn row => if RelCol.isNullAt (d, row) then RMVEmpty else oneVal () end
      | CubeSchema.AggAvg =>
          let val d = Rel.colData (mat, sc)
          in
            case RelCol.dataKind d of
              RelCol.KReal =>
                let val c = RelCol.real sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME r =>
                        (case prec of
                           CubeSchema.PrecReal => RMVAvgReal (r, (1 : Int64.int))
                         | CubeSchema.PrecInt64 => RMVAvgInt64 (realToInt64Safe r, (1 : Int64.int))
                         | CubeSchema.PrecRational => RMVAvgRat (realToRatSafe r, (1 : Int64.int)))
                end
            | RelCol.KInt =>
                let val c = RelCol.int sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME n =>
                        (case prec of
                           CubeSchema.PrecReal => RMVAvgReal (Real.fromInt n, (1 : Int64.int))
                         | CubeSchema.PrecInt64 => RMVAvgInt64 (Int64.fromInt n, (1 : Int64.int))
                         | CubeSchema.PrecRational => RMVAvgRat (Rational.fromInt n, (1 : Int64.int)))
                end
            | RelCol.KInt64 =>
                let val c = RelCol.int64 sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME n =>
                        (case prec of
                           CubeSchema.PrecReal => RMVAvgReal (Real.fromLargeInt (Int64.toLarge n), (1 : Int64.int))
                         | CubeSchema.PrecInt64 => RMVAvgInt64 (n, (1 : Int64.int))
                         | CubeSchema.PrecRational => RMVAvgRat (Rational.fromIntInf (Int64.toLarge n), (1 : Int64.int)))
                end
            | RelCol.KRational =>
                let val c = RelCol.rational sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME q => wrapAvgRat q
                end
            | RelCol.KString =>
                let val c = RelCol.string sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME s => wrapAvgRat (parseRatStr s)
                end
            | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
          end
      | _ =>
          let val d = Rel.colData (mat, sc)
          in
            case RelCol.dataKind d of
              RelCol.KReal =>
                let val c = RelCol.real sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME r =>
                        (case prec of
                           CubeSchema.PrecReal => RMVReal r
                         | CubeSchema.PrecInt64 => RMVInt64 (realToInt64Safe r)
                         | CubeSchema.PrecRational => RMVRat (realToRatSafe r))
                end
            | RelCol.KInt =>
                let val c = RelCol.int sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME n =>
                        (case prec of
                           CubeSchema.PrecReal => RMVReal (Real.fromInt n)
                         | CubeSchema.PrecInt64 => RMVInt64 (Int64.fromInt n)
                         | CubeSchema.PrecRational => RMVRat (Rational.fromInt n))
                end
            | RelCol.KInt64 =>
                let val c = RelCol.int64 sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME n =>
                        (case prec of
                           CubeSchema.PrecReal => RMVReal (Real.fromLargeInt (Int64.toLarge n))
                         | CubeSchema.PrecInt64 => RMVInt64 n
                         | CubeSchema.PrecRational => RMVRat (Rational.fromIntInf (Int64.toLarge n)))
                end
            | RelCol.KRational =>
                let val c = RelCol.rational sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME q => wrapRat q
                end
            | RelCol.KString =>
                let val c = RelCol.string sc
                in
                  fn row =>
                    case RelCol.getOpt c (d, row) of
                      NONE => RMVEmpty
                    | SOME s => wrapRat (parseRatStr s)
                end
            | _ => raise RolapError ("Measure '" ^ #name m ^ "' has non-numeric column '" ^ sc ^ "'")
          end
    end

  (* ---- Parent-Child Unary Operator Evaluation (Flat Array Post-Order) ---- *)

  type compiled_pc_hier = {
    n : int,
    children : int vector vector,
    unaryOps : CubeDim.unary_op vector,
    allowed : bool vector,
    allLinear : bool
  }

  fun compilePcHier (h : CubeDim.hierarchy, isAllowed : CubeDim.member_id -> bool) : compiled_pc_hier =
    let
      val n = CubeDim.memberCount h
      val allLinRef = ref true
      val unaryOps =
        Vector.tabulate (n, fn id =>
          let val u = #unaryOp (CubeDim.memberById (h, id))
          in
            (case u of
               CubeDim.OpMul => allLinRef := false
             | CubeDim.OpDiv => allLinRef := false
             | _ => ());
            u
          end)
    in
      {
        n = n,
        children = Vector.tabulate (n, fn id => CubeDim.children (h, id)),
        unaryOps = unaryOps,
        allowed = Vector.tabulate (n, fn id => isAllowed id),
        allLinear = !allLinRef
      }
    end

  (* Bottom-up post-order evaluation using CubeDim's parent < child DFS pre-order invariant. *)
  fun evalPcArrayInPlace (pc : compiled_pc_hier, vals : CubeVal.cell_val Array.array) : unit =
    let
      val n = #n pc
      val chVec = #children pc
      val opVec = #unaryOps pc
      val okVec = #allowed pc
      fun loopId id =
        if id < 0 then ()
        else
          (if not (Vector.sub (okVec, id)) then
             Array.update (vals, id, CubeVal.Empty)
           else
             let
               val ch = Vector.sub (chVec, id)
               val nCh = Vector.length ch
             in
               if nCh > 0 then
                 let
                   fun foldCh (i, acc) =
                     if i >= nCh then acc
                     else
                       let val cid = Vector.sub (ch, i)
                       in
                         if not (Vector.sub (okVec, cid)) then foldCh (i + 1, acc)
                         else
                           let
                             val cv = Array.sub (vals, cid)
                             val acc' =
                               case Vector.sub (opVec, cid) of
                                 CubeDim.OpIgnore => acc
                               | CubeDim.OpPlus => CubeVal.add (acc, cv)
                               | CubeDim.OpMinus => CubeVal.sub (acc, cv)
                               | CubeDim.OpWeight q =>
                                   if CubeVal.isEmpty cv then acc
                                   else CubeVal.add (acc, CubeVal.mul (CubeVal.VRational q, cv))
                               | CubeDim.OpMul =>
                                   if CubeVal.isEmpty cv then acc
                                   else CubeVal.mul (acc, cv)
                               | CubeDim.OpDiv =>
                                   if CubeVal.isEmpty cv then acc
                                   else CubeVal.divide (acc, cv)
                           in
                             foldCh (i + 1, acc')
                           end
                       end
                   val res = foldCh (0, Array.sub (vals, id))
                 in
                   Array.update (vals, id, res)
                 end
               else ()
             end;
           loopId (id - 1))
    in
      loopId (n - 1)
    end

  fun evalPcHierarchyCompiled (pc : compiled_pc_hier,
                               directVals : CubeVal.cell_val IntMap.map,
                               targets : CubeDim.member_id list) : CubeVal.cell_val IntMap.map =
    let
      val n = #n pc
      val vals = Array.array (n, CubeVal.Empty)
      val () =
        IntMap.appi (fn (id, v) =>
          if id >= 0 andalso id < n then Array.update (vals, id, v) else ()) directVals
      val () = evalPcArrayInPlace (pc, vals)
    in
      List.foldl (fn (tId, mp) =>
        if tId < 0 orelse tId >= n then mp
        else
          let val v = Array.sub (vals, tId)
          in if CubeVal.isEmpty v then mp else IntMap.insert (mp, tId, v)
          end) IntMap.empty targets
    end

  fun evalPcHierarchy (h : CubeDim.hierarchy,
                       directVals : CubeVal.cell_val IntMap.map,
                       isAllowed : CubeDim.member_id -> bool,
                       targets : CubeDim.member_id list) : CubeVal.cell_val IntMap.map =
    evalPcHierarchyCompiled (compilePcHier (h, isAllowed), directVals, targets)

  (* ---- Account Type Extraction for AggByAccount ---- *)

  fun parseAccountType (s : string) : CubeSchema.account_type option =
    case lowerAscii (trimAscii s) of
      "asset" => SOME CubeSchema.AcctAsset
    | "assets" => SOME CubeSchema.AcctAsset
    | "acctasset" => SOME CubeSchema.AcctAsset
    | "liability" => SOME CubeSchema.AcctLiability
    | "liabilities" => SOME CubeSchema.AcctLiability
    | "acctliability" => SOME CubeSchema.AcctLiability
    | "equity" => SOME CubeSchema.AcctEquity
    | "acctequity" => SOME CubeSchema.AcctEquity
    | "income" => SOME CubeSchema.AcctIncome
    | "revenue" => SOME CubeSchema.AcctIncome
    | "revenues" => SOME CubeSchema.AcctIncome
    | "acctincome" => SOME CubeSchema.AcctIncome
    | "expense" => SOME CubeSchema.AcctExpense
    | "expenses" => SOME CubeSchema.AcctExpense
    | "acctexpense" => SOME CubeSchema.AcctExpense
    | "flow" => SOME CubeSchema.AcctFlow
    | "acctflow" => SOME CubeSchema.AcctFlow
    | "balance" => SOME CubeSchema.AcctBalance
    | "balances" => SOME CubeSchema.AcctBalance
    | "acctbalance" => SOME CubeSchema.AcctBalance
    | "statistical" => SOME CubeSchema.AcctStatistical
    | "acctstatistical" => SOME CubeSchema.AcctStatistical
    | _ => NONE

  fun memberAccountType (mi : CubeDim.member_info) : CubeSchema.account_type option =
    let
      fun matchProp (pname, pval) =
        let val pl = lowerAscii (trimAscii pname)
        in
          if pl = "account_type" orelse pl = "accounttype" orelse pl = "acct_type" orelse pl = "type" then
            case pval of
              CubeVal.VString s => parseAccountType s
            | _ => NONE
          else NONE
        end
      fun search [] = NONE
        | search (p :: rest) =
            case matchProp p of
              SOME t => SOME t
            | NONE => search rest
    in
      search (#properties mi)
    end

  (* ---- Semi-Additive Evaluation Over Time (Iterative, O(1) Call Stack) ---- *)

  fun evalSemiAdditiveTime (timeH : CubeDim.hierarchy,
                            aggKind : CubeSchema.agg_kind,
                            prec : CubeSchema.precision_mode,
                            isTimeAllowed : CubeDim.member_id -> bool,
                            leafVals : CubeVal.cell_val IntMap.map,
                            tId : CubeDim.member_id) : CubeVal.cell_val =
    let
      val _ = prec
      val n = CubeDim.memberCount timeH

      fun allowedChildren (id : CubeDim.member_id) : CubeDim.member_id vector =
        let
          val chAll = CubeDim.children (timeH, id)
          val dyn = DynArray.new (Vector.length chAll, 0)
          val () = Vector.app (fn c => if isTimeAllowed c then DynArray.push (dyn, c) else ()) chAll
        in
          DynArray.toVector dyn
        end

      fun leafValOf (id : CubeDim.member_id) : CubeVal.cell_val =
        if not (isTimeAllowed id) then CubeVal.Empty
        else Option.getOpt (IntMap.find (leafVals, id), CubeVal.Empty)

      fun walkBoundary (id : CubeDim.member_id, pickFirst : bool) : CubeVal.cell_val =
        let val mi = CubeDim.memberById (timeH, id)
        in
          if #isLeaf mi then leafValOf id
          else
            let
              val ch = allowedChildren id
              val len = Vector.length ch
            in
              if len = 0 then CubeVal.Empty
              else walkBoundary (Vector.sub (ch, if pickFirst then 0 else len - 1), pickFirst)
            end
        end

      fun walkFirstOrLastNonEmpty (pickFirst : bool) : CubeVal.cell_val =
        let
          fun loop [] = CubeVal.Empty
            | loop (id :: rest) =
                let val mi = CubeDim.memberById (timeH, id)
                in
                  if #isLeaf mi then
                    let val v = leafValOf id
                    in if CubeVal.isEmpty v then loop rest else v end
                  else
                    let
                      val ch = allowedChildren id
                      val len = Vector.length ch
                      fun pushFwd (i, st) =
                        if i >= len then st
                        else pushFwd (i + 1, Vector.sub (ch, i) :: st)
                      fun pushRev (i, st) =
                        if i < 0 then st
                        else pushRev (i - 1, Vector.sub (ch, i) :: st)
                      val nextSt =
                        if pickFirst then pushRev (len - 1, rest)
                        else pushFwd (0, rest)
                    in
                      loop nextSt
                    end
                end
        in
          loop [tId]
        end

      fun evalBottomUp () : CubeVal.cell_val =
        let
          val valMapRef = ref (IntMap.empty : CubeVal.cell_val IntMap.map)
          fun evalNode (id : CubeDim.member_id) : CubeVal.cell_val =
            let
              val mi = CubeDim.memberById (timeH, id)
              val res =
                if #isLeaf mi then leafValOf id
                else
                  let
                    val ch = allowedChildren id
                    val len = Vector.length ch
                    fun childVal i =
                      Option.getOpt (IntMap.find (!valMapRef, Vector.sub (ch, i)), CubeVal.Empty)
                  in
                    if len = 0 then CubeVal.Empty
                    else
                      case aggKind of
                        CubeSchema.AggAvgOfChildren =>
                          let
                            fun sumLoop (i, sumAcc, cnt) =
                              if i >= len then (sumAcc, cnt)
                              else
                                let val v = childVal i
                                in
                                  if CubeVal.isEmpty v then sumLoop (i + 1, sumAcc, cnt)
                                  else sumLoop (i + 1, CubeVal.add (sumAcc, v), cnt + 1)
                                end
                            val (sumV, cnt) = sumLoop (0, CubeVal.Empty, 0)
                          in
                            if cnt = 0 then CubeVal.Empty
                            else CubeVal.divide (sumV, CubeVal.VInt64 (Int64.fromInt cnt))
                          end
                      | CubeSchema.AggMin =>
                          let
                            fun minLoop (i, best) =
                              if i >= len then best
                              else
                                let val v = childVal i
                                in
                                  if CubeVal.isEmpty v then minLoop (i + 1, best)
                                  else if CubeVal.isError best then best
                                  else if CubeVal.isError v then v
                                  else if CubeVal.isEmpty best then minLoop (i + 1, v)
                                  else if CubeVal.compare (v, best) = LESS then minLoop (i + 1, v)
                                  else minLoop (i + 1, best)
                                end
                          in
                            minLoop (0, CubeVal.Empty)
                          end
                      | CubeSchema.AggMax =>
                          let
                            fun maxLoop (i, best) =
                              if i >= len then best
                              else
                                let val v = childVal i
                                in
                                  if CubeVal.isEmpty v then maxLoop (i + 1, best)
                                  else if CubeVal.isError best then best
                                  else if CubeVal.isError v then v
                                  else if CubeVal.isEmpty best then maxLoop (i + 1, v)
                                  else if CubeVal.compare (v, best) = GREATER then maxLoop (i + 1, v)
                                  else maxLoop (i + 1, best)
                                end
                          in
                            maxLoop (0, CubeVal.Empty)
                          end
                      | _ =>
                          let
                            fun sumLoop (i, acc) =
                              if i >= len then acc
                              else sumLoop (i + 1, CubeVal.add (acc, childVal i))
                          in
                            sumLoop (0, CubeVal.Empty)
                          end
                  end
            in
              if not (CubeVal.isEmpty res) then
                valMapRef := IntMap.insert (!valMapRef, id, res)
              else ();
              res
            end
          val desc = CubeDim.descendants (timeH, tId, NONE)
          fun evalDesc i =
            if i < 0 then ()
            else (ignore (evalNode (Vector.sub (desc, i))); evalDesc (i - 1))
        in
          evalDesc (Vector.length desc - 1);
          evalNode tId
        end
    in
      if tId < 0 orelse tId >= n orelse IntMap.isEmpty leafVals then CubeVal.Empty
      else
        case aggKind of
          CubeSchema.AggFirstChild => walkBoundary (tId, true)
        | CubeSchema.AggLastChild => walkBoundary (tId, false)
        | CubeSchema.AggFirstNonEmpty => walkFirstOrLastNonEmpty true
        | CubeSchema.AggLastNonEmpty => walkFirstOrLastNonEmpty false
        | _ => evalBottomUp ()
    end

  (* ---- Coordinate Map Key for SML Rollup ---- *)

  structure IntListOrd =
  struct
    type ord_key = int list
    fun compare ([], []) = EQUAL
      | compare ([], _ :: _) = LESS
      | compare (_ :: _, []) = GREATER
      | compare (x :: xs, y :: ys) =
          case Int.compare (x, y) of
            EQUAL => compare (xs, ys)
          | ord => ord
  end
  structure CoordIntMap = OrdMapFn (IntListOrd)

  fun cartesianLists ([] : 'a list list) : 'a list list = [[]]
    | cartesianLists (xs :: rest) =
        let val tails = cartesianLists rest
        in List.concat (List.map (fn x => List.map (fn t => x :: t) tails) xs) end

  (* ---- ROLAP Subcube Query Builder & Executor ---- *)

  fun buildFilteredFact (src : fact_source, rDims : resolved_dim list)
      : Rel.t * bool * (resolved_dim * MemberKeySet.set) list =
    let
      val forSqlite = isSqliteSource src
      val baseRel = makeFactBaseRel src
      fun applyFilter (rd : resolved_dim, (rAcc, emptyFlag, postFilters)) =
        if emptyFlag then (rAcc, true, postFilters)
        else if #isAllOnly rd andalso not (#hasVisRestriction rd) andalso not (#hasExtraFilter rd) then
          (rAcc, false, postFilters)
        else if List.null (#allowedKeys rd) then
          (rAcc, true, postFilters)
        else
          let
            val fkName = #factKeyCol (#du rd)
            val fkKind = schemaColKind (src, fkName)
          in
            case buildKeyInFilter (fkName, fkKind, #allowedKeys rd, #allowedKeySet rd, forSqlite) of
              SOME pred => (Rel.filter pred rAcc, false, postFilters)
            | NONE =>
                (* Over 500 keys on FactSqlite: keep SQL unbound and filter grouped rows in SML *)
                (rAcc, false, (rd, #allowedKeySet rd) :: postFilters)
          end
      val (filtered, isEmpty, postFilters) = List.foldl applyFilter (baseRel, false, []) rDims
    in
      (filtered, isEmpty, postFilters)
    end

  fun resolveRowTargets (rd : resolved_dim, kOpt : CubeDim.member_key option) : CubeDim.member_id list =
    case kOpt of
      NONE => []
    | SOME k =>
        let
          val mIds = findKeyIds (#keyToMembers rd, k)
          val seen = ref IntSet.empty
          val matched = ref ([] : CubeDim.member_id list)
        in
          List.app (fn mid =>
            List.app (fn anc =>
              if IntSet.member (#targetSet rd, anc) andalso not (IntSet.member (!seen, anc)) then
                (seen := IntSet.add (!seen, anc);
                 matched := anc :: (!matched))
              else ()) (CubeDim.ancestors (#hier rd, mid))) mIds;
          List.rev (!matched)
        end

  fun extractSqlFromExplain (expStr : string) : string =
    let
      val needle = "Sqlite("
      val nLen = String.size needle
      val sLen = String.size expStr
      fun findPrefix i =
        if i + nLen > sLen then NONE
        else if String.substring (expStr, i, nLen) = needle then SOME (i + nLen)
        else findPrefix (i + 1)
    in
      case findPrefix 0 of
        NONE => expStr
      | SOME start =>
          (* Find matching ')' at end *)
          let
            fun findEnd (j, depth) =
              if j >= sLen then j
              else
                case String.sub (expStr, j) of
                  #"(" => findEnd (j + 1, depth + 1)
                | #")" => if depth = 0 then j else findEnd (j + 1, depth - 1)
                | _ => findEnd (j + 1, depth)
            val stop = findEnd (start, 0)
          in
            String.substring (expStr, start, stop - start)
          end
    end

  (* ---- Fast Columnar Parent-Child PrecRational FactRel Execution ---- *)

  fun tryEvalFastPcRatFactRel (factRel : Rel.t,
                               rDims : resolved_dim list,
                               measures : CubeSchema.measure_def list)
      : (cell_cache * CellSet.exec_stats) option =
    let
      val singleRatSumOpt =
        case measures of
          [m] =>
            (case (#aggKind m, #precision m) of
               (CubeSchema.AggSum, CubeSchema.PrecRational) => SOME m
             | _ => NONE)
        | _ => NONE
    in
      case singleRatSumOpt of
        NONE => NONE
      | SOME m =>
          let
            val pcList = List.filter (fn (rd : resolved_dim) => #isPcNonPlus rd) rDims
          in
            if List.length pcList <> 1 then NONE
            else if List.exists (fn (rd : resolved_dim) => List.null (#targets rd)) rDims then NONE
            else
              let
                val pcRd = List.hd pcList
                val nonPcDims = List.filter (fn (rd : resolved_dim) => not (#isPcNonPlus rd)) rDims
                val matFact = Rel.materialize factRel
                val nRows = Rel.nrows matFact
                val sc = #sourceCol m
                val amtData = Rel.colData (matFact, sc)
                val amtHasNull = RelCol.hasNulls amtData
                val readAmtOpt : (int -> Rational.t option) option =
                  case RelCol.dataKind amtData of
                    RelCol.KRational =>
                      let val c = RelCol.rational sc
                      in
                        if amtHasNull then SOME (fn r => RelCol.getOpt c (amtData, r))
                        else SOME (fn r => SOME (RelCol.get c (amtData, r)))
                      end
                  | RelCol.KInt =>
                      let val c = RelCol.int sc
                      in
                        if amtHasNull then SOME (fn r => Option.map Rational.fromInt (RelCol.getOpt c (amtData, r)))
                        else SOME (fn r => SOME (Rational.fromInt (RelCol.get c (amtData, r))))
                      end
                  | RelCol.KInt64 =>
                      let val c = RelCol.int64 sc
                      in
                        if amtHasNull then
                          SOME (fn r => Option.map (fn x => Rational.fromIntInf (Int64.toLarge x)) (RelCol.getOpt c (amtData, r)))
                        else SOME (fn r => SOME (Rational.fromIntInf (Int64.toLarge (RelCol.get c (amtData, r)))))
                      end
                  | RelCol.KReal =>
                      let val c = RelCol.real sc
                      in
                        if amtHasNull then SOME (fn r => Option.map realToRatSafe (RelCol.getOpt c (amtData, r)))
                        else SOME (fn r => SOME (realToRatSafe (RelCol.get c (amtData, r))))
                      end
                  | _ => NONE
              in
                case readAmtOpt of
                  NONE => NONE
                | SOME readAmt =>
                    let
                      val pcH = #hier pcRd
                      val nAccts = CubeDim.memberCount pcH
                      val pcFkName = #factKeyCol (#du pcRd)
                      val pcFkData = Rel.colData (matFact, pcFkName)
                      val pcHasNull = RelCol.hasNulls pcFkData

                      (* Build O(1) lookup: row -> single pcMemberId (or ~1 if excluded) *)
                      val pcLookupOpt : (int -> int) option =
                        let
                          val singlePairsOpt =
                            let
                              fun collect ([], acc) = SOME (List.rev acc)
                                | collect (k :: ks, acc) =
                                    case findKeyIds (#keyToMembers pcRd, k) of
                                      [mid] => collect (ks, (k, mid) :: acc)
                                    | _ => NONE
                            in
                              collect (#allowedKeys pcRd, [])
                            end
                        in
                          case (singlePairsOpt, RelCol.dataKind pcFkData) of
                            (SOME pairs, RelCol.KInt) =>
                              let
                                val intPairs =
                                  List.mapPartial (fn (CubeDim.KInt x, id) => SOME (x, id)
                                                    | (CubeDim.KInt64 x, id) =>
                                                        (SOME (Int64.toInt x, id) handle General.Overflow => NONE)
                                                    | _ => NONE) pairs
                              in
                                if List.length intPairs <> List.length pairs then NONE
                                else
                                  let
                                    val (minK, maxK) =
                                      List.foldl (fn ((k, _), (mn, mx)) => (Int.min (mn, k), Int.max (mx, k)))
                                        (0, ~1) intPairs
                                  in
                                    if minK >= 0 andalso maxK < 65536 andalso maxK >= 0 then
                                      let
                                        val len = maxK + 1
                                        val arr = Array.array (len, ~1)
                                        val () = List.app (fn (k, id) => Array.update (arr, k, id)) intPairs
                                        val col = RelCol.int pcFkName
                                      in
                                        if pcHasNull then
                                          SOME (fn r =>
                                            case RelCol.getOpt col (pcFkData, r) of
                                              NONE => ~1
                                            | SOME k => if k >= 0 andalso k < len then Array.sub (arr, k) else ~1)
                                        else
                                          SOME (fn r =>
                                            let val k = RelCol.get col (pcFkData, r)
                                            in if k >= 0 andalso k < len then Array.sub (arr, k) else ~1 end)
                                      end
                                    else
                                      let
                                        val tbl : int IntTable.table = IntTable.new (Int.max (16, List.length intPairs * 2))
                                        val () = List.app (fn (k, id) => IntTable.insert (tbl, k, id)) intPairs
                                        val col = RelCol.int pcFkName
                                      in
                                        if pcHasNull then
                                          SOME (fn r =>
                                            case RelCol.getOpt col (pcFkData, r) of
                                              NONE => ~1
                                            | SOME k => Option.getOpt (IntTable.find (tbl, k), ~1))
                                        else
                                          SOME (fn r => Option.getOpt (IntTable.find (tbl, RelCol.get col (pcFkData, r)), ~1))
                                      end
                                  end
                              end
                          | (SOME pairs, RelCol.KString) =>
                              let
                                val tbl : int StringTable.table = StringTable.new (Int.max (16, List.length pairs * 2))
                                val () = List.app (fn (k, id) =>
                                  StringTable.insert (tbl,
                                    case k of CubeDim.KString s => s | _ => CubeDim.memberKeyToString k, id)) pairs
                                val col = RelCol.string pcFkName
                              in
                                if pcHasNull then
                                  SOME (fn r =>
                                    case RelCol.getOpt col (pcFkData, r) of
                                      NONE => ~1
                                    | SOME s => Option.getOpt (StringTable.find (tbl, s), ~1))
                                else
                                  SOME (fn r => Option.getOpt (StringTable.find (tbl, RelCol.get col (pcFkData, r)), ~1))
                              end
                          | _ => NONE
                        end

                      (* Build O(1) lookup for each non-PC dim: row -> single local target index (0..nT-1) or ~1 *)
                      fun buildNonPcLookup (rd : resolved_dim) : (int * (int -> int)) option =
                        let
                          val nT = List.length (#targets rd)
                        in
                          if #isAllOnly rd andalso not (#hasVisRestriction rd) andalso not (#hasExtraFilter rd) then
                            SOME (1, fn _ => 0)
                          else
                            let
                              val targetIdxMap =
                                let
                                  fun go (_, [], mp) = mp
                                    | go (idx, t :: ts, mp) = go (idx + 1, ts, IntMap.insert (mp, t, idx))
                                in
                                  go (0, #targets rd, IntMap.empty)
                                end
                              val fkName = #factKeyCol (#du rd)
                              val fkData = Rel.colData (matFact, fkName)
                              val hasN = RelCol.hasNulls fkData
                              val singlePairsOpt =
                                let
                                  fun collect ([], acc) = SOME (List.rev acc)
                                    | collect (k :: ks, acc) =
                                        case resolveRowTargets (rd, SOME k) of
                                          [tId] =>
                                            (case IntMap.find (targetIdxMap, tId) of
                                               SOME idx => collect (ks, (k, idx) :: acc)
                                             | NONE => NONE)
                                        | _ => NONE
                                in
                                  collect (#allowedKeys rd, [])
                                end
                            in
                              case (singlePairsOpt, RelCol.dataKind fkData) of
                                (SOME pairs, RelCol.KInt) =>
                                  let
                                    val intPairs =
                                      List.mapPartial (fn (CubeDim.KInt x, id) => SOME (x, id)
                                                        | (CubeDim.KInt64 x, id) =>
                                                            (SOME (Int64.toInt x, id) handle General.Overflow => NONE)
                                                        | _ => NONE) pairs
                                  in
                                    if List.length intPairs <> List.length pairs then NONE
                                    else
                                      let
                                        val (minK, maxK) =
                                          List.foldl (fn ((k, _), (mn, mx)) => (Int.min (mn, k), Int.max (mx, k)))
                                            (0, ~1) intPairs
                                      in
                                        if minK >= 0 andalso maxK < 65536 andalso maxK >= 0 then
                                          let
                                            val len = maxK + 1
                                            val arr = Array.array (len, ~1)
                                            val () = List.app (fn (k, id) => Array.update (arr, k, id)) intPairs
                                            val col = RelCol.int fkName
                                          in
                                            if hasN then
                                              SOME (nT, fn r =>
                                                case RelCol.getOpt col (fkData, r) of
                                                  NONE => ~1
                                                | SOME k => if k >= 0 andalso k < len then Array.sub (arr, k) else ~1)
                                            else
                                              SOME (nT, fn r =>
                                                let val k = RelCol.get col (fkData, r)
                                                in if k >= 0 andalso k < len then Array.sub (arr, k) else ~1 end)
                                          end
                                        else
                                          let
                                            val tbl : int IntTable.table = IntTable.new (Int.max (16, List.length intPairs * 2))
                                            val () = List.app (fn (k, id) => IntTable.insert (tbl, k, id)) intPairs
                                            val col = RelCol.int fkName
                                          in
                                            if hasN then
                                              SOME (nT, fn r =>
                                                case RelCol.getOpt col (fkData, r) of
                                                  NONE => ~1
                                                | SOME k => Option.getOpt (IntTable.find (tbl, k), ~1))
                                            else
                                              SOME (nT, fn r => Option.getOpt (IntTable.find (tbl, RelCol.get col (fkData, r)), ~1))
                                          end
                                      end
                                  end
                              | (SOME pairs, RelCol.KString) =>
                                  let
                                    val strPairs =
                                      List.map (fn (k, id) =>
                                        (case k of CubeDim.KString s => s | _ => CubeDim.memberKeyToString k, id)) pairs
                                    val col = RelCol.string fkName
                                  in
                                    if List.length strPairs <= 8 then
                                      let
                                        val vec = Vector.fromList strPairs
                                        val vLen = Vector.length vec
                                        fun findSmall s =
                                          let
                                            fun go i =
                                              if i >= vLen then ~1
                                              else
                                                let val (ks, id) = Vector.sub (vec, i)
                                                in if s = ks then id else go (i + 1) end
                                          in
                                            go 0
                                          end
                                      in
                                        if hasN then
                                          SOME (nT, fn r =>
                                            case RelCol.getOpt col (fkData, r) of
                                              NONE => ~1
                                            | SOME s => findSmall s)
                                        else
                                          SOME (nT, fn r => findSmall (RelCol.get col (fkData, r)))
                                      end
                                    else
                                      let
                                        val tbl : int StringTable.table = StringTable.new (Int.max (16, List.length strPairs * 2))
                                        val () = List.app (fn (ks, id) => StringTable.insert (tbl, ks, id)) strPairs
                                      in
                                        if hasN then
                                          SOME (nT, fn r =>
                                            case RelCol.getOpt col (fkData, r) of
                                              NONE => ~1
                                            | SOME s => Option.getOpt (StringTable.find (tbl, s), ~1))
                                        else
                                          SOME (nT, fn r => Option.getOpt (StringTable.find (tbl, RelCol.get col (fkData, r)), ~1))
                                      end
                                  end
                              | _ => NONE
                            end
                        end

                      fun buildAllNonPc [] acc = SOME (List.rev acc)
                        | buildAllNonPc (rd :: rest) acc =
                            case buildNonPcLookup rd of
                              NONE => NONE
                            | SOME lk => buildAllNonPc rest ((rd, lk) :: acc)
                    in
                      case (pcLookupOpt, buildAllNonPc nonPcDims []) of
                        (SOME lookupPc, SOME nonPcBuilt) =>
                          let
                            val nSlicesInf =
                              List.foldl (fn ((_, (nT, _)), acc) => IntInf.* (acc, IntInf.fromInt nT))
                                (IntInf.fromInt 1) nonPcBuilt
                            val totalInf = IntInf.* (nSlicesInf, IntInf.fromInt nAccts)
                          in
                            if nSlicesInf <= 0 orelse totalInf > IntInf.fromInt 250000 then NONE
                            else
                              let
                                val nSlices = IntInf.toInt nSlicesInf
                                val totalSlots = nSlices * nAccts
                                val sumArr = Array.array (totalSlots, Rational.zero)
                                val seenArr = Array.array (totalSlots, false)

                                val lookupSlice : int -> int =
                                  case nonPcBuilt of
                                    [] => (fn _ => 0)
                                  | [(_, (_, f0))] => f0
                                  | _ =>
                                      let val vec = Vector.fromList (List.map #2 nonPcBuilt)
                                          val len = Vector.length vec
                                      in
                                        fn r =>
                                          let
                                            fun go (i, acc) =
                                              if i >= len then acc
                                              else
                                                let
                                                  val (nT, f) = Vector.sub (vec, i)
                                                  val idx = f r
                                                in
                                                  if idx < 0 then ~1
                                                  else go (i + 1, acc * nT + idx)
                                                end
                                          in
                                            go (0, 0)
                                          end
                                      end

                                fun scanLoop r =
                                  if r >= nRows then ()
                                  else
                                    let val pcId = lookupPc r
                                    in
                                      if pcId < 0 then scanLoop (r + 1)
                                      else
                                        let val sl = lookupSlice r
                                        in
                                          if sl < 0 then scanLoop (r + 1)
                                          else
                                            case readAmt r of
                                              NONE => scanLoop (r + 1)
                                            | SOME q =>
                                                let val idx = sl * nAccts + pcId
                                                in
                                                  if Array.sub (seenArr, idx) then
                                                    Array.update (sumArr, idx, Rational.+ (Array.sub (sumArr, idx), q))
                                                  else
                                                    (Array.update (sumArr, idx, q);
                                                     Array.update (seenArr, idx, true));
                                                  scanLoop (r + 1)
                                                end
                                        end
                                    end
                                val () = scanLoop 0

                                val pcCompiled = compilePcHier (pcH, #isAllowed pcRd)
                                val chVec = #children pcCompiled
                                val opVec = #unaryOps pcCompiled
                                val okVec = #allowed pcCompiled

                                (* Pre-decode slice coordinates -> sorted (lowerRole, memberId) list *)
                                val nonPcTargetVecs =
                                  Vector.fromList (List.map (fn (rd, _) =>
                                    (lowerAscii (#roleName (#du rd)), Vector.fromList (#targets rd))) nonPcBuilt)
                                val nNonPcDims = Vector.length nonPcTargetVecs
                                val nonPcStrides =
                                  let
                                    val arr = Array.array (nNonPcDims, 1)
                                    fun fill (i, prod) =
                                      if i < 0 then ()
                                      else
                                        (Array.update (arr, i, prod);
                                         fill (i - 1, prod * Vector.length (#2 (Vector.sub (nonPcTargetVecs, i)))))
                                  in
                                    fill (nNonPcDims - 1, 1);
                                    Array.vector arr
                                  end

                                fun decodeSlice (sl : int) : (string * int) list =
                                  let
                                    fun go (i, rem, acc) =
                                      if i >= nNonPcDims then acc
                                      else
                                        let
                                          val (rLow, vec) = Vector.sub (nonPcTargetVecs, i)
                                          val st = Vector.sub (nonPcStrides, i)
                                          val idx = rem div st
                                          val rem' = rem mod st
                                        in
                                          go (i + 1, rem', (rLow, Vector.sub (vec, idx)) :: acc)
                                        end
                                  in
                                    ListSort.sort compareDimPair (go (0, sl, []))
                                  end

                                val pcRoleLow = lowerAscii (#roleName (#du pcRd))
                                val mNameLow = lowerAscii (#name m)

                                fun insertSortedPair (p as (rLow, _), []) = [p]
                                  | insertSortedPair (p as (rLow, _), ys as (y as (yr, _)) :: rest) =
                                      if String.compare (rLow, yr) <> GREATER then p :: ys
                                      else y :: insertSortedPair (p, rest)

                                val cacheOutRef = ref emptyCache

                                fun finishLinearSlice (sl : int) : unit =
                                  let
                                    val base = sl * nAccts
                                    fun rollup id =
                                      if id < 0 then ()
                                      else
                                        (if not (Vector.sub (okVec, id)) then
                                           Array.update (seenArr, base + id, false)
                                         else
                                           let
                                             val ch = Vector.sub (chVec, id)
                                             val nCh = Vector.length ch
                                           in
                                             if nCh > 0 then
                                               let
                                                 fun foldCh (i, accQ, accSeen) =
                                                   if i >= nCh then (accQ, accSeen)
                                                   else
                                                     let val cid = Vector.sub (ch, i)
                                                     in
                                                       if not (Vector.sub (okVec, cid))
                                                          orelse not (Array.sub (seenArr, base + cid)) then
                                                         foldCh (i + 1, accQ, accSeen)
                                                       else
                                                         let val cv = Array.sub (sumArr, base + cid)
                                                         in
                                                           case Vector.sub (opVec, cid) of
                                                             CubeDim.OpIgnore => foldCh (i + 1, accQ, accSeen)
                                                           | CubeDim.OpPlus =>
                                                               foldCh (i + 1,
                                                                 if accSeen then Rational.+ (accQ, cv) else cv,
                                                                 true)
                                                           | CubeDim.OpMinus =>
                                                               foldCh (i + 1,
                                                                 if accSeen then Rational.- (accQ, cv) else Rational.~ cv,
                                                                 true)
                                                           | CubeDim.OpWeight w =>
                                                               let val wv = Rational.* (w, cv)
                                                               in
                                                                 foldCh (i + 1,
                                                                   if accSeen then Rational.+ (accQ, wv) else wv,
                                                                   true)
                                                               end
                                                           | _ => foldCh (i + 1, accQ, accSeen)
                                                         end
                                                     end
                                                 val initIdx = base + id
                                                 val initSeen = Array.sub (seenArr, initIdx)
                                                 val initQ = if initSeen then Array.sub (sumArr, initIdx) else Rational.zero
                                                 val (resQ, resSeen) = foldCh (0, initQ, initSeen)
                                               in
                                                 Array.update (sumArr, initIdx, resQ);
                                                 Array.update (seenArr, initIdx, resSeen)
                                               end
                                             else ()
                                           end;
                                         rollup (id - 1))
                                    val () = rollup (nAccts - 1)
                                    val nonPcSorted = decodeSlice sl
                                    val () =
                                      List.app (fn tId =>
                                        if tId >= 0 andalso tId < nAccts andalso Array.sub (seenArr, base + tId) then
                                          let
                                            val coords = insertSortedPair ((pcRoleLow, tId), nonPcSorted)
                                            val cv = CubeVal.VRational (Array.sub (sumArr, base + tId))
                                          in
                                            cacheOutRef := insertCellPreSorted (!cacheOutRef, mNameLow, coords, cv)
                                          end
                                        else ()) (#targets pcRd)
                                  in
                                    ()
                                  end

                                fun finishGeneralSlice (sl : int) : unit =
                                  let
                                    val base = sl * nAccts
                                    val vals = Array.tabulate (nAccts, fn id =>
                                      if Array.sub (seenArr, base + id) then
                                        CubeVal.VRational (Array.sub (sumArr, base + id))
                                      else CubeVal.Empty)
                                    val () = evalPcArrayInPlace (pcCompiled, vals)
                                    val nonPcSorted = decodeSlice sl
                                  in
                                    List.app (fn tId =>
                                      if tId >= 0 andalso tId < nAccts then
                                        let val cv = Array.sub (vals, tId)
                                        in
                                          if not (CubeVal.isEmpty cv) then
                                            let val coords = insertSortedPair ((pcRoleLow, tId), nonPcSorted)
                                            in cacheOutRef := insertCellPreSorted (!cacheOutRef, mNameLow, coords, cv) end
                                          else ()
                                        end
                                      else ()) (#targets pcRd)
                                  end

                                fun loopSlices sl =
                                  if sl >= nSlices then ()
                                  else
                                    (if #allLinear pcCompiled then finishLinearSlice sl
                                     else finishGeneralSlice sl;
                                     loopSlices (sl + 1))
                                val () = loopSlices 0

                                val stats : CellSet.exec_stats = {
                                  molapHits = 0,
                                  rolapRelBatches = 1,
                                  rolapSqliteBatches = 0,
                                  sqliteRowsFetched = 0,
                                  calcPasses = 0,
                                  cellsEvaluated = 0,
                                  cellsNonEmpty = 0,
                                  pushedSqls = []
                                }
                              in
                                SOME (!cacheOutRef, stats)
                              end
                          end
                      | _ => NONE
                    end
              end
          end
    end

  (* ---- Execute Additive / Avg ROLAP Measures ---- *)

  fun evalAdditiveRolap (mg : CubeSchema.measure_group,
                         src : fact_source,
                         rDims : resolved_dim list,
                         measures : CubeSchema.measure_def list)
      : cell_cache * CellSet.exec_stats =
    if List.exists (fn rd => (#hasExtraFilter rd orelse not (#isAllOnly rd)) andalso List.null (#allowedKeys rd)) rDims then
      (emptyCache, emptyStats)
    else
    case (case src of FactRel r => tryEvalFastPcRatFactRel (r, rDims, measures) | FactSqlite _ => NONE) of
      SOME res => res
    | NONE =>
    let
      val (filteredRel, isEmpty, postFilters) = buildFilteredFact (src, rDims)
      val forSqlite = isSqliteSource src
    in
      if isEmpty then
        (emptyCache, emptyStats)
      else
        let
          val roleNames = List.map (fn rd => #roleName (#du rd)) rDims

          (* Identify dims needing GROUP BY vs fixed single-target dims vs ParentChild dims *)
          val needGroupFlags : bool list =
            List.map (fn rd =>
              #isPcNonPlus rd orelse (not (#isAllOnly rd) andalso List.length (#targets rd) > 1)) rDims

          (* Also include post-filtered dims in groupBy so SML can filter by allowedKeySet *)
          val postFilterRoleSet =
            List.foldl (fn ((rd, _), s) => StringSet.add (s, lowerAscii (#roleName (#du rd))))
              StringSet.empty postFilters

          val finalGroupFlags : bool list =
            ListPair.map (fn (rd, g) =>
              g orelse StringSet.member (postFilterRoleSet, lowerAscii (#roleName (#du rd))))
              (rDims, needGroupFlags)

          val groupedDims : (int * resolved_dim) list =
            let
              fun collect (_, [], [], acc) = List.rev acc
                | collect (i, rd :: rds, gf :: gfs, acc) =
                    if gf then collect (i + 1, rds, gfs, (i, rd) :: acc)
                    else collect (i + 1, rds, gfs, acc)
                | collect (_, _, _, acc) = List.rev acc
            in
              collect (0, rDims, finalGroupFlags, [])
            end

          val groupByCols : RelCol.any_col list =
            List.map (fn (_, rd) =>
              let val fk = #factKeyCol (#du rd)
              in anyColForNameKind (fk, schemaColKind (src, fk)) end) groupedDims

          val aggPlans =
            let
              fun build (i, []) = []
                | build (i, m :: rest) =
                    buildSingleAggPlan (i, m, #aggKind m, src) :: build (i + 1, rest)
            in
              build (0, measures)
            end

          val hasFallbackScan =
            List.exists (fn MAggFallbackScanRat _ => true | _ => false) aggPlans

          val baseColsNeeded =
            let
              val fkNames = List.map (fn (_, rd) => #factKeyCol (#du rd)) groupedDims
              val scNames =
                List.mapPartial (fn m => if #sourceCol m = "" then NONE else SOME (#sourceCol m)) measures
              val seen = ref StringSet.empty
              val out = ref ([] : string list)
              val () = List.app (fn nm =>
                if not (StringSet.member (!seen, nm)) then
                  (seen := StringSet.add (!seen, nm); out := nm :: (!out))
                else ()) (fkNames @ scNames)
            in
              List.rev (!out)
            end

          val (matRel, rowCntRdOpt, valReaders) =
            if hasFallbackScan then
              let
                val projCols = List.map (fn nm => anyColForNameKind (nm, schemaColKind (src, nm))) baseColsNeeded
                val projected = if List.null projCols then filteredRel else Rel.projectDroppingKeys projCols filteredRel
                val mat = Rel.materialize projected
                val rds = List.map (fn m => mkRawRowReader (mat, m, #aggKind m)) measures
              in
                (mat, NONE, rds)
              end
            else
              let
                val rowCntCol = RelCol.int "__cube_row_cnt"
                val rowCntAgg = RelExpr.Agg.count rowCntCol
                val aggList =
                  rowCntAgg ::
                  List.concat (List.map (fn p =>
                    case p of
                      MAggCountRow _ => []
                    | MAggSingle {agg, ...} => [agg]
                    | MAggAvg {sumAgg, cntAgg, ...} => [sumAgg, cntAgg]
                    | MAggFoldRat {agg, ...} => [agg]
                    | MAggFallbackScanRat _ => []) aggPlans)
                val queryRel =
                  if List.null groupByCols then Rel.aggAll aggList filteredRel
                  else Rel.groupBy groupByCols aggList filteredRel
                val mat = Rel.materialize queryRel
                val cntD = Rel.colData (mat, "__cube_row_cnt")
                fun cntReader row = Option.getOpt (RelCol.getOpt rowCntCol (cntD, row), 0)
                val rds =
                  List.map (fn p =>
                    case p of
                      MAggCountRow {prec, ...} =>
                        (fn row =>
                           let val n = cntReader row
                           in
                             case prec of
                               CubeSchema.PrecReal => RMVReal (Real.fromInt n)
                             | CubeSchema.PrecInt64 => RMVInt64 (Int64.fromInt n)
                             | CubeSchema.PrecRational => RMVRat (Rational.fromInt n)
                           end)
                    | MAggSingle {readRow, ...} => readRow mat
                    | MAggAvg {readRow, ...} => readRow mat
                    | MAggFoldRat {readRow, ...} => readRow mat
                    | MAggFallbackScanRat _ => (fn _ => RMVEmpty)) aggPlans
              in
                (mat, SOME cntReader, rds)
              end

          val tel = Rel.lastTelemetry matRel
          val sql = if forSqlite then RelSqlite.lastSql matRel else ""
          val stats : CellSet.exec_stats =
            if forSqlite then
              {
                molapHits = 0,
                rolapRelBatches = 0,
                rolapSqliteBatches = 1,
                sqliteRowsFetched = #rowsFetched tel,
                calcPasses = 0,
                cellsEvaluated = 0,
                cellsNonEmpty = 0,
                pushedSqls = if sql = "" then [] else [sql]
              }
            else
              {
                molapHits = 0,
                rolapRelBatches = 1,
                rolapSqliteBatches = 0,
                sqliteRowsFetched = 0,
                calcPasses = 0,
                cellsEvaluated = 0,
                cellsNonEmpty = 0,
                pushedSqls = []
              }

          val nRows = Rel.nrows matRel
          val nMeas = List.length measures
          val measVec = Vector.fromList measures
          val valRdVec = Vector.fromList valReaders

          val grpKeyReaders =
            Vector.fromList (List.map (fn (idx, rd) =>
              (idx, rd, makeKeyReader (Rel.colData (matRel, #factKeyCol (#du rd))))) groupedDims)

          val pcDimIndices =
            let
              fun collect (_, [], acc) = List.rev acc
                | collect (i, rd :: rds, acc) =
                    if #isPcNonPlus rd then collect (i + 1, rds, (i, rd) :: acc)
                    else collect (i + 1, rds, acc)
            in
              collect (0, rDims, [])
            end

          val rDimVec = Vector.fromList rDims
          val nDims = Vector.length rDimVec
        in
          if nRows = 0 then
            (emptyCache, stats)
          else if List.null pcDimIndices then
            (* Fast direct rollup across non-ParentChild dimensions *)
            let
              val accMapRef : val_acc vector CoordIntMap.map ref = ref CoordIntMap.empty
              fun getOrAddAcc (coord : int list) : val_acc vector =
                case CoordIntMap.find (!accMapRef, coord) of
                  SOME av => av
                | NONE =>
                    let
                      val av = Vector.tabulate (nMeas, fn j =>
                        let val m = Vector.sub (measVec, j)
                        in newValAcc (#aggKind m, #precision m) end)
                    in
                      accMapRef := CoordIntMap.insert (!accMapRef, coord, av);
                      av
                    end

              fun processRow r =
                let
                  val rowOk =
                    case rowCntRdOpt of
                      NONE => true
                    | SOME cntRd => cntRd r > 0
                in
                  if not rowOk then ()
                  else
                    let
                      (* Check postFilters & resolve matching target IDs for grouped dims *)
                      val grpTargetsArr = Array.array (nDims, ([] : int list))
                      val () =
                        let
                          fun initNonGrp i =
                            if i >= nDims then ()
                            else
                              let val rd = Vector.sub (rDimVec, i)
                              in
                                if not (List.exists (fn (gi, _) => gi = i) groupedDims) then
                                  Array.update (grpTargetsArr, i, #targets rd)
                                else ();
                                initNonGrp (i + 1)
                              end
                        in
                          initNonGrp 0
                        end

                      val allValid = ref true
                      val () =
                        Vector.app (fn (dimIdx, rd, kRd) =>
                          if not (!allValid) then ()
                          else
                            let
                              val kOpt = readMemberKeyOpt (kRd, r)
                              val keyAllowed =
                                case kOpt of
                                  NONE => false
                                | SOME k =>
                                    if List.null postFilters then true
                                    else memberInKeySet (#allowedKeySet rd, k)
                            in
                              if not keyAllowed then allValid := false
                              else
                                let val ts = resolveRowTargets (rd, kOpt)
                                in
                                  if List.null ts then allValid := false
                                  else Array.update (grpTargetsArr, dimIdx, ts)
                                end
                            end) grpKeyReaders
                    in
                      if not (!allValid) then ()
                      else
                        let
                          val targetLists = List.tabulate (nDims, fn i => Array.sub (grpTargetsArr, i))
                          val coords = cartesianLists targetLists
                          val rowVals = Vector.tabulate (nMeas, fn j => Vector.sub (valRdVec, j) r)
                        in
                          List.app (fn c =>
                            let val av = getOrAddAcc c
                            in
                              let
                                fun stepM j =
                                  if j >= nMeas then ()
                                  else
                                    (stepValAcc (Vector.sub (av, j), Vector.sub (rowVals, j));
                                     stepM (j + 1))
                              in
                                stepM 0
                              end
                            end) coords
                        end
                    end
                end

              fun loopRows r =
                if r >= nRows then ()
                else (processRow r; loopRows (r + 1))
              val () = loopRows 0

              val cacheOut =
                CoordIntMap.foldli (fn (coordIds, accVec, cAcc) =>
                  let
                    val dimPairs = ListPair.zip (roleNames, coordIds)
                    fun addM (j, mp) =
                      if j >= nMeas then mp
                      else
                        let
                          val v = finishValAcc (Vector.sub (accVec, j))
                          val mName = #name (Vector.sub (measVec, j))
                        in
                          addM (j + 1, insertCell (mp, mName, dimPairs, v))
                        end
                  in
                    addM (0, cAcc)
                  end) emptyCache (!accMapRef)
            in
              (cacheOut, stats)
            end
          else
            (* Parent-child unary operator evaluation: group by (nonPcTargetCoords, pcMemberIds) first *)
            let
              val pcSet = List.foldl (fn ((i, _), s) => IntSet.add (s, i)) IntSet.empty pcDimIndices
              val nonPcIndices =
                let
                  fun go i =
                    if i >= nDims then []
                    else if IntSet.member (pcSet, i) then go (i + 1)
                    else i :: go (i + 1)
                in
                  go 0
                end

              (* Collect raw leaf values keyed by (nonPcTargets @ pcMemberIds) *)
              val rawAccRef : val_acc vector CoordIntMap.map ref = ref CoordIntMap.empty
              val nonPcCoordsSeenRef : IntSet.set CoordIntMap.map ref = ref CoordIntMap.empty

              fun getOrAddRaw (coord : int list) : val_acc vector =
                case CoordIntMap.find (!rawAccRef, coord) of
                  SOME av => av
                | NONE =>
                    let
                      val av = Vector.tabulate (nMeas, fn j =>
                        let val m = Vector.sub (measVec, j)
                        in newValAcc (#aggKind m, #precision m) end)
                    in
                      rawAccRef := CoordIntMap.insert (!rawAccRef, coord, av);
                      av
                    end

              fun processRow r =
                let
                  val rowOk =
                    case rowCntRdOpt of
                      NONE => true
                    | SOME cntRd => cntRd r > 0
                in
                  if not rowOk then ()
                  else
                    let
                      val slotValsArr = Array.array (nDims, ([] : int list))
                      val () =
                        List.app (fn i =>
                          let val rd = Vector.sub (rDimVec, i)
                          in
                            if not (List.exists (fn (gi, _) => gi = i) groupedDims) then
                              Array.update (slotValsArr, i, #targets rd)
                            else ()
                          end) nonPcIndices

                      val allValid = ref true
                      val () =
                        Vector.app (fn (dimIdx, rd, kRd) =>
                          if not (!allValid) then ()
                          else
                            let
                              val kOpt = readMemberKeyOpt (kRd, r)
                            in
                              case kOpt of
                                NONE => allValid := false
                              | SOME k =>
                                  if not (List.null postFilters) andalso not (memberInKeySet (#allowedKeySet rd, k)) then
                                    allValid := false
                                  else if IntSet.member (pcSet, dimIdx) then
                                    let val mIds = findKeyIds (#keyToMembers rd, k)
                                    in
                                      if List.null mIds then allValid := false
                                      else Array.update (slotValsArr, dimIdx, mIds)
                                    end
                                  else
                                    let val ts = resolveRowTargets (rd, SOME k)
                                    in
                                      if List.null ts then allValid := false
                                      else Array.update (slotValsArr, dimIdx, ts)
                                    end
                            end) grpKeyReaders
                    in
                      if not (!allValid) then ()
                      else
                        let
                          val nonPcLists = List.map (fn i => Array.sub (slotValsArr, i)) nonPcIndices
                          val pcLists = List.map (fn (i, _) => Array.sub (slotValsArr, i)) pcDimIndices
                          val nonPcCoords = cartesianLists nonPcLists
                          val pcCoords = cartesianLists pcLists
                          val rowVals = Vector.tabulate (nMeas, fn j => Vector.sub (valRdVec, j) r)
                        in
                          List.app (fn npc =>
                            List.app (fn pcc =>
                              let
                                val av = getOrAddRaw (npc @ pcc)
                                fun stepM j =
                                  if j >= nMeas then ()
                                  else (stepValAcc (Vector.sub (av, j), Vector.sub (rowVals, j)); stepM (j + 1))
                              in
                                stepM 0
                              end) pcCoords) nonPcCoords;
                          ignore nonPcCoordsSeenRef
                        end
                    end
                end

              fun loopRows r =
                if r >= nRows then ()
                else (processRow r; loopRows (r + 1))
              val () = loopRows 0

              (* For each measure, iteratively collapse each ParentChild dimension bottom-up *)
              val nNonPc = List.length nonPcIndices

              fun splitAt (xs : int list, k : int) : int list * int list =
                let
                  fun go (0, zs, acc) = (List.rev acc, zs)
                    | go (_, [], acc) = (List.rev acc, [])
                    | go (m, z :: zs, acc) = go (m - 1, zs, z :: acc)
                in
                  go (k, xs, [])
                end

              fun collapseMeasure (j : int, cacheAcc : cell_cache) : cell_cache =
                let
                  val mName = #name (Vector.sub (measVec, j))
                  (* Map from full key (nonPc @ pc) -> cell_val *)
                  val initValMap : CubeVal.cell_val CoordIntMap.map =
                    CoordIntMap.foldli (fn (k, accVec, mp) =>
                      let val v = finishValAcc (Vector.sub (accVec, j))
                      in if CubeVal.isEmpty v then mp else CoordIntMap.insert (mp, k, v) end)
                      CoordIntMap.empty (!rawAccRef)

                  (* Collapse one ParentChild dim at position `pos` in pcDimIndices *)
                  fun collapsePcDim (pos : int, (_, rd : resolved_dim), curMap : CubeVal.cell_val CoordIntMap.map)
                      : CubeVal.cell_val CoordIntMap.map =
                    let
                      val splitIdx = nNonPc + pos
                      (* Group entries by (prefix @ suffix) omitting element at splitIdx *)
                      val groupedByOtherRef : CubeVal.cell_val IntMap.map CoordIntMap.map ref = ref CoordIntMap.empty
                      val () =
                        CoordIntMap.appi (fn (fullK, v) =>
                          let
                            val (pfx, rest) = splitAt (fullK, splitIdx)
                          in
                            case rest of
                              [] => ()
                            | pcId :: sfx =>
                                let
                                  val otherK = pfx @ sfx
                                  val prev =
                                    case CoordIntMap.find (!groupedByOtherRef, otherK) of
                                      SOME im => im
                                    | NONE => IntMap.empty
                                in
                                  groupedByOtherRef :=
                                    CoordIntMap.insert (!groupedByOtherRef, otherK, IntMap.insert (prev, pcId, v))
                                end
                          end) curMap
                      val pcCompiled = compilePcHier (#hier rd, #isAllowed rd)
                    in
                      CoordIntMap.foldli (fn (otherK, directMap, outMp) =>
                        let
                          val evaled = evalPcHierarchyCompiled (pcCompiled, directMap, #targets rd)
                        in
                          IntMap.foldli (fn (tId, tv, mp2) =>
                            let
                              val (pfx, sfx) = splitAt (otherK, splitIdx)
                              val fullK = pfx @ (tId :: sfx)
                            in
                              CoordIntMap.insert (mp2, fullK, tv)
                            end) outMp evaled
                        end) CoordIntMap.empty (!groupedByOtherRef)
                    end

                  fun collapseAll (_, [], curMap) = curMap
                    | collapseAll (pos, pc :: rest, curMap) =
                        collapseAll (pos + 1, rest, collapsePcDim (pos, pc, curMap))

                  val finalMap = collapseAll (0, pcDimIndices, initValMap)

                  (* Reassemble canonical dimRole ordering *)
                  val nonPcRoles = List.map (fn i => #roleName (#du (Vector.sub (rDimVec, i)))) nonPcIndices
                  val pcRoles = List.map (fn (_, rd) => #roleName (#du rd)) pcDimIndices
                  val combinedRoles = nonPcRoles @ pcRoles
                in
                  CoordIntMap.foldli (fn (kIds, v, cAcc) =>
                    let val dimPairs = ListPair.zip (combinedRoles, kIds)
                    in insertCell (cAcc, mName, dimPairs, v) end) cacheAcc finalMap
                end

              fun loopMeas (j, cAcc) =
                if j >= nMeas then cAcc
                else loopMeas (j + 1, collapseMeasure (j, cAcc))
            in
              (loopMeas (0, emptyCache), stats)
            end
        end
    end

  (* ---- Execute AggDistinctCount ROLAP Measures ---- *)

  fun evalDistinctRolap (src : fact_source,
                         rDims : resolved_dim list,
                         measures : CubeSchema.measure_def list)
      : cell_cache * CellSet.exec_stats =
    let
      val (filteredRel, isEmpty, postFilters) = buildFilteredFact (src, rDims)
      val forSqlite = isSqliteSource src
    in
      if isEmpty then (emptyCache, emptyStats)
      else
        let
          val roleNames = List.map (fn rd => #roleName (#du rd)) rDims
          val postFilterRoleSet =
            List.foldl (fn ((rd, _), s) => StringSet.add (s, lowerAscii (#roleName (#du rd))))
              StringSet.empty postFilters

          val groupedDims : (int * resolved_dim) list =
            let
              fun collect (_, [], acc) = List.rev acc
                | collect (i, rd :: rds, acc) =
                    let
                      val needG =
                        #isPcNonPlus rd
                        orelse (not (#isAllOnly rd) andalso List.length (#targets rd) > 1)
                        orelse StringSet.member (postFilterRoleSet, lowerAscii (#roleName (#du rd)))
                    in
                      if needG then collect (i + 1, rds, (i, rd) :: acc)
                      else collect (i + 1, rds, acc)
                    end
            in
              collect (0, rDims, [])
            end

          val groupByCols =
            List.map (fn (_, rd) =>
              let val fk = #factKeyCol (#du rd)
              in anyColForNameKind (fk, schemaColKind (src, fk)) end) groupedDims

          val rDimVec = Vector.fromList rDims
          val nDims = Vector.length rDimVec

          fun countToCellVal (prec : CubeSchema.precision_mode, n : int) : CubeVal.cell_val =
            case prec of
              CubeSchema.PrecInt64 => CubeVal.VInt64 (Int64.fromInt n)
            | CubeSchema.PrecReal => CubeVal.VReal (Real.fromInt n)
            | CubeSchema.PrecRational => CubeVal.VRational (Rational.fromInt n)

          fun evalOne (m : CubeSchema.measure_def, (cacheAcc, statsAcc)) =
            let
              val sc = #sourceCol m
              val srcKind = schemaColKind (src, sc)
              val srcAny = anyColForNameKind (sc, srcKind)
              val prec = #precision m
            in
              if List.null groupByCols then
                (* Single target cell: push COUNT(DISTINCT col) directly *)
                let
                  val cntCol = RelCol.int "__cube_row_cnt"
                  val dcCol = RelCol.int "__cube_dc"
                  val qRel = Rel.aggAll [RelExpr.Agg.count cntCol, RelExpr.Agg.countDistinct (dcCol, srcAny)] filteredRel
                  val mat = Rel.materialize qRel
                  val tel = Rel.lastTelemetry mat
                  val sql = if forSqlite then RelSqlite.lastSql mat else ""
                  val st : CellSet.exec_stats =
                    if forSqlite then
                      {molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 1,
                       sqliteRowsFetched = #rowsFetched tel, calcPasses = 0,
                       cellsEvaluated = 0, cellsNonEmpty = 0,
                       pushedSqls = if sql = "" then [] else [sql]}
                    else
                      {molapHits = 0, rolapRelBatches = 1, rolapSqliteBatches = 0,
                       sqliteRowsFetched = 0, calcPasses = 0,
                       cellsEvaluated = 0, cellsNonEmpty = 0, pushedSqls = []}
                in
                  if Rel.nrows mat = 0 then (cacheAcc, addStats (statsAcc, st))
                  else
                    let
                      val cntD = Rel.colData (mat, "__cube_row_cnt")
                      val dcD = Rel.colData (mat, "__cube_dc")
                      val rowCnt = Option.getOpt (RelCol.getOpt cntCol (cntD, 0), 0)
                      val dcVal = Option.getOpt (RelCol.getOpt dcCol (dcD, 0), 0)
                    in
                      if rowCnt <= 0 then (cacheAcc, addStats (statsAcc, st))
                      else
                        let
                          val targetLists = List.map #targets rDims
                          val coords = cartesianLists targetLists
                          val cv = countToCellVal (prec, dcVal)
                          val c' =
                            List.foldl (fn (coordIds, mp) =>
                              insertCell (mp, #name m, ListPair.zip (roleNames, coordIds), cv))
                              cacheAcc coords
                        in
                          (c', addStats (statsAcc, st))
                        end
                    end
                end
              else
                (* Multiple target cells: GROUP BY (fkCols..., srcCol) + row count, then count distinct per target in SML *)
                let
                  val cntCol = RelCol.int "__cube_row_cnt"
                  val dedupCols =
                    if List.exists (fn c => RelCol.anyName c = sc) groupByCols then groupByCols
                    else groupByCols @ [srcAny]
                  val qRel = Rel.groupBy dedupCols [RelExpr.Agg.count cntCol] filteredRel
                  val mat = Rel.materialize qRel
                  val tel = Rel.lastTelemetry mat
                  val sql = if forSqlite then RelSqlite.lastSql mat else ""
                  val st : CellSet.exec_stats =
                    if forSqlite then
                      {molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 1,
                       sqliteRowsFetched = #rowsFetched tel, calcPasses = 0,
                       cellsEvaluated = 0, cellsNonEmpty = 0,
                       pushedSqls = if sql = "" then [] else [sql]}
                    else
                      {molapHits = 0, rolapRelBatches = 1, rolapSqliteBatches = 0,
                       sqliteRowsFetched = 0, calcPasses = 0,
                       cellsEvaluated = 0, cellsNonEmpty = 0, pushedSqls = []}
                  val nRows = Rel.nrows mat
                  val grpKeyReaders =
                    Vector.fromList (List.map (fn (idx, rd) =>
                      (idx, rd, makeKeyReader (Rel.colData (mat, #factKeyCol (#du rd))))) groupedDims)
                  val srcData = Rel.colData (mat, sc)

                  val targetSetsRef : StringSet.set CoordIntMap.map ref = ref CoordIntMap.empty

                  fun recordRow r =
                    let
                      val slotTargetsArr = Array.array (nDims, ([] : int list))
                      val () =
                        let
                          fun init i =
                            if i >= nDims then ()
                            else
                              (if not (List.exists (fn (gi, _) => gi = i) groupedDims) then
                                 Array.update (slotTargetsArr, i, #targets (Vector.sub (rDimVec, i)))
                               else ();
                               init (i + 1))
                        in
                          init 0
                        end
                      val ok = ref true
                      val () =
                        Vector.app (fn (dimIdx, rd, kRd) =>
                          if not (!ok) then ()
                          else
                            let val kOpt = readMemberKeyOpt (kRd, r)
                            in
                              case kOpt of
                                NONE => ok := false
                              | SOME k =>
                                  if not (List.null postFilters) andalso not (memberInKeySet (#allowedKeySet rd, k)) then
                                    ok := false
                                  else
                                    let val ts = resolveRowTargets (rd, SOME k)
                                    in
                                      if List.null ts then ok := false
                                      else Array.update (slotTargetsArr, dimIdx, ts)
                                    end
                            end) grpKeyReaders
                    in
                      if not (!ok) then ()
                      else
                        let
                          val targetLists = List.tabulate (nDims, fn i => Array.sub (slotTargetsArr, i))
                          val coords = cartesianLists targetLists
                          val vOpt = RelCol.showOptAt (srcData, r)
                        in
                          List.app (fn c =>
                            let
                              val prev =
                                case CoordIntMap.find (!targetSetsRef, c) of
                                  SOME s => s
                                | NONE => StringSet.empty
                              val next =
                                case vOpt of
                                  NONE => prev
                                | SOME s => StringSet.add (prev, s)
                            in
                              targetSetsRef := CoordIntMap.insert (!targetSetsRef, c, next)
                            end) coords
                        end
                    end

                  fun loop r = if r >= nRows then () else (recordRow r; loop (r + 1))
                  val () = loop 0
                  val c' =
                    CoordIntMap.foldli (fn (coordIds, sSet, mp) =>
                      insertCell (mp, #name m, ListPair.zip (roleNames, coordIds),
                                  countToCellVal (prec, StringSet.size sSet)))
                      cacheAcc (!targetSetsRef)
                in
                  (c', addStats (statsAcc, st))
                end
            end
        in
          List.foldl evalOne (emptyCache, emptyStats) measures
        end
    end

  (* ---- Execute Semi-Additive ROLAP Measures ---- *)

  fun evalSemiAdditiveRolap (src : fact_source,
                             rDims : resolved_dim list,
                             measures : CubeSchema.measure_def list)
      : cell_cache * CellSet.exec_stats =
    let
      (* Group semi-additive measures by (lowerAscii timeDim, Option.map lowerAscii accountDim) *)
      fun groupKey (m : CubeSchema.measure_def) : string * string option =
        let
          val td =
            case #timeDim m of
              SOME s => lowerAscii s
            | NONE => raise RolapError ("Semi-additive measure '" ^ #name m ^ "' has no timeDim")
          val ad =
            case #aggKind m of
              CubeSchema.AggByAccount _ => Option.map lowerAscii (#accountDim m)
            | _ => NONE
        in
          (td, ad)
        end

      fun insertGrouped (m, []) = [(groupKey m, [m])]
        | insertGrouped (m, (k, ms) :: rest) =
            if k = groupKey m then (k, ms @ [m]) :: rest
            else (k, ms) :: insertGrouped (m, rest)

      val groups = List.foldl insertGrouped [] measures
      val rDimVec = Vector.fromList rDims
      val nDims = Vector.length rDimVec
      val roleNames = List.map (fn rd => #roleName (#du rd)) rDims

      fun findDimIdxByRole (rLow : string) : int =
        let
          fun scan i =
            if i >= nDims then
              raise RolapError ("Dimension role '" ^ rLow ^ "' not found in measure group")
            else if lowerAscii (#roleName (#du (Vector.sub (rDimVec, i)))) = rLow then i
            else scan (i + 1)
        in
          scan 0
        end

      fun evalGroup (((tdLow, adOpt), ms), (cacheAcc, statsAcc)) =
        let
          val timeIdx = findDimIdxByRole tdLow
          val timeRd = Vector.sub (rDimVec, timeIdx)
          val acctIdxOpt = Option.map findDimIdxByRole adOpt

          (* Check if we have any active filters that yield empty *)
          val (filteredRel, isEmpty, postFilters) = buildFilteredFact (src, rDims)
          val forSqlite = isSqliteSource src
        in
          if isEmpty then (cacheAcc, statsAcc)
          else
            let
              val postFilterRoleSet =
                List.foldl (fn ((rd, _), s) => StringSet.add (s, lowerAscii (#roleName (#du rd))))
                  StringSet.empty postFilters

              (* Include timeDim, optional accountDim, plus any non-Time dim with >1 target or ParentChild *)
              val groupedIndices : int list =
                let
                  fun collect i =
                    if i >= nDims then []
                    else
                      let
                        val rd = Vector.sub (rDimVec, i)
                        val needG =
                          i = timeIdx
                          orelse (case acctIdxOpt of SOME ai => i = ai | NONE => false)
                          orelse #isPcNonPlus rd
                          orelse (not (#isAllOnly rd) andalso List.length (#targets rd) > 1)
                          orelse StringSet.member (postFilterRoleSet, lowerAscii (#roleName (#du rd)))
                      in
                        if needG then i :: collect (i + 1) else collect (i + 1)
                      end
                in
                  collect 0
                end

              val groupByCols =
                List.map (fn i =>
                  let val fk = #factKeyCol (#du (Vector.sub (rDimVec, i)))
                  in anyColForNameKind (fk, schemaColKind (src, fk)) end) groupedIndices

              (* For semi-additive measures, non-Time aggregation is AggSum! *)
              val aggPlans =
                let
                  fun build (i, []) = []
                    | build (i, m :: rest) =
                        buildSingleAggPlan (i, m, CubeSchema.AggSum, src) :: build (i + 1, rest)
                in
                  build (0, ms)
                end

              val hasFallbackScan =
                List.exists (fn MAggFallbackScanRat _ => true | _ => false) aggPlans

              val baseColsNeeded =
                let
                  val fkNames = List.map (fn i => #factKeyCol (#du (Vector.sub (rDimVec, i)))) groupedIndices
                  val scNames =
                    List.mapPartial (fn m => if #sourceCol m = "" then NONE else SOME (#sourceCol m)) ms
                  val seen = ref StringSet.empty
                  val out = ref ([] : string list)
                  val () = List.app (fn nm =>
                    if not (StringSet.member (!seen, nm)) then
                      (seen := StringSet.add (!seen, nm); out := nm :: (!out))
                    else ()) (fkNames @ scNames)
                in
                  List.rev (!out)
                end

              val (matRel, rowCntRdOpt, valReaders) =
                if hasFallbackScan then
                  let
                    val projCols = List.map (fn nm => anyColForNameKind (nm, schemaColKind (src, nm))) baseColsNeeded
                    val projected = if List.null projCols then filteredRel else Rel.projectDroppingKeys projCols filteredRel
                    val mat = Rel.materialize projected
                    val rds = List.map (fn m => mkRawRowReader (mat, m, CubeSchema.AggSum)) ms
                  in
                    (mat, NONE, rds)
                  end
                else
                  let
                    val rowCntCol = RelCol.int "__cube_row_cnt"
                    val rowCntAgg = RelExpr.Agg.count rowCntCol
                    val aggList =
                      rowCntAgg ::
                      List.concat (List.map (fn p =>
                        case p of
                          MAggCountRow _ => []
                        | MAggSingle {agg, ...} => [agg]
                        | MAggAvg {sumAgg, cntAgg, ...} => [sumAgg, cntAgg]
                        | MAggFoldRat {agg, ...} => [agg]
                        | MAggFallbackScanRat _ => []) aggPlans)
                    val queryRel = Rel.groupBy groupByCols aggList filteredRel
                    val mat = Rel.materialize queryRel
                    val cntD = Rel.colData (mat, "__cube_row_cnt")
                    fun cntReader row = Option.getOpt (RelCol.getOpt rowCntCol (cntD, row), 0)
                    val rds =
                      List.map (fn p =>
                        case p of
                          MAggSingle {readRow, ...} => readRow mat
                        | MAggFoldRat {readRow, ...} => readRow mat
                        | _ => (fn _ => RMVEmpty)) aggPlans
                  in
                    (mat, SOME cntReader, rds)
                  end

              val tel = Rel.lastTelemetry matRel
              val sql = if forSqlite then RelSqlite.lastSql matRel else ""
              val st : CellSet.exec_stats =
                if forSqlite then
                  {molapHits = 0, rolapRelBatches = 0, rolapSqliteBatches = 1,
                   sqliteRowsFetched = #rowsFetched tel, calcPasses = 0,
                   cellsEvaluated = 0, cellsNonEmpty = 0,
                   pushedSqls = if sql = "" then [] else [sql]}
                else
                  {molapHits = 0, rolapRelBatches = 1, rolapSqliteBatches = 0,
                   sqliteRowsFetched = 0, calcPasses = 0,
                   cellsEvaluated = 0, cellsNonEmpty = 0, pushedSqls = []}

              val nRows = Rel.nrows matRel
              val msVec = Vector.fromList ms
              val nMs = Vector.length msVec
              val rdVec = Vector.fromList valReaders

              val grpReaders =
                Vector.fromList (List.map (fn i =>
                  let val rd = Vector.sub (rDimVec, i)
                  in (i, rd, makeKeyReader (Rel.colData (matRel, #factKeyCol (#du rd)))) end) groupedIndices)

              val nonTimeIndices =
                let
                  fun go i =
                    if i >= nDims then []
                    else if i = timeIdx then go (i + 1)
                    else i :: go (i + 1)
                in
                  go 0
                end

              (* Accumulate non-Time dim rollups per (nonTimeCoord, timeLeafId).
                 Note: for AggByAccount / ParentChild non-Time dims, store raw member IDs first for PC dims. *)
              val pcNonTimeIndices =
                List.filter (fn i =>
                  #isPcNonPlus (Vector.sub (rDimVec, i))
                  orelse (case acctIdxOpt of SOME ai => i = ai | NONE => false)) nonTimeIndices

              val isGroupedIdx =
                let val s = IntSet.fromList groupedIndices
                in fn i => IntSet.member (s, i) end

              (* Map: (nonTimeCoord) -> (timeLeafId -> val_acc vector) *)
              val ntMapRef : val_acc vector IntMap.map CoordIntMap.map ref = ref CoordIntMap.empty

              fun getOrAddNtTime (ntCoord : int list, tLeaf : int) : val_acc vector =
                let
                  val tMp =
                    case CoordIntMap.find (!ntMapRef, ntCoord) of
                      SOME m => m
                    | NONE => IntMap.empty
                in
                  case IntMap.find (tMp, tLeaf) of
                    SOME av => av
                  | NONE =>
                      let
                        val av = Vector.tabulate (nMs, fn j =>
                          newValAcc (CubeSchema.AggSum, #precision (Vector.sub (msVec, j))))
                        val tMp' = IntMap.insert (tMp, tLeaf, av)
                      in
                        ntMapRef := CoordIntMap.insert (!ntMapRef, ntCoord, tMp');
                        av
                      end
                end

              val pcNonTimeSet = IntSet.fromList pcNonTimeIndices
              val plainNonTimeIndices = List.filter (fn i => not (IntSet.member (pcNonTimeSet, i))) nonTimeIndices

              fun processRow r =
                let
                  val rowOk = case rowCntRdOpt of NONE => true | SOME f => f r > 0
                in
                  if not rowOk then ()
                  else
                    let
                      val slotValsArr = Array.array (nDims, ([] : int list))
                      val () =
                        List.app (fn i =>
                          if not (isGroupedIdx i) then
                            Array.update (slotValsArr, i, #targets (Vector.sub (rDimVec, i)))
                          else ()) nonTimeIndices
                      val timeLeavesRef = ref ([] : int list)
                      val ok = ref true
                      val () =
                        Vector.app (fn (dimIdx, rd, kRd) =>
                          if not (!ok) then ()
                          else
                            case readMemberKeyOpt (kRd, r) of
                              NONE => ok := false
                            | SOME k =>
                                if not (List.null postFilters) andalso not (memberInKeySet (#allowedKeySet rd, k)) then
                                  ok := false
                                else if dimIdx = timeIdx then
                                  let
                                    val lfIds =
                                      List.filter (fn id => #isLeaf (CubeDim.memberById (#hier rd, id)))
                                        (findKeyIds (#keyToMembers rd, k))
                                    val finalLfs =
                                      if not (List.null lfIds) then lfIds
                                      else findKeyIds (#keyToMembers rd, k)
                                  in
                                    if List.null finalLfs then ok := false
                                    else timeLeavesRef := finalLfs
                                  end
                                else if IntSet.member (pcNonTimeSet, dimIdx) then
                                  let val mIds = findKeyIds (#keyToMembers rd, k)
                                  in
                                    if List.null mIds then ok := false
                                    else Array.update (slotValsArr, dimIdx, mIds)
                                  end
                                else
                                  let val ts = resolveRowTargets (rd, SOME k)
                                  in
                                    if List.null ts then ok := false
                                    else Array.update (slotValsArr, dimIdx, ts)
                                  end) grpReaders
                    in
                      if not (!ok) then ()
                      else
                        let
                          val orderedNonTime = plainNonTimeIndices @ pcNonTimeIndices
                          val ntLists = List.map (fn i => Array.sub (slotValsArr, i)) orderedNonTime
                          val ntCoords = cartesianLists ntLists
                          val rowVals = Vector.tabulate (nMs, fn j => Vector.sub (rdVec, j) r)
                        in
                          List.app (fn ntc =>
                            List.app (fn tLf =>
                              let val av = getOrAddNtTime (ntc, tLf)
                              in
                                let
                                  fun stepM j =
                                    if j >= nMs then ()
                                    else (stepValAcc (Vector.sub (av, j), Vector.sub (rowVals, j)); stepM (j + 1))
                                in
                                  stepM 0
                                end
                              end) (!timeLeavesRef)) ntCoords
                        end
                    end
                end

              fun loop r = if r >= nRows then () else (processRow r; loop (r + 1))
              val () = loop 0

              val orderedNonTimeRoles =
                List.map (fn i => #roleName (#du (Vector.sub (rDimVec, i)))) (plainNonTimeIndices @ pcNonTimeIndices)
              val nPlain = List.length plainNonTimeIndices

              fun splitAt (xs : int list, k : int) : int list * int list =
                let
                  fun go (0, zs, acc) = (List.rev acc, zs)
                    | go (_, [], acc) = (List.rev acc, [])
                    | go (n, z :: zs, acc) = go (n - 1, zs, z :: acc)
                in
                  go (k, xs, [])
                end

              fun evalMeasure (j : int, cAcc : cell_cache) : cell_cache =
                let
                  val m = Vector.sub (msVec, j)
                  val mName = #name m
                  val prec = #precision m
                  val aggKind = #aggKind m

                  (* Convert raw timeLeafMap for each ntCoord *)
                  val leafCellMap : CubeVal.cell_val IntMap.map CoordIntMap.map =
                    CoordIntMap.foldli (fn (ntc, tMp, acc) =>
                      let
                        val cMp =
                          IntMap.foldli (fn (tLf, av, m2) =>
                            let val v = finishValAcc (Vector.sub (av, j))
                            in if CubeVal.isEmpty v then m2 else IntMap.insert (m2, tLf, v) end)
                            IntMap.empty tMp
                      in
                        if IntMap.isEmpty cMp then acc
                        else CoordIntMap.insert (acc, ntc, cMp)
                      end) CoordIntMap.empty (!ntMapRef)

                  (* Collapse any non-account ParentChild dims per time leaf first if present *)
                  val acctPosInPc : int option =
                    case acctIdxOpt of
                      NONE => NONE
                    | SOME ai =>
                        let
                          fun findP (_, []) = NONE
                            | findP (p, x :: xs) = if x = ai then SOME p else findP (p + 1, xs)
                        in
                          findP (0, pcNonTimeIndices)
                        end

                  (* For each tId in timeTargets, evaluate either directly or per account member *)
                  fun evalTimeForCoordMap (effAgg : CubeSchema.agg_kind, tId : CubeDim.member_id,
                                           mp : CubeVal.cell_val IntMap.map CoordIntMap.map)
                      : CubeVal.cell_val CoordIntMap.map =
                    CoordIntMap.foldli (fn (ntc, tLeafMp, acc) =>
                      let
                        val v = evalSemiAdditiveTime (#hier timeRd, effAgg, prec, #isAllowed timeRd, tLeafMp, tId)
                      in
                        if CubeVal.isEmpty v then acc else CoordIntMap.insert (acc, ntc, v)
                      end) CoordIntMap.empty mp

                  fun collapseNonAcctPcDims (skipPosOpt : int option, curMap : CubeVal.cell_val CoordIntMap.map)
                      : CubeVal.cell_val CoordIntMap.map =
                    let
                      fun step (pos, [], mp) = mp
                        | step (pos, pcIdx :: rest, mp) =
                            if SOME pos = skipPosOpt then step (pos + 1, rest, mp)
                            else
                              let
                                val rd = Vector.sub (rDimVec, pcIdx)
                                val splitIdx = nPlain + pos
                                val grpRef : CubeVal.cell_val IntMap.map CoordIntMap.map ref = ref CoordIntMap.empty
                                val () =
                                  CoordIntMap.appi (fn (ntc, v) =>
                                    let val (pfx, rRest) = splitAt (ntc, splitIdx)
                                    in
                                      case rRest of
                                        [] => ()
                                      | pcId :: sfx =>
                                          let
                                            val ok = pfx @ sfx
                                            val prev = Option.getOpt (CoordIntMap.find (!grpRef, ok), IntMap.empty)
                                          in
                                            grpRef := CoordIntMap.insert (!grpRef, ok, IntMap.insert (prev, pcId, v))
                                          end
                                    end) mp
                                val pcCompiled = compilePcHier (#hier rd, #isAllowed rd)
                                val nextMp =
                                  CoordIntMap.foldli (fn (ok, directMp, outMp) =>
                                    let val ev = evalPcHierarchyCompiled (pcCompiled, directMp, #targets rd)
                                    in
                                      IntMap.foldli (fn (id, tv, m2) =>
                                        let val (pfx, sfx) = splitAt (ok, splitIdx)
                                        in CoordIntMap.insert (m2, pfx @ (id :: sfx), tv) end) outMp ev
                                    end) CoordIntMap.empty (!grpRef)
                              in
                                step (pos + 1, rest, nextMp)
                              end
                    in
                      step (0, pcNonTimeIndices, curMap)
                    end

                  fun evalForTimeId (tId : CubeDim.member_id, mpAcc : cell_cache) : cell_cache =
                    case (aggKind, acctPosInPc, acctIdxOpt) of
                      (CubeSchema.AggByAccount acctFn, SOME aPos, SOME aIdx) =>
                        let
                          val acctRd = Vector.sub (rDimVec, aIdx)
                          val acctH = #hier acctRd
                          val splitIdx = nPlain + aPos
                          (* Group leafCellMap by (other non-Time dims) -> (acctId -> timeLeafMap) *)
                          val byOtherRef : CubeVal.cell_val IntMap.map IntMap.map CoordIntMap.map ref =
                            ref CoordIntMap.empty
                          val () =
                            CoordIntMap.appi (fn (ntc, tLeafMp) =>
                              let val (pfx, rRest) = splitAt (ntc, splitIdx)
                              in
                                case rRest of
                                  [] => ()
                                | aId :: sfx =>
                                    let
                                      val ok = pfx @ sfx
                                      val prevA = Option.getOpt (CoordIntMap.find (!byOtherRef, ok), IntMap.empty)
                                      val prevT = Option.getOpt (IntMap.find (prevA, aId), IntMap.empty)
                                      val mergedT =
                                        IntMap.unionWith (fn (v1, v2) => CubeVal.add (v1, v2)) (prevT, tLeafMp)
                                    in
                                      byOtherRef :=
                                        CoordIntMap.insert (!byOtherRef, ok, IntMap.insert (prevA, aId, mergedT))
                                    end
                              end) leafCellMap

                          fun hasDescendantAcctOverride (rootId : CubeDim.member_id, parentAt : CubeSchema.account_type) : bool =
                            let
                              val desc = CubeDim.descendants (acctH, rootId, NONE)
                              val len = Vector.length desc
                              fun scan i =
                                if i >= len then false
                                else
                                  let val did = Vector.sub (desc, i)
                                  in
                                    case memberAccountType (CubeDim.memberById (acctH, did)) of
                                      SOME dat => if dat <> parentAt then true else scan (i + 1)
                                    | NONE => scan (i + 1)
                                  end
                            in
                              scan 0
                            end

                          fun evalAcctNode (acctLeafTimes : CubeVal.cell_val IntMap.map IntMap.map,
                                            inheritedAt : CubeSchema.account_type option,
                                            aId : CubeDim.member_id) : CubeVal.cell_val =
                            if not (#isAllowed acctRd aId) then CubeVal.Empty
                            else
                              let
                                val mi = CubeDim.memberById (acctH, aId)
                                val myAtOpt = memberAccountType mi
                                val effAtOpt =
                                  case myAtOpt of
                                    SOME _ => myAtOpt
                                  | NONE => inheritedAt
                                val effAt = Option.getOpt (effAtOpt, CubeSchema.AcctFlow)
                              in
                                if #isLeaf mi then
                                  let val tm = Option.getOpt (IntMap.find (acctLeafTimes, aId), IntMap.empty)
                                  in
                                    if IntMap.isEmpty tm then CubeVal.Empty
                                    else evalSemiAdditiveTime (#hier timeRd, acctFn effAt,
                                                               prec, #isAllowed timeRd, tm, tId)
                                  end
                                else
                                  let
                                    val useDirectSubtree =
                                      case myAtOpt of
                                        SOME at => not (hasDescendantAcctOverride (aId, at))
                                      | NONE => false
                                  in
                                    if useDirectSubtree then
                                      let
                                        val effAgg = acctFn effAt
                                        (* Collect time leaves across aId's subtree, rolling up PC unary ops per time leaf *)
                                        val desc = CubeDim.descendants (acctH, aId, NONE)
                                        val subIds = aId :: Vector.foldr op:: [] desc
                                        val byTimeRef : CubeVal.cell_val IntMap.map IntMap.map ref = ref IntMap.empty
                                        val () =
                                          List.app (fn id =>
                                            if not (#isAllowed acctRd id) then ()
                                            else
                                              case IntMap.find (acctLeafTimes, id) of
                                                NONE => ()
                                              | SOME tm =>
                                                  IntMap.appi (fn (tLf, v) =>
                                                    let
                                                      val prev = Option.getOpt (IntMap.find (!byTimeRef, tLf), IntMap.empty)
                                                    in
                                                      byTimeRef := IntMap.insert (!byTimeRef, tLf, IntMap.insert (prev, id, v))
                                                    end) tm) subIds
                                        val rolledTimes =
                                          IntMap.foldli (fn (tLf, directMp, tmAcc) =>
                                            let
                                              val resMp = evalPcHierarchy (acctH, directMp, #isAllowed acctRd, [aId])
                                            in
                                              case IntMap.find (resMp, aId) of
                                                NONE => tmAcc
                                              | SOME v => IntMap.insert (tmAcc, tLf, v)
                                            end) IntMap.empty (!byTimeRef)
                                      in
                                        if IntMap.isEmpty rolledTimes then CubeVal.Empty
                                        else evalSemiAdditiveTime (#hier timeRd, effAgg, prec, #isAllowed timeRd, rolledTimes, tId)
                                      end
                                    else
                                      let
                                        val direct =
                                          case IntMap.find (acctLeafTimes, aId) of
                                            NONE => CubeVal.Empty
                                          | SOME tm =>
                                              evalSemiAdditiveTime (#hier timeRd, acctFn effAt,
                                                                    prec, #isAllowed timeRd, tm, tId)
                                        val ch = CubeDim.children (acctH, aId)
                                        val nCh = Vector.length ch
                                        fun foldCh (i, acc) =
                                          if i >= nCh then acc
                                          else
                                            let val cid = Vector.sub (ch, i)
                                            in
                                              if not (#isAllowed acctRd cid) then foldCh (i + 1, acc)
                                              else
                                                let
                                                  val cv = evalAcctNode (acctLeafTimes, effAtOpt, cid)
                                                  val opU = #unaryOp (CubeDim.memberById (acctH, cid))
                                                  val acc' =
                                                    case opU of
                                                      CubeDim.OpIgnore => acc
                                                    | CubeDim.OpPlus => CubeVal.add (acc, cv)
                                                    | CubeDim.OpMinus => CubeVal.sub (acc, cv)
                                                    | CubeDim.OpWeight q =>
                                                        if CubeVal.isEmpty cv then acc
                                                        else CubeVal.add (acc, CubeVal.mul (CubeVal.VRational q, cv))
                                                    | CubeDim.OpMul =>
                                                        if CubeVal.isEmpty cv then acc
                                                        else CubeVal.mul (acc, cv)
                                                    | CubeDim.OpDiv =>
                                                        if CubeVal.isEmpty cv then acc
                                                        else CubeVal.divide (acc, cv)
                                                in
                                                  foldCh (i + 1, acc')
                                                end
                                            end
                                      in
                                        foldCh (0, direct)
                                      end
                                  end
                              end

                          val slicedMap =
                            CoordIntMap.foldli (fn (ok, acctLeafTimes, outMp) =>
                              List.foldl (fn (aTarget, mp2) =>
                                let val v = evalAcctNode (acctLeafTimes, NONE, aTarget)
                                in
                                  if CubeVal.isEmpty v then mp2
                                  else
                                    let val (pfx, sfx) = splitAt (ok, splitIdx)
                                    in CoordIntMap.insert (mp2, pfx @ (aTarget :: sfx), v) end
                                end) outMp (#targets acctRd)) CoordIntMap.empty (!byOtherRef)

                          val finalNonTimeMap = collapseNonAcctPcDims (acctPosInPc, slicedMap)
                        in
                          CoordIntMap.foldli (fn (ntc, v, cMp) =>
                            let
                              val dimPairs =
                                (#roleName (#du timeRd), tId) :: ListPair.zip (orderedNonTimeRoles, ntc)
                            in
                              insertCell (cMp, mName, dimPairs, v)
                            end) mpAcc finalNonTimeMap
                        end
                    | _ =>
                        let
                          (* Collapse non-Time PC dims per time leaf first if any *)
                          val resolvedTimeLeafMap =
                            if List.null pcNonTimeIndices then leafCellMap
                            else
                              (* Group by timeLeaf -> (ntc -> cell_val), collapse PC, re-index *)
                              let
                                val byTimeRef : CubeVal.cell_val CoordIntMap.map IntMap.map ref = ref IntMap.empty
                                val () =
                                  CoordIntMap.appi (fn (ntc, tLeafMp) =>
                                    IntMap.appi (fn (tLf, v) =>
                                      let
                                        val prev = Option.getOpt (IntMap.find (!byTimeRef, tLf), CoordIntMap.empty)
                                      in
                                        byTimeRef := IntMap.insert (!byTimeRef, tLf, CoordIntMap.insert (prev, ntc, v))
                                      end) tLeafMp) leafCellMap
                                val outRef : CubeVal.cell_val IntMap.map CoordIntMap.map ref = ref CoordIntMap.empty
                                val () =
                                  IntMap.appi (fn (tLf, ntFlatMp) =>
                                    let val collapsed = collapseNonAcctPcDims (NONE, ntFlatMp)
                                    in
                                      CoordIntMap.appi (fn (ntc, v) =>
                                        let val prev = Option.getOpt (CoordIntMap.find (!outRef, ntc), IntMap.empty)
                                        in outRef := CoordIntMap.insert (!outRef, ntc, IntMap.insert (prev, tLf, v)) end)
                                        collapsed
                                    end) (!byTimeRef)
                              in
                                !outRef
                              end
                          val evaluatedNtMap = evalTimeForCoordMap (aggKind, tId, resolvedTimeLeafMap)
                        in
                          CoordIntMap.foldli (fn (ntc, v, cMp) =>
                            let
                              val dimPairs =
                                (#roleName (#du timeRd), tId) :: ListPair.zip (orderedNonTimeRoles, ntc)
                            in
                              insertCell (cMp, mName, dimPairs, v)
                            end) mpAcc evaluatedNtMap
                        end

                  fun loopTimes ([], cMp) = cMp
                    | loopTimes (tId :: rest, cMp) = loopTimes (rest, evalForTimeId (tId, cMp))
                in
                  loopTimes (#targets timeRd, cAcc)
                end

              fun loopMs (j, cAcc) =
                if j >= nMs then cAcc
                else loopMs (j + 1, evalMeasure (j, cAcc))
            in
              (loopMs (0, cacheAcc), addStats (statsAcc, st))
            end
        end
    in
      List.foldl evalGroup (emptyCache, emptyStats) groups
    end

  (* ---- MOLAP / HOLAP Cuboid Routing & Evaluation ---- *)

  fun repAtDepth (h : CubeDim.hierarchy, targetDepth : int, mid : CubeDim.member_id)
      : CubeDim.member_id option =
    let
      val ancs = CubeDim.ancestors (h, mid)
      fun findExact [] = NONE
        | findExact (a :: rest) =
            if #levelDepth (CubeDim.memberById (h, a)) = targetDepth then SOME a
            else findExact rest
    in
      case findExact ancs of
        SOME a => SOME a
      | NONE =>
          if CubeDim.hierKind h = CubeDim.Ragged then
            let
              fun findDeepestLe [] = NONE
                | findDeepestLe (a :: rest) =
                    if #levelDepth (CubeDim.memberById (h, a)) <= targetDepth then SOME a
                    else findDeepestLe rest
            in
              findDeepestLe ancs
            end
          else NONE
    end

  fun cuboidRollupCoords (cuboidId : CubeStore.cuboid_id, rDims : resolved_dim list,
                          coordIds : int list) : (int * int list) list * bool =
    let
      val cId = CubeMolap.normalizeId cuboidId
      val rDimMap =
        List.foldl (fn ((rd : resolved_dim, tId), mp) =>
          StringMap.insert (mp, lowerAscii (#roleName (#du rd)), (rd, tId)))
          StringMap.empty (ListPair.zip (rDims, coordIds))

      fun buildTarget ((idx, (dName, cDepth)), (acc, emptyFlag)) =
        if emptyFlag then (acc, true)
        else
          case StringMap.find (rDimMap, lowerAscii dName) of
            NONE => (acc, false)
          | SOME (rd, tId) =>
              let val mi = CubeDim.memberById (#hier rd, tId)
              in
                if #isAll mi then (acc, false)
                else if #levelDepth mi = cDepth then ((idx, [tId]) :: acc, false)
                else if #levelDepth mi < cDepth then
                  let
                    val ids =
                      if CubeDim.hierKind (#hier rd) = CubeDim.Ragged then
                        let
                          val lvs = CubeDim.leaves (#hier rd, tId)
                          val seen = ref IntSet.empty
                          val out = ref ([] : int list)
                          val () =
                            Vector.app (fn (lf, _) =>
                              case repAtDepth (#hier rd, cDepth, lf) of
                                NONE => ()
                              | SOME rid =>
                                  if not (IntSet.member (!seen, rid)) then
                                    (seen := IntSet.add (!seen, rid); out := rid :: (!out))
                                  else ()) lvs
                        in
                          List.rev (!out)
                        end
                      else
                        let val desc = CubeDim.descendants (#hier rd, tId, SOME cDepth)
                        in
                          if Vector.length desc > 0 then Vector.foldr op:: [] desc
                          else if #isLeaf mi then [tId]
                          else []
                        end
                  in
                    if List.null ids then (acc, true)
                    else ((idx, ids) :: acc, false)
                  end
                else
                  (* tId deeper than cuboid level: cannot happen if covers() held *)
                  (acc, true)
              end

      fun loop (_, [], acc, emptyFlag) = (List.rev acc, emptyFlag)
        | loop (i, p :: ps, acc, emptyFlag) =
            let val (acc', ef') = buildTarget ((i, p), (acc, emptyFlag))
            in loop (i + 1, ps, acc', ef') end
    in
      loop (0, cId, [], false)
    end

  fun buildCuboidReqId (rDims : resolved_dim list, baseReqId : CubeStore.cuboid_id) : CubeStore.cuboid_id =
    let
      val baseMap =
        List.foldl (fn ((r, d), mp) => StringMap.insert (mp, lowerAscii r, d)) StringMap.empty baseReqId
      val pairs =
        List.mapPartial (fn (rd : resolved_dim) =>
          let
            val rName = #roleName (#du rd)
            val rLow = lowerAscii rName
            val h = #hier rd
            val maxTargetDepth =
              if #isAllOnly rd then ~1
              else
                List.foldl (fn (tId, mx) =>
                  if tId < 0 orelse tId >= CubeDim.memberCount h then mx
                  else Int.max (mx, #levelDepth (CubeDim.memberById (h, tId)))) ~1 (#targets rd)
            val baseD = Option.getOpt (StringMap.find (baseMap, rLow), ~1)
            val effD = Int.max (maxTargetDepth, baseD)
          in
            if effD <= 0 andalso Option.isSome (CubeDim.allMember h) andalso #isAllOnly rd andalso baseD < 0 then
              NONE
            else if effD < 0 then
              NONE
            else
              SOME (rName, effD)
          end) rDims
    in
      CubeMolap.normalizeId pairs
    end

  fun isExactCuboidMatch (cuboidId : CubeStore.cuboid_id, reqId : CubeStore.cuboid_id,
                          rDims : resolved_dim list, coordIds : int list) : (int list) option =
    if CubeMolap.compareId (cuboidId, reqId) <> EQUAL then NONE
    else
      let
        val coordMap =
          List.foldl (fn ((rd : resolved_dim, tId), mp) =>
            StringMap.insert (mp, lowerAscii (#roleName (#du rd)), (rd, tId)))
            StringMap.empty (ListPair.zip (rDims, coordIds))
        fun collect ([], acc) = SOME (List.rev acc)
          | collect ((dName, cDepth) :: rest, acc) =
              case StringMap.find (coordMap, lowerAscii dName) of
                NONE => NONE
              | SOME (rd, tId) =>
                  if #levelDepth (CubeDim.memberById (#hier rd, tId)) = cDepth then
                    collect (rest, tId :: acc)
                  else NONE
      in
        collect (cuboidId, [])
      end

  fun evalCuboidMeasures (c : CubeStore.cuboid,
                          cuboidId : CubeStore.cuboid_id,
                          reqId : CubeStore.cuboid_id,
                          rDims : resolved_dim list,
                          measures : CubeSchema.measure_def list) : cell_cache * CellSet.exec_stats =
    let
      val normCuboidId = CubeMolap.normalizeId cuboidId
      val roleNames = List.map (fn rd => #roleName (#du rd)) rDims
      val targetLists = List.map #targets rDims
      val allCoords = cartesianLists targetLists
      val measNames = List.map #name measures

      val cacheOut =
        List.foldl (fn (coordIds, mpAcc) =>
          let
            val dimPairs = ListPair.zip (roleNames, coordIds)
            val exactCoordsOpt = isExactCuboidMatch (normCuboidId, reqId, rDims, coordIds)
          in
            case exactCoordsOpt of
              SOME probeCoords =>
                List.foldl (fn (mName, mp2) =>
                  let val v = CubeStore.probe (c, probeCoords, mName)
                  in insertCell (mp2, mName, dimPairs, v) end) mpAcc measNames
            | NONE =>
                let val (targetCoords, isEmpty) = cuboidRollupCoords (normCuboidId, rDims, coordIds)
                in
                  if isEmpty then mpAcc
                  else
                    List.foldl (fn (mName, mp2) =>
                      let val v = CubeStore.rollupFrom (c, targetCoords, mName)
                      in insertCell (mp2, mName, dimPairs, v) end) mpAcc measNames
                end
          end) emptyCache allCoords

      val st : CellSet.exec_stats = {
        molapHits = 1,
        rolapRelBatches = 0,
        rolapSqliteBatches = 0,
        sqliteRowsFetched = 0,
        calcPasses = 0,
        cellsEvaluated = 0,
        cellsNonEmpty = 0,
        pushedSqls = []
      }
    in
      (cacheOut, st)
    end

  (* Pure cuboid selection without mutating `hits`, used by `planSubcube`. *)
  fun findBestCoveringPure (store : CubeStore.store, mgName : string, reqId : CubeStore.cuboid_id)
      : CubeStore.cuboid_stats option =
    let
      val normReq = CubeMolap.normalizeId reqId
      val mgLow = lowerAscii mgName
      fun better (s1 : CubeStore.cuboid_stats, s2 : CubeStore.cuboid_stats) =
        case Int.compare (#rowCount s1, #rowCount s2) of
          LESS => true
        | GREATER => false
        | EQUAL =>
            (case Int.compare (#memoryBytes s1, #memoryBytes s2) of
               LESS => true
             | GREATER => false
             | EQUAL =>
                 (case Int.compare (List.length (#id s1), List.length (#id s2)) of
                    LESS => true
                  | GREATER => false
                  | EQUAL => CubeMolap.compareId (#id s1, #id s2) = LESS))
      fun step (st : CubeStore.cuboid_stats, bestOpt) =
        if lowerAscii (#measureGroup st) <> mgLow then bestOpt
        else if not (CubeStore.covers (#id st, normReq)) then bestOpt
        else
          case bestOpt of
            NONE => SOME st
          | SOME b => if better (st, b) then SOME st else bestOpt
    in
      List.foldl step NONE (CubeStore.listStats store)
    end

  (* ---- Public Planning & Execution Entry Points ---- *)

  fun resolveReqMeasures (mg : CubeSchema.measure_group, measNames : string list)
      : CubeSchema.measure_def list =
    let
      val measMap =
        List.foldl (fn (m : CubeSchema.measure_def, mp) =>
          StringMap.insert (mp, lowerAscii (#name m), m)) StringMap.empty (#measures mg)
    in
      List.map (fn nm =>
        case StringMap.find (measMap, lowerAscii nm) of
          SOME m => m
        | NONE =>
            raise RolapError ("Measure '" ^ nm ^ "' not found in measure group '" ^ #name mg ^ "'"))
        measNames
    end

  fun canUseCuboidGeneral (rDims : resolved_dim list) : bool =
    not (List.exists (fn rd =>
      #isPcNonPlus rd
      orelse #hasExtraFilter rd
      orelse CubeDim.hierKind (#hier rd) = CubeDim.Ragged
      orelse #hasVisRestriction rd
      orelse lowerAscii (CubeDim.hierName (#hier rd))
             <> lowerAscii (CubeDim.hierName (CubeDim.defaultHierarchy (#dim rd)))) rDims)

  fun isAvg (CubeSchema.AggAvg) = true
    | isAvg _ = false

  fun isDistinctCount (CubeSchema.AggDistinctCount) = true
    | isDistinctCount _ = false

  fun isAdditiveOrAvg (k : CubeSchema.agg_kind) : bool =
    CubeSchema.isAdditive k orelse isAvg k

  fun planSubcube {
    mg : CubeSchema.measure_group,
    dims : CubeDim.dimension list,
    fact : fact_source,
    mode : CubeStore.storage_mode,
    store : CubeStore.store,
    roleOpt : CubeSecurity.role option,
    hierOverrides : (string * string) list,
    req : subcube_req
  } : plan_info =
    let
      val rDims = List.map (resolveDimContext (roleOpt, hierOverrides, [], req, dims)) (#dimUsages mg)
      val reqMeasures = resolveReqMeasures (mg, #measures req)
      val reqCuboidId = buildCuboidReqId (rDims, #cuboidId req)

      val semiList =
        List.mapPartial (fn (m : CubeSchema.measure_def) =>
          if CubeSchema.isSemiAdditive (#aggKind m) then
            SOME (#name m, #aggKind m, Option.getOpt (#timeDim m, ""))
          else NONE) reqMeasures

      val pcList =
        List.mapPartial (fn (rd : resolved_dim) =>
          if #isPcNonPlus rd then SOME (#roleName (#du rd), CubeDim.hierName (#hier rd))
          else NONE) rDims

      val hasEmptyTarget = List.exists (fn rd => List.null (#targets rd)) rDims

      val cuboidEligible =
        mode <> CubeStore.ModeRolap
        andalso canUseCuboidGeneral rDims
        andalso not (List.null reqMeasures)
        andalso List.all (fn (m : CubeSchema.measure_def) => isAdditiveOrAvg (#aggKind m)) reqMeasures

      val molapMatchOpt =
        if not cuboidEligible then NONE
        else findBestCoveringPure (store, #name mg, reqCuboidId)

      fun findExactStatsPure () : CubeStore.cuboid_stats option =
        let
          val mgLow = lowerAscii (#name mg)
        in
          List.find (fn (st : CubeStore.cuboid_stats) =>
            lowerAscii (#measureGroup st) = mgLow
            andalso CubeMolap.compareId (#id st, reqCuboidId) = EQUAL) (CubeStore.listStats store)
        end

      val exactDistinctMatchOpt =
        if mode <> CubeStore.ModeRolap
           andalso canUseCuboidGeneral rDims
           andalso List.all (fn (m : CubeSchema.measure_def) => isDistinctCount (#aggKind m)) reqMeasures
        then
          case findExactStatsPure () of
            NONE => NONE
          | SOME st =>
              let
                val exactAll =
                  List.all (fn (dName, dDepth) =>
                    case List.find (fn rd => lowerAscii (#roleName (#du rd)) = lowerAscii dName) rDims of
                      NONE => false
                    | SOME rd =>
                        List.all (fn tId =>
                          #levelDepth (CubeDim.memberById (#hier rd, tId)) = dDepth) (#targets rd)) reqCuboidId
              in
                if exactAll then SOME st else NONE
              end
        else NONE

      fun buildRolapPlan () : subcube_route * real =
        let
          val (filteredRel, isEmpty, _) = buildFilteredFact (fact, rDims)
          val groupedDims =
            List.filter (fn (rd : resolved_dim) =>
              #isPcNonPlus rd orelse (not (#isAllOnly rd) andalso List.length (#targets rd) > 1)) rDims
          val groupByCols =
            List.map (fn rd =>
              let val fk = #factKeyCol (#du rd)
              in anyColForNameKind (fk, schemaColKind (fact, fk)) end) groupedDims
          val previewRel =
            if isEmpty then filteredRel
            else
              let
                val sampleAggs =
                  case reqMeasures of
                    [] => [RelExpr.Agg.count (RelCol.int "__cnt")]
                  | _ => [RelExpr.Agg.count (RelCol.int "__cnt")]
              in
                if List.null groupByCols then Rel.aggAll sampleAggs filteredRel
                else Rel.groupBy groupByCols sampleAggs filteredRel
              end
          val desc = Rel.explain previewRel
        in
          case fact of
            FactRel r =>
              let val cost = if isEmpty then 1.0 else Real.fromInt (Int.max (1, Rel.nrows r))
              in
                (RouteRolapRel {
                   measureGroup = #name mg,
                   cuboidId = reqCuboidId,
                   relPlanDesc = desc
                 }, cost)
              end
          | FactSqlite _ =>
              let
                val sqlPreview = if isEmpty then "/* empty filter short-circuit */" else extractSqlFromExplain desc
                val cost = if isEmpty then 1.0 else 50.0 + Real.fromInt (List.length groupByCols * 10)
              in
                (RouteRolapSqlite {
                   measureGroup = #name mg,
                   cuboidId = reqCuboidId,
                   sqlPreview = sqlPreview
                 }, cost)
              end
        end

      val (route, baseCost) =
        if hasEmptyTarget then
          buildRolapPlan ()
        else
          case molapMatchOpt of
            SOME st =>
              (RouteMolap {
                 measureGroup = #name mg,
                 cuboidId = #id st,
                 layout = #layout st,
                 exact = CubeMolap.compareId (#id st, reqCuboidId) = EQUAL
               },
               Real.fromInt (Int.max (1, #rowCount st)) * 0.1)
          | NONE =>
              (case exactDistinctMatchOpt of
                 SOME st =>
                   (RouteMolap {
                      measureGroup = #name mg,
                      cuboidId = #id st,
                      layout = #layout st,
                      exact = true
                    },
                    Real.fromInt (Int.max (1, #rowCount st)) * 0.1)
               | NONE => buildRolapPlan ())
    in
      {
        route = route,
        semiAdditive = semiList,
        parentChild = pcList,
        estimatedCost = baseCost
      }
    end

  fun evalSubcubeBatch {
    mg : CubeSchema.measure_group,
    dims : CubeDim.dimension list,
    fact : fact_source,
    mode : CubeStore.storage_mode,
    store : CubeStore.store,
    roleOpt : CubeSecurity.role option,
    hierOverrides : (string * string) list,
    extraDimFilters : (string * string * CubeDim.member_id list) list,
    req : subcube_req
  } : {cache : cell_cache, stats : CellSet.exec_stats} =
    let
      val reqMeasures = resolveReqMeasures (mg, #measures req)
    in
      if List.null reqMeasures then
        {cache = emptyCache, stats = emptyStats}
      else
        let
          val rDims = List.map (resolveDimContext (roleOpt, hierOverrides, extraDimFilters, req, dims)) (#dimUsages mg)
          val anyEmptyTarget = List.exists (fn rd => List.null (#targets rd)) rDims
        in
          if anyEmptyTarget then
            {cache = emptyCache, stats = emptyStats}
          else
            let
              val reqCuboidId = buildCuboidReqId (rDims, #cuboidId req)
              val canCuboid = mode <> CubeStore.ModeRolap andalso canUseCuboidGeneral rDims

              val addAvgMeasures =
                List.filter (fn (m : CubeSchema.measure_def) => isAdditiveOrAvg (#aggKind m)) reqMeasures
              val distinctMeasures =
                List.filter (fn (m : CubeSchema.measure_def) => isDistinctCount (#aggKind m)) reqMeasures
              val semiMeasures =
                List.filter (fn (m : CubeSchema.measure_def) => CubeSchema.isSemiAdditive (#aggKind m)) reqMeasures

              (* 1. Additive / Avg: try MOLAP/HOLAP cuboid first *)
              val (cAdd, stAdd) =
                if List.null addAvgMeasures then (emptyCache, emptyStats)
                else
                  case (if canCuboid then findBestCoveringPure (store, #name mg, reqCuboidId) else NONE) of
                    NONE => evalAdditiveRolap (mg, fact, rDims, addAvgMeasures)
                  | SOME bestSt =>
                      (case CubeStore.findBestCovering (store, #name mg, reqCuboidId) of
                         SOME cuboid => evalCuboidMeasures (cuboid, #id bestSt, reqCuboidId, rDims, addAvgMeasures)
                       | NONE => evalAdditiveRolap (mg, fact, rDims, addAvgMeasures))

              (* 2. DistinctCount: try exact cuboid first, else ROLAP *)
              val (cDist, stDist) =
                if List.null distinctMeasures then (emptyCache, emptyStats)
                else
                  let
                    val exactOpt =
                      if not canCuboid then NONE
                      else
                        case CubeStore.findExact (store, #name mg, reqCuboidId) of
                          NONE => NONE
                        | SOME c =>
                            let
                              val exactAll =
                                List.all (fn (dName, dDepth) =>
                                  case List.find (fn rd => lowerAscii (#roleName (#du rd)) = lowerAscii dName) rDims of
                                    NONE => false
                                  | SOME rd =>
                                      List.all (fn tId =>
                                        #levelDepth (CubeDim.memberById (#hier rd, tId)) = dDepth) (#targets rd)) reqCuboidId
                            in
                              if exactAll then SOME c else NONE
                            end
                  in
                    case exactOpt of
                      SOME cuboid => evalCuboidMeasures (cuboid, reqCuboidId, reqCuboidId, rDims, distinctMeasures)
                    | NONE => evalDistinctRolap (fact, rDims, distinctMeasures)
                  end

              (* 3. Semi-additive over Time: ROLAP *)
              val (cSemi, stSemi) =
                if List.null semiMeasures then (emptyCache, emptyStats)
                else evalSemiAdditiveRolap (fact, rDims, semiMeasures)
            in
              {
                cache = mergeCaches (cAdd, mergeCaches (cDist, cSemi)),
                stats = addStats (stAdd, addStats (stDist, stSemi))
              }
            end
        end
    end

  fun evalSubcubeBatches {
    schema : CubeSchema.cube_def,
    dims : CubeDim.dimension list,
    facts : (string * fact_source) list,
    mode : CubeStore.storage_mode,
    store : CubeStore.store,
    roleOpt : CubeSecurity.role option,
    hierOverrides : (string * string) list,
    extraDimFilters : (string * string * CubeDim.member_id list) list,
    reqs : subcube_req list
  } : {cache : cell_cache, stats : CellSet.exec_stats} =
    let
      val mgMap =
        List.foldl (fn (mg : CubeSchema.measure_group, mp) =>
          StringMap.insert (mp, lowerAscii (#name mg), mg)) StringMap.empty (#measureGroups schema)
      val factMap =
        List.foldl (fn ((mgName, fs), mp) =>
          StringMap.insert (mp, lowerAscii mgName, fs)) StringMap.empty facts

      fun runOne (req : subcube_req, (cAcc, stAcc)) =
        let
          val mgLow = lowerAscii (#measureGroup req)
          val mg =
            case StringMap.find (mgMap, mgLow) of
              SOME g => g
            | NONE => raise RolapError ("Measure group '" ^ #measureGroup req ^ "' not found in cube")
          val fact =
            case StringMap.find (factMap, mgLow) of
              SOME f => f
            | NONE => raise RolapError ("Fact source missing for measure group '" ^ #measureGroup req ^ "'")
          val {cache, stats} =
            evalSubcubeBatch {
              mg = mg,
              dims = dims,
              fact = fact,
              mode = mode,
              store = store,
              roleOpt = roleOpt,
              hierOverrides = hierOverrides,
              extraDimFilters = extraDimFilters,
              req = req
            }
        in
          (mergeCaches (cAcc, cache), addStats (stAcc, stats))
        end
      val (cOut, stOut) = List.foldl runOne (emptyCache, emptyStats) reqs
    in
      {cache = cOut, stats = stOut}
    end

  (* ---- Helpers for M8: Cuboid Source Materialization & Drillthrough ---- *)

  fun buildCuboidSourceRel {
    mg : CubeSchema.measure_group,
    dims : CubeDim.dimension list,
    fact : fact_source,
    id : CubeStore.cuboid_id
  } : (string * int RelCol.col) list * Rel.t =
    let
      val normId = CubeMolap.normalizeId id
      val baseRel =
        Rel.materialize
          (case fact of
             FactRel r => r
           | FactSqlite {db, table, cols} => RelSqlite.fromTable (db, table, cols))
      val nRows = Rel.nrows baseRel

      fun buildKeyToSurrAtDepth (h : CubeDim.hierarchy, targetDepth : int)
          : CubeDim.member_id MemberKeyMap.map =
        let
          val nM = CubeDim.memberCount h
          val includeAll = CubeDim.hierKind h = CubeDim.ParentChild
          fun scan (i, mp) =
            if i >= nM then mp
            else
              let val mi = CubeDim.memberById (h, i)
              in
                if #isAll mi then scan (i + 1, mp)
                else if not includeAll andalso not (#isLeaf mi) then scan (i + 1, mp)
                else
                  case repAtDepth (h, targetDepth, i) of
                    NONE => scan (i + 1, mp)
                  | SOME ancId => scan (i + 1, MemberKeyMap.insert (mp, #key mi, ancId))
              end
        in
          scan (0, MemberKeyMap.empty)
        end

      fun lookupSurr (mp : CubeDim.member_id MemberKeyMap.map, k : CubeDim.member_key) : CubeDim.member_id option =
        case MemberKeyMap.find (mp, k) of
          SOME id => SOME id
        | NONE =>
            (case k of
               CubeDim.KInt n => MemberKeyMap.find (mp, CubeDim.KInt64 (Int64.fromInt n))
             | CubeDim.KInt64 n64 =>
                 (MemberKeyMap.find (mp, CubeDim.KInt (Int64.toInt n64))
                  handle General.Overflow => NONE)
             | CubeDim.KString s =>
                 (MemberKeyMap.find (mp, CubeDim.KDate (CalendarFormat.fromIsoDate s))
                  handle CivilDate.CalendarError _ => NONE)
             | CubeDim.KDate d =>
                 MemberKeyMap.find (mp, CubeDim.KString (CalendarFormat.toIsoDate d))
             | _ => NONE)

      fun addDimCol ((roleName, depth), (keyColsAcc, relAcc)) =
        let
          val rLow = lowerAscii roleName
          val du =
            case List.find (fn (u : CubeSchema.dim_usage) => lowerAscii (#roleName u) = rLow) (#dimUsages mg) of
              SOME u => u
            | NONE => raise RolapError ("Dimension role '" ^ roleName ^ "' not in measure group '" ^ #name mg ^ "'")
          val dim = findDimForUsage (dims, du)
          val h = CubeDim.defaultHierarchy dim
          val mp = buildKeyToSurrAtDepth (h, depth)
          val fkName = #factKeyCol du
          val () =
            if not (Rel.hasCol (relAcc, fkName)) then
              raise RolapError ("Fact relation missing column '" ^ fkName ^ "'")
            else ()
          val fkRd = makeKeyReader (Rel.colData (relAcc, fkName))
          val surrColName = "__cuboid_surr_" ^ roleName
          val surrCol = RelCol.int surrColName
          val surrData =
            RelCol.tabulateOpt surrCol nRows (fn r =>
              case readMemberKeyOpt (fkRd, r) of
                NONE => NONE
              | SOME k => lookupSurr (mp, k))
          val nextRel = Rel.fromColumns (Rel.columns relAcc @ [surrData])
        in
          ((roleName, surrCol) :: keyColsAcc, nextRel)
        end

      val (revCols, augRel) = List.foldl addDimCol ([], baseRel) normId
    in
      (List.rev revCols, augRel)
    end

  fun drillthroughFact {
    mg : CubeSchema.measure_group,
    dims : CubeDim.dimension list,
    fact : fact_source,
    dimFilters : (string * CubeDim.member_id list) list,
    maxRows : int option
  } : {rel : Rel.t, pushedSql : string option} =
    let
      val dummyReq : subcube_req = {
        measureGroup = #name mg,
        measures = [],
        cuboidId = [],
        dimFilters = dimFilters
      }
      val rDims = List.map (resolveDimContext (NONE, [], [], dummyReq, dims)) (#dimUsages mg)
      val anyEmpty = List.exists (fn rd => List.null (#targets rd)) rDims
      val forSqlite = isSqliteSource fact
    in
      if anyEmpty then
        let
          val emptyR = Rel.limit 0 (makeFactBaseRel fact)
          val mat = Rel.materialize emptyR
        in
          {rel = mat, pushedSql = NONE}
        end
      else
        let
          val (filteredRel, isEmpty, postFilters) = buildFilteredFact (fact, rDims)
        in
          if isEmpty then
            let
              val emptyR = Rel.limit 0 (makeFactBaseRel fact)
              val mat = Rel.materialize emptyR
            in
              {rel = mat, pushedSql = NONE}
            end
          else if List.null postFilters then
            let
              val limited =
                case maxRows of
                  NONE => filteredRel
                | SOME n => Rel.limit (Int.max (0, n)) filteredRel
              val mat = Rel.materialize limited
              val sqlOpt =
                if forSqlite then
                  let val s = RelSqlite.lastSql mat
                  in if s = "" then NONE else SOME s end
                else NONE
            in
              {rel = mat, pushedSql = sqlOpt}
            end
          else
            let
              val mat0 = Rel.materialize filteredRel
              val nRows = Rel.nrows mat0
              val pfVec = Vector.fromList (List.map (fn (rd, ks) =>
                (makeKeyReader (Rel.colData (mat0, #factKeyCol (#du rd))), ks)) postFilters)
              val rowMatchCol =
                RelCol.tabulate (RelCol.bool "__cube_dt_ok") nRows (fn r =>
                  Vector.all (fn (kRd, ks) =>
                    case readMemberKeyOpt (kRd, r) of
                      NONE => false
                    | SOME k => memberInKeySet (ks, k)) pfVec)
              val keepIdx = DynArray.new (64, 0)
              val lim = Option.getOpt (maxRows, nRows)
              val () =
                let
                  fun scan r =
                    if r >= nRows orelse DynArray.length keepIdx >= lim then ()
                    else
                      (if RelCol.get (RelCol.bool "__cube_dt_ok") (rowMatchCol, r) then
                         DynArray.push (keepIdx, r)
                       else ();
                       scan (r + 1))
                in
                  scan 0
                end
              val idxs = DynArray.toList keepIdx
              val selCols =
                List.map (fn cd =>
                  let val nm = RelCol.dataName cd
                  in
                    case RelCol.dataKind cd of
                      RelCol.KInt =>
                        let val c = RelCol.int nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KInt64 =>
                        let val c = RelCol.int64 nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KReal =>
                        let val c = RelCol.real nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KBool =>
                        let val c = RelCol.bool nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KString =>
                        let val c = RelCol.string nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KDate =>
                        let val c = RelCol.date nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | RelCol.KRational =>
                        let val c = RelCol.rational nm
                        in RelCol.fromOptList c (List.map (fn r => RelCol.getOpt c (cd, r)) idxs) end
                    | _ =>
                        RelCol.fromOptList (RelCol.string nm) (List.map (fn r => RelCol.showOptAt (cd, r)) idxs)
                  end) (Rel.columns mat0)
              val sqlOpt =
                if forSqlite then
                  let val s = RelSqlite.lastSql mat0
                  in if s = "" then NONE else SOME s end
                else NONE
            in
              {rel = Rel.fromColumns selCols, pushedSql = sqlOpt}
            end
        end
    end
end
