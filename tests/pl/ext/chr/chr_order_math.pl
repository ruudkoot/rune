:- use_module(library(chr)).
:- use_module(library(lists)).

:- chr_constraint leq/2, gcd/1, upto/1, prime/1.

% Partial order leq/2 (reflexivity, antisymmetry, idempotence, transitivity)
refl  @ leq(X, X) <=> true.
anti  @ leq(X, Y), leq(Y, X) <=> X = Y.
idem  @ leq(X, Y) \ leq(X, Y) <=> true.
trans @ leq(X, Y), leq(Y, Z) ==> leq(X, Z).

% GCD via simpagation
gcd_zero @ gcd(0) <=> true.
gcd_step @ gcd(N) \ gcd(M) <=> N =< M | L is M mod N, gcd(L).

% Primes sieve via simpagation
sieve_done @ upto(1) <=> true.
sieve_gen  @ upto(N) <=> N > 1 | N1 is N - 1, prime(N), upto(N1).
sieve_drop @ prime(I) \ prime(J) <=> 0 =:= J mod I | true.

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

test_leq_cycle :-
    leq(A, B), leq(B, C), leq(C, A),
    A = 42,
    findall(L, find_chr_constraint(leq(L, _)), Rem),
    show_c(r(A, B, C, Rem)).

test_leq_trans_history :-
    leq(P, Q), leq(Q, R), leq(P, Q),
    findall(leq(U, V), find_chr_constraint(leq(U, V)), Cs),
    length(Cs, N),
    (   leq(R, P), P = 7
    ->  Res = collapsed(P, Q, R)
    ;   Res = fail
    ),
    show_c(r(N, Res)).

test_gcd :-
    findall(Gs, (gcd(94017), gcd(1155), gcd(2035), findall(G, find_chr_constraint(gcd(G)), Gs)), [G1]),
    findall(Gs, (gcd(48), gcd(18), gcd(30), findall(G, find_chr_constraint(gcd(G)), Gs)), [G2]),
    show_c(r(G1, G2)).

test_primes :-
    findall(Ps, (upto(30), findall(P, find_chr_constraint(prime(P)), Ps0), sort(Ps0, Ps)), [Primes]),
    show_c(Primes).

main :-
    run_case(leq_cycle, test_leq_cycle),
    run_case(leq_trans_history, test_leq_trans_history),
    run_case(gcd, test_gcd),
    run_case(primes, test_primes),
    halt.
