% E5.1 (Pure Prolog): 8-Queens all 92 solutions — both generate-and-test
% (40,320 permutations) and incremental select/no_attack backtracking.

my_select(X, [X|Xs], Xs).
my_select(X, [Y|Ys], [Y|Zs]) :-
    my_select(X, Ys, Zs).

my_perm([], []).
my_perm(L, [H|T]) :-
    my_select(H, L, R),
    my_perm(R, T).

no_attack([], _, _).
no_attack([Y|Ys], Q, D) :-
    abs(Q - Y) =\= D,
    D1 is D + 1,
    no_attack(Ys, Q, D1).

safe_board([]).
safe_board([Q|Qs]) :-
    no_attack(Qs, Q, 1),
    safe_board(Qs).

queens_gt(Qs) :-
    my_perm([1,2,3,4,5,6,7,8], Qs),
    safe_board(Qs).

queens_bt([], Safe, Safe).
queens_bt(Unplaced, Safe, Qs) :-
    my_select(Q, Unplaced, Rest),
    no_attack(Safe, Q, 1),
    queens_bt(Rest, [Q|Safe], Qs).

my_length([], Acc, Acc).
my_length([_|T], Acc, Out) :-
    Acc1 is Acc + 1,
    my_length(T, Acc1, Out).

run_e5_queens_gt :-
    findall(Qs, queens_gt(Qs), Sols),
    my_length(Sols, 0, Cnt),
    write('queens8_pure_gt='), write(Cnt), nl.

run_e5_queens_bt :-
    findall(Qs, queens_bt([1,2,3,4,5,6,7,8], [], Qs), Sols),
    my_length(Sols, 0, Cnt),
    write('queens8_pure_bt='), write(Cnt), nl.
