% E7 ISO 13211-2 module 3: binary search tree
:- module(m_tree).
:- export([bst_build/2, bst_inorder/2, bst_sum/2]).
:- end_module(m_tree).

:- body(m_tree).
bst_insert(empty, K, node(empty, K, empty)).
bst_insert(node(L, V, R), K, node(L1, V, R)) :-
    K < V, !,
    bst_insert(L, K, L1).
bst_insert(node(L, V, R), K, node(L, V, R1)) :-
    K > V, !,
    bst_insert(R, K, R1).
bst_insert(T, _, T).

bst_build_acc([], T, T).
bst_build_acc([K|Ks], T0, T) :-
    bst_insert(T0, K, T1),
    bst_build_acc(Ks, T1, T).

bst_build(Ks, T) :- bst_build_acc(Ks, empty, T).

bst_inorder_dl(empty, Tail, Tail).
bst_inorder_dl(node(L, V, R), Head, Tail) :-
    bst_inorder_dl(L, Head, [V|Mid]),
    bst_inorder_dl(R, Mid, Tail).

bst_inorder(T, Xs) :- bst_inorder_dl(T, Xs, []).

bst_sum(empty, 0).
bst_sum(node(L, V, R), S) :-
    bst_sum(L, SL),
    bst_sum(R, SR),
    S is SL + V + SR.
:- end_body(m_tree).
