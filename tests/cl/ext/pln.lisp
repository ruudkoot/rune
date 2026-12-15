;;;; Package-Local Nicknames (PLN) Test Suite (--ext=pln, M27).
;;;; Differential suite across rlisp (ext/pln.lisp) and SBCL (SB-EXT).

(in-package "COMMON-LISP-USER")

(defpackage "PLN-TEST"
  (:use "COMMON-LISP")
  #+rlisp (:import-from "RLISP-PLN"
                        "ADD-PACKAGE-LOCAL-NICKNAME"
                        "REMOVE-PACKAGE-LOCAL-NICKNAME"
                        "PACKAGE-LOCAL-NICKNAMES"
                        "PACKAGE-LOCALLY-NICKNAMED-BY-LIST")
  #+sbcl (:import-from "SB-EXT"
                       "ADD-PACKAGE-LOCAL-NICKNAME"
                       "REMOVE-PACKAGE-LOCAL-NICKNAME"
                       "PACKAGE-LOCAL-NICKNAMES"
                       "PACKAGE-LOCALLY-NICKNAMED-BY-LIST"))

(in-package "PLN-TEST")

(defun assert-true (label val)
  (unless val
    (write-string "FAIL: ")
    (write-line label)
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (write-string "FAIL: ")
    (write-string label)
    (write-string " got=")
    (write-string (prin1-to-string got))
    (write-string " expected=")
    (write-line (prin1-to-string expected))
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-signals (label thunk)
  (let ((ok nil))
    #+sbcl
    (handler-case (funcall thunk)
      (error () (setq ok t)))
    #+rlisp
    (block err-blk
      (let ((h (lambda (c) (declare (ignore c)) (setq ok t) (return-from err-blk nil))))
        (cl::$handler-bind (list (cons 't h)) thunk)))
    (assert-true label ok)))

(defun pkg-name-of (p)
  (cond
    ((stringp p) p)
    ((fboundp 'package-name) (funcall (fdefinition 'package-name) p))
    (t (prin1-to-string p))))

(defun sorted-pln-names (pkg-des)
  (sort (mapcar (lambda (pair) (cons (car pair) (pkg-name-of (cdr pair))))
                (package-local-nicknames pkg-des))
        #'string< :key #'car))

(defun sorted-nicknamed-by (pkg-des)
  (sort (mapcar #'pkg-name-of (package-locally-nicknamed-by-list pkg-des))
        #'string<))

;;; ---- 1. Package, Features & Zero ANSI Leakage ----

#+rlisp
(progn
  (assert-true ":PACKAGE-LOCAL-NICKNAMES in *features*"
               (member :package-local-nicknames *features*))
  (assert-true ":RLISP-PLN in *features*"
               (member :rlisp-pln *features*))
  (when (fboundp 'find-package)
    (assert-true "RLISP-PLN package exists"
                 (funcall (fdefinition 'find-package) "RLISP-PLN")))
  (when (fboundp 'find-symbol)
    (assert-true "ADD-PACKAGE-LOCAL-NICKNAME not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "ADD-PACKAGE-LOCAL-NICKNAME" "COMMON-LISP")))
    (assert-true "REMOVE-PACKAGE-LOCAL-NICKNAME not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "REMOVE-PACKAGE-LOCAL-NICKNAME" "COMMON-LISP")))
    (assert-true "PACKAGE-LOCAL-NICKNAMES not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "PACKAGE-LOCAL-NICKNAMES" "COMMON-LISP")))
    (assert-true "PACKAGE-LOCALLY-NICKNAMED-BY-LIST not leaked into COMMON-LISP"
                 (null (funcall (fdefinition 'find-symbol) "PACKAGE-LOCALLY-NICKNAMED-BY-LIST" "COMMON-LISP")))))

;;; ---- 2. DEFPACKAGE :local-nicknames & Reader Resolution ----

(defpackage "PLN-TARGET-A"
  (:use "COMMON-LISP")
  (:export "ALPHA"))

(defun pln-target-a:alpha () 101)

(defpackage "PLN-TARGET-B"
  (:use "COMMON-LISP")
  (:export "BETA"))

(defun pln-target-b:beta () 202)

(defpackage "PLN-CLIENT"
  (:use "COMMON-LISP")
  (:local-nicknames ("TA" "PLN-TARGET-A") ("TB" "PLN-TARGET-B")))

(in-package "PLN-CLIENT")

(pln-test::assert-equal "DEFPACKAGE PLN reader resolves TA:ALPHA" (ta:alpha) 101)
(pln-test::assert-equal "DEFPACKAGE PLN reader resolves TB:BETA" (tb:beta) 202)

(in-package "PLN-TEST")

(when (fboundp 'find-package)
  (assert-true "Local nickname TA is not global in PLN-TEST"
               (null (funcall (fdefinition 'find-package) "TA")))
  (let ((*package* (funcall (fdefinition 'find-package) "PLN-CLIENT")))
    (assert-equal "FIND-PACKAGE inside PLN-CLIENT resolves TA -> PLN-TARGET-A"
                  (funcall (fdefinition 'package-name)
                           (funcall (fdefinition 'find-package) "TA"))
                  "PLN-TARGET-A")))

(when (or #+sbcl t #+rlisp rlisp-pln::*%pln-native-ok*)
  (assert-equal "DEFPACKAGE package-local-nicknames"
                (sorted-pln-names "PLN-CLIENT")
                '(("TA" . "PLN-TARGET-A") ("TB" . "PLN-TARGET-B")))
  (assert-equal "DEFPACKAGE package-locally-nicknamed-by-list A"
                (sorted-nicknamed-by "PLN-TARGET-A")
                '("PLN-CLIENT"))
  (assert-equal "DEFPACKAGE package-locally-nicknamed-by-list B"
                (sorted-nicknamed-by "PLN-TARGET-B")
                '("PLN-CLIENT")))

;;; ---- 3. Runtime Add / Remove / Query / Error Checks ----

(defpackage "PLN-DYN-CLIENT"
  (:use "COMMON-LISP")
  (:nicknames "PLN-DYN-NICK"))

(assert-equal "initially empty package-local-nicknames"
              (package-local-nicknames "PLN-DYN-CLIENT")
              nil)

(let ((ret (add-package-local-nickname "XA" "PLN-TARGET-A" "PLN-DYN-CLIENT")))
  (assert-equal "add-package-local-nickname returns target package"
                (pkg-name-of ret)
                "PLN-DYN-CLIENT"))

(assert-equal "package-local-nicknames after add XA"
              (sorted-pln-names "PLN-DYN-CLIENT")
              '(("XA" . "PLN-TARGET-A")))

(assert-true "PLN-DYN-CLIENT in package-locally-nicknamed-by-list of PLN-TARGET-A"
             (member "PLN-DYN-CLIENT" (sorted-nicknamed-by "PLN-TARGET-A") :test #'string=))

;; Idempotent re-add of same (nick, target) succeeds
(add-package-local-nickname :xa :pln-target-a :pln-dyn-client)
(assert-equal "idempotent re-add preserves single binding"
              (sorted-pln-names "PLN-DYN-CLIENT")
              '(("XA" . "PLN-TARGET-A")))

;; Default optional package-designator uses *package*
(when (fboundp 'find-package)
  (let ((*package* (funcall (fdefinition 'find-package) "PLN-DYN-CLIENT")))
    (add-package-local-nickname "XB" "PLN-TARGET-B")
    (assert-equal "add with default *package*"
                  (sorted-pln-names "PLN-DYN-CLIENT")
                  '(("XA" . "PLN-TARGET-A") ("XB" . "PLN-TARGET-B")))
    (assert-true "remove with default *package* returns T"
                 (remove-package-local-nickname "XB"))
    (assert-true "remove missing with default *package* returns NIL"
                 (null (remove-package-local-nickname "XB")))))

;; Remove explicit
(assert-true "remove-package-local-nickname XA returns T"
             (remove-package-local-nickname "XA" "PLN-DYN-CLIENT"))
(assert-true "second remove-package-local-nickname XA returns NIL"
             (null (remove-package-local-nickname "XA" "PLN-DYN-CLIENT")))
(assert-equal "package-local-nicknames empty after removals"
              (package-local-nicknames "PLN-DYN-CLIENT")
              nil)
(assert-true "PLN-DYN-CLIENT removed from nicknamed-by-list"
             (not (member "PLN-DYN-CLIENT" (sorted-nicknamed-by "PLN-TARGET-A") :test #'string=)))

;; Error conditions
(add-package-local-nickname "XC" "PLN-TARGET-A" "PLN-DYN-CLIENT")
(assert-signals "conflict on existing nickname pointing to different package"
                (lambda ()
                  (add-package-local-nickname "XC" "PLN-TARGET-B" "PLN-DYN-CLIENT")))
(assert-signals "reserved nickname CL rejected"
                (lambda ()
                  (add-package-local-nickname "CL" "PLN-TARGET-A" "PLN-DYN-CLIENT")))
(assert-signals "reserved nickname COMMON-LISP rejected"
                (lambda ()
                  (add-package-local-nickname "COMMON-LISP" "PLN-TARGET-A" "PLN-DYN-CLIENT")))
(assert-signals "reserved nickname KEYWORD rejected"
                (lambda ()
                  (add-package-local-nickname "KEYWORD" "PLN-TARGET-A" "PLN-DYN-CLIENT")))
(assert-signals "self package name as local nickname rejected"
                (lambda ()
                  (add-package-local-nickname "PLN-DYN-CLIENT" "PLN-TARGET-A" "PLN-DYN-CLIENT")))

(when (or #+sbcl t (fboundp 'find-package))
  (assert-signals "self package nickname as local nickname rejected"
                  (lambda ()
                    (add-package-local-nickname "PLN-DYN-NICK" "PLN-TARGET-A" "PLN-DYN-CLIENT")))
  (assert-signals "unknown package in package-local-nicknames signals error"
                  (lambda ()
                    (package-local-nicknames "PLN-NONEXISTENT-PKG-XYZ")))
  (assert-signals "unknown package in add-package-local-nickname signals error"
                  (lambda ()
                    (add-package-local-nickname "XD" "PLN-NONEXISTENT-PKG-XYZ" "PLN-DYN-CLIENT"))))

(remove-package-local-nickname "XC" "PLN-DYN-CLIENT")

(write-line "ALL_PLN_PASS")
