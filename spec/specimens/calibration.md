# calibration.md: the H1 calibration engine's numbers (M1)

The calibration prototype of the roadmap (`docs/plans/specification.md`,
*The calibration prototype*, milestone M1) was `tools/spec-cal`: a throwaway
engine in Standard ML that loaded the draft surface `N-H1-proto.rs` (the
nucleus N of the Definition with the additions the test programs needed,
1,056 lines, 126 rule texts expanded to 167 instances) and ran the static and
dynamic semantics as rules, by depth-first search with first-order
unification, on 20 programs of `tests/lang` and 4 of `tests/errors`, parsing
them with Rune's front end. M4 deleted it, as the roadmap says it would, once
`runespec` (`src/spec`, `bin/runespec`) ran the whole Core; its 24 programs
are the ones `scripts/check-spec-cross.sh` runs on every build of `runespec`.
This page keeps its numbers, which `research/PROTO-report.md` section 5 also
reports; the engine itself is in the history (`git log -- tools/spec-cal`).

## The table (`tools/spec-cal/RESULTS.md`, 2026-10-08)

Binary: runespec-cal built by MLton 20210117 (20.4 s wall). The node, depth,
attempt, unification, rule and builtin counts are deterministic and equal
those of the prototype's run (`research/PROTO-report.md`, section 5,
`logs/PROTO-run4.log`). The wall times (`wall=`, and the `ms-load`,
`ms-prelude`, `ms-total` timer readings inside the program) are one run on a
shared machine; they order the programs and nothing finer.

Summary: 17 of 20 language programs PASS (stdout equals `.expected`); the 3
FAILs are declared outside the fragment N (signature declarations, rules 66
and 88, and opaque ascription, rule 53); 4 of 4 error programs PASS, that
is, are rejected with an `error:` line.

    program                              result detail
    dec.val_simple                       PASS   wall=34ms lines=8 static-nodes=131 static-depth=15 dyn-nodes=131 dyn-depth=15 static-attempts=713 dyn-attempts=1045 unifications=10013 rules=167 builtins=28 ms-load=17.9 ms-prelude=23.4 ms-total=28.5
    dec.valrec_fn                        PASS   wall=44ms lines=4 static-nodes=164 static-depth=24 dyn-nodes=842 dyn-depth=109 static-attempts=846 dyn-attempts=6283 unifications=26840 rules=167 builtins=28 ms-load=15.2 ms-prelude=22.3 ms-total=39.4
    dec.fun_curried                      PASS   wall=31ms lines=5 static-nodes=117 static-depth=15 dyn-nodes=131 dyn-depth=23 static-attempts=610 dyn-attempts=1035 unifications=9787 rules=167 builtins=28 ms-load=16.1 ms-prelude=21.7 ms-total=26.2
    dec.datatype.poly_tree               PASS   wall=49ms lines=7 static-nodes=294 static-depth=29 dyn-nodes=684 dyn-depth=53 static-attempts=1495 dyn-attempts=5080 unifications=26329 rules=167 builtins=28 ms-load=15.7 ms-prelude=23.0 ms-total=44.5
    dec.exception_decl                   PASS   wall=36ms lines=10 static-nodes=301 static-depth=28 dyn-nodes=352 dyn-depth=36 static-attempts=1544 dyn-attempts=3103 unifications=19333 rules=167 builtins=28 ms-load=14.7 ms-prelude=19.9 ms-total=30.3
    exp.case_match                       PASS   wall=38ms lines=12 static-nodes=414 static-depth=31 dyn-nodes=460 dyn-depth=37 static-attempts=2119 dyn-attempts=3512 unifications=22562 rules=167 builtins=28 ms-load=14.8 ms-prelude=21.8 ms-total=32.7
    exp.handle_rules                     PASS   wall=604ms lines=10 static-nodes=392 static-depth=32 dyn-nodes=373 dyn-depth=36 static-attempts=2028 dyn-attempts=205642 unifications=649061 rules=167 builtins=28 ms-load=15.3 ms-prelude=20.4 ms-total=583.1
    exp.let_scoping                      PASS   wall=31ms lines=13 static-nodes=175 static-depth=18 dyn-nodes=175 dyn-depth=16 static-attempts=962 dyn-attempts=1408 unifications=11757 rules=167 builtins=28 ms-load=15.1 ms-prelude=20.5 ms-total=26.5
    pat.ref_deref                        PASS   wall=39ms lines=10 static-nodes=178 static-depth=16 dyn-nodes=178 dyn-depth=18 static-attempts=964 dyn-attempts=1508 unifications=12367 rules=167 builtins=28 ms-load=20.6 ms-prelude=27.5 ms-total=33.9
    ty.infer.letpoly_id                  PASS   wall=40ms lines=9 static-nodes=347 static-depth=26 dyn-nodes=653 dyn-depth=48 static-attempts=1810 dyn-attempts=4953 unifications=26335 rules=167 builtins=28 ms-load=14.6 ms-prelude=19.9 ms-total=35.2
    ty.infer.valuerestriction_mono       PASS   wall=41ms lines=14 static-nodes=113 static-depth=14 dyn-nodes=131 dyn-depth=14 static-attempts=627 dyn-attempts=1083 unifications=10029 rules=167 builtins=28 ms-load=21.8 ms-prelude=27.0 ms-total=33.8
    ty.tyvar.explicit_scoped             PASS   wall=34ms lines=7 static-nodes=244 static-depth=25 dyn-nodes=240 dyn-depth=24 static-attempts=1251 dyn-attempts=1844 unifications=14267 rules=167 builtins=28 ms-load=15.1 ms-prelude=20.5 ms-total=28.9
    ty.overload.default_int              PASS   wall=36ms lines=11 static-nodes=430 static-depth=31 dyn-nodes=430 dyn-depth=31 static-attempts=2287 dyn-attempts=3470 unifications=21611 rules=167 builtins=28 ms-load=14.8 ms-prelude=20.0 ms-total=30.6
    ty.record.flex_program               PASS   wall=41ms lines=12 static-nodes=196 static-depth=19 dyn-nodes=223 dyn-depth=19 static-attempts=1014 dyn-attempts=1698 unifications=13087 rules=167 builtins=28 ms-load=19.4 ms-prelude=26.5 ms-total=35.9
    ty.exhaustive_warnings               PASS   wall=42ms lines=14 static-nodes=418 static-depth=25 dyn-nodes=332 dyn-depth=28 static-attempts=2137 dyn-attempts=2571 unifications=19581 rules=167 builtins=28 ms-load=18.0 ms-prelude=23.6 ms-total=36.7
    mod.functor.generative_exn           PASS   wall=35ms lines=6 static-nodes=105 static-depth=14 dyn-nodes=104 dyn-depth=12 static-attempts=523 dyn-attempts=798 unifications=8983 rules=167 builtins=28 ms-load=18.0 ms-prelude=26.1 ms-total=29.6
    mod.functor_basic                    FAIL   wall=26ms lines=18  outside the fragment: signature declaration (rule 66/88, not in N)
    mod.wheretype_basic                  FAIL   wall=30ms lines=8  outside the fragment: signature declaration (rule 66/88, not in N)
    mod.ascription.opaque_basic          FAIL   wall=29ms lines=9  outside the fragment: opaque ascription :> (rule 53, not in N)
    dec.toplevelexp_it                   PASS   wall=28ms lines=4 static-nodes=62 static-depth=16 dyn-nodes=62 dyn-depth=16 static-attempts=336 dyn-attempts=493 unifications=7297 rules=167 builtins=28 ms-load=15.0 ms-prelude=20.6 ms-total=22.9
    err.toplevel_tyvar                   PASS   wall=25ms static-nodes=8 static-depth=5 dyn-nodes=0 dyn-depth=0 static-attempts=0 dyn-attempts=0 unifications=4060 rules=167 builtins=28 ms-load=14.8 ms-prelude=19.4 ms-total=19.7 error: the declaration contains a type variable that cannot be generalised (rule 87: tyvars B'' = {}): '3651
    err.toplevel_tyvar_fn                PASS   wall=26ms static-nodes=20 static-depth=9 dyn-nodes=0 dyn-depth=0 static-attempts=0 dyn-attempts=0 unifications=4210 rules=167 builtins=28 ms-load=15.8 ms-prelude=20.2 ms-total=20.8 error: the declaration contains a type variable that cannot be generalised (rule 87: tyvars B'' = {}): '3787
    err.tyvar_rescoped                   PASS   wall=25ms static-nodes=0 static-depth=0 dyn-nodes=0 dyn-depth=0 static-attempts=116 dyn-attempts=0 unifications=4246 rules=167 builtins=28 ms-load=15.4 ms-prelude=20.2 ms-total=20.6 error: elaboration failed: val 'a rec f = fn x : 'a => let val 'a y : 'a = x in y end
    err.functor_generative_types         PASS   wall=29ms static-nodes=26 static-depth=9 dyn-nodes=0 dyn-depth=0 static-attempts=180 dyn-attempts=0 unifications=4533 rules=167 builtins=28 ms-load=18.8 ms-prelude=23.2 ms-total=23.8 error: elaboration failed: val z = = {1 = A.D 1, 2 = B.D 1}

## The engine's size (`tools/spec-cal/README.md`)

| file | lines | what |
|---|---|---|
| `term.sml` | 176 | the book's objects as first-order terms; maps as sorted association lists; fresh-name counters; printing |
| `unify.sml` | 212 | unification with a trail, occurs check on type sorts only, sorted variables, overloading classes, row unification |
| `rules.sml` | 70 | the rule language as data |
| `rsparse.sml` | 949 | the parser of `N-H1-proto.rs` (sections, grammar, judgements, rules, options, execution table) and the mode analysis |
| `builtins.sml` | 415 | the book's operations (`define ... builtin` and the uninterpreted `where`s): 28 entries |
| `modules.sml` | 85 | signature matching, functor instantiation, the rule-17 agreement on type names |
| `pretty.sml` | 85 | SML-like printing of phrase terms |
| `engine.sml` | 364 | depth-first search with premise-prefix sharing; the state and exception conventions; delayed checks; recursive premises; families; fresh names |
| `deriv.sml` | 15 | derivation printing |
| `fromast.sml` | 324 | Rune's AST to phrase terms; the derived forms, the scoping of explicit type variables, the reduced syntax |
| `basis.sml` | 153 | the initial basis slice; 22 `APPLY` primitives; the prelude |
| `latex.sml` | 67 | rules in the book's macros |
| `main.sml` | 161 | the top-level loop (rules 87 to 89 and 184 to 189), defaulting, timing, counters |
| `run.sml`, `runnj.sml` | 10 | the entry points (MLton and Rune; SML/NJ) |
| engine total | 3,086 | |
| `N-H1-proto.rs` | 1,056 | the spec copy; every change from `specimens/N-H1.rs` carried a `PROTO:` note |

The builds it had: MLton (20 s), Rune itself (1.5 s; the binary ran on
`bin/runevm` four to five times slower than MLton's) and SML/NJ (4 s with
110.79 once CM's binfiles existed). The sources followed the portability rules
of `docs/building.md` (top-level structures only, no `IntInf` literals, no
assumption on the width of `int`, with words wrapping at 2^28, and the Basis
subset Rune provides); the counts were the same whichever compiler built the
engine. The seven library functions it elaborated as SML source at start-up
(`not`, `ignore`, `!`, `length`, `map`, `hd`, `foldl`) grew into
`spec/sml97/prelude.sml`.
