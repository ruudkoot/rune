% SWI-Prolog 9.0.4 library(tables) Compatibility Module
% Exports all XSB/SWI table inspection, abolition, and WFS predicates.

:- module(tables, [
    abolish_all_tables/0,
    abolish_module_tables/1,
    abolish_table_call/1,
    abolish_table_call/2,
    abolish_table_pred/1,
    abolish_table_subgoals/2,
    get_call/3,
    get_calls/3,
    get_residual/2,
    get_returns/2,
    get_returns/3,
    get_returns_and_dls/3,
    get_returns_and_tvs/3,
    get_returns_for_call/2,
    tnot/1,
    tfindall/3
]).

:- use_module(library(tabling), [
    abolish_all_tables/0,
    abolish_module_tables/1,
    abolish_table_subgoals/1,
    current_table/2,
    tnot/1
]).

:- meta_predicate(abolish_table_call(:)).
:- meta_predicate(abolish_table_call(:, +)).
:- meta_predicate(abolish_table_pred(:)).
:- meta_predicate(abolish_table_subgoals(:, +)).
:- meta_predicate(get_call(:, -, -)).
:- meta_predicate(get_calls(:, -, -)).
:- meta_predicate(get_residual(:, -)).
:- meta_predicate(get_returns_and_dls(+, -, -)).
:- meta_predicate(get_returns_for_call(:, -)).
:- meta_predicate(tfindall(+, 0, -)).

% ============================================================================
% Table abolition predicates
% ============================================================================

abolish_table_call(Goal) :-
    '$tables_strip_mod'(Goal, user, Mod, RawGoal),
    abolish_table_subgoals(Mod:RawGoal).

abolish_table_call(Goal, _Options) :-
    '$tables_strip_mod'(Goal, user, Mod, RawGoal),
    abolish_table_subgoals(Mod:RawGoal).

abolish_table_subgoals(Goal, _Options) :-
    '$tables_strip_mod'(Goal, user, Mod, RawGoal),
    abolish_table_subgoals(Mod:RawGoal).

abolish_table_pred(Pred) :-
    '$tables_pred_pattern'(Pred, Pattern),
    '$tables_strip_mod'(Pattern, user, Mod, RawPat),
    abolish_table_subgoals(Mod:RawPat).

'$tables_pred_pattern'(M:(Name/Arity), M:Pat) :-
    !,
    functor(Pat, Name, Arity).
'$tables_pred_pattern'(Name/Arity, Pat) :-
    !,
    functor(Pat, Name, Arity).
'$tables_pred_pattern'(M:Head, M:Pat) :-
    callable(Head),
    !,
    functor(Head, Name, Arity),
    functor(Pat, Name, Arity).
'$tables_pred_pattern'(Head, Pat) :-
    callable(Head),
    !,
    functor(Head, Name, Arity),
    functor(Pat, Name, Arity).
'$tables_pred_pattern'(Other, _) :-
    throw(error(type_error(predicate_indicator, Other), 'abolish_table_pred/1')).

% ============================================================================
% Table call & return inspection (SWI 9.0.4 / XSB compatible)
% ============================================================================

get_call(Call, Trie, Return) :-
    '$tables_strip_mod'(Call, user, Mod, RawCall),
    RawCall =.. [Name|Args],
    '$tables_list_len'(Args, 0, Arity),
    '$tables_make_pi'(Mod, Name, Arity, PI),
    tabling:'$tbl_lookup_existing_id'(PI, Args, EntryId),
    Trie = '$table'(EntryId),
    term_variables(RawCall, Vars),
    Return =.. [ret|Vars].

get_calls(Call, Trie, Return) :-
    '$tables_strip_mod'(Call, user, Mod, RawCall),
    current_table(Mod:RawCall, Trie),
    term_variables(RawCall, Vars),
    Return =.. [ret|Vars].

get_returns(Trie, Return) :-
    get_returns(Trie, Return, _AnsId).

get_returns(Trie, Return, AnsId) :-
    '$tables_trie_id'(Trie, EntryId),
    '$tbl_answers'(EntryId, Answers),
    '$tables_member'(ans(AnsId, RawSkel, _DLs), Answers),
    '$tables_unwrap_skel'(RawSkel, Skel),
    Return =.. [ret|Skel].

get_returns_and_dls(Trie, Return, DelayLists) :-
    '$tables_trie_id'(Trie, EntryId),
    '$tbl_answers'(EntryId, Answers),
    '$tables_member'(ans(_AnsId, RawSkel, RawDLs), Answers),
    '$tables_unwrap_skel'(RawSkel, Skel),
    Return =.. [ret|Skel],
    tabling:'$tbl_format_delay_lists'(RawDLs, Formatted),
    (   nonvar(DelayLists), DelayLists = _:RawOut
    ->  RawOut = Formatted
    ;   DelayLists = Formatted
    ).

get_returns_and_tvs(Trie, Return, TV) :-
    '$tables_trie_id'(Trie, EntryId),
    '$tbl_answers'(EntryId, Answers),
    '$tables_member'(ans(_AnsId, RawSkel, RawDLs), Answers),
    '$tables_unwrap_skel'(RawSkel, Skel),
    Return =.. [ret|Skel],
    (   RawDLs == [[]]
    ->  TV = t
    ;   TV = u
    ).

get_returns_for_call(Call, Answer) :-
    '$tables_strip_mod'(Call, user, Mod, RawCall),
    get_call(Mod:RawCall, Trie, Ret),
    (   Mod == user
    ->  AnsTemplate = RawCall
    ;   AnsTemplate = Mod:RawCall
    ),
    copy_term(AnsTemplate-Ret, AnsCopy-RetCopy),
    get_returns(Trie, RetCopy),
    (   nonvar(Answer), Answer = _:RawAns
    ->  RawAns = AnsCopy
    ;   Answer = AnsCopy
    ).

get_residual(Call, DelayList) :-
    '$tables_strip_mod'(Call, user, Mod, RawCall),
    get_call(Mod:RawCall, Trie, Ret),
    get_returns_and_dls(Trie, Ret, DelayLists),
    '$tables_member'(DelayList, DelayLists).

'$tables_unwrap_skel'(['$tbl_att_ans'(CleanSkel, _)], CleanSkel) :- !.
'$tables_unwrap_skel'(Skel, Skel).

% ============================================================================
% Tabled all-solutions (tfindall/3)
% ============================================================================

tfindall(Template, Goal, Instances) :-
    findall(Template, Goal, Instances).

% ============================================================================
% Local helpers
% ============================================================================

'$tables_trie_id'('$table'(EntryId), EntryId) :- !.
'$tables_trie_id'(EntryId, EntryId) :-
    integer(EntryId),
    !.
'$tables_trie_id'(Other, _) :-
    throw(error(type_error(trie, Other), 'tables')).

'$tables_strip_mod'(M:Inner, _Def, Mod, Raw) :-
    atom(M),
    !,
    '$tables_strip_mod'(Inner, M, Mod, Raw).
'$tables_strip_mod'(Term, Def, Def, Term).

'$tables_make_pi'(user, Name, Arity, Name/Arity) :- !.
'$tables_make_pi'(Mod, Name, Arity, Mod:Name/Arity).

'$tables_list_len'([], N, N).
'$tables_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$tables_list_len'(T, N1, N).

'$tables_member'(X, [X|_]).
'$tables_member'(X, [_|T]) :-
    '$tables_member'(X, T).
