(* file: lib/sqlite/sqlite_pragma.sml *)
(* Internal PRAGMA suite implementing all 32 SQLite 3.45 PRAGMAs listed in
   docs/plans/lib/sqlite.md (database headers, pager/WAL controls, schema
   introspection, foreign-key checks, and B-tree integrity checks). *)
structure SqlitePragma =
struct
  structure S = SqliteSchemaInternal
  structure Q = SqliteSql
  structure D = SqliteDml

  exception PragmaError of string

  type pragma_result =
    {colNames : string list,
     rows : SqliteValue.value vector list}

  val norm = SqliteUtil.norm

  fun mapIdx (f : int * 'a -> 'b) (xs : 'a list) : 'b list =
    let
      fun go (_, [], acc) = List.rev acc
        | go (i, x :: rest, acc) = go (i + 1, rest, f (i, x) :: acc)
    in
      go (0, xs, [])
    end

  fun emptyResult () : pragma_result = {colNames = [], rows = []}

  fun singleValResult (colName : string, v : SqliteValue.value) : pragma_result =
    {colNames = [colName], rows = [Vector.fromList [v]]}

  fun parseBoolArg (pv : Q.pragma_value) : bool =
    case pv of
      Q.PragmaLiteral (SqliteValue.Int n) => n <> 0
    | Q.PragmaLiteral (SqliteValue.Real r) => not (Real.== (r, 0.0))
    | Q.PragmaLiteral (SqliteValue.Text s) =>
        let val u = Ascii.toUpper (Ascii.trim s)
        in
          if u = "1" orelse u = "ON" orelse u = "TRUE" orelse u = "YES" then true
          else if u = "0" orelse u = "OFF" orelse u = "FALSE" orelse u = "NO" then false
          else raise PragmaError ("invalid boolean pragma argument: " ^ s)
        end
    | Q.PragmaIdent s =>
        let val u = Ascii.toUpper (Ascii.trim s)
        in
          if u = "ON" orelse u = "TRUE" orelse u = "YES" then true
          else if u = "OFF" orelse u = "FALSE" orelse u = "NO" then false
          else raise PragmaError ("invalid boolean pragma argument: " ^ s)
        end
    | _ => raise PragmaError "invalid boolean pragma argument"

  fun parseSignedInt64 (raw : string) : Int64.int =
    let
      val s = Ascii.trim raw
      val n = String.size s
    in
      if n = 0 then raise PragmaError ("invalid integer pragma argument: " ^ raw)
      else
        let
          val c0 = String.sub (s, 0)
          val (neg, start) =
            if c0 = #"-" then (true, 1)
            else if c0 = #"+" then (false, 1)
            else (false, 0)
          fun allDigits i =
            if i >= n then true
            else Char.isDigit (String.sub (s, i)) andalso allDigits (i + 1)
        in
          if start >= n orelse not (allDigits start) then
            raise PragmaError ("invalid integer pragma argument: " ^ raw)
          else
            let
              val body = String.extract (s, start, NONE)
              val smlStr = if neg then "~" ^ body else body
            in
              case (Int64.fromString smlStr
                    handle Overflow =>
                      raise PragmaError "pragma integer argument out of range") of
                SOME v => v
              | NONE => raise PragmaError ("invalid integer pragma argument: " ^ raw)
            end
        end
    end

  fun parseIntArg (pv : Q.pragma_value) : Int64.int =
    case pv of
      Q.PragmaLiteral (SqliteValue.Int n) => n
    | Q.PragmaLiteral (SqliteValue.Real r) =>
        (Int64.fromLarge (Real.toLargeInt IEEEReal.TO_ZERO r)
         handle Overflow => raise PragmaError "pragma integer argument out of range"
              | Domain => raise PragmaError "invalid integer pragma argument")
    | Q.PragmaLiteral (SqliteValue.Text s) => parseSignedInt64 s
    | Q.PragmaIdent s => parseSignedInt64 s
    | _ => raise PragmaError "invalid integer pragma argument"

  fun toPragmaInt32 (n : Int64.int) : Int32.int =
    if n < ~2147483648 orelse n > 2147483647 then 0
    else Int32.fromLarge (Int64.toLarge n)

  fun toPragmaWord32 (n : Int64.int) : Word32.word =
    if n < ~2147483648 orelse n > 2147483647 then 0w0
    else Word32.fromLargeInt (Int64.toLarge n)

  fun int64ToInt (n : Int64.int) : int =
    Int64.toInt n
    handle Overflow => raise PragmaError "pragma integer argument out of range"

  fun parseIntArgToInt (pv : Q.pragma_value) : int =
    int64ToInt (parseIntArg pv)

  fun parseTextArg (pv : Q.pragma_value) : string =
    case pv of
      Q.PragmaIdent s => s
    | Q.PragmaLiteral (SqliteValue.Text s) => s
    | Q.PragmaLiteral v => SqliteValue.toText v

  fun resolvePragmaDb (st : D.db_state, schemaOpt : string option) : D.db_entry =
    case schemaOpt of
      NONE => #main st
    | SOME s =>
        if norm s = "temp" then D.getOrCreateTempDb st
        else
          case D.findDbEntry (st, s) of
            SOME d => d
          | NONE => raise PragmaError ("no such database: " ^ s)

  fun findTableAcross (st : D.db_state, schemaOpt : string option, tblName : string)
      : (D.db_entry * S.table_info) option =
    case schemaOpt of
      SOME _ =>
        let
          val d = resolvePragmaDb (st, schemaOpt)
          val cat = D.refreshEntryCatalog d
        in
          Option.map (fn t => (d, t)) (S.findTable (cat, tblName))
        end
    | NONE =>
        let
          fun search [] = NONE
            | search (d :: rest) =
                let val cat = D.refreshEntryCatalog d
                in
                  case S.findTable (cat, tblName) of
                    SOME t => SOME (d, t)
                  | NONE => search rest
                end
        in
          search (D.searchOrderEntries st)
        end

  fun findIndexAcross (st : D.db_state, schemaOpt : string option, idxName : string)
      : (D.db_entry * S.index_info * S.table_info) option =
    case schemaOpt of
      SOME _ =>
        let
          val d = resolvePragmaDb (st, schemaOpt)
          val cat = D.refreshEntryCatalog d
        in
          case S.findIndex (cat, idxName) of
            NONE => NONE
          | SOME ix =>
              Option.map (fn t => (d, ix, t)) (S.findTable (cat, #tableName ix))
        end
    | NONE =>
        let
          fun search [] = NONE
            | search (d :: rest) =
                let val cat = D.refreshEntryCatalog d
                in
                  case S.findIndex (cat, idxName) of
                    SOME ix =>
                      (case S.findTable (cat, #tableName ix) of
                         SOME t => SOME (d, ix, t)
                       | NONE => search rest)
                  | NONE => search rest
                end
        in
          search (D.searchOrderEntries st)
        end

  fun journalModeName (m : SqlitePager.journal_mode) : string =
    case m of
      SqlitePager.JournalDelete => "delete"
    | SqlitePager.JournalTruncate => "truncate"
    | SqlitePager.JournalPersist => "persist"
    | SqlitePager.JournalMemory => "memory"
    | SqlitePager.JournalWal => "wal"
    | SqlitePager.JournalOff => "off"

  fun parseJournalMode (s : string) : SqlitePager.journal_mode option =
    case Ascii.toUpper (Ascii.trim s) of
      "DELETE" => SOME SqlitePager.JournalDelete
    | "TRUNCATE" => SOME SqlitePager.JournalTruncate
    | "PERSIST" => SOME SqlitePager.JournalPersist
    | "MEMORY" => SOME SqlitePager.JournalMemory
    | "WAL" => SOME SqlitePager.JournalWal
    | "OFF" => SOME SqlitePager.JournalOff
    | _ => NONE

  fun syncToInt (s : SqlitePager.synchronous) : Int64.int =
    case s of
      SqlitePager.SyncOff => 0
    | SqlitePager.SyncNormal => 1
    | SqlitePager.SyncFull => 2
    | SqlitePager.SyncExtra => 3

  fun parseSynchronous (pv : Q.pragma_value) : SqlitePager.synchronous =
    case pv of
      Q.PragmaLiteral (SqliteValue.Int 0) => SqlitePager.SyncOff
    | Q.PragmaLiteral (SqliteValue.Int 1) => SqlitePager.SyncNormal
    | Q.PragmaLiteral (SqliteValue.Int 2) => SqlitePager.SyncFull
    | Q.PragmaLiteral (SqliteValue.Int 3) => SqlitePager.SyncExtra
    | _ =>
        case Ascii.toUpper (Ascii.trim (parseTextArg pv)) of
          "OFF" => SqlitePager.SyncOff
        | "0" => SqlitePager.SyncOff
        | "NORMAL" => SqlitePager.SyncNormal
        | "1" => SqlitePager.SyncNormal
        | "FULL" => SqlitePager.SyncFull
        | "2" => SqlitePager.SyncFull
        | "EXTRA" => SqlitePager.SyncExtra
        | "3" => SqlitePager.SyncExtra
        | other => raise PragmaError ("invalid synchronous mode: " ^ other)

  fun fkActionText (a : Q.fk_action) : string =
    case a of
      Q.FkNoAction => "NO ACTION"
    | Q.FkRestrict => "RESTRICT"
    | Q.FkSetNull => "SET NULL"
    | Q.FkSetDefault => "SET DEFAULT"
    | Q.FkCascade => "CASCADE"

  fun encodingName (e : SqliteValue.text_encoding) : string =
    case e of
      SqliteValue.Utf8 => "UTF-8"
    | SqliteValue.Utf16Le => "UTF-16le"
    | SqliteValue.Utf16Be => "UTF-16be"

  fun isFreshEmptyDb (p : SqlitePager.pager) : bool =
    S.withReadTx (p, fn () =>
      let val n = SqlitePager.pageCount p
      in
        if n = 0w0 then true
        else if n > 0w1 then false
        else
          let
            val pg1 = SqlitePager.getPage (p, 0w1)
            val bh = SqliteFormat.decodePageHeader (pg1, SqliteFormat.headerSize)
          in
            #cellCount bh = 0
          end
          handle SqliteFormat.FormatError _ => true
      end)

  fun updateDbHeader (st : D.db_state, d : D.db_entry,
                      f : SqliteFormat.db_header -> SqliteFormat.db_header) : unit =
    let
      val p = #pager d
      val wasWrite = SqlitePagerInternal.inWrite p
      val () = if not wasWrite then D.ensureDbWrite (st, d) else ()
      val () =
        if SqlitePager.pageCount p = 0w0 then
          SqliteBtree.setAutoVacuum (#btree d, !(#defaultAutoVacuum st))
        else ()
      val hdr = SqlitePager.dbHeader p
      val newHdr = f hdr
    in
      SqlitePager.setDbHeader (p, newHdr);
      if not wasWrite andalso not (D.inExplicitTransaction st) andalso SqlitePagerInternal.inWrite p then
        SqlitePager.commit p
      else ()
    end

  fun evalPragma (st : D.db_state,
                  {schema, name, value} : {schema : string option, name : string, value : Q.pragma_value option})
      : pragma_result =
    let
      val k = norm name
      val d = resolvePragmaDb (st, schema)
      val p = #pager d
      val bt = #btree d
      fun checkNotQueryOnly () =
        if !(#queryOnly st) then raise PragmaError "attempt to write a readonly database"
        else ()
    in
      case k of
        "page_size" =>
          (case value of
             NONE =>
               singleValResult ("page_size", SqliteValue.Int (Int64.fromInt (SqlitePager.pageSize p)))
           | SOME pv =>
               let
                 val () = checkNotQueryOnly ()
                 val ps = parseIntArgToInt pv
                 val isValid =
                   ps >= SqliteFormat.minPageSize andalso ps <= SqliteFormat.maxPageSize andalso
                   Word.andb (Word.fromInt ps, Word.fromInt (ps - 1)) = 0w0
               in
                 if not isValid then emptyResult ()
                 else
                   (if SqlitePager.pageCount p = 0w0 then
                      let
                        val wasWrite = SqlitePagerInternal.inWrite p
                        val () = if not wasWrite then D.ensureDbWrite (st, d) else ()
                        val curHdr = SqlitePager.dbHeader p
                        val newHdr : SqliteFormat.db_header =
                          {pageSize = ps,
                           writeVersion = #writeVersion curHdr,
                           readVersion = #readVersion curHdr,
                           reservedSpace = #reservedSpace curHdr,
                           maxEmbeddedPayloadFrac = #maxEmbeddedPayloadFrac curHdr,
                           minEmbeddedPayloadFrac = #minEmbeddedPayloadFrac curHdr,
                           leafPayloadFrac = #leafPayloadFrac curHdr,
                           fileChangeCounter = #fileChangeCounter curHdr,
                           databaseSizePages = 0w1,
                           firstFreelistTrunk = 0w0,
                           totalFreelistPages = 0w0,
                           schemaCookie = #schemaCookie curHdr,
                           schemaFormat = #schemaFormat curHdr,
                           defaultCacheSize = #defaultCacheSize curHdr,
                           largestRootPage = #largestRootPage curHdr,
                           textEncoding = #textEncoding curHdr,
                           userVersion = #userVersion curHdr,
                           incrementalVacuum = #incrementalVacuum curHdr,
                           applicationId = #applicationId curHdr,
                           versionValidFor = #versionValidFor curHdr,
                           sqliteVersionNumber = #sqliteVersionNumber curHdr}
                        val () = SqlitePager.setDbHeader (p, newHdr)
                        val pg1 = SqlitePager.getPage (p, 0w1)
                        val arr = Word8Array.array (ps, 0w0)
                        val () = Word8Array.copyVec {src = pg1, dst = arr, di = 0}
                        val ph = SqliteFormat.encodePageHeader
                          {kind = SqliteFormat.LeafTable,
                           firstFreeblock = 0,
                           cellCount = 0,
                           cellContentStart = ps,
                           fragmentedFreeBytes = 0,
                           rightMostChild = NONE}
                        val () = Word8Array.copyVec {src = ph, dst = arr, di = SqliteFormat.headerSize}
                        val () = SqlitePager.writePage (p, 0w1, Word8Array.vector arr)
                      in
                        if not wasWrite andalso not (D.inExplicitTransaction st) andalso SqlitePagerInternal.inWrite p then
                          SqlitePager.commit p
                        else ();
                        if schema = NONE then #defaultPageSize st := ps else ()
                      end
                    else ();
                    emptyResult ())
               end)

      | "page_count" =>
          let
            val cnt = S.withReadTx (p, fn () => SqlitePager.pageCount p)
          in
            singleValResult ("page_count", SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt cnt)))
          end

      | "freelist_count" =>
          let
            val cnt =
              S.withReadTx (p, fn () =>
                if SqlitePager.pageCount p = 0w0 then 0w0
                else #totalFreelistPages (SqlitePager.dbHeader p))
          in
            singleValResult ("freelist_count", SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt cnt)))
          end

      | "journal_mode" =>
          (case value of
             NONE =>
               singleValResult ("journal_mode", SqliteValue.Text (journalModeName (SqlitePager.journalMode p)))
           | SOME pv =>
               let
                 val mOpt = parseJournalMode (parseTextArg pv)
               in
                 case mOpt of
                   NONE =>
                     singleValResult ("journal_mode", SqliteValue.Text (journalModeName (SqlitePager.journalMode p)))
                 | SOME mode =>
                     let
                       val resM = SqlitePager.setJournalMode (p, mode)
                     in
                       if schema = NONE then #defaultJournalMode st := resM else ();
                       singleValResult ("journal_mode", SqliteValue.Text (journalModeName resM))
                     end
               end)

      | "synchronous" =>
          (case value of
             NONE =>
               singleValResult ("synchronous", SqliteValue.Int (syncToInt (!(#defaultSynchronous st))))
           | SOME pv =>
               let val s = parseSynchronous pv
               in
                 SqlitePager.setSynchronous (p, s);
                 if schema = NONE then #defaultSynchronous st := s else ();
                 emptyResult ()
               end)

      | "locking_mode" =>
          (case value of
             NONE =>
               let val nm = case !(#defaultLockingMode st) of SqlitePager.LockingNormal => "normal" | SqlitePager.LockingExclusive => "exclusive"
               in singleValResult ("locking_mode", SqliteValue.Text nm)
               end
           | SOME pv =>
               let
                 val s = Ascii.toUpper (Ascii.trim (parseTextArg pv))
                 val m =
                   if s = "EXCLUSIVE" then SqlitePager.LockingExclusive
                   else if s = "NORMAL" then SqlitePager.LockingNormal
                   else raise PragmaError ("invalid locking_mode: " ^ s)
                 val res = SqlitePager.setLockingMode (p, m)
                 val resStr = case res of SqlitePager.LockingNormal => "normal" | SqlitePager.LockingExclusive => "exclusive"
               in
                 if schema = NONE then #defaultLockingMode st := res else ();
                 singleValResult ("locking_mode", SqliteValue.Text resStr)
               end)

      | "wal_checkpoint" =>
          let
            val mode =
              case value of
                NONE => SqlitePager.CheckpointPassive
              | SOME pv =>
                  case Ascii.toUpper (Ascii.trim (parseTextArg pv)) of
                    "PASSIVE" => SqlitePager.CheckpointPassive
                  | "FULL" => SqlitePager.CheckpointFull
                  | "RESTART" => SqlitePager.CheckpointRestart
                  | "TRUNCATE" => SqlitePager.CheckpointTruncate
                  | other => raise PragmaError ("invalid wal_checkpoint mode: " ^ other)
            val res = SqlitePager.checkpoint (p, mode)
            val isWal = (SqlitePager.journalMode p = SqlitePager.JournalWal)
            val (logF, ckF) =
              if isWal then (Int64.fromInt (#logFrames res), Int64.fromInt (#checkpointedFrames res))
              else (~1, ~1)
          in
            {colNames = ["busy", "log", "checkpointed"],
             rows = [Vector.fromList
               [SqliteValue.Int (if #busy res then 1 else 0),
                SqliteValue.Int logF,
                SqliteValue.Int ckF]]}
          end

      | "wal_autocheckpoint" =>
          (case value of
             NONE =>
               singleValResult ("wal_autocheckpoint", SqliteValue.Int (Int64.fromInt (!(#walAutoCheckpoint st))))
           | SOME pv =>
               let val n = parseIntArgToInt pv
               in
                 #walAutoCheckpoint st := n;
                 singleValResult ("wal_autocheckpoint", SqliteValue.Int (Int64.fromInt n))
               end)

      | "cache_size" =>
          (case value of
             NONE =>
               singleValResult ("cache_size", SqliteValue.Int (Int64.fromInt (!(#cacheSizePragma st))))
           | SOME pv =>
               let
                 val n = parseIntArgToInt pv
                 val ps = SqlitePager.pageSize p
                 val pages =
                   if n >= 0 then Int.max (1, n)
                   else
                     (Int.max (1, int64ToInt (Int64.div (Int64.* (Int64.~ (Int64.fromInt n), 1024), Int64.fromInt ps)))
                      handle Overflow => raise PragmaError "pragma integer argument out of range")
               in
                 #cacheSizePragma st := n;
                 if schema = NONE then #defaultCachePages st := pages else ();
                 SqlitePager.setCachePages (p, pages);
                 emptyResult ()
               end)

      | "foreign_keys" =>
          (case value of
             NONE =>
               singleValResult ("foreign_keys", SqliteValue.Int (if !(#foreignKeys st) then 1 else 0))
           | SOME pv =>
               let val b = parseBoolArg pv
               in
                 if not (D.inExplicitTransaction st) then #foreignKeys st := b else ();
                 emptyResult ()
               end)

      | "defer_foreign_keys" =>
          (case value of
             NONE =>
               singleValResult ("defer_foreign_keys", SqliteValue.Int (if !(#deferForeignKeys st) then 1 else 0))
           | SOME pv =>
               (#deferForeignKeys st := parseBoolArg pv;
                emptyResult ()))

      | "ignore_check_constraints" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               (#ignoreCheckConstraints st := parseBoolArg pv;
                emptyResult ()))

      | "auto_vacuum" =>
          (case value of
             NONE =>
               let
                 val hdr = S.withReadTx (p, fn () => SqlitePager.dbHeader p)
                 val code : Int64.int =
                   if #largestRootPage hdr = 0w0 then 0
                   else if #incrementalVacuum hdr = 0w0 then 1
                   else 2
               in
                 singleValResult ("auto_vacuum", SqliteValue.Int code)
               end
           | SOME pv =>
               let
                 val () = checkNotQueryOnly ()
                 val mode =
                   case Ascii.toUpper (Ascii.trim (parseTextArg pv)) of
                     "NONE" => SqliteBtree.VacuumNone
                   | "0" => SqliteBtree.VacuumNone
                   | "FULL" => SqliteBtree.VacuumFull
                   | "1" => SqliteBtree.VacuumFull
                   | "INCREMENTAL" => SqliteBtree.VacuumIncremental
                   | "2" => SqliteBtree.VacuumIncremental
                   | other => raise PragmaError ("invalid auto_vacuum mode: " ^ other)
               in
                 SqliteBtree.setAutoVacuum (bt, mode);
                 if schema = NONE then #defaultAutoVacuum st := mode else ();
                 emptyResult ()
               end)

      | "incremental_vacuum" =>
          let
            val () = checkNotQueryOnly ()
            val maxPages =
              case value of
                NONE => 0
              | SOME pv => Int.max (0, parseIntArgToInt pv)
          in
            ignore (SqliteBtree.incrementalVacuum (bt, maxPages));
            emptyResult ()
          end

      | "encoding" =>
          (case value of
             NONE =>
               let
                 val hdr = S.withReadTx (p, fn () => SqlitePager.dbHeader p)
               in
                 singleValResult ("encoding", SqliteValue.Text (encodingName (#textEncoding hdr)))
               end
           | SOME pv =>
               let
                 val s = Ascii.toUpper (Ascii.trim (parseTextArg pv))
                 val enc =
                   if s = "UTF-8" orelse s = "UTF8" then SqliteValue.Utf8
                   else if s = "UTF-16" orelse s = "UTF-16LE" orelse s = "UTF16LE" then SqliteValue.Utf16Le
                   else if s = "UTF-16BE" orelse s = "UTF16BE" then SqliteValue.Utf16Be
                   else raise PragmaError ("unsupported encoding: " ^ s)
               in
                 if isFreshEmptyDb p then
                   (checkNotQueryOnly ();
                    updateDbHeader (st, d, fn hdr =>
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
                       schemaCookie = #schemaCookie hdr,
                       schemaFormat = #schemaFormat hdr,
                       defaultCacheSize = #defaultCacheSize hdr,
                       largestRootPage = #largestRootPage hdr,
                       textEncoding = enc,
                       userVersion = #userVersion hdr,
                       incrementalVacuum = #incrementalVacuum hdr,
                       applicationId = #applicationId hdr,
                       versionValidFor = #versionValidFor hdr,
                       sqliteVersionNumber = #sqliteVersionNumber hdr});
                    if schema = NONE then #defaultEncoding st := enc else ())
                 else ();
                 emptyResult ()
               end)

      | "user_version" =>
          (case value of
             NONE =>
               let val hdr = S.withReadTx (p, fn () => SqlitePager.dbHeader p)
               in singleValResult ("user_version", SqliteValue.Int (Int64.fromLarge (Int32.toLarge (#userVersion hdr))))
               end
           | SOME pv =>
               let
                 val () = checkNotQueryOnly ()
                 val v = toPragmaInt32 (parseIntArg pv)
               in
                 updateDbHeader (st, d, fn hdr =>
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
                    schemaCookie = #schemaCookie hdr,
                    schemaFormat = #schemaFormat hdr,
                    defaultCacheSize = #defaultCacheSize hdr,
                    largestRootPage = #largestRootPage hdr,
                    textEncoding = #textEncoding hdr,
                    userVersion = v,
                    incrementalVacuum = #incrementalVacuum hdr,
                    applicationId = #applicationId hdr,
                    versionValidFor = #versionValidFor hdr,
                    sqliteVersionNumber = #sqliteVersionNumber hdr});
                 emptyResult ()
               end)

      | "application_id" =>
          (case value of
             NONE =>
               let val hdr = S.withReadTx (p, fn () => SqlitePager.dbHeader p)
               in singleValResult ("application_id", SqliteValue.Int (Int64.fromLarge (Int32.toLarge (#applicationId hdr))))
               end
           | SOME pv =>
               let
                 val () = checkNotQueryOnly ()
                 val v = toPragmaInt32 (parseIntArg pv)
               in
                 updateDbHeader (st, d, fn hdr =>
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
                    schemaCookie = #schemaCookie hdr,
                    schemaFormat = #schemaFormat hdr,
                    defaultCacheSize = #defaultCacheSize hdr,
                    largestRootPage = #largestRootPage hdr,
                    textEncoding = #textEncoding hdr,
                    userVersion = #userVersion hdr,
                    incrementalVacuum = #incrementalVacuum hdr,
                    applicationId = v,
                    versionValidFor = #versionValidFor hdr,
                    sqliteVersionNumber = #sqliteVersionNumber hdr});
                 emptyResult ()
               end)

      | "schema_version" =>
          (case value of
             NONE =>
               let val hdr = S.withReadTx (p, fn () => SqlitePager.dbHeader p)
               in singleValResult ("schema_version", SqliteValue.Int (Int64.fromLarge (Word32.toLargeInt (#schemaCookie hdr))))
               end
           | SOME pv =>
               let
                 val () = checkNotQueryOnly ()
                 val v = toPragmaWord32 (parseIntArg pv)
               in
                 updateDbHeader (st, d, fn hdr =>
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
                    schemaCookie = v,
                    schemaFormat = #schemaFormat hdr,
                    defaultCacheSize = #defaultCacheSize hdr,
                    largestRootPage = #largestRootPage hdr,
                    textEncoding = #textEncoding hdr,
                    userVersion = #userVersion hdr,
                    incrementalVacuum = #incrementalVacuum hdr,
                    applicationId = #applicationId hdr,
                    versionValidFor = #versionValidFor hdr,
                    sqliteVersionNumber = #sqliteVersionNumber hdr});
                 ignore (D.forceReloadCatalog d);
                 emptyResult ()
               end)

      | "table_info" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val tName = parseTextArg pv
               in
                 case findTableAcross (st, schema, tName) of
                   NONE => emptyResult ()
                 | SOME (_, tbl) =>
                     let
                       val visCols = List.filter (fn (c : S.column_info) =>
                         not (#hidden c) andalso not (Option.isSome (#generated c))) (#columns tbl)
                       fun mkRow (cid, c : S.column_info) =
                         let
                           val dflt =
                             case #defaultExpr c of
                               NONE => SqliteValue.Null
                             | SOME e => SqliteValue.Text (Pretty.render 80 (Q.prettyExpr e))
                         in
                           Vector.fromList
                             [SqliteValue.Int (Int64.fromInt cid),
                              SqliteValue.Text (#name c),
                              SqliteValue.Text (#typeName c),
                              SqliteValue.Int (if #notNull c then 1 else 0),
                              dflt,
                              SqliteValue.Int (Int64.fromInt (#primaryKeyOrder c))]
                         end
                       val rows = mapIdx mkRow visCols
                     in
                       {colNames = ["cid", "name", "type", "notnull", "dflt_value", "pk"],
                        rows = rows}
                     end
               end)

      | "table_xinfo" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val tName = parseTextArg pv
               in
                 case findTableAcross (st, schema, tName) of
                   NONE => emptyResult ()
                 | SOME (_, tbl) =>
                     let
                       val cols = #columns tbl
                       fun mkRow (cid, c : S.column_info) =
                         let
                           val dflt =
                             case #defaultExpr c of
                               NONE => SqliteValue.Null
                             | SOME e => SqliteValue.Text (Pretty.render 80 (Q.prettyExpr e))
                           val hid : Int64.int =
                             case #generated c of
                               SOME (_, S.GenVirtual) => 2
                             | SOME (_, S.GenStored) => 3
                             | NONE => if #hidden c then 1 else 0
                         in
                           Vector.fromList
                             [SqliteValue.Int (Int64.fromInt cid),
                              SqliteValue.Text (#name c),
                              SqliteValue.Text (#typeName c),
                              SqliteValue.Int (if #notNull c then 1 else 0),
                              dflt,
                              SqliteValue.Int (Int64.fromInt (#primaryKeyOrder c)),
                              SqliteValue.Int hid]
                         end
                       val rows = mapIdx mkRow cols
                     in
                       {colNames = ["cid", "name", "type", "notnull", "dflt_value", "pk", "hidden"],
                        rows = rows}
                     end
               end)

      | "index_list" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val tName = parseTextArg pv
               in
                 case findTableAcross (st, schema, tName) of
                   NONE => emptyResult ()
                 | SOME (_, tbl) =>
                     let
                       val idxs = #indexes tbl
                       fun mkRow (seq, ix : S.index_info) =
                         let
                           val origin =
                             if #isPrimaryKey ix then "pk"
                             else if Option.isSome (#sql ix) then "c"
                             else "u"
                         in
                           Vector.fromList
                             [SqliteValue.Int (Int64.fromInt seq),
                              SqliteValue.Text (#name ix),
                              SqliteValue.Int (if #unique ix then 1 else 0),
                              SqliteValue.Text origin,
                              SqliteValue.Int (if Option.isSome (#partialWhere ix) then 1 else 0)]
                         end
                       val rows = mapIdx mkRow idxs
                     in
                       {colNames = ["seq", "name", "unique", "origin", "partial"],
                        rows = rows}
                     end
               end)

      | "index_info" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val idxName = parseTextArg pv
               in
                 case findIndexAcross (st, schema, idxName) of
                   NONE => emptyResult ()
                 | SOME (_, ix, tbl) =>
                     let
                       val ics = #cols ix
                       val colVec = Vector.fromList (#columns tbl)
                       fun mkRow (seq, ic : S.index_col_info) =
                         let
                           val (cid, cname) =
                             case #colIdx ic of
                               SOME i => (Int64.fromInt i, SqliteValue.Text (#name (Vector.sub (colVec, i))))
                             | NONE => (~2, SqliteValue.Null)
                         in
                           Vector.fromList
                             [SqliteValue.Int (Int64.fromInt seq),
                              SqliteValue.Int cid,
                              cname]
                         end
                       val rows = mapIdx mkRow ics
                     in
                       {colNames = ["seqno", "cid", "name"],
                        rows = rows}
                     end
               end)

      | "index_xinfo" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val idxName = parseTextArg pv
               in
                 case findIndexAcross (st, schema, idxName) of
                   NONE => emptyResult ()
                 | SOME (_, ix, tbl) =>
                     let
                       val ics = #cols ix
                       val colVec = Vector.fromList (#columns tbl)
                       val keyRows =
                         mapIdx (fn (seq, ic : S.index_col_info) =>
                           let
                             val (cid, cname) =
                               case #colIdx ic of
                                 SOME i => (Int64.fromInt i, SqliteValue.Text (#name (Vector.sub (colVec, i))))
                               | NONE => (~2, SqliteValue.Null)
                             val desc = case #order ic of Q.Asc => 0 | Q.Desc => 1
                           in
                             Vector.fromList
                               [SqliteValue.Int (Int64.fromInt seq),
                                SqliteValue.Int cid,
                                cname,
                                SqliteValue.Int desc,
                                SqliteValue.Text (#collation ic),
                                SqliteValue.Int 1]
                           end) ics
                       val kLen = List.length ics
                       val auxRows =
                         if #withoutRowid tbl andalso #isPrimaryKey ix then []
                         else if #withoutRowid tbl then
                           let val pkCols = S.tablePrimaryKeyCols tbl
                           in
                             mapIdx (fn (j, (ci, ord, coll)) =>
                               let
                                 val desc = case ord of Q.Asc => 0 | Q.Desc => 1
                               in
                                 Vector.fromList
                                   [SqliteValue.Int (Int64.fromInt (kLen + j)),
                                    SqliteValue.Int (Int64.fromInt ci),
                                    SqliteValue.Text (#name (Vector.sub (colVec, ci))),
                                    SqliteValue.Int desc,
                                    SqliteValue.Text coll,
                                    SqliteValue.Int 0]
                               end) pkCols
                           end
                         else
                           [Vector.fromList
                              [SqliteValue.Int (Int64.fromInt kLen),
                               SqliteValue.Int ~1,
                               SqliteValue.Null,
                               SqliteValue.Int 0,
                               SqliteValue.Text "BINARY",
                               SqliteValue.Int 0]]
                     in
                       {colNames = ["seqno", "cid", "name", "desc", "coll", "key"],
                        rows = keyRows @ auxRows}
                     end
               end)

      | "foreign_key_list" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               let val tName = parseTextArg pv
               in
                 case findTableAcross (st, schema, tName) of
                   NONE => emptyResult ()
                 | SOME (dbEnt, tbl) =>
                     let
                       val cat = D.refreshEntryCatalog dbEnt
                       val rows =
                         List.concat (List.map (fn (fk : S.foreign_key_info) =>
                           let
                             val toColsVec = Vector.fromList (
                               if not (List.null (#toCols fk)) then
                                 List.map SOME (#toCols fk)
                               else
                                 case S.findTable (cat, #table fk) of
                                   SOME pt =>
                                     let
                                       val pks = S.tablePrimaryKeyCols pt
                                       val ptColVec = Vector.fromList (#columns pt)
                                     in
                                       if List.null pks then []
                                       else
                                         List.map (fn (ci, _, _) => SOME (#name (Vector.sub (ptColVec, ci)))) pks
                                     end
                                 | NONE => [])
                           in
                             mapIdx (fn (seq, fc) =>
                               let
                                 val tcVal =
                                   if seq < Vector.length toColsVec then
                                     case Vector.sub (toColsVec, seq) of
                                       SOME s => SqliteValue.Text s
                                     | NONE => SqliteValue.Null
                                   else SqliteValue.Null
                               in
                                 Vector.fromList
                                   [SqliteValue.Int (Int64.fromInt (#id fk)),
                                    SqliteValue.Int (Int64.fromInt seq),
                                    SqliteValue.Text (#table fk),
                                    SqliteValue.Text fc,
                                    tcVal,
                                    SqliteValue.Text (fkActionText (#onUpdate fk)),
                                    SqliteValue.Text (fkActionText (#onDelete fk)),
                                    SqliteValue.Text "NONE"]
                               end) (#fromCols fk)
                           end) (#foreignKeys tbl))
                     in
                       {colNames = ["id", "seq", "table", "from", "to", "on_update", "on_delete", "match"],
                        rows = rows}
                     end
               end)

      | "foreign_key_check" =>
          let
            val tblOpt = Option.map parseTextArg value
            val violations = D.checkForeignKeys (st, schema, tblOpt)
            val rows =
              List.map (fn (tName, ridOpt, pName, fkId) =>
                Vector.fromList
                  [SqliteValue.Text tName,
                   case ridOpt of SOME r => SqliteValue.Int r | NONE => SqliteValue.Null,
                   SqliteValue.Text pName,
                   SqliteValue.Int (Int64.fromInt fkId)]) violations
          in
            {colNames = ["table", "rowid", "parent", "fkid"],
             rows = rows}
          end

      | "database_list" =>
          let
            val dbs = D.listDatabases st
            val rows =
              List.map (fn (seq, nm, path) =>
                Vector.fromList
                  [SqliteValue.Int (Int64.fromInt seq),
                   SqliteValue.Text nm,
                   SqliteValue.Text path]) dbs
          in
            {colNames = ["seq", "name", "file"],
             rows = rows}
          end

      | "integrity_check" =>
          let
            val maxErr =
              case value of
                NONE => 100
              | SOME (Q.PragmaLiteral (SqliteValue.Int n)) =>
                  if n <= 0 then 100
                  else if n > 1000000 then 1000000
                  else Int64.toInt n
              | SOME _ => 100
            val msgs = SqliteBtree.integrityCheck (bt, maxErr)
          in
            {colNames = ["integrity_check"],
             rows = List.map (fn m => Vector.fromList [SqliteValue.Text m]) msgs}
          end

      | "quick_check" =>
          let
            val maxErr =
              case value of
                NONE => 100
              | SOME (Q.PragmaLiteral (SqliteValue.Int n)) =>
                  if n <= 0 then 100
                  else if n > 1000000 then 1000000
                  else Int64.toInt n
              | SOME _ => 100
            val msgs = SqliteBtree.quickCheck (bt, maxErr)
          in
            {colNames = ["quick_check"],
             rows = List.map (fn m => Vector.fromList [SqliteValue.Text m]) msgs}
          end

      | "recursive_triggers" =>
          (case value of
             NONE =>
               singleValResult ("recursive_triggers", SqliteValue.Int (if !(#recursiveTriggers st) then 1 else 0))
           | SOME pv =>
               (#recursiveTriggers st := parseBoolArg pv;
                emptyResult ()))

      | "case_sensitive_like" =>
          (case value of
             NONE => emptyResult ()
           | SOME pv =>
               (#caseSensitiveLike st := parseBoolArg pv;
                emptyResult ()))

      | "busy_timeout" =>
          (case value of
             NONE =>
               singleValResult ("timeout", SqliteValue.Int (Int64.fromInt (!(#busyTimeoutMs st))))
           | SOME pv =>
               let
                 val ms = Int.max (0, parseIntArgToInt pv)
               in
                 #busyTimeoutMs st := ms;
                 List.app (fn (de : D.db_entry) =>
                   SqlitePagerInternal.setBusyTimeoutMs (#pager de, ms)) (D.allOpenEntries st);
                 singleValResult ("timeout", SqliteValue.Int (Int64.fromInt ms))
               end)

      | "query_only" =>
          (case value of
             NONE =>
               singleValResult ("query_only", SqliteValue.Int (if !(#queryOnly st) then 1 else 0))
           | SOME pv =>
               (#queryOnly st := parseBoolArg pv;
                emptyResult ()))

      | "temp_store" =>
          (case value of
             NONE =>
               let
                 val code : Int64.int =
                   case !(#tempStore st) of
                     D.TempDefault => 0
                   | D.TempFile => 1
                   | D.TempMemory => 2
               in
                 singleValResult ("temp_store", SqliteValue.Int code)
               end
           | SOME pv =>
               let
                 val mode =
                   case Ascii.toUpper (Ascii.trim (parseTextArg pv)) of
                     "DEFAULT" => D.TempDefault
                   | "0" => D.TempDefault
                   | "FILE" => D.TempFile
                   | "1" => D.TempFile
                   | "MEMORY" => D.TempMemory
                   | "2" => D.TempMemory
                   | other => raise PragmaError ("invalid temp_store: " ^ other)
               in
                 #tempStore st := mode;
                 emptyResult ()
               end)

      | "compile_options" =>
          let
            val opts =
              ["ENABLE_DBSTAT_VTAB",
               "ENABLE_FTS5",
               "ENABLE_JSON1",
               "ENABLE_MATH_FUNCTIONS",
               "ENABLE_RTREE",
               "OMIT_LOAD_EXTENSION",
               "TEMP_STORE=1",
               "THREADSAFE=0"]
          in
            {colNames = ["compile_options"],
             rows = List.map (fn oStr => Vector.fromList [SqliteValue.Text oStr]) opts}
          end

      | _ => emptyResult ()
    end
end
