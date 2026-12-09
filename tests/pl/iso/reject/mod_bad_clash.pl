:- module(m_cl1).
:- export([clash_p/1]).
:- end_module(m_cl1).

:- module(m_cl2).
:- export([clash_p/1]).
:- end_module(m_cl2).

:- module(m_cl_dst).
:- import(m_cl1, [clash_p/1]).
:- import(m_cl2, [clash_p/1]).
:- end_module(m_cl_dst).

:- body(m_cl1).
clash_p(1).
:- end_body(m_cl1).

:- body(m_cl2).
clash_p(2).
:- end_body(m_cl2).
