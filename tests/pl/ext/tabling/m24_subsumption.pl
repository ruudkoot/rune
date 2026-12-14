% M24: Answer Subsumption differential test suite
% Covers all SWI-Prolog 9.0.4 answer subsumption modes:
%   - min (bound right-recursive cyclic SP, left-recursive cyclic SP, unbound target,
%          negative & float numbers)
%   - max (bound max, numeric max, acyclic DAG longest path)
%   - sum (bound per-key sum, unbound key aggregation)
%   - first, last
%   - lattice(P/3) (acyclic and cyclic bitmask union)
%   - po(P/2) (user-defined better/2, built-in (<)/2, 2D Pareto dominance)

:- use_module(library(lists)).

% Weighted cyclic graph (shorter path a->c->b->d = 6 arrives after a->b = 10)
m24s_wedge(a, b, 10).
m24s_wedge(a, c, 2).
m24s_wedge(c, b, 3).
m24s_wedge(b, a, 1).
m24s_wedge(b, d, 1).
m24s_wedge(c, d, 20).

% 1a. Right-recursive shortest path (bound index args)
:- table m24s_sp_r(_, _, min).
m24s_sp_r(X, Y, D) :- m24s_wedge(X, Y, D).
m24s_sp_r(X, Y, D) :- m24s_wedge(X, Z, W), m24s_sp_r(Z, Y, D1), D is W + D1.

% 1b. Left-recursive shortest path (unbound index arg Y in recursive call)
:- table m24s_sp_l(_, _, min).
m24s_sp_l(X, Y, D) :- m24s_wedge(X, Y, D).
m24s_sp_l(X, Z, D) :- m24s_sp_l(X, Y, D1), m24s_wedge(Y, Z, D2), D is D1 + D2.

% 2a. Numeric min/max (negative integers and floats)
:- table m24s_num_min(_, min).
:- table m24s_num_max(_, max).
m24s_nv(a, -5).
m24s_nv(a, 3).
m24s_nv(a, -10).
m24s_nv(a, 0).
m24s_nv(b, 1.5).
m24s_nv(b, -2.25).
m24s_nv(b, 0.5).
m24s_num_min(K, V) :- m24s_nv(K, V).
m24s_num_max(K, V) :- m24s_nv(K, V).

% 2b. Acyclic DAG longest path (max, right-recursive bound vs left-recursive unbound)
m24s_dag(a, b, 2).
m24s_dag(a, c, 5).
m24s_dag(b, d, 7).
m24s_dag(c, d, 3).

:- table m24s_long_r(_, _, max).
m24s_long_r(X, Y, D) :- m24s_dag(X, Y, D).
m24s_long_r(X, Y, D) :- m24s_dag(X, Z, W), m24s_long_r(Z, Y, D1), D is W + D1.

:- table m24s_long_l(_, _, max).
m24s_long_l(X, Y, D) :- m24s_dag(X, Y, D).
m24s_long_l(X, Z, D) :- m24s_long_l(X, Y, D1), m24s_dag(Y, Z, D2), D is D1 + D2.

% 3. Non-recursive sum
:- table m24s_score(_, sum).
m24s_item(k1, 10).
m24s_item(k1, 25).
m24s_item(k1, 5).
m24s_item(k2, 7).
m24s_score(K, S) :- m24s_item(K, S).

% 4. first and last
:- table m24s_first(_, first).
:- table m24s_last(_, last).
m24s_seq(a, 10).
m24s_seq(a, 20).
m24s_seq(a, 30).
m24s_first(K, V) :- m24s_seq(K, V).
m24s_last(K, V) :- m24s_seq(K, V).

% 5. lattice(P/3): bitwise OR join (acyclic and cyclic graphs)
m24s_or_join(A, B, C) :- C is A \/ B.

:- table m24s_lat_flat(_, lattice(m24s_or_join/3)).
m24s_flat_bit(a, 1).
m24s_flat_bit(a, 2).
m24s_flat_bit(a, 4).
m24s_lat_flat(K, M) :- m24s_flat_bit(K, M).

:- table m24s_lat_cyc(_, lattice(m24s_or_join/3)).
m24s_cbit(n1, 1).
m24s_cbit(n2, 2).
m24s_cbit(n3, 4).
m24s_cedge(n1, n2).
m24s_cedge(n2, n3).
m24s_cedge(n3, n1).
m24s_lat_cyc(X, M) :- m24s_cbit(X, M).
m24s_lat_cyc(X, M) :- m24s_cedge(X, Y), m24s_lat_cyc(Y, M).

% 6. po(P/2): user predicate, built-in (<)/2, and 2D Pareto dominance
m24s_better(X, Y) :- X < Y.
:- table m24s_po_user(_, po(m24s_better/2)).
m24s_cand(a, 5).
m24s_cand(a, 2).
m24s_cand(a, 8).
m24s_cand(a, 1).
m24s_po_user(K, V) :- m24s_cand(K, V).

:- table m24s_po_lt(_, po((<)/2)).
m24s_po_lt(K, V) :- m24s_cand(K, V).

m24s_dom(pt(X1, Y1), pt(X2, Y2)) :-
    X1 =< X2, Y1 =< Y2,
    (X1 < X2 ; Y1 < Y2).
:- table m24s_po_pareto(_, po(m24s_dom/2)).
m24s_po_pareto(a, pt(3, 3)).
m24s_po_pareto(a, pt(1, 5)).
m24s_po_pareto(a, pt(5, 1)).
m24s_po_pareto(a, pt(2, 2)).
m24s_po_pareto(a, pt(4, 4)).

m24s_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m24s_safe(Tag, Goal) :-
    catch(Goal, Err, m24s_emit(Tag, uncaught(Err))).

m24s_run_all :-
    m24s_safe(min_sp_right_rec_bound, (
        findall(D, m24s_sp_r(a, d, D), SPR),
        m24s_emit(min_sp_right_rec_bound, SPR)
    )),

    m24s_safe(min_sp_left_rec_open, (
        findall(Y-D, m24s_sp_l(a, Y, D), SPL1), sort(SPL1, SPL1S),
        m24s_emit(min_sp_left_rec_open, SPL1S)
    )),

    m24s_safe(min_sp_left_rec_bound, (
        findall(D, m24s_sp_l(a, d, D), SPLD),
        m24s_emit(min_sp_left_rec_bound, SPLD)
    )),

    m24s_safe(min_max_numeric, (
        findall(V, m24s_num_min(a, V), NMinA),
        findall(V, m24s_num_min(b, V), NMinB),
        findall(V, m24s_num_max(a, V), NMaxA),
        findall(V, m24s_num_max(b, V), NMaxB),
        m24s_emit(min_max_numeric, r(NMinA, NMinB, NMaxA, NMaxB))
    )),

    m24s_safe(max_dag_right_rec_bound, (
        findall(D, m24s_long_r(a, d, D), LongR),
        m24s_emit(max_dag_right_rec_bound, LongR)
    )),

    m24s_safe(sum_bound_keys, (
        findall(S, m24s_score(k1, S), SumK1),
        findall(S, m24s_score(k2, S), SumK2),
        m24s_emit(sum_bound_keys, r(SumK1, SumK2))
    )),

    m24s_safe(sum_open_key, (
        findall(K-S, m24s_score(K, S), SumAll), sort(SumAll, SumAllS),
        m24s_emit(sum_open_key, SumAllS)
    )),

    m24s_safe(mode_first, (
        findall(V, m24s_first(a, V), FVal),
        m24s_emit(mode_first, FVal)
    )),

    m24s_safe(mode_last, (
        findall(V, m24s_last(a, V), LVal),
        m24s_emit(mode_last, LVal)
    )),

    m24s_safe(lattice_flat, (
        findall(M, m24s_lat_flat(a, M), LatFlat),
        m24s_emit(lattice_flat, LatFlat)
    )),

    m24s_safe(lattice_cyclic, (
        findall(M, m24s_lat_cyc(n1, M), LatCyc),
        m24s_emit(lattice_cyclic, LatCyc)
    )),

    m24s_safe(po_user_pred, (
        findall(V, m24s_po_user(a, V), PoUser),
        m24s_emit(po_user_pred, PoUser)
    )),

    m24s_safe(po_builtin_lt, (
        findall(V, m24s_po_lt(a, V), PoLt),
        m24s_emit(po_builtin_lt, PoLt)
    )),

    m24s_safe(po_pareto, (
        findall(V, m24s_po_pareto(a, V), PoPar),
        m24s_emit(po_pareto, PoPar)
    )).

% Isolated entry point for left-recursive max DAG (known timeout bug on rprolog)
m24s_run_longest_open :-
    findall(Y-D, m24s_long_l(a, Y, D), L), sort(L, S),
    m24s_emit(max_dag_left_rec_open, S).
