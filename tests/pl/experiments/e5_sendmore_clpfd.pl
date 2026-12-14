% E5.3a (CLP(FD)): SEND + MORE = MONEY via library(clpfd) (lib/fd over Link.unitCode).
:- use_module(library(clpfd)).

send_more_money([S,E,N,D,M,O,R,Y]) :-
    Vars = [S,E,N,D,M,O,R,Y],
    Vars ins 0..9,
    all_distinct(Vars),
    S #\= 0, M #\= 0,
    1000*S + 100*E + 10*N + D
    + 1000*M + 100*O + 10*R + E
    #= 10000*M + 1000*O + 100*N + 10*E + Y,
    labeling([ff], Vars).

run_e5_sendmore_clpfd :-
    findall(S, send_more_money(S), Sols),
    write('sendmore_clpfd='), write(Sols), nl.
