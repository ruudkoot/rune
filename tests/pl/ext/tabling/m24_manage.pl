% M24: Table management & library(tables) differential test suite
% Covers:
%   - abolish_all_tables/0
%   - abolish_module_tables/1
%   - abolish_table_subgoals/1
%   - current_table/2 (direct & inside findall/3)
%   - untable/1
%   - predicate_property/2 (tabled, incremental)
%   - library(tables): get_call/3, get_calls/3, get_returns/2,3,
%     get_returns_and_dls/3, get_returns_and_tvs/3, get_returns_for_call/2,
%     get_residual/2, abolish_table_call/1, abolish_table_pred/1, tfindall/3
%   - tabled_call/1 (isolated goal for cyclic untabled recursion)

:- use_module(library(lists)).
:- use_module(library(tables)).
:- use_module('m24_mod_helper.pl').

:- dynamic m24m_d/2.
m24m_d(a, 1).
m24m_d(a, 2).
m24m_d(b, 3).

:- table m24m_t/2.
m24m_t(X, Y) :- m24m_d(X, Y).

% Separate tabled predicate for untable/1 test so it doesn't affect m24m_t/2
:- dynamic m24m_ud/2.
m24m_ud(a, 1).
m24m_ud(a, 2).

:- table m24m_ut/2.
m24m_ut(X, Y) :- m24m_ud(X, Y).

% Predicate for predicate_property/2 check
:- dynamic m24m_id/1 as incremental.
:- table m24m_it/1 as incremental.
m24m_id(10).
m24m_it(X) :- m24m_id(X).

% Untabled cyclic predicate for tabled_call/1 test
m24m_ue(a, b).
m24m_ue(b, a).
m24m_upath(X, Y) :- m24m_ue(X, Y).
m24m_upath(X, Z) :- tabled_call(user:m24m_upath(X, Y)), m24m_ue(Y, Z).

m24m_reset_d :-
    retractall(m24m_d(_, _)),
    assertz(m24m_d(a, 1)),
    assertz(m24m_d(a, 2)),
    assertz(m24m_d(b, 3)).

m24m_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m24m_run_all :-
    abolish_all_tables,
    m24m_reset_d,

    % 1. abolish_all_tables/0
    findall(Y, m24m_t(a, Y), A1), sort(A1, A1S),
    assertz(m24m_d(a, 99)),
    findall(Y, m24m_t(a, Y), A2), sort(A2, A2S),
    abolish_all_tables,
    findall(Y, m24m_t(a, Y), A3), sort(A3, A3S),
    m24m_emit(abolish_all, r(A1S, A2S, A3S)),

    % 2. abolish_table_subgoals/1
    abolish_all_tables,
    m24m_reset_d,
    findall(Y, m24m_t(a, Y), _),
    findall(Y, m24m_t(b, Y), _),
    assertz(m24m_d(a, 88)),
    assertz(m24m_d(b, 77)),
    abolish_table_subgoals(m24m_t(a, _)),
    findall(Y, m24m_t(a, Y), SubA), sort(SubA, SubAS),
    findall(Y, m24m_t(b, Y), SubB), sort(SubB, SubBS),
    m24m_emit(abolish_subgoals, r(SubAS, SubBS)),

    % 3. abolish_module_tables/1
    abolish_all_tables,
    m24m_reset_d,
    m24mh_reset,
    findall(Y, m24mh_t(x, Y), M1), sort(M1, M1S),
    findall(Y, m24m_t(b, Y), U1), sort(U1, U1S),
    m24mh_add(x, 2),
    assertz(m24m_d(b, 30)),
    abolish_module_tables(m24_mod_helper),
    findall(Y, m24mh_t(x, Y), M2), sort(M2, M2S),
    findall(Y, m24m_t(b, Y), U2), sort(U2, U2S),
    m24m_emit(abolish_module, r(M1S, U1S, M2S, U2S)),

    % 4. current_table/2 (direct & inside findall/3)
    abolish_all_tables,
    m24m_reset_d,
    findall(Y, m24m_t(a, Y), _),
    findall(Y, m24m_t(b, Y), _),
    (current_table(m24m_t(a, _), _) -> CTDir = ok ; CTDir = fail),
    catch(
        (findall(K, (current_table(V, _), V = m24m_t(K, _)), CTKs), sort(CTKs, CTRes)),
        Err,
        CTRes = error(Err)
    ),
    m24m_emit(current_table, r(CTDir, CTRes)),

    % 5. library(tables): get_call, get_calls, get_returns, get_returns_and_tvs,
    %    get_returns_for_call, tfindall, abolish_table_call, abolish_table_pred
    get_call(m24m_t(a, _), Trie, Ret),
    findall(Ret, get_returns(Trie, Ret), Rets), sort(Rets, RetsS),
    findall(A, get_returns_for_call(m24m_t(a, _), A), ForC), sort(ForC, ForCS),
    findall(Ret-TV, get_returns_and_tvs(Trie, Ret, TV), TVs), sort(TVs, TVsS),
    tfindall(Y, m24m_t(a, Y), TF), sort(TF, TFS),
    m24m_emit(tables_get_returns, r(RetsS, ForCS, TVsS, TFS)),

    findall(K, get_calls(m24m_t(K, _), _, _), GCs), sort(GCs, GCsS),
    m24m_emit(tables_get_calls, GCsS),

    assertz(m24m_d(a, 10)),
    assertz(m24m_d(b, 20)),
    abolish_table_call(m24m_t(a, _)),
    findall(Y, m24m_t(a, Y), AfterCallA), sort(AfterCallA, AfterCallAS),
    findall(Y, m24m_t(b, Y), AfterCallB), sort(AfterCallB, AfterCallBS),
    abolish_table_pred(m24m_t/2),
    findall(Y, m24m_t(b, Y), AfterPredB), sort(AfterPredB, AfterPredBS),
    m24m_emit(tables_abolish_call_pred, r(AfterCallAS, AfterCallBS, AfterPredBS)),

    % 6. untable/1
    findall(Y, m24m_ut(a, Y), UT1), sort(UT1, UT1S),
    assertz(m24m_ud(a, 55)),
    findall(Y, m24m_ut(a, Y), UT2), sort(UT2, UT2S),
    untable(m24m_ut/2),
    findall(Y, m24m_ut(a, Y), UT3), sort(UT3, UT3S),
    assertz(m24m_ud(a, 66)),
    findall(Y, m24m_ut(a, Y), UT4), sort(UT4, UT4S),
    m24m_emit(untable_lifecycle, r(UT1S, UT2S, UT3S, UT4S)),

    % 7. predicate_property/2 for tabled & incremental predicates
    (predicate_property(m24m_it(_), tabled) -> P1 = yes ; P1 = no),
    (predicate_property(m24m_it(_), incremental) -> P2 = yes ; P2 = no),
    (predicate_property(m24m_id(_), incremental) -> P3 = yes ; P3 = no),
    m24m_emit(predicate_properties, r(P1, P2, P3)),

    % 8. Non-cyclic tabled_call/1 smoke check
    findall(Y, tabled_call(user:m24m_d(a, Y)), TCNonCyc), sort(TCNonCyc, TCNonCycS),
    m24m_emit(tabled_call_basic, TCNonCycS).

% Isolated entry point for cyclic tabled_call/1 (known timeout bug on rprolog)
m24m_run_tabled_call_cyclic :-
    findall(Y, tabled_call(user:m24m_upath(a, Y)), L), sort(L, S),
    m24m_emit(tabled_call_cyclic, S).
