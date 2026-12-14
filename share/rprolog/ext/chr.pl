% Constraint Handling Rules (CHR omega_r) Runtime Library
% Matches every hook emitted by PlChr (lib/language/prolog/expand/chr.sml)
% and bridges to PlSolvers's trail-reversible CHR store in PlBuiltins.

:- module(chr, [
    chr_trace/0,
    chr_notrace/0,
    chr_leash/1,
    find_chr_constraint/1,
    chr_show_store/1,
    '$chr_store_add'/3,
    '$chr_store_kill'/1,
    '$chr_store_alive'/1,
    '$chr_store_lookup'/3,
    '$chr_store_get'/3,
    '$chr_attach_vars'/2,
    '$chr_guard'/2,
    '$chr_history_check_add'/2,
    '$chr_member_alive'/2,
    '$chr_show_store_keys'/2,
    op(1200, xfx, '@'),
    op(1190, xfx, pragma),
    op(1180, xfx, '<=>'),
    op(1180, xfx, '==>'),
    op(1150, fx, chr_constraint),
    op(1150, fx, chr_type),
    op(1150, fx, chr_option),
    op(1100, xfx, '\\'),
    op(500, yfx, '#')
]).

:- dynamic('$chr_key_id'/2).
:- dynamic('$chr_next_fid'/1).
:- dynamic('$chr_trace_flag'/1).
:- dynamic('$chr_leash_ports'/1).
:- multifile('$chr_activate'/3).

% ============================================================================
% Public CHR debugging & store introspection predicates
% ============================================================================

chr_trace :-
    retractall('$chr_trace_flag'(_)),
    asserta('$chr_trace_flag'(on)).

chr_notrace :-
    retractall('$chr_trace_flag'(_)),
    asserta('$chr_trace_flag'(off)).

chr_leash(Spec) :-
    '$chr_parse_leash'(Spec, Ports),
    retractall('$chr_leash_ports'(_)),
    asserta('$chr_leash_ports'(Ports)).

'$chr_parse_leash'(none, []) :- !.
'$chr_parse_leash'(off, []) :- !.
'$chr_parse_leash'(full, [call, exit, redo, fail, wake, insert, remove, try, apply]) :- !.
'$chr_parse_leash'(default, [call, exit, fail, wake, apply]) :- !.
'$chr_parse_leash'(Ports, Ports) :-
    '$chr_valid_ports'(Ports),
    !.
'$chr_parse_leash'(Other, _) :-
    throw(error(domain_error(chr_leash_spec, Other), 'chr_leash/1')).

'$chr_valid_ports'([]) :- !.
'$chr_valid_ports'([P|Ps]) :-
    '$chr_is_port'(P),
    '$chr_valid_ports'(Ps).

'$chr_is_port'(call).
'$chr_is_port'(exit).
'$chr_is_port'(redo).
'$chr_is_port'(fail).
'$chr_is_port'(wake).
'$chr_is_port'(insert).
'$chr_is_port'(remove).
'$chr_is_port'(try).
'$chr_is_port'(apply).

'$chr_log'(Port, Msg) :-
    (   clause('$chr_trace_flag'(on), _)
    ->  write('CHR '), write(Port), write(': '), writeq(Msg), nl
    ;   true
    ).

find_chr_constraint(Constraint) :-
    '$chr_all'(All),
    '$chr_scan_all_alive'(All, Constraint).

'$chr_scan_all_alive'([chr(Id, _Fid, [_Key, Term])|_], Constraint) :-
    '$chr_alive'(Id),
    Constraint = Term.
'$chr_scan_all_alive'([_|Rest], Constraint) :-
    '$chr_scan_all_alive'(Rest, Constraint).

chr_show_store(_Mod) :-
    '$chr_all'(All),
    '$chr_print_all_alive'(All).

'$chr_print_all_alive'([]).
'$chr_print_all_alive'([chr(Id, _Fid, [_Key, Term])|Rest]) :-
    (   '$chr_alive'(Id)
    ->  writeq(Term), nl
    ;   true
    ),
    '$chr_print_all_alive'(Rest).

% ============================================================================
% Store hooks emitted by PlChr (lib/language/prolog/expand/chr.sml)
% ============================================================================

'$chr_intern_key'(Key, Fid) :-
    (   clause('$chr_key_id'(Key, Existing), _)
    ->  Fid = Existing
    ;   (   retract('$chr_next_fid'(N))
        ->  true
        ;   N = 1
        ),
        N1 is N + 1,
        asserta('$chr_next_fid'(N1)),
        assertz('$chr_key_id'(Key, N)),
        Fid = N
    ).

'$chr_store_add'(Key, Term, IdOut) :-
    '$chr_intern_key'(Key, Fid),
    '$chr_add'(Fid, [Key, Term], IdOut),
    '$chr_log'(insert, Term).

'$chr_store_kill'(Id) :-
    (   Id == '$chr_none'
    ->  true
    ;   integer(Id),
        '$chr_kill'(Id)
    ->  '$chr_log'(remove, Id)
    ;   true
    ).

'$chr_store_alive'(Id) :-
    integer(Id),
    '$chr_alive'(Id).

% Returns [chr_entry(Id, Term), ...] matching Key (and unifiable with Template
% without binding any variables in Template).
'$chr_store_lookup'(Key, Template, Entries) :-
    (   clause('$chr_key_id'(Key, Fid), _)
    ->  '$chr_lookup'(Fid, RawList),
        '$chr_filter_entries'(RawList, Template, Entries)
    ;   Entries = []
    ).

'$chr_filter_entries'([], _Template, []).
'$chr_filter_entries'([chr(Id, [_Key, Term])|Rest], Template, Out) :-
    (   '$chr_alive'(Id),
        \+ \+ (Term = Template)
    ->  Out = [chr_entry(Id, Term)|More],
        '$chr_filter_entries'(Rest, Template, More)
    ;   '$chr_filter_entries'(Rest, Template, Out)
    ).

'$chr_store_get'(Id, Key, Term) :-
    integer(Id),
    '$chr_alive'(Id),
    '$chr_all'(All),
    '$chr_find_by_id'(All, Id, Key, Term).

'$chr_find_by_id'([chr(Id0, _Fid, [Key, Term])|Rest], Id, KeyOut, TermOut) :-
    (   Id0 == Id
    ->  KeyOut = Key,
        TermOut = Term
    ;   '$chr_find_by_id'(Rest, Id, KeyOut, TermOut)
    ).

'$chr_member_alive'([chr_entry(Id, Term)|_], Constraint) :-
    '$chr_store_alive'(Id),
    Constraint = Term.
'$chr_member_alive'([_|Rest], Constraint) :-
    '$chr_member_alive'(Rest, Constraint).

'$chr_show_store_keys'(_Mod, []).
'$chr_show_store_keys'(Mod, [Key|Keys]) :-
    '$chr_store_lookup'(Key, _, Entries),
    '$chr_print_entries'(Entries),
    '$chr_show_store_keys'(Mod, Keys).

'$chr_print_entries'([]).
'$chr_print_entries'([chr_entry(Id, Term)|Rest]) :-
    (   '$chr_store_alive'(Id)
    ->  writeq(Term), nl
    ;   true
    ),
    '$chr_print_entries'(Rest).

% ============================================================================
% Propagation history & guard entailment check
% ============================================================================

'$chr_history_check_add'(RuleId, Ids) :-
    '$chr_rule_to_atom'(RuleId, RuleAtom),
    '$chr_hist_check_add'(RuleAtom, Ids).

'$chr_rule_to_atom'(RuleId, RuleAtom) :-
    (   atom(RuleId)
    ->  RuleAtom = RuleId
    ;   integer(RuleId)
    ->  number_codes(RuleId, Cs),
        atom_codes(RuleAtom, [114, 95|Cs])
    ;   RuleId = '$chr_rule'(Name, Num),
        atom(Name),
        integer(Num)
    ->  atom_codes(Name, NCs),
        number_codes(Num, DCs),
        '$chr_append'(NCs, [95|DCs], FullCs),
        atom_codes(RuleAtom, FullCs)
    ;   RuleAtom = '$chr_rule_unknown'
    ).

% Verify GuardGoal succeeds without binding or aliasing any variable in HeadVars.
'$chr_guard'(HeadVars, GuardGoal) :-
    term_variables(HeadVars, VarsBefore),
    '$chr_list_len'(VarsBefore, 0, CountBefore),
    call(GuardGoal),
    '$chr_all_unbound'(VarsBefore),
    term_variables(VarsBefore, VarsAfter),
    '$chr_list_len'(VarsAfter, 0, CountAfter),
    CountBefore == CountAfter.

'$chr_all_unbound'([]).
'$chr_all_unbound'([V|Vs]) :-
    var(V),
    '$chr_all_unbound'(Vs).

'$chr_list_len'([], N, N).
'$chr_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$chr_list_len'(T, N1, N).

% ============================================================================
% Attributed-variable suspension & wakeup dispatcher (omega_r)
% ============================================================================

'$chr_attach_vars'(Term, Id) :-
    term_variables(Term, Vars),
    '$chr_attach_var_list'(Vars, Id).

'$chr_attach_var_list'([], _Id).
'$chr_attach_var_list'([V|Vs], Id) :-
    '$chr_attach_one'(V, Id),
    '$chr_attach_var_list'(Vs, Id).

'$chr_attach_one'(Var, Id) :-
    (   var(Var)
    ->  (   get_attr(Var, chr, Ids0)
        ->  (   '$chr_int_member'(Id, Ids0)
            ->  true
            ;   put_attr(Var, chr, [Id|Ids0])
            )
        ;   put_attr(Var, chr, [Id])
        )
    ;   true
    ).

attr_unify_hook(Ids, Value) :-
    '$chr_filter_alive_ids'(Ids, AliveIds),
    (   AliveIds == []
    ->  true
    ;   var(Value)
    ->  '$chr_merge_var_ids'(Value, AliveIds, AllToWake),
        '$chr_wake_ids'(AllToWake)
    ;   term_variables(Value, NewVars),
        '$chr_attach_ids_to_vars'(AliveIds, NewVars),
        '$chr_wake_ids'(AliveIds)
    ).

'$chr_filter_alive_ids'([], []).
'$chr_filter_alive_ids'([Id|Rest], Out) :-
    (   '$chr_store_alive'(Id)
    ->  Out = [Id|More],
        '$chr_filter_alive_ids'(Rest, More)
    ;   '$chr_filter_alive_ids'(Rest, Out)
    ).

'$chr_merge_var_ids'(Var, AliveIds, Merged) :-
    (   get_attr(Var, chr, Existing0)
    ->  '$chr_filter_alive_ids'(Existing0, Existing),
        '$chr_union_ids'(AliveIds, Existing, Merged)
    ;   Merged = AliveIds
    ),
    (   Merged == []
    ->  del_attr(Var, chr)
    ;   put_attr(Var, chr, Merged)
    ).

'$chr_union_ids'([], Ys, Ys).
'$chr_union_ids'([Id|Ids], Ys, Out) :-
    (   '$chr_int_member'(Id, Ys)
    ->  '$chr_union_ids'(Ids, Ys, Out)
    ;   Out = [Id|More],
        '$chr_union_ids'(Ids, Ys, More)
    ).

'$chr_attach_ids_to_vars'([], _Vars).
'$chr_attach_ids_to_vars'([Id|Ids], Vars) :-
    '$chr_attach_var_list'(Vars, Id),
    '$chr_attach_ids_to_vars'(Ids, Vars).

'$chr_wake_ids'([]).
'$chr_wake_ids'([Id|Ids]) :-
    (   '$chr_store_alive'(Id)
    ->  '$chr_log'(wake, Id),
        '$chr_reactivate_id'(Id)
    ;   true
    ),
    '$chr_wake_ids'(Ids).

'$chr_reactivate_id'(Id) :-
    (   '$chr_store_get'(Id, Key, Term)
    ->  (   catch(call('$chr_activate'(Key, Term, Id)), _E1, fail)
        ->  true
        ;   catch(call(user:chr_wakeup(Id)), _E2, true)
        )
    ;   true
    ).

attribute_goals(Var, G0, G) :-
    (   get_attr(Var, chr, Ids)
    ->  '$chr_attr_goals'(Ids, G0, G)
    ;   G0 = G
    ).

'$chr_attr_goals'([], G, G).
'$chr_attr_goals'([Id|Ids], G0, G) :-
    (   '$chr_store_get'(Id, _Key, Term)
    ->  G0 = [Term|G1],
        '$chr_attr_goals'(Ids, G1, G)
    ;   '$chr_attr_goals'(Ids, G0, G)
    ).

% ============================================================================
% Local list helpers
% ============================================================================

'$chr_int_member'(X, [H|T]) :-
    (   X == H
    ->  true
    ;   '$chr_int_member'(X, T)
    ).

'$chr_append'([], Ys, Ys).
'$chr_append'([X|Xs], Ys, [X|Zs]) :-
    '$chr_append'(Xs, Ys, Zs).
