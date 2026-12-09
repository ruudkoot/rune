% ISO/IEC TS 13211-3:2025 Definite Clause Grammars (DCGs) Conformance Suite
% plus Ulrich Neumerkel classic DCG torture cases.

% ---- Grammar rules ----

% Basic terminal rule
dcg_a --> [1].

% Pushback / semicontext rules
dcg_peek(X), [X] --> [X].
dcg_swap, [B, A] --> [A, B].

% Empty terminal
dcg_eps --> [].

% Terminal list
dcg_ab --> [a, b].

% Double-quoted string terminal (under default double_quotes = codes)
dcg_hi --> "hi".

% Double-quoted string terminal under double_quotes = chars
:- set_prolog_flag(double_quotes, chars).
dcg_hi_chars --> "hi".
:- set_prolog_flag(double_quotes, codes).

% Braced Prolog goal escape
dcg_pos(X) --> [X], { integer(X), X > 0 }.

% Cut in DCG rule
dcg_cut(first) --> [a], !, [b].
dcg_cut(second) --> [a, c].
dcg_cut(third) --> [d].

% Conjunction
dcg_conj --> [x], dcg_ab, [y].

% Disjunction (; and |)
dcg_disj_semi --> [a] ; [b].
dcg_disj_bar --> [a] | [b].

% If-then and if-then-else (-> and -> ; and -> |)
dcg_ifthen --> [a] -> [b].
dcg_ite_semi --> [a] -> [b] ; [c].
dcg_ite_bar --> [a] -> [b] | [c].

% Negation (\+)
dcg_not(X) --> (\+ [a]), [X].
dcg_not_cut(X) --> (\+ ([a], !)), [X].
dcg_not_cut(fallback) --> [a].

% call//1..N helpers
dcg_eos([], []).
dcg_tok(X, [X|R], R).
dcg_pair(X, Y, [X, Y|R], R).

dcg_use_call0 --> call(dcg_eos).
dcg_use_call1(X) --> call(dcg_tok, X).
dcg_use_call2(X, Y) --> call(dcg_pair, X, Y).

% phrase//1
dcg_use_phrase --> phrase([a, b]).

% Bare variable nonterminal
dcg_run_var(G) --> G.

% Tail-recursive DCG for TCO check
dcg_skip_as --> [a], !, dcg_skip_as.
dcg_skip_as --> [].

make_as(0, []) :- !.
make_as(N, [a|T]) :-
    N1 is N - 1,
    make_as(N1, T).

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

% ---- DCG Tests ----

t_dcg_rule :-
    phrase(dcg_a, [1]),
    \+ phrase(dcg_a, [2]),
    \+ phrase(dcg_a, [1, 2]).

t_dcg_pushback :-
    phrase(dcg_peek(X), [a, b], R),
    X == a, R == [a, b],
    phrase(dcg_swap, [1, 2, 3], R2),
    R2 == [2, 1, 3].

t_dcg_terminal_empty :-
    phrase(dcg_eps, [], []),
    phrase(dcg_eps, [a], [a]).

t_dcg_terminal_list :-
    phrase(dcg_ab, [a, b]),
    phrase(dcg_ab, [a, b, c], [c]),
    \+ phrase(dcg_ab, [a, c]).

t_dcg_terminal_string :-
    phrase(dcg_hi, [104, 105]),
    phrase(dcg_hi_chars, [h, i]).

t_dcg_goal :-
    phrase(dcg_pos(5), [5]),
    \+ phrase(dcg_pos(-1), [-1]),
    \+ phrase(dcg_pos(a), [a]).

t_dcg_cut :-
    findall(R, phrase(dcg_cut(R), [a, b]), [first]),
    findall(R, phrase(dcg_cut(R), [a, c]), []),
    findall(R, phrase(dcg_cut(R), [d]), [third]),
    phrase(dcg_cut(first), [a, b, rest], [rest]).

t_dcg_conj :-
    phrase(dcg_conj, [x, a, b, y]),
    phrase(dcg_conj, [x, a, b, y, z], [z]).

t_dcg_disj :-
    findall(L, phrase(dcg_disj_semi, L), [[a], [b]]),
    findall(L, phrase(dcg_disj_bar, L), [[a], [b]]).

t_dcg_ifthen :-
    phrase(dcg_ifthen, [a, b]),
    \+ phrase(dcg_ifthen, [a, c]),
    \+ phrase(dcg_ifthen, [c]),
    phrase(dcg_ite_semi, [a, b]),
    \+ phrase(dcg_ite_semi, [a, c]),
    phrase(dcg_ite_semi, [c]),
    phrase(dcg_ite_bar, [a, b]),
    phrase(dcg_ite_bar, [c]).

t_dcg_not :-
    phrase(dcg_not(b), [b]),
    \+ phrase(dcg_not(_), [a]),
    % \+ acts as a cut barrier so second clause still runs on [a]
    findall(X, phrase(dcg_not_cut(X), [a]), [fallback]),
    findall(X, phrase(dcg_not_cut(X), [b]), [b]).

t_dcg_call_n :-
    phrase(dcg_use_call0, []),
    \+ phrase(dcg_use_call0, [a]),
    phrase(dcg_use_call1(X), [hello]), X == hello,
    phrase(dcg_use_call2(A, B), [1, 2]), A == 1, B == 2,
    % Runtime phrase/2 with call//1
    phrase(call(dcg_eos), []),
    phrase(call(dcg_tok, Z), [ok]), Z == ok.

t_dcg_phrase_nt :-
    phrase(dcg_use_phrase, [a, b]),
    phrase(phrase([a, b]), [a, b]).

t_dcg_var_nt :-
    phrase(dcg_run_var([x, y]), [x, y]),
    phrase(dcg_run_var((dcg_ab, [c])), [a, b, c]).

t_dcg_phrase2 :-
    phrase(([a], [b]), [a, b]),
    \+ phrase([a], [a, b]).

t_dcg_phrase3 :-
    findall(R, phrase(([a], !, [b] ; [c]), [a, b, tail], R), [[tail]]),
    findall(R, phrase(([a], !, [b] ; [a, c]), [a, c], R), []),
    findall(R, phrase(([a] -> [b] ; [c]), [c, d], R), [[d]]),
    findall(L2, phrase(([a] | [b]), L2, []), [[a], [b]]).

t_dcg_phrase_errors :-
    catch(phrase(_, []), E1, true),
    E1 = error(instantiation_error, _),
    catch(phrase(123, []), E2, true),
    E2 = error(type_error(callable, 123), _),
    catch(phrase([], non_list), E3, true),
    E3 = error(type_error(list, non_list), _),
    catch(phrase([], non_list, non_list), E3b, true),
    E3b = error(type_error(list, non_list), _),
    catch(phrase([], [a], non_list), E4, true),
    E4 = error(type_error(list, non_list), _).

t_dcg_tco :-
    make_as(20000, As),
    phrase(dcg_skip_as, As).

% Ulrich Neumerkel DCG torture cases
t_ulrich_dcg_torture :-
    % Empty list conjunction
    phrase(([], []), [], []),
    phrase(([], [a]), [a], []),
    % Cut inside runtime disjunction commits past alternative
    findall(x, phrase((([a], !) ; [a]), [a], []), [x]),
    \+ phrase(([a], !, [b] ; [a, c]), [a, c], []),
    % Cut inside {}? Note: in ISO TS 13211-3, ! is cut; {X = 1}, !, {X = 2} ; {X = 3}
    \+ phrase(({X = 1}, !, {X = 2} ; {X = 3}), [], []),
    % Negation cut barrier in runtime phrase/3
    phrase(((\+ ([a], !) ; []), [a]), [a], []),
    % Condition of -> succeeds, then fails -> does NOT enter else
    \+ phrase(([a] -> [b] ; [a, c]), [a, c], []),
    % Disjunction inside condition of ->
    phrase((([a] ; [b]) -> [c]), [b, c], []),
    % Nested phrase//1
    phrase(phrase([a]), [a]),
    % Unbound variable inside runtime grammar body throws instantiation_error
    catch(phrase((U, [a]), [a], []), EU, true),
    EU = error(instantiation_error, _),
    % Improper terminal list inside phrase/3 throws type_error(list, ...)
    catch(phrase([a|b], [a], []), EL, true),
    EL = error(type_error(list, [a|b]), _).

t_ulrich_dcg_nondet_goal :-
    findall(A-B, phrase({atom_concat(A, B, ab)}, []), Pairs),
    Pairs == [''-ab, a-b, ab-''].

run_all :-
    iso_run('iso3.dcg.rule', t_dcg_rule),
    iso_run('iso3.dcg.pushback', t_dcg_pushback),
    iso_run('iso3.dcg.terminal.empty', t_dcg_terminal_empty),
    iso_run('iso3.dcg.terminal.list', t_dcg_terminal_list),
    iso_run('iso3.dcg.terminal.string', t_dcg_terminal_string),
    iso_run('iso3.dcg.goal', t_dcg_goal),
    iso_run('iso3.dcg.cut', t_dcg_cut),
    iso_run('iso3.dcg.conj', t_dcg_conj),
    iso_run('iso3.dcg.disj', t_dcg_disj),
    iso_run('iso3.dcg.ifthen', t_dcg_ifthen),
    iso_run('iso3.dcg.not', t_dcg_not),
    iso_run('iso3.dcg.call_n', t_dcg_call_n),
    iso_run('iso3.dcg.phrase_nt', t_dcg_phrase_nt),
    iso_run('iso3.dcg.var_nt', t_dcg_var_nt),
    iso_run('iso3.dcg.phrase2', t_dcg_phrase2),
    iso_run('iso3.dcg.phrase3', t_dcg_phrase3),
    iso_run('iso3.dcg.phrase.errors', t_dcg_phrase_errors),
    iso_run('iso3.dcg.tco', t_dcg_tco),
    iso_run('ulrich.dcg.torture', t_ulrich_dcg_torture),
    iso_run('ulrich.dcg.nondet_goal', t_ulrich_dcg_nondet_goal).
