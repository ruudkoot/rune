% ISO/IEC 13211-2:2000 Modules Conformance Suite (--modules=iso default).

% ---- Module interfaces ----

:- module(m_base).
:- export(single_exp/1).
:- export([pub_val/1, get_privs/1, dyn_push/1, dyn_all/1, make_pair/2]).
:- op(500, xfx, m_arrow).
:- dynamic(m_state/1).
:- end_module(m_base).

:- module(m_mid).
:- reexport(m_base, [pub_val/1]).
:- export([mid_val/1]).
:- end_module(m_mid).

:- module(m_client).
:- import(m_mid, [pub_val/1, mid_val/1]).
:- import(m_base, [make_pair/2]).
:- export([client_run/2, client_op_term/1]).
:- end_module(m_client).

:- module(m_meta).
:- export([apply_goal/1, apply_with_arg/2]).
:- meta_predicate(apply_goal(0)).
:- meta_predicate(apply_with_arg(1, ?)).
:- end_module(m_meta).

:- module(m_caller).
:- import(m_meta, [apply_goal/1, apply_with_arg/2]).
:- export([test_meta_caller/2]).
:- end_module(m_caller).

:- module(m_even).
:- export([iso_even/1]).
:- import(m_odd, [iso_odd/1]).
:- end_module(m_even).

:- module(m_odd).
:- export([iso_odd/1]).
:- import(m_even, [iso_even/1]).
:- end_module(m_odd).

% ---- Module bodies ----

:- body(m_base).
secret_val(10).
secret_val(20).

single_exp(one).
pub_val(X) :- secret_val(X).

get_privs(Xs) :-
    findall(X, secret_val(X), Xs).

dyn_push(V) :-
    assertz(m_state(V)).

dyn_all(Xs) :-
    findall(V, m_state(V), Xs).

make_pair(A, B) :-
    A = (x m_arrow B).
:- end_body(m_base).

:- body(m_mid).
mid_val(Y) :-
    pub_val(X),
    Y is X + 1.
:- end_body(m_mid).

:- body(m_client).
client_run(P, M) :-
    pub_val(P),
    mid_val(M).

client_op_term(x m_arrow 99).
:- end_body(m_client).

:- body(m_meta).
secret_tag(from_meta_wrong).

apply_goal(G) :-
    call(G).

apply_with_arg(P, X) :-
    call(P, X).
:- end_body(m_meta).

:- body(m_caller).
secret_tag(from_caller_ok).
add_ten(X, Y) :- Y is X + 10.

test_meta_caller(T, Y) :-
    apply_goal(secret_tag(T)),
    apply_with_arg(add_ten(5), Y).
:- end_body(m_caller).

:- body(m_even).
iso_even(0).
iso_even(N) :-
    N > 0,
    N1 is N - 1,
    iso_odd(N1).
:- end_body(m_even).

:- body(m_odd).
iso_odd(N) :-
    N > 0,
    N1 is N - 1,
    iso_even(N1).
:- end_body(m_odd).

% ---- Top-level module `user` predicates ----

:- dynamic(user_dyn/1).
user_dyn(u1).

secret_val(user_wrong).
user_local(ok).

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

t_mod_interface :-
    m_base:single_exp(one).

t_mod_body :-
    findall(X, m_base:pub_val(X), [10, 20]).

t_mod_user :-
    user_local(ok),
    current_module(user).

t_mod_export :-
    m_base:single_exp(one),
    m_base:pub_val(10).

t_mod_import :-
    findall(P-M, m_client:client_run(P, M), Pairs),
    Pairs == [10-11, 10-21, 20-11, 20-21].

t_mod_reexport :-
    findall(X, m_mid:pub_val(X), [10, 20]).

t_mod_op_export :-
    m_client:client_op_term(T),
    T =.. [F, x, 99],
    F == m_arrow.

t_mod_meta_predicate :-
    m_caller:test_meta_caller(Tag, Y),
    Tag == from_caller_ok,
    Y == 15.

t_mod_qual_call :-
    m_base:pub_val(10),
    m_mid:mid_val(11).

t_mod_encapsulation_dyn :-
    G = m_base:secret_val(_),
    catch((call(G), Res = ok), E, Res = err(E)),
    Res = err(error(permission_error(_, _, _), _)).

t_mod_calling_context :-
    m_base:get_privs(Xs),
    Xs == [10, 20],
    findall(U, secret_val(U), [user_wrong]).

t_mod_dynamic_encap :-
    m_base:dyn_push(a),
    m_base:dyn_push(b),
    m_base:dyn_all(Xs),
    Xs == [a, b],
    findall(U, user_dyn(U), [u1]).

t_mod_current_module :-
    findall(M, current_module(M), Ms),
    member_chk(user, Ms),
    member_chk(m_base, Ms),
    member_chk(m_mid, Ms),
    member_chk(m_client, Ms),
    member_chk(m_meta, Ms),
    member_chk(m_even, Ms),
    member_chk(m_odd, Ms),
    catch(current_module(123), E, true),
    E = error(type_error(atom, 123), _).

t_mod_pred_property :-
    predicate_property(true, built_in),
    predicate_property(user_dyn(_), dynamic),
    predicate_property(user_local(_), static),
    predicate_property(m_base:pub_val(_), exported),
    predicate_property(m_meta:apply_goal(_), meta_predicate(_)).

t_mod_mutual :-
    m_even:iso_even(0),
    m_even:iso_even(6),
    \+ m_even:iso_even(5),
    m_odd:iso_odd(5),
    \+ m_odd:iso_odd(6).

member_chk(X, [X|_]) :- !.
member_chk(X, [_|T]) :- member_chk(X, T).

run_all :-
    iso_run('iso2.mod.interface', t_mod_interface),
    iso_run('iso2.mod.body', t_mod_body),
    iso_run('iso2.mod.user', t_mod_user),
    iso_run('iso2.mod.export', t_mod_export),
    iso_run('iso2.mod.import', t_mod_import),
    iso_run('iso2.mod.reexport', t_mod_reexport),
    iso_run('iso2.mod.op_export', t_mod_op_export),
    iso_run('iso2.mod.meta_predicate', t_mod_meta_predicate),
    iso_run('iso2.mod.qual_call', t_mod_qual_call),
    iso_run('iso2.mod.encapsulation.dyn', t_mod_encapsulation_dyn),
    iso_run('iso2.mod.calling_context', t_mod_calling_context),
    iso_run('iso2.mod.dynamic_encap', t_mod_dynamic_encap),
    iso_run('iso2.mod.current_module', t_mod_current_module),
    iso_run('iso2.mod.pred_property', t_mod_pred_property),
    iso_run('iso2.mod.mutual', t_mod_mutual).
