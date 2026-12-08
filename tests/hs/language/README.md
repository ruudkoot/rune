# A module's language

The tests of rhc's record of each module's edition and features (the haskell2010 roadmap's M4, *Tracking language
settings*; [docs/rhc.md](../../../docs/rhc.md), *A module's language*), run by `hs/language/*`
(`tests/runner/hslanguage.sml`; [docs/testing.md](../../../docs/testing.md), *A module's language*).

`cases/NAME` is a program and `cmd`, the arguments of `bin/rhc`, the program's root among them; `expected` is what it
prints, a unit at a time and `--whole` alike, at level 2: standard output, standard error, `status N`.

| Cases | What they show |
|---|---|
| `npk-*` | n+k patterns: Haskell 98's, off in Haskell 2010 by `-XHaskell2010` or a pragma, back by `NPlusKPatterns`, off in 98 by `-XNoNPlusKPatterns`; a module of 98 reads no other name of its header (`npk-98rule`); a module's own `Haskell98` beats the command line's edition, the command line's steps kept (`npk-pragma98*`) |
| `relaxed-*` | 4.5.1's example: refused in 98 (R21), accepted under Haskell 2010 or `-XRelaxedPolyRec`, and not by a pragma of a module of 98; `NoRelaxedPolyRec` inert in a module of 2010 with its warning (C8), which keeps both 4.5.1's example and a signed variable of a pattern binding apart from their uses (`relaxed-c8`) |
| `pat*` | a signed variable of a pattern binding that is not simple (4.5.1, the haskell2010 roadmap's D16): in 2010 no use of it makes a dependency, its own binding's included, so each has its signature, and in 98 it is monomorphic in its group; a signature more general than its binding gives refused (`patgen-2010`) |
| `mixed`, `cycle-*` | modules of both editions in one program, and in one recursive unit: only the bindings of the 98 module refused (`cycle-mixed`); HsLint at level 2 with every signature of such a cycle in scope from the start; a use in a module of 2010 of a signed variable of a 98 module's pattern binding making no dependency, and one in a module of 98 of a 2010 module's making one (`cycle-pattern*`) |
| `literate*` | a pragma read after unlit, and none in commentary |
| `unknown-*` | a name rhc does not know, at the name in a module of 2010, and on the command line |
| `shape-*` | the header's shapes: a lower-case keyword, comments, a pragma over lines, several pragmas, the last edition named, a pragma after `module` (not the header's) |
| `dotted-*` | an import of `Data.Thing` in a module of 2010, refused in one of 98, and read under `--dotted-names` |
| `doif-*` | `if c` with `then` and `else` after a semicolon in a `do` block (3.6): refused in 98, read under Haskell 2010 or `-XDoAndIfThenElse`, refused again by `-XNoDoAndIfThenElse` |
| `empty-*` | a type with no constructors (4.2.1) the same way, run through to a bottom; condition 6 of chapter 11 refusing `deriving Show` for one (`empty-derive`) and accepting `deriving ()` (`empty-derive-unit`) |
| `foreign-*` | `foreign` a variable in 98 and a reserved word under the FFI, so a program of 98 that defines one is refused in 2010 (`foreign-x2010-var`); 8.4's declarations read, printed by `--print`, and refused after reading, as rhc does not compile them yet |
| `guards-*` | a guard of qualifiers (3.13), a pattern's, a `let`'s and a boolean: refused in 98, read under Haskell 2010 or `-XPatternGuards`, refused by `-XNoPatternGuards`, and by a module's own `{-# LANGUAGE Haskell98 #-}` whatever the command line says (`guards-pragma98`) |
| `library-*` | a module's edition sets its rules and never its library (the haskell2010 roadmap's D2, M6): a module of 98 in a program of 2010, n+k patterns and 2010's `Numeric`, and one of 2010 in a program of 98, 4.5.1's example and 98's `List`, run (`library-mixed-*`); a module of 98 importing `Monad` in a program of 2010, and one of 2010 importing `Data.List` in a program of 98, refused, naming the edition and the library (`library-refused-*`) |
| `table-*` | the closed table (M5): a name not supported, refused in a module of 2010 and unread in one of 98; an unknown name with the nearest rhc knows; inert names, deprecated ones warned of; the Report's rules on in rhc's editions and their `No` forms; `NoRelaxedPolyRec` inert with GHC's warning (C8); GHC2021 and GHC2024 refused, by pragma and by `-X`; Safe refused |
| `safe-*` | Trustworthy and Unsafe, markers rhc accepts, two unlike ones refused (C1), by pragma and by `-X` |
| `options-*` | `OPTIONS_GHC` and `OPTIONS`: `-X` read in order among the LANGUAGE pragmas, an edition among them; `-cpp` as CPP; other flags warned of in a module of 2010 and unread in one of 98 |
| `misplaced-2010` | a LANGUAGE pragma after the header, warned of in a module of 2010 |
| `dump-mixed` | `--dump-language` of a program of both editions |
| `implications` | inert names implying names rhc does not support, which stand in the set and set no feature (C4) |
| `hint98-*` | D11's hint in a module of Haskell 98, naming `-X` or the edition, at each 2010 construct it refuses, and at contexts, instance heads, instances at a synonym, a class's variable with its kind (`hint98-kindsig`) and a type with its kind (`hint98-tsig`) |
| `hint2010-*` | D11's hint in a module of Haskell 2010: n+k patterns, a type with its kind (`hint2010-tsig`), and E5's probes of extensions, each named as rhc has it (GND's, DerivingVia's and DeriveAnyClass's supported since M21b, the hint saying how to turn them on), and a class given types in a deriving clause (`hint2010-mptcderive`, MultiParamTypeClasses) |
| `c6-anyclass-gnd` | C6: DeriveAnyClass and GeneralizedNewtypeDeriving both on, a class the scheme has not derived for a newtype with no strategy named: anyclass's, with GHC's warning (M21b) |
| `unknown-view`, `unsupported-view`, `unknown-literate` | a name refused at its line and column in a view and in a literate file |
| `shebang-*` | a first line `#!`, which a module of Haskell 2010 may have and one of 98 not |
| `ext-*` | GHC's names of the haskell2010 roadmap's M19: on by a pragma in a module of 2010 (`ext-pragma-*`) and unread in one of 98 (`ext-98rule`); each on by `-X` and off by the header after it (`ext-off-pragma-*`); on and off by `-X` (`ext-x-off`); NoTraditionalRecordSyntax, NoDatatypeContexts and NoStarIsType by pragma (`ext-no-pragma-*`), and TraditionalRecordSyntax off and on again by `-X` (`ext-no-x-records`) |
| `mptc-*` | a class of several parameters (the roadmap's M22): used from another module through the store, refused in a module of 2010 without MultiParamTypeClasses, used at too few types, and a method whose type leaves out a parameter |
| `flexible-*`, `contexts-off` | instances at types other than a constructor at distinct variables (FlexibleInstances) and an assertion on such a type (FlexibleContexts), each refused without its name |
| `synonym-*` | an instance at a type synonym under `-XTypeSynonymInstances`, refused in 98 without it |
| `overlap-*` | overlapping instances: the most specific chosen where the pragmas allow, every instance both overlapping and overlappable under `-XOverlappingInstances`, and a use two instances match, neither the more specific, refused |
| `undecidable-*` | an instance's context no smaller than its head, refused without UndecidableInstances |
| `constrained-*` | a method's context on its class's variable, refused without ConstrainedClassMethods |
| `cpp-*` | CPP (the haskell2010 roadmap's M20): a pragma under `#if 1` read and under `#if 0` not (E5's P13a, P13b); `#if` before `LANGUAGE CPP` a parse error, and read under `-XCPP` (P13c, P13f); `LANGUAGE CPP` unread in a module of 98; an `#include` beside the module and another in the file it includes (`cpp-include`), a diagnostic after one at its own line (`cpp-include-lines`), one of a file outside the program's directory refused (`cpp-include-outside`); a literate module whose `#` lines stand against program lines, and one asking for CPP beside a name refused, the refusal said (C10); `#warning`, `#error`, no `__GLASGOW_HASKELL__` and `MIN_VERSION_` false (`cpp-version`); `--print` of CPP's text |
| `fundeps-*` | functional dependencies (the roadmap's M23): mtl's classes, MonadRWS and their lifting instances (`mtl`), E12's Collection (`collection`), at GHC's output; a class with dependencies used from another module through the store (`units`); an instance's context with a variable the context's dependencies determine (`determined`); refused: the name off (`off`), each condition of D35 by name (`coverage`, `mul`, `full`, `overlap`, `consistency`), improvement from a given (`given`), and `cls.inst.ctx.vars`'s program, its message under the name (`ctx-vars`) |
| `ovlstr-*` | OverloadedStrings (the roadmap's M22): X1's probe off (`off`) and on, its literal then ambiguous (`on`), and unread by a module of 98 (`98rule`); `-X` of it in 98's mode, whose library has no Data.String (`98x`); IsString at a list has `Char` elements (rhc's rule): 2010's list functions on literals (`lists`), and a use of an instance at `[Int]` refused (`intlist`); GHC's MyString with string patterns by `==` (`mystring`), refused at a type of no Eq (`pattern-noeq`), and in pattern guards (M8's) at a newtype and at String (`guards`); defaulting to String (`print`) and to a `default`'s instance of IsString (`default`); Data.String without the name: a written `fromString` (`fromstring`), ambiguous where only defaulting could fix it (`fromstring-default`); a type of IsString's from another module through the store (`units`) |

The edit test's programs are written in the runner itself (`HsLanguageJobs.programs`). `names.tsv` is the closed table
as rhc classes it, which `hs/language/names` holds rhc to, name by name; `prints/NAME` a module whose `--print` and
`--print-layout` must compile to its bytes, and whose `--print-exact`, where it is not literate, must be its text
(`gadt-kinds`: declarations in GADT syntax and types with their kinds). `probes/` are E5's probe files (results/E5/probes/cases of the haskell2010
drafts) whose resolution `resolution.sml` holds to GHC's.
