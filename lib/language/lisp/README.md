# Common Lisp front end, direct-style core IR, expander, and runtime support

<!-- Area: Compiler and languages -->

This library is the front end, direct-style intermediate representation, macroexpander, runtime support layer, and standard library manifest manager of `rlisp`, the ANSI Common Lisp compiler and interpreter planned in `docs/plans/language/lisp.md`. Rune alone builds it.

The package layer (`pkg/pkg.build`, M3) implements Lisp-2 symbol descriptors (`ClSym` with canonical `CL:NIL` duality and `gensym`) and full ANSI Chapter 11 packages (`ClPackage`, `COMMON-LISP` with 978 exported symbols, `COMMON-LISP-USER`, `KEYWORD`, `DEFPACKAGE`, name-conflict detection and restarts, and opt-in Package-Local Nicknames).

The syntax layer (`syntax/syntax.build`, M4) implements UTF-8 source spans (`ClSource`), programmable readtables with `readtable-case` (`ClReadtable`), the Chapter 2/23 reader (`ClReader` with `#S`, `#A`, `#P`, `#C`, `#=`, `##`, `#.`, `#+`/`#-`, and IEEE single/double floats), and the cycle-aware base printer (`ClPrint`).

The core layer (`core/core.build`, M6) defines the 14-node direct-style `ClCore` intermediate representation (no CPS), deterministic S-expression serialization (`ClCoreText`), static phase validation (`ClCoreLint`), portable `"RLF1"` FASL encoding (`ClFasl`), and the direct-style reference interpreter (`ClInterp`) with live-extent `BLOCK`/`TAGBODY`, `CATCH`/`THROW`, `UNWIND-PROTECT`, shallow `SPECIAL` bindings, and non-unwinding `HANDLER-BIND`/`RESTART-BIND`.

The expansion layer (`expand/expand.build`, M5) implements all 10 CLHS §3.4 lambda-list compilers (`ClLambdaList`), the macroexpander and `EVAL-WHEN` §3.2.3.1 processor (`ClExpand`), and static post-expansion invariant checking (`ClExpandLint`).

The runtime support layer (`runtime/runtime.build`, M7) provides `ClVal`, the two-float-format numeric tower (`ClNum`), cycle-safe equality (`ClEqual`), shallow `SPECIAL` binding trail (`ClSpecial`), multiple-value and condition control (`ClControl`), specialized arrays and bit-vectors (`ClArray`), GC-safe hash tables (`ClHashtab`), Baker/BDD `SUBTYPEP` hooks (`ClSubtype`), metaobject-first CLOS wrappers (`ClClosRt`), pathnames (`ClPathname`), all 7 ANSI stream classes (`ClStream`), shared primitives (`ClPrims`), and the flat monomorphic Mid ABI (`ClSupport`, compiled into `bin/rlisp.support.layer` via `runtime/support_layer.build`).

The standard library manifest layer (`library/library.build`, M9) defines `ClLibrary` for loading `share/rlisp/ansi/manifest` and opt-in `share/rlisp/ext/` modules. The `ClOpt` optimizer, direct-style `ClToMid` lowering, and `ClSupportAbi` unit linker live under `lower/lower.build` (used directly by friend build `rlisp.build` alongside `lib/compiler/mid.build`).
