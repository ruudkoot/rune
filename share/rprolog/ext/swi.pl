% SWI-7 Strings, Dicts, and Rationals Convenience Module
% Wraps and extends PlBuiltins with backtracking modes, functional dict
% evaluation, and rational/3 decomposition.

:- module(swi, [
    string_concat/3,
    sub_string/5,
    term_string/2,
    atomics_to_string/2,
    atomics_to_string/3,
    text_to_string/2,
    is_dict/1,
    get_dict/3,
    select_dict/2,
    dict_keys/2,
    ('>:<')/2,
    (':<')/2,
    '$dict_eval'/3,
    rational/3,
    divmod/4,
    op(700, xfx, ':<'),
    op(700, xfx, '>:<'),
    op(400, yfx, rdiv)
]).

% ============================================================================
% SWI-7 String convenience & backtracking predicates
% ============================================================================

string_concat(S1, S2, S3) :-
    (   nonvar(S1), nonvar(S2)
    ->  string_codes(S1, C1),
        string_codes(S2, C2),
        '$swi_append'(C1, C2, C3),
        string_codes(S3, C3)
    ;   nonvar(S3)
    ->  string_codes(S3, C3),
        (   nonvar(S1)
        ->  string_codes(S1, C1),
            '$swi_append'(C1, C2, C3),
            string_codes(S2, C2)
        ;   nonvar(S2)
        ->  string_codes(S2, C2),
            '$swi_append'(C1, C2, C3),
            string_codes(S1, C1)
        ;   '$swi_append'(C1, C2, C3),
            string_codes(S1, C1),
            string_codes(S2, C2)
        )
    ;   throw(error(instantiation_error, 'string_concat/3'))
    ).

sub_string(Text, Before, Length, After, Sub) :-
    (   var(Text)
    ->  throw(error(instantiation_error, 'sub_string/5'))
    ;   true
    ),
    '$swi_check_nonneg'(Before, 'sub_string/5'),
    '$swi_check_nonneg'(Length, 'sub_string/5'),
    '$swi_check_nonneg'(After, 'sub_string/5'),
    string_codes(Text, Codes),
    '$swi_list_len'(Codes, 0, Total),
    '$swi_sub_slice'(Codes, Total, Before, Length, After, SubCodes),
    (   var(Sub)
    ->  string_codes(Sub, SubCodes)
    ;   string_codes(Sub, TargetCodes),
        SubCodes = TargetCodes
    ).

'$swi_sub_slice'(Codes, Total, Before, Length, After, SubCodes) :-
    (   integer(Before)
    ->  Before =< Total,
        '$swi_drop'(Before, Codes, Rest),
        Rem is Total - Before,
        '$swi_sub_len'(Rest, Rem, Length, After, SubCodes)
    ;   '$swi_gen_before'(0, Total, Codes, Before, Length, After, SubCodes)
    ).

'$swi_gen_before'(B, Total, Codes, B, Length, After, SubCodes) :-
    Rem is Total - B,
    '$swi_sub_len'(Codes, Rem, Length, After, SubCodes).
'$swi_gen_before'(B, Total, [_|Rest], Before, Length, After, SubCodes) :-
    B < Total,
    B1 is B + 1,
    '$swi_gen_before'(B1, Total, Rest, Before, Length, After, SubCodes).

'$swi_sub_len'(Rest, Rem, Length, After, SubCodes) :-
    (   integer(Length)
    ->  Length =< Rem,
        A is Rem - Length,
        After = A,
        '$swi_take'(Length, Rest, SubCodes)
    ;   integer(After)
    ->  After =< Rem,
        L is Rem - After,
        Length = L,
        '$swi_take'(L, Rest, SubCodes)
    ;   '$swi_gen_len'(0, Rem, Rest, Length, After, SubCodes)
    ).

'$swi_gen_len'(L, Rem, Rest, L, After, SubCodes) :-
    After is Rem - L,
    '$swi_take'(L, Rest, SubCodes).
'$swi_gen_len'(L, Rem, Rest, Length, After, SubCodes) :-
    L < Rem,
    L1 is L + 1,
    '$swi_gen_len'(L1, Rem, Rest, Length, After, SubCodes).

term_string(Term, String) :-
    term_string(Term, String, []).

text_to_string(Text, String) :-
    (   string(Text)
    ->  String = Text
    ;   atom(Text)
    ->  atom_string(Text, String)
    ;   number(Text)
    ->  number_string(Text, String)
    ;   '$swi_is_code_list'(Text)
    ->  string_codes(String, Text)
    ;   string_chars(String, Text)
    ).

atomics_to_string(List, String) :-
    atomics_to_string(List, "", String).

atomics_to_string(List, Sep, String) :-
    text_to_string(Sep, SepStr),
    string_codes(SepStr, SepCodes),
    '$swi_join_atomics'(List, SepCodes, Codes),
    string_codes(String, Codes).

'$swi_join_atomics'([], _SepCodes, []) :- !.
'$swi_join_atomics'([X], _SepCodes, Codes) :-
    !,
    '$swi_atomic_codes'(X, Codes).
'$swi_join_atomics'([X|Xs], SepCodes, Codes) :-
    '$swi_atomic_codes'(X, XCodes),
    '$swi_join_atomics'(Xs, SepCodes, RestCodes),
    '$swi_append'(SepCodes, RestCodes, SepRest),
    '$swi_append'(XCodes, SepRest, Codes).

'$swi_atomic_codes'(X, Codes) :-
    (   string(X)
    ->  string_codes(X, Codes)
    ;   atom(X)
    ->  atom_codes(X, Codes)
    ;   number(X)
    ->  number_codes(X, Codes)
    ;   throw(error(type_error(atomic, X), 'atomics_to_string/3'))
    ).

% ============================================================================
% SWI-7 Dict convenience predicates & functional dot evaluator
% ============================================================================

is_dict(Dict) :-
    is_dict(Dict, _).

% Backtracking-capable get_dict/3: uses O(log n) get_dict/5 when Key is bound,
% and enumerates all key-value pairs via dict_pairs/3 when Key is unbound.
get_dict(Key, Dict, Value) :-
    (   var(Key)
    ->  dict_pairs(Dict, _, Pairs),
        '$swi_member'(Key-Value, Pairs)
    ;   get_dict(Key, Dict, Value, _DictOut, Value)
    ).

select_dict(Sub, Big) :-
    select_dict(Sub, Big, _Rest).

dict_keys(Dict, Keys) :-
    dict_pairs(Dict, _, Pairs),
    '$swi_pair_keys'(Pairs, Keys).

'$swi_pair_keys'([], []).
'$swi_pair_keys'([K-_|Rest], [K|Ks]) :-
    '$swi_pair_keys'(Rest, Ks).

D1 >:< D2 :-
    dict_unify_partial(D1, D2).

D1 :< D2 :-
    dict_subsumes(D1, D2).

% Functional dot-notation evaluator: D.get(K), D.put(K, V), D.put(New), D.K
'$dict_eval'(Dict, get(Key), Value) :-
    !,
    get_dict(Key, Dict, Value).
'$dict_eval'(Dict, put(Key, Value), NewDict) :-
    !,
    put_dict(Key, Dict, Value, NewDict).
'$dict_eval'(Dict, put(New), NewDict) :-
    !,
    put_dict(New, Dict, NewDict).
'$dict_eval'(Dict, Key, Value) :-
    atom(Key),
    !,
    get_dict(Key, Dict, Value).
'$dict_eval'(_Dict, Func, _Value) :-
    throw(error(existence_error(dict_function, Func), './2')).

% ============================================================================
% SWI Rational & arithmetic convenience predicates
% ============================================================================

rational(Q, Numerator, Denominator) :-
    rational(Q),
    N is numerator(Q),
    D is denominator(Q),
    Numerator = N,
    Denominator = D.

divmod(Dividend, Divisor, Quotient, Remainder) :-
    Quotient is Dividend div Divisor,
    Remainder is Dividend mod Divisor.

% ============================================================================
% Local helpers
% ============================================================================

'$swi_check_nonneg'(X, Ctx) :-
    (   var(X)
    ->  true
    ;   integer(X)
    ->  (   X >= 0
        ->  true
        ;   throw(error(domain_error(not_less_than_zero, X), Ctx))
        )
    ;   throw(error(type_error(integer, X), Ctx))
    ).

'$swi_is_code_list'([]).
'$swi_is_code_list'([C|Cs]) :-
    integer(C),
    C >= 0,
    '$swi_is_code_list'(Cs).

'$swi_member'(X, [X|_]).
'$swi_member'(X, [_|T]) :-
    '$swi_member'(X, T).

'$swi_append'([], Ys, Ys).
'$swi_append'([X|Xs], Ys, [X|Zs]) :-
    '$swi_append'(Xs, Ys, Zs).

'$swi_drop'(0, Xs, Xs) :- !.
'$swi_drop'(N, [_|Xs], Rest) :-
    N > 0,
    N1 is N - 1,
    '$swi_drop'(N1, Xs, Rest).

'$swi_take'(0, _Xs, []) :- !.
'$swi_take'(N, [X|Xs], [X|Ys]) :-
    N > 0,
    N1 is N - 1,
    '$swi_take'(N1, Xs, Ys).

'$swi_list_len'([], N, N).
'$swi_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$swi_list_len'(T, N1, N).
