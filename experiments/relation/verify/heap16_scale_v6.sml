(* 100,000-row on-disk SQLite load, scan, filter, equijoin, and groupBy
   stress workload for V6 (--experimental-relations) under 16 MiB heap limit. *)
structure Heap16ScaleV6 =
struct
  val dbPath = "/tmp/rune_verify_scale100k.sqlite"

  fun run () : unit =
    let
      val dimSpec = RelRt.specOf (relation [] : {dimId : int, cat : int, weight : real} relation key (dimId))
      val factSpec = RelRt.specOf (relation [] : {id : int, dimId : int, grp : int, valReal : real} relation key (id))
      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        let
          val ds = RelRt.fromRows dimSpec (List.map (fn row => {
            dimId = Sqlite.colInt (row, 0),
            cat = Sqlite.colInt (row, 1),
            weight = Sqlite.colReal (row, 2)
          }) (Sqlite.query (db, "SELECT dimId, cat, weight FROM dims", [])))
          val fs = RelRt.fromRows factSpec (List.map (fn row => {
            id = Sqlite.colInt (row, 0),
            dimId = Sqlite.colInt (row, 1),
            grp = Sqlite.colInt (row, 2),
            valReal = Sqlite.colReal (row, 3)
          }) (Sqlite.query (db, "SELECT id, dimId, grp, valReal FROM facts", [])))
        in
          (ds, fs)
        end)
      val dFilt = select dims (cat = 0)
      val fFilt = select facts (id mod 2 = 0)
      val joined = naturalJoin fFilt dFilt
      val ext = extend joined {amt = valReal * weight}
      val grouped =
        groupby ext by (grp) {
          cnt = count,
          tot = sum amt
        }
      val totalRows = List.foldl (fn (r, s) => s + #cnt r) 0 (RelRt.toRows grouped)
    in
      if RelRt.size grouped = 20 andalso totalRows = 12500 then
        print ("V6 100k OK: groups=20 matched=" ^ Int.toString totalRows ^ "\n")
      else
        raise Fail ("V6 100k mismatch: groups=" ^ Int.toString (RelRt.size grouped)
                    ^ " matched=" ^ Int.toString totalRows)
    end
end

val () = Heap16ScaleV6.run ()
