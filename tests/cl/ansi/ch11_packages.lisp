;;;; ANSI Common Lisp Chapter 11: Packages.
;;;; Covers MAKE-PACKAGE, RENAME-PACKAGE, DELETE-PACKAGE, LIST-ALL-PACKAGES,
;;;; PACKAGEP, PACKAGE-*, FIND-*, INTERN, UNINTERN, EXPORT, UNEXPORT, IMPORT,
;;;; SHADOW, SHADOWING-IMPORT, USE-PACKAGE, UNUSE-PACKAGE, DO-SYMBOLS,
;;;; DO-EXTERNAL-SYMBOLS, DO-ALL-SYMBOLS, DEFPACKAGE, IN-PACKAGE.

(defun check (label expected actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (equal actual expected)
    (error "FAIL: ~A expected ~S, got ~S" label expected actual))
  actual)

(defpackage #:ch11-base
  (:use #:cl)
  (:nicknames #:ch11b)
  (:export #:base-fn #:conflict-sym))

(defpackage #:ch11-client
  (:use #:cl #:ch11-base)
  (:shadow #:conflict-sym)
  (:export #:client-val))

(check "defpackage-introspection" '(t t t t t t t)
       (list (packagep (find-package "CH11-BASE"))
            (string= (package-name "CH11B") "CH11-BASE")
            (equal (package-nicknames "CH11-BASE") '("CH11B"))
            (not (null (member (find-package "CH11-BASE") (package-use-list "CH11-CLIENT"))))
            (not (null (member (find-package "CH11-CLIENT") (package-used-by-list "CH11-BASE"))))
            (not (null (member "CONFLICT-SYM"
                               (mapcar #'symbol-name (package-shadowing-symbols "CH11-CLIENT"))
                               :test #'string=)))
            (not (null (member (find-package "CH11-BASE") (list-all-packages))))))

;;; Programmatic package API: MAKE-PACKAGE, RENAME-PACKAGE, INTERN, EXPORT, IMPORT, etc.
(let* ((p1 (make-package "CH11-DYN-A" :nicknames '("CH11DA") :use '("COMMON-LISP")))
       (p2 (make-package "CH11-DYN-B" :use '("COMMON-LISP"))))
  (multiple-value-bind (s1 st1) (intern "ALPHA" p1)
    (multiple-value-bind (s1b st1b) (find-symbol "ALPHA" p1)
      (export s1 p1)
      (multiple-value-bind (s1c st1c) (find-symbol "ALPHA" p1)
        (use-package p1 p2)
        (multiple-value-bind (s-inh st-inh) (find-symbol "ALPHA" p2)
          (unuse-package p1 p2)
          (let ((after-unuse (nth-value 0 (find-symbol "ALPHA" p2))))
            (import s1 p2)
            (multiple-value-bind (s-imp st-imp) (find-symbol "ALPHA" p2)
              (unexport s1 p1)
              (multiple-value-bind (s1d st1d) (find-symbol "ALPHA" p1)
                (let* ((sh-sym (intern "SHADOWED-X" p1))
                       (_ (shadowing-import sh-sym p2))
                       (sh-in-p2 (package-shadowing-symbols p2))
                       (found-all (find-all-symbols "ALPHA"))
                       (unint-res (unintern s-imp p2))
                       (renamed (rename-package p2 "CH11-DYN-B2" '("CH11DB2")))
                       (rname (package-name renamed))
                       (rnicks (package-nicknames renamed)))
                  (declare (ignore _))
                  (let ((ext-syms nil)
                        (pres-syms nil)
                        (all-hits 0))
                    (do-external-symbols (sym "CH11-BASE")
                      (push (symbol-name sym) ext-syms))
                    (do-symbols (sym p1)
                      (when (eq (symbol-package sym) p1)
                        (push (symbol-name sym) pres-syms)))
                    (do-all-symbols (sym)
                      (when (string= (symbol-name sym) "ALPHA")
                        (setq all-hits (1+ all-hits))))
                    (let ((del1 (delete-package p1))
                          (del2 (delete-package renamed)))
                      (check "dyn-pkg-ops"
                             '(t nil :internal t :external t :inherited nil t :internal t
                               :internal t t t "CH11-DYN-B2" ("CH11DB2")
                               ("BASE-FN" "CONFLICT-SYM") ("ALPHA" "SHADOWED-X") t t t t)
                             (list (eq s1 s1b) st1 st1b
                                  (eq s1 s1c) st1c
                                  (eq s-inh s1) st-inh
                                  after-unuse
                                  (eq s-imp s1) st-imp
                                  (eq s1d s1) st1d
                                  (not (null (member sh-sym sh-in-p2)))
                                  (not (null (member s1 found-all)))
                                  unint-res
                                  rname rnicks
                                  (sort ext-syms #'string<)
                                  (sort pres-syms #'string<)
                                  (>= all-hits 1)
                                  del1 del2
                                  (null (package-name p1)))))))))))))))

;;; Name-conflict error check
(let ((pa (make-package "CH11-C-A" :use nil))
      (pb (make-package "CH11-C-B" :use nil)))
  (export (intern "DUP" pa) pa)
  (export (intern "DUP" pb) pb)
  (let ((caught (handler-case
                    (progn (use-package (list pa pb) (make-package "CH11-C-C" :use nil))
                           :no-error)
                  (package-error () :package-error))))
    (ignore-errors (delete-package "CH11-C-C"))
    (delete-package pa)
    (delete-package pb)
    (check "pkg-conflict" :package-error caught)))

;;; WITH-PACKAGE-ITERATOR check
(let ((pw (make-package "CH11-WPI" :use nil)))
  (let ((sa (intern "A" pw))
        (sb (intern "B" pw)))
    (export sa pw)
    (let ((seen nil))
      (with-package-iterator (next (list pw) :internal :external)
        (loop
          (multiple-value-bind (more sym acc pkg) (next)
            (unless more (return))
            (when (eq pkg pw)
              (push (list (symbol-name sym) acc) seen)))))
      (let ((sorted (sort seen (lambda (x y) (string< (car x) (car y))))))
        (delete-package pw)
        (check "with-package-iterator" '(t (("A" :external) ("B" :internal)))
               (list (symbolp sb) sorted))))))

(write-line "ALL_CH11_PASS")
