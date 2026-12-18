# Roadmap: Exploratory Design-Space Study for `lib/relation` — Relational Algebra, DataFrames, Functional Dependencies, Semiring K-Relations, WCOJ & SML '97 Extensions

Rune's sealed pure-SML library ecosystem now spans data structures
([lib/collections](../../../lib/collections/README.md)), JSON
([lib/json](../../../lib/json/README.md)), pretty-printing
([lib/pretty](../../../lib/pretty/README.md)), numerical statistics and linear
algebra ([lib/math](../../../lib/math/README.md)), calendars and time series
([calendar.md](calendar.md)), mathematical and statistical plotting
([plot.md](plot.md)), quantitative finance ([finance.md](finance.md)),
computational logic ([logic.md](logic.md)), arbitrary-precision exact
reals ([realinf.md](realinf.md)), and a from-scratch SQLite 3 database engine
([sqlite.md](sqlite.md)). What Rune does **not** yet have is a first-class
in-memory **relational algebra and DataFrame library (`lib/relation`)** bridging
clean mathematical relational theory with ergonomic, high-throughput tabular
data analysis (Pandas / Polars / DuckDB / R `dplyr` parity) and seamless
integration with `lib/calendar`, `lib/math`, `lib/plot`, `lib/sqlite`, and
`rune-repl`.

Crucially, **this roadmap is NOT the specification of the final `lib/relation`
library.** Instead, it is an **empirical, multi-variant design-space exploration
roadmap**: before committing Rune to a permanent public `lib/relation` API (or
to any permanent SML '97 language extension), we design, implement, verify, and
benchmark **seven purposeful core prototype archetypes (`V1`–`V7`)** — five pure
SML '97 library architectures plus **two opt-in compiler/elaborator extensions**
(`--experimental-relations` and `--experimental-records`) — followed by an
explicit **Phase 2 agent-synthesized hybrid milestone (`V8`/`V9`)**, all housed
in an isolated `experiments/relation/` workspace and evaluated head-to-head on
the same **12-workload corpus**, algebraic QuickCheck laws, differential
SQLite/NumPy oracles, negative compile-time safety matrix, and 100k–500k row
`-O2 --count` benchmarks:

- **Shared Mathematical & Evaluation Core (`experiments/relation/shared/`):**
  Canonical total ordering and hashing (`OrdHash`, IEEE-754 `totalOrder` for
  `real`), a reusable **Functional Dependency algebra engine** (`FdSet`:
  Armstrong axioms, $O(n)$ Beeri–Bernstein attribute closure, canonical cover,
  Darwen 1998 propagation across $\sigma/\pi/\bowtie/\text{extend}/\text{group}/\cup$,
  and bounded Lucchesi–Osborn minimal candidate-key synthesis), RFC 4180
  CSV/TSV codec with schema inference, JSON/NDJSON (`lib/json`) and SQLite
  (`lib/sqlite`) bridges, `Pretty.doc` tabular rendering (`lib/pretty`) +
  `rune-repl` pretty-printers, and a canonical cross-variant parity harness.
- **Five Pure SML '97 Library Archetypes (`V1`–`V5`):**
  1. **`V1` — Parametric Record Relations (`'r rel`):** Arbitrary SML '97 record
     and ADT rows, two-tier unordered set + explicit ordered/windowed layer,
     explicit multi-keysets with eager persistent vs. lazy memoized indexes.
  2. **`V2` — Extensible Typed-Column Witnesses (`'a col`):** Open column
     universe via generative `exn`-backed typed column witnesses with zero-box
     fast paths (`int vector`, Rune's native unboxed `RealVector`, packed
     `Word8Vector` bools/bitmaps, dict-encoded strings) PLUS arbitrary user SML
     types, full `FdSet` propagation, columnar layout, and DataFrame expression
     ergonomics.
  3. **`V3` — Closed-Universe Columnar Ordered-Bag DataFrame + Lazy Optimizer:**
     Arrow/Polars/DuckDB-inspired ordered-bag columnar frames over a closed
     unboxed column universe with validity bitmaps, vectorized expression DSL,
     optional 2-valued vs. 3-valued Kleene missing semantics, and a lazy
     relational-algebra query optimizer (predicate pushdown, projection pruning,
     filter fusion, join reordering).
  4. **`V4` — Functorized Static-Schema + Semiring $K$-Relations:**
     SML module-system static schema functors paired with Green–Karvounarakis–Tannen
     (PODS 2007) `KRelFn (K : SEMIRING)` instantiating `Bool` (strict sets),
     `Nat` (bags), `Z` (Z-sets / DBSP incremental view maintenance
     $\Delta(R \bowtie S)$), and provenance/tropical semirings.
  5. **`V5` — Worst-Case Optimal Join (WCOJ) / Leapfrog Triejoin & Relational Calculus:**
     Sorted multi-column trie relations implementing Veldhuizen (ICDT 2014)
     **Leapfrog Triejoin (LFTJ)** and Ngo–Porat–Ré–Rudra (PODS 2012) AGM-optimal
     cyclic multi-way joins (triangles, cliques, graph patterns) plus semi-naive
     Datalog fixpoint / transitive closure alongside full parity ops.
- **Two Opt-In Compiler/Elaborator Extensions (`V6`–`V7`, Zero New VM Opcodes):**
  6. **`V6` — Dedicated Relation Extension (`--experimental-relations`):**
     Opt-in `TRelation` type former (`{name : string, salary : real} relation`
     with optional static `key (...)` / `fd (...)` sets), dedicated relational
     syntax (`project`, `extend`, `rename`, `equijoin`, `naturalJoin`, `group`,
     `divide`), compile-time Darwen FD propagation inside `lib/compiler/elab/`,
     and compiler-synthesized structural `compare`/`hash` dictionaries lowering
     to a shared pure-SML runtime backend.
  7. **`V7` — General SML#-Style Polymorphic/Extensible Records + Derived Witnesses (`--experimental-records`):**
     Opt-in kinded record polymorphism generalizing Rune's `KFlex` (Ohori 1995),
     extensible record primitives (`#lab`, `{r with l = e}`, `r \ {l}`,
     disjoint merge `r1 ++ r2`, record update) compiled via Ohori-inspired typed
     witness/accessor-closure passing over Rune's existing `Tuple`/`Select` IR,
     plus compiler-derived structural `Ord`/`Hash` witnesses (`_ord`/`_hash`)
     powering a pure-library relation API with zero relation-specific syntax in
     the compiler.
- **Structured Agent Autonomy & Phase 2 Hybrid Synthesis (`V8`/`V9`):**
  The implementing agent is explicitly authorized — and expected — to refine
  variant internals, add targeted micro-ablations (e.g., eager vs. lazy vs. trie
  index tradeoffs), and synthesize **1–2 Phase 2 hybrid variants (`V8`/`V9`)**
  combining the empirically strongest discoveries from `V1`–`V7`, recording
  every hypothesis, observation, and pivot in an append-only Discovery Ledger
  (`experiments/relation/FINDINGS.md`).
- **Final Deliverable (`docs/plans/lib/relation-evaluation.md`):**
  An evidence-backed comparative report scoring all 7+ variants across **six**
  explicit dimensions — Usability/Ergonomics, Static Type Safety (10-case
  negative matrix), Algebraic & FD Cleanliness (QuickCheck laws), Performance &
  Memory (`-O2` + `--count` up to 500k rows), Maintainability/Compiler Cost, and
  **Database-Backed / Query-Pushdown Portability** (evaluating whether the
  *same* API can seamlessly back relations by `lib/sqlite` or external SQL/disk
  engines with real predicate/projection/join pushdown rather than full-table
  materialization) — culminating in a concrete architectural recommendation
  (including explicit keep/drop/promote verdicts for `--experimental-relations`
  and `--experimental-records`) to seed the subsequent production
  `docs/plans/lib/relation.md` roadmap.

Written on 2026-12-10 in the `relation_design_roadmap` worktree. All twelve
architectural decisions (`D1`–`D12`) were reviewed and approved during the
2026-12-10 `/grill-me` design interview.

What it rests on:

- **The codebase.** Direct inspection of Rune's SML '97 specification
  ([docs/language.md](../../language.md), [sml97-extensions.md](../sml97-extensions.md)),
  Basis unboxed sequence representations
  ([mono_real.sml](../../../lib/basis/mono_real.sml) — native VM unboxed
  `RealVector`/`RealArray`, [mono_array_fn.sml](../../../lib/basis/mono_array_fn.sml),
  [pack_real.sml](../../../lib/basis/pack_real.sml), 63-bit immediate `int`/`word`),
  compiler frontend, elaborator, IR, codecs, and option wiring
  ([types.sml](../../../lib/compiler/elab/types.sml),
  [witness.sml](../../../lib/compiler/elab/witness.sml),
  [ty.sml](../../../lib/compiler/core/ty.sml),
  [lambda.sml](../../../lib/compiler/core/lambda.sml),
  [libraryindex.sml](../../../lib/compiler/driver/libraryindex.sml),
  [unitcache.sml](../../../lib/compiler/driver/unitcache.sml),
  [options.sml](../../../src/driver/options.sml),
  [main.sml](../../../src/driver/main.sml),
  [front.sml](../../../src/repl/front.sml),
  [session.sml](../../../src/repl/session.sml),
  [compiler.sml](../../../tools/codecs/compiler.sml),
  [cacheflags.sml](../../../tests/runner/cacheflags.sml)),
  and existing libraries
  ([collections](../../../lib/collections/library.build),
  [pretty_sig.sml](../../../lib/pretty/pretty_sig.sml),
  [json_sig.sml](../../../lib/json/json_sig.sml),
  [sqlite_sig.sml](../../../lib/sqlite/sqlite_sig.sml),
  [calendar_series_sig.sml](../../../lib/calendar/calendar_series_sig.sml),
  [linalg_sig.sml](../../../lib/math/linalg_sig.sml),
  [plot_sig.sml](../../../lib/plot/plot_sig.sml),
  [real_inf_repl.sml](../../../lib/realinf/real_inf_repl.sml),
  [prop_sig.sml](../../../lib/test/property/prop_sig.sml)).
- **Academic literature & production prior art.** Codd (1970, 1972); Armstrong
  (1974); Lucchesi & Osborn (1978); Beeri & Bernstein (1979); Maier (1983);
  Abiteboul, Hull & Vianu (1995); Date & Darwen (*The Third Manifesto*, Darwen
  1998 *Algebra A* & FD propagation); Green, Karvounarakis & Tannen (PODS 2007,
  $K$-relations); McSherry et al. (CIDR 2013, Differential Dataflow); Budiu et
  al. (VLDB 2023, DBSP Z-sets); Atserias, Grohe & Marx (FOCS 2008, AGM bound);
  Ngo, Porat, Ré & Rudra (PODS 2012, WCOJ); Veldhuizen (ICDT 2014, Leapfrog
  Triejoin); Graefe (1994, Volcano); Boncz, Zukowski & Nes (CIDR 2005,
  MonetDB/X100); Neumann (VLDB 2011, HyPer); Raasveldt & Mühleisen (SIGMOD 2019,
  DuckDB); Rémy (POPL 1989); Cardelli & Mitchell (1991); Buneman et al. (1994,
  Nested Relational Calculus); Ohori (TOPLAS 1995, SML# polymorphic records);
  Yang (ICFP 1998); Kiselyov, Lämmel & Schupke (2004, HList); Leijen (2005);
  Cheney, Lindley & Wadler (ICFP 2013, T-LINQ); Wickham (2014, Tidy Data);
  McKinney (2010, Pandas); Vink (Polars); Apache Arrow; R `data.table`/`dplyr`;
  Julia `DataFrames.jl`; Haskell `Frames`/`Vinyl`/`Rel8`; OCaml `Typed_fields`.
- **Host differential reference oracles.** Rune's own sealed `lib/sqlite`
  engine PLUS live host-installed **Python 3.12.3** with **`sqlite3` 3.45.1**,
  **`numpy` 1.26.4**, and **`scipy` 1.11.4**.

---

## Critical Review of Draft & Prior-Art Survey

The initial draft proposed exploring the design space of `lib/relation` across
relational algebra, Pandas-like DataFrame convenience, idiomatic SML '97 APIs,
arbitrary vs. restricted column types, multi-key indexing, and functional
dependencies vs. keysets — and explicitly asked us to **read critically and
object where we disagree**.

### Five Critical Objections to Naive Approaches (and Adopted Resolutions)

1. **Objection 1 (Relational Algebra vs. DataFrames is a genuine mathematical
   clash, not just a surface API gap):**
   True relational algebra (Codd 1970; Date & Darwen *TTM*) operates on
   **unordered sets** with **2-valued logic** where idempotence ($R \cup R = R$),
   absorption, exact relational division, candidate keys, and functional
   dependencies hold unconditionally. Pandas, Polars, and R `data.frame` operate
   on **ordered bags** where row order and duplicates are meaningful, enabling
   `head`/`tail`, `lag`/`lead`, `rolling`, `cumsum`, `diff`, `asofJoin`, and
   `melt`. Bolting `lag` or `rollingMean` directly onto an unordered set breaks
   referential transparency (the result depends on arbitrary hash/tree traversal
   order!).
   - **Resolution (`D3`):** Reject any muddled hybrid that treats unordered sets
     as implicitly ordered. Instead, make the relational-first variants strictly
     **two-tier** (unordered set relations + an explicit `orderBy` / `Window`
     ordered tier for Pandas positional/window operations), pit them directly
     against a Polars-style **ordered-bag columnar variant (`V3`)**, and unify
     sets, bags, and incremental deltas algebraically in **Semiring $K$-relations
     (`V4`)**.
2. **Objection 2 (Cartesian exploration of 6 axes explodes into unusable
   boilerplate):**
   Crossing API typing style (5 options) $\times$ column universe (3) $\times$
   storage layout (3) $\times$ constraint/index model (4) $\times$ execution
   mode (2) yields 360 combinations. Building shallow toys of 20 combinations
   teaches far less than building **deep, complete, parity-tested** prototypes
   at the corners of the Pareto frontier.
   - **Resolution (`D1`, `D12`):** Select **7 carefully positioned core
     archetypes (`V1`–`V7`)** that isolate each fundamental tradeoff cleanly,
     add targeted micro-ablations (e.g., eager vs. lazy vs. trie indexing inside
     shared harnesses), and reserve **Phase 2 (`V8`/`V9`)** for agent-synthesized
     hybrids informed by measured data rather than upfront speculation.
3. **Objection 3 (Conflating Functional Dependencies / Keys with Physical
   Indexes):**
   The draft suggests using functional dependencies instead of an explicit
   keyset because FDs behave better under projection — which is mathematically
   sound (Darwen 1998: projecting $R(A,B,C)$ with key $\{A\}$ and FD $B \to C$
   onto $\{B, C\}$ drops $\{A\}$ yet still preserves $B \to C$, synthesizing
   candidate key $\{B\}$ automatically!). However, **logical integrity
   constraints** (FDs and candidate keys) and **physical access paths** (hash
   tables, sorted B-trees/AVL trees, multi-column tries — unique or non-unique,
   eager or lazy) are orthogonal concerns. Tying every implied FD to an eagerly
   maintained physical index would destroy write and memory performance, while
   dropping non-unique secondary indexes would hobble foreign-key range queries
   and `asofJoin`.
   - **Resolution (`D4`):** Decouple logical constraints from physical indexes.
     Build one reusable, mathematically complete `FdSet` algebra engine and
     compare it against explicit multi-keysets and constraint-free columnar
     frames; independently benchmark eager persistent multi-indexes, lazy
     memoized on-demand indexes, and sorted tries.
4. **Objection 4 ("Any SML '97 type in columns" vs. SML '97's type-system
   ceiling and Rune's VM representation):**
   Standard ML '97 lacks row polymorphism, type classes, GADTs, and type-level
   strings. You cannot write `{name : string, salary : real} relation` in pure
   SML '97 and have `project` compute `{name : string} relation` automatically,
   nor can a closed `datatype cell` hold user ADTs like `CivilDate.t` or
   `Rational.t`. Worse, naively storing boxed records in polymorphic arrays
   wastes memory and GC cycles compared to Rune's actual VM strengths:
   **63-bit immediate unboxed `int`/`word`**, **native VM unboxed `RealVector`/
   `RealArray`** (`lib/basis/mono_real.sml`), and **packed `Word8Vector` byte
   arrays**.
   - **Resolution (`D1`, `D5`, `D8`, `D9`):** Test the entire typing-vs-storage
     spectrum empirically: (a) pure SML parametric records (`V1`), (b) pure SML
     open extensible **`exn`-backed generative `'a col` witnesses with unboxed
     primitive fast paths** (`V2`), (c) pure SML closed unboxed columnar (`V3`),
     (d) pure SML functorized schemas (`V4`), (e) trie-indexed WCOJ (`V5`), AND
     head-to-head comparison against **both** opt-in compiler extensions:
     dedicated `TRelation` syntax (`V6`) and general SML# polymorphic records +
     derived witnesses (`V7`).
5. **Objection 5 (`pivot` and dynamic CSV ingestion break naive static-row
   dreams):**
   In Pandas/Polars, `pivot(index="date", columns="ticker", values="close")`
   invents column names from *runtime data values*. Static-record designs (`V1`,
   `V4`, `V6`, `V7`) cannot materialize unknown compile-time record labels from
   runtime strings without either fixing the pivot key set statically or
   pivoting into a map/nested column/dynamic frame. Ignoring dynamic-schema
   operations hides the single sharpest real-world drawback of static-row
   relational APIs.
   - **Resolution (`D7`, `D10`):** Make `pivot`/`melt` and unknown-schema CSV
     ingestion mandatory in the 12-workload corpus (`UC4`, `UC11`), forcing
     every static and dynamic variant to show its real ergonomic cost openly.

### Academic Literature & Production Prior-Art Survey

| Tradition | Representative Works / Systems | Core Ideas Relevant to Rune `lib/relation` | Strengths | Known Pitfalls / Lessons for Our Prototypes |
|---|---|---|---|---|
| **Relational Algebra & FD Theory** | Codd (1970, 1972); Armstrong (1974); Lucchesi & Osborn (1978); Beeri & Bernstein (1979); Maier (1983); Date & Darwen (*TTM* / Tutorial D / Darwen 1998 *Algebra A*) | Unordered set semantics; 2-valued logic; Armstrong axioms; $O(n)$ attribute closure $X^+$; canonical cover; Darwen FD propagation across $\sigma, \pi, \bowtie, \text{extend}, \text{group}$; candidate key synthesis; relational division | Exact equational laws (enable aggressive algebraic optimization & QuickCheck testing); clean key/FD propagation under projection | Projecting an FD cover $\mathcal{F}^+[S]$ can be exponential in worst-case column count unless bounded/pruned; lacks native row order for time-series/windows without an explicit ordered tier |
| **Semiring Provenance & Incremental Maintenance** | Green, Karvounarakis & Tannen (PODS 2007, $K$-relations); Koch et al. (DBToaster, VLDBJ 2014); McSherry et al. (Differential Dataflow, CIDR 2013); Budiu et al. (DBSP, VLDB 2023) | Parameterize tuple multiplicities over a commutative semiring $(K, 0, 1, +, \cdot)$: $\mathbb{B}$ = sets, $\mathbb{N}$ = bags, $\mathbb{Z}$ = Z-sets (signed deltas); bilinear join differentiation $\Delta(R \bowtie S) = \Delta R \bowtie S + R \bowtie \Delta S + \Delta R \bowtie \Delta S$ | One algebraic core subsumes sets, bags, lineage/provenance, and $O(|\Delta|)$ incremental view maintenance (IVM) | Negation / set difference / `distinct` are non-linear in Z-sets (require maintaining state or threshold operator $\text{distinct}(z) = \mathbf{1}_{z > 0}$); heavier API for simple ad-hoc scripts |
| **Worst-Case Optimal Joins (WCOJ) & Datalog** | Atserias, Grohe & Marx (FOCS 2008, AGM bound); Ngo, Porat, Ré & Rudra (PODS 2012); Veldhuizen (ICDT 2014, Leapfrog Triejoin); Freitag et al. (Umbra, VLDB 2020) | Multi-way variable-at-a-time join over sorted tries (`open`/`next`/`seek`/`up`); meets the AGM worst-case bound $O(N^{3/2})$ on triangle queries where every binary join plan hits $\Omega(N^2)$ | Orders-of-magnitude asymptotic win on cyclic graph/pattern queries and semi-naive recursive Datalog fixpoints | Requires compatible global attribute ordering (multiple trie orders for arbitrary query patterns increases memory); extra complexity for simple star/PK-FK joins |
| **Vectorized Columnar & Query Optimization** | Boncz, Zukowski & Nes (MonetDB/X100, CIDR 2005); Graefe (Volcano, 1994); Neumann (HyPer, VLDB 2011); Raasveldt & Mühleisen (DuckDB, SIGMOD 2019); Apache Arrow; Polars (Vink) | Column-major contiguous unboxed arrays + packed validity bitmaps + dictionary-encoded strings; lazy logical plan optimizer (predicate pushdown, projection pruning, join reordering, operator fusion) | Minimal GC pressure and cache-friendly tight loops (huge win on Rune's `RealVector`/`int vector`/`Word8Vector`); optimizer eliminates dead columns/rows before touching data | Closed primitive column universe excludes arbitrary user ADTs unless paired with an opaque/boxed escape hatch; dynamic column names delay type errors to runtime |
| **Production DataFrames** | Pandas (McKinney 2010); Polars (Vink); R `data.table` & `dplyr`/`tidyr` (Wickham 2014); Julia `DataFrames.jl`; DuckDB Relation API | Rich data-wrangling grammar (`groupBy`, `window`/`rolling`, `asofJoin`, `pivot`/`melt`, `explode`, `fillMissing`/`dropMissing`, `describe`); Polars expression trees (`col("a") * 2`) vs. Pandas index-aligned mutation | Unmatched ergonomics for exploratory data analysis, ETL, and time-series; Julia `DataFrames.jl` shows open host-language types can coexist with columnar vectors | Pandas' implicit row index alignment and silent float-upcasting for `NaN` integers are notorious bug sources; Polars/DuckDB drop implicit row indexes and use explicit `sort`/`over` |
| **ML / Functional Record & Query Type Systems** | Ohori (TOPLAS 1995, SML#); Rémy (POPL 1989); Cardelli & Mitchell (1991); Buneman et al. (1994, NRC); Yang (ICFP 1998); Kiselyov et al. (2004, HList); Leijen (2005); Cheney, Lindley & Wadler (ICFP 2013, T-LINQ); Haskell `Frames`/`Vinyl`/`Rel8`; OCaml `Typed_fields` | Kinded record polymorphism (`'a # {l : ty}`) + index/evidence passing (Ohori/SML#); row variables with absence constraints (Rémy/Leijen); extensible `exn`/type-rep witnesses in pure ML (Yang 1998); functor/lens schema witnesses | Catches column typos, type mismatches, and invalid joins at compile time; SML# preserves standard ML type inference without requiring type annotations on every call | Pure SML '97 encodings trade verbosity/inference cliffs for static safety; full compiler extensions increase compiler/codec/bootstrap complexity (`lib/compiler`, `tools/codecs`) |
| **Database-Backed Query Compilation & Pushdown** | Cheney, Lindley & Wadler (ICFP 2013, T-LINQ); Grust et al. (Ferry, SIGMOD 2009); Ohori & Ueno (SML# `_sql`, 2011); R `dbplyr`; Python `Ibis`; Haskell `Opaleye` / `Rel8`; Polars & DuckDB lazy SQL/Parquet backends | Reified expression trees / logical query plans (or compiler-quoted syntax) compile the *same* frontend relational API down to SQL (`WHERE`, `JOIN`, `GROUP BY`, `ORDER BY`, `LIMIT`) or out-of-core scans without pulling base tables into RAM | Enables one unified API across in-memory frames and `lib/sqlite` / remote SQL databases; avoids OOM on datasets larger than RAM; unlocks database indexes automatically | **Opaque host closures** (`fn r => ...` in `V1`/`V4`/`V7`) cannot be inspected for SQL pushdown — forcing either full materialization or a separate expression DSL / compiler quotation (`V2`/`V3`/`V6`, or hybrid SML# `_sql` style) |

---

## Status

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This exploratory roadmap ([relation-design.md](relation-design.md): critical review, prior-art survey, `D1`–`D12`, shared & variant specs, compiler extension specs for `V6`/`V7`, 12-workload corpus, rubric, `M0`–`M13` DAG) | `lib/sqlite`, `lib/calendar`, `lib/math`, `lib/plot`, `lib/realinf`, `lib/logic` | done 2026-12-10 |
| M1 | Shared lab foundations (`experiments/relation/shared/`): `OrdHash` (IEEE `totalOrder`), `FdSet` (Armstrong closure, canonical cover, Darwen propagation, candidate-key synthesis + QuickCheck laws), `Csv` (RFC 4180 + inference), `JsonBridge`, `SqliteBridge`, `TableFmt` (`Pretty.doc` + `rune-repl` printer), `ParityHarness`, and `FINDINGS.md` Discovery Ledger | M0 | pending |
| M2 | **`V1` — Pure SML '97 Parametric Record Relations** (`experiments/relation/v1_param/`): `'r rel`, two-tier set + explicit ordered/windowed layer, explicit multi-keysets, pluggable eager persistent AVL/hash vs. lazy memoized indexes, full RA + DataFrame parity API | M1 | pending |
| M3 | **`V2` — Pure SML '97 Extensible Typed-Column Witnesses** (`experiments/relation/v2_colwitness/`): generative `'a col` witnesses over `exn`-backed universal column store with zero-box `int`/`RealVector`/`Word8Vector` fast paths + arbitrary SML ADTs, columnar execution, full `FdSet` propagation, 2-valued & optional 3-valued missing ops | M1 | pending |
| M4 | **`V3` — Pure SML '97 Closed-Universe Columnar Ordered-Bag DataFrame + Lazy Optimizer** (`experiments/relation/v3_columnar/`): unboxed `int`/`Int64`/`RealVector`/packed-`bool`/dict-`string`/`CivilDate` columns + validity bitmaps, Polars-style expression DSL, lazy logical/physical optimizer (predicate pushdown, projection pruning, filter fusion, join ordering) | M1 | pending |
| M5 | **`V4` — Pure SML '97 Functorized Static-Schema + Semiring $K$-Relations** (`experiments/relation/v4_krel/`): functorized static schemas + `KRelFn (K : SEMIRING)` (`Bool` sets, `Nat` bags, `Z` Z-sets / DBSP incremental $\Delta$ operators, tropical/provenance semirings), full parity ops | M1 | pending |
| M6 | **`V5` — Pure SML '97 Worst-Case Optimal Join (WCOJ) / Leapfrog Triejoin** (`experiments/relation/v5_wcoj/`): sorted multi-column trie relations, Veldhuizen LFTJ multi-way cyclic join iterator, AGM-optimal triangle/clique queries, semi-naive Datalog fixpoint / transitive closure, plus full parity ops | M1 | pending |
| M7 | **`V6` — Opt-In Compiler Extension A (`--experimental-relations`)**: `TRelation` type with optional static `FdSet` (`key (...)` sugar), relational syntax, compile-time Darwen FD propagation, compiler-synthesized `compare`/`hash`, lowering to shared runtime backend (`experiments/relation/v6_relext/`), zero new VM opcodes, `make codecs`, `cacheflags.sml`, `docs/language.md`, 7-host `make boot` | M1 | pending |
| M8 | **`V7` — Opt-In Compiler Extension B (`--experimental-records`)**: SML#-style kinded polymorphic/extensible records (`#lab`, `{r with l = e}`, `r \ {l}`, `r1 ++ r2`, update) with Ohori-inspired typed witness-closure compilation + derived `Ord`/`Hash` witnesses (`_ord`/`_hash`), powering pure-library `experiments/relation/v7_recext/`, zero new VM opcodes, `make codecs`, `cacheflags.sml`, `docs/language.md`, 7-host `make boot` | M1 | pending |
| M9 | **12-Workload Cross-Variant Implementation & Parity Suite (`UC1`–`UC12`)** (`experiments/relation/usecases/`): all 12 workloads written cleanly in all 7 variants (including `UC5` `lib/calendar`+`lib/math`+`lib/plot` chart, `UC9` 10-case negative compile-time safety matrix, `UC11` `rune-repl` interactive transcripts) with automated cross-variant canonical equivalence | M2, M3, M4, M5, M6, M7, M8 | pending |
| M10 | **Algebraic Law QuickCheck Suite, Differential Oracles & 16 MiB Resilience** (`experiments/relation/verify/`): `lib/test/property` relational/FD/Z-set/WCOJ law suites across all 7 variants, differential checks vs. `lib/sqlite` + live Python `sqlite3` 3.45.1 & `numpy` 1.26.4 / `scipy` 1.11.4, and 16 MiB bounded-heap stress tests | M9 | pending |
| M11 | **Phase 1 Empirical Performance, Memory & Ergonomics Audit** (`experiments/relation/bench/`): `-O2` wall-clock + `--count` bytecode/allocation benchmarks (`B1`–`B12`) from 1k to 500k rows, index ablation (eager vs. lazy vs. trie), LOC/token/error-clarity metrics, and Phase 1 synthesis in `FINDINGS.md` | M10 | pending |
| M12 | **Phase 2 Agent-Initiated Synthesis & Hybrid Variants (`V8`, optional `V9`)** (`experiments/relation/v8_hybrid/`): autonomous design and implementation of 1–2 hybrid architectures synthesizing Phase 1's empirically winning ideas, verified against full `UC1`–`UC12` parity, QuickCheck laws, and `B1`–`B12` benchmarks | M11 | pending |
| M13 | **Final Comparative Evaluation Report & Production Recommendation** (`docs/plans/lib/relation-evaluation.md`): complete scored rubrics, tradeoff tables, keep/drop/promote verdict for `--experimental-relations` and `--experimental-records`, recommended architecture for production `docs/plans/lib/relation.md`, plus full `make boot`, `make check-codecs`, `make check-docs`, and `make check` sign-off | M12 | pending |

```mermaid
flowchart TD
  M0["M0: Exploratory Roadmap"]
  M1["M1: Shared Foundations (OrdHash, FdSet, Csv, TableFmt, Parity)"]
  M2["M2: V1 Parametric Records"]
  M3["M3: V2 Extensible Column Witnesses"]
  M4["M4: V3 Columnar Ordered-Bag + Lazy Opt"]
  M5["M5: V4 Functor Schema + Semiring K-Rel"]
  M6["M6: V5 WCOJ / Leapfrog Triejoin"]
  M7["M7: V6 --experimental-relations"]
  M8["M8: V7 --experimental-records"]
  M9["M9: 12-Workload Parity Corpus (UC1-UC12)"]
  M10["M10: QuickCheck Laws & SQLite/NumPy Oracles"]
  M11["M11: Phase 1 Benchmarks & Ergonomics Audit"]
  M12["M12: Phase 2 Agent-Synthesized Hybrid (V8/V9)"]
  M13["M13: Final Evaluation Report & Full Gate"]

  M0 --> M1
  M1 --> M2
  M1 --> M3
  M1 --> M4
  M1 --> M5
  M1 --> M6
  M1 --> M7
  M1 --> M8
  M2 --> M9
  M3 --> M9
  M4 --> M9
  M5 --> M9
  M6 --> M9
  M7 --> M9
  M8 --> M9
  M9 --> M10
  M10 --> M11
  M11 --> M12
  M12 --> M13
```

Parallelism in the DAG:

- Once `M1` seals the shared foundations (`OrdHash`, `FdSet`, `Csv`, `TableFmt`,
  `ParityHarness`), all five pure SML '97 library archetypes (`M2`–`M6`) are
  **100% mutually independent** and can be built in parallel.
- The two compiler extensions (`M7` and `M8`) touch overlapping compiler files
  (`lib/compiler/elab/{types,unify,elaborate,sigmatch,astlint}.sml`,
  `lib/compiler/frontend/{token,ast,parser}.sml`, `lib/compiler/core/translate.sml`,
  `tools/codecs/compiler.sml`) and should therefore be serialized (`M7` then
  `M8`, or merged cleanly in sequence), while running completely in parallel
  with `M2`–`M6`.
- Within `M9`, each variant's `UC1`–`UC12` implementations can be authored in
  parallel before running the cross-variant canonical equivalence gate.

---

## Architectural Decisions (D1–D12)

### `D1` — Dual-Track 7-Archetype Portfolio + Phase 2 Agent Synthesis

Rather than committing early to one point in the design space, this roadmap
implements **seven purposefully distinct core prototypes** plus **1–2 Phase 2
synthesized hybrids**, chosen so every major design axis is isolated and tested
under identical workloads:

| Variant | Track | Primary Typing & API Style | Column Universe | Core Semantics | Constraints & Indexes | Execution Model |
|---|---|---|---|---|---|---|
| **`V1`** | Pure SML '97 | Parametric records (`'r rel`) + `Key`/`Schema` combinators | Any SML '97 type | 2-tier (unordered set + explicit `Order`/`Window`) | Explicit multi-keysets; eager AVL/hash vs. lazy memoized | Eager row-oriented (persistent) |
| **`V2`** | Pure SML '97 | Generative `'a col` witnesses (`exn` universal store) + column expr DSL | **Open extensible** (unboxed fast paths + any SML ADT) | 2-tier (unordered set + explicit `Order`/`Window`) | **Full `FdSet`** (Darwen propagation) + lazy/explicit indexes | Eager columnar (unboxed fast paths) |
| **`V3`** | Pure SML '97 | Polars/DuckDB-style DataFrame + expression trees | Closed unboxed (`int`, `Int64`, `RealVector`, bitset `bool`, dict `string`, `CivilDate`) | **Ordered bag** (DataFrame-first, optional key uniqueness) | Optional hash/sort indexes; validity bitmaps | **Lazy relational-algebra optimizer** + vectorized columnar |
| **`V4`** | Pure SML '97 | Functorized `SCHEMA` + `KRelFn (K : SEMIRING)` | Any SML '97 type | **Semiring $K$-relations** (`Bool` set, `Nat` bag, `Z` Z-set/DBSP, tropical) | Primary/secondary keys + stateful delta tracking | Eager + **incremental $\Delta$-maintenance** |
| **`V5`** | Pure SML '97 | Multi-way relational calculus & trie-indexed relations | Any totally ordered SML type | Unordered set + semi-naive Datalog fixpoint | Multi-column sorted tries (multiple attribute orders) | **WCOJ / Leapfrog Triejoin** (AGM-optimal cyclic joins) |
| **`V6`** | Compiler Ext A | `--experimental-relations`: `TRelation` + dedicated RA syntax | Structural + `order type` / explicit `OrdHash` | 2-tier (unordered set + explicit `Order`/`Window`) | **Compile-time `FdSet`** (`key (...)` / `fd (...)` in type!) | Lowers to shared pure-SML backend (zero new opcodes) |
| **`V7`** | Compiler Ext B | `--experimental-records`: SML# polymorphic/extensible records + `_ord`/`_hash` | Any SML '97 type (derived `Ord`/`Hash` for structural types) | 2-tier (unordered set + explicit `Order`/`Window`) | Pure-library `FdSet`/multi-key API over polymorphic records | Ohori-inspired typed witness-closure lowering (zero new opcodes) |
| **`V8`/`V9`** | Phase 2 Hybrid | Synthesized by implementing agent from Phase 1 empirical findings | Best empirically verified model | Best empirically verified model | Best empirically verified model | Best empirically verified model |

### `D2` — Isolated `experiments/relation/` Workspace & Zero-Blast-Radius Compiler Gating

- **Workspace isolation:** All prototype code, use-case programs, verification
  suites, benchmarks, and the `FINDINGS.md` Discovery Ledger live under
  `experiments/relation/`. Nothing is added to `lib/relation/`,
  `docs/lib/README.md`, or `tests/runner/libhosts.sml` during this exploratory
  roadmap. All prototypes in `experiments/relation/` follow Rune's Rune-only
  library policy (compiled and executed by `bin/rune` on `bin/runevm`).
- **Compiler gating (`V6` and `V7`):** Both compiler extensions live behind
  strictly opt-in flags:
  - `--experimental-relations` (`V6`),
  - `--experimental-records` (`V7`).
  With both flags OFF (the default), `bin/rune` and `rune-repl` accept strictly
  Standard ML '97 identically to `HEAD`, produce identical bootstrap bytecode
  across all seven SML hosts (`make boot`), pass `make check-codecs`,
  `make check-docs`, `tests/runner/cacheflags.sml`, and the full `make check`
  suite. Both flags are cleanly documented as experimental rows in
  `docs/language.md` and wired into `UnitCache` and `LibraryIndex` keys so unit
  caches never collide between standard and experimental compilation modes.

### `D3` — Two-Tier Relational-First Core vs. Ordered-Bag DataFrame vs. Semiring Unification

To resolve the relational-algebra / DataFrame semantic clash rigorously:

1. **Two-tier relational-first model (`V1`, `V2`, `V5`, `V6`, `V7`):**
   - **Tier 1 (`rel`):** Strict finite **unordered set** of rows. Duplicate rows
     cannot exist; set union is idempotent ($R \cup R = R$), join is associative
     and commutative (up to schema isomorphism), relational division is exact,
     and keys/FDs are mathematically sound.
   - **Tier 2 (`ordered` / `window`):** Explicitly constructed by
     `orderBy : comparator -> rel -> ordered` (or `partitionBy ... orderBy ...`).
     All order-dependent Pandas operations (`head`, `tail`, `slice`, `rowNumber`,
     `rank`, `denseRank`, `lag`, `lead`, `cumsum`, `cummax`, `rolling`,
     `asofJoin`) take or establish an explicit total order, making determinism
     and referential transparency airtight.
2. **Ordered-bag DataFrame-first model (`V3`):**
   - Frames are **ordered sequences of rows** (multisets) with zero implicit
     deduplication on `select`/`project`/`unionAll` and explicit `distinct` /
     `dropDuplicates`, directly testing Polars/Pandas ergonomics and speed
     against the two-tier model.
3. **Semiring $K$-relation unification (`V4`):**
   - Parameterizes tuple weights over a commutative semiring $(K, 0, 1, +, \cdot)$
     (Green, Karvounarakis & Tannen PODS 2007), demonstrating in live code how
     `Bool` recovers sets, `Nat` recovers bags, `Z` (with additive inverses,
     DBSP VLDB 2023) recovers incremental view maintenance deltas, and
     `Tropical`/`Why` semirings recover shortest-path and lineage provenance.

### `D4` — Separation of Logical Constraints (`FdSet` / Keys) from Physical Indexes

Three distinct mechanisms are decoupled and benchmarked independently:

1. **Logical Functional Dependency Algebra (`experiments/relation/shared/fd_set.sml`):**
   Used by `V2` (runtime metadata), `V6` (compile-time type system!), and
   optionally `V7`. Represents a finite set of FDs $\mathcal{F} = \{X_i \to Y_i\}$
   over attribute names and implements:
   - $O(n)$ **Beeri–Bernstein attribute closure** $X^+_{\mathcal{F}}$ and
     implication test $\mathcal{F} \models X \to Y$,
   - **Canonical minimal cover** (singleton RHSs, extraneous LHS attribute
     elimination, redundant FD elimination),
   - **Darwen (1998) algebraic FD propagation** across every relational operator:
     - Selection $\sigma_p(R)$: preserves $\mathcal{F}$, plus adds $\emptyset \to \{A\}$
       for constant equalities $A = c$ and $\{A\} \leftrightarrow \{B\}$ for
       attribute equalities $A = B$;
     - Projection $\pi_S(R)$: computes projected FD cover
       $\mathcal{F}^+[S] = \{X \to Y \mid X, Y \subseteq S,\; Y \subseteq X^+_{\mathcal{F}}\}$
       (bounded by `maxFdAttrs` with sound conservative fallback when a schema
       has $> 24$ attributes to guarantee zero exponential blowup!);
     - Extension $\text{extend}(R, B = f(X))$: adds $X \to \{B\}$;
     - Rename $\rho_\pi(R)$: bijectively renames all LHS/RHS sets;
     - Join $R \bowtie S$: union $\mathcal{F}_R \cup \mathcal{F}_S$ (plus
       equijoin equalities $A \leftrightarrow B$);
     - Union $R \cup S$: sound intersection of closures
       $\{X \to (X^+_{\mathcal{F}_R} \cap X^+_{\mathcal{F}_S})\}$ (weakened to
       empty/key-intersection safely because union can introduce cross-source
       conflicts unless verified against data!);
     - Grouping $\gamma_{G, \text{aggs}}(R)$: $\mathcal{F}^+[G] \cup \{G \to \text{aggs}\}$;
     - Left/Right outer join: preserves preserved-side FDs; Full outer join
       weakens appropriately over nullable attributes.
   - **Bounded minimal candidate-key synthesis** (Lucchesi–Osborn 1978):
     automatically derives minimal candidate keys from $(U, \mathcal{F})$ and
     verifies BCNF / 3NF normal forms (`UC10`).
2. **Explicit Multi-Keysets (`V1`, `V4`):**
   Tracks a non-empty list of minimal candidate key projections without general
   non-key FDs — testing whether full FD machinery pays for its complexity in
   practice.
3. **Physical Access Paths (Orthogonal & Benchmarked via Ablation):**
   - **Eager persistent multi-indexes:** Persistent AVL ordered trees
     (`lib/collections` `OrdMapFn`) and persistent hash indexes updated on every
     mutation; supports both unique and non-unique secondary indexes and
     $O(\log n + k)$ range scans (`rangeLookup`, `asofJoin`).
   - **Lazy memoized on-demand indexes:** Immutable relation carries an
     internal, semantically invisible memo table (`index_cache ref`) that builds a
     hash or ordered index on first `lookup`/`rangeLookup`/`join` on a column
     set and reuses it on subsequent queries (zero upfront index cost on
     single-pass ETL pipelines!).
   - **Sorted multi-column tries (`V5`):** Column-ordered nested sorted vectors
     supporting $O(\log n)$ binary-search `seek` for Leapfrog Triejoin.

### `D5` — Column Type Universe & Exploitation of Rune's Actual VM Representation

Inspection of Rune's runtime and Basis (`lib/compiler/elab/types.sml`,
`lib/basis/mono_real.sml`, `lib/basis/word8vector.sml`) establishes four hard
performance facts that our prototypes directly exploit and measure:

1. `int` and `word` are **63-bit immediate unboxed values** -> `int vector` and
   `word vector` have zero per-element boxing and zero GC pointer chasing.
2. `RealVector.vector` and `RealArray.array` are **native VM unboxed arrays of
   64-bit IEEE doubles** (`RuneReals.reals`, `lib/basis/mono_real.sml`) -> zero
   heap boxing and zero GC scanning!
3. `Word8Vector.vector` / `Word8Array.array` are **native VM byte arrays** ->
   ideal for packed 1-bit-per-row validity bitmaps and packed boolean columns
   (8x smaller than `bool vector`!).
4. Arbitrary user SML '97 types (`CivilDate.t`, `Rational.t`, `RealInf.t`,
   user `datatype`s) live as ordinary tagged values in polymorphic `'a vector`
   or boxed rows.

To span the full column-universe axis in pure SML '97:

- **Closed unboxed universe (`V3`):** Fixed tagged `column` sum over unboxed
  `IntCol of int vector`, `Int64Col of Int64.int vector`,
  `RealCol of RealVector.vector`, `BoolCol of {len : int, bits : Word8Vector.vector}`,
  `StrCol of string vector` / `DictStrCol of {codes : int vector, dict : string vector}`,
  `DateCol of int vector` (`CivilDate.toRataDie`), plus optional `Word8Vector.vector`
  validity bitmap.
- **Open extensible universe with unboxed fast paths (`V2`):** Generative
  `'a col` tokens backed by a pure-SML '97 `exn`-based `Univ` / `ColStore`
  dispatch! Built-in primitive column constructors (`Col.int`, `Col.real`,
  `Col.bool`, `Col.string`, `Col.date`) secretly store unboxed `int vector` /
  `RealVector.vector` / packed `Word8Vector.vector` / dict-encoded strings
  under the hood, while `Col.custom : {name, ordHash, show} -> 'a col` accepts
  **any SML '97 type** (ADTs, `Rational.t`, `RealInf.t`, records, lists) with
  full type safety on `Col.get : 'a col * row -> 'a` and zero `_prim`!
- **Parametric SML '97 row types (`V1`, `V4`, `V5`, `V6`, `V7`):** Any SML '97
  type natively in any record field, with structural or explicit `OrdHash`
  required only for key/join/order/distinct columns (non-key payload columns may
  even hold non-`eqtype` values like `RealInf.t` or functions!).

### `D6` — Missing Values (`'a option` vs. Validity Bitmaps / Optional 3-Valued Ops) & `real` `totalOrder`

- **Relational-first variants (`V1`, `V4`, `V5`, `V6`, `V7`):** Strict 2-valued
  SML `'a option` (`NONE = NONE`, `NONE < SOME x`). Left/right/full outer joins
  wrap non-preserved columns in one explicit `'a option` layer (`'a option`
  becomes `'a option option`), avoiding SQL's lossy NULL flattening and 3-valued
  logic anomalies.
- **Columnar / DataFrame variants (`V2`, `V3`):** Arrow-style optional
  `Word8Vector.vector` validity bitmaps (zero allocation when all rows are valid),
  exposing **both** explicit 2-valued SML equality (`eqMissing`: `Null = Null`
  is `true`, matching Polars & `GROUP BY`/`DISTINCT`) and opt-in **3-valued
  Kleene SQL/Pandas predicates** (`eq3`: `Null = Null` is `Null`, propagating
  through `and3`/`or3`/`not3`) so `UC4` and `UC10` can contrast the ergonomics
  and bug rates of 2-valued vs. 3-valued missing data empirically!
- **Floating-point `real` keys & sorting (`OrdHash.realTotal`):** Uses canonical
  **IEEE-754 `totalOrder`** with signed-zero unification (`-0.0 = +0.0`,
  `~inf < finite < +inf < NaN`, all `NaN` payloads canonicalized equal and hashed
  identically) so hash tables, AVL trees, tries, `groupBy`, and `orderBy` NEVER
  violate reflexivity/transitivity or crash on messy real-world datasets — plus
  an opt-in `rejectNaN` constraint flag (`insertStrict`) for users who want
  `NaN` keys rejected with `NaNKey`!
- **Key conflict policy:** Inserting or unioning a row whose key already exists
  with an identical payload (when comparable) is an idempotent no-op (set
  semantics); inserting a colliding key with a differing payload raises
  `KeyConflict` by default, while `upsert` and `insertWith merge` provide
  explicit overwrite/combine semantics.

### `D7` — Full Pandas/Polars Parity Matrix, Shared I/O Bridges, REPL Printers & Ecosystem Examples

Every variant (`V1`–`V7`, plus `V8+`) implements the **complete parity matrix**
so comparison is strictly apples-to-apples (recording explicitly whenever a
variant requires extra boilerplate or a static workaround such as for `pivot`):

1. **Core Relational Algebra:** `empty`, `singleton`, `fromList`, `toList`,
   `size`, `isEmpty`, `member`, `lookup`, `rangeLookup`, `insert`, `upsert`,
   `insertWith`, `delete`, `update`, `select` ($\sigma$), `project` ($\pi$),
   `rename` ($\rho$), `extend`, `union`, `difference`, `intersect`, `product`,
   `equijoin`, `naturalJoin`, `thetaJoin`, `semijoin`, `antijoin`, `leftJoin`,
   `rightJoin`, `fullJoin`, `divide` ($\div$), `groupBy` + aggregates (`count`,
   `sum`, `mean`, `min`, `max`, `std`, `var`, `median`, `quantile`, `first`,
   `last`, `collect`, `the`, custom fold).
2. **Pandas/Polars Convenience Layer (native in `V3`; explicit ordered/windowed
   tier in `V1`/`V2`/`V4`/`V5`/`V6`/`V7`):** `orderBy`/`sortBy`, `head`/`tail`/
   `slice`, `distinct`/`dropDuplicates`, `fillMissing` (constant, forward-fill,
   backward-fill, group aggregate), `dropMissing`, `window` (`rowNumber`, `rank`,
   `denseRank`, `lag`, `lead`, `cumsum`, `cumprod`, `cummin`, `cummax`,
   `rolling` count-based and range-based `mean`/`sum`/`min`/`max`/`std`),
   `asofJoin` (backward/forward/nearest with configurable tolerance), `pivot`
   and `unpivot`/`melt`, `explode`/`unnest`, `describe` (summary statistics
   table via `lib/math`), `sample` (deterministic seeded via `lib/random`),
   `concat`/`vstack`/`hstack`.
3. **Shared I/O, Display & Ecosystem Integration:**
   - **RFC 4180 CSV/TSV** (`experiments/relation/shared/csv.sml`): streaming &
     whole-buffer reader/writer, delimiter/quote/escape options, missing-token
     list (`""`, `"NA"`, `"NULL"`, `"NaN"`), and automatic type inference.
   - **JSON / NDJSON** (`lib/json`), **SQLite 3** (`lib/sqlite`, bidirectional
     query/table export & import).
   - **`Pretty.doc` tables** (`lib/pretty`) showing schema, column types,
     keys/FDs, row/col counts, and width-budgeted Unicode/ASCII box tables, plus
     automatic **`Compiler.addPrettyPrinter` hooks** for `rune-repl` (following
     the exact pattern of [real_inf_repl.sml](../../../lib/realinf/real_inf_repl.sml)).
   - **End-to-end `lib/calendar` + `lib/math` + `lib/plot` workflow (`UC5`):**
     Financial tick/quote `asofJoin`, OHLCV resampling via `BusinessCalendar`,
     rolling volatility & drawdown windows, rendered directly to a chart via
     `Plot` / `PlotCalendar`.

### `D8` — Concrete Compiler Architecture for `V6` (`--experimental-relations`)

`V6` explores the ergonomic ceiling of baking relations directly into Rune's
type system and syntax, behind an opt-in `--experimental-relations` flag:

- **Type former in `lib/compiler/elab/types.sml`:**
  ```sml
  | TRelation of {fields : (string * ty) list,
                  fds : (string list * string list) list option}
  ```
  - Surface syntax:
    - Hidden constraints: `{name : string, salary : real} relation` (`fds = NONE`),
    - Exposed keys/FDs: `{name : string, salary : real, dept : string} relation key (name)` (desugars to `fd (name -> name, salary, dept)`) or `... relation fd (name -> salary, dept; dept -> manager)`.
  - `fields` are canonicalized by `labelCompare`; `fds` (when `SOME`) are
    canonicalized by `FdSet.canonicalCover` inside the elaborator!
  - Signature matching (`sigmatch.sml`) checks field equality and FD-closure
    entailment (`FdSet.impliesAll`, so a stronger implementation FD set matches
    a weaker signature FD set!).
- **Contextual relational syntax (`lib/compiler/frontend/{token,ast,parser}.sml`):**
  Enabled ONLY when `!Parser.experimentalRelations = true` (`key`, `fd`,
  `project`, `extend`, `rename`, `equijoin`, `naturalJoin`, `leftJoin`,
  `rightJoin`, `fullJoin`, `semijoin`, `antijoin`, `thetaJoin`, `divide`,
  `groupby` parsed as contextual forms so existing identifiers remain valid
  column names!).
  - Example:
    ```sml
    val emps : {id : int, name : string, dept : string, salary : real} relation key (id) =
      relation key (id) [
        {id = 1, name = "Ada", dept = "Eng", salary = 150.0},
        {id = 2, name = "Bea", dept = "Ops", salary = 130.0}
      ]
    val pay = project (extend emps {bonus = salary * 0.1}) {id, name, bonus}
    (* inferred type: {bonus : real, id : int, name : string} relation key (id) *)
    ```
  - **Compile-time Darwen FD propagation:** Every relational expression form
    invokes `FdSet` propagation directly during elaboration (`elaborate.sml`):
    dropping a key column in `project` automatically checks whether remaining
    FDs still synthesize a valid candidate key (or requires an explicit
    `key (...)` re-declaration if not, catching invalid key-dropping at compile
    time!).
- **Zero-opcode lowering (`lib/compiler/core/translate.sml`):**
  Every `TRelation` lowers to an ordinary runtime type of a shared pure-SML
  backend (`experiments/relation/v6_relext/rel_rt.sml`), with the compiler
  synthesizing monomorphized `compare : ty * ty -> order` and `hash : ty -> word`
  functions directly from the ground column types (using `OrdHash.realTotal` for
  `real`, structural recursion for records/tuples/lists/options/datatypes, and
  optional `order type T = cmp and h` declarations for abstract types!).
- **Compiler invariants checklist (`AGENTS.md`):**
  - `src/driver/options.sml`, `src/driver/main.sml`, `src/repl/{front,session}.sml`,
  - `lib/compiler/driver/{libraryindex,unitcache}.sml`,
  - `tests/runner/cacheflags.sml` (row for `--experimental-relations`),
  - `tools/codecs/compiler.sml` + `make codecs` (`make check-codecs`),
  - `lib/compiler/elab/{astlint,sourcety,witness}.sml`,
  - `docs/language.md` + `tests/lang/` tests (`make check-docs`),
  - 7-host identical bootstrap (`make boot`).

### `D9` — Concrete Compiler Architecture for `V7` (`--experimental-records`)

`V7` tests the opposite language-design hypothesis: *instead of baking relations
into the compiler, what if Rune adds **general-purpose SML# polymorphic and
extensible records + compiler-derived structural witnesses**, and `lib/relation`
stays an ordinary library?*

- **Kinded record polymorphism (`lib/compiler/elab/{types,unify}.sml`):**
  Behind `--experimental-records`, generalizes Rune's existing `KFlex` flexible
  record kind into **Ohori (1995) / SML# kinded polymorphic records**:
  - `KPolyRec of {fields : (string * ty) list, absent : string list}`: unlike
    SML '97 `KFlex` (which must resolve to a ground record before `topdec` ends),
    `KPolyRec` type variables CAN be generalized in `let`/`val`/`fun` schemes:
    `#salary : 'a # {salary : 'b} -> 'b`.
  - **Extensible record primitives:**
    - Polymorphic projection: `#lab : 'r # {lab : 'a} -> 'a`,
    - Polymorphic functional update: `{r where lab = e}` (`'r # {lab : 'a} * 'a -> 'r`),
    - Record extension (with absence constraint): `{r with lab = e}` (`'r \ {lab} * 'a -> 'r + {lab : 'a}`),
    - Record restriction: `r \ {l1, ..., lk}` (drops specified labels),
    - Disjoint record merge: `r1 ++ r2` (requires `dom(r1) ∩ dom(r2) = ∅`,
      producing the merged record!).
- **Compiler-derived structural witnesses (`KOrdHash` / `_ord` & `_hash`):**
  Adds a compiler-synthesized witness primitive `_ordHash : 'a ord_hash` (or
  type-directed `OrdHash` kind, analogous to SML's `eqtype` `''a` but covering
  `real` via `totalOrder`, `option`, `list`, records, tuples, and datatypes!) so
  library functions like `Rel.fromList`, `Rel.equijoin`, and `Rel.groupBy` never
  force callers to hand-write boilerplate comparator/hash tuples!
- **Zero-opcode Ohori-inspired compilation (`lib/compiler/core/translate.sml`):**
  Because Rune's `Lambda` IR (`lib/compiler/core/lambda.sml`) represents records
  as fixed-offset `Tuple` + static `Select (int, lexp)` (and `Ty` already
  supports polymorphic `Forall` dictionary fields from `rhc`!), polymorphic
  record functions compile with **zero new VM opcodes and zero layout changes
  to monomorphic SML records** via **evidence/accessor-closure passing**:
  - Each `KPolyRec` constraint passes a lightweight compiler-generated evidence
    record of static-offset operations (`{get_l : 'r -> 'a, upd_l : 'r * 'a -> 'r, ...}`
    or `{merge : 'r1 * 'r2 -> 'r3}`) synthesized at concrete call sites.
  - At `-O1`/`-O2`, Rune's existing middle end (`Simplify` / `Workers`) inlines
    known evidence closures at monomorphic call sites straight back down to
    direct `Select (i, r)` instructions!
  - Every `V7` compiler touchpoint obeys the exact same `make codecs`,
    `cacheflags.sml`, `AstLint`, `docs/language.md`, and 7-host `make boot`
    invariants as `V6`.

### `D10` — 12-Workload Corpus, Algebraic Laws, Differential Oracles & Scale Benchmarks

All 7+ variants are evaluated on **identical ground**:

- **12 End-to-End Workloads (`UC1`–`UC12`):** Covering classic RA & division,
  TPC-H analytical queries (`Q1`, `Q3`, `Q5`, `Q9`, `Q21`), OLTP keyed
  point/range lookups & persistent updates, Pandas messy ETL + `pivot`/`melt` +
  `explode`, `lib/calendar` + `lib/math` + `lib/plot` financial time-series
  `asofJoin`/OHLC/rolling charts, cyclic multi-way graph triangles/cliques +
  Datalog transitive closure, streaming IVM deltas, rich non-primitive SML ADT
  columns (`Rational.t`, `RealInf.t`, `CivilDate.t`, custom `datatype`s), a
  **10-case negative compile-time safety matrix**, FD/BCNF normalization
  pipelines, live `rune-repl` exploration transcripts, and SQLite interop +
  100k–500k row scale tests.
- **Three-Way Verification:**
  1. **Cross-variant canonical parity:** Every deterministic query across
     `UC1`–`UC12` serializes to a canonical sorted representation and MUST match
     identically across `V1`–`V7` (and `V8+`).
  2. **Property-based algebraic laws (`lib/test/property`):** Commutativity,
     associativity, idempotence, distributivity, selection/projection pushdown,
     division bounds, Armstrong/Darwen FD soundness (`verifyOnRows`), Z-set
     differentiation homomorphism, and WCOJ = binary-join equivalence.
  3. **External & Internal Differential Oracles:** Rune's `lib/sqlite` + host
     **Python `sqlite3` 3.45.1** (joins, grouping, windows, outer joins, NULL
     semantics) + host **Python `numpy` 1.26.4 / `scipy` 1.11.4** (`mean`,
     `std`, `median`, `quantile`, rolling stats, `describe`).
- **Performance & Memory Profiling:** `-O2` wall-clock timings AND
  `bin/runevm --count` (exact bytecode instruction counts + heap allocation
  bytes!) across `1k`, `10k`, `100k`, and `500k` rows, plus 16 MiB fixed-heap
  resilience checks.

### `D11` — Quantitative & Qualitative Comparative Rubric

Every variant (`V1`–`V7`, `V8+`) is scored transparently in
`docs/plans/lib/relation-evaluation.md` across **six** explicit dimensions
(both raw measurements and normalized 1–5 ratings, with NO hidden weights):

1. **API Usability & Ergonomics:** Total LOC and token count across `UC1`–`UC8`
   & `UC10`–`UC11`, boilerplate ratio vs. shortest variant, REPL keystrokes &
   ceremony (`UC11`), dynamic-schema grace (`pivot` + unknown CSV), and type
   error readability on `UC9`.
2. **Static Type & Schema Safety:** Exact pass count (`0/10` to `10/10`) on the
   `UC9` negative compile-time safety matrix (column typo, type mismatch,
   duplicate column, bad join key, dropped key without FD, incompatible union,
   etc.).
3. **Algebraic & Mathematical Cleanliness:** QuickCheck algebraic law pass rate,
   FD propagation completeness, 2-valued vs. 3-valued anomaly resistance, and
   cleanliness of set/bag/ordered/incremental boundaries.
4. **Measured Performance & Memory Footprint:** Geometric mean speedup/slowdown
   relative to `V1` baseline across `B1`–`B12` at 100k–500k rows (wall time,
   `--count` ops, bytes allocated, GC overhead, index build vs. lookup
   crossover curves).
5. **Maintainability & Ecosystem/Compiler Cost:** Engine implementation LOC,
   module complexity, compiler patch size & bootstrap/codec/maintenance tax
   (explicitly accounting for `V6`/`V7` compiler burden vs. pure-library
   variants), and ease of adding new operators or column types.
6. **Database-Backed & Query-Pushdown Portability (Bonus / High-Value Plus):**
   While `lib/relation` primarily targets in-memory relations, supporting
   **database-backed relations** (starting with Rune's own `lib/sqlite` and
   generalizing to remote SQL / out-of-core stores) behind the **exact same
   surface API** is a major strategic plus. Each variant is evaluated
   empirically (`UC12b`) on:
   - **API backend-agnosticism:** Can caller code swap an in-memory relation for
     a `lib/sqlite`-backed table without rewriting query expressions?
   - **Pushdown coverage (reified AST vs. opaque closures):** Which operations
     (`select`, `project`, `extend`, `equijoin`/`naturalJoin`, `groupBy`,
     `orderBy`, `limit`, `window`) can compile down to SQL executed inside the
     DB engine (returning only final result rows) versus forcing full-table
     materialization into SML memory because predicates/projections are opaque
     host closures (`V1`/`V4`/`V7` vs. `V2`/`V3`/`V5`/`V6`)?
   - **Hybrid fallback & streaming:** How gracefully does the API handle mixed
     queries (pushing SQL-expressible filters/joins to `lib/sqlite`, then
     streaming/evaluating arbitrary SML UDFs or custom ADT columns locally)?

### `D12` — Structured Agent Autonomy & Discovery Ledger Protocol

Because this roadmap explores open design territory where SML '97 type-inference
subtleties (value restriction, flexible record scoping, functor opacity) and
Rune VM/JIT allocation profiles only reveal themselves once real code runs:

- **Authorized mid-flight amendments:** During `M1`–`M11`, the implementing
  agent may refine variant APIs, swap internal data structures (e.g., open-addressing
  vs. persistent HAMT/AVL, dictionary encoding thresholds), add targeted
  micro-ablations, or add diagnostic workloads when empirical evidence warrants
  it.
- **Authorized Phase 2 synthesis (`M12`):** After `M11` completes Phase 1 data
  collection across `V1`–`V7`, the agent synthesizes **1–2 hybrid variants
  (`V8`, optional `V9`)** that combine the best-performing and most ergonomic
  ideas discovered in Phase 1 (for example: `V7` polymorphic records over `V2`
  unboxed columnar storage + `V3` lazy optimizer + `V4` Z-set deltas, OR a pure
  SML '97 hybrid combining `V2`'s `'a col` unboxed engine with `V3`'s lazy
  planner and `V5`'s WCOJ multi-way join!).
- **Immutable guardrails:**
  1. Every amendment, unexpected SML '97 cliff, performance surprise, or hybrid
     design decision MUST be logged in an append-only
     **`experiments/relation/FINDINGS.md`** Discovery Ledger using a uniform
     entry template (`ID`, `Date`, `Variant`, `Hypothesis`, `Empirical Evidence`,
     `Decision`, `Impact`).
  2. None of the 7 planned core archetypes (`V1`–`V7`) may be silently skipped;
     all 7 must run the complete `UC1`–`UC12` parity contract and `B1`–`B12`
     benchmarks (if a workload is structurally unsupported by a variant — e.g.,
     arbitrary custom ADTs in `V3` — that limitation is explicitly demonstrated
     and recorded as a hard data point!).
  3. Default `bin/rune` SML '97 semantics, 7-host `make boot`, `make check-codecs`,
     `make check-docs`, and `make check` MUST remain green at every milestone.

---

## Side-by-Side API Preview: One Canonical Query Across `V1`–`V7`

To make the ergonomic and type-safety tradeoffs concrete up front, here is the
**same analytical query** — *join `emps` with `depts` on `dept`, filter
`salary > 100.0`, add `bonus = salary * 0.1`, group by `region` computing
`count` and `totalPay = sum (salary + bonus)`, sort descending by `totalPay`* —
sketched across all seven archetypes:

### `V1` (Pure SML '97 — Parametric Records)

```sml
val res =
  V1.equijoin {
    leftKey = #dept, rightKey = #dept, keyOrd = OrdHash.string,
    combine = fn (e, d) => {id = #id e, region = #region d,
                            salary = #salary e, bonus = #salary e * 0.1},
    outKey = {name = "id", get = #id, ord = OrdHash.int}
  } (V1.select (fn e => #salary e > 100.0) emps, depts)
  |> V1.groupBy {
       by = #region, byOrd = OrdHash.string,
       agg = fn (reg, rows) => {
         region = reg,
         n = List.length rows,
         totalPay = List.foldl (fn (r, s) => s + #salary r + #bonus r) 0.0 rows
       },
       outKey = {name = "region", get = #region, ord = OrdHash.string}
     }
  |> V1.orderBy (OrdHash.descOn (#totalPay, OrdHash.realTotal))
```

*Hypothesis:* Arbitrary SML types and zero-magic record fields, but noisy
explicit `combine` + `outKey` boilerplate at every schema-changing step.

### `V2` (Pure SML '97 — Extensible Typed-Column Witnesses)

```sml
val cSalary = Col.real "salary"
val cBonus  = Col.real "bonus"
val cDept   = Col.string "dept"
val cRegion = Col.string "region"
val cCount  = Col.int "n"
val cTotal  = Col.real "totalPay"

val res =
  emps
  |> V2.select (Expr.gt (Expr.col cSalary, Expr.litReal 100.0))
  |> V2.naturalJoin depts
  |> V2.extend (cBonus, Expr.mul (Expr.col cSalary, Expr.litReal 0.1))
  |> V2.groupBy [Col.any cRegion] [
       Agg.count cCount,
       Agg.sumExpr cTotal (Expr.add (Expr.col cSalary, Expr.col cBonus))
     ]
  |> V2.orderBy [Order.desc (Col.any cTotal)]
```

*Hypothesis:* Dramatically cleaner DataFrame feel with unboxed `RealVector`
storage, open arbitrary SML ADT columns (`Col.custom`), and automatic `FdSet`
propagation — at the cost of column presence being checked at runtime rather
than statically!

### `V3` (Pure SML '97 — Closed-Universe Columnar Ordered-Bag + Lazy Optimizer)

```sml
val plan =
  V3.lazy emps
  |> V3.filter (E.col "salary" >~ E.real 100.0)
  |> V3.join {right = V3.lazy depts, on = ["dept"], how = V3.Inner}
  |> V3.withColumn ("bonus", E.col "salary" *~ E.real 0.1)
  |> V3.groupBy ["region"] [
       A.count "n",
       A.sum ("totalPay", E.col "salary" +~ E.col "bonus")
     ]
  |> V3.sort [("totalPay", V3.Desc)]
val res = V3.collect plan   (* optimizer pushes filter & prunes unused columns *)
```

*Hypothesis:* Highest raw throughput on analytical workloads and shortest
Polars-like syntax — at the cost of dynamic string column names, runtime type
errors, and inability to hold arbitrary user SML ADTs natively.

### `V4` (Pure SML '97 — Functorized Static-Schema + Semiring $K$-Relations)

```sml
(* Over ZSemiring (DBSP Z-sets), the exact same pipeline also maintains
   incremental deltas: dRes = ZRel.joinDelta (emps, dEmps, depts, dDepts) *)
structure ZRel = KRelFn (structure K = ZSemiring)
val joined =
  ZRel.equijoin {leftKey = #dept, rightKey = #dept, keyOrd = OrdHash.string,
                 combine = fn (e, d) => {id = #id e, region = #region d,
                                         pay = #salary e * 1.1},
                 outOrd = payOrd}
                (ZRel.filter (fn e => #salary e > 100.0) empsZ, deptsZ)
```

*Hypothesis:* Unbeatable $O(|\Delta|)$ win on streaming incremental view
maintenance (`UC7`) and mathematically unifies sets, bags, and provenance;
heavier ceremony for one-shot ad-hoc ETL.

### `V5` (Pure SML '97 — WCOJ / Leapfrog Triejoin)

```sml
(* Multi-way cyclic join without intermediate binary blowup (UC6):
   triangles(x, y, z) :- edge(x, y), edge(y, z), edge(z, x) *)
val tris =
  V5.wcoj {
    vars = ["x", "y", "z"],
    atoms = [
      V5.atom (edgesXY, ["x", "y"]),
      V5.atom (edgesYZ, ["y", "z"]),
      V5.atom (edgesZX, ["z", "x"])
    ]
  }
```

*Hypothesis:* Orders-of-magnitude asymptotic victory on cyclic multi-way graph
queries (`UC6`) and Datalog fixpoints; overhead of maintaining sorted tries for
multiple column permutations on general DataFrame ETL.

### `V6` (Compiler Extension A — `--experimental-relations`)

```sml
val res =
  let
    val high = select emps (fn r => #salary r > 100.0)
    val joined = naturalJoin (high, depts)
    val bonused = extend joined {bonus = salary * 0.1}
    val grouped = groupby bonused by {region} {
                    n = count,
                    totalPay = sum (salary + bonus)
                  }
  in
    Relation.orderBy (fn (a, b) => OrdHash.descReal (#totalPay a, #totalPay b)) grouped
  end
(* Inferred static type:
   {n : int, region : string, totalPay : real} ordered_rel  -- key (region) proved statically! *)
```

*Hypothesis:* Maximum static safety (`10/10` on `UC9`), compile-time FD/key
propagation, zero comparator boilerplate — at the cost of dedicated compiler
syntax, non-first-class special forms, and awkwardness on dynamic `pivot`.

### `V7` (Compiler Extension B — `--experimental-records`)

```sml
(* Pure library functions over SML#-style polymorphic/extensible records + _ordHash! *)
val res =
  emps
  |> Rel.select (fn r => #salary r > 100.0)
  |> Rel.equijoinOn (#dept, #dept) depts           (* disjoint merge r1 ++ (r2 \ {dept}) *)
  |> Rel.extend (fn r => {bonus = #salary r * 0.1}) (* {r with bonus = ...} *)
  |> Rel.groupBy #region (fn (reg, rs) => {
       region = reg,
       n = List.length rs,
       totalPay = List.foldl (fn (r, s) => s + #salary r + #bonus r) 0.0 rs
     })
  |> Rel.orderByDesc #totalPay
```

*Hypothesis:* Near-`V6` ergonomics and static column/type safety using ONLY
general-purpose SML language features (first-class polymorphic functions! works
for non-relational SML code too!) — testing whether losing static FD sets in the
type is a minor or major tradeoff vs. `V6`.

---

## Detailed Component Specifications

### 1. Shared Lab Foundations (`experiments/relation/shared/`)

All shared components are pure 7-bit ASCII Standard ML '97, built with `bin/rune`
over existing Rune libraries (`collections`, `pretty`, `json`, `sqlite`,
`calendar`, `math`, `random`, `digest`, `unicode`).

#### 1.1 `ORD_HASH` (`ord_hash_sig.sml`)

Provides total ordering + deterministic 64-bit mixing hash + equality
dictionaries for primitives, `real` (IEEE-754 `totalOrder` with `-0.0 = +0.0`
and canonical `NaN` ordered last), `option`, `list`, `vector`, tuples, and user
ADTs:

```sml
signature ORD_HASH =
sig
  type 'a t = {
    compare : 'a * 'a -> order,
    hash : 'a -> word,
    show : 'a -> string
  }

  val equal : 'a t -> 'a * 'a -> bool
  val unit : unit t
  val bool : bool t
  val int : int t
  val int64 : Int64.int t
  val word : word t
  val char : char t
  val string : string t
  val realTotal : real t            (* -0.0 = +0.0; canonical NaN > +inf *)
  val realStrict : real t           (* raises NaNKey on NaN *)
  val civilDate : CivilDate.t t
  val instant : DateTime.instant t
  val rational : Rational.t t

  exception NaNKey

  val option : 'a t -> 'a option t
  val list : 'a t -> 'a list t
  val pair : 'a t * 'b t -> ('a * 'b) t
  val triple : 'a t * 'b t * 'c t -> ('a * 'b * 'c) t
  val contramap : ('b -> 'a) * ('b -> string) -> 'a t -> 'b t
  val desc : 'a t -> 'a t
  val chain : ('a * 'a -> order) list -> ('a * 'a -> order)
end
```

#### 1.2 `FD_SET` (`fd_set_sig.sml`)

A complete, self-contained, QuickCheck-verified Functional Dependency engine
shared by `V2`, `V6`, and `V7` (and usable inside `lib/compiler/elab/` for `V6`!):

```sml
signature FD_SET =
sig
  type attr = string
  type attr_set                     (* canonical sorted deduplicated set *)
  type fd = {lhs : attr_set, rhs : attr_set}
  type t                            (* canonical FD set *)

  val maxExactProjectAttrs : int    (* 24: guarantees bounded projection cover *)

  val setFromList : attr list -> attr_set
  val setToList : attr_set -> attr list
  val setUnion : attr_set * attr_set -> attr_set
  val setInter : attr_set * attr_set -> attr_set
  val setDiff : attr_set * attr_set -> attr_set
  val setSubset : attr_set * attr_set -> bool
  val setEqual : attr_set * attr_set -> bool

  val empty : t
  val fromList : fd list -> t
  val toList : t -> fd list
  val fromKeys : {universe : attr_set, keys : attr_set list} -> t

  (* Beeri-Bernstein O(|F| + |U|) attribute closure X^+ under F *)
  val closure : t * attr_set -> attr_set
  val implies : t * fd -> bool
  val impliesAll : t * t -> bool
  val equivalent : t * t -> bool
  val canonicalCover : t -> t

  (* Candidate keys & normal-form checks *)
  val isSuperkey : {universe : attr_set, fds : t} * attr_set -> bool
  val candidateKeys : {universe : attr_set, fds : t, maxKeys : int} -> attr_set list
  val isBcnf : {universe : attr_set, fds : t} -> bool
  val is3nf : {universe : attr_set, fds : t} -> bool

  (* Darwen (1998) algebraic FD propagation *)
  datatype select_hint =
      ConstEq of attr               (* A = c  ==>  {} -> {A} *)
    | AttrEq of attr * attr         (* A = B  ==>  {A} <-> {B} *)

  val propagateSelect : t * select_hint list -> t
  val propagateProject : {universe : attr_set, keep : attr_set, fds : t} -> t
  val propagateExtend : {fds : t, deps : attr_set, newAttr : attr} -> t
  val propagateRename : {fds : t, mapping : (attr * attr) list} -> t
  val propagateJoin : {left : t, right : t, eqPairs : (attr * attr) list} -> t
  val propagateUnion : {universe : attr_set, left : t, right : t} -> t
  val propagateGroup : {universe : attr_set, by : attr_set, aggs : attr_set, fds : t} -> t
  val propagateLeftJoin : {left : t, leftAttrs : attr_set} -> t

  (* Empirical verification against actual rows (returns first counterexample pair) *)
  val verifyOnRows :
    {fds : t, get : 'r * attr -> string} -> 'r list -> (fd * 'r * 'r) option
end
```

#### 1.3 `CSV`, `JSON_BRIDGE`, `SQLITE_BRIDGE`, `TABLE_FMT` & `PARITY_HARNESS`

- **`Csv` (`csv_sig.sml`):** Strict RFC 4180 parser and serializer with
  configurable delimiter (`","`, `"\t"`), quote char, header presence, missing
  sentinels (`["", "NA", "NULL", "NaN"]`), streaming row iterator, and
  multi-pass schema inference (`Int -> Real -> CivilDate -> Bool -> String`,
  tracking nullability).
- **`TableFmt` (`table_fmt_sig.sml`):** Renders tabular previews via
  `lib/pretty` (`Pretty.doc`) with Unicode box-drawing and ASCII fallback,
  right-aligned numbers, faint `NULL`/`NONE` markers, schema + type + key/FD
  header banners, configurable `maxRows` / `maxCols` / `maxCellWidth`, plus a
  `Compiler.pretty` bridge for `rune-repl` automatic table display.
- **`ParityHarness` (`parity_harness.sml`):** Defines a canonical JSON/text
  table snapshot (`{columns, rows}` sorted lexicographically for unordered
  relations, order-preserved for ordered outputs, floating-point tolerances for
  aggregate rounding) so every variant's output on `UC1`–`UC12` is mechanically
  checked for exact equivalence against every other variant and against the
  SQLite/NumPy oracles.

---

### 2. Core Prototype Variant Specifications (`V1`–`V7`)

#### `V1` — Pure SML '97 Parametric Record Relations (`experiments/relation/v1_param/`)

- **Representation:**
  - `type 'r rel` holds a row store plus a non-empty list of named key/index
    descriptors (`key_spec`), parameterized over an **index policy**:
    `EagerAvl` (persistent AVL `OrdMapFn` maintained on every mutation),
    `EagerHash` (persistent hash-mapped trie / chained table), or
    `LazyMemo` (primary key maintained + secondary hash/AVL indexes built on
    first `lookup`/`rangeLookup`/`join` and memoized inside an immutable ref
    cell).
  - `type 'r ordered` is a distinct ordered sequence tier built via
    `orderBy : ('r * 'r -> order) -> 'r rel -> 'r ordered` (supporting `head`,
    `tail`, `slice`, `window`, `rolling`, `asofJoin`).
- **Key strengths to test:** Zero boxing into tagged cells, full SML record
  pattern matching (`#salary r`), arbitrary SML ADTs in any column (even
  non-`eqtype` payloads!), clean persistent snapshot sharing (`UC3`).
- **Expected pressure points:** Explicit `combine`/`project` lambdas and key
  descriptors at every schema-changing call; row-oriented memory layout may lag
  columnar scans (`V2`/`V3`) on wide analytical tables (`UC2`).

#### `V2` — Pure SML '97 Extensible Typed-Column Witnesses (`experiments/relation/v2_colwitness/`)

- **Representation:**
  - **Open extensible typed column handle:**
    ```sml
    type 'a col   (* carries name, unique generative stamp, exn pack/unpack prism,
                     optional unboxed fast-path tag, and 'a OrdHash.t *)
    ```
    Built-in constructors (`Col.int`, `Col.int64`, `Col.real`, `Col.bool`,
    `Col.string`, `Col.date`) use unboxed backing vectors (`int vector`,
    `RealVector.vector`, packed `Word8Vector.vector` bits, dict-encoded strings)
    plus an optional `Word8Vector.vector` validity bitmap. `Col.custom` stores
    any arbitrary SML '97 type (`Rational.t`, `RealInf.t`, user `datatype`s)
    inside a generative `exn` vector container — 100% pure SML '97, zero `_prim`,
    type-safe extraction (`Col.get (c, row) : 'a`), and zero closed-universe
    restrictions!
  - **Columnar table + `FdSet`:** `type t` stores `columns : any_col vector`,
    `nrows : int`, `fds : FdSet.t`, `indexes : index_cache ref` (lazy memoized
    hash/ordered indexes on column-id tuples), and optional `ordered` tier.
  - **Expression & Missing-Data Layer:** Composable typed expressions
    `'a expr` (`Expr.col`, `Expr.add`, `Expr.gt`, `Expr.map` lifting arbitrary
    SML functions!) supporting both 2-valued missing equality (`eqMissing`) and
    explicit 3-valued Kleene ops (`eq3`, `and3`, `or3`).
- **Key strengths to test:** Combines arbitrary SML '97 types + unboxed
  primitive columnar speed + full `FdSet` propagation + natural `pivot`/`melt`
  + Pandas-like ergonomics in 100% pure SML '97!
- **Expected pressure points:** Column existence in a specific relation is
  checked at runtime (`MissingColumn` / `DuplicateColumn`), not compile time
  (`UC9` will measure this gap directly against `V1`, `V4`, `V6`, `V7`!).

#### `V3` — Pure SML '97 Closed-Universe Columnar Ordered-Bag DataFrame + Lazy Optimizer (`experiments/relation/v3_columnar/`)

- **Representation:**
  - **Closed unboxed columnar storage:**
    ```sml
    datatype col_data =
        IntVec of int vector
      | Int64Vec of Int64.int vector
      | RealVec of RealVector.vector
      | BoolBits of {len : int, bits : Word8Vector.vector}
      | StrVec of string vector
      | DictStr of {codes : int vector, dict : string vector}
      | DateVec of int vector           (* CivilDate Rata Die *)
      | ListVec of col_data vector      (* nested list for explode/unnest *)
    type column = {name : string, data : col_data, validity : Word8Vector.vector option}
    ```
  - **Ordered-bag DataFrame semantics:** Row order is preserved natively;
    duplicates are allowed unless `distinct`/`dropDuplicates` or explicit
    uniqueness check is invoked.
  - **Lazy Logical & Physical Query Optimizer (`V3.plan`):**
    Builds a relational-algebra AST (`Scan`, `Filter`, `Project`, `WithCols`,
    `Join`, `GroupBy`, `Sort`, `Window`, `Limit`, `Union`, `Distinct`) and runs
    four optimization passes before vectorized execution:
    1. **Projection pruning** (dead-column elimination down to `Scan` — never
       materializing or copying unused columns!),
    2. **Predicate pushdown** (splitting conjuncts, pushing filters below joins
       and projections),
    3. **Filter & map fusion** (single-pass selection vector / bitmap masking),
    4. **Join strategy & order selection** (small-side hash build, cardinality
       estimation, sort-merge for sorted keys / `asofJoin`).
  - Exposes `explain : plan -> Pretty.doc` showing logical vs. optimized
    physical plans.
- **Key strengths to test:** Peak analytical scan/filter/join/aggregation
  throughput (`UC2`, `UC5`, `B1`–`B12`), minimal heap allocation (`--count`),
  and native Pandas/Polars DataFrame ergonomics (`UC4`, `UC11`).
- **Expected pressure points:** Cannot store arbitrary user SML ADTs (`UC8` —
  must serialize/encode or report explicit gap), string column names defer
  schema errors to runtime (`UC9`), bag semantics weaken set/FD laws (`UC10`).

#### `V4` — Pure SML '97 Functorized Static-Schema + Semiring $K$-Relations (`experiments/relation/v4_krel/`)

- **Representation:**
  - **Semiring abstraction (`SEMIRING`):**
    ```sml
    signature SEMIRING =
    sig
      type w
      val zero : w
      val one : w
      val isZero : w -> bool
      val add : w * w -> w
      val mul : w * w -> w
      val equal : w * w -> bool
      val show : w -> string
    end
    ```
    Shipped with four concrete semirings:
    - `BoolSemiring` (`bool`, `orelse`, `andalso`) — strict relational **sets**,
    - `NatSemiring` (`int`, `+`, `*`) — SQL/DataFrame **bags**,
    - `ZSemiring` (`int`, `+`, `*`, plus `neg`) — **DBSP Z-sets** supporting
      exact bilinear incremental differentiation (`joinDelta`, `selectDelta`,
      `projectDelta`, `groupSumDelta`, `distinctDelta`),
    - `WhySemiring` / `TropicalSemiring` — lineage provenance & min-plus cost
      semirings!
  - **Functorized static-schema module (`functor SchemaTableFn`)** + generic
    `functor KRelFn (structure K : SEMIRING)` storing persistent weighted maps
    `row -> K.w` (never storing zero weights) plus optional secondary key
    indexes.
- **Key strengths to test:** Algebraic unification of sets, bags, provenance,
  and $O(|\Delta|)$ incremental view maintenance (`UC7`); module-sealed schema
  safety at functor boundaries.
- **Expected pressure points:** Functor boilerplate on ad-hoc exploratory
  queries (`UC11`) and row-map overhead on huge bulk scans (`UC2`).

#### `V5` — Pure SML '97 Worst-Case Optimal Join (WCOJ) / Leapfrog Triejoin (`experiments/relation/v5_wcoj/`)

- **Representation:**
  - **Sorted multi-column trie (`TrieRel`):** Stores tuples as compact sorted
    nested tries (`val_vec : 'v vector`, `offsets : int vector` CSR-style flat
    levels!) supporting $O(1)$ `open`/`up` and $O(\log n)$ galloping/binary
    `seek` (Veldhuizen ICDT 2014). Can cache multiple attribute-order tries for
    a relation on demand.
  - **Leapfrog Join & Leapfrog Triejoin (`Lftj`):** Joins $k \ge 2$ sorted
    iterators in $O(\min |I_j| \cdot \log(\max |I_j| / \min |I_j|))$ time per
    variable level, achieving the AGM bound $O(|E|^{3/2})$ on triangles and
    $O(|E|^2)$ on 4-cliques where any binary join tree materializes
    $\Omega(|E|^2)$–$\Omega(|E|^3)$ intermediate paths!
  - **Semi-naive Datalog fixpoint engine:** Supports recursive rules (transitive
    closure, bill-of-materials, graph reachability) directly over `TrieRel`,
    plus full standard RA + DataFrame parity adapter.
- **Key strengths to test:** Dramatic asymptotic speedup on cyclic multi-way
  joins & recursive queries (`UC6`, `B7`); compact sorted CSR memory layout
  that also accelerates range queries and `asofJoin`.
- **Expected pressure points:** Sorting/trie-construction cost on single-pass
  unsorted ETL (`UC4`), and maintaining multiple trie orders under frequent
  OLTP point mutations (`UC3`).

#### `V6` — Compiler Extension A: `--experimental-relations` (`lib/compiler/` + `experiments/relation/v6_relext/`)

- **Compiler modifications (strictly gated by `!Options.experimentalRelations`):**
  1. **Lexer/Parser (`lib/compiler/frontend/{token,ast,parser}.sml`):**
     - Type syntax: `ty 'relation' ('key' '(' lab_list ')' | 'fd' '(' fd_list ')')?`
       (contextual keywords when flag is enabled).
     - Expression syntax: `relation [key/fd] [...]`, `project e {labs} [key/fd]`,
       `extend e {lab = exp, ...}`, `rename e {old = new, ...}`,
       `select e pred`, `equijoin e1 e2 on (l1 = r1, ...)`,
       `naturalJoin (e1, e2)`, `thetaJoin e1 e2 on pred`,
       `leftJoin`/`rightJoin`/`fullJoin`/`semijoin`/`antijoin`,
       `divide e1 by e2`, `groupby e by {labs} {agg, ...}`,
       plus `order type T = cmp and h` for custom abstract key types.
  2. **Types, Unification, SigMatch, Elaborator (`lib/compiler/elab/`):**
     - `TRelation of {fields : (string * ty) list, fds : (string list * string list) list option}`
       in `Types.ty` (and `SourceTy`, `AstLint`, `Witness`, `tools/codecs/compiler.sml`).
     - Embeds the pure-SML `FdSet` propagation kernel directly inside
       `lib/compiler/elab/` so `project`, `extend`, `rename`, `equijoin`,
       `naturalJoin`, `groupby`, and `union` compute and verify result schemas
       AND result FD/key sets **at compile time**!
     - Rejects `int relation`, unsolved flexible rows at schema-changing ops,
       duplicate labels, missing labels, incompatible join types, and
       key-dropping projections that leave no implied candidate key (unless an
       explicit valid `key (...)` is provided).
  3. **Translation (`lib/compiler/core/translate.sml`):**
     - Synthesizes structural `compare`/`hash` dictionaries for all ground key/join
       types (zero user boilerplate) and lowers every relational form to calls
       into the shared pure-SML runtime backend
       `experiments/relation/v6_relext/rel_rt.sml` (zero new VM opcodes!).
- **Key strengths to test:** Static schema + static FD/key propagation (`10/10`
  on `UC9`), concise domain syntax, zero dictionary boilerplate.
- **Expected pressure points:** Non-first-class special forms (cannot pass
  `project` to `map`), compiler/codec complexity tax, and friction on dynamic
  `pivot` / schema-unknown CSVs (`UC4`, `UC11`).

#### `V7` — Compiler Extension B: `--experimental-records` (`lib/compiler/` + `experiments/relation/v7_recext/`)

- **Compiler modifications (strictly gated by `!Options.experimentalRecords`):**
  1. **Kinded Polymorphic & Extensible Records (`lib/compiler/elab/{types,unify,sigmatch,elaborate}.sml`):**
     - Extends `Types.kind` with `KPolyRec of {fields : (string * ty) list, absent : string list}`
       (generalizable in `let`/`val`/`fun` schemes, unlike SML '97 `KFlex`!).
     - Adds four orthogonal record expressions (syntax active ONLY under
       `--experimental-records`):
       - Polymorphic `#lab` (generalizable!),
       - Record update `{r where lab = e}`,
       - Record extension `{r with lab = e}` (enforcing `lab ∉ dom(r)`),
       - Record restriction `r \ {l1, ..., lk}` and disjoint concatenation
         `r1 ++ r2` (enforcing `dom(r1) ∩ dom(r2) = ∅`).
  2. **Compiler-Derived Structural Witnesses (`_ordHash` / `KOrdHash`):**
     - Introduces an opt-in kinded primitive `_ordHash : 'a -> ...` (synthesizing
       `{compare, hash}` at concrete structural instantiations of `int`, `word`,
       `char`, `string`, `bool`, `real` via `totalOrder`, `option`, `list`,
       tuples, records, and datatypes — plus user overrides!).
  3. **Ohori-Inspired Witness-Closure Compilation (`lib/compiler/core/translate.sml`):**
     - Lowers polymorphic record abstractions by passing compiler-synthesized
       typed field-lens / merge evidence closures (`fn r => Select (i, r)`, etc.)
       over Rune's existing `Tuple`/`Select` IR (`lib/compiler/core/lambda.sml`),
       using **zero new VM opcodes** and leaving monomorphic record layout
       100% unchanged; Rune's middle end (`Simplify`/`Workers`) inlines known
       evidence at `-O1`/`-O2`!
  4. **Pure-Library Relation API (`experiments/relation/v7_recext/`):**
     - Written entirely as a library using `--experimental-records` — NO
       `TRelation` in the compiler! Functions like `Rel.select`, `Rel.extend`,
       `Rel.project`, `Rel.equijoin`, `Rel.groupBy` are ordinary first-class
       polymorphic SML values!
- **Key strengths to test:** Tests whether **general-purpose ML extensions**
  match `V6`'s ergonomics while keeping relations a first-class library AND
  benefiting all SML code in Rune (not just relations!).
- **Expected pressure points:** Complexity of `KPolyRec` unification with absence
  constraints + evidence-passing compilation; unlike `V6`, FD sets stay runtime
  metadata rather than compile-time type indices.

---

## The 12-Workload Evaluation Corpus (`UC1`–`UC12`)

Every workload below is implemented cleanly in **all 7 core variants (`V1`–`V7`)**
and in **Phase 2 hybrid variants (`V8`/`V9`)**, verified for identical canonical
output:

| ID | Workload Family | What It Exercises & Stress-Tests | Primary Discriminating Axes |
|---|---|---|---|
| **UC1** | **Classic Relational Algebra & Division (HR / Projects)** | `select`, `project` (key-preserving & key-dropping), `rename`, `extend`, `naturalJoin`, `semijoin`, `antijoin`, `union`/`diff`/`intersect`, exact relational `divide` ("employees working on ALL dept projects") | Algebraic fidelity, boilerplate per op, key/FD propagation |
| **UC2** | **TPC-H Analytical Subset (`Q1`, `Q3`, `Q5`, `Q9`, `Q21`)** | 1-table heavy aggregation (`Q1`), 3-way join + top-K (`Q3`), 6-table star/snowflake join (`Q5`), expression-heavy multi-join (`Q9`), `EXISTS`/`NOT EXISTS` semijoin/antijoin (`Q21`) | Join performance, columnar vs. row throughput, lazy optimizer (`V3`) vs. eager |
| **UC3** | **OLTP Keyed Lookups, Range Scans & Persistent Snapshots** | Primary & secondary key `lookup`, ordered `rangeLookup`, `insert`/`upsert`/`delete` with `KeyConflict` checks, branching persistent snapshots (structural sharing) | Multi-key indexing, eager AVL/hash vs. lazy memoized vs. trie, persistence |
| **UC4** | **Pandas Messy ETL, Reshaping & Missing Data** | Dirty RFC 4180 CSV ingest (missing values, `NaN`, duplicates), `dropDuplicates`, `fillMissing` (const / ffill / group-mean), `dropMissing`, `describe`, `pivot` (wide), `melt` (long), `explode` nested list column | Dynamic schema (`pivot`, unknown CSV), 2-valued vs. 3-valued missing ops, DataFrame ergonomics |
| **UC5** | **Financial & Calendar Time Series (`lib/calendar` + `lib/math` + `lib/plot`)** | Trade/quote backward `asofJoin` with 5ms tolerance, OHLCV resampling via `BusinessCalendar`, partitioned `window` (`lag`, returns, 20-day rolling volatility/SMA, max drawdown, `rank`), piped directly into `Plot`/`PlotCalendar` PNG/SVG output | Two-tier `Order`/`Window` vs. ordered-bag `V3`, Rune ecosystem interoperability |
| **UC6** | **Cyclic Multi-Way Graph Patterns & Datalog Fixpoint** | Triangle listing $E(x,y) \bowtie E(y,z) \bowtie E(z,x)$, 4-cliques, diamond queries on sparse/skewed graphs, plus recursive transitive closure / bill-of-materials | Binary join blowup vs. `V5` WCOJ / Leapfrog Triejoin AGM-optimal bound |
| **UC7** | **Streaming Incremental View Maintenance (IVM)** | Base tables (10k–100k rows) with 100 small delta batches (10–50 inserts/deletes each) maintaining a filtered join + `groupBy` view | Full recomputation vs. `V4` Z-set / DBSP $O(|\Delta|)$ incremental operators |
| **UC8** | **Rich Arbitrary SML '97 Domain Columns** | Columns holding `Rational.t` (`lib/rational`), `RealBall.t`/`RealInf.t` (`lib/realinf`, non-`eqtype`!), `CivilDate.t`, `Term.t` (`lib/logic`), and custom user `datatype credit_rating = AAA | AA | A | BBB | Junk` | Closed universe (`V3` limitation!) vs. open extensible (`V2`) vs. parametric (`V1`/`V4`/`V5`/`V6`/`V7`) |
| **UC9** | **10-Case Negative Compile-Time Safety & Refactoring Matrix** | Ten deliberate bugs: (1) misspelled column in `select`, (2) misspelled column in `project`, (3) type mismatch `int` vs `real` in predicate, (4) incompatible `equijoin` column types, (5) duplicate column in `extend`, (6) duplicate label in `product`, (7) incompatible schemas in `union`, (8) non-comparable payload used as key, (9) `project` dropping key without implied FD, (10) accessing a projected-away column downstream | Exact compile-time catch rate (`0/10`..`10/10`) and diagnostic clarity across all variants |
| **UC10** | **Functional Dependency Preservation & BCNF/3NF Pipeline** | Multi-FD schema (`zip -> city, state`, `dept, empId -> salary`, `course, room -> slot`), key-dropping projection synthesizing new candidate keys via `FdSet`, BCNF violation detection & lossless decomposition verification | Full `FdSet` (`V2`/`V6`) vs. explicit multi-keysets (`V1`/`V4`) vs. unindexed (`V3`) |
| **UC11** | **Interactive `rune-repl` Exploration Session** | Scripted `rune-repl` session loading CSV, inspecting `Pretty.doc` tables, `describe`, quick ad-hoc `select`/`groupBy`/`orderBy`, and REPL pretty-printer output | Interactive ceremony, keystrokes, REPL table readability |
| **UC12** | **SQLite Round-Trip, Database-Backed Pushdown Probe (`UC12b`) & Scale Stress** | **(a)** Bidirectional `lib/sqlite` import/export, 100k–500k row bulk scan/join/agg, and 16 MiB fixed-heap stress tests; **(b) Database-Backed Pushdown Probe:** wrap an on-disk 100k-row `lib/sqlite` database behind each variant's **own unmodified API** and run a selective filtered join + projection + `groupBy` + `orderBy` + `limit 10` query, measuring **actual rows fetched from SQLite** (`10` pushed-down rows vs. `100,000` materialized rows) and documenting how hybrid SQL + local SML UDF fallback behaves | Real-world interop, peak heap / GC footprint, **reified-plan SQL pushdown vs. opaque-closure full-table pull** |

---

## Benchmark Suite (`B1`–`B12`) & Verification Bar

### Quantitative Micro- and Macro-Benchmarks (`experiments/relation/bench/`)

Measured on `bin/rune` `-O2` running on `bin/runevm` (default tier-2 JIT) for
wall-clock latency AND `bin/runevm --count` for deterministic instruction and
allocated-byte counts, across scales `N ∈ {1_000, 10_000, 100_000, 500_000}`:

| ID | Benchmark | Primary Metric |
|---|---|---|
| **B1** | Bulk ingest & construction (row list & CSV -> relation) | rows/sec, bytes/row |
| **B2** | Narrow scan + filter + derived column (`10%` selectivity, 12-col wide table) | ms, bytes allocated (highlights columnar & projection pruning!) |
| **B3** | Keyed point `lookup` (10k probes into 100k-row table: primary & secondary key) | ns/lookup; **ablation: eager AVL vs. eager hash vs. lazy memoized vs. trie** |
| **B4** | Ordered `rangeLookup` (1k range queries returning ~50 rows each) | µs/query |
| **B5** | PK-FK 2-way `equijoin` (100k facts $\bowtie$ 10k dims) + 6-way TPC-H `Q5` | ms, peak heap |
| **B6** | High-cardinality & low-cardinality `groupBy` + 4 aggregates (`count`/`sum`/`mean`/`std`) | ms, bytes allocated |
| **B7** | Cyclic triangle join $E(x,y) \bowtie E(y,z) \bowtie E(z,x)$ on 5k–50k edges | ms (binary join vs. `V5` WCOJ LFTJ) |
| **B8** | Partitioned `window` (`lag`, 20-row rolling mean/std, `rank`) on 100k rows | ms |
| **B9** | Financial `asofJoin` (100k trades $\bowtie_{\text{asof}}$ 200k quotes) | ms |
| **B10** | Streaming IVM (100 batches $\times$ 20-row deltas on 50k-row join+group view) | ms/batch (`V4` Z-set vs. recompute) |
| **B11** | Persistent OLTP update burst (5k single-row `insert`/`upsert`/`delete` preserving snapshots) | µs/op, retained bytes |
| **B12** | Compiler extension overhead (`V6`/`V7` compile time & runtime vs. hand-written `V1`/`V2`) | compile ms, runtime ratio (tests middle-end inlining of `V7` evidence!) |

### Verification & Algebraic Property Bar

1. **`FdSet` QuickCheck Laws (`lib/test/property`):** Reflexivity, augmentation,
   transitivity, closure idempotence $(X^+)^+ = X^+$, canonical-cover equivalence
   $\mathcal{F} \equiv \text{canonicalCover}(\mathcal{F})$, candidate-key
   minimality, and empirical soundness of every Darwen propagation rule
   (`verifyOnRows` never finds a counterexample on random tables satisfying
   input FDs!).
2. **Relational Algebra QuickCheck Laws:** Set-union commutativity/associativity/
   idempotence, difference/intersection identities, selection commutativity and
   join pushdown $\sigma_p(R \bowtie S) = \sigma_p(R) \bowtie S$, projection
   composition, division bound $(R \div S) \times S \subseteq R$, Z-set delta
   homomorphism $\mathcal{I}(\Delta(R \bowtie S)) = (R + \Delta R) \bowtie (S + \Delta S) - (R \bowtie S)$,
   and WCOJ = binary-join exact equality.
3. **Differential Oracles:**
   - Rune's `lib/sqlite` + live host Python `sqlite3` 3.45.1 verify `UC1`,
     `UC2`, `UC4`, `UC5` (window functions), `UC6` (SQLite recursive CTEs), and
     `UC12`.
   - Live host Python `numpy` 1.26.4 / `scipy` 1.11.4 verify `mean`, `std`,
     `var`, `median`, `quantile`, rolling stats, and `describe` within strict
     ULP/relative tolerances.
4. **Repository Integrity Gates (mandatory on `M7`, `M8`, and `M13`):**
   - `make codecs && make check-codecs`,
   - `make boot` (all 7 SML host compilers + self-host produce byte-identical
     default bytecode!),
   - `make check-docs`,
   - `make check` (full Rune verification suite, including `cacheflags.sml`,
     `check-levels`, `check-units`, `test-repl`).

---

## Detailed Milestones (`M0`–`M13`)

### `M0` — Exploratory Design-Space Roadmap (`done 2026-12-10`)
- Deliver [docs/plans/lib/relation-design.md](relation-design.md) capturing the
  critical review, literature/production survey, `D1`–`D12`, side-by-side API
  previews, concrete component and compiler extension specs, 12-workload corpus,
  benchmark suite, evaluation rubric, and bounded autonomy protocol.

### `M1` — Shared Lab Foundations & Discovery Ledger (`experiments/relation/shared/`)
- **Files:** `ord_hash_sig.sml`, `ord_hash.sml`, `fd_set_sig.sml`, `fd_set.sml`,
  `csv_sig.sml`, `csv.sml`, `json_bridge.sml`, `sqlite_bridge.sml`,
  `table_fmt_sig.sml`, `table_fmt.sml`, `repl_printer.sml`,
  `parity_harness.sml`, `experiments/relation/FINDINGS.md` (initialized with
  baseline hypotheses `H1`–`H7`).
- **Acceptance:** Unit & QuickCheck (`lib/test/property`) tests pass for
  `OrdHash` (including IEEE `totalOrder` `-0.0`/`NaN` laws), `FdSet` (all
  Armstrong axioms, canonical cover, Darwen propagation, BCNF/3NF, candidate
  keys), `Csv` (RFC 4180 edge cases, quotes, CRLF, missing values, schema
  inference), `TableFmt` (Unicode/ASCII truncation & width tests), and
  `SqliteBridge` round-trips.

### `M2` — `V1`: Pure SML '97 Parametric Record Relations (`experiments/relation/v1_param/`)
- **Deliverables:** `'r rel` + `'r ordered` two-tier implementation, explicit
  multi-keysets, pluggable `EagerAvl` / `EagerHash` / `LazyMemo` index engines,
  full RA + DataFrame parity surface (`orderBy`, `window`, `rolling`,
  `asofJoin`, static-schema `pivot`/`melt`, `explode`, `describe`, `sample`),
  unit tests, and `FINDINGS.md` entries on SML '97 ergonomics/boilerplate.
- **Acceptance:** Passes `V1` unit suite and `V1` algebraic QuickCheck laws.

### `M3` — `V2`: Pure SML '97 Extensible Typed-Column Witnesses (`experiments/relation/v2_colwitness/`)
- **Deliverables:** Generative `'a col` handles (`exn`-backed universal column
  store with zero-box `int`/`RealVector`/`Word8Vector`/dict-string fast paths +
  `Col.custom` arbitrary SML ADTs), columnar execution, full `FdSet` propagation
  on every operator, lazy memoized multi-column indexes, typed expression DSL
  with both 2-valued and optional 3-valued Kleene missing ops, full parity
  surface including dynamic `pivot`/`melt`, and `FINDINGS.md` entries.
- **Acceptance:** Passes `V2` unit suite, `FdSet` runtime propagation soundness
  checks, arbitrary-ADT column tests (`Rational.t`, `RealInf.t`, user ADTs), and
  QuickCheck laws.

### `M4` — `V3`: Pure SML '97 Closed-Universe Columnar Ordered-Bag + Lazy Optimizer (`experiments/relation/v3_columnar/`)
- **Deliverables:** Closed unboxed `col_data` + packed `Word8Vector` validity
  bitmaps + dictionary-encoded strings, ordered-bag DataFrame engine, Polars-like
  expression DSL, lazy logical/physical optimizer (projection pruning, predicate
  pushdown, filter fusion, join ordering + `explain : plan -> Pretty.doc`), full
  parity surface, and `FINDINGS.md` entries comparing optimizer plan rewrites.
- **Acceptance:** Passes `V3` unit suite, verifies optimizer equivalence
  (`collect (optimize plan) == collect (unoptimized plan)` via QuickCheck!), and
  proves projection pruning avoids reading dead columns.

### `M5` — `V4`: Pure SML '97 Functorized Static-Schema + Semiring $K$-Relations (`experiments/relation/v4_krel/`)
- **Deliverables:** `SEMIRING`, `BoolSemiring`, `NatSemiring`, `ZSemiring`
  (DBSP), `TropicalSemiring`, `WhySemiring`, `KRelFn`, DBSP incremental
  operators (`selectDelta`, `projectDelta`, `joinDelta`, `groupSumDelta`,
  `distinctDelta`), functorized static-schema wrapper, full parity surface, and
  `FINDINGS.md` entries.
- **Acceptance:** QuickCheck verifies Z-set incremental homomorphism against
  full recomputation across randomized insert/delete batches, plus `Bool`/`Nat`/
  `Tropical` algebraic laws.

### `M6` — `V5`: Pure SML '97 WCOJ / Leapfrog Triejoin & Datalog Fixpoint (`experiments/relation/v5_wcoj/`)
- **Deliverables:** CSR-flat sorted multi-column `TrieRel` with on-demand
  attribute-order caching, Veldhuizen Leapfrog Triejoin (`Lftj`) multi-way
  cyclic join engine, semi-naive recursive Datalog fixpoint (transitive closure,
  bill-of-materials), full parity adapter, and `FINDINGS.md` entries.
- **Acceptance:** QuickCheck verifies `wcoj` equals nested binary equijoins on
  arbitrary cyclic graphs (triangles, 4-cliques, diamonds, self-loops), and
  verifies sub-quadratic scaling on sparse triangle graphs where binary joins
  explode.

### `M7` — `V6`: Opt-In Compiler Extension A (`--experimental-relations`)
- **Deliverables:** Gated parser, AST, `TRelation` type with optional static
  `FdSet` (`key (...)` / `fd (...)`), compile-time Darwen FD propagation inside
  `lib/compiler/elab/`, `sigmatch` FD-entailment matching, compiler-synthesized
  `compare`/`hash` dictionaries in `translate.sml`, pure-SML runtime backend in
  `experiments/relation/v6_relext/`, `make codecs`, `cacheflags.sml`,
  `docs/language.md` experimental rows, `tests/lang/` & `tests/errors/` tests,
  REPL support (`rune-repl --experimental-relations`), and `FINDINGS.md` entries
  accounting exact compiler LOC & maintenance surface.
- **Acceptance:** `make boot` (all 7 hosts identical!), `make check-codecs`,
  `make check-docs`, `tests/runner/cacheflags.sml`, and `make check` ALL pass
  with default SML '97 completely untouched; `--experimental-relations` compiles
  and runs full `V6` suite cleanly.

### `M8` — `V7`: Opt-In Compiler Extension B (`--experimental-records`)
- **Deliverables:** Gated `KPolyRec` kinded polymorphic/extensible records
  (`#lab`, `{r where l = e}`, `{r with l = e}`, `r \ {ls}`, `r1 ++ r2`) and
  derived structural `_ordHash` witnesses in `lib/compiler/{frontend,elab,core}`,
  Ohori-inspired typed witness-closure lowering over `Tuple`/`Select` (zero new
  VM opcodes!), pure-library `experiments/relation/v7_recext/` built on top of
  `--experimental-records`, `make codecs`, `cacheflags.sml`, `docs/language.md`,
  `tests/lang/` & `tests/errors/` tests, REPL support, and `FINDINGS.md` entries
  accounting exact compiler LOC & middle-end inlining behavior (`-O0` vs `-O2`).
- **Acceptance:** `make boot` (all 7 hosts identical!), `make check-codecs`,
  `make check-docs`, `make check` ALL pass; `--experimental-records` passes
  `AstLint` and `LambdaLint` at every `--fuel` and `-O0`/`-O2` (`check-levels`).

### `M9` — 12-Workload Cross-Variant Parity Suite (`UC1`–`UC12`)
- **Deliverables:** Complete implementations of `UC1`–`UC12` across all 7
  variants (`experiments/relation/usecases/`), automated cross-variant canonical
  parity runner, `UC5` end-to-end financial `Plot`/`PlotCalendar` chart script,
  `UC9` automated 10-case negative compile-time safety harness recording exact
  compile-vs-runtime verdicts and raw compiler/runtime diagnostics for every
  variant, `UC11` scripted `rune-repl` session transcripts, and **`UC12b`
  database-backed `lib/sqlite` pushdown probes** recording rows fetched across
  the SQLite boundary vs. full-table materialization for each variant.
- **Acceptance:** 100% canonical output parity across all 7 variants on every
  supported workload (explicitly recording any genuine design-space limitation
  such as `V3` on `UC8` custom ADTs, or closure-based variants pulling full
  tables on `UC12b`).

### `M10` — Algebraic QuickCheck Laws, Differential Oracles & 16 MiB Resilience
- **Deliverables:** Unified `lib/test/property` law runner across `V1`–`V7`,
  differential test script comparing `UC1`/`UC2`/`UC4`/`UC5`/`UC6`/`UC12`
  against both Rune's `lib/sqlite` and host Python `sqlite3` 3.45.1 + `numpy`
  1.26.4 / `scipy` 1.11.4, and 16 MiB fixed-heap bounded-memory verification.
- **Acceptance:** Zero unexplained discrepancies against SQLite/NumPy oracles,
  100% QuickCheck law pass rate (with explicit documentation of where `V3`
  ordered bags intentionally differ from set laws), and clean 16 MiB heap runs.

### `M11` — Phase 1 Empirical Performance, Memory & Ergonomics Audit
- **Deliverables:** Complete `B1`–`B12` benchmark harness running `-O2`
  wall-clock and `--count` instruction/allocation profiles from 1k to 500k rows
  across `V1`–`V7`, index-policy ablation (`EagerAvl` vs. `EagerHash` vs.
  `LazyMemo` vs. `TrieRel`), automated LOC/token/boilerplate counters on
  `UC1`–`UC12`, and a structured Phase 1 Synthesis section in `FINDINGS.md`
  identifying dominant winners, surprise bottlenecks, and concrete hypotheses
  for Phase 2 hybridization.
- **Acceptance:** Reproducible benchmark CSV/Markdown tables committed under
  `experiments/relation/bench/results/` and clear Phase 2 synthesis rationale in
  `FINDINGS.md`.

### `M12` — Phase 2 Agent-Initiated Synthesis & Hybrid Variants (`V8`, optional `V9`)
- **Deliverables:** Guided by `M11`'s empirical evidence, the implementing agent
  autonomously designs and implements **1–2 hybrid variants** under
  `experiments/relation/v8_hybrid/` (and optionally `v9_hybrid/`), combining
  the highest-leverage winning traits from Phase 1 — including evaluating
  whether a unified API can simultaneously deliver fast unboxed in-memory
  execution AND real `lib/sqlite` query pushdown (for instance: a pure-SML
  hybrid marrying `V2`'s extensible unboxed `'a col` + `FdSet` with `V3`'s lazy
  optimizer & SQL pushdown backend + `V5`'s WCOJ join operator, AND/OR a
  language-assisted hybrid pairing `V7`'s polymorphic records with a reified
  query/columnar backend).
- **Acceptance:** `V8` (and `V9`, if built) passes the complete `UC1`–`UC12`
  parity suite (including `UC12b` database-backed pushdown), QuickCheck
  algebraic laws, differential oracles, and `B1`–`B12` benchmarks head-to-head
  against `V1`–`V7`, with full rationale logged in `FINDINGS.md`.

### `M13` — Final Comparative Evaluation Report & Production Handoff
- **Deliverables:**
  1. **`docs/plans/lib/relation-evaluation.md`:** Publication-grade comparative
     study presenting:
     - Executive recommendation for the production `lib/relation` architecture
       (exact API layer, storage engine, FD/indexing strategy, missing-data
       policy, DataFrame/ordered tier, and whether/how it supports pluggable
       database-backed relations with query pushdown),
     - Explicit **Keep / Promote / Defer / Drop** verdict for BOTH compiler
       extensions (`--experimental-relations` and `--experimental-records`)
       backed by `UC9` safety data, `UC1`–`UC11` ergonomics metrics, `UC12b`
       DB-pushdown capabilities, `B12` compile/runtime numbers, and compiler
       maintenance LOC,
     - Complete quantitative scorecards (all **6** rubric dimensions across
       `V1`–`V7` + `V8`/`V9`), `UC9` diagnostic excerpts, `UC12b` SQLite
       pushdown row-count comparisons, `B1`–`B12` performance/allocation tables,
       and key lessons distilled from `FINDINGS.md`,
     - Clean outline & open decisions ready to seed the follow-up production
       roadmap `docs/plans/lib/relation.md`.
  2. **Final Repository Gate:** Full `make boot`, `make check-codecs`,
     `make check-docs`, and `make check` passing cleanly, plus `## Outcome`
     appended to this roadmap summarizing every completed milestone.
- **Acceptance:** All automated checks green and evaluation report complete,
  self-contained, and backed by reproducible committed measurements.

---

## Outcome

Completed `M1`--`M13` across all seven Phase 1 core archetypes (`V1`--`V7`),
two Phase 2 synthesized hybrids (`V8`, `V9`), the 12-workload parity corpus
(`UC1`--`UC12b`), 44 QuickCheck algebraic law suites, 225 Python
`sqlite3`/`numpy`/`scipy` differential oracle checks, 16 MiB bounded-heap
stress verification, and 24 `B1`--`B11` `-O2` + `--count` benchmark
configurations plus `B12` compile/`-O0`/`-O2` checks.

- **Comparative Evaluation Report:** [relation-evaluation.md](relation-evaluation.md)
- **Discovery Ledger:** [experiments/relation/FINDINGS.md](../../../experiments/relation/FINDINGS.md)
- **Benchmark & Parity Artifacts:**
  [bench_summary.md](../../../experiments/relation/bench/results/bench_summary.md),
  [parity_summary.md](../../../experiments/relation/usecases/out/parity_summary.md),
  [uc09_matrix.md](../../../experiments/relation/usecases/out/uc09_matrix.md),
  [uc11_transcripts.md](../../../experiments/relation/usecases/out/uc11_transcripts.md),
  [uc12b_summary.md](../../../experiments/relation/usecases/out/uc12b_summary.md),
  [diff_oracle_report.md](../../../experiments/relation/verify/out/diff_oracle_report.md),
  [heap16_report.md](../../../experiments/relation/verify/out/heap16_report.md)

### Final Verdicts

1. **Production Architecture Seed (`V8`, Rank #1, `25/30`):** Adopt **`V8`**
   (100% pure SML '97 extensible `'a Col.t` witnesses + type-specialized
   unboxed kernels + lazy `V8Plan`/`V8Opt` SQLite query pushdown + Darwen
   `FdSet` propagation + two-tier set/`ordered` windowing + integrated `Oltp`,
   `Wcoj`, `Ivm`, and `Record` modules) as the blueprint for `docs/plans/lib/relation.md`.
   `V8` completed `24/24` benchmarks (`4.38x` geomean speedup vs `V1`, `4.34x`
   fewer allocated bytes), passed `32/32` canonical parity tables (including
   `UC8` custom ADTs) and `25/25` oracle checks, achieved `10 / 100,000`
   (`0.01%`) and `19,874 / 100,000` (`19.87%`) SQLite pushdown on `UC12b`,
   passed `scale100k_sqlite` under a 16 MiB heap (`3.87 MiB` live / `3.00 MiB` max live), required
   `927` REPL keystrokes (`1,098` UC LOC), and touched `0` compiler files.
2. **`--experimental-relations` (`V6`): Defer (Do Not Promote; Candidate to Drop).**
   Achieved `10/10` on `UC9` static safety, `1,099` UC LOC, and `2.92x`
   geomean speedup (`17/24` completed), but incurred `34` compiler files /
   `750` LOC delta, `0` SQLite pushdown (`100,500/100,500` pulled, OOM on
   16 MiB 100k SQLite), linear `rangeLookup`/`asofJoin`, contextual keyword
   friction, and non-first-class special forms.
3. **`--experimental-records` (`V7`, `V9`): Defer (Keep Flag-Gated; Do Not Promote for `lib/relation`).**
   `V9` proved the extension can reach `24/24` benchmark completion and `9.28x`
   geomean speedup (`10/100,500` SQL pushdown, `9/10` `UC9` safety), yet still
   imposed `2,977` REPL keystrokes (`3.21x` `V8`), `1,641` UC LOC, `30` compiler
   files / `358` LOC delta, `.sig` quantification gaps for `KPolyRec`/`_ordHash`,
   and a `COpGetSet` ICE on `lib/opentype` (`opentype.sml:4:11`).
