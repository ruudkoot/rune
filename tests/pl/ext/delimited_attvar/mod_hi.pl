:- module(mod_hi, [hi_bound/2]).

hi_bound(X, Hi) :-
    (   var(X)
    ->  put_attr(X, mod_hi, Hi)
    ;   X =< Hi
    ).

attr_unify_hook(Hi, Val) :-
    (   var(Val)
    ->  (   get_attr(Val, mod_hi, Hi2)
        ->  (Hi =< Hi2 -> Min = Hi ; Min = Hi2),
            put_attr(Val, mod_hi, Min)
        ;   put_attr(Val, mod_hi, Hi)
        )
    ;   Val =< Hi
    ).
