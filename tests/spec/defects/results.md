# The defects corpus: results

Written by `sh tests/spec/defects/run.sh` on 2026-10-10 at commit f03e6f55;
runespec `bin/runespec-mlton` over `spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs ` (sml97) and the same with `spec/rune/rune.rs ` (+rune);
Rune `bin/rune-stack` and `bin/runevm-stack`; HaMLet `/home/ruud/.local/rune-hosts/hamlet-2.0.1/bin/hamlet` through `tests/spec/oracle-hamlet.sh`.
The verdicts are as `run.sh` defines them; README.md reads the table.

| Program | Item | Book | Fix | Rune | HaMLet | runespec sml97 | runespec +rune |
|---|---|---|---|---|---|---|---|
| major_fun_case_lookahead | Appendix B (major) | prints:2 | reject(syntax) | reject(syntax) | reject(syntax) | reject(syntax) | reject(syntax) |
| major_overloading_division | Appendix E (major) | ambiguous(prints:ok/reject(type-mismatch)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and | Appendix A, Figure 19 (major) | prints:ok | reject(syntax) | prints:ok | prints:ok | prints:ok | prints:ok |
| major_wheretype_and_sigbind | Appendix A, Figure 19 (major) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_abstype_eq_backdoor | Section 4.9 (minor) | prints:true | reject(equality-type) | prints:true | prints:true | prints:true | prints:true |
| minor_abstype_principal | Section 4.9 (minor) | prints:true | reject(equality-type) | reject(equality-type) | reject(type-mismatch) | reject(equality-type) | reject(equality-type) |
| minor_cr_formatting | Section 2.5 (minor) | reject(lexical) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_datbind_free_tyvar | Section 2.9 (minor) | prints:unsound | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar) | reject(unbound-tyvar)+prints:unsound | reject(unbound-tyvar) |
| minor_flexrecord_context | Section 4.11, item 1 (minor) | prints:1 | reject(flex-record) | prints:1 | reject(flex-record) | reject(flex-record) | reject(flex-record) |
| minor_functor_principal | Section 5.7 (minor) | prints:3 | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(type-mismatch) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_fvalbind_annotations | Appendix A, Figure 17 (minor) | reject(syntax) | prints:5 | prints:5 | prints:5 | prints:5 | prints:5 |
| minor_fvalbind_infix_clause | Appendix B, Figure 21 (minor) | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 | prints:6 |
| minor_g8_undetermined_later | Appendix G.8 (minor) | prints:true | prints:true | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) |
| minor_infix_after_failure | Section 8 (minor) | ambiguous(reject(overload)+prints:12/reject(overload)) | reject(overload)+prints:12 | reject(overload) | reject(type-mismatch) | reject(overload)+prints:12 | reject(overload) |
| minor_initial_state_exnames | Appendix D (minor) | nondeterministic(prints:ok/prints:E-caught-Match) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_local_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok |
| minor_nonexpansive_refutable | Section 4.8 (minor) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_op_conbind | Section 2.6 (minor) | ambiguous(reject(syntax)/prints:3) | prints:3 | prints:3 | prints:3 | prints:3 | prints:3 |
| minor_overload_context_bound | Appendix E (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch) | reject(type-mismatch)+prints:ok | reject(type-mismatch) |
| minor_pattern_typed_infix | Appendix B, Figure 22 (minor) | prints:3 | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) | reject(unbound-identifier) |
| minor_precedence_if_orelse | Appendix B (minor) | reject(syntax) | prints:true | prints:true | prints:true | prints:true | prints:true |
| minor_program_semicolon | Section 8 (minor) | ambiguous(reject(overload)+prints:one/reject(overload)) | reject(overload)+prints:one | reject(overload) | reject(type-mismatch) | reject(overload)+prints:one | reject(overload)+prints:one |
| minor_realisation_arity_sharing | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity)+prints:ok | reject(type-arity) |
| minor_realisation_arity_wheretype | Section 5.7, rules 64 and 78 (minor) | ill-defined | reject(type-arity) | reject(type-arity) | reject(type-arity) | reject(type-arity)+prints:ok | reject(type-arity) |
| minor_sharing_scope | Section 3.4, Figure 7 (minor) | ambiguous(prints:ok/reject(unbound-identifier)) | prints:ok | prints:ok | prints:ok | prints:ok | prints:ok |
| minor_sig_typedef_and_scope | Appendix A, Figure 19 (minor) | reject(signature-mismatch) | prints:ok | reject(signature-mismatch) | reject(signature-mismatch) | reject(signature-mismatch)+prints:ok | reject(signature-mismatch) |
| minor_strdec_overload_context | Section 3.4, Figure 6 (minor) | ambiguous(prints:ok/reject(type-mismatch)) | reject(type-mismatch) | prints:ok | reject(type-mismatch) | prints:ok | prints:ok |
| minor_topdec_sequence_tyvars | Section 3.4, Figure 8 (minor) | ambiguous(prints:ok/reject(toplevel-free-tyvar)) | reject(toplevel-free-tyvar) | reject(unbound-tyvar) | prints:ok | reject(toplevel-free-tyvar)+prints:ok | reject(toplevel-free-tyvar) |
| minor_undetermined_toplevel | Section 5.7, rules 87 and 89 (minor) | prints:ok | prints:ok | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar) | reject(toplevel-free-tyvar)+prints:ok | reject(toplevel-free-tyvar) |
| minor_valrec_constructor | Section 4.10, rule 26 (minor) | raise(Bind) | prints:ok | prints:ok | raise(Bind) | raise(Bind)+prints:ok | prints:ok |
| minor_warnings_exception_alias | Section 4.11, item 2, reason 2 (minor) | prints:1+warn(redundant-match) | prints:1 | prints:1+warn(redundant-match) | prints:1 | prints:1 | prints:1 |
| minor_warnings_inconsistent_sig | Section 4.11, item 2, reason 1 (minor) | prints:ok | prints:ok | prints:ok+warn(nonexhaustive-match,redundant-match) | prints:ok | prints:ok | prints:ok |
| pedantic_replication_nondatatype | Section 4.10, rule 18 (pedantic) | prints:1 | reject(datatype-expected) | prints:1 | prints:1 | prints:1 | prints:1 |
| pedantic_rule187_extension | Section 8, rule 187 (pedantic) | prints:no | prints:no | prints:yes | prints:yes | reject(overload)+prints:yes | reject(overload) |
| pedantic_sig_replication_nondatatype | Section 5.7, rule 72 (pedantic) | prints:ok | reject(datatype-expected) | prints:ok | prints:ok | prints:ok | prints:ok |
| pedantic_valbind_status | Section 2.9 (pedantic) | prints:ok | prints:ok | prints:ok | prints:ok | reject(duplicate-variable)+prints:ok | reject(duplicate-variable) |
| typo_compare_result | Appendix E, Figure 27 (typo) | reject(type-mismatch) | prints:lt | prints:lt | prints:lt | prints:lt | prints:lt |
| typo_functor_closure | Section 7.3, rule 182 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |
| typo_topdec_result | Section 7.3, rules 184 to 186 (typo) | ill-defined | prints:2 | prints:2 | prints:2 | prints:2 | prints:2 |

defects: 39 programs, 33 as expected, 6 not, 78 s
