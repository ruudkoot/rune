% ISO/IEC 13211-1 Clause 8.11-8.14 (Streams, Character/Code/Byte/Term I/O,
% Operators, Character Conversions) and Part 4 Unicode Stream I/O Conformance Suite.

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

io_file(text, '/tmp/rprolog_iso_io_text.tmp').
io_file(bin, '/tmp/rprolog_iso_io_bin.tmp').
io_file(term, '/tmp/rprolog_iso_io_term.tmp').
io_file(uni, '/tmp/rprolog_iso_io_uni.tmp').

% ---- 8.11 Streams ----

t_8_11_1_current_input :-
    current_input(S),
    nonvar(S),
    stream_property(S, input),
    catch(current_input(not_a_stream), E, true),
    E = error(domain_error(stream, not_a_stream), _).

t_8_11_2_current_output :-
    current_output(S),
    nonvar(S),
    stream_property(S, output),
    catch(current_output(not_a_stream), E, true),
    E = error(domain_error(stream, not_a_stream), _).

t_8_11_3_set_input :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, a),
    close(Out),
    current_input(OrigIn),
    open(P, read, In),
    set_input(In),
    current_input(Cur),
    Cur == In,
    get_char(Ch),
    set_input(OrigIn),
    close(In),
    Ch == a,
    % Output stream rejected for set_input
    current_output(OrigOut),
    catch(set_input(OrigOut), E, true),
    E = error(permission_error(input, stream, _), _).

t_8_11_4_set_output :-
    io_file(text, P),
    current_output(OrigOut),
    open(P, write, Out),
    set_output(Out),
    current_output(Cur),
    Cur == Out,
    put_char(z),
    nl,
    flush_output,
    set_output(OrigOut),
    close(Out),
    open(P, read, In),
    get_char(In, C1),
    get_char(In, C2),
    close(In),
    C1 == z,
    C2 == '\n',
    % Input stream rejected for set_output
    current_input(OrigIn),
    catch(set_output(OrigIn), E, true),
    E = error(permission_error(output, stream, _), _).

t_8_11_5_open :-
    io_file(text, P),
    % write, append, alias, reposition, eof_action(eof_code)
    open(P, write, S1, [type(text), alias(iso_out_alias)]),
    put_char(iso_out_alias, x),
    close(iso_out_alias),
    open(P, append, S2),
    put_char(S2, y),
    close(S2),
    open(P, read, S3, [type(text), alias(iso_in_alias), eof_action(eof_code)]),
    get_char(iso_in_alias, C1),
    get_char(S3, C2),
    get_char(S3, C3),
    get_char(S3, C4),
    close(S3),
    C1 == x, C2 == y, C3 == end_of_file, C4 == end_of_file,
    % eof_action(error)
    open(P, read, S4, [type(text), eof_action(error)]),
    get_char(S4, _),
    get_char(S4, _),
    get_char(S4, Eof1),
    catch((get_char(S4, _), R = ok), Err, R = err(Err)),
    close(S4),
    Eof1 == end_of_file,
    R = err(error(permission_error(input, past_end_of_stream, _), _)),
    % Nonexistent file -> existence_error
    catch(open('/tmp/rprolog_iso_missing_file_77777.tmp', read, _), E2, true),
    E2 = error(existence_error(source_sink, _), _).

t_8_11_6_close :-
    io_file(text, P),
    open(P, write, S, [alias(iso_close_alias)]),
    put_char(S, a),
    close(S, [force(false)]),
    % Closed stream raises existence_error
    catch(put_char(S, b), E1, true),
    E1 = error(existence_error(stream, _), _),
    % Alias freed and reusable
    open(P, read, S2, [alias(iso_close_alias)]),
    get_char(iso_close_alias, Ch),
    close(iso_close_alias, [force(true)]),
    Ch == a.

t_8_11_7_flush_output :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, k),
    flush_output(Out),
    close(Out),
    flush_output,
    current_input(In),
    catch(flush_output(In), E, true),
    E = error(permission_error(output, stream, _), _).

t_8_11_8_stream_property :-
    io_file(text, P),
    open(P, write, Out, [type(text), alias(iso_prop_out)]),
    put_char(Out, a),
    put_char(Out, b),
    stream_property(Out, file_name(P)),
    stream_property(Out, mode(write)),
    stream_property(Out, output),
    stream_property(Out, alias(iso_prop_out)),
    stream_property(Out, type(text)),
    stream_property(Out, eof_action(_)),
    stream_property(Out, reposition(_)),
    stream_property(Out, position(_)),
    close(Out),
    open(P, read, In, [type(text)]),
    stream_property(In, input),
    stream_property(In, mode(read)),
    stream_property(In, end_of_stream(not)),
    get_char(In, _),
    get_char(In, _),
    get_char(In, end_of_file),
    stream_property(In, end_of_stream(past)),
    close(In),
    io_file(bin, PB),
    open(PB, write, BOut, [type(binary)]),
    stream_property(BOut, type(binary)),
    close(BOut).

t_8_11_8_at_end_of_stream :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, q),
    close(Out),
    open(P, read, In),
    \+ at_end_of_stream(In),
    get_char(In, q),
    at_end_of_stream(In),
    get_char(In, end_of_file),
    at_end_of_stream(In),
    close(In).

t_8_11_9_set_stream_position :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, a), put_char(Out, b), put_char(Out, c), put_char(Out, d),
    close(Out),
    open(P, read, In, [reposition(true)]),
    get_char(In, a),
    stream_property(In, position(Pos)),
    get_char(In, b),
    get_char(In, c),
    set_stream_position(In, Pos),
    get_char(In, B2),
    get_char(In, C2),
    close(In),
    B2 == b, C2 == c.

% ---- 8.12 Character & Code I/O ----

t_8_12_1_get_char :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, 'A'),
    put_char(Out, 'λ'),
    close(Out),
    open(P, read, In),
    get_char(In, C1),
    get_char(In, C2),
    get_char(In, C3),
    close(In),
    C1 == 'A', C2 == 'λ', C3 == end_of_file,
    % Rejects binary stream
    io_file(bin, PB),
    open(PB, write, BO, [type(binary)]),
    put_byte(BO, 65),
    close(BO),
    open(PB, read, BI, [type(binary)]),
    catch((get_char(BI, _), R = ok), E, R = err(E)),
    close(BI),
    R = err(error(permission_error(input, binary_stream, _), _)).

t_8_12_1_get_code :-
    io_file(text, P),
    open(P, write, Out),
    put_code(Out, 65),
    put_code(Out, 955),
    close(Out),
    open(P, read, In),
    get_code(In, K1),
    get_code(In, K2),
    get_code(In, K3),
    close(In),
    K1 == 65, K2 == 955, K3 == -1.

t_8_12_2_peek_char :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, m),
    put_char(Out, n),
    close(Out),
    open(P, read, In),
    peek_char(In, P1),
    peek_char(In, P2),
    get_char(In, G1),
    peek_char(In, P3),
    close(In),
    P1 == m, P2 == m, G1 == m, P3 == n.

t_8_12_2_peek_code :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, m),
    put_char(Out, n),
    close(Out),
    open(P, read, In),
    peek_code(In, PK1),
    peek_code(In, PK2),
    get_code(In, G1),
    peek_code(In, PK3),
    close(In),
    PK1 == 109, PK2 == 109, G1 == 109, PK3 == 110.

t_8_12_3_put_char :-
    io_file(text, P),
    open(P, write, Out),
    put_char(Out, h),
    catch(put_char(Out, multi), E1, true),
    close(Out),
    E1 = error(type_error(character, multi), _),
    open(P, read, In),
    get_char(In, C),
    close(In),
    C == h.

t_8_12_3_put_code :-
    io_file(text, P),
    open(P, write, Out),
    put_code(Out, 105),
    catch(put_code(Out, -1), E2, true),
    close(Out),
    E2 = error(representation_error(character_code), _),
    open(P, read, In),
    get_code(In, K),
    close(In),
    K == 105.

t_8_12_3_nl :-
    io_file(text, P),
    open(P, write, Out),
    nl(Out),
    close(Out),
    open(P, read, In),
    get_code(In, K),
    close(In),
    K == 10.

% ---- 8.13 Binary Byte I/O ----

t_8_13_1_get_byte :-
    io_file(bin, PB),
    open(PB, write, BO, [type(binary)]),
    put_byte(BO, 0),
    put_byte(BO, 255),
    close(BO),
    open(PB, read, BI, [type(binary)]),
    get_byte(BI, B0),
    get_byte(BI, B1),
    get_byte(BI, B2),
    close(BI),
    B0 == 0, B1 == 255, B2 == -1,
    io_file(text, PT),
    open(PT, read, TI, [type(text)]),
    catch((get_byte(TI, _), R = ok), E3, R = err(E3)),
    close(TI),
    R = err(error(permission_error(input, text_stream, _), _)).

t_8_13_2_peek_byte :-
    io_file(bin, PB),
    open(PB, write, BO, [type(binary)]),
    put_byte(BO, 127),
    close(BO),
    open(PB, read, BI, [type(binary)]),
    peek_byte(BI, P0),
    peek_byte(BI, P1),
    get_byte(BI, B0),
    close(BI),
    P0 == 127, P1 == 127, B0 == 127.

t_8_13_3_put_byte :-
    io_file(bin, PB),
    open(PB, write, BO, [type(binary)]),
    put_byte(BO, 42),
    catch(put_byte(BO, -1), E1, true),
    catch(put_byte(BO, 256), E2, true),
    close(BO),
    E1 = error(type_error(byte, -1), _),
    E2 = error(type_error(byte, 256), _),
    open(PB, read, BI, [type(binary)]),
    get_byte(BI, B),
    close(BI),
    B == 42.

% ---- 8.14 Term I/O, Operators, Character Conversions ----

t_8_14_1_read_term :-
    io_file(term, P),
    open(P, write, Out),
    write(Out, 'f(X, Y, X, Z).'), nl(Out),
    close(Out),
    open(P, read, In),
    read_term(In, T1, [variables(Vs), variable_names(VNs), singletons(Ss)]),
    read_term(In, T2, []),
    close(In),
    T1 = f(A, B, A2, C),
    A == A2, A \== B, B \== C,
    Vs == [A, B, C],
    VNs == ['X'=A, 'Y'=B, 'Z'=C],
    Ss == ['Y'=B, 'Z'=C],
    T2 == end_of_file,
    % Syntax error
    open(P, write, Out2),
    write(Out2, 'a + .'), nl(Out2),
    close(Out2),
    open(P, read, In2),
    catch((read_term(In2, _, []), R = ok), E, R = err(E)),
    close(In2),
    R = err(error(syntax_error(_), _)).

t_8_14_1_read :-
    io_file(term, P),
    open(P, write, Out),
    write(Out, 'first_term(1).'), nl(Out),
    write(Out, 'second_term(42).'), nl(Out),
    close(Out),
    open(P, read, In),
    read(In, T1),
    read(In, T2),
    read(In, T3),
    close(In),
    T1 == first_term(1),
    T2 == second_term(42),
    T3 == end_of_file.

t_8_14_2_write_term :-
    io_file(term, P),
    open(P, write, Out),
    write_term(Out, f('$VAR'(0), '$VAR'(26)), [numbervars(true), quoted(true)]), put_char(Out, '.'), nl(Out),
    write_term(Out, f(V1, V2), [variable_names(['Alpha'=V1, 'Beta'=V2])]), put_char(Out, '.'), nl(Out),
    close(Out),
    open(P, read, In),
    read_term(In, R4, [variable_names(VN4)]),
    read_term(In, R5, [variable_names(VN5)]),
    close(In),
    R4 = f(X0, X26), VN4 = ['A'=X0, 'A1'=X26],
    R5 = f(VA, VB), VN5 = ['Alpha'=VA, 'Beta'=VB].

t_8_14_2_write :-
    io_file(term, P),
    open(P, write, Out),
    write(Out, '$VAR'(0)), put_char(Out, '.'), nl(Out),
    close(Out),
    open(P, read, In),
    read_term(In, R1, [variable_names(VN1)]),
    close(In),
    var(R1), VN1 = ['A'=R1].

t_8_14_2_writeq :-
    io_file(term, P),
    open(P, write, Out),
    writeq(Out, 'a b'('c''d', [1, 2], (a + b) * c)), put_char(Out, '.'), nl(Out),
    close(Out),
    open(P, read, In),
    read(In, R2),
    close(In),
    R2 == 'a b'('c''d', [1, 2], (a + b) * c).

t_8_14_2_write_canonical :-
    io_file(term, P),
    open(P, write, Out),
    write_canonical(Out, [1, 2] + a), put_char(Out, '.'), nl(Out),
    close(Out),
    open(P, read, In),
    read(In, R3),
    close(In),
    R3 == ([1, 2] + a).

t_8_14_3_op :-
    op(450, yfx, [iso_op_a, iso_op_b]),
    current_op(450, yfx, iso_op_a),
    op(0, yfx, [iso_op_a, iso_op_b]),
    \+ current_op(_, _, iso_op_a),
    catch(op(1201, fx, bad_pri), E1, true),
    E1 = error(domain_error(operator_priority, 1201), _),
    catch(op(500, bad_spec, bad_s), E2, true),
    E2 = error(domain_error(operator_specifier, bad_spec), _).

t_8_14_4_current_op :-
    op(450, yfx, iso_cop_x),
    findall(Op, current_op(450, yfx, Op), Ops),
    member_chk(iso_cop_x, Ops),
    current_op(700, xfx, '='),
    op(0, yfx, iso_cop_x),
    \+ current_op(_, _, iso_cop_x).

t_8_14_5_char_conversion :-
    char_conversion(p, q),
    current_char_conversion(p, q),
    char_conversion(p, p),
    \+ (current_char_conversion(p, Out), Out \== p),
    catch(char_conversion(ab, c), E1, true),
    E1 = error(type_error(character, ab), _).

t_8_14_6_current_char_conv :-
    char_conversion(r, s),
    findall(I-O, current_char_conversion(I, O), Pairs),
    member_chk(r-s, Pairs),
    char_conversion(r, r).

% ---- Part 4 Unicode Stream I/O & Quoted Round-Trip ----

t_uni_stream_io :-
    io_file(uni, P),
    open(P, write, Out, [type(text)]),
    put_char(Out, 'λ'),
    put_code(Out, 0x1F600),
    put_char(Out, '日'),
    close(Out),
    open(P, read, In, [type(text)]),
    peek_char(In, P1),
    get_char(In, C1),
    peek_code(In, PK2),
    get_code(In, K2),
    get_char(In, C3),
    get_char(In, Eof),
    close(In),
    P1 == 'λ', C1 == 'λ', PK2 == 0x1F600, K2 == 0x1F600, C3 == '日', Eof == end_of_file.

t_uni_write_quoted :-
    io_file(uni, P),
    atom_codes(CtrlAtom, [97, 7, 10, 9, 0, 955, 128512, 39, 92]),
    open(P, write, Out, [type(text)]),
    writeq(Out, f(CtrlAtom, 'λ😀')),
    put_char(Out, '.'),
    nl(Out),
    close(Out),
    open(P, read, In, [type(text)]),
    read(In, T),
    close(In),
    T == f(CtrlAtom, 'λ😀').

member_chk(X, [X|_]) :- !.
member_chk(X, [_|T]) :- member_chk(X, T).

% ---- Driver ----

run_all :-
    iso_run('iso1.bi.8_11_1.current_input', t_8_11_1_current_input),
    iso_run('iso1.bi.8_11_2.current_output', t_8_11_2_current_output),
    iso_run('iso1.bi.8_11_3.set_input', t_8_11_3_set_input),
    iso_run('iso1.bi.8_11_4.set_output', t_8_11_4_set_output),
    iso_run('iso1.bi.8_11_5.open', t_8_11_5_open),
    iso_run('iso1.bi.8_11_6.close', t_8_11_6_close),
    iso_run('iso1.bi.8_11_7.flush_output', t_8_11_7_flush_output),
    iso_run('iso1.bi.8_11_8.stream_property', t_8_11_8_stream_property),
    iso_run('iso1.bi.8_11_8.at_end_of_stream', t_8_11_8_at_end_of_stream),
    iso_run('iso1.bi.8_11_9.set_stream_position', t_8_11_9_set_stream_position),
    iso_run('iso1.bi.8_12_1.get_char', t_8_12_1_get_char),
    iso_run('iso1.bi.8_12_1.get_code', t_8_12_1_get_code),
    iso_run('iso1.bi.8_12_2.peek_char', t_8_12_2_peek_char),
    iso_run('iso1.bi.8_12_2.peek_code', t_8_12_2_peek_code),
    iso_run('iso1.bi.8_12_3.put_char', t_8_12_3_put_char),
    iso_run('iso1.bi.8_12_3.put_code', t_8_12_3_put_code),
    iso_run('iso1.bi.8_12_3.nl', t_8_12_3_nl),
    iso_run('iso1.bi.8_13_1.get_byte', t_8_13_1_get_byte),
    iso_run('iso1.bi.8_13_2.peek_byte', t_8_13_2_peek_byte),
    iso_run('iso1.bi.8_13_3.put_byte', t_8_13_3_put_byte),
    iso_run('iso1.bi.8_14_1.read_term', t_8_14_1_read_term),
    iso_run('iso1.bi.8_14_1.read', t_8_14_1_read),
    iso_run('iso1.bi.8_14_2.write_term', t_8_14_2_write_term),
    iso_run('iso1.bi.8_14_2.write', t_8_14_2_write),
    iso_run('iso1.bi.8_14_2.writeq', t_8_14_2_writeq),
    iso_run('iso1.bi.8_14_2.write_canonical', t_8_14_2_write_canonical),
    iso_run('iso1.bi.8_14_3.op', t_8_14_3_op),
    iso_run('iso1.bi.8_14_4.current_op', t_8_14_4_current_op),
    iso_run('iso1.bi.8_14_5.char_conversion', t_8_14_5_char_conversion),
    iso_run('iso1.bi.8_14_6.current_char_conv', t_8_14_6_current_char_conv),
    iso_run('iso4.uni.stream_io', t_uni_stream_io),
    iso_run('iso4.uni.write_quoted', t_uni_write_quoted).
