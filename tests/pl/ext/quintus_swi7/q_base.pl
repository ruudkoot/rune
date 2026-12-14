:- module(q_base, [
    add1/2,
    sub1/2,
    op(500, yfx, +++),
    (+++)/2,
    apply_twice/3
]).

:- op(500, yfx, +++).
:- meta_predicate apply_twice(2, +, -).

add1(X, Y) :- Y is X + 1.
sub1(X, Y) :- Y is X - 1.
'+++'(A, B) :- A < B.

apply_twice(Pred, X, Z) :-
    call(Pred, X, Y),
    call(Pred, Y, Z).

secret_val(99).
