% M24: Attributed variables interaction with SLG tabling
% Tests:
%   1. Returning an attributed variable (dif/2, clpfd, put_attr/3) from a tabled
%      predicate — checks constraint preservation (or SWI 9.0.4 type_error).
%   2. Calling a tabled predicate with a constrained variable (X in 2..3) and
%      verifying that a subsequent unconstrained call path(1, Y) is NOT corrupted!
%   3. Explicit copy_term/3 residual-goal round-tripping through a table.

:- use_module(library(clpfd)).
:- use_module(library(lists)).

:- table m24a_path/2.
m24a_edge(1, 2).
m24a_edge(2, 3).
m24a_edge(3, 1).
m24a_edge(3, 4).
m24a_path(X, Y) :- m24a_edge(X, Y).
m24a_path(X, Z) :- m24a_path(X, Y), m24a_edge(Y, Z).

:- table m24a_dif/2.
m24a_dif(a, X) :- dif(X, 1).

:- table m24a_fd/2.
m24a_fd(a, X) :- X in 1..3, X #\= 2.

:- table m24a_attr/2.
m24a_attr(a, X) :- put_attr(X, m24a_m, token).

:- table m24a_copy3/2.
m24a_copy3(a, X-Goals) :-
    dif(Y, 1),
    copy_term(Y, X, Goals).

m24a_call_list([]).
m24a_call_list([G|Gs]) :- call(G), m24a_call_list(Gs).

m24a_emit(Tag, Val) :-
    write('CASE '), write(Tag), write(': '), write(Val), nl.

m24a_run_all :-
    % 1. dif/2 constraint across table
    catch(
        (   m24a_dif(a, X1),
            (X1 = 1 -> D1 = leaked ; D1 = preserved),
            m24a_dif(a, X2),
            (X2 = 1 -> D2 = leaked ; D2 = preserved),
            (X2 = 2 -> D3 = ok2 ; D3 = fail2),
            R1 = ok(D1, D2, D3)
        ),
        error(Err1, _),
        R1 = thrown(Err1)
    ),
    m24a_emit(attvar_dif_answer, R1),

    % 2. CLP(FD) domain constraint across table
    catch(
        (   m24a_fd(a, F1), findall(F1, indomain(F1), L1),
            m24a_fd(a, F2), findall(F2, indomain(F2), L2),
            R2 = ok(L1, L2)
        ),
        error(Err2, _),
        R2 = thrown(Err2)
    ),
    m24a_emit(attvar_clpfd_answer, R2),

    % 3. Custom put_attr/3 across table
    catch(
        (   m24a_attr(a, A1), (get_attr(A1, m24a_m, V1) -> C1 = ok(V1) ; C1 = lost),
            m24a_attr(a, A2), (get_attr(A2, m24a_m, V2) -> C2 = ok(V2) ; C2 = lost),
            R3 = ok(C1, C2)
        ),
        error(Err3, _),
        R3 = thrown(Err3)
    ),
    m24a_emit(attvar_put_attr_answer, R3),

    % 4. Call with CLP(FD) constrained var must NOT corrupt table for unconstrained callers
    catch(
        (   Z in 2..3,
            findall(Z, m24a_path(1, Z), LZ), sort(LZ, SZ),
            R4a = ok(SZ)
        ),
        error(Err4, _),
        R4a = thrown(Err4)
    ),
    findall(Y, m24a_path(1, Y), LY), sort(LY, SY),
    m24a_emit(attvar_call_no_corrupt, r(R4a, SY)),

    % 5. Explicit copy_term/3 residual-goal storage through a table
    m24a_copy3(a, CVar-CGoals),
    m24a_call_list(CGoals),
    (CVar = 1 -> C5a = leaked ; C5a = blocked),
    (CVar = 2 -> C5b = ok2 ; C5b = fail2),
    m24a_emit(attvar_copy_term3_roundtrip, r(C5a, C5b)).
