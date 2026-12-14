# Readings of Scheme Standards for `rscheme`

Where IEEE Std 1178-1990, R4RS (1991), R5RS (1998), R6RS (2007), R7RS-small (2013), or the 18 opt-in SRFIs leave a choice implementation-defined, or where live external oracles (`chezscheme 9.5.8`, `plt-r5rs` / `plt-r6rs` Racket 8.10, `guile 3.0.9`, and `chibi-scheme 0.9.1`, verified on this host) disagree with each other or with strict standard text, the resolution is recorded here as a numbered reading (`R1`–`R8`, extensible in `M13`/`M17`/`M23`/`M25`) and cross-referenced in the `reading` column of `tests/scm/conformance.tsv`.

All literal standard deviations (if any arise during conformance sweeps) must be recorded in `tests/scm/deviations.tsv` with a valid `ground` (`wrong`, `contradictory`, `ambiguous`, or `conceded by the Standard`) and a pinned regression test. Currently `tests/scm/deviations.tsv` is empty.

---

### R1. Distinct `#f` and `'()` across all `--language` standards
**Standard:** IEEE 1178-1990 §3.2; R4RS §3.2, §6.1; R5RS §3.2, §6.1; R6RS §11.8; R7RS-small §6.1, §6.3.

**What the text says.** IEEE 1178-1990, R5RS, R6RS, and R7RS-small mandate that `#f` and `'()` are distinct objects (`(eq? #f '())` is `#f`, and `(boolean? '())` is `#f`). R4RS §6.1 explicitly permits `#f` and `'()` to be either identical or distinct, while recommending code not rely on them being identical.

**Oracles (verified live):** `chezscheme 9.5.8`, `plt-r5rs`, `plt-r6rs`, `guile 3.0.9`, and `chibi-scheme 0.9.1` all treat `#f` and `'()` as strictly distinct (`(boolean? '())` is `#f`, `(null? #f)` is `#f`).

**`rscheme` reading:** `#f` (`ScmVal.Bool false`) and `'()` (`ScmVal.Nil`) are strictly distinct in every `--language` mode (`ieee`, `r4rs`, `r5rs`, `r6rs`, `r7rs-small`), per Decision `D2`.

---

### R2. Identifier case sensitivity (`ieee`/`r4rs`/`r5rs` vs. `r6rs`/`r7rs-small`)
**Standard:** IEEE 1178-1990 §2; R4RS §2; R5RS §2; R6RS §4.2.1; R7RS-small §2.1.

**What the text says.** IEEE 1178, R4RS, and R5RS specify case-insensitive identifiers (canonical case folding). R6RS and R7RS-small specify case-sensitive identifiers by default, with `#!fold-case` and `#!no-fold-case` directives toggling case folding on the current port/stream (and R7RS `include-ci` enabling case folding for included files).

**Oracles (verified live):** `plt-r5rs` is case-insensitive by default; `plt-r6rs` and `chezscheme --program` are case-sensitive by default and honor `#!fold-case`/`#!no-fold-case`; `guile --r7rs` and `chibi-scheme` are case-sensitive by default and honor `#!fold-case`/`#!no-fold-case` (note `guile` legacy mode without `--r7rs`/`--r6rs` is case-sensitive by default unless `--case-insensitive` / `(read-enable 'case-insensitive)` is set).

**`rscheme` reading:** `--language=ieee`, `r4rs`, and `r5rs` default to Unicode case folding (`CaseFold.foldString` / canonical lowercase); `--language=r6rs` and `r7rs-small` default to case-sensitive identifiers and honor `#!fold-case` / `#!no-fold-case` lexical directives and R7RS `include-ci`.

---

### R3. R6RS explicit phasing default vs. implicit phasing (`--phasing=explicit|implicit`)
**Standard:** R6RS §7.2 (Import and export levels), §9.1.

**What the text says.** R6RS §7.2 allows implementations to enforce explicit phase declarations `(for <import-set> (meta N))` or to instantiate libraries implicitly at needed phases, warning that omitting `(for ... expand)` is non-portable.

**Oracles (verified live):**
- **Racket `plt-r6rs`:** enforces strict explicit phasing (rejects `syntax-case` transformers using run-only bindings without `(for ... expand)`).
- **Chez Scheme `9.5.8` and GNU Guile `3.0.9`:** use implicit phasing (accepting transformers without `(for ... expand)`).

**`rscheme` reading:** Under `--language=r6rs`, enforce strict explicit phasing (`--phasing=explicit`) by default (matching `plt-r6rs`), and support `--phasing=implicit` for Chez/Guile-targeted libraries (Decision `D6`).

---

### R4. R6RS immutable pairs/strings vs. `(rnrs mutable-pairs)` / `(rnrs mutable-strings)`
**Standard:** R6RS §11.9, §11.12; R6RS Standard Libraries §17–§18.

**What the text says.** R6RS removes `set-car!`, `set-cdr!`, `string-set!`, and `string-fill!` from `(rnrs base)` and places them in optional compatibility libraries `(rnrs mutable-pairs (6))` and `(rnrs mutable-strings (6))`. Quoted literals are immutable in all standards.

**Oracles (verified live):** `plt-r6rs` uses immutable pairs (`mcons`/`set-mcar!` internally, forbidding `set-car!` on normal pairs outside compatibility hacks unless mutable pairs are handled explicitly); `chezscheme` and `guile` expose `set-car!`/`set-cdr!` when `(rnrs mutable-pairs)` is imported.

**`rscheme` reading:** Implement `(rnrs mutable-pairs (6))` and `(rnrs mutable-strings (6))` cleanly over `ScmVal.Pair` and `ScmVal.Str` (`mutable? = true` for dynamically allocated pairs/strings, `mutable? = false` for quoted literals), keeping `set-car!`/`set-cdr!`/`string-set!`/`string-fill!` absent from `(rnrs base (6))`.

---

### R5. Fixnum width (`fixnum-width = 63`) and exact numeric tower
**Standard:** IEEE 1178 §6.5.5; R4RS/R5RS §6.2; R6RS §11.7; R6RS StdLib §11.2 (`(rnrs arithmetic fixnums)`); R7RS-small §6.2.

**What the text says.** Scheme implementations must support the full numeric tower cleanly (exact arbitrary-precision integers and rationals, binary64 flonums, exact/inexact complex), with R6RS `(rnrs arithmetic fixnums)` requiring `fixnum-width >= 24` and two's-complement semantics.

**Oracles (verified live):** 64-bit `chezscheme` (`fixnum-width = 61`), 64-bit `plt-r6rs` (`fixnum-width = 63` on CS), `guile` (`most-positive-fixnum = 2^61 - 1`), `chibi-scheme` (`63`-bit fixnums).

**`rscheme` reading:** `fixnum-width = 63` (matching Rune's 63-bit immediate `int` with GMP-backed `IntInf` bignums strictly outside `[-2^62, 2^62 - 1]`), canonical `Rational.t` (`den > 1`), IEEE-754 binary64 flonums with `-0.0` preserved, and rectangular `Comp (re, im)` preserving per-component exactness (Decision `D9`).

---

### R6. Cycle-safe `equal?` and cycle-aware `write` / `write-shared`
**Standard:** R6RS §11.5; R7RS-small §6.1 (`equal?`), §6.13.3 (`write`, `write-shared`, `write-simple`).

**What the text says.** Both R6RS and R7RS-small mandate that `(equal? a b)` terminates even when `a` or `b` are cyclic graphs (e.g., `#0=(a . #0#)` and `#1=(a a . #1#)` are `equal?`). R7RS-small specifies `write` (datum labels only for cycles), `write-shared` (datum labels for all shared structure and cycles), and `write-simple` (never emits datum labels).

**Oracles (verified live):** `chezscheme 9.5.8`, `plt-r6rs`, and `chibi-scheme 0.9.1` terminate on cyclic `equal?` (`#t` for `#0=(x . #0#)` vs `#1=(x x . #1#)`) and emit `#0=...`/`#0#` labels on cyclic `write`. GNU Guile `3.0.9` (`--r7rs`) collides `#0=` datum labels with Guile's typed-array syntax in `ice-9/read.scm` and loops on non-isomorphic cyclic `equal?` graphs — a known oracle quirk, so cyclic R7RS `equal?`/`#0=` differential checks use `chibi-scheme` (and `chezscheme`/`plt-r6rs` for R6RS `equal?`).

**`rscheme` reading:** Implement Adams–Dybvig (2008) two-phase cycle-safe `equal?` using monotonic GC-safe `obj_id`s (Decision `D20`, never raw pointer addresses due to Rune's copying GC), and implement `write`, `write-shared`, `write-simple`, and `display` in `ScmPrint`.

---

### R7. Non-continuable vs. continuable exceptions and R6RS compound conditions
**Standard:** R6RS StdLib §7 (`(rnrs exceptions)`, `(rnrs conditions)`); R7RS-small §6.11.

**What the text says.** `(raise obj)` invokes the current exception handler *without* unwinding the dynamic extent; if that handler returns normally, a secondary `&non-continuable` exception is raised to the outer handler. `(raise-continuable obj)` returns the handler's return value to the continuation of `raise-continuable`. `guard` unwinds via `call/cc` before testing clauses, and re-raises via `raise-continuable` in the original dynamic extent if no clause matches and there is no `else`.

**Oracles:** `chezscheme`, `plt-r6rs`, `guile --r6rs/--r7rs`, and `chibi-scheme` follow this exact protocol.

**`rscheme` reading:** Implement `with-exception-handler`, `raise`, `raise-continuable`, and `guard` directly in CPS dynamic state (`ScmControl`), with `ScmToMid` direct-style twins restricted to continuation-free procedures whose checked errors bail out into CPS exception dispatch in exact dynamic extent (Decisions `D4`, `D19`).

---

### R8. Exact `rationalize` and R6RS/C99 Annex G complex branch cuts
**Standard:** R4RS/R5RS §6.2.5; R6RS §11.7.4.3; R7RS-small §6.2.6.

**What the text says.** `(rationalize x y)` returns the simplest rational number differing from `x` by no more than `|y|`, returning an exact result whenever both `x` and `y` are exact. Transcendental complex functions (`sqrt`, `log`, `exp`, `expt`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`) follow R6RS §11.7.4.3 / C99 Annex G principal branch cuts, distinguishing `+0.0` from `-0.0` in inexact complex components.

**Oracles (verified live):** `chezscheme`, `plt-r6rs`, `guile`, and `chibi-scheme` return `(rationalize 3/10 1/10) => 1/3` and preserve `-0.0` signs on branch cuts.

**`rscheme` reading:** Implement `Rational.rationalizeExact` via exact Stern–Brocot bounds in `lib/rational` (`M2`), and implement R6RS §11.7.4.3 complex branch cuts in `ScmNum` using `real_sign_bit`/`real_copy_sign` over `lib/math` `Complex` (Decision `D9`).

---

### R9. Complex `real?` predicate with inexact zero imaginary part
**Standard:** R4RS §6.5.5; R5RS §6.2.5; R6RS §11.7.4; R7RS-small §6.2.6.

**What the text says.** R4RS §6.5.5 includes the example `(real? -2.5+0.0i) => #t`, whereas R5RS §6.2.5, R6RS §11.7.4, and R7RS-small §6.2.6 refine `real?` so that a complex number is `real?` only when its imaginary part is *exact* `0` (distinguishing `real?` from R6RS `real-valued?` when the imaginary part is inexact `0.0`).

**Oracles (verified live):** `plt-r5rs`, `guile 3.0.9`, and `chezscheme 9.5.8` all return `(real? -2.5+0.0i) => #f` and `(real? -2.5+0i) => #t`.

**`rscheme` reading:** `(real? z)` returns `#t` iff `z` is real or has an *exact* `0` imaginary part (`(real? -2.5+0i) => #t`, `(real? -2.5+0.0i) => #f`), matching R5RS/R6RS/R7RS and all live reference oracles.

---

### R10. R7RS-small `exact-complex`, Unicode `CaseFolding`/`SpecialCasing`, `read-line`, and non-promise `force`
**Standard:** R7RS-small §4.2.5 (`force`), §6.2 (`exact-complex`), §6.7 (`string-foldcase`, `string-ci=?`), §6.13.2 (`read-line`), §6.14 (`features`).

**What the text says.** Implementations supporting `exact-complex` keep exact rectangular complex components (`3+4i`, `(make-polar 5 0)` => `5`); `(scheme char)` string case folding uses Unicode full `CaseFolding.txt` (`"Fuß"` equals `"FUSS"` under `string-ci=?`, `"Σ"` folds to `"σ"` while `string-downcase` applies Greek `Final_Sigma`); `read-line` recognizes `\n`, `\r`, and `\r\n` as line endings; and `(force obj)` returns `obj` unchanged when `obj` is not a promise.

**Oracles (verified live):**
- `chibi-scheme 0.9.1` agrees on `exact-complex`, full Unicode `CaseFolding`/`SpecialCasing` (`"fussσ"`, `string-ci=? "Fuß" "FUSS" => #t`), `read-line` `\r\n` stripping, and 0-based `#0=` `write-shared` labels; however `chibi-scheme 0.9.1` raises an error on `(force 99)` when given a non-promise, prints bytevectors in hex (`#u8(#x01 ...)`), and evaluates procedure arguments right-to-left.
- `guile 3.0.9 --r7rs` agrees on `(force 99)` (via `make-promise`), `dynamic-wind`, and general R7RS forms, but uses inexact-only complex (`3.0+4.0i`), simple case folding (`"fussς"`, `string-ci=? "Fuß" "FUSS" => #f`), `#vu8(...)` bytevector printing, 1-based `#1=` `write-shared` labels, leaves trailing `\r` in `read-line`, and resolves relative `(scheme load)` filenames against `scheme/`.

**`rscheme` reading:** Follow strict R7RS-small for all five points: exact rectangular complex (`exact-complex`), full Unicode 18.0.0 `CaseFolding.txt` (`C+F`) and `SpecialCasing.txt` (`ß -> SS`, `Final_Sigma`), `\n`/`\r`/`\r\n` stripping in `read-line`, `(force obj)` returning non-promises unchanged, and 0-based `#0=` labels in `write`/`write-shared`. Portable 3-way differential checks (`tests/scm/r7rs/diff_r7rs.scm`) stick to the agreed intersection, while strict R7RS-small behaviors (`#0=` cycles, `CaseFolding`, `\r\n` `read-line`, `load`) are verified across all `rscheme` engines in `tests/scm/r7rs/r7rs_tests.scm` and against `chibi-scheme` in `scm/r7rs/differential-chibi`.
