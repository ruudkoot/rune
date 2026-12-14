% E6.1: Warren naive reverse nrev(30) repeated 100 times (49,600 inferences).
% Pure structural ISO Prolog (no arithmetic builtins) so it runs identically on
% WamInterp, runevm Tier 2, runevm-stack, runeopt (--standalone), swipl, and gprolog.

app([], Y, Y).
app([X|Xs], Y, [X|Zs]) :- app(Xs, Y, Zs).

nrev([], []).
nrev([X|Xs], R) :- nrev(Xs, Ys), app(Ys, [X], R).

list30([a1,a2,a3,a4,a5,a6,a7,a8,a9,a10,
        a11,a12,a13,a14,a15,a16,a17,a18,a19,a20,
        a21,a22,a23,a24,a25,a26,a27,a28,a29,a30]).

ten(s(s(s(s(s(s(s(s(s(s(z))))))))))).

rep_inner(z, _, Last, Last) :- !.
rep_inner(s(N), L, _, Out) :-
    nrev(L, R),
    rep_inner(N, L, R, Out).

rep_outer(z, _, _, Last, Last) :- !.
rep_outer(s(M), Inner, L, _, Out) :-
    rep_inner(Inner, L, none, R),
    rep_outer(M, Inner, L, R, Out).

first_elem([H|_], H).

run_e6_nrev(Head) :-
    list30(L),
    ten(T),
    rep_outer(T, T, L, none, Rev),
    first_elem(Rev, Head).
