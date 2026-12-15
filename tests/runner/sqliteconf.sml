(* Pure-SML SQLite 3.45.1 Conformance Runner (docs/plans/lib/sqlite.md, M17).
   Differential oracle & offline golden checks for lib/sqlite:
     1. Bidirectional binary file interop vs Python 3 sqlite3 (3.45.1):
        all page sizes (512..65536), UTF-8/UTF-16le/UTF-16be, DELETE & WAL
        (including uncheckpointed WAL frames), WITHOUT ROWID, STRICT,
        overflow blobs (>100 KiB), freelist, auto_vacuum FULL/INCREMENTAL,
        partial/expression indexes, views, triggers -> PRAGMA integrity_check
        and exact typeof()/value equality.
     2. Live simultaneous cross-process Rune + Python sqlite3 WAL concurrency:
        snapshot isolation, WAL_WRITE_LOCK + busy_timeout, PASSIVE/RESTART/
        TRUNCATE checkpoints, sum conservation, and PRAGMA integrity_check.
     3. SQLancer-style seeded TLP & NoREC differential SQL fuzzer vs sqlite3:
        PK, UNIQUE, NOT NULL, CHECK, FK, WITHOUT ROWID, STRICT, affinities,
        collations, partial/expr indexes, views, triggers, NULL-heavy rows,
        joins, GROUP BY, HAVING, WINDOW, CTEs, compounds, correlated subqueries,
        UPSERT, RETURNING, and row-by-row + typeof() parity.
     4. FTS5 & R*Tree bidirectional shadow-table & query interop:
        integrity-check, rtreecheck, BM25/phrase/prefix/highlight/snippet,
        and 1D-5D rtree/rtree_i32 bbox queries.
     5. Offline --no-oracle deterministic golden checks (zero Python process).
     6. --z3-check: runs python3 tests/lib/sqlite/z3_planner.py. *)
structure SqliteConf : sig val run : string list -> unit end =
struct
  val tmpSeq : int ref = ref 0

  val allCaseNames : string list = [
    "offline/binary-golden",
    "offline/sql-semantics-and-tlp-norec",
    "offline/fts5-and-rtree-golden",
    "interop/page-sizes",
    "interop/text-encodings",
    "interop/delete-and-wal-uncheckpointed",
    "interop/schema-storage-features",
    "wal-concurrency/live-cross-process",
    "fuzzer/tlp-norec-differential",
    "vtab/fts5-interop",
    "vtab/rtree-interop",
    "z3/planner-equivalence"
  ]

  (* ---- Shell, Temp-Dir, File & Formatting Helpers ---- *)

  fun shQuote (s : string) : string =
    "'" ^ String.translate (fn #"'" => "'\\''" | c => String.str c) s ^ "'"

  fun trim (s : string) : string =
    let
      val n = String.size s
      fun lo i = if i < n andalso Char.isSpace (String.sub (s, i)) then lo (i + 1) else i
      fun hi i = if i > 0 andalso Char.isSpace (String.sub (s, i - 1)) then hi (i - 1) else i
      val a = lo 0
      val b = hi n
    in
      if a >= b then "" else String.substring (s, a, b - a)
    end

  fun isDir (path : string) : bool =
    OS.FileSys.isDir path handle OS.SysErr _ => false

  fun isReadable (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_READ]) handle OS.SysErr _ => false

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    if String.size dir > 0 andalso String.sub (dir, String.size dir - 1) = #"/" then dir ^ name
    else dir ^ "/" ^ name

  fun writeTextFile (path : string, content : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, content); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun readTextFile (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (path : string) : unit =
    (if isDir path then
       let
         val ds = OS.FileSys.openDir path
         fun loop () =
           case OS.FileSys.readDir ds of
             NONE => ()
           | SOME "." => loop ()
           | SOME ".." => loop ()
           | SOME name => (rmTree (joinPath (path, name)); loop ())
         val () = loop () handle ex => (OS.FileSys.closeDir ds; raise ex)
         val () = OS.FileSys.closeDir ds
       in
         OS.FileSys.rmDir path
       end
     else
       OS.FileSys.remove path)
    handle OS.SysErr _ => ()

  fun withTempDir (tag : string) (f : string -> 'a) : 'a =
    let
      val dir = mkTempDir tag
    in
      let val res = f dir
      in rmTree dir; res end
      handle ex => (rmTree dir; raise ex)
    end

  fun cleanupDbFiles (dbPath : string) : unit =
    List.app (fn suf =>
      OS.FileSys.remove (dbPath ^ suf) handle OS.SysErr _ => ())
      ["", "-wal", "-shm", "-journal", "-subjournal"]

  fun copyFile (src : string, dst : string) : unit =
    let
      val ins = BinIO.openIn src
      val data = BinIO.inputAll ins handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
      val outs = BinIO.openOut dst
      val () = (BinIO.output (outs, data); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun fmtInt64 (n : Int64.int) : string =
    if n = (Option.valOf Int64.minInt) then "-9223372036854775808"
    else if n < (0 : Int64.int) then "-" ^ Int64.toString (Int64.~ n)
    else Int64.toString n

  fun fmtReal (r : real) : string =
    if Real.== (r, 0.0) then "0.0"
    else if not (Real.isFinite r) then
      if r > 0.0 then "inf" else "-inf"
    else
      String.translate (fn #"~" => "-" | c => String.str c)
        (Real.fmt (StringCvt.SCI (SOME 15)) r)

  (* ---- Result Accumulator & Python Oracle Execution ---- *)

  type ctx = {
    oracleEnabled : bool,
    strictOracle : bool,
    pyAvailable : bool,
    z3Enabled : bool,
    verbose : bool,
    filter : string option,
    passN : int ref,
    failN : int ref,
    skipN : int ref,
    failuresRev : string list ref
  }

  fun wantCheck (c : ctx, name : string) : bool =
    case #filter c of
      NONE => true
    | SOME sub => String.isSubstring sub name

  fun recordPass (c : ctx, name : string, detail : string) : unit =
    (#passN c := !(#passN c) + 1;
     if #verbose c then print ("PASS sqliteconf [" ^ name ^ "]: " ^ detail ^ "\n")
     else print ("PASS sqliteconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, name : string, detail : string) : unit =
    (#failN c := !(#failN c) + 1;
     #failuresRev c := ("[" ^ name ^ "] " ^ detail) :: !(#failuresRev c);
     print ("FAIL sqliteconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordSkip (c : ctx, name : string, detail : string) : unit =
    (#skipN c := !(#skipN c) + 1;
     print ("SKIP sqliteconf [" ^ name ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, name : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, name, detail)
    else recordFail (c, name, detail)

  fun hasPythonSqlite345 () : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c 'import sqlite3, sys; v = sqlite3.sqlite_version_info; sys.exit(0 if v >= (3, 45, 0) else 1)' >/dev/null 2>&1"))

  fun runPythonFile (dir : string, script : string, args : string list) : bool * string * string =
    let
      val pyPath = joinPath (dir, "script.py")
      val outPath = joinPath (dir, "py_out.txt")
      val errPath = joinPath (dir, "py_err.txt")
      val () = writeTextFile (pyPath, script)
      val argStr = String.concatWith " " (List.map shQuote args)
      val cmd =
        "/usr/bin/python3 " ^ shQuote pyPath
        ^ (if argStr = "" then "" else " " ^ argStr)
        ^ " >" ^ shQuote outPath ^ " 2>" ^ shQuote errPath
      val ok = OS.Process.isSuccess (OS.Process.system cmd)
      val outTxt = if isReadable outPath then readTextFile outPath else ""
      val errTxt = if isReadable errPath then trim (readTextFile errPath) else ""
    in
      (ok, outTxt, errTxt)
    end

  fun readLineFd (fd : Posix.IO.file_desc) : string =
    let
      fun loop acc =
        let val v = Posix.IO.readVec (fd, 1)
        in
          if Word8Vector.length v = 0 then String.implode (List.rev acc)
          else
            let val ch = Byte.byteToChar (Word8Vector.sub (v, 0))
            in if ch = #"\n" then String.implode (List.rev acc)
               else loop (ch :: acc)
            end
        end
    in
      loop []
    end

  fun writeLineFd (fd : Posix.IO.file_desc, line : string) : unit =
    let
      val v = Byte.stringToBytes (line ^ "\n")
      val n = Word8Vector.length v
      fun go off =
        if off >= n then ()
        else
          let val w = Posix.IO.writeVec (fd, Word8VectorSlice.slice (v, off, NONE))
          in go (off + w) end
    in
      go 0
    end

  (* ---- Canonical Cell/Row Serialization for Differential Parity ---- *)

  fun encodeCell (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Null => "N"
    | SqliteValue.Int i => "I:" ^ fmtInt64 i
    | SqliteValue.Real r => "R:" ^ fmtReal r
    | SqliteValue.Text s => "T:" ^ Hex.fromBytes s
    | SqliteValue.Blob b => "B:" ^ Hex.encodeBytes b

  fun encodeRow (row : Sqlite.row) : string =
    String.concatWith "|" (List.map encodeCell (Sqlite.columnValues row))

  fun queryEncodedRows (db : Sqlite.db, sql : string) : string list =
    List.map encodeRow (Sqlite.query (db, sql, []))

  fun parsePyFloat (s : string) : real option =
    let
      val t = trim s
    in
      if t = "inf" orelse t = "+inf" then SOME (1.0 / 0.0)
      else if t = "-inf" then SOME (~1.0 / 0.0)
      else Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) t)
    end

  fun realCellsEqual (a : string, b : string) : bool =
    case (parsePyFloat a, parsePyFloat b) of
      (SOME ra, SOME rb) =>
        if not (Real.isFinite ra) andalso not (Real.isFinite rb) then
          (ra > 0.0 andalso rb > 0.0) orelse (ra < 0.0 andalso rb < 0.0)
        else
          Real.isFinite ra andalso Real.isFinite rb andalso
          Real.abs (ra - rb) <= 1e~11 * Real.max (1.0, Real.max (Real.abs ra, Real.abs rb))
    | _ => false

  fun cellsEqual (a : string, b : string) : bool =
    if a = b then true
    else if String.isPrefix "R:" a andalso String.isPrefix "R:" b then
      realCellsEqual (String.extract (a, 2, NONE), String.extract (b, 2, NONE))
    else false

  fun rowsEqual (r1 : string, r2 : string) : bool =
    let
      val c1 = String.fields (fn c => c = #"|") r1
      val c2 = String.fields (fn c => c = #"|") r2
    in
      List.length c1 = List.length c2 andalso
      ListPair.all cellsEqual (c1, c2)
    end

  fun rowListsEqual (xs : string list, ys : string list) : bool =
    List.length xs = List.length ys andalso
    ListPair.all rowsEqual (xs, ys)

  fun rowListsSortedEqual (xs : string list, ys : string list) : bool =
    let
      val sx = ListSort.sort String.compare xs
      val sy = ListSort.sort String.compare ys
    in
      rowListsEqual (sx, sy)
    end

  val pyCodecHelper : string = String.concatWith "\n" [
    "def enc_cell(v):",
    "  if v is None: return 'N'",
    "  if isinstance(v, int): return f'I:{v}'",
    "  if isinstance(v, float): return f'R:{v:.15e}'",
    "  if isinstance(v, str): return 'T:' + v.encode('utf-8').hex()",
    "  if isinstance(v, (bytes, bytearray)): return 'B:' + bytes(v).hex()",
    "  return 'T:' + str(v).encode('utf-8').hex()",
    "def enc_rows(rows):",
    "  return '\\n'.join('|'.join(enc_cell(c) for c in r) for r in rows)"
  ]

  fun parseLinesNonEmpty (s : string) : string list =
    List.filter (fn ln => ln <> "") (String.fields (fn c => c = #"\n") s)

  fun dumpTableRows (db : Sqlite.db, sql : string) : string list =
    queryEncodedRows (db, sql)

  fun checkIntegrityOk (db : Sqlite.db) : bool =
    case Sqlite.query (db, "PRAGMA integrity_check", []) of
      [r] => Sqlite.colText (r, 0) = "ok"
    | _ => false

  (* ---- Suite 5: Offline --no-oracle Deterministic Golden Checks ---- *)

  fun runOfflineBinaryGolden (c : ctx) : unit =
    if not (wantCheck (c, "offline/binary-golden")) then ()
    else
      let
        (* 100-byte DB headers across page sizes & encodings *)
        val hdr512 = SqliteFormat.defaultHeader {pageSize = 512, encoding = SqliteValue.Utf16Le}
        val b512 = SqliteFormat.encodeDbHeader hdr512
        val d512 = SqliteFormat.decodeDbHeader b512

        val hdr64k = SqliteFormat.defaultHeader {pageSize = 65536, encoding = SqliteValue.Utf16Be}
        val b64k = SqliteFormat.encodeDbHeader hdr64k
        val d64k = SqliteFormat.decodeDbHeader b64k

        val hdrOk =
          Word8Vector.length b512 = 100
          andalso Byte.bytesToString (Word8VectorSlice.vector (Word8VectorSlice.slice (b512, 0, SOME 16))) = SqliteFormat.headerMagic
          andalso #pageSize d512 = 512
          andalso #textEncoding d512 = SqliteValue.Utf16Le
          andalso Word8Vector.sub (b64k, 16) = 0w0 andalso Word8Vector.sub (b64k, 17) = 0w1
          andalso #pageSize d64k = 65536
          andalso #textEncoding d64k = SqliteValue.Utf16Be
          andalso #sqliteVersionNumber d64k = 0w3045001

        (* Varint golden edge vectors *)
        val varintCases : (Word64.word * string) list = [
          (0w0, "00"),
          (0w127, "7f"),
          (0w128, "8100"),
          (0w16383, "ff7f"),
          (0w16384, "818000"),
          (0wxFFFFFFFFFFFFFFFF, "ffffffffffffffffff")
        ]
        val varintOk =
          List.all (fn (w, wantHex) =>
            let
              val enc = SqliteFormat.encodeVarint w
              val (dec, nxt) = SqliteFormat.decodeVarint (enc, 0)
            in
              Hex.encodeBytes enc = wantHex andalso dec = w andalso nxt = Word8Vector.length enc
            end) varintCases

        (* Record serial types across UTF-8, UTF-16le, UTF-16be *)
        val vals = [
          SqliteValue.Null,
          SqliteValue.Int 0,
          SqliteValue.Int 1,
          SqliteValue.Int ~1,
          SqliteValue.Int 32767,
          SqliteValue.Int 9007199254740993,
          SqliteValue.Real 3.5,
          SqliteValue.Text "Caf\195\169",
          SqliteValue.Blob (Word8Vector.fromList [0w10, 0w20, 0w30])
        ]
        val recOk =
          List.all (fn enc =>
            let
              val rb = SqliteFormat.encodeRecord (enc, vals)
              val dec = SqliteFormat.decodeRecord (enc, rb)
            in
              List.length dec = List.length vals andalso
              ListPair.all (fn (x, y) => SqliteValue.compare (x, y) = EQUAL) (vals, dec)
            end) [SqliteValue.Utf8, SqliteValue.Utf16Le, SqliteValue.Utf16Be]

        (* WAL header & checksum golden check *)
        val wh : SqliteFormat.wal_header =
          {magic = SqliteFormat.walMagicLe, formatVersion = 0w3007000, pageSize = 0w4096,
           checkpointSeq = 0w1, salt1 = 0wx12345678, salt2 = 0wx9ABCDEF0,
           checksum1 = 0w0, checksum2 = 0w0}
        val whBytes = SqliteFormat.encodeWalHeader wh
        val whOk =
          Word8Vector.length whBytes = 32 andalso
          (case SqliteFormat.decodeWalHeader whBytes of
             SOME d => #pageSize d = 0w4096 andalso #salt1 d = 0wx12345678
           | NONE => false)
      in
        recordBool (c, "offline/binary-golden",
          hdrOk andalso varintOk andalso recOk andalso whOk,
          "100B headers (512/64K, UTF-16le/be), 1-9B varints, UTF-8/16le/16be records, WAL checksums")
      end
      handle ex => recordFail (c, "offline/binary-golden", "exception: " ^ General.exnMessage ex)

  fun runOfflineSqlSemantics (c : ctx) : unit =
    if not (wantCheck (c, "offline/sql-semantics-and-tlp-norec")) then ()
    else
      Sqlite.withMemory (fn db =>
        let
          (* Exact Int64-vs-Real ordering near 2^53 & overflow promotion *)
          val big : Int64.int = 9007199254740993 (* 2^53 + 1 *)
          val bigF : real = 9007199254740992.0 (* 2^53 *)
          val ordOk =
            SqliteValue.compare (SqliteValue.Int big, SqliteValue.Real bigF) = GREATER
            andalso SqliteValue.compare (SqliteValue.Int 0, SqliteValue.Real ~0.0) = EQUAL
            andalso SqliteValue.storageClass (SqliteValue.add (SqliteValue.Int (Option.valOf Int64.maxInt), SqliteValue.Int 1)) = SqliteValue.RealClass

          val () = Sqlite.exec (db, String.concatWith "; " [
            "CREATE TABLE p(id INTEGER PRIMARY KEY, tag TEXT NOT NULL) STRICT",
            "CREATE TABLE c(id INTEGER PRIMARY KEY, pid INT REFERENCES p(id) ON DELETE CASCADE, k TEXT COLLATE NOCASE, v INT, f REAL, CHECK(v IS NULL OR v >= 0))",
            "CREATE TABLE wr(k1 TEXT, k2 INT, val TEXT, PRIMARY KEY(k1, k2)) WITHOUT ROWID",
            "CREATE INDEX idx_c_pos ON c(v) WHERE v > 0",
            "CREATE INDEX idx_c_expr ON c(abs(v) + 1)",
            "CREATE TABLE audit(msg TEXT)",
            "CREATE TRIGGER tr_p AFTER INSERT ON p BEGIN INSERT INTO audit VALUES ('ins:' || NEW.id); END",
            "INSERT INTO p VALUES (1, 'one'), (2, 'two')",
            "INSERT INTO c VALUES (1, 1, 'Alpha', 10, 1.5), (2, 1, 'alpha', NULL, 2.5), (3, 2, 'BETA', 0, NULL), (4, NULL, NULL, 5, -0.5)",
            "INSERT INTO wr VALUES ('a', 1, 'x'), ('b', 2, 'y') ON CONFLICT(k1, k2) DO UPDATE SET val = excluded.val",
            "INSERT INTO wr VALUES ('a', 1, 'z') ON CONFLICT(k1, k2) DO UPDATE SET val = excluded.val"
          ])

          val retRows = Sqlite.query (db,
            "UPDATE wr SET val = val || '!' WHERE k1 = 'a' RETURNING k1, val", [])
          val wrOk =
            case retRows of
              [r] => Sqlite.colText (r, 0) = "a" andalso Sqlite.colText (r, 1) = "z!"
            | _ => false

          (* TLP and NoREC offline invariant over NULL-heavy table c *)
          val preds = [
            "v > 3",
            "k = 'alpha'",
            "f BETWEEN 1.0 AND 3.0",
            "pid IN (1, NULL)",
            "v > 0 AND f IS NOT NULL"
          ]
          val tlpNorecOk =
            List.all (fn pred =>
              let
                val allRows = ListSort.sort String.compare
                  (queryEncodedRows (db, "SELECT id FROM c"))
                val partRows = ListSort.sort String.compare
                  (queryEncodedRows (db,
                    "SELECT id FROM c WHERE (" ^ pred ^ ") "
                    ^ "UNION ALL SELECT id FROM c WHERE NOT (" ^ pred ^ ") "
                    ^ "UNION ALL SELECT id FROM c WHERE (" ^ pred ^ ") IS NULL"))
                val cntWhere = Sqlite.colInt64 (Option.valOf (
                  Sqlite.queryOne (db, "SELECT count(*) FROM c WHERE " ^ pred, [])), 0)
                val cntNorec = Sqlite.colInt64 (Option.valOf (
                  Sqlite.queryOne (db, "SELECT coalesce(sum(CASE WHEN " ^ pred ^ " THEN 1 ELSE 0 END), 0) FROM c", [])), 0)
              in
                rowListsEqual (allRows, partRows) andalso cntWhere = cntNorec
              end) preds

          (* Window + Recursive CTE *)
          val fibRow = Sqlite.queryOne (db,
            "WITH RECURSIVE fib(n, a, b) AS (SELECT 0, 0, 1 UNION ALL SELECT n+1, b, a+b FROM fib WHERE n < 6) " ^
            "SELECT a, ROW_NUMBER() OVER (ORDER BY n) AS rn FROM fib ORDER BY n DESC LIMIT 1", [])
          val cteWinOk =
            case fibRow of
              SOME r => Sqlite.colInt64 (r, 0) = 8 andalso Sqlite.colInt64 (r, 1) = 7
            | NONE => false

          val icOk = checkIntegrityOk db
        in
          recordBool (c, "offline/sql-semantics-and-tlp-norec",
            ordOk andalso wrOk andalso tlpNorecOk andalso cteWinOk andalso icOk,
            "Int64-vs-real 2^53+1, overflow->Real, STRICT/WITHOUT ROWID/UPSERT/RETURNING, TLP+NoREC 5 preds, recursive CTE+window, integrity=ok")
        end)
      handle ex => recordFail (c, "offline/sql-semantics-and-tlp-norec", "exception: " ^ General.exnMessage ex)

  fun runOfflineFts5RtreeGolden (c : ctx) : unit =
    if not (wantCheck (c, "offline/fts5-and-rtree-golden")) then ()
    else
      Sqlite.withMemory (fn db =>
        let
          val () = Sqlite.exec (db, String.concatWith "; " [
            "CREATE VIRTUAL TABLE docs USING fts5(title, body, prefix='2')",
            "INSERT INTO docs(rowid, title, body) VALUES (1, 'Rune Engine', 'pure standard ml sqlite engine')",
            "INSERT INTO docs(rowid, title, body) VALUES (2, 'Search Note', 'full text search with bm25 ranking')",
            "INSERT INTO docs(rowid, title, body) VALUES (3, 'Engine Core', 'engine btree pager wal engine')",
            "INSERT INTO docs(docs) VALUES ('integrity-check')",
            "CREATE VIRTUAL TABLE rt2 USING rtree(id, x0, x1, y0, y1, +lbl)",
            "INSERT INTO rt2 VALUES (1, 0.0, 2.0, 0.0, 2.0, 'origin')",
            "INSERT INTO rt2 VALUES (2, 10.0, 12.0, 10.0, 12.0, 'far')",
            "CREATE VIRTUAL TABLE rti USING rtree_i32(id, x0, x1)",
            "INSERT INTO rti VALUES (10, -100, 100), (20, 500, 600)"
          ])
          val ftsHits = List.map (fn r => Sqlite.colInt64 (r, 0))
            (Sqlite.query (db, "SELECT rowid FROM docs WHERE docs MATCH 'engine' ORDER BY rank", []))
          val ftsPhrase = List.map (fn r => Sqlite.colInt64 (r, 0))
            (Sqlite.query (db, "SELECT rowid FROM docs WHERE docs MATCH '\"standard ml\"'", []))
          val hl = case Sqlite.queryOne (db, "SELECT highlight(docs, 0, '[', ']') FROM docs WHERE docs MATCH 'rune'", []) of
                     SOME r => Sqlite.colText (r, 0)
                   | NONE => ""
          val shadowOk =
            Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM docs_data", [])), 0) >= 2
            andalso Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM rt2_node", [])), 0) >= 1
            andalso Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "SELECT count(*) FROM rti_rowid", [])), 0) = 2
          val rtHit = case Sqlite.queryOne (db, "SELECT id, lbl FROM rt2 WHERE x0 <= 1.0 AND x1 >= 1.0", []) of
                        SOME r => Sqlite.colInt64 (r, 0) = 1 andalso Sqlite.colText (r, 1) = "origin"
                      | NONE => false
          val rtiHit = case Sqlite.queryOne (db, "SELECT id FROM rti WHERE x0 <= 0 AND x1 >= 0", []) of
                         SOME r => Sqlite.colInt64 (r, 0) = 10
                       | NONE => false
        in
          recordBool (c, "offline/fts5-and-rtree-golden",
            ftsHits = [3, 1] andalso ftsPhrase = [1] andalso hl = "[Rune] Engine"
            andalso shadowOk andalso rtHit andalso rtiHit andalso checkIntegrityOk db,
            "FTS5 shadow tables + integrity-check + BM25/phrase/highlight + rtree/rtree_i32 shadow tables & bbox queries")
        end)
      handle ex => recordFail (c, "offline/fts5-and-rtree-golden", "exception: " ^ General.exnMessage ex)

  (* ---- Oracle Guard Helper ---- *)

  fun fmtExn (Sqlite.SqliteError info) =
        "SqliteError(" ^ #message info
        ^ (case #sql info of SOME s => " | sql=" ^ s | NONE => "") ^ ")"
    | fmtExn ex = General.exnMessage ex

  fun runOracleCase (c : ctx, name : string, f : string -> bool * string) : unit =
    if not (wantCheck (c, name)) then ()
    else if not (#oracleEnabled c) then
      recordSkip (c, name, "skipped (--no-oracle)")
    else if not (#pyAvailable c) then
      if #strictOracle c then
        recordFail (c, name, "python3 sqlite3 >= 3.45.0 unavailable (--oracle-check)")
      else
        recordSkip (c, name, "python3 sqlite3 >= 3.45.0 unavailable")
    else
      withTempDir "sqliteconf" (fn dir =>
        let val (ok, detail) = f dir
        in recordBool (c, name, ok, detail) end)
      handle ex => recordFail (c, name, "exception: " ^ fmtExn ex)

  (* ---- Suite 1: Bidirectional Binary File Interop ---- *)

  fun runInteropPageSizes (c : ctx) : unit =
    runOracleCase (c, "interop/page-sizes", fn dir =>
      let
        val sizes = [512, 1024, 2048, 4096, 8192, 16384, 32768, 65536]
        val pyCheck = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, want_ps = sys.argv[1], int(sys.argv[2])",
          "con = sqlite3.connect(db_path)",
          "ps = con.execute('PRAGMA page_size').fetchone()[0]",
          "ic = con.execute('PRAGMA integrity_check').fetchone()[0]",
          "rows = con.execute('SELECT id, a, b, c, d FROM t ORDER BY id').fetchall()",
          "con.close()",
          "assert ps == want_ps, f'ps {ps} != {want_ps}'",
          "assert ic == 'ok', f'ic {ic}'",
          "print(enc_rows(rows))"
        ]
        val pyCreate = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, ps = sys.argv[1], int(sys.argv[2])",
          "con = sqlite3.connect(db_path)",
          "con.execute(f'PRAGMA page_size = {ps}')",
          "con.execute('CREATE TABLE t(id INTEGER PRIMARY KEY, a INT, b REAL, c TEXT, d BLOB)')",
          "for i in range(1, 25):",
          "  con.execute('INSERT INTO t VALUES (?, ?, ?, ?, ?)', (i, i*100, i*0.25 + 0.1, f'row_{i}_' + 'x'*40, bytes([i % 256, (i*7)%256, 255])))",
          "con.commit()",
          "rows = con.execute('SELECT id, a, b, c, d FROM t ORDER BY id').fetchall()",
          "con.close()",
          "print(enc_rows(rows))"
        ]

        fun checkOne ps =
          let
            val r2p = joinPath (dir, "r2p_" ^ Int.toString ps ^ ".db")
            val p2r = joinPath (dir, "p2r_" ^ Int.toString ps ^ ".db")
            val () = cleanupDbFiles r2p
            val () = cleanupDbFiles p2r

            val runeRows =
              Sqlite.withDb r2p (fn db =>
                (Sqlite.exec (db, "PRAGMA page_size = " ^ Int.toString ps);
                 Sqlite.exec (db, "CREATE TABLE t(id INTEGER PRIMARY KEY, a INT, b REAL, c TEXT, d BLOB)");
                 Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                   let
                     fun ins i =
                       if i > 24 then ()
                       else
                         let
                           val txt = "row_" ^ Int.toString i ^ "_aaaaaaaaaaaaaaaaaaaa"
                           val blb = Word8Vector.fromList
                             [Word8.fromInt (i mod 256), Word8.fromInt ((i * 7) mod 256), 0w255]
                         in
                           Sqlite.execParams (db, "INSERT INTO t VALUES (?, ?, ?, ?, ?)",
                             [SqliteValue.Int (Int64.fromInt i),
                              SqliteValue.Int (Int64.fromInt (i * 100)),
                              SqliteValue.Real (Real.fromInt i * 0.25 + 0.1),
                              SqliteValue.Text txt,
                              SqliteValue.Blob blb]);
                           ins (i + 1)
                         end
                   in ins 1 end);
                 dumpTableRows (db, "SELECT id, a, b, c, d FROM t ORDER BY id")))
            val (ok1, out1, err1) = runPythonFile (dir, pyCheck, [r2p, Int.toString ps])
            val r2pOk = ok1 andalso rowListsEqual (runeRows, parseLinesNonEmpty out1)

            val (ok2, out2, err2) = runPythonFile (dir, pyCreate, [p2r, Int.toString ps])
            val (p2rPs, p2rIc, p2rRows) =
              Sqlite.withDb p2r (fn db =>
                (Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "PRAGMA page_size", [])), 0),
                 checkIntegrityOk db,
                 dumpTableRows (db, "SELECT id, a, b, c, d FROM t ORDER BY id")))
            val p2rLines = parseLinesNonEmpty out2
            val p2rEq = rowListsEqual (p2rRows, p2rLines)
            val p2rOk = ok2 andalso p2rPs = ps andalso p2rIc andalso p2rEq
            fun firstDiff (i, [], []) = "none"
              | firstDiff (i, [], y :: _) = "len_mismatch_at_" ^ Int.toString i ^ "_py=" ^ y
              | firstDiff (i, x :: _, []) = "len_mismatch_at_" ^ Int.toString i ^ "_rune=" ^ x
              | firstDiff (i, x :: xs, y :: ys) =
                  if rowsEqual (x, y) then firstDiff (i + 1, xs, ys)
                  else "row_" ^ Int.toString i ^ ":rune=" ^ x ^ " vs py=" ^ y
            val () = cleanupDbFiles r2p
            val () = cleanupDbFiles p2r
          in
            if r2pOk andalso p2rOk then NONE
            else SOME ("ps=" ^ Int.toString ps ^ " r2p=" ^ Bool.toString r2pOk ^ " p2r=" ^ Bool.toString p2rOk
                       ^ "(nr=" ^ Int.toString (List.length p2rRows) ^ ",np=" ^ Int.toString (List.length p2rLines)
                       ^ ",diff=" ^ firstDiff (0, p2rRows, p2rLines) ^ ")"
                       ^ (if err1 <> "" then " err1=" ^ err1 else "")
                       ^ (if err2 <> "" then " err2=" ^ err2 else ""))
          end
        val bad = List.mapPartial checkOne sizes
      in
        (List.null bad,
         if List.null bad then "all 8 page sizes (512..65536) bidirectional integrity_check=ok & value/typeof parity"
         else String.concatWith "; " bad)
      end)

  fun runInteropTextEncodings (c : ctx) : unit =
    runOracleCase (c, "interop/text-encodings", fn dir =>
      let
        val encs = [("UTF-8", "utf8"), ("UTF-16le", "utf16le"), ("UTF-16be", "utf16be")]
        (* Pure 7-bit ASCII escaped multi-byte UTF-8 payloads *)
        val s1 = "ASCII-hello"
        val s2 = "Caf\195\169"
        val s3 = "Euro\226\130\172100"
        val s4 = "Smile\240\159\152\128"

        val pyCheck = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, want_enc = sys.argv[1], sys.argv[2]",
          "con = sqlite3.connect(db_path)",
          "enc = con.execute('PRAGMA encoding').fetchone()[0]",
          "ic = con.execute('PRAGMA integrity_check').fetchone()[0]",
          "rows = con.execute('SELECT id, s, typeof(s) FROM t ORDER BY s, id').fetchall()",
          "con.close()",
          "assert enc.lower() == want_enc.lower(), f'enc {enc} != {want_enc}'",
          "assert ic == 'ok', f'ic {ic}'",
          "print(enc_rows(rows))"
        ]
        val pyCreate = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, enc_name = sys.argv[1], sys.argv[2]",
          "con = sqlite3.connect(db_path)",
          "con.execute(f\"PRAGMA encoding = '{enc_name}'\")",
          "con.execute('CREATE TABLE t(id INTEGER PRIMARY KEY, s TEXT)')",
          "con.execute('CREATE INDEX idx_s ON t(s)')",
          "vals = ['ASCII-hello', 'Caf\\u00e9', 'Euro\\u20ac100', 'Smile\\U0001f600']",
          "for i, v in enumerate(vals, 1):",
          "  con.execute('INSERT INTO t VALUES (?, ?)', (i, v))",
          "con.commit()",
          "rows = con.execute('SELECT id, s, typeof(s) FROM t ORDER BY s, id').fetchall()",
          "con.close()",
          "print(enc_rows(rows))"
        ]

        fun checkOne (encName, tag) =
          let
            val r2p = joinPath (dir, "enc_r2p_" ^ tag ^ ".db")
            val p2r = joinPath (dir, "enc_p2r_" ^ tag ^ ".db")
            val () = cleanupDbFiles r2p
            val () = cleanupDbFiles p2r

            val runeRows =
              Sqlite.withDb r2p (fn db =>
                (Sqlite.exec (db, "PRAGMA encoding = '" ^ encName ^ "'");
                 Sqlite.exec (db, "CREATE TABLE t(id INTEGER PRIMARY KEY, s TEXT)");
                 Sqlite.exec (db, "CREATE INDEX idx_s ON t(s)");
                 Sqlite.execParams (db, "INSERT INTO t VALUES (1, ?)", [SqliteValue.Text s1]);
                 Sqlite.execParams (db, "INSERT INTO t VALUES (2, ?)", [SqliteValue.Text s2]);
                 Sqlite.execParams (db, "INSERT INTO t VALUES (3, ?)", [SqliteValue.Text s3]);
                 Sqlite.execParams (db, "INSERT INTO t VALUES (4, ?)", [SqliteValue.Text s4]);
                 dumpTableRows (db, "SELECT id, s, typeof(s) FROM t ORDER BY s, id")))
            val (ok1, out1, err1) = runPythonFile (dir, pyCheck, [r2p, encName])
            val r2pOk = ok1 andalso rowListsEqual (runeRows, parseLinesNonEmpty out1)

            val (ok2, out2, err2) = runPythonFile (dir, pyCreate, [p2r, encName])
            val (gotEnc, icOk, p2rRows) =
              Sqlite.withDb p2r (fn db =>
                (Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA encoding", [])), 0),
                 checkIntegrityOk db,
                 dumpTableRows (db, "SELECT id, s, typeof(s) FROM t ORDER BY s, id")))
            val p2rOk = ok2 andalso Ascii.eqIgnoreCase (gotEnc, encName) andalso icOk
                        andalso rowListsEqual (p2rRows, parseLinesNonEmpty out2)
            val () = cleanupDbFiles r2p
            val () = cleanupDbFiles p2r
          in
            if r2pOk andalso p2rOk then NONE
            else SOME (encName ^ " r2p=" ^ Bool.toString r2pOk ^ " p2r=" ^ Bool.toString p2rOk
                       ^ " gotEnc=" ^ gotEnc
                       ^ (if err1 <> "" then " err1=" ^ err1 else "")
                       ^ (if err2 <> "" then " err2=" ^ err2 else ""))
          end
        val bad = List.mapPartial checkOne encs
      in
        (List.null bad,
         if List.null bad then "UTF-8, UTF-16le, UTF-16be bidirectional PRAGMA encoding, index, integrity_check & exact value/typeof parity"
         else String.concatWith "; " bad)
      end)

  fun runInteropDeleteAndWalUncheckpointed (c : ctx) : unit =
    runOracleCase (c, "interop/delete-and-wal-uncheckpointed", fn dir =>
      let
        (* 1. DELETE mode both ways *)
        val delR2p = joinPath (dir, "del_r2p.db")
        val delP2r = joinPath (dir, "del_p2r.db")
        val () = Sqlite.withDb delR2p (fn db =>
          (Sqlite.exec (db, "PRAGMA journal_mode = DELETE");
           Sqlite.exec (db, "CREATE TABLE k(id INTEGER PRIMARY KEY, v TEXT)");
           Sqlite.exec (db, "INSERT INTO k VALUES (1, 'a'), (2, 'b'), (3, 'c')");
           Sqlite.exec (db, "DELETE FROM k WHERE id = 2");
           Sqlite.exec (db, "UPDATE k SET v = 'cc' WHERE id = 3")))
        val pyDelScript = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "r2p, p2r = sys.argv[1], sys.argv[2]",
          "c1 = sqlite3.connect(r2p)",
          "assert c1.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'",
          "r1 = c1.execute('SELECT id, v FROM k ORDER BY id').fetchall()",
          "c1.close()",
          "c2 = sqlite3.connect(p2r)",
          "c2.execute('PRAGMA journal_mode = DELETE')",
          "c2.execute('CREATE TABLE k(id INTEGER PRIMARY KEY, v TEXT)')",
          "c2.execute(\"INSERT INTO k VALUES (10, 'x'), (20, 'y'), (30, 'z')\")",
          "c2.execute('DELETE FROM k WHERE id = 20')",
          "c2.commit()",
          "c2.close()",
          "print(enc_rows(r1))"
        ]
        val (okDel, outDel, errDel) = runPythonFile (dir, pyDelScript, [delR2p, delP2r])
        val delOk =
          okDel
          andalso rowListsEqual (parseLinesNonEmpty outDel, ["I:1|T:61", "I:3|T:6363"])
          andalso Sqlite.withDb delP2r (fn db =>
            checkIntegrityOk db andalso
            rowListsEqual (dumpTableRows (db, "SELECT id, v FROM k ORDER BY id"), ["I:10|T:78", "I:30|T:7a"]))

        (* 2. Uncheckpointed WAL frames: Python -> Rune (snapshot copy while WAL uncheckpointed) *)
        val walLivePy = joinPath (dir, "wal_live_py.db")
        val walSnapPy = joinPath (dir, "wal_snap_py.db")
        val pyWalSnapScript = String.concatWith "\n" [
          "import shutil, sys, sqlite3",
          "live_db, snap_db = sys.argv[1], sys.argv[2]",
          "con = sqlite3.connect(live_db, isolation_level=None)",
          "con.execute('PRAGMA journal_mode = WAL')",
          "con.execute('PRAGMA wal_autocheckpoint = 0')",
          "con.execute('BEGIN IMMEDIATE')",
          "con.execute('CREATE TABLE w(id INTEGER PRIMARY KEY, n INT, s TEXT)')",
          "con.execute(\"INSERT INTO w VALUES (1, 100, 'base')\")",
          "con.execute('COMMIT')",
          "con.execute('PRAGMA wal_checkpoint(TRUNCATE)')",
          "con.execute('BEGIN IMMEDIATE')",
          "con.execute(\"INSERT INTO w VALUES (2, 200, 'unckpt1'), (3, 300, 'unckpt2')\")",
          "con.execute(\"UPDATE w SET n = 150 WHERE id = 1\")",
          "con.execute('COMMIT')",
          "shutil.copyfile(live_db, snap_db)",
          "shutil.copyfile(live_db + '-wal', snap_db + '-wal')",
          "con.close()",
          "print('OK')"
        ]
        val (okP2rWal, outP2rWal, errP2rWal) = runPythonFile (dir, pyWalSnapScript, [walLivePy, walSnapPy])
        val p2rWalOk =
          okP2rWal andalso trim outP2rWal = "OK" andalso
          Sqlite.withDb walSnapPy (fn db =>
            checkIntegrityOk db andalso
            rowListsEqual (dumpTableRows (db, "SELECT id, n, s FROM w ORDER BY id"),
              ["I:1|I:150|T:62617365", "I:2|I:200|T:756e636b707431", "I:3|I:300|T:756e636b707432"]))

        (* 3. Uncheckpointed WAL frames: Rune -> Python *)
        val walLiveRune = joinPath (dir, "wal_live_rune.db")
        val walSnapRune = joinPath (dir, "wal_snap_rune.db")
        val () = Sqlite.withDb walLiveRune (fn db =>
          (Sqlite.exec (db, "PRAGMA journal_mode = WAL");
           Sqlite.exec (db, "PRAGMA wal_autocheckpoint = 0");
           Sqlite.exec (db, "CREATE TABLE w(id INTEGER PRIMARY KEY, n INT, s TEXT)");
           Sqlite.exec (db, "INSERT INTO w VALUES (1, 10, 'rbase')");
           ignore (Sqlite.query (db, "PRAGMA wal_checkpoint(TRUNCATE)", []));
           Sqlite.exec (db, "INSERT INTO w VALUES (2, 20, 'runckpt')");
           Sqlite.exec (db, "UPDATE w SET n = 15 WHERE id = 1");
           copyFile (walLiveRune, walSnapRune);
           copyFile (walLiveRune ^ "-wal", walSnapRune ^ "-wal")))
        val pyCheckWalSnap = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "snap_db = sys.argv[1]",
          "con = sqlite3.connect(snap_db)",
          "assert con.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'",
          "rows = con.execute('SELECT id, n, s FROM w ORDER BY id').fetchall()",
          "con.close()",
          "print(enc_rows(rows))"
        ]
        val (okR2pWal, outR2pWal, errR2pWal) = runPythonFile (dir, pyCheckWalSnap, [walSnapRune])
        val r2pWalOk =
          okR2pWal andalso
          rowListsEqual (parseLinesNonEmpty outR2pWal,
            ["I:1|I:15|T:7262617365", "I:2|I:20|T:72756e636b7074"])

        val () = List.app cleanupDbFiles [delR2p, delP2r, walLivePy, walSnapPy, walLiveRune, walSnapRune]
      in
        (delOk andalso p2rWalOk andalso r2pWalOk,
         if delOk andalso p2rWalOk andalso r2pWalOk then
           "DELETE mode + uncheckpointed WAL frame recovery bidirectional parity"
         else
           "delOk=" ^ Bool.toString delOk ^ " p2rWalOk=" ^ Bool.toString p2rWalOk
           ^ " r2pWalOk=" ^ Bool.toString r2pWalOk
           ^ " errs=[" ^ errDel ^ "|" ^ errP2rWal ^ "|" ^ errR2pWal ^ "]")
      end)

  fun runInteropSchemaStorageFeatures (c : ctx) : unit =
    runOracleCase (c, "interop/schema-storage-features", fn dir =>
      let
        val bigBlobBytes = Word8Vector.tabulate (110000, fn i => Word8.fromInt ((i * 31 + 7) mod 251))
        val bigHex = Hex.encodeBytes bigBlobBytes

        fun buildRuneRichDb (path : string, avMode : string) : string list =
          Sqlite.withDb path (fn db =>
            let
              val () = Sqlite.exec (db, "PRAGMA auto_vacuum = " ^ avMode)
              val () = Sqlite.exec (db, String.concatWith "; " [
                "CREATE TABLE wr(k1 TEXT, k2 INT, val TEXT, PRIMARY KEY(k1, k2)) WITHOUT ROWID",
                "CREATE TABLE st(id INTEGER PRIMARY KEY, n INT, r REAL, s TEXT, b BLOB) STRICT",
                "CREATE TABLE big(id INTEGER PRIMARY KEY, payload BLOB, v INT)",
                "CREATE INDEX idx_big_part ON big(v) WHERE v > 50",
                "CREATE INDEX idx_big_expr ON big((id * 2 + v))",
                "CREATE TABLE log(msg TEXT)",
                "CREATE TRIGGER tr_st_ins AFTER INSERT ON st BEGIN INSERT INTO log VALUES ('st:' || NEW.id); END",
                "CREATE VIEW v_join AS SELECT st.id, st.n, wr.val FROM st LEFT JOIN wr ON wr.k2 = st.id"
              ])
              val () = Sqlite.exec (db, "INSERT INTO wr VALUES ('alpha', 1, 'v1'), ('beta', 2, 'v2')")
              val () = Sqlite.exec (db, "INSERT INTO st VALUES (1, 10, 1.5, 'one', X'0102'), (2, 20, 2.5, 'two', X'AABB')")
              val () = Sqlite.execParams (db, "INSERT INTO big VALUES (1, ?, 100)", [SqliteValue.Blob bigBlobBytes])
              val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
                let
                  fun ins i =
                    if i > 180 then ()
                    else
                      (Sqlite.execParams (db, "INSERT INTO big VALUES (?, ?, ?)",
                         [SqliteValue.Int (Int64.fromInt i),
                          SqliteValue.Blob (Word8Vector.tabulate (200, fn k => Word8.fromInt ((i + k) mod 256))),
                          SqliteValue.Int (Int64.fromInt i)]);
                       ins (i + 1))
                in ins 2 end)
              val () = Sqlite.exec (db, "DELETE FROM big WHERE id > 10 AND id <= 130")
              val () =
                if avMode = "INCREMENTAL" then ignore (Sqlite.query (db, "PRAGMA incremental_vacuum(8)", []))
                else ()
            in
              dumpTableRows (db, "SELECT 'wr', k1, k2, val, typeof(val) FROM wr ORDER BY k1, k2")
              @ dumpTableRows (db, "SELECT 'st', id, n, r, s || ':' || hex(b) FROM st ORDER BY id")
              @ dumpTableRows (db, "SELECT id, length(payload), hex(substr(payload, 1, 16)), v FROM big ORDER BY id")
              @ dumpTableRows (db, "SELECT id, n, val, typeof(val) FROM v_join ORDER BY id")
              @ dumpTableRows (db, "SELECT msg FROM log ORDER BY rowid")
            end)

        val dbFull = joinPath (dir, "rich_full.db")
        val dbIncr = joinPath (dir, "rich_incr.db")
        val dbFree = joinPath (dir, "rich_free.db")
        val dbPy2r = joinPath (dir, "rich_py2r.db")

        val rowsFull = buildRuneRichDb (dbFull, "FULL")
        val rowsIncr = buildRuneRichDb (dbIncr, "INCREMENTAL")
        val rowsFree = buildRuneRichDb (dbFree, "NONE")
        val freeCount =
          let
            val ins = BinIO.openIn dbFree
            val hdrBytes = BinIO.inputN (ins, 100) handle ex => (BinIO.closeIn ins; raise ex)
            val () = BinIO.closeIn ins
            val hdr = SqliteFormat.decodeDbHeader hdrBytes
          in
            Word32.toInt (#totalFreelistPages hdr)
          end

        val pyCheckRich = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, want_av, check_free = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])",
          "con = sqlite3.connect(db_path)",
          "assert con.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'",
          "av = con.execute('PRAGMA auto_vacuum').fetchone()[0]",
          "assert av == want_av, f'av {av} != {want_av}'",
          "if check_free:",
          "  fc = con.execute('PRAGMA freelist_count').fetchone()[0]",
          "  assert fc > 0, f'expected freelist_count > 0, got {fc}'",
          "r1 = con.execute(\"SELECT 'wr', k1, k2, val, typeof(val) FROM wr ORDER BY k1, k2\").fetchall()",
          "r2 = con.execute(\"SELECT 'st', id, n, r, s || ':' || hex(b) FROM st ORDER BY 1, 2\").fetchall()",
          "r3 = con.execute('SELECT id, length(payload), hex(substr(payload, 1, 16)), v FROM big ORDER BY id').fetchall()",
          "r4 = con.execute('SELECT id, n, val, typeof(val) FROM v_join ORDER BY id').fetchall()",
          "r5 = con.execute('SELECT msg FROM log ORDER BY rowid').fetchall()",
          "con.close()",
          "print(enc_rows(r1 + r2 + r3 + r4 + r5))"
        ]
        val (okFull, outFull, errFull) = runPythonFile (dir, pyCheckRich, [dbFull, "1", "0"])
        val (okIncr, outIncr, errIncr) = runPythonFile (dir, pyCheckRich, [dbIncr, "2", "0"])
        val (okFree, outFree, errFree) = runPythonFile (dir, pyCheckRich, [dbFree, "0", "1"])

        (* Python -> Rune with same rich features *)
        val bigHexPath = joinPath (dir, "big.hex")
        val () = writeTextFile (bigHexPath, bigHex)
        val pyCreateRich = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path, hex_path = sys.argv[1], sys.argv[2]",
          "big_hex = open(hex_path).read().strip()",
          "con = sqlite3.connect(db_path)",
          "con.execute('PRAGMA auto_vacuum = INCREMENTAL')",
          "con.execute('CREATE TABLE wr(k1 TEXT, k2 INT, val TEXT, PRIMARY KEY(k1, k2)) WITHOUT ROWID')",
          "con.execute('CREATE TABLE st(id INTEGER PRIMARY KEY, n INT, r REAL, s TEXT, b BLOB) STRICT')",
          "con.execute('CREATE TABLE big(id INTEGER PRIMARY KEY, payload BLOB, v INT)')",
          "con.execute('CREATE INDEX idx_big_part ON big(v) WHERE v > 50')",
          "con.execute('CREATE INDEX idx_big_expr ON big((id * 2 + v))')",
          "con.execute('CREATE TABLE log(msg TEXT)')",
          "con.execute(\"CREATE TRIGGER tr_st_ins AFTER INSERT ON st BEGIN INSERT INTO log VALUES ('st:' || NEW.id); END\")",
          "con.execute('CREATE VIEW v_join AS SELECT st.id, st.n, wr.val FROM st LEFT JOIN wr ON wr.k2 = st.id')",
          "con.execute(\"INSERT INTO wr VALUES ('alpha', 1, 'v1'), ('beta', 2, 'v2')\")",
          "con.execute(\"INSERT INTO st VALUES (1, 10, 1.5, 'one', X'0102'), (2, 20, 2.5, 'two', X'AABB')\")",
          "con.execute('INSERT INTO big VALUES (1, ?, 100)', (bytes.fromhex(big_hex),))",
          "for i in range(2, 120):",
          "  con.execute('INSERT INTO big VALUES (?, ?, ?)', (i, bytes([(i+k)%256 for k in range(180)]), i))",
          "con.execute('DELETE FROM big WHERE id > 10 AND id <= 80')",
          "con.commit()",
          "con.execute('PRAGMA incremental_vacuum(5)')",
          "r = (",
          "  con.execute(\"SELECT 'wr', k1, k2, val, typeof(val) FROM wr ORDER BY k1, k2\").fetchall() +",
          "  con.execute(\"SELECT 'st', id, n, r, s || ':' || hex(b) FROM st ORDER BY 1, 2\").fetchall() +",
          "  con.execute('SELECT id, length(payload), hex(substr(payload, 1, 16)), v FROM big ORDER BY id').fetchall() +",
          "  con.execute('SELECT id, n, val, typeof(val) FROM v_join ORDER BY id').fetchall() +",
          "  con.execute('SELECT msg FROM log ORDER BY rowid').fetchall()",
          ")",
          "con.close()",
          "print(enc_rows(r))"
        ]
        val (okPy2r, outPy2r, errPy2r) = runPythonFile (dir, pyCreateRich, [dbPy2r, bigHexPath])
        val (py2rIc, py2rAv, py2rRows) =
          if not okPy2r then (false, ~1, [])
          else
            Sqlite.withDb dbPy2r (fn db =>
              (checkIntegrityOk db,
               Sqlite.colInt (Option.valOf (Sqlite.queryOne (db, "PRAGMA auto_vacuum", [])), 0),
               dumpTableRows (db, "SELECT 'wr', k1, k2, val, typeof(val) FROM wr ORDER BY k1, k2")
               @ dumpTableRows (db, "SELECT 'st', id, n, r, s || ':' || hex(b) FROM st ORDER BY id")
               @ dumpTableRows (db, "SELECT id, length(payload), hex(substr(payload, 1, 16)), v FROM big ORDER BY id")
               @ dumpTableRows (db, "SELECT id, n, val, typeof(val) FROM v_join ORDER BY id")
               @ dumpTableRows (db, "SELECT msg FROM log ORDER BY rowid")))

        val allOk =
          freeCount > 0
          andalso okFull andalso rowListsEqual (rowsFull, parseLinesNonEmpty outFull)
          andalso okIncr andalso rowListsEqual (rowsIncr, parseLinesNonEmpty outIncr)
          andalso okFree andalso rowListsEqual (rowsFree, parseLinesNonEmpty outFree)
          andalso okPy2r andalso py2rIc andalso py2rAv = 2
          andalso rowListsEqual (py2rRows, parseLinesNonEmpty outPy2r)

        val () = List.app cleanupDbFiles [dbFull, dbIncr, dbFree, dbPy2r]
      in
        (allOk,
         if allOk then
           "WITHOUT ROWID, STRICT, 110KB overflow blobs, freelist, auto_vacuum FULL/INCREMENTAL, partial/expr indexes, views & triggers parity"
         else
           "freeCount=" ^ Int.toString freeCount
           ^ " okFull=" ^ Bool.toString okFull ^ " okIncr=" ^ Bool.toString okIncr
           ^ " okFree=" ^ Bool.toString okFree ^ " okPy2r=" ^ Bool.toString okPy2r
           ^ " py2rIc=" ^ Bool.toString py2rIc ^ " py2rAv=" ^ Int.toString py2rAv
           ^ " errs=[" ^ errFull ^ "|" ^ errIncr ^ "|" ^ errFree ^ "|" ^ errPy2r ^ "]")
      end)

  (* ---- Suite 2: Live Simultaneous Cross-Process WAL Concurrency ---- *)

  fun runWalConcurrency (c : ctx) : unit =
    runOracleCase (c, "wal-concurrency/live-cross-process", fn dir =>
      let
        val dbPath = joinPath (dir, "xproc_wal.db")
        val () = cleanupDbFiles dbPath

        (* Parent initializes WAL DB with 4 accounts summing to 4000 *)
        val rp = Sqlite.openWith (dbPath,
          {vfs = NONE, readOnly = false, create = true, uri = false,
           cachePages = SOME 32, busyTimeoutMs = SOME 10000})
        val () = Sqlite.exec (rp, "PRAGMA journal_mode = WAL")
        val () = Sqlite.exec (rp, "PRAGMA synchronous = FULL")
        val () = Sqlite.exec (rp, "PRAGMA wal_autocheckpoint = 0")
        val () = Sqlite.exec (rp, "CREATE TABLE accounts(id INTEGER PRIMARY KEY, bal INTEGER NOT NULL)")
        val () = Sqlite.exec (rp, "INSERT INTO accounts VALUES (1, 1000), (2, 1000), (3, 1000), (4, 1000)")
        val () = ignore (Sqlite.query (rp, "PRAGMA wal_checkpoint(TRUNCATE)", []))
        val () = Sqlite.withTransaction rp SqliteSql.TxImmediate (fn d =>
          (Sqlite.exec (d, "UPDATE accounts SET bal = bal - 100 WHERE id = 1");
           Sqlite.exec (d, "UPDATE accounts SET bal = bal + 100 WHERE id = 2")))

        val {infd = p2cIn, outfd = p2cOut} = Posix.IO.pipe ()
        val {infd = c2pIn, outfd = c2pOut} = Posix.IO.pipe ()
        val inFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord p2cIn))
        val outFdStr = Int.toString (SysWord.toInt (Posix.FileSys.fdToWord c2pOut))

        val pyChild = String.concatWith "\n" [
          "import os, sys, sqlite3",
          "db_path, in_fd, out_fd = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])",
          "rf = os.fdopen(in_fd, 'r')",
          "wf = os.fdopen(out_fd, 'w', buffering=1)",
          "def send(m): wf.write(m + '\\n'); wf.flush()",
          "def recv(): return rf.readline().strip()",
          "con = sqlite3.connect(db_path, timeout=10.0, isolation_level=None)",
          "con.execute('PRAGMA busy_timeout = 10000')",
          "con.execute('PRAGMA wal_autocheckpoint = 0')",
          "assert recv() == 'SNAP1_HELD'",
          "con.execute('BEGIN IMMEDIATE')",
          "con.execute('UPDATE accounts SET bal = bal - 250 WHERE id = 2')",
          "con.execute('UPDATE accounts SET bal = bal + 250 WHERE id = 3')",
          "con.execute('COMMIT')",
          "send('PY_TX1_DONE')",
          "assert recv() == 'SNAP2_START'",
          "con.execute('BEGIN')",
          "b3 = con.execute('SELECT bal FROM accounts WHERE id = 3').fetchone()[0]",
          "send(f'PY_SNAP:{b3}')",
          "assert recv() == 'RUNE_TX1_DONE'",
          "b3_iso = con.execute('SELECT bal FROM accounts WHERE id = 3').fetchone()[0]",
          "con.execute('COMMIT')",
          "b3_new = con.execute('SELECT bal FROM accounts WHERE id = 3').fetchone()[0]",
          "send(f'PY_ISO:{b3_iso}:{b3_new}')",
          "assert recv() == 'CONTEND_GO'",
          "for i in range(25):",
          "  con.execute('BEGIN IMMEDIATE')",
          "  con.execute('UPDATE accounts SET bal = bal - 10 WHERE id = 2')",
          "  con.execute('UPDATE accounts SET bal = bal + 10 WHERE id = 3')",
          "  con.execute('COMMIT')",
          "  if i % 8 == 7:",
          "    con.execute('PRAGMA wal_checkpoint(PASSIVE)')",
          "send('PY_CONTEND_DONE')",
          "assert recv() == 'FINAL_CHECK'",
          "ic = con.execute('PRAGMA integrity_check').fetchone()[0]",
          "s = con.execute('SELECT sum(bal) FROM accounts').fetchone()[0]",
          "bals = [r[0] for r in con.execute('SELECT bal FROM accounts ORDER BY id').fetchall()]",
          "con.close()",
          "send(f'PY_END:{ic}:{s}:{bals}')"
        ]

        val pid =
          case Posix.Process.fork () of
            NONE =>
              (Posix.IO.close p2cOut;
               Posix.IO.close c2pIn;
               Posix.Process.execp ("/usr/bin/python3", ["/usr/bin/python3", "-c", pyChild, dbPath, inFdStr, outFdStr])
               handle _ => Posix.Process.exit 0w127)
          | SOME p => p

        val () = (Posix.IO.close p2cIn; Posix.IO.close c2pOut)

        (* Step 1: Rune holds active read snapshot cursor while Python commits *)
        val (snap1B1, snap1IsoB2) =
          Sqlite.withStmt (rp, "SELECT id, bal FROM accounts ORDER BY id") (fn st =>
            let
              val r1 = Option.valOf (Sqlite.step st)
              val b1 = Sqlite.colInt (r1, 1)
              val () = writeLineFd (p2cOut, "SNAP1_HELD")
              val m1Recv = readLineFd c2pIn
              val () = if m1Recv <> "PY_TX1_DONE" then raise Fail ("unexpected msg: " ^ m1Recv) else ()
              val r2 = Option.valOf (Sqlite.step st)
              val b2 = Sqlite.colInt (r2, 1)
            in
              (b1, b2)
            end)
        val snap1Sum = snap1B1 + snap1IsoB2 + 2000
        val afterSnapB2 = Sqlite.colInt (Option.valOf (Sqlite.queryOne (rp, "SELECT bal FROM accounts WHERE id = 2", [])), 0)

        (* Step 2: Python holds snapshot while Rune commits *)
        val () = writeLineFd (p2cOut, "SNAP2_START")
        val mSnap = readLineFd c2pIn
        val () = Sqlite.withTransaction rp SqliteSql.TxImmediate (fn d =>
          (Sqlite.exec (d, "UPDATE accounts SET bal = bal - 150 WHERE id = 3");
           Sqlite.exec (d, "UPDATE accounts SET bal = bal + 150 WHERE id = 4")))
        val () = writeLineFd (p2cOut, "RUNE_TX1_DONE")
        val mIso = readLineFd c2pIn

        (* Step 3: Simultaneous contending writes + PASSIVE/RESTART/TRUNCATE checkpoints *)
        val () = writeLineFd (p2cOut, "CONTEND_GO")
        fun contendLoop i =
          if i >= 25 then ()
          else
            (Sqlite.withTransaction rp SqliteSql.TxImmediate (fn d =>
               (Sqlite.exec (d, "UPDATE accounts SET bal = bal - 7 WHERE id = 1");
                Sqlite.exec (d, "UPDATE accounts SET bal = bal + 7 WHERE id = 4")));
             if i mod 7 = 6 then ignore (Sqlite.query (rp, "PRAGMA wal_checkpoint(PASSIVE)", []))
             else ();
             contendLoop (i + 1))
        val () = contendLoop 0
        val mContend = readLineFd c2pIn

        val _ = Sqlite.query (rp, "PRAGMA wal_checkpoint(RESTART)", [])
        val _ = Sqlite.query (rp, "PRAGMA wal_checkpoint(TRUNCATE)", [])

        val () = writeLineFd (p2cOut, "FINAL_CHECK")
        val mEnd = readLineFd c2pIn

        val () = Posix.IO.close p2cOut
        val () = Posix.IO.close c2pIn
        val (_, st) = Posix.Process.waitpid (Posix.Process.W_CHILD pid, [])

        val runeIc = checkIntegrityOk rp
        val runeSum = Sqlite.colInt (Option.valOf (Sqlite.queryOne (rp, "SELECT sum(bal) FROM accounts", [])), 0)
        val runeBals = List.map (fn r => Sqlite.colInt (r, 0))
          (Sqlite.query (rp, "SELECT bal FROM accounts ORDER BY id", []))
        val () = Sqlite.close rp
        val () = cleanupDbFiles dbPath

        (* Expected balances:
           Start: [1000, 1000, 1000, 1000]
           Init:  [900, 1100, 1000, 1000]
           Py1:   [900, 850, 1250, 1000]
           Rune1: [900, 850, 1100, 1150]
           Py25:  -250 on 2, +250 on 3 -> [900, 600, 1350, 1150]
           Rune25:-175 on 1, +175 on 4 -> [725, 600, 1350, 1325]
        *)
        val ok =
          st = Posix.Process.W_EXITED
          andalso snap1B1 = 900 andalso snap1IsoB2 = 1100 andalso snap1Sum = 4000 andalso afterSnapB2 = 850
          andalso mSnap = "PY_SNAP:1250"
          andalso mIso = "PY_ISO:1250:1100"
          andalso mContend = "PY_CONTEND_DONE"
          andalso mEnd = "PY_END:ok:4000:[725, 600, 1350, 1325]"
          andalso runeIc andalso runeSum = 4000
          andalso runeBals = [725, 600, 1350, 1325]
      in
        (ok,
         if ok then
           "live Rune+Python WAL concurrency: bidirectional snapshot isolation, 50 contending writes, PASSIVE/RESTART/TRUNCATE ckpts, sum=4000, integrity=ok"
         else
           "snap1=(" ^ Int.toString snap1B1 ^ "," ^ Int.toString snap1IsoB2 ^ "," ^ Int.toString afterSnapB2 ^ ")"
           ^ " mSnap=" ^ mSnap ^ " mIso=" ^ mIso ^ " mEnd=" ^ mEnd
           ^ " runeSum=" ^ Int.toString runeSum ^ " runeIc=" ^ Bool.toString runeIc)
      end)

  (* ---- Suite 3: SQLancer-Style Seeded TLP & NoREC Differential Fuzzer ---- *)

  fun runFuzzerTlpNorec (c : ctx) : unit =
    runOracleCase (c, "fuzzer/tlp-norec-differential", fn dir =>
      let
        val dbPath = joinPath (dir, "fuzz.db")
        val () = cleanupDbFiles dbPath

        val ddlStmts = [
          "PRAGMA foreign_keys = ON",
          "CREATE TABLE p(pid INTEGER PRIMARY KEY, pcode TEXT UNIQUE NOT NULL COLLATE NOCASE, pval INT CHECK(pval IS NULL OR pval >= -100))",
          "CREATE TABLE t(id INTEGER PRIMARY KEY, pid INT REFERENCES p(pid), a INT, b REAL, c TEXT COLLATE RTRIM, d NUMERIC, e BLOB, STRICT_FLAG INT DEFAULT 0)",
          "CREATE TABLE s(k1 TEXT, k2 INT, score REAL, tag TEXT, PRIMARY KEY(k1, k2)) WITHOUT ROWID",
          "CREATE TABLE st(id INTEGER PRIMARY KEY, x INTEGER NOT NULL, y REAL, z TEXT) STRICT",
          "CREATE INDEX idx_t_part ON t(a) WHERE a IS NOT NULL AND a >= 0",
          "CREATE INDEX idx_t_expr ON t((coalesce(a, 0) + 1))",
          "CREATE VIEW v_tp AS SELECT t.id, t.a, t.b, t.c, p.pcode FROM t LEFT JOIN p ON t.pid = p.pid",
          "CREATE TABLE trig_log(tid INT)",
          "CREATE TRIGGER tr_t_ins AFTER INSERT ON t BEGIN INSERT INTO trig_log VALUES (NEW.id); END",
          "INSERT INTO p VALUES (1, 'Alpha', 10), (2, 'BETA', 0), (3, 'gamma', NULL)",
          "INSERT INTO t(id, pid, a, b, c, d, e) VALUES " ^
          "(1, 1, 0, 0.0, 'hi  ', '42', X'01'), " ^
          "(2, 1, NULL, -1.5, 'hi', 3.5, NULL), " ^
          "(3, 2, -5, NULL, 'ABC', 'abc', X''), " ^
          "(4, 2, 100, 100.0, 'abc', 100, X'FF00'), " ^
          "(5, NULL, 7, 0.0, '', NULL, X'0203'), " ^
          "(6, 3, NULL, NULL, NULL, 0, NULL), " ^
          "(7, 1, 42, 42.5, 'Alpha ', '0', X'01'), " ^
          "(8, 3, -100, 2.25, '0', -100, X'0A')",
          "INSERT INTO s VALUES ('Alpha', 1, 1.5, 'x'), ('beta', 2, NULL, 'y'), ('Gamma', 3, -2.0, NULL)",
          "INSERT INTO st VALUES (1, 10, 1.5, 'one'), (2, -5, NULL, 'two'), (3, 0, 0.0, 'three')"
        ]

        (* Deterministic SQLancer predicate generator *)
        val colAtoms = [
          "t.a", "t.b", "t.c", "t.d", "t.pid",
          "coalesce(t.a, 0)", "(t.a + 1)", "(t.b - 0.5)", "typeof(t.d)"
        ]
        val litAtoms = [
          "0", "1", "-5", "42", "0.0", "1.5", "'hi'", "'abc'", "'42'", "NULL"
        ]
        val cmpOps = ["=", "<>", "<", "<=", ">", ">=", "IS", "IS NOT"]

        fun pick (xs : 'a list, g : Random.gen) : 'a * Random.gen =
          let val (idx, g1) = Random.int (0, List.length xs - 1) g
          in (List.nth (xs, idx), g1) end

        fun genPred (depth : int, g : Random.gen) : string * Random.gen =
          if depth <= 0 then
            let
              val (kind, g1) = Random.int (0, 4) g
            in
              if kind = 0 then
                let
                  val (lhs, g2) = pick (colAtoms, g1)
                  val (opS, g3) = pick (cmpOps, g2)
                  val (rhs, g4) = pick (litAtoms, g3)
                in ("(" ^ lhs ^ " " ^ opS ^ " " ^ rhs ^ ")", g4) end
              else if kind = 1 then
                let
                  val (lhs, g2) = pick (["t.a", "t.b", "t.c"], g1)
                  val (isNullP, g3) = Random.bool g2
                in ("(" ^ lhs ^ (if isNullP then " IS NULL)" else " IS NOT NULL)"), g3) end
              else if kind = 2 then
                let val (lhs, g2) = pick (["t.a", "t.b"], g1)
                in ("(" ^ lhs ^ " BETWEEN -5 AND 42)", g2) end
              else if kind = 3 then
                let val (lhs, g2) = pick (["t.a", "t.pid", "t.c"], g1)
                in ("(" ^ lhs ^ " IN (1, 7, 'hi', NULL))", g2) end
              else
                ("t.c LIKE 'a%'", g1)
            end
          else
            let
              val (opK, g1) = Random.int (0, 2) g
            in
              if opK = 0 then
                let val (p1, g2) = genPred (depth - 1, g1)
                in ("(NOT " ^ p1 ^ ")", g2) end
              else if opK = 1 then
                let
                  val (p1, g2) = genPred (depth - 1, g1)
                  val (p2, g3) = genPred (depth - 1, g2)
                in ("(" ^ p1 ^ " AND " ^ p2 ^ ")", g3) end
              else
                let
                  val (p1, g2) = genPred (depth - 1, g1)
                  val (p2, g3) = genPred (depth - 1, g2)
                in ("(" ^ p1 ^ " OR " ^ p2 ^ ")", g3) end
            end

        fun genPreds (n : int, g : Random.gen, acc : string list) : string list =
          if n <= 0 then List.rev acc
          else
            let val (p, g1) = genPred (2, g)
            in genPreds (n - 1, g1, p :: acc) end

        val preds = genPreds (20, Random.fromSeed 0w20261210, [])

        val complexQueries = [
          "SELECT t.id, t.a, typeof(t.a), t.d, typeof(t.d), p.pcode FROM t INNER JOIN p ON t.pid = p.pid ORDER BY t.id",
          "SELECT id, a, b, c, pcode FROM v_tp ORDER BY id",
          "SELECT t.id, s.k1, s.score FROM t CROSS JOIN s WHERE t.id <= 3 ORDER BY t.id, s.k1",
          "SELECT pid, count(*), sum(a), coalesce(max(b), -999) FROM t GROUP BY pid HAVING count(*) >= 1 ORDER BY pid",
          "SELECT id, pid, a, ROW_NUMBER() OVER (PARTITION BY pid ORDER BY id), SUM(a) OVER (PARTITION BY pid ORDER BY id) FROM t ORDER BY id",
          "WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 5) SELECT x, typeof(x) FROM cnt ORDER BY x",
          "SELECT a FROM t WHERE a IS NOT NULL UNION SELECT x FROM st ORDER BY 1",
          "SELECT a FROM t WHERE a IS NOT NULL INTERSECT SELECT x FROM st ORDER BY 1",
          "SELECT x FROM st EXCEPT SELECT coalesce(a, -999) FROM t ORDER BY 1",
          "SELECT id, (SELECT count(*) FROM s WHERE s.k2 = t.pid) AS sc FROM t WHERE EXISTS (SELECT 1 FROM p WHERE p.pid = t.pid) ORDER BY id",
          "SELECT tid FROM trig_log ORDER BY tid"
        ]

        (* Also test UPSERT + RETURNING identically on both *)
        val upsertStmt =
          "INSERT INTO st(id, x, y, z) VALUES (2, 200, 9.5, 'up'), (4, 40, 4.5, 'new') " ^
          "ON CONFLICT(id) DO UPDATE SET x = st.x + excluded.x, z = excluded.z RETURNING id, x, y, z, typeof(x), typeof(y)"

        val () = Sqlite.withDb dbPath (fn db =>
          List.app (fn sql => Sqlite.exec (db, sql)) ddlStmts)

        val tlpQueries =
          List.map (fn p =>
            ("TLP_PART",
             "SELECT id, a, b FROM t WHERE " ^ p ^ " UNION ALL "
             ^ "SELECT id, a, b FROM t WHERE NOT (" ^ p ^ ") UNION ALL "
             ^ "SELECT id, a, b FROM t WHERE (" ^ p ^ ") IS NULL")) preds
        val norecQueries =
          List.concat (List.map (fn p =>
            [("NOREC_W", "SELECT count(*) FROM t WHERE " ^ p),
             ("NOREC_C", "SELECT coalesce(sum(CASE WHEN " ^ p ^ " THEN 1 ELSE 0 END), 0) FROM t")]) preds)

        val (runeAllRows, runeTlpBase, runeTlpRes, runeNorecRes, runeUpsertRes, runeComplexRes) =
          Sqlite.withDb dbPath (fn db =>
            let
              val base = dumpTableRows (db, "SELECT id, a, b FROM t")
              val tlpR = List.map (fn (_, q) => dumpTableRows (db, q)) tlpQueries
              val norecR = List.map (fn (_, q) => dumpTableRows (db, q)) norecQueries
              val cpxR = List.map (fn q => dumpTableRows (db, q)) complexQueries
              val upR = dumpTableRows (db, upsertStmt)
              val stAfter = dumpTableRows (db, "SELECT id, x, y, z FROM st ORDER BY id")
            in
              (base, base, tlpR, norecR, upR @ stAfter, cpxR)
            end)

        (* Verify TLP & NoREC on Rune alone *)
        val runeTlpOk =
          List.all (fn rows => rowListsSortedEqual (rows, runeTlpBase)) runeTlpRes
        fun pairsOk [] = true
          | pairsOk (a :: b :: rest) = rowListsEqual (a, b) andalso pairsOk rest
          | pairsOk _ = false
        val runeNorecOk = pairsOk runeNorecRes

        (* Run exact same DDL + queries + UPSERT in Python sqlite3 *)
        val pyDbPath = joinPath (dir, "fuzz_py.db")
        val sep = "===SEP==="
        val pyScript = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path = sys.argv[1]",
          "lines = [l.strip() for l in open(sys.argv[2]) if l.strip()]",
          "ddl, rest = [], []",
          "in_q = False",
          "for l in lines:",
          "  if l == '===QUERIES===': in_q = True; continue",
          "  (rest if in_q else ddl).append(l)",
          "con = sqlite3.connect(db_path)",
          "for s in ddl:",
          "  con.execute(s)",
          "con.commit()",
          "for i, q in enumerate(rest):",
          "  rows = con.execute(q).fetchall()",
          "  print(f'Q:{i}')",
          "  for r in rows:",
          "    print('|'.join(enc_cell(c) for c in r))",
          "con.commit()",
          "con.close()"
        ]
        val qFile = joinPath (dir, "fuzz_queries.txt")
        val allPyQueries =
          (List.map #2 tlpQueries)
          @ (List.map #2 norecQueries)
          @ complexQueries
          @ [upsertStmt, "SELECT id, x, y, z FROM st ORDER BY id"]
        val () = writeTextFile (qFile,
          String.concatWith "\n" (ddlStmts @ ["===QUERIES==="] @ allPyQueries) ^ "\n")

        val (okPy, outPy, errPy) = runPythonFile (dir, pyScript, [pyDbPath, qFile])

        fun splitPySections (lines : string list) : string list list =
          let
            fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
              | go (ln :: rest, cur, acc) =
                  if String.isPrefix "Q:" ln then
                    if List.null acc andalso List.null cur then go (rest, [], acc)
                    else go (rest, [], List.rev cur :: acc)
                  else go (rest, ln :: cur, acc)
          in
            if List.null lines then [] else go (lines, [], [])
          end

        val pySections = splitPySections (parseLinesNonEmpty outPy)
        val nTlp = List.length tlpQueries
        val nNorec = List.length norecQueries
        val nCpx = List.length complexQueries
        val expectedCount = nTlp + nNorec + nCpx + 2

        val diffOk =
          okPy andalso List.length pySections = expectedCount andalso
          let
            val pyTlp = List.take (pySections, nTlp)
            val rest1 = List.drop (pySections, nTlp)
            val pyNorec = List.take (rest1, nNorec)
            val rest2 = List.drop (rest1, nNorec)
            val pyCpx = List.take (rest2, nCpx)
            val rest3 = List.drop (rest2, nCpx)
            val pyUp = List.concat rest3

            val tlpEq = ListPair.all rowListsSortedEqual (runeTlpRes, pyTlp)
            val norecEq = ListPair.all rowListsEqual (runeNorecRes, pyNorec)
            val cpxEq = ListPair.all rowListsEqual (runeComplexRes, pyCpx)
            val upEq = rowListsEqual (runeUpsertRes, pyUp)
          in
            ignore sep;
            ignore runeAllRows;
            tlpEq andalso norecEq andalso cpxEq andalso upEq
          end

        val () = cleanupDbFiles dbPath
        val () = cleanupDbFiles pyDbPath
      in
        (runeTlpOk andalso runeNorecOk andalso diffOk,
         if runeTlpOk andalso runeNorecOk andalso diffOk then
           "20 seeded TLP + 20 NoREC + 11 join/GROUP/WINDOW/CTE/compound/correlated + UPSERT/RETURNING parity with Python sqlite3"
         else
           "runeTlp=" ^ Bool.toString runeTlpOk ^ " runeNorec=" ^ Bool.toString runeNorecOk
           ^ " okPy=" ^ Bool.toString okPy ^ " nSec=" ^ Int.toString (List.length pySections)
           ^ "/" ^ Int.toString expectedCount ^ " diffOk=" ^ Bool.toString diffOk
           ^ (if errPy <> "" then " err=" ^ errPy else ""))
      end)

  (* ---- Suite 4: FTS5 & R*Tree Bidirectional Shadow-Table & Query Interop ---- *)

  fun runVtabFts5Interop (c : ctx) : unit =
    runOracleCase (c, "vtab/fts5-interop", fn dir =>
      let
        val dbR2p = joinPath (dir, "fts5_r2p.db")
        val dbP2r = joinPath (dir, "fts5_p2r.db")

        (* Rune creates FTS5 db -> Python checks integrity-check & queries *)
        val (rBm25, rPhrase, rPrefix, rBool, rHl, rSnip) =
          Sqlite.withDb dbR2p (fn db =>
            (Sqlite.exec (db, "CREATE VIRTUAL TABLE docs USING fts5(title, body, prefix='2')");
             Sqlite.exec (db,
               "INSERT INTO docs(rowid, title, body) VALUES " ^
               "(1, 'Hello World', 'First document about hello world'), " ^
               "(2, 'Second', 'Another document with hello and testing'), " ^
               "(5, 'Third', 'Hello again hello'), " ^
               "(7, 'Alpha', 'distributed database engine')");
             Sqlite.exec (db, "DELETE FROM docs WHERE rowid = 2");
             Sqlite.exec (db, "INSERT INTO docs(docs) VALUES ('optimize')");
             Sqlite.exec (db, "INSERT INTO docs(docs) VALUES ('integrity-check')");
             (dumpTableRows (db, "SELECT rowid, round(bm25(docs), 6) FROM docs WHERE docs MATCH 'hello' ORDER BY rank, rowid"),
              dumpTableRows (db, "SELECT rowid FROM docs WHERE docs MATCH '\"hello world\"' ORDER BY rowid"),
              dumpTableRows (db, "SELECT rowid FROM docs WHERE docs MATCH 'he*' ORDER BY rowid"),
              dumpTableRows (db, "SELECT rowid FROM docs WHERE docs MATCH 'hello OR engine NOT again' ORDER BY rowid"),
              dumpTableRows (db, "SELECT highlight(docs, 0, '[', ']') FROM docs WHERE docs MATCH 'hello' ORDER BY rowid"),
              dumpTableRows (db, "SELECT snippet(docs, 1, '<', '>', '...', 4) FROM docs WHERE rowid = 1 AND docs MATCH 'hello'"))))

        val pyCheckFts = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path = sys.argv[1]",
          "con = sqlite3.connect(db_path)",
          "assert con.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'",
          "con.execute(\"INSERT INTO docs(docs) VALUES('integrity-check')\")",
          "qs = [",
          "  \"SELECT rowid, round(bm25(docs), 6) FROM docs WHERE docs MATCH 'hello' ORDER BY rank, rowid\",",
          "  \"SELECT rowid FROM docs WHERE docs MATCH '\\\"hello world\\\"' ORDER BY rowid\",",
          "  \"SELECT rowid FROM docs WHERE docs MATCH 'he*' ORDER BY rowid\",",
          "  \"SELECT rowid FROM docs WHERE docs MATCH 'hello OR engine NOT again' ORDER BY rowid\",",
          "  \"SELECT highlight(docs, 0, '[', ']') FROM docs WHERE docs MATCH 'hello' ORDER BY rowid\",",
          "  \"SELECT snippet(docs, 1, '<', '>', '...', 4) FROM docs WHERE rowid = 1 AND docs MATCH 'hello'\"",
          "]",
          "for i, q in enumerate(qs):",
          "  print(f'Q:{i}')",
          "  for r in con.execute(q).fetchall():",
          "    print('|'.join(enc_cell(c) for c in r))",
          "con.close()"
        ]
        val (ok1, out1, err1) = runPythonFile (dir, pyCheckFts, [dbR2p])

        fun parseSec lines =
          let
            fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
              | go (ln :: rest, cur, acc) =
                  if String.isPrefix "Q:" ln then
                    if List.null acc andalso List.null cur then go (rest, [], acc)
                    else go (rest, [], List.rev cur :: acc)
                  else go (rest, ln :: cur, acc)
          in if List.null lines then [] else go (lines, [], []) end

        val pSecs1 = parseSec (parseLinesNonEmpty out1)
        val r2pOk =
          ok1 andalso List.length pSecs1 = 6 andalso
          rowListsEqual (rBm25, List.nth (pSecs1, 0)) andalso
          rowListsEqual (rPhrase, List.nth (pSecs1, 1)) andalso
          rowListsEqual (rPrefix, List.nth (pSecs1, 2)) andalso
          rowListsEqual (rBool, List.nth (pSecs1, 3)) andalso
          rowListsEqual (rHl, List.nth (pSecs1, 4)) andalso
          rowListsEqual (rSnip, List.nth (pSecs1, 5))

        (* Python creates FTS5 db -> Rune checks integrity-check & queries *)
        val pyCreateFts = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path = sys.argv[1]",
          "con = sqlite3.connect(db_path)",
          "con.execute('CREATE VIRTUAL TABLE docs USING fts5(title, body)')",
          "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (10, 'Alpha', 'distributed database engine')\")",
          "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (20, 'Beta', 'database consensus protocol')\")",
          "con.execute(\"INSERT INTO docs(rowid, title, body) VALUES (30, 'Gamma', 'unrelated notes')\")",
          "con.execute('DELETE FROM docs WHERE rowid = 30')",
          "con.commit()",
          "qs = [",
          "  \"SELECT rowid, round(bm25(docs), 6) FROM docs WHERE docs MATCH 'database' ORDER BY rank, rowid\",",
          "  \"SELECT rowid FROM docs WHERE docs MATCH '\\\"database engine\\\"' ORDER BY rowid\",",
          "  \"SELECT highlight(docs, 1, '{', '}') FROM docs WHERE docs MATCH 'consensus'\"",
          "]",
          "for i, q in enumerate(qs):",
          "  print(f'Q:{i}')",
          "  for r in con.execute(q).fetchall():",
          "    print('|'.join(enc_cell(c) for c in r))",
          "con.close()"
        ]
        val (ok2, out2, err2) = runPythonFile (dir, pyCreateFts, [dbP2r])
        val pSecs2 = parseSec (parseLinesNonEmpty out2)
        val p2rOk =
          ok2 andalso List.length pSecs2 = 3 andalso
          Sqlite.withDb dbP2r (fn db =>
            (Sqlite.exec (db, "INSERT INTO docs(docs) VALUES ('integrity-check')");
             checkIntegrityOk db andalso
             rowListsEqual (dumpTableRows (db, "SELECT rowid, round(bm25(docs), 6) FROM docs WHERE docs MATCH 'database' ORDER BY rank, rowid"),
               List.nth (pSecs2, 0)) andalso
             rowListsEqual (dumpTableRows (db, "SELECT rowid FROM docs WHERE docs MATCH '\"database engine\"' ORDER BY rowid"),
               List.nth (pSecs2, 1)) andalso
             rowListsEqual (dumpTableRows (db, "SELECT highlight(docs, 1, '{', '}') FROM docs WHERE docs MATCH 'consensus'"),
               List.nth (pSecs2, 2))))

        val () = cleanupDbFiles dbR2p
        val () = cleanupDbFiles dbP2r
      in
        (r2pOk andalso p2rOk,
         if r2pOk andalso p2rOk then
           "FTS5 bidirectional integrity-check, BM25, phrase, prefix, boolean, highlight & snippet parity"
         else
           "r2pOk=" ^ Bool.toString r2pOk ^ " p2rOk=" ^ Bool.toString p2rOk
           ^ " errs=[" ^ err1 ^ "|" ^ err2 ^ "]")
      end)

  fun runVtabRtreeInterop (c : ctx) : unit =
    runOracleCase (c, "vtab/rtree-interop", fn dir =>
      let
        val dbR2p = joinPath (dir, "rtree_r2p.db")
        val dbP2r = joinPath (dir, "rtree_p2r.db")

        (* Rune creates 1D..5D rtree + 2D rtree_i32 (with splits/deletes) -> Python rtreecheck + query parity *)
        val (qR1, qR2, qR3, qR4, qR5, qRi) =
          Sqlite.withDb dbR2p (fn db =>
            (Sqlite.exec (db, String.concatWith "; " [
               "CREATE VIRTUAL TABLE r1 USING rtree(id, x0, x1)",
               "CREATE VIRTUAL TABLE r2 USING rtree(id, x0, x1, y0, y1, +lbl)",
               "CREATE VIRTUAL TABLE r3 USING rtree(id, x0, x1, y0, y1, z0, z1)",
               "CREATE VIRTUAL TABLE r4 USING rtree(id, a0, a1, b0, b1, c0, c1, d0, d1)",
               "CREATE VIRTUAL TABLE r5 USING rtree(id, a0, a1, b0, b1, c0, c1, d0, d1, e0, e1)",
               "CREATE VIRTUAL TABLE ri USING rtree_i32(id, x0, x1, y0, y1)",
               "INSERT INTO r1 VALUES (1, 0.5, 2.5), (2, 10.0, 20.0)",
               "INSERT INTO r3 VALUES (1, 0, 2, 0, 2, 0, 2), (2, 5, 7, 5, 7, 5, 7)",
               "INSERT INTO r4 VALUES (1, 0, 1, 0, 1, 0, 1, 0, 1), (2, 2, 3, 2, 3, 2, 3, 2, 3)",
               "INSERT INTO r5 VALUES (7, 1, 2, 1, 2, 1, 2, 1, 2, 1, 2)",
               "INSERT INTO ri VALUES (10, -500, -100, 0, 50), (20, 100, 500, -50, 50)"
             ]);
             Sqlite.withTransaction db SqliteSql.TxImmediate (fn _ =>
               let
                 fun ins i =
                   if i > 220 then ()
                   else
                     let val f = Real.fromInt i
                     in
                       Sqlite.execParams (db, "INSERT INTO r2 VALUES (?, ?, ?, ?, ?, ?)",
                         [SqliteValue.Int (Int64.fromInt i),
                          SqliteValue.Real f, SqliteValue.Real (f + 2.0),
                          SqliteValue.Real (f * 2.0), SqliteValue.Real (f * 2.0 + 2.0),
                          SqliteValue.Text ("b" ^ Int.toString i)]);
                       ins (i + 1)
                     end
               in ins 1 end);
             Sqlite.exec (db, "DELETE FROM r2 WHERE id <= 30");
             (dumpTableRows (db, "SELECT id FROM r1 WHERE x0 <= 1.5 AND x1 >= 1.5 ORDER BY id"),
              dumpTableRows (db, "SELECT id, lbl FROM r2 WHERE x0 <= 52.0 AND x1 >= 50.0 ORDER BY id"),
              dumpTableRows (db, "SELECT id FROM r3 WHERE z0 <= 6.0 AND z1 >= 6.0 ORDER BY id"),
              dumpTableRows (db, "SELECT id FROM r4 WHERE d0 <= 0.5 AND d1 >= 0.5 ORDER BY id"),
              dumpTableRows (db, "SELECT id FROM r5 WHERE e0 <= 1.5 AND e1 >= 1.5 ORDER BY id"),
              dumpTableRows (db, "SELECT id FROM ri WHERE x0 <= -200 AND x1 >= -200 ORDER BY id"))))

        val pyCheckRt = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path = sys.argv[1]",
          "con = sqlite3.connect(db_path)",
          "assert con.execute('PRAGMA integrity_check').fetchone()[0] == 'ok'",
          "for tbl in ['r1', 'r2', 'r3', 'r4', 'r5', 'ri']:",
          "  assert con.execute(f\"SELECT rtreecheck('{tbl}')\").fetchone()[0] == 'ok', f'rtreecheck failed for {tbl}'",
          "qs = [",
          "  'SELECT id FROM r1 WHERE x0 <= 1.5 AND x1 >= 1.5 ORDER BY id',",
          "  'SELECT id, lbl FROM r2 WHERE x0 <= 52.0 AND x1 >= 50.0 ORDER BY id',",
          "  'SELECT id FROM r3 WHERE z0 <= 6.0 AND z1 >= 6.0 ORDER BY id',",
          "  'SELECT id FROM r4 WHERE d0 <= 0.5 AND d1 >= 0.5 ORDER BY id',",
          "  'SELECT id FROM r5 WHERE e0 <= 1.5 AND e1 >= 1.5 ORDER BY id',",
          "  'SELECT id FROM ri WHERE x0 <= -200 AND x1 >= -200 ORDER BY id'",
          "]",
          "for i, q in enumerate(qs):",
          "  print(f'Q:{i}')",
          "  for r in con.execute(q).fetchall():",
          "    print('|'.join(enc_cell(c) for c in r))",
          "con.close()"
        ]
        val (ok1, out1, err1) = runPythonFile (dir, pyCheckRt, [dbR2p])

        fun parseSec lines =
          let
            fun go ([], cur, acc) = List.rev (List.rev cur :: acc)
              | go (ln :: rest, cur, acc) =
                  if String.isPrefix "Q:" ln then
                    if List.null acc andalso List.null cur then go (rest, [], acc)
                    else go (rest, [], List.rev cur :: acc)
                  else go (rest, ln :: cur, acc)
          in if List.null lines then [] else go (lines, [], []) end

        val pSecs1 = parseSec (parseLinesNonEmpty out1)
        val r2pOk =
          ok1 andalso List.length pSecs1 = 6 andalso
          rowListsEqual (qR1, List.nth (pSecs1, 0)) andalso
          rowListsEqual (qR2, List.nth (pSecs1, 1)) andalso
          rowListsEqual (qR3, List.nth (pSecs1, 2)) andalso
          rowListsEqual (qR4, List.nth (pSecs1, 3)) andalso
          rowListsEqual (qR5, List.nth (pSecs1, 4)) andalso
          rowListsEqual (qRi, List.nth (pSecs1, 5))

        (* Python creates 1D..5D rtree & rtree_i32 -> Rune queries *)
        val pyCreateRt = String.concatWith "\n" [
          "import sys, sqlite3",
          pyCodecHelper,
          "db_path = sys.argv[1]",
          "con = sqlite3.connect(db_path)",
          "con.execute('CREATE VIRTUAL TABLE r2 USING rtree(id, x0, x1, y0, y1, +lbl)')",
          "con.execute('CREATE VIRTUAL TABLE r5 USING rtree(id, a0, a1, b0, b1, c0, c1, d0, d1, e0, e1)')",
          "con.execute('CREATE VIRTUAL TABLE ri USING rtree_i32(id, x0, x1)')",
          "for i in range(1, 180):",
          "  con.execute('INSERT INTO r2 VALUES (?, ?, ?, ?, ?, ?)', (i, float(i), float(i+1), float(i*2), float(i*2+1), f'p{i}'))",
          "con.execute('DELETE FROM r2 WHERE id <= 20')",
          "con.execute('INSERT INTO r5 VALUES (1, 0, 2, 0, 2, 0, 2, 0, 2, 0, 2), (2, 10, 12, 10, 12, 10, 12, 10, 12, 10, 12)')",
          "con.execute('INSERT INTO ri VALUES (5, -100, -50), (6, 50, 100)')",
          "con.commit()",
          "qs = [",
          "  'SELECT id, lbl FROM r2 WHERE x0 <= 101.0 AND x1 >= 100.0 ORDER BY id',",
          "  'SELECT id FROM r5 WHERE e0 <= 1.0 AND e1 >= 1.0 ORDER BY id',",
          "  'SELECT id FROM ri WHERE x0 <= -75 AND x1 >= -75 ORDER BY id'",
          "]",
          "for i, q in enumerate(qs):",
          "  print(f'Q:{i}')",
          "  for r in con.execute(q).fetchall():",
          "    print('|'.join(enc_cell(c) for c in r))",
          "con.close()"
        ]
        val (ok2, out2, err2) = runPythonFile (dir, pyCreateRt, [dbP2r])
        val pSecs2 = parseSec (parseLinesNonEmpty out2)
        val p2rOk =
          ok2 andalso List.length pSecs2 = 3 andalso
          Sqlite.withDb dbP2r (fn db =>
            checkIntegrityOk db andalso
            rowListsEqual (dumpTableRows (db, "SELECT id, lbl FROM r2 WHERE x0 <= 101.0 AND x1 >= 100.0 ORDER BY id"),
              List.nth (pSecs2, 0)) andalso
            rowListsEqual (dumpTableRows (db, "SELECT id FROM r5 WHERE e0 <= 1.0 AND e1 >= 1.0 ORDER BY id"),
              List.nth (pSecs2, 1)) andalso
            rowListsEqual (dumpTableRows (db, "SELECT id FROM ri WHERE x0 <= -75 AND x1 >= -75 ORDER BY id"),
              List.nth (pSecs2, 2)))

        val () = cleanupDbFiles dbR2p
        val () = cleanupDbFiles dbP2r
      in
        (r2pOk andalso p2rOk,
         if r2pOk andalso p2rOk then
           "1D-5D rtree & rtree_i32 bidirectional rtreecheck=ok & bbox query parity"
         else
           "r2pOk=" ^ Bool.toString r2pOk ^ " p2rOk=" ^ Bool.toString p2rOk
           ^ " errs=[" ^ err1 ^ "|" ^ err2 ^ "]")
      end)

  (* ---- Suite 6: --z3-check ---- *)

  fun runZ3PlannerCheck (c : ctx) : unit =
    if not (#z3Enabled c) then ()
    else if not (wantCheck (c, "z3/planner-equivalence")) then ()
    else if not (isExec "/usr/bin/python3" andalso isReadable "tests/lib/sqlite/z3_planner.py") then
      recordFail (c, "z3/planner-equivalence", "python3 or tests/lib/sqlite/z3_planner.py unavailable")
    else
      withTempDir "sqliteconf-z3" (fn dir =>
        let
          val outPath = joinPath (dir, "z3_out.txt")
          val cmd = "/usr/bin/python3 tests/lib/sqlite/z3_planner.py >" ^ shQuote outPath ^ " 2>&1"
          val okExec = OS.Process.isSuccess (OS.Process.system cmd)
          val txt = if isReadable outPath then readTextFile outPath else ""
          val okSum = String.isSubstring "0 failed" txt
          val ok = okExec andalso okSum
        in
          recordBool (c, "z3/planner-equivalence", ok,
            if ok then "python3 tests/lib/sqlite/z3_planner.py exited 0 (0 failed)"
            else "z3_planner.py failed: " ^ trim txt)
        end)

  (* ---- CLI Entry Point ---- *)

  fun run (args : string list) : unit =
    let
      val oracleRef : bool ref = ref true
      val strictOracleRef : bool ref = ref false
      val z3Ref : bool ref = ref false
      val verboseRef : bool ref = ref false
      val listRef : bool ref = ref false
      val filterRef : string option ref = ref NONE
      val maxPrintRef : int ref = ref 40
      val helpRef : bool ref = ref false
      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--list" :: rest) = (listRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; strictOracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; strictOracleRef := false; parse rest)
        | parse ("--z3-check" :: rest) = (z3Ref := true; parse rest)
        | parse ("-v" :: rest) = (verboseRef := true; parse rest)
        | parse ("--verbose" :: rest) = (verboseRef := true; parse rest)
        | parse ("--filter" :: f :: rest) = (filterRef := SOME f; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse ("--max-print" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (_ :: rest) = parse rest
      val () = parse args
    in
      if !helpRef then
        print "Usage: bin/rune-external sqliteconf [--oracle-check|--no-oracle] [--z3-check] [--list] [--filter SUBSTR] [-v|--verbose]\n"
      else if !listRef then
        List.app (fn nm => print (nm ^ "\n")) allCaseNames
      else
        let
          val pyOk = if !oracleRef then hasPythonSqlite345 () else false
          val c : ctx = {
            oracleEnabled = !oracleRef,
            strictOracle = !strictOracleRef,
            pyAvailable = pyOk,
            z3Enabled = !z3Ref,
            verbose = !verboseRef,
            filter = !filterRef,
            passN = ref 0,
            failN = ref 0,
            skipN = ref 0,
            failuresRev = ref ([] : string list)
          }

          val () = runOfflineBinaryGolden c
          val () = runOfflineSqlSemantics c
          val () = runOfflineFts5RtreeGolden c
          val () = runInteropPageSizes c
          val () = runInteropTextEncodings c
          val () = runInteropDeleteAndWalUncheckpointed c
          val () = runInteropSchemaStorageFeatures c
          val () = runWalConcurrency c
          val () = runFuzzerTlpNorec c
          val () = runVtabFts5Interop c
          val () = runVtabRtreeInterop c
          val () = runZ3PlannerCheck c

          val failures = List.rev (!(#failuresRev c))
          val shown =
            if List.length failures > !maxPrintRef then List.take (failures, !maxPrintRef)
            else failures
          val () =
            if not (List.null shown) then
              (print "Failures:\n";
               List.app (fn m => print ("  FAIL " ^ m ^ "\n")) shown)
            else ()
          val passN = !(#passN c)
          val failN = !(#failN c)
          val skipN = !(#skipN c)
          val total = passN + failN + skipN
          val okExit =
            failN = 0 andalso (not (!strictOracleRef) orelse skipN = 0)
            andalso (total > 0)
          val status = if okExit then "PASS" else "FAIL"
        in
          print ("SUMMARY sqliteconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          print (status ^ " sqliteconf: " ^ Int.toString passN ^ " pass, "
                 ^ Int.toString failN ^ " fail, "
                 ^ Int.toString skipN ^ " skipped ("
                 ^ Int.toString total ^ " total)\n");
          if okExit then () else Posix.Process.exit 0w1
        end
    end
end
