% Standalone Pure ISO Prolog Kernel Benchmark & Native x86-64 (--native) Verification.
% Exercises naive reverse, mergesort on Peano numbers, cut scoping, backtracking,
% and deep unification with zero runtime dependencies (--standalone --target=stack).

app([], Y, Y).
app([H|T], Y, [H|R]) :- app(T, Y, R).

nrev([], []).
nrev([H|T], R) :- nrev(T, RT), app(RT, [H], R).

% Peano comparison & mergesort
ple(z, _).
ple(s(X), s(Y)) :- ple(X, Y).

split([], [], []).
split([X], [X], []).
split([X, Y|Rest], [X|Xs], [Y|Ys]) :- split(Rest, Xs, Ys).

merge([], Ys, Ys) :- !.
merge(Xs, [], Xs) :- !.
merge([X|Xs], [Y|Ys], [X|Zs]) :-
    ple(X, Y), !,
    merge(Xs, [Y|Ys], Zs).
merge([X|Xs], [Y|Ys], [Y|Zs]) :-
    merge([X|Xs], Ys, Zs).

msort([], []) :- !.
msort([X], [X]) :- !.
msort(L, Sorted) :-
    split(L, A, B),
    msort(A, SA),
    msort(B, SB),
    merge(SA, SB, Sorted).

% Nondeterministic member + cut scoping
mem(X, [X|_]).
mem(X, [_|T]) :- mem(X, T).

first_common(L1, L2, X) :-
    mem(X, L1),
    mem(X, L2),
    !.

bench_go(Rev, Sorted, Common) :-
    nrev([a, b, c, d, e, f, g, h], Rev),
    msort([s(s(s(z))), s(z), s(s(s(s(z)))), z, s(s(z))], Sorted),
    first_common([p, q, r, s], [x, r, q], Common).
