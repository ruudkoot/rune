# M10: Rune's deviations as a layer

What M10 of `docs/plans/specification.md` did (2026-10-11 to 2026-10-17):
every reading where Rune reads the book otherwise than the sml97 layer is
named in `spec/rune/rune.rs` with an `engine WORD` the engine implements,
the Deviations table and the Appendix B checklist are generated from the
layer and consumed by `make check-docs`, the defects corpus runs in
`make check-spec`, and `docs/plans/sml97.md`'s M5 is closed. This note
names every reading with its source, the two engine fixes, the corpus's
final table and the check-docs step; `docs/spec.md` (*Layers*, `reading`,
*Checking a specification*) is the reference.

## The readings

Each reading of the Rune layer, with the sml97 layer's reading it
replaces (or the book's position where it adds one), the engine word of
each, and where it came from. `docs/generated/spec/deviations.md` is the
same list as the generator prints it, with the programs.

| Reading | Replaces | Engine | Source |
|---|---|---|---|
| `8.batch` | `8.interactive` (continue) | stop, refined: the whole program is elaborated before any of it runs, so a rejected program prints nothing | the corpus's R6 (`minor_program_semicolon`); ambiguities.md section 11 |
| `8.declarations` | `8.chain` (chain, new in the sml97 layer: Figure 8's chain of declarations without a semicolon is one topdec, HaMLet's reading) | single: every declaration is a topdec of its own | the corpus's R4 and R7 (`minor_functor_principal`, `minor_topdec_sequence_tyvars`), found by the rule 187 fix |
| `126.rebind` | `126.rebind` (constructor) | variable | the differential's R1; ambiguities.md section 8 |
| `int.width` | `int.width` (63) | 63, restated | ambiguities.md section 13 |
| `E.classes` | the book's classes (added) | extend | M7; ambiguities.md section 1 |
| `E.topdec` | `E.default` (declaration, HaMLet's innermost value declaration, new in the sml97 layer) | topdec | the corpus's R5 (`minor_strdec_overload_context`, `minor_local_overload_context`); ambiguities.md section 1 |
| `E.negation` | `E.negation` (Figure 27's realint) | the basis entry at num | the differential; ambiguities.md section 1 |
| `4.11.program` | `4.11.records` (topdec) | program: a row generalised with its group, closed by any use, checked at the end of the program | the differential's R2 (`ty.record.flex_program`), the corpus's `minor_flexrecord_context`; ambiguities.md section 3 |
| `4.4.scoped` | `4.4.closed` (tyvarseq, narrowed to Rossberg's and HaMLet's form) | scoped | the differential's R3; ambiguities.md section 5 |
| `2.9.exn-tyvars` | rule 20 and rule 87 (added) | bound | the corpus's R7 (`minor_topdec_sequence_tyvars`) |
| `4.11.exn-names` | `4.11.exn-syntactic` (syntactic, new in the sml97 layer) | names | the corpus's R8 (`minor_warnings_exception_alias`); ambiguities.md section 10 |

Two sml97-layer readings were restated rather than replaced: `87.free`
(modules.rs) now says that rule 89's `tyvars B'' = {}` reaches into a
functor's result, which the sml97 layer and Rune take and HaMLet does not
(the corpus's R4, `minor_functor_principal`: three rejections at
different places); `E.negation`'s text in core.rs no longer claims HaMLet
rejects `~` at word (it accepts it, StaticLibrary.sml).

The rows of `~/notes/grok/ambiguities.md` sections 1 to 13, one by one:

* Section 1, overloading: the class of `~` is `E.negation`; the resolution
  scope `E.topdec`; the inconsistent classes of `fun f (x, y) = (x + y) / y`
  are the corpus's `major_overloading_division` (every oracle intersects
  the classes; no reading); the Basis extending the classes `E.classes`.
* Section 2, undetermined types at top level: `87.free` of the sml97
  layer, which Rune takes; the corpus's `minor_undetermined_toplevel` and
  `minor_g8_undetermined_later` (every oracle on the comment's side).
* Section 3, flexible records: `4.11.program`.
* Section 4, the grammar: the `parsing` section of the sml97 files (the
  `level`, `sequence` and `sharing` lines) and the Appendix B checklist;
  the `fun`/`case` lookahead, `where type ... and type`, the infix
  patterns and the semicolons are corpus programs
  (`major_fun_case_lookahead`, `major_wheretype_and*`,
  `minor_pattern_typed_infix`, `minor_program_semicolon`).
* Section 5, type-variable scoping: the book's 4.6 as the engine runs it;
  `type t = 'a list` is `4.4.closed`/`4.4.scoped`.
* Section 6, sharing, `where type`, replication: corpus programs
  (`minor_realisation_arity_*`, `pedantic_*replication_nondatatype`,
  `minor_warnings_inconsistent_sig`, `minor_sig_typedef_and_scope`,
  `minor_sharing_scope`); the right-hand side of `where type` in the
  surrounding basis is rule 64 as written, no reading.
* Section 7, functors: specialisation is an implementation fact (the
  Deviations row); principality is the corpus's `minor_functor_principal`
  with `87.free`'s note.
* Section 8, constructor status and `val rec`: `126.rebind`; the `open`
  question is moot (no structure can export a rebinding of `true`, `nil`,
  `::`, `ref` or `false`: restrictions 2.9 and 3.5 forbid it).
* Section 9, `abstype`: the corpus's `minor_abstype_principal` and
  `minor_abstype_eq_backdoor` (Rune prints `true`: the backdoor is the
  book's, open in Rune as the note suspected).
* Section 10, exhaustiveness: `4.11.warnings` and restriction `4.11.match`
  of the sml97 layer (the book's; `ty.exhaustive_warnings` is filed against
  HaMLet); exception identity `4.11.exn-names`; the inconsistent signature
  is `minor_warnings_inconsistent_sig` (Rune warns twice, the oracles not
  at all; the book cannot say, G.9: a corpus row, not a reading).
* Section 11, programs: `8.batch`; rule 187 is `pedantic_rule187_extension`
  (and the engine fix below).
* Section 12, the value restriction: the book's 4.7 (the corpus's
  `minor_nonexpansive_refutable`); `_prim` is an extension, not a reading.
* Section 13, implementation-defined: `int.width`, `E.scon` (the 8-bit
  alphabet), `E.topdec`, `4.11.program`, `8.batch`, functors (a fact), the
  initial state (`minor_initial_state_exnames`).

Stale claims of `ambiguities.md`: section 4 says Rune's parser rejects
`a andalso if b then c else d orelse e`; the corpus's
`minor_precedence_if_orelse` shows Rune accepts it and prints `true`, as
HaMLet and runespec do. Section 13's table says `int`/`word` are 64-bit:
they are 63 (`lex.int` of `docs/language.md`, reading `int.width`); the
Deviations table's own "Int is 64-bit" sentence was the same error and is
gone. Section 1 says `docs/plans/sml97.md` still flags the class of `~`:
M5 is closed. The "no test" remarks of sections 6, 7 and 9 (`datatype t =
datatype int`, principality in functors, the `abstype` backdoor) are
answered by the corpus.

## The two fixes in the engine

* **Restriction 2.9.bindings respects identifier status**
  (`pedantic_valbind_status`): `val C = C and C = C` with `C` a
  constructor binds nothing twice. The check moved from the parsers
  (`fromast.sml`, `specparse.sml`, which saw identifiers without status)
  to the derivation at the end of the top-level declaration
  (`specexhaust.sml`, `duplicateBinding`): the VE of each pattern of rule
  25's chain (a constructor pattern has the empty VE by rule 35) against
  the VE of the rest.
* **A strdec that fails inside a topdec fails the topdec**
  (`pedantic_rule187_extension`): the reference parser flattened the
  chain `strdec <topdec>` of Figure 8 into one program-level topdec per
  declaration, so under `8.interactive` the failing `val w = ~ 0w1` was
  skipped and `val s = "yes"` after it took effect. `specparse.sml`
  (`topdecsOf`) now flags a member that continues the chain of the one
  before it, and the driver (`specmain.sml`, `chains`) nests the chain
  back as the book's one topdec; every member still settles on its own
  (readings `E.default`/`E.topdec` and `4.11.*` at the end of the
  top-level declaration). A consequence for the sml97 layer: `exception E
  of 'a exception E of int` is now one topdec whose rule 87 checks the sum,
  in which the second `E` hides the first, so the layer accepts it as
  HaMLet does (`minor_topdec_sequence_tyvars`), and the Rune layer rejects
  it by `2.9.exn-tyvars`; and `minor_functor_principal`'s functor is
  rejected at its second application under the chain, HaMLet's verdict,
  where Rune rejects the functor itself. Rune's reading of Figure 8 is
  therefore a reading of the Rune layer, `8.declarations`, under which
  the driver keeps every member of a chain a topdec of its own.

## The engine's hooks for the readings

`src/spec` changes, kept to the readings' hooks: `rsparse.sml` and
`rules.sml` (a reading's `section`, `programs` and `book` lines, the
replaced readings kept for `--deviations`, `engineWordOf`);
`specunify.sml` (the row groups of `4.11.program`, and Rune's wording for
an overloaded variable of one kind against another type, `no common type
for overloaded operators`); `builtins.sml` (an open row generalised with
its group under `4.11.program`, instances rejoining it, `tyvars` ignoring
open rows for rules 87 and 89, `defaultVar` and HaMLet's bound
`defaultRecordsSince`, `kindOfMembers`); `engine.sml` (the `E.default`
bound at the end of a value declaration, `ovlBound`; the memo of static
derivations for `8.batch`, `staticMemo`); `specexhaust.sml` (the aliases
of `4.11.exn-names`, `duplicateBinding`, `openRows`); `fromast.sml` and
`specparse.sml` (`closedScoped`, `exnTyvarsBound`, the chain flags, the
exhibited cases of Appendix B); `specmain.sml` (the engine words set
from the readings in force, the pre-pass and memo of `8.batch`, `chains`,
the end-of-program row check, `--deviations`, the `exhibits` line of
`--parse-compare`). The lazy layer's engine (pattern judgements, Mem,
derived-form rewriting) was not touched.

## The corpus

`sh tests/spec/defects/run.sh -j 4 --runespec bin/runespec-mlton` on
2026-10-17: 39 programs, 39 as expected, 0 not, 19 s (one job: about 80 s;
HaMLet is half of it), exit 0; `make check-spec` runs it at `JOBS`. Of the
39 rows, 26 agree across the four oracle columns (Rune, HaMLet, runespec
sml97, runespec +rune) and 13 differ, each explained in
`tests/spec/defects/README.md` (*Readings the corpus found*). The rows
that changed since M3's table (2026-10-10):

| Program | sml97 then | sml97 now | +rune then | +rune now | why |
|---|---|---|---|---|---|
| `major_fun_case_lookahead` | reject(syntax) | prints:2 | reject(syntax) | prints:2 | the reference parser (M6, after that table) finds the grammar's one tree; the book's verdict, rule A |
| `minor_flexrecord_context` | reject(flex-record) | reject(flex-record) | reject(flex-record) | prints:1 | `4.11.program` |
| `minor_functor_principal` | reject(toplevel-free-tyvar) | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | `8.chain` gives HaMLet's verdict in the sml97 layer; `8.declarations` keeps Rune's |
| `minor_local_overload_context`, `minor_strdec_overload_context` | prints:ok | reject(type-mismatch) | prints:ok | prints:ok | `E.default` at HaMLet's bound; `E.topdec` |
| `minor_overload_context_bound` | reject(type-mismatch)+prints:ok | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) | the chain stops the sml97 layer's `+prints` (the rule 187 fix); Rune's wording in the engine |
| `minor_program_semicolon` | reject(overload)+prints:one | reject(overload)+prints:one | reject(overload)+prints:one | reject(overload) | `8.batch` elaborates the whole program first |
| `minor_topdec_sequence_tyvars` | reject(toplevel-free-tyvar)+prints:ok | prints:ok | reject(toplevel-free-tyvar) | reject(unbound-tyvar) | `8.chain` (HaMLet's verdict); `2.9.exn-tyvars` |
| `minor_warnings_exception_alias` | prints:1 | prints:1 | prints:1 | prints:1+warn(redundant-match) | `4.11.exn-names` |
| `pedantic_rule187_extension` | reject(overload)+prints:yes | reject(overload)+prints:no | reject(overload) | prints:yes | the rule 187 fix (the book's `no`); `E.negation` |
| `pedantic_valbind_status` | reject(duplicate-variable)+prints:ok | prints:ok | reject(duplicate-variable) | prints:ok | the 2.9.bindings fix |
| the six LAYER rows (`+prints:` after a rejection in the sml97 column) | `+prints:TEXT` | mostly unchanged | | | the sml97 layer stays interactive (`8.interactive`); the suffix is gone where the declarations formed one chain |

The sml97 column now agrees with HaMLet on every row where the book is
silent and HaMLet decided (R4, R5, R7, R8), which was the roadmap's rule
for that layer; the four remaining sml97-against-HaMLet differences are
HaMLet's coarser kinds (`minor_abstype_principal`,
`minor_infix_after_failure`, `minor_program_semicolon`,
`minor_functor_principal`'s kind) and the interactive reading's output
after a rejection.

## The generated tables and check-docs

`bin/runespec SPECS --deviations --exhibits tests/spec/appendix-b-exhibits.txt
--out docs/generated/spec` writes `deviations.md` and `appendix-b.md`;
`make spec` writes them, `make check-spec` regenerates and compares, and
`tests/spec/parse-compare.sh` keeps the exhibits file current (its
`--exhibits FILE` fails when the parsers' trees changed). `docs/language.md`
keeps its hand-written Deviations table as the contract (AGENTS.md) with a
Reading column naming the readings behind each row; step 9 of
`scripts/check-docs.sh` holds that column to the generated table both
ways. The alternative, replacing the rows by a pointer to the generated
file, would move part of the contract into a file no human writes.
