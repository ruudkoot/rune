% Coroutining Library (dif/2, freeze/2, frozen/2, when/2)
% Implemented on top of SWI/hProlog attributed variables.

:- module(coroutining, [
    dif/2,
    freeze/2,
    frozen/2,
    when/2
]).

:- meta_predicate(freeze(?, 0)).
:- meta_predicate(when(+, 0)).

% Attribute layout stored under module `coroutining`:
%   corr(FreezeGoals, DifNodes, WhenNodes)
% where:
%   FreezeGoals = [Goal, ...]
%   DifNodes    = [dif_node(X, Y), ...]
%   WhenNodes   = [when_node(DoneVar, Cond, Goal), ...]

% ============================================================================
% freeze/2 and frozen/2
% ============================================================================

freeze(Var, Goal) :-
    (   var(Var)
    ->  '$add_freeze'(Var, Goal)
    ;   call(Goal)
    ).

frozen(Term, Goal) :-
    term_variables(Term, Vars),
    '$collect_frozen'(Vars, [], RevGoals),
    '$reverse'(RevGoals, [], Goals),
    '$goals_to_conj'(Goals, Goal).

'$collect_frozen'([], Acc, Acc).
'$collect_frozen'([V|Vs], Acc, Out) :-
    (   get_attr(V, coroutining, corr(Fs, Ds, Ws))
    ->  '$append_freezes'(Fs, Acc, Acc1),
        '$append_difs'(Ds, Acc1, Acc2),
        '$append_whens'(Ws, Acc2, Acc3)
    ;   Acc3 = Acc
    ),
    '$collect_frozen'(Vs, Acc3, Out).

'$append_freezes'([], Acc, Acc).
'$append_freezes'([G|Gs], Acc, Out) :-
    '$append_freezes'(Gs, [G|Acc], Out).

'$append_difs'([], Acc, Acc).
'$append_difs'([dif_node(X, Y)|Ds], Acc, Out) :-
    G = dif(X, Y),
    (   '$term_eq_member'(G, Acc)
    ->  '$append_difs'(Ds, Acc, Out)
    ;   '$append_difs'(Ds, [G|Acc], Out)
    ).

'$append_whens'([], Acc, Acc).
'$append_whens'([when_node(Done, Cond, Goal)|Ws], Acc, Out) :-
    (   var(Done)
    ->  G = when(Cond, Goal),
        (   '$term_eq_member'(G, Acc)
        ->  '$append_whens'(Ws, Acc, Out)
        ;   '$append_whens'(Ws, [G|Acc], Out)
        )
    ;   '$append_whens'(Ws, Acc, Out)
    ).

'$goals_to_conj'([], true) :- !.
'$goals_to_conj'([G], G) :- !.
'$goals_to_conj'([G|Gs], (G, Rest)) :-
    '$goals_to_conj'(Gs, Rest).

% ============================================================================
% dif/2 (sound & complete rational-tree disequality)
% ============================================================================

dif(X, Y) :-
    '$dif_check'(X, Y).

'$dif_check'(X, Y) :-
    (   X == Y
    ->  fail
    ;   '$dif_mgu'([X-Y], [], [], Subst)
    ->  (   Subst == []
        ->  fail
        ;   Subst = [V-T|_],
            Node = dif_node(X, Y),
            '$add_dif'(V, Node),
            (   var(T), T \== V
            ->  '$add_dif'(T, Node)
            ;   true
            )
        )
    ;   true
    ).

% Cycle-safe structural MGU frontier extraction without binding caller vars.
'$dif_mgu'([], _Seen, Subst, Subst).
'$dif_mgu'([A0-B0|Rest], Seen, Subst0, SubstOut) :-
    '$dif_deref'(A0, Subst0, A),
    '$dif_deref'(B0, Subst0, B),
    (   A == B
    ->  '$dif_mgu'(Rest, Seen, Subst0, SubstOut)
    ;   var(A)
    ->  '$dif_mgu'(Rest, Seen, [A-B|Subst0], SubstOut)
    ;   var(B)
    ->  '$dif_mgu'(Rest, Seen, [B-A|Subst0], SubstOut)
    ;   '$pair_seen'(A, B, Seen)
    ->  '$dif_mgu'(Rest, Seen, Subst0, SubstOut)
    ;   compound(A), compound(B)
    ->  functor(A, F, N),
        functor(B, F, N),
        '$dif_zip_args'(1, N, A, B, Rest, Rest1),
        '$dif_mgu'(Rest1, [A-B|Seen], Subst0, SubstOut)
    ;   fail
    ).

'$dif_deref'(T, Subst, Out) :-
    (   var(T),
        '$subst_lookup'(Subst, T, Val)
    ->  '$dif_deref'(Val, Subst, Out)
    ;   Out = T
    ).

'$subst_lookup'([V-Val|Rest], Target, Out) :-
    (   V == Target
    ->  Out = Val
    ;   '$subst_lookup'(Rest, Target, Out)
    ).

'$pair_seen'(A, B, [P-Q|Rest]) :-
    (   A == P, B == Q
    ->  true
    ;   '$pair_seen'(A, B, Rest)
    ).

'$dif_zip_args'(I, N, _A, _B, Acc, Acc) :-
    I > N,
    !.
'$dif_zip_args'(I, N, A, B, Acc, Out) :-
    arg(I, A, Ai),
    arg(I, B, Bi),
    I1 is I + 1,
    '$dif_zip_args'(I1, N, A, B, [Ai-Bi|Acc], Out).

% ============================================================================
% when/2 (nonvar/1, ground/1, ?=/2, conjunction ',', disjunction ';')
% ============================================================================

when(Cond, Goal) :-
    '$check_when_cond'(Cond),
    '$when_eval'(Cond, _Done, Goal).

'$check_when_cond'(Cond) :-
    (   var(Cond)
    ->  throw(error(instantiation_error, 'when/2'))
    ;   Cond = nonvar(_)
    ->  true
    ;   Cond = ground(_)
    ->  true
    ;   Cond = ?=(_, _)
    ->  true
    ;   Cond = (C1, C2)
    ->  '$check_when_cond'(C1),
        '$check_when_cond'(C2)
    ;   Cond = (C1 ; C2)
    ->  '$check_when_cond'(C1),
        '$check_when_cond'(C2)
    ;   throw(error(domain_error(when_condition, Cond), 'when/2'))
    ).

'$when_eval'(Cond, Done, Goal) :-
    (   nonvar(Done)
    ->  true
    ;   '$when_step'(Cond, Done, Goal)
    ).

'$when_step'(nonvar(X), Done, Goal) :-
    !,
    (   nonvar(X)
    ->  '$when_fire'(Done, Goal)
    ;   '$add_when'(X, when_node(Done, nonvar(X), Goal))
    ).
'$when_step'(ground(X), Done, Goal) :-
    !,
    term_variables(X, Vs),
    (   Vs == []
    ->  '$when_fire'(Done, Goal)
    ;   Vs = [V|_],
        '$add_when'(V, when_node(Done, ground(X), Goal))
    ).
'$when_step'(?=(X, Y), Done, Goal) :-
    !,
    (   X == Y
    ->  '$when_fire'(Done, Goal)
    ;   '$dif_mgu'([X-Y], [], [], Subst)
    ->  (   Subst == []
        ->  '$when_fire'(Done, Goal)
        ;   Subst = [V-T|_],
            Node = when_node(Done, ?=(X, Y), Goal),
            '$add_when'(V, Node),
            (   var(T), T \== V
            ->  '$add_when'(T, Node)
            ;   true
            )
        )
    ;   '$when_fire'(Done, Goal)
    ).
'$when_step'((C1, C2), Done, Goal) :-
    !,
    '$when_eval'(C1, _StepDone, coroutining:'$when_eval'(C2, Done, Goal)).
'$when_step'((C1 ; C2), Done, Goal) :-
    !,
    (   '$when_satisfied_now'(C1)
    ->  '$when_fire'(Done, Goal)
    ;   '$when_satisfied_now'(C2)
    ->  '$when_fire'(Done, Goal)
    ;   '$when_eval'(C1, Done, Goal),
        (   var(Done)
        ->  '$when_eval'(C2, Done, Goal)
        ;   true
        )
    ).

'$when_satisfied_now'(nonvar(X)) :- !, nonvar(X).
'$when_satisfied_now'(ground(X)) :- !, ground(X).
'$when_satisfied_now'(?=(X, Y)) :-
    !,
    (   X == Y
    ->  true
    ;   \+ '$dif_mgu'([X-Y], [], [], _)
    ).
'$when_satisfied_now'((C1, C2)) :-
    !,
    '$when_satisfied_now'(C1),
    '$when_satisfied_now'(C2).
'$when_satisfied_now'((C1 ; C2)) :-
    !,
    (   '$when_satisfied_now'(C1)
    ->  true
    ;   '$when_satisfied_now'(C2)
    ).

'$when_fire'(Done, Goal) :-
    (   var(Done)
    ->  Done = fired,
        call(Goal)
    ;   true
    ).

% ============================================================================
% Attribute storage helpers
% ============================================================================

'$get_corr'(Var, Fs, Ds, Ws) :-
    (   get_attr(Var, coroutining, corr(Fs, Ds, Ws))
    ->  true
    ;   Fs = [], Ds = [], Ws = []
    ).

'$put_corr'(Var, [], [], []) :-
    !,
    del_attr(Var, coroutining).
'$put_corr'(Var, Fs, Ds, Ws) :-
    put_attr(Var, coroutining, corr(Fs, Ds, Ws)).

'$add_freeze'(Var, Goal) :-
    '$get_corr'(Var, Fs, Ds, Ws),
    '$append'(Fs, [Goal], Fs1),
    '$put_corr'(Var, Fs1, Ds, Ws).

'$add_dif'(Var, Node) :-
    '$get_corr'(Var, Fs, Ds, Ws),
    (   '$term_eq_member'(Node, Ds)
    ->  true
    ;   '$put_corr'(Var, Fs, [Node|Ds], Ws)
    ).

'$add_when'(Var, Node) :-
    '$get_corr'(Var, Fs, Ds, Ws),
    (   '$term_eq_member'(Node, Ws)
    ->  true
    ;   '$put_corr'(Var, Fs, Ds, [Node|Ws])
    ).

% ============================================================================
% Attributed-variable hooks (attr_unify_hook/2 and attribute_goals//1)
% ============================================================================

attr_unify_hook(corr(Fs, Ds, Ws), Value) :-
    '$wake_difs'(Ds),
    (   var(Value)
    ->  '$merge_freezes'(Fs, Value),
        '$wake_whens'(Ws)
    ;   '$run_goals'(Fs),
        '$wake_whens'(Ws)
    ).

'$merge_freezes'([], _Value) :- !.
'$merge_freezes'(Fs, Value) :-
    '$get_corr'(Value, Fs0, Ds0, Ws0),
    '$append'(Fs0, Fs, Fs1),
    '$put_corr'(Value, Fs1, Ds0, Ws0).

'$run_goals'([]).
'$run_goals'([G|Gs]) :-
    call(G),
    '$run_goals'(Gs).

'$wake_difs'([]).
'$wake_difs'([dif_node(X, Y)|Ds]) :-
    '$dif_check'(X, Y),
    '$wake_difs'(Ds).

'$wake_whens'([]).
'$wake_whens'([when_node(Done, Cond, Goal)|Ws]) :-
    '$when_eval'(Cond, Done, Goal),
    '$wake_whens'(Ws).

attribute_goals(Var, G0, G) :-
    (   get_attr(Var, coroutining, corr(Fs, Ds, Ws))
    ->  '$emit_freeze_goals'(Fs, Var, G0, G1),
        '$emit_dif_goals'(Ds, G1, G2),
        '$emit_when_goals'(Ws, G2, G)
    ;   G0 = G
    ).

'$emit_freeze_goals'([], _Var, G, G).
'$emit_freeze_goals'([Goal|Fs], Var, [freeze(Var, Goal)|G1], G) :-
    '$emit_freeze_goals'(Fs, Var, G1, G).

'$emit_dif_goals'([], G, G).
'$emit_dif_goals'([dif_node(X, Y)|Ds], [dif(X, Y)|G1], G) :-
    '$emit_dif_goals'(Ds, G1, G).

'$emit_when_goals'([], G, G).
'$emit_when_goals'([when_node(Done, Cond, Goal)|Ws], G0, G) :-
    (   var(Done)
    ->  G0 = [when(Cond, Goal)|G1],
        '$emit_when_goals'(Ws, G1, G)
    ;   '$emit_when_goals'(Ws, G0, G)
    ).

% ============================================================================
% Local list helpers
% ============================================================================

'$append'([], Ys, Ys).
'$append'([X|Xs], Ys, [X|Zs]) :-
    '$append'(Xs, Ys, Zs).

'$reverse'([], Acc, Acc).
'$reverse'([X|Xs], Acc, Out) :-
    '$reverse'(Xs, [X|Acc], Out).

'$term_eq_member'(X, [H|T]) :-
    (   X == H
    ->  true
    ;   '$term_eq_member'(X, T)
    ).
