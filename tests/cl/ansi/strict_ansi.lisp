;;;; Strict --language=ansi zero-extension-leakage verification (CLHS 1 & 26).
;;;; Verifies that none of rlisp's 5 gated extensions leak into *FEATURES*,
;;;; packages, COMMON-LISP, or COMMON-LISP-USER when compiled/run with --language=ansi.

(defun show (label val)
  (write-string label)
  (write-string ": ")
  (prin1 val)
  (terpri)
  (unless (eq val t)
    (error "FAIL: ~A expected T, got ~S" label val))
  val)

(let ((ext-features '(:rlisp-mop :closer-mop :gray-streams :package-local-nicknames :rlisp-pln
                      :extensible-sequences :rlisp-os :rlisp-ext))
      (ext-packages '("RLISP-MOP" "MOP" "CLOSER-MOP" "RLISP-GRAY" "RLISP-PLN"
                      "RLISP-SEQUENCE" "RLISP-EXT" "RLISP-OS" "OS" "UIOP-MIN"))
      (ext-symbols '("FINALIZE-INHERITANCE" "CLASS-SLOTS" "FUNDAMENTAL-STREAM"
                     "ADD-PACKAGE-LOCAL-NICKNAME" "MAKE-SEQUENCE-LIKE"
                     "RUN-PROGRAM" "GETENV"))
      (cl-ext-count 0))
  (do-external-symbols (s "COMMON-LISP")
    (declare (ignore s))
    (setq cl-ext-count (1+ cl-ext-count)))
  (show "ansi-features"
        (and (not (null (member :ansi-cl *features*)))
             (not (null (member :common-lisp *features*)))))
  (show "cl-export-count-978" (= cl-ext-count 978))
  (show "cl-user-uses-only-cl"
        (equal (package-use-list "COMMON-LISP-USER")
               (list (find-package "COMMON-LISP"))))
  (show "no-ext-features"
        (every (lambda (f) (null (member f *features*))) ext-features))
  (show "no-ext-packages"
        (every (lambda (p) (null (find-package p))) ext-packages))
  (show "no-ext-symbols-in-cl"
        (every (lambda (s) (null (find-symbol s "COMMON-LISP"))) ext-symbols))
  (show "no-ext-symbols-in-cl-user"
        (every (lambda (s) (null (find-symbol s "COMMON-LISP-USER"))) ext-symbols)))

(write-line "ALL_STRICT_ANSI_PASS")
