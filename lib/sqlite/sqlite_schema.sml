(* file: lib/sqlite/sqlite_schema.sml *)
(* SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema
   metadata resolution for tables, indexes, views, triggers, and constraints.

   Implements: SQLITE_SCHEMA *)

(* Unexported internal module opaquely sealing `catalog` while exposing schema
   builders, DDL AST resolvers, physical column mapping, and index comparators
   for `SqliteCatalogOps`, `SqlitePlanner`, `SqliteExec`, `SqliteDml`, and `Sqlite`. *)
structure SqliteSchemaInternal :>
sig
  datatype generated_kind =
      GenVirtual
    | GenStored

  type column_info =
    {name : string,
     typeName : string,
     affinity : SqliteValue.affinity,
     notNull : bool,
     defaultExpr : SqliteSql.expr option,
     primaryKeyOrder : int,
     collation : string,
     generated : (SqliteSql.expr * generated_kind) option,
     hidden : bool}

  type foreign_key_info =
    {id : int,
     table : string,
     fromCols : string list,
     toCols : string list,
     onDelete : SqliteSql.fk_action,
     onUpdate : SqliteSql.fk_action,
     deferrable : bool,
     initiallyDeferred : bool}

  type index_col_info =
    {colIdx : int option,
     expr : SqliteSql.expr option,
     collation : string,
     order : SqliteSql.sort_order}

  type index_info =
    {name : string,
     tableName : string,
     rootPage : SqlitePager.page_no,
     unique : bool,
     isPrimaryKey : bool,
     partialWhere : SqliteSql.expr option,
     cols : index_col_info list,
     sql : string option}

  type table_info =
    {name : string,
     rootPage : SqlitePager.page_no,
     columns : column_info list,
     integerPkCol : int option,
     autoIncrement : bool,
     withoutRowid : bool,
     strict : bool,
     checkExprs : SqliteSql.expr list,
     foreignKeys : foreign_key_info list,
     indexes : index_info list,
     virtualModule : (string * string list) option,
     sql : string}

  type view_info =
    {name : string,
     colNames : string list option,
     query : SqliteSql.select_stmt,
     sql : string}

  type trigger_info =
    {name : string,
     tableName : string,
     timing : SqliteSql.trigger_timing,
     event : SqliteSql.trigger_event,
     whenExpr : SqliteSql.expr option,
     body : SqliteSql.stmt list,
     sql : string}

  type catalog

  exception SchemaError of string

  type schema_row =
    {rowType : string,
     name : string,
     tblName : string,
     rootPage : Word32.word,
     sql : string option}

  val emptyCatalog : Word32.word -> catalog
  val load : SqliteBtree.btree -> catalog
  val tables : catalog -> table_info list
  val indexes : catalog -> index_info list
  val views : catalog -> view_info list
  val triggers : catalog -> trigger_info list
  val findTable : catalog * string -> table_info option
  val findIndex : catalog * string -> index_info option
  val findView : catalog * string -> view_info option
  val findTrigger : catalog * string -> trigger_info option
  val triggersFor : catalog * string -> trigger_info list
  val schemaCookie : catalog -> Word32.word

  val readSchemaRows : SqliteBtree.btree -> (Int64.int * schema_row) list
  val buildCatalogFromRows : Word32.word * schema_row list -> catalog

  val validateStrictType : string * string * string -> unit
  val resolveTableFromStmt :
    {stmt : SqliteSql.stmt,
     rootPage : SqlitePager.page_no,
     sql : string,
     autoindexRoots : (string * SqlitePager.page_no) list}
    -> table_info * index_info list
  val resolveIndexFromStmt :
    {stmt : SqliteSql.stmt,
     rootPage : SqlitePager.page_no,
     sql : string,
     table : table_info}
    -> index_info
  val resolveViewFromStmt : {stmt : SqliteSql.stmt, sql : string} -> view_info
  val resolveTriggerFromStmt : {stmt : SqliteSql.stmt, sql : string} -> trigger_info

  val findColumnIdx : table_info * string -> int option
  val physicalColIndices : table_info -> int option list
  val physicalColCount : table_info -> int
  val withoutRowidStorageOrder : table_info -> int list
  val tablePrimaryKeyCols : table_info -> (int * SqliteSql.sort_order * string) list
  val indexKeyCmp : table_info * index_info * (string -> SqliteValue.collation) -> SqliteBtree.key_cmp
  val isReservedSqliteName : string -> bool
  val withReadTx : SqlitePager.pager * (unit -> 'a) -> 'a
  val withWriteTx : SqlitePager.pager * (unit -> 'a) -> 'a
  val parseVtabColumns : string -> column_info list
  val withVtabColumns : catalog * string * string -> catalog
end =
struct
  datatype generated_kind =
      GenVirtual
    | GenStored

  type column_info =
    {name : string,
     typeName : string,
     affinity : SqliteValue.affinity,
     notNull : bool,
     defaultExpr : SqliteSql.expr option,
     primaryKeyOrder : int,
     collation : string,
     generated : (SqliteSql.expr * generated_kind) option,
     hidden : bool}

  type foreign_key_info =
    {id : int,
     table : string,
     fromCols : string list,
     toCols : string list,
     onDelete : SqliteSql.fk_action,
     onUpdate : SqliteSql.fk_action,
     deferrable : bool,
     initiallyDeferred : bool}

  type index_col_info =
    {colIdx : int option,
     expr : SqliteSql.expr option,
     collation : string,
     order : SqliteSql.sort_order}

  type index_info =
    {name : string,
     tableName : string,
     rootPage : SqlitePager.page_no,
     unique : bool,
     isPrimaryKey : bool,
     partialWhere : SqliteSql.expr option,
     cols : index_col_info list,
     sql : string option}

  type table_info =
    {name : string,
     rootPage : SqlitePager.page_no,
     columns : column_info list,
     integerPkCol : int option,
     autoIncrement : bool,
     withoutRowid : bool,
     strict : bool,
     checkExprs : SqliteSql.expr list,
     foreignKeys : foreign_key_info list,
     indexes : index_info list,
     virtualModule : (string * string list) option,
     sql : string}

  type view_info =
    {name : string,
     colNames : string list option,
     query : SqliteSql.select_stmt,
     sql : string}

  type trigger_info =
    {name : string,
     tableName : string,
     timing : SqliteSql.trigger_timing,
     event : SqliteSql.trigger_event,
     whenExpr : SqliteSql.expr option,
     body : SqliteSql.stmt list,
     sql : string}

  exception SchemaError of string

  type schema_row =
    {rowType : string,
     name : string,
     tblName : string,
     rootPage : Word32.word,
     sql : string option}

  type catalog =
    {cookie : Word32.word,
     tableMap : table_info StringMap.map,
     indexMap : index_info StringMap.map,
     viewMap : view_info StringMap.map,
     triggerMap : trigger_info StringMap.map,
     triggersByTable : trigger_info list StringMap.map}

  val normName = SqliteUtil.norm

  fun isReservedSqliteName (s : string) : bool =
    String.isPrefix "sqlite_" (normName s)

  fun withReadTx (p : SqlitePager.pager, f : unit -> 'a) : 'a =
    if SqlitePagerInternal.inRead p orelse SqlitePagerInternal.inWrite p then f ()
    else
      (SqlitePager.beginRead p;
       let val res = f ()
       in SqlitePager.endRead p; res
       end
       handle ex => (SqlitePager.endRead p handle SqlitePager.PagerError _ => (); raise ex))

  fun withWriteTx (p : SqlitePager.pager, f : unit -> 'a) : 'a =
    if SqlitePagerInternal.inWrite p then f ()
    else
      (SqlitePager.beginWrite p;
       let val res = f ()
       in SqlitePager.commit p; res
       end
       handle ex => (SqlitePager.rollback p handle SqlitePager.PagerError _ => (); raise ex))

  fun emptyCatalog (cookie : Word32.word) : catalog =
    {cookie = cookie,
     tableMap = StringMap.empty,
     indexMap = StringMap.empty,
     viewMap = StringMap.empty,
     triggerMap = StringMap.empty,
     triggersByTable = StringMap.empty}

  fun validateStrictType (tblName : string, colName : string, typeName : string) : unit =
    let
      val u = Ascii.toUpper (Ascii.trim typeName)
    in
      if u = "" then
        raise SchemaError ("missing datatype for " ^ tblName ^ "." ^ colName)
      else if u = "INT" orelse u = "INTEGER" orelse u = "REAL"
              orelse u = "TEXT" orelse u = "BLOB" orelse u = "ANY" then
        ()
      else
        raise SchemaError ("unknown datatype for " ^ tblName ^ "." ^ colName ^ ": \"" ^ typeName ^ "\"")
    end

  fun strictAffinity (strict : bool, typeName : string) : SqliteValue.affinity =
    if strict andalso Ascii.toUpper (Ascii.trim typeName) = "ANY" then
      SqliteValue.AffinityBlob
    else
      SqliteValue.affinityFromTypeName typeName

  fun splitHiddenTypeName (raw : string) : string * bool =
    let
      val toks = String.tokens Ascii.isSpace raw
      val hasHidden = List.exists (fn t => Ascii.toUpper t = "HIDDEN") toks
    in
      if not hasHidden then (raw, false)
      else
        let
          val kept = List.filter (fn t => Ascii.toUpper t <> "HIDDEN") toks
        in
          (String.concatWith " " kept, true)
        end
    end

  fun findColIdxInList (cols : (string * 'a) list, target : string) : int option =
    let
      val key = normName target
      fun loop (xs, i) =
        case xs of
          [] => NONE
        | (nm, _) :: rest =>
            if normName nm = key then SOME i else loop (rest, i + 1)
    in
      loop (cols, 0)
    end

  fun stripCollate (e : SqliteSql.expr) : SqliteSql.expr * string option =
    case e of
      SqliteSql.ECollate (inner, coll) =>
        let val (base, _) = stripCollate inner
        in (base, SOME coll)
        end
    | _ => (e, NONE)

  fun resolveOrderTerm (tblName : string,
                        colVec : (string * string) vector,
                        SqliteSql.OrderTerm {expr, order, ...}) : index_col_info =
    let
      val (base, explicitCollOpt) = stripCollate expr
      fun findColIdxVec target =
        let
          val key = normName target
          val n = Vector.length colVec
          fun loop i =
            if i >= n then NONE
            else if normName (#1 (Vector.sub (colVec, i))) = key then SOME i
            else loop (i + 1)
        in
          loop 0
        end
    in
      case base of
        SqliteSql.EColumn {schema = NONE, table = NONE, column = colName} =>
          (case findColIdxVec colName of
             SOME idx =>
               let
                 val (_, defColl) = Vector.sub (colVec, idx)
                 val coll = Option.getOpt (explicitCollOpt, defColl)
               in
                 {colIdx = SOME idx, expr = NONE, collation = coll, order = order}
               end
           | NONE =>
               raise SchemaError ("no such column: " ^ colName ^ " in table " ^ tblName))
      | SqliteSql.EColumn {table = SOME tRef, column = colName, ...} =>
          if normName tRef = normName tblName then
            (case findColIdxVec colName of
               SOME idx =>
                 let
                   val (_, defColl) = Vector.sub (colVec, idx)
                   val coll = Option.getOpt (explicitCollOpt, defColl)
                 in
                   {colIdx = SOME idx, expr = NONE, collation = coll, order = order}
                 end
             | NONE =>
                 raise SchemaError ("no such column: " ^ colName ^ " in table " ^ tblName))
          else
            raise SchemaError ("no such column: " ^ tRef ^ "." ^ colName)
      | _ =>
          {colIdx = NONE,
           expr = SOME base,
           collation = Option.getOpt (explicitCollOpt, "BINARY"),
           order = order}
    end

  fun lookupAutoindexRoot (roots : (string * SqlitePager.page_no) list, idxName : string) : SqlitePager.page_no =
    let
      val k = normName idxName
      fun loop xs =
        case xs of
          [] => 0w0
        | (nm, rp) :: rest => if normName nm = k then rp else loop rest
    in
      loop roots
    end

  fun resolveCreateTable {name : string,
                          columns : SqliteSql.col_def list,
                          constraints : SqliteSql.table_constraint list,
                          withoutRowid : bool,
                          strict : bool,
                          allowHidden : bool,
                          rootPage : SqlitePager.page_no,
                          sql : string,
                          autoindexRoots : (string * SqlitePager.page_no) list}
      : table_info * index_info list =
    let
      (* 1. Check duplicate column names & STRICT types *)
      val (_, colPairs) =
        List.foldl (fn (SqliteSql.ColDef {name = cName, typeName, constraints = cCons}, (seen, acc)) =>
          let
            val k = normName cName
            val () =
              if StringSet.member (seen, k) then
                raise SchemaError ("duplicate column name: " ^ cName)
              else ()
            val (cleanTypeName, isHidden) =
              if allowHidden then splitHiddenTypeName typeName
              else (typeName, false)
            val () =
              if strict then validateStrictType (name, cName, cleanTypeName) else ()
          in
            (StringSet.add (seen, k), (cName, (cleanTypeName, isHidden, cCons)) :: acc)
          end) (StringSet.empty, []) columns
      val colEntries = List.rev colPairs

      (* Helper: extract column collation *)
      fun getColCollation (cCons : SqliteSql.col_constraint list) : string =
        List.foldl (fn (cc, acc) =>
          case cc of
            SqliteSql.ColCollate c => c
          | _ => acc) "BINARY" cCons

      val colNamesAndColls : (string * string) list =
        List.map (fn (cName, (_, _, cCons)) => (cName, getColCollation cCons)) colEntries
      val colNamesAndCollsVec = Vector.fromList colNamesAndColls

      (* 2. Find PRIMARY KEY terms *)
      val colPkTerms : (int * SqliteSql.sort_order * bool) list =
        let
          fun loop (xs, i, acc) =
            case xs of
              [] => List.rev acc
            | (_, (_, _, cCons)) :: rest =>
                let
                  val pks =
                    List.foldl (fn (cc, pAcc) =>
                      case cc of
                        SqliteSql.ColPrimaryKey {order, autoIncrement, ...} =>
                          (i, order, autoIncrement) :: pAcc
                      | _ => pAcc) [] cCons
                in
                  loop (rest, i + 1, pks @ acc)
                end
        in
          loop (colEntries, 0, [])
        end

      val tblPkLists : SqliteSql.order_term list list =
        List.foldr (fn (tc, acc) =>
          case tc of
            SqliteSql.TblPrimaryKey {cols, ...} => cols :: acc
          | _ => acc) [] constraints

      val totalPkClauses = List.length colPkTerms + List.length tblPkLists
      val () =
        if totalPkClauses > 1 then
          raise SchemaError ("table \"" ^ name ^ "\" has more than one primary key")
        else ()

      val hasAutoInc =
        List.exists (fn (_, _, ai) => ai) colPkTerms

      (* Resolve PK columns as (colIdx, sortOrder) list *)
      val pkColsRaw : (int * SqliteSql.sort_order) list =
        case (colPkTerms, tblPkLists) of
          ([(idx, ord, _)], []) => [(idx, ord)]
        | ([], [terms]) =>
            let
              val () =
                if List.null terms then
                  raise SchemaError ("empty PRIMARY KEY on table " ^ name)
                else ()
            in
              List.map (fn t =>
                let val info = resolveOrderTerm (name, colNamesAndCollsVec, t)
                in
                  case #colIdx info of
                    SOME idx => (idx, #order info)
                  | NONE => raise SchemaError ("expressions prohibited in PRIMARY KEY")
                end) terms
            end
        | _ => []

      val pkCols : (int * SqliteSql.sort_order) list =
        if withoutRowid then
          let
            fun dedup ([], acc) = List.rev acc
              | dedup ((idx, ord) :: rest, acc) =
                  if List.exists (fn (x, _) => x = idx) acc then dedup (rest, acc)
                  else dedup (rest, (idx, ord) :: acc)
          in
            dedup (pkColsRaw, [])
          end
        else pkColsRaw

      val () =
        if withoutRowid andalso List.null pkCols then
          raise SchemaError ("PRIMARY KEY missing on table " ^ name)
        else ()

      (* Validate generated columns don't carry PK *)
      fun isGeneratedCol (cCons : SqliteSql.col_constraint list) : bool =
        List.exists (fn cc => case cc of SqliteSql.ColGenerated _ => true | _ => false) cCons

      val colEntryVec = Vector.fromList colEntries
      val () =
        List.app (fn (idx, _) =>
          let val (cName, (_, _, cCons)) = Vector.sub (colEntryVec, idx)
          in
            if isGeneratedCol cCons then
              raise SchemaError ("cannot define a PRIMARY KEY on generated column: " ^ cName)
            else ()
          end) pkCols

      val isTableLevelPk = List.null colPkTerms andalso not (List.null tblPkLists)

      val integerPkCol : int option =
        if not withoutRowid andalso List.length pkCols = 1 then
          let
            val (pkIdx, pkOrd) = List.hd pkCols
            val (_, (ty, _, _)) = Vector.sub (colEntryVec, pkIdx)
          in
            if (pkOrd = SqliteSql.Asc orelse isTableLevelPk)
               andalso Ascii.toUpper (Ascii.trim ty) = "INTEGER" then
              SOME pkIdx
            else NONE
          end
        else NONE

      val () =
        if hasAutoInc andalso not (Option.isSome integerPkCol) then
          raise SchemaError ("AUTOINCREMENT is only allowed on an INTEGER PRIMARY KEY")
        else ()

      fun pkOrderForCol (colIdx : int) : int =
        let
          fun loop (xs, pos) =
            case xs of
              [] => 0
            | (idx, _) :: rest => if idx = colIdx then pos else loop (rest, pos + 1)
        in
          loop (pkCols, 1)
        end

      (* 3. Resolve column_info list *)
      fun buildColInfo (colIdx : int, (cName, (typeName, isHidden, cCons))) : column_info =
        let
          val hasExplicitNotNull =
            List.exists (fn cc => case cc of SqliteSql.ColNotNull _ => true | _ => false) cCons
          val pkOrd = pkOrderForCol colIdx
          val isRowidAlias = (integerPkCol = SOME colIdx)
          val notNull =
            hasExplicitNotNull
            orelse (withoutRowid andalso pkOrd > 0)
            orelse (strict andalso pkOrd > 0 andalso not isRowidAlias)
          val defaultExpr =
            List.foldl (fn (cc, acc) =>
              case cc of SqliteSql.ColDefault e => SOME e | _ => acc) NONE cCons
          val collation = getColCollation cCons
          val generated =
            List.foldl (fn (cc, acc) =>
              case cc of
                SqliteSql.ColGenerated {expr, stored} =>
                  SOME (expr, if stored then GenStored else GenVirtual)
              | _ => acc) NONE cCons
        in
          {name = cName,
           typeName = typeName,
           affinity = strictAffinity (strict, typeName),
           notNull = notNull,
           defaultExpr = defaultExpr,
           primaryKeyOrder = pkOrd,
           collation = collation,
           generated = generated,
           hidden = isHidden}
        end

      val resolvedCols : column_info list =
        let
          fun loop (xs, i, acc) =
            case xs of
              [] => List.rev acc
            | x :: rest => loop (rest, i + 1, buildColInfo (i, x) :: acc)
        in
          loop (colEntries, 0, [])
        end

      (* 4. Collect CHECK expressions *)
      val colChecks : SqliteSql.expr list =
        List.foldr (fn ((_, (_, _, cCons)), acc) =>
          List.foldr (fn (cc, a) =>
            case cc of SqliteSql.ColCheck e => e :: a | _ => a) acc cCons) [] colEntries

      val tblChecks : SqliteSql.expr list =
        List.foldr (fn (tc, acc) =>
          case tc of SqliteSql.TblCheck e => e :: acc | _ => acc) [] constraints

      val checkExprs = colChecks @ tblChecks

      (* 5. Collect FOREIGN KEY metadata *)
      fun fkFromClause (id : int, fromCols : string list,
                        SqliteSql.FkClause {table, columns = toCols, onDelete, onUpdate,
                                            deferrable, initiallyDeferred}) : foreign_key_info =
        {id = id,
         table = table,
         fromCols = fromCols,
         toCols = toCols,
         onDelete = onDelete,
         onUpdate = onUpdate,
         deferrable = deferrable,
         initiallyDeferred = initiallyDeferred}

      val colFksRaw : (string list * SqliteSql.fk_clause) list =
        List.foldr (fn ((cName, (_, _, cCons)), acc) =>
          List.foldr (fn (cc, a) =>
            case cc of SqliteSql.ColForeignKey fk => ([cName], fk) :: a | _ => a) acc cCons)
          [] colEntries

      val tblFksRaw : (string list * SqliteSql.fk_clause) list =
        List.foldr (fn (tc, acc) =>
          case tc of SqliteSql.TblForeignKey {columns = fCols, fkRef} => (fCols, fkRef) :: acc | _ => acc)
          [] constraints

      val foreignKeys : foreign_key_info list =
        let
          fun loop (xs, id, acc) =
            case xs of
              [] => List.rev acc
            | (fc, fk) :: rest => loop (rest, id + 1, fkFromClause (id, fc, fk) :: acc)
        in
          loop (colFksRaw @ tblFksRaw, 0, [])
        end

      (* 6. Collect autoindexes in SQLite numbering order:
            column constraints first (in column order), then table constraints *)
      val autoIdxCounter = ref 1
      fun nextAutoName () : string =
        let
          val i = !autoIdxCounter
          val () = autoIdxCounter := i + 1
        in
          "sqlite_autoindex_" ^ name ^ "_" ^ Int.toString i
        end

      fun mkColAutoIdx (colIdx : int, isPk : bool, ord : SqliteSql.sort_order) : index_info =
        let
          val idxName = nextAutoName ()
          val (_, defColl) = Vector.sub (colNamesAndCollsVec, colIdx)
          val rp =
            if isPk andalso withoutRowid then rootPage
            else lookupAutoindexRoot (autoindexRoots, idxName)
        in
          {name = idxName,
           tableName = name,
           rootPage = rp,
           unique = true,
           isPrimaryKey = isPk,
           partialWhere = NONE,
           cols = [{colIdx = SOME colIdx, expr = NONE, collation = defColl, order = ord}],
           sql = NONE}
        end

      val colAutoIndexes : index_info list =
        let
          fun loopCols (xs, i, acc) =
            case xs of
              [] => List.rev acc
            | (_, (_, _, cCons)) :: rest =>
                let
                  val acc' =
                    List.foldl (fn (cc, a) =>
                      case cc of
                        SqliteSql.ColPrimaryKey {order, ...} =>
                          if integerPkCol = SOME i then a
                          else mkColAutoIdx (i, true, order) :: a
                      | SqliteSql.ColUnique _ =>
                          mkColAutoIdx (i, false, SqliteSql.Asc) :: a
                      | _ => a) acc cCons
                in
                  loopCols (rest, i + 1, acc')
                end
        in
          loopCols (colEntries, 0, [])
        end

      val tblAutoIndexes : index_info list =
        let
          fun mkTblAutoIdx (terms : SqliteSql.order_term list, isPk : bool) : index_info =
            let
              val idxName = nextAutoName ()
              val resolvedColsIdxRaw =
                List.map (fn t => resolveOrderTerm (name, colNamesAndCollsVec, t)) terms
              val resolvedColsIdx =
                if isPk andalso withoutRowid then
                  let
                    fun dedup ([], acc) = List.rev acc
                      | dedup ((ic : index_col_info) :: rest, acc) =
                          if List.exists (fn (x : index_col_info) => #colIdx x = #colIdx ic) acc then
                            dedup (rest, acc)
                          else
                            dedup (rest, ic :: acc)
                  in
                    dedup (resolvedColsIdxRaw, [])
                  end
                else resolvedColsIdxRaw
              val rp =
                if isPk andalso withoutRowid then rootPage
                else lookupAutoindexRoot (autoindexRoots, idxName)
            in
              {name = idxName,
               tableName = name,
               rootPage = rp,
               unique = true,
               isPrimaryKey = isPk,
               partialWhere = NONE,
               cols = resolvedColsIdx,
               sql = NONE}
            end
        in
          List.rev (List.foldl (fn (tc, acc) =>
            case tc of
              SqliteSql.TblPrimaryKey {cols, ...} =>
                if Option.isSome integerPkCol then acc
                else mkTblAutoIdx (cols, true) :: acc
            | SqliteSql.TblUnique {cols, ...} =>
                mkTblAutoIdx (cols, false) :: acc
            | _ => acc) [] constraints)
        end

      val autoIndexes = colAutoIndexes @ tblAutoIndexes

      val tblInfo : table_info =
        {name = name,
         rootPage = rootPage,
         columns = resolvedCols,
         integerPkCol = integerPkCol,
         autoIncrement = hasAutoInc,
         withoutRowid = withoutRowid,
         strict = strict,
         checkExprs = checkExprs,
         foreignKeys = foreignKeys,
         indexes = autoIndexes,
         virtualModule = NONE,
         sql = sql}
    in
      (tblInfo, autoIndexes)
    end

  fun resolveTableFromStmt {stmt : SqliteSql.stmt,
                            rootPage : SqlitePager.page_no,
                            sql : string,
                            autoindexRoots : (string * SqlitePager.page_no) list}
      : table_info * index_info list =
    case stmt of
      SqliteSql.SCreateTable {name, columns, constraints, withoutRowid, strict, ...} =>
        resolveCreateTable
          {name = name,
           columns = columns,
           constraints = constraints,
           withoutRowid = withoutRowid,
           strict = strict,
           allowHidden = false,
           rootPage = rootPage,
           sql = sql,
           autoindexRoots = autoindexRoots}
    | SqliteSql.SCreateVirtualTable {name, moduleName, moduleArgs, ...} =>
        ({name = name,
          rootPage = rootPage,
          columns = [],
          integerPkCol = NONE,
          autoIncrement = false,
          withoutRowid = false,
          strict = false,
          checkExprs = [],
          foreignKeys = [],
          indexes = [],
          virtualModule = SOME (moduleName, moduleArgs),
          sql = sql},
         [])
    | _ => raise SchemaError "expected CREATE TABLE or CREATE VIRTUAL TABLE statement"

  fun resolveIndexFromStmt {stmt : SqliteSql.stmt,
                            rootPage : SqlitePager.page_no,
                            sql : string,
                            table : table_info} : index_info =
    case stmt of
      SqliteSql.SCreateIndex {unique, name, columns, whereExpr, ...} =>
        let
          val () =
            if Option.isSome (#virtualModule table) then
              raise SchemaError ("cannot create index on virtual table " ^ #name table)
            else ()
          val colNamesAndCollsVec =
            Vector.fromList (List.map (fn c => (#name c, #collation c)) (#columns table))
          val resolvedCols =
            List.map (fn t => resolveOrderTerm (#name table, colNamesAndCollsVec, t)) columns
        in
          {name = name,
           tableName = #name table,
           rootPage = rootPage,
           unique = unique,
           isPrimaryKey = false,
           partialWhere = whereExpr,
           cols = resolvedCols,
           sql = SOME sql}
        end
    | _ => raise SchemaError "expected CREATE INDEX statement"

  fun resolveViewFromStmt {stmt : SqliteSql.stmt, sql : string} : view_info =
    case stmt of
      SqliteSql.SCreateView {name, columns, query, ...} =>
        {name = name, colNames = columns, query = query, sql = sql}
    | _ => raise SchemaError "expected CREATE VIEW statement"

  fun resolveTriggerFromStmt {stmt : SqliteSql.stmt, sql : string} : trigger_info =
    case stmt of
      SqliteSql.SCreateTrigger {name, timing, event, table, whenExpr, body, ...} =>
        {name = name,
         tableName = table,
         timing = timing,
         event = event,
         whenExpr = whenExpr,
         body = body,
         sql = sql}
    | _ => raise SchemaError "expected CREATE TRIGGER statement"

  fun readSchemaRows (bt : SqliteBtree.btree) : (Int64.int * schema_row) list =
    let
      val p = SqliteBtree.pager bt
    in
      withReadTx (p, fn () =>
        if SqlitePager.pageCount p = 0w0 then []
        else
          let
            val cur = SqliteBtree.openCursor
              {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = false}
            fun collect acc =
              let
                val rid = SqliteBtree.currentRowid cur
                val recVals = SqliteBtree.currentRecord cur
                val row =
                  case recVals of
                    [SqliteValue.Text rType,
                     SqliteValue.Text rName,
                     SqliteValue.Text rTbl,
                     rpVal,
                     sqlVal] =>
                      let
                        val rp : Word32.word =
                          case rpVal of
                            SqliteValue.Int n =>
                              if n < (0 : Int64.int) then 0w0
                              else if n > (4294967295 : Int64.int) then
                                raise SchemaError "corrupt rootpage in sqlite_schema"
                              else Word32.fromLargeInt (Int64.toLarge n)
                          | SqliteValue.Null => 0w0
                          | _ => raise SchemaError "corrupt rootpage in sqlite_schema"
                        val sqlOpt : string option =
                          case sqlVal of
                            SqliteValue.Text s => SOME s
                          | SqliteValue.Null => NONE
                          | _ => raise SchemaError "corrupt sql in sqlite_schema"
                      in
                        {rowType = rType, name = rName, tblName = rTbl, rootPage = rp, sql = sqlOpt}
                      end
                  | _ => raise SchemaError "corrupt row shape in sqlite_schema"
                val acc' = (rid, row) :: acc
              in
                if SqliteBtree.next cur then collect acc'
                else List.rev acc'
              end
            val res =
              if SqliteBtree.first cur then collect [] else []
            val () = SqliteBtree.closeCursor cur
          in
            res
          end)
    end

  fun parseOneSchema (sql : string) : SqliteSql.stmt =
    SqliteSql.parseOne sql
    handle SqliteSql.ParseError {message, ...} =>
      raise SchemaError ("malformed DDL in sqlite_schema: " ^ message)

  fun buildCatalogFromRows (cookie : Word32.word, rows : schema_row list) : catalog =
    let
      val tableRows = List.filter (fn r => normName (#rowType r) = "table") rows
      val indexRows = List.filter (fn r => normName (#rowType r) = "index") rows
      val viewRows = List.filter (fn r => normName (#rowType r) = "view") rows
      val triggerRows = List.filter (fn r => normName (#rowType r) = "trigger") rows

      val autoIdxRows = List.filter (fn r => not (Option.isSome (#sql r))) indexRows
      val explicitIdxRows = List.filter (fn r => Option.isSome (#sql r)) indexRows

      val autoRootsMap : (string * SqlitePager.page_no) list StringMap.map =
        StringMap.map List.rev
          (List.foldl (fn (r, m) =>
            let
              val tk = normName (#tblName r)
              val prev = Option.getOpt (StringMap.find (m, tk), [])
            in
              StringMap.insert (m, tk, (#name r, #rootPage r) :: prev)
            end) StringMap.empty autoIdxRows)

      fun autoRootsForTable (tName : string) : (string * SqlitePager.page_no) list =
        Option.getOpt (StringMap.find (autoRootsMap, normName tName), [])

      (* Pass 1: Tables *)
      val (tMap0, iMap0) =
        List.foldl (fn (r, (tm, im)) =>
          case #sql r of
            NONE => (tm, im)
          | SOME sql =>
              let
                val st = parseOneSchema sql
                val (tInfo, autoIdxs) =
                  resolveTableFromStmt
                    {stmt = st,
                     rootPage = #rootPage r,
                     sql = sql,
                     autoindexRoots = autoRootsForTable (#name r)}
                val tm' = StringMap.insert (tm, normName (#name tInfo), tInfo)
                val im' =
                  List.foldl (fn (ix, m) => StringMap.insert (m, normName (#name ix), ix)) im autoIdxs
              in
                (tm', im')
              end) (StringMap.empty, StringMap.empty) tableRows

      (* Pass 2: Explicit Indexes *)
      val (extraIdxsRev, iMap1) =
        List.foldl (fn (r, (em, im)) =>
          case #sql r of
            NONE => (em, im)
          | SOME sql =>
              let
                val st = parseOneSchema sql
                val tk = normName (#tblName r)
              in
                case StringMap.find (tMap0, tk) of
                  NONE => (em, im)
                | SOME tbl =>
                    let
                      val ix = resolveIndexFromStmt
                        {stmt = st, rootPage = #rootPage r, sql = sql, table = tbl}
                      val prev = Option.getOpt (StringMap.find (em, tk), [])
                    in
                      (StringMap.insert (em, tk, ix :: prev),
                       StringMap.insert (im, normName (#name ix), ix))
                    end
              end) (StringMap.empty, iMap0) explicitIdxRows

      val tMap1 =
        StringMap.foldli (fn (tk, revIdxs, tm) =>
          case StringMap.find (tm, tk) of
            NONE => tm
          | SOME tbl =>
              let
                val tbl' : table_info =
                  {name = #name tbl,
                   rootPage = #rootPage tbl,
                   columns = #columns tbl,
                   integerPkCol = #integerPkCol tbl,
                   autoIncrement = #autoIncrement tbl,
                   withoutRowid = #withoutRowid tbl,
                   strict = #strict tbl,
                   checkExprs = #checkExprs tbl,
                   foreignKeys = #foreignKeys tbl,
                   indexes = #indexes tbl @ List.rev revIdxs,
                   virtualModule = #virtualModule tbl,
                   sql = #sql tbl}
              in
                StringMap.insert (tm, tk, tbl')
              end) tMap0 extraIdxsRev

      (* Pass 3: Views *)
      val vMap =
        List.foldl (fn (r, vm) =>
          case #sql r of
            NONE => vm
          | SOME sql =>
              let
                val st = parseOneSchema sql
                val vInfo = resolveViewFromStmt {stmt = st, sql = sql}
              in
                StringMap.insert (vm, normName (#name vInfo), vInfo)
              end) StringMap.empty viewRows

      (* Pass 4: Triggers *)
      val (trMap, trByTblRev) =
        List.foldl (fn (r, (trm, tbtm)) =>
          case #sql r of
            NONE => (trm, tbtm)
          | SOME sql =>
              let
                val st = parseOneSchema sql
                val trInfo = resolveTriggerFromStmt {stmt = st, sql = sql}
                val tk = normName (#tableName trInfo)
                val existing = Option.getOpt (StringMap.find (tbtm, tk), [])
              in
                (StringMap.insert (trm, normName (#name trInfo), trInfo),
                 StringMap.insert (tbtm, tk, trInfo :: existing))
              end) (StringMap.empty, StringMap.empty) triggerRows
      val trByTbl = StringMap.map List.rev trByTblRev
    in
      {cookie = cookie,
       tableMap = tMap1,
       indexMap = iMap1,
       viewMap = vMap,
       triggerMap = trMap,
       triggersByTable = trByTbl}
    end

  fun load (bt : SqliteBtree.btree) : catalog =
    let
      val p = SqliteBtree.pager bt
    in
      withReadTx (p, fn () =>
        if SqlitePager.pageCount p = 0w0 then emptyCatalog 0w0
        else
          let
            val hdr = SqlitePager.dbHeader p
            val cookie = #schemaCookie hdr
            val rows = List.map #2 (readSchemaRows bt)
          in
            buildCatalogFromRows (cookie, rows)
          end)
    end

  fun tables (cat : catalog) : table_info list =
    StringMap.values (#tableMap cat)

  fun indexes (cat : catalog) : index_info list =
    StringMap.values (#indexMap cat)

  fun views (cat : catalog) : view_info list =
    StringMap.values (#viewMap cat)

  fun triggers (cat : catalog) : trigger_info list =
    StringMap.values (#triggerMap cat)

  fun findTable (cat : catalog, name : string) : table_info option =
    StringMap.find (#tableMap cat, normName name)

  fun findIndex (cat : catalog, name : string) : index_info option =
    StringMap.find (#indexMap cat, normName name)

  fun findView (cat : catalog, name : string) : view_info option =
    StringMap.find (#viewMap cat, normName name)

  fun findTrigger (cat : catalog, name : string) : trigger_info option =
    StringMap.find (#triggerMap cat, normName name)

  fun triggersFor (cat : catalog, tableName : string) : trigger_info list =
    Option.getOpt (StringMap.find (#triggersByTable cat, normName tableName), [])

  fun schemaCookie (cat : catalog) : Word32.word = #cookie cat

  fun findColumnIdx (tbl : table_info, colName : string) : int option =
    let
      val k = normName colName
      fun loop (cs, i) =
        case cs of
          [] => NONE
        | c :: rest => if normName (#name c) = k then SOME i else loop (rest, i + 1)
    in
      loop (#columns tbl, 0)
    end

  fun isVirtualCol (c : column_info) : bool =
    case #generated c of
      SOME (_, GenVirtual) => true
    | _ => false

  fun physicalColIndices (tbl : table_info) : int option list =
    let
      fun loop (cs, physIdx, acc) =
        case cs of
          [] => List.rev acc
        | c :: rest =>
            if isVirtualCol c then loop (rest, physIdx, NONE :: acc)
            else loop (rest, physIdx + 1, SOME physIdx :: acc)
    in
      loop (#columns tbl, 0, [])
    end

  fun physicalColCount (tbl : table_info) : int =
    List.foldl (fn (c, n) => if isVirtualCol c then n else n + 1) 0 (#columns tbl)

  fun tablePrimaryKeyCols (tbl : table_info) : (int * SqliteSql.sort_order * string) list =
    let
      val indexedCols =
        let
          fun loop (cs, i, acc) =
            case cs of
              [] => acc
            | c :: rest =>
                if #primaryKeyOrder c > 0 then
                  loop (rest, i + 1, (#primaryKeyOrder c, i, #collation c) :: acc)
                else loop (rest, i + 1, acc)
        in
          loop (#columns tbl, 0, [])
        end
      val sorted = ListSort.sort (fn ((p1, _, _), (p2, _, _)) => Int.compare (p1, p2)) indexedCols
      val pkIdxOpt =
        List.find (fn ix => #isPrimaryKey ix) (#indexes tbl)
    in
      case pkIdxOpt of
        SOME ix =>
          List.map (fn ic =>
            let val ci = Option.getOpt (#colIdx ic, 0)
            in (ci, #order ic, #collation ic)
            end) (#cols ix)
      | NONE =>
          List.map (fn (_, i, coll) => (i, SqliteSql.Asc, coll)) sorted
    end

  fun withoutRowidStorageOrder (tbl : table_info) : int list =
    let
      val pkColsRaw = List.map #1 (tablePrimaryKeyCols tbl)
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: xs, acc) =
            if List.exists (fn y => y = x) acc then dedup (xs, acc)
            else dedup (xs, x :: acc)
      val pkCols = dedup (pkColsRaw, [])
      fun isInPk i = List.exists (fn p => p = i) pkCols
      fun restCols (cs, i, acc) =
        case cs of
          [] => List.rev acc
        | c :: rest =>
            if isInPk i orelse isVirtualCol c then restCols (rest, i + 1, acc)
            else restCols (rest, i + 1, i :: acc)
    in
      pkCols @ restCols (#columns tbl, 0, [])
    end

  fun flipOrder (ord : order) : order =
    case ord of
      LESS => GREATER
    | GREATER => LESS
    | EQUAL => EQUAL

  fun indexKeyCmp (tbl : table_info,
                   idx : index_info,
                   getCollation : string -> SqliteValue.collation) : SqliteBtree.key_cmp =
    let
      val keySpecs : (SqliteValue.collation * SqliteSql.sort_order) list =
        List.map (fn c => (getCollation (#collation c), #order c)) (#cols idx)
      val isWithoutRowidPk = (#withoutRowid tbl) andalso (#isPrimaryKey idx)
      val tailSpecs : (SqliteValue.collation * SqliteSql.sort_order) list =
        if isWithoutRowidPk then []
        else if #withoutRowid tbl then
          List.map (fn (_, ord, coll) => (getCollation coll, ord)) (tablePrimaryKeyCols tbl)
        else
          [(SqliteValue.binaryCollation, SqliteSql.Asc)]
      val allSpecs = keySpecs @ tailSpecs
      val fullKeyLen = List.length allSpecs
      fun cmp (a : SqliteValue.value list, b : SqliteValue.value list) : order =
        let
          fun loop (xs, ys, specs, pos) =
            if pos >= fullKeyLen then EQUAL
            else
              case (xs, ys, specs) of
                ([], [], _) => EQUAL
              | ([], _, _) => LESS
              | (_, [], _) => GREATER
              | (x :: xr, y :: yr, (coll, dir) :: sr) =>
                  let
                    val ord0 = SqliteValue.compareWith coll (x, y)
                    val ord = case dir of SqliteSql.Asc => ord0 | SqliteSql.Desc => flipOrder ord0
                  in
                    case ord of
                      EQUAL => loop (xr, yr, sr, pos + 1)
                    | _ => ord
                  end
              | (x :: xr, y :: yr, []) =>
                  (case SqliteValue.compare (x, y) of
                     EQUAL => loop (xr, yr, [], pos + 1)
                   | ord => ord)
        in
          loop (a, b, allSpecs, 0)
        end
    in
      cmp
    end

  fun parseVtabColumns (schemaSql : string) : column_info list =
    let
      val st =
        SqliteSql.parseOne schemaSql
        handle SqliteSql.ParseError {message, ...} =>
          raise SchemaError ("malformed virtual table schema SQL: " ^ message)
    in
      case st of
        SqliteSql.SCreateTable {name, columns, constraints, withoutRowid, strict, ...} =>
          let
            val (tblInfo, _) =
              resolveCreateTable
                {name = name,
                 columns = columns,
                 constraints = constraints,
                 withoutRowid = withoutRowid,
                 strict = strict,
                 allowHidden = true,
                 rootPage = 0w0,
                 sql = schemaSql,
                 autoindexRoots = []}
          in
            #columns tblInfo
          end
      | _ => raise SchemaError "virtual table schemaSql must be CREATE TABLE"
    end

  fun withVtabColumns (cat : catalog, tableName : string, schemaSql : string) : catalog =
    let
      val k = normName tableName
      val cols = parseVtabColumns schemaSql
    in
      case StringMap.find (#tableMap cat, k) of
        NONE => cat
      | SOME tbl =>
          let
            val tbl' : table_info =
              {name = #name tbl,
               rootPage = #rootPage tbl,
               columns = cols,
               integerPkCol = #integerPkCol tbl,
               autoIncrement = #autoIncrement tbl,
               withoutRowid = #withoutRowid tbl,
               strict = #strict tbl,
               checkExprs = #checkExprs tbl,
               foreignKeys = #foreignKeys tbl,
               indexes = #indexes tbl,
               virtualModule = #virtualModule tbl,
               sql = #sql tbl}
          in
            {cookie = #cookie cat,
             tableMap = StringMap.insert (#tableMap cat, k, tbl'),
             indexMap = #indexMap cat,
             viewMap = #viewMap cat,
             triggerMap = #triggerMap cat,
             triggersByTable = #triggersByTable cat}
          end
    end
end

(* SQLite 3 catalog (`sqlite_schema` / `sqlite_master`) loader and schema
   metadata structures for tables, indexes, views, triggers, and constraints.

   Implements: SQLITE_SCHEMA *)
structure SqliteSchema : SQLITE_SCHEMA =
struct
  datatype generated_kind = datatype SqliteSchemaInternal.generated_kind

  type column_info = SqliteSchemaInternal.column_info
  type foreign_key_info = SqliteSchemaInternal.foreign_key_info
  type index_col_info = SqliteSchemaInternal.index_col_info
  type index_info = SqliteSchemaInternal.index_info
  type table_info = SqliteSchemaInternal.table_info
  type view_info = SqliteSchemaInternal.view_info
  type trigger_info = SqliteSchemaInternal.trigger_info
  type catalog = SqliteSchemaInternal.catalog

  val load = SqliteSchemaInternal.load
  val tables = SqliteSchemaInternal.tables
  val findTable = SqliteSchemaInternal.findTable
  val findIndex = SqliteSchemaInternal.findIndex
  val findView = SqliteSchemaInternal.findView
  val triggersFor = SqliteSchemaInternal.triggersFor
  val schemaCookie = SqliteSchemaInternal.schemaCookie
end
