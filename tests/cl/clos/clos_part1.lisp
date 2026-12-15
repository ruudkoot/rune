;;;; CLOS Part 1 (M17): Metaobject-first bootstrap, built-in & structure classes,
;;;; CPL topological sort, DEFCLASS, slots (:instance/:class), lifecycle, WITH-SLOTS/WITH-ACCESSORS.

(defun assert-true (label val)
  (unless val
    (error (concatenate 'string "FAIL: " label)))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-equal (label got expected)
  (unless (equal got expected)
    (error (concatenate 'string "FAIL: " label
                        " got=" (prin1-to-string got)
                        " expected=" (prin1-to-string expected))))
  (write-string "PASS: ")
  (write-string label)
  (terpri))

(defun assert-signals (label thunk)
  (let ((signaled nil))
    (handler-case (funcall thunk)
      (error () (setq signaled t)))
    (assert-true label signaled)))

;;; ---- 1. Metaobject-first bootstrap & built-in classes ----

(assert-true "standard-class is instance of standard-class"
             (eq (class-of (find-class 'standard-class)) (find-class 'standard-class)))
(assert-true "built-in-class is instance of standard-class"
             (eq (class-of (find-class 'built-in-class)) (find-class 'standard-class)))
(assert-true "structure-class is instance of standard-class"
             (eq (class-of (find-class 'structure-class)) (find-class 'standard-class)))
(assert-true "t is an instance of class"
             (typep (find-class 't) 'class))
(assert-true "integer is built-in-class"
             (eq (class-of (find-class 'integer)) (find-class 'built-in-class)))
(assert-true "structure-object is structure-class"
             (eq (class-of (find-class 'structure-object)) (find-class 'structure-class)))

(assert-true "class-of nil is null" (eq (class-of nil) (find-class 'null)))
(assert-true "null subtype of symbol" (subtypep (class-of nil) (find-class 'symbol)))
(assert-true "null subtype of list" (subtypep (class-of nil) (find-class 'list)))
(assert-true "null subtype of sequence" (subtypep (class-of nil) (find-class 'sequence)))
(assert-true "class-of symbol" (eq (class-of 'hello) (find-class 'symbol)))
(assert-true "class-of cons" (eq (class-of '(1 . 2)) (find-class 'cons)))
(assert-true "class-of integer subtypep integer" (subtypep (class-of 42) (find-class 'integer)))
(assert-true "class-of integer subtypep number" (subtypep (class-of 42) (find-class 'number)))
(assert-true "class-of ratio" (eq (class-of 3/4) (find-class 'ratio)))
(assert-true "class-of float subtypep float" (subtypep (class-of 1.5d0) (find-class 'float)))
(assert-true "class-of complex" (eq (class-of #c(1 2)) (find-class 'complex)))
(assert-true "class-of char" (eq (class-of #\a) (find-class 'character)))
(assert-true "class-of string subtypep string" (subtypep (class-of "abc") (find-class 'string)))
(assert-true "class-of bit-vector subtypep bit-vector" (subtypep (class-of #*101) (find-class 'bit-vector)))
(assert-true "class-of vector subtypep vector" (subtypep (class-of #(1 2)) (find-class 'vector)))
(assert-true "class-of 2d array subtypep array"
             (subtypep (class-of (make-array '(2 2) :initial-contents '((1 2) (3 4)))) (find-class 'array)))
(assert-true "class-of hash-table" (eq (class-of (make-hash-table)) (find-class 'hash-table)))
(assert-true "class-of function" (eq (class-of #'car) (find-class 'function)))
(assert-true "built-in package class registered" (typep (find-class 'package) 'class))
(assert-true "class-of pathname subtypep pathname" (subtypep (class-of (pathname "/tmp/a.lisp")) (find-class 'pathname)))
(assert-true "built-in stream classes registered"
             (and (subtypep (find-class 'file-stream) (find-class 'stream))
                  (subtypep (find-class 'string-stream) (find-class 'stream))
                  (subtypep (find-class 'synonym-stream) (find-class 'stream))
                  (subtypep (find-class 'broadcast-stream) (find-class 'stream))
                  (subtypep (find-class 'concatenated-stream) (find-class 'stream))
                  (subtypep (find-class 'two-way-stream) (find-class 'stream))
                  (subtypep (find-class 'echo-stream) (find-class 'stream))))

(assert-true "find-class nil errorp=nil" (null (find-class 'no-such-class-xyz nil)))
(assert-signals "find-class errorp=t signals" (lambda () (find-class 'no-such-class-xyz)))

(defclass tmp-alias-target () ())
(setf (find-class 'my-cls-alias) (find-class 'tmp-alias-target))
(assert-true "(setf find-class) binds alias" (eq (find-class 'my-cls-alias) (find-class 'tmp-alias-target)))
(setf (find-class 'my-cls-alias) nil)
(assert-true "(setf find-class) nil removes alias" (null (find-class 'my-cls-alias nil)))
(setf (find-class 'tmp-alias-target) nil)
(assert-true "(setf find-class) nil removes defclass" (null (find-class 'tmp-alias-target nil)))

(defclass rename-demo () ())
(assert-equal "class-name initial" (class-name (find-class 'rename-demo)) 'rename-demo)
(setf (class-name (find-class 'rename-demo)) 'renamed-demo)
(assert-equal "(setf class-name)" (class-name (find-class 'rename-demo)) 'renamed-demo)

;;; ---- 2. Structure-class integration with DEFSTRUCT ----

(defstruct st-base a (b 2))
(defstruct (st-sub (:include st-base)) c)
(defstruct (st-vec (:type vector)) x)

(assert-true "defstruct class-of is structure-class"
             (eq (class-of (find-class 'st-base)) (find-class 'structure-class)))
(assert-true "defstruct instance class-of"
             (eq (class-of (make-st-sub :a 1 :c 3)) (find-class 'st-sub)))
(assert-true "defstruct subtypep sub base" (subtypep 'st-sub 'st-base))
(assert-true "defstruct subtypep class metaobj structure-object"
             (subtypep (find-class 'st-sub) (find-class 'structure-object)))
(assert-true "defstruct typep with class metaobj"
             (typep (make-st-sub) (find-class 'st-base)))
(assert-true "typed defstruct has no structure-class"
             (null (find-class 'st-vec nil)))

;;; ---- 3. CLHS §4.3.5 CPL topological sort & tie-breaking ----

(defclass tie-x ()
  ((tag :initform :from-x :reader tie-tag)
   (kval :initarg :k :reader tie-kval))
  (:default-initargs :k :dflt-x))

(defclass tie-y ()
  ((tag :initform :from-y :reader tie-tag))
  (:default-initargs :k :dflt-y))

(defclass tie-a (tie-x) ())
(defclass tie-b (tie-y)
  ((tag :initform :from-b :reader tie-tag))
  (:default-initargs :k :dflt-b))

;; CLHS §4.3.5.2 tie-breaker: CPL(tie-c) = (tie-c tie-a tie-x tie-b tie-y standard-object t)
;; So tie-x precedes tie-b for both :initform and :default-initargs!
(defclass tie-c (tie-a tie-b) ())

(let ((inst (make-instance 'tie-c)))
  (assert-equal "CLHS 4.3.5.2 tie-breaker slot initform" (tie-tag inst) :from-x)
  (assert-equal "CLHS 4.3.5.2 tie-breaker default-initargs" (tie-kval inst) :dflt-x))

;; Inconsistent precedence graph MUST signal an error
(defclass inc-x () ())
(defclass inc-y () ())
(defclass inc-a (inc-x inc-y) ())
(defclass inc-b (inc-y inc-x) ())
(assert-signals "inconsistent CPL signals error"
                (lambda ()
                  (defclass inc-bad (inc-a inc-b) ())))

;; Cannot inherit from built-in-class or make-instance on built-in-class
(assert-signals "make-instance built-in-class signals error"
                (lambda () (make-instance 'integer)))
(assert-signals "inherit built-in-class signals error"
                (lambda ()
                  (defclass bad-int-sub (integer) ())))

;;; ---- 4. DEFCLASS options, lexical :initform, :default-initargs, :allocation :class ----

(let ((seq 0))
  (defclass widget ()
    ((id :initform (incf seq) :reader widget-id)
     (x :initarg :x :initarg :pos-x :accessor widget-x :writer set-widget-x :type integer :documentation "X coord")
     (y :initarg :y :initform 0 :accessor widget-y)
     (kind :allocation :class :initform :standard :accessor widget-kind)
     (uninit-shared :allocation :class :accessor widget-shared))
    (:documentation "A UI widget")
    (:default-initargs :x (+ 10 20))))

(let ((w1 (make-instance 'widget))
      (w2 (make-instance 'widget :pos-x 7 :x 99 :y 5)))
  (assert-equal "lexical initform closure 1" (widget-id w1) 1)
  (assert-equal "lexical initform closure 2" (widget-id w2) 2)
  (assert-equal "default-initargs applied" (widget-x w1) 30)
  (assert-equal "leftmost initarg wins" (widget-x w2) 7)
  (assert-equal "writer function" (progn (set-widget-x 42 w1) (widget-x w1)) 42)
  (assert-equal "setf accessor" (progn (setf (widget-y w1) 11) (widget-y w1)) 11)
  ;; :allocation :class shared across instances
  (assert-equal ":allocation :class initial" (widget-kind w2) :standard)
  (setf (widget-kind w1) :custom)
  (assert-equal ":allocation :class mutation visible in w2" (widget-kind w2) :custom)
  (assert-true ":allocation :class unbound initially" (not (slot-boundp w1 'uninit-shared)))
  (setf (widget-shared w2) 'shared-val)
  (assert-true ":allocation :class bound in w1" (slot-boundp w1 'uninit-shared))
  (assert-equal ":allocation :class shared-val" (widget-shared w1) 'shared-val))

;; Subclass inheriting vs shadowing :allocation :class
(defclass sub-widget-shared (widget) ())
(defclass sub-widget-shadow-class (widget)
  ((kind :allocation :class :initform :shadowed)))
(defclass sub-widget-shadow-inst (widget)
  ((kind :allocation :instance :initform :per-inst)))

(let ((sw1 (make-instance 'sub-widget-shared))
      (sw2 (make-instance 'sub-widget-shadow-class))
      (sw3 (make-instance 'sub-widget-shadow-inst))
      (sw4 (make-instance 'sub-widget-shadow-inst)))
  (assert-equal "subclass inherits shared slot" (widget-kind sw1) :custom)
  (setf (widget-kind sw1) :from-sub)
  (assert-equal "subclass mutation updates parent shared slot"
                (widget-kind (make-instance 'widget)) :from-sub)
  (assert-equal "shadowed :class slot has own cell" (widget-kind sw2) :shadowed)
  (assert-equal "parent shared cell untouched by shadow"
                (widget-kind (make-instance 'widget)) :from-sub)
  (setf (widget-kind sw3) :inst-3)
  (assert-equal "shadowed :instance slot per-instance" (widget-kind sw4) :per-inst)
  (assert-equal "shadowed :instance slot sw3" (widget-kind sw3) :inst-3))

;; Shared accessor/reader names across unrelated classes
(defclass cat () ((cname :initarg :name :accessor pet-name)))
(defclass dog () ((dname :initarg :name :accessor pet-name)))
(let ((c (make-instance 'cat :name "Whiskers"))
      (d (make-instance 'dog :name "Rex")))
  (assert-equal "shared accessor cat" (pet-name c) "Whiskers")
  (assert-equal "shared accessor dog" (pet-name d) "Rex")
  (setf (pet-name d) "Fido")
  (assert-equal "shared setf accessor dog" (pet-name d) "Fido"))

;;; ---- 5. Instance Lifecycle & Slot Access Protocol ----

(defclass box ()
  ((a :initarg :a :initform 1 :accessor box-a)
   (b :initarg :b :accessor box-b)))

(let ((b0 (allocate-instance (find-class 'box))))
  (assert-true "allocate-instance leaves slots unbound" (not (slot-boundp b0 'a)))
  (assert-true "slot-exists-p true" (slot-exists-p b0 'a))
  (assert-true "slot-exists-p false" (not (slot-exists-p b0 'no-such-slot)))
  (assert-signals "slot-value unbound signals" (lambda () (slot-value b0 'a)))
  (assert-signals "slot-missing signals" (lambda () (slot-value b0 'no-such-slot)))
  (shared-initialize b0 '(a) :b 20)
  (assert-equal "shared-initialize fills listed initform" (box-a b0) 1)
  (assert-equal "shared-initialize fills initarg even if unlisted" (box-b b0) 20)
  (setf (slot-value b0 'a) 77)
  (reinitialize-instance b0 :b 88)
  (assert-equal "reinitialize-instance keeps existing a" (box-a b0) 77)
  (assert-equal "reinitialize-instance updates :b" (box-b b0) 88)
  (slot-makunbound b0 'a)
  (assert-true "slot-makunbound makes slot unbound" (not (slot-boundp b0 'a)))
  (shared-initialize b0 t)
  (assert-equal "shared-initialize t restores unbound initform" (box-a b0) 1))

;; WITH-SLOTS and WITH-ACCESSORS (including single evaluation of instance-form)
(let ((eval-count 0)
      (b (make-instance 'box :a 10 :b 20)))
  (flet ((get-box () (incf eval-count) b))
    (with-slots ((x a) b) (get-box)
      (assert-equal "with-slots reads" (+ x b) 30)
      (setf x 100 b 200))
    (assert-equal "with-slots single eval" eval-count 1)
    (assert-equal "with-slots mutated a" (box-a b) 100)
    (assert-equal "with-slots mutated b" (box-b b) 200)
    (with-accessors ((ax box-a) (bx box-b)) (get-box)
      (assert-equal "with-accessors reads" (+ ax bx) 300)
      (setf ax 5 bx 6))
    (assert-equal "with-accessors single eval" eval-count 2)
    (assert-equal "with-accessors mutated a" (box-a b) 5)
    (assert-equal "with-accessors mutated b" (box-b b) 6)))

(let ((dflt-calls 0))
  (defclass dflt-eval-test ()
    ((v :initarg :v :reader dflt-v))
    (:default-initargs :v (incf dflt-calls)))
  (assert-equal "default-initargs evaluated when omitted" (dflt-v (make-instance 'dflt-eval-test)) 1)
  (assert-equal "default-initargs not evaluated when supplied" (dflt-v (make-instance 'dflt-eval-test :v 77)) 77)
  (assert-equal "default-initargs call count stays 1" dflt-calls 1)
  (assert-equal "default-initargs evaluated fresh second time" (dflt-v (make-instance 'dflt-eval-test)) 2))

(assert-signals "invalid initarg signals error"
                (lambda () (make-instance 'box :nonexistent-key 1)))
(assert-equal "allow-other-keys permits unknown initarg"
              (box-a (make-instance 'box :a 42 :nonexistent-key 1 :allow-other-keys t))
              42)

;;; ---- 6. TYPEP / SUBTYPEP / TYPE-OF Integration ----

(defclass shape () ())
(defclass polygon (shape) ())
(defclass triangle (polygon) ())
(defclass circle (shape) ())

(let ((tri (make-instance 'triangle)))
  (assert-true "typep symbol" (typep tri 'shape))
  (assert-true "typep class metaobj" (typep tri (find-class 'polygon)))
  (assert-true "typep compound and/not" (typep tri '(and shape (not circle))))
  (assert-true "not typep sibling" (not (typep tri 'circle)))
  (assert-true "subtypep symbols" (subtypep 'triangle 'shape))
  (assert-true "subtypep metaobjs" (subtypep (find-class 'triangle) (find-class 'shape)))
  (assert-true "subtypep standard-object" (subtypep 'triangle 'standard-object))
  (assert-true "subtypep t" (subtypep (find-class 'triangle) t))
  (assert-equal "type-of CLOS instance" (type-of tri) 'triangle))

;;; ---- 7. Class Redefinition & Lazy Migration ----

(defclass redef-pt ()
  ((x :initarg :x :accessor rpt-x)
   (y :initarg :y :accessor rpt-y)))

(let ((p (make-instance 'redef-pt :x 3 :y 4)))
  (defclass redef-pt ()
    ((x :initarg :x :accessor rpt-x)
     (z :initform 99 :accessor rpt-z)))
  (assert-equal "redefined instance preserves retained slot x" (rpt-x p) 3)
  (assert-true "redefined instance drops removed slot y" (not (slot-exists-p p 'y)))
  (assert-equal "redefined instance initializes added slot z" (slot-value p 'z) 99)
  (assert-equal "redefined instance accessor z" (funcall (fdefinition 'rpt-z) p) 99))

(write-line "ALL_CLOS_PART1_PASS")
