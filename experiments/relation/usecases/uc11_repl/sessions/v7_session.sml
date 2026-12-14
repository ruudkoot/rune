(* UC11 interactive REPL session: V7 --experimental-records + V7Rel *)
(* Note: loaded with V7's own libraries (without plot/font/opentype, since
   lib/opentype/opentype.sml:4:11 currently hits COpGetSet ICE under --experimental-records). *)
type raw_row = {id : int, region : string, product : string, amount : real option, note : string};
type agg_row = {region : string, n : int, total : real};
datatype raw_view = RawView of raw_row V7Rel.rel;
datatype agg_view = AggView of agg_row V7Rel.rel;
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (RawView r) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V7Rel.toTableFmtInput r));
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (AggView r) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V7Rel.toTableFmtInput r));
fun parseOptReal "" = NONE | parseOptReal "NA" = NONE | parseOptReal "NULL" = NONE
  | parseOptReal "NaN" = NONE | parseOptReal s = Real.fromString s;
val uc4DirtyCsv = String.concatWith "\r\n" [
  "id,region,product,amount,note",
  "1,East,Laptop,1200.50,\"Standard order\"",
  "2,North,Phone,NA,\"Missing \"\"amount\"\" token\"",
  "3,\"East\",Laptop,1200.50,\"Standard order\"",
  "4,South,Tablet,NULL,\"Pending\"",
  "5,West,Laptop,NaN,\"Corrupt float\"",
  "6,East,Phone,650.00,",
  "7,North,Phone,720.00,\"Rush\nship\"",
  "8,South,Tablet,410.00,\"Ok\"",
  "9,West,Laptop,1350.00,\"VIP\"",
  "10,North,Tablet,,\"Blank amount\"",
  "11,East,Tablet,430.00,\"Ok\"",
  "12,South,Phone,680.00,\"Ok\"",
  "13,West,Phone,NULL,\"Drop if null\"",
  "14,East,Laptop,1250.00,\"Second batch\""
];
val rawSpec : raw_row V7Rel.spec = V7Rel.makeSpec {
  name = SOME "uc4_dirty", policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey (V7Rel.key "id" ["id"] #id _ordHash)],
  rowEqual = NONE,
  columns = [V7Rel.Col.int ("id", #id), V7Rel.Col.string ("region", #region),
             V7Rel.Col.string ("product", #product), V7Rel.Col.realOpt ("amount", #amount),
             V7Rel.Col.string ("note", #note)],
  fds = [(["id"], ["region", "product", "amount", "note"])]
};
val raw = V7Rel.fromCsv {
  config = Csv.defaultConfig, spec = rawSpec,
  parseRow = fn (_, [i, r, p, a, n]) =>
    {id = valOf (Int.fromString i), region = r, product = p, amount = parseOptReal a, note = n}
    | _ => raise Fail "bad row"
} uc4DirtyCsv;
val rawView = RawView raw;
val desc = V7Rel.describe raw;
val clean = V7Rel.select (fn r => case #amount r of SOME x => Real.isFinite x andalso x > 0.0 | NONE => false) raw;
val aggSpec : agg_row V7Rel.spec = V7Rel.makeSpec {
  name = SOME "by_region", policy = V7Rel.EagerHash,
  keys = [V7Rel.anyKey (V7Rel.key "region" ["region"] #region _ordHash)],
  rowEqual = NONE,
  columns = [V7Rel.Col.string ("region", #region), V7Rel.Col.int ("n", #n), V7Rel.Col.real ("total", #total)],
  fds = []
};
val byReg = V7Rel.groupBy {
  by = #region, byAttrs = ["region"], aggAttrs = ["n", "total"], dict = _ordHash,
  spec = aggSpec,
  build = fn (reg, rs) => {region = reg, n = List.length rs,
    total = List.foldl (fn (r, acc) => acc + Option.getOpt (#amount r, 0.0)) 0.0 rs}
} clean;
val aggView = AggView byReg;
val ranked = V7Rel.orderByDesc #total _ordHash byReg;
val rankedRows = V7Rel.orderedToList ranked;
