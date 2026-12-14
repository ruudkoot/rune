# V7 Design Variant Findings Draft: Opt-In Compiler Extension B (`--experimental-records`)

## 1. Architecture & Compiler Surface
V7 explores building a full relational algebra & DataFrame library (`V7Rel`) **purely as an SML library** on top of an opt-in general-purpose compiler extension (`--experimental-records`), with **zero `TRelation` type constructor** in the compiler and **zero new VM opcodes**.

### Compiler Extension Features (`--experimental-records`)
- **Ohori kinded record polymorphism (`KPolyRec`)**:
  - First-class `#lab` selectors (`'r # {lab : 'a} -> 'a`) stay polymorphic rather than requiring monomorphic settlement at top-level declarations (unlike SML '97 `KFlex`).
  - Functional update `{r where l1 = e1, ...}`, record extension `{r with l1 = e1, ...}` (checked against absent-label constraints), label restriction `r \ {l1, ...}`, and disjoint record merge `r1 ++ r2` (with cross-constraint conflict detection for overlapping labels).
- **Compiler-synthesized order/hash/show dictionaries (`_ordHash`)**:
  - Synthesizes `{compare : 'a * 'a -> order, hash : 'a -> word, show : 'a -> string}` (identical shape to `OrdHash.t`) for `int`, `word`, `char`, `string`, `bool`, `Int64.int`, `Word64.word`, `IntInf.int`, `real` (IEEE-754 binary64 `totalOrder` with `-0.0 = +0.0`, `~inf < finite < +inf < NaN`), tuples, records, `option`, `list`, `vector`, non-function datatypes (including recursive types), and abstract types registered with `order type T = cmp [and hash]`.
  - Function types are rejected statically (`function types do not support _ordHash`).
- **Evidence-passing lowering (`lib/compiler/core/{ty,translate}.sml`)**:
  - Polymorphic bindings with `KPolyRec` or `ordHash` constraints take an evidence tuple parameter (`Arrow (evTupleTy, baseTy)`) and synthesize/extract evidence at instantiation sites.
  - Concrete call sites lower directly to `Lambda.Select`, tuple rebuilds, and inline `_ordHash` dictionaries so `-O1`/`-O2` eliminate evidence indirection completely.
- **Compiler subsystems touched (0 lines in `src/isa/`, `runtime/`, `src/opt/`)**:
  - CLI / REPL / LSP / Docs / API: `src/driver/{options,main,serve}.sml`, `src/repl/{front,session}.sml`, `src/doc/docartifacts.sml`, `lib/compiler/api/{query,facts}.sml`, `tests/runner/cacheflags.sml`
  - Lexer / Syntax / Frontend: `lib/compiler/frontend/{token,lexer,ast,parser}.sml`, `lib/compiler/syntax/{ast,parser,incremental}.sml`
  - Elaboration / Kinded Unification / Lint: `lib/compiler/elab/{types,sourcety,unify,env,sigmatch,elaborate,astlint}.sml`
  - Core Evidence Lowering: `lib/compiler/core/{ty,translate}.sml`
  - Driver / Codecs / Incremental Units: `lib/compiler/driver/{basismanifest,deps,libraryindex,unitbasis,unitcache}.sml`, `tools/codecs/compiler.sml`
- **Default SML '97 invariance**: When `--experimental-records` is disabled (the default), all syntax (`{r with ...}`, `{r where ...}`, `r \ {...}`, `++`, `_ordHash`, `order type`) and polymorphic `#lab` are rejected or follow standard SML '97 semantics.

## 2. Pure-Library Relation Layer (`experiments/relation/v7_recext/`)
- `v7_rel_sig.sml` (`321` LOC) and `v7_rel.sml` (`1,555` LOC) implement `V7Rel` (`signature V7_REL`) without any compiler support for relations:
  - `V7Rel.key "id" ["id"] #id _ordHash`: zero manual `OrdHash` boilerplate for primitive, tuple, record, option, list, or ADT keys.
  - Relational algebra: `empty`, `singleton`, `fromList`, `toList`, `toSortedList`, `select`, `selectWithFds`, `project`, `extend` (with `{r with ...}`), `rename`, `update` (with `{r where ...}`), `union`, `difference`, `intersect`, `product`, `equijoinOn` (with `r1 ++ (r2 \ {k})`), `naturalJoin`, `thetaJoin`, `semijoin`, `antijoin`, `leftJoin`, `rightJoin`, `fullJoin`, `divide`, `groupBy` + `Agg` (`count`, `countDistinct`, `sumInt`, `sumReal`, `mean`, `minBy`, `maxBy`, `minReal`, `maxReal`, `variance`, `std`, `median`, `quantile`, `collect`).
  - Persistent `EagerAvl` (`OrdMapFn`) / `EagerHash` (16-way HAMT) / `LazyMemo` primary & secondary indexes, D6 `KeyConflict` / `NaNKey` / `upsert` / `insertWith` policies, runtime `FdSet` Darwen FD propagation & key-drop validation, Tier-2 `ordered` / `partitionBy` / `window` / `rolling` / `rollingRange` / `rank` / `lag` / `lead` / `cumsum` / `asofJoin`, DataFrame `pivot` / `melt` / `explode` / `describe` / `sample` / `dropDuplicates`, `Csv` / `JsonBridge` / `SqliteBridge` I/O, `TableFmt` / `RelReplPrinter.installPrinters`, and `ParityHarness.assertParity`.

## 3. Evidence-Inlining Measurements (`--count`)
Measured with `bin/runevm --count` under `bin/rune --experimental-records --lint=2`:

| Workload | `-O0` instructions | `-O2` instructions | `-O0` bytes / objects | `-O2` bytes / objects | Reduction |
|---|---|---|---|---|---|
| Smoke (`v7_smoke`: `#lab`, `with`, `where`, `\`, `++`, `_ordHash`, `PolyMod` sigmatch) | 2,867 | 1,638 | 12,080 B / 597 | 2,504 B / 125 | 1.75x instrs, 4.82x bytes |
| Microbench (2,000 rows: `{r with totalPay = ...}`, `List.map #salary`, `ListSort.sort` via `_ordHash` `#totalPay`) | 707,434 | 319,478 | 3,273,496 B / 141,389 | 842,904 B / 31,797 | 2.21x instrs, 3.88x bytes |
| Full `V7Tests` (53 assertions across RA, D6, FDs, Tier-2 windows/asofJoin, CSV/JSON/SQLite, ParityHarness) | 1,852,729 | 1,031,943 | 4,480,240 B / 159,194 | 1,377,880 B / 40,652 | 1.80x instrs, 3.25x bytes |

## 4. Strengths & Ergonomic Friction vs V1 & V6
- **Strengths vs V1**: Eliminates manual `OrdHash.*` witness composition (`_ordHash` synthesizes composite tuple/record/ADT dictionaries automatically), enables first-class `#lab` selectors without top-level flexibility errors, and enables concise row-polymorphic `{r with ...}`, `{r where ...}`, `r \ {k}`, `r1 ++ r2` transformations without writing out every untouched field.
- **Strengths vs V6**: Much simpler, general-purpose language extension with zero `TRelation` / `RelRt` coupling in the compiler AST/Mid/UnitBasis; record operations apply everywhere (configuration records, AST transforms, JSON rows), not only to relations.
- **Friction vs V6**:
  1. Functional dependencies, candidate-key checking across `project`, and attribute names (`"id"`, `"dept"`) remain runtime (`FdSet` + string lists in `V7Rel.spec`) rather than checked statically in types.
  2. Standard SML signatures (`sig ... end`) cannot spell `KPolyRec` or `_ordHash` constraints directly, so sealed functors/structures either wrap concrete/monomorphic specs or expose explicit `'k dict` / `'r -> 'k` arguments, whereas open `KPolyRec` / `_ordHash` polymorphism works cleanly in unsealed helpers and call-site closures.
  3. SML's value restriction applies normally to expansive `V7Rel.key ... #id _ordHash` bindings (requires separate `val` or unit-thunk `fun mkKey ()` when reused at distinct record row types).
