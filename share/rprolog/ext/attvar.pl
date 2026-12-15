% SWI/hProlog Attributed Variables Runtime Library
% Provides copy_term/3, copy_term_nat/2, term_attvars/2, attribute_goals//1,
% project_attributes/2, '$run_attr_wakeups'/1, and '$run_attr_wakeup'/3.

:- module(attvar, [
    copy_term/3,
    copy_term_nat/2,
    term_attvars/2,
    attribute_goals//1,
    project_attributes/2,
    '$run_attr_wakeups'/1,
    '$run_attr_wakeup'/3
]).

% ============================================================================
% Post-binding attributed-variable wakeup dispatchers
% ============================================================================

% Direct 3-argument wakeup hook called by WamToMid's fnFlushWakeups.
'$run_attr_wakeup'(Mod, AttVal, Value) :-
    call(Mod:attr_unify_hook(AttVal, Value)).

% List wakeup dispatcher matching PlSupport.rt_take_wakeups ('$wakeup'/4)
% as well as wakeup/3 and att/3 encodings.
'$run_attr_wakeups'([]).
'$run_attr_wakeups'([Item|Rest]) :-
    '$dispatch_one_wakeup'(Item),
    '$run_attr_wakeups'(Rest).

'$dispatch_one_wakeup'('$wakeup'(_Var, Mod, AttVal, Value)) :-
    !,
    call(Mod:attr_unify_hook(AttVal, Value)).
'$dispatch_one_wakeup'(wakeup(Mod, AttVal, Value)) :-
    !,
    call(Mod:attr_unify_hook(AttVal, Value)).
'$dispatch_one_wakeup'(att(Mod, AttVal, Value)) :-
    !,
    call(Mod:attr_unify_hook(AttVal, Value)).

% ============================================================================
% copy_term/3, copy_term_nat/2, and term_attvars/2
% ============================================================================

copy_term_nat(Term, Copy) :-
    copy_term(Term, Copy).

term_attvars(Term, AttVars) :-
    term_variables(Term, Vars),
    '$filter_attvars'(Vars, AttVars).

'$filter_attvars'([], []).
'$filter_attvars'([V|Vs], Out) :-
    (   attvar(V)
    ->  Out = [V|Rest],
        '$filter_attvars'(Vs, Rest)
    ;   '$filter_attvars'(Vs, Out)
    ).

% copy_term(+Term, -Copy, -Goals):
% Copies Term to attribute-free Copy and collects executable Goals that
% reconstruct the constraints on Copy using each module's attribute_goals//1
% (falling back to put_attr/3 if attribute_goals//1 is absent or fails).
copy_term(Term, Copy, Goals) :-
    copy_term_3(Term, Copy, RawPutGoals),
    (   RawPutGoals == []
    ->  Goals = []
    ;   '$reattach_put_attrs'(RawPutGoals, AttVarsRev),
        '$unique_vars'(AttVarsRev, [], AttVars),
        '$collect_attr_goals'(AttVars, Goals, []),
        '$clear_all_attrs'(AttVars)
    ).

'$reattach_put_attrs'([], []).
'$reattach_put_attrs'([put_attr(Var, Mod, Val)|Rest], [Var|Vars]) :-
    (   var(Var)
    ->  put_attr(Var, Mod, Val)
    ;   true
    ),
    '$reattach_put_attrs'(Rest, Vars).

'$unique_vars'([], Acc, Acc).
'$unique_vars'([V|Vs], Acc, Out) :-
    (   '$var_in_list'(V, Acc)
    ->  '$unique_vars'(Vs, Acc, Out)
    ;   '$unique_vars'(Vs, [V|Acc], Out)
    ).

'$var_in_list'(V, [H|T]) :-
    (   V == H
    ->  true
    ;   '$var_in_list'(V, T)
    ).

'$clear_all_attrs'([]).
'$clear_all_attrs'([V|Vs]) :-
    del_attrs(V),
    '$clear_all_attrs'(Vs).

% ============================================================================
% attribute_goals//1 DCG driver
% ============================================================================

attribute_goals(Var, G0, G) :-
    (   attvar(Var),
        get_attrs(Var, Attrs)
    ->  '$attr_chain_goals'(Attrs, Var, G0, G)
    ;   G0 = G
    ).

'$collect_attr_goals'([], G, G).
'$collect_attr_goals'([V|Vs], G0, G) :-
    attribute_goals(V, G0, G1),
    '$collect_attr_goals'(Vs, G1, G).

'$attr_chain_goals'([], _Var, G, G) :-
    !.
'$attr_chain_goals'(att(Mod, Val, Rest), Var, G0, G) :-
    (   catch(call(Mod:attribute_goals(Var, G0, G1)), _Err, fail)
    ->  true
    ;   G0 = [put_attr(Var, Mod, Val)|G1]
    ),
    '$attr_chain_goals'(Rest, Var, G1, G).

% ============================================================================
% project_attributes/2 driver
% ============================================================================

project_attributes(QueryVars, AttrVars) :-
    '$collect_attr_modules'(AttrVars, [], Mods),
    sort(Mods, UniqueMods),
    '$run_project_modules'(UniqueMods, QueryVars, AttrVars).

'$collect_attr_modules'([], Acc, Acc).
'$collect_attr_modules'([V|Vs], Acc, Out) :-
    (   attvar(V),
        get_attrs(V, Attrs)
    ->  '$chain_mods'(Attrs, Acc, Acc1)
    ;   Acc1 = Acc
    ),
    '$collect_attr_modules'(Vs, Acc1, Out).

'$chain_mods'([], Acc, Acc) :- !.
'$chain_mods'(att(Mod, _Val, Rest), Acc, Out) :-
    '$chain_mods'(Rest, [Mod|Acc], Out).

'$run_project_modules'([], _QVars, _AVars).
'$run_project_modules'([Mod|Mods], QVars, AVars) :-
    (   catch(call(Mod:project_attributes(QVars, AVars)), _Err, true)
    ->  true
    ;   true
    ),
    '$run_project_modules'(Mods, QVars, AVars).
