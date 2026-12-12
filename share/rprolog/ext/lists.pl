% Standard List & Higher-Order Utility Library
% SWI-Prolog 9.0.4 compatible Quintus module `lists`.

:- module(lists, [
    member/2,
    memberchk/2,
    append/2,
    append/3,
    length/2,
    reverse/2,
    select/3,
    nth0/3,
    nth0/4,
    nth1/3,
    nth1/4,
    last/2,
    msort/2,
    permutation/2,
    flatten/2,
    sum_list/2,
    max_list/2,
    min_list/2,
    numlist/3,
    maplist/2,
    maplist/3,
    maplist/4,
    include/3,
    exclude/3,
    foldl/4,
    foldl/5,
    forall/2,
    between/3
]).

:- meta_predicate(maplist(1, ?)).
:- meta_predicate(maplist(2, ?, ?)).
:- meta_predicate(maplist(3, ?, ?, ?)).
:- meta_predicate(include(1, +, -)).
:- meta_predicate(exclude(1, +, -)).
:- meta_predicate(foldl(3, +, +, -)).
:- meta_predicate(foldl(4, +, +, +, -)).
:- meta_predicate(forall(0, 0)).

% ============================================================================
% Membership, concatenation, length, reversal, selection
% ============================================================================

member(X, [X|_]).
member(X, [_|T]) :-
    member(X, T).

memberchk(X, [X|_]) :- !.
memberchk(X, [_|T]) :-
    memberchk(X, T).

append([], Ys, Ys).
append([X|Xs], Ys, [X|Zs]) :-
    append(Xs, Ys, Zs).

append([], []).
append([L|Ls], R) :-
    append(L, R0, R),
    append(Ls, R0).

length(List, Len) :-
    (   var(Len)
    ->  '$length_var'(List, 0, Len)
    ;   integer(Len)
    ->  Len >= 0,
        '$length_int'(Len, List)
    ;   throw(error(type_error(integer, Len), 'length/2'))
    ).

'$length_var'(List, N0, N) :-
    (   var(List)
    ->  '$length_gen'(List, N0, N)
    ;   List == []
    ->  N = N0
    ;   List = [_|T]
    ->  N1 is N0 + 1,
        '$length_var'(T, N1, N)
    ).

'$length_gen'([], N, N).
'$length_gen'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$length_gen'(T, N1, N).

'$length_int'(0, []) :- !.
'$length_int'(N, [_|T]) :-
    N > 0,
    N1 is N - 1,
    '$length_int'(N1, T).

reverse(Xs, Ys) :-
    (   '$is_proper_list'(Xs)
    ->  '$reverse_acc'(Xs, [], Ys)
    ;   '$is_proper_list'(Ys)
    ->  '$reverse_acc'(Ys, [], Xs)
    ;   '$same_length'(Xs, Ys),
        '$reverse_acc'(Xs, [], Ys)
    ).

'$reverse_acc'([], Acc, Acc).
'$reverse_acc'([X|Xs], Acc, Ys) :-
    '$reverse_acc'(Xs, [X|Acc], Ys).

'$is_proper_list'(L) :-
    nonvar(L),
    acyclic_term(L),
    '$is_proper_list_walk'(L).

'$is_proper_list_walk'([]) :- !.
'$is_proper_list_walk'([_|T]) :-
    nonvar(T),
    '$is_proper_list_walk'(T).

'$same_length'([], []).
'$same_length'([_|Xs], [_|Ys]) :-
    '$same_length'(Xs, Ys).

select(X, [X|T], T).
select(X, [H|T], [H|R]) :-
    select(X, T, R).

% ============================================================================
% Indexed element access: nth0/3,4, nth1/3,4, last/2
% ============================================================================

nth0(Index, List, Elem) :-
    (   integer(Index)
    ->  Index >= 0,
        '$nth0_det'(Index, List, Elem)
    ;   var(Index)
    ->  '$nth0_gen'(List, 0, Index, Elem)
    ;   throw(error(type_error(integer, Index), 'nth0/3'))
    ).

'$nth0_det'(0, [Elem|_], Elem) :- !.
'$nth0_det'(N, [_|T], Elem) :-
    N > 0,
    N1 is N - 1,
    '$nth0_det'(N1, T, Elem).

'$nth0_gen'([Elem|_], N, N, Elem).
'$nth0_gen'([_|T], N0, N, Elem) :-
    N1 is N0 + 1,
    '$nth0_gen'(T, N1, N, Elem).

nth0(Index, List, Elem, Rest) :-
    (   integer(Index)
    ->  Index >= 0,
        '$nth0_rest_det'(Index, List, Elem, Rest)
    ;   var(Index)
    ->  '$nth0_rest_gen'(List, 0, Index, Elem, Rest)
    ;   throw(error(type_error(integer, Index), 'nth0/4'))
    ).

'$nth0_rest_det'(0, [Elem|Rest], Elem, Rest) :- !.
'$nth0_rest_det'(N, [H|T], Elem, [H|R]) :-
    N > 0,
    N1 is N - 1,
    '$nth0_rest_det'(N1, T, Elem, R).

'$nth0_rest_gen'([Elem|Rest], N, N, Elem, Rest).
'$nth0_rest_gen'([H|T], N0, N, Elem, [H|R]) :-
    N1 is N0 + 1,
    '$nth0_rest_gen'(T, N1, N, Elem, R).

nth1(Index, List, Elem) :-
    (   integer(Index)
    ->  Index >= 1,
        I0 is Index - 1,
        '$nth0_det'(I0, List, Elem)
    ;   var(Index)
    ->  '$nth0_gen'(List, 1, Index, Elem)
    ;   throw(error(type_error(integer, Index), 'nth1/3'))
    ).

nth1(Index, List, Elem, Rest) :-
    (   integer(Index)
    ->  Index >= 1,
        I0 is Index - 1,
        '$nth0_rest_det'(I0, List, Elem, Rest)
    ;   var(Index)
    ->  '$nth0_rest_gen'(List, 1, Index, Elem, Rest)
    ;   throw(error(type_error(integer, Index), 'nth1/4'))
    ).

last([H|T], Last) :-
    '$last_walk'(T, H, Last).

'$last_walk'([], Last, Last).
'$last_walk'([H|T], _, Last) :-
    '$last_walk'(T, H, Last).

% ============================================================================
% Sorting (preserving duplicates), permutations, flattening
% ============================================================================

msort(List, Sorted) :-
    '$msort_check'(List, List),
    '$msort_go'(List, Sorted).

'$msort_check'(X, Orig) :-
    (   var(X)
    ->  throw(error(instantiation_error, 'msort/2'))
    ;   X == []
    ->  true
    ;   X = [_|T]
    ->  '$msort_check'(T, Orig)
    ;   throw(error(type_error(list, Orig), 'msort/2'))
    ).

'$msort_go'([], []) :- !.
'$msort_go'([X], [X]) :- !.
'$msort_go'(Xs, Sorted) :-
    '$msort_split'(Xs, Left, Right),
    '$msort_go'(Left, SLeft),
    '$msort_go'(Right, SRight),
    '$msort_merge'(SLeft, SRight, Sorted).

'$msort_split'([], [], []).
'$msort_split'([X], [X], []) :- !.
'$msort_split'([X, Y|Rest], [X|L], [Y|R]) :-
    '$msort_split'(Rest, L, R).

'$msort_merge'([], Ys, Ys) :- !.
'$msort_merge'(Xs, [], Xs) :- !.
'$msort_merge'([X|Xs], [Y|Ys], Merged) :-
    (   X @=< Y
    ->  Merged = [X|Rest],
        '$msort_merge'(Xs, [Y|Ys], Rest)
    ;   Merged = [Y|Rest],
        '$msort_merge'([X|Xs], Ys, Rest)
    ).

permutation(Xs, Ys) :-
    '$same_length'(Xs, Ys),
    '$perm_go'(Xs, Ys).

'$perm_go'([], []).
'$perm_go'([X|Xs], Ys) :-
    select(X, Ys, Rest),
    '$perm_go'(Xs, Rest).

flatten(Nested, Flat) :-
    '$flatten_dl'(Nested, Flat, []).

'$flatten_dl'(X, [X|T], T) :-
    var(X),
    !.
'$flatten_dl'([], T, T) :- !.
'$flatten_dl'([H|Ts], S0, S) :-
    !,
    '$flatten_dl'(H, S0, S1),
    '$flatten_dl'(Ts, S1, S).
'$flatten_dl'(X, [X|T], T).

% ============================================================================
% Numeric list aggregations & range generators
% ============================================================================

sum_list(List, Sum) :-
    '$sum_list_acc'(List, 0, Sum).

'$sum_list_acc'([], Acc, Acc).
'$sum_list_acc'([X|Xs], Acc, Sum) :-
    Acc1 is Acc + X,
    '$sum_list_acc'(Xs, Acc1, Sum).

max_list([H|T], Max) :-
    '$max_list_acc'(T, H, Max).

'$max_list_acc'([], Max, Max).
'$max_list_acc'([X|Xs], Cur, Max) :-
    (   X > Cur
    ->  '$max_list_acc'(Xs, X, Max)
    ;   '$max_list_acc'(Xs, Cur, Max)
    ).

min_list([H|T], Min) :-
    '$min_list_acc'(T, H, Min).

'$min_list_acc'([], Min, Min).
'$min_list_acc'([X|Xs], Cur, Min) :-
    (   X < Cur
    ->  '$min_list_acc'(Xs, X, Min)
    ;   '$min_list_acc'(Xs, Cur, Min)
    ).

numlist(Low, High, List) :-
    (   var(Low)
    ->  throw(error(instantiation_error, 'numlist/3'))
    ;   integer(Low)
    ->  true
    ;   throw(error(type_error(integer, Low), 'numlist/3'))
    ),
    (   var(High)
    ->  throw(error(instantiation_error, 'numlist/3'))
    ;   integer(High)
    ->  true
    ;   throw(error(type_error(integer, High), 'numlist/3'))
    ),
    Low =< High,
    '$numlist_go'(Low, High, List).

'$numlist_go'(N, High, [N]) :-
    N =:= High,
    !.
'$numlist_go'(N, High, [N|Rest]) :-
    N < High,
    N1 is N + 1,
    '$numlist_go'(N1, High, Rest).

between(Low, High, Value) :-
    (   var(Low)
    ->  throw(error(instantiation_error, 'between/3'))
    ;   integer(Low)
    ->  true
    ;   throw(error(type_error(integer, Low), 'between/3'))
    ),
    (   var(High)
    ->  throw(error(instantiation_error, 'between/3'))
    ;   High == inf
    ->  true
    ;   integer(High)
    ->  true
    ;   throw(error(type_error(integer, High), 'between/3'))
    ),
    (   var(Value)
    ->  (   High == inf
        ->  '$between_inf'(Low, Value)
        ;   Low =< High,
            '$between_gen'(Low, High, Value)
        )
    ;   integer(Value)
    ->  Low =< Value,
        (   High == inf
        ->  true
        ;   Value =< High
        )
    ;   throw(error(type_error(integer, Value), 'between/3'))
    ).

'$between_gen'(Low, _High, Low).
'$between_gen'(Low, High, Val) :-
    Low < High,
    Next is Low + 1,
    '$between_gen'(Next, High, Val).

'$between_inf'(Low, Low).
'$between_inf'(Low, Val) :-
    Next is Low + 1,
    '$between_inf'(Next, Val).

% ============================================================================
% Higher-order list predicates: maplist/2..4, include/3, exclude/3, foldl/4,5, forall/2
% ============================================================================

maplist(_Goal, []).
maplist(Goal, [X|Xs]) :-
    call(Goal, X),
    maplist(Goal, Xs).

maplist(_Goal, [], []).
maplist(Goal, [X|Xs], [Y|Ys]) :-
    call(Goal, X, Y),
    maplist(Goal, Xs, Ys).

maplist(_Goal, [], [], []).
maplist(Goal, [X|Xs], [Y|Ys], [Z|Zs]) :-
    call(Goal, X, Y, Z),
    maplist(Goal, Xs, Ys, Zs).

include(_Goal, [], []).
include(Goal, [X|Xs], Out) :-
    (   call(Goal, X)
    ->  Out = [X|Rest]
    ;   Out = Rest
    ),
    include(Goal, Xs, Rest).

exclude(_Goal, [], []).
exclude(Goal, [X|Xs], Out) :-
    (   call(Goal, X)
    ->  Out = Rest
    ;   Out = [X|Rest]
    ),
    exclude(Goal, Xs, Rest).

foldl(_Goal, [], V, V).
foldl(Goal, [X|Xs], V0, V) :-
    call(Goal, X, V0, V1),
    foldl(Goal, Xs, V1, V).

foldl(_Goal, [], [], V, V).
foldl(Goal, [X|Xs], [Y|Ys], V0, V) :-
    call(Goal, X, Y, V0, V1),
    foldl(Goal, Xs, Ys, V1, V).

forall(Cond, Action) :-
    \+ ( call(Cond), \+ call(Action) ).
