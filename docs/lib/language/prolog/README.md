# Prolog front end and WAM-lite compiler

This library is the front end, WAM-lite intermediate representation, clause
compiler, and runtime support layer of `rprolog`, the ISO Prolog compiler
with SWI-Prolog extensions planned in `docs/plans/language/prolog.md`. Rune
alone builds it (decision D17, matching `rhc` D42).

The syntax layer (`syntax/syntax.build`, M6) implements ISO/IEC 13211-1:1995
(TC1/TC2/TC3) and ISO/IEC WD TS 13211-4 UTF-8 and Unicode quoted characters
over `lib/unicode`, plus feature-flagged SWI-7 strings, dicts, and rationals:
[`PlSource`](str/PlSource.md), [`PlToken`](str/PlToken.md), [`PlOp`](str/PlOp.md) (purely functional dynamic operator table),
[`PlAst`](str/PlAst.md), [`PlLexer`](str/PlLexer.md), [`PlParser`](str/PlParser.md) (incremental Pratt precedence parser honoring
live `:- op/3`, `:- char_conversion/2`, and `:- set_prolog_flag/2`), and
[`PlPrint`](str/PlPrint.md) (canonical and minimal-parenthesis printers).

The module and expansion layers (`modules/modules.build`, `expand/expand.build`,
M13, M14, M17a, M20, M24–M26) provide a unified module IR ([`PlModule`](str/PlModule.md))
implementing strict ISO/IEC 13211-2:2000 by default and Quintus/SWI modules
behind `--modules=quintus`, ISO/IEC TS 13211-3:2025 DCG expansion ([`PlDcg`](str/PlDcg.md)),
CHR refined operational semantics (\$\\omega\_r\$) source-to-source compilation
([`PlChr`](str/PlChr.md)), and SLG tabling / incremental dynamic predicate expansion
([`PlTableExpand`](str/PlTableExpand.md)).

The WAM-lite layer (`wam/wam.build`, M7) defines the shared runtime term
representation ([`PlTerm`](str/PlTerm.md), with flat `Str1`/`Str2`/`Str3` constructors,
monotonic `cp_gen` conditional trailing, `tidyTrail`, forward-trail slicing,
and cycle-safe Huet rational-tree unification), the WAM-lite IR ([`Wam`](str/Wam.md)),
lossless S-expression codec ([`WamText`](str/WamText.md)), 16-rule validator ([`WamLint`](str/WamLint.md)), and
CPS/delimited-control reference interpreter ([`WamInterp`](str/WamInterp.md)).

The clause compiler (`compile/compile.build`, M9a) lowers resolved modules to
WAM-lite ([`PlCompile`](str/PlCompile.md)) with first-argument indexing (`SwitchOnTerm`,
`SwitchOnConst`, `SwitchOnStruct`), ISO cut-barrier scoping, shift-freedom
and determinism analysis, and `DirectCall` specialization.

The runtime support layer (`runtime/runtime.build`, M8, M11, M12, M19–M26)
provides ISO Clause 9 + TC2 + rational arithmetic ([`PlArith`](str/PlArith.md)), UTF-8 streams
and `read_term`/`write_term` ([`PlIo`](str/PlIo.md)), the Logical Update View dynamic
database ([`PlDb`](str/PlDb.md)), trail-synchronized CLP(B/Q/R/FD) and CHR solver bridges
over `lib/{rational,bdd,simplex,fd}` ([`PlSolvers`](str/PlSolvers.md)), the SLG/WFS/IDG tabling
engine ([`PlTabling`](str/PlTabling.md)), the built-in dispatcher ([`PlBuiltins`](str/PlBuiltins.md)), and the flat
single-argument Mid support ABI ([`PlSupport`](str/PlSupport.md)).

The WAM-to-Mid lowering and cross-unit support linker live under
`lower/lower.build` (used directly by friend build `rprolog.build` alongside
`lib/compiler/mid.build`). The roadmap is `docs/plans/language/prolog.md`.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [x](index/x.md) [y](index/y.md)

## Languages

| Signature |  |
| --- | --- |
| [`PL_ARITH`](sig/PL_ARITH.md) | ISO/IEC 13211-1 Clause 9, TC2, and opt-in rational arithmetic evaluator over [`PlTerm.term`](sig/PL_TERM.md#type-term) values (docs/plans/language/prolog.md, M11 and M17). |
| [`PL_AST`](sig/PL_AST.md) | Abstract syntax trees for Prolog terms and source files. |
| [`PL_BUILTINS`](sig/PL_BUILTINS.md) | Central Prolog runtime environment and built-in predicate dispatcher (docs/plans/language/prolog.md, M11, M12, M17, M19-M26). |
| [`PL_CHR`](sig/PL_CHR.md) | Constraint Handling Rules (CHR) refined operational semantics (`omega_r`) source-to-source compiler (Duck et al. 2004; Schrijvers &amp; Demoen 2004). |
| [`PL_COMPILE`](sig/PL_COMPILE.md) | Clause compiler from resolved Prolog modules to WAM-lite IR (docs/plans/language/prolog.md, D2, D4, and M9a). |
| [`PL_DB`](sig/PL_DB.md) | ISO/IEC 13211-1 Clause 7.5.4 Logical Update View dynamic database (docs/plans/language/prolog.md, D19 and M12). |
| [`PL_DCG`](sig/PL_DCG.md) | ISO/IEC TS 13211-3:2025 Definite Clause Grammar (DCG) expander. |
| [`PL_IO`](sig/PL_IO.md) | ISO/IEC 13211-1 Clauses 8.11-8.14 stream manager, UTF-8 character/byte I/O, and `read_term`/`write_term` integration (docs/plans/language/prolog.md, M11). |
| [`PL_LEXER`](sig/PL_LEXER.md) | UTF-8 and ISO/IEC WD TS 13211-4 lexical analyzer for ISO Prolog and feature-flagged SWI-7 extensions. |
| [`PL_MODULE`](sig/PL_MODULE.md) | Unified module IR and resolver for ISO/IEC 13211-2:2000 and Quintus/SWI Prolog modules. |
| [`PL_OP`](sig/PL_OP.md) | Dynamic Prolog operator tables (ISO/IEC 13211-1 Clause 6.3.4 and 8.14.3). |
| [`PL_PARSER`](sig/PL_PARSER.md) | ISO/IEC 13211-1 Clause 6 Pratt term parser and live-directive file reader. |
| [`PL_PRINT`](sig/PL_PRINT.md) | Canonical, operator-aware, and AST dump printers for Prolog terms. |
| [`PL_SOLVERS`](sig/PL_SOLVERS.md) | Trail-synchronized constraint solver manager for CLP(B), CLP(Q), CLP(R), CLP(FD), and CHR (docs/plans/language/prolog.md, M20-M23). |
| [`PL_SOURCE`](sig/PL_SOURCE.md) | Prolog source text: spans, line/column lookup, and syntax errors. |
| [`PL_SUPPORT`](sig/PL_SUPPORT.md) | Flat global-state runtime support ABI for compiled Prolog bytecode units (`bin/rprolog.support.layer`; docs/plans/language/prolog.md, D6 and M8). |
| [`PL_TABLE_EXPAND`](sig/PL_TABLE_EXPAND.md) | Compiler front end for SLG tabling (`:- table/1`) and incremental dynamic predicates (`:- dynamic/1 as incremental`). |
| [`PL_TABLING`](sig/PL_TABLING.md) | SLG tabling runtime engine supporting variant tabling, answer subsumption, Well-Founded Semantics (WFS), and incremental maintenance (IDG) (docs/plans/language/prolog.md, D14 and M24-M26). |
| [`PL_TERM`](sig/PL_TERM.md) | Shared Prolog runtime term representation, interned atom and functor tables, conditional backtracking trail, forward trail, and cycle-safe term operations. |
| [`PL_TOKEN`](sig/PL_TOKEN.md) | Prolog lexical tokens (ISO/IEC 13211-1 Clause 6.4, WD TS 13211-4, and SWI-7 feature-flagged literals). |
| [`WAM`](sig/WAM.md) | WAM-lite intermediate language for rprolog (docs/plans/language/prolog.md, D2 and M7). |
| [`WAM_INTERP`](sig/WAM_INTERP.md) | Reference CPS/backtracking interpreter for WAM-lite programs (docs/plans/language/prolog.md, D18 and M7). |
| [`WAM_LINT`](sig/WAM_LINT.md) | Structural and semantic validator for WAM-lite programs (docs/plans/language/prolog.md, M7). |
| [`WAM_TEXT`](sig/WAM_TEXT.md) | Deterministic S-expression printer and parser for WAM-lite programs (docs/plans/language/prolog.md, M7). |

---

<sub>Generated by runedoc; do not edit.</sub>
