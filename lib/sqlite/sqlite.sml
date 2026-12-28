(* file: lib/sqlite/sqlite.sml *)
(* Idiomatic Standard ML '97 SQLite 3 database engine API: connections,
   prepared statements, typed row decoders, exception-safe transactions and
   savepoints, UDFs, collations, virtual tables, authorizer, hooks, and backup.

   Implements: SQLITE *)
structure Sqlite :> SQLITE =
struct
  structure S = SqliteSchemaInternal
  structure Q = SqliteSql
  structure P = SqlitePlanner
  structure D = SqliteDml

  datatype error_code =
      ErrError
    | ErrInternal
    | ErrPerm
    | ErrAbort
    | ErrBusy
    | ErrLocked
    | ErrNoMem
    | ErrReadOnly
    | ErrInterrupt
    | ErrIoErr
    | ErrCorrupt
    | ErrNotFound
    | ErrFull
    | ErrCantOpen
    | ErrProtocol
    | ErrSchema
    | ErrTooBig
    | ErrConstraint
    | ErrMismatch
    | ErrMisuse
    | ErrRange
    | ErrNotADb
    | ErrAuth
    | ErrFormat

  type error_info =
    {code : error_code,
     extendedCode : int,
     message : string,
     sql : string option,
     offset : int option}

  exception SqliteError of error_info

  datatype limit_kind =
      LimitLength
    | LimitSqlLength
    | LimitColumn
    | LimitExprDepth
    | LimitCompoundSelect
    | LimitVdbeOp
    | LimitFunctionArg
    | LimitAttached
    | LimitLikePatternLength
    | LimitVariableNumber
    | LimitTriggerDepth

  datatype auth_action =
      AuthCreateTable
    | AuthCreateIndex
    | AuthCreateView
    | AuthCreateTrigger
    | AuthDropTable
    | AuthDropIndex
    | AuthDropView
    | AuthDropTrigger
    | AuthInsert
    | AuthUpdate
    | AuthDelete
    | AuthSelect
    | AuthRead
    | AuthPragma
    | AuthTransaction
    | AuthAttach
    | AuthDetach
    | AuthAlterTable
    | AuthReindex
    | AuthAnalyze
    | AuthFunction
    | AuthSavepoint
    | AuthRecursive

  datatype auth_result =
      AuthOk
    | AuthDeny
    | AuthIgnore

  datatype update_kind =
      UpdateInsert
    | UpdateUpdate
    | UpdateDelete

  type open_options =
    {vfs : SqliteVfs.vfs option,
     readOnly : bool,
     create : bool,
     uri : bool,
     cachePages : int option,
     busyTimeoutMs : int option}

  type row =
    {colNames : string list,
     colNamesLower : string vector,
     values : SqliteValue.value vector}

  type scalar_spec = {name : string, arity : int option, deterministic : bool}

  type agg_fn = unit -> {step : SqliteValue.value list -> unit,
                         final : unit -> SqliteValue.value}

  type win_fn = unit -> {step : SqliteValue.value list -> unit,
                         inverse : SqliteValue.value list -> unit,
                         value : unit -> SqliteValue.value,
                         final : unit -> SqliteValue.value}

  type auth_req =
    {action : auth_action,
     arg1 : string option,
     arg2 : string option,
     dbName : string option,
     triggerOrView : string option}

  type update_event_pub =
    {kind : update_kind,
     dbName : string,
     tableName : string,
     rowid : Int64.int}

  structure FtsRowKey =
  struct
    type ord_key = Int64.int
    val compare = Int64.compare
  end
  structure FtsRowMap = OrdMapFn (FtsRowKey)

  type active_fts_state =
    {tableName : string option ref,
     queryStr : string option ref,
     tokenizer : SqliteFts5.tokenizer ref,
     currentRow : (Int64.int * SqliteValue.value list * real option) option ref,
     rowsByRid : (SqliteValue.value list * real option) FtsRowMap.map ref}

  type db =
    {dml : D.db_state,
     mainPager : SqlitePager.pager,
     mainBtree : SqliteBtree.btree,
     closed : bool ref,
     readOnly : bool,
     scalarFns : (SqliteValue.value list -> SqliteValue.value) StringMap.map ref,
     aggFns : agg_fn StringMap.map ref,
     winFns : win_fn StringMap.map ref,
     collations : SqliteValue.collation StringMap.map ref,
     vtabRegistry : SqliteVtabRegistry.registry,
     vtabInstances : SqliteVtab.vtab StringMap.map ref,
     fts5Tokenizers : SqliteFts5.tokenizer list ref,
     rtreeGeoms : (string * SqliteRtree.geom_callback) list ref,
     activeFts : active_fts_state,
     busyHandler : (int -> bool) option ref,
     progressHandler : (int * (unit -> bool)) option ref,
     interrupted : bool ref,
     stepCount : int ref,
     authorizer : (auth_req -> auth_result) option ref,
     traceHook : (string -> unit) option ref,
     limitSqlLength : int ref,
     limitColumn : int ref,
     limitCompoundSelect : int ref,
     limitVdbeOp : int ref,
     limitFunctionArg : int ref,
     limitAttached : int ref,
     limitLikePatternLength : int ref,
     limitVariableNumber : int ref,
     connectingVtabs : unit StringMap.map ref,
     execSqlHook : SqliteVtab.exec_sql option ref,
     nextStmtId : int ref,
     openStmts : (int * (unit -> unit)) list ref}

  datatype stmt_exec_kind =
      ExecNoop
    | ExecSelect of SqlitePlanInternal.plan
    | ExecRows of {colNames : string list, run : SqliteValue.value vector * int StringMap.map -> SqliteValue.value vector list}

  type stmt =
    {id : int,
     db : db,
     sql : string,
     execKind : stmt_exec_kind,
     colNames : string list,
     colNamesVec : string vector,
     colNamesLower : string vector,
     paramCount : int,
     namedParams : int StringMap.map,
     bindings : SqliteValue.value array,
     activeCursor : SqlitePlan.cursor option ref,
     activeRows : SqliteValue.value vector list option ref,
     acquiredReadPagers : SqlitePager.pager list ref,
     done : bool ref,
     finalized : bool ref}

  val defaultOpenOptions : open_options =
    {vfs = NONE,
     readOnly = false,
     create = true,
     uri = false,
     cachePages = NONE,
     busyTimeoutMs = NONE}

  val version : string = "3.45.1-rune"

  (* ====================================================================== *)
  (* Error Translation                                                      *)
  (* ====================================================================== *)

  fun extendedCodeOf (c : error_code) : int =
    case c of
      ErrError => 1
    | ErrInternal => 2
    | ErrPerm => 3
    | ErrAbort => 4
    | ErrBusy => 5
    | ErrLocked => 6
    | ErrNoMem => 7
    | ErrReadOnly => 8
    | ErrInterrupt => 9
    | ErrIoErr => 10
    | ErrCorrupt => 11
    | ErrNotFound => 12
    | ErrFull => 13
    | ErrCantOpen => 14
    | ErrProtocol => 15
    | ErrSchema => 17
    | ErrTooBig => 18
    | ErrConstraint => 19
    | ErrMismatch => 20
    | ErrMisuse => 21
    | ErrRange => 25
    | ErrNotADb => 26
    | ErrAuth => 23
    | ErrFormat => 24

  fun mkError (code : error_code, msg : string, sqlOpt : string option, offOpt : int option) : exn =
    SqliteError
      {code = code,
       extendedCode = extendedCodeOf code,
       message = msg,
       sql = sqlOpt,
       offset = offOpt}

  fun raiseSqlite (code : error_code, msg : string) : 'a =
    raise (mkError (code, msg, NONE, NONE))

  fun isReadOnlyMsg (msg : string) : bool =
    let val l = Ascii.toLower msg
    in String.isSubstring "readonly" l orelse String.isSubstring "read-only" l
    end

  fun isTooBigMsg (msg : string) : bool =
    let val l = Ascii.toLower msg
    in
      String.isSubstring "too big" l
      orelse String.isSubstring "too large" l
      orelse String.isSubstring "too many" l
      orelse String.isSubstring "exceeded" l
    end

  fun isConstraintMsg (msg : string) : bool =
    let val l = Ascii.toLower msg
    in
      String.isSubstring "constraint" l
      orelse String.isSubstring "unique" l
      orelse String.isSubstring "not null" l
      orelse String.isSubstring "foreign key" l
    end

  fun errorCodeFromVfs (k : SqliteVfs.io_error_kind, msg : string) : error_code =
    case k of
      SqliteVfs.IoBusy => ErrBusy
    | SqliteVfs.IoNoSpc => ErrFull
    | SqliteVfs.IoAcces => if isReadOnlyMsg msg then ErrReadOnly else ErrPerm
    | SqliteVfs.IoCorrupt =>
        if String.isSubstring "not a database" (Ascii.toLower msg) then ErrNotADb
        else ErrCorrupt
    | SqliteVfs.IoLock => ErrBusy
    | SqliteVfs.IoShmLock => ErrBusy
    | SqliteVfs.IoRead => ErrIoErr
    | SqliteVfs.IoShortRead => ErrIoErr
    | SqliteVfs.IoWrite => ErrIoErr
    | SqliteVfs.IoFsync => ErrIoErr
    | SqliteVfs.IoDirFsync => ErrIoErr
    | SqliteVfs.IoTruncate => ErrIoErr
    | SqliteVfs.IoFstat => ErrIoErr
    | SqliteVfs.IoShmMap => ErrIoErr
    | SqliteVfs.IoOther tag =>
        let val l = Ascii.toLower msg
        in
          if isReadOnlyMsg msg then ErrReadOnly
          else if tag = "closed" then ErrMisuse
          else if String.isSubstring "no such file" l
                  orelse String.isSubstring "enoent" l
                  orelse String.isSubstring "unable to open" l
                  orelse String.isSubstring "cannot open" l then ErrCantOpen
          else ErrIoErr
        end

  fun translateExn (sqlOpt : string option) (ex : exn) : exn =
    case ex of
      SqliteError _ => ex
    | Q.ParseError {offset, line = _, col = _, message} =>
        mkError (ErrError, message, sqlOpt, SOME offset)
    | SqliteVfs.VfsError (k, msg) =>
        mkError (errorCodeFromVfs (k, msg), msg, sqlOpt, NONE)
    | SqlitePager.PagerError (k, msg) =>
        mkError (errorCodeFromVfs (k, msg), msg, sqlOpt, NONE)
    | SqliteFormat.FormatError msg =>
        let val l = Ascii.toLower msg
        in
          if String.isSubstring "header" l orelse String.isSubstring "magic" l then
            mkError (ErrNotADb, msg, sqlOpt, NONE)
          else
            mkError (ErrCorrupt, msg, sqlOpt, NONE)
        end
    | SqliteBtree.BtreeError msg =>
        let val l = Ascii.toLower msg
        in
          if isReadOnlyMsg msg then mkError (ErrReadOnly, msg, sqlOpt, NONE)
          else if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
          else if String.isSubstring "already exists" l then mkError (ErrError, msg, sqlOpt, NONE)
          else mkError (ErrCorrupt, msg, sqlOpt, NONE)
        end
    | S.SchemaError msg =>
        if isReadOnlyMsg msg then mkError (ErrReadOnly, msg, sqlOpt, NONE)
        else if isConstraintMsg msg then mkError (ErrConstraint, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteExpr.ExprError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteExpr.RaiseError {action, message} =>
        let
          val code =
            case action of
              SOME Q.OnRollback => ErrConstraint
            | SOME Q.OnAbort => ErrConstraint
            | SOME Q.OnFail => ErrConstraint
            | _ => ErrError
        in
          mkError (code, message, sqlOpt, NONE)
        end
    | D.DmlRollbackError msg =>
        mkError (if isConstraintMsg msg then ErrConstraint else ErrError, msg, sqlOpt, NONE)
    | D.DmlFailError msg =>
        mkError (if isConstraintMsg msg then ErrConstraint else ErrError, msg, sqlOpt, NONE)
    | D.DmlError msg =>
        if isReadOnlyMsg msg then mkError (ErrReadOnly, msg, sqlOpt, NONE)
        else if isConstraintMsg msg then mkError (ErrConstraint, msg, sqlOpt, NONE)
        else if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else if String.isSubstring "datatype mismatch" (Ascii.toLower msg) then
          mkError (ErrMismatch, msg, sqlOpt, NONE)
        else if String.isSubstring "locked" (Ascii.toLower msg)
                orelse String.isSubstring "busy" (Ascii.toLower msg) then
          mkError (ErrBusy, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqlitePragma.PragmaError msg =>
        if isReadOnlyMsg msg then mkError (ErrReadOnly, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | P.PlanError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteExec.ExecInterrupted =>
        mkError (ErrInterrupt, "interrupted", sqlOpt, NONE)
    | SqliteExec.ExecError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else if String.isSubstring "datatype mismatch" (Ascii.toLower msg) then
          mkError (ErrMismatch, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteWindow.WindowError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteBuiltins.TooBig msg =>
        mkError (ErrTooBig, msg, sqlOpt, NONE)
    | SqliteBuiltins.BuiltinError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | SqliteJson1.JsonError msg =>
        if isTooBigMsg msg then mkError (ErrTooBig, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | Fail msg =>
        if isConstraintMsg msg then mkError (ErrConstraint, msg, sqlOpt, NONE)
        else if isReadOnlyMsg msg then mkError (ErrReadOnly, msg, sqlOpt, NONE)
        else mkError (ErrError, msg, sqlOpt, NONE)
    | _ => ex

  fun withSqlErrors (sqlOpt : string option) (f : unit -> 'a) : 'a =
    f () handle ex => raise (translateExn sqlOpt ex)

  fun runWithBusy (db : db, sqlOpt : string option, f : unit -> 'a) : 'a =
    let
      fun attempt (n : int) : 'a =
        f ()
        handle ex =>
          let val tex = translateExn sqlOpt ex
          in
            case (tex, !(#busyHandler db)) of
              (SqliteError {code = ErrBusy, ...}, SOME h) =>
                if h n then attempt (n + 1) else raise tex
            | _ => raise tex
          end
    in
      attempt 0
    end

  fun ensureOpenDb (db : db) : unit =
    if !(#closed db) then raiseSqlite (ErrMisuse, "database connection is closed")
    else ()

  val norm = SqliteUtil.norm

  (* ====================================================================== *)
  (* URI Parsing & Connection Lifecycle                                     *)
  (* ====================================================================== *)

  fun splitOnce (s : string, sep : char) : string * string option =
    let
      val n = String.size s
      fun find i =
        if i >= n then NONE
        else if String.sub (s, i) = sep then SOME i
        else find (i + 1)
    in
      case find 0 of
        NONE => (s, NONE)
      | SOME idx => (String.substring (s, 0, idx), SOME (String.extract (s, idx + 1, NONE)))
    end

  fun decodeUriComp (s : string) : string =
    case Uri.percentDecode s of
      SOME d => d
    | NONE => raiseSqlite (ErrCantOpen, "invalid percent-encoding in URI")

  fun parseUriPath (rawPath : string, opts : open_options)
      : {path : string, vfs : SqliteVfs.vfs, readOnly : bool, create : bool} =
    let
      val defaultVfs =
        case #vfs opts of
          SOME v => v
        | NONE => SqliteVfs.diskVfs ()
      val ro = ref (#readOnly opts)
      val cr = ref (#create opts)
      val vfsRef = ref defaultVfs
      val forceMem = ref false
    in
      if #uri opts andalso String.isPrefix "file:" rawPath then
        let
          val u =
            Uri.parse (Uri.Rfc3987, rawPath)
            handle Uri.InvalidUri (_, msg) => raiseSqlite (ErrCantOpen, "invalid URI: " ^ msg)
          val comps = Uri.components u
          val () =
            case #authority comps of
              NONE => ()
            | SOME auth =>
                let val a = norm auth
                in
                  if a = "" orelse a = "localhost" then ()
                  else raiseSqlite (ErrCantOpen, "unsupported URI authority: " ^ auth)
                end
          val pathDecoded = decodeUriComp (#path comps)
          val () =
            case #query comps of
              NONE => ()
            | SOME q =>
                let
                  val pairs = String.fields (fn c => c = #"&") q
                  fun applyPair p =
                    if p = "" then ()
                    else
                      let
                        val (kRaw, vOpt) = splitOnce (p, #"=")
                        val k = norm (decodeUriComp kRaw)
                        val v = norm (decodeUriComp (Option.getOpt (vOpt, "")))
                      in
                        if k = "mode" then
                          (if v = "ro" then (ro := true; cr := false)
                           else if v = "rw" then (ro := false; cr := false)
                           else if v = "rwc" then (ro := false; cr := true)
                           else if v = "memory" then (forceMem := true; vfsRef := SqliteVfs.memVfs ())
                           else raiseSqlite (ErrCantOpen, "invalid URI mode: " ^ v))
                        else if k = "vfs" then
                          (if v = "memvfs" orelse v = "mem" then vfsRef := SqliteVfs.memVfs ()
                           else if v = "diskvfs" orelse v = "unix" then vfsRef := SqliteVfs.diskVfs ()
                           else ())
                        else ()
                      end
                in
                  List.app applyPair pairs
                end
          val effPath =
            if !forceMem orelse pathDecoded = "" orelse pathDecoded = ":memory:" then ":memory:"
            else pathDecoded
          val effVfs = if effPath = ":memory:" then SqliteVfs.memVfs () else !vfsRef
        in
          {path = effPath, vfs = effVfs, readOnly = !ro, create = if !ro then false else !cr}
        end
      else
        let
          val effPath = if rawPath = "" then ":memory:" else rawPath
          val effVfs =
            if effPath = ":memory:" then
              (case #vfs opts of SOME v => v | NONE => SqliteVfs.memVfs ())
            else defaultVfs
        in
          {path = effPath, vfs = effVfs, readOnly = !ro, create = if !ro then false else !cr}
        end
    end

  (* ====================================================================== *)
  (* FTS5 Tokenizer & R*Tree Helpers                                        *)
  (* ====================================================================== *)

  fun wrapFts5Vtab (db : db, tblName : string, modArgs : string list, vt : SqliteVtab.vtab)
      : SqliteVtab.vtab =
    let
      val tok = SqliteFts5Internal.parseTokenizerFromArgs (!(#fts5Tokenizers db), modArgs)
      val nCols =
        let
          val cols = S.parseVtabColumns (#schemaSql vt)
        in
          Int.max (1, List.length cols - 2)
        end
      fun wrappedCursor () : SqliteVtab.cursor =
        let
          val inner = #openCursor vt ()
          val qRef : string option ref = ref NONE
          val cachedRowVals = Array.array (nCols, SqliteValue.Null)
          val cachedRid : Int64.int ref = ref 0
          val cachedRank : real option ref = ref NONE
          val rowLoaded = ref false

          fun syncCurrentRow () =
            if !rowLoaded orelse (#eof inner) () then ()
            else
              let
                val () = rowLoaded := true
                val rid = (#rowid inner) ()
                val () = cachedRid := rid
                val () =
                  let
                    fun fill i =
                      if i >= nCols then ()
                      else (Array.update (cachedRowVals, i, (#column inner) i); fill (i + 1))
                  in
                    fill 0
                  end
                val rk =
                  case (#column inner) (nCols + 1) of
                    SqliteValue.Real r => SOME r
                  | _ => NONE
                val () = cachedRank := rk
                val rowList = Array.foldr (op ::) [] cachedRowVals
                val af = #activeFts db
              in
                #tableName af := SOME tblName;
                #queryStr af := !qRef;
                #tokenizer af := tok;
                #currentRow af := SOME (rid, rowList, rk);
                #rowsByRid af := FtsRowMap.insert (!(#rowsByRid af), rid, (rowList, rk))
              end
        in
          {filter = fn (idxNum, idxStr, argv) =>
             let val af = #activeFts db
             in
               rowLoaded := false;
               #rowsByRid af := FtsRowMap.empty;
               qRef :=
                 (if idxNum mod 2 = 1 then
                    case argv of v :: _ => SOME (SqliteValue.toText v) | [] => NONE
                  else NONE);
               (#filter inner) (idxNum, idxStr, argv);
               if (#eof inner) () then #currentRow af := NONE
               else syncCurrentRow ()
             end,
           next = fn () =>
             (rowLoaded := false;
              (#next inner) ()),
           eof = #eof inner,
           column = fn col => (syncCurrentRow (); (#column inner) col),
           rowid = fn () => (syncCurrentRow (); (#rowid inner) ()),
           close = fn () =>
             ((#close inner) ();
              #currentRow (#activeFts db) := NONE;
              #rowsByRid (#activeFts db) := FtsRowMap.empty)}
        end
    in
      {schemaSql = #schemaSql vt,
       bestIndex = #bestIndex vt,
       openCursor = wrappedCursor,
       update = #update vt,
       beginTx = #beginTx vt,
       syncTx = #syncTx vt,
       commitTx = #commitTx vt,
       rollbackTx = #rollbackTx vt,
       savepoint = #savepoint vt,
       release = #release vt,
       rollbackTo = #rollbackTo vt,
       rename = #rename vt,
       disconnect = #disconnect vt,
       destroy = #destroy vt}
    end

  (* ====================================================================== *)
  (* Context / Hook Construction                                            *)
  (* ====================================================================== *)

  fun makeBuiltinsContext (db : db) : SqliteBuiltins.context =
    let
      val rndGen = ref (Random.fromEntropy ())
      fun ftsAuxScalar (fnName : string, args : SqliteValue.value list) : SqliteValue.value option =
        let
          val af = #activeFts db
          fun resolveFtsRow (arg0Opt : SqliteValue.value option) : (Int64.int * SqliteValue.value list * real option) option =
            case arg0Opt of
              SOME (SqliteValue.Int rid) =>
                (case FtsRowMap.find (!(#rowsByRid af), rid) of
                   SOME (rv, rk) => SOME (rid, rv, rk)
                 | NONE => !(#currentRow af))
            | _ => !(#currentRow af)
          val rowOpt = resolveFtsRow (case args of a0 :: _ => SOME a0 | [] => NONE)
        in
          case norm fnName of
            "fts5_source_id" =>
              (case args of
                 [] => SOME (SqliteValue.Text ("fts5: 2024-01-30 " ^ version))
               | _ => SOME SqliteValue.Null)
          | "fts5" => SOME SqliteValue.Null
          | "bm25" =>
              (case (args, rowOpt) of
                 (_ :: w0 :: wRest, SOME (rid, rowVals, _)) =>
                   (case (!(#tableName af), !(#queryStr af), !(#execSqlHook db)) of
                      (SOME tblNm, SOME qStr, SOME execFn) =>
                        let
                          fun toWeight v =
                            case v of
                              SqliteValue.Real r => r
                            | SqliteValue.Int n => Real.fromLargeInt (Int64.toLarge n)
                            | _ => SqliteValue.toReal v
                          val colWeights = List.map toWeight (w0 :: wRest)
                          val bm25ExecSql : SqliteVtab.exec_sql = fn (s, ps) =>
                            if String.isSubstring "sqlite_schema" (norm s) then
                              case ps of
                                [SqliteValue.Text tName] =>
                                  let
                                    fun findTbl [] = []
                                      | findTbl (de :: rest) =
                                          let val cat = D.refreshEntryCatalog de
                                          in
                                            case S.findTable (cat, tName) of
                                              SOME tbl => [[SqliteValue.Text (#sql tbl)]]
                                            | NONE => findTbl rest
                                          end
                                  in
                                    findTbl (D.searchOrderEntries (#dml db))
                                  end
                              | _ => []
                            else execFn (s, ps)
                          val sc = SqliteFts5Internal.bm25ForRow
                            {execSql = bm25ExecSql,
                             tableName = tblNm,
                             tokenizer = !(#tokenizer af),
                             rowid = rid,
                             rowVals = rowVals,
                             queryStr = qStr,
                             colWeights = colWeights}
                        in
                          SOME (SqliteValue.Real sc)
                        end
                    | _ => SOME (SqliteValue.Real 0.0))
               | (_, SOME (_, _, SOME rk)) => SOME (SqliteValue.Real rk)
               | _ => SOME (SqliteValue.Real 0.0))
          | "highlight" =>
              (case (args, rowOpt, !(#queryStr af)) of
                 ([_, colV, openV, closeV], SOME (_, rowVals, _), SOME qStr) =>
                   let
                     val ci = Int64.toInt (SqliteValue.toInt64 colV)
                     val txt =
                       case SqliteUtil.listNthOpt (rowVals, ci) of
                         SOME v => SqliteValue.toText v
                       | NONE => ""
                     val opTag = SqliteValue.toText openV
                     val clTag = SqliteValue.toText closeV
                   in
                     SOME (SqliteValue.Text
                       (SqliteFts5Internal.highlightText (!(#tokenizer af), txt, qStr, opTag, clTag)))
                   end
               | _ => SOME SqliteValue.Null)
          | "snippet" =>
              (case (args, rowOpt, !(#queryStr af)) of
                 ([_, colV, openV, closeV, ellV, maxTokV], SOME (_, rowVals, _), SOME qStr) =>
                   let
                     val ci = Int64.toInt (SqliteValue.toInt64 colV)
                     val txt =
                       case SqliteUtil.listNthOpt (rowVals, ci) of
                         SOME v => SqliteValue.toText v
                       | NONE => ""
                     val opTag = SqliteValue.toText openV
                     val clTag = SqliteValue.toText closeV
                     val ell = SqliteValue.toText ellV
                     val maxT = Int64.toInt (SqliteValue.toInt64 maxTokV)
                   in
                     SOME (SqliteValue.Text
                       (SqliteFts5Internal.snippetText
                         (!(#tokenizer af), txt, qStr, opTag, clTag, ell, maxT)))
                   end
               | _ => SOME SqliteValue.Null)
          | _ => NONE
        end
    in
      {changes = fn () => !(#lastChanges (#dml db)),
       totalChanges = fn () => !(#totalChanges (#dml db)),
       lastInsertRowid = fn () => !(#lastInsertRowid (#dml db)),
       maxLength = fn () => !(#maxLength (#dml db)),
       randomBytes = fn n =>
         let
           val limit = !(#maxLength (#dml db))
         in
           if n > limit then raise SqliteBuiltins.TooBig "string or blob too big"
           else if n <= 0 then Word8Vector.fromList []
           else
             let
               val buf = ByteBuf.new n
               fun loop rem =
                 if rem <= 0 then ()
                 else
                   let
                     val (w, g') = Random.word64 (!rndGen)
                     val () = rndGen := g'
                     val take = if rem < 8 then rem else 8
                     fun emit (k, cw) =
                       if k >= take then ()
                       else
                         (ByteBuf.pushByte (buf, Word8.fromLargeWord (Word64.toLargeWord (Word64.andb (cw, 0wxFF))));
                          emit (k + 1, Word64.>> (cw, 0w8)))
                   in
                     emit (0, w);
                     loop (rem - take)
                   end
             in
               loop n;
               ByteBuf.toVector buf
             end
         end,
       caseSensitiveLike = fn () => !(#caseSensitiveLike (#dml db)),
       customScalar = fn nm =>
         case StringMap.find (!(#scalarFns db), norm nm) of
           SOME f => SOME f
         | NONE =>
             (case norm nm of
                "bm25" => SOME (fn args => Option.getOpt (ftsAuxScalar (nm, args), SqliteValue.Null))
              | "highlight" => SOME (fn args => Option.getOpt (ftsAuxScalar (nm, args), SqliteValue.Null))
              | "snippet" => SOME (fn args => Option.getOpt (ftsAuxScalar (nm, args), SqliteValue.Null))
              | "fts5_source_id" => SOME (fn args => Option.getOpt (ftsAuxScalar (nm, args), SqliteValue.Null))
              | "fts5" => SOME (fn args => Option.getOpt (ftsAuxScalar (nm, args), SqliteValue.Null))
              | _ => NONE),
       customAggregate = fn nm => StringMap.find (!(#aggFns db), norm nm),
       customWindow = fn nm =>
         case StringMap.find (!(#winFns db), norm nm) of
           NONE => NONE
         | SOME mk => SOME (fn () =>
             let val w = mk ()
             in {step = #step w, inverse = #inverse w, value = #value w, final = #final w}
             end)}
    end

  fun makeExprHooksWithParams (db : db, bindVec : SqliteValue.value vector, named : int StringMap.map)
      : SqliteExpr.eval_hooks =
    let
      val bCtx = makeBuiltinsContext db
      fun checkCallLimits (name : string, args : SqliteValue.value list) : unit =
        let
          val argLim = !(#limitFunctionArg db)
          val () =
            if List.length args > argLim then
              raise SqliteBuiltins.TooBig ("too many arguments on function " ^ name)
            else ()
          val ln = norm name
          val () =
            if ln = "like" orelse ln = "glob" then
              case args of
                SqliteValue.Text pat :: _ =>
                  if String.size pat > !(#limitLikePatternLength db) then
                    raise SqliteBuiltins.TooBig "LIKE or GLOB pattern too complex"
                  else ()
              | _ => ()
            else ()
        in
          ()
        end
      fun callFn (name : string, args : SqliteValue.value list) : SqliteValue.value =
        (checkCallLimits (name, args);
         SqliteBuiltins.evalScalar bCtx (name, args))
      fun callFnWithSubtypes (name : string, taggedArgs : (SqliteValue.value * bool) list)
          : SqliteValue.value * bool =
        (checkCallLimits (name, List.map #1 taggedArgs);
         SqliteBuiltins.evalScalarWithSubtypes bCtx (name, taggedArgs))
      fun getCollation (name : string) : SqliteValue.collation =
        case StringMap.find (!(#collations db), norm name) of
          SOME cmp => cmp
        | NONE => raise SqliteExpr.ExprError ("no such collation sequence: " ^ name)
      fun getParam (p : Q.bind_param) : SqliteValue.value =
        let
          fun atIdx i =
            if i >= 1 andalso i <= Vector.length bindVec then Vector.sub (bindVec, i - 1)
            else SqliteValue.Null
        in
          case p of
            Q.ParamAnon i => atIdx i
          | Q.ParamNumbered i => atIdx i
          | Q.ParamNamed s =>
              case StringMap.find (named, s) of
                SOME i => atIdx i
              | NONE => SqliteValue.Null
        end
      fun getLimits () : SqliteExpr.limits =
        {maxLength = SOME (!(#maxLength (#dml db))),
         maxLikePatternLength = SOME (!(#limitLikePatternLength db))}
    in
      {callFn = callFn,
       evalSubquery = fn _ => raise SqliteExpr.ExprError "subquery evaluation hook not configured",
       evalMatch = fn (opName, _, _) =>
         raise SqliteExpr.ExprError ("unable to use function " ^ opName ^ " in the requested context"),
       evalJsonArrow = SqliteBuiltins.evalJsonArrow,
       getCollation = getCollation,
       getParam = getParam,
       callFnWithSubtypes = SOME callFnWithSubtypes,
       evalJsonArrowWithSubtype = SOME SqliteBuiltins.evalJsonArrowWithSubtype,
       getLimits = SOME getLimits}
    end

  fun makeExprHooksForDb (db : db) : SqliteExpr.eval_hooks =
    makeExprHooksWithParams (db, Vector.fromList [], StringMap.empty)

  fun makeProgressCheck (db : db) : (unit -> bool) =
    fn () =>
      if !(#interrupted db) then true
      else
        let
          val n = !(#stepCount db) + 1
          val () = #stepCount db := n
        in
          if n > !(#limitVdbeOp db) then true
          else
            case !(#progressHandler db) of
              SOME (interval, h) =>
                if interval > 0 andalso n mod interval = 0 then h ()
                else false
            | NONE => false
        end

  fun isCustomAggFn (db : db) (name : string) : bool =
    let
      val k = norm name
    in
      Option.isSome (StringMap.find (!(#aggFns db), k)) orelse
      Option.isSome (StringMap.find (!(#winFns db), k))
    end

  (* ====================================================================== *)
  (* AST Parameter Collection & Validation                                  *)
  (* ====================================================================== *)

  fun collectParamsNonSelect (st : Q.stmt) : int * int StringMap.map =
    let
      val maxIdx = ref 0
      val named = ref StringMap.empty
      fun visitExpr (pass2 : bool) (e : Q.expr) : unit =
        let
          val recE = visitExpr pass2
          val recS = visitSelect pass2
        in
          case e of
            Q.ELiteral _ => ()
          | Q.EParam (Q.ParamAnon i) => if i > !maxIdx then maxIdx := i else ()
          | Q.EParam (Q.ParamNumbered i) => if i > !maxIdx then maxIdx := i else ()
          | Q.EParam (Q.ParamNamed s) =>
              if pass2 then
                case StringMap.find (!named, s) of
                  SOME _ => ()
                | NONE =>
                    let val nx = !maxIdx + 1
                    in maxIdx := nx; named := StringMap.insert (!named, s, nx)
                    end
              else ()
          | Q.EColumn _ => ()
          | Q.EUnary (_, x) => recE x
          | Q.EBinary (_, l, r) => (recE l; recE r)
          | Q.ECollate (x, _) => recE x
          | Q.EBetween {value, low, high, ...} => (recE value; recE low; recE high)
          | Q.EInList {value, items, ...} => (recE value; List.app recE items)
          | Q.EInSelect {value, query, ...} => (recE value; recS query)
          | Q.EInTable {value, args, ...} => (recE value; Option.app (List.app recE) args)
          | Q.ELike {value, pattern, escape, ...} => (recE value; recE pattern; Option.app recE escape)
          | Q.EMatch {value, pattern, ...} => (recE value; recE pattern)
          | Q.EIsNull {value, ...} => recE value
          | Q.ECast (x, _) => recE x
          | Q.ECase {operand, whens, elseExpr} =>
              (Option.app recE operand;
               List.app (fn (w, t) => (recE w; recE t)) whens;
               Option.app recE elseExpr)
          | Q.ECall {args, filter, over, ...} =>
              (List.app recE args;
               Option.app recE filter;
               Option.app (visitWinSpec pass2) over)
          | Q.ESubquery q => recS q
          | Q.EExists {query, ...} => recS query
          | Q.ERaise _ => ()
          | Q.ETuple xs => List.app recE xs
        end
      and visitWinSpec (pass2 : bool) (Q.WindowSpec {partitionBy, orderBy, frame, ...}) : unit =
        (List.app (visitExpr pass2) partitionBy;
         List.app (fn Q.OrderTerm {expr, ...} => visitExpr pass2 expr) orderBy;
         Option.app (fn fr =>
           (case #start fr of Q.Preceding e => visitExpr pass2 e | Q.Following e => visitExpr pass2 e | _ => ();
            case #finish fr of
              SOME (Q.Preceding e) => visitExpr pass2 e
            | SOME (Q.Following e) => visitExpr pass2 e
            | _ => ())) frame)
      and visitTableRef (pass2 : bool) (tr : Q.table_ref) : unit =
        case tr of
          Q.FromTable {args, ...} => Option.app (List.app (visitExpr pass2)) args
        | Q.FromSubquery {query, ...} => visitSelect pass2 query
        | Q.FromJoin {left, right, on, ...} =>
            (visitTableRef pass2 left; visitTableRef pass2 right; Option.app (visitExpr pass2) on)
      and visitCore (pass2 : bool) (sc : Q.select_core) : unit =
        case sc of
          Q.ValuesCore rows => List.app (List.app (visitExpr pass2)) rows
        | Q.SelectCore {columns, from, whereExpr, groupBy, having, windows, ...} =>
            (List.app (fn Q.ResExpr (e, _) => visitExpr pass2 e | _ => ()) columns;
             Option.app (visitTableRef pass2) from;
             Option.app (visitExpr pass2) whereExpr;
             List.app (visitExpr pass2) groupBy;
             Option.app (visitExpr pass2) having;
             List.app (fn (_, ws) => visitWinSpec pass2 ws) windows)
      and visitSelect (pass2 : bool) (Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) : unit =
        (List.app (fn Q.Cte {query, ...} => visitSelect pass2 query) ctes;
         visitCore pass2 head;
         List.app (fn (_, c) => visitCore pass2 c) compounds;
         List.app (fn Q.OrderTerm {expr, ...} => visitExpr pass2 expr) orderBy;
         Option.app (fn {count, offset} =>
           (visitExpr pass2 count; Option.app (visitExpr pass2) offset)) limit)
      and visitStmt (pass2 : bool) (s : Q.stmt) : unit =
        case s of
          Q.SSelect q => visitSelect pass2 q
        | Q.SInsert {ctes, source, upserts, returning, ...} =>
            (List.app (fn Q.Cte {query, ...} => visitSelect pass2 query) ctes;
             Option.app (visitSelect pass2) source;
             List.app (fn Q.Upsert {targetWhere, doUpdate, ...} =>
               (Option.app (visitExpr pass2) targetWhere;
                Option.app (fn {sets, whereExpr} =>
                  (List.app (fn (_, rhs) => visitExpr pass2 rhs) sets;
                   Option.app (visitExpr pass2) whereExpr)) doUpdate)) upserts;
             List.app (fn Q.ResExpr (e, _) => visitExpr pass2 e | _ => ()) returning)
        | Q.SUpdate {ctes, sets, from, whereExpr, returning, orderBy, limit, ...} =>
            (List.app (fn Q.Cte {query, ...} => visitSelect pass2 query) ctes;
             List.app (fn (_, rhs) => visitExpr pass2 rhs) sets;
             Option.app (visitTableRef pass2) from;
             Option.app (visitExpr pass2) whereExpr;
             List.app (fn Q.ResExpr (e, _) => visitExpr pass2 e | _ => ()) returning;
             List.app (fn Q.OrderTerm {expr, ...} => visitExpr pass2 expr) orderBy;
             Option.app (fn {count, offset} =>
               (visitExpr pass2 count; Option.app (visitExpr pass2) offset)) limit)
        | Q.SDelete {ctes, whereExpr, returning, orderBy, limit, ...} =>
            (List.app (fn Q.Cte {query, ...} => visitSelect pass2 query) ctes;
             Option.app (visitExpr pass2) whereExpr;
             List.app (fn Q.ResExpr (e, _) => visitExpr pass2 e | _ => ()) returning;
             List.app (fn Q.OrderTerm {expr, ...} => visitExpr pass2 expr) orderBy;
             Option.app (fn {count, offset} =>
               (visitExpr pass2 count; Option.app (visitExpr pass2) offset)) limit)
        | Q.SCreateTable {asSelect, ...} => Option.app (visitSelect pass2) asSelect
        | Q.SAttach {expr, ...} => visitExpr pass2 expr
        | Q.SVacuum {into, ...} => Option.app (visitExpr pass2) into
        | Q.SExplain {stmt = inner, ...} => visitStmt pass2 inner
        | _ => ()
    in
      visitStmt false st;
      visitStmt true st;
      (!maxIdx, !named)
    end

  fun validateStmtLimits (db : db, st : Q.stmt) : unit =
    let
      val maxCol = !(#limitColumn db)
      val maxComp = !(#limitCompoundSelect db)
      val maxArgs = !(#limitFunctionArg db)
      val maxLike = !(#limitLikePatternLength db)
      val maxDepth = !(#maxExprDepth (#dml db))

      fun checkExprDepth (d : int) (e : Q.expr) : unit =
        if d > maxDepth then
          raiseSqlite (ErrError, "Expression tree is too large (maximum depth " ^ Int.toString maxDepth ^ ")")
        else
          let
            val recE = checkExprDepth (d + 1)
            fun checkFrameBound (b : Q.frame_bound) =
              case b of
                Q.Preceding e => recE e
              | Q.Following e => recE e
              | _ => ()
          in
            case e of
              Q.ELiteral _ => ()
            | Q.EParam _ => ()
            | Q.EColumn _ => ()
            | Q.EUnary (_, x) => recE x
            | Q.EBinary (_, l, r) => (recE l; recE r)
            | Q.ECollate (x, _) => recE x
            | Q.EBetween {value, low, high, ...} => (recE value; recE low; recE high)
            | Q.EInList {value, items, ...} => (recE value; List.app recE items)
            | Q.EInSelect {value, query, ...} => (recE value; checkSelectDepth (d + 1) query)
            | Q.EInTable {value, args, ...} => (recE value; Option.app (List.app recE) args)
            | Q.ELike {value, pattern, escape, ...} =>
                (recE value;
                 recE pattern;
                 (case pattern of
                    Q.ELiteral (SqliteValue.Text pat) =>
                      if String.size pat > maxLike then
                        raiseSqlite (ErrTooBig, "LIKE or GLOB pattern too complex")
                      else ()
                  | _ => ());
                 Option.app recE escape)
            | Q.EMatch {value, pattern, ...} => (recE value; recE pattern)
            | Q.EIsNull {value, ...} => recE value
            | Q.ECast (x, _) => recE x
            | Q.ECase {operand, whens, elseExpr} =>
                (Option.app recE operand;
                 List.app (fn (w, t) => (recE w; recE t)) whens;
                 Option.app recE elseExpr)
            | Q.ECall {name, args, filter, over, ...} =>
                (if List.length args > maxArgs then
                   raiseSqlite (ErrTooBig, "too many arguments on function " ^ name)
                 else ();
                 List.app recE args;
                 Option.app recE filter;
                 Option.app (fn Q.WindowSpec {partitionBy, orderBy, frame, ...} =>
                   (List.app recE partitionBy;
                    List.app (fn Q.OrderTerm {expr, ...} => recE expr) orderBy;
                    Option.app (fn {start, finish, ...} =>
                      (checkFrameBound start; Option.app checkFrameBound finish)) frame)) over)
            | Q.ESubquery q => checkSelectDepth (d + 1) q
            | Q.EExists {query, ...} => checkSelectDepth (d + 1) query
            | Q.ERaise _ => ()
            | Q.ETuple xs => List.app recE xs
          end

      and checkExpr (e : Q.expr) : unit = checkExprDepth 0 e

      and checkTableRefDepth (d : int) (tr : Q.table_ref) : unit =
        if d > maxDepth then
          raiseSqlite (ErrError, "Expression tree is too large (maximum depth " ^ Int.toString maxDepth ^ ")")
        else
          case tr of
            Q.FromTable {args, ...} => Option.app (List.app (checkExprDepth (d + 1))) args
          | Q.FromSubquery {query, ...} => checkSelectDepth (d + 1) query
          | Q.FromJoin {left, right, on, ...} =>
              (checkTableRefDepth (d + 1) left;
               checkTableRefDepth (d + 1) right;
               Option.app (checkExprDepth (d + 1)) on)

      and checkTableRef (tr : Q.table_ref) : unit = checkTableRefDepth 0 tr

      and checkCoreDepth (d : int) (sc : Q.select_core) : unit =
        if d > maxDepth then
          raiseSqlite (ErrError, "Expression tree is too large (maximum depth " ^ Int.toString maxDepth ^ ")")
        else
          let val recE = checkExprDepth (d + 1)
          in
            case sc of
              Q.ValuesCore rows =>
                (case rows of
                   r :: _ =>
                     if List.length r > maxCol then
                       raiseSqlite (ErrTooBig, "too many columns in VALUES")
                     else ()
                 | [] => ();
                 List.app (List.app recE) rows)
            | Q.SelectCore {columns, from, whereExpr, groupBy, having, ...} =>
                (if List.length columns > maxCol then
                   raiseSqlite (ErrTooBig, "too many columns in result set")
                 else if List.length groupBy > maxCol then
                   raiseSqlite (ErrTooBig, "too many terms in GROUP BY clause")
                 else ();
                 List.app (fn Q.ResExpr (e, _) => recE e | _ => ()) columns;
                 Option.app (checkTableRefDepth (d + 1)) from;
                 Option.app recE whereExpr;
                 List.app recE groupBy;
                 Option.app recE having)
          end

      and checkSelectDepth (d : int) (Q.SelectStmt {ctes, head, compounds, orderBy, limit, ...}) : unit =
        if d > maxDepth then
          raiseSqlite (ErrError, "Expression tree is too large (maximum depth " ^ Int.toString maxDepth ^ ")")
        else
          (if 1 + List.length compounds > maxComp then
             raiseSqlite (ErrError, "too many terms in compound SELECT")
           else if List.length orderBy > maxCol then
             raiseSqlite (ErrTooBig, "too many terms in ORDER BY clause")
           else ();
           List.app (fn Q.Cte {query, ...} => checkSelectDepth (d + 1) query) ctes;
           checkCoreDepth (d + 1) head;
           List.app (fn (_, c) => checkCoreDepth (d + 1) c) compounds;
           List.app (fn Q.OrderTerm {expr, ...} => checkExprDepth (d + 1) expr) orderBy;
           Option.app (fn {count, offset} =>
             (checkExprDepth (d + 1) count; Option.app (checkExprDepth (d + 1)) offset)) limit)

      and checkSelect (q : Q.select_stmt) : unit = checkSelectDepth 0 q
    in
      case st of
        Q.SSelect q => checkSelect q
      | Q.SCreateTable {columns, asSelect, ...} =>
          (if List.length columns > maxCol then
             raiseSqlite (ErrTooBig, "too many columns on table")
           else ();
           Option.app checkSelect asSelect)
      | Q.SInsert {ctes, source, upserts, returning, ...} =>
          (List.app (fn Q.Cte {query, ...} => checkSelect query) ctes;
           Option.app checkSelect source;
           List.app (fn Q.Upsert {targetWhere, doUpdate, ...} =>
             (Option.app checkExpr targetWhere;
              Option.app (fn {sets, whereExpr} =>
                (List.app (fn (_, rhs) => checkExpr rhs) sets;
                 Option.app checkExpr whereExpr)) doUpdate)) upserts;
           List.app (fn Q.ResExpr (e, _) => checkExpr e | _ => ()) returning)
      | Q.SUpdate {ctes, sets, from, whereExpr, returning, orderBy, limit, ...} =>
          (List.app (fn Q.Cte {query, ...} => checkSelect query) ctes;
           List.app (fn (_, rhs) => checkExpr rhs) sets;
           Option.app checkTableRef from;
           Option.app checkExpr whereExpr;
           List.app (fn Q.ResExpr (e, _) => checkExpr e | _ => ()) returning;
           List.app (fn Q.OrderTerm {expr, ...} => checkExpr expr) orderBy;
           Option.app (fn {count, offset} =>
             (checkExpr count; Option.app checkExpr offset)) limit)
      | Q.SDelete {ctes, whereExpr, returning, orderBy, limit, ...} =>
          (List.app (fn Q.Cte {query, ...} => checkSelect query) ctes;
           Option.app checkExpr whereExpr;
           List.app (fn Q.ResExpr (e, _) => checkExpr e | _ => ()) returning;
           List.app (fn Q.OrderTerm {expr, ...} => checkExpr expr) orderBy;
           Option.app (fn {count, offset} =>
             (checkExpr count; Option.app checkExpr offset)) limit)
      | Q.SCreateIndex {columns, whereExpr, ...} =>
          (if List.length columns > maxCol then
             raiseSqlite (ErrTooBig, "too many columns in index")
           else ();
           Option.app checkExpr whereExpr)
      | Q.SAlterTable {schema, table, action = Q.AlterAddColumn _} =>
          let
            val tblOpt =
              case schema of
                SOME s =>
                  (case D.findDbEntry (#dml db, s) of
                     SOME d => S.findTable (D.refreshEntryCatalog d, table)
                   | NONE => NONE)
              | NONE =>
                  let
                    fun find [] = NONE
                      | find (d :: rest) =
                          case S.findTable (D.refreshEntryCatalog d, table) of
                            SOME t => SOME t
                          | NONE => find rest
                  in
                    find (D.searchOrderEntries (#dml db))
                  end
          in
            case tblOpt of
              SOME tbl =>
                if List.length (#columns tbl) + 1 > maxCol then
                  raiseSqlite (ErrTooBig, "too many columns on " ^ table)
                else ()
            | NONE => ()
          end
      | Q.SExplain {stmt = inner, ...} => validateStmtLimits (db, inner)
      | _ => ()
    end

  (* ====================================================================== *)
  (* Authorizer Checks & AuthIgnore Rewriting                               *)
  (* ====================================================================== *)

  fun authorizeAndRewrite (db : db, st : Q.stmt) : Q.stmt option =
    case !(#authorizer db) of
      NONE => SOME st
    | SOME auth =>
        let
          val ignoreTop = ref false
          fun callAuth (act : auth_action, a1 : string option, a2 : string option, dbNm : string option) : auth_result =
            let val res = auth {action = act, arg1 = a1, arg2 = a2, dbName = dbNm, triggerOrView = NONE}
            in
              case res of
                AuthDeny => raiseSqlite (ErrAuth, "not authorized")
              | _ => res
            end
          fun checkMustOk (act, a1, a2, dbNm) =
            case callAuth (act, a1, a2, dbNm) of
              AuthIgnore => ignoreTop := true
            | _ => ()

          fun rwExpr (tblDefault : string option) (e : Q.expr) : Q.expr =
            let val self = rwExpr tblDefault
            in
              case e of
                Q.EColumn {schema, table, column} =>
                  let val tOpt = case table of SOME t => SOME t | NONE => tblDefault
                  in
                    case callAuth (AuthRead, tOpt, SOME column, schema) of
                      AuthIgnore => Q.ELiteral SqliteValue.Null
                    | _ => e
                  end
              | Q.EUnary (u, x) => Q.EUnary (u, self x)
              | Q.EBinary (b, l, r) => Q.EBinary (b, self l, self r)
              | Q.ECollate (x, c) => Q.ECollate (self x, c)
              | Q.EBetween {value, negated, low, high} =>
                  Q.EBetween {value = self value, negated = negated, low = self low, high = self high}
              | Q.EInList {value, negated, items} =>
                  Q.EInList {value = self value, negated = negated, items = List.map self items}
              | Q.EInSelect {value, negated, query} =>
                  Q.EInSelect {value = self value, negated = negated, query = rwSelect query}
              | Q.EInTable {value, negated, schema, table, args} =>
                  Q.EInTable {value = self value, negated = negated, schema = schema, table = table,
                              args = Option.map (List.map self) args}
              | Q.ELike {value, negated, pattern, escape, isGlob} =>
                  Q.ELike {value = self value, negated = negated, pattern = self pattern,
                           escape = Option.map self escape, isGlob = isGlob}
              | Q.EMatch {value, negated, pattern, matchOp} =>
                  Q.EMatch {value = self value, negated = negated, pattern = self pattern, matchOp = matchOp}
              | Q.EIsNull {value, negated} => Q.EIsNull {value = self value, negated = negated}
              | Q.ECast (x, t) => Q.ECast (self x, t)
              | Q.ECase {operand, whens, elseExpr} =>
                  Q.ECase
                    {operand = Option.map self operand,
                     whens = List.map (fn (w, t) => (self w, self t)) whens,
                     elseExpr = Option.map self elseExpr}
              | Q.ECall {name, distinct, args, star, filter, over} =>
                  (case callAuth (AuthFunction, NONE, SOME name, NONE) of
                     AuthIgnore => Q.ELiteral SqliteValue.Null
                   | _ =>
                       Q.ECall
                         {name = name, distinct = distinct, args = List.map self args, star = star,
                          filter = Option.map self filter, over = Option.map (rwWin tblDefault) over})
              | Q.ESubquery q => Q.ESubquery (rwSelect q)
              | Q.EExists {negated, query} => Q.EExists {negated = negated, query = rwSelect query}
              | Q.ETuple xs => Q.ETuple (List.map self xs)
              | _ => e
            end
          and rwWin tblDef (Q.WindowSpec {baseName, partitionBy, orderBy, frame}) =
            Q.WindowSpec
              {baseName = baseName,
               partitionBy = List.map (rwExpr tblDef) partitionBy,
               orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                 Q.OrderTerm {expr = rwExpr tblDef expr, order = order, nulls = nulls}) orderBy,
               frame = frame}
          and findVisibleTableCols (schemaOpt : string option, tblName : string) : string list option =
            let
              fun fromEntry (de : D.db_entry) : string list option =
                let
                  val tblOpt =
                    case S.findTable (!(#catalog de), tblName) of
                      SOME t => SOME t
                    | NONE => S.findTable (D.refreshEntryCatalog de, tblName)
                in
                  Option.map (fn (tbl : S.table_info) =>
                    List.mapPartial (fn (c : S.column_info) =>
                      if #hidden c then NONE else SOME (#name c)) (#columns tbl)) tblOpt
                end
            in
              case schemaOpt of
                SOME s =>
                  (case D.findDbEntry (#dml db, s) of
                     SOME de => fromEntry de
                   | NONE => NONE)
              | NONE =>
                  let
                    fun find [] = NONE
                      | find (de :: rest) =
                          case fromEntry de of
                            SOME cs => SOME cs
                          | NONE => find rest
                  in
                    find (D.searchOrderEntries (#dml db))
                  end
            end

          and collectFromTables (trOpt : Q.table_ref option)
              : (string option * string * string) list * bool =
            let
              fun go (Q.FromTable {schema, name, alias, ...}) =
                    ([(schema, name, Option.getOpt (alias, name))], true)
                | go (Q.FromSubquery _) = ([], false)
                | go (Q.FromJoin {left, right, natural, using, ...}) =
                    let
                      val (lt, lo) = go left
                      val (rt, ro) = go right
                      val plain = lo andalso ro andalso not natural andalso not (Option.isSome using)
                    in
                      (lt @ rt, plain)
                    end
            in
              case trOpt of
                NONE => ([], true)
              | SOME tr => go tr
            end

          and expandTableStar (schemaOpt : string option, realTbl : string, qualOpt : string option)
              : Q.result_column list option =
            case findVisibleTableCols (schemaOpt, realTbl) of
              NONE => NONE
            | SOME colNames =>
                let
                  val anyIgnored = ref false
                  val expanded =
                    List.map (fn cn =>
                      case callAuth (AuthRead, SOME realTbl, SOME cn, schemaOpt) of
                        AuthIgnore =>
                          (anyIgnored := true;
                           Q.ResExpr (Q.ELiteral SqliteValue.Null, SOME cn))
                      | _ =>
                          Q.ResExpr (Q.EColumn {schema = NONE, table = qualOpt, column = cn}, SOME cn))
                      colNames
                in
                  if !anyIgnored then SOME expanded else NONE
                end

          and firstTableName (trOpt : Q.table_ref option) : string option =
            case trOpt of
              SOME (Q.FromTable {name, ...}) => SOME name
            | _ => NONE
          and rwTableRef (tr : Q.table_ref) : Q.table_ref =
            case tr of
              Q.FromTable {schema, name, args, alias, indexedBy, notIndexed} =>
                Q.FromTable {schema = schema, name = name,
                             args = Option.map (List.map (rwExpr NONE)) args,
                             alias = alias, indexedBy = indexedBy, notIndexed = notIndexed}
            | Q.FromSubquery {query, alias} =>
                Q.FromSubquery {query = rwSelect query, alias = alias}
            | Q.FromJoin {left, kind, natural, right, on, using} =>
                Q.FromJoin {left = rwTableRef left, kind = kind, natural = natural,
                            right = rwTableRef right, on = Option.map (rwExpr NONE) on, using = using}
          and rwCore (sc : Q.select_core) : Q.select_core =
            case sc of
              Q.ValuesCore rows => Q.ValuesCore (List.map (List.map (rwExpr NONE)) rows)
            | Q.SelectCore {distinct, columns, from, whereExpr, groupBy, having, windows} =>
                let
                  val tDef = firstTableName from
                  val rwe = rwExpr tDef
                  val (fromTables, allPlainTables) = collectFromTables from
                  fun rwResCol rc =
                    case rc of
                      Q.ResExpr (e, a) => [Q.ResExpr (rwe e, a)]
                    | Q.ResTableAll qName =>
                        (case List.find (fn (_, _, qual) => norm qual = norm qName) fromTables of
                           SOME (sOpt, realTbl, qual) =>
                             (case expandTableStar (sOpt, realTbl, SOME qual) of
                                SOME exp => exp
                              | NONE => [rc])
                         | NONE => [rc])
                    | Q.ResAll =>
                        let
                          val anyIgnored = ref false
                          val perTable =
                            List.map (fn (sOpt, realTbl, qual) =>
                              case expandTableStar (sOpt, realTbl, SOME qual) of
                                SOME exp => (anyIgnored := true; SOME exp)
                              | NONE =>
                                  Option.map (fn cs =>
                                    List.map (fn cn =>
                                      Q.ResExpr (Q.EColumn {schema = NONE, table = SOME qual, column = cn}, SOME cn)) cs)
                                    (findVisibleTableCols (sOpt, realTbl))) fromTables
                        in
                          if !anyIgnored andalso allPlainTables andalso List.all Option.isSome perTable then
                            List.concat (List.map Option.valOf perTable)
                          else [rc]
                        end
                in
                  Q.SelectCore
                    {distinct = distinct,
                     columns = List.concat (List.map rwResCol columns),
                     from = Option.map rwTableRef from,
                     whereExpr = Option.map rwe whereExpr,
                     groupBy = List.map rwe groupBy,
                     having = Option.map rwe having,
                     windows = List.map (fn (wn, ws) => (wn, rwWin tDef ws)) windows}
                end
          and rwSelect (Q.SelectStmt {recursive, ctes, head, compounds, orderBy, limit}) : Q.select_stmt =
            (checkMustOk (AuthSelect, NONE, NONE, NONE);
             if recursive then checkMustOk (AuthRecursive, NONE, NONE, NONE) else ();
             Q.SelectStmt
               {recursive = recursive,
                ctes = List.map (fn Q.Cte {name, columns, materialized, query} =>
                  Q.Cte {name = name, columns = columns, materialized = materialized,
                         query = rwSelect query}) ctes,
                head = rwCore head,
                compounds = List.map (fn (opk, c) => (opk, rwCore c)) compounds,
                orderBy = List.map (fn Q.OrderTerm {expr, order, nulls} =>
                  Q.OrderTerm {expr = rwExpr NONE expr, order = order, nulls = nulls}) orderBy,
                limit = Option.map (fn {count, offset} =>
                  {count = rwExpr NONE count, offset = Option.map (rwExpr NONE) offset}) limit})

          fun rwRet (schemaOpt : string option, table : string) =
            List.concat o List.map (fn rc =>
              case rc of
                Q.ResExpr (e, a) => [Q.ResExpr (rwExpr (SOME table) e, a)]
              | Q.ResAll => Option.getOpt (expandTableStar (schemaOpt, table, NONE), [rc])
              | Q.ResTableAll _ => Option.getOpt (expandTableStar (schemaOpt, table, NONE), [rc]))
          fun rwOrd tDef =
            List.map (fn Q.OrderTerm {expr, order, nulls} =>
              Q.OrderTerm {expr = rwExpr tDef expr, order = order, nulls = nulls})
          fun rwLim tDef =
            Option.map (fn {count, offset} =>
              {count = rwExpr tDef count, offset = Option.map (rwExpr tDef) offset})

          val rwSt =
            case st of
              Q.SSelect q => Q.SSelect (rwSelect q)
            | Q.SInsert {recursive, ctes, conflict, schema, table, alias, columns, source, upserts, returning} =>
                (checkMustOk (AuthInsert, SOME table, NONE, schema);
                 Q.SInsert
                   {recursive = recursive,
                    ctes = List.map (fn Q.Cte {name, columns = cs, materialized, query} =>
                      Q.Cte {name = name, columns = cs, materialized = materialized, query = rwSelect query}) ctes,
                    conflict = conflict, schema = schema, table = table, alias = alias,
                    columns = columns, source = Option.map rwSelect source,
                    upserts = List.map (fn Q.Upsert {targetCols, targetWhere, doUpdate} =>
                      Q.Upsert
                        {targetCols = targetCols,
                         targetWhere = Option.map (rwExpr (SOME table)) targetWhere,
                         doUpdate = Option.map (fn {sets, whereExpr} =>
                           {sets = List.map (fn (cs, rhs) =>
                              (List.app (fn c => checkMustOk (AuthUpdate, SOME table, SOME c, schema)) cs;
                               (cs, rwExpr (SOME table) rhs))) sets,
                            whereExpr = Option.map (rwExpr (SOME table)) whereExpr}) doUpdate}) upserts,
                    returning = rwRet (schema, table) returning})
            | Q.SUpdate {recursive, ctes, conflict, schema, table, alias, sets, from, whereExpr, returning, orderBy, limit} =>
                (List.app (fn (cs, _) =>
                   List.app (fn c => checkMustOk (AuthUpdate, SOME table, SOME c, schema)) cs) sets;
                 if List.null sets then checkMustOk (AuthUpdate, SOME table, NONE, schema) else ();
                 Q.SUpdate
                   {recursive = recursive,
                    ctes = List.map (fn Q.Cte {name, columns = cs, materialized, query} =>
                      Q.Cte {name = name, columns = cs, materialized = materialized, query = rwSelect query}) ctes,
                    conflict = conflict, schema = schema, table = table, alias = alias,
                    sets = List.map (fn (cs, rhs) => (cs, rwExpr (SOME table) rhs)) sets,
                    from = Option.map rwTableRef from,
                    whereExpr = Option.map (rwExpr (SOME table)) whereExpr,
                    returning = rwRet (schema, table) returning,
                    orderBy = rwOrd (SOME table) orderBy,
                    limit = rwLim (SOME table) limit})
            | Q.SDelete {recursive, ctes, schema, table, alias, whereExpr, returning, orderBy, limit} =>
                (checkMustOk (AuthDelete, SOME table, NONE, schema);
                 Q.SDelete
                   {recursive = recursive,
                    ctes = List.map (fn Q.Cte {name, columns = cs, materialized, query} =>
                      Q.Cte {name = name, columns = cs, materialized = materialized, query = rwSelect query}) ctes,
                    schema = schema, table = table, alias = alias,
                    whereExpr = Option.map (rwExpr (SOME table)) whereExpr,
                    returning = rwRet (schema, table) returning,
                    orderBy = rwOrd (SOME table) orderBy,
                    limit = rwLim (SOME table) limit})
            | Q.SCreateTable {temp, ifNotExists, schema, name, columns, constraints, withoutRowid, strict, asSelect} =>
                let val dbNm = case schema of SOME _ => schema | NONE => SOME (if temp then "temp" else "main")
                in checkMustOk (AuthCreateTable, SOME name, NONE, dbNm);
                   Q.SCreateTable
                     {temp = temp, ifNotExists = ifNotExists, schema = schema, name = name,
                      columns = columns, constraints = constraints,
                      withoutRowid = withoutRowid, strict = strict,
                      asSelect = Option.map rwSelect asSelect}
                end
            | Q.SCreateVirtualTable {schema, name, ...} =>
                (checkMustOk (AuthCreateTable, SOME name, NONE, Option.map (fn x => x) schema); st)
            | Q.SCreateIndex {schema, name, table, ...} =>
                (checkMustOk (AuthCreateIndex, SOME name, SOME table, schema); st)
            | Q.SCreateView {temp, ifNotExists, schema, name, columns, query} =>
                let val dbNm = case schema of SOME _ => schema | NONE => SOME (if temp then "temp" else "main")
                in checkMustOk (AuthCreateView, SOME name, NONE, dbNm);
                   Q.SCreateView
                     {temp = temp, ifNotExists = ifNotExists, schema = schema,
                      name = name, columns = columns, query = rwSelect query}
                end
            | Q.SCreateTrigger {temp, schema, name, table, ...} =>
                let val dbNm = case schema of SOME _ => schema | NONE => SOME (if temp then "temp" else "main")
                in checkMustOk (AuthCreateTrigger, SOME name, SOME table, dbNm); st
                end
            | Q.SAlterTable {schema, table, ...} =>
                let val dbNm = Option.getOpt (schema, "main")
                in checkMustOk (AuthAlterTable, SOME dbNm, SOME table, SOME dbNm); st
                end
            | Q.SDrop {kind, schema, name, ...} =>
                let
                  val act =
                    case Ascii.toUpper kind of
                      "INDEX" => AuthDropIndex
                    | "VIEW" => AuthDropView
                    | "TRIGGER" => AuthDropTrigger
                    | _ => AuthDropTable
                in
                  checkMustOk (act, SOME name, NONE, schema);
                  st
                end
            | Q.SBegin _ => (checkMustOk (AuthTransaction, SOME "BEGIN", NONE, NONE); st)
            | Q.SCommit => (checkMustOk (AuthTransaction, SOME "COMMIT", NONE, NONE); st)
            | Q.SRollback NONE => (checkMustOk (AuthTransaction, SOME "ROLLBACK", NONE, NONE); st)
            | Q.SRollback (SOME sp) => (checkMustOk (AuthSavepoint, SOME "ROLLBACK", SOME sp, NONE); st)
            | Q.SSavepoint sp => (checkMustOk (AuthSavepoint, SOME "BEGIN", SOME sp, NONE); st)
            | Q.SRelease sp => (checkMustOk (AuthSavepoint, SOME "RELEASE", SOME sp, NONE); st)
            | Q.SPragma {schema, name, value} =>
                let val arg2 = Option.map (fn pv => case pv of Q.PragmaIdent s => s | Q.PragmaLiteral v => SqliteValue.toText v) value
                in checkMustOk (AuthPragma, SOME name, arg2, schema); st
                end
            | Q.SAttach {expr, ...} =>
                let val pStr = case expr of Q.ELiteral v => SOME (SqliteValue.toText v) | _ => NONE
                in checkMustOk (AuthAttach, pStr, NONE, NONE); st
                end
            | Q.SDetach nm => (checkMustOk (AuthDetach, SOME nm, NONE, NONE); st)
            | Q.SAnalyze {schema, target} => (checkMustOk (AuthAnalyze, target, NONE, schema); st)
            | Q.SReindex {schema, target} => (checkMustOk (AuthReindex, target, NONE, schema); st)
            | Q.SVacuum _ => st
            | Q.SExplain {queryPlan, stmt = inner} =>
                (case authorizeAndRewrite (db, inner) of
                   NONE => (ignoreTop := true; st)
                 | SOME inner' => Q.SExplain {queryPlan = queryPlan, stmt = inner'})
        in
          if !ignoreTop then NONE else SOME rwSt
        end

  (* ====================================================================== *)
  (* Index Backfill & ANALYZE Persistence                                   *)
  (* ====================================================================== *)

  fun populateSingleIndex (db : db, d : D.db_entry, tbl : S.table_info, ix : S.index_info) : unit =
    if #rootPage ix = 0w0 orelse (#withoutRowid tbl andalso #isPrimaryKey ix) then ()
    else
      let
        val bt = #btree d
        val p = #pager d
        val hdr = SqlitePager.dbHeader p
        val enc = #textEncoding hdr
        val hooks = makeExprHooksForDb db
        val kind = if #withoutRowid tbl then SqliteBtree.IndexTree else SqliteBtree.TableTree
        val tblCmpOpt =
          if #withoutRowid tbl then
            case List.find (fn (i : S.index_info) => #isPrimaryKey i) (#indexes tbl) of
              SOME pkIdx => SOME (S.indexKeyCmp (tbl, pkIdx, #getCollation hooks))
            | NONE => NONE
          else NONE
        val idxCmp = S.indexKeyCmp (tbl, ix, #getCollation hooks)
        val tCur = SqliteBtree.openCursor
          {tree = bt, root = #rootPage tbl, kind = kind, cmp = tblCmpOpt, writable = false}
        val iCur = SqliteBtree.openCursor
          {tree = bt, root = #rootPage ix, kind = SqliteBtree.IndexTree, cmp = SOME idxCmp, writable = true}
        val physIndices = Vector.fromList (S.physicalColIndices tbl)
        val colVec = Vector.fromList (#columns tbl)
        val nCols = Vector.length colVec
        val hasGen = List.exists (fn (c : S.column_info) => Option.isSome (#generated c)) (#columns tbl)
        val wrOrder = if #withoutRowid tbl then S.withoutRowidStorageOrder tbl else []
        val genTbl : S.table_info =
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

        fun decodeColVal (col : S.column_info, raw : SqliteValue.value) : SqliteValue.value =
          case (#affinity col, raw) of
            (SqliteValue.AffinityReal, SqliteValue.Int n) =>
              SqliteValue.Real (Real.fromLargeInt (Int64.toLarge n))
          | _ => raw

        fun decodeRow (ridOpt : Int64.int option, recVals : SqliteValue.value list) : SqliteValue.value list =
          let
            val recVec = Vector.fromList recVals
            val rLen = Vector.length recVec
            val baseList =
              if #withoutRowid tbl then
                let
                  val arr = Array.array (nCols, SqliteValue.Null)
                  fun fill (i, []) = ()
                    | fill (i, logIdx :: rest) =
                        let
                          val col = Vector.sub (colVec, logIdx)
                          val raw =
                            if i < rLen then Vector.sub (recVec, i)
                            else SqliteExpr.evalDefaultExpr hooks (#defaultExpr col)
                        in
                          Array.update (arr, logIdx, decodeColVal (col, raw));
                          fill (i + 1, rest)
                        end
                in
                  fill (0, wrOrder);
                  Array.foldr (op ::) [] arr
                end
              else
                List.tabulate (nCols, fn i =>
                  if #integerPkCol tbl = SOME i then
                    SqliteValue.Int (Option.getOpt (ridOpt, 0))
                  else
                    case Vector.sub (physIndices, i) of
                      NONE => SqliteValue.Null
                    | SOME pi =>
                        let
                          val col = Vector.sub (colVec, i)
                          val raw =
                            if pi < rLen then Vector.sub (recVec, pi)
                            else SqliteExpr.evalDefaultExpr hooks (#defaultExpr col)
                        in
                          decodeColVal (col, raw)
                        end)
          in
            if hasGen then SqliteExpr.evalGeneratedColumns hooks (genTbl, ridOpt, baseList)
            else baseList
          end

        fun insertOne () =
          let
            val ridOpt = if #withoutRowid tbl then NONE else SOME (SqliteBtree.currentRowid tCur)
            val recVals = SqliteBtree.currentRecord tCur
            val fullVals = decodeRow (ridOpt, recVals)
            val env = S.withReadTx (p, fn () =>
              SqliteExpr.tableRowEnv
                {schema = SOME (#schemaName d), table = SOME (#name tbl),
                 tblInfo = tbl, rowVals = fullVals, rowid = ridOpt, outer = NONE})
            val includeIt =
              case #partialWhere ix of
                NONE => true
              | SOME w => SqliteExpr.isTrue hooks env w
          in
            if not includeIt then ()
            else
              let
                val fullValsVec = Vector.fromList fullVals
                val keyCols = List.map (fn (ic : S.index_col_info) =>
                  case #colIdx ic of
                    SOME ci => Vector.sub (fullValsVec, ci)
                  | NONE =>
                      case #expr ic of
                        SOME e => SqliteExpr.eval hooks env e
                      | NONE => SqliteValue.Null) (#cols ix)
                val tailVals =
                  if #withoutRowid tbl then
                    List.map (fn (ci, _, _) => Vector.sub (fullValsVec, ci)) (S.tablePrimaryKeyCols tbl)
                  else
                    [SqliteValue.Int (Option.getOpt (ridOpt, 0))]
                val fullEntry = keyCols @ tailVals
                val nKey = List.length keyCols
                fun checkCurDup () =
                  let
                    val existing = SqliteBtree.currentRecord iCur
                  in
                    if List.length existing >= nKey then
                      let
                        val exPrefix = List.take (existing, nKey)
                        val same =
                          ListPair.all (fn ((ic : S.index_col_info), (a, b)) =>
                            SqliteValue.compareWith (#getCollation hooks (#collation ic)) (a, b) = EQUAL)
                            (#cols ix, ListPair.zip (keyCols, exPrefix))
                      in
                        if same then raise S.SchemaError ("UNIQUE constraint failed: " ^ #name ix)
                        else ()
                      end
                    else ()
                  end
                val () =
                  if #unique ix andalso not (List.exists SqliteValue.isNull keyCols) then
                    case SqliteBtree.seekIndex (iCur, keyCols) of
                      SqliteBtree.Exact =>
                        raise S.SchemaError ("UNIQUE constraint failed: " ^ #name ix)
                    | SqliteBtree.After => checkCurDup ()
                    | SqliteBtree.Before => checkCurDup ()
                    | _ => ()
                  else ()
              in
                SqliteBtree.insertIndex (iCur, fullEntry, SqliteFormat.encodeRecord (enc, fullEntry))
              end
          end

        fun loop () =
          (insertOne ();
           if SqliteBtree.next tCur then loop () else ())
      in
        (if SqliteBtree.first tCur then loop () else ())
        handle ex => (SqliteBtree.closeCursor tCur; SqliteBtree.closeCursor iCur; raise ex);
        SqliteBtree.closeCursor tCur;
        SqliteBtree.closeCursor iCur
      end

  fun persistAnalyze (db : db, d : D.db_entry, targetOpt : string option) : unit =
    let
      val bt = #btree d
      val p = #pager d
      val cat0 = D.refreshEntryCatalog d
      val entries = SqlitePlanInternal.analyze (bt, cat0, targetOpt)
      val cat1 =
        case S.findTable (cat0, "sqlite_stat1") of
          SOME _ => cat0
        | NONE =>
            let
              val rp = SqliteBtree.createTable (bt, SqliteBtree.TableTree)
              val () = SqliteCatalogOps.insertSchemaRow (bt,
                {rowType = "table",
                 name = "sqlite_stat1",
                 tblName = "sqlite_stat1",
                 rootPage = rp,
                 sql = SOME "CREATE TABLE sqlite_stat1(tbl,idx,stat)"})
              val _ = SqliteCatalogOps.bumpSchemaCookie bt
            in
              D.forceReloadCatalog d
            end
    in
      case S.findTable (cat1, "sqlite_stat1") of
        NONE => ()
      | SOME stTbl =>
          let
            val enc = #textEncoding (SqlitePager.dbHeader p)
            val cur = SqliteBtree.openCursor
              {tree = bt, root = #rootPage stTbl, kind = SqliteBtree.TableTree, cmp = NONE, writable = true}
            val ridsToDel = ref []
            fun scanDel () =
              let
                val rid = SqliteBtree.currentRowid cur
                val keepDel =
                  case targetOpt of
                    NONE => true
                  | SOME tgt =>
                      case SqliteBtree.currentRecord cur of
                        SqliteValue.Text tNm :: idxV :: _ =>
                          norm tNm = norm tgt orelse
                          (case idxV of SqliteValue.Text ixNm => norm ixNm = norm tgt | _ => false)
                      | _ => false
              in
                if keepDel then ridsToDel := rid :: !ridsToDel else ();
                if SqliteBtree.next cur then scanDel () else ()
              end
            val () = if SqliteBtree.first cur then scanDel () else ()
            val () = List.app (fn rid =>
              case SqliteBtree.seekRowid (cur, rid) of
                SqliteBtree.Exact => SqliteBtree.deleteCurrent cur
              | _ => ()) (!ridsToDel)
            val nextRid = ref (if SqliteBtree.last cur then SqliteBtree.currentRowid cur + 1 else (1 : Int64.int))
            val () = List.app (fn (e : SqlitePlan.stat1_entry) =>
              let
                val idxVal = case #index e of SOME s => SqliteValue.Text s | NONE => SqliteValue.Null
                val payload = SqliteFormat.encodeRecord (enc,
                  [SqliteValue.Text (#table e), idxVal, SqliteValue.Text (#stat e)])
                val rid = !nextRid
              in
                nextRid := rid + 1;
                SqliteBtree.insertTable (cur, rid, payload)
              end) entries
            val () = SqliteBtree.closeCursor cur
          in
            ()
          end
    end

  (* ====================================================================== *)
  (* Statement Compilation & Execution                                      *)
  (* ====================================================================== *)

  fun resolveTargetDbEntry (db : db, schemaOpt : string option, tempFlag : bool) : D.db_entry =
    if tempFlag then D.getOrCreateTempDb (#dml db)
    else
      case schemaOpt of
        NONE => #main (#dml db)
      | SOME s =>
          if norm s = "temp" then D.getOrCreateTempDb (#dml db)
          else
            case D.findDbEntry (#dml db, s) of
              SOME d => d
            | NONE => raiseSqlite (ErrError, "no such database: " ^ s)

  fun findDbEntryForObject (db : db, schemaOpt : string option, kind : string, name : string) : D.db_entry =
    case schemaOpt of
      SOME s => resolveTargetDbEntry (db, SOME s, false)
    | NONE =>
        let
          val entries = D.searchOrderEntries (#dml db)
          fun find [] = #main (#dml db)
            | find (d :: rest) =
                let val cat = D.refreshEntryCatalog d
                in
                  case Ascii.toUpper kind of
                    "TABLE" => if Option.isSome (S.findTable (cat, name)) then d else find rest
                  | "INDEX" => if Option.isSome (S.findIndex (cat, name)) then d else find rest
                  | "VIEW" => if Option.isSome (S.findView (cat, name)) then d else find rest
                  | "TRIGGER" => if Option.isSome (S.findTrigger (cat, name)) then d else find rest
                  | _ => find rest
                end
        in
          find entries
        end

  fun getOrConnectVtab (db : db, dbName : string, tbl : S.table_info) : SqliteVtab.vtab option =
    let
      val k = norm dbName ^ "." ^ norm (#name tbl)
    in
      case StringMap.find (!(#vtabInstances db), k) of
        SOME v => SOME v
      | NONE =>
          case StringMap.find (!(#connectingVtabs db), k) of
            SOME () => NONE
          | NONE =>
              case #virtualModule tbl of
                NONE => NONE
              | SOME (modName, modArgs) =>
                  case SqliteVtabRegistry.find (#vtabRegistry db, modName) of
                    NONE => NONE
                  | SOME modImpl =>
                      let
                        val execSqlFn : SqliteVtab.exec_sql = fn (sql, ps) =>
                          let val rows = queryInternal (db, sql, ps)
                          in List.map columnValues rows
                          end
                        val () = #connectingVtabs db := StringMap.insert (!(#connectingVtabs db), k, ())
                        val vt0 = (#connect modImpl) (execSqlFn, dbName, #name tbl, modArgs)
                          handle ex =>
                            (#connectingVtabs db := StringMap.remove (!(#connectingVtabs db), k);
                             raise ex)
                        val () = #connectingVtabs db := StringMap.remove (!(#connectingVtabs db), k)
                        val vt =
                          if norm modName = "fts5" then wrapFts5Vtab (db, #name tbl, modArgs, vt0)
                          else vt0
                      in
                        #vtabInstances db := StringMap.insert (!(#vtabInstances db), k, vt);
                        SOME vt
                      end
    end

  and pruneStaleVtabs (db : db) : unit =
    let
      val entries = D.allOpenEntries (#dml db)
      fun existsInDb (k : string) : bool =
        let
          val (sPart, tOpt) = splitOnce (k, #".")
        in
          case tOpt of
            NONE => false
          | SOME tPart =>
              case List.find (fn (de : D.db_entry) => norm (#schemaName de) = sPart) entries of
                NONE => false
              | SOME de =>
                  let val cat = D.refreshEntryCatalog de
                  in
                    case S.findTable (cat, tPart) of
                      SOME tbl => Option.isSome (#virtualModule tbl)
                    | NONE => false
                  end
        end
      val staleKeys =
        StringMap.foldli (fn (k, _, acc) => if existsInDb k then acc else k :: acc)
          [] (!(#vtabInstances db))
    in
      List.app (fn k =>
        let val vtOpt = StringMap.find (!(#vtabInstances db), k)
        in
          #vtabInstances db := StringMap.remove (!(#vtabInstances db), k);
          Option.app (fn (vt : SqliteVtab.vtab) => #disconnect vt () handle _ => ()) vtOpt
        end) staleKeys
    end

  and enrichCatalog (db : db, dbName : string, cat0 : S.catalog) : S.catalog =
    List.foldl (fn (tbl : S.table_info, accCat) =>
      case #virtualModule tbl of
        NONE => accCat
      | SOME _ =>
          if not (List.null (#columns tbl)) then accCat
          else
            case getOrConnectVtab (db, dbName, tbl) of
              SOME vt =>
                (S.withVtabColumns (accCat, #name tbl, #schemaSql vt)
                 handle S.SchemaError _ => accCat)
            | NONE => accCat) cat0 (S.tables cat0)

  and enrichEntryCatalog (db : db, d : D.db_entry) : S.catalog =
    let
      val cat0 = D.refreshEntryCatalog d
      val cat1 = enrichCatalog (db, #schemaName d, cat0)
    in
      #catalog d := cat1;
      cat1
    end

  and enrichLookupCatalog (db : db) (schemaOpt : string option) : S.catalog =
    case schemaOpt of
      NONE => enrichEntryCatalog (db, #main (#dml db))
    | SOME s =>
        if norm s = "temp" then enrichEntryCatalog (db, D.getOrCreateTempDb (#dml db))
        else
          case D.findDbEntry (#dml db, s) of
            SOME d => enrichEntryCatalog (db, d)
          | NONE => D.lookupCatalog (#dml db) schemaOpt

  and makePlanCtx (db : db) : P.plan_ctx =
    let
      val mainCat = enrichEntryCatalog (db, #main (#dml db))
      val stat1 = SqlitePlanInternal.loadStat1 (#mainBtree db, mainCat)
    in
      {catalog = mainCat,
       catalogLookup = SOME (enrichLookupCatalog db),
       stat1 = stat1,
       vtabBestIndex = !(#vtabBestIndex (#dml db))}
    end

  and makeExecCtx (db : db, bindVec : SqliteValue.value vector, named : int StringMap.map)
      : SqliteExec.exec_ctx =
    let
      val bCtx = makeBuiltinsContext db
      val mainCat = enrichEntryCatalog (db, #main (#dml db))
      fun mkAgg (name : string) : (unit -> SqliteExec.agg_acc) option =
        case SqliteBuiltins.makeAggregate bCtx name of
          SOME mk => SOME (fn () =>
            let val a = mk ()
            in {step = #step a, final = #final a}
            end)
        | NONE =>
            case StringMap.find (!(#winFns db), norm name) of
              SOME mkW => SOME (fn () =>
                let val w = mkW ()
                in {step = #step w, final = #final w}
                end)
            | NONE => NONE
      fun mkAggTagged (name : string) : (unit -> SqliteExec.tagged_agg_acc) option =
        case StringMap.find (!(#aggFns db), norm name) of
          SOME mk => SOME (fn () =>
            let val a = mk ()
            in {step = fn args => (#step a) (List.map #1 args), final = #final a}
            end)
        | NONE =>
            case SqliteBuiltins.makeAggregateWithSubtypes bCtx name of
              SOME mk => SOME mk
            | NONE =>
                case StringMap.find (!(#winFns db), norm name) of
                  SOME mkW => SOME (fn () =>
                    let val w = mkW ()
                    in {step = fn args => (#step w) (List.map #1 args), final = #final w}
                    end)
                | NONE => NONE
    in
      {btree = #mainBtree db,
       btreeLookup = SOME (D.lookupBtree (#dml db)),
       catalog = mainCat,
       catalogLookup = SOME (enrichLookupCatalog db),
       vtabLookup = !(#vtabLookup (#dml db)),
       vtabRegistry = SOME (#vtabRegistry db),
       bindValues = bindVec,
       namedParams = named,
       exprHooks = makeExprHooksForDb db,
       mkAggregate = SOME mkAgg,
       mkAggregateWithSubtypes = SOME mkAggTagged,
       progressCheck = SOME (makeProgressCheck db),
       caseSensitiveLike = !(#caseSensitiveLike (#dml db)),
       maxSortRows = !(#maxSortRows (#dml db))}
    end

  and makeWindowLookup (db : db) : string -> (unit -> SqliteWindow.window_acc) option =
    let
      val bCtx = makeBuiltinsContext db
    in
      fn name =>
        case SqliteBuiltins.makeWindow bCtx name of
          SOME mk => SOME (fn () =>
            let val w = mk ()
            in
              {step = #step w,
               inverse = SOME (#inverse w),
               value = SOME (#value w),
               final = #final w}
            end)
        | NONE =>
            case StringMap.find (!(#aggFns db), norm name) of
              SOME mkA => SOME (fn () =>
                let val a = mkA ()
                in
                  {step = #step a,
                   inverse = NONE,
                   value = NONE,
                   final = #final a}
                end)
            | NONE => NONE
    end

  and returningColsStatic (db : db, schema : string option, table : string, returning : Q.result_column list)
      : string list =
    if List.null returning then []
    else
      let
        val d = findDbEntryForObject (db, schema, "TABLE", table)
        val cat = enrichEntryCatalog (db, d)
        val tblCols =
          case S.findTable (cat, table) of
            SOME tbl => List.map #name (#columns tbl)
          | NONE => []
      in
        List.concat (List.map (fn rc =>
          case rc of
            Q.ResAll => tblCols
          | Q.ResTableAll _ => tblCols
          | Q.ResExpr (e, SOME a) => [a]
          | Q.ResExpr (Q.EColumn {column, ...}, NONE) => [column]
          | Q.ResExpr (e, NONE) => [Pretty.render 80 (Q.prettyExpr e)]) returning)
      end

  and compileStmtInternal (db : db, sql : string, rawSqlOpt : string option, st0 : Q.stmt) : stmt_exec_kind * string list * int * int StringMap.map =
    case authorizeAndRewrite (db, st0) of
      NONE => (ExecNoop, [], 0, StringMap.empty)
    | SOME st =>
        let
          val () = validateStmtLimits (db, st)
        in
          case st of
            Q.SSelect sel =>
              let
                val pCtx = makePlanCtx db
                val plan = SqlitePlanInternal.compileSelectWithAgg
                  {ctx = pCtx, query = sel, isAggregateFn = SOME (isCustomAggFn db)}
                val cNames = SqlitePlan.columnNames plan
                val pCount = SqlitePlan.paramCount plan
                val named =
                  let
                    val (_, np) = collectParamsNonSelect st
                  in
                    np
                  end
              in
                if List.length cNames > !(#limitColumn db) then
                  raiseSqlite (ErrTooBig, "too many columns in result set")
                else if pCount > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecSelect plan, cNames, pCount, named)
              end
          | Q.SInsert {table, schema, returning, ...} =>
              let
                val (pc, np) = collectParamsNonSelect st
                val cNames = returningColsStatic (db, schema, table, returning)
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = cNames,
                      run = fn (bv, nm) =>
                        #rows (D.execDml {state = #dml db, stmt = st, bindValues = bv, namedParams = nm})},
                   cNames, pc, np)
              end
          | Q.SUpdate {table, schema, returning, ...} =>
              let
                val (pc, np) = collectParamsNonSelect st
                val cNames = returningColsStatic (db, schema, table, returning)
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = cNames,
                      run = fn (bv, nm) =>
                        #rows (D.execDml {state = #dml db, stmt = st, bindValues = bv, namedParams = nm})},
                   cNames, pc, np)
              end
          | Q.SDelete {table, schema, returning, ...} =>
              let
                val (pc, np) = collectParamsNonSelect st
                val cNames = returningColsStatic (db, schema, table, returning)
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = cNames,
                      run = fn (bv, nm) =>
                        #rows (D.execDml {state = #dml db, stmt = st, bindValues = bv, namedParams = nm})},
                   cNames, pc, np)
              end
          | Q.SCreateTable {temp, ifNotExists, schema, name, columns, constraints, withoutRowid, strict, asSelect} =>
              let
                val (pc, np) = collectParamsNonSelect st
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = [],
                      run = fn (bv, nm) =>
                        (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                         D.withStmtSavepoint (#dml db, true, fn () =>
                           let
                             val d = resolveTargetDbEntry (db, schema, temp)
                             val () = D.ensureDbWrite (#dml db, d)
                             val bt = #btree d
                           in
                             case asSelect of
                               NONE =>
                                 let
                                   val (newCat, _) = SqliteCatalogOps.createTable
                                     {bt = bt, stmt = st, rawSql = rawSqlOpt, asSelectCols = NONE}
                                 in
                                   #catalog d := newCat;
                                   []
                                 end
                             | SOME sel =>
                                 let
                                   val pCtx = makePlanCtx db
                                   val plan = SqlitePlanInternal.compileSelectWithAgg
                                     {ctx = pCtx, query = sel, isAggregateFn = SOME (isCustomAggFn db)}
                                   val eCtx = makeExecCtx (db, bv, nm)
                                   val cur = SqlitePlanInternal.openCursorWithWindow
                                     {plan = plan,
                                      ctx = eCtx,
                                      mkWindow = SOME (makeWindowLookup db)}
                                   fun pull acc =
                                     case SqlitePlan.step cur of
                                       NONE => List.rev acc
                                     | SOME r => pull (r :: acc)
                                   val selRows = pull [] handle ex => (SqlitePlan.close cur; raise ex)
                                   val () = SqlitePlan.close cur
                                   val colNames = SqlitePlan.columnNames plan
                                   val colDefs = List.map (fn cn =>
                                     Q.ColDef {name = cn, typeName = "", constraints = []}) colNames
                                   val (newCat, tblOpt) = SqliteCatalogOps.createTable
                                     {bt = bt, stmt = st, rawSql = NONE, asSelectCols = SOME colDefs}
                                   val () = #catalog d := newCat
                                 in
                                   (case tblOpt of
                                      NONE => ()
                                    | SOME _ =>
                                        if List.null selRows then ()
                                        else
                                          let
                                            val rowExprs = List.map (fn vec =>
                                              Vector.foldr (fn (v, acc) => Q.ELiteral v :: acc) [] vec) selRows
                                            val insStmt = Q.SInsert
                                              {recursive = false, ctes = [], conflict = NONE,
                                               schema = SOME (#schemaName d), table = name, alias = NONE,
                                               columns = NONE,
                                               source = SOME (Q.SelectStmt
                                                 {recursive = false, ctes = [],
                                                  head = Q.ValuesCore rowExprs,
                                                  compounds = [], orderBy = [], limit = NONE}),
                                               upserts = [], returning = []}
                                          in
                                            ignore (D.execDml {state = #dml db, stmt = insStmt,
                                                               bindValues = Vector.fromList [],
                                                               namedParams = StringMap.empty})
                                          end);
                                   []
                                 end
                           end))},
                   [], pc, np)
              end
          | Q.SCreateVirtualTable {ifNotExists, schema, name, moduleName, moduleArgs} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     case SqliteVtabRegistry.find (#vtabRegistry db, moduleName) of
                       NONE => raiseSqlite (ErrError, "no such module: " ^ moduleName)
                     | SOME modImpl =>
                         case #create modImpl of
                           NONE => raiseSqlite (ErrError, "module " ^ moduleName ^ " cannot be used with CREATE VIRTUAL TABLE")
                         | SOME createFn =>
                             D.withStmtSavepoint (#dml db, true, fn () =>
                               let
                                 val d = resolveTargetDbEntry (db, schema, false)
                                 val () = D.ensureDbWrite (#dml db, d)
                                 val (newCat, tblOpt) = SqliteCatalogOps.createVirtualTable
                                   {bt = #btree d, stmt = st, rawSql = rawSqlOpt}
                                 val () = #catalog d := newCat
                                 val () =
                                   case tblOpt of
                                     NONE => ()
                                   | SOME tbl =>
                                       let
                                         val execSqlFn : SqliteVtab.exec_sql = fn (s, ps) =>
                                           List.map columnValues (queryInternal (db, s, ps))
                                         val kFull = norm (#schemaName d) ^ "." ^ norm (#name tbl)
                                         val () = #connectingVtabs db := StringMap.insert (!(#connectingVtabs db), kFull, ())
                                         val vt0 = createFn (execSqlFn, #schemaName d, #name tbl, moduleArgs)
                                           handle ex =>
                                             (#connectingVtabs db := StringMap.remove (!(#connectingVtabs db), kFull);
                                              raise ex)
                                         val () = #connectingVtabs db := StringMap.remove (!(#connectingVtabs db), kFull)
                                         val vt =
                                           if norm moduleName = "fts5" then wrapFts5Vtab (db, #name tbl, moduleArgs, vt0)
                                           else vt0
                                         val () = #vtabInstances db := StringMap.insert (!(#vtabInstances db), kFull, vt)
                                         val curCat = D.refreshEntryCatalog d
                                         val enrichedCat =
                                           S.withVtabColumns (curCat, #name tbl, #schemaSql vt)
                                           handle S.SchemaError _ => curCat
                                       in
                                         #catalog d := enrichedCat
                                       end
                               in
                                 []
                               end))},
               [], 0, StringMap.empty)
          | Q.SCreateIndex {schema, name, ...} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = resolveTargetDbEntry (db, schema, false)
                         val () = D.ensureDbWrite (#dml db, d)
                         val (newCat, ixOpt) = SqliteCatalogOps.createIndex
                           {bt = #btree d, stmt = st, rawSql = rawSqlOpt}
                         val () = #catalog d := newCat
                       in
                         case ixOpt of
                           SOME ix =>
                             (case S.findTable (newCat, #tableName ix) of
                                SOME tbl => populateSingleIndex (db, d, tbl, ix)
                              | NONE => ())
                         | NONE => ();
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SCreateView {temp, schema, ...} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = resolveTargetDbEntry (db, schema, temp)
                         val () = D.ensureDbWrite (#dml db, d)
                         val (newCat, _) = SqliteCatalogOps.createView
                           {bt = #btree d, stmt = st, rawSql = rawSqlOpt}
                       in
                         #catalog d := newCat;
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SCreateTrigger {temp, schema, ...} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = resolveTargetDbEntry (db, schema, temp)
                         val () = D.ensureDbWrite (#dml db, d)
                         val (newCat, _) = SqliteCatalogOps.createTrigger
                           {bt = #btree d, stmt = st, rawSql = rawSqlOpt}
                       in
                         #catalog d := newCat;
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SAlterTable {schema, table, action} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = findDbEntryForObject (db, schema, "TABLE", table)
                         val () = D.ensureDbWrite (#dml db, d)
                         val oldCat = D.refreshEntryCatalog d
                         val renamedVtabOpt =
                           case (S.findTable (oldCat, table), action) of
                             (SOME tbl, Q.AlterRenameTable newName) =>
                               (case getOrConnectVtab (db, #schemaName d, tbl) of
                                  SOME vt =>
                                    (Option.app (fn rFn => rFn newName) (#rename vt);
                                     SOME (norm (#schemaName d) ^ "." ^ norm (#name tbl), vt))
                                | NONE => NONE)
                           | _ => NONE
                         val newCat = SqliteCatalogOps.alterTable {bt = #btree d, stmt = st}
                       in
                         (case renamedVtabOpt of
                            SOME (oldFull, vt) =>
                              (#vtabInstances db := StringMap.remove (!(#vtabInstances db), oldFull);
                               #disconnect vt () handle _ => ())
                          | NONE => ());
                         #catalog d := newCat;
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SDrop {kind, ifExists, schema, name} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = findDbEntryForObject (db, schema, kind, name)
                         val () = D.ensureDbWrite (#dml db, d)
                         val oldCat = D.refreshEntryCatalog d
                         val droppedVtabKeyOpt =
                           if Ascii.toUpper kind = "TABLE" then
                             case S.findTable (oldCat, name) of
                               SOME tbl =>
                                 (case getOrConnectVtab (db, #schemaName d, tbl) of
                                    SOME vt =>
                                      (#destroy vt ();
                                       SOME (norm (#schemaName d) ^ "." ^ norm (#name tbl)))
                                  | NONE => NONE)
                             | NONE => NONE
                           else NONE
                         val newCat = SqliteCatalogOps.dropObject {bt = #btree d, stmt = st}
                       in
                         Option.app (fn kFull =>
                           #vtabInstances db := StringMap.remove (!(#vtabInstances db), kFull)) droppedVtabKeyOpt;
                         #catalog d := newCat;
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SBegin kind =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.beginTx (#dml db, kind); [])},
               [], 0, StringMap.empty)
          | Q.SCommit =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.commitTx (#dml db); [])},
               [], 0, StringMap.empty)
          | Q.SRollback spOpt =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.rollbackTx (#dml db, spOpt); pruneStaleVtabs db; [])},
               [], 0, StringMap.empty)
          | Q.SSavepoint sp =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.savepointTx (#dml db, sp); [])},
               [], 0, StringMap.empty)
          | Q.SRelease sp =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.releaseSavepointTx (#dml db, sp); [])},
               [], 0, StringMap.empty)
          | Q.SPragma pr =>
              let
                (* Probe read-only schema pragmas' column names statically if needed *)
                val probeCols =
                  case norm (#name pr) of
                    "page_size" => ["page_size"]
                  | "page_count" => ["page_count"]
                  | "freelist_count" => ["freelist_count"]
                  | "journal_mode" => ["journal_mode"]
                  | "synchronous" => ["synchronous"]
                  | "locking_mode" => ["locking_mode"]
                  | "wal_checkpoint" => ["busy", "log", "checkpointed"]
                  | "wal_autocheckpoint" => ["wal_autocheckpoint"]
                  | "cache_size" => ["cache_size"]
                  | "foreign_keys" => ["foreign_keys"]
                  | "defer_foreign_keys" => ["defer_foreign_keys"]
                  | "ignore_check_constraints" => ["ignore_check_constraints"]
                  | "auto_vacuum" => ["auto_vacuum"]
                  | "encoding" => ["encoding"]
                  | "user_version" => ["user_version"]
                  | "application_id" => ["application_id"]
                  | "schema_version" => ["schema_version"]
                  | "table_info" => ["cid", "name", "type", "notnull", "dflt_value", "pk"]
                  | "table_xinfo" => ["cid", "name", "type", "notnull", "dflt_value", "pk", "hidden"]
                  | "index_list" => ["seq", "name", "unique", "origin", "partial"]
                  | "index_info" => ["seqno", "cid", "name"]
                  | "index_xinfo" => ["seqno", "cid", "name", "desc", "coll", "key"]
                  | "foreign_key_list" => ["id", "seq", "table", "from", "to", "on_update", "on_delete", "match"]
                  | "foreign_key_check" => ["table", "rowid", "parent", "fkid"]
                  | "database_list" => ["seq", "name", "file"]
                  | "integrity_check" => ["integrity_check"]
                  | "quick_check" => ["quick_check"]
                  | "recursive_triggers" => ["recursive_triggers"]
                  | "busy_timeout" => ["timeout"]
                  | "query_only" => ["query_only"]
                  | "temp_store" => ["temp_store"]
                  | "compile_options" => ["compile_options"]
                  | _ => []
              in
                (ExecRows
                   {colNames = probeCols,
                    run = fn _ =>
                      (List.app (fn d => ignore (enrichEntryCatalog (db, d))) (D.allOpenEntries (#dml db));
                       #rows (SqlitePragma.evalPragma (#dml db, pr)))},
                 probeCols, 0, StringMap.empty)
              end
          | Q.SAttach {expr, schema} =>
              let val (pc, np) = collectParamsNonSelect st
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = [],
                      run = fn (bv, nm) =>
                        (if List.length (!(#attached (#dml db))) >= !(#limitAttached db) then
                           raiseSqlite (ErrError, "too many attached databases - max " ^ Int.toString (!(#limitAttached db)))
                         else ();
                         D.attachDbWithParams (#dml db, expr, schema, bv, nm);
                         Option.app (fn d => ignore (enrichEntryCatalog (db, d))) (D.findDbEntry (#dml db, schema));
                         [])},
                   [], pc, np)
              end
          | Q.SDetach nm =>
              (ExecRows
                 {colNames = [],
                  run = fn _ => (D.detachDb (#dml db, nm); [])},
               [], 0, StringMap.empty)
          | Q.SVacuum {schema, into} =>
              let val (pc, np) = collectParamsNonSelect st
              in
                if pc > !(#limitVariableNumber db) then
                  raiseSqlite (ErrError, "too many SQL variables")
                else
                  (ExecRows
                     {colNames = [],
                      run = fn (bv, nm) =>
                        (if !(#queryOnly (#dml db)) andalso not (Option.isSome into) then
                           raiseSqlite (ErrReadOnly, "attempt to write a readonly database")
                         else if D.inTransaction (#dml db) then
                           raiseSqlite (ErrError, "cannot VACUUM from within a transaction")
                         else
                           let
                             val d = resolveTargetDbEntry (db, schema, false)
                             val hooks = makeExprHooksWithParams (db, bv, nm)
                             val destOpt =
                               Option.map (fn e => SqliteValue.toText (SqliteExpr.eval hooks SqliteExpr.emptyEnv e)) into
                           in
                             SqliteBtree.vacuum (#btree d, destOpt);
                             ignore (D.forceReloadCatalog d);
                             []
                           end)},
                   [], pc, np)
              end
          | Q.SAnalyze {schema, target} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = resolveTargetDbEntry (db, schema, false)
                         val () = D.ensureDbWrite (#dml db, d)
                       in
                         persistAnalyze (db, d, target);
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SReindex {schema, target} =>
              (ExecRows
                 {colNames = [],
                  run = fn _ =>
                    (if !(#queryOnly (#dml db)) then raiseSqlite (ErrReadOnly, "attempt to write a readonly database") else ();
                     D.withStmtSavepoint (#dml db, true, fn () =>
                       let
                         val d = resolveTargetDbEntry (db, schema, false)
                         val () = D.ensureDbWrite (#dml db, d)
                         val cat = D.refreshEntryCatalog d
                         val bt = #btree d
                         fun reindexOne (tbl : S.table_info, ix : S.index_info) =
                           if #rootPage ix = 0w0 orelse (#withoutRowid tbl andalso #isPrimaryKey ix) then ()
                           else (ignore (SqliteBtree.clearTable (bt, #rootPage ix));
                                 populateSingleIndex (db, d, tbl, ix))
                       in
                         (case target of
                            NONE =>
                              List.app (fn tbl =>
                                List.app (fn ix => reindexOne (tbl, ix)) (#indexes tbl)) (S.tables cat)
                          | SOME tName =>
                              case S.findIndex (cat, tName) of
                                SOME ix =>
                                  (case S.findTable (cat, #tableName ix) of
                                     SOME tbl => reindexOne (tbl, ix)
                                   | NONE => ())
                              | NONE =>
                                  case S.findTable (cat, tName) of
                                    SOME tbl => List.app (fn ix => reindexOne (tbl, ix)) (#indexes tbl)
                                  | NONE => ());
                         []
                       end))},
               [], 0, StringMap.empty)
          | Q.SExplain {queryPlan = true, stmt = Q.SSelect sel} =>
              let
                val cols = ["id", "parent", "notused", "detail"]
              in
                (ExecRows
                   {colNames = cols,
                    run = fn _ =>
                      let
                        val pCtx = makePlanCtx db
                        val plan = SqlitePlanInternal.compileSelectWithAgg
                          {ctx = pCtx, query = sel, isAggregateFn = SOME (isCustomAggFn db)}
                        val eqps = SqlitePlan.explainQueryPlan plan
                      in
                        List.map (fn r =>
                          Vector.fromList
                            [SqliteValue.Int (Int64.fromInt (#id r)),
                             SqliteValue.Int (Int64.fromInt (#parent r)),
                             SqliteValue.Int (Int64.fromInt (#notused r)),
                             SqliteValue.Text (#detail r)]) eqps
                      end},
                 cols, 0, StringMap.empty)
              end
          | Q.SExplain {queryPlan = false, stmt = Q.SSelect sel} =>
              let
                val cols = ["addr", "opcode", "p1", "p2", "p3", "p4", "p5", "comment"]
              in
                (ExecRows
                   {colNames = cols,
                    run = fn _ =>
                      let
                        val pCtx = makePlanCtx db
                        val plan = SqlitePlanInternal.compileSelectWithAgg
                          {ctx = pCtx, query = sel, isAggregateFn = SOME (isCustomAggFn db)}
                        val steps = SqlitePlan.explainSteps plan
                      in
                        List.map (fn r =>
                          Vector.fromList
                            [SqliteValue.Int (Int64.fromInt (#addr r)),
                             SqliteValue.Text (#opcode r),
                             SqliteValue.Int (Int64.fromInt (#p1 r)),
                             SqliteValue.Int (Int64.fromInt (#p2 r)),
                             SqliteValue.Int (Int64.fromInt (#p3 r)),
                             SqliteValue.Text (#p4 r),
                             SqliteValue.Int (Int64.fromInt (#p5 r)),
                             SqliteValue.Text (#comment r)]) steps
                      end},
                 cols, 0, StringMap.empty)
              end
          | Q.SExplain {queryPlan = true, stmt = _} =>
              (ExecRows {colNames = ["id", "parent", "notused", "detail"], run = fn _ => []},
               ["id", "parent", "notused", "detail"], 0, StringMap.empty)
          | Q.SExplain {queryPlan = false, stmt = _} =>
              (ExecRows {colNames = ["addr", "opcode", "p1", "p2", "p3", "p4", "p5", "comment"], run = fn _ => []},
               ["addr", "opcode", "p1", "p2", "p3", "p4", "p5", "comment"], 0, StringMap.empty)
        end

  and releaseStmtReadPagers (st : stmt) : unit =
    let
      val ps = !(#acquiredReadPagers st)
    in
      #acquiredReadPagers st := [];
      if D.inExplicitTransaction (#dml (#db st)) then ()
      else
        List.app (fn p =>
          if SqlitePagerInternal.inRead p andalso not (SqlitePagerInternal.inWrite p) then
            (SqlitePager.endRead p handle SqlitePager.PagerError _ => ())
          else ()) ps
    end

  and resetStmtInternal (st : stmt) : unit =
    ((case !(#activeCursor st) of
        SOME c => (SqlitePlan.close c handle _ => (); #activeCursor st := NONE)
      | NONE => ());
     #activeRows st := NONE;
     releaseStmtReadPagers st;
     #done st := false)

  and finalize (st : stmt) : unit =
    if !(#finalized st) then ()
    else
      (#finalized st := true;
       resetStmtInternal st;
       #openStmts (#db st) :=
         List.filter (fn (sid, _) => sid <> #id st) (!(#openStmts (#db st))))

  and prepare (db : db, sql : string) : stmt =
    let
      val () = ensureOpenDb db
      val () =
        if String.size sql > !(#limitSqlLength db) then
          raise (mkError (ErrTooBig, "statement too long", SOME sql, NONE))
        else ()
      val stmts =
        withSqlErrors (SOME sql) (fn () => SqliteParser.parseWithMaxDepth (!(#maxExprDepth (#dml db))) sql)
      val (execKind, colNames, paramCount, namedParams) =
        case stmts of
          [] => (ExecNoop, [], 0, StringMap.empty)
        | [single] =>
            withSqlErrors (SOME sql) (fn () => compileStmtInternal (db, sql, SOME sql, single))
        | _ :: _ =>
            raise (mkError (ErrError, "prepare expects a single SQL statement", SOME sql, NONE))
      val sid = !(#nextStmtId db)
      val () = #nextStmtId db := sid + 1
      val st : stmt =
        {id = sid,
         db = db,
         sql = sql,
         execKind = execKind,
         colNames = colNames,
         colNamesVec = Vector.fromList colNames,
         colNamesLower = Vector.fromList (List.map norm colNames),
         paramCount = paramCount,
         namedParams = namedParams,
         bindings = Array.array (paramCount, SqliteValue.Null),
         activeCursor = ref NONE,
         activeRows = ref NONE,
         acquiredReadPagers = ref [],
         done = ref false,
         finalized = ref false}
    in
      #openStmts db := (sid, fn () => finalize st) :: !(#openStmts db);
      st
    end

  and reset (st : stmt) : unit =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else
      (resetStmtInternal st;
       #interrupted (#db st) := false)

  and clearBindings (st : stmt) : unit =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else
      let
        val n = Array.length (#bindings st)
        fun loop i = if i >= n then () else (Array.update (#bindings st, i, SqliteValue.Null); loop (i + 1))
      in
        loop 0
      end

  and bind (st : stmt, idx : int, v : SqliteValue.value) : unit =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else if idx < 1 orelse idx > !(#limitVariableNumber (#db st)) then
      raiseSqlite (ErrRange, "bind parameter index out of range")
    else if idx > Array.length (#bindings st) then
      raiseSqlite (ErrRange, "bind parameter index out of range")
    else
      let
        val lenLimit = !(#maxLength (#dml (#db st)))
        val vn =
          case v of
            SqliteValue.Real r => if Real.isNan r then SqliteValue.Null else v
          | SqliteValue.Text s =>
              if String.size s > lenLimit then raiseSqlite (ErrTooBig, "string or blob too big")
              else v
          | SqliteValue.Blob b =>
              if Word8Vector.length b > lenLimit then raiseSqlite (ErrTooBig, "string or blob too big")
              else v
          | _ => v
      in
        Array.update (#bindings st, idx - 1, vn)
      end

  and bindAll (st : stmt, vals : SqliteValue.value list) : unit =
    let
      fun loop (_, []) = ()
        | loop (i, v :: rest) = (bind (st, i, v); loop (i + 1, rest))
    in
      loop (1, vals)
    end

  and bindNamed (st : stmt, name : string, v : SqliteValue.value) : unit =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else
      case StringMap.find (#namedParams st, name) of
        SOME idx => bind (st, idx, v)
      | NONE => raiseSqlite (ErrRange, "unknown parameter name: " ^ name)

  and bindInt (st : stmt, idx : int, n : int) : unit =
    bind (st, idx, SqliteValue.Int (Int64.fromLarge (Int.toLarge n)))

  and bindInt64 (st : stmt, idx : int, n : Int64.int) : unit =
    bind (st, idx, SqliteValue.Int n)

  and bindReal (st : stmt, idx : int, r : real) : unit =
    bind (st, idx, if Real.isNan r then SqliteValue.Null else SqliteValue.Real r)

  and bindText (st : stmt, idx : int, s : string) : unit =
    bind (st, idx, SqliteValue.Text s)

  and bindBlob (st : stmt, idx : int, b : Word8Vector.vector) : unit =
    bind (st, idx, SqliteValue.Blob b)

  and bindNull (st : stmt, idx : int) : unit =
    bind (st, idx, SqliteValue.Null)

  and step (st : stmt) : row option =
    let
      val () =
        if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
        else ensureOpenDb (#db st)
      val db = #db st
      fun makeRow (vec : SqliteValue.value vector) : row =
        {colNames = #colNames st,
         colNamesLower = #colNamesLower st,
         values = vec}
    in
      if !(#done st) then NONE
      else
        case #execKind st of
          ExecNoop => (#done st := true; NONE)
        | ExecSelect plan =>
            let
              val cur =
                case !(#activeCursor st) of
                  SOME c => c
                | NONE =>
                    let
                      val () = #stepCount db := 0
                      val () = Option.app (fn f => f (#sql st)) (!(#traceHook db))
                      val entries = D.allOpenEntries (#dml db)
                      val newlyAcquired = ref []
                      val () =
                        List.app (fn (de : D.db_entry) =>
                          let val p = #pager de
                          in
                            if not (SqlitePagerInternal.inRead p orelse SqlitePagerInternal.inWrite p) then
                              (runWithBusy (db, SOME (#sql st), fn () => SqlitePager.beginRead p);
                               newlyAcquired := p :: !newlyAcquired)
                            else ()
                          end) entries
                        handle ex =>
                          (List.app (fn p => SqlitePager.endRead p handle _ => ()) (!newlyAcquired);
                           raise ex)
                      val () = #acquiredReadPagers st := !newlyAcquired
                      val bindVec = Array.vector (#bindings st)
                      val eCtx = makeExecCtx (db, bindVec, #namedParams st)
                      val c =
                        withSqlErrors (SOME (#sql st)) (fn () =>
                          SqlitePlanInternal.openCursorWithWindow
                            {plan = plan,
                             ctx = eCtx,
                             mkWindow = SOME (makeWindowLookup db)})
                        handle ex =>
                          (releaseStmtReadPagers st; raise ex)
                    in
                      #activeCursor st := SOME c;
                      c
                    end
              val rowOpt =
                runWithBusy (db, SOME (#sql st), fn () => SqlitePlan.step cur)
                handle ex =>
                  (#interrupted db := false;
                   resetStmtInternal st;
                   raise ex)
            in
              case rowOpt of
                NONE =>
                  (#done st := true;
                   resetStmtInternal st;
                   #done st := true;
                   NONE)
              | SOME vec => SOME (makeRow vec)
            end
        | ExecRows {run, ...} =>
            let
              val rows =
                case !(#activeRows st) of
                  SOME rs => rs
                | NONE =>
                    let
                      val () = #stepCount db := 0
                      val () = Option.app (fn f => f (#sql st)) (!(#traceHook db))
                      val bindVec = Array.vector (#bindings st)
                      val rs =
                        runWithBusy (db, SOME (#sql st), fn () => run (bindVec, #namedParams st))
                        handle ex => (#interrupted db := false; raise ex)
                    in
                      #activeRows st := SOME rs;
                      rs
                    end
            in
              case rows of
                [] => (#activeRows st := NONE; #done st := true; NONE)
              | r :: rest => (#activeRows st := SOME rest; SOME (makeRow r))
            end
    end

  and stepAll (st : stmt) : row list =
    let
      fun loop acc =
        case step st of
          NONE => List.rev acc
        | SOME r => loop (r :: acc)
    in
      loop []
    end

  and queryInternal (db : db, sql : string, params : SqliteValue.value list) : row list =
    let
      val st = prepare (db, sql)
      val res = (bindAll (st, params); stepAll st) handle ex => (finalize st handle _ => (); raise ex)
      val () = finalize st
    in
      res
    end

  and query (db : db, sql : string, params : SqliteValue.value list) : row list =
    queryInternal (db, sql, params)

  and queryOne (db : db, sql : string, params : SqliteValue.value list) : row option =
    let
      val st = prepare (db, sql)
      val res = (bindAll (st, params); step st) handle ex => (finalize st handle _ => (); raise ex)
      val () = finalize st
    in
      res
    end

  and execParams (db : db, sql : string, params : SqliteValue.value list) : unit =
    let
      val st = prepare (db, sql)
      val () = (bindAll (st, params); ignore (stepAll st)) handle ex => (finalize st handle _ => (); raise ex)
    in
      finalize st
    end

  and exec (db : db, sql : string) : unit =
    let
      val () = ensureOpenDb db
      val () =
        if String.size sql > !(#limitSqlLength db) then
          raise (mkError (ErrTooBig, "statement too long", SOME sql, NONE))
        else ()
      val asts =
        withSqlErrors (SOME sql) (fn () => SqliteParser.parseWithMaxDepth (!(#maxExprDepth (#dml db))) sql)
      val singleRawOpt = case asts of [_] => SOME sql | _ => NONE
      fun runOne ast =
        let
          val (execKind, _, _, _) =
            withSqlErrors (SOME sql) (fn () => compileStmtInternal (db, sql, singleRawOpt, ast))
          val () = Option.app (fn f => f sql) (!(#traceHook db))
        in
          case execKind of
            ExecNoop => ()
          | ExecSelect plan =>
              let
                val () = #stepCount db := 0
                val entries = D.allOpenEntries (#dml db)
                val newlyAcquired = ref []
                val () =
                  List.app (fn (de : D.db_entry) =>
                    let val p = #pager de
                    in
                      if not (SqlitePagerInternal.inRead p orelse SqlitePagerInternal.inWrite p) then
                        (runWithBusy (db, SOME sql, fn () => SqlitePager.beginRead p);
                         newlyAcquired := p :: !newlyAcquired)
                      else ()
                    end) entries
                  handle ex =>
                    (List.app (fn p => SqlitePager.endRead p handle _ => ()) (!newlyAcquired);
                     raise ex)
                val eCtx = makeExecCtx (db, Vector.fromList [], StringMap.empty)
                val cur =
                  withSqlErrors (SOME sql) (fn () =>
                    SqlitePlanInternal.openCursorWithWindow
                      {plan = plan,
                       ctx = eCtx,
                       mkWindow = SOME (makeWindowLookup db)})
                  handle ex =>
                    (List.app (fn p => SqlitePager.endRead p handle _ => ()) (!newlyAcquired);
                     raise ex)
                fun drain () =
                  case SqlitePlan.step cur of
                    NONE => ()
                  | SOME _ => drain ()
              in
                (runWithBusy (db, SOME sql, drain);
                 SqlitePlan.close cur;
                 if D.inExplicitTransaction (#dml db) then ()
                 else List.app (fn p => SqlitePager.endRead p handle _ => ()) (!newlyAcquired))
                handle ex =>
                  (#interrupted db := false;
                   SqlitePlan.close cur handle _ => ();
                   if D.inExplicitTransaction (#dml db) then ()
                   else List.app (fn p => SqlitePager.endRead p handle _ => ()) (!newlyAcquired);
                   raise ex)
              end
          | ExecRows {run, ...} =>
              (runWithBusy (db, SOME sql, fn () =>
                 ignore (run (Vector.fromList [], StringMap.empty))))
              handle ex => (#interrupted db := false; raise ex)
        end
    in
      List.app runOne asts
    end

  and columnValues (r : row) : SqliteValue.value list =
    Vector.foldr (op ::) [] (#values r)

  fun fold (f : row * 'a -> 'a) (init : 'a) (st : stmt) : 'a =
    let
      fun loop acc =
        case step st of
          NONE => acc
        | SOME r => loop (f (r, acc))
    in
      loop init
    end

  fun withStmt (db : db, sql : string) (f : stmt -> 'a) : 'a =
    let
      val st = prepare (db, sql)
      val res = f st handle ex => (finalize st handle _ => (); raise ex)
      val () = finalize st
    in
      res
    end

  (* ====================================================================== *)
  (* Open / Close / RAII Brackets                                           *)
  (* ====================================================================== *)

  fun openWith (rawPath : string, opts : open_options) : db =
    let
      val {path = effPath, vfs = effVfs, readOnly = effRo, create = effCr} =
        parseUriPath (rawPath, opts)
      val cachePgs = Int.max (1, Option.getOpt (#cachePages opts, 2000))
      val busyMs = Int.max (0, Option.getOpt (#busyTimeoutMs opts, 0))
      val cfg : SqlitePager.pager_config =
        {vfs = effVfs,
         path = effPath,
         readOnly = effRo,
         create = effCr,
         pageSize = 4096,
         cachePages = cachePgs,
         journalMode = SqlitePager.JournalDelete,
         synchronous = SqlitePager.SyncFull,
         lockingMode = SqlitePager.LockingNormal,
         walAutoCheckpoint = 1000,
         busyTimeoutMs = busyMs}
      val p =
        withSqlErrors NONE (fn () => SqlitePager.openPager cfg)
      val bt =
        withSqlErrors NONE (fn () => SqliteBtree.openBtree p)
        handle ex => (SqlitePager.closePager p handle _ => (); raise ex)
      val dml =
        withSqlErrors NONE (fn () =>
          D.makeDbState
            {vfs = effVfs,
             mainPager = p,
             mainBtree = bt,
             mainPath = if effPath = ":memory:" then "" else effPath,
             cachePages = cachePgs,
             busyTimeoutMs = busyMs,
             walAutoCheckpoint = 1000})
        handle ex => (SqlitePager.closePager p handle _ => (); raise ex)
      val () = if effRo then #queryOnly dml := true else ()
      val vtabReg = SqliteVtabRegistry.create ()
      val initColls =
        StringMap.fromList
          [("binary", SqliteValue.binaryCollation),
           ("nocase", SqliteValue.nocaseCollation),
           ("rtrim", SqliteValue.rtrimCollation)]
      val db : db =
        {dml = dml,
         mainPager = p,
         mainBtree = bt,
         closed = ref false,
         readOnly = effRo,
         scalarFns = ref StringMap.empty,
         aggFns = ref StringMap.empty,
         winFns = ref StringMap.empty,
         collations = ref initColls,
         vtabRegistry = vtabReg,
         vtabInstances = ref StringMap.empty,
         fts5Tokenizers = ref [],
         rtreeGeoms = ref [],
         activeFts =
           {tableName = ref NONE,
            queryStr = ref NONE,
            tokenizer = ref (SqliteFts5.unicode61Tokenizer {removeDiacritics = 1, tokenChars = "", separators = ""}),
            currentRow = ref NONE,
            rowsByRid = ref FtsRowMap.empty},
         busyHandler = ref NONE,
         progressHandler = ref NONE,
         interrupted = ref false,
         stepCount = ref 0,
         authorizer = ref NONE,
         traceHook = ref NONE,
         limitSqlLength = ref 1000000000,
         limitColumn = ref 2000,
         limitCompoundSelect = ref 500,
         limitVdbeOp = ref 250000000,
         limitFunctionArg = ref 127,
         limitAttached = ref 10,
         limitLikePatternLength = ref 50000,
         limitVariableNumber = ref 32766,
         connectingVtabs = ref StringMap.empty,
         execSqlHook = ref NONE,
         nextStmtId = ref 1,
         openStmts = ref []}
    in
      (* Register built-in virtual table modules *)
      SqliteVtabRegistry.register (vtabReg, "fts5", SqliteFts5.moduleImpl []);
      SqliteVtabRegistry.register (vtabReg, "rtree", SqliteRtree.rtreeModule []);
      SqliteVtabRegistry.register (vtabReg, "rtree_i32", SqliteRtree.rtreeI32Module []);
      SqliteVtabRegistry.register (vtabReg, "json_each", SqliteJson1.jsonEachModule);
      SqliteVtabRegistry.register (vtabReg, "json_tree", SqliteJson1.jsonTreeModule);

      (* Wire SqliteDml hooks *)
      #execSqlHook db := SOME (fn (s, ps) => List.map columnValues (queryInternal (db, s, ps)));
      #exprHooks dml := makeExprHooksForDb db;
      #mkAggregate dml := SOME (fn nm =>
        let val bCtx = makeBuiltinsContext db
        in
          case SqliteBuiltins.makeAggregate bCtx nm of
            SOME mk => SOME (fn () => let val a = mk () in {step = #step a, final = #final a} end)
          | NONE =>
              case StringMap.find (!(#winFns db), norm nm) of
                SOME mkW => SOME (fn () => let val w = mkW () in {step = #step w, final = #final w} end)
              | NONE => NONE
        end);
      #mkAggregateWithSubtypes dml := SOME (fn nm =>
        let val bCtx = makeBuiltinsContext db
        in
          case StringMap.find (!(#aggFns db), norm nm) of
            SOME mk => SOME (fn () =>
              let val a = mk ()
              in {step = fn args => (#step a) (List.map #1 args), final = #final a}
              end)
          | NONE =>
              case SqliteBuiltins.makeAggregateWithSubtypes bCtx nm of
                SOME mk => SOME mk
              | NONE =>
                  case StringMap.find (!(#winFns db), norm nm) of
                    SOME mkW => SOME (fn () =>
                      let val w = mkW ()
                      in {step = fn args => (#step w) (List.map #1 args), final = #final w}
                      end)
                  | NONE => NONE
        end);
      #vtabRegistry dml := SOME vtabReg;
      #vtabLookup dml := SOME (fn tblName =>
        let
          val entries = D.searchOrderEntries dml
          fun search [] =
                let val k = norm tblName
                in
                  if k = "json_each" orelse k = "json_tree" then
                    case SqliteVtabRegistry.find (vtabReg, k) of
                      SOME m =>
                        let
                          val execSqlFn : SqliteVtab.exec_sql = fn (s, ps) =>
                            List.map columnValues (queryInternal (db, s, ps))
                        in
                          SOME (#connect m (execSqlFn, "main", tblName, []))
                        end
                    | NONE => NONE
                  else NONE
                end
            | search (de :: rest) =
                let val cat = enrichEntryCatalog (db, de)
                in
                  case S.findTable (cat, tblName) of
                    SOME tbl =>
                      (case getOrConnectVtab (db, #schemaName de, tbl) of
                         SOME vt => SOME vt
                       | NONE => search rest)
                  | NONE => search rest
                end
        in
          search entries
        end);
      #vtabBestIndex dml := SOME (fn (modName, modArgs, info) =>
        case SqliteVtabRegistry.find (vtabReg, modName) of
          NONE => raiseSqlite (ErrError, "no such module: " ^ modName)
        | SOME m =>
            let
              val execSqlFn : SqliteVtab.exec_sql = fn (s, ps) =>
                List.map columnValues (queryInternal (db, s, ps))
              val vt = #connect m (execSqlFn, "main", modName, modArgs)
              val res = #bestIndex vt info
            in
              #disconnect vt () handle _ => ();
              res
            end);
      #vtabUpdate dml := SOME (fn (schemaName, tbl, opKind) =>
        case getOrConnectVtab (db, schemaName, tbl) of
          NONE => raiseSqlite (ErrError, "virtual table not connected: " ^ #name tbl)
        | SOME vt =>
            case #update vt of
              NONE => raiseSqlite (ErrReadOnly, "virtual table " ^ #name tbl ^ " is read-only")
            | SOME upd => upd opKind);
      #progressCheck dml := SOME (makeProgressCheck db);
      (ignore (enrichEntryCatalog (db, #main dml))) handle _ => ();
      db
    end

  fun openDb (path : string) : db = openWith (path, defaultOpenOptions)

  fun openMemory () : db =
    openWith (":memory:",
      {vfs = SOME (SqliteVfs.memVfs ()),
       readOnly = false,
       create = true,
       uri = false,
       cachePages = NONE,
       busyTimeoutMs = NONE})

  fun close (db : db) : unit =
    if !(#closed db) then ()
    else
      let
        val fins = List.map #2 (!(#openStmts db))
      in
        List.app (fn f => f () handle _ => ()) fins;
        #openStmts db := [];
        (if D.inTransaction (#dml db) then D.rollbackTx (#dml db, NONE) else ()) handle _ => ();
        StringMap.app (fn vt => (#disconnect vt () handle _ => ())) (!(#vtabInstances db));
        #vtabInstances db := StringMap.empty;
        D.closeAllAttached (#dml db);
        (SqlitePager.closePager (#mainPager db) handle SqlitePager.PagerError _ => ());
        #closed db := true
      end

  fun withDb (path : string) (f : db -> 'a) : 'a =
    let
      val db = openDb path
      val res = f db handle ex => (close db handle _ => (); raise ex)
      val () = close db
    in
      res
    end

  fun withMemory (f : db -> 'a) : 'a =
    let
      val db = openMemory ()
      val res = f db handle ex => (close db handle _ => (); raise ex)
      val () = close db
    in
      res
    end

  (* ====================================================================== *)
  (* Column Accessors & Row Decoders                                        *)
  (* ====================================================================== *)

  fun columnCount (st : stmt) : int =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else Vector.length (#colNamesVec st)

  fun columnName (st : stmt, i : int) : string =
    if !(#finalized st) then raiseSqlite (ErrMisuse, "statement is finalized")
    else if i < 0 orelse i >= Vector.length (#colNamesVec st) then
      raiseSqlite (ErrRange, "column index out of range")
    else Vector.sub (#colNamesVec st, i)

  fun colValue (r : row, i : int) : SqliteValue.value =
    if i < 0 orelse i >= Vector.length (#values r) then
      raiseSqlite (ErrRange, "column index out of range")
    else Vector.sub (#values r, i)

  val intMinInf : IntInf.int =
    case Int.minInt of
      SOME m => Int.toLarge m
    | NONE => ~4611686018427387904

  val intMaxInf : IntInf.int =
    case Int.maxInt of
      SOME m => Int.toLarge m
    | NONE => 4611686018427387903

  fun colInt (r : row, i : int) : int =
    case colValue (r, i) of
      SqliteValue.Null => raiseSqlite (ErrMismatch, "cannot decode NULL as int")
    | SqliteValue.Int n =>
        let val big = Int64.toLarge n
        in
          if big < intMinInf orelse big > intMaxInf then
            raiseSqlite (ErrMismatch, "integer overflow decoding int")
          else Int.fromLarge big
        end
    | SqliteValue.Real x =>
        if not (Real.isFinite x) then
          raiseSqlite (ErrMismatch, "non-finite real cannot decode as int")
        else
          let
            val big = Real.toLargeInt IEEEReal.TO_ZERO x
              handle Overflow => raiseSqlite (ErrMismatch, "real overflow decoding int")
          in
            if big < intMinInf orelse big > intMaxInf then
              raiseSqlite (ErrMismatch, "integer overflow decoding int")
            else Int.fromLarge big
          end
    | other =>
        let
          val n = SqliteValue.toInt64 other
          val big = Int64.toLarge n
        in
          if big < intMinInf orelse big > intMaxInf then
            raiseSqlite (ErrMismatch, "integer overflow decoding int")
          else Int.fromLarge big
        end

  fun colInt64 (r : row, i : int) : Int64.int =
    case colValue (r, i) of
      SqliteValue.Null => raiseSqlite (ErrMismatch, "cannot decode NULL as int64")
    | SqliteValue.Int n => n
    | SqliteValue.Real x =>
        if not (Real.isFinite x) orelse x < ~9223372036854775808.0 orelse x >= 9223372036854775808.0 then
          raiseSqlite (ErrMismatch, "real out of range for int64")
        else SqliteValue.toInt64 (SqliteValue.Real x)
    | other => SqliteValue.toInt64 other

  fun colReal (r : row, i : int) : real =
    case colValue (r, i) of
      SqliteValue.Null => raiseSqlite (ErrMismatch, "cannot decode NULL as real")
    | other => SqliteValue.toReal other

  fun colText (r : row, i : int) : string =
    case colValue (r, i) of
      SqliteValue.Null => raiseSqlite (ErrMismatch, "cannot decode NULL as text")
    | other => SqliteValue.toText other

  fun colBlob (r : row, i : int) : Word8Vector.vector =
    case colValue (r, i) of
      SqliteValue.Null => raiseSqlite (ErrMismatch, "cannot decode NULL as blob")
    | other => SqliteValue.toBlob other

  fun colOpt (dec : row * int -> 'a) (r : row, i : int) : 'a option =
    if SqliteValue.isNull (colValue (r, i)) then NONE
    else SOME (dec (r, i))

  fun colByName (r : row, name : string) : SqliteValue.value =
    let
      val k = norm name
      val n = Vector.length (#colNamesLower r)
      fun loop i =
        if i >= n then raiseSqlite (ErrNotFound, "no such column: " ^ name)
        else if Vector.sub (#colNamesLower r, i) = k then Vector.sub (#values r, i)
        else loop (i + 1)
    in
      loop 0
    end

  (* ====================================================================== *)
  (* Transactions, Savepoints & Counters                                    *)
  (* ====================================================================== *)

  fun withTransaction (db : db) (kind : Q.tx_kind) (f : db -> 'a) : 'a =
    let
      val () = ensureOpenDb db
      val () = runWithBusy (db, NONE, fn () => D.beginTx (#dml db, kind))
      val res =
        f db
        handle ex =>
          ((D.rollbackTx (#dml db, NONE) handle _ => ());
           (pruneStaleVtabs db handle _ => ());
           raise ex)
      val () =
        runWithBusy (db, NONE, fn () => D.commitTx (#dml db))
        handle ex =>
          ((D.rollbackTx (#dml db, NONE) handle _ => ());
           (pruneStaleVtabs db handle _ => ());
           raise (translateExn NONE ex))
    in
      res
    end

  fun withSavepoint (db : db) (name : string) (f : db -> 'a) : 'a =
    let
      val () = ensureOpenDb db
      val () = withSqlErrors NONE (fn () => D.savepointTx (#dml db, name))
      fun rollbackAndRelease () =
        (D.rollbackTx (#dml db, SOME name) handle _ => ();
         D.releaseSavepointTx (#dml db, name) handle _ => ();
         pruneStaleVtabs db handle _ => ())
      val res =
        f db
        handle ex =>
          (rollbackAndRelease ();
           raise ex)
      val () =
        runWithBusy (db, NONE, fn () => D.releaseSavepointTx (#dml db, name))
        handle ex =>
          (rollbackAndRelease ();
           raise (translateExn NONE ex))
    in
      res
    end

  fun inTransaction (db : db) : bool =
    (ensureOpenDb db; D.inTransaction (#dml db))

  fun changes (db : db) : Int64.int =
    (ensureOpenDb db; !(#lastChanges (#dml db)))

  fun totalChanges (db : db) : Int64.int =
    (ensureOpenDb db; !(#totalChanges (#dml db)))

  fun lastInsertRowid (db : db) : Int64.int =
    (ensureOpenDb db; !(#lastInsertRowid (#dml db)))

  (* ====================================================================== *)
  (* UDFs, Collations & Virtual Tables                                      *)
  (* ====================================================================== *)

  fun createScalarFn (db : db, {name, arity, deterministic = _} : scalar_spec,
                      f : SqliteValue.value list -> SqliteValue.value) : unit =
    let
      val () = ensureOpenDb db
      val wrapped = fn args =>
        case arity of
          SOME n =>
            if List.length args <> n then
              raise SqliteBuiltins.BuiltinError ("wrong number of arguments to function " ^ name)
            else f args
        | NONE => f args
    in
      #scalarFns db := StringMap.insert (!(#scalarFns db), norm name, wrapped)
    end

  fun createAggregateFn (db : db, {name, arity, deterministic = _} : scalar_spec, mk : agg_fn) : unit =
    let
      val () = ensureOpenDb db
      val wrapped : agg_fn = fn () =>
        let val a = mk ()
        in
          {step = fn args =>
             (case arity of
                SOME n =>
                  if List.length args <> n then
                    raise SqliteBuiltins.BuiltinError ("wrong number of arguments to function " ^ name)
                  else (#step a) args
              | NONE => (#step a) args),
           final = #final a}
        end
    in
      #aggFns db := StringMap.insert (!(#aggFns db), norm name, wrapped)
    end

  fun createWindowFn (db : db, {name, arity, deterministic = _} : scalar_spec, mk : win_fn) : unit =
    let
      val () = ensureOpenDb db
      val wrapped : win_fn = fn () =>
        let val w = mk ()
        in
          {step = fn args =>
             (case arity of
                SOME n =>
                  if List.length args <> n then
                    raise SqliteBuiltins.BuiltinError ("wrong number of arguments to function " ^ name)
                  else (#step w) args
              | NONE => (#step w) args),
           inverse = #inverse w,
           value = #value w,
           final = #final w}
        end
    in
      #winFns db := StringMap.insert (!(#winFns db), norm name, wrapped)
    end

  fun createCollation (db : db, name : string, cmp : SqliteValue.collation) : unit =
    (ensureOpenDb db;
     #collations db := StringMap.insert (!(#collations db), norm name, cmp))

  fun registerModule (db : db, name : string, m : SqliteVtab.module_impl) : unit =
    (ensureOpenDb db;
     SqliteVtabRegistry.register (#vtabRegistry db, name, m))

  fun invalidateVtabsForModules (db : db, modNames : string list) : unit =
    let
      fun matchesMod m = List.exists (fn x => norm x = norm m) modNames
    in
      List.app (fn (de : D.db_entry) =>
        let val cat = D.refreshEntryCatalog de
        in
          List.app (fn (tbl : S.table_info) =>
            case #virtualModule tbl of
              SOME (mName, _) =>
                if matchesMod mName then
                  let
                    val kFull = norm (#schemaName de) ^ "." ^ norm (#name tbl)
                    val vtOpt = StringMap.find (!(#vtabInstances db), kFull)
                  in
                    #vtabInstances db := StringMap.remove (!(#vtabInstances db), kFull);
                    Option.app (fn (vt : SqliteVtab.vtab) => #disconnect vt () handle _ => ()) vtOpt
                  end
                else ()
            | NONE => ()) (S.tables cat)
        end) (D.allOpenEntries (#dml db))
    end

  fun registerFts5Tokenizer (db : db, tok : SqliteFts5.tokenizer) : unit =
    (ensureOpenDb db;
     #fts5Tokenizers db := tok :: !(#fts5Tokenizers db);
     SqliteVtabRegistry.register (#vtabRegistry db, "fts5", SqliteFts5.moduleImpl (!(#fts5Tokenizers db)));
     invalidateVtabsForModules (db, ["fts5"]))

  fun registerRtreeGeom (db : db, name : string, cb : SqliteRtree.geom_callback) : unit =
    (ensureOpenDb db;
     #rtreeGeoms db := (name, cb) :: !(#rtreeGeoms db);
     SqliteVtabRegistry.register (#vtabRegistry db, "rtree", SqliteRtree.rtreeModule (!(#rtreeGeoms db)));
     SqliteVtabRegistry.register (#vtabRegistry db, "rtree_i32", SqliteRtree.rtreeI32Module (!(#rtreeGeoms db)));
     invalidateVtabsForModules (db, ["rtree", "rtree_i32"]))

  (* ====================================================================== *)
  (* Governance, Hooks & Resource Limits                                    *)
  (* ====================================================================== *)

  fun setBusyTimeout (db : db, ms : int) : unit =
    let
      val () = ensureOpenDb db
      val effMs = Int.max (0, ms)
    in
      #busyHandler db := NONE;
      #busyTimeoutMs (#dml db) := effMs;
      List.app (fn (de : D.db_entry) =>
        SqlitePagerInternal.setBusyTimeoutMs (#pager de, effMs)) (D.allOpenEntries (#dml db))
    end

  fun setBusyHandler (db : db, h : (int -> bool) option) : unit =
    (ensureOpenDb db;
     #busyHandler db := h;
     case h of
       SOME _ =>
         (#busyTimeoutMs (#dml db) := 0;
          List.app (fn (de : D.db_entry) =>
            SqlitePagerInternal.setBusyTimeoutMs (#pager de, 0)) (D.allOpenEntries (#dml db)))
     | NONE => ())

  fun setProgressHandler (db : db, stepInterval : int, hOpt : (unit -> bool) option) : unit =
    (ensureOpenDb db;
     case hOpt of
       NONE => #progressHandler db := NONE
     | SOME h =>
         if stepInterval <= 0 then #progressHandler db := NONE
         else #progressHandler db := SOME (stepInterval, h))

  fun interrupt (db : db) : unit =
    if !(#closed db) then () else #interrupted db := true

  fun setAuthorizer (db : db, f : (auth_req -> auth_result) option) : unit =
    (ensureOpenDb db;
     #authorizer db := f)

  fun setTraceHook (db : db, f : (string -> unit) option) : unit =
    (ensureOpenDb db;
     #traceHook db := f)

  fun setUpdateHook (db : db, f : (update_event_pub -> unit) option) : unit =
    (ensureOpenDb db;
     case f of
       NONE => #updateHook (#dml db) := NONE
     | SOME hook =>
         #updateHook (#dml db) := SOME (fn ev =>
           let
             val kind =
               case #kind ev of
                 "insert" => UpdateInsert
               | "update" => UpdateUpdate
               | _ => UpdateDelete
           in
             hook {kind = kind, dbName = #dbName ev, tableName = #tableName ev, rowid = #rowid ev}
           end))

  fun limitRefOf (db : db, kind : limit_kind) : int ref =
    case kind of
      LimitLength => #maxLength (#dml db)
    | LimitSqlLength => #limitSqlLength db
    | LimitColumn => #limitColumn db
    | LimitExprDepth => #maxExprDepth (#dml db)
    | LimitCompoundSelect => #limitCompoundSelect db
    | LimitVdbeOp => #limitVdbeOp db
    | LimitFunctionArg => #limitFunctionArg db
    | LimitAttached => #limitAttached db
    | LimitLikePatternLength => #limitLikePatternLength db
    | LimitVariableNumber => #limitVariableNumber db
    | LimitTriggerDepth => #maxTriggerDepth (#dml db)

  fun getLimit (db : db, kind : limit_kind) : int =
    (ensureOpenDb db; !(limitRefOf (db, kind)))

  fun setLimit (db : db, kind : limit_kind, newVal : int) : int =
    let
      val () = ensureOpenDb db
      val r = limitRefOf (db, kind)
      val prev = !r
    in
      if newVal >= 0 then r := newVal else ();
      prev
    end

  (* ====================================================================== *)
  (* Introspection & Backup                                                 *)
  (* ====================================================================== *)

  fun schema (db : db) : SqliteSchema.catalog =
    (ensureOpenDb db;
     withSqlErrors NONE (fn () => enrichEntryCatalog (db, #main (#dml db))))

  fun explainQueryPlan (db : db, sql : string) : SqlitePlan.eqp_row list =
    let
      val () = ensureOpenDb db
      val () =
        if String.size sql > !(#limitSqlLength db) then
          raise (mkError (ErrTooBig, "statement too long", SOME sql, NONE))
        else ()
    in
      withSqlErrors (SOME sql) (fn () =>
        let
          val ast = SqliteParser.parseOneWithMaxDepth (getLimit (db, LimitExprDepth)) sql
          val sel =
            case ast of
              Q.SSelect q => q
            | Q.SExplain {stmt = Q.SSelect q, ...} => q
            | _ => raiseSqlite (ErrError, "explainQueryPlan requires a SELECT statement")
          val pCtx = makePlanCtx db
          val plan = SqlitePlanInternal.compileSelectWithAgg
            {ctx = pCtx, query = sel, isAggregateFn = SOME (isCustomAggFn db)}
        in
          SqlitePlan.explainQueryPlan plan
        end)
    end

  fun backupTo {src : db, dest : db, pagesPerStep : int} : unit =
    let
      val () = ensureOpenDb src
      val () = ensureOpenDb dest
      val stepPages = if pagesPerStep = 0 then ~1 else pagesPerStep
    in
      withSqlErrors NONE (fn () =>
        let
          val b = SqliteBackup.init {dest = #mainPager dest, src = #mainPager src}
          fun loop () =
            case SqliteBackup.step (b, stepPages) of
              SqliteBackup.More _ => loop ()
            | SqliteBackup.Done _ => ()
        in
          (loop ();
           SqliteBackup.finish b)
          handle ex => (SqliteBackup.finish b handle _ => (); raise ex)
        end)
    end
end
