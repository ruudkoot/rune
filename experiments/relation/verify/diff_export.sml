(* Exports UcData deterministic datasets to JSON + SQLite for the independent
   Python sqlite3/numpy/scipy differential oracle (M10). Pure 7-bit ASCII SML '97. *)
structure DiffExport =
struct
  fun sanitizeNum (s : string) : string =
    String.map (fn #"~" => #"-" | c => c) s

  fun sanitizeJson (v : Json.value) : Json.value =
    case v of
      Json.Number s => Json.Number (sanitizeNum s)
    | Json.Array xs => Json.Array (List.map sanitizeJson xs)
    | Json.Object kvs => Json.Object (List.map (fn (k, x) => (k, sanitizeJson x)) kvs)
    | other => other

  fun jReal (x : real) : Json.value =
    Json.Number (sanitizeNum (Real.fmt (StringCvt.GEN (SOME 16)) x))

  fun jDate (d : CivilDate.t) : Json.value =
    Json.String (CalendarFormat.toIsoDate d)

  fun writeTextFile (path : string, txt : string) : unit =
    let
      val () = UcData.ensureParentDir path
      val out = TextIO.openOut path
    in
      (TextIO.output (out, txt);
       TextIO.closeOut out)
      handle e => (TextIO.closeOut out handle _ => (); raise e)
    end

  fun exportAll () : unit =
    let
      val tpch = UcData.tpchDefault
      val p = UcData.tpchParams

      val uc1Json = Json.Object [
        ("depts", Json.Array (List.map (fn d => Json.Object [
          ("deptId", Json.int (#deptId d)),
          ("deptName", Json.String (#deptName d)),
          ("budget", jReal (#budget d))
        ]) UcData.uc1Depts)),
        ("emps", Json.Array (List.map (fn e => Json.Object [
          ("empId", Json.int (#empId e)),
          ("empName", Json.String (#empName e)),
          ("deptId", Json.int (#deptId e)),
          ("salary", jReal (#salary e)),
          ("active", Json.Bool (#active e))
        ]) UcData.uc1Emps)),
        ("assignments", Json.Array (List.map (fn a => Json.Object [
          ("empId", Json.int (#empId a)),
          ("projId", Json.int (#projId a)),
          ("hours", Json.int (#hours a))
        ]) UcData.uc1Assignments)),
        ("engProjects", Json.Array (List.map (fn k => Json.Object [
          ("projId", Json.int (#projId k))
        ]) UcData.uc1EngProjects)),
        ("skillTeamA", Json.Array (List.map (fn s => Json.Object [
          ("empId", Json.int (#empId s)),
          ("tag", Json.String (#tag s))
        ]) UcData.uc1SkillTeamA)),
        ("skillTeamB", Json.Array (List.map (fn s => Json.Object [
          ("empId", Json.int (#empId s)),
          ("tag", Json.String (#tag s))
        ]) UcData.uc1SkillTeamB))
      ]

      val uc2Json = Json.Object [
        ("params", Json.Object [
          ("q1MaxShipDate", jDate (#q1MaxShipDate p)),
          ("q3Segment", Json.String (#q3Segment p)),
          ("q3Date", jDate (#q3Date p)),
          ("q5Region", Json.String (#q5Region p)),
          ("q5StartDate", jDate (#q5StartDate p)),
          ("q5EndDate", jDate (#q5EndDate p)),
          ("q9PartSubstr", Json.String (#q9PartSubstr p)),
          ("q21Nation", Json.String (#q21Nation p))
        ]),
        ("regions", Json.Array (List.map (fn r => Json.Object [
          ("r_regionkey", Json.int (#r_regionkey r)),
          ("r_name", Json.String (#r_name r))
        ]) (#regions tpch))),
        ("nations", Json.Array (List.map (fn n => Json.Object [
          ("n_nationkey", Json.int (#n_nationkey n)),
          ("n_name", Json.String (#n_name n)),
          ("n_regionkey", Json.int (#n_regionkey n))
        ]) (#nations tpch))),
        ("suppliers", Json.Array (List.map (fn s => Json.Object [
          ("s_suppkey", Json.int (#s_suppkey s)),
          ("s_name", Json.String (#s_name s)),
          ("s_nationkey", Json.int (#s_nationkey s)),
          ("s_acctbal", jReal (#s_acctbal s))
        ]) (#suppliers tpch))),
        ("customers", Json.Array (List.map (fn c => Json.Object [
          ("c_custkey", Json.int (#c_custkey c)),
          ("c_name", Json.String (#c_name c)),
          ("c_nationkey", Json.int (#c_nationkey c)),
          ("c_mktsegment", Json.String (#c_mktsegment c)),
          ("c_acctbal", jReal (#c_acctbal c))
        ]) (#customers tpch))),
        ("parts", Json.Array (List.map (fn pt => Json.Object [
          ("p_partkey", Json.int (#p_partkey pt)),
          ("p_name", Json.String (#p_name pt)),
          ("p_type", Json.String (#p_type pt)),
          ("p_size", Json.int (#p_size pt)),
          ("p_retailprice", jReal (#p_retailprice pt))
        ]) (#parts tpch))),
        ("partsupps", Json.Array (List.map (fn ps => Json.Object [
          ("ps_partkey", Json.int (#ps_partkey ps)),
          ("ps_suppkey", Json.int (#ps_suppkey ps)),
          ("ps_availqty", Json.int (#ps_availqty ps)),
          ("ps_supplycost", jReal (#ps_supplycost ps))
        ]) (#partsupps tpch))),
        ("orders", Json.Array (List.map (fn o1 => Json.Object [
          ("o_orderkey", Json.int (#o_orderkey o1)),
          ("o_custkey", Json.int (#o_custkey o1)),
          ("o_orderstatus", Json.String (#o_orderstatus o1)),
          ("o_totalprice", jReal (#o_totalprice o1)),
          ("o_orderdate", jDate (#o_orderdate o1)),
          ("o_shippriority", Json.int (#o_shippriority o1))
        ]) (#orders tpch))),
        ("lineitems", Json.Array (List.map (fn l => Json.Object [
          ("l_orderkey", Json.int (#l_orderkey l)),
          ("l_partkey", Json.int (#l_partkey l)),
          ("l_suppkey", Json.int (#l_suppkey l)),
          ("l_linenumber", Json.int (#l_linenumber l)),
          ("l_quantity", jReal (#l_quantity l)),
          ("l_extendedprice", jReal (#l_extendedprice l)),
          ("l_discount", jReal (#l_discount l)),
          ("l_tax", jReal (#l_tax l)),
          ("l_returnflag", Json.String (#l_returnflag l)),
          ("l_linestatus", Json.String (#l_linestatus l)),
          ("l_shipdate", jDate (#l_shipdate l)),
          ("l_commitdate", jDate (#l_commitdate l)),
          ("l_receiptdate", jDate (#l_receiptdate l))
        ]) (#lineitems tpch)))
      ]

      val uc4Json = Json.Object [
        ("dirtyCsv", Json.String UcData.uc4DirtyCsv),
        ("staticPivotRows", Json.Array (List.map (fn r => Json.Object [
          ("region", Json.String (#region r)),
          ("product", Json.String (#product r)),
          ("sales", jReal (#sales r))
        ]) UcData.uc4StaticPivotRows)),
        ("nestedTagRows", Json.Array (List.map (fn r => Json.Object [
          ("itemId", Json.int (#itemId r)),
          ("title", Json.String (#title r)),
          ("tags", Json.Array (List.map Json.String (#tags r)))
        ]) UcData.uc4NestedTagRows))
      ]

      val uc5Json = Json.Object [
        ("asofToleranceMs", Json.int UcData.uc5AsofToleranceMs),
        ("quotes", Json.Array (List.map (fn q => Json.Object [
          ("quoteId", Json.int (#quoteId q)),
          ("symbol", Json.String (#symbol q)),
          ("tsMs", Json.int (#tsMs q)),
          ("bidPx", jReal (#bidPx q)),
          ("askPx", jReal (#askPx q))
        ]) UcData.uc5Quotes)),
        ("trades", Json.Array (List.map (fn t => Json.Object [
          ("tradeId", Json.int (#tradeId t)),
          ("symbol", Json.String (#symbol t)),
          ("tsMs", Json.int (#tsMs t)),
          ("tradePx", jReal (#tradePx t)),
          ("qty", Json.int (#qty t))
        ]) UcData.uc5Trades)),
        ("intradayBars", Json.Array (List.map (fn b => Json.Object [
          ("symbol", Json.String (#symbol b)),
          ("date", jDate (#date b)),
          ("seq", Json.int (#seq b)),
          ("price", jReal (#price b)),
          ("volume", jReal (#volume b))
        ]) UcData.uc5IntradayBars))
      ]

      val uc6Json = Json.Object [
        ("graphEdges", Json.Array (List.map (fn e => Json.Object [
          ("src", Json.int (#src e)),
          ("dst", Json.int (#dst e))
        ]) UcData.uc6GraphEdges)),
        ("bomEdges", Json.Array (List.map (fn e => Json.Object [
          ("parent", Json.int (#parent e)),
          ("child", Json.int (#child e)),
          ("qty", Json.int (#qty e))
        ]) UcData.uc6BomEdges))
      ]

      val uc12aJson = Json.Object [
        ("dataset20k", Json.Array (List.map (fn r => Json.Object [
          ("id", Json.int (#id r)),
          ("bucket", Json.int (#bucket r)),
          ("code", Json.String (#code r)),
          ("valReal", jReal (#valReal r))
        ]) (UcData.uc12aDataset 20000)))
      ]

      val root = sanitizeJson (Json.Object [
        ("uc1", uc1Json),
        ("uc2", uc2Json),
        ("uc4", uc4Json),
        ("uc5", uc5Json),
        ("uc6", uc6Json),
        ("uc12a", uc12aJson)
      ])

      val outJsonPath = "experiments/relation/verify/out/oracle_inputs.json"
      val db12bPath = "/tmp/rune_verify_uc12b.sqlite"
      val () = writeTextFile (outJsonPath, Json.encode root ^ "\n")
      val _ = UcData.buildUc12bDb db12bPath

      (* Quick sanity check against Rune's own lib/sqlite on uc12b_pushdown *)
      val top12b = Sqlite.withDb db12bPath (fn db =>
        Sqlite.query (db,
          "SELECT d.region, COUNT(*) AS n_facts, SUM(f.amount * d.weight) AS total_amt \
          \FROM facts f JOIN dims d ON f.dim_id = d.dim_id \
          \WHERE d.dim_cat = 'Hardware' AND f.amount > 50.0 \
          \GROUP BY d.region \
          \ORDER BY total_amt DESC, d.region ASC \
          \LIMIT 10", []))
    in
      print ("DiffExport wrote " ^ outJsonPath ^ " and " ^ db12bPath
             ^ " (lib/sqlite uc12b top rows=" ^ Int.toString (List.length top12b) ^ ")\n")
    end
end

val () = DiffExport.exportAll ()
