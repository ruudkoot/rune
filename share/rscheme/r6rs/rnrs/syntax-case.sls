#!r6rs
(library (rnrs syntax-case (6))
  (export
    make-variable-transformer
    identifier?
    bound-identifier=?
    free-identifier=?
    syntax-case
    syntax
    quasisyntax
    unsyntax
    unsyntax-splicing
    with-syntax
    datum->syntax
    syntax->datum
    generate-temporaries
    syntax-violation
    ...
    _)
  (import (rscheme core)))
