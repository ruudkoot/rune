(* file: lib/sqlite/sqlite_dml.sml *)
(* Internal DML, UPSERT, RETURNING, Foreign Key, Trigger, Savepoint, and
   ATTACH/DETACH multi-DB atomic commit engine for lib/sqlite. *)
structure SqliteDml =
struct
  structure S = SqliteSchemaInternal
  structure Q = SqliteSql
  structure P = SqlitePlanner

  structure Int64Key =
  struct
    type hash_key = Int64.int
    fun hash (i : Int64.int) : Word32.word =
      let
        val hi = Word32.fromLargeInt (Int64.toLarge (Int64.div (i, 4294967296)))
        val lo = Word32.fromLargeInt (Int64.toLarge (Int64.mod (i, 4294967296)))
      in
        Hash.combine (Hash.word32 hi, Hash.word32 lo)
      end
    fun same (a : Int64.int, b : Int64.int) : bool = a = b
  end

  structure Int64Table = HashTableFn (Int64Key)

  fun dmlHashVal (v : SqliteValue.value) : Word32.word =
    case v of
      SqliteValue.Null => 0wx13572468
    | SqliteValue.Int i => Int64Key.hash i
    | SqliteValue.Real r =>
        if Real.isNan r then 0wx13572468
        else if Real.== (r, 0.0) then Int64Key.hash 0
        else Hash.combine (0wx22, Hash.bytes (BinaryFloat.encodeF64 (Binary.BigEndian, r)))
    | SqliteValue.Text s => Hash.combine (0wx33, Hash.string s)
    | SqliteValue.Blob b => Hash.combine (0wx44, Hash.bytes b)

  structure ValListKey =
  struct
    type hash_key = SqliteValue.value list
    fun hash (xs : SqliteValue.value list) : Word32.word =
      List.foldl (fn (v, h) => Hash.combine (h, dmlHashVal v)) 0wx9e3779b9 xs
    fun same (xs : SqliteValue.value list, ys : SqliteValue.value list) : bool =
      let
        fun eqVal (SqliteValue.Null, SqliteValue.Null) = true
          | eqVal (SqliteValue.Int a, SqliteValue.Int b) = a = b
          | eqVal (SqliteValue.Real a, SqliteValue.Real b) = Real.== (a, b)
          | eqVal (SqliteValue.Text a, SqliteValue.Text b) = a = b
          | eqVal (SqliteValue.Blob a, SqliteValue.Blob b) =
              SqliteValue.compare (SqliteValue.Blob a, SqliteValue.Blob b) = EQUAL
          | eqVal _ = false
        fun loop ([], []) = true
          | loop (x :: xr, y :: yr) = eqVal (x, y) andalso loop (xr, yr)
          | loop _ = false
      in
        loop (xs, ys)
      end
  end

  structure ValListTable = HashTableFn (ValListKey)

  exception DmlError of string
  exception DmlRollbackError of string
  exception DmlFailError of string
  exception TriggerIgnoreRow

  datatype temp_store =
      TempDefault
    | TempFile
    | TempMemory

  type db_entry =
    {schemaName : string,
     path : string,
     pager : SqlitePager.pager,
     btree : SqliteBtree.btree,
     catalog : S.catalog ref,
     ownedPager : bool}

  datatype vtab_tx_op =
      VtabBegin
    | VtabSync
    | VtabCommit
    | VtabRollback
    | VtabSavepoint of int
    | VtabRelease of int
    | VtabRollbackTo of int

  type user_savepoint =
    {name : string,
     pagerSps : (db_entry * int) list ref,
     vtabSpId : int,
     savedTxDefFkCount : int}

  type update_event =
    {kind : string, (* "insert" | "update" | "delete" *)
     dbName : string,
     tableName : string,
     rowid : Int64.int}

  type dml_result =
    {colNames : string list,
     rows : SqliteValue.value vector list,
     changes : Int64.int,
     lastInsertRowid : Int64.int}

  type db_state =
    {vfs : SqliteVfs.vfs,
     main : db_entry,
     temp : db_entry option ref,
     attached : db_entry list ref,
     defaultPageSize : int ref,
     defaultCachePages : int ref,
     defaultJournalMode : SqlitePager.journal_mode ref,
     defaultSynchronous : SqlitePager.synchronous ref,
     defaultLockingMode : SqlitePager.locking_mode ref,
     defaultEncoding : SqliteValue.text_encoding ref,
     defaultAutoVacuum : SqliteBtree.auto_vacuum ref,
     walAutoCheckpoint : int ref,
     busyTimeoutMs : int ref,
     cacheSizePragma : int ref,
     foreignKeys : bool ref,
     deferForeignKeys : bool ref,
     ignoreCheckConstraints : bool ref,
     recursiveTriggers : bool ref,
     caseSensitiveLike : bool ref,
     queryOnly : bool ref,
     tempStore : temp_store ref,
     maxTriggerDepth : int ref,
     maxLength : int ref,
     maxExprDepth : int ref,
     inExplicitBegin : bool ref,
     userSavepoints : user_savepoint list ref,
     txDefFkCount : int ref,
     stmtImmFkCount : int ref,
     lastInsertRowid : Int64.int ref,
     lastChanges : Int64.int ref,
     totalChanges : Int64.int ref,
     exprHooks : SqliteExpr.eval_hooks ref,
     mkAggregate : (string -> (unit -> SqliteExec.agg_acc) option) option ref,
     mkAggregateWithSubtypes : (string -> (unit -> SqliteExec.tagged_agg_acc) option) option ref,
     vtabRegistry : SqliteVtabRegistry.registry option ref,
     vtabLookup : (string -> SqliteVtab.vtab option) option ref,
     vtabBestIndex : P.vtab_best_index_fn option ref,
     vtabUpdate : (string * S.table_info * SqliteVtab.update_op -> Int64.int) option ref,
     vtabTxHook : (vtab_tx_op -> unit) option ref,
     dirtyVtabs : (string * SqliteVtab.vtab) list ref,
     nextVtabSpId : int ref,
     stmtDepth : int ref,
     progressCheck : (unit -> bool) option ref,
     updateHook : (update_event -> unit) option ref,
     maxSortRows : int ref}

  val norm = SqliteUtil.norm

  (* ====================================================================== *)
  (* State Initialization & Database / Schema Resolution                    *)
  (* ====================================================================== *)

  fun makeDbState {vfs : SqliteVfs.vfs,
                   mainPager : SqlitePager.pager,
                   mainBtree : SqliteBtree.btree,
                   mainPath : string,
                   cachePages : int,
                   busyTimeoutMs : int,
                   walAutoCheckpoint : int} : db_state =
    let
      val mainCat = S.load mainBtree
      val mainEntry : db_entry =
        {schemaName = "main",
         path = mainPath,
         pager = mainPager,
         btree = mainBtree,
         catalog = ref mainCat,
         ownedPager = false}
    in
      {vfs = vfs,
       main = mainEntry,
       temp = ref NONE,
       attached = ref [],
       defaultPageSize = ref (SqlitePager.pageSize mainPager),
       defaultCachePages = ref cachePages,
       defaultJournalMode = ref (SqlitePager.journalMode mainPager),
       defaultSynchronous = ref SqlitePager.SyncFull,
       defaultLockingMode = ref SqlitePager.LockingNormal,
       defaultEncoding = ref SqliteValue.Utf8,
       defaultAutoVacuum = ref SqliteBtree.VacuumNone,
       walAutoCheckpoint = ref walAutoCheckpoint,
       busyTimeoutMs = ref busyTimeoutMs,
       cacheSizePragma = ref ~2000,
       foreignKeys = ref false,
       deferForeignKeys = ref false,
       ignoreCheckConstraints = ref false,
       recursiveTriggers = ref false,
       caseSensitiveLike = ref false,
       queryOnly = ref false,
       tempStore = ref TempDefault,
       maxTriggerDepth = ref 1000,
       maxLength = ref 1000000000,
       maxExprDepth = ref 1000,
       inExplicitBegin = ref false,
       userSavepoints = ref [],
       txDefFkCount = ref 0,
       stmtImmFkCount = ref 0,
       lastInsertRowid = ref 0,
       lastChanges = ref 0,
       totalChanges = ref 0,
       exprHooks = ref SqliteExpr.defaultHooks,
       mkAggregate = ref NONE,
       mkAggregateWithSubtypes = ref NONE,
       vtabRegistry = ref NONE,
       vtabLookup = ref NONE,
       vtabBestIndex = ref NONE,
       vtabUpdate = ref NONE,
       vtabTxHook = ref NONE,
       dirtyVtabs = ref [],
       nextVtabSpId = ref 1,
       stmtDepth = ref 0,
       progressCheck = ref NONE,
       updateHook = ref NONE,
       maxSortRows = ref 65536}
    end

  fun registerDirtyVtab (st : db_state, key : string, vt : SqliteVtab.vtab) : unit =
    let
      val k = norm key
    in
      if List.exists (fn (ek, _) => ek = k) (!(#dirtyVtabs st)) then ()
      else
        (#dirtyVtabs st := !(#dirtyVtabs st) @ [(k, vt)];
         (case #beginTx vt of SOME f => f () | NONE => ());
         List.app (fn (sp : user_savepoint) =>
           case #savepoint vt of
             SOME f => f (#vtabSpId sp)
           | NONE => ()) (List.rev (!(#userSavepoints st))))
    end

  fun ensureDirtyVtabForTbl (st : db_state, d : db_entry, tbl : S.table_info) : unit =
    case !(#vtabLookup st) of
      NONE => ()
    | SOME lookup =>
        (case lookup (#name tbl) of
           NONE => ()
         | SOME vt => registerDirtyVtab (st, #schemaName d ^ "." ^ #name tbl, vt))

  fun resolveVtabTableInfo (st : db_state, tbl : S.table_info) : S.table_info =
    if not (List.null (#columns tbl)) then tbl
    else
      case !(#vtabLookup st) of
        NONE => tbl
      | SOME lookup =>
          (case lookup (#name tbl) of
             NONE => tbl
           | SOME vt =>
               let
                 val stmt = Q.parseOne (#schemaSql vt)
                 val (vTbl, _) = S.resolveTableFromStmt
                   {stmt = stmt,
                    rootPage = #rootPage tbl,
                    sql = #schemaSql vt,
                    autoindexRoots = []}
               in
                 {name = #name tbl,
                  rootPage = #rootPage tbl,
                  columns = #columns vTbl,
                  integerPkCol = #integerPkCol vTbl,
                  autoIncrement = #autoIncrement vTbl,
                  withoutRowid = #withoutRowid vTbl,
                  strict = #strict vTbl,
                  checkExprs = #checkExprs vTbl,
                  foreignKeys = #foreignKeys vTbl,
                  indexes = #indexes tbl,
                  virtualModule = #virtualModule tbl,
                  sql = #sql tbl}
               end
               handle _ => tbl)

  fun allOpenEntries (st : db_state) : db_entry list =
    let
      val tList = case !(#temp st) of NONE => [] | SOME t => [t]
    in
      #main st :: (tList @ !(#attached st))
    end

  fun searchOrderEntries (st : db_state) : db_entry list =
    let
      val tList = case !(#temp st) of NONE => [] | SOME t => [t]
    in
      tList @ [#main st] @ !(#attached st)
    end

  fun findDbEntry (st : db_state, schemaName : string) : db_entry option =
    let val k = norm schemaName
    in
      if k = "main" then SOME (#main st)
      else if k = "temp" then !(#temp st)
      else List.find (fn (d : db_entry) => norm (#schemaName d) = k) (!(#attached st))
    end

  fun getOrCreateTempDb (st : db_state) : db_entry =
    case !(#temp st) of
      SOME t => t
    | NONE =>
        let
          val cfg : SqlitePager.pager_config =
            {vfs = SqliteVfs.memVfs (),
             path = ":memory:",
             readOnly = false,
             create = true,
             pageSize = !(#defaultPageSize st),
             cachePages = !(#defaultCachePages st),
             journalMode = SqlitePager.JournalMemory,
             synchronous = SqlitePager.SyncOff,
             lockingMode = SqlitePager.LockingNormal,
             walAutoCheckpoint = 0,
             busyTimeoutMs = !(#busyTimeoutMs st)}
          val p = SqlitePager.openPager cfg
          val bt = SqliteBtree.openBtree p
          val entry : db_entry =
            {schemaName = "temp",
             path = "",
             pager = p,
             btree = bt,
             catalog = ref (S.load bt),
             ownedPager = true}
        in
          #temp st := SOME entry;
          entry
        end

  fun refreshEntryCatalog (d : db_entry) : S.catalog =
    let
      val p = #pager d
      val cat = !(#catalog d)
    in
      if SqlitePager.pageCount p = 0w0 then
        let val c' = S.load (#btree d)
        in #catalog d := c'; c'
        end
      else
        S.withReadTx (p, fn () =>
          let
            val hdr = SqlitePager.dbHeader p
          in
            if #schemaCookie hdr <> S.schemaCookie cat then
              let val c' = S.load (#btree d)
              in #catalog d := c'; c'
              end
            else cat
          end)
    end

  fun refreshAllCatalogs (st : db_state) : unit =
    List.app (fn d => ignore (refreshEntryCatalog d)) (allOpenEntries st)

  fun forceReloadCatalog (d : db_entry) : S.catalog =
    let val c = S.load (#btree d)
    in #catalog d := c; c
    end

  fun lookupBtree (st : db_state) (schemaOpt : string option) : SqliteBtree.btree =
    case schemaOpt of
      NONE => #btree (#main st)
    | SOME s =>
        if norm s = "temp" then #btree (getOrCreateTempDb st)
        else
          case findDbEntry (st, s) of
            SOME d => #btree d
          | NONE => raise DmlError ("no such database: " ^ s)

  fun lookupCatalog (st : db_state) (schemaOpt : string option) : S.catalog =
    case schemaOpt of
      NONE => refreshEntryCatalog (#main st)
    | SOME s =>
        if norm s = "temp" then refreshEntryCatalog (getOrCreateTempDb st)
        else
          case findDbEntry (st, s) of
            SOME d => refreshEntryCatalog d
          | NONE => raise DmlError ("no such database: " ^ s)

  fun listDatabases (st : db_state) : (int * string * string) list =
    let
      val mainRow = (0, "main", #path (#main st))
      val tempRows =
        case !(#temp st) of
          NONE => []
        | SOME t => [(1, "temp", #path t)]
      fun loop (xs, seq, acc) =
        case xs of
          [] => List.rev acc
        | (d : db_entry) :: rest =>
            loop (rest, seq + 1, (seq, #schemaName d, #path d) :: acc)
      val attRows = loop (!(#attached st), 2, [])
    in
      mainRow :: (tempRows @ attRows)
    end

  fun inTransaction (st : db_state) : bool =
    !(#inExplicitBegin st)
    orelse not (List.null (!(#userSavepoints st)))
    orelse List.exists (fn (d : db_entry) => SqlitePagerInternal.inWrite (#pager d)) (allOpenEntries st)

  fun inExplicitTransaction (st : db_state) : bool =
    !(#inExplicitBegin st)
    orelse not (List.null (!(#userSavepoints st)))

  fun closeAllAttached (st : db_state) : unit =
    (List.app (fn (d : db_entry) =>
       if #ownedPager d then
         (SqlitePager.closePager (#pager d) handle SqlitePager.PagerError _ => ())
       else ()) (!(#attached st));
     #attached st := [];
     case !(#temp st) of
       NONE => ()
     | SOME t =>
         (if #ownedPager t then
            (SqlitePager.closePager (#pager t) handle SqlitePager.PagerError _ => ())
          else ();
          #temp st := NONE))

  fun makeExecHooksForDml (st : db_state, outerEnv : SqliteExpr.env option,
                           bindValues : SqliteValue.value vector,
                           namedParams : int StringMap.map) : SqliteExpr.eval_hooks =
    let
      val base = !(#exprHooks st)
      fun getParam bp =
        let
          val idxOpt =
            case bp of
              Q.ParamAnon i => SOME i
            | Q.ParamNumbered i => SOME i
            | Q.ParamNamed nm => StringMap.find (namedParams, nm)
        in
          case idxOpt of
            SOME i =>
              if i >= 1 andalso i <= Vector.length bindValues then
                Vector.sub (bindValues, i - 1)
              else SqliteValue.Null
          | NONE => #getParam base bp
        end
      fun evalSubq (sel : Q.select_stmt, env : SqliteExpr.env) : SqliteValue.value list list =
        let
          val mainCat = refreshEntryCatalog (#main st)
          val pCtx : P.plan_ctx =
            {catalog = mainCat,
             catalogLookup = SOME (lookupCatalog st),
             stat1 = [],
             vtabBestIndex = !(#vtabBestIndex st)}
          val compiled = SqlitePlanInternal.compileSelect {ctx = pCtx, query = sel}
          val compiledRec = SqlitePlanInternal.compiledPlan compiled
          val subHooks : SqliteExpr.eval_hooks =
            {callFn = #callFn base,
             callFnWithSubtypes = #callFnWithSubtypes base,
             evalSubquery = evalSubq,
             evalMatch = #evalMatch base,
             evalJsonArrow = #evalJsonArrow base,
             evalJsonArrowWithSubtype = #evalJsonArrowWithSubtype base,
             getCollation = #getCollation base,
             getParam = getParam,
             getLimits = #getLimits base}
          val eCtx : SqliteExec.exec_ctx =
            {btree = #btree (#main st),
             btreeLookup = SOME (lookupBtree st),
             catalog = mainCat,
             catalogLookup = SOME (lookupCatalog st),
             vtabLookup = !(#vtabLookup st),
             vtabRegistry = !(#vtabRegistry st),
             bindValues = bindValues,
             namedParams = namedParams,
             exprHooks = subHooks,
             mkAggregate = !(#mkAggregate st),
             mkAggregateWithSubtypes = !(#mkAggregateWithSubtypes st),
             progressCheck = !(#progressCheck st),
             caseSensitiveLike = !(#caseSensitiveLike st),
             maxSortRows = !(#maxSortRows st)}
          val cteStore = ref StringMap.empty
          val cur = SqliteExec.openOp (eCtx, SOME env, cteStore, #rootOp compiledRec)
          fun collect acc =
            case #step cur () of
              NONE => List.rev acc
            | SOME vec => collect (Vector.foldr (op ::) [] vec :: acc)
          val rows = collect [] handle ex => (#close cur (); raise ex)
        in
          #close cur ();
          rows
        end
      val _ = outerEnv
    in
      {callFn = #callFn base,
       callFnWithSubtypes = #callFnWithSubtypes base,
       evalSubquery = evalSubq,
       evalMatch = #evalMatch base,
       evalJsonArrow = #evalJsonArrow base,
       evalJsonArrowWithSubtype = #evalJsonArrowWithSubtype base,
       getCollation = #getCollation base,
       getParam = getParam,
       getLimits = #getLimits base}
    end

  (* ====================================================================== *)
  (* ATTACH / DETACH                                                        *)
  (* ====================================================================== *)

  fun attachDbWithParams (st : db_state, pathExpr : Q.expr, schemaName : string,
                          bindValues : SqliteValue.value vector,
                          namedParams : int StringMap.map) : unit =
    let
      val () =
        if !(#inExplicitBegin st) orelse not (List.null (!(#userSavepoints st))) then
          raise DmlError "cannot ATTACH database within transaction"
        else ()
      val k = norm schemaName
      val () =
        if k = "main" orelse k = "temp" then
          raise DmlError ("cannot ATTACH database as " ^ schemaName)
        else if Option.isSome (findDbEntry (st, schemaName)) then
          raise DmlError ("database " ^ schemaName ^ " is already in use")
        else ()
      val hooks = makeExecHooksForDml (st, NONE, bindValues, namedParams)
      val pathVal = SqliteExpr.eval hooks SqliteExpr.emptyEnv pathExpr
      val rawPath =
        case pathVal of
          SqliteValue.Null => ""
        | _ => SqliteValue.toText pathVal
      val effPath = if rawPath = "" then ":memory:" else rawPath
      val cfg : SqlitePager.pager_config =
        {vfs = #vfs st,
         path = effPath,
         readOnly = false,
         create = true,
         pageSize = !(#defaultPageSize st),
         cachePages = !(#defaultCachePages st),
         journalMode = !(#defaultJournalMode st),
         synchronous = !(#defaultSynchronous st),
         lockingMode = !(#defaultLockingMode st),
         walAutoCheckpoint = !(#walAutoCheckpoint st),
         busyTimeoutMs = !(#busyTimeoutMs st)}
      val p = SqlitePager.openPager cfg
        handle SqlitePager.PagerError (_, m) => raise DmlError m
      val bt = SqliteBtree.openBtree p
      val cat = S.load bt
        handle ex => (SqlitePager.closePager p handle _ => (); raise ex)
      val entry : db_entry =
        {schemaName = schemaName,
         path = if rawPath = "" then "" else rawPath,
         pager = p,
         btree = bt,
         catalog = ref cat,
         ownedPager = true}
    in
      #attached st := !(#attached st) @ [entry]
    end

  fun attachDb (st : db_state, pathExpr : Q.expr, schemaName : string) : unit =
    attachDbWithParams (st, pathExpr, schemaName, Vector.fromList [], StringMap.empty)

  fun detachDb (st : db_state, schemaName : string) : unit =
    let
      val () =
        if !(#inExplicitBegin st) orelse not (List.null (!(#userSavepoints st))) then
          raise DmlError "cannot DETACH database within transaction"
        else ()
      val k = norm schemaName
      val () =
        if k = "main" orelse k = "temp" then
          raise DmlError ("cannot detach database " ^ schemaName)
        else ()
      fun split ([], _) = raise DmlError ("no such database: " ^ schemaName)
        | split ((d : db_entry) :: rest, acc) =
            if norm (#schemaName d) = k then (d, List.rev acc @ rest)
            else split (rest, d :: acc)
      val (target, remaining) = split (!(#attached st), [])
    in
      if SqlitePagerInternal.inWrite (#pager target) then
        raise DmlError ("database " ^ schemaName ^ " is locked")
      else
        (#attached st := remaining;
         if #ownedPager target then
           (SqlitePager.closePager (#pager target) handle SqlitePager.PagerError _ => ())
         else ())
    end

  (* ====================================================================== *)
  (* Foreign Key Checker (used by both DML and PRAGMA foreign_key_check)    *)
  (* ====================================================================== *)

  fun getCollationFn (st : db_state, name : string) : SqliteValue.collation =
    #getCollation (!(#exprHooks st)) name

  fun evalFullRowFromBtree (st : db_state, d : db_entry, tbl : S.table_info,
                            rowidOpt : Int64.int option, recVals : SqliteValue.value list)
      : SqliteValue.value list =
    let
      val hooks = !(#exprHooks st)
      val cols = #columns tbl
      val nCols = List.length cols
      val colVec = Vector.fromList cols
      val physIndices = Vector.fromList (S.physicalColIndices tbl)
      val hasGen = List.exists (fn (c : S.column_info) => Option.isSome (#generated c)) cols
      val baseList =
        if #withoutRowid tbl then
          let
            val order = S.withoutRowidStorageOrder tbl
            val arr = Array.array (nCols, SqliteValue.Null)
            val recVec = Vector.fromList recVals
            val rLen = Vector.length recVec
            fun fill ([], _) = ()
              | fill (logIdx :: rest, i) =
                  let
                    val col = Vector.sub (colVec, logIdx)
                    val v0 =
                      if i < rLen then Vector.sub (recVec, i)
                      else SqliteExpr.evalDefaultExpr hooks (#defaultExpr col)
                    val v =
                      case (#affinity col, v0) of
                        (SqliteValue.AffinityReal, SqliteValue.Int n) =>
                          SqliteValue.Real (Real.fromLargeInt (Int64.toLarge n))
                      | _ => v0
                  in
                    Array.update (arr, logIdx, v);
                    fill (rest, i + 1)
                  end
          in
            fill (order, 0);
            Array.foldr (op ::) [] arr
          end
        else
          let
            val rowid = Option.getOpt (rowidOpt, 0)
            val recVec = Vector.fromList recVals
            val rLen = Vector.length recVec
          in
            List.tabulate (nCols, fn i =>
              if #integerPkCol tbl = SOME i then SqliteValue.Int rowid
              else
                case Vector.sub (physIndices, i) of
                  NONE => SqliteValue.Null
                | SOME pi =>
                    let
                      val col = Vector.sub (colVec, i)
                      val v0 =
                        if pi < rLen then Vector.sub (recVec, pi)
                        else SqliteExpr.evalDefaultExpr hooks (#defaultExpr col)
                    in
                      case (#affinity col, v0) of
                        (SqliteValue.AffinityReal, SqliteValue.Int n) =>
                          SqliteValue.Real (Real.fromLargeInt (Int64.toLarge n))
                      | _ => v0
                    end)
          end
      val _ = d
      val effTbl =
        if not (#strict tbl) then tbl
        else
          {name = #name tbl,
           rootPage = #rootPage tbl,
           columns = #columns tbl,
           integerPkCol = #integerPkCol tbl,
           autoIncrement = #autoIncrement tbl,
           withoutRowid = #withoutRowid tbl,
           strict = false,
           checkExprs = #checkExprs tbl,
           foreignKeys = #foreignKeys tbl,
           indexes = #indexes tbl,
           virtualModule = #virtualModule tbl,
           sql = #sql tbl}
    in
      if hasGen then SqliteExpr.evalGeneratedColumns hooks (effTbl, rowidOpt, baseList)
      else baseList
    end

  fun resolveParentKeyCols (parentTbl : S.table_info, fk : S.foreign_key_info) : int list =
    if not (List.null (#toCols fk)) then
      List.map (fn tc =>
        case S.findColumnIdx (parentTbl, tc) of
          SOME i => i
        | NONE => raise DmlError ("foreign key mismatch - \"" ^ #table fk ^ "\" referencing non-existent column " ^ tc))
        (#toCols fk)
    else
      (* Implicit parent PK when REFERENCES parent without column list *)
      let
        val pks = List.map #1 (S.tablePrimaryKeyCols parentTbl)
      in
        if List.null pks then
          raise DmlError ("foreign key mismatch - \"" ^ #table fk ^ "\" has no primary key")
        else pks
      end

  fun resolveChildKeyCols (childTbl : S.table_info, fk : S.foreign_key_info) : int list =
    List.map (fn fc =>
      case S.findColumnIdx (childTbl, fc) of
        SOME i => i
      | NONE => raise DmlError ("no such column in foreign key: " ^ fc)) (#fromCols fk)

  (* Find an index on parentTbl whose leading columns match parentColIdxs *)
  fun findMatchingUniqueIndex (parentTbl : S.table_info, parentColIdxs : int list) : S.index_info option =
    let
      val k = List.length parentColIdxs
    in
      List.find (fn (ix : S.index_info) =>
        #unique ix andalso
        not (Option.isSome (#partialWhere ix)) andalso
        List.length (#cols ix) = k andalso
        ListPair.all (fn (ic : S.index_col_info, pci : int) =>
          #colIdx ic = SOME pci) (#cols ix, parentColIdxs)) (#indexes parentTbl)
    end

  fun findMatchingAnyIndex (tbl : S.table_info, colIdxs : int list) : S.index_info option =
    let
      val k = List.length colIdxs
    in
      List.find (fn (ix : S.index_info) =>
        not (Option.isSome (#partialWhere ix)) andalso
        List.length (#cols ix) >= k andalso
        let
          fun prefixMatch ([], _) = true
            | prefixMatch (_, []) = false
            | prefixMatch (ci :: cr, (ic : S.index_col_info) :: ir) =
                #colIdx ic = SOME ci andalso prefixMatch (cr, ir)
        in
          prefixMatch (colIdxs, #cols ix)
        end) (#indexes tbl)
    end

  fun makePrefixProbeCmp (tbl : S.table_info, idx : S.index_info,
                          getColl : string -> SqliteValue.collation,
                          prefixLen : int) : SqliteBtree.key_cmp =
    let
      val keySpecs =
        List.take (List.map (fn (c : S.index_col_info) => (getColl (#collation c), #order c)) (#cols idx),
                   prefixLen)
      fun flipOrder LESS = GREATER
        | flipOrder GREATER = LESS
        | flipOrder EQUAL = EQUAL
      fun cmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
        let
          fun loop (xs, ys, specs) =
            case specs of
              [] => EQUAL
            | (coll, dir) :: sr =>
                (case (xs, ys) of
                   (x :: xr, y :: yr) =>
                     let
                       val o0 = SqliteValue.compareWith coll (x, y)
                       val ord = case dir of Q.Asc => o0 | Q.Desc => flipOrder o0
                     in
                       case ord of
                         EQUAL => loop (xr, yr, sr)
                       | _ => ord
                     end
                 | ([], []) => EQUAL
                 | ([], _) => LESS
                 | (_, []) => GREATER)
        in
          loop (a, b, keySpecs)
        end
    in
      cmp
    end

  fun parentKeyExists (st : db_state, d : db_entry, parentTbl : S.table_info,
                       parentColIdxs : int list, keyVals : SqliteValue.value list) : bool =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
      val parentColVec = Vector.fromList (#columns parentTbl)
      val coercedKeys =
        ListPair.map (fn (pci, kv) =>
          let val c = Vector.sub (parentColVec, pci)
          in SqliteValue.applyAffinity (#affinity c, kv)
          end) (parentColIdxs, keyVals)
    in
      if List.exists SqliteValue.isNull coercedKeys then true
      else
        case (parentColIdxs, coercedKeys) of
          ([pci], [SqliteValue.Int rid]) =>
            if #integerPkCol parentTbl = SOME pci then
              let
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage parentTbl, kind = SqliteBtree.TableTree,
                   cmp = NONE, writable = false}
                val found = (SqliteBtree.seekRowid (cur, rid) = SqliteBtree.Exact)
                val () = SqliteBtree.closeCursor cur
              in
                found
              end
            else
              (case findMatchingUniqueIndex (parentTbl, parentColIdxs) of
                 SOME ix =>
                   if #withoutRowid parentTbl andalso #isPrimaryKey ix then
                     let
                       val cmp = S.indexKeyCmp (parentTbl, ix, getColl)
                       val cur = SqliteBtree.openCursor
                         {tree = bt, root = #rootPage parentTbl, kind = SqliteBtree.IndexTree,
                          cmp = SOME cmp, writable = false}
                       val found = (SqliteBtree.seekIndex (cur, coercedKeys) = SqliteBtree.Exact)
                       val () = SqliteBtree.closeCursor cur
                     in
                       found
                     end
                   else
                     let
                       val cmp = makePrefixProbeCmp (parentTbl, ix, getColl, 1)
                       val cur = SqliteBtree.openCursor
                         {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                          cmp = SOME cmp, writable = false}
                       val found = (SqliteBtree.seekIndex (cur, coercedKeys) = SqliteBtree.Exact)
                       val () = SqliteBtree.closeCursor cur
                     in
                       found
                     end
               | NONE =>
                   raise DmlError ("foreign key mismatch - \"" ^ #name parentTbl ^ "\""))
        | _ =>
            (case findMatchingUniqueIndex (parentTbl, parentColIdxs) of
               SOME ix =>
                 if #withoutRowid parentTbl andalso #isPrimaryKey ix then
                   let
                     val cmp = S.indexKeyCmp (parentTbl, ix, getColl)
                     val cur = SqliteBtree.openCursor
                       {tree = bt, root = #rootPage parentTbl, kind = SqliteBtree.IndexTree,
                        cmp = SOME cmp, writable = false}
                     val found = (SqliteBtree.seekIndex (cur, coercedKeys) = SqliteBtree.Exact)
                     val () = SqliteBtree.closeCursor cur
                   in
                     found
                   end
                 else
                   let
                     val cmp = makePrefixProbeCmp (parentTbl, ix, getColl, List.length parentColIdxs)
                     val cur = SqliteBtree.openCursor
                       {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                        cmp = SOME cmp, writable = false}
                     val found = (SqliteBtree.seekIndex (cur, coercedKeys) = SqliteBtree.Exact)
                     val () = SqliteBtree.closeCursor cur
                   in
                     found
                   end
             | NONE =>
                 (* Also handle integerPkCol when coercedKeys wasn't Int (e.g., Text "abc") *)
                 (case parentColIdxs of
                    [pci] =>
                      if #integerPkCol parentTbl = SOME pci then false
                      else raise DmlError ("foreign key mismatch - \"" ^ #name parentTbl ^ "\"")
                  | _ => raise DmlError ("foreign key mismatch - \"" ^ #name parentTbl ^ "\"")))
    end

  fun parentKeyCount (st : db_state, d : db_entry, parentTbl : S.table_info,
                      parentColIdxs : int list, keyVals : SqliteValue.value list) : int =
    if parentKeyExists (st, d, parentTbl, parentColIdxs, keyVals) then 1 else 0

  fun valuesMatchParentCols (st : db_state, parentTbl : S.table_info, parentColIdxs : int list,
                             childVals : SqliteValue.value list, parentVals : SqliteValue.value list) : bool =
    let
      val parentColVec = Vector.fromList (#columns parentTbl)
      fun loop ([], [], []) = true
        | loop (pci :: pr, cv :: cr, pv :: pr2) =
            let
              val pCol = Vector.sub (parentColVec, pci)
              val cv' = SqliteValue.applyAffinity (#affinity pCol, cv)
              val coll = getCollationFn (st, #collation pCol)
            in
              not (SqliteValue.isNull cv') andalso
              not (SqliteValue.isNull pv) andalso
              SqliteValue.compareWith coll (cv', pv) = EQUAL andalso
              loop (pr, cr, pr2)
            end
        | loop _ = false
    in
      loop (parentColIdxs, childVals, parentVals)
    end

  (* Collect all rowids (or PK values for WITHOUT ROWID) of childTbl matching parent key values *)
  datatype row_ident =
      RowidKey of Int64.int
    | PkKey of SqliteValue.value list

  fun findMatchingChildRows (st : db_state, d : db_entry, childTbl : S.table_info,
                             childColIdxs : int list, parentTbl : S.table_info,
                             parentColIdxs : int list, parentKeyVals : SqliteValue.value list)
      : row_ident list =
    if List.exists SqliteValue.isNull parentKeyVals then []
    else
      let
        val bt = #btree d
        val getColl = fn nm => getCollationFn (st, nm)
        val parentColVec = Vector.fromList (#columns parentTbl)
        val childColVec = Vector.fromList (#columns childTbl)
        val coercedParentKeys =
          ListPair.map (fn (pci, kv) =>
            let val c = Vector.sub (parentColVec, pci)
            in SqliteValue.applyAffinity (#affinity c, kv)
            end) (parentColIdxs, parentKeyVals)
        (* Check if child has a usable index starting with childColIdxs *)
        val _ = getColl
      in
        case findMatchingAnyIndex (childTbl, childColIdxs) of
          SOME ix =>
            let
              val k = List.length childColIdxs
              val cmp = makePrefixProbeCmp (childTbl, ix, getColl, k)
              val cur = SqliteBtree.openCursor
                {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                 cmp = SOME cmp, writable = false}
              val seekKey =
                ListPair.map (fn (ci, pv) =>
                  let val cc = Vector.sub (childColVec, ci)
                  in SqliteValue.applyAffinity (#affinity cc, pv)
                  end) (childColIdxs, coercedParentKeys)
              val ixColsVec = Vector.fromList (#cols ix)
              fun matchesPrefix recVals =
                let
                  fun lp (i, xs, ys) =
                    case (xs, ys) of
                      ([], _) => true
                    | (x :: xr, y :: yr) =>
                        let
                          val ic = Vector.sub (ixColsVec, i)
                          val coll = getColl (#collation ic)
                        in
                          SqliteValue.compareWith coll (x, y) = EQUAL andalso lp (i + 1, xr, yr)
                        end
                    | _ => false
                in
                  lp (0, seekKey, recVals)
                end
              val ixLen = Vector.length ixColsVec
              fun collect acc =
                let
                  val recVals = SqliteBtree.currentRecord cur
                in
                  if not (matchesPrefix recVals) then List.rev acc
                  else
                    let
                      val ident =
                        if #withoutRowid childTbl then
                          PkKey (List.drop (recVals, ixLen))
                        else
                          case SqliteUtil.listNthOpt (recVals, ixLen) of
                            SOME (SqliteValue.Int rid) => RowidKey rid
                          | _ => raise DmlError "corrupt index rowid"
                      val acc' = ident :: acc
                    in
                      if SqliteBtree.next cur then collect acc' else List.rev acc'
                    end
                end
              fun rewindToFirst () : bool =
                if SqliteBtree.prev cur then
                  if matchesPrefix (SqliteBtree.currentRecord cur) then
                    rewindToFirst ()
                  else
                    SqliteBtree.next cur
                else
                  SqliteBtree.first cur
              val hasStart =
                case SqliteBtree.seekIndex (cur, seekKey) of
                  SqliteBtree.Exact =>
                    if matchesPrefix (SqliteBtree.currentRecord cur) then rewindToFirst ()
                    else true
                | SqliteBtree.After =>
                    if matchesPrefix (SqliteBtree.currentRecord cur) then rewindToFirst ()
                    else true
                | SqliteBtree.Before => SqliteBtree.next cur
                | SqliteBtree.Empty => false
              val res = if hasStart then collect [] else []
              val () = SqliteBtree.closeCursor cur
            in
              res
            end
        | NONE =>
            (* Full table scan on childTbl *)
            if #withoutRowid childTbl then
              let
                val pkIdx =
                  case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes childTbl) of
                    SOME ix => ix
                  | NONE => raise DmlError "WITHOUT ROWID missing PK"
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage childTbl, kind = SqliteBtree.IndexTree,
                   cmp = SOME (S.indexKeyCmp (childTbl, pkIdx, getColl)), writable = false}
                val pkLen = List.length (#cols pkIdx)
                fun collect acc =
                  let
                    val recVals = SqliteBtree.currentRecord cur
                    val fullVec = Vector.fromList (evalFullRowFromBtree (st, d, childTbl, NONE, recVals))
                    val childKeyVals = List.map (fn ci => Vector.sub (fullVec, ci)) childColIdxs
                    val acc' =
                      if valuesMatchParentCols (st, parentTbl, parentColIdxs, childKeyVals, coercedParentKeys) then
                        PkKey (List.take (recVals, pkLen)) :: acc
                      else acc
                  in
                    if SqliteBtree.next cur then collect acc' else List.rev acc'
                  end
                val res = if SqliteBtree.first cur then collect [] else []
                val () = SqliteBtree.closeCursor cur
              in
                res
              end
            else
              let
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage childTbl, kind = SqliteBtree.TableTree,
                   cmp = NONE, writable = false}
                fun collect acc =
                  let
                    val rid = SqliteBtree.currentRowid cur
                    val recVals = SqliteBtree.currentRecord cur
                    val fullVec = Vector.fromList (evalFullRowFromBtree (st, d, childTbl, SOME rid, recVals))
                    val childKeyVals = List.map (fn ci => Vector.sub (fullVec, ci)) childColIdxs
                    val acc' =
                      if valuesMatchParentCols (st, parentTbl, parentColIdxs, childKeyVals, coercedParentKeys) then
                        RowidKey rid :: acc
                      else acc
                  in
                    if SqliteBtree.next cur then collect acc' else List.rev acc'
                  end
                val res = if SqliteBtree.first cur then collect [] else []
                val () = SqliteBtree.closeCursor cur
              in
                res
              end
      end

  fun checkForeignKeys (st : db_state, schemaOpt : string option, tableOpt : string option)
      : (string * Int64.int option * string * int) list =
    let
      val d =
        case schemaOpt of
          NONE => #main st
        | SOME s =>
            case findDbEntry (st, s) of
              SOME e => e
            | NONE => raise DmlError ("no such database: " ^ s)
      val cat = refreshEntryCatalog d
      val bt = #btree d
      val tbls =
        case tableOpt of
          NONE => S.tables cat
        | SOME tn =>
            case S.findTable (cat, tn) of
              SOME t => [t]
            | NONE => raise DmlError ("no such table: " ^ tn)
      val getColl = fn nm => getCollationFn (st, nm)
      val violationsRev = ref []
      fun checkTable (tbl : S.table_info) : unit =
        if List.null (#foreignKeys tbl) orelse Option.isSome (#virtualModule tbl) then ()
        else
          let
            val fks = #foreignKeys tbl
            val resolvedFks =
              List.map (fn (fk : S.foreign_key_info) =>
                let
                  val pTbl =
                    case S.findTable (cat, #table fk) of
                      SOME pt => pt
                    | NONE => raise DmlError ("no such table: " ^ #table fk)
                  val fCols = resolveChildKeyCols (tbl, fk)
                  val pCols = resolveParentKeyCols (pTbl, fk)
                  val () =
                    if List.length fCols <> List.length pCols then
                      raise DmlError ("foreign key mismatch - \"" ^ #name tbl ^ "\" referencing \"" ^ #table fk ^ "\"")
                    else ()
                in
                  (fk, pTbl, fCols, pCols)
                end) fks
            fun checkRow (ridOpt : Int64.int option, full : SqliteValue.value list) : unit =
              let
                val fullVec = Vector.fromList full
              in
                List.app (fn (fk : S.foreign_key_info, pTbl : S.table_info, fCols, pCols) =>
                  let
                    val vals = List.map (fn ci => Vector.sub (fullVec, ci)) fCols
                  in
                  if not (parentKeyExists (st, d, pTbl, pCols, vals)) then
                    violationsRev := (#name tbl, ridOpt, #name pTbl, #id fk) :: !violationsRev
                  else ()
                end) resolvedFks
              end
          in
            if #withoutRowid tbl then
              let
                val pkIdx =
                  case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
                    SOME ix => ix
                  | NONE => raise DmlError "WITHOUT ROWID missing PK"
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
                   cmp = SOME (S.indexKeyCmp (tbl, pkIdx, getColl)), writable = false}
                fun lp () =
                  let
                    val full = evalFullRowFromBtree (st, d, tbl, NONE, SqliteBtree.currentRecord cur)
                  in
                    checkRow (NONE, full);
                    if SqliteBtree.next cur then lp () else ()
                  end
              in
                if SqliteBtree.first cur then lp () else ();
                SqliteBtree.closeCursor cur
              end
            else
              let
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
                   cmp = NONE, writable = false}
                fun lp () =
                  let
                    val rid = SqliteBtree.currentRowid cur
                    val full = evalFullRowFromBtree (st, d, tbl, SOME rid, SqliteBtree.currentRecord cur)
                  in
                    checkRow (SOME rid, full);
                    if SqliteBtree.next cur then lp () else ()
                  end
              in
                if SqliteBtree.first cur then lp () else ();
                SqliteBtree.closeCursor cur
              end
          end
    in
      S.withReadTx (#pager d, fn () => List.app checkTable tbls);
      List.rev (!violationsRev)
    end

  (* ====================================================================== *)
  (* Multi-DB Master-Journal Atomic Commit, Rollback & Savepoints           *)
  (* ====================================================================== *)

  fun checkNoDeferredFkLeft (st : db_state) : unit =
    if !(#txDefFkCount st) > 0 then
      raise DmlError "FOREIGN KEY constraint failed"
    else ()

  fun commitAllWritePagers (st : db_state) : unit =
    let
      val vtabs = !(#dirtyVtabs st)
      val () =
        (List.app (fn (_, vt : SqliteVtab.vtab) =>
           case #syncTx vt of SOME f => f () | NONE => ()) vtabs;
         case !(#vtabTxHook st) of SOME h => h VtabSync | NONE => ())
      val entries = allOpenEntries st
      val writeEntries =
        List.filter (fn (d : db_entry) => SqlitePagerInternal.inWrite (#pager d)) entries
      val diskRollbackEntries =
        List.filter (fn (d : db_entry) =>
          not (SqliteJournal.isMemPath (#path d)) andalso
          SqlitePager.journalMode (#pager d) <> SqlitePager.JournalWal) writeEntries
      val () =
        case writeEntries of
          [] => ()
        | [single] =>
            SqlitePager.commit (#pager single)
        | _ =>
            if List.length diskRollbackEntries >= 2 then
              let
                val basePath = #path (List.hd diskRollbackEntries)
                val rnd = SqliteVfs.randomBytes (#vfs st, 4)
                val mjPath = basePath ^ "-mj" ^ Hex.encodeUpper rnd
                val jPaths = List.map (fn (d : db_entry) => SqliteJournal.journalPath (#path d)) diskRollbackEntries
                val mjData = Byte.stringToBytes (String.concatWith "\000" jPaths ^ "\000")
                val mjf = SqliteVfs.openFile
                  (#vfs st, mjPath, [SqliteVfs.ReadWrite, SqliteVfs.Create, SqliteVfs.MainJournal])
                val () =
                  (SqliteVfs.writeAt (mjf, Position.fromInt 0, mjData);
                   SqliteVfs.sync (mjf, SqliteVfs.SyncFull);
                   SqliteVfs.closeFile mjf)
                  handle ex =>
                    (SqliteVfs.closeFile mjf handle _ => ();
                     SqliteVfs.deleteFile (#vfs st, mjPath, false) handle _ => ();
                     raise ex)
                val () =
                  List.app (fn (d : db_entry) =>
                    SqlitePagerInternal.prepareMasterCommit (#pager d, mjPath)) writeEntries
                (* Atomic commit point: delete master journal *)
                val () = SqliteVfs.deleteFile (#vfs st, mjPath, true)
                val () =
                  List.app (fn (d : db_entry) =>
                    SqlitePagerInternal.finishMasterCommit (#pager d)) writeEntries
              in
                ()
              end
            else
              List.app (fn (d : db_entry) => SqlitePager.commit (#pager d)) writeEntries
      val () =
        List.app (fn (d : db_entry) =>
          if SqlitePagerInternal.inRead (#pager d) andalso not (SqlitePagerInternal.inWrite (#pager d)) then
            SqlitePager.endRead (#pager d)
          else ()) entries
      val () = #dirtyVtabs st := []
      val () =
        List.app (fn (_, vt : SqliteVtab.vtab) =>
          case #commitTx vt of SOME f => f () | NONE => ()) vtabs
      val () = (case !(#vtabTxHook st) of SOME h => h VtabCommit | NONE => ())
    in
      ()
    end

  fun rollbackAllPagers (st : db_state) : unit =
    let
      val vtabs = !(#dirtyVtabs st)
      val () = #dirtyVtabs st := []
    in
      List.app (fn (_, vt : SqliteVtab.vtab) =>
        (case #rollbackTx vt of SOME f => f () | NONE => ()) handle _ => ()) vtabs;
      (case !(#vtabTxHook st) of SOME h => (h VtabRollback handle _ => ()) | NONE => ());
      List.app (fn (d : db_entry) =>
        let val p = #pager d
        in
          if SqlitePagerInternal.inWrite p then (SqlitePager.rollback p handle SqlitePager.PagerError _ => ())
          else if SqlitePagerInternal.inRead p then (SqlitePager.endRead p handle SqlitePager.PagerError _ => ())
          else ()
        end) (allOpenEntries st);
      refreshAllCatalogs st
    end

  fun ensureDbWrite (st : db_state, d : db_entry) : unit =
    let
      val p = #pager d
    in
      if SqlitePagerInternal.inWrite p then ()
      else
        (SqlitePager.beginWrite p;
         (* If inside user savepoints, open matching savepoints on newly-written pager *)
         List.app (fn (sp : user_savepoint) =>
           let val spId = SqlitePager.savepoint p
           in #pagerSps sp := (d, spId) :: !(#pagerSps sp)
           end) (List.rev (!(#userSavepoints st))))
    end

  fun beginTx (st : db_state, kind : Q.tx_kind) : unit =
    if !(#inExplicitBegin st) orelse not (List.null (!(#userSavepoints st))) then
      raise DmlError "cannot start a transaction within a transaction"
    else
      (#inExplicitBegin st := true;
       (case !(#vtabTxHook st) of SOME h => h VtabBegin | NONE => ());
       List.app (fn (_, vt : SqliteVtab.vtab) =>
         case #beginTx vt of SOME f => f () | NONE => ()) (!(#dirtyVtabs st));
       case kind of
         Q.TxDeferred => ()
       | Q.TxImmediate => ensureDbWrite (st, #main st)
       | Q.TxExclusive => ensureDbWrite (st, #main st))

  fun commitTx (st : db_state) : unit =
    if not (!(#inExplicitBegin st)) andalso List.null (!(#userSavepoints st)) then
      raise DmlError "cannot commit - no transaction is active"
    else
      let
        val () = checkNoDeferredFkLeft st
        val () = commitAllWritePagers st
      in
        #userSavepoints st := [];
        #inExplicitBegin st := false;
        #txDefFkCount st := 0;
        #stmtImmFkCount st := 0;
        #deferForeignKeys st := false
      end

  fun rollbackTx (st : db_state, spOpt : string option) : unit =
    case spOpt of
      NONE =>
        if not (!(#inExplicitBegin st)) andalso List.null (!(#userSavepoints st)) then
          raise DmlError "cannot rollback - no transaction is active"
        else
          (rollbackAllPagers st;
           #userSavepoints st := [];
           #inExplicitBegin st := false;
           #txDefFkCount st := 0;
           #stmtImmFkCount st := 0;
           #deferForeignKeys st := false)
    | SOME spName =>
        let
          val k = norm spName
          fun findSp (xs, acc) =
            case xs of
              [] => raise DmlError ("no such savepoint: " ^ spName)
            | (sp : user_savepoint) :: rest =>
                if norm (#name sp) = k then (List.rev acc, sp, rest)
                else findSp (rest, sp :: acc)
          val (newer, target, older) = findSp (!(#userSavepoints st), [])
          val _ = newer
        in
          List.app (fn (d : db_entry, spId) =>
            if SqlitePagerInternal.inWrite (#pager d) then
              SqlitePager.rollbackToSavepoint (#pager d, spId)
            else ()) (!(#pagerSps target));
          List.app (fn (_, vt : SqliteVtab.vtab) =>
            case #rollbackTo vt of SOME f => f (#vtabSpId target) | NONE => ()) (!(#dirtyVtabs st));
          (case !(#vtabTxHook st) of SOME h => h (VtabRollbackTo (#vtabSpId target)) | NONE => ());
          #userSavepoints st := target :: older;
          #txDefFkCount st := #savedTxDefFkCount target;
          refreshAllCatalogs st
        end

  fun savepointTx (st : db_state, spName : string) : unit =
    let
      val sid = !(#nextVtabSpId st)
      val () = #nextVtabSpId st := sid + 1
      val spList =
        List.foldl (fn (d : db_entry, acc) =>
          if SqlitePagerInternal.inWrite (#pager d) then
            (d, SqlitePager.savepoint (#pager d)) :: acc
          else acc) [] (allOpenEntries st)
      val () =
        List.app (fn (_, vt : SqliteVtab.vtab) =>
          case #savepoint vt of SOME f => f sid | NONE => ()) (!(#dirtyVtabs st))
      val () = (case !(#vtabTxHook st) of SOME h => h (VtabSavepoint sid) | NONE => ())
      val sp : user_savepoint =
        {name = spName,
         pagerSps = ref spList,
         vtabSpId = sid,
         savedTxDefFkCount = !(#txDefFkCount st)}
    in
      #userSavepoints st := sp :: !(#userSavepoints st)
    end

  fun releaseSavepointTx (st : db_state, spName : string) : unit =
    let
      val k = norm spName
      fun splitAt (xs, dropped) =
        case xs of
          [] => raise DmlError ("no such savepoint: " ^ spName)
        | (sp : user_savepoint) :: rest =>
            if norm (#name sp) = k then (sp :: dropped, rest)
            else splitAt (rest, sp :: dropped)
      val (releasedList, remaining) = splitAt (!(#userSavepoints st), [])
    in
      if List.null remaining andalso not (!(#inExplicitBegin st)) andalso !(#stmtDepth st) = 0 then
        (checkNoDeferredFkLeft st;
         commitAllWritePagers st;
         #userSavepoints st := [];
         #txDefFkCount st := 0;
         #stmtImmFkCount st := 0;
         #deferForeignKeys st := false)
      else
        (List.app (fn (sp : user_savepoint) =>
           (List.app (fn (d : db_entry, spId) =>
              if SqlitePagerInternal.inWrite (#pager d) then
                SqlitePager.releaseSavepoint (#pager d, spId)
              else ()) (!(#pagerSps sp));
            List.app (fn (_, vt : SqliteVtab.vtab) =>
              case #release vt of SOME f => f (#vtabSpId sp) | NONE => ()) (!(#dirtyVtabs st));
            (case !(#vtabTxHook st) of SOME h => h (VtabRelease (#vtabSpId sp)) | NONE => ()))) releasedList;
         #userSavepoints st := remaining)
    end

  (* Statement-level automatic savepoint wrapper *)
  fun withStmtSavepoint (st : db_state, isOutermost : bool, f : unit -> 'a) : 'a =
    if not isOutermost then f ()
    else
      let
        val prevStmtDepth = !(#stmtDepth st)
        val wasAutoCommit =
          not (!(#inExplicitBegin st)) andalso List.null (!(#userSavepoints st)) andalso prevStmtDepth = 0
        val savedDefFk = !(#txDefFkCount st)
        val savedImmFk = !(#stmtImmFkCount st)
        val stmtSpName = "\000__sqlite_stmt_sp_" ^ Int.toString prevStmtDepth
        val () = #stmtDepth st := prevStmtDepth + 1
        val () =
          if wasAutoCommit then ()
          else savepointTx (st, stmtSpName)
        val () = #stmtImmFkCount st := 0
        fun rollbackStmt () =
          if wasAutoCommit then
            (rollbackAllPagers st;
             #txDefFkCount st := 0;
             #stmtImmFkCount st := 0;
             #deferForeignKeys st := false;
             #stmtDepth st := prevStmtDepth)
          else
            (rollbackTx (st, SOME stmtSpName) handle DmlError _ => ();
             releaseSavepointTx (st, stmtSpName) handle DmlError _ => ();
             #txDefFkCount st := savedDefFk;
             #stmtImmFkCount st := savedImmFk;
             #stmtDepth st := prevStmtDepth)
        fun releaseStmt () =
          if wasAutoCommit then
            (checkNoDeferredFkLeft st;
             commitAllWritePagers st;
             #txDefFkCount st := 0;
             #stmtImmFkCount st := 0;
             #deferForeignKeys st := false;
             #stmtDepth st := prevStmtDepth)
          else
            (releaseSavepointTx (st, stmtSpName) handle DmlError _ => ();
             #stmtImmFkCount st := savedImmFk;
             #stmtDepth st := prevStmtDepth)
        fun keepPartialStmt () =
          if wasAutoCommit then
            (commitAllWritePagers st handle _ => ();
             #txDefFkCount st := 0;
             #stmtImmFkCount st := 0;
             #deferForeignKeys st := false;
             #stmtDepth st := prevStmtDepth)
          else
            (releaseSavepointTx (st, stmtSpName) handle DmlError _ => ();
             #stmtImmFkCount st := savedImmFk;
             #stmtDepth st := prevStmtDepth)
      in
        let
          val res = f ()
          val () =
            if !(#stmtImmFkCount st) > 0 then
              raise DmlError "FOREIGN KEY constraint failed"
            else ()
          val () = releaseStmt ()
        in
          res
        end
        handle ex as DmlRollbackError msg =>
                 (rollbackAllPagers st;
                  #userSavepoints st := [];
                  #inExplicitBegin st := false;
                  #txDefFkCount st := 0;
                  #stmtImmFkCount st := 0;
                  #deferForeignKeys st := false;
                  #stmtDepth st := 0;
                  raise DmlError msg)
             | ex as DmlFailError msg =>
                 (keepPartialStmt ();
                  raise DmlError msg)
             | ex =>
                 (rollbackStmt ();
                  raise ex)
      end

  (* ====================================================================== *)
  (* Low-level Table / Index Row Read, Encode, Write, Delete                *)
  (* ====================================================================== *)

  fun resolveTarget (st : db_state, schemaOpt : string option, name : string)
      : db_entry * S.table_info option * S.view_info option =
    case schemaOpt of
      SOME s =>
        let
          val d =
            if norm s = "temp" then getOrCreateTempDb st
            else
              case findDbEntry (st, s) of
                SOME e => e
              | NONE => raise DmlError ("no such database: " ^ s)
          val cat = refreshEntryCatalog d
        in
          case S.findTable (cat, name) of
            SOME tbl => (d, SOME tbl, NONE)
          | NONE =>
              case S.findView (cat, name) of
                SOME vw => (d, NONE, SOME vw)
              | NONE => raise DmlError ("no such table: " ^ s ^ "." ^ name)
        end
    | NONE =>
        let
          fun search [] = raise DmlError ("no such table: " ^ name)
            | search (d :: rest) =
                let val cat = refreshEntryCatalog d
                in
                  case S.findTable (cat, name) of
                    SOME tbl => (d, SOME tbl, NONE)
                  | NONE =>
                      case S.findView (cat, name) of
                        SOME vw => (d, NONE, SOME vw)
                      | NONE => search rest
                end
        in
          search (searchOrderEntries st)
        end

  fun encodeTablePayload (d : db_entry, tbl : S.table_info, fullRowVals : SqliteValue.value list)
      : Word8Vector.vector =
    let
      val hdr = SqlitePager.dbHeader (#pager d)
      val enc = #textEncoding hdr
    in
      if #withoutRowid tbl then
        let
          val order = S.withoutRowidStorageOrder tbl
          val fullVec = Vector.fromList fullRowVals
          val vals = List.map (fn i => Vector.sub (fullVec, i)) order
        in
          SqliteFormat.encodeRecord (enc, vals)
        end
      else
        let
          val physIndices = S.physicalColIndices tbl
          fun build (cols, vs, physList, i, acc) =
            case (cols, vs, physList) of
              ([], _, _) => List.rev acc
            | (_ :: cr, v :: vr, NONE :: pr) =>
                build (cr, vr, pr, i + 1, acc)
            | (_ :: cr, v :: vr, SOME _ :: pr) =>
                let
                  val storedV =
                    if #integerPkCol tbl = SOME i then SqliteValue.Null
                    else v
                in
                  build (cr, vr, pr, i + 1, storedV :: acc)
                end
            | _ => List.rev acc
          val physVals = build (#columns tbl, fullRowVals, physIndices, 0, [])
        in
          SqliteFormat.encodeRecord (enc, physVals)
        end
    end

  fun fetchRowByIdent (st : db_state, d : db_entry, tbl : S.table_info, ident : row_ident)
      : (Int64.int option * SqliteValue.value list) option =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
    in
      case ident of
        RowidKey rid =>
          let
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            val res =
              case SqliteBtree.seekRowid (cur, rid) of
                SqliteBtree.Exact =>
                  SOME (SOME rid, evalFullRowFromBtree (st, d, tbl, SOME rid, SqliteBtree.currentRecord cur))
              | _ => NONE
            val () = SqliteBtree.closeCursor cur
          in
            res
          end
      | PkKey pkVals =>
          let
            val pkIdx =
              case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
                SOME ix => ix
              | NONE => raise DmlError "WITHOUT ROWID missing PK"
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
               cmp = SOME (S.indexKeyCmp (tbl, pkIdx, getColl)), writable = false}
            val res =
              case SqliteBtree.seekIndex (cur, pkVals) of
                SqliteBtree.Exact =>
                  SOME (NONE, evalFullRowFromBtree (st, d, tbl, NONE, SqliteBtree.currentRecord cur))
              | _ => NONE
            val () = SqliteBtree.closeCursor cur
          in
            res
          end
    end

  fun evalIndexEntry (hooks : SqliteExpr.eval_hooks, d : db_entry, tbl : S.table_info,
                      ix : S.index_info, fullRowVals : SqliteValue.value list,
                      rowidOpt : Int64.int option) : SqliteValue.value list option =
    let
      val rowEnv = SqliteExpr.tableRowEnv
        {schema = SOME (#schemaName d),
         table = NONE,
         tblInfo = tbl,
         rowVals = fullRowVals,
         rowid = rowidOpt,
         outer = NONE}
      val inPartial =
        case #partialWhere ix of
          NONE => true
        | SOME pw => SqliteExpr.isTrue hooks rowEnv pw
    in
      if not inPartial then NONE
      else
        let
          val fullVec = Vector.fromList fullRowVals
          val keyVals =
            List.map (fn (ic : S.index_col_info) =>
              case #colIdx ic of
                SOME ci => Vector.sub (fullVec, ci)
              | NONE =>
                  case #expr ic of
                    SOME e => SqliteExpr.eval hooks rowEnv e
                  | NONE => SqliteValue.Null) (#cols ix)
          val tail =
            if #withoutRowid tbl then
              List.map (fn (pkCi, _, _) => Vector.sub (fullVec, pkCi)) (S.tablePrimaryKeyCols tbl)
            else
              [SqliteValue.Int (Option.valOf rowidOpt)]
        in
          SOME (keyVals @ tail)
        end
    end

  fun deleteIndexEntriesForRow (st : db_state, hooks : SqliteExpr.eval_hooks, d : db_entry,
                                tbl : S.table_info, fullRowVals : SqliteValue.value list,
                                rowidOpt : Int64.int option) : unit =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
    in
      List.app (fn (ix : S.index_info) =>
        if #withoutRowid tbl andalso #isPrimaryKey ix then ()
        else
          case evalIndexEntry (hooks, d, tbl, ix, fullRowVals, rowidOpt) of
            NONE => ()
          | SOME entry =>
              let
                val cmp = S.indexKeyCmp (tbl, ix, getColl)
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                   cmp = SOME cmp, writable = true}
              in
                (case SqliteBtree.seekIndex (cur, entry) of
                   SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
                 | _ => ());
                SqliteBtree.closeCursor cur
              end) (#indexes tbl)
    end

  fun insertIndexEntriesForRow (st : db_state, hooks : SqliteExpr.eval_hooks, d : db_entry,
                                tbl : S.table_info, fullRowVals : SqliteValue.value list,
                                rowidOpt : Int64.int option) : unit =
    let
      val bt = #btree d
      val hdr = SqlitePager.dbHeader (#pager d)
      val enc = #textEncoding hdr
      val getColl = fn nm => getCollationFn (st, nm)
    in
      List.app (fn (ix : S.index_info) =>
        if #withoutRowid tbl andalso #isPrimaryKey ix then ()
        else
          case evalIndexEntry (hooks, d, tbl, ix, fullRowVals, rowidOpt) of
            NONE => ()
          | SOME entry =>
              let
                val cmp = S.indexKeyCmp (tbl, ix, getColl)
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                   cmp = SOME cmp, writable = true}
                val payload = SqliteFormat.encodeRecord (enc, entry)
              in
                SqliteBtree.insertIndex (cur, entry, payload);
                SqliteBtree.closeCursor cur
              end) (#indexes tbl)
    end

  fun deletePhysicalRow (st : db_state, hooks : SqliteExpr.eval_hooks, d : db_entry,
                         tbl : S.table_info, rowidOpt : Int64.int option,
                         fullRowVals : SqliteValue.value list) : unit =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
    in
      deleteIndexEntriesForRow (st, hooks, d, tbl, fullRowVals, rowidOpt);
      if #withoutRowid tbl then
        let
          val pkIdx =
            case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
              SOME ix => ix
            | NONE => raise DmlError "WITHOUT ROWID missing PK"
          val fullVec = Vector.fromList fullRowVals
          val pkVals = List.map (fn (ci, _, _) => Vector.sub (fullVec, ci)) (S.tablePrimaryKeyCols tbl)
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
             cmp = SOME (S.indexKeyCmp (tbl, pkIdx, getColl)), writable = true}
        in
          (case SqliteBtree.seekIndex (cur, pkVals) of
             SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
           | _ => ());
          SqliteBtree.closeCursor cur
        end
      else
        let
          val rid = Option.valOf rowidOpt
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
             cmp = NONE, writable = true}
        in
          (case SqliteBtree.seekRowid (cur, rid) of
             SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
           | _ => ());
          SqliteBtree.closeCursor cur
        end
    end

  fun writePhysicalRow (st : db_state, hooks : SqliteExpr.eval_hooks, d : db_entry,
                        tbl : S.table_info, rowidOpt : Int64.int option,
                        fullRowVals : SqliteValue.value list) : unit =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
      val payload = encodeTablePayload (d, tbl, fullRowVals)
    in
      if #withoutRowid tbl then
        let
          val pkIdx =
            case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
              SOME ix => ix
            | NONE => raise DmlError "WITHOUT ROWID missing PK"
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
             cmp = SOME (S.indexKeyCmp (tbl, pkIdx, getColl)), writable = true}
          val order = S.withoutRowidStorageOrder tbl
          val fullVec = Vector.fromList fullRowVals
          val storVals = List.map (fn i => Vector.sub (fullVec, i)) order
        in
          SqliteBtree.insertIndex (cur, storVals, payload);
          SqliteBtree.closeCursor cur
        end
      else
        let
          val rid = Option.valOf rowidOpt
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
             cmp = NONE, writable = true}
        in
          SqliteBtree.insertTable (cur, rid, payload);
          SqliteBtree.closeCursor cur
        end;
      insertIndexEntriesForRow (st, hooks, d, tbl, fullRowVals, rowidOpt)
    end

  (* ====================================================================== *)
  (* Conflict & Constraint Helpers                                          *)
  (* ====================================================================== *)

  fun raiseConflictError (act : Q.conflict_action, msg : string) : 'a =
    case act of
      Q.OnRollback => raise DmlRollbackError msg
    | Q.OnFail => raise DmlFailError msg
    | _ => raise DmlError msg

  fun findColumnIdxOrRowid (tbl : S.table_info, colName : string) : int option =
    case S.findColumnIdx (tbl, colName) of
      SOME i => SOME i
    | NONE =>
        if P.isRowidName colName andalso not (#withoutRowid tbl) then SOME ~1
        else NONE

  fun coerceIntegerPkVal (v : SqliteValue.value) : Int64.int =
    let
      val v' = SqliteValue.applyAffinity (SqliteValue.AffinityInteger, v)
    in
      case v' of
        SqliteValue.Int i => i
      | _ => raise DmlError "datatype mismatch"
    end

  fun allocateNewRowid (st : db_state, d : db_entry, tbl : S.table_info) : Int64.int =
    let
      val bt = #btree d
      val cat = !(#catalog d)
      val cur = SqliteBtree.openCursor
        {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
         cmp = NONE, writable = false}
      val maxTblRid : Int64.int =
        if SqliteBtree.last cur then SqliteBtree.currentRowid cur else 0
      val () = SqliteBtree.closeCursor cur
      val maxInt = Option.valOf Int64.maxInt
    in
      if #autoIncrement tbl then
        let
          val seqOpt = SqliteCatalogOps.getSequenceSeq (bt, cat, #name tbl)
          val prevMax = Int64.max (maxTblRid, Option.getOpt (seqOpt, 0))
        in
          if prevMax >= maxInt then
            raise DmlError "database or disk is full"
          else
            let
              val nextRid = prevMax + 1
              val cat' = SqliteCatalogOps.setSequenceSeq (bt, cat, #name tbl, nextRid)
            in
              #catalog d := cat';
              nextRid
            end
        end
      else
        if maxTblRid < maxInt then
          if maxTblRid < 0 then 1 else maxTblRid + 1
        else
          (* Table hit maxInt: probe candidate rowids *)
          let
            val wcur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
               cmp = NONE, writable = false}
            fun probe (n : int) : Int64.int =
              if n <= 0 then (SqliteBtree.closeCursor wcur; raise DmlError "database or disk is full")
              else
                let
                  val rnd = SqliteVfs.randomBytes (#vfs st, 8)
                  val cand = Int64.fromLarge (Binary.getI64BE (rnd, 0))
                  val candPos = if cand <= 0 then (if cand = Option.valOf Int64.minInt then 1 else ~cand + 1) else cand
                in
                  case SqliteBtree.seekRowid (wcur, candPos) of
                    SqliteBtree.Exact => probe (n - 1)
                  | _ => (SqliteBtree.closeCursor wcur; candPos)
                end
          in
            probe 100
          end
    end

  fun maybeUpdateAutoincrementOnExplicit (d : db_entry, tbl : S.table_info, rid : Int64.int) : unit =
    if not (#autoIncrement tbl) then ()
    else
      let
        val bt = #btree d
        val cat = !(#catalog d)
        val seqOpt = SqliteCatalogOps.getSequenceSeq (bt, cat, #name tbl)
        val curMax = Option.getOpt (seqOpt, 0)
      in
        if rid > curMax orelse not (Option.isSome seqOpt) then
          let
            val newSeq = Int64.max (curMax, rid)
            val cat' = SqliteCatalogOps.setSequenceSeq (bt, cat, #name tbl, newSeq)
          in
            #catalog d := cat'
          end
        else ()
      end

  fun makeNonStrictTable (tbl : S.table_info) : S.table_info =
    if not (#strict tbl) then tbl
    else
      {name = #name tbl,
       rootPage = #rootPage tbl,
       columns = #columns tbl,
       integerPkCol = #integerPkCol tbl,
       autoIncrement = #autoIncrement tbl,
       withoutRowid = #withoutRowid tbl,
       strict = false,
       checkExprs = #checkExprs tbl,
       foreignKeys = #foreignKeys tbl,
       indexes = #indexes tbl,
       virtualModule = #virtualModule tbl,
       sql = #sql tbl}

  fun evalAffinitiesAndGenerated (hooks : SqliteExpr.eval_hooks,
                                  tbl : S.table_info,
                                  rowidOpt : Int64.int option,
                                  rawVals : SqliteValue.value list) : SqliteValue.value list =
    let
      val cols = #columns tbl
      (* 1. Coerce non-generated columns *)
      val baseVals0 =
        ListPair.map (fn (c : S.column_info, v : SqliteValue.value) =>
          case #generated c of
            SOME _ => SqliteValue.Null
          | NONE =>
              if #strict tbl then
                (SqliteExpr.checkStrictValue (c, v)
                 handle SqliteExpr.ExprError m => raise DmlError m)
              else
                SqliteValue.applyAffinity (#affinity c, v)) (cols, rawVals)
      (* 2. Sync integerPkCol before generated columns so generated exprs see the IPK *)
      val baseVals =
        case (#integerPkCol tbl, rowidOpt) of
          (SOME pkCi, SOME rid) =>
            SqliteUtil.listReplaceAt (baseVals0, pkCi, fn _ => SqliteValue.Int rid)
        | _ => baseVals0
      (* 3. Compute generated columns (STORED & VIRTUAL); C SQLite skips STRICT checks on generated cols *)
      val hasGen = List.exists (fn (c : S.column_info) => Option.isSome (#generated c)) cols
    in
      if hasGen then
        SqliteExpr.evalGeneratedColumns hooks (makeNonStrictTable tbl, rowidOpt, baseVals)
        handle SqliteExpr.ExprError m => raise DmlError m
      else baseVals
    end

  fun applyColumnAffinitiesAndChecks (st : db_state, hooks : SqliteExpr.eval_hooks,
                                      tbl : S.table_info, rowidOpt : Int64.int option,
                                      rawVals : SqliteValue.value list,
                                      conflictAct : Q.conflict_action)
      : SqliteValue.value list option =
    let
      val cols = #columns tbl
      val hasGen = List.exists (fn (c : S.column_info) => Option.isSome (#generated c)) cols
      val fullVals = evalAffinitiesAndGenerated (hooks, tbl, rowidOpt, rawVals)
      (* 4. Check NOT NULL constraints *)
      val nullFailOpt =
        List.find (fn (c : S.column_info, v : SqliteValue.value) =>
          #notNull c andalso SqliteValue.isNull v)
          (ListPair.zip (cols, fullVals))
      val resolvedValsOpt : SqliteValue.value list option =
        case nullFailOpt of
          NONE => SOME fullVals
        | SOME (badCol, _) =>
            case conflictAct of
              Q.OnIgnore => NONE
            | Q.OnReplace =>
                (* In SQLite, REPLACE on NOT NULL uses column DEFAULT if non-null *)
                let
                  val fixed0 =
                    ListPair.map (fn (c : S.column_info, v : SqliteValue.value) =>
                      if #notNull c andalso SqliteValue.isNull v then
                        (case #generated c of
                           SOME _ => SqliteValue.Null
                         | NONE =>
                             let
                               val rawDef = SqliteExpr.evalDefaultExpr hooks (#defaultExpr c)
                               val dv =
                                 if #strict tbl then
                                   (SqliteExpr.checkStrictValue (c, rawDef)
                                    handle SqliteExpr.ExprError m => raise DmlError m)
                                 else
                                   SqliteValue.applyAffinity (#affinity c, rawDef)
                             in
                               if SqliteValue.isNull dv then
                                 raise DmlError ("NOT NULL constraint failed: " ^ #name tbl ^ "." ^ #name c)
                               else dv
                             end)
                      else v) (cols, fullVals)
                  val fixed =
                    if hasGen then
                      let
                        val recomputed =
                          SqliteExpr.evalGeneratedColumns hooks (makeNonStrictTable tbl, rowidOpt, fixed0)
                          handle SqliteExpr.ExprError m => raise DmlError m
                      in
                        case List.find (fn (c : S.column_info, v : SqliteValue.value) =>
                               #notNull c andalso SqliteValue.isNull v) (ListPair.zip (cols, recomputed)) of
                          SOME (gc, _) =>
                            raise DmlError ("NOT NULL constraint failed: " ^ #name tbl ^ "." ^ #name gc)
                        | NONE => recomputed
                      end
                    else fixed0
                in
                  SOME fixed
                end
            | _ => raiseConflictError (conflictAct, "NOT NULL constraint failed: " ^ #name tbl ^ "." ^ #name badCol)
    in
      case resolvedValsOpt of
        NONE => NONE
      | SOME finalVals =>
          if !(#ignoreCheckConstraints st) orelse List.null (#checkExprs tbl) then
            SOME finalVals
          else
            let
              val ok =
                SqliteExpr.evalCheckConstraints hooks (tbl, rowidOpt, finalVals)
                handle SqliteExpr.ExprError m => raise DmlError m
            in
              if ok then SOME finalVals
              else
                case conflictAct of
                  Q.OnIgnore => NONE
                | Q.OnReplace => raise DmlError ("CHECK constraint failed")
                | _ => raiseConflictError (conflictAct, "CHECK constraint failed")
            end
    end

  (* Conflict detection on rowid/PK & UNIQUE indexes *)
  datatype conflict_hit =
      HitRowid of Int64.int
    | HitWithoutRowidPk of SqliteValue.value list
    | HitUniqueIndex of {index : S.index_info, existingIdent : row_ident}

  fun detectUniqueConflicts (st : db_state, hooks : SqliteExpr.eval_hooks, d : db_entry,
                             tbl : S.table_info, rowidOpt : Int64.int option,
                             fullVals : SqliteValue.value list,
                             excludeIdentOpt : row_ident option) : conflict_hit list =
    let
      val bt = #btree d
      val getColl = fn nm => getCollationFn (st, nm)
      val hitsRev = ref []
      fun isExcluded (ident : row_ident) : bool =
        case (excludeIdentOpt, ident) of
          (SOME (RowidKey r1), RowidKey r2) => r1 = r2
        | (SOME (PkKey p1), PkKey p2) =>
            let
              val pkIdx = Option.valOf (List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl))
              val cmp = S.indexKeyCmp (tbl, pkIdx, getColl)
            in
              cmp (p1, p2) = EQUAL
            end
        | _ => false
      (* 1. Primary key / rowid *)
      val () =
        if #withoutRowid tbl then
          let
            val pkIdx = Option.valOf (List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl))
            val fullVec = Vector.fromList fullVals
            val pkVals = List.map (fn (ci, _, _) => Vector.sub (fullVec, ci)) (S.tablePrimaryKeyCols tbl)
            val ident = PkKey pkVals
          in
            if isExcluded ident then ()
            else
              let
                val cmp = S.indexKeyCmp (tbl, pkIdx, getColl)
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree,
                   cmp = SOME cmp, writable = false}
                val dup = (SqliteBtree.seekIndex (cur, pkVals) = SqliteBtree.Exact)
                val () = SqliteBtree.closeCursor cur
              in
                if dup then hitsRev := HitWithoutRowidPk pkVals :: !hitsRev else ()
              end
          end
        else
          let
            val rid = Option.valOf rowidOpt
            val ident = RowidKey rid
          in
            if isExcluded ident then ()
            else
              let
                val cur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree,
                   cmp = NONE, writable = false}
                val dup = (SqliteBtree.seekRowid (cur, rid) = SqliteBtree.Exact)
                val () = SqliteBtree.closeCursor cur
              in
                if dup then hitsRev := HitRowid rid :: !hitsRev else ()
              end
          end
      (* 2. Secondary UNIQUE indexes *)
      val () =
        List.app (fn (ix : S.index_info) =>
          if not (#unique ix) orelse (#withoutRowid tbl andalso #isPrimaryKey ix) then ()
          else
            case evalIndexEntry (hooks, d, tbl, ix, fullVals, rowidOpt) of
              NONE => ()
            | SOME fullEntry =>
                let
                  val k = List.length (#cols ix)
                  val keyPrefix = List.take (fullEntry, k)
                in
                  if List.exists SqliteValue.isNull keyPrefix then ()
                  else
                    let
                      val cmp = makePrefixProbeCmp (tbl, ix, getColl, k)
                      val cur = SqliteBtree.openCursor
                        {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree,
                         cmp = SOME cmp, writable = false}
                      val matchOpt =
                        case SqliteBtree.seekIndex (cur, keyPrefix) of
                          SqliteBtree.Exact =>
                            let
                              val recVals = SqliteBtree.currentRecord cur
                              val ident =
                                if #withoutRowid tbl then PkKey (List.drop (recVals, k))
                                else
                                case SqliteUtil.listNthOpt (recVals, k) of
                                  SOME (SqliteValue.Int r) => RowidKey r
                                | _ => raise DmlError "corrupt index rowid"
                            in
                              if isExcluded ident then NONE else SOME ident
                            end
                        | _ => NONE
                      val () = SqliteBtree.closeCursor cur
                    in
                      case matchOpt of
                        SOME ident =>
                          hitsRev := HitUniqueIndex {index = ix, existingIdent = ident} :: !hitsRev
                      | NONE => ()
                    end
                end) (#indexes tbl)
    in
      List.rev (!hitsRev)
    end

  fun conflictHitIdent (hit : conflict_hit) : row_ident =
    case hit of
      HitRowid r => RowidKey r
    | HitWithoutRowidPk pk => PkKey pk
    | HitUniqueIndex {existingIdent, ...} => existingIdent

  fun conflictHitMessage (tbl : S.table_info, hit : conflict_hit) : string =
    let
      val colVec = Vector.fromList (#columns tbl)
    in
      case hit of
        HitRowid _ =>
          (case #integerPkCol tbl of
             SOME i => "UNIQUE constraint failed: " ^ #name tbl ^ "." ^ #name (Vector.sub (colVec, i))
           | NONE => "UNIQUE constraint failed: " ^ #name tbl ^ ".rowid")
      | HitWithoutRowidPk _ =>
          let
            val pkNames = List.map (fn (ci, _, _) => #name tbl ^ "." ^ #name (Vector.sub (colVec, ci)))
                            (S.tablePrimaryKeyCols tbl)
          in
            "UNIQUE constraint failed: " ^ String.concatWith ", " pkNames
          end
      | HitUniqueIndex {index, ...} =>
          let
            val colNames = List.map (fn (ic : S.index_col_info) =>
              case #colIdx ic of
                SOME ci => #name tbl ^ "." ^ #name (Vector.sub (colVec, ci))
              | NONE => #name index) (#cols index)
          in
            "UNIQUE constraint failed: " ^ String.concatWith ", " colNames
          end
    end

  (* ====================================================================== *)
  (* RETURNING Projection                                                   *)
  (* ====================================================================== *)

  fun returningColumnNames (tbl : S.table_info, returning : Q.result_column list) : string list =
    let
      val visCols = List.filter (fn (c : S.column_info) => not (#hidden c)) (#columns tbl)
      fun expand rc =
        case rc of
          Q.ResAll => List.map #name visCols
        | Q.ResTableAll _ => List.map #name visCols
        | Q.ResExpr (_, SOME al) => [al]
        | Q.ResExpr (Q.EColumn {column, ...}, NONE) => [column]
        | Q.ResExpr (e, NONE) => [Pretty.render 80 (Q.prettyExpr e)]
    in
      List.concat (List.map expand returning)
    end

  fun evalReturningRow (hooks : SqliteExpr.eval_hooks, d : db_entry, tbl : S.table_info,
                        tableAliasOpt : string option, returning : Q.result_column list,
                        rowidOpt : Int64.int option, rowVals : SqliteValue.value list,
                        outerEnv : SqliteExpr.env option) : SqliteValue.value vector =
    let
      val visIdxs =
        let
          fun loop ([], _, acc) = List.rev acc
            | loop ((c : S.column_info) :: rest, i, acc) =
                if #hidden c then loop (rest, i + 1, acc)
                else loop (rest, i + 1, i :: acc)
        in
          loop (#columns tbl, 0, [])
        end
      val env = SqliteExpr.tableRowEnv
        {schema = SOME (#schemaName d),
         table = tableAliasOpt,
         tblInfo = tbl,
         rowVals = rowVals,
         rowid = rowidOpt,
         outer = outerEnv}
      val rowVec = Vector.fromList rowVals
      fun evalOne rc =
        case rc of
          Q.ResAll => List.map (fn i => Vector.sub (rowVec, i)) visIdxs
        | Q.ResTableAll t =>
            let val matchT =
                  norm t = norm (#name tbl) orelse
                  (case tableAliasOpt of SOME a => norm t = norm a | NONE => false)
            in
              if matchT then List.map (fn i => Vector.sub (rowVec, i)) visIdxs
              else raise DmlError ("no such table: " ^ t)
            end
        | Q.ResExpr (e, _) => [SqliteExpr.eval hooks env e]
    in
      Vector.fromList (List.concat (List.map evalOne returning))
    end

  (* ====================================================================== *)
  (* Foreign Key Enforcement & Trigger + DML Recursive Core                 *)
  (* ====================================================================== *)

  fun buildTriggerEnv (d : db_entry, tbl : S.table_info,
                       oldOpt : (Int64.int option * SqliteValue.value list) option,
                       newOpt : (Int64.int option * SqliteValue.value list) option,
                       caseSensLike : bool) : SqliteExpr.env =
    let
      val oldEnvOpt =
        Option.map (fn (rOpt, vs) =>
          SqliteExpr.tableRowEnv
            {schema = NONE, table = SOME "OLD", tblInfo = tbl,
             rowVals = vs, rowid = rOpt, outer = NONE}) oldOpt
      val newEnvOpt =
        Option.map (fn (rOpt, vs) =>
          SqliteExpr.tableRowEnv
            {schema = NONE, table = SOME "NEW", tblInfo = tbl,
             rowVals = vs, rowid = rOpt, outer = NONE}) newOpt
      val _ = d
      fun lookupIn (cr : SqliteExpr.col_ref, target : string) =
        let
          val envOpt = if target = "old" then oldEnvOpt else newEnvOpt
        in
          case envOpt of
            NONE => NONE
          | SOME (SqliteExpr.Env e) => #lookupCol e cr
        end
      fun lookupAffIn (cr : SqliteExpr.col_ref, target : string) =
        let val envOpt = if target = "old" then oldEnvOpt else newEnvOpt
        in
          case envOpt of
            NONE => NONE
          | SOME (SqliteExpr.Env e) => #lookupAffinity e cr
        end
      fun lookupCollIn (cr : SqliteExpr.col_ref, target : string) =
        let val envOpt = if target = "old" then oldEnvOpt else newEnvOpt
        in
          case envOpt of
            NONE => NONE
          | SOME (SqliteExpr.Env e) => #lookupCollation e cr
        end
    in
      SqliteExpr.Env
        {lookupCol = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                let val nt = norm t
                in
                  if nt = "old" orelse nt = "new" then lookupIn (cr, nt)
                  else NONE
                end
            | NONE => NONE),
         lookupAffinity = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                let val nt = norm t
                in
                  if nt = "old" orelse nt = "new" then lookupAffIn (cr, nt)
                  else NONE
                end
            | NONE => NONE),
         lookupCollation = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                let val nt = norm t
                in
                  if nt = "old" orelse nt = "new" then lookupCollIn (cr, nt)
                  else NONE
                end
            | NONE => NONE),
         caseSensitiveLike = caseSensLike,
         outer = NONE}
    end

  fun buildViewTriggerEnv (vw : S.view_info, colNames : string list,
                           oldOpt : SqliteValue.value list option,
                           newOpt : SqliteValue.value list option,
                           caseSensLike : bool) : SqliteExpr.env =
    let
      val _ = vw
      val oldEnvOpt =
        Option.map (fn vs =>
          SqliteExpr.simpleRowEnv
            {table = SOME "OLD", cols = ListPair.zip (colNames, vs), outer = NONE}) oldOpt
      val newEnvOpt =
        Option.map (fn vs =>
          SqliteExpr.simpleRowEnv
            {table = SOME "NEW", cols = ListPair.zip (colNames, vs), outer = NONE}) newOpt
    in
      SqliteExpr.Env
        {lookupCol = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                let
                  val nt = norm t
                  val envOpt = if nt = "old" then oldEnvOpt else if nt = "new" then newEnvOpt else NONE
                in
                  case envOpt of
                    SOME (SqliteExpr.Env e) => #lookupCol e cr
                  | NONE => NONE
                end
            | NONE => NONE),
         lookupAffinity = fn _ => NONE,
         lookupCollation = fn _ => NONE,
         caseSensitiveLike = caseSensLike,
         outer = NONE}
    end

  fun triggerMatchesEvent (tr : S.trigger_info, timing : Q.trigger_timing,
                           evKind : string, updatedColsOpt : string list option) : bool =
    #timing tr = timing andalso
    (case (evKind, #event tr) of
       ("insert", Q.TrigInsert) => true
     | ("delete", Q.TrigDelete) => true
     | ("update", Q.TrigUpdate NONE) => true
     | ("update", Q.TrigUpdate (SOME trigCols)) =>
         (case updatedColsOpt of
            NONE => true
          | SOME updCols =>
              List.exists (fn tc =>
                List.exists (fn uc => norm tc = norm uc) updCols) trigCols)
     | _ => false)

  fun isFkDeferred (st : db_state, fk : S.foreign_key_info) : bool =
    !(#deferForeignKeys st) orelse (#deferrable fk andalso #initiallyDeferred fk)

  (* Adjust FK counters for child row insertion / deletion *)
  fun checkChildRowFksExcept (st : db_state, d : db_entry, tbl : S.table_info,
                              vals : SqliteValue.value list, skipFkIdOpt : int option,
                              isInsert : bool) : unit =
    if not (!(#foreignKeys st)) orelse List.null (#foreignKeys tbl) then ()
    else
      let
        val cat = !(#catalog d)
      in
        List.app (fn (fk : S.foreign_key_info) =>
          if skipFkIdOpt = SOME (#id fk) then ()
          else
            let
              val pTbl =
                case S.findTable (cat, #table fk) of
                  SOME pt => pt
                | NONE => raise DmlError ("no such table: " ^ #table fk)
              val fCols = resolveChildKeyCols (tbl, fk)
              val pCols = resolveParentKeyCols (pTbl, fk)
              val () =
                if List.length fCols <> List.length pCols then
                  raise DmlError ("foreign key mismatch - \"" ^ #name tbl ^ "\" referencing \"" ^ #table fk ^ "\"")
                else ()
              val valsVec = Vector.fromList vals
              val keyVals = List.map (fn ci => Vector.sub (valsVec, ci)) fCols
            in
              if parentKeyExists (st, d, pTbl, pCols, keyVals) then ()
              else if isFkDeferred (st, fk) then
                #txDefFkCount st :=
                  (if isInsert then !(#txDefFkCount st) + 1
                   else Int.max (0, !(#txDefFkCount st) - 1))
              else
                #stmtImmFkCount st :=
                  (if isInsert then !(#stmtImmFkCount st) + 1
                   else Int.max (0, !(#stmtImmFkCount st) - 1))
            end) (#foreignKeys tbl)
      end

  fun checkChildRowFks (st : db_state, d : db_entry, tbl : S.table_info,
                        vals : SqliteValue.value list, isInsert : bool) : unit =
    checkChildRowFksExcept (st, d, tbl, vals, NONE, isInsert)

  (* Find all (childTbl, fk) in `d` referencing `parentTbl` *)
  fun findReferencingFks (cat : S.catalog, parentTbl : S.table_info)
      : (S.table_info * S.foreign_key_info) list =
    let
      val pNorm = norm (#name parentTbl)
    in
      List.foldr (fn (childTbl : S.table_info, acc) =>
        List.foldr (fn (fk : S.foreign_key_info, a) =>
          if norm (#table fk) = pNorm then (childTbl, fk) :: a else a) acc (#foreignKeys childTbl))
        [] (S.tables cat)
    end

  fun notifyUpdateHook (st : db_state, kind : string, d : db_entry, tbl : S.table_info,
                        rowidOpt : Int64.int option) : unit =
    case !(#updateHook st) of
      NONE => ()
    | SOME f =>
        f {kind = kind,
           dbName = #schemaName d,
           tableName = #name tbl,
           rowid = Option.getOpt (rowidOpt, 0)}

  fun rowIdentOfRow (tbl : S.table_info, rowidOpt : Int64.int option, vals : SqliteValue.value list) : row_ident =
    if #withoutRowid tbl then
      let val v = Vector.fromList vals
      in PkKey (List.map (fn (ci, _, _) => Vector.sub (v, ci)) (S.tablePrimaryKeyCols tbl))
      end
    else RowidKey (Option.valOf rowidOpt)

  fun rowIdentEq (st : db_state, tbl : S.table_info, a : row_ident, b : row_ident) : bool =
    case (a, b) of
      (RowidKey r1, RowidKey r2) => r1 = r2
    | (PkKey p1, PkKey p2) =>
        (case List.find (fn (ix : S.index_info) => #isPrimaryKey ix) (#indexes tbl) of
           SOME pkIdx =>
             S.indexKeyCmp (tbl, pkIdx, fn nm => getCollationFn (st, nm)) (p1, p2) = EQUAL
         | NONE =>
             List.length p1 = List.length p2 andalso
             ListPair.all (fn (x, y) => SqliteValue.compare (x, y) = EQUAL) (p1, p2))
    | _ => false

  fun formatExprForMatch (e : Q.expr) : string =
    Q.formatStmt (Q.SSelect (Q.SelectStmt
      {recursive = false, ctes = [], head = Q.SelectCore
        {distinct = false, columns = [Q.ResExpr (e, NONE)], from = NONE,
         whereExpr = NONE, groupBy = [], having = NONE, windows = []},
       compounds = [], orderBy = [], limit = NONE}))

  (* Mutual recursion for DML, triggers, and FK cascades *)
  fun runSelectPlan (st : db_state, sel : Q.select_stmt, outerEnv : SqliteExpr.env option,
                     bindValues : SqliteValue.value vector, namedParams : int StringMap.map)
      : string list * SqliteValue.value vector list =
    let
      val mainCat = refreshEntryCatalog (#main st)
      val pCtx : P.plan_ctx =
        {catalog = mainCat,
         catalogLookup = SOME (lookupCatalog st),
         stat1 = [],
         vtabBestIndex = !(#vtabBestIndex st)}
      val compiled = SqlitePlanInternal.compileSelect {ctx = pCtx, query = sel}
      val compiledRec = SqlitePlanInternal.compiledPlan compiled
      val effHooks = makeExecHooksForDml (st, outerEnv, bindValues, namedParams)
      val eCtx : SqliteExec.exec_ctx =
        {btree = #btree (#main st),
         btreeLookup = SOME (lookupBtree st),
         catalog = mainCat,
         catalogLookup = SOME (lookupCatalog st),
         vtabLookup = !(#vtabLookup st),
         vtabRegistry = !(#vtabRegistry st),
         bindValues = bindValues,
         namedParams = namedParams,
         exprHooks = effHooks,
         mkAggregate = !(#mkAggregate st),
         mkAggregateWithSubtypes = !(#mkAggregateWithSubtypes st),
         progressCheck = !(#progressCheck st),
         caseSensitiveLike = !(#caseSensitiveLike st),
         maxSortRows = !(#maxSortRows st)}
      val cteStore = ref StringMap.empty
      val cur = SqliteExec.openOp (eCtx, outerEnv, cteStore, #rootOp compiledRec)
      fun collect acc =
        case #step cur () of
          NONE => List.rev acc
        | SOME r => collect (r :: acc)
      val rows = collect [] handle ex => (#close cur (); raise ex)
      val () = #close cur ()
    in
      (SqlitePlanInternal.columnNames compiled, rows)
    end

  and fireTriggers (st : db_state, d : db_entry, tableName : string,
                    timing : Q.trigger_timing, evKind : string,
                    updatedColsOpt : string list option,
                    trigEnv : SqliteExpr.env,
                    triggerDepth : int, activeTriggers : string list,
                    bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : unit =
    let
      val cat = refreshEntryCatalog d
      (* C SQLite fires triggers in reverse creation order *)
      val trigs = List.rev (S.triggersFor (cat, tableName))
      val hooks = makeExecHooksForDml (st, SOME trigEnv, bindValues, namedParams)
      fun runOne (tr : S.trigger_info) : unit =
        if not (triggerMatchesEvent (tr, timing, evKind, updatedColsOpt)) then ()
        else if not (!(#recursiveTriggers st)) andalso
                List.exists (fn nm => norm nm = norm (#name tr)) activeTriggers then ()
        else if triggerDepth >= !(#maxTriggerDepth st) then
          raise DmlError "too many levels of trigger recursion"
        else
          let
            val whenOk =
              case #whenExpr tr of
                NONE => true
              | SOME w => SqliteExpr.isTrue hooks trigEnv w
          in
            if not whenOk then ()
            else
              let
                val nextActive = #name tr :: activeTriggers
                val nextDepth = triggerDepth + 1
                fun execBodyStmt bs =
                  case bs of
                    Q.SSelect sel =>
                      ignore (runSelectPlan (st, sel, SOME trigEnv, bindValues, namedParams))
                  | Q.SInsert _ =>
                      ignore (execDmlRec (st, bs, SOME trigEnv, nextDepth, nextActive, bindValues, namedParams))
                  | Q.SUpdate _ =>
                      ignore (execDmlRec (st, bs, SOME trigEnv, nextDepth, nextActive, bindValues, namedParams))
                  | Q.SDelete _ =>
                      ignore (execDmlRec (st, bs, SOME trigEnv, nextDepth, nextActive, bindValues, namedParams))
                  | _ => raise DmlError "unsupported statement in trigger body"
              in
                List.app execBodyStmt (#body tr)
              end
          end
    in
      (List.app runOne trigs)
      handle SqliteExpr.RaiseError {action, message} =>
        case action of
          NONE => raise TriggerIgnoreRow
        | SOME Q.OnIgnore => raise TriggerIgnoreRow
        | SOME Q.OnRollback => raise DmlRollbackError message
        | SOME Q.OnFail => raise DmlFailError message
        | SOME _ => raise DmlError message
    end

  and applyFkChildUpdate (st : db_state, d : db_entry, childTbl : S.table_info,
                          fk : S.foreign_key_info, ident : row_ident,
                          cRidOpt : Int64.int option, cOldVals : SqliteValue.value list,
                          fCols : int list, newRaw : SqliteValue.value list,
                          actionLabel : string, hooks : SqliteExpr.eval_hooks,
                          triggerDepth : int, activeTriggers : string list,
                          bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : unit =
    let
      val () =
        if triggerDepth >= !(#maxTriggerDepth st) then
          raise DmlError "too many levels of trigger recursion"
        else ()
      val childColVec = Vector.fromList (#columns childTbl)
      val updatedColNames = List.map (fn fc => #name (Vector.sub (childColVec, fc))) fCols
      val newRidOpt =
        case #integerPkCol childTbl of
          SOME pkCi =>
            if List.exists (fn fc => fc = pkCi) fCols then
              (case SqliteUtil.listNthOpt (newRaw, pkCi) of
                 SOME v =>
                   if SqliteValue.isNull v then SOME (allocateNewRowid (st, d, childTbl))
                   else SOME (coerceIntegerPkVal v)
               | NONE => cRidOpt)
            else cRidOpt
        | NONE => cRidOpt
      val newVals =
        case applyColumnAffinitiesAndChecks (st, hooks, childTbl, newRidOpt, newRaw, Q.OnAbort) of
          SOME vs => vs
        | NONE => raise DmlError ("constraint failed during " ^ actionLabel)
      val trigEnv = buildTriggerEnv (d, childTbl, SOME (cRidOpt, cOldVals),
                                     SOME (newRidOpt, newVals), !(#caseSensitiveLike st))
      val skipped =
        (fireTriggers (st, d, #name childTbl, Q.Before, "update", SOME updatedColNames, trigEnv,
                       triggerDepth + 1, activeTriggers, bindValues, namedParams);
         false)
        handle TriggerIgnoreRow => true
    in
      if skipped then
        if isFkDeferred (st, fk) then
          #txDefFkCount st := !(#txDefFkCount st) + 1
        else
          #stmtImmFkCount st := !(#stmtImmFkCount st) + 1
      else
        case fetchRowByIdent (st, d, childTbl, ident) of
          NONE => ()
        | SOME (curRidOpt, curOldVals) =>
            let
              val hits = detectUniqueConflicts (st, hooks, d, childTbl, newRidOpt, newVals, SOME ident)
              val () =
                case hits of
                  h :: _ => raise DmlError (conflictHitMessage (childTbl, h))
                | [] => ()
              val newIdent = rowIdentOfRow (childTbl, newRidOpt, newVals)
            in
              checkChildRowFksExcept (st, d, childTbl, curOldVals, SOME (#id fk), false);
              deletePhysicalRow (st, hooks, d, childTbl, curRidOpt, curOldVals);
              resolveDeferredParentOnInsert (st, d, childTbl, newVals);
              resolveImmParentOnInsert (st, d, childTbl, newVals);
              writePhysicalRow (st, hooks, d, childTbl, newRidOpt, newVals);
              checkChildRowFks (st, d, childTbl, newVals, true);
              notifyUpdateHook (st, "update", d, childTbl, newRidOpt);
              enforceParentUpdateFks (st, d, childTbl, curOldVals, newVals, SOME newIdent, hooks,
                                      triggerDepth + 1, activeTriggers, bindValues, namedParams);
              let
                val afterEnv = buildTriggerEnv (d, childTbl, SOME (curRidOpt, curOldVals),
                                                SOME (newRidOpt, newVals), !(#caseSensitiveLike st))
              in
                (fireTriggers (st, d, #name childTbl, Q.After, "update", SOME updatedColNames, afterEnv,
                               triggerDepth + 1, activeTriggers, bindValues, namedParams))
                handle TriggerIgnoreRow => ()
              end
            end
    end

  (* Cascade delete / update on parent changes *)
  and enforceParentDeleteFks (st : db_state, d : db_entry, parentTbl : S.table_info,
                              oldParentVals : SqliteValue.value list,
                              hooks : SqliteExpr.eval_hooks,
                              triggerDepth : int, activeTriggers : string list,
                              bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : unit =
    if not (!(#foreignKeys st)) then ()
    else
      let
        val cat = !(#catalog d)
        val refs = findReferencingFks (cat, parentTbl)
        val oldParentVec = Vector.fromList oldParentVals
      in
        List.app (fn (childTbl : S.table_info, fk : S.foreign_key_info) =>
          let
            val pCols = resolveParentKeyCols (parentTbl, fk)
            val fCols = resolveChildKeyCols (childTbl, fk)
            val oldPKeyVals = List.map (fn pci => Vector.sub (oldParentVec, pci)) pCols
            val childColVec = Vector.fromList (#columns childTbl)
            val nChildCols = Vector.length childColVec
            val matches = findMatchingChildRows (st, d, childTbl, fCols, parentTbl, pCols, oldPKeyVals)
          in
            if List.null matches then ()
            else
              (* Check if another row in parentTbl STILL has the same key (possible on non-PK unique? Rare, or self) *)
              if parentKeyExists (st, d, parentTbl, pCols, oldPKeyVals) then ()
              else
                case #onDelete fk of
                  Q.FkRestrict =>
                    if !(#deferForeignKeys st) then
                      #txDefFkCount st := !(#txDefFkCount st) + List.length matches
                    else
                      raise DmlError "FOREIGN KEY constraint failed"
                | Q.FkNoAction =>
                    if isFkDeferred (st, fk) then
                      #txDefFkCount st := !(#txDefFkCount st) + List.length matches
                    else
                      #stmtImmFkCount st := !(#stmtImmFkCount st) + List.length matches
                | Q.FkCascade =>
                    List.app (fn ident =>
                      case fetchRowByIdent (st, d, childTbl, ident) of
                        NONE => ()
                      | SOME (cRidOpt, cOldVals) =>
                          let
                            val () =
                              if triggerDepth >= !(#maxTriggerDepth st) then
                                raise DmlError "too many levels of trigger recursion"
                              else ()
                            val trigEnv = buildTriggerEnv (d, childTbl, SOME (cRidOpt, cOldVals), NONE,
                                                           !(#caseSensitiveLike st))
                            val skipped =
                              (fireTriggers (st, d, #name childTbl, Q.Before, "delete", NONE, trigEnv,
                                             triggerDepth + 1, activeTriggers, bindValues, namedParams);
                               false)
                              handle TriggerIgnoreRow => true
                          in
                            if skipped then
                              if isFkDeferred (st, fk) then
                                #txDefFkCount st := !(#txDefFkCount st) + 1
                              else
                                #stmtImmFkCount st := !(#stmtImmFkCount st) + 1
                            else
                              case fetchRowByIdent (st, d, childTbl, ident) of
                                NONE => ()
                              | SOME (curRidOpt, curOldVals) =>
                                  (checkChildRowFksExcept (st, d, childTbl, curOldVals, SOME (#id fk), false);
                                   deletePhysicalRow (st, hooks, d, childTbl, curRidOpt, curOldVals);
                                   notifyUpdateHook (st, "delete", d, childTbl, curRidOpt);
                                   enforceParentDeleteFks (st, d, childTbl, curOldVals, hooks,
                                                           triggerDepth + 1, activeTriggers, bindValues, namedParams);
                                   let
                                     val afterEnv = buildTriggerEnv (d, childTbl, SOME (curRidOpt, curOldVals), NONE,
                                                                     !(#caseSensitiveLike st))
                                   in
                                     (fireTriggers (st, d, #name childTbl, Q.After, "delete", NONE, afterEnv,
                                                    triggerDepth + 1, activeTriggers, bindValues, namedParams))
                                     handle TriggerIgnoreRow => ()
                                   end)
                          end)
                      matches
                | Q.FkSetNull =>
                    List.app (fn ident =>
                      case fetchRowByIdent (st, d, childTbl, ident) of
                        NONE => ()
                      | SOME (cRidOpt, cOldVals) =>
                          let
                            val cOldVec = Vector.fromList cOldVals
                            val newRaw =
                              List.tabulate (nChildCols, fn i =>
                                if List.exists (fn fc => fc = i) fCols then SqliteValue.Null
                                else Vector.sub (cOldVec, i))
                          in
                            applyFkChildUpdate
                              (st, d, childTbl, fk, ident, cRidOpt, cOldVals, fCols, newRaw,
                               "ON DELETE SET NULL", hooks, triggerDepth, activeTriggers, bindValues, namedParams)
                          end) matches
                | Q.FkSetDefault =>
                    List.app (fn ident =>
                      case fetchRowByIdent (st, d, childTbl, ident) of
                        NONE => ()
                      | SOME (cRidOpt, cOldVals) =>
                          let
                            val cOldVec = Vector.fromList cOldVals
                            val newRaw =
                              List.tabulate (nChildCols, fn i =>
                                if List.exists (fn fc => fc = i) fCols then
                                  SqliteExpr.evalDefaultExpr hooks (#defaultExpr (Vector.sub (childColVec, i)))
                                else Vector.sub (cOldVec, i))
                          in
                            applyFkChildUpdate
                              (st, d, childTbl, fk, ident, cRidOpt, cOldVals, fCols, newRaw,
                               "ON DELETE SET DEFAULT", hooks, triggerDepth, activeTriggers, bindValues, namedParams)
                          end) matches
          end) refs
      end

  and enforceParentUpdateFks (st : db_state, d : db_entry, parentTbl : S.table_info,
                              oldParentVals : SqliteValue.value list,
                              newParentVals : SqliteValue.value list,
                              selfIdentOpt : row_ident option,
                              hooks : SqliteExpr.eval_hooks,
                              triggerDepth : int, activeTriggers : string list,
                              bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : unit =
    if not (!(#foreignKeys st)) then ()
    else
      let
        val cat = !(#catalog d)
        val refs = findReferencingFks (cat, parentTbl)
        val oldParentVec = Vector.fromList oldParentVals
      in
        List.app (fn (childTbl : S.table_info, fk : S.foreign_key_info) =>
          let
            val pCols = resolveParentKeyCols (parentTbl, fk)
            val fCols = resolveChildKeyCols (childTbl, fk)
            val oldPKeyVals = List.map (fn pci => Vector.sub (oldParentVec, pci)) pCols
            val childColVec = Vector.fromList (#columns childTbl)
            val nChildCols = Vector.length childColVec
            val parentColVec = Vector.fromList (#columns parentTbl)
            val newParentVec = Vector.fromList newParentVals
            val newPKeyVals = List.map (fn pci => Vector.sub (newParentVec, pci)) pCols
            val keyChanged =
              not (ListPair.all (fn ((pci, ov), nv) =>
                let
                  val pCol = Vector.sub (parentColVec, pci)
                  val coll = getCollationFn (st, #collation pCol)
                in
                  not (SqliteValue.isNull ov) andalso not (SqliteValue.isNull nv) andalso
                  SqliteValue.compareWith coll (ov, nv) = EQUAL
                end) (ListPair.zip (pCols, oldPKeyVals), newPKeyVals))
          in
            if not keyChanged then ()
            else
              let
                val matches = findMatchingChildRows (st, d, childTbl, fCols, parentTbl, pCols, oldPKeyVals)
                fun nonSelfCount () =
                  case selfIdentOpt of
                    SOME sId =>
                      if norm (#name childTbl) = norm (#name parentTbl) then
                        List.length (List.filter (fn m => not (rowIdentEq (st, childTbl, m, sId))) matches)
                      else List.length matches
                  | NONE => List.length matches
              in
                if List.null matches then ()
                else if parentKeyExists (st, d, parentTbl, pCols, oldPKeyVals) then ()
                else
                  case #onUpdate fk of
                    Q.FkRestrict =>
                      if !(#deferForeignKeys st) then
                        #txDefFkCount st := !(#txDefFkCount st) + nonSelfCount ()
                      else
                        raise DmlError "FOREIGN KEY constraint failed"
                  | Q.FkNoAction =>
                      if isFkDeferred (st, fk) then
                        #txDefFkCount st := !(#txDefFkCount st) + nonSelfCount ()
                      else
                        #stmtImmFkCount st := !(#stmtImmFkCount st) + nonSelfCount ()
                  | Q.FkCascade =>
                      let
                        val newPKeyVec = Vector.fromList newPKeyVals
                      in
                        List.app (fn ident =>
                          case fetchRowByIdent (st, d, childTbl, ident) of
                            NONE => ()
                          | SOME (cRidOpt, cOldVals) =>
                              let
                                val cOldVec = Vector.fromList cOldVals
                                fun mapCol i =
                                  let
                                    fun findPos ([], _) = NONE
                                      | findPos (fc :: fr, pos) =
                                          if fc = i then SOME pos else findPos (fr, pos + 1)
                                  in
                                    case findPos (fCols, 0) of
                                      SOME pos => Vector.sub (newPKeyVec, pos)
                                    | NONE => Vector.sub (cOldVec, i)
                                  end
                                val newRaw = List.tabulate (nChildCols, mapCol)
                              in
                                applyFkChildUpdate
                                  (st, d, childTbl, fk, ident, cRidOpt, cOldVals, fCols, newRaw,
                                   "ON UPDATE CASCADE", hooks, triggerDepth, activeTriggers, bindValues, namedParams)
                              end) matches
                      end
                  | Q.FkSetNull =>
                      List.app (fn ident =>
                        case fetchRowByIdent (st, d, childTbl, ident) of
                          NONE => ()
                        | SOME (cRidOpt, cOldVals) =>
                            let
                              val cOldVec = Vector.fromList cOldVals
                              val newRaw =
                                List.tabulate (nChildCols, fn i =>
                                  if List.exists (fn fc => fc = i) fCols then SqliteValue.Null
                                  else Vector.sub (cOldVec, i))
                            in
                              applyFkChildUpdate
                                (st, d, childTbl, fk, ident, cRidOpt, cOldVals, fCols, newRaw,
                                 "ON UPDATE SET NULL", hooks, triggerDepth, activeTriggers, bindValues, namedParams)
                            end) matches
                  | Q.FkSetDefault =>
                      List.app (fn ident =>
                        case fetchRowByIdent (st, d, childTbl, ident) of
                          NONE => ()
                        | SOME (cRidOpt, cOldVals) =>
                            let
                              val cOldVec = Vector.fromList cOldVals
                              val newRaw =
                                List.tabulate (nChildCols, fn i =>
                                  if List.exists (fn fc => fc = i) fCols then
                                    SqliteExpr.evalDefaultExpr hooks (#defaultExpr (Vector.sub (childColVec, i)))
                                  else Vector.sub (cOldVec, i))
                            in
                              applyFkChildUpdate
                                (st, d, childTbl, fk, ident, cRidOpt, cOldVals, fCols, newRaw,
                                 "ON UPDATE SET DEFAULT", hooks, triggerDepth, activeTriggers, bindValues, namedParams)
                            end) matches
              end
          end) refs
      end

  and resolveDeferredParentOnInsert (st : db_state, d : db_entry, parentTbl : S.table_info,
                                     newParentVals : SqliteValue.value list) : unit =
    if not (!(#foreignKeys st)) orelse !(#txDefFkCount st) <= 0 then ()
    else
      let
        val cat = !(#catalog d)
        val refs = findReferencingFks (cat, parentTbl)
        val newParentVec = Vector.fromList newParentVals
      in
        List.app (fn (childTbl : S.table_info, fk : S.foreign_key_info) =>
          if not (isFkDeferred (st, fk)) then ()
          else
            let
              val pCols = resolveParentKeyCols (parentTbl, fk)
              val fCols = resolveChildKeyCols (childTbl, fk)
              val pKeyVals = List.map (fn pci => Vector.sub (newParentVec, pci)) pCols
            in
              if parentKeyExists (st, d, parentTbl, pCols, pKeyVals) then ()
              else
                let
                  val matches = findMatchingChildRows (st, d, childTbl, fCols, parentTbl, pCols, pKeyVals)
                in
                  #txDefFkCount st := Int.max (0, !(#txDefFkCount st) - List.length matches)
                end
            end) refs
      end

  and resolveImmParentOnInsert (st : db_state, d : db_entry, parentTbl : S.table_info,
                                newParentVals : SqliteValue.value list) : unit =
    if not (!(#foreignKeys st)) orelse !(#stmtImmFkCount st) <= 0 then ()
    else
      let
        val cat = !(#catalog d)
        val refs = findReferencingFks (cat, parentTbl)
        val newParentVec = Vector.fromList newParentVals
      in
        List.app (fn (childTbl : S.table_info, fk : S.foreign_key_info) =>
          if isFkDeferred (st, fk) then ()
          else
            let
              val pCols = resolveParentKeyCols (parentTbl, fk)
              val fCols = resolveChildKeyCols (childTbl, fk)
              val pKeyVals = List.map (fn pci => Vector.sub (newParentVec, pci)) pCols
            in
              if parentKeyExists (st, d, parentTbl, pCols, pKeyVals) then ()
              else
                let
                  val matches = findMatchingChildRows (st, d, childTbl, fCols, parentTbl, pCols, pKeyVals)
                in
                  #stmtImmFkCount st := Int.max (0, !(#stmtImmFkCount st) - List.length matches)
                end
            end) refs
      end

  (* ====================================================================== *)
  (* UPSERT Target Matching & Single-Row Update                             *)
  (* ====================================================================== *)

  and conflictTargetMatches (st : db_state, tbl : S.table_info,
                             Q.Upsert {targetCols, targetWhere, ...},
                             hit : conflict_hit) : bool =
    let
      val colVec = Vector.fromList (#columns tbl)
      fun stripCollate (Q.ECollate (inner, c)) = (inner, SOME c)
        | stripCollate e = (e, NONE)
      fun termMatchesIndexCol (Q.OrderTerm {expr, ...}, ic : S.index_col_info) : bool =
        let
          val (base, explColl) = stripCollate expr
          val collOk =
            case explColl of
              NONE => true
            | SOME ec => Ascii.toUpper ec = Ascii.toUpper (#collation ic)
        in
          collOk andalso
          case (#colIdx ic, base) of
            (SOME ci, Q.EColumn {column, ...}) =>
              norm (#name (Vector.sub (colVec, ci))) = norm column
          | (NONE, _) =>
              (case #expr ic of
                 SOME ixE => Q.formatStmt (Q.SSelect (Q.SelectStmt
                   {recursive=false, ctes=[], head=Q.SelectCore
                     {distinct=false, columns=[Q.ResExpr (base, NONE)], from=NONE,
                      whereExpr=NONE, groupBy=[], having=NONE, windows=[]},
                    compounds=[], orderBy=[], limit=NONE})) =
                   Q.formatStmt (Q.SSelect (Q.SelectStmt
                   {recursive=false, ctes=[], head=Q.SelectCore
                     {distinct=false, columns=[Q.ResExpr (ixE, NONE)], from=NONE,
                      whereExpr=NONE, groupBy=[], having=NONE, windows=[]},
                    compounds=[], orderBy=[], limit=NONE}))
               | NONE => false)
          | _ => false
        end
    in
      case targetCols of
        NONE => true (* conflict target omitted: matches any *)
      | SOME tTerms =>
          case hit of
            HitRowid _ =>
              (case (#integerPkCol tbl, tTerms) of
                 (SOME pkCi, [Q.OrderTerm {expr = Q.EColumn {column, ...}, ...}]) =>
                   not (Option.isSome targetWhere) andalso
                   (norm column = norm (#name (Vector.sub (colVec, pkCi))) orelse P.isRowidName column)
               | (SOME pkCi, [Q.OrderTerm {expr = Q.ECollate (Q.EColumn {column, ...}, _), ...}]) =>
                   not (Option.isSome targetWhere) andalso
                   (norm column = norm (#name (Vector.sub (colVec, pkCi))) orelse P.isRowidName column)
               | _ => false)
          | HitWithoutRowidPk _ =>
              let
                val pkCols = S.tablePrimaryKeyCols tbl
              in
                not (Option.isSome targetWhere) andalso
                List.length tTerms = List.length pkCols andalso
                List.all (fn (ci, _, _) =>
                  let val cname = norm (#name (Vector.sub (colVec, ci)))
                  in
                    List.exists (fn Q.OrderTerm {expr, ...} =>
                      case #1 (stripCollate expr) of
                        Q.EColumn {column, ...} => norm column = cname
                      | _ => false) tTerms
                  end) pkCols
              end
          | HitUniqueIndex {index, ...} =>
              let
                val ixCols = #cols index
                val partialOk =
                  case (#partialWhere index, targetWhere) of
                    (NONE, NONE) => true
                  | (SOME iw, SOME tw) => formatExprForMatch iw = formatExprForMatch tw
                  | (NONE, SOME _) => true (* SQLite allows extra WHERE on target *)
                  | (SOME _, NONE) => false
              in
                partialOk andalso
                List.length tTerms = List.length ixCols andalso
                List.all (fn ic => List.exists (fn t => termMatchesIndexCol (t, ic)) tTerms) ixCols
              end
    end

  and validateUpsertTargets (st : db_state, tbl : S.table_info, upserts : Q.upsert_clause list) : unit =
    List.app (fn u as Q.Upsert {targetCols, ...} =>
      case targetCols of
        NONE => ()
      | SOME _ =>
          let
            val dummyHits =
              (case #integerPkCol tbl of SOME _ => [HitRowid 0] | NONE => []) @
              (if #withoutRowid tbl then [HitWithoutRowidPk []] else []) @
              List.mapPartial (fn (ix : S.index_info) =>
                if #unique ix andalso not (#withoutRowid tbl andalso #isPrimaryKey ix) then
                  SOME (HitUniqueIndex {index = ix, existingIdent = RowidKey 0})
                else NONE) (#indexes tbl)
          in
            if List.exists (fn h => conflictTargetMatches (st, tbl, u, h)) dummyHits then ()
            else raise DmlError "ON CONFLICT clause does not match any PRIMARY KEY or UNIQUE constraint"
          end) upserts

  and buildUpsertEnv (d : db_entry, tbl : S.table_info, aliasOpt : string option,
                      oldRowidOpt : Int64.int option, oldVals : SqliteValue.value list,
                      candRowidOpt : Int64.int option, newVals : SqliteValue.value list,
                      outerEnv : SqliteExpr.env option, caseSensLike : bool) : SqliteExpr.env =
    let
      val oldEnv as SqliteExpr.Env oldRec = SqliteExpr.tableRowEnv
        {schema = SOME (#schemaName d),
         table = aliasOpt,
         tblInfo = tbl,
         rowVals = oldVals,
         rowid = oldRowidOpt,
         outer = outerEnv}
      val newEnv as SqliteExpr.Env newRec = SqliteExpr.tableRowEnv
        {schema = NONE,
         table = SOME "excluded",
         tblInfo = tbl,
         rowVals = newVals,
         rowid = candRowidOpt,
         outer = NONE}
      val _ = oldEnv
      val _ = newEnv
    in
      SqliteExpr.Env
        {lookupCol = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                if norm t = "excluded" then #lookupCol newRec cr
                else #lookupCol oldRec cr
            | NONE => #lookupCol oldRec cr),
         lookupAffinity = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                if norm t = "excluded" then #lookupAffinity newRec cr
                else #lookupAffinity oldRec cr
            | NONE => #lookupAffinity oldRec cr),
         lookupCollation = fn cr as {schema = _, table, column = _} =>
           (case table of
              SOME t =>
                if norm t = "excluded" then #lookupCollation newRec cr
                else #lookupCollation oldRec cr
            | NONE => #lookupCollation oldRec cr),
         caseSensitiveLike = caseSensLike,
         outer = outerEnv}
    end

  and evalSetAssignments (hooks : SqliteExpr.eval_hooks, env : SqliteExpr.env,
                          tbl : S.table_info, sets : (string list * Q.expr) list,
                          baseVals : SqliteValue.value list, baseRowidOpt : Int64.int option)
      : Int64.int option * SqliteValue.value list * string list =
    let
      val colVec = Vector.fromList (#columns tbl)
      val nCols = Vector.length colVec
      val arr = Array.fromList baseVals
      val rowidRef = ref baseRowidOpt
      val updatedColNamesRev = ref []
      fun assignOne (colName : string, v : SqliteValue.value) : unit =
        case findColumnIdxOrRowid (tbl, colName) of
          NONE => raise DmlError ("no such column: " ^ colName)
        | SOME ~1 =>
            let val newRid = coerceIntegerPkVal v
            in rowidRef := SOME newRid;
               updatedColNamesRev := colName :: !updatedColNamesRev
            end
        | SOME ci =>
            let val c = Vector.sub (colVec, ci)
            in
              if Option.isSome (#generated c) then
                raise DmlError ("cannot UPDATE generated column \"" ^ #name c ^ "\"")
              else
                (Array.update (arr, ci, v);
                 if #integerPkCol tbl = SOME ci then
                   rowidRef := SOME (coerceIntegerPkVal v)
                 else ();
                 updatedColNamesRev := #name c :: !updatedColNamesRev)
            end
      val () =
        List.app (fn (colNames, rhs) =>
          case colNames of
            [cn] => assignOne (cn, SqliteExpr.eval hooks env rhs)
          | _ =>
              let
                val rhsVals =
                  case rhs of
                    Q.ETuple es =>
                      if List.length es <> List.length colNames then
                        raise DmlError ("row value misused")
                      else List.map (SqliteExpr.eval hooks env) es
                  | Q.ESubquery q =>
                      (case #evalSubquery hooks (q, env) of
                         [] => List.tabulate (List.length colNames, fn _ => SqliteValue.Null)
                       | r :: _ =>
                           if List.length r <> List.length colNames then
                             raise DmlError ("subquery returns wrong number of columns")
                           else r)
                  | _ => raise DmlError "row value misused"
              in
                ListPair.app assignOne (colNames, rhsVals)
              end) sets
      val outList = Array.foldr (op ::) [] arr
    in
      (!rowidRef, outList, List.rev (!updatedColNamesRev))
    end

  (* Execute a single-row physical update (used by UPDATE and UPSERT DO UPDATE) *)
  and applyRowUpdate (st : db_state, d : db_entry, tbl : S.table_info,
                      ident : row_ident, oldRowidOpt : Int64.int option, oldVals : SqliteValue.value list,
                      newRowidOpt0 : Int64.int option, newRawVals : SqliteValue.value list,
                      updatedCols : string list, conflictAct : Q.conflict_action,
                      hooks : SqliteExpr.eval_hooks, outerEnv : SqliteExpr.env option,
                      triggerDepth : int, activeTriggers : string list,
                      bindValues : SqliteValue.value vector, namedParams : int StringMap.map,
                      returning : Q.result_column list, tableAliasOpt : string option)
      : (bool * SqliteValue.value vector option) =
    let
      val _ = outerEnv
      val newVals0 =
        case applyColumnAffinitiesAndChecks (st, hooks, tbl, newRowidOpt0, newRawVals, conflictAct) of
          NONE => NONE
        | SOME vs => SOME vs
    in
      case newVals0 of
        NONE => (false, NONE)
      | SOME candNewVals =>
          let
            val trigEnv = buildTriggerEnv (d, tbl, SOME (oldRowidOpt, oldVals),
                                           SOME (newRowidOpt0, candNewVals), !(#caseSensitiveLike st))
            val skipped =
              (fireTriggers (st, d, #name tbl, Q.Before, "update", SOME updatedCols, trigEnv,
                             triggerDepth, activeTriggers, bindValues, namedParams);
               false)
              handle TriggerIgnoreRow => true
          in
            if skipped then (false, NONE)
            else
              (* Re-fetch row in case BEFORE UPDATE trigger deleted/modified it *)
              case fetchRowByIdent (st, d, tbl, ident) of
                NONE => (false, NONE)
              | SOME (curOldRidOpt, curOldVals) =>
                  let
                    val hits = detectUniqueConflicts (st, hooks, d, tbl, newRowidOpt0, candNewVals, SOME ident)
                    val proceed =
                      if List.null hits then true
                      else
                        case conflictAct of
                          Q.OnIgnore => false
                        | Q.OnReplace =>
                            (List.app (fn h =>
                               let val cIdent = conflictHitIdent h
                               in
                                 case fetchRowByIdent (st, d, tbl, cIdent) of
                                   NONE => ()
                                 | SOME (rRidOpt, rVals) =>
                                     (if !(#recursiveTriggers st) then
                                        let val rTrigEnv = buildTriggerEnv (d, tbl, SOME (rRidOpt, rVals), NONE,
                                                                            !(#caseSensitiveLike st))
                                        in
                                          (fireTriggers (st, d, #name tbl, Q.Before, "delete", NONE, rTrigEnv,
                                                         triggerDepth, activeTriggers, bindValues, namedParams))
                                          handle TriggerIgnoreRow => ()
                                        end
                                      else ();
                                      checkChildRowFks (st, d, tbl, rVals, false);
                                      deletePhysicalRow (st, hooks, d, tbl, rRidOpt, rVals);
                                      enforceParentDeleteFks (st, d, tbl, rVals, hooks,
                                                              triggerDepth, activeTriggers, bindValues, namedParams);
                                      notifyUpdateHook (st, "delete", d, tbl, rRidOpt);
                                      if !(#recursiveTriggers st) then
                                        let val rTrigEnv = buildTriggerEnv (d, tbl, SOME (rRidOpt, rVals), NONE,
                                                                            !(#caseSensitiveLike st))
                                        in
                                          (fireTriggers (st, d, #name tbl, Q.After, "delete", NONE, rTrigEnv,
                                                         triggerDepth, activeTriggers, bindValues, namedParams))
                                          handle TriggerIgnoreRow => ()
                                        end
                                      else ())
                               end) hits;
                             true)
                        | _ => raiseConflictError (conflictAct, conflictHitMessage (tbl, List.hd hits))
                  in
                    if not proceed then (false, NONE)
                    else
                      let
                        val () = checkChildRowFks (st, d, tbl, curOldVals, false)
                        val () = deletePhysicalRow (st, hooks, d, tbl, curOldRidOpt, curOldVals)
                        val () = resolveDeferredParentOnInsert (st, d, tbl, candNewVals)
                        val () = resolveImmParentOnInsert (st, d, tbl, candNewVals)
                        val () = writePhysicalRow (st, hooks, d, tbl, newRowidOpt0, candNewVals)
                        val () =
                          case newRowidOpt0 of
                            SOME nr => maybeUpdateAutoincrementOnExplicit (d, tbl, nr)
                          | NONE => ()
                        val () = checkChildRowFks (st, d, tbl, candNewVals, true)
                        val newIdent = rowIdentOfRow (tbl, newRowidOpt0, candNewVals)
                        val () = enforceParentUpdateFks (st, d, tbl, curOldVals, candNewVals, SOME newIdent, hooks,
                                                         triggerDepth, activeTriggers, bindValues, namedParams)
                        val () = notifyUpdateHook (st, "update", d, tbl, newRowidOpt0)
                        val afterEnv = buildTriggerEnv (d, tbl, SOME (curOldRidOpt, curOldVals),
                                                        SOME (newRowidOpt0, candNewVals), !(#caseSensitiveLike st))
                        val () =
                          (fireTriggers (st, d, #name tbl, Q.After, "update", SOME updatedCols, afterEnv,
                                         triggerDepth, activeTriggers, bindValues, namedParams))
                          handle TriggerIgnoreRow => ()
                        val retRowOpt =
                          if List.null returning then NONE
                          else SOME (evalReturningRow (hooks, d, tbl, tableAliasOpt, returning,
                                                       newRowidOpt0, candNewVals, NONE))
                      in
                        (true, retRowOpt)
                      end
                  end
          end
    end

  (* ====================================================================== *)
  (* INSERT / UPDATE / DELETE Execution                                     *)
  (* ====================================================================== *)

  and execInsert (st : db_state,
                  {recursive, ctes, conflict, schema, table, alias, columns, source, upserts, returning},
                  outerEnv : SqliteExpr.env option,
                  triggerDepth : int, activeTriggers : string list,
                  bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : dml_result =
    let
      val conflictAct = Option.getOpt (conflict, Q.OnAbort)
      val (d, tblOpt, vwOpt) = resolveTarget (st, schema, table)
      val hooks = makeExecHooksForDml (st, outerEnv, bindValues, namedParams)
      fun wrapSourceWithCtes (sel : Q.select_stmt) : Q.select_stmt =
        if List.null ctes then sel
        else
          let val Q.SelectStmt r = sel
          in
            Q.SelectStmt
              {recursive = recursive orelse #recursive r,
               ctes = ctes @ #ctes r,
               head = #head r,
               compounds = #compounds r,
               orderBy = #orderBy r,
               limit = #limit r}
          end
    in
      case (tblOpt, vwOpt) of
        (NONE, SOME vw) =>
          let
            val () =
              if not (List.null returning) then
                raise DmlError ("cannot use RETURNING with INSTEAD OF triggers")
              else ()
            val cat = refreshEntryCatalog d
            val hasInstead = List.exists (fn (tr : S.trigger_info) =>
              triggerMatchesEvent (tr, Q.InsteadOf, "insert", NONE)) (S.triggersFor (cat, #name vw))
            val () =
              if not hasInstead then
                raise DmlError ("cannot modify " ^ #name vw ^ " because it is a view")
              else ()
            val (viewCols, _) = runSelectPlan (st, #query vw, outerEnv, bindValues, namedParams)
            val effViewCols = Option.getOpt (#colNames vw, viewCols)
            val srcRows =
              case source of
                NONE => [Vector.tabulate (List.length effViewCols, fn _ => SqliteValue.Null)]
              | SOME s => #2 (runSelectPlan (st, wrapSourceWithCtes s, outerEnv, bindValues, namedParams))
            val targetCols = Option.getOpt (columns, effViewCols)
            val insCount = ref (0 : Int64.int)
          in
            List.app (fn rowVec =>
              let
                val vals = Vector.foldr (op ::) [] rowVec
                val () =
                  if List.length vals <> List.length targetCols then
                    raise DmlError "wrong number of values in INSERT into view"
                  else ()
                val newVals =
                  List.map (fn vc =>
                    let
                      fun findV ([], _) = SqliteValue.Null
                        | findV (tc :: tr, v :: vr) = if norm tc = norm vc then v else findV (tr, vr)
                        | findV _ = SqliteValue.Null
                    in
                      findV (targetCols, vals)
                    end) effViewCols
                val trigEnv = buildViewTriggerEnv (vw, effViewCols, NONE, SOME newVals, !(#caseSensitiveLike st))
              in
                (fireTriggers (st, d, #name vw, Q.InsteadOf, "insert", NONE, trigEnv,
                               triggerDepth, activeTriggers, bindValues, namedParams);
                 insCount := !insCount + 1)
                handle TriggerIgnoreRow => ()
              end) srcRows;
            {colNames = [], rows = [], changes = !insCount, lastInsertRowid = !(#lastInsertRowid st)}
          end
      | (SOME tbl, NONE) =>
          (case #virtualModule tbl of
             SOME _ =>
               (case !(#vtabUpdate st) of
                  NONE => raise DmlError ("cannot modify virtual table " ^ #name tbl ^ " without vtab update hook")
                | SOME vUpd =>
                    let
                      val vTbl = resolveVtabTableInfo (st, tbl)
                      val allCols = #columns vTbl
                      val nAllCols = List.length allCols
                      val nonHiddenColIdxs =
                        let
                          fun go ([], _, acc) = List.rev acc
                            | go ((c : S.column_info) :: rest, i, acc) =
                                if #hidden c then go (rest, i + 1, acc)
                                else go (rest, i + 1, i :: acc)
                        in
                          go (allCols, 0, [])
                        end
                      val targetColIdxsOpt : int list option =
                        if nAllCols = 0 then NONE
                        else
                          SOME
                            (case columns of
                               NONE => nonHiddenColIdxs
                             | SOME colNames =>
                                 List.map (fn cn =>
                                   case findColumnIdxOrRowid (vTbl, cn) of
                                     NONE => raise DmlError ("table " ^ #name tbl ^ " has no column named " ^ cn)
                                   | SOME ci => ci) colNames)
                      val srcRows : SqliteValue.value list list =
                        case source of
                          NONE => [[]]
                        | SOME s =>
                            let
                              val (_, rs) = runSelectPlan (st, wrapSourceWithCtes s, outerEnv, bindValues, namedParams)
                            in
                              List.map (fn rv => Vector.foldr (op ::) [] rv) rs
                            end
                      val () = ensureDirtyVtabForTbl (st, d, tbl)
                      val insCount = ref (0 : Int64.int)
                      val () =
                        List.app (fn rowVals =>
                          let
                            val (rowidOpt, fullVals) =
                              case targetColIdxsOpt of
                                NONE =>
                                  (case source of
                                     NONE => (NONE, [])
                                   | SOME _ =>
                                       (case columns of
                                          NONE => (NONE, rowVals)
                                        | SOME cns =>
                                            if List.length rowVals <> List.length cns then
                                              raise DmlError ("table " ^ #name tbl ^ " has " ^
                                                              Int.toString (List.length cns) ^
                                                              " columns but " ^ Int.toString (List.length rowVals) ^
                                                              " values were supplied")
                                            else
                                              let
                                                val ridRef = ref NONE
                                                val restRev = ref []
                                              in
                                                ListPair.app (fn (cn, v) =>
                                                  if P.isRowidName cn then
                                                    (case v of
                                                       SqliteValue.Null => ()
                                                     | _ => ridRef := SOME (SqliteValue.toInt64 v))
                                                  else restRev := v :: !restRev) (cns, rowVals);
                                                (!ridRef, List.rev (!restRev))
                                              end))
                              | SOME targetColIdxs =>
                                  if not (Option.isSome source) then
                                    (NONE, List.tabulate (nAllCols, fn _ => SqliteValue.Null))
                                  else
                                    let
                                      val () =
                                        if List.length rowVals <> List.length targetColIdxs then
                                          raise DmlError ("table " ^ #name tbl ^ " has " ^
                                                          Int.toString (List.length targetColIdxs) ^
                                                          " columns but " ^ Int.toString (List.length rowVals) ^
                                                          " values were supplied")
                                        else ()
                                      val arr = Array.array (nAllCols, SqliteValue.Null)
                                      val ridRef = ref NONE
                                      val () =
                                        ListPair.app (fn (ci, v) =>
                                          if ci = ~1 then
                                            (case v of
                                               SqliteValue.Null => ()
                                             | _ => ridRef := SOME (SqliteValue.toInt64 v))
                                          else
                                            Array.update (arr, ci, v)) (targetColIdxs, rowVals)
                                      val outVals = Array.foldr (op ::) [] arr
                                    in
                                      (!ridRef, outVals)
                                    end
                            val newRid = vUpd (#schemaName d, tbl, SqliteVtab.VtabInsert {rowid = rowidOpt, values = fullVals})
                          in
                            if triggerDepth = 0 then #lastInsertRowid st := newRid else ();
                            notifyUpdateHook (st, "insert", d, tbl, SOME newRid);
                            insCount := !insCount + 1
                          end) srcRows
                    in
                      {colNames = [], rows = [], changes = !insCount, lastInsertRowid = !(#lastInsertRowid st)}
                    end)
           | NONE =>
               let
                 val () = ensureDbWrite (st, d)
                 val () = validateUpsertTargets (st, tbl, upserts)
                 val allCols = #columns tbl
                 val allColVec = Vector.fromList allCols
                 val nCols = Vector.length allColVec
                 (* Resolve target columns *)
                 val targetColIdxs : int list =
                   case columns of
                     NONE =>
                       let
                         fun nonGen ([], _, acc) = List.rev acc
                           | nonGen ((c : S.column_info) :: rest, i, acc) =
                               if Option.isSome (#generated c) orelse #hidden c then
                                 nonGen (rest, i + 1, acc)
                               else nonGen (rest, i + 1, i :: acc)
                       in
                         nonGen (allCols, 0, [])
                       end
                   | SOME colNames =>
                       List.map (fn cn =>
                         case findColumnIdxOrRowid (tbl, cn) of
                           NONE => raise DmlError ("table " ^ #name tbl ^ " has no column named " ^ cn)
                         | SOME ~1 => ~1
                         | SOME ci =>
                             let val c = Vector.sub (allColVec, ci)
                             in
                               if Option.isSome (#generated c) then
                                 raise DmlError ("cannot INSERT into generated column \"" ^ #name c ^ "\"")
                               else ci
                             end) colNames

                 (* Materialize source rows before mutating table *)
                 val srcRows : SqliteValue.value list list =
                   case source of
                     NONE => [[]]
                   | SOME s =>
                       let
                         val (_, rVecs) = runSelectPlan (st, wrapSourceWithCtes s, outerEnv, bindValues, namedParams)
                       in
                         List.map (Vector.foldr (op ::) []) rVecs
                       end

                 val () =
                   case source of
                     NONE => ()
                   | SOME _ =>
                       List.app (fn r =>
                         if List.length r <> List.length targetColIdxs then
                           raise DmlError (Int.toString (List.length targetColIdxs) ^
                                           " values for " ^ Int.toString (List.length r) ^ " columns")
                         else ()) srcRows

                 val retColNames = returningColumnNames (tbl, returning)
                 val retRowsRev = ref []
                 val insCount = ref (0 : Int64.int)

                 fun processRow (srcVals : SqliteValue.value list) : unit =
                   let
                     (* Build initial column array with DEFAULTs *)
                     val arr = Array.tabulate (nCols, fn i =>
                       let val c = Vector.sub (allColVec, i)
                       in
                         if Option.isSome (#generated c) then SqliteValue.Null
                         else SqliteExpr.evalDefaultExpr hooks (#defaultExpr c)
                       end)
                     val explicitRowidRef : Int64.int option ref = ref NONE
                     val () =
                       if List.null targetColIdxs andalso List.null srcVals then ()
                       else
                         ListPair.app (fn (ci, v) =>
                           if ci = ~1 then
                             (if SqliteValue.isNull v then ()
                              else explicitRowidRef := SOME (coerceIntegerPkVal v))
                           else
                             (Array.update (arr, ci, v);
                              if #integerPkCol tbl = SOME ci andalso not (SqliteValue.isNull v) then
                                explicitRowidRef := SOME (coerceIntegerPkVal v)
                              else ())) (targetColIdxs, srcVals)

                     (* Preliminary row for BEFORE triggers: apply affinity, STRICT checks & generated cols *)
                     val preRaw = Array.foldr (op ::) [] arr
                     val preTrigRowid =
                       if #withoutRowid tbl then NONE
                       else SOME (Option.getOpt (!explicitRowidRef, ~1))
                     val preTrigVals = evalAffinitiesAndGenerated (hooks, tbl, preTrigRowid, preRaw)
                     val trigNewEnv = buildTriggerEnv (d, tbl, NONE, SOME (preTrigRowid, preTrigVals),
                                                       !(#caseSensitiveLike st))
                     val skippedByTrig =
                       (fireTriggers (st, d, #name tbl, Q.Before, "insert", NONE, trigNewEnv,
                                      triggerDepth, activeTriggers, bindValues, namedParams);
                        false)
                       handle TriggerIgnoreRow => true
                   in
                     if skippedByTrig then ()
                     else
                       let
                         (* Assign rowid if rowid table *)
                         val rowidOpt : Int64.int option =
                           if #withoutRowid tbl then NONE
                           else
                             case !explicitRowidRef of
                               SOME r => SOME r
                             | NONE => SOME (allocateNewRowid (st, d, tbl))
                         val candOpt = applyColumnAffinitiesAndChecks
                           (st, hooks, tbl, rowidOpt, preRaw, conflictAct)
                       in
                         case candOpt of
                           NONE => ()
                         | SOME candVals =>
                             let
                               val hits = detectUniqueConflicts (st, hooks, d, tbl, rowidOpt, candVals, NONE)
                             in
                               if List.null hits then
                                 (resolveDeferredParentOnInsert (st, d, tbl, candVals);
                                  resolveImmParentOnInsert (st, d, tbl, candVals);
                                  writePhysicalRow (st, hooks, d, tbl, rowidOpt, candVals);
                                  (case rowidOpt of
                                     SOME rid =>
                                       (maybeUpdateAutoincrementOnExplicit (d, tbl, rid);
                                        if triggerDepth = 0 then #lastInsertRowid st := rid else ())
                                   | NONE => ());
                                  checkChildRowFks (st, d, tbl, candVals, true);
                                  notifyUpdateHook (st, "insert", d, tbl, rowidOpt);
                                  insCount := !insCount + 1;
                                  let
                                    val afterEnv = buildTriggerEnv (d, tbl, NONE, SOME (rowidOpt, candVals),
                                                                    !(#caseSensitiveLike st))
                                  in
                                    (fireTriggers (st, d, #name tbl, Q.After, "insert", NONE, afterEnv,
                                                   triggerDepth, activeTriggers, bindValues, namedParams))
                                    handle TriggerIgnoreRow => ()
                                  end;
                                  if not (List.null returning) then
                                    retRowsRev := evalReturningRow
                                      (hooks, d, tbl, alias, returning, rowidOpt, candVals, NONE) :: !retRowsRev
                                  else ())
                               else
                                 (* Check UPSERT clauses first against all conflicting constraints *)
                                 let
                                   val firstHit = List.hd hits
                                   fun findMatchedUpsert [] = NONE
                                     | findMatchedUpsert (u :: ur) =
                                         case List.find (fn h => conflictTargetMatches (st, tbl, u, h)) hits of
                                           SOME h => SOME (u, h)
                                         | NONE => findMatchedUpsert ur
                                 in
                                   case findMatchedUpsert upserts of
                                     SOME (Q.Upsert {doUpdate = NONE, ...}, _) => () (* DO NOTHING *)
                                   | SOME (Q.Upsert {doUpdate = SOME {sets, whereExpr}, ...}, matchedHit) =>
                                       let
                                         val existingIdent = conflictHitIdent matchedHit
                                       in
                                         case fetchRowByIdent (st, d, tbl, existingIdent) of
                                           NONE => ()
                                         | SOME (exRidOpt, exVals) =>
                                             let
                                               val uEnv = buildUpsertEnv
                                                 (d, tbl, alias, exRidOpt, exVals, rowidOpt, candVals, outerEnv,
                                                  !(#caseSensitiveLike st))
                                               val doIt =
                                                 case whereExpr of
                                                   NONE => true
                                                 | SOME w => SqliteExpr.isTrue hooks uEnv w
                                             in
                                               if not doIt then ()
                                               else
                                                 let
                                                   val (newRidOpt, updRaw, updCols) =
                                                     evalSetAssignments (hooks, uEnv, tbl, sets, exVals, exRidOpt)
                                                   val (didUpd, retOpt) = applyRowUpdate
                                                     (st, d, tbl, existingIdent, exRidOpt, exVals,
                                                      newRidOpt, updRaw, updCols, conflictAct,
                                                      hooks, outerEnv, triggerDepth, activeTriggers,
                                                      bindValues, namedParams, returning, alias)
                                                 in
                                                   if didUpd then insCount := !insCount + 1 else ();
                                                   case retOpt of
                                                     SOME rr => retRowsRev := rr :: !retRowsRev
                                                   | NONE => ()
                                                 end
                                             end
                                       end
                                   | NONE =>
                                       (case conflictAct of
                                          Q.OnIgnore => ()
                                        | Q.OnReplace =>
                                            (List.app (fn h =>
                                               let val cIdent = conflictHitIdent h
                                               in
                                                 case fetchRowByIdent (st, d, tbl, cIdent) of
                                                   NONE => ()
                                                 | SOME (rRidOpt, rVals) =>
                                                     (if !(#recursiveTriggers st) then
                                                        let val rTrigEnv = buildTriggerEnv (d, tbl, SOME (rRidOpt, rVals), NONE,
                                                                                            !(#caseSensitiveLike st))
                                                        in
                                                          (fireTriggers (st, d, #name tbl, Q.Before, "delete", NONE, rTrigEnv,
                                                                         triggerDepth, activeTriggers, bindValues, namedParams))
                                                          handle TriggerIgnoreRow => ()
                                                        end
                                                      else ();
                                                      checkChildRowFks (st, d, tbl, rVals, false);
                                                      deletePhysicalRow (st, hooks, d, tbl, rRidOpt, rVals);
                                                      enforceParentDeleteFks (st, d, tbl, rVals, hooks,
                                                                              triggerDepth, activeTriggers, bindValues, namedParams);
                                                      notifyUpdateHook (st, "delete", d, tbl, rRidOpt);
                                                      if !(#recursiveTriggers st) then
                                                        let val rTrigEnv = buildTriggerEnv (d, tbl, SOME (rRidOpt, rVals), NONE,
                                                                                            !(#caseSensitiveLike st))
                                                        in
                                                          (fireTriggers (st, d, #name tbl, Q.After, "delete", NONE, rTrigEnv,
                                                                         triggerDepth, activeTriggers, bindValues, namedParams))
                                                          handle TriggerIgnoreRow => ()
                                                        end
                                                      else ())
                                               end) hits;
                                             resolveDeferredParentOnInsert (st, d, tbl, candVals);
                                             resolveImmParentOnInsert (st, d, tbl, candVals);
                                             writePhysicalRow (st, hooks, d, tbl, rowidOpt, candVals);
                                             (case rowidOpt of
                                                SOME rid =>
                                                  (maybeUpdateAutoincrementOnExplicit (d, tbl, rid);
                                                   if triggerDepth = 0 then #lastInsertRowid st := rid else ())
                                              | NONE => ());
                                             checkChildRowFks (st, d, tbl, candVals, true);
                                             notifyUpdateHook (st, "insert", d, tbl, rowidOpt);
                                             insCount := !insCount + 1;
                                             let
                                               val afterEnv = buildTriggerEnv (d, tbl, NONE, SOME (rowidOpt, candVals),
                                                                               !(#caseSensitiveLike st))
                                             in
                                               (fireTriggers (st, d, #name tbl, Q.After, "insert", NONE, afterEnv,
                                                              triggerDepth, activeTriggers, bindValues, namedParams))
                                               handle TriggerIgnoreRow => ()
                                             end;
                                             if not (List.null returning) then
                                               retRowsRev := evalReturningRow
                                                 (hooks, d, tbl, alias, returning, rowidOpt, candVals, NONE) :: !retRowsRev
                                             else ())
                                        | _ => raiseConflictError (conflictAct, conflictHitMessage (tbl, firstHit)))
                                 end
                             end
                       end
                   end
               in
                 List.app processRow srcRows;
                 {colNames = retColNames,
                  rows = List.rev (!retRowsRev),
                  changes = !insCount,
                  lastInsertRowid = !(#lastInsertRowid st)}
               end)
      | _ => raise DmlError "invalid INSERT target"
    end

  and execUpdate (st : db_state,
                  {recursive, ctes, conflict, schema, table, alias, sets, from, whereExpr,
                   returning, orderBy, limit},
                  outerEnv : SqliteExpr.env option,
                  triggerDepth : int, activeTriggers : string list,
                  bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : dml_result =
    let
      val conflictAct = Option.getOpt (conflict, Q.OnAbort)
      val (d, tblOpt, vwOpt) = resolveTarget (st, schema, table)
      val hooks = makeExecHooksForDml (st, outerEnv, bindValues, namedParams)
      val tblFromRef = Q.FromTable
        {schema = schema, name = table, args = NONE, alias = alias,
         indexedBy = NONE, notIndexed = false}
      val effFromRef =
        case from of
          NONE => tblFromRef
        | SOME rhs =>
            Q.FromJoin
              {left = tblFromRef, kind = Q.JoinCross, natural = false,
               right = rhs, on = NONE, using = NONE}
      val tblQualifier = Option.getOpt (alias, table)
      fun collectFromAliases (tr : Q.table_ref) : string list =
        case tr of
          Q.FromTable {name, alias, ...} => [Option.getOpt (alias, name)]
        | Q.FromSubquery {alias, ...} => (case alias of SOME a => [a] | NONE => [])
        | Q.FromJoin {left, right, ...} => collectFromAliases left @ collectFromAliases right
      val hasMultiColNonTuple =
        List.exists (fn (cNames, rhs) =>
          List.length cNames > 1 andalso
          (case rhs of Q.ETuple _ => false | _ => true)) sets
      val (fromAliases, extraFromProj) =
        case (hasMultiColNonTuple, from) of
          (true, SOME fRef) =>
            let
              val als = collectFromAliases fRef
            in
              case als of
                [] => ([], [Q.ResAll])
              | [a] => (als, [Q.ResTableAll a])
              | a :: rest =>
                  let
                    val projs =
                      Q.ResTableAll a ::
                      List.concat (List.map (fn al =>
                        [Q.ResExpr (Q.ELiteral SqliteValue.Null, SOME "__from_sep__"),
                         Q.ResTableAll al]) rest)
                  in
                    (als, projs)
                  end
            end
        | _ => ([], [])
      fun buildFromEnv (selColNames : string list, allV : SqliteValue.value list,
                        fromOffset : int, baseOuter : SqliteExpr.env option) : SqliteExpr.env option =
        if List.null extraFromProj then baseOuter
        else
          let
            val fNames = List.drop (selColNames, fromOffset)
            val fVals = List.drop (allV, fromOffset)
            fun splitBySep (ns, vs, curAcc, groupsRev) =
              case (ns, vs) of
                ("__from_sep__" :: nr, _ :: vr) =>
                  splitBySep (nr, vr, [], List.rev curAcc :: groupsRev)
              | (n :: nr, v :: vr) =>
                  splitBySep (nr, vr, (n, v) :: curAcc, groupsRev)
              | _ => List.rev (List.rev curAcc :: groupsRev)
          in
            case fromAliases of
              [] =>
                SOME (SqliteExpr.simpleRowEnv
                  {table = NONE, cols = ListPair.zip (fNames, fVals), outer = baseOuter})
            | _ =>
                let
                  val groups = splitBySep (fNames, fVals, [], [])
                  fun chain ([], _, env) = env
                    | chain (al :: ar, grp :: gr, env) =
                        chain (ar, gr, SOME (SqliteExpr.simpleRowEnv
                          {table = SOME al, cols = grp, outer = env}))
                    | chain (_, [], env) = env
                in
                  chain (fromAliases, groups, baseOuter)
                end
          end
    in
      case (tblOpt, vwOpt) of
        (NONE, SOME vw) =>
          let
            val () =
              if not (List.null returning) then
                raise DmlError ("cannot use RETURNING with INSTEAD OF triggers")
              else ()
            val cat = refreshEntryCatalog d
            val hasInstead = List.exists (fn (tr : S.trigger_info) =>
              triggerMatchesEvent (tr, Q.InsteadOf, "update", NONE)) (S.triggersFor (cat, #name vw))
            val () =
              if not hasInstead then
                raise DmlError ("cannot modify " ^ #name vw ^ " because it is a view")
              else ()
            val (viewCols, _) = runSelectPlan (st, #query vw, outerEnv, bindValues, namedParams)
            val effViewCols = Option.getOpt (#colNames vw, viewCols)
            val selProj = List.map (fn vc =>
              Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = vc}, NONE)) effViewCols
            val selStmt = Q.SelectStmt
              {recursive = recursive,
               ctes = ctes,
               head = Q.SelectCore
                 {distinct = false,
                  columns = selProj,
                  from = SOME effFromRef,
                  whereExpr = whereExpr,
                  groupBy = [],
                  having = NONE,
                  windows = []},
               compounds = [],
               orderBy = orderBy,
               limit = limit}
            val (_, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
            val updCount = ref (0 : Int64.int)
          in
            List.app (fn rowVec =>
              let
                val oldVals = Vector.foldr (op ::) [] rowVec
                val rowEnv = SqliteExpr.simpleRowEnv
                  {table = SOME tblQualifier, cols = ListPair.zip (effViewCols, oldVals), outer = outerEnv}
                val newArr = Array.fromList oldVals
                val updColsRev = ref []
                val () =
                  List.app (fn (cNames, rhs) =>
                    case cNames of
                      [cn] =>
                        (case List.find (fn (i, vc) => norm vc = norm cn)
                               (ListPair.zip (List.tabulate (List.length effViewCols, fn i => i), effViewCols)) of
                           SOME (idx, vc) =>
                             (Array.update (newArr, idx, SqliteExpr.eval hooks rowEnv rhs);
                              updColsRev := vc :: !updColsRev)
                         | NONE => raise DmlError ("no such column: " ^ cn))
                    | _ => raise DmlError "multi-column SET on view not supported") sets
                val newVals = Array.foldr (op ::) [] newArr
                val trigEnv = buildViewTriggerEnv (vw, effViewCols, SOME oldVals, SOME newVals, !(#caseSensitiveLike st))
              in
                (fireTriggers (st, d, #name vw, Q.InsteadOf, "update", SOME (List.rev (!updColsRev)), trigEnv,
                               triggerDepth, activeTriggers, bindValues, namedParams);
                 updCount := !updCount + 1)
                handle TriggerIgnoreRow => ()
              end) matchedRows;
            {colNames = [], rows = [], changes = !updCount, lastInsertRowid = !(#lastInsertRowid st)}
          end
      | (SOME tbl, NONE) =>
          (case #virtualModule tbl of
             SOME _ =>
               (case !(#vtabUpdate st) of
                  NONE => raise DmlError ("cannot modify virtual table " ^ #name tbl ^ " without vtab update hook")
                | SOME vUpd =>
                    let
                      val vTbl = resolveVtabTableInfo (st, tbl)
                      val colNames = List.map #name (#columns vTbl)
                      val selProj =
                        Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = "rowid"}, NONE) ::
                        List.map (fn cn =>
                          Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = cn}, NONE)) colNames
                      val setProj : Q.result_column list =
                        if not (Option.isSome from) then []
                        else
                          List.concat (List.map (fn (cNames, rhs) =>
                            case cNames of
                              [_] => [Q.ResExpr (rhs, NONE)]
                            | _ =>
                                case rhs of
                                  Q.ETuple es => List.map (fn e => Q.ResExpr (e, NONE)) es
                                | _ => []) sets)
                      val nBase = 1 + List.length colNames
                      val nSetProj = List.length setProj
                      val selStmt = Q.SelectStmt
                        {recursive = recursive,
                         ctes = ctes,
                         head = Q.SelectCore
                           {distinct = false, columns = selProj @ setProj @ extraFromProj, from = SOME effFromRef,
                            whereExpr = whereExpr, groupBy = [], having = NONE, windows = []},
                         compounds = [], orderBy = orderBy, limit = limit}
                      val (selColNames, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
                      val () = ensureDirtyVtabForTbl (st, d, tbl)
                      val updCount = ref (0 : Int64.int)
                      val () =
                        List.app (fn rowVec =>
                          let
                            val allV = Vector.foldr (op ::) [] rowVec
                            val baseV = List.take (allV, nBase)
                            val rhsV = List.take (List.drop (allV, nBase), nSetProj)
                            val oldRid = case baseV of SqliteValue.Int r :: _ => r | _ => 0
                            val oldVals = List.tl baseV
                            val effOuter = buildFromEnv (selColNames, allV, nBase + nSetProj, outerEnv)
                            val (newRidOpt, newVals) =
                              if not (Option.isSome from) then
                                let
                                  val rowEnv = SqliteExpr.tableRowEnv
                                    {schema = schema, table = alias, tblInfo = vTbl,
                                     rowVals = oldVals, rowid = SOME oldRid, outer = effOuter}
                                  val (ridO, nv, _) =
                                    evalSetAssignments (hooks, rowEnv, vTbl, sets, oldVals, SOME oldRid)
                                in
                                  (ridO, nv)
                                end
                              else
                                let
                                  val arr = Array.fromList oldVals
                                  val ridRef = ref (SOME oldRid)
                                  val rowEnv = SqliteExpr.tableRowEnv
                                    {schema = schema, table = alias, tblInfo = vTbl,
                                     rowVals = oldVals, rowid = SOME oldRid, outer = effOuter}
                                  fun assignOne (colName : string, v : SqliteValue.value) : unit =
                                    case findColumnIdxOrRowid (vTbl, colName) of
                                      NONE => raise DmlError ("no such column: " ^ colName)
                                    | SOME ~1 =>
                                        (case v of
                                           SqliteValue.Null => ()
                                         | _ => ridRef := SOME (SqliteValue.toInt64 v))
                                    | SOME ci =>
                                        (Array.update (arr, ci, v);
                                         if #integerPkCol vTbl = SOME ci then
                                           ridRef := SOME (SqliteValue.toInt64 v)
                                         else ())
                                  fun consumeSets (sList, rem) =
                                    case sList of
                                      [] => ()
                                    | (cNames, rhs) :: rest =>
                                        (case cNames of
                                           [cn] =>
                                             (case rem of
                                                v :: rr => (assignOne (cn, v); consumeSets (rest, rr))
                                              | [] => ())
                                         | _ =>
                                             case rhs of
                                               Q.ETuple es =>
                                                 let
                                                   val k = List.length cNames
                                                   val _ = if List.length es <> k then raise DmlError "row value misused" else ()
                                                   val vs = List.take (rem, k)
                                                   val rr = List.drop (rem, k)
                                                 in
                                                   ListPair.app assignOne (cNames, vs);
                                                   consumeSets (rest, rr)
                                                 end
                                             | Q.ESubquery q =>
                                                 let
                                                   val rhsVals =
                                                     case #evalSubquery hooks (q, rowEnv) of
                                                       [] => List.tabulate (List.length cNames, fn _ => SqliteValue.Null)
                                                     | r :: _ => r
                                                 in
                                                   if List.length rhsVals <> List.length cNames then
                                                     raise DmlError "subquery returns wrong number of columns"
                                                   else
                                                     (ListPair.app assignOne (cNames, rhsVals);
                                                      consumeSets (rest, rem))
                                                 end
                                             | _ => raise DmlError "row value misused")
                                  val () = consumeSets (sets, rhsV)
                                in
                                  (!ridRef, Array.foldr (op ::) [] arr)
                                end
                            val newRid = Option.getOpt (newRidOpt, oldRid)
                          in
                            ignore (vUpd (#schemaName d, tbl,
                              SqliteVtab.VtabUpdate {oldRowid = oldRid, newRowid = newRid, values = newVals}));
                            notifyUpdateHook (st, "update", d, tbl, SOME newRid);
                            updCount := !updCount + 1
                          end) matchedRows
                    in
                      {colNames = [], rows = [], changes = !updCount, lastInsertRowid = !(#lastInsertRowid st)}
                    end)
           | NONE =>
               let
                 val () = ensureDbWrite (st, d)
                 val colVec = Vector.fromList (#columns tbl)
                 val keyProj : Q.result_column list =
                   if #withoutRowid tbl then
                     List.map (fn (ci, _, _) =>
                       let val cn = #name (Vector.sub (colVec, ci))
                       in Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = cn}, NONE)
                       end) (S.tablePrimaryKeyCols tbl)
                   else
                     [Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = "rowid"}, NONE)]
                 val nKey = List.length keyProj
                 (* Also evaluate SET expressions over the joined row so UPDATE FROM columns work *)
                 val setProj : Q.result_column list =
                   List.concat (List.map (fn (cNames, rhs) =>
                     case cNames of
                       [_] => [Q.ResExpr (rhs, NONE)]
                     | _ =>
                         case rhs of
                           Q.ETuple es => List.map (fn e => Q.ResExpr (e, NONE)) es
                         | _ => []) sets)
                 val nSetProj = List.length setProj
                 val selStmt = Q.SelectStmt
                   {recursive = recursive,
                    ctes = ctes,
                    head = Q.SelectCore
                      {distinct = false,
                       columns = keyProj @ setProj @ extraFromProj,
                       from = SOME effFromRef,
                       whereExpr = whereExpr,
                       groupBy = [],
                       having = NONE,
                       windows = []},
                    compounds = [],
                    orderBy = orderBy,
                    limit = limit}
                 val (selColNames, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
                 val retColNames = returningColumnNames (tbl, returning)
                 val retRowsRev = ref []
                 val updCount = ref (0 : Int64.int)
                 (* Track updated keys so UPDATE FROM with multi-match updates each target row once *)
                 val seenRowids : unit Int64Table.table = Int64Table.new 16
                 val seenPks : SqliteValue.value list list ValListTable.table = ValListTable.new 16
                 val pkColls : string list =
                   if #withoutRowid tbl then
                     List.map (fn (_, _, coll) => Ascii.toUpper coll) (S.tablePrimaryKeyCols tbl)
                   else []
                 fun rtrimSpaces (s : string) : string =
                   let
                     fun idx i = if i <= 0 then 0 else if String.sub (s, i - 1) = #" " then idx (i - 1) else i
                     val len = idx (String.size s)
                   in
                     if len = String.size s then s else String.substring (s, 0, len)
                   end
                 fun pkBucketKey (vs : SqliteValue.value list) : SqliteValue.value list =
                   let
                     fun go ([], _) = []
                       | go (v :: vr, cs) =
                           let
                             val (c, cr) = case cs of h :: t => (h, t) | [] => ("BINARY", [])
                             val v' =
                               case SqliteUtil.normVal v of
                                 SqliteValue.Real r =>
                                   if Real.isFinite r andalso r >= ~9223372036854775808.0 andalso
                                      r < 9223372036854775808.0 andalso Real.== (Real.realTrunc r, r) then
                                     let val i = Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
                                     in if Real.== (Real.fromLargeInt (Int64.toLarge i), r) then SqliteValue.Int i
                                        else SqliteValue.Real r
                                     end
                                   else SqliteValue.Real r
                               | SqliteValue.Text s =>
                                   if c = "BINARY" then SqliteValue.Text s
                                   else if c = "NOCASE" then SqliteValue.Text (Ascii.toLower s)
                                   else if c = "RTRIM" then SqliteValue.Text (rtrimSpaces s)
                                   else SqliteValue.Text ""
                               | other => other
                           in
                             v' :: go (vr, cr)
                           end
                   in
                     go (vs, pkColls)
                   end
                 fun markAndCheckSeen (ident : row_ident) : bool =
                   case ident of
                     RowidKey r =>
                       if Int64Table.member (seenRowids, r) then true
                       else (Int64Table.insert (seenRowids, r, ()); false)
                   | PkKey p =>
                       let
                         val bk = pkBucketKey p
                         val cur = Option.getOpt (ValListTable.find (seenPks, bk), [])
                       in
                         if List.exists (fn prev => rowIdentEq (st, tbl, PkKey prev, ident)) cur then true
                         else (ValListTable.insert (seenPks, bk, p :: cur); false)
                       end

                 fun processMatch (rowVec : SqliteValue.value vector) : unit =
                   let
                     val allV = Vector.foldr (op ::) [] rowVec
                     val keyV = List.take (allV, nKey)
                     val rhsV = List.take (List.drop (allV, nKey), nSetProj)
                     val ident =
                       if #withoutRowid tbl then PkKey keyV
                       else
                         case keyV of
                           [SqliteValue.Int r] => RowidKey r
                         | _ => raise DmlError "missing rowid in UPDATE"
                   in
                     if markAndCheckSeen ident then ()
                     else
                       (case fetchRowByIdent (st, d, tbl, ident) of
                          NONE => ()
                        | SOME (oldRidOpt, oldVals) =>
                            let
                              val arr = Array.fromList oldVals
                              val newRidRef = ref oldRidOpt
                              val updColsRev = ref []
                              val effOuter = buildFromEnv (selColNames, allV, nKey + nSetProj, outerEnv)
                              val rowEnv = SqliteExpr.tableRowEnv
                                {schema = SOME (#schemaName d), table = alias,
                                 tblInfo = tbl, rowVals = oldVals, rowid = oldRidOpt,
                                 outer = effOuter}
                              fun assignOne (colName : string, v : SqliteValue.value) : unit =
                                case findColumnIdxOrRowid (tbl, colName) of
                                  NONE => raise DmlError ("no such column: " ^ colName)
                                | SOME ~1 =>
                                    (newRidRef := SOME (coerceIntegerPkVal v);
                                     updColsRev := colName :: !updColsRev)
                                | SOME ci =>
                                    let val c = Vector.sub (colVec, ci)
                                    in
                                      if Option.isSome (#generated c) then
                                        raise DmlError ("cannot UPDATE generated column \"" ^ #name c ^ "\"")
                                      else
                                        (Array.update (arr, ci, v);
                                         if #integerPkCol tbl = SOME ci then
                                           newRidRef := SOME (coerceIntegerPkVal v)
                                         else ();
                                         updColsRev := #name c :: !updColsRev)
                                    end
                              fun consumeSets (sList, remRhs) =
                                case sList of
                                  [] => ()
                                | (cNames, rhs) :: rest =>
                                    (case cNames of
                                       [cn] =>
                                         (case remRhs of
                                            v :: rr => (assignOne (cn, v); consumeSets (rest, rr))
                                          | [] => ())
                                     | _ =>
                                         case rhs of
                                           Q.ETuple es =>
                                             let
                                               val k = List.length cNames
                                               val _ = if List.length es <> k then raise DmlError "row value misused" else ()
                                               val vs = List.take (remRhs, k)
                                               val rr = List.drop (remRhs, k)
                                             in
                                               ListPair.app assignOne (cNames, vs);
                                               consumeSets (rest, rr)
                                             end
                                         | Q.ESubquery q =>
                                             let
                                               val subVals =
                                                 case #evalSubquery hooks (q, rowEnv) of
                                                   [] => List.tabulate (List.length cNames, fn _ => SqliteValue.Null)
                                                 | r :: _ => r
                                             in
                                               if List.length subVals <> List.length cNames then
                                                 raise DmlError "subquery returns wrong number of columns"
                                               else
                                                 (ListPair.app assignOne (cNames, subVals);
                                                  consumeSets (rest, remRhs))
                                             end
                                         | _ => raise DmlError "row value misused")
                              val () = consumeSets (sets, rhsV)
                              val newRaw = Array.foldr (op ::) [] arr
                              val (didUpd, retOpt) = applyRowUpdate
                                (st, d, tbl, ident, oldRidOpt, oldVals, !newRidRef, newRaw,
                                 List.rev (!updColsRev), conflictAct, hooks, outerEnv,
                                 triggerDepth, activeTriggers, bindValues, namedParams,
                                 returning, alias)
                            in
                              if didUpd then updCount := !updCount + 1 else ();
                              case retOpt of
                                SOME rr => retRowsRev := rr :: !retRowsRev
                              | NONE => ()
                            end)
                   end
               in
                 List.app processMatch matchedRows;
                 {colNames = retColNames,
                  rows = List.rev (!retRowsRev),
                  changes = !updCount,
                  lastInsertRowid = !(#lastInsertRowid st)}
               end)
      | _ => raise DmlError "invalid UPDATE target"
    end

  and execDelete (st : db_state,
                  {recursive, ctes, schema, table, alias, whereExpr, returning, orderBy, limit},
                  outerEnv : SqliteExpr.env option,
                  triggerDepth : int, activeTriggers : string list,
                  bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : dml_result =
    let
      val (d, tblOpt, vwOpt) = resolveTarget (st, schema, table)
      val hooks = makeExecHooksForDml (st, outerEnv, bindValues, namedParams)
      val tblQualifier = Option.getOpt (alias, table)
      val tblFromRef = Q.FromTable
        {schema = schema, name = table, args = NONE, alias = alias,
         indexedBy = NONE, notIndexed = false}
    in
      case (tblOpt, vwOpt) of
        (NONE, SOME vw) =>
          let
            val () =
              if not (List.null returning) then
                raise DmlError ("cannot use RETURNING with INSTEAD OF triggers")
              else ()
            val cat = refreshEntryCatalog d
            val hasInstead = List.exists (fn (tr : S.trigger_info) =>
              triggerMatchesEvent (tr, Q.InsteadOf, "delete", NONE)) (S.triggersFor (cat, #name vw))
            val () =
              if not hasInstead then
                raise DmlError ("cannot modify " ^ #name vw ^ " because it is a view")
              else ()
            val (viewCols, _) = runSelectPlan (st, #query vw, outerEnv, bindValues, namedParams)
            val effViewCols = Option.getOpt (#colNames vw, viewCols)
            val selProj = List.map (fn vc =>
              Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = vc}, NONE)) effViewCols
            val selStmt = Q.SelectStmt
              {recursive = recursive, ctes = ctes,
               head = Q.SelectCore
                 {distinct = false, columns = selProj, from = SOME tblFromRef,
                  whereExpr = whereExpr, groupBy = [], having = NONE, windows = []},
               compounds = [], orderBy = orderBy, limit = limit}
            val (_, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
            val delCount = ref (0 : Int64.int)
          in
            List.app (fn rowVec =>
              let
                val oldVals = Vector.foldr (op ::) [] rowVec
                val trigEnv = buildViewTriggerEnv (vw, effViewCols, SOME oldVals, NONE, !(#caseSensitiveLike st))
              in
                (fireTriggers (st, d, #name vw, Q.InsteadOf, "delete", NONE, trigEnv,
                               triggerDepth, activeTriggers, bindValues, namedParams);
                 delCount := !delCount + 1)
                handle TriggerIgnoreRow => ()
              end) matchedRows;
            {colNames = [], rows = [], changes = !delCount, lastInsertRowid = !(#lastInsertRowid st)}
          end
      | (SOME tbl, NONE) =>
          (case #virtualModule tbl of
             SOME _ =>
               (case !(#vtabUpdate st) of
                  NONE => raise DmlError ("cannot modify virtual table " ^ #name tbl ^ " without vtab update hook")
                | SOME vUpd =>
                    let
                      val selStmt = Q.SelectStmt
                        {recursive = recursive, ctes = ctes,
                         head = Q.SelectCore
                           {distinct = false,
                            columns = [Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = "rowid"}, NONE)],
                            from = SOME tblFromRef, whereExpr = whereExpr, groupBy = [], having = NONE, windows = []},
                         compounds = [], orderBy = orderBy, limit = limit}
                      val (_, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
                      val () = ensureDirtyVtabForTbl (st, d, tbl)
                      val delCount = ref (0 : Int64.int)
                    in
                      List.app (fn rowVec =>
                        case Vector.sub (rowVec, 0) of
                          SqliteValue.Int rid =>
                            (ignore (vUpd (#schemaName d, tbl, SqliteVtab.VtabDelete rid));
                             notifyUpdateHook (st, "delete", d, tbl, SOME rid);
                             delCount := !delCount + 1)
                        | _ => ()) matchedRows;
                      {colNames = [], rows = [], changes = !delCount, lastInsertRowid = !(#lastInsertRowid st)}
                    end)
           | NONE =>
               let
                 val () = ensureDbWrite (st, d)
                 val cat = !(#catalog d)
                 val hasDeleteTriggers = List.exists (fn (tr : S.trigger_info) =>
                   triggerMatchesEvent (tr, Q.Before, "delete", NONE) orelse
                   triggerMatchesEvent (tr, Q.After, "delete", NONE)) (S.triggersFor (cat, #name tbl))
                 val hasReferencingFks =
                   !(#foreignKeys st) andalso
                   (not (List.null (findReferencingFks (cat, tbl))) orelse not (List.null (#foreignKeys tbl)))
                 val canClearTableFast =
                   not (Option.isSome whereExpr) andalso
                   not (Option.isSome limit) andalso
                   List.null returning andalso
                   not hasDeleteTriggers andalso
                   not hasReferencingFks andalso
                   not (Option.isSome (!(#updateHook st)))
               in
                 if canClearTableFast then
                   let
                     val bt = #btree d
                     val deleted = SqliteBtree.clearTable (bt, #rootPage tbl)
                   in
                     List.app (fn (ix : S.index_info) =>
                       if #withoutRowid tbl andalso #isPrimaryKey ix then ()
                       else ignore (SqliteBtree.clearTable (bt, #rootPage ix))) (#indexes tbl);
                     {colNames = [], rows = [], changes = deleted, lastInsertRowid = !(#lastInsertRowid st)}
                   end
                 else
                   let
                     val colVec = Vector.fromList (#columns tbl)
                     val keyProj : Q.result_column list =
                       if #withoutRowid tbl then
                         List.map (fn (ci, _, _) =>
                           let val cn = #name (Vector.sub (colVec, ci))
                           in Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = cn}, NONE)
                           end) (S.tablePrimaryKeyCols tbl)
                       else
                         [Q.ResExpr (Q.EColumn {schema = NONE, table = SOME tblQualifier, column = "rowid"}, NONE)]
                     val selStmt = Q.SelectStmt
                       {recursive = recursive, ctes = ctes,
                        head = Q.SelectCore
                          {distinct = false, columns = keyProj, from = SOME tblFromRef,
                           whereExpr = whereExpr, groupBy = [], having = NONE, windows = []},
                        compounds = [], orderBy = orderBy, limit = limit}
                     val (_, matchedRows) = runSelectPlan (st, selStmt, outerEnv, bindValues, namedParams)
                     val retColNames = returningColumnNames (tbl, returning)
                     val retRowsRev = ref []
                     val delCount = ref (0 : Int64.int)
                     fun processDel rowVec =
                       let
                         val keyV = Vector.foldr (op ::) [] rowVec
                         val ident =
                           if #withoutRowid tbl then PkKey keyV
                           else
                             case keyV of
                               [SqliteValue.Int r] => RowidKey r
                             | _ => raise DmlError "missing rowid in DELETE"
                       in
                         case fetchRowByIdent (st, d, tbl, ident) of
                           NONE => ()
                         | SOME (oldRidOpt, oldVals) =>
                             let
                               val trigEnv = buildTriggerEnv (d, tbl, SOME (oldRidOpt, oldVals), NONE,
                                                              !(#caseSensitiveLike st))
                               val skipped =
                                 (fireTriggers (st, d, #name tbl, Q.Before, "delete", NONE, trigEnv,
                                                triggerDepth, activeTriggers, bindValues, namedParams);
                                  false)
                                 handle TriggerIgnoreRow => true
                             in
                               if skipped then ()
                               else
                                 case fetchRowByIdent (st, d, tbl, ident) of
                                   NONE => ()
                                 | SOME (curRidOpt, curVals) =>
                                     (checkChildRowFks (st, d, tbl, curVals, false);
                                      deletePhysicalRow (st, hooks, d, tbl, curRidOpt, curVals);
                                      enforceParentDeleteFks (st, d, tbl, curVals, hooks,
                                                              triggerDepth, activeTriggers, bindValues, namedParams);
                                      notifyUpdateHook (st, "delete", d, tbl, curRidOpt);
                                      delCount := !delCount + 1;
                                      let
                                        val afterEnv = buildTriggerEnv (d, tbl, SOME (curRidOpt, curVals), NONE,
                                                                        !(#caseSensitiveLike st))
                                      in
                                        (fireTriggers (st, d, #name tbl, Q.After, "delete", NONE, afterEnv,
                                                       triggerDepth, activeTriggers, bindValues, namedParams))
                                        handle TriggerIgnoreRow => ()
                                      end;
                                      if not (List.null returning) then
                                        retRowsRev := evalReturningRow
                                          (hooks, d, tbl, alias, returning, curRidOpt, curVals, NONE) :: !retRowsRev
                                      else ())
                             end
                       end
                   in
                     List.app processDel matchedRows;
                     {colNames = retColNames,
                      rows = List.rev (!retRowsRev),
                      changes = !delCount,
                      lastInsertRowid = !(#lastInsertRowid st)}
                   end
               end)
      | _ => raise DmlError "invalid DELETE target"
    end

  and execDmlRec (st : db_state, stmt : Q.stmt, outerEnv : SqliteExpr.env option,
                  triggerDepth : int, activeTriggers : string list,
                  bindValues : SqliteValue.value vector, namedParams : int StringMap.map) : dml_result =
    let
      val () =
        if !(#queryOnly st) then
          raise DmlError "attempt to write a readonly database"
        else ()
      val isOutermost = (triggerDepth = 0)
    in
      withStmtSavepoint (st, isOutermost, fn () =>
        let
          val res =
            case stmt of
              Q.SInsert r =>
                execInsert (st, r, outerEnv, triggerDepth, activeTriggers, bindValues, namedParams)
            | Q.SUpdate r =>
                execUpdate (st, r, outerEnv, triggerDepth, activeTriggers, bindValues, namedParams)
            | Q.SDelete r =>
                execDelete (st, r, outerEnv, triggerDepth, activeTriggers, bindValues, namedParams)
            | _ => raise DmlError "execDml expected INSERT, UPDATE, or DELETE"
          val () =
            if isOutermost then
              (#lastChanges st := #changes res;
               #totalChanges st := !(#totalChanges st) + #changes res)
            else ()
        in
          res
        end)
    end

  fun execDml {state : db_state,
               stmt : Q.stmt,
               bindValues : SqliteValue.value vector,
               namedParams : int StringMap.map} : dml_result =
    execDmlRec (state, stmt, NONE, 0, [], bindValues, namedParams)
end
