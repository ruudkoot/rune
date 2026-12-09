% E7 Quintus/SWI module 3: leaf report formatter (edited during E7 incremental test).
:- module(format_mod, [report/4]).

report(ReachCnt, Fib20, Q6Cnt, Smm) :-
    write(e7_swi(v1, ReachCnt, Fib20, Q6Cnt, Smm)), nl.
