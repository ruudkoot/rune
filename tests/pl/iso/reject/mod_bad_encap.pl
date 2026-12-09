:- module(m_encap).
:- export([pub/1]).
:- end_module(m_encap).

:- body(m_encap).
pub(1).
priv(2).
:- end_body(m_encap).

go(X) :- m_encap:priv(X).
