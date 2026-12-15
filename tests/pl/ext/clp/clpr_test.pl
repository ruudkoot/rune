:- use_module(library(clpr)).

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

near(X, Target) :-
    D is abs(X - Target),
    D < 1.0e-6.

test_linear_eq :-
    {X + Y = 10.0, X - Y = 2.0},
    (near(X, 6.0), near(Y, 4.0) -> Ok = ok ; Ok = bad(X, Y)),
    show_c(Ok).

test_strict :-
    (\+ ({S > 0.0, S < 0.0}) -> C1 = unsat ; C1 = bad),
    {T > 0.0, T < 1.0},
    inf(T, TInf), sup(T, TSup),
    (near(TInf, 0.0), near(TSup, 1.0) -> C2 = ok ; C2 = bad(TInf, TSup)),
    show_c(r(C1, C2)).

test_entailed :-
    {A >= 5.0, B =< 3.0},
    (entailed(A >= 4.0) -> E1 = y ; E1 = n),
    (entailed(A > 5.0) -> E2 = y ; E2 = n),
    (entailed(A - B >= 2.0) -> E3 = y ; E3 = n),
    show_c(r(E1, E2, E3)).

test_inf_sup_opt :-
    {A >= 0.0, B >= 0.0, A + B =< 6.0, A =< 4.0},
    inf(A + B, MinV, [A, B], [MinA, MinB]),
    sup(2.0*A + B, MaxV, [A, B], [MaxA, MaxB]),
    maximize(2.0*A + B),
    {C >= 1.0, D >= 2.0, C + D >= 5.0},
    minimize(2.0*C + 3.0*D),
    (   near(MinV, 0.0), near(MinA, 0.0), near(MinB, 0.0),
        near(MaxV, 10.0), near(MaxA, 4.0), near(MaxB, 2.0),
        near(A, 4.0), near(B, 2.0), near(C, 3.0), near(D, 2.0)
    ->  Ok = ok
    ;   Ok = bad(MinV, MaxV, A, B, C, D)
    ),
    show_c(Ok).

test_bb_inf :-
    {A >= 0.0, B >= 0.0, 2.0*A + 3.0*B >= 7.0, A >= 2.0},
    bb_inf([A, B], 3.0*A + 2.0*B, V5, [VA, VB], 0.001),
    {P >= 0.0, Q >= 0.0, 2.0*P + 3.0*Q >= 7.0},
    bb_inf([P, Q], P + Q, V3),
    (   near(V5, 8.0), near(VA, 2.0), near(VB, 1.0), near(V3, 3.0)
    ->  Ok = ok
    ;   Ok = bad(V5, VA, VB, V3)
    ),
    show_c(Ok).

test_nonlinear :-
    {X * Y = 6.0},
    X = 2.0,
    (near(Y, 3.0) -> Ok = ok ; Ok = bad(Y)),
    show_c(Ok).

test_dump :-
    {A + B = 5.0, B >= 1.0, B =< 3.0},
    dump([A], [PA], Cs),
    post_all(Cs),
    inf(PA, PInf), sup(PA, PSup),
    (near(PInf, 2.0), near(PSup, 4.0) -> Ok = ok ; Ok = bad(PInf, PSup)),
    show_c(Ok).

post_all([]).
post_all([C|Cs]) :- {C}, post_all(Cs).

test_backtrack :-
    {X >= 0.0, X =< 10.0},
    findall(R, (({X = 3.0}, near(X, 3.0), R = three) ; ({X = 7.0}, near(X, 7.0), R = seven)), Sols),
    inf(X, IX), sup(X, SX),
    (near(IX, 0.0), near(SX, 10.0) -> BoundsOk = ok ; BoundsOk = bad(IX, SX)),
    show_c(r(Sols, BoundsOk)).

main :-
    run_case(linear_eq, test_linear_eq),
    run_case(strict, test_strict),
    run_case(entailed, test_entailed),
    run_case(inf_sup_opt, test_inf_sup_opt),
    run_case(bb_inf, test_bb_inf),
    run_case(nonlinear, test_nonlinear),
    run_case(dump, test_dump),
    run_case(backtrack, test_backtrack),
    halt.
