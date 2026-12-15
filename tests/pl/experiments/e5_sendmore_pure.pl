% E5.3a (Pure Prolog): SEND + MORE = MONEY via column-wise backtracking.

my_select(X, [X|Xs], Xs).
my_select(X, [Y|Ys], [Y|Zs]) :-
    my_select(X, Ys, Zs).

send_more_pure([S,E,N,D,M,O,R,Y]) :-
    Digits0 = [0,1,2,3,4,5,6,7,8,9],
    my_select(D, Digits0, D1),
    my_select(E, D1, D2),
    Y is (D + E) mod 10,
    C1 is (D + E) // 10,
    my_select(Y, D2, D3),
    my_select(N, D3, D4),
    my_select(R, D4, D5),
    E =:= (N + R + C1) mod 10,
    C2 is (N + R + C1) // 10,
    my_select(O, D5, D6),
    N =:= (E + O + C2) mod 10,
    C3 is (E + O + C2) // 10,
    my_select(S, D6, D7), S =\= 0,
    my_select(M, D7, _), M =\= 0,
    O =:= (S + M + C3) mod 10,
    M =:= (S + M + C3) // 10.

run_e5_sendmore_pure :-
    findall(S, send_more_pure(S), Sols),
    write('sendmore_pure='), write(Sols), nl.
