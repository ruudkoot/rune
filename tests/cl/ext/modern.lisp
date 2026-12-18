;;;; Umbrella --extensions=modern Interop Regression Suite (M28).
;;;; Verifies MOP, Gray Streams, Package-Local Nicknames, Extensible Sequences,
;;;; and OS extensions compose cleanly together under --extensions=modern
;;;; (specifically checking validate-superclass preservation across extension load order).

(defpackage "CH-MODERN-HELPER"
  (:use "COMMON-LISP")
  (:export "HELPER-VAL"))

(defun ch-modern-helper:helper-val ()
  :pln-modern-ok)

(defpackage "CH-MODERN-TEST"
  (:use "COMMON-LISP" "RLISP-GRAY" "RLISP-MOP" "RLISP-PLN" "RLISP-EXT")
  (:local-nicknames ("MH" "CH-MODERN-HELPER")))

(in-package "CH-MODERN-TEST")

(defun check (label expected actual)
  (write-string label)
  (write-string ": ")
  (prin1 actual)
  (terpri)
  (unless (equal actual expected)
    (error "FAIL: ~A expected ~S, got ~S" label expected actual))
  actual)

;;; 1. All 5 extension packages and *FEATURES* present simultaneously
(check "modern-features" '(t t t t t)
       (list (not (null (member :rlisp-mop *features*)))
             (not (null (member :gray-streams *features*)))
             (not (null (member :package-local-nicknames *features*)))
             (not (null (member :extensible-sequences *features*)))
             (not (null (member :rlisp-os *features*)))))

;;; 2. validate-superclass preserved by mop.lisp for CL:STREAM & CL:SEQUENCE
(defclass modern-only-stream (stream) ())

(defclass modern-direct-stream (standard-object stream)
  ((tag :initarg :tag :initform :direct :reader modern-stream-tag)))

(defclass modern-gray-in (fundamental-input-stream)
  ((data :initarg :data :initform "xy")
   (pos :initform 0 :accessor modern-in-pos)))

(defmethod stream-read-char ((s modern-gray-in))
  (let ((i (modern-in-pos s))
        (d (slot-value s 'data)))
    (if (< i (length d))
        (prog1 (char d i) (setf (modern-in-pos s) (1+ i)))
        :eof)))

(defclass modern-only-seq (sequence) ())

(defclass modern-direct-seq (standard-object sequence)
  ((items :initarg :items :initform #(10 20 30) :accessor modern-seq-items)))

(defclass modern-ext-seq (rlisp-sequence:extensible-sequence)
  ((items :initarg :items :initform '(4 5 6) :accessor modern-ext-items)))

(defmethod rlisp-sequence:length ((s modern-ext-seq))
  (cl:length (modern-ext-items s)))

(defmethod rlisp-sequence:elt ((s modern-ext-seq) index)
  (cl:nth index (modern-ext-items s)))

(check "modern-validate-superclass" '(t t t t t t t t)
       (list (validate-superclass (find-class 'modern-only-stream) (find-class 'stream))
             (validate-superclass (find-class 'modern-only-seq) (find-class 'sequence))
             (validate-superclass (find-class 'modern-direct-stream) (find-class 'stream))
             (validate-superclass (find-class 'modern-direct-seq) (find-class 'sequence))
             (eq (modern-stream-tag (make-instance 'modern-direct-stream)) :direct)
             (let ((gi (make-instance 'modern-gray-in :data "ab")))
               (and (streamp gi) (char= (read-char gi) #\a) (char= (read-char gi) #\b)))
             (= (length (make-instance 'modern-ext-seq)) 3)
             (= (elt (make-instance 'modern-ext-seq) 1) 5)))

;;; 3. PLN + OS interop
(check "modern-pln-os" '(:pln-modern-ok t)
       (list (mh:helper-val)
             (or (stringp (getenv "PATH")) (null (getenv "PATH")))))

(write-line "ALL_MODERN_INTEROP_PASS")
