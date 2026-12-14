% SWI-Prolog 9.0.4 library(increval) Incremental Tabling Module
% Exports incremental dynamic database mutators, IDG inspection,
% explicit invalidation, and eager table update predicates.

:- module(increval, [
    incr_assert/1,
    incr_asserta/1,
    incr_assertz/1,
    incr_retract/1,
    incr_retractall/1,
    incr_directly_depends/2,
    incr_trans_depends/2,
    incr_invalid_subgoals/1,
    incr_invalidate_call/1,
    incr_invalidate_calls/1,
    incr_is_invalid/1,
    incr_propagate_calls/1,
    incr_table_update/0,
    is_incremental_subgoal/1
]).

:- use_module(library(tabling), [
    current_table/2
]).

:- meta_predicate(incr_assert(:)).
:- meta_predicate(incr_asserta(:)).
:- meta_predicate(incr_assertz(:)).
:- meta_predicate(incr_retract(:)).
:- meta_predicate(incr_retractall(:)).
:- meta_predicate(incr_directly_depends(:, -)).
:- meta_predicate(incr_trans_depends(:, -)).
:- meta_predicate(incr_invalidate_call(:)).
:- meta_predicate(incr_invalidate_calls(:)).
:- meta_predicate(incr_is_invalid(:)).
:- meta_predicate(incr_propagate_calls(:)).
:- meta_predicate(is_incremental_subgoal(:)).

% ============================================================================
% Incremental dynamic database mutators
% ============================================================================

incr_assert(Clause) :-
    '$incr_do_assertz'(Clause).

incr_asserta(Clause) :-
    '$incr_strip_mod'(Clause, user, Mod, Raw),
    '$incr_raw_clause_pi'(Mod, Raw, PI),
    asserta(Mod:Raw),
    '$tbl_invalidate_pi'(PI, _).

incr_assertz(Clause) :-
    '$incr_do_assertz'(Clause).

'$incr_do_assertz'(Clause) :-
    '$incr_strip_mod'(Clause, user, Mod, Raw),
    '$incr_raw_clause_pi'(Mod, Raw, PI),
    assertz(Mod:Raw),
    '$tbl_invalidate_pi'(PI, _).

incr_retract(Clause) :-
    '$incr_strip_mod'(Clause, user, Mod, Raw),
    '$incr_raw_clause_pi'(Mod, Raw, PI),
    retract(Mod:Raw),
    '$tbl_invalidate_pi'(PI, _).

incr_retractall(Head) :-
    '$incr_strip_mod'(Head, user, Mod, Raw),
    '$incr_raw_head_pi'(Mod, Raw, PI),
    retractall(Mod:Raw),
    '$tbl_invalidate_pi'(PI, _).

% ============================================================================
% Incremental Dependency Graph (IDG) inspection
% ============================================================================

incr_directly_depends(Dependent, On) :-
    '$incr_match_entry'(Dependent, EntryId),
    '$tbl_directly_depends'(EntryId, DepPis, DepEntries),
    '$incr_dep_member'(DepPis, DepEntries, On).

incr_trans_depends(Dependent, On) :-
    '$incr_match_entry'(Dependent, EntryId),
    '$tbl_trans_depends'(EntryId, DepPis, DepEntries),
    '$incr_dep_member'(DepPis, DepEntries, On).

'$incr_dep_member'(DepPis, _DepEntries, On) :-
    '$incr_member'(PI, DepPis),
    '$incr_pi_to_skel'(PI, On).
'$incr_dep_member'(_DepPis, DepEntries, On) :-
    '$incr_member'(DepId, DepEntries),
    tabling:'$tbl_entry_call_term'(DepId, On).

incr_invalid_subgoals(Subgoals) :-
    '$tbl_invalid_subgoals'(Ids),
    '$incr_ids_to_terms'(Ids, Subgoals).

'$incr_ids_to_terms'([], []).
'$incr_ids_to_terms'([Id|Ids], Terms) :-
    (   tabling:'$tbl_entry_call_term'(Id, T)
    ->  Terms = [T|Rest],
        '$incr_ids_to_terms'(Ids, Rest)
    ;   '$incr_ids_to_terms'(Ids, Terms)
    ).

incr_is_invalid(Call) :-
    '$incr_call_entry_id'(Call, EntryId),
    '$tbl_is_invalid'(EntryId).

is_incremental_subgoal(Call) :-
    '$incr_match_entry'(Call, EntryId),
    tabling:'$tbl_entry_is_incremental'(EntryId).

% ============================================================================
% Explicit invalidation & eager re-evaluation
% ============================================================================

incr_invalidate_call(Call) :-
    (   '$incr_call_entry_id'(Call, EntryId)
    ->  '$tbl_invalidate_call'(EntryId, _)
    ;   '$incr_head_pi'(Call, PI),
        '$tbl_invalidate_pi'(PI, _)
    ).

incr_invalidate_calls(Goal) :-
    '$incr_do_invalidate_calls'(Goal).

incr_propagate_calls(Goal) :-
    '$incr_do_invalidate_calls'(Goal).

'$incr_do_invalidate_calls'(Goal) :-
    '$incr_strip_mod'(Goal, user, Mod, RawGoal),
    (   callable(RawGoal)
    ->  '$incr_raw_head_pi'(Mod, RawGoal, PI),
        '$tbl_invalidate_pi'(PI, _)
    ;   true
    ),
    (   current_table(Mod:RawCall, '$table'(EntryId)),
        \+ \+ (RawCall = RawGoal),
        '$tbl_invalidate_call'(EntryId, _),
        fail
    ;   true
    ).

incr_table_update :-
    '$tbl_invalid_subgoals'(Ids),
    '$incr_update_ids'(Ids).

'$incr_update_ids'([]).
'$incr_update_ids'([Id|Ids]) :-
    tabling:'$tbl_reeval_entry'(Id),
    '$incr_update_ids'(Ids).

% ============================================================================
% Local helpers
% ============================================================================

'$incr_match_entry'(Call, EntryId) :-
    '$incr_strip_mod'(Call, user, Mod, RawCall),
    (   nonvar(RawCall),
        '$incr_call_entry_id'(Mod:RawCall, EntryId)
    ->  true
    ;   current_table(Mod:RawCall, '$table'(EntryId))
    ).

'$incr_call_entry_id'(Call, EntryId) :-
    '$incr_strip_mod'(Call, user, Mod, RawCall),
    callable(RawCall),
    RawCall =.. [Name|Args],
    '$incr_list_len'(Args, 0, Arity),
    '$incr_make_pi'(Mod, Name, Arity, PI),
    tabling:'$tbl_lookup_existing_id'(PI, Args, EntryId).

'$incr_raw_clause_pi'(Mod, (RawHead :- _Body), PI) :-
    !,
    '$incr_strip_mod'(RawHead, Mod, HMod, H),
    '$incr_raw_head_pi'(HMod, H, PI).
'$incr_raw_clause_pi'(Mod, RawHead, PI) :-
    '$incr_raw_head_pi'(Mod, RawHead, PI).

'$incr_raw_head_pi'(Mod, RawHead, PI) :-
    functor(RawHead, Name, Arity),
    '$incr_make_pi'(Mod, Name, Arity, PI).

'$incr_head_pi'(Head, PI) :-
    '$incr_strip_mod'(Head, user, Mod, RawHead),
    '$incr_raw_head_pi'(Mod, RawHead, PI).

'$incr_pi_to_skel'(Mod:(Name/Arity), Mod:Skel) :-
    !,
    functor(Skel, Name, Arity).
'$incr_pi_to_skel'(Name/Arity, Skel) :-
    functor(Skel, Name, Arity).

'$incr_strip_mod'(M:Inner, _Def, Mod, Raw) :-
    atom(M),
    !,
    '$incr_strip_mod'(Inner, M, Mod, Raw).
'$incr_strip_mod'(Term, Def, Def, Term).

'$incr_make_pi'(user, Name, Arity, Name/Arity) :- !.
'$incr_make_pi'(Mod, Name, Arity, Mod:Name/Arity).

'$incr_list_len'([], N, N).
'$incr_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$incr_list_len'(T, N1, N).

'$incr_member'(X, [X|_]).
'$incr_member'(X, [_|T]) :-
    '$incr_member'(X, T).
