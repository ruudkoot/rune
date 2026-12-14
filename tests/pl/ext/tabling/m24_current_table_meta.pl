% M24: Tests meta-calling current_table/2 inside findall/3 WITHOUT any prior
% static call to current_table/2 (verifies $call_compiled/2 autoExtMods fallback).

:- table m24ct_p/2.
m24ct_p(a, 1).
m24ct_p(b, 2).

m24ct_run :-
    findall(Y, m24ct_p(a, Y), _),
    findall(Y, m24ct_p(b, Y), _),
    findall(K, (current_table(V, _), V = m24ct_p(K, _)), Ks),
    sort(Ks, KsS),
    write('CASE current_table_meta_only: '), write(KsS), nl.
