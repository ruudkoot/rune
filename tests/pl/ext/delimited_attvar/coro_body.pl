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

test_dif_basic :-
    (dif(1, 2) -> D1 = ok ; D1 = bad),
    (\+ dif(1, 1) -> D2 = ok ; D2 = bad),
    dif(X, Y),
    (\+ (X = 5, Y = 5) -> D3 = ok ; D3 = bad),
    X = 5, Y = 6,
    show_c(r(D1, D2, D3, X, Y)).

test_dif_compound_bt :-
    dif(f(A, 1), f(2, B)),
    findall(p(A, B), ((A = 1 ; A = 2), (B = 1 ; B = 2)), Sols),
    % Backtracking restores dif constraint cleanly
    dif(U, V),
    findall(p(U, V), ((U = 1, V = 1) ; (U = 1, V = 2) ; (U = 2, V = 1)), BtSols),
    show_c(r(Sols, BtSols)).

test_freeze_frozen :-
    frozen(Plain, FP),
    freeze(X, Out = woken(X)),
    (var(Out) -> Before = wait ; Before = early),
    frozen(X, FX),
    (FX \== true -> HasGoal = yes ; HasGoal = no),
    X = 42,
    % Immediate fire when already nonvar
    freeze(7, Imm = got(7)),
    % Merge freezes across var-var unify
    freeze(M1, R1 = first(M1)),
    freeze(M2, R2 = second(M2)),
    M1 = M2,
    (var(R1), var(R2) -> BothWait = wait ; BothWait = early),
    M2 = 99,
    show_c(r(FP, Before, HasGoal, Out, Imm, BothWait, R1, R2)).

test_freeze_bt :-
    freeze(X, (X > 0, Res = pos(X))),
    findall(Res, (X = -1 ; X = 0 ; X = 3 ; X = 5), Sols),
    show_c(Sols).

test_when_nonvar_ground :-
    when(nonvar(A), RA = nv(A)),
    (var(RA) -> A0 = wait ; A0 = early),
    A = hi,
    when(ground(pair(B1, B2)), RB = gnd(B1, B2)),
    B1 = 10,
    (var(RB) -> BMid = wait ; BMid = early),
    B2 = 20,
    show_c(r(A0, RA, BMid, RB)).

test_when_conj_disj :-
    when((nonvar(C1), ground(box(C2))), RC = both(C1, C2)),
    C1 = a,
    (var(RC) -> CMid = wait ; CMid = early),
    C2 = b,
    % Disjunction wakes on first branch and does NOT fire a second time on second branch
    when((nonvar(D1) ; nonvar(D2)), (var(RD) -> RD = once ; RD = twice)),
    D2 = second,
    D1 = first,
    show_c(r(CMid, RC, RD)).

test_when_decided :-
    when(?=(E1, E2), RE = dec(E1, E2)),
    (var(RE) -> E0 = wait ; E0 = early),
    E1 = f(1), E2 = g(2),
    when(?=(F1, F2), RF = same(F1)),
    F1 = F2,
    (var(RF) -> FSt = wait ; FSt = fired),
    show_c(r(E0, RE, FSt)).

main :-
    run_case(dif_basic, test_dif_basic),
    run_case(dif_compound_bt, test_dif_compound_bt),
    run_case(freeze_frozen, test_freeze_frozen),
    run_case(freeze_bt, test_freeze_bt),
    run_case(when_nonvar_ground, test_when_nonvar_ground),
    run_case(when_conj_disj, test_when_conj_disj),
    run_case(when_decided, test_when_decided),
    halt.
