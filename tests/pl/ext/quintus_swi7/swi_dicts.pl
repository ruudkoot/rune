show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   is_dict(T) ->
        dict_pairs(T, Tag, Ps),
        write('dict('), show_c(Tag), write(','), show_c(Ps), write(')')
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

test_literal_and_is_dict :-
    D = pt{x:10, y:20},
    D0 = empty{},
    (is_dict(D) -> A = y ; A = n),
    is_dict(D, Tag1),
    is_dict(D0, Tag0),
    (\+ is_dict(foo(1)) -> B = y ; B = n),
    (\+ is_dict(atom) -> C = y ; C = n),
    (\+ is_dict(_) -> E = y ; E = n),
    show_c(r(A, Tag1, Tag0, B, C, E)).

test_dict_create_pairs :-
    dict_create(D1, pt, [b-2, a-1, c-3]),
    dict_pairs(D1, T1, Ps1),
    dict_pairs(D2, rec, [k1-10, k2-20]),
    get_dict(k2, D2, V2),
    show_c(r(T1, Ps1, V2)).

test_get_dict_det :-
    D = pt{x:10, y:20},
    get_dict(x, D, VX),
    get_dict(y, D, VY),
    (\+ get_dict(z, D, _) -> Miss = ok ; Miss = bad),
    get_dict(x, D, Old, D2, 99),
    get_dict(x, D2, New),
    show_c(r(VX, VY, Miss, Old, New)).

test_get_dict_nondet :-
    D = pt{b:2, a:1},
    findall(p(K, V), get_dict(K, D, V), R),
    show_c(R).

test_put_dict :-
    D0 = pt{x:10},
    put_dict(z, D0, 30, D1),
    put_dict(x, D1, 99, D2),
    put_dict(_{y:20, x:42}, D0, D3),
    dict_pairs(D2, T2, P2),
    dict_pairs(D3, T3, P3),
    show_c(r(T2, P2, T3, P3)).

test_del_dict :-
    D0 = pt{a:1, b:2, c:3},
    del_dict(b, D0, V, D1),
    (\+ del_dict(missing, D0, _, _) -> Miss = ok ; Miss = bad),
    dict_pairs(D1, T1, P1),
    show_c(r(V, Miss, T1, P1)).

test_select_dict :-
    D = pt{x:10, y:20, z:30},
    select_dict(pt{x:X, z:30}, D, Rest),
    dict_pairs(Rest, RestTag, RestPs),
    (var(RestTag) -> TagStatus = unbound ; TagStatus = bound(RestTag)),
    (\+ select_dict(pt{x:99}, D, _) -> Miss = ok ; Miss = bad),
    show_c(r(X, TagStatus, RestPs, Miss)).

test_proj_ops :-
    pt{x:1, y:Y} >:< pt{y:2, z:3},
    (\+ (pt{x:1} >:< pt{x:2}) -> Mismatch = ok ; Mismatch = bad),
    pt{x:X} :< pt{x:10, y:20},
    (\+ (pt{x:10, w:1} :< pt{x:10, y:20}) -> SubFail = ok ; SubFail = bad),
    show_c(r(Y, Mismatch, X, SubFail)).

test_destructive_dict :-
    D1 = pt{x:1},
    (b_set_dict(x, D1, 2), get_dict(x, D1, BIn), BIn == 2, fail ; get_dict(x, D1, BAfter)),
    D2 = pt{x:1},
    (nb_set_dict(x, D2, 2), fail ; get_dict(x, D2, NbAfter)),
    show_c(r(BAfter, NbAfter)).

test_dot_eval :-
    D = pt{x:10, y:20},
    V1 = D.x,
    D2 = D.put(z, 30),
    V2 = D2.get(z),
    V3 = D.put(_{a:7}).a,
    show_c(r(V1, V2, V3)).

main :-
    run_case(literal_is_dict, test_literal_and_is_dict),
    run_case(dict_create_pairs, test_dict_create_pairs),
    run_case(get_dict_det, test_get_dict_det),
    run_case(get_dict_nondet, test_get_dict_nondet),
    run_case(put_dict, test_put_dict),
    run_case(del_dict, test_del_dict),
    run_case(select_dict, test_select_dict),
    run_case(proj_ops, test_proj_ops),
    run_case(destructive_dict, test_destructive_dict),
    run_case(dot_eval, test_dot_eval),
    halt.
