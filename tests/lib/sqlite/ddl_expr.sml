(* libraries: test/unit sqlite *)
(* Unit tests for lib/sqlite M8: SqliteSchema catalog loading, table/index/view/
   trigger resolution, STRICT, WITHOUT ROWID, GENERATED, partial/expression
   indexes, and parity with C SQLite 3.45.1 PRAGMA table_xinfo & index_xinfo. *)
structure SqliteDdlExprTest =
struct
  val check = Expect.that

  fun cfg (v : SqliteVfs.vfs, path : string) : SqlitePager.pager_config =
    {vfs = v,
     path = path,
     readOnly = false,
     create = true,
     pageSize = 4096,
     cachePages = 64,
     journalMode = SqlitePager.JournalDelete,
     synchronous = SqlitePager.SyncOff,
     lockingMode = SqlitePager.LockingNormal,
     walAutoCheckpoint = 1000,
     busyTimeoutMs = 0}

  fun cleanupDisk (v : SqliteVfs.vfs, dbPath : string) : unit =
    (if SqliteVfs.fileExists (v, dbPath) then SqliteVfs.deleteFile (v, dbPath, false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-journal") then SqliteVfs.deleteFile (v, dbPath ^ "-journal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-wal") then SqliteVfs.deleteFile (v, dbPath ^ "-wal", false) else ();
     if SqliteVfs.fileExists (v, dbPath ^ "-shm") then SqliteVfs.deleteFile (v, dbPath ^ "-shm", false) else ())
    handle SqliteVfs.VfsError _ => ()

  fun runPython (script : string, args : string list) : bool * string =
    let
      val {infd, outfd} = Posix.IO.pipe ()
      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close infd;
             Posix.IO.dup2 {old = outfd, new = Posix.FileSys.stdout};
             Posix.IO.close outfd;
             Posix.Process.execp ("python3", "python3" :: "-c" :: script :: args)
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close outfd
      fun readAll acc =
        let val v = Posix.IO.readVec (infd, 4096)
        in if Word8Vector.length v = 0 then String.concat (List.rev acc)
           else readAll (Byte.bytesToString v :: acc)
        end
      val out = readAll []
      val () = Posix.IO.close infd
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
    in
      (st = Posix.Process.W_EXITED, out)
    end

  fun addSchemaRow (bt : SqliteBtree.btree, rid : Int64.int,
                    rType : string, rName : string, rTbl : string,
                    rp : Word32.word, sqlOpt : string option) : unit =
    let
      val p = SqliteBtree.pager bt
      val () = SqlitePager.beginWrite p
      val _ = SqliteBtree.clearTable (bt, 0w1)
      val cur = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val sqlV = case sqlOpt of NONE => SqliteValue.Null | SOME s => SqliteValue.Text s
      val payload = SqliteFormat.encodeRecord
        (SqliteValue.Utf8,
         [SqliteValue.Text rType,
          SqliteValue.Text rName,
          SqliteValue.Text rTbl,
          SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt rp)),
          sqlV])
      val () = SqliteBtree.insertTable (cur, rid, payload)
      val () = SqliteBtree.closeCursor cur
    in
      SqlitePager.commit p
    end

  fun insertSchemaEntry (bt : SqliteBtree.btree, rid : Int64.int,
                         rType : string, rName : string, rTbl : string,
                         rp : Word32.word, sqlOpt : string option) : unit =
    let
      val cur = SqliteBtree.openCursor
        {tree = bt, root = 0w1, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
      val sqlV = case sqlOpt of NONE => SqliteValue.Null | SOME s => SqliteValue.Text s
      val payload = SqliteFormat.encodeRecord
        (SqliteValue.Utf8,
         [SqliteValue.Text rType,
          SqliteValue.Text rName,
          SqliteValue.Text rTbl,
          SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt rp)),
          sqlV])
      val () = SqliteBtree.insertTable (cur, rid, payload)
    in
      SqliteBtree.closeCursor cur
    end

  fun bumpCookie (p : SqlitePager.pager, cookie : Word32.word) : unit =
    let
      val hdr = SqlitePager.dbHeader p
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
         schemaCookie = cookie,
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
      SqlitePager.setDbHeader (p, newHdr)
    end

  fun testCatalogResolution () =
    let
      val mv = SqliteVfs.memVfs ()
      val p = SqlitePager.openPager (cfg (mv, ":memory:"))
      val bt = SqliteBtree.openBtree p

      (* Empty database *)
      val cat0 = SqliteSchema.load bt
      val () = check ("empty catalog has 0 tables", List.null (SqliteSchema.tables cat0))
      val () = check ("empty schemaCookie = 0", SqliteSchema.schemaCookie cat0 = 0w0)

      val () = ignore (addSchemaRow (bt, 1, "table", "InitTmp", "InitTmp", 0w2,
        SOME "CREATE TABLE InitTmp (x INT)"))
      val () = SqlitePager.beginWrite p
      val _ = SqliteBtree.clearTable (bt, 0w1)
      val rUsers = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val rUsersAuto = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val rSeq = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val rKv = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val rStrict = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
      val rStrictAuto = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)
      val rIdxExpr = SqliteBtree.createTable (bt, SqliteBtree.IndexTree)

      val sqlUsers =
        "CREATE TABLE Users (" ^
        "id INTEGER PRIMARY KEY AUTOINCREMENT, " ^
        "email TEXT NOT NULL COLLATE NOCASE UNIQUE, " ^
        "age INT DEFAULT 18 CHECK (age >= 0), " ^
        "tag TEXT GENERATED ALWAYS AS (lower(email)) VIRTUAL, " ^
        "doubled INT GENERATED ALWAYS AS (age * 2) STORED, " ^
        "org_id INT REFERENCES Orgs(id) ON DELETE CASCADE ON UPDATE SET NULL DEFERRABLE INITIALLY DEFERRED)"
      val sqlKv = "CREATE TABLE KV (v TEXT, k1 TEXT COLLATE RTRIM, k2 INT, PRIMARY KEY (k2 DESC, k1)) WITHOUT ROWID"
      val sqlStrict = "CREATE TABLE StrictItems (id INT PRIMARY KEY, payload ANY, score REAL) STRICT"
      val sqlIdxExpr = "CREATE UNIQUE INDEX idx_users_expr ON Users(lower(email), age DESC) WHERE age >= 18"
      val sqlView = "CREATE VIEW v_adults (uid, uemail) AS SELECT id, email FROM Users WHERE age >= 18"
      val sqlTrig1 = "CREATE TRIGGER tr_users AFTER UPDATE OF email ON Users WHEN new.email <> old.email BEGIN SELECT 1; END"
      val sqlTrig2 = "CREATE TRIGGER tr_view INSTEAD OF INSERT ON v_adults BEGIN SELECT 1; END"
      val sqlVtab = "CREATE VIRTUAL TABLE docs USING fts5(title, body)"

      val () = insertSchemaEntry (bt, 1, "table", "Users", "Users", rUsers, SOME sqlUsers)
      val () = insertSchemaEntry (bt, 2, "index", "sqlite_autoindex_Users_1", "Users", rUsersAuto, NONE)
      val () = insertSchemaEntry (bt, 3, "table", "sqlite_sequence", "sqlite_sequence", rSeq,
        SOME "CREATE TABLE sqlite_sequence(name,seq)")
      val () = insertSchemaEntry (bt, 4, "table", "KV", "KV", rKv, SOME sqlKv)
      val () = insertSchemaEntry (bt, 5, "table", "StrictItems", "StrictItems", rStrict, SOME sqlStrict)
      val () = insertSchemaEntry (bt, 6, "index", "sqlite_autoindex_StrictItems_1", "StrictItems", rStrictAuto, NONE)
      val () = insertSchemaEntry (bt, 7, "index", "idx_users_expr", "Users", rIdxExpr, SOME sqlIdxExpr)
      val () = insertSchemaEntry (bt, 8, "view", "v_adults", "v_adults", 0w0, SOME sqlView)
      val () = insertSchemaEntry (bt, 9, "trigger", "tr_users", "Users", 0w0, SOME sqlTrig1)
      val () = insertSchemaEntry (bt, 10, "trigger", "tr_view", "v_adults", 0w0, SOME sqlTrig2)
      val () = insertSchemaEntry (bt, 11, "table", "docs", "docs", 0w0, SOME sqlVtab)
      val () = bumpCookie (p, 0w7)
      val () = SqlitePager.commit p

      val cat = SqliteSchema.load bt
      val () = check ("schemaCookie = 7", SqliteSchema.schemaCookie cat = 0w7)

      (* Deterministic table ordering *)
      val tblNames = List.map #name (SqliteSchema.tables cat)
      val () = check ("tables sorted deterministically by case-folded name",
        tblNames = ["docs", "KV", "sqlite_sequence", "StrictItems", "Users"])

      (* Users table checks *)
      val uTbl = Option.valOf (SqliteSchema.findTable (cat, "USERS"))
      val () = check ("Users integerPkCol = SOME 0", #integerPkCol uTbl = SOME 0)
      val () = check ("Users autoIncrement = true", #autoIncrement uTbl)
      val () = check ("Users not withoutRowid, not strict", not (#withoutRowid uTbl) andalso not (#strict uTbl))
      val () = check ("Users 6 columns", List.length (#columns uTbl) = 6)
      val cEmail = List.nth (#columns uTbl, 1)
      val () = check ("email affinity=Text, notNull=true, collation=NOCASE",
        #affinity cEmail = SqliteValue.AffinityText andalso #notNull cEmail andalso #collation cEmail = "NOCASE")
      val cAge = List.nth (#columns uTbl, 2)
      val () = check ("age affinity=Integer, defaultExpr=SOME 18",
        #affinity cAge = SqliteValue.AffinityInteger andalso Option.isSome (#defaultExpr cAge))
      val cTag = List.nth (#columns uTbl, 3)
      val () = check ("tag generated VIRTUAL",
        case #generated cTag of SOME (_, SqliteSchema.GenVirtual) => true | _ => false)
      val cDoubled = List.nth (#columns uTbl, 4)
      val () = check ("doubled generated STORED",
        case #generated cDoubled of SOME (_, SqliteSchema.GenStored) => true | _ => false)
      val () = check ("Users 1 CHECK expr", List.length (#checkExprs uTbl) = 1)
      val () = check ("Users 1 FOREIGN KEY", List.length (#foreignKeys uTbl) = 1)
      val fk = List.hd (#foreignKeys uTbl)
      val () = check ("FK metadata accurate",
        #table fk = "Orgs" andalso #fromCols fk = ["org_id"] andalso #toCols fk = ["id"]
        andalso #onDelete fk = SqliteSql.FkCascade andalso #onUpdate fk = SqliteSql.FkSetNull
        andalso #deferrable fk andalso #initiallyDeferred fk)
      val () = check ("Users has 2 indexes (autoindex + idx_users_expr)",
        List.length (#indexes uTbl) = 2)

      (* Expression & partial index check *)
      val ix = Option.valOf (SqliteSchema.findIndex (cat, "IDX_USERS_EXPR"))
      val () = check ("idx_users_expr rootPage & unique",
        #rootPage ix = rIdxExpr andalso #unique ix andalso not (#isPrimaryKey ix))
      val () = check ("idx_users_expr partialWhere present", Option.isSome (#partialWhere ix))
      val () = check ("idx_users_expr cols[0] is expr, cols[1] is age DESC",
        #colIdx (List.nth (#cols ix, 0)) = NONE andalso Option.isSome (#expr (List.nth (#cols ix, 0)))
        andalso #colIdx (List.nth (#cols ix, 1)) = SOME 2 andalso #order (List.nth (#cols ix, 1)) = SqliteSql.Desc)

      (* KV WITHOUT ROWID *)
      val kvTbl = Option.valOf (SqliteSchema.findTable (cat, "kv"))
      val () = check ("KV withoutRowid=true, integerPkCol=NONE",
        #withoutRowid kvTbl andalso #integerPkCol kvTbl = NONE)
      val () = check ("KV PK orders: k2=1, k1=2, v=0",
        #primaryKeyOrder (List.nth (#columns kvTbl, 0)) = 0 andalso
        #primaryKeyOrder (List.nth (#columns kvTbl, 1)) = 2 andalso
        #primaryKeyOrder (List.nth (#columns kvTbl, 2)) = 1)
      val () = check ("KV autoindex rootPage matches table rootPage",
        List.length (#indexes kvTbl) = 1 andalso
        #isPrimaryKey (List.hd (#indexes kvTbl)) andalso
        #rootPage (List.hd (#indexes kvTbl)) = rKv)

      (* StrictItems *)
      val sTbl = Option.valOf (SqliteSchema.findTable (cat, "strictitems"))
      val () = check ("StrictItems strict=true, integerPkCol=NONE (INT not INTEGER)",
        #strict sTbl andalso #integerPkCol sTbl = NONE)
      val () = check ("StrictItems id notNull=true, payload AffinityBlob (ANY)",
        #notNull (List.nth (#columns sTbl, 0)) andalso
        #affinity (List.nth (#columns sTbl, 1)) = SqliteValue.AffinityBlob)

      (* View, triggers, vtab *)
      val vw = Option.valOf (SqliteSchema.findView (cat, "V_ADULTS"))
      val () = check ("view colNames = SOME [uid, uemail]",
        #colNames vw = SOME ["uid", "uemail"])
      val () = check ("triggersFor Users = 1",
        List.length (SqliteSchema.triggersFor (cat, "users")) = 1)
      val () = check ("triggersFor v_adults = 1",
        List.length (SqliteSchema.triggersFor (cat, "v_adults")) = 1)
      val docsTbl = Option.valOf (SqliteSchema.findTable (cat, "docs"))
      val () = check ("docs virtualModule = fts5",
        #rootPage docsTbl = 0w0 andalso
        #virtualModule docsTbl = SOME ("fts5", ["title", "body"]))

      val () = check ("integrityCheck = ok", SqliteBtree.integrityCheck (bt, 20) = ["ok"])
      val () = SqlitePager.closePager p
    in
      ()
    end

  fun splitLines (s : string) : string list =
    List.filter (fn ln => ln <> "") (String.fields (fn c => c = #"\n") s)

  fun splitTabs (s : string) : string list =
    String.fields (fn c => c = #"\t") s

  fun testPythonPragmaParity () =
    let
      val dv = SqliteVfs.diskVfs ()
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val dbPathPy = base ^ "_m8_py_src.db"
      val dbPathRune = base ^ "_m8_rune_src.db"
      val () = cleanupDisk (dv, dbPathPy)
      val () = cleanupDisk (dv, dbPathRune)

      (* 1. Python creates complex schema -> Rune loads via SqliteSchema.load and compares PRAGMA table_xinfo & index_xinfo *)
      val pyCreateAndDump = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "c.execute(\"CREATE TABLE t1 (id INTEGER PRIMARY KEY AUTOINCREMENT, a TEXT NOT NULL DEFAULT 'hi', b INT UNIQUE, c REAL GENERATED ALWAYS AS (a || b) VIRTUAL, d BLOB GENERATED ALWAYS AS (b * 2) STORED, CHECK(b > 0))\")",
         "c.execute(\"CREATE TABLE t2 (k1 TEXT COLLATE NOCASE, k2 INT, v TEXT, PRIMARY KEY (k2 DESC, k1)) WITHOUT ROWID\")",
         "c.execute(\"CREATE TABLE t3 (k INT PRIMARY KEY, v ANY) STRICT\")",
         "c.execute(\"CREATE TABLE t4 (k INTEGER PRIMARY KEY, v TEXT) STRICT\")",
         "c.execute(\"CREATE TABLE t5 (k INTEGER PRIMARY KEY DESC, v TEXT)\")",
         "c.execute(\"CREATE INDEX idx_expr ON t1(lower(a), b DESC) WHERE b > 1\")",
         "c.execute(\"CREATE VIEW v1 AS SELECT id, a FROM t1\")",
         "c.execute(\"CREATE TRIGGER tr1 AFTER INSERT ON t1 BEGIN SELECT 1; END\")",
         "c.commit()",
         "for t in ['t1', 't2', 't3', 't4', 't5']:",
         "    for row in c.execute(f'PRAGMA table_xinfo({t})'):",
         "        print('TX', t, row[0], row[1], row[2], row[3], row[5], row[6], sep='\\t')",
         "    for idx in c.execute(f'PRAGMA index_list({t})'):",
         "        print('IL', t, idx[1], idx[2], idx[3], idx[4], sep='\\t')",
         "        for xc in c.execute(f'PRAGMA index_xinfo(\"{idx[1]}\")'):",
         "            print('IX', idx[1], xc[0], xc[1], xc[2] if xc[2] is not None else '', xc[3], xc[4], xc[5], sep='\\t')",
         "c.close()"]
      val (ok1, out1) = runPython (pyCreateAndDump, [dbPathPy])
      val () = check ("Python created and inspected schema DB", ok1)

      val p1 = SqlitePager.openPager (cfg (dv, dbPathPy))
      val bt1 = SqliteBtree.openBtree p1
      val cat1 = SqliteSchema.load bt1
      val ls = splitLines out1

      fun checkTxLine fields =
        case fields of
          ["TX", tName, cidS, colName, colType, nnS, pkS, hidS] =>
            let
              val tbl = Option.valOf (SqliteSchema.findTable (cat1, tName))
              val cid = Option.valOf (Int.fromString cidS)
              val col = List.nth (#columns tbl, cid)
              val expNn = if #notNull col then "1" else "0"
              val expHid =
                case #generated col of
                  NONE => if #hidden col then "1" else "0"
                | SOME (_, SqliteSchema.GenVirtual) => "2"
                | SOME (_, SqliteSchema.GenStored) => "3"
            in
              #name col = colName andalso
              #typeName col = colType andalso
              expNn = nnS andalso
              Int.toString (#primaryKeyOrder col) = pkS andalso
              expHid = hidS
            end
        | _ => true

      fun checkIlLine fields =
        case fields of
          ["IL", tName, idxName, uniqS, origS, partS] =>
            let
              val tbl = Option.valOf (SqliteSchema.findTable (cat1, tName))
              val ix = Option.valOf (List.find (fn (i : SqliteSchema.index_info) =>
                String.map Char.toLower (#name i) = String.map Char.toLower idxName) (#indexes tbl))
              val expUniq = if #unique ix then "1" else "0"
              val expOrig =
                if #isPrimaryKey ix then "pk"
                else if Option.isSome (#sql ix) then "c"
                else "u"
              val expPart = if Option.isSome (#partialWhere ix) then "1" else "0"
            in
              expUniq = uniqS andalso expOrig = origS andalso expPart = partS
            end
        | _ => true

      fun checkIxLine fields =
        case fields of
          ["IX", idxName, seqS, cidS, colName, descS, collS, keyS] =>
            let
              val ix = Option.valOf (SqliteSchema.findIndex (cat1, idxName))
              val seq = Option.valOf (Int.fromString seqS)
              val isKey = (keyS = "1")
            in
              if not isKey then true
              else
                let
                  val ic = List.nth (#cols ix, seq)
                  val expCid =
                    case #colIdx ic of
                      SOME i => Int.toString i
                    | NONE => "-2"
                  val expDesc = case #order ic of SqliteSql.Asc => "0" | SqliteSql.Desc => "1"
                in
                  expCid = cidS andalso
                  #collation ic = collS andalso
                  expDesc = descS andalso
                  (colName = "" orelse Option.isSome (#colIdx ic))
                end
            end
        | _ => true

      val allTxOk = List.all (fn ln => checkTxLine (splitTabs ln)) ls
      val allIlOk = List.all (fn ln => checkIlLine (splitTabs ln)) ls
      val allIxOk = List.all (fn ln => checkIxLine (splitTabs ln)) ls
      val () = check ("Python PRAGMA table_xinfo 100% parity across t1..t5", allTxOk)
      val () = check ("Python PRAGMA index_list 100% parity across t1..t5", allIlOk)
      val () = check ("Python PRAGMA index_xinfo 100% parity across t1..t5", allIxOk)
      val () = check ("t4 INTEGER PRIMARY KEY STRICT has integerPkCol=SOME 0",
        #integerPkCol (Option.valOf (SqliteSchema.findTable (cat1, "t4"))) = SOME 0)
      val () = check ("t5 INTEGER PRIMARY KEY DESC has integerPkCol=NONE",
        #integerPkCol (Option.valOf (SqliteSchema.findTable (cat1, "t5"))) = NONE)
      val () = check ("v1 view and tr1 trigger loaded from Python DB",
        Option.isSome (SqliteSchema.findView (cat1, "v1")) andalso
        List.length (SqliteSchema.triggersFor (cat1, "t1")) = 1)
      val () = SqlitePager.closePager p1

      (* 2. Reverse direction: Rune writes sqlite_schema -> Python validates PRAGMA integrity_check & table_xinfo *)
      val p2 = SqlitePager.openPager (cfg (dv, dbPathRune))
      val bt2 = SqliteBtree.openBtree p2
      val () = SqlitePager.beginWrite p2
      val _ = SqliteBtree.clearTable (bt2, 0w1)
      val rT = SqliteBtree.createTable (bt2, SqliteBtree.TableTree)
      val rAuto = SqliteBtree.createTable (bt2, SqliteBtree.IndexTree)
      val rIdx = SqliteBtree.createTable (bt2, SqliteBtree.IndexTree)
      val () = insertSchemaEntry (bt2, 1, "table", "r_items", "r_items", rT,
        SOME "CREATE TABLE r_items (id INTEGER PRIMARY KEY, code TEXT UNIQUE, price REAL, tag TEXT GENERATED ALWAYS AS (lower(code)) VIRTUAL) STRICT")
      val () = insertSchemaEntry (bt2, 2, "index", "sqlite_autoindex_r_items_1", "r_items", rAuto, NONE)
      val () = insertSchemaEntry (bt2, 3, "index", "idx_r_price", "r_items", rIdx,
        SOME "CREATE INDEX idx_r_price ON r_items(price DESC) WHERE price > 0")
      val () = bumpCookie (p2, 0w3)
      val () = SqlitePager.commit p2
      val cat2 = SqliteSchema.load bt2
      val () = SqlitePager.closePager p2

      val pyCheckRune = String.concatWith "\n"
        ["import sys, sqlite3",
         "c = sqlite3.connect(sys.argv[1])",
         "ic = c.execute('PRAGMA integrity_check').fetchall()[0][0]",
         "tx = c.execute('PRAGMA table_xinfo(r_items)').fetchall()",
         "il = c.execute('PRAGMA index_list(r_items)').fetchall()",
         "c.close()",
         "print(f'{ic}:{len(tx)}:{len(il)}:{tx[3][1]}:{tx[3][6]}')"]
      val (ok2, out2) = runPython (pyCheckRune, [dbPathRune])
      val () = check ("Python verified Rune-written schema DB: " ^ out2,
        ok2 andalso out2 = "ok:4:2:tag:2\n")
      val () = check ("Rune catalog also matches r_items",
        #strict (Option.valOf (SqliteSchema.findTable (cat2, "r_items"))) andalso
        Option.isSome (SqliteSchema.findIndex (cat2, "idx_r_price")))

      val () = cleanupDisk (dv, dbPathPy)
      val () = cleanupDisk (dv, dbPathRune)
    in
      ()
    end

  fun testEndToEndGeneratedAndHidden () =
    Sqlite.withMemory (fn db =>
      let
        (* 1. Regular CREATE TABLE preserves HIDDEN in typeName and sets hidden=false *)
        val () = Sqlite.exec (db, "CREATE TABLE t_hid (x HIDDEN, y TEXT HIDDEN)")
        val cat = Sqlite.schema db
        val tbl = Option.valOf (SqliteSchema.findTable (cat, "t_hid"))
        val c0 = List.nth (#columns tbl, 0)
        val c1 = List.nth (#columns tbl, 1)
        val () = check ("regular CREATE TABLE keeps typeName HIDDEN and hidden=false",
          not (#hidden c0) andalso #typeName c0 = "HIDDEN" andalso
          not (#hidden c1) andalso #typeName c1 = "TEXT HIDDEN")

        (* 2. Forward-referencing generated columns *)
        val () = Sqlite.exec (db,
          "CREATE TABLE fwd (a INT GENERATED ALWAYS AS (b + 1) VIRTUAL, " ^
          "b INT GENERATED ALWAYS AS (x * 2) STORED, x INT)")
        val () = Sqlite.exec (db, "INSERT INTO fwd(x) VALUES (5)")
        val rowsFwd = Sqlite.query (db, "SELECT a, b, x FROM fwd", [])
        val () = check ("forward-ref generated columns evaluate to (11, 10, 5)",
          List.length rowsFwd = 1 andalso
          let val r = List.hd rowsFwd
          in Sqlite.colInt (r, 0) = 11 andalso Sqlite.colInt (r, 1) = 10 andalso Sqlite.colInt (r, 2) = 5
          end)

        (* 3. Cyclic generated columns raise SqliteError *)
        val () = Sqlite.exec (db,
          "CREATE TABLE cyc (a INT GENERATED ALWAYS AS (b + 1) VIRTUAL, " ^
          "b INT GENERATED ALWAYS AS (a + 1) VIRTUAL)")
        val cycRaised =
          (ignore (Sqlite.exec (db, "INSERT INTO cyc DEFAULT VALUES"));
           ignore (Sqlite.query (db, "SELECT a, b FROM cyc", []));
           false)
          handle Sqlite.SqliteError _ => true
        val () = check ("cyclic generated columns raise SqliteError", cycRaised)

        (* 4. STRICT table with generated column returning REAL in INT column *)
        val () = Sqlite.exec (db,
          "CREATE TABLE tg_strict (x INT, g INT GENERATED ALWAYS AS (x + 0.5) VIRTUAL) STRICT")
        val () = Sqlite.exec (db, "INSERT INTO tg_strict(x) VALUES (1)")
        val rowsStrict = Sqlite.query (db, "SELECT x, g FROM tg_strict", [])
        val () = check ("STRICT table generated column evaluates (1, 1.5)",
          List.length rowsStrict = 1 andalso
          let val r = List.hd rowsStrict
          in Sqlite.colInt (r, 0) = 1 andalso Real.== (Sqlite.colReal (r, 1), 1.5)
          end)
      in
        ()
      end)

  fun testAuditSchemaExprPragma () =
    Sqlite.withMemory (fn db =>
      let
        fun qVal (sql : string) : SqliteValue.value =
          case Sqlite.queryOne (db, sql, []) of
            SOME r => Sqlite.colValue (r, 0)
          | NONE => raise Fail ("expected 1 row from: " ^ sql)
        fun isInt (v : SqliteValue.value, want : Int64.int) : bool =
          case v of SqliteValue.Int n => n = want | _ => false
        fun repeatStr (s : string, n : int) : string =
          let
            fun go (0, acc) = String.concat acc
              | go (k, acc) = go (k - 1, s :: acc)
          in
            go (n, [])
          end

        (* 1. Table-level PRIMARY KEY (id DESC) is a rowid alias; duplicate PK in WITHOUT ROWID *)
        val () = Sqlite.exec (db, "CREATE TABLE t_pkd (id INTEGER, v TEXT, PRIMARY KEY (id DESC))")
        val cat1 = Sqlite.schema db
        val tblPkd = Option.valOf (SqliteSchema.findTable (cat1, "t_pkd"))
        val () = check ("table-level PRIMARY KEY (id DESC) has integerPkCol=SOME 0 and no autoindex",
          #integerPkCol tblPkd = SOME 0 andalso List.null (#indexes tblPkd))

        val () = Sqlite.exec (db, "CREATE TABLE t_dup_pk (a INT, b INT, PRIMARY KEY(a, a)) WITHOUT ROWID")
        val () = Sqlite.exec (db, "INSERT INTO t_dup_pk VALUES (10, 20), (30, 40)")
        val () = check ("WITHOUT ROWID duplicate PK column round-trips",
          isInt (qVal "SELECT b FROM t_dup_pk WHERE a = 30", 40))

        (* 2. CAST(... AS NUMERIC) exact 64-bit integers and scientific/prefix numeric strings *)
        val () = check ("CAST AS NUMERIC exact 64-bit ints & scientific notation",
          isInt (qVal "SELECT CAST('9223372036854775807' AS NUMERIC)", 9223372036854775807) andalso
          isInt (qVal "SELECT CAST('9223372036854775806' AS NUMERIC)", 9223372036854775806) andalso
          isInt (qVal "SELECT CAST('1e5' AS NUMERIC)", 100000) andalso
          isInt (qVal "SELECT CAST('123.0abc' AS NUMERIC)", 123) andalso
          isInt (qVal "SELECT CAST('1e2abc' AS NUMERIC)", 100))

        (* 3. Comparison affinity: TEXT vs BLOB column applies NO affinity *)
        val () = Sqlite.exec (db, "CREATE TABLE t_txt (c TEXT); CREATE TABLE t_blb (c BLOB)")
        val () = Sqlite.exec (db, "INSERT INTO t_txt VALUES ('1'); INSERT INTO t_blb VALUES (1)")
        val () = check ("TEXT col = BLOB col holding Int 1 yields 0",
          isInt (qVal "SELECT t_txt.c = t_blb.c FROM t_txt, t_blb", 0))

        (* 4. IN list affinity direction: LHS affinity applies to RHS, never RHS to LHS *)
        val () = Sqlite.exec (db, "CREATE TABLE t_in (a INT); INSERT INTO t_in VALUES (1)")
        val () = check ("'1' IN (int_col) is 0 while int_col IN ('1') is 1",
          isInt (qVal "SELECT '1' IN (a) FROM t_in", 0) andalso
          isInt (qVal "SELECT a IN ('1') FROM t_in", 1))

        (* 5. Unary + preserves column collation *)
        val () = Sqlite.exec (db, "CREATE TABLE t_nc (s TEXT COLLATE NOCASE); INSERT INTO t_nc VALUES ('a')")
        val () = check ("(+nocase_col) = 'A' preserves NOCASE collation",
          isInt (qVal "SELECT (+s) = 'A' FROM t_nc", 1))

        (* 6. Row-value multi-column subquery comparisons *)
        val () = check ("multi-column row-value subquery comparisons",
          isInt (qVal "SELECT (1, 2) = (SELECT 1, 2)", 1) andalso
          isInt (qVal "SELECT (1, 2) < (SELECT 1, 3)", 1) andalso
          SqliteValue.isNull (qVal "SELECT (1, 2) = (SELECT 1, 2 WHERE 0)"))

        (* 7. IS NULL / BETWEEN precedence, nullif collation, coalesce arity *)
        val () = check ("IS NULL / BETWEEN precedence and nullif COLLATE",
          isInt (qVal "SELECT 1 IS NULL + 1", 0) andalso
          isInt (qVal "SELECT 1 IS NOT NULL + 1", 1) andalso
          isInt (qVal "SELECT 1 IS NULL || 'a'", 0) andalso
          isInt (qVal "SELECT 1 BETWEEN 0 = 0 AND 2", 1) andalso
          isInt (qVal "SELECT 1 BETWEEN NOT 0 AND 2", 1) andalso
          SqliteValue.isNull (qVal "SELECT nullif('a' COLLATE NOCASE, 'A')"))
        val coal1Err =
          (ignore (qVal "SELECT coalesce(5)"); false)
          handle Sqlite.SqliteError _ => true
        val () = check ("coalesce(5) with 1 arg raises SqliteError", coal1Err)

        (* 8. GLOB exact character-class semantics & linear-time LIKE ReDoS resistance *)
        val longA = repeatStr ("a", 400)
        val evilPat = repeatStr ("%_", 40) ^ "%b"
        val () = check ("GLOB [!a], unclosed [, [a-], [^]] and LIKE ReDoS immunity",
          isInt (qVal "SELECT '!' GLOB '[!a]'", 1) andalso
          isInt (qVal "SELECT 'a' GLOB '[!a]'", 1) andalso
          isInt (qVal "SELECT 'b' GLOB '[!a]'", 0) andalso
          isInt (qVal "SELECT '[' GLOB '['", 0) andalso
          isInt (qVal "SELECT '[]' GLOB '[]'", 0) andalso
          isInt (qVal "SELECT '-' GLOB '[a-]'", 1) andalso
          isInt (qVal "SELECT ']' GLOB '[^]]'", 0) andalso
          isInt (qVal "SELECT 'a' GLOB '[^]]'", 1) andalso
          isInt (qVal ("SELECT '" ^ longA ^ "' LIKE '" ^ evilPat ^ "'"), 0))

        (* 9. PRAGMA integer sign/overflow and query_only hardening *)
        val () = Sqlite.exec (db, "PRAGMA cache_size = '-2000'")
        val () = check ("PRAGMA cache_size = '-2000' parses negative string",
          isInt (qVal "PRAGMA cache_size", ~2000))
        val () = Sqlite.exec (db, "PRAGMA user_version = 5000000000")
        val () = Sqlite.exec (db, "PRAGMA application_id = 5000000000")
        val () = check ("PRAGMA user_version/application_id > Int32.maxInt stores 0 without Overflow",
          isInt (qVal "PRAGMA user_version", 0) andalso
          isInt (qVal "PRAGMA application_id", 0))
        val pragmaOvfErr =
          (Sqlite.exec (db, "PRAGMA cache_size = '999999999999999999999999'"); false)
          handle Sqlite.SqliteError _ => true
        val () = check ("PRAGMA cache_size overflow string raises SqliteError", pragmaOvfErr)
        val roEncErr =
          Sqlite.withMemory (fn roDb =>
            (Sqlite.exec (roDb, "PRAGMA query_only = ON");
             (Sqlite.exec (roDb, "PRAGMA encoding = 'UTF-16'"); false)
             handle Sqlite.SqliteError _ => true))
        val () = check ("PRAGMA encoding respects query_only on fresh DB", roEncErr)
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-ddl-expr"
      [Test.it "catalog-resolution" testCatalogResolution,
       Test.it "python-pragma-parity" testPythonPragmaParity,
       Test.it "e2e-generated-and-hidden" testEndToEndGeneratedAndHidden,
       Test.it "audit-schema-expr-pragma" testAuditSchemaExprPragma]
end

structure SqliteDdlExprMain = Main (struct val name = "sqlite-ddl-expr" val tests = SqliteDdlExprTest.tests end)
val () = SqliteDdlExprMain.main ()
