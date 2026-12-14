(* 100,000-row on-disk SQLite pushdown load, scan, filter, equijoin, groupBy,
   and SQLite round-trip stress workload for V9 (--experimental-records) under
   16 MiB heap limit. *)
structure Heap16ScaleV9 =
struct
  infix 0 |>
  fun x |> f = f x

  val dbPath = "/tmp/rune_verify_scale100k.sqlite"

  fun run () : unit =
    let
      type agg_r = {grp : int, cnt : int, tot : real}
      val ak = V9Rel.key "grp" ["grp"] (fn (r : agg_r) => #grp r) _ordHash
      val aSpec = V9Rel.makeSpec {
        name = SOME "out_v9",
        policy = V9Rel.EagerHash,
        keys = [V9Rel.anyKey ak],
        rowEqual = NONE,
        columns = [
          V9Rel.Col.int ("grp", #grp),
          V9Rel.Col.int ("cnt", #cnt),
          V9Rel.Col.real ("tot", #tot)
        ],
        fds = []
      }
      val factsSch = [
        ("id", V9Expr.TInt),
        ("dimId", V9Expr.TInt),
        ("grp", V9Expr.TInt),
        ("valReal", V9Expr.TReal)
      ]
      val dimsSch = [
        ("dimId", V9Expr.TInt),
        ("cat", V9Expr.TInt),
        ("weight", V9Expr.TReal)
      ]
      val cntTracker = SqliteBridge.newCounter ()

      val grouped : agg_r V9Rel.rel = Sqlite.withDb dbPath (fn db =>
        let
          val plan =
            V9Plan.scanSqlite {db = db, table = "facts", schema = factsSch, tracker = SOME cntTracker}
            |> V9Plan.filter (V9Expr.E.eq (V9Expr.E.modulo (V9Expr.E.col "id", V9Expr.E.int 2), V9Expr.E.int 0))
            |> V9Plan.join {
                 right =
                   V9Plan.scanSqlite {db = db, table = "dims", schema = dimsSch, tracker = SOME cntTracker}
                   |> V9Plan.filter (V9Expr.E.eq (V9Expr.E.col "cat", V9Expr.E.int 0)),
                 leftOn = ["dimId"],
                 rightOn = ["dimId"],
                 how = V9Plan.Inner,
                 suffix = "_r"
               }
            |> V9Plan.groupBy ["grp"] [
                 V9Expr.A.count "cnt",
                 V9Expr.A.sum ("tot", V9Expr.E.mul (V9Expr.E.col "valReal", V9Expr.E.col "weight"))
               ]
        in
          V9Plan.toRel {
            spec = aSpec,
            decode = fn rv => {
              grp = V9Plan.rowInt (rv, "grp"),
              cnt = V9Plan.rowInt (rv, "cnt"),
              tot = V9Plan.rowReal (rv, "tot")
            }
          } plan
        end)

      val fetched = SqliteBridge.fetchedRows cntTracker
      val totalRows = Sqlite.withMemory (fn mdb =>
        let
          val () = V9Rel.toSqliteAuto mdb {table = "out", dropIfExists = true} grouped
          val back = V9Rel.fromSqlite {
            db = mdb, sql = "SELECT grp, cnt, tot FROM out", params = [],
            spec = aSpec,
            parseRow = fn row => {
              grp = Sqlite.colInt (row, 0),
              cnt = Sqlite.colInt (row, 1),
              tot = Sqlite.colReal (row, 2)
            },
            counter = NONE
          }
        in
          List.foldl (fn (r, s) => s + #cnt r) 0 (V9Rel.toList back)
        end)
    in
      if V9Rel.size grouped = 20 andalso totalRows = 12500 andalso fetched <= 20 then
        print ("V9 100k SQLite OK: groups=20 matched=" ^ Int.toString totalRows
               ^ " fetched=" ^ Int.toString fetched ^ "\n")
      else
        raise Fail ("V9 100k SQLite mismatch: groups=" ^ Int.toString (V9Rel.size grouped)
                    ^ " matched=" ^ Int.toString totalRows
                    ^ " fetched=" ^ Int.toString fetched)
    end
end

val () = Heap16ScaleV9.run ()
