%% CLP(R): Constraint Logic Programming over Reals (IEEE-754 binary64)
%% Backed by Rune's floating-point Simplex solver (`lib/simplex` FloatSimplex
%% via `$clpr_*` primitives).
%% SWI-Prolog 9.0.4 export parity.

:- module(clpr, [
    {}/1,
    entailed/1,
    inf/2,
    inf/4,
    sup/2,
    sup/4,
    minimize/1,
    maximize/1,
    bb_inf/3,
    bb_inf/5,
    dump/3,
    ordering/1,
    clp_type/2
]).

:- dynamic '$clpr_vtx_box'/1.

%% ---- Public CLP(R) interface ----

{Cs} :-
    clpr_post(Cs).

entailed(C) :-
    clpr_entailed_conj(C).

inf(Expr, Inf) :-
    clpr_eval_readonly(Expr, lin(Terms, Const)),
    '$clpr_inf'(Terms, Const, Res),
    Res = optimal(Val, _),
    Inf = Val.

inf(Expr, Inf, Vector, Vertex) :-
    clpr_check_list(Vector, inf/4),
    clpr_eval_readonly(Expr, lin(Terms, Const)),
    '$clpr_inf'(Terms, Const, Res),
    Res = optimal(Val, Strict),
    Inf = Val,
    clpr_probe_vertex(Terms, Const, Val, Strict, Vector, Vertex).

sup(Expr, Sup) :-
    clpr_eval_readonly(Expr, lin(Terms, Const)),
    '$clpr_sup'(Terms, Const, Res),
    Res = optimal(Val, _),
    Sup = Val.

sup(Expr, Sup, Vector, Vertex) :-
    clpr_check_list(Vector, sup/4),
    clpr_eval_readonly(Expr, lin(Terms, Const)),
    '$clpr_sup'(Terms, Const, Res),
    Res = optimal(Val, Strict),
    Sup = Val,
    clpr_probe_vertex(Terms, Const, Val, Strict, Vector, Vertex).

clpr_probe_vertex(Terms, Const, Val, Strict, Vector, Vertex) :-
    (   clpr_extract_vertex(Terms, Const, Val, Strict, Vector, VVals),
        asserta('$clpr_vtx_box'(VVals)),
        fail
    ;   retract('$clpr_vtx_box'(Vertex)), !
    ).

minimize(Expr) :-
    clpr_eval_expr(Expr, lin(Terms, Const), [], Vars),
    '$clpr_minimize'(Terms, Const),
    clpr_sync_component(Vars).

maximize(Expr) :-
    clpr_eval_expr(Expr, lin(Terms, Const), [], Vars),
    '$clpr_maximize'(Terms, Const),
    clpr_sync_component(Vars).

bb_inf(Ints, Expr, Inf) :-
    bb_inf(Ints, Expr, Inf, _, 0.001).

bb_inf(Ints, Expr, Inf, Vertex, Eps) :-
    clpr_check_list(Ints, bb_inf/5),
    (   var(Eps) ->
        throw(error(instantiation_error, bb_inf/5))
    ;   number(Eps) ->
        EpsF is float(Eps)
    ;   throw(error(type_error(number, Eps), bb_inf/5))
    ),
    clpr_eval_ro(Expr, [], Env1, lin(Terms, Const)),
    clpr_prepare_bb_ints(Ints, Env1, IntSpecs, IntVids),
    '$clpr_bb_inf'(IntVids, Terms, Const, EpsF, BestVal, Assign),
    Inf = BestVal,
    clpr_assemble_bb_vertex(IntSpecs, Assign, Vertex).

dump(Target, NewVars, Constraints) :-
    clpr_check_list(Target, dump/3),
    clpr_check_list(NewVars, dump/3),
    clpr_build_dump_map(Target, NewVars, [], VidMap, [], VarMap, [], DupEqs),
    clpr_collect_keep_vids(VidMap, KeepVids),
    (   KeepVids == [] ->
        ProjCs = []
    ;   '$clpr_project'(KeepVids, ProjLins),
        clpr_format_projected_list(ProjLins, VidMap, ProjCs)
    ),
    clpr_collect_dump_nonlins(Target, VarMap, NonLinCs),
    clpr_append(DupEqs, ProjCs, Cs1),
    clpr_append(Cs1, NonLinCs, Constraints).

ordering(Spec) :-
    var(Spec), !,
    fail.
ordering(A > B) :- !,
    ordering(B < A).
ordering(A < B) :- !,
    (   var(A) -> clpr_ensure_var(A, _) ; true ),
    (   var(B) -> clpr_ensure_var(B, _) ; true ).
ordering(List) :-
    clpr_is_list(List), !,
    clpr_ordering_list(List).
ordering(_).

clpr_ordering_list([]).
clpr_ordering_list([V|Vs]) :-
    (   var(V) -> clpr_ensure_var(V, _) ; true ),
    clpr_ordering_list(Vs).

clp_type(Var, clpr) :-
    var(Var),
    get_attr(Var, clpr, _).

%% ---- Constraint posting ----

clpr_post(C) :-
    var(C), !,
    throw(error(instantiation_error, {}/1)).
clpr_post((A, B)) :- !,
    clpr_post(A),
    clpr_post(B).
clpr_post((A ; B)) :- !,
    (   clpr_post(A)
    ;   clpr_post(B)
    ).
clpr_post(A = B) :- !,
    clpr_post_rel(A, B, '=').
clpr_post(A =:= B) :- !,
    clpr_post_rel(A, B, '=').
clpr_post(A =< B) :- !,
    clpr_post_rel(A, B, '=<').
clpr_post(A < B) :- !,
    clpr_post_rel(A, B, '<').
clpr_post(A >= B) :- !,
    clpr_post_rel(A, B, '>=').
clpr_post(A > B) :- !,
    clpr_post_rel(A, B, '>').
clpr_post(A =\= B) :- !,
    clpr_post_neq(A, B).
clpr_post(Bad) :-
    throw(error(domain_error(clpr_constraint, Bad), {}/1)).

clpr_post_rel(A, B, Rel) :-
    clpr_eval_expr(A, LinA, [], Vars1),
    clpr_eval_expr(B, LinB, Vars1, Vars2),
    clpr_lin_sub(LinA, LinB, lin(Terms, Const)),
    '$clpr_add'(Terms, Const, Rel),
    clpr_link_peers(Vars2),
    clpr_sync_component(Vars2).

clpr_post_neq(A, B) :-
    clpr_eval_expr(A, LinA, [], Vars1),
    clpr_eval_expr(B, LinB, Vars1, Vars2),
    clpr_lin_sub(LinA, LinB, lin(Terms, Const)),
    (   '$clpr_entailed'(Terms, Const, '=') ->
        fail
    ;   (   '$clpr_entailed'(Terms, Const, '<')
        ;   '$clpr_entailed'(Terms, Const, '>')
        ) ->
        clpr_unsuspend_on_vars(Vars2, nl_neq(A, B))
    ;   '$clpr_entailed'(Terms, Const, '>=') ->
        clpr_unsuspend_on_vars(Vars2, nl_neq(A, B)),
        '$clpr_add'(Terms, Const, '>'),
        clpr_link_peers(Vars2),
        clpr_sync_component(Vars2)
    ;   '$clpr_entailed'(Terms, Const, '=<') ->
        clpr_unsuspend_on_vars(Vars2, nl_neq(A, B)),
        '$clpr_add'(Terms, Const, '<'),
        clpr_link_peers(Vars2),
        clpr_sync_component(Vars2)
    ;   clpr_link_peers(Vars2),
        clpr_suspend_on_vars(Vars2, nl_neq(A, B))
    ).

%% ---- Entailment checking (read-only) ----

clpr_entailed_conj(C) :-
    var(C), !,
    throw(error(instantiation_error, entailed/1)).
clpr_entailed_conj((A, B)) :- !,
    clpr_entailed_conj(A),
    clpr_entailed_conj(B).
clpr_entailed_conj((A ; B)) :- !,
    (   clpr_entailed_conj(A) ->
        true
    ;   clpr_entailed_conj(B)
    ).
clpr_entailed_conj(A = B) :- !,
    clpr_entailed_rel(A, B, '=').
clpr_entailed_conj(A =:= B) :- !,
    clpr_entailed_rel(A, B, '=').
clpr_entailed_conj(A =< B) :- !,
    clpr_entailed_rel(A, B, '=<').
clpr_entailed_conj(A < B) :- !,
    clpr_entailed_rel(A, B, '<').
clpr_entailed_conj(A >= B) :- !,
    clpr_entailed_rel(A, B, '>=').
clpr_entailed_conj(A > B) :- !,
    clpr_entailed_rel(A, B, '>').
clpr_entailed_conj(A =\= B) :- !,
    clpr_eval_readonly(A, LinA),
    clpr_eval_readonly(B, LinB),
    clpr_lin_sub(LinA, LinB, lin(Terms, Const)),
    (   '$clpr_entailed'(Terms, Const, '<') ->
        true
    ;   '$clpr_entailed'(Terms, Const, '>')
    ).
clpr_entailed_conj(Bad) :-
    throw(error(domain_error(clpr_constraint, Bad), entailed/1)).

clpr_entailed_rel(A, B, Rel) :-
    clpr_eval_readonly(A, LinA),
    clpr_eval_readonly(B, LinB),
    clpr_lin_sub(LinA, LinB, lin(Terms, Const)),
    '$clpr_entailed'(Terms, Const, Rel).

%% ---- Linear & non-linear expression evaluator ----

clpr_eval_expr(E, lin([Vid-1.0], 0.0), Vs0, Vs1) :-
    var(E), !,
    clpr_ensure_var(E, Vid),
    clpr_add_var_unique(E, Vs0, Vs1).
clpr_eval_expr(E, lin([], F), Vs, Vs) :-
    number(E), !,
    F is float(E).
clpr_eval_expr(pi, lin([], F), Vs, Vs) :- !,
    F is pi.
clpr_eval_expr(+A, Lin, Vs0, Vs1) :- !,
    clpr_eval_expr(A, Lin, Vs0, Vs1).
clpr_eval_expr(-A, LinNeg, Vs0, Vs1) :- !,
    clpr_eval_expr(A, Lin, Vs0, Vs1),
    clpr_lin_neg(Lin, LinNeg).
clpr_eval_expr(A + B, Lin, Vs0, Vs2) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    clpr_lin_add(LinA, LinB, Lin).
clpr_eval_expr(A - B, Lin, Vs0, Vs2) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    clpr_lin_sub(LinA, LinB, Lin).
clpr_eval_expr(A * B, Lin, Vs0, Vs3) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1) ->
        clpr_lin_scale(C1, LinB, Lin),
        Vs3 = Vs2
    ;   LinB = lin([], C2) ->
        clpr_lin_scale(C2, LinA, Lin),
        Vs3 = Vs2
    ;   clpr_reify_lin(LinA, V1, Vs2, Vs2a),
        clpr_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs2b, Vs3),
        clpr_post_nl_mul(V1, V2, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).
clpr_eval_expr(A / B, Lin, Vs0, Vs3) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    (   LinB = lin([], C2) ->
        (   clpr_is_zero(C2) ->
            throw(error(evaluation_error(zero_divisor), clpr))
        ;   Inv is 1.0 / C2,
            clpr_lin_scale(Inv, LinA, Lin),
            Vs3 = Vs2
        )
    ;   clpr_reify_lin(LinA, V1, Vs2, Vs2a),
        clpr_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs2b, Vs3),
        clpr_post_nl_div(V1, V2, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).
clpr_eval_expr(A ^ B, Lin, Vs0, Vs3) :- !,
    clpr_eval_pow(A, B, Lin, Vs0, Vs3).
clpr_eval_expr(A ** B, Lin, Vs0, Vs3) :- !,
    clpr_eval_pow(A, B, Lin, Vs0, Vs3).
clpr_eval_expr(pow(A, B), Lin, Vs0, Vs3) :- !,
    clpr_eval_pow(A, B, Lin, Vs0, Vs3).
clpr_eval_expr(abs(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    (   LinA = lin([], C) ->
        AbsC is abs(C),
        Lin = lin([], AbsC),
        Vs2 = Vs1
    ;   clpr_reify_lin(LinA, V1, Vs1, Vs1a),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs1a, Vs2),
        clpr_post_nl_abs(V1, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).
clpr_eval_expr(min(A, B), Lin, Vs0, Vs3) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        M is min(C1, C2),
        Lin = lin([], M),
        Vs3 = Vs2
    ;   clpr_reify_lin(LinA, V1, Vs2, Vs2a),
        clpr_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs2b, Vs3),
        clpr_post_nl_min(V1, V2, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).
clpr_eval_expr(max(A, B), Lin, Vs0, Vs3) :- !,
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    (   LinA = lin([], C1), LinB = lin([], C2) ->
        M is max(C1, C2),
        Lin = lin([], M),
        Vs3 = Vs2
    ;   clpr_reify_lin(LinA, V1, Vs2, Vs2a),
        clpr_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs2b, Vs3),
        clpr_post_nl_max(V1, V2, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).
clpr_eval_expr(sin(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(sin, A, Lin, Vs0, Vs2).
clpr_eval_expr(cos(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(cos, A, Lin, Vs0, Vs2).
clpr_eval_expr(tan(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(tan, A, Lin, Vs0, Vs2).
clpr_eval_expr(exp(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(exp, A, Lin, Vs0, Vs2).
clpr_eval_expr(log(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(log, A, Lin, Vs0, Vs2).
clpr_eval_expr(sqrt(A), Lin, Vs0, Vs2) :- !,
    clpr_eval_unary_nl(sqrt, A, Lin, Vs0, Vs2).
clpr_eval_expr(Bad, _, _, _) :-
    throw(error(type_error(clpr_expression, Bad), clpr)).

clpr_eval_pow(A, B, Lin, Vs0, Vs3) :-
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    clpr_eval_expr(B, LinB, Vs1, Vs2),
    (   LinB = lin([], C2), clpr_is_zero(C2) ->
        Lin = lin([], 1.0),
        Vs3 = Vs2
    ;   LinB = lin([], C2), clpr_is_one(C2) ->
        Lin = LinA,
        Vs3 = Vs2
    ;   LinA = lin([], C1), LinB = lin([], C2) ->
        Res is C1 ** C2,
        Lin = lin([], Res),
        Vs3 = Vs2
    ;   clpr_reify_lin(LinA, V1, Vs2, Vs2a),
        clpr_reify_lin(LinB, V2, Vs2a, Vs2b),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs2b, Vs3),
        clpr_post_nl_pow(V1, V2, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).

clpr_eval_unary_nl(Fn, A, Lin, Vs0, Vs2) :-
    clpr_eval_expr(A, LinA, Vs0, Vs1),
    (   LinA = lin([], C) ->
        clpr_apply_unary(Fn, C, Res),
        Lin = lin([], Res),
        Vs2 = Vs1
    ;   clpr_reify_lin(LinA, V1, Vs1, Vs1a),
        clpr_ensure_var(Z, VidZ),
        clpr_add_var_unique(Z, Vs1a, Vs2),
        clpr_post_nl_unary(Fn, V1, Z),
        Lin = lin([VidZ-1.0], 0.0)
    ).

clpr_apply_unary(sin, X, R) :- R is sin(X).
clpr_apply_unary(cos, X, R) :- R is cos(X).
clpr_apply_unary(tan, X, R) :- R is tan(X).
clpr_apply_unary(exp, X, R) :- R is exp(X).
clpr_apply_unary(log, X, R) :- R is log(X).
clpr_apply_unary(sqrt, X, R) :- R is sqrt(X).

clpr_reify_lin(lin([], C), C, Vs, Vs) :- !.
clpr_reify_lin(lin([Vid-C], Const), Var, Vs, Vs) :-
    clpr_is_one(C),
    clpr_is_zero(Const),
    clpr_find_var_by_vid(Vs, Vid, Var), !.
clpr_reify_lin(lin(Terms, Const), Aux, Vs0, Vs1) :-
    clpr_ensure_var(Aux, VidAux),
    clpr_lin_sub(lin(Terms, Const), lin([VidAux-1.0], 0.0), lin(DTerms, DConst)),
    '$clpr_add'(DTerms, DConst, '='),
    clpr_add_var_unique(Aux, Vs0, Vs1),
    clpr_link_peers(Vs1).

%% Read-only linear evaluator (for inf/sup/entailed/bb_inf; never attaches attrs).
clpr_eval_readonly(Expr, Lin) :-
    clpr_eval_ro(Expr, [], _, Lin).

clpr_eval_ro(V, Env0, Env1, lin([Vid-1.0], 0.0)) :-
    var(V), !,
    (   get_attr(V, clpr, clpr_var(Vid0, _, _)) ->
        Vid = Vid0,
        Env1 = Env0
    ;   clpr_assoc_var(Env0, V, Vid0) ->
        Vid = Vid0,
        Env1 = Env0
    ;   '$clpr_var'(Vid),
        Env1 = [V-Vid|Env0]
    ).
clpr_eval_ro(E, Env, Env, lin([], F)) :-
    number(E), !,
    F is float(E).
clpr_eval_ro(pi, Env, Env, lin([], F)) :- !,
    F is pi.
clpr_eval_ro(+A, Env0, Env1, Lin) :- !,
    clpr_eval_ro(A, Env0, Env1, Lin).
clpr_eval_ro(-A, Env0, Env1, LinNeg) :- !,
    clpr_eval_ro(A, Env0, Env1, Lin),
    clpr_lin_neg(Lin, LinNeg).
clpr_eval_ro(A + B, Env0, Env2, Lin) :- !,
    clpr_eval_ro(A, Env0, Env1, LinA),
    clpr_eval_ro(B, Env1, Env2, LinB),
    clpr_lin_add(LinA, LinB, Lin).
clpr_eval_ro(A - B, Env0, Env2, Lin) :- !,
    clpr_eval_ro(A, Env0, Env1, LinA),
    clpr_eval_ro(B, Env1, Env2, LinB),
    clpr_lin_sub(LinA, LinB, Lin).
clpr_eval_ro(A * B, Env0, Env2, Lin) :- !,
    clpr_eval_ro(A, Env0, Env1, LinA),
    clpr_eval_ro(B, Env1, Env2, LinB),
    (   LinA = lin([], C1) ->
        clpr_lin_scale(C1, LinB, Lin)
    ;   LinB = lin([], C2) ->
        clpr_lin_scale(C2, LinA, Lin)
    ;   throw(error(type_error(linear_expression, A * B), clpr))
    ).
clpr_eval_ro(A / B, Env0, Env2, Lin) :- !,
    clpr_eval_ro(A, Env0, Env1, LinA),
    clpr_eval_ro(B, Env1, Env2, LinB),
    (   LinB = lin([], C2) ->
        (   clpr_is_zero(C2) ->
            throw(error(evaluation_error(zero_divisor), clpr))
        ;   Inv is 1.0 / C2,
            clpr_lin_scale(Inv, LinA, Lin)
        )
    ;   throw(error(type_error(linear_expression, A / B), clpr))
    ).
clpr_eval_ro(A ^ B, Env0, Env2, lin([], Res)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C1)),
    clpr_eval_ro(B, Env1, Env2, lin([], C2)),
    Res is C1 ** C2.
clpr_eval_ro(A ** B, Env0, Env2, lin([], Res)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C1)),
    clpr_eval_ro(B, Env1, Env2, lin([], C2)),
    Res is C1 ** C2.
clpr_eval_ro(pow(A, B), Env0, Env2, lin([], Res)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C1)),
    clpr_eval_ro(B, Env1, Env2, lin([], C2)),
    Res is C1 ** C2.
clpr_eval_ro(abs(A), Env0, Env1, lin([], AbsC)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    AbsC is abs(C).
clpr_eval_ro(min(A, B), Env0, Env2, lin([], M)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C1)),
    clpr_eval_ro(B, Env1, Env2, lin([], C2)),
    M is min(C1, C2).
clpr_eval_ro(max(A, B), Env0, Env2, lin([], M)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C1)),
    clpr_eval_ro(B, Env1, Env2, lin([], C2)),
    M is max(C1, C2).
clpr_eval_ro(sin(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is sin(C).
clpr_eval_ro(cos(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is cos(C).
clpr_eval_ro(tan(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is tan(C).
clpr_eval_ro(exp(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is exp(C).
clpr_eval_ro(log(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is log(C).
clpr_eval_ro(sqrt(A), Env0, Env1, lin([], R)) :- !,
    clpr_eval_ro(A, Env0, Env1, lin([], C)),
    R is sqrt(C).
clpr_eval_ro(Bad, _, _, _) :-
    throw(error(type_error(clpr_expression, Bad), clpr)).

%% ---- Suspended non-linear constraints ----

clpr_post_nl_mul(X, Y, Z) :-
    (   number(X) ->
        clpr_post(Z = X * Y)
    ;   number(Y) ->
        clpr_post(Z = Y * X)
    ;   X == Y, number(Z), clpr_is_zero(Z) ->
        clpr_post(X = 0.0)
    ;   clpr_link_peers([X, Y, Z]),
        clpr_suspend_on_vars([X, Y], nl_mul(X, Y, Z))
    ).

clpr_post_nl_div(X, Y, Z) :-
    (   number(Y) ->
        (   clpr_is_zero(Y) ->
            fail
        ;   clpr_post(Z = X / Y)
        )
    ;   number(Z) ->
        clpr_post(X = Z * Y),
        clpr_post(Y =\= 0.0)
    ;   X == Y ->
        clpr_post(Z = 1.0),
        clpr_post(X =\= 0.0)
    ;   clpr_link_peers([X, Y, Z]),
        clpr_suspend_on_vars([Y, Z], nl_div(X, Y, Z))
    ).

clpr_post_nl_abs(X, Z) :-
    clpr_post((Z >= 0.0, Z >= X, Z >= -X)),
    clpr_check_nl_abs(X, Z).

clpr_check_nl_abs(X, Z) :-
    (   number(X) ->
        VAbs is abs(float(X)),
        clpr_post(Z = VAbs)
    ;   number(Z), clpr_is_zero(Z) ->
        clpr_post(X = 0.0)
    ;   entailed(X >= 0.0) ->
        clpr_post(Z = X)
    ;   entailed(X =< 0.0) ->
        clpr_post(Z = -X)
    ;   clpr_link_peers([X, Z]),
        clpr_suspend_on_vars([X, Z], nl_abs(X, Z))
    ).

clpr_post_nl_min(X, Y, Z) :-
    clpr_post((Z =< X, Z =< Y)),
    clpr_check_nl_min(X, Y, Z).

clpr_check_nl_min(X, Y, Z) :-
    (   X == Y ->
        clpr_post(Z = X)
    ;   number(X), number(Y) ->
        VM is min(float(X), float(Y)),
        clpr_post(Z = VM)
    ;   entailed(X =< Y) ->
        clpr_post(Z = X)
    ;   entailed(Y =< X) ->
        clpr_post(Z = Y)
    ;   clpr_link_peers([X, Y, Z]),
        clpr_suspend_on_vars([X, Y], nl_min(X, Y, Z))
    ).

clpr_post_nl_max(X, Y, Z) :-
    clpr_post((Z >= X, Z >= Y)),
    clpr_check_nl_max(X, Y, Z).

clpr_check_nl_max(X, Y, Z) :-
    (   X == Y ->
        clpr_post(Z = X)
    ;   number(X), number(Y) ->
        VM is max(float(X), float(Y)),
        clpr_post(Z = VM)
    ;   entailed(X >= Y) ->
        clpr_post(Z = X)
    ;   entailed(Y >= X) ->
        clpr_post(Z = Y)
    ;   clpr_link_peers([X, Y, Z]),
        clpr_suspend_on_vars([X, Y], nl_max(X, Y, Z))
    ).

clpr_post_nl_pow(X, Y, Z) :-
    (   number(Y), clpr_is_zero(Y) ->
        clpr_post(Z = 1.0)
    ;   number(Y), clpr_is_one(Y) ->
        clpr_post(Z = X)
    ;   number(X), number(Y) ->
        VRes is float(X) ** float(Y),
        clpr_post(Z = VRes)
    ;   clpr_link_peers([X, Y, Z]),
        clpr_suspend_on_vars([X, Y], nl_pow(X, Y, Z))
    ).

clpr_post_nl_unary(Fn, X, Z) :-
    clpr_unary_bounds(Fn, X, Z),
    clpr_check_nl_unary(Fn, X, Z).

clpr_unary_bounds(sin, _, Z) :- !,
    clpr_post((Z >= -1.0, Z =< 1.0)).
clpr_unary_bounds(cos, _, Z) :- !,
    clpr_post((Z >= -1.0, Z =< 1.0)).
clpr_unary_bounds(exp, _, Z) :- !,
    clpr_post(Z > 0.0).
clpr_unary_bounds(log, X, _) :- !,
    clpr_post(X > 0.0).
clpr_unary_bounds(sqrt, X, Z) :- !,
    clpr_post((X >= 0.0, Z >= 0.0)).
clpr_unary_bounds(_, _, _).

clpr_check_nl_unary(Fn, X, Z) :-
    (   number(X) ->
        clpr_apply_unary(Fn, float(X), Val),
        clpr_post(Z = Val)
    ;   clpr_link_peers([X, Z]),
        clpr_suspend_on_vars([X], nl_unary(Fn, X, Z))
    ).

clpr_wake_nonlins([]).
clpr_wake_nonlins([G|Gs]) :-
    clpr_wake_one_nl(G),
    clpr_wake_nonlins(Gs).

clpr_wake_one_nl(nl_mul(X, Y, Z)) :- !,
    clpr_post_nl_mul(X, Y, Z).
clpr_wake_one_nl(nl_div(X, Y, Z)) :- !,
    clpr_post_nl_div(X, Y, Z).
clpr_wake_one_nl(nl_abs(X, Z)) :- !,
    clpr_check_nl_abs(X, Z).
clpr_wake_one_nl(nl_min(X, Y, Z)) :- !,
    clpr_check_nl_min(X, Y, Z).
clpr_wake_one_nl(nl_max(X, Y, Z)) :- !,
    clpr_check_nl_max(X, Y, Z).
clpr_wake_one_nl(nl_pow(X, Y, Z)) :- !,
    clpr_post_nl_pow(X, Y, Z).
clpr_wake_one_nl(nl_unary(Fn, X, Z)) :- !,
    clpr_check_nl_unary(Fn, X, Z).
clpr_wake_one_nl(nl_neq(A, B)) :- !,
    clpr_post_neq(A, B).

%% ---- Attributed variable hooks ----

attr_unify_hook(clpr_var(Vid, Peers, NonLin), Val) :-
    (   number(Val) ->
        FVal is float(Val),
        '$clpr_add'([Vid-(-1.0)], FVal, '='),
        clpr_wake_nonlins(NonLin),
        clpr_sync_component(Peers)
    ;   var(Val) ->
        (   get_attr(Val, clpr, clpr_var(Vid2, Peers2, NonLin2)) ->
            clpr_merge_vars(Peers, Peers2, MergedPeers),
            clpr_merge_nonlins(NonLin, NonLin2, MergedNL),
            put_attr(Val, clpr, clpr_var(Vid2, MergedPeers, MergedNL)),
            '$clpr_add'([Vid-1.0, Vid2-(-1.0)], 0.0, '='),
            clpr_wake_nonlins(MergedNL),
            clpr_sync_component([Val|MergedPeers])
        ;   put_attr(Val, clpr, clpr_var(Vid, Peers, NonLin))
        )
    ;   fail
    ).

attribute_goals(V) -->
    { var(V),
      get_attr(V, clpr, _), !,
      clpr_collect_component([V], [], CompVars),
      clpr_collect_comp_info(CompVars, VidMap, NonLins),
      clpr_clear_attrs(CompVars),
      clpr_collect_keep_vids(VidMap, KeepVids),
      (   KeepVids == [] ->
          ProjCs = []
      ;   '$clpr_project'(KeepVids, ProjLins),
          clpr_format_projected_list(ProjLins, VidMap, ProjCs)
      ),
      clpr_format_nonlins_direct(NonLins, NLCs),
      clpr_append(ProjCs, NLCs, AllCs) },
    clpr_emit_curly(AllCs).
attribute_goals(_) --> [].

clpr_emit_curly([]) --> [].
clpr_emit_curly([C|Cs]) -->
    { clpr_list_to_conj([C|Cs], Conj) },
    [{Conj}].

clpr_list_to_conj([C], C) :- !.
clpr_list_to_conj([C|Cs], (C, Rest)) :-
    clpr_list_to_conj(Cs, Rest).

%% ---- Fixed-value propagation and component traversal ----

clpr_ensure_var(V, Vid) :-
    (   get_attr(V, clpr, clpr_var(Vid0, _, _)) ->
        Vid = Vid0
    ;   '$clpr_var'(Vid),
        put_attr(V, clpr, clpr_var(Vid, [], []))
    ).

clpr_link_peers(Vars) :-
    clpr_filter_attvars(Vars, AttVars),
    clpr_link_peers_each(AttVars, AttVars).

clpr_filter_attvars([], []).
clpr_filter_attvars([V|Vs], Out) :-
    (   var(V), get_attr(V, clpr, _) ->
        Out = [V|Out1]
    ;   Out = Out1
    ),
    clpr_filter_attvars(Vs, Out1).

clpr_link_peers_each([], _).
clpr_link_peers_each([V|Vs], All) :-
    (   var(V), get_attr(V, clpr, clpr_var(Vid, Peers, NL)) ->
        clpr_add_peers_except(All, V, Peers, Peers1),
        put_attr(V, clpr, clpr_var(Vid, Peers1, NL))
    ;   true
    ),
    clpr_link_peers_each(Vs, All).

clpr_add_peers_except([], _, Ps, Ps).
clpr_add_peers_except([U|Us], Self, Ps0, Ps2) :-
    (   U == Self ->
        Ps1 = Ps0
    ;   clpr_member_eq(U, Ps0) ->
        Ps1 = Ps0
    ;   Ps1 = [U|Ps0]
    ),
    clpr_add_peers_except(Us, Self, Ps1, Ps2).

clpr_suspend_on_vars([], _).
clpr_suspend_on_vars([V|Vs], NLGoal) :-
    (   var(V) ->
        clpr_ensure_var(V, _),
        get_attr(V, clpr, clpr_var(Vid, Peers, NLs)),
        (   clpr_member_variant(NLGoal, NLs) ->
            true
        ;   put_attr(V, clpr, clpr_var(Vid, Peers, [NLGoal|NLs]))
        )
    ;   true
    ),
    clpr_suspend_on_vars(Vs, NLGoal).

clpr_unsuspend_on_vars([], _).
clpr_unsuspend_on_vars([V|Vs], NLGoal) :-
    (   var(V),
        get_attr(V, clpr, clpr_var(Vid, Peers, NLs)) ->
        clpr_remove_nl_variant(NLs, NLGoal, NLs1),
        put_attr(V, clpr, clpr_var(Vid, Peers, NLs1))
    ;   true
    ),
    clpr_unsuspend_on_vars(Vs, NLGoal).

clpr_remove_nl_variant([], _, []).
clpr_remove_nl_variant([H|T], Goal, Out) :-
    (   H == Goal ->
        clpr_remove_nl_variant(T, Goal, Out)
    ;   Out = [H|Out1],
        clpr_remove_nl_variant(T, Goal, Out1)
    ).

clpr_sync_component(Seeds) :-
    clpr_collect_component(Seeds, [], Comp),
    clpr_sync_check_list(Comp, [], Woken),
    clpr_wake_nonlins(Woken).

clpr_collect_component([], Visited, Visited).
clpr_collect_component([V|Queue], Visited, Out) :-
    (   var(V),
        get_attr(V, clpr, clpr_var(_, Peers, _)),
        \+ clpr_member_eq(V, Visited) ->
        clpr_append(Peers, Queue, Queue1),
        clpr_collect_component(Queue1, [V|Visited], Out)
    ;   clpr_collect_component(Queue, Visited, Out)
    ).

clpr_sync_check_list([], Woken, Woken).
clpr_sync_check_list([V|Vs], Woken0, Woken2) :-
    (   var(V),
        get_attr(V, clpr, clpr_var(Vid, _, NLs)) ->
        (   '$clpr_fixed'(Vid, FixedVal) ->
            del_attr(V, clpr),
            V = FixedVal,
            clpr_merge_nonlins(NLs, Woken0, Woken1)
        ;   clpr_collect_neqs(NLs, Woken0, Woken1)
        ),
        clpr_sync_check_list(Vs, Woken1, Woken2)
    ;   clpr_sync_check_list(Vs, Woken0, Woken2)
    ).

clpr_collect_neqs([], Acc, Acc).
clpr_collect_neqs([G|Gs], Acc0, Acc2) :-
    (   G = nl_neq(_, _),
        \+ clpr_member_variant(G, Acc0) ->
        Acc1 = [G|Acc0]
    ;   Acc1 = Acc0
    ),
    clpr_collect_neqs(Gs, Acc1, Acc2).

%% ---- Vertex extraction for inf/4, sup/4 and bb_inf/5 ----

clpr_extract_vertex(Terms, Const, OptVal, Strict, Vector, Vertex) :-
    (   Strict == false ->
        CAdj is Const - OptVal,
        '$clpr_add'(Terms, CAdj, '=')
    ;   true
    ),
    clpr_extract_vec_vals(Vector, Strict, Vertex).

clpr_extract_vec_vals([], _, []).
clpr_extract_vec_vals([V|Vs], Strict, [Val|Vals]) :-
    clpr_extract_one_val(V, Strict, Val),
    clpr_extract_vec_vals(Vs, Strict, Vals).

clpr_extract_one_val(V, _, Val) :-
    number(V), !,
    Val is float(V).
clpr_extract_one_val(V, Strict, Val) :-
    var(V),
    get_attr(V, clpr, clpr_var(Vid, _, _)), !,
    (   '$clpr_fixed'(Vid, R) ->
        Val = R
    ;   '$clpr_inf'([Vid-1.0], 0.0, optimal(Lo, StrLo)) ->
        (   StrLo == false ->
            '$clpr_add'([Vid-(-1.0)], Lo, '='),
            Val = Lo
        ;   Strict == true ->
            Val = Lo
        ;   '$clpr_sup'([Vid-1.0], 0.0, optimal(Hi, StrHi)) ->
            (   StrHi == false ->
                '$clpr_add'([Vid-(-1.0)], Hi, '='),
                Val = Hi
            ;   Mid is (Lo + Hi) * 0.5,
                '$clpr_add'([Vid-(-1.0)], Mid, '='),
                Val = Mid
            )
        ;   Pick is Lo + 1.0,
            '$clpr_add'([Vid-(-1.0)], Pick, '='),
            Val = Pick
        )
    ;   '$clpr_sup'([Vid-1.0], 0.0, optimal(Hi, StrHi)) ->
        (   StrHi == false ->
            '$clpr_add'([Vid-(-1.0)], Hi, '='),
            Val = Hi
        ;   Strict == true ->
            Val = Hi
        ;   Pick is Hi - 1.0,
            '$clpr_add'([Vid-(-1.0)], Pick, '='),
            Val = Pick
        )
    ;   '$clpr_add'([Vid-1.0], 0.0, '='),
        Val = 0.0
    ).
clpr_extract_one_val(_, _, 0.0).

clpr_prepare_bb_ints([], _, [], []).
clpr_prepare_bb_ints([X|Xs], Env, [Spec|Specs], Vids) :-
    (   integer(X) ->
        Spec = const(X),
        clpr_prepare_bb_ints(Xs, Env, Specs, Vids)
    ;   var(X) ->
        (   get_attr(X, clpr, clpr_var(Vid, _, _)) ->
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpr_prepare_bb_ints(Xs, Env, Specs, Vids1)
        ;   clpr_assoc_var(Env, X, Vid) ->
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpr_prepare_bb_ints(Xs, Env, Specs, Vids1)
        ;   '$clpr_var'(Vid),
            Spec = var_vid(Vid),
            Vids = [Vid|Vids1],
            clpr_prepare_bb_ints(Xs, [X-Vid|Env], Specs, Vids1)
        )
    ;   throw(error(type_error(integer, X), bb_inf/5))
    ).

clpr_assemble_bb_vertex([], _, []).
clpr_assemble_bb_vertex([const(N)|Specs], Assign, [N|Rest]) :-
    clpr_assemble_bb_vertex(Specs, Assign, Rest).
clpr_assemble_bb_vertex([var_vid(Vid)|Specs], Assign, [IntVal|Rest]) :-
    clpr_lookup_vid(Assign, Vid, Val),
    IntVal is round(Val),
    clpr_assemble_bb_vertex(Specs, Assign, Rest).

clpr_lookup_vid([V-Val|_], Vid, Val) :-
    V =:= Vid, !.
clpr_lookup_vid([_|Rest], Vid, Val) :-
    clpr_lookup_vid(Rest, Vid, Val).

%% ---- Projection formatting (dump/3 and attribute_goals//1) ----

clpr_build_dump_map([], [], VidMap, VidMap, VarMap, VarMap, DupEqs, DupEqs) :- !.
clpr_build_dump_map([V|Vs], [NV|NVs], VidMap0, VidMapOut, VarMap0, VarMapOut, Dups0, DupsOut) :- !,
    (   var(V) ->
        true
    ;   throw(error(uninstantiation_error(V), dump/3))
    ),
    (   clpr_assoc_var(VarMap0, V, PrevNV) ->
        VidMap1 = VidMap0,
        VarMap1 = VarMap0,
        Dups1 = [NV = PrevNV|Dups0]
    ;   VarMap1 = [V-NV|VarMap0],
        Dups1 = Dups0,
        (   get_attr(V, clpr, clpr_var(Vid, _, _)) ->
            VidMap1 = [Vid-NV|VidMap0]
        ;   VidMap1 = VidMap0
        )
    ),
    clpr_build_dump_map(Vs, NVs, VidMap1, VidMapOut, VarMap1, VarMapOut, Dups1, DupsOut).
clpr_build_dump_map(A, B, _, _, _, _, _, _) :-
    throw(error(domain_error(same_length_lists, A-B), dump/3)).

clpr_collect_keep_vids([], []).
clpr_collect_keep_vids([Vid-_|Rest], [Vid|Vids]) :-
    clpr_collect_keep_vids(Rest, Vids).

clpr_format_projected_list([], _, []).
clpr_format_projected_list([lin(Terms, Const, Rel)|Rest], VidMap, [C|Cs]) :-
    clpr_format_projected_one(Terms, Const, Rel, VidMap, C),
    clpr_format_projected_list(Rest, VidMap, Cs).

clpr_format_projected_one([], Const, Rel, _, C) :- !,
    clpr_make_rel_term(Rel, Const, 0.0, C).
clpr_format_projected_one(Terms, Const, Rel, VidMap, C) :-
    RhsVal0 is -Const,
    (   clpr_is_zero(RhsVal0) ->
        RhsVal = 0.0
    ;   RhsVal = RhsVal0
    ),
    clpr_build_sum_expr(Terms, VidMap, LhsExpr),
    clpr_make_rel_term(Rel, LhsExpr, RhsVal, C).

clpr_build_sum_expr([Vid-Coeff], VidMap, Expr) :- !,
    clpr_lookup_vid(VidMap, Vid, VarName),
    clpr_format_scaled_var(Coeff, VarName, Expr).
clpr_build_sum_expr([Vid-Coeff|Rest], VidMap, Expr) :-
    clpr_lookup_vid(VidMap, Vid, VarName),
    clpr_format_scaled_var(Coeff, VarName, First),
    clpr_build_sum_rest(Rest, VidMap, First, Expr).

clpr_build_sum_rest([], _, Acc, Acc).
clpr_build_sum_rest([Vid-Coeff|Rest], VidMap, Acc, Expr) :-
    clpr_lookup_vid(VidMap, Vid, VarName),
    (   Coeff < 0.0 ->
        PosC is -Coeff,
        clpr_format_scaled_var(PosC, VarName, Term),
        Acc1 = (Acc - Term)
    ;   clpr_format_scaled_var(Coeff, VarName, Term),
        Acc1 = (Acc + Term)
    ),
    clpr_build_sum_rest(Rest, VidMap, Acc1, Expr).

clpr_format_scaled_var(Coeff, VarName, Expr) :-
    (   clpr_is_one(Coeff) ->
        Expr = VarName
    ;   clpr_is_neg_one(Coeff) ->
        Expr = (-VarName)
    ;   Expr = (Coeff * VarName)
    ).

clpr_make_rel_term('=', L, R, (L = R)) :- !.
clpr_make_rel_term('=<', L, R, (L =< R)) :- !.
clpr_make_rel_term('<', L, R, (L < R)) :- !.
clpr_make_rel_term('>=', L, R, (L >= R)) :- !.
clpr_make_rel_term('>', L, R, (L > R)).

clpr_collect_comp_info([], [], []).
clpr_collect_comp_info([V|Vs], [Vid-V|VidMap], AllNL) :-
    get_attr(V, clpr, clpr_var(Vid, _, NLs)), !,
    clpr_collect_comp_info(Vs, VidMap, RestNL),
    clpr_merge_nonlins(NLs, RestNL, AllNL).
clpr_collect_comp_info([_|Vs], VidMap, AllNL) :-
    clpr_collect_comp_info(Vs, VidMap, AllNL).

clpr_clear_attrs([]).
clpr_clear_attrs([V|Vs]) :-
    (   var(V) -> del_attr(V, clpr) ; true ),
    clpr_clear_attrs(Vs).

clpr_collect_dump_nonlins(Target, VarMap, Cs) :-
    clpr_gather_target_nonlins(Target, [], NLs),
    clpr_format_nonlins_mapped(NLs, VarMap, Cs).

clpr_gather_target_nonlins([], Acc, Acc).
clpr_gather_target_nonlins([V|Vs], Acc0, Acc2) :-
    (   var(V), get_attr(V, clpr, clpr_var(_, _, NLs)) ->
        clpr_merge_nonlins(NLs, Acc0, Acc1)
    ;   Acc1 = Acc0
    ),
    clpr_gather_target_nonlins(Vs, Acc1, Acc2).

clpr_format_nonlins_mapped([], _, []).
clpr_format_nonlins_mapped([NL|NLs], VarMap, Out) :-
    (   clpr_nl_to_term(NL, RawTerm),
        clpr_subst_term_vars(RawTerm, VarMap, MappedTerm) ->
        Out = [MappedTerm|Out1]
    ;   Out = Out1
    ),
    clpr_format_nonlins_mapped(NLs, VarMap, Out1).

clpr_format_nonlins_direct([], []).
clpr_format_nonlins_direct([NL|NLs], [Term|Terms]) :-
    clpr_nl_to_term(NL, Term),
    clpr_format_nonlins_direct(NLs, Terms).

clpr_nl_to_term(nl_mul(X, Y, Z), (Z = X * Y)).
clpr_nl_to_term(nl_div(X, Y, Z), (Z = X / Y)).
clpr_nl_to_term(nl_abs(X, Z), (Z = abs(X))).
clpr_nl_to_term(nl_min(X, Y, Z), (Z = min(X, Y))).
clpr_nl_to_term(nl_max(X, Y, Z), (Z = max(X, Y))).
clpr_nl_to_term(nl_pow(X, Y, Z), (Z = pow(X, Y))).
clpr_nl_to_term(nl_unary(Fn, X, Z), (Z = Call)) :-
    Call =.. [Fn, X].
clpr_nl_to_term(nl_neq(A, B), (A =\= B)).

clpr_subst_term_vars(T, VarMap, Out) :-
    var(T), !,
    clpr_assoc_var(VarMap, T, Out).
clpr_subst_term_vars(T, _, T) :-
    atomic(T), !.
clpr_subst_term_vars(T, VarMap, Out) :-
    T =.. [F|Args],
    clpr_subst_term_list(Args, VarMap, MArgs),
    Out =.. [F|MArgs].

clpr_subst_term_list([], _, []).
clpr_subst_term_list([A|As], VarMap, [MA|MAs]) :-
    clpr_subst_term_vars(A, VarMap, MA),
    clpr_subst_term_list(As, VarMap, MAs).

%% ---- Float tolerance & sparse linear form algebra ----

clpr_is_zero(X) :-
    abs(X) =< 1.0e-10.

clpr_is_one(X) :-
    abs(X - 1.0) =< 1.0e-10.

clpr_is_neg_one(X) :-
    abs(X + 1.0) =< 1.0e-10.

clpr_lin_neg(lin(Terms, C), lin(NTerms, NC)) :-
    clpr_terms_neg(Terms, NTerms),
    NC is -C.

clpr_terms_neg([], []).
clpr_terms_neg([V-C|Rest], [V-NC|NRest]) :-
    NC is -C,
    clpr_terms_neg(Rest, NRest).

clpr_lin_scale(S, _, lin([], 0.0)) :-
    clpr_is_zero(S), !.
clpr_lin_scale(S, lin(Terms, C), lin(STerms, SC)) :-
    clpr_terms_scale(Terms, S, STerms),
    SC0 is S * C,
    (   clpr_is_zero(SC0) -> SC = 0.0 ; SC = SC0 ).

clpr_terms_scale([], _, []).
clpr_terms_scale([V-C|Rest], S, Out) :-
    SC is S * C,
    (   clpr_is_zero(SC) ->
        clpr_terms_scale(Rest, S, Out)
    ;   Out = [V-SC|Out1],
        clpr_terms_scale(Rest, S, Out1)
    ).

clpr_lin_add(lin(T1, C1), lin(T2, C2), lin(T, C)) :-
    clpr_terms_add(T1, T2, T),
    C0 is C1 + C2,
    (   clpr_is_zero(C0) -> C = 0.0 ; C = C0 ).

clpr_lin_sub(Lin1, Lin2, Out) :-
    clpr_lin_neg(Lin2, NegLin2),
    clpr_lin_add(Lin1, NegLin2, Out).

clpr_terms_add([], T2, T2) :- !.
clpr_terms_add(T1, [], T1) :- !.
clpr_terms_add([V1-C1|T1], [V2-C2|T2], Out) :-
    (   V1 =:= V2 ->
        C is C1 + C2,
        (   clpr_is_zero(C) ->
            clpr_terms_add(T1, T2, Out)
        ;   Out = [V1-C|Out1],
            clpr_terms_add(T1, T2, Out1)
        )
    ;   V1 < V2 ->
        Out = [V1-C1|Out1],
        clpr_terms_add(T1, [V2-C2|T2], Out1)
    ;   Out = [V2-C2|Out1],
        clpr_terms_add([V1-C1|T1], T2, Out1)
    ).

%% ---- Private list/set helpers ----

clpr_find_var_by_vid([V|_], Vid, V) :-
    var(V),
    get_attr(V, clpr, clpr_var(Vid0, _, _)),
    Vid0 =:= Vid, !.
clpr_find_var_by_vid([_|Vs], Vid, Var) :-
    clpr_find_var_by_vid(Vs, Vid, Var).

clpr_add_var_unique(V, Vs, Vs) :-
    clpr_member_eq(V, Vs), !.
clpr_add_var_unique(V, Vs, [V|Vs]).

clpr_member_eq(X, [H|_]) :-
    X == H, !.
clpr_member_eq(X, [_|T]) :-
    clpr_member_eq(X, T).

clpr_assoc_var([K-V|_], Key, V) :-
    K == Key, !.
clpr_assoc_var([_|Rest], Key, V) :-
    clpr_assoc_var(Rest, Key, V).

clpr_merge_vars([], Bs, Bs).
clpr_merge_vars([A|As], Bs, Out) :-
    (   clpr_member_eq(A, Bs) ->
        clpr_merge_vars(As, Bs, Out)
    ;   Out = [A|Out1],
        clpr_merge_vars(As, Bs, Out1)
    ).

clpr_member_variant(X, [H|_]) :-
    X == H, !.
clpr_member_variant(X, [_|T]) :-
    clpr_member_variant(X, T).

clpr_merge_nonlins([], Bs, Bs).
clpr_merge_nonlins([A|As], Bs, Out) :-
    (   clpr_member_variant(A, Bs) ->
        clpr_merge_nonlins(As, Bs, Out)
    ;   Out = [A|Out1],
        clpr_merge_nonlins(As, Bs, Out1)
    ).

clpr_append([], Ys, Ys).
clpr_append([X|Xs], Ys, [X|Zs]) :-
    clpr_append(Xs, Ys, Zs).

clpr_is_list(L) :-
    nonvar(L),
    (   L == [] -> true
    ;   L = [_|T], clpr_is_list(T)
    ).

clpr_check_list(L, Ctx) :-
    (   var(L) ->
        throw(error(instantiation_error, Ctx))
    ;   L == [] ->
        true
    ;   L = [_|T] ->
        clpr_check_list(T, Ctx)
    ;   throw(error(type_error(list, L), Ctx))
    ).
