;;;; CLOS Part 2 (M18): Generic functions, multi-method dispatch, method combinations,
;;;; CALL-NEXT-METHOD, CHANGE-CLASS, MAKE-INSTANCES-OBSOLETE, protocol GFs.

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

;;; ---- 1. DEFGENERIC, DEFMETHOD, Multi-Method Dispatch, APO, EQL Specializers ----

(defclass animal () ((name :initarg :name :accessor animal-name)))
(defclass dog (animal) ())
(defclass cat (animal) ())
(defclass toy () ((kind :initarg :kind :accessor toy-kind)))
(defclass ball (toy) ())

(defgeneric interact (actor target)
  (:documentation "Generic interaction between actor and target")
  (:method ((a animal) (t0 toy))
    (list :animal-toy (animal-name a) (toy-kind t0)))
  (:method ((d dog) (b ball))
    (list :dog-ball (animal-name d) (toy-kind b))))

(let ((rex (make-instance 'dog :name "Rex"))
      (whiskers (make-instance 'cat :name "Whiskers"))
      (ball (make-instance 'ball :kind :rubber))
      (stick (make-instance 'toy :kind :wood)))
  (assert-equal "multi-method most specific" (interact rex ball) '(:dog-ball "Rex" :rubber))
  (assert-equal "multi-method fallback" (interact rex stick) '(:animal-toy "Rex" :wood))
  (assert-equal "multi-method cat fallback" (interact whiskers ball) '(:animal-toy "Whiskers" :rubber)))

;; Redefining DEFGENERIC replaces prior :method-clause methods while keeping DEFMETHOD methods
(defmethod interact ((c cat) (b ball))
  (list :cat-ball (animal-name c)))

(defgeneric interact (actor target)
  (:method ((a animal) (t0 toy))
    (list :redefined-animal-toy (animal-name a))))

(let ((rex (make-instance 'dog :name "Rex"))
      (whiskers (make-instance 'cat :name "Whiskers"))
      (ball (make-instance 'ball :kind :rubber)))
  (assert-equal "defgeneric redef drops old :method clause"
                (interact rex ball) '(:redefined-animal-toy "Rex"))
  (assert-equal "defgeneric redef preserves defmethod"
                (interact whiskers ball) '(:cat-ball "Whiskers")))

;; :argument-precedence-order
(defclass c-left () ())
(defclass c-right () ())

(defgeneric apo-default (x y))
(defmethod apo-default ((x c-left) (y t)) :x-won)
(defmethod apo-default ((x t) (y c-right)) :y-won)

(defgeneric apo-flipped (x y)
  (:argument-precedence-order y x))
(defmethod apo-flipped ((x c-left) (y t)) :x-won)
(defmethod apo-flipped ((x t) (y c-right)) :y-won)

(let ((l (make-instance 'c-left))
      (r (make-instance 'c-right)))
  (assert-equal "APO default left-to-right" (apo-default l r) :x-won)
  (assert-equal "APO flipped right-to-left" (apo-flipped l r) :y-won))

;; Built-in classes + defstruct dispatch + EQL specializers
(defstruct m18-point x y)

(defgeneric classify (v))
(defmethod classify ((v t)) :other)
(defmethod classify ((v number)) :number)
(defmethod classify ((v real)) :real)
(defmethod classify ((v rational)) :rational)
(defmethod classify ((v integer)) :integer)
(defmethod classify ((v ratio)) :ratio)
(defmethod classify ((v sequence)) :sequence)
(defmethod classify ((v list)) :list)
(defmethod classify ((v cons)) :cons)
(defmethod classify ((v symbol)) :symbol)
(defmethod classify ((v null)) :null)
(defmethod classify ((v array)) :array)
(defmethod classify ((v vector)) :vector)
(defmethod classify ((v string)) :string)
(defmethod classify ((v m18-point)) (list :point (m18-point-x v) (m18-point-y v)))
(defmethod classify ((v (eql (+ 10 20)))) :eql-30)

(let ((secret 999))
  (defmethod classify ((v (eql secret))) :eql-secret))

(assert-equal "classify integer" (classify 42) :integer)
(assert-equal "classify ratio" (classify 3/4) :ratio)
(assert-equal "classify float" (classify 1.5d0) :real)
(assert-equal "classify complex" (classify #c(1 2)) :number)
(assert-equal "classify cons" (classify '(1 2)) :cons)
(assert-equal "classify symbol" (classify 'foo) :symbol)
(assert-equal "classify null (symbol beats list in CPL)" (classify nil) :null)
(assert-equal "classify string" (classify "hi") :string)
(assert-equal "classify vector" (classify #(1 2)) :vector)
(assert-equal "classify 2d array" (classify (make-array '(2 2) :initial-element 0)) :array)
(assert-equal "classify defstruct" (classify (make-m18-point :x 3 :y 4)) '(:point 3 4))
(assert-equal "classify eql load-time eval" (classify 30) :eql-30)
(assert-equal "classify eql lexical capture" (classify 999) :eql-secret)

;; (SETF name) generic function & method
(defclass cell-box () ((val :initarg :val :initform 0 :accessor cell-val)))
(defgeneric (setf doubled-val) (new-v obj))
(defmethod (setf doubled-val) (new-v (obj cell-box))
  (setf (cell-val obj) (* 2 new-v))
  new-v)

(let ((cb (make-instance 'cell-box)))
  (assert-equal "(setf gf) returns new-v" (setf (doubled-val cb) 21) 21)
  (assert-equal "(setf gf) side effect" (cell-val cb) 42))

;;; ---- 2. CALL-NEXT-METHOD, NEXT-METHOD-P, Keywords, Method Introspection ----

(defclass v-base () ())
(defclass v-mid (v-base) ())
(defclass v-top (v-mid) ())

(defgeneric chain-fn (x &key))
(defmethod chain-fn ((x v-base) &key (a 1) &allow-other-keys)
  (list :base a (if (next-method-p) t nil)))
(defmethod chain-fn ((x v-mid) &key (b 2))
  (cons (list :mid b (if (next-method-p) t nil)) (call-next-method)))
(defmethod chain-fn ((x v-top) &key)
  (cons :top (call-next-method x :a 10 :b 20)))

(let ((top (make-instance 'v-top)))
  (assert-equal "call-next-method + merged &key + explicit args"
                (chain-fn top :a 5 :b 6)
                '(:top (:mid 20 t) :base 10 nil)))

;; Lambda list congruence check & invalid keyword check
(assert-signals "congruence error on wrong required arg count"
                (lambda ()
                  (defmethod apo-default ((x t)) :bad)))
(defgeneric req-kw-gf (x &key a b))
(assert-signals "congruence error on missing GF &key parameter"
                (lambda ()
                  (defmethod req-kw-gf ((x t) &key a) a)))

(defgeneric strict-kw (x &key alpha))
(defmethod strict-kw ((x t) &key alpha) alpha)
(assert-equal "strict-kw valid" (strict-kw 1 :alpha 7) 7)
(assert-signals "strict-kw invalid keyword signals" (lambda () (strict-kw 1 :beta 9)))
(assert-equal "strict-kw :allow-other-keys t succeeds"
              (strict-kw 1 :alpha 7 :beta 9 :allow-other-keys t) 7)

;; call-next-method changing applicable methods MUST signal error
(defgeneric cnm-check (x))
(defmethod cnm-check ((x integer)) (call-next-method "not-an-int"))
(defmethod cnm-check ((x number)) :num)
(defmethod cnm-check ((x string)) :str)
(assert-signals "call-next-method changing applicable methods signals"
                (lambda () (cnm-check 5)))

;; function-keywords
(let ((m1 (find-method #'chain-fn nil (list (find-class 'v-base))))
      (m2 (find-method #'chain-fn nil (list (find-class 'v-mid)))))
  (multiple-value-bind (kws aok) (function-keywords m1)
    (assert-equal "function-keywords m1 keys" kws '(:a))
    (assert-true "function-keywords m1 aok" aok))
  (multiple-value-bind (kws aok) (function-keywords m2)
    (assert-equal "function-keywords m2 keys" kws '(:b))
    (assert-true "function-keywords m2 not aok" (not aok))))

;; add-method, remove-method, find-method, compute-applicable-methods
(defgeneric mod-gf (x))
(defmethod mod-gf ((x integer)) :int)
(defmethod mod-gf ((x number)) :num)
(assert-equal "compute-applicable-methods length"
              (length (compute-applicable-methods #'mod-gf (list 3))) 2)
(let ((m-int (find-method #'mod-gf nil (list (find-class 'integer)))))
  (assert-equal "method-qualifiers nil" (method-qualifiers m-int) nil)
  (remove-method #'mod-gf m-int)
  (assert-true "find-method after remove-method nil"
               (null (find-method #'mod-gf nil (list (find-class 'integer)) nil)))
  (assert-equal "after remove-method falls back" (mod-gf 3) :num)
  (add-method #'mod-gf m-int)
  (assert-equal "after re-add-method" (mod-gf 3) :int))

;; no-applicable-method
(defgeneric unimpl-gf (x))
(assert-signals "no-applicable-method signals by default" (lambda () (unimpl-gf 123)))

;;; ---- 3. Method Combinations: STANDARD, 9 Built-ins, Short & Long Form ----

(defvar *mc-log* nil)

(defgeneric std-trace (x))
(defmethod std-trace ((x v-base))
  (push :primary-base *mc-log*)
  (values :val1 :val2))
(defmethod std-trace ((x v-mid))
  (push :primary-mid *mc-log*)
  (call-next-method))
(defmethod std-trace :before ((x v-base)) (push :before-base *mc-log*))
(defmethod std-trace :before ((x v-mid)) (push :before-mid *mc-log*))
(defmethod std-trace :after ((x v-base)) (push :after-base *mc-log*))
(defmethod std-trace :after ((x v-mid)) (push :after-mid *mc-log*))
(defmethod std-trace :around ((x v-mid))
  (push :around-in *mc-log*)
  (multiple-value-bind (a b) (call-next-method)
    (push :around-out *mc-log*)
    (values a b :around)))

(setq *mc-log* nil)
(let ((res (multiple-value-list (std-trace (make-instance 'v-mid)))))
  (assert-equal "standard MC multiple values" res '(:val1 :val2 :around))
  (assert-equal "standard MC execution order"
                (nreverse *mc-log*)
                '(:around-in :before-mid :before-base :primary-mid :primary-base :after-base :after-mid :around-out)))

;; All 9 built-in operator method combinations
(defgeneric mc-progn (x) (:method-combination progn))
(defmethod mc-progn progn ((x v-base)) (push :b *mc-log*) :base-ret)
(defmethod mc-progn progn ((x v-mid)) (push :m *mc-log*) :mid-ret)
(setq *mc-log* nil)
(assert-equal "progn MC return" (mc-progn (make-instance 'v-mid)) :base-ret)
(assert-equal "progn MC order" (nreverse *mc-log*) '(:m :b))

(defgeneric mc-progn-rev (x) (:method-combination progn :most-specific-last))
(defmethod mc-progn-rev progn ((x v-base)) (push :b *mc-log*) :base-ret)
(defmethod mc-progn-rev progn ((x v-mid)) (push :m *mc-log*) :mid-ret)
(setq *mc-log* nil)
(assert-equal "progn :most-specific-last return" (mc-progn-rev (make-instance 'v-mid)) :mid-ret)
(assert-equal "progn :most-specific-last order" (nreverse *mc-log*) '(:b :m))

(defgeneric mc-and (x) (:method-combination and))
(defmethod mc-and and ((x v-base)) :ok-base)
(defmethod mc-and and ((x v-mid)) :ok-mid)
(assert-equal "and MC" (mc-and (make-instance 'v-mid)) :ok-base)

(defgeneric mc-or (x) (:method-combination or))
(defmethod mc-or or ((x v-base)) :from-base)
(defmethod mc-or or ((x v-mid)) nil)
(assert-equal "or MC" (mc-or (make-instance 'v-mid)) :from-base)

(defgeneric mc-list (x) (:method-combination list))
(defmethod mc-list list ((x v-base)) 1)
(defmethod mc-list list ((x v-mid)) 2)
(assert-equal "list MC" (mc-list (make-instance 'v-mid)) '(2 1))

(defgeneric mc-append (x) (:method-combination append))
(defmethod mc-append append ((x v-base)) '(c d))
(defmethod mc-append append ((x v-mid)) '(a b))
(assert-equal "append MC" (mc-append (make-instance 'v-mid)) '(a b c d))

(defgeneric mc-nconc (x) (:method-combination nconc))
(defmethod mc-nconc nconc ((x v-base)) (list 3 4))
(defmethod mc-nconc nconc ((x v-mid)) (list 1 2))
(assert-equal "nconc MC" (mc-nconc (make-instance 'v-mid)) '(1 2 3 4))

(defgeneric mc-plus (x) (:method-combination +))
(defmethod mc-plus + ((x v-base)) 10)
(defmethod mc-plus + ((x v-mid)) 25)
(defmethod mc-plus :around ((x v-top)) (+ 100 (call-next-method)))
(assert-equal "+ MC with :around" (mc-plus (make-instance 'v-top)) 135)

(defgeneric mc-max (x) (:method-combination max))
(defmethod mc-max max ((x v-base)) 50)
(defmethod mc-max max ((x v-mid)) 12)
(assert-equal "max MC" (mc-max (make-instance 'v-mid)) 50)

(defgeneric mc-min (x) (:method-combination min))
(defmethod mc-min min ((x v-base)) 50)
(defmethod mc-min min ((x v-mid)) 12)
(assert-equal "min MC" (mc-min (make-instance 'v-mid)) 12)

;; Short-form DEFINE-METHOD-COMBINATION
(define-method-combination custom-mul :operator * :identity-with-one-argument t)
(defgeneric mc-mul (x) (:method-combination custom-mul))
(defmethod mc-mul custom-mul ((x v-base)) 6)
(defmethod mc-mul custom-mul ((x v-mid)) 7)
(assert-equal "short-form define-method-combination" (mc-mul (make-instance 'v-mid)) 42)
(assert-equal "short-form identity-with-one-argument" (mc-mul (make-instance 'v-base)) 6)

;; Long-form DEFINE-METHOD-COMBINATION (with :order, :required, call-method, make-method)
(define-method-combination positive-sum ()
  ((around (:around))
   (primary () :required t :order :most-specific-last))
  (let ((form `(list ,@(mapcar (lambda (m) `(call-method ,m)) primary))))
    (if around
        `(call-method ,(car around) (,@(cdr around) (make-method ,form)))
        form)))

(defgeneric mc-long (x) (:method-combination positive-sum))
(defmethod mc-long ((x v-base)) :base)
(defmethod mc-long ((x v-mid)) :mid)
(defmethod mc-long :around ((x v-mid)) (cons :around (call-next-method)))
(assert-equal "long-form define-method-combination"
              (mc-long (make-instance 'v-mid))
              '(:around :base :mid))

;;; ---- 4. Standard Protocol GFs & Dynamic Class Changes ----

(defclass tracked ()
  ((a :initarg :a :accessor tracked-a)
   (b :initarg :b :accessor tracked-b)
   (tag :initform nil :accessor tracked-tag)))

(defmethod initialize-instance :after ((obj tracked) &key label)
  (when label
    (setf (tracked-tag obj) label)))

(let ((tr (make-instance 'tracked :a 1 :b 2 :label :custom-init)))
  (assert-equal "initialize-instance :after + &key initarg" (tracked-tag tr) :custom-init))

;; SLOT-MISSING and SLOT-UNBOUND customization
(defclass flex-obj ()
  ((real-slot :initarg :real :accessor flex-real)))

(defmethod slot-missing (cls (obj flex-obj) slot-name op &optional val)
  (declare (ignore cls op val))
  (list :missing slot-name))

(defmethod slot-unbound (cls (obj flex-obj) slot-name)
  (declare (ignore cls))
  (list :unbound slot-name))

(let ((fo (make-instance 'flex-obj)))
  (assert-equal "custom slot-unbound method" (slot-value fo 'real-slot) '(:unbound real-slot))
  (assert-equal "custom slot-missing method" (slot-value fo 'ghost) '(:missing ghost)))

;; PRINT-OBJECT customization
(defclass named-item () ((label :initarg :label :reader item-label)))
(defmethod print-object ((obj named-item) stream)
  (write-string "#<ITEM " stream)
  (write-string (item-label obj) stream)
  (write-string ">" stream)
  obj)

(assert-equal "custom print-object via prin1-to-string"
              (prin1-to-string (make-instance 'named-item :label "Gizmo"))
              "#<ITEM Gizmo>")

;; CHANGE-CLASS + UPDATE-INSTANCE-FOR-DIFFERENT-CLASS
(defclass cartesian ()
  ((x :initarg :x :accessor cart-x)
   (y :initarg :y :accessor cart-y)))

(defclass polar-3d ()
  ((x :initarg :x :accessor p3-x)
   (z :initarg :z :initform 100 :accessor p3-z)))

(defvar *diff-class-log* nil)
(defmethod update-instance-for-different-class :after ((prev cartesian) (curr polar-3d) &key)
  (setq *diff-class-log* (list (cart-x prev) (cart-y prev) (p3-x curr))))

(let* ((pt (make-instance 'cartesian :x 5 :y 9))
       (same (change-class pt 'polar-3d :z 77)))
  (assert-true "change-class preserves identity" (eq pt same))
  (assert-true "change-class updates class-of" (eq (class-of pt) (find-class 'polar-3d)))
  (assert-equal "change-class preserves shared slot x" (p3-x pt) 5)
  (assert-true "change-class drops old slot y" (not (slot-exists-p pt 'y)))
  (assert-equal "change-class initarg z" (p3-z pt) 77)
  (assert-equal "update-instance-for-different-class hook ran" *diff-class-log* '(5 9 5)))

;; MAKE-INSTANCES-OBSOLETE & UPDATE-INSTANCE-FOR-REDEFINED-CLASS
(defclass dyn-rec ()
  ((keep :initarg :keep :accessor dyn-keep)
   (drop :initarg :drop :accessor dyn-drop)))

(defvar *redef-log* nil)
(defmethod update-instance-for-redefined-class :after
    ((inst dyn-rec) added discarded plist &key)
  (setq *redef-log* (list added discarded plist (dyn-keep inst))))

(let ((r (make-instance 'dyn-rec :keep :hello :drop 42)))
  (defclass dyn-rec ()
    ((keep :initarg :keep :accessor dyn-keep)
     (fresh :initform :new-val :accessor dyn-fresh)))
  (assert-equal "redef migration runs update-instance-for-redefined-class"
                (funcall (fdefinition 'dyn-fresh) r) :new-val)
  (assert-equal "redef log captured added/discarded/plist"
                *redef-log* '((fresh) (drop) (drop 42) :hello)))

;; Explicit MAKE-INSTANCES-OBSOLETE without changing slots
(defclass obs-demo () ((v :initarg :v :accessor obs-v)))
(defvar *obs-migrated* nil)
(defmethod update-instance-for-redefined-class :after ((inst obs-demo) added discarded plist &key)
  (declare (ignore added discarded plist))
  (setq *obs-migrated* t))

(let ((o (make-instance 'obs-demo :v 123)))
  (make-instances-obsolete 'obs-demo)
  (assert-equal "make-instances-obsolete triggers migration on access" (obs-v o) 123)
  (assert-true "make-instances-obsolete ran update-instance-for-redefined-class" *obs-migrated*))

;; PIC4 eviction & correctness across 6 distinct classes
(defclass p4-0 () ((n :initform 0 :reader p4-n)))
(defclass p4-1 () ((n :initform 1 :reader p4-n)))
(defclass p4-2 () ((n :initform 2 :reader p4-n)))
(defclass p4-3 () ((n :initform 3 :reader p4-n)))
(defclass p4-4 () ((n :initform 4 :reader p4-n)))
(defclass p4-5 () ((n :initform 5 :reader p4-n)))

(defgeneric p4-eval (obj))
(defmethod p4-eval ((obj p4-0)) 100)
(defmethod p4-eval ((obj p4-1)) 101)
(defmethod p4-eval ((obj p4-2)) 102)
(defmethod p4-eval ((obj p4-3)) 103)
(defmethod p4-eval ((obj p4-4)) 104)
(defmethod p4-eval ((obj p4-5)) 105)

(let ((objs (list (make-instance 'p4-0) (make-instance 'p4-1) (make-instance 'p4-2)
                  (make-instance 'p4-3) (make-instance 'p4-4) (make-instance 'p4-5))))
  (assert-equal "PIC4 >4 classes pass 1" (mapcar #'p4-eval objs) '(100 101 102 103 104 105))
  (assert-equal "PIC4 >4 classes pass 2" (mapcar #'p4-eval objs) '(100 101 102 103 104 105)))

;;; ---- 5. NO-NEXT-METHOD, INVALID-METHOD-ERROR, METHOD-COMBINATION-ERROR, MAKE-LOAD-FORM ----

(let ((m-top (find-method #'chain-fn nil (list (find-class 'v-top)))))
  (assert-signals "no-next-method default signals"
                  (lambda () (no-next-method #'chain-fn m-top (make-instance 'v-top))))
  (assert-signals "invalid-method-error signals"
                  (lambda () (invalid-method-error m-top "bad method ~S" :arg)))
  (assert-signals "method-combination-error signals"
                  (lambda () (method-combination-error "bad mc ~S" :arg))))

(let ((cb (make-instance 'cell-box :val 77)))
  (assert-signals "make-load-form default signals" (lambda () (make-load-form cb)))
  (multiple-value-bind (create init) (make-load-form-saving-slots cb)
    (assert-true "make-load-form-saving-slots returns consp forms"
                 (and (consp create) (consp init)))))

(defclass loadable-box () ((x :initarg :x :reader lb-x)))
(defmethod make-load-form ((obj loadable-box) &optional env)
  (declare (ignore env))
  `(make-instance 'loadable-box :x ',(lb-x obj)))
(assert-equal "custom make-load-form"
              (make-load-form (make-instance 'loadable-box :x 42))
              '(make-instance 'loadable-box :x '42))

;;; ---- 6. ENSURE-GENERIC-FUNCTION, GENERIC-FUNCTION, STANDARD-GENERIC-FUNCTION, STANDARD-METHOD ----

(let* ((egf (ensure-generic-function 'ch07-dyn-egf :lambda-list '(x)))
       (m (find-method #'chain-fn nil (list (find-class 'v-top)))))
  (assert-true "ensure-generic-function returns generic-function" (typep egf 'generic-function))
  (assert-true "generic-function is standard-generic-function" (typep egf 'standard-generic-function))
  (assert-true "method is standard-method" (typep m 'standard-method))
  (assert-true "fboundp dyn-egf" (not (null (fboundp 'ch07-dyn-egf)))))

(write-line "ALL_CLOS_PART2_PASS")
