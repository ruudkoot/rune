# Roadmap: rtt, Lean and Rocq on Rune

**rtt reads what Lean 4 and Rocq have proved, checks it again with kernels of its own, and compiles the programs in it
to Rune.** One program, two commands:

- **`rtt check`** reads Lean's export or Rocq's `.vo` files and answers *accepted*, *rejected*, *declined* or *out of
  resources*, with the axioms used and, on request, a comparison with the statement one meant.
- **`rtt compile`** erases proofs and types to a small typed language, Box, and hands Mid what any front end hands it.

**What the experiments showed** (*The experiments*). The prototypes are slices, not reviewed code. Mathlib whole and the
proof of the Riemann hypothesis were neither exported nor run.

- **A Lean kernel in SML on Rune is fast enough.** It accepts Lean's Init and Std in 0.60 and 0.62 times the official
  kernel's instructions, and two parts of Mathlib, the larger a quarter of its export by bytes, in 0.63 and 0.60 times.
  The best checkers need 6 to 13 times fewer instructions than it does. Its design follows one of them, so it is
  independent of Lean's kernel but not of every other.
- **A Rocq kernel is within reach, and its hardest half is unproven.** The slice takes Corelib and Stdlib at 0.96 times
  the instructions of Rocq's own checker `rocqchk`, and 77 files of MathComp at 1.25 times. It leaves out the guard,
  inductive types' conditions and modules' subtyping. Whole, Rocq's side is about twice the work of Lean's [estimate].
- **Erasure can keep nearly all types.** Under Lean's own eraser 98.4% of the signatures in Init and Std, and 91.3% in
  the package `Lean`, need no `any`. So Mid can get typed code. rtt's eraser does not exist yet.
- **Typed code should run well.** Programs lowered to Mid by hand need 0.8 to 3.0 times the instructions of OCaml's
  native code and 1.1 to 5.2 times stock Lean's. Untyped code runs badly until the cast out of `any` is done in line,
  which takes 8 lines.
- **Arrays are the hard question.** Lean updates an array in place when its reference count is one, and Rune has no
  counts. Copying makes linear programs quadratic. Version arrays do not, at 1.6 to 5.7 times stock Lean's instructions
  where rtt can prove a write in place safe, and up to 13.8 times where it cannot.

**What it plans:** 24 milestones in 7 gates, about 52,000 lines of SML with tests [estimate].

- **Both kernels at full scale, side by side,** as the owner chose (gates 1 to 3): Mathlib, Tau Ceti and the proof of
  the Riemann hypothesis for Lean; Stdlib and MathComp for Rocq.
- **The compiler** (gates 4 and 5): Box, the two erasers, arrays, Lean's runtime library, separate compilation.
- **Lean source without Lean** (gate 6): Lean's own elaborator, compiled by rtt. A cheap test comes first, and the owner
  decides on its result. It needs fibers, which Rune does not have.

**It objects to the brief in eleven places** (*What the brief gets wrong*). The ones that change the plan:

- `any` is in master already, and came from the Mid roadmap;
- checking and compiling are two products, and the kernels come first;
- Peregrine's typed form has no types on terms, so rtt has its own language and exchanges files with Peregrine;
- the brief does not mention arrays;
- "independently check" needs a definition: axioms, statements, and what rtt itself trusts;
- an erasing front end teaches little about dependent types in Rune, though its kernels do.

It was written on 2026-12-22 against master `f7c1221b9f`, on branch `rtt`.

## Status

Written 2026-12-22. **Decided 2026-12-26 and in execution since then.** The owner answered three questions before it was
written (*The owner's answers*), and on 2026-12-26 took D1 to D27, all as recommended. With D10 goes the way it
proposes to keep the guard clean: one author reads Rocq's code and describes the rules in words, and another writes the
SML from the description alone.

**What is being implemented:** M1 to M21, the milestones that need no fibers. M22 waits for the concurrent-runtime
roadmap, which is in execution too, and for the owner's word on M21's result (D25). The work is based on master
`ae28b4a6c0`, 480 commits after the pin and with ir-and-optimization merged. Citations of the form `path:line` stay
those of the pin `f7c1221b9f`.

**Rocq is 9.3.1 from now on, not 9.3.0** (2026-12-26, within D3's "9.3"). The guard of 9.3.0 accepts closed proofs of
`False` that 9.3.1 refuses (`docs/bugreport/rocq/guard`), and `rocqchk` 9.3.0 accepts them too. The number in a `.vo` is
90301. E4's figures for `rocqchk` are 9.3.0's and are taken again. Where a comparison is about modules, it is with
`rocqchk`, since `rocq` does not look again at the bodies of an applied functor.

**The documentation checks wait for the end** (the owner, 2026-12-26). *Done when* lines that name `make check-docs` are
held then, and `docs/lib` is stale until then.

| Gate | Milestone | Decisions | State |
|---|---|---|---|
| 1 | M1. The program, the libraries, the small corpora | D1-D3 | done 2026-12-26 |
| | M2. Lean's export read | D4 | done 2026-12-26; its bound on instructions not met |
| | M3. Rocq's `.vo` read | D4 | done 2026-12-26 |
| | M4. The shared store, tables and verdicts; two repairs in the VM | D5, D7, D8, D11, D17 | in progress |
| 2 | M5. Lean's kernel on the arena's tests, Init and Std | D5, D6, D8, D9, D26 | in progress |
| | M6. Rocq's conversion and typing on Corelib and Stdlib | D5, D6, D8, D10, D26 | in progress |
| | M7. Axioms and statements, for Lean | D11 | not started |
| 3 | M8. Lean at scale | D7, D12, D13, D26 | not started |
| | M9. Rocq's inductive types and modules | D9, D10 | not started |
| | M10. The guard | D10 | not started |
| | M11. MathComp, and Rocq at scale | D11, D13, D26 | not started |
| 4 | M12. Box | D15-D17, D26 | done 2026-12-26 |
| | M13. Lean erased | D14 | not started |
| | M14. Box to Mid, and the first program | D17, D19, D21, D22 | in progress, from Box's text; from Lean after M13 |
| | M15. Rocq erased | D14, D19, D21 | not started |
| 5 | M16. Instances specialised | D20 | not started |
| | M17. Arrays and strings | D18 | not started |
| | M18. Lean's runtime library | D22 | not started |
| | M19. Units and the store | D23 | not started |
| | M20. Programs, measured | D24 | not started |
| 6 | M21. The cheap test: Lean's parser from its compiled code | D25 | not started |
| | M22. The elaborator, without users' code | D25 | not started |
| | M23. Users' metaprograms | D25 | not started |
| 7 | M24. The close | D27 | not started |

### Found while writing this roadmap

In Rune, at the pin:

- **A cast out of `any` is a call into C** that returns its argument, about 56 instructions
  (`lib/compiler/backend/lower.sml:640-650`). A patch of 8 lines is in the drafts (M4).
- **Big integers go to GMP and back a byte at a time** (`runtime/intinf.c:440`, `:457`). It is 96% of the work of an
  `andb` of 600,000 bits. Doing it by words takes 2.9 to 154 times fewer instructions (M4).
- **A datatype named `any` is not Mid's `any`.** With `unsafe_cast` it makes tier 2 leave out a write barrier, and the
  collector then loses live objects (E6). It is no bug in what Rune promises, since `unsafe_cast` promises nothing, but
  a runtime library written that way would work in every test that does not reach tier 2.

In what others publish:

- **No test of the Lean Kernel Arena finds two holes** that the Lean slice had (E2). Both are easy to make, and one let
  a false proof pass.
- **`rocqchk` ends with success on a proof of `False`** that was compiled with the guard switched off. It names the
  constant in its summary (E4).
- **`rocqchk` compares a segment's stored checksum with another stored one** and does not compute it
  (`checker/checkLibrary.ml:323-324`).

In this roadmap's own work, kept because the gates must catch their like: a Rocq figure 16% below `rocqchk`'s, most of
it because constants in functors' parameters were not checked; a MathComp figure 3.4 times `rocqchk`'s that no single
module had shown (E4); and an array table that spoke against its own recommendation until a review asked what the
recommendation rested on (E7).

### Found while implementing it

In Rune, on master, each mended in a commit of its own with a test (the owner's rule of 2026-12-26: a bug found on
master is mended, not only listed):

- **`IntInf.fromString` took time quadratic in the digits:** 0.57 G instructions for 10,000 digits and 56.6 G for
  100,000, since `scan` multiplied the whole number by the radix for each digit. A literal of 100 KB in an export held
  `rtt check` for half a minute, and no limit could end it meanwhile. It reads blocks of digits now and joins them in
  pairs: 0.0094 G and 0.126 G (`lib/basis/intinf.sml`). The same loop stood in the compiler's lexer, in `Time` and
  in the readers of ten libraries, which use `IntInf.scan` now.
- **The digits, the ones and the length in bits of a long number** were taken off it a piece at a time in `lib/math`
  (`MathBits` and five copies of its `bitLength`): the decimal digits of a number of 100,000 bits took 29.1 G
  instructions and take 0.054 G.

In Rocq, each with a report under `docs/bugreport/rocq/guard`; nothing was sent to Rocq:

- **Four proofs of `False` that 9.3.0 accepts,** all known upstream and refused by 9.3.1. Its list of critical bugs
  says of two of them that 9.3 has the mend, which 9.3.0 does not.
- **Two refusals of good definitions,** in 9.3.0, 9.3.1 and on master, which we did not find reported: an inner
  function that is the argument of a variable, and branches whose types hold different inductive types at one place.

### Words used here

| Word | Meaning |
|---|---|
| the arena | the Lean Kernel Arena, which runs every submitted checker on the same files (*Checkers for Lean*) |
| Tau Ceti | a large library of formal mathematics in Lean, written by AI contributors beside Mathlib; the proof of the Riemann hypothesis uses it |
| elaborate | to turn what a person writes into full terms of the theory |
| LCNF, IR | two intermediate forms of Lean's compiler: the first has types, the second has the machine's only |
| instance, dictionary | the record of functions that a type class passes as an argument |
| the guard | Rocq's check that a recursive function ends |
| relevance mark | Rocq's note on a binder that says whether its type is a proposition whose proofs are all equal |
| tree of recursive arguments | what Rocq records of an inductive type, so that the guard can tell what is smaller |
| `mix`, `state` | two small programs that tell the array schemes apart (E7) |
| slice | a prototype that does part of the job, to measure it |

## The request

The owner's brief, `docs/plans/language/rtt.md` as it stood on 2026-12-22, which this file replaces, in full and as
written:

```
- this is a draft roadmap for rtt - a dependently typed front-end for rune (in the style of other alternative front-ends like rhc)
  - read critically and object where you disagree
- rtt will support both lean 4 and rocq front-end languages. may add agda, idris, twelf in the in future roadmaps
  - lib/language/lean
  - lib/language/rocq
- should compile to a language like LambdaBox-typed https://peregrine-project.github.io/
  - possibly via a core language for each front-end first
- then translates to Mid (please take the ir-and-optimization.md roadmap that is currently running into account - it adds an any type to Mid)
- rtt will serve as a testbed for designing a dependent types extension for rune itself and a fully formally verified compilation pipeline for rune in a future roadmap
- rtt should be able to independently check large formalizations like Mathlib, tau ceti, proof of the riemann hypothesis
```

### The owner's answers

Three questions went to the owner while this was planned. The answers of 2026-12-22:

- **How far "Lean 4 and Rocq front-end languages" goes: terms, then Lean source.** rtt first takes the terms that Lean
  and Rocq have elaborated, checks them and compiles them. A last gate compiles Lean's own elaborator with rtt and runs
  it on Rune, so that Lean source needs no Lean. Rocq stays at terms.
- **Which checker comes first: both, at full scale.** The recommendation was to finish Lean's kernel first and let
  Rocq's follow. The owner chose the two side by side. The milestones plan it so, with the shared parts before either
  (M1 to M4). By the milestones' sizes Rocq's side is 1.7 times the work of Lean's, and by the code of the kernels alone
  2.5 times [estimate], more than the question to the owner said.
- **How much to measure before writing: a medium campaign,** a survey and about eight experiments.

## What the brief gets wrong, leaves open, or makes dangerous

The brief asks to be read critically. It is right in its main choice: one program that reads both systems, erases to a
typed λ□ and hands Mid what it hands any front end. Eleven points need correcting or deciding.

1. **`any` does not come from ir-and-optimization; it is in master already.** The brief says that roadmap "adds an any
   type to Mid". The type came from the Mid roadmap (`docs/plans/ir/mid-proposals.md`, D12, M2), merged on 2026-12-16 as
   `2937942960`, with `unreachable` and the rule that `any` is made and used only by casts (`docs/ir.md:429-443`)
   [read]. ir-and-optimization reserves nothing for a dependently typed front end beyond erasure (its D38) [read]. What
   it does change for rtt is under *Relation to the other plans*.
2. **"Compile" and "check" are two products, and the brief treats them as one pipeline.** Checking a formalization
   never touches Mid: it reads terms and answers yes or no. Compiling needs the checker's type inference, because typed
   erasure asks for the type of every subterm. So the kernels come first, and the compiler rests on them, not beside
   them (D1). A user who only wants Mathlib checked should not wait for arrays, and one who wants a program compiled
   should not have to check Mathlib.
3. **Peregrine's typed form is not enough as it stands.** It types the environment only: constants, inductive types,
   constructor arguments, projections and aliases. Its terms are the untyped λ□ of its other form
   (`peregrine-tool/doc/format.md`) [read]. Mid wants a type on every binder. Peregrine's Lean front end produces no
   typed form at all, and programs with a cofixpoint are refused [read]. rtt therefore defines its own typed language,
   Box, which contains Peregrine's, and reads and writes Peregrine's files as an exchange format (D15, D16).
4. **"Possibly via a core language for each front end" is not a possibility but a necessity.** The two type theories
   differ in 14 places that a kernel must branch on, from proof irrelevance to modules (*The two theories*). The core
   of each front end is its kernel's own term language. The part they can share begins after erasure (D5, D15).
5. **"Lean 4 front end" hides the hardest part.** Lean's surface language is what its elaborator accepts: 343,803 lines
   of Lean in `src/Lean` at 4.38.0-rc1, 27% more than four versions before, with no specification and with users'
   programs running inside it (E8) [counted]. Two projects replace it by hand, in about 1.7 million and 525,000 lines,
   and both still run users' tactics from Lean's own compiled code (E8) [read]. The owner's answer avoids that: terms
   first, and Lean's own elaborator, compiled by rtt, last (D25).
6. **The brief does not mention arrays, and they are the hardest question on the compiling side.** Lean programs update
   arrays in place when their reference count is one. Rune has no reference counts, so a direct translation copies the
   array at every update: a quicksort of 3,000 elements then takes 700 times the instructions of an update in place (E7)
   [counted]. D18 answers this with version arrays, updated in place where rtt can prove it safe.
7. **"Independently check" needs a definition.** A kernel's yes says that a term has a type. It does not say that the
   type means what its name suggests, that no extra axiom was used, or that the checker is right.
   - rtt must print the axioms used and must compare the statements with a trusted file (D11).
   - Its own trusted base includes Rune's compiler, its JIT and its collector.
   - Its second Rocq kernel is worth more than it sounds, since `rocqchk` links Rocq's own kernel
     (`checker/dune`, `rocq-runtime.kernel`) and so shares its typing and conversion code [read].
8. **The large formalizations are moving targets.** Mathlib changes daily, Tau Ceti weekly, and the proof of the Riemann
   hypothesis has two editions, one ten times the other by its modules (D13); Lean changed its kernel's rules in 4.38.
   "Can check Mathlib" is a claim about a commit, a toolchain and an export format, and the roadmap pins all three (D3,
   D13).
9. **Checking at that scale is not free, but it is within reach.** This was the plan's stop rule: more than 10 times the
   official kernel's instructions on Lean's standard library, or a projected heap over 24 GB, would have sent the target
   back to the owner. The prototype needs 0.62 times the official kernel's instructions there, in 1.1 GB (E2) [counted].
   The best checkers are six to thirteen times ahead of the prototype.
10. **A testbed that erases teaches little about dependent types in Rune.** rtt never elaborates dependent types: it
    receives terms already elaborated, and it drops the types before Mid. What an extension of Rune would need, such as
    unification, implicit arguments, inductive families in Rune's own elaborator and a phase distinction, rtt does not
    touch. It does give that later roadmap three things: two tested kernels, a typed erased language with a lint, and
    figures for what erasure keeps (D26).
11. **"A fully formally verified compilation pipeline" cannot be prepared for by intention.** It becomes a few plain
    constraints here: Box's semantics agree with MetaRocq's λ□ where the two overlap, every representation has a text
    form and a lint, and an evaluator defines what a Box program means (D26). The owner's own brief for that roadmap is
    five lines so far (`docs/plans/formal-verification.md`).

One smaller point: Agda and Idris 2 would fit as later readers, since both elaborate to a small core that erases. Twelf
is a different kind of system, a logical framework whose programs are logic programs over its signatures, and it has no
erasure to functional code. A Twelf front end would share rtt's readers and little else (*Follow-on roadmaps*)
[inferred].

## Where we are

Everything here is master at `f7c1221b9f` (the pin), read in `.worktrees/rtt-base`, unless a branch is named. Every
statement is [read] unless it carries another marker.

### A second language on Rune

Four front ends for other languages exist: rhc (Haskell), rprolog, rscheme and rlisp. Each is a program of its own,
written in SML and built by Rune alone. Their libraries hold 45,224, 34,994, 33,997 and 57,551 lines of SML [counted].
The newest, rlisp, shows the pattern a fifth follows:

- a build file `rlisp.build` that names its libraries, then `lib/compiler/mid_lang.build` (Mid and everything below it,
  the shared driver parts `midsupport`, `midbuilder`, `sectionedstore` and `cli`), then its driver under `src/rlisp`;
- its plan in `RUNE_ONLY_PLANS` (`Makefile:148`), so that no other SML compiler reads it;
- the language itself as a library under `lib/language/lisp`;
- a test tier (`make test-rlisp`, `Makefile:1046`), its lines in `tests/runner/components.tsv` (`:180-189`), a section
  of `docs/testing.md` and a page `docs/rlisp.md`;
- compiled layers of its runtime library beside the program in `bin/`.

The owner's rules for these front ends hold for rtt too (`AGENTS.md`): Rune alone builds and tests them, a piece of
general use becomes a library of its own under `lib/`, and no mechanism is added for a single user.

### What Mid takes from a front end

`docs/ir.md` (*What a front end gives Mid*, `:1165-1185`) is the contract, and `MidLint.checkHandedOver` checks most of
it. What matters for rtt:

- **Mid is impredicative System F** with higher-kinded application, in A-normal form with join points, recursive ones
  included. Its types are checked, never inferred.
- **`any`** is a type name of no constructors, equal only to itself. A value of type `any` is made only by a cast and
  used only by one (`:429-443`). No value cast to `any` may be cast back to another ground type (`:913-917`). That rule
  is on the front end's honour: no lint sees it.
- **`unreachable`** takes no argument and has any type, for a branch the front end knows cannot run (`:1179`).
- **The value restriction** holds on what is handed over. A `Let` or `Val` whose scheme abstracts over a type variable
  binds a value or one of a few sanctioned forms (`:918-935`).
- **Suspensions:** `susp T`, `thunk_make` and `thunk_force` give a lazy front end its lazy positions (`:983-1016`).
  Mid itself is strict.
- **A variable of a datatype's type is evaluated,** and tier 2 trusts its representation. Nothing checks it but the
  types.

A cast into `any` costs nothing. **A cast out of it is a call into C at the pin:** `Lower` makes it the primitive
`unsafe_cast` (`lib/compiler/backend/lower.sml:640-650`), whose body returns its argument, and neither the loop nor the
JIT does it in line. Nobody had needed it to be fast: SML's functors and rhc cast rarely. An erased program casts all
the time (E6).

### The runtime

- **Values.** A value is one 64-bit word. An `int`, a `word`, a character and a constructor without an argument are
  immediates; `int` has 63 bits. The smallest object takes 16 bytes and a tuple of *n* fields 8 + 8*n*
  (`docs/runtime.md`, *Values and objects*).
- **No reference counts.** The collector is generational and moves objects. A program cannot ask whether it holds the
  only pointer to an array.
- **Big integers.** `IntInf` keeps a small number as an immediate and goes to GMP above that, bit operations included
  (`lib/basis/intinf.sml:319-383`, `runtime/intinf.c:513`).
- **Arrays of narrow numbers are not narrow.** `Word32Array` is the generic monomorphic array and takes 8 bytes an
  element (`lib/basis/mono_word32.sml:24`). Only byte arrays are packed, and `PackWord32Little` reads them a byte at a
  time in SML (`lib/basis/pack_word.sml`). The branch `ir-and-optimization` has since made those reads primitives (its
  M10).
- **Sharing.** `ptr_eq` compares two pointers and `rt_share` shares equal subterms of the heap (`src/isa/prims.sml:29`,
  `:613`).
- **Loading code.** `Runtime.link` adds a compiled unit to a running program and checks it as untrusted input
  (`docs/runtime.md`, *Loading a program*). A saved image keeps its pointers as distances from its start (`:1255-1262`),
  so it is read into the heap and not mapped [inferred].
- **One thread.** There are no fibers and no parallel workers. The concurrent-runtime roadmap (branch
  `concurrent-runtime`, `ebdbb6cfc2`, 2026-11-28) recommends both, but none of it is decided, merged or implemented.

### What the libraries give

- `lib/collections`: `HashTable`, `InternTable` (a key to a small number and back), `DynArray`.
- `lib/json`: `JsonStream` reads NDJSON events in bounded memory. The prototype reads the export with a reader of its
  own, since the lines have few shapes (E1).
- `lib/binary`: `ByteReader`, which Rocq's marshalled files need.
- `lib/digest`: SHA-256, for the statement files and the corpora's checksums.
- `src/kernel` is taken: it is the Jupyter kernel. rtt's shared kernel parts need another name (D2).

### Rune's own formal side

- **runespec** (branch `runespec`, finished as `2e893cc071`, not merged) writes the Definition of Standard ML once and
  generates from it. Its M9 exports the rules to HOL4, Isabelle, Lean and Rocq (`spec/generated/lean/SpecRules.lean`
  and its kin). That is a formalization about Rune that rtt could read (D26).
- **Verification of the compiler** exists as a brief of five lines (`docs/plans/formal-verification.md`).

### Lean and Rocq on this machine

- Lean's sources at 4.34.1 (`/home/ruud/spec-ref/lean4`) and toolchains 4.38.0-rc1 and -rc2. The second is the one the
  proof of the Riemann hypothesis uses.
- Rocq 9.3.0, its sources (`/home/ruud/spec-ref/rocq`) and its compiled Corelib and Stdlib, 693 `.vo` files of 45.0 MB
  [counted]. MathComp was built for this roadmap.
- The Lean Kernel Arena's tests, Mathlib at the arena's commit with its compiled files, Tau Ceti and the Riemann
  hypothesis repository, all pinned (*Corpora*).

## What the systems and the literature do

Two surveys: kernels and checkers, then erasure and code. Lean's sources are read at 4.34.1 and Rocq's at 9.3.0 unless
a release is named. "G" is 10^9 user instructions.

### Checkers for Lean

The Lean Kernel Arena (`https://arena.lean-lang.org`) runs 19 checkers on the same exports and publishes instruction
counts. Its Mathlib export is 6.74 GB in format 3.2.0, and 18 accept it. These are 12 of them [counted, from its
`results.json`; a thread count of 1 is inferred from the times]:

| Checker | G | Wall, s | Peak, GB | Threads | Design [read] |
|---|--:|--:|--:|--:|---|
| official, C++ | 7,245 | 649 | 6.15 | 1 | substitution; lazy unfolding by height |
| con-leche, Lean | 6,205 | 162 | 5.57 | 4 | hash-consed terms; consistency proved against a set-theoretic model |
| con-ron, Rust | 3,495 | 107 | 4.68 | 4 | 32-bit handles; refines con-leche |
| pestka, Aver | 1,478 | 96 | 3.82 | 4 | substitution, no evaluation to values |
| kefir, Rust | 968 | 47 | 1.35 | 8 | an evaluator only confirms; a second checker may reject |
| leap-kernel, Rust | 481 | 25 | 3.46 | 4 | evaluation to values, hash-consed; its engine proved sound in Lean |
| gruszka | 462 | 19 | 2.14 | 4 | ids into 13-byte columns, never whole terms |
| sokonanoda, Rust | 449 | 35 | 4.52 | 4 | conversion by closures; the slice of E2 follows it |
| rpylean, RPython | 371 | 11 | 2.12 | not stated | a tracing JIT |
| aitp | 282 | 12 | 0.91 | 8 | paged term store |
| hyperlean | 262 | 83 | 3.79 | 1 | evaluation to values; 16-byte nodes |
| lean-jl, Julia | 250 | 123 | 11.25 | 1 | evaluation to values; tables cleared at a limit |

What the table says:

- **The fastest two need 28 and 29 times fewer instructions than the official kernel.** What they share is evaluation to
  values over hash-consed terms, caches that survive from one declaration to the next, and no comparison of proofs
  [read; inferred].
- **A garbage-collected, JIT-compiled, single-threaded program is the fastest of all by instructions** (lean-jl). It is
  also the hungriest. Rune's kind of runtime does not rule the target out; memory is the harder half [inferred].
- **The leanest keep terms as indices, keep proofs as bytes until they are checked and drop them after,** and give
  their tables fixed sizes [read].
- **Four entries carry a proof** that what they accept is consistent, under stated assumptions: con-leche, con-ron and
  con-agua by one line of work, and leap-kernel by another. The last is of the kind E2's slice is, and it is fast. A
  proof of rtt's own kernel is out of scope here (D26), but these are where it would start.
- The projects' own descriptions were not verified, and many say that AI agents wrote them.

**Lean 4.38 changed the rules** (lean4 issue 14977): theorems are opaque to conversion, recursive propositions such as
`Acc` no longer eliminate into data, level comparison is complete, inductive types carry flags that the kernel checks,
and the export format is 3.2.0 [read]. A new kernel should start from these. The issue is still open on 2026-12-22, so
more may change.

**Lean's conversion is not transitive, and the ideal one is undecidable** (Carneiro's thesis). Consistency holds
relative to ZFC with *n* inaccessible cardinals for every *n*. A kernel that chains proved equalities is sound but
accepts more than the official one [read; inferred].

### Checkers for Rocq

- **The kernel** is 43,991 lines of `.ml` and `.mli`, around a lazy abstract machine (`kernel/cClosure.ml`) and an
  oracle for the order of unfolding [counted; read].
- **`rocqchk` is the separate checker, but not an independent one.** `checker/dune` links `rocq-runtime.kernel`, so it
  runs the kernel's own typing and conversion on `.vo` files. It leaves the bytecode and native conversion off by
  default (`checker/coqchk_main.ml:156`, `:180`).
- **MetaRocq** specifies the theory in Rocq and has a verified type checker, complete under an assumption of strong
  normalisation. The 2021 paper leaves out eta, `SProp`, modules and template polymorphism and takes the guard as an
  oracle (arXiv 2107.07670, section 6.1). Which gaps remain today was not established.
- **Rocq4All** (`https://metarocq.github.io/Rocq4All/`) checks both systems with one kernel by turning Lean's recursors
  into fixpoints and matches. It lacks template polymorphism, `Prop <= Type` and cumulative inductive types, spends
  17m13s of its 49m59s on Mathlib translating, and calls larger Rocq libraries "out of reach for now".

### The two theories

Where a kernel that served both would have to branch:

| # | Point | Lean | Rocq |
|--:|---|---|---|
| 1 | Proof irrelevance | all of `Prop` | only `SProp` |
| 2 | Conversion | equality | subtyping: `Prop <= Set <= Type` |
| 3 | Universes | level terms with `imax`, compared by normal form | a global graph of constraints; template and sort polymorphism |
| 4 | Elimination | recursor constants with rules | `match`, `fix`, `cofix` and a guard that reduces |
| 5 | From `Prop` into data | a field must be a proof or occur in the result; never for recursive or mutual types | empty or singleton types; by sort quality; `SProp` only when empty |
| 6 | Rule K | every eligible family | only in `SProp`, under a flag |
| 7 | Eta for structures and unit | all eligible structures | primitive, non-recursive records only |
| 8 | Nested inductive types | translated to auxiliary mutual ones | checked directly |
| 9 | Quotients | built in, with a reduction | none |
| 10 | Literals | `Nat`, `String`, byte arrays, equal to their constructor forms | 63-bit integers, floats, strings, arrays with primitives |
| 11 | Modules | none | functors, subtyping, names made convertible |
| 12 | Coinduction | none | `cofix` and negative records |
| 13 | Casts and flags | none | VM and native casts; switches for guard, positivity and universes |
| 14 | `let` inside inductive types | not in the format | in parameters and constructors |

### Where kernels have been wrong

- The arena keeps 47 tests from real bugs. By cause: 14 trusted derived data (recursors, flags, field counts), 8
  universe levels, 8 literals and native arithmetic, 6 the admissibility of inductive types, 6 the rules for projection,
  eta and K, 3 cache keys that left out context, 2 malformed input [counted].
- Rocq's own list of critical bugs (`dev/doc/critical-bugs.md`) has 85 fixed ones: typing 22, conversion machines 22 (14
  of them in the bytecode and native code), universes 13, modules 12, clashes with axioms 8, others 8. The guard has 18
  of them. Of the 5 not fixed, one is that `rocqchk` checks too little about declarations of primitives [counted].

### Beside a kernel's yes

- **Axioms.** A user must see them. `propext`, `Quot.sound` and `Classical.choice` are Lean's three; each `decide
  +native` adds one of its own since 4.29 [read].
- **Statements.** Lean's `comparator` compares a proof's statements, and every definition they use, with a trusted
  challenge file. The Riemann hypothesis repository has such a file, which imports Mathlib alone [read].
- **What no tool covers** is whether the challenge says what is meant.

### Erasure

| System | Erased form | Types that survive |
|---|---|---|
| MetaRocq | λ□ | none; the erasure is verified (POPL 2020; J. ACM 2025) |
| MetaRocq, typed | λ□ᵀ | on the environment only, of rank 1; an applied type variable loses its arguments |
| Peregrine | either of the two | as above; its Rust, Elm and typed Koka back ends use them; `cofix` is refused |
| lean-to-lambdabox | untyped λ□ | none |
| Lean's own compiler | LCNF in three phases | nearly System Fω with an erased type at first; type variables erased in the second |
| Rocq's extraction | MiniML | ML types, with `Obj.magic` where they fail |
| CertiRocq, Idris 2 | untyped | none |
| Agda's GHC back end | Haskell | approximate types with `Any` and `unsafeCoerce` |

- **Mid holds more than any of these forms:** rank-n types, impredicativity, higher kinds and a named erased type. So
  `any` is needed only for what System F cannot say: a type that computes on a value, what an index teaches a branch,
  and a transport along an equality [inferred].
- **Lean gave up checking its own typed IR** after treating the erased type as a wildcard (`LCNF/Check.lean:16-77`).
  Mid does not, and Box must not either (D15, D17).
- **Dearging** removes the arguments that erasure leaves dead, with proofs that it is right (arXiv 2108.02995).

### Arrays without mutation

- **Lean** counts references, updates in place at a count of one and copies otherwise. Lean 4.38 adds
  `Array.markLinear`, which stops the program at a copy that was not meant [read: `lean.h:1164-1181`].
- **Rocq's kernel** keeps version arrays after Baker: the newest version holds the array, an older one holds a
  difference and a pointer to the newer (`kernel/parray.ml`) [read].
- **lean-to-lambdabox** measured such arrays in OCaml: a quicksort in 0.518 s against Lean's 0.163, one pair of several
  in its own results [read].

### Lean's elaborator elsewhere

Two projects run Lean source without Lean. slean (about 1.7 million lines of Rust) and leap (525,000 for elaborator and
tools) replace the elaborator with native code of their own; both run users' tactics from the intermediate code that
Lean stores, and both keep Lean's object layout and its reference counts [read]. No project was found that runs Lean's
own elaborator over a tracing collector.

## The experiments

Eight, run on 2026-12-22 on the machine this was written on, beside another campaign that had priority. The prototypes
are slices written to answer a question. None is reviewed code, and M1 starts from none of them as it stands.

**Marks.** [counted]: a count that the load does not change, of instructions, bytes or sites. "G" is 10^9 user
instructions of the whole process (`perf stat -e instructions:u`), "VM instructions" are `runevm --count`'s. [timed]: a
time, taken at a load of 16 to 42 and only an indication. [read]: read in a source or a document. [inferred]: concluded,
not observed. [estimate]: a guess with a reason. An unmarked figure in this section is [counted].

| | Question | Answer |
|---|---|---|
| E1 | What is in Lean's exports, and how fast can Rune read them? | an eighth of the cost of checking; 77% to 82% of the terms are used by proofs only |
| E2 | Can Rune check Mathlib? | probably: two parts of it accepted, the larger a quarter by bytes, in 1.4 GB; the whole was not run |
| E3 | How do Rocq's terms come in? | `.vo` read directly, with the counts OCaml's own reader gives |
| E4 | What does a Rocq kernel need? | everything the libraries use; `rocqchk`'s speed is within reach; the hardest half is unproven |
| E5 | What does typed erasure keep? | nearly all: 98.4% of signatures in Init and Std free of `any` |
| E6 | How good would the code be? | 0.8 to 3 times OCaml's instructions and 1.1 to 5.2 times Lean's, written by hand and typed; the cast out of `any` must be mended |
| E7 | Arrays without reference counts? | version arrays: slower than a sticky bit where proofs succeed, safe where they fail |
| E8 | Is Lean's elaborator on Rune reachable? | nothing found rules it out, given fibers and those arrays; a cheap test comes first |

### E1. Lean's exports

A reader in SML for the NDJSON of `lean4export` and a census.

| | Init | Std (with Init), our own export |
|---|--:|--:|
| File | 396,791,172 bytes | 655,560,418 bytes |
| Declarations | 68,493 | 114,949 |
| of them theorems | 49,009 | 80,954 |
| Expressions, shared | 6,958,570 | 11,001,505 |
| the same as trees | 1.0 * 10^9 | 4.0 * 10^9 |
| Names | 340,768 | 629,586 |
| Levels | 597 | 4,497 |
| Expressions still needed once every proof is checked | 1,284,001 (18%) | 2,548,490 (23%) |
| Most expressions alive at once, if each is dropped after its last use | 134,403 | 231,115 |
| Reading alone | 19.1 G, 428 MB | 32.0 G, 437 MB |

- The two rows above the last are the case for D7: most terms are used by proofs only. A kernel that drops them holds a
  small part of the file.
- Applications are 85% of the expressions of Init. The deepest nest of binders is 162 in Init and 512 in Std. No literal
  has more than 65 bits.
- `.olean` files were not read. On paper a reader would need Lean's object layout for each version.

**The scale of the targets** [counted]: the arena's Mathlib export is 6,744,548,877 bytes and 118.7 M lines. The proof
of the Riemann hypothesis imports 17,026 modules with 12.06 GB of compiled files, against Mathlib's 6.19 GB for 9,469.
Of the 12.06 GB, 5.96 are Mathlib's, 3.83 Tau Ceti's and 2.03 the proof's own. Its 818 source files hold 479,102 lines,
comments included.

### E2. A Lean kernel in SML

**The slice** is 2,238 lines: a reader, levels, conversion by evaluation to hash-consed values with 4.38's rules,
literals with native operations behind checked definitions, quotients, and inductive types derived and compared, nested
ones included. Its values, environments, evaluation, conversion and typing follow the design of sokonanoda, a descendant
of the checker nanoda (*Corpora*); the reader, the store, the tables and the checks of inductive types are its own. It
ran on the register VM at the pin with a heap of 1 GB and a nursery of 32 MB. Every row is the last version, with both
holes below closed.

| Export | Declarations | Rune | Official kernel | Ratio | Peak, Rune / official |
|---|--:|--:|--:|--:|---|
| Init | 68,493 | 156.5 G | 260.0 G | 0.60 | 1,064 / 458 MB |
| Std, our own export | 114,949 | 244.6 G | 392.3 G | 0.62 | 1,069 / 721 MB |
| Mathlib up to `Topology.MetricSpace.Basic` (18% of its bytes) | 290,830 | 411.5 G | 648.8 G | 0.63 | 1,158 / 1,087 MB |
| Mathlib up to `Analysis.SpecialFunctions.Exp` (25%) | 367,510 | 580.8 G | 962.2 G | 0.60 | 1,201 / 1,455 MB |

Every declaration was accepted in every row. The slice needs 21,000 to 22,500 instructions a term on all four.

**The tests.** The 466 tests of the arena's archive all have the right verdict: 248 good ones and 218 bad ones, the 48
heavy ones (the class `perf`) included. The arena has 480 small tests; the archive lacks 14 of them, among them the 11
corner cases.

**Others are further ahead.** sokonanoda needs 26.3 G on Init, 42.5 G on Std and 71.2 and 97.1 G on the two parts of
Mathlib, on one thread. So the slice needs 5.8 to 6.0 times its count. hyperlean needs 11.7 G on Init [read, the arena's
results], a thirteenth of the slice's. Counters in both programs, on the first 60 MB of Init (21.2 G against 3.7), say
where sokonanoda's lead comes from:

- The slice does 1.2 to 1.4 times the work: 6.6 M arguments applied against 4.7 M, and 1.8 M new application nodes
  against 0.8 M, since sokonanoda keeps an application to several arguments as one node.
- Each step costs four to five times as much [inferred]. Hash tables take 5.0 G of the 21.2, the collector and
  allocation in C 3.8, making values and environments 3.5, inductive types 3.1, reading 2.7, unpacking terms 1.4.
- What could be won [estimate]: a cheaper table probe 14%, one node for several arguments 10%, native code 15%, cheaper
  checks of inductive types 7%, arrays that the collector does not scan 6%. Together about half, which leaves the slice
  at three times sokonanoda's count. Parity is not a goal of this roadmap.

**Memory.**

- Live data grows with the number of terms, at 19 to 23 bytes a term: 158 MB at the end of Init, 237 of Std, 433 and 525
  of the two parts of Mathlib. Of the 525, terms are 218, the table that keeps names unique about 131, names 72,
  declarations 70.
- The peak is what the collector is given. Init runs in 510 MB with 222.8 G, in 696 MB with 181.7 G and in 1.1 GB with
  151.6 G (an earlier version, 3% cheaper).
- Keeping terms as SML datatypes costs 65 bytes more a node than the word of the packed store.
- The memory tables can be bounded: at most 1,000,000 entries cost 1% more instructions on the larger part of Mathlib,
  100,000 cost 11% on the start of Init and 20,000 twice as many.

**Why it is fast enough.** On the first 10,000 declarations (13.3 G): emptying the tables after each declaration gives
37.8 G. Trusting inductive types gives 11.4 G. Reading and declaring without checking gives 2.2 G. So the work is in
conversion, and what is remembered from one declaration to the next carries it.

**Two holes, which no test of the arena finds.** Closing them, with the smaller changes made at the same time, cost 3%
on Init:

- a name's index in the export could be defined twice, so that a declaration checked under one name was used under
  another. With the tables emptied after each declaration a false proof passed; with them kept, an old entry happened to
  stop it (`results/E2/holes/redefined-index.ndjson`, `results/lead/hole1.txt`);
- a session's identities were packed two to a key at 31 bits each, without a bound. Past it two different terms may
  count as one. With 16 bits, to provoke it, 15 of the 248 good tests were refused and no bad one accepted; nothing
  shows that it could not be.

A fuzzer that damages one node of a genuine declaration ran 2,700 times on the version before last. It found 7
differences from the official kernel and neither hole. Three were wrong flags that the slice accepted and now checks,
three were recursors that differ only in proofs, and one was a good file refused. The holes are closed, and both are
tests in M5.

**What the slice does not check.**

- Axioms are accepted without a word, and statements are not compared (M7).
- `unsafe` and `partial` declarations are skipped.
- A native operation is recognised by a 64-bit hash of its definition that is not cryptographic. Whoever can make a
  collision can make a false proof. M5 compares the definitions themselves.
- Recursors are compared up to conversion, not exactly, and unknown fields of the export are ignored.
- Running out of stack ends the program without a verdict. Running out of heap ends it with status 2, the VM's own,
  which is also the arena's code for *declined* (M4).

**One thing in Rune's runtime.** The test with numbers of 600,000 bits took 558 G where the official kernel needs 26.7:
96% of it is GMP importing and exporting a number a byte at a time (`runtime/intinf.c:440`, `:457`). Doing it a word at
a time takes 154 times fewer instructions for such a number, 56 times fewer at 1,000 bytes and 2.9 times fewer at 16
(`results/lead/gmp-import.txt`, a C program outside the VM). M4 takes it.

**Mathlib whole was not run.** Its export needs Lean to hold 6.19 GB of files and its own tables beside another
campaign; the attempt spent 43 minutes reading from disk and was stopped. The larger part above is 25% of the export's
bytes and, by sokonanoda's counts, about a fifth of the work. For the whole, by three routes [estimate]: 108 M terms at
the slice's cost a term give 2.3 to 2.4 T instructions; sokonanoda's own count on Mathlib times 6.0 gives 2.6 T; the
official kernel's times 0.63 gives 4.6 T, which is the upper end, since the official kernel's cost a line grows with
depth and the slice's has not. That is 30 to 55 minutes at the usual rate and over an hour at the slowest seen, with 2
to 2.4 GB of live data in a heap of 3 to 5 GB. **What could spoil it** is one declaration that explodes. The parts are
mostly Mathlib's foundations, and nothing in them says that there is none.

### E3. Rocq's compiled files

A reader in SML of OCaml's marshalled format and of the two segments of a `.vo` that a checker needs.

- **All 693 files of Corelib and Stdlib and 77 of MathComp are read,** 45.0 MB of the former in 11.2 G and 79 MB. A
  program of 46 lines of OCaml that uses Rocq's own types gives the same total for every kind of node in constants and
  their proofs, over the 693 files and over 23,230 of MathComp's 51,854 constants. The types inside inductive
  declarations, universes and constraints were not compared; M3 does that.
- **`checker/values.ml` describes both segments completely.** Library objects are opaque there and a checker skips them.
- **Proofs are stored apart,** and a constant names its proof with the sections and functor substitutions still to be
  applied. This was the least documented part.
- **Sharing matters:** 2.44 M stored nodes stand for 24.5 M as trees, so an exporter that writes trees writes ten times
  as much.
- **Rocq4All's exporter** was read, not run. It needs a development version of Rocq and leaves out template
  polymorphism, `Prop <= Type`, modules as such and arrays.
- **`rocqchk` does not recompute a segment's checksum;** it compares two stored ones (`checker/checkLibrary.ml:323-324`)
  [read].

### E4. A Rocq kernel in SML

**The slice** is 2,325 lines: the universe graph, conversion with `Prop <= Type`, template polymorphism, `match`, `fix`
and `cofix`, primitives, sections and functor substitution of proofs. It leaves out the guard, positivity, the trees of
recursive arguments, the sorts of inductive types, relevance marks and the subtyping of modules.

| Library | Constants | Rune | `rocqchk` | Ratio | Peak, Rune / `rocqchk` |
|---|--:|--:|--:|--:|---|
| Corelib | 2,079 | 2.0 G | 4.2 G | 0.47 | 55 / 36 MB |
| Stdlib with Corelib | 104,170 | 577.9 G | 602.1 G | 0.96 | 2,527 / 1,765 MB |
| MathComp, 77 files and what they need | 54,174 | 536.9 G | 427.9 G | 1.25 | 1,076 / 673 MB |

Nothing failed and nothing was given up. `rocqchk` counts 53 constants more on Stdlib, probably the separate
implementations of sealed modules, which the slice does not visit [inferred]. **What the slice leaves out flatters it.**
By `rocqchk`'s own profile, checking inductive types is 7.8% of the work on Corelib and 0.7% on Stdlib; the guard's part
does not show apart.

**Two corrections made on the way,** both kept here because the gates must catch their like:

- The first figure for Stdlib was 16% below `rocqchk`'s. It took 25,057 constants in the signatures of functors'
  parameters as given.
- MathComp cost 3.4 times `rocqchk`'s count at first, though the single modules tried before were level. The types of a
  template inductive's arguments were inferred twice, doubling at each level of nesting. **Single modules do not
  predict a library.**

**Damaged files.** One number or reference was changed in each of 560 files, all made from 14 modules of Corelib. Both
programs refuse 379 and accept 52.
The slice alone accepts 129, and `rocqchk` alone none. Of the 129, 67 change relevance marks, 27 the sorts of inductive
types, 23 a fixpoint's recursive argument, 9 an index and 3 a reference: all belong to what the slice leaves out.

**Files with a check switched off.** Rocq writes a `.vo` for `Fixpoint loop (n : nat) : False := loop n` compiled under
`Unset Guard Checking`, and likewise for a type that is not positive. `rocqchk` accepts both, ends with success and
names the constant only in its summary. It refuses `Type : Type` compiled under `Unset Universe Checking` [run for this
roadmap]. So such files can serve as bad tests (M6).

**The census.** Stdlib and MathComp stress different things, and neither can stand for the other:

| | Corelib and Stdlib | MathComp |
|---|--:|--:|
| Uses of `Prop <= Type` | 8,798 | 6,160 * |
| Functors; applications | 356; 710 | 4; 4 |
| Primitive records | 4 | 327 |
| Casts by the bytecode machine | 2,630 | 12 |
| Universe levels; constraints | 3,197; 12,545 | 14,293; 87,281 |
| Fixpoints looked at for the guard | 2,627 | 861 * |
| of them structural at sight | 1,973 | 760 |
| need the argument's type reduced | 617 | 17 |
| call on something not seen to be smaller | 19 | 62 |
| pass the function on | 18 | 22 |

The rows with a star, and those under the last of them, count the 77 files of MathComp and what they need; the others
the 77 files alone.

Rewrite rules, native casts and files with the guard or the universe check switched off do not occur.

### E5. What typed erasure keeps

The types of what Lean compiles, read after **Lean's own** type erasure (LCNF, the typed intermediate form of its
compiler), with the casts counted that a System F reading of the body needs. Eliminators that Lean generates are left
out, and so are 137 declarations on which the census failed.

| | 19 benchmarks | Init and Std | The package `Lean` |
|---|--:|--:|--:|
| Definitions | 275 | 15,089 | 37,496 |
| Parameters that are proofs; types | 0.3%; 22.4% | 4.7%; 25.0% | 0.1%; 3.2% |
| Parameters of type `any`, or containing it | 0 | 0.56% | 2.22% |
| Signatures without `any` | 100% | 98.4% | 91.3% |
| Casts to or from `any`, a body | 0.13 | 0.031 | 0.014 |
| Casts of every kind, a body | 0.54 | 0.031 | 0.061 |
| Bodies without a cast | 90.2% | 99.3% | 99.5% |

- Most of the package `Lean`'s `any` parameters come from one habit, an opaque type that hides a recursion. An eraser
  that keeps such a constant as an abstract type has no `any` there [inferred from samples].
- **Rocq,** by its own extraction on 27 modules of Stdlib and two programs: 202 `Obj.magic` in 54,454 nodes, 143 of them
  in one file on constructive reals; 97.7% of 2,461 terms have none.
- **Kernel terms cannot be compiled as they stand in Lean.** Structural recursion through `brecOn` makes an insertion
  into a red-black tree quadratic: 114.0 M against 1.68 M VM instructions for 4,000 insertions. Of 57,217 compiled
  definitions, 1,918 are `partial`, 1,195 `unsafe` and 1,227 otherwise opaque to the kernel.
- The eraser measured is Lean's, not ours. MetaRocq's was read and not run.

### E6. The code

Eight programs lowered to Mid **by hand**, once with their types and once with `any` everywhere, and others over numbers
and streams. No eraser and no Box took part. Millions of instructions:

| Program | Typed | All `any`, at the pin | All `any`, cast in line | OCaml | Lean |
|---|--:|--:|--:|--:|--:|
| Red-black tree, 300,000 | 1,079 | 8,555 | 2,403 | 529 | 1,007 |
| the same with checkpoints | 1,621 | 9,170 | 2,911 | 963 | 1,085 |
| Constant folding, 20 | 3,930 | 9,819 | 6,040 | 4,892 | 753 |
| Derivatives, 9 | 2,133 | 5,574 | 2,127 | 1,779 | 815 |
| Binary trees, 14 | 390 | 2,032 | 413 | 130 | 277 |
| Quicksort, 200 | 3,799 | 76,529 | 19,554 | 1,831 | 1,808 |
| Union-find in a monad, specialised | 2,707 | 14,668 | | | 2,022 |
| the same through dictionaries | 25,414 | 59,816 | 19,449 | | |

- **The cast.** At the pin a cast out of `any` is a call of a C function that returns its argument, about 56
  instructions. `patches/any-cast.patch` (8 lines in `emit.c` and `fastprim.h`) makes it a move between registers. It
  agrees with the pin on 55 runs of these programs at every tier and under both stress modes, and on `tests/lang`: 726
  runs match the expected output and the other 66 give what the pin's VM gives; 25 programs were left out because they
  do not compile with a plain command. `make check`, the sanitizers and the 32-bit builds were not run.
- **ir-and-optimization's branch** gives 9% to 19% fewer instructions on four of the eight typed programs, 3% to 5%
  fewer on three and 2% more on constant folding. It does not change the cast.
- **`any` for a function's type is costly in memory:** without its arrow a function of five arguments makes four
  closures a call. So an arrow is always kept (D17).
- **Numbers.** `IntInf` against machine integers: 114 against 103 on a search tree over `Z`, 62 against 58 on a merge
  sort, 8.9 against 6.3 on a program over `nat`. As datatypes: 1,746, 1,623 and 1,240. OCaml's machine integers print 0
  for the factorial of 400; Rune's raise `Overflow`.
- **Cofixpoints** through `susp`: a stream of 300,000 elements in 565 M instructions and 79 MB.

**A trap for whoever writes the runtime.** This program prints 100000 on the interpreter and at tier 1, and dies at
tier 2:

```sml
datatype any = ANY
val cast = _prim "unsafe_cast" : 'a -> 'b
val a : any array = Array.array (100000, ANY)
fun fill i = if i < 100000 then (Array.update (a, i, cast (i, i + 1)); fill (i + 1)) else ()
```

followed by enough allocation to fill the nursery and a read of the array. A datatype of constants is never a pointer to
the compiler, tier 2 leaves out the write barrier, and the collector loses the pairs. It was run twice, by two agents,
with the same result (`proto/c/trap/trap.sml`). Mid's own `any` is the only safe one.

### E7. Arrays without reference counts

Eight programs from one Lean source, each over several array libraries with typed elements. The two tables are under
D18. What they rest on:

- **In place** (unsafe) is the bound: 0.9 to 3.3 times Lean's instructions.
- **Version arrays** need 1.6 to 5.7 times Lean's with every provable site in place, and 1.6 to 13.8 times with none.
- **A sticky bit,** marked by hand at the right places, needs 1.5 to 3.9 times Lean's, and 7.4 times where old versions
  are read.
- **The element's type matters as much as the method:** quicksort in place takes 1.33 G with typed elements, 2.20 G with
  `any` elements and the cast in line, 5.36 G at the pin.
- **The flag.** `mix` writes in place to versions that nothing else holds yet, while older versions hang on the same
  buffer. Without the flag it prints 904328345 where copying prints 66746754 (10,000 elements). With one flag on the
  buffer it prints what copying does, and quicksort costs no more, 2.297 G against 2.331 (`results/lead/mix.tsv`).
- **`state`,** written after a review asked what the recommendation rests on: an array inside a record, updated 200,000
  times at a site that no proof reaches. With 16,000 elements the sticky bit takes 342.7 G and version arrays 0.22 G
  (`results/lead/state.tsv`, `proto/lead/state`).

**The analysis** follows what a function uses up and whether its result is new, through closures, join points, fields
and references, over 331,161 functions of the LCNF that Lean stores:

| Sites | Number | Proven in the function | Through its callers | Needs a copy for callers that hand over | Really shared | Other |
|---|--:|--:|--:|--:|--:|--:|
| Init and Std | 2,835 | 45.0% | 3.3% | 31.4% | 5.6% | 14.7% |
| of them `set`, `uset`, `swap` | 342 | 21.9% | 2.9% | 74.9% | 0.3% | 0.0% |
| Init, Std and `Lean` | 31,865 | 49.5% | 5.3% | 30.7% | 5.4% | 9.1% |
| of them `push` | 12,941 | 58.6% | 7.5% | 25.2% | 6.4% | 2.3% |
| of them `set`, `uset`, `swap` | 10,220 | 33.4% | 6.3% | 58.9% | 0.6% | 0.8% |

These are libraries, whose callers are partly unknown. As whole programs Lean's benchmarks prove 61% to 93% of their
sites, and the eight programs above 77%. The copies of functions that the fifth column speaks of were not built, so
their yield and their cost in code are unknown. On the eight programs Lean's own runtime copies a shared array only at
sites that the analysis leaves unproven, and once for each empty array that is a constant.

### E8. Lean's elaborator on Rune

Sizing only; nothing was built.

- **914 extern names** in Init, Std, Lean and Lake at 4.34.1; 508 are reachable from the batch compiler. Of these 64 are
  Lean's own code, about 292 are thin wrappers, about 129 need work and 23 can be refused [inferred from their kinds].
- **Threads are not optional.** `lean -j0` panics at the first promise.
- **Reference counts are assumed** by 2,097 pushes and about 600 mentions of hash maps in `src/Lean`. An object's
  address is a key or a hash at about 13 places; Rune's collector moves objects, so they need another.
- **Loading Init** as heap objects would take about 400 MB and all of Lean 2.3 GB, which every major collection would
  mark [estimate, from 49 of Init's 687 modules].
- **The toolchain stores the elaborator's IR,** the last form before C, in `.ir` files. They are memory images like
  `.olean` files, so a Lean program must print them. The IR has no types but the machine's. Compiling it tests the
  arrays and the runtime library on real Lean code without erasing any of Lean's sources (M21).

## Constraints

- **Rune alone builds rtt** and tests it, as it does the other front ends (`AGENTS.md`). No other SML compiler is asked
  to.
- **Rune's own language comes first.** Nothing here may cost SML compile time or code quality. The two changes below
  Mid that rtt asks for, the cast in line and big integers by the word, must leave SML's programs unchanged or better.
- **No form is added to Mid for rtt.** Everything it needs is there. Representation, unboxing and specialisation
  below Box are ir-and-optimization's.
- **A generic piece goes to `lib/`** with its own tests and documentation; nothing is built for a single user.
- **The kernels are the trusted part,** and stay small enough to read: no cleverness without a measured reason, and each
  fast path beside the slow one it must agree with.
- **Third-party proofs are untrusted input, and building them runs their code.** rtt reads files; until gate 6 it runs
  nobody's metaprograms. The corpora are built in a sandbox without the home directory or, after fetching, the network.

## Architecture

```
 Lean source ........(M21-M23: Lean's own elaborator, compiled by rtt).......
      |                                                                      :
 lean / lake                                                                 :
      |                                                                      v
 export (NDJSON) --> lean/reader --> cic terms --> Lean kernel --> report   Lean on Rune
      |                                   |            |
 compile-side export                      |            +-- inference --+
      +---------------> lean/erase <------+                            |
                             |                                         |
                             v                                         |
 Peregrine .ast <------>    Box   --> specialise --> arrays --> Mid --> Low --> bytecode or native
                             ^                                         |
      +---------------> rocq/erase <------+                            |
      |                                   |            +-- inference --+
 .vo files ------> rocq/reader --> cic terms --> Rocq kernel --> report
```

**Four libraries under `lib/language`, one beside them, and a driver** (D2):

| Place | Holds |
|---|---|
| `lib/language/cic` | the store of terms, a word a node, and its accessors; memory tables with a bound; reports; the pins |
| `lib/language/lean` | the export's reader; levels; Lean's values, inference, conversion and inductive types; the eraser |
| `lib/language/rocq` | the marshalled format's reader; the universe graph; Rocq's values, inference and conversion; inductive types, the guard, modules; the eraser |
| `lib/language/box` | Box, its lint, text and evaluator; Peregrine's format; specialisation; the array analysis; Box to Mid |
| `lib/versionarray` | the arrays that compiled programs use (D18) |
| `src/rtt` | the commands `check` and `compile`, options, the store |

**The kernels** (D5 to D10). A reader gives numbered terms in the store, in the file's order. For each declaration the
kernel evaluates terms to values in environments. The values are hash-consed, so that two equal ones usually have one
number and a comparison ends at once. Types are inferred, and pairs of values are compared by unfolding the one that
stands later. What was learnt, both that pairs are equal and that they differ, stays for the next declaration until a
table reaches its bound. A theorem's proof is dropped after its check. Inductive types are derived again from their
constructors and compared with the file. The two kernels are written over the same store and the same tables, but
nothing that decides a question of the theory is shared.

**The report** (D11) is made from what the kernel recorded, never from the file's own claims.

**Erasure** (D14, D15). An eraser walks a definition with the kernel's inference beside it. A subterm whose type is a
proposition, a type or a universe becomes the box and its binder goes. A subterm that computes keeps its type,
translated to Mid's types where System F can say it and to `any` where it cannot. Where the translation of the type a
term has differs from the one its place asks for, a cast through `any` is put; D17 says what holds for a cast at depth.
The result is Box, and Box's lint checks it. So the eraser's types are trusted only at its casts. Those are counted, and
Box's evaluator tests them.

**Box to Mid** (D17 to D22). Three passes run on Box: specialisation of instances, the array analysis, and arity. Then
each construct has its image:

| Box | Mid |
|---|---|
| an inductive type | a datatype with the constructors' masks applied; a type of one constructor with one field left keeps its box unless ir-and-optimization's representation removes it |
| a match | `Case`; a branch that cannot happen is `unreachable` |
| `fix` | functions; several at once where they are mutual |
| `cofix`, `Thunk` | `susp` |
| `Nat`, `Z` and their kin | `IntInf`, with the checked table's operations |
| an array update | a version update, or a write in place at a proven site |
| a leaf System F cannot type | `any`, with a cast |
| a constant without a definition | the table's SML, or a stop that names it |

**The trusted base.** For `rtt check`: the exporter that wrote the file (for Lean; a `.vo` is Rocq's own), the reader,
the kernel, `IntInf` and GMP, Rune's compiler, its VM and collector. That is a different set from Lean's (C++, its
compiler) and from Rocq's (OCaml), which is what makes a second yes worth having. For `rtt compile`: that, M13's
exporter, the forms of functions that Lean's compiler uses in place of the kernel's (D14), the eraser's casts, the
tables of numbers and externs, and the array analysis.

## Decisions

**All are taken as recommended (owner, 2026-12-26).** Each section gives the question, the options, the recommendation,
the evidence, the strongest argument against it and what would reopen it, as they were put to the owner. The owner's three answers (*The owner's answers*) are taken as given and
are not asked again.

**Where your time is best spent:** D5, D10, D13, D14, D17, D18 and D25. D9, D16, D21, D24 and D27 are confirmations,
with no close second.

| | Question | Recommended | Lands in |
|---|---|---|---|
| D1 | One product or two | A: one program, `rtt check` and `rtt compile`; checking stands alone | M1 |
| D2 | Where the code lives | A: four libraries under `lib/language`, one for arrays, one driver | M1 |
| D3 | Versions of Lean and Rocq | A: one of each, pinned; a bump is a commit of its own | M1 |
| D4 | How terms come in | A: `lean4export`'s NDJSON; Rocq's `.vo` read directly | M2, M3 |
| D5 | One kernel or two | B: two conversion loops over shared parts | M4, M5, M6 |
| D6 | Evaluation and conversion | B: evaluation to hash-consed values, with memory across declarations | M5, M6 |
| D7 | The term store and memory | B: a word a node; proofs dropped after their check; bounded tables | M4, M8 |
| D8 | Literals and native arithmetic | A: `IntInf`; an operation is native only after its definition is checked | M4, M5, M6 |
| D9 | Inductive types | A: derive everything and compare it with the file | M5, M9 |
| D10 | How much of Rocq's theory | A: all that Stdlib and MathComp use, the guard in full | M6, M9, M10 |
| D11 | What `rtt check` answers | A: four verdicts, axioms always, statements compared on request | M4, M7, M11 |
| D12 | One thread or several | A: one; nothing waits for the concurrent runtime | M8 |
| D13 | What "large formalizations" means | A: a pinned list and a budget for each | M8, M11 |
| D14 | Where erasure starts | A: a typed eraser of our own, over the kernels' inference | M13, M15 |
| D15 | The typed erased language | A: Box, with types on terms and Mid's types | M12 |
| D16 | Peregrine | A: its files read and written; an exchange, not a stage | M12 |
| D17 | Where `any` appears | A: only at the leaves of a type; the cast done in line first | M4, M12, M14 |
| D18 | Arrays and strings | A: version arrays with a cut-off and a flag, in place where proven | M17 |
| D19 | Numbers | A: `IntInf` by a checked table; fixed widths to Rune's own | M14, M15 |
| D20 | Dictionaries | A: rtt specialises them in Box | M16 |
| D21 | Cofixpoints and thunks | A: `susp` | M14, M15 |
| D22 | Axioms, externs and effects | A: a table; what is missing is listed, and fails by name when it is called | M14, M18 |
| D23 | Units and the store | A: the shared sectioned store, with array and specialisation facts in the interface | M19 |
| D24 | Which back end | A: the VM; native code through ir-and-optimization's back end, nothing of rtt's own | M20 |
| D25 | Lean's elaborator on Rune | A: the last gate, opened by a cheap test | M21-M23 |
| D26 | What the two later goals reserve | A: four constraints, checked | M5, M6, M8, M11, M12 |
| D27 | Follow-on roadmaps | A: five, named | M24 |

### D1. One product or two

**Question.** Is rtt a compiler that happens to check, a checker that happens to compile, or both?

- **A. One program with two commands.** `rtt check` reads terms and answers. `rtt compile` infers types for what it
  needs, erases it and compiles it; with `--check` it checks it first. Checking uses nothing of the compiler's middle or
  back. **Recommended.**
- **B. Two programs** over one library.
- **C. A checker only,** with the compiler in a later roadmap.

**The evidence.** Typed erasure asks for the type of every subterm, which only a kernel's inference gives exactly (E5),
so the compiler needs the kernels. Mathlib's 6.7 GB of terms contain no program anyone wants to run, so the checker does
not need the compiler. One program shares the readers, the pins and the messages. The four other front ends are one
program each.

**Against.** `rtt check`'s trusted base should be small, and A links a compiler into the same program. The answer is a
rule: the checking command's units are listed, and a test fails if one of them names a unit of Box, the erasers or Mid.

**What would reopen it.** A user who audits the checker and wants a program without the rest: B is then a build file.

Lands in M1.

### D2. Where the code lives

**Question.** The brief names `lib/language/lean` and `lib/language/rocq`. Where do the shared parts go?

- **A. Two more libraries.** `lib/language/cic` holds what both kernels use: the term store, universe levels'
  common parts, memory tables, reports. `lib/language/box` holds the typed erased language, its lint, its text form, its
  evaluator, Peregrine's format and the lowering to Mid. `src/rtt` holds the driver. The version arrays of D18 are of
  general use and become a library of their own, `lib/versionarray`. Lean's runtime library (M18) is SML that compiled
  programs link and lives in `lib/language/lean/runtime`. **Recommended.**
- **B. One library `lib/language/rtt`** with everything shared.
- **C. The shared parts inside `lib/language/lean`,** used by Rocq's.

**The evidence.** The two shared parts have different users: a later Agda or Idris reader needs Box but perhaps not the
kernels' parts, and a proof checker needs the kernels' parts but not Box. "Kernel" is taken in this tree by the Jupyter
kernel (`src/kernel`), so the library is named after the calculus of inductive constructions.

**Against.** Four libraries mean four headers, four documentation trees and full doc comments on every signature
(`AGENTS.md`). Parts that turn out not to be shared would move again.

**What would reopen it.** At M6, `cic` holding only what one kernel uses.

Lands in M1.

### D3. Versions of Lean and Rocq

**Question.** Both systems change their formats and their rules. Which versions does rtt read?

- **A. One version of each at a time, pinned.** Lean: 4.38.0-rc1, the arena's, with export formats 3.1.0 and 3.2.0,
  since the arena's corpora use both. The proof of the Riemann hypothesis was built with rc2; M8 checks that the
  prelude's definitions are the same there, and the pin moves to 4.38.0 when it is released. Rocq: 9.3's `.vo`. A bump
  is a commit of its own that reruns the arena, the libraries and the comparison with the official checkers.
  **Recommended.**
- **B. A range of versions,** with the rules chosen by the file's version.
- **C. Lean at 4.34.1,** whose sources are on this machine.

**The evidence.** Lean 4.38 changed conversion, elimination and level comparison at once (*What the systems and the
literature do*); the proof of the Riemann hypothesis and the arena's Mathlib are both at 4.38. A `.vo` is a marshalled
OCaml value and tied to one release; its magic number says which. The rules of two versions in one kernel are two
kernels in one, and where the arena's bugs came from [inferred].

**Against.** A user with last year's project cannot check it without moving it to the pinned version first.

**What would reopen it.** A formalization the owner wants that will not move to the pinned version.

Lands in M1. The pins may move again in M8 and M11, each time as D3 says.

### D4. How terms come in

**Question.** What does rtt read?

- **A. For Lean, the NDJSON of `lean4export`. For Rocq, `.vo` files directly.** **Recommended.**
- **B. For both, an exporter's text:** `lean4export` and Rocq4All's exporter, or a plugin of our own.
- **C. For both, the binary files:** `.olean` and `.vo`.

**The evidence.** E1: the export is Lean's own exchange format, in its core since 4.35 and the arena's input; reading
all of Init takes 19 G instructions, an eighth of checking it [counted]. E3: a reader of `.vo` in SML, 660 lines, agrees
with OCaml's own reader in the totals of every kind of node over the 693 files of Corelib and Stdlib and a part of
MathComp [counted]. Rocq4All's
exporter loses template polymorphism, `Prop <= Type`, modules and primitive arrays, all of which the libraries use, and
any exporter runs Rocq, whose word rtt should not need.

**Against.** Two readers in two styles. The `.vo` format is internal: the file that describes it changed by 36, 68 and
66 lines in the last three minor releases and by 528 before those [counted], and a wrong reading could be a wrong
theorem. The comparison with OCaml's reader stays as a test for each pinned release; an exporter of our own, about 300
lines of OCaml [estimate], is the way out if a release rewrites the format. Lean's export of Mathlib needs Lean, more
memory than this machine had to spare beside other work, and 6.7 GB of disk; reading `.olean` would need neither.
`.olean` is a memory image tied to Lean's object layout, and the arena does not test it.

**What would reopen it.** Export time or size becoming what users complain of; then `.olean` as a second reader, held to
the first.

Lands in M2 and M3.

### D5. One kernel or two

**Question.** Lean and Rocq share a calculus and differ in 14 places. How much code do their kernels share?

- **A. One kernel** with a switch at each difference, or a translation of one into the other's terms as Rocq4All does.
- **B. Two conversion loops over shared parts.** Each theory has its own values, its own inference and its own
  conversion. They share the term store, the memory tables, the arithmetic, the reports and the test harness.
  **Recommended.**
- **C. Two kernels that share nothing.**

**The evidence.** Conversion and derived data are where kernels are wrong. Of the arena's 47 real bugs up to 25 touch
conversion, literals and levels counted in, and 14 are trusted derived data; 8 of Rocq's critical bugs are in the lazy
machine and conversion. A switch in the middle of conversion is a new place to be wrong for both theories. Rocq4All pays
a third of its Mathlib time for translation and excludes what the two theories do not share. The prototypes were written
apart, by two agents, and their main files, with evaluation, inference and conversion, came to 1,154 and 997 lines
[counted]: small enough to have twice.

**Against.** The evaluator is the same idea written twice: both agents arrived at closures over levels, remembered
values and remembered comparisons. One core for both exists and works, and a later proof would rather have one. A bug in
the shared idea, such as a wrong key in a memory table, will be fixed in one kernel and stay in the other. The
differential tests of each are the answer (*Testing and oracles*).

**What would reopen it.** The two conversion loops, once written, differing in fewer places than the table says.

Lands in M4 (the shared parts), M5 and M6.

### D6. Evaluation and conversion

**Question.** How does a kernel decide that two terms are equal?

- **A. By substitution and weak-head reduction of terms,** as Lean's official kernel does.
- **B. By evaluation to values in environments,** the values hash-consed, with results remembered from one declaration
  to the next. Proofs of a proposition are not compared where the theory says they are equal. Unfolding goes by height
  (Lean) or by Rocq's oracle. Pairs found equal and pairs found different are remembered; equalities are not chained.
  **Recommended.**
- **C. B with equalities chained in a union-find,** as hyperlean does.

**The evidence.** Of the four arena entries that need the fewest instructions on Mathlib, three are of kind B; aitp is
the exception. leap-kernel, of kind B too, comes with a machine-checked proof of soundness for the engine it runs [read:
its own claim], so the design can be proved right and not only tested. E2: B in SML needs 0.60 times the official
kernel's instructions on Init and 0.62 times on Std; emptying the memory after each declaration makes the first 10,000
declarations 2.8 times dearer [counted]. E4: remembering comparisons of stuck terms took one Rocq constant from not
ending to 0.1 G [counted]. C accepts more than the official kernel does, so that a difference in verdict would no longer
mean a bug.

**Left out, with its reason:** two of the arena's checkers, kefir and diesis, let a second run have the last word before
they reject. That guards against a wrong *no*, which on real proofs is likelier than a wrong *yes*. rtt starts without
it, since two paths can also disagree; M8 adds it if a corpus is refused that the official kernel accepts and the cause
is not found.

**Against.** The official kernel works by substitution, so a difference in verdict is harder to trace. Evaluation adds a
kind of bug of its own, a
memory key that forgets a part of the context; three of the arena's tests are such bugs, and the prototype had one of
its own (E2). M5's fuzzing and a mode that empties the tables after each declaration are there for that.

**What would reopen it.** A class of wrong answers that the tests keep finding.

Lands in M5 and M6.

### D7. The term store and memory

**Question.** How are terms kept, so that Mathlib and the proof of the Riemann hypothesis, about twice its size, fit?

- **A. As SML datatypes,** hash-consed.
- **B. A word a node:** the node's kind and its two children packed into one 63-bit immediate, in chunks of an array;
  larger nodes in side tables. A theorem's proof is dropped once it is checked. Memory tables have a bound and are
  emptied when they reach it. **Recommended.**
- **C. B in packed byte arrays with 32-bit fields.**

**The evidence.** E2: a datatype node costs 65 bytes more than a packed word's 8 [counted]. Live data grows by 19 to 23
bytes a term [counted], so Mathlib would keep 2 to 2.4 GB and the Riemann proof about twice that [estimate]. Bounding
the tables at a million entries costs 1% on the larger part of Mathlib, at 100,000 11% [counted]. 82% of Init's
expressions and 77% of Std's are used by proofs only [counted]. C needs the word reads that ir-and-optimization has just
made primitives and saves half of 8 bytes.

**Against.** Packed terms give up pattern matching and the type checker's help, in the code where a mistake is a wrong
theorem. The packed store by itself saves no instructions (E2). The accessor functions are the answer: one module knows
the layout.

**What would reopen it.** The proof of the Riemann hypothesis not fitting in 24 GB with B.

Lands in M4; the bounds are set in M8.

### D8. Literals and native arithmetic

**Question.** Both systems let a kernel compute with machine arithmetic what their definitions say in unary. When may
rtt?

- **A. `IntInf` for Lean's `Nat`; Rocq's 63-bit integers, floats, strings and arrays by Rune's own operations; and in
  every case only after the definition the operation replaces has been checked to be the expected one.**
  **Recommended.**
- **B. By name alone,** as an operation called `Nat.add`.

**The evidence.** Eight of the arena's bugs are here, and 26 of its tests forge definitions of the prelude. The
prototype compares a hash of the definition and everything it uses with the genuine one (E2); its hash is weak, and M5
compares the definitions themselves. Rocq's ZmodBase and Uint63 need all of the integer primitives, some libraries the
rest (E4).

**Against.** The table of expected definitions is tied to one version of Lean's prelude and changes with it. That is one
more thing D3's bump must redo.

**What would reopen it.** Lean marking the native operations in the export.

Lands in M4 (big integers into and out of GMP by the word), M5 and M6.

### D9. Inductive types

**Question.** The files carry what follows from an inductive type's constructors: recursors and their rules, flags,
counts. Is it trusted?

- **A. No. rtt derives all of it and compares;** a difference is a rejection. **Recommended.**
- **B. Trusted, with a warning.**

**The evidence.** Trusting derived data is the largest single cause of the arena's bugs, 14 of 47. Deriving costs
little: 17% on the first 10,000 declarations of Init (13.34 G against 11.41) [counted, E2].

**Against.** Eleven of the arena's corner cases may be answered either way, so a strict comparison may refuse a file
that the official kernel takes. Such a case is recorded with its reason.

**What would reopen it.** Nothing foreseen.

Lands in M5 (Lean) and M9 (Rocq).

### D10. How much of Rocq's theory

**Question.** Which parts of Rocq must the second kernel have to check Stdlib and MathComp?

- **A. All that the two libraries use:** cumulative universes with constraints, template and sort polymorphism, `SProp`,
  primitive records with eta, sections and functors, primitive types, `cofix`, and the guard in full. A term cast by the
  bytecode machine is checked by the ordinary conversion. Rewrite rules are refused. **Recommended.**
- **B. A with the guard's hard cases trusted** and named in the report: 37 of Stdlib's 2,627 fixpoints and 84 of
  MathComp's 861 (E4).
- **C. The theory of MetaRocq,** without modules and template polymorphism.

**The evidence** (E4) [counted]. Nothing in A can be left for later: Stdlib uses `Prop <= Type` 8,798 times and template
instances 1.6 million times, and has 356 functors; MathComp has 327 primitive records and 87,281 universe constraints.
Rewrite rules occur in neither library. All 5,980 casts by the bytecode machine that the slice met while checking pass
by ordinary conversion; the files hold 2,642. Of 2,627 fixpoints in Corelib and Stdlib, 1,973 satisfy a plain structural
test, 617 need the type of the recursive argument reduced first, 19 call on something not seen to be smaller and 18 pass
the recursive function on.

**Against.** Two and a half times the code of Lean's kernel, some 5,000 lines against 2,000 without tests [estimate],
and the slice says nothing about its hardest half. The guard is 959 lines of OCaml without comments, 18 of Rocq's 85
fixed critical bugs are in it, and its rules are written down in full nowhere but in the code, so following it means
following its mistakes. B gives Stdlib and MathComp sooner, with 121 named exceptions out of 3,488. That is a fair
result to publish on the way, and M10 passes through it; as an end it would leave the reader to judge 121 terminations
by hand.

**A question of licence.** The guard would be written after `kernel/inductive.ml`, which is LGPL 2.1, and Rune is CC0.
Reading an algorithm and writing it anew in another language is one thing, following it rule by rule may be another. The
owner should say whether they are content with a rewrite from a description in words, made by someone other than the
writer of the SML.

**What would reopen it.** Rocq adopting a specified guard; a library outside the two that needs rewrite rules or fast
bytecode conversion.

Lands in M6 (reduction, conversion, typing), M9 (inductive types, modules) and M10 (the guard).

### D11. What `rtt check` answers

**Question.** What does a user get besides yes or no?

- **A. One of four verdicts, and always a report.** *Accepted*; *rejected*, with the declaration and the reason;
  *declined*, for a feature or a check that rtt does not have, with a list; *out of resources*. The report names the
  pins, counts what was checked, lists every axiom the chosen theorems use, the native operations used and whatever was
  not checked. `--compare FILE` compares the theorems' statements, and every definition they rest on, with a trusted
  export of the challenge. **Recommended.**
- **B. The arena's exit codes alone.**

**The evidence.** The arena separates decline from reject because a kernel that lacks a feature must not call a proof
wrong. A kernel that runs out of memory has said nothing at all, and the prototype did so on one test (E2). Lean's own
manual asks its users to look at axioms and to compare statements in a separate tool. The Riemann hypothesis repository
ships the challenge file that `--compare` needs.

**What "independent" may claim.** The report for Lean may say that a separate implementation, sharing no code with
Lean's, accepted the terms. It must also say that the design is of nanoda's line, since a mistake in the shared idea
would be in both. For Rocq it may say so of everything but the guard, which is written after Rocq's (D10), and may add
that `rocqchk` shares its kernel with Rocq. `rocqchk` also ends with success on a proof of `False` compiled with the
guard switched off, and names it only in its summary (E4); rtt rejects it. Neither may say that the theorem means what
its name says, nor that the file is what the prover holds: Lean's exporter wrote it, and `--compare` reads both sides
through the same exporter.

**Against.** More output for a question of yes or no. The first line is the verdict, and the exit code follows the
arena's.

**What would reopen it.** Nothing foreseen.

Lands in M4 (the verdicts), M7 (Lean) and M11 (Rocq).

### D12. One thread or several

**Question.** Several of the fast checkers use four or eight threads. Should rtt wait for them, or plan for them?

- **A. One thread.** The design keeps a declaration's check a function of the declarations before it, so that a later
  roadmap can share the work out. Nothing here waits for the concurrent runtime. **Recommended.**
- **B. Several processes,** each checking a part of the file and reading all of it.
- **C. After the concurrent runtime.**

**The evidence.** The two arena entries that need the fewest instructions run on one thread. E2's projection for Mathlib
is under the time the arena allows, which is 68.7 minutes, on one thread. The concurrent runtime is undecided.

**Against.** A reader who sees 11 seconds for Mathlib elsewhere will find rtt slow. B would give a real gain for little,
since checking is most of the work and declarations are nearly independent; it costs each process the memory of the
terms.

**What would reopen it.** Mathlib over an hour on a quiet machine at M8: then B, as a small milestone. Reading is about
13% of the work and serial, so threads alone would gain at most 7.5 times.

Lands in M8.

### D13. What "large formalizations" means

**Question.** When has rtt done what the brief asks?

- **A. When it accepts a pinned list, each entry with a budget,** and rejects what it must. **Recommended.** The list:

| Corpus | Size | Budget, one thread |
|---|---|---|
| The arena's small tests | the 466 of its archive | every verdict right |
| Init, Std | 68,493 and 114,949 declarations | no more instructions than the official kernel |
| Mathlib, the arena's commit | 6.74 GB of export, 118.7 M lines | no more than the official kernel, 7,245 G; 8 GB |
| Cslib, the arena's | 2.75 GB | no more than the official kernel, 2,043 G |
| Cedar; the Navier-Stokes and Euler blowup proofs, the arena's | 0.90 and 1.56 GB, format 3.1.0 | the arena's official kernel declines both, so the measure is the kernel of each export's own release, taken in M8 |
| Tau Ceti and the proof of the Riemann hypothesis, compact edition | 17,026 modules with Mathlib, 12.06 GB of compiled files | no more than the official kernel, measured in M8; 24 GB; the challenge compared; only Lean's three axioms |
| runespec's export of the Definition of Standard ML | small | accepted, if it builds at the pin (D26) |
| Corelib and Stdlib | 693 files | no more than twice `rocqchk`; nothing given up |
| MathComp | the parts named in M11 | no more than twice `rocqchk`; nothing given up |

- **B. A with the original archive of the Riemann proof in place of the compact edition:** 175,187 modules and an export
  of 61.6 GB [read], nine times Mathlib's.
- **C. Mathlib alone.**
- **D. Whatever users bring.**

**The evidence.** Both slices are inside these budgets on what they were run on (E2, E4), but the Rocq slice leaves out
checks that will cost something, the guard first of all. The proof of the Riemann hypothesis is about twice Mathlib by
the size of its compiled files [counted].

**Which proof.** The compact edition is the community's repository and depends on Mathlib and Tau Ceti, which the brief
names too. Others have checked both: six kernels took the compact edition, and Lean's own, nanoda and con-leche the
archive [read]. So rtt's yes would not be the first. It would add an implementation in another language, on another
runtime.

**Against.** The budgets are proposals, not promises. Nothing of the Riemann proof was exported or run, and its export
is the step with the least behind it (*Risks*).

**What would reopen it.** M8's first full run of Mathlib.

Lands in M8 and M11.

### D14. Where erasure starts

**Question.** From which form of a program does rtt erase?

- **A. From terms, with an eraser of our own** that asks the kernels' inference for each subterm's type. For Rocq the
  terms are the kernel's. For Lean they are the declarations as Lean's compiler sees them: the recursive form of a
  function where Lean kept one, with the replacements its attributes name applied. A small Lean exporter of our own
  writes them, since `lean4export` leaves them out. **Recommended.**
- **B. For Lean, from Lean's stored LCNF,** the output of its own front end.
- **C. From the kernel's terms in both systems.**

**The evidence.** C fails for Lean. Structural recursion reaches the kernel as `brecOn`, and code made from it is
quadratic: 4,000 inserts into a red-black tree take 68 times the VM instructions (E5) [counted]. Of the 57,217
definitions that Lean compiles in Init, Std and the package `Lean`, 7.6% have no usable kernel term at all: they are
`partial`, `unsafe` or otherwise opaque [counted]. B works and is specialised already, but approximates the types: it
shows 2.7 times the casts between two known types in the package `Lean`, and it trusts Lean's optimiser. A keeps the
types exact, and one eraser design serves both systems.

**Against.** Lean's own step from terms to LCNF is 923 lines of special cases, for matchers, `noConfusion`, quotients
and `Decidable`, and changes between releases. When the last gate runs Lean's elaborator, stored LCNF comes for nothing.
M13's exporter prints it too, as an oracle: both routes must give programs with the same output.

**What A trusts.** The replacements that `implemented_by` (988 constants) and `extern` name, the recursive form that
Lean kept of a function, which nobody proves equal to the kernel's term, and the 7.6% that have no kernel term. Lean
trusts the same. `rtt compile` lists the ones a program uses, and a theorem about a program holds for its kernel term
only.

**What would reopen it.** The special cases still being chased at M20.

Lands in M13 (Lean) and M15 (Rocq).

### D15. The typed erased language

**Question.** What is the common language of the two erasers?

- **A. Box: λ□ with types on its terms.** Its terms are MetaRocq's: variables, functions, application, `let`,
  constructors, matches, projections, `fix`, `cofix`, constants, literals and the box itself. Its types are Mid's:
  rank n, higher kinds, abstract type constants and `any`. Every binder, `let` and result has a type, and type
  application is explicit. Arguments that are proofs, types or dead indices are gone, and each constant and constructor
  keeps the mask of what was removed. A lint checks it, a text form writes and reads it, and an evaluator defines what
  it means. **Recommended.**
- **B. Peregrine's typed λ□ as it is.**
- **C. No common language:** each eraser writes Mid.

**The evidence.** E5: 98.4% of the signatures of 15,089 definitions in Init and Std are System F types without `any`,
and 89.6% of all are of rank 1 with first-order kinds, with 0.03 casts a body [counted, on Lean's own eraser]. So the
types are there to keep. In code they are worth 1.0 to 5.1 times the instructions even once the cast is cheap (E6)
[counted]. B has no types on terms and only rank 1. C would put matches, `fix` with several arguments, dearging,
specialisation and arrays in two places.

**Against.** It is one more language, when Peregrine's is specified and partly verified. Two things pay for it: it
contains Peregrine's, so that programs go across (D16), and its common part has MetaRocq's meaning, so that a later
proof can start from a verified erasure (D26).

**What would reopen it.** Peregrine typing its terms.

Lands in M12.

### D16. Peregrine

**Question.** Is Peregrine a stage of rtt, a file format or nothing?

- **A. A file format.** rtt reads and writes `.ast` files, both kinds. Reading recovers the terms' types from the
  environment, with casts where that fails; writing drops them. Peregrine's evaluators then judge rtt's erasure, and
  Agda reaches rtt through Peregrine's own front end before a roadmap for it exists. **Recommended.**
- **B. A stage:** rtt calls Peregrine to erase.
- **C. Nothing.**

**The evidence.** B would make rtt need Rocq and OCaml to compile a program, and Peregrine's Lean front end gives no
types. A costs a reader and a writer of S-expressions [estimate: 400 lines].

**Against.** Exchange is lossy: rank n and higher kinds become `any` on the way out, and a program with `cofix` cannot
go at all. An oracle that covers most programs is still an oracle.

**What would reopen it.** The format changing faster than it is used.

Lands in M12.

### D17. Where `any` appears

**Question.** When does a type become `any`, and what does it cost?

- **A. Only at the leaves of a type, and only where System F has no word for it:** a type computed from a value, a
  branch whose index refines a type, a transport, an axiom of unknown type. Never an arrow, never a type variable, never
  an opaque type. An array's or a list's element is `any` only where the element's own type is computed. And the cast
  out of `any` is done in line first. **Recommended.**
- **B. Everything `any`,** as an untyped erasure would give.
- **C. A, without the change to the VM.**

**The evidence.** At the pin a cast out of `any` is a call into C of about 56 instructions; programs with `any`
everywhere need 2.5 to 20 times the typed ones' [counted, E6]. In line it is a register move. With
`patches/any-cast.patch`, 8 lines, the same programs need 1.0 to 5.1 times the typed ones', and typed programs without
casts are unchanged [counted]. The patch agreed with the pin on 792 runs of `tests/lang` and under the JIT's stress
modes; `make check`, the sanitizers and runeopt's templates remain.

**A cast at depth needs a word from the owner.** A type may hold `any` inside: `list (F b)` is `list any` when `F`
computes on `b`. Where a branch has learnt `b`, or a proof transports, the same list is used as `list int`. That is a
cast between two types that differ only where one has `any`, and Mid's contract forbids it: no value cast to `any` may
be cast back to another ground type (`docs/ir.md:913-917`).

- At the pin every datatype and array has one layout whatever its elements are, so such a cast would be harmless, and
  ir-and-optimization decided against layouts by instance (its D16, option C) [read].
- **Proposed:** the contract allows a cast between two types that agree but for `any`, and whoever later gives a
  datatype a layout by instance takes such types out. This changes a rule of Mid's, not its code.
- **Otherwise** the eraser converts by copying the structure. That is right without any change to Mid, costs time
  linear in its size at each such place, and cannot be done for a function's type without a wrapper.
- How often it happens was not counted. The 0.56% of parameters that hold an `any` in Init and Std bound it (E5).

**An `any` of rtt's own would be wrong.** A datatype of constants with an unchecked cast looks like one and is unsound:
tier 2 takes such a value for a constant, leaves out the write barrier, and the collector loses the object. A short
program shows it (E6). Only Mid's `any` makes the promise, and SML cannot name it. So SML code that handles a value of
unknown type is polymorphic in it.

**Against.** The casts that remain sit in evaluators over indexed types and in functions like `printf`, which people
write in these languages on purpose and which stay slowest: a typed evaluator of 20 lines has 11.

**What would reopen it.** A program people care about spending over a tenth of its time in casts.

Lands in M4 (the cast), M12 (Box and its lint) and M14 (the casts in Mid).

### D18. Arrays and strings

**Question.** Lean's programs assume that updating an unshared array is free. How does rtt give them that without
reference counts?

- **A. Version arrays, updated in place where rtt proves it safe.** The newest version holds the buffer; an older one
  holds a difference. A read through more differences than the array is long copies instead. An update at a site where
  an analysis shows that no older version is live writes in place. A buffer from which an older version hangs carries a
  flag, and a write in place tests it. The element type is kept. Strings share the buffer of their longest version, so
  that appending is cheap. **Recommended.**
- **B. A sticky bit:** an array is marked at every place where a second reference may arise, and copied when a marked
  array is updated.
- **C. Copying,** with writes in place at proven sites.
- **D. Reference counts for arrays alone.**
- **E. A with B's mark:** version arrays that write in place unless marked, the mark set while the program runs instead
  of the site proven beforehand.

**The evidence** (E7) [counted]. Instructions against stock Lean's, every scheme with typed elements. Both B and "every
site proven" assume perfect knowledge: the places were marked by hand where Lean itself would count.

| | In place everywhere (unsafe) | B, marked by hand | A, every site proven | A, no site proven |
|---|--:|--:|--:|--:|
| quicksort, 300,000 | 3.3 | 3.9 | 5.7 | 13.8 |
| sieve, 2,000,000 | 1.3 | 1.7 | 2.5 | 7.4 |
| hash map, 200,000 | 2.2 | 2.3 | 2.8 | 5.1 |
| grid, nested arrays, 400 | 2.6 | 3.3 | 3.4 | 10.3 |
| union-find, 300,000 | 1.4 | 1.6 | 1.7 | 2.8 |
| queens, 9, which shares | 0.9 | 1.5 | 1.6 | 1.6 |
| reading 200 old versions of 10,000 | wrong | 7.4 | 5.5 | 5.4 |
| string, 1,000,000 appends | 2.7 | | | |

**With perfect knowledge B is the faster one,** by up to 1.5 times here and by 2.0 times on `mix`, which updates each
new version 16 times. A wins only where old versions are read. What decides is what happens without that knowledge, and
the program `state` measures it: an array held in a record that a loop passes on, as Lean's `modify` does, 200,000
updates. In G instructions:

| Elements | B, site proven | B, site unproven | A, site proven | A, site unproven |
|---|--:|--:|--:|--:|
| 1,000 | 0.036 | 21.1 | 0.040 | 0.213 |
| 4,000 | 0.036 | 85.0 | 0.041 | 0.214 |
| 16,000 | 0.037 | 342.7 | 0.042 | 0.216 |

- Taking the array out of the record makes a second reference, so B must mark it and copy at every update unless the
  record is proven dead. The cost grows with the array. A's does not.
- **Proofs fail often.** 48.3% of the 2,835 update sites in Init and Std are proven, 54.8% with the package `Lean`. For
  `set` and its kin in Init and Std it is 24.8%. Whole programs do better, 61% to 93%.
- C is B without marks and has the same fault: quicksort of 3,000 with no site proven takes 700 times the instructions
  of an update in place.
- **The flag is not optional.** Without it, a write in place to a new version changes the older ones that hang from its
  buffer. The first design had this fault, and `mix` shows it.
- E was not built. It has A's representation, so it cannot beat A at a proven site; it could help at the unproven half.
  M17 measures it first.

**Against.** A gives up as much as half the speed that B has with good proofs, to be safe with bad ones. If the analysis
were to prove nearly every site in whole programs, B would be the better choice. The second argument: reading an old
version writes to it, so arrays shared between threads would need a lock when threads come. The third: a wrong proof
gives a wrong answer, so the analysis is trusted. A mode that runs every program with no site proven is its test, and B
has no such mode that ends in reasonable time.

**What would reopen it.** Over 90% of the sites proven in M17's programs; the concurrent runtime.

Lands in M17.

### D19. Numbers

**Question.** What do `Nat`, `Int`, Rocq's `nat`, `positive`, `N` and `Z`, and the fixed-width types become?

- **A. The unbounded ones become `IntInf`,** recognised by name, with a table of operations that replace the
  definitions. Each entry is checked against the kernel's own definition on samples. `UInt8` to `UInt32`, `Int8` to
  `Int32` and `Char` become `int`, wrapped where Lean wraps; `UInt64`, `Int64` and the two `Size` types become Rune's
  64-bit words; `Float` becomes `real` and `Float32` `Real32.real`; Rocq's 63-bit integers become `word`, which has 63
  bits. **Recommended.**
- **B. Datatypes as defined.**
- **C. Machine integers,** as Rocq's extraction offers.

**The evidence.** E6: `IntInf` costs 1.0 to 1.4 times machine integers, since Rune keeps small ones as immediates, and
beats Rocq's extraction to Zarith on four programs of five [counted]. B costs 13 to 26 times A on three programs of four
over `Z`, and about 140 times on a program over `nat`. C fails on the factorial of 400: OCaml's integers print 0 and
Rune's raise `Overflow`. The mapping is Rocq's own practice in extraction and Lean's in its runtime.

**Against.** The table is trusted, and a user's own copy of `nat` stays slow.

**What would reopen it.** A range analysis; it would gain at most 30% here.

Lands in M14 (Lean) and M15 (Rocq).

### D20. Dictionaries

**Question.** Both languages pass type class instances as arguments, and Lean's monads are built on them. Who removes
them?

- **A. rtt, in Box:** a function marked for specialisation, or one that takes an instance, is copied for the instance it
  is called with, up to a budget. **Recommended.**
- **B. Mid's Simplify and its new `fspec`,** as they are.
- **C. Nobody.**

**The evidence.** Union-find in a state monad: 2.7 G instructions specialised, 25.4 G through dictionaries, 15.3 G with
the cast in line, 2.0 G in Lean [counted, E6]. Mid at `-O2` did not remove them at the pin; ir-and-optimization's
`fspec`, which copies a function for the functions it is called with, was not enough either (24.8 G on its branch). Lean
itself specialises in its own compiler, guided by attributes that only the front end sees.

**Against.** It is a second specialiser beside Mid's, against the rule that generic work goes below. The reason is that
instances are known by their types in Box and are only records of functions in Mid. If `fspec` learns to see through
such records, A should go.

**What would reopen it.** `fspec` specialising a record argument.

Lands in M16.

### D21. Cofixpoints and thunks

**Question.** Rocq's `cofix` and Lean's `Thunk` are lazy, and Mid is strict.

- **A. Both become `susp`,** forced at the match or at `Thunk.get`. **Recommended.**
- **B. `cofix` is refused,** as Peregrine does.

**The evidence.** `susp` exists for rhc and is measured there. A stream of 300,000 elements runs in 565 M instructions
(E6) [counted].

**Against.** Such programs cannot be exchanged with Peregrine.

**What would reopen it.** Nothing foreseen.

Lands in M14 (`susp`, `Thunk`) and M15 (`cofix`).

### D22. Axioms, externs and effects

**Question.** What does a compiled program do at a constant that has no definition?

- **A. A table maps the ones rtt knows** (Lean's externs, Rocq's primitives, `IO`) to SML. A constant that is not in it
  compiles to a call that stops the program and names the constant. `rtt compile` lists the ones that the program can
  reach. An axiom that is a proof is erased and never reached. `IO` is an ordinary strict function on a token, as in
  Lean. **Recommended.**
- **B. A compile error** at every missing constant that the program can reach.

**The evidence.** Lean has 914 extern names; 508 are reachable from its own batch compiler, of which about 292 are thin
wrappers over Rune's Basis and about 129 need real work (E8) [counted; the split inferred]. What a program can reach is
more than what it calls: an instance brings every function of its class. So B would refuse programs that run well
[inferred].

**Against.** A stops a program in the middle where B would have stopped the compile. The list printed at compile time is
the answer, and `--strict` makes it an error, which is B.

**What would reopen it.** Users missing the list; then B is the default.

Lands in M14 (the mechanism) and M18 (Lean's runtime library).

### D23. Units and the store

**Question.** How are Lean's modules and Rocq's libraries compiled apart?

- **A. As the other front ends do it,** through `sectionedstore`. A unit's interface holds the erased types and arities,
  the masks, the bodies of what may be specialised, and which parameters a function uses up. All of it enters the
  fingerprint. A whole-program mode exists beside it. **Recommended.**
- **B. Whole programs only.**

**The evidence.** Init and Std have 32,567 definitions in the export, 15,089 of them compiled [counted], so recompiling
everything for a small program is not acceptable. The four front ends' experience with the store is in
`sectionedstore.sml`, which lists five bugs it prevents.

**Against.** A changed array fact recompiles dependants. Falling back to version updates is always right, so a fact may
be left out of the interface. None of this was prototyped, and nobody has measured what Rune needs to compile an erased
Std.

**What would reopen it.** M19's measurements.

Lands in M19.

### D24. Which back end

**Question.** Does rtt do anything about machine code?

- **A. No.** Programs run on the register VM. Native code comes through ir-and-optimization's back end as it does for
  every front end of Mid. **Recommended.**
- **B. C or OCaml through Peregrine.**

**The evidence.** That back end exists on its branch (its M13 and M14). rtt's programs are ordinary Mid.

**Against.** Typed code on tier 2 needs 0.8 to 2.1 times OCaml's instructions on five of the six programs compared, and
3.0 times on `binarytrees`; against stock Lean, which has reference counts and C, it needs 1.1 to 5.2 times (E6)
[counted].

**What would reopen it.** Nothing foreseen.

Lands in M20, which measures it.

### D25. Lean's elaborator on Rune

**Question.** The owner's last gate: Lean source without Lean. How is it entered, who decides that it goes on, and where
do its threads come from?

- **A. Last, after a cheap test, and the owner decides on its result.** Lean's toolchain stores the compiled
  intermediate code (IR) of the whole elaborator. M21 compiles that of Init and `Lean.Parser` and parses
  `Init/Prelude.lean`. It needs neither threads nor users' code. Fibers come from the concurrent-runtime roadmap.
  **Recommended.**
- **B. A, with fibers of rtt's own:** the least that promises and tasks need, one stack switch in the VM, without
  waiting for that roadmap.
- **C. Last, unconditionally.**
- **D. Dropped,** with stock Lean called for source files.

**The evidence** (E8). Besides ordinary porting the gate needs two things Rune lacks. One is D18's arrays: 2,097 pushes
and about 600 mentions of hash maps in `src/Lean`. The other is fibers: the elaborator panics at its first promise
without threads. Loading Init as heap objects takes about 400 MB, and all of Lean about 2.3 GB [estimate]. The 34 extern
names of its kernel, terms and metavariables are answered by rtt's kernel and store.

**What the test does not say.** The stored IR has lost its types, so M21 runs code that casts everywhere, where M22
compiles typed code. It tests the runtime library, the array analysis and the initialisers. A bad result is read beside
M20's ratio of typed code to code without types.

**On B.** It would free this gate from a roadmap that is not decided. But a stack switch touches the collector, the JIT
and the debugger, which is what makes that roadmap large, and it would be a mechanism with one user until then. If M21
is good and concurrent-runtime is still open, B is the question to ask again.

**Against.** What the gate buys over calling stock Lean is independence from Lean's C++, which soundness does not need,
since the kernel checks the terms again. The two projects that did this gave up Lean's own code for speed. And
`src/Lean` grew 27% in four versions.

**What would reopen it.** M21's result, in either direction.

Lands in M21, M22 and M23.

### D26. What the two later goals reserve

**Question.** The brief wants rtt as a testbed for dependent types in Rune and for a verified pipeline. What must be
true now for that to be possible later?

- **A. Four constraints, each with a check.** **Recommended.**
  1. On the terms the two have in common, Box means what MetaRocq's λ□ means. The test runs both evaluators on the same
     programs, through Peregrine's format.
  2. Every representation rtt adds has a text form, a lint and an evaluator or a reader, as `docs/ir.md` asks of
     Rune's own.
  3. The kernels are pure: a check is a function of the environment and the declaration, without options that change its
     answer. That is what a proof about them would need. A test reads their units for state outside the store and the
     tables (M5, M6).
  4. runespec's exports are among the corpora (D13), if they build at the pinned versions. rtt checks the Definition of
     Standard ML as Lean and as Rocq terms, the first formalization about Rune itself.
- **B. Nothing reserved.**
- **C. Begin now:** Box and its evaluator defined in Lean or Rocq, with SML extracted from it by rtt.

**The evidence.** MetaRocq's erasure is verified and Peregrine starts from it, so constraint 1 is the cheapest
connection to a proof there is. C is the real goal, and rtt cannot compile itself such a definition before M20.

**Against.** The brief says "testbed", and A builds no dependent types into Rune. Point 10 of *What the brief gets
wrong* says why: that work is in the elaborator, which rtt does not have.

**What would reopen it.** The verification roadmap's brief.

Lands in M12 (1, 2), M5 and M6 (3), M8 and M11 (4).

### D27. Follow-on roadmaps

**Question.** What is named now and left for later?

- **A. Five roadmaps** (*Follow-on roadmaps*): checking in parallel, Agda and Idris 2, dependent types in Rune, the
  verified pipeline, Rocq source. **Recommended.**
- **B. None named.**

**The evidence.** The brief names Agda, Idris and Twelf, dependent types in Rune and the verified pipeline as later
work. The other two came up while this was written: checking in parallel (D12) and Rocq source.

**Against.** A list of plans ages. Each entry therefore says what this roadmap leaves behind for it and nothing more.

**What would reopen it.** The owner's own order.

Lands in M24.

## The milestones

Twenty-four milestones in seven gates. Each is a few commits, and each commit leaves `make check` green. Implementing
agents run the focused tests under *Done when*; the lead runs `make check` on each merged batch and the campaign tier at
the close. Sizes are lines of SML with tests [estimate], from the prototypes where there is one.

**Order.** The owner wants both kernels at full scale side by side. So the shared parts come first (M1 to M4), and then
two tracks run at once: Lean's (M5, M7, M8) and Rocq's (M6, M9, M10, M11). Rocq's is the longer, about twice the work of
Lean's [estimate], so Lean's results come first even though both start together. The compiler needs Lean's inference
(M5) but not its scale, so M12 may start while the kernels go on. The last gate needs the whole of Lean's side of the
compiler, and fibers.

**ir-and-optimization** should merge before M4's two repairs, which touch files that it edits, and before M14, whose
figures depend on Mid's passes. Nothing else waits for it. Either repair also stands alone and could go to master
sooner.

| Gate | Milestone | Rests on | After | Size [estimate] |
|---|---|---|---|--:|
| 1 | M1. The program, the libraries, the small corpora | D1-D3 | none | 1,000 |
| | M2. Lean's export read | D4 | M1 | 900 |
| | M3. Rocq's `.vo` read | D4 | M1 | 1,800 |
| | M4. The shared store, tables and verdicts; two repairs in the VM | D5, D7, D8, D11, D17 | M1 | 1,700 |
| 2 | M5. Lean's kernel on the arena's tests, Init and Std | D5, D6, D8, D9, D26 | M2, M4 | 4,000 |
| | M6. Rocq's conversion and typing on Corelib and Stdlib | D5, D6, D8, D10, D26 | M3, M4 | 3,800 |
| | M7. Axioms and statements, for Lean | D11 | M5 | 700 |
| 3 | M8. Lean at scale | D7, D12, D13, D26 | M7 | 1,200 |
| | M9. Rocq's inductive types and modules | D9, D10 | M6 | 2,500 |
| | M10. The guard | D10 | M9 | 2,000 |
| | M11. MathComp, and Rocq at scale | D11, D13, D26 | M7, M10 | 1,500 |
| 4 | M12. Box | D15-D17, D26 | M4 | 3,200 |
| | M13. Lean erased | D14 | M5, M12 | 2,800 |
| | M14. Box to Mid, and the first program | D17, D19, D21, D22 | M13 | 2,700 |
| | M15. Rocq erased | D14, D19, D21 | M9, M14 | 1,900 |
| 5 | M16. Instances specialised | D20 | M14 | 1,200 |
| | M17. Arrays and strings | D18 | M16 | 2,700 |
| | M18. Lean's runtime library | D22 | M17 | 4,000 |
| | M19. Units and the store | D23 | M15, M17 | 2,000 |
| | M20. Programs, measured | D24 | M18, M19 | 1,500 |
| 6 | M21. The cheap test: Lean's parser from its compiled code | D25 | M18 | 1,800 |
| | M22. The elaborator, without users' code | D25 | M19, M21, fibers | 4,000 |
| | M23. Users' metaprograms | D25 | M22 | 3,000 |
| 7 | M24. The close | D27 | all, or gate 6 stopped | documents |

### Gate 1: the parts both share

**What it shows:** both systems' files are read, and the counts agree with the systems' own.

#### M1. The program, the libraries, the small corpora (after none)

* **What:** `rtt.build`, `rtt.plan` in `RUNE_ONLY_PLANS`, `src/rtt` with the two commands and `--version`, which names
  the pins; the libraries of D2 with headers and overviews; the tier `test-rtt`, its component lines and its section in
  `docs/testing.md`; `docs/rtt.md`; the rule and its test that `rtt check` names no unit of Box, the erasers or Mid
  (D1). The signature of the term store, with a plain implementation over datatypes, which M2 and M3 fill and M4's
  packed store is held to. A script that fetches the corpora by commit and checksum, as `make hosts` does for
  compilers, builds them in a sandbox, and exports Init and Std. A test whose corpus is missing is skipped with the
  command that fetches it.
* **Where its tests go:** the arena's small tests and the unit tests in the level milestone, under its limit of 4 s a
  test; Init, Corelib and the longer ones in the level campaign, where the corpora are; runs on Std, Stdlib and above
  under the tag `measure`.
* **What does not land:** the large exports (M8); any corpus in the repository beyond the arena's small tests, whose
  licence allows it.
* **Rests on:** D1, D2, D3.
* **Done when:** `make rtt` and `make test-rtt` pass; `make check-docs` passes; the script, run twice on an empty
  directory, gives Init's and Std's exports with the same checksums.

**Done 2026-12-26 (87feb58066; the corpora 7129ae0ac0).** `rtt` builds and answers *declined* for every file; `make
test-rtt` passes. One signature holds the terms of both theories, and it was not forced: the store has syntax only,
and names, levels and sorts are numbers whose tables the theory keeps. Asking a term's kind and children allocates
nothing and costs 29.2 instructions a node in the plain store [counted]. D1's rule is a test that asks the compiler
what the build of `rtt check` loads and holds it to a list of libraries. The library of version arrays is left to M17,
since a library must export something. Not done: `make install` and `make dist` do not know rtt yet.

`make corpora` fetches, builds and checks four sets, 6.7 GB in all: Lean's tools, the exports of Init, Std and
Init.Prelude, the arena with 466 tests, and Rocq 9.3.1 with Stdlib. Init and Std exported twice into empty directories are the same
bytes, and equal those of E1. The arena's 400 tests of at most 100 KB are in `tests/rtt/arena`. The sets for M8 and M11,
Mathlib and MathComp among them, have their sources pinned and are not built.

#### M2. Lean's export read (after M1)

* **What:** the reader of formats 3.1.0 and 3.2.0: names, levels, expressions, declarations, with every index checked,
  UTF-8 checked, and an error that names the line. `rtt check --read-only` prints the census of E1.
* **Starts from:** `proto/lean/reader.sml` (213 lines) and `census.sml`.
* **Rests on:** D4.
* **Done when:** the census of Init and Std equals E1's; the arena's tests of malformed input are refused; Init is read
  in no more than E1's instructions and a tenth more.

**Done 2026-12-26 (4bf8318f3f), but for the last line.**

- **The census equals E1's** but for two figures, *needed later* and *most in use*, where E1's program was wrong: it
  left out variables. A second count, written apart, gives the new figures, and E1's follow from it.
- **Of the arena's 466 files 15 are refused,** all of them meant to be, with the line. Damaged files, 105,000 in all,
  end in a verdict each.
- **Init needs 23.5 G instructions under the JIT, for a bound of 21.0 G,** with M4's packed store, and 16.4 G in
  native code. E1's reader looked at about 9 of the 34 fixed characters of an application's line, and this one checks
  them all [inferred to be most of the difference]. The check stays: the reader is part of what a verdict rests on.
- **The trusted base grows** by `lib/json` and `lib/unicode`.
- A file that was cut between two lines reads as a shorter file, and nothing in the format shows it.

#### M3. Rocq's `.vo` read (after M1)

* **What:** the marshalled format; the shape of each segment from a table made after `checker/values.ml`; every block's
  tag and size checked against it; the magic number and the segments' digests; libraries found by their names;
  declarations given to the store.
* **Starts from:** `proto/rocq/marshal.sml` (660 lines), `names.sml`, `tree.sml`, and `ocaml/vodump.ml`, the 46 lines of
  OCaml that print the same tree.
* **Rests on:** D4.
* **Done when:** the counts of nodes agree with OCaml's reader on all 693 files of Corelib and Stdlib; a file of another
  release is refused by its magic number; files damaged byte by byte are refused or read, and never end the program.

**Done 2026-12-26 (9cb34a709d).**

- **It agrees with OCaml's own reader** on all 692 `.vo` files of Rocq 9.3.1's Corelib and Ltac2 and of Stdlib 9.2.0, the release that goes with it: 137,678 lines of declarations,
  with a hash of each part, over 25,358,875 nodes. Damaged files, every byte of a small one changed among them, are
  refused or read; none hangs or ends in an exception.
- **It costs 22.8 G instructions, where the prototype took 11.2 G** and a tenth more was hoped for. The prototype computed no
  digest and held no value to its type. Digests take 21% and unmarshalling with its checks 26%. Without digests it would be 17 to 18 G [inferred], still more
  than that. Both checks stay, since a verdict rests on them.
- **What came of it for others:** `lib/ocamlmarshal`, a library that reads what OCaml's `Marshal` writes, and MD5 at 118
  instructions a byte where it took 268.
- The set has 692 files, not 693 as this roadmap says elsewhere.

#### M4. The shared store, tables and verdicts; two repairs in the VM (after M1)

* **What:**
  - `lib/language/cic`: terms as a word a node behind M1's signature; hash-consing; memory tables with a bound, a
    counter of what they hold and a switch that empties them after each declaration (for M5's and M6's tests); the four
    verdicts, their exit codes and the report's frame (D11). The VM itself ends with status 2 when the heap is full
    (`docs/runtime.md:805-812`), which is the arena's *declined*, so rtt sets soft limits and answers *out of
    resources* itself;
  - the cast out of `any` done in line, in the loop and in the JIT (`patches/any-cast.patch`, 8 lines), and in the
    native back end if it has merged by then;
  - big integers handed to GMP and taken back a word at a time, not a byte (`runtime/intinf.c:440`, `:457`). Outside
    the VM that takes 154 times fewer instructions for 75,000 bytes and 2.9 times fewer for 16 (E2) [counted]. Every
    program with large integers gains.
* **Rests on:** D5, D7, D8, D11, D17.
* **Done when:** the store's property tests pass, with every accessor held to M1's plain store on the same term; the
  profile `vm` passes for the cast, with the sanitizers and the 32-bit and big-endian builds; all-`any` red-black trees
  need at most 2.3 times the typed program's instructions; the arena's `gf3-matrix-product`, run on the prototype, needs
  under a tenth of its 558 G; the `IntInf` suites pass on the big-endian build; SML's budgets do not rise.

**The store's part done 2026-12-26 (6d6750d644); the VM's two repairs are still at work.**

- **The store holds a term of Init in 11.0 bytes,** names and tables included, 76.7 MB in all; a name takes 32 bytes where
  it took 127. Making a new shared term takes 818 instructions where it took 3,395, finding one 237 for 1,073.
- **Reading Init takes 25.56 G instructions under the JIT, 16.44 G native,** where it took 35.80 G. So M2's bound of 21.0 G is met
  in native code alone.
- **A table's lookup did not come down as D7 hoped:** 78 instructions for a hit and 133 for a miss, from about 90, where 15 were
  thought possible. The prototype kernel as a whole gained nothing by it (23.05 G instructions for 22.90 G, 1.4% fewer
  cycles). A walk over packed terms takes a fifth more instructions than over plain ones and half the cycles.
- **Under `--memory` a process takes up to about twice the limit,** since the VM lets garbage stand beside what is alive.
  `docs/rtt.md` says so. M8 has to reckon with it.
- A variable's index and the number of a field end at 2^29 - 1; past that the answer is *out of resources*.

### Gate 2: two kernels, small

**What it shows:** `rtt check` answers for Lean's standard library, with axioms. This is the first thing of use.

#### M5. Lean's kernel on the arena's tests, Init and Std (after M2, M4)

* **What:** levels; values and environments; inference; conversion with 4.38's rules (opaque theorems, no elimination of
  recursive propositions into data, complete level comparison, eta for structures and unit); literals and native
  operations behind checked definitions; quotients; inductive types derived and compared, mutual and nested ones
  included. Memory keys carry everything their answer depends on, and each key's comment says so. A native operation is
  trusted only after its definition was compared, term by term, with the expected one. Indices in the export must be
  consecutive, and a field that rtt does not know is an error.
* **What does not land:** Mathlib (M8).
* **Starts from:** `proto/lean` (2,238 lines), which is a slice and not reviewed code; its list of what it does not
  check (E2); its table of where the instructions go, which names the cheapest gains.
* **Rests on:** D5, D6, D8, D9, D26 (3).
* **Done when:**
  - all 466 of the arena's small tests have the right verdict, its heavy ones (the class `perf`) included;
  - Init and Std are accepted in no more than E2's instructions and a tenth more;
  - the two holes the prototype had are tests (E2), the first of them with the tables emptied after each declaration
    too;
  - a fuzzer that damages one node of a genuine declaration finds no file, in 10,000 runs, that rtt accepts and the
    official kernel rejects, but for differences explained in a table;
  - Init is accepted with the memory tables emptied after each declaration;
  - a test reads the kernel's units and finds no mutable state outside the store and the tables, and no option that
    reaches a verdict but the native operations' switch (D26, 3).

#### M6. Rocq's conversion and typing on Corelib and Stdlib (after M3, M4)

* **What:** the universe graph with its constraints; `Prop <= Type`; template and sort polymorphism; `match`, `fix`,
  `cofix`; primitive records with eta; `SProp`; the proofs in the opaque segment with their sections and functor
  substitutions applied; primitive integers, floats, strings and arrays, their types pinned; bytecode casts checked by
  ordinary conversion. Until M9 and M10 are done the verdict on a Rocq file is *declined*, with the list of what was not
  checked and the line "no error found in the rest".
* **The bad files.** rtt reads `.vo`, and Rocq writes none for what it refuses. So this milestone also brings their
  maker. A file compiled under `Unset Guard Checking`, `Unset Positivity Checking` or `Unset Universe Checking` does
  hold the bad definition (E4), and rtt checks it whatever flag the file carries. For the rest, about 300 lines of OCaml
  [estimate] change a chosen field of a good file: a sort, a relevance mark, a module's type.
* **What does not land:** inductive types' own conditions, modules' subtyping and relevance marks (M9); the guard (M10).
* **Starts from:** `proto/rocq` (2,325 lines without tools), a slice and not reviewed code; its `fuzz.py`.
* **Rests on:** D5, D6, D8, D10, D26 (3).
* **Done when:** Corelib and Stdlib pass with nothing failed, skipped or given up, in no more than E4's instructions and
  a tenth more; MathComp's `boot` and `algebra` pass as whole libraries, since single modules hid a fault that a library
  showed (E4); no damaged file is refused by rtt alone; a universe inconsistency compiled with the check off is refused;
  M5's test for mutable state passes on this kernel too.

#### M7. Axioms and statements, for Lean (after M5)

* **What:** the axioms each chosen theorem uses; the native operations used; `--compare`, which walks a statement and
  every definition it rests on beside a trusted export.
* **What does not land:** the same for Rocq (M11).
* **Rests on:** D11.
* **Done when:** a theorem proved from a hidden axiom shows it; a proof whose statement differs from the challenge in
  one definition three levels down is refused, with the definition named; the prelude's forged definitions are declined
  as the arena asks.

### Gate 3: two kernels, at scale

**What it shows:** the brief's last bullet: Mathlib, Tau Ceti and the proof of the Riemann hypothesis, and beside them
Rocq's libraries. The roadmap could stop here and be a finished checker.

#### M8. Lean at scale (after M7)

* **What:** the exports first. Mathlib's needs Lean to hold 6.19 GB of files beside its own tables, and the attempt
  made here was stopped (E2). If 31 GB is too little: a larger machine, then an export in parts, then a reader of
  `.olean` (D4). The bounds of the memory tables; reading and checking interleaved, so that the terms of a proof live
  only as long as it does; the profile of the slowest declarations. Then the runs: Mathlib, Cslib, Cedar, the
  Navier-Stokes and Euler proofs, Tau Ceti, the proof of the Riemann hypothesis with its challenge file, and
  runespec's Lean export.
* **What does not land:** a second thread or process, unless D12 is reopened by these runs.
* **Rests on:** D7, D12, D13, D26 (4).
* **Done when:** every export has its size and checksum in `docs/rtt.md`, with the command and the machine that made it;
  D13's budgets hold for each, with the counts and the peak beside them; the report on the Riemann hypothesis names
  three axioms and five statements equal to the challenge's; runespec's export is accepted, or the reason it does not
  build at the pin is written down.

#### M9. Rocq's inductive types and modules (after M6)

* **What:** positivity, nested and mutual types, the sorts they may eliminate into, cumulative variances; the trees of
  recursive arguments; every field of the file's record recomputed and compared; relevance marks recomputed; module
  types, subtyping, functor application, aliases and sealed implementations.
* **Rests on:** D9, D10.
* **Done when:** the 106 damaged files of E4 that only the slice accepts and that are not the guard's are refused; the
  number of constants checked in Corelib and Stdlib equals `rocqchk`'s 104,223, where the slice's was 53 lower; the
  positive files of Rocq's own test-suite on inductive types and modules are accepted, and each negative one that M6's
  maker can put into a `.vo` is refused, with a list of those it cannot.

#### M10. The guard (after M9)

* **What:** Rocq's check that a fixpoint ends, and its counterpart for `cofix`: subterm specifications over M9's trees
  of recursive arguments, reduction of the recursive argument's type, unfolding where a size hides behind a constant,
  nested fixpoints. It is written after `kernel/inductive.ml`, with the four classes of E4's census as its plan, and
  each rule's comment names what it follows.
* **Rests on:** D10.
* **Done when:** all fixpoints of E4's two censuses pass, 2,627 and 861; Rocq's own test-suite files on the guard give
  the same answer, the failing ones compiled with the guard switched off; so do the 18 bugs of the guard in Rocq's own
  list, each refused; so are the 23 damaged files of E4 that change a fixpoint's recursive argument. From here on the
  verdict on a Rocq file may be *accepted*.

#### M11. MathComp, and Rocq at scale (after M7, M10)

* **What:** the runs over Corelib, Stdlib and all of MathComp, of which E4 built 77 files and left `solvable`, `field`,
  `group-representation` and `character`; an incremental algorithm for the universe graph, where the slice searches
  plainly; memory, where the slice needs 1.4 to 1.6 times `rocqchk`'s; the profile of the slowest constants; axioms and
  `--compare` for Rocq; runespec's Rocq export.
* **Rests on:** D11, D13, D26 (4).
* **Done when:** D13's budgets hold, with nothing given up; the numbers are in `docs/rtt.md` beside `rocqchk`'s; M7's
  tests of axioms and statements pass in Rocq's form; runespec's export is accepted, or the reason is written down.

### Gate 4: the first programs

**What it shows:** a Lean program and a Rocq program compiled from their files and run.

#### M12. Box (after M4)

* **What:** the language, its lint, its text form, and Peregrine's `.ast` read and written in both kinds. Its evaluator
  runs Lean's and Rocq's programs before the runtime exists: arrays as copied vectors, strings, and `IO` for printing
  and arguments. Its values keep their constructors, so a cast to a type that the value does not have stops with the
  place. No other tool checks the eraser's casts.
* **Rests on:** D15, D16, D17, D26 (1, 2).
* **Done when:** the text form round-trips every program of the tests; the lint has a case that it accepts and one that
  it refuses for every rule, an unmarked cast and a cast at depth among them (D17); Peregrine's own test programs are
  read and evaluated to the results its evaluator gives.

**Done 2026-12-26 (efa6660411).** Box has 24 rules in its lint, each with a case accepted and one refused, and an
evaluator that made 3 million calls in 3.5 s. Random programs that are right by the way they are made are accepted,
give a value, and give the same one from their text and from Peregrine's files: 95,000 of them.

- **Peregrine's evaluator was not built;** its dependencies alone are allowed 300 minutes in its own runs. 14 of
  Agda's programs give the values that Peregrine records, which are those of its compiled programs and not, as this
  roadmap had it, of its evaluator. Nine of Lean's give the recorded output of the evaluator, in a run by hand: that
  repository has no licence.
- **What the lint cannot see:** a type that a file declares wrongly, a cast of a function to a wrong type, which stops
  where its result is used, and a mask that is shorter than its type.
- **Written to Peregrine,** a program loses its views, its rank-n and lazy types, and the difference between
  `Unreachable` and `Box`.

#### M13. Lean erased (after M5, M12)

* **What:** an exporter in Lean for what the compiler sees, with the recursive forms and the replacements. It also
  prints the LCNF and the IR that Lean stores, so that rtt never reads `.olean` files for them. The eraser; matchers,
  `noConfusion`, `Decidable`, quotients and structures; masks; the count of casts in the output of `rtt compile
  --stats`.
* **Starts from:** `proto/c/leanwork/Stat.lean`, which walks the same declarations.
* **Rests on:** D14.
* **Done when:** all of Init and Std erases and lints; at least 98% of their signatures are free of `any`, where Lean's
  own eraser gives 98.4% (E5); 20 programs give stock Lean's output on Box's evaluator, and the same when read from the
  stored LCNF.

#### M14. Box to Mid, and the first program (after M13)

* **What:** the table of *Architecture*; numbers by the checked table; `susp`; externs and axioms by table or by a stop
  that names them, with the few externs that a program needs to print and to read its arguments; arity from the types;
  traces with Lean's names; `rtt compile` from an export to a program that runs.
* **Rests on:** D17, D19, D21, D22.
* **Done when:** `rtt compile` takes a Lean file's export to a program whose output is stock Lean's; the programs of E6
  that need no arrays run at `-O0` and `-O2`, interpreted and at both tiers, with the output of Box's evaluator; each is
  within a tenth of the hand-written typed program's instructions; each entry of the number table agrees with M5's
  evaluation on its samples; the factorial of 400 is right.

#### M15. Rocq erased (after M9, M14)

* **What:** the eraser over Rocq's terms, with elimination of empty and singleton propositions, template and module
  instances, primitive projections and `cofix`; the number table's entries for `nat`, `positive`, `N`, `Z` and the
  63-bit integers.
* **Rests on:** D14, D19, D21.
* **Done when:** all of Stdlib erases and lints; `rtt compile` takes a `.vo` to a program that runs; the programs of E5
  and E6 give the output of Rocq's extraction; through Peregrine's format, its evaluator and Box's agree on every
  program without `cofix`.

### Gate 5: real programs

**What it shows:** programs with arrays, monads and files, compiled a module at a time, and what they cost.

#### M16. Instances specialised (after M14)

* **What:** copies of functions for the instances they are called with, by attribute and by a rule for instances, under
  a budget; shared across units by the instance's name.
* **Rests on:** D20.
* **Done when:** a counter and a parser in a state monad are within 1.3 times their hand-specialised forms; the budget's
  effect on code size is reported for Std.

#### M17. Arrays and strings (after M16)

* **What:** first the comparison D18 leaves open, its option E on E7's programs. Then version arrays with the cut-off
  and the flag, as a library of their own with its tests (D2); byte and float arrays; strings on shared buffers; the
  analysis over Box, after specialisation; copies of functions for callers that hand an array over; a mode that takes no
  site as proven.
* **Starts from:** `proto/c/arr2/hflag.sml`, `proto/c/uniq/uniq.py` and `proto/lead/state`.
* **Rests on:** D18.
* **Done when:** E7's eight programs, `mix`, `state` and union-find in a state monad give the same output with and
  without the proofs; each is within a tenth of D18's instructions; none of them grows faster than linearly in what Lean
  does linearly; the share of sites proven in Init and Std is reported with the code size the copies add. The aim is
  70%, from 48.3% before any copies (E7). It is an aim, since nothing has yet shown what the copies give.

#### M18. Lean's runtime library (after M17)

* **What:** Lean's externs in SML by E8's inventory, made again at the pinned version: numbers, strings, arrays,
  references, files, processes and time; tasks run at their creation; what is refused stops by name. SML code that
  handles a value of unknown type is polymorphic in it, and never makes an `any` of its own (E6).
* **Rests on:** D22.
* **Done when:** each extern name of the pinned Lean (914 at 4.34.1) is implemented, refused by name or marked as Lean's
  own in one table that a test reads; every implemented pure one agrees with stock Lean on generated arguments.

#### M19. Units and the store (after M15, M17)

* **What:** a unit per Lean module and per Rocq library; the interface with its facts; the whole-program mode; the first
  measurement of what it costs to compile Std and Stdlib, which nobody has made.
* **Rests on:** D23.
* **Done when:** a build of Std's modules and one of Stdlib's, with nothing changed, compile nothing; a changed body
  with an unchanged interface recompiles one unit; the unit mode's programs give the whole-program mode's output; the
  time and memory of both builds are in `docs/rtt.md`.

#### M20. Programs, measured (after M18, M19)

* **What:** a set of about 20 programs from each system, among them Lean's own benchmarks and programs extracted from
  Rocq libraries, measured against stock Lean and against extraction with `ocamlopt`, on the register VM and on the
  native back end if it has merged.
* **Rests on:** D24.
* **Done when:** every program runs with the right output; the table is in `docs/rtt.md`; the instructions stay under
  budgets in the performance tests. The aim is a geometric mean of at most 3 times stock Lean's instructions, and it is
  reported, not required.

### Gate 6: Lean's elaborator

**What it shows:** a Lean source file read without Lean. The owner decides after M21 whether it goes on (D25).

#### M21. The cheap test (after M18)

* **What:** the IR that Lean's toolchain stores for Init and `Lean.Parser`, printed by M13's exporter, read into Box
  with `any` for its `object` types, and compiled; the initialisers that fill the parser's tables; the parser run on
  `Init/Prelude.lean`.
* **What it tests:** the runtime library, the arrays' analysis and the initialisers on real Lean code, without erasing
  any of it: the parser's 7,920 lines [counted at 4.34.1] and what they use of Init. **What it does not test:** typed
  code, since the IR has no types. Its programs cast everywhere, so M20's ratio of typed to all-`any` code is read
  beside its result.
* **Rests on:** D25.
* **Done when:** the syntax tree equals stock Lean's, or the reason it cannot is written down; the instructions stand
  beside stock's in the owner's report. **Then the owner decides** whether M22 starts, waits for fibers or is dropped
  (D25). The proposal is to go on if it needs at most 20 times stock's instructions, a line drawn by judgement and not
  by measurement.

#### M22. The elaborator, without users' code (after M19, M21, fibers)

* **What:** `src/Lean`, 37,496 definitions without eliminators, erased by M13 and compiled by rtt from its own terms;
  tasks and promises on fibers; `.olean` files read into the heap, or mapped; the kernel's 34 entry points answered by
  M5's kernel; the initialisers of all the builtin tables.
* **Rests on:** D25.
* **Done when:** `theorem t (a b : Nat) : a + b = b + a := by omega`, importing Init, elaborates to stock Lean's term in
  1.5 GB and at most 20 times stock's instructions, which are 0.47 G.

#### M23. Users' metaprograms (after M22)

* **What:** the evaluator for code made while elaborating: an interpreter of the intermediate code first, then units
  through `Runtime.link` for what runs often.
* **Rests on:** D25.
* **Done when:** a file with a macro, an `#eval` and a user's tactic gives stock Lean's output; ten modules of Std build
  from source, and `rtt check` accepts what they export.

### Gate 7: the close

#### M24. The close (after all, or after gate 6 has stopped)

* **What:** the measurements made again on the merged tree; `docs/rtt.md` complete; *At the close* in this file with
  what landed, what did not and why; the follow-on roadmaps' first measurements.
* **Rests on:** D27.
* **Done when:** the campaign tier passes, and every decision's *What would reopen it* has been read against the
  results.

## Testing and oracles

A checker that says yes too often looks exactly like one that works. So most of the tests are ways to be told no.

**For the kernels**

- **Known answers.** The 466 tests of the arena's archive, of which 218 must be refused, among them 47 cases from real
  bugs. For Rocq there is no such collection. M6 brings a maker of bad `.vo` files, since Rocq writes none for what it
  refuses; M9 and M10 build the collection from the test-suite's failing files and the list of critical bugs.
- **Damage.** Two fuzzers change one node of a genuine declaration and compare rtt's answer with the official checker's.
  What rtt alone accepts is a hole until it is explained. Both exist as prototypes. Rocq's accepted 129 damaged files,
  all in what the slice leaves out. Lean's found three wrong flags that the slice accepted, and missed the two holes, so
  damage alone is not enough.
- **The kernel against itself.** Each run of a small corpus is repeated with the memory tables emptied after every
  declaration, and with their bound at a tenth. A different verdict is a bug in a key.
- **The kernel against derivation.** Nothing is read that can be derived: recursors, flags, relevance marks, universes
  of inductive types.
- **A tree of checks of its own.** Every hole found in the prototypes is a test before the kernel is written (E2, E4).
- **At scale,** the number of declarations accepted, skipped and given up is compared with the official checker's count,
  since the easiest way to be fast is to leave something out. The Rocq slice was 16% cheaper than `rocqchk` until the
  signatures of functors' parameters were checked too, and then 4% (E4).

**For the compiler**

- Box's evaluator defines the answer. Every program runs on it, on the interpreter and at both tiers.
- Stock Lean, and Rocq's extraction with OCaml, give the expected output.
- Two routes for Lean, our eraser and stored LCNF, must agree (D14). Two evaluators for the common part of λ□,
  Peregrine's and ours, must agree (D26).
- The array analysis is held to a run with no site proven (M17). The cast in line is held to the C call it replaces, on
  the same programs, and to the JIT's stress modes.
- **The eraser's casts** are tested by Box's evaluator alone, whose values know their constructors (M12). The VM cannot
  do it: `--check-casts` finds a suspension taken for a value and nothing else.
- The number table is held to the kernel's own evaluation of the definitions it replaces.

**For speed,** budgets in instructions as the rest of the tree has them, on Init, Corelib and the programs of M20. Runs
at full scale are measurements and not tests; they run at the milestones that name them, under the tag `measure`, on a
machine that has the corpora.

## Corpora

Pinned on 2026-12-22. M1's script fetches them by commit and records their checksums.

| What | Commit or version | Licence |
|---|---|---|
| Lean Kernel Arena | `54aba96293` | Apache 2.0 |
| Mathlib, as the arena pins it | `59eeb892af` (v4.38.0-rc1) | Apache 2.0 |
| Cslib, Cedar, the Navier-Stokes and Euler proofs | as the arena's commit pins them | theirs, to be read in M8 |
| The proof of the Riemann hypothesis | `cd18123470` (Lean v4.38.0-rc2; its own Mathlib `3b556f815b`, Tau Ceti `234714a1`) | Apache 2.0 |
| Tau Ceti alone, as downloaded | `98f1a4b6f1` | Apache 2.0 |
| `lean4export` | `cd26dd8cde` | Apache 2.0 |
| Peregrine | `2aff8695b9` | MIT |
| Rocq4All | `e63fe9e33c` | MIT |
| Rocq with Corelib; Stdlib | 9.3.1; 9.2.0 (the experiments: Rocq 9.3.0) | LGPL 2.1 |
| MathComp | 2.6.0 | CeCILL-B |

The proof of the Riemann hypothesis pins its own Mathlib and its own Tau Ceti, and M8 runs it with those. **Disk:** the
corpora, their compiled files and the exports take about 55 GB for Lean and 5 GB for Rocq [estimate: 27 GB of sources
and compiled files and 12 GB of the arena's exports by count, the Riemann proof's export by guess]. They live outside
the repository, where M1's script puts them.

**What the prototypes took from others.** The Lean slice follows the design of sokonanoda (Apache 2.0,
`github.com/intgrah/sokonanoda`), a descendant of nanoda, whose checker was read in full and written anew in SML. M5's
kernel must say so in its header and keep the licence's notice. The Rocq slice was written after reading Rocq's kernel
(LGPL 2.1), whose algorithms it follows; M6, M9 and M10 describe what they follow and copy no text.

## Relation to the other plans

- **ir-and-optimization** (branch `ir-and-optimization`, read at `9250b57fed`, under way). M4's two repairs and M14 wait
  for it; nothing else does. What touches rtt:
  - its native back end (M13, M14 there, done) runs rtt's programs without work here (D24), but needs the cast in line
    (M4);
  - its `PackWord` primitives (M10 there) are what D7 C would need;
  - its `fspec` (D13 there) overlaps D20 and did not remove Lean's dictionaries when measured;
  - its representation work (D16 there) decides whether a type of one constructor with one field is free;
  - its summaries across units (D8 there) are where rtt's array facts would go if a second front end wanted them.
- **mid-proposals.** Its D12 made `any`, `unreachable` and the casts for this roadmap. D17 asks for one repair, the cast
  out of `any` in line, and for one change to the contract, casts between types that differ only where one has `any`.
- **concurrent-runtime** (branch, not decided). M22 needs its fibers and nothing else does. If workers come, D18's
  arrays need an owner, and a follow-on roadmap shares out the checking.
- **runespec** (branch, finished, not merged). Its Lean and Rocq exports are corpora of M8 and M11 (D26), if they build
  at the pinned versions.
- **formal-verification** (`docs/plans/formal-verification.md`, a brief of five lines). D26 is what this roadmap keeps
  ready for it.
- **The four front ends.** The driver parts of `lib/compiler/mid_lang.build` are shared. M4's cast helps rhc's
  existential types and SML's functors compiled in units, if a little.
- **gmp** (`docs/plans/gmp.md`). E2 found that moving a number in and out of GMP costs 96% of an `andb` of 600,000 bits.
  M4 mends it for every program.

## Risks

- **A wrong yes.** The Lean slice had two holes that no published test finds (E2), and the Rocq slice leaves out half
  the checks. The tests above lower the risk, and only
  a proof removes it (D26). leap-kernel shows that such a proof is possible for a kernel of this design. The report
  never says more than "accepted by this program".
- **Rocq's second half.** Inductive types, modules and the guard are where the slice gives no evidence and where 30 of
  Rocq's 85 fixed critical bugs were, by modules and the guard alone. The guard's rules are known from its code. M9 and
  M10 may take twice their estimates, and until both are done the verdict on a Rocq file is *declined* (M6).
- **The biggest proof does not fit.** The proof of the Riemann hypothesis was sized by its files and never exported or
  run. By its size it should keep about 5 GB of live data [estimate]. If it needs more than 24 GB, D7's bounds go down
  and the time goes up; the slice's own figures say by how much (E2).
- **A wrong no, or no answer.** On large proofs a kernel fails more often by refusing or by never ending than by
  accepting too much: two good checkers stopped on 18 of 56 real proof files [read]. The slice met it twice, on a test
  with large numbers and on one Rocq constant. M8 has the profile of the slowest declarations for this, and D6 names the
  second path that may be needed.
- **The exports cannot be made here.** Mathlib's was stopped after 43 minutes on this machine, and the Riemann proof's
  closure is twice as large. M8 starts with this, with three ways out.
- **Rune compiling an erased library.** Nobody has measured what `rune`'s middle and back need for 15,000 definitions of
  Std or 37,000 of the package `Lean`. M19 and M22 rest on it.
- **Tuning against a moving target.** Mid's passes and the VM change while ir-and-optimization is under way. M16, M17
  and M20 are measured on the master that holds it, or their figures are taken twice.
- **Upstream moves.** Lean changed its kernel's rules in 4.38, and the issue that plans those changes is still open. The
  pins hold for this roadmap; each bump costs a rerun of everything (D3).
- **The array analysis is wrong somewhere.** Then a program gives a wrong answer without a message. The mode without
  proofs, run on every test, is the guard, and it stays available to users.
- **Lean's special cases.** Its step from terms to code knows matchers, quotients and more by name. M13 may chase them
  for longer than planned. Stored LCNF is the way out, at the price D14 names.
- **Two tracks at once.** Lean's and Rocq's kernels at full scale side by side ask for attention in two places from the
  second gate on, and a fault in the shared parts stops both. M4 is finished and tested before either begins.
- **The last gate waits for another roadmap.** Fibers are undecided. The owner decides after M21 (D25); gates 1 to 5
  stand without it.
- **Measurements under load.** The machine carried another campaign, at a load of 16 to 42. The instruction counts stand
  [counted]; the times are indications [timed].

## Follow-on roadmaps

1. **Checking in parallel.** By processes first (D12 B), then with the concurrent runtime's workers. First measurement:
   how the work of Mathlib's declarations is spread, from M8's log.
2. **Agda and Idris 2.** Agda already reaches Box through Peregrine's files (D16); a reader for Idris 2's `CompileExpr`
   would lose the types, so its elaborated core is the better source. Twelf is left out for the reason in *What the
   brief gets wrong*.
3. **Dependent types in Rune.** It starts from rtt's kernels as a specification of what must be decided, Box's types as
   what erasure keeps, and E5's figures. Its hard parts, elaboration and the phase distinction, are its own.
4. **The verified pipeline.** Box and its evaluator defined in Lean or Rocq, related to MetaRocq's λ□; erasure to Box;
   Box to Mid. It is the first program rtt would compile for its own sake.
5. **Rocq source.** Out of reach here. Rocq without its kernel, checker, base libraries, IDE and tools is 244,000 lines
   of OCaml, 86,818 of them plugins that are loaded while it runs [counted]. An OCaml front end for Rune would be its
   first milestone.

## For the owner

- **Decisions.** Taken on 2026-12-26, all as recommended. The ones that were most worth your time: D5 (two conversion loops), D10 (the guard
  in full, or its hard cases named), D13 (which proof of the Riemann hypothesis, and the budgets), D14 (our own eraser),
  D17 (a change to Mid's contract), D18 (arrays) and D25 (the last gate).
- **Your answer on the kernels is planned as you gave it.** Both run at full scale, side by side. I told you that would
  be about twice the work of one. By the milestones' sizes it is 2.7 times Lean's alone [estimate], since Rocq's side is
  the larger. If you want Mathlib's result sooner, M6 and what follows it can wait until M8 is done, without changing
  anything else.
- **Mid's contract.** D17 asks to allow a cast between two types that differ only where one has `any`.
- **A question of licence.** The guard and other parts of Rocq's kernel would be written after LGPL code, into a CC0
  repository. D10 says how that could be kept clean. It is your call, and perhaps not one for an engineer alone.
- **Two repairs that need no roadmap.** The cast out of `any` in line (8 lines) and big integers to and from GMP by the
  word. Each helps programs that Rune compiles today, and each could go to master on its own.
- **Fibers.** The last gate needs them. After M21 you will be asked whether to wait for concurrent-runtime, to have rtt
  bring the least it needs, or to stop there (D25).
- **A larger machine** may be needed once, to export Mathlib and the Riemann proof (M8).
- **The brief in your main tree.** `docs/plans/language/rtt.md` is there as an untracked file, moved from
  `.worktrees/concurrent-runtime` with its checksum verified. Merging this branch needs it out of the way.

## Sources

**Papers and theses**

- M. Sozeau et al., "Coq Coq Correct!", POPL 2020; M. Sozeau, Y. Forster, M. Lennon-Bertrand, J. Nielsen, N. Tabareau
  and T. Winterhalter, "Correct and Complete Type Checking and Certified Erasure for Coq, in Coq", J. ACM 72(1), 2025,
  doi 10.1145/3706056.
- M. Sozeau, "Touring the MetaCoq Project", EPTCS 337, 2021, arXiv 2107.07670: the checker and its limits.
- D. Annenkov, M. Milo, J. B. Nielsen and B. Spitters, "Extracting functional programs from Coq, in Coq", 2021,
  arXiv 2108.02995: typed erasure and dearging.
- M. Carneiro, "The Type Theory of Lean" (thesis); "Lean4Lean: Verifying a Typechecker for Lean, in Lean", 2024,
  arXiv 2403.14064.
- N. Courant and X. Leroy, "A Lazy, Concurrent Convertibility Checker", POPL 2026, arXiv 2510.18418.
- F. Blanqui and R. Vaishnav, "Encoding Lean's Type Theory in Dedukti", ICTAC 2026, arXiv 2609.24604.
- H. Baker's version arrays, as Rocq's kernel has them (`kernel/parray.ml`).

**Programs and documents**

- The Lean Kernel Arena, `https://arena.lean-lang.org` and `https://github.com/leanprover/lean-kernel-arena`; its
  `results.json` as fetched on 2026-12-22.
- Lean's kernel changes, `https://github.com/leanprover/lean4/issues/14977`; "Validating proofs",
  `https://lean-lang.org/doc/reference/latest/ValidatingProofs/`.
- Peregrine, `https://peregrine-project.github.io/`; Rocq4All, `https://metarocq.github.io/Rocq4All/`; CertiRocq,
  `https://github.com/CertiRocq/certirocq`.
- The proof of the Riemann hypothesis, `https://github.com/leanprover-community/riemann-hypothesis`; Tau Ceti,
  `https://github.com/TauCetiProject/TauCeti`.
- Sources read on this machine: Lean 4.34.1 and Rocq 9.3.0 under `/home/ruud/spec-ref`.

**Drafts.** The briefs, reports, prototypes, patches and raw results are in `~/.cache/claude-rune-drafts/rtt` on the
machine this was written on. `results/E1` to `results/E8` hold what the experiments' figures come from.
