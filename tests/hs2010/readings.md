# Readings of the Haskell 2010 Report

The readings of the 2010 table, `tests/hs2010/conformance.tsv` (the haskell2010 roadmap's D38 and M1): places where
the text of 2010 is wrong, contradictory, ambiguous or underspecified, or where rhc reads it with a correction the
Report's editors made and never published. A row names its readings in its column `reading`, and a program that pins
one names it on its first line (`-- rows: N22`), as 98's do with `tests/hs/readings.md`, whose readings R1 to R163 the
2010 table also uses on the rows whose text 2010 keeps. N1 to N21 are E1's (the roadmap's *The readings of 2010*,
which argues each and gives its probe); N22 to N25 are the four corrections of the Report's sources that the owner
had 2010's text read with (answer 4 of 2026-11-24; D38's record). R160 to R163, the owner's of 2026-12-07,
2026-12-06 and 2026-12-15 on text both editions share or code both libraries carry, are written in both files, as
is R88's negative zero, the owner's of 2026-12-15.

### N1. The FFI chapter is underspecified

When a pure import is called, a chname with digits, the spacing inside an entity, marshallable newtypes across
modules: chapter 8 leaves each open, and D27 to D33 decide them.

### N2. 10.6's algorithm against chapter 3's grammar

Chapter 3's grammar derives more than the language (`a + - b`, `- - a`), which 10.6, "an example algorithm", refuses
and so in effect defines; and with the meta-rule's two notes deleted, `let x = True in x == x == True` and `do a == b
== c` have no parse, so R1's and R9's deviations from 98 become the text.

### N3. Pattern guards: 3.13's prose against 3.17.3's rules

How a guard's bindings scope and what a failing qualifier falls through to, read from rules (c) and (s) with the
prose (D14).

### N4. 4.5.1's relaxed groups with the monomorphism restriction and defaulting

Which bindings form a group once explicit signatures cut dependencies, and how Rule 1 and defaulting meet the
smaller groups (D16).

### N5. Chapter 12: which pragmas, where, and "fail with an error"

Where a LANGUAGE pragma may stand, which names an implementation must know, and what refusing a combination means
(D6, D7).

### N6. `Int` under Data.Int: modulo 2^n against 6.4's "undefined"

18.1 says Int's arithmetic is modulo 2^n where 6.4 leaves overflow undefined; shifts by the width or more; Word's
size (D21, D22).

### N7. `isSpace` and "any Unicode space character"

16.1's `isSpace` against Unicode's categories and the White_Space property (D26).

### N8. Which Unicode

The version of Unicode the text means, which it does not name (D26).

### N9. Defaulting reaches Bits

4.3.4's standard classes now include those of the library's chapters, Bits among them (D20). Bits has Num as its
superclass (T10:11629), so `print (shiftL 1 3 .|. 1)` is defaultable, and defaults to Integer and prints 9. GHC refuses
it as ambiguous (E1's probe `n09a_default_bits`, GHC 9.4.7 under `-XHaskell2010`), since its base drops the superclass
(`ghc/docs/users_guide/bugs.rst`); rhc follows the text, a departure from GHC, not from the Report
(`tests/hs2010/lang/def.cond.standard.library_bits`). Storable (T10:15819) counts too, and has no instance at Integer,
so `(Num a, Storable a)` defaults to Double: `tests/hs2010/lang/lib.foreignstorable.inst.storabledouble_default`, pending
while its row is Planned, until the roadmap's M16 gives rhc Foreign.Storable.

### N10. `0**y`

6.4.3 says what `0**y` is where 98 left it undefined, and as printed says it wrongly (N22 has the correction).

### N11. The code chapters' own defects

14.6's header `module Array (`, 22.1's Show instance short of a parenthesis, 17's export `Complex(:+)`, 19.1's
stray parenthesis, and Data.Maybe's second `maybe`: overlay entries of the 2010 library (D23).

### N12. Empty data declarations: deriving and kinds

What may be derived for a type with no constructors, and the kind of its variables (D15).

### N13. DoAndIfThenElse is silent and reaches beyond `do`

The optional semicolons before `then` and `else` are in the grammar of every expression, not only in `do` (D17).

### N14. Hierarchical names: lexing and export of `module M`

How `A.B.C` lexes where a constructor and a module name meet, and what `module M` exports (D18).

### N15. `approxRational`'s interval

22.1's code against the prose's closed or open interval, 98's erratum absorbed in effect.

### N16. Ix for tuples

19.2 requires Ix instances for tuples up to at least size 15; 19.1's list stops at 5. The sentence is the
requirement (D38's (c)).

### N17. Field order in a pattern

3.17.2 case 6 keeps the pre-erratum "in the order they are named in the field list"; rule (m) matches the pattern's
first field first, so the field list is the pattern's (R16, and N18).

### N18. 98's errata on 2010's unchanged text

Eight of 98's 18 errata are not in 2010's text, which is otherwise 98's at those places. They are read onto it, on the
ground that they are the editors' own corrections of the text 2010 copied (D38's (a)(i)), so 98's pinning programs
serve both tables: the field order and wording of 3.17.2, `=<<` in Table 4.1, the enumFrom family's strictness at
Float and Double, properFraction's wording, the do example's `putStr`, `lex` and the underscore, and the export
production's `var`.

### N19. "Simple pattern binding" is still defined twice

4.4.3.2's "p = e" and 4.5.5's single variable, unchanged from 98 (R18): rhc's reading of 4.5.5 stands.

### N20. Strict fields' order

4.2.1's translation, unchanged, forces the last strict field first (R24).

### N21. How a program ends

98's chapter 23 has no counterpart in 2010: chapter 40 keeps exitWith, exitFailure and exitSuccess alone. 98's
behaviour is kept as rhc's documented choice, output flushed and its exit statuses (D38's (d)(i)), and the five rows
E1 mapped from chapter 23 leave the table.

### N22. `0**y` as the sources correct it

Commit 2a78309 of the Report's sources (2011-04-15) makes 6.4.3's "0**y is 1 if y is 1, and 0 otherwise" read "1 if
y is 0, and 0 otherwise". The corrected sentence is the text; IEEE's answer at a negative y, Infinity, departs from
it, a deviation on the ground "wrong" (D13b), pinned by `lang/std.pow.undefined.h2010_ieee`.

### N23. 5.6.1's "Haskell"

Commit ea28a8e (2012-07-10) makes 5.6.1's "These modules are not part of Haskell 98" read "not part of Haskell".

### N24. Rule (s) without its side condition

Commit 554480a (2018-03-11, on the branch h2010) deletes Figure 3.3 rule (s)'s "where y is a new variable", which
names no y: the rule keeps its copies of e', as the editor meant (D14).

### N25. 8.4.2's arrow

Commit 14de79f (2010-11-17) typesets 8.4.2's `ftype -> fatype -> ftype` with the function arrow, not the grammar's
production arrow; the PDF of 2010-11-17 has it, the HTML of 2010-07-20 does not.

### R160. `main`'s type `IO t` before Rule 2's defaulting

Chapter 5 says `main` "must be a computation of type IO τ for some type τ", and 4.5.5's Rule 2 resolves "any
monomorphic type variables that remain when type inference for an entire module is complete" by the defaulting rules;
2010 keeps both as 98 has them, and neither says which applies first: the text is ambiguous. rhc takes main's type
first, as GHC 9.4.7 does in both modes, by the owner's D43 (2026-12-07), so `main = return ()`, `main = return 1`
and `main = mapM_ return []` with no signature run, their monad made IO before Rule 2, and `main = 1` is refused for
want of `Num (IO t)`; Hugs takes Rule 2 first and refuses them. A program accepted before keeps its meaning. The
argument and the oracles are in `tests/hs/readings.md`, R160. Rows: `prog.main.type`.

### N26. `annotateIOError`'s location

"Adds a location description and maybe a file path and file handle to an IOError" (T10:16748) does not say what
becomes of the location the error already has. base 4.3 replaces it under GHC and Hugs (`ioe_location = loc`) and
appends it under nhc98 (`msg++'\n':msg'`) (`System/IO/Error.hs:411-436`). rhc puts it in front of the error's text,
"LOCATION: TEXT", since its IOError holds one text and no location apart from it; a handle or a file not given keeps
the error's own, as in base. A reading on the ground "ambiguous" (M14).

### R161. A cycle's exports are the least solution of chapter 5's equations

Chapter 5 lets modules be mutually recursive, and 5.2's `module M` names what is in scope as both `e` and `M.e`; in a
cycle what each module exports and what is in scope in each are defined by each other, and 2010 keeps 98's text, which
does not say which solution of those equations it means. rhc takes the least, iterated from nothing, the Prelude not
importing itself, by the owner's D8 (2026-12-06, re-decided; M30), so that a cycle exports only what its modules
define or import from outside it; `--names=greatest`, which let an export justify itself, is gone in both editions.
The argument is in `tests/hs/readings.md`, R161. Rows: `mod.recursive`, `mod.exp.module.cycle`.

### R162. A floating literal at Float or Double is the type's nearest value, an infinity past its range

3.2 makes a floating literal `fromRational` of its exact value, of any number of digits, and 6.4 leaves Float's and
Double's range to the implementation and the results of overflow and underflow undefined, for it to choose ⊥, a
truncated value or a special value; 2010 keeps both as 98 has them, and neither says what `1e50 :: Float` is: the text
is underspecified. rhc gives IEEE's nearest value, as GHC 9.4.7 does in both modes, by the owner's ruling of
2026-12-15 ("1e50 :: Float should not crash rhc"): `1e50 :: Float` is `Infinity`, `1e-50 :: Float` `0.0`, a literal
of 70 digits the Double nearest it, and a hexadecimal or negative literal past the range an infinity of its sign; a
compile of the first stopped rhc before, and the VMs refused the third. The argument and the oracle are in
`tests/hs/readings.md`, R162. Rows: `tr.lit.float`, `std.float.ieee`.

### N27. Foreign.C.Types' newtypes are not exported abstractly

8.4.2 says "in order for a type defined by newtype to be used in a foreign declaration outside of the module that
defines it, the type must not be exported abstractly. The module Foreign.C.Types that defines the Haskell equivalents
for C types follows this convention; see Chapter 28" (T10:6910-6912). Chapter 28's export list names `CChar` to
`CDouble` alone, as an abstract type's, and its synopsis declares each `data CChar`, `data CInt`, ...
(T10:14480-14485, 14523, 14600), so that no foreign declaration outside the module could marshal one: the text is
contradictory. rhc follows 8.4.2, which names the module as one that follows its rule, and whose own examples,
`strlen`'s `CSize` and `sin` over `CDouble` (T10:6936-6946), need the constructors: each of the 23 C types of 28.1.1
to 28.1.3 is a newtype of its representation exported with its constructor (`CInt(..)`), where base 4.3 exports them
abstractly; `CFile`, `CFpos` and `CJmpBuf` (28.1.4), the targets of pointers alone, stay abstract `data`, as 28 gives
them. The lead's ruling on M16b's question (2026-12-15): a reading, not a deviation. The pin is
`lang/lib.foreignctypes.data.cint_constructor`, a foreign import outside Foreign.C.Types at CInt's constructor;
`tests/hs/ffi/programs/Report8` runs chapter 8's two examples. Rows: the 23 `lib.foreignctypes.data.*` of 28.1.1 to
28.1.3.

### R163. `floatToDigits`' first digit is not 0: base's estimate of the exponent

2010 prints no code for Numeric, and its 38.1 states `n >= 1`, `x = 0.d1d2...dn * (base**e)` and
`0 <= di <= base-1`, with no `d1 /= 0` (T10:16006-16017), so 2010's text has no ground here of its own: the ground,
contradictory, is 98's, where 14.1's `d1 /= 0` meets 14.4's estimate ``(p - 1 + e0) * 3 `div` 10``, which below about
1e-294 gives 23 Doubles a leading zero (`floatToDigits 10` of `2^-1070` is `([0,8],-321)`, shown `0.8e-322`). 2010's
library is base's, whose documentation 38 is: rhc's Numeric of 2010 is 98's code with base 4.3's estimate,
``(lx * 8651) `quot` 28738`` (`provenance.tsv`, `GHC/Float.lhs:635-637`), and base gives no leading zero. So rhc gives
the same digits in both editions, by the owner's word of 2026-12-15 ("fix floatToDigits B"): `2^-1070` is `([8],-322)`
and `8.0e-323`, as GHC 9.4.7 gives. 98's `d1 /= 0` row is no clause of 2010 (`lib.r.numeric.floattodigits.d1.h2010`,
Removed). The argument and the oracles of the estimate are in `tests/hs/readings.md`, R163.

2010's `floatToDigits` is base's at 0 too, by the owner's word of 2026-12-15 ("switch to base's ([0],0) as that seems
to match the 2010 text"): 38.1's `n >= 1` is of every `x >= 0`, and base 4.3 gives `([0],0)` at 0
(`GHC/Float.lhs:586`), where 98's code gives `([],0)`, `n = 0`, which 98 mode keeps (its 14.1 has `n >= 0`). rhc's
Numeric of 2010 takes base's equation, and with it formatRealFloat's two cases of 0 in the exponent format
(`GHC/Float.lhs:505,512`, `provenance.tsv`), so that 0 and -0 show in every format as they did, and as GHC 9.4.7
shows them under the 2010 shim (`lang/lib.r.numeric.signed.float.h2010_zero`); `floatToDigits` of 0 and -0 is
`([0],0)` in each base, as GHC 9.4.7 gives over its base (`lang/lib.r.numeric.floattodigits.n.h2010_zero`). 98's
`([],0)` row is no clause of 2010 (`lib.r.numeric.floattodigits.zero.h2010`, Removed). Rows:
`lib.r.numeric.floattodigits.shortest.h2010`, `lib.numeric.floattodigits.h2010`.

### R88. Negative floats in derived Show and Read: a negative zero too

11.4 keeps 98's 10.4, "syntactically correct", and 9.2's Show Float and Show Double are 98's printed code, which
R42 and R88 read with `showSigned showFloat`, so that a negative `Float` or `Double` is parenthesised above
precedence 6. A negative zero is parenthesised too, by the owner's word of 2026-12-15 ("fix the Just (-0.0) one in
both modes"): the test is `x < 0 || isNegativeZero x`, base 4.3's `showSignedFloat`'s (`GHC/Float.lhs:999-1002`,
`provenance.tsv`), so `Just (-0.0)` as GHC 9.4.7 prints it under the 2010 shim, where `showSigned`'s `x < 0` gives
`Just -0.0`, as Hugs prints it. 98's program `lang/der.show.neg.float_zero`, which the table shares, pins it in
both modes. The ruling is in `tests/hs/readings.md`, R88. Rows: `der.show.neg.float`, `der.show.readable`,
`der.read.neg`.
