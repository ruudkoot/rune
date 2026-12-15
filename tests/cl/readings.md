# Readings of Common Lisp Standards for `rlisp`

Where ANSI INCITS 226-1994 (Common Lisp HyperSpec / CLHS), *The Art of the Metaobject Protocol* (AMOP), or the five opt-in modern extensions leave a choice implementation-defined, or where live external oracles (`sbcl 2.2.9`, `clisp 2.49.93 -ansi`, and optional `ecl 21.2.1`, verified on this host) disagree with each other, the resolution is recorded here as a numbered reading (`R1`–`R10`, extensible in later milestones) and cross-referenced in the `reading` column of `tests/cl/conformance.tsv`.

All literal standard deviations (if any arise during conformance sweeps) must be recorded in `tests/cl/deviations.tsv` with a valid `ground` (`wrong`, `contradictory`, `ambiguous`, or `conceded by the Standard`) and a pinned regression test. Currently `tests/cl/deviations.tsv` is empty.

---

### R1. Two distinct IEEE-754 float formats (`SHORT-FLOAT = SINGLE-FLOAT`, `DOUBLE-FLOAT = LONG-FLOAT`)
**Standard:** ANSI CLHS §12.1.4.2 (Rule of Float Precision Contagion), §12.2 (`SHORT-FLOAT`, `SINGLE-FLOAT`, `DOUBLE-FLOAT`, `LONG-FLOAT`).

**What the text says.** ANSI Common Lisp names four float type specifiers (`SHORT-FLOAT`, `SINGLE-FLOAT`, `DOUBLE-FLOAT`, `LONG-FLOAT`), explicitly permitting an implementation to collapse them into 1, 2, 3, or 4 distinct underlying representations.

**Oracles (verified live):**
- **SBCL 2.2.9:** 2 distinct float formats (`(type-of 1.0s0) => SINGLE-FLOAT`, `(type-of 1.0f0) => SINGLE-FLOAT`, `(type-of 1.0d0) => DOUBLE-FLOAT`, `(type-of 1.0l0) => DOUBLE-FLOAT`).
- **GNU CLISP 2.49.93 (`-ansi`):** 4 distinct float formats (`SHORT-FLOAT`, `SINGLE-FLOAT`, `DOUBLE-FLOAT`, `LONG-FLOAT`).
- **ECL 21.2.1:** 3 distinct float formats (`SHORT-FLOAT = SINGLE-FLOAT`, `DOUBLE-FLOAT`, `LONG-FLOAT`).

**`rlisp` reading:** Match SBCL with **2 distinct IEEE-754 float formats** (Decision `D9`): `SHORT-FLOAT = SINGLE-FLOAT` (IEEE-754 binary32 rounded via `lib/binary` `BinaryFloat`) and `DOUBLE-FLOAT = LONG-FLOAT` (Rune's native IEEE-754 binary64 `real`). Cross-oracle differential tests comparing printed float types or `*-FLOAT-EPSILON` constants account for this representation choice.

---

### R2. 63-bit signed `FIXNUM` (`[-2^62, 2^62 - 1]`) and GMP `BIGNUM`s
**Standard:** ANSI CLHS §12.1.4.1, §12.2 (`FIXNUM`, `BIGNUM`, `MOST-POSITIVE-FIXNUM`, `MOST-NEGATIVE-FIXNUM`).

**What the text says.** `MOST-POSITIVE-FIXNUM` must be at least `32767` (`2^15 - 1`) and `MOST-NEGATIVE-FIXNUM` at most `-32768` (`-2^15`), with exact integers outside `[MOST-NEGATIVE-FIXNUM, MOST-POSITIVE-FIXNUM]` represented as `BIGNUM`.

**Oracles (verified live):**
- **SBCL 2.2.9 (64-bit):** `MOST-NEGATIVE-FIXNUM = -4611686018427387904` (`-2^62`), `MOST-POSITIVE-FIXNUM = 4611686018427387903` (`2^62 - 1`).
- **GNU CLISP 2.49.93 (`-ansi`):** `MOST-NEGATIVE-FIXNUM = -281474976710656` (`-2^48`), `MOST-POSITIVE-FIXNUM = 281474976710655` (`2^48 - 1`).
- **ECL 21.2.1 (64-bit):** `MOST-NEGATIVE-FIXNUM = -2305843009213693952` (`-2^61`), `MOST-POSITIVE-FIXNUM = 2305843009213693951` (`2^61 - 1`).

**`rlisp` reading:** `MOST-NEGATIVE-FIXNUM = -4611686018427387904` (`-2^62`) and `MOST-POSITIVE-FIXNUM = 4611686018427387903` (`2^62 - 1`), matching Rune's 63-bit immediate `int` across all VM targets and matching SBCL 2.2.9 identically; exact integers outside this range promote seamlessly to GMP `IntInf` `BIGNUM`s.

---

### R3. Unicode characters (`CHAR-CODE-LIMIT = #x110000`), names, and case mappings
**Standard:** ANSI CLHS §13.1.4, §13.2 (`CHAR-CODE-LIMIT`, `BASE-CHAR`, `EXTENDED-CHAR`, `CHAR-NAME`, `NAME-CHAR`, `CHAR-UPCASE`, `CHAR-DOWNCASE`).

**What the text says.** `CHAR-CODE-LIMIT` is an implementation-defined positive integer (at least 96). Standard characters (`#\Newline`, `#\Space`, `#\Tab`, `#\Page`, `#\Rubout`, `#\Linefeed`, `#\Return`, `#\Backspace`) have standard names; non-standard character names and extended character sets are implementation-defined.

**Oracles (verified live):** `sbcl 2.2.9`, `clisp 2.49.93 -ansi`, and `ecl 21.2.1` all set `CHAR-CODE-LIMIT = 1114112` (`#x110000`).

**`rlisp` reading:** `CHAR-CODE-LIMIT = #x110000` (`1114112`), backed by `lib/unicode` (`CodePoint`, `CaseFold`, `Utf8`) supporting Unicode 18.0.0 scalar values (rejecting UTF-16 surrogates `#xD800`..`#xDFFF` in UTF-8 encoding/decoding), standard CL character names (`Space`, `Newline`, `Tab`, `Page`, `Rubout`, `Linefeed`, `Return`, `Backspace`), and Unicode codepoint names (`U+XXXX` / Unicode character names).

---

### R4. POSIX physical `PATHNAME` syntax and `LOGICAL-PATHNAME` canonicalization
**Standard:** ANSI CLHS §19.2 (`PATHNAME`, `PARSE-NAMESTRING`, `NAMESTRING`), §19.3 (`LOGICAL-PATHNAME`).

**What the text says.** Physical pathname parsing, namestring unparsing, `:HOST`/`:DEVICE`/`:VERSION` defaults, and dot-file splitting are implementation-defined; logical pathname namestrings follow CLHS §19.3.1 uppercase case-insensitive `HOST:DIR1;DIR2;NAME.TYPE.VERSION` grammar.

**Oracles (verified live):** `sbcl 2.2.9`, `clisp 2.49.93`, and `ecl 21.2.1` all use POSIX `/` directory separators on Linux, with `:DIRECTORY (:ABSOLUTE ...)` / `(:RELATIVE ...)`, while differing slightly on `:DEVICE` (`NIL` vs `:UNSPECIFIC`) and `:VERSION` (`NIL` vs `:NEWEST`).

**`rlisp` reading:** On POSIX hosts, physical pathnames use `/` separators with `:HOST NIL`, `:DEVICE :UNSPECIFIC`, `:VERSION :NEWEST` (or `NIL` when unversioned), `:DIRECTORY (:ABSOLUTE ...)` / `(:RELATIVE ...)`, and SBCL-compatible dot-splitting (`.bashrc` parses as `:NAME ".bashrc" :TYPE NIL`). Logical pathnames strictly implement CLHS §19.3.1 syntax, wildcard matching (`:WILD`, `:WILD-INFERIORS`), and `TRANSLATE-LOGICAL-PATHNAME`.

---

### R5. Canonical `CL:NIL` duality (`NIL`, `'()`, false, and `COMMON-LISP:NIL`)
**Standard:** ANSI CLHS §1.4.1.4, §10.2 (`SYMBOL`), §14.1 (`NULL`, `LIST`), §4.4 (`BOOLEAN`).

**What the text says.** `NIL` is simultaneously the empty list (`(listp nil) => T`, `(null nil) => T`, `(car nil) => NIL`, `(cdr nil) => NIL`), boolean false (`(not nil) => T`, `(typep nil 'boolean) => T`), and the constant symbol `COMMON-LISP:NIL` (`(symbolp nil) => T`, `(symbol-name nil) => "NIL"`, `(symbol-value nil) => NIL`, `(symbol-package nil) => #<PACKAGE "COMMON-LISP">`, `(class-of nil) => #<BUILT-IN-CLASS NULL>`).

**`rlisp` reading:** Per Decision `D5`, `ClVal.Nil` is the sole runtime representation of `'()` / `NIL` / false, and `ClSym.resolveSym ClVal.Nil` resolves to the singleton canonical `CL:NIL` `sym_cell` (constant value `Nil`, package `CL`, class `NULL`), preserving `EQ`/`EQL` identity everywhere.

---

### R6. Strict `--language=ansi` zero extension leakage and `*FEATURES*`
**Standard:** ANSI CLHS §1.5 (Conformance), §25.2 (`*FEATURES*`), §11.1.2.1 (`COMMON-LISP`, `COMMON-LISP-USER`).

**What the text says.** Under strict ANSI conformance, `COMMON-LISP` exports only the 978 standardized symbols, `COMMON-LISP-USER` uses only `COMMON-LISP` (and inherits no non-standard bindings), and `*FEATURES*` includes `:ANSI-CL` and `:COMMON-LISP`.

**`rlisp` reading:** Per Decisions `D2` and `D14`, default `--language=ansi` exposes strictly the 978 `CL` symbols and sets `*FEATURES*` to `(:RLISP :ANSI-CL :COMMON-LISP :IEEE-FLOATING-POINT :64-BIT ...)` with zero extension packages or feature keywords (`:RLISP-MOP`, `:GRAY-STREAMS`, `:PACKAGE-LOCAL-NICKNAMES`, `:EXTENSIBLE-SEQUENCES`, `:RLISP-OS` appear only when enabled via `--ext=...` or `--extensions=modern`).

---

### R7. Direct-style dynamic extent, `UNWIND-PROTECT`, and non-unwinding `SIGNAL`
**Standard:** ANSI CLHS §5.2 (`BLOCK`, `RETURN-FROM`, `TAGBODY`, `GO`, `CATCH`, `THROW`, `UNWIND-PROTECT`), §9.1 (`SIGNAL`, `HANDLER-BIND`, `RESTART-BIND`).

**What the text says.** Returning to an exited `BLOCK` or jumping to an exited `TAGBODY` has undefined consequences (or signals `CONTROL-ERROR` in safe code); a non-local transfer executed during an `UNWIND-PROTECT` cleanup form supersedes the pending exit; `HANDLER-BIND` handlers run without unwinding the stack until a restart or non-local exit transfers control.

**`rlisp` reading:** Per Decisions `D3`, `D4`, and `D19`, local `BLOCK`/`TAGBODY` lower directly to `Mid.Join`/`Mid.Jump`, escaping lexical exits carry live-extent cells signaling `CONTROL-ERROR` after exit, `CATCH`/`THROW`/`UNWIND-PROTECT` lower to `Mid.Handle`/`Mid.Raise` preserving multiple values, and `HANDLER-BIND`/`RESTART-BIND`/`SIGNAL` run non-unwinding on Rune's native value stack.

---

### R8. Exact `RATIONALIZE`, §12.1.5.3 complex branch cuts, and Baker/BDD `SUBTYPEP`
**Standard:** ANSI CLHS §12.1.5.3 (Rule of Float Substitutability / Branch Cuts), §12.2 (`RATIONALIZE`), §4.4 (`SUBTYPEP`).

**What the text says.** `(rationalize x)` returns the simplest rational within float precision; complex elementary functions (`sqrt`, `log`, `exp`, `expt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`) follow CLHS §12.1.5.3 principal branch cuts preserving signed `-0.0` in inexact complex components; `SUBTYPEP` returns `(values nil nil)` only when `SATISFIES` makes decision undecidable.

**`rlisp` reading:** `ClNum` preserves `-0.0` via `real_sign_bit`/`real_copy_sign` over `lib/math` `Complex` and uses `Rational.rationalizeExact` from `lib/rational`; `ClSubtype` implements Baker's decision procedure backed by `lib/bdd`, returning exact `(values t/nil t)` for every specifier free of `SATISFIES`.

---

### R9. Cycle-safe `EQUAL`/`EQUALP`, `*PRINT-CIRCLE*`, and GC-safe `EQ`/`EQL` hash tables
**Standard:** ANSI CLHS §5.3 (`EQUAL`, `EQUALP`), §18.2 (`MAKE-HASH-TABLE`, `SXHASH`), §22.1.3 (`*PRINT-CIRCLE*`).

**What the text says.** CLHS allows `EQUAL`/`EQUALP` to require acyclic structures while mandating cycle detection when `*PRINT-CIRCLE*` is non-`NIL`, and requires `EQ`/`EQL`/`EQUAL`/`EQUALP` hash tables and `SXHASH` to remain consistent across garbage collections.

**`rlisp` reading:** Every identity-bearing `ClVal` carries a deterministic monotonic GC-safe `obj_id` (never raw heap pointers under Rune's copying GC); `EQ`/`EQL` hash tables and `*PRINT-CIRCLE*` key on `obj_id`, and `EQUAL`/`EQUALP` implement cycle-safe traversal so circular structures terminate cleanly.

---

### R10. Implementation limits (`CALL-ARGUMENTS-LIMIT`, `MULTIPLE-VALUES-LIMIT`, `ARRAY-*`) and `EVAL-WHEN` §3.2.3.1
**Standard:** ANSI CLHS §3.2.3.1 (`EVAL-WHEN`), §3.4 (`LAMBDA-PARAMETERS-LIMIT`), §5.3 (`CALL-ARGUMENTS-LIMIT`, `MULTIPLE-VALUES-LIMIT`), §15.2 (`ARRAY-RANK-LIMIT`, `ARRAY-DIMENSION-LIMIT`, `ARRAY-TOTAL-SIZE-LIMIT`).

**What the text says.** ANSI requires `CALL-ARGUMENTS-LIMIT >= 50`, `LAMBDA-PARAMETERS-LIMIT >= 50`, `MULTIPLE-VALUES-LIMIT >= 20`, `ARRAY-RANK-LIMIT >= 8`, `ARRAY-DIMENSION-LIMIT >= 1024`, and `ARRAY-TOTAL-SIZE-LIMIT >= 1024`, and defines the compile-time/load-time/eval execution matrix for `EVAL-WHEN` (`:COMPILE-TOPLEVEL`, `:LOAD-TOPLEVEL`, `:EXECUTE`).

**Oracles (verified live):**
- **SBCL 2.2.9:** `CALL-ARGUMENTS-LIMIT = 4611686018427387903`, `LAMBDA-PARAMETERS-LIMIT = 4611686018427387903`, `MULTIPLE-VALUES-LIMIT = 4611686018427387903`, `ARRAY-RANK-LIMIT = 129`, `ARRAY-DIMENSION-LIMIT = 4611686018427387901`, `ARRAY-TOTAL-SIZE-LIMIT = 4611686018427387901`.
- **GNU CLISP 2.49.93 (`-ansi`):** `CALL-ARGUMENTS-LIMIT = 4096`, `LAMBDA-PARAMETERS-LIMIT = 4096`, `MULTIPLE-VALUES-LIMIT = 128`, `ARRAY-RANK-LIMIT = 4096`, `ARRAY-DIMENSION-LIMIT = 4294967296`, `ARRAY-TOTAL-SIZE-LIMIT = 4294967296`.
- **ECL 21.2.1:** `CALL-ARGUMENTS-LIMIT = 65536`, `LAMBDA-PARAMETERS-LIMIT = 65536`, `MULTIPLE-VALUES-LIMIT = 64`, `ARRAY-RANK-LIMIT = 64`, `ARRAY-DIMENSION-LIMIT = 2305843009213693951`, `ARRAY-TOTAL-SIZE-LIMIT = 2305843009213693951`.

**`rlisp` reading:** `rlisp` sets `CALL-ARGUMENTS-LIMIT = 65536`, `LAMBDA-PARAMETERS-LIMIT = 65536`, `MULTIPLE-VALUES-LIMIT = 256`, `ARRAY-RANK-LIMIT = 65536`, `ARRAY-DIMENSION-LIMIT = MOST-POSITIVE-FIXNUM`, and `ARRAY-TOTAL-SIZE-LIMIT = MOST-POSITIVE-FIXNUM`, and enforces the exact CLHS §3.2.3.1 `EVAL-WHEN` compile-file / `COMPILE-FILE-TOO` / top-level vs non-top-level matrix.
