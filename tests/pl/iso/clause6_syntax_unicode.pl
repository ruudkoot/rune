% ISO/IEC 13211-1 Clause 6 (Syntax, Lexer, Operators, Escapes)
% and ISO/IEC WD TS 13211-4 (Unicode) Conformance Suite.

:- op(500, xfx, '..').
:- op(500, xfx, '.=').
:- op(500, xf, 'xf_op').
:- op(500, yf, 'yf_op').
:- op(500, xfx, 'xfx_op').
:- op(500, xfy, 'xfy_op').
:- op(500, yfx, 'yfx_op').
:- op(500, fx, 'fx_op').
:- op(500, fy, 'fy_op').

% ---- Test harness (each test is an isolated 0-arity predicate) ----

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

iso_expect_error(Id, Goal, Pattern) :-
    catch(
        (   call(Goal)
        ->  write('FAIL '), write(Id), write(' : expected error but succeeded'), nl
        ;   write('FAIL '), write(Id), write(' : expected error but failed'), nl
        ),
        Err,
        (   Err = Pattern
        ->  write('PASS '), write(Id), nl
        ;   write('FAIL '), write(Id), write(' : wrong error '),
            write_canonical(Err), nl
        )
    ).

syn_tmp('/tmp/rprolog_iso_syn_tmp.pl').

write_codes_file(Path, Bytes) :-
    open(Path, write, S, [type(binary)]),
    write_bytes_list(S, Bytes),
    close(S).

write_bytes_list(_, []).
write_bytes_list(S, [B|Bs]) :-
    put_byte(S, B),
    write_bytes_list(S, Bs).

write_text_file(Path, Atom) :-
    open(Path, write, S, [type(text)]),
    atom_codes(Atom, Codes),
    write_codes_list(S, Codes),
    close(S).

write_codes_list(_, []).
write_codes_list(S, [C|Cs]) :-
    put_code(S, C),
    write_codes_list(S, Cs).

read_one_text(TextAtom, Term) :-
    syn_tmp(P),
    write_text_file(P, TextAtom),
    open(P, read, S, [type(text)]),
    catch(
        (   read_term(S, Term, []),
            close(S)
        ),
        Err,
        (   close(S),
            throw(Err)
        )
    ).

read_one_bytes(Bytes, Term) :-
    syn_tmp(P),
    write_codes_file(P, Bytes),
    open(P, read, S, [type(text)]),
    catch(
        (   read_term(S, Term, []),
            close(S)
        ),
        Err,
        (   close(S),
            throw(Err)
        )
    ).

% ---- Source-level clauses verifying Clause 6 & Part 4 parsing ----

seq_fact(1).
seq_fact(2).

end_space(ok). end_nl(ok).
end_comment(ok).%comment right after dot

graphic_terms(a..b, a.=b).

spec_terms(
    (a xf_op),
    (a yf_op yf_op),
    (a xfx_op b),
    (a xfy_op b xfy_op c),
    (a yfx_op b yfx_op c),
    (fx_op a),
    (fy_op fy_op a)
).

paren_terms(f((a, b)), f((a; b)), (a + b) * c).
curly_terms({a, b}, {}).
list_terms([], [a], [a, b], [a|b]).
bar_term((a | b)).

negnum_terms(-1, - 1, -1^2, - 1^2, - 1.5, - /*c*/ 2).
negnum_paren_terms(-(1), -(1)^2, - (1)^2, -a^2, -a, -(1.5)).
op_as_atom_terms(f((:-)), f((;)), f((-)), f((+)), (-)).
quoted_functor_term('a b'(1, 2)).

ident_atom(foo_123).
ident_graphic('#$&*+-./:<=>?@^~\\').
named_var_same(X, _X, _1, X, _X, _1).
anon_var_diff(_, _).

quoted_atom_val('a''b').
esc_meta_val('\\\'\"\`').
esc_ctrl_val('\a\b\f\n\r\t\v').
esc_cont_val('ab\
cd').
esc_oct_val('\141\', '\101\').
esc_hex_val('\x61\', '\x41\').

big_dec_val(123456789012345678901234567890).
radix_vals(0b1010, 0o77, 0xFF).
charcode_vals(0'a, 0''', 0'\n, 0'\x41\, 0'\101\, 0'\\).
float_vals(1.0, 1.5e-3, 2.0E+4).
dq_default_val("abc").
bq_val(`abc`, `a``b`).

% Unicode source literals (WD TS 13211-4)
uni_atoms('λ', '日本語', '😀').
uni_dq_default("λ😀").
uni_bq_val(`λ😀`).
uni_charcodes(0'λ, 0'😀).
uni_esc_x('\x3BB\', '\x1F600\').
uni_esc_u4('\u03BB').
uni_esc_u8('\U0001F600').

% ---- Clause 6.2-6.3 Syntax Tests ----

t_syn_text_sequence :-
    findall(X, seq_fact(X), [1, 2]).

t_syn_term_end :-
    end_space(ok),
    end_nl(ok),
    end_comment(ok),
    read_one_text('eof_atom.', T),
    T == eof_atom.

t_syn_term_end_graphic :-
    graphic_terms(T1, T2),
    T1 == '..'(a, b),
    T2 == '.='(a, b).

t_syn_term_priority :-
    op(1, fx, pri_min_op),
    current_op(1, fx, pri_min_op),
    op(1200, xfx, pri_max_op),
    current_op(1200, xfx, pri_max_op),
    op(0, fx, pri_min_op),
    \+ current_op(_, fx, pri_min_op),
    op(0, xfx, pri_max_op),
    \+ current_op(_, xfx, pri_max_op).

t_syn_term_specifier :-
    spec_terms(XF, YF, XFX, XFY, YFX, FX, FY),
    XF == xf_op(a),
    YF == yf_op(yf_op(a)),
    XFX == xfx_op(a, b),
    XFY == xfy_op(a, xfy_op(b, c)),
    YFX == yfx_op(yfx_op(a, b), c),
    FX == fx_op(a),
    FY == fy_op(fy_op(a)).

t_syn_nonassoc_xfx :- read_one_text('a = b = c.', _).
t_syn_nonassoc_fx :-
    op(500, fx, rt_fx_op),
    read_one_text('rt_fx_op rt_fx_op a.', _).
t_syn_nonassoc_xf :-
    op(500, xf, rt_xf_op),
    read_one_text('a rt_xf_op rt_xf_op.', _).

t_syn_rightassoc :-
    op(500, fy, rt_fy_op),
    read_one_text('a , b , c.', T1),
    T1 == ','(a, ','(b, c)),
    read_one_text('rt_fy_op rt_fy_op a.', T2),
    T2 == rt_fy_op(rt_fy_op(a)),
    op(0, fy, rt_fy_op).

t_syn_leftassoc :-
    op(500, yf, rt_yf_op),
    read_one_text('a + b + c.', T1),
    T1 == '+'('+'(a, b), c),
    read_one_text('a rt_yf_op rt_yf_op.', T2),
    T2 == rt_yf_op(rt_yf_op(a)),
    op(0, yf, rt_yf_op).

t_syn_arg999_compound :- read_one_text('f(a;b).', _).
t_syn_arg999_list :- read_one_text('[a;b].', _).
t_syn_arg999_bar :- read_one_text('f(a | b).', _).

t_syn_paren :-
    paren_terms(P1, P2, P3),
    P1 == f(','(a, b)),
    P2 == f(';'(a, b)),
    P3 == '*'('+'(a, b), c).

t_syn_curly :-
    curly_terms(C1, C2),
    C1 == '{}'(','(a, b)),
    atom(C2),
    C2 == '{}'.

t_syn_list :-
    list_terms(L0, L1, L2, L3),
    atom(L0), L0 == '[]',
    L1 == '.'(a, '[]'),
    L2 == '.'(a, '.'(b, '[]')),
    L3 == '.'(a, b).

t_syn_list_tail :- read_one_text('[a | b, c].', _).

t_syn_bar_op :-
    current_op(1105, xfy, '|'),
    bar_term(B),
    B == '|'(a, b).

t_syn_bar_mod_low :- op(900, xfy, '|').
t_syn_bar_mod_1000 :- op(1000, xfy, '|').
t_syn_bar_mod_prefix :- op(1105, fx, '|').
t_syn_bar_mod_del :- op(0, xfy, '|').
t_syn_comma_fixed :- op(500, xfy, ',').
t_syn_nospace :- read_one_text('f (1).', _).

t_syn_negnum :-
    negnum_terms(N1, N2, N3, N4, N5, N6),
    N1 == -1, integer(N1),
    N2 == -1, integer(N2),
    N3 == '^'(-1, 2),
    N4 == '^'(-1, 2),
    N5 == -1.5, float(N5),
    N6 == -2, integer(N6).

t_syn_negnum_paren :-
    negnum_paren_terms(P1, P2, P3, P4, P5, P6),
    P1 == '-'(1), compound(P1),
    P2 == '^'('-'(1), 2),
    P3 == '-'('^'(1, 2)),
    P4 == '-'('^'(a, 2)),
    P5 == '-'(a),
    P6 == '-'(1.5).

t_syn_op_as_atom :-
    op_as_atom_terms(A1, A2, A3, A4, A5),
    A1 == f((':-')),
    A2 == f((';')),
    A3 == f(('-')),
    A4 == f(('+')),
    A5 == ('-').

t_syn_op_as_atom_bare_comma :- read_one_text('f(,).', _).
t_syn_op_as_atom_unquoted_comma :- read_one_text('f((,)).', _).
t_syn_op_as_atom_unparen_rhs :- read_one_text('X = -.', _).

t_syn_predefined_ops :-
    current_op(1200, xfx, ':-'),
    current_op(1200, xfx, '-->'),
    current_op(1200, fx, ':-'),
    current_op(1200, fx, '?-'),
    current_op(1105, xfy, '|'),
    current_op(1100, xfy, ';'),
    current_op(1050, xfy, '->'),
    current_op(1000, xfy, ','),
    current_op(900, fy, '\\+'),
    current_op(700, xfx, '='),
    current_op(700, xfx, '\\='),
    current_op(700, xfx, '=='),
    current_op(700, xfx, '\\=='),
    current_op(700, xfx, '@<'),
    current_op(700, xfx, '@=<'),
    current_op(700, xfx, '@>'),
    current_op(700, xfx, '@>='),
    current_op(700, xfx, '=..'),
    current_op(700, xfx, 'is'),
    current_op(700, xfx, '=:='),
    current_op(700, xfx, '=\\='),
    current_op(700, xfx, '<'),
    current_op(700, xfx, '=<'),
    current_op(700, xfx, '>'),
    current_op(700, xfx, '>='),
    current_op(500, yfx, '+'),
    current_op(500, yfx, '-'),
    current_op(500, yfx, '/\\'),
    current_op(500, yfx, '\\/'),
    current_op(400, yfx, '*'),
    current_op(400, yfx, '/'),
    current_op(400, yfx, '//'),
    current_op(400, yfx, 'rem'),
    current_op(400, yfx, 'mod'),
    current_op(400, yfx, '<<'),
    current_op(400, yfx, '>>'),
    current_op(400, yfx, 'div'),
    current_op(200, xfx, '**'),
    current_op(200, xfy, '^'),
    current_op(200, fy, '-'),
    current_op(200, fy, '\\'),
    current_op(200, fy, '+').

t_syn_infix_postfix :-
    op(500, xfx, foo_ip_test),
    op(500, xf, foo_ip_test).

t_syn_no_op_nil :- op(500, fx, []).
t_syn_no_op_nil_list :- op(500, fx, [[]]).
t_syn_no_op_curly :- op(500, fx, {}).

t_syn_prefix_prefix :-
    \+ \+ true,
    read_one_text('- - 1.', T1),
    T1 == '-'(-1),
    read_one_text('- - a.', T2),
    T2 == '-'('-'(a)).

t_syn_prefix_fx_reject :- read_one_text(':- :- a.', _).

t_syn_quoted_functor :-
    quoted_functor_term(T),
    functor(T, F, A),
    F == 'a b',
    A == 2,
    arg(1, T, 1),
    arg(2, T, 2).

% ---- Clause 6.4-6.5 Lexer Tests ----

t_lex_layout_ws :-
    read_one_text('a \t\n\r\f\v + \v\f\r\n\t b.', T),
    T == '+'(a, b).

t_lex_comment_line :-
    read_one_text('hello. % eof without newline', T),
    T == hello.

t_lex_comment_block :-
    read_one_text('/* a /* b */ ok.', T),
    T == ok.

t_lex_comment_block_unclosed :- read_one_text('/* unclosed comment', _).

t_lex_char_conv :-
    char_conversion(a, b),
    set_prolog_flag(char_conversion, off),
    read_one_text('a.', T1),
    set_prolog_flag(char_conversion, on),
    catch(
        (   read_one_text('a.', T2),
            read_one_text('\'a\'.', T3)
        ),
        E,
        (   set_prolog_flag(char_conversion, off),
            char_conversion(a, a),
            throw(E)
        )
    ),
    set_prolog_flag(char_conversion, off),
    char_conversion(a, a),
    T1 == a,
    T2 == b,
    T3 == a.

t_lex_ident_atom :-
    ident_atom(A),
    atom(A),
    A == foo_123.

t_lex_ident_graphic :-
    ident_graphic(G),
    atom_length(G, 17),
    read_one_text('a =.. [a].', T),
    T == '=..'(a, [a]).

t_lex_ident_solo :-
    read_one_text('(!, !).', T1),
    T1 == ','('!', '!'),
    read_one_text('(a ; b ; c).', T2),
    T2 == ';'(a, ';'(b, c)).

t_lex_var_named :-
    named_var_same(A, B, C, A2, B2, C2),
    A == A2, B == B2, C == C2,
    A \== B, B \== C.

t_lex_var_anon :-
    anon_var_diff(X, Y),
    X \== Y,
    _ \== _.

t_lex_quoted_atom :-
    quoted_atom_val(Q),
    atom_codes(Q, [97, 39, 98]).

t_lex_esc_meta :-
    esc_meta_val(M),
    atom_codes(M, [92, 39, 34, 96]).

t_lex_esc_ctrl :-
    esc_ctrl_val(C),
    atom_codes(C, [7, 8, 12, 10, 13, 9, 11]).

t_lex_esc_cont :-
    esc_cont_val(K),
    K == abcd.

t_lex_esc_oct :-
    esc_oct_val(O1, O2),
    O1 == a,
    O2 == 'A'.

t_lex_esc_oct_unterm :- read_one_text('\'\\141\'.', _).

t_lex_esc_hex :-
    esc_hex_val(H1, H2),
    H1 == a,
    H2 == 'A'.

t_lex_esc_hex_unterm :- read_one_text('\'\\x61\'.', _).

t_lex_esc_off :-
    set_prolog_flag(character_escapes, false),
    catch(
        read_one_text('\'\\n\'.', T),
        E,
        (set_prolog_flag(character_escapes, true), throw(E))
    ),
    set_prolog_flag(character_escapes, true),
    atom_codes(T, [92, 110]).

t_lex_raw_nl :- read_one_text('\'line1\nline2\'.', _).

t_lex_int_dec :-
    big_dec_val(Big),
    integer(Big),
    Big > 100000000000000000000,
    X is Big - 123456789012345678901234567800,
    X == 90.

t_lex_int_radix :-
    radix_vals(B, O, H),
    B =:= 10,
    O =:= 63,
    H =:= 255.

t_lex_int_charcode :-
    charcode_vals(C1, C2, C3, C4, C5, C6),
    C1 =:= 97,
    C2 =:= 39,
    C3 =:= 10,
    C4 =:= 65,
    C5 =:= 65,
    C6 =:= 92.

t_lex_int_charcode_tc2_0qq :-
    read_one_text('0\'\'.', Cq),
    Cq =:= 39.

t_lex_float :-
    float_vals(F1, F2, F3),
    float(F1), F1 =:= 1.0,
    float(F2), abs(F2 - 0.0015) < 1.0e-12,
    float(F3), F3 =:= 20000.0.

t_lex_float_dot5 :- read_one_text('X = .5.', _).

t_lex_dq_codes :-
    dq_default_val(D),
    D == [97, 98, 99].

t_lex_dq_chars :-
    set_prolog_flag(double_quotes, chars),
    catch(
        read_one_text('"abc".', T),
        E,
        (set_prolog_flag(double_quotes, codes), throw(E))
    ),
    set_prolog_flag(double_quotes, codes),
    T == [a, b, c].

t_lex_dq_atom :-
    set_prolog_flag(double_quotes, atom),
    catch(
        read_one_text('"abc".', T),
        E,
        (set_prolog_flag(double_quotes, codes), throw(E))
    ),
    set_prolog_flag(double_quotes, codes),
    T == abc.

t_lex_bq :-
    bq_val(B1, B2),
    B1 == [97, 98, 99],
    B2 == [97, 96, 98].

t_ulrich_torture :-
    read_one_text('0\' .', Sp), Sp == 32,
    read_one_text('f(-).', Fm), Fm == f(('-')),
    read_one_text('[-].', Lm), Lm == [('-')],
    read_one_text('X = (:-).', Xc), Xc = '='(_, Op), Op == (':-'),
    read_one_text('a -> b -> c.', Ar), Ar == '->'(a, '->'(b, c)),
    read_one_text('a - b - c.', Al), Al == '-'('-'(a, b), c),
    read_one_text('a/*c*/.', Ac), Ac == a.

t_ulrich_bad_bar_list :- read_one_text('[|].', _).
t_ulrich_bad_xfx :- read_one_text('a :- b :- c.', _).
t_ulrich_bad_comment_paren :- read_one_text('\'a\'/*c*/(1).', _).
t_ulrich_maxmunch_comment :- read_one_text('-/*c*/2.', _).

% ---- Part 4 Unicode WD TS 13211-4 Tests ----

t_uni_utf8 :-
    uni_atoms(A1, A2, A3),
    atom(A1), atom(A2), atom(A3).

t_uni_quoted_atom :-
    uni_atoms(A1, A2, A3),
    atom_codes(A1, [955]),
    atom_codes(A2, [26085, 26412, 35486]),
    atom_codes(A3, [128512]).

t_uni_dq :-
    uni_dq_default(D),
    D == [955, 128512],
    set_prolog_flag(double_quotes, chars),
    catch(
        read_one_text('"λ😀".', Tc),
        E1,
        (set_prolog_flag(double_quotes, codes), throw(E1))
    ),
    set_prolog_flag(double_quotes, atom),
    catch(
        read_one_text('"λ😀".', Ta),
        E2,
        (set_prolog_flag(double_quotes, codes), throw(E2))
    ),
    set_prolog_flag(double_quotes, codes),
    Tc == ['λ', '😀'],
    Ta == 'λ😀'.

t_uni_bq :-
    uni_bq_val(B),
    B == [955, 128512].

t_uni_charcode_lit :-
    uni_charcodes(C1, C2),
    C1 =:= 955,
    C2 =:= 128512.

t_uni_esc_x :-
    uni_esc_x(X1, X2),
    X1 == 'λ',
    X2 == '😀'.

t_uni_esc_u4 :-
    uni_esc_u4(U4),
    U4 == 'λ'.

t_uni_esc_u4_short :- read_one_text('\'\\u03B\'.', _).

t_uni_esc_u8 :-
    uni_esc_u8(U8),
    U8 == '😀'.

t_uni_esc_u8_short :- read_one_text('\'\\U0001F60\'.', _).

t_uni_surr_u4 :- read_one_text('\'\\uD800\'.', _).
t_uni_surr_x :- read_one_text('\'\\xDFFF\\\'.', _).
t_uni_surr_char_code :- char_code(_, 0xD800).

t_uni_range_x :- read_one_text('\'\\x110000\\\'.', _).
t_uni_range_u8 :- read_one_text('\'\\U00110000\'.', _).
t_uni_range_char_code :- char_code(_, 0x110000).

t_uni_invalid_utf8 :- read_one_bytes([39, 255, 254, 39, 46, 10], _).

t_uni_char_code :-
    char_code(Ch0, 0), char_code(Ch0, 0),
    char_code(ChL, 955), ChL == 'λ',
    char_code(ChE, 0x1F600), ChE == '😀',
    char_code(ChMax, 0x10FFFF), char_code(ChMax, 0x10FFFF).

t_uni_atom_ops :-
    atom_length('λ😀', 2),
    atom_chars('λ😀', ['λ', '😀']),
    atom_codes('λ😀', [955, 128512]),
    atom_concat('λ', '😀', 'λ😀'),
    sub_atom('λ😀', 1, 1, 0, '😀'),
    sub_atom('λ😀', 0, 1, 1, 'λ').

% ---- Driver ----

run_all :-
    iso_run('iso1.syn.text.sequence', t_syn_text_sequence),
    iso_run('iso1.syn.term.end', t_syn_term_end),
    iso_run('iso1.syn.term.end.graphic', t_syn_term_end_graphic),
    iso_run('iso1.syn.term.priority', t_syn_term_priority),
    iso_run('iso1.syn.term.specifier', t_syn_term_specifier),
    iso_expect_error('iso1.syn.term.nonassoc.xfx', t_syn_nonassoc_xfx, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.nonassoc.fx', t_syn_nonassoc_fx, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.nonassoc.xf', t_syn_nonassoc_xf, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.rightassoc', t_syn_rightassoc),
    iso_run('iso1.syn.term.leftassoc', t_syn_leftassoc),
    iso_expect_error('iso1.syn.term.arg999.compound', t_syn_arg999_compound, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.arg999.list', t_syn_arg999_list, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.arg999.bar', t_syn_arg999_bar, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.paren', t_syn_paren),
    iso_run('iso1.syn.term.curly', t_syn_curly),
    iso_run('iso1.syn.term.list', t_syn_list),
    iso_expect_error('iso1.syn.term.list.tail', t_syn_list_tail, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.bar.op', t_syn_bar_op),
    iso_expect_error('iso1.syn.term.bar.modify.low', t_syn_bar_mod_low, error(permission_error(modify, operator, '|'), _)),
    iso_expect_error('iso1.syn.term.bar.modify.1000', t_syn_bar_mod_1000, error(permission_error(modify, operator, '|'), _)),
    iso_expect_error('iso1.syn.term.bar.modify.prefix', t_syn_bar_mod_prefix, error(permission_error(modify, operator, '|'), _)),
    iso_expect_error('iso1.syn.term.bar.modify.del', t_syn_bar_mod_del, error(permission_error(modify, operator, '|'), _)),
    iso_expect_error('iso1.syn.term.comma.fixed', t_syn_comma_fixed, error(permission_error(modify, operator, ','), _)),
    iso_expect_error('iso1.syn.term.nospace', t_syn_nospace, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.negnum', t_syn_negnum),
    iso_run('iso1.syn.term.negnum.paren', t_syn_negnum_paren),
    iso_run('iso1.syn.term.op_as_atom', t_syn_op_as_atom),
    iso_expect_error('iso1.syn.term.op_as_atom.bare_comma', t_syn_op_as_atom_bare_comma, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.op_as_atom.unquoted_comma', t_syn_op_as_atom_unquoted_comma, error(syntax_error(_), _)),
    iso_expect_error('iso1.syn.term.op_as_atom.unparen_rhs', t_syn_op_as_atom_unparen_rhs, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.predefined_ops', t_syn_predefined_ops),
    iso_expect_error('iso1.syn.term.infix_postfix', t_syn_infix_postfix, error(permission_error(create, operator, foo_ip_test), _)),
    iso_expect_error('iso1.syn.term.no_op_brackets.nil', t_syn_no_op_nil, error(permission_error(create, operator, []), _)),
    iso_expect_error('iso1.syn.term.no_op_brackets.nil_list', t_syn_no_op_nil_list, error(permission_error(create, operator, []), _)),
    iso_expect_error('iso1.syn.term.no_op_brackets.curly', t_syn_no_op_curly, error(permission_error(create, operator, {}), _)),
    iso_run('iso1.syn.term.prefix_prefix', t_syn_prefix_prefix),
    iso_expect_error('iso1.syn.term.prefix_prefix.fx_reject', t_syn_prefix_fx_reject, error(syntax_error(_), _)),
    iso_run('iso1.syn.term.quoted_functor', t_syn_quoted_functor),
    iso_run('iso1.lex.layout.ws', t_lex_layout_ws),
    iso_run('iso1.lex.comment.line', t_lex_comment_line),
    iso_run('iso1.lex.comment.block', t_lex_comment_block),
    iso_expect_error('iso1.lex.comment.block.unclosed', t_lex_comment_block_unclosed, error(syntax_error(_), _)),
    iso_run('iso1.lex.char_conv', t_lex_char_conv),
    iso_run('iso1.lex.ident.atom', t_lex_ident_atom),
    iso_run('iso1.lex.ident.graphic', t_lex_ident_graphic),
    iso_run('iso1.lex.ident.solo', t_lex_ident_solo),
    iso_run('iso1.lex.var.named', t_lex_var_named),
    iso_run('iso1.lex.var.anon', t_lex_var_anon),
    iso_run('iso1.lex.quoted.atom', t_lex_quoted_atom),
    iso_run('iso1.lex.quoted.esc.meta', t_lex_esc_meta),
    iso_run('iso1.lex.quoted.esc.ctrl', t_lex_esc_ctrl),
    iso_run('iso1.lex.quoted.esc.cont', t_lex_esc_cont),
    iso_run('iso1.lex.quoted.esc.oct', t_lex_esc_oct),
    iso_expect_error('iso1.lex.quoted.esc.oct.unterm', t_lex_esc_oct_unterm, error(syntax_error(_), _)),
    iso_run('iso1.lex.quoted.esc.hex', t_lex_esc_hex),
    iso_expect_error('iso1.lex.quoted.esc.hex.unterm', t_lex_esc_hex_unterm, error(syntax_error(_), _)),
    iso_run('iso1.lex.quoted.esc.off', t_lex_esc_off),
    iso_expect_error('iso1.lex.quoted.raw_nl', t_lex_raw_nl, error(syntax_error(_), _)),
    iso_run('iso1.lex.int.dec', t_lex_int_dec),
    iso_run('iso1.lex.int.radix', t_lex_int_radix),
    iso_run('iso1.lex.int.charcode', t_lex_int_charcode),
    iso_run('iso1.lex.int.charcode.tc2_0qq', t_lex_int_charcode_tc2_0qq),
    iso_run('iso1.lex.float', t_lex_float),
    iso_expect_error('iso1.lex.float.dot5', t_lex_float_dot5, error(syntax_error(_), _)),
    iso_run('iso1.lex.dq.codes', t_lex_dq_codes),
    iso_run('iso1.lex.dq.chars', t_lex_dq_chars),
    iso_run('iso1.lex.dq.atom', t_lex_dq_atom),
    iso_run('iso1.lex.bq', t_lex_bq),
    iso_run('ulrich.syn.torture', t_ulrich_torture),
    iso_expect_error('ulrich.syn.torture.bad_bar_list', t_ulrich_bad_bar_list, error(syntax_error(_), _)),
    iso_expect_error('ulrich.syn.torture.bad_xfx', t_ulrich_bad_xfx, error(syntax_error(_), _)),
    iso_expect_error('ulrich.syn.torture.bad_comment_paren', t_ulrich_bad_comment_paren, error(syntax_error(_), _)),
    iso_expect_error('ulrich.syn.torture.maxmunch_comment', t_ulrich_maxmunch_comment, error(syntax_error(_), _)),
    iso_run('iso4.uni.utf8', t_uni_utf8),
    iso_run('iso4.uni.quoted_atom', t_uni_quoted_atom),
    iso_run('iso4.uni.dq', t_uni_dq),
    iso_run('iso4.uni.bq', t_uni_bq),
    iso_run('iso4.uni.charcode_lit', t_uni_charcode_lit),
    iso_run('iso4.uni.esc_x', t_uni_esc_x),
    iso_run('iso4.uni.esc_u4', t_uni_esc_u4),
    iso_expect_error('iso4.uni.esc_u4.short', t_uni_esc_u4_short, error(syntax_error(_), _)),
    iso_run('iso4.uni.esc_u8', t_uni_esc_u8),
    iso_expect_error('iso4.uni.esc_u8.short', t_uni_esc_u8_short, error(syntax_error(_), _)),
    iso_expect_error('iso4.uni.reject_surr.u4', t_uni_surr_u4, error(syntax_error(_), _)),
    iso_expect_error('iso4.uni.reject_surr.x', t_uni_surr_x, error(syntax_error(_), _)),
    iso_expect_error('iso4.uni.reject_surr.char_code', t_uni_surr_char_code, error(representation_error(character_code), _)),
    iso_expect_error('iso4.uni.reject_range.x', t_uni_range_x, error(syntax_error(_), _)),
    iso_expect_error('iso4.uni.reject_range.u8', t_uni_range_u8, error(syntax_error(_), _)),
    iso_expect_error('iso4.uni.reject_range.char_code', t_uni_range_char_code, error(representation_error(character_code), _)),
    iso_expect_error('iso4.uni.invalid_utf8', t_uni_invalid_utf8, error(_, _)),
    iso_run('iso4.uni.char_code', t_uni_char_code),
    iso_run('iso4.uni.atom_ops', t_uni_atom_ops).
