% E7 Quintus/SWI module 1: tabled cyclic graph reachability and Fibonacci.
:- module(graph_mod, [reach/2, fib_t/2]).

edge(1, 2). edge(2, 3). edge(3, 4). edge(4, 5). edge(5, 1).
edge(2, 6). edge(6, 7). edge(7, 3).

:- table reach/2.
reach(X, Y) :- edge(X, Y).
reach(X, Z) :- reach(X, Y), edge(Y, Z).

:- table fib_t/2.
fib_t(0, 0) :- !.
fib_t(1, 1) :- !.
fib_t(N, F) :-
    N > 1,
    N1 is N - 1,
    N2 is N - 2,
    fib_t(N1, F1),
    fib_t(N2, F2),
    F is F1 + F2.
