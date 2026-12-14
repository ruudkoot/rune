(* v8_rel.sml -- V8Rel: Pure SML '97 Two-Tier Relational + Lazy Columnar Hybrid Engine *)

structure V8Rel :> V8_REL =
struct
  structure Col =
  struct
    datatype col_kind = datatype V8Col.col_kind
    type 'a col = 'a V8Col.col
    type any_col = V8Col.any_col
    type col_data = V8Col.col_data

    val int = V8Col.int
    val int64 = V8Col.int64
    val real = V8Col.real
    val bool = V8Col.bool
    val string = V8Col.string
    val date = V8Col.date
    val rational = V8Col.rational
    val instant = V8Col.instant
    val listOf = V8Col.listOf
    val custom = V8Col.custom
    val customTyped = V8Col.customTyped

    val rename = V8Col.rename
    val renameAny = V8Col.renameAny
    val any = V8Col.any
    val name = V8Col.name
    val anyName = V8Col.anyName
    val kind = V8Col.kind
    val anyKind = V8Col.anyKind
    val kindToString = V8Col.kindToString
    val ordHash = V8Col.ordHash
    val id = V8Col.id
    val anyId = V8Col.anyId
    val prismId = V8Col.prismId
    val anyPrismId = V8Col.anyPrismId

    val tabulate = V8Col.tabulate
    val tabulateOpt = V8Col.tabulateOpt
    val fromVector = V8Col.fromVector
    val fromOptVector = V8Col.fromOptVector
    val fromList = V8Col.fromList
    val fromOptList = V8Col.fromOptList

    val dataName = V8Col.dataName
    val dataKind = V8Col.dataKind
    val dataLen = V8Col.dataLen
    val isNullAt = V8Col.isNullAt
    val hasNulls = V8Col.hasNulls
    val nullCount = V8Col.nullCount
    val get = V8Col.get
    val getOpt = V8Col.getOpt
    val toVector = V8Col.toVector
    val toOptVector = V8Col.toOptVector
    val toList = V8Col.toList
    val toOptList = V8Col.toOptList
    val showAt = V8Col.showAt
    val showOptAt = V8Col.showOptAt
    val boxExn = V8Col.boxExn
    val unboxExn = V8Col.unboxExn
  end

  structure Expr = V8Expr
  structure Agg = V8Expr.Agg

  structure Order =
  struct
    type sort_spec = V8Plan.sort_spec

    fun asc (c : 'a Col.col) : sort_spec =
      {colName = Col.name c, desc = false, nullsLast = true}

    fun desc (c : 'a Col.col) : sort_spec =
      {colName = Col.name c, desc = true, nullsLast = true}

    fun ascNullsLast (c : 'a Col.col) : sort_spec =
      {colName = Col.name c, desc = false, nullsLast = true}

    fun descNullsFirst (c : 'a Col.col) : sort_spec =
      {colName = Col.name c, desc = true, nullsLast = false}

    type 'k asof_dir = 'k V8Plan.asof_dir
    val backward : 'k asof_dir = V8Plan.Backward
    val forward : 'k asof_dir = V8Plan.Forward
    fun nearest (dist : 'k * 'k -> real) : 'k asof_dir = V8Plan.Nearest dist
  end

  structure Win = V8Plan.Win

  structure Plan =
  struct
    type plan = V8Plan.plan
    type proj_item = V8Plan.proj_item
    val inferSchema = V8Plan.inferSchema
    val toString = V8Plan.toString
  end

  structure Oltp = V8Oltp
  structure Wcoj = V8Wcoj
  structure Ivm = V8Ivm

  structure Record =
  struct
    type 'r field = {
      name : string,
      build : 'r vector -> Col.col_data
    }

    fun field (c : 'a Col.col) (getFn : 'r -> 'a) : 'r field =
      {name = Col.name c,
       build = fn rows => Col.tabulate c (Vector.length rows) (fn i => getFn (Vector.sub (rows, i)))}

    fun fieldOpt (c : 'a Col.col) (getFn : 'r -> 'a option) : 'r field =
      {name = Col.name c,
       build = fn rows => Col.tabulateOpt c (Vector.length rows) (fn i => getFn (Vector.sub (rows, i)))}

    fun fromRecords (fields : 'r field list) (rows : 'r list) : Col.col_data list * int =
      let
        val rowVec = Vector.fromList rows
        val n = Vector.length rowVec
        val cols = List.map (fn f => #build f rowVec) fields
      in
        (cols, n)
      end

    fun findCd (cols : Col.col_data list, nm : string) : Col.col_data =
      case List.find (fn cd => Col.dataName cd = nm) cols of
        SOME cd => cd
      | NONE => raise V8Col.ColumnNotFound ("column '" ^ nm ^ "' not found")

    fun get (c : 'a Col.col) (cols : Col.col_data list, rowIdx : int) : 'a =
      Col.get c (findCd (cols, Col.name c), rowIdx)

    fun getOpt (c : 'a Col.col) (cols : Col.col_data list, rowIdx : int) : 'a option =
      Col.getOpt c (findCd (cols, Col.name c), rowIdx)

    fun toRows (mkRow : Col.col_data list * int -> 'r) (cols : Col.col_data list, nrows : int) : 'r list =
      List.tabulate (nrows, fn i => mkRow (cols, i))
  end

  exception ColumnNotFound = V8Col.ColumnNotFound
  exception TypeMismatch = V8Col.TypeMismatch
  exception NullValue = V8Col.NullValue
  exception LengthMismatch = V8Col.LengthMismatch
  exception KeyConflict of string
  exception NaNKey of string
  exception SchemaError = V8Col.SchemaError
  exception ExecError = V8Exec.ExecError

  type describe_row = {
    col : string,
    count : int,
    nullCount : int,
    mean : real option,
    std : real option,
    minStr : string option,
    maxStr : string option
  }

  type sqlite_telemetry = {
    rowsFetched : int,
    pushedFilter : bool,
    pushedJoin : bool,
    pushedCols : string list,
    pushedLimit : int option,
    sqlText : string
  }

  type hash_entry = {
    cols : string list,
    index : V8Col.flat_hash
  }

  type ord_entry = {
    colName : string,
    sortedIdxs : int vector,
    colData : Col.col_data
  }

  type t = {
    plan : Plan.plan,
    trackers : SqliteBridge.step_counter list,
    cachedFrame : V8Exec.frame_data option ref,
    lastOptPlan : Plan.plan option ref,
    hashCache : hash_entry list ref,
    ordCache : ord_entry list ref
  }

  type ordered = {
    frame : V8Exec.frame_data,
    sortSpecs : Order.sort_spec list
  }

  type 'a expr = 'a Expr.t
  type agg = Agg.spec
  type win_spec = Win.spec

  val nextScanId = ref 0
  fun freshScanId () : string =
    let val i = !nextScanId + 1
    in nextScanId := i; "mem#" ^ Int.toString i end

  fun frameToScanSource (f : V8Exec.frame_data) : V8Plan.scan_source =
    let
      val colsList = List.tabulate (Vector.length (#columns f), fn i => Vector.sub (#columns f, i))
      val sch = List.map (fn cd => (Col.dataName cd, Col.dataKind cd)) colsList
    in
      {id = freshScanId (),
       schema = sch,
       nrows = #nrows f,
       columns = colsList,
       fds = #fds f,
       onReadCol = NONE,
       rejectNaN = #rejectNaN f}
    end

  fun makeMaterialized (f : V8Exec.frame_data) : t =
    {plan = V8Plan.Scan (frameToScanSource f, NONE),
     trackers = [],
     cachedFrame = ref (SOME f),
     lastOptPlan = ref NONE,
     hashCache = ref [],
     ordCache = ref []}

  fun makeLazy (p : Plan.plan, trs : SqliteBridge.step_counter list) : t =
    {plan = p,
     trackers = trs,
     cachedFrame = ref NONE,
     lastOptPlan = ref NONE,
     hashCache = ref [],
     ordCache = ref []}

  fun planOfChild (r : t) : Plan.plan * SqliteBridge.step_counter list =
    case !(#cachedFrame r) of
      SOME f => (V8Plan.Scan (frameToScanSource f, NONE), [])
    | NONE => (#plan r, #trackers r)

  fun dedupTrackers (ts : SqliteBridge.step_counter list) : SqliteBridge.step_counter list =
    let
      fun mem (_, []) = false
        | mem (x, y :: ys) = (x = y) orelse mem (x, ys)
      fun go ([], acc) = List.rev acc
        | go (x :: xs, acc) = if mem (x, acc) then go (xs, acc) else go (xs, x :: acc)
    in
      go (ts, [])
    end

  fun ensureFrame (r : t) : V8Exec.frame_data =
    case !(#cachedFrame r) of
      SOME f => f
    | NONE =>
        let
          val () = List.app SqliteBridge.resetCounter (#trackers r)
          val optP = V8Opt.optimize (#plan r)
          val f = V8Exec.exec optP
        in
          (#lastOptPlan r) := SOME optP;
          (#cachedFrame r) := SOME f;
          f
        end

  fun materialize (r : t) : t =
    makeMaterialized (ensureFrame r)

  fun frameCols (f : V8Exec.frame_data) : Col.col_data list =
    List.tabulate (Vector.length (#columns f), fn i => Vector.sub (#columns f, i))

  fun checkKeysAndNaN (keyNames : string list, rejectNaN : bool, f : V8Exec.frame_data) : unit =
    let
      val keyCds = List.map (fn nm => V8Exec.findCol (f, nm)) keyNames
      val () =
        List.app (fn cd =>
          if Col.dataKind cd = Col.KReal then
            let
              val n = #nrows f
              fun go i =
                if i >= n then ()
                else if not (Col.isNullAt (cd, i)) andalso Real.isNan (V8Col.getRealAt (cd, i)) then
                  raise NaNKey ("NaN value in key column '" ^ Col.dataName cd ^ "'")
                else go (i + 1)
            in
              go 0
            end
          else ()) keyCds
      val () =
        if rejectNaN then
          V8Col.checkColsNotNaN (#columns f, #nrows f)
          handle OrdHash.NaNKey => raise NaNKey "NaN value encountered"
        else ()
      val uniqIdxs = V8Col.distinctIdxs true keyCds (#nrows f) true
    in
      if Vector.length uniqIdxs < #nrows f then
        raise KeyConflict ("duplicate key detected on [" ^ String.concatWith ", " keyNames ^ "]")
      else ()
    end

  (* ---- Construction ---- *)

  fun empty (cols : Col.any_col list) : t =
    let
      val cds = List.map (fn c => #makeEmpty c (Col.anyName c)) cols
    in
      makeMaterialized (V8Exec.makeFrame (cds, 0, FdSet.empty, false))
    end

  fun emptyFromSpec {cols : Col.any_col list, keyCols : Col.any_col list,
                     fds : FdSet.t, rejectNaN : bool} : t =
    let
      val cds = List.map (fn c => #makeEmpty c (Col.anyName c)) cols
      val u = FdSet.setFromList (List.map Col.anyName cols)
      val kf =
        if List.null keyCols then fds
        else
          let
            val ks = FdSet.fromKeys {universe = u, keys = [FdSet.setFromList (List.map Col.anyName keyCols)]}
          in
            FdSet.fromList (FdSet.toList fds @ FdSet.toList ks)
          end
    in
      makeMaterialized (V8Exec.makeFrame (cds, 0, kf, rejectNaN))
    end

  fun inferNrowsFromCols (cols : Col.col_data list) : int =
    case cols of
      [] => 0
    | c :: _ => Col.dataLen c

  fun fromColumns (cols : Col.col_data list) : t =
    let
      val nr = inferNrowsFromCols cols
    in
      makeMaterialized (V8Exec.makeFrame (cols, nr, FdSet.empty, false))
    end

  fun fromColumnsRaw {columns : Col.col_data list, fds : FdSet.t, rejectNaN : bool} : t =
    let
      val nr = inferNrowsFromCols columns
      val f = V8Exec.makeFrame (columns, nr, fds, rejectNaN)
      val () =
        if rejectNaN then
          V8Col.checkColsNotNaN (#columns f, #nrows f)
          handle OrdHash.NaNKey => raise NaNKey "NaN value encountered"
        else ()
    in
      makeMaterialized f
    end

  fun fromColumnsWithKey (keyCols : Col.any_col list) (cols : Col.col_data list) : t =
    let
      val nr = inferNrowsFromCols cols
      val keyNames = List.map Col.anyName keyCols
      val u = FdSet.setFromList (List.map Col.dataName cols)
      val fds =
        if List.null keyNames then FdSet.empty
        else FdSet.fromKeys {universe = u, keys = [FdSet.setFromList keyNames]}
      val f = V8Exec.makeFrame (cols, nr, fds, true)
      val () = if List.null keyNames then () else checkKeysAndNaN (keyNames, true, f)
    in
      makeMaterialized f
    end

  fun fromRecords (fields : 'r Record.field list) (rows : 'r list) : t =
    let
      val (cols, nr) = Record.fromRecords fields rows
    in
      makeMaterialized (V8Exec.makeFrame (cols, nr, FdSet.empty, false))
    end

  fun fromRecordsWithKey (keyCols : Col.any_col list) (fields : 'r Record.field list) (rows : 'r list) : t =
    let
      val (cols, _) = Record.fromRecords fields rows
    in
      fromColumnsWithKey keyCols cols
    end

  fun toRecords (mkRow : Col.col_data list * int -> 'r) (r : t) : 'r list =
    let
      val f = ensureFrame r
    in
      Record.toRows mkRow (frameCols f, #nrows f)
    end

  fun toRecordsOrdered (mkRow : Col.col_data list * int -> 'r) (ord : ordered) : 'r list =
    let
      val f = #frame ord
    in
      Record.toRows mkRow (frameCols f, #nrows f)
    end

  (* ---- SQLite / CSV / JSON I/O ---- *)

  fun scanSqlite (db : Sqlite.db, tableName : string, schema : Col.any_col list) : t =
    let
      val tr = SqliteBridge.newCounter ()
      val schHints = List.map (fn c => (Col.anyName c, SOME (Col.anyKind c))) schema
      val sq : V8Plan.sqlite_scan = {
        db = db,
        table = tableName,
        alias = tableName,
        schema = schHints,
        tracker = SOME tr,
        colSql = List.map (fn c =>
          let val nm = Col.anyName c
          in (nm, SqliteBridge.quoteIdent tableName ^ "." ^ SqliteBridge.quoteIdent nm) end) schema,
        selectCols = NONE,
        wherePreds = [],
        joins = [],
        groupBy = NONE,
        aggs = [],
        orderBy = [],
        limit = NONE,
        offset = NONE,
        distinct = false,
        rejectNaN = false
      }
    in
      makeLazy (V8Plan.SqliteScan sq, [tr])
    end

  val fromSqlite = scanSqlite

  fun fromSqliteQuery (db : Sqlite.db, sql : string, schema : Col.any_col list) : t =
    let
      val tr = SqliteBridge.newCounter ()
      val hints = List.map (fn c => (Col.anyName c, SOME (Col.anyKind c))) schema
      val f = V8Exec.querySqliteDirect {
        db = db,
        sql = sql,
        params = [],
        tracker = SOME tr,
        schemaHints = hints,
        rejectNaN = false
      }
    in
      makeMaterialized f
    end

  fun sqliteColTypeOf (kd : Col.col_kind) : string =
    case kd of
      Col.KInt => "INTEGER"
    | Col.KInt64 => "INTEGER"
    | Col.KBool => "INTEGER"
    | Col.KDate => "INTEGER"
    | Col.KReal => "REAL"
    | _ => "TEXT"

  fun toSqliteVal (cd : Col.col_data, i : int) : SqliteValue.value =
    if Col.isNullAt (cd, i) then SqliteValue.Null
    else
      case Col.dataKind cd of
        Col.KInt => SqliteValue.Int (Int64.fromInt (V8Col.getIntAt (cd, i)))
      | Col.KInt64 => SqliteValue.Int (V8Col.getInt64At (cd, i))
      | Col.KReal => SqliteValue.Real (V8Col.getRealAt (cd, i))
      | Col.KBool => SqliteValue.Int (if V8Col.getBoolAt (cd, i) then Int64.fromInt 1 else Int64.fromInt 0)
      | Col.KDate => SqliteValue.Text (Col.showAt (cd, i))
      | _ => SqliteValue.Text (Col.showAt (cd, i))

  fun toSqlite (db : Sqlite.db, tableName : string, r : t) : unit =
    let
      val f = ensureFrame r
      val cols = frameCols f
      val qTbl = SqliteBridge.quoteIdent tableName
      val colDefs = String.concatWith ", " (List.map (fn cd =>
        SqliteBridge.quoteIdent (Col.dataName cd) ^ " " ^ sqliteColTypeOf (Col.dataKind cd)) cols)
      val createSql = "CREATE TABLE IF NOT EXISTS " ^ qTbl ^ " (" ^ colDefs ^ ")"
      val () = Sqlite.exec (db, createSql)
    in
      if #nrows f = 0 orelse List.null cols then ()
      else
        let
          val placeholders = String.concatWith ", " (List.map (fn _ => "?") cols)
          val colNamesSql = String.concatWith ", " (List.map (fn cd => SqliteBridge.quoteIdent (Col.dataName cd)) cols)
          val insertSql = "INSERT INTO " ^ qTbl ^ " (" ^ colNamesSql ^ ") VALUES (" ^ placeholders ^ ")"
          val () = Sqlite.exec (db, "BEGIN")
          val () =
            (Sqlite.withStmt (db, insertSql) (fn st =>
              let
                val nr = #nrows f
                fun loop i =
                  if i >= nr then ()
                  else
                    let
                      val vals = List.map (fn cd => toSqliteVal (cd, i)) cols
                    in
                      Sqlite.reset st;
                      Sqlite.bindAll (st, vals);
                      ignore (Sqlite.step st);
                      loop (i + 1)
                    end
              in
                loop 0
              end);
             Sqlite.exec (db, "COMMIT"))
            handle ex => ((Sqlite.exec (db, "ROLLBACK") handle _ => ()); raise ex)
        in
          ()
        end
    end

  fun parseCellForCol (c : Col.any_col, missing : string list) (raw : string) : exn option =
    let
      val trimmed = raw
    in
      if List.exists (fn m => m = trimmed) missing then NONE
      else
        case Col.anyKind c of
          Col.KInt =>
            (case Int.fromString trimmed of
               SOME n => SOME (V8Col.BoxInt n)
             | NONE => raise TypeMismatch ("CSV expected int for '" ^ Col.anyName c ^ "', got: " ^ trimmed))
        | Col.KInt64 =>
            (case Int64.fromString trimmed of
               SOME n => SOME (V8Col.BoxInt64 n)
             | NONE => raise TypeMismatch ("CSV expected int64 for '" ^ Col.anyName c ^ "', got: " ^ trimmed))
        | Col.KReal =>
            (case Real.fromString trimmed of
               SOME x => SOME (V8Col.BoxReal x)
             | NONE => raise TypeMismatch ("CSV expected real for '" ^ Col.anyName c ^ "', got: " ^ trimmed))
        | Col.KBool =>
            (case trimmed of
               "true" => SOME (V8Col.BoxBool true)
             | "TRUE" => SOME (V8Col.BoxBool true)
             | "1" => SOME (V8Col.BoxBool true)
             | "false" => SOME (V8Col.BoxBool false)
             | "FALSE" => SOME (V8Col.BoxBool false)
             | "0" => SOME (V8Col.BoxBool false)
             | _ => raise TypeMismatch ("CSV expected bool for '" ^ Col.anyName c ^ "', got: " ^ trimmed))
        | Col.KDate =>
            (SOME (V8Col.BoxDate (CalendarFormat.fromIsoDate trimmed))
             handle CivilDate.CalendarError _ =>
               raise TypeMismatch ("CSV expected ISO date for '" ^ Col.anyName c ^ "', got: " ^ trimmed))
        | Col.KString => SOME (V8Col.BoxStr trimmed)
        | Col.KCustom _ => SOME (V8Col.BoxStr trimmed)
    end

  fun buildColsFromCsvTable (schema : Col.any_col list, tbl : Csv.table, missing : string list) : t =
    let
      val rowVec = Vector.fromList (List.map Vector.fromList (#rows tbl))
      val nr = Vector.length rowVec
      val nc = List.length schema
      val cols =
        List.tabulate (nc, fn ci =>
          let
            val c = List.nth (schema, ci)
            val pk = V8Col.anyPackOptExn c
          in
            pk (Col.anyName c) nr (fn ri =>
              let val rv = Vector.sub (rowVec, ri)
              in
                if ci >= Vector.length rv then NONE
                else parseCellForCol (c, missing) (Vector.sub (rv, ci))
              end)
          end)
    in
      makeMaterialized (V8Exec.makeFrame (cols, nr, FdSet.empty, false))
    end

  fun fromCsvString {schema : Col.any_col list, hasHeader : bool, delim : char} (txt : string) : t =
    let
      val cfg : Csv.config = {
        delim = delim,
        quote = #"\"",
        hasHeader = hasHeader,
        missingTokens = ["", "NA", "NULL", "NaN"]
      }
      val tbl = Csv.parseString cfg txt
    in
      buildColsFromCsvTable (schema, tbl, #missingTokens cfg)
    end

  fun fromCsvFile {schema : Col.any_col list, hasHeader : bool, delim : char} (path : string) : t =
    let
      val cfg : Csv.config = {
        delim = delim,
        quote = #"\"",
        hasHeader = hasHeader,
        missingTokens = ["", "NA", "NULL", "NaN"]
      }
      val tbl = Csv.parseFile cfg path
    in
      buildColsFromCsvTable (schema, tbl, #missingTokens cfg)
    end

  fun frameToCsvTable (f : V8Exec.frame_data) : Csv.table =
    let
      val cols = frameCols f
      val nr = #nrows f
      val headers = List.map Col.dataName cols
      val rows = List.tabulate (nr, fn ri =>
        List.map (fn cd =>
          if Col.isNullAt (cd, ri) then ""
          else Col.showAt (cd, ri)) cols)
    in
      {headers = headers, rows = rows}
    end

  fun toCsvString {header : bool, delim : char} (r : t) : string =
    let
      val cfg : Csv.config = {
        delim = delim,
        quote = #"\"",
        hasHeader = header,
        missingTokens = ["", "NA", "NULL", "NaN"]
      }
    in
      Csv.writeString cfg (frameToCsvTable (ensureFrame r))
    end

  fun toCsvFile {header : bool, delim : char} (path : string) (r : t) : unit =
    let
      val cfg : Csv.config = {
        delim = delim,
        quote = #"\"",
        hasHeader = header,
        missingTokens = ["", "NA", "NULL", "NaN"]
      }
    in
      Csv.writeFile cfg path (frameToCsvTable (ensureFrame r))
    end

  fun smlNumToJson (s : string) : string =
    String.map (fn #"~" => #"-" | #"E" => #"e" | c => c) s

  fun jsonNumToSml (s : string) : string =
    String.map (fn #"-" => #"~" | c => c) s

  fun jsonToCellBox (c : Col.any_col, j : Json.value) : exn option =
    case j of
      Json.Null => NONE
    | Json.Number raw =>
        (case Json.toIntInf j of
           SOME iv =>
             (case Col.anyKind c of
                Col.KInt => SOME (V8Col.BoxInt (IntInf.toInt iv))
              | Col.KInt64 => SOME (V8Col.BoxInt64 (Int64.fromLarge iv))
              | Col.KReal => SOME (V8Col.BoxReal (Real.fromLargeInt iv))
              | _ => SOME (V8Col.BoxStr raw))
         | NONE =>
             (case Real.fromString (jsonNumToSml raw) of
                SOME rv =>
                  (case Col.anyKind c of
                     Col.KReal => SOME (V8Col.BoxReal rv)
                   | Col.KInt => SOME (V8Col.BoxInt (Real.round rv))
                   | _ => SOME (V8Col.BoxStr raw))
              | NONE => raise TypeMismatch ("invalid JSON number '" ^ raw ^ "'")))
    | Json.Bool bv =>
        (case Col.anyKind c of
           Col.KBool => SOME (V8Col.BoxBool bv)
         | _ => SOME (V8Col.BoxStr (Bool.toString bv)))
    | Json.String sv => parseCellForCol (c, []) sv
    | _ => raise TypeMismatch ("unsupported JSON cell in column '" ^ Col.anyName c ^ "'")

  fun cellToJson (cd : Col.col_data, i : int) : Json.value =
    if Col.isNullAt (cd, i) then Json.Null
    else
      case Col.dataKind cd of
        Col.KInt => Json.int (V8Col.getIntAt (cd, i))
      | Col.KInt64 => Json.intInf (Int64.toLarge (V8Col.getInt64At (cd, i)))
      | Col.KReal =>
          let val r = V8Col.getRealAt (cd, i)
          in if Real.isFinite r then Json.Number (smlNumToJson (Real.toString r)) else Json.Null end
      | Col.KBool => Json.Bool (V8Col.getBoolAt (cd, i))
      | Col.KDate => Json.String (Col.showAt (cd, i))
      | _ => Json.String (Col.showAt (cd, i))

  fun fromJson (schema : Col.any_col list) (jv : Json.value) : t =
    let
      val tbl = JsonBridge.fromJsonTable jv
      val rowVec = Vector.fromList (List.map Vector.fromList (#rows tbl))
      val nr = Vector.length rowVec
      val nc = List.length schema
      val cols =
        List.tabulate (nc, fn ci =>
          let
            val c = List.nth (schema, ci)
            val pk = V8Col.anyPackOptExn c
          in
            pk (Col.anyName c) nr (fn ri =>
              let val rv = Vector.sub (rowVec, ri)
              in
                if ci >= Vector.length rv then NONE
                else jsonToCellBox (c, Vector.sub (rv, ci))
              end)
          end)
    in
      makeMaterialized (V8Exec.makeFrame (cols, nr, FdSet.empty, false))
    end

  fun fromJsonString (schema : Col.any_col list) (s : string) : t =
    fromJson schema (Json.decode s)

  fun toJson (r : t) : Json.value =
    let
      val f = ensureFrame r
      val cols = frameCols f
      val nr = #nrows f
      val colsMeta = List.map (fn cd => (Col.dataName cd, Col.kindToString (Col.dataKind cd))) cols
      val rows = List.tabulate (nr, fn ri => List.map (fn cd => cellToJson (cd, ri)) cols)
    in
      JsonBridge.toJsonTable {columns = colsMeta, rows = rows}
    end

  fun toJsonString (r : t) : string =
    Json.encode (toJson r)

  (* ---- Inspection, Plan & Telemetry ---- *)

  fun nrows (r : t) : int = #nrows (ensureFrame r)
  fun ncols (r : t) : int = Vector.length (#columns (ensureFrame r))
  fun isEmpty (r : t) : bool = nrows r = 0

  fun schema (r : t) : (string * Col.col_kind) list =
    case !(#cachedFrame r) of
      SOME f => List.map (fn cd => (Col.dataName cd, Col.dataKind cd)) (frameCols f)
    | NONE => List.map (fn (nm, kdOpt) => (nm, Option.getOpt (kdOpt, Col.KCustom "unknown"))) (V8Plan.inferSchema (#plan r))

  fun colNames (r : t) : string list = List.map #1 (schema r)

  fun hasCol (r : t, nm : string) : bool =
    List.exists (fn (n, _) => n = nm) (schema r)

  fun colKind (r : t, nm : string) : Col.col_kind =
    case List.find (fn (n, _) => n = nm) (schema r) of
      SOME (_, kd) => kd
    | NONE => raise ColumnNotFound ("column '" ^ nm ^ "' not found")

  fun colData (r : t, nm : string) : Col.col_data =
    V8Exec.findCol (ensureFrame r, nm)

  fun columns (r : t) : Col.col_data list =
    frameCols (ensureFrame r)

  fun getCol (c : 'a Col.col) (r : t) : 'a vector =
    Col.toVector c (colData (r, Col.name c))

  fun getColOpt (c : 'a Col.col) (r : t) : 'a option vector =
    Col.toOptVector c (colData (r, Col.name c))

  fun limit (k : int) (r : t) : t =
    let
      val (p, ts) = planOfChild r
    in
      makeLazy (V8Plan.Limit {input = p, offset = 0, len = Int.max (0, k)}, ts)
    end

  fun takeRows (k : int) (r : t) : t = limit k r
  fun head (k : int) (r : t) : t = limit k r

  fun slice (off : int, len : int) (r : t) : t =
    let
      val (p, ts) = planOfChild r
    in
      makeLazy (V8Plan.Limit {input = p, offset = Int.max (0, off), len = Int.max (0, len)}, ts)
    end

  fun tail (k : int) (r : t) : t =
    let
      val f = ensureFrame r
      val nr = #nrows f
      val takeN = Int.max (0, Int.min (k, nr))
      val start = nr - takeN
      val cols' = List.map (fn cd => V8Col.slice (cd, start, takeN)) (frameCols f)
    in
      makeMaterialized (V8Exec.makeFrame (cols', takeN, #fds f, #rejectNaN f))
    end

  fun planOf (r : t) : Plan.plan = #plan r
  fun optimizePlan (r : t) : Plan.plan = V8Opt.optimize (#plan r)
  fun explain (r : t) : string = V8Opt.explainStr (#plan r)
  fun explainDoc (r : t) : TableFmt.role Pretty.doc = V8Opt.explain (#plan r)

  fun collectSqliteScans (p : Plan.plan) : V8Plan.sqlite_scan list =
    case p of
      V8Plan.Scan _ => []
    | V8Plan.SqliteScan sq => [sq]
    | V8Plan.Filter (inp, _) => collectSqliteScans inp
    | V8Plan.Project (inp, _) => collectSqliteScans inp
    | V8Plan.WithCols (inp, _) => collectSqliteScans inp
    | V8Plan.Join {left, right, ...} => collectSqliteScans left @ collectSqliteScans right
    | V8Plan.GroupBy {input, ...} => collectSqliteScans input
    | V8Plan.Sort {input, ...} => collectSqliteScans input
    | V8Plan.Window {input, ...} => collectSqliteScans input
    | V8Plan.Limit {input, ...} => collectSqliteScans input
    | V8Plan.Union {left, right, ...} => collectSqliteScans left @ collectSqliteScans right
    | V8Plan.Distinct {input, ...} => collectSqliteScans input
    | V8Plan.AsofJoin {left, right, ...} => collectSqliteScans left @ collectSqliteScans right
    | V8Plan.Explode {input, ...} => collectSqliteScans input
    | V8Plan.Pivot {input, ...} => collectSqliteScans input
    | V8Plan.Melt {input, ...} => collectSqliteScans input

  fun lastTelemetry (r : t) : sqlite_telemetry =
    let
      val optP =
        case !(#lastOptPlan r) of
          SOME p => p
        | NONE => V8Opt.optimize (#plan r)
      val sqs = collectSqliteScans optP
      val totalFetched = List.foldl (fn (tr, acc) => acc + SqliteBridge.fetchedRows tr) 0 (#trackers r)
    in
      case sqs of
        [] =>
          {rowsFetched = totalFetched,
           pushedFilter = false,
           pushedJoin = false,
           pushedCols = [],
           pushedLimit = NONE,
           sqlText = ""}
      | sq :: _ =>
          let
            val (sql, outSch) = V8Plan.buildSqliteSql sq
            val anyFilter = List.exists (fn s => not (List.null (#wherePreds s))) sqs
            val anyJoin = List.exists (fn s => not (List.null (#joins s))) sqs
          in
            {rowsFetched = totalFetched,
             pushedFilter = anyFilter,
             pushedJoin = anyJoin,
             pushedCols = List.map #1 outSch,
             pushedLimit = #limit sq,
             sqlText = sql}
          end
    end

  fun lastSql (r : t) : string = #sqlText (lastTelemetry r)

  (* ---- Darwen D6 Keys & Functional Dependencies ---- *)

  fun fds (r : t) : FdSet.t = #fds (ensureFrame r)

  fun keyCols (r : t) : string list list =
    let
      val f = ensureFrame r
      val u = FdSet.setFromList (colNames r)
      val ckeys = FdSet.candidateKeys {universe = u, fds = #fds f, maxKeys = 16}
    in
      List.map FdSet.setToList ckeys
    end

  fun addKey (keys : Col.any_col list) (r : t) : t =
    let
      val f = ensureFrame r
      val keyNames = List.map Col.anyName keys
      val () = if List.null keyNames then raise SchemaError "addKey: empty key" else ()
      val () = checkKeysAndNaN (keyNames, #rejectNaN f, f)
      val u = FdSet.setFromList (V8Exec.colNames f)
      val kf = FdSet.fromKeys {universe = u, keys = [FdSet.setFromList keyNames]}
      val mergedFds = FdSet.canonicalCover (FdSet.fromList (FdSet.toList (#fds f) @ FdSet.toList kf))
    in
      makeMaterialized (V8Exec.makeFrame (frameCols f, #nrows f, mergedFds, #rejectNaN f))
    end

  fun withFds (newFds : FdSet.t) (r : t) : t =
    let
      val f = ensureFrame r
    in
      makeMaterialized (V8Exec.makeFrame (frameCols f, #nrows f, FdSet.canonicalCover newFds, #rejectNaN f))
    end

  fun isSuperkey (cols : Col.any_col list) (r : t) : bool =
    let
      val f = ensureFrame r
      val u = FdSet.setFromList (V8Exec.colNames f)
      val cand = FdSet.setFromList (List.map Col.anyName cols)
    in
      FdSet.isSuperkey ({universe = u, fds = #fds f}, cand)
    end

  fun rejectNaN (r : t) : bool = #rejectNaN (ensureFrame r)

  fun withRejectNaN (flag : bool) (r : t) : t =
    let
      val f = ensureFrame r
      val cols = frameCols f
      val () =
        if flag then
          V8Col.checkColsNotNaN (#columns f, #nrows f)
          handle OrdHash.NaNKey => raise NaNKey "NaN value encountered"
        else ()
    in
      makeMaterialized (V8Exec.makeFrame (cols, #nrows f, #fds f, flag))
    end

  (* ---- Tier-1 Unordered Relational Algebra ---- *)

  fun select (pred : bool Expr.t) (r : t) : t =
    let val (p, ts) = planOfChild r
    in makeLazy (V8Plan.Filter (p, V8Expr.ensureBoxBool pred), ts) end

  val filter = select

  fun project (cols : Col.any_col list) (r : t) : t =
    let
      val (p, ts) = planOfChild r
      val items = List.map (fn c => V8Plan.mkColPassItem (Col.anyName c, SOME (Col.anyKind c))) cols
    in
      makeLazy (V8Plan.Project (p, items), ts)
    end

  fun projectNames (names : string list) (r : t) : t =
    let
      val (p, ts) = planOfChild r
      val items = List.map (fn nm => V8Plan.mkColPassItem (nm, NONE)) names
    in
      makeLazy (V8Plan.Project (p, items), ts)
    end

  fun dropCols (dropList : string list) (r : t) : t =
    let
      val kept = List.filter (fn nm => not (List.exists (fn d => d = nm) dropList)) (colNames r)
    in
      projectNames kept r
    end

  fun renameCols (mapping : (string * string) list) (r : t) : t =
    let
      val sch = schema r
      val items = List.map (fn (nm, kd) =>
        case List.find (fn (oldN, _) => oldN = nm) mapping of
          SOME (_, newN) =>
            {outName = newN,
             ast = V8Expr.ACol (nm, SOME kd),
             kind = SOME kd,
             evalAst = fn ast' => fn lu => fn n => V8Expr.evalAstToCol (newN, ast', lu, n),
             isOrig = true}
        | NONE => V8Plan.mkColPassItem (nm, SOME kd)) sch
      val (p, ts) = planOfChild r
    in
      makeLazy (V8Plan.Project (p, items), ts)
    end

  fun extend (c : 'a Col.col, e : 'a Expr.t) (r : t) : t =
    let
      val (p, ts) = planOfChild r
      val it = V8Plan.mkProjItemFast (c, e)
    in
      makeLazy (V8Plan.WithCols (p, [it]), ts)
    end

  val withCol = extend

  fun colAssign (c : 'a Col.col) (e : 'a Expr.t) : Plan.proj_item =
    V8Plan.mkProjItemFast (c, e)

  fun withCols (items : Plan.proj_item list) (r : t) : t =
    let val (p, ts) = planOfChild r
    in makeLazy (V8Plan.WithCols (p, items), ts) end

  fun makeJoin (how : V8Plan.join_how, leftOn : string list, rightOn : string list) (r1 : t, r2 : t) : t =
    let
      val (p1, ts1) = planOfChild r1
      val (p2, ts2) = planOfChild r2
      val ts = dedupTrackers (ts1 @ ts2)
    in
      makeLazy (V8Plan.Join {
        left = p1, right = p2,
        leftOn = leftOn, rightOn = rightOn,
        how = how, suffix = "_r",
        strategy = V8Plan.AutoJoin
      }, ts)
    end

  fun equijoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Inner, nms, nms) pair end

  fun equijoinOn (pairs : (string * string) list) (pair : t * t) : t =
    makeJoin (V8Plan.Inner, List.map #1 pairs, List.map #2 pairs) pair

  fun leftJoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Left, nms, nms) pair end

  fun rightJoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Right, nms, nms) pair end

  fun fullJoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Full, nms, nms) pair end

  fun semijoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Semi, nms, nms) pair end

  fun antijoin (onCols : Col.any_col list) (pair : t * t) : t =
    let val nms = List.map Col.anyName onCols
    in makeJoin (V8Plan.Anti, nms, nms) pair end

  fun crossJoin (pair : t * t) : t =
    makeJoin (V8Plan.Cross, [], []) pair

  fun union (r1 : t, r2 : t) : t =
    let
      val (p1, ts1) = planOfChild r1
      val (p2, ts2) = planOfChild r2
    in
      makeLazy (V8Plan.Union {left = p1, right = p2, all = false}, dedupTrackers (ts1 @ ts2))
    end

  fun unionAll (r1 : t, r2 : t) : t =
    let
      val (p1, ts1) = planOfChild r1
      val (p2, ts2) = planOfChild r2
    in
      makeLazy (V8Plan.Union {left = p1, right = p2, all = true}, dedupTrackers (ts1 @ ts2))
    end

  fun distinct (r : t) : t =
    let val (p, ts) = planOfChild r
    in makeLazy (V8Plan.Distinct {input = p, subset = NONE, keepFirst = true}, ts) end

  fun distinctOn (cols : Col.any_col list) (r : t) : t =
    let val (p, ts) = planOfChild r
    in makeLazy (V8Plan.Distinct {input = p, subset = SOME (List.map Col.anyName cols), keepFirst = true}, ts) end

  fun intersect (r1 : t, r2 : t) : t =
    let
      val f1 = ensureFrame r1
      val f2 = ensureFrame r2
      val cols1 = V8Exec.colNames f1
      val cols2 = V8Exec.colNames f2
      val () = if cols1 <> cols2 then raise SchemaError "intersect schema mismatch" else ()
      val u1 = V8Exec.execDistinct (f1, NONE, true)
      val c1 = frameCols u1
      val c2 = List.map (fn nm => V8Exec.findCol (f2, nm)) cols1
      val idxs = V8Col.semiOrAntiIdxs
        {rejectNaN = #rejectNaN f1 orelse #rejectNaN f2, skipNulls = false, keepMatched = true}
        (c1, #nrows u1, c2, #nrows f2)
      val u = FdSet.setFromList cols1
      val fds' = FdSet.propagateUnion {universe = u, left = #fds f1, right = #fds f2}
    in
      makeMaterialized (V8Exec.takeFrame (u1, idxs, fds'))
    end

  fun difference (r1 : t, r2 : t) : t =
    let
      val f1 = ensureFrame r1
      val f2 = ensureFrame r2
      val cols1 = V8Exec.colNames f1
      val cols2 = V8Exec.colNames f2
      val () = if cols1 <> cols2 then raise SchemaError "difference schema mismatch" else ()
      val u1 = V8Exec.execDistinct (f1, NONE, true)
      val c1 = frameCols u1
      val c2 = List.map (fn nm => V8Exec.findCol (f2, nm)) cols1
      val idxs = V8Col.semiOrAntiIdxs
        {rejectNaN = #rejectNaN f1 orelse #rejectNaN f2, skipNulls = false, keepMatched = false}
        (c1, #nrows u1, c2, #nrows f2)
    in
      makeMaterialized (V8Exec.takeFrame (u1, idxs, #fds u1))
    end

  fun groupBy (keys : Col.any_col list) (aggs : Agg.spec list) (r : t) : t =
    let val (p, ts) = planOfChild r
    in
      makeLazy (V8Plan.GroupBy {
        input = p,
        keys = List.map Col.anyName keys,
        aggs = aggs,
        maintainOrder = false
      }, ts)
    end

  fun aggAll (aggs : Agg.spec list) (r : t) : t = groupBy [] aggs r

  fun divide (r : t, s : t) : t =
    let
      val fr = ensureFrame r
      val fs = ensureFrame s
      val rNames = V8Exec.colNames fr
      val sNames = V8Exec.colNames fs
      val () =
        List.app (fn sn =>
          if List.exists (fn rn => rn = sn) rNames then ()
          else raise SchemaError ("divide: divisor column '" ^ sn ^ "' not in dividend")) sNames
      val qNames = List.filter (fn rn => not (List.exists (fn sn => sn = rn) sNames)) rNames
      val () = if List.null qNames then raise SchemaError "divide: quotient attributes empty" else ()
      val rMat = makeMaterialized fr
      val sDist = makeMaterialized (V8Exec.execDistinct (fs, NONE, true))
      val m = nrows sDist
    in
      if m = 0 then
        distinct (projectNames qNames rMat)
      else
        let
          val qsDist = distinct (projectNames (qNames @ sNames) rMat)
          val fqs = ensureFrame qsDist
          val fsDist = ensureFrame sDist
          val sCdsL = List.map (fn sn => V8Exec.findCol (fqs, sn)) sNames
          val sCdsR = List.map (fn sn => V8Exec.findCol (fsDist, sn)) sNames
          val matchIdxs = V8Col.semiOrAntiIdxs
            {rejectNaN = #rejectNaN fr orelse #rejectNaN fs, skipNulls = false, keepMatched = true}
            (sCdsL, #nrows fqs, sCdsR, m)
          val matched = V8Exec.takeFrame (fqs, matchIdxs, #fds fqs)
          val qCds = List.map (fn qn => V8Exec.findCol (matched, qn)) qNames
          val (_, buckets) = V8Col.groupBuckets (#rejectNaN matched) qCds (#nrows matched)
          val keptRepIdxs =
            Vector.fromList (List.mapPartial (fn b =>
              if Vector.length b = m andalso Vector.length b > 0 then SOME (Vector.sub (b, 0))
              else NONE) buckets)
          val outCols = List.map (fn qn => V8Col.take (V8Exec.findCol (matched, qn), keptRepIdxs)) qNames
          val u = FdSet.setFromList rNames
          val qSet = FdSet.setFromList qNames
          val fds' = FdSet.propagateProject {universe = u, keep = qSet, fds = #fds fr}
        in
          makeMaterialized (V8Exec.makeFrame (outCols, Vector.length keptRepIdxs, fds', #rejectNaN fr))
        end
    end

  fun bcnfNormalize (r : t) : t list =
    let
      fun normOne (rel : t) : t list =
        let
          val f = ensureFrame rel
          val attrs = V8Exec.colNames f
          val u = FdSet.setFromList attrs
          val fdSet = #fds f
        in
          if FdSet.isBcnf {universe = u, fds = fdSet} then [rel]
          else
            let
              val fdList = FdSet.toList (FdSet.canonicalCover fdSet)
              val violOpt =
                List.find (fn {lhs, rhs} =>
                  let
                    val extra = FdSet.setDiff (rhs, lhs)
                  in
                    not (List.null (FdSet.setToList extra)) andalso
                    not (FdSet.isSuperkey ({universe = u, fds = fdSet}, lhs))
                  end) fdList
            in
              case violOpt of
                NONE => [rel]
              | SOME {lhs, ...} =>
                  let
                    val xPlus = FdSet.closure (fdSet, lhs)
                    val xPlusList = FdSet.setToList xPlus
                    val dropFromR2 = FdSet.setDiff (xPlus, lhs)
                    val r2List = FdSet.setToList (FdSet.setDiff (u, dropFromR2))
                  in
                    if List.length xPlusList = List.length attrs orelse
                       List.length r2List = List.length attrs then
                      [rel]
                    else
                      let
                        val r1 = materialize (distinct (projectNames xPlusList rel))
                        val r2 = materialize (distinct (projectNames r2List rel))
                      in
                        normOne r1 @ normOne r2
                      end
                  end
            end
        end
    in
      normOne (materialize r)
    end

  (* ---- Adaptive Lazy Memoized Indexes ---- *)

  fun getOrBuildHashIndex (keyNames : string list, r : t) : V8Exec.frame_data * V8Col.flat_hash =
    let
      val f = ensureFrame r
    in
      case List.find (fn e => #cols e = keyNames) (!(#hashCache r)) of
        SOME e => (f, #index e)
      | NONE =>
          let
            val cds = List.map (fn nm => V8Exec.findCol (f, nm)) keyNames
            val idx = V8Col.buildFlatHash (#rejectNaN f, false) (cds, #nrows f)
            val _ = (#hashCache r) := {cols = keyNames, index = idx} :: !(#hashCache r)
          in
            (f, idx)
          end
    end

  fun buildHashIndex (cols : Col.any_col list) (r : t) : t =
    let
      val _ = getOrBuildHashIndex (List.map Col.anyName cols, r)
    in
      r
    end

  fun hasHashIndex (r : t, cols : string list) : bool =
    List.exists (fn e => #cols e = cols) (!(#hashCache r))

  fun getOrBuildOrdIndex (colName : string, r : t) : V8Exec.frame_data * ord_entry =
    let
      val f = ensureFrame r
    in
      case List.find (fn e => #colName e = colName) (!(#ordCache r)) of
        SOME e => (f, e)
      | NONE =>
          let
            val cd = V8Exec.findCol (f, colName)
            val sortedIdxs = V8Col.sortIdxs (#rejectNaN f) [(cd, false, true)] (#nrows f) true
            val entry = {colName = colName, sortedIdxs = sortedIdxs, colData = cd}
            val _ = (#ordCache r) := entry :: !(#ordCache r)
          in
            (f, entry)
          end
    end

  fun buildOrderedIndex (c : 'k Col.col) (r : t) : t =
    let
      val _ = getOrBuildOrdIndex (Col.name c, r)
    in
      r
    end

  fun hasOrderedIndex (r : t, nm : string) : bool =
    List.exists (fn e => #colName e = nm) (!(#ordCache r))

  fun lookup (c : 'k Col.col, k : 'k) (r : t) : t =
    let
      val nm = Col.name c
      val (f, fh) = getOrBuildHashIndex ([nm], r)
      val probeCd = Col.fromList c [k]
      val matches = V8Col.probeFlatHash (fh, false, [probeCd], 0)
      val idxs = Vector.fromList matches
      val fds' = FdSet.propagateSelect (#fds f, [FdSet.ConstEq nm])
    in
      makeMaterialized (V8Exec.takeFrame (f, idxs, fds'))
    end

  fun lookupMulti (pairs : (Col.any_col * exn) list) (r : t) : t =
    let
      val nms = List.map (fn (c, _) => Col.anyName c) pairs
      val (f, fh) = getOrBuildHashIndex (nms, r)
      val probeCds = List.map (fn (c, ex) =>
        V8Col.anyPackOptExn c (Col.anyName c) 1 (fn _ => SOME ex)) pairs
      val matches = V8Col.probeFlatHash (fh, false, probeCds, 0)
      val idxs = Vector.fromList matches
      val hints = List.map FdSet.ConstEq nms
      val fds' = FdSet.propagateSelect (#fds f, hints)
    in
      makeMaterialized (V8Exec.takeFrame (f, idxs, fds'))
    end

  fun rangeLookup (c : 'k Col.col, loOpt : 'k option, hiOpt : 'k option,
                   {inclusiveLo : bool, inclusiveHi : bool}) (r : t) : t =
    let
      val nm = Col.name c
      val (f, entry) = getOrBuildOrdIndex (nm, r)
      val cd = #colData entry
      val sIdxs = #sortedIdxs entry
      val n = Vector.length sIdxs
      (* Exclude trailing NULLs (sorted nullsLast=true) *)
      val nonNullEnd =
        let
          fun findEnd k =
            if k <= 0 then 0
            else if Col.isNullAt (cd, Vector.sub (sIdxs, k - 1)) then findEnd (k - 1)
            else k
        in
          findEnd n
        end
      val validIdxs =
        if nonNullEnd = n then sIdxs
        else Vector.tabulate (nonNullEnd, fn k => Vector.sub (sIdxs, k))
      val loPos =
        case loOpt of
          NONE => 0
        | SOME loV =>
            let val probe = Col.fromList c [loV]
            in V8Col.bsearchLowerBound (cd, validIdxs, probe, inclusiveLo) end
      val hiPos =
        case hiOpt of
          NONE => nonNullEnd
        | SOME hiV =>
            let val probe = Col.fromList c [hiV]
            in V8Col.bsearchUpperBound (cd, validIdxs, probe, inclusiveHi) end
      val loC = Int.max (0, Int.min (nonNullEnd, loPos))
      val hiC = Int.max (loC, Int.min (nonNullEnd, hiPos))
      val taken = Vector.tabulate (hiC - loC, fn k => Vector.sub (validIdxs, loC + k))
    in
      makeMaterialized (V8Exec.takeFrame (f, taken, #fds f))
    end

  (* ---- Tier-2 Ordered Relation, Windowing, and AsofJoin ---- *)

  fun orderBy (specs : Order.sort_spec list) (r : t) : ordered =
    let
      val (p, _) = planOfChild r
      val optP = V8Opt.optimize (V8Plan.Sort {input = p, keys = specs})
      val f = V8Exec.exec optP
    in
      {frame = f, sortSpecs = specs}
    end

  fun toRel (ord : ordered) : t = makeMaterialized (#frame ord)
  fun orderedNrows (ord : ordered) : int = #nrows (#frame ord)
  fun orderedNcols (ord : ordered) : int = Vector.length (#columns (#frame ord))
  fun orderedColNames (ord : ordered) : string list = V8Exec.colNames (#frame ord)
  fun orderedColData (ord : ordered, nm : string) : Col.col_data = V8Exec.findCol (#frame ord, nm)
  fun orderedGetCol (c : 'a Col.col) (ord : ordered) : 'a vector = Col.toVector c (orderedColData (ord, Col.name c))
  fun orderedGetColOpt (c : 'a Col.col) (ord : ordered) : 'a option vector = Col.toOptVector c (orderedColData (ord, Col.name c))

  fun orderedSlice (off : int, len : int) (ord : ordered) : ordered =
    let
      val f = #frame ord
      val nr = #nrows f
      val oClamped = Int.max (0, Int.min (nr, off))
      val aClamped = Int.max (0, Int.min (len, nr - oClamped))
      val cols' = List.map (fn cd => V8Col.slice (cd, oClamped, aClamped)) (frameCols f)
    in
      {frame = V8Exec.makeFrame (cols', aClamped, #fds f, #rejectNaN f),
       sortSpecs = #sortSpecs ord}
    end

  fun orderedTake (k : int) (ord : ordered) : ordered = orderedSlice (0, k) ord
  fun orderedHead (k : int) (ord : ordered) : ordered = orderedSlice (0, k) ord

  fun orderedTail (k : int) (ord : ordered) : ordered =
    let
      val nr = #nrows (#frame ord)
      val takeN = Int.max (0, Int.min (k, nr))
    in
      orderedSlice (nr - takeN, takeN) ord
    end

  fun window (partBy : Col.any_col list) (ordBy : Order.sort_spec list)
             (specs : Win.spec list) (r : t) : ordered =
    let
      val (p, _) = planOfChild r
      val optP = V8Opt.optimize (V8Plan.Window {
        input = p,
        partitionBy = List.map Col.anyName partBy,
        orderBy = ordBy,
        specs = specs
      })
      val f = V8Exec.exec optP
    in
      {frame = f, sortSpecs = ordBy}
    end

  fun windowOrdered (partBy : Col.any_col list) (specs : Win.spec list) (ord : ordered) : ordered =
    let
      val f = V8Exec.execWindow (#frame ord, List.map Col.anyName partBy, #sortSpecs ord, specs)
    in
      {frame = f, sortSpecs = #sortSpecs ord}
    end

  fun asofJoin {by : Col.any_col list, on : 'k Col.col, direction : 'k Order.asof_dir}
               (leftOrd : ordered, rightOrd : ordered) : ordered =
    let
      val nm = Col.name on
      val byNames = List.map Col.anyName by
      val fOut = V8Exec.execAsofJoin (#frame leftOrd, #frame rightOrd, byNames, nm, nm, direction, NONE, "_r")
    in
      {frame = fOut, sortSpecs = #sortSpecs leftOrd}
    end

  (* ---- DataFrame Wrangling ---- *)

  fun fillMissing (c : 'a Col.col, defaultVal : 'a) (r : t) : t =
    extend (c, Expr.coalesce (Expr.col c, Expr.litForCol (c, defaultVal))) r

  fun dropMissingIn (cols : Col.any_col list) (r : t) : t =
    let
      val f = ensureFrame r
      val nr = #nrows f
      val checkCds = List.map (fn c => V8Exec.findCol (f, Col.anyName c)) cols
      val idxs = Vector.fromList (List.filter (fn ri =>
        List.all (fn cd => not (Col.isNullAt (cd, ri))) checkCds) (List.tabulate (nr, fn i => i)))
    in
      makeMaterialized (V8Exec.takeFrame (f, idxs, #fds f))
    end

  fun dropMissing (r : t) : t =
    let
      val f = ensureFrame r
      val nr = #nrows f
      val allCds = frameCols f
      val idxs = Vector.fromList (List.filter (fn ri =>
        List.all (fn cd => not (Col.isNullAt (cd, ri))) allCds) (List.tabulate (nr, fn i => i)))
    in
      makeMaterialized (V8Exec.takeFrame (f, idxs, #fds f))
    end

  fun pivot {index : Col.any_col list, columns : Col.any_col,
             values : Col.any_col, agg : string} (r : t) : t =
    let val (p, ts) = planOfChild r
    in
      makeLazy (V8Plan.Pivot {
        input = p,
        index = List.map Col.anyName index,
        columns = Col.anyName columns,
        values = Col.anyName values,
        agg = agg
      }, ts)
    end

  fun melt {idVars : Col.any_col list, valueVars : Col.any_col list,
            varName : string, valName : string} (r : t) : t =
    let
      val (p, ts) = planOfChild r
      val vvOpt = if List.null valueVars then NONE else SOME (List.map Col.anyName valueVars)
    in
      makeLazy (V8Plan.Melt {
        input = p,
        idVars = List.map Col.anyName idVars,
        valueVars = vvOpt,
        varName = varName,
        valueName = valName
      }, ts)
    end

  fun explodeImpl (outer : bool) (listCol : 'a list Col.col, elemCol : 'a Col.col) (r : t) : t =
    let
      val f = ensureFrame r
      val nr = #nrows f
      val lName = Col.name listCol
      val eName = Col.name elemCol
      val lcd = V8Exec.findCol (f, lName)
      val idxsBuf : int DynArray.t = DynArray.new (Int.max (16, nr), 0)
      val elemsBuf : 'a option DynArray.t = DynArray.new (Int.max (16, nr), NONE)
      fun loop i =
        if i >= nr then ()
        else
          (case Col.getOpt listCol (lcd, i) of
             NONE =>
               if outer then (DynArray.push (idxsBuf, i); DynArray.push (elemsBuf, NONE)) else ()
           | SOME [] =>
               if outer then (DynArray.push (idxsBuf, i); DynArray.push (elemsBuf, NONE)) else ()
           | SOME xs =>
               List.app (fn x => (DynArray.push (idxsBuf, i); DynArray.push (elemsBuf, SOME x))) xs;
           loop (i + 1))
      val () = loop 0
      val rowIdxs = DynArray.toVector idxsBuf
      val outLen = Vector.length rowIdxs
      val elemCd = Col.tabulateOpt elemCol outLen (fn k => DynArray.sub (elemsBuf, k))
      val otherCols = List.mapPartial (fn cd =>
        let val nm = Col.dataName cd
        in
          if nm = lName then
            if eName = lName then SOME elemCd else NONE
          else if nm = eName then NONE
          else SOME (V8Col.take (cd, rowIdxs))
        end) (frameCols f)
      val finalCols =
        if List.exists (fn cd => Col.dataName cd = eName) otherCols then otherCols
        else otherCols @ [elemCd]
    in
      makeMaterialized (V8Exec.makeFrame (finalCols, outLen, FdSet.empty, #rejectNaN f))
    end

  fun explode (pair : 'a list Col.col * 'a Col.col) (r : t) : t = explodeImpl false pair r
  fun explodeOuter (pair : 'a list Col.col * 'a Col.col) (r : t) : t = explodeImpl true pair r

  fun describe (r : t) : describe_row list =
    let
      val f = ensureFrame r
      val nr = #nrows f
      fun descCol (cd : Col.col_data) : describe_row =
        let
          val nulls = Col.nullCount cd
          val cnt = nr - nulls
          val (meanOpt, stdOpt) =
            case Col.dataKind cd of
              Col.KInt =>
                if cnt = 0 then (NONE, NONE)
                else
                  let
                    fun sumGo (i, s, s2) =
                      if i >= nr then (s, s2)
                      else if Col.isNullAt (cd, i) then sumGo (i + 1, s, s2)
                      else
                        let val x = Real.fromInt (V8Col.getIntAt (cd, i))
                        in sumGo (i + 1, s + x, s2 + x * x) end
                    val (s, s2) = sumGo (0, 0.0, 0.0)
                    val mu = s / Real.fromInt cnt
                    val stOpt =
                      if cnt < 2 then NONE
                      else SOME (Math.sqrt (Real.max (0.0, (s2 - Real.fromInt cnt * mu * mu) / Real.fromInt (cnt - 1))))
                  in
                    (SOME mu, stOpt)
                  end
            | Col.KReal =>
                if cnt = 0 then (NONE, NONE)
                else
                  let
                    fun sumGo (i, s, s2, vc) =
                      if i >= nr then (s, s2, vc)
                      else if Col.isNullAt (cd, i) then sumGo (i + 1, s, s2, vc)
                      else
                        let val x = V8Col.getRealAt (cd, i)
                        in sumGo (i + 1, s + x, s2 + x * x, vc + 1) end
                    val (s, s2, vc) = sumGo (0, 0.0, 0.0, 0)
                  in
                    if vc = 0 then (NONE, NONE)
                    else
                      let
                        val mu = s / Real.fromInt vc
                        val stOpt =
                          if vc < 2 then NONE
                          else SOME (Math.sqrt (Real.max (0.0, (s2 - Real.fromInt vc * mu * mu) / Real.fromInt (vc - 1))))
                      in
                        (SOME mu, stOpt)
                      end
                  end
            | _ => (NONE, NONE)
          val (minIdxOpt, maxIdxOpt) =
            let
              fun scan (i, minI, maxI) =
                if i >= nr then (minI, maxI)
                else if Col.isNullAt (cd, i) then scan (i + 1, minI, maxI)
                else
                  let
                    val minI' =
                      case minI of
                        NONE => SOME i
                      | SOME m => if V8Col.compareAt (cd, i, m) = LESS then SOME i else SOME m
                    val maxI' =
                      case maxI of
                        NONE => SOME i
                      | SOME m => if V8Col.compareAt (cd, i, m) = GREATER then SOME i else SOME m
                  in
                    scan (i + 1, minI', maxI')
                  end
            in
              scan (0, NONE, NONE)
            end
        in
          {col = Col.dataName cd,
           count = cnt,
           nullCount = nulls,
           mean = meanOpt,
           std = stdOpt,
           minStr = Option.map (fn i => Col.showAt (cd, i)) minIdxOpt,
           maxStr = Option.map (fn i => Col.showAt (cd, i)) maxIdxOpt}
        end
    in
      List.map descCol (frameCols f)
    end

  fun sample {n : int, seed : int} (r : t) : t =
    let
      val f = ensureFrame r
      val nr = #nrows f
      val k = Int.max (0, Int.min (n, nr))
    in
      if k = 0 then makeMaterialized (V8Exec.takeFrame (f, Vector.fromList [], #fds f))
      else
        let
          val rng0 = Random.fromSeed (Word64.fromInt seed)
          val idxs = Array.tabulate (nr, fn i => i)
          fun shuffle (i, rng) =
            if i >= k then ()
            else
              let
                val (w, rng') = Random.word64 rng
                val j = i + Word64.toInt (Word64.mod (w, Word64.fromInt (nr - i)))
                val tmp = Array.sub (idxs, i)
              in
                Array.update (idxs, i, Array.sub (idxs, j));
                Array.update (idxs, j, tmp);
                shuffle (i + 1, rng')
              end
          val () = shuffle (0, rng0)
          val picked = Vector.tabulate (k, fn i => Array.sub (idxs, i))
        in
          makeMaterialized (V8Exec.takeFrame (f, picked, #fds f))
        end
    end

  fun concat (rs : t list) : t =
    case rs of
      [] => raise SchemaError "concat: empty relation list"
    | [r] => r
    | r0 :: rest => List.foldl (fn (r, acc) => unionAll (acc, r)) r0 rest

  fun hstack (rs : t list) : t =
    case rs of
      [] => raise SchemaError "hstack: empty relation list"
    | r0 :: rest =>
        let
          val fs = List.map ensureFrame rs
          val nr = #nrows (List.hd fs)
          val () = List.app (fn f =>
            if #nrows f <> nr then raise LengthMismatch "hstack row count mismatch" else ()) fs
          val allCols = List.concat (List.map frameCols fs)
          val rj = List.exists #rejectNaN fs
          val _ = (r0, rest)
        in
          makeMaterialized (V8Exec.makeFrame (allCols, nr, FdSet.empty, rj))
        end

  (* ---- Integrated Specialized Engines ---- *)

  fun toOltp (keyCols : Col.any_col list) (r : t) : Oltp.t =
    let
      val f = ensureFrame r
    in
      Oltp.fromColumns {
        cols = frameCols f,
        nrows = #nrows f,
        keyCols = List.map Col.anyName keyCols,
        fds = #fds f,
        rejectNaN = #rejectNaN f
      }
    end

  fun fromOltp (tbl : Oltp.t) : t =
    let
      val (cols, nr, fds, rejectNaN) = Oltp.toColumns tbl
    in
      makeMaterialized (V8Exec.makeFrame (cols, nr, fds, rejectNaN))
    end

  fun wcojRel {atoms : (string list * t) list, varOrder : string list} : t =
    let
      val colAtoms = List.map (fn (vars, rel) =>
        let val f = ensureFrame rel
        in (frameCols f, #nrows f, vars) end) atoms
      val (outCols, nr) = Wcoj.wcojColumns {vars = varOrder, atoms = colAtoms}
    in
      makeMaterialized (V8Exec.makeFrame (outCols, nr, FdSet.empty, false))
    end

  (* ---- Formatting, REPL & Parity Bridges ---- *)

  fun frameToFmtInput (title : string option, f : V8Exec.frame_data) : TableFmt.input =
    let
      val cols = frameCols f
      val nr = #nrows f
      val metas : TableFmt.col_meta list =
        List.map (fn cd =>
          let val tyStr = Col.kindToString (Col.dataKind cd)
          in {name = Col.dataName cd, ty = tyStr, align = TableFmt.alignForType tyStr} end) cols
      val maxShow = Int.min (nr, 30)
      val rows = List.tabulate (maxShow, fn ri =>
        List.map (fn cd =>
          if Col.isNullAt (cd, ri) then NONE else SOME (Col.showAt (cd, ri))) cols)
      val fdStrs =
        List.map (fn {lhs, rhs} =>
          "{" ^ String.concatWith "," (FdSet.setToList lhs) ^ "} -> {" ^
          String.concatWith "," (FdSet.setToList rhs) ^ "}") (FdSet.toList (#fds f))
      val u = FdSet.setFromList (V8Exec.colNames f)
      val cks = FdSet.candidateKeys {universe = u, fds = #fds f, maxKeys = 4}
      val keySum =
        if List.null cks then NONE
        else SOME (String.concatWith " | " (List.map (fn ks =>
          "(" ^ String.concatWith ", " (FdSet.setToList ks) ^ ")") cks))
    in
      {title = title,
       columns = metas,
       fds = fdStrs,
       keySummary = keySum,
       nrows = SOME nr,
       rows = rows}
    end

  fun toDoc (r : t) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc TableFmt.defaultConfig (frameToFmtInput (SOME "V8.rel", ensureFrame r))

  fun toString (r : t) : string =
    TableFmt.formatString TableFmt.asciiConfig (frameToFmtInput (SOME "V8.rel", ensureFrame r))

  fun orderedToDoc (ord : ordered) : TableFmt.role Pretty.doc =
    TableFmt.formatDoc TableFmt.defaultConfig (frameToFmtInput (SOME "V8.ordered", #frame ord))

  fun orderedToString (ord : ordered) : string =
    TableFmt.formatString TableFmt.asciiConfig (frameToFmtInput (SOME "V8.ordered", #frame ord))

  fun toReplDoc (width : int) (r : t) : Compiler.pretty =
    RelReplPrinter.toCompilerPretty width (toDoc r)

  fun orderedToReplDoc (width : int) (ord : ordered) : Compiler.pretty =
    RelReplPrinter.toCompilerPretty width (orderedToDoc ord)

  fun colToParityCell (cd : Col.col_data, i : int) : ParityHarness.cell =
    if Col.isNullAt (cd, i) then ParityHarness.CNull
    else
      case Col.dataKind cd of
        Col.KInt => ParityHarness.CInt (IntInf.fromInt (V8Col.getIntAt (cd, i)))
      | Col.KInt64 => ParityHarness.CInt (Int64.toLarge (V8Col.getInt64At (cd, i)))
      | Col.KReal => ParityHarness.CReal (V8Col.getRealAt (cd, i))
      | Col.KBool => ParityHarness.CBool (V8Col.getBoolAt (cd, i))
      | Col.KDate => ParityHarness.CDate (V8Col.getRataDieAt (cd, i))
      | _ => ParityHarness.CStr (Col.showAt (cd, i))

  fun frameToParityTable (workload : string, isOrdered : bool, f : V8Exec.frame_data) : ParityHarness.table =
    let
      val cols = frameCols f
      val nr = #nrows f
      val colMeta = List.map (fn cd => (Col.dataName cd, Col.kindToString (Col.dataKind cd))) cols
      val rawRows = List.tabulate (nr, fn ri => List.map (fn cd => colToParityCell (cd, ri)) cols)
      val rows = if isOrdered then rawRows else ListSort.sort ParityHarness.compareRow rawRows
    in
      {variant = "V8",
       workload = workload,
       ordered = isOrdered,
       columns = colMeta,
       rows = rows}
    end

  fun toCanonical (variantLabel : string, workload : string) (r : t) : ParityHarness.table =
    let val t0 = frameToParityTable (workload, false, ensureFrame r)
    in {variant = variantLabel, workload = #workload t0, ordered = false,
        columns = #columns t0, rows = #rows t0}
    end

  fun toCanonicalOrdered (variantLabel : string, workload : string) (ord : ordered) : ParityHarness.table =
    let val t0 = frameToParityTable (workload, true, #frame ord)
    in {variant = variantLabel, workload = #workload t0, ordered = true,
        columns = #columns t0, rows = #rows t0}
    end

  fun pipe (x : 'a, f : 'a -> 'b) : 'b = f x
end
