% E6.11 (SLG Tabling): cyclic 12-node graph path/2 (144 pairs),
% memoized fib(30) = 832040, and win/1 Well-Founded Semantics game graph.
:- use_module(library(lists)).

% 1. Cyclic 12-node graph with chords (strongly connected -> 12*12 = 144 pairs)
g_edge(1, 2).   g_edge(2, 3).   g_edge(3, 4).   g_edge(4, 5).
g_edge(5, 6).   g_edge(6, 7).   g_edge(7, 8).   g_edge(8, 9).
g_edge(9, 10).  g_edge(10, 11). g_edge(11, 12). g_edge(12, 1).
g_edge(1, 5).   g_edge(4, 9).   g_edge(8, 2).

:- table g_path/2.
g_path(X, Y) :- g_edge(X, Y).
g_path(X, Z) :- g_path(X, Y), g_edge(Y, Z).

% 2. Memoized Fibonacci
:- table t_fib/2.
t_fib(0, 0) :- !.
t_fib(1, 1) :- !.
t_fib(N, F) :-
    N > 1,
    N1 is N - 1,
    N2 is N - 2,
    t_fib(N1, F1),
    t_fib(N2, F2),
    F is F1 + F2.

% 3. Well-Founded Semantics win/1 game graph
move(w1, d).
move(l1, w1).
move(w2, l1).
move(c1, c2).
move(c2, c1).
move(u1, c1).
move(u1, w1).
move(w3, c1).
move(w3, d).

:- table win/1.
win(X) :- move(X, Y), tnot(win(Y)).

classify(G, S) :-
    (   call_delays(G, D)
    ->  ( D == true -> S = true ; S = undef )
    ;   S = false
    ).

run_e6_tabling :-
    findall(X-Y, g_path(X, Y), Pairs),
    length(Pairs, PairCnt),
    t_fib(30, F30),
    classify(win(w1), S1),
    classify(win(l1), S2),
    classify(win(w2), S3),
    classify(win(c1), S4),
    classify(win(u1), S5),
    classify(win(w3), S6),
    write('tabling='), write(r(PairCnt, F30, S1, S2, S3, S4, S5, S6)), nl.
