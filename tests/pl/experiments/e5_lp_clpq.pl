% E5.3b / E6 (CLP(Q)): 4-variable exact rational mixed-integer LP via library(clpq)
% (lib/simplex + lib/rational over Link.unitCode).
:- use_module(library(clpq)).

solve_mip_clpq(Opt, Vtx) :-
    { X >= 0, X =< 10,
      Y >= 0, Y =< 10,
      Z >= 0, Z =< 10,
      W >= 0, W =< 10,
      2*X + 3*Y + Z + 2*W >= 25,
      X + 2*Y + 3*Z + W >= 22,
      3*X + Y + 2*Z + 4*W >= 30,
      X + Y + Z + W =< 20 },
    bb_inf([X, Y, Z, W], 3*X + 2*Y + 4*Z + 5*W, Opt, Vtx).

run_e5_lp_clpq :-
    solve_mip_clpq(Opt, Vtx),
    write('lp_clpq='), write(r(Opt, Vtx)), nl.
