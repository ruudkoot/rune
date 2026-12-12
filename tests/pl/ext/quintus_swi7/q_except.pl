:- module(q_except, [run_except/1]).
:- use_module(q_base, except([sub1/2])).

run_except(R) :-
    add1(10, A),
    (2 +++ 5 -> Op = ok ; Op = fail),
    R = exc(A, Op).
