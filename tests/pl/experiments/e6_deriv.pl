% E6.4: Warren/Aquarius symbolic differentiation (times10, divide10, log10, ops8)
% repeated 200 times. Pure structural ISO Prolog (runs on WamInterp, Tier 2,
% stack VM, standalone runeopt native x86-64, swipl, and gprolog).

d(U+V, X, DU+DV) :- !, d(U, X, DU), d(V, X, DV).
d(U-V, X, DU-DV) :- !, d(U, X, DU), d(V, X, DV).
d(U*V, X, DU*V+U*DV) :- !, d(U, X, DU), d(V, X, DV).
d(U/V, X, (DU*V-U*DV)/(V*V)) :- !, d(U, X, DU), d(V, X, DV).
d(exp(U), X, exp(U)*DU) :- !, d(U, X, DU).
d(log(U), X, DU/U) :- !, d(U, X, DU).
d(X, X, one) :- !.
d(_, _, zero).

deriv_suite(r(D1, D2, D3, D4)) :-
    d((((((((x*x)*x)*x)*x)*x)*x)*x)*x, x, D1),
    d((((((((x/x)/x)/x)/x)/x)/x)/x)/x, x, D2),
    d(log(log(log(log(log(log(log(log(log(x))))))))), x, D3),
    d((x+one)*((x*x+two)*(x*x*x+three)), x, D4).

ten(s(s(s(s(s(s(s(s(s(s(z))))))))))).
twenty(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(z))))))))))))))))))))).

rep_d_inner(z, Last, Last) :- !.
rep_d_inner(s(N), _, Out) :-
    deriv_suite(R),
    rep_d_inner(N, R, Out).

rep_d_outer(z, _, Last, Last) :- !.
rep_d_outer(s(M), Inner, _, Out) :-
    rep_d_inner(Inner, none, R),
    rep_d_outer(M, Inner, R, Out).

top_tag(r(A+_, _/_, _/_, _+_), ok(Tag)) :-
    ( A = _+_ -> Tag = plus ; Tag = other ).

run_e6_deriv(Res) :-
    twenty(W),
    ten(T),
    rep_d_outer(W, T, none, Out),
    top_tag(Out, Res).
