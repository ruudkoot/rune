(* 100,000-row bounded-heap stress workloads (--heap-limit 16777216):
   - INIT: build 100k-row on-disk SQLite DB (/tmp/rune_verify_scale100k.sqlite)
   - SQLITE_V1..V5: 100k-row on-disk SQLite scan + filter + equijoin + groupBy + round-trip
   - INMEM_V1..V5: 100k-row pure in-memory scan + filter + equijoin + groupBy (no SQLite pager)
   - RT20K_V1..V5: 20k-row UC12a SQLite round-trip *)
structure Heap16Scale =
struct
  infix 0 |>
  fun x |> f = f x

  val nRows = 100000
  val nDims = 500
  val dbPath = "/tmp/rune_verify_scale100k.sqlite"

  fun buildScaleDb () : unit =
    let
      val () = (OS.FileSys.remove dbPath handle OS.SysErr _ => ())
      val () = Sqlite.withDb dbPath (fn db =>
        Sqlite.withTransaction db SqliteSql.TxImmediate (fn db' =>
          let
            val () = Sqlite.exec (db',
              "CREATE TABLE dims (dimId INTEGER PRIMARY KEY, cat INTEGER NOT NULL, weight REAL NOT NULL)")
            val () = Sqlite.exec (db',
              "CREATE TABLE facts (id INTEGER PRIMARY KEY, dimId INTEGER NOT NULL, grp INTEGER NOT NULL, valReal REAL NOT NULL)")
            val () = Sqlite.withStmt (db', "INSERT INTO dims VALUES (?, ?, ?)") (fn st =>
              let
                fun go d =
                  if d > nDims then ()
                  else
                    (Sqlite.reset st;
                     Sqlite.clearBindings st;
                     Sqlite.bindInt (st, 1, d);
                     Sqlite.bindInt (st, 2, d mod 4);
                     Sqlite.bindReal (st, 3, 1.0 + Real.fromInt (d mod 5) * 0.5);
                     ignore (Sqlite.step st);
                     go (d + 1))
              in
                go 1
              end)
            val () = Sqlite.withStmt (db', "INSERT INTO facts VALUES (?, ?, ?, ?)") (fn st =>
              let
                fun go i =
                  if i > nRows then ()
                  else
                    let
                      val k = i div 2
                    in
                      Sqlite.reset st;
                      Sqlite.clearBindings st;
                      Sqlite.bindInt (st, 1, i);
                      Sqlite.bindInt (st, 2, (k mod nDims) + 1);
                      Sqlite.bindInt (st, 3, (k div 4) mod 20);
                      Sqlite.bindReal (st, 4, 10.0 + Real.fromInt (i mod 1000) * 0.25);
                      ignore (Sqlite.step st);
                      go (i + 1)
                    end
              in
                go 1
              end)
          in
            ()
          end))
    in
      print ("INIT 100k SQLite DB OK: " ^ dbPath ^ "\n")
    end

  fun checkCounts (tag : string, groups : int, matched : int) : unit =
    if groups = 20 andalso matched = 12500 then
      print (tag ^ " OK: groups=20 matched=" ^ Int.toString matched ^ "\n")
    else
      raise Fail (tag ^ " mismatch: groups=" ^ Int.toString groups
                  ^ " matched=" ^ Int.toString matched)

  (* ---- 100k SQLite -> Relation -> Join -> GroupBy -> SQLite round-trip ---- *)

  fun runSqliteV1 () : unit =
    let
      type dim_r = {dimId : int, cat : int, weight : real}
      type fact_r = {id : int, dimId : int, grp : int, valReal : real}
      type join_r = {id : int, grp : int, amt : real}
      type agg_r = {grp : int, cnt : int, tot : real}

      val dk = V1Rel.uniqueKey {name = "dimId", get = fn (r : dim_r) => #dimId r, ordHash = OrdHash.int}
      val fk = V1Rel.uniqueKey {name = "id", get = fn (r : fact_r) => #id r, ordHash = OrdHash.int}
      val fdk = V1Rel.secondaryKey {name = "dimId", unique = false, get = fn (r : fact_r) => #dimId r, ordHash = OrdHash.int}
      val jk = V1Rel.uniqueKey {name = "id", get = fn (r : join_r) => #id r, ordHash = OrdHash.int}
      val ak = V1Rel.uniqueKey {name = "grp", get = fn (r : agg_r) => #grp r, ordHash = OrdHash.int}

      val dSpec = V1Rel.simpleSpec {policy = V1Rel.LazyMemo, primary = V1Rel.anyKey dk, rowEqual = NONE}
      val fSpec = V1Rel.spec {
        name = NONE, policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey fk, V1Rel.anyKey fdk],
        rowEqual = NONE, columns = [], fds = []
      }
      val jSpec = V1Rel.simpleSpec {policy = V1Rel.LazyMemo, primary = V1Rel.anyKey jk, rowEqual = NONE}
      val aSpec = V1Rel.spec {
        name = SOME "v1_out", policy = V1Rel.LazyMemo,
        keys = [V1Rel.anyKey ak], rowEqual = NONE,
        columns = [V1Rel.Col.int ("grp", #grp), V1Rel.Col.int ("cnt", #cnt), V1Rel.Col.real ("tot", #tot)],
        fds = []
      }
      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        (V1Rel.fromSqlite {
           db = db, sql = "SELECT dimId, cat, weight FROM dims", params = [], spec = dSpec,
           parseRow = fn row => {dimId = Sqlite.colInt (row, 0), cat = Sqlite.colInt (row, 1), weight = Sqlite.colReal (row, 2)},
           counter = NONE
         },
         V1Rel.fromSqlite {
           db = db, sql = "SELECT id, dimId, grp, valReal FROM facts", params = [], spec = fSpec,
           parseRow = fn row => {id = Sqlite.colInt (row, 0), dimId = Sqlite.colInt (row, 1), grp = Sqlite.colInt (row, 2), valReal = Sqlite.colReal (row, 3)},
           counter = NONE
         }))
      val joined = V1Rel.equijoin {
        leftKey = fdk, rightKey = dk, spec = jSpec,
        combine = fn (f, d) => {id = #id f, grp = #grp f, amt = #valReal f * #weight d}
      } (V1Rel.select (fn f => #id f mod 2 = 0) facts, V1Rel.select (fn d => #cat d = 0) dims)
      val grouped = V1Rel.groupBy {
        get = #grp, ordHash = OrdHash.int, spec = aSpec,
        build = fn (g, rs) => {grp = g, cnt = V1Rel.Agg.run V1Rel.Agg.count rs, tot = V1Rel.Agg.run (V1Rel.Agg.sumReal #amt) rs}
      } joined
      val matched = List.foldl (fn (r, s) => s + #cnt r) 0 (V1Rel.toList grouped)
    in
      checkCounts ("V1 100k SQLite", V1Rel.size grouped, matched)
    end

  fun runSqliteV2 () : unit =
    let
      val cCat = V2.Col.int "cat"
      val cWeight = V2.Col.real "weight"
      val cId = V2.Col.int "id"
      val cGrp = V2.Col.int "grp"
      val cVal = V2.Col.real "valReal"
      val cAmt = V2.Col.real "amt"
      val cCnt = V2.Col.int "cnt"
      val cTot = V2.Col.real "tot"
      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        (V2.fromSqlite (db, "dims"), V2.fromSqlite (db, "facts")))
      val joined = V2.equijoin [("dimId", "dimId")]
        (V2.select (V2.Expr.eq (V2.Expr.modInt (V2.Expr.col cId, V2.Expr.litInt 2), V2.Expr.litInt 0)) facts,
         V2.select (V2.Expr.eq (V2.Expr.col cCat, V2.Expr.litInt 0)) dims)
      val grouped = V2.groupBy [V2.Col.any cGrp] [V2.Agg.count cCnt, V2.Agg.sum (cTot, cAmt)]
        (V2.extend (cAmt, V2.Expr.mul (V2.Expr.col cVal, V2.Expr.col cWeight)) joined)
      val cntVec = Option.valOf (V2.Col.getIntVector (V2.colData (grouped, "cnt")))
      val matched = Vector.foldl (op +) 0 cntVec
    in
      checkCounts ("V2 100k SQLite", V2.nrows grouped, matched)
    end

  fun runSqliteV3 () : unit =
    let
      val grouped = Sqlite.withDb dbPath (fn db =>
        V3.fromSqliteTable {db = db, table = "facts", tracker = NONE}
        |> V3.filter (V3.E.eq (V3.E.modulo (V3.E.col "id", V3.E.int 2), V3.E.int 0))
        |> V3.join {
             right = V3.fromSqliteTable {db = db, table = "dims", tracker = NONE}
                     |> V3.filter (V3.E.eq (V3.E.col "cat", V3.E.int 0)),
             on = ["dimId"],
             how = V3.Inner
           }
        |> V3.withColumn ("amt", V3.E.mul (V3.E.col "valReal", V3.E.col "weight"))
        |> V3.groupBy ["grp"] [V3.A.count "cnt", V3.A.sum ("tot", V3.E.col "amt")]
        |> V3.collect)
      val back = Sqlite.withMemory (fn mdb =>
        (V3.toSqliteTable {db = mdb, table = "out", dropIfExists = true} grouped;
         V3.fromSqliteQuery {db = mdb, sql = "SELECT grp, cnt, tot FROM out", params = [], tracker = NONE}))
      val nGrps = V3.nrows back
      fun sumCol i acc =
        if i >= nGrps then acc
        else
          case V3.cell (back, i, "cnt") of
            V3Col.SInt n => sumCol (i + 1) (acc + n)
          | _ => sumCol (i + 1) acc
    in
      checkCounts ("V3 100k SQLite", nGrps, sumCol 0 0)
    end

  fun runSqliteV4 () : unit =
    let
      type dim_r = {dimId : int, cat : int, weight : real}
      type fact_r = {id : int, dimId : int, grp : int, valReal : real}
      type join_r = {id : int, grp : int, amt : real}
      type agg_r = {grp : int, cnt : int, tot : real}
      val dimOrd = OrdHash.contramap (fn (r : dim_r) => (#dimId r, (#cat r, #weight r)), fn _ => "")
        (OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.realTotal)))
      val factOrd = OrdHash.contramap (fn (r : fact_r) => ((#id r, #dimId r), (#grp r, #valReal r)), fn _ => "")
        (OrdHash.pair (OrdHash.pair (OrdHash.int, OrdHash.int), OrdHash.pair (OrdHash.int, OrdHash.realTotal)))
      val joinOrd = OrdHash.contramap (fn (r : join_r) => (#id r, (#grp r, #amt r)), fn _ => "")
        (OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.realTotal)))
      val aggOrd = OrdHash.contramap (fn (r : agg_r) => (#grp r, (#cnt r, #tot r)), fn _ => "")
        (OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.int, OrdHash.realTotal)))
      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        (BoolRel.fromList dimOrd (List.map (fn row => {
           dimId = Sqlite.colInt (row, 0), cat = Sqlite.colInt (row, 1), weight = Sqlite.colReal (row, 2)
         }) (Sqlite.query (db, "SELECT dimId, cat, weight FROM dims", []))),
         BoolRel.fromList factOrd (List.map (fn row => {
           id = Sqlite.colInt (row, 0), dimId = Sqlite.colInt (row, 1), grp = Sqlite.colInt (row, 2), valReal = Sqlite.colReal (row, 3)
         }) (Sqlite.query (db, "SELECT id, dimId, grp, valReal FROM facts", [])))))
      val joined = BoolRel.equijoin {
        leftKey = #dimId, rightKey = #dimId, keyOrd = OrdHash.int,
        combine = fn (f, d) => {id = #id f, grp = #grp f, amt = #valReal f * #weight d},
        outOrd = joinOrd
      } (BoolRel.select (fn f => #id f mod 2 = 0) facts, BoolRel.select (fn d => #cat d = 0) dims)
      val grouped = BoolRel.groupBy {
        key = #grp, keyOrd = OrdHash.int,
        agg = fn (g, rs) => {grp = g, cnt = V4Agg.count rs, tot = V4Agg.sumReal #amt rs},
        outOrd = aggOrd
      } joined
      val matched = List.foldl (fn (r, s) => s + #cnt r) 0 (BoolRel.support grouped)
    in
      checkCounts ("V4 100k SQLite", BoolRel.supportSize grouped, matched)
    end

  fun runSqliteV5 () : unit =
    let
      val (dims, facts) = Sqlite.withDb dbPath (fn db =>
        (V5.fromSqliteTable db "dims", V5.fromSqliteTable db "facts"))
      val dFilt = V5.select (fn row =>
        case row of [_, V5.CInt c, _] => IntInf.toInt c = 0 | _ => false) dims
      val fFilt = V5.select (fn row =>
        case row of [V5.CInt id, _, _, _] => IntInf.toInt id mod 2 = 0 | _ => false) facts
      val joined = V5.naturalJoin (fFilt, dFilt)
      val ext = V5.extendCol (("amt", "real"), fn row =>
        case row of [_, _, _, V5.CReal v, _, V5.CReal w] => V5.CReal (v * w) | _ => V5.CReal 0.0) joined
      val grouped = V5.groupByAggs ["grp"] [("cnt", V5.AggCount), ("tot", V5.AggSum "amt")] ext
      val matched = List.foldl (fn (row, s) =>
        case row of [_, V5.CInt c, _] => s + IntInf.toInt c | _ => s) 0 (V5.toRows grouped)
    in
      checkCounts ("V5 100k SQLite", V5.size grouped, matched)
    end

  (* ---- 100k Pure In-Memory Scan + Filter + Join + GroupBy ---- *)

  fun runInmemV2 () : unit =
    let
      val cDimId = V2.Col.int "dimId"
      val cCat = V2.Col.int "cat"
      val cWeight = V2.Col.real "weight"
      val cId = V2.Col.int "id"
      val cGrp = V2.Col.int "grp"
      val cVal = V2.Col.real "valReal"
      val cAmt = V2.Col.real "amt"
      val cCnt = V2.Col.int "cnt"
      val cTot = V2.Col.real "tot"
      val dims = V2.fromColumns [
        V2.Col.ofIntVector "dimId" (Vector.tabulate (nDims, fn i => i + 1)),
        V2.Col.ofIntVector "cat" (Vector.tabulate (nDims, fn i => (i + 1) mod 4)),
        V2.Col.ofRealVector "weight" (RealVector.tabulate (nDims, fn i => 1.0 + Real.fromInt ((i + 1) mod 5) * 0.5))
      ]
      val facts = V2.fromColumns [
        V2.Col.ofIntVector "id" (Vector.tabulate (nRows, fn i => i + 1)),
        V2.Col.ofIntVector "dimId" (Vector.tabulate (nRows, fn i => (((i + 1) div 2) mod nDims) + 1)),
        V2.Col.ofIntVector "grp" (Vector.tabulate (nRows, fn i => (((i + 1) div 2) div 4) mod 20)),
        V2.Col.ofRealVector "valReal" (RealVector.tabulate (nRows, fn i => 10.0 + Real.fromInt ((i + 1) mod 1000) * 0.25))
      ]
      val joined = V2.equijoin [("dimId", "dimId")]
        (V2.select (V2.Expr.eq (V2.Expr.modInt (V2.Expr.col cId, V2.Expr.litInt 2), V2.Expr.litInt 0)) facts,
         V2.select (V2.Expr.eq (V2.Expr.col cCat, V2.Expr.litInt 0)) dims)
      val grouped = V2.groupBy [V2.Col.any cGrp] [V2.Agg.count cCnt, V2.Agg.sum (cTot, cAmt)]
        (V2.extend (cAmt, V2.Expr.mul (V2.Expr.col cVal, V2.Expr.col cWeight)) joined)
      val cntVec = Option.valOf (V2.Col.getIntVector (V2.colData (grouped, "cnt")))
      val matched = Vector.foldl (op +) 0 cntVec
    in
      checkCounts ("V2 100k InMem", V2.nrows grouped, matched)
    end

  fun runInmemV3 () : unit =
    let
      val dims = V3.fromColumns [
        V3Col.fromIntVec ("dimId", Vector.tabulate (nDims, fn i => i + 1)),
        V3Col.fromIntVec ("cat", Vector.tabulate (nDims, fn i => (i + 1) mod 4)),
        V3Col.fromRealVec ("weight", RealVector.tabulate (nDims, fn i => 1.0 + Real.fromInt ((i + 1) mod 5) * 0.5))
      ]
      val facts = V3.fromColumns [
        V3Col.fromIntVec ("id", Vector.tabulate (nRows, fn i => i + 1)),
        V3Col.fromIntVec ("dimId", Vector.tabulate (nRows, fn i => (((i + 1) div 2) mod nDims) + 1)),
        V3Col.fromIntVec ("grp", Vector.tabulate (nRows, fn i => (((i + 1) div 2) div 4) mod 20)),
        V3Col.fromRealVec ("valReal", RealVector.tabulate (nRows, fn i => 10.0 + Real.fromInt ((i + 1) mod 1000) * 0.25))
      ]
      val grouped =
        V3.lazy facts
        |> V3.filter (V3.E.eq (V3.E.modulo (V3.E.col "id", V3.E.int 2), V3.E.int 0))
        |> V3.join {
             right = V3.lazy dims |> V3.filter (V3.E.eq (V3.E.col "cat", V3.E.int 0)),
             on = ["dimId"], how = V3.Inner
           }
        |> V3.withColumn ("amt", V3.E.mul (V3.E.col "valReal", V3.E.col "weight"))
        |> V3.groupBy ["grp"] [V3.A.count "cnt", V3.A.sum ("tot", V3.E.col "amt")]
        |> V3.collect
      val nGrps = V3.nrows grouped
      fun sumCol i acc =
        if i >= nGrps then acc
        else
          case V3.cell (grouped, i, "cnt") of
            V3Col.SInt n => sumCol (i + 1) (acc + n)
          | _ => sumCol (i + 1) acc
    in
      checkCounts ("V3 100k InMem", nGrps, sumCol 0 0)
    end

  (* ---- 20k UC12a SQLite Round-Trip ---- *)

  fun runRt20kV1 () : unit =
    let
      type r = {id : int, bucket : int, code : string, valReal : real}
      type a = {bucket : int, cnt : int, tot : real}
      val k = V1Rel.uniqueKey {name = "id", get = fn (x : r) => #id x, ordHash = OrdHash.int}
      val ka = V1Rel.uniqueKey {name = "bucket", get = fn (x : a) => #bucket x, ordHash = OrdHash.int}
      val sp = V1Rel.spec {
        name = SOME "rt20k", policy = V1Rel.EagerHash, keys = [V1Rel.anyKey k], rowEqual = NONE,
        columns = [V1Rel.Col.int ("id", #id), V1Rel.Col.int ("bucket", #bucket),
                   V1Rel.Col.string ("code", #code), V1Rel.Col.real ("valReal", #valReal)],
        fds = []
      }
      val asp = V1Rel.simpleSpec {policy = V1Rel.EagerHash, primary = V1Rel.anyKey ka, rowEqual = NONE}
      val src = V1Rel.fromList sp (List.tabulate (20000, fn i => {
        id = i + 1, bucket = ((i + 1) div 2) mod 20, code = "C", valReal = 1.0 + Real.fromInt (i mod 100)
      }))
      val back = Sqlite.withMemory (fn db =>
        (V1Rel.toSqliteAuto db {table = "t", dropIfExists = true} src;
         V1Rel.fromSqlite {
           db = db, sql = "SELECT id, bucket, code, valReal FROM t", params = [], spec = sp,
           parseRow = fn row => {
             id = Sqlite.colInt (row, 0), bucket = Sqlite.colInt (row, 1),
             code = Sqlite.colText (row, 2), valReal = Sqlite.colReal (row, 3)
           },
           counter = NONE
         }))
      val g = V1Rel.groupBy {
        get = #bucket, ordHash = OrdHash.int, spec = asp,
        build = fn (b, rs) => {bucket = b, cnt = V1Rel.Agg.run V1Rel.Agg.count rs, tot = V1Rel.Agg.run (V1Rel.Agg.sumReal #valReal) rs}
      } (V1Rel.select (fn r => #id r mod 2 = 0) back)
      val matched = List.foldl (fn (r, s) => s + #cnt r) 0 (V1Rel.toList g)
    in
      if V1Rel.size g = 20 andalso matched = 10000 then
        print ("V1 20k SQLite RT OK: groups=20 matched=" ^ Int.toString matched ^ "\n")
      else
        raise Fail ("V1 20k SQLite RT mismatch: groups=" ^ Int.toString (V1Rel.size g)
                    ^ " matched=" ^ Int.toString matched)
    end

  fun runRt20kV2 () : unit =
    let
      val cId = V2.Col.int "id"
      val cBk = V2.Col.int "bucket"
      val cVal = V2.Col.real "valReal"
      val cCnt = V2.Col.int "cnt"
      val cTot = V2.Col.real "tot"
      val src = V2.fromColumns [
        V2.Col.ofIntVector "id" (Vector.tabulate (20000, fn i => i + 1)),
        V2.Col.ofIntVector "bucket" (Vector.tabulate (20000, fn i => ((i + 1) div 2) mod 20)),
        V2.Col.ofRealVector "valReal" (RealVector.tabulate (20000, fn i => 1.0 + Real.fromInt (i mod 100)))
      ]
      val back = Sqlite.withMemory (fn db => (V2.toSqlite (db, "t", true) src; V2.fromSqlite (db, "t")))
      val g = V2.groupBy [V2.Col.any cBk] [V2.Agg.count cCnt, V2.Agg.sum (cTot, cVal)]
        (V2.select (V2.Expr.eq (V2.Expr.modInt (V2.Expr.col cId, V2.Expr.litInt 2), V2.Expr.litInt 0)) back)
      val cntVec = Option.valOf (V2.Col.getIntVector (V2.colData (g, "cnt")))
      val matched = Vector.foldl (op +) 0 cntVec
    in
      if V2.nrows g = 20 andalso matched = 10000 then
        print ("V2 20k SQLite RT OK: groups=20 matched=" ^ Int.toString matched ^ "\n")
      else
        raise Fail ("V2 20k SQLite RT mismatch: groups=" ^ Int.toString (V2.nrows g)
                    ^ " matched=" ^ Int.toString matched)
    end

  fun runRt20kV3 () : unit =
    let
      val src = V3.fromColumns [
        V3Col.fromIntVec ("id", Vector.tabulate (20000, fn i => i + 1)),
        V3Col.fromIntVec ("bucket", Vector.tabulate (20000, fn i => ((i + 1) div 2) mod 20)),
        V3Col.fromRealVec ("valReal", RealVector.tabulate (20000, fn i => 1.0 + Real.fromInt (i mod 100)))
      ]
      val g = Sqlite.withMemory (fn db =>
        (V3.toSqliteTable {db = db, table = "t", dropIfExists = true} src;
         V3.fromSqliteTable {db = db, table = "t", tracker = NONE}
         |> V3.filter (V3.E.eq (V3.E.modulo (V3.E.col "id", V3.E.int 2), V3.E.int 0))
         |> V3.groupBy ["bucket"] [V3.A.count "cnt", V3.A.sum ("tot", V3.E.col "valReal")]
         |> V3.collect))
      val nGrps = V3.nrows g
      fun sumCol i acc =
        if i >= nGrps then acc
        else case V3.cell (g, i, "cnt") of V3Col.SInt n => sumCol (i + 1) (acc + n) | _ => sumCol (i + 1) acc
      val matched = sumCol 0 0
    in
      if nGrps = 20 andalso matched = 10000 then
        print ("V3 20k SQLite RT OK: groups=20 matched=" ^ Int.toString matched ^ "\n")
      else
        raise Fail ("V3 20k SQLite RT mismatch: groups=" ^ Int.toString nGrps
                    ^ " matched=" ^ Int.toString matched)
    end

  fun runSqliteV8 () : unit =
    let
      val cDimId = V8.Col.int "dimId"
      val cCat = V8.Col.int "cat"
      val cWeight = V8.Col.real "weight"
      val cId = V8.Col.int "id"
      val cGrp = V8.Col.int "grp"
      val cVal = V8.Col.real "valReal"
      val cCnt = V8.Col.int "cnt"
      val cTot = V8.Col.real "tot"
      val grouped = Sqlite.withDb dbPath (fn db =>
        let
          val facts =
            V8.fromSqlite (db, "facts", [
              V8.Col.any cId, V8.Col.any cDimId, V8.Col.any cGrp, V8.Col.any cVal
            ])
            |> V8.filter (V8.Expr.eq (V8.Expr.modInt (V8.Expr.col cId, V8.Expr.litInt 2), V8.Expr.litInt 0))
          val dims =
            V8.fromSqlite (db, "dims", [
              V8.Col.any cDimId, V8.Col.any cCat, V8.Col.any cWeight
            ])
            |> V8.filter (V8.Expr.eq (V8.Expr.col cCat, V8.Expr.litInt 0))
          val joined = V8.equijoin [V8.Col.any cDimId] (facts, dims)
        in
          V8.groupBy [V8.Col.any cGrp] [
            V8.Agg.count cCnt,
            V8.Agg.sumExpr cTot (V8.Expr.mul (V8.Expr.col cVal, V8.Expr.col cWeight))
          ] joined
          |> V8.materialize
        end)
      val back = Sqlite.withMemory (fn mdb =>
        (V8.toSqlite (mdb, "out", grouped);
         V8.fromSqlite (mdb, "out", [V8.Col.any cGrp, V8.Col.any cCnt, V8.Col.any cTot])
         |> V8.materialize))
      val nGrps = V8.nrows back
      val cntVec = V8.getCol cCnt back
      val matched = Vector.foldl (op +) 0 cntVec
    in
      checkCounts ("V8 100k SQLite", nGrps, matched)
    end

  fun runInmemV8 () : unit =
    let
      val cDimId = V8.Col.int "dimId"
      val cCat = V8.Col.int "cat"
      val cWeight = V8.Col.real "weight"
      val cId = V8.Col.int "id"
      val cGrp = V8.Col.int "grp"
      val cVal = V8.Col.real "valReal"
      val cCnt = V8.Col.int "cnt"
      val cTot = V8.Col.real "tot"
      val dims = V8.fromColumns [
        V8.Col.tabulate cDimId nDims (fn i => i + 1),
        V8.Col.tabulate cCat nDims (fn i => (i + 1) mod 4),
        V8.Col.tabulate cWeight nDims (fn i => 1.0 + Real.fromInt ((i + 1) mod 5) * 0.5)
      ]
      val facts = V8.fromColumns [
        V8.Col.tabulate cId nRows (fn i => i + 1),
        V8.Col.tabulate cDimId nRows (fn i => (((i + 1) div 2) mod nDims) + 1),
        V8.Col.tabulate cGrp nRows (fn i => (((i + 1) div 2) div 4) mod 20),
        V8.Col.tabulate cVal nRows (fn i => 10.0 + Real.fromInt ((i + 1) mod 1000) * 0.25)
      ]
      val joined = V8.equijoin [V8.Col.any cDimId] (
        V8.filter (V8.Expr.eq (V8.Expr.modInt (V8.Expr.col cId, V8.Expr.litInt 2), V8.Expr.litInt 0)) facts,
        V8.filter (V8.Expr.eq (V8.Expr.col cCat, V8.Expr.litInt 0)) dims
      )
      val grouped =
        V8.groupBy [V8.Col.any cGrp] [
          V8.Agg.count cCnt,
          V8.Agg.sumExpr cTot (V8.Expr.mul (V8.Expr.col cVal, V8.Expr.col cWeight))
        ] joined
        |> V8.materialize
      val nGrps = V8.nrows grouped
      val cntVec = V8.getCol cCnt grouped
      val matched = Vector.foldl (op +) 0 cntVec
    in
      checkCounts ("V8 100k InMem", nGrps, matched)
    end

  fun main () : unit =
    case CommandLine.arguments () of
      ["INIT"] => buildScaleDb ()
    | ["SQLITE_V1"] => runSqliteV1 ()
    | ["SQLITE_V2"] => runSqliteV2 ()
    | ["SQLITE_V3"] => runSqliteV3 ()
    | ["SQLITE_V4"] => runSqliteV4 ()
    | ["SQLITE_V5"] => runSqliteV5 ()
    | ["SQLITE_V8"] => runSqliteV8 ()
    | ["INMEM_V2"] => runInmemV2 ()
    | ["INMEM_V3"] => runInmemV3 ()
    | ["INMEM_V8"] => runInmemV8 ()
    | ["RT20K_V1"] => runRt20kV1 ()
    | ["RT20K_V2"] => runRt20kV2 ()
    | ["RT20K_V3"] => runRt20kV3 ()
    | _ => (buildScaleDb (); runSqliteV3 (); runSqliteV8 (); runInmemV2 (); runInmemV3 (); runInmemV8 (); runRt20kV1 (); runRt20kV2 (); runRt20kV3 ())
end

val () = Heap16Scale.main ()
