:- module(q_reexp, [dbl/2]).
:- reexport(q_base, [add1/2]).

dbl(X, Y) :- Y is X * 2.
