% M25: Well-Founded Semantics (WFS) differential test suite
% Covers:
%   - Stratified negation (tnot/1 over cyclic tabled reach/2)
%   - Non-stratified odd negative loop (p :- tnot(p))
%   - Mutually recursive 2-cycle negative loop (p :- tnot(q), q :- tnot(p))
%   - Classic win/1 game graph: winning (true), losing (false), drawn cycle (undef),
%     drawn+winning (undef), drawn+losing (simplified to true), reverse query order,
%     and non-ground win(X)
%   - Barber / Russell paradox
%   - Positive and negative simplification on SCC completion (including multi-solution
%     conditional+unconditional predicates)
%   - Inspection predicates: call_delays/2, call_residual_program/2,
%     delays_residual_program/2, get_returns_and_dls/3, get_returns_and_tvs/3,
%     get_residual/2

:- use_module(library(lists)).
:- use_module(library(tables)).

% 1. Stratified negation over cyclic graph
m25_node(a). m25_node(b). m25_node(c). m25_node(d).
m25_edge(a, b). m25_edge(b, c). m25_edge(c, a).

:- table m25_reach/2.
m25_reach(X, Y) :- m25_edge(X, Y).
m25_reach(X, Z) :- m25_reach(X, Y), m25_edge(Y, Z).

m25_unreach(X, Y) :- m25_node(X), m25_node(Y), tnot(m25_reach(X, Y)).

% 2. Odd negative loop
:- table m25_odd/0.
m25_odd :- tnot(m25_odd).

% 3. 2-cycle negative loop
:- table m25_cyc_p/0, m25_cyc_q/0.
m25_cyc_p :- tnot(m25_cyc_q).
m25_cyc_q :- tnot(m25_cyc_p).

% 4. Classic win/1 game graph
%   d:  dead end -> false
%   w1 -> d -> true
%   l1 -> w1 -> false
%   w2 -> l1 -> true
%   c1 <-> c2 -> undefined
%   u1 -> c1, u1 -> w1 -> undefined
%   w3 -> c1, w3 -> d -> true (simplified from conditional+unconditional!)
:- table m25_win/1.
m25_move(w1, d).
m25_move(l1, w1).
m25_move(w2, l1).
m25_move(c1, c2).
m25_move(c2, c1).
m25_move(u1, c1).
m25_move(u1, w1).
m25_move(w3, c1).
m25_move(w3, d).
m25_win(X) :- m25_move(X, Y), tnot(m25_win(Y)).

% Fresh copy for reverse-order query check
:- table m25_win_rev/1.
m25_win_rev(X) :- m25_move(X, Y), tnot(m25_win_rev(Y)).

% Fresh copy for non-ground query check
:- table m25_win_ng/1.
m25_win_ng(X) :- m25_move(X, Y), tnot(m25_win_ng(Y)).

% 5. Barber paradox
:- table m25_shaves/2.
m25_man(barber).
m25_man(mayor).
m25_shaves(barber, X) :- m25_man(X), tnot(m25_shaves(X, X)).

% 6. Positive & negative simplification on SCC completion
:- table m25_simp_a/0, m25_simp_b/0, m25_simp_c/0.
m25_simp_a :- m25_simp_b.
m25_simp_b :- tnot(m25_simp_c).
m25_simp_c :- fail.

:- table m25_fals_a/0, m25_fals_b/0.
m25_fals_a :- tnot(m25_fals_b).
m25_fals_b :- tnot(m25_fals_a).
m25_fals_b.

:- table m25_pf_a/0, m25_pf_b/0, m25_pf_c/0.
m25_pf_a :- m25_pf_b.
m25_pf_b :- tnot(m25_pf_c).
m25_pf_c :- tnot(m25_pf_b).
m25_pf_c.

% 7. Mixed multi-solution (1 conditional + 1 unconditional)
:- table m25_mix/1.
m25_mix(1) :- tnot(m25_odd).
m25_mix(2).

m25_classify(Goal, Status) :-
    (   call_delays(Goal, D)
    ->  (   D == true -> Status = true ; Status = undef(D) )
    ;   Status = false
    ).

m25_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m25_run_all :-
    % 1. Stratified negation
    findall(X-Y, m25_unreach(X, Y), UL), sort(UL, US),
    m25_emit(wfs_stratified, US),

    % 2. Odd loop: call_delays, delays_residual_program, call_residual_program,
    %    library(tables) get_returns_and_tvs & get_residual
    m25_classify(m25_odd, OddSt),
    m25_emit(wfs_odd_delays, OddSt),
    (   call_delays(m25_odd, OddD),
        delays_residual_program(OddD, OddDRP)
    ->  OddDRPRes = OddDRP
    ;   OddDRPRes = failed
    ),
    m25_emit(wfs_odd_drp, OddDRPRes),
    (   call_residual_program(m25_odd, OddCRP)
    ->  OddCRPRes = OddCRP
    ;   OddCRPRes = failed
    ),
    m25_emit(wfs_odd_crp, OddCRPRes),
    (   get_call(m25_odd, OddTrie, OddRet),
        findall(TV, get_returns_and_tvs(OddTrie, OddRet, TV), OddTVs)
    ->  OddTVRes = OddTVs
    ;   OddTVRes = failed
    ),
    m25_emit(wfs_odd_tvs, OddTVRes),
    findall(DL, get_residual(m25_odd, DL), OddResDL),
    m25_emit(wfs_odd_get_residual, OddResDL),

    % 3. 2-cycle negative loop
    m25_classify(m25_cyc_p, CycP),
    m25_classify(m25_cyc_q, CycQ),
    m25_emit(wfs_2cycle_delays, r(CycP, CycQ)),
    (   call_delays(m25_cyc_p, CycD),
        delays_residual_program(CycD, CycDRP)
    ->  sort(CycDRP, CycDRPRes)
    ;   CycDRPRes = failed
    ),
    m25_emit(wfs_2cycle_drp, CycDRPRes),
    (   call_residual_program(m25_cyc_p, CycCRP)
    ->  sort(CycCRP, CycCRPRes)
    ;   CycCRPRes = failed
    ),
    m25_emit(wfs_2cycle_crp, CycCRPRes),

    % 4a. Classic win/1 ground per node (forward order)
    Nodes = [d, w1, l1, w2, c1, c2, u1, w3],
    findall(N-St, (member(N, Nodes), m25_classify(m25_win(N), St)), WinFwd),
    m25_emit(wfs_win_ground, WinFwd),

    % 4b. Classic win/1 reverse query order (w2, l1, u1, c1 queried before w1, d)
    RevNodes = [w2, l1, u1, c1],
    findall(N-St, (member(N, RevNodes), m25_classify(m25_win_rev(N), St)), WinRev),
    m25_emit(wfs_win_reverse_order, WinRev),

    % 4c. Non-ground win(X) with call_delays
    findall(X-D, call_delays(m25_win_ng(X), D), WinNG), sort(WinNG, WinNGS),
    m25_emit(wfs_win_nonground, WinNGS),

    % 5. Barber paradox
    m25_classify(m25_shaves(barber, mayor), BM),
    m25_classify(m25_shaves(barber, barber), BB),
    m25_classify(m25_shaves(mayor, mayor), MM),
    m25_emit(wfs_barber, r(BM, BB, MM)),

    % 6. Positive and negative simplification on SCC completion
    m25_classify(m25_simp_a, SimpA),
    m25_emit(wfs_pos_simp_true, SimpA),
    m25_classify(m25_fals_a, FalsA),
    m25_classify(m25_fals_b, FalsB),
    m25_emit(wfs_neg_simp_false, r(FalsA, FalsB)),
    m25_classify(m25_pf_a, PFA),
    m25_emit(wfs_pos_simp_false, PFA),

    % 7. Multi-solution mixed conditional + unconditional under call_delays
    findall(X-D, call_delays(m25_mix(X), D), MixL), sort(MixL, MixS),
    m25_emit(wfs_mix_call_delays, MixS).

% rprolog-specific runtime check for residual_goals/1 (SWI 9.0.4 only allows it as a directive)
m25_run_residual_goals :-
    m25_odd,
    residual_goals(Gs),
    m25_emit(wfs_residual_goals, Gs).
