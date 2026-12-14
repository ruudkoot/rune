:- module(m_priv_src).
:- export([pub/1]).
:- end_module(m_priv_src).

:- module(m_priv_dst).
:- import(m_priv_src, [secret/1]).
:- end_module(m_priv_dst).

:- body(m_priv_src).
pub(1).
secret(2).
:- end_body(m_priv_src).
