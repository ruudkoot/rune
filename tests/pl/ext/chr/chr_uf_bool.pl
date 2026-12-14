:- use_module(library(chr)).
:- use_module(library(lists)).

:- chr_constraint make/1, union/2, find/2, link/2, root/2, arrow/2,
                  and/3, or/3, neg/2.

% Union-find with path compression and union by rank
make(A) <=> root(A, 0).
union(A, B) <=> find(A, X), find(B, Y), link(X, Y).
arrow(A, B) \ find(A, X) <=> find(B, X), arrow(A, X).
root(A, _) \ find(A, X) <=> X = A.
link(A, A) <=> true.
link(A, B), root(A, RA), root(B, RB) <=> RA >= RB |
    arrow(B, A),
    (RA =:= RB -> RA1 is RA + 1 ; RA1 = RA),
    root(A, RA1).
link(A, B), root(A, RA), root(B, RB) <=> RA < RB |
    arrow(A, B),
    root(B, RB).

% Boolean constraint propagation with attributed-variable wakeups
and(0, _, Z) <=> Z = 0.
and(_, 0, Z) <=> Z = 0.
and(1, Y, Z) <=> Y = Z.
and(X, 1, Z) <=> X = Z.
and(X, Y, 1) <=> X = 1, Y = 1.
and(X, X, Z) <=> X = Z.

or(1, _, Z) <=> Z = 1.
or(_, 1, Z) <=> Z = 1.
or(0, Y, Z) <=> Y = Z.
or(X, 0, Z) <=> X = Z.
or(X, Y, 0) <=> X = 0, Y = 0.

neg(0, 1) <=> true.
neg(1, 0) <=> true.
neg(0, X) <=> X = 1.
neg(1, X) <=> X = 0.
neg(X, 0) <=> X = 1.
neg(X, 1) <=> X = 0.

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

test_union_find :-
    make(a), make(b), make(c), make(d), make(e), make(f),
    union(a, b), union(b, c),
    union(d, e), union(e, f),
    find(a, Ra1), find(c, Rc1), find(d, Rd1), find(f, Rf1),
    (Ra1 == Rc1 -> S1 = same ; S1 = diff),
    (Rd1 == Rf1 -> S2 = same ; S2 = diff),
    (Ra1 \== Rd1 -> S3 = diff ; S3 = same),
    union(c, d),
    find(a, Ra2), find(f, Rf2),
    (Ra2 == Rf2 -> S4 = same ; S4 = diff),
    show_c(r(S1, S2, S3, S4)).

test_bool_wakeup :-
    and(X, Y, Z),
    neg(Z, N),
    or(U, V, W),
    neg(W, K),
    N = 0,
    K = 1,
    show_c(r(X, Y, Z, N, U, V, W, K)).

test_bool_contradiction_bt :-
    and(A, B, C),
    (\+ (C = 1, A = 0) -> FailOk = ok ; FailOk = bad),
    % After failed branch, A, B, C must still be unbound and constraint still alive
    (var(A), var(B), var(C) -> StillVar = ok ; StillVar = bad),
    C = 1,
    show_c(r(FailOk, StillVar, A, B, C)).

test_store_backtrack :-
    findall(R,
        (   (and(P, Q, 1), R = b1(P, Q))
        ;   (findall(C, find_chr_constraint(and(_, _, _)), Cs), R = b2(Cs))
        ),
        Res),
    show_c(Res).

main :-
    run_case(union_find, test_union_find),
    run_case(bool_wakeup, test_bool_wakeup),
    run_case(bool_contradiction_bt, test_bool_contradiction_bt),
    run_case(store_backtrack, test_store_backtrack),
    halt.
