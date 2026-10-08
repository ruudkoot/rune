# The HaMLet differential

Judge 2 of *Testing runespec* (`docs/plans/specification.md`): HaMLet 2.0.1
is the other executable reading of the Definition, and every program of
`tests/lang` and `tests/errors` that `tests/spec-skip.txt` leaves in was run
through it by the oracle harness, with the wrapper `tests/spec/oracle-hamlet.sh`
standing in for the oracle (decision D10: stdout by `cmp`, the exit code,
the first line of stderr, and the warnings through `tests/spec/normalise.sh`
and `tests/spec/kinds.txt`):

    sh tests/run-spec.sh --oracle "sh tests/spec/oracle-hamlet.sh" \
       --out tests/out/spec-hamlet > tests/out/spec-hamlet.log

Run on 2026-10-08 (the log's time). The summary line is

    run-spec: passed 218, failed 74, skipped 46, holes 0

This file says, for each of the 74, why. What HaMLet printed is under
`tests/out/spec-hamlet/NAME.hamlet.stderr` and `.hamlet.stdout`; HaMLet's
positions are `FILE:L.C-L2.C2:` and the wrapper kept `L:C` as they were
when this table was made. After it, the same day, the wrapper was changed
to add 1 to HaMLet's 0-based column and `tests/spec/kinds.txt` to read
`duplicate variable x` as `duplicate-variable` (the POSITION and HARNESS
findings below); the rerun gives

    run-spec: passed 221, failed 71, skipped 46, holes 0

the three rows that now pass being the two POSITION rows that differed
by the base alone and the HARNESS row.

Facts about the installed HaMLet that the rows depend on, each with its
source:

* It is the MLton build (`~/.local/rune-hosts/hamlet-2.0.1/bin/hamlet`
  execs `hamlet-mlton`; `~/.local/rune-hosts/src/hamlet-2.0.1.log:18`),
  so `int` and `word` are 32 bits, not the 31 of an SML/NJ build:
  `basis.int_ops.hamlet.stdout` line 4 prints `Int.precision`, `maxInt`,
  `minInt` as `32 2147483647 ~2147483648`. Its `Int.sml:11-13` and
  `Word.sml:14` take these from the host.
* Its Basis is HaMLet's own `basis/` plus eight files that are not in the
  2.0.1 sources (`~/.local/rune-hosts/hamlet-2.0.1/basis` against
  `~/.local/rune-hosts/src/hamlet-git/basis`): `Date`, `Host`, `IntInf`,
  `OSHost`, `Posix`, `SysWord`, `Time`, `Timer`, a local bridge to MLton's
  primitives (`Host.sml:1-4`). `IntInf.int` there is `datatype int = I of
  string` (`IntInf.sml:8-10`) and `LargeInt = IntInf` (`LargeInt.sml:7`).
  There is no `Int64`, `Word64`, `Real32`, `WideChar`, `WideString`,
  `PackWord*`, `PackReal*`, `TextPrimIO` or `Unix`.
* Its columns count from 0 (`parse/LocLexer.sml:23`, `val col = ref 0`);
  Rune's and the tests' count from 1.
* Its evaluator is the Definition's rules interpreted directly, with no
  tail calls and no care for speed (`doc/Manual.tex:73`, `:408`).
* Its overloading classes are the book's (`lib/StaticLibrary.sml:34-43`:
  Int = {int}, Word = {word, word8}, Num = Word ∪ Real ∪ Int), and `~` has
  the scheme `num -> num` (`:80`, `:125`), not Figure 27's realint.

Eight small probes were run for the rows that needed them, as
`ulimit -v 2000000; nice -n 19 timeout 60 sh tests/spec/oracle-hamlet.sh`
on one-line programs:

| Probe | Program | HaMLet |
|---|---|---|
| h1 | `val () = (raise Fail "x") handle Fail _ => () \| Fail "y" => ()` | no warning, exit 0 |
| h2 | `val f = fn (Fail _) => () \| (Fail "y") => ()` | `1:28: warning: redundant match rule`, `1:11: warning: match not exhaustive` |
| h3 | `val () = (raise Fail "x") handle Fail _ => () \| _ => () \| Fail _ => ()` | no warning, exit 0 |
| f1 | `val v = let val g = fn {x, y, ...} => x + y : int in g {x = 1, y = 2, z = "z"} end` | accepted (f5, the same with a print, prints 3) |
| f2 | `val w = let fun sel {a, ...} = a in sel {a = "a", b = 1} end` | `1:20: error: unresolved flexible record type` |
| f3 | `val w = let val sel = fn {a, ...} => a in sel {a = "a", b = 1} end` | `1:25: error: unresolved flexible record type` |
| f4 | `fun getX r = #x r` then `val a = getX {x = 1, y = "one"}` | `1:14: error: unresolved flexible record type` |

The classes are the roadmap's: READING (the book leaves the point open or
is defective, and Rune and HaMLet chose differently), BOOK-DECIDED (one of
the two is wrong by the book), HAMLET-GAP (HaMLet's Basis or its 32-bit
integers do not cover the program), POSITION (the same warning kinds at
different positions), KIND-GRANULARITY (HaMLet reports a coarser kind for
the same rejection), HAMLET-FAILURE (HaMLet's own exception or heap
exhaustion), RUNE-EXTENSION (the program uses what SML '97 does not have).
One row fits none of them and is marked HARNESS: the normaliser's table
misfiles HaMLet's wording.

## The rows

| Program | The test expects (Rune) | HaMLet | Class | Rule, section or item | Note |
|---|---|---|---|---|---|
| basis.commandline_args | `one,two,three` and `3` | `-b <basis>,-x,tests/lang/basis.commandline_args.sml` and `4` | HAMLET-GAP | Basis `CommandLine.arguments` | `basis/CommandLine.sml:10` returns the host's own argument vector; `hamlet -x` has no program arguments, so the wrapper drops `ARGS` (its head says so). |
| basis.date_calendar | seven calendar lines | rejected: `18:19: unknown identifier Date.fromString` | HAMLET-GAP | Basis `Date.fromString` | the installed `Date.sml` (a local addition) has `scan` (line 154) and no `fromString`; lines 1-17 elaborate. |
| basis.int64_ops | twelve lines | rejected: `1:16: unknown identifier Int64.toString` | HAMLET-GAP | `Int64`, `FixedInt`, `Int64Vector` | none in HaMLet's Basis. |
| basis.int_ops | line 4 `63 4611686018427387903 ~4611686018427387904` | line 4 `32 2147483647 ~2147483648`; the other five lines agree | HAMLET-GAP | `Int.precision`, `Int.maxInt`, `Int.minInt` (implementation-defined by the Basis) | 32-bit `int` of the MLton build (`Int.sml:11-13`). |
| basis.intinf_arith | 32 lines | rejected: `40:31: special constant out of range` | HAMLET-GAP | 32-bit `word`; `ElabCore.sml:121` | `0wx7FFFFFFFFFFFFFFF` on line 40; the IntInf arithmetic above it is not reached. |
| basis.os.path_rules | `/ relative to /` (and `/.`, `/..`) `-> .`; `join (split /a) -> /a`; `join (split /) -> /` | `..` for the three; `//a` and `//` (diff lines 36-38, 50-51) | HAMLET-GAP | Basis `OS.Path.mkRelative`, `OS.Path.joinDirFile` | `basis/OS_Path.sml:189-207` maps the root's one empty arc of `relativeTo` to `..`; `:85-92` keeps the root's empty arc in front of `file`; both contradict the Basis page's tables, which the test transcribes. |
| basis.os.process_atexit | three lines | rejected: `3:9: unknown identifier OS.Process.atExit` | HAMLET-GAP | Basis `OS.Process.atExit` | `basis/OS_Process.sml` has `exit` and `terminate` (line 24), no `atExit`. |
| basis.real_stored | 24 lines | rejected: `6:69: unknown identifier PackWord64Big.subVec` | HAMLET-GAP | `PackWord64Big`, `PackRealBig` | not in HaMLet's Basis. |
| basis.string_ops | line 4 `truetruetruefalsetrue`, line 6 `LGEtruefalse`, line 11 `0,1,21073741823` | `truetruefalsefalsetrue`, `LGEtruetrue`, `0,1,22147483647` | HAMLET-GAP | Basis `String.isSubstring`, `String.>=`, `String.maxSize` | `basis/String.sml:72` tests `i + size s1 < size s2` (for `<=`) and `:77` compares `sub(s1, i)` (for `sub(s1, j)`), so `isSubstring "ell" "hello"` is false; `:96` defines `op>=` as `op<=`; `maxSize` is the host's (`:16`). The first two are HaMLet Basis bugs, present in the 2.0.1 sources too. |
| basis.textio_flush_at_exit | two lines | rejected: `4:8: unknown identifier TextPrimIO.WR` | HAMLET-GAP | `TextPrimIO`, `TextIO.StreamIO.mkOutstream` | not in HaMLet's Basis. |
| basis.time_arithmetic | seven lines | rejected: `3:8: type mismatch on application` (`Time.fromSeconds 90`) | HAMLET-GAP | Basis overloading of integer constants at `LargeInt.int`; Appendix E.1; `StaticLibrary.sml:34` | the installed `Time.sml:46` has `fromSeconds : IntInf.int -> time` and `90` is `int` alone: HaMLet's class Int is `{int}`, the book's; the Basis extends it to every integer type and E.1 allows that (reading E.scon). `ElabCore.sml:245`. |
| basis.word64_ops | fifteen lines | rejected: `1:16: unknown identifier Word64.toString` | HAMLET-GAP | `Word64`, 64-bit `LargeWord`, `PackWord*` | not in HaMLet's Basis. |
| basis.word_ops | six lines | rejected: `1:124: special constant out of range` | HAMLET-GAP | 32-bit `word`; `ElabCore.sml:121` | `0wx7FFFFFFFFFFFFFFF` on line 1. |
| lex.int64_literals | seven lines | rejected: `2:16: unknown identifier Int64.toString` | HAMLET-GAP | `Int64`, `Word64` | not in HaMLet's Basis. |
| lex.int_literals | two lines | rejected: `2:70: special constant out of range` | HAMLET-GAP | 32-bit `int`; `ElabCore.sml:121` | `~4611686018427387904` and `4611686018427387903` exceed 32 bits. |
| lex.word_literals | two lines | rejected: `2:30: special constant out of range` | HAMLET-GAP | 32-bit `word` | `0wx7FFFFFFFFFFFFFFF`. |
| rt.int64_homes | eleven lines | rejected: `11:13: unknown type Word64.word` | HAMLET-GAP | `Word64` | not in HaMLet's Basis. |
| rt.int64_overflow | 24 lines | rejected: `2:16: unknown identifier Int64.maxInt` | HAMLET-GAP | `Int64` | not in HaMLet's Basis. |
| rt.overflow_checked | eight lines | rejected: `10:31: special constant out of range` | HAMLET-GAP | 32-bit `word` and `int` | `0wx7FFFFFFFFFFFFFFF` on line 10; line 7's `4611686018427387903` would differ as well. |
| rt.exit_status | `exiting with 3`, status 3 | rejected: `2:9: unknown identifier Unix.exit` | HAMLET-GAP | Basis `Unix` | not in HaMLet's Basis (`Posix.sml` is a local addition without it). |
| rt.deeprec_stack | `20000100000` and `200000` | exit 1: `uncaught exception Overflow` at `2.30-2.45` (`n + sumTo (n - 1)`) | HAMLET-GAP | 32-bit `int` | the sum passes 2^31 - 1 at n = 65536; this is `+` overflowing, not the stack. |
| ty.overload.default_wordneg | `7FFFFFFFFFFFFFFB` and `7FFFFFFFFFFFFFFF` (lines 1, 3) | `FFFFFFFB` and `FFFFFFFF`; lines 2, 4, 5 agree | HAMLET-GAP | 32-bit `word`; Figure 27 | HaMLet accepts `~` at `word` as Rune does: `StaticLibrary.sml:125` gives `~` the scheme `sigmaNum1` (`num -> num`, `:80`; Num = Word ∪ Real ∪ Int, `:41`), where Figure 27 (`overloading.tex:89`) says realint -> realint. Not a Rune-against-HaMLet reading; M3-STATUS's "HaMLet differs too" is wrong on this point. |
| ty.overload.literal_intinf | eight lines | rejected: `3:4: type mismatch between pattern and expression` (`val a : IntInf.int = 123456789012345678901234567890`) | HAMLET-GAP | Basis overloading of integer constants at `IntInf.int`; Appendix E.1; `StaticLibrary.sml:34`, `IntInf.sml:8-10` | the constant is typed `int` (class Int = {int}) and `IntInf.int` is a local datatype; `ElabCore.sml:446`. Reading E.scon, as `basis.time_arithmetic`. |
| ty.overload.literal_real32 | seven lines | rejected: `4:14: unknown type Real32.real` | HAMLET-GAP | `Real32` | not in HaMLet's Basis. |
| ty.overload.literal_wide | seven lines | rejected: `6:25: invalid string` (`#"\U0001F600"`) | RUNE-EXTENSION | Section 2.2 (`syncor.tex:92`: `\uxxxx` is the only hexadecimal escape); `Lexer.lex:138-139`, `:237` | `\UXXXXXXXX` is the Basis Library's extension of the Definition's lexical syntax; HaMLet's lexer knows `\uxxxx` alone, so the `"` that opens the constant is `invalid string`. Line 5's `#"é"` passed. `WideChar` and `WideString` are absent from HaMLet's Basis too (a HAMLET-GAP behind this one). |
| dec.datatype.poly_astra-case-nesting | nonexhaustive-match@2:31 (the `case`) | nonexhaustive-match@2:43 (the match `true => fn x => x+2`) | POSITION | 4.11 item 2; `CheckPattern.sml:329` | same kind; HaMLet reports `loc(annotation match)`, Rune the `case` keyword; HaMLet's columns count from 0. |
| dec.datatype.poly_astra-case-warnings | redundant-match@2:57, nonexhaustive-binding@3:17 | redundant-match@2:56, nonexhaustive-binding@3:16 | POSITION | `CheckPattern.sml:326`, `:342` | same kinds and same targets (the redundant rule, the pattern); only the column base differs. |
| dec.datatype.poly_astra-list-types | nonexhaustive-binding@9:17 | nonexhaustive-binding@9:16 | POSITION | `CheckPattern.sml:342` | column base only. |
| dec.datatype.poly_astra-list-warnings | redundant-match@1:69, nonexhaustive-binding@2:17, nonexhaustive-match@3:17 (the `fn`) | @1:68, @2:16, @3:19 (the match `[x] => x`) | POSITION | as above | the first two by the base, the third by the target. |
| dec.fun.clauses_astra-fun-literal-pattern | nonexhaustive-match@1:5 (the name `f`) | @1:6 (the clauses `true = 1`) | POSITION | 4.11 item 2, the fvalbind derived form | for `fun`, HaMLet's region is the clause list, Rune's the function's name. |
| dec.fun.clauses_astra-function-clause-nesting | nonexhaustive-match@1:9, @4:9 (the `fn`s) | @1:11, @4:11 (the matches) | POSITION | | |
| dec.fun.clauses_astra-function-clause-warnings | nonexhaustive-match@1:5, redundant-match@2:65, redundant-match@3:31, nonexhaustive-match@4:5 | @1:13, @2:64, @3:30, @4:15 | POSITION | | the two redundant rules differ by the base, the two matches by the target. |
| dec.fun.clauses_astra-refutable-functions | nonexhaustive-match@2:15 (`fn`), @3:5 (`add`) | @2:17, @3:8 | POSITION | | |
| exp.fn_astra-fn-literal-pattern | nonexhaustive-match@1:9 (`fn`) | @1:11 (`0 => 1`) | POSITION | | |
| rt.exn.uncaught_astra-function-clause-argument-failure | nonexhaustive-match@1:5; `second`; exit 1 `uncaught exception Div` | @1:6; the rest agrees | POSITION | | |
| rt.exn.uncaught_astra-match-case | nonexhaustive-match@1:9 (`case`); exit 1 `Match` | @1:18; the rest agrees | POSITION | | |
| rt.exn.uncaught_astra-match-curried | @2:5 | @2:6 | POSITION | | stdout and `Match` agree. |
| rt.exn.uncaught_astra-match-fn | @1:9 | @1:11 | POSITION | | |
| rt.exn.uncaught_astra-match-list-fn | @1:9 | @1:11 | POSITION | | |
| rt.exn.uncaught_astra-match-list | @1:9 (`case`) | @1:19 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-correlated | @1:5 | @1:6 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-curried | @1:5 | @1:6 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-fn | @1:9 | @1:11 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-fun | @1:5 | @1:6 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-nested-fn | @1:9 | @1:11 | POSITION | | |
| rt.exn.uncaught_astra-match-multiple-no-retry | @1:19 (the inner `fn`) | @1:21 | POSITION | | |
| ty.exhaustive_warnings | seven warnings, among them redundant-match@10:64 on the `handle` match | six: nothing on line 10; the others at 3:6, 5:6, 7:51, 9:17, 12:10, 14:8 | BOOK-DECIDED (HaMLet) | 4.11 item 2 (`statcor.tex:1372-1379`); `ElabCore.sml:258-267` (rule 10), `:279-285` (rule 12) | HaMLet queues a match for `CheckPattern.checkMatch` only in rule 12 (`push(#matches D, ...)` in `FNExp`); rule 10's `HANDLEExp` never does. The book asks irredundancy of every match. Probes h1 and h3 (a `handle` with a redundant rule, no warning) against h2 (the same exception patterns under `fn`, `redundant match rule`) show it is the `handle`, not Rossberg's reservation about exception constructors. The six other warnings differ in position as the POSITION rows do. |
| dec.fun.clauses_astra-tail-loop | `42` | exit 2: `Out of memory. Unable to allocate heap with 3,502,616,576 bytes.` | HAMLET-FAILURE | `doc/Manual.tex:73` | a million nested evaluations of rule 108 in `EvalCore.sml`, which has no tail calls. |
| exp.while_loop | `10 5` then `0` | `10 5`, then out of memory | HAMLET-FAILURE | as above | the `while` derived form's recursion of a million steps. |
| rt.deeprec_closure | two lines | out of memory | HAMLET-FAILURE | as above | 200000-deep non-tail recursion through a closure. |
| rt.tailcall_loop | three lines | out of memory | HAMLET-FAILURE | as above | ten million tail calls. |
| mod.include_basic | `10` and `42` | exit 2: `hamlet: unhandled internal exception Empty` | HAMLET-FAILURE | Appendix A Figure 19, `include sigid1 ... sigidn`; `DerivedFormsModule.sml:119-126`, `Annotation.sml:34` | the derived form's last step is `INCLUDEMULTISpec [] @@ overAll []`, and `overAll [] = raise Empty`: every `include` of two or more signature identifiers crashes HaMLet 2.0.1 before elaboration. |
| err.include_second_unbound | rejected, unbound-identifier (`unbound signature: NOPE`) | `hamlet: unhandled internal exception Empty` (kind oracle-failure) | HAMLET-FAILURE | as above | the same crash, before `NOPE` is looked up. |
| dec.fun.clauses_astra-function-clause-constructor-shadow | `42` and `42` | exit 1: `uncaught exception Bind` at `2.4-2.5` (`fun A`) | READING R1 | rule 26's comment (`statcor.tex:958-960`) against rule 126 (`dyncor.tex:231-253`); Rossberg, Section 4.10, the item on rule 26 | both elaborate it (`C + VE` overwrites the status of `A`); HaMLet evaluates the recursive valbind in `E` (`EvalCore.sml:373-378`), where `A` is still a constructor, so the pattern `A` is a constant pattern and rule 125 raises `Bind`. Rune binds a variable. |
| exp.fn_astra-constructor-scope | `42` three times | exit 1: `uncaught exception Bind` at `4.4-4.5` (`fun C n = n+2` after `datatype t = C of int`) | READING R1 | as above | as above. |
| ty.record.flex_program | `1twon4` and `v` | rejected: `4:14: unresolved flexible record type` (`#x r` in `fun getX r = #x r`) | READING R2 | 4.11 item 1 (`statcor.tex:1360-1369`); Rossberg, Section 4.11, item 1; `ElabCore.sml:83-101` | HaMLet closes a row at the end of its top-level declaration, and sooner at an inner value declaration whose generalisation it would affect; `fun getX` ends with `#x r` open. Rune closes it by the end of the program and resolves a generalised record by each use (probe f4 is this row in two lines). |
| ty.record.flex_resolved | `3` and `a` | rejected: `3:20: unresolved flexible record type` (`{a, ...}` of `fun sel` inside a `let`); line 1 passes | READING R2 | as above | probes f1-f3: with `x + y : int` nothing undetermined would be quantified at `val g`, so the open row is handed to the enclosing top-level declaration (`push(parent, ...)`, `:99`) and the use closes it there; `fun sel {a, ...} = a` would quantify the type of `a`, so `escapes` (`:85-87`) makes it an error at `sel`. |
| dec.datatype_free-tyvar | four lines | rejected: `8:20: free type variables in datatype binding` (`T of 'a * 'b` inside `fun 'a f`) | READING R3 | Section 4.4 (`statcor.tex:254-257`, the closedness sentence deleted in 1997); Rossberg, Section 2.9, "An important syntactic restriction is missing"; `SyntacticRestrictionsCore.sml:249-258` | the 1997 book requires nothing of a datbind's type variables; Rossberg's fix requires each to be in the tyvarseq, which HaMLet checks against the tyvarseq alone (`U1`); Rune, and the oracle's restriction `4.4.closed`, also admit a variable scoped by an enclosing value declaration (4.6), as the book's rule 20 admits `exception E of 'a`. |
| ty.tyvar.explicit_scoping | five lines | rejected: `20:19: free type variables in datatype binding` (`datatype box = Box of 'a` inside `fun 'a wrap`) | READING R3 | as above | `exception Boxed of 'a` on line 19 passes HaMLet; the datatype on line 20 does not. |
| err.abstype_noeq | equality-type (`type t does not admit equality`) | type-mismatch (`2:13: type mismatch on application`) | KIND-GRANULARITY | rule 19 (`Abs`), Section 4.4; `ElabCore.sml:245`, `Type.sml:399-407` | HaMLet types `=` as `''a * ''a -> bool` and unifies; the equality attribute fails inside `Type.unify` (`propagate'`, the `admitsEquality` branch) and rule 8's handler reports the application. |
| err.duplicate_pattern_var | duplicate-variable (`duplicate variable 'x' in pattern`) | `1:7: duplicate variable x`, normalised to duplicate-binding | HARNESS | rules 39 and 43 (a side condition since 1997); `tests/spec/kinds.txt` | the same kind in substance. HaMLet's message has no quote after `variable`, so Rune's entry `duplicate-variable` / `duplicate variable '` does not match it and Rune's `duplicate-binding` / `duplicate ` does, first match winning, before HaMLet's `duplicate-variable` / `duplicate variable` lower in the table. `normalise.sh --kind` gives duplicate-binding for HaMLet's line and duplicate-variable for the test's text. |
| err.eqtype_datatype | equality-type | type-mismatch (`2:22: type mismatch on application`) | KIND-GRANULARITY | Section 4.4; `Type.sml:403-407` | `t` with a function-typed constructor does not admit equality. |
| err.eqtype_exn | equality-type | type-mismatch (`1:14`) | KIND-GRANULARITY | Section 4.4 | `exn` does not admit equality. |
| err.eqtype_fn | equality-type (`function types do not admit equality`) | type-mismatch (`1:20`) | KIND-GRANULARITY | Section 4.4; `Type.sml:396-397` | a `FunType` under an equality demand raises `Unify`. |
| err.eqtype_opaque | equality-type | type-mismatch (`2:12`) | KIND-GRANULARITY | rule 64 (an opaque type name without the attribute) | |
| err.eqtype_overload | equality-type (`overloaded operator`) | type-mismatch (`1:35`, `x / y = x`) | KIND-GRANULARITY | Appendix E; `StaticLibrary.sml:131` (`/` at `real` only) | `x` is an equality variable from `x = y`; `/` forces `real`, which has no equality. |
| err.eqtype_real | equality-type | type-mismatch (`1:12`) | KIND-GRANULARITY | Section 4.4 | |
| err.eqtype_tyvar | equality-type (`explicit type variable 'a does not admit equality`) | type-mismatch (`1:22`) | KIND-GRANULARITY | Section 4.4; `Type.sml:390-391` | a `TyVar` without the attribute under an equality demand raises `Unify`. |
| err.functor_body_illtyped | overload (`overloaded operator not defined at type t`) | type-mismatch (`1:62: type mismatch on application`) | KIND-GRANULARITY | Appendix E; `Type.sml:379-380` (`OverloadingClass.member` fails) | `X.t` is not in Num; the failure is the overloaded variable's, reported as rule 8's. |
| err.opaque_abstract | overload | type-mismatch (`2:12`) | KIND-GRANULARITY | as above | `S.t + 1`. |
| err.ty_astra-datatype-outer-escape | type-escape (`local datatype escapes its scope`) | type-mismatch (`1:45: type mismatch between different matches`, the `if`) | KIND-GRANULARITY | rules 4 and 17 (`t ∉ T of C`); `Type.sml:399-401`, `ElabCore.sml:299` | HaMLet stamps each type name with its time and refuses to unify an older undetermined type (that of `x`) with a type naming a younger `t` (`Stamp.compare(TyName.time t, time) = GREATER => raise Unify`); the `if` derived form's match reports it. Rune names the escape. |
| err.ty_local-outer-variable | type-escape | type-mismatch (`1:50: type mismatch between different matches`) | KIND-GRANULARITY | as above | |
| err.tyvar_distinct | rigid-tyvar (`explicit type variables 'a and 'b are distinct`) | type-mismatch (`1:38: type mismatch between different matches`) | KIND-GRANULARITY | Section 4.6, rule 15; `Type.sml:338-339` (two `TyVar`s unify only when equal) | |
| err.tyvar_rigid | rigid-tyvar (`explicit type variable`) | type-mismatch (`1:19: type mismatch on application`) | KIND-GRANULARITY | as above; `Type.sml:390` | `x : 'a` against `int`. |

## By class

| Class | Rows |
|---|---|
| HAMLET-GAP | 24 |
| POSITION | 21 |
| KIND-GRANULARITY | 14 |
| READING | 6 (three distinct readings) |
| HAMLET-FAILURE | 6 |
| BOOK-DECIDED | 1 |
| RUNE-EXTENSION | 1 |
| HARNESS | 1 |

### READING (6 rows, 3 readings)

Three places where the book is open or defective and the two chose
differently. The four readings M3 named (`tools/spec-proto/M3-STATUS.md`)
were `val rec` over a constructor, `~` at word, flexible records closed per
top-level declaration, and `4.4.closed`; the differential confirms the
first and shows the third and fourth as two-sided (HaMLet is stricter than
the oracle on both), and shows the second is not a HaMLet difference at all
(`ty.overload.default_wordneg` above).

**R1. A recursive value binding over a constructor in scope** (rule 26
against rule 126). The comment on rule 26 (`statcor.tex:958-960`): "Also
note that C + VE may overwrite identifier status. For example, the program
`datatype t = f; val rec f = fn x => x;` is legal." Rule 126 evaluates the
valbind of `rec valbind` in `E` and only afterwards takes `Rec VE`, so the
pattern `f` is matched with `f`'s status in `E`, a constructor, and rule
125 raises `Bind`. Rossberg (Section 4.10, the item on rule 26): "It
clearly is an ill-design to infer inconsistent identifier status in the
static and dynamic semantics ... Most implementations do not implement the
'correct' dynamic semantics." HaMLet does (`EvalCore.sml:373-378`); Rune
binds the variable. `docs/language.md` does not document it (its `dec.valrec`
and `pat.var` rows say nothing of a constructor named by a `val rec`
pattern); `~/notes/grok/ambiguities.md` item 8 and M3-STATUS do. Rows:
`dec.fun.clauses_astra-function-clause-constructor-shadow`,
`exp.fn_astra-constructor-scope`.

**R2. How far the context reaches for a flexible record** (4.11 item 1).
The book: "the program context must determine uniquely the domain
{lab1, ..., labn} of its row type ... For this purpose, an explicit type
constraint may be needed." Rossberg (Section 4.11, item 1): the context
"should thus be restricted to at least the innermost value declaration
surrounding the flexible record pattern", because generalisation must know
what it quantifies over. Three readings are now in play: HaMLet's (the end
of the top-level declaration, and sooner at any inner value declaration
whose generalisation the open row would affect, `ElabCore.sml:83-101`); the
oracle's `4.11.records` (the end of the top-level declaration; it accepts
`ty.record.flex_resolved`, which M3-STATUS does not list among its
failures); and Rune's (the end of the program, a generalised record resolved
by its uses, its label set shared and the unmentioned field types per use).
`docs/language.md` documents Rune's in the Deviations table ("Flexible
records"). Rows: `ty.record.flex_program`, `ty.record.flex_resolved`.

**R3. Which type variables a datbind may mention** (Section 4.4). The 1990
sentence "it must be closed, i.e. tyvars(τ) ⊆ α(k)" was deleted in 1997
(`statcor.tex:254-257`, a `\deletion`), and Rossberg (Section 2.9) lists the
missing restriction: "Any tyvar occurring on the right side of a typbind or
datbind of the form tyvarseq tycon = ... must occur in tyvarseq", analogous
to 3.5 item 4. HaMLet implements exactly that
(`SyntacticRestrictionsCore.sml:249-258`, against `U1`, the tyvarseq). Rune
admits as well a variable implicitly scoped at an enclosing value
declaration (4.6), the way the book's own rule 20 admits `exception E of
'a` (`statcor.tex:919-920`, and HaMLet accepts `exception Boxed of 'a` on
line 19 of `ty.tyvar.explicit_scoping`). The oracle's restriction
`4.4.closed` is written in Rune's form. `docs/language.md` documents Rune's
in the `ty.tyvar.explicit` row's note ("must be bound (by the tyvarseq, an
enclosing value declaration, or implicitly in val specifications)"), not in
the Deviations table. Rows: `dec.datatype_free-tyvar`,
`ty.tyvar.explicit_scoping`.

### BOOK-DECIDED (1 row)

HaMLet is wrong by 4.11 item 2 on `ty.exhaustive_warnings`: "In a match of
the form pat1 => exp1 | ... | patn => expn the pattern sequence pat1, ...,
patn should be irredundant ... The compiler must give warning on violation
of these restrictions". A `handle match` is a match (Figure 4). HaMLet
checks only the matches of rule 12 (`ElabCore.sml:279-285`), never rule
10's (`:258-267`); probes h1 to h3 separate this from Rossberg's reason 2
(exception constructors may be aliased), since HaMLet does report the same
exception patterns under `fn`. Rune's reading is the book's and
`docs/language.md` says so (`ty.exhaustive`: "redundant rules in any match
including `handle`").

### HAMLET-GAP (24 rows)

* 32-bit `int` and `word` (8): `basis.int_ops`, `basis.intinf_arith`,
  `basis.word_ops`, `lex.int_literals`, `lex.word_literals`,
  `rt.overflow_checked`, `rt.deeprec_stack`, `ty.overload.default_wordneg`.
  Five are a constant beyond 32 bits (`ElabCore.sml:121`, by Appendix E.1's
  "a compile-time error if the constant does not ... denote a value within
  the machine representation chosen for the type"), one an `Overflow`, two
  the printed width.
* Structures HaMLet's Basis has not got (11): `Int64` (4 rows), `Word64` (3
  rows, two shared with `Int64`), `Real32`, `Unix`, `PackWord64Big` and
  `PackRealBig`, `TextPrimIO`, `OS.Process.atExit`, `Date.fromString`.
* Bugs in HaMLet's Basis (2): `OS.Path.mkRelative` and `joinDirFile` at the
  root (`basis.os.path_rules`), `String.isSubstring` and `String.>=`
  (`basis.string_ops`, which also prints the host's `String.maxSize`).
* The Basis Library's overloading of integer constants at `LargeInt.int` and
  `IntInf.int` (2): `basis.time_arithmetic`, `ty.overload.literal_intinf`.
  HaMLet's class Int is the book's `{int}`; Appendix E.1 lets a library
  widen it and the Basis does, HaMLet's Basis does not. This is the oracle's
  reading E.scon seen from the other side.
* Program arguments (1): `basis.commandline_args`.

### POSITION (21 rows)

The same kinds, the harness's `KIND@LINE:COL` differing. Two conventions
are at work:

* HaMLet's column counts from 0 (`LocLexer.sml:23`) and the wrapper copies
  it; Rune's and the tests' count from 1. Every redundant-match and
  nonexhaustive-binding position in the 21 rows is this and nothing else
  (both report the redundant rule, `CheckPattern.sml:326`, and the pattern,
  `:342`). Two rows are this alone:
  `dec.datatype.poly_astra-case-warnings`, `dec.datatype.poly_astra-list-types`.
* For nonexhaustive-match HaMLet reports the match's region
  (`CheckPattern.sml:329`, `loc(annotation match)`): for `fn` and `case`
  the first rule's pattern, for `fun` the first clause's first atpat. Rune
  reports the `fn` or `case` keyword, or the function's name for `fun`. The
  other 19 rows carry at least one of these.

### KIND-GRANULARITY (14 rows)

HaMLet has two wordings for every failure of `Type.unify`: `type mismatch
on application` (rule 8, `ElabCore.sml:245`) and `type mismatch between
different matches` (rule 13, `:299`; the `if` derived form is a match).
Underneath them the test's finer kind is found in `Type.sml`: the equality
attribute (`:390-391`, `:396-397`, `:403-407`; eight rows, the
`err.eqtype_*` family and `err.abstype_noeq`), an overloaded variable
outside its class (`:379-380`; `err.functor_body_illtyped`,
`err.opaque_abstract`), a type name younger than the undetermined type it
would enter (`:399-401`; `err.ty_astra-datatype-outer-escape`,
`err.ty_local-outer-variable`), and an explicit type variable against
another type (`:338-339`, `:390`; `err.tyvar_distinct`, `err.tyvar_rigid`).
Every one is the same rejection by the same rule; HaMLet's `Manual.tex:73`
says its messages are "rudimentary, to avoid complicating the
implementation".

### HAMLET-FAILURE (6 rows)

Four heap exhaustions of the direct interpreter (`EvalCore.sml` has no tail
calls; `Manual.tex:73`, `:408`): `dec.fun.clauses_astra-tail-loop`,
`exp.while_loop`, `rt.deeprec_closure`, `rt.tailcall_loop`. Two are one
bug of HaMLet 2.0.1: `include sigid1 ... sigidn` with n >= 2 ends in
`overAll []` and `Empty` (`DerivedFormsModule.sml:124`, `Annotation.sml:34`):
`mod.include_basic`, `err.include_second_unbound`. The second hides the
rejection the test expects.

### RUNE-EXTENSION (1 row)

`ty.overload.literal_wide` uses the Basis Library's `\UXXXXXXXX` escape,
which Section 2.2 does not have (`syncor.tex:92` lists `\uxxxx` only);
behind it, `WideChar` and `WideString` are a HAMLET-GAP.

### HARNESS (1 row)

`err.duplicate_pattern_var`: the kinds table's precedence misfiles HaMLet's
`duplicate variable x` as duplicate-binding (its `duplicate ` entry of
Rune's section comes before HaMLet's `duplicate variable` entry). Not a
difference between the two compilers.

## What the runespec oracle should do

The rule of the roadmap: the sml97 layer follows the book, or HaMLet's
reading where the book is silent; the Rune layer of M10 carries Rune's.
`spec/sml97/core.rs` already names the readings 2.instantiate, 15.close,
17.fresh, 99/130.fresh, E.default, E.scon, 4.11.records and 4.11.warnings,
and the restrictions 2.9.* and 4.11.*, 4.4.closed.

* **R1, `val rec` over a constructor.** The sml97 layer keeps rule 126 as
  written: the oracle already prints `uncaught exception Bind` on both rows
  (M3-STATUS), which is HaMLet's verdict and the book's formal one. The Rune
  layer carries a new reading, proposed name **`126.rebind`**: "the valbind
  of `rec valbind` is matched with the status of `E + VE`, so a pattern
  variable that names a constructor of `E` binds a variable, as rule 26's
  comment reads the static side". Its note cites Rossberg's item.
* **R2, flexible records.** The book is silent on the extent of the
  context, so the sml97 layer's **`4.11.records`** should take HaMLet's
  closing point, which is also Rossberg's lower bound: closed at the end of
  the top-level declaration, and at any inner value declaration whose
  closure would otherwise quantify a type the open row occurs in (the
  `escapes` test of `ElabCore.sml:85-87`). `ty.record.flex_program` stays
  rejected and `ty.record.flex_resolved` moves from passing to rejected at
  line 3, as under HaMLet. The Rune layer carries a new reading, proposed
  name **`4.11.program`**: "a row is closed by the end of the program; a
  generalised flexible record is resolved by any of its uses, its label set
  shared among them and the types of the labels it did not mention
  determined per use" (the Deviations row of `docs/language.md`).
* **R3, type variables of a datbind.** The book is silent (the sentence was
  deleted), so the sml97 layer's restriction **`4.4.closed`** should be
  narrowed to Rossberg's and HaMLet's form, `tyvars τ ⊆ α(k)` with the
  tyvarseq alone; `err.tyvar_unbound_type` is rejected under both forms,
  and `dec.datatype_free-tyvar` and `ty.tyvar.explicit_scoping` become Rune
  layer programs. The Rune layer carries a new reading, proposed name
  **`4.4.scoped`**: "a typbind or datbind may also mention a type variable
  implicitly scoped at an enclosing value declaration (4.6), as rule 20
  lets an exbind". The existing comment in `core.rs` ("Rune and HaMLet both
  reject it") is right for `type t = 'a list` and should say that HaMLet
  rejects the scoped case as well.
* **`~` at word.** Not a HaMLet difference: HaMLet's `StaticLibrary.sml:125`
  types `~` at num as Rune does, against Figure 27. The oracle's `basis
  overloading` follows Figure 27; the Rune layer carries `~` at word
  (M3-STATUS item 3), and the HaMLet comparison of this row is settled by
  the word width alone.
* **E.scon and the Basis's classes.** HaMLet, the book and the oracle agree
  that an integer constant is of the class Int = {int}. The Rune layer
  extends the classes (`IntInf.int`, `Int64.int`, `Real32.real`, the wide
  types) through `basis overloading` as M3-STATUS item 3 plans, under the
  existing reading E.scon; `basis.time_arithmetic` and
  `ty.overload.literal_intinf` then follow Rune in that layer and stay
  HaMLet gaps in this one.
* **4.11.warnings and restriction 4.11.match.** The sml97 layer stays with
  the book: every match, `handle` included, is checked for irredundancy.
  `ty.exhaustive_warnings` is filed against HaMLet.
* **Positions.** `oracle-hamlet.sh` should add one to HaMLet's column
  (`LocLexer.sml:23` counts from 0); that alone turns two rows green and
  makes every redundant-match and nonexhaustive-binding position agree. The
  match-against-keyword convention for nonexhaustive-match (19 rows) is a
  convention, not a reading: the harness can compare that one kind by line
  for the HaMLet oracle, or the row stays documented here. The runespec
  oracle itself already reports Rune's positions (M3-STATUS: 140 of 152
  Core programs pass).
* **Kinds.** HaMLet's `type mismatch on application` and `type mismatch
  between different matches` stand for equality-type, overload, rigid-tyvar
  and type-escape as well. The runespec oracle's wordings in `kinds.txt` are
  already as fine as Rune's; for the HaMLet comparison the harness could
  accept type-mismatch where the test expects one of those four kinds (a
  coarsening declared for HaMLet alone), or the 14 rows stay red as a known
  granularity. `kinds.txt` must in any case move the HaMLet entry
  `duplicate-variable` / `duplicate variable` above Rune's `duplicate-binding`
  / `duplicate ` so that `err.duplicate_pattern_var` is compared by its
  kind.
* **HaMLet's own failures.** The four loops are the direct interpreter's
  and need nothing from the oracle (the runespec engine has the same
  problem to solve, M3-STATUS item 2). The `include` crash is a bug of
  HaMLet 2.0.1 worth reporting upstream; until then `mod.include_basic`
  and `err.include_second_unbound` are not comparable with HaMLet.
* **HaMLet's Basis.** The 24 gaps are the Basis of M7, not the Core; a
  HaMLet comparison of `tests/lang` is meaningful only for the programs
  that stay within HaMLet's Basis and 32 bits, and `tests/spec-skip.txt`
  could carry a `HAMLET` category for the others rather than let them count
  as failures.
