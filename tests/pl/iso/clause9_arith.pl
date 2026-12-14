% ISO/IEC 13211-1 Clause 9 (Arithmetic Functors, Bitwise Operations,
% Bignum/Float Semantics, and Exact ISO Evaluation Errors) Conformance Suite.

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

% ---- 9.1 Simple arithmetic functors ----

t_9_1_add :-
    A is 2 + 3, A == 5,
    B is 1000000000000000000000000000000 + 1,
    B == 1000000000000000000000000000001,
    C is 2 + 1.5, float(C), C =:= 3.5,
    D is 1.25 + 2.75, float(D), D =:= 4.0,
    catch(_ is 1.0e308 + 1.0e308, E, true),
    E = error(evaluation_error(float_overflow), _).

t_9_1_pos :-
    A is +5, A == 5, integer(A),
    B is +(-5), B == -5, integer(B),
    C is +1.5, float(C), C =:= 1.5,
    catch(_ is +(a), E, true),
    E = error(type_error(evaluable, a/0), _).

t_9_1_sub :-
    A is 10 - 3, A == 7,
    B is 1000000000000000000000000000001 - 1000000000000000000000000000000,
    B == 1,
    C is 5.5 - 2, float(C), C =:= 3.5.

t_9_1_neg :-
    A is -(5), A == -5, integer(A),
    B is -(-5), B == 5,
    C is -(-1.5), float(C), C =:= 1.5,
    D is -(0.0), float(D), D =:= 0.0.

t_9_1_mul :-
    A is 6 * 7, A == 42,
    Big is (10 ^ 30) * (10 ^ 30),
    BigE is 10 ^ 60,
    Big == BigE,
    C is 2 * 3.5, float(C), C =:= 7.0,
    catch(_ is 1.0e308 * 10.0, E, true),
    E = error(evaluation_error(float_overflow), _).

t_9_1_fdiv :-
    A is 5 / 2, float(A), A =:= 2.5,
    B is 4 / 2, float(B), B =:= 2.0,
    catch(_ is 1 / 0, E1, true),
    E1 = error(evaluation_error(zero_divisor), _),
    catch(_ is 1.0 / 0.0, E2, true),
    E2 = error(evaluation_error(zero_divisor), _).

t_9_1_idiv :-
    A is 7 // 2, A == 3,
    B is -7 // 2, B == -3,
    C is 7 // -2, C == -3,
    D is -7 // -2, D == 3,
    catch(_ is 1 // 0, E1, true),
    E1 = error(evaluation_error(zero_divisor), _),
    catch(_ is 1.0 // 1, E2, true),
    E2 = error(type_error(integer, 1.0), _).

t_9_1_rem :-
    A is 7 rem 2, A == 1,
    B is -7 rem 2, B == -1,
    C is 7 rem -2, C == 1,
    D is -7 rem -2, D == -1,
    % Identity: X =:= (X // Y) * Y + (X rem Y)
    -7 =:= (-7 // 2) * 2 + (-7 rem 2),
    7 =:= (7 // -2) * (-2) + (7 rem -2),
    catch(_ is 1 rem 0, E1, true),
    E1 = error(evaluation_error(zero_divisor), _),
    catch(_ is 1.0 rem 2, E2, true),
    E2 = error(type_error(integer, 1.0), _).

t_9_1_div :-
    A is 7 div 2, A == 3,
    B is -7 div 2, B == -4,
    C is 7 div -2, C == -4,
    D is -7 div -2, D == 3,
    catch(_ is 1 div 0, E1, true),
    E1 = error(evaluation_error(zero_divisor), _),
    catch(_ is 1.0 div 2, E2, true),
    E2 = error(type_error(integer, 1.0), _).

t_9_1_mod :-
    A is 7 mod 2, A == 1,
    B is -7 mod 2, B == 1,
    C is 7 mod -2, C == -1,
    D is -7 mod -2, D == -1,
    % Identity: X =:= (X div Y) * Y + (X mod Y)
    -7 =:= (-7 div 2) * 2 + (-7 mod 2),
    7 =:= (7 div -2) * (-2) + (7 mod -2),
    catch(_ is 1 mod 0, E1, true),
    E1 = error(evaluation_error(zero_divisor), _),
    catch(_ is 1.0 mod 2, E2, true),
    E2 = error(type_error(integer, 1.0), _).

t_9_1_abs :-
    A is abs(-5), A == 5, integer(A),
    B is abs(5), B == 5,
    C is abs(-2.5), float(C), C =:= 2.5,
    D is abs(0), D == 0.

t_9_1_sign :-
    A is sign(-5), A == -1, integer(A),
    B is sign(0), B == 0, integer(B),
    C is sign(5), C == 1, integer(C),
    D is sign(-2.5), float(D), D == -1.0,
    E is sign(0.0), float(E), E =:= 0.0,
    F is sign(2.5), float(F), F == 1.0.

t_9_1_float_int_part :-
    A is float_integer_part(3.75), float(A), A == 3.0,
    B is float_integer_part(-3.75), float(B), B == -3.0,
    catch(_ is float_integer_part(3), E, true),
    E = error(type_error(float, 3), _).

t_9_1_float_frac_part :-
    A is float_fractional_part(3.75), float(A), A =:= 0.75,
    B is float_fractional_part(-3.75), float(B), B =:= -0.75,
    catch(_ is float_fractional_part(3), E, true),
    E = error(type_error(float, 3), _).

t_9_1_float :-
    A is float(3), float(A), A == 3.0,
    B is float(3.5), float(B), B == 3.5,
    catch(_ is float(10 ^ 400), E, true),
    E = error(evaluation_error(float_overflow), _).

t_9_1_floor :-
    A is floor(2.9), A == 2, integer(A),
    B is floor(-2.1), B == -3, integer(B),
    C is floor(0.0), C == 0,
    catch(_ is floor(2), E, true),
    E = error(type_error(float, 2), _).

t_9_1_truncate :-
    A is truncate(2.9), A == 2, integer(A),
    B is truncate(-2.9), B == -2, integer(B),
    C is truncate(0.0), C == 0,
    catch(_ is truncate(2), E, true),
    E = error(type_error(float, 2), _).

t_9_1_round :-
    % Strict ISO 9.1.6 / R10: round(X) = floor(X + 0.5)
    A is round(0.5), A == 1, integer(A),
    B is round(-0.5), B == 0, integer(B),
    C is round(-1.5), C == -1, integer(C),
    D is round(2.4), D == 2,
    E is round(2.6), E == 3,
    F is round(0.49999999999999994), F == 0,
    catch(_ is round(2), Err, true),
    Err = error(type_error(float, 2), _).

t_9_1_ceiling :-
    A is ceiling(2.1), A == 3, integer(A),
    B is ceiling(-2.9), B == -2, integer(B),
    C is ceiling(0.0), C == 0,
    catch(_ is ceiling(2), E, true),
    E = error(type_error(float, 2), _).

t_9_1_max :-
    A is max(3, 5), A == 5, integer(A),
    B is max(3, 3.5), float(B), B == 3.5,
    C is max(5, 3.5), C == 5,
    D is max(-2, -5), D == -2.

t_9_1_min :-
    A is min(3, 5), A == 3, integer(A),
    B is min(3.5, 4), float(B), B == 3.5,
    C is min(3, 3.5), C == 3,
    D is min(-2, -5), D == -5.

% ---- 9.3 Other arithmetic functors ----

t_9_3_pow_float :-
    A is 2 ** 3, float(A), A == 8.0,
    B is 0 ** 0, float(B), B == 1.0,
    C is 4 ** 0.5, float(C), abs(C - 2.0) < 1.0e-12,
    D is 2 ** (-1), float(D), D =:= 0.5,
    catch(_ is (-2) ** 0.5, E1, true),
    E1 = error(evaluation_error(undefined), _).

t_9_3_pow_int :-
    % Strict ISO TC2 9.3.10 / R11
    A is 2 ^ 100, integer(A), A == 1267650600228229401496703205376,
    B is 0 ^ 0, B == 1, integer(B),
    C is 1 ^ (-5), C == 1, integer(C),
    D is (-1) ^ (-2), D == 1, integer(D),
    E is (-1) ^ (-3), E == -1, integer(E),
    F is 2.0 ^ (-1), float(F), F =:= 0.5,
    catch(_ is 2 ^ (-1), Err1, true),
    Err1 = error(type_error(float, 2), _),
    catch(_ is 0 ^ (-1), Err2, true),
    (   Err2 = error(evaluation_error(undefined), _)
    ;   Err2 = error(evaluation_error(zero_divisor), _)
    ).

t_9_3_sin :-
    A is sin(0), float(A), A =:= 0.0,
    B is sin(pi / 2), abs(B - 1.0) < 1.0e-12.

t_9_3_cos :-
    A is cos(0), float(A), A =:= 1.0,
    B is cos(pi), abs(B + 1.0) < 1.0e-12.

t_9_3_tan :-
    A is tan(0), float(A), A =:= 0.0,
    B is tan(pi / 4), abs(B - 1.0) < 1.0e-12.

t_9_3_asin :-
    A is asin(0), float(A), A =:= 0.0,
    B is asin(1), abs(B - pi / 2) < 1.0e-12,
    catch(_ is asin(2), E, true),
    E = error(evaluation_error(undefined), _).

t_9_3_acos :-
    A is acos(1), float(A), A =:= 0.0,
    B is acos(-1), abs(B - pi) < 1.0e-12,
    catch(_ is acos(-2), E, true),
    E = error(evaluation_error(undefined), _).

t_9_3_atan :-
    A is atan(0), float(A), A =:= 0.0,
    B is atan(1), abs(B - pi / 4) < 1.0e-12.

t_9_3_atan2 :-
    A is atan2(1, 1), abs(A - pi / 4) < 1.0e-12,
    B is atan2(1, -1), abs(B - 3 * pi / 4) < 1.0e-12,
    C is atan2(-1, -1), abs(C + 3 * pi / 4) < 1.0e-12,
    catch(_ is atan2(0, 0), E, true),
    E = error(evaluation_error(undefined), _).

t_9_3_exp :-
    A is exp(0), float(A), A =:= 1.0,
    B is exp(1), abs(B - 2.718281828459045) < 1.0e-12,
    catch(_ is exp(1000), E, true),
    E = error(evaluation_error(float_overflow), _).

t_9_3_log :-
    A is log(1), float(A), A =:= 0.0,
    B is log(exp(2)), abs(B - 2.0) < 1.0e-12,
    catch(_ is log(0), E1, true),
    E1 = error(evaluation_error(undefined), _),
    catch(_ is log(-1), E2, true),
    E2 = error(evaluation_error(undefined), _).

t_9_3_sqrt :-
    A is sqrt(4), float(A), A =:= 2.0,
    B is sqrt(0), float(B), B =:= 0.0,
    catch(_ is sqrt(-1), E, true),
    E = error(evaluation_error(undefined), _).

t_9_3_pi :-
    X is pi,
    float(X),
    abs(X - 3.141592653589793) < 1.0e-15.

% ---- 9.4 Bitwise functors ----

t_9_4_rshift :-
    A is 16 >> 2, A == 4,
    B is -16 >> 2, B == -4,
    C is -1 >> 1, C == -1,
    D is (1 << 100) >> 50, DE is 2 ^ 50, D == DE,
    catch(_ is 1.0 >> 1, E, true),
    E = error(type_error(integer, 1.0), _).

t_9_4_lshift :-
    A is 1 << 100, AE is 2 ^ 100, A == AE,
    B is -1 << 3, B == -8,
    C is 5 << 0, C == 5,
    catch(_ is 1.0 << 1, E, true),
    E = error(type_error(integer, 1.0), _).

t_9_4_bit_and :-
    A is 10 /\ 12, A == 8,
    B is -1 /\ 5, B == 5,
    C is -2 /\ -3, C == -4,
    catch(_ is 1.0 /\ 1, E, true),
    E = error(type_error(integer, 1.0), _).

t_9_4_bit_or :-
    A is 10 \/ 12, A == 14,
    B is -2 \/ 1, B == -1,
    catch(_ is 1.0 \/ 1, E, true),
    E = error(type_error(integer, 1.0), _).

t_9_4_bit_not :-
    A is \0, A == -1,
    B is \(-1), B == 0,
    C is \10, C == -11,
    D is \(-(2 ^ 80)), DE is (2 ^ 80) - 1, D == DE,
    catch(_ is \1.0, E, true),
    E = error(type_error(integer, 1.0), _).

t_9_4_bit_xor :-
    A is xor(10, 12), A == 6,
    B is xor(-1, 5), B == -6,
    C is xor(-2, -3), C == 3,
    catch(_ is xor(1.0, 1), E, true),
    E = error(type_error(integer, 1.0), _).

% ---- 9.0 Evaluation errors ----

t_9_0_err_evaluable :-
    catch(_ is foo(1), E1, true),
    E1 = error(type_error(evaluable, foo/1), _),
    catch(_ is bar, E2, true),
    E2 = error(type_error(evaluable, bar/0), _).

t_9_0_err_inst :-
    catch(_ is 1 + _, E, true),
    E = error(instantiation_error, _).

t_9_0_err_overflow :-
    catch(_ is 1.0e308 * 10.0, E1, true),
    E1 = error(evaluation_error(float_overflow), _),
    catch(_ is exp(1000.0), E2, true),
    E2 = error(evaluation_error(float_overflow), _).

t_9_0_err_undefined :-
    catch(_ is 0.0 / 0.0, E1, true),
    (   E1 = error(evaluation_error(undefined), _)
    ;   E1 = error(evaluation_error(zero_divisor), _)
    ),
    catch(_ is log(-1.0), E2, true),
    E2 = error(evaluation_error(undefined), _),
    catch(_ is sqrt(-1.0), E3, true),
    E3 = error(evaluation_error(undefined), _),
    catch(_ is atan2(0, 0), E4, true),
    E4 = error(evaluation_error(undefined), _).

% ---- Driver ----

run_all :-
    iso_run('iso1.eval.9_1.add', t_9_1_add),
    iso_run('iso1.eval.9_1.pos', t_9_1_pos),
    iso_run('iso1.eval.9_1.sub', t_9_1_sub),
    iso_run('iso1.eval.9_1.neg', t_9_1_neg),
    iso_run('iso1.eval.9_1.mul', t_9_1_mul),
    iso_run('iso1.eval.9_1.fdiv', t_9_1_fdiv),
    iso_run('iso1.eval.9_1.idiv', t_9_1_idiv),
    iso_run('iso1.eval.9_1.rem', t_9_1_rem),
    iso_run('iso1.eval.9_1.div', t_9_1_div),
    iso_run('iso1.eval.9_1.mod', t_9_1_mod),
    iso_run('iso1.eval.9_1.abs', t_9_1_abs),
    iso_run('iso1.eval.9_1.sign', t_9_1_sign),
    iso_run('iso1.eval.9_1.float_int_part', t_9_1_float_int_part),
    iso_run('iso1.eval.9_1.float_frac_part', t_9_1_float_frac_part),
    iso_run('iso1.eval.9_1.float', t_9_1_float),
    iso_run('iso1.eval.9_1.floor', t_9_1_floor),
    iso_run('iso1.eval.9_1.truncate', t_9_1_truncate),
    iso_run('iso1.eval.9_1.round', t_9_1_round),
    iso_run('iso1.eval.9_1.ceiling', t_9_1_ceiling),
    iso_run('iso1.eval.9_1.max', t_9_1_max),
    iso_run('iso1.eval.9_1.min', t_9_1_min),
    iso_run('iso1.eval.9_3.pow_float', t_9_3_pow_float),
    iso_run('iso1.eval.9_3.pow_int', t_9_3_pow_int),
    iso_run('iso1.eval.9_3.sin', t_9_3_sin),
    iso_run('iso1.eval.9_3.cos', t_9_3_cos),
    iso_run('iso1.eval.9_3.tan', t_9_3_tan),
    iso_run('iso1.eval.9_3.asin', t_9_3_asin),
    iso_run('iso1.eval.9_3.acos', t_9_3_acos),
    iso_run('iso1.eval.9_3.atan', t_9_3_atan),
    iso_run('iso1.eval.9_3.atan2', t_9_3_atan2),
    iso_run('iso1.eval.9_3.exp', t_9_3_exp),
    iso_run('iso1.eval.9_3.log', t_9_3_log),
    iso_run('iso1.eval.9_3.sqrt', t_9_3_sqrt),
    iso_run('iso1.eval.9_3.pi', t_9_3_pi),
    iso_run('iso1.eval.9_4.rshift', t_9_4_rshift),
    iso_run('iso1.eval.9_4.lshift', t_9_4_lshift),
    iso_run('iso1.eval.9_4.bit_and', t_9_4_bit_and),
    iso_run('iso1.eval.9_4.bit_or', t_9_4_bit_or),
    iso_run('iso1.eval.9_4.bit_not', t_9_4_bit_not),
    iso_run('iso1.eval.9_4.bit_xor', t_9_4_bit_xor),
    iso_run('iso1.eval.err.evaluable', t_9_0_err_evaluable),
    iso_run('iso1.eval.err.inst', t_9_0_err_inst),
    iso_run('iso1.eval.err.overflow', t_9_0_err_overflow),
    iso_run('iso1.eval.err.undefined', t_9_0_err_undefined).
