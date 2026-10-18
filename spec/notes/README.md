# spec/notes: the records of the prototype milestones

The documents the prototype engine of `docs/plans/specification.md` left
behind when M4 moved it into the tree as `runespec` (`src/spec`,
`bin/runespec`; `docs/spec.md` is the language, `docs/building.md` the
targets). They are kept as written, with the paths of their time:
`tools/spec-proto/runespec-proto` is now `bin/runespec`, `tools/spec-proto/`
is `src/spec/`, `tools/spec-proto/hol` is `spec/generated/hol`, and the
calibration engine `tools/spec-cal` is gone, its numbers in
`spec/specimens/calibration.md`.

| file | what |
|---|---|
| `GATE-REPORT.md` | M3's gate report (2026-10-08): the three passes, the results on the harness (157 of 167 Core programs, 0 holes), the feasibility condition against the two loops, every number of M1 measured again, D2/D3/D6/D7 against the evidence, what M4 carries over and redoes, the 20-rule HOL4 export |
| `M3-STATUS.md` | the running status of M3's passes, with the counts and timings of each |
| `M3-TODO.md` | the list M3 worked from, with what was left for M4 |
| `engine.md` | the engine as M3 left it: what the oracle prints, the vocabulary of rejections and the kinds of `tests/spec/kinds.txt`, the engine's additions beyond the rule text, the Modules pass, the derivation format, the HOL4 export; still the reference for `runespec --oracle`, read with the paths above |
| `M4-engine.md` | M4's third part: the engine's rule index, compiled instances and balanced maps, with every measurement |
| `M6-parser.md` | M6: the reference parser generated from the spec (the `parsing` section, the lexer decision, the parse report on the eighteen known ambiguities, the differential against Rune's parser with every difference named, the numbers of M1's experiment beside the parser's) |
| `M8-document.md` | the document backend (M8, D9): the score of `scripts/spec-doc-check.sh` against the book with every mismatch and its reason, the normaliser's two symmetric changes, the document against the book's 132 pages, `--book-prose` and the licence, `--errata`, the layers' chapters and page counts, what is open |
| `M11-lazy.md` | the lazy layer run end to end (M11, D13): the layer's derived forms as productions of the reference parser (the `context` forms, the table of lazy constructors in scope), the five things the engine needed (packets over the pattern judgements, the Thunk sort, the update and Lazy.raise, 4.7's clause, the basis entries over the image), the ten programs' results, where SML/NJ and the rules part, the document, what is open for M9's provers |
| `M12-self.md` | the self-specification (M12, D14): the census of `spec/runespec/runespec.rs`, the self-parse of every spec file with its timing, the parse reports on itself and on `core.rs`, what the hand-written loader has that the text does not say |

What M4's first part changed beside the paths: integers and words are `IntInf`
under reading `int.width` (the prototype needed MLton's `-default-type int64`;
every host now agrees to the byte, `scripts/check-spec-cross.sh`); the prelude
is the file `spec/sml97/prelude.sml`, read at start-up; the loader warns on an
unknown section keyword, on a `premise` line without a kind word and on a
`convention` of an unknown kind, and `tail rule` and `except rule` address a
labelled rule (`54a`, `L4`) by its label; `tests/spec/core-programs.txt` and
`tests/spec/core-expected-failures.txt` hold the gate's results under
`make check-spec`.

Host note (MLKit 4.7.23, after M10): `bin/runespec-mlkit` segfaulted on four
of the cross check's inputs (`dec.datatype.poly_tree`, `ty.infer.letpoly_id`,
`ty.exhaustive_warnings` and `--derive static` of the second) while the other
hosts agreed.  MLKit's storage-mode analysis passes the regions of a call's
own argument in the mode `atbot` when nothing uses it afterwards
(`expand (simplify p)` in `specexhaust.sml`, checkMatch and checkBinding), and a
`[]` of type `spat list` written in that mode inside `expand`'s product
(`[[]]`) reset the region holding the spats' pairs and lists, freeing the
sub-patterns being combined; the crash surfaced only once M10's allocations
reused the freed page.  `expand`'s product now takes the empty list from the
end of the list it expands and never builds one of its own (the comment at
the site); `--disable_atbot_analysis` is MLKit's switch for the whole
analysis, not used.  The two earlier MLKit workarounds are in `basis.sml`
and `builtins.sml` (multiplicity inference, "Impossible: Mul: diffef failed").
After M9 the same multiplicity failure stopped `prover.sml` at `inhabitant`
(the Lean inhabitants): the recursive function passed itself to `List.map`
inside its own body (`List.map inhabitant ts`); its walks over the component
types are now top-level mutual recursions (the comment at the site; M9's note
bisected the failure to `export`'s `objDecls`, whose Lean part is the only
caller).
