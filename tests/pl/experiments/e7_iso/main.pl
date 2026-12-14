% E7 ISO 13211-2 entry module combining m_math, m_list, m_tree, m_stats.
:- ensure_loaded(m_math).
:- ensure_loaded(m_list).
:- ensure_loaded(m_tree).
:- ensure_loaded(m_stats).

:- module(m_main).
:- import(m_list, [iota/3, rev_list/2, sum_list/2, list_gcd/2]).
:- import(m_tree, [bst_build/2, bst_sum/2]).
:- import(m_stats, [fact/2, score/3]).
:- export([run/0]).
:- end_module(m_main).

:- body(m_main).
run :-
    iota(1, 20, L),
    rev_list(L, R),
    sum_list(R, Sum),
    list_gcd([48, 18, 30, 12], G),
    bst_build([7, 3, 11, 1, 5, 9, 13], T),
    bst_sum(T, TSum),
    fact(6, F6),
    score(Sum, TSum, Sc),
    write(e7_iso(Sum, G, TSum, F6, Sc)), nl.
:- end_body(m_main).
