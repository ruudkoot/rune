% Helper file for ISO 7.4.2.7 include/1 conformance test.
:- op(500, xfx, inc_op).
included_fact(a inc_op b).
included_fact(42).
