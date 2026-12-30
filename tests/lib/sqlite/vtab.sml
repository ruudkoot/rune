(* libraries: test/unit sqlite *)
(* End-to-end virtual table protocol tests for lib/sqlite M13: custom
   SqliteVtab modules via Sqlite.registerModule (bestIndex constraint pushdown,
   orderByConsumed, VtabInsert/VtabUpdate/VtabDelete, transactions & savepoints,
   rename & destroy) and built-in json_each / json_tree table-valued functions. *)
structure SqliteVtabTest =
struct
  val check = Expect.that

  fun valEq (a : SqliteValue.value, b : SqliteValue.value) : bool =
    case (a, b) of
      (SqliteValue.Int x, SqliteValue.Int y) => x = y
    | (SqliteValue.Real x, SqliteValue.Real y) => Real.== (x, y)
    | (SqliteValue.Text x, SqliteValue.Text y) => x = y
    | (SqliteValue.Null, SqliteValue.Null) => true
    | (SqliteValue.Blob x, SqliteValue.Blob y) => x = y
    | _ => false

  type kv_store = (Int64.int * Int64.int * string) list

  fun mkTrackedKvModule (events : string list ref, filterArgsLog : (int * string * SqliteValue.value list) list ref)
      : SqliteVtab.module_impl =
    let
      val committedState : kv_store ref = ref []
      val liveState : kv_store ref = ref []
      val savepoints : (int * kv_store) list ref = ref []
      val nextRid : Int64.int ref = ref (1 : Int64.int)

      fun log ev = events := ev :: (!events)

      fun makeVtab (_ : SqliteVtab.exec_sql, _ : string, _ : string, _ : string list) : SqliteVtab.vtab =
        let
          fun bestIndex (info : SqliteVtab.index_info) : SqliteVtab.index_plan =
            let
              val cs = #constraints info
              fun scan (i, [], argI, usageRev, tagsRev) =
                    (argI - 1, List.rev usageRev, String.concatWith "," (List.rev tagsRev))
                | scan (i, c :: rest, argI, usageRev, tagsRev) =
                    if #usable c andalso #col c = 0 andalso
                       (#cOp c = SqliteVtab.Eq orelse #cOp c = SqliteVtab.Ge orelse #cOp c = SqliteVtab.Le) then
                      let
                        val opTag =
                          case #cOp c of
                            SqliteVtab.Eq => "eq"
                          | SqliteVtab.Ge => "ge"
                          | SqliteVtab.Le => "le"
                          | _ => "other"
                      in
                        scan (i + 1, rest, argI + 1,
                              {argvIndex = SOME argI, omit = true} :: usageRev,
                              opTag :: tagsRev)
                      end
                    else if #usable c andalso #col c = ~1 andalso #cOp c = SqliteVtab.Eq then
                      scan (i + 1, rest, argI + 1,
                            {argvIndex = SOME argI, omit = true} :: usageRev,
                            "rowid" :: tagsRev)
                    else
                      scan (i + 1, rest, argI,
                            {argvIndex = NONE, omit = false} :: usageRev,
                            tagsRev)

              val (nUsed, usage, idxStr0) = scan (0, cs, 1, [], [])
              val (orderConsumed, orderTag) =
                case #orderBy info of
                  [{col = 0, desc = true}] => (true, ":desc")
                | [{col = 0, desc = false}] => (true, ":asc")
                | _ => (false, "")
            in
              {usage = usage,
               idxNum = nUsed,
               idxStr = idxStr0 ^ orderTag,
               orderByConsumed = orderConsumed,
               estimatedCost = if nUsed > 0 then 5.0 else 500.0,
               estimatedRows = if nUsed > 0 then 2 else 100,
               unique = false}
            end

          fun openCursor () : SqliteVtab.cursor =
            let
              val rowsRef : (Int64.int * Int64.int * string) vector ref = ref (Vector.fromList [])
              val posRef = ref 0

              fun splitColon s =
                let
                  val n = String.size s
                  fun findC i =
                    if i >= n then NONE
                    else if String.sub (s, i) = #":" then SOME i
                    else findC (i + 1)
                in
                  case findC 0 of
                    NONE => (s, "")
                  | SOME idx => (String.substring (s, 0, idx), String.extract (s, idx + 1, NONE))
                end

              fun filter (idxNum : int, idxStr : string, argv : SqliteValue.value list) : unit =
                let
                  val () = filterArgsLog := (idxNum, idxStr, argv) :: (!filterArgsLog)
                  val (opsPart, ordPart) = splitColon idxStr
                  val ops = if opsPart = "" then [] else String.tokens (fn c => c = #",") opsPart
                  fun matches (rid, k, _) =
                    let
                      fun checkOps ([], []) = true
                        | checkOps (opName :: os, arg :: args) =
                            let
                              val ok =
                                if opName = "eq" then k = SqliteValue.toInt64 arg
                                else if opName = "ge" then k >= SqliteValue.toInt64 arg
                                else if opName = "le" then k <= SqliteValue.toInt64 arg
                                else if opName = "rowid" then rid = SqliteValue.toInt64 arg
                                else true
                            in
                              ok andalso checkOps (os, args)
                            end
                        | checkOps _ = true
                    in
                      checkOps (ops, argv)
                    end
                  fun sortBy cmp xs =
                    let
                      fun ins (x, []) = [x]
                        | ins (x, y :: ys) =
                            if cmp (x, y) = GREATER then y :: ins (x, ys) else x :: y :: ys
                    in
                      List.foldl ins [] xs
                    end
                  val filtered = List.filter matches (!liveState)
                  val sorted =
                    if ordPart = "desc" then
                      sortBy (fn ((_, k1, _), (_, k2, _)) => Int64.compare (k2, k1)) filtered
                    else
                      sortBy (fn ((_, k1, _), (_, k2, _)) => Int64.compare (k1, k2)) filtered
                in
                  rowsRef := Vector.fromList sorted;
                  posRef := 0
                end

              fun eof () = !posRef >= Vector.length (!rowsRef)
              fun next () = posRef := !posRef + 1
              fun rowid () = #1 (Vector.sub (!rowsRef, !posRef))
              fun column col =
                let val (_, k, v) = Vector.sub (!rowsRef, !posRef)
                in
                  if col = 0 then SqliteValue.Int k
                  else if col = 1 then SqliteValue.Text v
                  else SqliteValue.Null
                end
              fun close () = rowsRef := Vector.fromList []
            in
              {filter = filter, next = next, eof = eof, column = column, rowid = rowid, close = close}
            end

          fun update (opn : SqliteVtab.update_op) : Int64.int =
            case opn of
              SqliteVtab.VtabDelete rid =>
                (liveState := List.filter (fn (r, _, _) => r <> rid) (!liveState);
                 log ("delete:" ^ Int64.toString rid);
                 rid)
            | SqliteVtab.VtabInsert {rowid, values} =>
                let
                  val rid =
                    case rowid of
                      SOME r => r
                    | NONE =>
                        let val r = !nextRid
                        in nextRid := Int64.+ (r, 1 : Int64.int); r
                        end
                  val k = case values of (v :: _) => SqliteValue.toInt64 v | [] => 0 : Int64.int
                  val txt = case values of (_ :: v :: _) => SqliteValue.toText v | _ => ""
                in
                  liveState := (rid, k, txt) :: List.filter (fn (r, _, _) => r <> rid) (!liveState);
                  log ("insert:" ^ Int64.toString rid);
                  rid
                end
            | SqliteVtab.VtabUpdate {oldRowid, newRowid, values} =>
                let
                  val k = case values of (v :: _) => SqliteValue.toInt64 v | [] => 0 : Int64.int
                  val txt = case values of (_ :: v :: _) => SqliteValue.toText v | _ => ""
                in
                  liveState := (newRowid, k, txt) :: List.filter (fn (r, _, _) => r <> oldRowid andalso r <> newRowid) (!liveState);
                  log ("update:" ^ Int64.toString oldRowid ^ "->" ^ Int64.toString newRowid);
                  newRowid
                end
        in
          {schemaSql = "CREATE TABLE x(k INT, v TEXT)",
           bestIndex = bestIndex,
           openCursor = openCursor,
           update = SOME update,
           beginTx = SOME (fn () => log "beginTx"),
           syncTx = SOME (fn () => log "syncTx"),
           commitTx = SOME (fn () => (committedState := !liveState; log "commitTx")),
           rollbackTx = SOME (fn () => (liveState := !committedState; savepoints := []; log "rollbackTx")),
           savepoint = SOME (fn sid => (savepoints := (sid, !liveState) :: (!savepoints); log ("savepoint:" ^ Int.toString sid))),
           release = SOME (fn sid => (savepoints := List.filter (fn (id, _) => id <> sid) (!savepoints); log ("release:" ^ Int.toString sid))),
           rollbackTo = SOME (fn sid =>
             let
               fun findSp [] = ()
                 | findSp ((id, st) :: rest) =
                     if id = sid then liveState := st else findSp rest
             in
               findSp (!savepoints);
               log ("rollbackTo:" ^ Int.toString sid)
             end),
           rename = SOME (fn newName => log ("rename:" ^ newName)),
           disconnect = fn () => log "disconnect",
           destroy = fn () => (committedState := []; liveState := []; log "destroy")}
        end
    in
      {create = SOME makeVtab, connect = makeVtab}
    end

  fun testBestIndexAndPushdown () =
    Sqlite.withMemory (fn db =>
      let
        val events = ref []
        val filterLog = ref []
        val () = Sqlite.registerModule (db, "kvmem", mkTrackedKvModule (events, filterLog))
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE t USING kvmem(arg1)")
        val () = Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (10, 1, 'one'), (20, 2, 'two'), (30, 3, 'three'), (40, 4, 'four')")

        val eqRows = Sqlite.query (db, "SELECT rowid, k, v FROM t WHERE k = 2", [])
        val () = check ("eq pushdown count = 1", List.length eqRows = 1)
        val () = check ("eq pushdown value = two",
          case eqRows of
            [r] => Sqlite.colInt64 (r, 0) = (20 : Int64.int) andalso Sqlite.colText (r, 2) = "two"
          | _ => false)
        val () = check ("filter received eq constraint",
          case !filterLog of
            (idxNum, _, [v]) :: _ => idxNum = 1 andalso valEq (v, SqliteValue.Int 2)
          | _ => false)

        val rangeRows = Sqlite.query (db, "SELECT k, v FROM t WHERE k >= 2 AND k <= 3 ORDER BY k DESC", [])
        val () = check ("range + orderByConsumed DESC",
          List.map (fn r => (Sqlite.colInt (r, 0), Sqlite.colText (r, 1))) rangeRows =
          [(3, "three"), (2, "two")])

        val eqp = Sqlite.explainQueryPlan (db, "SELECT k, v FROM t WHERE k = 2")
        val () = check ("explainQueryPlan non-empty", not (null eqp))
      in
        ()
      end)

  fun testWritableCrud () =
    Sqlite.withMemory (fn db =>
      let
        val events = ref []
        val filterLog = ref []
        val () = Sqlite.registerModule (db, "kvmem", mkTrackedKvModule (events, filterLog))
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE t USING kvmem()")
        val () = Sqlite.exec (db, "INSERT INTO t(k, v) VALUES (100, 'alpha')")
        val r1 = Sqlite.lastInsertRowid db
        val () = check ("auto rowid assigned", r1 >= (1 : Int64.int))
        val () = check ("changes after insert = 1", Sqlite.changes db = (1 : Int64.int))

        val () = Sqlite.execParams (db, "UPDATE t SET v = 'beta' WHERE rowid = ?", [SqliteValue.Int r1])
        val () = check ("updated row value",
          case Sqlite.queryOne (db, "SELECT v FROM t WHERE rowid = ?", [SqliteValue.Int r1]) of
            SOME r => Sqlite.colText (r, 0) = "beta"
          | NONE => false)

        val () = Sqlite.execParams (db, "DELETE FROM t WHERE rowid = ?", [SqliteValue.Int r1])
        val () = check ("deleted row absent",
          not (Option.isSome (Sqlite.queryOne (db, "SELECT v FROM t", []))))
      in
        ()
      end)

  fun testTransactionsAndSavepoints () =
    Sqlite.withMemory (fn db =>
      let
        val events = ref []
        val filterLog = ref []
        val () = Sqlite.registerModule (db, "kvmem", mkTrackedKvModule (events, filterLog))
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE t USING kvmem()")

        (* Committed transaction *)
        val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
          Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (1, 10, 'committed')"))
        val () = check ("committed row visible", List.length (Sqlite.query (db, "SELECT k FROM t", [])) = 1)
        val () = check ("commitTx fired", List.exists (fn e => e = "commitTx") (!events))

        (* Rolled-back transaction *)
        val rolledBack =
          (Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
             (Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (2, 20, 'aborted')");
              raise Fail "abort"));
           false)
          handle Fail "abort" => true
        val () = check ("exception caught after tx rollback", rolledBack)
        val () = check ("aborted row not present", List.length (Sqlite.query (db, "SELECT k FROM t", [])) = 1)
        val () = check ("rollbackTx fired", List.exists (fn e => e = "rollbackTx") (!events))

        (* Savepoint rollbackTo *)
        val () = Sqlite.exec (db, "BEGIN")
        val () = Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (3, 30, 'kept')")
        val () = Sqlite.exec (db, "SAVEPOINT sp1")
        val () = Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (4, 40, 'undone')")
        val () = Sqlite.exec (db, "ROLLBACK TO sp1")
        val () = Sqlite.exec (db, "RELEASE sp1")
        val () = Sqlite.exec (db, "COMMIT")
        val ks = List.map (fn r => Sqlite.colInt (r, 0)) (Sqlite.query (db, "SELECT k FROM t ORDER BY k", []))
        val () = check ("savepoint rollback preserved k=10,30 and discarded k=40", ks = [10, 30])
      in
        ()
      end)

  fun testJsonEachAndJsonTree () =
    Sqlite.withMemory (fn db =>
      let
        val eachRows = Sqlite.query (db,
          "SELECT key, value, type, atom, fullkey, path FROM json_each('{\"a\":10,\"b\":[1,2]}') ORDER BY id", [])
        val () = check ("json_each count = 2", List.length eachRows = 2)
        val () = check ("json_each first key=a, type=integer, atom=10",
          case eachRows of
            (r :: _) =>
              Sqlite.colText (r, 0) = "a"
              andalso Sqlite.colInt (r, 1) = 10
              andalso Sqlite.colText (r, 2) = "integer"
              andalso Sqlite.colInt (r, 3) = 10
              andalso Sqlite.colText (r, 4) = "$.a"
              andalso Sqlite.colText (r, 5) = "$"
          | _ => false)

        val arrRows = Sqlite.query (db,
          "SELECT key, value FROM json_each('{\"arr\":[10,20,30]}', '$.arr') ORDER BY key", [])
        val () = check ("json_each path $.arr count = 3", List.length arrRows = 3)

        val treeRows = Sqlite.query (db,
          "SELECT fullkey, value FROM json_tree('{\"x\":{\"y\":42},\"z\":\"hi\"}') WHERE type = 'integer'", [])
        val () = check ("json_tree filtered integer row",
          case treeRows of
            [r] => Sqlite.colText (r, 0) = "$.x.y" andalso Sqlite.colInt (r, 1) = 42
          | _ => false)
      in
        ()
      end)

  fun testRenameAndDestroy () =
    Sqlite.withMemory (fn db =>
      let
        val events = ref []
        val filterLog = ref []
        val () = Sqlite.registerModule (db, "kvmem", mkTrackedKvModule (events, filterLog))
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE t USING kvmem()")
        val () = Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (1, 5, 'hello')")
        val () = Sqlite.exec (db, "ALTER TABLE t RENAME TO t2")
        val () = check ("renamed table queryable",
          case Sqlite.queryOne (db, "SELECT v FROM t2 WHERE k = 5", []) of
            SOME r => Sqlite.colText (r, 0) = "hello"
          | NONE => false)
        val () = Sqlite.exec (db, "DROP TABLE t2")
        val () = check ("destroy callback invoked", List.exists (fn e => e = "destroy") (!events))
      in
        ()
      end)

  fun testDisconnectOnceAndFts5Rename () =
    let
      val events = ref []
      val filterLog = ref []
      val () = Sqlite.withMemory (fn db =>
        (Sqlite.registerModule (db, "kvmem", mkTrackedKvModule (events, filterLog));
         Sqlite.exec (db, "CREATE VIRTUAL TABLE t USING kvmem()");
         Sqlite.exec (db, "INSERT INTO t(rowid, k, v) VALUES (1, 9, 'ok')");
         (* Also verify FTS5 ALTER TABLE RENAME reconnects cleanly to renamed shadow tables *)
         Sqlite.exec (db, "CREATE VIRTUAL TABLE f1 USING fts5(body)");
         Sqlite.exec (db, "INSERT INTO f1(rowid, body) VALUES (1, 'hello world')");
         Sqlite.exec (db, "ALTER TABLE f1 RENAME TO f2");
         check ("renamed FTS5 table queryable with new shadow table names",
           List.length (Sqlite.query (db, "SELECT rowid FROM f2 WHERE f2 MATCH 'hello'", [])) = 1);
         Sqlite.exec (db, "INSERT INTO f2(rowid, body) VALUES (2, 'second hello')");
         check ("renamed FTS5 table writable after rename",
           List.length (Sqlite.query (db, "SELECT rowid FROM f2 WHERE f2 MATCH 'hello'", [])) = 2)))
      val discCount = List.length (List.filter (fn e => e = "disconnect") (!events))
    in
      check ("close invokes vtab disconnect exactly once", discCount = 1)
    end

  val tests =
    Test.describe "sqlite-vtab"
      [Test.it "bestIndex-pushdown-and-orderBy" testBestIndexAndPushdown,
       Test.it "writable-vtab-crud" testWritableCrud,
       Test.it "vtab-transactions-and-savepoints" testTransactionsAndSavepoints,
       Test.it "json-each-and-json-tree" testJsonEachAndJsonTree,
       Test.it "rename-and-destroy" testRenameAndDestroy,
       Test.it "disconnect-once-and-fts5-rename" testDisconnectOnceAndFts5Rename]
end

structure SqliteVtabMain = Main (struct val name = "sqlite-vtab" val tests = SqliteVtabTest.tests end)
val () = SqliteVtabMain.main ()
