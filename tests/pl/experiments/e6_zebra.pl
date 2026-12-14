% E6.5: Classic 5-house Zebra puzzle repeated 20 times.
% Pure structural ISO Prolog (runs on WamInterp, Tier 2, stack VM, standalone
% runeopt native x86-64, swipl, and gprolog).

mem(X, [X|_]).
mem(X, [_|T]) :- mem(X, T).

nextto(X, Y, List) :- iright(X, Y, List).
nextto(X, Y, List) :- iright(Y, X, List).

iright(L, R, [L, R | _]).
iright(L, R, [_ | T]) :- iright(L, R, T).

zebra(Water, Zebra) :-
    Houses = [h(norwegian, _, _, _, _), _, h(_, _, _, milk, _), _, _],
    mem(h(englishman, _, _, _, red), Houses),
    mem(h(spaniard, dog, _, _, _), Houses),
    mem(h(_, _, _, coffee, green), Houses),
    mem(h(ukrainian, _, _, tea, _), Houses),
    iright(h(_, _, _, _, ivory), h(_, _, _, _, green), Houses),
    mem(h(_, snails, winston, _, _), Houses),
    mem(h(_, _, kools, _, yellow), Houses),
    nextto(h(_, _, chesterfield, _, _), h(_, fox, _, _, _), Houses),
    nextto(h(_, _, kools, _, _), h(_, horse, _, _, _), Houses),
    mem(h(_, _, luckystrike, orange_juice, _), Houses),
    mem(h(japanese, _, parliaments, _, _), Houses),
    nextto(h(norwegian, _, _, _, _), h(_, _, _, _, blue), Houses),
    mem(h(Water, _, _, water, _), Houses),
    mem(h(Zebra, zebra, _, _, _), Houses).

twenty(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(s(z))))))))))))))))))))).

rep_zebra(z, Last, Last) :- !.
rep_zebra(s(N), _, Out) :-
    zebra(W, Z),
    !,
    rep_zebra(N, ans(W, Z), Out).

run_e6_zebra(Ans) :-
    twenty(N),
    rep_zebra(N, none, Ans).
