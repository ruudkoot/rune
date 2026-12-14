% E7 ISO 13211-2 module 1: integer math utilities
:- module(m_math).
:- export([fact/2, gcd/3, ipow/3, sum_squares/2]).
:- end_module(m_math).

:- body(m_math).
fact(0, 1) :- !.
fact(N, F) :-
    N > 0,
    N1 is N - 1,
    fact(N1, F1),
    F is N * F1.

gcd(A, 0, A) :- !.
gcd(A, B, G) :-
    B > 0,
    R is A mod B,
    gcd(B, R, G).

ipow(_, 0, 1) :- !.
ipow(B, E, R) :-
    E > 0,
    E1 is E - 1,
    ipow(B, E1, R1),
    R is B * R1.

sum_squares(0, 0) :- !.
sum_squares(N, S) :-
    N > 0,
    N1 is N - 1,
    sum_squares(N1, S1),
    S is S1 + N * N.
:- end_body(m_math).
