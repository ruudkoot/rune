:- module(q_use_reexp_all, [run_reexp_all/1]).
:- use_module(q_reexp_all).

run_reexp_all(R) :-
    add1(1, A),
    sub1(5, B),
    R = ra(A, B).
