% E7 ISO 13211-2 module 4: leaf formatting/scoring module (edited during E7 incremental step)
:- module(m_stats).
:- reexport(m_math, [fact/2]).
:- import(m_math, [sum_squares/2]).
:- export([score/3]).
:- end_module(m_stats).

:- body(m_stats).
score(Sum, TreeSum, Out) :-
    sum_squares(10, Sq),
    Out is Sum + TreeSum + Sq.
:- end_body(m_stats).
