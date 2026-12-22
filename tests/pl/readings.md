# Readings of ISO Prolog for `rprolog`

Where the ISO Prolog standards leave a choice implementation-defined, where Technical Corrigenda (TC1 2007, TC2 2012, TC3 2017) refine the 1995 text, or where live external oracles (`swipl 9.0.4` and `gprolog 1.4.5`, verified on this host) disagree with each other or with the strict standard text, the resolution is recorded here as a numbered reading (`R1`–`R12`) and cross-referenced in the `reading` column of `tests/pl/conformance.tsv`.

Under `--strict-iso` (the default), `rprolog` follows the strict normative text of ISO/IEC 13211-1:1995 + TC1/TC2/TC3, ISO/IEC 13211-2:2000, ISO/IEC TS 13211-3:2025, and ISO/IEC WD TS 13211-4 without intentional deviations (`tests/pl/deviations.tsv` is empty because zero literal-spec deviations were required during conformance verification; any future literal-spec contradiction will be recorded there with its `ground` and pinned test).

---

### R1. STO (Subject To Occurs-check), cyclic rational trees, and `occurs_check`
**Standard:** ISO/IEC 13211-1:1995 §7.3.3, §8.2.2; TC2 §7.11.2 (`occurs_check`), §8.3.10 (`ground/1`), §8.3.11 (`acyclic_term/1`).

**What the text says.** In ISO 13211-1:1995 §7.3.3, unifying a variable `X` with a compound term containing `X` (a unification *subject to occurs-check*, STO) has implementation-dependent behavior unless `unify_with_occurs_check/2` (§8.2.2) is used. TC2 adds `acyclic_term/1` (§8.3.11) and recognizes rational trees alongside `occurs_check` flag modes (`false`, `true`, `error`).

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** defaults to `occurs_check = false` with cycle-safe rational trees (`X = f(X), \+ acyclic_term(X)` terminates and succeeds); supports `true` and `error`.
- **GNU Prolog 1.4.5:** omits rational-tree cycle checking in several operations and does not provide the `occurs_check` flag.

**`rprolog` reading:** Default `occurs_check = false` uses cycle-safe rational-tree unification and cycle-safe `==/2`, `compare/3`, `ground/1`, `copy_term/2,3`, `term_variables/2`, `acyclic_term/1`, `subsumes_term/2`, and `write_term/2,3` (Decision `D9`). Setting `occurs_check = true` causes STO unification to fail cleanly; `occurs_check = error` throws `error(representation_error(term), _)`. `unify_with_occurs_check/2` always performs the occurs check regardless of the flag.
**Rows:** `iso1.exec.unify.cyclic`, `iso1.exec.unify.oc_true`, `iso1.exec.unify.oc_error`, `iso1.flag.occurs_check`, `iso1.bi.8_2_2.unify_oc`, `iso1.bi.8_3_10.ground`, `iso1.bi.8_3_11.acyclic_term`, `iso1.bi.8_4_1.term_eq`, `iso1.bi.8_5_4.copy_term`.

---

### R2. Unary `-` before unsigned numeric tokens
**Standard:** ISO/IEC 13211-1:1995 §6.3.1.2, §6.3.4; TC2.

**What the text says.** ISO §6.3.1.2 defines a negative numeric term by grammar production `term = "-", integer` (and `term = "-", float_number`), where layout text is permitted between tokens in the syntax grammar. Thus `-1`, `- 1`, and `-1^2` parse the `-` and number as the priority-0 negative numeric literal `-1` (so `-1^2` parses as `^(-1, 2)`). By contrast, `-(1)` with no layout between `-` and `(` is a priority-0 functional compound `'-'(1)` per §6.3.3 (so `-(1)^2` parses as `'^'('-'(1), 2)`), whereas `- (1)` (with layout between `-` and `(`) and `-a` parse with prefix operator `fy 200` `'-'` (so `- (1)^2` parses as `'-'('^'(1, 2))` and `-a^2` parses as `'-'('^'(a, 2))` because prefix `-` has priority 200 `fy` and `^` has priority 200 `xfy`).

**Oracles (verified live):**
- **GNU Prolog 1.4.5:** parses `-1.` as `-1`, `- 1.` as `-1`, `-(1).` as `-(1)`, `-1^2.` as `^(-1, 2)`, `-(1)^2.` as `^(-(1), 2)`, and `- (1)^2.` as `-(^(1, 2))` — matching ISO §6.3.1.2 and §6.3.3.
- **SWI-Prolog 9.0.4:** parses `-1.` as `-1`, `-(1).` as `-(1)`, `-1^2.` as `^(-1, 2)`, `-(1)^2.` as `^(-(1), 2)`, and `- (1)^2.` as `-(^(1, 2))`, **but** parses `- 1.` as `-(1)` (an intentional SWI departure requiring no whitespace between `-` and digits).

**`rprolog` reading:** Follow strict ISO §6.3.1.2 and §6.3.3 (`-1` and `- 1` both parse as negative number `-1`; `-(1)` parses as priority-0 functional compound `'-'(1)` so `-(1)^2` is `'^'('-'(1), 2)`; `- (1)` and `-a` use prefix `fy 200` so `- (1)^2` is `'-'('^'(1, 2))`). Differential tests against `swipl` must avoid relying on `- 1` layout behavior without noting SWI's departure.
**Rows:** `iso1.syn.term.negnum`, `iso1.syn.term.negnum.paren`.

---

### R3. `|` as predefined infix `xfy` operator at priority `1105`
**Standard:** ISO/IEC 13211-1:1995 §6.3.4, §8.14.3; TC2.

**What the text says.** The 1995 text omitted `|` from the predefined operator table (Table 7), causing ambiguity with DCGs and `;/2`. TC2 resolves this by making `|` a predefined `xfy` operator of priority `1105` and forbidding `op/3` from modifying `|` to a non-infix specifier or to a priority below `1001` (raising `permission_error(modify, operator, '|')`).

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** `current_op(1105, xfy, '|')` succeeds.
- **GNU Prolog 1.4.5:** `current_op(1105, xfy, '|')` succeeds.

**`rprolog` reading:** Follow TC2 (`op(1105, xfy, '|')` predefined, with TC2 modification restrictions enforced).
**Rows:** `iso1.syn.term.bar.op`, `iso1.syn.term.bar.modify`.

---

### R4. Unbounded integers (`bounded = false`) and `integer_rounding_function = toward_zero`
**Standard:** ISO/IEC 13211-1:1995 §7.11.1.1–7.11.1.4, §9.1.3.

**What the text says.** ISO permits an implementation to set read-only flag `bounded` to either `true` (exposing `max_integer` and `min_integer`) or `false` (unbounded integers; `max_integer` and `min_integer` do not exist). Similarly, `integer_rounding_function` may be `toward_zero` or `down`, determining the rounding of `///2` and `rem/2`.

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** `bounded = false`, `integer_rounding_function = toward_zero`.
- **GNU Prolog 1.4.5:** `bounded = true` (61-bit tagged fixnums), `integer_rounding_function = toward_zero`.

**`rprolog` reading:** `bounded = false` backed by Rune's arbitrary-precision `IntInf` (with GMP acceleration), and `integer_rounding_function = toward_zero` (Decision `D7`). Tests exercising large integers (`> 2^60`) are verified against `swipl`, not `gprolog`.
**Rows:** `iso1.lex.int.dec`, `iso1.flag.bounded`, `iso1.flag.int_rounding`, `iso1.eval.9_1.add`, `iso1.eval.9_1.mul`, `iso1.eval.9_1.idiv`, `iso1.eval.9_1.rem`, `iso1.eval.9_4.lshift`.

---

### R5. `double_quotes = codes` default vs. SWI-7 `string`
**Standard:** ISO/IEC 13211-1:1995 §6.3.7, §6.4.6, §7.11.2.5; ISO/IEC TS 13211-3:2025 §7.1.

**What the text says.** ISO §7.11.2.5 defines valid values of `double_quotes` as `chars`, `codes`, and `atom`, with `codes` as the standard default (`"abc"` reads as `[97, 98, 99]`).

**Oracles (verified live):**
- **GNU Prolog 1.4.5:** defaults to `double_quotes = codes` (strict ISO).
- **SWI-Prolog 9.0.4:** defaults to `double_quotes = string` (SWI-7 atomic string type, non-ISO).

**`rprolog` reading:** Default to `double_quotes = codes` under `--strict-iso`, rejecting `set_prolog_flag(double_quotes, string)` unless `--ext=swi-strings` (or `--extensions=swi`) is enabled (Decisions `D7`, `D11`). Differential ISO test harnesses pass `set_prolog_flag(double_quotes, codes)` to `swipl`.
**Rows:** `iso1.lex.dq.codes`, `iso1.lex.dq.chars`, `iso1.lex.dq.atom`, `iso1.flag.double_quotes`, `iso3.dcg.terminal.string`, `ext.strict_iso.gating`, `ext.swi7.strings`.

---

### R6. ISO/IEC 13211-2:2000 strict module encapsulation vs. Quintus/SWI modules
**Standard:** ISO/IEC 13211-2:2000 §6–§8.

**What the text says.** ISO 13211-2 separates a module's interface (`:- module(M). ... :- end_module(M).`) from its implementation (`:- body(M). ... :- end_body(M).`) and enforces strict encapsulation: `M:Goal` is valid only when `Goal`'s predicate is exported by `M`, throwing a permission error for private predicates.

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** implements Quintus/SWI file-scoped modules (`:- module(M, Exports).`, `:- use_module/1,2`), where `M:Goal` can bypass exports and invoke private predicates of `M`. Does not implement ISO 13211-2.
- **GNU Prolog 1.4.5:** does not implement a module system.

**`rprolog` reading:** Enforce strict ISO/IEC 13211-2:2000 by default (verified clause-by-clause against the standard text, as no installed oracle implements Part 2), and provide Quintus/SWI modules behind `--modules=quintus` / `--extensions=swi` over the same internal `PlModule` IR (Decision `D8`).
**Rows:** all `iso2.mod.*` rows and `ext.quintus.module2`, `ext.quintus.use_module1`, `ext.quintus.use_module2`, `ext.quintus.reexport`, `ext.quintus.qual_call`.

---

### R7. Logical Update View for dynamic predicates
**Standard:** ISO/IEC 13211-1:1995 §7.5.4, §8.9.

**What the text says.** Any call to a dynamic predicate observes the exact set of clauses existing at the moment that call began. Subsequent `asserta/1`, `assertz/1`, `retract/1`, `retractall/1`, and `abolish/1` operations performed before backtracking completes must neither add new clauses to nor remove clauses from the active activation's view, while taking immediate effect for any *new* call started afterward.

**Oracles:** Both **SWI-Prolog 9.0.4** and **GNU Prolog 1.4.5** implement the ISO Logical Update View.

**`rprolog` reading:** Implement LUV in the indexed dynamic-clause interpreter via monotonic global `db_gen` timestamps (`birth_gen`, `death_gen`) on each dynamic clause record; every call freezes `call_gen = !db_gen` at entry and iterates only clauses satisfying `birth_gen <= call_gen < death_gen` (Decision `D19`).
**Rows:** `iso1.db.luv.assert`, `iso1.db.luv.retract`, `iso1.db.luv.abolish`, `iso1.bi.8_9_1.asserta`, `iso1.bi.8_9_2.assertz`, `iso1.bi.8_9_3.retract`, `iso1.bi.8_9_4.abolish`, `iso1.bi.8_9_5.retractall`.

---

### R8. Cut transparency vs. opaque cut barriers
**Standard:** ISO/IEC 13211-1:1995 §7.8.3–§7.8.9, §8.10, §8.15; ISO/IEC TS 13211-3:2025 §7.1.

**What the text says.** `!/0` discards choice points back to the head of the enclosing clause or innermost opaque cut barrier. Cuts are **transparent** through `','/2`, `';'/2`, and the `Then` and `Else` branches of `'->'/2` (including `(Cond -> Then ; Else)`), and **opaque** inside `call/1`, `call/N`, `\+/1`, `once/1`, the `Cond` branch of `'->'/2`, `catch/3`, and `findall/3`/`bagof/3`/`setof/3`. Inside a DCG rule, `!` is transparent to the enclosing grammar rule while preserving difference-list threading.

**Oracles:** Both **SWI-Prolog 9.0.4** and **GNU Prolog 1.4.5** follow ISO cut scoping.

**`rprolog` reading:** `GetLevel` captures `(fk, cp_gen)` at every clause head and opaque barrier; transparent control combinators thread the enclosing cut level directly without introducing a fresh barrier.
**Rows:** `iso1.ctrl.call1`, `iso1.ctrl.cut`, `iso1.ctrl.cut.transparent`, `iso1.ctrl.cut.opaque`, `iso1.bi.8_10_1.findall`, `iso1.bi.8_10_2.bagof`, `iso1.bi.8_10_3.setof`, `iso1.bi.8_15_1.not_provable`, `iso1.bi.8_15_4.call_n`, `iso3.dcg.cut`.

---

### R9. GC-invariant standard order of unbound variables
**Standard:** ISO/IEC 13211-1:1995 §7.2.1.

**What the text says.** Standard order among distinct unbound variables is implementation-dependent, but must form a consistent strict total order throughout execution (so `X @< Y` and `Y @< X` never flip mid-computation or invert during `sort/2`).

**Oracles:** **SWI-Prolog 9.0.4** and **GNU Prolog 1.4.5** preserve variable order across stack shifts and GC via address-preserving compaction.

**`rprolog` reading:** Because Rune uses a copying generational garbage collector (`runtime/gc/`) that relocates heap objects, comparing heap addresses would violate §7.2.1. Each `Unbound` variable cell carries an immutable monotonic creation ID (`var_id : int`), and `@<`/`compare/3` compare `var_id` values directly—guaranteeing identical variable order across GC cycles, 64-bit/32-bit VMs, and `runevm`/`runevm-stack`/native code.
**Rows:** `iso1.exec.sot.vars`.

---

### R10. `round/1` tie-breaking (`floor(X + 0.5)`)
**Standard:** ISO/IEC 13211-1:1995 §9.1.6.

**What the text says.** Clause 9.1.6 normatively specifies `round(X) = floor(X + 0.5)` for any float `X`. Thus `round(0.5) = 1`, `round(-0.5) = 0`, and `round(-1.5) = -1`.

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** computes `round(-0.5) = -1`, `round(-1.5) = -2`, `round(0.5) = 1` (ties away from zero, matching C `round()`). **Oracle departure from ISO §9.1.6.**
- **GNU Prolog 1.4.5:** computes `round(-0.5) = 0`, `round(-1.5) = -2`, `round(0.5) = 0` (ties to even, matching C `rint()`). **Oracle departure from ISO §9.1.6.**

**`rprolog` reading:** Follow strict ISO §9.1.6 (`floor(X + 0.5)`), using exact IEEE-754 handling so values just below `0.5` (such as `0.49999999999999994`) do not suffer double-rounding to `1`.
**Rows:** `iso1.eval.9_1.round`.

---

### R11. Integer exponentiation `^/2` with negative exponents
**Standard:** ISO/IEC 13211-1:1995 TC2 §9.3.10 (`^/2`).

**What the text says.** TC2 adds `^/2` as integer/float exponentiation: `Int ^ NonNegInt` evaluates to exact `IntInf` (`0 ^ 0 = 1`); `1 ^ Neg = 1`, `(-1) ^ EvenNeg = 1`, `(-1) ^ OddNeg = -1`; `0 ^ Neg` throws `evaluation_error(undefined)` (or `zero_divisor`); and for `|Int| > 1` with `Neg < 0`, strict ISO (when `bounded = false` and no rational type is active) throws `error(type_error(float, Int), _)`.

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** `2 ^ (-1)` evaluates to float `0.5` (or rational `1r2` when `prefer_rationals = true`), departing from TC2's `type_error(float, 2)`.
- **GNU Prolog 1.4.5:** `2 ^ (-1)` evaluates to integer `0` (truncating integer power), also departing from TC2.

**`rprolog` reading:** Under `--strict-iso`, follow TC2 §9.3.10 exactly (`2 ^ (-1)` throws `type_error(float, 2)`). Under `--ext=rationals` with `prefer_rationals = true`, `2 ^ (-1)` evaluates to exact rational `1r2` matching SWI-Prolog's rational mode.
**Rows:** `iso1.eval.9_3.pow_int`, `ext.swi7.rationals`.

---

### R12. Unicode scalar range, UTF-8 encoding, and surrogate rejection
**Standard:** ISO/IEC WD TS 13211-4; ISO/IEC 13211-1 §6.4, §8.12, §8.16.

**What the text says.** WD TS 13211-4 extends quoted Prolog characters, character-code literals, escapes (`\xHEX\`, `\uXXXX`, `\UXXXXXXXX`), and character/atom built-ins to full Unicode scalar values `U+0000..U+10FFFF` while rejecting UTF-16 surrogates (`U+D800..U+DFFF`) and codes above `U+10FFFF`.

**Oracles (verified live):**
- **SWI-Prolog 9.0.4:** supports UTF-8 and Unicode scalars (`char_code(Ch, 955)` yields `'λ'`) and rejects surrogates (`0xD800` raises an error).
- **GNU Prolog 1.4.5:** supports only 8-bit character codes `0..255` (`char_code(Ch, 955)` throws `representation_error(character_code)`).

**`rprolog` reading:** Decode Prolog text and UTF-8 text streams via Rune's `lib/unicode` (Unicode 18.0.0), supporting all scalar values `U+0000..U+10FFFF` excluding surrogates `U+D800..U+DFFF`, and rejecting invalid UTF-8, surrogates, and out-of-range escapes with `syntax_error` / `representation_error(character_code)` (Decision `D10`).
**Rows:** all `iso4.uni.*` rows and `iso1.bi.8_16_6.char_code`.
