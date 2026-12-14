show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   atom(T) -> writeq(T)
    ;   integer(T) -> write('int('), write(T), write(')')
    ;   float(T) -> write('flt('), write(T), write(')')
    ;   rational(T) -> write('rat('), write(T), write(')')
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

test_literals :-
    A = 1r3,
    B = -2r6,
    C is 6 rdiv 3,
    (rational(A), rational(5), \+ rational(1.5), \+ rational(foo) -> Ok = y ; Ok = n),
    (integer(C) -> CInt = y ; CInt = n),
    show_c(r(A, B, C, Ok, CInt)).

test_rational3_decompose :-
    rational(1r3, N1, D1),
    rational(-4r6, N2, D2),
    rational(5, N3, D3),
    N4 is numerator(3r7),
    D4 is denominator(3r7),
    show_c(r(N1, D1, N2, D2, N3, D3, N4, D4)).

test_rational3_unbound_q :-
    (rational(Q, 4, 6) -> Res = constructed(Q) ; Res = failed),
    show_c(Res).

test_rationalize :-
    R1 is rationalize(0.5),
    R2 is rationalize(0.25),
    R3 is rationalize(0.1),
    R4 is rationalize(0.3333333333333333),
    R5 is rational(0.5),
    show_c(r(R1, R2, R3, R4, R5)).

test_arith_basic :-
    A is 1r3 + 1r6,
    B is 2r3 - 1r6,
    C is 2r3 * 3r4,
    D is 1r3 + 2r3,
    E is 2r3 rdiv 4r9,
    F is (2r3) ^ 3,
    G is (2r3) ^ (-2),
    H is abs(-5r7),
    S is sign(-5r7),
    show_c(r(A, B, C, D, E, F, G, H, S)).

test_arith_div_exact :-
    % In SWI 9.0.4, `/` with a rational operand returns exact rational even when prefer_rationals = false
    W1 is 2r3 / 4r9,
    W2 is 1 / 2r3,
    W3 is 2r3 / 2,
    W4 is 1 / 3,
    show_c(r(W1, W2, W3, W4)).

test_prefer_rationals :-
    set_prolog_flag(prefer_rationals, true),
    P1 is 1 / 3,
    P2 is 2 ^ (-3),
    set_prolog_flag(prefer_rationals, false),
    P3 is 1 / 4,
    show_c(r(P1, P2, P3)).

test_div_mod_and_round :-
    Q is (-7) div 3,
    M is (-7) mod 3,
    F is floor(7r2),
    Ce is ceiling(7r2),
    Tr is truncate(-7r2),
    Ro is round(5r2),
    catch(_ is 7r2 div 1, error(Err, _), true),
    show_c(r(Q, M, F, Ce, Tr, Ro, Err)).

test_compare :-
    (1r3 < 1r2 -> C1 = y ; C1 = n),
    (2r4 =:= 1r2 -> C2 = y ; C2 = n),
    (1r3 =\= 1r2 -> C3 = y ; C3 = n),
    (1r2 =:= 0.5 -> C4 = y ; C4 = n),
    (3r2 >= 1, 3r2 =< 2 -> C5 = y ; C5 = n),
    (1r3 > -1r3 -> C6 = y ; C6 = n),
    show_c(r(C1, C2, C3, C4, C5, C6)).

main :-
    run_case(literals, test_literals),
    run_case(rational3_decompose, test_rational3_decompose),
    run_case(rational3_unbound_q, test_rational3_unbound_q),
    run_case(rationalize, test_rationalize),
    run_case(arith_basic, test_arith_basic),
    run_case(arith_div_exact, test_arith_div_exact),
    run_case(prefer_rationals, test_prefer_rationals),
    run_case(div_mod_and_round, test_div_mod_and_round),
    run_case(compare, test_compare),
    halt.
