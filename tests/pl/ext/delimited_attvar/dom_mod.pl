:- module(dom_mod, [domain/2, attribute_goals//1, project_attributes/2]).

domain(X, Dom) :-
    (   var(X)
    ->  put_attr(X, dom_mod, Dom)
    ;   member_eq(X, Dom)
    ).

attr_unify_hook(Dom, Value) :-
    (   get_attr(Value, dom_mod, Dom2)
    ->  intersect(Dom, Dom2, Inter),
        Inter \= [],
        (   Inter = [Single]
        ->  del_attr(Value, dom_mod),
            Value = Single
        ;   put_attr(Value, dom_mod, Inter)
        )
    ;   var(Value)
    ->  put_attr(Value, dom_mod, Dom)
    ;   member_eq(Value, Dom)
    ).

attribute_goals(X) -->
    { get_attr(X, dom_mod, Dom) },
    [dom_mod:domain(X, Dom)].

project_attributes(QVars, AVars) :-
    drop_non_query(AVars, QVars).

drop_non_query([], _).
drop_non_query([V|Vs], QVars) :-
    (   var_in(V, QVars)
    ->  true
    ;   del_attr(V, dom_mod)
    ),
    drop_non_query(Vs, QVars).

var_in(V, [H|T]) :- (V == H -> true ; var_in(V, T)).
member_eq(X, [H|T]) :- (X == H -> true ; member_eq(X, T)).

intersect([], _, []).
intersect([H|T], L, R) :-
    (   member_eq(H, L)
    ->  R = [H|R1]
    ;   R = R1
    ),
    intersect(T, L, R1).
