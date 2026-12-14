:- use_module(library(chr)).
:- use_module(library(lists)).

:- chr_option(debug, off).
:- chr_constraint tick/1, latch/1, a/1, b/1, c/1, triple/1, gcheck/1,
                  tag/1, seen/1, prop_a/1, prop_b/1.

% Named rule with pragma passive(Id)
pass_rule @ tick(X) # Id, latch(Y) <=> X =:= Y | true pragma passive(Id).

% 3-headed simplification rule
tri_rule @ a(X), b(X), c(X) <=> triple(X).

% Guard binding check: must not bind unbound variable in head
guard_nb @ gcheck(X) <=> X = 1 | seen(bad_guard).

% Propagation rule to test history rollback on backtracking
prop_rule @ prop_a(X) ==> prop_b(X).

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

test_pragma_passive :-
    % latch(5) first then passive tick(5) -> must NOT fire
    latch(5), tick(5),
    findall(T, find_chr_constraint(tick(T)), T1),
    % tick(7) first then active latch(7) -> MUST fire and remove both
    tick(7), latch(7),
    findall(T, find_chr_constraint(tick(T)), T2),
    findall(L, find_chr_constraint(latch(L)), L2),
    show_c(r(T1, T2, L2)).

test_multihead_rev_order :-
    findall(Ts, (c(10), b(10), a(10), findall(T, find_chr_constraint(triple(T)), Ts)), [R]),
    show_c(R).

test_multihead_fwd_order :-
    findall(Ts, (a(20), b(20), c(20), findall(T, find_chr_constraint(triple(T)), Ts)), [R]),
    show_c(R).

test_guard_nonbinding :-
    gcheck(U),
    (var(U) -> USt = unbound ; USt = bound(U)),
    findall(S, find_chr_constraint(seen(S)), Ss),
    show_c(r(USt, Ss)).

test_prop_backtrack :-
    findall(Bs,
        (   (prop_a(1), findall(B, find_chr_constraint(prop_b(B)), Bs))
        ;   (prop_a(2), findall(B, find_chr_constraint(prop_b(B)), Bs))
        ),
        Res),
    show_c(Res).

test_show_store :-
    findall(ok, (tag(alpha), chr_show_store(user)), _).

main :-
    % Test chr_show_store/1 first while store is clean (undone on fail!)
    write('show_store: '),
    (tag(alpha), chr_show_store(user), fail ; true),
    run_case(pragma_passive, test_pragma_passive),
    run_case(multihead_rev_order, test_multihead_rev_order),
    run_case(multihead_fwd_order, test_multihead_fwd_order),
    run_case(guard_nonbinding, test_guard_nonbinding),
    run_case(prop_backtrack, test_prop_backtrack),
    halt.
