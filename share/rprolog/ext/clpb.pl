%% CLP(B): Constraint Logic Programming over Boolean Variables
%% Backed by Rune's canonical ROBDD engine (`lib/bdd` via `$clpb_*` primitives).
%% SWI-Prolog 9.0.4 export and operator parity.

:- module(clpb, [
    op(300, fy, ~),
    op(500, yfx, #),
    sat/1,
    taut/2,
    labeling/1,
    random_labeling/2,
    sat_count/2,
    weighted_maximum/3
]).

:- op(300, fy, ~).
:- op(500, yfx, #).
:- dynamic '$clpb_wm_box'/2.

%% ---- Public CLP(B) interface ----

sat(Expr) :-
    clpb_compile_attach(Expr, ShadowExpr, [], FreeVarsRev),
    clpb_rev(FreeVarsRev, [], FreeVars),
    '$clpb_sat'(ShadowExpr, Units),
    clpb_record_goal(FreeVars, Expr),
    clpb_propagate_units(Units).

taut(Expr, T) :-
    clpb_compile_readonly(Expr, ShadowExpr, [], _, [], _),
    '$clpb_taut'(ShadowExpr, TVal),
    T = TVal.

labeling(Vs) :-
    clpb_check_list(Vs, labeling/1),
    clpb_label_list(Vs).

clpb_label_list([]).
clpb_label_list([V|Vs]) :-
    clpb_label_one(V),
    clpb_label_list(Vs).

clpb_label_one(V) :-
    var(V), !,
    (   sat((V =:= 0))
    ;   sat((V =:= 1))
    ).
clpb_label_one(0) :- !.
clpb_label_one(1) :- !.
clpb_label_one(V) :-
    throw(error(domain_error(clpb_variable, V), labeling/1)).

random_labeling(Seed, Vs) :-
    (   var(Seed) ->
        throw(error(instantiation_error, random_labeling/2))
    ;   integer(Seed) ->
        true
    ;   throw(error(type_error(integer, Seed), random_labeling/2))
    ),
    clpb_check_list(Vs, random_labeling/2),
    clpb_validate_label_vars(Vs, random_labeling/2),
    clpb_rand_step_list(Vs, Seed).

clpb_validate_label_vars([], _).
clpb_validate_label_vars([V|Vs], Ctx) :-
    (   var(V) -> true
    ;   V == 0 -> true
    ;   V == 1 -> true
    ;   throw(error(domain_error(clpb_variable, V), Ctx))
    ),
    clpb_validate_label_vars(Vs, Ctx).

clpb_rand_step_list([], _).
clpb_rand_step_list([V|Vs], Seed0) :-
    (   nonvar(V) ->
        clpb_rand_step_list(Vs, Seed0)
    ;   clpb_ensure_shadow(V, S),
        clpb_collect_unbound_shadows([V|Vs], [], RemShadows),
        '$clpb_sat_count'(RemShadows, (S =:= 0), C0),
        '$clpb_sat_count'(RemShadows, (S =:= 1), C1),
        Tot is C0 + C1,
        Tot > 0,
        clpb_rand_below(Tot, Seed0, R, Seed1),
        (   R < C0 ->
            sat((V =:= 0))
        ;   sat((V =:= 1))
        ),
        clpb_rand_step_list(Vs, Seed1)
    ).

clpb_collect_unbound_shadows([], Acc, Res) :-
    clpb_rev(Acc, [], Res).
clpb_collect_unbound_shadows([V|Vs], Acc, Res) :-
    (   var(V) ->
        clpb_ensure_shadow(V, S),
        (   clpb_member_eq(S, Acc) ->
            Acc1 = Acc
        ;   Acc1 = [S|Acc]
        )
    ;   Acc1 = Acc
    ),
    clpb_collect_unbound_shadows(Vs, Acc1, Res).

%% Deterministic uniform PRNG in 0..Bound-1 supporting arbitrary-precision Bound.
clpb_rand_below(Bound, Seed0, R, SeedOut) :-
    clpb_lcg_next(Seed0, Seed1, Word),
    (   Bound =< 18446744073709551616 ->
        R is Word mod Bound,
        SeedOut = Seed1
    ;   clpb_rand_wide(Bound, 18446744073709551616, Word, Seed1, Raw, SeedOut),
        R is Raw mod Bound
    ).

clpb_rand_wide(Bound, Span, Acc, Seed0, Raw, SeedOut) :-
    (   Span >= Bound ->
        Raw = Acc,
        SeedOut = Seed0
    ;   clpb_lcg_next(Seed0, Seed1, W),
        Acc1 is Acc * 18446744073709551616 + W,
        Span1 is Span * 18446744073709551616,
        clpb_rand_wide(Bound, Span1, Acc1, Seed1, Raw, SeedOut)
    ).

clpb_lcg_next(Seed0, Seed1, Word) :-
    S is Seed0 mod 18446744073709551616,
    Seed1 is (S * 6364136223846793005 + 1442695040888963407) mod 18446744073709551616,
    Word = Seed1.

sat_count(Expr, Count) :-
    clpb_compile_readonly(Expr, ShadowExpr, [], EnvOut, [], _FreeShadows),
    term_variables(Expr, AllVars),
    clpb_vars_to_shadows(AllVars, EnvOut, AllShadows),
    '$clpb_sat_count'(AllShadows, ShadowExpr, C),
    Count = C.

clpb_vars_to_shadows([], _, []).
clpb_vars_to_shadows([V|Vs], Env, [S|Ss]) :-
    (   clpb_env_lookup(Env, V, S0) ->
        S = S0
    ;   get_attr(V, clpb, clpb_var(S0, _)) ->
        S = S0
    ;   true
    ),
    clpb_vars_to_shadows(Vs, Env, Ss).

weighted_maximum(Weights, Vs, Maximum) :-
    clpb_check_list(Weights, weighted_maximum/3),
    clpb_check_list(Vs, weighted_maximum/3),
    clpb_split_weighted(Weights, Vs, 0, BaseW, UnboundWs, UnboundVs, UnboundShadows),
    (   UnboundVs == [] ->
        '$clpb_label_one'(_),
        Maximum = BaseW
    ;   clpb_weighted_max_probe(UnboundWs, UnboundShadows, Best, Vals),
        Total is BaseW + Best,
        Maximum = Total,
        clpb_bind_values(UnboundVs, Vals)
    ).

clpb_weighted_max_probe(UnboundWs, UnboundShadows, Best, Vals) :-
    (   '$clpb_weighted_max'(UnboundWs, UnboundShadows, B0),
        asserta('$clpb_wm_box'(B0, UnboundShadows)),
        fail
    ;   retract('$clpb_wm_box'(Best, Vals)), !
    ).

clpb_split_weighted([], [], BaseW, BaseW, [], [], []) :- !.
clpb_split_weighted([W|Ws], [V|Vs], Base0, BaseOut, UWs, UVs, USs) :- !,
    (   var(W) ->
        throw(error(instantiation_error, weighted_maximum/3))
    ;   integer(W) ->
        true
    ;   throw(error(type_error(integer, W), weighted_maximum/3))
    ),
    (   var(V) ->
        clpb_ensure_shadow(V, S),
        UWs = [W|UWs1],
        UVs = [V|UVs1],
        USs = [S|USs1],
        clpb_split_weighted(Ws, Vs, Base0, BaseOut, UWs1, UVs1, USs1)
    ;   V == 0 ->
        clpb_split_weighted(Ws, Vs, Base0, BaseOut, UWs, UVs, USs)
    ;   V == 1 ->
        Base1 is Base0 + W,
        clpb_split_weighted(Ws, Vs, Base1, BaseOut, UWs, UVs, USs)
    ;   throw(error(domain_error(clpb_variable, V), weighted_maximum/3))
    ).
clpb_split_weighted(Ws, Vs, _, _, _, _, _) :-
    throw(error(domain_error(same_length_lists, Ws-Vs), weighted_maximum/3)).

clpb_bind_values([], []).
clpb_bind_values([V|Vs], [Val|Vals]) :-
    V = Val,
    clpb_bind_values(Vs, Vals).

%% ---- Attributed variable hooks ----

attr_unify_hook(clpb_owner(_), _) :- !.
attr_unify_hook(clpb_var(Shadow, Exprs), Val) :-
    (   Val == 0 ->
        '$clpb_sat'((Shadow =:= 0), Units),
        clpb_transfer_exprs(Exprs),
        clpb_propagate_units(Units)
    ;   Val == 1 ->
        '$clpb_sat'((Shadow =:= 1), Units),
        clpb_transfer_exprs(Exprs),
        clpb_propagate_units(Units)
    ;   var(Val) ->
        (   get_attr(Val, clpb, clpb_var(Shadow2, Exprs2)) ->
            clpb_merge_exprs(Exprs, Exprs2, Merged),
            put_attr(Val, clpb, clpb_var(Shadow2, Merged)),
            '$clpb_sat'((Shadow =:= Shadow2), Units),
            clpb_propagate_units(Units)
        ;   put_attr(Val, clpb, clpb_var(Shadow, Exprs))
        )
    ;   fail
    ).

attribute_goals(V) -->
    { get_attr(V, clpb, Attr), !,
      del_attr(V, clpb) },
    clpb_emit_attr(Attr, V).
attribute_goals(_) --> [].

clpb_emit_attr(clpb_owner(_), _) --> !, [].
clpb_emit_attr(clpb_var(_Shadow, Exprs), V) -->
    clpb_emit_goals(Exprs, V).

clpb_emit_goals([], _V) -->
    [].
clpb_emit_goals([E|Es], _) -->
    [clpb:sat(E)],
    clpb_emit_goals_rest(Es).

clpb_emit_goals_rest([]) --> [].
clpb_emit_goals_rest([E|Es]) -->
    [clpb:sat(E)],
    clpb_emit_goals_rest(Es).

%% ---- Shadow variable management & unit propagation ----

clpb_ensure_shadow(V, Shadow) :-
    (   get_attr(V, clpb, clpb_var(S, _)) ->
        Shadow = S
    ;   put_attr(V, clpb, clpb_var(Shadow, [])),
        put_attr(Shadow, clpb, clpb_owner(V))
    ).

clpb_record_goal([], _).
clpb_record_goal([V|Vs], Expr) :-
    (   var(V),
        get_attr(V, clpb, clpb_var(S, Exprs)) ->
        (   clpb_member_eq(Expr, Exprs) ->
            true
        ;   put_attr(V, clpb, clpb_var(S, [Expr|Exprs]))
        )
    ;   clpb_record_goal(Vs, Expr)
    ).

clpb_transfer_exprs([]).
clpb_transfer_exprs([E|Es]) :-
    term_variables(E, Vs),
    clpb_record_goal(Vs, E),
    clpb_transfer_exprs(Es).

clpb_propagate_units([]).
clpb_propagate_units([S = Val|Rest]) :-
    (   var(S),
        get_attr(S, clpb, clpb_owner(U)) ->
        (   var(U) ->
            (   get_attr(U, clpb, clpb_var(_, Exprs)) ->
                del_attr(U, clpb),
                U = Val,
                clpb_transfer_exprs(Exprs)
            ;   U = Val
            )
        ;   U == Val
        )
    ;   true
    ),
    clpb_propagate_units(Rest).

%% ---- Boolean expression compiler (attach mode for sat/1) ----

clpb_compile_attach(Expr, ShadowExpr, VsIn, VsOut) :-
    clpb_compile_attach_env(Expr, [], ShadowExpr, VsIn, VsOut).

clpb_compile_attach_env(V, QuantEnv, S, VsIn, VsOut) :-
    var(V), !,
    (   clpb_env_lookup(QuantEnv, V, QS) ->
        S = QS,
        VsOut = VsIn
    ;   clpb_ensure_shadow(V, S),
        (   clpb_member_eq(V, VsIn) ->
            VsOut = VsIn
        ;   VsOut = [V|VsIn]
        )
    ).
clpb_compile_attach_env(0, _, 0, Vs, Vs) :- !.
clpb_compile_attach_env(1, _, 1, Vs, Vs) :- !.
clpb_compile_attach_env(v(E), Env, SE, Vs0, Vs1) :- !,
    clpb_compile_attach_env(E, Env, SE, Vs0, Vs1).
clpb_compile_attach_env(~E, Env, ~SE, Vs0, Vs1) :- !,
    clpb_compile_attach_env(E, Env, SE, Vs0, Vs1).
clpb_compile_attach_env(A * B, Env, SA * SB, Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env(A + B, Env, SA + SB, Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env(A # B, Env, SA # SB, Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A =:= B), Env, (SA =:= SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A =\= B), Env, (SA =\= SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A =< B), Env, (SA =< SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A < B), Env, (SA < SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A >= B), Env, (SA >= SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env((A > B), Env, (SA > SB), Vs0, Vs2) :- !,
    clpb_compile_attach_env(A, Env, SA, Vs0, Vs1),
    clpb_compile_attach_env(B, Env, SB, Vs1, Vs2).
clpb_compile_attach_env(*(Es), Env, *(SEs), Vs0, Vs1) :- !,
    clpb_check_list(Es, sat/1),
    clpb_compile_attach_list(Es, Env, SEs, Vs0, Vs1).
clpb_compile_attach_env(+(Es), Env, +(SEs), Vs0, Vs1) :- !,
    clpb_check_list(Es, sat/1),
    clpb_compile_attach_list(Es, Env, SEs, Vs0, Vs1).
clpb_compile_attach_env(card(Is, Es), Env, card(NormIs, SEs), Vs0, Vs1) :- !,
    clpb_check_list(Is, sat/1),
    clpb_check_list(Es, sat/1),
    clpb_list_length(Es, 0, Len),
    clpb_norm_card_ranges(Is, Len, NormIs),
    clpb_compile_attach_list(Es, Env, SEs, Vs0, Vs1).
clpb_compile_attach_env((QVars ^ Body), Env, (QShadows ^ SBody), Vs0, Vs1) :- !,
    clpb_bind_quant_vars(QVars, Env, Env1, QShadows),
    clpb_compile_attach_env(Body, Env1, SBody, Vs0, Vs1).
clpb_compile_attach_env(Expr, _, _, _, _) :-
    throw(error(domain_error(clpb_expr, Expr), sat/1)).

clpb_compile_attach_list([], _, [], Vs, Vs).
clpb_compile_attach_list([E|Es], Env, [SE|SEs], Vs0, Vs2) :-
    clpb_compile_attach_env(E, Env, SE, Vs0, Vs1),
    clpb_compile_attach_list(Es, Env, SEs, Vs1, Vs2).

%% ---- Boolean expression compiler (readonly mode for taut/2, sat_count/2) ----

clpb_compile_readonly(V, S, Env0, Env1, FVs0, FVs1) :-
    var(V), !,
    (   clpb_env_lookup(Env0, V, S0) ->
        S = S0,
        Env1 = Env0,
        FVs1 = FVs0
    ;   get_attr(V, clpb, clpb_var(S0, _)) ->
        S = S0,
        Env1 = [V-S0|Env0],
        (   clpb_member_eq(S0, FVs0) ->
            FVs1 = FVs0
        ;   FVs1 = [S0|FVs0]
        )
    ;   Env1 = [V-S|Env0],
        FVs1 = [S|FVs0]
    ).
clpb_compile_readonly(0, 0, Env, Env, FVs, FVs) :- !.
clpb_compile_readonly(1, 1, Env, Env, FVs, FVs) :- !.
clpb_compile_readonly(v(E), SE, Env0, Env1, FVs0, FVs1) :- !,
    clpb_compile_readonly(E, SE, Env0, Env1, FVs0, FVs1).
clpb_compile_readonly(~E, ~SE, Env0, Env1, FVs0, FVs1) :- !,
    clpb_compile_readonly(E, SE, Env0, Env1, FVs0, FVs1).
clpb_compile_readonly(A * B, SA * SB, Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly(A + B, SA + SB, Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly(A # B, SA # SB, Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A =:= B), (SA =:= SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A =\= B), (SA =\= SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A =< B), (SA =< SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A < B), (SA < SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A >= B), (SA >= SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly((A > B), (SA > SB), Env0, Env2, FVs0, FVs2) :- !,
    clpb_compile_readonly(A, SA, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly(B, SB, Env1, Env2, FVs1, FVs2).
clpb_compile_readonly(*(Es), *(SEs), Env0, Env1, FVs0, FVs1) :- !,
    clpb_check_list(Es, clpb/1),
    clpb_compile_readonly_list(Es, SEs, Env0, Env1, FVs0, FVs1).
clpb_compile_readonly(+(Es), +(SEs), Env0, Env1, FVs0, FVs1) :- !,
    clpb_check_list(Es, clpb/1),
    clpb_compile_readonly_list(Es, SEs, Env0, Env1, FVs0, FVs1).
clpb_compile_readonly(card(Is, Es), card(NormIs, SEs), Env0, Env1, FVs0, FVs1) :- !,
    clpb_check_list(Is, clpb/1),
    clpb_check_list(Es, clpb/1),
    clpb_list_length(Es, 0, Len),
    clpb_norm_card_ranges(Is, Len, NormIs),
    clpb_compile_readonly_list(Es, SEs, Env0, Env1, FVs0, FVs1).
clpb_compile_readonly((QVars ^ Body), (QShadows ^ SBody), Env0, EnvOut, FVs0, FVs1) :- !,
    clpb_bind_quant_vars(QVars, Env0, EnvInner, QShadows),
    clpb_compile_readonly(Body, SBody, EnvInner, EnvAfter, FVs0, FVs1),
    clpb_drop_quant_env(QVars, EnvAfter, EnvOut).
clpb_compile_readonly(Expr, _, _, _, _, _) :-
    throw(error(domain_error(clpb_expr, Expr), clpb/1)).

clpb_compile_readonly_list([], [], Env, Env, FVs, FVs).
clpb_compile_readonly_list([E|Es], [SE|SEs], Env0, Env2, FVs0, FVs2) :-
    clpb_compile_readonly(E, SE, Env0, Env1, FVs0, FVs1),
    clpb_compile_readonly_list(Es, SEs, Env1, Env2, FVs1, FVs2).

%% ---- Quantification and cardinality range normalization ----

clpb_bind_quant_vars(V, Env, [V-QS|Env], [QS]) :-
    var(V), !.
clpb_bind_quant_vars([], Env, Env, []) :- !.
clpb_bind_quant_vars([V|Vs], Env0, Env2, [QS|QSs]) :-
    var(V), !,
    clpb_bind_quant_vars(Vs, [V-QS|Env0], Env2, QSs).
clpb_bind_quant_vars(Bad, _, _, _) :-
    throw(error(domain_error(clpb_variable, Bad), clpb/1)).

clpb_drop_quant_env(V, EnvIn, EnvOut) :-
    var(V), !,
    clpb_env_drop_first(EnvIn, V, EnvOut).
clpb_drop_quant_env([], Env, Env) :- !.
clpb_drop_quant_env([V|Vs], Env0, Env2) :- !,
    clpb_env_drop_first(Env0, V, Env1),
    clpb_drop_quant_env(Vs, Env1, Env2).

clpb_env_drop_first([], _, []).
clpb_env_drop_first([K-_|Rest], V, Rest) :-
    K == V, !.
clpb_env_drop_first([Pair|Rest], V, [Pair|Rest1]) :-
    clpb_env_drop_first(Rest, V, Rest1).

clpb_norm_card_ranges([], _, []).
clpb_norm_card_ranges([R|Rs], Len, [NR|NRs]) :-
    clpb_norm_card_range(R, Len, NR),
    clpb_norm_card_ranges(Rs, Len, NRs).

clpb_norm_card_range(Lo-Hi, Len, NLo-NHi) :- !,
    clpb_norm_card_bound(Lo, 0, Len, NLo),
    clpb_norm_card_bound(Hi, Len, Len, NHi).
clpb_norm_card_range(K, _, K) :-
    integer(K), !.
clpb_norm_card_range(Bad, _, _) :-
    throw(error(domain_error(clpb_card_range, Bad), clpb/1)).

clpb_norm_card_bound(inf, DefaultLo, _, DefaultLo) :- !.
clpb_norm_card_bound(sup, _, MaxLen, MaxLen) :- !.
clpb_norm_card_bound(N, _, _, N) :-
    integer(N), !.
clpb_norm_card_bound(Bad, _, _, _) :-
    throw(error(domain_error(clpb_card_range, Bad), clpb/1)).

%% ---- Private utility helpers (self-contained, zero external library deps) ----

clpb_env_lookup([K-V|_], Key, V) :-
    K == Key, !.
clpb_env_lookup([_|Rest], Key, V) :-
    clpb_env_lookup(Rest, Key, V).

clpb_member_eq(X, [H|_]) :-
    X == H, !.
clpb_member_eq(X, [_|T]) :-
    clpb_member_eq(X, T).

clpb_merge_exprs([], Bs, Bs).
clpb_merge_exprs([A|As], Bs, Out) :-
    (   clpb_member_eq(A, Bs) ->
        clpb_merge_exprs(As, Bs, Out)
    ;   Out = [A|Out1],
        clpb_merge_exprs(As, Bs, Out1)
    ).

clpb_rev([], Acc, Acc).
clpb_rev([H|T], Acc, Res) :-
    clpb_rev(T, [H|Acc], Res).

clpb_list_length([], N, N).
clpb_list_length([_|T], N0, N) :-
    N1 is N0 + 1,
    clpb_list_length(T, N1, N).

clpb_check_list(L, Ctx) :-
    (   var(L) ->
        throw(error(instantiation_error, Ctx))
    ;   L == [] ->
        true
    ;   L = [_|T] ->
        clpb_check_list(T, Ctx)
    ;   throw(error(type_error(list, L), Ctx))
    ).
