(* UC11 interactive REPL session: V6 --experimental-relations *)
val csvTbl = Csv.parseString Csv.defaultConfig UcData.uc4DirtyCsv;
val schema = Csv.inferSchema Csv.defaultConfig csvTbl;
val raw = relation [
  {id = 1,  region = "East",  product = "Laptop", amount = SOME 1200.5, note = "Standard order"},
  {id = 2,  region = "North", product = "Phone",  amount = NONE,        note = "Missing \"amount\" token"},
  {id = 3,  region = "East",  product = "Laptop", amount = SOME 1200.5, note = "Standard order"},
  {id = 4,  region = "South", product = "Tablet", amount = NONE,        note = "Pending"},
  {id = 5,  region = "West",  product = "Laptop", amount = NONE,        note = "Corrupt float"},
  {id = 6,  region = "East",  product = "Phone",  amount = SOME 650.0,  note = ""},
  {id = 7,  region = "North", product = "Phone",  amount = SOME 720.0,  note = "Rush\nship"},
  {id = 8,  region = "South", product = "Tablet", amount = SOME 410.0,  note = "Ok"},
  {id = 9,  region = "West",  product = "Laptop", amount = SOME 1350.0, note = "VIP"},
  {id = 10, region = "North", product = "Tablet", amount = NONE,        note = "Blank amount"},
  {id = 11, region = "East",  product = "Tablet", amount = SOME 430.0,  note = "Ok"},
  {id = 12, region = "South", product = "Phone",  amount = SOME 680.0,  note = "Ok"},
  {id = 13, region = "West",  product = "Phone",  amount = NONE,        note = "Drop if null"},
  {id = 14, region = "East",  product = "Laptop", amount = SOME 1250.0, note = "Second batch"}
] key (id);
val validRows = select raw (Option.isSome amount);
val clean = extend validRows {amt = Option.valOf amount};
val descStats = groupby clean by () {
  n = count,
  meanAmt = avg amt,
  minAmt = min amt,
  maxAmt = max amt
};
val byReg = groupby clean by (region) { n = count, total = sum amt };
val ranked = RelRt.orderBy [fn (a, b) => Real.compare (#total b, #total a)] byReg;
val rankedRows = RelRt.orderedToList ranked;
val _ = print (TableFmt.formatString TableFmt.defaultConfig {
  title = SOME "V6 Ranked by Region",
  columns = [{name = "region", ty = "string", align = TableFmt.AlignLeft},
             {name = "n", ty = "int", align = TableFmt.AlignRight},
             {name = "total", ty = "real", align = TableFmt.AlignRight}],
  fds = [],
  keySummary = SOME "ordered by total DESC",
  nrows = SOME (List.length rankedRows),
  rows = List.map (fn r => [SOME (#region r), SOME (Int.toString (#n r)), SOME (Real.toString (#total r))]) rankedRows
});
