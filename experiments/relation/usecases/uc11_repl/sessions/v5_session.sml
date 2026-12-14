(* UC11 interactive REPL session: V5 WCOJ / Leapfrog Triejoin *)
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (V5.ReplRel rel) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig {
    title = SOME "V5.rel",
    columns = List.map (fn (n, t) => {name = n, ty = t, align = TableFmt.alignForType t}) (V5.columns rel),
    fds = [],
    keySummary = SOME (String.concatWith ", " (List.map (fn ks => "(" ^ String.concatWith "," ks ^ ")") (V5.keys rel))),
    nrows = SOME (V5.size rel),
    rows = List.map (List.map (fn c => case c of V5.CNull => NONE | _ => SOME (V5.showCell c))) (V5.toRows rel)
  });
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (V5.ReplOrdered orel) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig {
    title = SOME "V5.ordered",
    columns = List.map (fn (n, t) => {name = n, ty = t, align = TableFmt.alignForType t}) (V5.orderedColumns orel),
    fds = [],
    keySummary = NONE,
    nrows = SOME (V5.orderedSize orel),
    rows = List.map (List.map (fn c => case c of V5.CNull => NONE | _ => SOME (V5.showCell c))) (V5.orderedToList orel)
  });
val raw = V5.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv;
val rawView = V5.ReplRel raw;
val descView = V5.ReplRel (V5.describe raw);
val clean = V5.select (fn [_, _, _, V5.CReal x, _] => Real.isFinite x andalso x > 0.0 | _ => false) raw;
val byReg = V5.groupByAggs ["region"] [("n", V5.AggCount), ("total", V5.AggSum "amount")] clean;
val ranked = V5.orderByCols [("total", false)] byReg;
val rankedView = V5.ReplOrdered ranked;
