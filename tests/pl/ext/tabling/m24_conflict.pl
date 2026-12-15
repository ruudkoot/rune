% Conflicting table directives MUST be rejected at compile time.
:- table p/1.
:- table p(min).
p(1).
