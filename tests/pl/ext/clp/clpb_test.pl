:- use_module(library(clpb)).
:- use_module(library(lists)).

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

make_or([X], X) :- !.
make_or([X|Xs], X + R) :- make_or(Xs, R).

test_unit_prop :-
    sat(X =:= 1),
    sat(Y =:= 0),
    sat((A + B) * ~A),
    sat(C * ~D),
    show_c(r(X, Y, A, B, C, D)).

test_taut :-
    taut(A + ~A, T1),
    taut(A * ~A, T2),
    taut(~(A * B) =:= (~A + ~B), T3),
    taut((A =< B) =:= (~A + B), T4),
    (\+ taut(A + B, _) -> T5 = contingent ; T5 = bad),
    show_c(r(T1, T2, T3, T4, T5)).

test_ops_and_labeling :-
    findall([P, Q], (sat(P # Q), labeling([P, Q])), XorSols),
    findall([P, Q], (sat(P =< Q), labeling([P, Q])), ImpSols),
    findall([P, Q], (sat(P < Q), labeling([P, Q])), LtSols),
    findall([P, Q], (sat(P >= Q), labeling([P, Q])), GeSols),
    findall([P, Q], (sat(P > Q), labeling([P, Q])), GtSols),
    findall([P, Q], (sat(P =\= Q), labeling([P, Q])), NeqSols),
    show_c(r(XorSols, ImpSols, LtSols, GeSols, GtSols, NeqSols)).

test_card_and_sat_count :-
    sat_count(card([1, 2], [C1, C2, C3]), K1),
    sat_count(card([2-3], [D1, D2, D3, D4]), K2),
    % Arbitrary-precision IntInf count > 2^64 (70 vars: 2^70 - 1)
    length(Vs70, 70),
    make_or(Vs70, Or70),
    sat_count(Or70, K70),
    show_c(r(K1, K2, K70)).

test_existential_sat :-
    findall([U, V], (sat(E^(E =:= (U * V)) * (U =:= 1)), labeling([U, V])), Sols1),
    findall([U, V], (sat(E^((E =:= U) * (E =:= V))), labeling([U, V])), Sols2),
    show_c(r(Sols1, Sols2)).

test_existential_sat_count :-
    sat_count(E^(E =:= (U + V)), C),
    show_c(C).

test_weighted_max :-
    sat(W1 + W2 + W3 =:= 1),
    sat(~(W1 * W2)),
    weighted_maximum([3, 5, 4], [W1, W2, W3], M1),
    % Negative weight test
    sat(N1 + N2 =:= 1),
    weighted_maximum([-5, 3], [N1, N2], M2),
    % Bignum weight test
    sat(B1 + B2 =:= 1),
    weighted_maximum([1000000000000000000000, 2000000000000000000000], [B1, B2], M3),
    show_c(r(M1, W1, W2, W3, M2, N1, N2, M3, B1, B2)).

test_pigeonhole :-
    % 3 pigeons in 2 holes: UNSAT
    (   \+ (sat(card([1], [P11, P12])),
            sat(card([1], [P21, P22])),
            sat(card([1], [P31, P32])),
            sat(card([0, 1], [P11, P21, P31])),
            sat(card([0, 1], [P12, P22, P32])))
    ->  Php32 = unsat
    ;   Php32 = sat
    ),
    % 2 pigeons in 2 holes: 2 solutions
    sat_count(
        card([1], [Q11, Q12]) * card([1], [Q21, Q22]) *
        card([0, 1], [Q11, Q21]) * card([0, 1], [Q12, Q22]),
        Php22),
    show_c(r(Php32, Php22)).

test_3coloring :-
    % 3-coloring K3 (triangle) -> 6 colorings
    sat_count(
        card([1], [V1a, V1b, V1c]) *
        card([1], [V2a, V2b, V2c]) *
        card([1], [V3a, V3b, V3c]) *
        ~(V1a * V2a) * ~(V1b * V2b) * ~(V1c * V2c) *
        ~(V2a * V3a) * ~(V2b * V3b) * ~(V2c * V3c) *
        ~(V1a * V3a) * ~(V1b * V3b) * ~(V1c * V3c),
        K3Cnt),
    % 3-coloring K4 -> 0 colorings (UNSAT)
    sat_count(
        card([1], [A1, A2, A3]) * card([1], [B1, B2, B3]) *
        card([1], [C1, C2, C3]) * card([1], [D1, D2, D3]) *
        ~(A1*B1) * ~(A2*B2) * ~(A3*B3) *
        ~(A1*C1) * ~(A2*C2) * ~(A3*C3) *
        ~(A1*D1) * ~(A2*D2) * ~(A3*D3) *
        ~(B1*C1) * ~(B2*C2) * ~(B3*C3) *
        ~(B1*D1) * ~(B2*D2) * ~(B3*D3) *
        ~(C1*D1) * ~(C2*D2) * ~(C3*D3),
        K4Cnt),
    show_c(r(K3Cnt, K4Cnt)).

test_copy_term_residual :-
    sat(X # Y),
    copy_term(p(X, Y), p(CX, CY), Goals),
    (   Goals = [G], functor(G, ':', 2), arg(1, G, clpb), arg(2, G, Inner), functor(Inner, sat, 1)
    ->  Shape = clpb_sat
    ;   Shape = other(Goals)
    ),
    findall([CX, CY], (call_goals(Goals), labeling([CX, CY])), Sols),
    show_c(r(Shape, Sols)).

call_goals([]).
call_goals([G|Gs]) :- call(G), call_goals(Gs).

test_backtrack :-
    sat(X + Y),
    findall([X, Y], ((sat(X =:= 0), labeling([X, Y])) ; (sat(Y =:= 0), labeling([X, Y]))), Sols),
    show_c(Sols).

main :-
    run_case(unit_prop, test_unit_prop),
    run_case(taut, test_taut),
    run_case(ops_and_labeling, test_ops_and_labeling),
    run_case(card_and_sat_count, test_card_and_sat_count),
    run_case(existential_sat, test_existential_sat),
    run_case(existential_sat_count, test_existential_sat_count),
    run_case(weighted_max, test_weighted_max),
    run_case(pigeonhole, test_pigeonhole),
    run_case(coloring3, test_3coloring),
    run_case(copy_term_residual, test_copy_term_residual),
    run_case(backtrack, test_backtrack),
    halt.
