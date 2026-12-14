;;; R5RS Standard Scheme Environment Entry File (`--language=r5rs`).
;;;
;;; Case-insensitive identifiers, `#f` strictly distinct from `'()`,
;;; normative `syntax-rules` (`define-syntax`, `let-syntax`, `letrec-syntax`),
;;; `values` / `call-with-values`, `dynamic-wind`, memoizing `delay` / `force`,
;;; `eval` / `scheme-report-environment` (5) / `null-environment` (5) /
;;; `interaction-environment` / `load`, and the full R5RS standard procedures.
;;;
;;; Load order (see `share/rscheme/r5rs/manifest`):
;;;   1. common/list.scm
;;;   2. common/control.scm
;;;   3. common/char.scm
;;;   4. common/string.scm
;;;   5. common/vector.scm
;;;   6. common/math.scm
;;;   7. common/io.scm    (once core port primitives are exposed by ScmUnits/ScmExpand)
;;;   8. r5rs/io.scm      (once R5RS port/transcript primitives are exposed)
;;;   9. r5rs/control.scm
;;;  10. r5rs/macros.scm
;;;  11. r5rs/env.scm
;;;  12. r5rs/init.scm
