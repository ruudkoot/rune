;;;; Package-Local Nicknames Extension (--ext=pln, M27).
;;;; Implements the Common Lisp Package-Local Nicknames (PLN) protocol in
;;;; RLISP-PLN without leaking any symbols into COMMON-LISP.
;;;; 100% eval-free (no EVAL, LOAD, COMPILE, COMPILE-FILE, READ, MACROEXPAND).

(defpackage "RLISP-PLN"
  (:use "COMMON-LISP")
  (:export
   "ADD-PACKAGE-LOCAL-NICKNAME"
   "REMOVE-PACKAGE-LOCAL-NICKNAME"
   "PACKAGE-LOCAL-NICKNAMES"
   "PACKAGE-LOCALLY-NICKNAMED-BY-LIST"))

(in-package "RLISP-PLN")

;;; ---- Register *features* entries for --ext=pln ----

(defvar cl:*features* '(:ansi-cl :common-lisp :ieee-floating-point :rlisp))
(pushnew ':package-local-nicknames cl:*features*)
(pushnew ':rlisp-pln cl:*features*)

;;; ---- Native Backend Guard ----

;; Native %PLN-* backend enabled for both ClInterp and compiled runevm.
(defvar *%pln-native-ok* t)

;;; ---- Condition & Designator Helpers ----

(defun %pln-type-error (datum expected)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'type-error :datum datum :expected-type expected))
      (error (concatenate 'string
                          "type-error: expected "
                          (prin1-to-string expected)
                          ", got "
                          (prin1-to-string datum)))))

(defun %pln-package-error (pkg msg)
  (if (fboundp 'make-condition)
      (error (funcall (fdefinition 'make-condition)
                      'package-error :package pkg))
      (error msg)))

(defun %pln-string-designator (x who)
  (cond
    ((stringp x) x)
    ((symbolp x) (symbol-name x))
    ((characterp x) (make-string 1 :initial-element x))
    (t (progn who (%pln-type-error x 'string-designator)))))

(defun %pln-packagep (x)
  (if (fboundp 'packagep)
      (funcall (fdefinition 'packagep) x)
      nil))

(defun %pln-find-package (name)
  (if (fboundp 'find-package)
      (funcall (fdefinition 'find-package) name)
      nil))

(defun %pln-package-name (pkg)
  (if (fboundp 'package-name)
      (funcall (fdefinition 'package-name) pkg)
      nil))

(defun %pln-package-nicknames (pkg)
  (if (fboundp 'package-nicknames)
      (funcall (fdefinition 'package-nicknames) pkg)
      nil))

(defun %pln-resolve-package (pkg-des who)
  (cond
    ((%pln-packagep pkg-des)
     (when (and (fboundp 'package-name) (null (%pln-package-name pkg-des)))
       (%pln-package-error pkg-des (concatenate 'string who ": package has been deleted")))
     pkg-des)
    ((or (stringp pkg-des) (symbolp pkg-des) (characterp pkg-des))
     (let ((name (%pln-string-designator pkg-des who)))
       (if (fboundp 'find-package)
           (or (%pln-find-package name)
               (%pln-package-error pkg-des
                                   (concatenate 'string who ": no package named " name)))
           name)))
    (t
     (%pln-type-error pkg-des '(or package string symbol character)))))

(defun %pln-reserved-nick-p (nick)
  (or (string= nick "CL")
      (string= nick "COMMON-LISP")
      (string= nick "KEYWORD")))

(defun %pln-self-name-p (nick in-pkg)
  (if (%pln-packagep in-pkg)
      (let ((pname (%pln-package-name in-pkg))
            (nicks (%pln-package-nicknames in-pkg)))
        (or (and pname (string= nick pname))
            (and nicks (member nick nicks :test #'string=) t)))
      (and (stringp in-pkg) (string= nick in-pkg))))

;;; ---- Fallback Store (when %PLN-* SML primitives are not yet wired) ----

(defvar *%pln-fallback-table* nil)

(defun %pln-fallback-entry (pkg)
  (assoc pkg *%pln-fallback-table*
         :test (if (and (stringp pkg)) #'string= #'eq)))

(defun %pln-fallback-get (pkg)
  (let ((entry (%pln-fallback-entry pkg)))
    (if entry (cdr entry) nil)))

(defun %pln-fallback-set (pkg alist)
  (let ((entry (%pln-fallback-entry pkg)))
    (if entry
        (rplacd entry alist)
        (push (cons pkg alist) *%pln-fallback-table*)))
  alist)

;;; ---- Public Package-Local Nicknames API ----

(defun package-local-nicknames (package-designator)
  "Return an alist of (LOCAL-NICKNAME . ACTUAL-PACKAGE) for PACKAGE-DESIGNATOR."
  (let ((pkg (%pln-resolve-package package-designator "package-local-nicknames")))
    (if *%pln-native-ok*
        (cl::%pln-local-nicknames pkg)
        (mapcar (lambda (pair) (cons (car pair) (cdr pair)))
                (%pln-fallback-get pkg)))))

(defun package-locally-nicknamed-by-list (package-designator)
  "Return a list of packages that define a local nickname for PACKAGE-DESIGNATOR."
  (let ((target (%pln-resolve-package package-designator "package-locally-nicknamed-by-list")))
    (if *%pln-native-ok*
        (cl::%pln-locally-nicknamed-by-list target)
        (let ((eq-fn (if (stringp target) #'string= #'eq))
              (out nil))
          (dolist (entry *%pln-fallback-table*)
            (when (some (lambda (pair) (funcall eq-fn (cdr pair) target))
                        (cdr entry))
              (push (car entry) out)))
          (nreverse out)))))

(defun %pln-default-package ()
  (if (and (fboundp 'boundp)
           (funcall (fdefinition 'boundp) 'cl:*package*))
      (funcall (fdefinition 'symbol-value) 'cl:*package*)
      "COMMON-LISP-USER"))

(defun add-package-local-nickname (local-nickname actual-package
                                   &optional (package-designator nil pkg-supplied-p))
  "Add LOCAL-NICKNAME for ACTUAL-PACKAGE in PACKAGE-DESIGNATOR.
Returns the designated package."
  (let* ((nick (%pln-string-designator local-nickname "add-package-local-nickname"))
         (target (%pln-resolve-package actual-package "add-package-local-nickname"))
         (in-pkg (%pln-resolve-package
                  (if pkg-supplied-p package-designator (%pln-default-package))
                  "add-package-local-nickname")))
    (when (%pln-reserved-nick-p nick)
      (%pln-package-error target
                          (concatenate 'string
                                       "add-package-local-nickname: cannot use reserved name "
                                       nick)))
    (when (%pln-self-name-p nick in-pkg)
      (%pln-package-error in-pkg
                          (concatenate 'string
                                       "add-package-local-nickname: nickname "
                                       nick
                                       " conflicts with package's own name or nickname")))
    (let ((existing (assoc nick (package-local-nicknames in-pkg) :test #'string=)))
      (when (and existing
                 (not (if (and (stringp target) (stringp (cdr existing)))
                          (string= (cdr existing) target)
                          (eq (cdr existing) target))))
        (%pln-package-error target
                            (concatenate 'string
                                         "add-package-local-nickname: nickname "
                                         nick
                                         " is already bound to a different package"))))
    (if *%pln-native-ok*
        (cl::%pln-add-local-nickname nick target in-pkg)
        (let* ((cur (%pln-fallback-get in-pkg))
               (cell (assoc nick cur :test #'string=)))
          (unless cell
            (%pln-fallback-set in-pkg (append cur (list (cons nick target)))))
          in-pkg))))

(defun remove-package-local-nickname (old-nickname
                                      &optional (package-designator nil pkg-supplied-p))
  "Remove OLD-NICKNAME from PACKAGE-DESIGNATOR if present.
Returns T if removed, NIL otherwise."
  (let ((nick (%pln-string-designator old-nickname "remove-package-local-nickname"))
        (in-pkg (%pln-resolve-package
                 (if pkg-supplied-p package-designator (%pln-default-package))
                 "remove-package-local-nickname")))
    (if *%pln-native-ok*
        (cl::%pln-remove-local-nickname nick in-pkg)
        (let* ((cur (%pln-fallback-get in-pkg))
               (cell (assoc nick cur :test #'string=)))
          (if cell
              (progn
                (%pln-fallback-set in-pkg (remove cell cur :test #'eq))
                t)
              nil)))))

;;; ---- Package-Local Nickname Aware CL:FIND-PACKAGE Wrapper ----

(defvar *%pln-orig-find-package*
  (when (fboundp 'cl:find-package)
    (fdefinition 'cl:find-package)))

(declaim (notinline cl:find-package))

(defun cl:find-package (package-designator)
  (when (and *%pln-native-ok*
             (or (stringp package-designator)
                 (symbolp package-designator)
                 (characterp package-designator)))
    (let ((cur (%pln-default-package)))
      (when (%pln-packagep cur)
        (let* ((nm (%pln-string-designator package-designator "find-package"))
               (pair (assoc nm (cl::%pln-local-nicknames cur) :test #'string=)))
          (when pair
            (return-from cl:find-package
              (if *%pln-orig-find-package*
                  (funcall *%pln-orig-find-package* (cdr pair))
                  (cdr pair))))))))
  (if *%pln-orig-find-package*
      (funcall *%pln-orig-find-package* package-designator)
      nil))

;;; ---- Register Exported PLN Functions in Function Table ----

(progn
  (dolist (pair
           (list (cons 'package-local-nicknames #'package-local-nicknames)
                 (cons 'package-locally-nicknamed-by-list #'package-locally-nicknamed-by-list)
                 (cons 'add-package-local-nickname #'add-package-local-nickname)
                 (cons 'remove-package-local-nickname #'remove-package-local-nickname)
                 (cons 'cl:find-package #'cl:find-package)))
    (cl::%clear-fmakunbound (car pair))
    (cl::%set-fdef-entry (car pair) (cdr pair))))

(in-package "COMMON-LISP")
