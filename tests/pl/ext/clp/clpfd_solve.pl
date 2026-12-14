:- use_module(library(clpfd)).
:- use_module(library(lists)).

show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   atom(T) -> writeq(T)
    ;   number(T) -> write(T)
    ;   is_proper_list(T) -> write('['), show_list(T), write(']')
    ;   T =.. [F|Args],
        writeq(F), write('('), show_list(Args), write(')')
    ).

is_proper_list(X) :- var(X), !, fail.
is_proper_list([]).
is_proper_list([_|T]) :- is_proper_list(T).

show_list([]).
show_list([X]) :- !, show_c(X).
show_list([X|Xs]) :- show_c(X), write(','), show_list(Xs).

run_case(Tag, Goal) :-
    write(Tag), write(': '),
    catch(
        (   call(Goal)
        ->  true
        ;   write('FAIL')
        ),
        E,
        (write('ERR('), show_err(E), write(')'))
    ),
    nl.

show_err(error(Formal, _)) :- !, show_c(Formal).
show_err(Other) :- show_c(Other).

% N-Queens
n_queens(N, Qs) :-
    length(Qs, N),
    Qs ins 1..N,
    safe_queens(Qs).

safe_queens([]).
safe_queens([Q|Qs]) :-
    safe_queens(Qs, Q, 1),
    safe_queens(Qs).

safe_queens([], _, _).
safe_queens([Q|Qs], Q0, D0) :-
    Q0 #\= Q,
    abs(Q0 - Q) #\= D0,
    D1 is D0 + 1,
    safe_queens(Qs, Q0, D1).

% SEND + MORE = MONEY
send_more_money([S,E,N,D,M,O,R,Y]) :-
    Vars = [S,E,N,D,M,O,R,Y],
    Vars ins 0..9,
    all_different(Vars),
    S #\= 0, M #\= 0,
    1000*S + 100*E + 10*N + D
    + 1000*M + 100*O + 10*R + E
    #= 10000*M + 1000*O + 100*N + 10*E + Y,
    labeling([ff], Vars).

% Sudoku 4x4
sudoku4(Rows) :-
    Rows = [
      [1, _, _, 4],
      [_, _, 1, _],
      [_, 1, _, _],
      [4, _, _, 1]
    ],
    append(Rows, Vs), Vs ins 1..4,
    all_distinct_rows(Rows),
    transpose(Rows, Cols),
    all_distinct_rows(Cols),
    Rows = [[A1,A2,A3,A4],[B1,B2,B3,B4],[C1,C2,C3,C4],[D1,D2,D3,D4]],
    all_distinct([A1,A2,B1,B2]),
    all_distinct([A3,A4,B3,B4]),
    all_distinct([C1,C2,D1,D2]),
    all_distinct([C3,C4,D3,D4]),
    labeling([ffc, bisect], Vs).

all_distinct_rows([]).
all_distinct_rows([R|Rs]) :- all_distinct(R), all_distinct_rows(Rs).

test_labeling_strategies :-
    findall(X, (X in 1..3, indomain(X)), Ind),
    findall([A, B], (A in 1..2, B in 1..2, A #\= B, labeling([down], [A, B])), Down),
    findall([A, B], (A in 1..2, B in 1..2, A #\= B, labeling([min, bisect], [A, B])), MinBi),
    findall([A, B], (A in 1..2, B in 1..2, A #\= B, labeling([max, up], [A, B])), MaxUp),
    % Branch-and-bound min(E) & max(E)
    OX in 1..5, OY in 1..5,
    OX + 2*OY #>= 8,
    once(labeling([min(3*OX + OY)], [OX, OY])),
    MinObj is 3*OX + OY,
    MX in 1..5, MY in 1..5,
    MX + MY #=< 6,
    once(labeling([max(2*MX + 3*MY)], [MX, MY])),
    MaxObj is 2*MX + 3*MY,
    show_c(r(Ind, Down, MinBi, MaxUp, MinObj, OX, OY, MaxObj, MX, MY)).

test_nqueens8 :-
    findall(Qs, (n_queens(8, Qs), labeling([ff], Qs)), Sols),
    length(Sols, Cnt),
    show_c(Cnt).

test_send_more_money :-
    findall(S, send_more_money(S), Sols),
    show_c(Sols).

test_sudoku4 :-
    findall(R, sudoku4(R), Sols),
    show_c(Sols).

main :-
    run_case(labeling_strategies, test_labeling_strategies),
    run_case(nqueens8, test_nqueens8),
    run_case(send_more_money, test_send_more_money),
    run_case(sudoku4, test_sudoku4),
    halt.
