;;; R5RS Normative High-Level Macro Support (`--language=r5rs`, R5RS 4.3, 5.3).
;;;
;;; `define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-rules`, and `...`
;;; are normatively bound at expansion time by `ScmExpand` whenever
;;; `--language=r5rs` is selected (no `--ext` flag required).
;;; R7RS-only macro extensions (`syntax-error`, custom `syntax-rules` ellipsis,
;;; `_` literal-override) and R6RS `syntax-case` are strictly excluded.
