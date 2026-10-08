# The parser experiment of D5: how ambiguous is the Definition's grammar?

Milestone M1, decision D5 of `docs/plans/specification.md`. The question:
on Rune's own 338 test programs, how many parse trees does the grammar of
*The Definition of Standard ML (Revised)* admit as the book writes it, and
which named filters make it unambiguous, so that M6 can choose its parser
technology on numbers. Everything below was produced by `tools/spec-parse`
on 2026-10-08; every number names the command that made it.

## Headline

| | programs |
|---|---|
| test programs | 338 (271 `tests/lang`, 67 `tests/errors`) |
| rejected by Rune's lexer (unterminated comment, unterminated string) | 2 |
| not applicable (Rune's `_prim`/`_overload`) | 2 |
| no parse under the book's grammar (all five are syntax-error tests) | 5 |
| parsed | 329 |
| of those, infinitely many trees under the raw grammar | 329 |
| one tree after F-fixity, F-prec, F-longest alone | 0 (still infinite: sequences) |
| one tree after F-seq (the book's own text plus a canonical form for sequences) | 70 |
| one tree after the book's rules plus Rossberg's sharing rule and F-derived | 71 |
| one tree after all eight filters (F-level last) | 329 |
| still ambiguous after all filters | 0 |

(`awk` over `tests/out/spec-parse/counts.txt`, see *Commands*.)

## Method

**The grammar as data.** `grammar.sml` transcribes Appendix B's full Core
(Figures 20-23), the Modules grammar (Figures 6-8) with the derived forms of
Figures 18 and 19, and Chapter 8's `program ::= topdec ;` with Figure 18's
`exp ;`, as a list of `(name, "lhs ::= rhs")` pairs: 231 productions over 64
nonterminals (`spec-parse` prints the count on its second line). The book's
125 productions become 231 because every optional phrase `<...>` is one
production per choice and every iterated phrase `x1 ... xn` a helper
nonterminal (`exps1`, `pats1`, `atpats1`, `vids1`, `tystar`, ...). Terminals
are token classes over Rune's tokens (`Classes.matches`): the reserved words
and symbols by their text, and `scon`, `tyvar`, `vid`, `longvid`, `tycon`,
`longtycon`, `strid`, `longstrid`, `sigid`, `funid`, `lab`, `digit`, `*`,
with `infixvid`/`nonfixvid` variants that consult the fixity environment
when F-fixity is on and match every identifier otherwise. `infexp ::=
infexp1 vid infexp2` and `pat ::= pat1 vid pat2` are written as the book
writes them.

Readings the transcription had to make (each marked in `grammar.sml`):

- `=` is a vid in expressions only; Section 2.4 says it "may not be
  re-bound", so it never occurs in a pattern.
- The infix forms of a function clause come from the note under Figure 21
  (`atpat vid atpat` and `( atpat vid atpat ) atpat ...`); the `<: ty>` is
  per clause (Rossberg's reading of Appendix A Figure 17).
- Figure 19's `type tyvarseq tycon = ty` and `... and ...` rows are one
  production over `typbind`, and `sigexp where type ... and type ...` one
  production that consumes every `and type`.
- A file that does not end in `;` gets one appended (337 of the 338 do not;
  `for f in tests/lang/*.sml tests/errors/*.sml; do ...; done` counted 1
  that does), so that Chapter 8's grammar applies verbatim: the batch
  reading of a file as a program.

**The lexer** is Rune's (`src/frontend/lexer.sml`); its `_prim` and
`_overload` tokens have no production, and the two programs that use them
are reported as not applicable.

**The parser** (`earley.sml`) is a plain Earley recogniser with the
Aycock-Horspool treatment of nullable nonterminals, which records for every
item of every set the causes that created it (a scan, or a completion from
a left item and a completed right item). Counting is a dynamic programme
over the items: the count of an item is the sum over its causes of the
product of its two halves, memoised per item, saturating at 10^9 ("many");
an item that is reached again while its own count is being computed derives
itself and is reported as "inf" (a cycle, which the empty declaration
produces in `dec`, `strdec`, `spec` and `topdec`). Each derivation carries a
small attribute computed left to right over its children (`Grammar.stepFor`:
the level and openness of an expression, the operator class of an infix
expression or pattern, the class of a type, the shape of a sequence), so
that a filter can ask about the shape of a child. The n-th derivation (n =
0, 1) is extracted from the same memo table, and the first token at which
two derivations differ is printed with the two productions.

**The filters**, each a record in `Grammar.filters` with a name, a
one-line description and four kinds of restriction: `prune` (parent
production, child index, forbidden child productions) and `pruneEmpty`
(parent, child index: a child over an empty span is forbidden), both
applied while the chart is built; `disable` (productions removed); `attr`
(parent, child index, a predicate over the accumulated attribute and the
child's attribute), applied to derivations while counting. F-fixity alone
changes the terminal classes.

| filter | what it says | realised as |
|---|---|---|
| F-fixity | an identifier is an infix operator only if it has infix status: the initial basis (Appendix C) plus every `infix`/`infixr`/`nonfix` directive earlier in the file, scoping ignored; a non-infixed occurrence of an infix identifier needs `op` | terminal classes `infixvid`, `pinfixvid`, `nonfixvid`, `nonfixlongvid` consult the fixity environment at the token's position (`Main.fixities`) |
| F-prec | the precedences and associativities of the fixity environment over the flat infix sequence (Section 2.6), for expressions and patterns; equal precedence with mixed associativity is illegal | attribute predicate on `infexp.infix` and `pat.infix`: the operand's operator class against the parent's |
| F-longest | the conventions of Appendix B (app2.tex:44-83): alternatives in decreasing precedence, L/R, each iterated construct and prefix form extends as far right as possible | attribute predicates on the left operand of `exp.typed`, `exp.andalso`, `exp.orelse`, `exp.handle` (closed, lower level) and the right operand of `andalso`/`orelse` (same level or an open prefix form), on `match.bar` (the mrule's expression does not end in a match); production prunes for types (`*` operands are not tuples or functions, `->` is right-associative, a constructor's argument is neither) and patterns (the operands of an infix pattern are not typed or layered, a typed pattern's operand is not layered) |
| F-seq | `dec`, `strdec`, `spec` and `topdec` sequences associate to the left; the empty declaration stands alone or beside a `;` | prunes: the right member of a sequence is not a sequence; `pruneEmpty`: no member of a juxtaposed sequence, and no member of a `topdec` sequence, spans nothing; attribute: a `;`-sequence whose right member is empty is not the left member of a juxtaposed sequence (equivalent to the list grammar `dec ::= ε | dec dec1 | dec ;`) |
| F-topsemi | Figure 8's restriction: no `topdec` contains, as an initial segment, a `strdec` followed by a semicolon | attribute HASSEMI on sequences, tested on the `strdec` child of `topdec` |
| F-sharing | Rossberg's rule for Figure 7 (sml-defects.txt section 3): sequential and sharing specifications are left-associative at one level, the `spec2` of a sequence is not a sharing specification; a sharing specification's `spec` is not empty | production prunes on `spec.seq`, `spec.seqsemi`, `spec.sharing`, `spec.sharingstr` |
| F-derived | where two productions accept one text with one meaning, the base one is kept: `include sigid` is `include sigexp`, not the n = 1 case of Figure 19's `include sigid1 ... sigidn`; `( ty )` in a `tyseq` is a parenthesised type, not a one-element sequence of the xseq convention | `disable tyseq.paren1`; prune `spec.include.ids` with a single `sigid` |
| F-level | a core declaration at structure level is a `strdec` of its own (`strdec ::= dec` is not a sequence, the empty `dec` or `local`), and a `strdec` at top level is a `topdec` of its own; the reading of HaMLet (`Parser.grm`: `strdec1'`, `LOCAL` at `strdec` level, `topdec ::= strdec1' topdec_opt`) and of Rune (`src/frontend/parser.sml`: `LOCAL` in context `Top` parses as `Str`) | production prunes on `strdec.dec`, `topdec.strdec`, `topdec.strdec.seq` |

What F-fixity's approximation misses: a directive's scope ends at the `end`
of a `let`, `local`, `struct` or `sig` (Sections 2.6 and 3.3) and a `local
d1 in d2 end` drops the directives of `d1`; the approximation keeps them
all to the end of the file. It also sees directives inside a functor body
or signature as global. No test program re-declares an identifier with a
different fixity after such a scope ends, so on these 338 programs the
approximation gives the same classes as a scoped environment would
(every program ends with one tree; a wrong class would have shown as
zero or as a second tree). `andalso` and `orelse` carry no L/R in Figure
20; F-longest makes them right-associative as HaMLet's `%right ANDALSO`,
`%right ORELSE` do, which changes no count (the derived forms make the
two trees equal in meaning).

**The stages.** For each program the driver runs nine stages, the raw
grammar and the eight filters applied cumulatively in the order F-fixity,
F-prec, F-longest, F-seq, F-topsemi, F-sharing, F-derived, F-level, and
eight more with one filter left out each (leave-one-out), so that a
filter's individual contribution shows even where an earlier column is
infinite. F-level, the one reading that is an implementation's rather than
the book's or Rossberg's, comes last so that the column before it shows
what the book's own rules leave. A detector over the final derivation
reports which of the known ambiguities' patterns the program contains.

## Commands and runtime

    sh tools/spec-parse/build.sh                   # mlton; 8.6 s (/usr/bin/time)
    sh tools/spec-parse/run-all.sh                 # writes tests/out/spec-parse/counts.txt
    # last line of counts.txt: "# total 27.85s for 338 files"
    #   (9 cumulative + 8 leave-one-out stages per program, 17 charts each)
    /usr/bin/time -f "%es %MkB" tools/spec-parse/spec-parse -filters F-fixity,F-prec,F-longest,F-seq,F-topsemi,F-sharing,F-derived,F-level tests/lang/*.sml tests/errors/*.sml
    #   one all-filters parse of every program: 1.33 s wall, 346 MB maximum resident
    /usr/bin/time -f "%es %MkB" tools/spec-parse/spec-parse -filters none tests/lang/*.sml tests/errors/*.sml
    #   one raw parse of every program: 3.70 s wall, 1,028 MB maximum resident
    wc -l tools/spec-parse/*.sml                   # earley.sml 269, grammar.sml 483, main.sml 288 (1,040)

All runs under `nice -n 19 timeout 900` with `ulimit -v 4000000`
(`run-all.sh` sets them). The tallies below come from `awk` over
`counts.txt` (columns: name, tokens, raw, c1..c8, `|`, l1..l8, `|`,
exhibits, `|`, seconds):

    awk '!/^#/ && !/^  / && NF > 5 && $11 == "1"' counts.txt | wc -l            # 329 final 1
    awk '!/^#/ && !/^  / && NF > 5 && $3 == "inf"' counts.txt | wc -l           # 329 raw inf
    for c in 7 8 9 10 11; do awk -v c=$c '... && $c == "1"' counts.txt | wc -l; done   # 70 70 70 71 329 after F-seq ... F-level
    for c in 13 ... 20; do awk -v c=$c '... && $11 == "1" && $c != "1"' counts.txt | wc -l; done
    #   leave-one-out, programs whose count rises when the filter is dropped:
    #   F-fixity 257, F-prec 149, F-longest 33, F-seq 329, F-topsemi 0, F-sharing 3, F-derived 7, F-level 258
    awk '... {print $NF, $1}' counts.txt | sort -rn | head -3                   # the slowest programs

## Speed

Total 27.85 s wall for the 338 programs under the 17 stages (52,055
tokens; `awk '{t += $2}'`), that is 5,593 chart constructions, 5 ms each
on average. The slowest: `tests/errors/err.pat_astra-analysis-limit.sml`
(6,601 tokens, 1,100 lines of one pattern match) 6.54 s for its 17 stages,
and `tests/lang/dec.datatype.poly_astra-list-cons-limit.sml` (777 tokens:
a 130-element `::` chain) 6.24 s, nearly all of it in the raw and
F-fixity-only charts where every identifier is an operator and the chain
has a Catalan number of trees; under all filters the whole suite parses in
1.33 s; alone, the largest program takes 0.68 s and 172 MB and the `::`
chain 0.63 s (its attribute vectors carry an operator class per split).
Memory: 346 MB resident for the all-filters pass, 1,028 MB for the raw
pass (the raw chart of the `::` chain keeps every split as a cause).

## Size

`wc -l tools/spec-parse/*.sml`: `earley.sml` 269 lines (chart, counting,
derivations, diff), `grammar.sml` 483 (the grammar 230 lines of data, the
attributes and filters 150, the token classes 60), `main.sml` 288 (lexer
driver, fixity environment, stages, detectors, output); 1,040 in all, plus
`build.sh`, `run-all.sh`, `spec-parse.mlb` (31 lines). The binary is 817 KB.

## The counts, grouped

Columns: raw, then the cumulative filters F-fixity, F-prec, F-longest,
F-seq, F-topsemi, F-sharing, F-derived, F-level (the last is the final
count), the number of programs with that row, and their names. Generated
from `counts.txt` by `awk` (group by the nine counts, sort by size).
`inf` is a cycle, `many` more than 10^9. The powers of three after F-seq
are the three readings of each pair of adjacent core declarations at the
top level (one `dec`, a `strdec` sequence, or two `topdec`s: Rossberg's
diagram in section 3 of the defects list), 3^k for k pairs; F-level
removes them. The token count of each program is in `counts.txt`.

| raw | F-fixity | F-prec | F-longest | F-seq | F-topsemi | F-sharing | F-derived | F-level | n | programs |
|---|---|---|---|---|---|---|---|---|---|---|
| inf | inf | inf | inf | 1 | 1 | 1 | 1 | 1 | 70 | lang/dec.datatype.poly_astra-case.sml lang/dec.datatype.poly_astra-datatype.sml lang/dec.fun.clauses_astra-fun-literal-pattern.sml lang/dec.fun.clauses_astra-fun-parameter-limit.sml lang/dec.toplevelexp_it.sml lang/dec.toplevelexp_seq.sml lang/exp.fn_astra-fn-literal-pattern.sml lang/exp.infix_astra-comparison.sml lang/exp.infix_astra-nul-string.sml lang/exp.let_astra-empty-let.sml lang/exp.literal_all.sml lang/exp.seq_astra-unit.sml lang/lex.real_literals.sml lang/rt.exn.uncaught_astra-bind-list.sml lang/rt.exn.uncaught_astra-bind-literal.sml lang/rt.exn.uncaught_astra-bind-nil.sml lang/rt.exn.uncaught_astra-list-evaluation.sml lang/rt.exn.uncaught_astra-match-case.sml lang/rt.exn.uncaught_astra-match-list.sml lang/rt.exn.uncaught_astra-zero-div.sml lang/rt.exn.uncaught_astra-zero-mod.sml lang/rt.save_first.sml errors/err.dup_datbind_withtype.sml errors/err.dup_exbind.sml errors/err.dup_typbind.sml errors/err.dup_tyvarseq.sml errors/err.duplicate_pattern_var.sml errors/err.eqtype_exn.sml errors/err.eqtype_fn.sml errors/err.eqtype_overload.sml errors/err.eqtype_real.sml errors/err.eqtype_spec.sml errors/err.eqtype_tyvar.sml errors/err.flex_unresolved.sml errors/err.functor_arg_mismatch.sml errors/err.functor_body_illtyped.sml errors/err.include_second_unbound.sml errors/err.literal_range.sml errors/err.literal_wordrange.sml errors/err.pat_astra-analysis-limit.sml errors/err.rebind_cons_fun.sml errors/err.rebind_it_con.sml errors/err.rebind_nil.sml errors/err.rebind_ref_exn.sml errors/err.rebind_true_con.sml errors/err.sig_datatype_cons.sml errors/err.sig_exception_by_val.sml errors/err.sig_missing_val.sml errors/err.sig_val_general.sml errors/err.sig_val_type.sml errors/err.spec_duplicate.sml errors/err.spec_rebind_nil.sml errors/err.spec_tyvar_unbound.sml errors/err.toplevel_tyvar.sml errors/err.toplevel_tyvar_fn.sml errors/err.ty_astra-datatype-escape.sml errors/err.ty_astra-datatype-outer-escape.sml errors/err.ty_astra-list-type-escape.sml errors/err.ty_local-outer-variable.sml errors/err.type_mismatch.sml errors/err.tyvar_distinct.sml errors/err.tyvar_rescoped.sml errors/err.tyvar_rigid.sml errors/err.tyvar_unbound_type.sml errors/err.tyvar_ungeneralisable.sml errors/err.unbound_tycon.sml errors/err.unbound_variable.sml errors/err.valrec_not_fn.sml errors/err.wheretype_arity.sml errors/err.wheretype_rigid.sml |
| inf | inf | inf | inf | 3 | 3 | 3 | 3 | 1 | 39 | lang/basis.bool_ops.sml lang/basis.commandline_args.sml lang/basis.os.process_status.sml lang/dec.datatype.poly_astra-case-warnings.sml lang/dec.datatype.poly_astra-list-cons-limit.sml lang/dec.datatype.poly_astra-list-literal-limit.sml lang/dec.fun.clauses_astra-factorial.sml lang/dec.fun.clauses_astra-tail-loop.sml lang/dec.fun.clauses_astra-tail-tuple.sml lang/dec.val_astra-comments.sml lang/dec.valrec_andrec.sml lang/exp.if_astra-boolean-precedence.sml lang/exp.let_astra-hello.sml lang/exp.let_astra-sequence.sml lang/exp.literal_astra-escapes.sml lang/lex.char_literals.sml lang/lex.comments_nested.sml lang/lex.int_literals.sml lang/lex.word_literals.sml lang/rt.exn.uncaught_astra-bind-constructor.sml lang/rt.exn.uncaught_astra-function-clause-argument-failure.sml lang/rt.exn.uncaught_astra-match-fn.sml lang/rt.exn.uncaught_astra-match-list-fn.sml lang/rt.exn.uncaught_astra-match-multiple-correlated.sml lang/rt.exn.uncaught_astra-match-multiple-fn.sml lang/rt.exn.uncaught_astra-match-multiple-fun.sml lang/rt.exn.uncaught_astra-match-multiple-nested-fn.sml lang/rt.exn.uncaught_astra-match-multiple-no-retry.sml lang/rt.gc_astra-collection.sml lang/rt.gc_astra-function-clause-tail.sml lang/rt.gc_astra-gc-closures.sml lang/rt.gc_astra-gc-lists.sml lang/rt.gc_heap-limit.sml lang/rt.stack_limit.sml lang/ty.eqtype_astra-tuple-equality.sml errors/err.abstype_con_hidden.sml errors/err.abstype_noeq.sml errors/err.constructor_arity.sml errors/err.eqtype_datatype.sml |
| inf | inf | inf | inf | 243 | 243 | 243 | 243 | 1 | 26 | lang/basis.char_ops.sml lang/basis.int_ops.sml lang/basis.word_ops.sml lang/dec.abstype_basic.sml lang/dec.datatype_simple.sml lang/dec.exception.repl_alias.sml lang/dec.fun.clauses_astra-function-clause-constructor-shadow.sml lang/dec.fun.clauses_astra-function-clause-partial.sml lang/dec.fun.clauses_astra-higher-order.sml lang/dec.fun.clauses_astra-recursive-nested.sml lang/dec.fun.clauses_astra-recursive-shadow.sml lang/dec.fun.clauses_astra-tuple-patterns.sml lang/exp.annot_types.sml lang/exp.fn_astra-function-order.sml lang/exp.let_scoping.sml lang/exp.seq_effects.sml lang/exp.tuple_nested.sml lang/lex.ident_kinds.sml lang/pat.annot_typed.sml lang/pat.list_forms.sml lang/pat.record_full.sml lang/pat.tuple_destructure.sml lang/pat.var_binding.sml lang/rt.div_semantics.sml lang/rt.gc_astra-function-clause-gc-captures.sml lang/rt.tailcall_loop.sml |
| inf | inf | inf | inf | 27 | 27 | 27 | 27 | 1 | 26 | lang/basis.date_year_of_c.sml lang/basis.netdb_lookup.sml lang/basis.textio_flush_at_exit.sml lang/dec.datatype.poly_astra-list-coverage.sml lang/dec.datatype.poly_astra-list-evaluation.sml lang/dec.datatype.poly_astra-list-warnings.sml lang/dec.datatype_free-tyvar.sml lang/dec.fun.clauses_astra-fun-multiple-clauses.sml lang/dec.fun.clauses_astra-function-clause-list-depth.sml lang/dec.fun.clauses_astra-function-clause-matrix.sml lang/dec.fun.clauses_astra-polymorphic-id.sml lang/dec.fun.clauses_multi.sml lang/dec.val_astra-alias.sml lang/exp.fn_astra-poly-local.sml lang/exp.fn_astra-tuple-poly-bind.sml lang/exp.if_astra-short-circuit.sml lang/exp.let_astra-shadowing.sml lang/lex.string_literals.sml lang/pat.wild_ignore.sml lang/rt.closure_switch-dead.sml lang/rt.deeprec_stack.sml lang/rt.exn.uncaught_astra-match-multiple-curried.sml lang/rt.exn.uncaught_exit1.sml lang/rt.gc_astra-list-deep-equality.sml lang/rt.gc_cap-image.sml lang/ty.record.flex_resolved.sml |
| inf | inf | inf | inf | 9 | 9 | 9 | 9 | 1 | 26 | lang/basis.math_funcs.sml lang/dec.datatype.mutual_exprs.sml lang/dec.datatype.poly_astra-case-coverage.sml lang/dec.datatype.poly_astra-case-nesting.sml lang/dec.datatype.poly_astra-int32-pattern.sml lang/dec.datatype.poly_astra-list-equality.sml lang/dec.fun.clauses_astra-closures.sml lang/dec.fun.clauses_astra-datatypes.sml lang/dec.fun.clauses_astra-function-clause-many.sml lang/dec.fun.clauses_astra-function-clause-order.sml lang/dec.fun.clauses_astra-function-clause-poly-equality.sml lang/dec.fun.clauses_astra-function-clause-value-restriction.sml lang/dec.fun.clauses_astra-lists.sml lang/dec.fun.clauses_astra-multi-clause.sml lang/dec.fun.clauses_astra-recursive-curry.sml lang/dec.fun.clauses_astra-tail-builtin.sml lang/dec.valrec_fn.sml lang/exp.infix_astra-int32.sml lang/exp.let_local-datatype-scope.sml lang/rt.args_commandline.sml lang/rt.closure_tuple-nested.sml lang/rt.closure_tuple-select.sml lang/rt.exit_status.sml lang/rt.gc_astra-gc-datatypes.sml lang/rt.gc_astra-gc-tuples.sml lang/rt.stdin_lines.sml |
| inf | inf | inf | inf | 81 | 81 | 81 | 81 | 1 | 23 | lang/basis.os.process_atexit.sml lang/basis.toplevel_aliases.sml lang/dec.datatype.poly_astra-case-order.sml lang/dec.datatype.poly_astra-list-precedence.sml lang/dec.fun.clauses_astra-closure-transitive.sml lang/dec.fun.clauses_astra-fn-multiple-clauses.sml lang/dec.fun.clauses_astra-function-clause-capture.sml lang/dec.fun.clauses_astra-function-clause-warnings.sml lang/dec.fun_curried.sml lang/dec.valrec_patterns.sml lang/exp.fn_astra-closure-shadow.sml lang/exp.fn_astra-value-restriction-later-use.sml lang/exp.fn_lambda.sml lang/exp.if_nested.sml lang/exp.infix_astra-arithmetic.sml lang/exp.record.select_hash.sml lang/pat.const_literals.sml lang/rt.closure_tuple-con-numbers.sml lang/rt.closure_tuple-con.sml lang/rt.deeprec_closure.sml lang/rt.equality_deep-worklist.sml lang/rt.equality_work-limit.sml lang/rt.exn.uncaught_astra-match-curried.sml |
| inf | inf | inf | inf | 729 | 729 | 729 | 729 | 1 | 18 | lang/basis.date_local_before_1970.sml lang/basis.posix_process.sml lang/dec.datatype.poly_astra-list-types.sml lang/dec.datatype.poly_tree.sml lang/dec.fun.clauses_astra-constructor-functions.sml lang/dec.fun.clauses_astra-function-clause-nesting.sml lang/dec.fun.clauses_astra-function-clause-patterns.sml lang/dec.fun.clauses_astra-function-clause-scope.sml lang/exp.boolops_shortcircuit.sml lang/exp.case_match.sml lang/exp.list_syntax.sml lang/exp.op_prefix.sml lang/exp.raise_types.sml lang/pat.con_datatype.sml lang/rt.restore_world.sml lang/rt.save_restore.sml lang/ty.overload.default_wordneg.sml lang/ty.tyvar.explicit_scoped.sml |
| inf | inf | inf | inf | 6561 | 6561 | 6561 | 6561 | 1 | 13 | lang/basis.binio_bytes.sml lang/basis.general_misc.sml lang/basis.option_ops.sml lang/basis.unix_pipes.sml lang/dec.datatype.poly_astra-datatype-equality.sml lang/exp.fn_astra-constructor-scope.sml lang/exp.record_fields.sml lang/pat.layered_as.sml lang/pat.record.flex_dots.sml lang/rt.gc_stress.sml lang/rt.save_restore_cross.sml lang/ty.exhaustive_clean.sml lang/ty.infer.letpoly_id.sml |
| inf | inf | inf | inf | many | many | many | many | 1 | 13 | lang/basis.array_ops.sml lang/basis.intinf_arith.sml lang/basis.os.filesys_files.sml lang/basis.real_stored.sml lang/basis.runtime.sml lang/basis.socket_loopback.sml lang/basis.textio.files_roundtrip.sml lang/basis.word64_ops.sml lang/rt.fork_image.sml lang/rt.gc_dead-registers.sml lang/rt.int64_homes.sml lang/rt.int64_overflow.sml errors/err.ty_astra-inference-limit.sml |
| inf | inf | inf | inf | 19683 | 19683 | 19683 | 19683 | 1 | 10 | lang/basis.os.io_poll.sml lang/basis.time_arithmetic.sml lang/dec.datatype.poly_astra-datatype-types.sml lang/dec.exception_decl.sml lang/exp.handle_rules.sml lang/exp.infix_precedence.sml lang/lex.int64_literals.sml lang/pat.ref_deref.sml lang/rt.overflow_checked.sml lang/ty.record.flex_program.sml |
| inf | inf | inf | inf | 2187 | 2187 | 2187 | 2187 | 1 | 10 | lang/basis.inet6sock.sml lang/basis.listpair_ops.sml lang/basis.real_ops.sml lang/basis.textio_std.sml lang/dec.datatype.poly_astra-lists.sml lang/dec.fun.clauses_astra-refutable-functions.sml lang/dec.fun.infix_defs.sml lang/dec.val_simple.sml lang/exp.while_loop.sml lang/rt.equality_structural.sml |
| inf | inf | inf | inf | 531441 | 531441 | 531441 | 531441 | 1 | 7 | lang/basis.inetsock_addresses.sml lang/basis.list_ops.sml lang/basis.posix_seek.sml lang/basis.timer_elapsed.sml lang/basis.vector_ops.sml lang/ty.exhaustive_warnings.sml lang/ty.overload.literal_real32.sml |
| inf | inf | inf | inf | 59049 | 59049 | 59049 | 59049 | 1 | 7 | lang/basis.string_ops.sml lang/dec.infix_directives.sml lang/exp.app_order.sml lang/rt.closure_capture.sml lang/rt.gc_astra-gc-roots.sml lang/rt.trace_frames.sml lang/ty.overload.default_int.sml |
| 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 5 | errors/err.let_exp_dec.sml errors/err.let_functor.sml errors/err.let_structure.sml errors/err.pat_astra-constructor-parenthesized-head.sml errors/err.syntax_missing_end.sml |
| inf | inf | inf | inf | 4 | 4 | 4 | 4 | 1 | 4 | lang/mod.strdec.local_basic.sml errors/err.ascription_hidden.sml errors/err.eqtype_opaque.sml errors/err.opaque_abstract.sml |
| inf | inf | inf | inf | 1594323 | 1594323 | 1594323 | 1594323 | 1 | 3 | lang/basis.date_calendar.sml lang/basis.os.path_rules.sml lang/ty.overload.literal_intinf.sml |
| Rune-extension | (_prim | or | _overload) |  |  |  |  |  | 2 | errors/err.overload_noprim.sml errors/err.prim_forbidden.sml |
| inf | inf | inf | inf | 16 | 16 | 16 | 16 | 1 | 2 | lang/mod.functor.nested_apply.sml lang/mod.strdec.and_basic.sml |
| inf | inf | inf | inf | 177147 | 177147 | 177147 | 177147 | 1 | 2 | lang/dec.datatype.poly_astra-list-polymorphism.sml lang/ty.tyvar.explicit_scoping.sml |
| inf | inf | inf | inf | 2 | 2 | 2 | 2 | 1 | 2 | lang/mod.let_basic.sml errors/err.functor_generative_types.sml |
| inf | inf | inf | inf | 24 | 24 | 8 | 8 | 1 | 2 | lang/mod.sharing.structure_basic.sml lang/mod.sharing_types.sml |
| inf | inf | inf | inf | 972 | 972 | 972 | 972 | 1 | 2 | lang/basis.windows_codes.sml lang/dec.datatype.repl_alias.sml |
| inf | inf | inf | inf | 1024 | 1024 | 1024 | 512 | 1 | 1 | lang/mod.include_basic.sml |
| inf | inf | inf | inf | 11 | 11 | 11 | 11 | 1 | 1 | lang/dec.local_scoping.sml |
| inf | inf | inf | inf | 1119744 | 1119744 | 1119744 | 1119744 | 1 | 1 | lang/mod.spec_kinds.sml |
| inf | inf | inf | inf | 12288 | 12288 | 12288 | 12288 | 1 | 1 | lang/mod.functor_basic.sml |
| inf | inf | inf | inf | 128 | 128 | 128 | 128 | 1 | 1 | lang/mod.functor.result_ascription.sml |
| inf | inf | inf | inf | 129140163 | 129140163 | 129140163 | 129140163 | 1 | 1 | lang/basis.posix_files.sml |
| inf | inf | inf | inf | 14348907 | 14348907 | 14348907 | 14348907 | 1 | 1 | lang/basis.int64_ops.sml |
| inf | inf | inf | inf | 1458 | 1458 | 1458 | 729 | 1 | 1 | lang/dec.type_abbrev.sml |
| inf | inf | inf | inf | 1536 | 1536 | 1536 | 768 | 1 | 1 | lang/mod.signature_basic.sml |
| inf | inf | inf | inf | 18 | 18 | 18 | 18 | 1 | 1 | lang/basis.posix_fork.sml |
| inf | inf | inf | inf | 18432 | 18432 | 18432 | 18432 | 1 | 1 | lang/mod.ascription_transparent.sml |
| inf | inf | inf | inf | 216 | 216 | 216 | 216 | 1 | 1 | lang/dec.open_structure.sml |
| inf | inf | inf | inf | 2304 | 2304 | 2304 | 2304 | 1 | 1 | lang/dec.structure_namespace.sml |
| inf | inf | inf | inf | 3 | 3 | 1 | 1 | 1 | 1 | errors/err.sharing_rigid.sml |
| inf | inf | inf | inf | 43046721 | 43046721 | 43046721 | 43046721 | 1 | 1 | lang/rt.trace_inlined.sml |
| inf | inf | inf | inf | 4374 | 4374 | 4374 | 2187 | 1 | 1 | lang/ty.abbrev_expand.sml |
| inf | inf | inf | inf | 4782969 | 4782969 | 4782969 | 4782969 | 1 | 1 | lang/ty.overload.literal_wide.sml |
| inf | inf | inf | inf | 486 | 486 | 486 | 243 | 1 | 1 | lang/ty.annot_constraint.sml |
| inf | inf | inf | inf | 54 | 54 | 54 | 27 | 1 | 1 | lang/dec.datatype.withtype_env.sml |
| inf | inf | inf | inf | 576 | 576 | 576 | 576 | 1 | 1 | lang/mod.functor.generative_exn.sml |
| inf | inf | inf | inf | 6144 | 6144 | 6144 | 6144 | 1 | 1 | lang/mod.ascription.opaque_basic.sml |
| inf | inf | inf | inf | 629856 | 629856 | 629856 | 314928 | 1 | 1 | lang/ty.eqtype_basic.sml |
| inf | inf | inf | inf | 64 | 64 | 64 | 64 | 1 | 1 | lang/mod.wheretype_basic.sml |
| inf | inf | inf | inf | 91 | 91 | 91 | 91 | 1 | 1 | lang/ty.infer.valuerestriction_mono.sml |
| errors/err.unterminated_string.sml: | unterminated | string | literal |  |  |  |  |  | 1 | errors/err.unterminated_string.sml |

Not in the table: `errors/err.unterminated_comment.sml` and
`errors/err.unterminated_string.sml` (the lexer rejects them, as it
should), `errors/err.prim_forbidden.sml` and `errors/err.overload_noprim.sml`
(not applicable: Rune's `_prim`/`_overload`).

**No parse (the row of zeros, 5 programs):** `err.let_exp_dec.sml` (an
expression where a `dec` is required, stops at `print`),
`err.let_functor.sml` and `err.let_structure.sml` (a `functor`, a
`structure` inside `struct`/`let`), `err.pat_astra-constructor-parenthesized-head.sml`
(`val (C) x = ...`: `pat ::= <op>longvid atpat` wants an identifier, not a
parenthesised one; Rune rejects it too) and `err.syntax_missing_end.sml`.
All five are tests that expect a syntax error; the book's grammar rejects
them where Rune does. The driver prints the token at which the chart
stopped (`no-parse-at`).

**Still ambiguous after all filters: none.** Every one of the 329 parsed
programs ends with exactly one tree; `counts.txt` contains no `differ at`
line (`grep -c 'differ at'` gives 0).

## The known ambiguities (A2-definition.md section 4.3)

The eighteen rows of the research report's table (the roadmap says
seventeen; the report lists eighteen). "Programs" is the number of the 329
parsed programs whose final derivation contains the pattern (the
`exhibits` column, detectors A2 to A18 in `main.sml`; for row 1 it is the
number of programs with `raw = inf`); "removed by" names the filter whose
leave-one-out column rises on those programs, where there is one.

| # | ambiguity | resolved by | programs | note |
|---|---|---|---|---|
| 1 | empty `dec` and `dec1 ⟨;⟩ dec2` give infinitely many trees (also `strdec`, `spec`, `topdec`) | F-seq | 329 of 329 (every parsed program is `inf` raw, and stays so under F-fixity, F-prec and F-longest) | the cycle is detected, not counted; also through `topdec ::= strdec ⟨topdec⟩` with an empty trailing `strdec` |
| 2 | `dec1 dec2 dec3` associates two ways | F-seq (left) | 12 (a core sequence of three or more members inside `let`, `local`, `abstype`) | |
| 3 | the same for `strdec` and `spec` sequences | F-seq | 26 (a `strdec` or `spec` sequence inside `struct` or `sig`) | |
| 4 | `dec1 dec2` at structure level: one `dec` (rule 56 once) or `strdec1 strdec2` (rule 60); different overloading contexts | F-level | 20 (adjacent core declarations inside `struct`); and 258 at top level together with row 7 | the empty body `struct end` has the same two readings (`strdec.empty` or `strdec ::= dec` over the empty `dec`) |
| 5 | `local dec in dec end` as `dec` or as `strdec` | F-level (strdec, as HaMLet and Rune) | 2 (`dec.local_scoping`, `ty.infer.valuerestriction_mono`) | |
| 6 | sharing scope: `type t type u sharing type t = u` covers both, one or neither | F-sharing (Rossberg's rule) | 3 (`mod.sharing.structure_basic`, `mod.sharing_types`, `err.sharing_rigid`); each has exactly Rossberg's three readings per sharing spec (24 = 3 x 8, 3) | |
| 7 | `strdec1 strdec2` is a `topdec` via `strdec` or via `strdec1 topdec2` (rule 87 once or twice) | F-level (each `strdec` its own `topdec`, as HaMLet and Rune) | 258 (every program with two top-level declarations); 3^k trees after the book's rules, up to 129,140,163 = 3^17 (`basis.posix_files`) and `many` for 13 programs | the dominant ambiguity by count |
| 8 | `dec1; dec2;` at program level reduces to `dec` first and evades Figure 8's restriction | F-topsemi (the restriction itself) and F-level | 0 (no test separates top-level declarations with `;`; 1 file ends in one) | F-topsemi's leave-one-out column changes no program: F-level subsumes it here |
| 9 | `fun f x = case e1 of z => e2 \| f y = e3` needs unbounded lookahead | no filter: it is not an ambiguity, a general parser gives one tree (the `case` cannot absorb `f y = e3`) | 0 (no test writes it; no compiler accepts it) | the parser experiment answers Rossberg's major: it is LALR's problem, not the grammar's |
| 10 | `where type ... and type ...` is LALR(2) | no filter: one tree | 1 (`mod.wheretype_basic`) | |
| 11 | `a andalso if b then c else d orelse e` has no parse under the precedence note read strictly | F-longest, reading the prefix form as extending as far right as possible (the yacc reading of HaMLet and SML/NJ) | 1 (`exp.if_astra-boolean-precedence`); the probe `val r = a andalso if b then c else d orelse e` has 3 trees without F-longest, 1 with | |
| 12 | no `infpat`/`apppat`: `x : t ++ y` and layered patterns beside infix ones | F-longest's pattern prunes (Figure 22's order: infix above typed above layered) | 1 (`pat.layered_as`: `l as x :: xs`, 2 trees without the prune); 0 with the typed form | |
| 13 | `fvalbind`'s infix clauses are only in a note | the grammar (the note's two forms as productions) | 2 (`dec.fun.infix_defs`, `dec.infix_directives`) | |
| 14 | `fvalbind` requires the same `⟨: ty⟩` in every clause | the grammar (per clause, Rossberg) | 0 (no multi-clause function annotates a clause) | |
| 15 | derived forms mix atomic and non-atomic classes | not a parsing matter (`case` is an `exp`, its equivalent an application) | 65 programs use `case` | |
| 16 | layered pattern `vid ⟨: ty⟩ as pat` beside the pattern row `vid ⟨: ty⟩ ⟨as pat⟩` | no filter: the two never accept the same text (the row is inside `{ }`) | 4 programs use a layered pattern | |
| 17 | `op` is vague for `conbind`/`exbind` | the grammar (`⟨op⟩` optional, as HaMLet) | 0 | |
| 18 | `exp ;` is `val it = exp` at top level only | the grammar (Figure 18's program row) | 2 (`dec.toplevelexp_it`, `dec.toplevelexp_seq`) | |

Not in that table, found by the experiment:

- **Fixity** (Section 2.6, not an ambiguity of the grammar but of the
  grammar without its environment): with every identifier an operator,
  257 programs have more than one tree, up to `many` for 23 of them (an
  application `f a b` is also `a` applied infix); F-fixity removes them.
- **Precedence** (Section 2.6 over Figure 20's flat `infexp`): 149
  programs, Catalan growth, up to 871,274,880 trees for
  `basis.string_ops` and `many` for 10; F-prec removes them. HaMLet and
  Rune resolve both after or during parsing, as D5 proposes for M6.
- **The precedence note of Appendix B** (F-longest's other cases): 33
  programs, up to 429 trees (`exp.infix_astra-comparison`: `if`/`andalso`/
  typed chains) and 16 for a type `int * int -> bool * int list`.
- **Two productions for one text** (F-derived): `( ty )` as a one-element
  `tyseq` of the xseq convention or a parenthesised type, 6 programs
  (`('a binding) list`, `(int * int) list`); `include sigid` as Figure 19's
  derived form with n = 1 or as `include sigexp`, 1 program
  (`mod.include_basic`). The book does not list either.
- **The trailing empty topdec**: `topdec ::= strdec ⟨topdec⟩` with the
  optional `topdec` an empty `strdec` doubles every program; F-seq's
  empty-span rule covers it.
- **`=` as an operator**: a transcription trap rather than an ambiguity:
  Section 2.4 makes `=` both a reserved word and a `vid`; a terminal class
  that tests reserved words first rejects 93 programs (`n = 0`).

## Recommendation for M6

Earley with named filters, as D5 proposes. The deciding numbers: the
book's grammar as written gives infinitely many trees for all 329 parsed
programs and, with only the book's own conventions and Rossberg's sharing
rule applied, leaves 258 of them with 3^k trees (k the number of adjacent
top-level declarations, 3^17 for `basis.posix_files`, beyond 10^9 for
13); one further reading, F-level, which HaMLet and Rune share, brings
every program to exactly one tree, and the eight filters are about 90
lines of data over the unchanged grammar (`grammar.sml`, `filters` and its
helpers). The cost is small: one all-filters parse
of the whole suite takes 1.33 s and 346 MB, the largest program (6,601
tokens) 0.68 s, with a 269-line parser that has no Leo optimisation and
no packed forest; the raw grammar's Catalan charts (3.70 s, 1 GB) are the
cost of measuring, not of parsing, since the chart-level prunes of
F-seq/F-fixity keep them away. GLL would buy an SPPF and better
asymptotics for the same counts, but the oracle's programs are short and
nothing here needs the asymptotics, while its disambiguation would have
to be written over the forest; derivatives are an order of magnitude
slower in every published implementation. The one open point for M6's
design is that fixity must be resolved over the flat `infexp` (F-fixity
needs the environment at each token, which the scoped parser of M6 has
and this experiment approximates), and that the three readings M6 must
declare beyond the book are exactly F-level, F-sharing and F-derived.

## Open points and approximations

- F-fixity ignores the scope of directives (end of `let`, `local`,
  `struct`, `sig`); exact on these 338 programs, not in general.
- `andalso`/`orelse` are made right-associative (HaMLet); the book marks
  neither.
- The `⟨: ty⟩` of a function clause is per clause; the book's figure asks
  for the same annotation in every clause.
- The `and type` and `type ... = ty and ...` derived forms are single
  productions, so their derived-versus-base overlap (n = 1) is not
  measured; `include sigid` and `( ty )` are.
- A file gets a virtual final `;`; a file with top-level `;` between
  declarations (none in the suite) would exercise F-topsemi, which here
  changes no count because F-level subsumes it.
- The detectors for rows 2 to 18 are patterns over the final tree, so they
  count programs that contain the construct; the leave-one-out columns
  count programs whose tree count changes, and the two agree where both
  apply (rows 5, 6, 7, 11, 12).
- `err.pat_astra-constructor-parenthesized-head.sml` is rejected by the
  book's grammar as by Rune; if the spec were to accept `(C) x`, that is a
  reading to declare.
- `topdec` sequences and the leave-one-out columns for F-seq are `inf`
  for every program, so F-seq's own contribution beyond "finite" is not
  separable by count; the probe `val x = 1 val y = 2` gives exactly 3
  under F-seq alone and 1 with F-level.

## Makefile target (not added; the owner adds it)

    # The parser experiment of D5 (tools/spec-parse/REPORT.md): MLton only,
    # not built by `make` nor run by `make check`.
    SOURCES_SPEC_PARSE := src/util/scon.sml src/util/ordmap.sml src/util/inttable.sml src/util/source.sml src/util/error.sml src/util/pass.sml src/frontend/token.sml src/frontend/lexer.sml tools/spec-parse/grammar.sml tools/spec-parse/earley.sml tools/spec-parse/main.sml
    tools/spec-parse/spec-parse: tools/spec-parse/spec-parse.mlb $(SOURCES_SPEC_PARSE)
    	MLTON=$(MLTON) sh tools/spec-parse/build.sh
    spec-parse: tools/spec-parse/spec-parse
    	sh tools/spec-parse/run-all.sh
    .PHONY: spec-parse
