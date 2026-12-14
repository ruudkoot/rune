(* UC11 interactive REPL session: V4 Functorized Schema + K-Relations *)
type raw_row = {id : int, region : string, product : string, amount : real option, note : string};
val rawOrd : raw_row OrdHash.t = OrdHash.contramap
  (fn r => (#id r, (#region r, (#product r, (#amount r, #note r)))),
   fn r => Int.toString (#id r))
  (OrdHash.pair (OrdHash.int, OrdHash.pair (OrdHash.string,
    OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.option OrdHash.realTotal, OrdHash.string)))));
structure RawSchema : SCHEMA =
struct
  type row = raw_row
  type key_spec = raw_row SchemaKey.key_spec
  val tableName = "uc4_dirty"
  val rowOrd = rawOrd
  val columns = [("id", "int"), ("region", "string"), ("product", "string"), ("amount", "real"), ("note", "string")]
  val keys = [SchemaKey.make {name = "id", get = #id, ord = OrdHash.int}]
  fun toCells r = [ParityHarness.CInt (IntInf.fromInt (#id r)), ParityHarness.CStr (#region r),
    ParityHarness.CStr (#product r),
    case #amount r of SOME x => ParityHarness.CReal x | NONE => ParityHarness.CNull,
    ParityHarness.CStr (#note r)]
  fun fromCells [ParityHarness.CInt i, ParityHarness.CStr reg, ParityHarness.CStr p, amtCell, noteCell] =
        let val amt = case amtCell of ParityHarness.CReal x => SOME x | _ => NONE
            val nt = case noteCell of ParityHarness.CStr s => s | _ => ""
        in SOME {id = IntInf.toInt i, region = reg, product = p, amount = amt, note = nt} end
    | fromCells _ = NONE
end;
structure RawTbl = SchemaTableFn (structure Schema = RawSchema);
val _ = Compiler.addPrettyPrinter (fn _ => fn _ => fn (t : RawTbl.t) => RawTbl.replPretty t);
val raw = RawTbl.fromCsvString Csv.defaultConfig UcData.uc4DirtyCsv;
val _ = print (TableFmt.formatString TableFmt.defaultConfig
  (ParityHarness.toTableFmtInput (RawTbl.describeCanonical "uc4" raw)));
val clean = RawTbl.select (fn r => case #amount r of SOME x => Real.isFinite x andalso x > 0.0 | NONE => false) raw;
type reg_row = {region : string, n : int, total : real};
val regOrd : reg_row OrdHash.t = OrdHash.contramap
  (fn r => (#region r, (#n r, #total r)), #region)
  (OrdHash.pair (OrdHash.string, OrdHash.pair (OrdHash.int, OrdHash.realTotal)));
val byReg = RawTbl.groupBy {
  key = #region, keyOrd = OrdHash.string, outOrd = regOrd,
  agg = fn (reg, rs) => {region = reg, n = List.length rs,
    total = List.foldl (fn ((r, _), acc) => acc + Option.getOpt (#amount r, 0.0)) 0.0 rs}
} clean;
val ranked = V4Window.orderBy (fn (a, b) => Real.compare (#total b, #total a)) (BoolRel.support byReg);
val rankedTbl = V4Window.toCanonical {
  workload = "uc11", ordered = true,
  columns = [("region", "string"), ("n", "int"), ("total", "real")],
  toCells = fn r => [ParityHarness.CStr (#region r), ParityHarness.CInt (IntInf.fromInt (#n r)),
    ParityHarness.CReal (#total r)]
} ranked;
val _ = print (TableFmt.formatString TableFmt.defaultConfig (ParityHarness.toTableFmtInput rankedTbl));
