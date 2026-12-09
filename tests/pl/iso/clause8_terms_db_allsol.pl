% ISO/IEC 13211-1 Clause 8 (8.2-8.10, 8.15-8.17) Built-in Predicates Conformance Suite.

:- dynamic(db_item/2).
:- dynamic(db_rule/1).
:- dynamic(ephem_pred/1).
:- dynamic(rep_cnt/1).

% Static predicates for current_predicate / bagof / setof / call_n tests
static_sample(alpha).

rel_pair(a, 1).
rel_pair(b, 2).
rel_pair(a, 3).
rel_pair(b, 1).
rel_pair(a, 1).

rel_triple(k1, x, 1).
rel_triple(k1, y, 2).
rel_triple(k2, x, 3).
rel_triple(k1, z, 1).

app_list([], Y, Y).
app_list([H|T], Y, [H|R]) :- app_list(T, Y, R).

sum7(A, B, C, D, E, F, G, S) :-
    S is A + B + C + D + E + F + G.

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

% ---- 8.2 Term unification ----

t_8_2_1_unify :-
    f(X, 2) = f(1, Y),
    X == 1, Y == 2,
    \+ (f(1, 2) = f(1, 3)),
    A = f(A), B = f(B), A = B.

t_8_2_2_unify_oc :-
    set_prolog_flag(occurs_check, false),
    unify_with_occurs_check(f(X, 2), f(1, Y)),
    X == 1, Y == 2,
    \+ unify_with_occurs_check(Z, f(Z)),
    var(Z),
    \+ unify_with_occurs_check(p(U, V), p(f(V), g(U))),
    var(U), var(V).

t_8_2_3_not_unify :-
    a \= b,
    f(1, 2) \= f(1, 3),
    \+ (X \= a),
    var(X),
    \+ (f(U, 1) \= f(2, V)),
    var(U), var(V).

t_8_2_4_subsumes_term :-
    subsumes_term(f(X, X), f(1, 1)),
    var(X),
    \+ subsumes_term(f(Y, Y), f(1, 2)),
    var(Y),
    subsumes_term(_, a),
    \+ subsumes_term(a, _),
    subsumes_term(f(U, V), f(W, W)),
    var(U), var(V), var(W),
    % Cyclic terms
    C1 = f(C1),
    subsumes_term(f(_), C1).

% ---- 8.3 Type testing ----

t_8_3_1_var :-
    var(_),
    var(X),
    \+ var(a),
    \+ var(1),
    \+ var(1.0),
    \+ var(f(_)),
    X = 1, \+ var(X).

t_8_3_2_atom :-
    atom(a),
    atom([]),
    atom({}),
    atom(''),
    \+ atom(1),
    \+ atom(1.0),
    \+ atom([a]),
    \+ atom(f(a)),
    \+ atom(_).

t_8_3_3_integer :-
    integer(0),
    integer(-42),
    Big is 10 ^ 50,
    integer(Big),
    \+ integer(1.0),
    \+ integer(a),
    \+ integer(_).

t_8_3_4_float :-
    float(1.0),
    float(-0.0),
    float(1.5e-5),
    \+ float(1),
    \+ float(a),
    \+ float(_).

t_8_3_5_atomic :-
    atomic(a),
    atomic(1),
    atomic(1.5),
    atomic([]),
    atomic({}),
    \+ atomic(f(a)),
    \+ atomic([a]),
    \+ atomic(_).

t_8_3_6_compound :-
    compound(f(a)),
    compound([a]),
    compound({a}),
    \+ compound([]),
    \+ compound({}),
    \+ compound(a),
    \+ compound(1),
    \+ compound(_).

t_8_3_7_nonvar :-
    nonvar(a),
    nonvar(1),
    nonvar(1.0),
    nonvar(f(_)),
    \+ nonvar(_).

t_8_3_8_number :-
    number(1),
    number(-99),
    number(1.0),
    \+ number(a),
    \+ number(f(1)),
    \+ number(_).

t_8_3_9_callable :-
    callable(a),
    callable([]),
    callable(f(1)),
    callable([a]),
    \+ callable(1),
    \+ callable(1.5),
    \+ callable(_).

t_8_3_10_ground :-
    ground(a),
    ground(1),
    ground(f(a, [1, 2.5])),
    \+ ground(_),
    \+ ground(f(a, _)),
    X = f(X),
    ground(X),
    Y = f(Y, _),
    \+ ground(Y).

t_8_3_11_acyclic_term :-
    acyclic_term(a),
    acyclic_term(1),
    acyclic_term(_),
    acyclic_term(f(a, g(X, X))),
    C = f(C),
    \+ acyclic_term(C),
    A = f(B), B = g(A),
    \+ acyclic_term(A).

% ---- 8.4 Term comparison & sorting ----

t_8_4_1_term_eq :-
    X == X,
    1 == 1,
    1.0 == 1.0,
    f(X, 1) == f(X, 1),
    \+ (1 == 1.0),
    \+ (X == Y),
    A = f(A), B = f(B), A == B.

t_8_4_1_term_neq :-
    1 \== 1.0,
    X \== Y,
    a \== b,
    \+ (X \== X),
    \+ (f(a) \== f(a)).

t_8_4_1_term_lt :-
    _ @< 1.0,
    1.0 @< 1,
    1 @< a,
    a @< b,
    b @< f(1),
    f(1) @< a(1, 2),
    \+ (a @< a),
    \+ (b @< a).

t_8_4_1_term_le :-
    a @=< a,
    a @=< b,
    1.0 @=< 1,
    X @=< X,
    \+ (b @=< a).

t_8_4_1_term_gt :-
    b @> a,
    f(1) @> a,
    a(1, 2) @> z(1),
    \+ (a @> a),
    \+ (a @> b).

t_8_4_1_term_ge :-
    a @>= a,
    b @>= a,
    1 @>= 1.0,
    X @>= X,
    \+ (a @>= b).

t_8_4_2_compare :-
    compare(<, 1.0, 1),
    compare(=, f(a), f(a)),
    compare(>, b, a),
    compare(O1, a, b), O1 == ('<'),
    A = f(A), B = f(B), compare(=, A, B),
    catch(compare(1, a, b), E1, true),
    E1 = error(type_error(atom, 1), _),
    catch(compare(bad, a, b), E2, true),
    E2 = error(domain_error(order, bad), _).

t_8_4_3_sort :-
    sort([], []),
    sort([b, a, b, 1, 1.0, a], [1.0, 1, a, b]),
    sort([X, Y, X], S),
    (   X @< Y -> S == [X, Y] ; S == [Y, X] ),
    catch(sort(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(sort([a|b], _), E2, true),
    E2 = error(type_error(list, [a|b]), _),
    catch(sort(not_a_list, _), E3, true),
    E3 = error(type_error(list, not_a_list), _),
    catch(sort([a], non_list), E4, true),
    E4 = error(type_error(list, non_list), _).

t_8_4_4_keysort :-
    keysort([], []),
    keysort([2-b, 1-c, 1-a, 2-a], [1-c, 1-a, 2-b, 2-a]),
    catch(keysort(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(keysort([a], _), E2, true),
    E2 = error(type_error(pair, a), _),
    catch(keysort(not_list, _), E3, true),
    E3 = error(type_error(list, not_list), _),
    catch(keysort([1-a], non_list), E4, true),
    E4 = error(type_error(list, non_list), _).

% ---- 8.5 Term creation & decomposition ----

t_8_5_1_functor :-
    functor(f(a, b), F, N), F == f, N == 2,
    functor(atom_x, F2, N2), F2 == atom_x, N2 == 0,
    functor(42, F3, N3), F3 == 42, N3 == 0,
    functor(1.5, F4, N4), F4 == 1.5, N4 == 0,
    functor(T, g, 3), T = g(A, B, C), var(A), var(B), var(C), A \== B, B \== C,
    functor(T0, 99, 0), T0 == 99,
    catch(functor(_, _, 1), E1, true),
    E1 = error(instantiation_error, _),
    catch(functor(_, f, _), E2, true),
    E2 = error(instantiation_error, _),
    catch(functor(_, f(1), 0), E3, true),
    E3 = error(type_error(atomic, f(1)), _),
    catch(functor(_, f(1), 1), E3b, true),
    E3b = error(type_error(atom, f(1)), _),
    catch(functor(_, 1, 1), E4, true),
    E4 = error(type_error(atom, 1), _),
    catch(functor(_, f, a), E5, true),
    E5 = error(type_error(integer, a), _),
    catch(functor(_, f, -1), E6, true),
    E6 = error(domain_error(not_less_than_zero, -1), _).

t_8_5_2_arg :-
    arg(1, f(a, b, c), a),
    arg(3, f(a, b, c), c),
    arg(2, f(a, X, c), 42), X == 42,
    \+ arg(0, f(a), _),
    \+ arg(2, f(a), _),
    catch(arg(_, f(a), _), E1, true),
    E1 = error(instantiation_error, _),
    catch(arg(1, _, _), E2, true),
    E2 = error(instantiation_error, _),
    catch(arg(a, f(a), _), E3, true),
    E3 = error(type_error(integer, a), _),
    catch(arg(1, atom_not_compound, _), E4, true),
    E4 = error(type_error(compound, atom_not_compound), _),
    catch(arg(-1, f(a), _), E5, true),
    E5 = error(domain_error(not_less_than_zero, -1), _).

t_8_5_3_univ :-
    f(a, b) =.. [f, a, b],
    1 =.. [1],
    1.5 =.. [1.5],
    foo =.. [foo],
    [a, b] =.. ['.', a, [b]],
    T =.. [h, 1, 2], T == h(1, 2),
    T2 =.. [42], T2 == 42,
    catch(_ =.. _, E1, true),
    E1 = error(instantiation_error, _),
    catch(_ =.. [F|_], E2, true), var(F),
    E2 = error(instantiation_error, _),
    catch(_ =.. [], E3, true),
    E3 = error(domain_error(non_empty_list, []), _),
    catch(_ =.. [1, a], E4, true),
    E4 = error(type_error(atom, 1), _),
    catch(_ =.. [f(1)], E5, true),
    E5 = error(type_error(atomic, f(1)), _),
    catch(_ =.. not_list, E6, true),
    E6 = error(type_error(list, not_list), _).

t_8_5_4_copy_term :-
    copy_term(f(X, X, Y), f(A, B, C)),
    A == B, A \== C, A \== X, C \== Y,
    copy_term(a, a),
    % Cyclic copy_term
    Cyc = f(Cyc, V),
    copy_term(Cyc, CycCopy),
    CycCopy = f(Sub, V2),
    Sub == CycCopy,
    V2 \== V.

t_8_5_5_term_variables :-
    term_variables(f(B, A, B, g(C, A)), Vs),
    Vs == [B, A, C],
    term_variables(ground(1, a), []),
    % Cyclic term_variables
    Cyc = f(X, Cyc, Y),
    term_variables(Cyc, CVs),
    CVs == [X, Y].

% ---- 8.6-8.7 Arithmetic evaluation & comparison ----

t_8_6_1_is :-
    X is 2 + 3 * 4, X == 14,
    Y is 5 / 2, Y == 2.5,
    \+ (1.0 is 1),
    \+ (1 is 1.0),
    catch(_ is _, E1, true),
    E1 = error(instantiation_error, _).

t_8_7_1_arith_eq :-
    1 =:= 1.0,
    0 =:= -0.0,
    Big is 2 ^ 53,
    Big =:= float(Big),
    Big1 is Big + 1,
    \+ (Big1 =:= float(Big)).

t_8_7_1_arith_neq :-
    1 =\= 2,
    1.5 =\= 1,
    Big is 2 ^ 53,
    Big1 is Big + 1,
    Big1 =\= float(Big),
    \+ (1 =\= 1.0).

t_8_7_1_arith_lt :-
    1 < 2,
    -5 < 0,
    1 < 1.5,
    1.5 < 2,
    Big is 2 ^ 53,
    float(Big) < Big + 1,
    \+ (1 < 1.0).

t_8_7_1_arith_le :-
    1 =< 1,
    1 =< 1.0,
    -0.0 =< 0.0,
    -5 =< -4,
    \+ (2 =< 1).

t_8_7_1_arith_gt :-
    2 > 1,
    1.5 > 1,
    Big is 2 ^ 53,
    Big + 1 > float(Big),
    \+ (1 > 1.0).

t_8_7_1_arith_ge :-
    1 >= 1,
    1.0 >= 1,
    0.0 >= -0.0,
    5 >= 2,
    \+ (1 >= 2).

% ---- 8.8-8.9 Clause retrieval, creation, destruction ----

t_8_8_1_clause :-
    retractall(db_rule(_)),
    assertz(db_rule(fact1)),
    assertz((db_rule(X) :- X = from_rule)),
    findall(H-B, clause(db_rule(H), B), Cs),
    Cs = [fact1-true, V-(V = from_rule)],
    var(V),
    catch(clause(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(clause(123, _), E2, true),
    E2 = error(type_error(callable, 123), _),
    catch(clause(db_rule(_), 123), E3, true),
    E3 = error(type_error(callable, 123), _).

t_8_8_2_current_predicate :-
    current_predicate(db_item/2),
    current_predicate(static_sample/1),
    findall(N/A, (current_predicate(N/A), N == static_sample), [static_sample/1]),
    catch(current_predicate(not_a_pi), E1, true),
    E1 = error(type_error(predicate_indicator, not_a_pi), _),
    catch(current_predicate(a/(-1)), E2, true),
    E2 = error(type_error(predicate_indicator, a/(-1)), _).

t_8_9_1_asserta :-
    retractall(db_item(_, _)),
    assertz(db_item(b, 2)),
    asserta(db_item(a, 1)),
    findall(K-V, db_item(K, V), [a-1, b-2]).

t_8_9_2_assertz :-
    retractall(db_item(_, _)),
    assertz(db_item(a, 1)),
    assertz(db_item(b, 2)),
    assertz(db_item(c, 3)),
    findall(K-V, db_item(K, V), [a-1, b-2, c-3]).

t_8_9_3_retract :-
    retractall(db_item(_, _)),
    assertz(db_item(a, 1)),
    assertz(db_item(b, 2)),
    assertz(db_item(a, 3)),
    findall(V, retract(db_item(a, V)), [1, 3]),
    findall(K-V, db_item(K, V), [b-2]).

t_8_9_4_abolish :-
    assertz(ephem_pred(1)),
    assertz(ephem_pred(2)),
    ephem_pred(1),
    abolish(ephem_pred/1),
    \+ current_predicate(ephem_pred/1),
    catch(abolish(_), E1, true),
    E1 = error(instantiation_error, _),
    catch(abolish(a/(-1)), E2, true),
    E2 = error(domain_error(not_less_than_zero, -1), _).

t_8_9_5_retractall :-
    retractall(db_item(_, _)),
    assertz(db_item(a, 1)),
    assertz(db_item(b, 2)),
    retractall(db_item(nonexistent, _)),
    findall(K-V, db_item(K, V), [a-1, b-2]),
    retractall(db_item(_, _)),
    findall(K-V, db_item(K, V), []).

% ---- 8.10 All solutions ----

t_8_10_1_findall :-
    findall(X, (X = 1 ; X = 2 ; X = 3), [1, 2, 3]),
    findall(X, fail, []),
    % Leaves Goal variables unbound
    findall(f(U), (U = 1 ; U = 2), [f(1), f(2)]),
    var(U),
    % Cut barrier inside findall
    findall(X, (X = 1, ! ; X = 2), [1]),
    % Errors
    catch(findall(_, _, not_list), E1, true),
    E1 = error(type_error(list, not_list), _),
    catch(findall(_, 123, _), E2, true),
    E2 = error(type_error(callable, 123), _).

t_8_10_2_bagof :-
    % Free variable witness grouping
    findall(K-Vs, bagof(V, rel_pair(K, V), Vs), Groups),
    Groups == [a-[1, 3, 1], b-[2, 1]],
    % Existential quantification merges groups
    bagof(V, K^rel_pair(K, V), AllVs),
    AllVs == [1, 2, 3, 1, 1],
    % Multiple existential variables
    findall(K-Vs, bagof(V, Mid^rel_triple(K, Mid, V), Vs), Groups3),
    Groups3 == [k1-[1, 2, 1], k2-[3]],
    % Zero solutions fails
    \+ bagof(X, (X = 1, fail), _).

t_8_10_3_setof :-
    % Free variable grouping + sorting + deduplication
    findall(K-Vs, setof(V, rel_pair(K, V), Vs), Groups),
    Groups == [a-[1, 3], b-[1, 2]],
    % Existential merges + sorts + dedups
    setof(V, K^rel_pair(K, V), AllSet),
    AllSet == [1, 2, 3],
    % Zero solutions fails
    \+ setof(X, fail, _).

% ---- 8.15 Logic and control ----

not_cut_helper(a) :- \+ (!, fail).
not_cut_helper(b).

t_8_15_1_not_provable :-
    \+ fail,
    \+ (1 = 2),
    \+ (\+ true),
    % Leaves no bindings
    \+ (X = 1, fail), var(X),
    % Cut barrier
    findall(R, not_cut_helper(R), [a, b]).

t_8_15_2_once :-
    findall(X, once((X = 1 ; X = 2 ; X = 3)), [1]),
    \+ once(fail).

t_8_15_3_repeat :-
    retractall(rep_cnt(_)),
    assertz(rep_cnt(0)),
    repeat,
    retract(rep_cnt(N)),
    N1 is N + 1,
    assertz(rep_cnt(N1)),
    N1 == 5,
    !,
    rep_cnt(5).

t_8_15_4_call_n :-
    call(app_list([1]), [2], R2), R2 == [1, 2],
    call(app_list, [1], [2], R3), R3 == [1, 2],
    call(sum7(1, 2, 3), 4, 5, 6, 7, S5), S5 == 28,
    call(sum7(1), 2, 3, 4, 5, 6, 7, S7), S7 == 28,
    call(sum7, 1, 2, 3, 4, 5, 6, 7, S8), S8 == 28,
    catch(call(_, 1), E1, true),
    E1 = error(instantiation_error, _),
    catch(call(123, 1), E2, true),
    E2 = error(type_error(callable, 123), _).

% ---- 8.16 Atomic term processing ----

t_8_16_1_atom_length :-
    atom_length('', 0),
    atom_length(abc, 3),
    atom_length('hello world', 11),
    \+ atom_length(abc, 2),
    catch(atom_length(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(atom_length(123, _), E2, true),
    E2 = error(type_error(atom, 123), _),
    catch(atom_length(abc, -1), E3, true),
    E3 = error(domain_error(not_less_than_zero, -1), _),
    catch(atom_length(abc, a), E4, true),
    E4 = error(type_error(integer, a), _).

t_8_16_2_atom_concat :-
    atom_concat(foo, bar, foobar),
    atom_concat(foo, bar, C), C == foobar,
    atom_concat(foo, S, foobar), S == bar,
    atom_concat(P, bar, foobar), P == foo,
    findall(A-B, atom_concat(A, B, ab), [''-ab, a-b, ab-'']),
    catch(atom_concat(_, _, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(atom_concat(1, a, _), E2, true),
    E2 = error(type_error(atom, 1), _).

t_8_16_3_sub_atom :-
    sub_atom(abracadabra, 0, 4, 7, abra),
    sub_atom(abracadabra, 4, 3, 4, cad),
    findall(B-A, sub_atom(abracadabra, B, 4, A, abra), [0-7, 7-0]),
    findall(Sub, sub_atom(ab, _, _, _, Sub), ['', a, ab, '', b, '']),
    catch(sub_atom(_, 0, 1, 0, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(sub_atom(123, 0, 1, 0, _), E2, true),
    E2 = error(type_error(atom, 123), _),
    catch(sub_atom(abc, -1, 1, 0, _), E3, true),
    E3 = error(domain_error(not_less_than_zero, -1), _).

t_8_16_4_atom_chars :-
    atom_chars('', []),
    atom_chars(abc, [a, b, c]),
    atom_chars(A, [x, y, z]), A == xyz,
    atom_chars(Empty, []), Empty == '',
    catch(atom_chars(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(atom_chars(123, _), E2, true),
    E2 = error(type_error(atom, 123), _),
    catch(atom_chars(_, [ab]), E3, true),
    E3 = error(type_error(character, ab), _).

t_8_16_5_atom_codes :-
    atom_codes('', []),
    atom_codes(abc, [97, 98, 99]),
    atom_codes(A, [65, 66]), A == 'AB',
    atom_codes(Empty, []), Empty == '',
    catch(atom_codes(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(atom_codes(123, _), E2, true),
    E2 = error(type_error(atom, 123), _),
    catch(atom_codes(_, [-1]), E3, true),
    E3 = error(representation_error(character_code), _).

t_8_16_6_char_code :-
    char_code(a, 97),
    char_code(C, 97), C == a,
    char_code(Ch, 955), Ch == 'λ',
    catch(char_code(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(char_code(ab, _), E2, true),
    E2 = error(type_error(character, ab), _),
    catch(char_code(_, -1), E3, true),
    E3 = error(representation_error(character_code), _),
    catch(char_code(_, a), E4, true),
    E4 = error(type_error(integer, a), _).

t_8_16_7_number_chars :-
    number_chars(42, ['4', '2']),
    number_chars(-7, ['-', '7']),
    number_chars(N1, ['1', '2', '3']), N1 == 123,
    number_chars(N2, [' ', '-', '4', '5']), N2 == -45,
    number_chars(N3, ['1', '.', '5']), float(N3), N3 =:= 1.5,
    number_chars(3.5, Cs), number_chars(F, Cs), F =:= 3.5,
    catch(number_chars(_, _), E1, true),
    E1 = error(instantiation_error, _),
    catch(number_chars(abc, _), E2, true),
    E2 = error(type_error(number, abc), _),
    catch(number_chars(_, ['x', 'y']), E3, true),
    E3 = error(syntax_error(_), _).

t_8_16_8_number_codes :-
    number_codes(42, [52, 50]),
    number_codes(-7, [45, 55]),
    number_codes(N1, [48, 120, 49, 48]), N1 == 16,
    number_codes(N2, [32, 51, 46, 50, 53]), float(N2), N2 =:= 3.25,
    catch(number_codes(_, [120]), E1, true),
    E1 = error(syntax_error(_), _).

% ---- 8.17 Implementation-defined hooks ----

t_8_17_1_set_prolog_flag :-
    set_prolog_flag(debug, on),
    current_prolog_flag(debug, on),
    set_prolog_flag(debug, off),
    catch(set_prolog_flag(no_such_flag_xyz, on), E1, true),
    E1 = error(domain_error(prolog_flag, no_such_flag_xyz), _),
    catch(set_prolog_flag(123, on), E2, true),
    E2 = error(type_error(atom, 123), _),
    catch(set_prolog_flag(bounded, true), E3, true),
    E3 = error(permission_error(modify, flag, bounded), _).

t_8_17_2_current_prolog_flag :-
    findall(F, current_prolog_flag(F, _), Fs),
    member_chk(bounded, Fs),
    member_chk(max_arity, Fs),
    member_chk(integer_rounding_function, Fs),
    member_chk(char_conversion, Fs),
    member_chk(debug, Fs),
    member_chk(unknown, Fs),
    member_chk(double_quotes, Fs),
    member_chk(character_escapes, Fs),
    member_chk(occurs_check, Fs),
    catch(current_prolog_flag(123, _), E1, true),
    E1 = error(type_error(atom, 123), _).

t_8_17_4_halt_type_error :-
    catch(halt(not_an_int), E, true),
    E = error(type_error(integer, not_an_int), _).

member_chk(X, [X|_]) :- !.
member_chk(X, [_|T]) :- member_chk(X, T).

% ---- Driver ----

run_all :-
    iso_run('iso1.bi.8_2_1.unify', t_8_2_1_unify),
    iso_run('iso1.bi.8_2_2.unify_oc', t_8_2_2_unify_oc),
    iso_run('iso1.bi.8_2_3.not_unify', t_8_2_3_not_unify),
    iso_run('iso1.bi.8_2_4.subsumes_term', t_8_2_4_subsumes_term),
    iso_run('iso1.bi.8_3_1.var', t_8_3_1_var),
    iso_run('iso1.bi.8_3_2.atom', t_8_3_2_atom),
    iso_run('iso1.bi.8_3_3.integer', t_8_3_3_integer),
    iso_run('iso1.bi.8_3_4.float', t_8_3_4_float),
    iso_run('iso1.bi.8_3_5.atomic', t_8_3_5_atomic),
    iso_run('iso1.bi.8_3_6.compound', t_8_3_6_compound),
    iso_run('iso1.bi.8_3_7.nonvar', t_8_3_7_nonvar),
    iso_run('iso1.bi.8_3_8.number', t_8_3_8_number),
    iso_run('iso1.bi.8_3_9.callable', t_8_3_9_callable),
    iso_run('iso1.bi.8_3_10.ground', t_8_3_10_ground),
    iso_run('iso1.bi.8_3_11.acyclic_term', t_8_3_11_acyclic_term),
    iso_run('iso1.bi.8_4_1.term_eq', t_8_4_1_term_eq),
    iso_run('iso1.bi.8_4_1.term_neq', t_8_4_1_term_neq),
    iso_run('iso1.bi.8_4_1.term_lt', t_8_4_1_term_lt),
    iso_run('iso1.bi.8_4_1.term_le', t_8_4_1_term_le),
    iso_run('iso1.bi.8_4_1.term_gt', t_8_4_1_term_gt),
    iso_run('iso1.bi.8_4_1.term_ge', t_8_4_1_term_ge),
    iso_run('iso1.bi.8_4_2.compare', t_8_4_2_compare),
    iso_run('iso1.bi.8_4_3.sort', t_8_4_3_sort),
    iso_run('iso1.bi.8_4_4.keysort', t_8_4_4_keysort),
    iso_run('iso1.bi.8_5_1.functor', t_8_5_1_functor),
    iso_run('iso1.bi.8_5_2.arg', t_8_5_2_arg),
    iso_run('iso1.bi.8_5_3.univ', t_8_5_3_univ),
    iso_run('iso1.bi.8_5_4.copy_term', t_8_5_4_copy_term),
    iso_run('iso1.bi.8_5_5.term_variables', t_8_5_5_term_variables),
    iso_run('iso1.bi.8_6_1.is', t_8_6_1_is),
    iso_run('iso1.bi.8_7_1.arith_eq', t_8_7_1_arith_eq),
    iso_run('iso1.bi.8_7_1.arith_neq', t_8_7_1_arith_neq),
    iso_run('iso1.bi.8_7_1.arith_lt', t_8_7_1_arith_lt),
    iso_run('iso1.bi.8_7_1.arith_le', t_8_7_1_arith_le),
    iso_run('iso1.bi.8_7_1.arith_gt', t_8_7_1_arith_gt),
    iso_run('iso1.bi.8_7_1.arith_ge', t_8_7_1_arith_ge),
    iso_run('iso1.bi.8_8_1.clause', t_8_8_1_clause),
    iso_run('iso1.bi.8_8_2.current_predicate', t_8_8_2_current_predicate),
    iso_run('iso1.bi.8_9_1.asserta', t_8_9_1_asserta),
    iso_run('iso1.bi.8_9_2.assertz', t_8_9_2_assertz),
    iso_run('iso1.bi.8_9_3.retract', t_8_9_3_retract),
    iso_run('iso1.bi.8_9_4.abolish', t_8_9_4_abolish),
    iso_run('iso1.bi.8_9_5.retractall', t_8_9_5_retractall),
    iso_run('iso1.bi.8_10_1.findall', t_8_10_1_findall),
    iso_run('iso1.bi.8_10_2.bagof', t_8_10_2_bagof),
    iso_run('iso1.bi.8_10_3.setof', t_8_10_3_setof),
    iso_run('iso1.bi.8_15_1.not_provable', t_8_15_1_not_provable),
    iso_run('iso1.bi.8_15_2.once', t_8_15_2_once),
    iso_run('iso1.bi.8_15_3.repeat', t_8_15_3_repeat),
    iso_run('iso1.bi.8_15_4.call_n', t_8_15_4_call_n),
    iso_run('iso1.bi.8_16_1.atom_length', t_8_16_1_atom_length),
    iso_run('iso1.bi.8_16_2.atom_concat', t_8_16_2_atom_concat),
    iso_run('iso1.bi.8_16_3.sub_atom', t_8_16_3_sub_atom),
    iso_run('iso1.bi.8_16_4.atom_chars', t_8_16_4_atom_chars),
    iso_run('iso1.bi.8_16_5.atom_codes', t_8_16_5_atom_codes),
    iso_run('iso1.bi.8_16_6.char_code', t_8_16_6_char_code),
    iso_run('iso1.bi.8_16_7.number_chars', t_8_16_7_number_chars),
    iso_run('iso1.bi.8_16_8.number_codes', t_8_16_8_number_codes),
    iso_run('iso1.bi.8_17_1.set_prolog_flag', t_8_17_1_set_prolog_flag),
    iso_run('iso1.bi.8_17_2.current_prolog_flag', t_8_17_2_current_prolog_flag),
    iso_run('iso1.bi.8_17_4.halt_type_error', t_8_17_4_halt_type_error).
