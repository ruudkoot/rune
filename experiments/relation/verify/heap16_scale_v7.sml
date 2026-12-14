(* 100,000-row on-disk SQLite load, scan, filter, equijoin, groupBy, and
   SQLite round-trip stress workload for V7 (--experimental-records) under 16 MiB heap limit. *)
structure Heap16ScaleV7 =
struct
  val dbPath = "/tmp/rune_verify_scale100k.sqlite"

  fun run () : unit =
    let
      type dim_r = {dimId : int, cat : int, weight : real}
      type fact_r = {id : int, dimId : int, grp : int, valReal : real}
      type join_r = {id : int, grp : int, amt : real}
      type agg_r = {grp : int, cnt : int, tot : real}

      val dk = V7Rel.key "dimId" ["dimId"] (fn (r : dim_r) => #dimId r) _ordHash
      val fk = V7Rel.key "id" ["id"] (fn (r : fact_r) => #id r) _ordHash
      val jk = V7Rel.key "id" ["id"] (fn (r : join_r) => #id r) _ordHash
      val ak = V7Rel.key "grp" ["grp"] (fn (r : agg_r) => #grp r) _ordHash

      val dSpec = V7Rel.makeSpec {
        name = NONE, policy = V7Rel.LazyMemo, keys = [V7Rel.anyKey dk],
        rowEqual = NONE, columns = [], fds = []
      }
      val fSpec = V7Rel.makeSpec {
        name = NONE, policy = V7Rel.LazyMemo, keys = [V7Rel.anyKey fk],
        rowEqual = NONE, columns = [], fds = []
      }
      val jSpec = V7Rel.makeSpec {
        name = NONE, policy = V7Rel.LazyMemo, keys = [V7Rel.anyKey jk],
        rowEqual = NONE, columns = [], fds = []
      }
      val aSpec = V7Rel.makeSpec {
        name = NONE, policy = V7Rel.LazyMemo, keys = [V7Rel.anyKey ak],
        rowEqual = NONE,
        columns = [
          V7Rel.Col.int ("grp", #grp),
          V7Rel.Col.int ("cnt", #cnt),
          V7Rel.Col.real ("tot", #tot)
        ],
        fds = []
      }

      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        let
          val ds = V7Rel.fromSqlite {
            db = db, sql = "SELECT dimId, cat, weight FROM dims", params = [],
            spec = dSpec,
            parseRow = fn row => {
              dimId = Sqlite.colInt (row, 0),
              cat = Sqlite.colInt (row, 1),
              weight = Sqlite.colReal (row, 2)
            },
            counter = NONE
          }
          val fs = V7Rel.fromSqlite {
            db = db, sql = "SELECT id, dimId, grp, valReal FROM facts", params = [],
            spec = fSpec,
            parseRow = fn row => {
              id = Sqlite.colInt (row, 0),
              dimId = Sqlite.colInt (row, 1),
              grp = Sqlite.colInt (row, 2),
              valReal = Sqlite.colReal (row, 3)
            },
            counter = NONE
          }
        in
          (ds, fs)
        end)

      val dFilt = V7Rel.select (fn d => #cat d = 0) dims
      val fFilt = V7Rel.select (fn f => #id f mod 2 = 0) facts
      val joined = V7Rel.equijoinOn {
        leftKey = #dimId, rightKey = #dimId, dict = _ordHash,
        eqPairs = [("dimId", "dimId")], spec = jSpec,
        merge = fn (f, d) => {id = #id f, grp = #grp f, amt = #valReal f * #weight d}
      } (fFilt, dFilt)
      val grouped = V7Rel.groupBy {
        by = #grp, byAttrs = ["grp"], aggAttrs = ["cnt", "tot"], dict = _ordHash,
        spec = aSpec,
        build = fn (g, rs) => {
          grp = g,
          cnt = V7Rel.Agg.run V7Rel.Agg.count rs,
          tot = V7Rel.Agg.run (V7Rel.Agg.sumReal #amt) rs
        }
      } joined
      val totalRows = Sqlite.withMemory (fn mdb =>
        let
          val () = V7Rel.toSqliteAuto mdb {table = "out", dropIfExists = true} grouped
          val back = V7Rel.fromSqlite {
            db = mdb, sql = "SELECT grp, cnt, tot FROM out", params = [],
            spec = aSpec,
            parseRow = fn row => {grp = Sqlite.colInt (row, 0), cnt = Sqlite.colInt (row, 1), tot = Sqlite.colReal (row, 2)},
            counter = NONE
          }
        in
          List.foldl (fn (r, s) => s + #cnt r) 0 (V7Rel.toList back)
        end)
    in
      if V7Rel.size grouped = 20 andalso totalRows = 12500 then
        print ("V7 100k OK: groups=20 matched=" ^ Int.toString totalRows ^ "\n")
      else
        raise Fail ("V7 100k mismatch: groups=" ^ Int.toString (V7Rel.size grouped)
                    ^ " matched=" ^ Int.toString totalRows)
    end
end

val () = Heap16ScaleV7.run ()
