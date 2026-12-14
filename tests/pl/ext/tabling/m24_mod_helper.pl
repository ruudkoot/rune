% Helper module for testing abolish_module_tables/1 in m24_manage.pl
:- module(m24_mod_helper, [m24mh_t/2, m24mh_add/2, m24mh_reset/0]).

:- dynamic m24mh_d/2.
m24mh_d(x, 1).

:- table m24mh_t/2.
m24mh_t(A, B) :- m24mh_d(A, B).

m24mh_add(A, B) :- assertz(m24mh_d(A, B)).

m24mh_reset :-
    retractall(m24mh_d(_, _)),
    assertz(m24mh_d(x, 1)).
