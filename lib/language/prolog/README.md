# Prolog front end and WAM-lite compiler

<!-- Area: Compiler and languages -->

This library is the front end, WAM-lite intermediate representation, clause
compiler, and runtime support layer of `rprolog`, the ISO Prolog compiler
with SWI-Prolog extensions planned in `docs/plans/language/prolog.md`. Rune
alone builds it (decision D17, matching `rhc` D42).

The syntax layer (`syntax/syntax.build`, M6) implements ISO/IEC 13211-1:1995
(TC1/TC2/TC3) and ISO/IEC WD TS 13211-4 UTF-8 and Unicode quoted characters
over `lib/unicode`, plus feature-flagged SWI-7 strings, dicts, and rationals:
`PlSource`, `PlToken`, `PlOp` (purely functional dynamic operator table),
`PlAst`, `PlLexer`, `PlParser` (incremental Pratt precedence parser honoring
live `:- op/3`, `:- char_conversion/2`, and `:- set_prolog_flag/2`), and
`PlPrint` (canonical and minimal-parenthesis printers).

The module and expansion layers (`modules/modules.build`, `expand/expand.build`,
M13, M14, M17a, M20, M24–M26) provide a unified module IR (`PlModule`)
implementing strict ISO/IEC 13211-2:2000 by default and Quintus/SWI modules
behind `--modules=quintus`, ISO/IEC TS 13211-3:2025 DCG expansion (`PlDcg`),
CHR refined operational semantics ($\omega_r$) source-to-source compilation
(`PlChr`), and SLG tabling / incremental dynamic predicate expansion
(`PlTableExpand`).

The WAM-lite layer (`wam/wam.build`, M7) defines the shared runtime term
representation (`PlTerm`, with flat `Str1`/`Str2`/`Str3` constructors,
monotonic `cp_gen` conditional trailing, `tidyTrail`, forward-trail slicing,
and cycle-safe Huet rational-tree unification), the WAM-lite IR (`Wam`),
lossless S-expression codec (`WamText`), 16-rule validator (`WamLint`), and
CPS/delimited-control reference interpreter (`WamInterp`).

The clause compiler (`compile/compile.build`, M9a) lowers resolved modules to
WAM-lite (`PlCompile`) with first-argument indexing (`SwitchOnTerm`,
`SwitchOnConst`, `SwitchOnStruct`), ISO cut-barrier scoping, shift-freedom
and determinism analysis, and `DirectCall` specialization.

The runtime support layer (`runtime/runtime.build`, M8, M11, M12, M19–M26)
provides ISO Clause 9 + TC2 + rational arithmetic (`PlArith`), UTF-8 streams
and `read_term`/`write_term` (`PlIo`), the Logical Update View dynamic
database (`PlDb`), trail-synchronized CLP(B/Q/R/FD) and CHR solver bridges
over `lib/{rational,bdd,simplex,fd}` (`PlSolvers`), the SLG/WFS/IDG tabling
engine (`PlTabling`), the built-in dispatcher (`PlBuiltins`), and the flat
single-argument Mid support ABI (`PlSupport`).

The WAM-to-Mid lowering and cross-unit support linker live under
`lower/lower.build` (used directly by friend build `rprolog.build` alongside
`lib/compiler/mid.build`). The roadmap is `docs/plans/language/prolog.md`.
