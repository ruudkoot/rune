% Reference ISO Prolog kernels matching Mid experiments E1 and E2
% Identical algorithms and iteration counts:
%   - nrev(30) x 1000 (checksum = 4960000)
%   - queens(8) all 92 solutions x 50 (solutions = 4600)
%   - deriv x 10000 (checksum = 1340000)

% --- E1: Naive Reverse ---
nrev([], []).
nrev([X|Xs], R) :-
    nrev(Xs, Ys),
    my_append(Ys, [X], R).

my_append([], Ys, Ys).
my_append([X|Xs], Ys, [X|Zs]) :-
    my_append(Xs, Ys, Zs).

mk_list(K, N, []) :-
    K > N, !.
mk_list(K, N, [K|T]) :-
    K1 is K + 1,
    mk_list(K1, N, T).

list_check([], _, Acc, Acc).
list_check([H|T], Pos, Acc, Out) :-
    Acc1 is Acc + Pos * H,
    Pos1 is Pos + 1,
    list_check(T, Pos1, Acc1, Out).

bench_nrev(0, _, Acc, Acc) :- !.
bench_nrev(I, L, Acc, Out) :-
    nrev(L, R),
    list_check(R, 1, 0, Chk),
    Acc1 is Acc + Chk,
    I1 is I - 1,
    bench_nrev(I1, L, Acc1, Out).

run_nrev :-
    mk_list(1, 30, L30),
    bench_nrev(1000, L30, 0, Chk),
    write('nrev_checksum='), write(Chk), nl.

% --- E1c: 8-Queens All-Solutions ---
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

count_queens(Board, N) :-
    findall(Qs, queens_loop(Board, [], Qs), All),
    my_length(All, 0, N).

my_length([], Acc, Acc).
my_length([_|T], Acc, Out) :-
    Acc1 is Acc + 1,
    my_length(T, Acc1, Out).

bench_queens(0, _, Acc, Acc) :- !.
bench_queens(I, Board, Acc, Out) :-
    count_queens(Board, N),
    Acc1 is Acc + N,
    I1 is I - 1,
    bench_queens(I1, Board, Acc1, Out).

run_queens :-
    mk_list(1, 8, Board),
    bench_queens(50, Board, 0, Total),
    write('queens_solutions='), write(Total), nl.

% --- E2: Symbolic Differentiation (deriv/3) ---
deriv(x, x, 1) :- !.
deriv(N, _, 0) :- integer(N), !.
deriv(add(U, W), X, add(DU, DW)) :- !,
    deriv(U, X, DU),
    deriv(W, X, DW).
deriv(sub(U, W), X, sub(DU, DW)) :- !,
    deriv(U, X, DU),
    deriv(W, X, DW).
deriv(mul(U, W), X, add(mul(DU, W), mul(U, DW))) :- !,
    deriv(U, X, DU),
    deriv(W, X, DW).
deriv(pow(U, N), X, mul(mul(N, pow(U, Nm1)), DU)) :- !,
    Nm1 is N - 1,
    deriv(U, X, DU).
deriv(neg(U), X, neg(DU)) :- !,
    deriv(U, X, DU).
deriv(_, _, 0).

expr_size(x, 1) :- !.
expr_size(N, S) :- integer(N), !, S is N + 2.
expr_size(add(A, B), S) :- !, expr_size(A, SA), expr_size(B, SB), S is 1 + SA + SB.
expr_size(sub(A, B), S) :- !, expr_size(A, SA), expr_size(B, SB), S is 2 + SA + SB.
expr_size(mul(A, B), S) :- !, expr_size(A, SA), expr_size(B, SB), S is 3 + SA + SB.
expr_size(pow(A, B), S) :- !, expr_size(A, SA), expr_size(B, SB), S is 5 + SA + SB.
expr_size(neg(A), S) :- !, expr_size(A, SA), S is 6 + SA.
expr_size(_, 0).

bench_deriv(0, _, Acc, Acc) :- !.
bench_deriv(I, E, Acc, Out) :-
    deriv(E, x, D),
    expr_size(D, S),
    Acc1 is Acc + S,
    I1 is I - 1,
    bench_deriv(I1, E, Acc1, Out).

run_deriv :-
    XX = mul(x, x),
    E = add(mul(add(add(XX, mul(2, x)), 1), add(XX, x)), add(neg(pow(x, 3)), XX)),
    bench_deriv(10000, E, 0, Chk),
    write('deriv_checksum='), write(Chk), nl.
