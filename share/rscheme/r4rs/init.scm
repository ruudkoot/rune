;;; R4RS Standard Scheme Environment Entry File (`--language=r4rs`).
;;;
;;; Case-insensitive, `#f` distinct from `'()`, macro-free by default
;;; (R4RS Appendix `define-syntax`/`let-syntax`/`letrec-syntax`/`syntax-rules`
;;; are enabled strictly behind `--ext=r4rs-macros`).
;;;
;;; Load order (see `share/rscheme/r4rs/manifest`):
;;;   1. common/list.scm
;;;   2. common/control.scm
;;;   3. common/char.scm
;;;   4. common/string.scm
;;;   5. common/vector.scm
;;;   6. common/math.scm
;;;   7. common/io.scm   (once core port primitives are exposed)
;;;   8. r4rs/io.scm     (once R4RS port/transcript primitives are exposed)
;;;   9. r4rs/init.scm
;;;  10. r4rs/macros.scm (only when `--ext=r4rs-macros` is enabled)
