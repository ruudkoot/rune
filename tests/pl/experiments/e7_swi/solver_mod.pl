% E7 Quintus/SWI module 2: CLP(FD) constraint solver wrappers using library(clpfd) & library(lists).
:- module(solver_mod, [solve_queens_count/2, solve_smm/1]).
:- use_module(library(clpfd)).
:- use_module(library(lists)).

safe_q([]).
safe_q([Q|Qs]) :- safe_q(Qs, Q, 1), safe_q(Qs).

safe_q([], _, _).
safe_q([Q|Qs], Q0, D) :-
    abs(Q0 - Q) #\= D,
    D1 is D + 1,
    safe_q(Qs, Q0, D1).

solve_queens_count(N, Cnt) :-
    findall(Qs, (length(Qs, N), Qs ins 1..N, all_distinct(Qs), safe_q(Qs), labeling([ff], Qs)), Sols),
    length(Sols, Cnt).

solve_smm([S,E,N,D,M,O,R,Y]) :-
    Vars = [S,E,N,D,M,O,R,Y],
    Vars ins 0..9,
    all_distinct(Vars),
    S #\= 0, M #\= 0,
    1000*S + 100*E + 10*N + D + 1000*M + 100*O + 10*R + E
    #= 10000*M + 1000*O + 100*N + 10*E + Y,
    labeling([ff], Vars).
