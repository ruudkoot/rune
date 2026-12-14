:- use_module(dom_mod).
:- use_module(mod_lo).
:- use_module(mod_hi).

show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   atom(T) -> writeq(T)
    ;   number(T) -> write(T)
    ;   is_proper_list(T) -> write('['), show_list(T), write(']')
    ;   T =.. [F|Args],
        writeq(F), write('('), show_list(Args), write(')')
    ).

is_proper_list(X) :- var(X), !, fail.
is_proper_list([]).
is_proper_list([_|T]) :- is_proper_list(T).

show_list([]).
show_list([X]) :- !, show_c(X).
show_list([X|Xs]) :- show_c(X), write(','), show_list(Xs).

run_case(Tag, Goal) :-
    write(Tag), write(': '),
    catch(
        (   call(Goal)
        ->  true
        ;   write('FAIL')
        ),
        E,
        (write('ERR('), show_err(E), write(')'))
    ),
    nl.

show_err(error(Formal, _)) :- !, show_c(Formal).
show_err(Other) :- show_c(Other).

test_attvar_basic :-
    (\+ attvar(V), \+ attvar(1), \+ attvar(foo) -> B0 = ok ; B0 = bad),
    put_attr(V, m1, v1),
    (attvar(V) -> B1 = ok ; B1 = bad),
    get_attr(V, m1, G1),
    put_attr(V, m1, v1_new),
    get_attr(V, m1, G2),
    put_attr(V, m2, v2),
    get_attrs(V, Chain),
    del_attr(V, m1),
    (\+ get_attr(V, m1, _) -> Del1 = ok ; Del1 = bad),
    get_attr(V, m2, G3),
    del_attrs(V),
    (\+ attvar(V) -> B2 = ok ; B2 = bad),
    show_c(r(B0, B1, G1, G2, Chain, Del1, G3, B2)).

test_put_attrs :-
    put_attrs(V, att(a, 10, att(b, 20, []))),
    get_attr(V, a, GA),
    get_attr(V, b, GB),
    put_attrs(V, att(c, 30, [])),
    (\+ get_attr(V, a, _) -> Gone = ok ; Gone = bad),
    get_attr(V, c, GC),
    show_c(r(GA, GB, Gone, GC)).

test_backtrack_trail :-
    put_attr(V, bt, orig),
    (   put_attr(V, bt, overwritten),
        get_attr(V, bt, M1), M1 == overwritten,
        fail
    ;   get_attr(V, bt, AfterOv)
    ),
    (   del_attr(V, bt),
        \+ attvar(V),
        fail
    ;   get_attr(V, bt, AfterDel)
    ),
    (   del_attrs(V),
        \+ attvar(V),
        fail
    ;   get_attr(V, bt, AfterDelAll)
    ),
    (   put_attr(W, fresh_m, 123),
        fail
    ;   (\+ attvar(W) -> FreshUndo = ok ; FreshUndo = bad)
    ),
    show_c(r(AfterOv, AfterDel, AfterDelAll, FreshUndo)).

test_unify_hook_var_val :-
    domain(X, [10, 20, 30]),
    (\+ (X = 99) -> Rej = ok ; Rej = bad),
    (attvar(X), get_attr(X, dom_mod, DAfterRej) -> Still = DAfterRej ; Still = bad),
    X = 20,
    (\+ attvar(X) -> BoundNoAtt = ok ; BoundNoAtt = bad),
    show_c(r(Rej, Still, X, BoundNoAtt)).

test_unify_hook_var_var_same :-
    domain(A, [1, 2, 3]),
    domain(B, [2, 3, 4]),
    A = B,
    get_attr(A, dom_mod, Inter),
    (\+ (B = 4) -> Rej = ok ; Rej = bad),
    B = 3,
    % Singleton intersection triggers auto-binding
    domain(S1, [5, 6]),
    domain(S2, [6, 7]),
    S1 = S2,
    % Empty intersection fails cleanly and restores attributes
    domain(E1, [1, 2]),
    domain(E2, [3, 4]),
    (\+ (E1 = E2) -> EmptyFail = ok ; EmptyFail = bad),
    get_attr(E1, dom_mod, E1After),
    get_attr(E2, dom_mod, E2After),
    show_c(r(Inter, Rej, A, S1, S2, EmptyFail, E1After, E2After)).

test_unify_hook_var_var_multi_mod :-
    lo_bound(X, 3),
    hi_bound(Y, 5),
    X = Y,
    (\+ (X = 2) -> LoRej = ok ; LoRej = bad),
    (\+ (Y = 6) -> HiRej = ok ; HiRej = bad),
    X = 4,
    show_c(r(LoRej, HiRej, X, Y)).

test_copy_term3 :-
    domain(X, [a, b, c]),
    copy_term(p(X, X), p(C1, C2), Goals),
    (\+ attvar(C1), C1 == C2, C1 \== X -> CpyOk = ok ; CpyOk = bad),
    (   Goals = [dom_mod:domain(GV, GDom)], GV == C1
    ->  GOk = ok(GDom)
    ;   GOk = mismatch(Goals)
    ),
    show_c(r(CpyOk, GOk)).

test_project_attributes :-
    domain(Q, [1, 2]),
    domain(Aux, [3, 4]),
    project_attributes([Q], [Q, Aux]),
    (attvar(Q) -> QKept = ok ; QKept = bad),
    (\+ attvar(Aux) -> AuxDropped = ok ; AuxDropped = bad),
    show_c(r(QKept, AuxDropped)).

main :-
    run_case(attvar_basic, test_attvar_basic),
    run_case(put_attrs, test_put_attrs),
    run_case(backtrack_trail, test_backtrack_trail),
    run_case(unify_hook_var_val, test_unify_hook_var_val),
    run_case(unify_hook_var_var_same, test_unify_hook_var_var_same),
    run_case(unify_hook_var_var_multi_mod, test_unify_hook_var_var_multi_mod),
    run_case(copy_term3, test_copy_term3),
    run_case(project_attributes, test_project_attributes),
    halt.
