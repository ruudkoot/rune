% ISO/IEC 13211-1:1995 (TC1/TC2/TC3) & ISO/IEC TS 13211-3:2025 Core Library
% Strict ISO Prolog boot library for rprolog.

:- dynamic('$findall_store'/1).

% ============================================================================
% Internal ISO utility helpers ($-prefixed to keep ISO namespace clean)
% ============================================================================

'$iso_member'(X, [X|_]).
'$iso_member'(X, [_|T]) :-
    '$iso_member'(X, T).

'$iso_append'([], Ys, Ys).
'$iso_append'([X|Xs], Ys, [X|Zs]) :-
    '$iso_append'(Xs, Ys, Zs).

'$iso_var_member'(V, [H|T]) :-
    (   V == H
    ->  true
    ;   '$iso_var_member'(V, T)
    ).

'$iso_check_callable'(Goal, Ctx) :-
    (   var(Goal)
    ->  throw(error(instantiation_error, Ctx))
    ;   callable(Goal)
    ->  true
    ;   throw(error(type_error(callable, Goal), Ctx))
    ).

'$iso_check_partial_list'(X, Ctx) :-
    (   var(X)
    ->  true
    ;   acyclic_term(X)
    ->  '$iso_check_partial_list_walk'(X, X, Ctx)
    ;   throw(error(type_error(list, X), Ctx))
    ).

'$iso_check_partial_list_walk'(X, _Orig, _Ctx) :-
    var(X),
    !.
'$iso_check_partial_list_walk'([], _Orig, _Ctx) :-
    !.
'$iso_check_partial_list_walk'([_|T], Orig, Ctx) :-
    !,
    '$iso_check_partial_list_walk'(T, Orig, Ctx).
'$iso_check_partial_list_walk'(_Other, Orig, Ctx) :-
    throw(error(type_error(list, Orig), Ctx)).

'$iso_check_atom_or_var'(X, Ctx) :-
    (   var(X)
    ->  true
    ;   atom(X)
    ->  true
    ;   throw(error(type_error(atom, X), Ctx))
    ).

'$iso_check_char_or_var'(X, Ctx) :-
    (   var(X)
    ->  true
    ;   atom(X),
        atom_length(X, 1)
    ->  true
    ;   throw(error(type_error(character, X), Ctx))
    ).

'$iso_check_nonneg_int_or_var'(X, Ctx) :-
    (   var(X)
    ->  true
    ;   integer(X)
    ->  (   X >= 0
        ->  true
        ;   throw(error(domain_error(not_less_than_zero, X), Ctx))
        )
    ;   throw(error(type_error(integer, X), Ctx))
    ).

'$iso_strip_module'(Term, DefaultMod, Mod, Inner, Ctx) :-
    (   var(Term)
    ->  throw(error(instantiation_error, Ctx))
    ;   Term = M:G
    ->  (   var(M)
        ->  throw(error(instantiation_error, Ctx))
        ;   atom(M)
        ->  '$iso_strip_module'(G, M, Mod, Inner, Ctx)
        ;   throw(error(type_error(atom, M), Ctx))
        )
    ;   Mod = DefaultMod,
        Inner = Term
    ).

'$iso_make_pi'(user, Name, Arity, Name/Arity) :- !.
'$iso_make_pi'(Mod, Name, Arity, Mod:Name/Arity).

'$iso_goal_pi_arg1'(Mod, Goal, PI, Arg1) :-
    functor(Goal, Name, Arity),
    '$iso_make_pi'(Mod, Name, Arity, PI),
    (   Arity > 0
    ->  arg(1, Goal, Arg1)
    ;   true
    ).

% ============================================================================
% Control constructs & meta-call (ISO 7.8, 8.15)
% ============================================================================

false :- fail.

once(Goal) :-
    call(Goal),
    !.

repeat.
repeat :-
    repeat.

\+(Goal) :-
    (   call(Goal)
    ->  fail
    ;   true
    ).

% Exact ISO cut-barrier meta-interpreter for call/1:
% `!` inside `call/1` cuts choice points within that `call/1` scope
% (passing transparently through `,`, `;`, `->` then/else branches)
% without cutting choice points outside `call/1` or inside goals after `!`.

call(Goal) :-
    '$iso_check_callable'(Goal, 'call/1'),
    '$call_with_cut'(Goal, user).

call(Closure, A1) :-
    '$call_extend'(Closure, [A1], 'call/2', Goal),
    call(Goal).

call(Closure, A1, A2) :-
    '$call_extend'(Closure, [A1, A2], 'call/3', Goal),
    call(Goal).

call(Closure, A1, A2, A3) :-
    '$call_extend'(Closure, [A1, A2, A3], 'call/4', Goal),
    call(Goal).

call(Closure, A1, A2, A3, A4) :-
    '$call_extend'(Closure, [A1, A2, A3, A4], 'call/5', Goal),
    call(Goal).

call(Closure, A1, A2, A3, A4, A5) :-
    '$call_extend'(Closure, [A1, A2, A3, A4, A5], 'call/6', Goal),
    call(Goal).

call(Closure, A1, A2, A3, A4, A5, A6) :-
    '$call_extend'(Closure, [A1, A2, A3, A4, A5, A6], 'call/7', Goal),
    call(Goal).

call(Closure, A1, A2, A3, A4, A5, A6, A7) :-
    '$call_extend'(Closure, [A1, A2, A3, A4, A5, A6, A7], 'call/8', Goal),
    call(Goal).

'$call_extend'(Closure, Extra, Ctx, Goal) :-
    (   var(Closure)
    ->  throw(error(instantiation_error, Ctx))
    ;   Closure = M:Inner
    ->  (   var(M)
        ->  throw(error(instantiation_error, Ctx))
        ;   atom(M)
        ->  '$call_extend'(Inner, Extra, Ctx, InnerGoal),
            Goal = M:InnerGoal
        ;   throw(error(type_error(atom, M), Ctx))
        )
    ;   callable(Closure)
    ->  Closure =.. [F|Args0],
        '$iso_append'(Args0, Extra, Args),
        Goal =.. [F|Args]
    ;   throw(error(type_error(callable, Closure), Ctx))
    ).

'$call_with_cut'(Goal, Mod) :-
    '$call_step'(Goal, Mod, [], Rem, DidCut),
    (   DidCut == yes
    ->  !,
        '$call_with_cut_list'(Rem)
    ;   true
    ).

'$call_with_cut_list'([]) :-
    !.
'$call_with_cut_list'([M-G|Gs]) :-
    '$call_step'(G, M, Gs, Rem, DidCut),
    (   DidCut == yes
    ->  !,
        '$call_with_cut_list'(Rem)
    ;   true
    ).

'$call_step'(Goal, _Mod, _Cont, _Rem, _DidCut) :-
    var(Goal),
    !,
    throw(error(instantiation_error, 'call/1')).
'$call_step'(true, _Mod, Cont, Rem, DidCut) :-
    !,
    '$call_cont'(Cont, Rem, DidCut).
'$call_step'(fail, _Mod, _Cont, _Rem, _DidCut) :-
    !,
    fail.
'$call_step'(false, _Mod, _Cont, _Rem, _DidCut) :-
    !,
    fail.
'$call_step'(!, _Mod, Cont, Cont, yes) :-
    !.
'$call_step'((A, B), Mod, Cont, Rem, DidCut) :-
    !,
    '$call_step'(A, Mod, [Mod-B|Cont], Rem, DidCut).
'$call_step'((Cond -> Then ; Else), Mod, Cont, Rem, DidCut) :-
    !,
    (   '$call_with_cut'(Cond, Mod)
    ->  '$call_step'(Then, Mod, Cont, Rem, DidCut)
    ;   '$call_step'(Else, Mod, Cont, Rem, DidCut)
    ).
'$call_step'((Cond -> Then), Mod, Cont, Rem, DidCut) :-
    !,
    (   '$call_with_cut'(Cond, Mod)
    ->  '$call_step'(Then, Mod, Cont, Rem, DidCut)
    ).
'$call_step'((A ; B), Mod, Cont, Rem, DidCut) :-
    !,
    (   '$call_step'(A, Mod, Cont, Rem, DidCut)
    ;   '$call_step'(B, Mod, Cont, Rem, DidCut)
    ).
'$call_step'(\+(A), Mod, Cont, Rem, DidCut) :-
    !,
    (   '$call_with_cut'(A, Mod)
    ->  fail
    ;   '$call_cont'(Cont, Rem, DidCut)
    ).
'$call_step'(catch(G, Ball, Recovery), Mod, Cont, Rem, DidCut) :-
    !,
    catch('$call_with_cut'(G, Mod), Ball, '$call_with_cut'(Recovery, Mod)),
    '$call_cont'(Cont, Rem, DidCut).
'$call_step'(throw(Ball), _Mod, _Cont, _Rem, _DidCut) :-
    !,
    throw(Ball).
'$call_step'(M:G, _Mod, Cont, Rem, DidCut) :-
    !,
    (   var(M)
    ->  throw(error(instantiation_error, 'call/1'))
    ;   atom(M)
    ->  '$call_step'(G, M, Cont, Rem, DidCut)
    ;   throw(error(type_error(atom, M), 'call/1'))
    ).
'$call_step'(Goal, Mod, Cont, Rem, DidCut) :-
    (   callable(Goal)
    ->  '$call_leaf'(Mod, Goal),
        '$call_cont'(Cont, Rem, DidCut)
    ;   throw(error(type_error(callable, Goal), 'call/1'))
    ).

'$call_cont'([], [], no) :-
    !.
'$call_cont'([M-G|Gs], Rem, DidCut) :-
    '$call_step'(G, M, Gs, Rem, DidCut).

'$call_leaf'(Mod, Goal) :-
    (   '$is_builtin_goal'(Goal)
    ->  '$call_builtin'(Goal)
    ;   '$call_leaf_user'(Mod, Goal)
    ).

'$is_builtin_goal'(_ = _).
'$is_builtin_goal'(_ \= _).
'$is_builtin_goal'(unify_with_occurs_check(_, _)).
'$is_builtin_goal'(var(_)).
'$is_builtin_goal'(nonvar(_)).
'$is_builtin_goal'(atom(_)).
'$is_builtin_goal'(integer(_)).
'$is_builtin_goal'(float(_)).
'$is_builtin_goal'(number(_)).
'$is_builtin_goal'(atomic(_)).
'$is_builtin_goal'(compound(_)).
'$is_builtin_goal'(callable(_)).
'$is_builtin_goal'(ground(_)).
'$is_builtin_goal'(acyclic_term(_)).
'$is_builtin_goal'(_ == _).
'$is_builtin_goal'(_ \== _).
'$is_builtin_goal'(_ @< _).
'$is_builtin_goal'(_ @=< _).
'$is_builtin_goal'(_ @> _).
'$is_builtin_goal'(_ @>= _).
'$is_builtin_goal'(compare(_, _, _)).
'$is_builtin_goal'(sort(_, _)).
'$is_builtin_goal'(keysort(_, _)).
'$is_builtin_goal'(functor(_, _, _)).
'$is_builtin_goal'(arg(_, _, _)).
'$is_builtin_goal'(_ =.. _).
'$is_builtin_goal'(copy_term(_, _)).
'$is_builtin_goal'(subsumes_term(_, _)).
'$is_builtin_goal'(term_variables(_, _)).
'$is_builtin_goal'(_ is _).
'$is_builtin_goal'(_ =:= _).
'$is_builtin_goal'(_ =\= _).
'$is_builtin_goal'(_ < _).
'$is_builtin_goal'(_ =< _).
'$is_builtin_goal'(_ > _).
'$is_builtin_goal'(_ >= _).
'$is_builtin_goal'(once(_)).
'$is_builtin_goal'(repeat).
'$is_builtin_goal'(call(_)).
'$is_builtin_goal'(call(_, _)).
'$is_builtin_goal'(call(_, _, _)).
'$is_builtin_goal'(call(_, _, _, _)).
'$is_builtin_goal'(call(_, _, _, _, _)).
'$is_builtin_goal'(call(_, _, _, _, _, _)).
'$is_builtin_goal'(call(_, _, _, _, _, _, _)).
'$is_builtin_goal'(call(_, _, _, _, _, _, _, _)).
'$is_builtin_goal'(findall(_, _, _)).
'$is_builtin_goal'(bagof(_, _, _)).
'$is_builtin_goal'(setof(_, _, _)).
'$is_builtin_goal'(phrase(_, _)).
'$is_builtin_goal'(phrase(_, _, _)).
'$is_builtin_goal'(asserta(_)).
'$is_builtin_goal'(assertz(_)).
'$is_builtin_goal'(retract(_)).
'$is_builtin_goal'(retractall(_)).
'$is_builtin_goal'(abolish(_)).
'$is_builtin_goal'(clause(_, _)).
'$is_builtin_goal'(current_predicate(_)).
'$is_builtin_goal'(atom_length(_, _)).
'$is_builtin_goal'(atom_concat(_, _, _)).
'$is_builtin_goal'(sub_atom(_, _, _, _, _)).
'$is_builtin_goal'(atom_chars(_, _)).
'$is_builtin_goal'(atom_codes(_, _)).
'$is_builtin_goal'(char_code(_, _)).
'$is_builtin_goal'(number_chars(_, _)).
'$is_builtin_goal'(number_codes(_, _)).
'$is_builtin_goal'(set_prolog_flag(_, _)).
'$is_builtin_goal'(current_prolog_flag(_, _)).
'$is_builtin_goal'(op(_, _, _)).
'$is_builtin_goal'(current_op(_, _, _)).
'$is_builtin_goal'(char_conversion(_, _)).
'$is_builtin_goal'(current_char_conversion(_, _)).
'$is_builtin_goal'(halt).
'$is_builtin_goal'(halt(_)).
'$is_builtin_goal'(current_input(_)).
'$is_builtin_goal'(current_output(_)).
'$is_builtin_goal'(set_input(_)).
'$is_builtin_goal'(set_output(_)).
'$is_builtin_goal'(open(_, _, _)).
'$is_builtin_goal'(open(_, _, _, _)).
'$is_builtin_goal'(close(_)).
'$is_builtin_goal'(close(_, _)).
'$is_builtin_goal'(flush_output).
'$is_builtin_goal'(flush_output(_)).
'$is_builtin_goal'(at_end_of_stream).
'$is_builtin_goal'(at_end_of_stream(_)).
'$is_builtin_goal'(set_stream_position(_, _)).
'$is_builtin_goal'(stream_property(_, _)).
'$is_builtin_goal'(get_char(_)).
'$is_builtin_goal'(get_char(_, _)).
'$is_builtin_goal'(get_code(_)).
'$is_builtin_goal'(get_code(_, _)).
'$is_builtin_goal'(peek_char(_)).
'$is_builtin_goal'(peek_char(_, _)).
'$is_builtin_goal'(peek_code(_)).
'$is_builtin_goal'(peek_code(_, _)).
'$is_builtin_goal'(put_char(_)).
'$is_builtin_goal'(put_char(_, _)).
'$is_builtin_goal'(put_code(_)).
'$is_builtin_goal'(put_code(_, _)).
'$is_builtin_goal'(nl).
'$is_builtin_goal'(nl(_)).
'$is_builtin_goal'(get_byte(_)).
'$is_builtin_goal'(get_byte(_, _)).
'$is_builtin_goal'(peek_byte(_)).
'$is_builtin_goal'(peek_byte(_, _)).
'$is_builtin_goal'(put_byte(_)).
'$is_builtin_goal'(put_byte(_, _)).
'$is_builtin_goal'(read(_)).
'$is_builtin_goal'(read(_, _)).
'$is_builtin_goal'(read_term(_, _)).
'$is_builtin_goal'(read_term(_, _, _)).
'$is_builtin_goal'(write(_)).
'$is_builtin_goal'(write(_, _)).
'$is_builtin_goal'(writeq(_)).
'$is_builtin_goal'(writeq(_, _)).
'$is_builtin_goal'(write_canonical(_)).
'$is_builtin_goal'(write_canonical(_, _)).
'$is_builtin_goal'(write_term(_, _)).
'$is_builtin_goal'(write_term(_, _, _)).

'$call_leaf_user'(Mod, Goal) :-
    '$iso_goal_pi_arg1'(Mod, Goal, PI, _Arg1),
    '$db_predicate_properties'(PI, Props),
    (   '$iso_member'(dynamic, Props)
    ->  '$call_dynamic'(Mod, Goal)
    ;   '$call_compiled'(Mod, Goal)
    ).

% Dispatch known ISO Core built-in goals inside call/1..N.
'$call_builtin'(A = B) :- !, A = B.
'$call_builtin'(A \= B) :- !, A \= B.
'$call_builtin'(unify_with_occurs_check(A, B)) :- !, unify_with_occurs_check(A, B).
'$call_builtin'(var(X)) :- !, var(X).
'$call_builtin'(nonvar(X)) :- !, nonvar(X).
'$call_builtin'(atom(X)) :- !, atom(X).
'$call_builtin'(integer(X)) :- !, integer(X).
'$call_builtin'(float(X)) :- !, float(X).
'$call_builtin'(number(X)) :- !, number(X).
'$call_builtin'(atomic(X)) :- !, atomic(X).
'$call_builtin'(compound(X)) :- !, compound(X).
'$call_builtin'(callable(X)) :- !, callable(X).
'$call_builtin'(ground(X)) :- !, ground(X).
'$call_builtin'(acyclic_term(X)) :- !, acyclic_term(X).
'$call_builtin'(A == B) :- !, A == B.
'$call_builtin'(A \== B) :- !, A \== B.
'$call_builtin'(A @< B) :- !, A @< B.
'$call_builtin'(A @=< B) :- !, A @=< B.
'$call_builtin'(A @> B) :- !, A @> B.
'$call_builtin'(A @>= B) :- !, A @>= B.
'$call_builtin'(compare(O, A, B)) :- !, compare(O, A, B).
'$call_builtin'(sort(A, B)) :- !, sort(A, B).
'$call_builtin'(keysort(A, B)) :- !, keysort(A, B).
'$call_builtin'(functor(T, F, N)) :- !, functor(T, F, N).
'$call_builtin'(arg(N, T, A)) :- !, arg(N, T, A).
'$call_builtin'(T =.. L) :- !, T =.. L.
'$call_builtin'(copy_term(A, B)) :- !, copy_term(A, B).
'$call_builtin'(subsumes_term(G, S)) :- !, subsumes_term(G, S).
'$call_builtin'(term_variables(T, Vs)) :- !, term_variables(T, Vs).
'$call_builtin'(X is E) :- !, X is E.
'$call_builtin'(A =:= B) :- !, A =:= B.
'$call_builtin'(A =\= B) :- !, A =\= B.
'$call_builtin'(A < B) :- !, A < B.
'$call_builtin'(A =< B) :- !, A =< B.
'$call_builtin'(A > B) :- !, A > B.
'$call_builtin'(A >= B) :- !, A >= B.
'$call_builtin'(once(G)) :- !, once(G).
'$call_builtin'(repeat) :- !, repeat.
'$call_builtin'(call(G)) :- !, call(G).
'$call_builtin'(call(G, A1)) :- !, call(G, A1).
'$call_builtin'(call(G, A1, A2)) :- !, call(G, A1, A2).
'$call_builtin'(call(G, A1, A2, A3)) :- !, call(G, A1, A2, A3).
'$call_builtin'(call(G, A1, A2, A3, A4)) :- !, call(G, A1, A2, A3, A4).
'$call_builtin'(call(G, A1, A2, A3, A4, A5)) :- !, call(G, A1, A2, A3, A4, A5).
'$call_builtin'(call(G, A1, A2, A3, A4, A5, A6)) :- !, call(G, A1, A2, A3, A4, A5, A6).
'$call_builtin'(call(G, A1, A2, A3, A4, A5, A6, A7)) :- !, call(G, A1, A2, A3, A4, A5, A6, A7).
'$call_builtin'(findall(T, G, L)) :- !, findall(T, G, L).
'$call_builtin'(bagof(T, G, L)) :- !, bagof(T, G, L).
'$call_builtin'(setof(T, G, L)) :- !, setof(T, G, L).
'$call_builtin'(phrase(G, S0)) :- !, phrase(G, S0).
'$call_builtin'(phrase(G, S0, S)) :- !, phrase(G, S0, S).
'$call_builtin'(asserta(C)) :- !, asserta(C).
'$call_builtin'(assertz(C)) :- !, assertz(C).
'$call_builtin'(retract(C)) :- !, retract(C).
'$call_builtin'(retractall(H)) :- !, retractall(H).
'$call_builtin'(abolish(PI)) :- !, abolish(PI).
'$call_builtin'(clause(H, B)) :- !, clause(H, B).
'$call_builtin'(current_predicate(PI)) :- !, current_predicate(PI).
'$call_builtin'(atom_length(A, N)) :- !, atom_length(A, N).
'$call_builtin'(atom_concat(A, B, C)) :- !, atom_concat(A, B, C).
'$call_builtin'(sub_atom(A, B, L, Af, S)) :- !, sub_atom(A, B, L, Af, S).
'$call_builtin'(atom_chars(A, Cs)) :- !, atom_chars(A, Cs).
'$call_builtin'(atom_codes(A, Cs)) :- !, atom_codes(A, Cs).
'$call_builtin'(char_code(Ch, C)) :- !, char_code(Ch, C).
'$call_builtin'(number_chars(N, Cs)) :- !, number_chars(N, Cs).
'$call_builtin'(number_codes(N, Cs)) :- !, number_codes(N, Cs).
'$call_builtin'(set_prolog_flag(F, V)) :- !, set_prolog_flag(F, V).
'$call_builtin'(current_prolog_flag(F, V)) :- !, current_prolog_flag(F, V).
'$call_builtin'(op(P, F, N)) :- !, op(P, F, N).
'$call_builtin'(current_op(P, F, N)) :- !, current_op(P, F, N).
'$call_builtin'(char_conversion(C1, C2)) :- !, char_conversion(C1, C2).
'$call_builtin'(current_char_conversion(C1, C2)) :- !, current_char_conversion(C1, C2).
'$call_builtin'(halt) :- !, halt.
'$call_builtin'(halt(N)) :- !, halt(N).
'$call_builtin'(current_input(S)) :- !, current_input(S).
'$call_builtin'(current_output(S)) :- !, current_output(S).
'$call_builtin'(set_input(S)) :- !, set_input(S).
'$call_builtin'(set_output(S)) :- !, set_output(S).
'$call_builtin'(open(F, M, S)) :- !, open(F, M, S).
'$call_builtin'(open(F, M, S, O)) :- !, open(F, M, S, O).
'$call_builtin'(close(S)) :- !, close(S).
'$call_builtin'(close(S, O)) :- !, close(S, O).
'$call_builtin'(flush_output) :- !, flush_output.
'$call_builtin'(flush_output(S)) :- !, flush_output(S).
'$call_builtin'(at_end_of_stream) :- !, at_end_of_stream.
'$call_builtin'(at_end_of_stream(S)) :- !, at_end_of_stream(S).
'$call_builtin'(set_stream_position(S, P)) :- !, set_stream_position(S, P).
'$call_builtin'(stream_property(S, P)) :- !, stream_property(S, P).
'$call_builtin'(get_char(C)) :- !, get_char(C).
'$call_builtin'(get_char(S, C)) :- !, get_char(S, C).
'$call_builtin'(get_code(C)) :- !, get_code(C).
'$call_builtin'(get_code(S, C)) :- !, get_code(S, C).
'$call_builtin'(peek_char(C)) :- !, peek_char(C).
'$call_builtin'(peek_char(S, C)) :- !, peek_char(S, C).
'$call_builtin'(peek_code(C)) :- !, peek_code(C).
'$call_builtin'(peek_code(S, C)) :- !, peek_code(S, C).
'$call_builtin'(put_char(C)) :- !, put_char(C).
'$call_builtin'(put_char(S, C)) :- !, put_char(S, C).
'$call_builtin'(put_code(C)) :- !, put_code(C).
'$call_builtin'(put_code(S, C)) :- !, put_code(S, C).
'$call_builtin'(nl) :- !, nl.
'$call_builtin'(nl(S)) :- !, nl(S).
'$call_builtin'(get_byte(B)) :- !, get_byte(B).
'$call_builtin'(get_byte(S, B)) :- !, get_byte(S, B).
'$call_builtin'(peek_byte(B)) :- !, peek_byte(B).
'$call_builtin'(peek_byte(S, B)) :- !, peek_byte(S, B).
'$call_builtin'(put_byte(B)) :- !, put_byte(B).
'$call_builtin'(put_byte(S, B)) :- !, put_byte(S, B).
'$call_builtin'(read(T)) :- !, read(T).
'$call_builtin'(read(S, T)) :- !, read(S, T).
'$call_builtin'(read_term(T, O)) :- !, read_term(T, O).
'$call_builtin'(read_term(S, T, O)) :- !, read_term(S, T, O).
'$call_builtin'(write(T)) :- !, write(T).
'$call_builtin'(write(S, T)) :- !, write(S, T).
'$call_builtin'(writeq(T)) :- !, writeq(T).
'$call_builtin'(writeq(S, T)) :- !, writeq(S, T).
'$call_builtin'(write_canonical(T)) :- !, write_canonical(T).
'$call_builtin'(write_canonical(S, T)) :- !, write_canonical(S, T).
'$call_builtin'(write_term(T, O)) :- !, write_term(T, O).
'$call_builtin'(write_term(S, T, O)) :- !, write_term(S, T, O).

% ============================================================================
% Dynamic-clause Logical Update View meta-interpreter (ISO 7.5.4)
% ============================================================================

'$call_dynamic'(Mod, Goal) :-
    '$iso_goal_pi_arg1'(Mod, Goal, PI, Arg1),
    '$db_snapshot'(PI, Arg1, Clauses),
    '$exec_dynamic_clauses'(Clauses, Mod, Goal).

'$exec_dynamic_clauses'([clause(_Id, Head, Body)], Mod, Goal) :-
    !,
    Goal = Head,
    '$call_with_cut'(Body, Mod).
'$exec_dynamic_clauses'([clause(_Id, Head, Body)|Rest], Mod, Goal) :-
    (   Goal = Head,
        '$call_step'(Body, Mod, [], Rem, DidCut),
        (   DidCut == yes
        ->  !,
            '$call_with_cut_list'(Rem)
        ;   true
        )
    ;   '$exec_dynamic_clauses'(Rest, Mod, Goal)
    ).

% ============================================================================
% Clause retrieval & dynamic database predicates (ISO 8.8, 8.9)
% ============================================================================

clause(Head, Body) :-
    '$iso_strip_module'(Head, user, Mod, RawHead, 'clause/2'),
    '$iso_check_callable'(RawHead, 'clause/2'),
    (   var(Body)
    ->  true
    ;   callable(Body)
    ->  true
    ;   throw(error(type_error(callable, Body), 'clause/2'))
    ),
    '$iso_goal_pi_arg1'(Mod, RawHead, PI, Arg1),
    '$db_predicate_properties'(PI, Props),
    (   ( '$iso_member'(static, Props) ; '$iso_member'(built_in, Props) )
    ->  throw(error(permission_error(access, private_procedure, PI), 'clause/2'))
    ;   true
    ),
    '$db_snapshot'(PI, Arg1, Clauses),
    '$iso_member'(clause(_Id, H, B), Clauses),
    RawHead = H,
    Body = B.

retract(Clause) :-
    '$iso_split_clause'(Clause, user, Mod, Head, Body, 'retract/1'),
    '$iso_goal_pi_arg1'(Mod, Head, PI, Arg1),
    '$db_predicate_properties'(PI, Props),
    (   ( '$iso_member'(static, Props) ; '$iso_member'(built_in, Props) )
    ->  throw(error(permission_error(modify, static_procedure, PI), 'retract/1'))
    ;   true
    ),
    '$db_snapshot'(PI, Arg1, Clauses),
    '$iso_member'(clause(Id, H, B), Clauses),
    Head = H,
    Body = B,
    '$db_retract_id'(PI, Id).

retractall(Head) :-
    '$iso_strip_module'(Head, user, Mod, RawHead, 'retractall/1'),
    '$iso_check_callable'(RawHead, 'retractall/1'),
    '$iso_goal_pi_arg1'(Mod, RawHead, PI, Arg1),
    '$db_predicate_properties'(PI, Props),
    (   ( '$iso_member'(static, Props) ; '$iso_member'(built_in, Props) )
    ->  throw(error(permission_error(modify, static_procedure, PI), 'retractall/1'))
    ;   true
    ),
    '$db_snapshot'(PI, Arg1, Clauses),
    '$retractall_loop'(Clauses, PI, RawHead).

'$retractall_loop'([], _PI, _Head).
'$retractall_loop'([clause(Id, H, _B)|Rest], PI, Head) :-
    (   \+ \+ (Head = H)
    ->  (   '$db_retract_id'(PI, Id)
        ->  true
        ;   true
        )
    ;   true
    ),
    '$retractall_loop'(Rest, PI, Head).

abolish(PI) :-
    '$db_abolish'(PI).

current_predicate(PI) :-
    '$iso_check_pi_pattern'(PI, 'current_predicate/1'),
    '$db_current_predicates'(PIs),
    (   nonvar(PI),
        PI = user:Inner
    ->  '$iso_member'(Inner, PIs)
    ;   '$iso_member'(PI, PIs)
    ).

'$iso_split_clause'(Clause, DefaultMod, Mod, Head, Body, Ctx) :-
    '$iso_strip_module'(Clause, DefaultMod, Mod0, Inner, Ctx),
    (   Inner = (RawHead :- B)
    ->  '$iso_strip_module'(RawHead, Mod0, Mod, Head, Ctx),
        '$iso_check_callable'(Head, Ctx),
        Body = B
    ;   Mod = Mod0,
        Head = Inner,
        '$iso_check_callable'(Head, Ctx),
        Body = true
    ).

'$iso_check_pi_pattern'(PI, _Ctx) :-
    var(PI),
    !.
'$iso_check_pi_pattern'(Mod:Inner, Ctx) :-
    !,
    '$iso_check_atom_or_var'(Mod, Ctx),
    (   Mod == user
    ->  '$iso_check_pi_inner'(Inner, Inner, Ctx)
    ;   '$iso_check_pi_inner'(Inner, Mod:Inner, Ctx)
    ).
'$iso_check_pi_pattern'(PI, Ctx) :-
    '$iso_check_pi_inner'(PI, PI, Ctx).

'$iso_check_pi_inner'(Inner, _Orig, _Ctx) :-
    var(Inner),
    !.
'$iso_check_pi_inner'(Name/Arity, Orig, Ctx) :-
    !,
    (   ( var(Name) ; atom(Name) )
    ->  true
    ;   throw(error(type_error(predicate_indicator, Orig), Ctx))
    ),
    (   var(Arity)
    ->  true
    ;   integer(Arity)
    ->  (   Arity >= 0
        ->  true
        ;   throw(error(type_error(predicate_indicator, Orig), Ctx))
        )
    ;   throw(error(type_error(predicate_indicator, Orig), Ctx))
    ).
'$iso_check_pi_inner'(_Other, Orig, Ctx) :-
    throw(error(type_error(predicate_indicator, Orig), Ctx)).

% ============================================================================
% All-solutions predicates (ISO 8.10: findall/3, bagof/3, setof/3)
% ============================================================================

findall(Template, Goal, Instances) :-
    '$iso_check_callable'(Goal, 'findall/3'),
    '$iso_check_partial_list'(Instances, 'findall/3'),
    asserta('$findall_store'('$findall_mark')),
    catch(
        (   call(Goal),
            asserta('$findall_store'('$findall_item'(Template))),
            fail
        ;   true
        ),
        Ball,
        (   '$findall_cleanup',
            throw(Ball)
        )
    ),
    '$findall_collect'([], Collected),
    Instances = Collected.

'$findall_collect'(Acc, Result) :-
    retract('$findall_store'(Entry)),
    !,
    (   Entry == '$findall_mark'
    ->  Result = Acc
    ;   Entry = '$findall_item'(Item),
        '$findall_collect'([Item|Acc], Result)
    ).

'$findall_cleanup' :-
    retract('$findall_store'(Entry)),
    !,
    (   Entry == '$findall_mark'
    ->  true
    ;   '$findall_cleanup'
    ).
'$findall_cleanup'.

bagof(Template, Goal, Instances) :-
    '$iso_check_partial_list'(Instances, 'bagof/3'),
    '$bagof_core'(Template, Goal, bagof, 'bagof/3', Instances).

setof(Template, Goal, Instances) :-
    '$iso_check_partial_list'(Instances, 'setof/3'),
    '$bagof_core'(Template, Goal, setof, 'setof/3', Instances).

'$bagof_core'(Template, Goal, Mode, Ctx, Instances) :-
    '$strip_existential'(Goal, [], ExistVars, RawGoal),
    '$iso_check_callable'(RawGoal, Ctx),
    term_variables(Template, TemplVars),
    term_variables(RawGoal, GoalVars),
    '$iso_append'(TemplVars, ExistVars, BoundVars),
    '$free_witness_vars'(GoalVars, BoundVars, FreeVars),
    (   FreeVars == []
    ->  findall(Template, RawGoal, RawList),
        RawList \== [],
        '$bagof_finalize'(Mode, RawList, Instances)
    ;   Witness =.. ['$witness'|FreeVars],
        findall(Key-(Witness-Template),
                ( call(RawGoal), '$canonical_witness_key'(Witness, Key) ),
                Keyed),
        Keyed \== [],
        keysort(Keyed, Sorted),
        '$bagof_pick_group'(Sorted, Witness, RawGroup),
        '$bagof_finalize'(Mode, RawGroup, Instances)
    ).

'$strip_existential'(Goal, Acc, Acc, Goal) :-
    var(Goal),
    !.
'$strip_existential'(Vars^Inner, Acc, ExistVars, RawGoal) :-
    !,
    term_variables(Vars, Vs),
    '$iso_append'(Vs, Acc, Acc1),
    '$strip_existential'(Inner, Acc1, ExistVars, RawGoal).
'$strip_existential'(M:(Vars^Inner), Acc, ExistVars, M:RawGoal) :-
    atom(M),
    !,
    term_variables(Vars, Vs),
    '$iso_append'(Vs, Acc, Acc1),
    '$strip_existential'(Inner, Acc1, ExistVars, RawGoal).
'$strip_existential'(Goal, Acc, Acc, Goal).

'$free_witness_vars'([], _Bound, []).
'$free_witness_vars'([V|Vs], Bound, Free) :-
    (   '$iso_var_member'(V, Bound)
    ->  '$free_witness_vars'(Vs, Bound, Free)
    ;   Free = [V|Rest],
        '$free_witness_vars'(Vs, Bound, Rest)
    ).

'$canonical_witness_key'(Witness, Key) :-
    copy_term(Witness, Key),
    term_variables(Key, Vars),
    '$number_witness_vars'(Vars, 0).

'$number_witness_vars'([], _).
'$number_witness_vars'([V|Vs], N) :-
    V = '$bagof_var'(N),
    N1 is N + 1,
    '$number_witness_vars'(Vs, N1).

'$bagof_pick_group'([Key-(W-T)|Rest], Witness, Bag) :-
    '$bagof_split_same'(Rest, Key, Ws, Ts, NextGroups),
    (   '$unify_all_witnesses'([W|Ws], Witness),
        Bag = [T|Ts]
    ;   NextGroups \== [],
        '$bagof_pick_group'(NextGroups, Witness, Bag)
    ).

'$bagof_split_same'([K-(W-T)|Rest], Key, [W|Ws], [T|Ts], Next) :-
    K == Key,
    !,
    '$bagof_split_same'(Rest, Key, Ws, Ts, Next).
'$bagof_split_same'(Rest, _Key, [], [], Rest).

'$unify_all_witnesses'([], _Witness).
'$unify_all_witnesses'([W|Ws], Witness) :-
    Witness = W,
    '$unify_all_witnesses'(Ws, Witness).

'$bagof_finalize'(bagof, List, List).
'$bagof_finalize'(setof, List, Sorted) :-
    sort(List, Sorted).

% ============================================================================
% ISO/IEC TS 13211-3:2025 DCG runtime (phrase/2, phrase/3)
% ============================================================================

phrase(GRBody, S0) :-
    phrase(GRBody, S0, []).

phrase(GRBody, S0, S) :-
    '$iso_check_callable'(GRBody, 'phrase/3'),
    '$iso_check_partial_list'(S0, 'phrase/3'),
    '$iso_check_partial_list'(S, 'phrase/3'),
    '$phrase_with_cut'(GRBody, user, S0, S).

'$phrase_with_cut'(GRBody, Mod, S0, S) :-
    '$phrase_step'(GRBody, Mod, [], S0, S, Rem, RemS0, DidCut),
    (   DidCut == yes
    ->  !,
        '$phrase_with_cut_list'(Rem, RemS0, S)
    ;   true
    ).

'$phrase_with_cut_list'([], S0, S) :-
    !,
    S0 = S.
'$phrase_with_cut_list'([M-G|Gs], S0, S) :-
    '$phrase_step'(G, M, Gs, S0, S, Rem, RemS0, DidCut),
    (   DidCut == yes
    ->  !,
        '$phrase_with_cut_list'(Rem, RemS0, S)
    ;   true
    ).

'$phrase_step'(GRBody, _Mod, _Cont, _S0, _S, _Rem, _RemS0, _DidCut) :-
    var(GRBody),
    !,
    throw(error(instantiation_error, 'phrase/3')).
'$phrase_step'([], _Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$phrase_cont'(Cont, S0, S, Rem, RemS0, DidCut).
'$phrase_step'([H|T], _Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$phrase_terminals'([H|T], [H|T], S0, S1),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'({}, _Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$phrase_cont'(Cont, S0, S, Rem, RemS0, DidCut).
'$phrase_step'({Goal}, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$call_with_cut'(Goal, Mod),
    '$phrase_cont'(Cont, S0, S, Rem, RemS0, DidCut).
'$phrase_step'(!, _Mod, Cont, S0, _S, Cont, S0, yes) :-
    !.
'$phrase_step'((A, B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$phrase_step'(A, Mod, [Mod-B|Cont], S0, S, Rem, RemS0, DidCut).
'$phrase_step'((Cond -> Then ; Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_with_cut'(Cond, Mod, S0, S1)
    ->  '$phrase_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$phrase_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'((Cond -> Then | Else), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_with_cut'(Cond, Mod, S0, S1)
    ->  '$phrase_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ;   '$phrase_step'(Else, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'((Cond -> Then), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_with_cut'(Cond, Mod, S0, S1)
    ->  '$phrase_step'(Then, Mod, Cont, S1, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'((A ; B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_step'(A, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ;   '$phrase_step'(B, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'((A | B), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_step'(A, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ;   '$phrase_step'(B, Mod, Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'(\+(A), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   '$phrase_with_cut'(A, Mod, S0, _S1)
    ->  fail
    ;   '$phrase_cont'(Cont, S0, S, Rem, RemS0, DidCut)
    ).
'$phrase_step'(M:Inner, _Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    (   var(M)
    ->  throw(error(instantiation_error, 'phrase/3'))
    ;   atom(M)
    ->  '$phrase_step'(Inner, M, Cont, S0, S, Rem, RemS0, DidCut)
    ;   throw(error(type_error(atom, M), 'phrase/3'))
    ).
'$phrase_step'(phrase(Inner), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$phrase_with_cut'(Inner, Mod, S0, S1),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'(call(G), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$call_extend'(G, [S0, S1], 'phrase/3', Goal),
    '$call_with_cut'(Goal, Mod),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'(call(G, A1), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$call_extend'(G, [A1, S0, S1], 'phrase/3', Goal),
    '$call_with_cut'(Goal, Mod),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'(call(G, A1, A2), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$call_extend'(G, [A1, A2, S0, S1], 'phrase/3', Goal),
    '$call_with_cut'(Goal, Mod),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'(call(G, A1, A2, A3), Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    !,
    '$call_extend'(G, [A1, A2, A3, S0, S1], 'phrase/3', Goal),
    '$call_with_cut'(Goal, Mod),
    '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut).
'$phrase_step'(NT, Mod, Cont, S0, S, Rem, RemS0, DidCut) :-
    (   callable(NT)
    ->  NT =.. [F|Args],
        '$iso_append'(Args, [S0, S1], FullArgs),
        Goal =.. [F|FullArgs],
        '$call_leaf'(Mod, Goal),
        '$phrase_cont'(Cont, S1, S, Rem, RemS0, DidCut)
    ;   throw(error(type_error(callable, NT), 'phrase/3'))
    ).

'$phrase_cont'([], S0, S, [], S, no) :-
    !,
    S0 = S.
'$phrase_cont'([M-G|Gs], S0, S, Rem, RemS0, DidCut) :-
    '$phrase_step'(G, M, Gs, S0, S, Rem, RemS0, DidCut).

'$phrase_terminals'(Ts, _Orig, _S0, _S1) :-
    var(Ts),
    !,
    throw(error(instantiation_error, 'phrase/3')).
'$phrase_terminals'([], _Orig, S0, S0) :-
    !.
'$phrase_terminals'([H|T], Orig, S0, S1) :-
    !,
    S0 = [H|Rest],
    '$phrase_terminals'(T, Orig, Rest, S1).
'$phrase_terminals'(_Other, Orig, _S0, _S1) :-
    throw(error(type_error(list, Orig), 'phrase/3')).

% ============================================================================
% Backtracking introspection predicates (ISO 8.11, 8.14, 8.17)
% ============================================================================

current_op(Priority, OpSpec, Op) :-
    (   var(Priority)
    ->  true
    ;   integer(Priority)
    ->  (   Priority >= 1, Priority =< 1200
        ->  true
        ;   throw(error(domain_error(operator_priority, Priority), 'current_op/3'))
        )
    ;   throw(error(type_error(integer, Priority), 'current_op/3'))
    ),
    (   var(OpSpec)
    ->  true
    ;   atom(OpSpec)
    ->  (   '$iso_valid_op_spec'(OpSpec)
        ->  true
        ;   throw(error(domain_error(operator_specifier, OpSpec), 'current_op/3'))
        )
    ;   throw(error(type_error(atom, OpSpec), 'current_op/3'))
    ),
    '$iso_check_atom_or_var'(Op, 'current_op/3'),
    '$current_ops'(Ops),
    '$iso_member'(op(Priority, OpSpec, Op), Ops).

'$iso_valid_op_spec'(fx).
'$iso_valid_op_spec'(fy).
'$iso_valid_op_spec'(xf).
'$iso_valid_op_spec'(yf).
'$iso_valid_op_spec'(xfx).
'$iso_valid_op_spec'(xfy).
'$iso_valid_op_spec'(yfx).

current_char_conversion(InChar, OutChar) :-
    '$iso_check_char_or_var'(InChar, 'current_char_conversion/2'),
    '$iso_check_char_or_var'(OutChar, 'current_char_conversion/2'),
    '$current_char_conversions'(Pairs),
    (   nonvar(InChar)
    ->  (   '$iso_member'(InChar-Mapped, Pairs)
        ->  !,
            OutChar = Mapped
        ;   OutChar = InChar
        )
    ;   '$iso_member'(InChar-OutChar, Pairs)
    ).

current_prolog_flag(Flag, Value) :-
    '$iso_check_atom_or_var'(Flag, 'current_prolog_flag/2'),
    '$current_prolog_flags'(Flags),
    (   nonvar(Flag)
    ->  (   '$iso_member'(Flag-V, Flags)
        ->  !,
            Value = V
        ;   ( Flag == max_integer ; Flag == min_integer ),
            '$iso_member'(bounded-false, Flags)
        ->  !,
            fail
        ;   throw(error(domain_error(prolog_flag, Flag), 'current_prolog_flag/2'))
        )
    ;   '$iso_member'(Flag-Value, Flags)
    ).

stream_property(Stream, Property) :-
    (   var(Property)
    ->  true
    ;   '$iso_valid_stream_prop'(Property)
    ->  true
    ;   throw(error(domain_error(stream_property, Property), 'stream_property/2'))
    ),
    '$stream_properties'(Stream, Pairs),
    (   nonvar(Stream)
    ->  (   '$iso_member'(Stream-_, Pairs)
        ->  true
        ;   throw(error(domain_error(stream, Stream), 'stream_property/2'))
        )
    ;   true
    ),
    '$iso_member'(Stream-Property, Pairs).

'$iso_valid_stream_prop'(file_name(_)).
'$iso_valid_stream_prop'(mode(_)).
'$iso_valid_stream_prop'(input).
'$iso_valid_stream_prop'(output).
'$iso_valid_stream_prop'(alias(_)).
'$iso_valid_stream_prop'(position(_)).
'$iso_valid_stream_prop'(end_of_stream(_)).
'$iso_valid_stream_prop'(eof_action(_)).
'$iso_valid_stream_prop'(reposition(_)).
'$iso_valid_stream_prop'(type(_)).

% ============================================================================
% Atom & number conversion predicates (ISO 8.16)
% ============================================================================

atom_concat(A1, A2, A3) :-
    '$iso_check_atom_or_var'(A1, 'atom_concat/3'),
    '$iso_check_atom_or_var'(A2, 'atom_concat/3'),
    '$iso_check_atom_or_var'(A3, 'atom_concat/3'),
    (   atom(A3)
    ->  '$atom_concat_all'(A3, Pairs),
        '$iso_member'(A1-A2, Pairs)
    ;   atom(A1), atom(A2)
    ->  '$atom_codes'(A1, C1),
        '$atom_codes'(A2, C2),
        '$iso_append'(C1, C2, C3),
        '$atom_codes'(A3, C3)
    ;   throw(error(instantiation_error, 'atom_concat/3'))
    ).

sub_atom(Atom, Before, Length, After, SubAtom) :-
    (   var(Atom)
    ->  throw(error(instantiation_error, 'sub_atom/5'))
    ;   atom(Atom)
    ->  true
    ;   throw(error(type_error(atom, Atom), 'sub_atom/5'))
    ),
    '$iso_check_nonneg_int_or_var'(Before, 'sub_atom/5'),
    '$iso_check_nonneg_int_or_var'(Length, 'sub_atom/5'),
    '$iso_check_nonneg_int_or_var'(After, 'sub_atom/5'),
    '$iso_check_atom_or_var'(SubAtom, 'sub_atom/5'),
    '$sub_atom_all'(Atom, Subs),
    '$iso_member'(sub(Before, Length, After, SubAtom), Subs).

atom_chars(Atom, Chars) :-
    '$atom_chars'(Atom, Chars).

atom_codes(Atom, Codes) :-
    '$atom_codes'(Atom, Codes).

number_chars(Number, Chars) :-
    '$number_chars'(Number, Chars).

number_codes(Number, Codes) :-
    '$number_codes'(Number, Codes).

% ============================================================================
% Standard stream & I/O convenience wrappers (ISO 8.11 - 8.14)
% ============================================================================

open(SourceSink, Mode, Stream) :-
    open(SourceSink, Mode, Stream, []).

close(StreamOrAlias) :-
    close(StreamOrAlias, []).

flush_output :-
    current_output(S),
    flush_output(S).

at_end_of_stream :-
    current_input(S),
    at_end_of_stream(S).

get_char(Char) :-
    current_input(S),
    get_char(S, Char).

get_code(Code) :-
    current_input(S),
    get_code(S, Code).

peek_char(Char) :-
    current_input(S),
    peek_char(S, Char).

peek_code(Code) :-
    current_input(S),
    peek_code(S, Code).

put_char(Char) :-
    current_output(S),
    put_char(S, Char).

put_code(Code) :-
    current_output(S),
    put_code(S, Code).

nl :-
    current_output(S),
    nl(S).

nl(StreamOrAlias) :-
    put_code(StreamOrAlias, 10).

get_byte(Byte) :-
    current_input(S),
    get_byte(S, Byte).

peek_byte(Byte) :-
    current_input(S),
    peek_byte(S, Byte).

put_byte(Byte) :-
    current_output(S),
    put_byte(S, Byte).

read(Term) :-
    current_input(S),
    read_term(S, Term, []).

read(StreamOrAlias, Term) :-
    read_term(StreamOrAlias, Term, []).

write(Term) :-
    current_output(S),
    write(S, Term).

write(StreamOrAlias, Term) :-
    write_term(StreamOrAlias, Term, [numbervars(true)]).

writeq(Term) :-
    current_output(S),
    writeq(S, Term).

writeq(StreamOrAlias, Term) :-
    write_term(StreamOrAlias, Term, [quoted(true), numbervars(true)]).

write_canonical(Term) :-
    current_output(S),
    write_canonical(S, Term).

write_canonical(StreamOrAlias, Term) :-
    write_term(StreamOrAlias, Term, [quoted(true), ignore_ops(true)]).
