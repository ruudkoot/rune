% E7 Quintus/SWI entry module combining lists, clpfd, tabling, and 3 user modules.
:- use_module(library(lists)).
:- use_module(graph_mod).
:- use_module(solver_mod).
:- use_module(format_mod).

run_app :-
    findall(X-Y, reach(X, Y), Ps),
    length(Ps, RCnt),
    fib_t(20, F20),
    solve_queens_count(6, Q6),
    solve_smm(Smm),
    report(RCnt, F20, Q6, Smm).
