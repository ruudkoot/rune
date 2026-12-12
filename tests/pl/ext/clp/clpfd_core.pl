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

test_arith_ops :-
    X in 1..10, Y in 1..10,
    X + Y #= 11, X * 2 #=< Y + 5,
    fd_dom(X, DX), fd_inf(X, IX), fd_sup(X, SX), fd_size(X, SzX),
    A #= -7, B #= 3,
    Q1 #= A // B, R1 #= A rem B, Q2 #= A div B, M2 #= A mod B,
    P #= 2 ^ 10, Mn #= min(A, B), Mx #= max(A, B), Ab #= abs(A),
    % Unbounded & bignum domains
    U in inf..5, U #>= 3, fd_dom(U, DU),
    Big in 1000000000000000000000..1000000000000000000002,
    Big #> 1000000000000000000000,
    findall(Big, label([Big]), Bigs),
    show_c(r(DX, IX, SX, SzX, Q1, R1, Q2, M2, P, Mn, Mx, Ab, DU, Bigs)).

test_reification :-
    A in 1..3, B in 1..3,
    (A #= B) #<==> Eq,
    (A #< B) #==> (B #= 3),
    ((A #= 1) #\/ (B #= 1)) #<== (A + B #= 2),
    (#\ (A #= 2 #/\ B #= 2)),
    findall(t(A, B, Eq), label([A, B, Eq]), Sols),
    show_c(Sols).

test_fdsets_reflect :-
    Z in (1..3) \/ (7..9),
    (fd_var(Z) -> Fv1 = y ; Fv1 = n),
    (\+ fd_var(5) -> Fv2 = y ; Fv2 = n),
    fd_set(Z, S1),
    (is_fdset(S1) -> IsS = y ; IsS = n),
    empty_fdset(Empty),
    fdset_interval(Iv, 2, 5),
    fdset_singleton(Sing, 8),
    list_to_fdset([2, 3, 8], S2),
    fdset_intersection(S1, S2, SI),
    fdset_to_list(SI, IL),
    fdset_union(S1, S2, SU),
    fdset_size(SU, USz),
    fdset_subtract(S1, S2, SSub),
    fdset_to_list(SSub, SubL),
    fdset_min(S1, SMin), fdset_max(S1, SMax),
    fdset_add_element(Sing, 9, S89),
    fdset_del_element(S89, 8, S9),
    fdset_to_list(S9, L9),
    (fdset_disjoint(Empty, S1), fdset_subset(SI, S1), fdset_member(3, S1), fdset_eq(SI, SI) -> Preds = ok ; Preds = bad),
    fdset_complement(Iv, CompIv),
    (fdset_member(1, CompIv), \+ fdset_member(3, CompIv), fdset_member(6, CompIv) -> CompOk = ok ; CompOk = bad),
    W in_set SI, fd_dom(W, DW),
    show_c(r(Fv1, Fv2, IsS, IL, USz, SubL, SMin, SMax, L9, Preds, CompOk, DW)).

test_all_diff_distinct :-
    % all_different
    AD = [A1, A2, A3], AD ins 1..3,
    all_different(AD),
    findall(AD, label(AD), AdSols),
    length(AdSols, AdCnt),
    % all_distinct Hall-set pruning before labeling
    H1 in 1..2, H2 in 1..2, H3 in 1..3,
    all_distinct([H1, H2, H3]),
    show_c(r(AdCnt, H3)).

test_gcc :-
    Vs = [G1, G2, G3, G4], Vs ins 0..2,
    global_cardinality(Vs, [0-2, 1-1, 2-1]),
    findall(Vs, label(Vs), Sols2), length(Sols2, C2),
    Ws = [W1, W2, W3], Ws ins 1..3,
    global_cardinality(Ws, [1-1, 2-1, 3-1], [consistency(domain)]),
    findall(Ws, label(Ws), Sols3), length(Sols3, C3),
    show_c(r(C2, C3)).

test_element_tuples :-
    EIdx in 1..4,
    element(EIdx, [10, 20, 30, 40], EVal),
    EVal #> 25,
    findall(p(EIdx, EVal), label([EIdx, EVal]), ElSols),
    TX in 1..3, TY in 1..3,
    tuples_in([[TX, TY]], [[1, 2], [2, 3], [3, 1]]),
    TX #< TY,
    findall(p(TX, TY), label([TX, TY]), TupSols),
    show_c(r(ElSols, TupSols)).

test_scalar_sum :-
    SC = [SC1, SC2, SC3], SC ins 1..5,
    scalar_product([2, 3, 5], SC, #=, 20),
    sum(SC, #=, 6),
    findall(SC, label(SC), ScSols),
    show_c(ScSols).

test_scheduling_packing :-
    % cumulative/1
    C1S1 in 0..3, C1S2 in 0..3,
    cumulative([task(C1S1, 2, _, 1, 1), task(C1S2, 2, _, 1, 2)]),
    C1S1 #=< C1S2,
    findall(p(C1S1, C1S2), label([C1S1, C1S2]), Cum1),
    % cumulative/2
    S1 in 0..5, S2 in 0..5,
    cumulative([task(S1, 3, _, 2, 1), task(S2, 2, _, 2, 2)], [limit(3)]),
    S1 #=< S2,
    findall(p(S1, S2), label([S1, S2]), Cum2), length(Cum2, Cum2Cnt),
    % serialized/2
    Ser1 in 0..4, Ser2 in 0..4,
    serialized([Ser1, Ser2], [2, 3]),
    findall(p(Ser1, Ser2), label([Ser1, Ser2]), SerSols),
    % disjoint2/1
    DX1 in 0..2, DY1 in 0..2, DX2 in 0..2, DY2 in 0..2,
    disjoint2([f(DX1, 2, DY1, 2), f(DX2, 2, DY2, 2)]),
    findall(d(DX1, DY1, DX2, DY2), label([DX1, DY1, DX2, DY2]), DisjSols),
    length(DisjSols, DisjCnt),
    show_c(r(Cum1, Cum2Cnt, SerSols, DisjCnt)).

test_circuit_automaton :-
    Circ = [C1, C2, C3, C4],
    circuit(Circ),
    findall(Circ, label(Circ), CircSols), length(CircSols, CircCnt),
    Auto3 = [A1, A2, A3, A4], Auto3 ins 0..1,
    automaton(Auto3, [source(s0), sink(s2)],
              [arc(s0, 0, s0), arc(s0, 1, s1), arc(s1, 0, s2), arc(s2, 0, s2), arc(s2, 1, s2)]),
    findall(Auto3, label(Auto3), A3Sols), length(A3Sols, A3Cnt),
    Auto8 = [B1, B2, B3, B4], Auto8 ins 0..1,
    automaton(Auto8, _, Auto8,
              [source(s0), sink(s0)],
              [arc(s0, 0, s0, [K]), arc(s0, 1, s0, [K + 1])],
              [K], [0], [2]),
    findall(Auto8, label(Auto8), A8Sols), length(A8Sols, A8Cnt),
    show_c(r(CircCnt, A3Cnt, A8Cnt)).

test_chain_lex_transpose_zcompare :-
    Ch = [CH1, CH2, CH3], Ch ins 1..3,
    chain(Ch, #<),
    LX1 = [LA1, LA2], LX2 = [LB1, LB2],
    LX1 ins 0..1, LX2 ins 0..1,
    lex_chain([LX1, LX2]),
    findall(p(LX1, LX2), label([LA1, LA2, LB1, LB2]), LexSols), length(LexSols, LexCnt),
    transpose([[1, 2, 3], [4, 5, 6]], Tr),
    zcompare(Z1, 2, 5), zcompare(Z2, 5, 5), zcompare(Z3, 7, 5),
    show_c(r(Ch, LexCnt, Tr, Z1, Z2, Z3)).

main :-
    run_case(arith_ops, test_arith_ops),
    run_case(reification, test_reification),
    run_case(fdsets_reflect, test_fdsets_reflect),
    run_case(all_diff_distinct, test_all_diff_distinct),
    run_case(gcc, test_gcc),
    run_case(element_tuples, test_element_tuples),
    run_case(scalar_sum, test_scalar_sum),
    run_case(scheduling_packing, test_scheduling_packing),
    run_case(circuit_automaton, test_circuit_automaton),
    run_case(chain_lex_transpose_zcompare, test_chain_lex_transpose_zcompare),
    halt.
