% E5.2 (Pure Prolog): Graph 3-coloring of cube graph Q3 (count all colorings)
% + Pigeonhole PHP(4,3) UNSAT via pure-Prolog enumeration/backtracking.

color(0).
color(1).
color(2).

bit(0).
bit(1).

cube_3color_assign(c(C0, C1, C2, C3, C4, C5, C6, C7)) :-
    color(C0), color(C1), color(C2), color(C3),
    color(C4), color(C5), color(C6), color(C7),
    C0 =\= C1, C1 =\= C2, C2 =\= C3, C3 =\= C0,
    C4 =\= C5, C5 =\= C6, C6 =\= C7, C7 =\= C4,
    C0 =\= C4, C1 =\= C5, C2 =\= C6, C3 =\= C7.

php43_bool_sat :-
    bit(P11), bit(P12), bit(P13), P11 + P12 + P13 =:= 1,
    bit(P21), bit(P22), bit(P23), P21 + P22 + P23 =:= 1,
    bit(P31), bit(P32), bit(P33), P31 + P32 + P33 =:= 1,
    bit(P41), bit(P42), bit(P43), P41 + P42 + P43 =:= 1,
    P11 + P21 + P31 + P41 =< 1,
    P12 + P22 + P32 + P42 =< 1,
    P13 + P23 + P33 + P43 =< 1.

my_length([], Acc, Acc).
my_length([_|T], Acc, Out) :-
    Acc1 is Acc + 1,
    my_length(T, Acc1, Out).

run_e5_coloring_pure :-
    findall(C, cube_3color_assign(C), Sols),
    my_length(Sols, 0, Cnt),
    (\+ php43_bool_sat -> Php = unsat ; Php = sat),
    write('pure_cube_php='), write(r(Cnt, Php)), nl.
