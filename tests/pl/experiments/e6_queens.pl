% E6.2: 8-Queens all 92 solutions repeated 5 times (460 solutions).

my_select(X, [X|Xs], Xs).
my_select(X, [Y|Ys], [Y|Zs]) :-
    my_select(X, Ys, Zs).

no_attack([], _, _).
no_attack([Y|Ys], Q, D) :-
    abs(Q - Y) =\= D,
    D1 is D + 1,
    no_attack(Ys, Q, D1).

queens_loop([], Safe, Safe).
queens_loop(Unplaced, Safe, Qs) :-
    my_select(Q, Unplaced, Rest),
    no_attack(Safe, Q, 1),
    queens_loop(Rest, [Q|Safe], Qs).

my_length([], Acc, Acc).
my_length([_|T], Acc, Out) :-
    Acc1 is Acc + 1,
    my_length(T, Acc1, Out).

rep_queens(0, Acc, Acc) :- !.
rep_queens(N, Acc, Out) :-
    findall(Qs, queens_loop([1,2,3,4,5,6,7,8], [], Qs), All),
    my_length(All, 0, C),
    Acc1 is Acc + C,
    N1 is N - 1,
    rep_queens(N1, Acc1, Out).

run_e6_queens :-
    rep_queens(5, 0, Total),
    write('queens_total='), write(Total), nl.
