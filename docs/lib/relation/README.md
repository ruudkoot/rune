# Relation

Pure-SML '97 relational algebra, unboxed columnar DataFrames, ROLAP, SQLite pushdown, OLTP, WCOJ/Datalog, and DBSP IVM library (Rune-only).

Provides [`OrdHash`](str/OrdHash.md) (IEEE-754 `totalOrder` and deterministic hashing), [`FdSet`](str/FdSet.md) (Armstrong closure, canonical cover, Lucchesi–Osborn candidate keys, BCNF/3NF, and Darwen 1998 propagation), [`RelCol`](str/RelCol.md), [`RelExpr`](str/RelExpr.md), [`RelPlan`](str/RelPlan.md), [`Rel`](str/Rel.md), [`RelRecord`](str/RelRecord.md), [`RelTableFn`](fun/RelTableFn.md), [`RelOltp`](str/RelOltp.md), [`RelWcoj`](str/RelWcoj.md), [`KRelFn`](fun/KRelFn.md)/[`RelIvm`](str/RelIvm.md), [`RelSqlite`](str/RelSqlite.md), [`RelIo`](str/RelIo.md), [`RelFmt`](str/RelFmt.md), and [`RelRepl`](str/RelRepl.md).

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [z](index/z.md) [symbols](index/symbols.md)

## Databases

| Signature |  |
| --- | --- |
| [`FD_SET`](sig/FD_SET.md) | Functional dependency algebra: Armstrong axioms, O(\|F\| + \|U\|) Beeri-Bernstein attribute closure, canonical cover, Lucchesi-Osborn candidate-key synthesis, BCNF/3NF verification, and Darwen (1998) algebraic FD propagation. |
| [`K_REL`](sig/K_REL.md) | Functorized K-relation signature instantiated by [`KRelFn`](fun/KRelFn.md). |
| [`ORD_HASH`](sig/ORD_HASH.md) | Canonical total ordering, deterministic 64-bit mixing hashes, and string formatting witnesses for relational keys, indexes, and sorts. |
| [`REL`](sig/REL.md) | Two-tier pure-SML '97 relational algebra and columnar DataFrame engine ([`Rel.t`](sig/REL.md#type-t) unordered sets with Darwen FDs + [`Rel.ordered`](sig/REL.md#type-ordered) explicit sequence tier), relational-OLAP operators (`groupingSets`, `rollup`, `cube`, typed `pivot`), zero-box scalar lookups, single-pass windowing, and unboxed `asofJoin`. |
| [`REL_COL`](sig/REL_COL.md) | Open extensible generative typed-column witnesses and unboxed columnar vector stores with packed validity bitmaps. |
| [`REL_EXPR`](sig/REL_EXPR.md) | Typed reified expression ASTs, 2-valued and 3-valued missing-value logic, aggregates (including FILTER and GROUPING bitmasks), sort orders, as-of join directions, and single-pass window specifications. |
| [`REL_FMT`](sig/REL_FMT.md) | Demand-loaded `Pretty.doc` Unicode and ASCII tabular rendering for [`Rel.t`](sig/REL.md#type-t), [`Rel.ordered`](sig/REL.md#type-ordered), and [`RelOltp.t`](sig/REL_OLTP.md#type-t). |
| [`REL_IO`](sig/REL_IO.md) | Demand-loaded CSV/TSV (`lib/csv`) and JSON/NDJSON (`lib/json`) ingestion and serialization bridges for [`Rel.t`](sig/REL.md#type-t). |
| [`REL_IVM`](sig/REL_IVM.md) | Top-level IVM and semiring bundle exporting built-in semirings, generic DBSP Z-sets, and specialized unboxed integer-keyed incremental views (`B10`). |
| [`REL_OLTP`](sig/REL_OLTP.md) | Persistent 16-way HAMT and AVL snapshot-isolated OLTP table engine with typed zero-exn row views, O(log n) single-row mutations, and O(log n + k) ordered range scans (`B11`). |
| [`REL_PLAN`](sig/REL_PLAN.md) | Pluggable external database/storage backend protocol, lazy relational-algebra query plans, algebraic and physical query optimizer (projection pruning, predicate/join pushdown, hybrid SQL/UDF splitting, lattice rollup, and automatic cyclic multi-way WCOJ dispatch), and plan explainers. |
| [`REL_RECORD`](sig/REL_RECORD.md) | Typed Standard ML record ingestion and export bridges ([`RelRecord`](str/RelRecord.md)) connecting static SML records to unboxed columnar [`Rel.t`](sig/REL.md#type-t) storage. |
| [`REL_REPL`](sig/REL_REPL.md) | Display-only REPL configuration and automatic `Compiler.addPrettyPrinter` hooks for [`Rel.t`](sig/REL.md#type-t), [`Rel.ordered`](sig/REL.md#type-ordered), and [`RelOltp.t`](sig/REL_OLTP.md#type-t) activated upon `rune-repl --library relation` or `:load relation`. |
| [`REL_SCHEMA`](sig/REL_SCHEMA.md) | Static row-schema parameter for [`RelTableFn`](fun/RelTableFn.md), providing compile-time row-type safety backed by [`Rel.t`](sig/REL.md#type-t)'s columnar execution engine. |
| [`REL_SQLITE`](sig/REL_SQLITE.md) | Demand-loaded `lib/sqlite` backend implementing [`RelPlan.backend_source`](sig/REL_PLAN.md#type-backend_source) with full SQL query pushdown (`WHERE`, `INNER`/`LEFT JOIN`, `GROUP BY`, `HAVING`, `ORDER BY`, `LIMIT`, `DISTINCT`), hybrid SQL+UDF predicate splitting, and bidirectional table export/import. |
| [`REL_TABLE`](sig/REL_TABLE.md) | Sealed static-row table built over [`Rel.t`](sig/REL.md#type-t) by [`RelTableFn`](fun/RelTableFn.md). |
| [`REL_WCOJ`](sig/REL_WCOJ.md) | CSR-flat sorted multi-column tries, Veldhuizen Leapfrog Triejoin (WCOJ) for AGM-optimal cyclic multi-way joins, and stratified semi-naive Datalog fixpoint evaluation. |
| [`SEMIRING`](sig/SEMIRING.md) | Commutative semirings, K-relations (Bool sets, Nat bags, Z DBSP Z-sets, Tropical min-plus, Why provenance), and specialized unboxed integer-keyed DBSP incremental view maintenance views (`B10`, plus incremental cube refresh substrate for future `lib/cube`). |

## Functors

| Functor |  |
| --- | --- |
| [`RelTableFn`](fun/RelTableFn.md) | Sealed static-row table functor backed by [`Rel.t`](sig/REL.md#type-t)'s unboxed columnar execution engine and Darwen functional dependencies. |
| [`KRelFn`](fun/KRelFn.md) | Functorized K-relations parameterized by a commutative semiring. |

---

<sub>Generated by runedoc; do not edit.</sub>
