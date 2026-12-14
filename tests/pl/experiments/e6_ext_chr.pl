% E6.10 (CHR): primes(100) sieve (25 primes) + leq partial-order cycle collapse.
:- use_module(library(chr)).
:- use_module(library(lists)).

:- chr_constraint leq/2, upto/1, prime/1.

refl  @ leq(X, X) <=> true.
anti  @ leq(X, Y), leq(Y, X) <=> X = Y.
idem  @ leq(X, Y) \ leq(X, Y) <=> true.
trans @ leq(X, Y), leq(Y, Z) ==> leq(X, Z).

sieve_done @ upto(1) <=> true.
sieve_gen  @ upto(N) <=> N > 1 | N1 is N - 1, prime(N), upto(N1).
sieve_drop @ prime(I) \ prime(J) <=> 0 =:= J mod I | true.

run_e6_chr :-
    findall(Cnt, (upto(100), findall(P, find_chr_constraint(prime(P)), Ps), length(Ps, Cnt)), [PrimeCnt]),
    leq(A, B), leq(B, C), leq(C, A),
    A = 42,
    write('chr_primes_leq='), write(r(PrimeCnt, B, C)), nl.
