# Scheme front end, core IR, hygienic expander, and runtime support

This library is the front end, core intermediate representation, Flatt
sets-of-scopes hygienic macro expander, and runtime support layer of `rscheme`,
the multi-standard Scheme compiler and interpreter planned in
`docs/plans/language/scheme.md`. Rune alone builds it (decision D17, matching
`rhc` and `rprolog`).

The syntax layer (`syntax/syntax.build`, M4) implements UTF-8 lexing,
reading, and cycle-aware printing across IEEE 1178-1990, R4RS, R5RS, R6RS,
and R7RS-small over `lib/unicode`, `lib/rational`, and `lib/math`: [`ScmSource`](str/ScmSource.md),
[`ScmDialect`](str/ScmDialect.md), [`ScmDatum`](str/ScmDatum.md), [`ScmLexer`](str/ScmLexer.md), [`ScmReader`](str/ScmReader.md) (with `#n=`/`#n#` datum
labels and Clinger decimal float conversion), and [`ScmPrint`](str/ScmPrint.md) (`write`,
`write-shared`, `write-simple`, `display`).

The core layer (`core/core.build`, M6) defines the [`ScmCore`](str/ScmCore.md) intermediate
representation, the Waddell–Sarkar–Dybvig `letrec*`/`letrec` fixer
([`ScmLetrec`](str/ScmLetrec.md)), assignment conversion ([`ScmAssignConv`](str/ScmAssignConv.md)), lossless S-expression
codec ([`ScmCoreText`](str/ScmCoreText.md)), static phase validator ([`ScmCoreLint`](str/ScmCoreLint.md)), and CPS
reference interpreter ([`ScmInterp`](str/ScmInterp.md)) with O(1) tail recursion, multi-shot
`call/cc`, `dynamic-wind`, `values`/`call-with-values`,
`with-exception-handler`/`raise`/`raise-continuable`, and a bounded 64-entry
tail-call trace ring.

The expansion layer (`expand/expand.build`, M5) implements Flatt
sets-of-scopes hygiene ([`ScmScopes`](str/ScmScopes.md), [`ScmSyntaxObj`](str/ScmSyntaxObj.md)), R4RS/R5RS/R7RS
`syntax-rules` and full R6RS `syntax-case` ([`ScmExpand`](str/ScmExpand.md)) with strict explicit
phasing by default and opt-in `--phasing=implicit`, and static post-expansion
validation ([`ScmExpandLint`](str/ScmExpandLint.md)).

The runtime support layer (`runtime/runtime.build`, M7) provides the shared
[`ScmVal`](str/ScmVal.md) representation, full exact/inexact numeric tower ([`ScmNum`](str/ScmNum.md)),
cycle-safe `equal?` ([`ScmEqual`](str/ScmEqual.md)), `dynamic-wind`/exceptions/parameters/promises
([`ScmControl`](str/ScmControl.md)), unified R6RS/R7RS records and conditions ([`ScmRecords`](str/ScmRecords.md)),
binary/textual/custom ports and transcoders ([`ScmPorts`](str/ScmPorts.md)), bytevectors
([`ScmBytevec`](str/ScmBytevec.md)), GC-safe hash tables ([`ScmHashtab`](str/ScmHashtab.md)), R6RS enum sets ([`ScmEnums`](str/ScmEnums.md)),
primitive dispatch ([`ScmPrims`](str/ScmPrims.md)), and the flat monomorphic Mid support ABI
([`ScmSupport`](str/ScmSupport.md), compiled into `bin/rscheme.support.layer` via
`runtime/support_layer.build`).

The [`ScmCore`](str/ScmCore.md) optimizer (`ScmOpt`), direct `ScmToMid` lowering, and
`ScmSupportAbi` unit linker live under `lower/lower.build` (used directly by
friend build `rscheme.build` alongside `lib/compiler/mid.build`). The roadmap
is `docs/plans/language/scheme.md`.

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md)

## Languages

| Signature |  |
| --- | --- |
| [`SCM_ASSIGN_CONV`](sig/SCM_ASSIGN_CONV.md) | Assignment conversion pass for ScmCore (docs/plans/language/scheme.md, M6). |
| [`SCM_BYTEVEC`](sig/SCM_BYTEVEC.md) | R6RS `(rnrs bytevectors)` and R7RS bytevector operations: explicit and native endianness, u8..u64/s8..s64, arbitrary-width uint/sint, IEEE-754 single/double floats, and UTF-8/UTF-16/UTF-32 string transcoding (docs/plans/language/scheme.md, M7). |
| [`SCM_CONTROL`](sig/SCM_CONTROL.md) | Runtime control state: error-flag bailout (`D19`), `dynamic-wind` winder chains, multi-shot `call/cc` LCA rewinding, `with-exception-handler` / `raise` / `raise-continuable`, R7RS/SRFI-39 parameters, R7RS iterative `delay-force` promises, and specialized `Proc0`..`Proc4`/`ProcN`/`CaseLam` dispatch (`D22`) (docs/plans/language/scheme.md, D19-D22, M7). |
| [`SCM_CORE`](sig/SCM_CORE.md) | Core intermediate representation for rscheme (docs/plans/language/scheme.md, D3 and M6). |
| [`SCM_CORE_LINT`](sig/SCM_CORE_LINT.md) | Static validator for ScmCore programs and expressions (docs/plans/language/scheme.md, M6). |
| [`SCM_CORE_TEXT`](sig/SCM_CORE_TEXT.md) | Deterministic S-expression text codec for ScmCore (docs/plans/language/scheme.md, M6). |
| [`SCM_DATUM`](sig/SCM_DATUM.md) | Scheme external datum representation and spanned syntax nodes (docs/plans/language/scheme.md, M4). |
| [`SCM_DIALECT`](sig/SCM_DIALECT.md) | Scheme language standard, phasing mode, and opt-in extension flags (docs/plans/language/scheme.md, D2, D6, D10, D12, M4). |
| [`SCM_ENUMS`](sig/SCM_ENUMS.md) | R6RS `(rnrs enums)` enumeration universes and enumeration sets (docs/plans/language/scheme.md, M7). |
| [`SCM_EQUAL`](sig/SCM_EQUAL.md) | Adams-Dybvig (2008) two-phase cycle-safe structural equality (`equal?`) (docs/plans/language/scheme.md, D20, M7). |
| [`SCM_EXPAND`](sig/SCM_EXPAND.md) | Flatt sets-of-scopes hygienic macro expander interface (docs/plans/language/scheme.md, D5, D6, and M5). |
| [`SCM_EXPAND_LINT`](sig/SCM_EXPAND_LINT.md) | Static validator for expanded Scheme syntax and core programs (docs/plans/language/scheme.md, M5). |
| [`SCM_HASHTAB`](sig/SCM_HASHTAB.md) | R6RS `(rnrs hashtables)` and SRFI-69 hash tables with GC-safe `eq`/`eqv` hashing via lazy `obj_id`, structural `equal-hash`, Unicode case-folded `string-ci-hash`, and CPS generic hash/equivalence callbacks (docs/plans/language/scheme.md, D20, M7). |
| [`SCM_INTERP`](sig/SCM_INTERP.md) | Reference CPS interpreter for ScmCore (docs/plans/language/scheme.md, D3 and M6). |
| [`SCM_LETREC`](sig/SCM_LETREC.md) | Waddell-Sarkar-Dybvig (2005) `letrec*` / `letrec` fixer (docs/plans/language/scheme.md, M6). |
| [`SCM_LEXER`](sig/SCM_LEXER.md) | Dialect-aware UTF-8 lexer for Scheme standards (IEEE 1178-1990, R4RS, R5RS, R6RS, R7RS-small) (docs/plans/language/scheme.md, M4). |
| [`SCM_LIBRARY`](sig/SCM_LIBRARY.md) | Unified Scheme library system IR, R7RS-small `(define-library ...)` loader, `cond-expand`, `include`/`include-ci`/`include-library-declarations`, and unit linker (docs/plans/language/scheme.md, D10, D12, M14, M18). |
| [`SCM_NUM`](sig/SCM_NUM.md) | Full Scheme exact/inexact numeric tower, division operators, exact rationalize, R6RS/C99 Annex G complex branch cuts with `-0.0` preservation, shortest float formatting, numeric parsing, and fixnum/flonum/bitwise primitives (docs/plans/language/scheme.md, M7). |
| [`SCM_PORTS`](sig/SCM_PORTS.md) | Scheme I/O ports, transcoders (UTF-8, UTF-16 LE/BE/BOM, Latin-1, all 7 EOL styles, all 3 error modes), custom/bytevector/string/file/standard ports, positioning, and cycle-safe `write`/`write-shared`/`write-simple`/`display` formatting (docs/plans/language/scheme.md, M7). |
| [`SCM_PRIMS`](sig/SCM_PRIMS.md) | Unified Scheme primitive dispatcher backing [`ScmSupport`](str/ScmSupport.md) and standard Scheme libraries ([`ScmVal`](str/ScmVal.md), [`ScmNum`](str/ScmNum.md), [`ScmEqual`](str/ScmEqual.md), [`ScmControl`](str/ScmControl.md), [`ScmRecords`](str/ScmRecords.md), [`ScmPorts`](str/ScmPorts.md), [`ScmBytevec`](str/ScmBytevec.md), [`ScmHashtab`](str/ScmHashtab.md), [`ScmEnums`](str/ScmEnums.md), Unicode `CodePoint`/`CaseFold`/`Normalize`, `Random`, and OS primitives) (docs/plans/language/scheme.md, D19, M7). |
| [`SCM_PRINT`](sig/SCM_PRINT.md) | Cycle-aware Scheme datum printer (`write`, `write-shared`, `write-simple`, `display`) (docs/plans/language/scheme.md, M4). |
| [`SCM_R6RS_LIB`](sig/SCM_R6RS_LIB.md) | R6RS `(library ...)` and top-level program support for [`ScmLibrary`](str/ScmLibrary.md) (docs/plans/language/scheme.md, D6, D10, M18). |
| [`SCM_READER`](sig/SCM_READER.md) | Multi-standard Scheme datum reader (IEEE 1178-1990, R4RS, R5RS, R6RS, R7RS-small) (docs/plans/language/scheme.md, M4). |
| [`SCM_RECORDS`](sig/SCM_RECORDS.md) | Unified R6RS procedural/inspection/syntactic records and R7RS/SRFI-9 records, plus the R6RS compound condition hierarchy and R7RS error objects (docs/plans/language/scheme.md, M7). |
| [`SCM_SCOPES`](sig/SCM_SCOPES.md) | Canonical scope sets for Flatt sets-of-scopes hygiene (docs/plans/language/scheme.md, D5 and M5). |
| [`SCM_SOURCE`](sig/SCM_SOURCE.md) | Scheme source positions and spans across UTF-8 source buffers (docs/plans/language/scheme.md, M4). |
| [`SCM_SUPPORT`](sig/SCM_SUPPORT.md) | Flat monomorphic runtime support ABI for compiled `rscheme` bytecode units (`bin/rscheme.support.layer`; docs/plans/language/scheme.md, D7, D19-D22, M7, M10). |
| [`SCM_SYNTAX_OBJ`](sig/SCM_SYNTAX_OBJ.md) | Syntax objects with lazy scope propagation and source spans (docs/plans/language/scheme.md, D5 and M5). |
| [`SCM_VAL`](sig/SCM_VAL.md) | Core Scheme runtime value representation, canonical numeric constructors, symbol interning, `eq?`/`eqv?`, and GC-safe lazy object identity (docs/plans/language/scheme.md, D19-D22, M7). |

---

<sub>Generated by runedoc; do not edit.</sub>
