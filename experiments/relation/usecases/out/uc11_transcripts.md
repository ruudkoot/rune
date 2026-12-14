# UC11: Scripted `rune-repl` Exploration Sessions & Interactive Transcripts (`V1`-`V9`)

All 9 sessions were executed live via `bin/rune-repl -q --basic --no-init --color=never`
over `UcData.uc4DirtyCsv` (`14` rows with `NA`/`NULL`/`NaN`/quoted newlines), exercising
`Compiler.addPrettyPrinter` / `ReplShow` / `TableFmt` table display, `describe` summary statistics,
and ad-hoc `select` -> `groupBy` -> `orderBy` exploration.

## Interactive Ceremony & Keystroke Comparison

| Variant | Status | Total Lines | Decls | Total Keystrokes | Setup Keystrokes | Query Keystrokes | Elapsed (ms) | Auto-Table / ReplShow Behavior |
|---|---|---:|---:|---:|---:|---:|---:|---|
| V1 Parametric Records | PASS | 58 | 20 | 2957 | 2032 | 963 | 34942.3 | Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a rel), or explicit V1Rel.format |
| V2 Typed-Column Witnesses | PASS | 15 | 11 | 832 | 303 | 533 | 7274.7 | Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V2.t / V2.ordered |
| V3 Columnar Ordered-Bag | PASS | 13 | 8 | 602 | 142 | 465 | 9169.1 | Default ReplShow prints raw record {cols, nrows}; 1-line datatype wrapper + Compiler.addPrettyPrinter enables TableFmt auto-display |
| V4 Functor Schema + K-Rel | PASS | 47 | 14 | 2719 | 1718 | 1034 | 10027.4 | Full Unicode TableFmt auto-display on SchemaTableFn.t via top-level Compiler.addPrettyPrinter |
| V5 WCOJ / Leapfrog Triejoin | PASS | 25 | 9 | 1386 | 973 | 429 | 9468.5 | Full Unicode TableFmt auto-display via top-level Compiler.addPrettyPrinter on V5.repl_rel / V5.repl_ordered |
| V6 --experimental-relations | PASS | 39 | 10 | 2241 | 0 | 2270 | 35656.3 | Native ReplShow TRelation printing (record list + inferred fd (...) type), plus TableFmt.formatString |
| V7 --experimental-records | PASS | 63 | 18 | 2977 | 2043 | 810 | 13659.9 | Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V7Rel.rel) |
| V8 Pure SML '97 Hybrid | PASS | 19 | 14 | 927 | 191 | 741 | 15832.2 | Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V8.t / V8.ordered |
| V9 --experimental-records Hybrid | PASS | 63 | 18 | 2977 | 2043 | 810 | 6640.4 | Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V9Rel.rel) |

## V1 Parametric Records

- **Flags:** `(none)`
- **Schema Ceremony:** High (explicit row types, specs, Col.* descriptors, parseRow)
- **REPL Display:** Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a rel), or explicit V1Rel.format
- **Metrics:** `58` lines, `20` declarations, `2957` compact keystrokes (`2032` setup + `963` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure UcContract
structure UcData
- = - type raw_row
- type clean_row
- type agg_row
- datatype raw_view = RawView of {amount : real option, id : int, note : string, product : string, region : string} V1Rel.rel
- datatype agg_view = AggView of {n : int, region : string, total : real} V1Window.ordered
- = - = - = val parseOptReal = fn : string -> real option
- = = = = = = = = val rawSpec = {columns =
                 [{name = "id",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "product",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "amount",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"},
                  {name = "note",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"}],
               fds = [(["id"], ["region", "product", "amount", "note"])],
               keys =
                 [{compareExn = fn,
                   extract = fn,
                   hashExn = fn,
                   id = 2,
                   name = "id",
                   showExn = fn,
                   unique = true,
                   validateExn = fn}],
               name = SOME "uc4_dirty",
               policy = EagerHash,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {amount : real option, id : int, note : string, product : string, region : string} -> ParityHarness.cell, toReal : ({amount : real option, id : int, note : string, product : string, region : string} -> real option) option, toSql : {amount : real option, id : int, note : string, product : string, region : string} -> SqliteValue.value, toText : {amount : real option, id : int, note : string, product : string, region : string} -> string option, ty : string} list, fds : (string list * string list) list, keys : {compareExn : exn * exn -> order, extract : {amount : real option, id : int, note : string, product : string, region : string} -> exn, hashExn : exn -> word, id : int, name : string, showExn : exn -> string, unique : bool, validateExn : exn -> unit} list, name : string option, policy : V1Index.index_policy, rowEqual : ({amount : real option, id : int, note : string, product : string, region : string} * {amount : real option, id : int, note : string, product : string, region : string} -> bool) option}
- = = = = = val raw = ?
  : {amount : real option, id : int, note : string, product : string, region : string} V1Rel.rel
- val rawView = uc4_dirty (14 rows x 5 cols)
              keys: {id}
              fds: {id} -> {region, product, amount, note}
              ┌─────┬────────┬─────────┬────────┬────────────────────────┐
              │  id │ region │ product │ amount │ note                   │
              │ int │ string │ string  │   real │ string                 │
              ├─────┼────────┼─────────┼────────┼────────────────────────┤
              │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
              │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   4 │ South  │ Tablet  │   NULL │ Pending                │
              │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
              │   6 │ East   │ Phone   │    650 │                        │
              │   7 │ North  │ Phone   │    720 │ Rush\nship             │
              │   8 │ South  │ Tablet  │    410 │ Ok                     │
              │   9 │ West   │ Laptop  │   1350 │ VIP                    │
              │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
              │  11 │ East   │ Tablet  │    430 │ Ok                     │
              │  12 │ South  │ Phone   │    680 │ Ok                     │
              │  13 │ West   │ Phone   │   NULL │ Drop if null           │
              │  14 │ East   │ Laptop  │   1250 │ Second batch           │
              └─────┴────────┴─────────┴────────┴────────────────────────┘
  : raw_view
- val summary = ?
  : {column : string, count : int, max : real option, mean : real option, median : real option, min : real option, nullCount : int, q25 : real option, q75 : real option, std : real option} V1Rel.rel
- describe (2 rows x 10 cols)
keys: {column}
fds: {column} -> {count, nullCount, mean, std, min, q25, median, q75, max}
┌────────┬───────┬───────────┬───────────────┬───────────────┬──────┬──────┬────────┬────────┬──────┐
│ column │ count │ nullCount │          mean │           std │  min │  q25 │ median │    q75 │  max │
│ string │   int │       int │          real │          real │ real │ real │   real │   real │ real │
├────────┼───────┼───────────┼───────────────┼───────────────┼──────┼──────┼────────┼────────┼──────┤
│ amount │     9 │         5 │ 876.777777778 │ 371.659631847 │  410 │  650 │    720 │ 1200.5 │ 1350 │
│ id     │    14 │         0 │           7.5 │ 4.18330013267 │    1 │ 4.25 │    7.5 │  10.75 │   14 │
└────────┴───────┴───────────┴───────────────┴───────────────┴──────┴──────┴────────┴────────┴──────┘- = = = = = = = = val cleanSpec = {columns =
                   [{name = "id",
                     toCell = fn,
                     toReal = SOME fn,
                     toSql = fn,
                     toText = fn,
                     ty = "int"},
                    {name = "region",
                     toCell = fn,
                     toReal = NONE,
                     toSql = fn,
                     toText = fn,
                     ty = "string"},
                    {name = "product",
                     toCell = fn,
                     toReal = NONE,
                     toSql = fn,
                     toText = fn,
                     ty = "string"},
                    {name = "amount",
                     toCell = fn,
                     toReal = SOME fn,
                     toSql = fn,
                     toText = fn,
                     ty = "real"},
                    {name = "note",
                     toCell = fn,
                     toReal = NONE,
                     toSql = fn,
                     toText = fn,
                     ty = "string"}],
                 fds = [],
                 keys =
                   [{compareExn = fn,
                     extract = fn,
                     hashExn = fn,
                     id = 3,
                     name = "id",
                     showExn = fn,
                     unique = true,
                     validateExn = fn}],
                 name = SOME "uc4_clean",
                 policy = EagerHash,
                 rowEqual = NONE}
  : {columns : {name : string, toCell : {amount : real, id : int, note : string, product : string, region : string} -> ParityHarness.cell, toReal : ({amount : real, id : int, note : string, product : string, region : string} -> real option) option, toSql : {amount : real, id : int, note : string, product : string, region : string} -> SqliteValue.value, toText : {amount : real, id : int, note : string, product : string, region : string} -> string option, ty : string} list, fds : (string list * string list) list, keys : {compareExn : exn * exn -> order, extract : {amount : real, id : int, note : string, product : string, region : string} -> exn, hashExn : exn -> word, id : int, name : string, showExn : exn -> string, unique : bool, validateExn : exn -> unit} list, name : string option, policy : V1Index.index_policy, rowEqual : ({amount : real, id : int, note : string, product : string, region : string} * {amount : real, id : int, note : string, product : string, region : string} -> bool) option}
- = = = = val clean = ?
  : {amount : real, id : int, note : string, product : string, region : string} V1Rel.rel
- = = = = = = val aggSpec = {columns =
                 [{name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "n",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "total",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"}],
               fds = [],
               keys =
                 [{compareExn = fn,
                   extract = fn,
                   hashExn = fn,
                   id = 4,
                   name = "region",
                   showExn = fn,
                   unique = true,
                   validateExn = fn}],
               name = SOME "by_region",
               policy = EagerHash,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {n : int, region : string, total : real} -> ParityHarness.cell, toReal : ({n : int, region : string, total : real} -> real option) option, toSql : {n : int, region : string, total : real} -> SqliteValue.value, toText : {n : int, region : string, total : real} -> string option, ty : string} list, fds : (string list * string list) list, keys : {compareExn : exn * exn -> order, extract : {n : int, region : string, total : real} -> exn, hashExn : exn -> word, id : int, name : string, showExn : exn -> string, unique : bool, validateExn : exn -> unit} list, name : string option, policy : V1Index.index_policy, rowEqual : ({n : int, region : string, total : real} * {n : int, region : string, total : real} -> bool) option}
- = = = = val byReg = ? : {n : int, region : string, total : real} V1Rel.rel
- val ranked = Ordered
               {columns =
                  [{name = "region",
                    toCell = fn,
                    toReal = NONE,
                    toSql = fn,
                    toText = fn,
                    ty = "string"},
                   {name = "n",
                    toCell = fn,
                    toReal = SOME fn,
                    toSql = fn,
                    toText = fn,
                    ty = "int"},
                   {name = "total",
                    toCell = fn,
                    toReal = SOME fn,
                    toSql = fn,
                    toText = fn,
                    ty = "real"}],
                fds = [],
                name = SOME "by_region",
                rows =
                  #[{n = 5, region = "East", total = 4731.0},
                    {n = 1, region = "West", total = 1350.0},
                    {n = 2, region = "South", total = 1090.0},
                    {n = 1, region = "North", total = 720.0}]}
  : {n : int, region : string, total : real} V1Window.ordered
- val rankedView = by_region (4 rows x 3 cols)
                 ┌────────┬─────┬───────┐
                 │ region │   n │ total │
                 │ string │ int │  real │
                 ├────────┼─────┼───────┤
                 │ East   │   5 │  4731 │
                 │ West   │   1 │  1350 │
                 │ South  │   2 │  1090 │
                 │ North  │   1 │   720 │
                 └────────┴─────┴───────┘ : agg_view
-
```

## V2 Typed-Column Witnesses

- **Flags:** `(none)`
- **Schema Ceremony:** Low (schema inferred from CSV; typed Col.* handles for queries)
- **REPL Display:** Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V2.t / V2.ordered
- **Metrics:** `15` lines, `11` declarations, `832` compact keystrokes (`303` setup + `533` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure UcContract
structure UcData
- = = - = - val raw = V2.t (14 rows x 5 cols)
          ┌─────┬────────┬─────────┬────────┬────────────────────────┐
          │  id │ region │ product │ amount │ note                   │
          │ int │ string │ string  │   real │ string                 │
          ├─────┼────────┼─────────┼────────┼────────────────────────┤
          │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
          │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   4 │ South  │ Tablet  │   NULL │ Pending                │
          │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
          │   6 │ East   │ Phone   │    650 │ NULL                   │
          │   7 │ North  │ Phone   │    720 │ Rush\nship             │
          │   8 │ South  │ Tablet  │    410 │ Ok                     │
          │   9 │ West   │ Laptop  │   1350 │ VIP                    │
          │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
          │  11 │ East   │ Tablet  │    430 │ Ok                     │
          │  12 │ South  │ Phone   │    680 │ Ok                     │
          │  13 │ West   │ Phone   │   NULL │ Drop if null           │
          │  14 │ East   │ Laptop  │   1250 │ Second batch           │
          └─────┴────────┴─────────┴────────┴────────────────────────┘ : V2.t
- val summary = V2.t (5 rows x 11 cols)
              keys: (column)
              fds: {column} -> {count, max, mean, median, min, nulls, q25, q75, std, type}
              ┌─────────┬────────┬───────┬───────┬───────────────┬───────────────┬──────────────┬──────┬────────┬────────┬────────┐
              │ column  │ type   │ count │ nulls │          mean │           std │ min          │  q25 │ median │    q75 │ max    │
              │ string  │ string │   int │   int │          real │          real │ string       │ real │   real │   real │ string │
              ├─────────┼────────┼───────┼───────┼───────────────┼───────────────┼──────────────┼──────┼────────┼────────┼────────┤
              │ id      │ int    │    14 │     0 │           7.5 │ 4.18330013267 │ 1            │ 4.25 │    7.5 │  10.75 │ 14     │
              │ region  │ string │    14 │     0 │          NULL │          NULL │ East         │ NULL │   NULL │   NULL │ West   │
              │ product │ string │    14 │     0 │          NULL │          NULL │ Laptop       │ NULL │   NULL │   NULL │ Tablet │
              │ amount  │ real   │     9 │     5 │ 876.777777778 │ 371.659631847 │ 410          │  650 │    720 │ 1200.5 │ 1350   │
              │ note    │ string │    13 │     1 │          NULL │          NULL │ Blank amount │ NULL │   NULL │   NULL │ VIP    │
              └─────────┴────────┴───────┴───────┴───────────────┴───────────────┴──────────────┴──────┴────────┴────────┴────────┘
  : V2.t
- val cAmount = ? : real V2.Col.col
- val cRegion = ? : string V2.Col.col
- val cCount = ? : int V2.Col.col
- val cTotal = ? : real V2.Col.col
- = val clean = V2.t (9 rows x 5 cols)
            ┌─────┬────────┬─────────┬────────┬────────────────┐
            │  id │ region │ product │ amount │ note           │
            │ int │ string │ string  │   real │ string         │
            ├─────┼────────┼─────────┼────────┼────────────────┤
            │   1 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   3 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   6 │ East   │ Phone   │    650 │ NULL           │
            │   7 │ North  │ Phone   │    720 │ Rush\nship     │
            │   8 │ South  │ Tablet  │    410 │ Ok             │
            │   9 │ West   │ Laptop  │   1350 │ VIP            │
            │  11 │ East   │ Tablet  │    430 │ Ok             │
            │  12 │ South  │ Phone   │    680 │ Ok             │
            │  14 │ East   │ Laptop  │   1250 │ Second batch   │
            └─────┴────────┴─────────┴────────┴────────────────┘ : V2.t
- = val byReg = V2.t (4 rows x 3 cols)
            keys: (region)
            fds: {region} -> {n, total}
            ┌────────┬─────┬───────┐
            │ region │   n │ total │
            │ string │ int │  real │
            ├────────┼─────┼───────┤
            │ East   │   5 │  4731 │
            │ North  │   1 │   720 │
            │ South  │   2 │  1090 │
            │ West   │   1 │  1350 │
            └────────┴─────┴───────┘ : V2.t
- val ranked = V2.ordered (4 rows x 3 cols)
             keys: (region)
             fds: {region} -> {n, total}
             ┌────────┬─────┬───────┐
             │ region │   n │ total │
             │ string │ int │  real │
             ├────────┼─────┼───────┤
             │ East   │   5 │  4731 │
             │ West   │   1 │  1350 │
             │ South  │   2 │  1090 │
             │ North  │   1 │   720 │
             └────────┴─────┴───────┘ : V2.ordered
-
```

## V3 Columnar Ordered-Bag

- **Flags:** `(none)`
- **Schema Ceremony:** Lowest (zero upfront schema/type defs; string column expressions)
- **REPL Display:** Default ReplShow prints raw record {cols, nrows}; 1-line datatype wrapper + Compiler.addPrettyPrinter enables TableFmt auto-display
- **Metrics:** `13` lines, `8` declarations, `602` compact keystrokes (`142` setup + `465` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure UcContract
structure UcData
- = val raw = {cols =
             [{data = IntVec #[1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14],
               name = "id",
               validity = NONE},
              {data =
                 StrVec
                   #["East", "North", "East", "South", "West", "East", "North",
                     "South", "West", "North", "East", "South", "West", "East"],
               name = "region",
               validity = NONE},
              {data =
                 StrVec
                   #["Laptop", "Phone", "Laptop", "Tablet", "Laptop", "Phone",
                     "Phone", "Tablet", "Laptop", "Tablet", "Tablet", "Phone",
                     "Phone", "Laptop"],
               name = "product",
               validity = NONE},
              {data = RealVec ?, name = "amount", validity = SOME �-},
              {data =
                 StrVec
                   #["Standard order", "Missing \"amount\" token",
                     "Standard order", "Pending", "Corrupt float", "",
                     "Rush\nship", "Ok", "VIP", "Blank amount", "Ok", "Ok",
                     "Drop if null", "Second batch"],
               name = "note",
               validity = SOME �?}],
           nrows = 14,
           rejectNaN = false}
  : {cols : {data : V3Col.col_data, name : string, validity : Word8Vector.vector option} list, nrows : int, rejectNaN : bool}
- datatype df_view = Df of {cols : {data : V3Col.col_data, name : string, validity : Word8Vector.vector option} list, nrows : int, rejectNaN : bool}
- = - val preview = (14 rows x 5 cols)
              ┌─────┬────────┬─────────┬────────┬────────────────────────┐
              │  id │ region │ product │ amount │ note                   │
              │ int │ string │ string  │   real │ string                 │
              ├─────┼────────┼─────────┼────────┼────────────────────────┤
              │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
              │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   4 │ South  │ Tablet  │   NULL │ Pending                │
              │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
              │   6 │ East   │ Phone   │    650 │ NULL                   │
              │   7 │ North  │ Phone   │    720 │ Rush\nship             │
              │   8 │ South  │ Tablet  │    410 │ Ok                     │
              │   9 │ West   │ Laptop  │   1350 │ VIP                    │
              │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
              │  11 │ East   │ Tablet  │    430 │ Ok                     │
              │  12 │ South  │ Phone   │    680 │ Ok                     │
              │  13 │ West   │ Phone   │   NULL │ Drop if null           │
              │  14 │ East   │ Laptop  │   1250 │ Second batch           │
              └─────┴────────┴─────────┴────────┴────────────────────────┘
  : df_view
- val summary = (5 rows x 10 cols)
              ┌─────────┬───────┬────────────┬───────────────┬───────────────┬──────┬──────┬────────┬────────┬──────┐
              │ column  │ count │ null_count │          mean │           std │  min │  q25 │ median │    q75 │  max │
              │ string  │   int │        int │          real │          real │ real │ real │   real │   real │ real │
              ├─────────┼───────┼────────────┼───────────────┼───────────────┼──────┼──────┼────────┼────────┼──────┤
              │ id      │    14 │          0 │           7.5 │ 4.18330013267 │    1 │ 4.25 │    7.5 │  10.75 │   14 │
              │ region  │    14 │          0 │          NULL │          NULL │ NULL │ NULL │   NULL │   NULL │ NULL │
              │ product │    14 │          0 │          NULL │          NULL │ NULL │ NULL │   NULL │   NULL │ NULL │
              │ amount  │     9 │          5 │ 876.777777778 │ 371.659631847 │  410 │  650 │    720 │ 1200.5 │ 1350 │
              │ note    │    13 │          1 │          NULL │          NULL │ NULL │ NULL │   NULL │   NULL │ NULL │
              └─────────┴───────┴────────────┴───────────────┴───────────────┴──────┴──────┴────────┴────────┴──────┘
  : df_view
- = = = = val plan = Sort([total DESC])
  +- GroupBy([region], [count(*) AS n, sum(amount) AS total])
    +- Filter((isNotNull(amount) AND (amount > 0.0)))
      +- Scan[mem] cols=* (14 rows)
  : V3Plan.plan
- === Logical Plan ===
Sort([total DESC])
  +- GroupBy([region], [count(*) AS n, sum(amount) AS total])
    +- Filter((isNotNull(amount) AND (amount > 0.0)))
      +- Scan[mem] cols=[region, amount] (14 rows)

=== Optimized Physical Plan ===
Sort([total DESC])
  +- GroupBy([region], [count(*) AS n, sum(amount) AS total])
    +- Filter((isNotNull(amount) AND (amount > 0.0)))
      +- Scan[mem] cols=[region, amount] (14 rows)
- val ranked = (4 rows x 3 cols)
             ┌────────┬─────┬───────┐
             │ region │   n │ total │
             │ string │ int │  real │
             ├────────┼─────┼───────┤
             │ East   │   5 │  4731 │
             │ West   │   1 │  1350 │
             │ South  │   2 │  1090 │
             │ North  │   1 │   720 │
             └────────┴─────┴───────┘ : df_view
-
```

## V4 Functor Schema + K-Rel

- **Flags:** `(none)`
- **Schema Ceremony:** Highest (full SCHEMA module + functor application + OrdHash per output type)
- **REPL Display:** Full Unicode TableFmt auto-display on SchemaTableFn.t via top-level Compiler.addPrettyPrinter
- **Metrics:** `47` lines, `14` declarations, `2719` compact keystrokes (`1718` setup + `1034` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure BoolSemiring
structure NatSemiring
structure TropicalSemiring
structure WhySemiring
structure ZSemiring
structure BoolRel
structure NatRel
structure SchemaKey
structure TropicalRel
structure V4Agg
structure V4PMap
structure V4Window
structure WhyRel
structure ZRel
structure UcContract
structure UcData
- = type raw_row
- = = = = val rawOrd = {compare = fn, hash = fn, show = fn}
  : {compare : {amount : real option, id : int, note : string, product : string, region : string} * {amount : real option, id : int, note : string, product : string, region : string} -> order, hash : {amount : real option, id : int, note : string, product : string, region : string} -> word, show : {amount : real option, id : int, note : string, product : string, region : string} -> string}
- = = = = = = = = = = = = = = = = = structure RawSchema
- structure RawTbl
- - val raw = uc4_dirty (14 rows x 5 cols)
          keys: keys: id
          ┌─────┬────────┬─────────┬────────┬────────────────────────┐
          │  id │ region │ product │ amount │ note                   │
          │ int │ string │ string  │   real │ string                 │
          ├─────┼────────┼─────────┼────────┼────────────────────────┤
          │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
          │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   4 │ South  │ Tablet  │   NULL │ Pending                │
          │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
          │   6 │ East   │ Phone   │    650 │                        │
          │   7 │ North  │ Phone   │    720 │ Rush\nship             │
          │   8 │ South  │ Tablet  │    410 │ Ok                     │
          │   9 │ West   │ Laptop  │   1350 │ VIP                    │
          │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
          │  11 │ East   │ Tablet  │    430 │ Ok                     │
          │  12 │ South  │ Phone   │    680 │ Ok                     │
          │  13 │ West   │ Phone   │   NULL │ Drop if null           │
          │  14 │ East   │ Laptop  │   1250 │ Second batch           │
          └─────┴────────┴─────────┴────────┴────────────────────────┘
  : RawTbl.t
- = V4 / uc4 (2 rows x 10 cols)
┌──────────┬───────┬────────────┬───────────────┬───────────────┬──────┬──────┬────────┬────────┬──────┐
│ column   │ count │ null_count │          mean │            sd │  min │  q25 │ median │    q75 │  max │
│ string   │   int │        int │          real │          real │ real │ real │   real │   real │ real │
├──────────┼───────┼────────────┼───────────────┼───────────────┼──────┼──────┼────────┼────────┼──────┤
│ "amount" │     9 │          5 │ 876.777777778 │ 371.659631847 │  410 │  650 │    720 │ 1200.5 │ 1350 │
│ "id"     │    14 │          0 │           7.5 │ 4.18330013267 │    1 │ 4.25 │    7.5 │  10.75 │   14 │
└──────────┴───────┴────────────┴───────────────┴───────────────┴──────┴──────┴────────┴────────┴──────┘- val clean = uc4_dirty (9 rows x 5 cols)
            keys: keys: id
            ┌─────┬────────┬─────────┬────────┬────────────────┐
            │  id │ region │ product │ amount │ note           │
            │ int │ string │ string  │   real │ string         │
            ├─────┼────────┼─────────┼────────┼────────────────┤
            │   1 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   3 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   6 │ East   │ Phone   │    650 │                │
            │   7 │ North  │ Phone   │    720 │ Rush\nship     │
            │   8 │ South  │ Tablet  │    410 │ Ok             │
            │   9 │ West   │ Laptop  │   1350 │ VIP            │
            │  11 │ East   │ Tablet  │    430 │ Ok             │
            │  12 │ South  │ Phone   │    680 │ Ok             │
            │  14 │ East   │ Laptop  │   1250 │ Second batch   │
            └─────┴────────┴─────────┴────────┴────────────────┘ : RawTbl.t
- type reg_row
- = = val regOrd = {compare = fn, hash = fn, show = fn}
  : {compare : {n : int, region : string, total : real} * {n : int, region : string, total : real} -> order, hash : {n : int, region : string, total : real} -> word, show : {n : int, region : string, total : real} -> string}
- = = = = val byReg = ? : {n : int, region : string, total : real} BoolRel.rel
- val ranked = [{n = 5, region = "East", total = 4731.0},
              {n = 1, region = "West", total = 1350.0},
              {n = 2, region = "South", total = 1090.0},
              {n = 1, region = "North", total = 720.0}]
  : {n : int, region : string, total : real} list
- = = = = = val rankedTbl = {columns =
                   [("region", "string"), ("n", "int"), ("total", "real")],
                 ordered = true,
                 rows =
                   [[CStr "East", CInt 5, CReal 4731.0],
                    [CStr "West", CInt 1, CReal 1350.0],
                    [CStr "South", CInt 2, CReal 1090.0],
                    [CStr "North", CInt 1, CReal 720.0]],
                 variant = "V4",
                 workload = "uc11"}
  : {columns : (string * string) list, ordered : bool, rows : ParityHarness.cell list list, variant : string, workload : string}
- V4 / uc11 (4 rows x 3 cols)
┌─────────┬─────┬───────┐
│ region  │   n │ total │
│ string  │ int │  real │
├─────────┼─────┼───────┤
│ "East"  │   5 │  4731 │
│ "West"  │   1 │  1350 │
│ "South" │   2 │  1090 │
│ "North" │   1 │   720 │
└─────────┴─────┴───────┘-
```

## V5 WCOJ / Leapfrog Triejoin

- **Flags:** `(none)`
- **Schema Ceremony:** Low (fromCsvString infers schema; V5.ReplRel wrapper for auto-display)
- **REPL Display:** Full Unicode TableFmt auto-display via top-level Compiler.addPrettyPrinter on V5.repl_rel / V5.repl_ordered
- **Metrics:** `25` lines, `9` declarations, `1386` compact keystrokes (`973` setup + `429` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure UcContract
structure UcData
- = = = = = = = = = - = = = = = = = = - val raw = ? : V5.cell list V5.rel
- val rawView = V5.rel (14 rows x 5 cols)
              keys: 
              ┌─────┬────────┬─────────┬────────┬────────────────────────┐
              │  id │ region │ product │ amount │ note                   │
              │ int │ string │ string  │   real │ string                 │
              ├─────┼────────┼─────────┼────────┼────────────────────────┤
              │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
              │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   4 │ South  │ Tablet  │   NULL │ Pending                │
              │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
              │   6 │ East   │ Phone   │    650 │ NULL                   │
              │   7 │ North  │ Phone   │    720 │ Rush\nship             │
              │   8 │ South  │ Tablet  │    410 │ Ok                     │
              │   9 │ West   │ Laptop  │   1350 │ VIP                    │
              │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
              │  11 │ East   │ Tablet  │    430 │ Ok                     │
              │  12 │ South  │ Phone   │    680 │ Ok                     │
              │  13 │ West   │ Phone   │   NULL │ Drop if null           │
              │  14 │ East   │ Laptop  │   1250 │ Second batch           │
              └─────┴────────┴─────────┴────────┴────────────────────────┘
  : V5.repl_rel
- val descView = V5.rel (2 rows x 9 cols)
               keys: (column)
               ┌────────┬───────┬───────────────┬───────────────┬──────┬──────┬────────┬────────┬──────┐
               │ column │ count │          mean │           std │  min │  q25 │ median │    q75 │  max │
               │ string │   int │          real │          real │ real │ real │   real │   real │ real │
               ├────────┼───────┼───────────────┼───────────────┼──────┼──────┼────────┼────────┼──────┤
               │ amount │     9 │ 876.777777778 │ 371.659631847 │  410 │  650 │    720 │ 1200.5 │ 1350 │
               │ id     │    14 │           7.5 │ 4.18330013267 │    1 │ 4.25 │    7.5 │  10.75 │   14 │
               └────────┴───────┴───────────────┴───────────────┴──────┴──────┴────────┴────────┴──────┘
  : V5.repl_rel
- val clean = ? : V5.cell list V5.rel
- val byReg = ? : V5.cell list V5.rel
- val ranked = ? : V5.cell list V5.ordered
- val rankedView = V5.ordered (4 rows x 3 cols)
                 ┌────────┬─────┬───────┐
                 │ region │   n │ total │
                 │ string │ int │  real │
                 ├────────┼─────┼───────┤
                 │ East   │   5 │  4731 │
                 │ West   │   1 │  1350 │
                 │ South  │   2 │  1090 │
                 │ North  │   1 │   720 │
                 └────────┴─────┴───────┘ : V5.repl_ordered
-
```

## V6 --experimental-relations

- **Flags:** `--experimental-relations`
- **Schema Ceremony:** Low for literals/queries; CSV bridge needs explicit row conversion into relation
- **REPL Display:** Native ReplShow TRelation printing (record list + inferred fd (...) type), plus TableFmt.formatString
- **Metrics:** `39` lines, `10` declarations, `2241` compact keystrokes (`0` setup + `2270` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure UcContract
structure UcData
- = val csvTbl = {headers = ["id", "region", "product", "amount", "note"],
              rows =
                [["1", "East", "Laptop", "1200.50", "Standard order"],
                 ["2", "North", "Phone", "NA", "Missing \"amount\" token"],
                 ["3", "East", "Laptop", "1200.50", "Standard order"],
                 ["4", "South", "Tablet", "NULL", "Pending"],
                 ["5", "West", "Laptop", "NaN", "Corrupt float"],
                 ["6", "East", "Phone", "650.00", ""],
                 ["7", "North", "Phone", "720.00", "Rush\nship"],
                 ["8", "South", "Tablet", "410.00", "Ok"],
                 ["9", "West", "Laptop", "1350.00", "VIP"],
                 ["10", "North", "Tablet", "", "Blank amount"],
                 ["11", "East", "Tablet", "430.00", "Ok"],
                 ["12", "South", "Phone", "680.00", "Ok"],
                 ["13", "West", "Phone", "NULL", "Drop if null"],
                 ["14", "East", "Laptop", "1250.00", "Second batch"]]}
  : {headers : string list, rows : string list list}
- val schema = [{name = "id", nullable = false, ty = ?},
              {name = "region", nullable = false, ty = ?},
              {name = "product", nullable = false, ty = ?},
              {name = "amount", nullable = true, ty = ?},
              {name = "note", nullable = true, ty = ?}]
  : {name : string, nullable : bool, ty : Csv.inferred_type} list
- = = = = = = = = = = = = = = = val raw = [{amount = SOME 1200.5,
            id = 1,
            note = "Standard order",
            product = "Laptop",
            region = "East"},
           {amount = NONE,
            id = 2,
            note = "Missing \"amount\" token",
            product = "Phone",
            region = "North"},
           {amount = SOME 1200.5,
            id = 3,
            note = "Standard order",
            product = "Laptop",
            region = "East"},
           {amount = NONE,
            id = 4,
            note = "Pending",
            product = "Tablet",
            region = "South"},
           {amount = NONE,
            id = 5,
            note = "Corrupt float",
            product = "Laptop",
            region = "West"},
           {amount = SOME 650.0,
            id = 6,
            note = "",
            product = "Phone",
            region = "East"},
           {amount = SOME 720.0,
            id = 7,
            note = "Rush\nship",
            product = "Phone",
            region = "North"},
           {amount = SOME 410.0,
            id = 8,
            note = "Ok",
            product = "Tablet",
            region = "South"},
           {amount = SOME 1350.0,
            id = 9,
            note = "VIP",
            product = "Laptop",
            region = "West"},
           {amount = NONE,
            id = 10,
            note = "Blank amount",
            product = "Tablet",
            region = "North"},
           {amount = SOME 430.0,
            id = 11,
            note = "Ok",
            product = "Tablet",
            region = "East"},
           {amount = SOME 680.0,
            id = 12,
            note = "Ok",
            product = "Phone",
            region = "South"},
           {amount = NONE,
            id = 13,
            note = "Drop if null",
            product = "Phone",
            region = "West"},
           {amount = SOME 1250.0,
            id = 14,
            note = "Second batch",
            product = "Laptop",
            region = "East"}]
  : {amount : real option, id : int, note : string, product : string, region : string} relation fd (id -> amount, note, product, region)
- val validRows = [{amount = SOME 1200.5,
                  id = 1,
                  note = "Standard order",
                  product = "Laptop",
                  region = "East"},
                 {amount = SOME 1200.5,
                  id = 3,
                  note = "Standard order",
                  product = "Laptop",
                  region = "East"},
                 {amount = SOME 650.0,
                  id = 6,
                  note = "",
                  product = "Phone",
                  region = "East"},
                 {amount = SOME 720.0,
                  id = 7,
                  note = "Rush\nship",
                  product = "Phone",
                  region = "North"},
                 {amount = SOME 410.0,
                  id = 8,
                  note = "Ok",
                  product = "Tablet",
                  region = "South"},
                 {amount = SOME 1350.0,
                  id = 9,
                  note = "VIP",
                  product = "Laptop",
                  region = "West"},
                 {amount = SOME 430.0,
                  id = 11,
                  note = "Ok",
                  product = "Tablet",
                  region = "East"},
                 {amount = SOME 680.0,
                  id = 12,
                  note = "Ok",
                  product = "Phone",
                  region = "South"},
                 {amount = SOME 1250.0,
                  id = 14,
                  note = "Second batch",
                  product = "Laptop",
                  region = "East"}]
  : {amount : real option, id : int, note : string, product : string, region : string} relation fd (id -> amount, note, product, region)
- val clean = [{amount = SOME 1200.5,
              amt = 1200.5,
              id = 1,
              note = "Standard order",
              product = "Laptop",
              region = "East"},
             {amount = SOME 1200.5,
              amt = 1200.5,
              id = 3,
              note = "Standard order",
              product = "Laptop",
              region = "East"},
             {amount = SOME 650.0,
              amt = 650.0,
              id = 6,
              note = "",
              product = "Phone",
              region = "East"},
             {amount = SOME 720.0,
              amt = 720.0,
              id = 7,
              note = "Rush\nship",
              product = "Phone",
              region = "North"},
             {amount = SOME 410.0,
              amt = 410.0,
              id = 8,
              note = "Ok",
              product = "Tablet",
              region = "South"},
             {amount = SOME 1350.0,
              amt = 1350.0,
              id = 9,
              note = "VIP",
              product = "Laptop",
              region = "West"},
             {amount = SOME 430.0,
              amt = 430.0,
              id = 11,
              note = "Ok",
              product = "Tablet",
              region = "East"},
             {amount = SOME 680.0,
              amt = 680.0,
              id = 12,
              note = "Ok",
              product = "Phone",
              region = "South"},
             {amount = SOME 1250.0,
              amt = 1250.0,
              id = 14,
              note = "Second batch",
              product = "Laptop",
              region = "East"}]
  : {amount : real option, amt : real, id : int, note : string, product : string, region : string} relation fd (amount -> amt; id -> amount, note, product, region)
- = = = = = val descStats = [{maxAmt = 1350.0,
                  meanAmt = 876.777777778,
                  minAmt = 410.0,
                  n = 9}]
  : {maxAmt : real, meanAmt : real, minAmt : real, n : int} relation fd ( -> maxAmt, meanAmt, minAmt, n)
- val byReg = [{n = 5, region = "East", total = 4731.0},
             {n = 1, region = "North", total = 720.0},
             {n = 2, region = "South", total = 1090.0},
             {n = 1, region = "West", total = 1350.0}]
  : {n : int, region : string, total : real} relation fd (region -> n, total)
- val ranked = Ord
               {rows =
                  #[{n = 5, region = "East", total = 4731.0},
                    {n = 1, region = "West", total = 1350.0},
                    {n = 2, region = "South", total = 1090.0},
                    {n = 1, region = "North", total = 720.0}],
                spec =
                  {fds = [(["region"], ["n", "total"])],
                   keyDict = {compare = fn, hash = fn, show = fn},
                   keyNames = ["region"],
                   rowDict = {compare = fn, hash = fn, show = fn},
                   schema = ["n", "region", "total"]}}
  : {n : int, region : string, total : real} RelRt.ordered
- val rankedRows = [{n = 5, region = "East", total = 4731.0},
                  {n = 1, region = "West", total = 1350.0},
                  {n = 2, region = "South", total = 1090.0},
                  {n = 1, region = "North", total = 720.0}]
  : {n : int, region : string, total : real} list
- = = = = = = = = = V6 Ranked by Region (4 rows x 3 cols)
keys: ordered by total DESC
┌────────┬─────┬───────┐
│ region │   n │ total │
│ string │ int │  real │
├────────┼─────┼───────┤
│ East   │   5 │  4731 │
│ West   │   1 │  1350 │
│ South  │   2 │  1090 │
│ North  │   1 │   720 │
└────────┴─────┴───────┘-
```

## V7 --experimental-records

- **Flags:** `--experimental-records`
- **Schema Ceremony:** Medium (specs + parseRow, but _ordHash & #lab eliminate OrdHash boilerplate; note: loading lib/opentype under --experimental-records hits COpGetSet ICE at opentype.sml:4:11)
- **REPL Display:** Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V7Rel.rel)
- **Metrics:** `63` lines, `18` declarations, `2977` compact keystrokes (`2043` setup + `810` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
- = = = type raw_row
- type agg_row
- datatype raw_view = RawView of {amount : real option, id : int, note : string, product : string, region : string} V7Rel.rel
- datatype agg_view = AggView of {n : int, region : string, total : real} V7Rel.rel
- = - = - = val parseOptReal = fn : string -> real option
- = = = = = = = = = = = = = = = = val uc4DirtyCsv = "id,region,product,amount,note\r\n1,East,Laptop,1200.50,\"Standard order\"\r\n2,North,Phone,NA,\"Missing \"\"amount\"\" token\"\r\n3,\"East\",Laptop,1200.50,\"Standard order\"\r\n4,South,Tablet,NULL,\"Pending\"\r\n5,West,Laptop,NaN,\"Corrupt float\"\r\n6,East,Phone,650.00,\r\n7,North,Phone,720.00,\"Rush\nship\"\r\n8,South,Tablet,410.00,\"Ok\"\r\n9,West,Laptop,1350.00,\"VIP\"\r\n10,North,Tablet,,\"Blank amount\"\r\n11,East,Tablet,430.00,\"Ok\"\r\n12,South,Phone,680.00,\"Ok\"\r\n13,West,Phone,NULL,\"Drop if null\"\r\n14,East,Laptop,1250.00,\"Second batch\""
  : string
- = = = = = = = = val rawSpec = {columns =
                 [{name = "id",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "product",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "amount",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"},
                  {name = "note",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"}],
               fds = [(["id"], ["region", "product", "amount", "note"])],
               keys = [?],
               name = SOME "uc4_dirty",
               policy = ?,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {amount : real option, id : int, note : string, product : string, region : string} -> ParityHarness.cell, toReal : ({amount : real option, id : int, note : string, product : string, region : string} -> real option) option, toSql : {amount : real option, id : int, note : string, product : string, region : string} -> SqliteValue.value, toText : {amount : real option, id : int, note : string, product : string, region : string} -> string option, ty : string} list, fds : (string list * string list) list, keys : {amount : real option, id : int, note : string, product : string, region : string} V7Rel.any_key list, name : string option, policy : V7Rel.index_policy, rowEqual : ({amount : real option, id : int, note : string, product : string, region : string} * {amount : real option, id : int, note : string, product : string, region : string} -> bool) option}
- = = = = = val raw = ?
  : {amount : real option, id : int, note : string, product : string, region : string} V7Rel.rel
- val rawView = uc4_dirty (14 rows x 5 cols)
              keys: {id}
              fds: {id} -> {region, product, amount, note}
              ┌─────┬────────┬─────────┬────────┬────────────────────────┐
              │  id │ region │ product │ amount │ note                   │
              │ int │ string │ string  │   real │ string                 │
              ├─────┼────────┼─────────┼────────┼────────────────────────┤
              │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
              │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   4 │ South  │ Tablet  │   NULL │ Pending                │
              │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
              │   6 │ East   │ Phone   │    650 │                        │
              │   7 │ North  │ Phone   │    720 │ Rush\nship             │
              │   8 │ South  │ Tablet  │    410 │ Ok                     │
              │   9 │ West   │ Laptop  │   1350 │ VIP                    │
              │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
              │  11 │ East   │ Tablet  │    430 │ Ok                     │
              │  12 │ South  │ Phone   │    680 │ Ok                     │
              │  13 │ West   │ Phone   │   NULL │ Drop if null           │
              │  14 │ East   │ Laptop  │   1250 │ Second batch           │
              └─────┴────────┴─────────┴────────┴────────────────────────┘
  : raw_view
- val desc = [{column = "id",
             count = 14,
             max = SOME 14.0,
             mean = SOME 7.5,
             median = SOME 7.5,
             min = SOME 1.0,
             nullCount = 0,
             q25 = SOME 4.25,
             q75 = SOME 10.75,
             std = SOME 4.18330013267},
            {column = "amount",
             count = 9,
             max = SOME 1350.0,
             mean = SOME 876.777777778,
             median = SOME 720.0,
             min = SOME 410.0,
             nullCount = 5,
             q25 = SOME 650.0,
             q75 = SOME 1200.5,
             std = SOME 371.659631847}]
  : {column : string, count : int, max : real option, mean : real option, median : real option, min : real option, nullCount : int, q25 : real option, q75 : real option, std : real option} list
- val clean = ?
  : {amount : real option, id : int, note : string, product : string, region : string} V7Rel.rel
- = = = = = = val aggSpec = {columns =
                 [{name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "n",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "total",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"}],
               fds = [],
               keys = [?],
               name = SOME "by_region",
               policy = ?,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {n : int, region : string, total : real} -> ParityHarness.cell, toReal : ({n : int, region : string, total : real} -> real option) option, toSql : {n : int, region : string, total : real} -> SqliteValue.value, toText : {n : int, region : string, total : real} -> string option, ty : string} list, fds : (string list * string list) list, keys : {n : int, region : string, total : real} V7Rel.any_key list, name : string option, policy : V7Rel.index_policy, rowEqual : ({n : int, region : string, total : real} * {n : int, region : string, total : real} -> bool) option}
- = = = = = val byReg = ? : {n : int, region : string, total : real} V7Rel.rel
- val aggView = by_region (4 rows x 3 cols)
              keys: {region}
              fds: {region} -> {n, total}
              ┌────────┬─────┬───────┐
              │ region │   n │ total │
              │ string │ int │  real │
              ├────────┼─────┼───────┤
              │ East   │   5 │  4731 │
              │ North  │   1 │   720 │
              │ South  │   2 │  1090 │
              │ West   │   1 │  1350 │
              └────────┴─────┴───────┘ : agg_view
- val ranked = ? : {n : int, region : string, total : real} V7Rel.ordered
- val rankedRows = [{n = 5, region = "East", total = 4731.0},
                  {n = 1, region = "West", total = 1350.0},
                  {n = 2, region = "South", total = 1090.0},
                  {n = 1, region = "North", total = 720.0}]
  : {n : int, region : string, total : real} list
-
```

## V8 Pure SML '97 Hybrid

- **Flags:** `(none)`
- **Schema Ceremony:** Low (typed Col.* witnesses + explicit schema list for fromCsvString; zero record boilerplate)
- **REPL Display:** Full Unicode TableFmt auto-display after top-level Compiler.addPrettyPrinter on V8.t / V8.ordered
- **Metrics:** `19` lines, `14` declarations, `927` compact keystrokes (`191` setup + `741` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure V8Col
structure V8Expr
structure V8Oltp
structure V8Wcoj
structure V8Ivm
structure V8Plan
structure V8Opt
structure V8Exec
structure V8Rel
structure V8
structure UcContract
structure UcData
- = - - val cId = {boxExn = fn,
           id = 1,
           kind = KInt,
           makeEmpty = fn,
           name = "id",
           ordHash = {compare = fn, hash = fn, show = fn},
           packTabulateOpt = fn,
           prismId = ~1,
           unboxExn = fn,
           unpackAt = fn}
  : {boxExn : int -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : int * int -> order, hash : int -> word, show : int -> string}, packTabulateOpt : string -> int -> (int -> int option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> int, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> int}
- val cRegion = {boxExn = fn,
               id = 2,
               kind = KString,
               makeEmpty = fn,
               name = "region",
               ordHash = {compare = fn, hash = fn, show = fn},
               packTabulateOpt = fn,
               prismId = ~5,
               unboxExn = fn,
               unpackAt = fn}
  : {boxExn : string -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : string * string -> order, hash : string -> word, show : string -> string}, packTabulateOpt : string -> int -> (int -> string option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> string, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> string}
- val cProduct = {boxExn = fn,
                id = 3,
                kind = KString,
                makeEmpty = fn,
                name = "product",
                ordHash = {compare = fn, hash = fn, show = fn},
                packTabulateOpt = fn,
                prismId = ~5,
                unboxExn = fn,
                unpackAt = fn}
  : {boxExn : string -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : string * string -> order, hash : string -> word, show : string -> string}, packTabulateOpt : string -> int -> (int -> string option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> string, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> string}
- val cAmount = {boxExn = fn,
               id = 4,
               kind = KReal,
               makeEmpty = fn,
               name = "amount",
               ordHash = {compare = fn, hash = fn, show = fn},
               packTabulateOpt = fn,
               prismId = ~3,
               unboxExn = fn,
               unpackAt = fn}
  : {boxExn : real -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : real * real -> order, hash : real -> word, show : real -> string}, packTabulateOpt : string -> int -> (int -> real option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> real, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> real}
- val cNote = {boxExn = fn,
             id = 5,
             kind = KString,
             makeEmpty = fn,
             name = "note",
             ordHash = {compare = fn, hash = fn, show = fn},
             packTabulateOpt = fn,
             prismId = ~5,
             unboxExn = fn,
             unpackAt = fn}
  : {boxExn : string -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : string * string -> order, hash : string -> word, show : string -> string}, packTabulateOpt : string -> int -> (int -> string option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> string, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> string}
- val cCount = {boxExn = fn,
              id = 6,
              kind = KInt,
              makeEmpty = fn,
              name = "n",
              ordHash = {compare = fn, hash = fn, show = fn},
              packTabulateOpt = fn,
              prismId = ~1,
              unboxExn = fn,
              unpackAt = fn}
  : {boxExn : int -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : int * int -> order, hash : int -> word, show : int -> string}, packTabulateOpt : string -> int -> (int -> int option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> int, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> int}
- val cTotal = {boxExn = fn,
              id = 7,
              kind = KReal,
              makeEmpty = fn,
              name = "total",
              ordHash = {compare = fn, hash = fn, show = fn},
              packTabulateOpt = fn,
              prismId = ~3,
              unboxExn = fn,
              unpackAt = fn}
  : {boxExn : real -> exn, id : int, kind : V8Col.col_kind, makeEmpty : string -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, name : string, ordHash : {compare : real * real -> order, hash : real -> word, show : real -> string}, packTabulateOpt : string -> int -> (int -> real option) -> {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option}, prismId : int, unboxExn : exn -> real, unpackAt : {kind : V8Col.col_kind, len : int, name : string, prismId : int, store : V8Col.col_store, validity : Word8Vector.vector option} * int -> real}
- = = = val raw = V8.rel (14 rows x 5 cols)
          keys: (amount, id, note, product, region)
          ┌─────┬────────┬─────────┬────────┬────────────────────────┐
          │  id │ region │ product │ amount │ note                   │
          │ int │ string │ string  │   real │ string                 │
          ├─────┼────────┼─────────┼────────┼────────────────────────┤
          │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
          │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
          │   4 │ South  │ Tablet  │   NULL │ Pending                │
          │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
          │   6 │ East   │ Phone   │    650 │ NULL                   │
          │   7 │ North  │ Phone   │    720 │ Rush\nship             │
          │   8 │ South  │ Tablet  │    410 │ Ok                     │
          │   9 │ West   │ Laptop  │   1350 │ VIP                    │
          │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
          │  11 │ East   │ Tablet  │    430 │ Ok                     │
          │  12 │ South  │ Phone   │    680 │ Ok                     │
          │  13 │ West   │ Phone   │   NULL │ Drop if null           │
          │  14 │ East   │ Laptop  │   1250 │ Second batch           │
          └─────┴────────┴─────────┴────────┴────────────────────────┘ : V8.t
- val summary = [{col = "id",
                count = 14,
                maxStr = SOME "14",
                mean = SOME 7.5,
                minStr = SOME "1",
                nullCount = 0,
                std = SOME 4.18330013267},
               {col = "region",
                count = 14,
                maxStr = SOME "West",
                mean = NONE,
                minStr = SOME "East",
                nullCount = 0,
                std = NONE},
               {col = "product",
                count = 14,
                maxStr = SOME "Tablet",
                mean = NONE,
                minStr = SOME "Laptop",
                nullCount = 0,
                std = NONE},
               {col = "amount",
                count = 9,
                maxStr = SOME "1350",
                mean = SOME 876.777777778,
                minStr = SOME "410",
                nullCount = 5,
                std = SOME 371.659631847},
               {col = "note",
                count = 13,
                maxStr = SOME "VIP",
                mean = NONE,
                minStr = SOME "Blank amount",
                nullCount = 1,
                std = NONE}]
  : {col : string, count : int, maxStr : string option, mean : real option, minStr : string option, nullCount : int, std : real option} list
- = val clean = V8.rel (9 rows x 5 cols)
            keys: (amount, id, note, product, region)
            ┌─────┬────────┬─────────┬────────┬────────────────┐
            │  id │ region │ product │ amount │ note           │
            │ int │ string │ string  │   real │ string         │
            ├─────┼────────┼─────────┼────────┼────────────────┤
            │   1 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   3 │ East   │ Laptop  │ 1200.5 │ Standard order │
            │   6 │ East   │ Phone   │    650 │ NULL           │
            │   7 │ North  │ Phone   │    720 │ Rush\nship     │
            │   8 │ South  │ Tablet  │    410 │ Ok             │
            │   9 │ West   │ Laptop  │   1350 │ VIP            │
            │  11 │ East   │ Tablet  │    430 │ Ok             │
            │  12 │ South  │ Phone   │    680 │ Ok             │
            │  14 │ East   │ Laptop  │   1250 │ Second batch   │
            └─────┴────────┴─────────┴────────┴────────────────┘ : V8.t
- = val byReg = V8.rel (4 rows x 3 cols)
            keys: (region)
            fds: {region} -> {n,total}
            ┌────────┬─────┬───────┐
            │ region │   n │ total │
            │ string │ int │  real │
            ├────────┼─────┼───────┤
            │ East   │   5 │  4731 │
            │ North  │   1 │   720 │
            │ South  │   2 │  1090 │
            │ West   │   1 │  1350 │
            └────────┴─────┴───────┘ : V8.t
- val ranked = V8.ordered (4 rows x 3 cols)
             keys: (region)
             fds: {region} -> {n,total}
             ┌────────┬─────┬───────┐
             │ region │   n │ total │
             │ string │ int │  real │
             ├────────┼─────┼───────┤
             │ East   │   5 │  4731 │
             │ West   │   1 │  1350 │
             │ South  │   2 │  1090 │
             │ North  │   1 │   720 │
             └────────┴─────┴───────┘ : V8.ordered
-
```

## V9 --experimental-records Hybrid

- **Flags:** `--experimental-records`
- **Schema Ceremony:** Medium (specs + parseRow, but _ordHash & #lab eliminate OrdHash boilerplate; note: loading lib/opentype under --experimental-records hits COpGetSet ICE at opentype.sml:4:11)
- **REPL Display:** Requires 0-arg datatype wrapper for Compiler.addPrettyPrinter (opaque :> + parameterized 'a V9Rel.rel)
- **Metrics:** `63` lines, `18` declarations, `2977` compact keystrokes (`2043` setup + `810` query)

### Scripted Input

```sml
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
```

### Raw `bin/rune-repl` Transcript

```text
structure V9Oltp
structure V9Rel
structure V9Wcoj
structure V9Ivm
structure V9Expr
structure V9Plan
structure V9Hybrid
- = = = type raw_row
- type agg_row
- datatype raw_view = RawView of {amount : real option, id : int, note : string, product : string, region : string} V9Rel.rel
- datatype agg_view = AggView of {n : int, region : string, total : real} V9Rel.rel
- = - = - = val parseOptReal = fn : string -> real option
- = = = = = = = = = = = = = = = = val uc4DirtyCsv = "id,region,product,amount,note\r\n1,East,Laptop,1200.50,\"Standard order\"\r\n2,North,Phone,NA,\"Missing \"\"amount\"\" token\"\r\n3,\"East\",Laptop,1200.50,\"Standard order\"\r\n4,South,Tablet,NULL,\"Pending\"\r\n5,West,Laptop,NaN,\"Corrupt float\"\r\n6,East,Phone,650.00,\r\n7,North,Phone,720.00,\"Rush\nship\"\r\n8,South,Tablet,410.00,\"Ok\"\r\n9,West,Laptop,1350.00,\"VIP\"\r\n10,North,Tablet,,\"Blank amount\"\r\n11,East,Tablet,430.00,\"Ok\"\r\n12,South,Phone,680.00,\"Ok\"\r\n13,West,Phone,NULL,\"Drop if null\"\r\n14,East,Laptop,1250.00,\"Second batch\""
  : string
- = = = = = = = = val rawSpec = {columns =
                 [{name = "id",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "product",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "amount",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"},
                  {name = "note",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"}],
               fds = [(["id"], ["region", "product", "amount", "note"])],
               keys = [?],
               name = SOME "uc4_dirty",
               policy = ?,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {amount : real option, id : int, note : string, product : string, region : string} -> ParityHarness.cell, toReal : ({amount : real option, id : int, note : string, product : string, region : string} -> real option) option, toSql : {amount : real option, id : int, note : string, product : string, region : string} -> SqliteValue.value, toText : {amount : real option, id : int, note : string, product : string, region : string} -> string option, ty : string} list, fds : (string list * string list) list, keys : {amount : real option, id : int, note : string, product : string, region : string} V9Rel.any_key list, name : string option, policy : V9Rel.index_policy, rowEqual : ({amount : real option, id : int, note : string, product : string, region : string} * {amount : real option, id : int, note : string, product : string, region : string} -> bool) option}
- = = = = = val raw = ?
  : {amount : real option, id : int, note : string, product : string, region : string} V9Rel.rel
- val rawView = uc4_dirty (14 rows x 5 cols)
              keys: {id}
              fds: {id} -> {region, product, amount, note}
              ┌─────┬────────┬─────────┬────────┬────────────────────────┐
              │  id │ region │ product │ amount │ note                   │
              │ int │ string │ string  │   real │ string                 │
              ├─────┼────────┼─────────┼────────┼────────────────────────┤
              │   1 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   2 │ North  │ Phone   │   NULL │ Missing "amount" token │
              │   3 │ East   │ Laptop  │ 1200.5 │ Standard order         │
              │   4 │ South  │ Tablet  │   NULL │ Pending                │
              │   5 │ West   │ Laptop  │   NULL │ Corrupt float          │
              │   6 │ East   │ Phone   │    650 │                        │
              │   7 │ North  │ Phone   │    720 │ Rush\nship             │
              │   8 │ South  │ Tablet  │    410 │ Ok                     │
              │   9 │ West   │ Laptop  │   1350 │ VIP                    │
              │  10 │ North  │ Tablet  │   NULL │ Blank amount           │
              │  11 │ East   │ Tablet  │    430 │ Ok                     │
              │  12 │ South  │ Phone   │    680 │ Ok                     │
              │  13 │ West   │ Phone   │   NULL │ Drop if null           │
              │  14 │ East   │ Laptop  │   1250 │ Second batch           │
              └─────┴────────┴─────────┴────────┴────────────────────────┘
  : raw_view
- val desc = [{column = "id",
             count = 14,
             max = SOME 14.0,
             mean = SOME 7.5,
             median = SOME 7.5,
             min = SOME 1.0,
             nullCount = 0,
             q25 = SOME 4.25,
             q75 = SOME 10.75,
             std = SOME 4.18330013267},
            {column = "amount",
             count = 9,
             max = SOME 1350.0,
             mean = SOME 876.777777778,
             median = SOME 720.0,
             min = SOME 410.0,
             nullCount = 5,
             q25 = SOME 650.0,
             q75 = SOME 1200.5,
             std = SOME 371.659631847}]
  : {column : string, count : int, max : real option, mean : real option, median : real option, min : real option, nullCount : int, q25 : real option, q75 : real option, std : real option} list
- val clean = ?
  : {amount : real option, id : int, note : string, product : string, region : string} V9Rel.rel
- = = = = = = val aggSpec = {columns =
                 [{name = "region",
                   toCell = fn,
                   toReal = NONE,
                   toSql = fn,
                   toText = fn,
                   ty = "string"},
                  {name = "n",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "int"},
                  {name = "total",
                   toCell = fn,
                   toReal = SOME fn,
                   toSql = fn,
                   toText = fn,
                   ty = "real"}],
               fds = [],
               keys = [?],
               name = SOME "by_region",
               policy = ?,
               rowEqual = NONE}
  : {columns : {name : string, toCell : {n : int, region : string, total : real} -> ParityHarness.cell, toReal : ({n : int, region : string, total : real} -> real option) option, toSql : {n : int, region : string, total : real} -> SqliteValue.value, toText : {n : int, region : string, total : real} -> string option, ty : string} list, fds : (string list * string list) list, keys : {n : int, region : string, total : real} V9Rel.any_key list, name : string option, policy : V9Rel.index_policy, rowEqual : ({n : int, region : string, total : real} * {n : int, region : string, total : real} -> bool) option}
- = = = = = val byReg = ? : {n : int, region : string, total : real} V9Rel.rel
- val aggView = by_region (4 rows x 3 cols)
              keys: {region}
              fds: {region} -> {n, total}
              ┌────────┬─────┬───────┐
              │ region │   n │ total │
              │ string │ int │  real │
              ├────────┼─────┼───────┤
              │ East   │   5 │  4731 │
              │ North  │   1 │   720 │
              │ South  │   2 │  1090 │
              │ West   │   1 │  1350 │
              └────────┴─────┴───────┘ : agg_view
- val ranked = ? : {n : int, region : string, total : real} V9Rel.ordered
- val rankedRows = [{n = 5, region = "East", total = 4731.0},
                  {n = 1, region = "West", total = 1350.0},
                  {n = 2, region = "South", total = 1090.0},
                  {n = 1, region = "North", total = 720.0}]
  : {n : int, region : string, total : real} list
-
```
