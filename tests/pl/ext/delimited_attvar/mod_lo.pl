:- module(mod_lo, [lo_bound/2]).

lo_bound(X, Lo) :-
    (   var(X)
    ->  put_attr(X, mod_lo, Lo)
    ;   X >= Lo
    ).

attr_unify_hook(Lo, Val) :-
    (   var(Val)
    ->  (   get_attr(Val, mod_lo, Lo2)
        ->  (Lo >= Lo2 -> Max = Lo ; Max = Lo2),
            put_attr(Val, mod_lo, Max)
        ;   put_attr(Val, mod_lo, Lo)
        )
    ;   Val >= Lo
    ).
