:- use_module(library(clpq)).

show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   atom(T) -> writeq(T)
    ;   number(T) -> write(T)
    ;   is_proper_list(T) -> write('['), show_list(T), write(']')
    ;   T =.. [F|Args],
        writeq(F), write('('), show_list(Args), write(')')
    ).

is_proper_list(X) :- var(X), !, fail.
is_proper_list([]).
is_proper_list([_|T]) :- is_proper_list(T).

show_list([]).
show_list([X]) :- !, show_c(X).
show_list([X|Xs]) :- show_c(X), write(','), show_list(Xs).

run_case(Tag, Goal) :-
    write(Tag), write(': '),
    catch(
        (   call(Goal)
        ->  true
        ;   write('FAIL')
        ),
        E,
        (write('ERR('), show_err(E), write(')'))
    ),
    nl.

show_err(error(Formal, _)) :- !, show_c(Formal).
show_err(Other) :- show_c(Other).

test_linear_eq :-
    {X + Y = 10, X - Y = 2},
    {3*A + 2*B = 7, A - B = 1},
    show_c(r(X, Y, A, B)).

test_strict_eps :-
    (\+ ({S > 0, S < 0}) -> C1 = unsat ; C1 = bad),
    (\+ ({U >= 5, U < 5}) -> C2 = unsat ; C2 = bad),
    {T > 0, T < 1},
    inf(T, TInf),
    sup(T, TSup),
    (\+ ({T = 0}) -> C3 = rej0 ; C3 = bad),
    (\+ ({T = 1}) -> C4 = rej1 ; C4 = bad),
    show_c(r(C1, C2, TInf, TSup, C3, C4)).

test_diseq :-
    {X =\= 5, X >= 5, X =< 6},
    (entailed(X > 5) -> E1 = yes ; E1 = no),
    (\+ ({X = 5}) -> Rej5 = ok ; Rej5 = bad),
    show_c(r(E1, Rej5)).

test_entailed :-
    {A >= 5, B =< 3},
    (entailed(A >= 4) -> E1 = y ; E1 = n),
    (entailed(A > 5) -> E2 = y ; E2 = n),
    (entailed(A - B >= 2) -> E3 = y ; E3 = n),
    (entailed(A - B > 2) -> E4 = y ; E4 = n),
    % entailed/1 must NOT mutate store
    {A = 5, B = 3},
    show_c(r(E1, E2, E3, E4, A, B)).

test_inf_sup_opt :-
    {A >= 0, B >= 0, A + 2*B =< 8, 2*A + B =< 8},
    inf(A + B, MinS, [A, B], MinVtx),
    sup(A + B, MaxS, [A, B], MaxVtx),
    maximize(A + B),
    {C >= 1, D >= 2, C + D >= 5},
    minimize(2*C + 3*D),
    show_c(r(MinS, MinVtx, MaxS, MaxVtx, A, B, C, D)).

test_bb_inf :-
    {A >= 0, B >= 0, 2*A + 3*B >= 7, A >= 2},
    bb_inf([A, B], 3*A + 2*B, V4, Vtx4),
    {P >= 0, Q >= 0, 2*P + 3*Q >= 7},
    bb_inf([P, Q], P + Q, V3),
    show_c(r(V4, Vtx4, V3)).

test_nonlinear :-
    {X * Y = 6},
    X = 2,
    {Z = abs(W)},
    W = -5,
    show_c(r(X, Y, W, Z)).

test_dump :-
    {A + B = 5, B >= 1, B =< 3},
    dump([A], [PA], Cs),
    % Verify semantic equivalence by checking inf/sup of dumped constraints
    post_all(Cs),
    inf(PA, PInf),
    sup(PA, PSup),
    show_c(r(PInf, PSup)).

post_all([]).
post_all([C|Cs]) :- {C}, post_all(Cs).

test_backtrack :-
    {X >= 0, X =< 10},
    findall(R, (({X = 3}, R = three(X)) ; ({X = 7}, R = seven(X))), Sols),
    % After findall, X still has bounds [0, 10]
    inf(X, IX), sup(X, SX),
    show_c(r(Sols, IX, SX)).

main :-
    run_case(linear_eq, test_linear_eq),
    run_case(strict_eps, test_strict_eps),
    run_case(diseq, test_diseq),
    run_case(entailed, test_entailed),
    run_case(inf_sup_opt, test_inf_sup_opt),
    run_case(bb_inf, test_bb_inf),
    run_case(nonlinear, test_nonlinear),
    run_case(dump, test_dump),
    run_case(backtrack, test_backtrack),
    halt.
