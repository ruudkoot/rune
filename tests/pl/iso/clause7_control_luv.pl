% ISO/IEC 13211-1 Clause 7 (Execution Model, Directives, Control, Cut Scoping,
% Catch/Throw, Logical Update View, Flags, and Error Classes) Conformance Suite.

:- dynamic(dyn_p/1).
:- dynamic(init_log/1).
:- dynamic(luv_a/1).
:- dynamic(luv_r/1).
:- dynamic(luv_ab/1).

:- discontiguous(dis_p/1).
:- multifile(mf_pred/1).

:- op(500, xfx, loves).

:- include('inc_helper.pl').
:- ensure_loaded('ens_helper.pl').
:- ensure_loaded('ens_helper.pl').
:- include('mf_part1.pl').
:- include('mf_part2.pl').

% Directive char_conversion + set_prolog_flag
:- char_conversion('$', 'z').
:- set_prolog_flag(char_conversion, on).
cc_dir_val($).
:- set_prolog_flag(char_conversion, off).
:- char_conversion('$', '$').

:- set_prolog_flag(double_quotes, chars).
dq_dir_chars("hi").
:- set_prolog_flag(double_quotes, codes).

:- initialization(assertz(init_log(first))).
:- initialization(assertz(init_log(second))).

% Discontiguous clauses interleaved with another predicate
dis_p(1).
other_between(x).
dis_p(2).
other_between(y).
dis_p(3).

% Operator directive test fact
dir_op_fact(alice loves bob).

% Clause order test
ord_p(first).
ord_p(second).
ord_p(third).

% Static predicate for permission error tests
static_p(1).
static_p(2).

% Dynamic predicate initial clauses
dyn_p(10).
dyn_p(20).

% ---- Test harness ----

iso_run(Id, Goal) :-
    catch(
        (   call(Goal)
        ->  write('PASS '), write(Id), nl
        ;   write('FAIL '), write(Id), write(' : goal failed'), nl
        ),
        Err,
        (   write('FAIL '), write(Id), write(' : unexpected error '),
            write_canonical(Err), nl
        )
    ).

iso_expect_error(Id, Goal, Pattern) :-
    catch(
        (   call(Goal)
        ->  write('FAIL '), write(Id), write(' : expected error but succeeded'), nl
        ;   write('FAIL '), write(Id), write(' : expected error but failed'), nl
        ),
        Err,
        (   Err = Pattern
        ->  write('PASS '), write(Id), nl
        ;   write('FAIL '), write(Id), write(' : wrong error '),
            write_canonical(Err), nl
        )
    ).

% ---- Standard Order of Terms & Unification (7.2 - 7.3) ----

alloc_churn(0, Acc, Acc) :- !.
alloc_churn(N, Acc, Out) :-
    N1 is N - 1,
    alloc_churn(N1, [f(N, g(N1, h(N)))|Acc], Out).

t_sot_order :-
    _ @< 1.0,
    1.0 @< 1,
    1 @< a,
    a @< f(1).

t_sot_compound :-
    z(1) @< a(1, 2),
    a(2) @< b(1),
    f(1, 2) @< f(1, 3),
    f(1, 2) @< f(2, 1).

t_sot_vars :-
    sort([V1, V2, V3, V4, V5], [A, B, C, D, E]),
    A @< B, B @< C, C @< D, D @< E,
    % Trigger substantial heap allocation / GC cycles
    alloc_churn(5000, [], _),
    alloc_churn(5000, [], _),
    A @< B, B @< C, C @< D, D @< E,
    sort([E, C, A, D, B], [A2, B2, C2, D2, E2]),
    A == A2, B == B2, C == C2, D == D2, E == E2.

t_sot_floats :-
    -100.5 @< -1.0,
    -1.0 @< 0.0,
    0.0 @< 1.0,
    -100 @< -1,
    -1 @< 0,
    0 @< 1,
    1 @< 100000000000000000000.

unify_mgu_helper(f(X, g(Y, X)), f(1, g(Y, 2)), X, Y).

t_unify_mgu :-
    unify_mgu_helper(f(A, g(B, 1)), f(1, g(2, C)), X, Y),
    A == 1, B == 2, C == 2, X == 1, Y == 2,
    % Unwind on failure
    \+ (U = f(V, 1), V = 2, U = f(3, 1)),
    var(U), var(V).

t_unify_cyclic :-
    set_prolog_flag(occurs_check, false),
    X = f(X),
    Y = f(Y),
    X = Y,
    X == Y.

t_unify_oc_true :-
    set_prolog_flag(occurs_check, true),
    catch(
        (   (   X = f(X)
            ->  Res = unified
            ;   Res = failed
            ),
            (   var(X) -> VarOk = yes ; VarOk = no )
        ),
        E,
        (set_prolog_flag(occurs_check, false), throw(E))
    ),
    set_prolog_flag(occurs_check, false),
    Res == failed,
    VarOk == yes.

t_unify_oc_error :-
    set_prolog_flag(occurs_check, error),
    catch(
        (   X = f(X),
            Res = no_error
        ),
        Err,
        Res = err(Err)
    ),
    set_prolog_flag(occurs_check, false),
    Res = err(error(representation_error(term), _)).

% ---- Directives & Database (7.4 - 7.5) ----

t_dir_dynamic :-
    assertz(dyn_p(30)),
    findall(X, dyn_p(X), [10, 20, 30]),
    findall(X, clause(dyn_p(X), true), [10, 20, 30]),
    retract(dyn_p(20)),
    findall(X, dyn_p(X), [10, 30]),
    abolish(dyn_p/1),
    \+ current_predicate(dyn_p/1).

t_dir_multifile :-
    findall(X, mf_pred(X), [from_part1_a, from_part1_b, from_part2_a, from_part2_b]).

t_dir_discontiguous :-
    findall(X, dis_p(X), [1, 2, 3]),
    findall(Y, other_between(Y), [x, y]).

t_dir_op_parse :-
    dir_op_fact(T),
    T == loves(alice, bob).

t_dir_op_runtime :-
    current_op(500, xfx, loves).

t_dir_char_conv :-
    cc_dir_val(V),
    V == z.

t_dir_initialization :-
    findall(X, init_log(X), [first, second]).

t_dir_include :-
    findall(X, included_fact(X), [inc_op(a, b), 42]).

t_dir_ensure_loaded :-
    findall(X, ensured_fact(X), [only_once]).

t_dir_set_prolog_flag :-
    dq_dir_chars(Cs),
    Cs == [h, i],
    current_prolog_flag(double_quotes, codes).

t_dir_clause_order :-
    findall(X, ord_p(X), [first, second, third]).

t_dir_static_perm :-
    catch((assertz(static_p(3)), R1 = ok), E1, R1 = err(E1)),
    catch((retract(static_p(1)), R2 = ok), E2, R2 = err(E2)),
    catch((retractall(static_p(_)), R3 = ok), E3, R3 = err(E3)),
    catch((abolish(static_p/1), R4 = ok), E4, R4 = err(E4)),
    catch((clause(static_p(_), _), R5 = ok), E5, R5 = err(E5)),
    R1 = err(error(permission_error(modify, static_procedure, _), _)),
    R2 = err(error(permission_error(modify, static_procedure, _), _)),
    R3 = err(error(permission_error(modify, static_procedure, _), _)),
    R4 = err(error(permission_error(modify, static_procedure, _), _)),
    R5 = err(error(permission_error(access, private_procedure, _), _)).

% Logical Update View (ISO 7.5.4)

t_luv_assert :-
    retractall(luv_a(_)),
    assertz(luv_a(1)),
    assertz(luv_a(2)),
    findall(X,
            (   luv_a(X),
                (   X == 1
                ->  assertz(luv_a(3)),
                    asserta(luv_a(0))
                ;   true
                )
            ),
            Active),
    findall(Y, luv_a(Y), After),
    Active == [1, 2],
    After == [0, 1, 2, 3].

t_luv_retract :-
    retractall(luv_r(_)),
    assertz(luv_r(1)),
    assertz(luv_r(2)),
    assertz(luv_r(3)),
    findall(X,
            (   luv_r(X),
                (   X == 1
                ->  retract(luv_r(2)),
                    retractall(luv_r(3))
                ;   true
                )
            ),
            Active),
    findall(Y, luv_r(Y), After),
    Active == [1, 2, 3],
    After == [1].

t_luv_abolish :-
    assertz(luv_ab(1)),
    assertz(luv_ab(2)),
    assertz(luv_ab(3)),
    findall(X,
            (   luv_ab(X),
                (   X == 1
                ->  abolish(luv_ab/1)
                ;   true
                )
            ),
            Active),
    Active == [1, 2, 3],
    \+ current_predicate(luv_ab/1).

% Unknown flag behavior (ISO 7.5.3)

t_db_unknown_error :-
    set_prolog_flag(unknown, error),
    G = nonexistent_iso_pred_xyz,
    catch(call(G), Err, true),
    Err = error(existence_error(procedure, _), _).

t_db_unknown_fail :-
    set_prolog_flag(unknown, fail),
    G = nonexistent_iso_pred_xyz,
    catch(
        (   call(G)
        ->  Res = succeeded
        ;   Res = failed
        ),
        E,
        (set_prolog_flag(unknown, error), throw(E))
    ),
    set_prolog_flag(unknown, error),
    Res == failed.

t_db_unknown_pi_culprit :-
    set_prolog_flag(unknown, error),
    G = nonexistent_iso_pred_abc(1, 2),
    catch(call(G), Err, true),
    Err = error(existence_error(procedure, nonexistent_iso_pred_abc/2), _).

% ---- Control Constructs & Cut Scoping (7.8) ----

t_ctrl_true :-
    findall(ok, true, [ok]).

t_ctrl_fail :-
    \+ fail.

t_ctrl_false :-
    \+ false.

% Helper predicates for cut scoping
cut_basic(a) :- !.
cut_basic(b).

cut_trans_disj(a) :- (fail ; !).
cut_trans_disj(b).

cut_trans_then(a) :- (true -> ! ; fail).
cut_trans_then(b).

cut_trans_else(a) :- (fail -> true ; !).
cut_trans_else(b).

cut_trans_nested(a) :- ((fail ; true), (fail -> fail ; (true, !))).
cut_trans_nested(b).

cut_opaque_call(a) :- call(!).
cut_opaque_call(b).

cut_opaque_not(a) :- \+ (!, fail).
cut_opaque_not(b).

cut_opaque_cond(a) :- ((true, !) -> true ; fail).
cut_opaque_cond(b).

cut_opaque_catch(a) :- catch(!, _, fail).
cut_opaque_catch(b).

cut_opaque_once(a) :- once(!).
cut_opaque_once(b).

cut_opaque_findall(a) :- findall(x, !, [x]).
cut_opaque_findall(b).

t_ctrl_call1_errors :-
    catch(call(_), E1, true),
    E1 = error(instantiation_error, _),
    catch(call(123), E2, true),
    E2 = error(type_error(callable, 123), _),
    findall(X, cut_opaque_call(X), [a, b]).

t_ctrl_call1_dynamic_builtins :-
    % Dynamic meta-call of direct ISO built-ins (ISO 7.8.3)
    G1 = atom_length(abc, 3), call(G1),
    G2 = char_code(a, 97), call(G2),
    G3 = catch(throw(boom), boom, true), call(G3),
    G4 = (X is 2 + 3), call(G4), X == 5,
    % Nondeterministic built-in via call/1
    G5 = atom_concat(A, B, ab),
    findall(A-B, call(G5), Pairs),
    Pairs == [''-ab, a-b, ab-''].

t_ctrl_cut :-
    findall(X, cut_basic(X), [a]).

t_ctrl_cut_transparent :-
    findall(X, cut_trans_disj(X), [a]),
    findall(X, cut_trans_then(X), [a]),
    findall(X, cut_trans_else(X), [a]),
    findall(X, cut_trans_nested(X), [a]).

t_ctrl_cut_opaque :-
    findall(X, cut_opaque_call(X), [a, b]),
    findall(X, cut_opaque_not(X), [a, b]),
    findall(X, cut_opaque_cond(X), [a, b]),
    findall(X, cut_opaque_catch(X), [a, b]),
    findall(X, cut_opaque_once(X), [a, b]),
    findall(X, cut_opaque_findall(X), [a, b]).

t_ctrl_conj :-
    findall(X-Y, ((X = 1 ; X = 2), (Y = a ; Y = b)), [1-a, 1-b, 2-a, 2-b]).

t_ctrl_disj :-
    findall(X, (X = 1 ; X = 2 ; X = 3), [1, 2, 3]).

t_ctrl_ifthen :-
    findall(X-Y, ((X = 1 ; X = 2) -> (Y = a ; Y = b)), [1-a, 1-b]),
    \+ (fail -> true).

t_ctrl_ifthenelse :-
    findall(X-Y, ((X = 1 ; X = 2) -> (Y = a ; Y = b) ; X = 9, Y = z), [1-a, 1-b]),
    findall(X, (fail -> X = 1 ; (X = 2 ; X = 3)), [2, 3]).

t_ctrl_catch_throw :-
    % Basic catch & unwind bindings
    catch((U = bound_before_throw, throw(my_ball(1))), my_ball(N), (var(U), N == 1)),
    % Nested catch: inner mismatch propagates to outer
    catch(
        catch(throw(outer_ball(99)), inner_ball(_), fail),
        outer_ball(V),
        V == 99
    ),
    % Normal completion without throw leaves catch deterministically/backtrackably intact
    findall(K, catch((K = 1 ; K = 2), _, K = 0), [1, 2]).

t_ctrl_throw_inst :-
    catch(throw(_), Err, true),
    Err = error(instantiation_error, _).

t_ctrl_throw_copy :-
    catch((X = hello, throw(msg(X))), msg(Y), (Y == hello, var(X))).

t_ctrl_goal_var :-
    G = (X = 42),
    G,
    X == 42,
    catch(U, E1, true),
    E1 = error(instantiation_error, _),
    Bad = 99,
    catch(Bad, E2, true),
    E2 = error(type_error(callable, 99), _).

% ---- Prolog Flags (7.11) ----

t_flag_bounded :-
    current_prolog_flag(bounded, false),
    \+ current_prolog_flag(max_integer, _),
    \+ current_prolog_flag(min_integer, _).

t_flag_int_rounding :-
    current_prolog_flag(integer_rounding_function, toward_zero).

t_flag_char_conv :-
    current_prolog_flag(char_conversion, off),
    set_prolog_flag(char_conversion, on),
    current_prolog_flag(char_conversion, on),
    set_prolog_flag(char_conversion, off),
    catch(set_prolog_flag(char_conversion, bogus), E, true),
    E = error(domain_error(flag_value, _), _).

t_flag_debug :-
    current_prolog_flag(debug, off),
    set_prolog_flag(debug, on),
    current_prolog_flag(debug, on),
    set_prolog_flag(debug, off),
    catch(set_prolog_flag(debug, bogus), E, true),
    E = error(domain_error(flag_value, _), _).

t_flag_max_arity :-
    current_prolog_flag(max_arity, unbounded),
    functor(Big, big_f, 70),
    functor(Big, big_f, 70).

t_flag_unknown :-
    current_prolog_flag(unknown, error),
    set_prolog_flag(unknown, fail),
    current_prolog_flag(unknown, fail),
    set_prolog_flag(unknown, warning),
    current_prolog_flag(unknown, warning),
    set_prolog_flag(unknown, error),
    catch(set_prolog_flag(unknown, bogus), E, true),
    E = error(domain_error(flag_value, _), _).

t_flag_double_quotes :-
    current_prolog_flag(double_quotes, codes),
    set_prolog_flag(double_quotes, chars),
    current_prolog_flag(double_quotes, chars),
    set_prolog_flag(double_quotes, atom),
    current_prolog_flag(double_quotes, atom),
    set_prolog_flag(double_quotes, codes),
    % Under --strict-iso, string must be rejected!
    catch(set_prolog_flag(double_quotes, string), E, true),
    E = error(domain_error(flag_value, _), _).

t_flag_char_escapes :-
    current_prolog_flag(character_escapes, true),
    set_prolog_flag(character_escapes, false),
    current_prolog_flag(character_escapes, false),
    set_prolog_flag(character_escapes, true).

t_flag_occurs_check :-
    current_prolog_flag(occurs_check, false),
    set_prolog_flag(occurs_check, true),
    current_prolog_flag(occurs_check, true),
    set_prolog_flag(occurs_check, error),
    current_prolog_flag(occurs_check, error),
    set_prolog_flag(occurs_check, false),
    catch(set_prolog_flag(occurs_check, bogus), E, true),
    E = error(domain_error(flag_value, _), _).

t_flag_readonly :-
    catch(set_prolog_flag(bounded, true), E1, true),
    E1 = error(permission_error(modify, flag, bounded), _),
    catch(set_prolog_flag(max_arity, 64), E2, true),
    E2 = error(permission_error(modify, flag, max_arity), _),
    catch(set_prolog_flag(integer_rounding_function, down), E3, true),
    E3 = error(permission_error(modify, flag, integer_rounding_function), _).

% ---- ISO Error Classes (7.12) ----

t_err_shape :-
    catch(_ is 1 // 0, E, true),
    functor(E, error, 2).

t_err_instantiation :-
    catch(_ is 1 + _, E, true),
    E = error(instantiation_error, _).

t_err_uninstantiation :-
    catch(open('/dev/null', read, already_bound), E, true),
    E = error(uninstantiation_error(already_bound), _).

t_err_type :-
    catch(atom_length(123, _), E, true),
    E = error(type_error(atom, 123), _).

t_err_domain :-
    catch(functor(_, a, -1), E, true),
    E = error(domain_error(not_less_than_zero, -1), _).

t_err_existence :-
    catch(open('/tmp/rprolog_iso_definitely_missing_999999.txt', read, _), E, true),
    E = error(existence_error(source_sink, _), _).

t_err_permission :-
    current_input(In),
    catch(put_code(In, 65), E, true),
    E = error(permission_error(output, stream, _), _).

t_err_representation :-
    catch(char_code(_, -1), E, true),
    E = error(representation_error(character_code), _).

t_err_evaluation :-
    catch(_ is 1 // 0, E, true),
    E = error(evaluation_error(zero_divisor), _).

t_err_syntax :-
    open('/tmp/rprolog_iso_syn_err_c7.tmp', write, Out),
    write(Out, 'a + .'), nl(Out),
    close(Out),
    open('/tmp/rprolog_iso_syn_err_c7.tmp', read, In),
    catch((read_term(In, _, []), R = ok), E, R = err(E)),
    close(In),
    R = err(error(syntax_error(_), _)).

% ---- Driver ----

run_all :-
    iso_run('iso1.exec.sot.order', t_sot_order),
    iso_run('iso1.exec.sot.compound', t_sot_compound),
    iso_run('iso1.exec.sot.vars', t_sot_vars),
    iso_run('iso1.exec.sot.floats', t_sot_floats),
    iso_run('iso1.exec.unify.mgu', t_unify_mgu),
    iso_run('iso1.exec.unify.cyclic', t_unify_cyclic),
    iso_run('iso1.exec.unify.oc_true', t_unify_oc_true),
    iso_run('iso1.exec.unify.oc_error', t_unify_oc_error),
    iso_run('iso1.dir.dynamic', t_dir_dynamic),
    iso_run('iso1.dir.multifile', t_dir_multifile),
    iso_run('iso1.dir.discontiguous', t_dir_discontiguous),
    iso_run('iso1.dir.op.parse', t_dir_op_parse),
    iso_run('iso1.dir.op.runtime', t_dir_op_runtime),
    iso_run('iso1.dir.char_conversion', t_dir_char_conv),
    iso_run('iso1.dir.initialization', t_dir_initialization),
    iso_run('iso1.dir.include', t_dir_include),
    iso_run('iso1.dir.ensure_loaded', t_dir_ensure_loaded),
    iso_run('iso1.dir.set_prolog_flag', t_dir_set_prolog_flag),
    iso_run('iso1.dir.clause_order', t_dir_clause_order),
    iso_run('iso1.dir.static_perm', t_dir_static_perm),
    iso_run('iso1.db.luv.assert', t_luv_assert),
    iso_run('iso1.db.luv.retract', t_luv_retract),
    iso_run('iso1.db.luv.abolish', t_luv_abolish),
    iso_run('iso1.db.unknown.error', t_db_unknown_error),
    iso_run('iso1.db.unknown.fail', t_db_unknown_fail),
    iso_run('iso1.db.unknown.pi_culprit', t_db_unknown_pi_culprit),
    iso_run('iso1.ctrl.true', t_ctrl_true),
    iso_run('iso1.ctrl.fail', t_ctrl_fail),
    iso_run('iso1.ctrl.false', t_ctrl_false),
    iso_run('iso1.ctrl.call1.errors', t_ctrl_call1_errors),
    iso_run('iso1.ctrl.call1.dynamic_builtins', t_ctrl_call1_dynamic_builtins),
    iso_run('iso1.ctrl.cut', t_ctrl_cut),
    iso_run('iso1.ctrl.cut.transparent', t_ctrl_cut_transparent),
    iso_run('iso1.ctrl.cut.opaque', t_ctrl_cut_opaque),
    iso_run('iso1.ctrl.conj', t_ctrl_conj),
    iso_run('iso1.ctrl.disj', t_ctrl_disj),
    iso_run('iso1.ctrl.ifthen', t_ctrl_ifthen),
    iso_run('iso1.ctrl.ifthenelse', t_ctrl_ifthenelse),
    iso_run('iso1.ctrl.catch_throw', t_ctrl_catch_throw),
    iso_run('iso1.ctrl.throw.inst', t_ctrl_throw_inst),
    iso_run('iso1.ctrl.throw.copy', t_ctrl_throw_copy),
    iso_run('iso1.ctrl.goal_var', t_ctrl_goal_var),
    iso_run('iso1.flag.bounded', t_flag_bounded),
    iso_run('iso1.flag.int_rounding', t_flag_int_rounding),
    iso_run('iso1.flag.char_conv', t_flag_char_conv),
    iso_run('iso1.flag.debug', t_flag_debug),
    iso_run('iso1.flag.max_arity', t_flag_max_arity),
    iso_run('iso1.flag.unknown', t_flag_unknown),
    iso_run('iso1.flag.double_quotes', t_flag_double_quotes),
    iso_run('iso1.flag.char_escapes', t_flag_char_escapes),
    iso_run('iso1.flag.occurs_check', t_flag_occurs_check),
    iso_run('iso1.flag.readonly', t_flag_readonly),
    iso_run('iso1.err.shape', t_err_shape),
    iso_run('iso1.err.instantiation', t_err_instantiation),
    iso_run('iso1.err.uninstantiation', t_err_uninstantiation),
    iso_run('iso1.err.type', t_err_type),
    iso_run('iso1.err.domain', t_err_domain),
    iso_run('iso1.err.existence', t_err_existence),
    iso_run('iso1.err.permission', t_err_permission),
    iso_run('iso1.err.representation', t_err_representation),
    iso_run('iso1.err.evaluation', t_err_evaluation),
    iso_run('iso1.err.syntax', t_err_syntax).
