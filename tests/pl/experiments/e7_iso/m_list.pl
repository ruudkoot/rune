% E7 ISO 13211-2 module 2: list algorithms importing m_math
:- module(m_list).
:- import(m_math, [gcd/3]).
:- export([rev_list/2, sum_list/2, list_gcd/2, iota/3]).
:- end_module(m_list).

:- body(m_list).
rev_acc([], Acc, Acc).
rev_acc([H|T], Acc, R) :- rev_acc(T, [H|Acc], R).

rev_list(L, R) :- rev_acc(L, [], R).

sum_acc([], Acc, Acc).
sum_acc([H|T], Acc, S) :-
    Acc1 is Acc + H,
    sum_acc(T, Acc1, S).

sum_list(L, S) :- sum_acc(L, 0, S).

list_gcd([X], X) :- !.
list_gcd([X, Y|Xs], G) :-
    gcd(X, Y, G1),
    list_gcd([G1|Xs], G).

iota(Lo, Hi, []) :- Lo > Hi, !.
iota(Lo, Hi, [Lo|T]) :-
    Lo1 is Lo + 1,
    iota(Lo1, Hi, T).
:- end_body(m_list).
