% Pure ISO/IEC 13211-1 + TS 13211-3 Differential Verification Suite.
% Designed to produce byte-for-byte identical output across:
%   - rprolog (WamInterp, compiled registers -O0/-O1/-O2, JIT Tiers 0/1/2, stack VM)
%   - SWI-Prolog 9.0.4 (with set_prolog_flag(double_quotes, codes))
%   - GNU Prolog 1.4.5
% Avoids all R1-R12 oracle-departure points documented in tests/pl/readings.md.

:- dynamic(luv_d/1).

% Helper predicates
my_append([], Y, Y).
my_append([H|T], Y, [H|R]) :- my_append(T, Y, R).

my_rev([], Acc, Acc).
my_rev([H|T], Acc, R) :- my_rev(T, [H|Acc], R).

cut_t1(a) :- (fail ; !).
cut_t1(b).

cut_t2(a) :- (true -> ! ; fail).
cut_t2(b).

cut_o1(a) :- call(!).
cut_o1(b).

cut_o2(a) :- \+ (!, fail).
cut_o2(b).

cut_o3(a) :- ((true, !) -> true ; fail).
cut_o3(b).

rel_p(a, 2).
rel_p(b, 1).
rel_p(a, 1).
rel_p(b, 3).
rel_p(a, 2).

% ISO DCG rules
dcg_as([]) --> [].
dcg_as([a|T]) --> [a], dcg_as(T).

dcg_peek(X), [X] --> [X].

dcg_expr(add(A, B)) --> [A, +, B], { integer(A), integer(B) }.
dcg_expr(val(A)) --> [A], { integer(A) }.

emit_term(X) :-
    var(X), !, write('_').
emit_term([]) :- !, write('[]').
emit_term([H|T]) :- !,
    write('['), emit_term(H), emit_list_tail(T), write(']').
emit_term(X) :-
    atomic(X), !, writeq(X).
emit_term(X) :-
    X =.. [F|Args],
    writeq(F), write('('), emit_args(Args), write(')').

emit_list_tail([]) :- !.
emit_list_tail([H|T]) :- !,
    write(','), emit_term(H), emit_list_tail(T).
emit_list_tail(T) :-
    write('|'), emit_term(T).

emit_args([A]) :- !, emit_term(A).
emit_args([A|As]) :-
    emit_term(A), write(','), emit_args(As).

emit_res(Tag, Val) :-
    write(Tag), write(': '), emit_term(Val), nl.

diff_main :-
    write('BEGIN_DIFF'), nl,
    % 1. Unification, lists, reverse
    my_rev([1, 2, 3, 4, 5], [], Rev),
    emit_res(rev, Rev),
    findall(A-B, my_append(A, B, [1, 2, 3]), Splits),
    emit_res(splits, Splits),

    % 2. Standard order, sort, keysort
    sort([b, a, 2, 1, 1.0, b, a, f(2), f(1)], Sorted),
    emit_res(sort, Sorted),
    keysort([2-b, 1-c, 1-a, 2-a], KSorted),
    emit_res(keysort, KSorted),

    % 3. Term creation & decomposition
    functor(f(a, b, c), F, N),
    arg(2, f(a, b, c), Arg2),
    f(1, 2) =.. UnivL,
    emit_res(term_ops, t(F, N, Arg2, UnivL)),

    % 4. Pure ISO arithmetic (avoiding R4 bignums, R10 round(.5), R11 2^(-1))
    A1 is 2 + 3 * 4 - 5,
    A2 is -7 // 2,
    A3 is -7 rem 2,
    A4 is -7 div 2,
    A5 is -7 mod 2,
    A6 is abs(-42),
    A7 is sign(-9),
    A8 is floor(-2.1),
    A9 is ceiling(2.1),
    A10 is truncate(-2.9),
    A11 is round(2.6),
    A12 is (10 /\ 12) \/ (1 << 4),
    A13 is (32 >> 2) + (\0),
    emit_res(arith, a(A1, A2, A3, A4, A5, A6, A7, A8, A9, A10, A11, A12, A13)),

    % 5. Cut scoping (transparent vs opaque)
    findall(X, cut_t1(X), CT1),
    findall(X, cut_t2(X), CT2),
    findall(X, cut_o1(X), CO1),
    findall(X, cut_o2(X), CO2),
    findall(X, cut_o3(X), CO3),
    emit_res(cuts, c(CT1, CT2, CO1, CO2, CO3)),

    % 6. Catch/throw unwinding
    catch((U = leaked, throw(ball(77))), ball(Got), (var(U) -> Unwound = ok ; Unwound = bad)),
    emit_res(catch_throw, ct(Got, Unwound)),

    % 7. Logical Update View (ISO 7.5.4)
    retractall(luv_d(_)),
    assertz(luv_d(1)),
    assertz(luv_d(2)),
    assertz(luv_d(3)),
    findall(X,
            (   luv_d(X),
                (   X == 1
                ->  assertz(luv_d(4)),
                    retract(luv_d(2))
                ;   true
                )
            ),
            LuvActive),
    findall(Y, luv_d(Y), LuvAfter),
    emit_res(luv, luv(LuvActive, LuvAfter)),

    % 8. All-solutions: findall, bagof, setof with existential ^
    findall(K-Vs, bagof(V, rel_p(K, V), Vs), BagGroups),
    findall(K-Vs, setof(V, rel_p(K, V), Vs), SetGroups),
    setof(V, K^rel_p(K, V), ExistSet),
    emit_res(allsol, s(BagGroups, SetGroups, ExistSet)),

    % 9. Atom & number processing
    atom_length(prolog, ALen),
    findall(P-S, atom_concat(P, S, ab), ACon),
    findall(Sub, sub_atom(abc, 1, 2, 0, Sub), ASub),
    atom_chars(hi, AChars),
    atom_codes(hi, ACodes),
    number_codes(123, NCodes),
    emit_res(atoms, at(ALen, ACon, ASub, AChars, ACodes, NCodes)),

    % 10. Double quotes default = codes
    DQ = "ok",
    emit_res(dq, DQ),

    % 11. ISO DCGs
    phrase(dcg_as(As), [a, a, a]),
    phrase(dcg_peek(Pk), [x, y], PkRem),
    phrase(dcg_expr(Ex), [3, +, 4]),
    emit_res(dcg, d(As, Pk, PkRem, Ex)),
    write('END_DIFF'), nl.
