% ISO/IEC 13211-2:2000 Modules Runtime Library
% Implements current_module/1 and predicate_property/2 for rprolog.

:- dynamic('$iso_registered_module'/1).

% ============================================================================
% current_module/1 (ISO/IEC 13211-2:2000)
% ============================================================================

current_module(Module) :-
    (   var(Module)
    ->  true
    ;   atom(Module)
    ->  true
    ;   throw(error(type_error(atom, Module), 'current_module/1'))
    ),
    '$iso_all_modules'(Mods),
    '$iso_mod_member'(Module, Mods).

'$iso_all_modules'(SortedMods) :-
    '$db_current_predicates'(PIs),
    '$iso_extract_pi_mods'(PIs, [user], RawMods0),
    findall(M, clause('$iso_registered_module'(M), _), RegMods),
    '$iso_mod_append'(RegMods, RawMods0, RawMods),
    sort(RawMods, SortedMods).

'$iso_extract_pi_mods'([], Acc, Acc).
'$iso_extract_pi_mods'([PI|Rest], Acc, Out) :-
    (   PI = Mod:_/_
    ->  '$iso_extract_pi_mods'(Rest, [Mod|Acc], Out)
    ;   '$iso_extract_pi_mods'(Rest, Acc, Out)
    ).

'$iso_mod_member'(X, [X|_]).
'$iso_mod_member'(X, [_|T]) :-
    '$iso_mod_member'(X, T).

'$iso_mod_append'([], Ys, Ys).
'$iso_mod_append'([X|Xs], Ys, [X|Zs]) :-
    '$iso_mod_append'(Xs, Ys, Zs).

% ============================================================================
% predicate_property/2 (ISO/IEC 13211-2:2000)
% ============================================================================

predicate_property(Head, Property) :-
    '$iso_pp_split_head'(Head, Mod, RawHead),
    (   nonvar(RawHead)
    ->  (   callable(RawHead)
        ->  '$iso_pp_known_head'(Mod, RawHead, Property)
        ;   throw(error(type_error(callable, RawHead), 'predicate_property/2'))
        )
    ;   '$iso_pp_enum_heads'(Mod, RawHead, Property)
    ).

'$iso_pp_split_head'(Head, user, Head) :-
    var(Head),
    !.
'$iso_pp_split_head'(M:Inner, Mod, RawHead) :-
    !,
    (   var(M)
    ->  Mod = M
    ;   atom(M)
    ->  Mod = M
    ;   throw(error(type_error(atom, M), 'predicate_property/2'))
    ),
    '$iso_pp_split_inner'(Inner, Mod, RawHead).
'$iso_pp_split_head'(Head, user, Head).

'$iso_pp_split_inner'(Inner, _Mod, Inner) :-
    var(Inner),
    !.
'$iso_pp_split_inner'(M:Inner, Mod, RawHead) :-
    !,
    '$iso_pp_split_head'(M:Inner, Mod, RawHead).
'$iso_pp_split_inner'(Inner, _Mod, Inner).

'$iso_pp_known_head'(Mod, RawHead, Property) :-
    functor(RawHead, Name, Arity),
    (   var(Mod)
    ->  current_module(Mod)
    ;   true
    ),
    '$iso_pp_make_pi'(Mod, Name, Arity, PI),
    '$iso_pp_collect'(PI, Name, Arity, Props),
    '$iso_mod_member'(Property, Props).

'$iso_pp_enum_heads'(Mod, RawHead, Property) :-
    '$db_current_predicates'(PIs),
    (   '$iso_mod_member'(PI, PIs),
        '$iso_pp_pi_parts'(PI, Mod, Name, Arity),
        functor(RawHead, Name, Arity),
        '$iso_pp_collect'(PI, Name, Arity, Props),
        '$iso_mod_member'(Property, Props)
    ;   Mod = user,
        '$iso_builtin_pi'(Name, Arity),
        \+ '$iso_mod_member'(Name/Arity, PIs),
        functor(RawHead, Name, Arity),
        '$iso_mod_member'(Property, [built_in, static, defined])
    ).

'$iso_pp_make_pi'(user, Name, Arity, Name/Arity) :- !.
'$iso_pp_make_pi'(Mod, Name, Arity, Mod:Name/Arity).

'$iso_pp_pi_parts'(Mod:(Name/Arity), Mod, Name, Arity) :- !.
'$iso_pp_pi_parts'(Name/Arity, user, Name, Arity).

'$iso_pp_collect'(PI, Name, Arity, AllProps) :-
    '$db_predicate_properties'(PI, DbProps),
    (   DbProps \== []
    ->  (   '$iso_mod_member'(dynamic, DbProps)
        ->  '$db_snapshot'(PI, _, Clauses),
            '$iso_list_len'(Clauses, 0, NClauses),
            Extra = [defined, number_of_clauses(NClauses)]
        ;   Extra = [defined]
        ),
        '$iso_mod_append'(DbProps, Extra, RawProps),
        sort(RawProps, AllProps)
    ;   '$iso_builtin_pi'(Name, Arity)
    ->  AllProps = [built_in, defined, static]
    ;   fail
    ).

'$iso_list_len'([], N, N).
'$iso_list_len'([_|T], N0, N) :-
    N1 is N0 + 1,
    '$iso_list_len'(T, N1, N).

% ISO/IEC 13211-1..3 Core built-in predicate indicators
'$iso_builtin_pi'(true, 0).
'$iso_builtin_pi'(fail, 0).
'$iso_builtin_pi'(false, 0).
'$iso_builtin_pi'('!', 0).
'$iso_builtin_pi'(repeat, 0).
'$iso_builtin_pi'(call, 1).
'$iso_builtin_pi'(call, 2).
'$iso_builtin_pi'(call, 3).
'$iso_builtin_pi'(call, 4).
'$iso_builtin_pi'(call, 5).
'$iso_builtin_pi'(call, 6).
'$iso_builtin_pi'(call, 7).
'$iso_builtin_pi'(call, 8).
'$iso_builtin_pi'('\\+', 1).
'$iso_builtin_pi'(once, 1).
'$iso_builtin_pi'(catch, 3).
'$iso_builtin_pi'(throw, 1).
'$iso_builtin_pi'('=', 2).
'$iso_builtin_pi'('\\=', 2).
'$iso_builtin_pi'(unify_with_occurs_check, 2).
'$iso_builtin_pi'('==', 2).
'$iso_builtin_pi'('\\==', 2).
'$iso_builtin_pi'('@<', 2).
'$iso_builtin_pi'('@=<', 2).
'$iso_builtin_pi'('@>', 2).
'$iso_builtin_pi'('@>=', 2).
'$iso_builtin_pi'(compare, 3).
'$iso_builtin_pi'(sort, 2).
'$iso_builtin_pi'(keysort, 2).
'$iso_builtin_pi'(var, 1).
'$iso_builtin_pi'(nonvar, 1).
'$iso_builtin_pi'(atom, 1).
'$iso_builtin_pi'(integer, 1).
'$iso_builtin_pi'(float, 1).
'$iso_builtin_pi'(number, 1).
'$iso_builtin_pi'(atomic, 1).
'$iso_builtin_pi'(compound, 1).
'$iso_builtin_pi'(callable, 1).
'$iso_builtin_pi'(ground, 1).
'$iso_builtin_pi'(acyclic_term, 1).
'$iso_builtin_pi'(functor, 3).
'$iso_builtin_pi'(arg, 3).
'$iso_builtin_pi'('=..', 2).
'$iso_builtin_pi'(copy_term, 2).
'$iso_builtin_pi'(subsumes_term, 2).
'$iso_builtin_pi'(term_variables, 2).
'$iso_builtin_pi'(is, 2).
'$iso_builtin_pi'('=:=', 2).
'$iso_builtin_pi'('=\\=', 2).
'$iso_builtin_pi'('<', 2).
'$iso_builtin_pi'('=<', 2).
'$iso_builtin_pi'('>', 2).
'$iso_builtin_pi'('>=', 2).
'$iso_builtin_pi'(clause, 2).
'$iso_builtin_pi'(current_predicate, 1).
'$iso_builtin_pi'(current_module, 1).
'$iso_builtin_pi'(predicate_property, 2).
'$iso_builtin_pi'(asserta, 1).
'$iso_builtin_pi'(assertz, 1).
'$iso_builtin_pi'(retract, 1).
'$iso_builtin_pi'(retractall, 1).
'$iso_builtin_pi'(abolish, 1).
'$iso_builtin_pi'(findall, 3).
'$iso_builtin_pi'(bagof, 3).
'$iso_builtin_pi'(setof, 3).
'$iso_builtin_pi'(phrase, 2).
'$iso_builtin_pi'(phrase, 3).
'$iso_builtin_pi'(current_input, 1).
'$iso_builtin_pi'(current_output, 1).
'$iso_builtin_pi'(set_input, 1).
'$iso_builtin_pi'(set_output, 1).
'$iso_builtin_pi'(open, 3).
'$iso_builtin_pi'(open, 4).
'$iso_builtin_pi'(close, 1).
'$iso_builtin_pi'(close, 2).
'$iso_builtin_pi'(flush_output, 0).
'$iso_builtin_pi'(flush_output, 1).
'$iso_builtin_pi'(stream_property, 2).
'$iso_builtin_pi'(at_end_of_stream, 0).
'$iso_builtin_pi'(at_end_of_stream, 1).
'$iso_builtin_pi'(set_stream_position, 2).
'$iso_builtin_pi'(get_char, 1).
'$iso_builtin_pi'(get_char, 2).
'$iso_builtin_pi'(get_code, 1).
'$iso_builtin_pi'(get_code, 2).
'$iso_builtin_pi'(peek_char, 1).
'$iso_builtin_pi'(peek_char, 2).
'$iso_builtin_pi'(peek_code, 1).
'$iso_builtin_pi'(peek_code, 2).
'$iso_builtin_pi'(put_char, 1).
'$iso_builtin_pi'(put_char, 2).
'$iso_builtin_pi'(put_code, 1).
'$iso_builtin_pi'(put_code, 2).
'$iso_builtin_pi'(nl, 0).
'$iso_builtin_pi'(nl, 1).
'$iso_builtin_pi'(get_byte, 1).
'$iso_builtin_pi'(get_byte, 2).
'$iso_builtin_pi'(peek_byte, 1).
'$iso_builtin_pi'(peek_byte, 2).
'$iso_builtin_pi'(put_byte, 1).
'$iso_builtin_pi'(put_byte, 2).
'$iso_builtin_pi'(read_term, 2).
'$iso_builtin_pi'(read_term, 3).
'$iso_builtin_pi'(read, 1).
'$iso_builtin_pi'(read, 2).
'$iso_builtin_pi'(write_term, 2).
'$iso_builtin_pi'(write_term, 3).
'$iso_builtin_pi'(write, 1).
'$iso_builtin_pi'(write, 2).
'$iso_builtin_pi'(writeq, 1).
'$iso_builtin_pi'(writeq, 2).
'$iso_builtin_pi'(write_canonical, 1).
'$iso_builtin_pi'(write_canonical, 2).
'$iso_builtin_pi'(op, 3).
'$iso_builtin_pi'(current_op, 3).
'$iso_builtin_pi'(char_conversion, 2).
'$iso_builtin_pi'(current_char_conversion, 2).
'$iso_builtin_pi'(atom_length, 2).
'$iso_builtin_pi'(atom_concat, 3).
'$iso_builtin_pi'(sub_atom, 5).
'$iso_builtin_pi'(atom_chars, 2).
'$iso_builtin_pi'(atom_codes, 2).
'$iso_builtin_pi'(char_code, 2).
'$iso_builtin_pi'(number_chars, 2).
'$iso_builtin_pi'(number_codes, 2).
'$iso_builtin_pi'(set_prolog_flag, 2).
'$iso_builtin_pi'(current_prolog_flag, 2).
'$iso_builtin_pi'(halt, 0).
'$iso_builtin_pi'(halt, 1).
