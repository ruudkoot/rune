# Common Lisp front end, direct-style core IR, expander, and runtime support

This library is the front end, direct-style intermediate representation, macroexpander, runtime support layer, and standard library manifest manager of `rlisp`, the ANSI Common Lisp compiler and interpreter planned in `docs/plans/language/lisp.md`. Rune alone builds it.

The package layer (`pkg/pkg.build`, M3) implements Lisp-2 symbol descriptors ([`ClSym`](str/ClSym.md) with canonical `CL:NIL` duality and `gensym`) and full ANSI Chapter 11 packages ([`ClPackage`](str/ClPackage.md), `COMMON-LISP` with 978 exported symbols, `COMMON-LISP-USER`, `KEYWORD`, `DEFPACKAGE`, name-conflict detection and restarts, and opt-in Package-Local Nicknames).

The syntax layer (`syntax/syntax.build`, M4) implements UTF-8 source spans ([`ClSource`](str/ClSource.md)), programmable readtables with `readtable-case` ([`ClReadtable`](str/ClReadtable.md)), the Chapter 2/23 reader ([`ClReader`](str/ClReader.md) with `#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`, and IEEE single/double floats), and the cycle-aware base printer ([`ClPrint`](str/ClPrint.md)).

The core layer (`core/core.build`, M6) defines the 14-node direct-style [`ClCore`](str/ClCore.md) intermediate representation (no CPS), deterministic S-expression serialization ([`ClCoreText`](str/ClCoreText.md)), static phase validation ([`ClCoreLint`](str/ClCoreLint.md)), portable `"RLF1"` FASL encoding ([`ClFasl`](str/ClFasl.md)), and the direct-style reference interpreter ([`ClInterp`](str/ClInterp.md)) with live-extent `BLOCK`/`TAGBODY`, `CATCH`/`THROW`, `UNWIND-PROTECT`, shallow `SPECIAL` bindings, and non-unwinding `HANDLER-BIND`/`RESTART-BIND`.

The expansion layer (`expand/expand.build`, M5) implements all 10 CLHS §3.4 lambda-list compilers ([`ClLambdaList`](str/ClLambdaList.md)), the macroexpander and `EVAL-WHEN` §3.2.3.1 processor ([`ClExpand`](str/ClExpand.md)), and static post-expansion invariant checking ([`ClExpandLint`](str/ClExpandLint.md)).

The runtime support layer (`runtime/runtime.build`, M7) provides [`ClVal`](str/ClVal.md), the two-float-format numeric tower ([`ClNum`](str/ClNum.md)), cycle-safe equality ([`ClEqual`](str/ClEqual.md)), shallow `SPECIAL` binding trail ([`ClSpecial`](str/ClSpecial.md)), multiple-value and condition control ([`ClControl`](str/ClControl.md)), specialized arrays and bit-vectors ([`ClArray`](str/ClArray.md)), GC-safe hash tables ([`ClHashtab`](str/ClHashtab.md)), Baker/BDD `SUBTYPEP` hooks ([`ClSubtype`](str/ClSubtype.md)), metaobject-first CLOS wrappers ([`ClClosRt`](str/ClClosRt.md)), pathnames ([`ClPathname`](str/ClPathname.md)), all 7 ANSI stream classes ([`ClStream`](str/ClStream.md)), shared primitives ([`ClPrims`](str/ClPrims.md)), and the flat monomorphic Mid ABI ([`ClSupport`](str/ClSupport.md), compiled into `bin/rlisp.support.layer` via `runtime/support_layer.build`).

The standard library manifest layer (`library/library.build`, M9) defines [`ClLibrary`](str/ClLibrary.md) for loading `share/rlisp/ansi/manifest` and opt-in `share/rlisp/ext/` modules. The `ClOpt` optimizer, direct-style `ClToMid` lowering, and `ClSupportAbi` unit linker live under `lower/lower.build` (used directly by friend build `rlisp.build` alongside `lib/compiler/mid.build`).

[How to read these pages](../../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [j](index/j.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [q](index/q.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md) [z](index/z.md)

## Languages

| Signature |  |
| --- | --- |
| [`CL_ARRAY`](sig/CL_ARRAY.md) | Specialized packed and general multi-dimensional Common Lisp arrays: `BIT` (`Word8Array`), `(UNSIGNED-BYTE 8)` (`Word8Array`), `CHARACTER` (`int array`), `DOUBLE-FLOAT` (`RealArray`), and `T` (`cl_val array`), with fill-pointers, adjustability, displacement, `adjust-array`, and all 16 `bit-*` boolean ops (docs/plans/language/lisp.md, M7, M15). |
| [`CL_CLOS_RT`](sig/CL_CLOS_RT.md) | Metaobject-first CLOS runtime support: `ClassWrapper`, obsolete instance lazy updates, slot accessors, and 4-entry polymorphic inline dispatch cache (`PIC4`) (docs/plans/language/lisp.md, D8, D22, M7, M17, M18). |
| [`CL_CONTROL`](sig/CL_CONTROL.md) | Direct-style Common Lisp control runtime: multiple-value side buffer (`D21`), dynamic exit/throw tokens with live-extent checks (`D19`), non-unwinding `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` stacks, built-in condition structs, and uniform function/funcallable-instance invocation (`D22`) (docs/plans/language/lisp.md, D3, D4, D19, D21, D22, M7). |
| [`CL_CORE`](sig/CL_CORE.md) | Direct-style core intermediate representation for rlisp (docs/plans/language/lisp.md, D3, D4, and M6). |
| [`CL_CORE_LINT`](sig/CL_CORE_LINT.md) | Static validator for ClCore programs and expressions (docs/plans/language/lisp.md, M6). |
| [`CL_CORE_TEXT`](sig/CL_CORE_TEXT.md) | Deterministic S-expression text codec for ClCore (docs/plans/language/lisp.md, M6). |
| [`CL_EQUAL`](sig/CL_EQUAL.md) | ANSI Common Lisp equality predicates (`EQ`, `EQL`, cycle-safe `EQUAL`, cycle-safe `EQUALP`) and deterministic `SXHASH` over [`ClVal`](str/ClVal.md) (docs/plans/language/lisp.md, D20, M7). |
| [`CL_EXPAND`](sig/CL_EXPAND.md) | Full ANSI Common Lisp macroexpander and compile-time evaluator interface (docs/plans/language/lisp.md, M5). |
| [`CL_EXPAND_LINT`](sig/CL_EXPAND_LINT.md) | Static invariant validator for Common Lisp macroexpansion, lambda lists, `EVAL-WHEN` modes, and expanded [`ClCore`](str/ClCore.md) programs (docs/plans/language/lisp.md, M5). |
| [`CL_FASL`](sig/CL_FASL.md) | Portable "RLF1" FASL binary codec for rlisp (docs/plans/language/lisp.md, D7, M6, M25). |
| [`CL_HASHTAB`](sig/CL_HASHTAB.md) | GC-safe ANSI Common Lisp hash tables (`EQ`, `EQL`, `EQUAL`, `EQUALP`) backed by [`ClVal.objId`](sig/CL_VAL.md#val-objid) and [`ClEqual`](str/ClEqual.md) hashing (docs/plans/language/lisp.md, D20, M7, M15). |
| [`CL_INTERP`](sig/CL_INTERP.md) | Direct-style reference interpreter for ClCore (docs/plans/language/lisp.md, D3, D4, and M6). |
| [`CL_LAMBDA_LIST`](sig/CL_LAMBDA_LIST.md) | Parser and destructuring compiler for all 10 ANSI Common Lisp §3.4 lambda-list kinds (docs/plans/language/lisp.md, M5). |
| [`CL_LIBRARY`](sig/CL_LIBRARY.md) | ANSI Common Lisp standard library manifest loader and opt-in extension registry for rlisp (docs/plans/language/lisp.md, D2, D11, D14, M9). |
| [`CL_NUM`](sig/CL_NUM.md) | Full ANSI Common Lisp Chapter 12 numeric tower: 63-bit fixnums with bignum promotion, canonical ratios, 2-format IEEE floats (`SINGLE-FLOAT` binary32 and `DOUBLE-FLOAT` binary64), `Complex` with CLHS §12.1.5.3 branch cuts, rounding, bitwise/byte ops, float inspection, and `random` (docs/plans/language/lisp.md, D9, D20, M7). |
| [`CL_PACKAGE`](sig/CL_PACKAGE.md) | Full ANSI Common Lisp Chapter 11 packages, symbol interning, name-conflict detection and resolution, `DEFPACKAGE`, package iterators, and opt-in Package-Local Nicknames (docs/plans/language/lisp.md, M3). |
| [`CL_PATHNAME`](sig/CL_PATHNAME.md) | Structured Common Lisp physical and logical pathnames, wildcards, and core POSIX filesystem primitives (docs/plans/language/lisp.md, M7, M21). |
| [`CL_PRIMS`](sig/CL_PRIMS.md) | Shared Common Lisp primitive table and direct-style execution for [`ClSupport`](str/ClSupport.md) and `ClEvalBridge` (docs/plans/language/lisp.md, M7, M10). |
| [`CL_PRINT`](sig/CL_PRINT.md) | Cycle-aware ANSI Common Lisp base printer supporting `*print-escape*`, `*print-readably*`, `*print-case*`, `*print-base*`, `*print-radix*`, `*print-circle*`, `*print-level*`, `*print-length*`, `*print-array*`, and `*print-gensym*` (docs/plans/language/lisp.md, M4). |
| [`CL_READER`](sig/CL_READER.md) | Full ANSI Common Lisp Chapter 2/23 programmable reader, span-preserving datum AST, numeric literal parser, `#` dispatch macros, `#n=`/`#n#` datum labels, and interactive completeness probe (docs/plans/language/lisp.md, M4). |
| [`CL_READTABLE`](sig/CL_READTABLE.md) | Programmable ANSI Common Lisp Chapter 2/23 readtables, syntactic traits, `readtable-case` modes, and macro/dispatch-macro tables (docs/plans/language/lisp.md, M4). |
| [`CL_SOURCE`](sig/CL_SOURCE.md) | Common Lisp source spans and diagnostic formatting across UTF-8 source buffers (docs/plans/language/lisp.md, M4). |
| [`CL_SPECIAL`](sig/CL_SPECIAL.md) | Shallow-bound dynamic `SPECIAL` variable trail and `PROGV` support (docs/plans/language/lisp.md, D22, M7). |
| [`CL_STREAM`](sig/CL_STREAM.md) | All 7 ANSI Common Lisp stream classes (`FILE-STREAM`, `STRING-STREAM`, `SYNONYM-STREAM`, `BROADCAST-STREAM`, `CONCATENATED-STREAM`, `TWO-WAY-STREAM`, `ECHO-STREAM`), Gray stream hook, and core I/O operations (docs/plans/language/lisp.md, M7, M22). |
| [`CL_SUBTYPE`](sig/CL_SUBTYPE.md) | Core Common Lisp type specifier engine: `TYPEP`, Baker/BDD-backed `SUBTYPEP`, `TYPE-OF`, `COERCE`, `UPGRADED-ARRAY-ELEMENT-TYPE`, `UPGRADED-COMPLEX-PART-TYPE`, and `DEFTYPE`/class registries (docs/plans/language/lisp.md, M7, M12). |
| [`CL_SUPPORT`](sig/CL_SUPPORT.md) | Flat monomorphic runtime support ABI for compiled `rlisp` bytecode units (`bin/rlisp.support.layer`; docs/plans/language/lisp.md, D7, D19-D22, M7, M10). |
| [`CL_SYM`](sig/CL_SYM.md) | Common Lisp Lisp-2 symbol descriptors, canonical `CL:NIL` / `CL:T` singletons, `gensym`, and polymorphic Lisp-2 symbol-cell registries (docs/plans/language/lisp.md, M3). |
| [`CL_VAL`](sig/CL_VAL.md) | Core Common Lisp runtime value representation, canonical numeric constructors, canonical `CL:NIL` / `CL:T` symbol registries, and GC-safe lazy object identity (`objId`) (docs/plans/language/lisp.md, D5, D20, M7). |

---

<sub>Generated by runedoc; do not edit.</sub>
