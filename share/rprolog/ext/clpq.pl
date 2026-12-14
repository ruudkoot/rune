%% CLP(Q): Constraint Logic Programming over Rationals
%% Backed by Rune's exact rational Simplex solver (`lib/simplex` RationalSimplex
%% via `$clpq_*` primitives).
%% SWI-Prolog 9.0.4 export parity.

:- module(clpq, [
    {}/1,
    entailed/1,
    inf/2,
    inf/4,
    sup/2,
    sup/4,
    minimize/1,
    maximize/1,
    bb_inf/3,
    bb_inf/4,
    dump/3,
    ordering/1,
    clp_type/2
]).

:- dynamic '$clpq_vtx_box'/1.

%% ---- Public CLP(Q) interface ----

{Cs} :-
    clpq_post(Cs).

entailed(C) :-
    clpq_entailed_conj(C).

inf(Expr, Inf) :-
    clpq_eval_readonly(Expr, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_inf'(Args, CArg, Res),
    Res = optimal(Val, _),
    Inf = Val.

inf(Expr, Inf, Vector, Vertex) :-
    clpq_check_list(Vector, inf/4),
    clpq_eval_readonly(Expr, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_inf'(Args, CArg, Res),
    Res = optimal(Val, Strict),
    Inf = Val,
    clpq_probe_vertex(Args, Const, Val, Strict, Vector, Vertex).

sup(Expr, Sup) :-
    clpq_eval_readonly(Expr, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_sup'(Args, CArg, Res),
    Res = optimal(Val, _),
    Sup = Val.

sup(Expr, Sup, Vector, Vertex) :-
    clpq_check_list(Vector, sup/4),
    clpq_eval_readonly(Expr, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_sup'(Args, CArg, Res),
    Res = optimal(Val, Strict),
    Sup = Val,
    clpq_probe_vertex(Args, Const, Val, Strict, Vector, Vertex).

clpq_probe_vertex(Args, Const, Val, Strict, Vector, Vertex) :-
    (   clpq_extract_vertex(Args, Const, Val, Strict, Vector, VVals),
        asserta('$clpq_vtx_box'(VVals)),
        fail
    ;   retract('$clpq_vtx_box'(Vertex)), !
    ).

minimize(Expr) :-
    clpq_eval_expr(Expr, lin(Terms, Const), [], Vars),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_minimize'(Args, CArg),
    clpq_sync_component(Vars).

maximize(Expr) :-
    clpq_eval_expr(Expr, lin(Terms, Const), [], Vars),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_maximize'(Args, CArg),
    clpq_sync_component(Vars).

bb_inf(Ints, Expr, Inf) :-
    bb_inf(Ints, Expr, Inf, _).

bb_inf(Ints, Expr, Inf, Vertex) :-
    clpq_check_list(Ints, bb_inf/4),
    clpq_eval_ro(Expr, [], Env1, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    clpq_prepare_bb_ints(Ints, Env1, IntSpecs, IntVids),
    '$clpq_bb_inf'(IntVids, Args, CArg, 0, BestVal, Assign),
    Inf = BestVal,
    clpq_assemble_bb_vertex(IntSpecs, Assign, Vertex).

dump(Target, NewVars, Constraints) :-
    clpq_check_list(Target, dump/3),
    clpq_check_list(NewVars, dump/3),
    clpq_build_dump_map(Target, NewVars, [], VidMap, [], VarMap, [], DupEqs),
    clpq_collect_keep_vids(VidMap, KeepVids),
    (   KeepVids == [] ->
        ProjCs = []
    ;   '$clpq_project'(KeepVids, ProjLins),
        clpq_format_projected_list(ProjLins, VidMap, ProjCs)
    ),
    clpq_collect_dump_nonlins(Target, VarMap, NonLinCs),
    clpq_append(DupEqs, ProjCs, Cs1),
    clpq_append(Cs1, NonLinCs, Constraints).

ordering(Spec) :-
    var(Spec), !,
    fail.
ordering(A > B) :- !,
    ordering(B < A).
ordering(A < B) :- !,
    (   var(A) -> clpq_ensure_var(A, _) ; true ),
    (   var(B) -> clpq_ensure_var(B, _) ; true ).
ordering(List) :-
    clpq_is_list(List), !,
    clpq_ordering_list(List).
ordering(_).

clpq_ordering_list([]).
clpq_ordering_list([V|Vs]) :-
    (   var(V) -> clpq_ensure_var(V, _) ; true ),
    clpq_ordering_list(Vs).

clp_type(Var, clpq) :-
    var(Var),
    get_attr(Var, clpq, _).

%% ---- Constraint posting ----

clpq_post(C) :-
    var(C), !,
    throw(error(instantiation_error, {}/1)).
clpq_post((A, B)) :- !,
    clpq_post(A),
    clpq_post(B).
clpq_post((A ; B)) :- !,
    (   clpq_post(A)
    ;   clpq_post(B)
    ).
clpq_post(A = B) :- !,
    clpq_post_rel(A, B, '=').
clpq_post(A =:= B) :- !,
    clpq_post_rel(A, B, '=').
clpq_post(A =< B) :- !,
    clpq_post_rel(A, B, '=<').
clpq_post(A < B) :- !,
    clpq_post_rel(A, B, '<').
clpq_post(A >= B) :- !,
    clpq_post_rel(A, B, '>=').
clpq_post(A > B) :- !,
    clpq_post_rel(A, B, '>').
clpq_post(A =\= B) :- !,
    clpq_post_neq(A, B).
clpq_post(Bad) :-
    throw(error(domain_error(clpq_constraint, Bad), {}/1)).

clpq_post_rel(A, B, Rel) :-
    clpq_eval_expr(A, LinA, [], Vars1),
    clpq_eval_expr(B, LinB, Vars1, Vars2),
    clpq_lin_sub(LinA, LinB, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_add'(Args, CArg, Rel),
    clpq_link_peers(Vars2),
    clpq_sync_component(Vars2).

clpq_post_neq(A, B) :-
    clpq_eval_expr(A, LinA, [], Vars1),
    clpq_eval_expr(B, LinB, Vars1, Vars2),
    clpq_lin_sub(LinA, LinB, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    (   '$clpq_entailed'(Args, CArg, '=') ->
        fail
    ;   (   '$clpq_entailed'(Args, CArg, '<')
        ;   '$clpq_entailed'(Args, CArg, '>')
        ) ->
        clpq_unsuspend_on_vars(Vars2, nl_neq(A, B))
    ;   '$clpq_entailed'(Args, CArg, '>=') ->
        clpq_unsuspend_on_vars(Vars2, nl_neq(A, B)),
        '$clpq_add'(Args, CArg, '>'),
        clpq_link_peers(Vars2),
        clpq_sync_component(Vars2)
    ;   '$clpq_entailed'(Args, CArg, '=<') ->
        clpq_unsuspend_on_vars(Vars2, nl_neq(A, B)),
        '$clpq_add'(Args, CArg, '<'),
        clpq_link_peers(Vars2),
        clpq_sync_component(Vars2)
    ;   clpq_link_peers(Vars2),
        clpq_suspend_on_vars(Vars2, nl_neq(A, B))
    ).

%% ---- Entailment checking (read-only) ----

clpq_entailed_conj(C) :-
    var(C), !,
    throw(error(instantiation_error, entailed/1)).
clpq_entailed_conj((A, B)) :- !,
    clpq_entailed_conj(A),
    clpq_entailed_conj(B).
clpq_entailed_conj((A ; B)) :- !,
    (   clpq_entailed_conj(A) ->
        true
    ;   clpq_entailed_conj(B)
    ).
clpq_entailed_conj(A = B) :- !,
    clpq_entailed_rel(A, B, '=').
clpq_entailed_conj(A =:= B) :- !,
    clpq_entailed_rel(A, B, '=').
clpq_entailed_conj(A =< B) :- !,
    clpq_entailed_rel(A, B, '=<').
clpq_entailed_conj(A < B) :- !,
    clpq_entailed_rel(A, B, '<').
clpq_entailed_conj(A >= B) :- !,
    clpq_entailed_rel(A, B, '>=').
clpq_entailed_conj(A > B) :- !,
    clpq_entailed_rel(A, B, '>').
clpq_entailed_conj(A =\= B) :- !,
    clpq_eval_readonly(A, LinA),
    clpq_eval_readonly(B, LinB),
    clpq_lin_sub(LinA, LinB, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    (   '$clpq_entailed'(Args, CArg, '<') ->
        true
    ;   '$clpq_entailed'(Args, CArg, '>')
    ).
clpq_entailed_conj(Bad) :-
    throw(error(domain_error(clpq_constraint, Bad), entailed/1)).

clpq_entailed_rel(A, B, Rel) :-
    clpq_eval_readonly(A, LinA),
    clpq_eval_readonly(B, LinB),
    clpq_lin_sub(LinA, LinB, lin(Terms, Const)),
    clpq_lin_to_args(Terms, Const, Args, CArg),
    '$clpq_entailed'(Args, CArg, Rel).

%% ---- Linear & non-linear expression evaluator ----

clpq_eval_expr(E, lin([Vid-r(1, 1)], r(0, 1)), Vs0, Vs1) :-
    var(E), !,
    clpq_ensure_var(E, Vid),
    clpq_add_var_unique(E, Vs0, Vs1).
clpq_eval_expr(E, lin([], R), Vs, Vs) :-
    clpq_is_num_term(E), !,
    clpq_term_to_rat(E, R).
clpq_eval_expr(+A, Lin, Vs0, Vs1) :- !,
    clpq_eval_expr(A, Lin, Vs0, Vs1).
clpq_eval_expr(-A, LinNeg, Vs0, Vs1) :- !,
    clpq_eval_expr(A, Lin, Vs0, Vs1),
    clpq_lin_neg(Lin, LinNeg).
clpq_eval_expr(A + B, Lin, Vs0, Vs2) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    clpq_lin_add(LinA, LinB, Lin).
clpq_eval_expr(A - B, Lin, Vs0, Vs2) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    clpq_lin_sub(LinA, LinB, Lin).
clpq_eval_expr(A * B, Lin, Vs0, Vs3) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1) ->
        clpq_lin_scale(C1, LinB, Lin),
        Vs3 = Vs2
    ;   LinB = lin([], C2) ->
        clpq_lin_scale(C2, LinA, Lin),
        Vs3 = Vs2
    ;   clpq_reify_lin(LinA, V1, Vs2, Vs2a),
        clpq_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs2b, Vs3),
        clpq_post_nl_mul(V1, V2, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).
clpq_eval_expr(A / B, Lin, Vs0, Vs3) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    (   LinB = lin([], C2) ->
        clpq_rat_inv(C2, InvC2),
        clpq_lin_scale(InvC2, LinA, Lin),
        Vs3 = Vs2
    ;   clpq_reify_lin(LinA, V1, Vs2, Vs2a),
        clpq_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs2b, Vs3),
        clpq_post_nl_div(V1, V2, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).
clpq_eval_expr(A ^ B, Lin, Vs0, Vs3) :- !,
    clpq_eval_pow(A, B, Lin, Vs0, Vs3).
clpq_eval_expr(pow(A, B), Lin, Vs0, Vs3) :- !,
    clpq_eval_pow(A, B, Lin, Vs0, Vs3).
clpq_eval_expr(abs(A), Lin, Vs0, Vs2) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    (   LinA = lin([], C) ->
        clpq_rat_abs(C, AbsC),
        Lin = lin([], AbsC),
        Vs2 = Vs1
    ;   clpq_reify_lin(LinA, V1, Vs1, Vs1a),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs1a, Vs2),
        clpq_post_nl_abs(V1, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).
clpq_eval_expr(min(A, B), Lin, Vs0, Vs3) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        clpq_rat_min(C1, C2, M),
        Lin = lin([], M),
        Vs3 = Vs2
    ;   clpq_reify_lin(LinA, V1, Vs2, Vs2a),
        clpq_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs2b, Vs3),
        clpq_post_nl_min(V1, V2, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).
clpq_eval_expr(max(A, B), Lin, Vs0, Vs3) :- !,
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        clpq_rat_max(C1, C2, M),
        Lin = lin([], M),
        Vs3 = Vs2
    ;   clpq_reify_lin(LinA, V1, Vs2, Vs2a),
        clpq_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs2b, Vs3),
        clpq_post_nl_max(V1, V2, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).
clpq_eval_expr(Bad, _, _, _) :-
    throw(error(type_error(clpq_expression, Bad), clpq)).

clpq_eval_pow(A, B, Lin, Vs0, Vs3) :-
    clpq_eval_expr(A, LinA, Vs0, Vs1),
    clpq_eval_expr(B, LinB, Vs1, Vs2),
    (   LinB = lin([], r(0, 1)) ->
        Lin = lin([], r(1, 1)),
        Vs3 = Vs2
    ;   LinB = lin([], r(1, 1)) ->
        Lin = LinA,
        Vs3 = Vs2
    ;   LinA = lin([], C1), LinB = lin([], r(Exp, 1)) ->
        clpq_rat_pow(C1, Exp, Res),
        Lin = lin([], Res),
        Vs3 = Vs2
    ;   clpq_reify_lin(LinA, V1, Vs2, Vs2a),
        clpq_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpq_ensure_var(Z, VidZ),
        clpq_add_var_unique(Z, Vs2b, Vs3),
        clpq_post_nl_pow(V1, V2, Z),
        Lin = lin([VidZ-r(1, 1)], r(0, 1))
    ).

clpq_reify_lin(lin([], C), Val, Vs, Vs) :- !,
    clpq_rat_to_canon(C, Val).
clpq_reify_lin(lin([Vid-r(1, 1)], r(0, 1)), Var, Vs, Vs) :-
    clpq_find_var_by_vid(Vs, Vid, Var), !.
clpq_reify_lin(lin(Terms, Const), Aux, Vs0, Vs1) :-
    clpq_ensure_var(Aux, VidAux),
    clpq_lin_sub(lin(Terms, Const), lin([VidAux-r(1, 1)], r(0, 1)), lin(DTerms, DConst)),
    clpq_lin_to_args(DTerms, DConst, Args, CArg),
    '$clpq_add'(Args, CArg, '='),
    clpq_add_var_unique(Aux, Vs0, Vs1),
    clpq_link_peers(Vs1).

%% Read-only linear evaluator (for inf/sup/entailed/bb_inf; never attaches attrs).
clpq_eval_readonly(Expr, Lin) :-
    clpq_eval_ro(Expr, [], _, Lin).

clpq_eval_ro(V, Env0, Env1, lin([Vid-r(1, 1)], r(0, 1))) :-
    var(V), !,
    (   get_attr(V, clpq, clpq_var(Vid0, _, _)) ->
        Vid = Vid0,
        Env1 = Env0
    ;   clpq_assoc_var(Env0, V, Vid0) ->
        Vid = Vid0,
        Env1 = Env0
    ;   '$clpq_var'(Vid),
        Env1 = [V-Vid|Env0]
    ).
clpq_eval_ro(E, Env, Env, lin([], R)) :-
    clpq_is_num_term(E), !,
    clpq_term_to_rat(E, R).
clpq_eval_ro(+A, Env0, Env1, Lin) :- !,
    clpq_eval_ro(A, Env0, Env1, Lin).
clpq_eval_ro(-A, Env0, Env1, LinNeg) :- !,
    clpq_eval_ro(A, Env0, Env1, Lin),
    clpq_lin_neg(Lin, LinNeg).
clpq_eval_ro(A + B, Env0, Env2, Lin) :- !,
    clpq_eval_ro(A, Env0, Env1, LinA),
    clpq_eval_ro(B, Env1, Env2, LinB),
    clpq_lin_add(LinA, LinB, Lin).
clpq_eval_ro(A - B, Env0, Env2, Lin) :- !,
    clpq_eval_ro(A, Env0, Env1, LinA),
    clpq_eval_ro(B, Env1, Env2, LinB),
    clpq_lin_sub(LinA, LinB, Lin).
clpq_eval_ro(A * B, Env0, Env2, Lin) :- !,
    clpq_eval_ro(A, Env0, Env1, LinA),
    clpq_eval_ro(B, Env1, Env2, LinB),
    (   LinA = lin([], C1) ->
        clpq_lin_scale(C1, LinB, Lin)
    ;   LinB = lin([], C2) ->
        clpq_lin_scale(C2, LinA, Lin)
    ;   throw(error(type_error(linear_expression, A * B), clpq))
    ).
clpq_eval_ro(A / B, Env0, Env2, Lin) :- !,
    clpq_eval_ro(A, Env0, Env1, LinA),
    clpq_eval_ro(B, Env1, Env2, LinB),
    (   LinB = lin([], C2) ->
        clpq_rat_inv(C2, InvC2),
        clpq_lin_scale(InvC2, LinA, Lin)
    ;   throw(error(type_error(linear_expression, A / B), clpq))
    ).
clpq_eval_ro(A ^ B, Env0, Env2, lin([], Res)) :- !,
    clpq_eval_ro(A, Env0, Env1, lin([], C1)),
    clpq_eval_ro(B, Env1, Env2, lin([], r(Exp, 1))),
    clpq_rat_pow(C1, Exp, Res).
clpq_eval_ro(abs(A), Env0, Env1, lin([], AbsC)) :- !,
    clpq_eval_ro(A, Env0, Env1, lin([], C)),
    clpq_rat_abs(C, AbsC).
clpq_eval_ro(min(A, B), Env0, Env2, lin([], M)) :- !,
    clpq_eval_ro(A, Env0, Env1, lin([], C1)),
    clpq_eval_ro(B, Env1, Env2, lin([], C2)),
    clpq_rat_min(C1, C2, M).
clpq_eval_ro(max(A, B), Env0, Env2, lin([], M)) :- !,
    clpq_eval_ro(A, Env0, Env1, lin([], C1)),
    clpq_eval_ro(B, Env1, Env2, lin([], C2)),
    clpq_rat_max(C1, C2, M).
clpq_eval_ro(Bad, _, _, _) :-
    throw(error(type_error(clpq_expression, Bad), clpq)).

%% ---- Suspended non-linear constraints ----

clpq_post_nl_mul(X, Y, Z) :-
    (   clpq_is_num_term(X) ->
        clpq_post(Z = X * Y)
    ;   clpq_is_num_term(Y) ->
        clpq_post(Z = Y * X)
    ;   X == Y, clpq_is_num_term(Z), clpq_term_to_rat(Z, r(0, 1)) ->
        clpq_post(X = 0)
    ;   clpq_link_peers([X, Y, Z]),
        clpq_suspend_on_vars([X, Y], nl_mul(X, Y, Z))
    ).

clpq_post_nl_div(X, Y, Z) :-
    (   clpq_is_num_term(Y) ->
        clpq_term_to_rat(Y, RY),
        (   RY == r(0, 1) ->
            fail
        ;   clpq_post(Z = X / Y)
        )
    ;   clpq_is_num_term(Z) ->
        clpq_post(X = Z * Y),
        clpq_post(Y =\= 0)
    ;   X == Y ->
        clpq_post(Z = 1),
        clpq_post(X =\= 0)
    ;   clpq_link_peers([X, Y, Z]),
        clpq_suspend_on_vars([Y, Z], nl_div(X, Y, Z))
    ).

clpq_post_nl_abs(X, Z) :-
    clpq_post((Z >= 0, Z >= X, Z >= -X)),
    clpq_check_nl_abs(X, Z).

clpq_check_nl_abs(X, Z) :-
    (   clpq_is_num_term(X) ->
        clpq_term_to_rat(X, RX),
        clpq_rat_abs(RX, RAbs),
        clpq_rat_to_canon(RAbs, VAbs),
        clpq_post(Z = VAbs)
    ;   clpq_is_num_term(Z), clpq_term_to_rat(Z, r(0, 1)) ->
        clpq_post(X = 0)
    ;   entailed(X >= 0) ->
        clpq_post(Z = X)
    ;   entailed(X =< 0) ->
        clpq_post(Z = -X)
    ;   clpq_link_peers([X, Z]),
        clpq_suspend_on_vars([X, Z], nl_abs(X, Z))
    ).

clpq_post_nl_min(X, Y, Z) :-
    clpq_post((Z =< X, Z =< Y)),
    clpq_check_nl_min(X, Y, Z).

clpq_check_nl_min(X, Y, Z) :-
    (   X == Y ->
        clpq_post(Z = X)
    ;   clpq_is_num_term(X), clpq_is_num_term(Y) ->
        clpq_term_to_rat(X, RX),
        clpq_term_to_rat(Y, RY),
        clpq_rat_min(RX, RY, RM),
        clpq_rat_to_canon(RM, VM),
        clpq_post(Z = VM)
    ;   entailed(X =< Y) ->
        clpq_post(Z = X)
    ;   entailed(Y =< X) ->
        clpq_post(Z = Y)
    ;   clpq_link_peers([X, Y, Z]),
        clpq_suspend_on_vars([X, Y], nl_min(X, Y, Z))
    ).

clpq_post_nl_max(X, Y, Z) :-
    clpq_post((Z >= X, Z >= Y)),
    clpq_check_nl_max(X, Y, Z).

clpq_check_nl_max(X, Y, Z) :-
    (   X == Y ->
        clpq_post(Z = X)
    ;   clpq_is_num_term(X), clpq_is_num_term(Y) ->
        clpq_term_to_rat(X, RX),
        clpq_term_to_rat(Y, RY),
        clpq_rat_max(RX, RY, RM),
        clpq_rat_to_canon(RM, VM),
        clpq_post(Z = VM)
    ;   entailed(X >= Y) ->
        clpq_post(Z = X)
    ;   entailed(Y >= X) ->
        clpq_post(Z = Y)
    ;   clpq_link_peers([X, Y, Z]),
        clpq_suspend_on_vars([X, Y], nl_max(X, Y, Z))
    ).

clpq_post_nl_pow(X, Y, Z) :-
    (   clpq_is_num_term(Y), clpq_term_to_rat(Y, r(0, 1)) ->
        clpq_post(Z = 1)
    ;   clpq_is_num_term(Y), clpq_term_to_rat(Y, r(1, 1)) ->
        clpq_post(Z = X)
    ;   clpq_is_num_term(X), clpq_is_num_term(Y) ->
        clpq_term_to_rat(X, RX),
        clpq_term_to_rat(Y, r(Exp, 1)),
        clpq_rat_pow(RX, Exp, RRes),
        clpq_rat_to_canon(RRes, VRes),
        clpq_post(Z = VRes)
    ;   clpq_link_peers([X, Y, Z]),
        clpq_suspend_on_vars([X, Y], nl_pow(X, Y, Z))
    ).

clpq_wake_nonlins([]).
clpq_wake_nonlins([G|Gs]) :-
    clpq_wake_one_nl(G),
    clpq_wake_nonlins(Gs).

clpq_wake_one_nl(nl_mul(X, Y, Z)) :- !,
    clpq_post_nl_mul(X, Y, Z).
clpq_wake_one_nl(nl_div(X, Y, Z)) :- !,
    clpq_post_nl_div(X, Y, Z).
clpq_wake_one_nl(nl_abs(X, Z)) :- !,
    clpq_check_nl_abs(X, Z).
clpq_wake_one_nl(nl_min(X, Y, Z)) :- !,
    clpq_check_nl_min(X, Y, Z).
clpq_wake_one_nl(nl_max(X, Y, Z)) :- !,
    clpq_check_nl_max(X, Y, Z).
clpq_wake_one_nl(nl_pow(X, Y, Z)) :- !,
    clpq_post_nl_pow(X, Y, Z).
clpq_wake_one_nl(nl_neq(A, B)) :- !,
    clpq_post_neq(A, B).

%% ---- Attributed variable hooks ----

attr_unify_hook(clpq_var(Vid, Peers, NonLin), Val) :-
    (   clpq_is_num_term(Val) ->
        clpq_term_to_rat(Val, RVal),
        clpq_rat_to_arg(RVal, ArgVal),
        '$clpq_add'([Vid-(-1)], ArgVal, '='),
        clpq_wake_nonlins(NonLin),
        clpq_sync_component(Peers)
    ;   var(Val) ->
        (   get_attr(Val, clpq, clpq_var(Vid2, Peers2, NonLin2)) ->
            clpq_merge_vars(Peers, Peers2, MergedPeers),
            clpq_merge_nonlins(NonLin, NonLin2, MergedNL),
            put_attr(Val, clpq, clpq_var(Vid2, MergedPeers, MergedNL)),
            '$clpq_add'([Vid-1, Vid2-(-1)], 0, '='),
            clpq_wake_nonlins(MergedNL),
            clpq_sync_component([Val|MergedPeers])
        ;   put_attr(Val, clpq, clpq_var(Vid, Peers, NonLin))
        )
    ;   fail
    ).

attribute_goals(V) -->
    { var(V),
      get_attr(V, clpq, _), !,
      clpq_collect_component([V], [], CompVars),
      clpq_collect_comp_info(CompVars, VidMap, NonLins),
      clpq_clear_attrs(CompVars),
      clpq_collect_keep_vids(VidMap, KeepVids),
      (   KeepVids == [] ->
          ProjCs = []
      ;   '$clpq_project'(KeepVids, ProjLins),
          clpq_format_projected_list(ProjLins, VidMap, ProjCs)
      ),
      clpq_format_nonlins_direct(NonLins, NLCs),
      clpq_append(ProjCs, NLCs, AllCs) },
    clpq_emit_curly(AllCs).
attribute_goals(_) --> [].

clpq_emit_curly([]) --> [].
clpq_emit_curly([C|Cs]) -->
    { clpq_list_to_conj([C|Cs], Conj) },
    [{Conj}].

clpq_list_to_conj([C], C) :- !.
clpq_list_to_conj([C|Cs], (C, Rest)) :-
    clpq_list_to_conj(Cs, Rest).

%% ---- Fixed-value propagation and component traversal ----

clpq_ensure_var(V, Vid) :-
    (   get_attr(V, clpq, clpq_var(Vid0, _, _)) ->
        Vid = Vid0
    ;   '$clpq_var'(Vid),
        put_attr(V, clpq, clpq_var(Vid, [], []))
    ).

clpq_link_peers(Vars) :-
    clpq_filter_attvars(Vars, AttVars),
    clpq_link_peers_each(AttVars, AttVars).

clpq_filter_attvars([], []).
clpq_filter_attvars([V|Vs], Out) :-
    (   var(V), get_attr(V, clpq, _) ->
        Out = [V|Out1]
    ;   Out = Out1
    ),
    clpq_filter_attvars(Vs, Out1).

clpq_link_peers_each([], _).
clpq_link_peers_each([V|Vs], All) :-
    (   var(V), get_attr(V, clpq, clpq_var(Vid, Peers, NL)) ->
        clpq_add_peers_except(All, V, Peers, Peers1),
        put_attr(V, clpq, clpq_var(Vid, Peers1, NL))
    ;   true
    ),
    clpq_link_peers_each(Vs, All).

clpq_add_peers_except([], _, Ps, Ps).
clpq_add_peers_except([U|Us], Self, Ps0, Ps2) :-
    (   U == Self ->
        Ps1 = Ps0
    ;   clpq_member_eq(U, Ps0) ->
        Ps1 = Ps0
    ;   Ps1 = [U|Ps0]
    ),
    clpq_add_peers_except(Us, Self, Ps1, Ps2).

clpq_suspend_on_vars([], _).
clpq_suspend_on_vars([V|Vs], NLGoal) :-
    (   var(V) ->
        clpq_ensure_var(V, _),
        get_attr(V, clpq, clpq_var(Vid, Peers, NLs)),
        (   clpq_member_variant(NLGoal, NLs) ->
            true
        ;   put_attr(V, clpq, clpq_var(Vid, Peers, [NLGoal|NLs]))
        )
    ;   true
    ),
    clpq_suspend_on_vars(Vs, NLGoal).

clpq_unsuspend_on_vars([], _).
clpq_unsuspend_on_vars([V|Vs], NLGoal) :-
    (   var(V),
        get_attr(V, clpq, clpq_var(Vid, Peers, NLs)) ->
        clpq_remove_nl_variant(NLs, NLGoal, NLs1),
        put_attr(V, clpq, clpq_var(Vid, Peers, NLs1))
    ;   true
    ),
    clpq_unsuspend_on_vars(Vs, NLGoal).

clpq_remove_nl_variant([], _, []).
clpq_remove_nl_variant([H|T], Goal, Out) :-
    (   H == Goal ->
        clpq_remove_nl_variant(T, Goal, Out)
    ;   Out = [H|Out1],
        clpq_remove_nl_variant(T, Goal, Out1)
    ).

clpq_sync_component(Seeds) :-
    clpq_collect_component(Seeds, [], Comp),
    clpq_sync_check_list(Comp, [], Woken),
    clpq_wake_nonlins(Woken).

clpq_collect_component([], Visited, Visited).
clpq_collect_component([V|Queue], Visited, Out) :-
    (   var(V),
        get_attr(V, clpq, clpq_var(_, Peers, _)),
        \+ clpq_member_eq(V, Visited) ->
        clpq_append(Peers, Queue, Queue1),
        clpq_collect_component(Queue1, [V|Visited], Out)
    ;   clpq_collect_component(Queue, Visited, Out)
    ).

clpq_sync_check_list([], Woken, Woken).
clpq_sync_check_list([V|Vs], Woken0, Woken2) :-
    (   var(V),
        get_attr(V, clpq, clpq_var(Vid, _, NLs)) ->
        (   '$clpq_fixed'(Vid, FixedVal) ->
            del_attr(V, clpq),
            V = FixedVal,
            clpq_merge_nonlins(NLs, Woken0, Woken1)
        ;   clpq_collect_neqs(NLs, Woken0, Woken1)
        ),
        clpq_sync_check_list(Vs, Woken1, Woken2)
    ;   clpq_sync_check_list(Vs, Woken0, Woken2)
    ).

clpq_collect_neqs([], Acc, Acc).
clpq_collect_neqs([G|Gs], Acc0, Acc2) :-
    (   G = nl_neq(_, _),
        \+ clpq_member_variant(G, Acc0) ->
        Acc1 = [G|Acc0]
    ;   Acc1 = Acc0
    ),
    clpq_collect_neqs(Gs, Acc1, Acc2).

%% ---- Vertex extraction for inf/4, sup/4 and bb_inf/4 ----

clpq_extract_vertex(Args, Const, OptVal, Strict, Vector, Vertex) :-
    (   Strict == false ->
        clpq_term_to_rat(OptVal, ROpt),
        clpq_rat_sub(Const, ROpt, CAdj),
        clpq_rat_to_arg(CAdj, CAdjArg),
        '$clpq_add'(Args, CAdjArg, '=')
    ;   true
    ),
    clpq_extract_vec_vals(Vector, Strict, Vertex).

clpq_extract_vec_vals([], _, []).
clpq_extract_vec_vals([V|Vs], Strict, [Val|Vals]) :-
    clpq_extract_one_val(V, Strict, Val),
    clpq_extract_vec_vals(Vs, Strict, Vals).

clpq_extract_one_val(V, _, Val) :-
    clpq_is_num_term(V), !,
    clpq_term_to_rat(V, R),
    clpq_rat_to_canon(R, Val).
clpq_extract_one_val(V, Strict, Val) :-
    var(V),
    get_attr(V, clpq, clpq_var(Vid, _, _)), !,
    (   '$clpq_fixed'(Vid, Q) ->
        Val = Q
    ;   '$clpq_inf'([Vid-1], 0, optimal(Lo, StrLo)) ->
        (   StrLo == false ->
            clpq_term_to_rat(Lo, RLo),
            clpq_rat_to_arg(RLo, ArgLo),
            '$clpq_add'([Vid-(-1)], ArgLo, '='),
            Val = Lo
        ;   Strict == true ->
            Val = Lo
        ;   '$clpq_sup'([Vid-1], 0, optimal(Hi, StrHi)) ->
            (   StrHi == false ->
                clpq_term_to_rat(Hi, RHi),
                clpq_rat_to_arg(RHi, ArgHi),
                '$clpq_add'([Vid-(-1)], ArgHi, '='),
                Val = Hi
            ;   clpq_term_to_rat(Lo, RLo),
                clpq_term_to_rat(Hi, RHi),
                clpq_rat_add(RLo, RHi, RSum),
                clpq_rat_mul(RSum, r(1, 2), RMid),
                clpq_rat_to_arg(RMid, ArgMid),
                '$clpq_add'([Vid-(-1)], ArgMid, '='),
                clpq_rat_to_canon(RMid, Val)
            )
        ;   clpq_term_to_rat(Lo, RLo),
            clpq_rat_add(RLo, r(1, 1), RPick),
            clpq_rat_to_arg(RPick, ArgPick),
            '$clpq_add'([Vid-(-1)], ArgPick, '='),
            clpq_rat_to_canon(RPick, Val)
        )
    ;   '$clpq_sup'([Vid-1], 0, optimal(Hi, StrHi)) ->
        (   StrHi == false ->
            clpq_term_to_rat(Hi, RHi),
            clpq_rat_to_arg(RHi, ArgHi),
            '$clpq_add'([Vid-(-1)], ArgHi, '='),
            Val = Hi
        ;   Strict == true ->
            Val = Hi
        ;   clpq_term_to_rat(Hi, RHi),
            clpq_rat_sub(RHi, r(1, 1), RPick),
            clpq_rat_to_arg(RPick, ArgPick),
            '$clpq_add'([Vid-(-1)], ArgPick, '='),
            clpq_rat_to_canon(RPick, Val)
        )
    ;   '$clpq_add'([Vid-1], 0, '='),
        Val = 0
    ).
clpq_extract_one_val(_, _, 0).

clpq_prepare_bb_ints([], _, [], []).
clpq_prepare_bb_ints([X|Xs], Env, [Spec|Specs], Vids) :-
    (   integer(X) ->
        Spec = const(X),
        clpq_prepare_bb_ints(Xs, Env, Specs, Vids)
    ;   var(X) ->
        (   get_attr(X, clpq, clpq_var(Vid, _, _)) ->
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpq_prepare_bb_ints(Xs, Env, Specs, Vids1)
        ;   clpq_assoc_var(Env, X, Vid) ->
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpq_prepare_bb_ints(Xs, Env, Specs, Vids1)
        ;   '$clpq_var'(Vid),
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpq_prepare_bb_ints(Xs, [X-Vid|Env], Specs, Vids1)
        )
    ;   throw(error(type_error(integer, X), bb_inf/4))
    ).

clpq_assemble_bb_vertex([], _, []).
clpq_assemble_bb_vertex([const(N)|Specs], Assign, [N|Rest]) :-
    clpq_assemble_bb_vertex(Specs, Assign, Rest).
clpq_assemble_bb_vertex([var_vid(Vid)|Specs], Assign, [Val|Rest]) :-
    clpq_lookup_vid(Assign, Vid, Val),
    clpq_assemble_bb_vertex(Specs, Assign, Rest).

clpq_lookup_vid([V-Val|_], Vid, Val) :-
    V =:= Vid, !.
clpq_lookup_vid([_|Rest], Vid, Val) :-
    clpq_lookup_vid(Rest, Vid, Val).

%% ---- Projection formatting (dump/3 and attribute_goals//1) ----

clpq_build_dump_map([], [], VidMap, VidMap, VarMap, VarMap, DupEqs, DupEqs) :- !.
clpq_build_dump_map([V|Vs], [NV|NVs], VidMap0, VidMapOut, VarMap0, VarMapOut, Dups0, DupsOut) :- !,
    (   var(V) ->
        true
    ;   throw(error(uninstantiation_error(V), dump/3))
    ),
    (   clpq_assoc_var(VarMap0, V, PrevNV) ->
        VidMap1 = VidMap0,
        VarMap1 = VarMap0,
        Dups1 = [NV = PrevNV|Dups0]
    ;   VarMap1 = [V-NV|VarMap0],
        Dups1 = Dups0,
        (   get_attr(V, clpq, clpq_var(Vid, _, _)) ->
            VidMap1 = [Vid-NV|VidMap0]
        ;   VidMap1 = VidMap0
        )
    ),
    clpq_build_dump_map(Vs, NVs, VidMap1, VidMapOut, VarMap1, VarMapOut, Dups1, DupsOut).
clpq_build_dump_map(A, B, _, _, _, _, _, _) :-
    throw(error(domain_error(same_length_lists, A-B), dump/3)).

clpq_collect_keep_vids([], []).
clpq_collect_keep_vids([Vid-_|Rest], [Vid|Vids]) :-
    clpq_collect_keep_vids(Rest, Vids).

clpq_format_projected_list([], _, []).
clpq_format_projected_list([lin(Terms, Const, Rel)|Rest], VidMap, [C|Cs]) :-
    clpq_format_projected_one(Terms, Const, Rel, VidMap, C),
    clpq_format_projected_list(Rest, VidMap, Cs).

clpq_format_projected_one([], Const, Rel, _, C) :- !,
    clpq_make_rel_term(Rel, Const, 0, C).
clpq_format_projected_one(Terms, Const, Rel, VidMap, C) :-
    clpq_term_to_rat(Const, RC),
    clpq_rat_neg(RC, RhsRat),
    clpq_rat_to_canon(RhsRat, RhsVal),
    clpq_build_sum_expr(Terms, VidMap, LhsExpr),
    clpq_make_rel_term(Rel, LhsExpr, RhsVal, C).

clpq_build_sum_expr([Vid-Coeff], VidMap, Expr) :- !,
    clpq_lookup_vid(VidMap, Vid, VarName),
    clpq_format_scaled_var(Coeff, VarName, Expr).
clpq_build_sum_expr([Vid-Coeff|Rest], VidMap, Expr) :-
    clpq_lookup_vid(VidMap, Vid, VarName),
    clpq_format_scaled_var(Coeff, VarName, First),
    clpq_build_sum_rest(Rest, VidMap, First, Expr).

clpq_build_sum_rest([], _, Acc, Acc).
clpq_build_sum_rest([Vid-Coeff|Rest], VidMap, Acc, Expr) :-
    clpq_lookup_vid(VidMap, Vid, VarName),
    clpq_term_to_rat(Coeff, RC),
    (   clpq_rat_is_neg(RC) ->
        clpq_rat_neg(RC, PosRC),
        clpq_rat_to_canon(PosRC, PosVal),
        clpq_format_scaled_var(PosVal, VarName, Term),
        Acc1 = (Acc - Term)
    ;   clpq_format_scaled_var(Coeff, VarName, Term),
        Acc1 = (Acc + Term)
    ),
    clpq_build_sum_rest(Rest, VidMap, Acc1, Expr).

clpq_format_scaled_var(Coeff, VarName, Expr) :-
    clpq_term_to_rat(Coeff, RC),
    (   RC == r(1, 1) ->
        Expr = VarName
    ;   RC == r(-1, 1) ->
        Expr = (-VarName)
    ;   Expr = (Coeff * VarName)
    ).

clpq_make_rel_term('=', L, R, (L = R)) :- !.
clpq_make_rel_term('=<', L, R, (L =< R)) :- !.
clpq_make_rel_term('<', L, R, (L < R)) :- !.
clpq_make_rel_term('>=', L, R, (L >= R)) :- !.
clpq_make_rel_term('>', L, R, (L > R)).

clpq_collect_comp_info([], [], []).
clpq_collect_comp_info([V|Vs], [Vid-V|VidMap], AllNL) :-
    get_attr(V, clpq, clpq_var(Vid, _, NLs)), !,
    clpq_collect_comp_info(Vs, VidMap, RestNL),
    clpq_merge_nonlins(NLs, RestNL, AllNL).
clpq_collect_comp_info([_|Vs], VidMap, AllNL) :-
    clpq_collect_comp_info(Vs, VidMap, AllNL).

clpq_clear_attrs([]).
clpq_clear_attrs([V|Vs]) :-
    (   var(V) -> del_attr(V, clpq) ; true ),
    clpq_clear_attrs(Vs).

clpq_collect_dump_nonlins(Target, VarMap, Cs) :-
    clpq_gather_target_nonlins(Target, [], NLs),
    clpq_format_nonlins_mapped(NLs, VarMap, Cs).

clpq_gather_target_nonlins([], Acc, Acc).
clpq_gather_target_nonlins([V|Vs], Acc0, Acc2) :-
    (   var(V), get_attr(V, clpq, clpq_var(_, _, NLs)) ->
        clpq_merge_nonlins(NLs, Acc0, Acc1)
    ;   Acc1 = Acc0
    ),
    clpq_gather_target_nonlins(Vs, Acc1, Acc2).

clpq_format_nonlins_mapped([], _, []).
clpq_format_nonlins_mapped([NL|NLs], VarMap, Out) :-
    (   clpq_nl_to_term(NL, RawTerm),
        clpq_subst_term_vars(RawTerm, VarMap, MappedTerm) ->
        Out = [MappedTerm|Out1]
    ;   Out = Out1
    ),
    clpq_format_nonlins_mapped(NLs, VarMap, Out1).

clpq_format_nonlins_direct([], []).
clpq_format_nonlins_direct([NL|NLs], [Term|Terms]) :-
    clpq_nl_to_term(NL, Term),
    clpq_format_nonlins_direct(NLs, Terms).

clpq_nl_to_term(nl_mul(X, Y, Z), (Z = X * Y)).
clpq_nl_to_term(nl_div(X, Y, Z), (Z = X / Y)).
clpq_nl_to_term(nl_abs(X, Z), (Z = abs(X))).
clpq_nl_to_term(nl_min(X, Y, Z), (Z = min(X, Y))).
clpq_nl_to_term(nl_max(X, Y, Z), (Z = max(X, Y))).
clpq_nl_to_term(nl_pow(X, Y, Z), (Z = X ^ Y)).
clpq_nl_to_term(nl_neq(A, B), (A =\= B)).

clpq_subst_term_vars(T, VarMap, Out) :-
    var(T), !,
    clpq_assoc_var(VarMap, T, Out).
clpq_subst_term_vars(T, _, T) :-
    atomic(T), !.
clpq_subst_term_vars(T, VarMap, Out) :-
    T =.. [F|Args],
    clpq_subst_term_list(Args, VarMap, MArgs),
    Out =.. [F|MArgs].

clpq_subst_term_list([], _, []).
clpq_subst_term_list([A|As], VarMap, [MA|MAs]) :-
    clpq_subst_term_vars(A, VarMap, MA),
    clpq_subst_term_list(As, VarMap, MAs).

%% ---- Exact IntInf rational arithmetic ----

clpq_is_num_term(X) :-
    (   integer(X) -> true
    ;   rational(X) -> true
    ;   float(X) -> true
    ;   nonvar(X), X = rdiv(P, Q), integer(P), integer(Q)
    ).

clpq_term_to_rat(X, r(X, 1)) :-
    integer(X), !.
clpq_term_to_rat(rdiv(P, Q), R) :- !,
    clpq_rat_norm(P, Q, R).
clpq_term_to_rat(X, r(P, Q)) :-
    rational(X), !,
    P is numerator(X),
    Q is denominator(X).
clpq_term_to_rat(X, R) :-
    float(X), !,
    '$clpq_inf'([], X, optimal(QTerm, _)),
    clpq_term_to_rat(QTerm, R).

clpq_rat_norm(_, 0, _) :- !,
    throw(error(evaluation_error(zero_divisor), clpq)).
clpq_rat_norm(0, _, r(0, 1)) :- !.
clpq_rat_norm(P0, Q0, r(P, Q)) :-
    (   Q0 < 0 ->
        P1 is -P0,
        Q1 is -Q0
    ;   P1 = P0,
        Q1 = Q0
    ),
    AP is abs(P1),
    clpq_gcd(AP, Q1, G),
    P is P1 // G,
    Q is Q1 // G.

clpq_gcd(A, 0, A) :- !.
clpq_gcd(A, B, G) :-
    R is A mod B,
    clpq_gcd(B, R, G).

clpq_rat_neg(r(P, Q), r(NP, Q)) :-
    NP is -P.

clpq_rat_abs(r(P, Q), r(AP, Q)) :-
    AP is abs(P).

clpq_rat_is_neg(r(P, _)) :-
    P < 0.

clpq_rat_add(r(P1, Q1), r(P2, Q2), R) :-
    Num is P1 * Q2 + P2 * Q1,
    Den is Q1 * Q2,
    clpq_rat_norm(Num, Den, R).

clpq_rat_sub(r(P1, Q1), r(P2, Q2), R) :-
    Num is P1 * Q2 - P2 * Q1,
    Den is Q1 * Q2,
    clpq_rat_norm(Num, Den, R).

clpq_rat_mul(r(P1, Q1), r(P2, Q2), R) :-
    Num is P1 * P2,
    Den is Q1 * Q2,
    clpq_rat_norm(Num, Den, R).

clpq_rat_inv(r(0, _), _) :- !,
    throw(error(evaluation_error(zero_divisor), clpq)).
clpq_rat_inv(r(P, Q), R) :-
    clpq_rat_norm(Q, P, R).

clpq_rat_pow(_, 0, r(1, 1)) :- !.
clpq_rat_pow(R, E, Out) :-
    E > 0, !,
    R = r(P, Q),
    PE is P ^ E,
    QE is Q ^ E,
    clpq_rat_norm(PE, QE, Out).
clpq_rat_pow(R, E, Out) :-
    E < 0,
    clpq_rat_inv(R, Inv),
    NE is -E,
    clpq_rat_pow(Inv, NE, Out).

clpq_rat_min(R1, R2, Min) :-
    R1 = r(P1, Q1),
    R2 = r(P2, Q2),
    LHS is P1 * Q2,
    RHS is P2 * Q1,
    (   LHS =< RHS -> Min = R1 ; Min = R2 ).

clpq_rat_max(R1, R2, Max) :-
    R1 = r(P1, Q1),
    R2 = r(P2, Q2),
    LHS is P1 * Q2,
    RHS is P2 * Q1,
    (   LHS >= RHS -> Max = R1 ; Max = R2 ).

clpq_rat_to_arg(r(P, 1), P) :- !.
clpq_rat_to_arg(r(P, Q), rdiv(P, Q)).

clpq_rat_to_canon(r(P, 1), P) :- !.
clpq_rat_to_canon(r(P, Q), Val) :-
    '$clpq_inf'([], rdiv(P, Q), optimal(Val, _)).

%% ---- Sparse linear form algebra ----

clpq_lin_neg(lin(Terms, C), lin(NTerms, NC)) :-
    clpq_terms_neg(Terms, NTerms),
    clpq_rat_neg(C, NC).

clpq_terms_neg([], []).
clpq_terms_neg([V-R|Rest], [V-NR|NRest]) :-
    clpq_rat_neg(R, NR),
    clpq_terms_neg(Rest, NRest).

clpq_lin_scale(r(0, 1), _, lin([], r(0, 1))) :- !.
clpq_lin_scale(S, lin(Terms, C), lin(STerms, SC)) :-
    clpq_terms_scale(Terms, S, STerms),
    clpq_rat_mul(S, C, SC).

clpq_terms_scale([], _, []).
clpq_terms_scale([V-R|Rest], S, Out) :-
    clpq_rat_mul(S, R, SR),
    (   SR == r(0, 1) ->
        clpq_terms_scale(Rest, S, Out)
    ;   Out = [V-SR|Out1],
        clpq_terms_scale(Rest, S, Out1)
    ).

clpq_lin_add(lin(T1, C1), lin(T2, C2), lin(T, C)) :-
    clpq_terms_add(T1, T2, T),
    clpq_rat_add(C1, C2, C).

clpq_lin_sub(Lin1, Lin2, Out) :-
    clpq_lin_neg(Lin2, NegLin2),
    clpq_lin_add(Lin1, NegLin2, Out).

clpq_terms_add([], T2, T2) :- !.
clpq_terms_add(T1, [], T1) :- !.
clpq_terms_add([V1-R1|T1], [V2-R2|T2], Out) :-
    (   V1 =:= V2 ->
        clpq_rat_add(R1, R2, R),
        (   R == r(0, 1) ->
            clpq_terms_add(T1, T2, Out)
        ;   Out = [V1-R|Out1],
            clpq_terms_add(T1, T2, Out1)
        )
    ;   V1 < V2 ->
        Out = [V1-R1|Out1],
        clpq_terms_add(T1, [V2-R2|T2], Out1)
    ;   Out = [V2-R2|Out1],
        clpq_terms_add([V1-R1|T1], T2, Out1)
    ).

clpq_lin_to_args(Terms, Const, Args, CArg) :-
    clpq_terms_to_args(Terms, Args),
    clpq_rat_to_arg(Const, CArg).

clpq_terms_to_args([], []).
clpq_terms_to_args([V-R|Rest], [V-Arg|ARest]) :-
    clpq_rat_to_arg(R, Arg),
    clpq_terms_to_args(Rest, ARest).

%% ---- Private list/set helpers ----

clpq_find_var_by_vid([V|_], Vid, V) :-
    var(V),
    get_attr(V, clpq, clpq_var(Vid0, _, _)),
    Vid0 =:= Vid, !.
clpq_find_var_by_vid([_|Vs], Vid, Var) :-
    clpq_find_var_by_vid(Vs, Vid, Var).

clpq_add_var_unique(V, Vs, Vs) :-
    clpq_member_eq(V, Vs), !.
clpq_add_var_unique(V, Vs, [V|Vs]).

clpq_member_eq(X, [H|_]) :-
    X == H, !.
clpq_member_eq(X, [_|T]) :-
    clpq_member_eq(X, T).

clpq_assoc_var([K-V|_], Key, V) :-
    K == Key, !.
clpq_assoc_var([_|Rest], Key, V) :-
    clpq_assoc_var(Rest, Key, V).

clpq_merge_vars([], Bs, Bs).
clpq_merge_vars([A|As], Bs, Out) :-
    (   clpq_member_eq(A, Bs) ->
        clpq_merge_vars(As, Bs, Out)
    ;   Out = [A|Out1],
        clpq_merge_vars(As, Bs, Out1)
    ).

clpq_member_variant(X, [H|_]) :-
    X == H, !.
clpq_member_variant(X, [_|T]) :-
    clpq_member_variant(X, T).

clpq_merge_nonlins([], Bs, Bs).
clpq_merge_nonlins([A|As], Bs, Out) :-
    (   clpq_member_variant(A, Bs) ->
        clpq_merge_nonlins(As, Bs, Out)
    ;   Out = [A|Out1],
        clpq_merge_nonlins(As, Bs, Out1)
    ).

clpq_append([], Ys, Ys).
clpq_append([X|Xs], Ys, [X|Zs]) :-
    clpq_append(Xs, Ys, Zs).

clpq_is_list(L) :-
    nonvar(L),
    (   L == [] -> true
    ;   L = [_|T], clpq_is_list(T)
    ).

clpq_check_list(L, Ctx) :-
    (   var(L) ->
        throw(error(instantiation_error, Ctx))
    ;   L == [] ->
        true
    ;   L = [_|T] ->
        clpq_check_list(T, Ctx)
    ;   throw(error(type_error(list, L), Ctx))
    ).
