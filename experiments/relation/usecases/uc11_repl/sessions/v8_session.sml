(* UC11 interactive REPL session: V8 Pure SML '97 Hybrid *)
val _ = Compiler.addPrettyPrinter (fn w => fn _ => fn (r : V8.t) => V8.toReplDoc w r);
val _ = Compiler.addPrettyPrinter (fn w => fn _ => fn (oRel : V8.ordered) => V8.orderedToReplDoc w oRel);
val cId = V8.Col.int "id";
val cRegion = V8.Col.string "region";
val cProduct = V8.Col.string "product";
val cAmount = V8.Col.real "amount";
val cNote = V8.Col.string "note";
val cCount = V8.Col.int "n";
val cTotal = V8.Col.real "total";
val raw = V8.fromCsvString {
  schema = [V8.Col.any cId, V8.Col.any cRegion, V8.Col.any cProduct, V8.Col.any cAmount, V8.Col.any cNote],
  hasHeader = true, delim = #","
} UcData.uc4DirtyCsv;
val summary = V8.describe raw;
val clean = V8.select (V8.Expr.andb (V8.Expr.isNotNull (V8.Expr.col cAmount),
  V8.Expr.gt (V8.Expr.col cAmount, V8.Expr.litReal 0.0))) raw;
val byReg = V8.groupBy [V8.Col.any cRegion]
  [V8.Agg.count cCount, V8.Agg.sum (cTotal, cAmount)] clean;
val ranked = V8.orderBy [V8.Order.desc cTotal] byReg;
