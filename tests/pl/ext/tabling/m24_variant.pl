% M24: Variant SLG Tabling differential test suite
% Covers:
%   - Left-recursive cyclic path/2 (3-cycle, diamond, self-loop, disconnected;
%     ground and non-ground queries, deduplication counts)
%   - Double-recursive dpath/2
%   - Mutually recursive 2-node (even/odd) and 3-node (p/q/r) SCCs
%   - Memoized Fibonacci fib(30, F)
%   - Variant canonicalization (shared vars vs distinct vars, compounds)
%   - `:- table (v1/1, v2/1) as variant.` and left-recursive DCG tabling

:- use_module(library(lists)).

:- table m24v_path/2.
m24v_edge(a, b).
m24v_edge(b, c).
m24v_edge(c, a).
m24v_edge(d1, d2).
m24v_edge(d1, d3).
m24v_edge(d2, d4).
m24v_edge(d3, d4).
m24v_edge(s, s).
m24v_edge(u, v).

m24v_path(X, Y) :- m24v_edge(X, Y).
m24v_path(X, Z) :- m24v_path(X, Y), m24v_edge(Y, Z).

% Double recursion
:- table m24v_dpath/2.
m24v_dedge(a, b).
m24v_dedge(b, c).
m24v_dedge(c, a).

m24v_dpath(X, Y) :- m24v_dedge(X, Y).
m24v_dpath(X, Y) :- m24v_dpath(X, Z), m24v_dpath(Z, Y).

% 3-node mutual cycle SCC
:- table m24v_p/1, m24v_q/1, m24v_r/1.
m24v_p(X) :- m24v_base_p(X).
m24v_p(X) :- m24v_q(X).
m24v_q(X) :- m24v_r(X).
m24v_r(X) :- m24v_p(X).
m24v_r(X) :- m24v_base_r(X).
m24v_base_p(1).
m24v_base_p(2).
m24v_base_r(3).

% 2-node mutual recursion (even/odd)
:- table m24v_even/1, m24v_odd/1.
m24v_even(0).
m24v_even(N) :- N > 0, N1 is N - 1, m24v_odd(N1).
m24v_odd(N) :- N > 0, N1 is N - 1, m24v_even(N1).

% Memoized Fibonacci
:- table m24v_fib/2.
m24v_fib(0, 0) :- !.
m24v_fib(1, 1) :- !.
m24v_fib(N, F) :-
    N > 1,
    N1 is N - 1,
    N2 is N - 2,
    m24v_fib(N1, F1),
    m24v_fib(N2, F2),
    F is F1 + F2.

% Variant canonicalization (shared vars, distinct vars, compounds)
:- table m24v_pair/2.
m24v_pair(a, a).
m24v_pair(a, b).
m24v_pair(b, b).
m24v_pair(f(1, 2), f(2, 1)).
m24v_pair(f(3, 3), f(3, 3)).

% Explicit `as variant` syntax
:- table (m24v_v1/1, m24v_v2/1) as variant.
m24v_v1(a).
m24v_v1(X) :- m24v_v2(X).
m24v_v2(b).
m24v_v2(X) :- m24v_v1(X).

% Left-recursive DCG tabling
:- table m24v_expr//1.
m24v_expr(N) --> [N], { integer(N) }.
m24v_expr(E) --> m24v_expr(A), [+], m24v_expr(B), { E is A + B }.

m24v_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m24v_run_all :-
    % 1. Left-recursive cyclic path/2
    findall(Y, m24v_path(a, Y), L1), sort(L1, S1), length(L1, N1),
    m24v_emit(path_cycle_a, r(N1, S1)),
    findall(Y, m24v_path(d1, Y), L2), sort(L2, S2), length(L2, N2),
    m24v_emit(path_diamond_d1, r(N2, S2)),
    findall(Y, m24v_path(s, Y), L3), sort(L3, S3), length(L3, N3),
    m24v_emit(path_self_loop, r(N3, S3)),
    findall(X-Y, m24v_path(X, Y), L4), sort(L4, S4), length(L4, N4),
    m24v_emit(path_all_pairs, r(N4, S4)),
    (m24v_path(a, c) -> G1 = true ; G1 = false),
    (m24v_path(a, a) -> G2 = true ; G2 = false),
    (m24v_path(a, u) -> G3 = true ; G3 = false),
    (m24v_path(d1, d4) -> G4 = true ; G4 = false),
    m24v_emit(path_ground, r(G1, G2, G3, G4)),

    % 2. Double recursion
    findall(Y, m24v_dpath(a, Y), DL1), sort(DL1, DS1), length(DL1, DN1),
    findall(X-Y, m24v_dpath(X, Y), DL2), sort(DL2, DS2), length(DL2, DN2),
    m24v_emit(dpath_double_rec, r(DN1, DS1, DN2, DS2)),

    % 3. 3-node mutual cycle SCC
    findall(X, m24v_p(X), PL), sort(PL, PS),
    findall(X, m24v_q(X), QL), sort(QL, QS),
    findall(X, m24v_r(X), RL), sort(RL, RS),
    m24v_emit(scc_3node, r(PS, QS, RS)),

    % 4. 2-node mutual recursion even/odd
    (m24v_even(10) -> E10 = true ; E10 = false),
    (m24v_even(9) -> E9 = true ; E9 = false),
    (m24v_odd(9) -> O9 = true ; O9 = false),
    (m24v_odd(10) -> O10 = true ; O10 = false),
    m24v_emit(scc_2node_even_odd, r(E10, E9, O9, O10)),

    % 5. Fibonacci memoization
    m24v_fib(30, F30),
    m24v_emit(fib_30, F30),

    % 6. Variant canonicalization (shared vars, distinct vars, compounds)
    findall(X, m24v_pair(X, X), Same), sort(Same, SameS),
    findall(X-Y, m24v_pair(X, Y), All), sort(All, AllS),
    findall(A-B, m24v_pair(f(A, B), f(B, A)), Comp), sort(Comp, CompS),
    m24v_emit(variant_canon, r(SameS, AllS, CompS)),

    % 7. Explicit `as variant` and DCG left-recursive tabling
    findall(X, m24v_v1(X), VL), sort(VL, VS),
    findall(E, phrase(m24v_expr(E), [1, +, 2, +, 3]), EL), sort(EL, ES),
    m24v_emit(as_variant_and_dcg, r(VS, ES)).
