(* Standalone Rune-only example: ACID Double-Entry Ledger over WAL, STRICT
   tables, FOREIGN KEY enforcement, nested savepoints, concurrent snapshot-isolated
   reader verification, online backup via Sqlite.backupTo, and PRAGMA integrity_check.
   Supports optional --out DIR (or --out=DIR) and -h/--help. *)
structure LedgerAndWalExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("ledger_and_wal failed: " ^ msg)

  fun cleanupFiles (dbPath : string) : unit =
    List.app (fn suf =>
      let val p = dbPath ^ suf
      in OS.FileSys.remove p handle OS.SysErr _ => ()
      end) ["", "-journal", "-wal", "-shm", "-subjournal"]

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm))
                     handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg ^ " (use --out DIR or --help)")
    in
      loop (args, NONE)
    end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withOutputDir (outOpt : string option, f : string -> 'a) : 'a =
    case outOpt of
      NONE => withTempDir f
    | SOME dir => (ensureDir dir; f dir)

  fun postTransfer (db : Sqlite.db, fromId : int, toId : int, cents : Int64.int, memo : string) : unit =
    Sqlite.withSavepoint db "transfer_sp" (fn d =>
      let
        val () = Sqlite.execParams (d, "INSERT INTO journal_entries(memo) VALUES (?)", [SqliteValue.Text memo])
        val txId = Sqlite.lastInsertRowid d
        val () = Sqlite.execParams (d,
          "INSERT INTO postings(tx_id, account_id, side, amount_cents) VALUES (?, ?, 'C', ?)",
          [SqliteValue.Int txId, SqliteValue.Int (Int64.fromInt fromId), SqliteValue.Int cents])
        val () = Sqlite.execParams (d,
          "INSERT INTO postings(tx_id, account_id, side, amount_cents) VALUES (?, ?, 'D', ?)",
          [SqliteValue.Int txId, SqliteValue.Int (Int64.fromInt toId), SqliteValue.Int cents])
        val balRow = Option.valOf (Sqlite.queryOne (d,
          "SELECT balance_cents FROM account_balances WHERE id = ?",
          [SqliteValue.Int (Int64.fromInt fromId)]))
        val newBal = Sqlite.colInt64 (balRow, 0)
      in
        if newBal < (0 : Int64.int) andalso fromId <> 100 then
          raise Fail ("insufficient funds on account " ^ Int.toString fromId)
        else ()
      end)

  fun runExample (outOpt : string option) : unit =
    withOutputDir (outOpt, fn dir =>
      let
        val mainDbPath = OS.Path.concat (dir, "ledger_main.db")
        val backupDbPath = OS.Path.concat (dir, "ledger_backup.db")
        val reportPath = OS.Path.concat (dir, "ledger_report.txt")
        val () = cleanupFiles mainDbPath
        val () = cleanupFiles backupDbPath

        val () = Sqlite.withDb mainDbPath (fn db =>
          let
            val () = Sqlite.exec (db,
              "PRAGMA journal_mode = WAL;" ^
              "PRAGMA synchronous = FULL;" ^
              "PRAGMA foreign_keys = ON;")
            val jm = Sqlite.colText (Option.valOf (Sqlite.queryOne (db, "PRAGMA journal_mode", [])), 0)
            val () = need (jm = "wal", "expected WAL journal_mode")

            val () = Sqlite.exec (db,
              "CREATE TABLE accounts(" ^
              "  id INTEGER PRIMARY KEY," ^
              "  code TEXT NOT NULL UNIQUE," ^
              "  kind TEXT NOT NULL CHECK (kind IN ('ASSET', 'LIABILITY', 'EQUITY'))" ^
              ") STRICT;" ^
              "CREATE TABLE journal_entries(" ^
              "  id INTEGER PRIMARY KEY AUTOINCREMENT," ^
              "  memo TEXT NOT NULL," ^
              "  created_at TEXT NOT NULL DEFAULT (datetime('2026-12-10T09:00:00'))" ^
              ") STRICT;" ^
              "CREATE TABLE postings(" ^
              "  id INTEGER PRIMARY KEY AUTOINCREMENT," ^
              "  tx_id INTEGER NOT NULL REFERENCES journal_entries(id) ON DELETE CASCADE," ^
              "  account_id INTEGER NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT," ^
              "  side TEXT NOT NULL CHECK (side IN ('D', 'C'))," ^
              "  amount_cents INTEGER NOT NULL CHECK (amount_cents > 0)" ^
              ") STRICT;" ^
              "CREATE INDEX idx_postings_acct ON postings(account_id, side);" ^
              "CREATE VIEW account_balances AS " ^
              "  SELECT a.id AS id, a.code AS code, a.kind AS kind, " ^
              "    coalesce(sum(CASE WHEN p.side = 'D' THEN p.amount_cents ELSE -p.amount_cents END), 0) AS balance_cents " ^
              "  FROM accounts a LEFT JOIN postings p ON p.account_id = a.id " ^
              "  GROUP BY a.id, a.code, a.kind;")

            val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn d =>
              (Sqlite.exec (d,
                 "INSERT INTO accounts(id, code, kind) VALUES " ^
                 "(100, 'EQUITY:OPENING', 'EQUITY'), " ^
                 "(200, 'CASH:TREASURY', 'ASSET'), " ^
                 "(300, 'CASH:OPERATING', 'ASSET'), " ^
                 "(400, 'AP:VENDORS', 'LIABILITY')");
               postTransfer (d, 100, 200, 500000, "Initial capitalization");
               postTransfer (d, 200, 300, 125000, "Fund operating account")))

            (* Checkpoint schema & initial seed so concurrent WAL readers see WAL header version 2 *)
            val _ = Sqlite.query (db, "PRAGMA wal_checkpoint(TRUNCATE)", [])

            (* Concurrent WAL reader holds an active snapshot while writer commits *)
            val () = Sqlite.withDb mainDbPath (fn reader =>
              let
                val () = Sqlite.withStmt (reader,
                  "SELECT id, balance_cents FROM account_balances ORDER BY id") (fn st =>
                  let
                    val r1 = Option.valOf (Sqlite.step st) (* id=100 *)
                    val r2 = Option.valOf (Sqlite.step st) (* id=200 *)
                    val () = need (Sqlite.colInt64 (r1, 0) = (100 : Int64.int) andalso
                                   Sqlite.colInt64 (r2, 1) = (375000 : Int64.int),
                                   "expected initial treasury balance 375000")

                    (* Writer transfers 40000 and tries an overdraft transfer rolled back by savepoint *)
                    val () = Sqlite.withTransaction db SqliteSql.TxImmediate (fn d =>
                      let
                        val () = postTransfer (d, 300, 400, 40000, "Pay vendor invoice #42")
                        val overdraftRejected =
                          (postTransfer (d, 300, 400, 999999, "Overdraft attempt"); false)
                          handle Fail _ => true
                        val () = need (overdraftRejected, "overdraft savepoint must roll back")
                        val fkBlocked =
                          (Sqlite.exec (d, "DELETE FROM accounts WHERE id = 300"); false)
                          handle Sqlite.SqliteError {code = Sqlite.ErrConstraint, ...} => true
                        val () = need (fkBlocked, "FOREIGN KEY ON DELETE RESTRICT must block referenced delete")
                      in () end)

                    (* Reader's open statement snapshot remains isolated at pre-commit 125000 *)
                    val r3 = Option.valOf (Sqlite.step st) (* id=300 *)
                    val () = need (Sqlite.colInt64 (r3, 0) = (300 : Int64.int) andalso
                                   Sqlite.colInt64 (r3, 1) = (125000 : Int64.int),
                                   "WAL snapshot isolation violated")
                  in () end)

                val snapAfter = Sqlite.colInt64 (Option.valOf (Sqlite.queryOne (reader,
                  "SELECT balance_cents FROM account_balances WHERE id = 300", [])), 0)
                val () = need (snapAfter = (85000 : Int64.int), "post-commit operating balance mismatch")
              in () end)

            (* Double-entry zero-sum invariant *)
            val netSum = Sqlite.colInt64 (Option.valOf (Sqlite.queryOne (db,
              "SELECT sum(balance_cents) FROM account_balances", [])), 0)
            val () = need (netSum = (0 : Int64.int), "double-entry trial balance must sum to 0")

            (* Online stepped backup while DB is open *)
            val () = Sqlite.withDb backupDbPath (fn dst =>
              Sqlite.backupTo {src = db, dest = dst, pagesPerStep = 2})
            val () = ignore (Sqlite.query (db, "PRAGMA wal_checkpoint(TRUNCATE)", []))
          in () end)

        (* Verify backup DB integrity, foreign keys, and balances *)
        val (summaryLines, icMain, icBackup) =
          let
            val icM = Sqlite.withDb mainDbPath (fn d =>
              Sqlite.colText (Option.valOf (Sqlite.queryOne (d, "PRAGMA integrity_check", [])), 0))
            val (icB, fkLen, rows) = Sqlite.withDb backupDbPath (fn d =>
              let
                val ic = Sqlite.colText (Option.valOf (Sqlite.queryOne (d, "PRAGMA integrity_check", [])), 0)
                val fks = Sqlite.query (d, "PRAGMA foreign_key_check", [])
                val rs = Sqlite.query (d, "SELECT id, code, kind, balance_cents FROM account_balances ORDER BY id", [])
                val formatted = List.map (fn r =>
                  Int64.toString (Sqlite.colInt64 (r, 0)) ^ " | " ^
                  Sqlite.colText (r, 1) ^ " | " ^
                  Sqlite.colText (r, 2) ^ " | " ^
                  Int64.toString (Sqlite.colInt64 (r, 3))) rs
              in
                (ic, List.length fks, formatted)
              end)
            val () = need (icM = "ok" andalso icB = "ok" andalso fkLen = 0, "integrity or FK check failed")
          in
            (rows, icM, icB)
          end

        val reportText =
          "Double-Entry Ledger (WAL + STRICT + FOREIGN KEY + Online Backup)\n" ^
          "  main_integrity=" ^ icMain ^ " backup_integrity=" ^ icBackup ^ "\n" ^
          String.concat (List.map (fn l => "  " ^ l ^ "\n") summaryLines)
        val () = writeText (reportPath, reportText)
        val () = print reportText

        val () =
          case outOpt of
            NONE => (cleanupFiles mainDbPath; cleanupFiles backupDbPath)
          | SOME d =>
              print ("  saved: " ^ d ^ " (ledger_main.db, ledger_backup.db, ledger_report.txt)\n")
      in
        ()
      end)

  fun main () : unit =
    (case parseArgs (CommandLine.arguments ()) of
       Help => print "Usage: ledger_and_wal [--out DIR]\n"
     | Run outOpt => runExample outOpt)
    handle Sqlite.SqliteError info =>
      raise Fail ("SqliteError: " ^ #message info)
end

val () = LedgerAndWalExample.main ()
