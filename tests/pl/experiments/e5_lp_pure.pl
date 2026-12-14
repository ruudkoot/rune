% E5.3b (Pure Prolog): Exact same 4-variable integer LP solved via
% pure-Prolog exhaustive integer lattice search over [0..10]^4 (14,641 points).

loop_x(X, BestO, BestV, BestO, BestV) :- X > 10, !.
loop_x(X, BestO0, BestV0, BestO, BestV) :-
    loop_y(X, 0, BestO0, BestV0, BestO1, BestV1),
    X1 is X + 1,
    loop_x(X1, BestO1, BestV1, BestO, BestV).

loop_y(_, Y, BestO, BestV, BestO, BestV) :- Y > 10, !.
loop_y(X, Y, BestO0, BestV0, BestO, BestV) :-
    loop_z(X, Y, 0, BestO0, BestV0, BestO1, BestV1),
    Y1 is Y + 1,
    loop_y(X, Y1, BestO1, BestV1, BestO, BestV).

loop_z(_, _, Z, BestO, BestV, BestO, BestV) :- Z > 10, !.
loop_z(X, Y, Z, BestO0, BestV0, BestO, BestV) :-
    loop_w(X, Y, Z, 0, BestO0, BestV0, BestO1, BestV1),
    Z1 is Z + 1,
    loop_z(X, Y, Z1, BestO1, BestV1, BestO, BestV).

loop_w(_, _, _, W, BestO, BestV, BestO, BestV) :- W > 10, !.
loop_w(X, Y, Z, W, BestO0, BestV0, BestO, BestV) :-
    (   X + Y + Z + W =< 20,
        2*X + 3*Y + Z + 2*W >= 25,
        X + 2*Y + 3*Z + W >= 22,
        3*X + Y + 2*Z + 4*W >= 30,
        Obj is 3*X + 2*Y + 4*Z + 5*W,
        Obj < BestO0
    ->  BestO1 = Obj, BestV1 = [X, Y, Z, W]
    ;   BestO1 = BestO0, BestV1 = BestV0
    ),
    W1 is W + 1,
    loop_w(X, Y, Z, W1, BestO1, BestV1, BestO, BestV).

run_e5_lp_pure :-
    loop_x(0, 999999, none, Opt, Vtx),
    write('lp_pure='), write(r(Opt, Vtx)), nl.
