show_c(T) :-
    (   var(T) -> write('_VAR')
    ;   string(T) -> write('str('), writeq(T), write(')')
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

test_atomic :-
    S = "abc",
    (string(S) -> A = y ; A = n),
    (\+ atom(S) -> B = y ; B = n),
    (atomic(S) -> C = y ; C = n),
    (\+ string(abc) -> D = y ; D = n),
    (\+ string([97, 98, 99]) -> E = y ; E = n),
    show_c(r(A, B, C, D, E)).

test_length :-
    string_length("", L0),
    string_length("hello", L5),
    string_length("λ😀", L2),
    show_c(r(L0, L5, L2)).

test_codes :-
    string_codes("hi", C1),
    string_codes(S1, [104, 105]),
    string_codes("", C0),
    string_codes(S0, []),
    show_c(r(C1, S1, C0, S0)).

test_chars :-
    string_chars("abc", Ch1),
    string_chars(S1, [x, y, z]),
    string_chars("", Ch0),
    show_c(r(Ch1, S1, Ch0)).

test_concat_det :-
    string_concat("foo", "bar", S1),
    string_concat("foo", S2, "foobar"),
    string_concat(S3, "bar", "foobar"),
    string_concat("", "x", S4),
    show_c(r(S1, S2, S3, S4)).

test_concat_nondet :-
    findall(p(A, B), string_concat(A, B, "ab"), R),
    show_c(R).

test_sub_det :-
    sub_string("abcdef", 2, 3, After, Sub),
    sub_string("abcdef", 0, 2, After2, Sub2),
    sub_string("abcdef", B3, 2, 1, Sub3),
    show_c(r(After, Sub, After2, Sub2, B3, Sub3)).

test_sub_nondet :-
    findall(s(B, L, A, Sub), sub_string("ab", B, L, A, Sub), R),
    show_c(R).

test_split :-
    split_string("a,b,c", ",", "", R1),
    split_string("  a , b , c ", ",", " ", R2),
    split_string("x::y::z", ":", ":", R3),
    split_string("", ",", "", R4),
    show_c(r(R1, R2, R3, R4)).

test_atom_string :-
    atom_string(hello, S1),
    atom_string(A1, "world"),
    atom_string('', S0),
    atom_string(A0, ""),
    show_c(r(S1, A1, S0, A0)).

test_number_string :-
    number_string(42, S1),
    number_string(-17, S2),
    number_string(N1, "12345"),
    number_string(N2, "3.5"),
    show_c(r(S1, S2, N1, N2)).

test_term_string :-
    term_string(f(1, a), S1),
    term_string(T1, S1),
    term_string(T2, "g(10, [x, y])"),
    show_c(r(T1, T2)).

test_case :-
    string_lower("HeLLo 123", L1),
    string_upper("HeLLo 123", U1),
    string_lower("", L0),
    string_upper("", U0),
    show_c(r(L1, U1, L0, U0)).

main :-
    run_case(atomic, test_atomic),
    run_case(string_length, test_length),
    run_case(string_codes, test_codes),
    run_case(string_chars, test_chars),
    run_case(string_concat_det, test_concat_det),
    run_case(string_concat_nondet, test_concat_nondet),
    run_case(sub_string_det, test_sub_det),
    run_case(sub_string_nondet, test_sub_nondet),
    run_case(split_string, test_split),
    run_case(atom_string, test_atom_string),
    run_case(number_string, test_number_string),
    run_case(term_string, test_term_string),
    run_case(string_case, test_case),
    halt.
