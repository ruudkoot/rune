% ISO/IEC 13211-1 TC2 + WD TS 13211-4 Differential Suite vs SWI-Prolog 9.0.4.
% Exercises unbounded IntInf bignums (R4), cycle-safe rational trees & occurs_check (R1),
% TC2 predicates (subsumes_term, acyclic_term, ground, term_variables, call/2..8),
% and Unicode scalar values (R12) where gprolog 1.4.5 lacks support.

app_s([], Y, Y).
app_s([H|T], Y, [H|R]) :- app_s(T, Y, R).

emit_s(X) :- var(X), !, write('_').
emit_s([]) :- !, write('[]').
emit_s([H|T]) :- !, write('['), emit_s(H), emit_s_tail(T), write(']').
emit_s(X) :- atomic(X), !, write(X).
emit_s(X) :- X =.. [F|Args], write(F), write('('), emit_s_args(Args), write(')').

emit_s_tail([]) :- !.
emit_s_tail([H|T]) :- !, write(','), emit_s(H), emit_s_tail(T).
emit_s_tail(T) :- write('|'), emit_s(T).

emit_s_args([A]) :- !, emit_s(A).
emit_s_args([A|As]) :- emit_s(A), write(','), emit_s_args(As).

emit_line(Tag, Val) :-
    write(Tag), write(': '), emit_s(Val), nl.

diff_swi_main :-
    write('BEGIN_SWI_DIFF'), nl,

    % 1. Arbitrary-precision IntInf bignums (R4)
    B1 is 2 ^ 100,
    B2 is (1 << 128) - 1,
    B3 is (- (10 ^ 40)) div 3,
    B4 is (- (10 ^ 40)) mod 3,
    B5 is xor(B1, B2),
    emit_line(bignum, b(B1, B2, B3, B4, B5)),

    % 2. Rational trees & occurs_check modes (R1)
    set_prolog_flag(occurs_check, false),
    C1 = f(C1), C2 = f(C2),
    (C1 = C2, C1 == C2 -> CycEq = ok ; CycEq = fail),
    (ground(C1) -> CycGr = ok ; CycGr = fail),
    (\+ acyclic_term(C1) -> CycAcyc = ok ; CycAcyc = fail),
    (acyclic_term(f(1, g(2))) -> FinAcyc = ok ; FinAcyc = fail),
    (\+ unify_with_occurs_check(U, f(U)), var(U) -> OcBi = ok ; OcBi = fail),
    set_prolog_flag(occurs_check, true),
    (\+ (V = f(V)), var(V) -> OcTrue = ok ; OcTrue = fail),
    set_prolog_flag(occurs_check, error),
    catch((W = f(W), OcErr = no_err), error(_, _), OcErr = ok),
    set_prolog_flag(occurs_check, false),
    emit_line(cyclic, r(CycEq, CycGr, CycAcyc, FinAcyc, OcBi, OcTrue, OcErr)),

    % 3. TC2 subsumes_term, term_variables, call/3
    (subsumes_term(f(X, X), f(1, 1)), var(X) -> Sub1 = ok ; Sub1 = fail),
    (\+ subsumes_term(f(Y, Y), f(1, 2)), var(Y) -> Sub2 = ok ; Sub2 = fail),
    term_variables(f(P, Q, P, g(R, Q)), TVs),
    (TVs == [P, Q, R] -> TVOk = ok ; TVOk = fail),
    call(app_s([1, 2]), [3, 4], CallR),
    emit_line(tc2, t(Sub1, Sub2, TVOk, CallR)),

    % 4. Part 4 Unicode scalar values (R12)
    atom_length('λ😀日', ULen),
    atom_codes('λ😀日', UCodes),
    atom_chars('λ😀日', UChars),
    sub_atom('λ😀日', 1, 1, 1, UEmoji),
    char_code(UCh, 955),
    emit_line(unicode, u(ULen, UCodes, UChars, UEmoji, UCh)),

    write('END_SWI_DIFF'), nl.
