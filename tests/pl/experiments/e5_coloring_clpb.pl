% E5.2 (CLP(B)): Graph 3-coloring of cube graph Q3 (count all colorings)
% + Pigeonhole PHP(4,3) UNSAT via library(clpb) (lib/bdd over Link.unitCode).
:- use_module(library(clpb)).

edge_diff([A1, B1, C1], [A2, B2, C2], ~(A1 * A2) * ~(B1 * B2) * ~(C1 * C2)).

cube_3color_count(Count) :-
    V0 = [V0a, V0b, V0c], V1 = [V1a, V1b, V1c],
    V2 = [V2a, V2b, V2c], V3 = [V3a, V3b, V3c],
    V4 = [V4a, V4b, V4c], V5 = [V5a, V5b, V5c],
    V6 = [V6a, V6b, V6c], V7 = [V7a, V7b, V7c],
    edge_diff(V0, V1, E01), edge_diff(V1, V2, E12),
    edge_diff(V2, V3, E23), edge_diff(V3, V0, E30),
    edge_diff(V4, V5, E45), edge_diff(V5, V6, E56),
    edge_diff(V6, V7, E67), edge_diff(V7, V4, E74),
    edge_diff(V0, V4, E04), edge_diff(V1, V5, E15),
    edge_diff(V2, V6, E26), edge_diff(V3, V7, E37),
    Expr = card([1], V0) * card([1], V1) * card([1], V2) * card([1], V3) *
           card([1], V4) * card([1], V5) * card([1], V6) * card([1], V7) *
           E01 * E12 * E23 * E30 * E45 * E56 * E67 * E74 *
           E04 * E15 * E26 * E37,
    sat_count(Expr, Count).

php43_status(Status) :-
    (   \+ (sat(card([1], [P11, P12, P13])),
            sat(card([1], [P21, P22, P23])),
            sat(card([1], [P31, P32, P33])),
            sat(card([1], [P41, P42, P43])),
            sat(card([0, 1], [P11, P21, P31, P41])),
            sat(card([0, 1], [P12, P22, P32, P42])),
            sat(card([0, 1], [P13, P23, P33, P43])))
    ->  Status = unsat
    ;   Status = sat
    ).

run_e5_coloring_clpb :-
    cube_3color_count(Cnt),
    php43_status(Php),
    write('clpb_cube_php='), write(r(Cnt, Php)), nl.
