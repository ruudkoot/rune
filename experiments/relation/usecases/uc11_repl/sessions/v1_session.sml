(* UC11 interactive REPL session: V1 Parametric Record Relations *)
val _ = V1Rel.installPrinters ();
type raw_row = {id : int, region : string, product : string, amount : real option, note : string};
type clean_row = {id : int, region : string, product : string, amount : real, note : string};
type agg_row = {region : string, n : int, total : real};
datatype raw_view = RawView of raw_row V1Rel.rel;
datatype agg_view = AggView of agg_row V1Window.ordered;
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (RawView r) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V1Rel.toTableFmtInput r));
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (AggView orel) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V1Window.toTableFmtInput orel));
fun parseOptReal "" = NONE | parseOptReal "NA" = NONE | parseOptReal "NULL" = NONE
  | parseOptReal "NaN" = NONE | parseOptReal s = Real.fromString s;
val rawSpec : raw_row V1Rel.spec = V1Rel.spec {
  name = SOME "uc4_dirty", policy = V1Rel.EagerHash,
  keys = [V1Rel.anyKey (V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int})],
  rowEqual = NONE,
  columns = [V1Rel.Col.int ("id", #id), V1Rel.Col.string ("region", #region),
             V1Rel.Col.string ("product", #product), V1Rel.Col.realOpt ("amount", #amount),
             V1Rel.Col.string ("note", #note)],
  fds = [(["id"], ["region", "product", "amount", "note"])]
};
val raw = V1Rel.fromCsv {
  config = Csv.defaultConfig, spec = rawSpec,
  parseRow = fn (_, [i, r, p, a, n]) =>
    {id = valOf (Int.fromString i), region = r, product = p, amount = parseOptReal a, note = n}
    | _ => raise Fail "bad row"
} UcData.uc4DirtyCsv;
val rawView = RawView raw;
val summary = V1Rel.describe raw;
val _ = print (V1Rel.format TableFmt.defaultConfig summary);
val cleanSpec : clean_row V1Rel.spec = V1Rel.spec {
  name = SOME "uc4_clean", policy = V1Rel.EagerHash,
  keys = [V1Rel.anyKey (V1Rel.uniqueKey {name = "id", get = #id, ordHash = OrdHash.int})],
  rowEqual = NONE,
  columns = [V1Rel.Col.int ("id", #id), V1Rel.Col.string ("region", #region),
             V1Rel.Col.string ("product", #product), V1Rel.Col.real ("amount", #amount),
             V1Rel.Col.string ("note", #note)],
  fds = []
};
val clean = V1Rel.project {
  spec = cleanSpec,
  map = fn r => {id = #id r, region = #region r, product = #product r,
                 amount = valOf (#amount r), note = #note r}
} (V1Rel.select (fn r => case #amount r of SOME x => Real.isFinite x andalso x > 0.0 | NONE => false) raw);
val aggSpec : agg_row V1Rel.spec = V1Rel.spec {
  name = SOME "by_region", policy = V1Rel.EagerHash,
  keys = [V1Rel.anyKey (V1Rel.uniqueKey {name = "region", get = #region, ordHash = OrdHash.string})],
  rowEqual = NONE,
  columns = [V1Rel.Col.string ("region", #region), V1Rel.Col.int ("n", #n), V1Rel.Col.real ("total", #total)],
  fds = []
};
val byReg = V1Rel.groupBy {
  get = #region, ordHash = OrdHash.string, spec = aggSpec,
  build = fn (reg, rs) => {region = reg, n = List.length rs,
    total = List.foldl (fn (r, acc) => acc + #amount r) 0.0 rs}
} clean;
val ranked = V1Window.orderBy (fn (a, b) => Real.compare (#total b, #total a)) byReg;
val rankedView = AggView ranked;
