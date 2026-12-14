;;; IEEE Std 1178-1990 Standard Scheme Environment Entry File (`--language=ieee`).
;;;
;;; Strictly case-insensitive, `#f` distinct from `'()`, macro-free
;;; (no `define-syntax`, `let-syntax`, `letrec-syntax`, `syntax-rules`),
;;; and omits R4RS optional procedures (`delay`/`force`, `load`,
;;; `char-ready?`, `with-input-from-file`, `with-output-to-file`,
;;; `transcript-on`, `transcript-off`).
;;;
;;; Load order (see `share/rscheme/ieee/manifest`):
;;;   1. common/list.scm
;;;   2. common/control.scm
;;;   3. common/char.scm
;;;   4. common/string.scm
;;;   5. common/vector.scm
;;;   6. common/math.scm
;;;   7. common/io.scm   (once core port primitives are exposed by ScmUnits/ScmExpand)
;;;   8. ieee/init.scm
;;;
;;; All IEEE 1178-1990 core definitions are provided by the shared modules above
;;; together with the compiler's `Ieee1178` core forms and primitives.
