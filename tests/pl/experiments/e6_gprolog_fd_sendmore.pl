% E6 (GNU Prolog native FD): SEND + MORE = MONEY for gprolog comparison.

send_more_money([S,E,N,D,M,O,R,Y]) :-
    Vars = [S,E,N,D,M,O,R,Y],
    fd_domain(Vars, 0, 9),
    fd_all_different(Vars),
    S #\= 0, M #\= 0,
    1000*S + 100*E + 10*N + D
    + 1000*M + 100*O + 10*R + E
    #= 10000*M + 1000*O + 100*N + 10*E + Y,
    fd_labeling(Vars, [variable_method(first_fail)]).

run_gprolog_sendmore_fd :-
    findall(S, send_more_money(S), Sols),
    write('sendmore_gprolog_fd='), write(Sols), nl.
