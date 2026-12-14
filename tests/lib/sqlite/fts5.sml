(* libraries: test/unit sqlite *)
(* End-to-end FTS5 tests for lib/sqlite M13: unicode61/ascii/porter/trigram
   and custom tokenizers, boolean/phrase/prefix/column/initial/NEAR queries,
   BM25/rank, highlight/snippet, optimize/rebuild/integrity-check/delete-all,
   contentless & external-content tables, and bidirectional C SQLite 3.45.1
   FTS5 interop via Python 3 sqlite3. *)
structure SqliteFts5Test =
struct
  val check = Expect.that

  fun rowidsOf (db : Sqlite.db, sql : string) : Int64.int list =
    List.map (fn r => Sqlite.colInt64 (r, 0)) (Sqlite.query (db, sql, []))

  fun cleanupFiles (dbPath : string) : unit =
    (List.app (fn suf =>
       let val p = dbPath ^ suf
       in OS.FileSys.remove p handle OS.SysErr _ => ()
       end) ["", "-journal", "-wal", "-shm"])

  fun runPython (args : string list) : string * bool =
    let
      val {infd, outfd} = Posix.IO.pipe ()
      val outFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord outfd))
      val pid =
        case Posix.Process.fork () of
          NONE =>
            (Posix.IO.close infd;
             Posix.Process.execp ("python3", "python3" :: args @ [outFdStr])
             handle _ => Posix.Process.exit 0w127)
        | SOME p => p
      val () = Posix.IO.close outfd
      fun readAll acc =
        let val v = Posix.IO.readVec (infd, 4096)
        in
          if Word8Vector.length v = 0 then Byte.bytesToString (Word8Vector.concat (List.rev acc))
          else readAll (v :: acc)
        end
      val out = readAll []
      val () = Posix.IO.close infd
      val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])
    in
      (out, st = Posix.Process.W_EXITED)
    end

  fun testQueriesAndOperators () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE docs USING fts5(title, body)")
        val () = Sqlite.exec (db,
          "INSERT INTO docs(rowid, title, body) VALUES " ^
          "(1, 'Hello World', 'First document about hello world'), " ^
          "(2, 'Second', 'Another document with hello and testing'), " ^
          "(5, 'Third', 'Hello again hello'), " ^
          "(7, 'Alpha Beta', 'Quick brown fox jumps over lazy dog')")

        val () = check ("single term hello",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'hello' ORDER BY rowid") = [1, 2, 5])
        val () = check ("AND operator",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'hello AND testing' ORDER BY rowid") = [2])
        val () = check ("OR operator",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'second OR alpha' ORDER BY rowid") = [2, 7])
        val () = check ("NOT operator",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'hello NOT testing' ORDER BY rowid") = [1, 5])
        val () = check ("parenthesized boolean",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH '(second OR third) AND hello' ORDER BY rowid") = [2, 5])
        val () = check ("phrase query",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH '\"hello world\"' ORDER BY rowid") = [1])
        val () = check ("prefix query",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'doc*' ORDER BY rowid") = [1, 2])
        val () = check ("initial anchor ^",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH '^hello' ORDER BY rowid") = [1, 5])
        val () = check ("column filter title:",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'title : second' ORDER BY rowid") = [2])
        val () = check ("multi-column filter {title body}:",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH '{title body} : brown' ORDER BY rowid") = [7])
        val () = check ("NEAR query within 2",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'NEAR(\"first\" \"hello\", 2)' ORDER BY rowid") = [1])
        val () = check ("NEAR query too far",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'NEAR(\"first\" \"world\", 1)' ORDER BY rowid") = [])

        (* Update and delete *)
        val () = Sqlite.exec (db, "UPDATE docs SET body = 'Updated testing doc' WHERE rowid = 2")
        val () = Sqlite.exec (db, "DELETE FROM docs WHERE rowid = 5")
        val () = check ("after update/delete",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'hello' ORDER BY rowid") = [1])
        val () = check ("updated token searchable",
          rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'updated' ORDER BY rowid") = [2])
      in
        ()
      end)

  fun testBm25HighlightAndSnippet () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE docs USING fts5(title, body)")
        val () = Sqlite.exec (db,
          "INSERT INTO docs(rowid, title, body) VALUES " ^
          "(1, 'Hello World', 'First document about hello world'), " ^
          "(2, 'Second', 'Another document with hello and testing'), " ^
          "(5, 'Third', 'Hello again hello')")

        val rows = Sqlite.query (db,
          "SELECT rowid, rank, bm25(docs), highlight(docs, 0, '[', ']'), snippet(docs, 1, '<', '>', '...', 3) " ^
          "FROM docs WHERE docs MATCH 'hello' ORDER BY rank", [])
        val () = check ("3 rows returned in rank order", List.length rows = 3)
        val () = check ("best bm25 row is 5",
          case rows of
            (r0 :: _) =>
              Sqlite.colInt64 (r0, 0) = (5 : Int64.int)
              andalso Real.< (Sqlite.colReal (r0, 1), 0.0)
              andalso Real.< (Real.abs (Sqlite.colReal (r0, 1) - Sqlite.colReal (r0, 2)), 1e~12)
          | _ => false)
        val () = check ("highlight on doc 1 title",
          case List.find (fn r => Sqlite.colInt64 (r, 0) = (1 : Int64.int)) rows of
            SOME r1 => Sqlite.colText (r1, 3) = "[Hello] World"
                       andalso String.isSubstring "<hello>" (Sqlite.colText (r1, 4))
          | NONE => false)
      in
        ()
      end)

  fun testTokenizersAndCustomTokenizer () =
    Sqlite.withMemory (fn db =>
      let
        val cafe = "Caf\195\169"
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tu1 USING fts5(x, tokenize='unicode61 remove_diacritics 1')")
        val () = Sqlite.execParams (db, "INSERT INTO tu1(rowid, x) VALUES (1, ?)", [SqliteValue.Text cafe])
        val () = check ("unicode61 rd=1 folds accents",
          rowidsOf (db, "SELECT rowid FROM tu1 WHERE tu1 MATCH 'cafe'") = [1])

        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tu0 USING fts5(x, tokenize='unicode61 remove_diacritics 0')")
        val () = Sqlite.execParams (db, "INSERT INTO tu0(rowid, x) VALUES (1, ?)", [SqliteValue.Text cafe])
        val () = check ("unicode61 rd=0 preserves accents",
          rowidsOf (db, "SELECT rowid FROM tu0 WHERE tu0 MATCH 'cafe'") = [])

        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tp USING fts5(x, tokenize='porter unicode61')")
        val () = Sqlite.exec (db, "INSERT INTO tp(rowid, x) VALUES (1, 'running databases')")
        val () = check ("porter stemmer matches stemmed form",
          rowidsOf (db, "SELECT rowid FROM tp WHERE tp MATCH 'run'") = [1]
          andalso rowidsOf (db, "SELECT rowid FROM tp WHERE tp MATCH 'database'") = [1])

        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tt USING fts5(x, tokenize='trigram')")
        val () = Sqlite.exec (db, "INSERT INTO tt(rowid, x) VALUES (1, 'HelloWorld'), (2, 'RuneLang')")
        val () = check ("trigram LIKE acceleration",
          rowidsOf (db, "SELECT rowid FROM tt WHERE x LIKE '%lowo%'") = [1])
        val () = check ("trigram GLOB acceleration",
          rowidsOf (db, "SELECT rowid FROM tt WHERE x GLOB '*Lang'") = [2])

        (* Custom tokenizer registered via Sqlite.registerFts5Tokenizer *)
        val revTok : SqliteFts5.tokenizer =
          {name = "revtok",
           tokenize = fn s =>
             let val base = #tokenize (SqliteFts5.asciiTokenizer {tokenChars = "", separators = ""}) s
             in
               List.map (fn t =>
                 let val cs = String.explode (#text t)
                 in
                   {text = String.implode (List.rev cs),
                    startByte = #startByte t,
                    endByte = #endByte t,
                    colocated = #colocated t}
                 end) base
             end}
        val () = Sqlite.registerFts5Tokenizer (db, revTok)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tc USING fts5(x, tokenize='revtok')")
        val () = Sqlite.exec (db, "INSERT INTO tc(rowid, x) VALUES (1, 'apple banana')")
        val () = check ("custom tokenizer indexed",
          rowidsOf (db, "SELECT rowid FROM tc WHERE tc MATCH 'apple'") = [1])
      in
        ()
      end)

  fun testCommandsAndContentModes () =
    Sqlite.withMemory (fn db =>
      let
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE d USING fts5(a, b)")
        val () = Sqlite.exec (db, "INSERT INTO d(rowid, a, b) VALUES (1, 'one', 'two')")
        val () = Sqlite.exec (db, "INSERT INTO d(rowid, a, b) VALUES (2, 'three', 'four')")
        val () = Sqlite.exec (db, "DELETE FROM d WHERE rowid = 1")
        val () = Sqlite.exec (db, "INSERT INTO d(d) VALUES ('optimize')")
        val () = Sqlite.exec (db, "INSERT INTO d(d) VALUES ('integrity-check')")
        val () = Sqlite.exec (db, "INSERT INTO d(d) VALUES ('rebuild')")
        val () = Sqlite.exec (db, "INSERT INTO d(d) VALUES ('integrity-check')")
        val () = check ("rebuild kept row 2", rowidsOf (db, "SELECT rowid FROM d WHERE d MATCH 'three'") = [2])

        val () = Sqlite.exec (db, "INSERT INTO d(d) VALUES ('delete-all')")
        val () = check ("delete-all emptied table", rowidsOf (db, "SELECT rowid FROM d WHERE d MATCH 'three'") = [])

        (* Contentless table *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE cl USING fts5(txt, content='')")
        val () = Sqlite.exec (db, "INSERT INTO cl(rowid, txt) VALUES (10, 'secret text')")
        val () = check ("contentless match finds rowid 10",
          rowidsOf (db, "SELECT rowid FROM cl WHERE cl MATCH 'secret'") = [10])
        val () = check ("contentless column reads NULL",
          case Sqlite.queryOne (db, "SELECT txt FROM cl WHERE cl MATCH 'secret'", []) of
            SOME r => SqliteValue.isNull (Sqlite.colValue (r, 0))
          | NONE => false)

        (* External content table *)
        val () = Sqlite.exec (db, "CREATE TABLE ext(eid INTEGER PRIMARY KEY, title TEXT, body TEXT)")
        val () = Sqlite.exec (db, "INSERT INTO ext VALUES (101, 'Ext Title', 'External body text')")
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE fext USING fts5(title, body, content='ext', content_rowid='eid')")
        val () = Sqlite.exec (db, "INSERT INTO fext(fext) VALUES ('rebuild')")
        val () = check ("external content rebuild indexed ext",
          rowidsOf (db, "SELECT rowid FROM fext WHERE fext MATCH 'external'") = [101])
      in
        ()
      end)

  fun testBidirectionalPythonInterop () =
    let
      val base = OS.FileSys.tmpName ()
      val () = OS.FileSys.remove base handle OS.SysErr _ => ()
      val db1 = base ^ "_fts5_r2p.db"
      val db2 = base ^ "_fts5_p2r.db"
      val () = cleanupFiles db1
      val () = cleanupFiles db2

      (* 1. Rune creates FTS5 DB -> Python 3 sqlite3 verifies *)
      val () = Sqlite.withDb db1 (fn db =>
        (Sqlite.exec (db, "CREATE VIRTUAL TABLE docs USING fts5(title, body, prefix='2')");
         Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
           (Sqlite.exec (db, "INSERT INTO docs(rowid, title, body) VALUES (1, 'Hello World', 'First document about hello world')");
            Sqlite.exec (db, "INSERT INTO docs(rowid, title, body) VALUES (2, 'Second', 'Another document with hello and testing')");
            Sqlite.exec (db, "INSERT INTO docs(rowid, title, body) VALUES (5, 'Third', 'Hello again hello')")));
         Sqlite.exec (db, "DELETE FROM docs WHERE rowid = 2");
         Sqlite.exec (db, "INSERT INTO docs(docs) VALUES ('optimize')")))

      val pyCheck = String.concatWith "\n"
        ["import os, sys, sqlite3",
         "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
         "con = sqlite3.connect(db_path)",
         "ic = con.execute('PRAGMA integrity_check').fetchone()[0]",
         "con.execute(\"INSERT INTO docs(docs) VALUES('integrity-check')\")",
         "rows = [r[0] for r in con.execute(\"SELECT rowid FROM docs WHERE docs MATCH 'hello' ORDER BY rank\").fetchall()]",
         "pfx = [r[0] for r in con.execute(\"SELECT rowid FROM docs WHERE docs MATCH 'he*' ORDER BY rowid\").fetchall()]",
         "con.close()",
         "os.write(out_fd, f'{ic}:{rows}:{pfx}'.encode())"]
      val (out1, ok1) = runPython ["-c", pyCheck, db1]
      val () = check ("python verified Rune FTS5 db", ok1 andalso out1 = "ok:[5, 1]:[1, 5]")

      (* 2. Python 3 sqlite3 creates FTS5 DB -> Rune verifies *)
      val pyCreate = String.concatWith "\n"
        ["import os, sys, sqlite3",
         "db_path, out_fd = sys.argv[1], int(sys.argv[2])",
         "con = sqlite3.connect(db_path)",
         "con.execute('CREATE VIRTUAL TABLE docs USING fts5(title, body)')",
         "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (10, 'Alpha', 'distributed database engine')\")",
         "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (20, 'Beta', 'database consensus protocol')\")",
         "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (30, 'Gamma', 'unrelated notes')\")",
         "con.commit()",
         "con.execute(\"DELETE FROM docs WHERE rowid = 30\")",
         "con.commit()",
         "con.close()",
         "os.write(out_fd, b'CREATED')"]
      val (out2, ok2) = runPython ["-c", pyCreate, db2]
      val () = check ("python created FTS5 db", ok2 andalso out2 = "CREATED")

      val () = Sqlite.withDb db2 (fn db =>
        (Sqlite.exec (db, "INSERT INTO docs(docs) VALUES ('integrity-check')");
         check ("Rune queried Python FTS5 db",
           rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH 'database' ORDER BY rowid") = [10, 20]);
         check ("Rune phrase query on Python FTS5 db",
           rowidsOf (db, "SELECT rowid FROM docs WHERE docs MATCH '\"database engine\"'") = [10])))

      val () = cleanupFiles db1
      val () = cleanupFiles db2
    in
      ()
    end

  fun expectQueryErr (label : string, db : Sqlite.db, sql : string) : unit =
    let
      val failed =
        (ignore (Sqlite.query (db, sql, [])); false)
        handle Sqlite.SqliteError _ => true
             | Fail _ => true
    in
      check (label, failed)
    end

  fun testDetailModesContentlessDeleteAndRankConfig () =
    Sqlite.withMemory (fn db =>
      let
        (* 1. contentless_delete=1 *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE fcd USING fts5(a, b, content='', contentless_delete=1)")
        val () = Sqlite.exec (db, "INSERT INTO fcd(rowid, a, b) VALUES (1, 'alpha beta', 'gamma'), (2, 'alpha delta', 'epsilon')")
        val () = check ("fcd initial match alpha",
          rowidsOf (db, "SELECT rowid FROM fcd WHERE fcd MATCH 'alpha' ORDER BY rowid") = [1, 2])
        val () = Sqlite.exec (db, "DELETE FROM fcd WHERE rowid = 1")
        val () = check ("fcd after DELETE rowid=1 only row 2 matches alpha",
          rowidsOf (db, "SELECT rowid FROM fcd WHERE fcd MATCH 'alpha' ORDER BY rowid") = [2])
        val () = check ("fcd after DELETE rowid=1 beta gone",
          rowidsOf (db, "SELECT rowid FROM fcd WHERE fcd MATCH 'beta'") = [])
        val () = Sqlite.exec (db, "INSERT INTO fcd(fcd) VALUES ('optimize')")
        val () = check ("fcd after optimize row 2 still matches",
          rowidsOf (db, "SELECT rowid FROM fcd WHERE fcd MATCH 'alpha'") = [2])

        (* 2. detail=none *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tn USING fts5(a, b, detail=none)")
        val () = Sqlite.exec (db, "INSERT INTO tn(rowid, a, b) VALUES (1, 'hello world', 'foo bar'), (2, 'bye world', 'baz')")
        val () = check ("detail=none term query matches",
          rowidsOf (db, "SELECT rowid FROM tn WHERE tn MATCH 'world' ORDER BY rowid") = [1, 2])
        val () = check ("detail=none boolean AND matches",
          rowidsOf (db, "SELECT rowid FROM tn WHERE tn MATCH 'hello AND foo'") = [1])
        val () = Sqlite.exec (db, "DELETE FROM tn WHERE rowid = 2")
        val () = check ("detail=none after DELETE",
          rowidsOf (db, "SELECT rowid FROM tn WHERE tn MATCH 'world'") = [1])
        val () = expectQueryErr ("detail=none rejects phrase query", db,
          "SELECT rowid FROM tn WHERE tn MATCH '\"hello world\"'")
        val () = expectQueryErr ("detail=none rejects NEAR query", db,
          "SELECT rowid FROM tn WHERE tn MATCH 'NEAR(hello foo, 2)'")
        val () = expectQueryErr ("detail=none rejects column filter", db,
          "SELECT rowid FROM tn WHERE tn MATCH 'a:hello'")

        (* 3. detail=column *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE tc USING fts5(a, b, detail=column)")
        val () = Sqlite.exec (db, "INSERT INTO tc(rowid, a, b) VALUES (1, 'hello world', 'foo bar')")
        val () = check ("detail=column allows column filter",
          rowidsOf (db, "SELECT rowid FROM tc WHERE tc MATCH 'a:hello'") = [1])
        val () = check ("detail=column allows single-word quoted",
          rowidsOf (db, "SELECT rowid FROM tc WHERE tc MATCH '\"hello\"'") = [1])
        val () = expectQueryErr ("detail=column rejects phrase query", db,
          "SELECT rowid FROM tc WHERE tc MATCH '\"hello world\"'")
        val () = expectQueryErr ("detail=column rejects NEAR query", db,
          "SELECT rowid FROM tc WHERE tc MATCH 'NEAR(hello world, 2)'")
        val () = expectQueryErr ("detail=column rejects ^initial query", db,
          "SELECT rowid FROM tc WHERE tc MATCH '^hello'")

        (* 4. rank config bm25 weights *)
        val () = Sqlite.exec (db, "CREATE VIRTUAL TABLE rw USING fts5(title, body)")
        val () = Sqlite.exec (db, "INSERT INTO rw(rowid, title, body) VALUES (1, 'hello world', 'first'), (2, 'other', 'hello hello')")
        val () = Sqlite.exec (db, "INSERT INTO rw(rw, rank) VALUES ('rank', 'bm25(10.0, 1.0)')")
        val () = check ("rank config bm25(10.0, 1.0) puts title hit (1) first",
          rowidsOf (db, "SELECT rowid FROM rw WHERE rw MATCH 'hello' ORDER BY rank") = [1, 2])
      in
        ()
      end)

  val tests =
    Test.describe "sqlite-fts5"
      [Test.it "queries-and-operators" testQueriesAndOperators,
       Test.it "bm25-highlight-and-snippet" testBm25HighlightAndSnippet,
       Test.it "tokenizers-and-custom" testTokenizersAndCustomTokenizer,
       Test.it "commands-and-content-modes" testCommandsAndContentModes,
       Test.it "bidirectional-python-sqlite3-interop" testBidirectionalPythonInterop,
       Test.it "detail-modes-contentless-delete-and-rank-config" testDetailModesContentlessDeleteAndRankConfig]
end

structure SqliteFts5Main = Main (struct val name = "sqlite-fts5" val tests = SqliteFts5Test.tests end)
val () = SqliteFts5Main.main ()
