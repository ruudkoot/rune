:- use_module(q_reexp).
:- use_module(q_base, [sub1/2, (+++)/2, op(500, yfx, +++), apply_twice/3]).
:- use_module(q_use_reexp_all).
:- use_module(q_except).
:- use_module(library(lists)).

local_step(X, Y) :- Y is X + 3.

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

test_reexport_selective :- add1(5, A), dbl(A, B), show_c(p(A, B)).
test_reexport_all :- run_reexp_all(RA), show_c(RA).
test_use_module_selective :- sub1(10, C), show_c(C).
test_op_export :- (3 +++ 7 -> R1 = lt ; R1 = ge), (7 +++ 3 -> R2 = lt ; R2 = ge), show_c(p(R1, R2)).
test_use_module_except :- run_except(RE), show_c(RE).
test_library_lists :- append([1, 2], [3, 4], L1), reverse(L1, L2), length(L2, N), show_c(p(L2, N)).
test_qual_exported :- q_base:add1(20, Q1), q_reexp:dbl(Q1, Q2), show_c(p(Q1, Q2)).
test_qual_private :- q_base:secret_val(S), show_c(S).
test_meta_predicate :- apply_twice(local_step, 4, M), show_c(M).
test_meta_call_imported :- G = add1(5, A), call(G), show_c(A).

main :-
    run_case(reexport_selective, test_reexport_selective),
    run_case(reexport_all, test_reexport_all),
    run_case(use_module_selective, test_use_module_selective),
    run_case(op_export, test_op_export),
    run_case(use_module_except, test_use_module_except),
    run_case(library_lists, test_library_lists),
    run_case(qual_exported, test_qual_exported),
    run_case(qual_private, test_qual_private),
    run_case(meta_predicate, test_meta_predicate),
    run_case(meta_call_imported, test_meta_call_imported),
    halt.
