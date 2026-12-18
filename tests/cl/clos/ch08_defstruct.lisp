;;;; ANSI Common Lisp Chapter 8: DEFSTRUCT test suite (M16).
;;;; Portable ANSI CL — verified against SBCL, CLISP, and rlisp.

(defun check (label val)
  (princ label)
  (princ ": ")
  (prin1 val)
  (terpri))

;;; 1. Basic & nested structures
(defstruct point
  "A 2D point."
  (x 0)
  (y 0))

(defstruct rect
  (origin (make-point))
  (size (make-point :x 10 :y 20)))

(let* ((p0 (make-point))
       (p1 (make-point :x 3 :y 4))
       (r (make-rect :origin p1)))
  (check "point-default" (list (point-x p0) (point-y p0)))
  (check "point-kw" (list (point-x p1) (point-y p1)))
  (check "point-pred" (list (if (point-p p1) t nil)
                            (if (point-p r) t nil)
                            (if (point-p #(1 2 3)) t nil)
                            (if (point-p '(1 2)) t nil)))
  (check "nested-rect" (list (point-x (rect-origin r))
                             (point-y (rect-origin r))
                             (point-x (rect-size r))
                             (point-y (rect-size r))))
  (check "disjoint-preds" (list (vectorp p1)
                                (arrayp p1)
                                (simple-vector-p p1)
                                (listp p1)
                                (consp p1)))
  (check "point-types" (list (eq (type-of p1) 'point)
                             (if (typep p1 'point) t nil)
                             (if (typep p1 'structure-object) t nil)
                             (typep p1 'vector)
                             (typep p1 'array)
                             (typep p1 'sequence)
                             (if (typep p1 '(and structure-object (not vector))) t nil)
                             (subtypep 'point 'structure-object)
                             (subtypep 'point 'vector)
                             (subtypep 'point 'sequence))))

;;; 2. :conc-name nil and custom :conc-name
(defstruct (bare-pair (:conc-name nil))
  fst
  snd)

(defstruct (vec3 (:conc-name v3-))
  (x 1)
  (y 2)
  (z 3))

(defstruct (custom-prefix (:conc-name "CP_"))
  alpha
  beta)

(let ((bp (make-bare-pair :fst 10 :snd 20))
      (v (make-vec3 :z 99))
      (cp (make-custom-prefix :alpha 'a :beta 'b)))
  (check "conc-nil" (list (fst bp) (snd bp)))
  (setf (fst bp) 100)
  (check "conc-nil-setf" (fst bp))
  (check "conc-custom" (list (v3-x v) (v3-y v) (v3-z v)))
  (check "conc-string" (list (cp_alpha cp) (cp_beta cp))))

;;; 3. :include single inheritance + slot overrides + subtypep/typep
(defstruct person
  (name "anon" :type string)
  (age 0 :type fixnum)
  (id 0 :read-only t))

(defstruct (employee (:include person
                               (age 18 :type fixnum)
                               (id 100 :read-only t))
                     (:conc-name emp-))
  (dept "eng"))

(defstruct (manager (:include employee (dept "mgmt"))
                    (:conc-name mgr-))
  (level 1))

(let ((e (make-employee :name "Ada"))
      (m (make-manager :name "Grace" :age 40 :id 7 :level 3)))
  (check "include-defaults" (list (emp-name e) (emp-age e) (emp-id e) (emp-dept e)))
  (setf (emp-age e) 29)
  (check "include-shared-layout" (list (person-age e) (emp-age e)))
  (check "include-preds" (list (if (person-p e) t nil)
                               (if (employee-p e) t nil)
                               (if (manager-p e) t nil)
                               (if (person-p m) t nil)
                               (if (employee-p m) t nil)
                               (if (manager-p m) t nil)))
  (check "include-types" (list (if (typep e 'employee) t nil)
                               (if (typep e 'person) t nil)
                               (if (typep e 'manager) t nil)
                               (if (typep m 'person) t nil)
                               (if (typep m 'employee) t nil)
                               (if (typep m 'manager) t nil)
                               (subtypep 'employee 'person)
                               (subtypep 'manager 'employee)
                               (subtypep 'manager 'person)
                               (subtypep 'manager 'structure-object)
                               (subtypep 'person 'employee)))
  (check "manager-fields" (list (person-name m) (emp-dept m) (mgr-level m) (mgr-id m))))

;;; 4. Multiple constructors, (:constructor nil), and BOA lambda lists
(defstruct (hidden-ctor (:constructor nil))
  (val 42))

(check "ctor-nil" (fboundp 'make-hidden-ctor))

(defstruct (boa-box
             (:constructor make-boa-default)
             (:constructor make-boa-pos (w &optional h (d 5 d-p)
                                           &aux (vol (* w h d)) (got-d (if d-p t nil))))
             (:constructor make-boa-key (w &rest rest-slots
                                           &key (h) ((:depth d) 2 d-p)
                                           &aux (got-d (if d-p t nil))))
             (:constructor make-boa-rest (w &rest rest-slots)))
  (w 1)
  (h 10)
  (d 100)
  (vol 0)
  (got-d nil)
  (rest-slots nil))

(let ((b1 (make-boa-default :w 7))
      (b2 (make-boa-pos 2))
      (b3 (make-boa-pos 2 3 4))
      (b4 (make-boa-key 5))
      (b5 (make-boa-key 5 :h 20 :depth 9))
      (b6 (make-boa-rest 11 'a 'b)))
  (check "boa-std" (list (boa-box-w b1) (boa-box-h b1) (boa-box-d b1)))
  (check "boa-opt-default-from-slot"
         (list (boa-box-w b2) (boa-box-h b2) (boa-box-d b2) (boa-box-vol b2) (boa-box-got-d b2)))
  (check "boa-opt-supplied"
         (list (boa-box-w b3) (boa-box-h b3) (boa-box-d b3) (boa-box-vol b3) (boa-box-got-d b3)))
  (check "boa-key-default-from-slot"
         (list (boa-box-w b4) (boa-box-h b4) (boa-box-d b4) (boa-box-got-d b4)))
  (check "boa-key-supplied"
         (list (boa-box-w b5) (boa-box-h b5) (boa-box-d b5) (boa-box-got-d b5)))
  (check "boa-rest"
         (list (boa-box-w b6) (boa-box-h b6) (boa-box-rest-slots b6))))

;;; 5. :copier, :predicate, :read-only, and setf/incf/push
(defstruct (ro-rec
             (:copier clone-ro)
             (:predicate is-ro?)
             (:conc-name ro-))
  (fixed 10 :read-only t)
  (mut 0)
  (items nil))

(defstruct (no-cp-pred
             (:copier nil)
             (:predicate nil))
  (a 1))

(check "no-cp-pred-fbound"
       (list (fboundp 'copy-no-cp-pred)
             (fboundp 'no-cp-pred-p)))
(check "ro-fbound"
       (list (if (fboundp 'ro-fixed) t nil)
             (fboundp '(setf ro-fixed))
             (if (fboundp 'ro-mut) t nil)
             (if (fboundp '(setf ro-mut)) t nil)
             (if (fboundp 'clone-ro) t nil)
             (if (fboundp 'is-ro?) t nil)
             (if (fboundp 'copy-structure) t nil)))

(let* ((r1 (make-ro-rec :fixed 7 :mut 5 :items (list 'x)))
       (r2 (clone-ro r1))
       (ncp (make-no-cp-pred :a 9))
       (ncp2 (copy-structure ncp)))
  (incf (ro-mut r1) 3)
  (push 'y (ro-items r1))
  (check "copier-shallow-isolation"
         (list (ro-mut r1) (ro-mut r2)
               (ro-items r1) (ro-items r2)
               (eq r1 r2)
               (is-ro? r2)))
  (setf (no-cp-pred-a ncp2) 99)
  (check "copy-structure-direct"
         (list (no-cp-pred-a ncp) (no-cp-pred-a ncp2) (eq ncp ncp2))))

;;; 6. :type list, :type vector, :type (vector eltype), :named, :initial-offset
(defstruct (list-unnamed (:type list) (:conc-name lu-))
  (a 1)
  (b 2))

(defstruct (list-named (:type list) :named (:initial-offset 2) (:conc-name ln-))
  (x 10)
  (y 20))

(defstruct (vec-parent (:type vector) :named (:initial-offset 1) (:conc-name vp-))
  (a 'pa)
  (b 'pb))

(defstruct (vec-child (:type vector) :named (:initial-offset 1)
                      (:include vec-parent (b 'cb))
                      (:conc-name vc-))
  (c 'cc))

(defstruct (byte-vec (:type (vector (unsigned-byte 8))) (:conc-name bv-))
  (lo 0)
  (hi 255))

(let ((lu (make-list-unnamed :b 9))
      (ln (make-list-named :x 77))
      (vc (make-vec-child :a 'ca :c 'cc2))
      (bv (make-byte-vec :lo 12 :hi 200)))
  (check "list-unnamed" (list (listp lu) lu (lu-a lu) (lu-b lu)))
  (setf (lu-a lu) 55)
  (check "list-unnamed-setf" lu)
  (check "list-named" (list (listp ln) (length ln) (nth 2 ln) (nth 3 ln) (nth 4 ln)
                            (if (list-named-p ln) t nil)
                            (list-named-p '(nil nil wrong 1 2))
                            (ln-x ln) (ln-y ln)))
  (let ((ln2 (copy-list-named ln)))
    (setf (ln-y ln2) 999)
    (check "list-named-copy" (list (ln-y ln) (ln-y ln2))))
  (check "vec-inherit-named"
         (list (vectorp vc)
               (length vc)
               (aref vc 1)
               (aref vc 2)
               (aref vc 3)
               (aref vc 5)
               (aref vc 6)
               (if (vec-parent-p vc) t nil)
               (if (vec-child-p vc) t nil)
               (vp-a vc) (vp-b vc) (vc-a vc) (vc-b vc) (vc-c vc)))
  (setf (vc-c vc) 'updated)
  (check "vec-child-setf" (vc-c vc))
  (check "byte-vec" (list (vectorp bv) (bv-lo bv) (bv-hi bv) (array-element-type bv))))

;;; 7. :print-function, :print-object, and #S(...) formatting
(defun custom-pf (obj stream depth)
  (declare (ignore depth))
  (write-string "#<PF " stream)
  (prin1 (pf-tag obj) stream)
  (write-string ">" stream))

(defstruct (pf-box (:print-function custom-pf) (:conc-name pf-))
  (tag "hi"))

(defstruct (pf-sub (:include pf-box (tag "sub")) (:conc-name pfs-))
  (extra 1))

(defstruct (po-box (:print-object (lambda (obj stream)
                                    (write-string "#<PO " stream)
                                    (princ (po-val obj) stream)
                                    (write-string ">" stream)))
                   (:conc-name po-))
  (val "raw"))

(let ((p (make-point :x 1 :y "two"))
      (pf (make-pf-box))
      (pfs (make-pf-sub))
      (po (make-po-box)))
  (check "print-s-prin1" (prin1-to-string p))
  (check "print-s-princ" (princ-to-string p))
  (check "print-s-nested" (prin1-to-string (list p (vector pf po))))
  (check "print-fn" (prin1-to-string pf))
  (check "print-fn-inherited" (prin1-to-string pfs))
  (check "print-obj" (prin1-to-string po)))

;;; 8. EQUAL vs EQUALP
(defstruct eq-a (x 1) (s "abc"))
(defstruct eq-b (x 1) (s "abc"))

(let ((a1 (make-eq-a :x 1 :s "abc"))
      (a2 (make-eq-a :x 1.0 :s "ABC"))
      (a3 (make-eq-a :x 2 :s "abc"))
      (b1 (make-eq-b :x 1 :s "abc")))
  (check "equal-structs" (list (equal a1 a1) (equal a1 a2) (equal a1 b1)))
  (check "equalp-structs" (list (equalp a1 a2)
                                (equalp a1 a3)
                                (equalp a1 b1)
                                (equalp (list a1) (list a2))
                                (equalp (vector a1) (vector a2))
                                (equalp (list a1) (list b1)))))

;;; 9. *%fdef-alist* / fdefinition dispatch
(let* ((ctor (fdefinition 'make-point))
       (pred (fdefinition 'point-p))
       (acc (fdefinition 'point-x))
       (sacc (fdefinition '(setf point-x)))
       (cop (fdefinition 'copy-point))
       (pt (funcall ctor :x 12 :y 34))
       (pt2 (funcall cop pt)))
  (funcall sacc 88 pt2)
  (check "fdef-dispatch"
         (list (if (funcall pred pt) t nil)
               (funcall acc pt)
               (funcall acc pt2))))

(check "structure-symbol"
       (list (symbolp 'structure)
             (eq (find-symbol "STRUCTURE" "COMMON-LISP") 'structure)))
