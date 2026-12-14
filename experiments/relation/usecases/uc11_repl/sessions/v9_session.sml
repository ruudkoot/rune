(* UC11 interactive REPL session: V9 --experimental-records Hybrid *)
(* Note: loaded with V9's own libraries (without plot/font/opentype, since
   lib/opentype/opentype.sml:4:11 currently hits COpGetSet ICE under --experimental-records). *)
type raw_row = {id : int, region : string, product : string, amount : real option, note : string};
type agg_row = {region : string, n : int, total : real};
datatype raw_view = RawView of raw_row V9Rel.rel;
datatype agg_view = AggView of agg_row V9Rel.rel;
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (RawView r) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V9Rel.toTableFmtInput r));
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (AggView r) =>
  RelReplPrinter.formatTable TableFmt.defaultConfig (V9Rel.toTableFmtInput r));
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
val rawSpec : raw_row V9Rel.spec = V9Rel.makeSpec {
  name = SOME "uc4_dirty", policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey (V9Rel.key "id" ["id"] #id _ordHash)],
  rowEqual = NONE,
  columns = [V9Rel.Col.int ("id", #id), V9Rel.Col.string ("region", #region),
             V9Rel.Col.string ("product", #product), V9Rel.Col.realOpt ("amount", #amount),
             V9Rel.Col.string ("note", #note)],
  fds = [(["id"], ["region", "product", "amount", "note"])]
};
val raw = V9Rel.fromCsv {
  config = Csv.defaultConfig, spec = rawSpec,
  parseRow = fn (_, [i, r, p, a, n]) =>
    {id = valOf (Int.fromString i), region = r, product = p, amount = parseOptReal a, note = n}
    | _ => raise Fail "bad row"
} uc4DirtyCsv;
val rawView = RawView raw;
val desc = V9Rel.describe raw;
val clean = V9Rel.select (fn r => case #amount r of SOME x => Real.isFinite x andalso x > 0.0 | NONE => false) raw;
val aggSpec : agg_row V9Rel.spec = V9Rel.makeSpec {
  name = SOME "by_region", policy = V9Rel.EagerHash,
  keys = [V9Rel.anyKey (V9Rel.key "region" ["region"] #region _ordHash)],
  rowEqual = NONE,
  columns = [V9Rel.Col.string ("region", #region), V9Rel.Col.int ("n", #n), V9Rel.Col.real ("total", #total)],
  fds = []
};
val byReg = V9Rel.groupBy {
  by = #region, byAttrs = ["region"], aggAttrs = ["n", "total"], dict = _ordHash,
  spec = aggSpec,
  build = fn (reg, rs) => {region = reg, n = List.length rs,
    total = List.foldl (fn (r, acc) => acc + Option.getOpt (#amount r, 0.0)) 0.0 rs}
} clean;
val aggView = AggView byReg;
val ranked = V9Rel.orderByDesc #total _ordHash byReg;
val rankedRows = V9Rel.orderedToList ranked;
