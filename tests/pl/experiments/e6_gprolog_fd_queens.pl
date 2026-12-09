% E6 (GNU Prolog native FD): 8-Queens all 92 solutions for gprolog comparison.

n_queens(N, Qs) :-
    length(Qs, N),
    fd_domain(Qs, 1, N),
    fd_all_different(Qs),
    safe_queens(Qs).

safe_queens([]).
safe_queens([Q|Qs]) :-
    safe_queens(Qs, Q, 1),
    safe_queens(Qs).

safe_queens([], _, _).
safe_queens([Q|Qs], Q0, D0) :-
    Q0 - Q #\= D0,
    Q - Q0 #\= D0,
    D1 is D0 + 1,
    safe_queens(Qs, Q0, D1).

run_gprolog_queens_fd :-
    findall(Qs, (n_queens(8, Qs), fd_labeling(Qs, [variable_method(first_fail)])), Sols),
    length(Sols, Cnt),
    write('queens8_gprolog_fd='), write(Cnt), nl.
