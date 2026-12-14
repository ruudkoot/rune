% M26: Incremental Tabling, IDG Maintenance, library(increval), & Composition
% Covers:
%   - `:- dynamic edge/2 as incremental.` + `:- table reach/2 as incremental.`
%   - assertz / asserta / retract / retractall updating tabled reachability
%   - Lazy invalidation & IDG inspection: incr_is_invalid/1,
%     incr_invalid_subgoals/1, incr_directly_depends/2, incr_trans_depends/2,
%     is_incremental_subgoal/1, incr_table_update/0
%   - Unrelated incremental table stays valid (non-over-invalidation)
%   - Layered answer-change short-circuiting
%   - library(increval) exports: incr_assert/1, incr_asserta/1, incr_assertz/1,
%     incr_retract/1, incr_retractall/1, incr_invalidate_call/1,
%     incr_invalidate_calls/1, incr_propagate_calls/1
%   - Composition: incremental + answer subsumption (min shortest path)
%   - Composition: incremental + WFS (win/1 game graph)
%   - Isolated self-recursive explicit re-evaluation test (known timeout bug)

:- use_module(library(lists)).
:- use_module(library(increval)).

% 1. Incremental reachability
:- dynamic m26_edge/2 as incremental.
:- table m26_reach/2 as incremental.
m26_edge(a, b).
m26_edge(b, c).
m26_reach(X, Y) :- m26_edge(X, Y).
m26_reach(X, Z) :- m26_reach(X, Y), m26_edge(Y, Z).

% Unrelated incremental table & non-incremental table
:- dynamic m26_other/1 as incremental.
:- table m26_tother/1 as incremental.
m26_other(1).
m26_tother(X) :- m26_other(X).

:- table m26_plain/1.
m26_plain(42).

% 2. Layered incremental tables for transitive dependency & short-circuiting
:- dynamic m26_base/2 as incremental.
:- table m26_mid/1 as incremental.
:- table m26_top/1 as incremental.
m26_base(k, 1).
m26_base(k, 2).
m26_mid(X) :- m26_base(k, V), X is V mod 2.
m26_top(X) :- m26_mid(X).

% 3. Composition: incremental + answer subsumption (right-recursive bound min)
:- dynamic m26_wedge/3 as incremental.
:- table m26_sp(_, _, min) as incremental.
m26_wedge(a, b, 10).
m26_wedge(a, c, 2).
m26_wedge(c, b, 3).
m26_wedge(b, d, 1).
m26_sp(X, Y, D) :- m26_wedge(X, Y, D).
m26_sp(X, Y, D) :- m26_wedge(X, Z, W), m26_sp(Z, Y, D1), D is W + D1.

% 4. Composition: incremental + WFS (win/1 game graph)
:- dynamic m26_move/2 as incremental.
:- table m26_win/1 as incremental.
m26_move(a, b).
m26_move(b, a).
m26_move(c, d).
m26_win(X) :- m26_move(X, Y), tnot(m26_win(Y)).

% 5. Separate dynamic/tabled pair for increval mutator tests
:- dynamic m26_me/2 as incremental.
:- table m26_mr/2 as incremental.
m26_me(a, b).
m26_me(b, c).
m26_mr(X, Y) :- m26_me(X, Y).
m26_mr(X, Z) :- m26_mr(X, Y), m26_me(Y, Z).

m26_classify(Goal, Status) :-
    (   call_delays(Goal, D)
    ->  (   D == true -> Status = true ; Status = undef(D) )
    ;   Status = false
    ).

m26_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m26_safe(Tag, Goal) :-
    catch(Goal, Err, m26_emit(Tag, uncaught(Err))).

m26_reset_edges :-
    retractall(m26_edge(_, _)),
    assertz(m26_edge(a, b)),
    assertz(m26_edge(b, c)).

m26_run_all :-
    % 1. Basic assertz / asserta / retract / retractall
    findall(Y, m26_reach(a, Y), R1), sort(R1, R1S),
    assertz(m26_edge(c, d)),
    (incr_is_invalid(m26_reach(a, _)) -> Inv1 = invalid ; Inv1 = valid),
    findall(Y, m26_reach(a, Y), R2), sort(R2, R2S),
    (incr_is_invalid(m26_reach(a, _)) -> Inv2 = invalid ; Inv2 = valid),
    asserta(m26_edge(a, z)),
    findall(Y, m26_reach(a, Y), R3), sort(R3, R3S),
    retract(m26_edge(b, c)),
    findall(Y, m26_reach(a, Y), R4), sort(R4, R4S),
    retractall(m26_edge(_, _)),
    findall(Y, m26_reach(a, Y), R5), sort(R5, R5S),
    m26_emit(incr_basic_crud, r(R1S, Inv1, R2S, Inv2, R3S, R4S, R5S)),

    % 2. IDG inspection, non-over-invalidation, incr_table_update
    m26_reset_edges,
    findall(Y, m26_reach(a, Y), _),
    findall(X, m26_tother(X), _),
    findall(X, m26_plain(X), _),
    (is_incremental_subgoal(m26_reach(a, _)) -> IsIncR = true ; IsIncR = false),
    (is_incremental_subgoal(m26_plain(_)) -> IsIncP = true ; IsIncP = false),
    (incr_directly_depends(m26_reach(a, _), _) -> HasDir = true ; HasDir = false),
    (incr_trans_depends(m26_reach(a, _), _) -> HasTr = true ; HasTr = false),
    assertz(m26_edge(c, e)),
    incr_invalid_subgoals(Invs1),
    (Invs1 == [] -> InvNonEmpty = empty ; InvNonEmpty = nonempty),
    (incr_is_invalid(m26_reach(a, _)) -> InvR = true ; InvR = false),
    (incr_is_invalid(m26_tother(_)) -> InvO = true ; InvO = false),
    incr_table_update,
    incr_invalid_subgoals(Invs2),
    findall(Y, m26_reach(a, Y), RUpd), sort(RUpd, RUpdS),
    m26_emit(incr_idg_api, r(IsIncR, IsIncP, HasDir, HasTr, InvNonEmpty, InvR, InvO, Invs2, RUpdS)),

    % 3. Layered incremental propagation + short-circuiting
    findall(X, m26_top(X), T1), sort(T1, T1S),
    (incr_trans_depends(m26_top(_), _) -> TopHasTr = true ; TopHasTr = false),
    assertz(m26_base(k, 3)), % 3 mod 2 = 1 (unchanged answer set for m26_mid!)
    findall(X, m26_top(X), T2), sort(T2, T2S),
    retractall(m26_base(k, 2)), % removes 0 from m26_mid!
    findall(X, m26_top(X), T3), sort(T3, T3S),
    m26_emit(incr_layered, r(T1S, TopHasTr, T2S, T3S)),

    % 4. library(increval) mutators: incr_assert, incr_asserta, incr_assertz,
    %    incr_retract, incr_retractall
    findall(Y, m26_mr(a, Y), M0), sort(M0, M0S),
    (incr_assert(m26_me(c, d)) -> AOk1 = ok ; AOk1 = fail),
    findall(Y, m26_mr(a, Y), M1), sort(M1, M1S),
    (incr_asserta(m26_me(a, w)) -> AOk2 = ok ; AOk2 = fail),
    findall(Y, m26_mr(a, Y), M2), sort(M2, M2S),
    (incr_assertz(m26_me(d, e)) -> AOk3 = ok ; AOk3 = fail),
    findall(Y, m26_mr(a, Y), M3), sort(M3, M3S),
    (incr_retract(m26_me(c, d)) -> ROk1 = ok ; ROk1 = fail),
    findall(Y, m26_mr(a, Y), M4), sort(M4, M4S),
    (incr_retractall(m26_me(a, _)) -> ROk2 = ok ; ROk2 = fail),
    findall(Y, m26_mr(a, Y), M5), sort(M5, M5S),
    m26_emit(increval_mutators, r(M0S, AOk1, M1S, AOk2, M2S, AOk3, M3S, ROk1, M4S, ROk2, M5S)),

    % 5. Explicit invalidation & propagation on non-recursive incremental table
    assertz(m26_other(2)),
    incr_invalidate_calls(m26_tother(_)),
    (incr_is_invalid(m26_tother(_)) -> InvExp = invalid ; InvExp = valid),
    incr_propagate_calls(m26_tother(_)),
    (incr_is_invalid(m26_tother(_)) -> InvAfterProp = invalid ; InvAfterProp = valid),
    findall(X, m26_tother(X), OAfter), sort(OAfter, OAfterS),
    m26_emit(increval_explicit_inval_prop, r(InvExp, InvAfterProp, OAfterS)),

    % 6. Composition: incremental + answer subsumption (min shortest path)
    m26_safe(incr_plus_subsumption, (
        findall(D, m26_sp(a, d, D), SP1),
        assertz(m26_wedge(a, d, 4)),
        findall(D, m26_sp(a, d, D), SP2),
        retract(m26_wedge(a, d, 4)),
        retract(m26_wedge(c, b, 3)),
        findall(D, m26_sp(a, d, D), SP3),
        m26_emit(incr_plus_subsumption, r(SP1, SP2, SP3))
    )),

    % 7. Composition: incremental + WFS (win/1 game graph)
    m26_safe(incr_plus_wfs, (
        m26_classify(m26_win(a), WA1),
        m26_classify(m26_win(b), WB1),
        m26_classify(m26_win(c), WC1),
        assertz(m26_move(b, d)),
        m26_classify(m26_win(a), WA2),
        m26_classify(m26_win(b), WB2),
        retract(m26_move(b, d)),
        m26_classify(m26_win(a), WA3),
        m26_classify(m26_win(b), WB3),
        m26_emit(incr_plus_wfs, r(WA1, WB1, WC1, WA2, WB2, WA3, WB3))
    )).

% Isolated entry point for explicit incr_invalidate_call on self-recursive subgoal
% (known infinite loop in '$tbl_reeval_entry'/1 on rprolog)
m26_run_self_reeval :-
    findall(Y, m26_reach(a, Y), L1), sort(L1, S1),
    assertz(m26_edge(c, d)),
    incr_invalidate_call(m26_reach(a, _)),
    findall(Y, m26_reach(a, Y), L2), sort(L2, S2),
    m26_emit(incr_self_reeval, r(S1, S2)).
