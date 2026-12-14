(* UC11 interactive REPL session: V2 Extensible Typed-Column Witnesses *)
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (r : V2.t) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V2.toTableFmtInput r));
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (oRel : V2.ordered) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V2.toTableFmtInputOrdered oRel));
val raw = V2.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv;
val summary = V2.describe raw;
val cAmount = V2.Col.real "amount";
val cRegion = V2.Col.string "region";
val cCount = V2.Col.int "n";
val cTotal = V2.Col.real "total";
val clean = V2.select (V2.Expr.andb (V2.Expr.isNotNull (V2.Expr.col cAmount),
  V2.Expr.gt (V2.Expr.col cAmount, V2.Expr.litReal 0.0))) raw;
val byReg = V2.groupBy [V2.Col.any cRegion]
  [V2.Agg.count cCount, V2.Agg.sum (cTotal, cAmount)] clean;
val ranked = V2.orderBy [V2.Order.desc (V2.Col.any cTotal)] byReg;
