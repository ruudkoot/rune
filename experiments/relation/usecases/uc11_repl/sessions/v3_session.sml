(* UC11 interactive REPL session: V3 Closed-Universe Columnar DataFrame *)
val raw = V3.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv;
datatype df_view = Df of V3.df;
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (Df d) =>
  V3.toReplPretty TableFmt.defaultConfig NONE d);
val preview = Df raw;
val summary = Df (V3.describe raw);
val plan = V3.sort [("total", V3.Desc)]
  (V3.groupBy ["region"] [V3.A.count "n", V3.A.sum ("total", V3.E.col "amount")]
    (V3.filter (V3.E.andE (V3.E.isNotNull (V3.E.col "amount"),
                            V3.E.gt (V3.E.col "amount", V3.E.real 0.0)))
      (V3.lazy raw)));
val _ = print (Pretty.render 80 (V3.explain (V3.optimize plan)) ^ "\n");
val ranked = Df (V3.collect plan);
