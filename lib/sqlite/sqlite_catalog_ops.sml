(* file: lib/sqlite/sqlite_catalog_ops.sml *)
(* Internal DDL catalog mutation helpers updating `sqlite_schema` (Page 1),
   allocating/dropping B-tree root pages, bumping `schema_cookie`, and rewriting
   schema SQL for `ALTER TABLE` and `DROP` statements. *)
structure SqliteCatalogOps =
struct
  structure S = SqliteSchemaInternal

  val norm = SqliteUtil.norm

  fun sqlOfStmt (rawSql : string option, st : SqliteSql.stmt) : string =
    case rawSql of
      SOME s => s
    | NONE => SqliteSql.formatStmt st

  fun ensurePage1Ready (bt : SqliteBtree.btree) : unit =
    let
      val p = SqliteBtree.pager bt
    in
      if SqlitePager.pageCount p = 0w0 then
        ignore (SqliteBtree.clearTable (bt, 0w1))
      else
        let
          val pg1 = SqlitePager.getPage (p, 0w1)
          val hasMagic =
            Word8Vector.length pg1 >= 16 andalso
            Word8Vector.sub (pg1, 0) = Word8.fromInt (Char.ord #"S")
        in
          if not hasMagic orelse Binary.getU8 (pg1, SqliteFormat.headerSize) = 0 then
            ignore (SqliteBtree.clearTable (bt, 0w1))
          else ()
        end
    end

  fun bumpSchemaCookie (bt : SqliteBtree.btree) : Word32.word =
    let
      val p = SqliteBtree.pager bt
    in
      S.withWriteTx (p, fn () =>
        let
          val () = ensurePage1Ready bt
          val hdr = SqlitePager.dbHeader p
          val nextCookie = Word32.+ (#schemaCookie hdr, 0w1)
          val newHdr : SqliteFormat.db_header =
            {pageSize = #pageSize hdr,
             writeVersion = #writeVersion hdr,
             readVersion = #readVersion hdr,
             reservedSpace = #reservedSpace hdr,
             maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac hdr,
             minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac hdr,
             leafPayloadFrac = #leafPayloadFrac hdr,
             fileChangeCounter = #fileChangeCounter hdr,
             databaseSizePages = #databaseSizePages hdr,
             firstFreelistTrunk = #firstFreelistTrunk hdr,
             totalFreelistPages = #totalFreelistPages hdr,
             schemaCookie = nextCookie,
             schemaFormat = #schemaFormat hdr,
             defaultCacheSize = #defaultCacheSize hdr,
             largestRootPage = #largestRootPage hdr,
             textEncoding = #textEncoding hdr,
             userVersion = #userVersion hdr,
             incrementalVacuum = #incrementalVacuum hdr,
             applicationId = #applicationId hdr,
             versionValidFor = #versionValidFor hdr,
             sqliteVersionNumber = #sqliteVersionNumber hdr}
        in
          SqlitePager.setDbHeader (p, newHdr);
          nextCookie
        end)
    end

  fun encodeSchemaRow (enc : SqliteValue.text_encoding, row : S.schema_row) : Word8Vector.vector =
    SqliteFormat.encodeRecord
      (enc,
       [SqliteValue.Text (#rowType row),
        SqliteValue.Text (#name row),
        SqliteValue.Text (#tblName row),
        SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt (#rootPage row))),
        case #sql row of
          NONE => SqliteValue.Null
        | SOME s => SqliteValue.Text s])

  fun nextSchemaRowid (bt : SqliteBtree.btree) : Int64.int =
    let
      val cur = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = false}
      val nxt =
        if SqliteBtree.last cur then SqliteBtree.currentRowid cur + (1 : Int64.int)
        else (1 : Int64.int)
      val () = SqliteBtree.closeCursor cur
    in
      nxt
    end

  fun insertSchemaRow (bt : SqliteBtree.btree, row : S.schema_row) : unit =
    let
      val p = SqliteBtree.pager bt
      val () = ensurePage1Ready bt
      val hdr = SqlitePager.dbHeader p
      val rid = nextSchemaRowid bt
      val payload = encodeSchemaRow (#textEncoding hdr, row)
      val cur = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
    in
      SqliteBtree.insertTable (cur, rid, payload);
      SqliteBtree.closeCursor cur
    end

  fun updateSchemaRowByRowid (bt : SqliteBtree.btree, rid : Int64.int, row : S.schema_row) : unit =
    let
      val p = SqliteBtree.pager bt
      val hdr = SqlitePager.dbHeader p
      val payload = encodeSchemaRow (#textEncoding hdr, row)
      val cur = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
    in
      SqliteBtree.insertTable (cur, rid, payload);
      SqliteBtree.closeCursor cur
    end

  fun deleteSchemaRowsByRowids (bt : SqliteBtree.btree, rids : Int64.int list) : unit =
    if List.null rids then ()
    else
      let
        val cur = SqliteBtree.openCursor
          {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      in
        List.app (fn rid =>
          case SqliteBtree.seekRowid (cur, rid) of
            SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
          | _ => ()) rids;
        SqliteBtree.closeCursor cur
      end

  fun objectExistsInNamespace (cat : S.catalog, name : string) : string option =
    case S.findTable (cat, name) of
      SOME _ => SOME "table"
    | NONE =>
        case S.findView (cat, name) of
          SOME _ => SOME "view"
        | NONE =>
            case S.findIndex (cat, name) of
              SOME _ => SOME "index"
            | NONE => NONE

  fun checkNotReserved (name : string) : unit =
    if S.isReservedSqliteName name then
      raise S.SchemaError ("object name reserved for internal use: " ^ name)
    else ()

  fun ensureSqliteSequence (bt : SqliteBtree.btree) : S.catalog =
    let
      val p = SqliteBtree.pager bt
    in
      S.withWriteTx (p, fn () =>
        let
          val () = ensurePage1Ready bt
          val cat = S.load bt
        in
          case S.findTable (cat, "sqlite_sequence") of
            SOME _ => cat
          | NONE =>
              let
                val seqRoot = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
                val seqSql = "CREATE TABLE sqlite_sequence(name,seq)"
              in
                insertSchemaRow (bt,
                  {rowType = "table",
                   name = "sqlite_sequence",
                   tblName = "sqlite_sequence",
                   rootPage = seqRoot,
                   sql = SOME seqSql});
                ignore (bumpSchemaCookie bt);
                S.load bt
              end
        end)
    end

  fun getSequenceSeq (bt : SqliteBtree.btree, cat : S.catalog, tableName : string) : Int64.int option =
    case S.findTable (cat, "sqlite_sequence") of
      NONE => NONE
    | SOME seqTbl =>
        let
          val p = SqliteBtree.pager bt
          val k = norm tableName
        in
          S.withReadTx (p, fn () =>
            let
              val cur = SqliteBtree.openCursor
                {tree = bt, root = #rootPage seqTbl, kind = SqliteBtree.TableTree,
                 cmp = NONE, writable = false}
              fun loop () =
                case SqliteBtree.currentRecord cur of
                  [SqliteValue.Text nm, SqliteValue.Int seq] =>
                    if norm nm = k then SOME seq
                    else if SqliteBtree.next cur then loop ()
                    else NONE
                | _ => if SqliteBtree.next cur then loop () else NONE
              val res = if SqliteBtree.first cur then loop () else NONE
              val () = SqliteBtree.closeCursor cur
            in
              res
            end)
        end

  fun setSequenceSeq (bt : SqliteBtree.btree, cat0 : S.catalog, tableName : string, seq : Int64.int)
      : S.catalog =
    let
      val p = SqliteBtree.pager bt
    in
      S.withWriteTx (p, fn () =>
        let
          val cat =
            case S.findTable (cat0, "sqlite_sequence") of
              SOME _ => cat0
            | NONE => ensureSqliteSequence bt
          val seqTbl =
            case S.findTable (cat, "sqlite_sequence") of
              SOME t => t
            | NONE => raise S.SchemaError "failed to create sqlite_sequence"
          val hdr = SqlitePager.dbHeader p
          val enc = #textEncoding hdr
          val k = norm tableName
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage seqTbl, kind = SqliteBtree.TableTree,
             cmp = NONE, writable = true}
          fun findExisting () =
            case SqliteBtree.currentRecord cur of
              [SqliteValue.Text nm, _] =>
                if norm nm = k then SOME (SqliteBtree.currentRowid cur)
                else if SqliteBtree.next cur then findExisting ()
                else NONE
            | _ => if SqliteBtree.next cur then findExisting () else NONE
          val existingRidOpt = if SqliteBtree.first cur then findExisting () else NONE
          val nextRid =
            case existingRidOpt of
              SOME rid => rid
            | NONE =>
                if SqliteBtree.last cur then SqliteBtree.currentRowid cur + (1 : Int64.int)
                else (1 : Int64.int)
          val payload = SqliteFormat.encodeRecord (enc, [SqliteValue.Text tableName, SqliteValue.Int seq])
        in
          SqliteBtree.insertTable (cur, nextRid, payload);
          SqliteBtree.closeCursor cur;
          cat
        end)
    end

  fun deleteSequenceEntry (bt : SqliteBtree.btree, cat : S.catalog, tableName : string) : unit =
    case S.findTable (cat, "sqlite_sequence") of
      NONE => ()
    | SOME seqTbl =>
        let
          val k = norm tableName
          val cur = SqliteBtree.openCursor
            {tree = bt, root = #rootPage seqTbl, kind = SqliteBtree.TableTree,
             cmp = NONE, writable = true}
          fun findRids acc =
            let
              val rid = SqliteBtree.currentRowid cur
              val acc' =
                case SqliteBtree.currentRecord cur of
                  SqliteValue.Text nm :: _ => if norm nm = k then rid :: acc else acc
                | _ => acc
            in
              if SqliteBtree.next cur then findRids acc' else List.rev acc'
            end
          val rids = if SqliteBtree.first cur then findRids [] else []
        in
          List.app (fn rid =>
            case SqliteBtree.seekRowid (cur, rid) of
              SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
            | _ => ()) rids;
          SqliteBtree.closeCursor cur
        end

  fun createTable {bt : SqliteBtree.btree,
                   stmt : SqliteSql.stmt,
                   rawSql : string option,
                   asSelectCols : SqliteSql.col_def list option}
      : S.catalog * S.table_info option =
    case stmt of
      SqliteSql.SCreateTable {temp = _, ifNotExists, schema = _, name, columns, constraints,
                              withoutRowid, strict, asSelect} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = checkNotReserved name
              val () = ensurePage1Ready bt
              val cat = S.load bt
            in
              case objectExistsInNamespace (cat, name) of
                SOME "index" =>
                  raise S.SchemaError ("there is already an index named " ^ name)
              | SOME kind =>
                  if ifNotExists then (cat, NONE)
                  else raise S.SchemaError (kind ^ " " ^ name ^ " already exists")
              | NONE =>
                  let
                    val effCols =
                      if not (List.null columns) then columns
                      else
                        case (asSelect, asSelectCols) of
                          (SOME _, SOME cs) => cs
                        | (SOME _, NONE) =>
                            raise S.SchemaError "CREATE TABLE AS SELECT requires resolved column definitions"
                        | (NONE, _) =>
                            raise S.SchemaError ("CREATE TABLE " ^ name ^ " has no columns")
                    val effStmt = SqliteSql.SCreateTable
                      {temp = false,
                       ifNotExists = false,
                       schema = NONE,
                       name = name,
                       columns = effCols,
                       constraints = constraints,
                       withoutRowid = withoutRowid,
                       strict = strict,
                       asSelect = NONE}
                    val sql =
                      case (rawSql, asSelect) of
                        (SOME s, NONE) => s
                      | _ => SqliteSql.formatStmt effStmt
                    (* Pre-validate and resolve metadata before allocating pages *)
                    val (_, protoAutoIndexes) =
                      S.resolveTableFromStmt
                        {stmt = effStmt, rootPage = 0w0, sql = sql, autoindexRoots = []}
                    val treeKind =
                      if withoutRowid then SqliteBtree.IndexTree else SqliteBtree.TableTree
                    val tblRoot = SqliteBtree.createTable (bt, treeKind)
                    val () = insertSchemaRow (bt,
                      {rowType = "table",
                       name = name,
                       tblName = name,
                       rootPage = tblRoot,
                       sql = SOME sql})
                    val () =
                      List.app (fn (ix : S.index_info) =>
                        if withoutRowid andalso #isPrimaryKey ix then ()
                        else
                          let
                            val idxRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
                          in
                            insertSchemaRow (bt,
                              {rowType = "index",
                               name = #name ix,
                               tblName = name,
                               rootPage = idxRoot,
                               sql = NONE})
                          end) protoAutoIndexes
                    val hasAutoInc =
                      List.exists (fn SqliteSql.ColDef {constraints = cCons, ...} =>
                        List.exists (fn cc =>
                          case cc of
                            SqliteSql.ColPrimaryKey {autoIncrement = true, ...} => true
                          | _ => false) cCons) effCols
                    val () = if hasAutoInc then ignore (ensureSqliteSequence bt) else ()
                    val _ = bumpSchemaCookie bt
                    val newCat = S.load bt
                  in
                    (newCat, S.findTable (newCat, name))
                  end
            end)
        end
    | _ => raise S.SchemaError "createTable expected SCreateTable"

  fun createVirtualTable {bt : SqliteBtree.btree,
                          stmt : SqliteSql.stmt,
                          rawSql : string option}
      : S.catalog * S.table_info option =
    case stmt of
      SqliteSql.SCreateVirtualTable {ifNotExists, schema = _, name, moduleName = _, moduleArgs = _} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = checkNotReserved name
              val () = ensurePage1Ready bt
              val cat = S.load bt
            in
              case objectExistsInNamespace (cat, name) of
                SOME "index" =>
                  raise S.SchemaError ("there is already an index named " ^ name)
              | SOME kind =>
                  if ifNotExists then (cat, NONE)
                  else raise S.SchemaError (kind ^ " " ^ name ^ " already exists")
              | NONE =>
                  let
                    val sql = sqlOfStmt (rawSql, stmt)
                  in
                    insertSchemaRow (bt,
                      {rowType = "table",
                       name = name,
                       tblName = name,
                       rootPage = 0w0,
                       sql = SOME sql});
                    ignore (bumpSchemaCookie bt);
                    let val newCat = S.load bt
                    in (newCat, S.findTable (newCat, name))
                    end
                  end
            end)
        end
    | _ => raise S.SchemaError "createVirtualTable expected SCreateVirtualTable"

  fun createIndex {bt : SqliteBtree.btree,
                   stmt : SqliteSql.stmt,
                   rawSql : string option}
      : S.catalog * S.index_info option =
    case stmt of
      SqliteSql.SCreateIndex {unique = _, ifNotExists, schema = _, name, table, columns = _, whereExpr = _} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = checkNotReserved name
              val () = ensurePage1Ready bt
              val cat = S.load bt
            in
              case objectExistsInNamespace (cat, name) of
                SOME "index" =>
                  if ifNotExists then (cat, NONE)
                  else raise S.SchemaError ("index " ^ name ^ " already exists")
              | SOME kind =>
                  raise S.SchemaError ("there is already a " ^ kind ^ " named " ^ name)
              | NONE =>
                  (case S.findTable (cat, table) of
                     NONE => raise S.SchemaError ("no such table: " ^ table)
                   | SOME tbl =>
                       let
                         val sql = sqlOfStmt (rawSql, stmt)
                         (* Validate columns/table before allocating index page *)
                         val _ = S.resolveIndexFromStmt
                           {stmt = stmt, rootPage = 0w0, sql = sql, table = tbl}
                         val idxRoot = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
                       in
                         insertSchemaRow (bt,
                           {rowType = "index",
                            name = name,
                            tblName = #name tbl,
                            rootPage = idxRoot,
                            sql = SOME sql});
                         ignore (bumpSchemaCookie bt);
                         let val newCat = S.load bt
                         in (newCat, S.findIndex (newCat, name))
                         end
                       end)
            end)
        end
    | _ => raise S.SchemaError "createIndex expected SCreateIndex"

  fun createView {bt : SqliteBtree.btree,
                  stmt : SqliteSql.stmt,
                  rawSql : string option}
      : S.catalog * S.view_info option =
    case stmt of
      SqliteSql.SCreateView {temp = _, ifNotExists, schema = _, name, columns = _, query = _} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = checkNotReserved name
              val () = ensurePage1Ready bt
              val cat = S.load bt
            in
              case objectExistsInNamespace (cat, name) of
                SOME "index" =>
                  raise S.SchemaError ("there is already an index named " ^ name)
              | SOME kind =>
                  if ifNotExists then (cat, NONE)
                  else raise S.SchemaError (kind ^ " " ^ name ^ " already exists")
              | NONE =>
                  let
                    val sql = sqlOfStmt (rawSql, stmt)
                  in
                    insertSchemaRow (bt,
                      {rowType = "view",
                       name = name,
                       tblName = name,
                       rootPage = 0w0,
                       sql = SOME sql});
                    ignore (bumpSchemaCookie bt);
                    let val newCat = S.load bt
                    in (newCat, S.findView (newCat, name))
                    end
                  end
            end)
        end
    | _ => raise S.SchemaError "createView expected SCreateView"

  fun createTrigger {bt : SqliteBtree.btree,
                     stmt : SqliteSql.stmt,
                     rawSql : string option}
      : S.catalog * S.trigger_info option =
    case stmt of
      SqliteSql.SCreateTrigger {temp = _, ifNotExists, schema = _, name, timing, event = _, table,
                                whenExpr = _, body = _} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = checkNotReserved name
              val () = ensurePage1Ready bt
              val cat = S.load bt
            in
              case S.findTrigger (cat, name) of
                SOME _ =>
                  if ifNotExists then (cat, NONE)
                  else raise S.SchemaError ("trigger " ^ name ^ " already exists")
              | NONE =>
                  let
                    val tblNameActual =
                      case (S.findTable (cat, table), S.findView (cat, table), timing) of
                        (SOME tbl, _, SqliteSql.InsteadOf) =>
                          raise S.SchemaError ("cannot create INSTEAD OF trigger on table: " ^ #name tbl)
                      | (SOME tbl, _, _) => #name tbl
                      | (NONE, SOME vw, SqliteSql.InsteadOf) => #name vw
                      | (NONE, SOME vw, _) =>
                          raise S.SchemaError ("cannot create BEFORE/AFTER trigger on view: " ^ #name vw)
                      | (NONE, NONE, _) =>
                          raise S.SchemaError ("no such table: " ^ table)
                    val sql = sqlOfStmt (rawSql, stmt)
                  in
                    insertSchemaRow (bt,
                      {rowType = "trigger",
                       name = name,
                       tblName = tblNameActual,
                       rootPage = 0w0,
                       sql = SOME sql});
                    ignore (bumpSchemaCookie bt);
                    let val newCat = S.load bt
                    in (newCat, S.findTrigger (newCat, name))
                    end
                  end
            end)
        end
    | _ => raise S.SchemaError "createTrigger expected SCreateTrigger"

  (* Collect all referenced table/view names in a select_stmt for circular view detection *)
  fun collectRefsInExpr (e : SqliteSql.expr, acc : StringSet.set) : StringSet.set =
    case e of
      SqliteSql.ELiteral _ => acc
    | SqliteSql.EParam _ => acc
    | SqliteSql.EColumn _ => acc
    | SqliteSql.EUnary (_, x) => collectRefsInExpr (x, acc)
    | SqliteSql.EBinary (_, l, r) => collectRefsInExpr (r, collectRefsInExpr (l, acc))
    | SqliteSql.ECollate (x, _) => collectRefsInExpr (x, acc)
    | SqliteSql.EBetween {value, low, high, ...} =>
        collectRefsInExpr (high, collectRefsInExpr (low, collectRefsInExpr (value, acc)))
    | SqliteSql.EInList {value, items, ...} =>
        List.foldl collectRefsInExpr (collectRefsInExpr (value, acc)) items
    | SqliteSql.EInSelect {value, query, ...} =>
        collectRefsInSelect (query, collectRefsInExpr (value, acc))
    | SqliteSql.EInTable {value, table, args, ...} =>
        let
          val a1 = StringSet.add (collectRefsInExpr (value, acc), norm table)
        in
          case args of NONE => a1 | SOME xs => List.foldl collectRefsInExpr a1 xs
        end
    | SqliteSql.ELike {value, pattern, escape, ...} =>
        let
          val a1 = collectRefsInExpr (pattern, collectRefsInExpr (value, acc))
        in
          case escape of NONE => a1 | SOME esc => collectRefsInExpr (esc, a1)
        end
    | SqliteSql.EMatch {value, pattern, ...} =>
        collectRefsInExpr (pattern, collectRefsInExpr (value, acc))
    | SqliteSql.EIsNull {value, ...} => collectRefsInExpr (value, acc)
    | SqliteSql.ECast (x, _) => collectRefsInExpr (x, acc)
    | SqliteSql.ECase {operand, whens, elseExpr} =>
        let
          val a0 = case operand of NONE => acc | SOME oe => collectRefsInExpr (oe, acc)
          val a1 = List.foldl (fn ((w, t), a) => collectRefsInExpr (t, collectRefsInExpr (w, a))) a0 whens
        in
          case elseExpr of NONE => a1 | SOME ee => collectRefsInExpr (ee, a1)
        end
    | SqliteSql.ECall {args, filter, ...} =>
        let
          val a1 = List.foldl collectRefsInExpr acc args
        in
          case filter of NONE => a1 | SOME f => collectRefsInExpr (f, a1)
        end
    | SqliteSql.ESubquery q => collectRefsInSelect (q, acc)
    | SqliteSql.EExists {query, ...} => collectRefsInSelect (query, acc)
    | SqliteSql.ERaise _ => acc
    | SqliteSql.ETuple xs => List.foldl collectRefsInExpr acc xs

  and collectRefsInTableRef (tr : SqliteSql.table_ref, acc : StringSet.set) : StringSet.set =
    case tr of
      SqliteSql.FromTable {name, args, ...} =>
        let
          val a1 = StringSet.add (acc, norm name)
        in
          case args of NONE => a1 | SOME xs => List.foldl collectRefsInExpr a1 xs
        end
    | SqliteSql.FromSubquery {query, ...} => collectRefsInSelect (query, acc)
    | SqliteSql.FromJoin {left, right, on, ...} =>
        let
          val a1 = collectRefsInTableRef (right, collectRefsInTableRef (left, acc))
        in
          case on of NONE => a1 | SOME e => collectRefsInExpr (e, a1)
        end

  and collectRefsInCore (sc : SqliteSql.select_core, acc : StringSet.set) : StringSet.set =
    case sc of
      SqliteSql.ValuesCore rows =>
        List.foldl (fn (r, a) => List.foldl collectRefsInExpr a r) acc rows
    | SqliteSql.SelectCore {columns, from, whereExpr, groupBy, having, ...} =>
        let
          val a1 =
            List.foldl (fn (rc, a) =>
              case rc of
                SqliteSql.ResExpr (e, _) => collectRefsInExpr (e, a)
              | _ => a) acc columns
          val a2 = case from of NONE => a1 | SOME f => collectRefsInTableRef (f, a1)
          val a3 = case whereExpr of NONE => a2 | SOME w => collectRefsInExpr (w, a2)
          val a4 = List.foldl collectRefsInExpr a3 groupBy
        in
          case having of NONE => a4 | SOME h => collectRefsInExpr (h, a4)
        end

  and collectRefsInSelect (SqliteSql.SelectStmt {ctes, head, compounds, orderBy, limit, ...}, acc : StringSet.set)
      : StringSet.set =
    let
      val cteNames = List.foldl (fn (SqliteSql.Cte {name, ...}, s) => StringSet.add (s, norm name))
                       StringSet.empty ctes
      val a0 = List.foldl (fn (SqliteSql.Cte {query, ...}, a) => collectRefsInSelect (query, a)) acc ctes
      val a1 = collectRefsInCore (head, a0)
      val a2 = List.foldl (fn ((_, c), a) => collectRefsInCore (c, a)) a1 compounds
      val a3 = List.foldl (fn (SqliteSql.OrderTerm {expr, ...}, a) => collectRefsInExpr (expr, a)) a2 orderBy
      val a4 =
        case limit of
          NONE => a3
        | SOME {count, offset} =>
            let val b = collectRefsInExpr (count, a3)
            in case offset of NONE => b | SOME off => collectRefsInExpr (off, b)
            end
    in
      StringSet.difference (a4, cteNames)
    end

  fun checkCircularView (cat : S.catalog, viewName : string) : unit =
    let
      val allViews = S.views cat
      val viewSet = List.foldl (fn (v : S.view_info, s) => StringSet.add (s, norm (#name v)))
                      StringSet.empty allViews
      fun neighbors (vn : string) : string list =
        case S.findView (cat, vn) of
          NONE => []
        | SOME v =>
            let
              val refs = collectRefsInSelect (#query v, StringSet.empty)
            in
              StringSet.toList (StringSet.intersection (refs, viewSet))
            end
      val nodes = StringSet.toList viewSet
    in
      if not (StringSet.member (viewSet, norm viewName)) then ()
      else
        case DigraphOrder.topoSort String.compare (nodes, neighbors) of
          DigraphOrder.TopoOrder _ => ()
        | DigraphOrder.TopoCycle cyc =>
            let
              val target = norm viewName
              fun reachesCycle (curr : string, visited : StringSet.set) : bool =
                if List.exists (fn c => c = curr) cyc then true
                else if StringSet.member (visited, curr) then false
                else
                  let val v' = StringSet.add (visited, curr)
                  in List.exists (fn nx => reachesCycle (nx, v')) (neighbors curr)
                  end
            in
              if reachesCycle (target, StringSet.empty) then
                raise S.SchemaError ("view " ^ viewName ^ " is circularly defined")
              else ()
            end
    end

  fun checkAllViewsNonCircular (cat : S.catalog) : unit =
    List.app (fn (v : S.view_info) => checkCircularView (cat, #name v)) (S.views cat)

  (* AST Rewriting helpers for ALTER TABLE *)
  fun mapName (oldN : string, newN : string, s : string) : string =
    if norm s = norm oldN then newN else s

  fun mapExpr (f : SqliteSql.expr -> SqliteSql.expr) (e : SqliteSql.expr) : SqliteSql.expr =
    let
      val self = mapExpr f
      val mapped =
        case e of
          SqliteSql.ELiteral _ => e
        | SqliteSql.EParam _ => e
        | SqliteSql.EColumn _ => e
        | SqliteSql.EUnary (u, x) => SqliteSql.EUnary (u, self x)
        | SqliteSql.EBinary (b, l, r) => SqliteSql.EBinary (b, self l, self r)
        | SqliteSql.ECollate (x, c) => SqliteSql.ECollate (self x, c)
        | SqliteSql.EBetween {value, negated, low, high} =>
            SqliteSql.EBetween {value = self value, negated = negated, low = self low, high = self high}
        | SqliteSql.EInList {value, negated, items} =>
            SqliteSql.EInList {value = self value, negated = negated, items = List.map self items}
        | SqliteSql.EInSelect {value, negated, query} =>
            SqliteSql.EInSelect {value = self value, negated = negated, query = mapSelect f query}
        | SqliteSql.EInTable {value, negated, schema, table, args} =>
            SqliteSql.EInTable
              {value = self value, negated = negated, schema = schema, table = table,
               args = Option.map (List.map self) args}
        | SqliteSql.ELike {value, negated, pattern, escape, isGlob} =>
            SqliteSql.ELike
              {value = self value, negated = negated, pattern = self pattern,
               escape = Option.map self escape, isGlob = isGlob}
        | SqliteSql.EMatch {value, negated, pattern, matchOp} =>
            SqliteSql.EMatch
              {value = self value, negated = negated, pattern = self pattern, matchOp = matchOp}
        | SqliteSql.EIsNull {value, negated} =>
            SqliteSql.EIsNull {value = self value, negated = negated}
        | SqliteSql.ECast (x, t) => SqliteSql.ECast (self x, t)
        | SqliteSql.ECase {operand, whens, elseExpr} =>
            SqliteSql.ECase
              {operand = Option.map self operand,
               whens = List.map (fn (w, t) => (self w, self t)) whens,
               elseExpr = Option.map self elseExpr}
        | SqliteSql.ECall {name, distinct, args, star, filter, over} =>
            SqliteSql.ECall
              {name = name, distinct = distinct, args = List.map self args, star = star,
               filter = Option.map self filter, over = Option.map (mapWinSpec f) over}
        | SqliteSql.ESubquery q => SqliteSql.ESubquery (mapSelect f q)
        | SqliteSql.EExists {negated, query} =>
            SqliteSql.EExists {negated = negated, query = mapSelect f query}
        | SqliteSql.ERaise _ => e
        | SqliteSql.ETuple xs => SqliteSql.ETuple (List.map self xs)
    in
      f mapped
    end

  and mapOrderTerm (f : SqliteSql.expr -> SqliteSql.expr)
                   (SqliteSql.OrderTerm {expr, order, nulls}) : SqliteSql.order_term =
    SqliteSql.OrderTerm {expr = mapExpr f expr, order = order, nulls = nulls}

  and mapWinSpec (f : SqliteSql.expr -> SqliteSql.expr)
                 (SqliteSql.WindowSpec {baseName, partitionBy, orderBy, frame}) : SqliteSql.window_spec =
    let
      fun mapBound b =
        case b of
          SqliteSql.Preceding e => SqliteSql.Preceding (mapExpr f e)
        | SqliteSql.Following e => SqliteSql.Following (mapExpr f e)
        | _ => b
      val frame' =
        Option.map (fn fr =>
          {frameUnit = #frameUnit fr,
           start = mapBound (#start fr),
           finish = Option.map mapBound (#finish fr),
           exclude = #exclude fr}) frame
    in
      SqliteSql.WindowSpec
        {baseName = baseName,
         partitionBy = List.map (mapExpr f) partitionBy,
         orderBy = List.map (mapOrderTerm f) orderBy,
         frame = frame'}
    end

  and mapTableRef (f : SqliteSql.expr -> SqliteSql.expr) (tr : SqliteSql.table_ref) : SqliteSql.table_ref =
    case tr of
      SqliteSql.FromTable {schema, name, args, alias, indexedBy, notIndexed} =>
        SqliteSql.FromTable
          {schema = schema, name = name, args = Option.map (List.map (mapExpr f)) args,
           alias = alias, indexedBy = indexedBy, notIndexed = notIndexed}
    | SqliteSql.FromSubquery {query, alias} =>
        SqliteSql.FromSubquery {query = mapSelect f query, alias = alias}
    | SqliteSql.FromJoin {left, kind, natural, right, on, using} =>
        SqliteSql.FromJoin
          {left = mapTableRef f left, kind = kind, natural = natural,
           right = mapTableRef f right, on = Option.map (mapExpr f) on, using = using}

  and mapSelectCore (f : SqliteSql.expr -> SqliteSql.expr) (sc : SqliteSql.select_core)
      : SqliteSql.select_core =
    case sc of
      SqliteSql.ValuesCore rows => SqliteSql.ValuesCore (List.map (List.map (mapExpr f)) rows)
    | SqliteSql.SelectCore {distinct, columns, from, whereExpr, groupBy, having, windows} =>
        SqliteSql.SelectCore
          {distinct = distinct,
           columns = List.map (fn rc =>
             case rc of
               SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (mapExpr f e, a)
             | _ => rc) columns,
           from = Option.map (mapTableRef f) from,
           whereExpr = Option.map (mapExpr f) whereExpr,
           groupBy = List.map (mapExpr f) groupBy,
           having = Option.map (mapExpr f) having,
           windows = List.map (fn (wn, ws) => (wn, mapWinSpec f ws)) windows}

  and mapSelect (f : SqliteSql.expr -> SqliteSql.expr)
                (SqliteSql.SelectStmt {recursive, ctes, head, compounds, orderBy, limit})
      : SqliteSql.select_stmt =
    SqliteSql.SelectStmt
      {recursive = recursive,
       ctes = List.map (fn SqliteSql.Cte {name, columns, materialized, query} =>
         SqliteSql.Cte {name = name, columns = columns, materialized = materialized,
                        query = mapSelect f query}) ctes,
       head = mapSelectCore f head,
       compounds = List.map (fn (opk, sc) => (opk, mapSelectCore f sc)) compounds,
       orderBy = List.map (mapOrderTerm f) orderBy,
       limit = Option.map (fn {count, offset} =>
         {count = mapExpr f count, offset = Option.map (mapExpr f) offset}) limit}

  fun renameTableInExpr (oldT : string, newT : string) (e : SqliteSql.expr) : SqliteSql.expr =
    let
      val self = renameTableInExpr (oldT, newT)
    in
      case e of
        SqliteSql.ELiteral _ => e
      | SqliteSql.EParam _ => e
      | SqliteSql.EColumn {schema, table = SOME t, column} =>
          SqliteSql.EColumn {schema = schema, table = SOME (mapName (oldT, newT, t)), column = column}
      | SqliteSql.EColumn _ => e
      | SqliteSql.EUnary (u, x) => SqliteSql.EUnary (u, self x)
      | SqliteSql.EBinary (b, l, r) => SqliteSql.EBinary (b, self l, self r)
      | SqliteSql.ECollate (x, c) => SqliteSql.ECollate (self x, c)
      | SqliteSql.EBetween {value, negated, low, high} =>
          SqliteSql.EBetween {value = self value, negated = negated, low = self low, high = self high}
      | SqliteSql.EInList {value, negated, items} =>
          SqliteSql.EInList {value = self value, negated = negated, items = List.map self items}
      | SqliteSql.EInSelect {value, negated, query} =>
          SqliteSql.EInSelect
            {value = self value, negated = negated, query = renameTableInSelect (oldT, newT) query}
      | SqliteSql.EInTable {value, negated, schema, table, args} =>
          SqliteSql.EInTable
            {value = self value, negated = negated, schema = schema,
             table = mapName (oldT, newT, table),
             args = Option.map (List.map self) args}
      | SqliteSql.ELike {value, negated, pattern, escape, isGlob} =>
          SqliteSql.ELike
            {value = self value, negated = negated, pattern = self pattern,
             escape = Option.map self escape, isGlob = isGlob}
      | SqliteSql.EMatch {value, negated, pattern, matchOp} =>
          SqliteSql.EMatch {value = self value, negated = negated, pattern = self pattern, matchOp = matchOp}
      | SqliteSql.EIsNull {value, negated} => SqliteSql.EIsNull {value = self value, negated = negated}
      | SqliteSql.ECast (x, t) => SqliteSql.ECast (self x, t)
      | SqliteSql.ECase {operand, whens, elseExpr} =>
          SqliteSql.ECase
            {operand = Option.map self operand,
             whens = List.map (fn (w, t) => (self w, self t)) whens,
             elseExpr = Option.map self elseExpr}
      | SqliteSql.ECall {name, distinct, args, star, filter, over} =>
          SqliteSql.ECall
            {name = name, distinct = distinct, args = List.map self args, star = star,
             filter = Option.map self filter,
             over = Option.map (renameTableInWinSpec (oldT, newT)) over}
      | SqliteSql.ESubquery q => SqliteSql.ESubquery (renameTableInSelect (oldT, newT) q)
      | SqliteSql.EExists {negated, query} =>
          SqliteSql.EExists {negated = negated, query = renameTableInSelect (oldT, newT) query}
      | SqliteSql.ERaise _ => e
      | SqliteSql.ETuple xs => SqliteSql.ETuple (List.map self xs)
    end

  and renameTableInOrderTerm (oldT : string, newT : string)
                             (SqliteSql.OrderTerm {expr, order, nulls}) : SqliteSql.order_term =
    SqliteSql.OrderTerm {expr = renameTableInExpr (oldT, newT) expr, order = order, nulls = nulls}

  and renameTableInWinSpec (oldT : string, newT : string)
                           (SqliteSql.WindowSpec {baseName, partitionBy, orderBy, frame})
      : SqliteSql.window_spec =
    let
      val renE = renameTableInExpr (oldT, newT)
      fun renBound b =
        case b of
          SqliteSql.Preceding e => SqliteSql.Preceding (renE e)
        | SqliteSql.Following e => SqliteSql.Following (renE e)
        | _ => b
    in
      SqliteSql.WindowSpec
        {baseName = baseName,
         partitionBy = List.map renE partitionBy,
         orderBy = List.map (renameTableInOrderTerm (oldT, newT)) orderBy,
         frame = Option.map (fn fr =>
           {frameUnit = #frameUnit fr,
            start = renBound (#start fr),
            finish = Option.map renBound (#finish fr),
            exclude = #exclude fr}) frame}
    end

  and renameTableInResCol (oldT : string, newT : string) (rc : SqliteSql.result_column)
      : SqliteSql.result_column =
    case rc of
      SqliteSql.ResAll => SqliteSql.ResAll
    | SqliteSql.ResTableAll t => SqliteSql.ResTableAll (mapName (oldT, newT, t))
    | SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (renameTableInExpr (oldT, newT) e, a)

  and renameTableInTableRef (oldT : string, newT : string) (tr : SqliteSql.table_ref) : SqliteSql.table_ref =
    case tr of
      SqliteSql.FromTable {schema, name, args, alias, indexedBy, notIndexed} =>
        SqliteSql.FromTable
          {schema = schema, name = mapName (oldT, newT, name),
           args = Option.map (List.map (renameTableInExpr (oldT, newT))) args,
           alias = alias, indexedBy = indexedBy, notIndexed = notIndexed}
    | SqliteSql.FromSubquery {query, alias} =>
        SqliteSql.FromSubquery {query = renameTableInSelect (oldT, newT) query, alias = alias}
    | SqliteSql.FromJoin {left, kind, natural, right, on, using} =>
        SqliteSql.FromJoin
          {left = renameTableInTableRef (oldT, newT) left,
           kind = kind, natural = natural,
           right = renameTableInTableRef (oldT, newT) right,
           on = Option.map (renameTableInExpr (oldT, newT)) on,
           using = using}

  and renameTableInCore (oldT : string, newT : string) (sc : SqliteSql.select_core) : SqliteSql.select_core =
    let
      val renE = renameTableInExpr (oldT, newT)
    in
      case sc of
        SqliteSql.ValuesCore rows => SqliteSql.ValuesCore (List.map (List.map renE) rows)
      | SqliteSql.SelectCore {distinct, columns, from, whereExpr, groupBy, having, windows} =>
          SqliteSql.SelectCore
            {distinct = distinct,
             columns = List.map (renameTableInResCol (oldT, newT)) columns,
             from = Option.map (renameTableInTableRef (oldT, newT)) from,
             whereExpr = Option.map renE whereExpr,
             groupBy = List.map renE groupBy,
             having = Option.map renE having,
             windows = List.map (fn (wn, ws) => (wn, renameTableInWinSpec (oldT, newT) ws)) windows}
    end

  and renameTableInSelect (oldT : string, newT : string)
                          (SqliteSql.SelectStmt {recursive, ctes, head, compounds, orderBy, limit})
      : SqliteSql.select_stmt =
    let
      val renE = renameTableInExpr (oldT, newT)
    in
      SqliteSql.SelectStmt
        {recursive = recursive,
         ctes = List.map (fn SqliteSql.Cte {name, columns, materialized, query} =>
           SqliteSql.Cte {name = name, columns = columns, materialized = materialized,
                          query = renameTableInSelect (oldT, newT) query}) ctes,
         head = renameTableInCore (oldT, newT) head,
         compounds = List.map (fn (opk, c) => (opk, renameTableInCore (oldT, newT) c)) compounds,
         orderBy = List.map (renameTableInOrderTerm (oldT, newT)) orderBy,
         limit = Option.map (fn {count, offset} =>
           {count = renE count, offset = Option.map renE offset}) limit}
    end

  fun renameTableInStmt (oldT : string, newT : string) (st : SqliteSql.stmt) : SqliteSql.stmt =
    let
      val renE = renameTableInExpr (oldT, newT)
      val renOrd = renameTableInOrderTerm (oldT, newT)
      val renRc = renameTableInResCol (oldT, newT)
      fun renFk (SqliteSql.FkClause {table, columns, onDelete, onUpdate, deferrable, initiallyDeferred}) =
        SqliteSql.FkClause
          {table = mapName (oldT, newT, table), columns = columns,
           onDelete = onDelete, onUpdate = onUpdate,
           deferrable = deferrable, initiallyDeferred = initiallyDeferred}
    in
      case st of
        SqliteSql.SSelect q => SqliteSql.SSelect (renameTableInSelect (oldT, newT) q)
      | SqliteSql.SInsert {recursive, ctes, conflict, schema, table, alias, columns, source, upserts, returning} =>
          SqliteSql.SInsert
            {recursive = recursive,
             ctes = List.map (fn SqliteSql.Cte {name, columns = cs, materialized, query} =>
               SqliteSql.Cte {name = name, columns = cs, materialized = materialized,
                              query = renameTableInSelect (oldT, newT) query}) ctes,
             conflict = conflict, schema = schema, table = mapName (oldT, newT, table),
             alias = alias, columns = columns,
             source = Option.map (renameTableInSelect (oldT, newT)) source,
             upserts = List.map (fn SqliteSql.Upsert {targetCols, targetWhere, doUpdate} =>
               SqliteSql.Upsert
                 {targetCols = Option.map (List.map renOrd) targetCols,
                  targetWhere = Option.map renE targetWhere,
                  doUpdate = Option.map (fn {sets, whereExpr} =>
                    {sets = List.map (fn (cs, rhs) => (cs, renE rhs)) sets,
                     whereExpr = Option.map renE whereExpr}) doUpdate}) upserts,
             returning = List.map renRc returning}
      | SqliteSql.SUpdate {recursive, ctes, conflict, schema, table, alias, sets, from, whereExpr,
                           returning, orderBy, limit} =>
          SqliteSql.SUpdate
            {recursive = recursive,
             ctes = List.map (fn SqliteSql.Cte {name, columns = cs, materialized, query} =>
               SqliteSql.Cte {name = name, columns = cs, materialized = materialized,
                              query = renameTableInSelect (oldT, newT) query}) ctes,
             conflict = conflict, schema = schema, table = mapName (oldT, newT, table), alias = alias,
             sets = List.map (fn (cs, rhs) => (cs, renE rhs)) sets,
             from = Option.map (renameTableInTableRef (oldT, newT)) from,
             whereExpr = Option.map renE whereExpr,
             returning = List.map renRc returning,
             orderBy = List.map renOrd orderBy,
             limit = Option.map (fn {count, offset} =>
               {count = renE count, offset = Option.map renE offset}) limit}
      | SqliteSql.SDelete {recursive, ctes, schema, table, alias, whereExpr, returning, orderBy, limit} =>
          SqliteSql.SDelete
            {recursive = recursive,
             ctes = List.map (fn SqliteSql.Cte {name, columns = cs, materialized, query} =>
               SqliteSql.Cte {name = name, columns = cs, materialized = materialized,
                              query = renameTableInSelect (oldT, newT) query}) ctes,
             schema = schema, table = mapName (oldT, newT, table), alias = alias,
             whereExpr = Option.map renE whereExpr,
             returning = List.map renRc returning,
             orderBy = List.map renOrd orderBy,
             limit = Option.map (fn {count, offset} =>
               {count = renE count, offset = Option.map renE offset}) limit}
      | SqliteSql.SCreateTable {temp, ifNotExists, schema, name, columns, constraints,
                                withoutRowid, strict, asSelect} =>
          SqliteSql.SCreateTable
            {temp = temp, ifNotExists = ifNotExists, schema = schema,
             name = mapName (oldT, newT, name),
             columns = List.map (fn SqliteSql.ColDef {name = cn, typeName, constraints = cCons} =>
               SqliteSql.ColDef
                 {name = cn, typeName = typeName,
                  constraints = List.map (fn cc =>
                    case cc of
                      SqliteSql.ColForeignKey fk => SqliteSql.ColForeignKey (renFk fk)
                    | SqliteSql.ColCheck e => SqliteSql.ColCheck (renE e)
                    | _ => cc) cCons}) columns,
             constraints = List.map (fn tc =>
               case tc of
                 SqliteSql.TblForeignKey {columns = cs, fkRef} =>
                   SqliteSql.TblForeignKey {columns = cs, fkRef = renFk fkRef}
               | SqliteSql.TblCheck e => SqliteSql.TblCheck (renE e)
               | _ => tc) constraints,
             withoutRowid = withoutRowid, strict = strict,
             asSelect = Option.map (renameTableInSelect (oldT, newT)) asSelect}
      | SqliteSql.SCreateVirtualTable {ifNotExists, schema, name, moduleName, moduleArgs} =>
          SqliteSql.SCreateVirtualTable
            {ifNotExists = ifNotExists, schema = schema, name = mapName (oldT, newT, name),
             moduleName = moduleName, moduleArgs = moduleArgs}
      | SqliteSql.SCreateIndex {unique, ifNotExists, schema, name, table, columns, whereExpr} =>
          SqliteSql.SCreateIndex
            {unique = unique, ifNotExists = ifNotExists, schema = schema, name = name,
             table = mapName (oldT, newT, table),
             columns = List.map renOrd columns,
             whereExpr = Option.map renE whereExpr}
      | SqliteSql.SCreateView {temp, ifNotExists, schema, name, columns, query} =>
          SqliteSql.SCreateView
            {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
             columns = columns, query = renameTableInSelect (oldT, newT) query}
      | SqliteSql.SCreateTrigger {temp, ifNotExists, schema, name, timing, event, table, whenExpr, body} =>
          SqliteSql.SCreateTrigger
            {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
             timing = timing, event = event, table = mapName (oldT, newT, table),
             whenExpr = Option.map renE whenExpr,
             body = List.map (renameTableInStmt (oldT, newT)) body}
      | _ => st
    end

  fun renameColInExpr (tblName : string, allowUnqualified : bool, rewriteOldNew : bool,
                       oldC : string, newC : string)
                      (e : SqliteSql.expr) : SqliteSql.expr =
    let
      val tk = norm tblName
    in
      case e of
        SqliteSql.EColumn {schema, table = SOME t, column} =>
          let val nt = norm t
          in
            if nt = tk orelse (rewriteOldNew andalso (nt = "old" orelse nt = "new")) then
              SqliteSql.EColumn {schema = schema, table = SOME t, column = mapName (oldC, newC, column)}
            else e
          end
      | SqliteSql.EColumn {schema = NONE, table = NONE, column} =>
          if allowUnqualified then
            SqliteSql.EColumn {schema = NONE, table = NONE, column = mapName (oldC, newC, column)}
          else e
      | _ => e
    end

  fun selectMentionsTable (tblName : string, SqliteSql.SelectStmt {head, compounds, ...}) : bool =
    let
      val tk = norm tblName
      fun inTr tr =
        case tr of
          SqliteSql.FromTable {name, ...} => norm name = tk
        | SqliteSql.FromSubquery {query, ...} => selectMentionsTable (tblName, query)
        | SqliteSql.FromJoin {left, right, ...} => inTr left orelse inTr right
      fun inCore sc =
        case sc of
          SqliteSql.ValuesCore _ => false
        | SqliteSql.SelectCore {from = NONE, ...} => false
        | SqliteSql.SelectCore {from = SOME f, ...} => inTr f
    in
      inCore head orelse List.exists (fn (_, c) => inCore c) compounds
    end

  fun renameColInSelect (tblName : string, rewriteOldNew : bool, oldC : string, newC : string)
                        (sel : SqliteSql.select_stmt) : SqliteSql.select_stmt =
    let
      val tk = norm tblName
      fun inTrHasOnlyTbl tr =
        case tr of
          SqliteSql.FromTable {name, ...} => norm name = tk
        | _ => false
      fun rwCore (sc : SqliteSql.select_core) : SqliteSql.select_core =
        case sc of
          SqliteSql.ValuesCore _ => sc
        | SqliteSql.SelectCore {distinct, columns, from, whereExpr, groupBy, having, windows} =>
            let
              val allowUnq = case from of SOME tr => inTrHasOnlyTbl tr | NONE => false
              val rwE = mapExpr (renameColInExpr (tblName, allowUnq, rewriteOldNew, oldC, newC))
            in
              SqliteSql.SelectCore
                {distinct = distinct,
                 columns = List.map (fn rc =>
                   case rc of SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (rwE e, a) | _ => rc) columns,
                 from = Option.map (mapTableRef rwE) from,
                 whereExpr = Option.map rwE whereExpr,
                 groupBy = List.map rwE groupBy,
                 having = Option.map rwE having,
                 windows = List.map (fn (wn, ws) => (wn, mapWinSpec rwE ws)) windows}
            end
      val SqliteSql.SelectStmt {recursive, ctes, head, compounds, orderBy, limit} = sel
      val allowUnqTop = selectMentionsTable (tblName, sel)
      val rwTopE = mapExpr (renameColInExpr (tblName, allowUnqTop, rewriteOldNew, oldC, newC))
    in
      SqliteSql.SelectStmt
        {recursive = recursive,
         ctes = List.map (fn SqliteSql.Cte {name, columns, materialized, query} =>
           SqliteSql.Cte {name = name, columns = columns, materialized = materialized,
                          query = renameColInSelect (tblName, rewriteOldNew, oldC, newC) query}) ctes,
         head = rwCore head,
         compounds = List.map (fn (opk, c) => (opk, rwCore c)) compounds,
         orderBy = List.map (mapOrderTerm rwTopE) orderBy,
         limit = Option.map (fn {count, offset} =>
           {count = rwTopE count, offset = Option.map rwTopE offset}) limit}
    end

  fun renameColInStmt (tblName : string, oldC : string, newC : string)
                      (st : SqliteSql.stmt) : SqliteSql.stmt =
    let
      val tk = norm tblName
      fun rwUnq e = mapExpr (renameColInExpr (tblName, true, false, oldC, newC)) e
      fun rwFk (SqliteSql.FkClause {table, columns, onDelete, onUpdate, deferrable, initiallyDeferred}) =
        if norm table = tk then
          SqliteSql.FkClause
            {table = table,
             columns = List.map (fn c => mapName (oldC, newC, c)) columns,
             onDelete = onDelete, onUpdate = onUpdate,
             deferrable = deferrable, initiallyDeferred = initiallyDeferred}
        else
          SqliteSql.FkClause
            {table = table, columns = columns, onDelete = onDelete, onUpdate = onUpdate,
             deferrable = deferrable, initiallyDeferred = initiallyDeferred}
    in
      case st of
        SqliteSql.SCreateTable {temp, ifNotExists, schema, name, columns, constraints,
                                withoutRowid, strict, asSelect} =>
          let
            val isTarget = (norm name = tk)
            val cols' =
              List.map (fn SqliteSql.ColDef {name = cn, typeName, constraints = cCons} =>
                SqliteSql.ColDef
                  {name = if isTarget then mapName (oldC, newC, cn) else cn,
                   typeName = typeName,
                   constraints = List.map (fn cc =>
                     case cc of
                       SqliteSql.ColCheck e => SqliteSql.ColCheck (if isTarget then rwUnq e else e)
                     | SqliteSql.ColGenerated {expr, stored} =>
                         SqliteSql.ColGenerated {expr = if isTarget then rwUnq expr else expr, stored = stored}
                     | SqliteSql.ColForeignKey fk => SqliteSql.ColForeignKey (rwFk fk)
                     | _ => cc) cCons}) columns
            val cons' =
              List.map (fn tc =>
                case tc of
                  SqliteSql.TblPrimaryKey {cols, conflict} =>
                    SqliteSql.TblPrimaryKey
                      {cols = if isTarget then List.map (mapOrderTerm rwUnq) cols else cols,
                       conflict = conflict}
                | SqliteSql.TblUnique {cols, conflict} =>
                    SqliteSql.TblUnique
                      {cols = if isTarget then List.map (mapOrderTerm rwUnq) cols else cols,
                       conflict = conflict}
                | SqliteSql.TblCheck e =>
                    SqliteSql.TblCheck (if isTarget then rwUnq e else e)
                | SqliteSql.TblForeignKey {columns = fcs, fkRef} =>
                    SqliteSql.TblForeignKey
                      {columns = if isTarget then List.map (fn c => mapName (oldC, newC, c)) fcs else fcs,
                       fkRef = rwFk fkRef}) constraints
          in
            SqliteSql.SCreateTable
              {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
               columns = cols', constraints = cons',
               withoutRowid = withoutRowid, strict = strict, asSelect = asSelect}
          end
      | SqliteSql.SCreateIndex {unique, ifNotExists, schema, name, table, columns, whereExpr} =>
          if norm table = tk then
            SqliteSql.SCreateIndex
              {unique = unique, ifNotExists = ifNotExists, schema = schema, name = name, table = table,
               columns = List.map (mapOrderTerm rwUnq) columns,
               whereExpr = Option.map rwUnq whereExpr}
          else st
      | SqliteSql.SCreateView {temp, ifNotExists, schema, name, columns, query} =>
          SqliteSql.SCreateView
            {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name, columns = columns,
             query = renameColInSelect (tblName, false, oldC, newC) query}
      | SqliteSql.SCreateTrigger {temp, ifNotExists, schema, name, timing, event, table, whenExpr, body} =>
          let
            val isTarget = (norm table = tk)
            val event' =
              case (isTarget, event) of
                (true, SqliteSql.TrigUpdate (SOME cs)) =>
                  SqliteSql.TrigUpdate (SOME (List.map (fn c => mapName (oldC, newC, c)) cs))
              | _ => event
            fun rwTrigExpr (allowUnq : bool) e =
              mapExpr (renameColInExpr (tblName, allowUnq, isTarget, oldC, newC)) e
            val rwTrigE = rwTrigExpr isTarget
            fun rwBodyStmt bs =
              case bs of
                SqliteSql.SInsert {recursive, ctes, conflict, schema = sc, table = bt, alias,
                                   columns = ics, source, upserts, returning} =>
                  let
                    val sameT = (norm bt = tk)
                    val rwB = rwTrigExpr sameT
                  in
                    SqliteSql.SInsert
                      {recursive = recursive, ctes = ctes, conflict = conflict, schema = sc,
                       table = bt, alias = alias,
                       columns = if sameT then Option.map (List.map (fn c => mapName (oldC, newC, c))) ics else ics,
                       source = Option.map (renameColInSelect (tblName, isTarget, oldC, newC)) source,
                       upserts = List.map (fn SqliteSql.Upsert {targetCols, targetWhere, doUpdate} =>
                         SqliteSql.Upsert
                           {targetCols = Option.map (List.map (mapOrderTerm rwB)) targetCols,
                            targetWhere = Option.map rwB targetWhere,
                            doUpdate = Option.map (fn {sets, whereExpr} =>
                              {sets = List.map (fn (scs, rhs) =>
                                 (if sameT then List.map (fn c => mapName (oldC, newC, c)) scs else scs, rwB rhs)) sets,
                               whereExpr = Option.map rwB whereExpr}) doUpdate}) upserts,
                       returning = List.map (fn rc =>
                         case rc of SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (rwB e, a) | _ => rc) returning}
                  end
              | SqliteSql.SUpdate {recursive, ctes, conflict, schema = sc, table = bt, alias,
                                   sets, from, whereExpr, returning, orderBy, limit} =>
                  let
                    val sameT = (norm bt = tk)
                    val rwB = rwTrigExpr sameT
                  in
                    SqliteSql.SUpdate
                      {recursive = recursive, ctes = ctes, conflict = conflict, schema = sc,
                       table = bt, alias = alias,
                       sets = List.map (fn (scs, rhs) =>
                         (if sameT then List.map (fn c => mapName (oldC, newC, c)) scs else scs, rwB rhs)) sets,
                       from = Option.map (mapTableRef rwB) from,
                       whereExpr = Option.map rwB whereExpr,
                       returning = List.map (fn rc =>
                         case rc of SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (rwB e, a) | _ => rc) returning,
                       orderBy = List.map (mapOrderTerm rwB) orderBy,
                       limit = Option.map (fn {count, offset} =>
                         {count = rwB count, offset = Option.map rwB offset}) limit}
                  end
              | SqliteSql.SDelete {recursive, ctes, schema = sc, table = bt, alias,
                                   whereExpr, returning, orderBy, limit} =>
                  let
                    val sameT = (norm bt = tk)
                    val rwB = rwTrigExpr sameT
                  in
                    SqliteSql.SDelete
                      {recursive = recursive, ctes = ctes, schema = sc, table = bt, alias = alias,
                       whereExpr = Option.map rwB whereExpr,
                       returning = List.map (fn rc =>
                         case rc of SqliteSql.ResExpr (e, a) => SqliteSql.ResExpr (rwB e, a) | _ => rc) returning,
                       orderBy = List.map (mapOrderTerm rwB) orderBy,
                       limit = Option.map (fn {count, offset} =>
                         {count = rwB count, offset = Option.map rwB offset}) limit}
                  end
              | SqliteSql.SSelect q => SqliteSql.SSelect (renameColInSelect (tblName, isTarget, oldC, newC) q)
              | _ => bs
          in
            SqliteSql.SCreateTrigger
              {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
               timing = timing, event = event', table = table,
               whenExpr = Option.map rwTrigE whenExpr,
               body = List.map rwBodyStmt body}
          end
      | _ => st
    end

  fun exprContainsCol (colName : string, e : SqliteSql.expr) : bool =
    let
      val ck = norm colName
      val found = ref false
      val _ = mapExpr (fn x =>
        (case x of
           SqliteSql.EColumn {column, ...} =>
             if norm column = ck then found := true else ()
         | _ => ();
         x)) e
    in
      !found
    end

  fun isConstDefaultExpr (e : SqliteSql.expr) : bool * bool =
    (* Returns (isConst, isNonNull) *)
    case e of
      SqliteSql.ELiteral SqliteValue.Null => (true, false)
    | SqliteSql.ELiteral _ => (true, true)
    | SqliteSql.EUnary (SqliteSql.OpNeg, SqliteSql.ELiteral (SqliteValue.Int _)) => (true, true)
    | SqliteSql.EUnary (SqliteSql.OpNeg, SqliteSql.ELiteral (SqliteValue.Real _)) => (true, true)
    | SqliteSql.EUnary (SqliteSql.OpPos, SqliteSql.ELiteral (SqliteValue.Int _)) => (true, true)
    | SqliteSql.EUnary (SqliteSql.OpPos, SqliteSql.ELiteral (SqliteValue.Real _)) => (true, true)
    | _ => (false, false)

  fun dropNth (xs : 'a list, idx : int) : 'a list =
    let
      fun loop (ys, i, acc) =
        case ys of
          [] => List.rev acc
        | y :: rest =>
            if i = idx then List.rev acc @ rest
            else loop (rest, i + 1, y :: acc)
    in
      loop (xs, 0, [])
    end

  fun builtinCollation (name : string) : SqliteValue.collation =
    case Ascii.toUpper name of
      "NOCASE" => SqliteValue.nocaseCollation
    | "RTRIM" => SqliteValue.rtrimCollation
    | _ => SqliteValue.binaryCollation

  fun stripPhysicalColFromRows (bt : SqliteBtree.btree, tbl : S.table_info, physIdx : int) : unit =
    if Option.isSome (#virtualModule tbl) orelse #rootPage tbl = 0w0 then ()
    else
      let
        val p = SqliteBtree.pager bt
        val hdr = SqlitePager.dbHeader p
        val enc = #textEncoding hdr
        val kind = if #withoutRowid tbl then SqliteBtree.IndexTree else SqliteBtree.TableTree
        val cmpOpt =
          if #withoutRowid tbl then
            case List.find (fn ix => #isPrimaryKey ix) (#indexes tbl) of
              SOME pkIdx => SOME (S.indexKeyCmp (tbl, pkIdx, builtinCollation))
            | NONE => NONE
          else NONE
        val cur = SqliteBtree.openCursor
          {tree = bt, root = #rootPage tbl, kind = kind, cmp = cmpOpt, writable = false}
        fun collectTable acc =
          let
            val rid = SqliteBtree.currentRowid cur
            val vals = SqliteBtree.currentRecord cur
            val acc' = (rid, vals) :: acc
          in
            if SqliteBtree.next cur then collectTable acc' else List.rev acc'
          end
        fun collectIdx acc =
          let
            val vals = SqliteBtree.currentRecord cur
            val acc' = vals :: acc
          in
            if SqliteBtree.next cur then collectIdx acc' else List.rev acc'
          end
      in
        if not (#withoutRowid tbl) then
          let
            val rows = if SqliteBtree.first cur then collectTable [] else []
            val () = SqliteBtree.closeCursor cur
            val wcur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage tbl, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
          in
            List.app (fn (rid, vals) =>
              if List.length vals > physIdx then
                let val newPay = SqliteFormat.encodeRecord (enc, dropNth (vals, physIdx))
                in SqliteBtree.insertTable (wcur, rid, newPay)
                end
              else ()) rows;
            SqliteBtree.closeCursor wcur
          end
        else
          let
            val order = S.withoutRowidStorageOrder tbl
            val droppedColIdx =
              let
                val physList = S.physicalColIndices tbl
                fun findC (xs, i) =
                  case xs of
                    [] => ~1
                  | SOME pi :: rest => if pi = physIdx then i else findC (rest, i + 1)
                  | NONE :: rest => findC (rest, i + 1)
              in
                findC (physList, 0)
              end
            fun findStoragePos (xs, i) =
              case xs of
                [] => ~1
              | c :: rest => if c = droppedColIdx then i else findStoragePos (rest, i + 1)
            val storPos = findStoragePos (order, 0)
            val rows = if SqliteBtree.first cur then collectIdx [] else []
            val () = SqliteBtree.closeCursor cur
          in
            if storPos >= 0 then
              let
                val wcur = SqliteBtree.openCursor
                  {tree = bt, root = #rootPage tbl, kind = SqliteBtree.IndexTree, cmp = cmpOpt, writable = true}
              in
                List.app (fn vals =>
                  if List.length vals > storPos then
                    let
                      val newVals = dropNth (vals, storPos)
                      val newPay = SqliteFormat.encodeRecord (enc, newVals)
                    in
                      SqliteBtree.insertIndex (wcur, newVals, newPay)
                    end
                  else ()) rows;
                SqliteBtree.closeCursor wcur
              end
            else ()
          end
      end

  fun rewriteAutoindexName (oldTbl : string, newTbl : string, idxName : string) : string =
    let
      val prefix = "sqlite_autoindex_" ^ norm oldTbl ^ "_"
      val ln = norm idxName
    in
      if String.isPrefix prefix ln then
        "sqlite_autoindex_" ^ newTbl ^ "_" ^ String.extract (idxName, String.size prefix, NONE)
      else idxName
    end

  fun alterTable {bt : SqliteBtree.btree, stmt : SqliteSql.stmt} : S.catalog =
    case stmt of
      SqliteSql.SAlterTable {schema = _, table, action} =>
        let
          val p = SqliteBtree.pager bt
        in
          S.withWriteTx (p, fn () =>
            let
              val () = ensurePage1Ready bt
              val cat = S.load bt
              val () = checkAllViewsNonCircular cat
              val tbl =
                case S.findTable (cat, table) of
                  SOME t => t
                | NONE => raise S.SchemaError ("no such table: " ^ table)
              val oldName = #name tbl
              val rows = S.readSchemaRows bt
            in
              case action of
                SqliteSql.AlterRenameTable newName =>
                  let
                    val () = checkNotReserved newName
                    val () =
                      if norm newName = norm oldName then ()
                      else
                        case objectExistsInNamespace (cat, newName) of
                          SOME kind =>
                            raise S.SchemaError ("there is already another " ^ kind ^ " with this name: " ^ newName)
                        | NONE => ()
                    val () =
                      List.app (fn (rid, r) =>
                        let
                          val isSameTbl = (norm (#tblName r) = norm oldName)
                          val newRowType = #rowType r
                          val newRowName =
                            if norm (#rowType r) = "table" andalso norm (#name r) = norm oldName then newName
                            else if norm (#rowType r) = "index" andalso isSameTbl andalso not (Option.isSome (#sql r)) then
                              rewriteAutoindexName (oldName, newName, #name r)
                            else #name r
                          val newRowTbl = if isSameTbl then newName else #tblName r
                          val newSql =
                            case #sql r of
                              NONE => NONE
                            | SOME s =>
                                let
                                  val ast = SqliteSql.parseOne s
                                  val rwAst = renameTableInStmt (oldName, newName) ast
                                in
                                  SOME (SqliteSql.formatStmt rwAst)
                                end
                        in
                          updateSchemaRowByRowid (bt, rid,
                            {rowType = newRowType,
                             name = newRowName,
                             tblName = newRowTbl,
                             rootPage = #rootPage r,
                             sql = newSql})
                        end) rows
                    (* Also update sqlite_sequence entry if present *)
                    val () =
                      case getSequenceSeq (bt, cat, oldName) of
                        NONE => ()
                      | SOME seqVal =>
                          (deleteSequenceEntry (bt, cat, oldName);
                           ignore (setSequenceSeq (bt, cat, newName, seqVal)))
                  in
                    ignore (bumpSchemaCookie bt);
                    S.load bt
                  end
              | SqliteSql.AlterRenameColumn (oldCol, newCol) =>
                  let
                    val () =
                      if Option.isSome (#virtualModule tbl) then
                        raise S.SchemaError ("virtual tables cannot be altered")
                      else ()
                    val () =
                      if Option.isSome (S.findColumnIdx (tbl, oldCol)) then ()
                      else raise S.SchemaError ("no such column: \"" ^ oldCol ^ "\"")
                    val () =
                      if Option.isSome (S.findColumnIdx (tbl, newCol)) then
                        raise S.SchemaError ("duplicate column name: " ^ newCol)
                      else ()
                    val () =
                      List.app (fn (rid, r) =>
                        case #sql r of
                          NONE => ()
                        | SOME s =>
                            let
                              val ast = SqliteSql.parseOne s
                              val rwAst = renameColInStmt (oldName, oldCol, newCol) ast
                              val newS = SqliteSql.formatStmt rwAst
                            in
                              if newS <> s then
                                updateSchemaRowByRowid (bt, rid,
                                  {rowType = #rowType r, name = #name r, tblName = #tblName r,
                                   rootPage = #rootPage r, sql = SOME newS})
                              else ()
                            end) rows
                  in
                    ignore (bumpSchemaCookie bt);
                    S.load bt
                  end
              | SqliteSql.AlterAddColumn (colDef as SqliteSql.ColDef {name = colName, typeName, constraints}) =>
                  let
                    val () =
                      if Option.isSome (#virtualModule tbl) then
                        raise S.SchemaError ("virtual tables cannot be altered")
                      else ()
                    val () =
                      if Option.isSome (S.findColumnIdx (tbl, colName)) then
                        raise S.SchemaError ("duplicate column name: " ^ colName)
                      else ()
                    val () =
                      if #strict tbl then S.validateStrictType (oldName, colName, typeName) else ()
                    val hasPkOrUniq =
                      List.exists (fn cc =>
                        case cc of
                          SqliteSql.ColPrimaryKey _ => true
                        | SqliteSql.ColUnique _ => true
                        | _ => false) constraints
                    val () =
                      if hasPkOrUniq then
                        raise S.SchemaError "Cannot add a PRIMARY KEY or UNIQUE column"
                      else ()
                    val hasStoredGen =
                      List.exists (fn cc =>
                        case cc of SqliteSql.ColGenerated {stored = true, ...} => true | _ => false) constraints
                    val () =
                      if hasStoredGen then
                        raise S.SchemaError "cannot add a STORED generated column"
                      else ()
                    val hasGen =
                      List.exists (fn cc =>
                        case cc of SqliteSql.ColGenerated _ => true | _ => false) constraints
                    val hasNotNull =
                      List.exists (fn cc =>
                        case cc of SqliteSql.ColNotNull _ => true | _ => false) constraints
                    val defOpt =
                      List.foldl (fn (cc, acc) =>
                        case cc of SqliteSql.ColDefault e => SOME e | _ => acc) NONE constraints
                    val () =
                      case defOpt of
                        NONE =>
                          if hasNotNull andalso not hasGen then
                            raise S.SchemaError "Cannot add a NOT NULL column with default value NULL"
                          else ()
                      | SOME defE =>
                          let val (isC, nonNull) = isConstDefaultExpr defE
                          in
                            if not isC then
                              raise S.SchemaError "Cannot add a column with non-constant default"
                            else if hasNotNull andalso not nonNull then
                              raise S.SchemaError "Cannot add a NOT NULL column with default value NULL"
                            else ()
                          end
                    val tblRowOpt =
                      List.find (fn (_, r) =>
                        norm (#rowType r) = "table" andalso norm (#name r) = norm oldName) rows
                    val (rid, row) =
                      case tblRowOpt of
                        SOME pair => pair
                      | NONE => raise S.SchemaError ("missing schema row for " ^ oldName)
                    val ast =
                      case #sql row of
                        SOME s => SqliteSql.parseOne s
                      | NONE => raise S.SchemaError "missing SQL for table"
                    val newAst =
                      case ast of
                        SqliteSql.SCreateTable r =>
                          SqliteSql.SCreateTable
                            {temp = #temp r, ifNotExists = #ifNotExists r, schema = #schema r,
                             name = #name r, columns = #columns r @ [colDef],
                             constraints = #constraints r, withoutRowid = #withoutRowid r,
                             strict = #strict r, asSelect = #asSelect r}
                      | _ => raise S.SchemaError "unexpected AST for table"
                    val newSql = SqliteSql.formatStmt newAst
                  in
                    updateSchemaRowByRowid (bt, rid,
                      {rowType = #rowType row, name = #name row, tblName = #tblName row,
                       rootPage = #rootPage row, sql = SOME newSql});
                    ignore (bumpSchemaCookie bt);
                    S.load bt
                  end
              | SqliteSql.AlterDropColumn colName =>
                  let
                    val () =
                      if Option.isSome (#virtualModule tbl) then
                        raise S.SchemaError ("virtual tables cannot be altered")
                      else ()
                    val colIdx =
                      case S.findColumnIdx (tbl, colName) of
                        SOME i => i
                      | NONE => raise S.SchemaError ("no such column: \"" ^ colName ^ "\"")
                    val colInfo = List.nth (#columns tbl, colIdx)
                    val () =
                      if List.length (#columns tbl) <= 1 then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": no other columns exist")
                      else ()
                    val () =
                      if #primaryKeyOrder colInfo > 0 then
                        raise S.SchemaError ("cannot drop PRIMARY KEY column: \"" ^ colName ^ "\"")
                      else ()
                    val usedInIndex =
                      List.exists (fn (ix : S.index_info) =>
                        List.exists (fn (ic : S.index_col_info) =>
                          #colIdx ic = SOME colIdx
                          orelse (case #expr ic of SOME e => exprContainsCol (colName, e) | NONE => false))
                          (#cols ix)
                        orelse (case #partialWhere ix of SOME w => exprContainsCol (colName, w) | NONE => false))
                        (#indexes tbl)
                    val () =
                      if usedInIndex then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": column is indexed or UNIQUE")
                      else ()
                    val usedInCheck =
                      List.exists (fn ce => exprContainsCol (colName, ce)) (#checkExprs tbl)
                    val () =
                      if usedInCheck then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": referenced in CHECK constraint")
                      else ()
                    val usedInGen =
                      List.exists (fn (c : S.column_info) =>
                        norm (#name c) <> norm colName andalso
                        (case #generated c of SOME (e, _) => exprContainsCol (colName, e) | NONE => false))
                        (#columns tbl)
                    val () =
                      if usedInGen then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": referenced in generated column")
                      else ()
                    val usedInFk =
                      List.exists (fn (fk : S.foreign_key_info) =>
                        List.exists (fn fc => norm fc = norm colName) (#fromCols fk)) (#foreignKeys tbl)
                      orelse List.exists (fn (otherT : S.table_info) =>
                        List.exists (fn (fk : S.foreign_key_info) =>
                          norm (#table fk) = norm oldName andalso
                          List.exists (fn tc => norm tc = norm colName) (#toCols fk))
                          (#foreignKeys otherT)) (S.tables cat)
                    val () =
                      if usedInFk then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": referenced in FOREIGN KEY")
                      else ()
                    val usedInView =
                      List.exists (fn (v : S.view_info) =>
                        selectMentionsTable (oldName, #query v)
                        andalso (let
                                   val foundRef = ref false
                                   val _ = mapSelect (fn e =>
                                     (case e of
                                        SqliteSql.EColumn {column, ...} =>
                                          if norm column = norm colName then foundRef := true else ()
                                      | _ => ();
                                      e)) (#query v)
                                 in !foundRef
                                 end)) (S.views cat)
                    val () =
                      if usedInView then
                        raise S.SchemaError ("error in view after drop column: no such column: " ^ colName)
                      else ()
                    val usedInTrig =
                      List.exists (fn (tr : S.trigger_info) =>
                        norm (#tableName tr) = norm oldName) (S.triggers cat)
                    val () =
                      if usedInTrig then
                        raise S.SchemaError ("cannot drop column \"" ^ colName ^ "\": table has triggers")
                      else ()
                    val tblRowOpt =
                      List.find (fn (_, r) =>
                        norm (#rowType r) = "table" andalso norm (#name r) = norm oldName) rows
                    val (rid, row) =
                      case tblRowOpt of
                        SOME pair => pair
                      | NONE => raise S.SchemaError ("missing schema row for " ^ oldName)
                    val ast =
                      case #sql row of
                        SOME s => SqliteSql.parseOne s
                      | NONE => raise S.SchemaError "missing SQL for table"
                    val newAst =
                      case ast of
                        SqliteSql.SCreateTable r =>
                          SqliteSql.SCreateTable
                            {temp = #temp r, ifNotExists = #ifNotExists r, schema = #schema r,
                             name = #name r,
                             columns = List.filter (fn SqliteSql.ColDef {name = cn, ...} =>
                               norm cn <> norm colName) (#columns r),
                             constraints = #constraints r, withoutRowid = #withoutRowid r,
                             strict = #strict r, asSelect = #asSelect r}
                      | _ => raise S.SchemaError "unexpected AST for table"
                    val newSql = SqliteSql.formatStmt newAst
                    val physList = S.physicalColIndices tbl
                    val () =
                      case List.nth (physList, colIdx) of
                        SOME physIdx => stripPhysicalColFromRows (bt, tbl, physIdx)
                      | NONE => ()
                  in
                    updateSchemaRowByRowid (bt, rid,
                      {rowType = #rowType row, name = #name row, tblName = #tblName row,
                       rootPage = #rootPage row, sql = SOME newSql});
                    ignore (bumpSchemaCookie bt);
                    S.load bt
                  end
            end)
        end
    | _ => raise S.SchemaError "alterTable expected SAlterTable"

  fun dropObject {bt : SqliteBtree.btree, stmt : SqliteSql.stmt} : S.catalog =
    case stmt of
      SqliteSql.SDrop {kind, ifExists, schema = _, name} =>
        let
          val p = SqliteBtree.pager bt
          val uk = Ascii.toUpper kind
          val nk = norm name
        in
          S.withWriteTx (p, fn () =>
            let
              val () = ensurePage1Ready bt
              val cat = S.load bt
              val rows = S.readSchemaRows bt
            in
              if uk = "TABLE" then
                (case S.findTable (cat, name) of
                   NONE =>
                     if ifExists then cat
                     else raise S.SchemaError ("no such table: " ^ name)
                 | SOME tbl =>
                     let
                       val () = checkNotReserved (#name tbl)
                       val () =
                         List.app (fn (ix : S.index_info) =>
                           if #rootPage ix > 0w1 andalso #rootPage ix <> #rootPage tbl then
                             SqliteBtree.dropTable (bt, #rootPage ix)
                           else ()) (#indexes tbl)
                       val () =
                         if #rootPage tbl > 0w1 then SqliteBtree.dropTable (bt, #rootPage tbl) else ()
                       val toDel =
                         List.foldr (fn ((rid, r), acc) =>
                           let val rt = norm (#rowType r)
                           in
                             if (rt = "table" andalso norm (#name r) = nk)
                                orelse (rt = "index" andalso norm (#tblName r) = nk)
                                orelse (rt = "trigger" andalso norm (#tblName r) = nk) then
                               rid :: acc
                             else acc
                           end) [] rows
                     in
                       deleteSchemaRowsByRowids (bt, toDel);
                       deleteSequenceEntry (bt, cat, #name tbl);
                       ignore (bumpSchemaCookie bt);
                       S.load bt
                     end)
              else if uk = "INDEX" then
                (case S.findIndex (cat, name) of
                   NONE =>
                     if ifExists then cat
                     else raise S.SchemaError ("no such index: " ^ name)
                 | SOME ix =>
                     let
                       val () =
                         if not (Option.isSome (#sql ix)) then
                           raise S.SchemaError
                             "index associated with UNIQUE or PRIMARY KEY constraint cannot be dropped"
                         else ()
                       val () = if #rootPage ix > 0w1 then SqliteBtree.dropTable (bt, #rootPage ix) else ()
                       val toDel =
                         List.foldr (fn ((rid, r), acc) =>
                           if norm (#rowType r) = "index" andalso norm (#name r) = nk then rid :: acc
                           else acc) [] rows
                     in
                       deleteSchemaRowsByRowids (bt, toDel);
                       ignore (bumpSchemaCookie bt);
                       S.load bt
                     end)
              else if uk = "VIEW" then
                (case S.findView (cat, name) of
                   NONE =>
                     if ifExists then cat
                     else raise S.SchemaError ("no such view: " ^ name)
                 | SOME _ =>
                     let
                       val toDel =
                         List.foldr (fn ((rid, r), acc) =>
                           if (norm (#rowType r) = "view" andalso norm (#name r) = nk)
                              orelse (norm (#rowType r) = "trigger" andalso norm (#tblName r) = nk) then
                             rid :: acc
                           else acc) [] rows
                     in
                       deleteSchemaRowsByRowids (bt, toDel);
                       ignore (bumpSchemaCookie bt);
                       S.load bt
                     end)
              else if uk = "TRIGGER" then
                (case S.findTrigger (cat, name) of
                   NONE =>
                     if ifExists then cat
                     else raise S.SchemaError ("no such trigger: " ^ name)
                 | SOME _ =>
                     let
                       val toDel =
                         List.foldr (fn ((rid, r), acc) =>
                           if norm (#rowType r) = "trigger" andalso norm (#name r) = nk then rid :: acc
                           else acc) [] rows
                     in
                       deleteSchemaRowsByRowids (bt, toDel);
                       ignore (bumpSchemaCookie bt);
                       S.load bt
                     end)
              else
                raise S.SchemaError ("unsupported DROP kind: " ^ kind)
            end)
        end
    | _ => raise S.SchemaError "dropObject expected SDrop"
end
