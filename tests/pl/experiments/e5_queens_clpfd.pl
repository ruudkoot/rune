% E5.1 (CLP(FD)): 8-Queens all 92 solutions via library(clpfd) (lib/fd over Link.unitCode).
:- use_module(library(clpfd)).
:- use_module(library(lists)).

n_queens(N, Qs) :-
    length(Qs, N),
    Qs ins 1..N,
    all_distinct(Qs),
    safe_queens(Qs).

safe_queens([]).
safe_queens([Q|Qs]) :-
    safe_queens(Qs, Q, 1),
    safe_queens(Qs).

safe_queens([], _, _).
safe_queens([Q|Qs], Q0, D0) :-
    abs(Q0 - Q) #\= D0,
    D1 is D0 + 1,
    safe_queens(Qs, Q0, D1).

run_e5_queens_clpfd :-
    findall(Qs, (n_queens(8, Qs), labeling([ff], Qs)), Sols),
    length(Sols, Cnt),
    write('queens8_clpfd='), write(Cnt), nl.
