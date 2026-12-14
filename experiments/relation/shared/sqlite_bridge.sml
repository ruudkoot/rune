(* Bidirectional lib/sqlite table/query import, export, and UC12b
   row-step instrumentation wrapper. *)
structure SqliteBridge =
struct
  type sql_table = {
    columns : (string * string) list,
    rows : SqliteValue.value list list
  }

  type step_counter = int ref

  fun newCounter () : step_counter = ref 0

  fun resetCounter (c : step_counter) : unit = c := 0

  fun fetchedRows (c : step_counter) : int = !c

  fun quoteIdent (name : string) : string =
    let
      val n = String.size name
      val b = CharBuf.new 32
      fun go i =
        if i >= n then ()
        else
          let val c = String.sub (name, i)
          in if c = #"\"" then CharBuf.pushString (b, "\"\"")
             else CharBuf.pushChar (b, c);
             go (i + 1)
          end
    in
      CharBuf.pushChar (b, #"\"");
      go 0;
      CharBuf.pushChar (b, #"\"");
      CharBuf.contents b
    end

  fun stepCounted (counter : step_counter) (st : Sqlite.stmt) : Sqlite.row option =
    case Sqlite.step st of
      SOME r => (counter := !counter + 1; SOME r)
    | NONE => NONE

  fun stepAllCounted (counter : step_counter) (st : Sqlite.stmt) : Sqlite.row list =
    let
      fun go acc =
        case stepCounted counter st of
          SOME r => go (r :: acc)
        | NONE => List.rev acc
    in
      go []
    end

  fun queryCounted (counter : step_counter)
                   (db : Sqlite.db, sql : string, params : SqliteValue.value list)
                   : Sqlite.row list =
    Sqlite.withStmt (db, sql) (fn st =>
      (Sqlite.bindAll (st, params);
       stepAllCounted counter st))

  fun inferColType (v : SqliteValue.value) : string =
    case v of
      SqliteValue.Null => "null"
    | SqliteValue.Int _ => "int"
    | SqliteValue.Real _ => "real"
    | SqliteValue.Text _ => "string"
    | SqliteValue.Blob _ => "blob"

  fun queryTableCounted (counter : step_counter)
                        (db : Sqlite.db, sql : string, params : SqliteValue.value list)
                        : sql_table =
    Sqlite.withStmt (db, sql) (fn st =>
      let
        val () = Sqlite.bindAll (st, params)
        val ncols = Sqlite.columnCount st
        val names = List.tabulate (ncols, fn i => Sqlite.columnName (st, i))
        val rows = stepAllCounted counter st
        val rowVals = List.map Sqlite.columnValues rows
        val types =
          case rowVals of
            [] => List.tabulate (ncols, fn _ => "unknown")
          | first :: _ =>
              let
                fun findType idx =
                  let
                    fun scan [] = "null"
                      | scan (r :: rs) =
                          case List.nth (r, idx) of
                            SqliteValue.Null => scan rs
                          | v => inferColType v
                  in
                    scan rowVals
                  end
              in
                List.tabulate (List.length first, findType)
              end
        val cols = ListPair.zip (names, types)
      in
        {columns = cols, rows = rowVals}
      end)

  fun queryTable (db : Sqlite.db, sql : string, params : SqliteValue.value list) : sql_table =
    queryTableCounted (newCounter ()) (db, sql, params)

  fun loadTableCounted (counter : step_counter) (db : Sqlite.db) (tableName : string) : sql_table =
    queryTableCounted counter (db, "SELECT * FROM " ^ quoteIdent tableName, [])

  fun loadTable (db : Sqlite.db) (tableName : string) : sql_table =
    loadTableCounted (newCounter ()) db tableName

  fun sqlTypeOf (ty : string) : string =
    case ty of
      "int" => "INTEGER"
    | "int64" => "INTEGER"
    | "date" => "INTEGER"
    | "bool" => "INTEGER"
    | "real" => "REAL"
    | "blob" => "BLOB"
    | _ => "TEXT"

  fun writeTable (db : Sqlite.db)
                 {table : string,
                  columns : (string * string) list,
                  rows : SqliteValue.value list list,
                  dropIfExists : bool} : unit =
    let
      val qTable = quoteIdent table
      val colDefs =
        String.concatWith ", "
          (List.map (fn (n, t) => quoteIdent n ^ " " ^ sqlTypeOf t) columns)
      val placeholders =
        String.concatWith ", " (List.tabulate (List.length columns, fn _ => "?"))
      val insertSql = "INSERT INTO " ^ qTable ^ " VALUES (" ^ placeholders ^ ")"
    in
      Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
        (if dropIfExists then Sqlite.exec (db', "DROP TABLE IF EXISTS " ^ qTable) else ();
         Sqlite.exec (db', "CREATE TABLE IF NOT EXISTS " ^ qTable ^ " (" ^ colDefs ^ ")");
         Sqlite.withStmt (db', insertSql) (fn st =>
           List.app (fn vals =>
             (Sqlite.reset st;
              Sqlite.clearBindings st;
              Sqlite.bindAll (st, vals);
              ignore (Sqlite.step st))) rows)))
    end
end
