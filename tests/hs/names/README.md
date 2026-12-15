# The names of rhc's programs

The tests of names, modules and fixity of the haskell98 roadmap's M12 (D29, D30, D35, D36), beside the clause
programs of `tests/hs/accept` and `tests/hs/errors`, which rhc now checks as far as names and fixity. Their jobs are
`hs/names/...` (`tests/runner/hsnames.sml`). Each is of Haskell 98, the language `bin/rune-test` gives rhc (`RHC_LANGUAGE=haskell98`, the haskell2010 roadmap's D3;
[docs/testing.md](../../../docs/testing.md), *rhc's tests*), where it names no other.

## Fixtures

Each directory here is a program whose `All.hs` imports the rest. Its expected files are what
`bin/rhc --dump-names` prints of it under a mode: `least.names` (the least fixpoint, rhc's one reading of chapter 5:
`tests/hs/readings.md`'s R161) and `dotted.names` (`--dotted-names`). Each file holds `pairs N`, the count of the dump's
`EXPORT` lines (a module and an entity it exports), and the lines that name a module of the program, or every line,
where its first line is `# whole`. The dump's lines are those `src/rhc/names.sml` describes: `EXPORT`, `FIX`,
`INSTANCE`, `ERROR`; an entity is its space, `v` or `t`, the identity of its module, and its name, a module of the
library being `haskell98:` and its name.

| Fixture | What it holds |
|---|---|
| `report` | The Report's 20 modules and rhc's two of primitives, whole: E16's 663 export pairs, 35 fixities and 164 instances (`results/E16/resolve.txt`), with the 20 pairs of the primitives, 683, and the 10 uses of 8 names that do not resolve as printed (`interact`'s in PreludeIO, Ratio's `numericEnum*`), until M17's overlay |
| `imp`, `gfp`, `cyc`, `hidden` | E16's fixtures (`results/E16/tests`): 690 pairs at the least fixpoint on `imp` (E16's 693 at the greatest came from the library's cycle); one solution on `gfp`; 5 pairs on `cyc`, under a Prelude of the program's own, where the greatest fixpoint, which rhc no longer has (the haskell2010 roadmap's D8, M30), gave 7, C's `c` exported by A and B, which never import C (`errors/mod.exp.module.cycle`); `hidden` refused |
| `cycimp` | `cyc` with C imported by A and B: still 5 pairs, C's `c` in scope in both and exported by neither, as each would export it only because the other does; started above nothing, from what C gives them, the iteration keeps it, 7 (the mutant below) |
| `char` | A program's own `Char`, which is not the library's |
| `userprims` | A program's own `PreludeBuiltin` and `UnicodePrims`, which it imports as its own, though the library's of those names are hidden from it |
| `fixity` | Fixity by entity, after names: a local operator, a qualified one, a local declaration, a constructor's in a pattern |
| `boot3` | E15's three signed modules, one cycle, which GHC refuses with and without boot files (`results/E15/run/boot3`) |
| `dotted` | A module `A.B` in `A/B.hs`, under `--dotted-names` (D35) |

`RUNE_TEST_ACCEPT=1 bin/rune-test run 'hs/names/*'` writes the expected files again from what rhc prints, keeping
their comments.

## Mutants

`hs/names/mutants` builds `driver.sml` with rhc's `src/rhc/library.sml`, `graph.sml` and `names.sml` and the library's
sources, each time with one edit, and each edit must change some fixture's dump: the least fixpoint started above
nothing, from what a cycle's imports from outside it give its modules (`cycimp`), a hidden module importable
(`hidden`), fixity read by the name as written, before names (`fixity`).
