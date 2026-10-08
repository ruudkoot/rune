# spec-parse: the parser experiment of decision D5

An Earley parser over the grammar of *The Definition of Standard ML
(Revised)* written as data, which counts the parse trees of each of Rune's
test programs under the book's grammar and under named disambiguation
filters, so that milestone M6 of `docs/plans/specification.md` can choose
its parser technology on numbers. The results are in `REPORT.md`.

## Files

| File | What |
|---|---|
| `grammar.sml` | The grammar as data: Appendix B's full Core (Figures 20-23), Modules (Figures 6-8) with the derived forms of Figures 18-19, Programs (Chapter 8). The attribute of a derivation (`stepFor`), the named filters (`filters`) and the terminal classes over Rune's tokens (`Classes`). |
| `earley.sml` | The chart (`Earley.parse`), the counting pass over it (`Earley.counter`), the extraction of the n-th derivation (`Earley.derivation`) and the first difference of two derivations (`Earley.diff`). |
| `main.sml` | The driver: Rune's lexer, the fixity environment per token, the cumulative and leave-one-out stages, the detectors of the known ambiguities, the output. |
| `spec-parse.mlb` | MLton build description; it names Rune's lexer and its dependencies as `../../src/...`. |
| `build.sh` | Builds `spec-parse` with MLton, niced. |
| `run-all.sh` | Runs over `tests/lang/*.sml` and `tests/errors/*.sml` and writes `tests/out/spec-parse/counts.txt`. |
| `REPORT.md` | Method, numbers, the table of known ambiguities, the recommendation for M6. |

## Build and run

    sh tools/spec-parse/build.sh          # mlton, about 9 s
    sh tools/spec-parse/run-all.sh        # all 338 programs, about 25 s

or, by hand,

    tools/spec-parse/spec-parse FILE.sml ...
    tools/spec-parse/spec-parse -filters F-fixity,F-seq FILE.sml   # one filter set
    tools/spec-parse/spec-parse -trees FILE.sml                    # print the derivations
    tools/spec-parse/spec-parse -trace FILE.sml                    # name the item of a cycle

`spec-parse` is not built by `make` and is not part of `make check`.

## Output

One line per program:

    name tokens raw c1 ... c8 | l1 ... l8 | exhibits | seconds

- `tokens`: the number of tokens, including the `;` the driver appends when
  the file does not end in one (the batch reading of `program ::= topdec ;`).
- `raw`: the number of parse trees under the grammar as the book writes it,
  with every identifier allowed as an infix operator. `inf` means a cycle
  (an item that derives itself, through the empty declaration); `many` means
  more than 10^9.
- `c1 ... c8`: the count with the filters applied cumulatively in the order
  F-fixity, F-prec, F-longest, F-seq, F-topsemi, F-sharing, F-derived,
  F-level (the order of `Grammar.filters`; F-level, the one reading that is
  an implementation's rather than the book's or Rossberg's, comes last so
  that `c7` shows what the book's own rules leave); `c8` is the final count.
- `l1 ... l8`: the count with all filters but the i-th (leave one out), which
  shows what each filter alone removes.
- `exhibits`: the codes of the known ambiguities (A2 ... A18, the rows of
  `REPORT.md`'s table) whose pattern the final derivation contains.
- When the final count is not 1 a second line names the first token at which
  derivations 0 and 1 differ and the productions of each at that point.
- Programs the lexer rejects, or that use Rune's `_prim`/`_overload`, are
  listed as `lexer-rejects` and `n/a`.

## How a filter is realised

A filter is a record in `Grammar.filters` with four kinds of restriction,
each named in `REPORT.md`:

- `prune`: (parent production, child index, forbidden child productions),
  applied while the chart is built;
- `pruneEmpty`: (parent production, child index) where a child over an empty
  span is forbidden, applied while the chart is built;
- `disable`: productions removed from the grammar;
- `attr`: (parent production, child index, predicate over the accumulated
  attribute and the child's attribute), applied to derivations while
  counting; `Grammar.stepFor` says how each production computes its
  attribute (the level and openness of an expression, the operator class of
  an infix expression, the class of a type, the shape of a sequence).

F-fixity alone changes the terminal classes (`infixvid`, `nonfixvid`): an
identifier matches them according to the fixity environment at its position.
