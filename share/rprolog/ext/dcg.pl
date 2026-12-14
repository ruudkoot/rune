% ISO/IEC TS 13211-3:2025 Definite Clause Grammar Runtime Library
% Provides phrase/2,3, call//1..4, phrase//1, and eos//0.

:- module(dcg, [
    phrase/2,
    phrase/3,
    call//1,
    call//2,
    call//3,
    call//4,
    phrase//1,
    eos//0
]).

:- meta_predicate(phrase(//, ?)).
:- meta_predicate(phrase(//, ?, ?)).
:- meta_predicate(call(2, ?, ?)).
:- meta_predicate(call(3, ?, ?, ?)).
:- meta_predicate(call(4, ?, ?, ?, ?)).
:- meta_predicate(call(5, ?, ?, ?, ?, ?)).

% ============================================================================
% Public DCG runtime predicates
% ============================================================================

phrase(GRBody, S0) :-
    phrase(GRBody, S0, []).

phrase(GRBody, S0, S) :-
    '$dcg_check_callable'(GRBody, 'phrase/3'),
    '$dcg_with_cut'(GRBody, user, S0, S).

% call//1..4 extend a closure with extra arguments plus the difference list
% (S0, S) and invoke built-in call/1 (avoiding self-recursion on dcg:call/3..6).

call(Goal, S0, S) :-
    '$dcg_extend_goal'(Goal, [S0, S], 'call//1', FullGoal),
    call(FullGoal).

call(Goal, A1, S0, S) :-
    '$dcg_extend_goal'(Goal, [A1, S0, S], 'call//2', FullGoal),
    call(FullGoal).

call(Goal, A1, A2, S0, S) :-
    '$dcg_extend_goal'(Goal, [A1, A2, S0, S], 'call//3', FullGoal),
    call(FullGoal).

call(Goal, A1, A2, A3, S0, S) :-
    '$dcg_extend_goal'(Goal, [A1, A2, A3, S0, S], 'call//4', FullGoal),
    call(FullGoal).

% eos//0 succeeds at the end of the input list without consuming elements.
eos([], []).

% ============================================================================
% Cut-scoped DCG body interpreter (ISO TS 13211-3:2025 + SWI soft-cut)
% ============================================================================

'$dcg_with_cut'(GRBody, Mod, S0, S) :-
    '$dcg_step'(GRBody, Mod, [], S0, S, Rem, RemS0, DidCut),
    (   DidCut == yes
    ->  !,
        '$dcg_with_cut'(Rem, Mod, RemS0, S)
    ;   true
    ).

'$dcg_step'(GRBody, _Mod, _Cont, _S0, _S, _Rem, _RemS0, _DidCut) :-
    var(GRBody),
    !,
    throw(error(instantiation_error, 'phrase/3')).
'$dcg_step'([], Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_cont'(Cont, Mod, S0, S, Rem, RemS0, DidCut).
'$dcg_step'([H|T], Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_match_terminals'([H|T], [H|T], S0, S1),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'({}, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_cont'(Cont, Mod, S0, S, Rem, RemS0, DidCut).
'$dcg_step'({Goal}, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_call_in_mod'(Mod, Goal),
    '$dcg_cont'(Cont, Mod, S0, S, Rem, RemS0, DidCut).
'$dcg_step'(!, _Mod, Cont, S0, _S, Cont, S0, yes) :-
    !.
'$dcg_step'((A, B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_step'(A, Mod, (B, Cont), S0, S, Rem, RemS0, DidCut).
'$dcg_step'((Cond -> Then ; Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    ->  '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((Cond -> Then | Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    ->  '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((Cond *-> Then ; Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    *-> '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((Cond *-> Then | Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    *-> '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((Cond -> Then), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    ->  '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((Cond *-> Then), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(Cond, Mod, S0, S1)
    *-> '$dcg_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((A ; B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_step'(A, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(B, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'((A | B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_step'(A, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ;   '$dcg_step'(B, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'(\+(A), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$dcg_with_cut'(A, Mod, S0, _S1)
    ->  fail
    ;   '$dcg_cont'(Cont, Mod, S0, S, Rem, RemS0, DidCut)
    ).
'$dcg_step'(M:Inner, _Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   var(M)
    ->  throw(error(instantiation_error, 'phrase/3'))
    ;   atom(M)
    ->  '$dcg_step'(Inner, M, Cont, S0, S, Rem, RemS0, DidCut)
    ;   throw(error(type_error(atom, M), 'phrase/3'))
    ).
'$dcg_step'(phrase(Inner), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_with_cut'(Inner, Mod, S0, S1),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'(eos, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    S0 = [],
    '$dcg_cont'(Cont, Mod, [], S, Rem, RemS0, DidCut).
'$dcg_step'(call(G), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_extend_goal'(G, [S0, S1], 'call//1', Goal),
    '$dcg_call_in_mod'(Mod, Goal),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'(call(G, A1), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_extend_goal'(G, [A1, S0, S1], 'call//2', Goal),
    '$dcg_call_in_mod'(Mod, Goal),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'(call(G, A1, A2), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_extend_goal'(G, [A1, A2, S0, S1], 'call//3', Goal),
    '$dcg_call_in_mod'(Mod, Goal),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'(call(G, A1, A2, A3), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$dcg_extend_goal'(G, [A1, A2, A3, S0, S1], 'call//4', Goal),
    '$dcg_call_in_mod'(Mod, Goal),
    '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut).
'$dcg_step'(NT, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    (   callable(NT)
    ->  NT =.. [F|Args],
        '$dcg_append'(Args, [S0, S1], FullArgs),
        Goal =.. [F|FullArgs],
        '$dcg_call_in_mod'(Mod, Goal),
        '$dcg_cont'(Cont, Mod, S1, S, Rem, RemS0, DidCut)
    ;   throw(error(type_error(callable, NT), 'phrase/3'))
    ).

'$dcg_cont'([], _Mod, S0, S, [], S, no) :-
    !,
    S0 = S.
'$dcg_cont'(Cont, Mod, S0, S, Rem, RemS0, DidCut) :-
    '$dcg_step'(Cont, Mod, [], S0, S, Rem, RemS0, DidCut).

'$dcg_match_terminals'(Ts, _Orig, _S0, _S1) :-
    var(Ts),
    !,
    throw(error(instantiation_error, 'phrase/3')).
'$dcg_match_terminals'([], _Orig, S0, S0) :-
    !.
'$dcg_match_terminals'([H|T], Orig, S0, S1) :-
    !,
    S0 = [H|Rest],
    '$dcg_match_terminals'(T, Orig, Rest, S1).
'$dcg_match_terminals'(_Other, Orig, _S0, _S1) :-
    throw(error(type_error(list, Orig), 'phrase/3')).

'$dcg_call_in_mod'(user, Goal) :-
    !,
    call(Goal).
'$dcg_call_in_mod'(Mod, Goal) :-
    (   nonvar(Goal), Goal = _M:_Inner
    ->  call(Goal)
    ;   call(Mod:Goal)
    ).

'$dcg_extend_goal'(Closure, Extra, Ctx, FullGoal) :-
    (   var(Closure)
    ->  throw(error(instantiation_error, Ctx))
    ;   Closure = M:Inner
    ->  (   var(M)
        ->  throw(error(instantiation_error, Ctx))
        ;   atom(M)
        ->  '$dcg_extend_goal'(Inner, Extra, Ctx, InnerGoal),
            FullGoal = M:InnerGoal
        ;   throw(error(type_error(atom, M), Ctx))
        )
    ;   callable(Closure)
    ->  Closure =.. [F|Args0],
        '$dcg_append'(Args0, Extra, Args),
        FullGoal =.. [F|Args]
    ;   throw(error(type_error(callable, Closure), Ctx))
    ).

'$dcg_check_callable'(Goal, Ctx) :-
    (   var(Goal)
    ->  throw(error(instantiation_error, Ctx))
    ;   callable(Goal)
    ->  true
    ;   throw(error(type_error(callable, Goal), Ctx))
    ).

'$dcg_append'([], Ys, Ys).
'$dcg_append'([X|Xs], Ys, [X|Zs]) :-
    '$dcg_append'(Xs, Ys, Zs).
