;;; R4RS Appendix High-Level Macro Support (`--language=r4rs --ext=r4rs-macros`).
;;;
;;; `define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-rules`, and `...`
;;; are bound at expansion time by `ScmExpand` exclusively when `--ext=r4rs-macros`
;;; is enabled. No extra user-visible bindings are injected into top-level scope.
