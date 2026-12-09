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

% Generators & helpers
gen_seq([]).
gen_seq([H|T]) :- shift(H), gen_seq(T).

collect(Goal, Vs) :-
    reset(Goal, Ball, Cont),
    (   Cont == 0
    ->  Vs = []
    ;   Vs = [Ball|Rest],
        collect(Cont, Rest)
    ).

choice_gen :-
    (X = a ; X = b),
    shift(X),
    (Y = 1 ; Y = 2),
    shift(p(X, Y)).

% Forward-trail binding made BEFORE shift, verified after resume and backtrack
trail_gen(X, Y) :-
    X = before_shift,
    shift(mid(X)),
    Y = after_shift(X).

% Direct-style deterministic wrappers calling dynamic shift
det_wrap1(G) :- call(G).
det_wrap2(G, Tag) :- det_wrap1(G), Tag = done.

% Catch inside reset surviving shift/resume
catch_inside_gen :-
    catch(
        (shift(paused), throw(inner_boom)),
        inner_boom,
        shift(recovered)
    ).

test_reset_normal :-
    reset((X = 42, Y is X + 1), Ball, Cont),
    (var(Ball) -> BSt = unbound ; BSt = bound(Ball)),
    show_c(r(X, Y, BSt, Cont)).

test_single_shift_resume :-
    reset((A = pre, shift(hi(A)), B = post(A)), Ball, Cont),
    (var(B) -> BBefore = unbound ; BBefore = bound(B)),
    (Cont \== 0 -> HasCont = cont ; HasCont = zero),
    reset(Cont, _, Cont2),
    show_c(r(A, Ball, BBefore, HasCont, B, Cont2)).

test_multi_step_gen :-
    collect(gen_seq([10, 20, 30, 40]), Vs),
    collect(gen_seq([]), VsEmpty),
    show_c(r(Vs, VsEmpty)).

test_nested_reset :-
    reset(
        (   reset((shift(inner1), shift(inner2)), B1, C1),
            shift(outer1(B1)),
            reset(C1, B2, C2),
            reset(C2, _, C3),
            shift(outer2(B2, C3))
        ),
        OB1, OC1),
    reset(OC1, OB2, OC2),
    reset(OC2, _, OC3),
    show_c(r(OB1, OB2, OC3)).

test_forward_trail_and_bt :-
    findall(S, collect(choice_gen, S), Choices),
    % Forward trail: X bound before shift must survive into resume AND undo on backtrack
    findall(r(X, B, Y),
        (   reset(trail_gen(X, Y), B, C),
            (   reset(C, _, _)
            ;   Y = alt_branch
            )
        ),
        TrailRes),
    show_c(r(Choices, TrailRes)).

test_multishot :-
    reset((shift(ask(X)), Y is X * 10 + 1, shift(ans(Y))), ask(Var), Cont),
    findall(A, (Var = 2, reset(Cont, ans(A), _)), R1),
    findall(A, (Var = 5, reset(Cont, ans(A), _)), R2),
    (var(Var) -> VAfter = unbound ; VAfter = bound(Var)),
    show_c(r(R1, R2, VAfter)).

test_catch_throw_outer :-
    catch(
        reset((shift(s1), throw(boom)), B1, C1),
        E,
        Res = early(E)
    ),
    (   var(Res)
    ->  catch(
            reset(C1, _, _),
            E2,
            Res = resumed_caught(B1, E2)
        )
    ;   true
    ),
    show_c(Res).

test_catch_throw_inner :-
    collect(catch_inside_gen, Vs),
    show_c(Vs).

test_uncaught_shift :-
    catch(shift(orphan), error(Err, _), Res = err(Err)),
    show_c(Res).

test_direct_soundness :-
    reset(det_wrap2(shift(escaped), Tag), B, C),
    (var(Tag) -> T1 = unbound ; T1 = bound(Tag)),
    reset(C, _, C2),
    show_c(r(B, T1, Tag, C2)).

main :-
    run_case(reset_normal, test_reset_normal),
    run_case(single_shift_resume, test_single_shift_resume),
    run_case(multi_step_gen, test_multi_step_gen),
    run_case(nested_reset, test_nested_reset),
    run_case(forward_trail_bt, test_forward_trail_and_bt),
    run_case(multishot, test_multishot),
    run_case(catch_throw_outer, test_catch_throw_outer),
    run_case(catch_throw_inner, test_catch_throw_inner),
    run_case(uncaught_shift, test_uncaught_shift),
    run_case(direct_soundness, test_direct_soundness),
    halt.
