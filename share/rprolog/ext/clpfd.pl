%% CLP(FD): Constraint Logic Programming over Finite Domains
%% Backed by Rune's arbitrary-precision FD solver (`lib/fd` via `$clpfd_*`
%% primitives).
%% SWI-Prolog 9.0.4 export and operator parity (70 predicates + 17 operators).

:- module(clpfd, [
    op(760, yfx, #<==>),
    op(750, xfy, #==>),
    op(750, yfx, #<==),
    op(740, yfx, #\/),
    op(730, yfx, #\),
    op(720, yfx, #/\),
    op(710,  fy, #\),
    op(700, xfx, #>),
    op(700, xfx, #<),
    op(700, xfx, #>=),
    op(700, xfx, #=<),
    op(700, xfx, #=),
    op(700, xfx, #\=),
    op(700, xfx, in),
    op(700, xfx, ins),
    op(700, xfx, in_set),
    op(450, xfx, ..),
    (#>)/2,
    (#<)/2,
    (#>=)/2,
    (#=<)/2,
    (#=)/2,
    (#\=)/2,
    (#\)/1,
    (#<==>)/2,
    (#==>)/2,
    (#<==)/2,
    (#\/)/2,
    (#\)/2,
    (#/\)/2,
    (in)/2,
    (ins)/2,
    (in_set)/2,
    all_different/1,
    all_distinct/1,
    sum/3,
    scalar_product/4,
    tuples_in/2,
    labeling/2,
    label/1,
    indomain/1,
    lex_chain/1,
    serialized/2,
    global_cardinality/2,
    global_cardinality/3,
    circuit/1,
    cumulative/1,
    cumulative/2,
    disjoint2/1,
    element/3,
    automaton/3,
    automaton/8,
    transpose/2,
    zcompare/3,
    chain/2,
    fd_var/1,
    fd_inf/2,
    fd_sup/2,
    fd_size/2,
    fd_dom/2,
    fd_degree/2,
    fd_set/2,
    is_fdset/1,
    empty_fdset/1,
    fdset_parts/4,
    empty_interval/2,
    fdset_interval/3,
    fdset_singleton/2,
    fdset_min/2,
    fdset_max/2,
    fdset_size/2,
    list_to_fdset/2,
    fdset_to_list/2,
    range_to_fdset/2,
    fdset_to_range/2,
    fdset_add_element/3,
    fdset_del_element/3,
    fdset_disjoint/2,
    fdset_intersect/2,
    fdset_intersection/3,
    fdset_member/2,
    fdset_eq/2,
    fdset_subset/2,
    fdset_subtract/3,
    fdset_union/3,
    fdset_union/2,
    fdset_complement/2
]).

:- op(760, yfx, #<==>).
:- op(750, xfy, #==>).
:- op(750, yfx, #<==).
:- op(740, yfx, #\/).
:- op(730, yfx, #\).
:- op(720, yfx, #/\).
:- op(710,  fy, #\).
:- op(700, xfx, [#>, #<, #>=, #=<, #=, #\=, in, ins, in_set]).
:- op(450, xfx, ..).

%% ---- Arithmetic relational constraints ----

A #= B :-
    fd_post_rel(A, B, '#=', (A #= B)).

A #\= B :-
    fd_post_rel(A, B, '#\\=', (A #\= B)).

A #< B :-
    fd_post_rel(A, B, '#<', (A #< B)).

A #=< B :-
    fd_post_rel(A, B, '#=<', (A #=< B)).

A #> B :-
    fd_post_rel(A, B, '#>', (A #> B)).

A #>= B :-
    fd_post_rel(A, B, '#>=', (A #>= B)).

fd_post_rel(A, B, Rel, GoalTerm) :-
    fd_flatten_expr(A, LinA, [], Vars1),
    fd_flatten_expr(B, LinB, Vars1, Vars2),
    fd_lin_sub(LinA, LinB, lin(Terms, Const)),
    Rhs is -Const,
    '$clpfd_linear'(Terms, Rel, Rhs),
    fd_link_peers(Vars2),
    fd_record_goal(Vars2, GoalTerm),
    fd_sync_vars(Vars2).

%% ---- Boolean & reified constraints ----

#\ P :-
    fd_reify_expr(P, Bp, [], Vars),
    '$clpfd_in'(Bp, 0),
    fd_link_peers(Vars),
    fd_record_goal(Vars, (#\ P)),
    fd_sync_vars(Vars).

P #/\ Q :-
    fd_post_bool_true(P),
    fd_post_bool_true(Q).

P #\/ Q :-
    fd_reify_expr(P, Bp, [], Vars1),
    fd_reify_expr(Q, Bq, Vars1, Vars2),
    '$clpfd_new_var'(1, One),
    '$clpfd_bool'(or, [One, Bp, Bq]),
    fd_link_peers(Vars2),
    fd_record_goal(Vars2, (P #\/ Q)),
    fd_sync_vars(Vars2).

P #\ Q :-
    fd_reify_expr(P, Bp, [], Vars1),
    fd_reify_expr(Q, Bq, Vars1, Vars2),
    '$clpfd_new_var'(1, One),
    '$clpfd_bool'(xor, [One, Bp, Bq]),
    fd_link_peers(Vars2),
    fd_record_goal(Vars2, (P #\ Q)),
    fd_sync_vars(Vars2).

P #==> Q :-
    fd_reify_expr(P, Bp, [], Vars1),
    fd_reify_expr(Q, Bq, Vars1, Vars2),
    '$clpfd_new_var'(1, One),
    '$clpfd_bool'(imp, [One, Bp, Bq]),
    fd_link_peers(Vars2),
    fd_record_goal(Vars2, (P #==> Q)),
    fd_sync_vars(Vars2).

P #<== Q :-
    Q #==> P.

P #<==> Q :-
    (   var(Q), \+ var(P) ->
        fd_ensure_bool_var(Q, Bq, [], Vars1),
        fd_reify_into(P, Bq, Vars1, Vars2)
    ;   var(P), \+ var(Q) ->
        fd_ensure_bool_var(P, Bp, [], Vars1),
        fd_reify_into(Q, Bp, Vars1, Vars2)
    ;   fd_reify_expr(P, Bp, [], Vars1),
        fd_reify_expr(Q, Bq, Vars1, Vars2),
        '$clpfd_linear'([1*Bp, (-1)*Bq], '#=', 0)
    ),
    fd_link_peers(Vars2),
    fd_record_goal(Vars2, (P #<==> Q)),
    fd_sync_vars(Vars2).

fd_post_bool_true(B) :-
    var(B), !,
    B = 1.
fd_post_bool_true(1) :- !.
fd_post_bool_true(0) :- !, fail.
fd_post_bool_true(A #= B) :- !, A #= B.
fd_post_bool_true(A #\= B) :- !, A #\= B.
fd_post_bool_true(A #< B) :- !, A #< B.
fd_post_bool_true(A #=< B) :- !, A #=< B.
fd_post_bool_true(A #> B) :- !, A #> B.
fd_post_bool_true(A #>= B) :- !, A #>= B.
fd_post_bool_true(X in D) :- !, X in D.
fd_post_bool_true(X in_set S) :- !, X in_set S.
fd_post_bool_true(#\ P) :- !, #\ P.
fd_post_bool_true(P #/\ Q) :- !, P #/\ Q.
fd_post_bool_true(P #\/ Q) :- !, P #\/ Q.
fd_post_bool_true(P #\ Q) :- !, P #\ Q.
fd_post_bool_true(P #==> Q) :- !, P #==> Q.
fd_post_bool_true(P #<== Q) :- !, P #<== Q.
fd_post_bool_true(P #<==> Q) :- !, P #<==> Q.
fd_post_bool_true(Bad) :-
    throw(error(domain_error(clpfd_reifiable_expression, Bad), (#/\)/2)).

fd_ensure_bool_var(X, Vid, Vs0, Vs1) :-
    fd_ensure_var(X, Vid, Vs0, Vs1),
    '$clpfd_in'(Vid, 0..1).

fd_reify_expr(B, Vid, Vs0, Vs1) :-
    var(B), !,
    fd_ensure_bool_var(B, Vid, Vs0, Vs1).
fd_reify_expr(0, Vid, Vs, Vs) :- !,
    '$clpfd_new_var'(0, Vid).
fd_reify_expr(1, Vid, Vs, Vs) :- !,
    '$clpfd_new_var'(1, Vid).
fd_reify_expr(Expr, Vid, Vs0, Vs1) :-
    '$clpfd_new_var'(0..1, Vid),
    fd_reify_into(Expr, Vid, Vs0, Vs1).

fd_reify_into(B, BTarget, Vs0, Vs1) :-
    var(B), !,
    fd_ensure_bool_var(B, VidB, Vs0, Vs1),
    '$clpfd_linear'([1*BTarget, (-1)*VidB], '#=', 0).
fd_reify_into(0, BTarget, Vs, Vs) :- !,
    '$clpfd_in'(BTarget, 0).
fd_reify_into(1, BTarget, Vs, Vs) :- !,
    '$clpfd_in'(BTarget, 1).
fd_reify_into(A #= B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#=', BTarget, Vs0, Vs2).
fd_reify_into(A #\= B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#\\=', BTarget, Vs0, Vs2).
fd_reify_into(A #< B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#<', BTarget, Vs0, Vs2).
fd_reify_into(A #=< B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#=<', BTarget, Vs0, Vs2).
fd_reify_into(A #> B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#>', BTarget, Vs0, Vs2).
fd_reify_into(A #>= B, BTarget, Vs0, Vs2) :- !,
    fd_reify_rel(A, B, '#>=', BTarget, Vs0, Vs2).
fd_reify_into(X in Dom, BTarget, Vs0, Vs1) :- !,
    fd_parse_range(Dom, RawDom),
    fd_ensure_var(X, Vx, Vs0, Vs1),
    '$clpfd_reify_domain'(BTarget, Vx, RawDom).
fd_reify_into(X in_set Set, BTarget, Vs0, Vs1) :- !,
    fd_expect_fdset(Set, RawDom, (in_set)/2),
    fd_ensure_var(X, Vx, Vs0, Vs1),
    '$clpfd_reify_domain'(BTarget, Vx, RawDom).
fd_reify_into(#\ P, BTarget, Vs0, Vs1) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    '$clpfd_bool'(not, [Bp, BTarget]).
fd_reify_into(P #/\ Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    fd_reify_expr(Q, Bq, Vs1, Vs2),
    '$clpfd_bool'(and, [BTarget, Bp, Bq]).
fd_reify_into(P #\/ Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    fd_reify_expr(Q, Bq, Vs1, Vs2),
    '$clpfd_bool'(or, [BTarget, Bp, Bq]).
fd_reify_into(P #\ Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    fd_reify_expr(Q, Bq, Vs1, Vs2),
    '$clpfd_bool'(xor, [BTarget, Bp, Bq]).
fd_reify_into(P #==> Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    fd_reify_expr(Q, Bq, Vs1, Vs2),
    '$clpfd_bool'(imp, [BTarget, Bp, Bq]).
fd_reify_into(P #<== Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(Q, Bq, Vs0, Vs1),
    fd_reify_expr(P, Bp, Vs1, Vs2),
    '$clpfd_bool'(imp, [BTarget, Bq, Bp]).
fd_reify_into(P #<==> Q, BTarget, Vs0, Vs2) :- !,
    fd_reify_expr(P, Bp, Vs0, Vs1),
    fd_reify_expr(Q, Bq, Vs1, Vs2),
    '$clpfd_bool'(equiv, [BTarget, Bp, Bq]).
fd_reify_into(Bad, _, _, _) :-
    throw(error(domain_error(clpfd_reifiable_expression, Bad), clpfd)).

fd_reify_rel(A, B, Rel, BTarget, Vs0, Vs2) :-
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    fd_lin_sub(LinA, LinB, lin(Terms, Const)),
    Rhs is -Const,
    '$clpfd_reify_linear'(BTarget, Terms, Rel, Rhs).

%% ---- Domain membership ----

X in Dom :-
    fd_parse_range(Dom, RawDom),
    fd_constrain_raw(X, RawDom).

Vs ins Dom :-
    fd_check_list(Vs, (ins)/2),
    fd_parse_range(Dom, RawDom),
    fd_ins_raw(Vs, RawDom).

fd_ins_raw([], _).
fd_ins_raw([V|Vs], RawDom) :-
    fd_constrain_raw(V, RawDom),
    fd_ins_raw(Vs, RawDom).

X in_set Set :-
    fd_expect_fdset(Set, RawDom, (in_set)/2),
    fd_constrain_raw(X, RawDom).

fd_constrain_raw(X, RawDom) :-
    (   integer(X) ->
        fd_intervals_member(X, RawDom)
    ;   var(X) ->
        fd_ensure_var(X, Vx, [], Vars),
        '$clpfd_in'(Vx, RawDom),
        fd_sync_vars(Vars)
    ;   throw(error(type_error(integer, X), (in)/2))
    ).

%% ---- Domain inspection & zcompare/3 ----

fd_var(X) :-
    var(X),
    get_attr(X, clpfd, fd_var(_, _, _)).

fd_inf(X, Inf) :-
    (   integer(X) ->
        Inf = X
    ;   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_info'(Vid, fd_info(_, Inf, _, _, _))
    ;   var(X) ->
        Inf = inf
    ;   throw(error(type_error(integer, X), fd_inf/2))
    ).

fd_sup(X, Sup) :-
    (   integer(X) ->
        Sup = X
    ;   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_info'(Vid, fd_info(_, _, Sup, _, _))
    ;   var(X) ->
        Sup = sup
    ;   throw(error(type_error(integer, X), fd_sup/2))
    ).

fd_size(X, Size) :-
    (   integer(X) ->
        Size = 1
    ;   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_info'(Vid, fd_info(_, _, _, Size, _))
    ;   var(X) ->
        Size = sup
    ;   throw(error(type_error(integer, X), fd_size/2))
    ).

fd_degree(X, Deg) :-
    (   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_info'(Vid, fd_info(_, _, _, _, Deg))
    ;   integer(X) ->
        Deg = 0
    ;   var(X) ->
        Deg = 0
    ;   throw(error(type_error(integer, X), fd_degree/2))
    ).

fd_dom(X, Dom) :-
    (   integer(X) ->
        Dom = X
    ;   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_domain'(Vid, Ivs),
        fd_intervals_to_range(Ivs, Dom)
    ;   var(X) ->
        Dom = (inf..sup)
    ;   throw(error(type_error(integer, X), fd_dom/2))
    ).

fd_set(X, Set) :-
    (   integer(X) ->
        Set = '$fdset'([X..X])
    ;   var(X), get_attr(X, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_domain'(Vid, Ivs),
        Set = '$fdset'(Ivs)
    ;   var(X) ->
        Set = '$fdset'([inf..sup])
    ;   throw(error(type_error(integer, X), fd_set/2))
    ).

zcompare(Order, A, B) :-
    (   nonvar(Order) ->
        fd_zcompare_fixed(Order, A, B)
    ;   integer(A), integer(B) ->
        (   A < B -> Order = (<)
        ;   A =:= B -> Order = (=)
        ;   Order = (>)
        )
    ;   fd_zcompare_eval(Order, A, B)
    ).

fd_zcompare_fixed(<, A, B) :- !, A #< B.
fd_zcompare_fixed(=, A, B) :- !, A #= B.
fd_zcompare_fixed(>, A, B) :- !, A #> B.
fd_zcompare_fixed(Bad, _, _) :-
    throw(error(domain_error(order, Bad), zcompare/3)).

fd_zcompare_eval(Order, A, B) :-
    fd_flatten_expr(A, LinA, [], Vars1),
    fd_flatten_expr(B, LinB, Vars1, Vars2),
    fd_lin_sub(LinA, LinB, lin(Terms, Const)),
    (   Terms == [] ->
        (   Const < 0 -> Order = (<)
        ;   Const =:= 0 -> Order = (=)
        ;   Order = (>)
        )
    ;   fd_ensure_var(A_v, Va, Vars2, Vars3),
        fd_ensure_var(B_v, Vb, Vars3, Vars4),
        fd_lin_sub(LinA, lin([1*Va], 0), lin(TA, CA)),
        RhsA is -CA,
        '$clpfd_linear'(TA, '#=', RhsA),
        fd_lin_sub(LinB, lin([1*Vb], 0), lin(TB, CB)),
        RhsB is -CB,
        '$clpfd_linear'(TB, '#=', RhsB),
        '$clpfd_info'(Va, fd_info(_, MinA, MaxA, _, _)),
        '$clpfd_info'(Vb, fd_info(_, MinB, MaxB, _, _)),
        (   fd_bound_lt(MaxA, MinB) ->
            Order = (<)
        ;   fd_bound_gt(MinA, MaxB) ->
            Order = (>)
        ;   fd_bound_eq_int(MinA, MaxA, N),
            fd_bound_eq_int(MinB, MaxB, N) ->
            Order = (=)
        ;   put_attr(Order, clpfd, fd_zcmp(A_v, B_v)),
            fd_link_peers(Vars4),
            fd_sync_vars(Vars4)
        )
    ).

%% ---- Full fdset_* API (SICStus / SWI 9.0.4 compatible) ----

empty_fdset('$fdset'([])).

empty_interval(Min, Max) :-
    fd_check_bound(Min, empty_interval/2),
    fd_check_bound(Max, empty_interval/2),
    (   Min == sup -> true
    ;   Max == inf -> true
    ;   fd_bound_gt(Min, Max)
    ).

is_fdset(S) :-
    nonvar(S),
    S = '$fdset'(Ivs),
    fd_valid_intervals(Ivs, none).

fd_valid_intervals([], _).
fd_valid_intervals([Lo..Hi|Rest], PrevHi) :-
    fd_is_bound(Lo),
    fd_is_bound(Hi),
    Lo \== sup,
    Hi \== inf,
    fd_bound_le(Lo, Hi),
    (   PrevHi == none ->
        true
    ;   integer(PrevHi),
        integer(Lo),
        PrevHi + 1 < Lo
    ),
    fd_valid_intervals(Rest, Hi).

fdset_interval(Set, Min, Max) :-
    fd_check_bound(Min, fdset_interval/3),
    fd_check_bound(Max, fdset_interval/3),
    (   empty_interval(Min, Max) ->
        Set = '$fdset'([])
    ;   '$clpfd_fdset_op'(union, [], Min..Max, Ivs),
        Set = '$fdset'(Ivs)
    ).

fdset_singleton(Set, Elt) :-
    (   var(Elt) ->
        throw(error(instantiation_error, fdset_singleton/2))
    ;   integer(Elt) ->
        Set = '$fdset'([Elt..Elt])
    ;   throw(error(type_error(integer, Elt), fdset_singleton/2))
    ).

fdset_min(Set, Min) :-
    fd_expect_fdset(Set, [Min.._|_], fdset_min/2).

fdset_max(Set, Max) :-
    fd_expect_fdset(Set, Ivs, fdset_max/2),
    Ivs = [_|_],
    fd_last_hi(Ivs, Max).

fd_last_hi([_..Hi], Hi) :- !.
fd_last_hi([_|Rest], Max) :-
    fd_last_hi(Rest, Max).

fdset_size(Set, Size) :-
    fd_expect_fdset(Set, Ivs, fdset_size/2),
    fd_intervals_size(Ivs, 0, Size).

fd_intervals_size([], Acc, Acc).
fd_intervals_size([Lo..Hi|Rest], Acc, Size) :-
    (   (Lo == inf ; Hi == sup) ->
        Size = sup
    ;   Acc1 is Acc + (Hi - Lo + 1),
        fd_intervals_size(Rest, Acc1, Size)
    ).

fdset_member(Elt, Set) :-
    fd_expect_fdset(Set, Ivs, fdset_member/2),
    (   var(Elt) ->
        fd_intervals_enum(Ivs, Elt)
    ;   integer(Elt) ->
        fd_intervals_member(Elt, Ivs)
    ;   throw(error(type_error(integer, Elt), fdset_member/2))
    ).

fdset_add_element(Set, Elt, Res) :-
    fd_expect_fdset(Set, Ivs, fdset_add_element/3),
    fd_check_int(Elt, fdset_add_element/3),
    '$clpfd_fdset_op'(add_element, Ivs, Elt, Out),
    Res = '$fdset'(Out).

fdset_del_element(Set, Elt, Res) :-
    fd_expect_fdset(Set, Ivs, fdset_del_element/3),
    fd_check_int(Elt, fdset_del_element/3),
    '$clpfd_fdset_op'(del_element, Ivs, Elt, Out),
    Res = '$fdset'(Out).

fdset_union(Set1, Set2, Union) :-
    fd_expect_fdset(Set1, Ivs1, fdset_union/3),
    fd_expect_fdset(Set2, Ivs2, fdset_union/3),
    '$clpfd_fdset_op'(union, Ivs1, Ivs2, Out),
    Union = '$fdset'(Out).

fdset_union(Sets, Union) :-
    fd_check_list(Sets, fdset_union/2),
    fd_union_list(Sets, [], Out),
    Union = '$fdset'(Out).

fd_union_list([], Acc, Acc).
fd_union_list([S|Ss], Acc, Out) :-
    fd_expect_fdset(S, Ivs, fdset_union/2),
    '$clpfd_fdset_op'(union, Acc, Ivs, Acc1),
    fd_union_list(Ss, Acc1, Out).

fdset_intersection(Set1, Set2, Inter) :-
    fd_expect_fdset(Set1, Ivs1, fdset_intersection/3),
    fd_expect_fdset(Set2, Ivs2, fdset_intersection/3),
    '$clpfd_fdset_op'(inter, Ivs1, Ivs2, Out),
    Inter = '$fdset'(Out).

fdset_intersect(Set1, Set2) :-
    fd_expect_fdset(Set1, Ivs1, fdset_intersect/2),
    fd_expect_fdset(Set2, Ivs2, fdset_intersect/2),
    '$clpfd_fdset_op'(inter, Ivs1, Ivs2, [_|_]).

fdset_disjoint(Set1, Set2) :-
    fd_expect_fdset(Set1, Ivs1, fdset_disjoint/2),
    fd_expect_fdset(Set2, Ivs2, fdset_disjoint/2),
    '$clpfd_fdset_op'(inter, Ivs1, Ivs2, []).

fdset_subtract(Set1, Set2, Diff) :-
    fd_expect_fdset(Set1, Ivs1, fdset_subtract/3),
    fd_expect_fdset(Set2, Ivs2, fdset_subtract/3),
    '$clpfd_fdset_op'(diff, Ivs1, Ivs2, Out),
    Diff = '$fdset'(Out).

fdset_complement(Set, Comp) :-
    fd_expect_fdset(Set, Ivs, fdset_complement/2),
    '$clpfd_fdset_op'(complement, Ivs, [], Out),
    Comp = '$fdset'(Out).

fdset_subset(Set1, Set2) :-
    fd_expect_fdset(Set1, Ivs1, fdset_subset/2),
    fd_expect_fdset(Set2, Ivs2, fdset_subset/2),
    '$clpfd_fdset_op'(diff, Ivs1, Ivs2, []).

fdset_eq(Set1, Set2) :-
    fd_expect_fdset(Set1, Ivs1, fdset_eq/2),
    fd_expect_fdset(Set2, Ivs2, fdset_eq/2),
    Ivs1 == Ivs2.

fdset_parts(Set, Min, Max, Rest) :-
    (   nonvar(Set) ->
        fd_expect_fdset(Set, [Min..Max|Tail], fdset_parts/4),
        Rest = '$fdset'(Tail)
    ;   fd_expect_fdset(Rest, Tail, fdset_parts/4),
        \+ empty_interval(Min, Max),
        '$clpfd_fdset_op'(union, [Min..Max], Tail, Out),
        Set = '$fdset'(Out)
    ).

list_to_fdset(List, Set) :-
    fd_check_int_list(List, list_to_fdset/2),
    '$clpfd_fdset_op'(union, [], List, Out),
    Set = '$fdset'(Out).

fdset_to_list(Set, List) :-
    fd_expect_fdset(Set, Ivs, fdset_to_list/2),
    fd_intervals_to_list(Ivs, List).

fd_intervals_to_list([], []).
fd_intervals_to_list([Lo..Hi|Rest], List) :-
    (   (Lo == inf ; Hi == sup) ->
        throw(error(representation_error(infinite_domain), fdset_to_list/2))
    ;   fd_range_to_list(Lo, Hi, List, Tail),
        fd_intervals_to_list(Rest, Tail)
    ).

fd_range_to_list(Cur, Hi, Tail, Tail) :-
    Cur > Hi, !.
fd_range_to_list(Cur, Hi, [Cur|Rest], Tail) :-
    Next is Cur + 1,
    fd_range_to_list(Next, Hi, Rest, Tail).

range_to_fdset(Range, Set) :-
    fd_parse_range(Range, Ivs),
    Set = '$fdset'(Ivs).

fdset_to_range(Set, Range) :-
    fd_expect_fdset(Set, Ivs, fdset_to_range/2),
    fd_intervals_to_range(Ivs, Range).

%% ---- Global constraints ----

all_different(Vars) :-
    fd_check_list(Vars, all_different/1),
    fd_vars_to_vids(Vars, Vids, [], UserVars),
    '$clpfd_all_different'(Vids),
    fd_link_peers(UserVars),
    fd_record_goal(UserVars, all_different(Vars)),
    fd_sync_vars(UserVars).

all_distinct(Vars) :-
    fd_check_list(Vars, all_distinct/1),
    fd_vars_to_vids(Vars, Vids, [], UserVars),
    '$clpfd_all_distinct'(Vids),
    fd_link_peers(UserVars),
    fd_record_goal(UserVars, all_distinct(Vars)),
    fd_sync_vars(UserVars).

sum(Vars, Rel, Expr) :-
    fd_check_list(Vars, sum/3),
    fd_check_rel(Rel, sum/3),
    fd_ones_like(Vars, Coeffs),
    scalar_product(Coeffs, Vars, Rel, Expr).

fd_ones_like([], []).
fd_ones_like([_|Vs], [1|Cs]) :-
    fd_ones_like(Vs, Cs).

scalar_product(Coeffs, Vars, Rel, Expr) :-
    fd_check_int_list(Coeffs, scalar_product/4),
    fd_check_list(Vars, scalar_product/4),
    fd_check_rel(Rel, scalar_product/4),
    fd_build_scalar_lin(Coeffs, Vars, [], RawTerms, 0, ConstSum, [], UserVars1),
    fd_flatten_expr(Expr, LinExpr, UserVars1, UserVars2),
    fd_lin_norm(RawTerms, NormTerms),
    fd_lin_sub(lin(NormTerms, ConstSum), LinExpr, lin(FinalTerms, FinalConst)),
    Rhs is -FinalConst,
    '$clpfd_linear'(FinalTerms, Rel, Rhs),
    fd_link_peers(UserVars2),
    fd_record_goal(UserVars2, scalar_product(Coeffs, Vars, Rel, Expr)),
    fd_sync_vars(UserVars2).

fd_build_scalar_lin([], [], Terms, Terms, C, C, UVs, UVs) :- !.
fd_build_scalar_lin([K|Ks], [V|Vs], Ts0, TsOut, C0, COut, UVs0, UVsOut) :- !,
    (   K =:= 0 ->
        Ts1 = Ts0,
        C1 = C0,
        UVs1 = UVs0
    ;   integer(V) ->
        Ts1 = Ts0,
        C1 is C0 + K * V,
        UVs1 = UVs0
    ;   var(V) ->
        fd_ensure_var(V, Vid, UVs0, UVs1),
        Ts1 = [K*Vid|Ts0],
        C1 = C0
    ;   throw(error(type_error(integer, V), scalar_product/4))
    ),
    fd_build_scalar_lin(Ks, Vs, Ts1, TsOut, C1, COut, UVs1, UVsOut).
fd_build_scalar_lin(Cs, Vs, _, _, _, _, _, _) :-
    throw(error(domain_error(same_length_lists, Cs-Vs), scalar_product/4)).

global_cardinality(Vars, Pairs) :-
    global_cardinality(Vars, Pairs, []).

global_cardinality(Vars, Pairs, Options) :-
    fd_check_list(Vars, global_cardinality/3),
    fd_check_list(Pairs, global_cardinality/3),
    fd_check_list(Options, global_cardinality/3),
    fd_parse_gcc_opts(Options, true, Closed, none, CostOpt),
    fd_vars_to_vids(Vars, Vids, [], UVs1),
    fd_gcc_pairs_to_vids(Pairs, RawPairs, Keys, UVs1, UVs2),
    '$clpfd_gcc'(Vids, RawPairs, Closed),
    fd_apply_gcc_cost(CostOpt, Vars, Keys),
    fd_link_peers(UVs2),
    fd_record_goal(UVs2, global_cardinality(Vars, Pairs, Options)),
    fd_sync_vars(UVs2).

fd_parse_gcc_opts([], Closed, Closed, Cost, Cost).
fd_parse_gcc_opts([Opt|Opts], Closed0, ClosedOut, Cost0, CostOut) :-
    (   var(Opt) ->
        throw(error(instantiation_error, global_cardinality/3))
    ;   Opt = consistency(Mode), (Mode == domain ; Mode == value) ->
        Closed1 = Closed0, Cost1 = Cost0
    ;   Opt = closed(B), (B == true ; B == false) ->
        Closed1 = B, Cost1 = Cost0
    ;   Opt = cost(CostVar, Matrix) ->
        Closed1 = Closed0, Cost1 = cost(CostVar, Matrix)
    ;   throw(error(domain_error(gcc_option, Opt), global_cardinality/3))
    ),
    fd_parse_gcc_opts(Opts, Closed1, ClosedOut, Cost1, CostOut).

fd_gcc_pairs_to_vids([], [], [], UVs, UVs).
fd_gcc_pairs_to_vids([Pair|Rest], [K-CVid|RawRest], [K|Keys], UVs0, UVs2) :-
    (   nonvar(Pair), Pair = (K-C), integer(K) ->
        fd_ensure_var(C, CVid, UVs0, UVs1),
        fd_gcc_pairs_to_vids(Rest, RawRest, Keys, UVs1, UVs2)
    ;   throw(error(domain_error(gcc_pair, Pair), global_cardinality/3))
    ).

fd_apply_gcc_cost(none, _, _) :- !.
fd_apply_gcc_cost(cost(CostVar, Matrix), Vars, Keys) :-
    fd_gcc_cost_terms(Vars, Matrix, Keys, CostTerms),
    sum(CostTerms, '#=', CostVar).

fd_gcc_cost_terms([], [], _, []) :- !.
fd_gcc_cost_terms([V|Vs], [Row|Rows], Keys, [CV|CVs]) :- !,
    element(Idx, Keys, V),
    element(Idx, Row, CV),
    fd_gcc_cost_terms(Vs, Rows, Keys, CVs).
fd_gcc_cost_terms(Vs, Mat, _, _) :-
    throw(error(domain_error(same_length_lists, Vs-Mat), global_cardinality/3)).

element(Idx, List, Val) :-
    fd_check_list(List, element/3),
    fd_ensure_var(Idx, IdxVid, [], UVs1),
    fd_vars_to_vids(List, ArrVids, UVs1, UVs2),
    fd_ensure_var(Val, ValVid, UVs2, UVs3),
    '$clpfd_element'(IdxVid, ArrVids, ValVid),
    fd_link_peers(UVs3),
    fd_record_goal(UVs3, element(Idx, List, Val)),
    fd_sync_vars(UVs3).

tuples_in(Rows, Tuples) :-
    fd_check_list(Rows, tuples_in/2),
    fd_check_list(Tuples, tuples_in/2),
    fd_rows_to_vids(Rows, RowsVids, [], UVs),
    fd_check_int_matrix(Tuples, tuples_in/2),
    '$clpfd_tuples_in'(RowsVids, Tuples),
    fd_link_peers(UVs),
    fd_record_goal(UVs, tuples_in(Rows, Tuples)),
    fd_sync_vars(UVs).

fd_rows_to_vids([], [], UVs, UVs).
fd_rows_to_vids([Row|Rows], [Vids|RowsVids], UVs0, UVs2) :-
    fd_check_list(Row, tuples_in/2),
    fd_vars_to_vids(Row, Vids, UVs0, UVs1),
    fd_rows_to_vids(Rows, RowsVids, UVs1, UVs2).

fd_check_int_matrix([], _).
fd_check_int_matrix([Row|Rows], Ctx) :-
    fd_check_int_list(Row, Ctx),
    fd_check_int_matrix(Rows, Ctx).

cumulative(Tasks) :-
    cumulative(Tasks, [limit(1)]).

cumulative(Tasks, Options) :-
    fd_check_list(Tasks, cumulative/2),
    fd_check_list(Options, cumulative/2),
    fd_parse_cum_opts(Options, 1, Lim),
    fd_tasks_to_raw(Tasks, RawTasks, [], UVs1),
    fd_ensure_var(Lim, LimVid, UVs1, UVs2),
    '$clpfd_cumulative'(RawTasks, LimVid),
    fd_link_peers(UVs2),
    fd_record_goal(UVs2, cumulative(Tasks, Options)),
    fd_sync_vars(UVs2).

fd_parse_cum_opts([], Lim, Lim).
fd_parse_cum_opts([Opt|Opts], _, LimOut) :-
    (   var(Opt) ->
        throw(error(instantiation_error, cumulative/2))
    ;   Opt = limit(L) ->
        fd_parse_cum_opts(Opts, L, LimOut)
    ;   throw(error(domain_error(cumulative_option, Opt), cumulative/2))
    ).

fd_tasks_to_raw([], [], UVs, UVs).
fd_tasks_to_raw([T|Ts], [task(SV, DV, EV, HV)|RTs], UVs0, UVsOut) :-
    (   nonvar(T), T = task(S, D, E, H, _) ->
        true
    ;   nonvar(T), T = task(S, D, E, H) ->
        true
    ;   throw(error(domain_error(cumulative_task, T), cumulative/2))
    ),
    fd_ensure_var(S, SV, UVs0, UVs1),
    fd_ensure_var(D, DV, UVs1, UVs2),
    fd_ensure_var(E, EV, UVs2, UVs3),
    fd_ensure_var(H, HV, UVs3, UVs4),
    fd_tasks_to_raw(Ts, RTs, UVs4, UVsOut).

serialized(Starts, Durations) :-
    fd_check_list(Starts, serialized/2),
    fd_check_list(Durations, serialized/2),
    fd_make_serialized_tasks(Starts, Durations, Tasks),
    cumulative(Tasks, [limit(1)]).

fd_make_serialized_tasks([], [], []) :- !.
fd_make_serialized_tasks([S|Ss], [D|Ds], [task(S, D, E, 1, 0)|Ts]) :- !,
    E #= S + D,
    fd_make_serialized_tasks(Ss, Ds, Ts).
fd_make_serialized_tasks(Ss, Ds, _) :-
    throw(error(domain_error(same_length_lists, Ss-Ds), serialized/2)).

disjoint2(Rects) :-
    fd_check_list(Rects, disjoint2/1),
    fd_disjoint2_valid(Rects),
    fd_disjoint2_pairs(Rects).

fd_disjoint2_valid([]).
fd_disjoint2_valid([R|Rs]) :-
    fd_rect_parts(R, _, W, _, H),
    W #>= 0,
    H #>= 0,
    fd_disjoint2_valid(Rs).

fd_disjoint2_pairs([]).
fd_disjoint2_pairs([R|Rs]) :-
    fd_disjoint2_one(R, Rs),
    fd_disjoint2_pairs(Rs).

fd_disjoint2_one(_, []).
fd_disjoint2_one(R1, [R2|Rs]) :-
    fd_rect_parts(R1, X1, W1, Y1, H1),
    fd_rect_parts(R2, X2, W2, Y2, H2),
    (X1 + W1 #=< X2) #\/ (X2 + W2 #=< X1) #\/ (Y1 + H1 #=< Y2) #\/ (Y2 + H2 #=< Y1),
    fd_disjoint2_one(R1, Rs).

fd_rect_parts(R, X, W, Y, H) :-
    (   compound(R),
        functor(R, _, 4) ->
        arg(1, R, X),
        arg(2, R, W),
        arg(3, R, Y),
        arg(4, R, H)
    ;   throw(error(domain_error(rectangle, R), disjoint2/1))
    ).

circuit(Succs) :-
    fd_check_list(Succs, circuit/1),
    fd_vars_to_vids(Succs, Vids, [], UVs),
    '$clpfd_circuit'(Vids),
    fd_link_peers(UVs),
    fd_record_goal(UVs, circuit(Succs)),
    fd_sync_vars(UVs).

automaton(Vars, Nodes, Arcs) :-
    fd_check_list(Vars, automaton/3),
    fd_check_list(Nodes, automaton/3),
    fd_check_list(Arcs, automaton/3),
    fd_auto_extract_nodes(Nodes, none, StartState, [], AcceptStates),
    (   StartState == none ->
        throw(error(domain_error(automaton_nodes, Nodes), automaton/3))
    ;   true
    ),
    fd_auto_map_state(StartState, [], 0, Map1, Next1, StartId),
    fd_auto_map_states(AcceptStates, Map1, Next1, Map2, Next2, AcceptIds),
    fd_auto_map_arcs(Arcs, Map2, Next2, _, _, IntArcs),
    fd_vars_to_vids(Vars, Vids, [], UVs),
    '$clpfd_automaton'(Vids, StartId, AcceptIds, IntArcs),
    fd_link_peers(UVs),
    fd_record_goal(UVs, automaton(Vars, Nodes, Arcs)),
    fd_sync_vars(UVs).

automaton(Sequence, Template, Signature, Nodes, Arcs, Counters, Initials, Finals) :-
    fd_check_list(Signature, automaton/8),
    fd_check_list(Nodes, automaton/8),
    fd_check_list(Arcs, automaton/8),
    fd_check_list(Counters, automaton/8),
    fd_check_list(Initials, automaton/8),
    (   var(Sequence) ->
        Sequence = Signature
    ;   fd_check_list(Sequence, automaton/8)
    ),
    (   Counters == [] ->
        (   var(Finals) -> Finals = [] ; Finals == [] ),
        fd_auto_strip_arcs(Arcs, Arcs3),
        automaton(Signature, Nodes, Arcs3)
    ;   fd_auto_extract_nodes(Nodes, none, StartState, [], AcceptStates),
        (   StartState == none ->
            throw(error(domain_error(automaton_nodes, Nodes), automaton/8))
        ;   true
        ),
        fd_auto_map_state(StartState, [], 0, Map1, Next1, StartId),
        fd_auto_map_states(AcceptStates, Map1, Next1, Map2, Next2, AcceptIds),
        fd_auto_collect_arc_states(Arcs, Map2, Next2, StateMap, NumStates),
        fd_auto_strip_arcs(Arcs, Arcs3),
        automaton(Signature, Nodes, Arcs3),
        MaxState is NumStates - 1,
        Q0 #= StartId,
        fd_auto_step_counters(Sequence, Signature, Template, Counters, Arcs,
                              StateMap, MaxState, Q0, Initials, QEnd, Finals),
        list_to_fdset(AcceptIds, AcceptSet),
        QEnd in_set AcceptSet
    ).

fd_auto_extract_nodes([], Start, Start, Acc, Acc).
fd_auto_extract_nodes([N|Ns], S0, SOut, A0, AOut) :-
    (   nonvar(N), N = source(St) ->
        fd_auto_extract_nodes(Ns, some(St), SOut, A0, AOut)
    ;   nonvar(N), N = sink(St) ->
        fd_auto_extract_nodes(Ns, S0, SOut, [St|A0], AOut)
    ;   throw(error(domain_error(automaton_node, N), automaton/3))
    ).

fd_auto_map_state(some(St), Map0, N0, Map1, N1, Id) :- !,
    fd_auto_map_state(St, Map0, N0, Map1, N1, Id).
fd_auto_map_state(St, Map, N, Map, N, Id) :-
    fd_auto_lookup_state(Map, St, Id), !.
fd_auto_map_state(St, Map, N, [St-N|Map], N1, N) :-
    N1 is N + 1.

fd_auto_lookup_state([K-Id|_], St, Id) :-
    K == St, !.
fd_auto_lookup_state([_|Rest], St, Id) :-
    fd_auto_lookup_state(Rest, St, Id).

fd_auto_map_states([], Map, N, Map, N, []).
fd_auto_map_states([S|Ss], Map0, N0, Map2, N2, [Id|Ids]) :-
    fd_auto_map_state(S, Map0, N0, Map1, N1, Id),
    fd_auto_map_states(Ss, Map1, N1, Map2, N2, Ids).

fd_auto_map_arcs([], Map, N, Map, N, []).
fd_auto_map_arcs([Arc|Arcs], Map0, N0, MapOut, NOut, [arc(FId, Sym, TId)|Out]) :-
    (   nonvar(Arc), Arc = arc(From, Sym, To), integer(Sym) ->
        true
    ;   throw(error(domain_error(automaton_arc, Arc), automaton/3))
    ),
    fd_auto_map_state(From, Map0, N0, Map1, N1, FId),
    fd_auto_map_state(To, Map1, N1, Map2, N2, TId),
    fd_auto_map_arcs(Arcs, Map2, N2, MapOut, NOut, Out).

fd_auto_strip_arcs([], []).
fd_auto_strip_arcs([Arc|Arcs], [arc(From, Sym, To)|Out]) :-
    (   nonvar(Arc), Arc = arc(From, Sym, To) ->
        true
    ;   nonvar(Arc), Arc = arc(From, Sym, To, _) ->
        true
    ;   throw(error(domain_error(automaton_arc, Arc), automaton/8))
    ),
    fd_auto_strip_arcs(Arcs, Out).

fd_auto_collect_arc_states([], Map, N, Map, N).
fd_auto_collect_arc_states([Arc|Arcs], Map0, N0, MapOut, NOut) :-
    (   nonvar(Arc), Arc = arc(From, _, To) ->
        true
    ;   nonvar(Arc), Arc = arc(From, _, To, _) ->
        true
    ;   throw(error(domain_error(automaton_arc, Arc), automaton/8))
    ),
    fd_auto_map_state(From, Map0, N0, Map1, N1, _),
    fd_auto_map_state(To, Map1, N1, Map2, N2, _),
    fd_auto_collect_arc_states(Arcs, Map2, N2, MapOut, NOut).

fd_auto_step_counters([], [], _, _, _, _, _, QEnd, Finals, QEnd, Finals) :- !.
fd_auto_step_counters([Seq|Seqs], [Sig|Sigs], Template, Counters, Arcs,
                      StateMap, MaxState, QPrev, CPrev, QEnd, CFinal) :- !,
    QNext in 0..MaxState,
    fd_fresh_like(CPrev, CNext),
    copy_term(t(Template, Counters, Arcs), t(Seq, CPrev, StepArcs)),
    fd_auto_post_step_arcs(StepArcs, StateMap, QPrev, Sig, QNext, CPrev, CNext, ArcBools),
    sum(ArcBools, '#=', 1),
    fd_auto_step_counters(Seqs, Sigs, Template, Counters, Arcs,
                          StateMap, MaxState, QNext, CNext, QEnd, CFinal).
fd_auto_step_counters(Seqs, Sigs, _, _, _, _, _, _, _, _, _) :-
    throw(error(domain_error(same_length_lists, Seqs-Sigs), automaton/8)).

fd_fresh_like([], []).
fd_fresh_like([_|Xs], [_|Ys]) :-
    fd_fresh_like(Xs, Ys).

fd_auto_post_step_arcs([], _, _, _, _, _, _, []).
fd_auto_post_step_arcs([Arc|Arcs], StateMap, QPrev, Sig, QNext, CPrev, CNext, [B|Bs]) :-
    (   Arc = arc(From, Sym, To, Updates) ->
        true
    ;   Arc = arc(From, Sym, To) ->
        Updates = CPrev
    ),
    fd_auto_lookup_state(StateMap, From, FId),
    fd_auto_lookup_state(StateMap, To, TId),
    B in 0..1,
    B #<==> ((QPrev #= FId) #/\ (Sig #= Sym) #/\ (QNext #= TId)),
    fd_auto_imply_updates(B, CNext, Updates),
    fd_auto_post_step_arcs(Arcs, StateMap, QPrev, Sig, QNext, CPrev, CNext, Bs).

fd_auto_imply_updates(_, [], []) :- !.
fd_auto_imply_updates(B, [CN|CNs], [Upd|Upds]) :- !,
    B #==> (CN #= Upd),
    fd_auto_imply_updates(B, CNs, Upds).
fd_auto_imply_updates(_, CNs, Upds) :-
    throw(error(domain_error(same_length_lists, CNs-Upds), automaton/8)).

chain(Vars, Rel) :-
    fd_check_list(Vars, chain/2),
    fd_check_rel(Rel, chain/2),
    fd_chain_pairs(Vars, Rel).

fd_chain_pairs([], _).
fd_chain_pairs([_], _).
fd_chain_pairs([A, B|Rest], Rel) :-
    fd_post_rel(A, B, Rel, chain([A, B], Rel)),
    fd_chain_pairs([B|Rest], Rel).

lex_chain(Rows) :-
    fd_check_list(Rows, lex_chain/1),
    fd_rows_to_vids(Rows, RowsVids, [], UVs),
    '$clpfd_lex_chain'(RowsVids),
    fd_link_peers(UVs),
    fd_record_goal(UVs, lex_chain(Rows)),
    fd_sync_vars(UVs).

transpose([], []) :- !.
transpose([[]|_], []) :- !.
transpose(Matrix, [Col|Cols]) :-
    fd_first_col(Matrix, Col, RestMatrix),
    transpose(RestMatrix, Cols).

fd_first_col([], [], []).
fd_first_col([[H|T]|Rows], [H|Hs], [T|Ts]) :-
    fd_first_col(Rows, Hs, Ts).

%% ---- Labeling and branch-and-bound optimization ----

indomain(Var) :-
    (   integer(Var) ->
        true
    ;   var(Var) ->
        (   get_attr(Var, clpfd, fd_var(Vid, _, _)) ->
            '$clpfd_domain'(Vid, Ivs),
            fd_indomain_intervals(Ivs, Var)
        ;   throw(error(instantiation_error, indomain/1))
        )
    ;   throw(error(type_error(integer, Var), indomain/1))
    ).

fd_indomain_intervals([], _) :- !,
    fail.
fd_indomain_intervals([Lo..Hi|Rest], Var) :-
    (   (Lo == inf ; Hi == sup) ->
        throw(error(instantiation_error, indomain/1))
    ;   fd_indomain_range(Lo, Hi, Var)
    ;   fd_indomain_intervals(Rest, Var)
    ).

fd_indomain_range(Cur, Hi, Var) :-
    Cur =< Hi,
    (   Var #= Cur
    ;   Next is Cur + 1,
        fd_indomain_range(Next, Hi, Var)
    ).

label(Vars) :-
    labeling([], Vars).

labeling(Options, Vars) :-
    fd_check_list(Options, labeling/2),
    fd_check_list(Vars, labeling/2),
    fd_parse_label_opts(Options, leftmost, Sel, up, Ord, enum, Branch, [], ObjsRev),
    fd_rev(ObjsRev, [], Objs),
    (   Objs == [] ->
        fd_label_search(Vars, Sel, Ord, Branch)
    ;   Objs = [Obj|RestObjs],
        fd_label_optimize(Obj, RestObjs, Vars, Sel, Ord, Branch)
    ).

fd_parse_label_opts([], Sel, Sel, Ord, Ord, Br, Br, Objs, Objs).
fd_parse_label_opts([Opt|Opts], Sel0, SelOut, Ord0, OrdOut, Br0, BrOut, Objs0, ObjsOut) :-
    (   var(Opt) ->
        throw(error(instantiation_error, labeling/2))
    ;   (Opt == leftmost ; Opt == ff ; Opt == ffc ; Opt == min ; Opt == max) ->
        fd_parse_label_opts(Opts, Opt, SelOut, Ord0, OrdOut, Br0, BrOut, Objs0, ObjsOut)
    ;   (Opt == up ; Opt == down) ->
        fd_parse_label_opts(Opts, Sel0, SelOut, Opt, OrdOut, Br0, BrOut, Objs0, ObjsOut)
    ;   (Opt == enum ; Opt == bisect) ->
        fd_parse_label_opts(Opts, Sel0, SelOut, Ord0, OrdOut, Opt, BrOut, Objs0, ObjsOut)
    ;   Opt = min(Expr) ->
        fd_parse_label_opts(Opts, Sel0, SelOut, Ord0, OrdOut, Br0, BrOut, [min(Expr)|Objs0], ObjsOut)
    ;   Opt = max(Expr) ->
        fd_parse_label_opts(Opts, Sel0, SelOut, Ord0, OrdOut, Br0, BrOut, [max(Expr)|Objs0], ObjsOut)
    ;   throw(error(domain_error(labeling_option, Opt), labeling/2))
    ).

fd_label_optimize(min(Expr), RestObjs, Vars, Sel, Ord, Branch) :-
    Obj #= Expr,
    fd_ensure_var(Obj, ObjVid, [], _),
    fd_vars_to_vids(Vars, VarVids, [], _),
    fd_label_opt_loop(min, Obj, ObjVid, VarVids, RestObjs, Vars, Sel, Ord, Branch).
fd_label_optimize(max(Expr), RestObjs, Vars, Sel, Ord, Branch) :-
    Obj #= Expr,
    fd_ensure_var(Obj, ObjVid, [], _),
    fd_vars_to_vids(Vars, VarVids, [], _),
    fd_label_opt_loop(max, Obj, ObjVid, VarVids, RestObjs, Vars, Sel, Ord, Branch).

fd_label_opt_loop(Dir, Obj, ObjVid, VarVids, RestObjs, Vars, Sel, Ord, Branch) :-
    fd_bb_ord_opt(Ord, Branch, SmlOrd),
    (   Dir == min -> ObjOpt = min(ObjVid) ; ObjOpt = max(ObjVid) ),
    '$clpfd_label'([ObjVid|VarVids], [Sel, SmlOrd, ObjOpt], Incumbents),
    Incumbents = [_|_],
    fd_last_elem(Incumbents, [OptVal|_]),
    (   Obj #= OptVal,
        (   RestObjs == [] ->
            fd_label_search(Vars, Sel, Ord, Branch)
        ;   RestObjs = [NextObj|MoreObjs],
            fd_label_optimize(NextObj, MoreObjs, Vars, Sel, Ord, Branch)
        )
    ;   (   Dir == min ->
            Obj #> OptVal
        ;   Obj #< OptVal
        ),
        fd_label_opt_loop(Dir, Obj, ObjVid, VarVids, RestObjs, Vars, Sel, Ord, Branch)
    ).

fd_bb_ord_opt(_, bisect, bisect) :- !.
fd_bb_ord_opt(down, _, down) :- !.
fd_bb_ord_opt(_, _, up).

fd_label_search(Vars, Sel, Ord, Branch) :-
    fd_filter_unbound_vars(Vars, Unbound),
    (   Unbound == [] ->
        true
    ;   fd_select_var(Sel, Unbound, Chosen, Min, Max),
        fd_branch_var(Ord, Branch, Chosen, Min, Max),
        fd_label_search(Unbound, Sel, Ord, Branch)
    ).

fd_filter_unbound_vars([], []).
fd_filter_unbound_vars([V|Vs], Out) :-
    (   integer(V) ->
        fd_filter_unbound_vars(Vs, Out)
    ;   var(V) ->
        Out = [V|Out1],
        fd_filter_unbound_vars(Vs, Out1)
    ;   throw(error(type_error(integer, V), labeling/2))
    ).

fd_select_var(leftmost, [V|_], V, Min, Max) :- !,
    fd_var_bounds_finite(V, Min, Max, _, _).
fd_select_var(Sel, [V|Vs], Chosen, Min, Max) :-
    fd_var_bounds_finite(V, Min0, Max0, Size0, Deg0),
    fd_select_best(Vs, Sel, V, Min0, Max0, Size0, Deg0, Chosen, Min, Max).

fd_var_bounds_finite(V, Min, Max, Size, Deg) :-
    (   get_attr(V, clpfd, fd_var(Vid, _, _)) ->
        '$clpfd_info'(Vid, fd_info(_, Min, Max, Size, Deg)),
        (   (Size == sup ; Min == inf ; Max == sup) ->
            throw(error(instantiation_error, labeling/2))
        ;   true
        )
    ;   throw(error(instantiation_error, labeling/2))
    ).

fd_select_best([], _, BestV, BestMin, BestMax, _, _, BestV, BestMin, BestMax).
fd_select_best([V|Vs], Sel, BestV, BestMin, BestMax, BestSz, BestDeg, OutV, OutMin, OutMax) :-
    fd_var_bounds_finite(V, Min, Max, Sz, Deg),
    (   fd_var_better(Sel, Min, Max, Sz, Deg, BestMin, BestMax, BestSz, BestDeg) ->
        fd_select_best(Vs, Sel, V, Min, Max, Sz, Deg, OutV, OutMin, OutMax)
    ;   fd_select_best(Vs, Sel, BestV, BestMin, BestMax, BestSz, BestDeg, OutV, OutMin, OutMax)
    ).

fd_var_better(ff, _, _, Sz, _, _, _, BestSz, _) :-
    Sz < BestSz.
fd_var_better(ffc, _, _, Sz, Deg, _, _, BestSz, BestDeg) :-
    (   Sz < BestSz -> true
    ;   Sz =:= BestSz, Deg > BestDeg
    ).
fd_var_better(min, Min, _, _, _, BestMin, _, _, _) :-
    Min < BestMin.
fd_var_better(max, _, Max, _, _, _, BestMax, _, _) :-
    Max > BestMax.

fd_branch_var(up, enum, V, Min, _) :- !,
    (   V #= Min
    ;   V #> Min
    ).
fd_branch_var(down, enum, V, _, Max) :- !,
    (   V #= Max
    ;   V #< Max
    ).
fd_branch_var(up, bisect, V, Min, Max) :- !,
    Mid is (Min + Max) div 2,
    (   V #=< Mid
    ;   V #> Mid
    ).
fd_branch_var(down, bisect, V, Min, Max) :- !,
    Mid is (Min + Max) div 2,
    (   V #> Mid
    ;   V #=< Mid
    ).

%% ---- Attributed variable hooks ----

attr_unify_hook(fd_var(Vid, Peers, Goals), Val) :- !,
    (   integer(Val) ->
        '$clpfd_in'(Vid, Val),
        fd_transfer_goals(Goals),
        fd_sync_vars(Peers)
    ;   var(Val) ->
        (   get_attr(Val, clpfd, fd_var(Vid2, Peers2, Goals2)) ->
            fd_merge_vars(Peers, Peers2, MergedPeers),
            fd_merge_goals(Goals, Goals2, MergedGoals),
            put_attr(Val, clpfd, fd_var(Vid2, MergedPeers, MergedGoals)),
            '$clpfd_linear'([1*Vid, (-1)*Vid2], '#=', 0),
            fd_sync_vars([Val|MergedPeers])
        ;   get_attr(Val, clpfd, fd_zcmp(_, _)) ->
            fail
        ;   put_attr(Val, clpfd, fd_var(Vid, Peers, Goals))
        )
    ;   fail
    ).
attr_unify_hook(fd_zcmp(A, B), Val) :- !,
    (   Val == ('<') ->
        A #< B
    ;   Val == ('=') ->
        A #= B
    ;   Val == ('>') ->
        A #> B
    ;   var(Val) ->
        (   get_attr(Val, clpfd, fd_zcmp(A2, B2)) ->
            A2 #< B2 #<==> A #< B,
            A2 #= B2 #<==> A #= B
        ;   get_attr(Val, clpfd, fd_var(_, _, _)) ->
            fail
        ;   put_attr(Val, clpfd, fd_zcmp(A, B))
        )
    ;   fail
    ).

attribute_goals(V) -->
    { var(V),
      get_attr(V, clpfd, Attr), !,
      del_attr(V, clpfd) },
    fd_emit_attr_goals(Attr, V).
attribute_goals(_) --> [].

fd_emit_attr_goals(fd_var(Vid, _Peers, Goals), V) -->
    { '$clpfd_domain'(Vid, Ivs) },
    fd_emit_dom_goal(Ivs, V),
    fd_emit_recorded_goals(Goals).
fd_emit_attr_goals(fd_zcmp(A, B), V) -->
    [clpfd:zcompare(V, A, B)].

fd_emit_dom_goal([inf..sup], _) --> !.
fd_emit_dom_goal(Ivs, V) -->
    { fd_intervals_to_range(Ivs, Range) },
    [clpfd:(V in Range)].

fd_emit_recorded_goals([]) --> [].
fd_emit_recorded_goals([G|Gs]) -->
    [clpfd:G],
    fd_emit_recorded_goals(Gs).

%% ---- Arithmetic expression flattening ----

fd_flatten_expr(E, lin([1*Vid], 0), Vs0, Vs1) :-
    var(E), !,
    fd_ensure_var(E, Vid, Vs0, Vs1).
fd_flatten_expr(E, lin([], E), Vs, Vs) :-
    integer(E), !.
fd_flatten_expr(+A, Lin, Vs0, Vs1) :- !,
    fd_flatten_expr(A, Lin, Vs0, Vs1).
fd_flatten_expr(-A, LinNeg, Vs0, Vs1) :- !,
    fd_flatten_expr(A, Lin, Vs0, Vs1),
    fd_lin_neg(Lin, LinNeg).
fd_flatten_expr(A + B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    fd_lin_add(LinA, LinB, Lin).
fd_flatten_expr(A - B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    fd_lin_sub(LinA, LinB, Lin).
fd_flatten_expr(A * B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1) ->
        fd_lin_scale(C1, LinB, Lin)
    ;   LinB = lin([], C2) ->
        fd_lin_scale(C2, LinA, Lin)
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vz),
        '$clpfd_mul'(Vx, Vy, Vz),
        Lin = lin([1*Vz], 0)
    ).
fd_flatten_expr(A // B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        (   C2 =:= 0 -> fail ; Q is C1 // C2, Lin = lin([], Q) )
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vq),
        '$clpfd_new_var'(universal, Vr),
        '$clpfd_quot_rem'(Vx, Vy, Vq, Vr),
        Lin = lin([1*Vq], 0)
    ).
fd_flatten_expr(A rem B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        (   C2 =:= 0 -> fail ; R is C1 rem C2, Lin = lin([], R) )
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vq),
        '$clpfd_new_var'(universal, Vr),
        '$clpfd_quot_rem'(Vx, Vy, Vq, Vr),
        Lin = lin([1*Vr], 0)
    ).
fd_flatten_expr(A div B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        (   C2 =:= 0 -> fail ; Q is C1 div C2, Lin = lin([], Q) )
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vq),
        '$clpfd_new_var'(universal, Vr),
        '$clpfd_div_mod'(Vx, Vy, Vq, Vr),
        Lin = lin([1*Vq], 0)
    ).
fd_flatten_expr(A mod B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        (   C2 =:= 0 -> fail ; R is C1 mod C2, Lin = lin([], R) )
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vq),
        '$clpfd_new_var'(universal, Vr),
        '$clpfd_div_mod'(Vx, Vy, Vq, Vr),
        Lin = lin([1*Vr], 0)
    ).
fd_flatten_expr(abs(A), Lin, Vs0, Vs1) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    (   LinA = lin([], C) ->
        AbsC is abs(C),
        Lin = lin([], AbsC)
    ;   fd_materialize_lin(LinA, Vx),
        '$clpfd_new_var'(0..sup, Vy),
        '$clpfd_abs'(Vx, Vy),
        Lin = lin([1*Vy], 0)
    ).
fd_flatten_expr(min(A, B), Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        M is min(C1, C2),
        Lin = lin([], M)
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vm),
        '$clpfd_linear'([1*Vm, (-1)*Vx], '#=<', 0),
        '$clpfd_linear'([1*Vm, (-1)*Vy], '#=<', 0),
        '$clpfd_new_var'(0..1, B1),
        '$clpfd_new_var'(0..1, B2),
        '$clpfd_reify_linear'(B1, [1*Vm, (-1)*Vx], '#=', 0),
        '$clpfd_reify_linear'(B2, [1*Vm, (-1)*Vy], '#=', 0),
        '$clpfd_linear'([1*B1, 1*B2], '#>=', 1),
        Lin = lin([1*Vm], 0)
    ).
fd_flatten_expr(max(A, B), Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        M is max(C1, C2),
        Lin = lin([], M)
    ;   fd_materialize_lin(LinA, Vx),
        fd_materialize_lin(LinB, Vy),
        '$clpfd_new_var'(universal, Vm),
        '$clpfd_linear'([1*Vm, (-1)*Vx], '#>=', 0),
        '$clpfd_linear'([1*Vm, (-1)*Vy], '#>=', 0),
        '$clpfd_new_var'(0..1, B1),
        '$clpfd_new_var'(0..1, B2),
        '$clpfd_reify_linear'(B1, [1*Vm, (-1)*Vx], '#=', 0),
        '$clpfd_reify_linear'(B2, [1*Vm, (-1)*Vy], '#=', 0),
        '$clpfd_linear'([1*B1, 1*B2], '#>=', 1),
        Lin = lin([1*Vm], 0)
    ).
fd_flatten_expr(A ^ B, Lin, Vs0, Vs2) :- !,
    fd_flatten_expr(A, LinA, Vs0, Vs1),
    fd_flatten_expr(B, LinB, Vs1, Vs2),
    fd_flatten_pow(LinA, LinB, Lin).
fd_flatten_expr(Bad, _, _, _) :-
    throw(error(domain_error(clpfd_expression, Bad), clpfd)).

fd_flatten_pow(lin([], C1), lin([], C2), lin([], Res)) :- !,
    (   C2 >= 0 ->
        Res is C1 ^ C2
    ;   C1 =:= 1 ->
        Res = 1
    ;   C1 =:= -1 ->
        (   0 =:= C2 mod 2 -> Res = 1 ; Res = -1 )
    ;   fail
    ).
fd_flatten_pow(_, lin([], 0), lin([], 1)) :- !.
fd_flatten_pow(LinA, lin([], 1), LinA) :- !.
fd_flatten_pow(LinA, lin([], Exp), lin([1*Vz], 0)) :-
    Exp > 1, !,
    fd_materialize_lin(LinA, Vx),
    fd_pow_vid(Vx, Exp, Vz),
    (   0 =:= Exp mod 2 ->
        '$clpfd_in'(Vz, 0..sup)
    ;   true
    ).
fd_flatten_pow(LinA, lin([], Exp), lin([1*Vz], 0)) :-
    Exp < 0, !,
    fd_materialize_lin(LinA, Vx),
    '$clpfd_in'(Vx, [-1..(-1), 1..1]),
    (   0 =:= Exp mod 2 ->
        '$clpfd_new_var'(1, Vz)
    ;   Vz = Vx
    ).
fd_flatten_pow(LinA, LinB, lin([1*Vz], 0)) :-
    fd_materialize_lin(LinA, Vx),
    fd_materialize_lin(LinB, Ve),
    '$clpfd_in'(Ve, 0..sup),
    '$clpfd_info'(Ve, fd_info(ExpIvs, _, _, ExpSz, _)),
    (   integer(ExpSz), ExpSz =< 64 ->
        '$clpfd_new_var'(universal, Vz),
        fd_intervals_to_list(ExpIvs, ExpVals),
        fd_pow_reify_cases(ExpVals, Vx, Ve, Vz)
    ;   throw(error(instantiation_error, (^)/2))
    ).

fd_pow_vid(Vx, 1, Vx) :- !.
fd_pow_vid(Vx, Exp, Vz) :-
    Half is Exp // 2,
    Rem is Exp mod 2,
    fd_pow_vid(Vx, Half, Vh),
    '$clpfd_new_var'(universal, Vsq),
    '$clpfd_mul'(Vh, Vh, Vsq),
    (   Rem =:= 0 ->
        Vz = Vsq
    ;   '$clpfd_new_var'(universal, Vz),
        '$clpfd_mul'(Vsq, Vx, Vz)
    ).

fd_pow_reify_cases([], _, _, _).
fd_pow_reify_cases([E|Es], Vx, Ve, Vz) :-
    (   E =:= 0 ->
        '$clpfd_new_var'(1, VePow)
    ;   fd_pow_vid(Vx, E, VePow)
    ),
    '$clpfd_new_var'(0..1, Beq),
    '$clpfd_new_var'(0..1, Bval),
    '$clpfd_reify_linear'(Beq, [1*Ve], '#=', E),
    '$clpfd_reify_linear'(Bval, [1*Vz, (-1)*VePow], '#=', 0),
    '$clpfd_new_var'(1, One),
    '$clpfd_bool'(imp, [One, Beq, Bval]),
    fd_pow_reify_cases(Es, Vx, Ve, Vz).

fd_materialize_lin(lin([], C), Vid) :- !,
    '$clpfd_new_var'(C, Vid).
fd_materialize_lin(lin([1*Vid], 0), Vid) :- !.
fd_materialize_lin(lin(Terms, Const), Vid) :-
    '$clpfd_new_var'(universal, Vid),
    Rhs is -Const,
    '$clpfd_linear'([(-1)*Vid|Terms], '#=', Rhs).

%% ---- Linear form algebra ----

fd_lin_neg(lin(Terms, C), lin(NTerms, NC)) :-
    fd_terms_neg(Terms, NTerms),
    NC is -C.

fd_terms_neg([], []).
fd_terms_neg([K*V|Rest], [NK*V|NRest]) :-
    NK is -K,
    fd_terms_neg(Rest, NRest).

fd_lin_scale(0, _, lin([], 0)) :- !.
fd_lin_scale(S, lin(Terms, C), lin(STerms, SC)) :-
    fd_terms_scale(Terms, S, STerms),
    SC is S * C.

fd_terms_scale([], _, []).
fd_terms_scale([K*V|Rest], S, Out) :-
    SK is S * K,
    (   SK =:= 0 ->
        fd_terms_scale(Rest, S, Out)
    ;   Out = [SK*V|Out1],
        fd_terms_scale(Rest, S, Out1)
    ).

fd_lin_add(lin(T1, C1), lin(T2, C2), lin(T, C)) :-
    fd_terms_add(T1, T2, T),
    C is C1 + C2.

fd_lin_sub(Lin1, Lin2, Out) :-
    fd_lin_neg(Lin2, NegLin2),
    fd_lin_add(Lin1, NegLin2, Out).

fd_terms_add([], T2, T2) :- !.
fd_terms_add(T1, [], T1) :- !.
fd_terms_add([K1*V1|T1], [K2*V2|T2], Out) :-
    (   V1 =:= V2 ->
        K is K1 + K2,
        (   K =:= 0 ->
            fd_terms_add(T1, T2, Out)
        ;   Out = [K*V1|Out1],
            fd_terms_add(T1, T2, Out1)
        )
    ;   V1 < V2 ->
        Out = [K1*V1|Out1],
        fd_terms_add(T1, [K2*V2|T2], Out1)
    ;   Out = [K2*V2|Out1],
        fd_terms_add([K1*V1|T1], T2, Out1)
    ).

fd_lin_norm([], []).
fd_lin_norm([K*V|Rest], Norm) :-
    fd_lin_norm(Rest, NormRest),
    fd_terms_add([K*V], NormRest, Norm).

%% ---- Variable registry, peer graph & singleton synchronization ----

fd_ensure_var(X, Vid, Vs, Vs) :-
    integer(X), !,
    '$clpfd_new_var'(X, Vid).
fd_ensure_var(X, Vid, Vs0, Vs1) :-
    var(X), !,
    (   get_attr(X, clpfd, fd_var(Vid0, _, _)) ->
        Vid = Vid0
    ;   '$clpfd_new_var'(universal, Vid),
        put_attr(X, clpfd, fd_var(Vid, [], []))
    ),
    fd_add_var_unique(X, Vs0, Vs1).
fd_ensure_var(X, _, _, _) :-
    throw(error(type_error(integer, X), clpfd)).

fd_vars_to_vids([], [], UVs, UVs).
fd_vars_to_vids([X|Xs], [Vid|Vids], UVs0, UVs2) :-
    fd_ensure_var(X, Vid, UVs0, UVs1),
    fd_vars_to_vids(Xs, Vids, UVs1, UVs2).

fd_link_peers(Vars) :-
    fd_filter_attvars(Vars, AttVars),
    fd_link_peers_each(AttVars, AttVars).

fd_filter_attvars([], []).
fd_filter_attvars([V|Vs], Out) :-
    (   var(V), get_attr(V, clpfd, fd_var(_, _, _)) ->
        Out = [V|Out1]
    ;   Out = Out1
    ),
    fd_filter_attvars(Vs, Out1).

fd_link_peers_each([], _).
fd_link_peers_each([V|Vs], All) :-
    (   var(V), get_attr(V, clpfd, fd_var(Vid, Peers, Goals)) ->
        fd_add_peers_except(All, V, Peers, Peers1),
        put_attr(V, clpfd, fd_var(Vid, Peers1, Goals))
    ;   true
    ),
    fd_link_peers_each(Vs, All).

fd_add_peers_except([], _, Ps, Ps).
fd_add_peers_except([U|Us], Self, Ps0, Ps2) :-
    (   U == Self ->
        Ps1 = Ps0
    ;   fd_member_eq(U, Ps0) ->
        Ps1 = Ps0
    ;   Ps1 = [U|Ps0]
    ),
    fd_add_peers_except(Us, Self, Ps1, Ps2).

fd_record_goal(Vars, Goal) :-
    fd_rev(Vars, [], Ordered),
    fd_record_goal_first(Ordered, Goal).

fd_record_goal_first([], _).
fd_record_goal_first([V|Vs], Goal) :-
    (   var(V), get_attr(V, clpfd, fd_var(Vid, Peers, Goals)) ->
        (   fd_member_eq(Goal, Goals) ->
            true
        ;   put_attr(V, clpfd, fd_var(Vid, Peers, [Goal|Goals]))
        )
    ;   fd_record_goal_first(Vs, Goal)
    ).

fd_transfer_goals([]).
fd_transfer_goals([G|Gs]) :-
    term_variables(G, Vs),
    fd_record_goal(Vs, G),
    fd_transfer_goals(Gs).

fd_sync_vars(Seeds) :-
    fd_sync_bfs(Seeds, [], 0).

fd_sync_bfs([], _, _).
fd_sync_bfs([V|Queue], Visited, Count) :-
    (   var(V),
        get_attr(V, clpfd, fd_var(Vid, Peers, Goals)),
        \+ fd_member_eq(V, Visited) ->
        '$clpfd_domain'(Vid, Ivs),
        (   Ivs == [] ->
            fail
        ;   Ivs = [N..N], integer(N) ->
            del_attr(V, clpfd),
            V = N,
            fd_transfer_goals(Goals),
            fd_append(Peers, Queue, Queue1),
            Count1 is Count + 1,
            fd_sync_bfs(Queue1, [V|Visited], Count1)
        ;   Count < 256 ->
            fd_append(Peers, Queue, Queue1),
            Count1 is Count + 1,
            fd_sync_bfs(Queue1, [V|Visited], Count1)
        ;   fd_sync_bfs(Queue, [V|Visited], Count)
        )
    ;   fd_sync_bfs(Queue, Visited, Count)
    ).

%% ---- Domain & interval helpers ----

fd_parse_range(Dom, Ivs) :-
    fd_parse_range_raw(Dom, RawExpr),
    '$clpfd_fdset_op'(union, [], RawExpr, Ivs).

fd_parse_range_raw(Dom, _) :-
    var(Dom), !,
    throw(error(instantiation_error, (in)/2)).
fd_parse_range_raw([], []) :- !.
fd_parse_range_raw(A \/ B, (RA \/ RB)) :- !,
    fd_parse_range_raw(A, RA),
    fd_parse_range_raw(B, RB).
fd_parse_range_raw(Lo..Hi, Res) :- !,
    fd_eval_bound(Lo, BLo),
    fd_eval_bound(Hi, BHi),
    (   empty_interval(BLo, BHi) ->
        Res = []
    ;   Res = (BLo..BHi)
    ).
fd_parse_range_raw(Expr, N) :-
    fd_eval_int_expr(Expr, N), !.
fd_parse_range_raw(Bad, _) :-
    throw(error(domain_error(clpfd_domain, Bad), (in)/2)).

fd_eval_bound(B, _) :-
    var(B), !,
    throw(error(instantiation_error, (in)/2)).
fd_eval_bound(inf, inf) :- !.
fd_eval_bound(sup, sup) :- !.
fd_eval_bound(Expr, N) :-
    fd_eval_int_expr(Expr, N), !.
fd_eval_bound(Bad, _) :-
    throw(error(domain_error(clpfd_bound, Bad), (in)/2)).

fd_eval_int_expr(N, N) :-
    integer(N), !.
fd_eval_int_expr(+A, N) :- !,
    fd_eval_int_expr(A, N).
fd_eval_int_expr(-A, N) :- !,
    fd_eval_int_expr(A, N0),
    N is -N0.
fd_eval_int_expr(A + B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    N is NA + NB.
fd_eval_int_expr(A - B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    N is NA - NB.
fd_eval_int_expr(A * B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    N is NA * NB.
fd_eval_int_expr(A ^ B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    NB >= 0,
    N is NA ^ NB.
fd_eval_int_expr(A // B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    NB =\= 0,
    N is NA // NB.
fd_eval_int_expr(A div B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    NB =\= 0,
    N is NA div NB.
fd_eval_int_expr(A mod B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    NB =\= 0,
    N is NA mod NB.
fd_eval_int_expr(A rem B, N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    NB =\= 0,
    N is NA rem NB.
fd_eval_int_expr(abs(A), N) :- !,
    fd_eval_int_expr(A, NA),
    N is abs(NA).
fd_eval_int_expr(min(A, B), N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    N is min(NA, NB).
fd_eval_int_expr(max(A, B), N) :- !,
    fd_eval_int_expr(A, NA),
    fd_eval_int_expr(B, NB),
    N is max(NA, NB).

fd_intervals_to_range([], []).
fd_intervals_to_range([Iv], Range) :- !,
    fd_iv_to_range(Iv, Range).
fd_intervals_to_range([Iv|Ivs], (R1 \/ Rest)) :-
    fd_iv_to_range(Iv, R1),
    fd_intervals_to_range(Ivs, Rest).

fd_iv_to_range(N..N, N) :-
    integer(N), !.
fd_iv_to_range(Lo..Hi, (Lo..Hi)).

fd_intervals_member(X, [Lo..Hi|Rest]) :-
    (   fd_bound_le(Lo, X),
        fd_bound_le(X, Hi) ->
        true
    ;   fd_intervals_member(X, Rest)
    ).

fd_intervals_enum([Lo..Hi|Rest], X) :-
    (   (Lo == inf ; Hi == sup) ->
        throw(error(representation_error(infinite_domain), fdset_member/2))
    ;   fd_indomain_range(Lo, Hi, X)
    ;   fd_intervals_enum(Rest, X)
    ).

fd_is_bound(B) :-
    (   integer(B) -> true
    ;   B == inf -> true
    ;   B == sup
    ).

fd_check_bound(B, Ctx) :-
    (   var(B) ->
        throw(error(instantiation_error, Ctx))
    ;   fd_is_bound(B) ->
        true
    ;   throw(error(domain_error(clpfd_bound, B), Ctx))
    ).

fd_bound_lt(inf, B) :- !, B \== inf.
fd_bound_lt(_, sup) :- !, true.
fd_bound_lt(sup, _) :- !, fail.
fd_bound_lt(_, inf) :- !, fail.
fd_bound_lt(A, B) :- A < B.

fd_bound_le(A, B) :-
    (   A == B -> true
    ;   fd_bound_lt(A, B)
    ).

fd_bound_gt(A, B) :-
    fd_bound_lt(B, A).

fd_bound_eq_int(A, B, A) :-
    integer(A),
    integer(B),
    A =:= B.

fd_expect_fdset(Set, Ivs, Ctx) :-
    (   var(Set) ->
        throw(error(instantiation_error, Ctx))
    ;   is_fdset(Set) ->
        Set = '$fdset'(Ivs)
    ;   throw(error(domain_error(fdset, Set), Ctx))
    ).

fd_check_rel(Rel, Ctx) :-
    (   var(Rel) ->
        throw(error(instantiation_error, Ctx))
    ;   (Rel == ('#=') ; Rel == ('#\\=') ; Rel == ('#<') ; Rel == ('#=<') ; Rel == ('#>') ; Rel == ('#>=')) ->
        true
    ;   throw(error(domain_error(clpfd_relation, Rel), Ctx))
    ).

%% ---- Private list/set utilities ----

fd_check_int(X, Ctx) :-
    (   var(X) ->
        throw(error(instantiation_error, Ctx))
    ;   integer(X) ->
        true
    ;   throw(error(type_error(integer, X), Ctx))
    ).

fd_check_list(L, Ctx) :-
    (   var(L) ->
        throw(error(instantiation_error, Ctx))
    ;   L == [] ->
        true
    ;   L = [_|T] ->
        fd_check_list(T, Ctx)
    ;   throw(error(type_error(list, L), Ctx))
    ).

fd_check_int_list(L, Ctx) :-
    (   var(L) ->
        throw(error(instantiation_error, Ctx))
    ;   L == [] ->
        true
    ;   L = [H|T] ->
        fd_check_int(H, Ctx),
        fd_check_int_list(T, Ctx)
    ;   throw(error(type_error(list, L), Ctx))
    ).

fd_add_var_unique(V, Vs, Vs) :-
    fd_member_eq(V, Vs), !.
fd_add_var_unique(V, Vs, [V|Vs]).

fd_member_eq(X, [H|_]) :-
    X == H, !.
fd_member_eq(X, [_|T]) :-
    fd_member_eq(X, T).

fd_merge_vars([], Bs, Bs).
fd_merge_vars([A|As], Bs, Out) :-
    (   fd_member_eq(A, Bs) ->
        fd_merge_vars(As, Bs, Out)
    ;   Out = [A|Out1],
        fd_merge_vars(As, Bs, Out1)
    ).

fd_merge_goals([], Bs, Bs).
fd_merge_goals([A|As], Bs, Out) :-
    (   fd_member_eq(A, Bs) ->
        fd_merge_goals(As, Bs, Out)
    ;   Out = [A|Out1],
        fd_merge_goals(As, Bs, Out1)
    ).

fd_append([], Ys, Ys).
fd_append([X|Xs], Ys, [X|Zs]) :-
    fd_append(Xs, Ys, Zs).

fd_rev([], Acc, Acc).
fd_rev([H|T], Acc, Res) :-
    fd_rev(T, [H|Acc], Res).

fd_last_elem([X], X) :- !.
fd_last_elem([_|Xs], Last) :-
    fd_last_elem(Xs, Last).
